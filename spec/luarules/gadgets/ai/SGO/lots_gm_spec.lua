---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- LotsGM on the units of some T1 labs, with the data that ArmyGM gives them in the game (cost, speed, sight, dps by
-- layer, category): the purpose of every unit, and what each lab builds of each purpose, the cheapest first
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local ROOT = "luarules/gadgets/ai/"

-- name, category, metal, speed, sight, dps on the ground, dps on the air: as ArmyGM reads them in the game
local DATA = {
	{ "armck", "con", 110, 36, 380, 0, 0 },
	{ "armrectr", "rez", 130, 78, 430, 0, 0 },
	{ "armflea", "attack", 21, 132, 600, 40, 0 },
	{ "armpw", "attack", 54, 87, 429, 90, 0 },
	{ "armrock", "attack", 120, 50.7, 380, 41.3, 0 },
	{ "armjeth", "antiair", 125, 56.3, 380, 0, 55 },
	{ "armham", "attack", 130, 46.2, 380, 60, 0 },
	{ "armwar", "attack", 270, 45, 380, 183.3, 0 },
	{ "armfark", "engineer", 100, 69, 450, 0, 0 },
	{ "corck", "con", 120, 34.5, 380, 0, 0 },
	{ "corak", "attack", 43, 81, 520, 74, 0 },
	{ "corstorm", "attack", 110, 47.7, 380, 41.3, 0 },
	{ "leggob", "attack", 30, 75, 500, 26.7, 0 },
	{ "armfav", "attack", 31, 168, 635, 35, 0 },
	{ "armflash", "attack", 110, 101, 350, 90, 0 },
	{ "armpeep", "airscout", 52, 375, 865, 0, 0 },
	{ "armfig", "fighter", 73, 289.2, 430, 0, 138.9 },
	{ "armatlas", "transport", 68, 207, 430, 0, 0 },
	{ "corbw", "gunship", 58, 270, 430, 0, 0 }, -- it paralyzes: no dps
	{ "armzeus", "attack", 40, 50, 380, 100, 0 }, -- invented: cheaper than armpw, of a lab of level 2
	{ "armmark", "radar", 100, 40.5, 900, 0, 0 },
	{ "corack", "con", 450, 36, 380, 0, 0 },
	{ "corfast", "con", 200, 60, 380, 0, 0 }, -- builds a T1 lab, so a con: only the buildings of level 1
}
-- the extractors, and the ones that the builders build: name -> level, builder -> names
local MEX = { cormex = 1, cormoho = 2 } ---@type table<string, integer>
local BUILDS_OF = { corack = { "cormex", "cormoho" }, corfast = { "cormex" } } ---@type table<string, string[]>
local LABS = {
	armlab = { "armck", "armrectr", "armflea", "armpw", "armrock", "armjeth", "armham", "armwar", "armfark" },
	corlab = { "corck", "corak", "corstorm" },
	leglab = { "leggob" },
	armvp = { "armfav", "armflash" },
	armap = { "armpeep", "armfig", "armatlas", "corbw" },
	armalab = { "armzeus", "armmark" },
	coralab = { "corack", "corfast" },
}
local LEVEL_2 = { armalab = true, coralab = true } ---@type table<string, boolean>

