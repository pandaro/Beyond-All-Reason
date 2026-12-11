--how a nano turret works: it patrols where it stands. An idle builder of the engine does nothing by itself (an empty
--queue only looks for targets to attack, CMobileCAI::MobileAutoGenerateTarget); a patrol of an immobile builder looks,
--within its build distance, for the units being built (the ones of the lab too), the damaged ones to repair and the
--features to reclaim (CBuilderCAI::ExecuteFight), while a guard on the lab would help only the lab
NanosB = class(Behaviour)

shard_include("debug_gm")

local PRIORITY = 100 --of the behaviours of a nano turret, the one that has it
--elmos from the turret to the other end of its patrol: a patrol starts from where the unit is, and a patrol point closer
--than 17 elmos to it cancels both (CCommandAI::GiveAllowedCommand, COMMAND_CANCEL_DIST): the turret would stop
local PATROL_REACH = 32 --@tune 16 64

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetGameFrame = Spring.GetGameFrame

function NanosB:Name()
	return "NanosB"
end

function NanosB:internalName()
	return "nanosb"
end

function NanosB:Init()
	self.DebugEnabled = false ---@type boolean
	local engineUnit = self.unit:Internal()
	self.id = engineUnit:ID() ---@type integer
	self.UNIT = self.ai.armygm.UNITS[engineUnit:Name()] ---@type table
	self.ready = false ---@type boolean built
	self.PATROL_PARAMS = { 0, 0, 0 } ---@type number[]
	self:SetPriority(PRIORITY)
	if not spGetUnitIsBeingBuilt(self.id) then --a nano turret that was there when the AI started
		self:OwnerBuilt()
	end
end

function NanosB:patrol()
	local x, y, z = spGetUnitPosition(self.id)
	if not x then
		return
	end
	local PARAMS = self.PATROL_PARAMS
	PARAMS[1], PARAMS[2], PARAMS[3] = x >= PATROL_REACH and x - PATROL_REACH or x + PATROL_REACH, y, z
	self.game:GiveOrder(self.id, CMD.PATROL, PARAMS, 0, "1-1")
end

-- the events of its unit

function NanosB:OwnerBuilt()
	if self.ready then
		return
	end
	self.ready = true
	self:patrol()
	self.ai.militarytm:AddNano(self) --it repairs the wounded of the army
end

function NanosB:OwnerDead()
	if self.ready then
		self.ready = false
		self.ai.militarytm:RemoveNano(self)
	end
end

--a patrol does not end: idle means a problem, written, and the patrol is given again
function NanosB:OwnerIdle()
	if not self.ready then
		return
	end
	if DebugGM.LINES.idle then
		Spring.Echo(
			string.format(
				"[SGO idle] nano team=%d unit=%d name=%s frame=%d",
				self.ai.id,
				self.id,
				self.UNIT.name,
				spGetGameFrame()
			)
		)
	end
	self:patrol()
end
