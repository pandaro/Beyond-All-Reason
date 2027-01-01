---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, ALLY = SgoAlly.ENEMY_TEAM, SgoAlly.ALLY
local SIDE = 20 -- 20 x 20 cells
local ROUND = 20
local OURS, ALLIED = 1, 2 -- the teams of the alliance: the second is of SGO only in some tests

describe("SGO EcoAM", function()
	local ecoam ---@type table
	local signalsam ---@type table the real one, that EcoAM tells the teams that go away
	local enemyam ---@type table
	local world ---@type table

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	-- the world before EcoAM: no spots, the enemy starts in 1, 1
	before_each(function()
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM", SIDE, SIDE)
		world.env.Game.extractorRadius = 120 -- of the maps of the series
		local ally = world.ally
		ally.mapgm.SPOT_GROUPS = {}
		ally.mapgm.RESOURCES = world.grid:NewLayer(function(CELL)
			CELL.METALS, CELL.GEOS = {}, {}
		end)
		ally.alliesam = SgoAlly.register(world, { OURS, ALLIED })
		world.starts[ENEMY] = world.grid.CELLS[cell(1, 1)].POS
	end)

	local function start(teamId, X, Z)
		world.starts[teamId] = world.grid.CELLS[cell(X, Z)].POS
	end

	local function load() -- EcoAM, on the world as it is
		ecoam, signalsam = SgoAlly.add(world, "eco_am", "EcoAM"), world.ally.signalsam
	end

	local function turns(count)
		for _ = 1, count do
			world:turn(ecoam)
		end
	end

	local function round()
		turns(ROUND)
	end

	describe("the wrecks", function()
		local i ---@type integer

		local function wreck(featureID, metal, rez, defId)
			local POS = world.grid.CELLS[i].POS
			world.features[featureID] = { defId = defId or 1, metal = metal, x = POS.x, z = POS.z, rez = rez }
		end

		local function gone(featureID)
			world.features[featureID] = nil
			ecoam:FeatureDestroyed(featureID, 0)
		end

		before_each(function()
			i = cell(3, 4)
			wreck(11, 100, "armpw")
			wreck(12, 40, "")
			wreck(13, 500, "", 2) -- a rock
			load()
			assert.same({ 0, 0 }, { ecoam:WreckMetal() })
			turns(1)
		end)

		it("are the metal of the wrecks of units by cell, resurrectable or not: no rock", function()
			assert.same({ 100, 40 }, { ecoam:WreckMetal() })
			assert.same({ 100, 40 }, { ecoam:Wrecks(i) })
			assert.same({ 0, 0 }, { ecoam:Wrecks(cell(1, 1)) })
			assert.same({ 500, 0 }, { ecoam:Ground(i) })
		end)

		it("one born counts at the next turn, gone its cell is as before (order 153)", function()
			wreck(14, 70.5, "armpw")
			ecoam:FeatureCreated(14, 0)
			assert.same({ 100, 40 }, { ecoam:Wrecks(i) })
			turns(1)
			assert.same({ 171, 40 }, { ecoam:Wrecks(i) })
			gone(14) -- resurrected
			assert.same({ 100, 40 }, { ecoam:Wrecks(i) })
			assert.same({ 100, 40 }, { ecoam:WreckMetal() })
		end)

		it("one turned to a heap goes from a layer to the other (order 153)", function()
			gone(11)
			wreck(15, 60, "")
			ecoam:FeatureCreated(15, 0)
			assert.same({ 0, 40 }, { ecoam:Wrecks(i) })
			turns(1)
			assert.same({ 0, 100 }, { ecoam:Wrecks(i) })
		end)
	end)

	-- order 153 (pandaro): the map read once, then only the events
	describe("the ground", function()
		local A, B ---@type integer, integer two cells

		local function object(featureID, i, metal, energy, defId)
			local POS = world.grid.CELLS[i].POS
			world.features[featureID] =
				{ defId = defId or 2, metal = metal, energy = energy, x = POS.x, z = POS.z, rez = "" }
		end

		local function born(...)
			object(...)
			ecoam:FeatureCreated((...), 0)
		end

		local function gone(featureID)
			world.features[featureID] = nil
			ecoam:FeatureDestroyed(featureID, 0)
		end

		local function ground() -- of A, of B, of the map
			local metal, energy = ecoam:Ground(A)
			local otherMetal, otherEnergy = ecoam:Ground(B)
			return { metal, energy, otherMetal, otherEnergy, ecoam:GroundSum() }
		end

		before_each(function()
			A, B = cell(3, 4), cell(7, 2)
			object(21, A, 10.4, 0) -- a rock, counted in whole numbers
			object(22, A, 0, 250) -- a tree
			object(23, B, 30, 5)
			object(24, B, 0, 0)
			object(25, B, 90, 0, 1) -- a wreck
			load()
			world.env.Spring.GetAllFeatures = function()
				error("the whole map again")
			end
		end)

		it("is read at the first turn; one gone takes from its cell what was counted for it", function()
			assert.same({ 0, 0, 0, 0, 0, 0 }, ground())
			turns(1)
			assert.same({ 11, 250, 30, 5, 41, 255 }, ground())
			world.features[21].metal = 2 -- half reclaimed
			gone(21)
			assert.same({ 0, 250, 30, 5, 30, 255 }, ground())
			gone(22)
			gone(23)
			assert.same({ 0, 0, 0, 0, 0, 0 }, ground())
			turns(3)
			assert.same({ 0, 0, 0, 0, 0, 0 }, ground())
		end)

		it("one born counts at the next turn, with what it holds then", function()
			turns(1)
			born(31, A, 0, 100)
			born(32, A, 50, 0)
			born(33, B, 7, 7)
			world.features[32].metal = 0 -- the game empties it
			gone(33) -- in the same turn
			assert.same({ 11, 250, 30, 5, 41, 255 }, ground())
			turns(1)
			assert.same({ 11, 350, 30, 5, 41, 355 }, ground())
			turns(1)
			gone(32)
			assert.same({ 11, 350, 30, 5, 41, 355 }, ground())
		end)

		it("one never counted gone is nothing, before the first turn too", function()
			gone(99)
			object(41, A, 1, 1)
			ecoam:FeatureCreated(41, 0) -- born before the map is read: once
			turns(1)
			assert.same({ 12, 251, 30, 5, 42, 256 }, ground())
			gone(24)
			gone(98)
			gone(25) -- a wreck
			assert.same({ 12, 251, 30, 5, 42, 256 }, ground())
		end)

		it("the black box has how many were read, and the time", function()
			world.env.DebugGM.BLACKBOX = true
			world.env.Spring.GetTimerMicros = function()
				return 0
			end
			world.env.Spring.DiffTimers = function()
				return 1.5
			end
			start(OURS, 10, 10)
			turns(2)
			assert.matches(" ground read=5 kept=4 ms=1.50$", table.concat(world.echoes, "\n"))
		end)
	end)

	it("is an ally module named ecoam", function()
		load()
		assert.same({ "EcoAM", "ecoam", "ally" }, { ecoam:Name(), ecoam:internalName(), ecoam:Scope() })
	end)

	it("does a step every Schedule.STEP frames, whatever the period of its turns", function()
		load()
		assert.equal(57, world.env.Schedule.STEP) -- a turn of the 8v8 before the calendar
		local stepsAt = SgoAlly.stepsAt
		assert.same({ 1, 1, 1 }, stepsAt(world, ecoam, { 0, 57, 114 })) -- the 8v8 before the calendar: as then
		assert.same({ 0, 0, 0, 1, 0, 0, 0, 1 }, stepsAt(world, ecoam, { 129, 144, 159, 174, 189, 204, 219, 234 }))
		assert.same({ 2, 3, 3 }, stepsAt(world, ecoam, { 384, 534, 684 })) -- every 150 frames
	end)

	it("knows nothing of a team that is not of SGO, or before its first turn", function()
		start(OURS, 10, 10)
		start(ALLIED, 12, 12)
		load()
		assert.same({}, ecoam.TEAM_LIST)
		round()
		assert.same({ OURS }, { ecoam.TEAM_LIST[1].id, ecoam.TEAM_LIST[2] })
		assert.is_nil(ecoam.TEAMS[ALLIED])
	end)

	it("has no layouts: no cell is of a team but the ones it took", function()
		start(OURS, 10, 10)
		load()
		round()
		round()
		assert.is_nil(ecoam.Nuclei)
		assert.is_nil(ecoam.CellRole)
		for i = 1, world.grid.gridArea do
			assert.is_nil(signalsam:Owner(i))
		end
		signalsam:Claim(cell(10, 10), OURS, "fusion")
		round()
		local owned = 0
		for i = 1, world.grid.gridArea do
			owned = owned + (signalsam:Owner(i) and 1 or 0)
		end
		assert.same({ 1, OURS }, { owned, signalsam:Owner(cell(10, 10)) })
	end)

	describe("the cells taken", function()
		it("are of the team for good", function()
			start(OURS, 10, 10)
			load()
			signalsam:Claim(cell(10, 10), OURS, "solar")
			signalsam:Claim(cell(12, 10), ALLIED, "lab")
			round()
			assert.same({ OURS, ALLIED }, { signalsam:Owner(cell(10, 10)), signalsam:Owner(cell(12, 10)) })
		end)

		it("go away with their team", function()
			world.ally.AIs[2] = { id = ALLIED }
			start(OURS, 10, 10)
			start(ALLIED, 14, 10)
			load()
			signalsam:Claim(cell(3, 3), ALLIED, "lab")
			round()
			table.remove(world.ally.AIs, 2)
			round()
			assert.is_nil(signalsam:Owner(cell(3, 3)))
		end)
	end)

	it("a dead team of ours is no more in the list, its cells are free, and its own again with it alive", function()
		start(OURS, 10, 10)
		load()
		signalsam:Claim(cell(3, 3), OURS, "lab")
		round()
		assert.equal(1, #ecoam.TEAM_LIST)
		world.ally.alliesam.DEAD[OURS] = true
		round()
		assert.same({}, ecoam.TEAM_LIST)
		assert.is_nil(signalsam:Owner(cell(3, 3)))
		world.ally.alliesam.DEAD[OURS] = nil -- a unit again
		round()
		assert.equal(1, #ecoam.TEAM_LIST)
		assert.equal(OURS, signalsam:Owner(cell(3, 3)))
	end)

	describe("the anchor", function()
		before_each(function()
			start(OURS, 10, 10)
		end)

		it("is the start, and the first lab when there is one", function()
			load()
			round()
			assert.equal(cell(10, 10), ecoam.TEAMS[OURS].ANCHOR)
			world:place(30, "lab", OURS, cell(10, 12))
			round()
			assert.equal(cell(10, 12), ecoam.TEAMS[OURS].ANCHOR)
		end)

		it("is a lab that is being built too, and it goes back if it is never finished", function()
			world:place(30, "lab", OURS, cell(10, 12)).nanoframe = true
			load()
			round()
			assert.equal(cell(10, 12), ecoam.TEAMS[OURS].ANCHOR)
			world.units[30] = nil
			round()
			assert.equal(cell(10, 10), ecoam.TEAMS[OURS].ANCHOR)
		end)

		it("does not change when the lab dies, and moves with another lab", function()
			world:place(30, "lab", OURS, cell(10, 12))
			world:place(31, "lab", OURS, cell(4, 4))
			load()
			round()
			assert.equal(cell(10, 12), ecoam.TEAMS[OURS].ANCHOR)
			world.units[31] = nil
			world.units[30] = nil
			round()
			assert.equal(cell(10, 12), ecoam.TEAMS[OURS].ANCHOR)
			world:place(40, "lab", OURS, cell(15, 12))
			round()
			assert.equal(cell(15, 12), ecoam.TEAMS[OURS].ANCHOR)
		end)

		it("stays in the first lab, whatever the ID of the next ones", function()
			world:place(30, "lab", OURS, cell(10, 12))
			load()
			round()
			world:place(20, "lab", OURS, cell(4, 4))
			round()
			assert.equal(cell(10, 12), ecoam.TEAMS[OURS].ANCHOR)
		end)

		it("is never the lab of another team, nor a dead one", function()
			world:place(30, "lab", ALLIED, cell(10, 12))
			world:place(31, "lab", OURS, cell(10, 14))
			load()
			round()
			assert.equal(cell(10, 14), ecoam.TEAMS[OURS].ANCHOR)
			world:place(32, "lab", OURS, cell(12, 14))
			world.units[31].team = ALLIED
			round()
			assert.equal(cell(12, 14), ecoam.TEAMS[OURS].ANCHOR)
			world:place(33, "lab", OURS, cell(13, 14))
			world.units[32].dead = true
			round()
			assert.equal(cell(13, 14), ecoam.TEAMS[OURS].ANCHOR)
		end)

		it("is where the commander was, when the start is not in the map", function()
			world.starts[OURS] = { x = -100, z = -100 }
			world:place(30, "commander", OURS, cell(6, 6))
			load()
			round()
			assert.equal(cell(6, 6), ecoam.TEAMS[OURS].ANCHOR)
			world:place(30, "commander", OURS, cell(9, 9))
			round()
			assert.equal(cell(6, 6), ecoam.TEAMS[OURS].ANCHOR)
		end)
	end)

	describe("the spots", function()
		-- a group of metal spots at X, Z of every place, as MapGM makes them; the last one is geo if asked
		local function group(places, geo)
			local mapgm = world.ally.mapgm
			local GROUP = { CELLS = {}, SPOTS = {}, POS = { x = 0, z = 0 } }
			for n, place in ipairs(places) do
				local i = cell(place[1], place[2])
				local POS = world.grid.CELLS[i].POS
				local spot = { x = POS.x, z = POS.z }
				GROUP.SPOTS[n], GROUP.CELLS[n] = spot, i
				GROUP.POS.x, GROUP.POS.z = GROUP.POS.x + POS.x / #places, GROUP.POS.z + POS.z / #places
				local CELL = mapgm.RESOURCES:Get(i)
				mapgm.RESOURCES:Mark(i)
				table.insert(geo and n == #places and CELL.GEOS or CELL.METALS, spot)
			end
			mapgm.SPOT_GROUPS[#mapgm.SPOT_GROUPS + 1] = GROUP
			return GROUP
		end

		local function look()
			load()
			turns(2)
		end

		local function states(GROUP)
			local list = {}
			for n, spot in ipairs(GROUP.SPOTS) do
				list[n] = ecoam:SpotState(spot)
			end
			return list
		end

		it("are by who has an extractor there", function()
			start(OURS, 4, 10)
			local GROUP = group({ { 2, 2 }, { 3, 2 }, { 4, 2 }, { 5, 2 }, { 6, 2 } }, true)
			local other = group({ { 10, 2 } })
			world:place(30, "mex", OURS, cell(2, 2))
			world:place(31, "mex", ALLIED, cell(3, 2))
			world:place(32, "mex", ENEMY, cell(4, 2))
			enemyam:UnitEnteredLos(32, ENEMY, ALLY, world.ids.mex)
			world:place(33, "mex", ENEMY, cell(5, 2)) -- not seen
			world:place(34, "geo", OURS, cell(6, 2))
			world:place(35, "turret", OURS, cell(10, 2))
			look()
			assert.same({ "ours", "ally", "enemy", "free", "ours" }, states(GROUP))
			assert.same({ "free" }, states(other))

			world.units[30] = nil
			world.units[34] = nil
			enemyam:UnitDead(world:engineUnit(32))
			world:place(36, "turret", ENEMY, cell(4, 2))
			enemyam:UnitEnteredLos(36, ENEMY, ALLY, world.ids.turret)
			round()
			assert.same({ "free", "ally", "free", "free", "free" }, states(GROUP))
		end)

		it("take a geothermal of the enemy too, and the extractors of every team of SGO are ours", function()
			world.ally.AIs[2] = { id = ALLIED }
			start(OURS, 4, 10)
			local GROUP = group({ { 2, 2 }, { 3, 2 } }, true)
			world:place(30, "mex", ALLIED, cell(2, 2))
			world:place(31, "geo", ENEMY, cell(3, 2))
			enemyam:UnitEnteredLos(31, ENEMY, ALLY, world.ids.geo)
			look()
			assert.same({ "ours", "enemy" }, states(GROUP))
		end)

		it("take an extractor within the extractor radius of a spot, the closest, in the next cell too", function()
			start(OURS, 4, 10)
			local GROUP = group({ { 2, 2 }, { 3, 2 }, { 10, 10 } })
			GROUP.SPOTS[1].x = 500 -- the right edge of its cell, 512
			GROUP.SPOTS[2].x = 620
			world:place(30, "mex", OURS, cell(3, 2)).x = 540
			look()
			assert.same({ "ours", "free", "free" }, states(GROUP))

			world.units[30].x = 561
			round()
			assert.same({ "free", "ours", "free" }, states(GROUP))

			local mex = world:place(30, "mex", OURS, cell(10, 10))
			mex.x = mex.x + 120 -- the extractor radius of the map
			round()
			assert.same({ "free", "free", "ours" }, states(GROUP))
			mex.x = mex.x + 1
			round()
			assert.same({ "free", "free", "free" }, states(GROUP))
			mex.x = -50
			round()
			assert.same({ "free", "free", "free" }, states(GROUP))
		end)

		it("are the ones of the groups of MapGM on a metal map too (a cell each)", function()
			world.ally.mapgm.metalMap = true
			start(OURS, 10, 10)
			local GROUP = group({ { 2, 2 } })
			world:place(30, "mex", OURS, cell(2, 2))
			look()
			assert.same({ 1, "ours" }, { #ecoam.SPOTS, ecoam:SpotState(GROUP.SPOTS[1]) })
		end)

		it("are free when they are of no group", function()
			start(OURS, 4, 10)
			group({ { 2, 2 } })
			look()
			assert.equal("free", ecoam:SpotState({ x = 1, z = 1 }))
		end)
	end)

	-- order 95, 29c: of the teams of the alliance and of the enemy seen, for the team that asks
	describe("a place, for a team", function()
		before_each(function()
			load()
			world.ids.wide = #world.DEFS + 1 -- 6 squares by 2
			world.DEFS[world.ids.wide] = { name = "wide", defId = world.ids.wide, xsize = 6, zsize = 2 }
			world.env.VFS.Include("luarules/gadgets/ai/SGO/places_gm.lua")
			world.ally.placesgm = { HALF = {}, ai = world.ally, HalfOf = world.env.PlacesGM.HalfOf }
			world.env.VFS.Include("luarules/gadgets/ai/SGO/allies_am.lua")
			local AlliesAM = world.env.AlliesAM
			local alliesam = { ai = world.ally, AT = {}, PROMISES = {}, PROMISE_OF = {} }
			for _, name in ipairs({ "BuildingOn", "PromiseOn", "Promise", "Unpromise", "overlapping" }) do
				alliesam[name] = AlliesAM[name]
			end
			world.ally.alliesam = alliesam
		end)

		local function building(team, name, x, z) -- of the alliance, 4 squares by 4
			local i = world.grid:RawPosToIndex(x, z)
			local UNIT = world.DEFS[world.ids[name]]
			world.ally.alliesam.AT[i] = { { team = team, UNIT = UNIT, x = x, z = z, halfX = 16, halfZ = 16 } }
		end

		it("is taken by a building of an ally, or of the enemy seen; one of its own is not here", function()
			assert.is_nil(ecoam:TakenBy(OURS, 600, 400))
			building(ALLIED, "mex", 600, 400)
			assert.same({ "mex", "ally" }, { ecoam:TakenBy(OURS, 610, 400) })
			assert.is_nil(ecoam:TakenBy(OURS, 616, 400))
			assert.is_nil(ecoam:TakenBy(ALLIED, 610, 400))
			local POS = world.grid.CELLS[cell(6, 6)].POS
			world.DEFS[world.ids.mex].xsize, world.DEFS[world.ids.mex].zsize = 4, 4
			world:place(32, "mex", ENEMY, cell(6, 6))
			assert.is_nil(ecoam:TakenBy(OURS, POS.x, POS.z)) -- not seen
			enemyam:UnitEnteredLos(32, ENEMY, ALLY, world.ids.mex)
			assert.same({ "mex", "enemy" }, { ecoam:TakenBy(OURS, POS.x, POS.z) })
			assert.is_true(ecoam:SpotTaken(OURS, { speed = 30 }, 0, 0, POS, 0))
		end)

		it("is asked for the footprint of a building, as it faces", function()
			building(ALLIED, "mex", 600, 400)
			assert.equal("mex", (ecoam:TakenBy(OURS, 639, 400, world.ids.wide, 0))) -- half 24 on x
			assert.is_nil(ecoam:TakenBy(OURS, 639, 400, world.ids.wide, 1)) -- half 8
			assert.equal("mex", (ecoam:TakenBy(OURS, 600, 439, world.ids.wide, 1)))
		end)

		it("is promised first to a builder of another team that arrives no later", function()
			local spot, UNIT = { x = 600, z = 400 }, { speed = 30 }
			local function first(arrive, team, TYPE)
				world.ally.alliesam:Promise(team, 50, spot.x, spot.z, 16, 16, arrive)
				local answer = ecoam:PromisedFirst(OURS, TYPE or UNIT, 300, 400, spot, 100)
				assert.equal(answer, ecoam:SpotTaken(OURS, TYPE or UNIT, 300, 400, spot, 100))
				return answer
			end
			assert.is_false(ecoam:PromisedFirst(OURS, UNIT, 300, 400, spot, 100))
			assert.is_true(first(399, ALLIED)) -- we arrive at 100 + 300 / 30 * 30
			assert.is_true(first(400, ALLIED))
			assert.is_false(first(401, ALLIED))
			assert.is_false(first(399, OURS))
			local still = { speed = 0 } -- of the frame of now
			assert.is_true(first(100, ALLIED, still))
			assert.is_false(first(101, ALLIED, still))
		end)
	end)

	it("the work near a unit: it stands still, with wrecks in its cell or another one of its team wounded", function()
		local POS = world.grid.CELLS[cell(6, 6)].POS
		local x, z = POS.x, POS.z
		local rez = world:place(40, "armck", OURS, cell(6, 6))
		load()
		local function near()
			return ecoam:WorkNear(OURS, 40, { buildDistance = 100 }, x, z)
		end
		assert.is_false(near())
		rez.health = 40 -- it cannot repair itself
		assert.is_false(near())
		local other = world:place(41, "tank", ALLIED, cell(6, 6))
		other.x, other.health = x + 100, 40
		assert.is_false(near()) -- of another team
		other.team = OURS
		assert.is_true(near())
		rez.cmd = 16 -- it has an order
		assert.is_false(near())
		rez.cmd, other.x = nil, x + 101 -- out of its reach
		assert.is_false(near())
		world.features[11] = { defId = 1, metal = 100, x = x, z = z, rez = "" }
		ecoam:FeatureCreated(11, 0)
		turns(1)
		assert.is_true(near())
		rez.cmd = 16
		assert.is_false(near())
	end)

	it("the work near a unit: one of ours under way only for who can assist (order 125)", function()
		local POS = world.grid.CELLS[cell(6, 6)].POS
		world:place(40, "armck", OURS, cell(6, 6))
		local site = world:place(41, "tank", OURS, cell(6, 6))
		site.health, site.nanoframe = 40, true
		load()
		local function near(canAssist)
			return ecoam:WorkNear(OURS, 40, { buildDistance = 100, canAssist = canAssist }, POS.x, POS.z)
		end
		assert.same({ true, false }, { near(true), near(false) })
		site.nanoframe = nil -- finished, wounded
		assert.is_true(near(false))
	end)

	it("looks at the teams and the spots once a round", function()
		start(OURS, 10, 10)
		world.ally.mapgm.SPOT_GROUPS = { { CELLS = { cell(2, 2) }, SPOTS = { { x = 384, z = 384 } } } }
		load()
		local calls = {}
		for _, name in ipairs({ "lookTeams", "lookSpots" }) do
			local method = ecoam[name]
			calls[name] = 0
			ecoam[name] = function(...)
				calls[name] = calls[name] + 1
				return method(...)
			end
		end
		round()
		round()
		assert.same({ lookTeams = 2, lookSpots = 2 }, calls)
	end)

	it("draws only when asked: the cells taken with their role and team, and the spots with who has them", function()
		start(OURS, 10, 10)
		world.ally.mapgm.SPOT_GROUPS = {
			{ CELLS = { cell(2, 2) }, SPOTS = { { x = 384, z = 384 } } },
			{ CELLS = { cell(4, 2) }, SPOTS = { { x = 896, z = 384 } } },
		}
		load()
		signalsam:Claim(cell(10, 10), OURS, "solar")
		signalsam:Claim(cell(10, 11), OURS, "lab")
		round()
		assert.same({}, world.drawings)

		ecoam.drawDebug = true
		round()
		local labels = {}
		for _, drawing in ipairs(world.drawings) do
			if drawing[1] == "DrawRectangle" then
				labels[drawing[5]] = (labels[drawing[5]] or 0) + 1
				assert.equal(6, drawing[7])
			elseif drawing[1] == "DrawPoint" then
				labels[drawing[4]] = (labels[drawing[4]] or 0) + 1
				assert.equal(6, drawing[5])
			end
		end
		assert.same({ "EraseAll", 6 }, world.drawings[1])
		assert.same({ ["solar team 1"] = 1, ["lab team 1"] = 1, free = 2 }, labels)
	end)
end)
