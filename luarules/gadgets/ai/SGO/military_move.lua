--how a squad of MilitaryTM goes to the goal of its mission; the mission says the mode (T70). fight: one FIGHT to the
--whole squad; move: one MOVE to the whole squad; steps: MOVE to the whole squad from turn to turn of its path, FIGHT
--from the last turn; escort: the slowest unit goes along the turns and the others GUARD it, FIGHT to all once it is
--at the last turn. A squad that avoids a bad contact goes as steps along its own road (Steps); one that waits
--(military_route.lua) stays where it waits. Every MOVE and FIGHT has a timeout (MilitaryTM:Order); GUARD has none. An event does not order a
--squad that had an order in this turn: the turn does it (Check)
MilitaryMove = {}

local spGetGroundHeight = Spring.GetGroundHeight
local mathSqrt = math.sqrt

local function distance(x1, z1, x2, z2)
	return mathSqrt((x1 - x2) ^ 2 + (z1 - z2) ^ 2)
end

--the squad at x, z goes to the goal of its mission (its own way first, MISSION.Go); steps and escort as fight if the
--path has no turn before the goal; route as steps along a path that the blobs that shoot make dearer (a raid)
function MilitaryMove.Go(tm, SQUAD, x, z)
	local MISSION = SQUAD.MISSION
	if MISSION.Go and MISSION.Go(tm, SQUAD, x, z) then
		return
	end
	local mode = SQUAD.raidMode or MISSION.mode
	if (mode == "steps" or mode == "escort") and MilitaryMove.travel(tm, SQUAD, x, z, mode) then
		return
	elseif mode == "route" and MilitaryMove.route(tm, SQUAD, x, z) then
		return
	end
	local GOAL = SQUAD.GOAL
	SQUAD.phase = ""
	tm:Order(SQUAD, mode == "move" and CMD.MOVE or CMD.FIGHT, GOAL.x, GOAL.z, GOAL.road)
end

--the whole squad FIGHTs to its goal from fromX, fromZ (or strikes its target, MISSION.Strike)
function MilitaryMove.Fight(tm, SQUAD, fromX, fromZ)
	local GOAL = SQUAD.GOAL
	SQUAD.phase = ""
	if SQUAD.MISSION.Strike and SQUAD.MISSION.Strike(tm, SQUAD) then
		return
	end
	tm:Order(SQUAD, CMD.FIGHT, GOAL.x, GOAL.z, distance(fromX, fromZ, GOAL.x, GOAL.z))
end

--along the turns of the path from x, z (of a raid: the dearer one), as steps or as an escort; false if the path has no
--turn before the goal
function MilitaryMove.travel(tm, SQUAD, x, z, mode)
	local GOAL, STEPS = SQUAD.GOAL, SQUAD.STEPS
	local COSTS = SQUAD.MISSION.mode == "route" and tm:RaidCosts() or nil --a raid: the dearer path, whatever its way
	local count = tm.ai.pathgm:Path(SQUAD.mtype, tm.ai.allyId, x, z, GOAL.x, GOAL.z, STEPS, COSTS, true)
	if count < 2 then
		return false
	end
	SQUAD.steps, SQUAD.step, SQUAD.phase = count - 1, 1, mode
	if mode == "steps" then
		tm:Order(SQUAD, CMD.MOVE, STEPS[1], STEPS[2], distance(x, z, STEPS[1], STEPS[2]))
	else
		SQUAD.leader = MilitaryMove.slowest(SQUAD)
		MilitaryMove.escort(tm, SQUAD, 1)
	end
	return true
end

--as steps along the path to the goal that RaidCosts makes dearer (military_raid.lua); false if it has no turn before
--the goal
function MilitaryMove.route(tm, SQUAD, x, z)
	local GOAL = SQUAD.GOAL
	local COSTS = tm:RaidCosts()
	local count = tm.ai.pathgm:Path(SQUAD.mtype, tm.ai.allyId, x, z, GOAL.x, GOAL.z, SQUAD.STEPS, COSTS, true)
	if count < 2 then
		return false
	end
	MilitaryMove.Steps(tm, SQUAD, x, z, count)
	return true
