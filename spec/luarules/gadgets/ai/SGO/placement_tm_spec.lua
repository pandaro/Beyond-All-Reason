---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO PlacementTM", function()
	local world ---@type table
	local placementtm ---@type table
	local ids ---@type table<string, integer>

	before_each(function()
		world = SgoTeam.new({
			{ x = 300, y = 10, z = 300 },
			{ x = 500, y = 10, z = 300 },
			{ x = 1000, y = 10, z = 700 },
		})
		ids = world.ids
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		placementtm = world.ai.placementtm
		SgoTeam.place(world, 20, "armck", 1)
		SgoTeam.behaviour(world, 20) -- the side of the team
	end)

	-- order 73 (pandaro): the economy on the free place closest to a nano turret of ours finished
	describe("the economy near the nano turrets (order 73)", function()
		local UNIT, buildingstm, first

		local function nano(unitID, X, Z) -- finished in the cell X, Z of the grid
			SgoTeam.place(world, unitID, "armnanotc", world.grid:GridToIndex(X, Z))
			SgoTeam.finished(world, unitID)
		end

		before_each(function()
			UNIT = world.ai.armygm.UNITS.armck
			buildingstm = world.ai.buildingstm
			assert.is_truthy(placementtm:Place("lab", ids.armlab, 99, UNIT)) -- the first cell of the base
			first = buildingstm:firstCell()
		end)

		it("none without a nano turret finished: nil, nothing taken; no distance", function()
			assert.is_nil(placementtm:EcoPlace("solar", ids.armsolar, 98, UNIT, true))
			assert.equal(-1, world.ai.alliesam:NanoDistance(SgoTeam.TEAM, 500, 500))
		end)

		for _, step in ipairs({ { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } }) do
			it(
				string.format(
					"a nano turret %d, %d cells away: the cell that opens is the closest to it",
					step[1],
					step[2]
				),
				function()
					local X, Z = world.grid:IndexToGrid(first)
					if not world.grid:IsCellInGrid(X + step[1], Z + step[2]) then
						return
					end
					nano(701, X + step[1], Z + step[2])
					local NANO = world.units[701]
					local function away(i) -- the distance from the middle of the cell i to the nano turret
						local POS = world.grid.CELLS[i].POS
						return math.sqrt((POS.x - NANO.x) ^ 2 + (POS.z - NANO.z) ^ 2)
					end
					local least = math.huge
					for k = 1, buildingstm:candidates("solar") do
						local i = buildingstm.CANDIDATES[k]
						if buildingstm:canOpen(i, "solar", ids.armsolar, UNIT) then
							least = math.min(least, away(i))
						end
					end
					local key, x, z = placementtm:EcoPlace("solar", ids.armsolar, 98, UNIT, true)
					assert.is_truthy(key)
					local i = math.floor(key / 256)
					assert.equal("solar", buildingstm.OPEN:Get(i).role)
					assert.near(least, away(i), 1e-9)
					assert.near(
						math.sqrt((x - NANO.x) ^ 2 + (z - NANO.z) ^ 2),
						world.ai.alliesam:NanoDistance(SgoTeam.TEAM, x, z),
						1e-9
					)
				end
			)
		end

		it("the closest cell full: the next one, opened if it is not, near the nano turret too (order 125)", function()
			local OPEN, X, Z = buildingstm.OPEN, world.grid:IndexToGrid(first)
			nano(701, X, Z)
			local function mixed(defID) -- the cell of the place for defID, nil if none
				local key = placementtm:EcoPlace("mix", defID, 98, UNIT)
				return key and math.floor(key / 256)
			end
			local full = mixed(ids.armmakr) -- of the converters: a storage takes an extra place there
			while placementtm:takeNearest({ full }, 1, ids.armmakr, 97, 0, 0) do
			end
			local opened = #OPEN.LIST
			local other = mixed(ids.armmstor)
			assert.is_truthy(other)
			assert.are_not.equal(full, other)
			assert.equal(opened + 1, #OPEN.LIST)
			assert.equal(other, mixed(ids.armmstor)) -- open now: no other one opens
			assert.equal(opened + 1, #OPEN.LIST)
		end)
	end)

	it("the safe spots are reached from the lab, else the start, not from the base (order 125)", function()
		world.ai.tactictm.roadStart = nil -- its own, not the fake
		world.ai.alliesam.STARTS[SgoTeam.TEAM] = { x = 200, z = 200 }
		world.ai.alliesam.Base = function()
			return 310, 310
		end
		local from = nil ---@type number?
		world.ai.mapgm.Reachable = function(_, _, x1, _, x2)
			from = x2 ~= x1 and x1 or from
			return x1 ~= 310
		end
		assert.same({ 3, 200 }, { placementtm:SafeSpots(), from })
		SgoTeam.place(world, 704, "armlab", 1, 420, 300)
		world.ai.labstm.Labs = function()
			return { [704] = { id = 704, ready = true, UNIT = { defId = ids.armlab } } }
		end
		placementtm.safeFrame = -1
		assert.same({ 3, 420 }, { placementtm:SafeSpots(), from })
	end)

	-- S8 (pandaro, 24 December 2026): one rule for the labs of every level
	describe("the place of a lab (LabPlace),", function()
		local builder, buildingstm ---@type table, table
		local TRIED ---@type string[] the nano turrets by which a place was looked for

		local function nano(unitID, X, Z, front) -- finished in the middle of the cell X, Z; of the front: its cell an outpost
			local i = world.grid:GridToIndex(X, Z)
			if front then
				buildingstm:open(i, "outpost", ids.armnanotc)
			end
			SgoTeam.place(world, unitID, "armnanotc", i)
			SgoTeam.finished(world, unitID)
		end

		local function labPlace(name) -- the cell of the place, if a nano turret reaches it, and its distance from unitID
			TRIED = {}
			local key, x, z, reached = placementtm:LabPlace(ids[name], builder)
			assert.is_truthy(key)
			return math.floor(key / 256), reached, x, z, key
		end

		local function away(unitID, x, z)
			return math.sqrt((world.units[unitID].x - x) ^ 2 + (world.units[unitID].z - z) ^ 2)
		end

		before_each(function()
			buildingstm = world.ai.buildingstm
			builder = world.ai.builderstm.BUILDERS[20]
			world.DEFS[ids.armnanotc].buildDistance = 200 -- its cell, or a place on the near side of the next one
			local openLab = placementtm.openLab
			placementtm.openLab = function(self, defID, UNIT, x, z, reach)
				TRIED[#TRIED + 1] = world.grid:RawPosToIndex(x, z)
				return openLab(self, defID, UNIT, x, z, reach)
			end
		end)

		it("without a nano turret finished, is the free one near the base", function()
			SgoTeam.place(world, 701, "armnanotc", world.grid:GridToIndex(4, 3)).beingBuilt = true
			local site = world.grid:RawPosToIndex(placementtm:LabSite(ids.armlab, builder.UNIT))
			local i, reached = labPlace("armlab")
			assert.same({ site, false }, { i, reached })
			assert.same({}, TRIED)
		end)

		-- order 153 (pandaro): one refused, the next one at once
		describe("refused", function()
			local first, x, z ---@type integer, number, number

			local function opened()
				return #buildingstm.OPEN.LIST
			end

			local function lines()
				local LINES = {}
				for _, line in ipairs(world.echoes) do
					LINES[#LINES + 1] = string.match(line, "labrefused (.*)")
				end
				return LINES
			end

			before_each(function()
				world.env.DebugGM.BLACKBOX = true
				x, z = placementtm:LabSite(ids.armlab, builder.UNIT)
				first = world.grid:RawPosToIndex(x, z)
			end)

			it(
				"by the engine: another place in the same turn, its cell alone opened, a line with what is there",
				function()
					world.blocked = function(defID, placeX, placeZ)
						return defID == ids.armlab and world.grid:RawPosToIndex(placeX, placeZ) == first
					end
					local before = opened()
					local i, reached, placeX, placeZ, key = labPlace("armlab")
					assert.are_not.equal(first, i)
					assert.same({ false, before + 1 }, { reached, opened() })
					assert.is_nil(buildingstm.OPEN:GetMarked(first))
					assert.equal(-20, buildingstm.OPEN:Get(i).STATE[1])
					assert.same({ key % 256, placeX, placeZ }, { 1, unpack(buildingstm.OPEN:Get(i).PLACES) })
					local text =
						"^cell=%d+ place=%d+ x=%d+ z=%d+ lab=armlab unit=20 open=no why=engine cause=none fits="
					assert.is_true(#lines() > 0)
					for _, line in ipairs(lines()) do
						assert.matches(text, line)
					end
					assert.matches(string.format("^cell=%d place=1 x=%d z=%d ", first, x, z), lines()[1])
					world.ai.alliesam.BuildingOn = function()
						return { UNIT = { name = "armmex" } }
					end
					world.blocked = function()
						return true
					end
					buildingstm.labOpens = function(_, _, _, after)
						return not after and 1 or nil
					end
					assert.is_nil(placementtm:LabPlace(ids.armlab, builder))
					assert.matches(" why=engine by=armmex$", lines()[#lines()])
				end
			)

			it("for who it closes in, and for the danger: the unit, or none", function()
				buildingstm.traps = function(_, i)
					return i == first, "armcom"
				end
				assert.are_not.equal(first, (labPlace("armlab")))
				assert.matches(" why=trap by=armcom$", lines()[#lines()])
				buildingstm.traps = function()
					return false
				end
				first = world.grid:RawPosToIndex(placementtm:LabSite(ids.armlab, builder.UNIT))
				world.ai.builderstm.fleesAt = function(_, _, placeX, placeZ)
					return world.grid:RawPosToIndex(placeX, placeZ) == first
				end
				assert.are_not.equal(first, (labPlace("armlab")))
				assert.matches(" why=danger by=%-$", lines()[#lines()])
			end)

			it("everywhere: none, and no cell opened; the place of a cell open already is told too", function()
				local _, _, placeX, placeZ, key = labPlace("armlab")
				buildingstm:Release(key, 20)
				world.blocked = function(defID)
					return defID == ids.armlab
				end
				local before = opened()
				assert.is_nil(placementtm:LabPlace(ids.armlab, builder))
				assert.equal(before, opened())
				assert.matches(string.format("x=%d z=%d .* open=yes why=engine", placeX, placeZ), lines()[1])
				world.blocked = function()
					return false
				end
				assert.same(key, select(5, labPlace("armlab"))) -- the place is asked again
			end)
		end)

		-- order 145, S2 (pandaro)
		it("is behind the base for a lab of planes, on the side far from the enemies", function()
			local POS = world.grid.CELLS[world.grid:GridToIndex(2, 2)].POS
			buildingstm:open(world.grid:GridToIndex(2, 2), "solar", ids.armsolar)
			world.ai.alliesam.Base = function()
				return POS.x, POS.z
			end
			world.ai.labstm.LabKind = function(_, defId)
				return defId == ids.armlab and "air" or "land"
			end
			local enemyX = nil ---@type integer?
			world.ai.enemyam.MiddleBase = function()
				return enemyX, POS.z
			end
			local function column()
				return (world.grid:IndexToGrid(world.grid:RawPosToIndex(placementtm:LabSite(ids.armlab, builder.UNIT))))
			end
			enemyX = 10000
			assert.equal(1, column())
			enemyX = -10000
			assert.is_true(column() > 2)
		end)

		it("is within the build distance of the nano turret, for a lab of any level", function()
			nano(701, 3, 2)
			world.DEFS[ids.armnanotc].buildDistance = 400
			for _, name in ipairs({ "armlab", "armalab" }) do
				local _, reached, x, z = labPlace(name)
				assert.is_true(reached)
				assert.is_true(away(701, x, z) <= 400)
			end
		end)

		it("is by the nano turret closest to the middle of them and of the base first, the front left out", function()
			nano(701, 1, 1)
			nano(702, 2, 1)
			nano(703, 4, 3, true)
			local i, reached = labPlace("armlab")
			local closest = world.grid:GridToIndex(2, 1) -- the middle of the two and of the start: 2, 1.3
			assert.same({ closest, true, { closest } }, { i, reached, TRIED })
			local LIST = {}
			for k = 1, placementtm:labNanos(builder) do
				LIST[k] = placementtm.LAB_NANOS[k].id
			end
			assert.same({ 702, 701 }, LIST)
		end)

		it("is by the one of the front if the base has none", function()
			nano(703, 4, 3, true)
			world.DEFS[ids.armnanotc].buildDistance = 400
			local _, reached, x, z = labPlace("armlab")
			assert.is_true(reached)
			assert.is_true(away(703, x, z) <= 400)
		end)

		it("is not by one that the builder does not reach", function()
			nano(701, 4, 3)
			world.unreachable[world.units[701].x .. " " .. world.units[701].z] = true
			assert.is_false(select(2, labPlace("armlab")))
			assert.same({}, TRIED)
		end)

		it("goes to the next nano turret with no room by the first, and to the free place with none by any", function()
			nano(701, 1, 1)
			nano(702, 2, 1)
			nano(703, 4, 3, true)
			local canOpen, SHUT = buildingstm.canOpen, { [world.grid:GridToIndex(2, 1)] = true }
			buildingstm.canOpen = function(self, i, ...)
				return not SHUT[i] and canOpen(self, i, ...)
			end
			world.DEFS[ids.armnanotc].buildDistance = 120
			local first, second = world.grid:GridToIndex(2, 1), world.grid:GridToIndex(1, 1)
			local i, reached = labPlace("armlab")
			assert.same({ second, true, { first, second } }, { i, reached, TRIED })
			i, reached = labPlace("armalab") -- not by the one of the front
			assert.same({ false, { first, second } }, { reached, TRIED })
			assert.are_not.equal(world.grid:GridToIndex(4, 3), i)
		end)

		it("is a cell already open for that lab with its place free, before a new one", function()
			nano(701, 1, 1)
			local i, _, _, _, key = labPlace("armlab")
			buildingstm:Release(key, 20) -- left before it began, or the lab dead
			local again, reached, _, _, same = labPlace("armlab")
			assert.same({ i, true, key, {} }, { again, reached, same, TRIED })
			assert.are_not.equal(i, (labPlace("armlab"))) -- its place promised: another one
		end)

		it("is not the cell of the dead lab where the builder would flee: another by the same nano turret", function()
			nano(701, 1, 1)
			world.DEFS[ids.armnanotc].buildDistance = 400
			local _, _, deadX, deadZ, key = labPlace("armlab")
			buildingstm:Release(key, 20) -- the lab dead
			world.ai.builderstm.fleesAt = function(_, _, x, z)
				return x == deadX and z == deadZ
			end
			local _, reached, x, z, other = labPlace("armlab")
			assert.is_true(reached)
			assert.is_true(away(701, x, z) <= 400)
			assert.are_not.equal(key, other)
		end)
	end)

	-- order 153 (pandaro): the energy buildings and the first lab of the opening where the builder walks the least
	describe("the place by the road, in the opening", function()
		local buildingstm, builder, managementtm
		local ASKED ---@type table[] x, z of the roads asked

		local function wallAt(wall) -- a place past the column wall is a long way around
			world.ai.pathgm.RoadLength = function(_, _, _, x, z, toX, toZ)
				ASKED[#ASKED + 1] = { toX, toZ }
				return math.sqrt((toX - x) ^ 2 + (toZ - z) ^ 2) + (wall(toX, toZ) and 5000 or 0)
			end
		end

		local function straight(x, z)
			return math.sqrt((world.units[20].x - x) ^ 2 + (world.units[20].z - z) ^ 2)
		end

		before_each(function()
			ASKED = {}
			buildingstm, managementtm = world.ai.buildingstm, world.ai.managementtm
			builder = world.ai.builderstm.BUILDERS[20]
			managementtm.OPENING.over = false
			world.units[20].x, world.units[20].z = 600, 384
		end)

		for name, job in pairs({ armsolar = "solar", armlab = "lab" }) do
			it("the closest in a straight line behind a wall: another (" .. name .. ")", function()
				local function place()
					assert.is_true(world.ai.builderstm:tryPlace(builder, job, ids[name]))
					local x, z = builder.x, builder.z
					builder:Clear()
					for _, i in ipairs(buildingstm.OPEN.LIST) do -- as if never asked
						buildingstm.OPEN:Get(i).STATE[1] = 1
					end
					return x, z
				end
				wallAt(function()
					return false
				end)
				local x, z = place()
				local asked = #ASKED
				assert.is_true(asked <= 4) -- a few of them, in the open
				SgoTeam.load(world)
				SgoTeam.loadLabs(world)
				buildingstm, placementtm = world.ai.buildingstm, world.ai.placementtm
				world.ai.managementtm.OPENING.over = false
				SgoTeam.place(world, 20, "armck", 1)
				builder = SgoTeam.behaviour(world, 20)
				world.units[20].x, world.units[20].z = 600, 384
				wallAt(function(toX)
					return toX >= 512
				end)
				local otherX, otherZ = place()
				assert.is_true(x >= 512)
				assert.is_true(otherX < 512)
				assert.is_true(straight(otherX, otherZ) > straight(x, z))
			end)
		end

		it("over, the energy goes by the base as before", function()
			managementtm.OPENING.over = true
			wallAt(function()
				return false
			end)
			assert.is_true(world.ai.builderstm:tryPlace(builder, "solar", ids.armsolar))
			assert.same({}, ASKED)
		end)

		it("the closest refused: the next one by road; no road at all: the closest in a straight line", function()
			wallAt(function()
				return false
			end)
			local refused
			world.blocked = function(_, x, z)
				refused = refused or { x, z }
				return x == refused[1] and z == refused[2]
			end
			local key, x, z = placementtm:RoadPlace("solar", ids.armsolar, builder, true)
			assert.is_truthy(key)
			assert.is_true(straight(x, z) >= straight(unpack(refused)))
			buildingstm:Release(key, 20)
			world.blocked = function()
				return false
			end
			world.ai.pathgm.RoadLength = function()
				return math.huge
			end
			buildingstm.traps = function() -- the builder stands in the block
				return false
			end
			key, x, z = placementtm:RoadPlace("solar", ids.armsolar, builder, true)
			assert.is_truthy(key)
			for k = 1, placementtm:roadList("solar", ids.armsolar, builder, true) do
				local PLACE = placementtm.ROAD_PLACES[k]
				assert.is_true(straight(x, z) <= straight(PLACE.x, PLACE.z))
			end
		end)
	end)

	describe("the road of a builder (order 31)", function()
		local function threatAt(x, z)
			world.threat[world.grid:RawPosToIndex(x, z)] = 10
		end

		it("goes straight without threat, else by the road of the costs if it has none, else there is none", function()
			local UNIT = world.ai.armygm.UNITS.armck
			local x, z = world.units[20].x, world.units[20].z
			local controlam = world.ai.controlam
			assert.equal(0, controlam:SafeRoad(UNIT, x, z, 900, 650))
			threatAt((x + 900) / 2, (z + 650) / 2)
			world.costPaths["900 650"] = { 900, 128 }
			assert.equal(2, controlam:SafeRoad(UNIT, x, z, 900, 650))
			assert.same({ 900, 128, 900, 650 }, controlam.ROAD)
			threatAt(900, 128)
			assert.same({ nil, "static", 2 }, { controlam:SafeRoad(UNIT, x, z, 900, 650) }) -- its turns, for who flees
			-- the cell where it stands does not count
			world.threat = {}
			threatAt(x, z)
			assert.equal(0, controlam:SafeRoad(UNIT, x, z, 900, 650))
		end)

		it("does not cross a cell lost to the mobile enemies, unless our army is stronger there (order 95)", function()
			local UNIT, controlam = world.ai.armygm.UNITS.armck, world.ai.controlam
			local WAR = world.ai.armygm.UNITS.armwar
			local x, z = world.units[20].x, world.units[20].z
			world.enemies[1] = { UNIT = WAR, x = (x + 900) / 2, z = (z + 650) / 2 }
			assert.same({ nil, "mobile", 1 }, { controlam:SafeRoad(UNIT, x, z, 900, 650) })
			for n = 1, 2 do
				SgoTeam.place(world, 40 + n, "armwar", 1, (x + 900) / 2, (z + 650) / 2)
				world.ai.alliesam.ALL[n] = world.ai.alliesam:Unit(40 + n)
			end
			assert.equal(0, controlam:SafeRoad(UNIT, x, z, 900, 650))
		end)

		it("leaves a spot that it reaches only through a threat", function()
			local x, z = world.units[20].x, world.units[20].z
			local builder = world.ai.builderstm.BUILDERS[20]
			assert.equal(0, placementtm:safeSpot(builder, x, z, 3))
			threatAt((x + 1000) / 2, (z + 700) / 2)
			assert.is_nil(placementtm:safeSpot(builder, x, z, 3))
		end)
	end)

	-- order 147 (pandaro): (1 - p) / (distance * (1 + lost / metal)), for the levels 1 and 2; no spot is forbidden
	describe("the losses on the road to an extractor", function()
		local LOST, buildingstm, roads ---@type table<integer, number>, table, integer

		local function cell(x, z)
			return world.grid:RawPosToIndex(x, z)
		end

		local function line(name) -- the value of the last line nextmex
			local text = nil
			for _, echo in ipairs(world.echoes) do
				text = echo:match(" nextmex (.*)$") or text
			end
			return text and (" " .. text):match(" " .. name .. "=(%S+)")
		end

		-- a new builder at 511, 100: the spot 1 to the west, 2 to the east, as far, 3 farther
		local function takes(name, method, defID)
			world.units[20] = nil
			SgoTeam.place(world, 21, name, 1, 511, 100)
			local builder = SgoTeam.behaviour(world, 21)
			world.echoes, roads = {}, 0
			local key = placementtm[method](placementtm, builder, defID, 511, 100)
			if key then
				buildingstm:Release(key, 21)
			end
			return key and -key
		end

		before_each(function()
			world = SgoTeam.new({
				{ x = 100, y = 10, z = 100 },
				{ x = 922, y = 10, z = 100 },
				{ x = 511, y = 10, z = 600 },
			})
			ids = world.ids
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			SgoTeam.place(world, 20, "armck", 1)
			SgoTeam.behaviour(world, 20)
			placementtm, buildingstm = world.ai.placementtm, world.ai.buildingstm
			LOST = {}
			world.ai.damageam = {
				LostAt = function(_, i)
					return LOST[i] or 0
				end,
			}
			local safeRoad = world.ai.controlam.SafeRoad
			world.ai.controlam.SafeRoad = function(...)
				roads = roads + 1
				return safeRoad(...)
			end
			world.ai.controlam.Advance = function()
				return 0
			end
			world.env.DebugGM.BLACKBOX = true
		end)

		for _, step in ipairs({ { "armck", "nextMex", "armmex" }, { "armack", "Mex2", "armmoho" } }) do
			local name, method, mex = step[1], step[2], step[3]

			it("of two as good the one with no losses on the way, a builder of the kind " .. name, function()
				local metal = world.ai.armygm.UNITS[name].metalCost
				assert.equal(1, takes(name, method, ids[mex])) -- no losses: the first
				assert.same({ 1, "0", "1" }, { roads, line("lost"), line("plain") }) -- one road only
				LOST[cell(100, 100)] = 0.1 * metal -- on the way to 1
				assert.equal(2, takes(name, method, ids[mex]))
				assert.same({ 2, "2", "0", "1" }, { roads, line("spot"), line("lost"), line("plain") })
				assert.equal(tostring(math.floor(0.1 * metal)), line("plainlost"))
				assert.equal(tostring(world.ai.armygm.UNITS[name].techLevel), line("level"))
			end)

			it(
				"a gradient: farther counts as much as the losses, and one alone is taken all the same, " .. name,
				function()
					local metal = world.ai.armygm.UNITS[name].metalCost
					LOST[cell(100, 100)], LOST[cell(922, 100)] = 0.1 * metal, 0.1 * metal
					assert.equal(1, takes(name, method, ids[mex])) -- 411 * 1.1 is less than 500
					LOST[cell(100, 100)], LOST[cell(922, 100)] = 0.3 * metal, 0.3 * metal
					assert.equal(3, takes(name, method, ids[mex]))
					LOST[cell(511, 400)] = metal
					assert.equal(1, takes(name, method, ids[mex]))
					buildingstm:TakeSpot(2, ids.armmex, 98)
					buildingstm:TakeSpot(3, ids.armmex, 99)
					LOST[cell(100, 100)] = 100 * metal
					assert.equal(1, takes(name, method, ids[mex]))
				end
			)
		end

		it("the level 2 weighs p too, as the level 1", function()
			world.ai.controlam.Advance = function(_, i)
				return i == cell(100, 100) and 0.5 or 0.2
			end
			assert.equal(2, takes("armack", "Mex2", ids.armmoho))
		end)
	end)
end)
