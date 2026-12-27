---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_air.lua: what it does today, method by method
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

describe("SGO military_air", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table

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
		world, militarytm = M.world, M.militarytm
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
				WANT[#WANT + 1] = militarytm:AAWant()
			end
			assert.same({ 0, 1140, 400, 4000 }, WANT)
			gunships = 0
			assert.equal(4000, militarytm:AAWant()) -- not again before AA_LOOK_FRAMES
		end)

		it("AirGo: 1 up to AIR_STOP_FROM antiair over our planes, 0 from AIR_STOP_TO, a line between", function()
			world.env.DebugGM.BLACKBOX = true
			next(AIR_STOP_FRAMES)
			assert.equal(1, militarytm:AirGo())
			SgoTeam.place(world, 800, "armrl", 1, 800, 400, SgoTeam.ENEMY_TEAM)
			world.statics[800] = { id = 800, UNIT = world.DEFS[world.ids.armrl], POS = { x = 800, z = 400 } }
			local mobile = as("armjeth", "antiair")
			enemy(900, "armjeth", 800, 500, false, mobile) -- 125 metal, it hits planes
			assert.equal(1, militarytm:AirGo()) -- every AIR_STOP_FRAMES
			next(AIR_STOP_FRAMES)
			assert.equal(1, militarytm:AirGo()) -- (80 + 125) / 300: under AIR_STOP_FROM
			assert.equal(205, militarytm.airAntiair)
			world.DEFS[world.ids.armrl].metalCost = 1000
			world.enemies = {} -- the mobile one out of sight: remembered
			world.ai.enemyam.LIST = world.enemies
			next(AA_MEMORY_HALF)
			assert.near((AIR_STOP_TO - (1000 + 62.5) / AIR_STOP_LEAST) / 2.5, militarytm:AirGo(), 1e-9)
			assert.equal(1, #M.lines(" airstop go=0%.18 antiair=1062 air=0 ratio=3%.54$"))
			world.units[900] = nil -- dead: forgotten
			next(AIR_STOP_FRAMES)
			assert.near((AIR_STOP_TO - 1000 / AIR_STOP_LEAST) / 2.5, militarytm:AirGo(), 1e-9)
		end)

		it("AirText: the line air", function()
			assert.matches("^fighters=0 bombers=0 gunships=0 air_metal=0 .* bombs=0 bombed=0$", militarytm:AirText())
		end)
	end)
end)

