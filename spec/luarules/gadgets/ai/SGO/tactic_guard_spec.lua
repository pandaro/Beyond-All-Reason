---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- tactic_guard.lua (order 112, pandaro): how many raiders the group of the team wants, which leak it goes to, where it
-- waits. The line at z 1024, the enemy toward +z; our section x from 0 to 1000, the one of the ally from 800 on: from 800
-- to 1000 both. Our base at 300, 300, the one of the ally at 1500, 300
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local OURS, ALLIED = SgoTeam.TEAM, SgoTeam.TEAM + 4

describe("SGO tactic_guard", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm, signalsam ---@type table, table, table, table
	local list ---@type table[] two armpw of the group, 54 metal each, at 300, 500
	local MADE ---@type number[] what the labs make: metal, number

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

	local function quota()
		return { tactictm.QUOTA.metal, tactictm.QUOTA.count, tactictm.QUOTA.from }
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
		it("none before an enemy: no raider is wanted, none joins", function()
			assert.same({ 0, 0, "none" }, quota())
			assert.same(
				{ -108, -2, false },
				{ tactictm:GuardLacks(), select(2, tactictm:GuardLacks()), tactictm:GuardOpen() }
			)
		end)

		it("4 times the metal and 3 times the number of the first enemy unit seen, anywhere; only the first", function()
			M.seen(901, "armrock", 1900, 1900)
			local metal = world.DEFS[world.ids.armrock].metalCost
			assert.same({ 4 * metal, 3, "seen" }, quota())
			assert.equal(1, #M.lines("guard event=quota from=seen blob=0 foemetal=" .. metal .. " foes=1 "))
			M.seen(902, "armwar", 1900, 1900)
			assert.same({ 4 * metal, 3, "seen" }, quota())
		end)

		it("not of a building, a plane, a builder, a commander, nor one unarmed", function()
			local UNIT = { metalCost = 50, maxRange = 200, mtype = "bot", category = "attack" }
			for key, value in pairs({
				isImmobile = true,
				mtype = "air",
				isBuilder = true,
				category = "commander",
				maxRange = 0,
			}) do
				local was = UNIT[key]
				UNIT[key] = value
				tactictm:EnemySeen(UNIT, 100)
				assert.equal("none", tactictm.QUOTA.from, key)
				UNIT[key] = was
			end
			tactictm:EnemySeen(UNIT, 100)
			assert.same({ 200, 3, "seen" }, quota())
		end)

		it("of the last group that passed the line in our section, bigger or smaller; the metal that shoots", function()
			M.seen(901, "armrock", 1900, 1900)
			local BIG = blob(7, 500, 900, 1000, 8)
			BIG.KNOWN.unarmed = 100
			look()
			assert.same({ 3600, 24, "passed" }, quota())
			assert.equal(
				1,
				#M.lines("guard event=quota from=passed blob=7 foemetal=900 foes=8 want=3600 wantunits=24 ")
			)
			BIG.metal = 2000 -- the same group, that grows: not a new one
			look(110)
			assert.same({ 3600, 24, "passed" }, quota())
			blob(8, 1200, 900, 300, 2) -- in the section of the ally
			look(120)
			assert.same({ 3600, 24, "passed" }, quota())
			blob(9, 900, 900, 20) -- of both, a scout alone
			look(130)
			assert.same({ 80, 3, "passed" }, quota())
			M.seen(902, "armwar", 1900, 1900)
			assert.same({ 80, 3, "passed" }, quota())
		end)

		it("lacks what is not there nor made yet; the dead count, the wounded are there", function()
			tactictm:SetQuota("passed", 7, 54, 1, 100) -- 216 and 3
			local function lacks()
				local metal, count = tactictm:GuardLacks()
				return { metal, count, tactictm:GuardOpen() }
			end
			assert.same({ 108, 1, true }, lacks())
			MADE = { 108, 2 }
			assert.same({ 0, -1, true }, lacks()) -- made: no more are asked, but the ones that come out join
			MADE = { 0, 0 }
			for n = 3, 4 do
				list[n] = M.unit("armpw")
				join(list[n])
			end
			assert.same({ 0, -1, false }, lacks())
			militarytm:wound(list[1])
			assert.same({ 0, -1, false }, lacks())
			militarytm:Remove(list[1])
			militarytm:Remove(list[2])
			assert.same({ 108, 1, true }, lacks())
			tactictm:SetQuota("passed", 8, 10, 1, 110) -- it falls: enough metal, one more by the number
			assert.same({ -68, 1, true }, lacks())
			assert.equal(2, #militarytm.GUARDS) -- who is there stays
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

	it("tells the allies where its group is, the units that are being repaired not counted", function()
		M.moveTo(list, 500, 700, 2, 2)
		look()
		assert.same({ 400, 600 }, { signalsam.GUARD_X[OURS], signalsam.GUARD_Z[OURS] })
		militarytm:wound(list[2])
		look()
		assert.same({ 300, 500 }, { signalsam.GUARD_X[OURS], signalsam.GUARD_Z[OURS] })
		militarytm:wound(list[1])
		look()
		assert.is_nil(signalsam.GUARD_X[OURS])
	end)

	it("writes a line guard a minute", function()
		look(1800)
		look(2000)
		local text = "guard event=minute from=none blob=0 foemetal=0 foes=0 want=0 wantunits=0 metal=108 units=2 making=0"
			.. " makingunits=0 x=214 z=470 cell=%d+ defence=0 leak=0$"
		assert.equal(1, #M.lines(text))
		look(3600)
		assert.equal(2, #M.lines("guard event=minute"))
	end)
end)
