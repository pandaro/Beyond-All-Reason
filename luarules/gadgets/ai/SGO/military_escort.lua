--the lines of MilitaryTM on the posts (order 36; on the builders from decision 82, order 23): the units of a squad that
--forms, with no mission, do not wait at its rally point. They stand at a post: the contested spots (the free and known
--ones with mobile threat for a builder, no enemy tower that covers them, reached: BuildingsTM:ContestedSpots) from the
--closest to the middle of the base, then the front point closest to the enemy (BuildingsTM:Line, ClosestFront). A post
--is full at the size of an attack (GroupUnits): the units in more go to the next one, the last is never full. A unit
--changes post only when its own is no longer a post, or is full without it. With no line (the opening) the only post is
--our building closest to the enemy. A group at its spot stays there and fights (order 38); once the enemy is dead or
--gone the spot is no longer contested and nextMex gives it. It leaves its spot only as a squad retreats: in a fight
--for MIN_ENGAGE, its estimate (MilitaryTM:Estimate of its units) under EXIT; then it stands on the front point closest
--to it covered by a tower of ours (CoverAM), else the closest, until its estimate at the spot is over 1. The units of a post
--(its line) stand still in a small line in front of it, on the side of the enemy, at LINE_AHEAD (their longest range
--and 100) from it (on the point itself when it left), across the way to the enemy, a unit every LINE_SPACING; a MOVE
--to its place, given again only once the place moved more than LINE_MOVE. The enemy: the closest blob of the ground
--within LINE_SIGHT of the post, else the closest start of an enemy team, else the front (TacticTM:FrontPoint).
--A blob of the ground that comes toward the line (arriving) or is within the reach of a contact of its units: the line
--FIGHTs to it, one order for the fight; QUIET_FRAMES without a contact, the fight is over and the units go back to
--their places at once. It does not chase what goes away, nor look for anything. Once the squad takes a mission (an
--attack, a defense) its units leave the lines and go whole, as before. The black box has a line push when a group
--arrives at its spot, holds it (once a minute), leaves it, or the spot is free, and a line linefight at the end of
--every fight of a line

--TEMPORARY: the numbers of the lines
local LINE_AHEAD = 100 --@tune 0 400 elmos beyond the longest range of its units at which a line stands from its post
local LINE_SPACING = 60 --@tune 40 120 elmos between two units of a line
local LINE_SIGHT = 2500 --@tune 1500 4000 elmos from the post within which a blob of the ground gives the enemy side
local LINE_MOVE = 150 --@tune 50 350 elmos a place moves, or a unit is away from it, before its MOVE is given again

local FRONT_KEY, BUILDING_KEY = 0, -1 --the posts not on a spot (a spot is its key in BuildingsTM, from 1)
local HOLD_FRAMES = 1800 --a line push hold of a group at its spot, once a minute
local BACK_ESTIMATE = 1 --the estimate of a group at its spot over which it goes back there (order 38)

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local mathSqrt = math.sqrt
local mathMax = math.max
local mathMin = math.min

function MilitaryTM:initEscort()
	self.POSTS = {} ---@type integer[] the keys of the posts this turn, in order: the spots, then FRONT_KEY or BUILDING_KEY
	self.postCount = 0 ---@type integer how many in POSTS
	self.POST_X, self.POST_Z = {}, {} ---@type table<integer, number>, table<integer, number> post -> where it is
	self.POST_ORDER = {} ---@type table<integer, integer?> post -> its place in POSTS this turn, nil if not a post
	self.TAKEN = {} ---@type table<integer, integer?> post -> its units this turn
	self.CONTESTED = {} ---@type integer[] the contested spots, of BuildingsTM:ContestedSpots
	self.BACK = {} ---@type table<integer, boolean?> spot -> true while its group stands back (it left)
	self.BACK_X, self.BACK_Z = {}, {} ---@type table<integer, number>, table<integer, number> spot -> where it stands back
	self.LINES = {} ---@type table<integer, table?> post -> its line
	self.ENEMY_STARTS = nil ---@type number[]? x and z of the starts of the enemy teams, in a row, once known
end

function MilitaryTM:addPost(count, key, x, z) --the post key at x, z after the count ones; the new count
	count = count + 1
	self.POSTS[count], self.POST_X[key], self.POST_Z[key] = key, x, z
	return count
end

