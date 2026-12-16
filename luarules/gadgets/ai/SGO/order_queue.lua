--a queue of commands to one unit ("2-1" of game:GiveOrder) travels in one message of the outbox, and a message holds at
--most ORDER_RECORDS records: a longer queue is dropped whole. OrderQueue.Give sends the first ORDER_RECORDS commands of
--a queue and keeps the rest in the behaviour of the unit; OrderQueue.GiveRest sends the next part when the unit is idle
--where the part ends. The rest is not thinned out: a path with fewer turns cuts the corners around the obstacles.
--Every "2-1" of SGO goes through Give, and every behaviour that has one asks GiveRest first when its unit is idle.
--The rest is dropped by a new queue, past the timeout of the queue, or when the unit is idle away from the end of the
--part (another order took it elsewhere)
shard_include("debug_gm")

OrderQueue = {}

--the records of a message of the outbox. The framework gives an AI no constant for it: the comment of game:GiveOrder
--(shard_runtime/spring_lua/game.lua) says it, and the number is MAX_ORDERS_PER_MESSAGE of shard_runtime/ordercodec.lua
local ORDER_RECORDS = 20
OrderQueue.ORDER_RECORDS = ORDER_RECORDS

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight

--an order that the outbox refused (game:GiveOrder false): the outbox writes the reason in its warning, just before.
--who: "squad" or the name of a behaviour, id: of the squad or of the unit, cmdID: the first command, count: commands
function OrderQueue.Refused(ai, who, id, cmdID, count)
	if DebugGM.LINES.order then
		Spring.Echo(
			string.format(
				"[SGO order] refused team=%d frame=%d who=%s id=%d cmd=%s commands=%d why=outbox (its warning)",
				ai.id,
				spGetGameFrame(),
				who,
				id,
				tostring(cmdID),
				count
			)
		)
	end
end

--the commands of the queue in the behaviour, kept: the tables of the caller are used again for other units
local function keep(REST, CMDS, PARAMS, OPTS, count)
	local KEPT_PARAMS = REST.PARAMS
	for k = 1, count do
		REST.CMDS[k], REST.OPTS[k] = CMDS[k], OPTS and OPTS[k] or false
		local FROM = PARAMS and PARAMS[k]
		if FROM then
			local POINT = KEPT_PARAMS[k] or {}
			POINT[1], POINT[2], POINT[3] = FROM[1], FROM[2], FROM[3]
			KEPT_PARAMS[k] = POINT
		else
			KEPT_PARAMS[k] = false
		end
	end
	REST.hasParams, REST.hasOpts = PARAMS ~= nil, OPTS ~= nil
end

--the end of the part, from the last command of it with a place: x, z; nil if none has a place (the lots of a lab)
local function partEnd(REST, last)
	for k = last, REST.next, -1 do
		local POINT = REST.PARAMS[k]
		if POINT and POINT[3] then
			return POINT[1], POINT[3]
		end
	end
	return nil, nil
end

--the next part of the queue kept, at most ORDER_RECORDS commands; whether the outbox took it. The rest is over when
--the last part is sent or refused
local function giveNext(behaviour, REST)
	local first = REST.next
	local last = math.min(REST.count, first + ORDER_RECORDS - 1)
	local CMDS, PARAMS, OPTS = REST.PART_CMDS, REST.PART_PARAMS, REST.PART_OPTS
	local size = last - first + 1
	for k = 1, size do
		CMDS[k], PARAMS[k], OPTS[k] = REST.CMDS[first + k - 1], REST.PARAMS[first + k - 1], REST.OPTS[first + k - 1]
		if PARAMS[k] == false then
			PARAMS[k] = nil
		end
		if OPTS[k] == false then
			OPTS[k] = nil
		end
	end
	for k = #CMDS, size + 1, -1 do
		CMDS[k], PARAMS[k], OPTS[k] = nil, nil, nil
	end
	local given = behaviour.game:GiveOrder(
		behaviour.id,
		CMDS,
		REST.hasParams and PARAMS or nil,
		REST.hasOpts and OPTS or nil,
		"2-1",
		REST.timeout
	)
	REST.endX, REST.endZ = partEnd(REST, last)
	REST.next = last + 1
	if not given then
		OrderQueue.Refused(behaviour.ai, behaviour:Name(), behaviour.id, CMDS[1], size)
	end
	if not given or REST.next > REST.count then
		REST.count = 0
	end
	return given
