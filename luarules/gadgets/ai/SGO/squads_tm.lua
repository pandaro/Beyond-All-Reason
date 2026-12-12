shard_include("toolbox")
shard_include("debug_gm")
shard_include("order_queue")

--the executor of the army: the squads as things, and every order to the units that fight (SGO 3, task 3). MilitaryTM
--decides (the mission, the goal, the road to keep or to avoid, to engage or to retreat, and where) and SquadsTM does
--it: the squads and their units, the squad that forms in each network of movement and its rally point, merges and
--splits (squads_split.lua), the support (squads_supports.lua), the way to the goal (squads_move.lua), the orders with
--their timeouts, and the turns that count them (a squad gets at most one order a turn). It is the only one that calls
--game:GiveOrder for the army: the missions and MilitaryB ask it. What it does reports to MilitaryTM (the end of a trip,
--of an engagement, the way back to the rally point). It has no Update of its own: it works in the turn of MilitaryTM
SquadsTM = class(Module)

--TEMPORARY: the numbers of the orders
local STEP_SHARE = 0.8 --@tune 0.4 1 share of the units of a squad idle within REACHED of its goal, or step, that reaches it
--the timeout of every MOVE and FIGHT: the frame of the order, and the road over the speed of the slowest unit by
--TIMEOUT_FACTOR, and TIMEOUT_MARGIN frames
local TIMEOUT_FACTOR = 2 --@tune 1 4
local TIMEOUT_MARGIN = 300 --@tune 150 600

local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitIsBuilding = Spring.GetUnitIsBuilding
local spGetUnitHealth = Spring.GetUnitHealth
local mathSqrt = math.sqrt
local mathFloor = math.floor
local mathMin = math.min

function SquadsTM:Name()
	return "SquadsTM"
end

function SquadsTM:internalName()
	return "squadstm"
end

function SquadsTM:Scope()
	return "team"
end

function SquadsTM:Init()
	self.DebugEnabled = false ---@type boolean
	self.SQUADS = {} ---@type table[] all of them, in a row
	self.FORMING = {} ---@type table<string, table?> mtype -> the squad that forms at its rally point
	self.RALLY = {} ---@type table<string, table?> mtype -> x, z of its rally point (the door of its lab)
	self.UNITS_OF = {} ---@type table<string, integer> mtype -> its units in the squads
	self.squadCount = 0 ---@type integer the squads made so far, for their ids
	self.SUPPORTS = {} ---@type table[] the MilitaryB of the support units, in a row
	self.PARAMS = { 0, 0, 0 } ---@type number[] of the orders of a squad
	self.GUARD_PARAMS = { 0 } ---@type number[] the unit of an order on a unit to a squad (GUARD, ATTACK)
	self.PATH = {} ---@type number[] the turns of a road (KeepAway)
	---@type integer[], table[], integer[] the queue of the leader of an escort: commands, params, options
	self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS = {}, {}, {}
	self.airHitFrame = nil ---@type integer? the first hit of a plane on a unit of a squad of attack
	self.turn = 0 ---@type integer the turns of MilitaryTM so far: the orders of a squad are counted by turn
	self.turnOrdersMost = 0 ---@type integer the most orders that a squad had in a turn (1, by construction)
	self.orders = 0 ---@type integer the orders to whole squads so far
	self.sameOrders = 0 ---@type integer the orders to whole squads not given again: the squad had them (Order)
	self.otherOrders = 0 ---@type integer the orders of the other kinds so far: to units, on units, queues
	---@type table<string, integer> supports attached, antiair with an attack, antiair with a garrison that planes hit
	self.counts = { attached = 0, aaAttack = 0, aaGarrison = 0 }
end

function SquadsTM:NewTurn() --MilitaryTM starts its turn: every squad may have an order again
	self.turn = self.turn + 1
end

-- the squads

