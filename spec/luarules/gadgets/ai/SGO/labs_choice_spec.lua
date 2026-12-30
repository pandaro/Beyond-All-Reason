---@diagnostic disable: undefined-field, inject-field, need-check-nil, assign-type-mismatch

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO LabsTM, the kind of lab", function()
	local world ---@type table
	local labstm ---@type table
	local ids ---@type table<string, integer>

	local SPOTS = {
		{ x = 300, y = 10, z = 300 },
		{ x = 500, y = 10, z = 300 },
		{ x = 1000, y = 10, z = 700 },
	}

	-- lab -> its builder and its army, by name
	local LABS = {
		armlab = { "armck", "armpw" },
		armvp = { "armcv", "armflash" },
		armhp = { "armch", "armsh" },
		armsy = { "armcs", "armdecade" },
		armap = { "armca", "armpeep" },
	}

	local function addUnit(FIELDS) -- a unit of ArmyGM for this spec, if not there yet
		if world.ids[FIELDS.name] then
			return
		end
		local defId = #world.DEFS + 1
		local UNIT = { defId = defId, side = "arm", isImmobile = false, BUILDS = {}, techLevel = 1, speed = 50 }
		UNIT.RANGE = { G = 300, A = 0, S = 0, W = 0 }
		for field, value in pairs(FIELDS) do
			UNIT[field] = value
		end
		world.DEFS[defId], world.ids[UNIT.name] = UNIT, defId
		world.ai.armygm.UNITS[UNIT.name] = UNIT
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		ids = world.ids
		SgoTeam.load(world)
		labstm = world.ai.labstm
		world.ai.enemyam.STARTS[SgoTeam.ENEMY_TEAM] = world.starts[SgoTeam.ENEMY_TEAM]
		local MTYPES = { armflash = "veh", armsh = "hov", armdecade = "shp", armpeep = "air" }
		local BUILDER_MTYPES = { armcv = "veh", armch = "hov", armcs = "shp", armca = "air" }
		for lab, NAMES in pairs(LABS) do
			addUnit({ name = NAMES[1], category = "con", mtype = BUILDER_MTYPES[NAMES[1]], xsize = 4, zsize = 4 })
			addUnit({ name = NAMES[2], category = "attack", mtype = MTYPES[NAMES[2]], xsize = 2, zsize = 2 })
			addUnit({ name = lab, category = "factory", isImmobile = true, isFactory = true, xsize = 12, zsize = 12 })
			world.ai.armygm.UNITS[lab].BUILDS = { NAMES[1], NAMES[2] }
		end
		local COMMANDER = world.ai.armygm.UNITS.armcom
		COMMANDER.BUILDS = { "armlab", "armvp", "armap", "armhp", "armsy", "armmex", "armsolar" } -- of every spec
		world.ai.lotsgm.Candidates = function(_, labDefId, purpose)
			local NAMES = LABS[world.DEFS[labDefId].name]
			local name = NAMES and (purpose == "builder" and NAMES[1] or purpose == "army" and NAMES[2])
			return name and { ids[name] } or nil
		end
	end)

	local function choose(fallback)
		local defId, RECORDS = labstm:ChooseLab("arm", nil, fallback ~= false)
		local SCORES = {}
		for _, REC in ipairs(RECORDS) do
			SCORES[REC.UNIT.name] = REC.out or REC.score
		end
		return defId and world.DEFS[defId].name, SCORES
	end

	it("on land, gives a shipyard with no water no place and takes the best vote that reaches", function()
		world.siteless[ids.armsy] = true
		world.shares = { bot = { 0.9, 1 }, veh = { 0.8, 0.9 }, hov = { 1, 1 } }
		local name, SCORES = choose()
		assert.are.equal("armlab", name)
		assert.are.equal("place", SCORES.armsy)
		assert.are.near(0.95, SCORES.armlab, 1e-9)
		assert.are.near(0.85, SCORES.armvp, 1e-9)
		assert.are.near(0.05, SCORES.armhp, 1e-9)
	end)

	-- order 145, S2 (pandaro)
	for first, SITELESS in pairs({
		armvp = { "armsy", "armhp", "armlab" },
		armap = { "armsy", "armhp", "armlab", "armvp" }, -- no place for a lab of the land: the lab of planes
		armlab = { "armsy", "armhp", "armlab", "armvp", "armap" }, -- none at all: the one of FactionLists
	}) do
		it("takes as the first one " .. first .. " without a place for " .. table.concat(SITELESS, ", "), function()
			for _, name in ipairs(SITELESS) do
				world.siteless[ids[name]] = true
			end
			assert.are.equal(first, world.DEFS[labstm:FirstLab("arm")].name)
		end)
	end

	it("takes a shipyard that reaches before the lab of planes, not one that does not", function()
		for _, name in ipairs({ "armlab", "armvp", "armhp" }) do
			world.siteless[ids[name]] = true
		end
		world.shares = { shp = { 0.8, 0.9 } }
		assert.are.equal("armsy", world.DEFS[labstm:FirstLab("arm")].name)
		world.stuck = { shp = true }
		assert.are.equal("armap", world.DEFS[labstm:FirstLab("arm")].name)
	end)

	it("has these scores, to the last digit, in this order", function()
		world.siteless[ids.armsy] = true
		world.shares = { bot = { 0.9, 1 }, veh = { 0.8, 0.9 }, hov = { 1, 1 } }
		local _, RECORDS = labstm:ChooseLab("arm", nil, true)
		local LIST = {}
		for n, REC in ipairs(RECORDS) do
			LIST[n] = { REC.UNIT.name, REC.score, REC.out or false }
		end
		assert.same({
			{ "armlab", 0.94999999999999996, false },
			{ "armvp", 0.85000000000000009, false },
			{ "armhp", 0.050000000000000003, false },
			{ "armsy", 0, "place" },
		}, LIST)
	end)

	it("on water, takes the shipyard: the land labs reach no target, the hovers are avoided", function()
		world.stuck = { bot = true, veh = true }
		world.shares = { bot = { 0.1, 0.1 }, veh = { 0.1, 0.1 }, hov = { 1, 1 }, shp = { 0.8, 0.9 } }
		local name, SCORES = choose()
		assert.are.equal("armsy", name)
		assert.are.same({ 0, 0 }, { SCORES.armlab, SCORES.armvp })
		assert.are.near(0.85, SCORES.armsy, 1e-9)
	end)

	-- order 121 (pandaro)
	it("has the targets on land within the range of its ships from their water reached by a shipyard", function()
		world.stuck = { shp = true, veh = true }
		world.shares = { bot = { 0.5, 0.5 }, veh = { 0.5, 0.5 }, hov = { 1, 1 }, shp = { 0.8, 0.8 } }
		world.shore = 301
		local name, SCORES = choose()
		assert.are.same({ "armlab", 0, 0.5 }, { name, SCORES.armsy, SCORES.armlab })
		world.shore = 300
		name, SCORES = choose()
		assert.are.same({ "armsy", 0.5, 0 }, { name, SCORES.armlab, SCORES.armvp }) -- the land as before
		assert.are.near(0.8, SCORES.armsy, 1e-9)
		world.DEFS[ids.armdecade].RANGE.G = 0 -- torpedoes alone
		assert.are.equal("armlab", (choose()))
	end)

	it("writes the reach of the shipyard, chosen or not", function()
		world.stuck, world.shore = { shp = true }, 300
		local _, RECORDS = labstm:ChooseLab("arm", nil, true)
		labstm:labLine("first", ids.armsy, RECORDS)
		assert.matches("chose=armsy .* why=vote:1%.00>1%.00,reach:1%.00>1%.00", world.labLines[#world.labLines])
		world.shore = 301
		_, RECORDS = labstm:ChooseLab("arm", nil, true)
		labstm:labLine("first", ids.armlab, RECORDS)
		assert.matches(" out= reach=armlab:1%.00,.*armsy:0%.00", world.labLines[#world.labLines])
	end)

	it("on a mixed map, takes the hovers only when nothing else reaches a target", function()
		world.shares = { bot = { 0.5, 0.5 }, veh = { 0.5, 0.5 }, hov = { 1, 1 }, shp = { 0.5, 0.5 } }
		assert.are.equal("armlab", (choose()))
		world.stuck = { bot = true, veh = true, shp = true }
		assert.are.equal("armhp", (choose()))
	end)

	it("puts the hovers behind at the same vote and reach, and the lower unit def ID first of two as good", function()
		world.siteless[ids.armsy] = true
		local name, SCORES = choose()
		assert.are.equal("armlab", name)
		assert.are.same({ 1, 1 }, { SCORES.armlab, SCORES.armvp })
		assert.is_true(SCORES.armhp < SCORES.armlab)
	end)

	it("vetoes a lab whose army reaches no target: none, or the best vote for the first lab", function()
		world.stuck = { bot = true, veh = true, hov = true, shp = true }
		world.shares = { bot = { 0.5, 0.5 }, veh = { 0.4, 0.4 }, hov = { 1, 1 }, shp = { 0.2, 0.2 } }
		local name, SCORES = choose(false)
		assert.is_nil(name)
		assert.are.same({ 0, 0, 0, 0 }, { SCORES.armlab, SCORES.armvp, SCORES.armhp, SCORES.armsy })
		assert.are.equal("armlab", (choose(true))) -- 0.5 against 1 * HOVER_WEIGHT
	end)

	it(
		"with nothing seen has the bases of the enemy teams alive as targets, not their starts (Players:Base)",
		function()
			local enemyam = world.ai.enemyam
			local START = world.starts[SgoTeam.ENEMY_TEAM]
			assert.same({ { START.x, START.z }, 1 }, { labstm:labTargets() })
			enemyam.Base = function()
				return 700, 300
			end
			assert.same({ { 700, 300 }, 1 }, { labstm:labTargets() })
			enemyam.DEAD[SgoTeam.ENEMY_TEAM] = true
			assert.same({ {}, 0 }, { labstm:labTargets() })
		end
	)

	it("never takes the lab of the planes, even the best", function()
		world.stuck = { bot = true, veh = true, hov = true, shp = true }
		local _, SCORES = choose()
		assert.is_nil(SCORES.armap)
	end)

	it("is the lab of the team for BuildersTM, with its builder, and written", function()
		world.stuck = { bot = true, veh = true }
		SgoTeam.place(world, 10, "armcom", 6)
		SgoTeam.behaviour(world, 10)
		local builderstm = world.ai.builderstm
		assert.are.same({ "armsy", "armcs" }, { builderstm.FACTION.lab, builderstm.FACTION.builder })
		assert.are.same({ ids.armsy, ids.armcs }, { builderstm.DEFS.lab, builderstm.DEFS.builder })
		assert.are.equal("armlab", world.env.FactionLists.arm.lab)
		assert.matches(
			"^%[SGO lab%] team=1 frame=0 who=team chose=armsy score=1%.00 top=armsy:1%.00",
			world.labLines[1]
		)
		assert.matches(" choice=first ", world.labLines[1])
	end)

	describe("the option lab", function()
		local UNREACHED ---@type table<integer, table>
		local LAB ---@type table

		before_each(function()
			world.siteless[ids.armsy] = true -- the places of a lab are kept once made: before the first choice
			SgoTeam.place(world, 10, "armcom", 6)
			SgoTeam.behaviour(world, 10)
			LAB = { id = 600, ready = true, UNIT = world.DEFS[ids.armlab] }
			world.ai.labstm.Labs = function()
				return { [600] = LAB }
			end
			UNREACHED = {}
			world.ai.labstm.UNREACHED = UNREACHED
		end)

		---@param why string|false
		local function unreached(why)
			UNREACHED[600] = { army = why }
		end

		local function newLab()
			return labstm.INPUTS.newLab(labstm)
		end

		it("is wanted only when no lab of ours reaches a target, for another kind of lab", function()
			assert.are.equal(0, newLab()) -- not known yet
			unreached(false)
			assert.are.equal(0, newLab())
			unreached("reaches")
			assert.are.equal(1, newLab())
			assert.are.equal(ids.armvp, labstm:NewLab())
			assert.matches("chose=armvp .* choice=none reaches ", world.labLines[#world.labLines])
			LAB.ready = false
			assert.are.equal(0, newLab())
		end)

		it("is chosen again at every turn, once a turn, with a line only when the choice changes", function()
			unreached("reaches")
			local chooseLab, asked = labstm.ChooseLab, 0
			labstm.ChooseLab = function(...)
				asked = asked + 1
				return chooseLab(...)
			end
			labstm:ChoiceTurn()
			assert.are.equal(ids.armvp, labstm:NewLab())
			local lines = #world.labLines
			labstm:ChoiceTurn()
			assert.are.same({ ids.armvp, 2, lines }, { labstm:NewLab(), asked, #world.labLines })
			world.stuck = { veh = true }
			assert.are.same({ ids.armvp, 2 }, { labstm:NewLab(), asked }) -- the same turn
			labstm:ChoiceTurn() -- in the same frame
			assert.are.same({ ids.armhp, 3, lines + 1 }, { labstm:NewLab(), asked, #world.labLines })
			world.stuck = { veh = true, hov = true }
			labstm:ChoiceTurn()
			assert.are.same({ 0, 4, lines + 2 }, { newLab(), asked, #world.labLines })
		end)

		it("is not wanted when no other kind reaches a target", function()
			unreached("hits")
			world.stuck = { veh = true, hov = true }
			assert.are.equal(0, newLab())
		end)

		it("is built by a builder with the kind chosen", function()
			unreached("reaches")
			local builderstm = world.ai.builderstm
			local INTENT = { job = "lab", pending = 1 }
			assert.is_true(builderstm:tryIntent(builderstm.BUILDERS[10], INTENT))
			local order = world.orders[#world.orders]
			assert.are.equal(-ids.armvp, order.commands[1])
		end)
	end)
end)
