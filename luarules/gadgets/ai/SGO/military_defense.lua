--the mission defense of MilitaryTM, of an attack recalled only (military_attack.lua, Recall; order 54: the squad that
--forms hunts instead, military_hunt.lua): the goal is the point of the team (Defendable: ours or contested, and in the
--area of the team, order 43) closest to the base of the team, with a threat at or over the threshold of the defense
--(DefendThreat: the threat of the smallest armed enemy seen), that the squad holds, as FIGHT. The arrival does not end
--it: it is over when the threat of the point goes under the threshold, and the squad goes back to form. A squad that
--takes the same point joins the one there. The zone of the base (ZonesGM) is looked at here too

local NONE = {} ---@type table[]

local MISSION = {
	name = "defense",
	mode = "fight", --of squads_move.lua
	endsOnArrival = false,
	engagesOnArrival = false,
	follows = false,
	joins = true,
	defends = true, --MilitaryTM.Defends
}
MilitaryTM.MISSIONS.defense = MISSION

function MISSION.Accepts(behaviour) --the units of the army, not the scouts
	return behaviour ~= nil and not behaviour.isScout
end

--of an attack recalled; not the fighters nor the bombers: they have missions of their own (T81)
function MISSION.Fits(behaviour, SQUAD)
	return MilitaryTM.NotAirMission(behaviour) and SQUAD.recalled == true
end

--what the estimate at the point needs (pointNeed), at least a raider of the enemy
function MISSION.Need(tm, SQUAD, GOAL)
	return tm:pointNeed(SQUAD, GOAL, tm.ai.placementtm:groundLeast())
end

function MISSION.Choose(tm, SQUAD, x, z, GOAL)
	return tm:chooseDefence(SQUAD, x, z, GOAL)
end

function MISSION.Over(tm, _, GOAL)
	return GOAL.POINT.threat <= 0 or GOAL.POINT.threat < tm:DefendThreat()
end

-- the choice of a goal

--the threshold of the defense: the threat of the smallest armed enemy on the ground seen (EnemyAM), 0 if none
function MilitaryTM:DefendThreat()
	local least = self.ai.enemyam.leastArmed ---@type number
	return least < math.huge and least or 0
end

--the distance squared of the point from the base at baseX, baseZ if the team defends it: territory ours or contested
--(of the alliance), in the area of the team (BuildingsTM:InArea, order 43: not my lane, not my problem), a threat over 0
--and at or over threshold; nil if not
function MilitaryTM:Defendable(POINT, threshold, baseX, baseZ)
	local mine = POINT.territory == "ours" or POINT.territory == "contested"
	if not mine or POINT.threat <= 0 or POINT.threat < threshold then
		return nil
	end
	local x, z = POINT.POS.x, POINT.POS.z
	return self.ai.buildingstm:InArea(x, z) and Toolbox.DistanceSquared(x, z, baseX, baseZ) or nil
end

--the point of the team to defend (Defendable) closest to its base; nil if none, or without a base
function MilitaryTM:Threat()
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local best, least, threshold = nil, math.huge, self:DefendThreat() ---@type table?, number, number
	for _, POINT in ipairs(baseX and self.ai.controlam:Points() or NONE) do
		local far = self:Defendable(POINT, threshold, baseX, baseZ)
		if far and far < least then
			best, least = POINT, far
		end
	end
	return best
end

function MilitaryTM:baseZoneAt(x, z) --the zone of the base, looked at again when the base centre moves
	if x ~= self.baseX or z ~= self.baseZ then
		self.baseX, self.baseZ = x, z
		local zonesgm = self.ai.zonesgm ---@type table?
		self.baseZone = zonesgm and zonesgm:BaseZone(x, z) or 0
		self.ai.controlam:TeamBase(self.teamId, self.baseZone)
	end
end

--the point of the team to defend (Defendable) closest to its base that the squad reaches and holds (holds): its
--estimate there (Estimate: our turrets near) EXIT or more, or our turrets cover it (back to the wall, T75). In GOAL
function MilitaryTM:chooseDefence(SQUAD, x, z, GOAL)
	local mapgm, mtype = self.ai.mapgm, SQUAD.mtype ---@type table, string
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local best, least, threshold = nil, math.huge, self:DefendThreat() ---@type table?, number, number
	for _, POINT in ipairs(baseX and self.ai.controlam:Points() or NONE) do
		local far = self:Defendable(POINT, threshold, baseX, baseZ)
		if far and far < least then
			local pointX, pointZ = POINT.POS.x, POINT.POS.z
			if mapgm:Reachable(mtype, x, z, pointX, pointZ) and self:holds(SQUAD, pointX, pointZ) then
				best, least = POINT, far
			end
		end
	end
	if not best then
		return false
	end
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT = best.POS.x, best.POS.z, 0, best
	GOAL.threat, GOAL.road = best.threat, 0
	return true
end

--the squad holds x, z: our turrets cover it (the wall), or its estimate there is EXIT or more, with the squads of its
--network that defend it already (the estimate grows as the metal)
function MilitaryTM:holds(SQUAD, x, z)
	if self:UnderTurrets(SQUAD, x, z) then
		return true
	end
	local force = SQUAD.force > 0 and SQUAD.force or 1
	local together = (force + self:defendersAt(SQUAD, x, z)) / force
	return self:Estimate(SQUAD, x, z, nil) * together >= MilitaryTM.EXIT
end

function MilitaryTM:defenderOf(POINT, mtype) --a squad of the network that defends the point; nil if none
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.mtype == mtype and SQUAD.MISSION == MISSION and SQUAD.GOAL.POINT == POINT then
			return SQUAD
		end
	end
	return nil
end

--the force of the squads of the network of the squad that defend the point x, z, but the squad
function MilitaryTM:defendersAt(SQUAD, x, z)
	local near, force = MilitaryTM.REACHED * MilitaryTM.REACHED, 0
	for _, OTHER in ipairs(self.SQUADS) do
		if OTHER ~= SQUAD and OTHER.mtype == SQUAD.mtype and OTHER.MISSION == MISSION then
			if Toolbox.DistanceSquared(OTHER.GOAL.x, OTHER.GOAL.z, x, z) <= near then
				force = force + OTHER.force
			end
		end
	end
	return force
end

--the need of a point to defend: what the estimate there needs to be EXIT (NeedOfFight), at least least (a raider of
--the enemy); under our turrets only least (the wall)
function MilitaryTM:pointNeed(SQUAD, GOAL, least)
	if self:UnderTurrets(SQUAD, GOAL.x, GOAL.z) then
		return least
	end
	self:Estimate(SQUAD, GOAL.x, GOAL.z, nil)
	return math.max(self:NeedOfFight(MilitaryTM.EXIT), least)
end
