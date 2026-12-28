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
local spGetGameFrame = Spring.GetGameFrame

function NanosB:Name()
	return "NanosB"
end

function NanosB:internalName()
	return "nanosb"
end

function NanosB:Init()
	local engineUnit = self.unit:Internal()
	self.id = engineUnit:ID() ---@type integer
	self.UNIT = self.ai.armygm.UNITS[engineUnit:Name()] ---@type table
	self.ready = false ---@type boolean built
	self.PATROL_PARAMS = { 0, 0, 0 } ---@type number[]
	self.RECLAIM_PARAMS = { 0 } ---@type number[]
	self.reclaimID = nil ---@type integer? the building it reclaims (order 62, NanosTM:Watch)
	self.target = nil ---@type table? the card of the building it has to reclaim (NanosTM:chooseNanos)
	self.x, self.z = nil, nil ---@type number?, number? where it is (NanosTM:chooseNanos)
	self:SetPriority(PRIORITY)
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

--order 62: reclaim the building unitID (NanosTM:Watch)
function NanosB:Reclaim(unitID)
	self.reclaimID = unitID
	self.RECLAIM_PARAMS[1] = unitID
	self.game:GiveOrder(self.id, CMD.RECLAIM, self.RECLAIM_PARAMS, 0, "1-1")
end

function NanosB:Back() --back to its patrol
	self.reclaimID = nil
	self:patrol()
end

-- the events of its unit

function NanosB:OwnerBuilt()
	if self.ready then
		return
	end
	self.ready = true
	self.ai.nanostm:NanoAdd(self)
	self:patrol()
end

function NanosB:OwnerDead()
	self.ready = false
	self.ai.nanostm:NanoRemove(self)
end

--a patrol does not end: idle means a problem, written, and the patrol is given again; idle after a reclaim (order 62),
--the patrol again, not written
function NanosB:OwnerIdle()
	if not self.ready then
		return
	elseif self.reclaimID then
		self.ai.nanostm:NanoFree(self)
		self:Back()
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
