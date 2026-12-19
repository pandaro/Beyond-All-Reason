---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_scout.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local SCOUT_REACH = 150
local SCOUT_AGE_MOST = 5400
local SCOUT_TIME = 300
local IMP_EMPTY = 0.5
local IMP_ENEMY = 3
local IMP_ENTRY = 2
local IMP_START = 1.5
local IMP_NEVER = 2
local SCOUT_LOOK_FRAMES = 60
local DANGER_HIT = 600
local DANGER_FRAMES = 450
local DANGER_GAP = 90
local DANGER_AHEAD = 1500
local SIGHT = 600 -- of armflea, the scout here: the reach of its aggression
local AGGRESS_FRAMES = 450
local AGGRESS_LEFT = 1800
local ROUTE_COST = 60
local FLEA_PER_FRAME = 132 / 30 -- elmos a frame of armflea

describe("SGO military_scout", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, MISSION, cell ---@type table, table, table, function
	local scout ---@type table an armflea at 100, 100

	-- an enemy of the ground in sight at x, z
	local function enemy(id, name, x, z, category)
		SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		local UNIT = world.DEFS[world.ids[name]]
		UNIT.category = category or UNIT.category
		local ENEMY = { id = id, set = "los", UNIT = UNIT }
		world.enemies[#world.enemies + 1], world.enemyUnits[id] = ENEMY, ENEMY
		return ENEMY
	end

	-- a building of the enemy seen at x, z
	local function building(id, name, x, z, category)
		SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		local UNIT = world.DEFS[world.ids[name]]
		UNIT.category = category
		world.statics[id] = { id = id, UNIT = UNIT, POS = { x = x, z = z }, INDEX = world.grid:RawPosToIndex(x, z) }
	end

	-- the cell scout picks now, as the turn does
	local function pick()
		militarytm:pickCell(scout, scout:Position())
		return scout.targetCell
	end

	-- one enemy team, its commander and lab seen as given
	local function sighted(commander, lab)
		world.ai.enemyam.ENEMY_LIST = { SgoTeam.ENEMY_TEAM }
		world.ai.enemyam.Sighted = function()
			return commander, lab
		end
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm, cell = M.world, M.militarytm, M.cell
		MISSION = militarytm.MISSIONS.scout
		world.frame = 6000 -- the ages of 100 are not never seen
		scout = M.unit("armflea", 100, 100)
	end)

	describe("the mission", function()
		it("Accepts the scouts only; Need none; Choose is pickCell", function()
			assert.same(
				{ true, false, false },
				{ MISSION.Accepts(scout), MISSION.Accepts(M.unit("armpw")), MISSION.Accepts(nil) }
			)
			assert.same({ scout }, militarytm.SCOUTS)
			assert.equal(0, MISSION.Need())
			world.ages[cell(3, 2)] = 5000
			assert.is_true(MISSION.Choose(militarytm, scout, 100, 100))
			assert.equal(cell(3, 2), scout.targetCell)
		end)

		it("Over: arrived within SCOUT_REACH, or past its timeout", function()
			scout.targetX, scout.targetZ, scout.timeout = 640, 384, 7000
			assert.same({ true, true }, { MISSION.Over(militarytm, scout, 640 + SCOUT_REACH, 384, 6000) })
			assert.same({ false, false }, { MISSION.Over(militarytm, scout, 640 + SCOUT_REACH + 1, 384, 7000) })
			assert.same({ true, false }, { MISSION.Over(militarytm, scout, 640 + SCOUT_REACH + 1, 384, 7001) })
		end)

		it("does not pick again the cell where it arrived, before the sweep of ScoutedAM sees it", function()
			world.ages[cell(3, 2)], world.ages[cell(2, 2)] = 5000, 4000
			assert.equal(cell(3, 2), pick())
			world.units[scout.id].x, world.units[scout.id].z = 640, 384
			world.frame = world.frame + 30
			militarytm:turnScouts(world.frame)
			assert.same({ 1, world.frame }, { militarytm.SCOUT_ENDS.arrived, militarytm.ARRIVED[cell(3, 2)] })
			assert.equal(cell(2, 2), scout.targetCell) -- the age of cell(3, 2) for ScoutedAM is still 5000
		end)

		it("addScout: alone, a squad of one of its metal; armed if it hits the ground", function()
			assert.same(
				{ 21, { scout }, true, false, false, 0 },
				{ scout.SOLO.force, scout.SOLO.MEMBERS, scout.armed, scout.radarPlane, scout.aggress, scout.routeCount }
			)
			assert.same({ -DANGER_GAP, false }, { scout.dangerFrame, scout.TRIP.on })
		end)

		it("removeScout: its death counted, its trip and cell left", function()
			world.ages[cell(3, 2)] = 5000
			pick()
			scout:OwnerDead()
			assert.same({ { world.frame }, 1, {}, {} }, {
				militarytm.SCOUT_DEATHS,
				militarytm.SCOUT_ENDS.dead,
				militarytm.SCOUTS,
				militarytm.CLAIMED,
			})
		end)
	end)

	describe("the values of the cells", function()
		it("scoutValues: 1, IMP_EMPTY on the border, times IMP_ENTRY where the enemy comes from", function()
			militarytm:scoutValues(world.frame)
			local IMP = militarytm.SCOUT_IMP
			assert.same(
				{ 1, 1, IMP_EMPTY, IMP_EMPTY },
				{ IMP[cell(2, 2)], IMP[cell(3, 2)], IMP[cell(1, 1)], IMP[cell(4, 3)] }
			)
			world.ai.staticam.Entries = function()
				return { cell(2, 2), cell(1, 1) }
			end
			militarytm:scoutValues(world.frame + SCOUT_LOOK_FRAMES - 1)
			assert.equal(1, IMP[cell(2, 2)]) -- not before SCOUT_LOOK_FRAMES
			militarytm:scoutValues(world.frame + SCOUT_LOOK_FRAMES)
			assert.same({ IMP_ENTRY, IMP_EMPTY * IMP_ENTRY }, { IMP[cell(2, 2)], IMP[cell(1, 1)] })
		end)

		it(
			"scoutValues: IMP_EMPTY on the water; IMP_ENEMY in a zone with a building of the enemy, border or not",
			function()
				world.ai.mapgm.TERRAIN.DEPTH.Get = function(_, i)
					return i == cell(2, 2) and 5 or 0
				end
				SgoTeam.zones(world, { { x = 896, z = 640 }, { x = 256, z = 256 } }, {}, function(x)
					return x > 768 and 1 or 2
				end)
				building(950, "armmex", 896, 640, "mex")
				militarytm:scoutValues(world.frame)
				local IMP = militarytm.SCOUT_IMP
				assert.same(
					{ IMP_EMPTY, 1, IMP_ENEMY, IMP_ENEMY },
					{ IMP[cell(2, 2)], IMP[cell(3, 2)], IMP[cell(4, 3)], IMP[cell(4, 2)] }
				)
				assert.same({ [1] = true }, militarytm.ENEMY_ZONES)
				world.statics[950] = nil
				militarytm:scoutValues(world.frame + SCOUT_LOOK_FRAMES)
				assert.same({ {}, IMP_EMPTY }, { militarytm.ENEMY_ZONES, IMP[cell(4, 3)] })
			end
		)

		it("startValues: times 1 + IMP_START for each of the commander and lab not seen, of a team alive", function()
			world.ai.enemyam.STARTS, world.ai.enemyam.DEAD = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }, {}
			sighted(false, false)
			local IMP = { 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }
			militarytm:startValues(world.grid, IMP)
			assert.equal(1 + 2 * IMP_START, IMP[cell(4, 3)])
			sighted(nil, false) -- a commander nil stops the count: nothing missing
			IMP[cell(4, 3)] = 1
			militarytm:startValues(world.grid, IMP)
			assert.equal(1, IMP[cell(4, 3)])
			sighted(false, false)
			world.ai.enemyam.DEAD[SgoTeam.ENEMY_TEAM] = true
			militarytm:startValues(world.grid, IMP)
			assert.equal(1, IMP[cell(4, 3)])
		end)

		it("startValues: nothing without the starts or Sighted", function()
			local IMP = { 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }
			world.ai.enemyam.STARTS = nil
			sighted(false, false)
			militarytm:startValues(world.grid, IMP)
			world.ai.enemyam.STARTS, world.ai.enemyam.DEAD = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }, {}
			world.ai.enemyam.Sighted = nil
			militarytm:startValues(world.grid, IMP)
			assert.same({ 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }, IMP)
		end)
	end)

	describe("the pick", function()
		it(
			"scoutTop: the age (SCOUT_AGE_MOST at most) over the time to get there and SCOUT_TIME, the best first",
			function()
				world.ages[cell(3, 2)] = 5500
				world.ages[cell(2, 2)] = 3000
				local count = militarytm:scoutTop(scout, 100, 100, world.frame)
				assert.equal(6, count) -- SCOUT_CHOICES of the 12
				local far = math.sqrt((640 - 100) ^ 2 + (384 - 100) ^ 2)
				assert.same({ cell(3, 2), cell(2, 2) }, { militarytm.SCOUT_TOP[1], militarytm.SCOUT_TOP[2] })
				assert.near(SCOUT_AGE_MOST / (far / FLEA_PER_FRAME + SCOUT_TIME), militarytm.SCOUT_TOP_SCORE[1], 1e-9)
				assert.equal(SCOUT_AGE_MOST, militarytm.SCOUT_TOP_VALUE[1])
			end
		)

		it("scoutTop: IMP_NEVER for a cell never seen; none claimed, with threat, in a danger, or of age 0", function()
			world.ages[cell(3, 2)] = 3000
			world.ages[cell(4, 3)] = world.frame -- never seen
			militarytm:scoutTop(scout, 100, 100, world.frame)
			assert.same(
				{ cell(4, 3), IMP_NEVER * SCOUT_AGE_MOST },
				{ militarytm.SCOUT_TOP[1], militarytm.SCOUT_TOP_VALUE[1] }
			)
			militarytm.CLAIMED[cell(4, 3)] = 999
			world.threat[cell(3, 2)] = 1
			militarytm:addDanger(384, 384, 10, world.frame)
			for i = 1, 12 do
				world.ages[i] = world.ages[i] or 0
			end
			world.ages[cell(1, 2)] = 100
			assert.equal(1, militarytm:scoutTop(scout, 100, 100, world.frame))
			assert.equal(cell(1, 2), militarytm.SCOUT_TOP[1])
		end)

		it("pickCell: the first of the top that it reaches; claimed, the trip on, the road in its queue", function()
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(2, 2)] = 4000
			world.unreachable["640 384"] = true
			assert.equal(cell(2, 2), pick())
			assert.same({ 384, 384, scout.id }, { scout.targetX, scout.targetZ, militarytm.CLAIMED[cell(2, 2)] })
			local TRIP = scout.TRIP
			assert.same({ true, world.frame, cell(2, 2), 4000 }, { TRIP.on, TRIP.frame, TRIP.cell, TRIP.value })
			local order = world.orders[#world.orders]
			assert.same(
				{ scout.id, CMD.MOVE, 384, 384 },
				{ order.unit, order.commands[1], order.params[1][1], order.params[1][3] }
			)
		end)

		it("pickCell: none when no cell is worth it; its cell is free again", function()
			world.ages[cell(3, 2)] = 5000
			pick()
			for i = 1, 12 do
				world.ages[i] = 0
			end
			assert.is_false(militarytm:pickCell(scout, 100, 100))
			assert.same({ nil, {} }, { scout.targetCell, militarytm.CLAIMED })
		end)

		it("lineSafe: the straight line has no threat and no danger, every LINE_STEP", function()
			local UNIT = { mtype = "air" }
			assert.is_true(militarytm:lineSafe(UNIT, 100, 100, 900, 100, world.frame))
			world.threat[cell(3, 1)] = 1
			assert.is_false(militarytm:lineSafe(UNIT, 100, 100, 900, 100, world.frame))
			world.threat[cell(3, 1)] = nil
			militarytm:addDanger(500, 100, 50, world.frame)
			assert.is_false(militarytm:lineSafe(UNIT, 100, 100, 900, 100, world.frame))
			assert.is_true(militarytm:lineSafe(UNIT, 100, 300, 900, 300, world.frame))
		end)

		it("ScoutCosts: ROUTE_COST in the dangers; again when a danger is added or after SCOUT_LOOK_FRAMES", function()
			local frame = world.frame
			assert.equal(0, militarytm:ScoutCosts(frame):Get(cell(3, 2)))
			militarytm.DANGERS[1] = { x = 640, z = 384, reach = 10, frame = frame }
			assert.equal(ROUTE_COST, militarytm:ScoutCosts(frame):Get(cell(3, 2)))
			militarytm.DANGERS[1].x = 128
			assert.equal(ROUTE_COST, militarytm:ScoutCosts(frame + SCOUT_LOOK_FRAMES - 1):Get(cell(3, 2)))
			assert.equal(0, militarytm:ScoutCosts(frame + SCOUT_LOOK_FRAMES):Get(cell(3, 2)))
		end)
	end)

	describe("the danger", function()
		it("inDanger: within its reach; forgotten after DANGER_FRAMES", function()
			local frame = world.frame
			militarytm:addDanger(500, 500, 100, frame)
			assert.same({ true, false }, { militarytm:inDanger(500, 600, frame), militarytm:inDanger(500, 601, frame) })
			assert.is_true(militarytm:inDanger(500, 500, frame + DANGER_FRAMES))
			assert.is_false(militarytm:inDanger(500, 500, frame + DANGER_FRAMES + 1))
			assert.same({}, militarytm.DANGERS)
		end)

		it("knownDanger: a danger there when the scout picked its cell", function()
			scout.TRIP.frame = 100
			militarytm:addDanger(500, 500, 100, 100)
			assert.same(
				{ true, false },
				{ militarytm:knownDanger(scout, 500, 550), militarytm:knownDanger(scout, 500, 601) }
			)
			militarytm.DANGERS[1].frame = 101
			assert.is_false(militarytm:knownDanger(scout, 500, 550))
		end)

		it("onRoad: within reach of the scout, or of the next DANGER_AHEAD of its road while it goes", function()
			assert.is_true(militarytm:onRoad(scout, 100, 200, 100))
			assert.is_false(militarytm:onRoad(scout, 1000, 150, 100)) -- no cell to go to
			scout.targetCell, scout.ROUTE, scout.routeCount = 1, { 100, 100, 3100, 100 }, 2
			assert.equal(2, militarytm:routeStep(scout, 100, 100))
			assert.is_true(militarytm:onRoad(scout, 1000, 150, 100))
			assert.is_true(militarytm:onRoad(scout, 100 + DANGER_AHEAD + 100, 100, 100))
			assert.is_false(militarytm:onRoad(scout, 100 + DANGER_AHEAD + 101, 100, 100))
			world.units[scout.id] = nil
			assert.is_false(militarytm:onRoad(scout, 100, 100, 100))
		end)

		it("ScoutSeen: one danger for an enemy that hits it, on its road; not for one unarmed", function()
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(1, 3)] = 4000
			pick()
			local UNARMED = { THREAT = { G = 0 }, RANGE = { G = 0 } }
			militarytm:ScoutSeen(UNARMED, 300, 200, world.frame)
			assert.same({}, militarytm.DANGERS)
			local ARMED = { THREAT = { G = 10 }, RANGE = { G = 100 } }
			militarytm:ScoutSeen(ARMED, 640, 384, world.frame)
			assert.same({ { x = 640, z = 384, reach = 300, frame = world.frame } }, militarytm.DANGERS)
			assert.same({ cell(1, 3), 1 }, { scout.targetCell, militarytm.SCOUT_ENDS.danger })
			militarytm:ScoutSeen(ARMED, 640, 384, world.frame) -- known when it picked again
			assert.equal(1, #militarytm.DANGERS)
		end)

		it("ScoutHit: a danger of DANGER_HIT where the attacker is, picks again, once every DANGER_GAP", function()
			world.ages[cell(3, 2)] = 5000
			pick()
			SgoTeam.place(world, 950, "armpw", 1, 700, 500, SgoTeam.ENEMY_TEAM)
			militarytm:ScoutHit(scout, SgoTeam.engineUnit(world, 950))
			assert.same({ x = 700, z = 500, reach = DANGER_HIT, frame = world.frame }, militarytm.DANGERS[1])
			assert.same({ 1, world.frame }, { militarytm.SCOUT_ENDS.hit, scout.dangerFrame })
			militarytm:ScoutHit(scout, nil) -- where the scout is
			assert.same(
				{ 100, 100, 1 },
				{ militarytm.DANGERS[2].x, militarytm.DANGERS[2].z, militarytm.SCOUT_ENDS.hit }
			)
			world.frame = world.frame + DANGER_GAP
			world.ages[cell(4, 3)] = 5000
			pick()
			militarytm:ScoutHit(scout, nil)
			assert.equal(2, militarytm.SCOUT_ENDS.hit)
			world.units[scout.id] = nil
			militarytm:ScoutHit(scout, nil)
			assert.equal(3, #militarytm.DANGERS)
		end)

		it("scoutDanger: a radar plane looks at its point again, one on the trip of a push goes on", function()
			scout.radarPlane, scout.radarLook = true, 50
			militarytm:scoutDanger(scout, world.frame, "hit")
			assert.equal(0, scout.radarLook)
			scout.radarPlane, scout.pushTrip = false, true
			militarytm:scoutDanger(scout, world.frame, "hit")
			assert.equal(-DANGER_GAP, scout.dangerFrame)
		end)
	end)

	describe("the aggression", function()
		it("preyFor: a prey within the sight of the scout times 1 + push, the prey before the closest", function()
			enemy(900, "armpw", 300, 100, "raider")
			enemy(901, "armck", 600, 100, "con")
			assert.is_true(militarytm:preyFor(scout, 100, 100, world.frame))
			assert.equal(901, scout.aggress)
			militarytm:endAggress(scout, "killed", world.frame)
			world.enemies[2] = nil
			assert.is_true(militarytm:preyFor(scout, 100, 100, world.frame))
			assert.equal(900, scout.aggress)
			militarytm:endAggress(scout, "killed", world.frame)
			world.units[900].x = 100 + SIGHT + 1
			assert.is_false(militarytm:preyFor(scout, 100, 100, world.frame))
			militarytm.scoutPush = 1
			assert.is_true(militarytm:preyFor(scout, 100, 100, world.frame))
			militarytm.scoutPush = 0
			scout.UNIT = setmetatable({ sightDistance = SIGHT + 10 }, { __index = scout.UNIT }) -- a scout that sees farther
			assert.is_true(militarytm:preyFor(scout, 100, 100, world.frame))
		end)

		it("preyFor: not a plane, an object, one out of sight, nor one given up lately", function()
			local ENEMY = enemy(900, "armck", 300, 100, "con")
			for _, CHANGE in ipairs({
				{ "set", "radar" },
				{ "UNIT", { category = "object" } },
				{ "UNIT", { mtype = "air" } },
			}) do
				local key, value = CHANGE[1], CHANGE[2]
				local before = ENEMY[key]
				ENEMY[key] = value
				assert.is_false(militarytm:preyFor(scout, 100, 100, world.frame), key)
				ENEMY[key] = before
			end
			militarytm:Fail("aggress", 900, world.frame - AGGRESS_LEFT + 1, AGGRESS_LEFT)
			assert.is_false(militarytm:preyFor(scout, 100, 100, world.frame))
			assert.is_true(militarytm:preyFor(scout, 100, 100, world.frame + 1))
		end)

		it("preyFor: a building of the economy alive, the closest of the prey", function()
			building(950, "armmex", 500, 100, "mex")
			building(951, "armsolar", 300, 100, "solar")
			building(952, "armllt", 200, 100, "turret")
			enemy(900, "armck", 400, 100, "con")
			assert.is_true(militarytm:preyFor(scout, 100, 100, world.frame))
			assert.same({ 951, "armsolar" }, { scout.aggress, scout.TRIP.prey })
		end)

		it("aggress: its trip ends, its cell is free, ATTACK with the timeout AGGRESS_FRAMES", function()
			world.ages[cell(3, 2)] = 5000
			pick()
			enemy(901, "armck", 600, 100, "con")
			militarytm:aggress(scout, 901, world.frame)
			assert.same(
				{ 901, world.frame + AGGRESS_FRAMES, world.frame },
				{ scout.aggress, scout.aggressTimeout, scout.aggressLook }
			)
			assert.same({ 1, nil, {} }, { militarytm.SCOUT_ENDS.aggress, scout.targetCell, militarytm.CLAIMED })
			local order = world.orders[#world.orders]
			assert.same(
				{ CMD.ATTACK, 901, "1-1", scout.aggressTimeout },
				{ order.commands[1], order.params[1][1], order.method, order.timeout }
			)
		end)

		it("turnAggress: killed, gone from sight, timeout, weak at a look; endAggress keeps the prey left", function()
			world.env.DebugGM.BLACKBOX = true
			local ENEMY = enemy(901, "armck", 600, 100, "con")
			local frame = world.frame
			militarytm:aggress(scout, 901, frame)
			militarytm:turnAggress(scout, frame + 1)
			assert.equal(901, scout.aggress)
			ENEMY.set = "radar"
			militarytm:turnAggress(scout, frame + 1)
			assert.same(
				{ false, 1, frame + 1 + AGGRESS_LEFT },
				{ scout.aggress, militarytm.AGGRESS_ENDS.gone, militarytm.FAILED.aggress[901].till }
			)
			ENEMY.set = "los"
			militarytm:aggress(scout, 901, frame)
			militarytm:turnAggress(scout, frame + AGGRESS_FRAMES)
			assert.equal(1, militarytm.AGGRESS_ENDS.timeout)
			militarytm:aggress(scout, 901, frame)
			world.blobs.G[1] = M.newBlob(1, 600, 100, 200)
			militarytm:turnAggress(scout, frame + SCOUT_LOOK_FRAMES - 1)
			assert.equal(901, scout.aggress)
			militarytm:turnAggress(scout, frame + SCOUT_LOOK_FRAMES)
			assert.equal(1, militarytm.AGGRESS_ENDS.weak)
			militarytm:aggress(scout, 901, frame)
			world.units[901] = nil
			militarytm.FAILED.aggress = {}
			militarytm:turnAggress(scout, frame + 1)
			assert.same({ 1, nil }, { militarytm.AGGRESS_ENDS.killed, militarytm.FAILED.aggress[901] })
			assert.equal(
				1,
				#M.lines(" scout scout=%d+ def=armflea kind=aggress prey=armck frames=1 how=killed push=0.00$")
			)
		end)
	end)

	describe("how many scouts", function()
		it("areaSeen: from the base centre (none only without a start); 0 without; of a bot without scouts", function()
			world.seen = 0.3
			world.ai.buildingstm.BaseCentre = function() end
			assert.equal(0, militarytm:areaSeen())
			world.ai.buildingstm.BaseCentre = function()
				return 300, 300
			end
			assert.equal(0.3, militarytm:areaSeen())
			assert.equal(scout.UNIT, militarytm.safeUnit)
			militarytm.SCOUTS = {}
			world.seen = 0.6
			assert.equal(0.6, militarytm:areaSeen())
		end)

		it(
			"enemiesSighted: the commanders and labs seen over two a team alive; 1 without teams, 0 without Sighted",
			function()
				assert.equal(0, militarytm:enemiesSighted())
				sighted(true, false)
				assert.equal(0.5, militarytm:enemiesSighted())
				world.ai.enemyam.DEAD = { [SgoTeam.ENEMY_TEAM] = true }
				assert.equal(1, militarytm:enemiesSighted())
			end
		)

		it(
			"ScoutWant: SCOUTS_BASE + SCOUTS_PUSH while nothing is known, again every SCOUT_LOOK_FRAMES; Known",
			function()
				sighted(false, false)
				world.seen = 0
				militarytm.scoutWantFrame = -math.huge
				assert.equal(3 + 4, militarytm:ScoutWant())
				assert.same({ 0, 1 }, { militarytm:Known(), militarytm.scoutPush })
				sighted(true, true)
				world.seen = 1
				assert.equal(3 + 4, militarytm:ScoutWant())
				world.frame = world.frame + SCOUT_LOOK_FRAMES
				assert.equal(3, militarytm:ScoutWant())
				assert.equal(1, militarytm:Known())
			end
		)
	end)

	describe("the scout with the attack", function()
		local SQUAD = {} ---@type table a squad of attack of 3 armpw at 100, 100
		local FAR ---@type table another armflea, at 2000, 1000

		before_each(function()
			FAR = M.unit("armflea", 2000, 1000)
			local list = M.army(3)
			SQUAD = M.squadOf(list[1])
			SQUAD.state, SQUAD.MISSION = "active", militarytm.MISSIONS.attack
			SQUAD.centreX, SQUAD.centreZ = 100, 100
		end)

		it("is the closest scout of the ground, one for the squad that goes, that guards a unit of it", function()
			militarytm:scoutsWithAttacks(world.frame)
			assert.same({ scout, SQUAD, false }, { SQUAD.scout, scout.withSquad, FAR.withSquad })
			assert.equal(SQUAD, scout.guarding.squad)
			assert.equal(1, #M.ordersOf(CMD.GUARD))
			militarytm:scoutsWithAttacks(world.frame + 30)
			assert.same({ scout, false }, { SQUAD.scout, FAR.withSquad })
			assert.equal(1, #M.ordersOf(CMD.GUARD))
		end)

		it("is none without a scout: the squad goes the same", function()
			militarytm.SCOUTS = {}
			militarytm:scoutsWithAttacks(world.frame)
			assert.same({ false, "attack" }, { SQUAD.scout, SQUAD.MISSION.name })
		end)

		it("is another when it died, and scouts again when the attack is over", function()
			militarytm:scoutsWithAttacks(world.frame)
			militarytm:removeScout(scout)
			assert.is_false(SQUAD.scout)
			militarytm:scoutsWithAttacks(world.frame)
			assert.same({ FAR, SQUAD }, { SQUAD.scout, FAR.withSquad })
			SQUAD.MISSION = false
			militarytm:scoutsWithAttacks(world.frame)
			assert.same({ false, false }, { SQUAD.scout, FAR.withSquad })
		end)

		it("picks no cell and gives no order of its own while it goes with the squad", function()
			world.ages[cell(3, 2)] = 5000
			militarytm:turnScouts(world.frame)
			assert.equal(scout, SQUAD.scout)
			assert.is_nil(scout.targetCell)
			militarytm:scoutDanger(scout, world.frame, "hit")
			assert.same({ SQUAD, nil }, { scout.withSquad, scout.targetCell })
		end)
	end)

	describe("the record", function()
		it("endScoutTrip: once a trip, its line; ScoutEndsText of the trips and of the attacks", function()
			world.env.DebugGM.BLACKBOX = true
			world.ages[cell(3, 2)] = 5000
			pick()
			militarytm:endScoutTrip(scout, "timeout", world.frame + 30)
			militarytm:endScoutTrip(scout, "timeout", world.frame + 30)
			assert.equal(
				1,
				#M.lines(
					" scout scout=%d+ def=armflea kind=cell cell=%d+ x=640 z=384 value=5000 road=%d+ frames=30 how=timeout push=%d.%d%d$"
				)
			)
			militarytm.AGGRESS_ENDS.weak = 2
			assert.equal(
				"arrived:0,danger:0,hit:0,timeout:1,aggress:0,dead:0,push:0,hunt:0;killed:0,gone:0,timeout:0,danger:0,hit:0,dead:0,weak:2,push:0,hunt:0",
				militarytm:ScoutEndsText()
			)
		end)

		it("knowLine: what we know, the scouts, the radars and the part of the map they cover", function()
			world.env.DebugGM.BLACKBOX = true
			-- a radar of the register, of 2000 elmos, out of the map to the west: it reaches the first column (3 cells of 12)
			SgoTeam.place(world, 600, "armrad", 1, -1700, 128)
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM } -- the radars of the alliance (order 43)
			militarytm:knowLine(world.frame)
			assert.equal(
				1,
				#M.lines(
					" know area=.* scouts=1 loss=0.00 dangers=0 radars=1 radar_cover=0.250 radar_gaps=0 arrived:0,"
				)
			)
			world.DEFS[world.ids.armrad].radarDistance = 600 -- too short to be a radar of the cover
			militarytm:knowLine(world.frame)
			assert.equal(1, #M.lines(" know .* radars=0 radar_cover=0.000 radar_gaps=0 "))
		end)
	end)
end)
