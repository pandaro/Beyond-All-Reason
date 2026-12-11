--the splits of a squad of SquadsTM (squads_tm.lua): the units that leave a squad that takes a mission with more force
--than it needs (MilitaryTM:split says how much it keeps), the ones that do not fit its mission, the ones beyond the
--units that its mission takes; and where they go (placeRest)

local function dearerFirst(a, b)
	return a.UNIT.metalCost > b.UNIT.metalCost
end

--the units of the squad leave it, the cheapest first, while what is left is keep or more: a new squad that forms, its
--return; nil if none leaves
function SquadsTM:splitOff(SQUAD, keep)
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
function SquadsTM:splitUnfit(SQUAD, Fits)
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
function SquadsTM:keepUnits(SQUAD, most, REST)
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
function SquadsTM:placeRest(REST, wasForming)
	if not REST then
		return
	end
	if wasForming and not self.FORMING[REST.mtype] then
		self.FORMING[REST.mtype] = REST
	elseif self:centre(REST) then
		self.ai.militarytm:goBack(REST)
	end
end
