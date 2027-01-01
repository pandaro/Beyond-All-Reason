---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- raider_tm.lua (order 112, pandaro): how much metal of raiders the group of the team wants, which leak it goes to, where it
-- waits. The line at z 1024, the enemy toward +z; our section x from 0 to 1000, the one of the ally from 800 on: from 800
-- to 1000 both. Our base at 300, 300, the one of the ally at 1500, 300
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local OURS, ALLIED = SgoTeam.TEAM, SgoTeam.TEAM + 4

describe("SGO raider_tm", function()
	local M ---@type table the military world of SgoTeam
	local world, raidertm, tactictm, signalsam ---@type table, table, table, table
	local list ---@type table[] two armpw of the group, 54 metal each, at 300, 500
	local MADE ---@type number[] what the labs make: metal, number
	local income ---@type number of metal, a second

	local function blob(id, x, z, metal, count)
		local BLOB = M.newBlob(id, x, z, metal or 20)
		BLOB.KNOWN.count = count or 1
		world.blobs.G[#world.blobs.G + 1] = BLOB
		return BLOB
	end

	local function look(frame)
		local _, _, fronts = tactictm:Line()
		tactictm:leakLook(frame or 100)
		raidertm:guardLook(fronts, frame or 100)
		local LEAK = raidertm.guardTarget
		return LEAK and LEAK.blobId, raidertm.guardWhy
	end

	before_each(function()
		M = SgoTeam.military()
		world, raidertm, tactictm = M.world, M.raidertm, M.world.ai.tactictm
		signalsam = world.ai.signalsam
		world.env.DebugGM.BLACKBOX = true
		world.env.Game.mapSizeX, world.env.Game.mapSizeZ = 2048, 2048
		tactictm.Line = function()
			return { 128, 384, 640, 896 }, { 640, 640, 640, 640 }, 4
		end
		tactictm.wayX, tactictm.wayZ = 0, 1
		tactictm.Ahead = function(_, _, z)
			return z - 1024
		end
		tactictm.LineDistance = function(_, _, z)
			return (z - 1024) ^ 2
		end
		tactictm.InPart = function(_, x)
			return x <= 1000
		end
		tactictm.InPartOf = function(_, team, x)
			return team == OURS and x <= 1000 or team == ALLIED and x >= 800
		end
		world.ai.alliesam.TEAMS = { OURS, ALLIED }
		world.ai.alliesam.Base = function(_, team)
			return team == OURS and 300 or 1500, 300
		end
		world.ai.alliesam.CellDefence = function()
			return 0
		end
		world.ai.damageam = {
			Destroyed = function()
				return 0, 0
			end,
		}
		income = 0
		world.ai.economytm = {
			Now = function(_, resource, field)
				return resource == "metal" and field == "income" and income
			end,
		}
		MADE = { 0, 0 }
		world.ai.labstm.RaidersMade = function()
			return MADE[1], MADE[2]
		end
		list = M.army(2)
		M.moveTo(list, 300, 500)
		M.guard(list[1])
		M.guard(list[2])
	end)

	it(
		"a raider made for a lot of scouts is a scout: not of the group, nor of the raiders alive (order 151)",
		function()
			raidertm.guardWants = function()
				return math.huge
			end
			local function out(purpose) -- an armpw of a lot of that purpose, out of its lab: what it is, and the raiders alive
				local PurposeOfUnit = world.ai.alliesam.PurposeOfUnit
				world.ai.alliesam.PurposeOfUnit = function()
					return purpose
				end
				world.ai.armygm.UNITS.armpw.raider = true
				local behaviour = M.unit("armpw", 300, 500)
				world.ai.alliesam.PurposeOfUnit = PurposeOfUnit
				return behaviour:internalName(), (raidertm:RaidersAlive())
			end
			assert.same({ "scoutb", 2 * 54 }, { out("scout") })
			assert.same({ "raiderb", 3 * 54 }, { out("army") })
		end
	)

	describe("the quota by the income, with LEAK_QUOTA off", function()
		before_each(function()
			raidertm.LEAK_QUOTA = false
		end)

		local function lacks(perSecond) -- with this income: the metal it lacks, if one that comes out joins
			income = perSecond
			return { raidertm:GuardLacks(), raidertm:GuardOpen() }
		end

		it("15 seconds of the metal income, up and down with it, at any minute; none without income", function()
			raidertm.GUARDS = {}
			world.frame = 20 * 1800
			assert.same({ 0, false }, lacks(0))
			assert.same({ 150, true }, lacks(10))
			assert.same({ 300, true }, lacks(20))
			assert.same({ 75, true }, lacks(5))
		end)

		it("the group just under it, at it and just over it", function() -- two armpw, 108
			assert.same({ 1.5, true }, lacks(7.3))
			assert.same({ 0, false }, lacks(7.2))
			assert.same({ -1.5, false }, lacks(7.1))
		end)

		it("with the income down nobody leaves", function()
			lacks(20)
			assert.same({ -108, false }, lacks(0))
			look()
			assert.same({ 108, 2 }, { raidertm:GuardForce() })
			assert.same({ true, true }, { list[1].guard, list[2].guard })
		end)

		it("one being made fills it, and joins once out", function()
			MADE = { 54, 1 }
			assert.same({ -12, true }, lacks(10))
			assert.same({ 63, true }, lacks(15))
		end)

		it("the dead do not count", function()
			assert.same({ 42, true }, lacks(10))
			list[1]:OwnerDead()
			assert.same({ 96, true }, lacks(10))
		end)

		it("one of level 2 alone fills it", function()
			raidertm.GUARDS = { { UNIT = { metalCost = 180, techLevel = 2 } } }
			assert.same({ -30, false }, lacks(10))
			assert.same({ 45, true }, lacks(15))
		end)

		it("the same whatever is seen, or passes the line in our section", function()
			income = 10
			M.seen(901, "armrock", 1900, 1900)
			blob(7, 500, 900, 5000, 30)
			assert.equal(7, (look(9000)))
			assert.equal(42, raidertm:GuardLacks())
		end)
	end)

	describe("where it waits", function()
		local DEFENCE ---@type number[] of the four cells of the section, at x 128, 384, 640, 896 and z 640

		before_each(function()
			DEFENCE = { 0, 0, 0, 0 }
			world.ai.alliesam.CellDefence = function(_, team, i)
				assert.equal(OURS, team)
				for n = 1, 4 do
					if i == world.grid:RawPosToIndex(256 * n - 128, 640) then
						return DEFENCE[n]
					end
				end
			end
		end)

		local function wait()
			look()
			assert.same({ raidertm.waitX, raidertm.waitZ }, { raidertm.guardX, raidertm.guardZ })
			return { raidertm.waitX, raidertm.waitZ }
		end

		it("half of the way from the middle of the base to the only uncovered cell", function()
			DEFENCE = { 85, 85, 0, 85 }
			assert.same({ 470, 470 }, wait())
			assert.equal(world.grid:RawPosToIndex(640, 640), raidertm.waitCell)
		end)

		it("of two the farthest from the middle of the section, here x 512", function()
			DEFENCE = { 85, 85, 0, 0 }
			assert.same({ 598, 470 }, wait())
			DEFENCE = { 0, 0, 0, 85 }
			assert.same({ 214, 470 }, wait())
		end)

		it("all covered: the cell with the least defence; again when a tower is there", function()
			DEFENCE = { 300, 85, 170, 300 }
			assert.same({ 342, 470 }, wait())
			DEFENCE[2] = 400
			assert.same({ 470, 470 }, wait())
			assert.equal(170, raidertm.waitDefence)
		end)

		it("without a base at the cell, without a line nowhere", function()
			world.ai.alliesam.Base = function() end
			DEFENCE = { 85, 85, 0, 85 }
			assert.same({ 640, 640 }, wait())
			tactictm.Line = function()
				return {}, {}, 0
			end
			look()
			assert.is_nil(raidertm.guardX)
		end)
	end)

	describe("which leak", function()
		it("one in our section: at once, always, though the group of the ally is closer", function()
			signalsam:GuardAt(ALLIED, 900, 900)
			assert.same({ nil, nil }, { look() })
			blob(7, 900, 900) -- of both
			assert.same({ 7, "mine" }, { look() })
			assert.same({ 900, 900 }, { raidertm.guardX, raidertm.guardZ })
		end)

		it("the closest of ours, also once on another; what is in sight before what is lost", function()
			blob(7, 900, 900)
			blob(8, 300, 900)
			assert.equal(8, (look()))
			M.moveTo(list, 900, 800)
			assert.equal(7, (look()))
			table.remove(world.blobs.G, 1) -- 7 is lost, and close
			assert.equal(8, (look()))
		end)

		-- order 149 bis (pandaro)
		describe("of ours, the closest now, whenever it is met and however big", function()
			local nextID ---@type integer

			before_each(function()
				nextID = 11
			end)

			local function group(id, x, z, count, name) -- a blob of count units at x, z, of the type name (nil: dots)
				local BLOB = blob(id, x, z, 54 * count, count)
				for _ = 1, count do
					local ENEMY =
						{ id = nextID, INDEX = world.grid:RawPosToIndex(x, z), layer = "G", set = "los", x = x, z = z }
					ENEMY.UNIT = name and world.DEFS[world.ids[name]] or nil
					world.enemies[#world.enemies + 1], world.enemyUnits[nextID] = ENEMY, ENEMY
					SgoTeam.place(world, nextID, name or "armpw", 1, x, z, SgoTeam.ENEMY_TEAM)
					nextID = nextID + 1
				end
				return BLOB
			end

			it("a lone unit, a big group twice as far: the lone unit, all of ours", function()
				local speed = list[1].UNIT.speed
				M.moveTo(list, 100, 500)
				group(8, 100 + 10 * speed, 500, 6, "armpw")
				group(7, 100 + 5 * speed, 500, 1, "armpw")
				assert.same({ 7, "mine" }, { look() })
				local text = "event=hunt key=%-4 blob=7 why=mine units=2 .* harm=90 reach=5.0 worth=18.00 leaks=2 before=%-4"
					.. " left=0 leftsecs=%-1.0$"
				assert.equal(1, #M.lines(text), M.lines("event=hunt")[1])
			end)

			it("a closer one that goes away, a farther one that comes and is met first: the closer one", function()
				M.moveTo(list, 500, 500)
				local GOES = group(7, 200, 500, 2, "armpw") -- 300, at 87 - 50 a second
				GOES.VELOCITY.x = -50
				local COMES = group(8, 900, 500, 2, "armpw") -- 400, at 87 + 50
				COMES.VELOCITY.x = -50
				assert.equal(7, (look()))
				assert.equal(1, #M.lines("event=hunt .* leaks=2 before=%-3 left=0 "))
			end)

			-- order 149 bis: the black box alone
			it("the line leakvote: who is met first, and who is kept till it is over", function()
				M.moveTo(list, 500, 500)
				group(7, 200, 500, 2, "armpw").VELOCITY.x = -50
				group(8, 900, 500, 2, "armpw").VELOCITY.x = -50
				look()
				assert.equal(
					1,
					#M.lines("leakvote now=%-3 nowsecs=8.%d secs=%-4 secssecs=2.%d stay=%-3 .* leaks=2 guards=2$")
				)
				M.moveTo(list, 800, 500) -- the closest is 8 now
				assert.equal(8, (look(200)))
				assert.equal(1, #M.lines("leakvote now=%-4 .* stay=%-3 "))
				assert.equal(8, (look(300))) -- none of the three changes: no line
				assert.equal(2, #M.lines("leakvote"))
			end)

			it("the line leakrich: who has the most metal for the seconds to meet it", function()
				M.moveTo(list, 500, 500)
				group(7, 300, 500, 1, "armpw") -- 200 from the group
				group(8, 800, 500, 6, "armpw") -- 300
				assert.equal(7, (look()))
				local metal = world.DEFS[world.ids.armpw].metalCost
				local LINES = M.lines("leakrich ")
				assert.equal(1, #LINES)
				local text =
					"leakrich now=%%-3 nowsecs=2.%%d nowmetal=%d nowdone=%%d+ rich=%%-4 richsecs=3.%%d richmetal=%d richdone=%%d+ force=%%d+ leaks=2$"
				assert.truthy(LINES[1]:find(text:format(metal, 6 * metal)), LINES[1])
				look(200)
				assert.equal(1, #M.lines("leakrich ")) -- the same two: no line
			end)

			it("one that is never met, and the closest: that one", function()
				M.moveTo(list, 300, 100)
				local FAR = group(8, 500, 100, 3, "armpw") -- 200, that goes away faster than us
				FAR.VELOCITY.x = 200
				group(7, 300, 350, 1, "armpw") -- 250
				assert.equal(8, (look()))
			end)

			it("the line tells the one left for another, and the seconds to that one now", function()
				group(7, 300, 700, 1, "armpw")
				look()
				assert.equal(1, #M.lines("event=hunt .* leaks=1 before=%-3 left=0 leftsecs=%-1.0$"))
				group(8, 300, 600, 1, "armpw")
				assert.equal(8, (look(130)))
				assert.equal(
					1,
					#M.lines("event=hunt key=%-4 .* reach=1.1 .* leaks=2 before=%-4 left=%-3 leftsecs=2.3$")
				)
			end)

			it("in sight before lost, whatever it may do", function()
				group(8, 300, 700, 6, "armpw")
				assert.equal(8, (look()))
				table.remove(world.blobs.G, 1) -- lost
				group(7, 800, 700, 1, "armpw")
				assert.equal(7, (look()))
			end)
		end)

		-- order 150 (pandaro)
		describe("of ours, with BIGGEST, the one with the most metal when it started", function()
			before_each(function()
				raidertm.BIGGEST = true
			end)

			it("far and stronger than the group, before one that is close", function()
				blob(7, 300, 600, 54)
				blob(8, 900, 900, 5000, 30)
				assert.same({ 8, "mine" }, { look() })
				assert.equal(1, #M.lines("event=hunt key=%-4 .* leaks=2 before=%-3 ")) -- before is still the closest
			end)

			it("as it was when it started: what it is worth later does not count", function()
				local BIG = blob(7, 300, 900, 500)
				local SMALL = blob(8, 900, 900, 400)
				assert.equal(7, (look()))
				BIG.metal, SMALL.metal = 54, 900
				assert.equal(7, (look(200)))
			end)

			it("the oldest of two alike; a bigger one later is taken at once; not one of an ally", function()
				blob(7, 900, 900, 100)
				blob(8, 300, 600, 100)
				assert.equal(7, (look()))
				blob(9, 1500, 900, 900)
				assert.equal(7, (look(200)))
				blob(10, 100, 900, 101)
				assert.equal(10, (look(300)))
			end)

			it("in sight before lost", function()
				blob(7, 300, 600, 500)
				look()
				table.remove(world.blobs.G, 1)
				blob(8, 900, 900, 54)
				assert.equal(8, (look(200)))
			end)
		end)

		describe("that the group cannot get to (order 128)", function()
			before_each(function()
				world.ai.mapgm.Reachable = function(_, mtype, _, _, x)
					return mtype == "amp" or x < 500 -- from x 500 on, water
				end
			end)

			it("skipped, ours or of an ally; the farther one on land is taken", function()
				blob(7, 600, 600)
				assert.is_nil((look()))
				blob(8, 1500, 400) -- of the ally, by its base
				assert.is_nil((look()))
				blob(9, 100, 1000)
				assert.same({ 9, "mine" }, { look() })
			end)

			it("one unit that gets there is enough", function()
				blob(7, 600, 600)
				list[2].UNIT = setmetatable({ mtype = "amp" }, { __index = list[2].UNIT })
				assert.same({ 7, "mine" }, { look() })
			end)

			it("the middle on a slope, one of its units where they get: taken", function()
				blob(7, 600, 600)
				world.enemies[1] =
					{ id = 11, INDEX = world.grid:RawPosToIndex(600, 600), layer = "G", set = "los", x = 450, z = 600 }
				world.enemyUnits[11] = world.enemies[1]
				SgoTeam.place(world, 11, "armpw", 1, 450, 600, SgoTeam.ENEMY_TEAM)
				assert.same({ 7, "mine" }, { look() })
			end)

			it("with nobody in the group the choice does not ask it", function()
				raidertm.GUARDS = {}
				blob(7, 600, 600)
				assert.equal(7, (look()))
			end)
		end)

		it("no unit in the group: its post is there all the same, for who comes; it helps nobody", function()
			raidertm.GUARDS = {}
			blob(7, 1500, 400) -- of the ally, by its base
			assert.is_nil((look()))
			blob(8, 300, 900)
			assert.equal(8, (look()))
		end)

		describe("of an ally, closer to the line than to its base", function()
			before_each(function() -- at 1200, 900: from 300, 500 to it 985
				blob(7, 1200, 900)
			end)

			it("goes only if its group is closer than the one of the ally, from where they are", function()
				signalsam:GuardAt(ALLIED, 1500, 600) -- 424 from it
				assert.is_nil((look()))
				signalsam:GuardAt(ALLIED, 2040, 100) -- 1160
				assert.same({ 7, "closer" }, { look() })
			end)

			it("goes if the ally has no group", function()
				assert.same({ 7, "closer" }, { look() })
			end)

			it("closer than the group of each of two allies", function()
				world.ai.alliesam.TEAMS = { OURS, ALLIED, ALLIED + 1 }
				tactictm.InPartOf = function(_, team, x)
					return team ~= OURS or x <= 1000
				end
				signalsam:GuardAt(ALLIED, 1500, 600)
				assert.is_nil((look()))
			end)

			it("once gone it is not weighed again, till the leak is over", function()
				signalsam:GuardAt(ALLIED, 2040, 100)
				look()
				signalsam:GuardAt(ALLIED, 1200, 850)
				assert.same({ 7, "closer" }, { look(110) })
				world.blobs.G[2] = M.newBlob(8, 1500, 400, 20) -- another one, by the base of the ally
				assert.same({ 7, "closer" }, { look(120) })
				world.blobs.G[1].POS.z = 1500 -- over
				assert.same({ 8, "inbase" }, { look(130) })
				assert.equal(0, #M.lines("event=left"))
			end)

			it("left at once for one of ours, and not taken again if it is not closer", function()
				signalsam:GuardAt(ALLIED, 2040, 100)
				look()
				blob(8, 100, 900)
				assert.same({ 8, "mine" }, { look(110) })
				assert.equal(1, #M.lines("leak event=left key=%-3 blob=7 why=mine units=2$"))
				signalsam:GuardAt(ALLIED, 1200, 850)
				world.blobs.G[2].POS.z = 1500 -- over
				assert.is_nil((look(120)))
			end)

			it("with one of ours it does not go", function()
				blob(8, 100, 900)
				assert.equal(8, (look()))
			end)
		end)

		it("of an ally, closer to its base than to the line: goes, whoever is closer", function()
			signalsam:GuardAt(ALLIED, 1500, 400)
			blob(7, 1500, 400)
			assert.same({ 7, "inbase" }, { look() })
			assert.equal(1, #M.lines("leak event=hunt key=%-3 blob=7 why=inbase units=2 metal=108 secs="))
		end)

		it("of an ally that comes into our section is ours from then on, and the other way it is weighed", function()
			local BLOB = blob(7, 1200, 900)
			assert.same({ 7, "closer" }, { look() })
			BLOB.POS.x = 900
			assert.same({ 7, "mine" }, { look(110) })
			assert.equal(1, #M.lines("event=hunt .* why=mine "))
			signalsam:GuardAt(ALLIED, 1200, 850)
			BLOB.POS.x = 1200
			assert.is_nil((look(120)))
		end)
	end)

	it("tells the allies where its group is; nothing with none", function()
		M.moveTo(list, 500, 700, 2, 2)
		look()
		assert.same({ 400, 600 }, { signalsam.GUARD_X[OURS], signalsam.GUARD_Z[OURS] })
		list[2]:OwnerDead()
		look()
		assert.same({ 300, 500 }, { signalsam.GUARD_X[OURS], signalsam.GUARD_Z[OURS] })
		list[1]:OwnerDead()
		look()
		assert.is_nil(signalsam.GUARD_X[OURS])
	end)

	it("writes a line guard a minute", function()
		raidertm.LEAK_QUOTA = false
		world.frame, income = 1800, 14.5
		look(1800)
		look(2000)
		local text = "guard event=minute income=14.5 want=218 metal=108 units=2 making=0"
			.. " makingunits=0 x=214 z=470 cell=%d+ defence=0 leak=0$"
		assert.equal(1, #M.lines(text), M.lines("event=hunt")[1])
		look(3600)
		assert.equal(2, #M.lines("guard event=minute"))
	end)
end)
