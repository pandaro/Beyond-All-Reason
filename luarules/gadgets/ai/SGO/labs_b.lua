shard_include("places_gm")
shard_include("debug_gm")
shard_include("order_queue")

--how a lab works: the rally point of the engine in front of its door, and the orders of a batch, all at once. What to
--make and when is for LabsTM, which hears of the events of the lab, and of the units it makes, from here and from the
--framework
LabsB = class(Behaviour)

local PRIORITY = 100 --of the behaviours of a lab, the one that has it
--elmos from the door: across the corridor of the cell of the lab and the one of the cell before its door, that is kept
--free (BuildingsTM), and a little into it
local RALLY_REACH = 2 * PlacesGM.CORRIDOR + 32 --@tune 32 128
local DOOR_X, DOOR_Z = PlacesGM.DOOR_X, PlacesGM.DOOR_Z

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitBuildFacing = Spring.GetUnitBuildFacing
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetGroundHeight = Spring.GetGroundHeight
local spGetGameFrame = Spring.GetGameFrame

function LabsB:Name()
	return "LabsB"
end

function LabsB:internalName()
	return "labsb"
end

function LabsB:Init()
	self.DebugEnabled = false ---@type boolean
	local engineUnit = self.unit:Internal()
	self.id = engineUnit:ID() ---@type integer
	self.UNIT = self.ai.armygm.UNITS[engineUnit:Name()] ---@type table
	self.ready = false ---@type boolean built
	--the arrays of the orders, used again: the commands of a batch are the same unit def
	self.COMMANDS = {} ---@type integer[]
	self.RALLY_PARAMS = { 0, 0, 0 } ---@type number[]
	self.WAIT_PARAMS = {} ---@type number[]
	self:SetPriority(PRIORITY)
	self.ai.labstm:Add(self)
	if not spGetUnitIsBeingBuilt(self.id) then --a lab that was there when the AI started
		self:OwnerBuilt()
	end
end

--the point in the cell before the door of the lab, where the units that it makes go
function LabsB:rally()
	local x, _, z = spGetUnitPosition(self.id)
	if not x then
		return
	end
	local facing = spGetUnitBuildFacing(self.id) or 0
	local halfX, halfZ = self.UNIT.xsize * 4, self.UNIT.zsize * 4 --the sizes are in squares of 8
	if facing % 2 == 1 then
		halfX, halfZ = halfZ, halfX
	end
	local PARAMS = self.RALLY_PARAMS
	PARAMS[1] = x + (DOOR_X[facing] or 0) * (halfX + RALLY_REACH)
	PARAMS[3] = z + (DOOR_Z[facing] or 1) * (halfZ + RALLY_REACH)
	PARAMS[2] = spGetGroundHeight(PARAMS[1], PARAMS[3])
	self.game:GiveOrder(self.id, CMD.MOVE, PARAMS, 0, "1-1")
end

--size units of defID, as one order (OrderQueue: beyond the records of a message, the rest when the lab is idle): the
--engine puts them one after the other in the queue of the lab
function LabsB:Order(defID, size)
	local COMMANDS = self.COMMANDS
	for n = size + 1, #COMMANDS do
		COMMANDS[n] = nil
	end
	for n = 1, size do
		COMMANDS[n] = -defID
	end
	OrderQueue.Give(self, COMMANDS, nil, nil, nil)
end

--the WAIT of the engine, a switch: the lab stops if it goes, goes on if it was stopped
function LabsB:Wait()
	self.game:GiveOrder(self.id, CMD.WAIT, self.WAIT_PARAMS, 0, "1-1")
end

-- the events of its unit

function LabsB:OwnerBuilt()
	if self.ready then
		return
	end
	self.ready = true ---@type boolean
	self:rally()
	self.ai.labstm:Ready(self)
end

function LabsB:OwnerDead()
	self.ai.labstm:Remove(self)
end

--idle: the queue of the lab is empty. Expected when LabsTM had nothing to ask; otherwise a problem, written and counted
function LabsB:OwnerIdle()
	if OrderQueue.GiveRest(self) then
		return
	end
	local reason = self.ai.labstm:Idle(self)
	if reason and DebugGM.LINES.idle then
		Spring.Echo(
			string.format(
				"[SGO idle] lab team=%d unit=%d name=%s frame=%d reason=%s",
				self.ai.id,
				self.id,
				self.UNIT.name,
				spGetGameFrame(),
				reason
			)
		)
	end
end
