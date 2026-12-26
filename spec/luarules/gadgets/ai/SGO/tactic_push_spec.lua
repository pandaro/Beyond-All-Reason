---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- tactic_push.lua (order 90): who may pass the line (TacticTM:MayGo), asked by who chooses a place and last by the gate
-- of MilitaryB. Our line at z 500, the enemy toward +z; on the line up to z 650 (LINE_MOVE)
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO tactic_push", function()
	-- order 90: TacticTM decides, and gives no order to anybody; of the army only MilitaryB does
	it("no order goes out of TacticTM, nor of MilitaryTM", function()
		for _, name in ipairs({
			"chooser",
			"tactic_tm",
			"labs_score", -- of LabsTM since order 94, still held to it
			"labs_roles", -- as well
			"labs_choice", -- as well
			"labs_t2", -- as well
			"tactic_push",
			"tactic_leak",
			"tactic_call",
			"military_tm",
			"military_air",
			"military_bomb",
			"military_engage",
			"military_escort",
			"military_intercept",
			"military_over",
			"military_repair",
			"military_rez",
			"military_scout",
			"military_squads",
			"military_supports",
		}) do
			local source = VFS.LoadFile("luarules/gadgets/ai/SGO/" .. name .. ".lua")
			assert.is_string(source, name)
			assert.is_nil(source:find("GiveOrder", 1, true), name)
		end
	end)

	local CMD = SgoTeam.CMD
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm ---@type table, table, table
	local list, unit ---@type table[], table

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		tactictm = world.ai.tactictm
		list = M.army(4)
		unit = list[1]
		M.moveTo(list, 600, 400)
		M.turn()
		tactictm.wayX, tactictm.wayZ = 0, 1
		tactictm.Ahead = function(_, _, z)
			return z - 500
		end
		tactictm.Line = function()
			return { 500, 700 }, { 500, 500 }, 2
		end
		world.env.DebugGM.BLACKBOX = true
		world.orders = {}
	end)

	local function orderTo(behaviour, x, z, why) -- where the unit is sent by an order at x, z
		world.orders = {}
		behaviour:Order(CMD.MOVE, x, z, nil, why)
		return world.orders[1].params[1][1], world.orders[1].params[1][3]
	end

	local function may(behaviour, x, z, LINE)
		local _, _, passes = tactictm:MayGo(behaviour, x, z, LINE)
		return passes
	end

	-- order 103, 5: an artillery shoots farther than the enemy towers that cover the line or the target of the push. The
	-- cells of the line at 500 and 700, 500
	describe("the artillery", function()
		local function tower(id, range, x, z, harmless)
			local UNIT = { RANGE = { G = range }, THREAT = { G = harmless and 0 or 100 } }
			world.statics[id] = { id = id, UNIT = UNIT, POS = { x = x, y = 0, z = z } }
			world.frame = world.frame + 1
			return tactictm:TowerReach()
		end

		it("the longest range of the towers that cover a cell of the line", function()
			world.frame = world.frame + 1
			assert.is_nil(tactictm:TowerReach())
			assert.is_nil(tower(1, 600, 500, 1101))
			assert.equal(601, tower(2, 601, 500, 1101))
			assert.equal(601, tower(3, 500, 700, 600))
			assert.equal(601, tower(4, 6000, 500, 600, true)) -- a gun that reaches everywhere
			assert.equal(700, tower(5, 700, 700, 1200))
			world.statics[5] = nil
			assert.equal(700, tactictm:TowerReach()) -- once a frame
			world.frame = world.frame + 1
			assert.equal(601, tactictm:TowerReach())
		end)

		it("and of the ones that cover the target of the push, or of its gather", function()
			assert.is_nil(tower(1, 600, 500, 3000))
			tactictm.PUSH = { x = 500, z = 2400 }
			assert.equal(600, tower(2, 500, 500, 5000))
			tactictm.PUSH, tactictm.GATHER = nil, { x = 500, z = 4600 }
			world.frame = world.frame + 1
			assert.is_nil(tactictm:TowerReach())
			tactictm.phase = "gather"
			world.frame = world.frame + 1
			assert.equal(500, tactictm:TowerReach())
		end)

		it("who shoots farther than that; nobody with no such tower", function()
			assert.is_false(tactictm:Artillery({ artilleryRange = 1300 }))
			tower(1, 700, 500, 600)
			local function is(range)
				return tactictm:Artillery({ artilleryRange = range })
			end
			assert.same({ false, false, true }, { is(0), is(700), is(701) })
		end)
	end)

	describe("the gate", function()
		it("brings back onto the line every order beyond it, whoever gave it", function()
			for _, why in ipairs({ "place", "fight", "step", "rally" }) do
				unit.post = 0
				assert.same({ 640, 500 }, { orderTo(unit, 640, 900, why) })
			end
			unit.post = -3 -- on a leak
			assert.same({ 640, 500 }, { orderTo(unit, 640, 900, "leak") })
			SgoTeam.armyIs(tactictm, "advance") -- it waits on the line while the army pushes
			unit.post = -2
			assert.same({ 640, 500 }, { orderTo(unit, 640, 900, "place") })
			unit.post, unit.wounded = 0, true
			assert.same({ 640, 500 }, { orderTo(unit, 640, 900, "repair") })
		end)

		it("leaves an order on the line, or with no line", function()
			unit.post = 0
			assert.same({ 640, 640 }, { orderTo(unit, 640, 640, "place") })
			tactictm.Ahead = function()
				return nil
			end
			assert.same({ 640, 900 }, { orderTo(unit, 640, 900, "place") })
			assert.equal(0, #M.lines(" gate "))
		end)

		it("lets the army that pushes pass, of one unit too, and the rez behind it", function()
			SgoTeam.armyIs(tactictm, "advance")
			unit.post = 0
			assert.same({ 640, 900 }, { orderTo(unit, 640, 900, "push") })
			local rez = M.unit("armrectr", 600, 400)
			assert.same({ 640, 500 }, { orderTo(rez, 640, 900, "rez") })
			rez.pushX = 640
			assert.same({ 640, 900 }, { orderTo(rez, 640, 900, "push") })
			SgoTeam.armyIs(tactictm, "line")
			assert.same({ 640, 500 }, { orderTo(rez, 640, 900, "rez") })
		end)

		it("lets a scout pass, one that sees a leak too, and a plane", function()
			unit.isScout = true
			assert.same({ 640, 900 }, { orderTo(unit, 640, 900) })
			unit.leak = {} -- it stays on its side of the group, that has just passed the line
			assert.same({ 640, 900 }, { orderTo(unit, 640, 900, "leak") })
			assert.is_true(may({ UNIT = { mtype = "air" } }, 640, 900))
		end)

		it("lets a called unit pass to the place given beyond the line, and only there (order 95)", function()
			unit.post, unit.outX, unit.outZ = 0, 640, 900
			assert.same({ 640, 900 }, { orderTo(unit, 640, 900, "fight") })
			assert.same({ 640, 500 }, { orderTo(unit, 640, 901, "fight") })
			unit.wounded = true
			assert.same({ 640, 500 }, { orderTo(unit, 640, 900, "fight") })
		end)

		it("coming back from a push nobody goes farther ahead than where it is", function()
			tactictm.phase, unit.post = "retreat", 0
			M.moveTo(list, 600, 900, 1, 1)
			assert.same({ 700, 900 }, { orderTo(unit, 700, 900, "return") })
			assert.same({ 700, 800 }, { orderTo(unit, 700, 800, "return") })
			assert.same({ 700, 500 }, { orderTo(unit, 700, 950, "return") })
			unit.waitX, unit.waitZ = 600, 900 -- it waits for the middle, moved back since
			militarytm.LINES[0] = { x = 600, z = 1200, reach = 300 }
			M.moveTo(list, 600, 860, 1, 1)
			assert.same({ 700, 860 }, { militarytm:waitPlace(unit, 600, 860, 700, 500) })
		end)

		it("does not give an order on an area beyond the line, and brings back the points of a queue", function()
			unit:OrderArea(CMD.RECLAIM, 640, 900, 100, nil)
			assert.equal(0, #world.orders)
			unit:GiveQueue({ CMD.MOVE, CMD.FIGHT }, { { 600, 0, 600 }, { 640, 0, 900 } }, { 0, 0 })
			assert.same({ 600, 500 }, { world.orders[1].params[1][3], world.orders[1].params[2][3] })
		end)

		it("a squad that forms with no post does not go to an enemy beyond the line", function()
			local SQUAD = M.squadOf(unit)
			militarytm:OrderSquad(SQUAD, CMD.FIGHT, 640, 900)
			assert.equal(500, world.orders[1].params[1][3])
		end)

		it("writes a line gate when it corrects, once till another why or an order that passes", function()
			unit.post = 0
			orderTo(unit, 640, 900, "step")
			orderTo(unit, 640, 910, "step")
			local text = "gate unit=" .. unit.id .. " def=armpw why=step state=line depth="
			assert.same({ 1, 1 }, { #M.lines(text .. "400"), #M.lines(" gate ") })
			orderTo(unit, 640, 900, "rally")
			assert.equal(2, #M.lines(" gate "))
			orderTo(unit, 640, 400, "rally")
			orderTo(unit, 640, 900, "rally")
			assert.equal(3, #M.lines(" gate "))
		end)
	end)

	-- 1b (the reviewer): in a push who runs away is not followed; the army at 600, 900, its reach 400, the target at z 1500
	describe("a place of an arc", function()
		local LINE ---@type table

		before_each(function()
			LINE = { anchor = 0, x = 600, z = 900, reach = 400 }
			tactictm.PUSH = { x = 600, z = 1500 }
			unit.post = 0
		end)

		it("beyond the line only in the push", function()
			assert.is_false(may(unit, 600, 900, LINE))
			assert.is_true(may(unit, 600, 640, LINE))
			tactictm.phase = "retreat"
			M.moveTo(list, 600, 1000, 1, 1)
			assert.is_false(may(unit, 600, 900, LINE))
			SgoTeam.armyIs(tactictm, "advance")
			assert.is_true(may(unit, 600, 1000, LINE))
			LINE.anchor = -2
			assert.is_false(may(unit, 600, 1000, LINE))
		end)

		it("in the push no farther from its target than the middle of the army, or the reach of the line", function()
			SgoTeam.armyIs(tactictm, "advance")
			assert.is_true(may(unit, 600, 2100, LINE)) -- 600 from the target, as the army
			assert.is_false(may(unit, 600, 2110, LINE))
			LINE.z = 1500 -- arrived: the reach
			assert.is_true(may(unit, 600, 1900, LINE))
			assert.is_false(may(unit, 600, 1910, LINE))
			assert.is_true(may(unit, 600, 3000)) -- its place is not of an arc
		end)

		-- order 95, 26: its range is not in the reach of the line
		it("in the push an artillery from its own range", function()
			SgoTeam.armyIs(tactictm, "advance")
			LINE.z = 1500
			assert.is_false(may(unit, 600, 540, LINE)) -- 960 from the target
			unit.UNIT = setmetatable({ maxRange = 1200, artilleryRange = 1200 }, { __index = unit.UNIT })
			assert.is_true(may(unit, 600, 540, LINE))
			assert.is_false(may(unit, 600, 290, LINE))
		end)
	end)

	it("a rez takes no wrecks beyond the line; a builder does", function()
		local A = M.cell(3, 3) -- its middle at z 640, the line at 400
		tactictm.Ahead = function(_, _, z)
			return z - 400
		end
		world.wrecks, world.territory = { [A] = { 100, 0 } }, { [A] = "ours" }
		local rez = M.unit("armrectr", 600, 400)
		assert.is_nil(militarytm:RezCell(rez))
		local id = M.newID()
		SgoTeam.place(world, id, "armck", 1, 600, 400)
		assert.equal(A, militarytm:RezCell(SgoTeam.behaviour(world, id)))
	end)

	it("the point and the post of a leak are never beyond the line", function()
		local BLOB = M.newBlob(9, 600, 900, 100)
		world.blobs.G[1] = BLOB
		tactictm.leakPoint = function()
			return 600, 800
		end
		local LEAK = { key = -3 }
		tactictm:leakBlob(LEAK, BLOB)
		tactictm:leakPost(LEAK, 100, BLOB)
		assert.same({ 600, 500, 600, 500 }, { LEAK.pointX, LEAK.pointZ, LEAK.controlX, LEAK.controlZ })
	end)
end)
