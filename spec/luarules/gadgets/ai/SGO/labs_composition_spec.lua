---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- LabsTM (labs_composition.lua) on the units of armlab with the data of the game (spec/support/sgo_team.lua): which unit a lot of the
-- army or of the scouts is, and how many, against the enemies of the world
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local LAB_ID = 600
local ENEMY_START = "896 640" -- the start of the enemy in the world: the only target while nothing is seen

describe("SGO LabsTM, the composition of a lot", function()
	local world ---@type table
	local labstm ---@type table
	local ids ---@type table<string, integer>
	local rec ---@type table the lab, as LabsTM keeps it
	local TAKEN = {} ---@type table<string, table> the units that noRoles took out of the table of the roles

	before_each(function()
		world = SgoTeam.new({})
		ids = world.ids
		world.env.math.random = function() -- the draw takes the best
			return 0
		end
		SgoTeam.load(world)
		world.ai.enemyam.STARTS[SgoTeam.ENEMY_TEAM] = world.starts[SgoTeam.ENEMY_TEAM]
		labstm = SgoTeam.loadLabs(world)
		SgoTeam.place(world, LAB_ID, "armlab", world.grid:GridToIndex(2, 2))
		rec = { id = LAB_ID, UNIT = world.DEFS[ids.armlab] }
	end)

	after_each(function()
		for name, ROLES in pairs(TAKEN) do
			world.env.UnitRoles.UNITS[name], TAKEN[name] = ROLES, nil
		end
	end)

	-- the army of armlab out of the table of the roles: the vote of the army is for when the roles give nobody
	local function noRoles()
		local UNITS = world.env.UnitRoles.UNITS
		for _, name in ipairs({ "armpw", "armham", "armrock", "armwar", "armjeth" }) do
			TAKEN[name], UNITS[name] = UNITS[name], nil
		end
	end

	local function income(metal)
		world.ai.economytm.NOW.metal.income = metal
	end

	-- the name of the unit chosen for a lot of the purpose, and how many; nil if none
	local function choose(purpose)
		local defId, count = labstm:Choose(rec, purpose or "army")
		return defId and world.DEFS[defId].name, count
	end

	-- the record of the candidate of the last choice
	local function recordOf(name)
		for n = 1, labstm.recordCount do
			local RECORD = labstm.RECORDS[n]
			if RECORD.UNIT.name == name then
				return RECORD
			end
		end
	end

	-- what the curve of a consideration gave a candidate in the last choice
	local function result(name, input)
		local RECORD = recordOf(name)
		for k, C in ipairs(world.env.LabsTM.CONSIDERATIONS.army) do
			if C.input == input then
				return RECORD.RESULTS[k]
			end
		end
	end

	local function enemy(layer, metal)
		local list = world.enemies
		list[#list + 1] = { id = #list + 1, UNIT = { metalCost = metal }, layer = layer, INDEX = 1, x = 900, z = 640 }
	end

	it("has these scores, to the last digit, in this order, and this draw", function()
		local function scores()
			local LIST = {}
			for n = 1, labstm.recordCount do
				local RECORD = labstm.RECORDS[n]
				LIST[n] = { RECORD.UNIT.name, RECORD.score }
			end
			return LIST
		end
		noRoles()
		income(20)
		assert.same({ "armpw", 5 }, { choose() })
		assert.same({
			{ "armpw", 0.92351851851851841 },
			{ "armham", 0.17998090185676396 },
			{ "armrock", 0.12613669406896549 },
			{ "armwar", 0.054947300229885067 },
			{ "armjeth", 0 },
		}, scores())
		enemy("G", 300)
		enemy("A", 100)
		choose()
		assert.same({
			{ "armpw", 0.92351851851851841 },
			{ "armham", 0.17998090185676396 },
			{ "armrock", 0.12613669406896549 },
			{ "armwar", 0.054947300229885081 },
			{ "armjeth", 0.023890474666666661 },
		}, scores())
		local DRAWN = {}
		for n, r in ipairs({ 0.6, 0.75, 0.9, 0.99 }) do
			world.env.math.random = function()
				return r
			end
			DRAWN[n] = (choose())
		end
		assert.same({ "armpw", "armpw", "armrock", "armrock" }, DRAWN)
	end)

	-- order 112 (pandaro): while the group of raiders lacks some, raiders only, a lot at most
	it("while the group of raiders lacks metal only raiders, as many as fill it; else the lots of before", function()
		local lacks = 0
		world.ai.raidertm.GuardLacks = function()
			return lacks
		end
		local PAWN = world.DEFS[ids.armpw]
		PAWN.raider = true
		assert.same({ "armham", 2 }, { choose() }) -- of the roles: two of 130 are the closest to LOT_METAL
		lacks = 1
		assert.same({ "armpw", 1 }, { choose() })
		lacks = PAWN.metalCost
		assert.same({ "armpw", 1 }, { choose() })
		lacks = PAWN.metalCost + 1
		assert.same({ "armpw", 2 }, { choose() })
		lacks = 100 * PAWN.metalCost
		assert.same({ "armpw", labstm:CountOf(PAWN) }, { choose() })
		lacks = -1
		assert.same({ "armham", 2 }, { choose() })
		lacks = 1
		PAWN.raider = false -- the lab makes none
		assert.same({ "armham", 2 }, { choose() })
	end)

	-- order 150 (pandaro): two raiders of the type that the labs make are in the quota
	it("tells the group the type of the raiders, and fills what it lacks once it knows it", function()
		local PAWN = world.DEFS[ids.armpw]
		PAWN.raider = true
		local TOLD, after = nil, 2 * PAWN.metalCost ---@type table?, number
		world.ai.raidertm.RaiderIs = function(_, UNIT)
			TOLD = UNIT
		end
		world.ai.raidertm.GuardLacks = function()
			return TOLD and after or math.huge
		end
		assert.same({ "armpw", 2 }, { choose() })
		assert.equal(PAWN, TOLD)
		TOLD, after = nil, 0 -- of that type it lacks none: a lot of the army
		assert.equal("armham", (choose()))
	end)

	describe("the units", function()
		it("are the army of the lab: with nothing seen, the cheap raider that has the most dps per metal", function()
			noRoles()
			assert.same({ "armpw", 5 }, { choose() })
			local NAMES = {}
			for n = 1, labstm.recordCount do
				NAMES[n] = labstm.RECORDS[n].UNIT.name
			end
			table.sort(NAMES)
			assert.same({ "armham", "armjeth", "armpw", "armrock", "armwar" }, NAMES)
		end)

		it("are the scouts of the lab for a lot of scouts, by their own considerations", function()
			assert.same({ "armflea", 5 }, { choose("scout") })
		end)

		it("are the cheapest of the army for a lot of scouts of a lab without scouts, one, not drawn", function()
			local lotsgm = world.ai.lotsgm
			local candidates = lotsgm.Candidates
			lotsgm.Candidates = function(self, labDefId, purpose)
				if purpose == "scout" then
					return {}
				end
				return candidates(self, labDefId, purpose)
			end
			world.env.math.random = function() -- a draw would take the last of the first TOP
				return 0.99
			end
			assert.same({ "armpw", 1 }, { choose("scout") })
			world.DEFS[ids.armpw].speed = 10 -- the worst scout of them: still the cheapest
			assert.same({ "armpw", 1 }, { choose("scout") })
		end)

		it(
			"are the mobile antiair while the army lacks the metal of it that MilitaryTM wants, else the others",
			function()
				noRoles()
				world.DEFS[ids.armjeth].category = "antiair"
				world.ai.airtm.AAWant = function()
					return 200
				end
				choose()
				assert.same({ 1, 0.5 }, { result("armjeth", "aa"), result("armwar", "aa") }) -- no antiair: lack 1
				local alliesam = world.ai.alliesam
				local COUNTS = alliesam.PURPOSES[SgoTeam.TEAM]
				COUNTS.ARMY_METAL[ids.armjeth], COUNTS.ARMY_METAL[ids.armwar], COUNTS.armyMetal = 150, 850, 1000
				assert.same({ 150, 1000 }, { alliesam:AntiairMetal(SgoTeam.TEAM) })
				choose()
				assert.near(0.5 + 0.5 * 0.25, result("armjeth", "aa"), 1e-9) -- 150 of 200: lack 0.25
				world.ai.airtm.AAWant = function()
					return 0
				end
				choose()
				assert.same({ 0.5, 1 }, { result("armjeth", "aa"), result("armwar", "aa") }) -- no demand: lack 0
			end
		)

		it("of a lab of planes are its bombers when the air wants a bomber (order 77), else its fighters", function()
			local militarytm = world.ai.militarytm
			local CANDIDATES = { ids.armfig, ids.armthund }
			local want = nil ---@type string?
			world.ai.airtm.AirWant = function()
				return want
			end
			local function chosen()
				local LIST, bombing = labstm:airArmy(9999, CANDIDATES)
				return { LIST[1], bombing }
			end
			assert.same({ ids.armfig, false }, chosen()) -- nothing wanted
			want = "fighter"
			assert.same({ ids.armfig, false }, chosen())
			want = "bomber"
			assert.same({ ids.armthund, true }, chosen())
		end)

		it("are the bigger ones once we know who is there and where, but the raiders", function()
			noRoles()
			world.DEFS[ids.armpw].raider = true
			choose()
			assert.same({ 1, 1, 1 }, { result("armpw", "heavy"), result("armham", "heavy"), result("armwar", "heavy") })
			world.ai.scouttm.Known = function()
				return 1
			end
			choose()
			-- 1 - 0.5 * (1 - metal / 270): armwar is the dearest
			assert.same({ 1, 1 }, { result("armpw", "heavy"), result("armwar", "heavy") })
			assert.near(1 - 0.5 * (1 - 130 / 270), result("armham", "heavy"), 1e-9)
		end)

		it("are none for a purpose that the lab does not build", function()
			assert.is_nil(choose("rez"))
			assert.is_nil(choose("nada"))
		end)
	end)

	describe("the dps per metal", function()
		before_each(noRoles)

		it(
			"is on the layers by the part of the mobile enemies in each: with the planes seen comes the antiair",
			function()
				choose()
				assert.are.same({ 0, 0 }, { result("armjeth", "dps"), recordOf("armjeth").score })
				enemy("A", 600)
				assert.same({ "armjeth", 2 }, { choose() })
				assert.are.equal(1, result("armjeth", "dps"))
				assert.are.same({ 0, 0 }, { result("armpw", "dps"), recordOf("armpw").score })
			end
		)

		it("is a veto for all when none hits the enemies seen, with a line once", function()
			enemy("S", 500) -- a submarine: nothing of armlab hits it
			assert.is_nil(choose())
			assert.is_nil(choose())
			local LINES = {}
			for _, line in ipairs(world.echoes) do
				if string.find(line, "none hits", 1, true) then
					LINES[#LINES + 1] = line
				end
			end
			assert.same({
				"[SGO composition] team=1 lab=600 name=armlab frame=0 purpose=army none hits targets=1"
					.. " enemy=G:0.00,A:0.00,S:1.00",
			}, LINES)
		end)

		it("weighs the enemies by their metal, and the dots of the radar by the guess of EnemyAM", function()
			enemy("G", 300)
			enemy("A", 100)
			world.enemies[#world.enemies + 1] = { id = 9, layer = "A", INDEX = 1 } -- a dot: 50
			choose()
			assert.same({ G = 300 / 450, A = 150 / 450, S = 0 }, labstm.LAYER_PARTS)
		end)

		it("is over the best of the candidates", function()
			choose()
			assert.are.equal(1, result("armpw", "dps"))
			assert.near((183.3 / 270) / (90 / 54), result("armwar", "dps"), 1e-9)
		end)
	end)

	describe("the hp per metal", function()
		before_each(noRoles)

		it("is over the best of the candidates", function()
			choose()
			assert.are.equal(1, result("armham", "hp"))
			assert.near(0.3 + 0.7 * (370 / 54) / (1000 / 130), result("armpw", "hp"), 1e-9)
		end)
	end)

	describe("the range", function()
		before_each(noRoles)

		it("counts only with towers seen: then a unit that does not outrange them loses", function()
			choose()
			assert.are.equal(1, result("armpw", "outrange"))
			world.statics[700] = { UNIT = { category = "turret", metalCost = 100, RANGE = { G = 400 } } }
			world.statics[701] = { UNIT = { category = "mex", metalCost = 50, RANGE = { G = 0 } } }
			choose()
			assert.are.equal(400, labstm.towerRange)
			assert.are.equal(0.5, result("armpw", "outrange")) -- 180 elmos
			assert.are.equal(1, result("armrock", "outrange")) -- 475
		end)
	end)

	describe("the cost", function()
		before_each(noRoles)

		it("is in seconds of metal income: the expensive units come with a high income", function()
			income(10)
			choose()
			assert.are.equal(0.2, result("armwar", "cost")) -- 27 seconds
			assert.near(0.2 + 0.8 * (1 - 0.4 / 6), result("armpw", "cost"), 1e-9) -- 5.4 seconds
			income(60)
			choose()
			assert.are.equal(1, result("armwar", "cost")) -- 4.5 seconds
		end)

		it("of an advanced lab goes from 15 to 40 seconds of income (order 33)", function()
			rec.UNIT = setmetatable({ techLevel = 2 }, { __index = world.DEFS[ids.armlab] })
			income(10)
			choose()
			assert.near(0.2 + 0.8 * (40 - 27) / 25, result("armwar", "cost"), 1e-9) -- 27 seconds
			assert.are.equal(1, result("armpw", "cost")) -- 5.4 seconds
		end)

		it("raises the score of the expensive unit as the income grows", function()
			income(10)
			choose()
			local poor = recordOf("armwar").score
			income(60)
			choose()
			assert.is_true(recordOf("armwar").score > poor)
		end)
	end)

	describe("the reach", function()
		it("is a veto: a lab whose units reach no target asks nothing, with a line once", function()
			world.unreachable[ENEMY_START] = true
			assert.is_nil(choose())
			assert.is_nil(choose())
			local LINES = {}
			for _, line in ipairs(world.echoes) do
				if string.find(line, "none reaches", 1, true) then
					LINES[#LINES + 1] = line
				end
			end
			assert.same({
				"[SGO composition] team=1 lab=600 name=armlab frame=0 purpose=army none reaches targets=1"
					.. " enemy=G:1.00,A:0.00,S:0.00",
			}, LINES)
		end)

		it("with nothing seen has the bases of the enemy teams alive, not their starts (Players:Base)", function()
			choose()
			assert.equal(1, labstm.targetCount)
			assert.equal(ENEMY_START, labstm.TARGETS[1] .. " " .. labstm.TARGETS[2])
			world.ai.enemyam.Base = function()
				return 700, 300
			end
			choose()
			assert.same({ 1, 700, 300 }, { labstm.targetCount, labstm.TARGETS[1], labstm.TARGETS[2] })
			world.ai.enemyam.DEAD = { [SgoTeam.ENEMY_TEAM] = true }
			choose()
			assert.equal(0, labstm.targetCount)
		end)

		it("is the part of the targets reached: the blobs seen and the points contested, not the bases", function()
			noRoles()
			world.blobs.G = { { POS = { x = 100, z = 100 } } }
			world.blobs.STATIC = { { POS = { x = 200, z = 100 } } }
			world.points = {
				{ territory = "contested", POS = { x = 300, z = 100 } },
				{ territory = "ours", POS = { x = 400, z = 100 } },
			}
			world.unreachable["100 100"] = true
			choose()
			assert.are.equal(3, labstm.targetCount)
			assert.are.equal(2 / 3, labstm:reachOf(world.DEFS[ids.armpw]))
			assert.are.equal(1, result("armpw", "reach"))
		end)

		-- order 121 (pandaro)
		it("is of every ship by its own range, for the targets on land; of the others by mtype, as before", function()
			choose()
			world.stuck = { shp = true, bot = true }
			world.shore = 400
			for key in pairs(labstm.REACH) do
				labstm.REACH[key] = nil
			end
			local NEAR = { defId = 9001, mtype = "shp", RANGE = { G = 280 } }
			local FAR = { defId = 9002, mtype = "shp", RANGE = { G = 470 } }
			assert.same({ 0, 1, 0 }, {
				labstm:reachOf(NEAR),
				labstm:reachOf(FAR),
				labstm:reachOf(world.DEFS[ids.armpw]),
			})
			assert.same({ [9001] = 0, [9002] = 1, bot = 0 }, labstm.REACH)
		end)
	end)

	describe("the returns", function()
		local METAL ---@type table<string, number>

		before_each(function()
			noRoles()
			METAL = {}
			world.ai.alliesam.ArmyMetal = function(_, _, defId)
				local total = 0 ---@type number
				for _, metal in pairs(METAL) do
					total = total + metal
				end
				return METAL[world.DEFS[defId].name] or 0, total
			end
		end)

		it("are full without an army", function()
			choose()
			assert.are.equal(1, result("armpw", "returns"))
		end)

		it("diminish with the part of the metal of the army that the unit has, to their floor", function()
			METAL.armpw, METAL.armham = 300, 700 -- 30%: two thirds of the way from 10% to 40%
			choose()
			assert.near(0.1 + 0.9 * (1 - 0.2 / 0.3), result("armpw", "returns"), 1e-9)
			METAL.armpw, METAL.armham = 700, 300
			assert.are_not.equal("armpw", (choose())) -- the best of the others
			assert.are.equal(0.1, result("armpw", "returns"))
			assert.near(0.1 + 0.9 * (1 - 0.2 / 0.3), result("armham", "returns"), 1e-9)
		end)
	end)

	-- in the table of the roles: armpw raider, armham battle, armwar its dearer one, armrock ranged, armjeth aa
	describe("the roles", function()
		local METAL ---@type table<integer, number> the metal of the army by unit

		local function signs(LIST) -- the roles of some units, for this test only
			local UNITS = world.env.UnitRoles.UNITS
			for name, ROLES in pairs(LIST) do
				local before = UNITS[name]
				finally(function()
					UNITS[name] = before
				end)
				UNITS[name] = ROLES
			end
		end

		before_each(function()
			world.env.UnitRoles.ON = true
			METAL = world.ai.alliesam.PURPOSES[SgoTeam.TEAM].ARMY_METAL
			income(20)
		end)

		local function level3() -- the lab, whose units are too dear over 40 seconds of income
			rec.UNIT = setmetatable({ techLevel = 3 }, { __index = world.DEFS[ids.armlab] })
		end

		it("give the role the army has the least metal of, its first unit, and no vote", function()
			assert.same({ "armham", 2 }, { choose() })
			assert.equal(0, labstm.recordCount)
			METAL[ids.armwar] = 270 -- of the battle too
			assert.equal("armrock", (choose()))
			METAL[ids.armrock] = 280
			assert.equal("armham", (choose()))
		end)

		-- order 142, 5 (pandaro)
		it(
			"give the raiders to the group alone: under its quota; past it none, but where they alone get there",
			function()
				local lacks = 0
				world.ai.raidertm.GuardLacks = function()
					return lacks
				end
				world.DEFS[ids.armpw].raider = true
				METAL[ids.armham], METAL[ids.armrock] = 1000, 1000
				assert.are_not.equal("armpw", (choose()))
				lacks = 1
				assert.same({ "armpw", 1 }, { choose() })
				lacks = 0
				labstm.reachOf = function(_, UNIT)
					return UNIT.name == "armpw" and 1 or 0
				end
				assert.same({ "armpw", 5 }, { choose() })
			end
		)

		-- order 142, 6 (pandaro)
		it(
			"give a unit however dear for the income, but in a lab of level 3: there not over 40 seconds of it",
			function()
				income(1)
				for _, level in ipairs({ 1, 2 }) do
					rec.UNIT = setmetatable({ techLevel = level }, { __index = world.DEFS[ids.armlab] })
					METAL[ids.armrock] = nil
					assert.equal("armham", (choose()))
					METAL[ids.armham] = 1
					assert.equal("armrock", (choose()))
					METAL[ids.armham] = nil
				end
				level3()
				for _, CASE in ipairs({ { 3, "armrock" }, { 3.25, "armham" } }) do -- 120 of metal, 130
					income(CASE[1])
					assert.equal(CASE[2], (choose()))
				end
			end
		)

		it("give the dearer unit with the metal over 0.75 of the storage, if the income allows it", function()
			level3()
			income(6) -- 240
			local NOW = world.ai.economytm.NOW
			METAL[ids.armrock] = 100
			NOW.metal.level, NOW.metal.storage = 751, 1000
			assert.equal("armham", (choose())) -- 270 over 240
			income(7)
			assert.equal("armwar", (choose()))
			NOW.metal.level = 750
			assert.equal("armham", (choose()))
		end)

		it("give the cheapest with none admitted, and the antiair while it lacks", function()
			level3()
			income(1)
			assert.equal("armrock", (choose()))
			world.ai.airtm.AAWant = function()
				return 200
			end
			assert.equal("armjeth", (choose()))
			METAL[ids.armjeth] = 200 -- the role counts, whatever its category
			assert.equal("armrock", (choose()))
		end)

		it("give the movers only when no main role has a unit admitted", function()
			level3()
			income(6) -- 240: armwar (270) out
			METAL[ids.armrock] = 100
			signs({ armham = { crosses_water = "first" }, armwar = { tanky = "first" } })
			assert.equal("armrock", (choose()))
			signs({ armrock = { ranged = "out" } })
			assert.equal("armham", (choose()))
		end)

		-- order 141, 6 (pandaro): as the advanced lab of the bots of the Legion where bots do not get, armrock its Arquebus
		-- (ranged double, all_terrain), armham its Telchine (crosses_water)
		it("give the main roles and the movers together where no first of a main role gets there", function()
			signs({
				armrock = { ranged = "double", all_terrain = "first" },
				armham = { crosses_water = "first" },
				armwar = { battle = "first" },
			})
			local ARRIVES = { armrock = true, armham = true }
			labstm.reachOf = function(_, UNIT)
				return ARRIVES[UNIT.name] and 1 or 0
			end
			assert.equal("armrock", (choose()))
			METAL[ids.armrock] = 120
			assert.equal("armham", (choose()))
			METAL[ids.armham] = 130
			assert.equal("armrock", (choose()))
			level3()
			income(6)
			ARRIVES.armwar = true -- a first gets there, too dear now (270 over 240): as before
			assert.equal("armrock", (choose()))
			METAL[ids.armrock] = 1000
			assert.equal("armrock", (choose()))
			income(7) -- not too dear
			assert.equal("armwar", (choose()))
		end)

		it("give the submerged only with something of the enemy known under the water", function()
			level3()
			income(6)
			METAL[ids.armrock] = 100
			signs({ armham = { submerged = "first" } })
			assert.equal("armrock", (choose()))
			enemy("S", 100)
			assert.equal("armham", (choose()))
		end)

		it("give an occasional unit by a chance of one over the army of the lab, never one that is out", function()
			METAL[ids.armrock] = 100
			signs({ armwar = { battle = "occasional" } })
			income(30)
			assert.equal("armwar", (choose())) -- the draw is 0
			world.env.math.random = function()
				return 0.2 -- of five units
			end
			assert.equal("armham", (choose()))
			signs({ armham = { battle = "out" } })
			assert.equal("armrock", (choose()))
		end)

		it("follow the order of the signs", function()
			signs({ armpw = { battle = "standin" }, armrock = { battle = "double" }, armham = { battle = "returns" } })
			local CANDIDATES = { ids.armpw, ids.armrock, ids.armham }
			choose() -- it looks around
			assert.equal(ids.armham, labstm:roleUnit(CANDIDATES, "battle", 1000))
			assert.equal(ids.armrock, labstm:roleUnit(CANDIDATES, "battle", 125))
			assert.equal(ids.armpw, labstm:roleUnit(CANDIDATES, "battle", 100))
			assert.is_nil(labstm:roleUnit(CANDIDATES, "battle", 10))
		end)

		it("leave the vote with none that reaches", function()
			world.unreachable[ENEMY_START] = true
			assert.is_nil(choose())
			assert.equal(5, labstm.recordCount)
		end)

		it("admit a sniper with the energy over 0.75 of the storage, however many there are", function()
			local NOW, SNIPERS = world.ai.economytm.NOW, world.env.UnitRoles.SNIPERS
			finally(function()
				SNIPERS.armwar = nil
			end)
			SNIPERS.armwar = true
			local WAR = world.DEFS[ids.armwar]
			NOW.energy.level, NOW.energy.storage = 760, 1000
			METAL[ids.armpw], METAL[ids.armwar] = 54 * 4, 270 * 6 -- six of 10
			assert.is_true(labstm:admits(WAR))
			NOW.energy.level = 750
			assert.is_false(labstm:admits(WAR))
		end)

		it("give the scout of a lab without scouts, whatever it costs", function()
			signs({ armrock = { scout = "standin" } })
			assert.equal(ids.armrock, labstm:standScout({ ids.armpw, ids.armrock }))
			assert.equal(ids.armpw, labstm:standScout({ ids.armham, ids.armpw }))
		end)

		it("have only names that exist: roles, signs", function()
			local ROLES, SIGNS = {}, { dearer = true, occasional = true, out = true, itself = true }
			for _, sign in ipairs(world.env.UnitRoles.SIGNS) do
				SIGNS[sign] = true
			end
			for _, UNIT in pairs(world.env.UnitRoles.UNITS) do
				for role, sign in pairs(UNIT) do
					ROLES[role] = true
					assert.is_true(SIGNS[sign])
				end
			end
			for _, LIST in ipairs({ world.env.UnitRoles.MAIN, world.env.UnitRoles.MOVERS, { "aa", "scout" } }) do
				for _, role in ipairs(LIST) do
					assert.is_true(ROLES[role])
				end
			end
		end)
	end)

	-- order 95, 26: a share of mobile artillery, armrock (120) here
	describe("the artillery", function()
		local HELD ---@type table<integer, number> unit def ID -> metal of the army
		local COUNTS ---@type table

		local function army(metal, artillery)
			HELD[ids.armpw], HELD[ids.armrock], COUNTS.armyMetal = metal - artillery, artillery, metal
		end

		before_each(function()
			world.env.UnitRoles.ON = true
			world.DEFS[ids.armrock].artillery = true
			COUNTS = world.ai.alliesam.PURPOSES[SgoTeam.TEAM]
			HELD = COUNTS.ARMY_METAL
			income(20)
			choose() -- it looks around: the targets of the reach
		end)

		it("is made, one, up to 0.15 of the metal of the army with it, by the roles and by the vote", function()
			army(679, 0) -- 120 of 799: over 0.15
			assert.is_nil(labstm:artilleryUnit({ ids.armrock }, rec.UNIT))
			for _, take in ipairs({ function() end, noRoles }) do
				take()
				army(681, 0)
				assert.same({ "armrock", 1 }, { choose() })
				army(1479, 120) -- 240 of 1599
				assert.is_nil(labstm:artilleryUnit({ ids.armrock }, rec.UNIT))
				army(1481, 120)
				assert.same({ "armrock", 1 }, { choose() })
			end
		end)

		it(
			"is not made while the antiair lacks, if dear for the income at level 3, out of reach, or not of the lab",
			function()
				army(2000, 0)
				income(2.9) -- 40 seconds: 116
				assert.equal(ids.armrock, labstm:artilleryUnit({ ids.armrock }, rec.UNIT))
				assert.is_nil(labstm:artilleryUnit({ ids.armrock }, { techLevel = 3 }))
				income(3)
				assert.equal(ids.armrock, labstm:artilleryUnit({ ids.armrock }, { techLevel = 3 }))
				income(20)
				assert.equal("armrock", (choose()))
				assert.is_nil(labstm:artilleryUnit({ ids.armpw, ids.armham }, rec.UNIT))
				labstm.REACH.bot = 0
				assert.is_nil(labstm:artilleryUnit({ ids.armrock }, rec.UNIT))
				world.DEFS[ids.armjeth].category = "antiair"
				world.ai.airtm.AAWant = function()
					return 200
				end
				assert.equal("armjeth", (choose()))
			end
		)

		it("is never one that is out", function()
			local UNITS = world.env.UnitRoles.UNITS
			local before = UNITS.armrock
			finally(function()
				UNITS.armrock = before
			end)
			army(2000, 0)
			UNITS.armrock = { ranged = "out" }
			assert.is_nil(labstm:artilleryUnit({ ids.armrock }, rec.UNIT))
		end)

		it("is not in a lot of the group of raiders, nor among the scouts", function()
			army(2000, 0)
			world.DEFS[ids.armpw].raider = true
			world.ai.raidertm.GuardLacks = function()
				return 1
			end
			assert.equal("armpw", (choose()))
			assert.equal("armflea", (choose("scout")))
		end)
	end)

	describe("the draw", function()
		before_each(noRoles)

		it("is among the first TOP with a score over 0", function()
			world.env.math.random = function()
				return 0.999999
			end
			choose()
			local last = labstm.RECORDS[3].UNIT.name
			assert.are.equal(last, (choose())) -- the draw is the same: the third of five
			assert.is_true(labstm.recordCount > 3)
		end)
	end)

	describe("the lot", function()
		it("is LOT_METAL over the cost of one, between one and five", function()
			local function count(metal)
				return labstm:CountOf({ metalCost = metal })
			end
			assert.same({ 5, 5, 3, 2, 1, 1 }, { count(21), count(54), count(120), count(150), count(270), count(1000) })
		end)
	end)

	describe("the line", function()
		before_each(noRoles)

		it("has the choice, how many, the first three, the considerations of the choice and the enemy", function()
			choose()
			local CONSIDER = world.env.LabsTM.CONSIDERATIONS.army
			labstm:unitLine(rec, "army", labstm.RECORDS[1], 5, CONSIDER, 0.25)
			assert.matches(
				"^%[SGO composition%] team=1 frame=0 who=600:armlab chose=armpw score=0%.%d%d"
					.. " top=armpw:0%.%d%d,armwar:0%.%d%d,armham:0%.%d%d why=dps:1%.00>1%.00,hp:0%.89>0%.92,outrange:2%.00>1%.00,"
					.. "speed:1%.00>1%.00,cost:54%.00>0%.20,reach:1%.00>1%.00,returns:0%.00>1%.00,aa:1%.00>1%.00,heavy:1%.00>1%.00"
					.. " purpose=army count=5 metal=54 enemy=G:1%.00,A:0%.00,S:0%.00 towers=0 ms=0%.250$",
				world.echoes[#world.echoes]
			)
		end)
	end)
end)
