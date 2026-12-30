shard_include("toolbox")
shard_include("order_queue")

--a unit that fights: it tells its module when it is there (out of the lab, built), idle, hit and dead, and gives its own
--orders to the engine, the only one that does it for the army (order 90): at a point, on an area, on a unit, a queue. Every
--place of an order passes the gate first (Gate). Where to go is for its module.
--Its role (order 146) is chosen once, when it is finished: the class of the first of ROLES that takes it (Takes), a class
--of this one with only the fields and the events of its own; none of them: the army, of MilitaryTM (Enlist, Discharge,
--Idle, Hit, Place)
MilitaryB = class(Behaviour)
MilitaryB.ROLES = {} ---@type table[] in the order that they are asked (behaviours.lua)

local PRIORITY = 100 --of the behaviours of a unit that fights, the one that has it
--TEMPORARY: the timeout of a MOVE or a FIGHT: the frame of the order, and the road over the speed of the unit by
--TIMEOUT_FACTOR, and TIMEOUT_MARGIN frames
local TIMEOUT_FACTOR = 2 --@tune 1 4
local TIMEOUT_MARGIN = 300 --@tune 150 600

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitHealth = Spring.GetUnitHealth
local spGetGroundHeight = Spring.GetGroundHeight
local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt
local mathFloor = math.floor

function MilitaryB:Name()
	return "MilitaryB"
end

function MilitaryB:internalName()
	return "militaryb"
end

function MilitaryB:Init()
	local engineUnit = self.unit:Internal()
	self.id = engineUnit:ID() ---@type integer
	self.UNIT = self.ai.armygm.UNITS[engineUnit:Name()] ---@type table
	--a unit of the army made for a lot of scouts is a scout: its card says it once the unit is in the lab
	--(AlliesAM:PurposeOfUnit, asked when it is finished)
	self.isScout = self.ai.lotsgm:PurposeOf(self.UNIT.defId) == "scout" ---@type boolean
	--a rez (or a layer of mines, LotsGM): a support that FIGHTs among the wrecks (military_rez.lua)
	self.rez = self.ai.lotsgm:PurposeOf(self.UNIT.defId) == "rez" ---@type boolean
	self.rezX, self.rezZ, self.rezAlt = nil, 0, false ---@type number?, number, boolean its last FIGHT, or MOVE of a radar (radarBehind), nil if none
	self.rezWhy = nil ---@type string? why its last ALT (MilitaryTM:RezAlt)
	self.heals = nil ---@type table? of a rez: the MilitaryB of the line that it goes to heal (MilitaryTM:rezHeal)
	self.ready = false ---@type boolean built
	self.squad = nil ---@type table? the squad of MilitaryTM, none for a scout or a support
	self.support = false ---@type boolean it makes no squad (MilitaryTM.IsSupport)
	self.waiting = false ---@type boolean of a support: on its way to the rally point, or there
	self.rallyTimeout = 0 ---@type integer of a support: the timeout of its last MOVE to the rally point, 0 if none
	self.post = nil ---@type integer? the post of its line: a key of Toolbox (FRONT_KEY...)
	self.inLine = false ---@type boolean it was at its place in the line since it took its post (order 54)
	self.guard = false ---@type boolean of the group of raiders, for good (RaiderB)
	---@type number?, number, integer where its last MOVE to its place in the line went (nil: none), and its timeout
	self.lineX, self.lineZ, self.lineTimeout = nil, 0, 0
	---@type number?, number? its place in the row of its line, before the towers and the waits (linePlaces); old without lineX
	self.rowX, self.rowZ = nil, nil
	---@type number?, number? the place beyond the line of its last FIGHT, that the gate lets pass (TacticTM:MayCallOut)
	self.outX, self.outZ = nil, nil
	self.stepUntil = 0 ---@type integer the timeout of its step back out of the range of who hits it (order 61)
	self.why = "lab" ---@type string who gave its last order (order 88, military_over.lua)
	self.gateWhy = nil ---@type string? the why of its last order, if the gate corrected it (order 90)
	self.PARAMS = { 0, 0, 0 } ---@type number[] of its orders at a place (Order)
	self.AREA = { 0, 0, 0, 0 } ---@type number[] of its orders on an area (OrderArea)
	self.TARGET = { 0 } ---@type number[] of its orders on a unit (OrderOnUnit)
	self:SetPriority(PRIORITY)
end

-- the orders

--the frame after which an order along length elmos at speed (elmos a second) is dropped
function MilitaryB.Timeout(speed, length)
	local frames = (speed > 0 and length < math.huge) and length / speed * Toolbox.SECOND * TIMEOUT_FACTOR or 0
	return spGetGameFrame() + mathFloor(frames) + TIMEOUT_MARGIN
end

function MilitaryB:TimeoutTo(x, z, toX, toZ) --of this unit, in a straight line from x, z
	return MilitaryB.Timeout(self.UNIT.speed or 0, mathSqrt(Toolbox.DistanceSquared(x, z, toX, toZ)))
end

--one order at x, z (where the gate lets it go), dropped after the frame timeout (nil: never); why: who gives it
--(military_over.lua), nil in the air and for a scout; options: CMD.OPT_* (0 if nil). Whether the outbox took it
function MilitaryB:Order(cmdID, x, z, timeout, why, options)
	self.why = why
	self.ai.militarytm:Ordered()
	x, z = self:Gate(x, z, why)
	local PARAMS = self.PARAMS
	PARAMS[1], PARAMS[2], PARAMS[3] = x, spGetGroundHeight(x, z), z
	return self.game:GiveOrder(self.id, cmdID, PARAMS, options or 0, "1-1", timeout)
