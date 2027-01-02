shard_include("toolbox")
shard_include("debug_gm")
shard_include("order_queue")
shard_include("schedule")

--the scouts of the team (T79; order 146: a module of its own; its units are ScoutB): every scout alone goes to the cell of the best score, along a path that the
--blobs that shoot make dearer (ScoutCosts), its waypoints in its queue, with one timeout. The value of a
--cell is its age (the frames since it was seen, ScoutedAM:MeanAge at most) times its importance:
--  importance = base * enemy * entry * start * never
--  base: IMP_EMPTY on the border of the map and on water, else 1; enemy: IMP_ENEMY in a zone of ZonesGM with a
--  building of the enemy seen (its base and its expansions); entry: IMP_ENTRY where the enemy comes from
--  (StaticAM:Entries); start: 1 + IMP_START for each of the commander and a lab of an enemy team alive not seen yet,
--  within START_RADIUS of its start (the most of the starts there); never: IMP_NEVER for a cell never seen
--  score = value / (frames to get there in a straight line at its speed + SCOUT_TIME)
--A cell is under threat if an enemy known, a tower or a mobile one, may fire there (EnemyAM:ThreatFor).
--The same look for its cells, its roads and their costs, where a cell under threat costs as much as the whole map along it
--(fireCost): the road goes around a tower if there is a way. A tower new on its road makes no danger: the scout keeps its
--cell and looks for another road there (keepCell), and picks again only with none.
--Of the SCOUT_CHOICES best cells that no other scout of the alliance goes to, not in our sight now, with no threat,
--out of a danger, that a scout of the ground reaches and that no threat cuts off from it (lookOpen; pandaro: they take no place among the best), the first
--that it reaches by a road with no threat and no danger (roadSafe) is its goal (a plane: the first whose straight line
--crosses none; PathGM sends planes straight). A cell whose road is not safe is closed to all the scouts of the ground of
--the team (pandaro, 23 December), but if the danger is on the scout itself, as long as a threat or a danger is where it
--cut that road (closed); with no cell the scout goes back toward the base (scoutHome), and at its next pick looks at the
--next best ones, SCOUT_CHOICES a pick, till there is none that is not closed (pandaro): it waits for one to open. One
--pick a step of Schedule for the team, to the scout that picked the longest ago (nextPick).
--Danger: an enemy that can hit the scout (of the ground: not a tower) comes into sight within its range and
--DANGER_MARGIN of the scout or of the next DANGER_AHEAD elmos of its road, or the scout is hit: the scout picks again in
--the turn of the hunt (scoutAlarms), once for all the dangers come since the last one; an enemy or a hit within a danger known at the last pick of the scout,
--with a cell or none, changes nothing (a hit in an attack always counts). The place is avoided till every scout that met
--the enemy has finished its retreat, at a cell or back home (endDangers), or the enemy is dead (pandaro): never a
--way back half way. In the circle of the danger, the enemy still known there (stillIn), the retreat is not finished. The
--danger of scouts that make no more trips goes to the next one that picks (takeOver).
--Flight (order 134, pandaro), of a scout of the ground that explores, or is on a leak (scoutLeak): a mobile enemy in sight that can hit it is about to
--have it in range (its range and DANGER_MARGIN): it runs away from all of them, from each the more the closer the scout is
--to its fire, by the open way closest to that (flightTo), a new MOVE at every turn of the hunt; out of the range and
--the margin of all, it picks again, or goes back in front of its leak. It starts from the event of the sight, and is looked at again only for a scout with an
--enemy close (isClose), asked at its turn: with none in sight nothing is looked at.
--Aggression: an armed scout attacks an enemy in sight within its own sight (more at
--the start: times 1 + the push of ScoutWant) only if it hits it and nobody hits the scout (hitsSafe: order 103, 6), the
--builders and the economy first, as long as from a look to the next it is closer to it or the prey has less health
--(aggressGains); then it picks again. A prey that it gave up is closed to every scout of the team (PREY_LEFT) until the
--one that gave it up arrives at a cell, or the prey is dead (pandaro); of a scout that makes no more trips, until the
--next one that picks arrives (takeOver). It is not an
--option of LabsTM: the scouts are made for it (batch:scout). The black box has a line scout at the end of every trip
--and of every attack, a line flight at the start and at the end of every flight, and a line know every KNOW_FRAMES.
--How many scouts are wanted (ScoutWant, for batch:scout) does not depend on the time but on what we know (the user, 10
--December 2026: "they decrease with the part of the area scouted and with the sighting of commanders and labs"):
--  known = the area reached that was seen and the commanders and labs seen (ControlAM:KnownPart), push = 1 - known
--  loss = the scouts dead in the last SCOUT_LOSS_FRAMES over the scouts alive (1 at least)
--  before = (SCOUTS_BASE + SCOUTS_PUSH * push) / (1 + SCOUT_LOSS_WEIGHT * loss): 7 at the start, 3 once we know enough;
--  half as many when as many died lately as are alive: those that die faster than they see are not made again
--  wanted = max(SCOUTS_LEAST, before * C / (C + R)), C the metal of before scouts, R the one of the raiders of the team
--  alive, the raid too (order 151, pandaro: the raiders see too): half as many with as much metal in raiders
--The ones that see a leak are in scout_leak.lua
ScoutTM = class(Module)

--TEMPORARY: the numbers of the scouts
local SCOUT_REACH = 150 --@tune 75 300 elmos from its cell where a scout has arrived
local SCOUT_TIME = 300 --@tune 150 900 frames added to the time to get to a cell: the closest cells are not all
local IMP_EMPTY = 0.5 --@tune 0.25 1 the border of the map and the water, with nothing else
local IMP_ENEMY = 3 --@tune 1.5 6 a zone with a building of the enemy seen
local IMP_ENTRY = 2 --@tune 1 4 a cell where the enemy comes from
local IMP_START = 1.5 --@tune 0.5 3 for each of the commander and a lab of an enemy team not seen yet, at its start
local IMP_NEVER = 2 --@tune 1 4 a cell never seen
local START_RADIUS = 5 --@tune 2 10 cells from an enemy start where its cells are worth more
local SCOUT_CHOICES = 6 --@tune 3 12 the best cells by score whose road is looked at
local SCOUT_LOOK_FRAMES = 60 --@tune 30 120 frames between two looks at the importance and at the prey
local DANGER_MARGIN = 200 --@tune 100 400 elmos beyond the range of an enemy where the scout is in danger
local DANGER_HIT = 600 --@tune 300 1200 elmos around a scout hit by an attacker not seen that are a danger
local DANGER_AHEAD = 1500 --@tune 750 3000 elmos of its road ahead of a scout where an enemy is a danger
local ROUTE_COST = 60 --@tune 24 240 added to a step into a cell within the reach of a blob that shoots (a straight step is 12)
local ROUTE_MARGIN = 200 --@tune 100 400 elmos beyond the range of a blob where its cells are dearer
local ROUTE_REACH = 400 --@tune 200 800 the least range of a blob for its cells, a mobile one (EnemyAM knows the range of buildings)
local FLIGHT_TURNS = { 0, 1, -1, 2, -2 } --eighths of a turn from the way straight out of a danger, never closer to it
local KINDS = { "STATIC", "G", "S" } --the blobs that make a road dearer
local LINE_STEP = 256 --elmos between two points of the straight line of a plane looked at for threat
--the radar planes (T81, LotsGM.ScoutKind): a radar that flies over the front, out of the antiair of the enemy
local RADAR_LOOK_FRAMES = 300 --@tune 150 600 frames between two looks of a radar plane at its point
local RADAR_BACK = 1.5 --@tune 1 3 cells of a step back from the front toward the base, out of the antiair
local SCOUTS_BASE = 3 --@tune 2 4 scouts wanted once we know enough
local SCOUTS_PUSH = 4 --@tune 2 8 more scouts wanted while we know nothing
local SCOUT_LOSS_FRAMES = 3600 --@tune 1800 7200 a measuring window, not a wait: the scouts dead in it over the ones alive are the loss (ScoutWant)
local SCOUT_LOSS_WEIGHT = 1 --@tune 0.5 2 how much the loss divides the scouts wanted
local SCOUTS_LEAST = 1 --@tune 0 2 scouts wanted at least
local KNOW_FRAMES = 900 --frames between two lines know of the black box
--the prey first: the builders and the economy of the enemy, its radars
---@type table<string, boolean>
local PREY = {
	con = true,
	engineer = true,
	mex = true,
	wind = true,
	solar = true,
	tidal = true,
	geo = true,
	converter = true,
	radar = true,
}
local DRAW_FRAMES = 30 --frames between two drawings, while they are on
local AGGRESS_ENDS = { "killed", "gone", "vain", "danger", "hit", "dead", "weak", "push", "leak" }

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local mathSqrt = math.sqrt
local mathMin = math.min
local mathMax = math.max
local mathFloor = math.floor

function ScoutTM:Name()
	return "ScoutTM"
end

function ScoutTM:internalName()
	return "scouttm"
end

function ScoutTM:Scope()
	return "team"
end

