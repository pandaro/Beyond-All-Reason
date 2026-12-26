---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- order 109 (pandaro): a team of Armada with builders of Cortex, given by an ally: each makes the buildings of its own
-- side, and the counts see the ones of every side
describe("SGO the builders of another side", function()
	local world ---@type table
	local ids ---@type table<string, integer>
	local builderstm, buildingstm, managementtm ---@type table, table, table
	local ARM, COR ---@type table<string, string>, table<string, string> FactionLists
	local nextID ---@type integer

	local SPOTS = { { x = 300, y = 10, z = 700 }, { x = 1000, y = 10, z = 700 } }
	local T1 =
		{ "mex", "geo", "solar", "advsol", "lab", "llt", "wind", "storage", "nano", "mstorage", "converter", "radar" }
	local T2 = { "mex2", "fusion", "afusion", "ageo", "aconverter" }

	local function copy(from, name) -- the unit of Armada from as one of Cortex, before the modules are loaded
		local DEFS, UNIT = world.DEFS, {}
		for field, value in pairs(DEFS[ids[from]]) do
			UNIT[field] = value
		end
		UNIT.name, UNIT.side, UNIT.defId, UNIT.BUILDS = name, "cor", #DEFS + 1, {}
		DEFS[UNIT.defId], ids[name] = UNIT, UNIT.defId
		world.ai.armygm.UNITS[name] = UNIT
		return UNIT
	end

	local function builder(name, post) -- of the team, with no job
		nextID = nextID + 1
		SgoTeam.place(world, nextID, name, 1, 400, 400)
		local behaviour = SgoTeam.behaviour(world, nextID)
		behaviour.ready, behaviour.post, behaviour.exit = true, post, nextID
		return behaviour
	end

	local function start(unit) -- the building that the builder goes to make, started: its unit ID
		nextID = nextID + 1
		SgoTeam.place(world, nextID, world.DEFS[unit.defID].name, 1, unit.x, unit.z).beingBuilt = true
		SgoTeam.created(world, nextID, unit.id)
		return nextID
	end

	local function stored(energy) -- the part of the energy stored, asked 1.2 times the income
		world.metal, world.energy = 0.5 * world.metalStorage, energy * 1000
		world.flows.metal.income, world.flows.energy.income, world.flows.energy.pull = 90, 3000, 3600
		world.frame = world.frame + 480
		world.ai.economytm:Update()
		managementtm:refresh(true)
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		ids, nextID = world.ids, 1000
		-- the lists, before the modules read them
		world.env.VFS.Include("luarules/gadgets/ai/SGO/faction_lists.lua")
		ARM, COR = world.env.FactionLists.arm, world.env.FactionLists.cor
		local CON, ADVANCED = copy("armck", "corck"), copy("armack", "corack")
		for _, kind in ipairs(T1) do
			copy(ARM[kind], COR[kind])
			CON.BUILDS[#CON.BUILDS + 1] = COR[kind]
		end
		for _, kind in ipairs(T2) do
			copy(ARM[kind], COR[kind])
			ADVANCED.BUILDS[#ADVANCED.BUILDS + 1] = COR[kind]
		end
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		builderstm, buildingstm = world.ai.builderstm, world.ai.buildingstm
		managementtm = world.ai.managementtm
		SgoTeam.place(world, 10, "armcom", world.grid:GridToIndex(2, 2))
		SgoTeam.behaviour(world, 10)
		stored(0.5)
	end)

	it("at the place won by the army who comes makes the ones of its own side (order 111)", function()
		local con, asked = builder("corck", "static"), {}
		local WON = { i = 1, x = 1000, z = 700, SPOTS = { 2 }, GEOS = {}, waits = true, held = true, frame = 0 }
		world.ai.tactictm.WON = WON
		builderstm.tryOutpost = function(self, who, kind)
			asked[#asked + 1] = self:DefOf(who, kind)
			return false
		end
		world.ai.alliesam.RadarDistance = function()
			return math.huge
		end
		world.ai.statictm.Vote = function(self, _, defID)
			asked[#asked + 1], self.VOTES[1] = defID, nil
			return 0
		end
		builderstm:victoryTurn(100)
		assert.same({ "mex", ids[COR.mex] }, { con.job, con.defID }) -- no place for the tower now
		world.ai.tactictm.HoldsPlace = function()
			return true
		end
		buildingstm.SPOT_STATE[2] = 900
		builderstm:victoryJob(con)
		assert.same({ ids[COR.llt], ids[COR.radar] }, asked)
	end)

	it("the kind is of the side of the builder, nothing that it does not build", function()
		local CASES =
			{ { "armck", ARM, T1, T2 }, { "corck", COR, T1, T2 }, { "armack", ARM, T2, T1 }, { "corack", COR, T2, T1 } }
		for _, CASE in ipairs(CASES) do
			local unit = builder(CASE[1])
			for _, kind in ipairs(CASE[3]) do
				if kind ~= "lab" then -- armck builds no lab in these worlds
					assert.equal(ids[CASE[2][kind]], builderstm:DefOf(unit, kind), CASE[1] .. " " .. kind)
				end
			end
			for _, kind in ipairs(CASE[4]) do
				if kind ~= "lab" then
					assert.is_nil(builderstm:DefOf(unit, kind), CASE[1] .. " " .. kind)
				end
			end
		end
		assert.equal(ids.armmex, builderstm.DEFS.mex) -- the team stays of Armada
	end)

	it("of level 1: each makes its own energy, nano turret, converter and extractor", function()
		for _, CASE in ipairs({ { "armck", ARM }, { "corck", COR } }) do
			local unit, LIST = builder(CASE[1], "eco"), CASE[2]
			assert.is_true(builderstm:tryEnergy(unit, {}))
			local energy = world.DEFS[unit.defID].name
			assert.is_true(energy == LIST.solar or energy == LIST.wind or energy == LIST.advsol, energy)
			assert.is_true(builderstm:tryPlace(unit, "nano", builderstm:DefOf(unit, "nano"), "mix"))
			assert.equal(ids[LIST.nano], unit.defID)
			assert.is_true(builderstm:tryMex(unit))
			assert.equal(ids[LIST.mex], unit.defID)
		end
	end)

	it("of level 2: each makes its own fusion and converter by the storage", function()
		for _, CASE in ipairs({ { "armack", ARM }, { "corack", COR } }) do
			local unit, LIST = builder(CASE[1], "eco"), CASE[2]
			stored(0.77)
			assert.is_true(builderstm:t2EcoJob(unit))
			assert.equal(ids[LIST.fusion], unit.defID)
			stored(0.81)
			assert.is_true(builderstm:t2EcoJob(unit))
			assert.equal(ids[LIST.aconverter], unit.defID)
			unit:OwnerDead()
		end
	end)

	it("the counts see the buildings of every side, finished or under way", function()
		local function count(kind)
			return { buildingstm:CountOf(ids[ARM[kind]]) }
		end
		local cor, arm = builder("corack", "eco"), builder("armack", "mex")
		assert.is_true(builderstm:tryFusion(cor))
		assert.same({ 1, 1, 0 }, count("fusion"))
		assert.is_false(managementtm:YardFree(ids.armfus, arm))
		local fusion = start(cor)
		assert.same({ 1, 1, 1 }, count("fusion"))
		SgoTeam.finished(world, fusion) -- its builder goes to make another one
		assert.same({ 2, 1, 0 }, count("fusion"))
		stored(0.77)
		assert.equal(1, managementtm:Input("fusions"))
		assert.is_true(world.ai.alliesam:FusionAlive(SgoTeam.TEAM, "fusion"))
		assert.is_false(world.ai.alliesam:FusionAlive(SgoTeam.TEAM, "afusion"))
		-- a converter of Cortex under way: no other one with one at a time, of Armada neither
		local converted = managementtm:Input("converted")
		assert.is_true(builderstm:tryAconverter(cor, { pending = 1 }))
		assert.is_false(builderstm:tryAconverter(arm, { pending = 1 }))
		SgoTeam.finished(world, start(cor))
		stored(0.77)
		assert.is_true(managementtm:Input("converted") > converted)
	end)

	it("an advanced fusion of Cortex: no normal one of Armada, the advanced one", function()
		nextID = nextID + 1
		SgoTeam.place(world, nextID, "corafus", 1, 900, 200)
		SgoTeam.created(world, nextID)
		local arm = builder("armack", "eco")
		assert.is_true(builderstm:tryFusion(arm))
		assert.equal(ids.armafus, arm.defID)
	end)
end)
