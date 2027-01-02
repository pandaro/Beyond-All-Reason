---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- order 91: StaticTM, the one place that decides the armed towers. The vote and the big towers are in builders_tm_spec.lua,
-- the towers of the commander in commander_b_spec.lua: here what is of the module itself
describe("SGO StaticTM", function()
	it("gives no order: neither to the engine nor to a builder", function()
		for _, name in ipairs({
			"static_tm",
			"static_vote",
			"static_light",
			"static_post",
			"static_big",
			"static_air",
		}) do
			local source = VFS.LoadFile("luarules/gadgets/ai/SGO/" .. name .. ".lua")
			assert.is_string(source, name)
			assert.is_nil(source:find("GiveOrder", 1, true), name)
			assert.is_nil(source:find(":Build(", 1, true), name)
		end
	end)

	describe("the towers of a builder", function()
		local world, ids, statictm ---@type table, table<string, integer>, table
		local KEPT ---@type table<table, string[]> the units of the specs are shared: what they build, given back

		before_each(function()
			world = SgoTeam.new({})
			ids, KEPT = world.ids, {}
			for _, name in ipairs({ "armck", "armack" }) do
				local UNIT = world.DEFS[ids[name]]
				KEPT[UNIT], UNIT.BUILDS = UNIT.BUILDS, { unpack(UNIT.BUILDS) }
			end
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			statictm = world.ai.statictm
		end)

		after_each(function()
			for UNIT, BUILDS in pairs(KEPT) do
				UNIT.BUILDS = BUILDS
			end
		end)

		-- order 96 (pandaro): the classes of the towers
		it("every tower of the classes is a building of the game, of its level and layer", function()
			for name, class in pairs(world.env.TowerClasses) do
				local path = "units/ArmBuildings/LandDefenceOffence/" .. name .. ".lua"
				path = VFS.FileExists(path) and path or path:gsub("Arm", "Cor", 1)
				path = VFS.FileExists(path) and path or "units/Legion/Defenses/" .. name .. ".lua"
				for _, folder in ipairs({
					"ArmBuildings/SeaDefence",
					"CorBuildings/SeaDefence",
					"Legion/SeaDefenses",
					"Legion/SeaDefenses/T2",
				}) do
					path = VFS.FileExists(path) and path or "units/" .. folder .. "/" .. name .. ".lua"
				end
				assert.is_true(VFS.FileExists(path), name)
				local DEF = VFS.Include(path)[name]
				local level = tonumber(DEF.customparams.techlevel) or 1
				local high = class == "popup" or class == "flak" or class == "heavy" and DEF.metalcost >= 3000
				assert.equal(high and 2 or 1, level, name)
			end
		end)

		it("are the ones with a class that it makes and that hit the layer, the cheapest first", function()
			local CK, ACK = world.DEFS[ids.armck], world.DEFS[ids.armack]
			CK.BUILDS[#CK.BUILDS + 1] = "armclaw"
			ACK.BUILDS[#ACK.BUILDS + 1] = "armanni"
			assert.same({ ids.armllt, ids.armbeamer, ids.armclaw, ids.armhlt }, statictm:byCost(CK, "G"))
			assert.same({ ids.armpb, ids.armanni }, statictm:byCost(ACK, "G"))
			assert.same({ ids.armrl }, statictm:byCost(CK, "A"))
			assert.same({}, statictm:byCost(ACK, "A"))
			assert.same({}, statictm:byCost(CK, "S"))
			assert.same({}, statictm:byCost(world.DEFS[ids.armlab], "G"))
		end)

		it("without a class are never made: the plasma, the antiair of middle size and of long range", function()
			local ACK, CK, UNITS = world.DEFS[ids.armack], world.DEFS[ids.armck], world.ai.armygm.UNITS
			local function add(BUILDER, name, metal, layer)
				BUILDER.BUILDS[#BUILDER.BUILDS + 1] = name
				local UNIT = { name = name, defId = 9000 + metal, metalCost = metal, isImmobile = true }
				UNIT.category, UNIT.RANGE, UNIT.DPS = "turret", { A = 0, G = 0, S = 0 }, { A = 0, G = 0, S = 0 }
				UNIT.RANGE[layer], UNIT.DPS[layer] = 1000, 100
				rawset(UNITS, name, UNIT)
				world.ai.armygm.DEFS[UNIT.defId] = UNIT
			end
			add(ACK, "armflak", 820, "A")
			add(ACK, "armmercury", 1600, "A")
			add(CK, "armguard", 1100, "G")
			add(CK, "armferret", 330, "A")
			add(CK, "armcir", 750, "A")
			assert.same({ 9820 }, statictm:byCost(ACK, "A"))
			assert.same({ ids.armllt, ids.armbeamer, ids.armhlt }, statictm:byCost(CK, "G"))
			assert.same({ ids.armrl, 9750 }, statictm:byCost(CK, "A"))
		end)

		it("of an expander: the light one; of level 2 the one that hides; of the commander the light one", function()
			local function made(name, isCommander)
				local defID = statictm:expanderTower({ UNIT = world.DEFS[ids[name]], isCommander = isCommander })
				return defID and world.DEFS[defID].name
			end
			assert.same({ "armllt", "armpb", "armllt" }, { made("armck"), made("armack"), made("armcom", true) })
		end)
	end)

	-- orders 131 and 138 (pandaro): the plasma of a builder with nothing to do
	describe("the place of a gun", function()
		local world, ids, statictm, builder ---@type table, table<string, integer>, table, table
		local shut ---@type table<integer, boolean> the cells that the builder does not reach in safety
		local lineX ---@type number our line, across the map
		local outside ---@type integer? a cell out of the area of the team
		local floods, roads ---@type integer, integer

		before_each(function()
			world = SgoTeam.new({ { x = 300, y = 10, z = 300 } })
			ids = world.ids
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			statictm = world.ai.statictm
			SgoTeam.place(world, 20, "armck", 1)
			builder = SgoTeam.behaviour(world, 20)
			world.DEFS[ids.armguard].RANGE.G = 500 -- the map is small
			shut, lineX, outside, floods, roads = {}, 1100, nil, 0, 0
			local tactictm, controlam = world.ai.tactictm, world.ai.controlam
			tactictm.Ahead = function(_, x)
				return x - lineX
			end
			tactictm.BehindLine = function(_, x)
				return x < lineX
			end
			tactictm.InArea = function(_, x, z)
				return world.grid:RawPosToIndex(x, z) ~= outside
			end
			local SafeCells = controlam.SafeCells
			controlam.SafeCells = function(self, UNIT, unitID, x, z, OUT)
				floods = floods + 1
				local count = 0
				for _, i in ipairs({ unpack(OUT, 1, SafeCells(self, UNIT, unitID, x, z, OUT)) }) do
					if not shut[i] then
						count = count + 1
						OUT[count] = i
					end
				end
				world.env.Toolbox.ClearTail(OUT, count)
				return count
			end
			controlam.SafeRoad = function()
				roads = roads + 1
				return 0
			end
			controlam.SafeAt = function() -- the towers below are as close as the map is small
				return true
			end
			for i in ipairs(world.grid.CELLS) do
				controlam.HELD[i] = true
			end
		end)

		after_each(function()
			world.DEFS[ids.armguard].RANGE.G = 1220
		end)

		local function foe(unitID, name, x, z) -- a known building of the enemy
			local i = world.grid:RawPosToIndex(x, z)
			world.statics[unitID] = { id = unitID, UNIT = world.DEFS[ids[name]], INDEX = i, POS = { x = x, z = z } }
			local armed = world.DEFS[ids[name]].maxRange > 0
			world.ai.enemyam.towerChanges = world.ai.enemyam.towerChanges + (armed and 1 or 0)
		end

		local function place() -- its cell and the metal in range, and the place free again
			local key, x, z, metal = statictm:GunPlace(builder, ids.armguard)
			if key then
				world.ai.buildingstm:Release(key, 20)
			end
			return { key and world.grid:RawPosToIndex(x, z), metal }
		end

		local function cells() -- the ones it may go to
			local x, z = world.units[20].x, world.units[20].z
			local count = statictm:gunCells(builder.UNIT, 20, world.DEFS[ids.armguard].RANGE.G, x, z)
			return { unpack(statictm.GUN_CELLS, 1, count) }
		end

		local function centre(i)
			return world.grid.CELLS[i].POS
		end

		it(
			"behind the line by half its range at most, in the area of the team, with an enemy tower in range",
			function()
				assert.same({}, cells()) -- no enemy tower known
				foe(900, "armmex", 1000, 640)
				assert.same({}, cells()) -- no tower
				foe(901, "armhlt", 1000, 640)
				local CELLS = cells()
				assert.is_true(#CELLS > 1)
				for _, i in ipairs(CELLS) do
					assert.is_true(centre(i).x < 1100 and centre(i).x >= 850)
				end
				outside = CELLS[1]
				local LESS = cells()
				assert.equal(#CELLS - 1, #LESS)
				for _, i in ipairs(LESS) do
					assert.are_not.equal(outside, i)
				end
				world.threat[LESS[1]] = 100 -- under the fire of an enemy tower
				assert.equal(#CELLS - 2, #cells())
				lineX = -1
				assert.same({}, cells())
				world.ai.tactictm.Ahead = function() end -- no line
				assert.same({}, cells())
			end
		)

		it(
			"of them the one with the most metal in range and the most cells of the enemy, each over the most",
			function()
				world.DEFS[ids.armguard].RANGE.G = 520
				foe(901, "armllt", 1000, 40) -- 85
				foe(902, "armhlt", 1000, 740) -- 440
				local HELD = world.ai.controlam.HELD
				for i, CELL in ipairs(world.grid.CELLS) do -- the enemy is on the side of the light one
					HELD[i] = CELL.POS.z > 300
				end
				local METAL, AREA, most, wide = {}, {}, 0, 0
				local CELLS = cells()
				for _, i in ipairs(CELLS) do
					METAL[i], AREA[i] = statictm:gunTarget(centre(i).x, centre(i).z, 520), 0
					for j, CELL in ipairs(world.grid.CELLS) do
						local near = (CELL.POS.x - centre(i).x) ^ 2 + (CELL.POS.z - centre(i).z) ^ 2 <= 520 ^ 2
						AREA[i] = AREA[i] + (near and not HELD[j] and 1 or 0)
					end
					most, wide = math.max(most, METAL[i]), math.max(wide, AREA[i])
				end
				assert.is_true(#CELLS > 2 and wide > 0)
				local last = math.huge
				for _, i in ipairs(CELLS) do
					local value = METAL[i] / most + AREA[i] / wide
					assert.is_true(value <= last)
					last = value
				end
				assert.equal(CELLS[1], place()[1])
				for i in ipairs(world.grid.CELLS) do -- nothing of the enemy but its towers
					HELD[i] = true
				end
				assert.equal(most, METAL[cells()[1]])
			end
		)

		it(
			"of two as good the closest by road; refused or not reached, the next; one search, no road of a cell",
			function()
				world.DEFS[ids.armguard].RANGE.G = 1200
				foe(901, "armhlt", 1000, 400)
				local CELLS = cells()
				assert.is_true(#CELLS > 3)
				assert.is_true(statictm.GUN_RANK[CELLS[1]] < statictm.GUN_RANK[CELLS[2]])
				floods = 0
				assert.equal(CELLS[1], place()[1])
				shut[CELLS[1]] = true
				assert.equal(CELLS[2], place()[1])
				world.ai.controlam.SafeAt = function(_, _, x, z)
					return world.grid:RawPosToIndex(x, z) ~= CELLS[2]
				end
				assert.equal(CELLS[3], place()[1])
				world.ai.controlam.SafeAt = function()
					return false
				end
				world.env.DebugGM.BLACKBOX = true
				assert.same({}, place())
				world.env.DebugGM.BLACKBOX = false
				assert.same({ 4, 0 }, { floods, roads })
				local text = "gunmiss unit=20 def=armguard reached=%d cells=%d ms="
				text = string.format(text, #world.grid.CELLS - 1, #CELLS - 1)
				local lines = 0
				for _, line in ipairs(world.echoes or {}) do
					lines = lines + (line:find(text, 1, true) and 1 or 0)
				end
				assert.equal(1, lines)
			end
		)

		describe("with no place (order 136)", function()
			local searches ---@type integer

			before_each(function()
				searches = 0
				local gunCells = statictm.gunCells
				statictm.gunCells = function(...)
					searches = searches + 1
					return gunCells(...)
				end
				assert.same({}, place())
			end)

			it("is not looked for again, till an enemy tower comes in range of a good place", function()
				assert.same({}, place())
				assert.equal(1, searches)
				foe(901, "armllt", 1000, 384)
				assert.equal(85, place()[2])
				assert.equal(2, searches)
				assert.equal(85, place()[2]) -- a place found is looked for every time
				assert.equal(3, searches)
			end)

			it("is looked for again after a building, the line, a place forgiven; by another; elsewhere", function()
				local function again() -- one search more, then none
					place()
					local after = searches
					place()
					assert.equal(after, searches)
					return after
				end
				SgoTeam.place(world, 910, "armllt", 1, 1000, 900)
				statictm:UnitDead(SgoTeam.engineUnit(world, 910))
				assert.equal(2, again())
				world.ai.tactictm.lineChanges = world.ai.tactictm.lineChanges + 1
				assert.equal(3, again())
				world.ai.buildingstm.forgiven = world.ai.buildingstm.forgiven + 1
				assert.equal(4, again())
				SgoTeam.place(world, 21, "armck", 1)
				statictm:GunPlace(SgoTeam.behaviour(world, 21), ids.armguard)
				assert.equal(5, searches)
				world.units[20].x = world.units[20].x + world.grid.gridSize
				assert.equal(6, again())
			end)

			it("is looked for again after a builder let its place go, not after one with no place", function()
				SgoTeam.place(world, 21, "armck", 1)
				local other = SgoTeam.behaviour(world, 21)
				world.ai.builderstm:release(other)
				assert.same({}, place())
				assert.equal(1, searches)
				other.key = statictm.ai.placementtm:PlaceNear("outpost", ids.armllt, 21, other.UNIT, 640, 640)
				assert.is_not_nil(other.key)
				world.ai.builderstm:release(other)
				assert.same({}, place())
				assert.equal(2, searches)
			end)

			it("is forgotten with the builder: another one with its unit ID looks for it", function()
				statictm:UnitDead(SgoTeam.engineUnit(world, 20))
				assert.same({}, place())
				assert.equal(2, searches)
			end)
		end)

		it("has room from the towers and from the other guns", function()
			SgoTeam.place(world, 910, "armguard", 1, 1000, 900)
			assert.is_false(statictm:TowerRoom(ids.armllt, "G", 1000, 900 - 130))
			assert.is_true(statictm:TowerRoom(ids.armllt, "G", 1000, 900 - 131))
		end)

		it("the guns are in no vote: of no class, of a side one of level 1 and two of level 2", function()
			for name in pairs(world.env.LongGuns) do
				assert.is_nil(world.env.TowerClasses[name], name)
			end
			for side, FACTION in pairs(world.env.FactionLists) do
				for _, kind in ipairs({ "plasma", "plasma2", "lrpc" }) do
					assert.is_true(world.env.LongGuns[FACTION[kind]], side .. " " .. kind)
				end
			end
			assert.same({ ids.armpb }, statictm:byCost(world.DEFS[ids.armack], "G"))
		end)
	end)

	describe("the room of a tower", function()
		local world, ids, statictm ---@type table, table<string, integer>, table

		before_each(function()
			world = SgoTeam.new({
				{ x = 300, y = 10, z = 300 },
				{ x = 500, y = 10, z = 300 },
				{ x = 1000, y = 10, z = 700 },
			})
			ids = world.ids
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			statictm = world.ai.statictm
			SgoTeam.place(world, 20, "armck", 1)
			SgoTeam.behaviour(world, 20) -- the side of the team
		end)

		it("is only out of TOWER_APART, 130, from our towers of its type too (orders 34, 96)", function()
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			assert.is_false(statictm:TowerRoom(ids.armllt, "G", 1000, 900 - 130))
			assert.is_true(statictm:TowerRoom(ids.armllt, "G", 1000, 900 - 131))
			local LIST = world.ai.builderstm.LIST
			local planned = { id = 77, job = "defence", x = 200, z = 700, defID = ids.armllt } -- on its way to make one
			LIST[#LIST + 1] = planned
			assert.is_false(statictm:TowerRoom(ids.armllt, "G", 200, 700))
			assert.is_true(statictm:TowerRoom(ids.armllt, "G", 200, 700, 77)) -- its own
			planned.job = "llt" -- the one of the base
			assert.is_false(statictm:TowerRoom(ids.armllt, "G", 200, 700))
			assert.is_true(statictm:TowerRoom(ids.armllt, "G", 200, 700, 77))
			LIST[#LIST] = nil
		end)

		it("for a tower of another type is only out of TOWER_APART, 130 (order 44)", function()
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			assert.is_false(statictm:TowerRoom(ids.armrl, "A", 1000, 900 - 130))
			assert.is_true(statictm:TowerRoom(ids.armrl, "A", 1000, 900 - 131))
			assert.is_false(statictm:TowerRoom(ids.armbeamer, "G", 1130, 900))
			assert.is_true(statictm:TowerRoom(ids.armbeamer, "G", 1131, 900))
			local LIST = world.ai.builderstm.LIST
			LIST[#LIST + 1] = { id = 77, job = "defence", x = 200, z = 700, defID = ids.armllt }
			assert.is_false(statictm:TowerRoom(ids.armbeamer, "G", 300, 700)) -- promised to another builder
			assert.is_true(statictm:TowerRoom(ids.armbeamer, "G", 331, 700))
			LIST[#LIST].job = "llt" -- the one of the base
			assert.is_false(statictm:TowerRoom(ids.armbeamer, "G", 300, 700))
			assert.is_true(statictm:TowerRoom(ids.armbeamer, "G", 331, 700))
			LIST[#LIST] = nil
		end)

		it("keeps two antiair towers of a type their whole range apart (order 45)", function()
			SgoTeam.place(world, 901, "armrl", 1, 3000, 900)
			assert.is_false(statictm:TowerRoom(ids.armrl, "A", 3230, 900))
		end)

		it("counts the places left for it from 0 at every cell of LineTower, one that ends at once too", function()
			local builder, builderstm = world.ai.builderstm.BUILDERS[20], world.ai.builderstm
			statictm.STATIC_VOTE = false
			world.env.DebugGM.BLACKBOX = true
			local cell ---@type integer
			statictm.TowerRoom = function()
				return false
			end
			statictm.Vote = function(self) -- one pair: the light laser tower in the cell
				self.VOTES[1] = { i = cell, defID = ids.armllt, breach = 1 }
				return 1
			end
			builderstm.mayDefend = function()
				return true
			end
			world.ai.controlam.SafeTo = builderstm.mayDefend
			for i = 1, #world.ai.gridgm.CELLS do
				cell = i
				assert.is_nil(statictm:LineTower(builder, false))
				if statictm.roomRefused > 0 then
					break
				end
			end
			local refused, TRY = statictm.roomRefused, statictm.TOWER_TRY
			assert.is_true(refused > 0)
			assert.equal(1, TRY.room)
			statictm:LineTower(builder, false)
			assert.equal(refused, statictm.roomRefused) -- not summed to the ones before
			assert.equal(2, TRY.room)
			local noplace = TRY.noplace
			world.ai.buildingstm.OPEN:Get(cell).role = "lab" -- open for another role
			assert.is_nil(statictm:LineTower(builder, false))
			assert.equal(0, statictm.roomRefused)
			assert.equal(noplace + 1, TRY.noplace)
		end)

		it("is asked before the engine: the same place, and no place without room is tried (order 95)", function()
			local placementtm, buildingstm = world.ai.placementtm, world.ai.buildingstm
			SgoTeam.place(world, 900, "armllt", 1, 640, 640)
			SgoTeam.place(world, 901, "armrl", 1, 1000, 400)
			local tried, allowed = nil, buildingstm.allowed ---@type integer?, function
			buildingstm.allowed = function(self, i, CELL, n, x, z, defID)
				if tried then
					assert.is_true(statictm:TowerRoom(tried, "G", x, z, 20))
				end
				return allowed(self, i, CELL, n, x, z, defID)
			end
			-- the place promised first and the room asked after, from the closest: what the choice was
			local function before(i, defID)
				local CELL, POS, LIST = buildingstm.OPEN:GetMarked(i), world.ai.gridgm.CELLS[i].POS, {}
				if not CELL or CELL.role ~= "outpost" then
					return nil, nil, 0
				end
				local free, refused = buildingstm:FreePlaces({ i }, 1, defID, POS.x, POS.z, LIST), 0
				world.env.Utility.Sort(LIST, free, function(a, b)
					return a.n < b.n
				end)
				for k = 1, free do
					local n = LIST[k].n
					local key, x, z ---@type integer?, number?, number?
					if n > 0 then
						key, x, z = buildingstm:tryPlace(i, CELL, n, 20)
					else
						key, x, z = buildingstm:tryExtra(i, CELL, defID, -n, 20)
					end
					if key then
						buildingstm:Release(key, 20)
						assert.same({ x, z }, { LIST[k].x, LIST[k].z })
						if statictm:TowerRoom(defID, "G", x, z, 20) then
							return x, z, refused
						end
						refused = refused + 1
					end
				end
				return nil, nil, refused
			end
			local found, refusedInAll = 0, 0
			for i = 1, #world.ai.gridgm.CELLS do
				for _, name in ipairs({ "armllt", "armbeamer", "armhlt" }) do
					local defID = ids[name]
					tried = defID
					local key, x, z = placementtm:PlaceInCell("outpost", defID, 20, world.DEFS[ids.armck], i, "G")
					tried = nil
					if key then
						buildingstm:Release(key, 20)
						found = found + 1
					end
					local wasX, wasZ, refused = before(i, defID)
					assert.equal(wasX, x)
					assert.equal(wasZ, z)
					refusedInAll = refusedInAll + refused
				end
			end
			assert.is_true(found > 0)
			assert.is_true(refusedInAll > 0)
		end)
	end)

	it("writes a line for a tower of the air of ours, in the frame it is finished", function()
		local ALLY = 7
		local world = SgoTeam.new({})
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		world.env.DebugGM.BLACKBOX = true
		world.echoes, world.frame = {}, 1234
		for n, name in ipairs({ "armrl", "armllt", "armsolar", "armck" }) do
			SgoTeam.place(world, 80 + n, name, 1, 700, 384)
			SgoTeam.finished(world, 80 + n)
		end
		SgoTeam.place(world, 90, "armrl", 1, 700, 384, ALLY)
		SgoTeam.finished(world, 90)
		local LINES = {}
		for _, line in ipairs(world.echoes) do
			LINES[#LINES + 1] = line:find("aatower event=finished", 1, true) and line or nil
		end
		assert.equal(1, #LINES)
		local text = "aatower event=finished where=base name=armrl cell=%d"
		assert.is_truthy(LINES[1]:find(string.format(text, world.grid:RawPosToIndex(700, 384)), 1, true))
		assert.is_truthy(LINES[1]:find("1234", 1, true))
	end)

	describe("a point with no place for a tower of the air", function()
		local ALLY = 7
		local world, ids, statictm, builder ---@type table, table<string, integer>, table, table

		before_each(function()
			world = SgoTeam.new({ { x = 300, y = 10, z = 300 } })
			ids = world.ids
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			statictm = world.ai.statictm
			SgoTeam.place(world, 20, "armck", 1)
			SgoTeam.behaviour(world, 20)
			builder = world.ai.builderstm.BUILDERS[20]
			builder.post = "static"
			world.airThreat = 50
			world.ai.builderstm.mayDefend = function()
				return true
			end
			statictm.airFront = function(self)
				if self:airOpen(builder, ids.armrl, 700, 384) then
					return ids.armrl, 700, 384
				end
			end
			statictm.PlaceWithin = function() end
			world.env.DebugGM.BLACKBOX = true
			world.echoes = {}
			assert.is_nil(statictm:Antiair(builder))
		end)

		local function open()
			return statictm:airOpen(builder, ids.armrl, 700, 384)
		end

		local function noplace() -- how many lines aatower noplace, and the last
			local count, last = 0, nil ---@type integer, string?
			for _, line in ipairs(world.echoes) do
				if line:find("aatower event=noplace", 1, true) then
					count, last = count + 1, line
				end
			end
			return count, last
		end

		it("stays closed whatever the time, with one line that says why", function()
			local cell = world.grid:RawPosToIndex(700, 384)
			world.frame = world.frame + 100000
			assert.is_false(open())
			assert.is_nil(statictm:Antiair(builder))
			local count, line = noplace()
			assert.equal(1, count)
			local text = "aatower event=noplace where=line name=armrl cell=%d unit=20 why=place"
			assert.is_truthy(line:find(string.format(text, cell), 1, true))
		end)

		it("is opened by a building of ours finished, and by one dead", function()
			SgoTeam.place(world, 80, "armsolar", 1)
			SgoTeam.finished(world, 80)
			assert.is_true(open())
			assert.is_nil(statictm:Antiair(builder))
			assert.is_false(open())
			SgoTeam.dead(world, 80)
			assert.is_true(open())
		end)

		it("is opened by an extractor or a tower of an ally, not by its solar", function()
			SgoTeam.place(world, 80, "armsolar", 1, nil, nil, ALLY)
			SgoTeam.finished(world, 80)
			SgoTeam.dead(world, 80)
			assert.is_false(open())
			for n, name in ipairs({ "armmex", "armllt" }) do
				SgoTeam.place(world, 80 + n, name, 1, nil, nil, ALLY)
				SgoTeam.finished(world, 80 + n)
				assert.is_true(open(), name)
				assert.is_nil(statictm:Antiair(builder))
				assert.is_false(open(), name)
			end
		end)

		it("is opened for the last choice, till it has no place with these too", function()
			local buildingstm = world.ai.buildingstm
			for choice = 1, 2 do
				buildingstm:LastChoice(choice, {})
				assert.is_true(open())
				assert.is_nil(statictm:Antiair(builder))
				assert.is_false(open())
			end
			buildingstm:LastChoice(0)
			assert.is_false(open())
		end)

		it("is opened when a place where an order failed is as the others again: who failed is dead", function()
			world.ai.buildingstm:Failed(-1, 21)
			world.ai.buildingstm:Forgive(20)
			assert.is_false(open())
			world.ai.buildingstm:Forgive(21)
			assert.is_true(open())
		end)

		it("is not opened by a mobile unit", function()
			SgoTeam.place(world, 80, "armck", 1)
			SgoTeam.finished(world, 80)
			SgoTeam.dead(world, 80)
			assert.is_false(open())
		end)

		it(
			"tells why a place found is not good: ahead of the line, covered, or where the builder would flee",
			function()
				local ahead, covered = true, true
				statictm.PlaceWithin = function()
					return -9, 700, 384
				end
				world.ai.tactictm.BehindLine = function()
					return not ahead
				end
				world.ai.builderstm.fleesAt = function()
					return true
				end
				statictm.airFront = function()
					return ids.armrl, 700, 384
				end
				statictm.airCovered = function()
					return covered
				end
				local function why()
					assert.is_nil(statictm:Antiair(builder))
					local _, line = noplace()
					return line:match("why=(%a+)")
				end
				assert.equal("ahead", why())
				ahead = false
				assert.equal("covered", why())
				covered = false
				assert.equal("flee", why())
			end
		)
	end)

	-- order 122 (pandaro): no tower when none would cover something not covered; the vote of the statics, and every one with
	-- LIGHT_VOTE off
	describe("the pairs that cover nothing (order 122)", function()
		local world, statictm, builder ---@type table, table, table
		local PAIRS ---@type table[] the pairs voted, the best first
		local placed ---@type integer? the cell of the place given

		before_each(function()
			world = SgoTeam.new({ { x = 300, y = 10, z = 300 } })
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			statictm = world.ai.statictm
			SgoTeam.place(world, 20, "armck", 1)
			SgoTeam.behaviour(world, 20)
			builder = world.ai.builderstm.BUILDERS[20]
			local function yes()
				return true
			end
			world.ai.builderstm.mayDefend, world.ai.controlam.SafeTo = yes, yes
			world.ai.commandertm.MayWork = yes
			world.ai.placementtm.PlaceInCell = function(_, _, _, _, _, i)
				placed = i
				return 5, 100, 100
			end
			placed, PAIRS = nil, {}
			for i = 1, 3 do -- the best is ahead by the other items
				PAIRS[i] = { i = i, defID = world.ids.armllt, breach = 0, choke = 0, tread = 0, mex = 0 }
				PAIRS[i].line, PAIRS[i].fort, PAIRS[i].nano = 1, 1, 1
			end
			statictm.LIGHT_VOTE, statictm.STATIC_VOTE = false, false
			statictm.Vote = function(self)
				self.VOTES = PAIRS
				return #PAIRS
			end
			statictm.voteLine = function() end
		end)

		it("are never made: with no other pair, no tower, on the line and with the army", function()
			assert.is_nil(statictm:LineTower(builder, false))
			assert.is_nil(statictm:LineTower(builder, true))
			assert.is_nil(statictm:AreaTower(builder, 100, 100, 500))
			assert.is_nil(placed)
		end)

		it("are passed over for the first that covers a breach, a choke, a way of the enemy or an extractor", function()
			for _, item in ipairs({ "breach", "choke", "tread", "mex" }) do
				PAIRS[3][item] = 0.1
				placed = nil
				assert.equal(5, (statictm:LineTower(builder, false)), item)
				assert.equal(3, placed, item)
				placed = nil
				assert.equal(5, (statictm:AreaTower(builder, 100, 100, 500)), item)
				assert.equal(3, placed, item)
				PAIRS[3][item] = 0
			end
		end)
	end)

	describe("the stopwatch of LineTower (order 95)", function()
		local world, ids, statictm, builder, reads ---@type table, table<string, integer>, table, table, integer

		before_each(function()
			world = SgoTeam.new({ { x = 300, y = 10, z = 300 } })
			ids, reads = world.ids, 0
			world.env.Spring.GetTimerMicros = function() -- a millisecond more at every reading
				reads = reads + 1
				return reads
			end
			world.env.Spring.DiffTimers = function(now, start)
				return now - start
			end
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			statictm = world.ai.statictm
			SgoTeam.place(world, 20, "armck", 1)
			SgoTeam.behaviour(world, 20)
			builder = world.ai.builderstm.BUILDERS[20]
			world.ai.builderstm.mayDefend = function()
				return true
			end
			world.ai.controlam.SafeTo = world.ai.builderstm.mayDefend
			statictm.STATIC_VOTE = false
			statictm.Vote = function(self) -- the light laser tower in every cell
				for i = 1, #world.ai.gridgm.CELLS do
					self.VOTES[i] = { i = i, defID = ids.armllt, breach = 1 }
				end
				return #world.ai.gridgm.CELLS
			end
			statictm.voteLine = function() end
			reads = 0
		end)

		it("sums the vote, the roads and the places, and the longest call, in towertry, then zero", function()
			world.env.DebugGM.BLACKBOX = true
			assert.is_truthy(statictm:LineTower(builder, false))
			local TRY = statictm.TOWER_TRY
			assert.is_true(TRY.voteMs > 0 and TRY.safeMs > 0 and TRY.placeMs > 0)
			assert.equal(reads - 1, TRY.maxMs)
			assert.equal(TRY.maxMs, TRY.voteMs + TRY.safeMs + TRY.placeMs)
			local text = " vote_ms=%.1f safe_ms=%.1f place_ms=%.1f max_ms=%.1f static_calls=0 static_ms=0.0"
			text = string.format(text, TRY.voteMs, TRY.safeMs, TRY.placeMs, TRY.maxMs)
			local line ---@type string?
			world.env.DebugGM.BB = function(_, _, name, written)
				line = name == "towertry" and written or line
			end
			statictm:lookLine(statictm.lookFrame + world.env.Toolbox.MINUTE)
			assert.equal(text, string.sub(line, -#text))
			assert.equal(0, TRY.voteMs + TRY.safeMs + TRY.placeMs + TRY.maxMs)
		end)

		it("gives to the vote the pairs that are not urgent, too", function()
			world.env.DebugGM.BLACKBOX = true
			statictm.urgent = function()
				return false
			end
			assert.is_nil(statictm:LineTower(builder, true))
			local TRY = statictm.TOWER_TRY
			assert.is_true(TRY.maxMs > 0)
			assert.equal(TRY.maxMs, TRY.voteMs)
			assert.equal(0, TRY.safeMs + TRY.placeMs)
		end)

		it("is not read with the black box off, and the tower is the same", function()
			world.env.DebugGM.BLACKBOX = false
			local key, defID, x, z = statictm:LineTower(builder, false)
			assert.is_truthy(key)
			assert.equal(0, reads)
			world.ai.buildingstm:Release(key, 20)
			world.env.DebugGM.BLACKBOX = true
			assert.same({ key, defID, x, z }, { statictm:LineTower(builder, false) })
			assert.is_true(reads > 0)
		end)
	end)
end)
