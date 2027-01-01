---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- raider_raid.lua (orders 150 and 151, pandaro): the raid of what the team has over its defence. The map 3072 x 1536; our base at 128,
-- 640 and theirs at 2944, 640; our line at x 1000, theirs at x 2000. The searches are of the real PathGM, every cell open
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local OURS, ALLIED, ENEMY = SgoTeam.TEAM, SgoTeam.TEAM + 4, SgoTeam.ENEMY_TEAM
local CMD = SgoTeam.CMD

describe("SGO raider_raid", function()
	local M, world, raidertm, tactictm, signalsam, enemyam ---@type table, table, table, table, table, table
	local list ---@type table[] the armpw of the group, 54 metal each, at 500, 640
	local FOES ---@type table<string, number> "x z" -> the metal of the enemy that may fire there
	local TOWERS ---@type number[][] x, z, range and metal of the ones known, over FOES
	local army ---@type number the metal of the army of the enemy known
	local PW ---@type table
	local out ---@type boolean our push is out
	local frame ---@type integer

	local function cell(x, z)
		return world.grid:RawPosToIndex(x, z)
	end

	local function building(id, name, x, z, foes)
		local UNIT, i = world.ai.armygm.UNITS[name], cell(x, z)
		local BUILDING = { id = id, UNIT = UNIT, INDEX = i, POS = { x = x, y = 0, z = z }, team = ENEMY }
		enemyam.ENEMY_STATIC:Mark(i)
		table.insert(enemyam.ENEMY_STATIC:Get(i).BUILDINGS, BUILDING)
		enemyam.STATICS[id], FOES[x .. " " .. z] = BUILDING, foes
		enemyam.staticVersion = enemyam.staticVersion + 1
	end

	local function destroyed(id)
		local BUILDING = enemyam.STATICS[id]
		local BUILDINGS = enemyam.ENEMY_STATIC:Get(BUILDING.INDEX).BUILDINGS
		for n, OTHER in ipairs(BUILDINGS) do
			if OTHER == BUILDING then
				table.remove(BUILDINGS, n)
			end
		end
		enemyam.STATICS[id] = nil
		enemyam.staticVersion = enemyam.staticVersion + 1
	end

	local function turn()
		frame = frame + 57
		world.frame = frame
		raidertm:raidTurn(frame, 1)
		return raidertm.RAID and raidertm.RAID.TARGET
	end

	local function target() -- the cell of the target of the raid, after a turn
		local T = turn()
		return T and T.i
	end

	local function group(n) -- of n armpw, on a line west of 500
		list = M.army(n)
		for k, behaviour in ipairs(list) do
			M.militarytm:leave(behaviour)
			M.guard(behaviour)
			M.moveTo({ behaviour }, 510 - 10 * k, 640)
		end
	end

	before_each(function()
		M = SgoTeam.military()
		world, raidertm, tactictm = M.world, M.raidertm, M.world.ai.tactictm
		signalsam, enemyam, PW = world.ai.signalsam, world.ai.enemyam, world.ai.armygm.UNITS.armpw
		world.sideX, world.sideZ = 12, 6
		world.env.Game.mapSizeX, world.env.Game.mapSizeZ = 3072, 1536
		world.grid:Init()
		world.env.DebugGM.BLACKBOX = true
		out, frame, FOES, TOWERS, army = true, 3000, {}, {}, 0
		tactictm.Out = function()
			return out
		end
		tactictm.Ahead = function(_, x)
			return x - 1000
		end
		world.ai.controlam.EnemyWay = function()
			return 1, 0, 2944, 640, true, 2816
		end
		world.ai.controlam.FoesAt = function(_, x, z, _, which)
			local theirs = FOES[x .. " " .. z] or 0
			for _, TOWER in ipairs(which ~= "moving" and TOWERS or {}) do
				if (x - TOWER[1]) ^ 2 + (z - TOWER[2]) ^ 2 <= TOWER[3] ^ 2 then
					theirs = theirs + TOWER[4]
				end
			end
			return theirs
		end
		enemyam.KnownMetal = function()
			return army
		end
		world.enemyAhead = function(x)
			return 2000 - x
		end
		enemyam.ENEMY_STATIC = world.grid:NewLayer(function(CELL)
			CELL.BUILDINGS = {}
		end)
		enemyam.STATICS, enemyam.staticVersion = {}, 0
		world.ai.alliesam.DEAD = {}
		local CLASS = { mtype = PW.mtype, CELL = {}, NEAR = world.grid.NEIGHBOURS }
		for i = 1, world.grid.gridArea do
			CLASS.CELL[i] = i
		end
		world.ai.mapgm.CLASSES = { [PW.mtype] = CLASS }
		world.ai.mapgm.PartAt = function(_, _, x, z)
			return cell(x, z) or 0
		end
		local pathgm = world.env.PathGM()
		pathgm.ai = world.ai
		pathgm:Init()
		world.ai.pathgm.Fan = function(_, ...)
			pathgm:Fan(...)
		end
		world.ai.pathgm.FanLength = function(_, ...)
			return pathgm:FanLength(...)
		end
		world.ai.armygm.UNITS.armmex.metalCost, world.ai.armygm.UNITS.armsolar.metalCost = 50, 150
		raidertm.RAIDS = true
		raidertm:RaiderIs(PW)
		raidertm.GUARDS = {}
		group(6)
		world.orders = {}
	end)

	describe("starts", function()
		it("with a push of ours out, metal over two raiders and the leaks open, and a target", function()
			building(900, "armmex", 2500, 640)
			out = false
			assert.is_nil(turn())
			out = true
			world.ai.forecasttm.NEED.open = 4 * 54 -- all of it stays
			assert.is_nil(turn())
			assert.equal("metal", raidertm.raidWhy)
			world.ai.forecasttm.NEED.open = 54
			assert.equal(cell(2500, 640), target())
			-- the three most ahead: 500, 490, 480
			assert.same({ 3 * 54, 3 }, { raidertm:RaidForce() })
			assert.same({ 3 * 54, 3 }, { raidertm:GuardForce() })
			assert.same({ 6 * 54, 6 }, { raidertm:RaidersAlive() })
			assert.is_true(list[1].raid and list[2].raid and list[3].raid and not list[4].raid)
			assert.equal(list[4], raidertm.GUARDS[1])
			assert.equal(
				1,
				#M.lines(" raid event=start raid=1 why=%- metal=162 units=3 home=162 keep=162 x=490 z=640 ")
			)
		end)

		it("not with the constant off, nor without a line", function()
			building(900, "armmex", 2500, 640)
			raidertm.RAIDS = false
			assert.is_nil(turn())
			raidertm.RAIDS = true
			raidertm:raidTurn(frame + 57, 0)
			assert.is_nil(raidertm.RAID)
		end)

		it(
			"votes again only when what it has or what is known of their buildings changes, or while an army is why",
			function()
				local votes, raidVote = 0, raidertm.raidVote
				raidertm.raidVote = function(...)
					votes = votes + 1
					return raidVote(...)
				end
				world.env.DebugGM.BLACKBOX = false
				turn()
				turn()
				assert.equal(1, votes)
				building(900, "armmex", 2500, 640, 5000)
				turn()
				turn()
				assert.equal(3, votes)
				FOES["2500 640"] = nil
				assert.equal(cell(2500, 640), target())
				assert.equal(4, votes)
			end
		)
	end)

	describe("the vote", function()
		it("a bare extractor before one with a tower by it, as far", function()
			building(900, "armmex", 2500, 400, 20)
			building(901, "armmex", 2500, 880)
			assert.equal(cell(2500, 880), target())
		end)

		it("a bare extractor far from the armies before one by an army, of the enemy or of an ally", function()
			building(900, "armmex", 2500, 400)
			building(901, "armmex", 2500, 880)
			world.blobs.G[1] = M.newBlob(7, 2500, 1000, 900)
			assert.equal(cell(2500, 400), target())
			raidertm.RAID, world.blobs.G = nil, {}
			signalsam:ArmyAt(ALLIED, 2500, 300)
			group(6)
			assert.equal(cell(2500, 880), target())
		end)

		it("never a cell in the stack of an ally, but of one that is dead", function()
			building(900, "armmex", 2500, 640)
			local STACK = { { i = cell(2500, 640) } }
			signalsam:StackIs(ALLIED, STACK)
			assert.is_nil(turn())
			assert.equal("stacks", raidertm.raidWhy)
			building(901, "armmex", 1400, 1400, 30) -- worse
			assert.equal(cell(1400, 1400), target())
			raidertm.RAID, world.ai.alliesam.DEAD[ALLIED] = nil, true
			group(6)
			assert.equal(cell(2500, 640), target())
		end)

		it("never with less than five times the enemy there, with the metal that it has", function()
			building(900, "armmex", 2500, 640, 4 * 54 / 5 + 1)
			assert.is_nil(turn())
			assert.equal("loses", raidertm.raidWhy)
			FOES["2500 640"] = 4 * 54 / 5 - 1
			enemyam.staticVersion = enemyam.staticVersion + 1
			assert.equal(cell(2500, 640), target())
		end)

		it("a road under the towers loses against a longer one that is clean", function()
			raidertm.raidLone = function()
				return 1
			end
			building(900, "armmex", 1400, 640)
			building(901, "armmex", 1400, 1400)
			assert.equal(cell(1400, 640), target())
			raidertm.RAID = nil
			group(6)
			for _, z in ipairs({ 128, 384, 640, 896 }) do -- a wall of fire across, open at the south
				world.threat[cell(1152, z)] = 300
			end
			FOES["1400 640"] = nil
			world.threat[cell(1152, 1152)] = nil
			for _, x in ipairs({ 1408, 1664 }) do
				world.threat[cell(x, 896)] = 300
			end
			assert.equal(cell(1400, 1400), target())
		end)

		it("close to us from home, close to their base once deep in", function()
			raidertm.raidLone = function()
				return 1
			end
			building(900, "armmex", 1200, 640)
			building(901, "armmex", 2900, 640)
			M.moveTo(list, 100, 640)
			assert.equal(cell(1200, 640), target())
			raidertm.RAID = nil
			group(6)
			M.moveTo(list, 2200, 640)
			assert.equal(cell(2900, 640), target())
		end)

		it("not of towers, walls nor of a cell with nothing else", function()
			building(900, "armllt", 2500, 640)
			assert.is_nil(turn())
			assert.equal("target", raidertm.raidWhy)
		end)
	end)

	describe("goes", function()
		before_each(function()
			building(900, "armmex", 2500, 640)
			world.costPaths["2500 640"] = { 700, 640, 1000, 640, 1300, 640, 1600, 640, 2000, 640 }
		end)

		local function last() -- the x of the last order of every unit of the raid, and the command
			local LAST = {}
			for _, order in ipairs(world.orders) do
				LAST[order.unit] = { order.commands[1], order.params[1][1], order.params[1][3] }
			end
			return LAST
		end

		it("by MOVE alone, all to the same point of the road, past our line, a cell and more ahead", function()
			turn()
			for n = 1, 4 do
				assert.same({ CMD.MOVE, 1000, 640 }, last()[list[n].id]) -- 700 is within a cell of the middle, 485
			end
			assert.is_nil(last()[list[5].id])
			M.moveTo(list, 1100, 640, 1, 4)
			turn()
			assert.same({ CMD.MOVE, 1600, 640 }, last()[list[1].id]) -- not brought back onto the line
			M.moveTo(list, 1600, 640, 1, 4)
			turn()
			assert.same({ CMD.MOVE, 2500, 640 }, last()[list[1].id])
			for _, order in ipairs(world.orders) do
				assert.equal(CMD.MOVE, order.commands[1])
			end
			assert.equal(0, #M.lines(" gate "))
		end)

		it("does not come back with the push over, or with a leak", function()
			turn()
			out = false
			world.ai.forecasttm.NEED.open = 900
			assert.equal(cell(2500, 640), target())
			assert.same({ 4 * 54, 4 }, { raidertm:RaidForce() })
		end)

		it("who comes out of a lab later stays in defence", function()
			turn()
			local NEW = M.unit("armpw", 300, 640)
			M.militarytm:leave(NEW)
			raidertm:Add(NEW)
			turn()
			assert.same({ 4 * 54, 4 }, { raidertm:RaidForce() })
			assert.same({ 3 * 54, 3 }, { raidertm:GuardForce() })
		end)

		it("no vote at a turn while the target stands; the next one when nothing bare is left there", function()
			turn()
			building(901, "armsolar", 2540, 700)
			building(902, "armmex", 2500, 1200)
			local votes, raidVote = 0, raidertm.raidVote
			raidertm.raidVote = function(...)
				votes = votes + 1
				return raidVote(...)
			end
			assert.equal(cell(2500, 640), target())
			destroyed(900)
			assert.equal(cell(2500, 640), target())
			assert.equal(901, raidertm.RAID.TARGET.id)
			assert.equal(0, votes)
			destroyed(901)
			assert.equal(cell(2500, 1200), target())
			assert.equal(1, votes)
			local text =
				" raid event=done raid=1 how=done cell=%d+ secs=5.7 dealt=0 hurt=0 metal=216 celldealt=0 cellhurt=0 share=1.00$"
			assert.equal(1, #M.lines(text))
			assert.equal(1, #M.lines(" raid event=target raid=1 why=done "))
		end)

		it("another one when it does not win there any more", function()
			building(902, "armmex", 2500, 1200)
			FOES["2500 1200"] = 10
			assert.equal(cell(2500, 640), target())
			FOES["2500 640"] = 900
			assert.equal(cell(2500, 1200), target())
			assert.equal(1, #M.lines(" raid event=done raid=1 how=loses "))
		end)

		it("its damage in metal, done and taken, by target and in all; over with its last unit", function()
			world.ai.damageam = {
				isHit = function()
					return true
				end,
				metalOf = function(_, UNIT, _, damage)
					return damage / 100 * UNIT.metalCost
				end,
			}
			enemyam.ENEMY_TEAMS = { [ENEMY] = true }
			SgoTeam.place(world, 900, "armmex", 1, 2500, 640, ENEMY)
			turn()
			local function hit(unitID, attackerID)
				raidertm:UnitDamaged(SgoTeam.engineUnit(world, unitID), SgoTeam.engineUnit(world, attackerID), {
					Damage = function()
						return 50
					end,
				})
			end
			hit(900, list[1].id)
			hit(list[2].id, 900)
			hit(list[5].id, 900) -- not of the raid
			for n = 1, 4 do
				list[n]:OwnerDead()
			end
			assert.is_nil(raidertm.RAID)
			assert.same({ 2 * 54, 2 }, { raidertm:RaidersAlive() })
			local text =
				" raid event=done raid=1 how=dead .* dealt=25 hurt=27 metal=0 celldealt=25 cellhurt=27 share=0.48$"
			assert.equal(1, #M.lines(text))
			assert.equal(
				1,
				#M.lines(" raid event=end raid=1 how=dead .* dealt=25 hurt=27 targets=1 expect=0 found=50 ")
			)
		end)
	end)

	describe("the enemy expected", function()
		before_each(function()
			building(900, "armmex", 2500, 640)
		end)

		local function kill() -- the raid, all of it
			for _, behaviour in ipairs({ unpack(raidertm.RAID.UNITS) }) do
				behaviour:OwnerDead()
			end
			assert.is_nil(raidertm.RAID)
		end

		it("two raiders go where nobody is expected, one alone does not", function()
			raidertm.GUARDS = {}
			group(4)
			assert.equal(cell(2500, 640), target())
			assert.same({ 2 * 54, 2 }, { raidertm:RaidForce() })
			raidertm.RAID, raidertm.GUARDS = nil, {}
			group(3)
			assert.is_nil(turn())
			assert.equal("units", raidertm.raidWhy)
		end)

		it("two raiders do not go against a tower known", function()
			raidertm.GUARDS = {}
			group(4)
			TOWERS[1] = { 2500, 700, 300, 90 }
			assert.is_nil(turn())
			assert.equal("loses", raidertm.raidWhy)
		end)

		it("the one that fires at the road counts too, where no other road is", function()
			world.costPaths["2500 640"] = { 1000, 640, 1500, 640, 2000, 640 }
			TOWERS[1] = { 1500, 700, 200, 90 }
			assert.is_nil(turn())
			assert.equal("road", raidertm.raidWhy)
			TOWERS[1][4] = 40
			assert.equal(cell(2500, 640), target())
			assert.equal(1, #M.lines(" known=1 expect=40 there=0 road=40 guess=0 memory=%-1.000 army=0 ratio=5.40$"))
		end)

		it("the next one is more after a raid dead on its road: what hit it, each once, of the army known", function()
			army = 1000
			SgoTeam.place(world, 910, "armpw", 1, 1500, 640, ENEMY)
			SgoTeam.place(world, 911, "armmex", 1, 1500, 640, ENEMY) -- does not hit
			world.ai.damageam = {
				isHit = function()
					return true
				end,
				metalOf = function()
					return 10
				end,
			}
			turn()
			local HIT = {
				Damage = function()
					return 50
				end,
			}
			for _ = 1, 3 do
				raidertm:UnitDamaged(SgoTeam.engineUnit(world, list[1].id), SgoTeam.engineUnit(world, 910), HIT)
			end
			kill()
			assert.equal(0.054, signalsam.raidMemory)
			assert.equal(1, #M.lines(" raid event=end .* expect=0 found=54 foundunits=1 army=1000 memory=0.054$"))
			-- 54 expected everywhere, 270 asked: over what is left, and no one asks for more raiders
			local lacks = raidertm:GuardLacks()
			raidertm.GUARDS = {}
			group(6)
			assert.is_nil(turn())
			assert.equal("memory", raidertm.raidWhy)
			assert.equal(lacks - 4 * 54, raidertm:GuardLacks()) -- the four dead are there again
			raidertm.GUARDS = {}
			group(7)
			assert.equal(cell(2500, 640), target())
			-- half with the last one, that met nobody
			kill()
			assert.equal(0.027, signalsam.raidMemory)
		end)

		it("a target with 50 done and 150 taken is worth a quarter of one never tried", function()
			turn()
			local before = raidertm.RAID.TARGET.vote
			raidertm.RAID, raidertm.GUARDS = nil, {}
			group(6)
			signalsam:RaidHits(cell(2500, 640), 50, 150)
			turn()
			assert.is_true(math.abs(before / 4 - raidertm.RAID.TARGET.vote) < 1e-6)
			raidertm.RAID, raidertm.GUARDS = nil, {}
			group(6)
			signalsam.RAID_DEALT[cell(2500, 640)] = 0
			building(901, "armmex", 1400, 1400)
			assert.equal(cell(1400, 1400), target())
		end)
	end)

	describe("flees", function()
		local function step() -- a turn, with the raid where it was told to go, of 150 at most
			for n = 1, 4 do
				local x, z = list[n]:Position()
				local toX, toZ = list[n].lineX, list[n].lineZ
				if toX then
					local part = math.min(1, 150 / math.max(1, math.sqrt((toX - x) ^ 2 + (toZ - z) ^ 2)))
					M.moveTo({ list[n] }, x + (toX - x) * part, z + (toZ - z) * part)
				end
			end
			return target()
		end

		before_each(function()
			building(900, "armmex", 2500, 640)
			world.costPaths["2500 640"] = { 700, 640, 1000, 640, 1300, 640, 1600, 640, 1900, 640, 2200, 640 }
		end)

		it("from a tower that comes in sight ahead: another road, never in its range", function()
			turn()
			step()
			TOWERS[1] = { 1300, 640, 300, 90 }
			world.costPaths["2500 640"] = { 700, 900, 900, 1100, 1300, 1100, 1700, 1100, 2000, 900 }
			for _ = 1, 20 do
				assert.equal(cell(2500, 640), step())
				for n = 1, 4 do
					local x, z = list[n]:Position()
					assert.is_true((x - 1300) ^ 2 + (z - 640) ^ 2 > 300 ^ 2)
				end
			end
			assert.equal(
				1,
				#M.lines(" raid event=flee raid=1 at=ahead .* foes=90 towers=90 mobile=0 ratio=2.40 metal=216 units=4$")
			)
			assert.equal(1, #M.lines(" raid event=target raid=1 why=flees "))
			assert.is_true((list[1]:Position()) > 2300)
		end)

		it("from an enemy that reaches where it is: to the closest place where it wins, then it votes again", function()
			turn()
			M.moveTo(list, 1300, 640, 1, 4)
			local FOE = { 1500, 640, 300, 90 }
			TOWERS[1] = FOE
			assert.equal(cell(2500, 640), target())
			local FLEE = raidertm.RAID.FLEE
			assert.is_true((FLEE.x - 1500) ^ 2 + (FLEE.z - 640) ^ 2 > 300 ^ 2)
			assert.same({ FLEE.x, FLEE.z }, { list[1].lineX, list[1].lineZ })
			assert.equal(1, #M.lines(" raid event=flee raid=1 at=here "))
			M.moveTo(list, FLEE.x, FLEE.z, 1, 4)
			building(901, "armmex", 2500, 1200)
			FOES["2500 640"] = 90
			assert.equal(cell(2500, 1200), target())
			assert.is_nil(raidertm.RAID.FLEE)
			assert.equal(1, #M.lines(" raid event=fled raid=1 how=out secs=1.9 metal=216 units=4$"))
			assert.equal(1, #M.lines(" raid event=done raid=1 how=flees "))
		end)

		it("in the turn of the hunt when an enemy that fires comes in sight by it, not one far", function()
			enemyam.ENEMY_TEAMS = { [ENEMY] = true }
			turn()
			local function seen(id, x)
				SgoTeam.place(world, id, "armpw", 1, x, 640, ENEMY)
				raidertm:UnitEnteredLos(id, ENEMY, world.ai.allyId, PW.defId)
			end
			seen(910, 2900)
			assert.is_false(raidertm.RAID.alarm)
			seen(911, 700)
			assert.is_true(raidertm.RAID.alarm)
			TOWERS[1] = { 700, 640, 300, 90 }
			raidertm:raidHunt(frame + 15)
			assert.truthy(raidertm.RAID.FLEE)
		end)
	end)

	describe("with no target", function()
		it("the cell behind their line not seen for longest and close to their base, out of the fire", function()
			building(900, "armmex", 2500, 640)
			turn()
			for i = 1, world.grid.gridArea do
				world.ages[i] = 100
			end
			world.ages[cell(2700, 1152)], world.ages[cell(2700, 128)] = 2000, 2000
			world.ages[cell(1400, 640)] = 3000 -- before their line
			world.threat[cell(2700, 128)] = 300
			destroyed(900)
			assert.equal(cell(2700, 1152), target())
			assert.is_true(raidertm.RAID.TARGET.explore)
			assert.equal(1, #M.lines(" raid event=explore raid=1 why=done .* age=0.%d+ deep=0.%d+$"))
			-- kept till it is in sight
			world.ages[cell(2944, 640)] = 2900
			assert.equal(cell(2700, 1152), target())
			world.sight = { [cell(2700, 1152)] = true }
			assert.equal(cell(2944, 640), target())
			-- and a target that it wins at once, not one that it loses
			building(901, "armmex", 2500, 1400, 5000)
			assert.equal(cell(2944, 640), target())
			building(902, "armmex", 2500, 900)
			assert.equal(cell(2500, 900), target())
		end)
	end)

	describe("the black box", function()
		it(
			"once a minute with the push out, why no raid starts, and what it has over what it expects at the best target",
			function()
				turn()
				assert.equal(1, #M.lines(" raid event=no why=target home=324 keep=108 metal=216 units=4 cell=0$"))
				building(900, "armmex", 2500, 640, 540)
				turn()
				assert.equal(1, #M.lines(" raid event=no "))
				frame = frame + 1800
				turn()
				local text = " raid event=no why=loses home=324 keep=108 metal=216 units=4 cell=" .. cell(2500, 640)
				text = text .. " expect=540 there=540 road=0 guess=0 memory=%-1.000 army=0 ratio=0.40 most=0.40$"
				assert.equal(1, #M.lines(text))
				out, frame = false, frame + 1800
				turn()
				assert.equal(2, #M.lines(" raid event=no "))
			end
		)

		it("of every leak the raid that was out and the raiders at home when it started, and what it did", function()
			building(900, "armmex", 2500, 640)
			turn()
			world.ai.damageam = {
				Destroyed = function()
					return 0, 0
				end,
			}
			tactictm.Line = function()
				return { 1000 }, { 640 }, 1
			end
			tactictm.InPart = function()
				return true
			end
			tactictm.nearBase = function()
				return false
			end
			world.blobs.G[1] = M.newBlob(7, 600, 640, 300)
			tactictm:leakLook(frame)
			world.ai.forecasttm:NeedTurn(frame)
			world.blobs.G[1].POS.x = 2000
			tactictm:leakLook(frame + 57)
			assert.equal(1, #M.lines(" raidleak key=%-3 ours=yes raid=216 home=108 metal=300 dmetal=0$"))
		end)
	end)

	it("the register: the army of a dead team is gone", function()
		signalsam:ArmyAt(ALLIED, 10, 20)
		signalsam:ArmyAt(OURS, 30, 40)
		signalsam:TeamGone(ALLIED)
		assert.same({ [OURS] = 30 }, signalsam.ARMY_X)
	end)
end)
