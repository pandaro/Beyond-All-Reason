-- The order relay: the binary messages of shard_runtime/ordercodec.lua become engine orders, only when they
-- come from the host of their team and only for units of that team. Every check runs on every client.
-- Synced: no unsynced data, no timers.

local OrderCodec = VFS.Include("luarules/gadgets/ai/shard_runtime/ordercodec.lua")

local spEcho = Spring.Echo
local spGetGameFrame = Spring.GetGameFrame
local spValidUnitID = Spring.ValidUnitID
local spGetUnitTeam = Spring.GetUnitTeam
local spGiveOrderToUnit = Spring.GiveOrderToUnit
local spGiveOrderArrayToUnit = Spring.GiveOrderArrayToUnit
local spGiveOrderToUnitArray = Spring.GiveOrderToUnitArray
local spUnpackF32 = VFS.UnpackF32
local spUnpackU16 = VFS.UnpackU16
local isOrderMessage = OrderCodec.IsOrderMessage
local unpackHeader = OrderCodec.UnpackHeader
local unpackOrder = OrderCodec.UnpackOrder
local unpackGroupUnits = OrderCodec.UnpackGroupUnits

local MAX_ORDERS_PER_MESSAGE = OrderCodec.MAX_ORDERS_PER_MESSAGE
local MAX_UNITS_PER_GROUP = OrderCodec.MAX_UNITS_PER_GROUP
local GROUP_UNIT = OrderCodec.GROUP_UNIT
local MAX_MESSAGES_PER_FRAME = 2 -- per team and emission frame, never per arrival frame
local MAX_FRAME_AGE = 900 -- oldest accepted emission frame, in frames

local lastSeq = {} ---@type table<integer, number?> teamID -> last accepted seq
local lastFrame = {} ---@type table<integer, number?> teamID -> emission frame of the last accepted message
local messagesInFrame = {} -- teamID -> accepted messages with that emission frame
local relayCounter = { messages = 0, orders = 0, groups = 0, rejectedOrders = 0, rejected = {} }

-- orders of the unit being decoded; these tables are reused, only the params tables are new
local cmdArray = {} ---@type table[]
local cmdCount = 0
local cmdPool = {} ---@type table[]

-- given by Setup
local hostOf ---@type fun(teamID: integer): integer?
local admitted ---@type table<integer, true>

--- hostOf(teamID): the only playerID whose messages give orders to that team; admittedTeams: teamID -> true for
--- the AI teams that may run, from admission.lua
local function Setup(hostOfTeam, admittedTeams)
	hostOf = hostOfTeam
	admitted = admittedTeams
end

--- A new host counts its messages from 1
local function ForgetTeam(teamID)
	lastSeq[teamID] = nil
	lastFrame[teamID] = nil
end

local function Reject(reason)
	relayCounter.rejected[reason] = (relayCounter.rejected[reason] or 0) + 1
end

-- orders ----------------------------------------------------------------------------------------------------

local function AddOrder(cmdID, params, options, timeout)
	cmdCount = cmdCount + 1
	local cmd = cmdPool[cmdCount]
	if cmd == nil then
		cmd = {}
		cmdPool[cmdCount] = cmd
	end
	cmd[1] = cmdID
	cmd[2] = params
	cmd[3] = options
	cmd[4] = timeout
	cmdArray[cmdCount] = cmd
end

-- consecutive orders of one unit become one engine call
local function GiveOrders(unitID)
	if cmdCount == 1 then
		local cmd = cmdArray[1] --[[@as table]]
		spGiveOrderToUnit(unitID, cmd[1], cmd[2], cmd[3], cmd[4])
	elseif cmdCount > 1 then
		spGiveOrderArrayToUnit(unitID, cmdArray)
	end
	-- the engine reads the whole table with next(): empty it, shortening is not enough
	for i = 1, cmdCount do
		cmdArray[i] = nil
	end
	relayCounter.orders = relayCounter.orders + cmdCount
	cmdCount = 0
end

local function ReadParams(msg, paramCount, paramsPosition)
	if paramCount == 1 then
		return spUnpackF32(msg, paramsPosition)
	elseif paramCount > 1 then
		---@diagnostic disable-next-line: redundant-parameter
		local values = spUnpackF32(msg, paramsPosition, paramCount) --[[@as table]]
		values.n = nil -- the engine reads params with next() too: keep only the values
		return values
	end
	return nil
end

-- one command for the units of a group that are valid and of the team, in one engine call; the units rejected
local function GiveGroup(msg, teamID, cmdID, options, timeout, paramCount, paramsPosition, unitCount, unitsPosition)
	if unitCount > MAX_UNITS_PER_GROUP then
		return unitCount
	end
	if unitCount == 0 then
		return 0
	end
	---@diagnostic disable-next-line: redundant-parameter
	local units = spUnpackU16(msg, unitsPosition, unitCount) --[[@as integer[] ]]
	---@diagnostic disable-next-line: inject-field
	units.n = nil -- the engine reads the units with next() too
	local allowed = 0
	for i = 1, unitCount do
		local unitID = units[i] --[[@as integer]]
		if spValidUnitID(unitID) and spGetUnitTeam(unitID) == teamID then
			allowed = allowed + 1
			units[allowed] = unitID
		end
	end
	for i = allowed + 1, unitCount do
		units[i] = nil
	end
	if allowed > 0 then
		---@diagnostic disable-next-line: param-type-mismatch
		spGiveOrderToUnitArray(units, cmdID, ReadParams(msg, paramCount, paramsPosition), options, timeout)
		relayCounter.orders = relayCounter.orders + allowed
		relayCounter.groups = relayCounter.groups + 1
	end
	return unitCount - allowed
