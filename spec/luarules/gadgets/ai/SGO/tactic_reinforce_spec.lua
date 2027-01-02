---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- tactic_reinforce.lua (order 118, pandaro): who waits on the line goes in a block to the army that is out, all the free or
-- all the line; and tactic_victory.lua: the army goes back to defend only if who is on the line does not win alone
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO tactic_reinforce", function()
	local FRONT, JOIN, GUARD, BLOCK = 0, -2, -3, -4
	local PW = 54 -- the metal of an armpw: with holdRatio 0.5 a force wins with more metal than the enemy
	local ARMY_X, LINE_X = 3000, 700
	local M, world, militarytm, tactictm, list ---@type table, table, table, table, table
	local there, onLine ---@type number, number the metal of the enemy where the army is, and on the line
	local fake ---@type boolean false: the real balance

	local function plan(frames) -- a turn of the army
		world.frame = world.frame + (frames or 57)
		militarytm:lookPosts(world.frame)
		M.nextTurn()
		militarytm:postSquad(M.squadOf(list[1]))
		militarytm:turnLines(world.frame)
	end

	local function posts() -- the post of every unit
		local OUT = {}
		for n, behaviour in ipairs(list) do
			OUT[n] = behaviour.post or false
		end
		return OUT
	end

	-- the army out, of the units 1 to count at ARMY_X; the others wait on the line, the last the closest to it
	local function army(count, state)
		for n, behaviour in ipairs(list) do
			behaviour.post = n <= count and FRONT or JOIN
			M.moveTo(list, n <= count and ARMY_X or LINE_X + 10 * n, 500, n, n)
		end
		local T = M.spotTarget(5, 600, 600)
		T.x, T.goX, T.centreX = 4000, 4000, 4000
		tactictm.PUSH = T
		SgoTeam.armyIs(tactictm, state or "advance")
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm, tactictm = M.world, M.militarytm, M.world.ai.tactictm
		list = M.army(8)
		M.atBase(list)
		M.turn()
		world.ai.enemyam.STARTS = { [SgoTeam.ENEMY_TEAM] = { x = 6000, z = 500 } }
		world.ai.alliesam.Base = function()
			return 300, 500
		end
		tactictm.enemyX, tactictm.enemyZ, tactictm.wayX, tactictm.wayZ = 6000, 500, 1, 0
		local XS, ZS = { LINE_X, LINE_X }, { 300, 500 }
		tactictm.Line = function()
			return XS, ZS, 2
		end
		tactictm.ClosestFront = function()
			return LINE_X, 500, 0
		end
		tactictm.Ahead = function(_, x)
			return x - LINE_X
		end
		tactictm.InLane = function()
			return true
		end
		tactictm.stackMarch = function() end
		tactictm.targetLost = function()
			return false
		end
		there, onLine, fake = 0, 0, true
		local controlam = world.ai.controlam
		local FoesAt, LocalRatio = controlam.FoesAt, controlam.LocalRatio
		controlam.BoldNow = function()
			return 0
		end
		tactictm.holdAt = function()
			return 0.5, 0.25, 1
		end
		controlam.FoesAt = function(self, x, z, ahead)
			return not fake and FoesAt(self, x, z, ahead) or fake and (x > 2000 and there or onLine)
		end
		controlam.LocalRatio = function(self, x, z, team, force, ahead)
			if not fake then
				return LocalRatio(self, x, z, team, force, ahead)
			end
			local theirs = self:FoesAt(x, z, ahead)
			return theirs > 0 and force / theirs or math.huge, force, theirs
		end
		world.env.DebugGM.BLACKBOX = true
	end)

	it("the free are enough: all of them go, the closest to the army, and the line still wins", function()
		army(4)
		there, onLine = 5 * PW, 1.5 * PW -- the army alone does not win; two stay
		plan()
		assert.same({ FRONT, FRONT, FRONT, FRONT, JOIN, JOIN, BLOCK, BLOCK }, posts())
		local text = "reinforce event=go why=free units=2 metal=108 army=216 foes=270 line=108 linefoes=81 secs="
		assert.equal(1, #M.lines(text))
	end)

	it("the free are not enough, the whole line is: all of it goes", function()
		army(4)
		there, onLine = 7 * PW, 1.5 * PW
		plan()
		assert.same({ FRONT, FRONT, FRONT, FRONT, BLOCK, BLOCK, BLOCK, BLOCK }, posts())
		assert.equal(1, #M.lines("reinforce event=go why=all units=4 metal=216 army=216 foes=378 line=0 linefoes=81"))
	end)

	it("nobody goes if the whole line is not enough either, nor less than half of the army", function()
		army(4)
		there = 8 * PW
		plan()
		assert.is_nil(tactictm.BLOCK)
		there, onLine = 4.5 * PW, 2.5 * PW -- one is free, and with it the army wins
		plan()
		there = 0 -- already won there
		plan()
		army(6)
		there, onLine = 6 * PW, 0 -- the whole line, two of six
		plan()
		assert.is_nil(tactictm.BLOCK)
		assert.equal(0, #M.lines("reinforce event=go"))
		there = 7 * PW -- under half, enough or not
		plan()
		assert.is_nil(tactictm.BLOCK)
		army(5) -- three of five
		plan()
		assert.same({ BLOCK, BLOCK, BLOCK }, { list[6].post, list[7].post, list[8].post })
	end)

	it("a place won is not of the line that has to hold, nor of who waits", function()
		tactictm.Line = function() -- through the place won
			return { LINE_X, ARMY_X }, { 500, 500 }, 2
		end
		tactictm.ClosestFront = function()
			return ARMY_X, 500, 0
		end
		tactictm.HomeLine = function()
			return { LINE_X }, { 500 }, 1
		end
		army(4, "arrive")
		there, onLine = 5 * PW, 0.5 * PW
		plan()
		assert.same({ LINE_X, 500 }, { militarytm.POST_X[JOIN], militarytm.POST_Z[JOIN] })
		assert.equal(1, #M.lines("event=go why=free units=3 metal=162 army=216 foes=270 line=54 linefoes=27 "))
	end)

	it("goes at once with no enemy anywhere, but not out of a push", function()
		army(4)
		tactictm.PUSH = nil
		SgoTeam.armyIs(tactictm, "gather")
		tactictm.pushStart = function() end
		tactictm.gatherX, tactictm.gatherZ = LINE_X, 500
		plan()
		assert.is_nil(tactictm.BLOCK)
		army(4, "arrive")
		plan()
		assert.same({ BLOCK, BLOCK, BLOCK, BLOCK }, { unpack(posts(), 5) })
	end)

	it("counts the enemy far from the line that may be there before the block", function()
		fake = false
		local UNIT = { mtype = "bot", metalCost = 2.5 * PW, speed = 0, RANGE = { G = 200 }, name = "foe" }
		world.enemies[1] = { id = 900, UNIT = UNIT, x = LINE_X, z = 1500 }
		army(4)
		UNIT.speed = 60
		plan()
		assert.is_nil(tactictm.BLOCK) -- three have to stay
		UNIT.speed = 0
		plan()
		assert.equal(1, #M.lines("event=go why=free units=4 .* linefoes=0 "))
	end)

	it("the group of raiders is not of the line: not counted, and it does not go", function()
		M.guard(list[8])
		militarytm:leave(list[8])
		army(4)
		list[8].post = GUARD
		plan()
		assert.same({ FRONT, FRONT, FRONT, FRONT, BLOCK, BLOCK, BLOCK, GUARD }, posts())
	end)

	describe("why no block goes", function()
		local function told(count, text) -- the lines event=no till now, and the last one
			local LINES = M.lines("reinforce event=no")
			assert.equal(count, #LINES)
			assert.is_truthy(string.find(LINES[count], text))
		end

		it("nobody waits on the line", function()
			army(8)
			plan()
			told(1, "why=nobody army=432 line=0$")
		end)

		it("the whole line is not enough", function()
			army(4)
			there = 8 * PW
			plan()
			told(1, "why=weak army=216 line=216 units=4 metal=216 foes=432 linefoes=0 secs=%d+%.%d$")
		end)

		it("the army wins alone and the line can spare nobody", function()
			army(4)
			there, onLine = PW, 4 * PW
			plan()
			told(1, "why=pressed army=216 line=216 units=0 metal=0 foes=54 linefoes=216 secs=")
		end)

		it("who may go is less than half of the army", function()
			army(4)
			there, onLine = 4.5 * PW, 2.5 * PW
			plan()
			told(1, "why=half army=216 line=216 units=1 metal=54 foes=243 linefoes=135 secs=")
		end)

		it("a block is on its way", function()
			army(4)
			plan()
			assert.equal(0, #M.lines("reinforce event=no"))
			plan()
			plan()
			told(1, "why=busy army=216 line=0$")
		end)

		it("the line has no cell, or who waits does not move", function()
			army(4)
			tactictm.HomeLine = function()
				return {}, {}, 0
			end
			plan()
			told(1, "why=noline army=216 line=216$")
			tactictm.HomeLine = nil
			local PAWN = world.DEFS[world.ids.armpw]
			local speed = PAWN.speed
			PAWN.speed = 0
			plan()
			PAWN.speed = speed
			told(2, "why=speed army=216 line=216$")
		end)

		it("one line for the same reason, another when it changes", function()
			army(4)
			tactictm.armyFight = function() end
			there = 8 * PW
			plan()
			there = 9 * PW
			plan()
			told(1, "why=weak .* foes=432 ")
			there, onLine = 4.5 * PW, 2.5 * PW
			plan()
			told(2, "why=half ")
			there, onLine = 8 * PW, 0
			plan()
			told(3, "why=weak ")
		end)

		it("written again in the next push, and after a block", function()
			army(4)
			there = 8 * PW
			plan()
			tactictm:pushEnd(militarytm.LINES[FRONT], "t2", world.frame, 0)
			army(4)
			plan()
			told(2, "why=weak ")
			there = 0
			plan() -- a block goes
			plan()
			told(3, "why=busy ")
			M.moveTo(list, ARMY_X, 500, 5, 8)
			plan() -- it arrives
			plan()
			told(4, "why=nobody ")
		end)

		it("nothing without the black box, nor out of a push", function()
			tactictm.pushStart = function() end
			tactictm.gatherX, tactictm.gatherZ = LINE_X, 500
			army(4)
			tactictm.PUSH = nil
			SgoTeam.armyIs(tactictm, "gather")
			there = 8 * PW
			plan()
			assert.equal(0, #M.lines("reinforce"))
			army(4)
			world.env.DebugGM.BLACKBOX = false
			plan()
			assert.equal(0, #M.lines("reinforce"))
			assert.is_nil(tactictm.stayWhy)
			world.env.DebugGM.BLACKBOX = true
			plan()
			told(1, "why=weak ")
		end)
	end)

	describe("on its way", function()
		before_each(function()
			army(4)
			plan()
		end)

		it("goes to the middle of the army by MOVE, beyond the line, where who waits may not go", function()
			local last = nil
			for _, ORDER in ipairs(world.orders) do
				last = ORDER.unit == list[8].id and ORDER or last
			end
			assert.same({ SgoTeam.CMD.MOVE, ARMY_X - 60 }, { last.commands[1], last.params[1][1] }) -- in the second row
			assert.equal("reinforce", list[8].why)
			assert.equal("reinforce", militarytm:placeOf(list[8]))
			assert.is_true(select(3, tactictm:MayGo(list[8], 2000, 500)))
			list[8].post = JOIN
			assert.is_false(select(3, tactictm:MayGo(list[8], 2000, 500)))
		end)

		it("is not of the army: its middle, its strength and who is ahead are as without it", function()
			M.moveTo(list, 3300, 500, 1, 1)
			plan()
			local LINE = militarytm.LINES[FRONT]
			assert.same({ 4, 3075, 4 * PW }, { LINE.count, LINE.x, tactictm.READS.here.ours })
			assert.equal(4, militarytm.LINES[BLOCK].count)
			assert.is_nil(list[1].waitX)
			assert.equal("advance", tactictm.phase)
		end)

		it("does not keep the army from arriving, however many they are", function()
			army(3)
			tactictm.BLOCK = nil
			plan()
			M.moveTo(list, 600, 600, 1, 3) -- in the cell of the target
			M.moveTo(list, 2000, 500, 4, 8)
			plan()
			assert.equal(5, militarytm.LINES[BLOCK].count)
			assert.equal("arrive", tactictm.phase)
		end)

		it("does not turn back when the count changes, nor does another go", function()
			there, onLine = 20 * PW, 0
			tactictm.armyFight = function() end
			list[9] = M.unit("armpw", LINE_X, 500)
			list[10] = M.unit("armpw", LINE_X, 500)
			plan()
			assert.same({ BLOCK, BLOCK, BLOCK, BLOCK, JOIN, JOIN }, { unpack(posts(), 5) })
			there = 0
			plan()
			assert.same({ JOIN, JOIN }, { list[9].post, list[10].post })
			assert.equal(1, #M.lines("reinforce event=go"))
		end)

		it("near the middle of the army it is of the army", function()
			M.moveTo(list, ARMY_X - 650, 500, 5, 8)
			plan()
			assert.equal(BLOCK, list[5].post)
			M.moveTo(list, ARMY_X - 550, 500, 5, 7) -- three quarters of it
			plan()
			assert.equal(1, #M.lines("reinforce event=arrive units=4 metal=216 frames=114$"))
			plan()
			assert.equal(8, militarytm.LINES[FRONT].count)
			assert.is_nil(tactictm.BLOCK)
		end)

		it("the push over first: it goes back to the line with the others", function()
			plan()
			tactictm:pushEnd(militarytm.LINES[FRONT], "t2", world.frame, 0)
			assert.equal(1, #M.lines("reinforce event=late units=4 metal=216 frames=57$"))
			plan()
			assert.same({ FRONT, FRONT, FRONT, FRONT, FRONT, FRONT, FRONT, FRONT }, posts())
			assert.is_nil(militarytm.LINES[BLOCK])
		end)

		it("all dead: another may go", function()
			for n = 8, 5, -1 do
				list[n]:OwnerDead()
				list[n] = nil
			end
			plan()
			assert.equal(1, #M.lines("reinforce event=dead units=0"))
			assert.is_nil(tactictm.BLOCK)
		end)
	end)

	describe("the return to defend", function()
		local holds ---@type boolean
		before_each(function()
			holds = false
			world.ai.alliesam.HoldsPlace = function()
				return holds
			end
			world.ai.builderstm.VictoryBuilder = function()
				return nil, true
			end
		end)

		local function win(count) -- the army has won its target
			army(count, "arrive")
			plan()
			plan()
			assert.is_true(tactictm.WON.waits)
		end

		it("not if who is on the line wins alone there", function()
			onLine = 3.5 * PW
			win(3) -- not enough on the line; the five there are
			plan()
			assert.is_not_nil(tactictm.PUSH)
			holds = true
			plan()
			assert.equal(
				1,
				#M.lines("victory event=end .* why=done .* lineratio=1.43 avoided=yes linex=700 linez=300 ours=")
			)
		end)

		it("a return that is not avoided at the end is not told as avoided", function()
			onLine = 3.5 * PW
			win(3)
			plan()
			onLine = 20 * PW
			plan()
			assert.is_nil(tactictm.PUSH)
			assert.equal(1, #M.lines("victory event=end .* why=hold .* avoided=no linex=700 linez=300 ours="))
		end)

		it("if nobody wins there but all together", function()
			win(6) -- two on the line: too few to go
			onLine = 6 * PW
			plan()
			assert.is_nil(tactictm.PUSH)
			assert.equal(
				1,
				#M.lines("victory event=end .* why=hold .* lineratio=0.33 avoided=no linex=700 linez=300 ours=")
			)
		end)

		it("not for a raider with the line empty", function()
			win(8)
			onLine = PW
			plan()
			assert.is_not_nil(tactictm.PUSH)
			holds = true
			plan()
			assert.equal(
				1,
				#M.lines("victory event=end .* why=done .* lineratio=0.00 avoided=no linex=700 linez=300 ours=")
			)
		end)

		it("not for the enemy on the way to the place won, only for the line without it", function()
			local WAY_X = 1800
			tactictm.Line = function() -- through the place won
				return { LINE_X, WAY_X, ARMY_X }, { 500, 500, 500 }, 3
			end
			tactictm.HomeLine = function()
				return { LINE_X }, { 500 }, 1
			end
			local home, way = 0, 20 * PW
			world.ai.controlam.FoesAt = function(_, x)
				return x == LINE_X and home or x == WAY_X and way or 0
			end
			win(6)
			plan()
			assert.is_not_nil(tactictm.PUSH)
			home = 6 * PW -- less than on the way
			plan()
			assert.is_nil(tactictm.PUSH)
			assert.equal(1, #M.lines("victory event=end .* why=hold .* linex=700 linez=500 ours="))
		end)

		it("the damage given and taken in the push does not count on the line", function()
			win(6)
			local LINE = militarytm.LINES[FRONT]
			LINE.PHASE.dealt, LINE.PHASE.hurt = 0, 100 * PW
			onLine = 3 * PW -- twice over it: the army holds the line large
			plan()
			assert.equal(100 * PW, LINE.PHASE.hurt)
			assert.is_not_nil(tactictm.PUSH)
		end)
	end)
end)
