shard_include("toolbox")
shard_include("debug_gm")

--what the units that fight do, simply and cheaply: no micro, no paths of its own, one order for a whole group. The
--units of a movement network (mtype) are a group, gathered at the rally point of the lab. TacticTM says what a group
--does: it defends the point of ours with the most threat, or attacks the enemy blob that it beats most easily, or holds
--its hold point (one with a tower of ours, or the base), as FIGHT; it goes back to the rally point if the threat around it grows too much.
--The scouts go each to the cell seen the longest time ago
AttackTM = class(Module)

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
local DRAW_FRAMES = 30 --frames between two drawings, while they are on
--lines "[SGO attack]" at every goal and retreat, and a summary every STATS_FRAMES: set it to true, the lines are in
--infolog.txt
local STATS = false ---@type boolean

local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitPosition = Spring.GetUnitPosition
local spGetTeamStatsHistory = Spring.GetTeamStatsHistory
local mathSqrt = math.sqrt

function AttackTM:Name()
	return "AttackTM"
end

function AttackTM:internalName()
	return "attacktm"
end

function AttackTM:Scope()
	return "team"
end

function AttackTM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("AttackTM START")
	self.teamId = self.ai.id ---@type integer
	self.GROUPS = {} ---@type table<string, table> mtype -> its group
	self.GROUP_LIST = {} ---@type table[] the same in a row
	self.SCOUTS = {} ---@type table[] the AttackB of the scouts
	self.CLAIMED = {} ---@type table<integer, integer> cell -> the scout that goes there
	self.PARAMS = { 0, 0, 0 } ---@type number[] of the orders of a group
	self.PATH = {} ---@type number[] what PathGM:Path gives
	---@type number[], table[], string[] the blobs as good as the best one, how far they are, and their kinds
	self.TIED, self.TIED_BLOBS, self.TIED_KINDS = {}, {}, {}
	self.nextStats = STATS_FRAMES ---@type integer
	---@type table<string, number>
	self.counts = { attacks = 0, defends = 0, holds = 0, retreats = 0, lost = 0, scouted = 0 }
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.nextDraw = 0 ---@type integer
	self.DRAW_FROM, self.DRAW_TO = { x = 0, z = 0 }, { x = 0, z = 0 } ---@type table, table
	self:EchoDebug("AttackTM STOP")
end

-- the units: AttackB tells when one is there and when it dies

