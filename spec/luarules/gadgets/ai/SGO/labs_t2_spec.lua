---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local SECOND = 30

describe("SGO the level 2", function()
	local world ---@type table
	local ids ---@type table<string, integer>
	local tactictm, managementtm, nanostm ---@type table, table, table
	local builderstm ---@type table
	local buildingstm ---@type table
	local labstm ---@type table
	local nextID ---@type integer

	-- the extractors of ours go on them: 1 and 2 near the start, 384, 384; 3 far
	local SPOTS = {
		{ x = 300, y = 10, z = 300 },
		{ x = 520, y = 10, z = 300 },
		{ x = 1000, y = 10, z = 700 },
		{ x = 300, y = 10, z = 600 },
	}

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		ids = world.ids
		nextID = 1000
		world.env.math.random = function() -- LabsTM draws the best
			return 0
		end
		SgoTeam.load(world)
		world.ai.enemyam.STARTS[SgoTeam.ENEMY_TEAM] = world.starts[SgoTeam.ENEMY_TEAM]
		labstm = SgoTeam.loadLabs(world)
		tactictm, managementtm, nanostm = world.ai.tactictm, world.ai.managementtm, world.ai.nanostm
		builderstm, buildingstm = world.ai.builderstm, world.ai.buildingstm
		SgoTeam.place(world, 10, "armcom", cell(2, 2))
		SgoTeam.behaviour(world, 10)
	end)

	-- the economy after the short average of EconomyTM: the part of the metal storage full (held), metal made over spent
	-- (surplus), the incomes, and the levels now
	local function economy(held, surplus, metalIncome, energyIncome)
		local economytm = world.ai.economytm
		economytm.MetalRatio = function()
			return surplus
		end
		world.flows.metal.income, world.flows.energy.income = metalIncome, energyIncome
		world.metal = held * world.metalStorage
		world.frame = world.frame + 16 * SECOND
		economytm:Update()
		managementtm:refresh(true)
		labstm:refresh(true)
	end

	local function intent(name) -- the record of the option for the team
		for _, module in ipairs({ managementtm, labstm }) do
			for _, RECORD in ipairs(module.INTENTS) do
				if RECORD.name == name then
					return RECORD
				end
			end
		end
	end

	local ONE = { pending = 1 } -- the eco of level 2 takes its jobs one at a time (t2EcoJob)

	local function lines(pattern)
		local found = {}
		for _, line in ipairs(world.echoes) do
			if string.find(line, pattern) then
				found[#found + 1] = line
			end
		end
		return found
	end

	-- a unit of the team made by builderID at x, z (in the cell i), finished unless underWay
	local function make(name, x, z, builderID, underWay)
		nextID = nextID + 1
		local unit = SgoTeam.place(world, nextID, name, 1, x, z)
		unit.beingBuilt = true
		SgoTeam.created(world, nextID, builderID)
		if not underWay then
			SgoTeam.finished(world, nextID)
		end
		return nextID
	end

	-- a builder of the team at x, z, out of its lab
	local function builder(name, x, z)
		nextID = nextID + 1
		SgoTeam.place(world, nextID, name, 1, x, z)
		local behaviour = SgoTeam.behaviour(world, nextID)
		behaviour:OwnerBuilt()
		return behaviour
	end

	-- a lab of the team in the middle of the cell i, made by the commander and finished; its LabsB
	local function lab(name, i)
		nextID = nextID + 1
		local unit = SgoTeam.place(world, nextID, name, i)
		unit.beingBuilt = true
		SgoTeam.created(world, nextID, 10)
		local behaviour = SgoTeam.arrived(world, nextID, "LabsB")
		SgoTeam.finished(world, nextID)
		behaviour:OwnerBuilt()
		return behaviour
	end

	local function orderOf(unitID) -- the first command of its last order, and the x, z of its first params
		for n = #world.orders, 1, -1 do
			local order = world.orders[n]
			if order.unit == unitID then
				local params = order.params[1] or {}
				return order.commands[1], params[1], params[3]
			end
		end
	end

	it(
		"is the advanced lab that the builder of our first lab builds, and its units are the ones of the team",
		function()
			assert.are.equal(ids.armck, builderstm.DEFS.builder)
			assert.are.equal(ids.armalab, labstm:T2Lab())
			assert.are.same(
				{ ids.armmoho, ids.armfus, ids.armmmkr },
				{ builderstm.DEFS.mex2, builderstm.DEFS.fusion, builderstm.DEFS.aconverter }
			)
		end
	)

	it("is never a lab of planes, of the ones that the builder builds", function()
		local DEFS = world.DEFS
		local defId = #DEFS + 1
		DEFS[defId] = { defId = defId, name = "armaap", isImmobile = true, isFactory = true, techLevel = 2 }
		DEFS[defId].BUILDS, DEFS[defId].metalCost, DEFS[defId].side = { "armfig" }, 100, "arm"
		DEFS[defId + 1] = { defId = defId + 1, name = "armfig", mtype = "air", BUILDS = {}, techLevel = 2 }
		for _, UNIT in ipairs({ DEFS[defId], DEFS[defId + 1] }) do
			world.ai.armygm.UNITS[UNIT.name] = UNIT
		end
		table.insert(DEFS[ids.armck].BUILDS, 1, "armaap") -- cheaper, and first
		labstm.T2_LABS = {}
		assert.are.equal(ids.armalab, labstm:T2Lab())
	end)

	-- n nano turrets of the base, for INPUTS.nanos (order 82: a value of t2Due)
	local function nanos(n)
		local count = buildingstm.CountOf
		buildingstm.CountOf = function(this, defId, ...)
			if defId == builderstm.DEFS.nano then
				return n, 0, 0
			end
			return count(this, defId, ...)
		end
	end

	describe("the option lab:t2", function()
		it("is wanted when due, with the storage empty too; the incomes only lower it", function()
			local weight = labstm.WEIGHTS["lab:t2"]
			nanos(3)
			economy(0, 0, 34, 800) -- the storage empty, all spent: no veto (order 32)
			assert.are.equal(weight, intent("lab:t2").score)
			economy(0.8, 1.5, 32, 100) -- the energy income low: no veto
			assert.is_true(math.abs(weight * 0.7 - intent("lab:t2").score) < 1e-9)
		end)

		-- order 119 (pandaro): the sum of the income (80% to 120% of the metal due), the metal stored over the storage, the
		-- nano turrets of the base (0 to 3) and our army over both (1/3 to 2/3), each from 0 to 1 and 0.1 more, at least 2.7
		describe("is due with the sum of income, storage, nanos and army at least 2.7", function()
			local count ---@type function
			before_each(function()
				count = buildingstm.CountOf
				world.metalDue = 30.6 -- Comet Catcher, 3 against 3
			end)

			-- share: the income over the metal due; ours, theirs: the armies, in metal
			local function due(share, held, turrets, ours, theirs)
				buildingstm.CountOf = count
				nanos(turrets)
				world.ai.alliesam.PURPOSES[SgoTeam.TEAM].armyMetal, world.enemyArmy = ours, theirs
				economy(held, 1.5, share * 30.6, 800)
				local sum = labstm:t2Sum(false)
				return labstm.VALUES.t2Due, math.floor(sum * 100 + 0.5) / 100
			end

			it("with the metal due, 3 nanos and an army at par, only with metal stored", function()
				assert.are.same({ 0, 2.4 }, { due(1, 0, 3, 1000, 1000) })
				assert.are.same({ 1, 2.75 }, { due(1, 0.35, 3, 1000, 1000) })
				assert.are.same({ 1, 2.75 }, { due(1.14, 0, 3, 1000, 1000) })
			end)

			it("the income: 80% of the metal due 0, all of it 0.5, 120% 1; with nothing due 1", function()
				assert.are.same({ 0, 1.9 }, { due(0.5, 0, 3, 1000, 1000) })
				assert.are.same({ 0, 1.9 }, { due(0.8, 0, 3, 1000, 1000) })
				assert.are.same({ 0, 2.4 }, { due(1, 0, 3, 1000, 1000) })
				assert.are.same({ 1, 2.9 }, { due(1.2, 0, 3, 1000, 1000) })
				assert.are.same({ 1, 2.9 }, { due(2, 0, 3, 1000, 1000) })
				world.metalDue = 0
				assert.are.same({ 1, 2.9 }, { due(0, 0, 3, 1000, 1000) })
			end)

			it("the army: half of theirs 0, par 0.5, double 1; nothing on both sides is par", function()
				assert.are.same({ 0, 2.4 }, { due(1.2, 0, 3, 500, 1000) })
				assert.are.same({ 1, 2.9 }, { due(1.2, 0, 3, 1000, 1000) })
				assert.are.same({ 1, 3.4 }, { due(1.2, 0, 3, 2000, 1000) })
				assert.are.same({ 1, 2.9 }, { due(1.2, 0, 3, 0, 0) })
				assert.are.same({ 1, 3.4 }, { due(1.2, 0, 3, 100, 0) })
				assert.are.same({ 0, 2.4 }, { due(1.2, 0, 3, 0, 100) })
			end)

			it("with the income and the nanos full and an army at half of theirs, only with metal stored", function()
				assert.are.same({ 0, 2.6 }, { due(2, 0.2, 5, 500, 1000) })
				assert.are.same({ 1, 2.8 }, { due(2, 0.4, 5, 500, 1000) })
				assert.are.same({ 1, 3.4 }, { due(2, 1, 5, 500, 1000) })
			end)

			it("is written with its four values, the sum and the metal due when it changes", function()
				due(1, 0, 3, 1000, 1000)
				due(1, 0, 3, 2000, 1000)
				due(1, 0, 3, 2000, 1000)
				due(1, 0, 3, 1000, 1000)
				local LINES = lines("^%[SGO t2%] team=1 frame=%d+ event=due ")
				assert.are.equal(2, #LINES)
				assert.matches(
					"due=1 income=30%.6:0%.50 stored=0%.00:0%.00 nanos=3:1%.00 army=0%.67:1%.00 sum=2%.90 owed=30%.6$",
					LINES[1]
				)
				assert.matches(" due=0 .* army=0%.50:0%.50 sum=2%.40 owed=30%.6$", LINES[2])
			end)
		end)

		it("is the first intent to build with the metal in excess and a low energy income", function()
			world.energy, world.flows.energy.pull = 100, 120 -- the energy wanted (order 52): an intent too
			nanos(3)
			economy(0.8, 1.5, 32, 100)
			assert.are.equal("lab:t2", builderstm:toBuild()[1].name)
			local energy = intent("energy").score
			assert.is_true(energy > 0 and energy < intent("lab:t2").score)
		end)

		it(
			"is vetoed when the base is about to fall, and wanted when we are a bit behind with the base safe",
			function()
				world.ai.alliesam.PURPOSES[SgoTeam.TEAM].armyMetal, world.enemyArmy = 1600, 3000 -- behind, not under half
				nanos(3) -- due all the same (order 82)
				local weight = labstm.WEIGHTS["lab:t2"]
				economy(0.8, 1.5, 34, 800)
				assert.is_true(labstm.VALUES.advantage < 1)
				assert.are.equal(weight, intent("lab:t2").score)
				world.threat[cell(2, 2)] = 600 -- on the base, for our builder
				world.ai.militarytm.Force = function()
					return 300
				end
				economy(0.8, 1.5, 34, 800)
				assert.are.equal(2, labstm.VALUES.baseDanger)
				assert.are.equal(0, intent("lab:t2").score)
				world.ai.militarytm.Force = function()
					return 1200
				end
				economy(0.8, 1.5, 34, 800)
				assert.are.equal(weight, intent("lab:t2").score)
				world.ai.militarytm.Force = function()
					return 0
				end
				economy(0.8, 1.5, 34, 800) -- no force: the most, a veto too
				assert.are.equal(10, labstm.VALUES.baseDanger)
				assert.are.equal(0, intent("lab:t2").score)
			end
		)

		it("is wanted once: not while an advanced lab of ours is there or under way", function()
			world.ai.placementtm:Place("lab", ids.armalab, 99, world.ai.armygm.UNITS.armck)
			economy(0.8, 1.5, 34, 800)
			assert.are.equal(1, labstm.VALUES.t2Labs)
			assert.are.equal(0, intent("lab:t2").score)
		end)

		it("is built by a builder of level 1 in a free cell, and written with why", function()
			for i = 1, world.grid.gridArea do -- of an ally but 1, 2 and the cell before its door
				world.owners[i] = i ~= cell(1, 2) and i ~= cell(2, 2) and 2 or nil
			end
			economy(0.8, 1.5, 34, 800)
			nextID = nextID + 1 -- the eco (order 49: a post), first out, never ready
			SgoTeam.place(world, nextID, "armck", 1, 384, 384)
			local eco = SgoTeam.behaviour(world, nextID)
			eco.exit, eco.post, builderstm.exits = 1, "eco", 1
			economy(0.05, 1.5, 34, 800) -- order 53: out it takes an extractor, its tower after (not first, in a cell of the lab)
			local con = builder("armck", 400, 400)
			nanos(3)
			economy(0.8, 1.5, 34, 800)
			assert.is_true(builderstm:tryIntent(con, intent("lab:t2")))
			assert.are.equal(-ids.armalab, (orderOf(con.id)))
			assert.are.equal(cell(1, 2), world.grid:RawPosToIndex(con.x, con.z))
			local LINES = lines("^%[SGO t2%] team=1 frame=%d+ who=" .. con.id .. ":armck chose=armalab ")
			assert.are.equal(1, #LINES)
			assert.matches("why=t2Labs:0%.00>1%.00,t2Due:1%.00>1%.00,metalIncome:34%.00>1%.00", LINES[1])
			assert.matches(" event=chose income=34%.0:.* army=%d.* sum=%d%.%d+ owed=%d+%.%d", LINES[1])
		end)
	end)

	describe("while the advanced lab is under way", function()
		local function waitsTo(unitID) -- the WAIT sent to the unit
			local count = 0
			for _, order in ipairs(world.orders) do
				count = count + ((order.unit == unitID and order.commands[1] == CMD.WAIT) and 1 or 0)
			end
			return count
		end

		local function underWay() -- an advanced lab started by the commander on a place of ours
			local _, x, z = world.ai.placementtm:Place("lab", ids.armalab, 10, world.ai.armygm.UNITS.armck)
			local yard = make("armalab", x, z, 10, true)
			return yard, SgoTeam.arrived(world, yard, "LabsB")
		end

		it("counts in t2Building, that stops a push (TacticTM:pushBlock)", function()
			economy(0.5, 1, 34, 800)
			assert.are.equal(0, labstm.VALUES.t2Building)
			underWay()
			economy(0.5, 1, 34, 800)
			assert.are.equal(1, labstm.VALUES.t2Building)
		end)

		-- pandaro, 24 December 2026: no threshold; it costs 2600, the storage is 1000
		it("makes the T1 labs wait while the metal stored does not finish it, then they go on", function()
			labstm.Pick = function() -- no intent for the lab
				return nil
			end
			local T1 = lab("armlab", cell(3, 2))
			economy(0.5, 1, 34, 800)
			labstm:Update()
			assert.are.equal(0, waitsTo(T1.id))
			local T2, LAB = underWay()
			world.units[T2].progress = 0.9 -- 260 to go
			economy(0.27, 1, 34, 800)
			labstm:Update() -- the metal is there: they work
			assert.are.equal(0, waitsTo(T1.id))
			assert.are.equal(0, #lines("event=hold"))
			economy(0.25, 1, 34, 800)
			labstm:Update()
			assert.are.equal(1, waitsTo(T1.id))
			assert.are.equal(1, #lines("^%[SGO t2%] team=1 frame=%d+ event=hold level=1 labs=1 metal_level=0%.25"))
			world.units[T1.id].queue = { { id = CMD.WAIT } }
			world.frame = world.frame + 300
			labstm:Update() -- the WAIT stays: decision 62 does not take it away
			assert.are.equal(1, waitsTo(T1.id))
			world.units[T2].progress = 0.95 -- the same metal is enough for the 130 left
			economy(0.25, 1, 34, 800)
			labstm:Update()
			assert.are.equal(2, waitsTo(T1.id))
			assert.are.equal(1, #lines("event=release level=1 labs=1 metal_level=0%.25 seconds=%d+"))
			world.units[T1.id].queue = {}
			economy(0.06, 1, 34, 800)
			labstm:Update()
			assert.are.equal(3, waitsTo(T1.id))
			SgoTeam.finished(world, T2)
			LAB:OwnerBuilt()
			world.units[T1.id].queue = { { id = CMD.WAIT } }
			economy(0.06, 1, 34, 800)
			labstm:Update() -- finished: they go on
			assert.are.equal(4, waitsTo(T1.id))
			assert.are.equal(2, #lines("event=release"))
		end)
	end)

	describe("the advanced lab", function()
		local LAB ---@type table its LabsB

		before_each(function()
			labstm.Pick = function() -- no intent for the lab: only its queue
				return nil
			end
			LAB = lab("armalab", cell(3, 2))
		end)

		local function batches() -- the build commands of the orders of the lab
			local list = {}
			for _, order in ipairs(world.orders) do
				if order.unit == LAB.id and order.commands[1] < 0 then
					list[#list + 1] = order.commands[1]
				end
			end
			return list
		end

		it(
			"makes two builders at once (order 63), the first puts advanced extractors on the closest of ours",
			function()
				assert.are.same({ -ids.armack }, batches())
				for k = 1, 4 do
					make("armmex", SPOTS[k].x, SPOTS[k].z)
				end
				nextID = nextID + 1
				local first = SgoTeam.place(world, nextID, "armack", cell(3, 2), 640, 300)
				first.beingBuilt = true
				SgoTeam.created(world, nextID, LAB.id)
				assert.are.same({ -ids.armack, -ids.armack }, batches()) -- order 63: the second at once (the cadence)
				local con = SgoTeam.behaviour(world, nextID)
				SgoTeam.finished(world, nextID)
				con:OwnerBuilt()
				assert.are.equal("t2first", con.need)
				assert.are.same({ -ids.armmoho, 520, 300 }, { orderOf(con.id) })
				for k, spot in ipairs({ 2, 1 }) do
					make("armmoho", SPOTS[spot].x, SPOTS[spot].z, con.id)
					assert.are.equal(k, builderstm.firstMex)
				end
				assert.are.same({ -ids.armmoho, 300, 600 }, { orderOf(con.id) }) -- the third, closer than the far one
				labstm:retry()
				assert.are.same({ -ids.armack, -ids.armack }, batches())
				make("armmoho", 300, 600, con.id)
				labstm:retry()
				assert.are.same({ -ids.armack, -ids.armack }, batches()) -- not a third: the queue leaves it
				assert.are.equal(1, #lines("event=builder unit=" .. con.id .. " name=armack builders=1"))
				assert.are.equal(3, #lines("event=started kind=mex2"))
			end
		)

		it("makes the second builder at once when the first one died", function()
			nextID = nextID + 1
			SgoTeam.place(world, nextID, "armack", cell(3, 2), 640, 300)
			SgoTeam.behaviour(world, nextID):OwnerBuilt()
			SgoTeam.dead(world, nextID)
			world.ai.builderstm:Remove(world.ai.builderstm.LIST[#world.ai.builderstm.LIST])
			labstm:clear(labstm.LABS[LAB.id])
			labstm:ask(labstm.LABS[LAB.id])
			assert.are.same({ -ids.armack, -ids.armack }, batches())
		end)

		it("makes the army of its own level: LabsTM takes the advanced units", function()
			local defId = labstm:Choose(labstm.LABS[LAB.id], "army")
			assert.are.equal(ids.armzeus, defId)
		end)
	end)

	describe("the advanced extractors", function()
		it("go on our finished extractors of a lower level, one builder each, and give the one below back", function()
			local finished = make("armmex", 300, 300)
			make("armmex", 520, 300, nil, true) -- under way
			local SPOT_LIST = {}
			assert.are.equal(1, buildingstm:Upgrades(ids.armmoho, world.DEFS[ids.armack], 400, 400, SPOT_LIST))
			assert.are.same({ 1 }, SPOT_LIST)
			assert.are.same({ -1, 300, 300 }, { buildingstm:TakeUpgrade(1, ids.armmoho, 77) })
			assert.is_nil(buildingstm:TakeUpgrade(1, ids.armmoho, 78))
			assert.are.equal(0, buildingstm:Upgrades(ids.armmoho, world.DEFS[ids.armack], 400, 400, SPOT_LIST))
			local moho = make("armmoho", 300, 300, 77, true)
			assert.are.equal(moho, buildingstm.SPOT_STATE[1])
			SgoTeam.dead(world, moho) -- before it is finished: the one below is ours again
			assert.are.equal(finished, buildingstm.SPOT_STATE[1])
			assert.are.equal(1, buildingstm:Upgrades(ids.armmoho, world.DEFS[ids.armack], 400, 400, SPOT_LIST))
			moho = make("armmoho", 300, 300, 77)
			SgoTeam.dead(world, finished) -- the engine reclaims the one below
			assert.are.equal(moho, buildingstm.SPOT_STATE[1])
			assert.are.equal(0, buildingstm:Upgrades(ids.armmoho, world.DEFS[ids.armack], 400, 400, SPOT_LIST))
		end)

		it("stay promised to their builder when the extractor below dies before they are begun (order 125)", function()
			local finished = make("armmex", 300, 300)
			buildingstm:TakeUpgrade(1, ids.armmoho, 77)
			SgoTeam.dead(world, finished)
			assert.is_nil(buildingstm:TakeSpot(1, ids.armmex, 78))
			assert.are.equal(-77, buildingstm.SPOT_STATE[1])
			buildingstm:Release(-1, 77) -- the builder leaves it: free for all
			assert.are.same({ -1, 300, 300 }, { buildingstm:TakeSpot(1, ids.armmex, 78) })
		end)

		-- order 58 (pandaro): the closest spot, our extractor of level 1 or an empty one, no precedence
		describe("the closest spot, ours to upgrade or empty", function()
			local function advancedAt(x, z) -- an advanced builder at x, z, with no job
				nextID = nextID + 1
				SgoTeam.place(world, nextID, "armack", 1, x, z)
				return SgoTeam.behaviour(world, nextID)
			end

			before_each(function()
				world.env.DebugGM.BLACKBOX = true
				make("armmex", 300, 300) -- spot 1 ours; 2, 3 and 4 empty
			end)

			it("ours closer: it upgrades it; the empty one closer: it builds there, a line emptymex", function()
				local first = advancedAt(300, 380) -- 80 from 1, 220 from 4
				assert.is_true(builderstm:tryMex2(first))
				assert.are.same({ "mex2", -1 }, { first.job, first.key })
				local second = advancedAt(300, 560) -- 40 from 4
				assert.is_true(builderstm:tryMex2(second))
				assert.are.same({ "mex2", -4, -second.id }, { second.job, second.key, buildingstm.SPOT_STATE[4] })
				assert.are.equal(1, #lines("emptymex unit=" .. second.id .. " spot=4 x=300 z=600"))
			end)

			it("only empty spots: the closest", function()
				local first = advancedAt(300, 380)
				assert.is_true(builderstm:tryMex2(first)) -- spot 1
				local second = advancedAt(500, 380) -- 82 from 2
				assert.is_true(builderstm:tryMex2(second))
				assert.are.same({ "mex2", -2 }, { second.job, second.key })
			end)

			it("not an empty spot past the line, threatened or promised to another", function()
				local first = advancedAt(300, 380)
				assert.is_true(builderstm:tryMex2(first)) -- spot 1
				tactictm.BehindLine = function(_, x)
					return x ~= 520 -- 2 past the line
				end
				world.ai.enemyam.ThreatParts = function(_, _, i)
					return i == world.grid:RawPosToIndex(300, 600) and 1 or 0, 0 -- 4 threatened
				end
				buildingstm:TakeSpot(3, ids.armmex, 999) -- 3 promised
				assert.is_false(builderstm:tryMex2(advancedAt(300, 560)))
			end)
		end)

		it("are not made by a builder of level 1, nor are the extractors of level 1 by an advanced builder", function()
			make("armmex", 300, 300)
			local con = builder("armck", 400, 400)
			assert.is_false(builderstm:tryMex2(con))
			local advanced = builder("armack", 400, 400)
			assert.is_false(builderstm:tryMex(advanced, nil, nil, nil))
		end)
	end)

	describe("the T1 lab", function()
		local T1 ---@type table its LabsB
		local T2 ---@type table

		before_each(function()
			labstm.Pick = function()
				return nil
			end
			builderstm.LegalBuilders = function() -- order 60: the builders of level 1 at the legal number
				return 5, 5
			end
			T1 = lab("armlab", cell(2, 2))
			T2 = lab("armalab", cell(3, 2))
			world.units[T2.id].building = 5000
		end)

		-- a second advanced lab under way, that lacks part of the cost of the T1 lab
		local function advancedUnderWay(part)
			local unit = SgoTeam.place(world, 900, "armalab", cell(4, 2))
			unit.beingBuilt = true
			SgoTeam.created(world, 900, 10)
			SgoTeam.arrived(world, 900, "LabsB")
			world.ai.armygm.DEFS[ids.armlab].metalCost = 650 -- of BAR; the fake has none
			unit.progress = 1 - part * 650 / world.ai.armygm.DEFS[ids.armalab].metalCost
			return unit
		end

		-- order 60 (pandaro)
		it("is kept while the builders are under the legal number or with a fusion", function()
			advancedUnderWay(0.9)
			economy(0.01, 1, 34, 800)
			assert.are.equal(T1.id, managementtm:LabToReclaim())
			builderstm.LegalBuilders = function()
				return 5, 4
			end
			assert.is_nil(managementtm:LabToReclaim())
			builderstm.LegalBuilders = function()
				return 5, 5
			end
			local input = managementtm.Input
			managementtm.Input = function(self, name) -- a fusion of ours finished
				return name == "fusions" and 1 or input(self, name)
			end
			assert.is_nil(managementtm:LabToReclaim())
		end)

		it("is not reclaimed because the metal is short while the advanced lab makes something (order 95)", function()
			economy(0.01, 1, 34, 800)
			assert.is_nil(managementtm:LabToReclaim())
			local con = builder("armck", 400, 400)
			assert.are_not.equal("reclaimLab", con.need)
			assert.are.equal(0, #lines("event=reclaim"))
		end)

		it(
			"is reclaimed when its metal finishes the advanced lab under way, with the metal stored short (order 34)",
			function()
				world.units[T2.id].building = nil -- the finished one makes nothing
				local unit = advancedUnderWay(1.1) -- the T1 lab does not finish it
				economy(0.01, 1, 34, 800)
				assert.is_nil(managementtm:LabToReclaim())
				unit.progress = 1 - 0.9 * 650 / world.ai.armygm.DEFS[ids.armalab].metalCost
				assert.are.equal(T1.id, managementtm:LabToReclaim())
				local maker = builderstm.BUILDERS[10]
				maker.job, maker.buildingID = "lab", 900 -- it works on it (order 95, resumeLab)
				local con = builder("armck", 400, 400)
				assert.are.equal("reclaimLab", con.need)
				assert.are.same({ CMD.RECLAIM, T1.id }, { orderOf(con.id) })
				local other = builder("armck", 420, 400)
				assert.are_not.equal("reclaimLab", other.need)
				assert.are.equal(1, #lines("event=reclaim lab=" .. T1.id .. " builder=" .. con.id .. ".* why=finish"))
				economy(0.06, 1, 34, 800) -- over RECLAIM_LEVEL: no reclaim
				assert.is_nil(managementtm:LabToReclaim())
				SgoTeam.dead(world, T1.id)
				assert.are_not.equal("reclaimLab", con.need)
				assert.are.equal(1, #lines("event=reclaimed lab=" .. T1.id))
			end
		)

		it("is never the lab of planes (order 77)", function()
			local DEFS = world.DEFS
			local labId = #DEFS + 1
			DEFS[labId] = { defId = labId, name = "armap", isImmobile = true, isFactory = true, techLevel = 1 }
			DEFS[labId].BUILDS, DEFS[labId].metalCost, DEFS[labId].side = { "armfig" }, 600, "arm"
			DEFS[labId].xsize, DEFS[labId].zsize, DEFS[labId].buildSpeed = 12, 12, 100
			world.ai.armygm.UNITS.armap, ids.armap = DEFS[labId], labId
			advancedUnderWay(0.9) -- 585 of metal: the lab of planes would finish it
			economy(0.01, 1, 34, 800)
			assert.are.equal(T1.id, managementtm:LabToReclaim())
			T1:OwnerDead() -- the T1 lab of the land is gone: the lab of planes is the only T1 lab
			SgoTeam.dead(world, T1.id)
			lab("armap", cell(4, 3))
			economy(0.01, 1, 34, 800)
			assert.is_nil(managementtm:LabToReclaim())
		end)

		it("is kept while the metal is not short", function()
			advancedUnderWay(0.9)
			economy(0.3, 1, 34, 800)
			assert.is_nil(managementtm:LabToReclaim())
			economy(0.01, 1, 34, 800)
			assert.are.equal(T1.id, managementtm:LabToReclaim())
		end)
	end)

	-- order 60 (pandaro): the T1 lab made again
	describe("the T1 lab again", function()
		local LEGAL ---@type integer[] the legal number and the builders of level 1 alive
		local FUSIONS ---@type integer

		before_each(function()
			LEGAL, FUSIONS = { 5, 4 }, 0
			builderstm.LegalBuilders = function()
				return LEGAL[1], LEGAL[2]
			end
			local input = managementtm.Input
			managementtm.Input = function(self, name)
				if name == "fusions" then
					return FUSIONS
				end
				return input(self, name)
			end
			labstm.Pick = function()
				return nil
			end
		end)

		it(
			"is made with an advanced lab finished, none of level 1, the builders under the legal number or a fusion",
			function()
				local T1 = lab("armlab", cell(2, 3))
				assert.is_nil(labstm:T1Again()) -- no advanced lab
				T1:OwnerDead()
				SgoTeam.dead(world, T1.id)
				lab("armalab", cell(3, 2))
				assert.are.same({ ids.armlab, "builders" }, { labstm:T1Again() }) -- 4 of 5
				LEGAL[2] = 5
				assert.is_nil(labstm:T1Again()) -- 5 of 5
				FUSIONS = 1
				assert.are.same({ ids.armlab, "fusion" }, { labstm:T1Again() })
				world.env.DebugGM.BLACKBOX = true
				local eco = builderstm.BUILDERS[10] -- the commander: the fake armck makes no armlab
				assert.is_true(builderstm:tryT1Again(eco))
				assert.are.same({ "lab", ids.armlab, "t1lab" }, { eco.job, eco.defID, eco.need })
				assert.are.equal(1, #lines("t1lab unit=10 why=fusion builders=5 legal=5"))
				assert.is_nil(labstm:T1Again()) -- taken by a builder
				builderstm:release(eco)
				lab("armlab", cell(2, 3))
				assert.is_nil(labstm:T1Again()) -- one alive
			end
		)

		-- order 95: before level 2 no rule made it again, and the team made no more units
		it("is made with no lab at all, wanted or not; an advanced one under way is waited for", function()
			LEGAL[2] = 5 -- not wanted by T1Want
			local T1 = lab("armlab", cell(2, 3))
			assert.is_nil(labstm:T1Again())
			T1:OwnerDead()
			SgoTeam.dead(world, T1.id)
			assert.are.same({ ids.armlab, "nolab" }, { labstm:T1Again() })
			local commander = builderstm.BUILDERS[10]
			assert.is_true(builderstm:tryT1Again(commander, true))
			assert.is_nil(labstm:T1Again()) -- taken by a builder
			builderstm:release(commander)
			nextID = nextID + 1
			SgoTeam.place(world, nextID, "armalab", cell(3, 2)).beingBuilt = true
			SgoTeam.created(world, nextID, 10)
			local T2 = SgoTeam.arrived(world, nextID, "LabsB")
			assert.is_nil(labstm:T1Again()) -- under way
			SgoTeam.finished(world, nextID)
			T2:OwnerBuilt()
			assert.is_nil(labstm:T1Again()) -- a lab: as T1Want says
			LEGAL[2] = 4
			assert.are.same({ ids.armlab, "builders" }, { labstm:T1Again() })
			assert.is_false(builderstm:tryT1Again(commander, true)) -- the commander with an eco: only with no lab
		end)

		it("makes builders to the legal number, light scouts while fewer than 2 (up to 3), the rez; no army", function()
			local ACCEPTED = {}
			local EXECUTOR = {
				Accept = function(_, BATCH)
					ACCEPTED[#ACCEPTED + 1] = BATCH.type .. "x" .. BATCH.size
					return true
				end,
			}
			local SCOUTS, REZ = 1, 0
			world.ai.alliesam.Alive = function(_, _, purpose)
				return purpose == "scout" and SCOUTS or 0
			end
			labstm.Queued = function()
				return 0
			end
			world.ai.militarytm.RezLack = function()
				return REZ
			end
			local REC = { UNIT = world.ai.armygm.DEFS[ids.armlab] }
			assert.is_nil(labstm:T1Batch(REC, EXECUTOR)) -- no advanced lab
			local T2 = lab("armalab", cell(3, 2))
			assert.is_nil(labstm:T1Batch(T2, EXECUTOR)) -- the advanced lab its own way
			local function batch()
				local BATCH = labstm:T1Batch(REC, EXECUTOR)
				return BATCH and BATCH.type .. "x" .. BATCH.size or BATCH
			end
			assert.are.equal("builderx1", batch()) -- 4 of 5
			LEGAL[2] = 5
			assert.are.equal("scoutx2", batch()) -- 1 scout: up to 3
			SCOUTS = 2
			assert.are.equal(false, batch()) -- no rez lacking: nothing, no army
			SCOUTS, REZ = 3, 1
			assert.are.equal("rezx1", batch())
		end)

		it("is asked by a T1 lab with the advanced lab finished: a builder", function()
			lab("armalab", cell(3, 2))
			local T1 = lab("armlab", cell(2, 2))
			assert.are.equal(-ids.armck, (orderOf(T1.id)))
		end)
	end)

	-- order 105 (pandaro): the mobile radar
	describe("the mobile radar", function()
		local LAB ---@type table the LabsB of the advanced lab
		local zeus ---@type integer[]

		local function ordered() -- how many
			local count = 0
			for _, order in ipairs(world.orders) do
				count = count + (order.unit == LAB.id and order.commands[1] == -ids.armmark and #order.commands or 0)
			end
			return count
		end

		local function army(name, builderID, underWay) -- a unit of ours, in the register
			local unitID = make(name, 600, 600, builderID, underWay)
			table.insert(world.ai.alliesam.ALL, world.ai.alliesam:Unit(unitID))
			return unitID
		end

		local function out(count) -- armzeus of ours, 330 of metal each
			for _ = 1, count do
				zeus[#zeus + 1] = army("armzeus")
			end
			labstm:retry()
		end

		before_each(function()
			world.env.DebugGM.BLACKBOX = true
			labstm.Pick = function()
				return nil
			end
			labstm.T2Batch = labstm.Pick
			labstm.EngineerBatch = labstm.Pick
			labstm.BuilderBatch = labstm.Pick
			zeus = {}
			LAB = lab("armalab", cell(3, 2))
			assert.equal(50, world.DEFS[ids.armmark].metalCost)
		end)

		it("is ordered, one, with the army of level 2 alive worth 20 times its cost", function()
			for _ = 1, 40 do
				army("armpw") -- level 1: not of it
			end
			out(3) -- 990
			assert.equal(0, ordered())
			local under = army("armzeus", LAB.id, true) -- in a lab: not alive
			labstm:retry()
			assert.equal(0, ordered())
			SgoTeam.finished(world, under) -- 1,320
			labstm:retry()
			assert.equal(1, ordered())
			assert.equal(1, #lines("mobileradar event=ordered unit=%-1 def=armmark cost=50 army2=1320"))
			labstm:clear(labstm.LABS[LAB.id]) -- the order is lost
			labstm:ask(labstm.LABS[LAB.id])
			assert.equal(2, ordered())
			out(3)
			assert.equal(2, ordered()) -- ordered: no other
		end)

		it("in a lab or alive no other; dead, another only if the army still is", function()
			out(4)
			local radar = make("armmark", 640, 300, LAB.id, true)
			labstm:retry()
			assert.equal(1, ordered()) -- in the lab
			SgoTeam.finished(world, radar)
			labstm:retry()
			assert.equal(1, ordered()) -- alive
			assert.equal(1, #lines("mobileradar event=out unit=" .. radar .. " def=armmark cost=50 army2=1320"))
			SgoTeam.dead(world, zeus[1])
			SgoTeam.dead(world, radar)
			assert.equal(1, #lines("mobileradar event=dead unit=" .. radar .. " def=armmark cost=50 army2=990"))
			labstm:retry()
			assert.equal(1, ordered())
			out(1)
			assert.equal(2, ordered())
		end)

		it("is one, though what the lab makes before it, or itself, dies there and is started again", function()
			local rec = labstm.LABS[LAB.id]
			labstm.nextBatch = function()
				return "builder", 1
			end
			labstm:ask(rec)
			labstm.nextBatch = nil
			out(4)
			for _ = 1, 3 do
				SgoTeam.dead(world, make("armack", 640, 300, LAB.id, true))
				labstm:retry()
				assert.equal(1, ordered())
			end
			SgoTeam.finished(world, make("armack", 640, 300, LAB.id, true))
			SgoTeam.dead(world, make("armmark", 640, 300, LAB.id, true))
			labstm:retry()
			assert.equal(1, ordered())
			local radar = make("armmark", 640, 300, LAB.id, true)
			SgoTeam.finished(world, radar)
			labstm:retry()
			assert.equal(1, ordered())
			assert.equal(1, #lines("mobileradar event=out unit=" .. radar))
		end)
	end)

	-- order 60 (pandaro): the engineers of the advanced lab without a T1 lab
	describe("the engineers", function()
		it("are made without a T1 lab finished, as the rez wanted on their mobility, 3 at most", function()
			world.env.DebugGM.BLACKBOX = true
			labstm.Pick = function()
				return nil
			end
			local Builder = labstm.Builder
			labstm.Builder = function(self, labDefId, purpose)
				if purpose == "engineer" then
					return ids.armfark, 1
				end
				return Builder(self, labDefId, purpose)
			end
			local WANT, HAVE = 5, 0
			world.ai.militarytm.RezWant = function(_, mtype)
				assert.are.equal("bot", mtype)
				return WANT
			end
			world.ai.alliesam.Alive = function(_, _, purpose)
				return purpose == "engineer" and HAVE or 0
			end
			labstm.Queued = function()
				return 0
			end
			local LAB = labstm.LABS[lab("armalab", cell(3, 2)).id]
			local BATCH = labstm:EngineerBatch(LAB, labstm)
			assert.are.same({ "engineer", 1 }, { BATCH.type, BATCH.size })
			assert.are.equal(1, #lines("engineer lab=" .. LAB.id .. " name=armfark have=0 want=3"))
			HAVE = 2
			assert.is_not_nil(labstm:EngineerBatch(LAB, labstm))
			HAVE = 3 -- never more than 3
			assert.is_nil(labstm:EngineerBatch(LAB, labstm))
			WANT, HAVE = 1, 1
			assert.is_nil(labstm:EngineerBatch(LAB, labstm))
			HAVE = 0
			lab("armlab", cell(2, 2)) -- a T1 lab finished: none
			assert.is_nil(labstm:EngineerBatch(LAB, labstm))
		end)
	end)

	describe("the advanced economy", function()
		local con ---@type table an advanced builder of ours

		before_each(function()
			labstm.WEIGHTS["lab:t2"] = 0 -- the advanced lab apart
			economy(0.8, 1.5, 34, 2000) -- the energy full
			economy(0.8, 1.5, 34, 2000)
			con = builder("armack", 300, 100)
			builderstm:T2BuilderOut(con)
			managementtm:refresh(true)
			labstm:refresh(true)
		end)

		local function cellOf(x, z)
			return world.grid:RawPosToIndex(x, z)
		end

		-- order 58 (pandaro): with a fusion of ours finished and alive, only the solar and only under 5% of the storage
		it(
			"with a fusion of ours: the energy of level 1 under 5% of the storage, not over; again by the rule once it dies",
			function()
				world.energy, world.flows.energy.pull = 100, 30
				economy(0.8, 1.5, 34, 20)
				assert.is_true(intent("energy").score > 0)
				assert.is_true(builderstm:tryFusion(con, ONE))
				local _, x, z = orderOf(con.id)
				local fusion = make("armfus", x, z, con.id)
				world.energy = 40 -- 4%
				economy(0.8, 1.5, 34, 20)
				assert.are.equal(1, managementtm.VALUES.fusions)
				assert.is_true(intent("energy").score > 0)
				assert.is_true(managementtm:RoleEnergy("eco"))
				world.energy = 60 -- 6%
				economy(0.8, 1.5, 34, 20)
				assert.are.equal(0, intent("energy").score)
				assert.is_false(managementtm:RoleEnergy("eco"))
				SgoTeam.dead(world, fusion)
				economy(0.8, 1.5, 34, 20)
				assert.are.equal(0, managementtm.VALUES.fusions)
				assert.is_true(intent("energy").score > 0) -- the rule of order 52: asked 1.5 times the income
				assert.is_true(managementtm:RoleEnergy("eco"))
			end
		)

		it("with a fusion of ours the energy is the solar: never the advanced one, the wind or the tides", function()
			managementtm.EnergyKind = function()
				return "wind"
			end
			world.ai.economytm.Tidal = function()
				return true
			end
			builderstm.advancedSolar = function()
				return true
			end
			assert.is_true(builderstm:tryFusion(con, ONE))
			local _, x, z = orderOf(con.id)
			make("armfus", x, z, con.id)
			economy(0.8, 1.5, 34, 20)
			local eco = builder("armck", 400, 400)
			assert.is_true(builderstm:tryEnergy(eco, {}))
			assert.same({ "solar", ids.armsolar }, { eco.job, eco.defID })
		end)

		-- order 58 (pandaro): with an eco builder of level 2 alive, the converters of level 1 only over 95%
		it("the converters of level 1 with an eco builder of level 2: over 95%, not at 94%; else over 75%", function()
			local buildingstm = world.ai.buildingstm
			local countOf = buildingstm.CountOf
			buildingstm.CountOf = function(module, defID, ...) -- the energy storages made (order 83)
				if defID == ids.armestor then
					return 2, 0, 0
				end
				return countOf(module, defID, ...)
			end
			local function over(level)
				world.energy = level * 1000
				economy(0.8, 1.5, 34, 2000)
				return managementtm.VALUES.converterOver == 1 and intent("converter").score > 0
			end
			con.post = "eco"
			assert.is_false(over(0.94))
			assert.is_true(over(0.96))
			con.post = "static" -- of another post: the rule of today
			assert.is_true(over(0.94))
			con.post = "eco"
			SgoTeam.dead(world, con.id) -- dead: the rule of today
			if builderstm.LIST[1] == con or #builderstm.LIST > 0 then
				builderstm:Remove(con)
			end
			assert.is_true(over(0.94))
		end)

		it("makes the advanced converter as the economy wants, and the fusion, in cells of their own", function()
			assert.are.equal(1, managementtm:Input("energyOver")) -- the energy full and over the use: no layout needed
			assert.is_true(builderstm:tryAconverter(con, ONE))
			local command, x, z = orderOf(con.id)
			assert.are.equal(-ids.armmmkr, command)
			assert.are.equal("aconverter", buildingstm.OPEN:Get(cellOf(x, z)).role)
			make("armmmkr", x, z, con.id, true)
			assert.is_false(builderstm:tryAconverter(con, ONE)) -- one under way at a time
			assert.is_true(builderstm:tryFusion(con, ONE))
			command, x, z = orderOf(con.id)
			assert.are.equal(-ids.armfus, command)
			assert.are.equal("fusion", buildingstm.OPEN:Get(cellOf(x, z)).role)
		end)

		it("makes the advanced fusion when the energy is needed, after three fusions finished", function()
			world.energy, world.flows.energy.pull = 100, 2400
			economy(0.8, 1.5, 34, 2000)
			local CountOf, fusions = buildingstm.CountOf, 2 -- the fusions finished elsewhere
			buildingstm.CountOf = function(self, defID)
				if defID == ids.armfus then
					return fusions, 0, 0
				end
				return CountOf(self, defID)
			end
			assert.is_true(builderstm:tryFusion(con, ONE))
			local command = orderOf(con.id)
			assert.are.equal(-ids.armfus, command)
			fusions = 3
			assert.is_true(builderstm:tryFusion(con, ONE))
			local x, z
			command, x, z = orderOf(con.id)
			assert.are.equal(-ids.armafus, command)
			make("armafus", x, z, con.id, true) -- under way: no other one, of any kind (order 89, the big yard)
			assert.is_false(builderstm:tryFusion(con, ONE))
		end)
	end)

	-- order 62 (pandaro): the lab of level 3
	describe("the lab of level 3", function()
		local T3 ---@type integer the def ID of armshltx

		before_each(function()
			local DEFS = world.DEFS
			T3 = #DEFS + 1
			DEFS[T3] = { defId = T3, name = "armshltx", isImmobile = true, isFactory = true, techLevel = 3 }
			DEFS[T3].BUILDS, DEFS[T3].metalCost, DEFS[T3].side = { "armvang", "armraz", "armbanth" }, 3500, "arm"
			DEFS[T3].xsize, DEFS[T3].zsize, DEFS[T3].category = 18, 18, "factory"
			for k, name in ipairs({ "armvang", "armraz", "armbanth" }) do
				DEFS[T3 + k] = { defId = T3 + k, name = name, mtype = "bot", BUILDS = {}, techLevel = 3, side = "arm" }
			end
			for defId = T3, T3 + 3 do
				world.ai.armygm.UNITS[DEFS[defId].name] = DEFS[defId]
				ids[DEFS[defId].name] = defId
			end
			table.insert(DEFS[ids.armack].BUILDS, "armshltx")
			labstm.Pick = function()
				return nil
			end
		end)

		local function economy3(level, metalIncome, energyIncome) -- the metal stored over the storage, the incomes
			world.flows.metal.income, world.flows.energy.income = metalIncome, energyIncome
			world.metal = level * world.metalStorage
			world.frame = world.frame + 16 * SECOND
			world.ai.economytm:Update()
		end

		-- order 64 (pandaro): 80
		it("is due with 3.000 of energy and 80 - 10 x the metal stored, with an advanced lab finished, once", function()
			world.env.DebugGM.BLACKBOX = true
			economy3(0, 80, 3000)
			assert.is_false(labstm:T3Due()) -- no advanced lab finished
			lab("armalab", cell(3, 2))
			economy3(0, 80, 2999)
			assert.is_false(labstm:T3Due())
			economy3(0, 79, 3000) -- the storage empty: 79 no
			assert.is_false(labstm:T3Due())
			economy3(0, 80, 3000) -- 80 yes
			assert.is_true(labstm:T3Due())
			economy3(1, 70, 3000) -- the storage full: 70 yes
			assert.is_true(labstm:T3Due())
			economy3(1, 69, 3000)
			assert.is_false(labstm:T3Due())
			assert.are.equal(1, #lines("t3 event=due energy=3000 metal=80.0 stored=0.00"))
			economy3(0, 80, 3000)
			local con = builder("armack", 400, 300) -- one taken by a builder: not again
			con.job, con.defID = "lab", T3
			assert.is_false(labstm:T3Due())
			assert.equal(1, labstm:T3Labs()) -- taken
			con.job = nil
			assert.is_true(labstm:T3Due())
			lab("armshltx", cell(2, 3)) -- one alive, finished (order 68: LabsB, behaviours.lua)
			assert.equal(1, labstm:T3Labs())
			assert.is_false(labstm:T3Due())
		end)

		-- order 72 (pandaro), and 24 December 2026: only while the metal stored does not finish it (it costs 3500)
		it("the labs of level 2 wait while the metal does not finish it, not the T1 nor the ones of planes", function()
			local DEFS = world.DEFS
			local AIR = #DEFS + 1
			DEFS[AIR] = { defId = AIR, name = "armaap", isImmobile = true, isFactory = true, techLevel = 2 }
			DEFS[AIR].BUILDS, DEFS[AIR].metalCost, DEFS[AIR].side = { "armfig" }, 100, "arm"
			DEFS[AIR].xsize, DEFS[AIR].zsize, DEFS[AIR].category = 8, 8, "factory"
			DEFS[AIR + 1] = { defId = AIR + 1, name = "armfig", mtype = "air", BUILDS = {}, techLevel = 2 }
			for _, UNIT in ipairs({ DEFS[AIR], DEFS[AIR + 1] }) do
				world.ai.armygm.UNITS[UNIT.name] = UNIT
				ids[UNIT.name] = UNIT.defId
			end
			local function waitsTo(unitID) -- the WAIT sent to the unit
				local count = 0
				for _, order in ipairs(world.orders) do
					count = count + ((order.unit == unitID and order.commands[1] == CMD.WAIT) and 1 or 0)
				end
				return count
			end
			local T1, T2, PLANES = lab("armlab", cell(3, 2)), lab("armalab", cell(2, 3)), lab("armaap", cell(3, 3))
			economy3(0, 10, 100)
			labstm:Update()
			assert.same({ 0, 0, 0 }, { waitsTo(T1.id), waitsTo(T2.id), waitsTo(PLANES.id) })
			local con = builder("armack", 400, 300) -- order 95: the lab of level 3 only taken stops nothing
			con.job, con.defID = "lab", T3
			labstm:Update()
			assert.same({ 0, 0, 0 }, { waitsTo(T1.id), waitsTo(T2.id), waitsTo(PLANES.id) })
			con.key = 1
			local yard = make("armshltx", 600, 600, con.id, true)
			local T3Lab = SgoTeam.arrived(world, yard, "LabsB")
			assert.equal(1, labstm:T3Labs())
			labstm:Update()
			assert.same({ 0, 1, 0 }, { waitsTo(T1.id), waitsTo(T2.id), waitsTo(PLANES.id) })
			assert.are.equal(1, #lines("^%[SGO t2%] team=1 frame=%d+ event=hold level=2 labs=1 metal_level=0%.00"))
			world.units[T2.id].queue = { { id = CMD.WAIT } }
			world.units[yard].progress = 0.9 -- 350 to go
			economy3(0.34, 10, 100)
			labstm:Update()
			assert.same({ 0, 1, 0 }, { waitsTo(T1.id), waitsTo(T2.id), waitsTo(PLANES.id) })
			economy3(0.36, 10, 100) -- the metal is there: they work, the lab still under way
			labstm:Update()
			assert.same({ 0, 2, 0 }, { waitsTo(T1.id), waitsTo(T2.id), waitsTo(PLANES.id) })
			assert.are.equal(1, #lines("event=release level=2 labs=1 metal_level=0%.36 seconds=%d+"))
			world.units[T2.id].queue = {}
			economy3(0, 10, 100)
			labstm:Update()
			assert.same({ 0, 3, 0 }, { waitsTo(T1.id), waitsTo(T2.id), waitsTo(PLANES.id) })
			world.units[T2.id].queue = { { id = CMD.WAIT } }
			SgoTeam.finished(world, yard)
			T3Lab:OwnerBuilt()
			labstm:Update()
			assert.same({ 0, 4, 0 }, { waitsTo(T1.id), waitsTo(T2.id), waitsTo(PLANES.id) })
			assert.are.equal(1, #lines("event=release level=2 labs=1 metal_level=0%.00 seconds=%d+"))
		end)

		-- order 68 (pandaro): the labs of level 3 had no behaviour, never made a unit, and one more was made at once
		it("LabsB on a lab of level 3 of the ground that an advanced builder builds; none on one of planes", function()
			local UNITS = {
				armcom = { name = "armcom", BUILDS = { "armlab" } },
				armlab = { defId = 1, name = "armlab", isFactory = true, techLevel = 1, BUILDS = { "armck" } },
				armck = { defId = 2, name = "armck", BUILDS = { "armalab" } },
				armalab = { defId = 3, name = "armalab", isFactory = true, techLevel = 2, BUILDS = { "armack" } },
				armack = { defId = 4, name = "armack", BUILDS = { "armshltx", "armapt3" } },
				armshltx = { defId = 5, name = "armshltx", isFactory = true, techLevel = 3, BUILDS = { "armvang" } },
				armapt3 = { defId = 6, name = "armapt3", isFactory = true, techLevel = 3, BUILDS = { "armthor" } },
				armvang = { defId = 7, name = "armvang", mtype = "bot", BUILDS = {} },
				armthor = { defId = 8, name = "armthor", mtype = "air", BUILDS = {} },
			}
			local DEFS = {}
			for _, UNIT in pairs(UNITS) do
				DEFS[UNIT.defId or 0] = UNIT
			end
			local BUILDERS = { [1] = { 2 }, [3] = { 4 } }
			world.env.ai = {
				armygm = { UNITS = UNITS, DEFS = DEFS },
				lotsgm = {
					PURPOSE_OF = {},
					Candidates = function(_, defId, purpose)
						return purpose == "builder" and BUILDERS[defId] or nil
					end,
				},
			}
			local BEHAVIOURS = world.env.VFS.Include("luarules/gadgets/ai/SGO/behaviours.lua")
			world.env.ai = nil
			local LabsB = world.env.LabsB
			assert.same(
				{ LabsB, LabsB, LabsB },
				{ BEHAVIOURS.armlab[1], BEHAVIOURS.armalab[1], BEHAVIOURS.armshltx[1] }
			)
			assert.is_nil(BEHAVIOURS.armapt3)
			assert.equal(world.env.BuildersB, BEHAVIOURS.armack[1])
		end)

		it("is the lab of level 3 that the builder of level 2 builds; none for a builder of level 1", function()
			assert.are.equal(T3, labstm:T3Lab(builder("armack", 400, 300)))
			assert.is_nil(labstm:T3Lab(builder("armck", 400, 300)))
		end)

		describe("its cell", function()
			local OK, OPENED ---@type table<integer, boolean>, integer?
			local A, B, C ---@type integer, integer, integer

			before_each(function()
				lab("armalab", cell(1, 1)) -- NanoCentre
				A, B, C = cell(2, 1), cell(3, 2), cell(3, 3)
				OK, OPENED = { [A] = true, [B] = true, [C] = true }, nil
				buildingstm.candidates = function(self)
					self.CANDIDATES[1], self.CANDIDATES[2], self.CANDIDATES[3] = A, B, C
					return 3
				end
				buildingstm.canOpen = function(_, i)
					return OK[i] == true
				end
				buildingstm.open = function(_, i)
					OPENED = i
				end
				buildingstm.takePlace = function(_, i)
					return i * 256 + 1, 10, 20
				end
			end)

			it("is taken by the eco of level 2 when due, a line t3 start with the cell", function()
				world.env.DebugGM.BLACKBOX = true
				labstm.T3Due = function()
					return true
				end
				local con = builder("armack", 400, 300)
				builderstm:setPost(con, "eco", "spec")
				local fleesAt, Release, freed = builderstm.fleesAt, buildingstm.Release, nil
				builderstm.fleesAt = function()
					return true
				end
				buildingstm.Release = function(_, key)
					freed = key
				end
				assert.is_false(builderstm:tryT3(con)) -- where it would flee: the place let go (order 95)
				assert.are.equal(A * 256 + 1, freed)
				assert.are_not.equal("lab", con.job)
				builderstm.fleesAt, buildingstm.Release = fleesAt, Release
				assert.is_true(builderstm:tryT3(con))
				assert.are.same({ "lab", T3, "t3lab" }, { con.job, con.defID, con.need })
				assert.equal(1, labstm:T3Labs())
				local other = builder("armack", 500, 300)
				assert.is_false(builderstm:tryT3(other)) -- not the eco, with an eco of level 2
				make("armshltx", 600, 600, con.id, true)
				assert.are.equal(1, #lines("t3 event=start name=armshltx cell=" .. A .. " nanos=no"))
				con:Clear()
				SgoTeam.place(world, 900, "armnanotc", cell(3, 3)) -- S8: where a nano turret reaches it
				SgoTeam.finished(world, 900)
				assert.is_true(builderstm:tryT3(con))
				assert.is_true(labstm.T3.reached)
			end)
		end)

		it("makes the unit of its list the army has the least metal of, no giant", function()
			world.env.DebugGM.BLACKBOX = true
			local METAL = { [T3 + 1] = 0, [T3 + 2] = 0, [T3 + 3] = 0 }
			world.ai.alliesam.ArmyMetal = function(_, _, defId)
				return METAL[defId] or 0, 0
			end
			local REC = { id = 77, UNIT = world.DEFS[T3] }
			assert.are.equal(T3 + 1, labstm:T3Unit(REC, { T3 + 3, T3 + 1, T3 + 2 })) -- armvang, the lower ID
			METAL[T3 + 1] = 2500
			assert.are.equal(T3 + 2, labstm:T3Unit(REC, { T3 + 3, T3 + 1, T3 + 2 })) -- armraz
			METAL[T3 + 2] = 5000
			assert.are.equal(T3 + 1, labstm:T3Unit(REC, { T3 + 3, T3 + 1, T3 + 2 }))
			assert.are.equal(1, #lines("t3 event=unit lab=77 name=armraz held=0"))
		end)
	end)

	-- order 62 (pandaro): the nano turrets reclaim the old economy
	describe("the nano turrets that reclaim", function()
		local VALUES ---@type table<string, number>
		local ORDERS ---@type table<integer, any> nano unit ID -> the building it reclaims, or "back"

		before_each(function()
			world.env.DebugGM.BLACKBOX = true
			VALUES, ORDERS = { fusions = 2, metalLevel = 0.4, energyLevel = 0.77 }, {}
			local input = managementtm.Input
			managementtm.Input = function(self, name)
				return VALUES[name] or input(self, name)
			end
			lab("armalab", cell(1, 1)) -- NanoCentre
		end)

		local function nano(x, z) -- a nano turret of ours finished at x, z: buildpower 10, reach 400
			nextID = nextID + 1
			SgoTeam.place(world, nextID, "armnanotc", 1, x, z)
			local id = nextID
			local NANO = { id = id, UNIT = { buildSpeed = 10, buildDistance = 400 } }
			NANO.Reclaim = function(self, unitID)
				self.reclaimID, ORDERS[id] = unitID, unitID
			end
			NANO.Back = function(self)
				self.reclaimID, ORDERS[id] = nil, "back"
			end
			nanostm:NanoAdd(NANO)
			return NANO
		end

		local function building(name, x, z) -- finished
			return make(name, x, z, 10)
		end

		it("reclaim after the second fusion, with the metal under 50% and the energy over 75%", function()
			local N = nano(300, 300)
			local solar = building("armsolar", 400, 300)
			for _, CHANGE in ipairs({ { "fusions", 1 }, { "metalLevel", 0.6 }, { "energyLevel", 0.7 } }) do
				local before = VALUES[CHANGE[1]]
				VALUES[CHANGE[1]] = CHANGE[2]
				nanostm:Watch()
				assert.is_nil(ORDERS[N.id])
				VALUES[CHANGE[1]] = before
			end
			nanostm:Watch()
			assert.are.equal(solar, ORDERS[N.id])
			assert.are.equal(1, #lines("nanoreclaim event=start nanos=1 bp=10 total=10"))
			assert.are.equal(1, #lines("nanoreclaim event=target unit=" .. N.id .. " building=" .. solar))
			VALUES.metalLevel = 0.6 -- over: back
			nanostm:Watch()
			assert.are.equal("back", ORDERS[N.id])
			assert.are.equal(1, #lines("nanoreclaim event=back unit=" .. N.id))
		end)

		it("are the closest to the lab until a tenth of the buildpower: 1 of 10 equal, 3 of 25", function()
			for k = 1, 10 do
				nano(200 + 40 * k, 200)
			end
			local closest = nextID - 9
			for k = 1, 3 do
				building("armsolar", 300 + 40 * k, 300)
			end
			assert.are.same({ 1, 10, 100 }, { nanostm:chooseNanos() })
			assert.are.equal(closest, nanostm.NANO_LIST[1].id)
			assert.is_truthy(nanostm.NANO_LIST[1].target)
			for k = 1, 15 do
				nano(200 + 40 * k, 400)
			end
			assert.are.same({ 3, 30, 250 }, { nanostm:chooseNanos() })
		end)

		it("are only the ones with a building in their reach, one building each, till the tenth is full", function()
			local idle = nano(300, 300)
			local NANOS = {}
			for k = 1, 19 do
				NANOS[k] = nano(1000 + 10 * k, 300)
			end
			local first, second = building("armsolar", 1200, 300), building("armsolar", 1250, 300)
			building("armsolar", 1300, 300)
			nanostm:Watch()
			assert.is_nil(ORDERS[idle.id])
			assert.are.same({ first, second }, { ORDERS[NANOS[1].id], ORDERS[NANOS[2].id] })
			assert.is_nil(ORDERS[NANOS[3].id])
			assert.are.equal(1, #lines("nanoreclaim event=start nanos=2 bp=20 total=200"))
			ORDERS = {}
			nanostm:Watch() -- they keep their buildings
			assert.are.same({}, ORDERS)
		end)

		it("reclaim only the energy of level 1 in their reach, the closest first", function()
			local N = nano(300, 300)
			building("armmex", 320, 300)
			building("armmakr", 330, 300)
			building("armestor", 340, 300)
			building("armllt", 300, 320)
			building("armwin", 800, 300) -- out of reach
			local far = building("armsolar", 600, 300)
			local near = building("armsolar", 450, 300)
			nanostm:Watch()
			assert.are.equal(near, ORDERS[N.id])
			SgoTeam.dead(world, near)
			N.reclaimID = nil -- idle: back to its patrol
			nanostm:Watch()
			assert.are.equal(far, ORDERS[N.id])
		end)

		it("leave their building to the others when they die", function()
			local first, second = nano(300, 300), nano(600, 300)
			local solar = building("armsolar", 450, 300)
			nanostm:Watch()
			assert.are.equal(solar, ORDERS[first.id]) -- the closest to the lab, the only one chosen
			nanostm:NanoRemove(first)
			assert.is_nil(first.reclaimID)
			nanostm:Watch()
			assert.are.equal(solar, ORDERS[second.id])
		end)

		it("leave their building to the others when they are idle, not the one of another", function()
			local other = nano(600, 300)
			local solar = building("armsolar", 450, 300)
			SgoTeam.place(world, 950, "armnanotc", 1, 300, 300)
			local first = SgoTeam.behaviour(world, 950, "NanosB")
			first.UNIT = other.UNIT
			first:OwnerBuilt()
			nanostm:Watch()
			assert.are.equal(solar, first.reclaimID)
			first:OwnerIdle()
			assert.is_nil(first.reclaimID)
			nanostm.chooseNanos = function() -- the other one is chosen now
				first.target, other.target = nil, world.ai.alliesam:List(nanostm.teamId, "solar")[1]
				nanostm.NANO_TAKEN[solar] = other.id
				return 1, 10, 20
			end
			nanostm:Watch()
			assert.are.equal(solar, ORDERS[other.id])
			first.reclaimID = solar
			nanostm:NanoFree(first)
			assert.are.equal(other.id, nanostm.NANO_TAKEN[solar])
		end)
	end)
end)
