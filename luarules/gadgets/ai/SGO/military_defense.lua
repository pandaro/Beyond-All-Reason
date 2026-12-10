--the mission defense of MilitaryTM, with the hold in it: the anchor is the point of ours with the most threat over
--DEFEND_THREAT, as FIGHT; without one, the hold point (a point with a tower of ours, or the base). It needs the threat
--of the anchor, at least the one of a raider of the enemy. The arrival does not end it: it is over when the threat of
--the point goes under DEFEND_THREAT, or the hold point moves. At the hold point the squad picks again once there, and
--a squad that takes the same anchor joins the one there. Its option and input are in TacticTM

--TEMPORARY: the numbers of the choice of a goal. Force and threat are in metal, as ThreatAM counts
local DEFEND_THREAT = 150 --threat at a point of ours over which a squad goes to defend it

local MISSION = {
	name = "defense",
	mode = "fight", --of military_move.lua
	endsOnArrival = false,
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
	return math.max(GOAL.threat, tm.ai.statictm:groundLeast())
end

function MISSION.Choose(tm, SQUAD, x, z, GOAL) --the point to defend, else the hold point
	if tm:chooseDefence(SQUAD, x, z, GOAL) then
		return true
	end
	local holdX, holdZ = tm:HoldPoint()
	if not holdX then
		return false
	end
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT, GOAL.hold = holdX, holdZ, 0, false, true
	GOAL.threat, GOAL.road = tm:threatAt(SQUAD, holdX, holdZ), 0
	return true
end

function MISSION.Over(tm, _, GOAL)
	if GOAL.hold then
		local x, z = tm:HoldPoint()
		return not x or tm:distanceSquared(x, z, GOAL.x, GOAL.z) > MilitaryTM.REACHED * MilitaryTM.REACHED
	end
	return GOAL.POINT.threat < DEFEND_THREAT
end

function MISSION.Repick(SQUAD) --at the hold point the squad waits for something better
	return SQUAD.GOAL.hold
end

-- the input of TacticTM (armyForce is of military_attack.lua)

TacticTM.AddInput("defendRatio", function(tactic, SQUAD) --the threat on the base over the force
	local force = tactic.ai.militarytm:Force(SQUAD)
	return force > 0 and tactic.VALUES.baseThreat / force or math.huge
end, true)

TacticTM.AddOption(MISSION.OPTION)

-- the choice of a goal

--x, z where the army holds: of the points with a tower of ours on the ground (StaticTM:Held), the one with the most
--threat seen (of two as much, the one more on the frontier); else the middle of the base. nil without a base
function MilitaryTM:HoldPoint()
	local HELD, count, x, z = self.ai.statictm:Held()
	local threat, position = -1, -1 ---@type number, number
	for n = 1, count do
		local POINT = HELD[n] --[[@as table]]
		if POINT.threat > threat or POINT.threat == threat and POINT.position > position then
			x, z, threat, position = POINT.x, POINT.z, POINT.threat, POINT.position
		end
	end
	return x, z
end

--the point of ours (territory ours or contested) with the most threat, if it is over DEFEND_THREAT, that the squad
--reaches and does not have to leave at once: under what makes it retreat both the threat of the point and what the
--squad risks there (the point counts it for a builder, in the layer of the builder). In GOAL
function MilitaryTM:chooseDefence(SQUAD, x, z, GOAL)
	local mapgm, mtype = self.ai.mapgm, SQUAD.mtype
	local limit = MilitaryTM.RETREAT_RATIO * SQUAD.force
	local best, bestThreat = nil, DEFEND_THREAT - 1
	for _, POINT in ipairs(self.ai.controlam:Points()) do
		local mine = POINT.territory == "ours" or POINT.territory == "contested"
		if mine and POINT.threat > bestThreat and POINT.threat < limit then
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
