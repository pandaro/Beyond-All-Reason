--what MilitaryTM decides of the squads beyond forming (military_tm.lua): how much force a squad that takes a mission
--keeps (the rest splits off: SquadsTM, squads_split.lua), the squads of one attack that become one, the garrisons that
--go with an attack, and which units are support (they follow the squads: SquadsTM, squads_supports.lua). A squad that
--takes an attack that others go to already joins them (it goes to the target, and becomes one with the squad it joins
--once within the circle of the larger of the two, or at the goal); an attack taken takes the garrisons near its road
--(pullGarrisons)

--TEMPORARY: the numbers of the squads
local SPLIT = 1.5 --@tune 1 3 force over the need of the mission (at least a raider of the enemy) beyond which units stay forming
local GARRISON_ROAD = 6 --@tune 3 12 cells from the road of an attack within which a garrison goes with it
local THREAT_KINDS = { "STATIC", "G", "S" } --the blobs of BlobsAM near an anchor that keep its garrison there
--the categories of ArmyGM of the support that moves; a unit with a shield is support too
---@type table<string, boolean>
local SUPPORT = { radar = true, jammer = true, targeting = true, antiair = true }

local spGetGameFrame = Spring.GetGameFrame

function MilitaryTM.IsSupport(UNIT)
	return SUPPORT[UNIT.category] == true or (UNIT.shieldRadius or 0) > 0
end

-- the split

function MilitaryTM:splitLimit(need) --the force of a squad over which its units stay forming
	return SPLIT * math.max(need, self.ai.placementtm:groundLeast())
end

function MilitaryTM:Full(force, need) --a squad of this force has what a mission that needs need asks, and more
	return force >= self:splitLimit(need)
end

--the squad takes a mission that needs need, where there is force already: its units beyond the split limit leave it
--(splitOff), and make a new squad that forms (placeRest), its return; nil if none leaves
function MilitaryTM:split(SQUAD, need, there)
	local REST = self.squadstm:splitOff(SQUAD, self:splitLimit(need) - there)
	if REST then
		self.counts.split = self.counts.split + 1
	end
	return REST
end

-- one attack, one squad

--the squad takes the attack of LEAD, and joins it once near (JoinNow): to its goal, as LEAD goes
function MilitaryTM:joinAttack(SQUAD, LEAD)
	local GOAL, frame = SQUAD.GOAL, spGetGameFrame()
	for key, value in pairs(LEAD.GOAL) do
		GOAL[key] = value
	end
	if self.FORMING[SQUAD.mtype] == SQUAD then
		self.squadstm:formed(SQUAD)
	end
	SQUAD.state, SQUAD.MISSION, SQUAD.arrived, SQUAD.chase, SQUAD.joining = "active", LEAD.MISSION, false, false, LEAD
	SQUAD.avoidFrame, SQUAD.avoiding, SQUAD.waiting = frame, false, false
	self.squadstm:centre(SQUAD)
	GOAL.road = self.ai.pathgm:RoadLength(SQUAD.mtype, self.ai.allyId, SQUAD.centreX, SQUAD.centreZ, GOAL.x, GOAL.z)
	MilitaryMove.Go(self.squadstm, SQUAD, SQUAD.centreX, SQUAD.centreZ)
	self:startTrip(SQUAD, frame)
end

--the squad that it joins is still on the same attack: they become one if they are within the circle of the larger of
--the two (Circle) of each other, or the squad is at the goal (true); else it goes on alone
function MilitaryTM:JoinNow(SQUAD)
	local LEAD, GOAL = SQUAD.joining, SQUAD.GOAL
	local same = LEAD.MISSION == SQUAD.MISSION and (LEAD.GOAL.blobId == GOAL.blobId or LEAD.GOAL.cell == GOAL.cell)
	if LEAD.gone or LEAD.state ~= "active" or not same then
		SQUAD.joining = false
		return false
	end
	local reach = math.max(self:Circle(SQUAD), self:Circle(LEAD))
	local near = Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, LEAD.centreX, LEAD.centreZ) <= reach * reach
	if not near and not SQUAD.arrived then
		return false
	end
	self.counts.joined = self.counts.joined + 1
	self.squadstm:merge(SQUAD, LEAD, "joined")
	return true
end

--a garrison of the network mtype that may go with an attack: at its anchor, not fighting, with no order in this turn
function MilitaryTM:isGarrison(OTHER, mtype)
	return OTHER.mtype == mtype
		and MilitaryTM.Defends(OTHER)
		and OTHER.GOAL.hold
		and OTHER.arrived
		and not OTHER.engaged
		and not OTHER.chase
		and not OTHER.interpose
		and #OTHER.MEMBERS > 0
		and self.squadstm:mayOrder(OTHER)
end

--a blob of the enemy (not of planes) within the circle of the garrison of the anchor of its goal, its radius too
function MilitaryTM:anchorThreatened(SQUAD)
	local blobsam, GOAL, circle = self.ai.blobsam, SQUAD.GOAL, self:Circle(SQUAD)
	for _, kind in ipairs(THREAT_KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local reach = circle + BLOB.radius
			if Toolbox.DistanceSquared(GOAL.x, GOAL.z, BLOB.POS.x, BLOB.POS.z) <= reach * reach then
				return true
			end
		end
	end
	return false
end

--the squared distance from x, z to the closest of the first count points of ROUTE
function MilitaryTM:routeDistance(x, z, count)
	local ROUTE, least = self.ROUTE, math.huge
	for n = 1, count do
		least = math.min(least, Toolbox.DistanceSquared(x, z, ROUTE[2 * n - 1], ROUTE[2 * n]))
	end
	return least
end

--the squad takes an attack: the garrisons of its network whose middle is within GARRISON_ROAD of its road go with it,
--the closest first, while the force that goes to its target is under SPLIT times the need there (the most an attack
--takes, MilitaryTM:Full). A garrison whose anchor has a blob of the enemy within its circle keeps the need of the
--anchor (the user: the best defense is the attack). Each joins the squad (joinAttack)
function MilitaryTM:pullGarrisons(SQUAD)
	local GOAL = SQUAD.GOAL
	local room = self:splitLimit(GOAL.threat) - SQUAD.force - self:attackThere(SQUAD, GOAL.blobId, GOAL.cell)
	if room <= 0 then
		return
	end
	local count = self:RoutePoints(SQUAD.mtype, SQUAD.centreX, SQUAD.centreZ, GOAL.x, GOAL.z)
	local turn, frame = self.squadstm.turn, spGetGameFrame()
	while room > 0 do
		local best, closest = nil, (GARRISON_ROAD * self.ai.gridgm.gridSize) ^ 2 ---@type table?, number
		for _, OTHER in ipairs(self.SQUADS) do
			if OTHER.pulledTurn ~= turn and self:isGarrison(OTHER, SQUAD.mtype) then
				local distance = self:routeDistance(OTHER.centreX, OTHER.centreZ, count)
				if distance <= closest then
					best, closest = OTHER, distance
				end
			end
		end
		if not best then
			return
		end
		best.pulledTurn = turn
		local keep = self:anchorThreatened(best) and best.MISSION.Need(self, best, best.GOAL) or 0
		keep = math.max(keep, best.force - room)
		local JOINER = nil ---@type table?
		if keep <= 0 then
			self:endMission(best, "over", frame)
			JOINER = best
		else
			JOINER = self.squadstm:splitOff(best, keep)
		end
		if JOINER then
			room = room - JOINER.force
			self.counts.garrisoned = self.counts.garrisoned + 1
			self:joinAttack(JOINER, SQUAD)
		end
	end
end