function AttackTM:newGroup(mtype, UNIT)
	local GROUP = {
		mtype = mtype,
		UNIT = UNIT, --one of its units: where it is and what it risks
		MEMBERS = {}, --the AttackB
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
		who = "army:" .. mtype, --for the lines of TacticTM
	}
	self.GROUPS[mtype] = GROUP
	self.GROUP_LIST[#self.GROUP_LIST + 1] = GROUP
	return GROUP
end

function AttackTM:Add(behaviour) --a unit that fights is there (a lab made it)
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
		behaviour:Order(CMD.FIGHT, GROUP.GOAL.x, GROUP.GOAL.z)
	elseif self:distanceSquared(x, z, GROUP.rallyX, GROUP.rallyZ) > REACHED * REACHED then --from another lab
		behaviour:Order(CMD.MOVE, GROUP.rallyX, GROUP.rallyZ)
	end
end

function AttackTM:Remove(behaviour) --a unit that fights is dead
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
	if #MEMBERS == 0 then
		GROUP.force, GROUP.goal, GROUP.retreating = 0, false, false
		self.ai.tactictm:Release(GROUP)
	end
end

-- what TacticTM asks

function AttackTM:Force(GROUP) --the metal of the units of the group; of the strongest group without one
	if GROUP then
		return GROUP.force
	end
	local most = 0
	for _, OTHER in ipairs(self.GROUP_LIST) do
		most = math.max(most, OTHER.force)
	end
	return most
end

--the lowest threat over the force of the group of the enemy blobs that it reaches from where its first unit is; of
--all the groups without one. Huge if none
function AttackTM:BestRatio(GROUP)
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
			local ratio = self:blobThreat(BLOB, layer) / GROUP.force
			if ratio < best and mapgm:Reachable(GROUP.mtype, x, z, BLOB.POS.x, BLOB.POS.z) then
				best = ratio
			end
		end
	end
	return best
end

--x, z where the army holds: of the points with a tower of ours on the ground (StaticTM:Held), the one with the most
--threat seen (of two as much, the one more on the frontier); else the middle of the base. nil without a base
function AttackTM:HoldPoint()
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
function AttackTM:Accept(INTENT, GROUP)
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
	self:order(GROUP, CMD.FIGHT, GOAL.x, GOAL.z)
	if STATS then
		self:goalLine(GROUP, frame, threat, road)
	end
	return true
end

function AttackTM:distanceSquared(x1, z1, x2, z2)
	local dx, dz = x1 - x2, z1 - z2
	return dx * dx + dz * dz
end

-- the turn

function AttackTM:Update()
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

function AttackTM:rebuild(GROUP) --IDS from MEMBERS, used again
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
function AttackTM:centre(GROUP)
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

function AttackTM:order(GROUP, cmdID, x, z) --to the whole group, as one order
	if GROUP.dirty then
		self:rebuild(GROUP)
	end
	local PARAMS = self.PARAMS
	PARAMS[1], PARAMS[2], PARAMS[3] = x, spGetGroundHeight(x, z), z
	self.game:GiveOrder(GROUP.IDS, cmdID, PARAMS, 0, "1-2")
end

function AttackTM:turnGroup(GROUP, frame)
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
		if self:mustRetreat(GROUP, GOAL) then
			self:retreat(GROUP, frame)
		elseif self:isGoalOver(GROUP, GOAL, frame) or not tactictm:Keeps(GROUP, "army", GROUP) then
			GROUP.goal = false --the next one is for the next turn: the blobs are made again by then
			tactictm:Release(GROUP)
		end
		return
	end
	tactictm:Pick(GROUP, "army", self, GROUP)
end

function AttackTM:threatAt(GROUP, x, z) --what the group risks at x, z
	return self.ai.threatam:ThreatFor(GROUP.UNIT, self.ai.gridgm:RawPosToIndex(x, z))
end

function AttackTM:mustRetreat(GROUP, GOAL) --the threat around the group, or around its goal, is too much for its force
	local limit = RETREAT_RATIO * GROUP.force
	return self:threatAt(GROUP, GROUP.centreX, GROUP.centreZ) > limit or self:threatAt(GROUP, GOAL.x, GOAL.z) > limit
end

function AttackTM:retreat(GROUP, frame)
	GROUP.goal, GROUP.retreating, GROUP.retreatFrame = false, true, frame
	self.ai.tactictm:Release(GROUP)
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

--gone, done, or too long; a hold is over when TacticTM says so, or the hold point moves. The blob of an attack is there while
--a blob of its kind holds the cell of the goal: its id changes when it joins or splits
function AttackTM:isGoalOver(GROUP, GOAL, frame)
	if GOAL.kind == "hold" then
		local x, z = self:HoldPoint()
		return not x or self:distanceSquared(x, z, GOAL.x, GOAL.z) > REACHED * REACHED
	elseif frame - GOAL.frame > GOAL_FRAMES then
		return true
	elseif self:distanceSquared(GROUP.centreX, GROUP.centreZ, GOAL.x, GOAL.z) <= REACHED * REACHED then
		return true
	elseif GOAL.kind == "defend" then
		return GOAL.POINT.threat < DEFEND_THREAT
	end
	local blobsam = self.ai.blobsam ---@type table
	return blobsam:BlobByID(GOAL.blobId) == nil and blobsam:BlobAt(GOAL.blobKind, GOAL.cell) == nil
end

-- the choice of a goal

function AttackTM:goalLine(GROUP, frame, threat, road)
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
--reaches and does not have to leave at once (under what makes it retreat)
function AttackTM:chooseDefence(GROUP, x, z, GOAL)
	local mapgm, mtype = self.ai.mapgm, GROUP.mtype
	local limit = RETREAT_RATIO * GROUP.force
	local best, bestThreat = nil, DEFEND_THREAT - 1
	for _, POINT in ipairs(self.ai.controlam:Points()) do
		local mine = POINT.territory == "ours" or POINT.territory == "contested"
		if mine and POINT.threat > bestThreat and POINT.threat < limit then
			if mapgm:Reachable(mtype, x, z, POINT.POS.x, POINT.POS.z) then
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

function AttackTM:blobThreat(BLOB, layer) --what the units in the layer risk against the blob: what it shoots and the dots
	return BLOB.KNOWN.THREAT[layer] + BLOB.GUESS.metal
end

function AttackTM:layerAt(GROUP, x, z) --the layer of threat for the group at x, z
	local depth = self.ai.mapgm.TERRAIN.DEPTH:Get(self.ai.gridgm:RawPosToIndex(x, z))
	return Toolbox.ThreatLayerAt(GROUP.UNIT, depth)
end

--the blob of the enemy that the network of the group reaches with the lowest threat over the force, under ATTACK_RATIO;
--of the ones as good as that, the closest by road. found, threat and road
function AttackTM:chooseAttack(GROUP, x, z, GOAL)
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
			local ratio = self:blobThreat(BLOB, layer) / force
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
	return true, self:blobThreat(chosen, layer), chosenRoad
end

function AttackTM:roadLength(mtype, x, z, toX, toZ) --elmos along the path of PathGM, huge if there is none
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

function AttackTM:release(scout) --the cell of the scout is free for the others
	if scout.targetCell and self.CLAIMED[scout.targetCell] == scout.id then
		self.CLAIMED[scout.targetCell] = nil
	end
	scout.targetCell = nil
end

function AttackTM:turnScouts(frame)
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
function AttackTM:pickCell(scout, x, z, frame)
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
local CHANNEL = DebugGM.CHANNELS.attacktm ---@type integer of the drawings
local GOAL_COLOURS = { attack = COLOURS.red, defend = COLOURS.yellow, hold = COLOURS.green } ---@type table<string, number[]>

function AttackTM:DrawDebug()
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

function AttackTM:totals() --the units the team killed and lost so far, from the last sample of the engine (they add up)
	local count = spGetTeamStatsHistory(self.teamId) --[[@as integer?]]
	local SAMPLE = count and count > 0 and (spGetTeamStatsHistory(self.teamId, count, count) or {})[1]
	local FIELDS = (SAMPLE or {}) --[[@as table]]
	return FIELDS.unitsKilled or 0, FIELDS.unitsDied or 0
end

function AttackTM:writeSummary(frame)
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
end
