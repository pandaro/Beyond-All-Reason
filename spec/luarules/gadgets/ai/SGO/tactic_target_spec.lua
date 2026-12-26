---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- the target of the army (order 104, pandaro). A map of 4 x 3 cells; our base at 300, 300, the line at z 512: the row 3
-- (centres at z 640) is past it, the enemy at 900, 1500
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO tactic_target", function()
	local M ---@type table the military world of SgoTeam
	local world, tactictm, buildingstm, builderstm ---@type table, table, table, table
	local BREACH, CHOKES ---@type table, table the open breach and the open chokes (StaticAM:OpenBreach, OpenChokes)
	local SPOTS ---@type table<integer, number[]> spot key -> x, z
	local OPEN ---@type integer[] the spots not ours (BuildingsTM:OpenSpots)
	local nextID = 500

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function centre(X, Z)
		local POS = world.grid.CELLS[cell(X, Z)].POS
		return POS.x, POS.z
	end

	local function building(name, X, Z) -- an enemy building known at the centre of the cell
		nextID = nextID + 1
		local x, z = centre(X, Z)
		world.statics[nextID] = {
			id = nextID,
			UNIT = world.DEFS[world.ids[name]],
			INDEX = cell(X, Z),
			POS = { x = x, y = 0, z = z },
		}
		return nextID
	end

	local function enemy(name, X, Z) -- a mobile enemy known in the cell
		nextID = nextID + 1
		local x, z = centre(X, Z)
		local ENEMY = { id = nextID, UNIT = world.DEFS[world.ids[name]], INDEX = cell(X, Z), x = x, z = z }
		world.enemies[#world.enemies + 1] = ENEMY
		return ENEMY
	end

	local function race() -- the cells in the race, in order
		world.frame = world.frame + 1
		local CELLS = {}
		for n = 1, tactictm:raceCells() do
			CELLS[n] = tactictm.RACE[n].i
		end
		table.sort(CELLS)
		return CELLS
	end

	local function vote(x, z) -- the items of the cells X 1 to 4 of the row 3, for an army at x, z; nil one not in the race
		race()
		tactictm:voteCells(tactictm.RACE, tactictm.raceCount, x, z)
		local OUT = {}
		for X = 1, 4 do
			local T = tactictm:raceAt(cell(X, 3))
			OUT[X] = T and T.ITEMS
		end
		return OUT
	end

	local function item(name, x, z)
		local OUT, ITEMS = {}, vote(x or 384, z or 640)
		for X = 1, 4 do
			OUT[X] = ITEMS[X] and math.floor(ITEMS[X][name] * 1000 + 0.5) / 1000
		end
		return OUT
	end

	before_each(function()
		M = SgoTeam.military()
		world, tactictm = M.world, M.world.ai.tactictm
		world.ages = setmetatable({}, {
			__index = function()
				return 0
			end,
		}) -- seen now, trust 1 (order 71)
		buildingstm, builderstm = world.ai.buildingstm, world.ai.builderstm
		builderstm.FACTION = { builder = "armck" }
		builderstm.LIST = { { isCommander = true, ready = true } } -- who takes a spot
		world.ai.controlam.BoldNow = function()
			return 0.5
		end
		world.ai.controlam.Advance = function() -- holdRatio 0.5
			return 0.5
		end
		SPOTS = {}
		OPEN = {}
		tactictm.enemyX, tactictm.enemyZ = 900, 1500
		tactictm.ClosestFront = function(_, x, z)
			return x, 512, (z - 512) ^ 2
		end
		world.ai.alliesam.Base = function()
			return 300, 300
		end
		tactictm.BehindLine = function(_, _, z)
			return z < 512
		end
		tactictm.InLane = function()
			return false -- it does not count for the army
		end
		buildingstm.SpotAt = function(_, k)
			return SPOTS[k][1], SPOTS[k][2]
		end
		buildingstm.SPOTS, buildingstm.SPOT_STATE = {}, {}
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
		BREACH, CHOKES = { X = {}, Z = {}, count = 0 }, { X = {}, Z = {}, W = {}, count = 0 }
		world.ai.staticam.OpenBreach = function()
			return BREACH
		end
		world.ai.staticam.OpenChokes = function()
			return CHOKES
		end
		world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
		world.unseen = {}
	end)

	local function spot(k, x, z)
		SPOTS[k] = { x, z }
		buildingstm.SPOTS[k], buildingstm.SPOT_STATE[k] = { x = x, z = z, metal = 0 }, 0
		OPEN[#OPEN + 1] = k
	end

	describe("the race", function()
		it("all the cells past the line, empty and out of the lane too, reached and seen", function()
			assert.same({ cell(1, 3), cell(2, 3), cell(3, 3), cell(4, 3) }, race())
			world.unseen[cell(2, 3)] = true
			world.ai.mapgm.Reachable = function(_, _, _, _, x)
				return x < 800
			end
			assert.same({ cell(1, 3), cell(3, 3) }, race())
			building("armllt", 2, 3) -- known, so seen
			assert.same({ cell(1, 3), cell(2, 3), cell(3, 3) }, race())
		end)

		it("without the builder of the faction or a base: none", function()
			builderstm.FACTION = nil
			assert.same({}, race())
			assert.equal(0, (tactictm:pushVote({ x = 1, z = 1 })))
		end)
	end)

	describe("the items", function()
		it("near the army, the line and the base; half way to the goal", function()
			assert.same({ 0.5, 1, 0.5, 0 }, item("near"))
			tactictm.ClosestFront = function(_, x)
				return 128, 640, (x - 128) ^ 2
			end
			assert.same({ 1, 0.667, 0.333, 0 }, item("line"))
			local HOME = item("home")
			assert.is_true(HOME[4] == 0 and HOME[1] > HOME[3] and HOME[2] > HOME[1])
			tactictm.enemyX, tactictm.enemyZ = 128, 640 -- the army at the cell 4: r = 1, 2 / 3, 1 / 3, 0
			assert.same({ 0, 0.667, 0.667, 0 }, item("half", 896, 640))
		end)

		it("an open choke, an open breach: near the army over the farthest one, the only one 1", function()
			CHOKES.X[1], CHOKES.Z[1], CHOKES.W[1], CHOKES.count = 896, 640, 300, 1
			assert.same({ 0, 0, 0, 1 }, item("choke"))
			CHOKES.X[2], CHOKES.Z[2], CHOKES.W[2], CHOKES.count = 640, 640, 300, 2
			assert.same({ 0, 0, 0.5, 0 }, item("choke"))
			CHOKES.X[2] = 384
			assert.same({ 0, 1, 0, 0 }, item("choke"))
			BREACH.X[1], BREACH.Z[1] = centre(1, 2) -- behind the line
			BREACH.X[2], BREACH.Z[2] = centre(1, 3)
			BREACH.count = 2
			assert.same({ 1, 0, 0, 0 }, item("breach"))
			BREACH.X[3], BREACH.Z[3] = centre(4, 3)
			BREACH.count = 3
			assert.same({ 0.5, 0, 0, 0 }, item("breach"))
		end)

		it("covers the spots not ours in it and next to it, not from a cell closer to them than to the goal", function()
			spot(5, 640, 640) -- the cell 3; the goal at x 900: the cells 3 and 4 are not farther from it
			assert.same({ 0, 0, 1, 1 }, item("cover"))
			assert.same({ 0, 0, 1, 0 }, item("holds"))
			spot(6, 130, 300) -- behind the line, the cell 1, 2: from the cells 1 and 2 past it
			tactictm.enemyX, tactictm.enemyZ = 128, 1500 -- now 1 and 2 cover both, 3 the first
			assert.same({ 0.336, 0.336, 0, 0 }, item("cover", 128, 640)) -- 512 from the first spot, 340 from the other
		end)

		it("the traffic, our nano, the blob of the enemy, the towers known", function()
			world.traffic = nil
			world.ai.staticam.Traffic = function(_, i)
				return i == cell(2, 3) and 0.4 or 0
			end
			world.ai.statictm.nanoItem = function(_, x)
				return x == 128 and 1 or 0
			end
			assert.same({ 0, 0.4, 0, 0 }, item("traffic"))
			assert.same({ 1, 0, 0, 0 }, item("nano"))
			assert.same({ 1, 1, 1, 1 }, item("away"))
			world.blobs.G[1] = M.newBlob(40, 896, 640, 10)
			assert.same({ 1, 0.667, 0.333, 0 }, item("away"))
			assert.same({ 1, 1, 1, 1 }, item("safe"))
			world.threat[cell(4, 3)], world.threat[cell(3, 3)] = 200, 50
			assert.same({ 1, 1, 0.75, 0 }, item("safe"))
		end)

		it(
			"the metal of the enemies known: armed by the boldness, 1 at most; unarmed; remembered; no planes",
			function()
				local ids, DEFS = world.ids, world.DEFS
				building("armllt", 4, 3)
				enemy("armpw", 2, 3)
				building("armmex", 1, 3)
				enemy("armck", 3, 3)
				world.enemies[#world.enemies + 1] = { id = 900, INDEX = cell(3, 3), x = 640, z = 640 } -- a dot of the radar
				local LLT, PW = DEFS[ids.armllt].metalCost, DEFS[ids.armpw].metalCost
				local MEX, CK = DEFS[ids.armmex].metalCost, DEFS[ids.armck].metalCost
				local function round(value)
					return math.floor(value * 1000 + 0.5) / 1000
				end
				local most = math.max(LLT, PW)
				assert.same({ 0, round(PW / most * 0.5), 0, round(LLT / most * 0.5) }, item("armed"))
				assert.same({ round(MEX / math.max(MEX, CK)), 0, round(CK / math.max(MEX, CK)), 0 }, item("unarmed"))
				world.ai.controlam.BoldNow = function()
					return 1.7
				end
				world.ai.enemyam.MEMORY = {
					[901] = { INDEX = cell(1, 3), UNIT = DEFS[ids.armpw] },
					[902] = { INDEX = cell(3, 3), UNIT = DEFS[ids.armpw], out = true },
				}
				assert.same({ round(PW / most), round(PW / most), 0, round(LLT / most) }, item("armed"))
				world.ai.enemyam.MEMORY = {}
			end
		)

		it("the vote is their sum, 14 items of weight 1", function()
			spot(5, 640, 640)
			vote(384, 640)
			assert.equal(14, #tactictm.TARGET_ITEMS)
			for n = 1, tactictm.raceCount do
				local T, sum, count = tactictm.RACE[n], 0, 0
				for name, value in pairs(T.ITEMS) do
					assert.is_true(value >= 0 and value <= 1, name)
					sum, count = sum + value, count + 1
				end
				assert.equal(14, count)
				assert.near(sum, T.vote, 1e-9)
			end
		end)
	end)

	describe("the look", function()
		it("trust (order 71): 1 - age over the time of the game, from 0 to 1", function()
			assert.same({ 1, 0, 0.5, 0, 1 }, {
				tactictm.Trust(0, 600),
				tactictm.Trust(600, 600), -- never seen
				tactictm.Trust(300, 600),
				tactictm.Trust(900, 600), -- not under 0
				tactictm.Trust(0, 0),
			})
		end)

		it(
			"trust (order 73): (1 - age / time) * arrival / (arrival + age); no arrival, the first factor only",
			function()
				assert.same({ 0.5, 0.25, 0.5, 1 }, {
					tactictm.Trust(300, 600, nil), -- no enemy army known
					tactictm.Trust(300, 600, 300), -- 0.5 * 300 / 600
					tactictm.Trust(300, 600, math.huge), -- no speed
					tactictm.Trust(0, 600, 10), -- seen now
				})
				assert.equal(0, tactictm.Trust(600, 600, 100)) -- never seen
			end
		)

		it("the exit makes the boldness again, now; under holdRatio, without the trust (order 102)", function()
			local controlam, TEAM = world.ai.controlam, SgoTeam.TEAM
			local LINE, ratio = { count = 0, MEMBERS = {}, foeKilled = 0, foeLost = 900 }, 0.5
			controlam.LocalRatio = function()
				return ratio, 0, 100
			end
			local T = { centreX = 640, centreZ = 640, trust = 0 }
			assert.is_false(tactictm:targetLost(LINE, T)) -- the metal lost here says nothing of the target
			assert.equal(world.frame, controlam:BoldOf(TEAM).frame)
			ratio = 0.49
			assert.is_true(tactictm:targetLost(LINE, T))
			assert.equal(0.49, T.targetRatio)
		end)

		describe("at the line", function()
			local LINE, ratio ---@type table, table<integer, number>
			before_each(function()
				LINE = { x = 384, z = 640, MEMBERS = {}, count = 0, foeKilled = 0, foeLost = 0 }
				ratio = setmetatable({}, {
					__index = function()
						return 2
					end,
				})
				world.ai.controlam.LocalRatio = function(_, x, z)
					return ratio[world.grid:RawPosToIndex(x, z)], 300, 100
				end
				race()
			end)

			local function wins(X) -- and the trust, of the cell X, 3
				local T = tactictm:raceAt(cell(X, 3))
				return { tactictm:targetWins(LINE, T), T.trust }
			end

			it("trust (order 71): seen now 1; never seen 0; seen 300 s ago at 600 s, 0.5", function()
				world.frame = 600 * 30
				local i = cell(3, 3)
				world.ages[i], ratio[i] = 300 * 30, 2 -- frames; 2 * 0.5 is not over twice holdRatio
				assert.same({ false, 0.5 }, wins(3))
				ratio[i] = 2.1
				assert.same({ true, 0.5 }, wins(3))
				world.ages[i] = 600 * 30 -- never seen
				assert.same({ false, 0 }, wins(3))
				world.covered = { [i] = true } -- in our sight now
				assert.same({ true, 1 }, wins(3))
			end)

			it("trust (order 73): the closest enemy army takes 300 s to come", function()
				local x, z = centre(4, 3)
				world.blobs.G[1] = M.newBlob(40, x, z, 10)
				world.ai.enemyam.Speed = function()
					return 256 / 300
				end
				world.frame = 600 * 30
				world.ages[cell(3, 3)] = 300 * 30 -- frames
				assert.near(0.25, wins(3)[2], 1e-9)
			end)

			it("an enemy building known does not expire (order 95): trust 1; a mobile one does", function()
				building("armfus", 2, 3)
				enemy("armck", 1, 3)
				race()
				world.frame = 600 * 30
				world.ages[cell(2, 3)], world.ages[cell(1, 3)] = 600 * 30, 300 * 30
				assert.same({ 1, 0.5 }, { wins(2)[2], wins(1)[2] })
			end)

			it("the enemy armies closer to the target than ours, out of its fight, are in the estimate", function()
				M.militarytm.Estimate = function(self)
					self.FIGHT = world.env.ControlAM.NewFight()
					self.FIGHT.radius, self.FIGHT.ours, self.FIGHT.enemy = 0, 300, 150
					return 2
				end
				M.militarytm.layerAt = function()
					return "G"
				end
				LINE.x, LINE.z = 400, 400
				world.blobs.G[1] = M.newBlob(40, 700, 700, 150) -- closer to 600, 600 than the line
				world.blobs.G[2] = M.newBlob(41, 100, 100, 1000) -- farther
				assert.equal(1, tactictm:pushEstimate(LINE, 600, 600))
			end)

			it("first the vote, then the look: the highest that wins, the ones after it not looked at", function()
				spot(5, 640, 640) -- the cell 3, then 4 (it covers it too)
				world.frame = world.frame + 1
				local count, T, why = tactictm:pushVote(LINE)
				assert.same({ 4, cell(3, 3), nil, 1 }, { count, T.i, why, tactictm.checked })
				local second = tactictm.RACE[2].i
				ratio[cell(3, 3)] = 1
				count, T = tactictm:pushVote(LINE)
				assert.same({ second, 2 }, { T.i, tactictm.checked })
				assert.equal(cell(3, 3), tactictm.RACE[1].i)
				for X = 1, 4 do
					ratio[cell(X, 3)] = 1 -- twice holdRatio: not over
				end
				assert.same({ 4, nil, "estimate" }, { tactictm:pushVote(LINE) })
				assert.equal(4, tactictm.checked)
			end)

			-- order 110: the rules of the builders as before
			it("where it builds only with a builder that may go; not the cell of the last push with none", function()
				spot(5, 640, 640) -- the first of the vote
				local function chosen()
					world.frame = world.frame + 1
					local _, T, why = tactictm:pushVote(LINE)
					return T and T.i or why
				end
				assert.equal(cell(3, 3), chosen())
				builderstm.LIST = {}
				assert.not_equal(cell(3, 3), chosen()) -- an empty one asks no builder
				for X = 1, 4 do
					ratio[cell(X, 3)] = X == 3 and 2 or 1
				end
				assert.equal("nobuilder", chosen())
				building("armfus", 1, 3) -- to destroy
				ratio[cell(1, 3)] = 2
				assert.equal(cell(1, 3), chosen())
				builderstm.LIST = { { isCommander = true, ready = true } }
				assert.equal(cell(3, 3), chosen())
				tactictm.pushSkip = cell(3, 3)
				assert.equal(cell(1, 3), chosen())
			end)

			-- order 109 (pandaro)
			it("a place covered by a finished tower of ours is no target, till an enemy is known in it", function()
				spot(5, 600, 600)
				ratio = setmetatable({ [cell(3, 3)] = 2 }, {
					__index = function()
						return 1
					end,
				})
				local tower ---@type string?
				world.ai.alliesam.TeamCovers = function(_, _, _, x, _, finished)
					return x == 600 and (tower == "finished" or tower == "building" and not finished)
				end
				local function chosen()
					world.frame = world.frame + 1
					return select(2, tactictm:pushVote(LINE)) ~= nil
				end
				tower = "building"
				assert.is_true(chosen())
				tower = "finished"
				assert.is_false(chosen())
				local ENEMY = enemy("armpw", 3, 3)
				assert.is_true(chosen())
				ENEMY.UNIT = world.DEFS[world.ids.armfig] -- a plane does not hold a place
				assert.is_false(chosen())
				world.ai.enemyam.MEMORY = { [900] = { INDEX = cell(3, 3), UNIT = world.DEFS[world.ids.armpw] } }
				assert.is_true(chosen())
				world.ai.enemyam.MEMORY[900].out = true -- found gone
				assert.is_false(chosen())
				world.ai.enemyam.MEMORY = {}
				building("armmex", 3, 3)
				assert.is_true(chosen())
			end)

			it("arrived, the target is in the race with what it had, behind the line too (order 72)", function()
				spot(5, 640, 640)
				race()
				tactictm.PUSH, tactictm.phase = tactictm:targetOf(tactictm:raceAt(cell(3, 3)), {}), "arrive"
				tactictm.BehindLine = function() -- the line goes there
					return true
				end
				OPEN[1] = nil -- promised to our builder
				assert.same({ cell(3, 3) }, race())
				assert.equal(1, tactictm:raceAt(cell(3, 3)).holds)
				tactictm.phase = "advance"
				assert.same({}, race())
			end)

			it("arrived where there is nothing to do: done, and from there any other that wins", function()
				race()
				local T = tactictm:targetOf(tactictm:raceAt(cell(2, 3)), tactictm.PUSH_TARGET)
				tactictm.PUSH, tactictm.phase, LINE.count, LINE.force = T, "advance", 1, 100
				LINE.MEMBERS, LINE.killedAll, LINE.lostAll = M.army(1), 0, 0
				M.militarytm.LINES = { [0] = LINE }
				M.militarytm.armyOut, M.militarytm.armyLeaves = function() end, function() end
				assert.is_true(T.empty)
				assert.equal(T, tactictm:pushKeep()) -- on its way it stays
				tactictm.phase = "arrive"
				world.frame = world.frame + 1
				tactictm:pushHold(world.frame)
				assert.equal(cell(2, 3), tactictm.RACE[1].i) -- the first of the vote, but done
				assert.same({ true, "advance" }, { tactictm.PUSH.i ~= cell(2, 3), tactictm.phase })
				tactictm:targetOf(tactictm:raceAt(cell(2, 3)), T)
				tactictm.phase = "arrive"
				for X = 1, 4 do
					ratio[cell(X, 3)] = 1 -- no other wins
				end
				world.frame = world.frame + 1
				tactictm:pushHold(world.frame)
				assert.equal(cell(2, 3), tactictm.PUSH.i)
				assert.is_nil(tactictm:pushKeep())
				assert.is_nil(tactictm.PUSH)
			end)

			-- order 104, 4: on the march the cells that come in sight, against the target
			it("the vote on the march: only the cells that come in sight, once, with the target", function()
				world.frame = world.frame + 1
				local count, T = tactictm:pushVote(LINE)
				assert.equal(4, count)
				local best, worst = tactictm.RACE[1], tactictm.RACE[4]
				assert.equal(best, T)
				world.sight = { [worst.i] = true }
				tactictm:marchStart()
				tactictm.PUSH = worst
				assert.is_nil(tactictm:marchVote(LINE)) -- the target: in sight at the start
				world.sight[best.i] = true
				ratio[best.i] = 1 -- twice holdRatio: not over
				assert.is_nil(tactictm:marchVote(LINE))
				assert.same({ 2, 1 }, { tactictm.votedCount, tactictm.checked })
				ratio[best.i] = 2
				assert.is_nil(tactictm:marchVote(LINE)) -- looked at already
				tactictm:marchStart() -- another push: in sight at its start
				assert.is_nil(tactictm:marchVote(LINE))
				world.sight = {}
				tactictm:marchStart()
				world.sight[best.i] = true
				local NEW, vote = tactictm:marchVote(LINE)
				assert.equal(best, NEW)
				assert.equal(worst.vote, vote)
				assert.is_true(NEW.vote > vote)
			end)

			it("the vote on the march: a lower vote does not count, whatever is at the target", function()
				world.frame = world.frame + 1
				local _, T = tactictm:pushVote(LINE)
				tactictm:marchStart()
				tactictm.PUSH = tactictm:targetOf(T, {})
				ratio[T.i] = 0.1
				world.sight = { [tactictm.RACE[4].i] = true }
				assert.is_nil(tactictm:marchVote(LINE))
				assert.same({ 2, 0 }, { tactictm.votedCount, tactictm.checked })
				world.env.DebugGM.BLACKBOX = true
				tactictm:marchStart()
				world.sight = {}
				tactictm:marchStart()
				world.sight[tactictm.RACE[4].i] = true
				assert.is_nil(tactictm:marchVote(LINE))
				assert.equal(1, #M.lines(" march new=1 from=" .. T.i .. " to=" .. T.i .. " row=lose%-lower units=0 "))
			end)

			-- order 110: what holds at the choice holds on the march
			it("the vote on the march: not a place already ours, one with no builder, one with a call", function()
				spot(5, 640, 640) -- the first of the vote
				world.frame = world.frame + 1
				tactictm:pushVote(LINE)
				local best, worst = tactictm.RACE[1], tactictm.RACE[4]
				local function march()
					world.frame, world.sight = world.frame + 1, {}
					tactictm:marchStart()
					tactictm.PUSH, world.sight[best.i] = worst, true
					return (tactictm:marchVote(LINE))
				end
				assert.equal(best, march())
				local TeamCovers = world.ai.alliesam.TeamCovers
				world.ai.alliesam.TeamCovers = function()
					return true
				end
				assert.is_nil(march())
				world.ai.alliesam.TeamCovers = TeamCovers
				assert.equal(best, march())
				builderstm.LIST = {}
				assert.is_nil(march())
				builderstm.LIST = { { isCommander = true, ready = true } }
				tactictm.Beyond = function()
					return true
				end
				tactictm.BUILD_CALLS = { { i = best.i, x = 640, z = 640, pushed = false } }
				assert.is_nil(march())
				tactictm.BUILD_CALLS[1].pushed = true
				assert.equal(best, march())
			end)

			it("the target: its point the spot, else the neck of its choke, else its centre; what it has", function()
				CHOKES.X[1], CHOKES.Z[1], CHOKES.W[1], CHOKES.count = 900, 700, 300, 1
				BREACH.X[1], BREACH.Z[1] = centre(3, 3)
				BREACH.count = 1
				spot(5, 600, 600)
				building("armllt", 3, 3)
				race()
				local function target(X)
					local T = tactictm:targetOf(tactictm:raceAt(cell(X, 3)), {})
					return { T.x, T.z, T.kind, T.spotCount, T.goX, T.goZ } -- the army goes to the centre
				end
				assert.same({ 600, 600, "mex+breach+enemy", 1, 640, 640 }, target(3))
				assert.same({ 900, 700, "choke", 0, 896, 640 }, target(4))
				assert.same({ 384, 640, "empty", 0, 384, 640 }, target(2))
			end)

			it("a line pushvote with the first of the vote, its items and how many were looked at", function()
				world.env.DebugGM.BLACKBOX = true
				local _, T = tactictm:pushVote(LINE)
				tactictm:targetOf(T, tactictm.GATHER)
				tactictm:pushVoteLine("gather", 100)
				assert.equal(
					1,
					#M.lines(
						"pushvote event=gather cells=4 checked=1 winner="
							.. T.i
							.. " kind=empty ratio=2.00 first="
							.. T.i
							.. " vote=%d+%.%d%d near=1.00 line=.* home=%d"
					)
				)
			end)
		end)
	end)

	-- the push ends when its target is done (4, TacticTM:pushFinished)
	describe("the end (4)", function()
		local function target(X, Z) -- a target in the cell with nothing to build
			local x, z = centre(X, Z)
			local T = M.spotTarget(0, x, z)
			T.spotCount = 0
			return T
		end

		it("the enemy buildings of the cell destroyed: done", function()
			local id = building("armfus", 2, 3)
			local T = target(2, 3)
			assert.is_false(tactictm:pushFinished(T))
			world.statics[id] = nil
			assert.is_true(tactictm:pushFinished(T))
		end)

		it("the enemy builder out of the cell: done", function()
			local ENEMY = enemy("armck", 2, 3)
			local T = target(2, 3)
			assert.is_false(tactictm:pushFinished(T))
			ENEMY.INDEX = cell(1, 3)
			assert.is_true(tactictm:pushFinished(T))
		end)

		it("the breach: done when a tower of ours finished covers it", function()
			local T = target(2, 3)
			T.breach = 1
			local tower ---@type string?
			world.ai.alliesam.TeamCovers = function(_, _, _, _, _, finished)
				return tower == "finished" or tower == "building" and not finished
			end
			assert.is_false(tactictm:pushFinished(T))
			tower = "building"
			assert.is_false(tactictm:pushFinished(T))
			tower = "finished"
			assert.is_true(tactictm:pushFinished(T))
		end)
	end)
end)
