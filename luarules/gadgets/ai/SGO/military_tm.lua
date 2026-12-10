shard_include("toolbox")
shard_include("debug_gm")

--what the units that fight do, simply and cheaply: no micro, no paths of its own, one order for a whole group. The
--units of a movement network (mtype) are a group, gathered at the rally point of the lab. TacticTM says what a group
--does: it defends the point of ours with the most threat, or attacks the enemy blob that it beats most easily, or holds
--its hold point (one with a tower of ours, or the base), as FIGHT; it goes back to the rally point if the threat around it grows too much.
--The scouts go each to the cell seen the longest time ago
MilitaryTM = class(Module)

--TEMPORARY: the numbers of the choice of a goal. Force and threat are in metal, as ThreatAM counts
local DEFEND_THREAT = 150 --threat at a point of ours over which the group goes to defend it
local ATTACK_RATIO = 0.7 --threat of a blob over the force of the group under which the group attacks it
local RETREAT_RATIO = 1.5 --threat around the group or its goal over its force over which it goes back
local RATIO_TIE = 0.1 --blobs whose ratio is this near to the best one are told apart by the road
local ROAD_CHOICES = 3 --the closest of them in a straight line whose road is measured
local REACHED = 350 --elmos from its goal (or from the rally point, in a retreat) where a group has arrived
local GOAL_FRAMES = 5400 --frames after which a goal, or a retreat, is given up and chosen again
local KINDS = { "STATIC", "G" } --the blobs of BlobsAM that are goals of an attack
local SCOUT_REACH = 150 --elmos from its cell where a scout has arrived
local SCOUT_FRAMES = 2700 --frames after which a scout that has not arrived chooses a cell again
local STATS_FRAMES = 1800 --frames between two summaries of STATS
--TEMPORARY: a trial of how a group goes to the goal of an attack (defend and hold are one FIGHT). The i-th team of SGO
--of the match, by team id, moves as MOVE_MODES[((i - 1) % 3) + 1]: fight, one FIGHT to the whole group; steps, MOVE to
--the whole group from turn to turn of its path, FIGHT from the last turn; escort, the slowest unit goes along the turns
--and the others GUARD it, FIGHT to all once it is at the last turn
local MOVE_MODES = { "fight", "steps", "escort" }
local STEP_SHARE = 0.8 --share of the units of a group idle within REACHED of its step, or goal, that reaches it
local DRAW_FRAMES = 30 --frames between two drawings, while they are on
--lines "[SGO attack]" at every goal and retreat, "[SGO move]" at the end of the way to an attack, and a summary of
--both every STATS_FRAMES: set it to true, the lines are in infolog.txt
local STATS = false ---@type boolean

local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitPosition = Spring.GetUnitPosition
local spGetTeamStatsHistory = Spring.GetTeamStatsHistory
local spGetTeamList = Spring.GetTeamList
local spGetTeamLuaAI = Spring.GetTeamLuaAI
local mathSqrt = math.sqrt

function MilitaryTM:Name()
	return "MilitaryTM"
end

function MilitaryTM:internalName()
	return "militarytm"
end

function MilitaryTM:Scope()
	return "team"
end

function MilitaryTM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("MilitaryTM START")
	self.teamId = self.ai.id ---@type integer
	self.GROUPS = {} ---@type table<string, table> mtype -> its group
	self.GROUP_LIST = {} ---@type table[] the same in a row
	self.SCOUTS = {} ---@type table[] the MilitaryB of the scouts
	self.CLAIMED = {} ---@type table<integer, integer> cell -> the scout that goes there
	self.PARAMS = { 0, 0, 0 } ---@type number[] of the orders of a group
	self.PATH = {} ---@type number[] what PathGM:Path gives
	---@type number[], table[], string[] the blobs as good as the best one, how far they are, and their kinds
	self.TIED, self.TIED_BLOBS, self.TIED_KINDS = {}, {}, {}
	self.nextStats = STATS_FRAMES ---@type integer
	---@type table<string, number>
	self.counts = { attacks = 0, defends = 0, holds = 0, retreats = 0, lost = 0, scouted = 0 }
	self.moveMode = self:chooseMoveMode() ---@type string of MOVE_MODES
	self.GUARD_PARAMS = { 0 } ---@type number[] the leader of an escort
	---@type integer[], table[], integer[] the queue of the leader of an escort: commands, params, options
	self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS = {}, {}, {}
	---@type table<string, number>
	self.trips = { count = 0, arrived = 0, firstDeaths = 0, leaderFirst = 0 }
	Spring.Echo(string.format("[SGO move] team=%d mode=%s", self.teamId, self.moveMode))
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.nextDraw = 0 ---@type integer
	self.DRAW_FROM, self.DRAW_TO = { x = 0, z = 0 }, { x = 0, z = 0 } ---@type table, table
	self:EchoDebug("MilitaryTM STOP")
end

