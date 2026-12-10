--the mission defense of MilitaryTM, with the hold in it: the goal is the point of ours with the most threat at or over
--the threshold of the defense (DefendThreat: the threat of the smallest armed enemy seen, at least DEFEND_SHARE of the
--metal of our army; the user: at the start a unit hurts a lot), as FIGHT; without one, the anchor whose garrison lacks
--the most of its need. The anchors are the base (its centre, and its zone of ZonesGM), the points held by a tower of
--ours (StaticTM:Held) and the ones of military_anchors.lua (holes, zones, radial); an anchor needs its threat, at least
--the one of a raider of the enemy, and takes up to SPLIT times that (military_squads.lua). The arrival does not end it:
--a point is over when its threat goes under the threshold, an anchor when it is no longer one. A garrison stays
--at its anchor: an enemy that comes into sight (UnitEnteredLos) within ANCHOR_RADIUS of it, or in the zone of the base
--for the base, makes it FIGHT there, and back to the anchor once there or once the order is dropped. A squad that takes
--the same anchor joins the one there. Its option and input are in TacticTM

--TEMPORARY: the numbers of the choice of a goal. Force and threat are in metal, as ThreatAM counts
local DEFEND_SHARE = 0.1 --@tune 0.05 0.2 share of the metal of our army: the least threshold of the defense
local ANCHOR_RADIUS = 700 --@tune 350 1400 elmos from its anchor within which a garrison fights an enemy that comes into sight

MilitaryTM.ANCHOR_RADIUS = ANCHOR_RADIUS

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt

local MISSION = {
	name = "defense",
	mode = "fight", --of military_move.lua
	endsOnArrival = false,
	engagesOnArrival = false,
	follows = false,
	ENGAGE = { wallAtGoal = true, wallRadius = ANCHOR_RADIUS }, --at its anchor, its back is to the wall
	joins = true,
	OPTION = {
		name = "military:defense",
		family = "military",
		mode = "defense",
		CONSIDERATIONS = {
			{
				any = {
					{ --a point to defend (the defend of before)
						all = {
							{ input = "baseThreat", curve = "soft", from = 150, to = 250 },
							{ input = "defendRatio", curve = "inverse", from = 0.5, to = 1.5 },
						},
					},
					--the hold (of before: 0.5 of the weight of the defend, from 0.2): the weaker the army, the more
					{
						input = "armyForce",
						curve = "inverse",
						from = 400,
						to = 1200,
						floor = 0.5 / 1.2 * 0.2,
						ceiling = 0.5 / 1.2,
					},
				},
			},
		},
	},
}
MilitaryTM.MISSIONS.defense = MISSION

function MISSION.Accepts(behaviour) --the units of the army, not the scouts
	return behaviour ~= nil and not behaviour.isScout
end

function MISSION.Need(tm, _, GOAL) --the threat of the anchor, at least the one of a raider of the enemy
	return tm:anchorNeed(GOAL, tm.ai.statictm:groundLeast())
end

function MISSION.Choose(tm, SQUAD, x, z, GOAL) --the point to defend, else an anchor that needs a garrison
	return tm:chooseDefence(SQUAD, x, z, GOAL) or tm:chooseAnchor(SQUAD, x, z, GOAL)
end

function MISSION.Over(tm, _, GOAL)
	if GOAL.hold then
		return tm:anchorAt(GOAL.x, GOAL.z) == nil
	end
	return GOAL.POINT.threat <= 0 or GOAL.POINT.threat < tm:DefendThreat()
end

-- the input of TacticTM (armyForce is of military_attack.lua)

TacticTM.AddInput("defendRatio", function(tactic, SQUAD) --the threat on the base over the force
	local force = tactic.ai.militarytm:Force(SQUAD)
	return force > 0 and tactic.VALUES.baseThreat / force or math.huge
end, true)

TacticTM.AddOption(MISSION.OPTION)

-- the choice of a goal

-- the anchors

