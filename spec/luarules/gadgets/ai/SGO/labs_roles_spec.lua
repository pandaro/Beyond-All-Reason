---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local SHARE_UNIT = 30102

describe("SGO the labs, the air and the gifts of the team", function()
	local world ---@type table
	local ids ---@type table<string, integer>
	local labstm ---@type table
	local nextID ---@type integer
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
		CARDS = {}
		world.ai.alliesam.TEAMS = { 1, 4, 5, 6 }
		world.ai.alliesam.Player = function(_, team)
			return CARDS[team]
		end
		SgoTeam.load(world)
		labstm = SgoTeam.loadLabs(world)
		SgoTeam.place(world, 10, "armcom", cell(2, 2))
		SgoTeam.behaviour(world, 10)
	end)

	local function lines(pattern)
		local found = {}
		for _, line in ipairs(world.echoes) do
			if string.find(line, pattern) then
				found[#found + 1] = line
			end
		end
		return found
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

	local function addShips() -- a shipyard of level 1 that the commander builds, and its ship
		local DEFS = world.DEFS
		local labId, shipId = #DEFS + 1, #DEFS + 2
		DEFS[labId] = { defId = labId, name = "armsy", isImmobile = true, isFactory = true, techLevel = 1 }
		DEFS[labId].BUILDS, DEFS[labId].metalCost, DEFS[labId].side = { "armdecade" }, 600, "arm"
		DEFS[labId].xsize, DEFS[labId].zsize, DEFS[labId].buildSpeed = 12, 12, 100
		DEFS[shipId] = { defId = shipId, name = "armdecade", mtype = "shp", category = "attack", techLevel = 1 }
		DEFS[shipId].BUILDS, DEFS[shipId].metalCost, DEFS[shipId].side = {}, 150, "arm"
		DEFS[shipId].DPS, DEFS[shipId].RANGE = { G = 50, A = 0, S = 0, W = 0 }, { G = 300, A = 0, S = 0, W = 0 }
		DEFS[shipId].DPS_METAL, DEFS[shipId].hpMetal = { G = 0.3, A = 0, S = 0 }, 5
		DEFS[shipId].speed, DEFS[shipId].sightDistance = 60, 400
		for _, UNIT in ipairs({ DEFS[labId], DEFS[shipId] }) do
			world.ai.armygm.UNITS[UNIT.name] = UNIT
			ids[UNIT.name] = UNIT.defId
		end
		world.ai.lotsgm.CANDIDATES[labId] = { army = { shipId } } -- made at its Init, before these units
		table.insert(DEFS[ids.armcom].BUILDS, "armsy")
	end

	describe("the army of the labs", function()
		it("comes not from a lab of planes while one of the land is ready", function()
			addPlanes()
			local LAND, AIR = lab("armlab", cell(2, 1)), lab("armap", cell(3, 2))
			local INPUTS = world.env.LabsTM.INPUTS ---@type table
			LAND.ready, AIR.ready = false, true
			assert.are.equal(0, INPUTS.labRoleQuota(labstm, AIR))
			LAND.ready = true
			assert.are.same({ math.huge, 0 }, { INPUTS.labRoleQuota(labstm, AIR), INPUTS.labRoleQuota(labstm, LAND) })
		end)

		-- order 121 (pandaro)
		it("comes from a shipyard too while a lab of the land is ready", function()
			addShips()
			local LAND, WATER = lab("armlab", cell(2, 1)), lab("armsy", cell(3, 2))
			local INPUTS = world.env.LabsTM.INPUTS ---@type table
			LAND.ready, WATER.ready = true, true
			assert.are.same({ "land", "water" }, { labstm:LabKind(ids.armlab), labstm:LabKind(ids.armsy) })
			assert.are.same({ 0, 0 }, { INPUTS.labRoleQuota(labstm, WATER), INPUTS.labRoleQuota(labstm, LAND) })
		end)
	end)

	-- order 77: the lab of planes, on its switch (AIR_LAB, on)
	describe("the lab of planes", function()
		it("is the T1 one of the faction once an advanced lab of ours is finished; one, while none of ours", function()
			addPlanes()
			assert.is_nil(labstm:AirLab())
			lab("armalab", cell(3, 3))
			assert.are.same({ ids.armap, ids.armap }, { labstm:AirLab(), labstm:NewLab() })
			lab("armap", cell(4, 2))
			assert.is_nil(labstm:AirLab())
		end)

		it(
			"makes one plane a batch, of the kind the air wants (AirWant); nothing else, not a lab of the land",
			function()
				addPlanes()
				local LAND, AIR = lab("armlab", cell(2, 1)), lab("armap", cell(3, 2))
				local want, takes = nil, true ---@type string?, boolean
				world.ai.airtm.AirWant = function()
					return want
				end
				local EXECUTOR = {
					Accept = function()
						return takes
					end,
				}
				assert.is_nil(labstm:AirBatch(LAND, EXECUTOR))
				assert.is_false(labstm:AirBatch(AIR, EXECUTOR))
				want = "fighter"
				assert.same({ type = "army", size = 1 }, labstm:AirBatch(AIR, EXECUTOR))
				want = "scout"
				assert.same({ type = "scout", size = 1 }, labstm:AirBatch(AIR, EXECUTOR))
				takes = false
				assert.is_false(labstm:AirBatch(AIR, EXECUTOR))
				want = nil
				assert.same({}, { labstm:nextBatch(AIR) }) -- nothing: the lab stops
			end
		)

		-- order 147 (pandaro): its builders, as every lab
		it("makes its builders by the cadence with the air on, a fighter between the first ones", function()
			addPlanes()
			local DEFS, conId = world.DEFS, #world.DEFS + 1
			DEFS[conId] = { defId = conId, name = "armca", mtype = "air", category = "con", techLevel = 1 }
			DEFS[conId].BUILDS, DEFS[conId].metalCost = { "armmex" }, 110
			ids.armca, world.ai.armygm.UNITS.armca = conId, DEFS[conId]
			world.ai.lotsgm.CANDIDATES[ids.armap] = { builder = { conId }, army = { ids.armfig } }
			local AIR = lab("armap", cell(3, 2))
			labstm.scoutLab = false
			local want, alive = "fighter", 0 ---@type string?, integer
			world.ai.airtm.AirWant = function()
				return want
			end
			labstm.Builders = function()
				return alive
			end
			labstm.Choose = function() -- the fighter always finds its unit
				return ids.armfig, 1
			end
			local function next(since)
				AIR.sinceBuilder = since
				return (labstm:nextBatch(AIR))
			end
			assert.equal("army", next(0)) -- off
			world.env.AirSwitch.ON = true
			assert.equal("builder", next(0)) -- none: at once
			alive = 1
			assert.same({ "army", "builder" }, { next(0), next(1) })
			want = nil -- no fighter wanted: the builder at once
			assert.same({ "builder", 0 }, { next(0), AIR.sinceBuilder })
			alive = 3
			assert.is_nil(next(0))
			want = "fighter"
			assert.same({ "army", "builder" }, { next(5), next(6) })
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

		local function first() -- our lab, and its first advanced builder, that is ours (pandaro, 26 December 2026)
			local rec = lab("armalab", cell(3, 2))
			assert.is_nil(labstm.T2.GIFT.TEAMS)
			labstm:ask(rec) -- the batch after the first
			local ours = builder("armack", 700, 600)
			assert.are_not.equal(SHARE_UNIT, (orderOf(ours.id)))
		end

		it("goes to an ally without an advanced lab and with an extractor we reach, once", function()
			first()
			assert.are.same({ 4 }, labstm.T2.GIFT.TEAMS)
			local first = builder("armack", 700, 600)
			local command, PARAMS = orderOf(first.id)
			assert.are.same({ SHARE_UNIT, { 4 } }, { command, PARAMS })
			assert.are.equal(1, #lines("gift armack " .. first.id .. " %-> team 4"))
			local second = builder("armack", 700, 600)
			assert.are_not.equal(SHARE_UNIT, (orderOf(second.id)))
		end)

		it("is one order of its builder to the team chosen, the team 0 too, and no job; the next one stays", function()
			world.ai.alliesam.TEAMS = { 0, 1 }
			world.starts[0] = world.starts[4]
			SgoTeam.place(world, 2000, "armmex", cell(3, 1), nil, nil, 0)
			first()
			assert.are.same({ 0 }, labstm.T2.GIFT.TEAMS)
			local first, orders = builder("armack", 700, 600), 0
			for _, order in ipairs(world.orders) do
				orders = orders + (order.unit == first.id and 1 or 0)
			end
			local command, PARAMS = orderOf(first.id)
			assert.are.same({ SHARE_UNIT, { 0 } }, { command, PARAMS })
			assert.are.equal(1, orders)
			assert.is_nil(first.job)
			local second = builder("armack", 700, 600)
			assert.is_nil(labstm:GiftOut(second))
			assert.are_not.equal(SHARE_UNIT, (orderOf(second.id)))
		end)

		it("is not given to an ally that has level 2 meanwhile: the builder of another team of ours", function()
			first()
			CARDS[4] = { level = 2, LABS = {} }
			local first = builder("armack", 700, 600)
			assert.are_not.equal(SHARE_UNIT, (orderOf(first.id)))
			assert.are.equal(0, #lines("gift armack"))
		end)

		it("is not made nor given if a builder of the ally took its advanced lab", function()
			world.ai.signalsam:SetT2Lab(4, true)
			first()
			assert.are.same({}, labstm.T2.GIFT.TEAMS)
			labstm.T2.GIFT.TEAMS = { 4 } -- it took it after the plan
			local second = builder("armack", 700, 600)
			assert.are_not.equal(SHARE_UNIT, (orderOf(second.id)))
		end)

		it("is the batch after the first builder, once an ally of the plan", function()
			first()
			assert.are.equal(1, #lines("event=batch lab=%d+ batch=builderx1$"))
			assert.are.equal(1, #lines("event=batch lab=%d+ batch=builderx1 gift=1"))
			assert.are.equal(0, #lines("gift=2"))
		end)
	end)
end)
