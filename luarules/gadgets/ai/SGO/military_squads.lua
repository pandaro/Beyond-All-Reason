--the squads of MilitaryTM beyond forming and joining (military_tm.lua): the split of a squad that takes a mission with
--more force than it needs, the squads of one attack that become one, and the support. A squad that takes an attack that
--others go to already joins them (it goes to the target, and becomes one with the squad it joins once within
--JOIN_REACH of it, or at the goal); an attack taken takes the garrisons near its road (pullGarrisons). A support unit (radar, jammer, targeting, antiair, a shield: categories of
--ArmyGM) makes no squad: it guards a unit of the closest active squad that it reaches, and finds another when that one
--is gone. An antiair goes with a squad of attack only if StrategyAM knows of enemy planes and a plane has hit a squad
--of attack, AA_PER_ATTACK at most a squad; else with the other missions of the ground. A squad that planes hit (an
--attack while airOnAttacks, a garrison with damage by planes within AA_ANCHOR_RADIUS of its anchor, DamageAM) comes
--first for an antiair, AA_PER_ATTACK at most a squad too, and calls the antiair of the quiet ones (T81)

--TEMPORARY: the numbers of the squads
local SPLIT = 1.5 --@tune 1 3 force over the need of the mission (at least a raider of the enemy) beyond which units stay forming
local AA_ANCHOR_RADIUS = 1200 --@tune 600 2000 elmos from the anchor of a garrison within which planes hit it (DamageAM)
local AA_PER_ATTACK = 2 --@tune 1 2 antiair units at most with a squad of attack, or with a garrison that planes hit
local JOIN_REACH = 600 --@tune 350 1200 elmos between two squads of one attack within which they become one
local GARRISON_ROAD = 1500 --@tune 750 3000 elmos from the road of an attack within which a garrison goes with it
local THREAT_KINDS = { "STATIC", "G", "S" } --the blobs of BlobsAM near an anchor that keep its garrison there
--the categories of ArmyGM of the support that moves; a unit with a shield is support too
---@type table<string, boolean>
local SUPPORT = { radar = true, jammer = true, targeting = true, antiair = true }

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitDefID = Spring.GetUnitDefID

function MilitaryTM.IsSupport(UNIT)
	return SUPPORT[UNIT.category] == true or (UNIT.shieldRadius or 0) > 0
end

-- the split

function MilitaryTM:splitLimit(need) --the force of a squad over which its units stay forming
	return SPLIT * math.max(need, self.ai.statictm:groundLeast())
end

function MilitaryTM:Full(force, need) --a squad of this force has what a mission that needs need asks, and more
	return force >= self:splitLimit(need)
end

local function dearerFirst(a, b)
	return a.UNIT.metalCost > b.UNIT.metalCost
end

--the squad takes a mission that needs need, where there is force already: its units beyond the split limit leave it
--(splitOff), and make a new squad that forms (placeRest), its return; nil if none leaves
function MilitaryTM:split(SQUAD, need, there)
	local REST = self:splitOff(SQUAD, self:splitLimit(need) - there)
	if REST then
		self.counts.split = self.counts.split + 1
	end
	return REST
end