end

--as steps along the count waypoints already in STEPS (the last is the goal), from x, z
function MilitaryMove.Steps(tm, SQUAD, x, z, count)
	local STEPS = SQUAD.STEPS
	SQUAD.steps, SQUAD.step, SQUAD.phase, SQUAD.leader = count - 1, 1, "steps", false
	tm:Order(SQUAD, CMD.MOVE, STEPS[1], STEPS[2], distance(x, z, STEPS[1], STEPS[2]))
end

function MilitaryMove.slowest(SQUAD) --the MilitaryB of the slowest unit; of two as slow, the one with more health
	local MEMBERS = SQUAD.MEMBERS
	local best = MEMBERS[1]
	for n = 2, #MEMBERS do
		local UNIT, BEST = MEMBERS[n].UNIT, best.UNIT
		if UNIT.speed < BEST.speed or UNIT.speed == BEST.speed and (UNIT.hp or 0) > (BEST.hp or 0) then
			best = MEMBERS[n]
		end
	end
	return best
end

--the leader goes along the turns from the step first, as MOVE in its queue with one timeout for the whole way; the
--others GUARD it
function MilitaryMove.escort(tm, SQUAD, first)
	local leader, STEPS = SQUAD.leader, SQUAD.STEPS
	SQUAD.step = first
	local CMDS, PARAMS, OPTS = tm.QUEUE_CMDS, tm.QUEUE_PARAMS, tm.QUEUE_OPTS
	local lastX, lastZ = leader:Position()
	local length, count = 0, 0 ---@type number, integer
	for k = first, SQUAD.steps do
		count = count + 1
		local x, z = STEPS[2 * k - 1], STEPS[2 * k]
		local POINT = PARAMS[count] or {}
		POINT[1], POINT[2], POINT[3] = x, spGetGroundHeight(x, z), z
		CMDS[count], PARAMS[count], OPTS[count] = CMD.MOVE, POINT, count == 1 and 0 or CMD.OPT_SHIFT
		if lastX then
			length = length + distance(lastX, lastZ, x, z)
		end
		lastX, lastZ = x, z
	end
	for k = #CMDS, count + 1, -1 do
		CMDS[k], OPTS[k] = nil, nil
	end
	SQUAD.timeout = tm:Timeout(leader.UNIT.speed or 0, length)
	tm:CountOrder(SQUAD)
	tm.game:GiveOrder(leader.id, CMDS, PARAMS, OPTS, "2-1", SQUAD.timeout)
	local IDS, MEMBERS = SQUAD.ESCORT_IDS, SQUAD.MEMBERS
	local guards = 0
	for n = 1, #MEMBERS do
		if MEMBERS[n] ~= leader then
			guards = guards + 1
			IDS[guards] = MEMBERS[n].id
		end
	end
	for n = #IDS, guards + 1, -1 do
		IDS[n] = nil
	end
	SQUAD.serial = SQUAD.serial + 1
	if guards > 0 then
		tm.GUARD_PARAMS[1] = leader.id
		tm.game:GiveOrder(IDS, CMD.GUARD, tm.GUARD_PARAMS, 0, "1-2")
	end
end

--the leader of an escort is dead: the slowest of the others leads, from the turn of the path closest to it
function MilitaryMove.newLeader(tm, SQUAD)
	local leader = MilitaryMove.slowest(SQUAD)
	local x, z = leader:Position()
	if not x then
		MilitaryMove.Fight(tm, SQUAD, SQUAD.centreX, SQUAD.centreZ)
		return
	end
	local STEPS, first, closest = SQUAD.STEPS, SQUAD.step, math.huge
	for k = 1, SQUAD.steps do
		local far = distance(x, z, STEPS[2 * k - 1], STEPS[2 * k])
		if far < closest then
			first, closest = k, far
		end
	end
	SQUAD.leader = leader
	MilitaryMove.escort(tm, SQUAD, first)
end

