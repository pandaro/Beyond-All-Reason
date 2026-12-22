shard_include("toolbox")
shard_include("debug_gm")
shard_include("order_queue")

--the executor of the army: the squads as things, and every order to the units that fight (SGO 3, task 3). MilitaryTM
--decides and SquadsTM does it: the squads and their units, the squad that forms in each network of movement and its rally
--point, the support (squads_supports.lua), the orders with their timeouts, and the turns that count them (a squad gets at
--most one order a turn). It is the only one that calls game:GiveOrder for the army: the missions and MilitaryB ask it. It
--has no Update of its own: it works in the turn of MilitaryTM
SquadsTM = class(Module)

--TEMPORARY: the numbers of the orders
--the timeout of every MOVE and FIGHT: the frame of the order, and the road over the speed of the slowest unit by
--TIMEOUT_FACTOR, and TIMEOUT_MARGIN frames
local TIMEOUT_FACTOR = 2 --@tune 1 4
local TIMEOUT_MARGIN = 300 --@tune 150 600

local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsDead = Spring.GetUnitIsDead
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
	self.turn = 0 ---@type integer the turns of MilitaryTM so far: the orders of a squad are counted by turn
	self.turnOrdersMost = 0 ---@type integer the most orders that a squad had in a turn (1, by construction)
	self.orders = 0 ---@type integer the orders to whole squads so far
	self.sameOrders = 0 ---@type integer the orders to whole squads not given again: the squad had them (Order)
	self.otherOrders = 0 ---@type integer the orders of the other kinds so far: to units, on units, queues
	self.counts = { rezFights = 0, reclaims = 0 } ---@type table<string, integer> the FIGHTs and the RECLAIMs of the rez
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
		gone = false, --empty
		rallyX = RALLY and RALLY.x or 0,
		rallyZ = RALLY and RALLY.z or 0,
		centreX = 0,
		centreZ = 0,
		contactFrame = 0, --the last frame of a contact: a unit hit, or an enemy within its range
		--the range of the enemy that hit it last, at hitFrame (military_engage.lua: Circle)
		hitRange = 0,
		hitFrame = 0,
		formFight = false, --it FIGHTs to an enemy in contact (military_engage.lua)
		escorting = false, --its units stand in lines on the posts (military_escort.lua)
		orderTurn = -1, --the turn of its last order (SquadsTM.turn)
		turnOrders = 0, --its orders in that turn
		members = 0, --another number when its units change (rebuild)
		--its last order to the whole squad (Order): command, point, its units and the orders of the other kinds by then
		sentCmd = 0,
		sentX = 0,
		sentZ = 0,
		sentMembers = -1,
		sentOthers = -1,
		timeout = 0, --the frame after which the last order to the squad is dropped
	}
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

function SquadsTM:removeSquad(SQUAD) --it is empty: gone from the list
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
end

