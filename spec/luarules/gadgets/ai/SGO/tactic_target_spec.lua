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
	local bases ---@type number how far our bases are from theirs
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
		tactictm:voteCells(tactictm.RACE, tactictm.raceCount, { x = x, z = z })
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
		bases = 1024
		world.ai.controlam.EnemyWay = function()
			return 0, 1, 900, 1500, true, bases
		end
		world.ai.alliesam.STARTS[SgoTeam.TEAM] = { x = 200, z = 200 }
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

	local function all() -- every cell is a target, with nothing in it too
		tactictm.IsEmpty = function()
			return false
		end
	end

	local function spot(k, x, z)
		SPOTS[k] = { x, z }
		buildingstm.SPOTS[k], buildingstm.SPOT_STATE[k] = { x = x, z = z, metal = 0 }, 0
		OPEN[#OPEN + 1] = k
	end

	describe("the race", function()
		it("all the cells past the line with something, out of the lane too, reached and seen", function()
			all()
			assert.same({ cell(1, 3), cell(2, 3), cell(3, 3), cell(4, 3) }, race())
			world.unseen[cell(2, 3)] = true
			world.ai.mapgm.Reachable = function(_, _, _, _, x)
				return x < 800
			end
			assert.same({ cell(1, 3), cell(3, 3) }, race())
			building("armllt", 2, 3) -- known, so seen
			assert.same({ cell(1, 3), cell(2, 3), cell(3, 3) }, race())
		end)

		-- order 144, 6 (pandaro): the tower that covers the place of a push
		it("one place asked for is in it behind the line too, by the road to it and not to the centre", function()
			building("armllt", 2, 1)
			building("armllt", 4, 3)
			local behind, ahead = cell(2, 1), cell(4, 3)
			local function asked(i, POINT)
				world.frame = world.frame + 1
				tactictm:raceCells({ i }, POINT)
				local T = tactictm:raceAt(i)
				return T and { T.x, T.z, T.centreX, T.centreZ, T.known, T.built }
			end
			assert.same({ 896, 640, 896, 640, true, true }, asked(ahead))
			assert.is_nil(asked(behind))
			assert.same({ 400, 150, 400, 150, true, true }, asked(behind, { x = 400, z = 150 }))
			world.ai.mapgm.Reachable = function(_, _, _, _, x)
				return x ~= 896
			end
			assert.is_nil(asked(ahead))
			assert.same({ 800, 600, 800, 600, true, true }, asked(ahead, { x = 800, z = 600 }))
			race() -- the whole race of the frame does not answer for it, and it leaves nothing in the next one
			assert.is_nil(tactictm:raceAt(behind))
			tactictm:raceCells({ behind }, { x = 400, z = 150 })
			assert.is_table(tactictm:raceAt(behind))
			assert.same({}, race())
			world.ai.mapgm.Reachable = function(_, _, _, _, x)
				return x == 896
			end
			assert.is_nil(asked(ahead, { x = 800, z = 600 }))
			assert.same({ 896, 640, 896, 640, true, true }, asked(ahead))
		end)

		-- order 142, 4 (pandaro)
		it("a cell with nothing is not in it: not even one that covers a spot next to it", function()
			assert.same({}, race())
			spot(5, 640, 640)
			assert.same({ cell(3, 3) }, race())
			tactictm:voteCells({ tactictm.CELL_TARGETS[cell(4, 3)] }, 1, { x = 384, z = 640 })
			assert.is_true(tactictm.CELL_TARGETS[cell(4, 3)].ITEMS.cover > 0)
			CHOKES.X[1], CHOKES.Z[1], CHOKES.W[1], CHOKES.count = 896, 640, 300, 1
			BREACH.X[1], BREACH.Z[1] = centre(2, 3)
			BREACH.count = 1
			local ENEMY = enemy("armpw", 1, 3)
			assert.same({ cell(1, 3), cell(2, 3), cell(3, 3), cell(4, 3) }, race())
			ENEMY.UNIT = world.DEFS[world.ids.armfig] -- a plane does not hold a place
			CHOKES.count, BREACH.count, OPEN = 0, 0, {}
			assert.same({}, race())
			assert.equal(4, #tactictm.EMPTY)
		end)

		it("the road starts from a lab where a bot walks, else from the start (order 124)", function()
			all()
			local LABS, from = {}, nil ---@type table, table?
			world.ai.labstm.Labs = function()
				return LABS
			end
			world.ai.labstm.LabKind = function(_, defId)
				return defId == world.ids.armap and "air" or "land"
			end
			world.ai.mapgm.Reachable = function(_, _, x1, z1, x2, z2) -- no bot at the base, nor at x 310
				if x2 ~= x1 or z2 ~= z1 then
					from = x1
				end
				return x1 ~= 300 and x1 ~= 310
			end
			local openFrom = nil ---@type number?
			buildingstm.OpenSpots = function(_, _, x)
				openFrom = x
				return 0
			end
			local ALL = { cell(1, 3), cell(2, 3), cell(3, 3), cell(4, 3) }
			assert.same({ ALL, 200, 200 }, { race(), from, openFrom })
			local function lab(id, name, x, ready)
				SgoTeam.place(world, id, name, cell(1, 1), x, 300)
				LABS[id] = { id = id, ready = ready, UNIT = { defId = world.ids[name] } }
			end
			lab(701, "armlab", 310, true)
			lab(702, "armap", 320, true)
			lab(703, "armlab", 330, false)
			assert.same({ ALL, 200, 200 }, { race(), from, openFrom })
			lab(704, "armlab", 420, true)
			lab(705, "armlab", 400, true)
			assert.same({ ALL, 400, 400 }, { race(), from, openFrom })
		end)

		it("from our shipyard for a builder that swims, with a line for each front (order 155)", function()
			SgoTeam.place(world, 701, "armlab", cell(1, 1), 400, 300)
			SgoTeam.place(world, 702, "armsy", cell(1, 1), 500, 300)
			local LABS = {
				[701] = { id = 701, ready = true, UNIT = { defId = world.ids.armlab } },
				[702] = { id = 702, ready = true, UNIT = { defId = -1 } },
			}
			world.ai.labstm.Labs = function()
				return LABS
			end
			world.ai.labstm.LabKind = function(_, defId)
				return defId == -1 and "water" or "land"
			end
			world.ai.mapgm.Swims = function(_, mtype)
				return mtype == "shp"
			end
			local SHIP, BOT = { mtype = "shp" }, { mtype = "bot" }
			local function from(UNIT)
				return (tactictm:roadStart(UNIT, 300, 300))
			end
			assert.same({ 400, 400 }, { from(SHIP), from(BOT) })
			tactictm.front = 1
			assert.same({ 500, 400 }, { from(SHIP), from(BOT) })
		end)

		it("without the builder of the faction or a base: none", function()
			builderstm.FACTION = nil
			assert.same({}, race())
			assert.equal(0, (tactictm:pushVote({ x = 1, z = 1 })))
		end)
	end)

	describe("the items", function()
		before_each(all)

		it("near the army, the line and the base; half way to the goal", function()
			assert.same({ 0.75, 1, 0.75, 0.5 }, item("near"))
			tactictm.ClosestFront = function(_, x)
				return 128, 640, (x - 128) ^ 2
			end
			assert.same({ 1, 0.75, 0.5, 0.25 }, item("line"))
			local HOME = item("home")
			assert.is_true(HOME[4] > 0 and HOME[1] > HOME[3] and HOME[2] > HOME[1])
			tactictm.enemyX, tactictm.enemyZ = 128, 640 -- the army at the cell 4: r = 1, 2 / 3, 1 / 3, 0
			assert.same({ 0, 0.667, 0.667, 0 }, item("half", 896, 640))
		end)

		-- order 141, 2 (pandaro)
		it("the distances by how far the bases are: the same whatever is voted with it, 0 farther than that", function()
			spot(5, 640, 640)
			CHOKES.X[1], CHOKES.Z[1], CHOKES.W[1], CHOKES.count = 640, 640, 300, 1
			BREACH.X[1], BREACH.Z[1], BREACH.count = 640, 640, 1
			local function items(count) -- of the cell 3, voted with the first count - 1 others
				race()
				local T, LIST = tactictm:raceAt(cell(3, 3)), {}
				LIST[1] = T
				for _, OTHER in ipairs(tactictm.RACE) do
					LIST[#LIST + 1] = OTHER ~= T and #LIST < count and OTHER or nil
				end
				assert.equal(count, #LIST)
				tactictm:voteCells(LIST, count, { x = 384, z = 640 })
				local V = T.ITEMS
				return { V.near, V.line, V.choke, V.breach, V.cover, V.home }
			end
			local FEW = items(1)
			assert.same({ 0.75, 0.875, 0.75, 0.75, 0.75 }, { unpack(FEW, 1, 5) })
			assert.same(FEW, items(2))
			assert.same(FEW, items(4))
			bases = 256
			assert.same({ 0, 0.5, 0, 0, 0, 0 }, items(4))
		end)

		it("an open choke, an open breach: near the army", function()
			CHOKES.X[1], CHOKES.Z[1], CHOKES.W[1], CHOKES.count = 896, 640, 300, 1
			assert.same({ 0, 0, 0, 0.5 }, item("choke"))
			CHOKES.X[2], CHOKES.Z[2], CHOKES.W[2], CHOKES.count = 640, 640, 300, 2
			assert.same({ 0, 0, 0.75, 0.5 }, item("choke"))
			CHOKES.X[2] = 384
			assert.same({ 0, 1, 0, 0.5 }, item("choke"))
			BREACH.X[1], BREACH.Z[1] = centre(1, 2) -- behind the line
			BREACH.X[2], BREACH.Z[2] = centre(1, 3)
			BREACH.count = 2
			assert.same({ 0.75, 0, 0, 0 }, item("breach"))
			BREACH.X[3], BREACH.Z[3] = centre(4, 3)
			BREACH.count = 3
			assert.same({ 0.75, 0, 0, 0.5 }, item("breach"))
		end)

		it("covers the spots not ours in it and next to it, not from a cell closer to them than to the goal", function()
			spot(5, 640, 640) -- the cell 3; the goal at x 900: the cells 3 and 4 are not farther from it
			assert.same({ 0, 0, 0.75, 0.75 }, item("cover"))
			assert.same({ 0, 0, 1, 0 }, item("holds"))
			spot(6, 130, 300) -- behind the line, the cell 1, 2: from the cells 1 and 2 past it
			tactictm.enemyX, tactictm.enemyZ = 128, 1500 -- now 1 and 2 cover both, 3 the first
			assert.same({ 0.668, 0.668, 0.5, 0 }, item("cover", 128, 640)) -- 512 from the first spot, 340 from the other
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

		it("a tower under way in our sight is unarmed: its cell over the same one empty (order 136)", function()
			world.ai.controlam.BoldNow = function()
				return 0.1
			end
			local function votes() -- of the cell 3
				vote(384, 640)
				return tactictm:raceAt(cell(3, 3)).vote
			end
			local empty = votes()
			local id = building("armllt", 3, 3)
			SgoTeam.place(world, id, "armllt", cell(3, 3)).beingBuilt = true
			world.units[id].team = SgoTeam.ENEMY_TEAM
			assert.same({ 0, 0, 1, 0 }, item("unarmed"))
			assert.same({ 0, 0, 0, 0 }, item("armed"))
			assert.near(empty + 1, votes(), 1e-9)
			world.units[id].hidden = true
			assert.same({ 0, 0, 0, 0 }, item("unarmed"))
			assert.near(empty + 0.1, votes(), 1e-9)
			world.units[id].hidden, world.units[id].beingBuilt = nil, nil
			assert.same({ 0, 0, 0, 0 }, item("unarmed"))
			assert.same({ 0, 0, 0.1, 0 }, item("armed"))
		end)

		it("the fire of a tower under way in our sight takes nothing from safe (order 136)", function()
			local id = building("armllt", 3, 3)
			SgoTeam.place(world, id, "armllt", cell(3, 3), nil, nil, SgoTeam.ENEMY_TEAM).beingBuilt = true
			local enemyam = world.ai.enemyam
			for n = 1, enemyam:fireCells(world.statics[id], "G") do
				world.threat[enemyam.REACH_CELLS[n]] = world.statics[id].UNIT.THREAT.G
			end
			assert.same({ 1, 1, 1, 1 }, item("safe"))
			world.threat[cell(1, 3)] = 50 -- of a finished one
			assert.same({ 0, 1, 1, 1 }, item("safe"))
			world.threat[cell(1, 3)] = nil
			world.units[id].hidden = true
			local whole = item("safe")
			assert.equal(0, whole[3])
			world.units[id].hidden, world.units[id].beingBuilt = nil, nil
			assert.same(whole, item("safe"))
		end)

		it("the vote is their sum, 15 items of weight 1", function()
			spot(5, 640, 640)
			vote(384, 640)
			assert.equal(15, #tactictm.TARGET_ITEMS)
			for n = 1, tactictm.raceCount do
				local T, sum, count = tactictm.RACE[n], 0, 0
				for name, value in pairs(T.ITEMS) do
					assert.is_true(value >= 0 and value <= 1, name)
					sum, count = sum + value, count + 1
				end
				assert.equal(15, count)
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

		it("the exit is under holdRatio, without the trust (order 102)", function()
			local controlam = world.ai.controlam
			local LINE, ratio = { count = 0, MEMBERS = {}, PHASE = { dealt = 0, hurt = 900 } }, 0.5
			controlam.LocalRatio = function()
				return ratio, 0, 100
			end
			local T = { centreX = 640, centreZ = 640, trust = 0 }
			assert.is_false(tactictm:targetLost(LINE, T)) -- the metal lost here says nothing of the target
			ratio = 0.49
			assert.is_true(tactictm:targetLost(LINE, T))
			assert.equal(0.49, T.targetRatio)
		end)

		describe("at the line", function()
			local LINE, ratio ---@type table, table<integer, number>
			before_each(function()
				all()
				LINE = { x = 384, z = 640, MEMBERS = {}, count = 0, PHASE = { dealt = 0, hurt = 0 } }
				ratio = setmetatable({}, {
					__index = function()
						return 2
					end,
				})
				world.ai.controlam.LocalRatio = function(_, x, z)
					local there = ratio[world.grid:RawPosToIndex(x, z)]
					return there, there * 100, 100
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

			-- orders 138, 1 and 139, 1 (pandaro)
			it(
				"a start is times the correction of the team, with START_FIX; a line for each one (order 148)",
				function()
					local forecasttm = world.ai.forecasttm
					world.env.DebugGM.BLACKBOX = true
					spot(5, 640, 640) -- 100 read in the cell 3
					for X = 1, 4 do
						ratio[cell(X, 3)] = 1.2 -- twice holdRatio is 1
					end
					world.frame, forecasttm.teamFix = world.frame + 1, 0.8
					local _, T = tactictm:pushVote(LINE)
					assert.equal(cell(3, 3), T.i)
					assert.equal(1, T.fix) -- the switch is off
					tactictm.START_FIX = true
					assert.same({ 4, nil, "guess" }, { tactictm:pushVote(LINE) })
					tactictm:pushVote(LINE) -- a line once for a target and a correction
					assert.equal(1, #M.lines("pushstop cell=" .. cell(3, 3) .. " .* fix=0.800 nofix=yes$"))
					assert.is_true(tactictm:targetWins(LINE, T)) -- not on the march
					forecasttm.teamFix = 0.7
					tactictm:pushVote(LINE)
					assert.equal(2, #M.lines("pushstop"))
					forecasttm.teamFix = nil
					assert.equal(cell(3, 3), select(2, tactictm:pushVote(LINE)).i)
				end
			)

			it("the start by the guess, the memory of the army known now; the march by the read alone", function()
				world.env.DebugGM.BLACKBOX = true
				spot(5, 640, 640) -- the cell 3, the first of the vote
				tactictm.memory, world.enemyArmy, world.enemyPile = 0.3, 600, 400 -- 100 read, 300 guessed
				for X = 1, 4 do
					ratio[cell(X, 3)] = 2.9 -- twice holdRatio is 1
				end
				world.frame = world.frame + 1
				assert.same({ 4, nil, "guess" }, { tactictm:pushVote(LINE) })
				tactictm:pushVote(LINE) -- a line once for a target and a memory
				assert.equal(1, #M.lines("pushstop"))
				local text =
					" pushstop cell=%d theirs=100 memory=0.300 known=1000 guess=300 ours=290 trust=1.00 bar=1.00 fix=1.000 nofix=no$"
				assert.equal(1, #M.lines(string.format(text, cell(3, 3))))
				ratio[cell(4, 3)] = 3.1 -- another one wins: there; the first is stopped all the same
				tactictm.memory = 0.301
				local count, T, why = tactictm:pushVote(LINE)
				assert.same({ 4, cell(4, 3), nil }, { count, T.i, why })
				assert.equal(1, #M.lines("pushstop cell=" .. cell(3, 3) .. " theirs=100 memory=0.301 "))
				assert.equal(2, #M.lines("pushstop"))
				local FIRST = tactictm:raceAt(cell(3, 3))
				assert.same(
					{ false, true },
					{ tactictm:targetWins(LINE, FIRST, true), tactictm:targetWins(LINE, FIRST) }
				)
				for X = 1, 4 do
					ratio[cell(X, 3)] = 1 -- not even against the one read
				end
				tactictm.memory, tactictm.PUSH = 1, nil
				assert.same({ 4, nil, "estimate" }, { tactictm:pushVote(LINE) })
				assert.equal(2, #M.lines("pushstop"))
			end)

			it("the army known is read once for a vote, not for a cell", function()
				local enemyam, reads = world.ai.enemyam, 0
				local KnownMetal = enemyam.KnownMetal
				enemyam.KnownMetal = function(self)
					reads = reads + 1
					return KnownMetal(self)
				end
				tactictm.memory, world.enemyArmy = 1, 1000 -- 200 of ours against 1000: no cell is won
				assert.same({ 4, nil, "guess" }, { tactictm:pushVote(LINE) })
				assert.equal(1, reads)
			end)

			-- order 111 (order 104, 1): the army asks nobody that builds
			it("where it builds it goes with no builder at all", function()
				spot(5, 640, 640) -- the first of the vote
				builderstm.LIST = {}
				world.frame = world.frame + 1
				local _, T = tactictm:pushVote(LINE)
				assert.equal(cell(3, 3), T.i)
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

			-- order 141, 3 (order 104, 4): on the march the cells that come in sight; what is done with them: tactic_stack.lua
			it("on the march only the cells that come in sight are looked at, once each", function()
				local A, B = tactictm.RACE[1], tactictm.RACE[4]
				world.sight = { [B.i] = true }
				tactictm:marchStart()
				assert.equal(0, tactictm:comeInSight()) -- in sight at the start
				world.sight[A.i] = true
				assert.same({ 1, A }, { tactictm:comeInSight(), tactictm.MARCH[1] })
				assert.equal(0, tactictm:comeInSight()) -- looked at already
				tactictm:marchStart() -- another push: in sight at its start
				assert.equal(0, tactictm:comeInSight())
			end)

			-- order 144, 1 (pandaro)
			it("on the march only what comes in sight is looked at, and what it is compared with", function()
				local LOOKED, raceCell = {}, tactictm.raceCell
				tactictm.raceCell = function(self, i, ...)
					LOOKED[#LOOKED + 1] = i
					return raceCell(self, i, ...)
				end
				local function turn() -- the cells of the race looked at in a turn of the march, and how many come
					LOOKED, world.frame = {}, world.frame + 1
					local count = tactictm:comeInSight()
					return { count, LOOKED }
				end
				world.sight = { [cell(4, 3)] = true }
				tactictm:marchStart()
				tactictm.STACK[1] = { i = cell(1, 3) }
				assert.same({ 0, {} }, turn())
				world.sight[cell(2, 3)] = true
				assert.same({ 1, { cell(2, 3), cell(1, 3) } }, turn()) -- the one of the stack is not in sight
				assert.equal(cell(2, 3), tactictm.MARCH[1].i)
				assert.same({ 0, {} }, turn())
				world.sight[cell(1, 3)] = true
				assert.same({ 1, { cell(1, 3), cell(1, 3) } }, turn())
				assert.equal(4, (tactictm:pushVote(LINE))) -- a vote in the same frame makes it whole
			end)

			it("on the march a cell in sight for the first time comes once the sweep has it", function()
				world.sight = {}
				tactictm:marchStart()
				world.sight, world.unseen = { [cell(3, 3)] = true }, { [cell(3, 3)] = true }
				world.frame = world.frame + 1
				assert.equal(0, tactictm:comeInSight())
				world.frame, world.unseen = world.frame + 1, {}
				assert.same({ 1, cell(3, 3) }, { tactictm:comeInSight(), tactictm.MARCH[1].i })
				world.frame = world.frame + 1
				assert.equal(0, tactictm:comeInSight())
			end)

			it("on the march a cell in sight behind the line comes when the line leaves it ahead", function()
				local behind = true
				local BehindLine = tactictm.BehindLine
				tactictm.BehindLine = function(self, x, z)
					return behind and world.grid:RawPosToIndex(x, z) == cell(3, 3) or BehindLine(self, x, z)
				end
				world.sight = { [cell(3, 3)] = true }
				tactictm:marchStart()
				world.frame = world.frame + 1
				assert.equal(0, tactictm:comeInSight())
				behind, world.frame = false, world.frame + 1
				assert.same({ 1, cell(3, 3) }, { tactictm:comeInSight(), tactictm.MARCH[1].i })
				world.frame = world.frame + 1
				assert.equal(0, tactictm:comeInSight())
			end)

			-- order 142, 4 (pandaro)
			it("on the march a cell seen with nothing is not looked at, nor when an enemy goes there later", function()
				tactictm.IsEmpty = nil
				tactictm:marchStart()
				world.frame, world.sight = world.frame + 1, { [cell(3, 3)] = true }
				assert.equal(0, tactictm:comeInSight())
				enemy("armpw", 3, 3)
				enemy("armpw", 4, 3)
				world.frame = world.frame + 1
				assert.equal(0, tactictm:comeInSight())
				world.sight[cell(4, 3)] = true
				assert.same({ 1, cell(4, 3) }, { tactictm:comeInSight(), tactictm.MARCH[1].i })
			end)

			it("the line pushwait says if a cell with nothing would have been the target", function()
				world.env.DebugGM.BLACKBOX = true
				tactictm.IsEmpty = nil
				local function waits(why)
					world.frame = world.frame + 1
					local count, T, reason = tactictm:pushVote(LINE)
					assert.is_nil(T)
					tactictm:pushWait(why or reason or "nocell", world.frame, LINE, count, 0)
				end
				waits()
				assert.equal(1, #M.lines("pushwait why=nocell .* cells=0 .* empty=yes$"))
				spot(5, 640, 640)
				ratio[cell(3, 3)] = 0.1
				waits()
				assert.equal(1, #M.lines("pushwait why=estimate .* cells=1 .* empty=yes$"))
				waits("sparse") -- no vote
				assert.equal(1, #M.lines("pushwait why=sparse .* empty=no$"))
				for X = 1, 4 do
					ratio[cell(X, 3)] = 0.1
				end
				waits()
				assert.equal(1, #M.lines("pushwait why=estimate .* empty=no$"))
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
					return { T.x, T.z, T.kind, T.spotCount, T.goX, T.goZ }
				end
				assert.same({ 600, 600, "mex+breach+enemy", 1, 640, 640 }, target(3)) -- the army to its centre
				assert.same({ 900, 700, "choke", 0, 896, 640 }, target(4))
				assert.same({ 384, 640, "empty", 0, 384, 640 }, target(2))
				world.ai.mapgm.Reachable = function(_, _, _, _, x) -- the centre of 3 not reached, its spot yes
					return x ~= 640 and x ~= 896
				end
				assert.same({ cell(1, 3), cell(2, 3), cell(3, 3) }, race())
				assert.same({ 600, 600, "mex+breach+enemy", 1, 600, 600 }, target(3))
			end)

			-- a choice may use again the speed of a blob that another one has asked (onwardLook): never one of the black box
			describe("the trust read later is the same with the black box and without, after", function()
				local speed ---@type number
				before_each(function()
					for n, X in ipairs({ 1, 4 }) do
						local x, z = centre(X, 3)
						world.blobs.G[n] = M.newBlob(40 + n, x, z + 100, 10)
					end
					world.ai.enemyam.Speed = function()
						return speed
					end
					world.frame = 600 * 30
					for X = 1, 4 do
						world.ages[cell(X, 3)], ratio[cell(X, 3)] = 300 * 30, 9999
					end
					tactictm.fromX, tactictm.fromZ = 384, 640
				end)

				local function same(step)
					local OUT = {}
					for n, on in ipairs({ false, true }) do
						world.env.DebugGM.BLACKBOX, speed = on, 1
						world.frame = 600 * 30 - 1000 * n -- a race of its own, and the same frame at the end
						race()
						step()
						speed, world.frame = 100, 600 * 30
						OUT[n] = {}
						for X = 1, 4 do
							OUT[n][X] = math.floor(wins(X)[2] * 1000)
						end
					end
					assert.same(OUT[1], OUT[2])
				end

				it("a vote, with its lines pushvote and targetways", function()
					same(function()
						local _, T = tactictm:pushVote(LINE)
						world.ai.militarytm.LINES[world.env.Toolbox.FRONT_KEY] = LINE
						tactictm:targetOf(T, tactictm.GATHER)
						tactictm:pushVoteLine("gather", 100)
					end)
					assert.equal(1, #M.lines("targetways"))
				end)

				it("a line pushwait, that looks at the cells with nothing", function()
					same(function()
						tactictm.EMPTY = { tactictm:raceAt(cell(4, 3)) }
						if world.env.DebugGM.BLACKBOX then -- as gatherStart
							tactictm:pushWait("nocell", 100, LINE, 0, 0)
						end
					end)
				end)

				it("the target of who waits alone, the race of its frame asked again or not", function()
					local WAIT = { x = 384, z = 640, MEMBERS = {}, count = 1, PHASE = LINE.PHASE }
					world.ai.militarytm.LINES[world.env.Toolbox.JOIN_KEY] = WAIT
					world.env.MilitaryTM.LineMetal = function()
						return 100
					end
					for _, again in ipairs({ false, true }) do
						same(function()
							assert.is_true(wins(1)[1]) -- a choice asked the speed of one
							world.frame = world.frame + 30
							if world.env.DebugGM.BLACKBOX then -- as victoryTurn
								assert.truthy(tactictm:aloneText(0):find("alone=yes"))
							end
							if again then
								tactictm:raceCells()
							end
						end)
					end
				end)

				it("a cell that does not go on the stack: too far, or no better", function()
					for _, far in ipairs({ 0, 9999 }) do
						same(function()
							local IN = { i = cell(1, 3), x = 128, z = 640, kind = "mex", fromD = far }
							local TOP = { i = cell(4, 3), x = 896, z = 640, kind = "mex", fromD = far }
							local T = tactictm:raceAt(cell(2, 3))
							tactictm.STACK, tactictm.STACK_NO, T.armyD = { IN, TOP }, {}, 0
							ratio[cell(1, 3)] = 1e6
							assert.is_truthy(tactictm:stackRefuses(LINE, T, world.frame))
							assert.is_nil(TOP.lookFrame) -- no choice has asked it
						end)
					end
					assert.equal(1, #M.lines("stack event=no why=estimate cell=" .. cell(2, 3) .. " .* topp0=0 "))
				end)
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
							.. " vote=%d+%.%d%d near=%d%.%d%d line=.* home=%d%.%d%d commander=0.00$"
					)
				)
			end)

			-- order 148 (pandaro): the exchange in the vote, three ways; the black box alone
			describe("the line targetways", function()
				local FOES ---@type table<integer, number[]> of the cells: ours, theirs, the vote, armed
				before_each(function()
					world.env.DebugGM.BLACKBOX = true
					world.ai.militarytm.LINES[world.env.Toolbox.FRONT_KEY] = LINE
					world.ai.controlam.LocalRatio = function(_, x, z)
						local F = FOES[world.grid:RawPosToIndex(x, z)] or { 1000, 0 }
						return F[2] > 0 and F[1] / F[2] or 99, F[1], F[2]
					end
					local voteCells = tactictm.voteCells
					tactictm.voteCells = function(self, LIST, count, ...)
						voteCells(self, LIST, count, ...)
						for n = 1, count do
							local F = FOES[LIST[n].i]
							LIST[n].vote, LIST[n].ITEMS.armed = F[3], F[4]
						end
					end
				end)

				local function chosen(event)
					local _, T = tactictm:pushVote(LINE)
					tactictm:targetOf(T, tactictm.GATHER)
					tactictm:pushVoteLine(event, 100)
					return T, M.lines("targetways")[1]
				end

				it("the choice of now and of each way, with what is given and taken there", function()
					FOES = {
						[cell(1, 3)] = { 1000, 0, 5, 0 }, -- the first of today: nobody there
						[cell(2, 3)] = { 1000, 600, 4.5, 1 }, -- gives 600, takes 200: the most
						[cell(3, 3)] = { 1000, 280, 4.4, 0.1 }, -- gives 280, takes 40
						[cell(4, 3)] = { 1000, 990, 4.9, 1 }, -- not won: over twice holdRatio, 1, by too little
					}
					tactictm.barOf = function()
						return 0.6
					end
					local T, line = chosen("gather")
					assert.equal(cell(1, 3), T.i)
					local function way(name, i, ours, theirs, gives, takes, value)
						local text = " %scell=%d %skind=%%a+ %sours=%d %stheirs=%d %sgives=%d %stakes=%d %svote=%s"
						text =
							text:format(name, i, name, name, ours, name, theirs, name, gives, name, takes, name, value)
						assert.is_truthy(line:find(text), text .. " not in " .. line)
					end
					assert.is_truthy(line:find("event=gather cells=4 wins=3 most=400 looked=1 ms=", 1, true), line)
					way("now", cell(1, 3), 1000, 0, 0, 0, "5.00")
					way("net", cell(2, 3), 1000, 600, 600, 200, "5.50") -- 4.5 + 1
					way("swap", cell(1, 3), 1000, 0, 0, 0, "5.00") -- 4.4 - 0.1 + 0.6 is under 5
					way("ratio", cell(1, 3), 1000, 0, 0, 0, "6.00")
					-- net: 5, 4.9 not won, 4.5 the best at 5.5, 4.4 + 1 is under it; ratio: 5 + 1, no other may be over it
					assert.is_truthy(line:find(" netcount=3 ", 1, true), line)
					assert.is_truthy(line:find(" ratiocount=1 ", 1, true), line)
				end)

				-- order 149, 2 (pandaro)
				it("the same ways with what is given and taken halfway", function()
					FOES = {
						[cell(1, 3)] = { 1000, 0, 5, 0 },
						[cell(2, 3)] = { 1000, 600, 4.5, 1 }, -- gives 600, takes (200 + 600) / 2
						[cell(3, 3)] = { 1000, 280, 4.4, 0.1 }, -- 280, (40 + 280) / 2: 120 of 200
						[cell(4, 3)] = { 1000, 1250, 4.9, 1 }, -- gives (500 + 1000) / 2, takes 1000
					}
					tactictm.barOf = function()
						return 0.2
					end
					local _, line = chosen("gather")
					local NOW = " halfmost=200 halfnowcell=%d halfnowkind=%%S* halfnowours=1000 halfnowtheirs=0 halfnowgives=0"
						.. " halfnowtakes=0 halfnowvote=5.00 "
					assert.is_truthy(line:find(" ratiocount=1" .. NOW:format(cell(1, 3))), line)
					local NET = " halfnetcell=%d halfnetkind=%%S+ halfnetours=1000 halfnettheirs=600 halfnetgives=600"
						.. " halfnettakes=400 halfnetvote=5.50 "
					assert.is_truthy(line:find(NET:format(cell(2, 3))), line)
					local RATIO = " halfratiocell=%d .* halfratiovote=6.00 halfratiocount=1$"
					assert.is_truthy(line:find(RATIO:format(cell(1, 3))), line)
				end)

				it("the choice does not change, nor the count of the target; none on the march", function()
					FOES = {
						[cell(1, 3)] = { 1000, 0, 5, 0 },
						[cell(2, 3)] = { 1000, 100, 4.9, 1 },
						[cell(3, 3)] = { 1000, 100, 1, 0 },
						[cell(4, 3)] = { 1000, 100, 1, 0 },
					}
					local T = chosen("start")
					local READ = tactictm.READS.target
					assert.same({ cell(1, 3), 1000, 0 }, { T.i, READ.ours, READ.theirs })
					assert.equal(1, #M.lines("targetways event=start"))
					tactictm:pushVoteLine("onward", 100)
					assert.equal(1, #M.lines("targetways"))
				end)
			end)
		end)
	end)
end)
