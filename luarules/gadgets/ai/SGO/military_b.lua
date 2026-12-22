--how a unit that fights works: it tells MilitaryTM when it is there (out of the lab, built), idle, hit and dead, and
--takes the orders of one unit through SquadsTM. Where to go is for MilitaryTM
MilitaryB = class(Behaviour)

local PRIORITY = 100 --of the behaviours of a unit that fights, the one that has it

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame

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
	--a rez (or a layer of mines, LotsGM): a support that FIGHTs behind a squad (military_rez.lua)
	self.rez = self.ai.lotsgm:PurposeOf(self.UNIT.defId) == "rez" ---@type boolean
	self.rezX, self.rezZ, self.rezAlt = nil, 0, false ---@type number?, number, boolean its last FIGHT, nil if none
	self.rezWhy = nil ---@type string? why its last ALT (MilitaryTM:RezAlt)
	self.ready = false ---@type boolean built
	self.squad = nil ---@type table? the squad of MilitaryTM, none for a scout, a support or a wounded unit
	self.support = false ---@type boolean it follows a squad, makes none (MilitaryTM.IsSupport)
	self.attached, self.guarded = false, false ---@type table|false, table|false of a support: the squad, the unit
	self.waiting = false ---@type boolean of a support with no squad: on its way to the rally point, or there
	self.wounded = false ---@type boolean being repaired (military_repair.lua)
	self.health, self.repairFrame = 0, 0 ---@type number, integer of a wounded unit: the most health seen, and when
	self.idleThere = false ---@type boolean of a wounded unit: idle where it is repaired
	self.repairAt = "" ---@type string of a wounded unit: "nano" or "rally"
	self.repairX, self.repairZ, self.woundFrame = 0, 0, 0 ---@type number, number, integer where it goes, and when
	self.tripSquad, self.tripFrame = false, 0 ---@type table|false, integer of a wounded unit: the trip it left
	self.targetCell = nil ---@type integer? of a scout: the cell it goes to
	---@type number, number, integer of a scout: where it goes, and when its order is dropped
	self.targetX, self.targetZ, self.timeout = 0, 0, 0
	self.idleSerial = -1 ---@type integer the order of its squad after which it was idle last
	self.post = nil ---@type integer? the post of its line: a spot, or 0 the front, -1 a building (military_escort.lua),
	--under that a hunt (military_hunt.lua)
	self.inLine = false ---@type boolean it was at its place in the line since it took its post (order 54)
	self.huntDistance = 0 ---@type number of a hunt: distance squared from it (military_hunt.lua)
	---@type number?, number, integer where its last MOVE to its place in the line went (nil: none), and its timeout
	self.lineX, self.lineZ, self.lineTimeout = nil, 0, 0
	self.stepUntil = 0 ---@type integer the timeout of its step back out of the range of who hits it (order 61)
	self.why = "lab" ---@type string who gave its last order (order 88, military_over.lua)
	self.gateWhy = nil ---@type string? the why of its last order, if the gate corrected it (order 90)
	self.PARAMS = { 0, 0, 0 } ---@type number[] of its orders at a place (SquadsTM:UnitOrder)
	self.GUARD = { 0 } ---@type number[] of its orders on a unit (SquadsTM:UnitOnUnit)
	self:SetPriority(PRIORITY)
end

--one order to this unit alone, dropped after the frame timeout; why: who gives it (military_over.lua), nil in the air
--and for a scout
function MilitaryB:Order(cmdID, x, z, timeout, why)
	self.why = why
	self.ai.squadstm:UnitOrder(self, cmdID, x, z, timeout)
end

--the gate (order 90, pandaro: out of the line only in a push): the last look before an order at x, z, whoever chose the
--place: where the unit may go (TacticTM:MayGo) and true, or the place brought back onto the line and false. "[SGO bb]
--<frame> <team> gate unit=12 def=armpw why=step state=line depth=310": corrected, so who chose the place had not asked;
--depth: how far beyond the line it was. Once, till an order passes or has another why
function MilitaryB:Gate(x, z, why)
	local toX, toZ, may = self.ai.tactictm:MayGo(self, x, z)
	local corrected = not may and tostring(why) or nil
	if DebugGM.BLACKBOX and corrected and corrected ~= self.gateWhy then
		local militarytm, depth = self.ai.militarytm, self.ai.buildingstm:Ahead(x, z)
		local text = "unit=%d def=%s why=%s state=%s depth=%d"
		local state = militarytm.gatherX and "gather" or militarytm.army
		local line = string.format(text, self.id, self.UNIT.name, corrected, state, depth)
		DebugGM.BB(spGetGameFrame(), militarytm.teamId, "gate", line)
	end
	self.gateWhy = corrected
	return toX, toZ, may
end

function MilitaryB:Guard(unitID, why) --this unit alone guards another
	self.why = why
	self.ai.squadstm:UnitOnUnit(self, CMD.GUARD, unitID)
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
	Toolbox.Hold(self.game, self.id) --order 64: one not out of a lab of ours (given, raised) to hold position too
	local purpose = self.ai.labstm:PurposeOfUnit(self.id)
	if purpose then
		self.isScout = purpose == "scout"
	end
	self.ai.militarytm:Add(self)
end

function MilitaryB:OwnerIdle() --the rest of a long queue first (OrderQueue)
	if self.ai.squadstm:GiveRest(self) then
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