function SquadsTM:addMember(SQUAD, behaviour)
	SQUAD.MEMBERS[#SQUAD.MEMBERS + 1] = behaviour
	behaviour.squad = SQUAD
	SQUAD.force = SQUAD.force + behaviour.UNIT.metalCost
	SQUAD.dirty = true
end

--the unit joins the squad that forms in its network, made if there is none, and counts in its network
function SquadsTM:enlist(behaviour)
	local mtype = behaviour.UNIT.mtype
	self.UNITS_OF[mtype] = (self.UNITS_OF[mtype] or 0) + 1
	local SQUAD = self:forming(mtype, behaviour.UNIT)
	self:addMember(SQUAD, behaviour)
	return SQUAD
end

function SquadsTM:Door(mtype, x, z) --the rally point of the network: the door of its lab, where its first unit came out
	local RALLY = self.RALLY[mtype] or {}
	RALLY.x, RALLY.z = x, z
	self.RALLY[mtype] = RALLY
end

--the unit is out of its squad (dead, or to be repaired); the squad is gone with its last unit
function SquadsTM:leave(behaviour)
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
		self:removeSquad(SQUAD)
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

--an order to the whole squad (Order) is counted: by turn and in all. same: the order it had, not given again, counts
--only for the turn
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
	for _, behaviour in ipairs(SQUAD.MEMBERS) do --who gave it (military_over.lua)
		behaviour.why = "rally"
	end
end

--to the whole squad, as one order, with its timeout from its middle in a straight line at the speed of the slowest unit.
--Whether the outbox took it: if not, the squad has no new order (no count, no timeout) and a line says so. The order that
--the squad has (same command and point, same units, no order of another kind since, its timeout not past and not earlier
--than the new one) is not given again: true, counted for the turn only
function SquadsTM:Order(SQUAD, cmdID, x, z)
	local length = mathSqrt(Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z))
	if SQUAD.dirty then
		self:rebuild(SQUAD)
	end
	if SQUAD.MEMBERS[1] then --its units have no post: all as the first one
		x, z = SQUAD.MEMBERS[1]:Gate(x, z, "rally")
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
		return false
	end
	self:CountOrder(SQUAD)
	SQUAD.timeout = timeout
	SQUAD.sentCmd, SQUAD.sentX, SQUAD.sentZ = cmdID, x, z
	SQUAD.sentMembers, SQUAD.sentOthers = SQUAD.members, self.otherOrders
	return true
end

--one order to the unit alone, at x, z (where the gate lets it go: MilitaryB:Gate), dropped after the frame timeout
function SquadsTM:UnitOrder(behaviour, cmdID, x, z, timeout, options) --options: CMD.OPT_* (0 if nil)
	self.otherOrders = self.otherOrders + 1
	x, z = behaviour:Gate(x, z, behaviour.why)
	local PARAMS = behaviour.PARAMS
	PARAMS[1], PARAMS[2], PARAMS[3] = x, spGetGroundHeight(x, z), z
	self.game:GiveOrder(behaviour.id, cmdID, PARAMS, options or 0, "1-1", timeout)
end

--one order on an area (RECLAIM: order 59) to the unit alone, never dropped; none if the gate does not let it go there
function SquadsTM:UnitArea(behaviour, cmdID, x, z, radius)
	local _, _, may = behaviour:Gate(x, z, behaviour.why)
	if not may then
		return
	end
	self.otherOrders = self.otherOrders + 1
	local AREA = behaviour.AREA or { 0, 0, 0, 0 }
	behaviour.AREA = AREA
	AREA[1], AREA[2], AREA[3], AREA[4] = x, spGetGroundHeight(x, z), z, radius
	self.game:GiveOrder(behaviour.id, cmdID, AREA, 0, "1-1")
end

--one order on a unit (GUARD, ATTACK) to the unit alone, dropped after the frame timeout (nil: never)
function SquadsTM:UnitOnUnit(behaviour, cmdID, unitID, timeout)
	self.otherOrders = self.otherOrders + 1
	local GUARD = behaviour.GUARD
	GUARD[1] = unitID
	self.game:GiveOrder(behaviour.id, cmdID, GUARD, 0, "1-1", timeout)
end

--a queue of commands to the unit alone (OrderQueue.Give), its points where the gate lets it go: whether it took it
function SquadsTM:UnitQueue(behaviour, CMDS, PARAMS, OPTS, timeout)
	self.otherOrders = self.otherOrders + 1
	for n = 1, #CMDS do
		local POINT = PARAMS[n]
		if #POINT >= 3 then
			POINT[1], POINT[3] = behaviour:Gate(POINT[1], POINT[3], behaviour.why)
		end
	end
	return OrderQueue.Give(behaviour, CMDS, PARAMS, OPTS, timeout)
end

function SquadsTM:GiveRest(behaviour) --the unit is idle: the rest of its long queue, if any (OrderQueue.GiveRest)
	self.otherOrders = self.otherOrders + 1
	return OrderQueue.GiveRest(behaviour)
end

shard_include("squads_supports")
