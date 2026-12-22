--how a squad of SquadsTM goes to the goal of its mission; the mission says the mode (T70), and may have a way of its
--own (MISSION.Go, Join, Strike, Rally: they get MilitaryTM; Rally makes the last turn of an escort its rally point, and
--a Strike that waits there puts the phase rally, looked at again at every turn). fight: one FIGHT to the
--whole squad; move: one MOVE to the whole squad; steps: MOVE to the whole squad from turn to turn of its path, FIGHT
--from the last turn; escort: the slowest unit goes along the turns and the others GUARD it, FIGHT to all once it is
--at the last turn. A squad that avoids a bad contact goes as steps along its own road (Steps); one that waits
--(military_route.lua) stays where it waits. Every MOVE and FIGHT has a timeout (SquadsTM:Order); GUARD has none. An event does not order a
--squad that had an order in this turn: the turn does it (Check)
MilitaryMove = {}

local spGetGroundHeight = Spring.GetGroundHeight

local distance = Toolbox.Distance

--the squad at x, z goes to the goal of its mission (its own way first, MISSION.Go: a raid); steps and escort as fight
--if the path has no turn before the goal
function MilitaryMove.Go(squads, SQUAD, x, z)
	local MISSION = SQUAD.MISSION
	if MISSION.Go and MISSION.Go(squads.ai.militarytm, SQUAD, x, z) then
		return
	end
	local mode = MISSION.mode
	if (mode == "steps" or mode == "escort") and MilitaryMove.travel(squads, SQUAD, x, z, mode) then
		return
	end
	local GOAL = SQUAD.GOAL
	if squads:Order(SQUAD, mode == "move" and CMD.MOVE or CMD.FIGHT, GOAL.x, GOAL.z, GOAL.road) then
		SQUAD.phase = ""
	end
end

--the whole squad FIGHTs to its goal from fromX, fromZ (or strikes its target, MISSION.Strike)
function MilitaryMove.Fight(squads, SQUAD, fromX, fromZ)
	local GOAL = SQUAD.GOAL
	if SQUAD.MISSION.Strike then
		SQUAD.phase = ""
		if SQUAD.MISSION.Strike(squads.ai.militarytm, SQUAD) then
			return
		end
	end
	if squads:Order(SQUAD, CMD.FIGHT, GOAL.x, GOAL.z, distance(fromX, fromZ, GOAL.x, GOAL.z)) then
		SQUAD.phase = ""
	end
end

--along the turns of the path from x, z, as steps or as an escort; false if the path has no turn before the goal. The
--phase is the mode once the order is given
function MilitaryMove.travel(squads, SQUAD, x, z, mode)
	local GOAL, STEPS = SQUAD.GOAL, SQUAD.STEPS
	local count = squads.ai.pathgm:Path(SQUAD.mtype, squads.ai.allyId, x, z, GOAL.x, GOAL.z, STEPS, nil, true)
	if mode == "escort" and SQUAD.MISSION.Rally then
		count = SQUAD.MISSION.Rally(squads.ai.militarytm, SQUAD, x, z, count)
	end
	if count < 2 then
		return false
	end
	SQUAD.steps, SQUAD.step = count - 1, 1
	local given ---@type boolean
	if mode == "steps" then
		given = squads:Order(SQUAD, CMD.MOVE, STEPS[1], STEPS[2], distance(x, z, STEPS[1], STEPS[2]))
	else
		SQUAD.leader = MilitaryMove.slowest(SQUAD)
		given = MilitaryMove.escort(squads, SQUAD, 1)
	end
	if given then
		SQUAD.phase = mode
	end
	return true
end

--as steps along the count waypoints already in STEPS (the last is the goal), from x, z
function MilitaryMove.Steps(squads, SQUAD, x, z, count)
	local STEPS = SQUAD.STEPS
	SQUAD.steps, SQUAD.step, SQUAD.leader = count - 1, 1, false
	if squads:Order(SQUAD, CMD.MOVE, STEPS[1], STEPS[2], distance(x, z, STEPS[1], STEPS[2])) then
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
function MilitaryMove.escort(squads, SQUAD, first)
	local leader, STEPS = SQUAD.leader, SQUAD.STEPS
	SQUAD.step = first
	local CMDS, PARAMS, OPTS = squads.QUEUE_CMDS, squads.QUEUE_PARAMS, squads.QUEUE_OPTS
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
	local timeout = squads:Timeout(leader.UNIT.speed or 0, length)
	if not squads:UnitQueue(leader, CMDS, PARAMS, OPTS, timeout) then
		return false
	end
	SQUAD.timeout = timeout
	squads:CountOrder(SQUAD)
	local IDS, MEMBERS = SQUAD.ESCORT_IDS, SQUAD.MEMBERS
	local guards = 0
	for n = 1, #MEMBERS do
		if MEMBERS[n] ~= leader then
			guards = guards + 1
			IDS[guards] = MEMBERS[n].id
		end
	end
	Toolbox.ClearTail(IDS, guards)
	SQUAD.serial = SQUAD.serial + 1
	if guards > 0 then
		squads:OnUnit(IDS, CMD.GUARD, leader.id)
	end
	return true
end

