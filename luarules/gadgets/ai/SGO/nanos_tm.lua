shard_include("toolbox")
shard_include("debug_gm")

--which nano turrets reclaim, and what (order 94, rules 17 and 18: the pair of NanosB, that gives the orders: Reclaim,
--Back). It has no turn of its own: ManagementTM calls Watch at the end of its own one, and NanosB tells it a nano turret
--finished, dead or idle (NanoAdd, NanoRemove, NanoFree).
--Order 62 (pandaro): the nano turrets reclaim the old economy. After our second fusion finished (the advanced ones
--too), with the metal stored under NANO_METAL of the storage and the energy stored over ENERGY_FULL, the nano
--turrets with energy of level 1 in their reach (solar, advanced solar, wind, tidal; never extractors, storages,
--converters, towers, labs) reclaim it, one building at a time each, the closest, never two on the same: from the closest
--to AlliesAM:NanoCentre (the lab of the highest level), until their buildpower is a NANO_PART of the one of all of ours
--(one at least). Out of those conditions, or without
--a building, back to their patrol. Lines nanoreclaim of the black box: start, target, back
NanosTM = class(Module)

local NANO_METAL = 0.5
local NANO_PART = 0.1
local ENERGY_FULL = ManagementTM.ENERGY_FULL
local OLD_ENERGY = { "solar", "wind", "tidal" } ---@type string[] the categories of ArmyGM, of level 1

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition

local SORT_DISTANCE = {} ---@type table<integer, number> the distances of chooseNanos, for closerNano

local function closerNano(a, b) --of two nano turrets, the closer to NanoCentre, then the lower ID
	local da, db = SORT_DISTANCE[a.id], SORT_DISTANCE[b.id]
	return da < db or da == db and a.id < b.id
end

function NanosTM:Name()
	return "NanosTM"
end

function NanosTM:internalName()
	return "nanostm"
end

function NanosTM:Scope()
	return "team"
end

function NanosTM:Init()
	self.teamId = self.ai.id ---@type integer
	self.NANOS = {} ---@type table<integer, table> unit ID -> NanosB of our nano turrets finished (order 62)
	self.NANO_LIST = {} ---@type table[] the nano turrets by distance (chooseNanos), used again
	self.NANO_DISTANCE = {} ---@type table<integer, number> unit ID -> its distance squared to NanoCentre
	self.NANO_TAKEN = {} ---@type table<integer, integer> building -> the nano turret that reclaims it
	self.nanosOn = false ---@type boolean the conditions at the last Watch
end

function NanosTM:NanoAdd(nano)
	self.NANOS[nano.id] = nano
end

function NanosTM:NanoRemove(nano)
	self:NanoFree(nano)
	nano.reclaimID = nil
	self.NANOS[nano.id] = nil
end

function NanosTM:NanoFree(nano) --the building that it reclaims is free for the others
	local buildingID = nano.reclaimID
	if buildingID and self.NANO_TAKEN[buildingID] == nano.id then
		self.NANO_TAKEN[buildingID] = nil
	end
end

function NanosTM:nanoReclaimOn() --the conditions (see the top)
	local managementtm = self.ai.managementtm
	return managementtm:Input("fusions") >= 2
		and managementtm:Input("metalLevel") < NANO_METAL
		and managementtm:Input("energyLevel") > ENERGY_FULL
end

--the nano turrets that reclaim (see the top): target the card of their building, taken, nil on the others; how many and
--their buildpower, and the buildpower of all
function NanosTM:chooseNanos()
	local LIST, DISTANCE, count, total = self.NANO_LIST, self.NANO_DISTANCE, 0, 0
	local x, z = self.ai.alliesam:NanoCentre(self.teamId, self.ai.alliesam:Base(self.teamId))
	for id, nano in pairs(self.NANOS) do
		local nanoX, _, nanoZ = spGetUnitPosition(id)
		nano.target, nano.x, nano.z = nil, nanoX, nanoZ
		if nanoX and x then
			count = count + 1
			LIST[count] = nano
			DISTANCE[id] = (nanoX - x) ^ 2 + (nanoZ - z) ^ 2
			total = total + (nano.UNIT.buildSpeed or 0)
		end
	end
	Toolbox.ClearTail(LIST, count)
	SORT_DISTANCE = DISTANCE
	table.sort(LIST, closerNano)
	local chosen, power = 0, 0
	for n = 1, count do
		if chosen > 0 and power >= total * NANO_PART then
			break
		end
		local nano = LIST[n]
		local CARD = self:oldEnergy(nano)
		if CARD then
			nano.target, self.NANO_TAKEN[CARD.id] = CARD, nano.id
			chosen, power = chosen + 1, power + (nano.UNIT.buildSpeed or 0)
		end
	end
	return chosen, power, total
end

--of our energy of level 1 finished in the reach of the nano turret (at x, z, read by chooseNanos), not reclaimed by
--another, the closest; nil if none
function NanosTM:oldEnergy(nano)
	local x, z = nano.x, nano.z
	local reach = nano.UNIT.buildDistance or 0
	local best, least = nil, reach * reach ---@type table?, number
	for _, key in ipairs(OLD_ENERGY) do
		for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, key)) do
			local taken = self.NANO_TAKEN[CARD.id]
			local free = CARD.finished and not CARD.dead and (not taken or taken == nano.id)
			local distance = CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 or math.huge
			if free and not LotsGM.IsAdvanced(CARD.UNIT) and distance <= least then
				best, least = CARD, distance
			end
		end
	end
	return best
end

--in the turn of ManagementTM (see the top)
function NanosTM:Watch()
	local on = self:nanoReclaimOn()
	local count, power, total = 0, 0, 0
	if on then
		count, power, total = self:chooseNanos()
	end
	if on ~= self.nanosOn and DebugGM.BLACKBOX then
		local text = on and string.format("event=start nanos=%d bp=%d total=%d", count, power, total) or "event=stop"
		DebugGM.BB(spGetGameFrame(), self.teamId, "nanoreclaim", text)
	end
	self.nanosOn = on
	for _, nano in pairs(self.NANOS) do
		local CARD = on and nano.target
		if nano.reclaimID and (not CARD or CARD.id ~= nano.reclaimID) then
			self:NanoFree(nano)
			if not CARD then
				self:nanoLine(nano, "back", nil)
				nano:Back()
			end
		end
		if CARD and CARD.id ~= nano.reclaimID then
			self:nanoLine(nano, "target", CARD)
			nano:Reclaim(CARD.id)
		end
	end
end

function NanosTM:nanoLine(nano, event, CARD) --a line nanoreclaim of the black box
	if DebugGM.BLACKBOX then
		local building = CARD and string.format(" building=%d name=%s", CARD.id, CARD.UNIT.name) or ""
		local text = string.format("event=%s unit=%d%s", event, nano.id, building)
		DebugGM.BB(spGetGameFrame(), self.teamId, "nanoreclaim", text)
	end
end
