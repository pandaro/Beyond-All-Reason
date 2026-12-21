---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- CompositionTM on the units of armlab with the data of the game (spec/support/sgo_team.lua): which unit a lot of the
-- army or of the scouts is, and how many, against the enemies of the world
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local LAB_ID = 600
local ENEMY_START = "896 640" -- the start of the enemy in the world: the only target while nothing is seen

describe("SGO CompositionTM", function()
	local world ---@type table
	local compositiontm ---@type table
	local ids ---@type table<string, integer>
	local rec ---@type table the lab, as LabsTM keeps it

	before_each(function()
		world = SgoTeam.new({})
		ids = world.ids
		world.env.math.random = function() -- the draw takes the best
			return 0
		end
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		compositiontm = world.ai.compositiontm
		SgoTeam.place(world, LAB_ID, "armlab", world.grid:GridToIndex(2, 2))
		rec = { id = LAB_ID, UNIT = world.DEFS[ids.armlab] }
		world.env.ArmyList.ON = false -- the vote; the list of order 53 below
	end)

	local function income(metal)
		world.ai.economytm.NOW.metal.income = metal
	end

	-- the name of the unit chosen for a lot of the purpose, and how many; nil if none
	local function choose(purpose)
		local defId, count = compositiontm:Choose(rec, purpose or "army")
		return defId and world.DEFS[defId].name, count
	end

	-- the record of the candidate of the last choice
	local function recordOf(name)
		for n = 1, compositiontm.recordCount do
			local RECORD = compositiontm.RECORDS[n]
			if RECORD.UNIT.name == name then
				return RECORD
			end
		end
	end

	-- what the curve of a consideration gave a candidate in the last choice
	local function result(name, input)
		local RECORD = recordOf(name)
		for k, C in ipairs(world.env.CompositionTM.CONSIDERATIONS.army) do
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
			for n = 1, compositiontm.recordCount do
				local RECORD = compositiontm.RECORDS[n]
				LIST[n] = { RECORD.UNIT.name, RECORD.score }
			end
			return LIST
		end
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
		local defId, RECORD = compositiontm:ChooseTower(world.DEFS[ids.armck], "G")
		assert.same({ "armbeamer", 0.82043268998881003 }, { world.DEFS[defId].name, RECORD.score })
	end)

	-- order 84 (pandaro): with the gap of a hunt, raiders only, as many as the gap in metal
	it("with the gap of a hunt only raiders, the lot as the gap; without a gap, the lots of before", function()
		local gap = 0
		world.ai.militarytm.HuntGap = function()
			return gap > 0 and 12 or nil, gap, -3
		end
		for _, name in ipairs({ "armpw", "armham", "armrock", "armwar", "armjeth" }) do
			world.DEFS[ids[name]].raider = name == "armham"
		end
		assert.same({ "armpw", 5 }, { choose() })
		gap = 390
		local count = math.ceil(390 / world.DEFS[ids.armham].metalCost)
		assert.same({ "armham", count }, { choose() })
		assert.equal(12, select(3, compositiontm:Choose(rec, "army")))
	end)

	describe("the units", function()
		it("are the army of the lab: with nothing seen, the cheap raider that has the most dps per metal", function()
			assert.same({ "armpw", 5 }, { choose() })
			local NAMES = {}
			for n = 1, compositiontm.recordCount do
				NAMES[n] = compositiontm.RECORDS[n].UNIT.name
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
			"are any with the raids off; with them on, the raiders while the army lacks their share, else the others",
			function()
				for _, name in ipairs({ "armham", "armjeth", "armpw", "armrock", "armwar" }) do
					world.DEFS[ids[name]].raider = name == "armpw"
				end
				world.ai.militarytm.RaidWant = function()
					return 0.3
				end
				choose()
				-- the raids are off (decision 83): 1 for all; the rest with them on
				assert.same({ 1, 1 }, { result("armpw", "raid"), result("armwar", "raid") })
				world.env.MilitaryTM.RAIDS = true
				choose()
				assert.same({ 1, 0.5 }, { result("armpw", "raid"), result("armwar", "raid") }) -- no raider: lack 1
				local labstm = world.ai.labstm
				labstm.ARMY_METAL[ids.armpw], labstm.ARMY_METAL[ids.armwar], labstm.armyMetal = 150, 850, 1000
				assert.same({ 150, 1000 }, { labstm:RaiderMetal() })
				choose()
				assert.near(0.5 + 0.5 * 0.5, result("armpw", "raid"), 1e-9) -- 0.15 of 0.3: lack 0.5
				world.ai.militarytm.RaidWant = function()
					return 0
				end
				choose()
				assert.same({ 0.5, 1 }, { result("armpw", "raid"), result("armwar", "raid") }) -- no demand: lack 0
			end
		)

		it(
			"are the mobile antiair while the army lacks the metal of it that MilitaryTM wants, else the others",
			function()
				world.DEFS[ids.armjeth].category = "antiair"
				world.ai.militarytm.AAWant = function()
					return 200
				end
				choose()
				assert.same({ 1, 0.5 }, { result("armjeth", "aa"), result("armwar", "aa") }) -- no antiair: lack 1
				local labstm = world.ai.labstm
				labstm.ARMY_METAL[ids.armjeth], labstm.ARMY_METAL[ids.armwar], labstm.armyMetal = 150, 850, 1000
				assert.same({ 150, 1000 }, { labstm:AntiairMetal() })
				choose()
				assert.near(0.5 + 0.5 * 0.25, result("armjeth", "aa"), 1e-9) -- 150 of 200: lack 0.25
				world.ai.militarytm.AAWant = function()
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
			militarytm.AirWant = function()
				return want
			end
			local function chosen()
				local LIST, bombing = compositiontm:airArmy(9999, CANDIDATES)
				return { LIST[1], bombing }
			end
			assert.same({ ids.armfig, false }, chosen()) -- nothing wanted
			want = "fighter"
			assert.same({ ids.armfig, false }, chosen())
			want = "bomber"
			assert.same({ ids.armthund, true }, chosen())
		end)

		it("are the bigger ones once we know who is there and where, but the raiders", function()
			world.DEFS[ids.armpw].raider = true
			choose()
			assert.same({ 1, 1, 1 }, { result("armpw", "heavy"), result("armham", "heavy"), result("armwar", "heavy") })
			world.ai.militarytm.Known = function()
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
			assert.same({ G = 300 / 450, A = 150 / 450, S = 0 }, compositiontm.WEIGHTS)
		end)

		it("is over the best of the candidates", function()
			choose()
			assert.are.equal(1, result("armpw", "dps"))
			assert.near((183.3 / 270) / (90 / 54), result("armwar", "dps"), 1e-9)
		end)
	end)

	describe("the hp per metal", function()
		it("is over the best of the candidates", function()
			choose()
			assert.are.equal(1, result("armham", "hp"))
			assert.near(0.3 + 0.7 * (370 / 54) / (1000 / 130), result("armpw", "hp"), 1e-9)
		end)
	end)

	describe("the range", function()
		it("counts only with towers seen: then a unit that does not outrange them loses", function()
			choose()
			assert.are.equal(1, result("armpw", "outrange"))
			world.statics[700] = { UNIT = { category = "turret", metalCost = 100, RANGE = { G = 400 } } }
			world.statics[701] = { UNIT = { category = "mex", metalCost = 50, RANGE = { G = 0 } } }
			choose()
			assert.are.equal(400, compositiontm.towerRange)
			assert.are.equal(0.5, result("armpw", "outrange")) -- 180 elmos
			assert.are.equal(1, result("armrock", "outrange")) -- 475
		end)
	end)

	describe("the cost", function()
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

		it("is the part of the targets reached: the blobs seen and the points contested, not the starts", function()
			world.blobs.G = { { POS = { x = 100, z = 100 } } }
			world.blobs.STATIC = { { POS = { x = 200, z = 100 } } }
			world.points = {
				{ territory = "contested", POS = { x = 300, z = 100 } },
				{ territory = "ours", POS = { x = 400, z = 100 } },
			}
			world.unreachable["100 100"] = true
			choose()
			assert.are.equal(3, compositiontm.targetCount)
			assert.are.equal(2 / 3, compositiontm:reachOf("bot"))
			assert.are.equal(1, result("armpw", "reach"))
		end)
	end)

	describe("the returns", function()
		local METAL ---@type table<string, number>

		before_each(function()
			METAL = {}
			world.ai.labstm.ArmyMetal = function(_, defId)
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

	-- order 53 (pandaro, a test): armpw, armham, armrock and armwar of the list, armjeth not
	describe("the list", function()
		local METAL ---@type table<string, number>

		before_each(function()
			world.env.ArmyList.ON = true
			METAL = {}
			world.ai.labstm.ArmyMetal = function(_, defId)
				return METAL[world.DEFS[defId].name] or 0, 0
			end
			income(20) -- 11 seconds: 220 of metal, armwar (270) out
		end)

		it("gives the listed unit admitted the army has the least metal of; of two the cheapest", function()
			assert.same({ "armpw", 5 }, { choose() }) -- 300 / 54, at most 5
			assert.equal(0, compositiontm.recordCount) -- no vote
			METAL.armpw = 300
			assert.same({ "armrock", 3 }, { choose() })
			METAL.armrock = 300
			assert.equal("armham", (choose()))
			METAL.armham = 300
			assert.equal("armpw", (choose())) -- armwar not admitted
			income(30) -- 330
			assert.equal("armwar", (choose()))
		end)

		it("gives the cheapest base with none admitted, and the antiair while it lacks", function()
			income(1)
			assert.equal("armpw", (choose()))
			income(20)
			world.DEFS[ids.armjeth].category = "antiair"
			world.ai.militarytm.AAWant = function()
				return 0.2
			end
			assert.equal("armjeth", (choose()))
		end)

		it("leaves the vote with none of the list that reaches, and when it is off", function()
			world.unreachable[ENEMY_START] = true
			assert.is_nil(choose())
			world.unreachable[ENEMY_START] = nil
			world.env.ArmyList.ON = false
			choose()
			assert.equal(5, compositiontm.recordCount)
		end)

		it("admits a long range unit only with enough of short range (order 74)", function()
			ids.armfido, ids.armfboy = 9001, 9002 -- not in the world
			world.DEFS[9001] = { name = "armfido", metalCost = 650 }
			world.DEFS[9002] = { name = "armfboy", metalCost = 700 }
			local function cost(name)
				return world.DEFS[ids[name]].metalCost
			end
			METAL.armfido = 3 * cost("armfido")
			assert.is_false(compositiontm:listAdmits(ids.armfboy, "base")) -- 3 < 4 * 1
			METAL.armfido = 4 * cost("armfido")
			assert.is_true(compositiontm:listAdmits(ids.armfboy, "base"))
			METAL.armfboy = cost("armfboy") -- one made: 4 < 4 * 2
			assert.is_false(compositiontm:listAdmits(ids.armfboy, "base"))
		end)

		it("admits one only with none, metal and energy over 0.75 of the storage, a sniper every 10 units", function()
			local NOW, labstm = world.ai.economytm.NOW, world.ai.labstm
			assert.is_true(compositiontm:listAdmits(ids.armwar, "one"))
			METAL.armwar = 270 -- alive or in a lab
			assert.is_false(compositiontm:listAdmits(ids.armwar, "one"))
			METAL.armwar = 0 -- dead: made again
			assert.is_true(compositiontm:listAdmits(ids.armwar, "one"))
			NOW.metal.level, NOW.metal.storage = 750, 1000
			assert.is_false(compositiontm:listAdmits(ids.armzeus, "metal"))
			NOW.metal.level = 751
			assert.is_true(compositiontm:listAdmits(ids.armzeus, "metal"))
			NOW.energy.level, NOW.energy.storage = 800, 1000
			labstm.ARMY_METAL = { [ids.armpw] = 54 * 9 }
			assert.is_false(compositiontm:listAdmits(ids.armwar, "energy")) -- 9 units
			labstm.ARMY_METAL = { [ids.armpw] = 54 * 10 }
			assert.is_true(compositiontm:listAdmits(ids.armwar, "energy"))
			labstm.ARMY_METAL = { [ids.armpw] = 54 * 18, [ids.armwar] = 270 } -- one of 19
			assert.is_false(compositiontm:listAdmits(ids.armwar, "energy"))
			labstm.ARMY_METAL = { [ids.armpw] = 54 * 19, [ids.armwar] = 270 } -- one of 20
			assert.is_true(compositiontm:listAdmits(ids.armwar, "energy"))
			NOW.energy.level = 700
			assert.is_false(compositiontm:listAdmits(ids.armwar, "energy"))
		end)
	end)

	describe("the tower", function()
		-- the name of the tower that armck makes against the layer, and its score
		local function tower(layer)
			local defId, RECORD = compositiontm:ChooseTower(world.DEFS[ids.armck], layer)
			return defId and world.DEFS[defId].name, RECORD and RECORD.score
		end

		it("is the light laser tower on the ground with a low income, a stronger one with a higher income", function()
			income(10)
			assert.are.equal("armllt", (tower("G")))
			income(30)
			assert.are.equal("armbeamer", (tower("G")))
		end)

		it("is the antiair one against the air", function()
			income(10)
			assert.are.equal("armrl", (tower("A")))
		end)

		it("is none for a builder that makes no tower that hits the layer", function()
			assert.is_nil(tower("S"))
			assert.is_nil(compositiontm:ChooseTower(world.DEFS[ids.armlab], "G"))
		end)

		it("of level 2 is only the pop-up laser, by cost and of an advanced builder (order 48)", function()
			local ACK, CK = world.DEFS[ids.armack], world.DEFS[ids.armck]
			assert.same({ ids.armpb }, compositiontm:byCost(ACK, "G").ALL)
			assert.same({}, compositiontm:byCost(ACK, "A").ALL)
			assert.same({}, compositiontm:towersOf(ACK, "G")) -- the orders and the points: of level 1
			assert.is_nil(compositiontm:ChooseTower(ACK, "G"))
			for _, defId in ipairs(compositiontm:byCost(CK, "G").ALL) do
				assert.is_true(world.DEFS[defId].techLevel < 2)
			end
		end)

		it("leaves the choice of the lab as it is: the lab chooses again", function()
			choose()
			tower("G")
			assert.same({ "armpw", 5 }, { choose() })
		end)
	end)

	describe("the draw", function()
		it("is among the first TOP with a score over 0", function()
			world.env.math.random = function()
				return 0.999999
			end
			choose()
			local last = compositiontm.RECORDS[3].UNIT.name
			assert.are.equal(last, (choose())) -- the draw is the same: the third of five
			assert.is_true(compositiontm.recordCount > 3)
		end)
	end)

	describe("the lot", function()
		it("is LOT_METAL over the cost of one, between one and five", function()
			local function count(metal)
				return compositiontm:CountOf({ metalCost = metal })
			end
			assert.same({ 5, 5, 3, 2, 1, 1 }, { count(21), count(54), count(120), count(150), count(270), count(1000) })
		end)
	end)

	describe("the line", function()
		it("has the choice, how many, the first three, the considerations of the choice and the enemy", function()
			choose()
			local CONSIDER = world.env.CompositionTM.CONSIDERATIONS.army
			compositiontm:writeLine(rec, "army", compositiontm.RECORDS[1], 5, CONSIDER, 0.25)
			assert.matches(
				"^%[SGO composition%] team=1 frame=0 who=600:armlab chose=armpw score=0%.%d%d"
					.. " top=armpw:0%.%d%d,armwar:0%.%d%d,armham:0%.%d%d why=dps:1%.00>1%.00,hp:0%.89>0%.92,outrange:2%.00>1%.00,"
					.. "speed:1%.00>1%.00,cost:54%.00>0%.20,reach:1%.00>1%.00,returns:0%.00>1%.00,raid:1%.00>1%.00,aa:1%.00>1%.00,heavy:1%.00>1%.00"
					.. " purpose=army count=5 metal=54 enemy=G:1%.00,A:0%.00,S:0%.00 towers=0 ms=0%.250$",
				world.echoes[#world.echoes]
			)
		end)
	end)
end)