--TEMPORARY: the mode of this team, by its place among the teams of SGO of the match; fight without teams (the specs)
function MilitaryTM:chooseMoveMode()
	if not spGetTeamList or not spGetTeamLuaAI then
		return MOVE_MODES[1]
	end
	local i = 0
	for _, team in ipairs(spGetTeamList() or {}) do
		if spGetTeamLuaAI(team) == "SGO" then
			i = i + 1
			if team == self.teamId then
				return MOVE_MODES[((i - 1) % #MOVE_MODES) + 1]
			end
		end
	end
	return MOVE_MODES[1]
end

-- the units: MilitaryB tells when one is there, when it is idle and when it dies

function MilitaryTM:newGroup(mtype, UNIT)
	local GROUP = {
		mtype = mtype,
		UNIT = UNIT, --one of its units: where it is and what it risks
		MEMBERS = {}, --the MilitaryB
		IDS = {}, --their unit IDs, for the orders
		dirty = false, --IDS are not the ones of MEMBERS
		force = 0, --metal of its units
		rallyX = 0,
		rallyZ = 0,
		centreX = 0,
		centreZ = 0,
		goal = false, --it goes to GOAL, or holds
		--kind attack, defend or hold; of an attack, the blob, its kind and the cell of the goal
		GOAL = { kind = "", x = 0, z = 0, blobId = 0, blobKind = "", cell = 0, POINT = false, frame = 0 },
		retreating = false,
		retreatFrame = 0,
		--on the way to an attack: "steps" or "escort" while it goes along the turns of its path, "" once it fights
		phase = "",
		STEPS = {}, --the turns of the path, x and z; the last one is the goal
		steps = 0, --the turns before the goal
		step = 0, --the one it goes to
		leader = false, --the MilitaryB that the others guard, in an escort
		ESCORT_IDS = {}, --the unit IDs but the leader's
		serial = 0, --of the last order to the whole group: its units idle since then have it
		--the measures of the way to an attack, for STATS
		TRIP = {
			on = false,
			frame = 0,
			units = 0,
			length = 0,
			first = -1,
			most = -1,
			spread = 0,
			lost = 0,
			firstDead = false,
			leaderFirst = false,
			gapSum = 0,
			gaps = 0,
			gapMax = 0,
		},
		who = "army:" .. mtype, --for the lines of TacticTM
	}
	self.GROUPS[mtype] = GROUP
	self.GROUP_LIST[#self.GROUP_LIST + 1] = GROUP
	return GROUP
end

function MilitaryTM:Add(behaviour) --a unit that fights is there (a lab made it)
	if behaviour.isScout then
		self.SCOUTS[#self.SCOUTS + 1] = behaviour
		return
	end
	local UNIT = behaviour.UNIT
	local GROUP = self.GROUPS[UNIT.mtype] or self:newGroup(UNIT.mtype, UNIT)
	local MEMBERS = GROUP.MEMBERS
	local x, z = behaviour:Position()
	if #MEMBERS == 0 and x then --it is in front of the door of its lab
		GROUP.rallyX, GROUP.rallyZ = x, z
	end
	MEMBERS[#MEMBERS + 1] = behaviour
	behaviour.group = GROUP
	GROUP.force = GROUP.force + UNIT.metalCost
	GROUP.dirty = true
	if not x then
		return
	end
	if GROUP.goal and not GROUP.retreating then --it joins the group where it is
		self:join(GROUP, behaviour)
	elseif self:distanceSquared(x, z, GROUP.rallyX, GROUP.rallyZ) > REACHED * REACHED then --from another lab
		behaviour:Order(CMD.MOVE, GROUP.rallyX, GROUP.rallyZ)
	end
end

function MilitaryTM:Remove(behaviour) --a unit that fights is dead
	self.counts.lost = self.counts.lost + 1
	if behaviour.isScout then
		self:release(behaviour)
		local SCOUTS = self.SCOUTS
		for n = 1, #SCOUTS do
			if SCOUTS[n] == behaviour then
				SCOUTS[n] = SCOUTS[#SCOUTS]
				SCOUTS[#SCOUTS] = nil
				break
			end
		end
		return
	end
	local GROUP = behaviour.group
	if not GROUP then
		return
	end
	behaviour.group = nil
	local MEMBERS = GROUP.MEMBERS
	for n = 1, #MEMBERS do
		if MEMBERS[n] == behaviour then
			MEMBERS[n] = MEMBERS[#MEMBERS]
			MEMBERS[#MEMBERS] = nil
			break
		end
	end
	GROUP.force = GROUP.force - behaviour.UNIT.metalCost
	GROUP.dirty = true
	local TRIP = GROUP.TRIP
	if TRIP.on then
		TRIP.lost = TRIP.lost + 1
		if not TRIP.firstDead then
			TRIP.firstDead, TRIP.leaderFirst = true, behaviour == GROUP.leader
		end
	end
	if #MEMBERS == 0 then
		self:endTrip(GROUP, spGetGameFrame())
		GROUP.force, GROUP.goal, GROUP.retreating, GROUP.phase, GROUP.leader = 0, false, false, "", false
		self.ai.tactictm:Release(GROUP)
	elseif behaviour == GROUP.leader then
		GROUP.leader = false
		if GROUP.phase == "escort" then
			self:newLeader(GROUP)
		end
	elseif GROUP.phase == "steps" then
		self:checkReached(GROUP)
	end
end

--a unit of a group has nothing more to do: the group has reached its step, or its goal, when STEP_SHARE of its units
--are idle there; the leader of an escort at the last turn sends the group to FIGHT
function MilitaryTM:Idle(behaviour)
	local GROUP = behaviour.group
	if not GROUP or not GROUP.goal or GROUP.retreating then
		return
	end
	behaviour.idleSerial = GROUP.serial
	if GROUP.phase == "escort" then
		if behaviour == GROUP.leader then
			local x, z = behaviour:Position()
			local STEPS, last = GROUP.STEPS, GROUP.steps
			if x and self:distanceSquared(x, z, STEPS[2 * last - 1], STEPS[2 * last]) <= REACHED * REACHED then
				self:fight(GROUP)
			end
		end
		return
	end
	self:checkReached(GROUP)
end

--the step, or the goal (not of a hold), is reached when STEP_SHARE of the units are idle within REACHED of it since the
--last order to the group: the group goes to the next step, or FIGHTs from the last one, or chooses again at the goal
function MilitaryTM:checkReached(GROUP)
	local GOAL = GROUP.GOAL
	local x, z = GOAL.x, GOAL.z
	if GROUP.phase == "steps" then
		x, z = GROUP.STEPS[2 * GROUP.step - 1], GROUP.STEPS[2 * GROUP.step]
	elseif GOAL.kind == "hold" or GROUP.phase ~= "" then
		return
	end
	local MEMBERS, serial, idle = GROUP.MEMBERS, GROUP.serial, 0
	for n = 1, #MEMBERS do
		local behaviour = MEMBERS[n]
		if behaviour.idleSerial == serial then
			local unitX, unitZ = behaviour:Position()
			if unitX and self:distanceSquared(unitX, unitZ, x, z) <= REACHED * REACHED then
				idle = idle + 1
			end
		end
	end
	if #MEMBERS == 0 or idle < STEP_SHARE * #MEMBERS then
		return
	end
	if GROUP.phase ~= "steps" then
		self:dropGoal(GROUP, spGetGameFrame())
	elseif GROUP.step >= GROUP.steps then
		self:fight(GROUP)
	else
		GROUP.step = GROUP.step + 1
		self:order(GROUP, CMD.MOVE, GROUP.STEPS[2 * GROUP.step - 1], GROUP.STEPS[2 * GROUP.step])
	end
end

-- what TacticTM asks

function MilitaryTM:Force(GROUP) --the metal of the units of the group; of the strongest group without one
	if GROUP then
		return GROUP.force
	end
	local most = 0
	for _, OTHER in ipairs(self.GROUP_LIST) do
		most = math.max(most, OTHER.force)
	end
	return most
end

--the lowest risk (blobRisk) over the force of the group of the enemy blobs that it reaches from where its first unit
--is; of all the groups without one. Huge if none
function MilitaryTM:BestRatio(GROUP)
	if not GROUP then
		local best = math.huge
		for _, OTHER in ipairs(self.GROUP_LIST) do
			best = math.min(best, self:BestRatio(OTHER))
		end
		return best
	end
	local anchor = GROUP.MEMBERS[1]
	local x, z = nil, nil ---@type number?, number?
	if anchor then
		x, z = anchor:Position()
	end
	if not x or GROUP.force <= 0 then
		return math.huge
	end
	local mapgm, blobsam = self.ai.mapgm, self.ai.blobsam ---@type table, table
	local layer = self:layerAt(GROUP, x, z)
	local best = math.huge
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local ratio = self:blobRisk(GROUP, BLOB, layer) / GROUP.force
			if ratio < best and mapgm:Reachable(GROUP.mtype, x, z, BLOB.POS.x, BLOB.POS.z) then
				best = ratio
			end
		end
	end
	return best
end

--x, z where the army holds: of the points with a tower of ours on the ground (StaticTM:Held), the one with the most
--threat seen (of two as much, the one more on the frontier); else the middle of the base. nil without a base
function MilitaryTM:HoldPoint()
	local HELD, count, x, z = self.ai.statictm:Held()
	local threat, position = -1, -1 ---@type number, number
	for n = 1, count do
		local POINT = HELD[n] --[[@as table]]
		if POINT.threat > threat or POINT.threat == threat and POINT.position > position then
			x, z, threat, position = POINT.x, POINT.z, POINT.threat, POINT.position
		end
	end
	return x, z
end

--the group takes the intent of TacticTM (its mode: attack, defend, hold) if it finds a goal for it: true if so
function MilitaryTM:Accept(INTENT, GROUP)
	local x, z = GROUP.MEMBERS[1]:Position()
	if not x then
		return false
	end
	local GOAL, counts = GROUP.GOAL, self.counts
	local threat, road = 0, 0 ---@type number, number
	if INTENT.mode == "defend" then
		if not self:chooseDefence(GROUP, x, z, GOAL) then
			return false
		end
		threat = GOAL.POINT.threat
		counts.defends = counts.defends + 1
	elseif INTENT.mode == "attack" then
		local attack
		attack, threat, road = self:chooseAttack(GROUP, x, z, GOAL)
		if not attack then
			return false
		end
		counts.attacks = counts.attacks + 1
	else
		local holdX, holdZ = self:HoldPoint()
		if not holdX then
			return false
		end
		GOAL.kind, GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT = "hold", holdX, holdZ, 0, false
		counts.holds = counts.holds + 1
	end
	local frame = spGetGameFrame()
	GOAL.frame, GROUP.goal = frame, true
	if GOAL.kind ~= "attack" or self.moveMode == "fight" or not self:travel(GROUP, x, z) then
		self:fight(GROUP)
	end
	if STATS then
		self:goalLine(GROUP, frame, threat, road)
		if GOAL.kind == "attack" then
			self:startTrip(GROUP, frame, road)
		end
	end
	return true
end

function MilitaryTM:distanceSquared(x1, z1, x2, z2)
	local dx, dz = x1 - x2, z1 - z2
	return dx * dx + dz * dz
end

-- the turn

function MilitaryTM:Update()
	local frame = spGetGameFrame()
	local LIST = self.GROUP_LIST
	for n = 1, #LIST do
		self:turnGroup(LIST[n], frame)
	end
	self:turnScouts(frame)
	if self.drawDebug and frame >= self.nextDraw then
		self.nextDraw = frame + DRAW_FRAMES
		self:DrawDebug()
	end
	if STATS and frame >= self.nextStats then
		self.nextStats = self.nextStats + STATS_FRAMES
		self:writeSummary(frame)
	end
end

function MilitaryTM:rebuild(GROUP) --IDS from MEMBERS, used again
	local MEMBERS, IDS = GROUP.MEMBERS, GROUP.IDS
	for n = 1, #MEMBERS do
		IDS[n] = MEMBERS[n].id
	end
	for n = #IDS, #MEMBERS + 1, -1 do
		IDS[n] = nil
	end
	GROUP.dirty = false
end

--the middle of the units of the group, and where the first of them is (a place it really stands on); false if none
function MilitaryTM:centre(GROUP)
	local MEMBERS = GROUP.MEMBERS
	local sumX, sumZ = 0, 0 ---@type number, number
	local count = 0
	for n = 1, #MEMBERS do
		local x, _, z = spGetUnitPosition(MEMBERS[n].id)
		if x then
			sumX, sumZ, count = sumX + x, sumZ + z, count + 1
		end
	end
	if count == 0 then
		return false
	end
	GROUP.centreX, GROUP.centreZ = sumX / count, sumZ / count
	return true
end

function MilitaryTM:order(GROUP, cmdID, x, z) --to the whole group, as one order
	if GROUP.dirty then
		self:rebuild(GROUP)
	end
	GROUP.serial = GROUP.serial + 1
	local PARAMS = self.PARAMS
	PARAMS[1], PARAMS[2], PARAMS[3] = x, spGetGroundHeight(x, z), z
	self.game:GiveOrder(GROUP.IDS, cmdID, PARAMS, 0, "1-2")
end

-- the way to an attack

function MilitaryTM:fight(GROUP) --the whole group FIGHTs to its goal
	GROUP.phase = ""
	self:order(GROUP, CMD.FIGHT, GROUP.GOAL.x, GROUP.GOAL.z)
end

--the group at x, z goes to its attack along the turns of its path, as steps or as an escort; false if the path has no
--turn before the goal
function MilitaryTM:travel(GROUP, x, z)
	local GOAL, STEPS = GROUP.GOAL, GROUP.STEPS
	local count = self.ai.pathgm:Path(GROUP.mtype, self.ai.allyId, x, z, GOAL.x, GOAL.z, STEPS, nil, true)
	if count < 2 then
		return false
	end
	GROUP.steps, GROUP.step, GROUP.phase = count - 1, 1, self.moveMode
	if self.moveMode == "steps" then
		self:order(GROUP, CMD.MOVE, STEPS[1], STEPS[2])
	else
		GROUP.leader = self:slowest(GROUP)
		self:escort(GROUP, 1)
	end
	return true
end

function MilitaryTM:slowest(GROUP) --the MilitaryB of the slowest unit of the group; of two as slow, the one with more health
	local MEMBERS = GROUP.MEMBERS
	local best = MEMBERS[1]
	for n = 2, #MEMBERS do
		local UNIT, BEST = MEMBERS[n].UNIT, best.UNIT
		if UNIT.speed < BEST.speed or UNIT.speed == BEST.speed and (UNIT.hp or 0) > (BEST.hp or 0) then
			best = MEMBERS[n]
		end
	end
	return best
end

--the leader goes along the turns from the step first, as MOVE in its queue; the others GUARD it
function MilitaryTM:escort(GROUP, first)
	local leader, STEPS = GROUP.leader, GROUP.STEPS
	GROUP.step = first
	local CMDS, PARAMS, OPTS = self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS
	local count = 0
	for k = first, GROUP.steps do
		count = count + 1
		local x, z = STEPS[2 * k - 1], STEPS[2 * k]
		local POINT = PARAMS[count] or {}
		POINT[1], POINT[2], POINT[3] = x, spGetGroundHeight(x, z), z
		CMDS[count], PARAMS[count], OPTS[count] = CMD.MOVE, POINT, count == 1 and 0 or CMD.OPT_SHIFT
	end
	for k = #CMDS, count + 1, -1 do
		CMDS[k], OPTS[k] = nil, nil
	end
	self.game:GiveOrder(leader.id, CMDS, PARAMS, OPTS, "2-1")
	local IDS, MEMBERS = GROUP.ESCORT_IDS, GROUP.MEMBERS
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
	GROUP.serial = GROUP.serial + 1
	if guards > 0 then
		self.GUARD_PARAMS[1] = leader.id
		self.game:GiveOrder(IDS, CMD.GUARD, self.GUARD_PARAMS, 0, "1-2")
	end
end

--the leader of an escort is dead: the slowest of the others leads, from the turn of the path closest to it
function MilitaryTM:newLeader(GROUP)
	local leader = self:slowest(GROUP)
	local x, z = leader:Position()
	if not x then
		self:fight(GROUP)
		return
	end
	local STEPS, first, closest = GROUP.STEPS, GROUP.step, math.huge
	for k = 1, GROUP.steps do
		local distance = self:distanceSquared(x, z, STEPS[2 * k - 1], STEPS[2 * k])
		if distance < closest then
			first, closest = k, distance
		end
	end
	GROUP.leader = leader
	self:escort(GROUP, first)
end

function MilitaryTM:join(GROUP, behaviour) --a unit that comes to a group that has a goal: what the group does
	local GOAL = GROUP.GOAL
	if GROUP.phase == "steps" then
		behaviour:Order(CMD.MOVE, GROUP.STEPS[2 * GROUP.step - 1], GROUP.STEPS[2 * GROUP.step])
	elseif GROUP.phase == "escort" and GROUP.leader then
		behaviour:Guard(GROUP.leader.id)
	else
		behaviour:Order(CMD.FIGHT, GOAL.x, GOAL.z)
	end
end

function MilitaryTM:dropGoal(GROUP, frame) --the group has no goal: the next one is for the next turn
	if GROUP.TRIP.on and self:centre(GROUP) then
		self:measure(GROUP, frame)
	end
	self:endTrip(GROUP, frame)
	GROUP.goal, GROUP.phase, GROUP.leader = false, "", false
	self.ai.tactictm:Release(GROUP)
end

function MilitaryTM:turnGroup(GROUP, frame)
	if #GROUP.MEMBERS == 0 or not self:centre(GROUP) then
		return
	end
	local centreX, centreZ = GROUP.centreX, GROUP.centreZ
	if GROUP.retreating then
		local arrived = self:distanceSquared(centreX, centreZ, GROUP.rallyX, GROUP.rallyZ) <= REACHED * REACHED
		if arrived or frame - GROUP.retreatFrame > GOAL_FRAMES then
			GROUP.retreating = false
		end
		return
	end
	local GOAL, tactictm = GROUP.GOAL, self.ai.tactictm ---@type table, table
	if GROUP.goal then
		if STATS and GROUP.TRIP.on then
			self:measure(GROUP, frame)
		end
		if self:mustRetreat(GROUP, GOAL) then
			self:retreat(GROUP, frame)
		elseif self:isGoalOver(GOAL, frame) or not tactictm:Keeps(GROUP, "army", GROUP) then
			self:dropGoal(GROUP, frame) --the blobs are made again by the next turn
		end
		return
	end
	tactictm:Pick(GROUP, "army", self, GROUP)
end

function MilitaryTM:threatAt(GROUP, x, z) --what the group risks at x, z
	return self.ai.threatam:ThreatFor(GROUP.UNIT, self.ai.gridgm:RawPosToIndex(x, z))
end

function MilitaryTM:mustRetreat(GROUP, GOAL) --the threat around the group, or around its goal, is too much for its force
	local limit = RETREAT_RATIO * GROUP.force
	return self:threatAt(GROUP, GROUP.centreX, GROUP.centreZ) > limit or self:threatAt(GROUP, GOAL.x, GOAL.z) > limit
end

function MilitaryTM:retreat(GROUP, frame)
	self:dropGoal(GROUP, frame)
	GROUP.retreating, GROUP.retreatFrame = true, frame
	self.counts.retreats = self.counts.retreats + 1
	self:order(GROUP, CMD.MOVE, GROUP.rallyX, GROUP.rallyZ)
	if STATS then
		Spring.Echo(
			string.format(
				"[SGO attack] team=%d frame=%d retreat mtype=%s units=%d force=%d threat_here=%d threat_goal=%d",
				self.teamId,
				frame,
				GROUP.mtype,
				#GROUP.MEMBERS,
				GROUP.force,
				self:threatAt(GROUP, GROUP.centreX, GROUP.centreZ),
				self:threatAt(GROUP, GROUP.GOAL.x, GROUP.GOAL.z)
			)
		)
	end
end

--gone, or too long (the arrival is told by the units idle there: checkReached); a hold is over when TacticTM says so,
--or the hold point moves. The blob of an attack is there while a blob of its kind holds the cell of the goal: its id
--changes when it joins or splits
function MilitaryTM:isGoalOver(GOAL, frame)
	if GOAL.kind == "hold" then
		local x, z = self:HoldPoint()
		return not x or self:distanceSquared(x, z, GOAL.x, GOAL.z) > REACHED * REACHED
	elseif frame - GOAL.frame > GOAL_FRAMES then
		return true
	elseif GOAL.kind == "defend" then
		return GOAL.POINT.threat < DEFEND_THREAT
	end
	local blobsam = self.ai.blobsam ---@type table
	return blobsam:BlobByID(GOAL.blobId) == nil and blobsam:BlobAt(GOAL.blobKind, GOAL.cell) == nil
end

-- the choice of a goal

function MilitaryTM:goalLine(GROUP, frame, threat, road)
	local GOAL = GROUP.GOAL
	Spring.Echo(
		string.format(
			"[SGO attack] team=%d frame=%d %s mtype=%s units=%d force=%d threat=%d road=%d goal=%d,%d blob=%d",
			self.teamId,
			frame,
			GOAL.kind,
			GROUP.mtype,
			#GROUP.MEMBERS,
			GROUP.force,
			threat,
			road,
			GOAL.x,
			GOAL.z,
			GOAL.blobId
		)
	)
end

--the point of ours (territory ours or contested) with the most threat, if it is over DEFEND_THREAT, that the group
--reaches and does not have to leave at once: under what makes it retreat both the threat of the point and what the
--group risks there (the point counts it for a builder, in the layer of the builder)
function MilitaryTM:chooseDefence(GROUP, x, z, GOAL)
	local mapgm, mtype = self.ai.mapgm, GROUP.mtype
	local limit = RETREAT_RATIO * GROUP.force
	local best, bestThreat = nil, DEFEND_THREAT - 1
	for _, POINT in ipairs(self.ai.controlam:Points()) do
		local mine = POINT.territory == "ours" or POINT.territory == "contested"
		if mine and POINT.threat > bestThreat and POINT.threat < limit then
			local risk = self:threatAt(GROUP, POINT.POS.x, POINT.POS.z)
			if risk <= limit and mapgm:Reachable(mtype, x, z, POINT.POS.x, POINT.POS.z) then
				best, bestThreat = POINT, POINT.threat
			end
		end
	end
	if not best then
		return false
	end
	GOAL.kind, GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT = "defend", best.POS.x, best.POS.z, 0, best
	return true
end

function MilitaryTM:blobThreat(BLOB, layer) --what the units in the layer risk against the blob: what it shoots and the dots
	return BLOB.KNOWN.THREAT[layer] + BLOB.GUESS.metal
end

--what the group risks if it attacks the blob: the blob, or what shoots where it is (towers and units near it) if that
--is more, as mustRetreat counts it at the goal
function MilitaryTM:blobRisk(GROUP, BLOB, layer)
	return math.max(self:blobThreat(BLOB, layer), self:threatAt(GROUP, BLOB.POS.x, BLOB.POS.z))
end

function MilitaryTM:layerAt(GROUP, x, z) --the layer of threat for the group at x, z
	local depth = self.ai.mapgm.TERRAIN.DEPTH:Get(self.ai.gridgm:RawPosToIndex(x, z))
	return Toolbox.ThreatLayerAt(GROUP.UNIT, depth)
end

--the blob of the enemy that the network of the group reaches with the lowest threat over the force, under ATTACK_RATIO;
--of the ones as good as that, the closest by road. found, threat and road
function MilitaryTM:chooseAttack(GROUP, x, z, GOAL)
	local mapgm, blobsam = self.ai.mapgm, self.ai.blobsam
	local mtype, force = GROUP.mtype, GROUP.force
	local layer = self:layerAt(GROUP, x, z)
	local bestRatio = self:BestRatio(GROUP)
	if bestRatio >= ATTACK_RATIO then
		return false, 0, 0
	end
	local TIED, TIED_BLOBS, TIED_KINDS, tied = self.TIED, self.TIED_BLOBS, self.TIED_KINDS, 0
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local ratio = self:blobRisk(GROUP, BLOB, layer) / force
			if ratio <= bestRatio + RATIO_TIE and ratio < ATTACK_RATIO then
				if mapgm:Reachable(mtype, x, z, BLOB.POS.x, BLOB.POS.z) then
					tied = tied + 1
					TIED_BLOBS[tied], TIED[tied] = BLOB, self:distanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
					TIED_KINDS[tied] = kind
				end
			end
		end
	end
	local chosen, chosenRoad, chosenKind = nil, math.huge, "" ---@type table?, number, string
	for _ = 1, math.min(ROAD_CHOICES, tied) do --the closest in a straight line first, each once
		local closest = 1
		for n = 2, tied do
			if TIED[n] < TIED[closest] then
				closest = n
			end
		end
		local BLOB = TIED_BLOBS[closest] --[[@as table]]
		TIED[closest] = math.huge
		local road = self:roadLength(mtype, x, z, BLOB.POS.x, BLOB.POS.z)
		if road < chosenRoad then
			chosen, chosenRoad, chosenKind = BLOB, road, TIED_KINDS[closest] --[[@as string]]
		end
	end
	for n = 1, tied do
		TIED_BLOBS[n] = nil
	end
	if not chosen then
		return false, 0, 0
	end
	GOAL.kind, GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT = "attack", chosen.POS.x, chosen.POS.z, chosen.id, false
	GOAL.blobKind, GOAL.cell = chosenKind, self.ai.gridgm:RawPosToIndex(chosen.POS.x, chosen.POS.z)
	return true, self:blobRisk(GROUP, chosen, layer), chosenRoad
end

function MilitaryTM:roadLength(mtype, x, z, toX, toZ) --elmos along the path of PathGM, huge if there is none
	local PATH = self.PATH
	local count = self.ai.pathgm:Path(mtype, self.ai.allyId, x, z, toX, toZ, PATH)
	if count == 0 then
		return math.huge
	end
	local length, lastX, lastZ = 0, x, z ---@type number, number, number
	for n = 1, count do
		local pointX = PATH[2 * n - 1] --[[@as number]]
		local pointZ = PATH[2 * n] --[[@as number]]
		length = length + mathSqrt((pointX - lastX) ^ 2 + (pointZ - lastZ) ^ 2)
		lastX, lastZ = pointX, pointZ
	end
	return length
end

-- the scouts

function MilitaryTM:release(scout) --the cell of the scout is free for the others
	if scout.targetCell and self.CLAIMED[scout.targetCell] == scout.id then
		self.CLAIMED[scout.targetCell] = nil
	end
	scout.targetCell = nil
end

function MilitaryTM:turnScouts(frame)
	local picked = false --one choice a turn: it looks at every cell
	local SCOUTS = self.SCOUTS
	for n = 1, #SCOUTS do
		local scout = SCOUTS[n]
		local x, z = scout:Position()
		if x then
			local arrived = scout.targetCell
				and self:distanceSquared(x, z, scout.targetX, scout.targetZ) <= SCOUT_REACH * SCOUT_REACH
			local late = frame - scout.targetFrame > SCOUT_FRAMES
			if not scout.targetCell or arrived or late then
				if arrived then
					self.counts.scouted = self.counts.scouted + 1
				end
				if not picked then
					picked = true
					self:pickCell(scout, x, z, frame)
				end
			end
		end
	end
end

--the cell that nobody has seen for the longest time (of two, the closer) that the scout reaches and that has no threat,
--and that no other scout goes to
function MilitaryTM:pickCell(scout, x, z, frame)
	self:release(scout)
	local gridgm = self.ai.gridgm ---@type table
	local scoutedam, threatam, mapgm = self.ai.scoutedam, self.ai.threatam, self.ai.mapgm ---@type table, table, table
	local UNIT, CLAIMED = scout.UNIT, self.CLAIMED
	local CELLS = gridgm.CELLS --[[@as table]]
	local best, bestAge, bestDistance = nil, -1, math.huge
	for i = 1, gridgm.gridArea do
		local age = scoutedam:Age(i)
		if age >= bestAge and not CLAIMED[i] then
			local POS = CELLS[i].POS --[[@as table]]
			local distance = self:distanceSquared(x, z, POS.x, POS.z)
			if (age > bestAge or distance < bestDistance) and threatam:ThreatFor(UNIT, i) <= 0 then
				if mapgm:Reachable(UNIT.mtype, x, z, POS.x, POS.z) then
					best, bestAge, bestDistance = i, age, distance
				end
			end
		end
	end
	scout.targetFrame = frame
	if not best then
		return
	end
	local POS = CELLS[best].POS
	scout.targetCell, scout.targetX, scout.targetZ = best, POS.x, POS.z
	CLAIMED[best] = scout.id
	scout:Order(CMD.MOVE, POS.x, POS.z)
end

-- debug drawing: the groups, what they do and where, and the scouts

local COLOURS = Toolbox.COLOURS ---@type table<string, number[]>
local CHANNEL = DebugGM.CHANNELS.militarytm ---@type integer of the drawings
local GOAL_COLOURS = { attack = COLOURS.red, defend = COLOURS.yellow, hold = COLOURS.green } ---@type table<string, number[]>

function MilitaryTM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local FROM, TO = self.DRAW_FROM, self.DRAW_TO
	for _, GROUP in ipairs(self.GROUP_LIST) do
		if #GROUP.MEMBERS > 0 then
			local GOAL = GROUP.GOAL
			local doing = GROUP.retreating and "retreat" or GROUP.goal and GOAL.kind or "rally"
			FROM.x, FROM.z = GROUP.centreX, GROUP.centreZ
			local label = string.format("%s: %d units, %d metal, %s", GROUP.mtype, #GROUP.MEMBERS, GROUP.force, doing)
			self.map:DrawCircle(FROM, 150, COLOURS.white, label, false, CHANNEL)
			local onGoal = GROUP.goal and not GROUP.retreating
			TO.x, TO.z = onGoal and GOAL.x or GROUP.rallyX, onGoal and GOAL.z or GROUP.rallyZ
			self.map:DrawLine(FROM, TO, GOAL_COLOURS[doing] or COLOURS.blue, doing, true, CHANNEL)
			if onGoal and GOAL.kind == "attack" then
				local label = "target " .. GOAL.blobKind .. " " .. GOAL.blobId
				self.map:DrawCircle(TO, 200, COLOURS.red, label, false, CHANNEL)
			end
		end
	end
	for _, scout in ipairs(self.SCOUTS) do
		local x, z = scout:Position()
		if x and scout.targetCell then
			FROM.x, FROM.z, TO.x, TO.z = x, z, scout.targetX, scout.targetZ
			self.map:DrawLine(FROM, TO, COLOURS.aqua, "scout", true, CHANNEL)
		end
	end
end

-- the stats

function MilitaryTM:startTrip(GROUP, frame, road)
	local TRIP = GROUP.TRIP
	TRIP.on, TRIP.frame, TRIP.units, TRIP.length = true, frame, #GROUP.MEMBERS, road
	TRIP.first, TRIP.most, TRIP.spread, TRIP.lost = -1, -1, 0, 0
	TRIP.firstDead, TRIP.leaderFirst = false, false
	TRIP.gapSum, TRIP.gaps, TRIP.gapMax = 0, 0, 0
end

--how many units are within REACHED of the goal, after the centre is made: the frames to the first one and to
--STEP_SHARE of them, and then how spread they are; in an escort, how far the closest guard is from the leader
function MilitaryTM:measure(GROUP, frame)
	local TRIP, GOAL, MEMBERS = GROUP.TRIP, GROUP.GOAL, GROUP.MEMBERS
	local leader = GROUP.phase == "escort" and GROUP.leader
	local leaderX, leaderZ = nil, nil ---@type number?, number?
	if leader then
		leaderX, leaderZ = leader:Position()
	end
	local there, spread, gap = 0, 0, math.huge ---@type integer, number, number
	for n = 1, #MEMBERS do
		local behaviour = MEMBERS[n]
		local x, z = behaviour:Position()
		if x then
			if self:distanceSquared(x, z, GOAL.x, GOAL.z) <= REACHED * REACHED then
				there = there + 1
			end
			spread = math.max(spread, self:distanceSquared(x, z, GROUP.centreX, GROUP.centreZ))
			if leaderX and behaviour ~= leader then
				gap = math.min(gap, self:distanceSquared(x, z, leaderX, leaderZ))
			end
		end
	end
	if gap < math.huge then
		gap = mathSqrt(gap)
		TRIP.gapSum, TRIP.gaps, TRIP.gapMax = TRIP.gapSum + gap, TRIP.gaps + 1, math.max(TRIP.gapMax, gap)
	end
	if there > 0 and TRIP.first < 0 then
		TRIP.first = frame - TRIP.frame
	end
	if there >= STEP_SHARE * #MEMBERS and there > 0 then
		TRIP.most, TRIP.spread = frame - TRIP.frame, mathSqrt(spread)
		self:endTrip(GROUP, frame)
	end
end

function MilitaryTM:endTrip(GROUP, frame) --the line of the way to an attack, arrived or not
	local TRIP, trips = GROUP.TRIP, self.trips
	if not TRIP.on then
		return
	end
	TRIP.on = false
	trips.count = trips.count + 1
	trips.arrived = trips.arrived + (TRIP.most >= 0 and 1 or 0)
	trips.firstDeaths = trips.firstDeaths + (TRIP.firstDead and 1 or 0)
	trips.leaderFirst = trips.leaderFirst + (TRIP.leaderFirst and 1 or 0)
	Spring.Echo(
		string.format(
			"[SGO move] team=%d frame=%d trip mode=%s mtype=%s units=%d length=%d first=%d most=%d spread=%d lost=%d"
				.. " leader_first=%s gap_mean=%d gap_max=%d",
			self.teamId,
			frame,
			self.moveMode,
			GROUP.mtype,
			TRIP.units,
			TRIP.length < math.huge and math.floor(TRIP.length) or -1,
			TRIP.first,
			TRIP.most,
			math.floor(TRIP.spread),
			TRIP.lost,
			tostring(TRIP.leaderFirst),
			TRIP.gaps > 0 and math.floor(TRIP.gapSum / TRIP.gaps) or -1,
			math.floor(TRIP.gapMax)
		)
	)
end

function MilitaryTM:totals() --the units the team killed and lost so far, from the last sample of the engine (they add up)
	local count = spGetTeamStatsHistory(self.teamId) --[[@as integer?]]
	local SAMPLE = count and count > 0 and (spGetTeamStatsHistory(self.teamId, count, count) or {})[1]
	local FIELDS = (SAMPLE or {}) --[[@as table]]
	return FIELDS.unitsKilled or 0, FIELDS.unitsDied or 0
end

function MilitaryTM:writeSummary(frame)
	local parts = {}
	for _, GROUP in ipairs(self.GROUP_LIST) do
		parts[#parts + 1] = string.format("%s:%d", GROUP.mtype, #GROUP.MEMBERS)
	end
	local counts = self.counts
	local killed, died = self:totals()
	Spring.Echo(
		string.format(
			"[SGO attack] team=%d frame=%d summary groups=%s scouts=%d attacks=%d defends=%d holds=%d retreats=%d"
				.. " lost=%d scouted=%d team_killed=%d team_died=%d",
			self.teamId,
			frame,
			table.concat(parts, ","),
			#self.SCOUTS,
			counts.attacks,
			counts.defends,
			counts.holds,
			counts.retreats,
			counts.lost,
			counts.scouted,
			killed,
			died
		)
	)
	local trips = self.trips
	Spring.Echo(
		string.format(
			"[SGO move] team=%d frame=%d summary mode=%s trips=%d arrived=%d first_deaths=%d leader_first=%d",
			self.teamId,
			frame,
			self.moveMode,
			trips.count,
			trips.arrived,
			trips.firstDeaths,
			trips.leaderFirst
		)
	)
end