end

--one order on an area (RECLAIM: order 59), never dropped; none if the gate does not let it go there
function MilitaryB:OrderArea(cmdID, x, z, radius, why)
	self.why = why
	local _, _, may = self:Gate(x, z, why)
	if not may then
		return
	end
	self.ai.militarytm:Ordered()
	local AREA = self.AREA
	AREA[1], AREA[2], AREA[3], AREA[4] = x, spGetGroundHeight(x, z), z, radius
	self.game:GiveOrder(self.id, cmdID, AREA, 0, "1-1")
end

function MilitaryB:OrderOnUnit(cmdID, unitID, timeout) --one order on a unit (ATTACK), dropped after the frame timeout
	self.ai.militarytm:Ordered()
	self.TARGET[1] = unitID
	self.game:GiveOrder(self.id, cmdID, self.TARGET, 0, "1-1", timeout)
end

--a queue of commands (OrderQueue.Give), its points where the gate lets it go, their height put here: whether the
--outbox took it
function MilitaryB:GiveQueue(CMDS, PARAMS, OPTS, timeout)
	self.ai.militarytm:Ordered()
	for n = 1, #CMDS do
		local POINT = PARAMS[n]
		if #POINT >= 3 then
			local x, z = self:Gate(POINT[1], POINT[3], self.why)
			POINT[1], POINT[2], POINT[3] = x, spGetGroundHeight(x, z), z
		end
	end
	return OrderQueue.Give(self, CMDS, PARAMS, OPTS, timeout)
end

function MilitaryB:GiveRest() --idle: the rest of its long queue, if any (OrderQueue.GiveRest); an order only then
	local given = OrderQueue.GiveRest(self)
	if given then
		self.ai.militarytm:Ordered()
	end
	return given
end

--the gate (order 90, pandaro: out of the line only in a push): the last look before an order at x, z, whoever chose the
--place: where the unit may go (TacticTM:MayGo) and true, or the place brought back onto the line and false. "[SGO bb]
--<frame> <team> gate unit=12 def=armpw why=step state=line depth=310": corrected, so who chose the place had not asked;
--depth: how far beyond the line it was. Once, till an order passes or has another why
function MilitaryB:Gate(x, z, why)
	local toX, toZ, may = self.ai.tactictm:MayGo(self, x, z)
	local corrected = not may and tostring(why) or nil
	if DebugGM.BLACKBOX and corrected and corrected ~= self.gateWhy then
		local tactictm, depth = self.ai.tactictm, self.ai.tactictm:Ahead(x, z)
		local text = "unit=%d def=%s why=%s state=%s depth=%d"
		local line = string.format(text, self.id, self.UNIT.name, corrected, tactictm:State(), depth)
		DebugGM.BB(spGetGameFrame(), tactictm.teamId, "gate", line)
	end
	self.gateWhy = corrected
	return toX, toZ, may
end

function MilitaryB:Position() --x, z; nil if it is gone
	local x, _, z = spGetUnitPosition(self.id)
	return x, z
end

function MilitaryB:SecondsFor(distance) --the seconds to go a distance squared, in a straight line, at its speed
	local speed = self.UNIT.speed or 0
	return speed > 0 and mathSqrt(distance) / speed or math.huge
end

function MilitaryB:Health() --its health and its whole health; nil if it is gone
	local health, maxHealth = spGetUnitHealth(self.id)
	return health, maxHealth
end

-- the events of its unit

function MilitaryB:OwnerBuilt()
	if self.ready then
		return
	end
	self.ready = true
	Toolbox.Hold(self.game, self.id) --order 64: one not out of a lab of ours (given, raised) to hold position too
	local purpose = self.ai.alliesam:PurposeOfUnit(self.ai.id, self.id)
	if purpose then
		self.isScout = purpose == "scout"
	end
	for _, ROLE in ipairs(MilitaryB.ROLES) do
		if ROLE.Takes(self) then
			setmetatable(self, ROLE)
			break
		end
	end
	self:Enlist()
end

function MilitaryB:OwnerIdle() --the rest of a long queue first (OrderQueue)
	if self:GiveRest() then
		return
	end
	if self.ready then
		self:Idle()
	end
end

function MilitaryB:OwnerDamaged(attacker)
	if self.ready then
		self:Hit(attacker)
	end
end

function MilitaryB:OwnerDead()
	if self.ready then
		self.ready = false
		self.ai.militarytm:Lost(self)
		self:Discharge()
	end
end

-- what the events are for the army; a role has its own

function MilitaryB:Enlist() --it is there
	self.ai.militarytm:Add(self)
end

function MilitaryB:Discharge() --it is dead
	self.ai.militarytm:Remove(self)
end

function MilitaryB:Idle()
	self.ai.militarytm:Idle(self)
end

function MilitaryB:Hit(attacker)
	self.ai.militarytm:Damaged(self, attacker)
end

function MilitaryB:PlaceWhy() --why its place in its line (MilitaryTM:linePlace)
	local post = self.post
	return post == Toolbox.FRONT_KEY and self.ai.tactictm:armyWhy()
		or post == Toolbox.BLOCK_KEY and "reinforce"
		or "place"
end

function MilitaryB:Strays() --it is where it may not be: its MOVE again (RaiderB)
	return false
end

function MilitaryB:Place() --where it is, for the black box
	return self.ai.militarytm:placeOf(self)
end