function ScoutTM:Init()
	self.teamId = self.ai.id ---@type integer
	self.SCOUTS = {} ---@type table[] the ScoutB of the scouts
	self.scouted = 0 ---@type integer the cells where one arrived
	self.pushScout, self.pushScoutState = nil, "none" ---@type table?, string the scout of the push (sendPushScout)
	self.AVOID_CELLS = {} ---@type integer[] the cells near a blob to avoid
	---@type integer[], table[], integer[] the queue of a road (scoutGo): commands, params, options
	self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS = {}, {}, {}
	self.SCOUT_IMP = {} ---@type number[] cell -> its importance, at the last look
	self.START_IMP = {} ---@type number[] cell -> the factor of the enemy starts, at the last look
	self.scoutLook = -SCOUT_LOOK_FRAMES ---@type integer the frame of the last look at the importance
	self.scoutPreyLook = -SCOUT_LOOK_FRAMES ---@type integer the frame of the last look at the prey
	--the places that the scouts avoid: x, z, reach; id: the enemy, nil if not known who hit; scout, met: the last that met
	--it, and when; WAITED: scout -> true, the ones that met it and have not finished their retreat; fromX, fromZ, frame:
	--where it was new, and when (knownDanger). One for an enemy, and one for a scout hit by who is not known
	self.DANGERS = {} ---@type table[]
	--unit ID of a prey given up, closed to every scout -> the scout whose arrival at a cell opens it again
	self.PREY_LEFT = {} ---@type table<integer, table>
	self.REFUSED = {} ---@type table<integer, table?> cell -> x, z: where a threat or a danger cut the road to it (closed)
	--the cells that the scout of a pick can get to by cells with no threat (lookOpen)
	self.OPEN_AT, self.OPEN_CELLS = {}, {} ---@type table<integer, integer>, integer[] cell -> the last look that got there
	self.openStamp, self.openUNIT = 0, nil ---@type integer, table?
	---@param i integer
	self.acceptOpen = function(i)
		if self.ai.enemyam:ThreatFor(self.openUNIT, i) > 0 then
			return false
		end
		self.OPEN_AT[i] = self.openStamp
		return true
	end
	--of the last lookFlight: the way out (x, z), the enemy with the scout the deepest within its reach (id, where it is and
	--its name), how deep, that reach, and how many have it within theirs
	self.AWAY = { x = 0, z = 0, id = nil, enemyX = 0, enemyZ = 0, name = "?", depth = 0, reach = 0, count = 0 }
	self.SCOUT_COSTS = nil ---@type table? the costs of a road of a scout, a dense layer of GridGM
	self.scoutCostsFrame, self.scoutCostsUNIT = -1, nil ---@type integer, table? when and for which type they are made
	---@type integer[], number[], number[] the best cells of a pick by score, their scores and their values
	self.SCOUT_TOP, self.SCOUT_TOP_SCORE, self.SCOUT_TOP_VALUE = {}, {}, {}
	self.ENEMY_ZONES = {} ---@type table<integer, boolean> zone -> a building of the enemy is seen there
	self.SCOUT_ENDS = {} ---@type table<string, integer> how the trips of the scouts ended
	self.AGGRESS_ENDS = {} ---@type table<string, integer> how their attacks ended
	--of the last ScoutWant: the push, what we know, the area and the sight, the scouts wanted, when
	self.scoutPush, self.scoutKnown, self.scoutArea, self.scoutSight = 1, 0, 0, 0 ---@type number, number, number, number
	self.scoutBefore, self.scoutRaiders = SCOUTS_BASE + SCOUTS_PUSH, 0 ---@type number, number of the last ScoutWant
	self.scoutCost = nil ---@type number? the metal of our last scout of the ground (of the air with none yet)
	self.scoutWant, self.scoutWantFrame = SCOUTS_BASE + SCOUTS_PUSH, -SCOUT_LOOK_FRAMES ---@type number, integer
	self.SCOUT_DEATHS = {} ---@type integer[] the frames our scouts died at, the oldest first
	self.scoutLoss = 0 ---@type number of the last ScoutWant
	self.nextKnow = 0 ---@type integer the frame of the next line know
	self.scoutStepFrame = nil ---@type integer? the frame the picks reached (Schedule.Steps)
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.nextDraw = 0 ---@type integer
	self.DRAW_FROM, self.DRAW_TO = { x = 0, z = 0 }, { x = 0, z = 0 } ---@type table, table
end

