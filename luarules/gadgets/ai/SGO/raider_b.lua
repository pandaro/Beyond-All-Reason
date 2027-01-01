--a raider of the group (order 146: a role of MilitaryB, read before this file): one that comes out of a lab while the group
--is under its quota, for good. It is of RaiderTM (raider_tm.lua); with no line it is lent to the army (RaiderTM:lend)
RaiderB = class(MilitaryB)

local GUARD_KEY = Toolbox.GUARD_KEY

function RaiderB:Name()
	return "RaiderB"
end

function RaiderB:internalName()
	return "raiderb"
end

function RaiderB.Takes(behaviour)
	local UNIT = behaviour.UNIT
	local fights = UNIT.raider and UNIT.mtype ~= "air" and not behaviour.rez and not MilitaryTM.IsSupport(UNIT)
	return fights and behaviour.ai.raidertm:GuardOpen() or false
end

function RaiderB:Enlist()
	self.leakKey = nil ---@type integer? the key of the leak it went to (GuardGo)
	self.guard = true ---@type boolean of the group, for good
	self.raid = false ---@type boolean gone from the group with a raid, for good (raider_raid.lua)
	self.ai.raidertm:Add(self)
end

function RaiderB:Discharge()
	if DebugGM.BLACKBOX then
		self.ai.raidertm:RaiderDead(self)
	end
	self.ai.raidertm:Remove(self)
end

function RaiderB:Place()
	if self.raid then
		return "raid"
	elseif self.post ~= GUARD_KEY then
		return self.ai.militarytm:placeOf(self)
	end
	return self:PlaceWhy()
end

function RaiderB:PlaceWhy() --the why of its MOVE to its place (MilitaryTM:linePlace)
	if self.raid then
		return "raid"
	elseif self.post ~= GUARD_KEY then
		return MilitaryB.PlaceWhy(self)
	end
	return self.ai.raidertm.guardTarget and "leak" or "guard"
end

function RaiderB:Strays(x, z) --at x, z, beyond our line: its MOVE again
	return self.post == GUARD_KEY and self.ai.tactictm:BehindLine(x, z) == false
end
