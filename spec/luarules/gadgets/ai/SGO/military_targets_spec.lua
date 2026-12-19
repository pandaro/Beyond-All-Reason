---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- military_targets.lua (order 67): the pushes vote their target. A map of 4 x 3 cells; our base at 300, 300, the line
-- at z 512: the row 3 (centres at z 640) is past it
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO military_targets", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, buildingstm, builderstm ---@type table, table, table, table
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
		for n = 1, militarytm:pushCandidates() do
			local T = militarytm.PUSH_TARGETS[n]
			OUT[T.i] = militarytm.KindOf(T)
		end
		return OUT
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		buildingstm, builderstm = world.ai.buildingstm, world.ai.builderstm
		builderstm.FACTION = { builder = "armck" }
		SPOTS = {}
		PUSHABLE = {}
		buildingstm.BaseCentre = function()
			return 300, 300
		end
		buildingstm.Passed = function(_, _, z)
			return z < 512
		end
		buildingstm.InLane = function()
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
		builderstm.BREACH_X, builderstm.BREACH_Z, builderstm.breachCount = {}, {}, 0
		builderstm.CHOKE_X, builderstm.CHOKE_Z, builderstm.CHOKE_W, builderstm.chokeCount = {}, {}, {}, 0
		builderstm.openBreach = function(self)
			return self.breachCount
		end
		builderstm.laneChokes = function() end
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
			local T = militarytm.PUSH_TARGET_AT[cell(3, 3)]
			assert.same({ 600, 600, 1, 5 }, { T.x, T.z, T.spotCount, T.SPOTS[1] })
			assert.is_true(militarytm.TargetBuilds(T))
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
			local T = militarytm.PUSH_TARGET_AT[cell(2, 3)]
			assert.same({ 2, 1, false }, { T.eco + T.tower, T.tower, militarytm.TargetBuilds(T) })
			assert.same({ centre(2, 3) }, { T.x, T.z })
		end)

		it("the open breach, an open choke (its neck the point), the wrecks", function()
			builderstm.BREACH_X[1], builderstm.BREACH_Z[1], builderstm.breachCount = centre(2, 3)
			builderstm.breachCount = 1
			builderstm.CHOKE_X[1], builderstm.CHOKE_Z[1], builderstm.CHOKE_W[1], builderstm.chokeCount = 800, 700, 300, 1
			world.wrecks = { [cell(1, 3)] = { 0, 120 } }
			local OUT = candidates()
			assert.same({ [cell(2, 3)] = "breach", [cell(4, 3)] = "choke", [cell(1, 3)] = "wreck" }, OUT)
			local T = militarytm.PUSH_TARGET_AT[cell(4, 3)]
			assert.same({ 800, 700, 300 }, { T.x, T.z, T.chokeWidth })
			assert.is_true(militarytm.TargetBuilds(T))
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
			assert.equal(0, militarytm:pushCandidates())
		end)
	end)

	describe("the material (2)", function()
		local function def(name, FIELDS) -- the fields of the game on the unit of the world
			local UNIT = world.DEFS[world.ids[name]]
			for field, value in pairs(FIELDS) do
				UNIT[field] = value
			end
			return UNIT
		end

		before_each(function()
			def("armck", { buildSpeed = 80, techLevel = 1 })
			def("armalab", { techLevel = 2 })
			def("armack", { buildSpeed = 210, techLevel = 2 })
			def("armfus", { energyMake = 750, buildTime = 54000, techLevel = 2 })
			def("armmex", { metalCost = 50, extractsMetal = 0.001, buildTime = 1800 })
			def("armrad", { metalCost = 60, radarDistance = 2100, buildTime = 1140 })
		end)

		it("an armfus 3350 + 750 / 65 * 54000 / 210, about 6317; an armmex 50 + its extraction * 1800 / 80", function()
			local FUS, MEX = world.DEFS[world.ids.armfus], world.DEFS[world.ids.armmex]
			assert.near(6317.03, militarytm.BuildingValue(FUS, 0, 210), 0.01)
			assert.near(50 + 2 * 1800 / 80, militarytm.BuildingValue(MEX, 2000, 80), 1e-9)
			assert.same({ 210, 80 }, { militarytm:enemyBuildPower(FUS), militarytm:enemyBuildPower(MEX) })
		end)

		it("an armrad 60 + 2100 * 0.01; a jammer its jamming range * 0.02", function()
			assert.near(81, militarytm.BuildingValue(world.DEFS[world.ids.armrad], 0, 80), 1e-9)
			local JAMMER = { metalCost = 100, radarDistanceJam = 500, isImmobile = true }
			assert.near(110, militarytm.BuildingValue(JAMMER, 0, 80), 1e-9)
		end)

		it("an enemy builder: (metal + build power) * 0.75 of level 1, * 0.5 of level 2, * 1 a commander", function()
			assert.near((110 + 80) * 0.75, militarytm.BuilderValue(world.DEFS[world.ids.armck]), 1e-9)
			assert.near((470 + 210) * 0.5, militarytm.BuilderValue(world.DEFS[world.ids.armack]), 1e-9)
			assert.near(1300, militarytm.BuilderValue({ category = "commander", metalCost = 1000, buildSpeed = 300 }), 1e-9)
		end)

		it("a cell sums all: a fusion and its wrecks; a free spot as our extractor with our builder", function()
			building("armfus", 2, 3)
			world.wrecks = { [cell(2, 3)] = { 100, 20 } }
			builderstm.FACTION = { builder = "armck", mex = "armmex" }
			spot(5, 600, 600)
			buildingstm.SPOTS[5].metal = 2000
			militarytm:pushCandidates()
			assert.near(6317.03 + 120, militarytm.PUSH_TARGET_AT[cell(2, 3)].material, 0.01)
			assert.near(95, militarytm.PUSH_TARGET_AT[cell(3, 3)].material, 1e-9)
		end)
	end)
end)
