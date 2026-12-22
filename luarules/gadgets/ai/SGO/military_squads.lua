--where a squad of MilitaryTM forms (under a turret of ours near the door of the lab: coveredRally), and which units are
--support (they make no squad: squads_supports.lua)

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
