---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ALLY, ENEMY = SgoAlly.ALLY, SgoAlly.ENEMY_TEAM
local LAND, DEEP, SHALLOW = SgoAlly.LAND, SgoAlly.DEEP, SgoAlly.SHALLOW
local LAYERS = { "G", "A", "S", "W" }

describe("SGO ThreatAM", function()
	local threatam ---@type table
	local enemyam ---@type table
	local world ---@type table

	before_each(function()
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM")
		threatam = SgoAlly.add(world, "threat_am", "ThreatAM")
	end)

	local function unitOf(name)
		return world.DEFS[world.ids[name]]
	end

	-- an enemy seen, through the events of EnemyAM
	local function seen(unitID, name, i)
		world:place(unitID, name, ENEMY, i)
		enemyam:UnitEnteredLos(unitID, ENEMY, ALLY, world.ids[name])
	end

	local function dead(unitID)
		enemyam:UnitDead(world:engineUnit(unitID))
	end

	-- a round: EnemyAM counts, then a turn for every layer
	local function round()
		enemyam:Update()
		for _ = 1, 4 do
			threatam:threatStep()
		end
	end

	local function values(THREAT) -- a copy of its four layers
		local copy = {}
		for _, layer in ipairs(LAYERS) do
			copy[layer] = { unpack(THREAT[layer].VALUES) }
		end
		return copy
	end

	-- the dense layers that a Spread for every unit would give: { name, cell } ...
	local function spreadOneByOne(list)
		local THREAT = {}
		for _, layer in ipairs(LAYERS) do
			THREAT[layer] = world.grid:NewDense()
			for _, unit in ipairs(list) do
				local UNIT = unitOf(unit[1])
				if UNIT.RANGE[layer] > 0 then
					local range = math.ceil(UNIT.RANGE[layer] / 256)
					world.grid:Spread(THREAT[layer], unit[2], UNIT.metalCost, range, 1)
				end
			end
		end
		return values(THREAT)
	end

	local function at(THREAT, i)
		return SgoAlly.gasw({ G = THREAT.G:Get(i), A = THREAT.A:Get(i), S = THREAT.S:Get(i), W = THREAT.W:Get(i) })
	end

	it("is an ally module named threatam", function()
		assert.same({ "ThreatAM", "threatam", "ally" }, { threatam:Name(), threatam:internalName(), threatam:Scope() })
	end)

	it("does a step every Schedule.STEP frames, whatever the period of its turns", function()
		assert.equal(57, world.env.Schedule.STEP) -- a turn of the 8v8 before the calendar
		local stepsAt = SgoAlly.stepsAt
		assert.same({ 1, 1, 1 }, stepsAt(world, threatam, { 0, 57, 114 }, "threatStep")) -- the 8v8 before the calendar: as then
		assert.same(
			{ 0, 0, 0, 1, 0, 0, 0, 1 },
			stepsAt(world, threatam, { 129, 144, 159, 174, 189, 204, 219, 234 }, "threatStep")
		)
		assert.same({ 2, 3, 3 }, stepsAt(world, threatam, { 384, 534, 684 }, "threatStep")) -- every 150 frames
	end)

	describe("THREAT_STATIC", function()
		it("has the metal of a building everywhere in its range, in the layers it hits", function()
			seen(20, "turret", LAND) -- range 500: 2 cells

			assert.same({ 300, 0, 0, 300 }, at(threatam.THREAT_STATIC, LAND))
			assert.same({ 300, 0, 0, 300 }, at(threatam.THREAT_STATIC, world.grid:GridToIndex(3, 1)))
			assert.same({ 300, 0, 0, 300 }, at(threatam.THREAT_STATIC, world.grid:GridToIndex(2, 2)))
			assert.same({ 0, 0, 0, 0 }, at(threatam.THREAT_STATIC, world.grid:GridToIndex(4, 1)))
			assert.same({ 0, 0, 0, 0 }, at(threatam.THREAT_STATIC, world.grid:GridToIndex(3, 2)))
			assert.same(spreadOneByOne({ { "turret", LAND } }), values(threatam.THREAT_STATIC))
		end)

		it("has the torpedoes in S and W, and the depth charges only in S", function()
			seen(20, "torpedoes", LAND)
			assert.same({ 0, 0, 180, 180 }, at(threatam.THREAT_STATIC, LAND))

			unitOf("charges").isImmobile = true
			seen(21, "charges", LAND)
			assert.same({ 0, 0, 1080, 180 }, at(threatam.THREAT_STATIC, LAND))
		end)

		it("tells ControlAM the cells that come to or go back to 0, by layer, and only those", function()
			local function sorted(list)
				table.sort(list)
				return list
			end
			local cells = { 1, 2, 3, 4, 5, 7 }
			seen(20, "turret", LAND)
			seen(21, "turret", LAND)
			dead(20)
			dead(21)

			assert.equal(4, #world.changed)
			assert.same(
				{ cells, {}, {}, cells },
				{ sorted(world.changed[1].G), world.changed[1].A, world.changed[1].S, sorted(world.changed[1].W) }
			)
			assert.same(
				{ {}, {}, {}, {} },
				{ world.changed[2].G, world.changed[2].W, world.changed[3].G, world.changed[3].W }
			)
			assert.same({ cells, cells }, { sorted(world.changed[4].G), sorted(world.changed[4].W) })
			assert.same({}, threatam.THREAT_CHANGED.G)
		end)

		it("has a building that is being built, whole", function()
			seen(20, "turret", LAND)
			world.units[20].nanoframe = true
			world:place(21, "flak", ENEMY, LAND).nanoframe = true
			enemyam:UnitEnteredLos(21, ENEMY, ALLY, world.ids.flak)

			assert.same({ 300, 400, 0, 300 }, at(threatam.THREAT_STATIC, LAND))
		end)

		it("adds every building to the others, and an unarmed one adds nothing", function()
			local list = { { "turret", LAND }, { "flak", 6 }, { "torpedoes", DEEP }, { "turret", 6 }, { "lab", 5 } }
			for unitID, unit in ipairs(list) do
				seen(unitID, unit[1], unit[2])
			end

			assert.same(spreadOneByOne(list), values(threatam.THREAT_STATIC))
			assert.same(spreadOneByOne({}), values(threatam.THREAT_MOBILE))
		end)

		it("is as before a building that died, and 0 when all of them did", function()
			seen(20, "turret", LAND)
			seen(21, "flak", 6)
			local before = values(threatam.THREAT_STATIC)
			seen(22, "turret", 6)
			seen(23, "torpedoes", 6)
			dead(22)
			dead(23)
			assert.same(before, values(threatam.THREAT_STATIC))

			dead(20)
			dead(21)
			assert.same(spreadOneByOne({}), values(threatam.THREAT_STATIC))
		end)

		it("takes back to 0 what the floats leave", function()
			local TURRET = unitOf("turret")
			TURRET.THREAT.G = 0.1
			for unitID = 1, 12 do
				seen(unitID, "turret", unitID)
			end
			threatam.THREAT_STATIC.G:Add(6, 0.3)
			threatam.THREAT_STATIC.G:Add(7, -0.3)
			for unitID = 1, 12 do
				dead(unitID)
			end

			assert.same(spreadOneByOne({}), values(threatam.THREAT_STATIC))
		end)
	end)

	describe("THREAT_MOBILE", function()
		local MIXED = {}
		for n, name in ipairs({ "tank", "tank", "ship", "commander", "con", "plane", "sub", "tank", "ship", "charges" }) do
			for k = 0, 2 do
				MIXED[#MIXED + 1] = { name, (n * 5 + k * k * 3) % 12 + 1 }
			end
		end

		it("is the sum of a Spread for every unit, with one for every cell, layer and range", function()
			for unitID, unit in ipairs(MIXED) do
				seen(unitID, unit[1], unit[2])
			end
			local hits, spreads, done = 0, 0, {}
			for _, unit in ipairs(MIXED) do
				local UNIT = unitOf(unit[1])
				for _, layer in ipairs(LAYERS) do
					local key = layer .. math.ceil(UNIT.RANGE[layer] / 256) .. "-" .. unit[2]
					hits = hits + (UNIT.RANGE[layer] > 0 and 1 or 0)
					if UNIT.RANGE[layer] > 0 and not done[key] then
						done[key] = true
						spreads = spreads + 1
					end
				end
			end
			local gridSpread, calls = world.grid.Spread, 0
			world.grid.Spread = function(...)
				calls = calls + 1
				return gridSpread(...)
			end
			round()
			world.grid.Spread = nil

			assert.same(spreadOneByOne(MIXED), values(threatam.THREAT_MOBILE))
			assert.same(spreadOneByOne({}), values(threatam.THREAT_STATIC))
			assert.is_true(spreads < hits)
			assert.equal(spreads, calls)
		end)

		it("starts again every round: what moved or died leaves nothing behind", function()
			for unitID, unit in ipairs(MIXED) do
				seen(unitID, unit[1], unit[2])
			end
			round()
			round()
			assert.same(spreadOneByOne(MIXED), values(threatam.THREAT_MOBILE))

			for unitID = 2, #MIXED do
				dead(unitID)
			end
			world:place(1, "tank", ENEMY, 5)
			round()
			assert.same(spreadOneByOne({ { "tank", 5 } }), values(threatam.THREAT_MOBILE))

			dead(1)
			round()
			assert.same(spreadOneByOne({}), values(threatam.THREAT_MOBILE))
		end)

		it("makes again one layer a turn, S, G, A and then W, of the units there were at the first", function()
			seen(10, "commander", 6)
			seen(11, "plane", 6)
			unitOf("plane").RANGE = { G = 0, A = 300, S = 0, W = 0 }
			unitOf("plane").THREAT = { G = 0, A = 80, S = 0, W = 0 }
			enemyam:Update()

			threatam:threatStep()
			assert.same({ 0, 0, 2700, 0 }, at(threatam.THREAT_MOBILE, 6))
			seen(12, "tank", 6)
			enemyam:Update()
			threatam:threatStep()
			assert.same({ 2700, 0, 2700, 0 }, at(threatam.THREAT_MOBILE, 6))
			threatam:threatStep()
			assert.same({ 2700, 80, 2700, 0 }, at(threatam.THREAT_MOBILE, 6))
			threatam:threatStep()
			assert.same({ 2700, 80, 2700, 2700 }, at(threatam.THREAT_MOBILE, 6))

			round()
			assert.same({ 2800, 80, 2700, 2800 }, at(threatam.THREAT_MOBILE, 6))
		end)

		it("touches only the cells of the last round", function()
			seen(10, "tank", LAND) -- range 300: 2 cells
			round()
			local G, TOUCHED = threatam.THREAT_MOBILE.G, threatam.TOUCHED
			local set, cells = G.Set, {}
			G.Set = function(layer, i, value)
				cells[#cells + 1] = i
				set(layer, i, value)
			end
			round()
			G.Set = nil

			table.sort(cells)
			assert.same({ 1, 2, 3, 4, 5, 7 }, cells)
			assert.same({ 6, 0, 0, 6 }, { #TOUCHED.G, #TOUCHED.A, #TOUCHED.S, #TOUCHED.W })
			assert.same({}, threatam.GROUPS.G[1].CELLS)
		end)

		it("has an enemy that hit a builder of ours out of the los and the radar, where it hit from", function()
			local damageam = SgoAlly.add(world, "damage_am", "DamageAM")
			world:place(10, "con", 1, LAND)
			world:place(30, "tank", ENEMY, 5)
			damageam:UnitDamaged(world:engineUnit(10), world:engineUnit(30), {
				paralyzer = false,
				Damage = function()
					return 50
				end,
				DamageType = function()
					return 4
				end,
			})
			round()
			assert.same(spreadOneByOne({ { "tank", 5 } }), values(threatam.THREAT_MOBILE))
		end)

		it("takes a dot of the radar for the guess of EnemyAM, in its layer, with a range of 3 cells", function()
			world.frame = 1800
			world:place(10, "tank", ENEMY, LAND, 61)
			enemyam:UnitEnteredRadar(10, ENEMY)
			round()

			assert.same({ 0, 120, 0, 0 }, at(threatam.THREAT_MOBILE, LAND))
			assert.same({ 0, 120, 0, 0 }, at(threatam.THREAT_MOBILE, world.grid:GridToIndex(4, 1)))
			assert.same({ 0, 0, 0, 0 }, at(threatam.THREAT_MOBILE, world.grid:GridToIndex(4, 2)))
		end)

		it(
			"takes a dot of the radar on the ground for G, on the water for W, under it for S and W, in the air for A",
			function()
				world.frame = 1800
				world.groundAt = function(x)
					return x > 3 * 256 and -50 or 10
				end
				local cases = { -- the cell, the height of the dot, the threat in it
					{ LAND, 10, { 120, 0, 0, 0 } },
					{ DEEP, -2, { 0, 0, 0, 120 } },
					{ SHALLOW, -40, { 0, 0, 120, 120 } },
					{ 5, 70, { 0, 120, 0, 0 } },
				}
				for unitID, case in ipairs(cases) do
					world:place(unitID, "tank", ENEMY, case[1], case[2])
					enemyam:UnitEnteredRadar(unitID, ENEMY)
					round()
					assert.same(case[3], at(threatam.THREAT_MOBILE, case[1]), unitID)
					dead(unitID)
					round()
					assert.same(spreadOneByOne({}), values(threatam.THREAT_MOBILE))
				end
			end
		)

		it("takes what EnemyAM has not counted yet, or out of the map, for nothing", function()
			seen(10, "tank", LAND)
			for _ = 1, 4 do
				threatam:threatStep()
			end
			assert.same(spreadOneByOne({}), values(threatam.THREAT_MOBILE))

			round()
			world.units[10].x = -50
			round()
			assert.same(spreadOneByOne({}), values(threatam.THREAT_MOBILE))
		end)
	end)

	describe("ThreatFor", function()
		before_each(function()
			for n, layer in ipairs(LAYERS) do
				for i = 1, 12 do
					threatam.THREAT_STATIC[layer]:Set(i, 10 ^ (n - 1))
					threatam.THREAT_MOBILE[layer]:Set(i, 2 * 10 ^ (n - 1))
				end
			end
		end)

		local G, A, S, W = 3, 30, 300, 3000 -- static and mobile

		local function threatFor(name, i)
			return threatam:ThreatFor(unitOf(name), i)
		end

		it(
			"RoadCosts: the metal of the turrets that cover a cell, AVOID_COST where only mobiles shoot (order 33)",
			function()
				threatam.THREAT_STATIC.G:Set(LAND, 300.7)
				assert.equal(300, threatam:RoadCosts(unitOf("tank")):Get(LAND))
				threatam.THREAT_STATIC.G:Set(LAND, 0.4) -- what the floats leave: only the mobiles
				assert.equal(threatam.AVOID_COST, threatam:RoadCosts(unitOf("con")):Get(LAND))
				threatam.THREAT_MOBILE.G:Set(LAND, 0)
				assert.equal(0, threatam:RoadCosts(unitOf("commander")):Get(LAND))
			end
		)

		it("gives a plane what hits the air, and a submarine what hits the submerged", function()
			assert.same({ A, A }, { threatFor("plane", LAND), threatFor("plane", DEEP) })
			assert.equal(S, threatFor("sub", DEEP))
		end)

		it("gives an amphibious unit or a building of layer X what its water says: none, shallow or deep", function()
			for _, name in ipairs({ "amphibious", "commander", "mex" }) do
				assert.same({ G, W, S }, { threatFor(name, LAND), threatFor(name, SHALLOW), threatFor(name, DEEP) })
			end
		end)

		it("gives a ship and a building that floats what hits the afloat, and nothing else", function()
			for _, name in ipairs({ "ship", "charges", "torpedoes" }) do
				assert.same({ W, W }, { threatFor(name, DEEP), threatFor(name, SHALLOW) })
			end
		end)

		it("gives everything else what hits the surface, a hover too", function()
			for _, name in ipairs({ "hover", "tank", "con", "turret", "lab" }) do
				local threats = { threatFor(name, LAND), threatFor(name, SHALLOW), threatFor(name, DEEP) }
				assert.same({ G, G, G }, threats)
			end
		end)

		it("gives a mobile unit that only goes in the water, not a ship, what hits the surface", function()
			unitOf("hover").needsWater = true
			assert.equal(G, threatFor("hover", DEEP))
		end)
	end)

	describe("Outweighs", function() -- a builder of the team 1 goes 1000 elmos to the east
		local ours ---@type table[]

		before_each(function()
			ours = {}
			world.ally.alliesam = { ALL = ours }
		end)

		local function outweighs()
			return threatam:Outweighs(1, { speed = 100 }, 0, 100, 1000, 100) -- 10 seconds
		end

		local function enemy(x, z, UNIT)
			table.insert(enemyam.LIST, { x = x, z = z, UNIT = UNIT })
		end

		local function army(unitID, team, x, SET)
			local UNIT = { metalCost = 300, speed = 50, RANGE = { G = 300 }, mtype = "bot" }
			for key, value in pairs(SET or {}) do
				UNIT[key] = value
			end
			world:place(unitID, "tank", team, LAND)
			world.units[unitID].x, world.units[unitID].z = x, 100
			table.insert(ours, { id = unitID, team = team, UNIT = UNIT, finished = true })
		end

		it("is true with no enemy that reaches the place or the road", function()
			assert.is_true(outweighs())
			enemy(500, 501, { metalCost = 200, RANGE = { G = 400 } })
			enemy(500, 100, { metalCost = 200, RANGE = { G = 0 } })
			assert.is_true(outweighs())
		end)

		it("weighs an enemy on the road against our army that arrives first, of our team only", function()
			enemy(500, 500, { metalCost = 200, RANGE = { G = 400 } })
			assert.is_false(outweighs())
			army(30, 1, 499) -- after the builder
			army(31, 2, 900) -- of an ally
			army(32, 1, 900, { isBuilder = true })
			army(33, 1, 900, { isImmobile = true })
			army(34, 1, 900, { mtype = "air" })
			assert.is_false(outweighs())
			army(35, 1, 501)
			assert.is_true(outweighs())
			enemy(1000, 100, { metalCost = 100, RANGE = { G = 400 } }) -- as much as ours: not more
			assert.is_false(outweighs())
		end)

		it("counts a dot of the radar within 600 elmos", function()
			enemyam.DotMetal = function()
				return 150
			end
			enemy(1000, 701)
			assert.is_true(outweighs())
			enemy(1000, 700)
			assert.is_false(outweighs())
			army(30, 1, 900)
			assert.is_true(outweighs())
		end)
	end)

	it("draws only when asked, once a round, the cells with threat", function()
		seen(10, "tank", LAND)
		seen(20, "torpedoes", DEEP)
		round()
		assert.same({}, world.drawings)

		threatam.drawDebug = true
		round()
		assert.same({ "EraseAll", 4 }, world.drawings[1])
		assert.equal(1 + 6 + 3, #world.drawings)
		for n = 2, #world.drawings do
			assert.equal(4, world.drawings[n][7])
		end
		local labels = {}
		for n = 2, #world.drawings do
			labels[world.drawings[n][5]] = true
		end
		assert.is_true(labels[" mobile G100 A0 S0 W100"])
		assert.is_true(labels["static G0 A0 S180 W180 mobile G0 A0 S0 W0"])

		dead(10)
		dead(20)
		threatam.THREAT_STATIC.W:Set(LAND, 7)
		world.drawings = {}
		round()
		assert.equal(1 + 1, #world.drawings)
	end)
end)
