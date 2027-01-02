---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local TEAM, ENEMY = SgoTeam.TEAM, SgoTeam.ENEMY_TEAM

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

		it("lose two places at most where a nano turret never fits", function()
			local buildgm, placesgm = world.ai.buildgm, world.ai.placesgm
			local sitesIn = buildgm.SitesIn
			function buildgm:SitesIn(defID, ...)
				return defID == ids.armnanotc and 0 or sitesIn(self, defID, ...)
			end
			local all = placesgm.WEST + placesgm.EAST + placesgm.NORTH + placesgm.SOUTH
			local PLACES, x = placesgm:Places("solar", ids.armsolar, cell(2, 2), all, true)
			assert.are.equal(9, #placesgm:Places("solar", ids.armsolar, cell(2, 2), all) / 2)
			assert.are.equal(7, #PLACES / 2)
			assert.is_nil(x)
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

		it("are made the first time asked for, once, and are the same whatever was asked before", function()
			local buildgm, asked = world.ai.buildgm, 0
			local SitesIn = buildgm.SitesIn
			buildgm.SitesIn = function(...)
				asked = asked + 1
				return SitesIn(...)
			end
			local KINDS = { solar = ids.armsolar, wind = ids.armwin, nano = ids.armnanotc, lab = ids.armlab }
			local function all(from, to, step, withNano) -- of every cell in that order, by a new PlacesGM
				local placesgm = setmetatable({}, { __index = world.env.PlacesGM })
				placesgm.ai = world.ai
				placesgm:Init()
				assert.equal(0, asked)
				local ALL = {}
				for i = from, to, step do
					for role, defID in pairs(KINDS) do
						if withNano then
							placesgm:Places(role, defID, i, 0, true)
						end
						ALL[role .. i] = { unpack(placesgm:Places(role, defID, i)) }
						local before = asked
						assert.same(ALL[role .. i], placesgm:Places(role, defID, i))
						assert.equal(before, asked)
					end
				end
				asked = 0
				return ALL
			end
			local area = world.grid.gridArea
			assert.same(all(1, area, 1, false), all(area, 1, -1, true))
			buildgm.SitesIn = SitesIn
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

		it("of the energy joined to another give as free the places that they give to a builder", function()
			local i = cell(2, 2)
			world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER)
			buildingstm:open(cell(1, 2), "solar", ids.armsolar)
			local LIST, FREE, TAKEN = {}, {}, {}
			for k = 1, buildingstm:FreePlaces({ i }, 1, ids.armsolar, 384, 384, LIST) do
				FREE[k] = { i * 256 + LIST[k].n, LIST[k].x, LIST[k].z }
			end
			for n = 1, 4 do
				TAKEN[n] = { buildingstm:takePlace(i, buildingstm.OPEN:Get(i), 101 + n) }
			end
			assert.are.equal(3, #FREE) -- the row that the new layout added, not the place of the nano turret
			assert.are.same({ FREE[1], FREE[2], FREE[3], {} }, TAKEN)
		end)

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

	-- order 61 (pandaro): a place of a lab only if from the point out of its door its builder (order 145) reaches the middle
	-- of the map (512, 384). The cell 2, 2: its door to the east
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

		it(
			"no door reaches the middle: a line labways, what the best one reaches of the spots and what the middle",
			function()
				CLOSED.bot = true
				world.ai.mapgm.NetworkShare = function(_, _, x)
					return 0, x == 512 and 0.1 or 0.6
				end
				buildingstm:labExits(cell(2, 2), ids.armlab)
				buildingstm:labExits(cell(2, 2), ids.armlab)
				local FOUND = {}
				for _, line in ipairs(world.echoes) do
					FOUND[#FOUND + 1] = line:match(" labways (.*)$")
				end
				local text = "cell=%d lab=armlab mtype=bot places=%d spots=0.60 middle=0.10"
				assert.same({ text:format(cell(2, 2), #PLACES / 2) }, FOUND)
			end
		)

		it(
			"the middle closed on its own: a door that reaches the base of an enemy, as our start does (order 149 bis)",
			function()
				local baseX, baseZ = 900, 700
				world.ai.enemyam.ENEMY_TEAMS = { [5] = true }
				world.ai.enemyam.Base = function()
					return baseX, baseZ
				end
				local stuckX, stuckZ = door(1)
				world.ai.mapgm.Reachable = function(_, _, x1, z1, x2, z2)
					return x2 == baseX and z2 == baseZ and not (x1 == stuckX and z1 == stuckZ)
				end
				local OPENS = buildingstm:labExits(cell(2, 2), ids.armlab)
				assert.same({ false, true }, { OPENS[1], OPENS[2] })
			end
		)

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

		-- order 145, S2
		it("is good if the builder of the lab gets out, whatever the others do; not if it does not", function()
			local UNITS = world.ai.armygm.UNITS
			local own, other = UNITS.armck, { defId = 9001, name = "armamph", mtype = "amp" }
			UNITS.armamph, world.DEFS[ids.armlab].BUILDS = other, { "armamph", "armck", "armpw" }
			world.ai.lotsgm.Candidates = function(_, labDefId, purpose)
				return labDefId == ids.armlab and purpose == "builder" and { own.defId } or nil
			end
			CLOSED.amp = true
			assert.is_true(buildingstm:canOpen(cell(2, 2), "lab", ids.armlab, COMMANDER))
			buildingstm.LAB_EXITS = {}
			CLOSED.amp, CLOSED[own.mtype] = nil, true
			assert.is_false(buildingstm:canOpen(cell(2, 2), "lab", ids.armlab, COMMANDER))
		end)

		-- order 145, S5: from the door (x 400 at least) to the far side of the cell 3, 2 (768), 32 wide
		describe("with nothing of ours on it", function()
			local first, second ---@type number, number the z of the first two places, of the same column

			before_each(function()
				first, second = PLACES[2], PLACES[4]
				assert.are_not.equal(first, second)
			end)

			local function site()
				if buildingstm:canOpen(cell(2, 2), "lab", ids.armlab, COMMANDER) then
					buildingstm:open(cell(2, 2), "lab", ids.armlab)
					local _, x, z = buildingstm:takePlace(cell(2, 2), buildingstm.OPEN:Get(cell(2, 2)), 100)
					return x, z
				end
			end

			it("an extractor is there: the next place", function()
				build(31, "armmex", 600, first)
				assert.are.same({ PLACES[3], second }, { site() })
			end)

			it("an extractor before every door, of an ally too: the cell is not for a lab", function()
				build(31, "armmex", 600, first)
				SgoTeam.place(world, 32, "armmex", 1, 740, second, TEAM + 1)
				assert.is_nil(site())
			end)

			it("a builder goes to build there: the next place", function()
				world.ai.alliesam:Promise(TEAM, 40, 600, first, 40, 40, 100, nil, ids.armsolar)
				assert.are.same({ PLACES[3], second }, { site() })
			end)

			it("something at the side of it, or past the cell before the door: the first place", function()
				build(31, "armmex", 600, first - 32)
				build(32, "armmex", 784, first)
				assert.are.same({ PLACES[1], first }, { site() })
			end)

			it("a metal spot is there, with nothing on it: the next place", function()
				load({ { x = 600, y = 0, z = first } })
				assert.are.same({ PLACES[3], second }, { site() })
			end)

			it("the lab is there: no extractor nor solar before its door, both at the side", function()
				load({ { x = 600, y = 0, z = 320 }, { x = 600, y = 0, z = 480 } })
				local OUT, CON = {}, world.ai.armygm.UNITS.armck
				assert.equal(2, buildingstm:Spots(CON, 50, 50, OUT))
				build(31, "armlab", 432, 320).facing = 1
				assert.equal(1, buildingstm:Spots(CON, 50, 50, OUT))
				assert.equal(480, world.ai.mapgm.METALS[OUT[1]].z)
				buildingstm:open(cell(3, 2), "solar", ids.armsolar)
				local CELL, seen = buildingstm.OPEN:Get(cell(3, 2)), 0
				for n = 1, CELL.base do
					local x, z = CELL.PLACES[2 * n - 1], CELL.PLACES[2 * n]
					local free = buildingstm:allowed(cell(3, 2), CELL, n, x, z, ids.armsolar)
					assert.equal(math.abs(z - 320) >= 16 + 40, free)
					seen = seen + (free and 1 or 0)
				end
				assert.is_true(seen > 0 and seen < CELL.base)
			end)

			it("the lab is promised to its builder: the same", function()
				load({ { x = 600, y = 0, z = 320 } })
				world.ai.alliesam:Promise(TEAM, 40, 432, 320, 48, 48, 100, nil, ids.armlab)
				assert.equal(0, buildingstm:Spots(world.ai.armygm.UNITS.armck, 50, 50, {}))
			end)

			it("a lab of planes has none", function()
				world.exitWidth = 0
				build(31, "armmex", 600, first)
				assert.are.same({ PLACES[1], first }, { site() })
			end)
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

		it("where an order failed is not given, whatever the time, but as the last choice", function()
			local key = world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER)
			buildingstm:Release(key, 101)
			buildingstm:Failed(key, 101)
			assert.are_not.equal(key, world.ai.placementtm:Place("solar", ids.armsolar, 102, COMMANDER))
			world.frame = 1000000
			assert.are_not.equal(key, world.ai.placementtm:Place("solar", ids.armsolar, 103, COMMANDER))
			buildingstm:LastChoice(1, { [key] = true }) -- the ones that the builder has not tried
			assert.is_true(buildingstm:isFailed(key))
			buildingstm:LastChoice(1, {})
			assert.is_false(buildingstm:isFailed(key))
			buildingstm:LastChoice(2)
			assert.are.equal(key, world.ai.placementtm:Place("solar", ids.armsolar, 104, COMMANDER))
		end)

		describe("where an order failed is as the others again", function()
			local key, x, z

			before_each(function()
				key, x, z = world.ai.placementtm:Place("solar", ids.armsolar, 101, COMMANDER)
				buildingstm:Release(key, 101)
				buildingstm:Failed(key, 101)
			end)

			it("when who failed is forgiven, not another builder", function()
				buildingstm:Forgive(102)
				assert.is_true(buildingstm:isFailed(key))
				buildingstm:Forgive(101)
				assert.is_false(buildingstm:isFailed(key))
				assert.is_false(buildingstm:HasFailed())
			end)

			it("when a building of the alliance is finished or dies near it, not a far one nor a unit", function()
				local size = world.grid.gridSize
				for unitID, event in pairs({ [500] = "UnitBuilt", [501] = "UnitDead" }) do
					buildingstm:Failed(key, 101)
					SgoTeam.place(world, unitID, "armck", 1, x + 100, z, 2)
					SgoTeam.place(world, unitID + 10, "armmex", 1, x + size + 1, z, 2)
					SgoTeam.place(world, unitID + 20, "armmex", 1, x + size, z, 2)
					buildingstm[event](buildingstm, SgoTeam.engineUnit(world, unitID))
					buildingstm[event](buildingstm, SgoTeam.engineUnit(world, unitID + 10))
					assert.is_true(buildingstm:isFailed(key))
					buildingstm[event](buildingstm, SgoTeam.engineUnit(world, unitID + 20))
					assert.is_false(buildingstm:isFailed(key))
				end
			end)

			it("when a building of ours is begun on it, not elsewhere", function()
				build(500, "armsolar", x + 80, z, true)
				assert.is_true(buildingstm:isFailed(key))
				build(501, "armsolar", x, z, true)
				assert.is_false(buildingstm:isFailed(key))
			end)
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
			local CELL = buildingstm.OPEN:Get(cell(2, 2))
			local x, z = CELL.PLACES[7], CELL.PLACES[8]
			assert.same({ "trap", "armck" }, { buildingstm:refusal(cell(2, 2), CELL, 4, x, z, ids.armsolar, 0) })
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
		before_each(load)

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

		it("taken in the cell of a lab and released, reach no other cell any more", function()
			local lab, labX, labZ = world.ai.placementtm:Place("lab", ids.armlab, 100, COMMANDER)
			local j = world.grid.NEIGHBOURS4[math.floor(lab / 256)][1]
			local key = world.ai.placementtm:PlaceInLab(ids.armnanotc, 101, labX, labZ, 1)
			assert.is_true(buildingstm:NanoReach(j) < math.huge) -- promised
			buildingstm:Release(key, 101)
			assert.are.equal(math.huge, buildingstm:NanoReach(j))
			assert.are.equal(key, (world.ai.placementtm:PlaceInLab(ids.armnanotc, 102, labX, labZ, 1)))
			assert.is_true(buildingstm:NanoReach(j) < math.huge) -- the same place, taken again
		end)

		it("taken in an outpost opened for one and released, reach no other cell any more", function()
			local BUILDER = world.ai.armygm.UNITS.armck
			local key = world.ai.placementtm:PlaceNear("outpost", ids.armnanotc, 101, BUILDER, 384, 384)
			local i = math.floor(key / 256)
			assert.are.equal(ids.armnanotc, buildingstm.OPEN:Get(i).defID) -- its own places are of nano turrets
			local j = world.grid.NEIGHBOURS4[i][1]
			assert.is_true(buildingstm:NanoReach(j) < math.huge) -- promised
			buildingstm:Release(key, 101)
			assert.are.equal(math.huge, buildingstm:NanoReach(j))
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

		-- order 95: the next extractor asks of the spot it chose alone, not of all
		it("of freeSpot is looked at alone, with the answer of the whole list: cases by chance", function()
			local random, LIST = math.random, {}
			math.randomseed(31)
			for n = 1, 12 do
				LIST[n] = { x = random(20, 1000), y = 10, z = random(20, 740) }
			end
			load(LIST)
			local WAR, CON = world.ai.armygm.UNITS.armwar, world.ai.armygm.UNITS.armck
			local B = { id = 60, UNIT = CON }
			SgoTeam.place(world, 60, "armck", 1, 384, 384)
			local placementtm, controlam = world.ai.placementtm, world.ai.controlam
			local asked, safeAt = 0, controlam.SafeAt ---@type integer, function
			placementtm.safeSpot = function() -- asked only if it is free
				return true
			end
			controlam.SafeAt = function(...)
				asked = asked + 1
				return safeAt(...)
			end
			local function listed(x, z, k) -- the list of all has the spot k
				for n = 1, buildingstm:Spots(CON, x, z, OUT) do
					if OUT[n] == k then
						return true
					end
				end
				return false
			end
			local free, refused = 0, 0
			for case = 1, 400 do
				local x, z = random(1, 1020), random(1, 760)
				world.units[60].x, world.units[60].z = x, z
				world.threat, world.enemies[1], world.enemies[2] = {}, nil, nil
				world.threat[random(world.grid.gridArea)] = random() < 0.5 and 1 or 0
				for n = 1, random(0, 2) do
					world.enemies[n] = { UNIT = WAR, x = random(1, 1020), z = random(1, 760) }
				end
				for k = 1, #LIST do
					world.spotStates[LIST[k]] = random() < 0.2 and "enemy" or nil
					world.unreachable[LIST[k].x .. " " .. LIST[k].z] = random() < 0.1 or nil
				end
				local k = random(#LIST)
				local expected = listed(x, z, k)
				asked = 0
				assert.equal(expected, placementtm:freeSpot(B, x, z, k), "case " .. case)
				assert.is_true(asked <= 1)
				free, refused = free + (expected and 1 or 0), refused + (expected and 0 or 1)
			end
			assert.is_true(free >= 50 and refused >= 50)
		end)

		-- order 95: the extractor, the advanced one, the geothermal, the tower and the radar ask the same
		it("say the same of a place as the geothermal, the upgrades, the cell of an outpost", function()
			local X, Z = 1000, 700
			local CON = world.ai.armygm.UNITS.armck -- a commander counts its own metal
			local WAR, i = world.ai.armygm.UNITS.armwar, world.grid:RawPosToIndex(1000, 700)
			local SPOT = { x = X, y = 10, z = Z }
			buildingstm.GEOS, buildingstm.GEO_STATE = { SPOT }, { 0 }
			local ALL = world.ai.alliesam.ALL
			local function answers()
				local GOT = { false, false, false, false }
				for n = 1, buildingstm:Spots(CON, 384, 384, OUT) do
					GOT[1] = GOT[1] or OUT[n] == 3
				end
				GOT[2] = buildingstm:FreeGeo(CON, 384, 384) == 1
				local POS = world.grid.CELLS[i].POS
				SPOT.x, SPOT.z = X, Z
				GOT[3] = buildingstm:canOpen(i, "outpost", ids.armllt, CON)
				GOT[4] = (world.ai.controlam:SafeTo(CON, 60, POS.x, POS.z))
				return GOT
			end
			SgoTeam.place(world, 60, "armck", 1, 384, 384)
			assert.same({ true, true, true, true }, answers())
			world.enemies[1], world.mobileThreat[i] = { UNIT = WAR, x = X, z = Z }, 270
			assert.same({ false, false, false, false }, answers())
			for n = 1, 2 do -- our army there: before, it opened only the extractors
				SgoTeam.place(world, 60 + n, "armwar", 1, X, Z)
				ALL[#ALL + 1] = { id = 60 + n, team = TEAM + 1, UNIT = WAR, finished = true } -- of an ally
			end
			assert.same({ true, true, true, true }, answers())
			world.threat[i] = 85
			assert.same({ false, false, false, false }, answers())
			world.threat[i], world.threat[world.grid:RawPosToIndex(700, 550)] = nil, 85 -- on the road
			assert.is_nil(buildingstm:FreeGeo(CON, 384, 384))
		end)

		it("are within the reach given", function()
			assert.are.equal(2, buildingstm:Spots(COMMANDER, 384, 384, OUT, 384, 384, 300))
		end)

		it("ask the registers of the buildings only for the spots free and without threat", function()
			local ASKED = {}
			world.ai.ecoam.TakenBy = function(_, _, x, z)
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
			assert.are.same({ "armmex", "ally" }, { world.ai.ecoam:TakenBy(TEAM, 600, 400) })
			world.units[600] = nil
			assert.are.same({ 4, 1 }, { buildingstm:Spots(COMMANDER, 384, 384, OUT), OUT[1] })
			local UNIT = world.DEFS[ids.armmex]
			world.statics[700] = { id = 700, UNIT = UNIT, POS = { x = 400, z = 600 } }
			assert.are.same({ 3, 1, 4, 3 }, { buildingstm:Spots(COMMANDER, 384, 384, OUT), unpack(OUT) })
			assert.are.same({ "armmex", "enemy" }, { world.ai.ecoam:TakenBy(TEAM, 400, 600) })
			world.units[601] = { name = "armmex", team = TEAM, x = 1000, z = 700 } -- ours: on our spots, not here
			assert.is_nil(world.ai.ecoam:TakenBy(TEAM, 1000, 700))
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

		-- order 145, S3: in a match of many alliances the engine's start is not where the commander is born
		it("the base is around the start that AlliesAM says, not the one of the engine", function()
			world.ai.alliesam.Start = function()
				return 896, 640
			end
			assert.are.same({ 896, 640 }, { buildingstm:basePoint() })
		end)

		it("pull the energy towards the extractors near the start", function()
			assert.are.same({ 384, 384 }, { buildingstm:basePoint() })
			buildingstm:TakeSpot(1, ids.armmex, 101)
			assert.are.same({ 492, 392 }, { buildingstm:basePoint() })
			buildingstm:TakeSpot(3, ids.armmex, 102) -- too far from the start
			assert.are.same({ 492, 392 }, { buildingstm:basePoint() })
		end)
	end)

	-- order 122: the free spots asked one by one (SpotFree), against the full list of before, kept here
	-- order 148, 7 (pandaro)
	describe("where a building was destroyed before it was finished", function()
		local SPOTS = { { x = 600, y = 10, z = 400 }, { x = 400, y = 10, z = 600 } }
		local AT ---@type table<integer, number[]?> where an enemy is, as far as we know
		local OUT = {}

		before_each(function()
			load(SPOTS)
			AT = { [900] = { 600, 200 } }
			world.ai.damageam = {
				isHit = function()
					return true
				end,
				LostAt = function()
					return 0
				end,
			}
			world.ai.enemyam.PlaceOf = function(_, unitID)
				local PLACE = AT[unitID]
				return PLACE and PLACE[1], PLACE and PLACE[2], false
			end
			SgoTeam.place(world, 900, "armllt", 1, 600, 200, ENEMY) -- range 400 on the ground
		end)

		local function destroyed(name, x, z, attackerID, finished)
			local unit = build(500, name, x, z, not finished)
			if finished then
				buildingstm:UnitBuilt(SgoTeam.engineUnit(world, 500))
			end
			buildingstm:UnitDamaged(
				SgoTeam.engineUnit(world, 500),
				attackerID and SgoTeam.engineUnit(world, attackerID),
				{}
			)
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 500))
			world.units[500] = nil
			return unit
		end

		local function free() -- the spots free for the commander
			local LIST = {}
			for n = 1, buildingstm:Spots(COMMANDER, 384, 384, OUT) do
				LIST[n] = OUT[n]
			end
			return LIST
		end

		it("a spot is skipped, as the last choice too, till who did it is dead or not known any more", function()
			destroyed("armmex", 600, 400, 900)
			assert.same({ 2 }, free())
			assert.is_nil(buildingstm:TakeSpot(1, ids.armmex, 101))
			assert.is_nil(buildingstm:TakeSpot(1, ids.armmex, 101, true)) -- the next extractor
			assert.is_nil(buildingstm:Retake(-1, ids.armmex, 101)) -- the one after its tower
			assert.is_true(buildingstm:PlaceFailed(1))
			buildingstm:LastChoice(2)
			buildingstm:Forgive(101)
			buildingstm:deadlyTurn()
			assert.same({ 2 }, free())
			local forgiven = buildingstm.forgiven
			AT[900] = nil
			buildingstm:deadlyTurn()
			assert.same({ 1, 2 }, free())
			assert.equal(forgiven + 1, buildingstm.forgiven) -- StaticTM looks again
			assert.equal(-1, (buildingstm:TakeSpot(1, ids.armmex, 101)))
		end)

		it("till who did it is out of reach: its range, or from where it did it if farther", function()
			destroyed("armmex", 600, 400, 900)
			AT[900] = { 600, 1 }
			buildingstm:deadlyTurn()
			assert.same({ 2 }, free())
			AT[900] = { 600, -100 } -- 500 away
			buildingstm:deadlyTurn()
			assert.same({ 1, 2 }, free())
			destroyed("armmex", 600, 400, 900)
			buildingstm:deadlyTurn()
			assert.same({ 2 }, free())
		end)

		it("not one finished, nor by who is not known", function()
			destroyed("armmex", 600, 400, 900, true)
			destroyed("armmex", 600, 400, nil)
			AT[900] = nil
			destroyed("armmex", 600, 400, 900)
			assert.same({ 1, 2 }, free())
		end)

		it("a place in a cell is skipped for every building that would stand on it", function()
			local placementtm = world.ai.placementtm
			local key, x, z = placementtm:Place("solar", ids.armsolar, 101, COMMANDER)
			AT[900] = { x, z + 100 }
			destroyed("armsolar", x, z, 900)
			assert.are_not.equal(key, (placementtm:Place("solar", ids.armsolar, 102, COMMANDER)))
			local CELL = buildingstm.OPEN:Get(math.floor(key / 256))
			assert.is_false(buildingstm:allowed(math.floor(key / 256), CELL, key % 256, x + 16, z, ids.armllt))
			AT[900] = nil
			buildingstm:deadlyTurn()
			assert.is_true(buildingstm:allowed(math.floor(key / 256), CELL, key % 256, x + 16, z, ids.armllt))
			assert.equal(key, (placementtm:Place("solar", ids.armsolar, 103, COMMANDER)))
		end)

		it("the lines deadplace: when it starts, the first time it is skipped, when it is over", function()
			world.env.DebugGM.BLACKBOX = true
			world.echoes = {}
			destroyed("armmex", 600, 400, 900)
			free()
			world.frame = world.frame + 90
			free()
			AT[900] = nil
			buildingstm:deadlyTurn()
			local LINES = {}
			for _, line in ipairs(world.echoes) do
				LINES[#LINES + 1] = line:match(" deadplace (.*)$")
			end
			local where = "key=-1 x=600 z=400 by=armllt byid=900 reach=%d+ "
			assert.equal(3, #LINES)
			assert.truthy(LINES[1]:find("^event=dead " .. where:gsub("%-1", "%%-1") .. "skips=0 secs=0.0$"), LINES[1])
			assert.truthy(LINES[2]:find("^event=skip .* skips=1 secs=0.0$"), LINES[2])
			assert.truthy(LINES[3]:find("^event=free why=gone .* skips=2 secs=3.0$"), LINES[3])
		end)
	end)

	describe("the free spots, against the full list by insertion: cases by chance", function()
		local CON, LIST ---@type table, table[]
		local OUT ---@type integer[]

		-- the free spots by the questions one after the other, each at its place in the list by insertion
		local function oldSpots(UNIT, x, z, cx, cz, reach, unitID)
			local ecoam, mapgm, controlam = world.ai.ecoam, world.ai.mapgm, world.ai.controlam
			local WANTED, DISTANCES = {}, {}
			for k, spot in ipairs(buildingstm.SPOTS) do
				local near = not cx or (spot.x - cx) ^ 2 + (spot.z - cz) ^ 2 <= reach * reach
				local free = near and buildingstm.SPOT_STATE[k] == 0 and ecoam:SpotState(spot) == "free"
				local safe = free and not buildingstm:isFailed(-k) and controlam:SafeAt(UNIT, spot.x, spot.z, unitID)
				if safe and not ecoam:SpotTaken(TEAM, UNIT, x, z, spot, world.frame) then
					if mapgm:Reachable(UNIT.mtype, x, z, spot.x, spot.z) then
						local distance, n = (spot.x - x) ^ 2 + (spot.z - z) ^ 2, #WANTED + 1
						while n > 1 and DISTANCES[n - 1] > distance do
							WANTED[n], DISTANCES[n] = WANTED[n - 1], DISTANCES[n - 1]
							n = n - 1
						end
						WANTED[n], DISTANCES[n] = k, distance
					end
				end
			end
			return WANTED
		end

		-- count spots on a coarse grid: many as far as others, some on the same place
		local function loadSpots(count)
			LIST = {}
			for n = 1, count do
				LIST[n] = { x = 64 * math.random(1, 15), y = 10, z = 64 * math.random(1, 11) }
			end
			load(LIST)
			CON, OUT = world.ai.armygm.UNITS.armck, {}
		end

		local function change(part) -- who has the spots, by chance: a part of them is not free, for each reason
			world.threat, world.unreachable = {}, {}
			for k, spot in ipairs(LIST) do
				world.spotStates[spot] = math.random() < part and "enemy" or nil
				buildingstm.SPOT_STATE[k] = math.random() < part and -900 or 0
				buildingstm.FAILED[-k] = math.random() < part and { builder = 900, x = spot.x, z = spot.z } or nil
				if math.random() < part / 4 then
					world.unreachable[spot.x .. " " .. spot.z] = true
				end
				if math.random() < part / 4 then
					world.threat[world.grid:RawPosToIndex(spot.x, spot.z)] = 1
				end
			end
			world.ai.alliesam:Promise(TEAM + 1, 50, 64 * math.random(1, 15), 64 * math.random(1, 11), 16, 16, 0)
		end

		before_each(function()
			math.randomseed(122)
		end)

		it("are the same, in the same order, within a reach or not", function()
			local some, none = 0, 0
			for case = 1, 300 do
				if case % 20 == 1 then
					loadSpots(case == 1 and 0 or math.random(1, 60))
				end
				change(case % 5 / 5)
				local x, z = 32 * math.random(1, 31), 32 * math.random(1, 23)
				local cx = case % 3 == 0 and 64 * math.random(1, 15) or nil
				local cz, reach = cx and 64 * math.random(1, 11), cx and 64 * math.random(0, 6)
				local WANTED = oldSpots(CON, x, z, cx, cz, reach)
				assert.equal(#WANTED, buildingstm:Spots(CON, x, z, OUT, cx, cz, reach), "case " .. case)
				assert.same(WANTED, OUT, "case " .. case)
				some, none = some + (#WANTED > 1 and 1 or 0), none + (#WANTED == 0 and 1 or 0)
			end
			assert.is_true(some >= 100 and none >= 20)
		end)

		it("from the start are the count of the list up to the most asked", function()
			local BY_COUNT = { less = 0, same = 0, more = 0, zero = 0 }
			for case = 1, 400 do
				if case % 20 == 1 then
					loadSpots(case == 1 and 0 or math.random(1, 24))
				end
				change(case % 5 / 5)
				local x, _, z = world.env.Spring.GetTeamStartPosition(TEAM)
				local count, most = #oldSpots(CON, x, z), math.random(1, 6)
				assert.equal(math.min(count, most), buildingstm:StartSpots(CON, most), "case " .. case)
				local kind = count == 0 and "zero" or count < most and "less" or count == most and "same" or "more"
				BY_COUNT[kind] = BY_COUNT[kind] + 1
			end
			for kind, cases in pairs(BY_COUNT) do
				assert.is_true(cases >= 20, kind)
			end
		end)

		it("from the start are asked only until there are enough", function()
			loadSpots(200)
			SgoTeam.loadLabs(world)
			local managementtm = world.ai.managementtm
			world.ai.builderstm.FACTION = { builder = "armck" }
			local asked, spotState = 0, world.ai.ecoam.SpotState
			world.ai.ecoam.SpotState = function(...)
				asked = asked + 1
				return spotState(...)
			end
			assert.equal(managementtm.SPOTS_COUNTED, managementtm.INPUTS.spots(managementtm))
			assert.equal(managementtm.SPOTS_COUNTED, asked)
		end)

		-- a part of the spots has an extractor of ours, finished or not, one with an advanced one promised
		local function extractors(part)
			for k, spot in ipairs(LIST) do
				local unitID = 2000 + k
				world.units[unitID], buildingstm.UPGRADING[k], buildingstm.FINISHED[unitID] = nil, nil, nil
				if math.random() < part then
					SgoTeam.place(world, unitID, "armmex", 1, spot.x, spot.z)
					buildingstm.SPOT_STATE[k] = unitID
					buildingstm.FINISHED[unitID] = math.random() < 0.9 or nil
					buildingstm.UPGRADING[k] = math.random() < 0.1 and 900 or nil
				end
			end
		end

		local function oldUpgrades(defID, UNIT, x, z)
			local WANTED, DISTANCES, DEFS = {}, {}, world.ai.armygm.DEFS
			for k, spot in ipairs(buildingstm.SPOTS) do
				local state = buildingstm.SPOT_STATE[k]
				local BELOW = state > 0 and buildingstm.FINISHED[state] and DEFS[ids.armmex]
				local lower = BELOW and (BELOW.techLevel or 1) < DEFS[defID].techLevel
				local free = lower and not buildingstm.UPGRADING[k] and not buildingstm:isFailed(-k)
				local safe = free and world.ai.controlam:SafeAt(UNIT, spot.x, spot.z)
				if safe and world.ai.mapgm:Reachable(UNIT.mtype, x, z, spot.x, spot.z) then
					local distance, n = (spot.x - x) ^ 2 + (spot.z - z) ^ 2, #WANTED + 1
					while n > 1 and DISTANCES[n - 1] > distance do
						WANTED[n], DISTANCES[n] = WANTED[n - 1], DISTANCES[n - 1]
						n = n - 1
					end
					WANTED[n], DISTANCES[n] = k, distance
				end
			end
			return WANTED
		end

		-- the empty spots put one by one in the list of the ones to upgrade, after the ones as far
		local GOT ---@type integer[]? the list that Mex2 gives to takeBest
		local function mex2(x, z)
			local placementtm = world.ai.placementtm
			GOT = nil
			placementtm.takeBest = function(_, _, _, _, _, SPOTS, count)
				GOT = { unpack(SPOTS) }
				assert.equal(#GOT, count)
			end
			placementtm:Mex2({ id = 60, UNIT = CON }, ids.armmoho, x, z)
			return GOT or {}
		end

		it(
			"and the ones to upgrade are the same, in the same order, alone and before the empty ones for Mex2",
			function()
				local both = 0
				for case = 1, 300 do
					if case % 20 == 1 then
						loadSpots(case == 1 and 0 or math.random(1, 60))
					end
					change(case % 4 / 8)
					extractors(case % 6 / 5)
					local x, z = 32 * math.random(1, 31), 32 * math.random(1, 23)
					local UPGRADES, EMPTY = oldUpgrades(ids.armmoho, CON, x, z), oldSpots(CON, x, z)
					assert.equal(#UPGRADES, buildingstm:Upgrades(ids.armmoho, CON, x, z, OUT), "case " .. case)
					assert.same(UPGRADES, OUT, "case " .. case)
					for _, k in ipairs(EMPTY) do
						UPGRADES[#UPGRADES + 1] = k
					end
					assert.same(UPGRADES, mex2(x, z), "case " .. case)
					both = both + (#EMPTY > 0 and #UPGRADES > #EMPTY and 1 or 0)
				end
				assert.is_true(both >= 100)
			end
		)

		it("of freeSpot is the only one looked at", function()
			loadSpots(40)
			world.ai.placementtm.safeSpot = function()
				return true
			end
			local looked = {}
			for k, spot in ipairs(LIST) do
				local x = spot.x
				spot.x = nil
				setmetatable(spot, {
					__index = function(_, field)
						looked[k] = true
						return field == "x" and x or nil
					end,
				})
			end
			assert.is_true(world.ai.placementtm:freeSpot({ id = 60, UNIT = CON }, 384, 384, 7))
			assert.same({ [7] = true }, looked)
		end)

		-- the steps of the Lua machine, in hundreds: the same at every run
		local function stepsOf(run)
			local steps = 0
			debug.sethook(function()
				steps = steps + 1
			end, "", 100)
			run()
			debug.sethook()
			return steps
		end

		it("cost less than three times as much with twice the spots, the farthest first", function()
			local function costs(count)
				loadSpots(count)
				world.ai.ecoam.SpotTaken = function() -- the one of the spec looks at every unit
					return false
				end
				world.ai.alliesam.BeforeDoor = function() -- the same
					return false
				end
				for k, spot in ipairs(LIST) do -- on the diagonal, toward the corner of the builder
					spot.x, spot.z = 700 - 600 * k / count, 700 - 600 * k / count
				end
				local all = stepsOf(function()
					buildingstm:Spots(CON, 50, 50, OUT)
				end)
				assert.equal(count, #OUT)
				for k = 1, count, 2 do
					world.units[2000 + k] = { name = "armmex", team = TEAM, x = LIST[k].x, z = LIST[k].z }
					buildingstm.SPOT_STATE[k], buildingstm.FINISHED[2000 + k] = 2000 + k, true
				end
				local merged = stepsOf(function()
					mex2(50, 50)
				end)
				assert.equal(count, #GOT)
				return all, merged
			end
			local all, merged = costs(500)
			local allTwice, mergedTwice = costs(1000)
			assert.is_true(allTwice < 3 * all, all .. " " .. allTwice)
			assert.is_true(mergedTwice < 3 * merged, merged .. " " .. mergedTwice)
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
end)