--the posts of the turn (POSTS): with a line, the contested spots (a spot whose group left stands back on its point
--while BACK), then the front point closest to the enemy; without, our building closest to the enemy
function MilitaryTM:makePosts()
	local buildingstm, BACK, count = self.ai.buildingstm, self.BACK, 0
	local baseX, baseZ = buildingstm:BaseCentre()
	local _, _, fronts = buildingstm:Line()
	if baseX and fronts > 0 then
		local FACTION = self.ai.builderstm.FACTION ---@type table?
		local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
		local spots = UNIT and buildingstm:ContestedSpots(UNIT, baseX, baseZ, self.CONTESTED) or 0
		for n = 1, spots do
			local k = self.CONTESTED[n]
			if BACK[k] then
				count = self:addPost(count, k, self.BACK_X[k], self.BACK_Z[k])
			else
				count = self:addPost(count, k, buildingstm:SpotAt(k))
			end
		end
		local enemyX, enemyZ = buildingstm:EnemyOf(baseX, baseZ)
		local x, z = buildingstm:ClosestFront(enemyX, enemyZ)
		count = self:addPost(count, FRONT_KEY, x, z)
	else
		local building = self:frontBuilding()
		local x, _, z = nil, nil, nil ---@type number?, number?, number?
		if building then
			x, _, z = spGetUnitPosition(building)
		end
		if x then
			count = self:addPost(count, BUILDING_KEY, x, z)
		end
	end
	Toolbox.ClearTail(self.POSTS, count)
	self.postCount = count
end

--at the start of the turn: the posts, and the units that keep theirs (it is still a post and not full without them).
--A unit of a squad that no longer forms, or with a mission, has no post
function MilitaryTM:lookPosts(frame)
	local ORDER, TAKEN, POSTS = self.POST_ORDER, self.TAKEN, self.POSTS
	for key in pairs(ORDER) do
		ORDER[key], TAKEN[key] = nil, nil
	end
	self:makePosts()
	local count = self.postCount
	for n = 1, count do
		ORDER[POSTS[n]], TAKEN[POSTS[n]] = n, 0
	end
	for _, SQUAD in ipairs(self.SQUADS) do
		local free = SQUAD.state ~= "forming" or SQUAD.MISSION or SQUAD.gone
		local cap = not free and self:GroupUnits(SQUAD) or 0
		for _, behaviour in ipairs(SQUAD.MEMBERS) do
			local key = behaviour.post
			if key and not free and ORDER[key] and (TAKEN[key] < cap or ORDER[key] == count) then
				TAKEN[key] = TAKEN[key] + 1
			else
				behaviour.post, behaviour.lineX = nil, nil
			end
		end
		SQUAD.escorting = SQUAD.escorting and not free
	end
end

--the enemy for x, z: the closest start of an enemy team, else the front; nil, nil if none
function MilitaryTM:enemySide(x, z)
	local STARTS = self.ENEMY_STARTS
	if not STARTS then
		STARTS = {}
		for teamId in pairs(self.ai.enemyam.ENEMY_TEAMS) do
			local startX, _, startZ = spGetTeamStartPosition(teamId)
			if startX and startX >= 0 then
				STARTS[#STARTS + 1], STARTS[#STARTS + 2] = startX, startZ
			end
		end
		self.ENEMY_STARTS = #STARTS > 0 and STARTS or nil
	end
	local bestX, bestZ, closest = nil, nil, math.huge ---@type number?, number?, number
	for n = 1, STARTS and #STARTS or 0, 2 do
		local distance = Toolbox.DistanceSquared(x, z, STARTS[n], STARTS[n + 1])
		if distance < closest then
			bestX, bestZ, closest = STARTS[n], STARTS[n + 1], distance
		end
	end
	if bestX then
		return bestX, bestZ
	end
	return self.ai.tactictm:FrontPoint()
end

--our building closest to the enemy (enemySide of the base centre): the unit ID, nil if none
function MilitaryTM:frontBuilding()
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local enemyX, enemyZ = nil, nil ---@type number?, number?
	if baseX then
		enemyX, enemyZ = self:enemySide(baseX, baseZ)
	end
	if not enemyX then
		return nil
	end
	local best, closest = nil, math.huge ---@type integer?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "BUILDING")) do
		if CARD.x then
			local distance = Toolbox.DistanceSquared(CARD.x, CARD.z, enemyX, enemyZ)
			if distance < closest then
				best, closest = CARD.id, distance
			end
		end
	end
	return best
end

