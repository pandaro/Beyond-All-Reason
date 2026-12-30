---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- an enemy commander as the target of the army (order 142, pandaro). A map of 4 x 3 cells of 256; our base at 300, 300, the
-- line at z 512: the row 3 (centres at z 640) is past it, the enemy at 900, 1500. The army is at the centre of the cell 1, 3
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO tactic_commander", function()
	local M ---@type table the military world of SgoTeam
	local world, tactictm, militarytm, enemyam ---@type table, table, table, table
	local LINE ---@type table the army
	local ratio ---@type table<integer, number> cell -> the metal of the army there over 100 of the enemy; 5 if not written
	local OPEN ---@type integer[] the spots not ours
	local bold ---@type number the boldness: holdRatio is 1 - it
	local covered ---@type table<integer, boolean?> x of a point -> a tower of ours covers it
	local COM = 700

	local function cell(X)
		return world.grid:GridToIndex(X, 3)
	end

	local function listed(id) -- its place in the enemies seen
		for n, ENEMY in ipairs(world.enemies) do
			if ENEMY.id == id then
				return n
			end
		end
	end

	local function seen(id, x, z) -- a commander in our sight at x, z: a new one, or there now
		local UNIT = world.DEFS[world.ids.armcom]
		local ENEMY = enemyam.ENEMIES[id] or { id = id, UNIT = UNIT, set = "los" }
		ENEMY.INDEX, ENEMY.x, ENEMY.z = world.grid:RawPosToIndex(x, z), x, z
		enemyam.ENEMIES[id] = ENEMY
		world.enemies[listed(id) or #world.enemies + 1] = ENEMY
		SgoTeam.place(world, id, "armcom", 1, x, z, SgoTeam.ENEMY_TEAM)
		enemyam.COMMANDERS_GONE[id] = nil
		if not enemyam.COMMANDERS[id] then
			enemyam.COMMANDERS[id], enemyam.commandersAlive = SgoTeam.ENEMY_TEAM, enemyam.commandersAlive + 1
			enemyam.commandersStart = enemyam.commandersStart + 1
		end
	end

	local function hidden(id) -- out of our sight: remembered where he was
		local ENEMY = enemyam.ENEMIES[id]
		table.remove(world.enemies, listed(id))
		enemyam.ENEMIES[id] = nil
		enemyam.COMMANDERS_GONE[id] = { x = ENEMY.x, z = ENEMY.z, UNIT = ENEMY.UNIT }
	end

	local function dead(id)
		if enemyam.ENEMIES[id] then
			hidden(id)
		end
		enemyam.COMMANDERS_GONE[id], enemyam.COMMANDERS[id] = nil, nil
		enemyam.commandersAlive = enemyam.commandersAlive - 1
		enemyam.FALLEN[#enemyam.FALLEN + 1] = { id = id, team = SgoTeam.ENEMY_TEAM, frame = world.frame }
	end

	local function spot(k, x, z)
		world.ai.buildingstm.SPOTS[k] = { x = x, z = z, metal = 0 }
		world.ai.buildingstm.SPOT_STATE[k] = 0
		OPEN[#OPEN + 1] = k
	end

	local function race() -- the record of every cell of the row 3 in the race, by X
		world.frame = world.frame + 1
		tactictm:raceCells()
		local OUT = {}
		for X = 1, 4 do
			OUT[X] = tactictm:raceAt(cell(X))
		end
		return OUT
	end

	local function turn() -- of the army: its target, then what it does; where it goes
		world.frame = world.frame + 57
		local T = tactictm:pushKeep()
		if T then
			militarytm:linePush(LINE, world.frame)
		end
		tactictm:pushStart(world.frame)
		T = tactictm.PUSH
		return T and { tactictm:pushPoint(T) } or nil
	end

	local function armyAt(x, z)
		M.moveTo(LINE.MEMBERS, x, z)
		LINE.x, LINE.z = x, z
		for _, behaviour in ipairs(LINE.MEMBERS) do
			behaviour.lineAtX, behaviour.lineAtZ = x, z
		end
	end

	local function stack() -- the cells, T1 first
		local OUT = {}
		for n, S in ipairs(tactictm.STACK) do
			OUT[n] = S.i
		end
		return OUT
	end

	local function wins(X, there) -- the army wins only in the cell X
		ratio = setmetatable({ [cell(X)] = there or 50 }, {
			__index = function()
				return 0.1
			end,
		})
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm, tactictm = M.world, M.militarytm, M.world.ai.tactictm
		enemyam = world.ai.enemyam
		world.frame, world.sight = 100, {}
		world.ages = setmetatable({}, {
			__index = function()
				return 0
			end,
		}) -- seen now, trust 1
		local buildingstm, alliesam, controlam = world.ai.buildingstm, world.ai.alliesam, world.ai.controlam
		world.ai.builderstm.FACTION = { builder = "armck" }
		world.ai.builderstm.VictoryBuilder = function()
			return nil, true
		end
		bold = 0.5
		controlam.BoldNow = function()
			return bold
		end
		controlam.Advance = function() -- holdRatio 0.5
			return 0.5
		end
		controlam.EnemyWay = function()
			return 0, 1, 900, 1500, true, 1024
		end
		controlam.FoesAt = function()
			return 0
		end
		ratio = setmetatable({}, {
			__index = function()
				return 5
			end,
		})
		controlam.LocalRatio = function(_, x, z)
			local there = ratio[world.grid:RawPosToIndex(x, z)]
			return there, there * 100, 100
		end
		tactictm.enemyX, tactictm.enemyZ = 900, 1500
		tactictm.ClosestFront = function(_, x, z)
			return x, 512, (z - 512) ^ 2
		end
		tactictm.BehindLine = function(_, _, z)
			return z < 512
		end
		tactictm.HomeLine = function()
			return {}, {}, 0
		end
		covered = {}
		alliesam.STARTS[SgoTeam.TEAM] = { x = 200, z = 200 }
		alliesam.TEAMS = { SgoTeam.TEAM }
		alliesam.Base = function()
			return 300, 300
		end
		alliesam.HoldsPlace = function(_, x)
			return covered[x] == true
		end
		buildingstm.SPOTS, buildingstm.SPOT_STATE, OPEN = {}, {}, {}
		buildingstm.OpenSpots = function(_, _, _, _, OUT)
			for n = 1, #OPEN do
				OUT[n] = OPEN[n]
			end
			OUT[#OPEN + 1] = nil
			return #OPEN
		end
		buildingstm.OpenGeos = function()
			return 0
		end
		world.env.DebugGM.BLACKBOX = true

		local list = M.army(3)
		M.atBase(list)
		M.turn()
		LINE = {
			anchor = 0,
			count = 3,
			force = 300,
			UNIT = list[1].UNIT,
			PHASE = militarytm.NewCounts(),
			FOES = {},
			ANSWERED = {},
			SEEN = {},
			foeKilled = 0,
			foeLost = 0,
			killedAll = 0,
			lostAll = 0,
			fighting = false,
			fightId = 0,
			deepX = 0,
			deepZ = 0,
			reach = 0,
			MEMBERS = list,
		}
		for _, behaviour in ipairs(list) do
			behaviour.post = 0
		end
		militarytm.LINES[0] = LINE
		militarytm.armyMetal = function()
			return 300
		end
		armyAt(128, 640)
	end)

	local function hunts(x, z) -- a push that starts for the commander at x, z
		seen(COM, x, z)
		wins(math.ceil(x / 256))
		assert.same({ x, z }, turn())
		ratio = setmetatable({}, {
			__index = function()
				return 5
			end,
		})
	end

	local function all() -- every cell is a target, with nothing in it too
		tactictm.IsEmpty = function()
			return false
		end
	end

	describe("the race", function()
		it("a commander seen, in a cell with nothing else, or whose centre is not reached; never seen: none", function()
			enemyam.COMMANDERS[COM] = SgoTeam.ENEMY_TEAM
			assert.is_nil(race()[3])
			world.ai.mapgm.Reachable = function(_, _, _, _, x)
				return x ~= 640
			end
			assert.is_nil(race()[3])
			seen(COM, 700, 650)
			local T = race()[3]
			assert.same({ COM, 700, 650, true }, { T.com, T.centreX, T.centreZ, T.known })
			local TO = tactictm:targetOf(T, {})
			assert.same({ COM, 700, 650, 700, 650, "enemy" }, { TO.com, TO.x, TO.z, TO.goX, TO.goZ, TO.kind })
			seen(COM, 700, 400) -- behind our line
			assert.is_nil(race()[3])
		end)

		it("one remembered: where he was; that place seen empty: none, and the cell is the cell again", function()
			spot(5, 640, 640)
			seen(COM, 700, 650)
			hidden(COM)
			local T = race()[3]
			assert.same({ COM, 700, 650, true }, { T.com, T.centreX, T.centreZ, T.known })
			enemyam.COMMANDERS_GONE[COM].out = true
			T = race()[3]
			assert.same({ 640, 640, false }, { T.centreX, T.centreZ, T.known })
			assert.is_nil(T.com)
		end)

		it("remembered he is in the count of his place as he would be seen there", function()
			seen(COM, 700, 650)
			assert.is_true(tactictm:targetWins(LINE, race()[3])) -- 500 against 100, him in it
			hidden(COM)
			local T = race()[3]
			assert.is_false(tactictm:targetWins(LINE, T))
			assert.near(500 / 2800, T.targetRatio, 1e-6)
			ratio[cell(3)] = 29
			assert.is_true(tactictm:targetWins(LINE, T))
		end)

		it("in a place won, left or ours he is a target all the same", function()
			spot(5, 700, 650)
			seen(COM, 700, 650)
			tactictm.WON_CELLS[cell(3)], tactictm.STACK_OUT[cell(3)], covered[700] = true, true, true
			local T = race()[3]
			assert.is_false(tactictm:isHeld(T))
			dead(COM)
			assert.is_true(tactictm:isHeld(race()[3]))
		end)
	end)

	describe("the vote", function()
		local function item(X) -- commander of the cell X
			race()
			tactictm:voteCells(tactictm.RACE, tactictm.raceCount, 128, 640)
			local V = tactictm:raceAt(cell(X)).ITEMS
			return math.floor(V.commander * 100) / 100
		end

		it("the item commander: of three 0.33, 0.66, 1, in his cell alone", function()
			spot(5, 200, 640)
			seen(COM, 700, 650)
			seen(COM + 1, 700, 100)
			seen(COM + 2, 200, 100)
			assert.same({ 0, 0.33 }, { item(1), item(3) })
			dead(COM + 1)
			assert.same({ 0, 0.66 }, { item(1), item(3) })
			dead(COM + 2)
			assert.same({ 0, 1 }, { item(1), item(3) })
			hidden(COM) -- remembered
			assert.equal(1, item(3))
		end)

		it("of one at the start: 1; it is in the vote with weight 1", function()
			spot(5, 700, 640)
			race()
			tactictm:voteCells(tactictm.RACE, tactictm.raceCount, 128, 640)
			local T = tactictm:raceAt(cell(3))
			local before = T.vote - T.ITEMS.unarmed - T.ITEMS.armed
			seen(COM, 700, 650)
			assert.equal(1, item(3))
			assert.near(before + 1, T.vote - T.ITEMS.unarmed - T.ITEMS.armed, 1e-9)
		end)
	end)

	describe("the risk", function()
		before_each(all)

		local function bar(X, start) -- the least metal over 100 of the enemy with which the cell X is a target, by 0.01
			for n = 1, 400 do
				ratio[cell(X)] = n / 100
				if tactictm:targetWins(LINE, race()[X], start) then
					return n / 100 - 0.01
				end
			end
		end

		it("all alive, or one at the start: the bar of every other target", function()
			seen(COM, 700, 650)
			for _, start in ipairs({ false, true }) do
				assert.near(1, bar(3, start), 1e-6)
				assert.near(1, bar(2, start), 1e-6)
			end
			seen(COM + 1, 700, 100)
			seen(COM + 2, 200, 100)
			assert.near(1, bar(3), 1e-6)
		end)

		it("the last of three, by the boldness from 0 to 1; a cell with no commander: as before", function()
			seen(COM, 700, 650)
			enemyam.commandersStart = 3
			-- twice holdRatio is 2 * (1 - the boldness)
			for _, CASE in ipairs({ { 0, 2 }, { 0.5, 1 * 2 / 3 }, { 0.9, 0.2 * 0.4 } }) do
				bold = CASE[1]
				assert.near(CASE[2], bar(3), 0.011)
				assert.near(CASE[2], bar(3, true), 0.011)
				assert.near(2 * (1 - bold), bar(2), 0.011)
			end
			bold = 1.7
			assert.near(1 / 3, tactictm:comRisk(), 1e-9)
			bold = -0.2
			assert.equal(1, tactictm:comRisk())
		end)

		it("to stay too: at the target (exit), and where the army is (leave)", function()
			for _, CASE in ipairs({ { 1, 0.49, false }, { 3, 0.34, true }, { 3, 0.33, false } }) do
				hunts(700, 650)
				enemyam.commandersStart = CASE[1]
				wins(3, CASE[2])
				assert.equal(CASE[3], turn() ~= nil)
				if CASE[3] then
					tactictm:pushEnd(LINE, "t2", world.frame, 0)
				end
				tactictm.phase = "line"
				hunts(700, 650)
				enemyam.commandersStart = CASE[1]
				local READ = tactictm.READS.here
				tactictm.readHere = function()
					READ.localRatio, READ.exchange, READ.edge, READ.holdRatio = CASE[2], 1, CASE[2], 0.5
					READ.x, READ.z, READ.theirs, READ.ours, READ.killed, READ.lost = 0, 0, 100, 40, 0, 0
					READ.advance, READ.caution, READ.risk = 0.5, 0.5, 1
					return READ
				end
				assert.equal(CASE[3], not tactictm:armyFight(LINE, world.frame))
				assert.is_true(not CASE[3] or tactictm.fight) -- the fight goes by the whole holdRatio
				tactictm.readHere = nil
				if CASE[3] then
					tactictm:pushEnd(LINE, "t2", world.frame, 0)
				end
				tactictm.phase, tactictm.fight = "line", false
			end
			assert.equal(1, #M.lines("push .* event=leave .* risk=0.67 "))
			assert.equal(1, #M.lines("push .* event=exit .* risk=0.67 "))
			assert.equal(2, #M.lines("comtarget event=chase step=end .* why=leave "))
		end)
	end)

	it("in the gather the target follows him: no switch; then the push goes where he is", function()
		seen(COM, 700, 650)
		wins(3)
		M.moveTo(LINE.MEMBERS, 128, 640, 1, 1)
		M.moveTo(LINE.MEMBERS, 900, 100, 2, 2)
		M.moveTo(LINE.MEMBERS, 128, 100, 3, 3)
		for _, behaviour in ipairs(LINE.MEMBERS) do
			behaviour.lineAtX, behaviour.lineAtZ = behaviour:Position()
		end
		tactictm.gatherLook = function()
			return 0, 0
		end
		assert.is_nil(turn())
		assert.same({ "gather", COM, 700 }, { tactictm.phase, tactictm.GATHER.com, tactictm.GATHER.x })
		seen(COM, 400, 660)
		wins(2)
		assert.is_nil(turn())
		assert.same({ COM, cell(2), 400 }, { tactictm.GATHER.com, tactictm.GATHER.i, tactictm.GATHER.x })
		assert.equal(0, #M.lines("event=switch"))
		assert.equal(0, #M.lines("event=cancel"))
	end)

	describe("the chase", function()
		it("another cell, one won before too: the same target, where he is now; no switch, no vote", function()
			hunts(700, 650)
			local votes = #M.lines("pushvote")
			seen(COM, 740, 700)
			assert.same({ 740, 700 }, turn())
			tactictm.WON_CELLS[cell(4)] = true
			seen(COM, 800, 700)
			assert.same({ 800, 700 }, turn())
			local T = tactictm.PUSH
			assert.same({ COM, cell(4), "advance", { cell(4) } }, { T.com, T.i, tactictm.phase, stack() })
			assert.equal(votes, #M.lines("pushvote"))
			assert.equal(0, #M.lines("event=switch"))
			assert.equal(
				1,
				#M.lines("comtarget event=chase step=start com=700 owner=%d from=start cell=" .. cell(3) .. "$")
			)
		end)

		it("arrived he is not won while he lives; out of the cell the army is on its way again", function()
			hunts(700, 650)
			armyAt(650, 640)
			turn()
			assert.equal("arrive", tactictm.phase)
			turn()
			turn()
			assert.same({ "arrive", 0 }, { tactictm.phase, #M.lines("victory event=won") })
			seen(COM, 900, 650)
			assert.same({ 900, 650 }, turn())
			assert.same({ "advance", cell(4) }, { tactictm.phase, tactictm.PUSH.i })
			assert.equal(0, #M.lines("event=gather .*x=900"))
		end)

		it("lost, his last place seen empty: the push goes on by the vote, or ends with no target", function()
			for _, there in ipairs({ true, false }) do
				hunts(700, 650)
				hidden(COM)
				ratio[cell(3)] = 60
				assert.same({ 700, 650 }, turn()) -- remembered
				spot(5, 900, 600)
				wins(4, there and 50 or 0.1)
				enemyam.COMMANDERS_GONE[COM].out = true
				local AT = turn()
				assert.same(there and { 896, 640 } or nil, AT)
				assert.equal(there and 1 or 2, #M.lines("comtarget event=chase step=end .* why=lost seconds=3 way=0$"))
				if there then
					assert.same({ "advance", { cell(4) } }, { tactictm.phase, stack() })
					assert.is_nil(tactictm.STACK_OUT[cell(3)]) -- the place is no less a target
					tactictm:pushEnd(LINE, "leave", world.frame, 0)
				else
					assert.equal(1, #M.lines("push .* event=gone .* end=gone$"))
				end
				tactictm.phase, OPEN = "line", {}
				enemyam.COMMANDERS_GONE[COM] = nil
			end
		end)

		it("dead in a cell with nothing: no builder, no wait, the vote at once; none: the push is over", function()
			hunts(700, 650)
			armyAt(650, 640)
			turn()
			spot(5, 900, 600)
			wins(4)
			dead(COM)
			assert.same({ 896, 640 }, turn())
			assert.is_nil(tactictm.WON)
			assert.same({ "advance", { cell(4) } }, { tactictm.phase, stack() })
			assert.equal(1, #M.lines("comtarget event=chase step=end com=700 .* why=dead "))
			tactictm:fallenLines()
			assert.equal(1, #M.lines("comtarget event=dead com=700 owner=%d target=yes alive=0$"))
			tactictm:pushEnd(LINE, "leave", world.frame, 0)
			tactictm.phase, OPEN = "line", {}
			armyAt(128, 640)
			hunts(700, 650)
			wins(1, 0.1)
			dead(COM)
			assert.is_nil(turn())
			assert.equal(1, #M.lines("push .* event=done .* end=finished$"))
			assert.is_nil(tactictm.WON)
		end)

		it("dead in a cell with a spot: the place is the target, won as every other", function()
			spot(5, 600, 600)
			hunts(700, 650)
			seen(COM, 720, 650)
			turn()
			dead(COM)
			assert.same({ 640, 640 }, turn()) -- its centre
			local T = tactictm.PUSH
			assert.same({ cell(3), "mex", 1, { cell(3) } }, { T.i, T.kind, T.spotCount, stack() })
			assert.is_nil(T.com)
			assert.equal(0, #M.lines("event=switch"))
			armyAt(650, 640)
			turn()
			assert.equal("arrive", tactictm.phase)
			turn()
			assert.same({ cell(3), true, { 5 } }, { tactictm.WON.i, tactictm.WON.waits, tactictm.WON.SPOTS })
			assert.equal(1, #M.lines("victory event=won cell=" .. cell(3) .. " .* why=mex "))
		end)
	end)

	describe("the stack", function()
		before_each(function() -- a push for the spot of the cell 4
			spot(5, 900, 600)
			wins(4, 2)
			assert.same({ 896, 640 }, turn())
			world.sight[cell(3)] = true
			ratio[cell(3)] = 1
			turn()
			assert.same({ cell(4) }, stack()) -- the cell 3 looked at: empty
		end)

		it("he comes in sight in a cell looked at before: on top, if better and closer", function()
			ratio[cell(3)] = 3
			seen(COM, 700, 650)
			assert.same({ 700, 650 }, turn())
			assert.same({ cell(4), cell(3) }, stack())
			assert.equal(
				1,
				#M.lines("stack event=in cell=" .. cell(3) .. " kind=enemy .* estimate=3.00 topestimate=2.00 ")
			)
			assert.equal(1, #M.lines("comtarget event=chase step=start .* from=stack "))
		end)

		it("no better: not; and once in a march", function()
			ratio[cell(3)] = 1.9
			seen(COM, 700, 650)
			assert.same({ 896, 640 }, turn())
			assert.equal(1, #M.lines("stack event=no why=estimate cell=" .. cell(3) .. " kind=enemy"))
			ratio[cell(3)] = 3
			assert.same({ 896, 640 }, turn())
		end)

		it("lost or dead: back to the one under him, with no vote", function()
			for _, over in ipairs({ "lost", "dead" }) do
				ratio[cell(3)] = 3
				seen(COM, 700, 650)
				assert.same({ 700, 650 }, turn())
				local votes = #M.lines("pushvote")
				if over == "dead" then
					dead(COM)
				else
					hidden(COM)
					enemyam.COMMANDERS_GONE[COM].out = true
				end
				assert.same({ 896, 640 }, turn())
				assert.same({ cell(4) }, stack())
				assert.equal(votes, #M.lines("pushvote"))
				local out = over == "dead" and "won" or "gone"
				assert.equal(
					1,
					#M.lines("stack event=out why=" .. out .. " cell=" .. cell(3) .. " kind=enemy depth=1$")
				)
			end
		end)

		it("under another target he is looked at where he is now", function()
			ratio[cell(3)] = 3
			seen(COM, 700, 650)
			turn()
			armyAt(250, 640)
			spot(6, 400, 600)
			ratio[cell(2)] = 4
			world.sight[cell(2)] = true
			assert.same({ 384, 640 }, turn())
			seen(COM, 900, 700)
			ratio[cell(2)] = 0.1
			assert.same({ 900, 700 }, turn()) -- the one on top lost
			assert.same({ cell(4), cell(4) }, stack())
			assert.equal(COM, tactictm.PUSH.com)
		end)
	end)

	it("the black box: at a vote a line for each commander alive, known or not, with his place in it", function()
		all()
		enemyam.COMMANDERS[COM + 1], enemyam.commandersAlive, enemyam.commandersStart = SgoTeam.ENEMY_TEAM, 1, 2
		spot(5, 900, 600)
		hunts(700, 650)
		local KNOWN = "comtarget event=gather com=700 owner=%d known=yes seen=yes cell="
			.. cell(3)
			.. " cells=4 place=%d"
			.. " alive=2 start=3 boldness=0.50 vote=%d+%.%d%d estimate=50.00 bar=0.83 fullbar=1.00 near=0.50 "
		assert.equal(1, #M.lines(KNOWN))
		assert.equal(
			1,
			#M.lines(
				"event=start com=701 owner=%d known=no seen=no cell=0 cells=4 place=0 alive=2 start=3 boldness=0.50$"
			)
		)
	end)
end)
