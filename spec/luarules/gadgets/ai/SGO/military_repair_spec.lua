---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_repair.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z
local REPAIR_REACH = 1500
local REPAIR_STALL = 450
local NEAR = 400 * 0.5 -- NANO_NEAR of the build distance of armnanotc

describe("SGO military_repair", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table
	local SQUAD, list ---@type table, table

	-- a nano turret of ours, built, at x, z
	local function nano(x, z)
		local id = M.newID()
		SgoTeam.place(world, id, "armnanotc", 1, x, z)
		return SgoTeam.arrived(world, id, "NanosB")
	end

	local function health(behaviour, value) -- of 100
		world.units[behaviour.id].health = value
	end

	-- the last order, as unit, command, x, z
	local function lastOrder()
		local order = world.orders[#world.orders]
		return { order.unit, order.commands[1], order.params[1][1], order.params[1][3] }
	end

	-- a squad of 2 armpw that forms, at its rally point at the base
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		world.ai.placementtm.leastGround = 100
		list = M.army(2)
		M.atBase(list)
		M.turn()
		SQUAD = M.squadOf(list[1])
		SQUAD.rallyX, SQUAD.rallyZ = BASE_X, BASE_Z
	end)

	describe("the nano turrets", function()
		it("are the ones of the team in the register, finished, that patrol: closestNano", function()
			local FAR, CLOSE = nano(900, 100), nano(600, 100)
			assert.same({ CLOSE.id, 600, 100 }, {
				militarytm:closestNano(BASE_X, BASE_Z).id,
				militarytm:closestNano(BASE_X, BASE_Z).x,
				militarytm:closestNano(BASE_X, BASE_Z).z,
			})
			SgoTeam.dead(world, CLOSE.id)
			assert.equal(FAR.id, militarytm:closestNano(BASE_X, BASE_Z).id)
			SgoTeam.place(world, 990, "armnanotc", 1, BASE_X, BASE_Z).beingBuilt = true -- under way
			SgoTeam.place(world, 991, "armnanotc", 1, BASE_X, BASE_Z, SgoTeam.TEAM + 1) -- of an ally
			assert.equal(FAR.id, militarytm:closestNano(BASE_X, BASE_Z).id)
			world.units[990].beingBuilt = nil
			world.DEFS[world.ids.armnanotc].name = "armnanotct2" -- not the nano of a side: it has no patrol
			assert.is_nil(militarytm:closestNano(BASE_X, BASE_Z))
			assert.is_false(militarytm:hasNano())
			world.DEFS[world.ids.armnanotc].name = "armnanotc"
			assert.equal(990, militarytm:closestNano(BASE_X, BASE_Z).id)
			assert.is_true(militarytm:hasNano())
		end)

		it("nanoWithin a unit, nanoNear a place: within REPAIR_REACH", function()
			assert.is_false(militarytm:nanoWithin(list[1], REPAIR_REACH))
			nano(BASE_X + REPAIR_REACH, BASE_Z)
			assert.is_true(militarytm:nanoWithin(list[1], REPAIR_REACH))
			assert.is_false(militarytm:nanoWithin(list[1], REPAIR_REACH - 1))
			assert.is_true(militarytm:nanoNear(BASE_X, BASE_Z))
			assert.is_false(militarytm:nanoNear(BASE_X - 1, BASE_Z))
		end)
	end)

	describe("a hit", function()
		it(
			"Damaged: the squad is hurt and in contact; the unit stays in it, may go again if back unrepaired",
			function()
				list[1].unrepaired = true
				health(list[1], 10)
				militarytm:Damaged(list[1], nil, nil)
				assert.same({ world.frame, false, 2 }, { SQUAD.contactFrame, list[1].unrepaired, #SQUAD.MEMBERS })
			end
		)

		it("hurt: the health under RETREAT_HEALTH, false over it, for one back unrepaired, or gone", function()
			health(list[1], 49)
			assert.equal(49, militarytm:hurt(list[1]))
			health(list[1], 50)
			assert.is_false(militarytm:hurt(list[1]))
			health(list[1], 10)
			list[1].unrepaired = true
			assert.is_false(militarytm:hurt(list[1]))
			list[1].unrepaired = false
			world.units[list[1].id] = nil
			assert.is_false(militarytm:hurt(list[1]))
		end)
	end)

	describe("the wound", function()
		it("leaves its squad, keeps the trip on, goes to NANO_NEAR of the closest nano turret", function()
			nano(BASE_X + 600, BASE_Z)
			SQUAD.LOG.TRIP.on, SQUAD.LOG.TRIP.frame = true, 77
			health(list[1], 40)
			militarytm:wound(list[1])
			assert.same({ true, 40, SQUAD, 77, false, 1 }, {
				list[1].wounded,
				list[1].health,
				list[1].tripSquad,
				list[1].tripFrame,
				list[1].idleThere,
				#SQUAD.MEMBERS,
			})
			assert.same({ list[1] }, militarytm.WOUNDED)
			assert.equal(1, militarytm.counts.wounded)
			assert.same({ "nano", BASE_X + 600 - NEAR, BASE_Z }, { list[1].repairAt, list[1].repairX, list[1].repairZ })
			assert.same({ list[1].id, CMD.MOVE, BASE_X + 600 - NEAR, BASE_Z }, lastOrder())
		end)

		it("toRepair: where it is if that is near enough; to the rally point of its network without a nano", function()
			militarytm.RALLY.bot = { x = 700, z = 600 }
			militarytm:toRepair(list[1])
			assert.same({ "rally", 700, 600 }, { list[1].repairAt, list[1].repairX, list[1].repairZ })
			nano(BASE_X + NEAR, BASE_Z)
			militarytm:toRepair(list[1])
			assert.same({ "nano", BASE_X, BASE_Z }, { list[1].repairAt, list[1].repairX, list[1].repairZ })
			local mark = #world.orders
			world.units[list[2].id] = nil
			militarytm:toRepair(list[2])
			assert.equal(mark, #world.orders)
		end)

		it("a support stops following, and stays out of the squads", function()
			local support = M.unit("armmark")
			support.attached, support.guarded = SQUAD, true
			health(support, 10)
			militarytm:wound(support)
			assert.same({ false, false, true }, { support.attached, support.guarded, support.wounded })
		end)
	end)

	describe("with the squad", function()
		it("WoundedRetreat: the units under RETREAT_HEALTH with a nano turret within REPAIR_REACH", function()
			health(list[1], 40)
			militarytm:WoundedRetreat(SQUAD)
			assert.same({}, militarytm.WOUNDED)
			nano(BASE_X + 600, BASE_Z)
			militarytm:WoundedRetreat(SQUAD)
			assert.same({ list[1] }, militarytm.WOUNDED)
		end)

		it("standsAt: the rally point of a squad that forms there; nil for an active one", function()
			assert.same({ BASE_X, BASE_Z }, { militarytm:standsAt(SQUAD) })
			SQUAD.state = "active"
			assert.same({ nil, nil }, { militarytm:standsAt(SQUAD) })
			SQUAD.state, SQUAD.rallyX, SQUAD.rallyZ = "forming", 700, 600
			assert.same({ nil, nil }, { militarytm:standsAt(SQUAD) })
			SQUAD.centreX, SQUAD.centreZ = 700, 600 - militarytm.REACHED
			assert.same({ 700, 600 }, { militarytm:standsAt(SQUAD) })
		end)

		it(
			"WoundedAtRally: with a nano turret near the rally point its hurt units go; true if the squad is gone",
			function()
				health(list[1], 40)
				assert.is_false(militarytm:WoundedAtRally(SQUAD))
				nano(BASE_X + REPAIR_REACH + 1, BASE_Z)
				assert.is_false(militarytm:WoundedAtRally(SQUAD))
				assert.same({}, militarytm.WOUNDED)
				nano(BASE_X + 600, BASE_Z)
				assert.is_false(militarytm:WoundedAtRally(SQUAD))
				assert.same({ list[1] }, militarytm.WOUNDED)
				health(list[2], 40)
				assert.is_true(militarytm:WoundedAtRally(SQUAD))
			end
		)

		it("woundSupports: the supports that follow it, hurt, near a nano turret", function()
			nano(BASE_X + 600, BASE_Z)
			local support = M.unit("armmark", BASE_X, BASE_Z)
			support.attached = SQUAD
			militarytm.SUPPORTS[#militarytm.SUPPORTS + 1] = support
			militarytm:woundSupports(SQUAD, BASE_X, BASE_Z)
			assert.is_falsy(support.wounded)
			health(support, 40)
			militarytm:woundSupports(SQUAD, BASE_X + 5000, BASE_Z) -- no nano near there
			assert.is_falsy(support.wounded)
			militarytm:woundSupports(SQUAD, nil, nil) -- near the support
			assert.is_true(support.wounded)
		end)
	end)

	describe("the turn of the wounded", function()
		local NANO ---@type table the NanosB of the nano turret of ours

		before_each(function()
			NANO = nano(BASE_X + 600, BASE_Z)
			health(list[1], 40)
			militarytm:wound(list[1])
		end)

		it("back in a squad that forms over REPAIRED_HEALTH", function()
			health(list[1], 89)
			militarytm:turnWounded(world.frame)
			assert.same({ 89, world.frame }, { list[1].health, list[1].repairFrame })
			health(list[1], 90)
			militarytm:turnWounded(world.frame)
			assert.same({ false, false, 1 }, { list[1].wounded, list[1].unrepaired, militarytm.counts.repaired })
			assert.same({}, militarytm.WOUNDED)
			assert.equal("forming", list[1].squad.state)
		end)

		it("back unrepaired when idle there with no health won for REPAIR_STALL", function()
			militarytm:repairIdle(list[1])
			local frame = list[1].repairFrame
			militarytm:repairIdle(list[1]) -- the first idle counts
			militarytm:turnWounded(frame + REPAIR_STALL)
			assert.is_true(list[1].wounded)
			militarytm:turnWounded(frame + REPAIR_STALL + 1)
			assert.same({ false, true, 1 }, { list[1].wounded, list[1].unrepaired, militarytm.counts.unrepaired })
		end)

		it("waiting at the rally point, to a nano turret built since", function()
			SgoTeam.dead(world, NANO.id)
			militarytm.RALLY.bot = { x = 700, z = 600 }
			militarytm:toRepair(list[1])
			militarytm:repairIdle(list[1])
			militarytm:turnWounded(world.frame)
			assert.equal("rally", list[1].repairAt)
			nano(BASE_X + 600, BASE_Z)
			militarytm:turnWounded(world.frame)
			assert.same({ "nano", false }, { list[1].repairAt, list[1].idleThere })
		end)

		it("woundedDead: counted, lost on the trip it left if the trip goes on, its line", function()
			world.env.DebugGM.BLACKBOX = true
			local TRIP = SQUAD.LOG.TRIP
			list[1].tripSquad, list[1].tripFrame = SQUAD, TRIP.frame
			TRIP.on, TRIP.lost = true, 0
			militarytm:woundedDead(list[1])
			assert.same({ 1, 1 }, { militarytm.counts.woundedDead, TRIP.lost })
			list[1].tripFrame = TRIP.frame - 1 -- another trip
			militarytm:woundedDead(list[1])
			assert.same({ 2, 1 }, { militarytm.counts.woundedDead, TRIP.lost })
			assert.equal(2, #M.lines(" wounded_dead def=armpw at=nano frames=0 far=400 x=384 z=384$"))
		end)
	end)

	-- order 61 (pandaro): a unit of a line hit by who it cannot reach steps back out of its range. armpw: range 180;
	-- LINE_SPACING 60
	describe("the step back (order 61)", function()
		local LINE, unit ---@type table, table

		local function enemy(name, x, z) -- an enemy unit at x, z: the attacker of the framework
			local id = M.newID()
			SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
			return {
				ID = function()
					return id
				end,
			}
		end

		local function moves() -- how many MOVE
			return #M.ordersOf(CMD.MOVE)
		end

		before_each(function()
			unit = list[1]
			LINE = { fighting = false, fightId = 0, count = 1, MEMBERS = { unit } }
			militarytm.LINES[0], unit.post = LINE, 0
			world.ai.buildingstm.BaseCentre = function()
				return 100, 100
			end
			world.env.DebugGM.BLACKBOX = true
			world.orders = {}
		end)

		it("hit by a tower of a longer range: on the way from it, at its range + LINE_SPACING", function()
			militarytm:Damaged(unit, enemy("armhlt", BASE_X + 400, BASE_Z), 10) -- 620
			assert.same({ unit.id, CMD.MOVE, BASE_X + 400 - 680, BASE_Z }, lastOrder())
			assert.equal(
				1,
				#M.lines(
					" stepback def=armpw by=armhlt kind=building range=180 reach=620 before=400 after=680 moved=280"
				)
			)
		end)

		it("hit by a tower of a shorter range: nothing", function()
			unit = M.unit("armrock") -- 475
			M.moveTo({ unit }, BASE_X, BASE_Z)
			LINE.MEMBERS[1], unit.post, world.orders = unit, 0, {}
			militarytm:Damaged(unit, enemy("armllt", BASE_X + 400, BASE_Z), 10) -- 430
			assert.equal(0, moves())
		end)

		it("hit by a mobile of a longer range: out while not called, nothing while called in the fight", function()
			LINE.fighting, LINE.fightId, unit.called = true, 7, 7
			local ROCK = enemy("armrock", BASE_X, BASE_Z + 300) -- 475
			militarytm:Damaged(unit, ROCK, 10)
			assert.equal(0, moves())
			unit.called = 6
			militarytm:Damaged(unit, ROCK, 10)
			assert.same({ unit.id, CMD.MOVE, BASE_X, BASE_Z + 300 - 535 }, lastOrder())
		end)

		it("an attacker unknown: under known towers to the place of clearOfTowers, else nothing", function()
			M.moveTo({ unit }, 900, 600)
			militarytm:Damaged(unit, nil, 10)
			assert.equal(0, moves())
			world.threat[world.grid:RawPosToIndex(900, 600)] = 100
			local x, z = militarytm:clearOfTowers(900, 600)
			militarytm:Damaged(unit, nil, 10)
			assert.same({ unit.id, CMD.MOVE, x, z }, lastOrder())
			assert.is_true(world.grid:RawPosToIndex(x, z) ~= world.grid:RawPosToIndex(900, 600))
			assert.equal(
				1,
				#M.lines(" stepback def=armpw by=ignoto kind=ignoto range=180 reach=0 before=%-1 after=%-1")
			)
		end)

		it("a second hit while it steps back: no new order; after its timeout, a new step", function()
			local TOWER = enemy("armhlt", BASE_X + 400, BASE_Z)
			militarytm:Damaged(unit, TOWER, 10)
			M.moveTo({ unit }, BASE_X - 100, BASE_Z)
			militarytm:Damaged(unit, TOWER, 10)
			assert.equal(1, moves())
			M.moveTo({ unit }, BASE_X, BASE_Z)
			world.frame = unit.stepUntil
			militarytm:Damaged(unit, TOWER, 10)
			assert.equal(2, moves())
		end)

		it("linePlaces gives it no order while it steps back, then its place again", function()
			militarytm:Damaged(unit, enemy("armhlt", BASE_X + 400, BASE_Z), 10)
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, world.frame)
			assert.equal(1, moves())
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, unit.stepUntil)
			assert.same({ unit.id, CMD.MOVE, BASE_X + 300, BASE_Z }, lastOrder())
		end)

		it("not in a line, or wounded: nothing", function()
			local TOWER = enemy("armhlt", BASE_X + 400, BASE_Z)
			unit.post = nil
			militarytm:Damaged(unit, TOWER, 10)
			unit.post, unit.wounded = 0, true
			militarytm:Damaged(unit, TOWER, 10)
			assert.equal(0, moves())
		end)
	end)
end)
