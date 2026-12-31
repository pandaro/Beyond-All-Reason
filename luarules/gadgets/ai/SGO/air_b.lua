--a plane of the air of the team (order 146: a role of MilitaryB, read before this file): a fighter, a bomber or a scout of
--the air (AirTM.PlaneKind). It is of AirTM (air_tm.lua)
AirB = class(MilitaryB)

function AirB:Name()
	return "AirB"
end

function AirB:internalName()
	return "airb"
end

function AirB.Takes(behaviour)
	return AirTM.PlaneKind(behaviour) ~= nil
end

function AirB:Enlist()
	self.airKind = AirTM.PlaneKind(self) ---@type string
	self.airAt = "" ---@type string where its last order sent it: rally, strike, line, hunt
	self.airIdle, self.airIdleFrame = false, 0 ---@type boolean, integer idle since its last order (AirIdle), when
	self.ai.airtm:Add(self)
end

function AirB:Discharge()
	self.ai.airtm:Remove(self)
end

function AirB:Idle()
	if not self.isScout then
		self.ai.airtm:AirIdle(self)
	end
end

function AirB:Hit() end

function AirB:Place()
	return self.isScout and "scout" or "none"
end
