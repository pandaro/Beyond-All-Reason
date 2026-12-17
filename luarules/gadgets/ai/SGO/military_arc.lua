--the attack in a compact arc (the user, order 32; the rule is of the reviewer, after the arc of BARb): the squad goes as
--an escort (squads_move.lua: the slowest unit along the turns, the others GUARD it) to a rally point on its road
--(Rally); there it waits until all its units are within its circle (MilitaryTM:Circle) from the leader, at most
--RALLY_TIMES the time that the slowest unit takes to go over the radius of the circle (gathered); then every unit MOVEs
--to its place on an arc around the target and FIGHTs the target after (Arc). The arc: one row at ARC_RANGE of the
--shortest range of the squad from the target, centred on the direction from the target to the middle of the squad,
--a step of ARC_SPACING the radius of the largest unit between two units, at most a half circle (the step shrinks to fit);
--the units take the places in the order of their angle around the target, so that none crosses another. Given again
--only when the target moves more than half the radius, or changes. Not the planes: one FIGHT, as before. The black box
--line arc: squad, units, radius, step, width in degrees, the rally (done, expired) and how long it waited

local RALLY_TIMES = 2 --@tune 1 4
local ARC_RANGE = 0.8 --@tune 0.6 1
local ARC_SPACING = 3 --@tune 2 4
MilitaryTM.ARC_RANGE = ARC_RANGE --the arcs of the lines too (military_escort.lua, order 56)

local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight

local PI = math.pi

local function angleOf(dz, dx, from) --the angle of dx, dz less from, in -pi..pi
	local angle = math.atan2(dz, dx) - from
	if angle > PI then
		angle = angle - 2 * PI
	elseif angle < -PI then
		angle = angle + 2 * PI
	end
	return angle
end

--the rally point of the attack on its road, in STEPS (count points, the goal last, from x, z): back from the goal, every
--half cell, the first point out of the threat of ThreatAM for the squad and at least its circle from the goal; the
--turns before it are kept, it becomes the last turn. From x, z if none. The rally starts again. The new count; count
--itself for the planes or without a path
function MilitaryTM:Rally(SQUAD, x, z, count)
	SQUAD.rallied, SQUAD.rallyEnd, SQUAD.arcR = false, false, false
	if SQUAD.mtype == "air" or count < 1 then
		return count
	end
	local STEPS, grid, threatam = SQUAD.STEPS, self.ai.gridgm, self.ai.threatam
	local goalX, goalZ = STEPS[2 * count - 1], STEPS[2 * count]
	local circle, half = self:Circle(SQUAD), grid.gridSizeHalf
	local rallyX, rallyZ, at, found = x, z, 1, false ---@type number, number, integer, boolean
	for k = count, 1, -1 do --the leg from the point k back to the one before (x, z before the first)
		local fromX, fromZ = STEPS[2 * k - 1], STEPS[2 * k]
		local toX, toZ = x, z
		if k > 1 then
			toX, toZ = STEPS[2 * k - 3], STEPS[2 * k - 2]
		end
		local steps = math.max(1, math.ceil(Toolbox.Distance(fromX, fromZ, toX, toZ) / half))
		for s = 0, steps do
			local pointX, pointZ = fromX + (toX - fromX) * s / steps, fromZ + (toZ - fromZ) * s / steps
			local i = grid:RawPosToIndex(pointX, pointZ)
			local far = Toolbox.DistanceSquared(pointX, pointZ, goalX, goalZ) >= circle * circle
			if far and (not i or threatam:ThreatFor(SQUAD.UNIT, i) <= 0) then
				rallyX, rallyZ, at, found = pointX, pointZ, k, true
				break
			end
		end
		if found then
			break
		end
	end
	STEPS[2 * at - 1], STEPS[2 * at], STEPS[2 * at + 1], STEPS[2 * at + 2] = rallyX, rallyZ, goalX, goalZ
	for n = #STEPS, 2 * at + 3, -1 do
		STEPS[n] = nil
	end
	return at + 1
end

--the strike of the attack (MISSION.Strike, from MilitaryMove.Fight): the rally, then the arc. True if it took the squad
--(waiting: its phase is rally, and MilitaryMove.Check looks again at every turn); false for the planes: one FIGHT
function MilitaryTM:Strike(SQUAD)
	if SQUAD.mtype == "air" or #SQUAD.MEMBERS == 0 then
		return false
	end
	local frame = spGetGameFrame()
	if not SQUAD.rallied and not self:gathered(SQUAD, frame) then
		SQUAD.phase = "rally"
		return true
	end
	return self:Arc(SQUAD, frame)
end

--the units of the squad are all within its circle from the leader (its middle without one), or the wait is over: the
--rally is done (SQUAD.rallied: done, expired). Its first look sets the end of the wait, and the point where a unit
--that comes goes (waitX, waitZ: MilitaryMove.Join)
function MilitaryTM:gathered(SQUAD, frame)
	local x, z = nil, nil ---@type number?, number?
	if SQUAD.leader then
		x, z = SQUAD.leader:Position()
	end
	x, z = x or SQUAD.centreX, z or SQUAD.centreZ
	local circle = self:Circle(SQUAD)
	if not SQUAD.rallyEnd then
		local speed = self.squadstm:slowestSpeed(SQUAD)
		local wait = speed > 0 and RALLY_TIMES * circle / speed * Toolbox.SECOND or 0
		SQUAD.rallyStart, SQUAD.rallyEnd = frame, frame + math.floor(wait)
		SQUAD.waitX, SQUAD.waitZ = x, z
		SQUAD.timeout = math.max(SQUAD.timeout, SQUAD.rallyEnd + 1)
	end
	local MEMBERS, all = SQUAD.MEMBERS, true
	for n = 1, #MEMBERS do
		local memberX, memberZ = MEMBERS[n]:Position()
		if memberX and Toolbox.DistanceSquared(memberX, memberZ, x, z) > circle * circle then
			all = false
			break
		end
	end
	if all then
		SQUAD.rallied = "done"
	elseif frame >= SQUAD.rallyEnd then
		SQUAD.rallied = "expired"
	end
	return SQUAD.rallied == "done" or SQUAD.rallied == "expired"
