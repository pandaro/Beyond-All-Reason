---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- tactic_guard.lua (order 112, pandaro): how much metal of raiders the group of the team wants, which leak it goes to, where it
-- waits. The line at z 1024, the enemy toward +z; our section x from 0 to 1000, the one of the ally from 800 on: from 800
-- to 1000 both. Our base at 300, 300, the one of the ally at 1500, 300
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local OURS, ALLIED = SgoTeam.TEAM, SgoTeam.TEAM + 4

describe("SGO tactic_guard", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm, signalsam ---@type table, table, table, table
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
		tactictm:leakLook(frame or 100)
		local LEAK = tactictm.guardTarget
		return LEAK and LEAK.blobId, tactictm.guardWhy
	end

	local function join(behaviour)
		behaviour.guard = true
		table.insert(militarytm.GUARDS, behaviour)
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm, tactictm = M.world, M.militarytm, M.world.ai.tactictm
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
		join(list[1])
		join(list[2])
	end)

	describe("the quota", function()
		local function lacks(perSecond) -- with this income: the metal it lacks, if one that comes out joins
			income = perSecond
			return { tactictm:GuardLacks(), tactictm:GuardOpen() }
		end

		it("15 seconds of the metal income, up and down with it, at any minute; none without income", function()
			militarytm.GUARDS = {}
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
			assert.same({ 108, 2 }, { militarytm:GuardForce() })
			assert.same({ true, true }, { list[1].guard, list[2].guard })
		end)

		it("one being made fills it, and joins once out", function()
			MADE = { 54, 1 }
			assert.same({ -12, true }, lacks(10))
			assert.same({ 63, true }, lacks(15))
		end)

		it("the dead do not count", function()
			assert.same({ 42, true }, lacks(10))
			militarytm:Remove(list[1])
			assert.same({ 96, true }, lacks(10))
		end)

		it("one of level 2 alone fills it", function()
			militarytm.GUARDS = { { UNIT = { metalCost = 180, techLevel = 2 } } }
			assert.same({ -30, false }, lacks(10))
			assert.same({ 45, true }, lacks(15))
		end)

		it("the same whatever is seen, or passes the line in our section", function()
			income = 10
			M.seen(901, "armrock", 1900, 1900)
			blob(7, 500, 900, 5000, 30)
			assert.equal(7, (look(9000)))
			assert.equal(42, tactictm:GuardLacks())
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
			assert.same({ tactictm.waitX, tactictm.waitZ }, { tactictm.guardX, tactictm.guardZ })
			return { tactictm.waitX, tactictm.waitZ }
		end

		it("halfway from the middle of the base to the only uncovered cell", function()
			DEFENCE = { 85, 85, 0, 85 }
			assert.same({ (300 + 640) / 2, 470 }, wait())
			assert.equal(world.grid:RawPosToIndex(640, 640), tactictm.waitCell)
		end)

		it("of two the farthest from the middle of the section, here x 512", function()
			DEFENCE = { 85, 85, 0, 0 }
			assert.same({ (300 + 896) / 2, 470 }, wait())
			DEFENCE = { 0, 0, 0, 85 }
			assert.same({ (300 + 128) / 2, 470 }, wait())
		end)

		it("all covered: the cell with the least defence; again when a tower is there", function()
			DEFENCE = { 300, 85, 170, 300 }
			assert.same({ (300 + 384) / 2, 470 }, wait())
			DEFENCE[2] = 400
			assert.same({ (300 + 640) / 2, 470 }, wait())
			assert.equal(170, tactictm.waitDefence)
		end)

		it("without a base at the cell, without a line nowhere", function()
			world.ai.alliesam.Base = function() end
			DEFENCE = { 85, 85, 0, 85 }
			assert.same({ 640, 640 }, wait())
			tactictm.Line = function()
				return {}, {}, 0
			end
			look()
			assert.is_nil(tactictm.guardX)
		end)
	end)

	describe("which leak", function()
		it("one in our section: at once, always, though the group of the ally is closer", function()
			signalsam:GuardAt(ALLIED, 900, 900)
			assert.same({ nil, nil }, { look() })
			blob(7, 900, 900) -- of both
			assert.same({ 7, "mine" }, { look() })
			assert.same({ 900, 900 }, { tactictm.guardX, tactictm.guardZ })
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
				militarytm.GUARDS = {}
				blob(7, 600, 600)
				assert.equal(7, (look()))
			end)
		end)

		it("no unit in the group: its post is there all the same, for who comes; it helps nobody", function()
			militarytm.GUARDS = {}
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
		militarytm:Remove(list[2])
		look()
		assert.same({ 300, 500 }, { signalsam.GUARD_X[OURS], signalsam.GUARD_Z[OURS] })
		militarytm:Remove(list[1])
		look()
		assert.is_nil(signalsam.GUARD_X[OURS])
	end)

	it("writes a line guard a minute", function()
		world.frame, income = 1800, 14.5
		look(1800)
		look(2000)
		local text = "guard event=minute income=14.5 want=218 metal=108 units=2 making=0"
			.. " makingunits=0 x=214 z=470 cell=%d+ defence=0 leak=0$"
		assert.equal(1, #M.lines(text))
		look(3600)
		assert.equal(2, #M.lines("guard event=minute"))
	end)
end)
