--the squads of MilitaryTM: the units of the army by network of movement (mtype), in one list each, that forms at the rally
--point of its network, under a turret of ours near the door of the lab (coveredRally); an order to all the units of one
--(OrderSquad), one a turn at most. Which units are support (they make no squad: military_supports.lua)

--the categories of ArmyGM of the support that moves; a unit with a shield is support too
---@type table<string, boolean>
local SUPPORT = { radar = true, jammer = true, targeting = true } --not the antiair (order 63: army as the others)

local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt
local mathMin = math.min

function MilitaryTM.IsSupport(UNIT)
	return SUPPORT[UNIT.category] == true or (UNIT.shieldRadius or 0) > 0
end

-- where a squad forms

--the rally point of a squad that forms now: near the door of the lab of its network, under a turret of ours
function MilitaryTM:formingRally(SQUAD)
	local RALLY = self.RALLY[SQUAD.mtype]
	if RALLY then
		SQUAD.rallyX, SQUAD.rallyZ = self:coveredRally(SQUAD, RALLY.x, RALLY.z)
	end
end

local function onLab(LABS, x, z) --x, z is on the footprint of one of the labs
	for _, LAB in ipairs(LABS) do
		if math.abs(x - LAB.x) < LAB.halfX and math.abs(z - LAB.z) < LAB.halfZ then
			return true
		end
	end
	return false
end

--where a squad forms (decision 19): of the turrets of the team that shoot at its layer, the closest place to the door
--of the lab at doorX, doorZ within WALL_COVER of the range of one, out of the footprint of every lab of the alliance
--(else that turret itself), that it reaches; the door if none
function MilitaryTM:coveredRally(SQUAD, doorX, doorZ)
	local alliesam, mapgm = self.ai.alliesam, self.ai.mapgm
	local layer, cover = self:layerAt(SQUAD, doorX, doorZ), MilitaryTM.WALL_COVER
	local bestX, bestZ, closest = doorX, doorZ, math.huge ---@type number, number, number
	for _, TURRET in ipairs(alliesam.TURRET_LIST) do
		local reach = TURRET.team == self.teamId and TURRET.UNIT.RANGE[layer] * cover or 0
		if reach > 0 then
			local turretX, turretZ = TURRET.x, TURRET.z
			local distance = mathSqrt(Toolbox.DistanceSquared(doorX, doorZ, turretX, turretZ))
			local share = distance > reach and reach / distance or 1
			local x, z = turretX + (doorX - turretX) * share, turretZ + (doorZ - turretZ) * share
			if onLab(alliesam.LAB_LIST, x, z) then
				x, z = turretX, turretZ
			end
			local away = Toolbox.DistanceSquared(doorX, doorZ, x, z)
			if away < closest and mapgm:Reachable(SQUAD.mtype, doorX, doorZ, x, z) then
				bestX, bestZ, closest = x, z, away
			end
		end
	end
	return bestX, bestZ
end

-- the squads: the lists of the units