--the post of a unit of the squad at x, z: its own if lookPosts kept it, else the first in order that is not full for
--the squad (GroupUnits; the last never is) and that it reaches; nil if none
function MilitaryTM:postOf(SQUAD, behaviour, x, z)
	local key = behaviour.post
	if key and self.POST_ORDER[key] then
		return key
	end
	local POSTS, TAKEN, count, mapgm = self.POSTS, self.TAKEN, self.postCount, self.ai.mapgm
	local cap = self:GroupUnits(SQUAD)
	for n = 1, count do
		local post = POSTS[n]
		if TAKEN[post] < cap or n == count then
			if mapgm:Reachable(behaviour.UNIT.mtype, x, z, self.POST_X[post], self.POST_Z[post]) then
				return post
			end
		end
	end
end

--the unit goes to its post (postOf); true if it has one
function MilitaryTM:lineUnit(behaviour, SQUAD)
	local x, z = behaviour:Position()
	if not x or behaviour.wounded then
		return false
	end
	local post = self:postOf(SQUAD, behaviour, x, z)
	if post and post ~= behaviour.post then
		self.TAKEN[post] = self.TAKEN[post] + 1
		behaviour.post, behaviour.lineX = post, nil
	elseif not post then
		behaviour.post, behaviour.lineX = nil, nil
	end
	return behaviour.post ~= nil
end

--a squad that forms, with no mission: every unit to a post (lineUnit); their places and fights are at the end of the
--turn (turnLines). True if a unit of the squad is in a line: the squad does not go to its rally point
function MilitaryTM:postSquad(SQUAD)
	if self.postCount == 0 or SQUAD.mtype == "air" then
		SQUAD.escorting = false
		return false
	end
	local any = false
	for _, behaviour in ipairs(SQUAD.MEMBERS) do
		any = self:lineUnit(behaviour, SQUAD) or any
	end
	SQUAD.escorting = any
	return any
end

-- the lines: places and fights, at the end of the turn

local function newLine(anchor)
	return {
		anchor = anchor,
		MEMBERS = {}, --the MilitaryB in it, this turn
		IDS = {}, --their unit IDs, for the orders
		count = 0,
		turn = -1, --the turn of SquadsTM it was looked at last
		x = 0, --the middle of its units
		z = 0,
		reach = 0, --the reach of a contact of its units (MilitaryTM:contactReach)
		fighting = false, --it FIGHTs to a blob since fightFrame
		blob = 0,
		blobMetal = 0,
		fightFrame = 0,
		contactFrame = 0,
		units = 0, --at the start of the fight
		fallen = 0, --its units dead in the fight
		killed = 0, --metal, the black box only
		lost = 0, --metal
		cap = 0, --the size of an attack of its squads (GroupUnits)
		range = 0, --the longest range of its units
		back = false, --its group left its spot: it stands back (MilitaryTM.BACK)
		force = 0, --metal of its units, for Estimate (a line is a squad for it: MEMBERS, UNIT, force, hitFrame, hitRange)
		UNIT = nil, --the UNIT of the squad of its first unit (its layer)
		hitFrame = 0, --for Circle: a line keeps no hit
		hitRange = 0,
		holdFrame = 0, --its last line push arrive or hold
		placeX = nil, --the middle of its places, at its last linePlaces
		placeZ = nil,
		arriveFrame = nil, --at its spot since, nil if not there
		lostAll = 0, --metal of its units dead, fight or not (the black box)
	}
end

--the lines of the units of the squads that form with no mission: their units, their places, their fights; a line with
--no unit left, or whose post is no longer one, ends its fight, lets its spot go and goes
function MilitaryTM:turnLines(frame)
	local LINES, turn, BACK = self.LINES, self.squadstm.turn, self.BACK
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.state == "forming" and not SQUAD.MISSION and not SQUAD.gone and SQUAD.escorting then
			local cap = self:GroupUnits(SQUAD)
			for _, behaviour in ipairs(SQUAD.MEMBERS) do
				local anchor = behaviour.post
				if anchor and self.POST_ORDER[anchor] and not behaviour.wounded then
					local LINE = LINES[anchor]
					if not LINE then
						LINE = newLine(anchor)
						LINES[anchor] = LINE
					end
					if LINE.turn ~= turn then
						LINE.turn, LINE.count, LINE.cap, LINE.force, LINE.UNIT = turn, 0, cap, 0, SQUAD.UNIT
						LINE.back = BACK[anchor] == true
					end
					LINE.cap = mathMin(LINE.cap, cap)
					LINE.count, LINE.force = LINE.count + 1, LINE.force + behaviour.UNIT.metalCost
					LINE.MEMBERS[LINE.count] = behaviour
					LINE.IDS[LINE.count] = behaviour.id
				end
			end
		end
	end
	for anchor, LINE in pairs(LINES) do
		if LINE.turn ~= turn then
			LINE.count = 0
		end
		Toolbox.ClearTail(LINE.MEMBERS, LINE.count)
		Toolbox.ClearTail(LINE.IDS, LINE.count)
		if LINE.count == 0 then
			if LINE.fighting then
				self:endLineFight(LINE, LINE.fallen >= LINE.units and "dead" or "over", frame)
			end
			if anchor > 0 and not self.POST_ORDER[anchor] then
				self:pushLine(LINE, "free", frame, 0)
			end
			BACK[anchor], LINES[anchor] = nil, nil
		else
			self:turnLine(LINE, frame)
		end
	end
