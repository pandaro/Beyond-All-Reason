---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- scout_leak.lua (order 71): the scouts of the ground that see an enemy group past the line. A map of 4 x 3 cells; the
-- enemy toward +z, our side of the line z under 512 (rows 1 and 2): a blob in row 3 has not passed it
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO scout_leak", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm, scouttm ---@type table, table, table, table
	--- four armpw of the squad that forms, at x 400, 500, 600, 700 and z 500: the first two of the group of raiders, the
	--- others at the front post
	local list ---@type table[]
	local part ---@type number? how far the blob is from our start (ControlAM:Advance): 0, 0.5 the middle of the map

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function centre(X, Z)
		local POS = world.grid.CELLS[cell(X, Z)].POS
		return POS.x, POS.z
	end

	local function posts() -- the post of every unit of the list
		local OUT = {}
		for n, behaviour in ipairs(list) do
			OUT[n] = behaviour.post or false
		end
		return OUT
	end

	local function blob(id, X, Z, metal, radar) -- an enemy group at the centre of the cell
		local x, z = centre(X, Z)
		local BLOB = M.newBlob(id, x, z, metal)
		if radar then
			BLOB.KNOWN.count, BLOB.GUESS.count = 0, 1
		end
		world.blobs.G[#world.blobs.G + 1] = BLOB
		return BLOB
	end

	local function join(n) -- the unit is of the group
		list[n].guard = true
		table.insert(militarytm.GUARDS, list[n])
	end

	local function look(frame) -- the leaks, the posts, and every unit at its post
		militarytm:lookPosts(frame or 100)
		M.nextTurn()
		militarytm:postSquad(M.squadOf(list[4]))
		scouttm:lookLeaks(frame or 100)
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm, tactictm = M.world, M.militarytm, M.world.ai.tactictm
		scouttm = M.scouttm
		list = M.army(4)
		M.atBase(list)
		M.turn()
		local XS, ZS = { 500, 700 }, { 500, 500 }
		tactictm.Line = function()
			return XS, ZS, 2
		end
		tactictm.ClosestFront = function()
			return 700, 500, 0
		end
		world.ai.alliesam.Base = function()
			return 300, 300
		end
		tactictm.BehindLine = function(_, _, z)
			return z < 512
		end
		tactictm.InLane = function()
			return true
		end
		tactictm.InPart = tactictm.InLane
		world.ai.enemyam.ClosestBase = function(_, x, z)
			return 896, 2000, (x - 896) ^ 2 + (z - 2000) ^ 2
		end
		part = 0.5
		world.ai.controlam.Advance = function()
			return part
		end
		world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
		militarytm.Estimate = function(_, SQUAD, _, _, BLOB) -- the metal of the interceptors over the one of the blob
			return SQUAD.force / BLOB.metal
		end
		world.ai.damageam = {
			Destroyed = function()
				return 0, 0
			end,
		}
		world.env.DebugGM.BLACKBOX = true
		join(1)
		join(2)
		militarytm:lookPosts(0) -- the posts, then every unit at its own
		M.nextTurn()
		militarytm:postSquad(M.squadOf(list[1]))
		for n in ipairs(list) do -- out of the lab: never at their place yet
			M.moveTo(list, 300 + 100 * n, 500, n, n)
		end
	end)

	-- order 71 (pandaro): the scouts of the ground go to the leaks; 24 December: to see them, in no account
	describe("the scouts", function()
		local scout ---@type table

		local function moves() -- the MOVEs of the scout: how many, and x, z of the last one
			local count, x, z = 0, nil, nil
			for _, order in ipairs(M.ordersOf(SgoTeam.CMD.MOVE)) do
				if order.unit == scout.id then
					count, x, z = count + 1, order.params[1][1], order.params[1][3]
				end
			end
			return count, x, z
		end

		before_each(function()
			scout = M.unit("armflea", 400, 380)
			scout.armed = true
			world.DEFS[world.ids.armflea].metalCost = 60
		end)

		it("it goes to a group that shoots, its trip left, and is not of the group; then it scouts again", function()
			blob(7, 2, 2, 25)
			scout.TRIP.on, scout.TRIP.cell = true, 1
			look()
			assert.same({ tactictm.LEAKS[1], nil, false }, { scout.leak, scout.post, scout.TRIP.on })
			assert.same({ -3, -3, 0, 0 }, posts())
			assert.equal(1, #M.lines("leak event=go key=%-3 .* unit=" .. scout.id .. " def=armflea from=scout "))
			assert.same({ 2, 108 }, { tactictm.LEAKS[1].units, (militarytm:GuardForce()) })
			world.blobs.G = {}
			look(150)
			assert.equal(tactictm.LEAKS[1], scout.leak)
			world.covered = { [cell(2, 2)] = true }
			look(160)
			assert.is_false(scout.leak)
		end)

		it("alone on it, the group lost: the leak ends", function()
			militarytm.GUARDS = {}
			blob(7, 2, 2, 25, true) -- a dot
			look()
			assert.equal(tactictm.LEAKS[1], scout.leak)
			world.blobs.G = {}
			look(110)
			assert.same({ 0, false }, { #tactictm.LEAKS, scout.leak })
			assert.equal(1, #M.lines("leak event=end .* how=unseen .* units=0 .* left=0 "))
		end)

		it("one a leak, the first to arrive; only for a leak in our section, one that it reaches", function()
			local far = M.unit("armflea", 400, 100)
			blob(7, 2, 2, 25)
			look()
			look(110)
			assert.same({ tactictm:leakOf(7), false }, { scout.leak, far.leak })
			scout:OwnerDead() -- dead: another one goes
			look(120)
			assert.equal(tactictm:leakOf(7), far.leak)
			local last = M.unit("armflea", 128, 128)
			tactictm.InPart = function(_, x)
				return x > 512
			end
			blob(9, 1, 1, 25) -- of an ally
			look(130)
			assert.is_false(last.leak)
			local reachable = world.ai.mapgm.Reachable
			world.ai.mapgm.Reachable = function()
				return false
			end
			blob(10, 3, 1, 25)
			look(140)
			assert.is_false(last.leak)
			world.ai.mapgm.Reachable = reachable
			look(150)
			assert.equal(tactictm:leakOf(10), last.leak)
		end)

		it("not a plane, a radar plane, one on the trip of a push, nor unarmed", function()
			for _, how in ipairs({ "radarPlane", "pushTrip" }) do
				scout[how] = true
				assert.is_false(scouttm:leakScoutFree(scout) == true, how)
				scout[how] = false
			end
			scout.armed = false
			assert.is_false(scouttm:leakScoutFree(scout) == true)
			scout.armed = true
			assert.is_true(scouttm:leakScoutFree(scout))
			scout.UNIT = { mtype = "air" }
			assert.is_false(scouttm:leakScoutFree(scout))
		end)

		it("it stands where it sees the group from, 450 from it, by MOVE; again once the group moved", function()
			world.units[scout.id].x, world.units[scout.id].z = 1000, 384
			local BLOB = blob(7, 2, 2, 100) -- 384, 384
			look()
			scouttm:turnScouts(100)
			assert.same({ 1, 384 + 450, 384 }, { moves() }) -- its sight, 600, less LINE_MOVE, 150
			BLOB.POS.x = 484
			look(110)
			scouttm:turnScouts(110)
			assert.equal(1, (moves()))
			world.units[scout.id].x = 834
			BLOB.POS.x = 550 -- it comes: the scout goes back in front of it
			look(120)
			scouttm:turnScouts(120)
			assert.same({ 2, 1000, 384 }, { moves() })
			world.blobs.G = {} -- lost: where it was last
			look(130)
			scouttm:turnScouts(130)
			assert.same({ 2, 1000, 384 }, { moves() })
		end)

		-- order 134, 3 (pandaro): in front of the group, in sight, out of its fire
		describe("in front of the group", function()
			local SIGHT, RANGE, SPEED = 600, 180, 132 -- of armflea, of armpw, of armflea in elmos a second
			local BLOB, LEAK ---@type table, table

			-- so many frames of the hunt and of the turn of the scouts: the group and the scout go on; the closest that the
			-- scout was to the enemy
			local function go(frames)
				local flea, enemy, closest = world.units[scout.id], world.units[900], math.huge
				for _ = 1, frames / 15 do
					world.frame = world.frame + 15
					for _, axis in ipairs({ "x", "z" }) do
						BLOB.POS[axis] = BLOB.POS[axis] + BLOB.VELOCITY[axis] / 2
						enemy[axis] = BLOB.POS[axis]
					end
					LEAK.blobX, LEAK.blobZ = BLOB.POS.x, BLOB.POS.z
					local _, x, z = moves()
					if x then
						local dx, dz = x - flea.x, z - flea.z
						local part = math.min(1, SPEED / 2 / math.max(1, math.sqrt(dx * dx + dz * dz)))
						flea.x, flea.z = flea.x + dx * part, flea.z + dz * part
					end
					scouttm:scoutAlarms(world.frame)
					if world.frame % 60 == 0 then
						scouttm:turnScouts(world.frame)
					end
					closest = math.min(closest, math.sqrt((flea.x - enemy.x) ^ 2 + (flea.z - enemy.z) ^ 2))
				end
				return closest
			end

			-- of the scout from the group: how far, and how much of it is where the group goes (1: all)
			local function place()
				local flea, VELOCITY = world.units[scout.id], BLOB.VELOCITY
				local dx, dz = flea.x - BLOB.POS.x, flea.z - BLOB.POS.z
				local far = math.sqrt(dx * dx + dz * dz)
				return far, (dx * VELOCITY.x + dz * VELOCITY.z) / far / math.sqrt(VELOCITY.x ^ 2 + VELOCITY.z ^ 2)
			end

			before_each(function()
				world.frame, world.sideX, world.sideZ = 0, 32, 32
				world.grid:Init()
				world.env.Game.mapSizeX, world.env.Game.mapSizeZ = 8192, 8192
				BLOB = M.newBlob(7, 3000, 3000, 54)
				world.blobs.G = { BLOB }
				SgoTeam.place(world, 900, "armpw", 1, 3000, 3000, SgoTeam.ENEMY_TEAM)
				local UNIT = setmetatable({ RANGE = { G = RANGE } }, { __index = world.DEFS[world.ids.armpw] })
				world.enemies[1] = { id = 900, set = "los", UNIT = UNIT }
				world.enemyUnits[900] = world.enemies[1]
				LEAK = { key = -3, blobId = 7, blobX = 3000, blobZ = 3000, IDS = { 900 }, idCount = 1, inside = false }
				scout.leak, scout.TRIP.on = LEAK, false
				world.units[scout.id].x, world.units[scout.id].z = 3000, 3500 -- at its side
			end)

			it(
				"that goes on: in front, in sight, out of its range; its road changed or back, in front again",
				function()
					for _, WAY in ipairs({ { 60, 0 }, { 0, 60 }, { 0, -60 } }) do
						BLOB.VELOCITY.x, BLOB.VELOCITY.z = WAY[1], WAY[2]
						assert.is_true(go(900) > RANGE)
						for _ = 1, 10 do
							assert.is_true(go(60) > RANGE)
							local far, front = place()
							assert.is_true(far <= SIGHT and front > 0.9, far .. " " .. front)
						end
					end
				end
			)

			it("where it would see it from is in its fire: farther, out of it", function()
				world.enemies[1].UNIT = setmetatable({ RANGE = { G = 700 } }, { __index = world.DEFS[world.ids.armpw] })
				world.units[scout.id].x, world.units[scout.id].z = 4000, 3000
				BLOB.VELOCITY.x = 60
				scouttm:turnScouts(60)
				assert.same({ 1, 3000 + 900, 3000 }, { moves() })
			end)

			it("one that chases it: it flees, on a leak, and goes back in front", function()
				BLOB.VELOCITY.z = 110
				assert.is_true(go(900) > RANGE)
				assert.is_true(#M.lines(" flight event=start scout=%d+ def=armflea enemy=900 .* leak=1$") > 0)
				assert.is_true(#M.lines(" flight event=end scout=%d+ enemy=900 how=away .* leak=1$") > 0)
				assert.same({ {}, nil, LEAK }, { scouttm.DANGERS, scout.targetCell, scout.leak })
				assert.is_true(select(2, place()) > 0.9)
			end)

			it("some of its units only: where the closest of them goes, not the blob", function()
				LEAK.inside = true
				BLOB.VELOCITY.x = 60
				world.units[900].vz = -2
				world.units[scout.id].x, world.units[scout.id].z = 3000, 2500
				scouttm:turnScouts(60)
				assert.same({ 1, 3000, 3000 - 450 - 60 * 57 / 30 }, { moves() }) -- and its road of a turn
			end)
		end)

		it("it stops out of the range of a tower; the dot of a building fires as far as a light one", function()
			world.units[scout.id].x, world.units[scout.id].z = 1000, 128
			blob(7, 1, 1, 100) -- 128, 128: it would stand at 578
			world.threat[cell(3, 1)] = 85 -- from 512 to 768: a tower known
			look()
			scouttm:turnScouts(100)
			local count, x, z = moves()
			assert.same({ 1, 128 }, { count, z })
			assert.is_true(x >= 768 and x < 768 + 128, x)

			world.threat[cell(3, 1)] = nil
			world.ai.enemyam.UNKNOWN_STATIC[1] = { x = 500, z = 128 } -- 500 + 430
			scout.lineX = nil
			scouttm:turnScouts(110)
			count, x = moves()
			assert.equal(2, count)
			assert.is_true(x > 930 and x <= 1000, x)
		end)

		it("under a tower already: it goes out, on its way or else toward the base", function()
			world.threat[cell(4, 1)] = 85 -- it starts there: from 768 to 1024
			assert.same({ 578, 128 }, { scouttm:outOfTowers(scout.UNIT, 1000, 128, 578, 128) })
			world.threat[cell(3, 1)] = 85
			local x, z = scouttm:outOfTowers(scout.UNIT, 1000, 128, 578, 128)
			assert.same({ militarytm:clearOfTowers(1000, 128) }, { x, z })
			assert.equal(0, world.ai.enemyam:TowersAt(x, z))
		end)

		it("the army back: the scout goes all the same", function()
			blob(7, 2, 2, 25)
			SgoTeam.armyIs(tactictm, "back")
			look()
			assert.same({ tactictm.LEAKS[1], { -3, -3, 0, 0 } }, { scout.leak, posts() })
		end)

		it("a scout on a leak does not scout: no pick, no danger", function()
			blob(7, 2, 2, 25)
			look()
			scout.targetCell = nil
			scouttm:turnScouts(200)
			assert.is_nil(scout.targetCell)
			scout.alarm = "hit" -- come before the leak
			scouttm:Alarms()
			assert.is_nil(scout.targetCell)
			scouttm:scoutDanger(scout, "hit")
			scouttm:Alarms()
			assert.is_nil(scout.targetCell)
		end)
	end)
end)