function SquadsTM:newSquad(mtype, UNIT)
	self.squadCount = self.squadCount + 1
	local RALLY = self.RALLY[mtype]
	local SQUAD = {
		id = self.squadCount,
		mtype = mtype,
		UNIT = UNIT, --one of its units: what it risks
		MEMBERS = {}, --the MilitaryB
		IDS = {}, --their unit IDs, for the orders
		dirty = false, --IDS are not the ones of MEMBERS
		force = 0, --metal of its units
		state = "forming", --forming, active, retreating
		gone = false, --empty, or joined to another squad
		airHit = false, --planes hit it, or its anchor if a garrison, at airHitFrame (squads_supports.lua)
		airHitFrame = -1,
		airHitRange = 0, --the range on the air of the antiair that asked it
		rallyX = RALLY and RALLY.x or 0,
		rallyZ = RALLY and RALLY.z or 0,
		formAnchor = false, --it forms at an anchor, not at the rally point of the lab (military_anchors.lua)
		centreX = 0,
		centreZ = 0,
		MISSION = false, --of an active squad, until it is over
		--the goal of the mission: where, how much threat, the road to it; of an attack, the blob, its kind and the
		--cell; of a defense, the point of ControlAM (false at an anchor: hold true, anchor its kind)
		GOAL = {
			x = 0,
			z = 0,
			blobId = 0,
			blobKind = "",
			cell = 0,
			POINT = false,
			hold = false,
			anchor = "",
			threat = 0,
			need = 0, --of an attack: the force that it needs
			road = 0,
			raidKind = "", --of a raid (military_raid.lua): the kind of its target, its unit, its order, the builder it guards
			raidId = 0,
			raidOrder = "",
			builder = 0,
			airEscort = 0, --of the planes (military_air.lua, military_bomb.lua)
			airPressure = 0,
			bombId = 0,
			bombName = "",
			bombValue = 0,
		},
		arrived = false, --STEP_SHARE of it was idle at the goal
		engaged = false, --the frame it was engaged (military_engage.lua), false if not
		contactFrame = 0, --the last frame of a contact: a unit hit, or an enemy within its range
		hitRange = 0, --the range of the enemy that hit it last, at hitFrame (military_engage.lua, Circle)
		hitFrame = 0,
		formFight = false, --forming, it FIGHTs to an enemy in contact (military_engage.lua)
		orderTurn = -1, --the turn of its last order (SquadsTM.turn)
		turnOrders = 0, --its orders in that turn
		members = 0, --another number when its units change (rebuild)
		--its last order to the whole squad (Order): command, point, its units and the orders of the other kinds by then
		sentCmd = 0,
		sentX = 0,
		sentZ = 0,
		sentMembers = -1,
		sentOthers = -1,
		--retreating: where to, the kind of the place (turret, anchor, squad, road, rally) and the squad to join there
		backX = 0,
		backZ = 0,
		backKind = "",
		backJoin = false,
		backFrame = 0, --when it started to retreat
		--the damage it took: in the window from hurtStart, and in the one before (military_engage.lua)
		hurtStart = 0,
		hurtNow = 0,
		hurtLast = 0,
		--the road home of the last KeepAway: where from and where to, and its turns (count of them, x and z)
		KEEP = { fromX = 0, fromZ = 0, toX = 0, toZ = 0, count = -1, PATH = {} },
		chase = false, --a garrison that fights an enemy that came into sight near its anchor (military_defense.lua)
		--the blob that a garrison stands for (false if none), where it stands (military_interpose.lua)
		interpose = false,
		interX = 0,
		interZ = 0,
		joining = false, --the squad of the same attack that it joins once near (military_squads.lua)
		--on the way (military_route.lua): the last look at its road, on a road that avoids, the frame it waits since
		--(false if not) and where
		avoidFrame = 0,
		avoiding = false,
		waiting = false,
		waitX = 0,
		waitZ = 0,
		pulledTurn = -1, --the turn it was looked at as a garrison to join an attack
		chaseX = 0,
		chaseZ = 0,
		timeout = 0, --the frame after which the last order to the squad is dropped
		refusedFrame = -1, --of the last order to the squad that the outbox refused (Outcome)
		waitUntil = -1, --while it forms, the frame its wait for force ends (MilitaryTM:waitOver); -1: no wait
		serial = 0, --of the last order to the whole squad: its units idle since then have it
		--on the way, as steps or escort (squads_move.lua): the phase, "" once it fights
		phase = "",
		STEPS = {}, --the turns of the path, x and z; the last one is the goal
		steps = 0, --the turns before the goal
		step = 0, --the one it goes to
		leader = false, --the MilitaryB that the others guard, in an escort
		ESCORT_IDS = {}, --the unit IDs but the leader's
		--blob id -> the force that an attack on it needs, at the target and on the road, the road alone, the target alone:
		--measured at the frame needsFrame from needsX, needsZ (military_route.lua)
		NEEDS = {},
		ROADS = {},
		TARGETS = {},
		--the needs at the points of its roads in the frame, for its force: hash -> n, and x, z, need (military_route.lua)
		ROAD_MEMO = { AT = {}, X = {}, Z = {}, NEED = {}, frame = -1, force = -1, count = 0 },
		needsFrame = -1000,
		needsX = 0,
		needsZ = 0,
		bestRatio = math.huge, --of its last MilitaryTM:BestRatio (military_attack.lua)
		--the state of each mission that has one, written by its file only: STATE[name of the mission] (MISSION.NewState)
		STATE = {},
		--what only the lines need (DebugGM.LINES.militaryStats, DebugGM.BLACKBOX): the trip, the engagement, the
		--interposition, and the line of each mission that has one: LOG[name of the mission] (MISSION.NewLog)
		LOG = {
			--the trip to the goal of a mission, for its lines (DebugGM.LINES.militaryStats, DebugGM.BLACKBOX)
			TRIP = {
				on = false,
				mission = "",
				frame = 0,
				units = 0,
				force = 0,
				road = 0,
				arrived = -1,
				lost = 0,
				orders = 0,
				avoided = 0, --roads that avoid a bad contact
				waited = 0, --waits for the force
			},
			--the wait of a squad that forms (MilitaryTM:waitOver): from when, the metal it lacked, the metal a second of
			--the labs then, its line written
			WAIT = { from = 0, lacking = 0, rate = 0, over = false },
			--the engagement: its start, the estimate then and the lowest since, the courage, the forces then, the units
			--then, and the metal lost and killed near it since (military_engage.lua)
			ENGAGEMENT = {
				frame = 0,
				estimate = 0,
				least = 0,
				courage = 1,
				ours = 0,
				enemy = 0,
				units = 0,
				lost = 0,
				killed = 0,
				--the count without what is not of the fight (endEngagement): lost by the squad, mobile and armed
				--killed and lost, buildings killed and lost, shared among the engaged squads near a death; lost in the
				--first MIN_ENGAGE frames, of ours mobile and armed and of the squad
				squadLost = 0,
				armedKilled = 0,
				armedLost = 0,
				buildingsKilled = 0,
				buildingsLost = 0,
				earlyLost = 0,
				earlySquadLost = 0,
				unseen = false, --an attacker not seen was measured in it
				by = "", --what started it, where the squad was, how far from the base, blobs seen in it
				place = "",
				base = 0,
				known = 0,
				--what was in the fight then, and at the lowest estimate (SGO 3, task 6): our turrets, the blobs of the
				--enemy, those arriving, those seen, the units of the squad, the forces, when, how far the squad went
				turrets = 0,
				blobs = 0,
				arriving = 0,
				x = 0,
				z = 0,
				leastTurrets = 0,
				leastBlobs = 0,
				leastKnown = 0,
				leastUnits = 0,
				leastOurs = 0,
				leastEnemy = 0,
				leastFrame = 0,
				moved = 0,
				--the metal of the mobile enemies on the ground in the fight: in the blobs (known and guessed), and seen
				--now by EnemyAM; the frames since the blobs of the ground were made. Then and at the lowest estimate
				inBlobs = 0,
				seen = 0,
				age = 0,
				leastInBlobs = 0,
				leastSeen = 0,
				leastAge = 0,
				--how long the fight lasts in the estimate, in seconds, then and at the lowest; those arriving at the
				--lowest
				seconds = 0,
				leastSeconds = 0,
				leastArriving = 0,
			},
			INTERPOSE = { frame = 0, blob = 0, metal = 0, what = "", engaged = false }, --of a garrison (military_interpose.lua)
		},
		who = "military:" .. mtype .. ":" .. self.squadCount, --for the lines of TacticTM
	}
	for name, MISSION in pairs(MilitaryTM.MISSIONS) do
		if MISSION.NewState then
			SQUAD.STATE[name] = MISSION.NewState()
		end
		if MISSION.NewLog then
			SQUAD.LOG[name] = MISSION.NewLog()
		end
	end
	self.SQUADS[#self.SQUADS + 1] = SQUAD
	return SQUAD
end

function SquadsTM:forming(mtype, UNIT) --the squad that forms at the rally point of mtype, made if there is none
	local SQUAD = self.FORMING[mtype]
	if not SQUAD then
		SQUAD = self:newSquad(mtype, UNIT)
		self.FORMING[mtype] = SQUAD
		self.ai.militarytm:formingRally(SQUAD)
	end
	return SQUAD
end

function SquadsTM:removeSquad(SQUAD) --it is empty: gone from the list, its intent let go
	SQUAD.gone = true
	if self.FORMING[SQUAD.mtype] == SQUAD then
		self.FORMING[SQUAD.mtype] = nil
	end
	local SQUADS = self.SQUADS
	for n = 1, #SQUADS do
		if SQUADS[n] == SQUAD then
			table.remove(SQUADS, n)
			break
		end
	end
	self.ai.tactictm:Release(SQUAD)
end

function SquadsTM:addMember(SQUAD, behaviour)
	SQUAD.MEMBERS[#SQUAD.MEMBERS + 1] = behaviour
	behaviour.squad, behaviour.idleSerial = SQUAD, -1 --its idles before are not of this squad
	SQUAD.force = SQUAD.force + behaviour.UNIT.metalCost
	SQUAD.dirty = true
end

--the unit joins SQUAD (nil: the squad that forms in its network, made if there is none), and counts in its network
function SquadsTM:enlist(behaviour, SQUAD)
	local mtype = behaviour.UNIT.mtype
	self.UNITS_OF[mtype] = (self.UNITS_OF[mtype] or 0) + 1
	SQUAD = SQUAD or self:forming(mtype, behaviour.UNIT)
	self:addMember(SQUAD, behaviour)
	return SQUAD
end

function SquadsTM:formed(SQUAD) --it no longer forms: it took a mission; its wait is over
	self.FORMING[SQUAD.mtype] = nil
	SQUAD.waitUntil = -1
end

function SquadsTM:Door(mtype, x, z) --the rally point of the network: the door of its lab, where its first unit came out
	local RALLY = self.RALLY[mtype] or {}
	RALLY.x, RALLY.z = x, z
	self.RALLY[mtype] = RALLY
end

--the units of FROM go to INTO; each gets the order of INTO if it has a goal. FROM is gone, its trip ended as how
--(over if nil)
function SquadsTM:merge(FROM, INTO, how)
	local militarytm = self.ai.militarytm ---@type table its trip and its engagement end there
	militarytm:endTrip(FROM, how or "over", spGetGameFrame())
	militarytm:disengage(FROM, how or "over", spGetGameFrame())
	local MEMBERS = FROM.MEMBERS
	for n = 1, #MEMBERS do
		local behaviour = MEMBERS[n]
		self:addMember(INTO, behaviour)
		if INTO.state == "active" then
			MilitaryMove.Join(self, INTO, behaviour)
		end
		MEMBERS[n] = nil
	end
	FROM.force = 0
	self:removeSquad(FROM)
end

--the unit is out of its squad (dead, or to be repaired); the squad is gone with its last unit, its trip ended as how
function SquadsTM:leave(behaviour, how)
	local SQUAD = behaviour.squad
	if not SQUAD then
		return
	end
	behaviour.squad = nil
	local MEMBERS = SQUAD.MEMBERS
	for n = 1, #MEMBERS do
		if MEMBERS[n] == behaviour then
			table.remove(MEMBERS, n)
			break
		end
	end
	local mtype = SQUAD.mtype
	self.UNITS_OF[mtype] = self.UNITS_OF[mtype] - 1
	SQUAD.force = SQUAD.force - behaviour.UNIT.metalCost
	SQUAD.dirty = true
	if #MEMBERS == 0 then
		local militarytm = self.ai.militarytm ---@type table its trip, its engagement, its interposition end there
		militarytm:endTrip(SQUAD, how, spGetGameFrame())
		militarytm:disengage(SQUAD, how, spGetGameFrame())
		militarytm:endInterpose(SQUAD, how, spGetGameFrame())
		self:removeSquad(SQUAD)
	elseif SQUAD.state == "active" then
		MilitaryMove.Dead(self, SQUAD, behaviour)
	end
end

--back where the squads form (or its order dropped): it joins the squad that forms, or forms itself, at the anchor that
--lacks the most garrison (it goes there) or where it is
function SquadsTM:toForming(SQUAD)
	local FORMING = self.FORMING[SQUAD.mtype]
	if FORMING and FORMING ~= SQUAD then
		self:merge(SQUAD, FORMING)
		return
	end
	SQUAD.state = "forming"
	self.FORMING[SQUAD.mtype] = SQUAD
	self.ai.militarytm:formingRally(SQUAD)
	local far = Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, SQUAD.rallyX, SQUAD.rallyZ)
		> MilitaryTM.REACHED * MilitaryTM.REACHED
	if SQUAD.formAnchor and far and self:mayOrder(SQUAD) then
		self:Order(SQUAD, CMD.MOVE, SQUAD.rallyX, SQUAD.rallyZ, math.huge)
	end
end

function SquadsTM:rebuild(SQUAD) --IDS from MEMBERS, used again
	local MEMBERS, IDS = SQUAD.MEMBERS, SQUAD.IDS
	for n = 1, #MEMBERS do
		IDS[n] = MEMBERS[n].id
	end
	Toolbox.ClearTail(IDS, #MEMBERS)
	SQUAD.dirty = false
	SQUAD.members = SQUAD.members + 1
end

--the middle of the units of the squad; false if none is there
function SquadsTM:centre(SQUAD)
	local MEMBERS = SQUAD.MEMBERS
	local sumX, sumZ = 0, 0 ---@type number, number
	local count = 0
	for n = 1, #MEMBERS do
		local x, _, z = spGetUnitPosition(MEMBERS[n].id)
		if x then
			sumX, sumZ, count = sumX + x, sumZ + z, count + 1
		end
	end
	if count == 0 then
		return false
	end
	SQUAD.centreX, SQUAD.centreZ = sumX / count, sumZ / count
	return true
end

function SquadsTM:slowestSpeed(SQUAD) --the speed of the slowest unit of the squad, in elmos a second
	local MEMBERS, least = SQUAD.MEMBERS, math.huge
	for n = 1, #MEMBERS do
		least = mathMin(least, MEMBERS[n].UNIT.speed or 0)
	end
	return least < math.huge and least or 0
end

--STEP_SHARE of the units of the squad are idle within REACHED of x, z since the last order to the squad
function SquadsTM:IdleAt(SQUAD, x, z)
	local MEMBERS, serial, idle = SQUAD.MEMBERS, SQUAD.serial, 0
	for n = 1, #MEMBERS do
		local behaviour = MEMBERS[n]
		if behaviour.idleSerial == serial then
			local unitX, unitZ = behaviour:Position()
			if unitX and Toolbox.DistanceSquared(unitX, unitZ, x, z) <= MilitaryTM.REACHED * MilitaryTM.REACHED then
				idle = idle + 1
			end
		end
	end
	return #MEMBERS > 0 and idle >= STEP_SHARE * #MEMBERS
end

--how a mission came out, from how its trip ended (ENDS of MilitaryTM): success (over; gone if its mission says that its
--target went away unharmed: MISSION.Gone), retreat (a retreat, a raid that left its target, a gathering at the wall),
--destroyed, expired (its order timed out), refused (it timed out after an order that the outbox refused in the trip),
--interrupted (the base needed it, a repair, a join)
local OUTCOMES = { retreat = "retreat", left = "retreat", gather = "retreat", dead = "destroyed", timeout = "expired" }

function SquadsTM:Outcome(SQUAD, how)
	if how == "timeout" and SQUAD.refusedFrame >= SQUAD.LOG.TRIP.frame then
		return "refused"
	elseif how == "over" then
		local MISSION = SQUAD.MISSION
		local gone = MISSION and MISSION.Gone and MISSION.Gone(self.ai.militarytm, SQUAD)
		return gone and "gone" or "success"
	end
	return OUTCOMES[how] or "interrupted"
end

-- what the executor reads of the engine for the decider (SGO 3): our units and the ground; MilitaryTM does not read it

function SquadsTM:Ground(x, z) --the height of the ground at x, z, for the points of an order
	return spGetGroundHeight(x, z)
end

function SquadsTM:Where(unitID) --x, z of a unit of ours now; nil if it is gone
	local x, _, z = spGetUnitPosition(unitID)
	return x, z
end

function SquadsTM:Alive(unitID) --neither dead nor dying
	return spGetUnitIsDead(unitID) == false
end

function SquadsTM:Building(unitID) --it builds something now
	return spGetUnitIsBuilding(unitID) ~= nil
end

function SquadsTM:Health(unitID) --its health and its whole health; nil if it is gone
	local health, maxHealth = spGetUnitHealth(unitID)
	return health, maxHealth
end

-- the orders

--the frame after which an order along length elmos at speed (elmos a second) is dropped
function SquadsTM:Timeout(speed, length)
	local frames = (speed > 0 and length < math.huge) and length / speed * Toolbox.SECOND * TIMEOUT_FACTOR or 0
	return spGetGameFrame() + mathFloor(frames) + TIMEOUT_MARGIN
end

function SquadsTM:unitTimeout(behaviour, x, z, toX, toZ) --of a unit alone, in a straight line
	return self:Timeout(behaviour.UNIT.speed or 0, mathSqrt(Toolbox.DistanceSquared(x, z, toX, toZ)))
end

--the squad had no order in this turn
function SquadsTM:mayOrder(SQUAD)
	return SQUAD.orderTurn ~= self.turn
end

--an order to the whole squad (Order, an escort) is counted: by turn, by trip and in all. same: the order it had, not
--given again, counts only for the turn
function SquadsTM:CountOrder(SQUAD, same)
	if SQUAD.orderTurn ~= self.turn then
		SQUAD.orderTurn, SQUAD.turnOrders = self.turn, 0
	end
	if same then
		self.sameOrders = self.sameOrders + 1
		return
	end
	SQUAD.turnOrders = SQUAD.turnOrders + 1
	self.turnOrdersMost = math.max(self.turnOrdersMost, SQUAD.turnOrders)
	self.orders = self.orders + 1
	if SQUAD.LOG.TRIP.on then
		SQUAD.LOG.TRIP.orders = SQUAD.LOG.TRIP.orders + 1
	end
end

--to the whole squad, as one order, with its timeout for length elmos (from its middle in a straight line, if huge: no
--path) at the speed of the slowest unit. Whether the outbox took it: if not, the squad has no new order (no count, no
--serial, no timeout) and a line says so. The order that the squad has (same command and point, same units, no order
--of another kind since, its timeout not past and not earlier than the new one) is not given again: true, counted for
--the turn only
function SquadsTM:Order(SQUAD, cmdID, x, z, length)
	if length >= math.huge then
		length = mathSqrt(Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z))
	end
	if SQUAD.dirty then
		self:rebuild(SQUAD)
	end
	local timeout = self:Timeout(self:slowestSpeed(SQUAD), length)
	if
		SQUAD.sentCmd == cmdID
		and SQUAD.sentX == x
		and SQUAD.sentZ == z
		and SQUAD.sentMembers == SQUAD.members
		and SQUAD.sentOthers == self.otherOrders
		and spGetGameFrame() < SQUAD.timeout
		and timeout <= SQUAD.timeout
	then
		self:CountOrder(SQUAD, true)
		return true
	end
	local PARAMS = self.PARAMS
	PARAMS[1], PARAMS[2], PARAMS[3] = x, spGetGroundHeight(x, z), z
	if not self.game:GiveOrder(SQUAD.IDS, cmdID, PARAMS, 0, "1-2", timeout) then
		OrderQueue.Refused(self.ai, "squad", SQUAD.id, cmdID, 1)
		SQUAD.refusedFrame = spGetGameFrame()
		return false
	end
	self:CountOrder(SQUAD)
	SQUAD.serial = SQUAD.serial + 1
	SQUAD.timeout = timeout
	SQUAD.sentCmd, SQUAD.sentX, SQUAD.sentZ = cmdID, x, z
	SQUAD.sentMembers, SQUAD.sentOthers = SQUAD.members, self.otherOrders
	return true
end

--the road home of the squad from its centre to toX, toZ (its turns in KEEP.PATH, their count): the one of the time
--before if it went to the same place from within a cell of where the squad is, else asked to PathGM
function SquadsTM:roadHome(SQUAD, toX, toZ)
	local KEEP, fromX, fromZ = SQUAD.KEEP, SQUAD.centreX, SQUAD.centreZ
	local cell = self.ai.gridgm.gridSize
	local dx, dz = fromX - KEEP.fromX, fromZ - KEEP.fromZ
	if KEEP.count >= 0 and KEEP.toX == toX and KEEP.toZ == toZ and dx * dx + dz * dz <= cell * cell then
		return KEEP.count
	end
	local PATH = self.PATH
	local count = self.ai.pathgm:Path(SQUAD.mtype, self.ai.allyId, fromX, fromZ, toX, toZ, PATH, nil, true)
	local KEPT = KEEP.PATH
	for n = 1, 2 * count do
		KEPT[n] = PATH[n]
	end
	KEEP.fromX, KEEP.fromZ, KEEP.toX, KEEP.toZ, KEEP.count = fromX, fromZ, toX, toZ, count
	return count
end

--MOVE the squad back along its road home (to its rally point, roadHome) to the first point of it where the enemy at
--ex, ez, closer than keep, is keep away (the kiting, MilitaryTM:kite); false, no order, if no point of that road is, or
--the road goes toward the enemy before
function SquadsTM:KeepAway(SQUAD, ex, ez, keep)
	local RALLY = self.RALLY[SQUAD.mtype]
	local toX, toZ = RALLY and RALLY.x or SQUAD.rallyX, RALLY and RALLY.z or SQUAD.rallyZ
	local fromX, fromZ = SQUAD.centreX, SQUAD.centreZ
	local count, PATH = self:roadHome(SQUAD, toX, toZ), SQUAD.KEEP.PATH
	local road, keepSquared = 0, keep * keep ---@type number, number
	for n = 1, count do
		local x = PATH[2 * n - 1] --[[@as number]]
		local z = PATH[2 * n] --[[@as number]]
		local dx, dz, fx, fz = x - fromX, z - fromZ, fromX - ex, fromZ - ez
		local a, b, c = dx * dx + dz * dz, fx * dx + fz * dz, fx * fx + fz * fz - keepSquared
		if b < 0 then --along this stretch it gets closer to the enemy first
			return false
		elseif a > 0 and (x - ex) * (x - ex) + (z - ez) * (z - ez) >= keepSquared then
			local share = (mathSqrt(b * b - a * c) - b) / a --on this stretch, keep away from the enemy
			return self:Order(SQUAD, CMD.MOVE, fromX + dx * share, fromZ + dz * share, road + mathSqrt(a) * share)
		end
		road, fromX, fromZ = road + mathSqrt(a), x, z
	end
	return false
end

--the same queue of commands (OrderQueue) to every unit of the squad, with one timeout; whether a unit took it
function SquadsTM:QueueToMembers(SQUAD, CMDS, PARAMS, OPTS, timeout)
	self.otherOrders = self.otherOrders + 1
	local given, MEMBERS = false, SQUAD.MEMBERS
	for k = 1, #MEMBERS do
		given = OrderQueue.Give(MEMBERS[k], CMDS, PARAMS, OPTS, timeout) or given
	end
	if not given and #MEMBERS > 0 then
		SQUAD.refusedFrame = spGetGameFrame()
	end
	return given
end

--one order to the unit alone, at x, z, dropped after the frame timeout
function SquadsTM:UnitOrder(behaviour, cmdID, x, z, timeout)
	self.otherOrders = self.otherOrders + 1
	local PARAMS = behaviour.PARAMS
	PARAMS[1], PARAMS[2], PARAMS[3] = x, spGetGroundHeight(x, z), z
	self.game:GiveOrder(behaviour.id, cmdID, PARAMS, 0, "1-1", timeout)
end

--one order on a unit (GUARD, ATTACK) to the unit alone, dropped after the frame timeout (nil: never)
function SquadsTM:UnitOnUnit(behaviour, cmdID, unitID, timeout)
	self.otherOrders = self.otherOrders + 1
	local GUARD = behaviour.GUARD
	GUARD[1] = unitID
	self.game:GiveOrder(behaviour.id, cmdID, GUARD, 0, "1-1", timeout)
end

--one order on a unit (GUARD, ATTACK) to the units IDS at once, dropped after the frame timeout (nil: never)
function SquadsTM:OnUnit(IDS, cmdID, unitID, timeout)
	self.otherOrders = self.otherOrders + 1
	self.GUARD_PARAMS[1] = unitID
	self.game:GiveOrder(IDS, cmdID, self.GUARD_PARAMS, 0, "1-2", timeout)
end

--a queue of commands to the unit alone (OrderQueue.Give): whether it took it
function SquadsTM:UnitQueue(behaviour, CMDS, PARAMS, OPTS, timeout)
	self.otherOrders = self.otherOrders + 1
	return OrderQueue.Give(behaviour, CMDS, PARAMS, OPTS, timeout)
end

function SquadsTM:GiveRest(behaviour) --the unit is idle: the rest of its long queue, if any (OrderQueue.GiveRest)
	self.otherOrders = self.otherOrders + 1
	return OrderQueue.GiveRest(behaviour)
end

shard_include("squads_split")
shard_include("squads_supports")
shard_include("squads_move")
