---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- the targets of tactic_push.lua (order 67; military_targets.lua till order 90): the pushes vote their target. A map of 4 x 3 cells; our base at 300, 300, the line
-- at z 512: the row 3 (centres at z 640) is past it
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO tactic_push, the targets", function()
	local M ---@type table the military world of SgoTeam
	local world, tactictm, buildingstm, builderstm ---@type table, table, table, table
	local BREACH, CHOKES ---@type table, table the open breach and the open chokes (StaticAM:OpenBreach, OpenChokes)
	local SPOTS ---@type table<integer, number[]> spot key -> x, z
	local PUSHABLE ---@type integer[] the spots of a push (BuildingsTM:PushSpots)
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

	local function candidates() -- kind name by cell
		local OUT = {}
		for n = 1, tactictm:pushCandidates() do
			local T = tactictm.PUSH_TARGETS[n]
			OUT[T.i] = tactictm.KindOf(T)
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
		PUSHABLE = {}
		world.ai.alliesam.Base = function()
			return 300, 300
		end
		tactictm.BehindLine = function(_, _, z)
			return z < 512
		end
		tactictm.InLane = function()
			return true
		end
		buildingstm.SpotAt = function(_, k)
			return SPOTS[k][1], SPOTS[k][2]
		end
		buildingstm.SPOTS = {}
		buildingstm.PushSpots = function(_, _, _, _, _, _, OUT)
			for n, k in ipairs(PUSHABLE) do
				OUT[n] = k
			end
			for n = #PUSHABLE + 1, #OUT do
				OUT[n] = nil
			end
			return #PUSHABLE
		end
		buildingstm.PushGeos = function()
			return 0
		end
		BREACH, CHOKES = { X = {}, Z = {}, count = 0 }, { X = {}, Z = {}, W = {}, count = 0 }
		world.ai.staticam.OpenBreach = function()
			return BREACH
		end
		world.ai.staticam.OpenChokes = function()
			return CHOKES
		end
		world.unseen = {}
	end)

	local function spot(k, x, z)
		SPOTS[k] = { x, z }
		buildingstm.SPOTS[k] = { x = x, z = z, metal = 0 }
		PUSHABLE[#PUSHABLE + 1] = k
	end

	describe("the candidates (1)", function()
		it("a free spot, an enemy one; the point at the spot", function()
			spot(5, 600, 600)
			spot(6, 900, 700)
			world.spotStates[buildingstm.SPOTS[6]] = "enemy"
			building("armmex", 4, 3)
			local OUT = candidates()
			assert.same({ [cell(3, 3)] = "mex", [cell(4, 3)] = "emex" }, OUT)
			local T = tactictm.PUSH_TARGET_AT[cell(3, 3)]
			assert.same({ 600, 600, 1, 5 }, { T.x, T.z, T.spotCount, T.SPOTS[1] })
			assert.is_true(tactictm.TargetBuilds(T))
		end)

		it("the enemy buildings and builders known, by cell, past the line only", function()
			building("armfus", 2, 3)
			building("armllt", 2, 3)
			building("armrad", 3, 3)
			building("armlab", 4, 3)
			building("armfus", 2, 2) -- behind the line
			enemy("armck", 1, 3)
			enemy("armpw", 1, 3) -- not a builder
			local OUT = candidates()
			assert.same({
				[cell(2, 3)] = "eco+tower",
				[cell(3, 3)] = "radar",
				[cell(4, 3)] = "lab",
				[cell(1, 3)] = "builder",
			}, OUT)
			local T = tactictm.PUSH_TARGET_AT[cell(2, 3)]
			assert.same({ 2, 1, false }, { T.eco + T.tower, T.tower, tactictm.TargetBuilds(T) })
			assert.same({ centre(2, 3) }, { T.x, T.z })
		end)

		it("the open breach, an open choke (its neck the point), the wrecks", function()
			BREACH.X[1], BREACH.Z[1] = centre(2, 3)
			BREACH.count = 1
			CHOKES.X[1], CHOKES.Z[1], CHOKES.W[1], CHOKES.count = 800, 700, 300, 1
			world.wrecks = { [cell(1, 3)] = { 0, 120 } }
			local OUT = candidates()
			assert.same({ [cell(2, 3)] = "breach", [cell(4, 3)] = "choke", [cell(1, 3)] = "wreck" }, OUT)
			local T = tactictm.PUSH_TARGET_AT[cell(4, 3)]
			assert.same({ 800, 700, 300 }, { T.x, T.z, T.chokeWidth })
			assert.is_true(tactictm.TargetBuilds(T))
		end)

		it("never seen: no candidate; a cell with an enemy known is, and a dot of the radar alone is not", function()
			spot(5, 600, 600)
			world.wrecks = { [cell(1, 3)] = { 0, 120 } }
			world.unseen[cell(3, 3)], world.unseen[cell(1, 3)], world.unseen[cell(2, 3)] = true, true, true
			world.enemies[1] = { id = 900, UNIT = nil, INDEX = cell(2, 3), x = 384, z = 640 } -- a dot of the radar
			assert.same({}, candidates())
			building("armmex", 3, 3) -- seen
			assert.same({ [cell(3, 3)] = "mex+emex" }, candidates())
		end)

		it("without the builder of the faction or a base: none", function()
			spot(5, 600, 600)
			builderstm.FACTION = nil
			assert.equal(0, tactictm:pushCandidates())
		end)
	end)

	describe("the material (2)", function()
		local enemyam ---@type table

		local function def(name, FIELDS) -- the fields of the game on the unit of the world
			local UNIT = world.DEFS[world.ids[name]]
			for field, value in pairs(FIELDS) do
				UNIT[field] = value
			end
			return UNIT
		end

		before_each(function()
			enemyam = world.ai.enemyam
			def("armck", { buildSpeed = 80, techLevel = 1 })
			def("armalab", { techLevel = 2 })
			def("armack", { buildSpeed = 210, techLevel = 2 })
			def("armfus", { energyMake = 750, buildTime = 54000, techLevel = 2 })
			def("armmex", { metalCost = 50, extractsMetal = 0.001, buildTime = 1800 })
			def("armrad", { metalCost = 60, radarDistance = 2100, buildTime = 1140 })
		end)

		it("an armfus 3350 + 750 / 65 * 54000 / 210, about 6317; an armmex 50 + its extraction * 1800 / 80", function()
			local FUS, MEX = world.DEFS[world.ids.armfus], world.DEFS[world.ids.armmex]
			assert.near(6317.03, world.env.EnemyAM.BuildingValue(FUS, 0, 210), 0.01)
			assert.near(50 + 2 * 1800 / 80, world.env.EnemyAM.BuildingValue(MEX, 2000, 80), 1e-9)
			assert.same({ 210, 80 }, { enemyam:BuildPower(FUS), enemyam:BuildPower(MEX) })
			assert.near(6317.03, enemyam:Worth(FUS, 0), 0.01)
			assert.near(50 + 2 * 1800 / 80, enemyam:Worth(MEX, 2000), 1e-9)
		end)

		it("an armrad 60 + 2100 * 0.01; a jammer its jamming range * 0.02", function()
			assert.near(81, world.env.EnemyAM.BuildingValue(world.DEFS[world.ids.armrad], 0, 80), 1e-9)
			local JAMMER = { metalCost = 100, radarDistanceJam = 500, isImmobile = true }
			assert.near(110, world.env.EnemyAM.BuildingValue(JAMMER, 0, 80), 1e-9)
		end)

		it("an enemy builder: (metal + build power) * 0.75 of level 1, * 0.5 of level 2, * 1 a commander", function()
			assert.near((110 + 80) * 0.75, enemyam:Worth(world.DEFS[world.ids.armck], 0), 1e-9)
			assert.near((470 + 210) * 0.5, enemyam:Worth(world.DEFS[world.ids.armack], 0), 1e-9)
			assert.near(1300, enemyam:Worth({ category = "commander", metalCost = 1000, buildSpeed = 300 }, 0), 1e-9)
		end)

		it("a cell sums all: a fusion and its wrecks; a free spot as our extractor with our builder", function()
			building("armfus", 2, 3)
			world.wrecks = { [cell(2, 3)] = { 100, 20 } }
			builderstm.FACTION = { builder = "armck", mex = "armmex" }
			spot(5, 600, 600)
			buildingstm.SPOTS[5].metal = 2000
			tactictm:pushCandidates()
			assert.near(6317.03 + 120, tactictm.PUSH_TARGET_AT[cell(2, 3)].material, 0.01)
			assert.near(95, tactictm.PUSH_TARGET_AT[cell(3, 3)].material, 1e-9)
		end)
	end)

	describe("the vote (3)", function()
		it("appetite: the richest 1, nothing 0, choke and breach 1 each more", function()
			local Appetite = tactictm.Appetite
			assert.same(
				{ 1, 0, 2, 3 },
				{ Appetite(500, 500, 0, 0), Appetite(0, 500, 0, 0), Appetite(0, 500, 1, 1), Appetite(500, 500, 1, 1) }
			)
			assert.near(math.log(51) / math.log(501), Appetite(50, 500, 0, 0), 1e-9)
		end)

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

		it("vote: with boldness 1 the distance does not count; with 0 the farthest is 0", function()
			assert.same({ 1.5, 1.5, 0, 0.75 }, {
				tactictm.VoteOf(1.5, 1, 1),
				tactictm.VoteOf(1.5, 1, 0),
				tactictm.VoteOf(1.5, 0, 1),
				tactictm.VoteOf(1.5, 0, 0.5),
			})
		end)

		it("the exit makes the boldness again, now; under holdRatio, without the trust (order 102)", function()
			local controlam, TEAM = world.ai.controlam, SgoTeam.TEAM
			local LINE, ratio = { count = 0, MEMBERS = {}, foeKilled = 0, foeLost = 900 }, 0.5
			controlam.LocalRatio = function()
				return ratio, 0, 100
			end
			local T = { x = 600, z = 600, trust = 0 }
			assert.is_false(tactictm:targetLost(LINE, T)) -- the metal lost here says nothing of the target
			assert.equal(world.frame, controlam:BoldOf(TEAM).frame)
			ratio = 0.49
			assert.is_true(tactictm:targetLost(LINE, T))
			assert.equal(0.49, T.targetRatio)
		end)

		describe("at the line", function()
			local LINE, estimate
			before_each(function()
				LINE = { x = 400, z = 400, force = 300, MEMBERS = {}, count = 0, hitFrame = 0, hitRange = 0 }
				estimate = 2
				M.militarytm.Estimate = function(self)
					self.FIGHT = self.FIGHT or world.env.ControlAM.NewFight()
					self.FIGHT.radius, self.FIGHT.ours, self.FIGHT.enemy = 0, 300, 300 / estimate
					return estimate
				end
				LINE.foeKilled, LINE.foeLost = 0, 0
				world.ai.controlam.LocalRatio = function()
					return estimate, 300, 300 / estimate
				end
				M.militarytm.layerAt = function()
					return "G"
				end
				world.ai.builderstm.LIST = { { isCommander = true, ready = true } } -- who takes a spot
			end)

			it(
				"trust (order 71): seen now 1; never seen 0; seen 300 s ago at 600 s, 0.5 (the estimate over it)",
				function()
					spot(5, 600, 600)
					tactictm:pushCandidates()
					local T = tactictm.PUSH_TARGET_AT[cell(3, 3)]
					world.frame = 600 * 30
					world.ages[T.i] = 300 * 30 -- frames
					tactictm:pushSuccess(LINE, T)
					assert.near(0.5, T.trust, 1e-9)
					assert.near(1, T.success, 1e-9)
					world.ages[T.i] = 600 * 30 -- never seen
					tactictm:pushSuccess(LINE, T)
					assert.same({ 0, 0 }, { T.trust, T.success })
					world.covered = { [T.i] = true } -- in our sight now
					tactictm:pushSuccess(LINE, T)
					assert.same({ 1, 2 }, { T.trust, T.success })
				end
			)

			it(
				"trust (order 73): the closest enemy army takes 300 s to come, the cell seen 300 s ago at 600 s",
				function()
					spot(5, 600, 600)
					tactictm:pushCandidates()
					local T = tactictm.PUSH_TARGET_AT[cell(3, 3)]
					local x, z = centre(4, 3)
					world.blobs.G[1] = M.newBlob(40, x, z, 10) -- far from the cell: not in the estimate
					local distance = math.sqrt((x - 600) ^ 2 + (z - 600) ^ 2)
					world.ai.enemyam.Speed = function()
						return distance / 300
					end
					world.frame = 600 * 30
					world.ages[T.i] = 300 * 30 -- frames
					tactictm:pushSuccess(LINE, T)
					assert.near(0.25, T.trust, 1e-9)
					assert.near(300, T.arrival, 1e-6)
				end
			)

			it("the enemy armies closer to the cell than ours, out of its fight, are in its estimate", function()
				world.blobs.G[1] = M.newBlob(40, 700, 700, 150) -- closer to 600, 600 than the line
				world.blobs.G[2] = M.newBlob(41, 100, 100, 1000) -- farther
				local value, enemy = tactictm:pushEstimate(LINE, 600, 600)
				assert.same({ 1, 300 }, { value, enemy })
			end)

			-- order 109 (pandaro)
			it("a place covered by a finished tower of ours is no target, till an enemy is known in it", function()
				spot(5, 600, 600)
				local tower ---@type string?
				world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
				world.ai.alliesam.TeamCovers = function(_, _, _, _, _, finished)
					return tower == "finished" or tower == "building" and not finished
				end
				local function target() -- why the candidate is not tried, and the target chosen
					local _, best = tactictm:pushVote(LINE)
					return tactictm.PUSH_TARGET_AT[cell(3, 3)].why or "-", best ~= nil
				end
				assert.same({ "-", true }, { target() })
				tower = "building"
				assert.same({ "-", true }, { target() })
				tower = "finished"
				assert.same({ "held", false }, { target() })
				local ENEMY = enemy("armpw", 3, 3) -- a unit of the army: no candidate by itself
				assert.same({ "-", true }, { target() })
				ENEMY.INDEX = cell(1, 1)
				assert.same({ "held", false }, { target() })
				ENEMY.INDEX, ENEMY.UNIT = cell(3, 3), world.DEFS[world.ids.armfig] -- a plane does not hold a place
				assert.same({ "held", false }, { target() })
				building("armmex", 3, 3)
				assert.same({ "-", true }, { target() })
			end)

			it("the target: the best vote tried; the closest of two free spots", function()
				spot(5, 600, 600)
				spot(6, 900, 700)
				local count, T = tactictm:pushVote(LINE)
				assert.same({ 2, cell(3, 3) }, { count, T.i })
				assert.same({ cell(3, 3), cell(4, 3) }, { tactictm.PUSH_TARGETS[1].i, tactictm.PUSH_TARGETS[2].i })
			end)

			it(
				"an enemy building known does not expire (order 95): trust 1, till it dies; a mobile builder does",
				function()
					local id = building("armfus", 2, 3)
					enemy("armck", 1, 3)
					tactictm:pushCandidates()
					world.frame = 600 * 30
					local BUILT, MOBILE = tactictm.PUSH_TARGET_AT[cell(2, 3)], tactictm.PUSH_TARGET_AT[cell(1, 3)]
					world.ages[cell(2, 3)], world.ages[cell(1, 3)] = 600 * 30, 300 * 30
					tactictm:pushSuccess(LINE, BUILT)
					tactictm:pushSuccess(LINE, MOBILE)
					assert.same({ 1, 2, 0.5, 1 }, { BUILT.trust, BUILT.success, MOBILE.trust, MOBILE.success })
					assert.equal(cell(2, 3), select(2, tactictm:pushVote(LINE)).i)
					world.statics[id] = nil -- dead: its wreck expires as before
					world.wrecks = { [cell(2, 3)] = { 0, 120 } }
					tactictm:pushCandidates()
					tactictm:pushSuccess(LINE, tactictm.PUSH_TARGET_AT[cell(2, 3)])
					assert.equal(0, tactictm.PUSH_TARGET_AT[cell(2, 3)].trust)
				end
			)

			it("over 1 only, under an enemy tower too (order 95); where it builds a builder of the push", function()
				spot(5, 600, 600)
				estimate = 1
				local count, T, why = tactictm:pushVote(LINE)
				assert.same({ 1, nil, "estimate" }, { count, T, why })
				assert.equal("defended", tactictm.PUSH_TARGETS[1].why) -- order 69, pushall
				estimate = 1.2
				world.ai.enemyam.ThreatParts = function()
					return 100, 0
				end
				assert.is_not_nil(select(2, tactictm:pushVote(LINE)))
				assert.is_nil(tactictm.PUSH_TARGETS[1].why)
				world.ai.builderstm.LIST = {}
				assert.same({ 1, nil, "nobuilder" }, { tactictm:pushVote(LINE) })
				assert.equal("nobuilder", tactictm.PUSH_TARGETS[1].why)
				building("armfus", 2, 3) -- destroyed, with no builder: tried
				assert.equal(cell(2, 3), select(2, tactictm:pushVote(LINE)).i)
			end)
		end)
	end)

	-- the push ends when its target is done (4, TacticTM:pushFinished)
	describe("the end (4)", function()
		local function target(X, Z) -- a target in the cell with nothing to build
			local x, z = centre(X, Z)
			local T = M.spotTarget(0, x, z)
			T.spotCount, T.mex = 0, 0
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

		it("the wrecks of the cell: done when none is left", function()
			local T = target(1, 3)
			world.wrecks = { [cell(1, 3)] = { 0, 120 } }
			assert.is_false(tactictm:pushFinished(T))
			world.wrecks = {}
			assert.is_true(tactictm:pushFinished(T))
		end)
	end)
end)