end

--the arc around the target (GOAL), unless it was given for this target and the target moved half its radius at most.
--True if the squad has it; false without a range (one FIGHT)
function MilitaryTM:Arc(SQUAD, frame)
	local GOAL, MEMBERS = SQUAD.GOAL, SQUAD.MEMBERS
	local targetX, targetZ = GOAL.x, GOAL.z
	if SQUAD.arcR and SQUAD.arcBlob == GOAL.blobId then
		if Toolbox.DistanceSquared(targetX, targetZ, SQUAD.arcX, SQUAD.arcZ) <= SQUAD.arcR * SQUAD.arcR / 4 then
			return true
		end
	end
	local shortest, largest, count = math.huge, 0, #MEMBERS
	for n = 1, count do
		local UNIT = MEMBERS[n].UNIT
		if (UNIT.maxRange or 0) > 0 then
			shortest = math.min(shortest, UNIT.maxRange)
		end
		largest = math.max(largest, UNIT.radius or 0)
	end
	if shortest == math.huge then
		return false
	end
	local radius = ARC_RANGE * shortest
	local step = ARC_SPACING * largest
	local width = count > 1 and (count - 1) * step / radius or 0
	if width > PI then
		width, step = PI, PI * radius / (count - 1)
	end
	local centre = math.atan2(SQUAD.centreZ - targetZ, SQUAD.centreX - targetX)
	local ORDER, ANGLE = self.ARC_ORDER, self.ARC_ANGLE
	for n = 1, count do --the units by their angle around the target, from the centre of the arc (insertion)
		local x, z = MEMBERS[n]:Position()
		local angle = x and angleOf(z - targetZ, x - targetX, centre) or 0
		local k = n - 1
		while k > 0 and ANGLE[k] > angle do
			ORDER[k + 1], ANGLE[k + 1] = ORDER[k], ANGLE[k]
			k = k - 1
		end
		ORDER[k + 1], ANGLE[k + 1] = n, angle
	end
	local squads = self.squadstm
	local timeout =
		squads:Timeout(squads:slowestSpeed(SQUAD), Toolbox.Distance(SQUAD.centreX, SQUAD.centreZ, targetX, targetZ))
	local CMDS, OPTS, MOVE, FIGHT = self.ARC_CMDS, self.ARC_OPTS, self.ARC_PARAMS[1], self.ARC_PARAMS[2]
	FIGHT[1], FIGHT[2], FIGHT[3] = targetX, spGetGroundHeight(targetX, targetZ), targetZ
	for k = 1, count do
		local member = MEMBERS[ORDER[k]]
		local angle = centre - width / 2 + (k - 1) * (count > 1 and width / (count - 1) or 0)
		local x, z =
			self:arcPlace(SQUAD, member, targetX + radius * math.cos(angle), targetZ + radius * math.sin(angle))
		MOVE[1], MOVE[2], MOVE[3] = x, spGetGroundHeight(x, z), z
		squads:UnitQueue(member, CMDS, self.ARC_PARAMS, OPTS, timeout)
	end
	SQUAD.arcX, SQUAD.arcZ, SQUAD.arcBlob, SQUAD.arcR = targetX, targetZ, GOAL.blobId, radius
	SQUAD.timeout, SQUAD.serial, SQUAD.phase = timeout, SQUAD.serial + 1, ""
	squads:CountOrder(SQUAD)
	if DebugGM.BLACKBOX then
		local text = string.format(
			"squad=%d units=%d radius=%d step=%d width=%d rally=%s wait=%d",
			SQUAD.id,
			count,
			radius,
			step,
			math.floor(width * 180 / PI + 0.5),
			SQUAD.rallied or "none",
			SQUAD.rallyStart and math.floor((frame - SQUAD.rallyStart) / Toolbox.SECOND) or 0
		)
		DebugGM.BB(frame, self.teamId, "arc", text)
	end
	return true
end

--the place of the unit on the arc at x, z: out of the map or where it does not reach from where it is, moved toward the
--target (GOAL) every half cell until good; the target if none is
function MilitaryTM:arcPlace(SQUAD, member, x, z)
	local GOAL, grid, mapgm = SQUAD.GOAL, self.ai.gridgm, self.ai.mapgm
	local fromX, fromZ = member:Position()
	local steps = math.max(1, math.ceil(Toolbox.Distance(x, z, GOAL.x, GOAL.z) / grid.gridSizeHalf))
	for s = 0, steps - 1 do
		local placeX, placeZ = x + (GOAL.x - x) * s / steps, z + (GOAL.z - z) * s / steps
		local inside = placeX > 0 and placeZ > 0 and placeX < grid.elmoMapSizeX and placeZ < grid.elmoMapSizeZ
		if inside and (not fromX or mapgm:Reachable(SQUAD.mtype, fromX, fromZ, placeX, placeZ)) then
			return placeX, placeZ
		end
	end
	return GOAL.x, GOAL.z
end