end

--CMDS, PARAMS and OPTS as the "2-1" of game:GiveOrder (PARAMS and OPTS may be nil), to the unit of behaviour, with one
--timeout for all; a queue longer than ORDER_RECORDS goes in parts, the next at GiveRest. Whether the outbox took the
--first part; a new queue drops the rest of the old one
function OrderQueue.Give(behaviour, CMDS, PARAMS, OPTS, timeout)
	local REST = behaviour.REST_QUEUE
	if REST then
		REST.count = 0
	end
	local count = #CMDS
	if count <= ORDER_RECORDS then
		local given = behaviour.game:GiveOrder(behaviour.id, CMDS, PARAMS, OPTS, "2-1", timeout)
		if not given then
			OrderQueue.Refused(behaviour.ai, behaviour:Name(), behaviour.id, CMDS[1], count)
		end
		return given
	end
	if not REST then
		REST = { CMDS = {}, PARAMS = {}, OPTS = {}, PART_CMDS = {}, PART_PARAMS = {}, PART_OPTS = {} }
		behaviour.REST_QUEUE = REST
	end
	keep(REST, CMDS, PARAMS, OPTS, count)
	REST.count, REST.next, REST.timeout = count, 1, timeout
	return giveNext(behaviour, REST)
end

--the unit of behaviour is idle: if a rest of its queue is waiting and the unit is where the last part ends (within a
--cell of the grid), its next part; true if a part went, and the idle is not news for anyone else
function OrderQueue.GiveRest(behaviour)
	local REST = behaviour.REST_QUEUE
	if not REST or REST.count == 0 then
		return false
	end
	if REST.timeout and spGetGameFrame() >= REST.timeout then
		REST.count = 0
		return false
	end
	if REST.endX then
		local x, _, z = spGetUnitPosition(behaviour.id)
		local reach = behaviour.ai.gridgm.gridSize
		if not x or (x - REST.endX) ^ 2 + (z - REST.endZ) ^ 2 > reach * reach then
			REST.count = 0
			return false
		end
	end
	return giveNext(behaviour, REST)
end

--the rest of the queue still waiting: commands not given yet (0 if none)
function OrderQueue.Waiting(behaviour)
	local REST = behaviour.REST_QUEUE
	return REST and REST.count > 0 and REST.count - REST.next + 1 or 0
end

--the repair of an area (order 52): CMD.REPAIR at x, z with radius, with ALT, so that it does not end when nothing there
--is damaged (the engine ends an area repair without ALT); with move, a MOVE to x, z first (an area repair with nothing
--to repair does not walk there). Its tables kept in the behaviour. Whether the outbox took it
function OrderQueue.RepairArea(behaviour, x, z, radius, move)
	local ORDER = behaviour.REPAIR_ORDER
	if not ORDER then
		ORDER = { CMDS = { CMD.MOVE, CMD.REPAIR }, MOVE = { 0, 0, 0 }, AREA = { 0, 0, 0, 0 } }
		ORDER.PARAMS, ORDER.OPTS = { ORDER.MOVE, ORDER.AREA }, { 0, CMD.OPT_SHIFT + CMD.OPT_ALT }
		behaviour.REPAIR_ORDER = ORDER
	end
	local y = spGetGroundHeight(x, z)
	local AREA, MOVE = ORDER.AREA, ORDER.MOVE
	AREA[1], AREA[2], AREA[3], AREA[4] = x, y, z, radius
	if move then
		MOVE[1], MOVE[2], MOVE[3] = x, y, z
		return OrderQueue.Give(behaviour, ORDER.CMDS, ORDER.PARAMS, ORDER.OPTS, nil)
	end
	return behaviour.game:GiveOrder(behaviour.id, CMD.REPAIR, AREA, CMD.OPT_ALT, "1-1")
end
