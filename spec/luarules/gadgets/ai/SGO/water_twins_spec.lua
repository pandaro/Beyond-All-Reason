---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")
local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")
local SpecEnv = VFS.Include("spec/support/spec_env.lua")

-- order 147 (pandaro): the sea as the land. Where a rule makes a building, in the water it makes its twin (WaterTwins)
describe("SGO the twins of the water", function()
	describe("in the files of the game", function()
		local LISTS ---@type table the globals of faction_lists.lua
		local FILES = {} ---@type table<string, table> name -> def
		local SHIPS = {
			arm = { "armcs", "armacsub" },
			cor = { "corcs", "coracsub" },
			leg = { "legnavyconship", "leganavyconsub" },
		}
		-- of the heavy antiair no builder of ours has the twin, only the commanders that evolve
		local NOBODY = { armfrock = true, corfrock = true }

		setup(function()
			LISTS = SpecEnv.new({ Spring = {} })
			LISTS.VFS.Include("luarules/gadgets/ai/SGO/faction_lists.lua")
			local wanted = {} ---@type table<string, true>
			for name, twin in pairs(LISTS.WaterTwins) do
				wanted[name], wanted[twin] = true, true
			end
			for _, NAMES in pairs(SHIPS) do
				wanted[NAMES[1]], wanted[NAMES[2]] = true, true
			end
			for _, folder in ipairs({
				"units/ArmBuildings",
				"units/CorBuildings",
				"units/Legion",
				"units/ArmShips",
				"units/CorShips",
			}) do
				local pipe = assert(io.popen("find " .. folder .. " -name '*.lua'"))
				for path in pipe:lines() do
					local name = path:match("([%w_]+)%.lua$")
					FILES[name or ""] = wanted[name] and VFS.Include(path)[name] or FILES[name or ""]
				end
				pipe:close()
			end
		end)

		it("are there, stand only in the water, and a builder of the water of that side makes them", function()
			for name, twin in pairs(LISTS.WaterTwins) do
				local LAND, WATER = FILES[name], FILES[twin]
				assert.is_table(LAND, name)
				assert.is_table(WATER, twin)
				assert.is_true((LAND.minwaterdepth or -1) < 0, name)
				assert.is_true(twin == "armuwgeo" or WATER.minwaterdepth > 0, twin) -- see army_exceptions.lua
				local made = false
				for _, ship in ipairs(SHIPS[name:sub(1, 3)]) do
					for _, option in pairs(FILES[ship].buildoptions) do
						made = made or option == twin
					end
				end
				assert.equal(not NOBODY[twin], made, twin)
			end
		end)

		it("are of the kind and of the class of the one of the land", function()
			for name, twin in pairs(LISTS.WaterTwins) do
				assert.equal(LISTS.BuildingKinds[name], LISTS.BuildingKinds[twin], twin)
				assert.equal(LISTS.TowerClasses[name], LISTS.TowerClasses[twin], twin)
				assert.is_true((LISTS.BuildingKinds[twin] or LISTS.TowerClasses[twin]) ~= nil, twin)
			end
		end)

		it("the light tower is the torpedo launcher, that hits what floats and what is under", function()
			for side, FACTION in pairs(LISTS.FactionLists) do
				local twin = LISTS.WaterTwins[FACTION.llt]
				assert.equal(side .. "tl", twin)
				local _, WEAPON = next(FILES[twin].weapondefs)
				assert.same({ "TorpedoLauncher", true }, { WEAPON.weapontype, WEAPON.waterweapon })
				assert.equal("NOTHOVER", FILES[twin].weapons[1].onlytargetcategory)
			end
		end)
	end)

	describe("of a team", function()
		local world, ids ---@type table, table<string, integer>
		local builderstm, buildingstm, statictm ---@type table, table, table
		local depth ---@type fun(x: number, z: number): number
		local KEPT ---@type string[] what the commander builds in the other specs

		local SEA = 640 -- the water is at x from here
		-- name, category, depth, metal
		local TWINS = {
			{ "armtl", "turret", 12, 280 },
			{ "armfhlt", "turret", 2, 470 },
			{ "armfrt", "turret", 2, 90 },
			{ "armfrad", "radar", 5, 130 },
			{ "armnanotcplat", "nano", 12, 230 },
			{ "armuwes", "estor", 30, 175 },
			{ "armuwmmm", "converter", 15, 380 },
			{ "armuwfus", "fusion", 25, 5200 },
			{ "armuwgeo", "geo", 6, 560 },
		}

		local function add(name, FIELDS) -- a unit of Armada, before the modules are loaded
			local DEFS, UNIT = world.DEFS, {}
			for field, value in pairs(DEFS[ids[FIELDS.from]]) do
				UNIT[field] = value
			end
			for field, value in pairs(FIELDS) do
				UNIT[field] = value
			end
			UNIT.name, UNIT.defId = name, #DEFS + 1
			DEFS[UNIT.defId], ids[name] = UNIT, UNIT.defId
			world.ai.armygm.UNITS[name] = UNIT
			return UNIT
		end

		local function builder(unitID, name, x, z)
			SgoTeam.place(world, unitID, name, 1, x, z)
			local behaviour = SgoTeam.behaviour(world, unitID)
			behaviour.ready = true
			return behaviour
		end

		before_each(function()
			world = SgoTeam.new({})
			ids = world.ids
			depth = function(x)
				return x >= SEA and 40 or -10
			end
			world.env.Spring.GetGroundHeight = function(x, z)
				return -depth(x, z)
			end
			local FROM = { turret = "armllt", nano = "armnanotc", fusion = "armfus", geo = "armgeo", radar = "armrad" }
			local SHIP, SUB = {}, {} ---@type string[], string[]
			for _, ROW in ipairs(TWINS) do
				local UNIT = add(ROW[1], { from = FROM[ROW[2]] or "armestor", category = ROW[2], metalCost = ROW[4] })
				UNIT.minWaterDepth, UNIT.needsWater = ROW[3], true
				local LIST = (ROW[1] == "armuwmmm" or ROW[1] == "armuwfus") and SUB or SHIP
				LIST[#LIST + 1] = ROW[1]
			end
			local DEFS = world.DEFS
			DEFS[ids.armtl].RANGE, DEFS[ids.armtl].DPS =
				{ G = 0, A = 0, S = 500, W = 500 }, { G = 0, A = 0, S = 90, W = 90 }
			DEFS[ids.armfrt].RANGE, DEFS[ids.armfrt].DPS =
				{ G = 0, A = 765, S = 0, W = 0 }, { G = 0, A = 40, S = 0, W = 0 }
			SHIP[#SHIP + 1], SHIP[#SHIP + 2], SHIP[#SHIP + 3] = "armclaw", "armtide", "armgeo"
			add("armcs", { from = "armck", mtype = "shp", BUILDS = SHIP })
			add("armacsub", { from = "armack", mtype = "sub", BUILDS = SUB })
			local COM = DEFS[ids.armcom]
			KEPT, COM.BUILDS = COM.BUILDS, { unpack(COM.BUILDS) }
			for _, name in ipairs({ "armtl", "armfrt", "armfrad", "armuwes" }) do
				COM.BUILDS[#COM.BUILDS + 1] = name
			end
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			builderstm, buildingstm, statictm = world.ai.builderstm, world.ai.buildingstm, world.ai.statictm
		end)

		after_each(function()
			world.DEFS[ids.armcom].BUILDS = KEPT
		end)

		local function made(unit, kind, x, z)
			local defID = builderstm:DefOf(unit, kind, x, z)
			return defID and world.DEFS[defID].name
		end

		it("a ship makes them, and nothing where there is none", function()
			local ship, sub = builder(20, "armcs", 800, 400), builder(21, "armacsub", 800, 400)
			assert.same({ "armtl", "armfrad", "armnanotcplat", "armuwes", "armtide" }, {
				made(ship, "llt"),
				made(ship, "radar"),
				made(ship, "nano"),
				made(ship, "storage"),
				made(ship, "tide"),
			})
			assert.same({ "armuwmmm", "armuwfus" }, { made(sub, "aconverter"), made(sub, "fusion") })
			assert.is_nil(made(ship, "solar"))
			assert.is_nil(made(ship, "wind"))
			assert.is_nil(made(sub, "afusion"))
		end)

		-- order 148, 7 (pandaro): in the water there is no advanced fusion
		it("a fusion after the other in the water, with an advanced one of ours on the land too", function()
			local sub, wanted = builder(21, "armacsub", 800, 400), {}
			builderstm.tryPlace = function(_, _, kind, defID)
				wanted[#wanted + 1] = kind .. " " .. world.DEFS[defID].name
				return true
			end
			for n = 1, 4 do -- over FUSIONS_BEFORE_AFUS
				assert.is_true(builderstm:tryFusion(sub))
				SgoTeam.place(world, 600 + n, "armuwfus", 1, 700, 100 * n)
				SgoTeam.finished(world, 600 + n)
			end
			SgoTeam.place(world, 610, "armafus", 1, 200, 200)
			SgoTeam.finished(world, 610)
			assert.is_true(world.ai.alliesam:FusionAlive(SgoTeam.TEAM, "afusion"))
			assert.is_true(builderstm:tryFusion(sub))
			assert.same("fusion armuwfus", wanted[5])
		end)

		it("who makes both makes the one of the place: deep enough for the twin, else the one of the land", function()
			local commander, ship = builder(10, "armcom", 400, 400), builder(20, "armcs", 800, 400)
			assert.same({ "armllt", "armllt", "armtl" }, {
				made(commander, "llt"),
				made(commander, "llt", 400, 400),
				made(commander, "llt", 800, 400),
			})
			assert.same({ "armgeo", "armuwgeo" }, { made(ship, "geo", 400, 400), made(ship, "geo", 800, 400) })
			depth = function()
				return 11
			end
			assert.same({ "armllt", "armfrad", "armestor" }, {
				made(commander, "llt", 800, 400),
				made(commander, "radar", 800, 400),
				made(commander, "storage", 800, 400),
			})
		end)

		it("they count as the one of the land", function()
			local ship = builder(20, "armcs", 800, 400)
			assert.is_true(builderstm:tryPlace(ship, "nano", ids.armnanotcplat, "mix"))
			assert.equal(1, (buildingstm:CountOf(ids.armnanotc)))
			assert.equal(400, buildingstm.NANOS[ids.armnanotcplat])
			assert.equal("light", statictm:classOf(ids.armtl))
		end)

		it("a nano turret in the water takes no panel of the land away", function()
			buildingstm.NanoGap = function()
				error("asked")
			end
			assert.is_nil(builderstm:ecoNano(builder(20, "armcs", 800, 400), ids.armnanotcplat, 800, 400))
		end)

		it("the towers of a ship are the ones of the water, the ones of the others of the land", function()
			local ship, commander = builder(20, "armcs", 800, 400), builder(10, "armcom", 400, 400)
			assert.same({ ids.armtl, ids.armfhlt }, statictm:byCost(ship.UNIT, "G"))
			assert.same({ ids.armfrt }, statictm:byCost(ship.UNIT, "A"))
			assert.same({ ids.armllt }, statictm:byCost(commander.UNIT, "G"))
			assert.same({}, statictm:byCost(commander.UNIT, "A"))
			assert.same({ ids.armtl, ids.armllt }, { statictm:expanderTower(ship), statictm:expanderTower(commander) })
			assert.same({ 1, 2 }, { statictm:towerNeed(ship, ids.armtl), statictm:towerNeed(ship, ids.armfhlt) })
		end)

		it("the vote gives a cell in the water the torpedo launcher, that closes nothing on land", function()
			local commander = builder(10, "armcom", 400, 400)
			local grid = world.grid
			local dry, wet = grid:RawPosToIndex(384, 384), grid:RawPosToIndex(896, 384)
			world.ai.tactictm.LineCells = function()
				return { dry, wet }, 2
			end
			world.treads[wet] = 100
			world.breaches[dry] = { dry }
			local count = statictm:Vote(commander, statictm:expanderTower(commander))
			local seen = {} ---@type table<string, integer>
			for n = 1, count do
				local V = statictm.VOTES[n]
				local x, name = grid.CELLS[V.i].POS.x, world.DEFS[V.defID].name
				assert.equal(x >= SEA and "armtl" or "armllt", name)
				seen[name] = (seen[name] or 0) + 1
				if name == "armtl" then
					assert.equal(0, V.breach)
				end
				if V.i == wet then
					assert.equal(1, V.tread)
				elseif V.i == dry then
					assert.equal(1, V.breach)
				end
			end
			assert.is_true((seen.armtl or 0) > 0 and (seen.armllt or 0) > 0)
		end)

		it("the home of a ship has its torpedo launcher, once", function()
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
			builderstm.fleesAt = function()
				return false
			end
			local ship = builder(20, "armcs", 800, 400)
			ship.labX, ship.labZ = 800, 400
			assert.is_false(builderstm:HomeHas(ship, "llt"))
			assert.is_true(builderstm:tryHome(ship, "llt"))
			assert.equal(ids.armtl, ship.defID)
			ship:OwnerDead()
			SgoTeam.place(world, 30, "armtl", 1, 900, 400)
			assert.is_true(builderstm:HomeHas(ship, "llt"))
		end)
	end)

	it("a torpedo launcher holds a place in the water, not on land; the layers of the threat stay", function()
		local alliesam, world = SgoAlly.new("allies_am", "AlliesAM")
		world.DEFS[world.ids.torpedoes].category = "turret"
		world:place(12, "torpedoes", 1, SgoAlly.DEEP)
		world:turn(alliesam)
		world:turn(alliesam)
		local POS = world.grid.CELLS[SgoAlly.DEEP].POS
		local height = -30
		world.groundAt = function()
			return height
		end
		assert.is_true(alliesam:HoldsPlace(POS.x, POS.z))
		assert.is_true(alliesam:CellDefence(1, SgoAlly.DEEP) > 0)
		assert.is_true(alliesam:HasFinished(1, "turret", "G"))
		assert.equal(0, alliesam:TowerDistance(POS.x, POS.z, true))
		assert.equal(0, alliesam.COVER.G:Get(SgoAlly.DEEP))
		height = 5
		assert.is_false(alliesam:HoldsPlace(POS.x, POS.z))
		assert.equal(0, alliesam:CellDefence(1, SgoAlly.DEEP))
	end)
end)