--the units of the squad leave it, the cheapest first, while what is left is keep or more: a new squad that forms, its
--return; nil if none leaves
function MilitaryTM:splitOff(SQUAD, keep)
	local MEMBERS = SQUAD.MEMBERS
	if #MEMBERS < 2 or SQUAD.force <= keep then
		return nil
	end
	table.sort(MEMBERS, dearerFirst)
	local REST = nil ---@type table?
	while #MEMBERS > 1 do
		local behaviour = MEMBERS[#MEMBERS]
		local cost = behaviour.UNIT.metalCost
		if SQUAD.force - cost < keep then
			break
		end
		MEMBERS[#MEMBERS] = nil
		SQUAD.force = SQUAD.force - cost
		REST = REST or self:newSquad(SQUAD.mtype, behaviour.UNIT)
		self:addMember(REST, behaviour)
	end
	if REST then
		SQUAD.dirty = true
	end
	return REST
end

--the units of the squad that do not fit its mission (Fits of military_raid.lua: the raiders of its kind) leave it: a
--new squad that forms, its return; nil if none leaves
function MilitaryTM:splitUnfit(SQUAD, Fits)
	local MEMBERS, REST = SQUAD.MEMBERS, nil ---@type table[], table?
	for n = #MEMBERS, 1, -1 do
		local behaviour = MEMBERS[n]
		if not Fits(behaviour, SQUAD) then
			table.remove(MEMBERS, n)
			SQUAD.force = SQUAD.force - behaviour.UNIT.metalCost
			REST = REST or self:newSquad(SQUAD.mtype, behaviour.UNIT)
			self:addMember(REST, behaviour)
		end
	end
	if REST then
		SQUAD.dirty = true
	end
	return REST
end

--the squad keeps its most dearest units: the others go to REST (made if nil), its return
function MilitaryTM:keepUnits(SQUAD, most, REST)
	local MEMBERS = SQUAD.MEMBERS
	table.sort(MEMBERS, dearerFirst)
	while #MEMBERS > most do
		local behaviour = MEMBERS[#MEMBERS]
		MEMBERS[#MEMBERS] = nil
		SQUAD.force = SQUAD.force - behaviour.UNIT.metalCost
		REST = REST or self:newSquad(SQUAD.mtype, behaviour.UNIT)
		self:addMember(REST, behaviour)
	end
	SQUAD.dirty = true
	return REST
end

--the units that a split left: the squad that forms at the rally point if the squad that split was that one and there
--is none now; else back to the rally point, where they join the one that forms
function MilitaryTM:placeRest(REST, wasForming)
	if not REST then
		return
	end
	if wasForming and not self.FORMING[REST.mtype] then
		self.FORMING[REST.mtype] = REST
	elseif self:centre(REST) then
		self:goBack(REST)
	end
end

-- one attack, one squad

--the squad takes the attack of LEAD, and joins it once near (JoinNow): to its goal, as LEAD goes
function MilitaryTM:joinAttack(SQUAD, LEAD)
	local GOAL, frame = SQUAD.GOAL, spGetGameFrame()
	for key, value in pairs(LEAD.GOAL) do
		GOAL[key] = value
	end
	if self.FORMING[SQUAD.mtype] == SQUAD then
		self.FORMING[SQUAD.mtype] = nil
	end
	SQUAD.state, SQUAD.MISSION, SQUAD.arrived, SQUAD.chase, SQUAD.joining = "active", LEAD.MISSION, false, false, LEAD
	SQUAD.avoidFrame, SQUAD.avoiding, SQUAD.waiting = frame, false, false
	self:centre(SQUAD)
	GOAL.road = self.ai.pathgm:RoadLength(SQUAD.mtype, self.ai.allyId, SQUAD.centreX, SQUAD.centreZ, GOAL.x, GOAL.z)
	MilitaryMove.Go(self, SQUAD, SQUAD.centreX, SQUAD.centreZ)
	self:startTrip(SQUAD, frame)
end

--the squad that it joins is still on the same attack: they become one if they are within JOIN_REACH of each other, or
--the squad is at the goal (true); else it goes on alone
function MilitaryTM:JoinNow(SQUAD)
	local LEAD, GOAL = SQUAD.joining, SQUAD.GOAL
	local same = LEAD.MISSION == SQUAD.MISSION and (LEAD.GOAL.blobId == GOAL.blobId or LEAD.GOAL.cell == GOAL.cell)
	if LEAD.gone or LEAD.state ~= "active" or not same then
		SQUAD.joining = false
		return false
	end
	local near = self:distanceSquared(SQUAD.centreX, SQUAD.centreZ, LEAD.centreX, LEAD.centreZ)
		<= JOIN_REACH * JOIN_REACH
	if not near and not SQUAD.arrived then
		return false
	end
	self.counts.joined = self.counts.joined + 1
	self:merge(SQUAD, LEAD, "joined")
	return true
end

--a garrison of the network mtype that may go with an attack: at its anchor, not fighting, with no order in this turn
function MilitaryTM:isGarrison(OTHER, mtype)
	local DEFENSE = MilitaryTM.MISSIONS.defense
	return OTHER.mtype == mtype
		and OTHER.MISSION == DEFENSE
		and OTHER.GOAL.hold
		and OTHER.arrived
		and not OTHER.engaged
		and not OTHER.chase
		and not OTHER.interpose
		and #OTHER.MEMBERS > 0
		and self:mayOrder(OTHER)
end

--a blob of the enemy (not of planes) within ANCHOR_RADIUS of the anchor of the goal, its radius too
function MilitaryTM:anchorThreatened(GOAL)
	local blobsam = self.ai.blobsam
	for _, kind in ipairs(THREAT_KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local reach = self.ANCHOR_RADIUS + BLOB.radius
			if self:distanceSquared(GOAL.x, GOAL.z, BLOB.POS.x, BLOB.POS.z) <= reach * reach then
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
		least = math.min(least, self:distanceSquared(x, z, ROUTE[2 * n - 1], ROUTE[2 * n]))
	end
	return least
end

--the squad takes an attack: the garrisons of its network whose middle is within GARRISON_ROAD of its road go with it,
--the closest first, while the force that goes to its target is under SPLIT times the need there (the most an attack
--takes, MilitaryTM:Full). A garrison whose anchor has a blob of the enemy within ANCHOR_RADIUS keeps the need of the
--anchor (the user: the best defense is the attack). Each joins the squad (joinAttack)
function MilitaryTM:pullGarrisons(SQUAD)
	local GOAL, DEFENSE = SQUAD.GOAL, MilitaryTM.MISSIONS.defense
	local room = self:splitLimit(GOAL.threat) - SQUAD.force - self:attackThere(SQUAD, GOAL.blobId, GOAL.cell)
	if room <= 0 then
		return
	end
	local count = self:RoutePoints(SQUAD.mtype, SQUAD.centreX, SQUAD.centreZ, GOAL.x, GOAL.z)
	local turn, frame = self.turn, spGetGameFrame()
	while room > 0 do
		local best, closest = nil, GARRISON_ROAD * GARRISON_ROAD ---@type table?, number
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
		local keep = self:anchorThreatened(best.GOAL) and DEFENSE.Need(self, best, best.GOAL) or 0
		keep = math.max(keep, best.force - room)
		local JOINER = nil ---@type table?
		if keep <= 0 then
			self:endMission(best, "over", frame)
			JOINER = best
		else
			JOINER = self:splitOff(best, keep)
		end
		if JOINER then
			room = room - JOINER.force
			self.counts.garrisoned = self.counts.garrisoned + 1
			self:joinAttack(JOINER, SQUAD)
		end
	end
end

-- the support

function MilitaryTM:addSupport(behaviour)
	behaviour.support = true
	behaviour.attached, behaviour.guarded, behaviour.waiting = false, false, false
	self.SUPPORTS[#self.SUPPORTS + 1] = behaviour
	self:attach(behaviour)
end

function MilitaryTM:removeSupport(behaviour) --it is dead
	local SUPPORTS = self.SUPPORTS
	for n = 1, #SUPPORTS do
		if SUPPORTS[n] == behaviour then
			SUPPORTS[n] = SUPPORTS[#SUPPORTS]
			SUPPORTS[#SUPPORTS] = nil
			break
		end
	end
	behaviour.attached, behaviour.guarded = false, false
end

function MilitaryTM:turnSupports() --every support that is not with a squad it may follow looks for one
	local SUPPORTS = self.SUPPORTS
	for n = 1, #SUPPORTS do
		local support = SUPPORTS[n]
		if not support.wounded then
			if not self:followsWell(support) then
				self:attach(support)
			elseif support.UNIT.category == "antiair" and not self:airHit(support.attached) then
				self:attach(support, true) --a squad that planes hit calls it
			end
		end
	end
end

--it guards a unit that is still in its squad, and the squad is one it may follow
function MilitaryTM:followsWell(support)
	local SQUAD, guarded = support.attached, support.guarded
	return SQUAD ~= false and guarded ~= false and guarded.squad == SQUAD and self:mayFollow(support, SQUAD)
end

function MilitaryTM:airOnAttacks() --StrategyAM knows of enemy planes, and a plane has hit a squad of attack
	local strategyam = self.ai.strategyam ---@type table?
	return self.airHitFrame ~= nil and strategyam ~= nil and strategyam:LastAir() ~= nil
end

--planes hit the squad: an attack while airOnAttacks, a garrison with damage by planes within AA_ANCHOR_RADIUS of its
--anchor (DamageAM); once a frame
function MilitaryTM:airHit(SQUAD)
	local frame = spGetGameFrame()
	if SQUAD.airHitFrame == frame then
		return SQUAD.airHit
	end
	local name, hit = SQUAD.MISSION and SQUAD.MISSION.name, false ---@type string?, boolean
	if name == "attack" then
		hit = self:airOnAttacks()
	elseif name == "defense" then
		local damageam = self.ai.damageam ---@type table?
		hit = damageam ~= nil and damageam:AirDamage(SQUAD.GOAL.x, SQUAD.GOAL.z, AA_ANCHOR_RADIUS) > 0
	end
	SQUAD.airHit, SQUAD.airHitFrame = hit, frame
	return hit
end

--an active squad (or one that goes back with it) with units, of the ground; an antiair only with an attack while
--airOnAttacks, and AA_PER_ATTACK antiair at most with a squad that planes hit
function MilitaryTM:mayFollow(support, SQUAD)
	if SQUAD.gone or SQUAD.state == "forming" or #SQUAD.MEMBERS == 0 then
		return false
	end
	local name = SQUAD.MISSION and SQUAD.MISSION.name
	if name == "raid" or name == "airpatrol" or name == "bomb" then --too slow for a raid, and planes
		return false
	end
	if support.UNIT.category ~= "antiair" then
		return true
	elseif not self:airHit(SQUAD) then
		return name ~= "attack"
	end
	local count = 0
	for _, OTHER in ipairs(self.SUPPORTS) do
		if OTHER ~= support and OTHER.attached == SQUAD and OTHER.UNIT.category == "antiair" then
			count = count + 1
		end
	end
	return count < AA_PER_ATTACK
end

--the closest active squad that it may follow and reaches: it guards its leader, or its first unit; with none, it goes
--to the rally point of its network, once. An antiair takes first the closest that planes hit (airHit); only those with
--hit, and with none it stays where it is
function MilitaryTM:attach(support, hit)
	local x, z = support:Position()
	if not x then
		return
	end
	local mapgm, mtype = self.ai.mapgm, support.UNIT.mtype
	local antiair = support.UNIT.category == "antiair"
	local best, closest, bestHit = nil, math.huge, false ---@type table?, number, boolean
	for _, SQUAD in ipairs(self.SQUADS) do
		local squadHit = antiair and SQUAD.state == "active" and self:airHit(SQUAD)
		local wanted = SQUAD.state == "active" and (squadHit or not hit and not bestHit)
		if wanted and self:mayFollow(support, SQUAD) then
			local distance = self:distanceSquared(x, z, SQUAD.centreX, SQUAD.centreZ)
			local better = squadHit and not bestHit or distance < closest
			if better and mapgm:Reachable(mtype, x, z, SQUAD.centreX, SQUAD.centreZ) then
				best, closest, bestHit = SQUAD, distance, squadHit
			end
		end
	end
	if hit and not best then
		return
	elseif not best then
		support.attached, support.guarded = false, false
		self:supportWaits(support, x, z)
		return
	end
	local guarded = best.leader or best.MEMBERS[1]
	support.attached, support.guarded, support.waiting = best, guarded, false
	support:Guard(guarded.id)
	self.counts.attached = self.counts.attached + 1
	if antiair and best.MISSION.name == "attack" then
		self.counts.aaAttack = self.counts.aaAttack + 1
	elseif bestHit then
		self.counts.aaGarrison = self.counts.aaGarrison + 1
	end
end

function MilitaryTM:supportWaits(support, x, z) --to the rally point of its network, if it is far and not on its way
	local RALLY = self.RALLY[support.UNIT.mtype]
	if support.waiting or not RALLY then
		return
	end
	support.waiting = true
	if self:distanceSquared(x, z, RALLY.x, RALLY.z) > MilitaryTM.REACHED * MilitaryTM.REACHED then
		support:Order(CMD.MOVE, RALLY.x, RALLY.z, self:unitTimeout(support, x, z, RALLY.x, RALLY.z))
	end
end

--a unit of a squad of attack is hit (attacker: the unit of the framework, nil if unknown): by a plane, the antiair may
--go with the attacks (airOnAttacks)
function MilitaryTM:hitBy(behaviour, attacker)
	local SQUAD = behaviour.squad
	if self.airHitFrame or not attacker or not (SQUAD and SQUAD.MISSION and SQUAD.MISSION.name == "attack") then
		return
	end
	local attackerDefID = spGetUnitDefID(attacker:ID())
	local ATTACKER = attackerDefID and self.ai.armygm.DEFS[attackerDefID] ---@type table?
	if ATTACKER and ATTACKER.mtype == "air" then
		self.airHitFrame = spGetGameFrame()
	end
end
