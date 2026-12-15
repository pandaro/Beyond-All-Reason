---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local SHARE_UNIT = 30102

describe("SGO the roles and the orders of the team", function()
	local world ---@type table
	local ids ---@type table<string, integer>
	local tactictm ---@type table
	local labstm ---@type table
	local nextID ---@type integer
	local strategy ---@type table what the fake StrategyAM gives: version, FLAGS, ORDERS; and CLOSED, the keys closed
	local CARDS ---@type table<integer, table> the cards of the allies (AlliesAM:Player)

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	before_each(function()
		world = SgoTeam.new({ { x = 300, y = 10, z = 300 }, { x = 520, y = 10, z = 300 } })
		ids = world.ids
		nextID = 1000
		world.env.GameCMD = { SHARE_UNIT = SHARE_UNIT }
		world.env.math.random = function()
			return 0
		end
		strategy = { version = 0, FLAGS = { generalist = 100 }, ORDERS = {}, CLOSED = {} }
		world.ai.strategyam = {
			FlagsVersion = function()
				return strategy.version
			end,
			Flags = function()
				strategy.reads = (strategy.reads or 0) + 1
				return strategy.FLAGS
			end,
			Orders = function()
				return strategy.ORDERS
			end,
			Close = function(_, team, key)
				strategy.CLOSED[#strategy.CLOSED + 1] = team .. " " .. key
				for n = #strategy.ORDERS, 1, -1 do
					if strategy.ORDERS[n].key == key then
						table.remove(strategy.ORDERS, n)
					end
				end
			end,
		}
		CARDS = {}
		world.ai.alliesam.TEAMS = { 1, 4, 5, 6 }
		world.ai.alliesam.Player = function(_, team)
			return CARDS[team]
		end
		SgoTeam.load(world)
		labstm = SgoTeam.loadLabs(world)
		tactictm = world.ai.tactictm
		SgoTeam.place(world, 10, "armcom", cell(2, 2))
		SgoTeam.behaviour(world, 10)
	end)

	local function flags(FLAGS) -- StrategyAM changes the flags of the team; TacticTM reads them in its turn
		strategy.version, strategy.FLAGS = strategy.version + 1, FLAGS
		tactictm:watchRoles()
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

	-- a unit of the team made by builderID at x, z, finished unless underWay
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

	local function builder(name, x, z) -- a builder of the team at x, z, out of its lab
		nextID = nextID + 1
		SgoTeam.place(world, nextID, name, 1, x, z)
		local behaviour = SgoTeam.behaviour(world, nextID)
		behaviour:OwnerBuilt()
		return behaviour
	end

	local function lab(name, i) -- a lab of the team in the middle of the cell i, made by the commander and finished
		nextID = nextID + 1
		local unit = SgoTeam.place(world, nextID, name, i)
		unit.beingBuilt = true
		SgoTeam.created(world, nextID, 10)
		local behaviour = SgoTeam.arrived(world, nextID, "LabsB")
		SgoTeam.finished(world, nextID)
		behaviour:OwnerBuilt()
		return labstm:Labs()[nextID]
	end

	local function orderOf(unitID) -- the first command of its last order, and its first params
		for n = #world.orders, 1, -1 do
			local order = world.orders[n]
			if order.unit == unitID then
				return order.commands[1], order.params[1] or {}
			end
		end
	end

	local function addPlanes() -- a lab of planes of level 1 that the commander builds, and its fighter
		local DEFS = world.DEFS
		local labId, fighterId = #DEFS + 1, #DEFS + 2
		DEFS[labId] = { defId = labId, name = "armap", isImmobile = true, isFactory = true, techLevel = 1 }
		DEFS[labId].BUILDS, DEFS[labId].metalCost, DEFS[labId].side = { "armfig" }, 600, "arm"
		DEFS[labId].xsize, DEFS[labId].zsize, DEFS[labId].buildSpeed = 12, 12, 100
		DEFS[fighterId] = { defId = fighterId, name = "armfig", mtype = "air", category = "fighter", techLevel = 1 }
		DEFS[fighterId].BUILDS, DEFS[fighterId].metalCost, DEFS[fighterId].side = {}, 80, "arm"
		DEFS[fighterId].DPS, DEFS[fighterId].RANGE = { G = 0, A = 100, S = 0, W = 0 }, { G = 0, A = 500, S = 0, W = 0 }
		for _, UNIT in ipairs({ DEFS[labId], DEFS[fighterId] }) do
			world.ai.armygm.UNITS[UNIT.name] = UNIT
			ids[UNIT.name] = UNIT.defId
		end
		table.insert(DEFS[ids.armcom].BUILDS, "armap")
	end

	describe("the flags", function()
		it("mix the profiles of the roles, each by its flag", function()
			local PROFILE = world.env.TacticTM.Mix({ front = 50, eco = 50 }, { SHARES = { after = {} }, WEIGHTS = {} })
			local AFTER = PROFILE.SHARES.after
			assert.are.near(0.55, AFTER.eco, 1e-9)
			assert.are.near(0.15, AFTER.defence, 1e-9)
			assert.are.near(0.3, AFTER.army, 1e-9)
			assert.are.near(2.5, PROFILE.WEIGHTS["lab:t2"], 1e-9) -- front 2, eco 3
			assert.are.near(1, PROFILE.WEIGHTS.mex, 1e-9) -- front 0.8, eco 1.2
		end)

		it("are read only when StrategyAM changed them, and give the team its weights and shares", function()
			flags({ air = 100 })
			tactictm:watchRoles()
			tactictm:watchRoles()
			assert.are.equal(1, strategy.reads)
			assert.are.near(0.3, tactictm.PROFILE.SHARES.after.eco, 1e-9)
			assert.are.near(0.55, tactictm.PROFILE.SHARES.after.army, 1e-9)
			assert.are.equal(2, tactictm.WEIGHTS["lab:role"])
			assert.are.equal(1, #lines("flags front=0 air=100 eco=0 water=0 generalist=0 shares=0.30/0.15/0.55"))
		end)
	end)

	describe("the lab of a role", function()
		it("is a lab of planes at LAB_MIN of the air; under it, towers against the air", function()
			addPlanes()
			flags({ air = 20, generalist = 80 })
			assert.is_nil(tactictm:RoleLab())
			assert.is_true(tactictm:roleTowers("air"))
			flags({ air = 30, generalist = 70 })
			assert.are.same({ ids.armap, "air" }, { tactictm:RoleLab() })
			assert.is_false(tactictm:roleTowers("air"))
			assert.are.equal(1, #lines("lab role=air lab=armap"))
		end)

		it("splits the army of the labs by the flags of their kinds", function()
			addPlanes()
			flags({ front = 50, air = 50 })
			local LAND, AIR = lab("armlab", cell(2, 1)), lab("armap", cell(3, 2))
			LAND.ready, AIR.ready = true, true
			make("armpw", 384, 200, LAND.id)
			local INPUTS = world.env.TacticTM.INPUTS ---@type table
			assert.are.near(2, INPUTS.labRoleQuota(tactictm, LAND), 1e-9) -- all of it over half of it
			assert.are.equal(0, INPUTS.labRoleQuota(tactictm, AIR))
			flags({ front = 100 })
			assert.are.equal(math.huge, INPUTS.labRoleQuota(tactictm, AIR)) -- no flag of its kind
		end)

		it("weighs the flag of the air by the stop of the air (MilitaryTM:AirGo)", function()
			addPlanes()
			local go = 0.5
			world.ai.militarytm.AirGo = function()
				return go
			end
			flags({ front = 50, air = 50 })
			local LAND, AIR = lab("armlab", cell(2, 1)), lab("armap", cell(3, 2))
			LAND.ready, AIR.ready = true, true
			make("armpw", 384, 200, LAND.id)
			local INPUTS = world.env.TacticTM.INPUTS ---@type table
			assert.are.near(1.5, INPUTS.labRoleQuota(tactictm, LAND), 1e-9) -- all of it over 50 of 75
			go = 0
			assert.are.equal(math.huge, INPUTS.labRoleQuota(tactictm, AIR))
			flags({ air = 100 })
			assert.is_nil(tactictm:RoleLab()) -- no lab of planes while the air is stopped
		end)
	end)

	describe("the drastic action", function()
		it("reclaims once the labs that do not serve the role, but the last that makes builders", function()
			flags({ generalist = 100 })
			local FIRST, SECOND = lab("armlab", cell(2, 1)), lab("armlab", cell(3, 2))
			FIRST.ready, SECOND.ready = true, true
			flags({ air = 100 })
			assert.are.equal(1, #lines("drastic air reclaim=" .. SECOND.id .. "$"))
			assert.are.equal(SECOND.id, tactictm:DrasticLab())
			assert.is_true(tactictm:Stopped({ name = "lab", family = "build" }))
			assert.is_true(tactictm:Stopped({ name = "lab:t2", family = "build" }))
			flags({ air = 50, generalist = 50 })
			flags({ air = 100 })
			assert.are.equal(1, #lines("drastic"))
		end)

		it("is not done on the first flags read", function()
			lab("armlab", cell(2, 1)).ready = true
			flags({ air = 100 })
			assert.are.equal(0, #lines("drastic"))
			assert.is_nil(tactictm:DrasticLab())
		end)
	end)

	describe("an order of StrategyAM", function()
		local function urgentAntiair()
			strategy.ORDERS[1] =
				{ key = "antiair:light", kind = "antiair", size = "light", level = "urgent", since = 0 }
			tactictm:watchOrders()
			return strategy.ORDERS[1]
		end

		-- the urgent order started and not funded (EconomyTM:Blocked), with metal and energy in storage over LAB_STOCK:
		-- the metal stored, 50 of 100, does not pay the 72 left of the tower
		local function startedUrgent()
			local con = builder("armck", 384, 384)
			tactictm:OrderTaken(urgentAntiair(), con, ids.armrl)
			world.units[make("armrl", 400, 400, con.id, true)].progress = 0.1
			local NOW = world.ai.economytm.NOW
			NOW.metal.level, NOW.metal.storage, NOW.metal.income = 50, 100, 0
			NOW.energy.level, NOW.energy.storage = 1000, 1000
			world.frame = world.frame + 1
			tactictm:watchOrders()
			assert.is_true(world.ai.economytm:Blocked())
			return NOW
		end

		it("is closed when its building is finished; a tower of a role is not", function()
			local con = builder("armck", 384, 384)
			local ORDER = urgentAntiair()
			tactictm:OrderTaken(ORDER, con, ids.armrl)
			make("armrl", 400, 400, con.id)
			assert.are.same({ "1 antiair:light" }, strategy.CLOSED)
			assert.are.equal(0, tactictm.jobCount) -- a builder free in this frame does not take it again
			tactictm:OrderTaken(tactictm.ROLE_JOBS.air, con, ids.armrl)
			make("armrl", 420, 400, con.id)
			assert.are.equal(1, #strategy.CLOSED)
			assert.are.equal(2, #lines("order done key="))
		end)

		it("urgent, stops nothing while not started; started, every other spending until it is funded", function()
			local con = builder("armck", 384, 384)
			local economytm = world.ai.economytm
			local ORDER = urgentAntiair()
			local function blocked()
				world.frame = world.frame + 1
				tactictm:watchOrders()
				return economytm:Blocked()
			end
			assert.is_false(blocked()) -- not started (order 13)
			assert.is_false(tactictm:Stopped({ name = "mex", family = "build" }))
			assert.is_false(tactictm:Stopped({ name = "order", family = "build" }))
			tactictm:refresh(true)
			assert.are.equal(6, tactictm.WEIGHTS.order) -- ORDER_WEIGHTS.urgent
			tactictm:OrderTaken(ORDER, con, ids.armrl)
			local towerID = make("armrl", 400, 400, con.id, true)
			world.units[towerID].progress = 0.1
			economytm.NOW.metal.level, economytm.NOW.metal.income = 0, 0
			assert.is_true(blocked()) -- started, not funded
			economytm.NOW.metal.level = 100
			assert.is_false(blocked()) -- funded
			economytm.NOW.metal.level = 0
			assert.is_true(blocked())
			SgoTeam.finished(world, towerID)
			assert.is_false(blocked()) -- closed
			assert.is_false(tactictm:Stopped({ name = "mex", family = "build" }))
		end)

		it("urgent and not started, is the first job of a builder that may do it (order 13)", function()
			builder("armck", 384, 384) -- the eco: never a tower
			local ORDER = urgentAntiair()
			local con = builder("armck", 400, 400)
			assert.are.equal("urgent", con.need)
			assert.are.equal("order", con.job)
			assert.is_true(tactictm:busy(ORDER))
		end)

		it("urgent, does not stop the batches of the labs with metal and energy in storage", function()
			local NOW = startedUrgent()
			assert.is_false(tactictm:Stopped({ name = "army", family = "batch" }))
			assert.is_true(tactictm:Stopped({ name = "mex", family = "build" }))
			NOW.energy.level = 50 -- under LAB_STOCK
			assert.is_true(tactictm:Stopped({ name = "army", family = "batch" }))
			NOW.energy.level, NOW.metal.level = 1000, 5
			assert.is_true(tactictm:Stopped({ name = "army", family = "batch" }))
		end)

		it("urgent, does not stop the nano turrets with metal and energy in storage (order 13)", function()
			local NOW = startedUrgent()
			assert.is_false(tactictm:Stopped({ name = "buildpower", family = "build" }))
			NOW.metal.level = 5 -- under LAB_STOCK
			assert.is_true(tactictm:Stopped({ name = "buildpower", family = "build" }))
		end)

		it("that found no place is not given for a while, then is given again", function()
			local con = builder("armck", 384, 384)
			local ORDER = urgentAntiair()
			tactictm:OrderTaken(ORDER, con, ids.armrl)
			assert.is_true(tactictm:busy(ORDER))
			tactictm:OrderFailed(ORDER)
			local failed = world.frame
			assert.are.same({ true }, { tactictm:busy(ORDER), tactictm:Urgent() })
			world.frame = failed + 899
			assert.are.same({ true }, { tactictm:busy(ORDER), tactictm:Urgent() })
			world.frame = failed + 900
			assert.are.same({ false, "antiair:light" }, { tactictm:busy(ORDER), tactictm:Urgent() })
			tactictm:OrderTaken(ORDER, con, ids.armrl) -- taken again: busy while the builder goes there
			assert.is_true(tactictm:busy(ORDER))
			con.orderKey = nil
			assert.is_false(tactictm:busy(ORDER))
			tactictm:OrderFailed(ORDER)
			world.frame = world.frame + 1
			make("armrl", 400, 400, con.id)
			assert.are.same({}, strategy.CLOSED) -- a failed order has no building
			assert.is_true(tactictm:busy(ORDER))
		end)

		it("that no builder of ours may do stops nothing", function()
			urgentAntiair()
			world.frame = world.frame + 1
			assert.is_false(world.ai.economytm:Blocked()) -- the commander builds no antiair
		end)
	end)

	-- order 35: the reaction to the air of StrategyAM, back in TacticTM for the team
	describe("the reaction to the air", function()
		local function keys()
			local KEYS = {}
			for n = 1, tactictm.jobCount do
				KEYS[n] = tactictm.ORDER_JOBS[n].key
			end
			return KEYS
		end

		it(
			"gives a light antiair, urgent, and a heavy one once armed planes of the enemy are seen; each once",
			function()
				tactictm:watchOrders()
				assert.are.same({}, keys())
				world.enemyAir = 100
				tactictm:watchOrders()
				assert.are.same({ "air:light", "air:heavy" }, keys())
				assert.are.equal("more", tactictm.airState)
				world.enemyAir = 0 -- gone: the reaction stays
				local con = builder("armck", 384, 384)
				tactictm:watchOrders()
				assert.are.equal("air:light", (tactictm:Urgent()))
				local JOB, _, x, z, role = tactictm:OrderJob(con) -- in the base (order 36)
				local baseX, baseZ = world.ai.buildingstm:BaseCentre()
				assert.same({ "air:light", baseX, baseZ, "mix" }, { JOB.key, x, z, role })
				tactictm:OrderTaken(tactictm.AIR_JOBS[1], con, ids.armrl)
				make("armrl", 400, 400, con.id)
				assert.are.same({ "air:heavy" }, keys())
			end
		)

		it("gives them for the damage by planes too", function()
			world.ai.damageam = {
				AirDamage = function()
					return 30
				end,
			}
			tactictm:watchOrders()
			assert.are.same({ "air:light", "air:heavy" }, keys())
		end)

		it("holds the antiair at its least after NO_AIR_MINUTES without planes", function()
			world.frame = 10 * 60 * 30 - 1
			tactictm:watchOrders()
			assert.is_nil(tactictm.airState)
			world.frame = 10 * 60 * 30
			tactictm:watchOrders()
			assert.are.equal("hold", tactictm.airState)
		end)
	end)

	describe("the gift of an advanced builder", function()
		-- the allies before our advanced lab: its first batch makes the plan. 4 wants one; 5 has an advanced lab; we
		-- reach no extractor of 6
		before_each(function()
			world.DEFS[ids.armmex].extractsMetal = 0.001
			world.starts[4], world.starts[5], world.starts[6] =
				{ x = 640, z = 128 }, { x = 896, z = 128 }, { x = 128, z = 640 }
			SgoTeam.place(world, 2004, "armmex", cell(3, 1), nil, nil, 4)
			SgoTeam.place(world, 2005, "armmex", cell(4, 1), nil, nil, 5)
			SgoTeam.place(world, 2006, "armmex", cell(1, 3), nil, nil, 6)
			CARDS[5] = { level = 2, LABS = { armalab = { kind = "land", level = 2, state = "built", alive = 1 } } }
			local MEX = world.units[2006]
			world.unreachable[MEX.x .. " " .. MEX.z] = true
		end)

		it("goes to an ally without an advanced lab and with an extractor we reach, once", function()
			lab("armalab", cell(3, 2))
			assert.are.same({ 4 }, tactictm.T2.GIFT.TEAMS)
			local first = builder("armack", 700, 600)
			local command, PARAMS = orderOf(first.id)
			assert.are.same({ SHARE_UNIT, { 4 } }, { command, PARAMS })
			assert.are.equal(1, #lines("gift armack " .. first.id .. " %-> team 4"))
			local second = builder("armack", 700, 600)
			assert.are_not.equal(SHARE_UNIT, (orderOf(second.id)))
		end)

		it("is not given to an ally that has level 2 meanwhile: the builder of another team of ours", function()
			lab("armalab", cell(3, 2))
			CARDS[4] = { level = 2, LABS = {} }
			local first = builder("armack", 700, 600)
			assert.are_not.equal(SHARE_UNIT, (orderOf(first.id)))
			assert.are.equal(0, #lines("gift armack"))
		end)

		it("is the first batch of the advanced lab, once an ally of the plan", function()
			lab("armalab", cell(3, 2))
			assert.are.equal(1, #lines("event=batch lab=%d+ batch=builderx1 gift=1"))
			assert.are.equal(0, #lines("gift=2"))
		end)
	end)
end)
