---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of scout_tm.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local SCOUT_REACH = 150
local MEAN_AGE = 4000 -- of the cells (world.meanAge)
local SCOUT_TIME = 300
local IMP_EMPTY = 0.5
local IMP_ENEMY = 3
local IMP_ENTRY = 2
local IMP_START = 1.5
local IMP_NEVER = 2
local SCOUT_LOOK_FRAMES = 60
local DANGER_HIT = 600
local HUNT = 15 -- the period of ScoutTM:Alarms
local DANGER_AHEAD = 1500
local SIGHT = 600 -- of armflea, the scout here: the reach of its aggression
local ROUTE_COST = 60
local ALLIED = SgoTeam.TEAM + 1 -- another team of the alliance
local FLEA_PER_FRAME = 132 / 30 -- elmos a frame of armflea

describe("SGO scout_tm", function()
	local M ---@type table the military world of SgoTeam
	local world, scouttm, cell ---@type table, table, function
	local scout ---@type table an armflea at 100, 100

	-- an enemy of the ground in sight at x, z
	local function enemy(id, name, x, z, category)
		SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		local UNIT = world.DEFS[world.ids[name]]
		UNIT.category = category or UNIT.category
		local ENEMY = { id = id, set = "los", UNIT = UNIT, x = x, z = z }
		world.enemies[#world.enemies + 1], world.enemyUnits[id] = ENEMY, ENEMY
		return ENEMY
	end

	-- the same enemy with this range on the ground
	local function ranged(ENEMY, range)
		ENEMY.UNIT = setmetatable({ RANGE = { G = range } }, { __index = ENEMY.UNIT })
	end

	-- a building of the enemy seen at x, z
	local function building(id, name, x, z, category)
		SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		local UNIT = world.DEFS[world.ids[name]]
		UNIT.category = category
		world.statics[id] = { id = id, UNIT = UNIT, POS = { x = x, z = z }, INDEX = world.grid:RawPosToIndex(x, z) }
	end

	-- a danger that scout met, of an enemy of its own that nobody knows any more
	local function danger(x, z, reach)
		scouttm:addDanger(scout, 5000 + #scouttm.DANGERS, x, z, reach, world.frame)
	end

	-- of a danger: the enemy, the last scout that met it, the circle, when it was new
	local function dangerOf(DANGER)
		return { DANGER.id, DANGER.scout, DANGER.x, DANGER.z, DANGER.reach, DANGER.frame }
	end

	-- the cell scout picks now, as the turn does
	local function pick()
		scouttm:pickCell(scout, scout:Position())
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
		world, scouttm, cell = M.world, M.scouttm, M.cell
		world.frame = 6000 -- the ages of 100 are not never seen
		scout = M.unit("armflea", 100, 100)
	end)

	describe("the trips", function()
		it("the role: the scouts only; it picks the best cell", function()
			local ScoutB = world.env.ScoutB
			assert.same({ true, false }, { scout:is_a(ScoutB), M.unit("armpw"):is_a(ScoutB) })
			assert.same({ scout }, scouttm.SCOUTS)
			world.ages[cell(3, 2)] = 5000
			assert.is_true(scouttm:pickCell(scout, 100, 100))
			assert.equal(cell(3, 2), scout.targetCell)
		end)

		it("Over: arrived within SCOUT_REACH, or past its timeout", function()
			scout.targetX, scout.targetZ, scout.timeout = 640, 384, 7000
			assert.same({ true, true }, { scouttm.TripOver(scout, 640 + SCOUT_REACH, 384, 6000) })
			assert.same({ false, false }, { scouttm.TripOver(scout, 640 + SCOUT_REACH + 1, 384, 7000) })
			assert.same({ true, false }, { scouttm.TripOver(scout, 640 + SCOUT_REACH + 1, 384, 7001) })
		end)

		it("does not pick again the cell where it arrived, before the sweep of ScoutedAM sees it", function()
			world.ages[cell(3, 2)], world.ages[cell(2, 2)] = 5000, 4000
			assert.equal(cell(3, 2), pick())
			world.units[scout.id].x, world.units[scout.id].z = 640, 384
			world.frame = world.frame + 30
			scouttm:turnScouts(world.frame)
			assert.same({ 1, world.frame }, { scouttm.SCOUT_ENDS.arrived, world.ai.scoutedam.ARRIVED[cell(3, 2)] })
			assert.equal(cell(2, 2), scout.targetCell) -- the age of cell(3, 2) for ScoutedAM is still 5000
		end)

		it("addScout: armed if it hits the ground", function()
			assert.same({ true, false, false, 0 }, { scout.armed, scout.radarPlane, scout.aggress, scout.routeCount })
			assert.same({ nil, false }, { scout.alarm, scout.TRIP.on })
		end)

		it("removeScout: its death counted, its trip and cell left", function()
			world.ages[cell(3, 2)] = 5000
			pick()
			scout:OwnerDead()
			assert.same({ { world.frame }, 1, {}, {} }, {
				scouttm.SCOUT_DEATHS,
				scouttm.SCOUT_ENDS.dead,
				scouttm.SCOUTS,
				world.ai.signalsam.SCOUT_CELLS,
			})
		end)
	end)

	describe("the values of the cells", function()
		it("scoutValues: 1, IMP_EMPTY on the border, times IMP_ENTRY where the enemy comes from", function()
			scouttm:scoutValues(world.frame)
			local IMP = scouttm.SCOUT_IMP
			assert.same(
				{ 1, 1, IMP_EMPTY, IMP_EMPTY },
				{ IMP[cell(2, 2)], IMP[cell(3, 2)], IMP[cell(1, 1)], IMP[cell(4, 3)] }
			)
			world.ai.staticam.Entries = function()
				return { cell(2, 2), cell(1, 1) }
			end
			scouttm:scoutValues(world.frame + SCOUT_LOOK_FRAMES - 1)
			assert.equal(1, IMP[cell(2, 2)]) -- not before SCOUT_LOOK_FRAMES
			scouttm:scoutValues(world.frame + SCOUT_LOOK_FRAMES)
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
				scouttm:scoutValues(world.frame)
				local IMP = scouttm.SCOUT_IMP
				assert.same(
					{ IMP_EMPTY, 1, IMP_ENEMY, IMP_ENEMY },
					{ IMP[cell(2, 2)], IMP[cell(3, 2)], IMP[cell(4, 3)], IMP[cell(4, 2)] }
				)
				assert.same({ [1] = true }, scouttm.ENEMY_ZONES)
				world.statics[950] = nil
				scouttm:scoutValues(world.frame + SCOUT_LOOK_FRAMES)
				assert.same({ {}, IMP_EMPTY }, { scouttm.ENEMY_ZONES, IMP[cell(4, 3)] })
			end
		)

		it("startValues: times 1 + IMP_START for each of the commander and lab not seen, of a team alive", function()
			world.ai.enemyam.STARTS, world.ai.enemyam.DEAD = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }, {}
			sighted(false, false)
			local IMP = { 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }
			scouttm:startValues(world.grid, IMP)
			assert.equal(1 + 2 * IMP_START, IMP[cell(4, 3)])
			sighted(nil, false) -- a commander nil stops the count: nothing missing
			IMP[cell(4, 3)] = 1
			scouttm:startValues(world.grid, IMP)
			assert.equal(1, IMP[cell(4, 3)])
			sighted(false, false)
			world.ai.enemyam.DEAD[SgoTeam.ENEMY_TEAM] = true
			scouttm:startValues(world.grid, IMP)
			assert.equal(1, IMP[cell(4, 3)])
		end)

		it("startValues: nothing without the starts", function()
			local IMP = { 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }
			world.ai.enemyam.STARTS = {}
			sighted(false, false)
			scouttm:startValues(world.grid, IMP)
			assert.same({ 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }, IMP)
		end)
	end)

	describe("the pick", function()
		it(
			"scoutTop: the age (the mean age of the cells at most) over the time to get there and SCOUT_TIME, the best first",
			function()
				world.meanAge = MEAN_AGE
				world.ages[cell(3, 2)] = 5500
				world.ages[cell(2, 2)] = 3000
				local count = scouttm:scoutTop(scout, 100, 100, world.frame)
				assert.equal(6, count) -- SCOUT_CHOICES of the 12
				local far = math.sqrt((640 - 100) ^ 2 + (384 - 100) ^ 2)
				assert.same({ cell(3, 2), cell(2, 2) }, { scouttm.SCOUT_TOP[1], scouttm.SCOUT_TOP[2] })
				assert.near(MEAN_AGE / (far / FLEA_PER_FRAME + SCOUT_TIME), scouttm.SCOUT_TOP_SCORE[1], 1e-9)
				assert.equal(MEAN_AGE, scouttm.SCOUT_TOP_VALUE[1])
			end
		)

		it("scoutTop: IMP_NEVER for a cell never seen; none taken, with threat, in a danger, or of age 0", function()
			world.meanAge = MEAN_AGE
			world.ages[cell(3, 2)] = 3000
			world.ages[cell(4, 3)] = world.frame -- never seen
			scouttm:scoutTop(scout, 100, 100, world.frame)
			assert.same({ cell(4, 3), IMP_NEVER * MEAN_AGE }, { scouttm.SCOUT_TOP[1], scouttm.SCOUT_TOP_VALUE[1] })
			world.ai.signalsam:ScoutTo(cell(4, 3), ALLIED)
			world.threat[cell(3, 2)] = 1
			danger(384, 384, 10)
			for i = 1, 12 do
				world.ages[i] = world.ages[i] or 0
			end
			world.ages[cell(1, 2)] = 100
			assert.equal(1, scouttm:scoutTop(scout, 100, 100, world.frame))
			assert.equal(cell(1, 2), scouttm.SCOUT_TOP[1])
		end)

		it("pickCell: the first of the top that it reaches; taken, the trip on, the road in its queue", function()
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(2, 2)] = 4000
			world.unreachable["640 384"] = true
			assert.equal(cell(2, 2), pick())
			assert.same(
				{ 384, 384, SgoTeam.TEAM },
				{ scout.targetX, scout.targetZ, world.ai.signalsam.SCOUT_CELLS[cell(2, 2)] }
			)
			local TRIP = scout.TRIP
			assert.same({ true, world.frame, cell(2, 2), 4000 }, { TRIP.on, TRIP.frame, TRIP.cell, TRIP.value })
			local order = world.orders[#world.orders]
			assert.same(
				{ scout.id, CMD.MOVE, 384, 384 },
				{ order.unit, order.commands[1], order.params[1][1], order.params[1][3] }
			)
		end)

		it("pickCell: not the cell where a scout of an ally goes, till it is free", function()
			world.ages[cell(3, 2)], world.ages[cell(2, 2)] = 5000, 4000
			world.ai.signalsam:ScoutTo(cell(3, 2), ALLIED)
			assert.equal(cell(2, 2), pick())
			world.ai.signalsam:TeamGone(ALLIED)
			assert.equal(cell(3, 2), pick())
			assert.same({ [cell(3, 2)] = SgoTeam.TEAM }, world.ai.signalsam.SCOUT_CELLS)
		end)

		it("pickCell: not a cell in our sight now, nor one where the scout of an ally just arrived", function()
			world.ages[cell(3, 2)], world.ages[cell(2, 2)], world.ages[cell(4, 2)] = 5000, 4900, 4000
			world.sight = { [cell(3, 2)] = true }
			assert.equal(cell(2, 2), pick())
			world.ai.scoutedam:Arrived(cell(2, 2))
			assert.equal(cell(4, 2), pick())
			world.sight = nil
			assert.equal(cell(3, 2), pick())
		end)

		it("release: the scout of a push does not free the cell that another scout of the team took", function()
			world.ages[cell(3, 2)] = 5000
			pick()
			local other = M.unit("armflea", 700, 400)
			scouttm:sendPushScout(640, 384, world.frame)
			assert.same({ cell(3, 2), true }, { other.targetCell, other.pushTrip })
			scouttm:release(other)
			assert.same({ [cell(3, 2)] = SgoTeam.TEAM }, world.ai.signalsam.SCOUT_CELLS)
		end)

		it("pickCell: none when no cell is worth it; its cell is free again", function()
			world.ages[cell(3, 2)] = 5000
			pick()
			for i = 1, 12 do
				world.ages[i] = 0
			end
			assert.is_false(scouttm:pickCell(scout, 100, 100))
			assert.same({ nil, {} }, { scout.targetCell, world.ai.signalsam.SCOUT_CELLS })
		end)

		it("lineSafe: the straight line has no threat and no danger, every LINE_STEP", function()
			local UNIT = { mtype = "air" }
			assert.is_true(scouttm:lineSafe(UNIT, 100, 100, 900, 100))
			world.threat[cell(3, 1)] = 1
			assert.is_false(scouttm:lineSafe(UNIT, 100, 100, 900, 100))
			world.threat[cell(3, 1)] = nil
			danger(500, 100, 50)
			assert.is_false(scouttm:lineSafe(UNIT, 100, 100, 900, 100))
			assert.is_true(scouttm:lineSafe(UNIT, 100, 300, 900, 300))
		end)

		it("ScoutCosts: ROUTE_COST in the dangers; again when a danger is added or at another frame", function()
			local frame, UNIT = world.frame, scout.UNIT
			assert.equal(0, scouttm:ScoutCosts(frame, UNIT):Get(cell(3, 2)))
			danger(640, 384, 10)
			assert.equal(ROUTE_COST, scouttm:ScoutCosts(frame, UNIT):Get(cell(3, 2)))
			scouttm.DANGERS[1].x = 128
			assert.equal(ROUTE_COST, scouttm:ScoutCosts(frame, UNIT):Get(cell(3, 2)))
			assert.equal(0, scouttm:ScoutCosts(frame + 1, UNIT):Get(cell(3, 2)))
		end)

		it("ScoutCosts: under fire a cell costs as much as the whole map in a reach, for the type that asks", function()
			local HOVER = { mtype = "hover" }
			world.ai.enemyam.ThreatFor = function(_, UNIT, i)
				return i == (UNIT == HOVER and cell(2, 2) or cell(3, 2)) and 1 or 0
			end
			local function costs(UNIT)
				local COSTS = scouttm:ScoutCosts(world.frame, UNIT)
				return { COSTS:Get(cell(2, 2)), COSTS:Get(cell(3, 2)) }
			end
			assert.same({ 2 * ROUTE_COST, 4 * ROUTE_COST }, costs(scout.UNIT)) -- next to it, twice the reach
			assert.same({ 4 * ROUTE_COST, 2 * ROUTE_COST }, costs(HOVER))
			assert.same({ 2 * ROUTE_COST, 4 * ROUTE_COST }, costs(scout.UNIT))
		end)

		it("ScoutCosts: the cells near a blob that shoots on the ground (BlobCosts), at the next frame", function()
			local i, UNIT = cell(3, 2), scout.UNIT
			assert.equal(0, scouttm:ScoutCosts(world.frame, UNIT):Get(i))
			world.blobs.G[1] = M.newBlob(1, 640, 384, 10)
			assert.equal(0, scouttm:ScoutCosts(world.frame, UNIT):Get(i))
			assert.equal(ROUTE_COST, scouttm:ScoutCosts(world.frame + 1, UNIT):Get(i))
			world.blobs.G[1].KNOWN.THREAT.G = 0
			assert.equal(0, scouttm:ScoutCosts(world.frame + 2, UNIT):Get(i))
		end)
	end)

	-- order 95, 14: a cell whose road is in danger is not picked; with no other the scout goes back toward the base
	describe("the road", function()
		local BASE_X, BASE_Z = 128, 640
		local inBase ---@type boolean

		-- only these cells are worth a trip, the first the most, wherever they are
		local function worth(...)
			for i = 1, 12 do
				world.ages[i] = 0
			end
			for n, i in ipairs({ ... }) do
				world.ages[i] = 5400 / 4 ^ (n - 1)
			end
		end

		-- the last order given: its unit, its command and its last point
		local function last()
			local order = world.orders[#world.orders]
			local POINT = order.params[#order.commands]
			return { order.unit, order.commands[1], POINT[1], POINT[3] }
		end

		before_each(function()
			inBase = false
			world.ai.alliesam.InBase = function()
				return inBase
			end
			world.ai.alliesam.Base = function()
				return BASE_X, BASE_Z
			end
		end)

		it("a danger or a threat halfway, not at the cell: the next cell", function()
			worth(cell(4, 1), cell(1, 3))
			for _, Block in ipairs({
				function()
					danger(500, 128, 100)
				end,
				function()
					world.threat[cell(2, 1)] = 1
				end,
				function()
					world.mobileThreat[cell(3, 1)] = 1
				end,
			}) do
				scouttm.DANGERS, scouttm.REFUSED, world.threat, world.mobileThreat = {}, {}, {}, {}
				assert.equal(cell(4, 1), pick())
				Block()
				assert.equal(cell(1, 3), pick())
				assert.same({ scout.id, CMD.MOVE, 128, 640 }, last())
			end
		end)

		it("a dearer road around the danger: the first cell, with one order", function()
			worth(cell(4, 1), cell(1, 3))
			danger(500, 128, 100)
			world.costPaths["896 128"] = { 128, 384, 896, 384 }
			local orders = #world.orders
			assert.equal(cell(4, 1), pick())
			assert.same({ orders + 1, 3 }, { #world.orders, scout.routeCount })
		end)

		it("looked at every half cell: a corner of a cell under threat too", function()
			worth(cell(3, 3))
			world.paths["640 640"] = { 200, 190, 380, 380 }
			world.threat[cell(2, 1)] = 1 -- the road is in it from 256, 249 to 263, 256
			assert.is_nil(pick())
		end)

		it("the threat where it stands does not hold it, once out of it another does", function()
			worth(cell(4, 1))
			world.threat[cell(1, 1)], world.threat[cell(2, 1)] = 1, 1
			assert.equal(cell(4, 1), pick())
			world.threat[cell(2, 1)], world.threat[cell(3, 1)] = nil, 1
			assert.is_nil(pick())
		end)

		it("in a danger it may go away from it, not closer; hit by who is not seen, nowhere", function()
			world.units[scout.id].x, world.units[scout.id].z = 480, 128
			worth(cell(1, 1), cell(4, 1))
			danger(340, 128, 201) -- between the scout and the first cell, not on it
			assert.equal(cell(4, 1), pick())
			scouttm.DANGERS, scouttm.REFUSED = {}, {}
			danger(480, 128, 300)
			assert.is_nil(pick())
		end)

		it("no road: back toward the base, no trip; the cell again once it is back", function()
			world.env.DebugGM.BLACKBOX = true
			worth(cell(4, 1))
			pick()
			scouttm:ScoutSeen(900, { THREAT = { G = 10 }, RANGE = { G = 10 } }, 500, 128, world.frame)
			scouttm:scoutAlarms(world.frame)
			assert.same(
				{ nil, false, {}, 1 },
				{ scout.targetCell, scout.TRIP.on, world.ai.signalsam.SCOUT_CELLS, scouttm.SCOUT_ENDS.danger }
			)
			assert.same({ scout.id, CMD.MOVE, BASE_X, BASE_Z }, last())
			assert.equal(1, #M.lines(" scout scout=%d+ def=armflea kind=home x=100 z=100 roads=1$"))
			world.units[scout.id].cmd = CMD.MOVE -- on its way home, however long
			world.frame = world.frame + 10000
			scouttm:turnScouts(world.frame)
			assert.same({ nil, 1 }, { scout.targetCell, #scouttm.DANGERS })
			world.units[scout.id].cmd = nil
			for _ = 1, 2 do
				world.frame = world.frame + SCOUT_LOOK_FRAMES
				scouttm:turnScouts(world.frame)
			end
			assert.same({ cell(4, 1), {} }, { scout.targetCell, scouttm.DANGERS })
			assert.equal(1, #M.lines(" danger event=start enemy=900 scout=%d+ x=500 z=128 reach=210$"))
			assert.equal(1, #M.lines(" danger event=end enemy=900 scout=%d+ why=home frames=10060$"))
		end)

		it("in the base: none without an order, once with one, again after another", function()
			worth(cell(4, 1))
			world.threat[cell(2, 1)] = 1
			inBase = true
			local orders = #world.orders
			pick()
			assert.equal(orders, #world.orders)
			world.units[scout.id].cmd = CMD.MOVE
			pick()
			pick()
			assert.equal(orders + 1, #world.orders)
			assert.same({ scout.id, CMD.MOVE, BASE_X, BASE_Z }, last())
			scouttm:scoutRoad(scout, 100, 100, 896, 128, world.frame)
			pick()
			assert.equal(orders + 3, #world.orders)
		end)

		-- pandaro, 23 December (D95-48): the cells that the threat cuts off take no place among the six
		it("six better cells behind a wall of threat: the open one at the first pick, none refused", function()
			worth(cell(3, 1), cell(4, 1), cell(3, 2), cell(4, 2), cell(3, 3), cell(4, 3))
			world.ages[cell(1, 3)] = 1
			for Z = 1, 3 do
				world.threat[cell(2, Z)] = 1
			end
			assert.equal(cell(1, 3), pick())
			assert.same({}, scouttm.REFUSED)
			world.threat = {}
			assert.equal(cell(3, 1), pick())
		end)

		it("six better cells that the scout does not reach: the one that it reaches", function()
			worth(cell(3, 1), cell(4, 1), cell(3, 2), cell(4, 2), cell(3, 3), cell(4, 3))
			world.ages[cell(1, 3)] = 1
			for X = 3, 4 do
				for Z = 1, 3 do
					world.unreachable[(256 * X - 128) .. " " .. (256 * Z - 128)] = true
				end
			end
			assert.equal(cell(1, 3), pick())
		end)

		-- pandaro, 23 December (D95-37): closed to the whole team, till the threat that cut its road is gone
		it(
			"a cell whose road a threat cuts: closed to every scout as long as that threat is there, no longer",
			function()
				worth(cell(4, 1))
				world.threat[cell(2, 1)], world.threat[cell(4, 3)] = 1, 1
				assert.is_nil(pick())
				local AT = scouttm.REFUSED[cell(4, 1)]
				assert.equal(cell(2, 1), world.grid:RawPosToIndex(AT.x, AT.z))
				local other = M.unit("armflea", 640, 128) -- its road is free
				world.frame = world.frame + 4500
				assert.is_false(scouttm:pickCell(other, 640, 128))
				world.threat[cell(4, 3)] = nil -- another threat: nothing
				assert.is_false(scouttm:pickCell(other, 640, 128))
				world.threat[cell(2, 1)] = nil
				assert.is_true(scouttm:pickCell(other, 640, 128))
				assert.same({ cell(4, 1), {} }, { other.targetCell, scouttm.REFUSED })
			end
		)

		it("a cell whose road a danger cuts: till that danger is over, whatever comes elsewhere", function()
			worth(cell(4, 1))
			danger(500, 128, 100)
			assert.is_nil(pick())
			world.units[scout.id].cmd = CMD.MOVE -- on its way home
			world.frame = world.frame + 10000
			danger(128, 700, 50)
			assert.is_nil(pick())
			scouttm:EnemyDead(5000)
			assert.equal(cell(4, 1), pick())
		end)

		it("hit by who is not seen it refuses no cell: another scout, its road free, takes it", function()
			worth(cell(4, 3))
			local other = M.unit("armflea", 640, 640)
			scouttm:ScoutHit(scout, nil)
			scouttm:scoutAlarms(world.frame)
			assert.same({ nil, {} }, { scout.targetCell, scouttm.REFUSED })
			assert.is_true(scouttm:pickCell(other, 640, 640))
			assert.equal(cell(4, 3), other.targetCell)
		end)

		it("with no cell too, an enemy in a danger it knows does not make it pick again, one elsewhere does", function()
			worth(cell(4, 1))
			local picks, pickCell = 0, scouttm.pickCell
			scouttm.pickCell = function(...)
				picks = picks + 1
				return pickCell(...)
			end
			local ARMED = { THREAT = { G = 10 }, RANGE = { G = 500 } }
			scouttm:ScoutSeen(900, ARMED, 500, 128, world.frame)
			scouttm:scoutAlarms(world.frame)
			assert.is_nil(scout.targetCell)
			world.frame = world.frame + 100
			scouttm:ScoutSeen(900, ARMED, 500, 128, world.frame)
			scouttm:scoutAlarms(world.frame)
			assert.same({ 1, 1 }, { picks, #scouttm.DANGERS })
			scouttm:ScoutSeen(901, ARMED, 100, 750, world.frame)
			scouttm:scoutAlarms(world.frame)
			assert.same({ 2, 2 }, { picks, #scouttm.DANGERS })
		end)

		it("a cell not reached is not refused, and a plane looks at the ones refused to the ground", function()
			worth(cell(4, 1))
			world.unreachable["896 128"] = true
			assert.is_nil(pick())
			assert.same({}, scouttm.REFUSED)
			world.threat[cell(3, 2)] = 1
			scouttm.REFUSED[cell(4, 1)] = { x = 640, z = 384 }
			scout.UNIT = setmetatable({ mtype = "air" }, { __index = scout.UNIT })
			assert.equal(cell(4, 1), pick())
			world.threat[cell(2, 1)] = 1
			assert.is_nil(pick())
			assert.same({ scout.id, CMD.MOVE, BASE_X, BASE_Z }, last())
		end)

		it("five scouts without a road: every one has its turn to pick", function()
			for _ = 1, 4 do
				M.unit("armflea", 100, 100)
			end
			for i = 1, 12 do
				world.ages[i] = 0
			end
			local PICKS, pickCell = {}, scouttm.pickCell
			scouttm.pickCell = function(self, one, x, z)
				PICKS[one.id] = (PICKS[one.id] or 0) + 1
				return pickCell(self, one, x, z)
			end
			for _ = 1, 20 do
				scouttm:turnScouts(world.frame)
				world.frame = world.frame + 57
			end
			assert.equal(5, #scouttm.SCOUTS)
			for _, one in ipairs(scouttm.SCOUTS) do
				assert.equal(4, PICKS[one.id])
			end
		end)

		-- pandaro, 24 December: the six best closed, it goes on with the next ones; it waits once it looked at all of them
		it("the six best roads cut: the next step it looks at the others, and goes to the one that is open", function()
			for _ = 1, 2 do -- on their way
				local other = M.unit("armflea", 100, 100)
				other.targetCell, other.targetX, other.timeout = 0, 1000, math.huge
			end
			worth(cell(3, 1), cell(4, 1), cell(3, 2), cell(4, 2), cell(3, 3), cell(4, 3))
			world.ages[cell(1, 3)] = 1
			for Z = 1, 3 do -- no cell cut off from it: a wall of dangers
				danger(384, 256 * Z - 128, 130)
			end
			scouttm:turnScouts(world.frame)
			assert.is_nil(scout.targetCell)
			world.frame = world.frame + 57
			scouttm:turnScouts(world.frame)
			assert.equal(cell(1, 3), scout.targetCell)
		end)

		it("all closed: no road is looked at any more, till one opens", function()
			worth(cell(4, 1), cell(4, 2))
			world.threat[cell(2, 1)], world.threat[cell(3, 2)] = 1, 1
			local paths, scoutPath = 0, scouttm.scoutPath
			scouttm.scoutPath = function(...)
				paths = paths + 1
				return scoutPath(...)
			end
			inBase = true
			for _ = 1, 20 do
				scouttm:turnScouts(world.frame)
				world.frame = world.frame + 57
			end
			assert.same({ nil, 2 }, { scout.targetCell, paths })
			world.threat[cell(2, 1)] = nil
			scouttm:turnScouts(world.frame)
			assert.equal(cell(4, 1), scout.targetCell)
		end)

		it("out of the base with no cell: sent home once, again after a danger or with its order gone", function()
			worth()
			world.units[scout.id].cmd = CMD.MOVE
			local orders = #world.orders
			for _ = 1, 3 do
				pick()
			end
			assert.equal(orders + 1, #world.orders)
			scouttm:ScoutSeen(900, { THREAT = { G = 10 }, RANGE = { G = 500 } }, 500, 128, world.frame)
			scouttm:scoutAlarms(world.frame)
			assert.equal(orders + 2, #world.orders)
			world.units[scout.id].cmd = nil
			pick()
			assert.equal(orders + 3, #world.orders)
		end)

		it("ScoutCosts: again with a new danger though an old one was forgotten, as many as before", function()
			danger(128, 128, 10)
			scouttm:ScoutCosts(world.frame, scout.UNIT)
			scouttm:EnemyDead(5000)
			danger(640, 384, 10)
			assert.equal(ROUTE_COST, scouttm:ScoutCosts(world.frame, scout.UNIT):Get(cell(3, 2)))
		end)

		-- the true PathGM, on a part for every cell, all open: the roads after the first of a pick come from one search
		describe("of the true PathGM", function()
			local pathgm ---@type table
			local searches, fans ---@type integer, integer

			local function truePath(world)
				local grid = world.grid
				local CLASS = { mtype = "bot", nodes = grid.gridArea, CELL = {}, NEAR = {}, PORTALS = {} }
				for i = 1, grid.gridArea do
					local X, Z = grid:IndexToGrid(i)
					CLASS.CELL[i], CLASS.NEAR[i], CLASS.PORTALS[i] = i, {}, {}
					for _, straight in ipairs({ true, false }) do -- the straight steps first, as MapGM
						for _, j in ipairs(grid.NEIGHBOURS[i]) do
							local nextX, nextZ = grid:IndexToGrid(j)
							if straight == (X == nextX or Z == nextZ) then
								table.insert(CLASS.NEAR[i], j)
								CLASS.PORTALS[i][j] = straight and { 0, 31 } or nil
							end
						end
					end
				end
				world.ai.mapgm.CLASSES = { bot = CLASS }
				world.ai.mapgm.PartAt = function(_, _, x, z)
					return grid:RawPosToIndex(x, z)
				end
				local pathgm = world.env.PathGM()
				pathgm.ai = world.ai
				pathgm:Init()
				world.ai.pathgm = pathgm
				return pathgm
			end

			before_each(function()
				pathgm = truePath(world)
				searches, fans = 0, 0
				local AStar = pathgm.AStar
				pathgm.AStar = function(self, NEAR, from, to, ...)
					searches, fans = searches + 1, fans + (to == 0 and 1 or 0)
					return AStar(self, NEAR, from, to, ...)
				end
			end)

			-- the cell picked by the scout from x, z and the cells refused, the state of before given back after
			local function picked(x, z)
				scouttm.REFUSED = {}
				scouttm:pickCell(scout, x, z)
				return { scout.targetCell or 0, scouttm.REFUSED }
			end

			local function never()
				return false
			end

			local function pickedAlone(x, z) -- the same with a search for every road
				local Fan = pathgm.Fan
				pathgm.Fan = never
				local PICKED = picked(x, z)
				pathgm.Fan = Fan
				return PICKED
			end

			-- a threat on every cell of the column X
			local function wall(X)
				for Z = 1, 3 do
					world.threat[cell(X, Z)] = 1
				end
			end

			-- a danger on every cell of the column X: it cuts off no cell (lookOpen), but no road through it is safe
			local function dangers(X)
				for Z = 1, 3 do
					danger(256 * X - 128, 256 * Z - 128, 130)
				end
			end

			it("six cells, the first five refused: the sixth, with two searches and not six", function()
				world.env.DebugGM.BLACKBOX = true
				worth(cell(3, 1), cell(4, 1), cell(3, 2), cell(4, 2), cell(3, 3), cell(1, 3))
				dangers(2)
				local ALONE = pickedAlone(100, 100)
				assert.same({ 6, 0 }, { searches, fans })
				searches = 0
				assert.same(ALONE, picked(100, 100))
				assert.equal(cell(1, 3), scout.targetCell)
				assert.same({ 2, 1 }, { searches, fans })
				assert.is_nil(pathgm.fanFrom)
				scouttm:endScoutTrip(scout, "timeout", world.frame + 30)
				assert.equal(1, #M.lines(" scout .*kind=cell .* roads=6$"))
			end)

			it("the cases above: the same cell as with a search each", function()
				for _, CASE in ipairs({
					{ 100, 100, DANGERS = { { 500, 128, 100 } } },
					{ 100, 100, THREAT = { cell(2, 1) } },
					{ 100, 100, THREAT = { cell(1, 1), cell(2, 1) } },
					{ 100, 100, THREAT = { cell(2, 1), cell(2, 2), cell(2, 3) } },
					{ 480, 128, DANGERS = { { 340, 128, 201 } } },
					{ 480, 128, DANGERS = { { 480, 128, 300 } } },
				}) do
					scouttm.DANGERS, world.threat = {}, {}
					for _, i in ipairs(CASE.THREAT or {}) do
						world.threat[i] = 1
					end
					for _, DANGER in ipairs(CASE.DANGERS or {}) do
						danger(DANGER[1], DANGER[2], DANGER[3])
					end
					worth(cell(4, 1), cell(4, 2), cell(3, 3), cell(1, 1), cell(1, 3))
					assert.same(pickedAlone(CASE[1], CASE[2]), picked(CASE[1], CASE[2]))
				end
			end)

			it("the first road is good: one search, and none of all the parts", function()
				worth(cell(4, 1), cell(1, 3))
				assert.same({ cell(4, 1), {} }, picked(100, 100))
				assert.same({ 1, 0 }, { searches, fans })
			end)

			it("no cell: the road home too is of that search, and nothing is read from it after", function()
				worth(cell(4, 1), cell(4, 2), cell(4, 3))
				dangers(2)
				assert.equal(0, picked(100, 100)[1])
				assert.same({ 2, 1 }, { searches, fans })
				assert.same({ scout.id, CMD.MOVE, BASE_X, BASE_Z }, last())
				assert.is_nil(pathgm.fanFrom)
			end)

			it("costs written again leave nothing to read of a search with the ones of before", function()
				pathgm:Fan("bot", 100, 100, scouttm:ScoutCosts(world.frame, scout.UNIT))
				scouttm:ScoutCosts(world.frame, scout.UNIT)
				assert.equal(1, pathgm.fanFrom)
				danger(640, 384, 10)
				scouttm:ScoutCosts(world.frame, scout.UNIT)
				assert.is_nil(pathgm.fanFrom)
			end)

			it(
				"the same cell and the same ones refused as with a search each: threats and dangers by chance",
				function()
					local state = 7
					local function chance(n) -- from 1 to n
						state = (state * 1103515245 + 12345) % 2147483648
						return math.floor(state / 65536) % n + 1
					end
					local second, none = 0, 0
					for _ = 1, 300 do
						scouttm.DANGERS, world.threat = {}, {}
						for i = 1, 12 do
							world.ages[i] = chance(5000)
							world.threat[i] = chance(5) == 1 and 1 or nil
						end
						for _ = 1, chance(3) - 1 do
							danger(chance(1000), chance(740), 60 + chance(200))
						end
						local x, z = chance(1000), chance(740)
						local ALONE = pickedAlone(x, z)
						fans = 0
						assert.same(ALONE, picked(x, z))
						second = second + (fans > 0 and ALONE[1] > 0 and 1 or 0)
						none = none + (fans > 0 and ALONE[1] == 0 and 1 or 0)
					end
					assert.is_true(second > 20 and none > 5, second .. " " .. none)
				end
			)

			it("in the base, every cell cut off: none refused, no order and no search", function()
				inBase = true
				worth(cell(4, 1), cell(4, 2), cell(4, 3))
				wall(2)
				local orders = #world.orders
				assert.same({ 0, {} }, picked(100, 100))
				assert.same({ 0, 0, orders }, { searches, fans, #world.orders })
			end)

			it("one cell only, refused: the road home is a search of its own", function()
				worth(cell(4, 1))
				dangers(2)
				assert.equal(0, picked(100, 100)[1])
				assert.same({ 2, 0 }, { searches, fans })
			end)

			-- order 134, 1 (pandaro): the towers by their true range, on a map of 16 x 12 cells, with the true threat
			describe("between the towers", function()
				local LLT = 430 -- the range of a light tower

				local function tower(id, x, z)
					building(id, "armllt", x, z, "turret")
					local BUILDING = world.statics[id]
					BUILDING.UNIT.isImmobile, BUILDING.UNIT.maxRange = true, LLT
					BUILDING.UNIT.THREAT = { G = 85, A = 0, S = 0, W = 85 }
					BUILDING.UNIT.RANGE = { G = LLT, A = 0, S = 0, W = LLT }
					world.ai.enemyam:AddStaticThreat(BUILDING)
				end

				-- a tower comes into sight
				local function seen(id, x, z)
					tower(id, x, z)
					scouttm:ScoutSeen(id, world.statics[id].UNIT, x, z, world.frame)
				end

				local function centre(X, Z)
					return 256 * X - 128, 256 * Z - 128
				end

				local function only(i) -- the cell i alone is worth a trip
					for j = 1, world.grid.gridArea do
						world.ages[j] = 0
					end
					world.ages[i] = 5400
				end

				-- how close to x, z the road of the scout passes
				local function closest(x, z)
					local fromX, fromZ = scout:Position()
					local least, ROUTE = math.huge, scout.ROUTE
					for k = 1, scout.routeCount do
						local toX, toZ = ROUTE[2 * k - 1], ROUTE[2 * k]
						for s = 0, 50 do
							local px, pz = fromX + (toX - fromX) * s / 50, fromZ + (toZ - fromZ) * s / 50
							least = math.min(least, math.sqrt((px - x) ^ 2 + (pz - z) ^ 2))
						end
						fromX, fromZ = toX, toZ
					end
					return least
				end

				before_each(function()
					world.sideX, world.sideZ = 16, 12
					world.grid:Init()
					local enemyam, EnemyAM = world.ai.enemyam, world.env.EnemyAM
					for _, name in ipairs({
						"initThreat",
						"makeThreatMobile",
						"fireCells",
						"threatChanged",
						"AddStaticThreat",
						"RemoveStaticThreat",
						"ThreatFor",
						"ThreatParts",
					}) do
						enemyam[name] = EnemyAM[name]
					end
					world.ai.controlam.Changed = function() end
					enemyam:initThreat()
					world.starts[SgoTeam.TEAM] = nil
					truePath(world)
				end)

				it("a gap wide between the true ranges, that the range in whole cells closes: it passes", function()
					local x, z = centre(8, 6)
					world.units[scout.id].x, world.units[scout.id].z = centre(2, 6)
					tower(950, x, 920) -- its range and a tenth ends at 920 + 473 = 1393
					tower(951, x, 256 * 7 + 100) -- at 1892 - 473 = 1419
					tower(952, x, 100) -- the rest of the column
					tower(953, x, 2700)
					for Z = 1, 12 do -- the centre of the 6 is at 1408
						assert.equal(Z ~= 6, world.ai.enemyam:ThreatFor(scout.UNIT, cell(8, Z)) > 0)
					end
					only(cell(14, 6))
					assert.equal(cell(14, 6), pick())
					assert.is_true(closest(x, z) < 1)
				end)

				it("a way around within the margin: it takes it, and the cell is not closed", function()
					local x, z = centre(8, 6)
					world.units[scout.id].x, world.units[scout.id].z = centre(3, 6)
					tower(950, x, z)
					local BLOB = M.newBlob(1, x, z, 85) -- all the map is within its reach
					BLOB.KNOWN.RANGE.G = 4000
					world.blobs.STATIC[1] = BLOB
					only(cell(13, 6))
					assert.equal(cell(13, 6), pick())
					assert.same({}, scouttm.REFUSED)
					assert.is_true(closest(x, z) > 256)
				end)

				it("a tower new on its road: the same cell and the same trip, by another road, no danger", function()
					local x, z = centre(8, 6)
					world.units[scout.id].x, world.units[scout.id].z = centre(3, 6)
					only(cell(13, 6))
					assert.equal(cell(13, 6), pick())
					assert.is_true(closest(x, z) < 1)
					local orders = #world.orders
					world.frame = world.frame + HUNT
					seen(950, x, z)
					assert.equal("tower", scout.alarm)
					scouttm:scoutAlarms(world.frame)
					assert.same({ cell(13, 6), true, orders + 1, {}, {}, {} }, {
						scout.targetCell,
						scout.TRIP.on,
						#world.orders,
						scouttm.DANGERS,
						scouttm.REFUSED,
						scouttm.SCOUT_ENDS,
					})
					assert.is_true(closest(x, z) > 256)
					world.units[scout.id].x, world.units[scout.id].z = scout.ROUTE[1], scout.ROUTE[2]
					scouttm:ScoutHit(scout, SgoTeam.engineUnit(world, 950)) -- its road is clear: it goes on
					seen(951, centre(8, 11)) -- out of its road
					assert.same({ nil, {} }, { scout.alarm, scouttm.DANGERS })
				end)

				it(
					"by chance, among three towers: a cell that the fire does not cut off is hardly ever closed",
					function()
						local state = 7
						local function chance(n) -- from 1 to n
							state = (state * 1103515245 + 12345) % 2147483648
							return math.floor(state / 65536) % n + 1
						end
						local open, cut = 0, 0
						for round = 1, 150 do
							world.ai.enemyam:initThreat()
							for k = 1, 3 do
								tower(1000 + 10 * round + k, chance(4095), chance(3071))
							end
							local x, z, i = chance(4095), chance(3071), chance(192)
							if scouttm:lookOpen(scout.UNIT, x, z) and scouttm.OPEN_AT[i] == scouttm.openStamp then
								world.frame, open = world.frame + 1, open + 1
								local POS = world.grid.CELLS[i].POS
								scouttm:scoutPath(scout, x, z, POS.x, POS.z, world.frame)
								cut = cut + (scouttm:roadSafe(scout, x, z) and 0 or 1)
							end
						end
						assert.is_true(open > 80 and cut <= open / 20, open .. " " .. cut)
					end
				)

				it(
					"a tower found when it has the scout in its range already: the road leaves it, not by the tower",
					function()
						local x, z = centre(8, 6)
						world.units[scout.id].x, world.units[scout.id].z = centre(5, 6)
						only(cell(13, 6))
						pick()
						assert.is_true(closest(x, z) < 50)
						world.frame = world.frame + HUNT
						tower(950, x, z)
						world.ai.enemyam:RemoveStaticThreat(world.statics[950])
						world.statics[950].UNIT.RANGE.G = 800 -- the scout is at 768
						world.ai.enemyam:AddStaticThreat(world.statics[950])
						scouttm:ScoutSeen(950, world.statics[950].UNIT, x, z, world.frame)
						scouttm:scoutAlarms(world.frame)
						assert.equal(cell(13, 6), scout.targetCell)
						assert.is_true(closest(x, z) > 700, closest(x, z))
					end
				)

				it(
					"in an attack: a tower new near it that hits the ground ends it, one that does not goes unseen",
					function()
						local x, z = scout:Position()
						scout.aggress, scout.TRIP.prey = 901, "armmex"
						tower(950, x + 100, z)
						local UNIT = world.statics[950].UNIT
						UNIT.THREAT.G, UNIT.RANGE.G = 0, 0
						scouttm:ScoutSeen(950, UNIT, x + 100, z, world.frame)
						assert.is_nil(scout.alarm)
						UNIT.THREAT.G, UNIT.RANGE.G = 85, LLT
						scouttm:ScoutSeen(950, UNIT, x + 100, z, world.frame)
						assert.equal("danger", scout.alarm)
					end
				)

				it("a tower new over its cell: another cell, as before", function()
					world.units[scout.id].x, world.units[scout.id].z = centre(3, 6)
					only(cell(13, 6))
					pick()
					world.ages[cell(3, 10)] = 100
					seen(950, centre(13, 6))
					scouttm:scoutAlarms(world.frame)
					assert.same({ cell(3, 10), 1 }, { scout.targetCell, scouttm.SCOUT_ENDS.danger })
				end)

				it("a scout and a builder have the same answer on every cell (order 138)", function()
					local x, z = centre(8, 6)
					tower(950, x + 60, z)
					local BUILDER = { mtype = "bot", LAYER = "G" }
					local closed = 0
					for i, CELL in ipairs(world.grid.CELLS) do
						local fire = world.ai.enemyam:TowersAt(CELL.POS.x, CELL.POS.z, BUILDER) > 0
						assert.equal(not fire, scouttm:lookOpen(scout.UNIT, CELL.POS.x, CELL.POS.z))
						closed = closed + (fire and 1 or 0)
					end
					assert.is_true(closed > 5 and closed < 13, closed) -- 13 in whole cells
					assert.is_true(world.ai.enemyam:TowersAt(x + 512, z) > 0) -- 452 from it: the margin
				end)
			end)

			it("lookOpen: a way by a corner is a way; behind a wall nothing is reached", function()
				local function reached(i)
					return scouttm.OPEN_AT[i] == scouttm.openStamp
				end
				world.threat[cell(2, 1)], world.threat[cell(1, 2)] = 1, 1
				assert.is_true(scouttm:lookOpen(scout.UNIT, 100, 100))
				assert.same({ true, true, false }, { reached(cell(2, 2)), reached(cell(4, 3)), reached(cell(2, 1)) })
				world.mobileThreat[cell(2, 2)] = 1
				assert.is_true(scouttm:lookOpen(scout.UNIT, 100, 100))
				assert.same({ true, false, false }, { reached(cell(1, 1)), reached(cell(2, 2)), reached(cell(4, 3)) })
			end)

			it("from under a threat no cell is cut off: every road is looked at", function()
				worth(cell(4, 1), cell(1, 3))
				world.threat[cell(1, 1)] = 1
				wall(3)
				assert.is_false(scouttm:lookOpen(scout.UNIT, 100, 100))
				local PICKED = picked(100, 100)
				local AT = PICKED[2][cell(4, 1)]
				assert.same({ cell(1, 3), cell(3, 1) }, { PICKED[1], world.grid:RawPosToIndex(AT.x, AT.z) })
				assert.same({ 2, 1 }, { searches, fans })
			end)

			it(
				"of a pick only the cells closed are kept for the next one: whatever changes, it finds the cell",
				function()
					local function later()
						world.frame = world.frame + 451
					end
					for n, CASE in ipairs({
						{
							cell(4, 1),
							function()
								wall(2)
							end,
							function()
								world.threat = {}
							end,
						},
						{
							cell(4, 1),
							function()
								for Z = 1, 3 do
									world.mobileThreat[cell(2, Z)] = 1
								end
							end,
							function()
								world.mobileThreat = {}
							end,
						},
						{
							cell(4, 1), -- the scout is on the other side of the wall
							function()
								wall(2)
							end,
							function()
								world.units[scout.id].x = 640
							end,
						},
						{
							cell(1, 3), -- a cell worth a trip again
							function()
								wall(2)
							end,
							function()
								world.ages[cell(1, 3)] = 1
							end,
						},
						{
							cell(1, 3), -- left by another scout
							function()
								wall(2)
								world.ages[cell(1, 3)] = 1
								world.ai.signalsam:ScoutTo(cell(1, 3), ALLIED)
							end,
							function()
								world.ai.signalsam:ScoutOff(cell(1, 3), ALLIED)
							end,
						},
						{
							cell(4, 1), -- a danger over
							function()
								danger(500, 384, 390)
							end,
							function()
								scouttm:EnemyDead(5000)
							end,
						},
					}) do
						later()
						scouttm.DANGERS, scouttm.REFUSED, world.ai.signalsam.SCOUT_CELLS = {}, {}, {}
						world.threat, world.mobileThreat = {}, {}
						world.units[scout.id].x, scout.targetCell = 100, nil
						worth(cell(4, 1), cell(4, 2), cell(4, 3))
						CASE[2]()
						assert.is_nil(pick(), n)
						CASE[3]()
						assert.equal(CASE[1], pick(), n)
					end
				end
			)

			-- the look only gives up cells whose road is not safe: what it finds more is found in the place of those
			it("by chance: the same cell as without the look, or one where there was none, by a safe road", function()
				local state = 11
				local function chance(n) -- from 1 to n
					state = (state * 1103515245 + 12345) % 2147483648
					return math.floor(state / 65536) % n + 1
				end
				local same, more = 0, 0
				for step = 1, 1000 do
					scouttm.DANGERS, world.threat, world.mobileThreat = {}, {}, {}
					local column = chance(4)
					for i = 1, 12 do -- the best ones mostly far from the scout
						local X = world.grid:IndexToGrid(i)
						world.ages[i] = (X > 2 or chance(2) == 1) and chance(X > 2 and 5000 or 50) or 0
						local wall = X == column and chance(12) > 1
						world.threat[i] = (wall or chance(10) == 1) and 1 or nil
						world.mobileThreat[i] = chance(20) == 1 and 1 or nil
					end
					if chance(3) == 1 then
						danger(chance(1000), chance(740), 60 + chance(200))
					end
					local x, z = chance(250 * chance(4)), chance(740)
					scouttm.lookOpen = never
					local BEFORE = picked(x, z)
					scouttm.lookOpen = nil
					local AFTER = picked(x, z)
					if BEFORE[1] > 0 then
						assert.equal(BEFORE[1], AFTER[1], "step " .. step)
						same = same + 1
					elseif AFTER[1] > 0 then
						more = more + 1
					end
					assert.is_true(AFTER[1] == 0 or scouttm:roadSafe(scout, x, z), "step " .. step)
				end
				assert.is_true(same > 300 and more > 10, same .. " " .. more)
			end)
		end)
	end)

	describe("the danger", function()
		it("inDanger: within its reach, however old", function()
			danger(500, 500, 100)
			assert.same({ true, false }, { scouttm:inDanger(500, 600), scouttm:inDanger(500, 601) })
			world.frame = world.frame + 10000
			assert.is_true(scouttm:inDanger(500, 500))
			assert.equal(1, #scouttm.DANGERS)
		end)

		it("knownDanger: a danger there when the scout picked its cell", function()
			scout.TRIP.frame = 100
			scouttm:addDanger(scout, nil, 500, 500, 100, 100)
			assert.same({ true, false }, { scouttm:knownDanger(scout, 500, 550), scouttm:knownDanger(scout, 500, 601) })
			scouttm.DANGERS[1].frame = 101
			assert.is_false(scouttm:knownDanger(scout, 500, 550))
		end)

		it("one for an enemy, moved, its reach the longest; one a scout for who is not known", function()
			local other = M.unit("armflea", 100, 100)
			scouttm:addDanger(scout, 900, 500, 500, 300, 100)
			scouttm:addDanger(other, 900, 600, 400, 200, 130)
			assert.equal(1, #scouttm.DANGERS)
			assert.same({ 900, other, 600, 400, 300, 100 }, dangerOf(scouttm.DANGERS[1]))
			assert.equal(130, scouttm.DANGERS[1].met)
			scouttm:addDanger(scout, nil, 100, 100, 600, 130)
			scouttm:addDanger(scout, nil, 200, 100, 600, 160)
			scouttm:addDanger(other, nil, 100, 100, 600, 160)
			assert.equal(3, #scouttm.DANGERS)
		end)

		it("met by another scout: new to who knew it only out of its first circle, or with a longer reach", function()
			local other = M.unit("armflea", 100, 100)
			scouttm:addDanger(scout, 900, 500, 500, 300, 100)
			scout.TRIP.frame = 105
			scouttm:addDanger(other, 900, 600, 500, 300, 200)
			assert.is_true(scouttm:knownDanger(scout, 600, 500))
			scouttm:addDanger(other, 900, 790, 500, 300, 210)
			assert.is_true(scouttm:knownDanger(scout, 790, 500))
			scouttm:addDanger(other, 900, 801, 500, 300, 220) -- a little at a time, out of the first circle
			assert.is_false(scouttm:knownDanger(scout, 801, 500))
			scout.TRIP.frame = 225
			assert.is_true(scouttm:knownDanger(scout, 801, 500))
			scouttm:addDanger(other, 900, 801, 500, 400, 230)
			assert.is_false(scouttm:knownDanger(scout, 801, 500))
		end)

		it("the enemy dies: at once, and only its own", function()
			danger(500, 500, 100)
			danger(800, 500, 100)
			scouttm:EnemyDead(5000)
			assert.same({ 1, 800 }, { #scouttm.DANGERS, scouttm.DANGERS[1].x })
		end)

		it("ScoutCosts are made again when a danger ends", function()
			danger(640, 384, 10)
			assert.equal(ROUTE_COST, scouttm:ScoutCosts(world.frame, scout.UNIT):Get(cell(3, 2)))
			scouttm:EnemyDead(5000)
			assert.equal(0, scouttm:ScoutCosts(world.frame, scout.UNIT):Get(cell(3, 2)))
		end)

		describe("the end of the retreat", function()
			local function arrive(one) -- one is at its cell
				world.units[one.id].x, world.units[one.id].z = one.targetX, one.targetZ
				world.frame = world.frame + 60
				scouttm:turnScouts(world.frame)
			end

			before_each(function()
				for i = 1, 12 do
					world.ages[i] = 0
				end
				world.ages[cell(1, 3)] = 5000
				world.ai.alliesam.InBase = function()
					return false
				end
			end)

			it("its scout arrives at a cell: over; not before, however long", function()
				danger(700, 128, 100)
				assert.equal(cell(1, 3), pick())
				scout.timeout = math.huge
				world.frame = world.frame + 10000
				scouttm:turnScouts(world.frame)
				assert.equal(1, #scouttm.DANGERS)
				arrive(scout)
				assert.same({}, scouttm.DANGERS)
			end)

			it("met as it arrives: not over, the retreat from it has not started", function()
				pick()
				danger(700, 128, 100)
				scouttm:scoutDanger(scout, "danger")
				arrive(scout)
				assert.equal(1, #scouttm.DANGERS)
			end)

			it("the arrival of another scout does not end it", function()
				danger(700, 128, 100)
				local other = M.unit("armflea", 100, 100)
				assert.is_true(scouttm:pickCell(other, 100, 100))
				arrive(other)
				assert.same({ 1, 1 }, { scouttm.SCOUT_ENDS.arrived, #scouttm.DANGERS })
			end)

			it("met by two scouts: not over till both have finished, or the other makes no more trips", function()
				for _, gone in ipairs({ false, true }) do
					local other = M.unit("armflea", 100, 100)
					scouttm:addDanger(scout, 900, 700, 128, 100, world.frame)
					scouttm:addDanger(other, 900, 700, 128, 100, world.frame)
					scout.homing = true -- on its way
					scouttm:endDangers(other, 100, 700, "trip")
					assert.equal(1, #scouttm.DANGERS)
					scouttm:addDanger(other, 900, 700, 128, 100, world.frame)
					other.leak = gone and {}
					scouttm:endDangers(scout, 100, 700, "home")
					assert.equal(gone and 0 or 1, #scouttm.DANGERS)
					scouttm:endDangers(other, 100, 700, "trip")
					assert.same({}, scouttm.DANGERS)
				end
			end)

			it("of a scout dead it goes to the next one that picks", function()
				danger(700, 128, 100)
				local other = M.unit("armflea", 100, 100)
				scout:OwnerDead()
				assert.is_true(scouttm:pickCell(other, 100, 100))
				assert.equal(other, scouttm.DANGERS[1].scout)
				arrive(other)
				assert.same({}, scouttm.DANGERS)
			end)

			it("in the base, in its circle: not over as long as the enemy is remembered there", function()
				world.ages[cell(1, 3)] = 0
				world.ai.alliesam.InBase = function()
					return true
				end
				danger(300, 100, 250)
				world.ai.enemyam.MEMORY[5000] = { x = 320, z = 100 }
				pick()
				assert.equal(1, #scouttm.DANGERS)
				world.ai.enemyam.MEMORY[5000].x = 551 -- out of the circle
				pick()
				assert.same({}, scouttm.DANGERS)
				world.ai.enemyam.MEMORY[5000].x = 320
				danger(300, 100, 250)
				world.ai.enemyam.MEMORY[5000].out = true -- seen empty
				pick()
				assert.same({}, scouttm.DANGERS)
			end)
		end)

		it("onRoad: within reach of the scout, or of the next DANGER_AHEAD of its road while it goes", function()
			assert.is_true(scouttm:onRoad(scout, 100, 200, 100))
			assert.is_false(scouttm:onRoad(scout, 1000, 150, 100)) -- no cell to go to
			scout.targetCell, scout.ROUTE, scout.routeCount = 1, { 100, 100, 3100, 100 }, 2
			assert.equal(2, scouttm:routeStep(scout, 100, 100))
			assert.is_true(scouttm:onRoad(scout, 1000, 150, 100))
			assert.is_true(scouttm:onRoad(scout, 100 + DANGER_AHEAD + 100, 100, 100))
			assert.is_false(scouttm:onRoad(scout, 100 + DANGER_AHEAD + 101, 100, 100))
			world.units[scout.id] = nil
			assert.is_false(scouttm:onRoad(scout, 100, 100, 100))
		end)

		it("ScoutSeen: one danger for an enemy that hits it, on its road; not for one unarmed", function()
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(1, 3)] = 4000
			pick()
			local UNARMED = { THREAT = { G = 0 }, RANGE = { G = 0 } }
			scouttm:ScoutSeen(900, UNARMED, 300, 200, world.frame)
			assert.same({}, scouttm.DANGERS)
			local ARMED = { THREAT = { G = 10 }, RANGE = { G = 100 } }
			scouttm:ScoutSeen(900, ARMED, 640, 384, world.frame)
			assert.equal(1, #scouttm.DANGERS)
			assert.same({ 900, scout, 640, 384, 300, world.frame }, dangerOf(scouttm.DANGERS[1]))
			assert.same({ cell(3, 2), "danger" }, { scout.targetCell, scout.alarm })
			scouttm:scoutAlarms(world.frame)
			assert.same({ cell(1, 3), 1 }, { scout.targetCell, scouttm.SCOUT_ENDS.danger })
			scouttm:ScoutSeen(900, ARMED, 640, 384, world.frame) -- known when it picked again
			assert.equal(1, #scouttm.DANGERS)
		end)

		it("ScoutHit: a danger of DANGER_HIT where the attacker is, or the scout", function()
			world.ages[cell(3, 2)] = 5000
			pick()
			SgoTeam.place(world, 950, "armpw", 1, 700, 500, SgoTeam.ENEMY_TEAM)
			scouttm:ScoutHit(scout, SgoTeam.engineUnit(world, 950))
			assert.same({ 950, scout, 700, 500, DANGER_HIT, world.frame }, dangerOf(scouttm.DANGERS[1]))
			scouttm:ScoutHit(scout, nil)
			assert.same({ 100, 100 }, { scouttm.DANGERS[2].x, scouttm.DANGERS[2].z })
			world.units[scout.id] = nil
			scouttm:ScoutHit(scout, nil)
			assert.equal(2, #scouttm.DANGERS)
		end)

		describe("the picks for a danger", function()
			local picks ---@type integer
			local ARMED = { THREAT = { G = 10 }, RANGE = { G = 100 } }

			local function alarms()
				world.frame = world.frame + HUNT
				scouttm:scoutAlarms(world.frame)
			end

			before_each(function()
				world.ai.alliesam.InBase = function()
					return false
				end
				world.ages[cell(3, 2)] = 5000
				pick()
				picks = 0
				local pickCell = scouttm.pickCell
				scouttm.pickCell = function(...)
					picks = picks + 1
					return pickCell(...)
				end
			end)

			it("two dangers in one frame: one pick, that knows both", function()
				world.frame = world.frame + 1
				scouttm:ScoutSeen(900, ARMED, 200, 100, world.frame)
				scouttm:ScoutSeen(901, ARMED, 100, 400, world.frame)
				assert.same({ 0, 2 }, { picks, #scouttm.DANGERS })
				alarms()
				alarms()
				assert.same({ 1, 1 }, { picks, scouttm.SCOUT_ENDS.danger })
				assert.is_true(scouttm:knownDanger(scout, 200, 100))
				assert.is_true(scouttm:knownDanger(scout, 100, 400))
			end)

			it("hit again in a danger it knows: one pick; once that danger is over, another", function()
				world.frame = world.frame + 1
				scouttm:ScoutHit(scout, nil)
				alarms()
				scouttm:ScoutHit(scout, nil)
				alarms()
				assert.same({ 1, 1 }, { picks, #scouttm.DANGERS })
				scouttm:endDangers(scout, 100, 100, "home")
				scouttm:ScoutHit(scout, nil)
				alarms()
				assert.equal(2, picks)
			end)

			it("a new danger 30 frames after the last one: another pick", function()
				scouttm:ScoutSeen(900, ARMED, 200, 100, world.frame)
				alarms()
				alarms()
				scouttm:ScoutSeen(901, ARMED, 100, 400, world.frame)
				alarms()
				assert.equal(2, picks)
			end)

			it("hit in an attack, in a danger it knows too: the attack ends", function()
				danger(100, 100, 100)
				enemy(901, "armck", 600, 100, "con")
				scouttm:aggress(scout, 901, world.frame)
				scouttm:ScoutHit(scout, nil)
				assert.equal(901, scout.aggress)
				alarms()
				assert.same({ false, 1, 1 }, { scout.aggress, scouttm.AGGRESS_ENDS.hit, picks })
			end)

			it("no attack starts between a danger and the pick for it", function()
				enemy(901, "armck", 600, 100, "con")
				scouttm:scoutDanger(scout, "danger")
				scouttm.scoutPreyLook = -math.huge
				scouttm:turnScouts(world.frame)
				assert.same({ false, "danger" }, { scout.aggress, scout.alarm })
				alarms()
				scouttm.scoutPreyLook = -math.huge
				scouttm:turnScouts(world.frame)
				assert.equal(901, scout.aggress)
			end)
		end)

		it("on a leak: no danger more inside one there is, of an enemy seen or that hits it", function()
			local ARMED = { THREAT = { G = 10 }, RANGE = { G = 100 } }
			scout.leak = {}
			for _ = 1, 3 do -- the enemies of the group, one after the other
				world.frame = world.frame + 15
				scouttm:ScoutSeen(900, ARMED, 300, 100, world.frame)
				scouttm:ScoutHit(scout, nil)
			end
			assert.equal(1, #scouttm.DANGERS)
			scouttm:EnemyDead(900)
			scouttm:ScoutHit(scout, nil)
			assert.equal(world.frame, scouttm.DANGERS[#scouttm.DANGERS].frame)
		end)

		it("scoutDanger: a radar plane looks at its point again, one on the trip of a push goes on", function()
			scout.radarPlane, scout.radarLook = true, 50
			scouttm:scoutDanger(scout, "hit")
			assert.equal(0, scout.radarLook)
			scout.radarPlane, scout.pushTrip = false, true
			scouttm:scoutDanger(scout, "hit")
			assert.is_nil(scout.alarm)
		end)
	end)

	-- order 134, 2 (pandaro): away from the mobile enemies that are about to have it in range, on a map of 16 x 12 cells
	describe("the flight", function()
		local RANGE, REACH = 300, 300 + 200 -- of the enemies here, and with DANGER_MARGIN
		local X, Z = 2048, 1536 -- where the scout is

		-- an armed enemy in sight, that moves, at dx, dz from the place of the scout
		local function armed(id, dx, dz)
			local ENEMY = enemy(id, "armpw", X + dx, Z + dz)
			ranged(ENEMY, RANGE)
			return ENEMY
		end

		local function to(id, dx, dz)
			world.units[id].x, world.units[id].z = X + dx, Z + dz
		end

		local function hunt()
			world.frame = world.frame + HUNT
			scouttm:scoutAlarms(world.frame)
		end

		local function plan()
			world.frame = world.frame + HUNT
			scouttm:turnScouts(world.frame)
		end

		-- the way of the last MOVE of the scout, of length 1
		local function way()
			local order = world.orders[#world.orders]
			local dx, dz = order.params[1][1] - X, order.params[1][3] - Z
			local length = math.sqrt(dx * dx + dz * dz)
			assert.same({ scout.id, CMD.MOVE, 1 }, { order.unit, order.commands[1], #order.commands })
			return dx / length, dz / length
		end

		before_each(function()
			world.env.DebugGM.BLACKBOX = true
			world.sideX, world.sideZ = 16, 12
			world.grid:Init()
			world.starts[SgoTeam.TEAM] = nil
			for i = 1, world.grid.gridArea do
				world.ages[i] = 0
			end
			world.ages[cell(14, 6)] = 5400
			world.units[scout.id].x, world.units[scout.id].z = X, Z
			pick()
			assert.equal(cell(14, 6), scout.targetCell)
		end)

		it("an enemy in sight long since that comes closer: it flees once it is about to have it in range", function()
			armed(900, 100, REACH + 500)
			scouttm:ScoutSeen(900, world.enemies[1].UNIT, X + 100, Z + REACH + 500, world.frame)
			plan()
			hunt()
			assert.same({ cell(14, 6), false }, { scout.targetCell, scout.FLIGHT.on })
			to(900, 0, REACH + 1)
			plan()
			hunt()
			assert.same({ cell(14, 6), false, 0 }, { scout.targetCell, scout.FLIGHT.on, #scouttm.DANGERS })
			to(900, 0, REACH - 1)
			hunt()
			assert.same({ nil, true, 1 }, { scout.targetCell, scout.FLIGHT.on, scouttm.SCOUT_ENDS.danger })
			local wayX, wayZ = way()
			assert.near(0, wayX, 1e-6)
			assert.near(-1, wayZ, 1e-6)
			local text = " flight event=start scout=%d+ def=armflea enemy=900 by=armpw enemies=1 x=2048 z=1536"
			assert.equal(1, #M.lines(text .. " distance=499 reach=500 leak=0$"))
		end)

		it("two enemies: away from both, more from the one closer to its fire", function()
			armed(900, 0, RANGE + 20) -- 180 within its reach
			armed(901, RANGE + 140, 0) -- 60 within
			plan()
			hunt()
			local wayX, wayZ = way()
			assert.near(3, wayZ / wayX, 1e-6)
			assert.is_true(wayX < 0)
			assert.same({ 900, 2 }, { scout.FLIGHT.id, #scouttm.DANGERS })
		end)

		it("one that shoots farther counts by its fire, not by where it is", function()
			armed(900, 0, 400) -- 100 within its reach
			ranged(armed(901, 600, 0), 600) -- 200 within
			plan()
			hunt()
			local wayX, wayZ = way()
			assert.near(2, wayX / wayZ, 1e-6)
		end)

		it("a tower, a wall or another enemy behind it: aside, not into it", function()
			local behind = cell(8, 5)
			local function aside(n)
				local wayX, wayZ = way()
				assert.is_true(math.abs(wayX) > 0.7 and wayZ < 0.1, n)
				scouttm:endFlight(scout, "push", world.frame)
			end
			to(scout.id, 0, 0)
			armed(900, 0, 400)
			for i = 1, world.grid.gridArea do -- the three rows behind the scout
				local column, row = world.grid:IndexToGrid(i)
				world.threat[i] = (row < 6 and column > 7 and column < 10) and 1 or nil
			end
			assert.equal(1, world.threat[behind])
			plan()
			hunt()
			aside("tower")
			world.threat = {}
			local reachable = world.ai.mapgm.Reachable
			world.ai.mapgm.Reachable = function(_, _, _, _, _, z)
				return z > Z - 60
			end
			hunt()
			aside("wall")
			world.ai.mapgm.Reachable = reachable
			armed(901, 0, -REACH - 10) -- it has not the scout within its reach
			hunt()
			aside("enemy")
		end)

		it("no way out: it picks again, once, as for any danger", function()
			armed(900, 0, 400)
			world.ai.mapgm.Reachable = function(_, _, _, _, x, z)
				return x > X + 2000 or math.abs(x - X) < 1 and math.abs(z - Z) < 1
			end
			local picks, pickCell = 0, scouttm.pickCell
			scouttm.pickCell = function(...)
				picks = picks + 1
				return pickCell(...)
			end
			plan()
			hunt()
			hunt()
			assert.same({ 1, false, 1 }, { picks, scout.FLIGHT.on, scouttm.SCOUT_ENDS.danger })
		end)

		it("no way open any more while it flees: the flight is over, and it picks again", function()
			armed(900, 0, 400)
			plan()
			hunt()
			assert.is_true(scout.FLIGHT.on)
			local flightOpen = scouttm.flightOpen
			scouttm.flightOpen = function()
				return false
			end
			hunt()
			assert.same({ false, frame = world.frame }, { scout.FLIGHT.on, frame = scout.TRIP.frame })
			assert.equal(1, #M.lines(" flight event=end .* how=shut "))
			hunt() -- the enemy is known: it goes on
			assert.is_false(scout.FLIGHT.on)
			scouttm.flightOpen = flightOpen
			hunt()
			assert.is_true(scout.FLIGHT.on)
		end)

		it("out of the reach of all: it picks again; the line of the end", function()
			armed(900, 0, 400)
			plan()
			hunt()
			local orders = #world.orders
			plan() -- no cell and no prey while it flees
			hunt()
			assert.same({ true, nil, orders + 1 }, { scout.FLIGHT.on, scout.targetCell, #world.orders })
			world.units[scout.id].z = Z - 101
			hunt()
			assert.same({ false, cell(14, 6) }, { scout.FLIGHT.on, scout.targetCell })
			assert.equal(
				1,
				#M.lines(" flight event=end scout=%d+ enemy=900 how=away frames=45 far=101 distance=501 leak=0$")
			)
		end)

		it("the end: its enemy out of sight, dead, or the scout dead", function()
			for _, CASE in ipairs({
				{
					"lost",
					function()
						world.enemies[1].set = "radar"
					end,
				},
				{
					"killed",
					function()
						world.units[900], world.enemies[1] = nil, nil
					end,
				},
				{
					"dead",
					function()
						scout:OwnerDead()
					end,
				},
			}) do
				armed(900, 0, 400)
				plan()
				hunt()
				assert.is_true(scout.FLIGHT.on)
				CASE[2]()
				hunt()
				assert.is_false(scout.FLIGHT.on)
				assert.equal(1, #M.lines(" flight event=end .* how=" .. CASE[1] .. " "))
				world.enemies[1] = nil
			end
		end)

		it("not in an attack, on the trip of a push, nor from one unarmed or a building; not a plane", function()
			armed(900, 0, 400)
			plan()
			scout.aggress = 901
			hunt()
			assert.is_false(scout.FLIGHT.on)
			scout.aggress, scout.pushTrip = false, true
			hunt()
			assert.is_false(scout.FLIGHT.on)
			scout.pushTrip = false
			local UNIT = world.enemies[1].UNIT
			for _, OTHER in ipairs({ { THREAT = { G = 0 } }, { isImmobile = true } }) do
				world.enemies[1].UNIT = setmetatable(OTHER, { __index = UNIT })
				plan()
				hunt()
				assert.is_false(scout.FLIGHT.on)
			end
			world.enemies[1].UNIT = UNIT
			assert.is_true(scouttm:isClose(scout, X, Z))
			scout.UNIT = setmetatable({ mtype = "air" }, { __index = scout.UNIT })
			assert.is_false(scouttm:isClose(scout, X, Z))
		end)

		it("with no enemy close the hunt does not look at the enemies", function()
			armed(900, 0, REACH + SIGHT + 1)
			plan()
			local looks, InSight = 0, world.ai.enemyam.InSight
			world.ai.enemyam.InSight = function(...)
				looks = looks + 1
				return InSight(...)
			end
			hunt()
			assert.same({ 0, false }, { looks, scout.close })
			to(900, 0, REACH + SIGHT - 1)
			scouttm:ScoutSeen(900, world.enemies[1].UNIT, X, Z + REACH + SIGHT - 1, world.frame)
			hunt()
			assert.same({ 1, true }, { math.min(looks, 1), scout.close })
		end)
	end)

	describe("the aggression", function()
		it("preyFor: a prey within the sight of the scout times 1 + push, the prey before the closest", function()
			sighted(true, true)
			world.seen = 1 -- all is known: no push
			ranged(enemy(900, "armpw", 300, 100, "raider"), 100) -- under the 140 of the flea
			enemy(901, "armck", 600, 100, "con")
			assert.is_true(scouttm:preyFor(scout, 100, 100, world.frame))
			assert.equal(901, scout.aggress)
			scouttm:endAggress(scout, "killed", world.frame)
			world.enemies[2] = nil
			assert.is_true(scouttm:preyFor(scout, 100, 100, world.frame))
			assert.equal(900, scout.aggress)
			scouttm:endAggress(scout, "killed", world.frame)
			world.units[900].x = 100 + SIGHT + 1
			assert.is_false(scouttm:preyFor(scout, 100, 100, world.frame))
			sighted(false, false)
			world.seen = 0 -- nothing is known, and nobody else asks ScoutWant
			assert.is_false(scouttm:preyFor(scout, 100, 100, world.frame))
			world.frame = world.frame + SCOUT_LOOK_FRAMES
			assert.is_true(scouttm:preyFor(scout, 100, 100, world.frame))
			scouttm:endAggress(scout, "killed", world.frame)
			sighted(true, true)
			world.seen, world.frame = 1, world.frame + SCOUT_LOOK_FRAMES
			assert.is_false(scouttm:preyFor(scout, 100, 100, world.frame))
			scout.UNIT = setmetatable({ sightDistance = SIGHT + 10 }, { __index = scout.UNIT }) -- a scout that sees farther
			assert.is_true(scouttm:preyFor(scout, 100, 100, world.frame))
		end)

		-- order 103, 6 (pandaro): only if it hits without being hit
		it(
			"hitsSafe: a prey of a shorter range, with no other enemy that reaches where the scout fires from",
			function()
				local function safe()
					world.frame = world.frame + 1
					local ENEMY = world.enemies[1]
					return scouttm:hitsSafe(scout, 100, 100, 901, ENEMY.UNIT, ENEMY.x, ENEMY.z)
				end
				local PREY = enemy(901, "armck", 600, 100, "con")
				assert.is_true(safe())
				ranged(PREY, 140)
				assert.is_false(safe())
				ranged(PREY, 139)
				assert.is_true(safe()) -- it fires from 460: the prey itself does not count
				local OTHER = enemy(902, "armpw", 460, 100 + 215)
				assert.is_false(safe()) -- its range is 180, 216 with the fade
				OTHER.z = 100 + 217
				assert.is_true(safe())
				OTHER.x, OTHER.z = 100, 200 -- where the scout is now
				assert.is_true(safe())
				PREY.x = 240 -- within its range: it fires from there
				assert.is_false(safe())
			end
		)

		it("preyFor: not a plane, an object, one out of sight, nor one given up", function()
			local ENEMY = enemy(900, "armck", 300, 100, "con")
			for _, CHANGE in ipairs({
				{ "set", "radar" },
				{ "UNIT", { category = "object" } },
				{ "UNIT", { mtype = "air" } },
			}) do
				local key, value = CHANGE[1], CHANGE[2]
				local before = ENEMY[key]
				ENEMY[key] = value
				assert.is_false(scouttm:preyFor(scout, 100, 100, world.frame), key)
				ENEMY[key] = before
			end
			scouttm.PREY_LEFT[900] = scout
			assert.is_false(scouttm:preyFor(scout, 100, 100, world.frame))
			building(950, "armmex", 500, 100, "mex")
			scouttm.PREY_LEFT[950] = scout
			assert.is_false(scouttm:preyFor(scout, 100, 100, world.frame))
			scouttm.PREY_LEFT[900] = nil
			assert.is_true(scouttm:preyFor(scout, 100, 100, world.frame))
		end)

		describe("a prey that one scout left", function()
			local other ---@type table a second scout

			-- by goes to a cell and gets there, its prey out of the look of the turn
			local function trip(by)
				world.ages[cell(3, 2)] = 5000
				world.ai.scoutedam.ARRIVED = {}
				assert.is_true(scouttm:pickCell(by, by:Position()))
				world.units[by.id].x, world.units[by.id].z = by.targetX, by.targetZ
				world.frame = world.frame + 1
				scouttm.scoutPreyLook = world.frame
				scouttm:turnScouts(world.frame)
			end

			local function open()
				local taken = scouttm:preyFor(other, 100, 100, world.frame)
				if taken then
					assert.equal(900, other.aggress)
				end
				return taken
			end

			before_each(function()
				other = M.unit("armflea", 100, 100)
				enemy(900, "armck", 300, 100, "con")
				scouttm:aggress(scout, 900, world.frame)
				scouttm:endAggress(scout, "hit", world.frame)
			end)

			it("is closed to every scout, however long", function()
				world.frame = world.frame + 100000
				assert.is_false(scouttm:preyFor(scout, 100, 100, world.frame))
				assert.is_false(open())
			end)

			it("opens to all when the one that left it arrives at a cell, not when another does", function()
				trip(other)
				assert.same({ [900] = scout }, scouttm.PREY_LEFT)
				assert.is_false(open())
				trip(scout)
				assert.is_true(open())
			end)

			it("of a scout dead waits for the next one that picks to arrive", function()
				scout:OwnerDead()
				assert.is_false(open())
				trip(other)
				assert.same({}, scouttm.PREY_LEFT)
				assert.is_true(open())
			end)

			it("of a scout on a leak passes to the next one that picks", function()
				scout.leak = {}
				scouttm:pickCell(other, 100, 100)
				assert.equal(other, scouttm.PREY_LEFT[900])
			end)

			it("is closed too if the scout dies in the attack", function()
				scouttm.PREY_LEFT = {}
				scouttm:aggress(scout, 900, world.frame)
				scout:OwnerDead()
				assert.equal(scout, scouttm.PREY_LEFT[900])
				assert.is_false(open())
			end)

			it("is forgotten when it dies, and one already dead is not marked", function()
				scouttm:UnitDead(SgoTeam.engineUnit(world, 900))
				assert.same({}, scouttm.PREY_LEFT)
				scouttm:aggress(scout, 900, world.frame)
				world.units[900] = nil
				scouttm:endAggress(scout, "danger", world.frame)
				assert.same({}, scouttm.PREY_LEFT)
			end)
		end)

		it("of two preys left none is taken again before the arrival", function()
			enemy(900, "armck", 300, 100, "con")
			enemy(901, "armck", 400, 100, "con")
			for _, id in ipairs({ 900, 901 }) do
				assert.is_true(scouttm:preyFor(scout, 100, 100, world.frame))
				assert.equal(id, scout.aggress)
				scouttm:endAggress(scout, "vain", world.frame)
			end
			assert.is_false(scouttm:preyFor(scout, 100, 100, world.frame))
			assert.same({ [900] = scout, [901] = scout }, scouttm.PREY_LEFT)
		end)

		it("a timeout does not clear the preys left; no time does", function()
			enemy(900, "armck", 300, 100, "con")
			scouttm:aggress(scout, 900, world.frame)
			scouttm:endAggress(scout, "gone", world.frame)
			world.ages[cell(3, 2)] = 5000
			pick()
			world.frame = scout.timeout + 100000
			scouttm:turnScouts(world.frame)
			assert.equal(1, scouttm.SCOUT_ENDS.timeout)
			assert.same({ false, { [900] = scout } }, { scout.aggress, scouttm.PREY_LEFT })
		end)

		it("preyFor: a building of the economy alive, the closest of the prey", function()
			building(950, "armmex", 500, 100, "mex")
			building(951, "armsolar", 300, 100, "solar")
			building(952, "armllt", 200, 1600, "turret") -- far from the place it fires from
			enemy(900, "armck", 400, 100, "con")
			assert.is_true(scouttm:preyFor(scout, 100, 100, world.frame))
			assert.same({ 951, "armsolar" }, { scout.aggress, scout.TRIP.prey })
		end)

		it("aggress: its trip ends, its cell is free, ATTACK with no timeout", function()
			world.ages[cell(3, 2)] = 5000
			pick()
			enemy(901, "armck", 600, 100, "con")
			scouttm:aggress(scout, 901, world.frame)
			assert.same(
				{ 901, world.frame, math.huge, math.huge },
				{ scout.aggress, scout.aggressLook, scout.aggressFar, scout.aggressHealth }
			)
			assert.same(
				{ 1, nil, {} },
				{ scouttm.SCOUT_ENDS.aggress, scout.targetCell, world.ai.signalsam.SCOUT_CELLS }
			)
			local order = world.orders[#world.orders]
			assert.same({ CMD.ATTACK, 901, "1-1" }, { order.commands[1], order.params[1][1], order.method })
			assert.is_nil(order.timeout)
		end)

		it("turnAggress: killed, gone from sight, weak at a look; endAggress keeps the prey left", function()
			world.env.DebugGM.BLACKBOX = true
			local ENEMY = enemy(901, "armck", 600, 100, "con")
			local frame = world.frame
			scouttm:aggress(scout, 901, frame)
			scouttm:turnAggress(scout, 100, 100, frame + 1)
			assert.equal(901, scout.aggress)
			ENEMY.set = "radar"
			scouttm:turnAggress(scout, 100, 100, frame + 1)
			assert.same({ false, 1 }, { scout.aggress, scouttm.AGGRESS_ENDS.gone })
			assert.same({ [901] = scout }, scouttm.PREY_LEFT)
			ENEMY.set = "los"
			scouttm:aggress(scout, 901, frame)
			enemy(902, "armpw", 500, 100)
			world.frame = world.frame + 1
			scouttm:turnAggress(scout, 100, 100, frame + SCOUT_LOOK_FRAMES - 1)
			assert.equal(901, scout.aggress)
			scouttm:turnAggress(scout, 100, 100, frame + SCOUT_LOOK_FRAMES)
			assert.equal(1, scouttm.AGGRESS_ENDS.weak)
			scouttm:aggress(scout, 901, frame)
			world.units[901] = nil
			scouttm.PREY_LEFT[901] = nil
			scouttm:turnAggress(scout, 100, 100, frame + 1)
			assert.same({ 1, nil }, { scouttm.AGGRESS_ENDS.killed, scouttm.PREY_LEFT[901] })
			assert.equal(
				1,
				#M.lines(" scout scout=%d+ def=armflea kind=aggress prey=armck id=901 frames=1 how=killed push=1.00$")
			)
		end)

		describe("goes on while it gains", function()
			local frame ---@type integer of the last look

			-- the next look, with the scout at x
			local function look(x)
				frame = frame + SCOUT_LOOK_FRAMES
				scouttm:turnAggress(scout, x, 100, frame)
			end

			before_each(function()
				enemy(901, "armck", 600, 100, "con")
				frame = world.frame
				scouttm:aggress(scout, 901, frame)
				look(100) -- the first look always gains
				assert.equal(901, scout.aggress)
			end)

			it("closer to its prey, that loses no health", function()
				look(110)
				look(120)
				assert.equal(901, scout.aggress)
			end)

			it("the prey loses health, however long it takes", function()
				look(500) -- within its range of 140: it gets no closer to firing
				for health = 99, 80, -1 do
					world.units[901].health = health
					look(500)
					assert.equal(901, scout.aggress)
				end
			end)

			it("neither: vain, and the prey is left", function()
				look(500)
				look(510)
				assert.same({ false, 1 }, { scout.aggress, scouttm.AGGRESS_ENDS.vain })
				assert.same({ [901] = scout }, scouttm.PREY_LEFT)
			end)

			it("a prey that gets away, or that is repaired, is left", function()
				world.units[901].x = 700
				look(110)
				assert.is_false(scout.aggress)
				world.units[901].x, world.units[901].health = 600, 50
				scouttm:aggress(scout, 901, frame)
				look(500)
				world.units[901].health = 60
				look(500)
				assert.equal(2, scouttm.AGGRESS_ENDS.vain)
			end)

			it("the health of a building out of sight is not known: only the distance counts", function()
				building(950, "armmex", 600, 100, "mex")
				world.units[950].hidden = true
				scouttm:aggress(scout, 950, frame)
				look(100)
				look(200)
				assert.equal(950, scout.aggress)
				world.units[950].health = 50
				look(200)
				assert.equal(1, scouttm.AGGRESS_ENDS.vain)
			end)
		end)
	end)

	describe("how many scouts", function()
		-- the area of ScoutWant, asked again
		local function area()
			scouttm.scoutWantFrame = -math.huge
			scouttm:ScoutWant()
			return scouttm.scoutArea
		end

		it(
			"the area seen is from the base centre (none only without a start); 0 without; of a bot without scouts",
			function()
				local asked = "" ---@type string
				world.ai.scoutedam.SeenShare = function(_, mtype, x, z)
					asked = string.format("%s %d %d", mtype, x, z)
					return world.seen
				end
				world.seen = 0.3
				world.ai.alliesam.Base = function() end
				assert.equal(0, area())
				world.ai.alliesam.Base = function()
					return 300, 200
				end
				assert.equal(0.3, area())
				assert.same({ scout.UNIT, "" }, { world.ai.controlam.knownUnit, asked })
				scouttm.SCOUTS = {}
				world.seen = 0.6
				assert.equal(0.6, area())
				assert.equal("bot 300 200", asked)
			end
		)

		it("scoutType: the first scout on the ground, a plane only if all of them fly, nil without scouts", function()
			local PLANE, OTHER = { mtype = "air" }, { mtype = "air" }
			scouttm.SCOUTS = { { UNIT = PLANE }, { UNIT = OTHER }, scout, { UNIT = { mtype = "veh" } } }
			assert.equal(scout.UNIT, scouttm:scoutType())
			scouttm.SCOUTS = { { UNIT = PLANE }, { UNIT = OTHER } }
			assert.equal(OTHER, scouttm:scoutType())
			scouttm.SCOUTS = {}
			assert.is_nil(scouttm:scoutType())
		end)

		it(
			"ScoutWant: SCOUTS_BASE + SCOUTS_PUSH while nothing is known, again every SCOUT_LOOK_FRAMES; Known",
			function()
				sighted(false, false)
				world.seen = 0
				scouttm.scoutWantFrame = -math.huge
				assert.equal(3 + 4, scouttm:ScoutWant())
				assert.same({ 0, 1 }, { scouttm:Known(), scouttm.scoutPush })
				sighted(true, true)
				world.seen = 1
				assert.equal(3 + 4, scouttm:ScoutWant())
				world.frame = world.frame + SCOUT_LOOK_FRAMES
				assert.equal(3, scouttm:ScoutWant())
				assert.equal(1, scouttm:Known())
			end
		)

		-- order 151 (pandaro)
		it(
			"ScoutWant: fewer with the metal of the raiders alive, half with as much, never under SCOUTS_LEAST",
			function()
				sighted(true, true)
				world.seen = 1
				local raiders = 0
				world.ai.raidertm.RaidersAlive = function()
					return raiders, 9
				end
				local function want(metal)
					raiders, scouttm.scoutWantFrame = metal, -math.huge
					return scouttm:ScoutWant()
				end
				local cost = scout.UNIT.metalCost
				assert.equal(3, want(0))
				assert.equal(3 / 2, want(3 * cost))
				assert.is_near(3 * 3 / 4, want(cost), 1e-9)
				assert.equal(1, want(100 * cost))
				scouttm.scoutCost = nil -- no scout was ever there: as before
				assert.equal(3, want(100 * cost))
			end
		)
	end)

	describe("the record", function()
		it("endScoutTrip: once a trip, its line; ScoutEndsText of the trips and of the attacks", function()
			world.env.DebugGM.BLACKBOX = true
			world.ages[cell(3, 2)] = 5000
			pick()
			scouttm:endScoutTrip(scout, "timeout", world.frame + 30)
			scouttm:endScoutTrip(scout, "timeout", world.frame + 30)
			assert.equal(
				1,
				#M.lines(
					" scout scout=%d+ def=armflea kind=cell cell=%d+ x=640 z=384 value=5000 road=%d+ frames=30 how=timeout push=%d.%d%d roads=1$"
				)
			)
			scouttm.AGGRESS_ENDS.weak = 2
			assert.equal(
				"arrived:0,danger:0,hit:0,timeout:1,aggress:0,dead:0,push:0,leak:0;killed:0,gone:0,vain:0,danger:0,hit:0,dead:0,weak:2,push:0,leak:0",
				scouttm:ScoutEndsText()
			)
		end)

		it("knowLine: what we know, the scouts, the radars and the part of the map they cover", function()
			world.env.DebugGM.BLACKBOX = true
			-- a radar of the register, of 2000 elmos, out of the map to the west: it reaches the first column (3 cells of 12)
			SgoTeam.place(world, 600, "armrad", 1, -1700, 128)
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM } -- the radars of the alliance (order 43)
			world.meanAge = 3000
			world.ai.scoutedam.Unscouted = function()
				return 0.25
			end
			scouttm:knowLine(world.frame)
			assert.equal(
				1,
				#M.lines(
					" know area=.* age=100 unscouted=0.25 want=.* before=.* raiders=0 scouts=1 loss=0.00 dangers=0 radars=1 radar_cover=0.250 arrived:0,"
				)
			)
			world.DEFS[world.ids.armrad].radarDistance = 600 -- too short to be a radar of the cover
			scouttm:knowLine(world.frame)
			assert.equal(1, #M.lines(" know .* radars=0 radar_cover=0.000 "))
		end)

		it("knowLine tells the last ScoutWant of the game and does not ask it again", function()
			world.env.DebugGM.BLACKBOX = true
			world.ai.scoutedam.Unscouted = function()
				return 0
			end
			local part = 0.25
			world.ai.controlam.KnownPart = function()
				return part, part, part
			end
			local wanted = scouttm.scoutWantFrame
			scouttm:knowLine(world.frame)
			assert.equal(wanted, scouttm.scoutWantFrame)
			assert.equal(1, #M.lines(" know area=0.00 sight=0.00 known=0.00 .* want=7.0 before=7.0 "))
			scouttm.scoutWantFrame = -math.huge
			assert.equal(6, scouttm:ScoutWant())
			world.frame, part = world.frame + SCOUT_LOOK_FRAMES, 1
			scouttm:knowLine(world.frame)
			assert.equal(1, #M.lines(" know area=0.25 sight=0.25 known=0.25 .* want=6.0 before=6.0 "))
			assert.equal(1, scouttm:Known())
		end)
	end)
end)

-- the module, with the turn of the army
describe("SGO ScoutTM", function()
	local TIMEOUT_MARGIN = 300
	local world ---@type table
	local scouttm ---@type table

	local M ---@type table the military world of SgoTeam and its helpers
	local cell, newBlob, unit, army, ordersOf, turn, fightsTo, moveTo
	local atBase, squadOf, lines, membersOf, seen
	local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z

	before_each(function()
		M = SgoTeam.military()
		world, scouttm = M.world, M.scouttm
		cell, newBlob, unit, army, ordersOf, turn, fightsTo, moveTo =
			M.cell, M.newBlob, M.unit, M.army, M.ordersOf, M.turn, M.fightsTo, M.moveTo
		atBase, squadOf, lines, membersOf, seen = M.atBase, M.squadOf, M.lines, M.membersOf, M.seen
	end)

	describe("the scouts", function()
		it("are also the units of the army that LabsTM made for a lot of scouts (AlliesAM)", function()
			local scoutID = M.nextID + 1
			world.ai.alliesam.PurposeOfUnit = function(_, _, unitID)
				return unitID == scoutID and "scout" or nil
			end
			local scout = unit("armpw")
			local other = unit("armpw")
			assert.same({ true, false }, { scout.isScout, other.isScout })
			assert.same({ scout }, scouttm.SCOUTS)
			assert.is_nil(scout.squad)
		end)

		it("as a radar plane flies over the line, back toward the base out of the antiair", function()
			world.env.DebugGM.BLACKBOX = true
			local scout = unit("armflea", 100, 100)
			scout.radarPlane = true
			world.ai.tactictm.ClosestFront = function() -- the point of the line closest to the enemy
				return 896, 640
			end
			world.ai.alliesam.Base = function()
				return 128, 128
			end
			world.threat[cell(4, 3)] = 100 -- the antiair at the front: a step of RADAR_BACK back, of three
			turn()
			local order = world.orders[#world.orders]
			assert.same({ CMD.MOVE, 640 }, { order.commands[1], order.params[1][1] })
			assert.near(128 + 512 * 2 / 3, order.params[1][3], 1e-9)
			assert.is_nil(scout.targetCell) -- no cell to scout
			assert.equal(1, #lines("^%[SGO bb%] %d+ 1 radar unit=%d+ name=armflea x=640 z=469 back=1$"))
			world.threat[cell(4, 3)] = nil
			local count = #world.orders
			turn()
			assert.equal(count, #world.orders) -- not before RADAR_LOOK_FRAMES
			scouttm:scoutDanger(scout, "hit")
			turn()
			assert.same(
				{ 896, 640 },
				{ world.orders[#world.orders].params[1][1], world.orders[#world.orders].params[1][3] }
			)
		end)

		it("goes to the cell seen the longest time ago, as MOVE with a timeout", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(2, 2)] = 3000
			turn()
			assert.equal(cell(3, 2), scout.targetCell)
			local order = world.orders[1]
			assert.equal(CMD.MOVE, order.commands[1])
			assert.same({ 640, 384 }, { order.params[1][1], order.params[1][3] })
			assert.equal(scout.timeout, order.timeout)
			assert.is_true(order.timeout > world.frame + TIMEOUT_MARGIN)
		end)

		it("takes the closest of the cells that nobody has seen for as long", function()
			local scout = unit("armflea", 900, 100)
			world.ages[cell(1, 3)] = 5000
			world.ages[cell(4, 3)] = 5000
			turn()
			assert.equal(cell(4, 3), scout.targetCell)
		end)

		it("skips the cells with threat or out of its reach", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(2, 3)] = 5000
			world.ages[cell(3, 3)] = 4000
			world.ages[cell(4, 3)] = 3000
			world.threat[cell(2, 3)] = 100
			world.unreachable["640 640"] = true
			turn()
			assert.equal(cell(4, 3), scout.targetCell)
		end)

		it("goes to a cell that no other scout goes to", function()
			local first = unit("armflea", 100, 100)
			local second = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(4, 3)] = 4000
			turn()
			assert.is_nil(second.targetCell) -- one pick a step
			turn(world.env.Schedule.STEP - 1)
			assert.is_nil(second.targetCell)
			turn(1)
			assert.equal(cell(3, 2), first.targetCell)
			assert.equal(cell(4, 3), second.targetCell)
		end)

		it("goes on to another cell when it arrives, and when its order is dropped", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(4, 3)] = 4000
			turn()
			assert.equal(cell(3, 2), scout.targetCell)
			world.units[scout.id].x, world.units[scout.id].z = 640, 384
			world.ages[cell(3, 2)] = 0
			turn(world.env.Schedule.STEP)
			assert.equal(cell(4, 3), scout.targetCell)
			assert.equal(1, scouttm.scouted)
			turn(scout.timeout - world.frame)
			assert.equal(2, #world.orders)
			turn(world.env.Schedule.STEP) -- over, and the pick of the next step
			assert.equal(3, #world.orders)
		end)

		it("are wanted as 3 + 4 * (1 - what we know): area reached seen, commanders and labs seen", function()
			world.ai.enemyam.ENEMY_LIST = { SgoTeam.ENEMY_TEAM }
			local commander, lab = false, false
			world.ai.enemyam.Sighted = function()
				return commander, lab
			end
			world.seen = 0
			assert.equal(7, scouttm:ScoutWant())
			world.frame = world.frame + 60
			world.seen, commander = 0.4, true -- known (0.5 + 0.5 / 0.9) / 2
			assert.near(3 + 4 * (1 - (0.5 + 0.5 / 0.9) / 2), scouttm:ScoutWant(), 1e-9)
			world.frame = world.frame + 60
			world.seen, lab = 0.9, true
			assert.equal(3, scouttm:ScoutWant())
			assert.equal(1, scouttm:Known())
		end)

		it("are wanted fewer when they die: divided by 1 + the scouts dead lately over the scouts alive", function()
			world.ai.enemyam.ENEMY_LIST = { SgoTeam.ENEMY_TEAM }
			world.ai.enemyam.Sighted = function()
				return false, false
			end
			world.seen = 0
			local scouts = { unit("armflea", 100, 100), unit("armflea", 100, 100), unit("armflea", 100, 100) }
			scouts[1]:OwnerDead()
			scouts[2]:OwnerDead()
			world.frame = world.frame + 60
			assert.near(7 / (1 + 2 / 1), scouttm:ScoutWant(), 1e-9) -- 2 dead, 1 alive
			world.frame = world.frame + 3600 -- SCOUT_LOSS_FRAMES later
			assert.equal(7, scouttm:ScoutWant())
			local Cross = world.Cross
			world.threat[cell(2, 2)] = 5
			assert.same({ true, false }, { Cross(cell(1, 1)), Cross(cell(2, 2)) }) -- the area: the cells without threat
		end)

		it("leaves its cell to the others when it dies", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			turn()
			scout:OwnerDead()
			assert.is_nil(world.ai.signalsam.SCOUT_CELLS[cell(3, 2)])
			assert.equal(0, #scouttm.SCOUTS)
		end)

		it(
			"takes a cell where the enemy comes from, or in a zone with a building of the enemy, over an older one",
			function()
				local scout = unit("armflea", 100, 100)
				world.ages[cell(2, 2)] = 1000
				world.ages[cell(3, 2)] = 1000
				world.ages[cell(4, 3)] = 1600
				turn()
				assert.equal(cell(2, 2), scout.targetCell) -- the closest, (4, 3) is on the border
				scout:OwnerDead()
				local second = unit("armflea", 100, 100)
				world.ai.staticam.Entries = function()
					return { cell(3, 2) }
				end
				scouttm.scoutLook = -math.huge
				turn(world.env.Schedule.STEP)
				assert.equal(cell(3, 2), second.targetCell)
				second:OwnerDead()
				local third = unit("armflea", 100, 100)
				world.ai.staticam.Entries = function()
					return {}
				end
				SgoTeam.zones(world, { { x = 896, z = 640 }, { x = 256, z = 256 } }, {}, function(x)
					return x > 768 and 1 or 2
				end)
				world.statics[950] = { id = 950, UNIT = world.DEFS[world.ids.armmex], POS = { x = 896, z = 640 } }
				world.statics[950].INDEX = cell(4, 3)
				scouttm.scoutLook = -math.huge
				turn(world.env.Schedule.STEP)
				assert.equal(cell(4, 3), third.targetCell)
			end
		)

		it("values the cells near an enemy start more for each of its commander and lab not seen yet", function()
			world.ai.enemyam.STARTS, world.ai.enemyam.DEAD = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }, {}
			world.ai.enemyam.ENEMY_LIST = { SgoTeam.ENEMY_TEAM }
			local commander, lab = true, false
			world.ai.enemyam.Sighted = function()
				return commander, lab
			end
			local IMP = { 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }
			scouttm:startValues(world.grid, IMP)
			assert.equal(2.5, IMP[cell(4, 3)]) -- 1 + 1.5 for the lab
			commander, lab = true, true
			scouttm:startValues(world.grid, IMP)
			assert.equal(2.5, IMP[cell(4, 3)])
		end)

		it("values them as any other again once both are seen, or the team is dead, on a large map", function()
			world.ai.enemyam.STARTS, world.ai.enemyam.DEAD = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }, {}
			world.ai.enemyam.ENEMY_LIST = { SgoTeam.ENEMY_TEAM }
			local commander, lab = false, false
			world.ai.enemyam.Sighted = function()
				return commander, lab
			end
			-- a grid of 100 cells where the start is far from the first cell: the cells near it are 50 to 52
			local GRID = { gridArea = 100 }
			function GRID.RawPosToGrid()
				return 10, 5
			end
			function GRID.RangeInCells()
				return 1
			end
			function GRID.AreaCells(_, _, _, _, OUT)
				OUT[1], OUT[2], OUT[3] = 50, 51, 52
				return 3
			end
			local function look()
				local IMP = {}
				for i = 1, GRID.gridArea do
					IMP[i] = 1
				end
				scouttm:startValues(GRID, IMP)
				return IMP
			end
			assert.same({ 4, 4, 1 }, { look()[50], look()[52], look()[1] }) -- 1 + 1.5 for each
			commander, lab = true, true
			assert.same({ 1, 1 }, { look()[50], look()[52] })
			commander, lab = false, false
			assert.equal(4, look()[51])
			world.ai.enemyam.DEAD[SgoTeam.ENEMY_TEAM] = true
			assert.same({ 1, 1 }, { look()[50], look()[52] })
		end)

		it("goes along the dearer path, its waypoints in its queue, with one timeout", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			world.costPaths["640 384"] = { 384, 128 }
			turn()
			local order = world.orders[1]
			assert.same({ CMD.MOVE, CMD.MOVE }, order.commands)
			assert.same({ 384, 128 }, { order.params[1][1], order.params[1][3] })
			assert.same({ 640, 384 }, { order.params[2][1], order.params[2][3] })
			assert.same({ 0, CMD.OPT_SHIFT }, order.options)
			assert.equal(scout.timeout, order.timeout)
		end)

		it(
			"picks again in the turn of the hunt when an enemy that can hit it is seen on its road, and avoids the place",
			function()
				local scout = unit("armflea", 100, 100)
				world.ages[cell(3, 2)] = 5000
				world.ages[cell(2, 2)] = 4000
				turn()
				assert.equal(cell(3, 2), scout.targetCell)
				seen(900, "armflea", 760, 300)
				scouttm:Alarms()
				assert.equal(cell(2, 2), scout.targetCell)
				assert.equal(1, #scouttm.DANGERS)
				assert.equal(1, scouttm.SCOUT_ENDS.danger)
				local orders = #world.orders
				seen(901, "armck", 600, 300) -- unarmed: no danger
				scouttm:Alarms()
				assert.equal(orders, #world.orders)
				scouttm:UnitDead(SgoTeam.engineUnit(world, 900))
				assert.same({}, scouttm.DANGERS)
			end
		)

		it("attacks a builder of the enemy that nothing defends, then picks again", function()
			local scout = unit("armflea", 100, 100)
			SgoTeam.place(world, 900, "armck", 1, 300, 300, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = 900, set = "los", UNIT = world.DEFS[world.ids.armck] }
			world.enemies[1], world.enemyUnits[900] = ENEMY, ENEMY
			turn()
			assert.equal(900, scout.aggress)
			local attacks = ordersOf(CMD.ATTACK)
			assert.same({ 1, 900 }, { #attacks, attacks[1].params[1][1] })
			world.units[900] = nil
			world.ages[cell(3, 2)] = 5000
			turn(world.env.Schedule.STEP)
			assert.is_false(scout.aggress)
			assert.equal(1, scouttm.AGGRESS_ENDS.killed)
			assert.equal(cell(3, 2), scout.targetCell)
		end)

		it("a prey given up is attacked again only after an arrival", function()
			local scout = unit("armflea", 100, 100)
			SgoTeam.place(world, 900, "armck", 1, 300, 300, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = 900, set = "los", UNIT = world.DEFS[world.ids.armck] }
			world.enemies[1], world.enemyUnits[900] = ENEMY, ENEMY
			world.ages[cell(3, 2)] = 5000
			turn()
			assert.equal(900, scout.aggress)
			scouttm:endAggress(scout, "gone", world.frame)
			scouttm.scoutPreyLook = -math.huge
			turn(world.env.Schedule.STEP)
			assert.same({ false, cell(3, 2) }, { scout.aggress, scout.targetCell })
			world.units[scout.id].x, world.units[scout.id].z = 640, 384
			scouttm.scoutPreyLook = -math.huge
			turn(world.env.Schedule.STEP)
			assert.same({ 1, 900, {} }, { scouttm.SCOUT_ENDS.arrived, scout.aggress, scouttm.PREY_LEFT })
		end)

		it("does not attack what an armed enemy near it defends", function()
			local scout = unit("armflea", 100, 100)
			SgoTeam.place(world, 900, "armck", 1, 300, 300, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = 900, set = "los", UNIT = world.DEFS[world.ids.armck] }
			world.enemies[1], world.enemyUnits[900] = ENEMY, ENEMY
			world.enemies[2] = { id = 901, set = "los", UNIT = world.DEFS[world.ids.armpw], x = 350, z = 300 }
			turn()
			assert.is_false(scout.aggress)
		end)
	end)
end)
