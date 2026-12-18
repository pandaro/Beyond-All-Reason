--what MilitaryTM decides of the squads beyond their missions (military_tm.lua): where a squad forms (under a turret of
--ours near the door of the lab: coveredRally), the squads of one attack that become one, and which units are support
--(they follow the squads: SquadsTM, squads_supports.lua). A squad that takes an attack that others go to already joins
--them (it goes to the target, and becomes one with the squad it joins once within the circle of the larger of the two,
--or at the goal)

--the categories of ArmyGM of the support that moves; a unit with a shield is support too
---@type table<string, boolean>
local SUPPORT = { radar = true, jammer = true, targeting = true } --not the antiair (order 63: army as the others)

local mathSqrt = math.sqrt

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

-- one attack, one squad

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