-- order 77: the air of the team, the mission air (alone)
describe("SGO the air of the team", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, enemyam ---@type table, table, table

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
		world, militarytm = M.world, M.militarytm
		enemyam = world.ai.enemyam
		enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 128, z = 128 }
		world.env.DebugGM.BLACKBOX = true
	end)

	it("takes our fighters, bombers and scouts of the air: no squad, MOVE to the rally point", function()
		local fighter, bomber = M.unit("armfig"), M.unit("armthund")
		local tank = M.unit("armpw")
		assert.same({ 2, nil, nil }, { #militarytm.PLANES, fighter.squad, bomber.squad })
		assert.is_not_nil(tank.squad)
		assert.same({ "fighter", "bomber" }, { fighter.airKind, bomber.airKind })
		assert.same({ 896, 640 }, { militarytm.rallyX, militarytm.rallyZ })
		assert.same({ CMD.MOVE, 896, 640 }, { orderOf(fighter.id) })
		assert.equal(1, #M.lines(" airmode mode=hidden why=start$"))
		fighter:OwnerDead()
		assert.equal(1, #militarytm.PLANES)
	end)

	it("moves the rally point only to a farther one; the planes there go to it", function()
		local fighter = M.unit("armfig")
		enemyam.MOBILE_CELLS.LIST = { M.cell(4, 3) } -- an enemy at the rally point
		look()
		-- 128, 640 and 896, 128 as far (512): the first
		assert.same({ 128, 640 }, { militarytm.rallyX, militarytm.rallyZ })
		assert.same({ CMD.MOVE, 128, 640 }, { orderOf(fighter.id) })
		enemyam.MOBILE_CELLS.LIST = {}
		enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 512, z = 128 } -- 128, 640 and 896, 640 as far: it stays
		look()
		assert.same({ 128, 640 }, { militarytm.rallyX, militarytm.rallyZ })
		enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 128, z = 128 } -- 896, 640 farther
		look()
		assert.same({ 896, 640 }, { militarytm.rallyX, militarytm.rallyZ })
	end)

	it("is far from the base of the enemy, not from its start (Players:Base)", function()
		M.unit("armfig")
		assert.same({ 896, 640 }, { militarytm.rallyX, militarytm.rallyZ })
		enemyam.Base = function()
			return 896, 640 -- its buildings are not where it started
		end
		look()
		assert.same({ 128, 128 }, { militarytm.rallyX, militarytm.rallyZ })
	end)

	it("is hidden until the threat of the air is seen, then line for good", function()
		M.unit("armfig")
		assert.equal("hidden", militarytm:AirMode())
		world.airThreat, world.airThreatWhy = 50, "lab"
		look()
		assert.equal("line", militarytm:AirMode())
		world.airThreat = nil
		assert.equal("line", militarytm:AirMode())
		assert.equal(1, #M.lines(" airmode mode=line why=lab$"))
	end)

	it("wants 10 fighters, a scout, 10 bombers when hidden; fighters when line; none with AirGo at 0", function()
		local labstm = world.ai.labstm
		local made = { fighter = 0, bomber = 0, scout = 0 }
		militarytm.AirMade = function()
			return made.fighter, made.bomber, made.scout
		end
		assert.equal("fighter", militarytm:AirWant())
		made.fighter = 10
		assert.equal("scout", militarytm:AirWant())
		made.scout = 1
		assert.equal("bomber", militarytm:AirWant())
		made.bomber = 10
		assert.is_nil(militarytm:AirWant())
		world.airThreat = 50
		assert.equal("fighter", militarytm:AirWant())
		militarytm.AirGo = function()
			return 0
		end
		assert.is_nil(militarytm:AirWant())
		assert.is_table(labstm)
	end)

	it("AirMade: our fighters and bombers alive or in a lab, the scouts of the air", function()
		local labstm, ids = world.ai.labstm, world.ids
		world.ai.alliesam.PURPOSES[SgoTeam.TEAM].ARMY_METAL =
			{ [ids.armfig] = 3 * 73, [ids.armthund] = 145, [ids.armpw] = 540 }
		labstm.Scouts = function(_, kind)
			return kind == "air" and 1 or 0
		end
		assert.same({ 3, 1, 1 }, { militarytm:AirMade() })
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
			assert.equal(765 / 2, militarytm:airLineBack()) -- no side known: all (armrl only in this world)
			enemyam.PLAYERS = { [SgoTeam.ENEMY_TEAM] = { side = "cor" } }
			assert.equal(0, militarytm:airLineBack())
			enemyam.PLAYERS[SgoTeam.ENEMY_TEAM].side = "arm"
			assert.equal(765 / 2, militarytm:airLineBack())
		end)

		it("the fighters PATROL a point a point of the line, back toward the base; the bombers wait", function()
			look()
			local back = 765 / 2
			local length = math.sqrt(768 * 768 + 512 * 512)
			local x1, z1 = math.floor(896 - 768 / length * back), math.floor(128 + 512 / length * back)
			local x2 = math.floor(896 - 768 * back / 768)
			assert.same({ x1, z1, x2, 640 }, {
				militarytm.AIR_LINE_X[1],
				militarytm.AIR_LINE_Z[1],
				militarytm.AIR_LINE_X[2],
				militarytm.AIR_LINE_Z[2],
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
			assert.same({ x2, LINE_STEP }, { militarytm.AIR_LINE_X[2], militarytm.AIR_LINE_EXTRA[2] })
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
			assert.same(
				{ 1, 128, 640 },
				{ militarytm.airLineCount, militarytm.AIR_LINE_X[1], militarytm.AIR_LINE_Z[1] }
			)
			XS, ZS = { 896, 896 }, { 128, 640 }
		end)
	end)
end)
