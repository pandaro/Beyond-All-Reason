---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_raid.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z
local RAID_ENTER = 1.26
local RAID_RISK_HALF = 100
local RAID_ARMY_HALF = 20
local ARMY_SPEED = 50
local RAID_TIME = 30
local RAID_SHARE = 0.3
local RAID_WANT_HALF = 4
local RAID_LOOK_FRAMES = 60
local ESCORT_DISTANCE = 0.17 * 1280 -- of the diagonal of the map of SgoTeam, 1024 x 768
local RAID_ORDER_RADIUS = 6 * 256 -- 6 cells

describe("SGO military_raid", function()
	-- the raids are off in the game (RAIDS false, decision 83): these specs keep the code suspended, switched on
	lazy_setup(function()
		SgoTeam.PINNED["military_raid.lua"] = { RAIDS = true }
	end)
	lazy_teardown(function()
		SgoTeam.PINNED["military_raid.lua"] = nil
	end)

	local CIRCLE = 800 -- the circle of every squad here (MilitaryTM:Circle), but where a test sets another
	local function circle()
		return CIRCLE
	end
	local M ---@type table the military world of SgoTeam
	local world, militarytm, MISSION ---@type table, table, table
	local SQUAD, list ---@type table, table

	-- an extractor of the enemy (50 metal), seen, at x, z
	local function mex(id, x, z)
		SgoTeam.place(world, id, "armmex", 1, x, z, SgoTeam.ENEMY_TEAM)
		world.statics[id] = { id = id, UNIT = world.DEFS[world.ids.armmex], POS = { x = x, z = z } }
	end

	-- an armed blob of the enemy of this threat at x, z
	local function army(x, z, threat)
		local BLOB = M.newBlob(#world.blobs.G + 1, x, z, threat)
		world.blobs.G[#world.blobs.G + 1] = BLOB
		return BLOB
	end

	-- StrategyAM with these orders
	local function orders(LIST)
		world.ai.strategyam = {
			Orders = function()
				return LIST
			end,
		}
	end

	-- a builder of ours at x, z, building or not
	local function builder(id, x, z, building)
		SgoTeam.place(world, id, "armck", 1, x, z)
		world.units[id].building = building and 9 or nil
		table.insert(world.ai.builderstm.LIST, { id = id, UNIT = world.DEFS[world.ids.armck] })
	end

	-- a squad of 3 armpw (raiders, 162 metal, 87 a second) forming at 100, 100: no target yet
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		militarytm.Circle = circle
		MISSION = militarytm.MISSIONS.raid
		world.ai.placementtm.leastGround = 1000 -- no squad takes the base: they stay forming
		world.DEFS[world.ids.armpw].raider = true
		world.DEFS[world.ids.armmex].metalCost = 50
		list = M.army(3)
		SQUAD = M.squadOf(list[1])
		world.frame = world.frame + RAID_LOOK_FRAMES -- the targets of the frame of the units made are kept
	end)

	describe("the mission", function()
		it("Accepts all but the scouts; Fits a raider of the kind of the squad, the one with the most metal", function()
			assert.is_true(MISSION.Accepts(list[1]))
			assert.is_true(MISSION.Fits(list[1], nil))
			assert.is_true(MISSION.Fits(list[1], SQUAD))
			local ham = M.unit("armham")
			assert.is_false(MISSION.Fits(ham, nil)) -- not a raider
			world.DEFS[world.ids.armwar].raider = true
			local war = M.unit("armwar") -- 270 metal: more than the 3 armpw, its kind wins in the squad
			militarytm.squadstm:addMember(SQUAD, war)
			world.frame = world.frame + 1
			assert.same({ false, true }, { MISSION.Fits(list[1], SQUAD), MISSION.Fits(war, SQUAD) })
			list[1].isScout = true
			assert.is_false(MISSION.Accepts(list[1]))
		end)

		it("Need is the need of the goal; Units ESCORT_UNITS for an escort, else no limit", function()
			assert.equal(9, MISSION.Need(militarytm, SQUAD, { need = 9 }))
			assert.same(
				{ 2, nil },
				{ MISSION.Units(nil, nil, { builder = 5 }), MISSION.Units(nil, nil, { builder = 0 }) }
			)
		end)

		it("is Over for a target dead or not known, an order closed, an escort whose builder is back", function()
			mex(800, 900, 700)
			local GOAL = { builder = 0, raidKind = "mex", raidId = 800 }
			assert.is_false(MISSION.Over(militarytm, SQUAD, GOAL))
			world.statics[800] = nil
			assert.is_true(MISSION.Over(militarytm, SQUAD, GOAL))
			GOAL.raidKind, GOAL.raidOrder = "order", "cluster:5"
			assert.is_true(MISSION.Over(militarytm, SQUAD, GOAL))
			orders({ { kind = "raid", key = "cluster:5" } })
			assert.is_false(MISSION.Over(militarytm, SQUAD, GOAL))
			builder(700, BASE_X, BASE_Z + ESCORT_DISTANCE / 2 + 1, false)
			GOAL.builder = 700
			assert.is_false(MISSION.Over(militarytm, SQUAD, GOAL))
			world.units[700].z = BASE_Z + ESCORT_DISTANCE / 2
			assert.is_true(MISSION.Over(militarytm, SQUAD, GOAL))
		end)

		it("targetAlive: a building seen; a builder known and alive", function()
			world.enemyUnits[901] = { set = "radar" }
			SgoTeam.place(world, 901, "armck", 1, 900, 700, SgoTeam.ENEMY_TEAM)
			assert.is_true(militarytm:targetAlive(901, "builder"))
			world.units[901].dying = true
			assert.is_false(militarytm:targetAlive(901, "builder"))
			assert.is_false(militarytm:targetAlive(901, "mex"))
		end)
	end)

	describe("the targets", function()
		it("RaidTargets: buildpower first (rank 1), the rest unarmed (rank 2), never a wall (order 14)", function()
			local function static(id, name, x, UNIT)
				SgoTeam.place(world, id, name, 1, x, 700, SgoTeam.ENEMY_TEAM)
				world.statics[id] = { id = id, UNIT = UNIT or world.DEFS[world.ids[name]], POS = { x = x, z = 700 } }
			end
			local WALL = {}
			for key, value in pairs(world.DEFS[world.ids.armmex]) do
				WALL[key] = value
			end
			WALL.category = "wall"
			static(810, "armnanotc", 300)
			static(811, "armlab", 2000)
			static(812, "armmex", 3500, WALL)
			SgoTeam.place(world, 813, "armrectr", 1, 100, 1500, SgoTeam.ENEMY_TEAM)
			world.enemies[1] = { id = 813, UNIT = world.DEFS[world.ids.armrectr], set = "los" }
			assert.equal(3, militarytm:RaidTargets())
			local BY = {}
			for n = 1, 3 do
				local TARGET = militarytm.RAID_TARGETS[n]
				BY[TARGET.id] = { TARGET.kind, TARGET.rank }
			end
			assert.same({ [810] = { "nano", 1 }, [811] = { "static", 2 }, [813] = { "builder", 1 } }, BY)
		end)

		it("bestRaidTarget: a target of rank 1 before a better score of rank 2", function()
			mex(800, 900, 700)
			SgoTeam.place(world, 804, "armck", 1, 100, 1500, SgoTeam.ENEMY_TEAM)
			world.enemies[1] = { id = 804, UNIT = world.DEFS[world.ids.armck], set = "los" }
			militarytm:RaidTargets()
			militarytm.raidScore = function(_, _, TARGET)
				TARGET.worth = TARGET.kind == "mex" and 1000 or 1
				return TARGET.worth
			end
			militarytm.raidRoadOf = function()
				return 100, 0
			end
			militarytm.armyTime = function()
				return math.huge
			end
			militarytm.raidNeed = function()
				return 0
			end
			local BEST = militarytm:bestRaidTarget(SQUAD, 100, 100, nil, 1000, 50, 100, 10)
			assert.equal(804, BEST.id)
		end)

		it(
			"RaidTargets: the economy and the radars seen, the builders in sight; each worth the metal near it",
			function()
				mex(800, 900, 700)
				mex(801, 900 + 600, 700) -- within RAID_GROUP
				SgoTeam.place(world, 802, "armrad", 1, 100, 100, SgoTeam.ENEMY_TEAM)
				world.statics[802] = { id = 802, UNIT = world.DEFS[world.ids.armrad], POS = { x = 100, z = 100 } }
				SgoTeam.place(world, 803, "armllt", 1, 300, 700, SgoTeam.ENEMY_TEAM) -- a tower: not a target
				world.statics[803] = { id = 803, UNIT = world.DEFS[world.ids.armllt], POS = { x = 300, z = 700 } }
				SgoTeam.place(world, 804, "armck", 1, 100, 1500, SgoTeam.ENEMY_TEAM)
				world.enemies[1] = { id = 804, UNIT = world.DEFS[world.ids.armck], set = "los" }
				SgoTeam.place(world, 805, "armck", 1, 100, 1500, SgoTeam.ENEMY_TEAM)
				world.enemies[2] = { id = 805, UNIT = world.DEFS[world.ids.armck], set = "radar" }
				assert.equal(4, militarytm:RaidTargets())
				local BY = {}
				for n = 1, 4 do
					local TARGET = militarytm.RAID_TARGETS[n]
					BY[TARGET.id] = { TARGET.kind, TARGET.value }
				end
				local ck = world.DEFS[world.ids.armck].metalCost
				assert.same({ "mex", 100 }, BY[800])
				assert.same({ "mex", 100 }, BY[801])
				assert.same({ "radar", world.DEFS[world.ids.armrad].metalCost }, BY[802])
				assert.same({ "builder", ck }, BY[804])
				mex(806, 2000, 2000)
				assert.equal(4, militarytm:RaidTargets()) -- looked at again every RAID_LOOK_FRAMES
				world.frame = world.frame + RAID_LOOK_FRAMES
				assert.equal(5, militarytm:RaidTargets())
			end
		)

		it("armyTime: the seconds for the closest armed mobile blob to be within the circle; huge without", function()
			assert.equal(math.huge, militarytm:armyTime(900, 700, CIRCLE))
			local BLOB = army(900 - CIRCLE - 500, 700, 100)
			assert.equal(500 / ARMY_SPEED, militarytm:armyTime(900, 700, CIRCLE))
			BLOB.speed = 100
			assert.equal(5, militarytm:armyTime(900, 700, CIRCLE))
			assert.equal(13, militarytm:armyTime(900, 700, 0)) -- to the target itself
			BLOB.POS.x = 900
			assert.equal(0, militarytm:armyTime(900, 700, CIRCLE))
			BLOB.KNOWN.THREAT.G = 0
			assert.equal(math.huge, militarytm:armyTime(900, 700, CIRCLE))
		end)

		it("raidOrder: the open order raid of the highest level; orderOpen by key", function()
			assert.is_nil(militarytm:raidOrder())
			local NORMAL = { kind = "raid", level = "normal", key = "a" }
			local URGENT = { kind = "raid", level = "urgent", key = "b" }
			orders({ { kind = "attack", level = "urgent", key = "c" }, NORMAL, URGENT })
			assert.equal(URGENT, militarytm:raidOrder())
			assert.same({ true, false }, { militarytm:orderOpen("a"), militarytm:orderOpen("z") })
		end)

		it("raidScore: worth (value x guard x away) over the seconds of the road and RAID_TIME", function()
			mex(800, 900, 100)
			militarytm:RaidTargets()
			local TARGET = militarytm.RAID_TARGETS[1]
			assert.near(50 / (800 / 87 + RAID_TIME), militarytm:raidScore(SQUAD, TARGET, 100, 100, nil, 87), 1e-9)
			world.threat[world.grid:RawPosToIndex(900, 100)] = RAID_RISK_HALF -- guard 0.5
			TARGET.army = RAID_ARMY_HALF -- away 0.5
			assert.near(12.5 / (800 / 87 + RAID_TIME), militarytm:raidScore(SQUAD, TARGET, 100, 100, nil, 87), 1e-9)
			assert.equal(12.5, TARGET.worth)
			assert.equal(
				0,
				militarytm:raidScore(SQUAD, TARGET, 100, 100, { x = 900, z = 100 + RAID_ORDER_RADIUS + 1 }, 87)
			)
			assert.equal(0, militarytm:raidScore(SQUAD, TARGET, 100, 100, nil, 0))
			militarytm:Fail("raid", 800, world.frame, 900)
			assert.equal(0, militarytm:raidScore(SQUAD, TARGET, 100, 100, nil, 87))
		end)

		it("raidScore: a builder only within RAID_BUILDER_SECONDS in a straight line", function()
			SgoTeam.place(world, 804, "armck", 1, 300, 100, SgoTeam.ENEMY_TEAM)
			world.enemyUnits[804] = { set = "los" }
			local TARGET = { id = 804, kind = "builder", x = 300, z = 100, value = 100, army = math.huge }
			assert.is_true(militarytm:raidScore(SQUAD, TARGET, 100, 100, nil, 10) > 0) -- 20 s
			TARGET.x = 301
			assert.equal(0, militarytm:raidScore(SQUAD, TARGET, 100, 100, nil, 10))
		end)
	end)

	describe("the force", function()
		it("fitForce: metal, the cheapest, how many, the slowest speed and the dps of the raiders", function()
			assert.same({ 162, 54, 3, 87, 270 }, { militarytm:fitForce(SQUAD, MISSION.Fits) })
			assert.equal(3, militarytm:fitCount(SQUAD, MISSION.Fits))
		end)

		it("raidNeed: the estimate RAID_ENTER at the place, at least RAID_UNITS of the cheapest", function()
			assert.equal(3 * 54, militarytm:raidNeed(SQUAD, 900, 700, 54))
			army(900, 700, 200)
			assert.near(200 * RAID_ENTER, militarytm:raidNeed(SQUAD, 900, 700, 54), 1e-6)
		end)

		it("raidsFull: the raids but the squad have RAID_SHARE of the metal of our squads", function()
			assert.is_false(militarytm:raidsFull(SQUAD))
			local OTHER = { MISSION = MISSION, force = 100 }
			militarytm.SQUADS[#militarytm.SQUADS + 1] = OTHER
			assert.is_true(militarytm:raidsFull(SQUAD)) -- 100 of 262
			SQUAD.force = 1000
			assert.is_false(militarytm:raidsFull(SQUAD))
		end)

		it("RaidWant: RAID_SHARE x demand / (demand + RAID_WANT_HALF), every RAID_LOOK_FRAMES", function()
			assert.equal(0, militarytm:RaidWant())
			mex(800, 900, 700)
			assert.equal(0, militarytm:RaidWant())
			world.frame = world.frame + RAID_LOOK_FRAMES
			assert.near(RAID_SHARE / (1 + RAID_WANT_HALF), militarytm:RaidWant(), 1e-9)
			orders({ { kind = "raid", level = "normal", key = "a" } })
			builder(700, BASE_X, BASE_Z + ESCORT_DISTANCE + 1, true)
			world.frame = world.frame + RAID_LOOK_FRAMES
			assert.near(RAID_SHARE * 5 / (5 + RAID_WANT_HALF), militarytm:RaidWant(), 1e-9)
		end)

		it("RaidReady: 1 with a raider and a target or a builder to escort; 0 full or without", function()
			assert.equal(0, militarytm:RaidReady(nil))
			assert.equal(0, militarytm:RaidReady(SQUAD))
			mex(800, 900, 700)
			world.frame = world.frame + RAID_LOOK_FRAMES
			assert.equal(1, militarytm:RaidReady(SQUAD))
			assert.is_true(militarytm:raidTargetFor(SQUAD))
			militarytm.SQUADS[#militarytm.SQUADS + 1] = { MISSION = MISSION, force = 1000 }
			assert.equal(0, militarytm:RaidReady(SQUAD))
		end)
	end)

	describe("the choice", function()
		it("chooseRaid: the best target whose need the raiders have; the goal", function()
			mex(800, 900, 700)
			local GOAL = {}
			assert.is_true(militarytm:chooseRaid(SQUAD, 100, 100, GOAL))
			assert.same(
				{ 900, 700, "mex", 800, "", 0, 162 },
				{ GOAL.x, GOAL.z, GOAL.raidKind, GOAL.raidId, GOAL.raidOrder, GOAL.builder, GOAL.need }
			)
			army(900, 700, 200) -- needs 253
			world.frame = world.frame + RAID_LOOK_FRAMES
			assert.is_false(militarytm:chooseRaid(SQUAD, 100, 100, {}))
		end)

		it("chooseRaid: the point of an open order with no target known, if the need is there", function()
			orders({ { kind = "raid", level = "normal", key = "cluster:5", x = 1000, z = 100 } })
			local GOAL = {}
			assert.is_true(militarytm:chooseRaid(SQUAD, 100, 100, GOAL))
			assert.same({ "order", 1000, 100, "cluster:5" }, { GOAL.raidKind, GOAL.x, GOAL.z, GOAL.raidOrder })
			world.unreachable["1000 100"] = true
			assert.is_false(militarytm:chooseRaid(SQUAD, 100, 100, {}))
		end)

		it("bestRaidTarget: not one the army of the enemy comes to before the raiders kill it", function()
			mex(800, 900, 700)
			world.units[800].health = 270 -- 1 s to kill
			local BLOB = army(900 - CIRCLE - 50, 700, 1)
			BLOB.speed = 100 -- 0.5 s away
			assert.is_nil((militarytm:bestRaidTarget(SQUAD, 100, 100, nil, 162, 54, 87, 270)))
			BLOB.speed = 10 -- 2 s at ARMY_SPEED
			BLOB.POS.x = 900 - CIRCLE - 200 -- 4 s
			world.frame = world.frame + RAID_LOOK_FRAMES
			assert.equal(800, militarytm:bestRaidTarget(SQUAD, 100, 100, nil, 162, 54, 87, 270).id)
		end)

		it("raidRoadOf: the length, and the elmos within the reach of the blobs that shoot", function()
			assert.same({ 800, 0 }, { militarytm:raidRoadOf(SQUAD, 100, 100, 900, 100) })
			army(500, 100, 10)
			world.frame = world.frame + RAID_LOOK_FRAMES -- the costs again
			local length, danger = militarytm:raidRoadOf(SQUAD, 100, 100, 900, 100)
			assert.same({ 800, true }, { length, danger > 0 })
		end)

		it("RaidCosts: the cells near a blob that shoots, made again every RAID_LOOK_FRAMES", function()
			local i = world.grid:RawPosToIndex(500, 100)
			assert.equal(0, militarytm:RaidCosts():Get(i))
			army(500, 100, 10)
			assert.equal(0, militarytm:RaidCosts():Get(i))
			world.frame = world.frame + RAID_LOOK_FRAMES
			assert.equal(60, militarytm:RaidCosts():Get(i))
		end)

		it("escorted: a builder that builds farther than ESCORT_DISTANCE; escortFor the closest with room", function()
			builder(700, BASE_X, BASE_Z + ESCORT_DISTANCE + 1, true)
			builder(701, BASE_X, BASE_Z + ESCORT_DISTANCE + 500, true)
			builder(702, BASE_X, BASE_Z + ESCORT_DISTANCE + 1, false)
			assert.same({ true, false }, { militarytm:escorted(700), militarytm:escorted(702) })
			assert.equal(700, militarytm:escortFor(SQUAD).id)
			militarytm.SQUADS[#militarytm.SQUADS + 1] =
				{ MISSION = MISSION, GOAL = { builder = 700 }, MEMBERS = { {}, {} }, force = 0 }
			assert.equal(2, militarytm:escortsOf(700))
			assert.equal(701, militarytm:escortFor(SQUAD).id)
			local GOAL = {}
			assert.is_true(militarytm:chooseEscort(SQUAD, 100, 100, GOAL))
			assert.same({ "escort", 701, 54 }, { GOAL.raidKind, GOAL.builder, GOAL.need })
		end)
	end)

	describe("the way", function()
		it("Go of an escort: GUARD the builder, never arrives, no timeout", function()
			builder(700, BASE_X, BASE_Z + ESCORT_DISTANCE + 1, true)
			SQUAD.GOAL = { builder = 700 }
			assert.is_true(MISSION.Go(militarytm, SQUAD))
			assert.same({ "guard", true, math.huge }, { SQUAD.phase, SQUAD.arrived, SQUAD.timeout })
			assert.equal(3, #M.ordersOf(CMD.GUARD))
		end)

		it("raidStart: gathers at its middle unit if one is farther than RAID_GATHER, else on the road", function()
			mex(800, 900, 700)
			militarytm:chooseRaid(SQUAD, 100, 100, SQUAD.GOAL)
			M.moveTo(list, 100, 401, 3, 3)
			militarytm.squadstm:rebuild(SQUAD)
			militarytm:raidStart(SQUAD)
			assert.same({ "gather", 100, 100 }, { SQUAD.phase, SQUAD.waitX, SQUAD.waitZ })
			M.moveTo(list, 100, 100)
			M.nextTurn()
			militarytm:raidStart(SQUAD)
			assert.equal("raid", SQUAD.phase)
		end)

		it("raidRoad: ATTACK at the end on a target in sight, else FIGHT there", function()
			mex(800, 900, 700)
			militarytm:chooseRaid(SQUAD, 100, 100, SQUAD.GOAL)
			militarytm:raidRoad(SQUAD)
			assert.same({ CMD.FIGHT }, world.orders[#world.orders].commands)
			world.enemyUnits[800] = { set = "los" }
			militarytm:raidRoad(SQUAD)
			local last = world.orders[#world.orders]
			assert.same({ { CMD.ATTACK }, 800 }, { last.commands, last.params[1][1] })
		end)

		it("queueRoad: MOVE from turn to turn, the last command at the end, one timeout", function()
			world.costPaths["900 700"] = { 500, 100 }
			militarytm:queueRoad(SQUAD, 900, 700, CMD.MOVE, 0)
			local last = world.orders[#world.orders]
			assert.same(
				{ { CMD.MOVE, CMD.MOVE }, { 0, CMD.OPT_SHIFT }, SQUAD.timeout },
				{ last.commands, last.options, last.timeout }
			)
			assert.equal(3, #world.orders)
		end)
	end)

	describe("surprise and exit", function()
		before_each(function()
			mex(800, 900, 700)
			militarytm:assign(SQUAD, MISSION)
			M.nextTurn()
		end)

		it("is the raid on the mex", function()
			assert.same({ "raid", 800 }, { SQUAD.MISSION.name, SQUAD.GOAL.raidId })
		end)

		it("raidCaught: an armed blob that comes toward it and reaches it before its target", function()
			local BLOB = army(100, 100 + CIRCLE + 400, 100)
			assert.is_false(militarytm:raidCaught(SQUAD, 100, 100))
			BLOB.VELOCITY = { x = 0, z = -100 } -- 4 s
			assert.is_true(militarytm:raidCaught(SQUAD, 100, 100))
			BLOB.VELOCITY.z = -30 -- 13.3 s; the target is 11.5 s away
			assert.is_false(militarytm:raidCaught(SQUAD, 100, 100))
			BLOB.POS.z = 100 + CIRCLE -- there already
			assert.is_true(militarytm:raidCaught(SQUAD, 100, 100))
		end)

		it("raidInTime: the kill before the army comes", function()
			assert.is_true(militarytm:raidInTime(SQUAD, 900, 700))
			army(900, 700, 5000)
			assert.is_false(militarytm:raidInTime(SQUAD, 900, 700)) -- the army is there
		end)

		it("raidExit: at the target, a surprise of towers it is in time for stays; else all leave, and home", function()
			M.moveTo(list, 900, 700)
			militarytm.squadstm:centre(SQUAD)
			assert.is_false(militarytm:raidExit(SQUAD, world.frame))
			local TOWER = M.newBlob(9, 900, 800, 300) -- 162 / 300: a surprise
			world.blobs.STATIC[1] = TOWER
			SQUAD.engaged = false
			assert.is_false(militarytm:raidExit(SQUAD, world.frame)) -- 0.37 s to kill the mex
			SQUAD.engaged = world.frame
			assert.is_true(militarytm:raidExit(SQUAD, world.frame)) -- the turn would retreat
			assert.same({ 2, "raid" }, { SQUAD.LOG.raid.stayed, SQUAD.MISSION.name })
			army(900, 800, 300) -- it comes before the mex is killed
			assert.is_true(militarytm:raidExit(SQUAD, world.frame))
			assert.same(
				{ world.frame + 900, 1, "retreating" },
				{ militarytm.FAILED.raid[800].till, militarytm.ENDED.left, SQUAD.state }
			)
		end)

		it("raidExit: an army there is never in time", function()
			M.moveTo(list, 900, 700)
			militarytm.squadstm:centre(SQUAD)
			army(900, 800, 300)
			assert.is_false(militarytm:raidInTime(SQUAD, 900, 700))
			assert.is_true(militarytm:raidExit(SQUAD, world.frame))
		end)

		it("raidLeave chains to another target when there is one", function()
			mex(801, 100, 700)
			world.frame = world.frame + RAID_LOOK_FRAMES
			militarytm:raidLeave(SQUAD, world.frame)
			assert.same({ "raid", 801 }, { SQUAD.MISSION.name, SQUAD.GOAL.raidId })
		end)

		it(
			"raidHome: retreating along the dearer road to RetreatPoint; with no safe place, to the rally point",
			function()
				militarytm:raidHome(SQUAD)
				assert.same(
					{ "retreating", "rally", SQUAD.rallyX, SQUAD.rallyZ },
					{ SQUAD.state, SQUAD.backKind, SQUAD.backX, SQUAD.backZ }
				)
				local last = world.orders[#world.orders]
				local n = #last.commands
				assert.same(
					{ CMD.MOVE, SQUAD.backX, SQUAD.backZ },
					{ last.commands[n], last.params[n][1], last.params[n][3] }
				)
			end
		)

		it("Started and Ended: the record and the line raid; raidKill counts what dies near it", function()
			world.env.DebugGM.BLACKBOX = true
			assert.same({ true, "mex", "800", "-", "raid", "armpw", 3 }, {
				SQUAD.LOG.raid.on,
				SQUAD.LOG.raid.kind,
				SQUAD.LOG.raid.target,
				SQUAD.LOG.raid.order,
				SQUAD.LOG.raid.mode,
				SQUAD.LOG.raid.def,
				SQUAD.LOG.raid.units,
			})
			militarytm:raidKill(world.DEFS[world.ids.armmex], SQUAD.centreX, SQUAD.centreZ)
			militarytm:raidKill(world.DEFS[world.ids.armpw], SQUAD.centreX, SQUAD.centreZ)
			militarytm:raidKill(world.DEFS[world.ids.armpw], 5000, 5000)
			assert.same({ 104, 50 }, { SQUAD.LOG.raid.killed, SQUAD.LOG.raid.eco })
			world.statics[800] = nil
			M.turn()
			assert.equal(
				1,
				#M.lines(
					" raid squad=%d+ target=800 kind=mex order=%- units=3 force=162 killed=104 eco=50 .* how=chain id=800 outcome=success$"
				)
			)
			assert.equal(1, militarytm.RAID_ENDS.over)
		end)

		it("Turn of an escort: over once its raiders could take a target, looked at every RAID_LOOK_FRAMES", function()
			builder(700, BASE_X, BASE_Z + ESCORT_DISTANCE + 1, true)
			world.statics[800] = nil
			militarytm:endMission(SQUAD, "over", world.frame)
			SQUAD.GOAL.builder, SQUAD.STATE.raid.look = 700, world.frame
			SQUAD.MISSION = MISSION
			assert.is_false(MISSION.Turn(militarytm, SQUAD, world.frame + RAID_LOOK_FRAMES - 1))
			mex(801, 900, 700)
			world.frame = world.frame + RAID_LOOK_FRAMES
			assert.is_true(MISSION.Turn(militarytm, SQUAD, world.frame))
		end)
	end)
end)