function ScoutTM:Add(scout) --it is there
	self.SCOUTS[#self.SCOUTS + 1] = scout
	scout.ROUTE, scout.routeCount = {}, 0 ---@type number[], integer its waypoints, x and z in a row
	scout.fromX, scout.fromZ = 0, 0 ---@type number, number where its road starts
	scout.aggress, scout.aggressLook = false, 0 ---@type integer|false, integer
	--at the last look: how far it was from firing at its prey, the health of the prey (aggressGains)
	scout.aggressFar, scout.aggressHealth = math.huge, math.huge ---@type number, number
	--a danger new to it since its last pick: danger (seen), hit, or tower, one that cuts its road (scoutAlarms)
	scout.alarm = nil ---@type string?
	scout.homing = false ---@type boolean its last order is the one of scoutHome
	scout.close = false ---@type boolean a mobile enemy that can hit it is close (isClose): the hunt looks if it flees
	scout.FLIGHT = { on = false, frame = 0, x = 0, z = 0, id = 0 } --when, where and from which enemy it began
	scout.TRIP = { on = false, frame = 0, cell = 0, value = 0, road = 0, roads = 0, aggressFrame = 0, prey = "" }
	scout.armed = (scout.UNIT.THREAT.G or 0) > 0 ---@type boolean it hits the ground
	scout.radarPlane = LotsGM.ScoutKind(scout.UNIT) == "radar" ---@type boolean
	scout.radarLook, scout.radarX, scout.radarZ = 0, nil, nil ---@type integer, number?, number?
	scout.leak = false ---@type table|false the leak it is on (order 71: it does not scout)
	if scout.UNIT.mtype ~= "air" or not self.scoutCost then
		self.scoutCost = scout.UNIT.metalCost
	end
end

function ScoutTM:release(scout) --the cell of the scout is free for the others
	if scout.takenCell then
		self.ai.signalsam:ScoutOff(scout.takenCell, self.teamId)
	end
	scout.targetCell, scout.takenCell = nil, nil
end

function ScoutTM:Remove(scout) --it is dead
	local frame = spGetGameFrame()
	self.SCOUT_DEATHS[#self.SCOUT_DEATHS + 1] = frame
	if scout.aggress then
		self:endAggress(scout, "dead", frame)
	end
	self:endScoutTrip(scout, "dead", frame)
	self:endFlight(scout, "dead", frame)
	self:PushScoutOver(scout, "dead")
	self:release(scout)
	local SCOUTS = self.SCOUTS
	for n = 1, #SCOUTS do
		if SCOUTS[n] == scout then
			SCOUTS[n] = SCOUTS[#SCOUTS]
			SCOUTS[#SCOUTS] = nil
			break
		end
	end
end

-- the events

--an enemy that comes into the sight of the ally team (not an object)
function ScoutTM:UnitEnteredLos(unitID, unitTeam, allyTeam, unitDefID)
	local enemyam = self.ai.enemyam ---@type table?
	if allyTeam ~= self.ai.allyId or not (enemyam and enemyam.ENEMY_TEAMS[unitTeam]) then
		return
	end
	local UNIT = self.ai.armygm.DEFS[unitDefID] ---@type table?
	if not UNIT or UNIT.category == "object" then
		return
	end
	local x, z = enemyam:Where(unitID)
	if not x then
		return
	end
	self:ScoutSeen(unitID, UNIT, x, z, spGetGameFrame())
end

--a unit dies, of any team: the danger of a scout, or the prey given up, that it was ends (EnemyDead)
function ScoutTM:UnitDead(unit)
	self:EnemyDead(unit:ID())
end

-- the turn

--its turn: who goes to see a leak (scout_leak.lua), the trips
function ScoutTM:Update()
	local frame = spGetGameFrame()
	self:lookLeaks(frame)
	self:turnScouts(frame)
	if self.drawDebug and frame >= self.nextDraw then
		self.nextDraw = frame + DRAW_FRAMES
		self:DrawDebug()
	end
end

--more often than its turn (SCHEDULE of ai.lua): the scouts with a danger new to them pick again
function ScoutTM:Alarms()
	self:scoutAlarms(spGetGameFrame())
end

function ScoutTM.TripOver(scout, x, z, frame) --there, or the order dropped; and if it is there
	local arrived = Toolbox.DistanceSquared(x, z, scout.targetX, scout.targetZ) <= SCOUT_REACH * SCOUT_REACH
	return arrived or frame > scout.timeout, arrived
end

--an attack goes on or ends; a trip over (arrived, or its order dropped) picks again, one pick a step of
--Schedule.STEP frames (it looks at every cell), in turn (nextPick); every SCOUT_LOOK_FRAMES an armed scout looks for prey
function ScoutTM:turnScouts(frame)
	local picks = Schedule.Steps(self, "scoutStepFrame", frame) --the picks owed since the last turn
	local SCOUTS = self.SCOUTS
	local look = frame - self.scoutPreyLook >= SCOUT_LOOK_FRAMES
	if look then
		self.scoutPreyLook = frame
	end
	if DebugGM.BLACKBOX and frame >= self.nextKnow then
		self.nextKnow = frame + KNOW_FRAMES
		self:knowLine(frame)
	end
	for n = 1, #SCOUTS do
		local scout = SCOUTS[n]
		local x, z = scout:Position()
		scout.close = scout.close or self:isClose(scout, x, z)
		if scout.leak then --it sees a leak: it does not scout
			if x then
				self:scoutLeak(scout, x, z, frame)
			end
			x, scout.homing = nil, false
		end
		if x and scout.radarPlane then
			self:turnRadar(scout, x, z, frame)
		elseif x then
			if scout.aggress then
				self:turnAggress(scout, x, z, frame)
			end
			local over, arrived = false, false
			if not scout.aggress and scout.targetCell then
				over, arrived = ScoutTM.TripOver(scout, x, z, frame)
			end
			if over then
				self:endScoutTrip(scout, arrived and "arrived" or "timeout", frame)
				self:PushScoutOver(scout, arrived and "arrived" or "timeout")
				if arrived then
					self.scouted = self.scouted + 1
					self.ai.scoutedam:Arrived(scout.targetCell)
					self:openPrey(scout)
				end
				self:release(scout)
				if not scout.alarm then --one it met right now: the retreat from it starts with the next pick
					self:endDangers(scout, x, z, "trip")
				end
			end
			if look and scout.armed and not (scout.aggress or scout.alarm or scout.pushTrip or scout.FLIGHT.on) then
				self:preyFor(scout, x, z, frame)
			end
		end
	end
	for _ = 1, picks do
		local scout = self:nextPick(frame)
		if not scout then
			break
		end
		self:pickCell(scout, scout:Position())
	end
end

--of the scouts that go nowhere now the one that picked the longest ago (TRIP.frame, with a cell or none), so that all have
--their turn; not one that picked in this frame; nil if none
function ScoutTM:nextPick(frame)
	local best = nil ---@type table?
	for _, scout in ipairs(self.SCOUTS) do
		local picked = scout.TRIP.frame ---@type integer
		local free = not (scout.leak or scout.radarPlane or scout.aggress or scout.targetCell or scout.FLIGHT.on)
		if free and picked < frame and (not best or picked < best.TRIP.frame) and scout:Position() then
			best = scout
		end
	end
	return best
end

--a radar plane is a radar that flies: over the point of our line closest to the enemy (TacticTM:ClosestFront, order 90), or the first point on the way from
--it back to the base (a step of RADAR_BACK) out of the antiair of the enemy (EnemyAM, for the plane); the base without a line.
--Again every RADAR_LOOK_FRAMES, at once when it is in danger or hit; a MOVE and a line radar when its point moves by
--SCOUT_REACH or more
function ScoutTM:turnRadar(scout, x, z, frame)
	if frame < scout.radarLook then
		return
	end
	scout.radarLook = frame + RADAR_LOOK_FRAMES
	local buildingstm = self.ai.buildingstm
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if not baseX then
		return
	end
	local tactictm = self.ai.tactictm
	local frontX, frontZ = tactictm:ClosestFront(tactictm.enemyX, tactictm.enemyZ)
	frontX, frontZ = frontX or baseX, frontZ or baseZ
	local gridgm, enemyam = self.ai.gridgm, self.ai.enemyam ---@type table, table
	local steps = mathMax(
		1,
		math.ceil(mathSqrt(Toolbox.DistanceSquared(frontX, frontZ, baseX, baseZ)) / (RADAR_BACK * gridgm.gridSize))
	)
	local toX, toZ, back = baseX, baseZ, steps ---@type number, number, integer
	for s = 0, steps do
		local px, pz = frontX + (baseX - frontX) * s / steps, frontZ + (baseZ - frontZ) * s / steps
		local i = gridgm:RawPosToIndex(px, pz)
		if i and enemyam:ThreatFor(scout.UNIT, i) <= 0 then
			toX, toZ, back = px, pz, s
			break
		end
	end
	if scout.radarX and Toolbox.DistanceSquared(toX, toZ, scout.radarX, scout.radarZ) < SCOUT_REACH * SCOUT_REACH then
		return
	end
	scout.radarX, scout.radarZ = toX, toZ
	scout:Order(CMD.MOVE, toX, toZ, scout:TimeoutTo(x, z, toX, toZ))
	if DebugGM.BLACKBOX then
		local text = string.format("unit=%d name=%s x=%d z=%d back=%d", scout.id, scout.UNIT.name, toX, toZ, back)
		DebugGM.BB(frame, self.teamId, "radar", text)
	end
end

-- the cells

--the importance of every cell (see the top of the file), again every SCOUT_LOOK_FRAMES
function ScoutTM:scoutValues(frame)
	if frame - self.scoutLook < SCOUT_LOOK_FRAMES then
		return
	end
	self.scoutLook = frame
	local gridgm, zonesgm, mapgm = self.ai.gridgm, self.ai.zonesgm, self.ai.mapgm ---@type table, table, table
	local IMP, ZONES = self.SCOUT_IMP, self.ENEMY_ZONES --[[@as table]]
	for zone in pairs(ZONES) do
		ZONES[zone] = nil
	end
	for _, BUILDING in pairs(self.ai.enemyam.STATICS) do
		local zone = zonesgm and zonesgm:CellZone(BUILDING.INDEX) or 0
		if zone > 0 then
			ZONES[zone] = true
		end
	end
	local sideX, sideZ = gridgm.gridSideX, gridgm.gridSideZ
	local DEPTH = mapgm.TERRAIN and mapgm.TERRAIN.DEPTH
	for i = 1, gridgm.gridArea do
		local X, Z = gridgm:IndexToGrid(i)
		local border = X == 1 or Z == 1 or X == sideX or Z == sideZ
		local water = DEPTH and DEPTH:Get(i) > 0
		local zone = zonesgm and zonesgm:CellZone(i) or 0
		local importance = (zone > 0 and ZONES[zone]) and IMP_ENEMY or 1 ---@type number
		if importance == 1 and (border or water) then
			importance = IMP_EMPTY
		end
		IMP[i] = importance
	end
	local staticam = self.ai.staticam ---@type table
	for _, i in ipairs(staticam:Entries()) do
		IMP[i] = IMP[i] * IMP_ENTRY
	end
	self:startValues(gridgm, IMP)
end

--the cells within START_RADIUS of the start of an enemy team alive whose commander or lab is not seen yet: times 1 +
--IMP_START for each of them
function ScoutTM:startValues(gridgm, IMP)
	local enemyam = self.ai.enemyam ---@type table
	local CELLS, FACTOR = self.AVOID_CELLS, self.START_IMP --[[@as table]]
	for i in pairs(FACTOR) do --only the cells near a start are in it: # would see none of them
		FACTOR[i] = 1
	end
	for _, team in ipairs(enemyam.ENEMY_LIST or {}) do
		local START = enemyam.STARTS[team]
		if START and not enemyam.DEAD[team] then
			local commander, lab = enemyam:Sighted(team)
			local missing = 0 ---@type integer
			for _, seen in ipairs({ commander, lab }) do
				missing = missing + (seen and 0 or 1)
			end
			if missing > 0 then
				local X, Z = gridgm:RawPosToGrid(START.x, 0, START.z)
				for k = 1, gridgm:AreaCells(X, Z, START_RADIUS, CELLS) do
					local i = CELLS[k]
					FACTOR[i] = mathMax(FACTOR[i] or 1, 1 + IMP_START * missing)
				end
			end
		end
	end
	for i = 1, gridgm.gridArea do
		IMP[i] = IMP[i] * (FACTOR[i] or 1)
	end
end

--keeps the SCOUT_CHOICES best, the best first, and their values
local function topInsert(TOP, SCORE, VALUE, count, i, score, value)
	local n = mathMin(count + 1, SCOUT_CHOICES)
	while n > 1 and SCORE[n - 1] < score do
		TOP[n], SCORE[n], VALUE[n] = TOP[n - 1], SCORE[n - 1], VALUE[n - 1]
		n = n - 1
	end
	TOP[n], SCORE[n], VALUE[n] = i, score, value
	return mathMin(count + 1, SCOUT_CHOICES)
end

--the score of every cell for the scout at x, z; the SCOUT_CHOICES best in SCOUT_TOP, the best first: how many. A scout of
--the ground: only the ones that it reaches; with open, only the ones of the last look (lookOpen)
function ScoutTM:scoutTop(scout, x, z, frame, open)
	local gridgm, scoutedam, enemyam = self.ai.gridgm, self.ai.scoutedam, self.ai.enemyam ---@type table, table, table
	local mapgm, OPEN_AT, stamp = self.ai.mapgm, self.OPEN_AT, self.openStamp
	local UNIT, TAKEN, IMP, ARRIVED = scout.UNIT, self.ai.signalsam.SCOUT_CELLS, self.SCOUT_IMP, scoutedam.ARRIVED
	local ground = UNIT.mtype ~= "air"

	local TOP, SCORE = self.SCOUT_TOP, self.SCOUT_TOP_SCORE
	local CELLS = gridgm.CELLS --[[@as table]]
	local perFrame = (UNIT.speed or 0) / Toolbox.SECOND --elmos a frame
	local most = scoutedam:MeanAge() --an older cell is worth as much
	local count = 0
	for i = 1, gridgm.gridArea do
		if not TAKEN[i] and (not open or OPEN_AT[i] == stamp) then
			local age = mathMin(scoutedam:Age(i), frame - (ARRIVED[i] or -math.huge))
			local value = mathMin(age, most) * (IMP[i] or 1) * ((frame > 0 and age >= frame) and IMP_NEVER or 1)
			if value > 0 and (count < SCOUT_CHOICES or value > (SCORE[count] or 0) * SCOUT_TIME) then
				local POS = CELLS[i].POS --[[@as table]]
				local far = mathSqrt(Toolbox.DistanceSquared(x, z, POS.x, POS.z))
				local score = value / ((perFrame > 0 and far / perFrame or 0) + SCOUT_TIME)
				if (count < SCOUT_CHOICES or score > (SCORE[count] or 0)) and enemyam:ThreatFor(UNIT, i) <= 0 then
					local fine = not ground
						or mapgm:Reachable(UNIT.mtype, x, z, POS.x, POS.z) and not self:closed(i, UNIT)
					if fine and not self:inDanger(POS.x, POS.z) and not scoutedam:InSight(i) then
						count = topInsert(TOP, SCORE, self.SCOUT_TOP_VALUE, count, i, score, value)
					end
				end
			end
		end
	end
	return count
end

--the cell i is closed to the scouts of the ground, UNIT the one that asks: its road was cut by a threat or a danger, and
--one is still there. Once it is not, the cell is looked at again
function ScoutTM:closed(i, UNIT)
	local AT = self.REFUSED[i]
	if not AT then
		return false
	end
	local cell = self.ai.gridgm:RawPosToIndex(AT.x, AT.z)
	if cell and self.ai.enemyam:ThreatFor(UNIT, cell) > 0 or self:inDanger(AT.x, AT.z) then
		return true
	end
	self.REFUSED[i] = nil
	return false
end

--of the best cells by score, the first that the scout reaches by a safe road (roadSafe; a plane: with no threat on its
--straight line): its goal, along its road; true if there is one, else the scout goes home. One search gives the roads
--after the first and the one home, made when the first of them is needed (scoutFan)
function ScoutTM:pickCell(scout, x, z)
	scout.alarm = nil --this pick sees every danger there is
	self:release(scout)
	self:takeOver(scout)
	local frame = spGetGameFrame()
	self:scoutValues(frame)
	local UNIT, CELLS = scout.UNIT, self.ai.gridgm.CELLS --[[@as table]]
	local pathgm = self.ai.pathgm
	local ground = UNIT.mtype ~= "air"
	local count = self:scoutTop(scout, x, z, frame, ground and self:lookOpen(UNIT, x, z))
	local roads = 0 ---@type integer the roads looked at
	for n = 1, count do
		local i = self.SCOUT_TOP[n] --[[@as integer]]
		local POS = CELLS[i].POS --[[@as table]]
		local fine = ground or self:lineSafe(UNIT, x, z, POS.x, POS.z) ---@type boolean
		if fine then
			roads = roads + 1
			self:scoutFan(UNIT, x, z, roads, frame)
			self:scoutPath(scout, x, z, POS.x, POS.z, frame)
			local cutX, cutZ
			if ground then
				fine, cutX, cutZ = self:roadSafe(scout, x, z)
			end
			if not fine and not self:dangerCloser(x, z, x, z) then --a danger on the scout itself says nothing of the cell
				self.REFUSED[i] = { x = cutX, z = cutZ }
			end
		end
		if fine then
			pathgm:FanOver()
			scout.targetCell, scout.targetX, scout.targetZ = i, POS.x, POS.z
			scout.takenCell = i
			self.ai.signalsam:ScoutTo(i, self.teamId)
			local road = self:scoutGo(scout, x, z)
			local TRIP = scout.TRIP
			TRIP.on, TRIP.frame, TRIP.cell, TRIP.road = true, frame, i, road
			TRIP.value, TRIP.roads = self.SCOUT_TOP_VALUE[n] or 0, roads
			return true
		end
	end
	scout.TRIP.frame = frame --the dangers of now are known (knownDanger), as with a cell
	self:scoutHome(scout, x, z, frame, roads)
	pathgm:FanOver()
	return false
end

--no cell for the scout at x, z: back toward the middle of the base by its road, in place of the trip it had. In the base
--it is sent once, to drop an order that led out, and not at all if it has none; out of it once, till another order, or a
--danger (scoutDanger). It picks again as any scout without a cell (nextPick). roads: how many the pick looked at, for the
--black box. In the base, or with its order home over, its retreat is finished (endDangers)
function ScoutTM:scoutHome(scout, x, z, frame, roads)
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if not baseX or baseX < 0 then --only without a start
		return
	end
	local idle = not spGetUnitCurrentCommand(scout.id)
	local back = (scout.homing or idle) and self.ai.alliesam:InBase(self.teamId, x, z) ---@type boolean
	if back or scout.homing and idle then
		self:endDangers(scout, x, z, "home")
	end
	if back or scout.homing and not idle then
		return
	end
	self:scoutFan(scout.UNIT, x, z, roads, frame)
	local _, taken = self:scoutRoad(scout, x, z, baseX, baseZ, frame)
	scout.homing = taken
	if DebugGM.BLACKBOX then
		local name = scout.UNIT.name or "?"
		local text = string.format("scout=%d def=%s kind=home x=%d z=%d roads=%d", scout.id, name, x, z, roads)
		DebugGM.BB(frame, self.teamId, "scout", text)
	end
end

--the cells joined to x, z by cells with no threat for UNIT, corners too, take the stamp of this look in OPEN_AT: the road
--to any other cell crosses a threat (roadSafe looks at a point every half cell at most), so it needs no search. false, and
--no look, if x, z is under threat (a road may leave it) or out of the map
function ScoutTM:lookOpen(UNIT, x, z)
	local gridgm = self.ai.gridgm
	local start = gridgm:RawPosToIndex(x, z)
	if not start or self.ai.enemyam:ThreatFor(UNIT, start) > 0 then
		return false
	end
	self.openStamp, self.openUNIT = self.openStamp + 1, UNIT
	gridgm:Flood(start, self.acceptOpen, self.OPEN_CELLS)
	return true
end

--from the second road of a pick on, one search from x, z gives them all (PathGM:Fan), made when the first of them is needed
function ScoutTM:scoutFan(UNIT, x, z, roads, frame)
	local pathgm = self.ai.pathgm
	if roads > 1 and UNIT.mtype ~= "air" and not pathgm.fanFrom then
		pathgm:Fan(UNIT.mtype, x, z, self:ScoutCosts(frame, UNIT))
	end
end

--the road in ROUTE of the scout at x, z enters no threat and no danger, looked at every half cell. Who is in one may
--leave it: the threat where the road starts does not count till the road is out of it (a long cannon of the enemy over our
--base would hold every scout there), and of a danger only the way closer to the enemy counts (dangerCloser). If not, the
--point that is in one too. step: of a road under way, the first waypoint ahead of x, z (nil: the first)
function ScoutTM:roadSafe(scout, x, z, step)
	local gridgm, enemyam = self.ai.gridgm, self.ai.enemyam ---@type table, table
	local UNIT, ROUTE = scout.UNIT, scout.ROUTE
	local start = gridgm:RawPosToIndex(x, z)
	local out = not start or enemyam:ThreatFor(UNIT, start) <= 0 ---@type boolean
	local lastX, lastZ = x, z ---@type number, number
	for k = step or 1, scout.routeCount do
		local toX, toZ = ROUTE[2 * k - 1], ROUTE[2 * k]
		local steps = mathMax(1, math.ceil(Toolbox.Distance(toX, toZ, lastX, lastZ) / gridgm.gridSizeHalf))
		for s = 1, steps do
			local px, pz = lastX + (toX - lastX) * s / steps, lastZ + (toZ - lastZ) * s / steps
			local i = gridgm:RawPosToIndex(px, pz)
			local threat = i ~= nil and enemyam:ThreatFor(UNIT, i) > 0
			if threat and out or self:dangerCloser(px, pz, x, z) then
				return false, px, pz
			end
			out = out or not threat
		end
		lastX, lastZ = toX, toZ
	end
	return true
end

--the straight line from x, z to toX, toZ has no threat for UNIT and no danger, every LINE_STEP elmos
function ScoutTM:lineSafe(UNIT, x, z, toX, toZ)
	local gridgm, enemyam = self.ai.gridgm, self.ai.enemyam ---@type table, table
	local length = mathSqrt(Toolbox.DistanceSquared(x, z, toX, toZ))
	local steps = mathMax(1, math.ceil(length / LINE_STEP))
	for s = 1, steps do
		local px, pz = x + (toX - x) * s / steps, z + (toZ - z) * s / steps
		local i = gridgm:RawPosToIndex(px, pz)
		if i and enemyam:ThreatFor(UNIT, i) > 0 or self:inDanger(px, pz) then
			return false
		end
	end
	return true
end

--the turns of the dearer path (ScoutCosts) of the scout from x, z to toX, toZ, in its ROUTE
function ScoutTM:scoutPath(scout, x, z, toX, toZ, frame)
	local UNIT, ROUTE = scout.UNIT, scout.ROUTE
	local COSTS = UNIT.mtype ~= "air" and self:ScoutCosts(frame, UNIT) or nil
	local count = self.ai.pathgm:Path(UNIT.mtype, self.ai.alliesam.LAB_LIST, x, z, toX, toZ, ROUTE, COSTS, true)
	if count == 0 then
		ROUTE[1], ROUTE[2], count = toX, toZ, 1
	end
	Toolbox.ClearTail(ROUTE, 2 * count)
	scout.routeCount, scout.fromX, scout.fromZ = count, x, z
end

--MOVE along the turns of its ROUTE, in its queue (OrderQueue), with one timeout: the length of the road, and true if it
--took the order; the timeout of the scout once it took it
function ScoutTM:scoutGo(scout, x, z)
	local UNIT, ROUTE, count = scout.UNIT, scout.ROUTE, scout.routeCount
	scout.homing = false
	local CMDS, PARAMS, OPTS = self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS
	local length, lastX, lastZ = 0, x, z ---@type number, number, number
	for k = 1, count do
		local px, pz = ROUTE[2 * k - 1], ROUTE[2 * k]
		local POINT = PARAMS[k] or {}
		POINT[1], POINT[2], POINT[3] = px, 0, pz
		CMDS[k], PARAMS[k], OPTS[k] = CMD.MOVE, POINT, k == 1 and 0 or CMD.OPT_SHIFT
		length = length + Toolbox.Distance(px, pz, lastX, lastZ)
		lastX, lastZ = px, pz
	end
	for k = #CMDS, count + 1, -1 do
		CMDS[k], OPTS[k] = nil, nil
	end
	local timeout = MilitaryB.Timeout(UNIT.speed or 0, length)
	local taken = scout:GiveQueue(CMDS, PARAMS, OPTS, timeout) and true or false
	if taken then
		scout.timeout = timeout
	end
	return length, taken
end

function ScoutTM:scoutRoad(scout, x, z, toX, toZ, frame) --to toX, toZ, whatever is on the road: what scoutGo gives
	self:scoutPath(scout, x, z, toX, toZ, frame)
	return self:scoutGo(scout, x, z)
end

--cost in COSTS in the cells within the range of a blob that shoots on the ground (ROUTE_REACH at least) and
--ROUTE_MARGIN
function ScoutTM:BlobCosts(COSTS, cost)
	local gridgm, enemyam = self.ai.gridgm, self.ai.enemyam
	local CELLS = self.AVOID_CELLS
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(enemyam:Blobs(kind)) do
			local KNOWN = BLOB.KNOWN
			if KNOWN.THREAT.G > 0 or BLOB.GUESS.metal > 0 then
				local reach = mathMax(KNOWN.RANGE.G, ROUTE_REACH) + ROUTE_MARGIN + BLOB.radius
				local X, Z = gridgm:RawPosToGrid(BLOB.POS.x, 0, BLOB.POS.z)
				for k = 1, gridgm:AreaCells(X, Z, gridgm:RangeInCells(reach), CELLS) do
					COSTS:Set(CELLS[k], cost)
				end
			end
		end
	end
end

--the costs of a road of a scout of type UNIT: ROUTE_COST in the cells within the reach of a blob that shoots (BlobCosts)
--and of a danger, twice next to one under fire for that type (EnemyAM:ThreatFor), fireCost in the ones under fire; a layer of GridGM, used again, made
--again at another frame, for another type, or when a danger comes, moves or ends
function ScoutTM:ScoutCosts(frame, UNIT)
	local gridgm, enemyam = self.ai.gridgm, self.ai.enemyam ---@type table, table
	local COSTS = self.SCOUT_COSTS or gridgm:NewDense(0)
	if self.SCOUT_COSTS and self.scoutCostsFrame == frame and self.scoutCostsUNIT == UNIT then
		return COSTS
	end
	self.SCOUT_COSTS, self.scoutCostsFrame, self.scoutCostsUNIT = COSTS, frame, UNIT
	self.ai.pathgm:FanOver() --a search with the costs of before is not read with these
	COSTS:Clear()
	self:BlobCosts(COSTS, ROUTE_COST)
	local CELLS = self.AVOID_CELLS
	for _, DANGER in ipairs(self.DANGERS) do
		local X, Z = gridgm:RawPosToGrid(DANGER.x, 0, DANGER.z)
		for k = 1, gridgm:AreaCells(X, Z, gridgm:RangeInCells(DANGER.reach), CELLS) do
			COSTS:Set(CELLS[k], ROUTE_COST)
		end
	end
	local fireCost = ROUTE_COST * mathMax(gridgm.gridSideX, gridgm.gridSideZ) --the longest side of the map within a reach
	for i = 1, gridgm.gridArea do
		if enemyam:ThreatFor(UNIT, i) > 0 then
			COSTS:Set(i, fireCost)
			for _, j in ipairs(gridgm.NEIGHBOURS[i]) do --next to it a diagonal step cuts its corner
				COSTS:Set(j, mathMax(COSTS:Get(j), 2 * ROUTE_COST))
			end
		end
	end
	return COSTS
end

-- the danger

function ScoutTM:inDanger(x, z) --within the reach of a danger
	for _, DANGER in ipairs(self.DANGERS) do
		if Toolbox.DistanceSquared(x, z, DANGER.x, DANGER.z) <= DANGER.reach * DANGER.reach then
			return true
		end
	end
	return false
end

--px, pz of a road from x, z is within the reach of a danger, and closer to it than x, z: who is in one may leave it. With
--the danger on the scout itself (hit by who is not seen) no way out is known: all of it counts
function ScoutTM:dangerCloser(px, pz, x, z)
	for _, DANGER in ipairs(self.DANGERS) do
		local there = Toolbox.DistanceSquared(px, pz, DANGER.x, DANGER.z)
		if there <= DANGER.reach * DANGER.reach then
			local here = Toolbox.DistanceSquared(x, z, DANGER.x, DANGER.z)
			if there < here or here <= SCOUT_REACH * SCOUT_REACH then
				return true
			end
		end
	end
	return false
end

local function wasIn(DANGER, x, z) --x, z is in the circle that the danger had when it was new
	return Toolbox.DistanceSquared(x, z, DANGER.fromX, DANGER.fromZ) <= DANGER.reach * DANGER.reach
end

--x, z is within a danger that was there when the scout picked its cell: its road knew it
function ScoutTM:knownDanger(scout, x, z)
	for _, DANGER in ipairs(self.DANGERS) do
		if DANGER.frame <= scout.TRIP.frame and wasIn(DANGER, x, z) then
			return true
		end
	end
	return false
end

--the scout meets the enemy id (nil: not known who hit it) at x, z: a danger of this reach; if there is one of that
--enemy, or of this scout for an enemy not known, it moves there, with the longest reach. It is a new one, for who knew
--it too, only out of the circle it had (wasIn), or with a longer reach
function ScoutTM:addDanger(scout, id, x, z, reach, frame)
	local DANGERS, DANGER = self.DANGERS, nil ---@type table[], table?
	for n = 1, #DANGERS do
		local OTHER = DANGERS[n]
		if OTHER.id == id and (id or OTHER.scout == scout) then
			DANGER = OTHER
			break
		end
	end
	if not DANGER then
		DANGER = { id = id, reach = 0, WAITED = {} }
		DANGERS[#DANGERS + 1] = DANGER
		if DebugGM.BLACKBOX then
			local text = "event=start enemy=%d scout=%d x=%d z=%d reach=%d"
			DebugGM.BB(frame, self.teamId, "danger", string.format(text, id or -1, scout.id, x, z, reach))
		end
	end
	if reach > DANGER.reach or not wasIn(DANGER, x, z) then
		DANGER.fromX, DANGER.fromZ, DANGER.frame = x, z, frame
	end
	DANGER.scout, DANGER.x, DANGER.z, DANGER.met = scout, x, z, frame
	DANGER.WAITED[scout] = true
	DANGER.reach = mathMax(DANGER.reach, reach)
	self.scoutCostsFrame = -1 --the costs again
end

--the danger n ends; why: trip, home (endDangers) or dead. The line of the black box: the frames since it was last met
function ScoutTM:dropDanger(n, why)
	local DANGER = table.remove(self.DANGERS, n)
	self.scoutCostsFrame = -1
	if DebugGM.BLACKBOX then
		local frame = spGetGameFrame()
		local text = "event=end enemy=%d scout=%d why=%s frames=%d"
		text = string.format(text, DANGER.id or -1, DANGER.scout.id, why, frame - DANGER.met)
		DebugGM.BB(frame, self.teamId, "danger", text)
	end
end

local function noTrips(scout) --dead, on a leak, a radar plane
	return not scout.ready or scout.leak or scout.radarPlane
end

--a scout that met the danger has not finished its retreat; the ones that make no trips (noTrips) are taken away
local function waited(DANGER)
	for scout in pairs(DANGER.WAITED) do
		if noTrips(scout) then
			DANGER.WAITED[scout] = nil
		end
	end
	return next(DANGER.WAITED) ~= nil
end

--the scout at x, z has finished its retreat: the dangers that wait for no other one end, but the ones it is still in
--(stillIn)
function ScoutTM:endDangers(scout, x, z, why)
	local DANGERS = self.DANGERS
	for n = #DANGERS, 1, -1 do
		local DANGER = DANGERS[n]
		if DANGER.WAITED[scout] and not self:stillIn(DANGER, x, z) then
			DANGER.WAITED[scout] = nil
			if not waited(DANGER) then
				self:dropDanger(n, why)
			end
		end
	end
end

--x, z is in the circle of the danger, and as far as we know its enemy is too (EnemyAM:PlaceOf)
function ScoutTM:stillIn(DANGER, x, z)
	local reach2 = DANGER.reach * DANGER.reach
	if not DANGER.id or Toolbox.DistanceSquared(x, z, DANGER.x, DANGER.z) > reach2 then
		return false
	end
	local enemyX, enemyZ = self.ai.enemyam:PlaceOf(DANGER.id)
	return enemyX ~= nil and Toolbox.DistanceSquared(enemyX, enemyZ, DANGER.x, DANGER.z) <= reach2
end

--the dangers that wait for no scout that makes trips, and the preys given up by one that makes none, go to the scout that
--picks
function ScoutTM:takeOver(scout)
	for _, DANGER in ipairs(self.DANGERS) do
		if not waited(DANGER) then
			DANGER.scout, DANGER.WAITED[scout] = scout, true
		end
	end
	for id, by in pairs(self.PREY_LEFT) do
		if noTrips(by) then
			self.PREY_LEFT[id] = scout
		end
	end
end

function ScoutTM:EnemyDead(unitID) --its danger ends, and it is no more a prey given up
	self.PREY_LEFT[unitID] = nil
	for n = #self.DANGERS, 1, -1 do
		if self.DANGERS[n].id == unitID then
			self:dropDanger(n, "dead")
		end
	end
end

local function segmentDistanceSquared(px, pz, ax, az, bx, bz) --of the point p from the segment a - b
	local dx, dz = bx - ax, bz - az
	local length = dx * dx + dz * dz
	local t = length > 0 and ((px - ax) * dx + (pz - az) * dz) / length or 0
	t = t < 0 and 0 or t > 1 and 1 or t
	local cx, cz = ax + t * dx - px, az + t * dz - pz
	return cx * cx + cz * cz
end

--the enemy unitID of type UNIT at x, z, come into sight: a danger for every scout that it can hit, within its range and
--DANGER_MARGIN of the scout or of the road ahead of it (ScoutTM:UnitEnteredLos). Of a scout on a leak, that picks no cell and so knows
--none (knownDanger), only out of the dangers there are: it sees a whole group, and stays
function ScoutTM:ScoutSeen(unitID, UNIT, x, z, frame)
	for _, scout in ipairs(self.SCOUTS) do
		local layer = scout.UNIT.mtype == "air" and "A" or "G"
		if UNIT.isImmobile and layer == "G" then
			self:towerSeen(scout, unitID, UNIT, x, z, frame)
		elseif (UNIT.THREAT[layer] or 0) > 0 then
			local reach = (UNIT.RANGE[layer] or 0) + DANGER_MARGIN
			local sx, sz = scout:Position()
			local near = sx
				and layer == "G"
				and Toolbox.Distance(x, z, sx, sz) <= reach + (scout.UNIT.sightDistance or 0)
			scout.close = scout.close or near or false
			local known = scout.leak and self:inDanger(x, z) or self:knownDanger(scout, x, z)
			if not known and self:onRoad(scout, x, z, reach) then
				self:addDanger(scout, unitID, x, z, reach, frame)
				self:scoutDanger(scout, "danger")
			end
		end
	end
end

--the scout of the ground sees the enemy building unitID: if it is a tower found now, that cuts the road ahead of it or
--has the scout in its range already, it looks for another one (keepCell); an attack ends as for any enemy new near the
--scout that can hit it
function ScoutTM:towerSeen(scout, unitID, UNIT, x, z, frame)
	local BUILDING = self.ai.enemyam.STATICS[unitID]
	if scout.leak or not BUILDING or BUILDING.seen ~= frame or UNIT.maxRange <= 0 then
		return
	elseif scout.aggress then
		if UNIT.THREAT.G > 0 and self:onRoad(scout, x, z, UNIT.RANGE.G + DANGER_MARGIN) then
			self:scoutDanger(scout, "danger")
		end
	elseif self:underTower(scout) or self:roadCut(scout) then
		self:scoutDanger(scout, scout.alarm or "tower")
	end
end

--a known tower has the scout in its range: roadSafe lets the road out of it, that could go on by the tower
function ScoutTM:underTower(scout)
	local x, z = scout:Position()
	local i = x and self.ai.gridgm:RawPosToIndex(x, z)
	return i ~= nil and self.ai.enemyam:ThreatParts(scout.UNIT, i) > 0
end

function ScoutTM:roadCut(scout) --the road ahead of a scout on its way to a cell, or home, is not safe any more (roadSafe)
	local x, z = scout:Position()
	if not x or not (scout.targetCell or scout.homing) then
		return false
	end
	local ROUTE, step, least = scout.ROUTE, 1, math.huge ---@type number[], integer, number
	local lastX, lastZ = scout.fromX, scout.fromZ
	for k = 1, scout.routeCount do --the stretch where it is
		local toX, toZ = ROUTE[2 * k - 1], ROUTE[2 * k]
		local away = segmentDistanceSquared(x, z, lastX, lastZ, toX, toZ)
		if away < least then
			step, least = k, away
		end
		lastX, lastZ = toX, toZ
	end
	return not self:roadSafe(scout, x, z, step)
end

--another safe road from x, z to the cell where the scout goes, its trip the same; false if there is none, or no cell
function ScoutTM:keepCell(scout, x, z, frame)
	if not scout.targetCell then
		return false
	end
	self:scoutPath(scout, x, z, scout.targetX, scout.targetZ, frame)
	return self:roadSafe(scout, x, z) and select(2, self:scoutGo(scout, x, z))
end

--x, z is within reach of the scout, or of the next DANGER_AHEAD elmos of its road (while it goes to its cell)
function ScoutTM:onRoad(scout, x, z, reach)
	local sx, sz = scout:Position()
	if not sx then
		return false
	end
	local reach2 = reach * reach
	if Toolbox.DistanceSquared(x, z, sx, sz) <= reach2 then
		return true
	elseif not scout.targetCell then
		return false
	end
	local ROUTE, lastX, lastZ, ahead = scout.ROUTE, sx, sz, 0 ---@type number[], number, number, number
	for k = self:routeStep(scout, sx, sz), scout.routeCount do
		local px, pz = ROUTE[2 * k - 1] or lastX, ROUTE[2 * k] or lastZ
		local length = Toolbox.Distance(px, pz, lastX, lastZ)
		if ahead + length > DANGER_AHEAD and length > 0 then --the stretch up to DANGER_AHEAD
			local t = (DANGER_AHEAD - ahead) / length
			px, pz = lastX + (px - lastX) * t, lastZ + (pz - lastZ) * t
		end
		if segmentDistanceSquared(x, z, lastX, lastZ, px, pz) <= reach2 then
			return true
		end
		ahead = ahead + length
		if ahead >= DANGER_AHEAD then
			return false
		end
		lastX, lastZ = px, pz
	end
	return false
end

--the waypoint of its road that the scout goes to now: the one after the closest to it
function ScoutTM:routeStep(scout, x, z)
	local ROUTE, best, closest = scout.ROUTE, 1, math.huge
	for k = 1, scout.routeCount do
		local distance = Toolbox.DistanceSquared(x, z, ROUTE[2 * k - 1], ROUTE[2 * k])
		if distance < closest then
			best, closest = k, distance
		end
	end
	return math.min(best + 1, scout.routeCount)
end

--the scout is hit (MilitaryB): a danger around it, where the attacker is if it is known; of one on a leak as in ScoutSeen.
--Within a danger that it knows it is on its way out of it: nothing, but in an attack, that nobody was to hit (hitsSafe).
--A known tower makes no danger for one on the ground: another road, if the tower cuts the one it is on
function ScoutTM:ScoutHit(scout, attacker)
	local frame = spGetGameFrame()
	local x, z = scout:Position()
	local ax, az ---@type number?, number?
	if attacker then
		ax, az = self.ai.enemyam:Where(attacker:ID())
	end
	if not x then
		return
	end
	if attacker and scout.UNIT.mtype ~= "air" and self.ai.enemyam.STATICS[attacker:ID()] then
		if scout.aggress or scout.targetCell and not scout.leak and self:roadCut(scout) then
			self:scoutDanger(scout, scout.aggress and "hit" or scout.alarm or "tower")
		end
		return
	end
	ax, az = ax or x, az or z
	if scout.leak and self:inDanger(ax, az) then
		return
	elseif not scout.aggress and self:knownDanger(scout, ax, az) then
		return
	end
	self:addDanger(scout, attacker and attacker:ID() or nil, ax, az, DANGER_HIT, frame)
	self:scoutDanger(scout, "hit")
end

--a danger new to the scout: it picks again in the next scoutAlarms; how: danger (seen), hit or tower
function ScoutTM:scoutDanger(scout, how)
	if scout.radarPlane then --it looks at its point again
		scout.radarLook = 0
		return
	elseif scout.leak or scout.pushTrip then --it goes on: on a leak, for the push
		return
	end
	scout.alarm, scout.homing = how, false --its road home may be the one in danger
end

--every scout with a danger new to it leaves its trip or its attack and picks again, once for all of them (Hunt); one with
--its road cut by a tower first looks for another one to the same cell; one with an enemy close flees if it has to
function ScoutTM:scoutAlarms(frame)
	for _, scout in ipairs(self.SCOUTS) do
		local how, flees = scout.alarm, false
		scout.alarm = nil
		if scout.close then
			flees, how = self:scoutFlees(scout, how, frame)
		end
		if how and not (flees or scout.leak or scout.pushTrip) then
			local x, z = scout:Position()
			if not (x and how == "tower" and self:keepCell(scout, x, z, frame)) then
				how = how == "tower" and "danger" or how
				if scout.aggress then
					self:endAggress(scout, how, frame)
				end
				self:endScoutTrip(scout, how, frame)
				if x then
					self:pickCell(scout, x, z)
				end
			end
		end
	end
end

-- the flight

--how far SEEN of EnemyAM:InSight is about to hit a scout of the ground: its range and DANGER_MARGIN; nil if it cannot, or
--if it is a building
local function reachOf(SEEN)
	local UNIT = SEEN.UNIT
	return not UNIT.isImmobile and (UNIT.THREAT.G or 0) > 0 and UNIT.RANGE.G + DANGER_MARGIN or nil
end

--an enemy in sight has the scout of the ground at x, z within its reach (reachOf), or farther by no more than what the
--scout sees
function ScoutTM:isClose(scout, x, z)
	local enemyam, sight = self.ai.enemyam, scout.UNIT.sightDistance or 0
	for n = 1, x and scout.UNIT.mtype ~= "air" and enemyam:InSight() or 0 do
		local SEEN = enemyam.SIGHT[n]
		local reach = reachOf(SEEN)
		if reach and Toolbox.DistanceSquared(x, z, SEEN.x, SEEN.z) <= (reach + sight) ^ 2 then
			return true
		end
	end
	return false
end

--the enemies in sight that have the scout at x, z within their reach (reachOf), in AWAY: the way out is the sum of the ways
--away from each, as long as the scout is within its reach. Each is a danger, where it is now, but on a leak. true if
--there is one
function ScoutTM:lookFlight(scout, x, z, frame)
	local enemyam, AWAY = self.ai.enemyam, self.AWAY
	AWAY.x, AWAY.z, AWAY.id, AWAY.depth, AWAY.count = 0, 0, nil, 0, 0
	for n = 1, enemyam:InSight() do
		local SEEN = enemyam.SIGHT[n]
		local reach, distance = reachOf(SEEN), Toolbox.Distance(x, z, SEEN.x, SEEN.z)
		local depth = reach and reach - distance or 0
		if depth > 0 then
			local part = distance > 0 and depth / distance or 0
			AWAY.x, AWAY.z, AWAY.count = AWAY.x + (x - SEEN.x) * part, AWAY.z + (z - SEEN.z) * part, AWAY.count + 1
			if depth > AWAY.depth then
				AWAY.id, AWAY.name, AWAY.depth, AWAY.reach = SEEN.id, SEEN.UNIT.name, depth, reach
				AWAY.enemyX, AWAY.enemyZ = SEEN.x, SEEN.z
			end
			if not scout.leak then
				self:addDanger(scout, SEEN.id, SEEN.x, SEEN.z, reach, frame)
			end
		end
	end
	return AWAY.id ~= nil
end

--how far from x, z along the way wayX, wayZ, far or the first point after it that no enemy in sight has within its reach
--(reachOf). Once it grows all are looked at again
function ScoutTM:pastReach(x, z, wayX, wayZ, far)
	local enemyam, before = self.ai.enemyam, -1
	while far > before do
		before = far
		for n = 1, enemyam:InSight() do
			local SEEN = enemyam.SIGHT[n]
			local reach, dx, dz = reachOf(SEEN) or 0, SEEN.x - x, SEEN.z - z
			local ahead, aside = dx * wayX + dz * wayZ, dz * wayX - dx * wayZ
			local half = mathSqrt(mathMax(0, reach * reach - aside * aside))
			if far > ahead - half and far < ahead + half then
				far = ahead + half
			end
		end
	end
	return far
end

--where the scout at x, z flees: a cell past the reach it is the deepest in (AWAY), by the first of FLIGHT_TURNS that is
--open (flightOpen); nil if none
function ScoutTM:flightTo(scout, x, z)
	local AWAY = self.AWAY
	local length = mathSqrt(AWAY.x * AWAY.x + AWAY.z * AWAY.z)
	local wayX, wayZ = 1, 0 ---@type number, number between two as close, whichever is open
	if length > 0 then
		wayX, wayZ = AWAY.x / length, AWAY.z / length
	end
	local far = AWAY.depth + self.ai.gridgm.gridSize
	for _, turn in ipairs(FLIGHT_TURNS) do
		local ahead, aside = far * math.cos(turn * math.pi / 4), far * math.sin(turn * math.pi / 4)
		local toX, toZ = x + ahead * wayX - aside * wayZ, z + ahead * wayZ + aside * wayX
		if self:flightOpen(scout, x, z, toX, toZ) then
			return toX, toZ
		end
	end
end

--the straight way of the scout from x, z to toX, toZ, every half cell: in the map, where it can go, in the range of no
--known tower (who starts in one may leave it, as roadSafe) nor of an enemy in sight that it gets closer to
function ScoutTM:flightOpen(scout, x, z, toX, toZ)
	local gridgm, enemyam, UNIT = self.ai.gridgm, self.ai.enemyam, scout.UNIT ---@type table, table, table
	local start, seen = gridgm:RawPosToIndex(x, z), enemyam:InSight()
	local out = not start or enemyam:ThreatParts(UNIT, start) <= 0 ---@type boolean
	local steps = math.ceil(Toolbox.Distance(x, z, toX, toZ) / gridgm.gridSizeHalf)
	for s = 1, steps do
		local px, pz = x + (toX - x) * s / steps, z + (toZ - z) * s / steps
		local i = gridgm:RawPosToIndex(px, pz)
		local tower = i and enemyam:ThreatParts(UNIT, i) > 0
		if not i or tower and out or not self.ai.mapgm:Reachable(UNIT.mtype, x, z, px, pz) then
			return false
		end
		out = out or not tower
		for n = 1, seen do
			local SEEN = enemyam.SIGHT[n]
			local there = reachOf(SEEN) and Toolbox.DistanceSquared(px, pz, SEEN.x, SEEN.z) or math.huge
			if there <= SEEN.UNIT.RANGE.G ^ 2 and there < Toolbox.DistanceSquared(x, z, SEEN.x, SEEN.z) then
				return false
			end
		end
	end
	return true
end

--a scout with an enemy close, how: its alarm (nil: none). true if it flees, or its flight is just over, no way open any
--more too: it picks again, or goes back in front of its leak;
--else, with no way out, danger if the enemy is new to it: it picks again, as for one ahead on its road
function ScoutTM:scoutFlees(scout, how, frame)
	local FLIGHT, x, z = scout.FLIGHT, scout:Position()
	scout.close = self:isClose(scout, x, z)
	if not x or scout.aggress or scout.pushTrip then
		self:endFlight(scout, "push", frame)
		return false, how
	end
	local AWAY, met, toX, toZ = self.AWAY, self:lookFlight(scout, x, z, frame), nil, nil
	if met then
		toX, toZ = self:flightTo(scout, x, z)
	end
	if not toX and FLIGHT.on then
		local ENEMY = self.ai.enemyam.ENEMIES[FLIGHT.id]
		local away = met and "shut" or ENEMY and ENEMY.set == "los" and "away" or "lost"
		self:endFlight(scout, self.ai.enemyam:Alive(FLIGHT.id) and away or "killed", frame)
		if scout.leak then
			scout.lineX = nil --a new MOVE (linePlace)
			self:scoutLeak(scout, x, z, frame)
		else
			self:pickCell(scout, x, z)
		end
		return true
	elseif not toX then
		local known = not met or self:knownDanger(scout, AWAY.enemyX, AWAY.enemyZ)
		return false, how or not known and "danger" or nil
	end
	if not FLIGHT.on then
		self:endScoutTrip(scout, how == "hit" and how or "danger", frame)
		self:release(scout)
		scout.homing = false
		FLIGHT.on, FLIGHT.frame, FLIGHT.x, FLIGHT.z, FLIGHT.id = true, frame, x, z, AWAY.id
		if DebugGM.BLACKBOX then
			local text = "event=start scout=%d def=%s enemy=%d by=%s enemies=%d x=%d z=%d distance=%d reach=%d leak=%d"
			local name, far, leak = scout.UNIT.name or "?", AWAY.reach - AWAY.depth, scout.leak and 1 or 0
			text = text:format(scout.id, name, AWAY.id, AWAY.name or "?", AWAY.count, x, z, far, AWAY.reach, leak)
			DebugGM.BB(frame, self.teamId, "flight", text)
		end
	end
	scout:Order(CMD.MOVE, toX, toZ, scout:TimeoutTo(x, z, toX, toZ))
	return true
end

--the flight of the scout is over, if it is on; how: away (out of the reach of all), shut (no way is open any more), lost
--(its enemy is out of sight), killed (its enemy), dead (the scout), push (it goes to look at the target of one). The line
--flight of the black box: how long it was,
--how far from where it began, how far the enemy is now (-1: not known), if on a leak
function ScoutTM:endFlight(scout, how, frame)
	local FLIGHT = scout.FLIGHT
	if not FLIGHT.on then
		return
	end
	FLIGHT.on = false
	if DebugGM.BLACKBOX then
		local x, z = scout:Position()
		local enemyX, enemyZ = self.ai.enemyam:PlaceOf(FLIGHT.id)
		local far = x and Toolbox.Distance(x, z, FLIGHT.x, FLIGHT.z) or -1
		local distance = x and enemyX and Toolbox.Distance(x, z, enemyX, enemyZ) or -1
		local text = "event=end scout=%d enemy=%d how=%s frames=%d far=%d distance=%d leak=%d"
		local leak = scout.leak and 1 or 0
		text = text:format(scout.id, FLIGHT.id, how, frame - FLIGHT.frame, far, distance, leak)
		DebugGM.BB(frame, self.teamId, "flight", text)
	end
end

-- the aggression

--the scout at x, z fires at the enemy unitID of type UNIT at preyX, preyZ and nobody fires at it (pandaro): the prey is
--unarmed on the ground or of a range shorter than its own, and no other enemy known (ControlAM:MayFire) reaches the
--place it fires from: where it is, or at its range from the prey on the straight way there
function ScoutTM:hitsSafe(scout, x, z, unitID, UNIT, preyX, preyZ)
	local range = scout.UNIT.RANGE.G
	if UNIT.RANGE.G >= range then
		return false
	end
	local distance = Toolbox.Distance(x, z, preyX, preyZ)
	if distance > range then
		local part = range / distance
		x, z = preyX + (x - preyX) * part, preyZ + (z - preyZ) * part
	end
	return not self.ai.controlam:MayFire(x, z, unitID)
end

--an enemy in sight (EnemyAM:InSight) within the reach of the armed scout that it hits with nobody hitting it (hitsSafe;
--the prey first, then the closest) and that no scout gave up (PREY_LEFT): it attacks it; true if so
function ScoutTM:preyFor(scout, x, z, frame)
	self:ScoutWant()
	local reach = (scout.UNIT.sightDistance or 0) * (1 + self.scoutPush)
	local best, bestPrey, closest = nil, false, math.huge ---@type integer?, boolean, number
	local enemyam = self.ai.enemyam ---@type table
	local SIGHT = enemyam.SIGHT ---@type table[]
	for n = 1, enemyam:InSight() do
		local ENEMY = SIGHT[n] --[[@as table]]
		local UNIT = ENEMY.UNIT ---@type table
		if UNIT.category ~= "object" and UNIT.mtype ~= "air" then
			if not self.PREY_LEFT[ENEMY.id] then
				local ex, ez = ENEMY.x, ENEMY.z
				local distance = Toolbox.DistanceSquared(x, z, ex, ez)
				local category = UNIT.category ---@type string
				local prey = PREY[category] == true
				if distance <= reach * reach and (prey and not bestPrey or prey == bestPrey and distance < closest) then
					if self:hitsSafe(scout, x, z, ENEMY.id, UNIT, ex, ez) then
						best, bestPrey, closest = ENEMY.id, prey, distance
					end
				end
			end
		end
	end
	for _, BUILDING in pairs(enemyam.STATICS) do
		if PREY[BUILDING.UNIT.category] and enemyam:Alive(BUILDING.id) then
			local POS = BUILDING.POS
			local distance = Toolbox.DistanceSquared(x, z, POS.x, POS.z)
			local better = not bestPrey or distance < closest
			local left = self.PREY_LEFT[BUILDING.id]
			if better and distance <= reach * reach and not left then
				if self:hitsSafe(scout, x, z, BUILDING.id, BUILDING.UNIT, POS.x, POS.z) then
					best, bestPrey, closest = BUILDING.id, true, distance
				end
			end
		end
	end
	if not best then
		return false
	end
	self:aggress(scout, best, frame)
	return true
end

function ScoutTM:aggress(scout, unitID, frame) --ATTACK it, till turnAggress ends it
	self:endScoutTrip(scout, "aggress", frame)
	self:release(scout)
	scout.homing = false
	scout.aggress, scout.aggressLook = unitID, frame
	scout.aggressFar, scout.aggressHealth = math.huge, math.huge
	local TRIP = scout.TRIP
	TRIP.aggressFrame = frame
	local enemyam = self.ai.enemyam ---@type table
	local ENEMY = enemyam.ENEMIES[unitID] or enemyam.STATICS[unitID] ---@type table?
	TRIP.prey = ENEMY and ENEMY.UNIT and ENEMY.UNIT.name or "?"
	scout:OrderOnUnit(CMD.ATTACK, unitID)
end

--from the last look to this one the scout at x, z got closer to firing at its prey, or the prey lost health; the health
--of a prey out of our sight is the last one seen. The first look of an attack always gains
function ScoutTM:aggressGains(scout, x, z, unitID, preyX, preyZ)
	local far = mathMax(0, Toolbox.Distance(x, z, preyX, preyZ) - scout.UNIT.RANGE.G)
	local health = self.ai.enemyam:Health(unitID) or scout.aggressHealth
	local gains = far < scout.aggressFar or health < scout.aggressHealth
	scout.aggressFar, scout.aggressHealth = far, health
	return gains
end

--the prey is dead (killed), out of sight (gone); every SCOUT_LOOK_FRAMES, longer than any armed scout takes to reload:
--the scout may be hit (weak: hitsSafe), or it gains nothing (vain: aggressGains)
function ScoutTM:turnAggress(scout, x, z, frame)
	local unitID = scout.aggress --[[@as integer]]
	local enemyam = self.ai.enemyam ---@type table
	local how = nil ---@type string?
	if not enemyam:Alive(unitID) then
		how = "killed"
	elseif not enemyam.STATICS[unitID] and (enemyam.ENEMIES[unitID] or {}).set ~= "los" then
		how = "gone"
	elseif frame - scout.aggressLook >= SCOUT_LOOK_FRAMES then
		scout.aggressLook = frame
		local preyX, preyZ = enemyam:Where(unitID)
		local ENEMY = enemyam.STATICS[unitID] or enemyam.ENEMIES[unitID]
		if preyX and not self:hitsSafe(scout, x, z, unitID, ENEMY.UNIT, preyX, preyZ) then
			how = "weak"
		elseif preyX and not self:aggressGains(scout, x, z, unitID, preyX, preyZ) then
			how = "vain"
		end
	end
	if how then
		self:endAggress(scout, how, frame)
	end
end

function ScoutTM:openPrey(scout) --the scout arrived at a cell: the preys that wait for it are open to all
	for id, by in pairs(self.PREY_LEFT) do
		if by == scout then
			self.PREY_LEFT[id] = nil
		end
	end
end

--the attack ends: a prey still alive is one given up (PREY_LEFT); one may die before the look that says killed
function ScoutTM:endAggress(scout, how, frame)
	if how ~= "killed" and self.ai.enemyam:Alive(scout.aggress) then
		self.PREY_LEFT[scout.aggress] = scout
	end
	self.AGGRESS_ENDS[how] = (self.AGGRESS_ENDS[how] or 0) + 1
	if DebugGM.BLACKBOX then
		local TRIP = scout.TRIP
		local text = string.format(
			"scout=%d def=%s kind=aggress prey=%s id=%d frames=%d how=%s push=%.2f",
			scout.id,
			scout.UNIT.name or "?",
			TRIP.prey,
			scout.aggress,
			frame - TRIP.aggressFrame,
			how,
			self.scoutPush
		)
		DebugGM.BB(frame, self.teamId, "scout", text)
	end
	scout.aggress = false
end

-- the scout of the push (TacticTM: tactic_push.lua)

--the scout of the push (order 56, pandaro: a push is weighed with scouts, lost ones too, never blind): when a gather
--starts, the scout of the team closest to the spot (not a radar plane, nor one on a leak) leaves
--what it does and goes there by its road (scoutRoad), whatever the danger; arrived, dead or out of time, its trip is
--over (pushScoutState: arrived, going, dead, timeout, none). One a push: the scout of the push before, if still going,
--scouts again as the others
function ScoutTM:sendPushScout(x, z, frame)
	if self.pushScout then
		self.pushScout.pushTrip = false
	end
	self.pushScout, self.pushScoutState = nil, "none"
	local best, closest = nil, math.huge ---@type table?, number
	for _, scout in ipairs(self.SCOUTS) do
		local scoutX, scoutZ = scout:Position()
		if scoutX and not scout.radarPlane and not scout.leak then
			local distance = Toolbox.DistanceSquared(x, z, scoutX, scoutZ)
			if distance < closest then
				best, closest = scout, distance
			end
		end
	end
	local i = best and self.ai.gridgm:RawPosToIndex(x, z)
	if not best or not i then
		return
	end
	if best.aggress then
		self:endAggress(best, "push", frame)
	end
	self:endScoutTrip(best, "push", frame)
	self:release(best)
	local scoutX, scoutZ = best:Position()
	best.targetCell, best.targetX, best.targetZ, best.pushTrip = i, x, z, true
	local TRIP = best.TRIP
	TRIP.on, TRIP.frame, TRIP.cell, TRIP.value, TRIP.roads = true, frame, i, 0, 0
	TRIP.road = self:scoutRoad(best, scoutX, scoutZ, x, z, frame)
	self.pushScout, self.pushScoutState = best, "going"
end

--the trip of the scout of the push is over: how (arrived, timeout, dead)
function ScoutTM:PushScoutOver(scout, how)
	if scout.pushTrip then
		scout.pushTrip = false
		self.pushScoutState = how
	end
end

-- how many scouts

--the scouts wanted (see the top of the file), again every SCOUT_LOOK_FRAMES
function ScoutTM:ScoutWant()
	local frame = spGetGameFrame()
	if frame - self.scoutWantFrame < SCOUT_LOOK_FRAMES then
		return self.scoutWant
	end
	self.scoutWantFrame = frame
	local known, area, sight = self.ai.controlam:KnownPart(self:scoutType(), self.ai.alliesam:Base(self.teamId))
	self.scoutArea, self.scoutSight, self.scoutKnown, self.scoutPush = area, sight, known, 1 - known
	local DEATHS = self.SCOUT_DEATHS
	while DEATHS[1] and DEATHS[1] <= frame - SCOUT_LOSS_FRAMES do
		table.remove(DEATHS, 1)
	end
	self.scoutLoss = #DEATHS / mathMax(#self.SCOUTS, 1)
	local before = (SCOUTS_BASE + SCOUTS_PUSH * self.scoutPush) / (1 + SCOUT_LOSS_WEIGHT * self.scoutLoss)
	local metal, raiders = before * (self.scoutCost or 0), self.ai.raidertm:RaidersAlive()
	self.scoutBefore, self.scoutRaiders = before, raiders
	self.scoutWant = mathMax(SCOUTS_LEAST, metal > 0 and before * metal / (metal + raiders) or before)
	return self.scoutWant
end

function ScoutTM:Known() --0 to 1, of ScoutWant
	self:ScoutWant()
	return self.scoutKnown
end

--the type of our scouts whose area counts (ScoutWant): of the first one on the ground, or of the air if all of them
--fly; nil without scouts
function ScoutTM:scoutType()
	local UNIT = nil ---@type table?
	for _, scout in ipairs(self.SCOUTS) do
		UNIT = scout.UNIT
		if UNIT.mtype ~= "air" then
			break
		end
	end
	return UNIT
end

--the line know of the black box: what we know, the mean age of the cells in seconds and over the time of the game, the
--scouts wanted, without the raiders too, and their metal; the scouts, the radars of the alliance (AlliesAM) and the part of the cells of the map that they reach.
--Of ScoutWant the last answer that the game asked
function ScoutTM:knowLine(frame)
	local alliesam, gridgm, scoutedam = self.ai.alliesam, self.ai.gridgm, self.ai.scoutedam ---@type table, table, table
	local covered = 0
	for i = 1, gridgm.gridArea do
		local POS = gridgm.CELLS[i].POS --[[@as table]]
		if alliesam:InRadar(POS.x, POS.z) then
			covered = covered + 1
		end
	end
	local text = string.format(
		"area=%.2f sight=%.2f known=%.2f age=%.0f unscouted=%.2f want=%.1f before=%.1f raiders=%d scouts=%d loss=%.2f dangers=%d radars=%d radar_cover=%.3f %s",
		self.scoutArea,
		self.scoutSight,
		self.scoutKnown,
		scoutedam:MeanAge() / Toolbox.SECOND,
		scoutedam:Unscouted(),
		self.scoutWant,
		self.scoutBefore,
		self.scoutRaiders,
		#self.SCOUTS,
		self.scoutLoss,
		#self.DANGERS,
		alliesam:Radars(),
		covered / gridgm.gridArea,
		self:ScoutEndsText()
	)
	DebugGM.BB(frame, self.teamId, "know", text)
end

-- debug drawing: where each scout goes

function ScoutTM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local FROM, TO = self.DRAW_FROM, self.DRAW_TO
	for _, scout in ipairs(self.SCOUTS) do
		local x, z = scout:Position()
		if x and scout.targetCell then
			FROM.x, FROM.z, TO.x, TO.z = x, z, scout.targetX, scout.targetZ
			self.map:DrawLine(FROM, TO, Toolbox.COLOURS.aqua, "scout", true, DebugGM.CHANNELS.scouttm)
		end
	end
end

-- the record

--the line scout of the black box at the end of a trip to a cell: arrived, danger, hit, timeout, aggress, dead
function ScoutTM:endScoutTrip(scout, how, frame)
	local TRIP = scout.TRIP
	if not TRIP or not TRIP.on then
		return
	end
	TRIP.on = false
	self.SCOUT_ENDS[how] = (self.SCOUT_ENDS[how] or 0) + 1
	if not DebugGM.BLACKBOX then
		return
	end
	local POS = self.ai.gridgm.CELLS[TRIP.cell].POS --[[@as table]]
	local text = string.format(
		"scout=%d def=%s kind=cell cell=%d x=%d z=%d value=%d road=%d frames=%d how=%s push=%.2f roads=%d",
		scout.id,
		scout.UNIT.name or "?",
		TRIP.cell,
		mathFloor(POS.x),
		mathFloor(POS.z),
		mathFloor(TRIP.value),
		mathFloor(TRIP.road),
		frame - TRIP.frame,
		how,
		self.scoutPush,
		TRIP.roads
	)
	DebugGM.BB(frame, self.teamId, "scout", text)
end

local function keyedText(COUNT, KEYS) --"a:1,b:0" of the keys in order
	local parts = {}
	for n, key in ipairs(KEYS) do
		parts[n] = key .. ":" .. (COUNT[key] or 0)
	end
	return table.concat(parts, ",")
end

function ScoutTM:ScoutEndsText() --"arrived:3,danger:1,...;killed:1,..." of the scouts so far
	local parts = {}
	for _, how in ipairs({ "arrived", "danger", "hit", "timeout", "aggress", "dead", "push", "leak" }) do
		parts[#parts + 1] = how .. ":" .. (self.SCOUT_ENDS[how] or 0)
	end
	return table.concat(parts, ",") .. ";" .. keyedText(self.AGGRESS_ENDS, AGGRESS_ENDS)
end

shard_include("scout_leak")
