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
			-- cell 2, 2: the block goes from 272 to 496 on both sides; a solar is 80 wide
			local PLACES = world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2))
			assert.are.same({ { 312, 312 }, { 392, 312 }, { 312, 392 }, { 392, 392 } }, pairsOf(PLACES))
		end)

		it("with open sides fill the block up to the edge of the cell there", function()
			local placesgm = world.ai.placesgm
			local PLACES = placesgm:Places("solar", ids.armsolar, cell(2, 2), placesgm.EAST + placesgm.SOUTH)
			assert.are.same({ 312, 392, 472 }, { PLACES[1], PLACES[3], PLACES[5] })
			assert.are.equal(9, #PLACES / 2)
		end)

		it("of four cells of solars in one block are 36, against 16 in four blocks", function()
			local placesgm = world.ai.placesgm
			local W, E, N, S = placesgm.WEST, placesgm.EAST, placesgm.NORTH, placesgm.SOUTH
			local count, alone = 0, 0 ---@type number, number
			for _, CELL in ipairs({ { 1, 1, E + S }, { 2, 1, W + S }, { 1, 2, E + N }, { 2, 2, W + N } }) do
				count = count + #placesgm:Places("solar", ids.armsolar, cell(CELL[1], CELL[2]), CELL[3]) / 2
				alone = alone + #placesgm:Places("solar", ids.armsolar, cell(CELL[1], CELL[2])) / 2
			end
			assert.are.same({ 36, 16 }, { count, alone })
		end)

		it("keep room for a nano turret when asked, in the room the places leave or in the one of the last", function()
			local placesgm = world.ai.placesgm
			local PLACES, x, z = placesgm:Places("solar", ids.armsolar, cell(2, 2), 0, true)
			assert.are.same({ 4, 456, 296 }, { #PLACES / 2, x, z }) -- in the strip east of the solars
			local W, E, N, S = placesgm.WEST, placesgm.EAST, placesgm.NORTH, placesgm.SOUTH
			local FULL, fullX, fullZ = placesgm:Places("solar", ids.armsolar, cell(2, 2), W + E + N + S, true)
			assert.are.same({ 8, 440, 440 }, { #FULL / 2, fullX, fullZ }) -- 9 solars fill it: the last one gives way
		end)

		it("of a lab start from the side of its door, that faces the middle of the map", function()
			local placesgm = world.ai.placesgm
			local PLACES = pairsOf(placesgm:Places("lab", ids.armlab, cell(2, 2)))
			assert.are.same({ 448, 320 }, PLACES[1]) -- east: the middle is at 512, 384
			assert.are.same({ 448, 416 }, PLACES[2])
			assert.are.same({ 1, 3, 0, 2 }, {
				placesgm:FacingOf(cell(1, 2)),
				placesgm:FacingOf(cell(4, 2)),
				placesgm:FacingOf(cell(2, 1)),
				placesgm:FacingOf(cell(2, 3)),
			})
			assert.are.equal(cell(3, 2), placesgm:Front(cell(2, 2)))
		end)

		it("skip the centres where the terrain says no, and still fill the row after them", function()
			load(nil, function()
				world.badSites["312 312"] = true
			end)
			local PLACES = pairsOf(world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2)))
			assert.are.same({ 328, 312 }, PLACES[1])
			assert.are.same({ 408, 312 }, PLACES[2])
			for n, a in ipairs(PLACES) do
				assert.is_true(a[1] - 40 >= 272 and a[1] + 40 <= 496 and a[2] - 40 >= 272 and a[2] + 40 <= 496)
				for m = n + 1, #PLACES do
					assert.is_false(overlap(a, PLACES[m], 40))
				end
			end
		end)

		it("keep off the metal spots", function()
			load({ { x = 400, y = 10, z = 400 } })
			local PLACES = pairsOf(world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2)))
			assert.are.equal(4, #PLACES)
			for _, a in ipairs(PLACES) do
				assert.is_false(math.abs(a[1] - 400) < 40 + 16 and math.abs(a[2] - 400) < 40 + 16)
			end
		end)

		it("are made in Init of PlacesGM for every cell, once", function()
			local BY_CLASS = world.ai.placesgm.PLACES.solar[world.ai.buildgm:ClassOf(ids.armsolar)]
			for i = 1, world.grid.gridArea do
				assert.is_not_nil(BY_CLASS[i * 32]) -- the key of a cell without open sides nor nano turret
			end
			assert.are.equal(BY_CLASS[cell(2, 2) * 32], world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2)))
		end)

		it("are shared by the teams: taking one changes the state of the team, not the list", function()
			local before = #world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2))
			local key = world.ai.placementtm:Place("solar", ids.armsolar, 100, COMMANDER)
			assert.is_not_nil(key)
			local CELL = buildingstm.OPEN:Get(math.floor(key / 256))
			local i = math.floor(key / 256)
			assert.are.equal(world.ai.placesgm:Places("solar", ids.armsolar, i, 0, true), CELL.PLACES)
			assert.are.equal(before, #world.ai.placesgm:Places("solar", ids.armsolar, cell(2, 2)))
			assert.are.equal(-100, CELL.STATE[key % 256])
		end)
	end)

	describe("the cells", function()
		before_each(function()
			load()
		end)

		-- the lines [SGO cell]: cell, role, near, free
		local function cellLines()
			local LINES = {}
			for _, line in ipairs(world.echoes) do
				local pattern = "^%[SGO cell%] team=%d+ frame=%d+ cell=(%d+) role=(%a+) near=(%a+) free=(%d+)$"
				local i, role, near, free = string.match(line, pattern)
				if i then
					LINES[#LINES + 1] = { tonumber(i), role, near, tonumber(free) }
				end
			end
			return LINES
		end

		local function cellOf(key)
			return key and math.floor(key / 256)
		end

		it("the first one is of the energy, the closest to the start, and its line says so", function()
			world.ai.placementtm:Place("solar", ids.armsolar, 100, COMMANDER)
			assert.are.same({ { cell(2, 2), "solar", "start", 4 } }, cellLines())
		end)

		it("of a lab is not one without free cells next to it: then one around the middle of the base", function()
			buildingstm:open(cell(1, 1), "solar", ids.armsolar)
			world.owners[cell(2, 2)] = 2 -- before the door of both (2, 1) and (1, 2)
			local i = cellOf(world.ai.placementtm:Place("lab", ids.armlab, 100, COMMANDER))
			assert.is_true(i ~= nil and i ~= cell(2, 1) and i ~= cell(1, 2))
			assert.are.same({ i, "lab", "none" }, { cellLines()[2][1], cellLines()[2][2], cellLines()[2][3] })
		end)

		it("of a lab keep its last free cell next to it free", function()
			buildingstm:open(cell(1, 2), "lab", ids.armlab) -- its door to the east, on 2, 2
			world.owners[cell(2, 2)] = 2 -- taken by an ally since
			buildingstm:open(cell(1, 1), "solar", ids.armsolar)
			for n = 1, 12 do
				local key = world.ai.placementtm:Place("solar", ids.armsolar, 100 + n, COMMANDER)
				assert.are_not.equal(cell(1, 3), cellOf(key))
			end
			assert.is_false(buildingstm.OPEN:IsMarked(cell(1, 3)))
		end)

		it("of the nano turrets go next to the lab, the role mix next to them", function()
			local BUILDER = world.ai.armygm.UNITS.armck
			buildingstm:open(cell(1, 1), "solar", ids.armsolar)
			world.ai.placementtm:Place("lab", ids.armlab, 100, COMMANDER) -- 1, 2, its door to the east
			world.ai.placementtm:PlaceNear("nano", ids.armnanotc, 101, BUILDER, 128, 384)
			world.ai.placementtm:PlaceNear("mix", ids.armestor, 102, BUILDER, 384, 384)
			assert.are.same({
				{ cell(1, 2), "lab", "solar", 2 },
				{ cell(1, 3), "nano", "lab", 1 },
				{ cell(2, 3), "mix", "nano", 2 },
			}, { cellLines()[2], cellLines()[3], cellLines()[4] })
		end)

		it("of a fusion go next to the nano turrets", function()
			buildingstm:open(cell(2, 2), "solar", ids.armsolar)
			buildingstm:open(cell(3, 2), "nano", ids.armnanotc)
			local i = cellOf(world.ai.placementtm:Place("fusion", ids.armfus, 100, COMMANDER))
			local X, Z = world.grid:IndexToGrid(i)
			assert.are.equal(1, math.abs(X - 3) + math.abs(Z - 2))
			assert.are.same({ i, "fusion", "nano" }, { cellLines()[3][1], cellLines()[3][2], cellLines()[3][3] })
		end)

		it("of an advanced converter go next to the nano turrets, else next to the mix", function()
			for _, NANO in ipairs({ false, true }) do
				load()
				buildingstm:open(cell(2, 2), "solar", ids.armsolar)
				buildingstm:open(cell(1, 2), "mix", ids.armestor)
				if NANO then
					buildingstm:open(cell(3, 2), "nano", ids.armnanotc)
				end
				local i = cellOf(world.ai.placementtm:Place("aconverter", ids.armmmkr, 100, COMMANDER))
				local X, Z = world.grid:IndexToGrid(i)
				local LINE = cellLines()[NANO and 4 or 3]
				local nextX = NANO and 3 or 1
				assert.are.same({ i, "aconverter", NANO and "nano" or "mix" }, { LINE[1], LINE[2], LINE[3] })
				assert.are.equal(1, math.abs(X - nextX) + math.abs(Z - 2))
			end
		end)

		it("of the mix stay together: the second next to the first", function()
			buildingstm:open(cell(2, 2), "solar", ids.armsolar)
			buildingstm:open(cell(3, 2), "solar", ids.armsolar)
			buildingstm:open(cell(1, 2), "mix", ids.armestor) -- the first, on the edge of the base
			local i = world.ai.placementtm:openCell("mix", ids.armestor, world.ai.armygm.UNITS.armck)
			local X, Z = world.grid:IndexToGrid(i)
			assert.are.same({ 1, "mix" }, { math.abs(X - 1) + math.abs(Z - 2), cellLines()[4][3] })
		end)

		it(
			"without one next to a cell that the role prefers, are the free one closest to the middle of the base",
			function()
				local BUILDER = world.ai.armygm.UNITS.armck
				buildingstm:open(cell(2, 2), "solar", ids.armsolar)
				local key = world.ai.placementtm:PlaceNear("mix", ids.armestor, 101, BUILDER, 384, 384)
				local X, Z = world.grid:IndexToGrid(cellOf(key))
				assert.are.equal(1, math.abs(X - 2) + math.abs(Z - 2))
				assert.are.equal("none", cellLines()[2][3])
			end
		)

		it("of the advanced lab is found with the start on the edge of the map and a base around it", function()
			world.starts[TEAM] = { x = 128, z = 384 } -- cell 1, 2
			buildingstm:open(cell(1, 2), "solar", ids.armsolar)
			for _, ROW in ipairs({ { 1, 1, "solar" }, { 1, 3, "solar" }, { 2, 1, "nano" }, { 2, 3, "nano" } }) do
				buildingstm:open(cell(ROW[1], ROW[2]), ROW[3], ROW[3] == "nano" and ids.armnanotc or ids.armsolar)
			end
			buildingstm:open(cell(2, 2), "lab", ids.armlab) -- its door to the east, on 3, 2
			buildingstm:open(cell(3, 1), "solar", ids.armsolar)
			local key = world.ai.placementtm:Place("lab", ids.armalab, 100, COMMANDER)
			assert.are.equal(cell(3, 3), cellOf(key))
		end)

		it("of the first lab, the closest to the start", function()
			local key, x, z = world.ai.placementtm:Place("lab", ids.armlab, 100, COMMANDER)
			assert.are.equal(cell(2, 2), math.floor(key / 256))
			assert.are.same({ 448, 320 }, { x, z })
			assert.are.equal(1, buildingstm:FacingOf(key)) -- east, to the middle of the map
		end)

		it("of a lab has one lab, and the cell before its door is never opened", function()
			world.ai.placementtm:Place("lab", ids.armlab, 100, COMMANDER)
			local second = world.ai.placementtm:Place("lab", ids.armlab, 101, COMMANDER)
			assert.are_not.equal(cell(2, 2), cellOf(second))
			for n = 1, 12 do
				local key = world.ai.placementtm:Place("solar", ids.armsolar, 110 + n, COMMANDER)
				assert.is_true(key == nil or math.floor(key / 256) ~= cell(3, 2))
			end
			assert.is_false(buildingstm.OPEN:IsMarked(cell(3, 2)))
		end)

		it("of a lab is not one whose cell before the door is opened", function()
			buildingstm:open(cell(3, 2), "solar", ids.armsolar)
			local key = world.ai.placementtm:Place("lab", ids.armlab, 100, COMMANDER)
			assert.are_not.equal(cell(2, 2), cellOf(key))
		end)

		it(
			"of the energy next to each other are one block: the sides between them open, the corridor around",
			function()
				local placesgm = world.ai.placesgm
				world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER) -- the first place of the cell 2, 2: 312, 312
				buildingstm:open(cell(1, 2), "solar", ids.armsolar)
				local FIRST, SECOND = buildingstm.OPEN:Get(cell(2, 2)), buildingstm.OPEN:Get(cell(1, 2))
				assert.are.same({ placesgm.WEST, placesgm.EAST }, { FIRST.mask, SECOND.mask })
				assert.are.equal(6, SECOND.base) -- 3 by 2: the east side of the cell 1, 2 has no corridor
				-- the cell 2, 2 laid out again: its free places dropped, the new ones that are on no place taken added
				local free = 0
				for n, state in ipairs(FIRST.STATE) do
					free = free + ((state == 0 and not FIRST.DROPPED[n]) and 1 or 0)
				end
				assert.are.equal(4, free) -- 3 solars on the row below, and the nano turret, kept: it may reach the next cell
				local key, x, z = world.ai.placementtm:Place("solar", ids.armsolar, 102, COMMANDER)
				assert.are.same({ cell(2, 2), 296, 392 }, { math.floor(key / 256), x, z })
			end
		)

		it("of the energy grow next to the first one, without nano turrets", function()
			for n = 1, 4 do
				world.ai.placementtm:Place("solar", ids.armsolar, 100 + n, COMMANDER)
			end
			local key = world.ai.placementtm:Place("solar", ids.armsolar, 105, COMMANDER)
			local X, Z = world.grid:IndexToGrid(math.floor(key / 256))
			assert.are.equal(1, math.abs(X - 2) + math.abs(Z - 2))
		end)

		it("is not one of another team, nor one with threat", function()
			world.owners[cell(2, 2)] = 2
			world.threat[cell(1, 2)] = 5
			local key = world.ai.placementtm:Place("solar", ids.armsolar, 100, COMMANDER)
			local i = math.floor(key / 256)
			assert.are_not.equal(cell(2, 2), i)
			assert.are_not.equal(cell(1, 2), i)
		end)

		it("of the solars fill one after the other, the first opened first", function()
			local keys = {}
			for n = 1, 5 do
				keys[n] = world.ai.placementtm:Place("solar", ids.armsolar, 100 + n, COMMANDER)
			end
			for n = 1, 4 do
				assert.are.equal(cell(2, 2) * 256 + n, keys[n])
			end
			assert.are_not.equal(cell(2, 2), math.floor(keys[5] / 256))
			assert.are.equal(2, #buildingstm.OPEN.LIST)
		end)
	end)

	-- order 61 (pandaro): a place of a lab only if from the point out of its door the units it makes reach the middle of
	-- the map (512, 384), with every mobility of them but the air. The cell 2, 2: its door to the east
	describe("the way out of a lab", function()
		local CLOSED ---@type table<string, true> "mtype x z" of the doors from which the mtype does not pass
		local PLACES ---@type number[] of armlab in the cell 2, 2

		local function door(n, defID) -- x, z just out of the door of the place n: one square past the footprint
			local half = world.DEFS[defID or ids.armlab].xsize * 4
			return PLACES[2 * n - 1] + half + 16, PLACES[2 * n]
		end

		before_each(function()
			load()
			CLOSED = {}
			world.ai.mapgm.Reachable = function(_, mtype, x1, z1, x2, z2)
				return not CLOSED[mtype .. " " .. x1 .. " " .. z1] and not CLOSED[mtype] and x2 == 512 and z2 == 384
			end
			world.env.DebugGM.BLACKBOX = true
			PLACES = world.ai.placesgm:Places("lab", ids.armlab, cell(2, 2))
		end)

		local function exitLines()
			local count = 0
			for _, line in ipairs(world.echoes) do
				count = count
					+ (string.find(line, " labexit cell=" .. cell(2, 2) .. " place=1 lab=armlab mtype=bot") and 1 or 0)
			end
			return count
		end

		it("a door on ground that passes: the cell may open, the first place", function()
			assert.is_true(buildingstm:canOpen(cell(2, 2), "lab", ids.armlab, COMMANDER))
			buildingstm:open(cell(2, 2), "lab", ids.armlab)
			local _, x, z = buildingstm:takePlace(cell(2, 2), buildingstm.OPEN:Get(cell(2, 2)), 100)
			assert.are.same({ PLACES[1], PLACES[2] }, { x, z })
		end)

		it("a door against a slope where the bots of the lab do not pass: the next place, a line labexit", function()
			local x, z = door(1)
			CLOSED["bot " .. x .. " " .. z] = true
			assert.is_true(buildingstm:canOpen(cell(2, 2), "lab", ids.armlab, COMMANDER))
			buildingstm:open(cell(2, 2), "lab", ids.armlab)
			local _, placeX, placeZ = buildingstm:takePlace(cell(2, 2), buildingstm.OPEN:Get(cell(2, 2)), 100)
			assert.are.same({ PLACES[3], PLACES[4] }, { placeX, placeZ })
			local OPENS = buildingstm:labExits(cell(2, 2), ids.armlab)
			assert.are.same({ false, true }, { OPENS[1], OPENS[2] })
			assert.equal(1, exitLines()) -- once
		end)

		it("no place good: the cell is not for a lab", function()
			CLOSED.bot = true
			assert.is_false(buildingstm:canOpen(cell(2, 2), "lab", ids.armlab, COMMANDER))
			assert.is_nil(world.ai.placementtm:LabSite(ids.armlab, COMMANDER))
		end)

		it("a lab of vehicles and one of bots on the same cell: different", function()
			world.DEFS[ids.armalab].BUILDS = { "armtank" }
			CLOSED.bot = true
			assert.is_false(buildingstm:canOpen(cell(2, 2), "lab", ids.armlab, COMMANDER))
			assert.is_true(buildingstm:canOpen(cell(2, 2), "lab", ids.armalab, COMMANDER))
		end)
	end)

	describe("a place", function()
		before_each(function()
			load()
		end)

		it("is promised to one builder until it is released", function()
			local first = world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER)
			local second = world.ai.placementtm:Place("solar", ids.armsolar, 102, COMMANDER)
			assert.are_not.equal(first, second)
			buildingstm:Release(first, 102) -- not its own: nothing changes
			assert.are_not.equal(first, world.ai.placementtm:Place("solar", ids.armsolar, 103, COMMANDER))
			buildingstm:Release(first, 101)
			assert.are.equal(first, world.ai.placementtm:Place("solar", ids.armsolar, 104, COMMANDER))
		end)

		it("is not promised where a building of an allied team stands", function()
			local key, x, z = world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER)
			buildingstm:Release(key, 101)
			SgoTeam.place(world, 600, "armllt", 1, x + 4, z, TEAM + 1)
			local other, otherX, otherZ = world.ai.placementtm:Place("solar", ids.armsolar, 102, COMMANDER)
			assert.are_not.equal(key, other)
			-- apart from the tower: 40 elmos of half a solar and 8 of half a tower
			assert.is_true(math.abs(otherX - (x + 4)) >= 48 or math.abs(otherZ - z) >= 48)
		end)

		it("is taken by the building made there, and free when the building dies", function()
			local key, x, z = world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER)
			build(500, "armsolar", x, z, true)
			assert.are.same({ 1, 1 }, { buildingstm:Count("solar") })
			buildingstm:Release(key, 101) -- the building is there: the place stays taken
			assert.are_not.equal(key, world.ai.placementtm:Place("solar", ids.armsolar, 102, COMMANDER))
			buildingstm:UnitBuilt(SgoTeam.engineUnit(world, 500))
			assert.are.same({ 2, 1 }, { buildingstm:Count("solar") })
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 500))
			assert.are.same({ 1, 1 }, { buildingstm:Count("solar") })
			assert.are.equal(key, world.ai.placementtm:Place("solar", ids.armsolar, 103, COMMANDER))
		end)

		it("where the engine says no is not given", function()
			world.blocked = function(_, x, z)
				return x == 312 and z == 312
			end
			local _, x, z = world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER)
			assert.are.same({ 392, 312 }, { x, z })
		end)

		it("where an order failed is not given for a while", function()
			local key = world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER)
			buildingstm:Release(key, 101)
			buildingstm:Failed(key)
			assert.are_not.equal(key, world.ai.placementtm:Place("solar", ids.armsolar, 102, COMMANDER))
			world.frame = FAIL_WAIT
			assert.are.equal(key, world.ai.placementtm:Place("solar", ids.armsolar, 103, COMMANDER))
		end)

		-- cell 2, 2 in squares of 16 from 0: the solars take columns and rows 1-5 and 6-10; a builder of 2 squares at
		-- 11-12, 7-8 has an extractor of the enemy above, below and on its right: the last solar closes it in on the left
		it("that would close in a unit of ours in the block is skipped", function()
			for n = 1, 3 do
				local _, x, z = world.ai.placementtm:Place("solar", ids.armsolar, 100 + n, COMMANDER)
				build(500 + n, "armsolar", x, z)
			end
			build(601, "armmex", 448, 352, false, ENEMY)
			build(602, "armmex", 448, 416, false, ENEMY)
			build(603, "armmex", 480, 384, false, ENEMY)
			SgoTeam.place(world, 700, "armck", 1, 448, 384)
			local key = world.ai.placementtm:Place("solar", ids.armsolar, 104, COMMANDER)
			assert.are_not.equal(cell(2, 2), math.floor(key / 256))
			assert.are.equal(1, buildingstm:Stats().skipped)
			assert.is_false(buildingstm:Trapped(448, 384, ids.armck))
			world.units[700] = nil -- the cell is laid out again with the next one, west of it: a new place there
			assert.are.equal(
				cell(2, 2),
				math.floor(world.ai.placementtm:Place("solar", ids.armsolar, 105, COMMANDER) / 256)
			)
		end)

		it("on a unit of ours that the engine can push out is given", function()
			SgoTeam.place(world, 700, "armck", 1, 330, 330)
			assert.are.equal(cell(2, 2) * 256 + 1, world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER))
			assert.are.equal(1, buildingstm:Stats().floods)
		end)

		it("tells a unit closed in by the buildings around it", function()
			build(601, "armmex", 464, 352, false, ENEMY)
			build(602, "armmex", 464, 416, false, ENEMY)
			build(603, "armmex", 496, 384, false, ENEMY)
			build(604, "armmex", 432, 384, false, ENEMY)
			world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER) -- opens the cell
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
			local tower, towerX, towerZ = world.ai.placementtm:PlaceNear("mix", ids.armllt, 101, BUILDER, 384, 384)
			local storage, storageX, storageZ =
				world.ai.placementtm:PlaceNear("mix", ids.armestor, 102, BUILDER, 384, 384)
			local i = math.floor(tower / 256)
			assert.are.equal(i, math.floor(storage / 256))
			assert.are.equal(ids.armllt, buildingstm.OPEN:Get(i).defID)
			assert.is_true(apart(towerX, towerZ, "armllt", storageX, storageZ, "armestor"))
			assert.are.same({ 1, 1, 0 }, { buildingstm:CountOf(ids.armestor) })
			assert.are.same({ 1, 1, 0 }, { buildingstm:CountOf(ids.armllt) })
			local other, otherX, otherZ = world.ai.placementtm:PlaceNear("mix", ids.armestor, 103, BUILDER, 384, 384)
			assert.are_not.equal(storage, other)
			assert.is_true(apart(otherX, otherZ, "armestor", storageX, storageZ, "armestor"))
			assert.is_true(apart(otherX, otherZ, "armestor", towerX, towerZ, "armllt"))
		end)

		it("near a point on the edge of the map or out of it are none, not the ones of the first cell", function()
			local key = world.ai.placementtm:PlaceNear("outpost", ids.armllt, 101, BUILDER, 128, 128)
			assert.are.equal(1, key and math.floor(key / 256))
			assert.is_nil(world.ai.placementtm:PlaceNear("outpost", ids.armllt, 102, BUILDER, 0, 128))
			assert.is_nil(world.ai.placementtm:PlaceNear("outpost", ids.armllt, 103, BUILDER, -300, 128))
		end)

		it("are taken by the building made there, and free again when it dies", function()
			world.ai.placementtm:PlaceNear("mix", ids.armllt, 101, BUILDER, 384, 384)
			local key, x, z = world.ai.placementtm:PlaceNear("mix", ids.armestor, 102, BUILDER, 384, 384)
			build(500, "armestor", x, z, true)
			buildingstm:Release(key, 102)
			assert.are.same({ 1, 1, 1 }, { buildingstm:CountOf(ids.armestor) })
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 500))
			assert.are.same({ 0, 0, 0 }, { buildingstm:CountOf(ids.armestor) })
			assert.are.equal(key, world.ai.placementtm:PlaceNear("mix", ids.armestor, 103, BUILDER, x, z))
		end)

		it("of the cell of the lab take as many of a building as asked, off the lab", function()
			local lab, labX, labZ = world.ai.placementtm:Place("lab", ids.armlab, 100, COMMANDER)
			local nano, x, z = world.ai.placementtm:PlaceInLab(ids.armnanotc, 101, labX, labZ, 1)
			assert.are.equal(math.floor(lab / 256), math.floor(nano / 256))
			assert.is_true(apart(x, z, "armnanotc", labX, labZ, "armlab"))
			assert.is_nil(world.ai.placementtm:PlaceInLab(ids.armnanotc, 102, labX, labZ, 1))
			assert.is_not_nil(world.ai.placementtm:PlaceInLab(ids.armllt, 102, labX, labZ, 1))
			assert.are.same({ 1, 1 }, { buildingstm:Count("lab") }) -- the own places only
		end)

		it("of the cell of the lab are not before its door", function()
			for x = 400, 448, 16 do -- the east columns: the lab goes west, its door on the block
				for z = 304, 448, 16 do
					world.badSites[x .. " " .. z] = true
				end
			end
			local _, labX, labZ = world.ai.placementtm:Place("lab", ids.armlab, 100, COMMANDER)
			assert.are.same({ 384, 320 }, { labX, labZ })
			local _, x, z = world.ai.placementtm:PlaceInLab(ids.armnanotc, 101, 480, labZ, 1)
			assert.is_true(x <= labX or math.abs(z - labZ) >= half("armlab") + half("armnanotc"))
		end)

		it("are none in a cell of the lab that has no room", function()
			assert.is_nil(world.ai.placementtm:PlaceInLab(ids.armnanotc, 101, 432, 432, 1)) -- no lab yet
		end)
	end)

	describe("the cells of nano turrets", function()
		it("open around the lab and fill with nano turrets", function()
			load()
			local _, labX, labZ = world.ai.placementtm:Place("lab", ids.armlab, 100, COMMANDER)
			local BUILDER = world.ai.armygm.UNITS.armck
			local key = world.ai.placementtm:PlaceNear("nano", ids.armnanotc, 101, BUILDER, labX, labZ)
			local i = math.floor(key / 256)
			assert.are.equal("nano", buildingstm.OPEN:Get(i).role)
			assert.are.equal(16, buildingstm.OPEN:Get(i).base) -- 4 by 4 in the block
			assert.are.equal(
				i,
				math.floor(world.ai.placementtm:PlaceNear("nano", ids.armnanotc, 102, BUILDER, labX, labZ) / 256)
			)
		end)
	end)

	describe("the nano turrets of the cells of the energy", function()
		local BUILDER ---@type table

		before_each(function()
			load()
			BUILDER = world.ai.armygm.UNITS.armck
		end)

		-- the places of the nano turret in the cell, not dropped: x, z and state of each
		local function nanosIn(i)
			local CELL, list = buildingstm.OPEN:Get(i), {}
			for n, state in ipairs(CELL.STATE) do
				local k = 3 * (n - CELL.base)
				if n > CELL.base and CELL.EXTRAS[k] == ids.armnanotc and not CELL.DROPPED[n] then
					list[#list + 1] = { CELL.EXTRAS[k - 2], CELL.EXTRAS[k - 1], state }
				end
			end
			return list
		end

		local function dropNanos(i) -- the places of nano turrets of the cell are gone
			local CELL = buildingstm.OPEN:Get(i)
			for n = CELL.base + 1, #CELL.STATE do
				if CELL.EXTRAS[3 * (n - CELL.base)] == ids.armnanotc then
					CELL.DROPPED[n] = true
				end
			end
		end

		it("have a place in every cell that no nano turret of another cell reaches", function()
			buildingstm:open(cell(2, 2), "solar", ids.armsolar)
			assert.are.same({ { 456, 296, 0 } }, nanosIn(cell(2, 2)))
			buildingstm:open(cell(3, 2), "solar", ids.armsolar) -- its middle is 191 from the one of 2, 2
			assert.are.same({}, nanosIn(cell(3, 2)))
			buildingstm:open(cell(4, 1), "solar", ids.armsolar) -- too far
			assert.are.equal(1, #nanosIn(cell(4, 1)))
		end)

		it("are built on their place, the closest one, and the solars never take it", function()
			buildingstm:open(cell(2, 2), "solar", ids.armsolar)
			for n = 1, 4 do
				world.ai.placementtm:Place("solar", ids.armsolar, 100 + n, COMMANDER)
			end
			assert.are.same({ { 456, 296, 0 } }, nanosIn(cell(2, 2)))
			local key, x, z = world.ai.placementtm:PlaceNano(ids.armnanotc, 105, 384, 384)
			assert.are.same({ cell(2, 2), 456, 296 }, { math.floor(key / 256), x, z })
			assert.is_nil(world.ai.placementtm:PlaceNano(ids.armnanotc, 106, 384, 384))
		end)

		it("in a cell without a place, take a free place of the energy, else a panel to reclaim", function()
			buildingstm:open(cell(2, 2), "solar", ids.armsolar)
			buildingstm:open(cell(3, 2), "solar", ids.armsolar) -- covered by the nano turret of 2, 2
			assert.is_nil(buildingstm:NanoGap())
			dropNanos(cell(2, 2)) -- the place of 2, 2 is gone: nothing reaches 3, 2, nor 2, 2, the first opened
			assert.are.equal(cell(2, 2), buildingstm:NanoGap())
			assert.are.same(
				{ "place", "covered when laid out" },
				{ buildingstm:NanoRoom(cell(3, 2), ids.armnanotc, 200) }
			)
			assert.are.equal(1, #nanosIn(cell(3, 2)))
		end)

		it(
			"in a full cell without a place, reclaim the panel closest to its middle, given back if that fails",
			function()
				buildingstm:open(cell(2, 2), "solar", ids.armsolar)
				buildingstm:open(cell(3, 2), "solar", ids.armsolar)
				dropNanos(cell(2, 2))
				local CELL = buildingstm.OPEN:Get(cell(3, 2))
				for n = 1, CELL.base do
					local x, z = CELL.PLACES[2 * n - 1], CELL.PLACES[2 * n]
					build(500 + n, "armsolar", x, z)
					buildingstm:UnitBuilt(SgoTeam.engineUnit(world, 500 + n))
				end
				local room, why, panel, key, x, z = buildingstm:NanoRoom(cell(3, 2), ids.armnanotc, 200)
				assert.are.same({ "reclaim", "covered when laid out" }, { room, why })
				assert.are.same({ x, z }, { world.units[panel].x, world.units[panel].z })
				assert.are.same({ { x, z, -200 } }, nanosIn(cell(3, 2)))
				buildingstm:ReclaimFailed(key, 200, panel)
				assert.are.same({}, nanosIn(cell(3, 2)))
				local dropped = 0
				for n in pairs(CELL.DROPPED) do
					dropped = dropped + ((n <= CELL.base) and 1 or 0)
				end
				assert.are.equal(0, dropped)
			end
		)

		it(
			"in a cell laid out with one, missing without a reason, is an error in the log and nothing is done",
			function()
				buildingstm:open(cell(2, 2), "solar", ids.armsolar)
				dropNanos(cell(2, 2))
				assert.is_nil(buildingstm:NanoRoom(cell(2, 2), ids.armnanotc, 200))
				assert.matches(
					"no place for a nano turret without a reason",
					table.concat(world.lines[#world.lines], " ")
				)
			end
		)
	end)

	describe("the corridor", function()
		before_each(function()
			load()
			world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER)
		end)

		it("is out of the block", function()
			assert.are.equal(cell(2, 2), buildingstm:BlockAt(300, 480))
			assert.is_nil(buildingstm:BlockAt(270, 480))
			assert.is_nil(buildingstm:BlockAt(300 + 256, 480)) -- a cell not opened
		end)

		it("is reached on the closest side that has one", function()
			assert.are.same({ 264, 400 }, { buildingstm:Corridor(cell(2, 2), 290, 400) })
			assert.are.same({ 400, 504 }, { buildingstm:Corridor(cell(2, 2), 400, 480) })
			buildingstm:open(cell(1, 2), "solar", ids.armsolar) -- the west side opens: no corridor there
			assert.are.same({ 290, 504 }, { buildingstm:Corridor(cell(2, 2), 290, 400) })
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

		it("ask the registers of the buildings only for the spots free and without threat", function()
			local ASKED = {}
			buildingstm.TakenBy = function(_, x, z)
				ASKED[#ASKED + 1] = x .. " " .. z
			end
			buildingstm:TakeSpot(1, ids.armmex, 101)
			world.threat[world.grid:RawPosToIndex(1000, 700)] = 1
			assert.are.equal(2, buildingstm:Spots(COMMANDER, 384, 384, OUT))
			assert.are.same({ "400 600", "100 100" }, ASKED)
		end)

		it("are not the ones with the extractor of an allied team, until it dies, nor of an enemy seen", function()
			SgoTeam.place(world, 600, "armmex", 1, 604, 396, TEAM + 1) -- before EcoAM knows it
			assert.are.same({ 3, 2 }, { buildingstm:Spots(COMMANDER, 384, 384, OUT), OUT[1] })
			assert.are.same({ "armmex", "ally" }, { buildingstm:TakenBy(600, 400) })
			world.units[600] = nil
			assert.are.same({ 4, 1 }, { buildingstm:Spots(COMMANDER, 384, 384, OUT), OUT[1] })
			local UNIT = world.DEFS[ids.armmex]
			world.statics[700] = { id = 700, UNIT = UNIT, POS = { x = 400, z = 600 } }
			assert.are.same({ 3, 1, 4, 3 }, { buildingstm:Spots(COMMANDER, 384, 384, OUT), unpack(OUT) })
			assert.are.same({ "armmex", "enemy" }, { buildingstm:TakenBy(400, 600) })
			world.units[601] = { name = "armmex", team = TEAM, x = 1000, z = 700 } -- ours: on our spots, not here
			assert.is_nil(buildingstm:TakenBy(1000, 700))
		end)

		it(
			"are not the ones promised to a builder of an allied team that arrives first, until the promise ends",
			function()
				local arrive = world.frame + math.sqrt(216 ^ 2 + 16 ^ 2) / COMMANDER.speed * 30 -- from 384, 384 to 600, 400
				world.ai.alliesam:Promise(TEAM + 1, 50, 600, 400, 16, 16, arrive)
				world.ai.alliesam:Promise(TEAM, 51, 400, 600, 16, 16, 0) -- ours: the spot is free for SPOT_STATE to say
				assert.are.same({ 3, 2 }, { buildingstm:Spots(COMMANDER, 384, 384, OUT), OUT[1] })
				world.ai.alliesam:Promise(TEAM + 1, 50, 600, 400, 16, 16, arrive + 1) -- we arrive first: we may go
				assert.are.same({ 4, 1 }, { buildingstm:Spots(COMMANDER, 384, 384, OUT), OUT[1] })
				world.ai.alliesam:Promise(TEAM + 1, 50, 600, 400, 16, 16, 0)
				world.ai.alliesam:Unpromise(50)
				assert.are.same({ 4, 1 }, { buildingstm:Spots(COMMANDER, 384, 384, OUT), OUT[1] })
			end
		)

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

	describe("the places chosen, one ask after the other", function()
		local WHO = "placementtm" -- the module that chooses them
		local GOT ---@type table[]

		local function ask(name, ...)
			local module = world.ai[WHO]
			return module[name](module, ...)
		end

		local function add(key, x, z)
			GOT[#GOT + 1] = { key or "none", x or "none", z or "none" }
		end

		before_each(function()
			load()
			GOT = {}
		end)

		it("are these, of every kind of ask", function()
			local BUILDER = world.ai.armygm.UNITS.armck
			add(ask("LabSite", ids.armlab, COMMANDER))
			add(ask("Place", "lab", ids.armlab, 100, COMMANDER))
			for n = 1, 6 do
				add(ask("Place", "solar", ids.armsolar, 110 + n, COMMANDER))
			end
			add(ask("PlaceNano", ids.armnanotc, 120, 384, 384))
			add(ask("PlaceInLab", ids.armnanotc, 121, 448, 320, 2))
			add(ask("PlaceInLab", ids.armllt, 122, 448, 320, 1))
			for n = 1, 3 do
				add(ask("PlaceNear", "mix", ids.armestor, 130 + n, BUILDER, 384, 384))
				add(ask("PlaceNear", "outpost", ids.armllt, 140 + n, BUILDER, 900, 700))
				add(ask("PlaceNear", "nano", ids.armnanotc, 150 + n, BUILDER, 448, 320))
			end
			add(ask("Place", "fusion", ids.armsolar, 160, COMMANDER))
			add(ask("LabSite", ids.armlab, COMMANDER))
			assert.are.same({
				{ 448, 320, "none" },
				{ 1281, 448, 320 },
				{ 513, 56, 312 },
				{ 514, 136, 312 },
				{ 515, 56, 392 },
				{ 516, 136, 392 },
				{ 257, 56, 56 },
				{ 258, 136, 56 },
				{ 517, 200, 296 },
				{ 1282, 440, 392 },
				{ 1283, 392, 328 },
				{ 1032, 368, 176 },
				{ 3220, 904, 696 },
				{ 1540, 440, 552 },
				{ 1033, 432, 176 },
				{ 3219, 888, 696 },
				{ 1539, 392, 552 },
				{ 1031, 304, 176 },
				{ 3234, 904, 712 },
				{ 1538, 344, 552 },
				{ 769, 56, 568 },
				{ 576, 192, "none" },
			}, GOT)
		end)
	end)

	-- order 39: the front of the alliance, one line cut in sections, a perceiver of BuildingsTM
	describe("the line", function()
		local function cellsOf()
			local CELLS, count = buildingstm:LineCells()
			local OUT = {}
			for n = 1, count do
				OUT[n] = CELLS[n]
			end
			return OUT
		end

		local function finish(unitID)
			SgoTeam.finished(world, unitID)
			buildingstm:Update()
		end

		-- the base at 384, 384 (our start); the enemy start at 896, 640 (east and south of it); the map 1024 x 768
		-- 4, 5 and 6 free (order 53): 4 and 6 ahead of the line, 5 behind it
		before_each(function()
			load({
				{ x = 700, y = 10, z = 300 },
				{ x = 500, y = 10, z = 700 },
				{ x = 200, y = 10, z = 200 },
				{ x = 900, y = 10, z = 600 },
				{ x = 300, y = 10, z = 500 },
				{ x = 1000, y = 10, z = 300 },
			})
			world.ai.enemyam.STARTS = { [ENEMY] = world.starts[ENEMY] }
			world.ai.alliesam.TEAMS = { TEAM }
			world.ai.alliesam.STARTS = { [TEAM] = world.starts[TEAM] }
			world.env.DebugGM.BLACKBOX = true
			build(101, "armmex", 700, 300, true)
			build(102, "armmex", 500, 700, true)
			build(103, "armmex", 200, 200, true)
			SgoTeam.place(world, 104, "armllt", 1, 800, 500)
		end)

		it(
			"joins the points with none ahead within 45 degrees, from edge to edge: the cells it goes through",
			function()
				buildingstm:Update()
				assert.same({ cell(4, 1), cell(4, 2), cell(4, 3), cell(3, 3) }, cellsOf()) -- the tower alone, finished
				for id = 101, 104 do
					finish(id)
				end
				-- 101 and 103 are behind the tower: the line goes from the edge (1023, 54) to the tower, to 102, to
				-- the edge (466, 767); the corner of the cell 4, 3 it cuts is shorter than a step, a quarter of a cell
				assert.same({ cell(4, 1), cell(4, 2), cell(3, 3), cell(2, 3) }, cellsOf())
				local x, z = buildingstm:ClosestFront(900, 100)
				assert.same({ 896, 128 }, { x, z })
				local LINES = {}
				for _, line in ipairs(world.echoes) do
					LINES[#LINES + 1] = string.find(line, " line points=", 1, true) and line or nil
				end
				-- one when the cells change: the extractor 103 came after them, behind
				assert.truthy(
					string.find(
						LINES[#LINES],
						"line points=3 on=2 cells=4 uncovered=4 enemy=896,640 known=yes",
						1,
						true
					)
				)
			end
		)

		it("is made again when an extractor dies", function()
			for id = 101, 104 do
				finish(id)
			end
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 104))
			world.units[104] = nil
			buildingstm:Update()
			-- 101 is on the line now: from the edge, 101, 102, the edge
			assert.same({ cell(4, 1), cell(3, 1), cell(3, 2), cell(3, 3), cell(2, 3) }, cellsOf())
		end)

		it("is made again for an extractor or a tower of the alliance, not of the enemy", function()
			local function dirty(name, teamId, event) -- the event of a building of the team asks for the line again
				SgoTeam.place(world, 300, name, 1, 600, 400, teamId)
				buildingstm.lineDirty = false
				buildingstm[event](buildingstm, SgoTeam.engineUnit(world, 300))
				return buildingstm.lineDirty
			end
			for _, name in ipairs({ "armmex", "armllt" }) do
				for _, event in ipairs({ "UnitBuilt", "UnitDead" }) do
					assert.is_true(dirty(name, TEAM, event))
					assert.is_true(dirty(name, TEAM + 1, event))
					assert.is_false(dirty(name, ENEMY, event))
				end
			end
		end)

		it("takes a commander that expands or is the static as a point only ahead of it (order 49)", function()
			for id = 101, 104 do
				finish(id)
			end
			local alliesam = world.ai.alliesam
			local function state() -- the points, and 630, 630 behind the line
				local passed = buildingstm:BehindLine(630, 630)
				return { buildingstm.pointCount, passed }
			end
			alliesam.CommanderAt = world.env.AlliesAM.CommanderAt
			buildingstm.FootPart = function() -- before the middle (order 75)
				return 0.4
			end
			assert.same({ 4, false }, state())
			alliesam:CommanderAt(TEAM, 640, 640) -- ahead of the line between the tower and 102: on it now
			assert.same({ 5, true }, state())
			alliesam:CommanderAt(TEAM, 384, 384) -- behind: the line does not go back
			assert.same({ 4, false }, state())
			alliesam:CommanderAt(TEAM, nil, nil) -- it helps, or dead
			assert.same({ 4, false }, state())
		end)

		it("takes a commander as a point only before the middle, p under 0.5 (order 75)", function()
			for id = 101, 104 do
				finish(id)
			end
			local alliesam, p = world.ai.alliesam, 0.49
			buildingstm.FootPart = function()
				return p
			end
			local function points() -- the points with the commander ahead of the line at 640, 640
				alliesam.commanderVersion = alliesam.commanderVersion + 1
				buildingstm:Update()
				return buildingstm.pointCount
			end
			alliesam.CommanderAt = world.env.AlliesAM.CommanderAt
			alliesam:CommanderAt(TEAM, 640, 640)
			assert.are.equal(5, points()) -- p 0.49: a point
			p = 0.5
			assert.are.equal(4, points()) -- at the middle: not a point
			p = nil
			assert.are.equal(5, points()) -- p unknown: a point, as before
		end)

		-- order 53 (pandaro: past the line an extractor is not safe, it goes with the push)
		it("gives a builder only the spots and the geo spots behind it, any without it", function()
			for id = 101, 104 do
				finish(id)
			end
			buildingstm.GEOS, buildingstm.GEO_STATE = { { x = 900, y = 10, z = 600 } }, { 0 }
			assert.same(
				{ 5, nil },
				{ buildingstm:ClosestSpot(COMMANDER, 850, 560), buildingstm:FreeGeo(COMMANDER, 850, 560) }
			)
			local SAFE = { 4, 5 }
			assert.same({ 1, 5 }, { world.ai.placementtm:behindLine(SAFE, 2), SAFE[1] })
			local OUT = {} -- the commander expander (CommanderB:expand, Spots): the spot ahead too
			buildingstm:Spots(COMMANDER, 850, 560, OUT)
			assert.equal(4, OUT[1])
			buildingstm.BehindLine = function() end -- no line (and the whole map our area: MayWork asks the line out of it)
			buildingstm.InArea = function()
				return true
			end
			assert.same(
				{ 4, 1, 900, 600 },
				{ buildingstm:ClosestSpot(COMMANDER, 850, 560), buildingstm:FreeGeo(COMMANDER, 850, 560) }
			)
			SAFE = { 4, 5 }
			assert.equal(2, world.ai.placementtm:behindLine(SAFE, 2))
		end)

		-- order 89 (pandaro: the expansion past the line again): the rules of order 74, whatever the army
		it("gives an expander a free spot past the line with an army alive and no push, by the boldness", function()
			for id = 101, 104 do
				finish(id)
			end
			SgoTeam.place(world, 300, "armpw", TEAM, 600, 400)
			SgoTeam.finished(world, 300)
			SgoTeam.place(world, 301, "armck", TEAM, 850, 560)
			world.ai.tactictm.army = "line"
			local grid, bold = world.ai.gridgm, 0
			buildingstm.FootPart = function(_, i) -- p grows across
				return grid.CELLS[i].POS.x / 1000
			end
			world.ai.controlam.BoldNow = function()
				return bold
			end
			local EXPANDER = { id = 301, UNIT = world.ai.armygm.UNITS.armck, post = "expansion" }
			local function nextMex()
				local key, x, z = world.ai.placementtm:nextMex(EXPANDER, ids.armmex)
				buildingstm:Release(key, 301)
				return { key, x, z }
			end
			assert.is_nil(world.ai.tactictm.PUSH)
			assert.is_false(buildingstm:BehindLine(900, 600))
			assert.same({ -5, 300, 500 }, nextMex()) -- the boldness 0: behind the line only
			bold = 1
			assert.same({ -4, 900, 600 }, nextMex())
		end)

		it("writes a line mexbold for a spot taken past the line, only with the black box on", function()
			for id = 101, 104 do
				finish(id)
			end
			buildingstm.BoldReach = function()
				return true
			end
			local function lines() -- the lines mexbold written when the spot 4 is taken
				local count = 0
				local before = #world.echoes
				buildingstm:Release(buildingstm:TakeSpot(4, ids.armmex, 301), 301)
				for n = before + 1, #world.echoes do
					count = count + (string.find(world.echoes[n], " mexbold spot=4 ", 1, true) and 1 or 0)
				end
				return count
			end
			assert.equal(1, lines())
			world.env.DebugGM.BLACKBOX = false
			assert.equal(0, lines())
		end)

		it("takes the spot of a push arrived as a point only ahead of it, until the push ends", function()
			for id = 101, 104 do
				finish(id)
			end
			local alliesam = world.ai.alliesam
			alliesam.PushAt = world.env.AlliesAM.PushAt
			local function state() -- the spot for a builder at 850, 560 (the line made again first), and the points
				local k = buildingstm:ClosestSpot(COMMANDER, 850, 560)
				return { k, buildingstm.pointCount }
			end
			assert.same({ 5, 4 }, state())
			alliesam:PushAt(TEAM, 1000, 700) -- ahead: the line goes past the spot 4
			assert.same({ 4, 5 }, state())
			alliesam:PushAt(TEAM, nil, nil) -- the push ends: the line goes back
			assert.same({ 5, 4 }, state())
			alliesam:PushAt(TEAM, 384, 384) -- behind: not a point
			buildingstm:Update()
			assert.equal(4, buildingstm.pointCount)
		end)

		it("keeps the extractor finished on the spot of a push after it ends: a point by itself", function()
			for id = 101, 104 do
				finish(id)
			end
			local alliesam = world.ai.alliesam
			alliesam.PushAt = world.env.AlliesAM.PushAt
			assert.is_false(buildingstm:BehindLine(850, 560))
			alliesam:PushAt(TEAM, 900, 600) -- arrived at the spot 4
			assert.is_true(buildingstm:BehindLine(850, 560))
			build(105, "armmex", 900, 600, true)
			finish(105)
			alliesam:PushAt(TEAM, nil, nil) -- the push done
			assert.same({ true, 5 }, { buildingstm:BehindLine(850, 560), buildingstm.pointCount })
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 105)) -- the extractor dies: the line goes back
			world.units[105] = nil
			assert.is_false(buildingstm:BehindLine(850, 560))
		end)

		it(
			"gives a push the spots past it, by their distance from the group: of the enemy too, not of an ally",
			function()
				for id = 101, 104 do
					finish(id)
				end
				local OUT = {}
				assert.same({ 2, 4, 6 }, { buildingstm:PushSpots(COMMANDER, 384, 384, 850, 560, OUT), unpack(OUT) })
				assert.same({ 2, 6, 4 }, { buildingstm:PushSpots(COMMANDER, 384, 384, 1000, 200, OUT), unpack(OUT) })
				world.spotStates[buildingstm.SPOTS[4]] = "enemy" -- the push destroys it
				world.spotStates[buildingstm.SPOTS[6]] = "ally"
				assert.same({ 1, 4 }, { buildingstm:PushSpots(COMMANDER, 384, 384, 850, 560, OUT), unpack(OUT) })
				world.spotStates[buildingstm.SPOTS[6]] = nil
				world.ai.enemyam.ThreatParts = function(_, _, i) -- an enemy tower known covers 4: still one (order 56)
					return i == world.grid:RawPosToIndex(900, 600) and 100 or 0, 0
				end
				assert.same({ 2, 4, 6 }, { buildingstm:PushSpots(COMMANDER, 384, 384, 850, 560, OUT), unpack(OUT) })
				buildingstm.InLane = function(_, x)
					return x < 950
				end
				assert.same({ 1, 4 }, { buildingstm:PushSpots(COMMANDER, 384, 384, 850, 560, OUT), unpack(OUT) })
			end
		)

		it("faces the mirror of the allies through the middle of the map without enemies known", function()
			world.ai.enemyam.STARTS = {}
			buildingstm:Update()
			local grid = world.grid
			local enemy = { buildingstm.enemyX, buildingstm.enemyZ, buildingstm.enemyKnown }
			assert.same({ grid.elmoMapSizeX - 384, grid.elmoMapSizeZ - 384, false }, enemy)
		end)
	end)

	-- order 43: the area and the lane of every team; the section of the line between the cuts of the areas
	-- order 83 (pandaro): the areas of order 43 suspended (AREAS_ON false); the territory is born from the buildings
	-- (ControlAM: world.lanes, world.held of SgoTeam)
	describe("the territory, with the areas off", function()
		local PINNED = SgoTeam.PINNED["buildings_line.lua"]

		local function cellsOf()
			local CELLS, count = buildingstm:LineCells()
			local OUT = {}
			for n = 1, count do
				OUT[n] = CELLS[n]
			end
			return OUT
		end

		-- the world of the line: the base at 384, 384, the enemy at 896, 640; the tower at 800, 500
		before_each(function()
			SgoTeam.PINNED["buildings_line.lua"] = nil
			load({ { x = 100, y = 10, z = 100 }, { x = 600, y = 10, z = 100 }, { x = 900, y = 10, z = 600 } })
			SgoTeam.PINNED["buildings_line.lua"] = PINNED
			world.ai.enemyam.STARTS = { [ENEMY] = world.starts[ENEMY] }
			world.ai.alliesam.TEAMS = { TEAM }
			world.ai.alliesam.STARTS = { [TEAM] = world.starts[TEAM] }
			world.ai.alliesam.DEAD = {}
			world.env.DebugGM.BLACKBOX = true
			SgoTeam.place(world, 104, "armllt", 1, 800, 500)
			world.lanes, world.held = {}, {}
		end)

		it("is off in the game", function()
			assert.is_false(world.env.BuildingsTM.AREAS_ON)
		end)

		it("has the lane and the area of the cells of the team and of its border; held for the area", function()
			world.lanes[cell(2, 1)] = 0 -- of an ally, not on our border
			world.lanes[cell(3, 1)] = 2 -- of an ally, on our border: of both
			world.held[cell(4, 1)] = false -- of our lane, the enemy closer
			buildingstm:Update()
			assert.is_true(buildingstm:InLane(100, 100) and buildingstm:InArea(100, 100))
			assert.is_false(buildingstm:InLane(300, 100) or buildingstm:InArea(300, 100))
			assert.is_true(buildingstm:InLane(600, 100) and buildingstm:InArea(600, 100))
			assert.is_true(buildingstm:InLane(900, 100))
			assert.is_false(buildingstm:InArea(900, 100))
			assert.is_true(buildingstm:MayWork(100, 100) and buildingstm:MayWork(600, 100))
			assert.is_false(buildingstm:MayWork(300, 100)) -- the ally's: not ours, nor the area
			-- not held: by the line, as before (BehindLine); the tower alone is the line, 900, 100 is behind it
			assert.is_true(buildingstm:BehindLine(900, 100))
			assert.is_true(buildingstm:MayWork(900, 100))
			world.held[cell(4, 3)] = false
			assert.is_false(buildingstm:BehindLine(1000, 700))
			assert.is_false(buildingstm:MayWork(1000, 700)) -- not held, past the line
		end)

		-- order 88 (pandaro): the section goes from an extractor to an extractor. The teams at z 128, 384 and 640 on the
		-- west, the enemy on the east: across is z. The extractors at x 600, so all of them on the line
		describe("the sections", function()
			local STARTS = { [TEAM] = { x = 128, z = 128 }, [TEAM + 1] = { x = 128, z = 640 } }

			local function cuts(teams) -- the section of every team: its cuts, that every team makes from the same data
				world.ai.enemyam.STARTS = { [ENEMY] = { x = 896, z = 384 } }
				world.ai.alliesam.TEAMS = teams
				world.ai.alliesam.STARTS = STARTS
				world.ai.alliesam.commanderVersion = 0
				local OUT = {}
				for n, team in ipairs(teams) do
					buildingstm.teamId, buildingstm.lineDirty = team, true
					buildingstm:Update()
					OUT[n] = { buildingstm.cutLow, buildingstm.cutHigh }
				end
				return OUT
			end

			local function mexes(LIST) -- z and team of every extractor
				for n, MEX in ipairs(LIST) do
					SgoTeam.place(world, 200 + n, "armmex", 1, 600, MEX[1], MEX[2])
				end
			end

			before_each(function()
				world.units[104] = nil
			end)

			it("overlap from the last extractor of the first to the first of the second", function()
				mexes({ { 200, TEAM }, { 300, TEAM }, { 450, TEAM + 1 }, { 550, TEAM + 1 } })
				local EDGE = math.huge
				assert.same({ { -EDGE, 450 }, { 300, EDGE } }, cuts({ TEAM, TEAM + 1 }))
				buildingstm.teamId, buildingstm.lineDirty = TEAM, true
				assert.is_true(buildingstm:BehindLine(100, 100))
				assert.same({ true, false }, { buildingstm:InPart(900, 400), buildingstm:InPart(900, 500) })
				assert.same({ cell(3, 1), cell(3, 2) }, cellsOf())
			end)

			it("the team in the middle with no extractor on the line has one", function()
				STARTS[TEAM + 2] = { x = 128, z = 384 }
				mexes({ { 200, TEAM }, { 300, TEAM }, { 550, TEAM + 1 } })
				local OUT = cuts({ TEAM, TEAM + 2, TEAM + 1 })
				STARTS[TEAM + 2] = nil
				assert.same({ { -math.huge, 384 }, { 300, 550 }, { 384, math.huge } }, OUT)
			end)

			it("extractors crossed: no stretch of nobody", function()
				mexes({ { 200, TEAM + 1 }, { 300, TEAM }, { 400, TEAM + 1 }, { 500, TEAM } })
				local OUT = cuts({ TEAM, TEAM + 1 })
				assert.same({ { -math.huge, 640 }, { 128, math.huge } }, OUT)
				assert.is_true(OUT[1][2] >= OUT[2][1])
			end)
		end)

		it("writes the cells of the territory and of its border in the line area a minute", function()
			world.territoryCells = { 9, 2 }
			world.frame = 1800
			buildingstm:Update()
			local last
			for _, line in ipairs(world.echoes) do
				last = string.find(line, " area event=minute", 1, true) and line or last
			end
			assert.truthy(last and string.find(last, "spots=3 in=0 out=0 cells=9 border=2", 1, true))
		end)
	end)

	describe("the areas", function()
		local ALLY = TEAM + 1

		local function cellsOf()
			local CELLS, count = buildingstm:LineCells()
			local OUT = {}
			for n = 1, count do
				OUT[n] = CELLS[n]
			end
			return OUT
		end

		local function lastArea()
			local last
			for _, line in ipairs(world.echoes) do
				last = string.find(line, " area event=made", 1, true) and line or last
			end
			return last
		end

		-- we at 128, 128 and the ally at 128, 640 on the west, the enemy at 896, 384: the way is east, across is z. Our
		-- half is the columns 0 and 1 (no ground linked: in a straight line). One spot in the cells of z 128 and 384,
		-- two in the ones of z 640: the cut goes from 256 to 448, where the spots are half and half
		before_each(function()
			load({
				{ x = 100, y = 10, z = 100 },
				{ x = 300, y = 10, z = 400 },
				{ x = 100, y = 10, z = 600 },
				{ x = 300, y = 10, z = 700 },
			})
			world.ai.enemyam.STARTS = { [ENEMY] = { x = 896, z = 384 } }
			world.ai.alliesam.TEAMS = { TEAM, ALLY }
			world.ai.alliesam.STARTS = { [TEAM] = { x = 128, z = 128 }, [ALLY] = { x = 128, z = 640 } }
			world.ai.alliesam.DEAD = {}
			world.env.DebugGM.BLACKBOX = true
			SgoTeam.place(world, 104, "armllt", 1, 700, 200)
		end)

		it("cuts our half by cells and spots between the starts: the area, the lane, the section", function()
			buildingstm:Update()
			assert.truthy(string.find(lastArea(), "area event=made cells=4 spots=2 cuts=edge,448 teams=2", 1, true))
			assert.is_true(buildingstm:InArea(300, 400))
			assert.is_false(buildingstm:InArea(100, 600)) -- the ally's
			assert.is_false(buildingstm:InArea(900, 100)) -- the enemy half
			assert.is_true(buildingstm:InLane(900, 100)) -- the lane goes from edge to edge
			assert.is_false(buildingstm:InLane(900, 600))
			-- the line is the tower, across from edge to edge at x 700: our section is the cells of z under 448
			assert.same({ cell(3, 1), cell(3, 2) }, cellsOf())
		end)

		-- order 57-bis: AREA of buildings_tm.lua (a list of work) wrote over the area: the cells of low numbers went
		it("keeps its area when cells open (addArea): the cell of our start, the first, stays", function()
			buildingstm:Update()
			local BEFORE = {}
			for i in pairs(buildingstm.AREA) do
				BEFORE[i] = true
			end
			buildingstm:addArea(cell(1, 1), 2, 0)
			assert.same(BEFORE, buildingstm.AREA)
			assert.is_true(buildingstm:InArea(100, 100))
		end)

		it("works in its lane, in its area or behind the line", function()
			buildingstm:Update()
			assert.is_true(buildingstm:MayWork(300, 100))
			assert.is_true(buildingstm:MayWork(600, 100)) -- past the middle, behind the line
			assert.is_false(buildingstm:MayWork(800, 100)) -- past the line
			assert.is_false(buildingstm:MayWork(100, 700)) -- the lane of the ally
		end)

		it("takes an extractor past the line by the boldness (order 74)", function()
			buildingstm:Update()
			local grid, bold = world.ai.gridgm, 0
			buildingstm.FootPart = function(_, i) -- p grows across
				return grid.CELLS[i].POS.x / 1000
			end
			world.ai.controlam.BoldNow = function()
				return bold
			end
			local lineX, lineZ = buildingstm:ClosestFront(800, 100)
			local pLine = buildingstm:FootPart(grid:RawPosToIndex(lineX, lineZ))
			local need = (buildingstm:FootPart(grid:RawPosToIndex(800, 100)) - pLine) / (1 - pLine)
			assert.is_true(need > 0)
			assert.is_false(buildingstm:MexMayWork(800, 100)) -- boldness 0: as before
			bold = need - 0.01
			assert.is_false(buildingstm:MexMayWork(800, 100))
			bold = need
			assert.is_true(buildingstm:MexMayWork(800, 100))
			assert.is_true(buildingstm:MayWork(300, 100) and buildingstm:MexMayWork(300, 100))
			bold = 1
			assert.is_false(buildingstm:MexMayWork(100, 700)) -- the lane of the ally, never
		end)

		it(
			"is made again when a team of the alliance dies: alone, all our half (the cell of 384, 640 is as far from the enemy: not ours) and all the map",
			function()
				buildingstm:Update()
				world.ai.alliesam.DEAD[ALLY] = true
				world.ai.alliesam.round = 2
				buildingstm:Update()
				assert.truthy(
					string.find(lastArea(), "area event=made cells=5 spots=3 cuts=edge,edge teams=1", 1, true)
				)
				assert.is_true(buildingstm:InArea(100, 600))
				assert.is_true(buildingstm:InLane(900, 600))
				-- the way is from our start now: the line turns, and it is all ours
				assert.same({ cell(3, 1), cell(3, 2), cell(3, 3), cell(2, 3) }, cellsOf())
			end
		)

		it("draws the border of its lane across the map, once (order 43, DebugGM.LINES.front)", function()
			local LINES = {}
			local Spring = world.env.Spring
			Spring.MarkerAddLine = function(ax, _, az, bx, _, bz)
				LINES[#LINES + 1] =
					{ math.floor(ax + 0.5), math.floor(az + 0.5), math.floor(bx + 0.5), math.floor(bz + 0.5) }
			end
			Spring.MarkerAddPoint, Spring.MarkerErasePosition = function() end, function() end
			world.env.DebugGM.LINES.front = true
			buildingstm:Update()
			local lanes = {}
			for _, LINE in ipairs(LINES) do
				lanes[#lanes + 1] = LINE[2] == 448 and LINE[4] == 448 and LINE or nil
			end
			assert.same({ { 1, 448, 1023, 448 } }, lanes) -- across is z: the cut at 448, from edge to edge
		end)

		it("is not made again at another round with the same teams", function()
			buildingstm:Update()
			local count = #world.echoes
			world.ai.alliesam.round = 2
			buildingstm:Update()
			for n = count + 1, #world.echoes do
				assert.falsy(string.find(world.echoes[n], " area event=made", 1, true))
			end
		end)
	end)
end)