end

-- message -----------------------------------------------------------------------------------------------------

-- every check of the header, in order; the team, its orders, where they start and the emission frame, or nil when
-- rejected
local function CheckHeader(msg, playerID)
	local version, teamID, seq, frame, count, position = unpackHeader(msg)
	if version == nil then
		return Reject("size")
	end
	if version ~= OrderCodec.VERSION then
		return Reject("version")
	end
	-- playerID comes from the server: a client cannot fake it
	if hostOf(teamID) ~= playerID then
		return Reject("sender")
	end
	if not admitted[teamID] then
		return Reject("excluded")
	end
	if seq <= (lastSeq[teamID] or 0) then
		return Reject("seq")
	end
	local now = spGetGameFrame()
	if frame > now or frame < now - MAX_FRAME_AGE then
		return Reject("frame")
	end
	-- emission frames never go back, so alternating frames cannot dodge the limit per frame
	local previousFrame = lastFrame[teamID]
	if previousFrame ~= nil and frame < previousFrame then
		return Reject("frame")
	end
	-- before the limit per frame, so that a rejected message does not use up a place
	if count > MAX_ORDERS_PER_MESSAGE then
		return Reject("count")
	end
	if frame == previousFrame then
		if messagesInFrame[teamID] >= MAX_MESSAGES_PER_FRAME then
			return Reject("rate")
		end
		messagesInFrame[teamID] = messagesInFrame[teamID] + 1
	else
		lastFrame[teamID] = frame
		messagesInFrame[teamID] = 1
	end
	lastSeq[teamID] = seq
	return teamID, count, position, frame
end

-- the records of a message, each unit of an order checked once; a record cut short and the ones after it are rejected,
-- and so is a record whose timeout is not after the emission frame
local function GiveMessageOrders(msg, teamID, count, position, frame)
	local currentUnit = nil
	local unitAllowed = false
	local rejectedOrders = 0
	for i = 1, count do
		local unitID, cmdID, options, paramCount, paramsPosition, nextPosition, timeout = unpackOrder(msg, position)
		if unitID == nil then
			rejectedOrders = rejectedOrders + count - i + 1
			break
		end
		local expired = timeout ~= 0 and timeout <= frame
		-- the engine takes a timeout of 0 as a frame already past: none is nil
		if timeout == 0 then
			timeout = nil
		end
		if unitID == GROUP_UNIT then
			GiveOrders(currentUnit)
			currentUnit = nil
			local unitCount, unitsPosition, afterGroup = unpackGroupUnits(msg, nextPosition)
			if unitCount == nil then
				rejectedOrders = rejectedOrders + count - i + 1
				break
			end
			if expired then
				rejectedOrders = rejectedOrders + unitCount
			else
				rejectedOrders = rejectedOrders
					+ GiveGroup(
						msg,
						teamID,
						cmdID,
						options,
						timeout,
						paramCount,
						paramsPosition,
						unitCount,
						unitsPosition
					)
			end
			nextPosition = afterGroup
		else
			if unitID ~= currentUnit then
				GiveOrders(currentUnit)
				currentUnit = unitID
				unitAllowed = spValidUnitID(unitID) and spGetUnitTeam(unitID) == teamID
			end
			if unitAllowed and not expired then
				AddOrder(cmdID, ReadParams(msg, paramCount, paramsPosition), options, timeout)
			else
				rejectedOrders = rejectedOrders + 1
			end
		end
		position = nextPosition
	end
	GiveOrders(currentUnit)

	if rejectedOrders > 0 then
		relayCounter.rejectedOrders = relayCounter.rejectedOrders + rejectedOrders
		SendToUnsynced("shard_relay_rejected", teamID, rejectedOrders)
	end
end

--- A message with the order magic is always ours, accepted or rejected: no other gadget parses it
---@return boolean ours
local function Receive(msg, playerID)
	if not isOrderMessage(msg) then
		return false
	end
	relayCounter.messages = relayCounter.messages + 1
	local teamID, count, position, frame = CheckHeader(msg, playerID)
	if teamID ~= nil then
		GiveMessageOrders(msg, teamID, count, position, frame)
	end
	return true
end

local function WriteCounters()
	spEcho(
		"Shard relay:",
		relayCounter.messages,
		"messages,",
		relayCounter.orders,
		"orders given,",
		relayCounter.rejectedOrders,
		"orders rejected"
	)
	spEcho("Shard relay:", relayCounter.groups, "groups given")
	for reason, count in pairs(relayCounter.rejected) do
		spEcho("Shard relay: " .. count .. " messages rejected (" .. reason .. ")")
	end
end

return {
	Setup = Setup,
	ForgetTeam = ForgetTeam,
	Receive = Receive,
	WriteCounters = WriteCounters,
}
