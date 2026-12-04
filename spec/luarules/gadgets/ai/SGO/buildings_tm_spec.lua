---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local TEAM, ENEMY = SgoTeam.TEAM, SgoTeam.ENEMY_TEAM
local FAIL_WAIT = 900

describe("SGO BuildingsTM", function()
	local world ---@type table
	local buildingstm ---@type table
	local ids ---@type table<string, integer>
	local COMMANDER ---@type table the UNIT of the builder that asks

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	-- prepare, optional, changes the world before Init
	local function load(spots, prepare)
		world = SgoTeam.new(spots)
		ids = world.ids
		if prepare then
			prepare(world)
		end
		buildingstm = SgoTeam.load(world)
		COMMANDER = world.ai.armygm.UNITS.armcom
	end

	-- x, z of the places in a row, as pairs
	local function pairsOf(PLACES)
		local list = {}
		for n = 1, #PLACES, 2 do
			list[#list + 1] = { PLACES[n], PLACES[n + 1] }
		end
		return list
	end

	local function overlap(a, b, half)
		return math.abs(a[1] - b[1]) < 2 * half and math.abs(a[2] - b[2]) < 2 * half
	end

	-- a building of the team on x, z, told to BuildingsTM
	local function build(unitID, name, x, z, beingBuilt, teamId)
		local unit = SgoTeam.place(world, unitID, name, 1, x, z, teamId)
		unit.beingBuilt = beingBuilt
		buildingstm:UnitCreated(SgoTeam.engineUnit(world, unitID), ids[name], teamId or TEAM)
		return unit
	end

	describe("the places of a cell", function()
		before_each(function()
			load()
		end)

		it("fill the block of a cell in rows without gaps, inside the corridor", function()
			-- cell 2, 2: the block goes from 288 to 480 on both sides; a solar is 80 wide
			local PLACES = world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2))
			assert.are.same({ { 328, 328 }, { 408, 328 }, { 328, 408 }, { 408, 408 } }, pairsOf(PLACES))
		end)

		it("of a lab start from the south row, its door on the corridor", function()
			local PLACES = world.ai.placesgm:Places("lab", ids.armlab, cell(2, 2))
			assert.are.same({ { 432, 432 }, { 336, 432 }, { 432, 336 }, { 336, 336 } }, pairsOf(PLACES))
		end)

		it("skip the centres where the terrain says no, and still fill the row after them", function()
			load(nil, function()
				world.badSites["328 328"] = true
			end)
			local PLACES = pairsOf(world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2)))
			assert.are.same({ 344, 328 }, PLACES[1])
			assert.are.same({ 424, 328 }, PLACES[2])
			for n, a in ipairs(PLACES) do
				assert.is_true(a[1] - 40 >= 288 and a[1] + 40 <= 480 and a[2] - 40 >= 288 and a[2] + 40 <= 480)
				for m = n + 1, #PLACES do
					assert.is_false(overlap(a, PLACES[m], 40))
				end
			end
		end)

		it("keep off the metal spots", function()
			load({ { x = 400, y = 10, z = 400 } })
			local PLACES = pairsOf(world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2)))
			assert.are.equal(3, #PLACES)
			for _, a in ipairs(PLACES) do
				assert.is_false(math.abs(a[1] - 400) < 40 + 16 and math.abs(a[2] - 400) < 40 + 16)
			end
		end)

		it("are made in Init of PlacesGM for every cell, once", function()
			local BY_CLASS = world.ai.placesgm.PLACES.solar[world.ai.buildgm:ClassOf(ids.armsolar)]
			for i = 1, world.grid.gridArea do
				assert.is_not_nil(BY_CLASS[i])
			end
			assert.are.equal(BY_CLASS[cell(2, 2)], world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2)))
		end)

		it("are shared by the teams: taking one changes the state of the team, not the list", function()
			local before = #world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2))
			local key = buildingstm:Place("solar", ids.armsolar, 100, COMMANDER)
			assert.is_not_nil(key)
			local CELL = buildingstm.OPEN:Get(math.floor(key / 256))
			assert.are.equal(world.ai.placesgm:Places("solar", ids.armsolar, math.floor(key / 256)), CELL.PLACES)
			assert.are.equal(before, #world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2)))
			assert.are.equal(-100, CELL.STATE[key % 256])
		end)
	end)

	describe("the cells", function()
		before_each(function()
			load()
		end)

		it("of the lab is the one of the T1 nucleus of EcoAM when the lab fits there", function()
			world.nuclei = { { kind = "T1", INDEX = cell(3, 1) } }
			local key = buildingstm:Place("lab", ids.armlab, 100, COMMANDER)
			assert.are.equal(cell(3, 1), math.floor(key / 256))
			assert.are.equal("lab", buildingstm.OPEN:Get(cell(3, 1)).role)
		end)

		it("without a nucleus, the closest to the start", function()
			local key, x, z = buildingstm:Place("lab", ids.armlab, 100, COMMANDER)
			assert.are.equal(cell(2, 2), math.floor(key / 256))
			assert.are.same({ 432, 432 }, { x, z })
		end)

		it("is not one of another team, nor one with threat", function()
			world.owners[cell(2, 2)] = 2
			world.threat[cell(1, 2)] = 5
			local key = buildingstm:Place("solar", ids.armsolar, 100, COMMANDER)
			local i = math.floor(key / 256)
			assert.are_not.equal(cell(2, 2), i)
			assert.are_not.equal(cell(1, 2), i)
		end)

		it("of the solars fill one after the other, the first opened first", function()
			local keys = {}
			for n = 1, 5 do
				keys[n] = buildingstm:Place("solar", ids.armsolar, 100 + n, COMMANDER)
			end
			for n = 1, 4 do
				assert.are.equal(cell(2, 2) * 256 + n, keys[n])
			end
			assert.are_not.equal(cell(2, 2), math.floor(keys[5] / 256))
			assert.are.equal(2, #buildingstm.OPEN.LIST)
		end)
	end)

	describe("a place", function()
		before_each(function()
			load()
		end)

		it("is promised to one builder until it is released", function()
			local first = buildingstm:Place("solar", ids.armsolar, 101, COMMANDER)
			local second = buildingstm:Place("solar", ids.armsolar, 102, COMMANDER)
			assert.are_not.equal(first, second)
			buildingstm:Release(first, 102) -- not its own: nothing changes
			assert.are_not.equal(first, buildingstm:Place("solar", ids.armsolar, 103, COMMANDER))
			buildingstm:Release(first, 101)
			assert.are.equal(first, buildingstm:Place("solar", ids.armsolar, 104, COMMANDER))
		end)

		it("is taken by the building made there, and free when the building dies", function()
			local key, x, z = buildingstm:Place("solar", ids.armsolar, 101, COMMANDER)
			build(500, "armsolar", x, z, true)
			assert.are.same({ 1, 1 }, { buildingstm:Count("solar") })
			buildingstm:Release(key, 101) -- the building is there: the place stays taken
			assert.are_not.equal(key, buildingstm:Place("solar", ids.armsolar, 102, COMMANDER))
			buildingstm:UnitBuilt(SgoTeam.engineUnit(world, 500))
			assert.are.same({ 2, 1 }, { buildingstm:Count("solar") })
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 500))
			assert.are.same({ 1, 1 }, { buildingstm:Count("solar") })
			assert.are.equal(key, buildingstm:Place("solar", ids.armsolar, 103, COMMANDER))
		end)

		it("where the engine says no is not given", function()
			world.blocked = function(_, x, z)
				return x == 328 and z == 328
			end
			local _, x, z = buildingstm:Place("solar", ids.armsolar, 101, COMMANDER)
			assert.are.same({ 408, 328 }, { x, z })
		end)

		it("where an order failed is not given for a while", function()
			local key = buildingstm:Place("solar", ids.armsolar, 101, COMMANDER)
			buildingstm:Release(key, 101)
			buildingstm:Failed(key)
			assert.are_not.equal(key, buildingstm:Place("solar", ids.armsolar, 102, COMMANDER))
			world.frame = FAIL_WAIT
			assert.are.equal(key, buildingstm:Place("solar", ids.armsolar, 103, COMMANDER))
		end)

		-- cell 2, 2 in squares of 16 from 0: the solars take columns and rows 2-6 and 7-11; a builder of 2 squares at
		-- 12-13, 7-8 has an extractor of the enemy above and below and a building in the corridor on its right: the last
		-- solar closes it in on the left
		it("that would close in a unit of ours in the block is skipped", function()
			for n = 1, 3 do
				local _, x, z = buildingstm:Place("solar", ids.armsolar, 100 + n, COMMANDER)
				build(500 + n, "armsolar", x, z)
			end
			build(601, "armmex", 464, 352, false, ENEMY)
			build(602, "armmex", 464, 416, false, ENEMY)
			build(603, "armmex", 496, 384, false, ENEMY)
			SgoTeam.place(world, 700, "armck", 1, 464, 384)
			local key = buildingstm:Place("solar", ids.armsolar, 104, COMMANDER)
			assert.are_not.equal(cell(2, 2), math.floor(key / 256))
			assert.are.equal(1, buildingstm:Stats().skipped)
			assert.is_false(buildingstm:Trapped(464, 384, ids.armck))
			world.units[700] = nil
			assert.are.equal(cell(2, 2) * 256 + 4, buildingstm:Place("solar", ids.armsolar, 105, COMMANDER))
		end)

		it("on a unit of ours that the engine can push out is given", function()
			SgoTeam.place(world, 700, "armck", 1, 330, 330)
			assert.are.equal(cell(2, 2) * 256 + 1, buildingstm:Place("solar", ids.armsolar, 101, COMMANDER))
			assert.are.equal(1, buildingstm:Stats().floods)
		end)

		it("tells a unit closed in by the buildings around it", function()
			build(601, "armmex", 464, 352, false, ENEMY)
			build(602, "armmex", 464, 416, false, ENEMY)
			build(603, "armmex", 496, 384, false, ENEMY)
			build(604, "armmex", 432, 384, false, ENEMY)
			buildingstm:Place("solar", ids.armsolar, 101, COMMANDER) -- opens the cell
			assert.is_true(buildingstm:Trapped(464, 384, ids.armck))
			assert.is_false(buildingstm:Trapped(330, 330, ids.armck))
		end)
	end)

	describe("the extra places", function()
		local BUILDER ---@type table

		before_each(function()
			load()
			BUILDER = world.ai.armygm.UNITS.armck
		end)

		-- the half sides of the footprint of a unit, in elmos
		local function half(name)
			return world.DEFS[ids[name]].xsize * 4
		end

		local function apart(x1, z1, name1, x2, z2, name2)
			local reach = half(name1) + half(name2)
			return math.abs(x1 - x2) >= reach or math.abs(z1 - z2) >= reach
		end

		it("of a cell of the role mix take buildings of other footprints, on no place taken", function()
			local tower, towerX, towerZ = buildingstm:PlaceNear("mix", ids.armllt, 101, BUILDER, 384, 384)
			local storage, storageX, storageZ = buildingstm:PlaceNear("mix", ids.armestor, 102, BUILDER, 384, 384)
			local i = math.floor(tower / 256)
			assert.are.equal(i, math.floor(storage / 256))
			assert.are.equal(ids.armllt, buildingstm.OPEN:Get(i).defID)
			assert.is_true(apart(towerX, towerZ, "armllt", storageX, storageZ, "armestor"))
			assert.are.same({ 1, 1 }, { buildingstm:CountOf(ids.armestor) })
			assert.are.same({ 1, 1 }, { buildingstm:CountOf(ids.armllt) })
			local other, otherX, otherZ = buildingstm:PlaceNear("mix", ids.armestor, 103, BUILDER, 384, 384)
			assert.are_not.equal(storage, other)
			assert.is_true(apart(otherX, otherZ, "armestor", storageX, storageZ, "armestor"))
			assert.is_true(apart(otherX, otherZ, "armestor", towerX, towerZ, "armllt"))
		end)

		it("are taken by the building made there, and free again when it dies", function()
			buildingstm:PlaceNear("mix", ids.armllt, 101, BUILDER, 384, 384)
			local key, x, z = buildingstm:PlaceNear("mix", ids.armestor, 102, BUILDER, 384, 384)
			build(500, "armestor", x, z, true)
			buildingstm:Release(key, 102)
			assert.are.same({ 1, 1 }, { buildingstm:CountOf(ids.armestor) })
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 500))
			assert.are.same({ 0, 0 }, { buildingstm:CountOf(ids.armestor) })
			assert.are.equal(key, buildingstm:PlaceNear("mix", ids.armestor, 103, BUILDER, x, z))
		end)

		it("of the cell of the lab take as many of a building as asked, off the lab", function()
			local lab, labX, labZ = buildingstm:Place("lab", ids.armlab, 100, COMMANDER)
			local nano, x, z = buildingstm:PlaceInLab(ids.armnanotc, 101, labX, labZ, 1)
			assert.are.equal(math.floor(lab / 256), math.floor(nano / 256))
			assert.is_true(apart(x, z, "armnanotc", labX, labZ, "armlab"))
			assert.is_nil(buildingstm:PlaceInLab(ids.armnanotc, 102, labX, labZ, 1))
			assert.is_not_nil(buildingstm:PlaceInLab(ids.armllt, 102, labX, labZ, 1))
			assert.are.same({ 1, 1 }, { buildingstm:Count("lab") }) -- the own places only
		end)

		it("of the cell of the lab are not before its door", function()
			world.blocked = function(defID, _, z)
				return defID == ids.armlab and z == 432 -- the south row: the lab goes north, its door on the block
			end
			local _, labX, labZ = buildingstm:Place("lab", ids.armlab, 100, COMMANDER)
			assert.are.same({ 432, 336 }, { labX, labZ })
			local _, x, z = buildingstm:PlaceInLab(ids.armnanotc, 101, labX, 480, 1)
			assert.is_true(z <= labZ or math.abs(x - labX) >= half("armlab") + half("armnanotc"))
		end)

		it("are none in a cell of the lab that has no room", function()
			assert.is_nil(buildingstm:PlaceInLab(ids.armnanotc, 101, 432, 432, 1)) -- no lab yet
		end)
	end)

	describe("the cells of nano turrets", function()
		it("open around the lab and fill with nano turrets", function()
			load()
			local _, labX, labZ = buildingstm:Place("lab", ids.armlab, 100, COMMANDER)
			local BUILDER = world.ai.armygm.UNITS.armck
			local key = buildingstm:PlaceNear("nano", ids.armnanotc, 101, BUILDER, labX, labZ)
			local i = math.floor(key / 256)
			assert.are.equal("nano", buildingstm.OPEN:Get(i).role)
			assert.are.equal(16, buildingstm.OPEN:Get(i).base) -- 4 by 4 in the block
			assert.are.equal(
				i,
				math.floor(buildingstm:PlaceNear("nano", ids.armnanotc, 102, BUILDER, labX, labZ) / 256)
			)
		end)
	end)

	describe("the corridor", function()
		before_each(function()
			load()
			buildingstm:Place("solar", ids.armsolar, 101, COMMANDER)
		end)

		it("is out of the block", function()
			assert.are.equal(cell(2, 2), buildingstm:BlockAt(300, 470))
			assert.is_nil(buildingstm:BlockAt(270, 470))
			assert.is_nil(buildingstm:BlockAt(300 + 256, 470)) -- a cell not opened
		end)

		it("is reached on the closest side", function()
			assert.are.same({ 272, 400 }, { buildingstm:Corridor(cell(2, 2), 290, 400) })
			assert.are.same({ 400, 496 }, { buildingstm:Corridor(cell(2, 2), 400, 470) })
		end)
	end)

	describe("the spots", function()
		local SPOTS = {
			{ x = 600, y = 10, z = 400 },
			{ x = 400, y = 10, z = 600 },
			{ x = 1000, y = 10, z = 700 },
			{ x = 100, y = 10, z = 100 },
		}
		local OUT ---@type integer[]

		before_each(function()
			load(SPOTS)
			OUT = {}
		end)

		it("are the free ones, the closest first", function()
			assert.are.equal(4, buildingstm:Spots(COMMANDER, 384, 384, OUT))
			assert.are.same({ 1, 2, 4, 3 }, OUT)
		end)

		it("are not the ones that are taken, out of reach, threatened, or not free for EcoAM", function()
			buildingstm:TakeSpot(1, ids.armmex, 101)
			world.unreachable["400 600"] = true
			world.threat[world.grid:RawPosToIndex(1000, 700)] = 1
			world.spotStates[SPOTS[4]] = "enemy"
			assert.are.equal(0, buildingstm:Spots(COMMANDER, 384, 384, OUT))
			world.spotStates[SPOTS[4]] = nil
			assert.are.same({ 1, 4 }, { buildingstm:Spots(COMMANDER, 384, 384, OUT), OUT[1] })
		end)

		it("are within the reach given", function()
			assert.are.equal(2, buildingstm:Spots(COMMANDER, 384, 384, OUT, 384, 384, 300))
		end)

		it("is promised, taken by its extractor and free again when it dies", function()
			assert.are.same({ -2, 400, 600 }, { buildingstm:TakeSpot(2, ids.armmex, 101) })
			assert.is_nil(buildingstm:TakeSpot(2, ids.armmex, 102))
			assert.are.same({ 1, 1 }, { buildingstm:Count() })
			build(500, "armmex", 404, 596, true)
			buildingstm:Release(-2, 101)
			assert.are.same({ 1, 1 }, { buildingstm:Count() })
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 500))
			assert.are.same({ 0, 0 }, { buildingstm:Count() })
		end)

		it("is not promised where the engine says no", function()
			world.blocked = function(defID)
				return defID == ids.armmex
			end
			assert.is_nil(buildingstm:TakeSpot(2, ids.armmex, 101))
		end)

		it("pull the energy towards the extractors near the start", function()
			assert.are.same({ 384, 384 }, { buildingstm:basePoint() })
			buildingstm:TakeSpot(1, ids.armmex, 101)
			assert.are.same({ 492, 392 }, { buildingstm:basePoint() })
			buildingstm:TakeSpot(3, ids.armmex, 102) -- too far from the start
			assert.are.same({ 492, 392 }, { buildingstm:basePoint() })
		end)
	end)
end)
