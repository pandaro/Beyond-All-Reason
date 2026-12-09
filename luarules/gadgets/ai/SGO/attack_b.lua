--how a unit that fights works: it tells AttackTM when it is there (out of the lab, built) and when it dies, and takes
--the orders of one unit. Where to go is for AttackTM
AttackB = class(Behaviour)

local PRIORITY = 100 --of the behaviours of a unit that fights, the one that has it

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetGroundHeight = Spring.GetGroundHeight

function AttackB:Name()
	return "AttackB"
end

function AttackB:internalName()
	return "attackb"
end

function AttackB:Init()
	self.DebugEnabled = false ---@type boolean
	local engineUnit = self.unit:Internal()
	self.id = engineUnit:ID() ---@type integer
	self.UNIT = self.ai.armygm.UNITS[engineUnit:Name()] ---@type table
	--a unit of the army made for a lot of scouts is a scout: LabsTM knows it once the unit is in the lab
	self.isScout = self.ai.lotsgm:PurposeOf(self.UNIT.defId) == "scout" ---@type boolean
	self.ready = false ---@type boolean built
	self.group = nil ---@type table? the group of AttackTM, none for a scout
	self.targetCell = nil ---@type integer? of a scout: the cell it goes to
	self.targetX, self.targetZ, self.targetFrame = 0, 0, 0 ---@type number, number, integer
	self.idleSerial = -1 ---@type integer the order of its group after which it was idle last
	self.PARAMS = { 0, 0, 0 } ---@type number[]
	self.GUARD = { 0 } ---@type number[]
	self:SetPriority(PRIORITY)
	if not spGetUnitIsBeingBuilt(self.id) then --a unit that was there when the AI started
		self:OwnerBuilt()
	end
end

function AttackB:Order(cmdID, x, z) --one order to this unit alone
	local PARAMS = self.PARAMS
	PARAMS[1], PARAMS[2], PARAMS[3] = x, spGetGroundHeight(x, z), z
	self.game:GiveOrder(self.id, cmdID, PARAMS, 0, "1-1")
end

function AttackB:Guard(unitID) --this unit alone guards another
	local GUARD = self.GUARD
	GUARD[1] = unitID
	self.game:GiveOrder(self.id, CMD.GUARD, GUARD, 0, "1-1")
end

function AttackB:Position() --x, z; nil if it is gone
	local x, _, z = spGetUnitPosition(self.id)
	return x, z
end

-- the events of its unit

function AttackB:OwnerBuilt()
	if self.ready then
		return
	end
	self.ready = true
	local purpose = self.ai.labstm:PurposeOfUnit(self.id)
	if purpose then
		self.isScout = purpose == "scout"
	end
	self.ai.attacktm:Add(self)
end

function AttackB:OwnerIdle()
	if self.ready and not self.isScout then
		self.ai.attacktm:Idle(self)
	end
end

function AttackB:OwnerDead()
	if self.ready then
		self.ready = false
		self.ai.attacktm:Remove(self)
	end
end