end

--the middle of the units of the line and the reach of their contact; false if none is there
function MilitaryTM:lineCentre(LINE)
	local sumX, sumZ, placed, reach, range = 0, 0, 0, 0, 0
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local x, z = behaviour:Position()
		if x then
			sumX, sumZ, placed = sumX + x, sumZ + z, placed + 1
		end
		local UNIT = behaviour.UNIT
		reach = mathMax(reach, UNIT.maxRange or 0, UNIT.sightDistance or 0)
		range = mathMax(range, UNIT.maxRange or 0)
	end
	if placed == 0 then
		return false
	end
	LINE.x, LINE.z, LINE.reach, LINE.range = sumX / placed, sumZ / placed, reach, range
	return true
end

--a blob of the ground in contact with the line (within the reach of its units, its radius too) or that comes toward it
--(arriving): the closest, nil if none
function MilitaryTM:lineEnemy(LINE)
	local x, z, reach = LINE.x, LINE.z, LINE.reach
	local BEST, closest = nil, math.huge ---@type table?, number
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		if self:inFight(BLOB, x, z, reach) or self:arriving(BLOB, x, z, reach) then
			local distance = Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
			if distance < closest then
				BEST, closest = BLOB, distance
			end
		end
	end
	return BEST
end

--the line fights (one FIGHT to its blob, not given again: a blob that goes away is not chased; it ends after
--QUIET_FRAMES without contact, and its units go back to their places at once), or starts to fight a blob in contact or
--that comes, or keeps its places
function MilitaryTM:turnLine(LINE, frame)
	if not self:lineCentre(LINE) then
		return
	end
	self:linePush(LINE, frame)
	if self:lineBack(LINE, frame) then
		return
	end
	local BLOB = self:lineEnemy(LINE)
	if LINE.fighting then
		if BLOB then
			LINE.contactFrame = frame
		end
		if frame - LINE.contactFrame >= MilitaryTM.QUIET_FRAMES then
			self:endLineFight(LINE, self.ai.blobsam:BlobByID(LINE.blob) and "over" or "gone", frame)
			self:linePlaces(LINE, frame)
		end
		return
	end
	if BLOB then
		LINE.fighting, LINE.blob, LINE.blobMetal, LINE.fightFrame = true, BLOB.id, BLOB.metal, frame
		LINE.contactFrame, LINE.units, LINE.killed, LINE.lost, LINE.fallen = frame, LINE.count, 0, 0, 0
		self:lineFight(LINE, BLOB)
		return
	end
	self:linePlaces(LINE, frame)
end

function MilitaryTM:lineFight(LINE, BLOB) --one FIGHT to the blob for all the units of the line
	local slowest = math.huge
	for n = 1, LINE.count do
		slowest = mathMin(slowest, LINE.MEMBERS[n].UNIT.speed or 0)
	end
	local length = mathSqrt(Toolbox.DistanceSquared(LINE.x, LINE.z, BLOB.POS.x, BLOB.POS.z))
	local timeout = self.squadstm:Timeout(slowest < math.huge and slowest or 0, length)
	self.squadstm:IdsOrder(LINE.IDS, CMD.FIGHT, BLOB.POS.x, BLOB.POS.z, timeout)
	for n = 1, LINE.count do --back to its place after the fight
		LINE.MEMBERS[n].lineX = nil
	end
end

--the side of the enemy from x, z: the closest blob of the ground within LINE_SIGHT, else enemySide; nil if none
function MilitaryTM:lineEnemySide(x, z)
	local bestX, bestZ, closest = nil, nil, LINE_SIGHT * LINE_SIGHT ---@type number?, number?, number
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local distance = Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
		if distance <= closest then
			bestX, bestZ, closest = BLOB.POS.x, BLOB.POS.z, distance
		end
	end
	if bestX then
		return bestX, bestZ
	end
	return self:enemySide(x, z)