--a unit that comes to an active squad: what the squad does (to the step, GUARD the leader, or to the goal), with its
--own timeout
function MilitaryMove.Join(tm, SQUAD, behaviour)
	local x, z = behaviour:Position()
	if not x then
		return
	end
	local GOAL = SQUAD.GOAL
	if SQUAD.phase == "steps" then
		local stepX, stepZ = SQUAD.STEPS[2 * SQUAD.step - 1], SQUAD.STEPS[2 * SQUAD.step]
		behaviour:Order(CMD.MOVE, stepX, stepZ, tm:unitTimeout(behaviour, x, z, stepX, stepZ))
	elseif SQUAD.phase == "escort" and SQUAD.leader then
		behaviour:Guard(SQUAD.leader.id)
	elseif SQUAD.phase == "guard" then
		behaviour:Guard(GOAL.builder)
	elseif SQUAD.phase == "wait" then
		behaviour:Order(CMD.MOVE, SQUAD.waitX, SQUAD.waitZ, tm:unitTimeout(behaviour, x, z, SQUAD.waitX, SQUAD.waitZ))
	else
		local cmdID = SQUAD.MISSION.mode == "move" and CMD.MOVE or CMD.FIGHT
		behaviour:Order(cmdID, GOAL.x, GOAL.z, tm:unitTimeout(behaviour, x, z, GOAL.x, GOAL.z))
	end
end

--a unit of the squad is idle: on the way as steps or escort, the movement takes it (true). The step is reached when
--STEP_SHARE of the units are idle there (MilitaryTM:IdleAt): the next one, or FIGHT from the last; the leader of an
--escort idle at the last turn sends the squad to FIGHT
function MilitaryMove.Idle(tm, SQUAD, behaviour)
	if SQUAD.phase == "escort" then
		if behaviour == SQUAD.leader and tm:mayOrder(SQUAD) then
			MilitaryMove.checkLeader(tm, SQUAD)
		end
		return true
	elseif SQUAD.phase == "steps" then
		if tm:mayOrder(SQUAD) then
			MilitaryMove.checkStep(tm, SQUAD)
		end
		return true
	end
	return SQUAD.phase == "wait"
end

--the leader of an escort, idle since its order within REACHED of the last turn: FIGHT for all from there
function MilitaryMove.checkLeader(tm, SQUAD)
	local leader = SQUAD.leader
	local x, z = leader:Position()
	local STEPS, last = SQUAD.STEPS, SQUAD.steps
	local lastX, lastZ = STEPS[2 * last - 1], STEPS[2 * last]
	if x and leader.idleSerial == SQUAD.serial and distance(x, z, lastX, lastZ) <= MilitaryTM.REACHED then
		MilitaryMove.Fight(tm, SQUAD, lastX, lastZ)
	end
end

--at the turn, what the events could not order: an escort without a leader takes one, its leader at the last turn
--FIGHTs; steps go on from a step reached
function MilitaryMove.Check(tm, SQUAD)
	if SQUAD.phase == "escort" then
		if not SQUAD.leader then
			MilitaryMove.newLeader(tm, SQUAD)
		else
			MilitaryMove.checkLeader(tm, SQUAD)
		end
	elseif SQUAD.phase == "steps" then
		MilitaryMove.checkStep(tm, SQUAD)
	end
end

function MilitaryMove.checkStep(tm, SQUAD) --as steps: to the next turn, or FIGHT from the last, once at this one
	local STEPS, step = SQUAD.STEPS, SQUAD.step
	local x, z = STEPS[2 * step - 1], STEPS[2 * step]
	if not tm:IdleAt(SQUAD, x, z) then
		return
	end
	if step >= SQUAD.steps then
		MilitaryMove.Fight(tm, SQUAD, x, z)
	else
		SQUAD.step = step + 1
		local toX, toZ = STEPS[2 * step + 1], STEPS[2 * step + 2]
		tm:Order(SQUAD, CMD.MOVE, toX, toZ, distance(x, z, toX, toZ))
	end
end

--a unit of the squad is dead (out of it already): a new leader, or the step checked, now or at the turn
function MilitaryMove.Dead(tm, SQUAD, behaviour)
	if behaviour == SQUAD.leader then
		SQUAD.leader = false
	end
	if tm:mayOrder(SQUAD) then
		MilitaryMove.Check(tm, SQUAD)
	end
end