function MilitaryTM:newSquad(mtype, UNIT)
	self.squadCount = self.squadCount + 1
	local RALLY = self.RALLY[mtype]
	local SQUAD = {
		id = self.squadCount,
		mtype = mtype,
		UNIT = UNIT, --one of its units: what it risks
		MEMBERS = {}, --the MilitaryB
		force = 0, --metal of its units
		gone = false, --empty
		rallyX = RALLY and RALLY.x or 0,
		rallyZ = RALLY and RALLY.z or 0,
		centreX = 0,
		centreZ = 0,
		contact = false, --in contact at its last turn, or hit since (military_engage.lua: lookContact)
		hit = false, --hit since its last turn
		hitID = nil, --who hit it, the one with the longest range, and that range; nil and 0 once gone (hitterNear)
		hitRange = 0,
		formFight = false, --it FIGHTs to an enemy in contact (military_engage.lua)
		escorting = false, --its units stand in lines on the posts (military_escort.lua)
		orderTurn = -1, --the turn of its last order (MilitaryTM.turns)
		turnOrders = 0, --its orders in that turn
		members = 0, --another number when its units change
		--its last order to all its units (OrderSquad): command, point, its units and the orders of the army by then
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

function MilitaryTM:forming(mtype, UNIT) --the squad that forms at the rally point of mtype, made if there is none
	local SQUAD = self.FORMING[mtype]
	if not SQUAD then
		SQUAD = self:newSquad(mtype, UNIT)
		self.FORMING[mtype] = SQUAD
		self:formingRally(SQUAD)
	end
	return SQUAD
end

function MilitaryTM:removeSquad(SQUAD) --it is empty: gone from the list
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

function MilitaryTM:addMember(SQUAD, behaviour)
	SQUAD.MEMBERS[#SQUAD.MEMBERS + 1] = behaviour
	behaviour.squad = SQUAD
	SQUAD.force = SQUAD.force + behaviour.UNIT.metalCost
	SQUAD.members = SQUAD.members + 1
end

--the unit joins the squad that forms in its network, made if there is none, and counts in its network
function MilitaryTM:enlist(behaviour)
	local mtype = behaviour.UNIT.mtype
	self.UNITS_OF[mtype] = (self.UNITS_OF[mtype] or 0) + 1
	local SQUAD = self:forming(mtype, behaviour.UNIT)
	self:addMember(SQUAD, behaviour)
	return SQUAD
end

function MilitaryTM:Door(mtype, x, z) --the rally point of the network: the door of its lab, where its first unit came out
	local RALLY = self.RALLY[mtype] or {}
	RALLY.x, RALLY.z = x, z
	self.RALLY[mtype] = RALLY
end

--the unit is out of its squad (dead, or to be repaired); the squad is gone with its last unit
function MilitaryTM:leave(behaviour)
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
	SQUAD.members = SQUAD.members + 1
	if #MEMBERS == 0 then
		self:removeSquad(SQUAD)
	end
end

--the middle of the units of the squad; false if none is there
function MilitaryTM:centre(SQUAD)
	local MEMBERS = SQUAD.MEMBERS
	local sumX, sumZ = 0, 0 ---@type number, number
	local count = 0
	for n = 1, #MEMBERS do
		local x, z = MEMBERS[n]:Position()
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

function MilitaryTM:slowestSpeed(SQUAD) --the speed of the slowest unit of the squad, in elmos a second
	local MEMBERS, least = SQUAD.MEMBERS, math.huge
	for n = 1, #MEMBERS do
		least = mathMin(least, MEMBERS[n].UNIT.speed or 0)
	end
	return least < math.huge and least or 0
end

-- the orders to a squad

--the squad had no order in this turn
function MilitaryTM:mayOrder(SQUAD)
	return SQUAD.orderTurn ~= self.turns
end

--an order to all the units of the squad (OrderSquad) is counted: by turn and in all. same: the order it had, not given
--again, counts only for the turn
function MilitaryTM:CountOrder(SQUAD, same)
	if SQUAD.orderTurn ~= self.turns then
		SQUAD.orderTurn, SQUAD.turnOrders = self.turns, 0
	end
	if same then
		self.sameOrders = self.sameOrders + 1
		return
	end
	SQUAD.turnOrders = SQUAD.turnOrders + 1
	self.turnOrdersMost = math.max(self.turnOrdersMost, SQUAD.turnOrders)
	self.orders = self.orders + 1
end

--the same order to every unit of the squad (MilitaryB:Order), with one timeout: from the middle of the squad in a
--straight line at the speed of its slowest unit. Whether the outbox took them all: if not, the squad has no new order (no
--count, no timeout) and a line says so. The order that the squad has (same command and point, same units, no order to the
--army since, its timeout not past and not earlier than the new one) is not given again: true, counted for the turn only
function MilitaryTM:OrderSquad(SQUAD, cmdID, x, z)
	local length = mathSqrt(Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z))
	local timeout = MilitaryB.Timeout(self:slowestSpeed(SQUAD), length)
	if
		SQUAD.sentCmd == cmdID
		and SQUAD.sentX == x
		and SQUAD.sentZ == z
		and SQUAD.sentMembers == SQUAD.members
		and SQUAD.sentOthers == self.unitOrders
		and spGetGameFrame() < SQUAD.timeout
		and timeout <= SQUAD.timeout
	then
		self:CountOrder(SQUAD, true)
		return true
	end
	local taken = true
	for _, behaviour in ipairs(SQUAD.MEMBERS) do
		taken = behaviour:Order(cmdID, x, z, timeout, "rally") and taken
	end
	if not taken then
		OrderQueue.Refused(self.ai, "squad", SQUAD.id, cmdID, 1)
		return false
	end
	self:CountOrder(SQUAD)
	SQUAD.timeout = timeout
	SQUAD.sentCmd, SQUAD.sentX, SQUAD.sentZ = cmdID, x, z
	SQUAD.sentMembers, SQUAD.sentOthers = SQUAD.members, self.unitOrders
	return true
end

function MilitaryTM:Ordered() --MilitaryB gives an order to its unit
	self.unitOrders = self.unitOrders + 1
end
