---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY = SgoAlly.ENEMY_TEAM
local SIDE = 40 -- cells a side: a map of 10240 elmos

describe("SGO StrategyAM", function()
	local world ---@type table
	local alliesam, enemyam ---@type table, table

	local function newWorld(AIS, STARTS)
		alliesam, world = SgoAlly.new("allies_am", "AlliesAM", SIDE, SIDE)
		enemyam = SgoAlly.add(world, "enemy_am", "EnemyAM")
		world.ally.AIs = AIS
		for team, POS in pairs(STARTS) do
			world.starts[team] = { x = POS[1], z = POS[2] }
		end
		return SgoAlly.add(world, "strategy_am", "StrategyAM")
	end

	local function lines(prefix) -- the lines of Spring.Echo that start so
		local OUT = {}
		for _, line in ipairs(world.echoes) do
			if line:sub(1, #prefix) == prefix then
				OUT[#OUT + 1] = line
			end
		end
		return OUT
	end

	local function sum(FLAGS)
		local total = 0
		for _, value in pairs(FLAGS) do
			total = total + value
		end
		return total
	end

	describe("the flags", function()
		local StrategyAM ---@type table

		before_each(function()
			newWorld({ { id = 1 } }, {})
			StrategyAM = world.env.StrategyAM
		end)

		it("give a flag points taken from the others in proportion, and always add up to 100", function()
			local FLAGS = StrategyAM.FlagsOf("front")
			assert.same({ front = 100, air = 0, eco = 0, water = 0, generalist = 0 }, FLAGS)
			StrategyAM.Give(FLAGS, "eco", 20)
			assert.same({ front = 80, air = 0, eco = 20, water = 0, generalist = 0 }, FLAGS)
			StrategyAM.Give(FLAGS, "air", 25)
			assert.same({ front = 60, air = 25, eco = 15, water = 0, generalist = 0 }, FLAGS)
			StrategyAM.Give(FLAGS, "air", -25) -- given back in proportion
			assert.same({ front = 80, air = 0, eco = 20, water = 0, generalist = 0 }, FLAGS)

			local names = StrategyAM.FLAG_NAMES
			for n = 1, 200 do
				StrategyAM.Give(FLAGS, names[n % #names + 1], (n * 37) % 61 - 30)
				assert.equal(100, sum(FLAGS))
				for _, value in pairs(FLAGS) do
					assert.is_true(value >= 0 and value == math.floor(value))
				end
			end
		end)

		it("give the points of a flag at 100 that goes down to generalist", function()
			local FLAGS = StrategyAM.Give(StrategyAM.FlagsOf("eco"), "eco", -30)
			assert.same({ front = 0, air = 0, eco = 70, water = 0, generalist = 30 }, FLAGS)
		end)
	end)

	describe("the roles at the start", function()
		local Roles ---@type function

		before_each(function()
			newWorld({ { id = 1 } }, {})
			Roles = world.env.StrategyAM.Roles
		end)

		-- distance, kind, and the team whose lane it shares (its own otherwise) of every team from 1; the lanes of
		-- different teams are 2000 apart and face different enemies
		local function entries(...)
			local OUT = {}
			for n, ENTRY in ipairs({ ... }) do
				local of = ENTRY[3] or n
				local LANE =
					{ facing = 10 + of, kind = ENTRY[2] or "land", x1 = 2000 * of, z1 = 0, x2 = 2000 * of, z2 = 1000 }
				OUT[n] = { team = n, distance = ENTRY[1], kind = ENTRY[2] or "land", LANE = LANE }
			end
			return OUT
		end

		it("are generalist alone, in a free for all or without allies", function()
			assert.same({ "generalist" }, Roles(entries({ 3000 }), 0, false))
		end)

		it("give the front or water to every team with a lane of its own, by the kind of the lane", function()
			assert.same({ "front" }, Roles(entries({ 3000 }), 2, false)) -- with allies not of SGO
			assert.same({ "front", "water" }, Roles(entries({ 5000 }, { 3000, "sea" }), 0, false))
			local ENTRIES = entries({ 3000 }, { 4000, "sea" }) -- the sea lane goes on from the end of the land one
			ENTRIES[2].LANE.x1, ENTRIES[2].LANE.z1, ENTRIES[2].LANE.x2, ENTRIES[2].LANE.z2 = 2100, 1100, 2100, 6000
			assert.same({ "front", "water" }, Roles(ENTRIES, 0, false))
			assert.same(
				{ "front", "front", "water", "front" },
				Roles(entries({ 3000 }, { 4000 }, { 5000, "sea" }, { 6000 }), 0, false)
			)
		end)

		it("give the lane to the closest, then eco and air from the farthest to the teams without one", function()
			assert.same({ "eco", "front" }, Roles(entries({ 5000, "land", 2 }, { 3000 }), 0, false))
			assert.same(
				{ "water", "eco", "air" },
				Roles(entries({ 3000, "sea" }, { 6000, "sea", 1 }, { 5000, "sea", 1 }), 0, false)
			)
			assert.same(
				{ "front", "front", "air", "eco" },
				Roles(entries({ 3000 }, { 4000, "land", 1 }, { 5000, "land", 1 }, { 6000, "land", 1 }), 0, false)
			)
		end)

		it("take a lane that overlaps one taken as the same, and no air when an ally has planes", function()
			local ENTRIES = entries({ 3000 }, { 4000 }, { 5000 })
			ENTRIES[2].LANE.x1, ENTRIES[2].LANE.x2 = 2300, 2300 -- 300 from the lane of team 1, facing another enemy
			assert.same({ "front", "eco", "front" }, Roles(ENTRIES, 0, true))
		end)

		it("give the front to the closest when no team has a lane", function()
			local ENTRIES = entries({ 3000 }, { 5000 })
			ENTRIES[1].LANE, ENTRIES[2].LANE = nil, nil
			assert.same({ "front", "eco" }, Roles(ENTRIES, 0, false))
		end)
	end)

	describe("the lanes", function()
		local Lanes ---@type table

		before_each(function()
			newWorld({ { id = 1 } }, {})
			Lanes = world.env.StrategyLanes
		end)

		local function land(x, z) -- out of the map beyond 10240 by 8000
			if x >= 0 and z >= 0 and x <= 10240 and z <= 8000 then
				return "land"
			end
		end

		local function enemies(...)
			local OUT = {}
			for n, POS in ipairs({ ... }) do
				OUT[n] = { team = 10 + n, x = POS[1], z = POS[2] }
			end
			return OUT
		end

		local CENTRE = { name = "centre" }
		CENTRE.image = function(x, z)
			return 10240 - x, 8000 - z
		end

		-- the starts of Supreme Isthmus 4 against 4 (12288 a side, T63b): ally 0 the even teams, ally 1 the odd ones
		local ISTHMUS = {
			{ team = 0, ally = 0, x = 7600, z = 4900 },
			{ team = 1, ally = 1, x = 4600, z = 7400 },
			{ team = 2, ally = 0, x = 7400, z = 1200 },
			{ team = 3, ally = 1, x = 4800, z = 11100 },
			{ team = 4, ally = 0, x = 11600, z = 5000 },
			{ team = 5, ally = 1, x = 730, z = 7300 },
			{ team = 6, ally = 0, x = 7955, z = 2412 },
			{ team = 7, ally = 1, x = 4300, z = 9880 },
		}

		it("are one when of a kind they face one enemy, cross, or a middle is within LANE_OVERLAP", function()
			local function lane(facing, x1, z1, x2, z2, kind)
				return { facing = facing, kind = kind or "land", x1 = x1, z1 = z1, x2 = x2, z2 = z2 }
			end
			local A = lane(1, 0, 0, 0, 1000)
			local near, far = Lanes.LANE_OVERLAP - 1, Lanes.LANE_OVERLAP + 1
			assert.is_true(Lanes.Overlap(A, lane(1, 5000, 0, 5000, 1000)))
			assert.is_true(Lanes.Overlap(A, lane(2, -500, 500, 500, 500)))
			assert.is_true(Lanes.Overlap(A, lane(2, near, 0, near, 1000)))
			assert.is_false(Lanes.Overlap(A, lane(2, far, 0, far, 1000)))
			assert.is_false(Lanes.Overlap(A, lane(2, 0, 1000, 0, 2000))) -- side by side, meeting at an end
			assert.is_false(Lanes.Overlap(A, lane(1, -500, 500, 500, 500, "sea")))
		end)

		it("are the five transformations on a square map, without the diagonals on another", function()
			local function names(LIST)
				local OUT = {}
				for n, TRANSFORM in ipairs(LIST) do
					OUT[n] = TRANSFORM.name
				end
				return OUT
			end
			assert.same({ "centre", "x", "z", "diagonal", "antidiagonal" }, names(Lanes.Transforms(100, 100)))
			assert.same({ "centre", "x", "z" }, names(Lanes.Transforms(100, 80)))
			local LIST = Lanes.Transforms(100, 100)
			assert.same({ 70, 90 }, { LIST[4].image(90, 70) })
			assert.same({ 30, 10 }, { LIST[5].image(90, 70) })
		end)

		it("find the symmetry of Isthmus: the diagonal, with closer enemies than the centre", function()
			local CHOSEN, LIST = Lanes.Symmetry(ISTHMUS, 12288, 12288)
			assert.same("diagonal", CHOSEN.name)
			local ERRORS = {}
			for _, TRANSFORM in ipairs(LIST) do
				ERRORS[TRANSFORM.name] = math.floor(TRANSFORM.error)
			end
			assert.is_true(ERRORS.centre < 100 and ERRORS.diagonal < Lanes.FACING_TOLERANCE)
			assert.is_true(ERRORS.x > 3000 and ERRORS.z > 3000 and ERRORS.antidiagonal > 3000)
			assert.is_true(CHOSEN.ahead < LIST[1].ahead)
			local FACING = {}
			for _, START in ipairs(ISTHMUS) do
				local ENEMIES = {}
				for _, OTHER in ipairs(ISTHMUS) do
					if OTHER.ally ~= START.ally then
						ENEMIES[#ENEMIES + 1] = OTHER
					end
				end
				FACING[START.team] = Lanes.Facing(START, ENEMIES, CHOSEN).team
			end
			assert.same({ [0] = 1, 0, 5, 4, 3, 2, 5, 4 }, FACING)
		end)

		it("take the transformation of the least error when none is within the tolerance", function()
			local STARTS = { { team = 0, ally = 0, x = 1000, z = 1000 }, { team = 1, ally = 1, x = 3000, z = 9000 } }
			local CHOSEN, LIST = Lanes.Symmetry(STARTS, 12288, 12288)
			local least = math.huge
			for _, TRANSFORM in ipairs(LIST) do
				least = math.min(least, TRANSFORM.error)
			end
			assert.is_true(least > Lanes.FACING_TOLERANCE)
			assert.same(least, CHOSEN.error)
		end)

		it("are none without two alliances", function()
			assert.is_nil(Lanes.Symmetry({ { team = 0, ally = 0, x = 1, z = 1 } }, 100, 100))
		end)

		it("go across the line to the enemy, halfway, half the way to the allies at the sides", function()
			local map = { width = 10240, height = 8000, kindAt = land }
			local ALLIES = { { team = 2, x = 1240, z = 3000 }, { team = 3, x = 500, z = 1200 } } -- 3 is behind
			local LANE = Lanes.Lane({ x = 1240, z = 1000 }, enemies({ 9000, 1000 }), ALLIES, map, CENTRE)
			assert.same({ 11, "land", 5120, 5120 }, { LANE.facing, LANE.kind, LANE.x1, LANE.x2 })
			-- every 64 elmos: 960 toward the ally (half the way: 1000), to the edge of the map the other way (LANE_MAX / 2)
			assert.same({ 40, 1960, 7760 }, { LANE.z1, LANE.z2, LANE.distance })
		end)

		it("are cut where the land ends, and take all the sea they cross at sea", function()
			local function coast(_, z) -- land under z 2000, sea over it, out of the map beyond 8000
				if z < 0 or z > 8000 then
					return nil
				end
				return z < 2000 and "land" or "sea"
			end
			local map = { width = 10240, height = 8000, kindAt = coast }
			local LANE = Lanes.Lane({ x = 1000, z = 1000 }, enemies({ 9000, 1000 }), {}, map, CENTRE)
			assert.same({ "land", 40, 1960 }, { LANE.kind, LANE.z1, LANE.z2 })

			LANE = Lanes.Lane({ x = 1000, z = 5000 }, enemies({ 9000, 5000 }), {}, map, CENTRE)
			assert.same("sea", LANE.kind)
			assert.is_true(LANE.z1 < 2064 and LANE.z1 >= 2000 and LANE.z2 >= 7936)
		end)
	end)

	describe("the module", function()
		local strategyam ---@type table

		it("is an ally module named strategyam", function()
			strategyam = newWorld({ { id = 1 } }, {})
			assert.same(
				{ "StrategyAM", "strategyam", "ally" },
				{ strategyam:Name(), strategyam:internalName(), strategyam:Scope() }
			)
		end)

		it("gives the front to the only SGO with allies, and the lane to every team", function()
			strategyam = newWorld(
				{ { id = 1 } },
				{ [1] = { 1000, 3000 }, [2] = { 1000, 7000 }, [ENEMY] = { 9240, 3000 } }
			)
			assert.same({ front = 100, air = 0, eco = 0, water = 0, generalist = 0 }, strategyam:Flags(1))
			assert.is_nil(strategyam:Flags(2)) -- not of SGO
			assert.same({ ENEMY, 9240, 3000 }, { strategyam:Facing(1) })
			assert.same({ ENEMY, "land" }, { strategyam:Lane(2).facing, strategyam:Lane(2).kind })
			assert.same(
				{ "[SGO strategy] flags team 1 front=100 air=0 eco=0 water=0 generalist=0" },
				lines("[SGO strategy] flags")
			)
			assert.equal(2, #lines("[SGO strategy] lane"))
		end)

		it("makes a team alone a generalist, and one left alone too", function()
			strategyam = newWorld(
				{ { id = 1 }, { id = 2 } },
				{ [1] = { 1000, 3000 }, [2] = { 3000, 3000 }, [ENEMY] = { 9240, 3000 } }
			)
			assert.same({ 100, 100 }, { strategyam:Flags(2).front, strategyam:Flags(1).eco })

			world:place(10, "tank", 1, 1)
			world.deadTeams[1] = true
			strategyam:UnitDead(world:engineUnit(10))
			assert.same({ generalist = 100 }, { generalist = strategyam:Flags(2).generalist })
			assert.same({}, strategyam:Orders(1))
		end)

		it("concentrates the attacks of a team with its lane, less with open defences, at least with a raid", function()
			strategyam = newWorld({ { id = 1 } }, { [1] = { 1000, 3000 }, [ENEMY] = { 9240, 3000 } })
			assert.equal(1, strategyam:Concentration(1))
			strategyam.ORDERS[1] = { { kind = "defence" } }
			assert.is_true(math.abs(strategyam:Concentration(1) - 1 / 1.5) < 1e-9)
			strategyam.ORDERS[1][2] = { kind = "raid" }
			assert.equal(0.8, strategyam:Concentration(1))
			strategyam.ORDERS[1] = {}
			strategyam.LANES[1] = nil
			assert.equal(0.5, strategyam:Concentration(1))
			assert.equal(0, strategyam:Concentration(2)) -- no start
		end)

		it("concentrates less with enemies in more directions, and in a free for all", function()
			strategyam = newWorld({ { id = 1 } }, { [1] = { 1000, 3000 }, [ENEMY] = { 9240, 3000 } })
			strategyam.ENEMY_LIST = { ENEMY, 5 }
			strategyam.STARTS[5] = { team = 5, x = 1000, z = 9000 } -- across: the mean of the directions is 0.71
			strategyam.allyOf = function(_, _)
				return 0
			end
			assert.is_true(math.abs(strategyam:Concentration(1) - math.sqrt(0.5)) < 1e-9)
			strategyam.allyOf = function(_, team)
				return team
			end
			assert.is_true(math.abs(strategyam:Concentration(1) - math.sqrt(0.5) / 2) < 1e-9)
		end)

		it("draws the lanes and the flags only when asked", function()
			strategyam = newWorld({ { id = 1 } }, { [1] = { 1000, 3000 }, [ENEMY] = { 9240, 3000 } })
			strategyam:DrawDebug()
			assert.same({}, world.drawings)

			strategyam.drawDebug = true
			strategyam:DrawDebug()
			assert.same({ "EraseAll", 8 }, world.drawings[1])
			assert.same({ "DrawLine", "DrawPoint" }, { world.drawings[2][1], world.drawings[3][1] })
		end)
	end)

	describe("the reactions", function()
		local strategyam ---@type table

		before_each(function()
			strategyam = newWorld(
				{ { id = 1 } },
				{ [1] = { 1000, 3000 }, [2] = { 1000, 7000 }, [ENEMY] = { 9240, 3000 } }
			)
		end)

		local function event(module, team, kind, DATA)
			module:AddEvent(team, kind, DATA)
		end

		local function orders(team)
			local OUT = {}
			for _, ORDER in ipairs(strategyam:Orders(team or 1)) do
				OUT[#OUT + 1] = ORDER.kind
					.. ":"
					.. (ORDER.size or ORDER.type or ORDER.project or "")
					.. ":"
					.. ORDER.level
			end
			return OUT
		end

		it("answer enemy planes without air of ours with antiair, light at once then heavy, once", function()
			event(enemyam, ENEMY, "class", { class = "bomber", name = "plane" })
			assert.same({ "antiair:light:urgent", "antiair:heavy:high" }, orders())
			event(enemyam, ENEMY, "class", { class = "armedAir", name = "fighter" })
			assert.equal(2, #orders())
			assert.same(
				{ "[SGO strategy] react enemyAir -> antiair:light urgent team 1" },
				{ lines("[SGO strategy] react")[1] }
			)
		end)

		it("answer no enemy planes when an ally has a lab of planes", function()
			world.DEFS[world.ids.airlab].BUILDS = { "fighter" }
			world:place(10, "airlab", 2, 1)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.airlab, 2)
			event(enemyam, ENEMY, "class", { class = "bomber", name = "plane" })
			assert.same({}, orders())
		end)

		it("answer a nuclear silo with an antinuke at once, until the alliance has one", function()
			world:place(20, "silo", ENEMY, 5)
			enemyam:UnitEnteredLos(20, ENEMY, SgoAlly.ALLY, world.ids.silo)
			assert.same({ "bigProject:antinuke:urgent" }, orders())
			alliesam:Player(2).BIG.antinuke = 1
			event(alliesam, 2, "bigProject", { kind = "antinuke", state = "placed" })
			assert.same({}, orders())
		end)

		it("answer units that hide with the intrusion countermeasure, and mines with a sweep where they are", function()
			event(enemyam, ENEMY, "class", { class = "cloak", name = "spy" })
			event(enemyam, ENEMY, "class", { class = "mine", name = "mine", x = 2000, z = 3000 })
			assert.same({ "intrusion::high", "sweep::high" }, orders())
			assert.same({ 2000, 3000 }, { strategyam:Orders(1)[2].x, strategyam:Orders(1)[2].z })
		end)

		it("answer a concentration of the enemy economy with a raid when it is close, until it is gone", function()
			world.ally.enemyam.CLUSTERS = { { zone = 3, metal = 2000, x = 3000, z = 3000 } }
			event(enemyam, ENEMY, "ecoCluster", { zone = 3, metal = 2000, x = 3000, z = 3000, state = "new" })
			event(enemyam, ENEMY, "ecoCluster", { zone = 3, metal = 3000, x = 3000, z = 3000, state = "grown" })
			assert.same({ "raid::normal" }, orders())

			world.ally.enemyam.CLUSTERS = {}
			event(enemyam, ENEMY, "class", { class = "T2", name = "tank" })
			assert.same({}, orders())
		end)

		it("raid a concentration within 0.26 of the diagonal of the map from our closest start", function()
			local reach = 0.26 * math.sqrt(2) * 10240 -- 3765
			strategyam.BASE[1] = world.env.StrategyAM.FlagsOf("air") -- farther, a bomb
			strategyam:refresh()
			assert.equal("raid", (strategyam:ClusterAnswer(1000 + reach - 10, 3000)))
			assert.equal("bomb", (strategyam:ClusterAnswer(1000 + reach + 10, 3000)))
		end)

		it("answer a far concentration with a bomb if a team has air, else a long range cannon in range", function()
			strategyam.BASE[1] = world.env.StrategyAM.FlagsOf("air")
			world.ally.enemyam.CLUSTERS = { { zone = 3 }, { zone = 4 } }
			strategyam:refresh() -- the flags of the role at once
			event(enemyam, ENEMY, "ecoCluster", { zone = 3, metal = 2000, x = 9000, z = 3000, state = "new" })
			assert.same({ "bomb::normal" }, orders()) -- air: the mission bomb of MilitaryTM (T81)

			strategyam.BASE[1] = world.env.StrategyAM.FlagsOf("front")
			strategyam:refresh()
			strategyam.ORDERS[1] = {}
			strategyam.LRPC_RANGE = 9000
			alliesam:Player(1).level = 2
			event(enemyam, ENEMY, "ecoCluster", { zone = 4, metal = 2000, x = 9000, z = 3000, state = "new" })
			assert.same({ "lrpc::normal" }, orders())
		end)

		it("answer the damage to us with the defence against the type of the attacker", function()
			event(
				alliesam,
				1,
				"bigDamage",
				{ direction = "received", metal = 1000, x = 1, z = 1, attacker = "fighter" }
			)
			event(enemyam, ENEMY, "unknownHit", { name = "ship", level = 1, hit = 1, x = 1, z = 1 })
			event(enemyam, ENEMY, "unknownHit", { name = "tank", level = 1, hit = 2, x = 1000, z = 3000 })
			event(alliesam, 1, "bigDamage", { direction = "received", metal = 1000, x = 1, z = 1, attacker = "plane" })
			assert.same({ "defence:antiair:high", "defence:naval:high", "defence:ground:high" }, orders())
			world.DEFS[world.ids.tank].maxRange = 1200
			strategyam.ORDERS[1] = {}
			event(enemyam, ENEMY, "unknownHit", { name = "tank", level = 1, hit = 1, x = 1, z = 1 })
			assert.same({ "defence:shield:high" }, orders())
		end)

		it("push eco while our energy is two tiers behind the best enemy, and let it go after", function()
			enemyam:Player(ENEMY).energyTier = 3
			alliesam:Player(1).energyTier = 1
			event(enemyam, ENEMY, "energyTier", { tier = 3 })
			assert.same({ 80, 20 }, { strategyam:Flags(1).front, strategyam:Flags(1).eco })
			alliesam:Player(1).energyTier = 2
			event(alliesam, 1, "energyTier", { tier = 2 })
			assert.same({ 100, 0 }, { strategyam:Flags(1).front, strategyam:Flags(1).eco })
		end)

		it(
			"push air while no enemy antiair is seen and we have air, and the front while we alone have level 2",
			function()
				strategyam.BASE[1] = world.env.StrategyAM.FlagsOf("air")
				event(enemyam, ENEMY, "lab", { kind = "bot", level = 1, state = "seen" })
				assert.equal(100, strategyam:Flags(1).air) -- 100 already

				alliesam:Player(1).level = 2
				event(alliesam, 1, "tier", { level = 2 })
				assert.same({ 80, 20 }, { strategyam:Flags(1).air, strategyam:Flags(1).front })
				enemyam:Player(ENEMY).level = 2
				event(enemyam, ENEMY, "tier", { level = 2 })
				assert.same({ 100, 0 }, { strategyam:Flags(1).air, strategyam:Flags(1).front })
			end
		)

		-- an enemy plane enters the los of the alliance
		local function planeSeen(id)
			world:place(id, "fighter", ENEMY, 1)
			enemyam:UnitEnteredLos(id, ENEMY, 1, world.ids.fighter)
		end

		it("hold the antiair at its least without enemy planes for NO_AIR_MINUTES", function()
			world.frame = 10 * 1800
			event(enemyam, ENEMY, "lab", { kind = "bot", level = 1, state = "seen" })
			assert.same({ "antiair::hold" }, orders())
			planeSeen(20)
			assert.equal(world.frame, strategyam:LastAir()) -- from EnemyAM
			event(enemyam, ENEMY, "class", { class = "armedAir", name = "fighter" })
			assert.same({ "antiair:light:urgent", "antiair:heavy:high" }, orders())
		end)

		it("look at the timed rows at their turn too: no plane seen for NO_AIR_MINUTES, then one seen", function()
			world.frame = 10 * 1800 - 1
			strategyam:Update()
			assert.same({}, orders())
			world.frame = 10 * 1800
			strategyam:Update() -- no event
			assert.same({ "antiair::hold" }, orders())
			world.frame = world.frame + 30
			enemyam.lastAir = world.frame -- EnemyAM counted a plane in the air
			strategyam:Update()
			assert.same({}, orders())
		end)

		describe("with a place", function()
			-- a builder of team 1 at 1000, 1000, at 100 elmos a second: the one that carries out a defence
			before_each(function()
				alliesam.List = function(_, team, key)
					return team == 1 and key == "con" and { { UNIT = { speed = 100 }, x = 1000, z = 1000 } } or {}
				end
			end)

			local function hit(x, z)
				event(enemyam, ENEMY, "unknownHit", { name = "tank", level = 1, hit = 1, x = x, z = z })
			end

			it("expire when who carries them out could have been there, and leave a trace", function()
				world.frame = 100
				hit(1000, 3000)
				assert.same({ "defence:ground:high" }, orders())
				strategyam:Update()
				assert.equal(100 + 600, strategyam:Orders(1)[1].expires) -- 2000 elmos at 100: 20 s
				world.frame = 699
				strategyam:Update()
				assert.equal(1, #orders())
				world.frame = 700
				strategyam:Update()
				assert.same({}, orders())
				assert.equal(1, #lines("[SGO strategy] expire defence:ground team 1"))
				hit(1000, 3000) -- the trace holds as long again
				assert.same({}, orders())
				world.frame = 1300
				hit(1000, 3000)
				assert.same({ "defence:ground:high" }, orders())
			end)

			it("move to the place of a new event of their key, and their time starts again", function()
				world.frame = 100
				hit(1000, 3000)
				strategyam:Update()
				world.frame = 400
				hit(1000, 2500)
				local ORDER = strategyam:Orders(1)[1]
				assert.same({ 1000, 2500, 400, 100 }, { ORDER.x, ORDER.z, ORDER.given, ORDER.since })
				strategyam:Update()
				assert.equal(400 + 450, ORDER.expires)
				assert.equal(1, #lines("[SGO strategy] move defence:ground team 1"))
			end)

			it("do not expire once taken, nor without who carries them out", function()
				world.frame = 100
				hit(1000, 3000)
				strategyam:Taken(1, "defence:ground")
				world.frame = 10000
				strategyam:Update()
				assert.equal(1, #orders())
				alliesam.List = function()
					return {}
				end
				strategyam:Close(1, "defence:ground")
				hit(1000, 3000)
				strategyam:Update()
				assert.same({ true, 1 }, { strategyam:Orders(1)[1].expires == nil, #orders() })
			end)
		end)

		it("open one big project at a time with the energy of the alliance high and metal held", function()
			alliesam:Player(1).energy, alliesam:Player(2).energy = 4000, 4000
			alliesam:Player(1).metalHeld = 0.6
			event(alliesam, 1, "energyTier", { tier = 4 })
			assert.same({ "bigProject:lrpc:normal" }, orders())

			alliesam:Player(1).BIG.lrpc = 1
			event(alliesam, 1, "bigProject", { kind = "lrpc", state = "placed" })
			assert.same({ "bigProject:experimental:normal" }, orders())
			assert.equal(1, #lines("[SGO strategy] close"))
		end)
	end)

	it("ranks the levels of an order: urgent, high, normal, hold", function()
		newWorld({ { id = 1 } }, {})
		local RANK = world.env.StrategyReactions.LEVEL_RANK
		assert.is_true(RANK.urgent < RANK.high and RANK.high < RANK.normal and RANK.normal < RANK.hold)
	end)
end)