--the anchors of this frame: the base centre (with the threat of the point held there, if any), then the points held
--by a tower of ours farther than REACHED from it, then the ones of military_anchors.lua farther than REACHED from
--these, as many as extraRoom says. In ANCHORS, reused; their count
function MilitaryTM:Anchors()
	local frame = spGetGameFrame()
	if self.anchorsFrame == frame then
		return self.anchorCount
	end
	self.anchorsFrame = frame
	local HELD, count, baseX, baseZ = self.ai.statictm:Held()
	local ANCHORS, near = self.ANCHORS, MilitaryTM.REACHED * MilitaryTM.REACHED
	self.anchorCount = 0
	if baseX then
		self:addAnchor(baseX, baseZ, 0, "base")
		self:baseZoneAt(baseX, baseZ)
	end
	for k = 1, count do
		local HELD_POINT = HELD[k] --[[@as table]]
		if baseX and self:distanceSquared(HELD_POINT.x, HELD_POINT.z, baseX, baseZ) <= near then
			local BASE = ANCHORS[1] --[[@as table]]
			BASE.threat = math.max(BASE.threat, HELD_POINT.threat)
		else
			self:addAnchor(HELD_POINT.x, HELD_POINT.z, HELD_POINT.threat, "held")
		end
	end
	local EXTRA, extras = self:extraAnchors(baseX, baseZ)
	local fixed = self.anchorCount
	local room = self:extraRoom(fixed)
	for k = 1, extras do
		local ANCHOR = EXTRA[k] --[[@as table]]
		local apart = true
		for n = 1, fixed do
			local FIXED = ANCHORS[n] --[[@as table]]
			apart = apart and self:distanceSquared(ANCHOR.x, ANCHOR.z, FIXED.x, FIXED.z) > near
		end
		if apart and self.anchorCount - fixed < room then
			self:addAnchor(ANCHOR.x, ANCHOR.z, ANCHOR.threat, ANCHOR.kind)
		end
	end
	return self.anchorCount
end

--the need of the garrison of an anchor: its threat, at least least (a raider of the enemy) and MinForce
--(military_anchors.lua)
function MilitaryTM:anchorNeed(ANCHOR, least)
	return math.max(ANCHOR.threat, least, self:MinForce())
end

--the threshold of the defense: the threat of the smallest armed enemy on the ground seen (EnemyAM), at least
--DEFEND_SHARE of the metal of our squads; once a frame
function MilitaryTM:DefendThreat()
	local frame = spGetGameFrame()
	if self.defendFrame ~= frame then
		local army = 0 ---@type number
		for _, SQUAD in ipairs(self.SQUADS) do
			army = army + SQUAD.force
		end
		local least = self.ai.enemyam.leastArmed ---@type number
		self.defendFrame = frame
		self.defendThreat = math.max(least < math.huge and least or 0, DEFEND_SHARE * army)
	end
	return self.defendThreat
end

function MilitaryTM:addAnchor(x, z, threat, kind)
	local n = self.anchorCount + 1
	local ANCHOR = self.ANCHORS[n] or {}
	self.ANCHORS[n], self.anchorCount = ANCHOR, n
	ANCHOR.x, ANCHOR.z, ANCHOR.threat, ANCHOR.kind = x, z, threat, kind
end

function MilitaryTM:baseZoneAt(x, z) --the zone of the base, looked at again when the base centre moves
	if x ~= self.baseX or z ~= self.baseZ then
		self.baseX, self.baseZ = x, z
		local zonesgm = self.ai.zonesgm ---@type table?
		self.baseZone = zonesgm and zonesgm:BaseZone(x, z) or 0
	end
end

function MilitaryTM:anchorAt(x, z) --the anchor of this frame within REACHED of x, z; nil if none
	local near = MilitaryTM.REACHED * MilitaryTM.REACHED
	for k = 1, self:Anchors() do
		local ANCHOR = self.ANCHORS[k] --[[@as table]]
		if self:distanceSquared(ANCHOR.x, ANCHOR.z, x, z) <= near then
			return ANCHOR
		end
	end
	return nil
end

--the force of the garrisons of the network of the squad at the anchor x, z, but the squad
function MilitaryTM:garrison(SQUAD, x, z)
	return self:garrisonOf(SQUAD.mtype, x, z, SQUAD)
end

--the force of the garrisons of the network mtype at the anchor x, z, but the squad EXCEPT (nil: none)
function MilitaryTM:garrisonOf(mtype, x, z, EXCEPT)
	local DEFENSE, near, force = MilitaryTM.MISSIONS.defense, MilitaryTM.REACHED * MilitaryTM.REACHED, 0
	for _, OTHER in ipairs(self.SQUADS) do
		if OTHER ~= EXCEPT and OTHER.mtype == mtype and OTHER.MISSION == DEFENSE and OTHER.GOAL.hold then
			if self:distanceSquared(OTHER.GOAL.x, OTHER.GOAL.z, x, z) <= near then
				force = force + OTHER.force
			end
		end
	end
	return force
end