end

--every unit of the line to its place: in front of its post toward the enemy at LINE_AHEAD beyond the longest range
--of the line (on the post when it stands back), across, a unit every LINE_SPACING. A MOVE only to a unit whose place
--moved more than LINE_MOVE since its last one, or that is farther than LINE_MOVE from it once that order is over
function MilitaryTM:linePlaces(LINE, frame)
	local anchorX, anchorZ = self.POST_X[LINE.anchor], self.POST_Z[LINE.anchor]
	if not anchorX then
		return
	end
	local enemyX, enemyZ = self:lineEnemySide(anchorX, anchorZ)
	if not enemyX then
		return
	end
	local dx, dz = enemyX - anchorX, enemyZ - anchorZ
	local length = mathSqrt(dx * dx + dz * dz)
	if length <= 0 then
		return
	end
	dx, dz = dx / length, dz / length
	local range = 0
	for n = 1, LINE.count do
		range = mathMax(range, LINE.MEMBERS[n].UNIT.maxRange or 0)
	end
	local ahead = LINE.back and 0 or mathMin(range + LINE_AHEAD, length)
	local centreX, centreZ = anchorX + dx * ahead, anchorZ + dz * ahead
	LINE.placeX, LINE.placeZ = centreX, centreZ
	local far, maxX, maxZ = LINE_MOVE * LINE_MOVE, Game.mapSizeX - 8, Game.mapSizeZ - 8
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local side = (n - (LINE.count + 1) / 2) * LINE_SPACING
		local x = mathMin(maxX, mathMax(8, centreX - dz * side))
		local z = mathMin(maxZ, mathMax(8, centreZ + dx * side))
		local unitX, unitZ = behaviour:Position()
		local moved = not behaviour.lineX or Toolbox.DistanceSquared(x, z, behaviour.lineX, behaviour.lineZ) > far
		local away = unitX
			and frame >= (behaviour.lineTimeout or 0)
			and Toolbox.DistanceSquared(unitX, unitZ, x, z) > far
		if unitX and (moved or away) then
			local timeout = self.squadstm:unitTimeout(behaviour, unitX, unitZ, x, z)
			behaviour.lineX, behaviour.lineZ, behaviour.lineTimeout = x, z, timeout
			behaviour:Order(CMD.MOVE, x, z, timeout)
		end
	end
end

--a unit of ours hit: the line in a fight it is in has a contact
function MilitaryTM:LineHit(behaviour, frame)
	local LINE = behaviour.post and self.LINES[behaviour.post]
	if LINE and LINE.fighting then
		LINE.contactFrame = frame
	end
end

--the group of a spot leaves it or goes back (order 38): standing back, it goes back once its estimate at the spot is
--over BACK_ESTIMATE; at its spot, in a fight for MIN_ENGAGE with its estimate under EXIT, it leaves (leaveSpot). True
--if it left this turn
function MilitaryTM:lineBack(LINE, frame)
	local key = LINE.anchor
	if key <= 0 then
		return false
	end
	if LINE.back then
		local spotX, spotZ = self.ai.buildingstm:SpotAt(key)
		if self:Estimate(LINE, spotX, spotZ, nil) > BACK_ESTIMATE then
			self.BACK[key], LINE.back = nil, false
			self.POST_X[key], self.POST_Z[key] = spotX, spotZ
			for n = 1, LINE.count do
				LINE.MEMBERS[n].lineX = nil
			end
		end
		return false
	end
	if not LINE.fighting or frame - LINE.fightFrame < MilitaryTM.MIN_ENGAGE then
		return false
	end
	local estimate = self:Estimate(LINE, LINE.x, LINE.z, self.ai.blobsam:BlobByID(LINE.blob))
	if estimate >= MilitaryTM.EXIT then
		return false
	end
	return self:leaveSpot(LINE, frame, estimate)
end