--the leader of an escort is dead: the slowest of the others that has a position leads, from the turn of the path
--closest to it; none placed, FIGHT from the centre
function MilitaryMove.newLeader(squads, SQUAD)
	local leader = MilitaryMove.slowest(SQUAD, true)
	local x, z = nil, nil ---@type number?, number?
	if leader then
		x, z = leader:Position()
	end
	if not leader or not x then
		MilitaryMove.Fight(squads, SQUAD, SQUAD.centreX, SQUAD.centreZ)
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
	MilitaryMove.escort(squads, SQUAD, first)
end

--a unit that comes to an active squad: what the squad does (to the step, GUARD the leader, or to the goal), with its
--own timeout
function MilitaryMove.Join(squads, SQUAD, behaviour)
	local x, z = behaviour:Position()
	if not x then
		return
	end
	if SQUAD.MISSION and SQUAD.MISSION.Join and SQUAD.MISSION.Join(squads.ai.militarytm, SQUAD, behaviour) then --its own way
		return
	end
	local GOAL, why = SQUAD.GOAL, SQUAD.MISSION and SQUAD.MISSION.name or "rally"
	if SQUAD.phase == "steps" then
		local stepX, stepZ = SQUAD.STEPS[2 * SQUAD.step - 1], SQUAD.STEPS[2 * SQUAD.step]
		behaviour:Order(CMD.MOVE, stepX, stepZ, squads:unitTimeout(behaviour, x, z, stepX, stepZ), why)
	elseif SQUAD.phase == "escort" and SQUAD.leader then
		behaviour:Guard(SQUAD.leader.id, why)
	elseif SQUAD.phase == "guard" then
		behaviour:Guard(GOAL.builder, why)
	elseif SQUAD.phase == "wait" or SQUAD.phase == "gather" or SQUAD.phase == "rally" then --a raid gathers there (military_raid.lua), an attack rallies (military_arc.lua)
		behaviour:Order(
			CMD.MOVE,
			SQUAD.waitX,
			SQUAD.waitZ,
			squads:unitTimeout(behaviour, x, z, SQUAD.waitX, SQUAD.waitZ),
			why
		)
	else
		local cmdID = SQUAD.MISSION.mode == "move" and CMD.MOVE or CMD.FIGHT
		behaviour:Order(cmdID, GOAL.x, GOAL.z, squads:unitTimeout(behaviour, x, z, GOAL.x, GOAL.z), why)
	end
end

--a unit of the squad is idle: on the way as steps or escort, the movement takes it (true). The step is reached when
--STEP_SHARE of the units are idle there (SquadsTM:IdleAt): the next one, or FIGHT from the last; the leader of an
--escort idle at the last turn sends the squad to FIGHT
function MilitaryMove.Idle(squads, SQUAD, behaviour)
	if SQUAD.phase == "escort" then
		if behaviour == SQUAD.leader and squads:mayOrder(SQUAD) then
			MilitaryMove.checkLeader(squads, SQUAD)
		end
		return true
	elseif SQUAD.phase == "steps" then
		if squads:mayOrder(SQUAD) then
			MilitaryMove.checkStep(squads, SQUAD)
		end
		return true
	end
	return SQUAD.phase == "wait" or SQUAD.phase == "rally"
end

--the leader of an escort, idle since its order within REACHED of the last turn: FIGHT for all from there
function MilitaryMove.checkLeader(squads, SQUAD)
	local leader = SQUAD.leader
	local x, z = leader:Position()
	local STEPS, last = SQUAD.STEPS, SQUAD.steps
	local lastX, lastZ = STEPS[2 * last - 1], STEPS[2 * last]
	if x and leader.idleSerial == SQUAD.serial and distance(x, z, lastX, lastZ) <= MilitaryTM.REACHED then
		MilitaryMove.Fight(squads, SQUAD, lastX, lastZ)
	end
end

--at the turn, what the events could not order: an escort without a leader takes one, its leader at the last turn
--FIGHTs; steps go on from a step reached
function MilitaryMove.Check(squads, SQUAD)
	if SQUAD.phase == "escort" then
		if not SQUAD.leader then
			MilitaryMove.newLeader(squads, SQUAD)
		else
			MilitaryMove.checkLeader(squads, SQUAD)
		end
	elseif SQUAD.phase == "steps" then
		MilitaryMove.checkStep(squads, SQUAD)
	elseif SQUAD.phase == "rally" then --the rally of the strike (MISSION.Strike) looked at again
		MilitaryMove.Fight(squads, SQUAD, SQUAD.centreX, SQUAD.centreZ)
	end
end

function MilitaryMove.checkStep(squads, SQUAD) --as steps: to the next turn, or FIGHT from the last, once at this one
	local STEPS, step = SQUAD.STEPS, SQUAD.step
	local x, z = STEPS[2 * step - 1], STEPS[2 * step]
	if not squads:IdleAt(SQUAD, x, z) then
		return
	end
	if step >= SQUAD.steps then
		MilitaryMove.Fight(squads, SQUAD, x, z)
	else
		local toX, toZ = STEPS[2 * step + 1], STEPS[2 * step + 2]
		if squads:Order(SQUAD, CMD.MOVE, toX, toZ, distance(x, z, toX, toZ)) then
			SQUAD.step = step + 1
		end
	end
end

--a unit of the squad is dead (out of it already): a new leader, or the step checked, now or at the turn
function MilitaryMove.Dead(squads, SQUAD, behaviour)
	if behaviour == SQUAD.leader then
		SQUAD.leader = false
	end
	if squads:mayOrder(SQUAD) then
		MilitaryMove.Check(squads, SQUAD)
	end
end
