shard_include("order_queue")

--how a unit that fights works: it tells MilitaryTM when it is there (out of the lab, built) and when it dies, and takes
--the orders of one unit. Where to go is for MilitaryTM
MilitaryB = class(Behaviour)

local PRIORITY = 100 --of the behaviours of a unit that fights, the one that has it

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetGroundHeight = Spring.GetGroundHeight

function MilitaryB:Name()
	return "MilitaryB"
end

function MilitaryB:internalName()
	return "militaryb"
end

function MilitaryB:Init()
	self.DebugEnabled = false ---@type boolean
	local engineUnit = self.unit:Internal()
	self.id = engineUnit:ID() ---@type integer
	self.UNIT = self.ai.armygm.UNITS[engineUnit:Name()] ---@type table
	--a unit of the army made for a lot of scouts is a scout: LabsTM knows it once the unit is in the lab
	self.isScout = self.ai.lotsgm:PurposeOf(self.UNIT.defId) == "scout" ---@type boolean
	self.ready = false ---@type boolean built
	self.squad = nil ---@type table? the squad of MilitaryTM, none for a scout, a support or a wounded unit
	self.support = false ---@type boolean it follows a squad, makes none (MilitaryTM.IsSupport)
	self.attached, self.guarded = false, false ---@type table|false, table|false of a support: the squad, the unit
	self.waiting = false ---@type boolean of a support with no squad: on its way to the rally point, or there
	self.wounded = false ---@type boolean being repaired (military_repair.lua)
	---@type table|false, table|false the hunt it is in, and the garrison it left for it (military_hunt.lua)
	self.hunt, self.huntSquad = false, false
	self.health, self.repairFrame = 0, 0 ---@type number, integer of a wounded unit: the most health seen, and when
	self.idleThere = false ---@type boolean of a wounded unit: idle where it is repaired
	self.repairAt = "" ---@type string of a wounded unit: "nano" or "rally"
	self.repairX, self.repairZ, self.woundFrame = 0, 0, 0 ---@type number, number, integer where it goes, and when
	self.tripSquad, self.tripFrame = false, 0 ---@type table|false, integer of a wounded unit: the trip it left
	self.targetCell = nil ---@type integer? of a scout: the cell it goes to
	---@type number, number, integer of a scout: where it goes, and when its order is dropped
	self.targetX, self.targetZ, self.timeout = 0, 0, 0
	self.idleSerial = -1 ---@type integer the order of its squad after which it was idle last
	self.PARAMS = { 0, 0, 0 } ---@type number[]
	self.GUARD = { 0 } ---@type number[]
	self:SetPriority(PRIORITY)
	if not spGetUnitIsBeingBuilt(self.id) then --a unit that was there when the AI started
		self:OwnerBuilt()
	end
end

function MilitaryB:Order(cmdID, x, z, timeout) --one order to this unit alone, dropped after the frame timeout
	local PARAMS = self.PARAMS
	PARAMS[1], PARAMS[2], PARAMS[3] = x, spGetGroundHeight(x, z), z
	self.game:GiveOrder(self.id, cmdID, PARAMS, 0, "1-1", timeout)
end

function MilitaryB:Guard(unitID) --this unit alone guards another
	local GUARD = self.GUARD
	GUARD[1] = unitID
	self.game:GiveOrder(self.id, CMD.GUARD, GUARD, 0, "1-1")
end

function MilitaryB:Position() --x, z; nil if it is gone
	local x, _, z = spGetUnitPosition(self.id)
	return x, z
end

-- the events of its unit

function MilitaryB:OwnerBuilt()
	if self.ready then
		return
	end
	self.ready = true
	local purpose = self.ai.labstm:PurposeOfUnit(self.id)
	if purpose then
		self.isScout = purpose == "scout"
	end
	self.ai.militarytm:Add(self)
end

function MilitaryB:OwnerIdle() --the rest of a long queue first (OrderQueue)
	if OrderQueue.GiveRest(self) then
		return
	end
	if self.ready and not self.isScout then
		self.ai.militarytm:Idle(self)
	end
end

function MilitaryB:OwnerDamaged(attacker, damage) --damage: of the framework (ShardSpringDamage), nil if unknown
	if self.ready and self.isScout and self.SOLO then --a scout picks again (military_scout.lua)
		self.ai.militarytm:ScoutHit(self, attacker)
	elseif self.ready and not self.isScout then
		local amount = damage and not damage.paralyzer and damage:Damage() or 0
		self.ai.militarytm:Damaged(self, attacker, amount)
	end
end

function MilitaryB:OwnerDead()
	if self.ready then
		self.ready = false
		self.ai.militarytm:Remove(self)
	end
end
