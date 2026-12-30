--a scout (order 146: a role of MilitaryB, read before this file), but the ones of the air (AirB). It is of ScoutTM
--(scout_tm.lua)
ScoutB = class(MilitaryB)

function ScoutB:Name()
	return "ScoutB"
end

function ScoutB:internalName()
	return "scoutb"
end

function ScoutB.Takes(behaviour) --made for a lot of scouts, a unit of the army too
	return behaviour.isScout
end

function ScoutB:Enlist()
	self.targetCell = nil ---@type integer? the cell it goes to
	self.takenCell = nil ---@type integer? the cell it took (SignalsAM:ScoutTo), none in the trip of a push
	---@type number, number, integer where it goes, and when its order is dropped
	self.targetX, self.targetZ, self.timeout = 0, 0, 0
	self.ai.scouttm:Add(self)
end

function ScoutB:Discharge()
	self.ai.scouttm:Remove(self)
end

function ScoutB:Idle() end

function ScoutB:Hit(attacker) --it picks again
	self.ai.scouttm:ScoutHit(self, attacker)
end

function ScoutB:Place()
	return "scout"
end
