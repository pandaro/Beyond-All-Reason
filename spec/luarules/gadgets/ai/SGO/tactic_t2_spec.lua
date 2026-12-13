---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local SECOND = 30

describe("SGO the level 2", function()
	local world ---@type table
	local ids ---@type table<string, integer>
	local tactictm ---@type table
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
		world.env.math.random = function() -- CompositionTM draws the best
			return 0
		end
		SgoTeam.load(world)
		labstm = SgoTeam.loadLabs(world)
		tactictm, builderstm, buildingstm = world.ai.tactictm, world.ai.builderstm, world.ai.buildingstm
		SgoTeam.place(world, 10, "armcom", cell(2, 2))
		SgoTeam.behaviour(world, 10)
	end)

	-- the economy after the short average of EconomyTM: the metal level over the last minutes (held), made over spent
	-- (surplus), the incomes, and the levels now
	local function economy(held, surplus, metalIncome, energyIncome)
		local economytm = world.ai.economytm
		economytm.LevelPart = function()
			return held
		end
		economytm.MetalRatio = function()
			return surplus
		end
		world.flows.metal.income, world.flows.energy.income = metalIncome, energyIncome
		world.metal = held * world.metalStorage
		world.frame = world.frame + 16 * SECOND
		economytm:Update()
		tactictm:refresh(true)
	end

	local function intent(name) -- the record of the option for the team
		for _, RECORD in ipairs(tactictm.INTENTS) do
			if RECORD.name == name then
				return RECORD
			end
		end
	end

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
			assert.are.equal(ids.armalab, tactictm:T2Lab())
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
		tactictm.T2_LABS = {}
		assert.are.equal(ids.armalab, tactictm:T2Lab())
	end)

	describe("the option lab:t2", function()
		it("is wanted with the metal in excess that lasts, the incomes only lowering it", function()
			local weight = tactictm.WEIGHTS["lab:t2"]
			economy(0.8, 1.5, 30, 800)
			assert.are.equal(weight, intent("lab:t2").score)
			economy(0.2, 1, 30, 800) -- the metal does not stay
			assert.are.equal(0, intent("lab:t2").score)
			economy(0.2, 1.5, 30, 800) -- more is made than spent, but the storage is empty
			assert.are.equal(0, intent("lab:t2").score)
			economy(0.8, 1, 30, 800) -- the storage full, but as much is spent as made: the metal of the start
			assert.are.equal(0, intent("lab:t2").score)
			economy(0.8, 1.5, 25, 100) -- the energy income low: no veto
			assert.is_true(math.abs(weight * 0.7 - intent("lab:t2").score) < 1e-9)
		end)

		it("is not wanted with the metal income under 25, nor with our army under half the enemy one", function()
			local weight = tactictm.WEIGHTS["lab:t2"]
			economy(0.8, 1.5, 24, 800)
			assert.are.same({ 0, 0 }, { tactictm.VALUES.t2Due, intent("lab:t2").score })
			world.ai.labstm.armyMetal, world.enemyArmy = 1000, 2001
			economy(0.8, 1.5, 25, 800)
			assert.are.same({ 0, 0 }, { tactictm.VALUES.t2Due, intent("lab:t2").score })
			world.enemyArmy = 2000
			economy(0.8, 1.5, 25, 800)
			assert.are.same({ 1, weight }, { tactictm.VALUES.t2Due, intent("lab:t2").score })
		end)

		it("is the first intent to build with the metal in excess and a low energy income", function()
			world.energy = 100 -- the energy short: the energy is an intent too
			economy(0.8, 1.5, 25, 100)
			assert.are.equal("lab:t2", tactictm:firstBuild().name)
			local energy = intent("energy").score
			assert.is_true(energy > 0 and energy < intent("lab:t2").score)
		end)

		it(
			"is vetoed when the base is about to fall, and wanted when we are a bit behind with the base safe",
			function()
				world.ai.labstm.armyMetal, world.enemyArmy = 1600, 3000 -- behind, not under half
				local weight = tactictm.WEIGHTS["lab:t2"]
				economy(0.8, 1.5, 30, 800)
				assert.is_true(tactictm.VALUES.advantage < 1)
				assert.are.equal(weight, intent("lab:t2").score)
				world.threat[cell(2, 2)] = 600 -- on the base, for our builder
				world.ai.militarytm.Force = function()
					return 300
				end
				economy(0.8, 1.5, 30, 800)
				assert.are.equal(2, tactictm.VALUES.baseDanger)
				assert.are.equal(0, intent("lab:t2").score)
				world.ai.militarytm.Force = function()
					return 1200
				end
				economy(0.8, 1.5, 30, 800)
				assert.are.equal(weight, intent("lab:t2").score)
				world.ai.militarytm.Force = function()
					return 0
				end
				economy(0.8, 1.5, 30, 800) -- no force: the most, a veto too
				assert.are.equal(10, tactictm.VALUES.baseDanger)
				assert.are.equal(0, intent("lab:t2").score)
			end
		)

		it("is wanted twice: not while two advanced labs of ours are there or under way (order 16)", function()
			world.ai.placementtm:Place("lab", ids.armalab, 99, world.ai.armygm.UNITS.armck)
			economy(0.8, 1.5, 30, 800)
			assert.are.equal(1, tactictm.VALUES.t2Labs)
			assert.is_true(intent("lab:t2").score > 0)
			world.ai.placementtm:Place("lab", ids.armalab, 98, world.ai.armygm.UNITS.armck)
			economy(0.8, 1.5, 30, 800)
			assert.are.equal(2, tactictm.VALUES.t2Labs)
			assert.are.equal(0, intent("lab:t2").score)
		end)

		it("is built by a builder of level 1 out of the cells of our nuclei, and written with why", function()
			for i = 1, world.grid.gridArea do
				world.owners[i] = i ~= cell(1, 2) and SgoTeam.TEAM or nil
			end
			economy(0.8, 1.5, 30, 800)
			nextID = nextID + 1 -- the eco (decision 68), first in the row, never ready: the next one is of the expansion
			SgoTeam.place(world, nextID, "armck", 1, 384, 384)
			SgoTeam.behaviour(world, nextID).exit, builderstm.exits = 1, 1
			tactictm.ECO[nextID] = true
			local con = builder("armck", 400, 400)
			assert.is_true(builderstm:tryIntent(con, intent("lab:t2")))
			assert.are.equal(-ids.armalab, (orderOf(con.id)))
			assert.are.equal(cell(1, 2), world.grid:RawPosToIndex(con.x, con.z))
			local LINES = lines("^%[SGO t2%] team=1 frame=%d+ who=" .. con.id .. ":armck chose=armalab ")
			assert.are.equal(1, #LINES)
			assert.matches(
				"why=t2Labs:0%.00>1%.00,t2Due:1%.00>1%.00,metalHeld:0%.80>1%.00,metalIncome:30%.00>1%.00",
				LINES[1]
			)
			assert.matches(" event=chose advantage=", LINES[1])
		end)
	end)

	describe("the advanced lab", function()
		local LAB ---@type table its LabsB

		before_each(function()
			world.ai.tactictm.Pick = function() -- no intent for the lab: only its queue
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

		it("makes one builder, that puts advanced extractors on the closest of ours, then another builder", function()
			assert.are.same({ -ids.armack }, batches())
			for k = 1, 4 do
				make("armmex", SPOTS[k].x, SPOTS[k].z)
			end
			nextID = nextID + 1
			local first = SgoTeam.place(world, nextID, "armack", cell(3, 2), 640, 300)
			first.beingBuilt = true
			SgoTeam.created(world, nextID, LAB.id)
			assert.are.same({ -ids.armack }, batches()) -- the second waits
			local con = SgoTeam.behaviour(world, nextID)
			SgoTeam.finished(world, nextID)
			con:OwnerBuilt()
			assert.are.equal("t2first", con.need)
			assert.are.same({ -ids.armmoho, 520, 300 }, { orderOf(con.id) })
			for k, spot in ipairs({ 2, 1 }) do
				make("armmoho", SPOTS[spot].x, SPOTS[spot].z, con.id)
				assert.are.equal(k, tactictm.T2.firstMex)
			end
			assert.are.same({ -ids.armmoho, 300, 600 }, { orderOf(con.id) }) -- the third, closer than the far one
			labstm:retry()
			assert.are.same({ -ids.armack }, batches())
			make("armmoho", 300, 600, con.id)
			labstm:retry()
			assert.are.same({ -ids.armack, -ids.armack }, batches())
			assert.are.equal(1, #lines("event=builder unit=" .. con.id .. " name=armack builders=1"))
			assert.are.equal(3, #lines("event=started kind=mex2"))
		end)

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

		it("makes the army of its own level: CompositionTM takes the advanced units", function()
			local defId = world.ai.compositiontm:Choose(labstm.LABS[LAB.id], "army")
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
			world.ai.tactictm.Pick = function()
				return nil
			end
			T1 = lab("armlab", cell(2, 2))
			T2 = lab("armalab", cell(3, 2))
			world.units[T2.id].building = 5000
		end)

		it("is reclaimed by a builder when the metal is short while the advanced lab makes something", function()
			economy(0.01, 1, 30, 800)
			assert.are.equal(T1.id, tactictm:LabToReclaim())
			local con = builder("armck", 400, 400)
			assert.are.equal("reclaimLab", con.need)
			assert.are.same({ CMD.RECLAIM, T1.id }, { orderOf(con.id) })
			local other = builder("armck", 420, 400)
			assert.are_not.equal("reclaimLab", other.need)
			assert.are.equal(1, #lines("event=reclaim lab=" .. T1.id .. " builder=" .. con.id))
			SgoTeam.dead(world, T1.id)
			assert.are_not.equal("reclaimLab", con.need)
			assert.are.equal(1, #lines("event=reclaimed lab=" .. T1.id))
		end)

		it("is kept while the metal is not short, or the advanced lab makes nothing", function()
			economy(0.3, 1, 30, 800)
			assert.is_nil(tactictm:LabToReclaim())
			economy(0.01, 1, 30, 800)
			world.units[T2.id].building = nil
			assert.is_nil(tactictm:LabToReclaim())
		end)
	end)

	describe("the advanced nuclei", function()
		local ADVANCED ---@type table "CCC / ANA / CCC" on the cells 2 to 4, 1 to 3: its N in 3, 2
		local SECOND ---@type table "A / N / C" on the cells 1, 1 to 3

		local function nucleus(kind, X, Z, ROWS)
			local NUCLEUS = { kind = kind, INDEX = 0, CELLS = {}, LETTERS = {} }
			for dz, row in ipairs(ROWS) do
				for dx = 1, #row do
					local i = cell(X + dx - 1, Z + dz - 1)
					NUCLEUS.CELLS[#NUCLEUS.CELLS + 1] = i
					NUCLEUS.LETTERS[#NUCLEUS.LETTERS + 1] = row:sub(dx, dx)
					NUCLEUS.INDEX = row:sub(dx, dx) == "N" and i or NUCLEUS.INDEX
				end
			end
			return NUCLEUS
		end

		local con ---@type table an advanced builder of ours

		before_each(function()
			ADVANCED = nucleus("ADVANCED", 2, 1, { "CCC", "ANA", "CCC" })
			SECOND = nucleus("ADVANCED", 1, 1, { "A", "N", "C" })
			world.nuclei = { ADVANCED, SECOND }
			tactictm.WEIGHTS["lab:t2"] = 0 -- the advanced lab apart
			economy(0.1, 1, 30, 2000) -- the energy full, and the metal not in excess
			economy(0.1, 1, 30, 2000)
		end)

		local function advancedBuilder()
			con = builder("armack", 300, 100)
			tactictm:T2BuilderOut(con)
		end

		local function turn(held, surplus) -- the economy, then the turn of TacticTM
			economy(held, surplus, 30, 2000)
			tactictm:watchNuclei()
			tactictm:refresh(true)
		end

		local function letterOf(x, z) -- of the cell at x, z in ADVANCED
			local i = world.grid:RawPosToIndex(x, z)
			for n, j in ipairs(ADVANCED.CELLS) do
				if j == i then
					return ADVANCED.LETTERS[n]
				end
			end
		end

		it("opens with an advanced builder and the metal in excess that lasts", function()
			turn(0.8, 1.5) -- no advanced builder
			assert.are.equal(0, #tactictm:OpenNuclei())
			advancedBuilder()
			turn(0.1, 1) -- the metal does not stay
			assert.are.equal(0, #tactictm:OpenNuclei())
			turn(0.8, 1.5)
			assert.are.same({ ADVANCED }, tactictm:OpenNuclei())
			assert.are.equal(1, tactictm.VALUES.nucleusStep)
			assert.are.equal(1, #lines("event=nucleus state=open index=" .. cell(3, 2) .. " open=1 fusions=0 nanos=0"))
		end)

		it("is filled in order: its fusion, its cell of nano turrets full, then its advanced converters", function()
			advancedBuilder()
			turn(0.8, 1.5)
			assert.are.equal(0, intent("nucleus:nano").score)
			assert.are.equal(0, intent("aconverter").score)
			assert.is_true(intent("fusion").score > 0) -- with the energy not needed
			assert.is_true(builderstm:tryIntent(con, intent("fusion")))
			local command, x, z = orderOf(con.id)
			assert.are.same({ -ids.armfus, "A" }, { command, letterOf(x, z) })
			make("armfus", x, z, con.id)
			assert.are.equal(1, #lines("event=fusion unit=%d+ name=armfus state=filling"))
			turn(0.8, 1.5)
			assert.are.equal(2, tactictm.VALUES.nucleusStep)
			assert.are.equal(0, intent("aconverter").score)
			assert.is_false(builderstm:tryIntent(con, intent("nucleus:nano"))) -- it builds no nano turret
			local NANO = intent("nucleus:nano") ---@type table
			NANO.OPTION.pending = 16 -- the builders here take the next ones on their own too
			local nanos = 0
			while tactictm.VALUES.nucleusStep == 2 do
				nextID = nextID + 1 -- a builder that takes no job of its own: only this one
				SgoTeam.place(world, nextID, "armck", 1, 900, 100) -- in a C cell, not opened yet
				local worker = SgoTeam.behaviour(world, nextID)
				assert.is_true(builderstm:tryIntent(worker, intent("nucleus:nano")))
				command, x, z = orderOf(worker.id)
				assert.are.same({ -ids.armnanotc, "N" }, { command, letterOf(x, z) })
				make("armnanotc", x, z, worker.id)
				nanos = nanos + 1
				turn(0.8, 1.5)
			end
			assert.are.equal(nanos, #lines("event=nano unit=%d+ name=armnanotc"))
			assert.matches("nanos=16 ", lines("event=nano")[nanos]) -- the cell full, with the ones promised
			assert.are.equal(3, tactictm.VALUES.nucleusStep)
			assert.is_true(intent("aconverter").score > 0)
			assert.is_true(builderstm:tryIntent(con, intent("aconverter")))
			command, x, z = orderOf(con.id)
			assert.are.same({ -ids.armmmkr, "C" }, { command, letterOf(x, z) })
			make("armmmkr", x, z, con.id)
			assert.are.equal(1, #lines("event=aconverter unit=%d+ name=armmmkr"))
		end)

		it("makes the advanced fusion when the energy is needed, after three fusions finished", function()
			advancedBuilder()
			turn(0.8, 1.5)
			world.energy = 100
			economy(0.8, 1.5, 30, 2000)
			local CountOf, fusions = buildingstm.CountOf, 2 -- the fusions finished elsewhere
			buildingstm.CountOf = function(self, defID)
				if defID == ids.armfus then
					return fusions, 0
				end
				return CountOf(self, defID)
			end
			assert.is_true(builderstm:tryIntent(con, intent("fusion")))
			local command = orderOf(con.id)
			assert.are.equal(-ids.armfus, command)
			fusions = 3
			assert.is_true(builderstm:tryIntent(con, intent("fusion")))
			local x, z
			command, x, z = orderOf(con.id)
			assert.are.same({ -ids.armafus, "A" }, { command, letterOf(x, z) })
			make("armafus", x, z, con.id, true) -- under way: the next is the fusion
			assert.is_true(builderstm:tryIntent(con, intent("fusion")))
			command, x, z = orderOf(con.id)
			assert.are.same({ -ids.armfus, "A" }, { command, letterOf(x, z) })
		end)

		it("opens another one only with the first full and the metal still in excess", function()
			world.siteless[ids.armnanotc], world.siteless[ids.armmmkr] = true, true -- no room but for the fusions
			world.ai.placesgm.PLACES, world.ai.placesgm.NANOS = {}, {} -- made at its load
			advancedBuilder()
			turn(0.8, 1.5)
			assert.are.equal(1, tactictm.VALUES.nucleusStep)
			turn(0.8, 1.5)
			assert.are.equal(1, #tactictm:OpenNuclei()) -- the first is not full
			assert.is_true(builderstm:tryIntent(con, intent("fusion")))
			local _, x, z = orderOf(con.id)
			make("armfus", x, z, con.id)
			turn(0.1, 1)
			assert.are.equal(0, tactictm.VALUES.nucleusStep)
			assert.are.equal(1, #lines("event=nucleus state=full index=" .. cell(3, 2)))
			assert.are.equal(1, #tactictm:OpenNuclei()) -- the metal does not stay
			turn(0.8, 1.5)
			assert.are.same({ ADVANCED, SECOND }, tactictm:OpenNuclei())
			assert.are.equal(1, #lines("event=nucleus state=open index=" .. cell(1, 2) .. " open=2"))
			assert.are.equal(1, tactictm.VALUES.nucleusStep)
		end)
	end)
end)
