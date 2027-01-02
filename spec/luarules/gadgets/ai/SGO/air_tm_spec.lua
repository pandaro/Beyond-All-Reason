---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of air_tm.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local AA_LOOK_FRAMES = 150
local AIR_STOP_TO = 4
local AIR_STOP_LEAST = 300
local AIR_STOP_FRAMES = 300
local AA_MEMORY_HALF = 5400
local AIR_LOOK_FRAMES = 90
local LINE_STEP = 64
local MINUTE = 1800

describe("SGO air_tm", function()
	local M ---@type table the military world of SgoTeam
	local world, airtm ---@type table, table

	-- a copy of the unit of the name, of another category
	local function as(name, category)
		local UNIT = {}
		for key, value in pairs(world.DEFS[world.ids[name]]) do
			UNIT[key] = value
		end
		UNIT.category = category
		return UNIT
	end

	-- a unit of the enemy at x, z, in sight (else on the radar), of its UNIT (else of the name)
	local function enemy(id, name, x, z, radar, UNIT)
		SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		local ENEMY = { id = id, UNIT = UNIT or world.DEFS[world.ids[name]], set = radar and "radar" or "los" }
		world.enemies[#world.enemies + 1] = ENEMY
		world.enemyUnits[id] = ENEMY
		return ENEMY
	end

	local function next(frames)
		world.frame = world.frame + frames
	end

	before_each(function()
		M = SgoTeam.military()
		world, airtm = M.world, M.airtm
		next(1)
	end)

	describe("the air of the enemy", function()
		it("AAWant: a tenth of the gunships, 1% to 10% of the army of the ground, every AA_LOOK_FRAMES", function()
			local alliesam = world.ai.alliesam
			local gunships ---@type number
			world.ai.enemyam.GunshipMetal = function()
				return gunships
			end
			alliesam.ArmyMetal = function()
				return 0, 41000
			end
			alliesam.AirMetal = function()
				return 1000 -- the army of the ground: 40.000
			end
			local WANT = {}
			for _, metal in ipairs({ 0, 11400, 2000, 60000 }) do
				gunships = metal
				next(AA_LOOK_FRAMES)
				WANT[#WANT + 1] = airtm:AAWant()
			end
			assert.same({ 0, 1140, 400, 4000 }, WANT)
			gunships = 0
			assert.equal(4000, airtm:AAWant()) -- not again before AA_LOOK_FRAMES
		end)

		it("AirGo: 1 up to AIR_STOP_FROM antiair over our planes, 0 from AIR_STOP_TO, a line between", function()
			world.env.DebugGM.BLACKBOX = true
			next(AIR_STOP_FRAMES)
			assert.equal(1, airtm:AirGo())
			SgoTeam.place(world, 800, "armrl", 1, 800, 400, SgoTeam.ENEMY_TEAM)
			world.statics[800] = { id = 800, UNIT = world.DEFS[world.ids.armrl], POS = { x = 800, z = 400 } }
			local mobile = as("armjeth", "antiair")
			enemy(900, "armjeth", 800, 500, false, mobile) -- 125 metal, it hits planes
			assert.equal(1, airtm:AirGo()) -- every AIR_STOP_FRAMES
			next(AIR_STOP_FRAMES)
			assert.equal(1, airtm:AirGo()) -- (80 + 125) / 300: under AIR_STOP_FROM
			assert.same({ 1, 205 }, { airtm:airStop(false) })
			world.DEFS[world.ids.armrl].metalCost = 1000
			world.enemies = {} -- the mobile one out of sight: remembered
			world.ai.enemyam.LIST = world.enemies
			next(AA_MEMORY_HALF)
			assert.near((AIR_STOP_TO - (1000 + 62.5) / AIR_STOP_LEAST) / 2.5, airtm:AirGo(), 1e-9)
			assert.equal(1, #M.lines(" airstop go=0%.18 antiair=1062 air=0 ratio=3%.54$"))
			world.units[900] = nil -- dead: forgotten
			next(AIR_STOP_FRAMES)
			assert.near((AIR_STOP_TO - 1000 / AIR_STOP_LEAST) / 2.5, airtm:AirGo(), 1e-9)
		end)

		it("AirText: the line air", function()
			assert.matches("^fighters=0 bombers=0 gunships=0 air_metal=0 .* bombs=0 bombed=0$", airtm:AirText())
		end)

		it(
			"AirText moves neither the clock of AAWant nor the one of AirGo, and tells the stop with no AirGo",
			function()
				local enemyam, gunships = world.ai.enemyam, 20000
				enemyam.GunshipMetal = function()
					return gunships
				end
				world.ai.alliesam.ArmyMetal = function()
					return 0, 40000
				end
				world.DEFS[world.ids.armrl].metalCost = 1000
				SgoTeam.place(world, 800, "armrl", 1, 800, 400, SgoTeam.ENEMY_TEAM)
				world.statics[800] = { id = 800, UNIT = world.DEFS[world.ids.armrl], POS = { x = 800, z = 400 } }
				assert.matches(" enemy_aa=1000 go=0%.27 aa_want=0 ", airtm:AirText()) -- nobody asked AAWant
				assert.equal(2000, airtm:AAWant())
				local go = airtm:AirGo()
				next(AIR_STOP_FRAMES - 1)
				gunships = 30000
				world.statics[800] = nil
				assert.matches(" enemy_aa=0 go=1%.00 aa_want=2000 ", airtm:AirText())
				assert.equal(go, airtm:AirGo()) -- as long as with no line
				next(1)
				assert.same({ 3000, 1 }, { airtm:AAWant(), airtm:AirGo() })
			end
		)

		it("AirText: an antiair that only the line saw is not remembered by AirGo", function()
			enemy(900, "armjeth", 800, 500, false, as("armjeth", "antiair"))
			assert.matches(" enemy_aa=125 ", airtm:AirText())
			world.enemies = {} -- out of sight
			world.ai.enemyam.LIST = world.enemies
			next(AA_MEMORY_HALF)
			assert.matches(" enemy_aa=62 ", airtm:AirText()) -- the line remembers it
			assert.equal(0, world.ai.enemyam:Antiair())
		end)
	end)
end)

-- order 77: the air of the team, alone, out of the army
describe("SGO the air of the team", function()
	local M ---@type table the military world of SgoTeam
	local world, airtm, enemyam ---@type table, table, table

	-- the frames of a look of the air later, and the turn
	local function look()
		M.turn(AIR_LOOK_FRAMES)
	end

	-- the last order of the unit: its command and its x, z
	local function orderOf(unitID)
		for n = #world.orders, 1, -1 do
			local order = world.orders[n]
			if order.unit == unitID then
				return order.commands[1], order.params[1][1], order.params[1][3]
			end
		end
	end

	-- an enemy start at the corner 128, 128 of the 4 x 3 cells: the farthest edge cell is 896, 640
	before_each(function()
		M = SgoTeam.military()
		world, airtm = M.world, M.airtm
		enemyam = world.ai.enemyam
		enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 128, z = 128 }
		world.env.DebugGM.BLACKBOX = true
	end)

	it("takes our fighters, bombers and scouts of the air: no squad, MOVE to the rally point", function()
		local fighter, bomber = M.unit("armfig"), M.unit("armthund")
		local tank = M.unit("armpw")
		assert.same({ 2, nil, nil }, { #airtm.PLANES, fighter.squad, bomber.squad })
		assert.is_not_nil(tank.squad)
		assert.same({ "fighter", "bomber" }, { fighter.airKind, bomber.airKind })
		assert.same({ 896, 640 }, { airtm.rallyX, airtm.rallyZ })
		assert.same({ CMD.MOVE, 896, 640 }, { orderOf(fighter.id) })
		assert.equal(1, #M.lines(" airmode mode=hidden why=start$"))
		fighter:OwnerDead()
		assert.equal(1, #airtm.PLANES)
	end)

	it("moves the rally point only to a farther one; the planes there go to it", function()
		local fighter = M.unit("armfig")
		enemyam.MOBILE_CELLS.LIST = { M.cell(4, 3) } -- an enemy at the rally point
		look()
		-- 128, 640 and 896, 128 as far (512): the first
		assert.same({ 128, 640 }, { airtm.rallyX, airtm.rallyZ })
		assert.same({ CMD.MOVE, 128, 640 }, { orderOf(fighter.id) })
		enemyam.MOBILE_CELLS.LIST = {}
		enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 512, z = 128 } -- 128, 640 and 896, 640 as far: it stays
		look()
		assert.same({ 128, 640 }, { airtm.rallyX, airtm.rallyZ })
		enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 128, z = 128 } -- 896, 640 farther
		look()
		assert.same({ 896, 640 }, { airtm.rallyX, airtm.rallyZ })
	end)

	it("is far from the base of the enemy, not from its start (Players:Base)", function()
		M.unit("armfig")
		assert.same({ 896, 640 }, { airtm.rallyX, airtm.rallyZ })
		enemyam.Base = function()
			return 896, 640 -- its buildings are not where it started
		end
		look()
		assert.same({ 128, 128 }, { airtm.rallyX, airtm.rallyZ })
	end)

	it("is hidden until the threat of the air is seen, then line for good", function()
		M.unit("armfig")
		assert.equal("hidden", airtm:AirMode())
		world.airThreat, world.airThreatWhy = 50, "lab"
		look()
		assert.equal("line", airtm:AirMode())
		world.airThreat = nil
		assert.equal("line", airtm:AirMode())
		assert.equal(1, #M.lines(" airmode mode=line why=lab$"))
	end)

	it("wants 10 fighters, a scout, 10 bombers when hidden; fighters when line; none with AirGo at 0", function()
		local labstm = world.ai.labstm
		local made = { fighter = 0, bomber = 0, scout = 0 }
		airtm.AirMade = function()
			return made.fighter, made.bomber, made.scout
		end
		assert.equal("fighter", airtm:AirWant())
		made.fighter = 10
		assert.equal("scout", airtm:AirWant())
		made.scout = 1
		assert.equal("bomber", airtm:AirWant())
		made.bomber = 10
		assert.is_nil(airtm:AirWant())
		world.airThreat = 50
		assert.equal("fighter", airtm:AirWant())
		airtm.AirGo = function()
			return 0
		end
		assert.is_nil(airtm:AirWant())
		assert.is_table(labstm)
	end)

	it("AirMade: our fighters and bombers alive or in a lab, the scouts of the air", function()
		local labstm, ids = world.ai.labstm, world.ids
		world.ai.alliesam.PURPOSES[SgoTeam.TEAM].ARMY_METAL =
			{ [ids.armfig] = 3 * 73, [ids.armthund] = 145, [ids.armpw] = 540 }
		labstm.Scouts = function(_, kind)
			return kind == "air" and 1 or 0
		end
		assert.same({ 3, 1, 1 }, { airtm:AirMade() })
	end)

	describe("the line", function()
		local fighter, bomber ---@type table, table
		local XS, ZS = { 896, 896 }, { 128, 640 }

		-- the orders of the unit
		local function ordersOf(unitID)
			local found = {}
			for _, order in ipairs(world.orders) do
				if order.unit == unitID then
					found[#found + 1] = order
				end
			end
			return found
		end

		-- the base in the cell 128, 640; a line of two points on the other side; the line mode
		before_each(function()
			local buildingstm = world.ai.buildingstm
			world.ai.alliesam.Base = function()
				return 100, 600
			end
			world.ai.tactictm.Line = function()
				return XS, ZS, #XS
			end
			fighter, bomber = M.unit("armfig"), M.unit("armthund")
			world.airThreat, world.airThreatWhy = 50, "plane"
		end)

		it("airLineBack: half the longest range on the air of the antiair of the sides of the enemy", function()
			assert.equal(765 / 2, airtm:airLineBack()) -- no side known: all (armrl only in this world)
			enemyam.PLAYERS = { [SgoTeam.ENEMY_TEAM] = { side = "cor" } }
			assert.equal(0, airtm:airLineBack())
			enemyam.PLAYERS[SgoTeam.ENEMY_TEAM].side = "arm"
			assert.equal(765 / 2, airtm:airLineBack())
		end)

		it("the fighters PATROL a point a point of the line, back toward the base; the bombers wait", function()
			look()
			local back = 765 / 2
			local length = math.sqrt(768 * 768 + 512 * 512)
			local x1, z1 = math.floor(896 - 768 / length * back), math.floor(128 + 512 / length * back)
			local x2 = math.floor(896 - 768 * back / 768)
			assert.same({ x1, z1, x2, 640 }, {
				airtm.AIR_LINE_X[1],
				airtm.AIR_LINE_Z[1],
				airtm.AIR_LINE_X[2],
				airtm.AIR_LINE_Z[2],
			})
			local ORDERS = ordersOf(fighter.id)
			local order = ORDERS[#ORDERS]
			assert.same(
				{ { CMD.PATROL, CMD.PATROL }, { 0, CMD.OPT_SHIFT }, nil, x2 },
				{ order.commands, order.options, order.timeout, order.params[2][1] }
			)
			assert.same({ "line", "rally" }, { fighter.airAt, bomber.airAt })
			assert.equal(
				1,
				#M.lines(
					" airline points=2 back=382 given=1 extra_mean=0 extra_max=0 fighters=1 at="
						.. x1
						.. ":"
						.. z1
						.. ","
						.. x2
						.. ":640$"
				)
			)
			look()
			assert.equal(#ORDERS, #ordersOf(fighter.id)) -- nothing changed: not given again
		end)

		it("a point under the antiair steps back LINE_STEP at a time; given again; the line a minute", function()
			look()
			local before = #ordersOf(fighter.id)
			world.threat[world.grid:RawPosToIndex(513, 640)] = 10 -- the second point, hit
			look()
			local x2 = math.floor(896 - (765 / 2 + LINE_STEP))
			assert.same({ x2, LINE_STEP }, { airtm.AIR_LINE_X[2], airtm.AIR_LINE_EXTRA[2] })
			assert.equal(before + 1, #ordersOf(fighter.id))
			M.turn(MINUTE)
			assert.equal(
				1,
				#M.lines(
					" airline points=2 back=382 given=2 extra_mean=32 extra_max=64 fighters=1 at=%d+:%d+,"
						.. x2
						.. ":640$"
				)
			)
		end)

		it("without a line: the middle of the base alone", function()
			XS, ZS = {}, {}
			look()
			assert.same({ 1, 128, 640 }, { airtm.airLineCount, airtm.AIR_LINE_X[1], airtm.AIR_LINE_Z[1] })
			XS, ZS = { 896, 896 }, { 128, 640 }
		end)
	end)
end)

-- the module, with the units of the ground there
describe("SGO AirTM", function()
	local M ---@type table the military world of SgoTeam
	local world, airtm ---@type table, table

	before_each(function()
		M = SgoTeam.military()
		world, airtm = M.world, M.airtm
	end)

	it(
		"a plane is of AirTM and no squad has it; a gunship is of the army: the role is taken once, when it is finished",
		function()
			local AirB, MilitaryB = world.env.AirB, world.env.MilitaryB
			world.DEFS[world.ids.armthund].category = "gunship"
			local fighter, tank, gunship = M.unit("armfig"), M.unit("armpw"), M.unit("armthund")
			assert.same({ true, true }, { fighter:is_a(AirB), fighter:is_a(MilitaryB) })
			assert.same({ false, false }, { tank:is_a(AirB), gunship:is_a(AirB) })
			assert.same({ fighter }, airtm.PLANES)
			assert.same({ nil, true }, { fighter.squad, gunship.squad ~= nil })
			fighter:OwnerDead()
			assert.same({ 0, 1 }, { #airtm.PLANES, M.militarytm.counts.lost })
		end
	)

	describe("the air", function()
		-- a building of the enemy seen at x, z, with its health and the explosion at its death
		local function building(id, name, x, z, hp, damage, radius)
			SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
			local UNIT = world.DEFS[world.ids[name]]
			UNIT.hp, UNIT.boomDamage, UNIT.boomRadius, UNIT.boomEdge = hp, damage, radius, 0
			world.statics[id] = { id = id, UNIT = UNIT, POS = { x = x, z = z } }
		end

		it("stops when the antiair of the enemy, the mobile one remembered, is over a share of our planes", function()
			world.env.DebugGM.BLACKBOX = true
			local air = 300
			world.ai.alliesam.AirMetal = function()
				return air, 0
			end
			assert.equal(1, airtm:AirGo())
			for id = 960, 969 do -- 1250 of mobile antiair: 4.17 times our planes
				SgoTeam.place(world, id, "armjeth", 1, 900, 100, SgoTeam.ENEMY_TEAM)
				world.enemies[#world.enemies + 1] = { id = id, UNIT = world.DEFS[world.ids.armjeth], set = "los" }
			end
			world.frame = 300
			assert.equal(0, airtm:AirGo())
			assert.equal(1, #M.lines("^%[SGO bb%] 300 1 airstop go=0%.00 antiair=1250 air=300 ratio=4%.17$"))
			for n = #world.enemies, 1, -1 do -- out of sight: remembered, half after AA_MEMORY_HALF
				world.enemies[n] = nil
			end
			world.frame = 300 + 5400
			assert.near((4 - 625 / 300) / 2.5, airtm:AirGo(), 1e-9)
			for id = 960, 969 do
				world.units[id].dying = true
			end
			world.frame = 300 + 5400 + 300
			assert.equal(1, airtm:AirGo()) -- dead: the air goes again
			air = 0
			assert.equal(1, airtm:AirGo()) -- the same until the next look
		end)

		it("the bombers take the building whose death kills the most around it, the chain too", function()
			local FUSION, LAB = world.DEFS[world.ids.armfus], world.DEFS[world.ids.armlab]
			FUSION.category, LAB.category, LAB.metalCost = "fusion", "factory", 600
			building(800, "armfus", 800, 400, 3800, 2650, 240) -- 3350
			building(801, "armfus", 950, 400, 3800, 2650, 240) -- 150 from the first: 990 of damage, it lives
			building(802, "armmakr", 850, 450, 160, 600, 100) -- 70 from the first: it dies, and its 600 too
			building(803, "armlab", 300, 400, 3000, 670, 170) -- closer, alone, worth half: 300
			airtm:Booms()
			local BOOM, fusion, converter = airtm.BOOM, 0, 0
			for k = 1, airtm.boomCount do
				fusion = BOOM.ID[k] == 800 and k or fusion
				converter = BOOM.ID[k] == 802 and k or converter
			end
			assert.equal(3350 + BOOM.VALUE[converter], airtm:BoomValue(fusion)) -- the other fusion lives
			world.DEFS[world.ids.armfus].hp = 900 -- now it dies too: the chain
			airtm.boomFrame = -math.huge
			airtm:Booms()
			assert.equal(2 * 3350 + BOOM.VALUE[converter], airtm:BoomValue(fusion))
			local DEF = world.DEFS[world.ids.armthund]
			assert.equal(800, BOOM.ID[airtm:chooseBomb(DEF, 3 * 145, 145, 250, 100, 100)])
		end)

		it("its road goes around the antiair: a turn where the cells change direction", function()
			world.airChain = { M.cell(1, 1), M.cell(2, 2), M.cell(3, 2), M.cell(4, 2) }
			local count, risk = airtm:AirRoad(world.DEFS[world.ids.armthund], 100, 100, 900, 400)
			local POS = world.grid.CELLS[M.cell(2, 2)].POS
			assert.same({ 2, POS.x, POS.z, 900, 400, 0 }, {
				count,
				airtm.AIR_ROAD[1],
				airtm.AIR_ROAD[2],
				airtm.AIR_ROAD[3],
				airtm.AIR_ROAD[4],
				risk,
			})
		end)
	end)

	it(
		"the trace of the failures (SGO 3, task 4): it holds till its frame, not with twice the force or else known",
		function()
			airtm:Fail("bomb", 900, 1000, 300, 400, 50, 120)
			assert.same({ true, true, false, false, true, false }, {
				airtm:Failed("bomb", 900, 1000),
				airtm:Failed("bomb", 900, 1299, 799, 50),
				airtm:Failed("bomb", 900, 1299, 800, 50), -- twice the force
				airtm:Failed("bomb", 900, 1299, 400, 51), -- what is known of the target changed
				airtm:Failed("bomb", 900, 1299, 400, nil),
				airtm:Failed("bomb", 901, 1000),
			})
			assert.same({ 120, 0 }, { airtm:FailedCost("bomb", 900, 1299), airtm:FailedCost("bomb", 900, 1300) })
			airtm:Fail("bomb", 900, 1100, 300, 200, 50, 30) -- while it holds: the last frame, the most force, lost added
			local RECORD = airtm.FAILED.bomb[900]
			assert.same({ 1400, 400, 150 }, { RECORD.till, RECORD.force, RECORD.lost })
			assert.is_false(airtm:Failed("bomb", 900, 1400))
			assert.is_nil(airtm.FAILED.bomb[900]) -- past its frame: removed
			airtm:Fail("bomb", 900, 1000, 900)
			airtm:forgetFailed("bomb", 1899)
			assert.is_table(airtm.FAILED.bomb[900])
			airtm:forgetFailed("bomb", 1900)
			assert.is_nil(airtm.FAILED.bomb[900])
		end
	)
end)