--of the anchors that the squad reaches whose garrison has less than their need (anchorNeed), the one that lacks the
--most; of two that lack as much, the closest. In GOAL
function MilitaryTM:chooseAnchor(SQUAD, x, z, GOAL)
	local least, mapgm = self.ai.statictm:groundLeast(), self.ai.mapgm
	local best, most, closest = nil, 0, math.huge ---@type table?, number, number
	for k = 1, self:Anchors() do
		local ANCHOR = self.ANCHORS[k] --[[@as table]]
		local distance = self:distanceSquared(x, z, ANCHOR.x, ANCHOR.z)
		local lack = self:anchorNeed(ANCHOR, least) - self:garrison(SQUAD, ANCHOR.x, ANCHOR.z)
		if lack > most or lack > 0 and lack == most and distance < closest then
			if mapgm:Reachable(SQUAD.mtype, x, z, ANCHOR.x, ANCHOR.z) then
				best, most, closest = ANCHOR, lack, distance
			end
		end
	end
	if not best then
		return false
	end
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT, GOAL.hold, GOAL.anchor = best.x, best.z, 0, false, true, best.kind
	GOAL.threat, GOAL.road = best.threat, 0
	return true
end

-- the garrisons fight what comes near their anchor

--an enemy that comes into the sight of the ally team (not an object): a contact of the squads near it
--(military_engage.lua); not a plane, the garrisons that have arrived and do not chase, whose anchor is within
--ANCHOR_RADIUS of it (the base: or it is in the zone of the base), FIGHT there
function MilitaryTM:UnitEnteredLos(unitID, unitTeam, allyTeam, unitDefID)
	local enemyam = self.ai.enemyam ---@type table?
	if allyTeam ~= self.ai.allyId or not (enemyam and enemyam.ENEMY_TEAMS[unitTeam]) then
		return
	end
	local UNIT = self.ai.armygm.DEFS[unitDefID] ---@type table?
	if not UNIT or UNIT.category == "object" then
		return
	end
	local x, _, z = spGetUnitPosition(unitID)
	if not x then
		return
	end
	self:seenNear(x, z, spGetGameFrame())
	if UNIT.mtype == "air" then
		return
	end
	local DEFENSE, radius = MilitaryTM.MISSIONS.defense, ANCHOR_RADIUS * ANCHOR_RADIUS
	local zone = nil ---@type integer?
	for _, SQUAD in ipairs(self.SQUADS) do
		local GOAL = SQUAD.GOAL
		if SQUAD.MISSION == DEFENSE and GOAL.hold and SQUAD.arrived and not SQUAD.chase and not SQUAD.interpose then
			local near = self:distanceSquared(x, z, GOAL.x, GOAL.z) <= radius
			if not near and GOAL.anchor == "base" and self.baseZone > 0 then
				zone = zone or self.ai.zonesgm:ZoneAt(x, z)
				near = zone == self.baseZone
			end
			if near and self:mayOrder(SQUAD) then
				self:chase(SQUAD, x, z)
			end
		end
	end
end

function MilitaryTM:chase(SQUAD, x, z) --FIGHT to x, z in a straight line, with its timeout
	SQUAD.chase, SQUAD.chaseX, SQUAD.chaseZ = true, x, z
	self.counts.chases = self.counts.chases + 1
	self:Order(SQUAD, CMD.FIGHT, x, z, mathSqrt(self:distanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z)))
end

function MilitaryTM:endChase(SQUAD) --FIGHT back to the anchor
	SQUAD.chase = false
	local GOAL = SQUAD.GOAL
	self:Order(
		SQUAD,
		CMD.FIGHT,
		GOAL.x,
		GOAL.z,
		mathSqrt(self:distanceSquared(SQUAD.centreX, SQUAD.centreZ, GOAL.x, GOAL.z))
	)
end

--the point of ours (territory ours or contested) with the most threat, if it is at or over the threshold (DefendThreat)
--and over 0, that the squad reaches and does not have to leave at once: under what makes it retreat both the threat of
--the point and what the squad risks there (the point counts it for a builder, in the layer of the builder). In GOAL
function MilitaryTM:chooseDefence(SQUAD, x, z, GOAL)
	local mapgm, mtype = self.ai.mapgm, SQUAD.mtype
	local limit = MilitaryTM.RETREAT_RATIO * SQUAD.force
	local best, bestThreat, threshold = nil, 0, self:DefendThreat() ---@type table?, number, number
	for _, POINT in ipairs(self.ai.controlam:Points()) do
		local mine = POINT.territory == "ours" or POINT.territory == "contested"
		if mine and POINT.threat > bestThreat and POINT.threat >= threshold and POINT.threat < limit then
			local risk = self:threatAt(SQUAD, POINT.POS.x, POINT.POS.z)
			if risk <= limit and mapgm:Reachable(mtype, x, z, POINT.POS.x, POINT.POS.z) then
				best, bestThreat = POINT, POINT.threat
			end
		end
	end
	if not best then
		return false
	end
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT, GOAL.hold = best.POS.x, best.POS.z, 0, best, false
	GOAL.threat, GOAL.road = best.threat, 0
	return true
end
