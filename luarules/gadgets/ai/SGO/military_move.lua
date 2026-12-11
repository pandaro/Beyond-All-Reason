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

--the squad at x, z goes to the goal of its mission (its own way first, MISSION.Go: a raid); steps and escort as fight
--if the path has no turn before the goal
function MilitaryMove.Go(tm, SQUAD, x, z)
	local MISSION = SQUAD.MISSION
	if MISSION.Go and MISSION.Go(tm, SQUAD, x, z) then
		return
	end
	local mode = MISSION.mode
	if (mode == "steps" or mode == "escort") and MilitaryMove.travel(tm, SQUAD, x, z, mode) then
		return
	end
	local GOAL = SQUAD.GOAL
	if tm:Order(SQUAD, mode == "move" and CMD.MOVE or CMD.FIGHT, GOAL.x, GOAL.z, GOAL.road) then
		SQUAD.phase = ""
	end
end

--the whole squad FIGHTs to its goal from fromX, fromZ (or strikes its target, MISSION.Strike)
function MilitaryMove.Fight(tm, SQUAD, fromX, fromZ)
	local GOAL = SQUAD.GOAL
	if SQUAD.MISSION.Strike then
		SQUAD.phase = ""
		if SQUAD.MISSION.Strike(tm, SQUAD) then
			return
		end
	end
	if tm:Order(SQUAD, CMD.FIGHT, GOAL.x, GOAL.z, distance(fromX, fromZ, GOAL.x, GOAL.z)) then
		SQUAD.phase = ""
	end
end

--along the turns of the path from x, z, as steps or as an escort; false if the path has no turn before the goal. The
--phase is the mode once the order is given
function MilitaryMove.travel(tm, SQUAD, x, z, mode)
	local GOAL, STEPS = SQUAD.GOAL, SQUAD.STEPS
	local count = tm.ai.pathgm:Path(SQUAD.mtype, tm.ai.allyId, x, z, GOAL.x, GOAL.z, STEPS, nil, true)
	if count < 2 then
		return false
	end
	SQUAD.steps, SQUAD.step = count - 1, 1
	local given ---@type boolean
	if mode == "steps" then
		given = tm:Order(SQUAD, CMD.MOVE, STEPS[1], STEPS[2], distance(x, z, STEPS[1], STEPS[2]))
	else
		SQUAD.leader = MilitaryMove.slowest(SQUAD)
		given = MilitaryMove.escort(tm, SQUAD, 1)
	end
	if given then
		SQUAD.phase = mode
	end
	return true
end

--as steps along the count waypoints already in STEPS (the last is the goal), from x, z
function MilitaryMove.Steps(tm, SQUAD, x, z, count)
	local STEPS = SQUAD.STEPS
	SQUAD.steps, SQUAD.step, SQUAD.leader = count - 1, 1, false
	if tm:Order(SQUAD, CMD.MOVE, STEPS[1], STEPS[2], distance(x, z, STEPS[1], STEPS[2])) then
		SQUAD.phase = "steps"
	end
end

--the MilitaryB of the slowest unit; of two as slow, the one with more health; with placed, of the units that have a
--position only (nil if none)
function MilitaryMove.slowest(SQUAD, placed)
	local MEMBERS = SQUAD.MEMBERS
	local best = nil ---@type table?
	for n = 1, #MEMBERS do
		local member = MEMBERS[n]
		if not placed or member:Position() then
			local UNIT, BEST = member.UNIT, best and best.UNIT
			if not BEST or UNIT.speed < BEST.speed or UNIT.speed == BEST.speed and (UNIT.hp or 0) > (BEST.hp or 0) then
				best = member
			end
		end
	end
	return best
end

--the leader goes along the turns from the step first, as MOVE in its queue (OrderQueue) with one timeout for the whole
--way; the others GUARD it. Whether the leader took its order: if not, nothing is counted and nobody guards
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
	local timeout = tm:Timeout(leader.UNIT.speed or 0, length)
	if not OrderQueue.Give(leader, CMDS, PARAMS, OPTS, timeout) then
		return false
	end
	SQUAD.timeout = timeout
	tm:CountOrder(SQUAD)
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
	return true
end

--the leader of an escort is dead: the slowest of the others that has a position leads, from the turn of the path
--closest to it; none placed, FIGHT from the centre
function MilitaryMove.newLeader(tm, SQUAD)
	local leader = MilitaryMove.slowest(SQUAD, true)
	local x, z = nil, nil ---@type number?, number?
	if leader then
		x, z = leader:Position()
	end
	if not leader or not x then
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
	if SQUAD.MISSION and SQUAD.MISSION.Join and SQUAD.MISSION.Join(tm, SQUAD, behaviour) then --its own way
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
	elseif SQUAD.phase == "wait" or SQUAD.phase == "gather" then --a raid gathers there (military_raid.lua)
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
		local toX, toZ = STEPS[2 * step + 1], STEPS[2 * step + 2]
		if tm:Order(SQUAD, CMD.MOVE, toX, toZ, distance(x, z, toX, toZ)) then
			SQUAD.step = step + 1
		end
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
