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
		UNIT.maxRange, UNIT.strikeRange, UNIT.metalCost, UNIT.energyCost = 0, 0, 100, 1000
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
		world.shares = { veh = { 0.9, 0.9 } } -- by their weight the vehicles are a little under the bots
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
		assert.are.near(0.85 * 1.1, SCORES.armvp, 1e-9)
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

	-- order 156 (pandaro)
	describe("the front of the team", function()
		local GETS ---@type table<string, boolean[]> mtype -> by front (1 north, 2 plain, 3 sea), a lab of it gets there
		local told, front ---@type table?, integer

		before_each(function()
			GETS = { bot = { true, true, false }, veh = { false, true, false }, hov = { true, true, true } }
			GETS.shp = { false, false, true }
			front, told = 1, nil
			world.shares = { bot = { 0.8, 0.8 }, veh = { 1, 1 }, hov = { 1, 1 }, shp = { 0.1, 0.1 } }
			world.ai.frontsam = {
				FRONTS = { {}, {}, {} },
				OfTeam = function()
					return front
				end,
				Arrives = function(_, at, mtype)
					return GETS[mtype][at]
				end,
				TeamReaches = function(_, team, REACHES)
					told = { team, REACHES[1] or false, REACHES[2] or false, REACHES[3] or false }
					front = front == 3 and not REACHES[3] and 2 or front
				end,
			}
		end)

		local function first()
			return world.DEFS[labstm:FirstLab("arm")].name
		end

		it("leaves out the labs that do not get there, the best vote too, and only for the first lab", function()
			assert.are.equal("armlab", first())
			assert.matches(" out=armsy:front,armvp:front ", world.labLines[1])
			assert.are.same({ SgoTeam.TEAM, true, true, true }, told)
			front = 2
			assert.are.equal("armvp", first())
			assert.are.equal("armvp", (choose()))
		end)

		it("of the sea has a shipyard whatever its vote, if it reaches a target", function()
			front = 3
			assert.are.equal("armsy", first())
			world.stuck = { shp = true }
			assert.are.equal("armvp", first())
			assert.are.same({ SgoTeam.TEAM, true, true, false }, told) -- not the hovers, that get there
			assert.are.equal(2, front)
		end)

		it("is reached by a lab if most of its army gets there", function()
			local Candidates, both = world.ai.lotsgm.Candidates, { ids.armflash, ids.armsh } -- half of them by water
			world.ai.lotsgm.Candidates = function(self, labDefId, purpose)
				return purpose == "army" and labDefId == ids.armvp and both or Candidates(self, labDefId, purpose)
			end
			world.siteless[ids.armsy] = true
			front = 3
			first()
			assert.are.same({ SgoTeam.TEAM, true, true, false }, told)
			both[3] = ids.armsh
			GETS.hov = { true, true, true }
			first()
			assert.are.same({ SgoTeam.TEAM, true, true, false }, told) -- now it is a lab of hovers
		end)

		it("is not reached by a lab whose army reaches a target for a small part only", function()
			local Candidates, ships = world.ai.lotsgm.Candidates, { ids.armdecade, ids.armsh, ids.armdecade }
			world.ai.lotsgm.Candidates = function(self, labDefId, purpose)
				return purpose == "army" and labDefId == ids.armsy and ships or Candidates(self, labDefId, purpose)
			end
			world.stuck = { shp = true } -- one in three gets to a target
			front = 3
			assert.are.equal("armvp", first())
			assert.are.same({ SgoTeam.TEAM, true, true, false }, told)
			world.stuck, front = {}, 3
			assert.are.equal("armsy", first())
		end)

		it("leaves no lab out if none gets anywhere", function()
			GETS = { bot = {}, veh = {}, hov = {}, shp = {} }
			assert.are.equal("armvp", first())
			assert.are.same({ SgoTeam.TEAM, false, false, false }, told)
		end)
	end)

	-- order 147 (pandaro): the team that starts with the lab of planes
	describe("the lab of planes of the alliance", function()
		local TEAM = SgoTeam.TEAM
		local rolls, bb ---@type number[], string[]
		local OURS ---@type table<integer, boolean>

		before_each(function()
			rolls, bb = {}, {}
			OURS = { [TEAM] = true, [2] = true, [3] = true, [4] = true }
			world.env.AirSwitch.ON = true
			world.env.math.random = function()
				assert(#rolls > 0, "a draw too many")
				return table.remove(rolls, 1)
			end
			world.env.DebugGM.BLACKBOX = true
			world.env.DebugGM.BB = function(_, team, kind, text)
				bb[#bb + 1] = kind == "airstart" and team .. " " .. kind .. " " .. text or nil
			end
			world.ai.ecoam.isOurs = function(_, team)
				return OURS[team] == true
			end
			-- from the middle of the map (512, 384): 0, 100, 300, 600 elmos
			world.ai.alliesam.TEAMS = { TEAM, 2, 3, 4 }
			world.starts[TEAM], world.starts[2] = { x = 512, z = 384 }, { x = 412, z = 384 }
			world.starts[3], world.starts[4] = { x = 212, z = 384 }, { x = -88, z = 384 }
		end)

		local function first()
			return world.DEFS[labstm:FirstLab("arm")].name
		end

		it("off, draws nothing, writes nothing and changes no first lab", function()
			world.env.AirSwitch.ON = false
			assert.are.equal("armlab", first())
			assert.is_nil(world.ai.signalsam.airTeam)
			assert.are.same({}, bb)
		end)

		it("comes with the players less one over 7, for one team by how much farther back it starts", function()
			rolls = { 0.42, 0.35 } -- 3/7 is 0.43; of 1000 elmos in all team 2 has 100, team 3 300, team 4 600
			assert.are.equal("armlab", first())
			assert.are.equal(3, world.ai.signalsam.airTeam)
			assert.are.same(
				{ "1 airstart players=4 prob=0.43 roll=0.42 weights=1:0,2:100,3:300,4:600 chose=3 why=draw" },
				bb
			)
			labstm.teamId = 3 -- the team drawn: no other draw
			assert.are.equal("armap", first())
			assert.are.equal(1, #bb)
		end)

		it("does not come over that chance, nor with less than 4 players", function()
			rolls = { 0.43, 0.35 }
			assert.are.equal("armlab", first())
			assert.is_false(world.ai.signalsam.airTeam)
			world.ai.signalsam.airTeam = nil
			world.ai.alliesam.TEAMS = { TEAM, 2, 3 }
			rolls = { 0, 0.35 }
			first()
			assert.is_false(world.ai.signalsam.airTeam)
		end)

		it("goes to no player that is not of SGO, that counts for the chance and as the most advanced", function()
			OURS[TEAM], OURS[4] = nil, nil
			rolls = { 0.42, 0.99 }
			first()
			assert.are.equal(3, world.ai.signalsam.airTeam)
		end)

		it("is drawn in equal parts if all start as far, and forced comes with any number of players", function()
			world.ai.alliesam.TEAMS = { TEAM, 2 }
			world.starts[2] = { x = 512, z = 384 }
			world.env.AirSwitch.FORCED = true
			for left, team in pairs({ [0.49] = TEAM, [0.51] = 2 }) do
				world.ai.signalsam.airTeam = nil
				rolls = { 0.99, left }
				assert.are.equal(team == TEAM and "armap" or "armlab", first())
				assert.are.equal(team, world.ai.signalsam.airTeam)
			end
		end)

		it("is the one of a team with no place for a lab of the land, with no draw, if that is the first", function()
			for _, name in ipairs({ "armsy", "armhp", "armlab", "armvp" }) do
				world.siteless[ids[name]] = true
			end
			assert.are.equal("armap", first())
			assert.are.equal(TEAM, world.ai.signalsam.airTeam)
			assert.is_truthy(bb[1]:find("chose=1 why=place", 1, true))
		end)

		-- order 156 (pandaro)
		it("leaves the team drawn on the land if anybody of the alliance has a lab of planes", function()
			world.ai.signalsam.airTeam = TEAM
			assert.are.equal("armap", first())
			world.ai.alliesam.LAB_LIST[1] = { team = 9, defId = ids.armlab }
			local LAB = world.DEFS[ids.armlab]
			LAB.maxRange, LAB.strikeRange, LAB.metalCost, LAB.energyCost = 0, 0, 500, 1000
			assert.are.equal("armap", first())
			world.ai.alliesam.LAB_LIST[2] = { team = 9, defId = ids.armap } -- a player not of SGO
			assert.are.equal("armvp", first()) -- as the others: a lab of bots is there
		end)

		it("leaves the team drawn on the land if it has no place for the lab of planes", function()
			world.ai.signalsam.airTeam = TEAM
			world.siteless[ids.armap] = true
			assert.are.equal("armlab", first())
		end)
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
			{ "armvp", 0.93500000000000016, false },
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
		world.shares = { bot = { 0.5, 0.5 }, veh = { 0.4, 0.4 }, hov = { 1, 1 }, shp = { 0.5, 0.5 } }
		assert.are.equal("armlab", (choose()))
		world.stuck = { bot = true, veh = true, shp = true }
		assert.are.equal("armhp", (choose()))
	end)

	it("puts the hovers behind at the same vote and reach, and the lower unit def ID first of two as good", function()
		world.siteless[ids.armsy] = true
		world.shares = { veh = { 1 / 1.1, 1 / 1.1 } }
		local name, SCORES = choose()
		assert.are.equal("armlab", name)
		assert.are.same({ 1, 1 }, { SCORES.armlab, SCORES.armvp })
		assert.is_true(SCORES.armhp < SCORES.armlab)
	end)

	-- order 156 (pandaro)
	it("puts the vehicles before the bots if they have at least nine tenths of their vote and reach", function()
		world.siteless[ids.armsy] = true
		world.shares = { veh = { 0.97, 0.97 } }
		local name, SCORES = choose()
		assert.are.equal("armvp", name)
		assert.are.near(1.067, SCORES.armvp, 1e-9)
		world.shares = { veh = { 0.86, 0.86 } }
		name, SCORES = choose()
		assert.are.equal("armlab", name)
		assert.are.near(0.946, SCORES.armvp, 1e-9)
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
		assert.matches(" choice=provisional .* front=0 frontreach= bots=0 vehicles=0 mix=$", world.labLines[1])
	end)

	it("mixes no lab that is not of bots or vehicles, and the two also where nothing reaches a target", function()
		local COUNT = { bot = 0, vehicle = 1, naval = 5, hover = 5 }
		local function mixed()
			return world.DEFS[labstm:ChooseLab("arm", nil, true, COUNT)].name
		end
		world.shares = { bot = { 0.5, 0.5 }, veh = { 0.5, 0.5 }, shp = { 0.8, 0.8 }, hov = { 1, 1 } }
		assert.are.equal("armsy", mixed()) -- five already
		world.stuck = { bot = true, veh = true, hov = true, shp = true }
		world.shares.shp = { 0.1, 0.1 }
		assert.are.equal("armlab", mixed()) -- 0.5 against 0.55 / 2
		COUNT.vehicle = 0
		assert.are.equal("armvp", mixed())
	end)

	-- order 156 (pandaro)
	describe("the first lab, chosen when it is ordered", function()
		local builderstm, commander ---@type table, table

		before_each(function()
			world.siteless[ids.armsy] = true
			SgoTeam.place(world, 10, "armcom", 6)
			commander = SgoTeam.behaviour(world, 10)
			builderstm = world.ai.builderstm
			world.labLines = {}
			local LAB = world.DEFS[ids.armlab] -- what Players.Facts asks of a building
			LAB.maxRange, LAB.strikeRange, LAB.metalCost, LAB.energyCost = 0, 0, 500, 1000
		end)

		-- the kinds of the labs of count teams, one after the other, each ordered: b and v. vehicles: the vote of theirs,
		-- the one of the bots is 1. north: the one of them whose front only the bots get to
		local function line(count, vehicles, north)
			local KINDS, signalsam = {}, world.ai.signalsam
			signalsam.FIRST_LABS = {}
			world.shares = { veh = { vehicles, vehicles } }
			for team = 1, count do
				labstm.teamId = team
				world.stuck = { veh = team == north }
				local defId = labstm:FirstLab("arm", true)
				labstm:FirstOrdered()
				KINDS[team] = defId == ids.armlab and "b" or defId == ids.armvp and "v" or "?"
			end
			return table.concat(KINDS)
		end

		it("mixes bots and vehicles in the alliance: the table of the order", function()
			assert.are.same({ "v", "vbv", "vbvbvbvb" }, { line(1, 0.97), line(3, 0.97), line(8, 0.97) }) -- Comet
			assert.are.same({ "bvb", "bvbvbvbv" }, { line(3, 0.86), line(8, 0.86) }) -- Ascendancy
			for north = 1, 7 do
				local kinds = line(8, 0.86, north)
				assert.are.equal("b", kinds:sub(north, north))
				assert.are.equal(4, select(2, kinds:gsub("b", "")))
			end
			assert.are.equal("bvbvbvbb", line(8, 0.86, 8)) -- the last one has no choice
		end)

		local function team() -- the lab and the builder of the team, by name, as everybody reads them
			local DEFS, FACTION = builderstm.DEFS, builderstm.FACTION
			assert.are.same({ ids[FACTION.lab], ids[FACTION.builder] }, { DEFS.lab, DEFS.builder })
			assert.are.equal(FACTION.builder, builderstm.BUILDER.name)
			return FACTION.lab .. " " .. FACTION.builder
		end

		it("is another one at every try, with its builder, till one is begun, and the same for good after", function()
			assert.are.equal("armlab armck", team())
			world.stuck = { bot = true }
			assert.is_true(builderstm:tryOpening(commander, "lab"))
			assert.are.equal("armvp armcv", team())
			assert.are.equal(-ids.armvp, world.orders[#world.orders].commands[1])
			assert.are.equal(ids.armvp, world.ai.signalsam.FIRST_LABS[SgoTeam.TEAM])
			assert.matches("chose=armvp .* choice=first ", world.labLines[1])
			world.stuck = { veh = true }
			assert.is_true(builderstm:tryOpening(commander, "lab"))
			assert.are.equal("armlab armck", team())
			assert.are.equal(ids.armlab, world.ai.signalsam.FIRST_LABS[SgoTeam.TEAM])
			labstm:Add({ id = 600, UNIT = world.DEFS[ids.armlab] })
			world.stuck = { bot = true }
			builderstm:tryOpening(commander, "lab")
			assert.are.equal("armlab armck", team())
			assert.are.equal(2, #world.labLines)
		end)

		it("with no place is not ordered: no one is told, no line", function()
			builderstm.tryPlace = function()
				return false
			end
			assert.is_false(builderstm:tryOpening(commander, "lab"))
			assert.are.same({}, world.ai.signalsam.FIRST_LABS)
			assert.are.same({}, world.labLines)
		end)

		it("counts the labs of the alliance, of anybody and under way, and the ones ordered, each once", function()
			local LIST, signalsam = world.ai.alliesam.LAB_LIST, world.ai.signalsam
			LIST[1] = { team = 2, defId = ids.armlab, finished = false }
			LIST[2] = { team = 3, defId = ids.armvp, finished = true }
			signalsam:FirstLab(2, ids.armlab) -- its yard is there
			signalsam:FirstLab(4, ids.armvp) -- ordered only
			signalsam:FirstLab(SgoTeam.TEAM, ids.armvp) -- ours, tried before
			assert.are.same({ bot = 1, vehicle = 2 }, labstm:knownLabs())
			assert.is_true(builderstm:tryOpening(commander, "lab"))
			assert.matches(" bots=1 vehicles=2 mix=armlab:1%.00>0%.50,armvp:0%.99>0%.33$", world.labLines[1])
			signalsam:TeamGone(4)
			assert.are.same({ bot = 1, vehicle = 1 }, labstm:knownLabs())
		end)

		it("keeps the team on its front (Settles), and its line says who gets there", function()
			local settled = 0
			world.ai.frontsam = {
				FRONTS = { {}, {} },
				OfTeam = function()
					return 2
				end,
				Arrives = function(_, front, mtype)
					return mtype ~= "veh" or front == 1
				end,
				TeamReaches = function() end,
				Settles = function(_, which)
					settled = which
				end,
			}
			assert.is_true(builderstm:tryOpening(commander, "lab"))
			assert.are.equal(SgoTeam.TEAM, settled)
			assert.matches(" front=2 frontreach=armlab:1%.00,armhp:1%.00,armvp:0%.00 bots=0", world.labLines[1])
		end)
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

		it("is chosen in ChoiceTurn, with no question, and by what is there at that moment", function()
			unreached("reaches")
			labstm:ChoiceTurn()
			world.stuck = { veh = true } -- before anybody asks
			assert.are.equal(ids.armvp, labstm:NewLab())
		end)

		it("is not looked for at the turn while a lab of ours reaches a target, nor with no lab ready", function()
			local asked = 0
			labstm.ChooseLab = function()
				asked = asked + 1
				return nil, {}
			end
			unreached(false)
			labstm:ChoiceTurn()
			unreached("reaches")
			LAB.ready = false
			labstm:ChoiceTurn()
			assert.are.same({ 0, false }, { asked, labstm.newLabKnown })
			LAB.ready = true -- between two turns: at the first question
			assert.are.same({ 0, 1 }, { newLab(), asked })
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
