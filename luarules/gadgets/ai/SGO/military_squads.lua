--what MilitaryTM decides of the squads beyond forming (military_tm.lua): the squads of one attack that become one, and
--which units are support (they follow the squads: SquadsTM, squads_supports.lua). A squad that takes an attack that
--others go to already joins them (it goes to the target, and becomes one with the squad it joins once within the
--circle of the larger of the two, or at the goal)

--the categories of ArmyGM of the support that moves; a unit with a shield is support too
---@type table<string, boolean>
local SUPPORT = { radar = true, jammer = true, targeting = true, antiair = true }

function MilitaryTM.IsSupport(UNIT)
	return SUPPORT[UNIT.category] == true or (UNIT.shieldRadius or 0) > 0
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