--the group of the line leaves its spot: while BACK its post is the front point closest to it covered by a tower of
--ours (CoverAM), else the closest; the fight ends and its units go there at once. True if it left
function MilitaryTM:leaveSpot(LINE, frame, estimate)
	local buildingstm, key = self.ai.buildingstm, LINE.anchor
	local XS, ZS, count = buildingstm:Line()
	local COVER, grid = self.ai.coveram.COVER.G, self.ai.gridgm
	local backX, backZ, least = nil, nil, math.huge ---@type number?, number?, number
	for n = 1, count do
		local i = grid:RawPosToIndex(XS[n], ZS[n])
		local distance = Toolbox.DistanceSquared(LINE.x, LINE.z, XS[n], ZS[n])
		if i and COVER:Get(i) > 0 and distance < least then
			backX, backZ, least = XS[n], ZS[n], distance
		end
	end
	if not backX then
		backX, backZ = buildingstm:ClosestFront(LINE.x, LINE.z)
	end
	if not backX then
		return false
	end
	self.BACK[key], self.BACK_X[key], self.BACK_Z[key] = true, backX, backZ
	self.POST_X[key], self.POST_Z[key] = backX, backZ
	self:endLineFight(LINE, "left", frame)
	LINE.back, LINE.arriveFrame = true, nil
	self:pushLine(LINE, "leave", frame, estimate)
	for n = 1, LINE.count do
		LINE.MEMBERS[n].lineX = nil
	end
	self:linePlaces(LINE, frame)
	return true
end

--a line at its spot: arrives (its middle within LINE_MOVE of the middle of its places; it leaves past twice that), and
--holds it: a line push hold every HOLD_FRAMES while there
function MilitaryTM:linePush(LINE, frame)
	if LINE.anchor <= 0 or LINE.back or not LINE.placeX then
		LINE.arriveFrame = nil
		return
	end
	local distance = Toolbox.DistanceSquared(LINE.x, LINE.z, LINE.placeX, LINE.placeZ)
	if LINE.arriveFrame and distance > 4 * LINE_MOVE * LINE_MOVE then
		LINE.arriveFrame = nil
	elseif not LINE.arriveFrame and distance <= LINE_MOVE * LINE_MOVE then
		LINE.arriveFrame, LINE.holdFrame = frame, frame
		self:pushLine(LINE, "arrive", frame, 0)
	elseif LINE.arriveFrame and frame - LINE.holdFrame >= HOLD_FRAMES then
		LINE.holdFrame = frame
		self:pushLine(LINE, "hold", frame, 0)
	end
end

--"[SGO bb] <frame> <team> push spot=12 x=3000 z=2500 event=leave units=9 cap=12 lost=450 estimate=0.35" (estimate: of
--a leave, else 0)
function MilitaryTM:pushLine(LINE, event, frame, estimate)
	if not DebugGM.BLACKBOX then
		return
	end
	local x, z = self.ai.buildingstm:SpotAt(LINE.anchor)
	local text = string.format(
		"spot=%d x=%d z=%d event=%s units=%d cap=%d lost=%d estimate=%.2f",
		LINE.anchor,
		x,
		z,
		event,
		LINE.count,
		LINE.cap,
		LINE.lostAll,
		estimate
	)
	DebugGM.BB(frame, self.teamId, "push", text)
end

--a unit of a line dies: its metal is lost to its line, and to the fight of its line
function MilitaryTM:LineDead(behaviour)
	local LINE = behaviour.post and self.LINES[behaviour.post]
	if LINE then
		LINE.lostAll = LINE.lostAll + behaviour.UNIT.metalCost
	end
	if LINE and LINE.fighting then
		LINE.lost, LINE.fallen = LINE.lost + behaviour.UNIT.metalCost, LINE.fallen + 1
	end
end

--an enemy died at x, z (the black box only): its metal killed by the lines in a fight that have it in their reach
function MilitaryTM:LineKill(UNIT, x, z)
	for _, LINE in pairs(self.LINES) do
		if LINE.fighting and Toolbox.DistanceSquared(x, z, LINE.x, LINE.z) <= LINE.reach * LINE.reach then
			LINE.killed = LINE.killed + UNIT.metalCost
		end
	end
end

--the fight of the line is over (how: over, its blob still there; gone, its blob is not; dead, no unit left; left, its
--group left its spot): its line
--linefight in the black box
function MilitaryTM:endLineFight(LINE, how, frame)
	LINE.fighting = false
	if not DebugGM.BLACKBOX then
		return
	end
	local text = string.format(
		"post=%d units=%d metal=%d frames=%d killed=%d lost=%d how=%s",
		LINE.anchor,
		LINE.units,
		LINE.blobMetal,
		frame - LINE.fightFrame,
		LINE.killed,
		LINE.lost,
		how
	)
	DebugGM.BB(frame, self.teamId, "linefight", text)
end
