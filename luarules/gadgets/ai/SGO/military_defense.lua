--the mission defense of MilitaryTM, of the squad that forms only (the force at home), or of an attack recalled
--(military_attack.lua, Recall): the goal is the point of the team (Defendable: ours or contested, and closer to our base
--than to the start of every ally; the user, order 32) closest to the base of the team, with a threat at or over the
--threshold of the defense (DefendThreat: the threat of the smallest armed enemy
--seen, at least DEFEND_SHARE of the metal of our army; the user: at the start a unit hurts a lot), that the squad holds,
--as FIGHT. The arrival does not end it: it is over when the threat of the point goes under the threshold, and the squad
--goes back to form. A squad that takes the same point joins the one there. Its option and input are in TacticTM: the
--defense is the choice of the squad that forms while a point of ours is threatened (defendReady). The zone of the base
--(ZonesGM) is looked at here too

--TEMPORARY: the numbers of the choice of a goal. Force and threat are in metal, as ThreatAM counts
local DEFEND_SHARE = 0.1 --@tune 0.05 0.2 share of the metal of our army: the least threshold of the defense

local NONE = {} ---@type table[]
local spGetGameFrame = Spring.GetGameFrame

local MISSION = {
	name = "defense",
	mode = "fight", --of squads_move.lua
	endsOnArrival = false,
	engagesOnArrival = false,
	follows = false,
	joins = true,
	defends = true, --MilitaryTM.Defends
	OPTION = {
		name = "military:defense",
		family = "military",
		mode = "defense",
		CONSIDERATIONS = {
			{ input = "defendReady", curve = "linear", from = 0, to = 1 },
		},
	},
}
MilitaryTM.MISSIONS.defense = MISSION

function MISSION.Accepts(behaviour) --the units of the army, not the scouts
	return behaviour ~= nil and not behaviour.isScout
end

--of the squad that forms or an attack recalled, not the fighters nor the bombers: they have missions of their own (T81)
function MISSION.Fits(behaviour, SQUAD)
	return (SQUAD.state == "forming" or SQUAD.recalled == true) and MilitaryTM.NotAirMission(behaviour)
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

-- the input of TacticTM

TacticTM.AddInput("defendReady", function(tactic) --1 while a point of ours is threatened (Threatened), else 0
	return tactic.ai.militarytm:Threatened() and 1 or 0
end)

TacticTM.AddOption(MISSION.OPTION)

-- the choice of a goal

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

--a point of the team has a threat over 0, at or over the threshold of the defense
function MilitaryTM:Threatened()
	return self:Threat() ~= nil
end

--the point is of the team: x, z closer to our base than to the start of every ally alive (StrategyAM.STARTS)
function MilitaryTM:OurSide(x, z, baseX, baseZ)
	local strategyam = self.ai.strategyam ---@type table?
	local ours = Toolbox.DistanceSquared(x, z, baseX, baseZ)
	for _, team in ipairs(strategyam and strategyam.ALLY_LIST or NONE) do
		local START = team ~= self.teamId and strategyam:alive(team) and strategyam.STARTS[team]
		if START and Toolbox.DistanceSquared(x, z, START.x, START.z) < ours then
			return false
		end
	end
	return true
end

--the distance squared of the point from the base at baseX, baseZ if the team defends it: territory ours or contested
--(of the alliance), on our side (OurSide), a threat over 0 and at or over threshold; nil if not
function MilitaryTM:Defendable(POINT, threshold, baseX, baseZ)
	local mine = POINT.territory == "ours" or POINT.territory == "contested"
	if not mine or POINT.threat <= 0 or POINT.threat < threshold then
		return nil
	end
	local x, z = POINT.POS.x, POINT.POS.z
	return self:OurSide(x, z, baseX, baseZ) and Toolbox.DistanceSquared(x, z, baseX, baseZ) or nil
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
