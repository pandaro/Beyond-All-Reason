--the escort of MilitaryTM (decision 67, order 14): the units of a squad that forms, with no mission and not in a fight,
--do not wait at its rally point. They split in equal parts on the builders of ours in expansion alive, the commander
--too (expanding), and each GUARDs its builder, with no other order. A unit without a builder goes to the one with the
--fewest; the units of a builder that dies, or is no longer in expansion, go to the others; one too many on a builder
--goes to the one with the fewest. With no builder in expansion that it reaches, a unit forms at the rally point as
--before. The eco builders have no escort; the raids keep their own escort of raiders (military_raid.lua). Once the
--squad takes a mission (an attack when it has its size, a defense) its units leave their builders and go whole, as
--before. The black box has a line escort when a unit takes or changes its builder

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetGameFrame = Spring.GetGameFrame

function MilitaryTM:initEscort()
	--unit ID of a builder in expansion -> its units of escort, this turn
	self.ESCORTED = {} ---@type table<integer, integer?>
	self.ESCORT_IDS = {} ---@type integer[] the builders in expansion, in the order of BuildersTM.LIST
	self.escortBuilders = 0 ---@type integer how many in ESCORT_IDS
end

--the builder is expanding, and so escorted: in expansion (TacticTM:BuilderRole), or the second builder of the opening
function MilitaryTM:expanding(builder)
	local tactictm = self.ai.tactictm
	local role = tactictm:BuilderRole(builder)
	if builder.home then --the commander at home (BuildersTM:commanderHome)
		return false
	end
	return role == "expansion" or role == "opening" and tactictm:OpeningSlot(builder) == "builder2"
end

--at the start of the turn: the builders in expansion, and how many units escort each. A unit of a squad that no longer
--forms, or with a mission, escorts nobody
function MilitaryTM:lookEscorts()
	local ESCORTED, IDS = self.ESCORTED, self.ESCORT_IDS
	for unitID in pairs(ESCORTED) do
		ESCORTED[unitID] = nil
	end
	local count = 0
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		if builder.ready and self:expanding(builder) then
			count = count + 1
			IDS[count], ESCORTED[builder.id] = builder.id, 0
		end
	end
	self.escortBuilders = count
	for _, SQUAD in ipairs(self.SQUADS) do
		local free = SQUAD.state ~= "forming" or SQUAD.MISSION or SQUAD.gone
		for _, behaviour in ipairs(SQUAD.MEMBERS) do
			local unitID = behaviour.escort
			if free then
				behaviour.escort = nil
			elseif unitID and ESCORTED[unitID] then
				ESCORTED[unitID] = ESCORTED[unitID] + 1
			end
		end
		SQUAD.escorting = SQUAD.escorting and not free
	end
end

--of the builders in expansion that the unit at x, z reaches (but skip), the one with the fewest units of escort (of
--two, the first in BuildersTM.LIST) and that count; nil if none
function MilitaryTM:fewestEscorted(behaviour, x, z, skip)
	local ESCORTED, IDS, mapgm = self.ESCORTED, self.ESCORT_IDS, self.ai.mapgm
	local best, fewest = nil, math.huge ---@type integer?, number
	for n = 1, self.escortBuilders do
		local unitID = IDS[n]
		local count = ESCORTED[unitID] --[[@as integer]]
		if unitID ~= skip and count < fewest then
			local builderX, _, builderZ = spGetUnitPosition(unitID)
			if builderX and mapgm:Reachable(behaviour.UNIT.mtype, x, z, builderX, builderZ) then
				best, fewest = unitID, count
			end
		end
	end
	return best, fewest
end

--a squad that forms, with no mission and not in a fight: every unit with its builder (one too many on its builder goes
--to the one with the fewest), GUARDing it. True if a unit of the squad escorts: the squad does not go to its rally
--point
function MilitaryTM:escortSquad(SQUAD)
	if self.escortBuilders == 0 or SQUAD.mtype == "air" then
		return false
	end
	local ESCORTED, any = self.ESCORTED, false
	for _, behaviour in ipairs(SQUAD.MEMBERS) do
		local x, z = behaviour:Position()
		local current = behaviour.escort
		local count = current and ESCORTED[current]
		if x and not behaviour.wounded then
			local best, fewest = self:fewestEscorted(behaviour, x, z, current)
			if best and (not count or count > fewest + 1) then
				self:escortTo(behaviour, current, best)
			elseif not count then
				behaviour.escort = nil
			end
			any = self:guardEscort(behaviour) or any
		end
	end
	SQUAD.escorting = any
	return any
end

function MilitaryTM:escortTo(behaviour, from, to) --the unit leaves the builder from (if any) for to
	local ESCORTED = self.ESCORTED
	if from and ESCORTED[from] then
		ESCORTED[from] = ESCORTED[from] - 1
	end
	ESCORTED[to] = ESCORTED[to] + 1
	behaviour.escort = to
	if DebugGM.BLACKBOX then
		local text = string.format("unit=%d builder=%d count=%d", behaviour.id, to, ESCORTED[to])
		DebugGM.BB(spGetGameFrame(), self.teamId, "escort", text)
	end
end

--the unit GUARDs its builder, if it does not already: true if it escorts
function MilitaryTM:guardEscort(behaviour)
	local unitID = behaviour.escort
	if not unitID then
		return false
	end
	local cmdID, _, _, target = spGetUnitCurrentCommand(behaviour.id)
	if cmdID ~= CMD.GUARD or target ~= unitID then
		behaviour:Guard(unitID)
	end
	return true
end