describe("SGO LotsGM", function()
	local env ---@type table
	local lotsgm ---@type table
	local ids ---@type table<string, integer>

	-- the units of DATA, then the labs (the names of what they build in an order that is not the one of the cost)
	local function newArmy()
		local DEFS, UNITS, defIds = {}, {}, {}
		local function add(UNIT)
			UNIT.defId = #DEFS + 1
			DEFS[UNIT.defId], UNITS[UNIT.name] = UNIT, UNIT
			defIds[UNIT.name] = UNIT.defId
		end
		for _, ROW in ipairs(DATA) do
			add({
				name = ROW[1],
				category = ROW[2],
				metalCost = ROW[3],
				speed = ROW[4],
				sightDistance = ROW[5],
				DPS = { G = ROW[6], A = ROW[7], S = 0, W = ROW[6] },
				isImmobile = false,
				BUILDS = {},
			})
		end
		for name, level in pairs(MEX) do
			add({ name = name, category = "mex", techLevel = level, isImmobile = true, BUILDS = {}, DPS = {} })
		end
		for name, BUILDS in pairs(BUILDS_OF) do
			UNITS[name].BUILDS = BUILDS
		end
		for lab, LIST in pairs(LABS) do
			local BUILDS = { table.unpack(LIST) }
			table.sort(BUILDS)
			add({
				name = lab,
				side = string.sub(lab, 1, 3),
				techLevel = LEVEL_2[lab] and 2 or 1,
				metalCost = 500,
				category = "factory",
				isImmobile = true,
				isFactory = true,
				BUILDS = BUILDS,
			})
		end
		return { DEFS = DEFS, UNITS = UNITS }, defIds
	end

	before_each(function()
		local world = SgoTeam.new({})
		env = world.env
		env.VFS.Include(ROOT .. "SGO/lots_gm.lua")
		local armygm
		armygm, ids = newArmy()
		lotsgm = env.LotsGM()
		lotsgm.ai, lotsgm.game = { armygm = armygm }, world.game
		lotsgm:Init()
	end)

	local function names(labName, purpose)
		local result = {}
		for _, defId in ipairs(lotsgm:Candidates(ids[labName], purpose) or {}) do
			result[#result + 1] = lotsgm.ai.armygm.DEFS[defId].name
		end
		return result
	end

	describe("the purpose of a unit", function()
		it("is builder or rez from the category", function()
			assert.same({ "builder", "builder", "rez" }, {
				lotsgm:PurposeOf(ids.armck),
				lotsgm:PurposeOf(ids.corck),
				lotsgm:PurposeOf(ids.armrectr),
			})
		end)

		it("is scout for the fast, far sighted units with little dps, armed or not", function()
			for _, name in ipairs({ "armflea", "armfav", "armpeep" }) do
				assert.are.equal("scout", lotsgm:PurposeOf(ids[name]), name)
			end
		end)

		it("is radar for a mobile radar with no weapon (order 105), that its lab makes", function()
			assert.equal("radar", lotsgm:PurposeOf(ids.armmark))
			assert.same({ { "armmark" }, {} }, { names("armalab", "radar"), names("armlab", "radar") })
		end)

		it("is army for the other units that shoot, the antiair too", function()
			local ARMY = { "armpw", "armrock", "armjeth", "armham", "armwar", "corak", "leggob", "armflash", "armfig" }
			for _, name in ipairs(ARMY) do
				assert.are.equal("army", lotsgm:PurposeOf(ids[name]), name)
			end
		end)

		it("is none for an engineer, a transport, a unit with no dps and a lab", function()
			for _, name in ipairs({ "armfark", "armatlas", "corbw", "armlab" }) do
				assert.is_nil(lotsgm:PurposeOf(ids[name]), name)
			end
		end)

		it("is rez for a layer of mines: an engineer that builds a mine (order 30)", function()
			local UNITS = { armmine1 = { category = "mine" }, armeyes = { category = "sensor" } }
			local LAYER = { category = "engineer", isImmobile = false, BUILDS = { "armmine1", "armeyes" } }
			local SEER = { category = "engineer", isImmobile = false, BUILDS = { "armeyes" } }
			assert.are.equal("rez", env.LotsGM.PurposeOfUnit(LAYER, UNITS))
			assert.is_nil(env.LotsGM.PurposeOfUnit(SEER, UNITS))
		end)

		-- order 60: the engineers of level 2
		it("is engineer for a builder of level 2 with no extractor of level 2: armfark, corfast; not corack", function()
			local UNITS =
				{ cormex = { category = "mex", techLevel = 1 }, cormoho = { category = "mex", techLevel = 2 } }
			local function purpose(category, level, BUILDS)
				local UNIT = { category = category, techLevel = level, isImmobile = false, BUILDS = BUILDS }
				return env.LotsGM.PurposeOfUnit(UNIT, UNITS)
			end
			assert.are.equal("engineer", purpose("engineer", 2, { "cormex" })) -- armfark
			assert.are.equal("engineer", purpose("con", 2, { "cormex", "corlab" })) -- corfast
			assert.are.equal("builder", purpose("con", 2, { "cormex", "cormoho" })) -- corack
			assert.are.equal("builder", purpose("con", 1, { "cormex" })) -- corck
		end)

		-- order 62: an engineer has no weapons
		it("is engineer only without weapons: armfark, corfast, legaceb; leginfestor not", function()
			local UNITS = { legmex = { category = "mex", techLevel = 1 } }
			local NONE = { G = 0, A = 0, S = 0, W = 0 }
			local function purpose(category, DPS)
				local UNIT = { category = category, techLevel = 2, isImmobile = false, BUILDS = { "legmex" } }
				UNIT.DPS, UNIT.speed, UNIT.sightDistance = DPS, 50, 300
				return env.LotsGM.PurposeOfUnit(UNIT, UNITS)
			end
			assert.are.equal("engineer", purpose("engineer", NONE)) -- armfark
			assert.are.equal("engineer", purpose("con", NONE)) -- corfast
			assert.are.equal("engineer", purpose("con", NONE)) -- legaceb
			assert.are_not.equal("engineer", purpose("con", { G = 40, A = 0, S = 0, W = 0 })) -- leginfestor
		end)

		it("is not scout for one that is too slow, short sighted or strong", function()
			local function purpose(changes)
				local UNIT = { category = "attack", isImmobile = false, speed = 150, sightDistance = 600 }
				UNIT.DPS = { G = 30, A = 0, S = 0, W = 30 }
				for key, value in pairs(changes) do
					UNIT[key] = value
				end
				return env.LotsGM.PurposeOfUnit(UNIT)
			end

			assert.are.equal("scout", purpose({}))
			assert.are.equal("army", purpose({ speed = 110 }))
			assert.are.equal("army", purpose({ sightDistance = 500 }))
			assert.are.equal("army", purpose({ DPS = { G = 60, A = 0, S = 0, W = 60 } }))
		end)
	end)

	describe("the kind of a unit", function()
		it("is its mobility and its level, the whole part of it and at least 1; none without a unit", function()
			local function kind(UNIT)
				return { env.LotsGM.KindOfUnit(UNIT) }
			end
			assert.same({ "bot1", 1 }, kind({ mtype = "bot" }))
			assert.same({ "bot1", 1 }, kind({ mtype = "bot", techLevel = 1.5 }))
			assert.same({ "veh2", 2 }, kind({ mtype = "veh", techLevel = 2 }))
			assert.same({ "-1", 1 }, kind({ techLevel = 0 }))
			local none, level = env.LotsGM.KindOfUnit(nil)
			assert.is_nil(none)
			assert.are.equal(1, level)
		end)

		it("is, of a scout, ground, air or radar", function()
			local ScoutKind = env.LotsGM.ScoutKind
			assert.are.equal("ground", ScoutKind({ mtype = "bot", radarDistance = 2500 }))
			assert.are.equal("air", ScoutKind({ mtype = "air" }))
			assert.are.equal("air", ScoutKind({ mtype = "air", radarDistance = 1999 }))
			assert.are.equal("radar", ScoutKind({ mtype = "air", radarDistance = 2000 }))
		end)
	end)

	describe("the level of a unit", function()
		it("is advanced from level 2 on, a unit without a level is of level 1", function()
			local IsAdvanced = env.LotsGM.IsAdvanced
			assert.is_false(IsAdvanced({}))
			assert.is_false(IsAdvanced({ techLevel = 1.5 }))
			assert.is_true(IsAdvanced({ techLevel = 2 }))
			assert.is_true(IsAdvanced({ techLevel = 3 }))
		end)

		it("is the third only for a lab of level 3 or more", function()
			local IsT3 = env.LotsGM.IsT3
			assert.is_true(IsT3({ isFactory = true, techLevel = 3 }))
			assert.is_false(IsT3({ isFactory = true, techLevel = 2 }))
			assert.is_false(IsT3({ isFactory = true }))
			assert.is_falsy(IsT3({ techLevel = 3 }))
		end)
	end)

	describe("the candidates of a lab", function()
		it("are the units of each purpose, the cheapest first", function()
			assert.same({ "armck" }, names("armlab", "builder"))
			assert.same({ "armrectr" }, names("armlab", "rez"))
			assert.same({ "armflea" }, names("armlab", "scout"))
			assert.same({ "armpw", "armrock", "armjeth", "armham", "armwar" }, names("armlab", "army"))
			assert.same({ "armpeep" }, names("armap", "scout"))
			assert.same({ "armfig" }, names("armap", "army"))
		end)

		it("are none for a purpose that the lab does not build: no scout in the corlab and in the leglab", function()
			assert.is_nil(lotsgm:Candidates(ids.corlab, "scout"))
			assert.is_nil(lotsgm:Candidates(ids.leglab, "scout"))
			assert.same({ "corak", "corstorm" }, names("corlab", "army"))
		end)

		it("are, for the builders, the ones that build the extractors of the level of the lab first", function()
			assert.same({ "corack", "corfast" }, names("coralab", "builder"))
		end)

		-- order 145, S5
		it("say how wide their way out is: the widest that walks, 0 with planes only", function()
			local UNITS = lotsgm.ai.armygm.UNITS
			for _, name in ipairs({ "armck", "armpw", "armrock", "armpeep", "armfig" }) do
				UNITS[name].xsize, UNITS[name].zsize = 4, 4
			end
			UNITS.armck.mtype, UNITS.armpw.mtype, UNITS.armrock.mtype = "bot", "bot", "bot"
			UNITS.armpeep.mtype, UNITS.armfig.mtype, UNITS.armrock.zsize = "air", "air", 6
			assert.equal(48, lotsgm:ExitWidth(ids.armlab))
			assert.equal(0, lotsgm:ExitWidth(ids.armap))
		end)

		-- order 145, S2 (pandaro)
		it("say with which mobility they get out: the first builder's, else the one of the most", function()
			local DEFS, UNITS = lotsgm.ai.armygm.DEFS, lotsgm.ai.armygm.UNITS
			local own = UNITS.armck.mtype
			UNITS.armpw.mtype, UNITS.armrock.mtype, UNITS.armck.mtype = "hov", "hov", "veh"
			assert.equal("veh", lotsgm:ExitMtype(ids.armlab))
			lotsgm.CANDIDATES[ids.armlab].builder, lotsgm.EXIT_MTYPES = nil, {}
			DEFS[ids.armlab].BUILDS = { "armck", "armpw", "armrock" }
			assert.equal("hov", lotsgm:ExitMtype(ids.armlab))
			UNITS.armck.mtype = own
		end)

		it("are made for the factories only", function()
			assert.is_nil(lotsgm:Candidates(ids.armpw, "army"))
		end)
	end)
end)
