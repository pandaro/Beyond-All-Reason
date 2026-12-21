--the lines of MilitaryTM on the posts (order 36; on the builders from decision 82, order 23): the units of a squad
--that forms, with no mission, do not wait at its rally point. They are one group, the army (order 59, pandaro: one
--group only, forward or back), at the front post (the cell of our section of the front closest to the enemy of the
--line: BuildingsTM:ClosestFront, enemyX, enemyZ); with no line (the opening) at our building closest to the enemy.
--The army has a state (army): line, on the cells of the section by their weights (order 50, linePlaces), by MOVE; push,
--the whole army by FIGHT to the goal (pushPoint of the spot of the push); back, by MOVE at a step (backStep, order 68).
--A push (order 53), one at a time, to a target by the vote (order 67, military_targets.lua: pushVote; the cells of our
--lane past the line, with spots, the breach, chokes, enemy buildings and builders known, wrecks), the one tried with
--the highest vote (tried over StartAt, order 75), only with the army on the line (order 59: never from back), no
--fight of the army under START_ESTIMATE, our advanced lab not being built (t2Building); where it builds, a builder
--that may take it (an expander of level 1 or the commander, alive and not fled: pushBuilder). First it gathers at the cell of the section closest to
--the point of the target, and goes once GATHER_SHARE of its units are within GATHER_REACH of it, or after
--GATHER_SECONDS; while it gathers the vote is made again at every turn and another target that wins takes its place,
--none and the gather falls (why=estimate, nobuilder, spots); when the gather starts the scout closest to the point
--goes there (order 56, sendPushScout). The gather falls (a line push cancel, gatherFalls) and an open push ends (back
--on the line by MOVE) when the army is not on the line, fights under EXIT (order 60: a fight between EXIT and
--START_ESTIMATE only keeps a new push from starting) or the advanced lab starts (t2). After the start the target stays
--until it is done (pushFinished: what «taken» is for its kinds), its estimate there (without the trust, order 71) falls
--under 1 - the boldness (exit), or the
--army is gone. Order 72 (pandaro), the hold: arrived, the push votes again at every turn (pushHold), its target among
--the candidates, and goes from where it is to another one tried with a higher vote (pushSwitch), never with a
--building of ours under way on its target (pushBuilding). Order 85 (pandaro: the reinforcements always to the front, to
--the main group, not on the line): the units out of the lab while the army gathers or pushes go to the army where it is
--(JOIN_KEY, joinLine) by MOVE, and are of it once within LINE_MOVE of one of its units: not in its estimate before,
--never called (the reviewer). Before (order 59) they waited on the line (WAIT_KEY) until the army was on the line.
--Fight or go back (order 59, pandaro; armyFight), in a fight for MIN_ENGAGE, its estimate (fightEstimate): EXIT or
--over (order 60, pandaro; START_ESTIMATE before) it fights (lineFight) in any state; under it, pushing, the push ends
--(leave) and the army steps back toward the line (backStep), the called too; on the line it stays while a tower of ours
--reaches the cell of the line closest to the fight (lineTower), else it steps back.
--Order 68 (pandaro), the retreat by steps, in place of backPoint (from tower to tower to the middle of the base): one
--step at a time, in line, by MOVE, to just out of the longest range of the enemies that follow it, STEP_OUT more
--(the kiting of 14 December): from the closest blob of the ground, on the way to the middle of our base (stepPoint),
--never farther from the base than the army is (order 86).
--There it stops (back): its units come, the commander with the army makes an LLT there (CommanderB:stepTower). Reached
--there and still under EXIT (a fight for MIN_ENGAGE) another step; over START_ESTIMATE it holds there (once a step).
--At most to the old line after a push (then on the line), to the middle of the base from the line. A tower of ours
--still helps: a step that a finished tower of ours reaches stands at it (backTower: the rows and the fight within its
--range, order 61), and while it is alive the army stays there as on the line. Back on the line (order 42) after
--QUIET_FRAMES without a contact, with its estimates over START_ESTIMATE both at the front and where it stands, or at
--once with no unit left (order 86, why vuoto: the new units have their post at the front again, turnLines). A line
--frontline at every change of state, a line backstep at every step (step, army, hold, limit).
--The places of the army on the line: on the cells, on the side of the enemy, across the way to the enemy, a unit
--every LINE_SPACING (order 59: on the point, no step ahead); a place under the fire of a known enemy tower steps back
--(clearOfTowers); a MOVE to its place, given again only once the place moved more than LINE_MOVE. The enemy: the
--closest blob of the ground if it is closer than the closest start of an enemy team, else that start, else the front
--(TacticTM:FrontPoint).
--A blob of the ground within the reach of a contact of one of its units, or that comes toward a cell of the section
--(the post, for the other lines; arriving): the line fights (order 56, lineFight). At every turn the targets are the
--blobs in contact now, the closest to the line first; for each, from the unit closest to it, the units it needs to
--have the estimate ENTER there, all of the line if not enough; who is not needed at the first goes to the next. A
--unit called stays called until the fight ends; who is not called keeps its place. The called FIGHT to a place on an
--arc around their target, on our side (arcPlaces); an order is given again only to a unit whose place moved more
--than LINE_MOVE. Order 84 (pandaro: in a hunt no FIGHT, never past our line): the ones of a hunt MOVE, and a place of
--their arc past our line (BuildingsTM:Passed false) is not given: the unit is called no more, and takes its place. QUIET_FRAMES without a contact, the fight is over and the units go back to their places at once.
--Order 43: only a blob in the lane of the team (BuildingsTM:InLane); a blob of the fight out of the lane ends it at
--once (out). Once the squad takes a mission (a defense) its units leave the lines and go whole, as before. The black
--box has a line push at every step of a push: gather, cancel, start, arrive, hold (once a minute), done, recall,
--t2, t3, leave, exit, dead, nobuilder (order 67: with the cell and the kinds of the target, and end= at its end); a line
--pushvote at every choice of the target, a line boldness once a minute; a line linefight at the end of every fight of a
--line (post: the spot while the army pushes, its cell without one); a line frontline at every change of state of the army; a line spread every 30 seconds

--TEMPORARY: the numbers of the lines
local LINE_SPACING = 60 --@tune 40 120 elmos between two units of a line
local HUNT_SPACING = 80 --@tune 60 120 elmos between two units of the line of a hunt (order 71, the reviewer)
local LINE_MOVE = 150 --@tune 50 350 elmos a place moves, or a unit is away from it, before its MOVE is given again
MilitaryTM.LINE_MOVE = LINE_MOVE --the repair of the push too (PushRepair)
MilitaryTM.LINE_SPACING = LINE_SPACING --the step back too (stepBack, order 61)
local GATHER_SHARE = 0.75 --@tune 0.5 1 of the units of the front line at the gather point before a push goes (order 42)
local GATHER_REACH = 600 --@tune 300 1200 elmos from the gather point within which a unit is there (order 42)
local GATHER_SECONDS = 20 --@tune 10 40 seconds of a gather after which the push goes anyway (order 42)

--the posts: the army 0, our building closest to the enemy (no line) -1, the units that go to the army while it gathers
--or pushes -2 (order 85), the hunts from -3 (military_hunt.lua)
local FRONT_KEY, BUILDING_KEY, JOIN_KEY = 0, -1, -2
local HOLD_FRAMES = 1800 --a line push hold of a group at its spot, once a minute
local START_ESTIMATE = 1 --the estimate over which the army fights (order 59); a push starts over StartAt (order 75)
local STEP_OUT = 100 --elmos past the longest range of the enemies that follow the army, where a step goes (order 68)
local WAIT_FRAMES = 450 --a line pushwait at least every 15 seconds while no push goes (order 40)
local SPREAD_FRAMES = 900 --a line spread every 30 seconds (order 42)

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGetUnitHealth = Spring.GetUnitHealth
local NO_BUILDERS = {} --the builders of a team without BuildersTM (pushRepairers)
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local mathSqrt = math.sqrt
local mathMax = math.max
local mathMin = math.min
local mathFloor = math.floor
local mathExp = math.exp
local HUGE = math.huge
local PI = math.pi

local function byLineKey(a, b) --along the line, the first cell first (linePlaces)
	return a.lineKey < b.lineKey
end

function MilitaryTM:initEscort()
	self.POSTS = {} ---@type integer[] the keys of the posts this turn, in order: the hunts, FRONT_KEY (and JOIN_KEY), or BUILDING_KEY
	self.postCount = 0 ---@type integer how many in POSTS
	self.POST_X, self.POST_Z = {}, {} ---@type table<integer, number>, table<integer, number> post -> where it is
	self.POST_ORDER = {} ---@type table<integer, integer?> post -> its place in POSTS this turn, nil if not a post
	--order 67: the target of the push, one at a time (a copy of a candidate of the vote, military_targets.lua), nil if
	--none; the target of the gather, while gatherX; their tables
	self.PUSH, self.PUSH_TARGET, self.GATHER = nil, {}, {} ---@type table?, table, table
	--what is still to build at the target of the push (pushNeeds): a spot, a geo, the point of a breach or a choke
	self.pushSpot, self.pushGeo = nil, nil ---@type integer?, integer?
	self.pushTowerX, self.pushTowerZ = nil, nil ---@type number?, number?
	self.pushArrived = false ---@type boolean the push has arrived at its target: a point of the line (order 53)
	self.army = "line" ---@type string the state of the army: line, push, back (order 59)
	self.backTower = 0 ---@type integer the tower of ours that reaches the step where the army stands back, 0 if none
	self.backFrom = nil ---@type string? where the retreat by steps started: push (to the old line), line (order 68)
	self.backHold = false ---@type boolean back, the step held over START_ESTIMATE (its line written once)
	self.backRange = 0 ---@type number the range of the enemy used for the last step (order 68)
	self.pushSkip = nil ---@type integer? the cell of the last push ended with no builder: not the next target (57-bis)
	self.LINES = {} ---@type table<integer, table?> post -> its line
	self.ENEMY_STARTS = nil ---@type number[]? x and z of the starts of the enemy teams, in a row, once known
	self.waitReason, self.waitFrame = nil, 0 ---@type string?, integer the last line pushwait
	self.backX, self.backZ = nil, nil ---@type number?, number? where the army stands back, nil if not back (order 41)
	self.gatherX, self.gatherZ, self.gatherFrame = nil, nil, 0 ---@type number?, number?, integer a push gathers (order 42)
	self.ONE_X, self.ONE_Z = {}, {} ---@type number[], number[] the one point of the places of a line (linePoints)
	self.spreadFrame = -SPREAD_FRAMES ---@type integer the last line spread
	self.LINE_W, self.LINE_ENEMY = {}, {} ---@type number[], number[] by point: the weights summed, the enemy (lineWeights)
	self:initHelp() --order 83: the help to a neighbour
	--of the front line at its last linePlaces, for the line spread: the highest and the lowest weight, the cell of the
	--highest, the most advanced builder (its ID and cell, 0 if none)
	self.weightMost, self.weightLeast, self.weightCell, self.advancedID, self.advancedCell = 0, 0, 0, 0, 0
	self.LINE_TARGETS, self.lineTargetCount = {}, 0 ---@type table[], integer the blobs a line fights, closest first (lineEnemy)
	self.FIGHT_UNITS = {} ---@type table[] the units free for a target (lineFight)
	self.fightSerial, self.fightPass = 0, 0 ---@type integer, integer a fight of a line, a pass of lineFight
	self.pushScout, self.pushScoutState = nil, "none" ---@type table?, string the scout of the push (sendPushScout)
end

function MilitaryTM:addPost(count, key, x, z) --the post key at x, z after the count ones; the new count
	count = count + 1
	self.POSTS[count], self.POST_X[key], self.POST_Z[key] = key, x, z
	return count
end

--the posts of the turn (POSTS): with a line, the hunts (order 54, military_hunt.lua), then the army: at the goal of
--the push if it is still one (pushKeep), else at the front or where it stands back; while it pushes or gathers, the
--post of who goes to it (order 85: last, the new units go there; where the army is, armyAt); without a line, our
--building closest to the enemy
function MilitaryTM:makePosts()
	local buildingstm, count = self.ai.buildingstm, 0
	local _, _, fronts = buildingstm:Line()
	if fronts > 0 then
		local T = self:pushKeep()
		for _, HUNT in ipairs(self.HUNTS) do --at its control point while in control (order 66)
			count = self:addPost(count, HUNT.key, HUNT.controlX or HUNT.aimX, HUNT.controlZ or HUNT.aimZ)
		end
		local x, z = buildingstm:ClosestFront(buildingstm.enemyX, buildingstm.enemyZ)
		if T then
			count = self:addPost(count, FRONT_KEY, self:pushPoint(T.x, T.z))
		else
			count = self:addPost(count, FRONT_KEY, self.backX or x, self.backZ or z)
		end
		if T or self.gatherX then
			count = self:addPost(count, JOIN_KEY, self:armyAt())
		end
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

--at the start of the turn: the hunts (order 54: their units take their post), the posts, and the units that keep theirs
--(it is still a post). A unit of a squad that no longer forms, or with a mission, has no post
function MilitaryTM:lookPosts(frame)
	local ORDER, POSTS = self.POST_ORDER, self.POSTS
	for key in pairs(ORDER) do
		ORDER[key] = nil
	end
	self:huntLook(frame)
	self:makePosts()
	for n = 1, self.postCount do
		ORDER[POSTS[n]] = n
	end
	for _, SQUAD in ipairs(self.SQUADS) do
		local free = SQUAD.state ~= "forming" or SQUAD.MISSION or SQUAD.gone
		for _, behaviour in ipairs(SQUAD.MEMBERS) do
			if free then --out of the lines: in line again only at its place
				behaviour.post, behaviour.lineX, behaviour.inLine = nil, nil, false
			elseif not (behaviour.post and ORDER[behaviour.post]) then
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

--where the army is (order 85): the middle of the units of the front line at its last turn; its post if it has none
function MilitaryTM:armyAt()
	local LINE = self.LINES[FRONT_KEY]
	if LINE and LINE.count > 0 then
		return LINE.x, LINE.z
	end
	return self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY]
end

--the post of a unit at x, z: its own if lookPosts kept it, else the last, the front post (a spot only with the push), if
--it reaches it; nil if none
function MilitaryTM:postOf(behaviour, x, z)
	local key = behaviour.post
	if key and self.POST_ORDER[key] then
		return key
	end
	local post = self.POSTS[self.postCount]
	if post and self.ai.mapgm:Reachable(behaviour.UNIT.mtype, x, z, self.POST_X[post], self.POST_Z[post]) then
		return post
	end
end

--the unit goes to its post (postOf); true if it has one
function MilitaryTM:lineUnit(behaviour)
	local x, z = behaviour:Position()
	if not x or behaviour.wounded then
		return false
	end
	local post = self:postOf(behaviour, x, z)
	if post ~= behaviour.post then --in line it stays (order 54ter)
		behaviour.post, behaviour.lineX = post, nil
		if post == JOIN_KEY then
			self:joinText(behaviour, "go", spGetGameFrame(), x, z)
		end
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
		any = self:lineUnit(behaviour) or any
	end
	SQUAD.escorting = any
	return any
end

-- the lines: places and fights, at the end of the turn

local function newLine(anchor)
	return {
		anchor = anchor,
		MEMBERS = {}, --the MilitaryB in it, this turn
		count = 0,
		turn = -1, --the turn of SquadsTM it was looked at last
		x = 0, --the middle of its units
		z = 0,
		reach = 0, --the reach of a contact of its units (MilitaryTM:contactReach)
		fighting = false, --it fights since fightFrame
		blob = 0, --its first target, the last turn with one
		fightId = 0, --the fight, behaviour.called of its units called (order 56)
		orders = 0, --the turns it gave orders in the fight, the black box
		targets = 0, --the targets it had, the black box
		SEEN = {}, --blob ID -> true, the targets it had; false, a blob out of the reach of the tower (order 61)
		outside = 0, --the blobs out of the reach of the tower of the army back, the black box (order 61)
		rows = 1, --the most rows of a point at its last linePlaces (order 61)
		orderFrame = 0, --its last orders
		gap = 0, --the most frames without orders with a contact
		called = 0, --the most units called
		blobMetal = 0,
		fightFrame = 0,
		contactFrame = 0,
		units = 0, --at the start of the fight
		fallen = 0, --its units dead in the fight
		killed = 0, --metal, the black box only
		lost = 0, --metal
		range = 0, --the longest range of its units
		force = 0, --metal of its units, for Estimate (a line is a squad for it: MEMBERS, UNIT, force, hitFrame, hitRange)
		UNIT = nil, --the UNIT of the squad of its first unit (its layer)
		hitFrame = 0, --for Circle: a line keeps no hit
		hitRange = 0,
		holdFrame = 0, --its last line push arrive or hold
		placeX = nil, --the middle of its places, at its last linePlaces
		placeZ = nil,
		arriveFrame = nil, --at its spot since, nil if not there
		lostAll = 0, --metal of its units dead, fight or not (the black box)
		killedAll = 0, --metal of the enemies killed in its fights (the black box, order 53)
	}
end

--the unit in the line of its post, if it is one (turnLines); UNIT: the one of its squad
function MilitaryTM:lineAdd(behaviour, UNIT, turn)
	local anchor = behaviour.post
	if anchor and self.POST_ORDER[anchor] and not behaviour.wounded then
		local LINE = self.LINES[anchor]
		if not LINE then
			LINE = newLine(anchor)
			self.LINES[anchor] = LINE
		end
		if LINE.turn ~= turn then
			LINE.turn, LINE.count, LINE.force, LINE.UNIT = turn, 0, 0, UNIT
		end
		LINE.count, LINE.force = LINE.count + 1, LINE.force + behaviour.UNIT.metalCost
		LINE.MEMBERS[LINE.count] = behaviour
	end
end

--the lines of the units of the squads that form with no mission: their units, their places, their fights; a line with
--no unit left, or whose post is no longer one, ends its fight, lets its spot go and goes
function MilitaryTM:turnLines(frame)
	local LINES, turn = self.LINES, self.squadstm.turn
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.state == "forming" and not SQUAD.MISSION and not SQUAD.gone and SQUAD.escorting then
			for _, behaviour in ipairs(SQUAD.MEMBERS) do
				self:lineAdd(behaviour, SQUAD.UNIT, turn)
			end
		end
	end
	for _, scout in ipairs(self.SCOUTS) do --the scouts in a hunt (order 71)
		if scout.hunt then
			self:lineAdd(scout, scout.UNIT, turn)
		end
	end
	for anchor, LINE in pairs(LINES) do
		if LINE.turn ~= turn then
			LINE.count = 0
		end
		Toolbox.ClearTail(LINE.MEMBERS, LINE.count)
		if LINE.count == 0 then
			if LINE.fighting then
				self:endLineFight(LINE, LINE.fallen >= LINE.units and "dead" or "over", frame)
			end
			if anchor == FRONT_KEY and self.PUSH then
				self:pushEnd(LINE, "dead", frame, 0)
			end
			self:HuntLineGone(LINE)
			LINES[anchor] = nil
		else
			self:turnLine(LINE, frame)
		end
	end
	if self.PUSH and not LINES[FRONT_KEY] then --order 57-bis: nobody goes there
		self:pushEnd(nil, "dead", frame, 0)
	end
	if self.army == "back" and not LINES[FRONT_KEY] then --order 86: an army with no unit does not stand back
		self.backX, self.backZ, self.backFrom, self.backTower, self.backHold = nil, nil, nil, 0, false
		self:armyTo(nil, "line", "vuoto", frame, 0, 0)
	end
	self:pushNoBuilder(frame)
	self:pushStart(frame)
	self:boldnessLine(frame)
end

--the middle of the units of the line and the reach of their contact; false if none is there
function MilitaryTM:lineCentre(LINE)
	local sumX, sumZ, placed, reach, range = 0, 0, 0, 0, 0
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local x, z = behaviour:Position()
		behaviour.lineAtX, behaviour.lineAtZ = x, z --where it is this turn (lineEnemy, lineSpread)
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

--a blob of the ground in contact with the line or that comes toward it, the closest to its middle, nil if none (order
--42); all of them in LINE_TARGETS, the closest first, lineTargetCount of them (order 56): in contact with one of its units (within the reach of the line, its radius too), or it comes toward (arriving) a
--cell of the section (the army on the line) or the post (the others, the army pushing). The army back: only from
--where it stands, in contact or coming (order 41)
function MilitaryTM:lineEnemy(LINE)
	local x, z, reach, MEMBERS = LINE.x, LINE.z, LINE.reach, LINE.MEMBERS
	local back = LINE.anchor == FRONT_KEY and self.army == "back"
	local XS, ZS, points = self.ai.buildingstm:Line()
	if LINE.anchor ~= FRONT_KEY or self.army ~= "line" then
		XS, ZS, points = self.ONE_X, self.ONE_Z, 1
		XS[1], ZS[1] = self.POST_X[LINE.anchor], self.POST_Z[LINE.anchor]
		x, z = back and XS[1] or x, back and ZS[1] or z
	end
	local units = back and 0 or LINE.count
	local TARGETS, count = self.LINE_TARGETS, 0
	local buildingstm = self.ai.buildingstm
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local found = false
		local lane = buildingstm:InLane(BLOB.POS.x, BLOB.POS.z) --out of the lane: not ours (order 43)
		for n = 1, lane and units or 0 do
			local unitX = MEMBERS[n].lineAtX
			if unitX and self:inFight(BLOB, unitX, MEMBERS[n].lineAtZ, reach) then
				found = true
				break
			end
		end
		for n = 1, (found or not lane) and 0 or points do
			if
				XS[n]
				and (back and self:inFight(BLOB, XS[n], ZS[n], reach) or self:arriving(BLOB, XS[n], ZS[n], reach))
			then
				found = true
				break
			end
		end
		if found then --by the distance (insertion)
			local distance = Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
			BLOB.lineDistance = distance
			local k = count
			while k > 0 and TARGETS[k].lineDistance > distance do
				TARGETS[k + 1] = TARGETS[k]
				k = k - 1
			end
			TARGETS[k + 1], count = BLOB, count + 1
		end
	end
	Toolbox.ClearTail(TARGETS, count)
	self.lineTargetCount = count
	return TARGETS[1]
end

--the line fights (lineFight at every turn with a target; it ends after QUIET_FRAMES without contact, or at once when its
--last target left the lane, and its units go back to their places), or starts to fight a blob in contact or that
--comes, or keeps its places
function MilitaryTM:turnLine(LINE, frame)
	if LINE.anchor == JOIN_KEY then --who goes to the army (order 85): never a fight
		self:joinLine(LINE, frame)
		return
	end
	if not self:lineCentre(LINE) then
		return
	end
	self:linePush(LINE, frame)
	self:lineSpread(LINE, frame)
	if self:armyFight(LINE, frame) then
		return
	end
	local BLOB = self:lineEnemy(LINE)
	if LINE.fighting then
		if BLOB then
			LINE.contactFrame, LINE.blob = frame, BLOB.id
			LINE.gap = mathMax(LINE.gap, frame - LINE.orderFrame)
			self:lineFight(LINE, frame)
			self:lineFar(LINE)
			return
		end
		local FOUGHT = self.ai.blobsam:BlobByID(LINE.blob)
		if FOUGHT and not self.ai.buildingstm:InLane(FOUGHT.POS.x, FOUGHT.POS.z) then --out of the lane (order 43)
			self:endLineFight(LINE, "out", frame)
		elseif frame - LINE.contactFrame >= MilitaryTM.QUIET_FRAMES then
			self:endLineFight(LINE, FOUGHT and "over" or "gone", frame)
		else
			self:lineFar(LINE)
			return
		end
		self:linePlaces(LINE, frame)
		return
	end
	if BLOB then
		self.fightSerial = self.fightSerial + 1
		LINE.fighting, LINE.blob, LINE.blobMetal, LINE.fightFrame = true, BLOB.id, BLOB.metal, frame
		LINE.contactFrame, LINE.units, LINE.killed, LINE.lost, LINE.fallen = frame, LINE.count, 0, 0, 0
		LINE.far, LINE.fightId, LINE.orders, LINE.targets, LINE.gap, LINE.called = 0, self.fightSerial, 0, 0, 0, 0
		LINE.outside = 0
		LINE.orderFrame = frame
		for id in pairs(LINE.SEEN) do
			LINE.SEEN[id] = nil
		end
		self:lineFight(LINE, frame)
		self:lineFar(LINE)
		return
	end
	self:linePlaces(LINE, frame)
end

local CALLED_FIRST = 1e12 --added to the key of a unit not called yet (lineFight)

local function byFightKey(a, b) --the closest to the target first; by the radius, then by the angle (arcPlaces)
	return a.fightKey < b.fightKey
end

--the units for the targets of the line (LINE_TARGETS, the closest first; order 56, pandaro: the line turns toward who
--attacks it). For each target, of the units not taken by one before, the ones called first (so a target that moves
--little, or changes its name on the spot, gets no new order), each from the closest to it, until their metal is the
--metal with which the estimate there is ENTER (NeedOfFight). ENTER, 3: with forces that all fire together, who is N
--times stronger loses about 1 - sqrt(1 - 1/N^2) of its units: all when even, 25% at 1.5, 13% at 2, 6% at 3, 3% at 4;
--over 3 there is little to gain. Not enough: all of them. A unit called before and not taken now keeps its order
--(nobody goes back while there is a contact); the others keep their places (linePlaces). The taken to arcPlaces. The
--army back (order 61, pandaro): a blob is a target only within the range on the ground of the tower where it stands
--(backTower); the others call nobody (outside, the black box)
function MilitaryTM:lineFight(LINE, frame)
	local TARGETS, MEMBERS = self.LINE_TARGETS, LINE.MEMBERS
	local pass, ordered, called = self.fightPass + 1, 0, 0
	self.fightPass = pass
	local TOWER = LINE.anchor == FRONT_KEY and self.army == "back" and self:towerCard(self.backTower) or nil
	for t = 1, self.lineTargetCount do
		local BLOB = TARGETS[t]
		local targetX, targetZ = BLOB.POS.x, BLOB.POS.z
		if TOWER and not self:inTower(TOWER, targetX, targetZ) then
			if LINE.SEEN[BLOB.id] == nil then
				LINE.SEEN[BLOB.id], LINE.outside = false, LINE.outside + 1
			end
		else
			ordered = ordered + self:fightTarget(LINE, BLOB, pass)
		end
	end
	for n = 1, LINE.count do
		called = called + (MEMBERS[n].called == LINE.fightId and 1 or 0)
	end
	LINE.called = mathMax(LINE.called, called)
	if ordered > 0 then
		LINE.orders, LINE.orderFrame = LINE.orders + 1, frame
	end
	self:linePlaces(LINE, frame)
end

--the tower card of ours (of AlliesAM) of the id, finished; nil if none (order 61)
function MilitaryTM:towerCard(id)
	for _, CARD in ipairs(id > 0 and self.ai.alliesam:List(self.teamId, "turret") or NO_BUILDERS) do
		if CARD.id == id then
			return CARD.finished and CARD.x and CARD or nil
		end
	end
	return nil
end

function MilitaryTM:inTower(CARD, x, z) --x, z within the range on the ground of the tower (order 61)
	local range = CARD.UNIT.RANGE.G
	return Toolbox.DistanceSquared(CARD.x, CARD.z, x, z) <= range * range
end

--the units of the line for the target BLOB in the pass of lineFight (see there), to arcPlaces; how many orders
function MilitaryTM:fightTarget(LINE, BLOB, pass)
	local FREE, MEMBERS = self.FIGHT_UNITS, LINE.MEMBERS
	local targetX, targetZ = BLOB.POS.x, BLOB.POS.z
	local free = 0
	for n = 1, LINE.count do
		local behaviour = MEMBERS[n]
		if behaviour.fightPass ~= pass then
			local x, z = behaviour.lineAtX, behaviour.lineAtZ
			free = free + 1
			FREE[free] = behaviour
			behaviour.fightKey = (x and Toolbox.DistanceSquared(x, z, targetX, targetZ) or HUGE)
				+ (behaviour.called == LINE.fightId and 0 or CALLED_FIRST)
		end
	end
	Toolbox.ClearTail(FREE, free)
	if free == 0 then
		return 0
	end
	table.sort(FREE, byFightKey)
	self:Estimate(LINE, targetX, targetZ, BLOB)
	local need, metal, take = self:NeedOfFight(MilitaryTM.ENTER), 0, 0
	while take < free and (take == 0 or metal < need) do
		take = take + 1
		metal = metal + (FREE[take].UNIT.metalCost or 0)
	end
	if metal < need then
		take = free
	end
	for n = 1, take do
		FREE[n].fightPass = pass
	end
	if not LINE.SEEN[BLOB.id] then
		LINE.SEEN[BLOB.id], LINE.targets = true, LINE.targets + 1
	end
	return self:arcPlaces(LINE, BLOB, take)
end

--the places of the first take units of FIGHT_UNITS (order 56, as military_arc.lua): on an arc around the target, on
--our side (centred on the way from the target to the point of the line closest to it: linePoints), at ARC_RANGE of the
--range of the unit, a unit every LINE_SPACING, at most a half circle; a full arc goes on one LINE_SPACING farther.
--Different ranges make different arcs. The units of an arc in the order of their angle around the target, so they do
--not cross. A FIGHT only to a unit not called yet, or whose place moved more than LINE_MOVE; how many
function MilitaryTM:arcPlaces(LINE, BLOB, take)
	local FREE = self.FIGHT_UNITS
	local targetX, targetZ = BLOB.POS.x, BLOB.POS.z
	local XS, ZS, points = self:linePoints(LINE)
	local pointX, pointZ, closest = LINE.x, LINE.z, HUGE
	for k = 1, points do
		local distance = Toolbox.DistanceSquared(XS[k], ZS[k], targetX, targetZ)
		if distance < closest then
			pointX, pointZ, closest = XS[k], ZS[k], distance
		end
	end
	local wayX, wayZ = targetX - pointX, targetZ - pointZ --toward the target
	local length = mathSqrt(wayX * wayX + wayZ * wayZ)
	local centre = length > 0 and math.atan2(-wayZ, -wayX) or math.atan2(LINE.z - targetZ, LINE.x - targetX)
	for n = 1, take do --by the radius (the range), then by the angle around the target from the centre
		local behaviour = FREE[n]
		local x, z = behaviour.lineAtX, behaviour.lineAtZ
		local angle = x and math.atan2(z - targetZ, x - targetX) - centre or 0
		angle = angle > PI and angle - 2 * PI or angle < -PI and angle + 2 * PI or angle
		behaviour.fightRadius = mathMax(LINE_SPACING, MilitaryTM.ARC_RANGE * (behaviour.UNIT.maxRange or 0))
		behaviour.fightKey = behaviour.fightRadius * 16 + angle
	end
	for n = take + 1, #FREE do
		FREE[n].fightKey = HUGE
	end
	table.sort(FREE, byFightKey)
	local ordered, first, radius, far = 0, 1, 0, LINE_MOVE * LINE_MOVE
	local frame = spGetGameFrame()
	local hunt, buildingstm = LINE.anchor < JOIN_KEY, self.ai.buildingstm --of a hunt (order 84)
	while first <= take do
		local base = FREE[first].fightRadius
		radius = mathMax(base, radius) --after a full arc of the same range: one LINE_SPACING farther
		local most = mathFloor(PI * radius / LINE_SPACING) + 1
		local last = first
		while last < take and last - first + 1 < most and FREE[last + 1].fightRadius == base do
			last = last + 1
		end
		local step = LINE_SPACING / radius
		for n = first, last do
			local behaviour = FREE[n]
			local angle = centre + (n - (first + last) / 2) * step
			local x, z = targetX + radius * math.cos(angle), targetZ + radius * math.sin(angle)
			x, z = mathMin(Game.mapSizeX - 8, mathMax(8, x)), mathMin(Game.mapSizeZ - 8, mathMax(8, z))
			local unitX, unitZ = behaviour.lineAtX, behaviour.lineAtZ
			local new = behaviour.called ~= LINE.fightId or not behaviour.fightX --after a step back too (order 61)
			local stepping = frame < (behaviour.stepUntil or 0)
			local moved = new or Toolbox.DistanceSquared(x, z, behaviour.fightX, behaviour.fightZ) > far
			if hunt and buildingstm:Passed(x, z) == false then
				behaviour.called, behaviour.fightX = nil, nil
			elseif unitX and not stepping and moved then
				local command = hunt and CMD.MOVE or CMD.FIGHT
				behaviour:Order(command, x, z, self.squadstm:unitTimeout(behaviour, unitX, unitZ, x, z))
				behaviour.called, behaviour.fightX, behaviour.fightZ = LINE.fightId, x, z
				behaviour.lineX = nil --back to its place after the fight
				ordered = ordered + 1
			end
		end
		radius = last < take and FREE[last + 1].fightRadius == base and radius + LINE_SPACING or 0
		first = last + 1
	end
	return ordered
end

--the black box only: the farthest a unit of the line in a fight is from its closest point (linePoints), kept in far
function MilitaryTM:lineFar(LINE)
	if not DebugGM.BLACKBOX then
		return
	end
	local XS, ZS, points = self:linePoints(LINE)
	local far = LINE.far * LINE.far
	for n = 1, LINE.count do
		local x, z = LINE.MEMBERS[n].lineAtX, LINE.MEMBERS[n].lineAtZ
		local closest = HUGE
		for k = 1, x and points or 0 do
			closest = mathMin(closest, Toolbox.DistanceSquared(x, z, XS[k], ZS[k]))
		end
		far = closest < HUGE and mathMax(far, closest) or far
	end
	LINE.far = mathSqrt(far)
end

--the side of the enemy from x, z (order 50): the closest blob of the ground if it is closer than enemySide, else that;
--nil if none
function MilitaryTM:lineEnemySide(x, z)
	local bestX, bestZ = self:enemySide(x, z)
	local closest = bestX and Toolbox.DistanceSquared(x, z, bestX, bestZ) or HUGE
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local distance = Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
		if distance < closest then
			bestX, bestZ, closest = BLOB.POS.x, BLOB.POS.z, distance
		end
	end
	return bestX, bestZ
end

--the most advanced builder of ours (order 50): of the builders of the team, the commander too, not fled, in our lane and
--out of the base, the closest to the enemy (enemySide); x, z, its buildpower and ID; nil if none
function MilitaryTM:advancedBuilder()
	local builderstm, buildingstm = self.ai.builderstm, self.ai.buildingstm
	local bestX, bestZ, best, least = nil, nil, nil, HUGE ---@type number?, number?, table?, number
	for _, builder in ipairs(builderstm.LIST) do
		local x, _, z = nil, nil, nil
		if not builder.home then
			x, _, z = spGetUnitPosition(builder.id)
		end
		if x and buildingstm:InLane(x, z) and not builderstm:InBase(x, z) then
			local enemyX, enemyZ = self:enemySide(x, z)
			local distance = enemyX and Toolbox.DistanceSquared(x, z, enemyX, enemyZ) or HUGE
			if distance < least or not best then
				bestX, bestZ, best, least = x, z, builder, distance
			end
		end
	end
	if not best then
		return nil
	end
	return bestX, bestZ, best.UNIT.buildSpeed or 0, best.id
end

--the weights of the points of a line (order 50, pandaro; order 83, pandaro: more units where the enemy presses more,
--no stretch naked, fewer where the towers cover already): 1 + pressure * (1 - towers / (towers + enemy)) + builder.
--Enemy: of the blobs of the ground, metal times the gaussian of their distance from the point; pressure: its enemy over
--the enemy of the whole line, times the points (the pressure sums to what the bases sum; 0 with no enemy); towers: the
--metal of our towers of the ground finished (AlliesAM.TURRET_LIST) that may fire at the point (ControlAM.ReachPart, as
--the balance); builder: the gaussian of the distance of the most advanced builder (advancedBuilder) times its
--buildpower / 100 (pandaro: 0.8 a builder of level 1, 2.1 one of level 2). The width of the gaussians: range, the
--longest of the line. In LINE_W summed along the line; the sum of all of them. With front, the numbers of the line
--spread
function MilitaryTM:lineWeights(XS, ZS, points, range, front)
	local W, ENEMY, all = self.LINE_W, self.LINE_ENEMY, 0
	local spread = 2 * range * range
	local BLOBS = self.ai.blobsam:Blobs("G")
	for k = 1, points do
		local enemy = 0
		for n = 1, spread > 0 and #BLOBS or 0 do
			local BLOB = BLOBS[n]
			enemy = enemy
				+ BLOB.metal * mathExp(-Toolbox.DistanceSquared(XS[k], ZS[k], BLOB.POS.x, BLOB.POS.z) / spread)
		end
		ENEMY[k], all = enemy, all + enemy
	end
	local TURRETS, reachPart = self.ai.alliesam.TURRET_LIST, ControlAM.ReachPart
	local builderX, builderZ, power, builderID = nil, nil, 0, 0 ---@type number?, number?, number, integer?
	if spread > 0 then
		builderX, builderZ, power, builderID = self:advancedBuilder()
	end
	local total, highest, lowest, cell = 0, -HUGE, HUGE, 1
	for k = 1, points do
		local weight = 1
		if all > 0 and ENEMY[k] > 0 then
			local towers = 0
			for n = 1, #TURRETS do
				local TURRET = TURRETS[n]
				local reach = TURRET.UNIT.RANGE.G or 0
				if reach > 0 then
					local distance = Toolbox.DistanceSquared(XS[k], ZS[k], TURRET.x, TURRET.z)
					towers = towers + TURRET.UNIT.metalCost * reachPart(reach, distance)
				end
			end
			weight = weight + ENEMY[k] / all * points * (1 - towers / (towers + ENEMY[k]))
		end
		if builderX then
			weight = weight + mathExp(-Toolbox.DistanceSquared(XS[k], ZS[k], builderX, builderZ) / spread) * power / 100
		end
		total = total + weight
		W[k] = total
		if weight > highest then
			highest, cell = weight, k
		end
		lowest = mathMin(lowest, weight)
	end
	if front then
		local grid = self.ai.gridgm
		self.weightMost, self.weightLeast = highest, lowest
		self.weightCell = grid:RawPosToIndex(XS[cell], ZS[cell]) or 0
		self.advancedID = builderX and builderID or 0
		self.advancedCell = builderX and grid:RawPosToIndex(builderX, builderZ) or 0
	end
	return total
end

--the point of a line where the metal at along the line falls (order 50): the first whose weight summed (LINE_W) over the
--total is more than at over the metal of the line, the last at most
function MilitaryTM:weightPoint(at, metal, total, points)
	local part, W = metal > 0 and at / metal or 0.5, self.LINE_W
	for k = 1, points - 1 do
		if W[k] / total > part then
			return k
		end
	end
	return points
end

--x, z, or the first point toward the middle of the base, a cell at a time, out of the fire of the known enemy towers of
--the ground (ThreatAM.THREAT_STATIC, layer G); the middle of the base at most (order 50, pandaro)
function MilitaryTM:clearOfTowers(x, z)
	local grid, STATIC = self.ai.gridgm, self.ai.threatam.THREAT_STATIC.G
	local i = grid:RawPosToIndex(x, z)
	if not i or STATIC:Get(i) <= 0 then
		return x, z
	end
	local baseX, baseZ = self.ai.buildingstm:BaseCentre() --only here: it goes through our buildings (order 61)
	if not baseX then
		return x, z
	end
	local length = mathSqrt(Toolbox.DistanceSquared(x, z, baseX, baseZ))
	for step = 1, mathFloor(length / grid.gridSize) do
		local pointX = x + (baseX - x) * step * grid.gridSize / length
		local pointZ = z + (baseZ - z) * step * grid.gridSize / length
		i = grid:RawPosToIndex(pointX, pointZ)
		if i and STATIC:Get(i) <= 0 then
			return pointX, pointZ
		end
	end
	return baseX, baseZ
end

--the points of the places of a line: the cells of the section for the army on the line (order 42), else its one point:
--the post (the goal of the push, where the army stands back), the gather point while the army gathers; XS, ZS, how many
function MilitaryTM:linePoints(LINE)
	local ONE_X, ONE_Z = self.ONE_X, self.ONE_Z
	if LINE.anchor == FRONT_KEY and self.army == "line" then
		if self.gatherX then
			ONE_X[1], ONE_Z[1] = self.gatherX, self.gatherZ
			return ONE_X, ONE_Z, 1
		end
		local XS, ZS, cells = self.ai.buildingstm:Line()
		if cells > 0 then
			return self:helpPoints(XS, ZS, cells) --order 83: with the stretches of the neighbours helped
		end
	end
	local x = self.POST_X[LINE.anchor]
	ONE_X[1], ONE_Z[1] = x, self.POST_Z[LINE.anchor]
	return ONE_X, ONE_Z, x and 1 or 0
end

--every unit of the line to its place (order 42; order 50, pandaro): the units in order along the line (from the first
--point of linePoints to the last: lineKey; by their place, else where they are), so they do not cross and keep their
--order; the metal of the line follows the weights of the points (lineWeights): a unit goes to the point where the half
--of its metal falls (weightPoint). The place: on its point (order 59, pandaro), the units of a point across the way to
--the enemy (lineEnemySide), a unit every LINE_SPACING; every place out of the fire of the enemy towers (clearOfTowers,
--order 61: every place, not only the middle). The army back at a tower of ours, its one point (order 61, pandaro): a
--row never longer than the range on the ground of the tower, floor(range / LINE_SPACING) + 1 units at most, the others
--in the row behind, one LINE_SPACING closer to the middle of the base, and so on; the units in the same order (rows,
--the most rows of a point, in the line spread). A MOVE only to a unit whose place moved more than LINE_MOVE since its
--last one, or that is farther than LINE_MOVE from it once that order is over
function MilitaryTM:linePlaces(LINE, frame)
	local XS, ZS, points = self:linePoints(LINE)
	local MEMBERS, count = LINE.MEMBERS, LINE.count
	if points == 0 or count == 0 then
		return
	end
	if points > 1 then
		local ax, az = XS[1], ZS[1]
		local wx, wz = XS[points] - ax, ZS[points] - az
		for n = 1, count do
			local behaviour = MEMBERS[n]
			local x, z = behaviour.lineX, behaviour.lineZ
			if not x then
				x, z = behaviour:Position()
			end
			behaviour.lineKey = x and (x - ax) * wx + (z - az) * wz or HUGE
		end
		table.sort(MEMBERS, byLineKey)
	end
	local range, metal = 0, 0
	for n = 1, count do
		range = mathMax(range, MEMBERS[n].UNIT.maxRange or 0)
		metal = metal + (MEMBERS[n].UNIT.metalCost or 0)
	end
	local total = points
	if points > 1 then
		total = self:lineWeights(XS, ZS, points, range, LINE.anchor == FRONT_KEY)
		if LINE.anchor == FRONT_KEY and XS == self.HELP_X then
			total = self:helpWeights(points, total) --order 83: the part of the help of every neighbour
		end
	end
	local TOWER = points == 1 and LINE.anchor == FRONT_KEY and self.army == "back" and self:towerCard(self.backTower)
	local row = TOWER and mathFloor(TOWER.UNIT.RANGE.G / LINE_SPACING) + 1 or count --units in a row at most
	local baseX, baseZ = nil, nil ---@type number?, number?
	if TOWER then
		baseX, baseZ = self.ai.buildingstm:BaseCentre()
	end
	local sumX, sumZ, placed, first, before = 0, 0, 0, 1, 0
	LINE.rows = 1
	if LINE.anchor == FRONT_KEY then
		for team in pairs(self.HELP_UNITS) do
			self.HELP_UNITS[team] = 0
		end
	end
	while first <= count do
		local after = before + (MEMBERS[first].UNIT.metalCost or 0)
		local point = points > 1 and self:weightPoint((before + after) / 2, metal, total, points) or 1
		local last = first
		while last < count do
			local upTo = after + (MEMBERS[last + 1].UNIT.metalCost or 0)
			if points > 1 and self:weightPoint((after + upTo) / 2, metal, total, points) ~= point then
				break
			end
			last, after = last + 1, upTo
		end
		local anchorX, anchorZ = XS[point], ZS[point]
		local enemyX, enemyZ = self:lineEnemySide(anchorX, anchorZ)
		local dx, dz = (enemyX or anchorX) - anchorX, (enemyZ or anchorZ) - anchorZ
		local length = mathSqrt(dx * dx + dz * dz)
		if length > 0 then
			dx, dz = dx / length, dz / length
			local backX, backZ = -dx, -dz --the rows behind: toward the middle of the base
			local toBase = baseX and mathSqrt(Toolbox.DistanceSquared(anchorX, anchorZ, baseX, baseZ)) or 0
			if toBase > 0 then
				backX, backZ = (baseX - anchorX) / toBase, (baseZ - anchorZ) / toBase
			end
			LINE.rows = mathMax(LINE.rows, mathFloor((last - first) / row) + 1)
			for n = first, last do
				if XS == self.HELP_X then --order 83: the units of the help of every neighbour
					local team = self.HELP_TEAM[point]
					self.HELP_UNITS[team] = (self.HELP_UNITS[team] or 0) + 1
				end
				if not LINE.fighting or MEMBERS[n].called ~= LINE.fightId then --the called fight (order 56)
					local behind = mathFloor((n - first) / row)
					local rowFirst = first + behind * row
					local rowLast = mathMin(last, rowFirst + row - 1)
					local space = LINE.anchor < JOIN_KEY and HUNT_SPACING or LINE_SPACING
					local side, back = (n - (rowFirst + rowLast) / 2) * space, behind * space
					local x = anchorX - dz * side + backX * back
					local z = anchorZ + dx * side + backZ * back
					x, z = self:clearOfTowers(x, z)
					x, z = self:linePlace(MEMBERS[n], x, z, frame)
					sumX, sumZ, placed = sumX + x, sumZ + z, placed + 1
				end
			end
		end
		first, before = last + 1, after
	end
	if placed > 0 then
		LINE.placeX, LINE.placeZ = sumX / placed, sumZ / placed
	end
	if LINE.anchor == FRONT_KEY then
		self:helpLines(frame)
	end
end

--the unit to its place x, z (in the map), as linePlaces says, by MOVE; by FIGHT in the army that pushes (order 53,
--pandaro: who fires from afar stops at its range, who has a short one goes on) only. Order 84 (pandaro): in a hunt by
--MOVE, never FIGHT; and a unit of a hunt past our line (BuildingsTM:Passed false) has its MOVE again at every turn,
--its place the same or not; the place. A
--unit within LINE_MOVE of its place is in line (inLine, order 54) from then on, whatever its post (order 54ter), until
--its squad takes a mission
function MilitaryTM:linePlace(behaviour, x, z, frame)
	local far = LINE_MOVE * LINE_MOVE
	x, z = mathMin(Game.mapSizeX - 8, mathMax(8, x)), mathMin(Game.mapSizeZ - 8, mathMax(8, z))
	local unitX, unitZ = behaviour:Position()
	local distance = unitX and Toolbox.DistanceSquared(unitX, unitZ, x, z) or HUGE
	local moved = not behaviour.lineX or Toolbox.DistanceSquared(x, z, behaviour.lineX, behaviour.lineZ) > far
	local away = unitX and frame >= (behaviour.lineTimeout or 0) and distance > far
	behaviour.inLine = behaviour.inLine or distance <= far
	local post = behaviour.post
	local out = unitX and post and post < JOIN_KEY and self.ai.buildingstm:Passed(unitX, unitZ) == false
	if unitX and (moved or away or out) and frame >= (behaviour.stepUntil or 0) then --not while it steps back (order 61)
		local timeout = self.squadstm:unitTimeout(behaviour, unitX, unitZ, x, z)
		behaviour.lineX, behaviour.lineZ, behaviour.lineTimeout = x, z, timeout
		local fight = post == FRONT_KEY and self.army == "push"
		behaviour:Order(fight and CMD.FIGHT or CMD.MOVE, x, z, timeout)
	end
	return x, z
end

--order 85: every unit that goes to the army (JOIN_KEY, see the top) to where the army is (armyAt, its post) by MOVE,
--as linePlace gives it; within LINE_MOVE of a unit of the army (the front line of this turn) it is of the army: its
--post is FRONT_KEY, and from the next turn it is in the line, its estimate and its fights. A line join in=
function MilitaryTM:joinLine(LINE, frame)
	local x, z = self.POST_X[JOIN_KEY], self.POST_Z[JOIN_KEY]
	local ARMY, near = self.LINES[FRONT_KEY], LINE_MOVE * LINE_MOVE
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local unitX, unitZ = behaviour:Position()
		local joined = false
		for k = 1, unitX and ARMY and ARMY.count or 0 do
			local armyX, armyZ = ARMY.MEMBERS[k]:Position()
			joined = joined or armyX ~= nil and Toolbox.DistanceSquared(unitX, unitZ, armyX, armyZ) <= near
		end
		if joined then
			behaviour.post, behaviour.lineX = FRONT_KEY, nil
			self:joinText(behaviour, "in", frame, unitX, unitZ)
		elseif x then
			self:linePlace(behaviour, x, z, frame)
		end
	end
end

--"[SGO bb] <frame> <team> join event=go unit=12 def=armflash army=push x=300 z=420 armyx=900 armyz=1400" (order 85):
--a new unit sent to the army (go: where it is, where the army is) and arrived (in: frames, since it went)
function MilitaryTM:joinText(behaviour, event, frame, x, z)
	if not DebugGM.BLACKBOX then
		return
	end
	local text
	if event == "go" then
		behaviour.joinFrame = frame
		text = string.format(
			"event=go unit=%d def=%s army=%s x=%d z=%d armyx=%d armyz=%d",
			behaviour.id or 0,
			behaviour.UNIT.name or "?",
			self.gatherX and "gather" or self.army,
			x or 0,
			z or 0,
			self.POST_X[JOIN_KEY] or 0,
			self.POST_Z[JOIN_KEY] or 0
		)
	else
		text = string.format(
			"event=in unit=%d def=%s army=%s x=%d z=%d frames=%d",
			behaviour.id or 0,
			behaviour.UNIT.name or "?",
			self.gatherX and "gather" or self.army,
			x or 0,
			z or 0,
			frame - (behaviour.joinFrame or frame)
		)
	end
	DebugGM.BB(frame, self.teamId, "join", text)
end

--"[SGO bb] <frame> <team> spread units=20 cells=12 near=10 metal=1800 wmax=2.80 wmin=1.00 maxcell=812 builder=40
--bcell=813 bmetal=540" (order 42), every SPREAD_FRAMES: the units of the front line, the cells of the section, the cells
--with a unit within a cell of them, the metal of the line; order 50: the highest and the lowest weight of lineWeights,
--the cell of the highest, the most advanced builder and its cell (0 if none), the metal of the line within a cell of it
function MilitaryTM:lineSpread(LINE, frame)
	if not DebugGM.BLACKBOX or LINE.anchor ~= FRONT_KEY or frame - self.spreadFrame < SPREAD_FRAMES then
		return
	end
	self.spreadFrame = frame
	local XS, ZS, cells = self.ai.buildingstm:Line()
	local reach, MEMBERS, near = self.ai.gridgm.gridSize ^ 2, LINE.MEMBERS, 0
	for k = 1, cells do
		for n = 1, LINE.count do
			local x = MEMBERS[n].lineAtX
			if x and Toolbox.DistanceSquared(x, MEMBERS[n].lineAtZ, XS[k], ZS[k]) <= reach then
				near = near + 1
				break
			end
		end
	end
	local builderMetal, x, _, z = 0, nil, nil, nil
	if self.advancedID > 0 then
		x, _, z = spGetUnitPosition(self.advancedID)
	end
	for n = 1, x and LINE.count or 0 do
		local unitX = MEMBERS[n].lineAtX
		if unitX and Toolbox.DistanceSquared(unitX, MEMBERS[n].lineAtZ, x, z) <= reach then
			builderMetal = builderMetal + (MEMBERS[n].UNIT.metalCost or 0)
		end
	end
	local text = string.format(
		"units=%d cells=%d near=%d metal=%d wmax=%.2f wmin=%.2f maxcell=%d builder=%d bcell=%d bmetal=%d rows=%d",
		LINE.count,
		cells,
		near,
		LINE.force,
		self.weightMost,
		self.weightLeast,
		self.weightCell,
		self.advancedID,
		self.advancedCell,
		builderMetal,
		LINE.rows or 1
	)
	DebugGM.BB(frame, self.teamId, "spread", text)
end

--a unit of ours hit: the line in a fight it is in has a contact
function MilitaryTM:LineHit(behaviour, frame)
	local LINE = behaviour.post and self.LINES[behaviour.post]
	if LINE and LINE.fighting then
		LINE.contactFrame = frame
	end
end

--the estimate of the fight of the line where its blob is (order 42), with the metal of the whole line; at its middle if
--the blob is gone. The estimate, and where
function MilitaryTM:fightEstimate(LINE)
	local BLOB = self.ai.blobsam:BlobByID(LINE.blob)
	local x, z = LINE.x, LINE.z
	if BLOB then
		x, z = BLOB.POS.x, BLOB.POS.z
	end
	return self:Estimate(LINE, x, z, BLOB), x, z
end

--the army in a fight with its estimate limit or under (order 59), any time; else false. For the push (pushBlock):
--START_ESTIMATE for a new one, EXIT for the gather (order 60)
function MilitaryTM:armyLosing(limit)
	local LINE = self.LINES[FRONT_KEY]
	return LINE ~= nil and LINE.fighting and self:fightEstimate(LINE) <= limit
end

--fight or go back (order 59, pandaro; see the top): only the army, in a fight for MIN_ENGAGE, by its estimate there
--(fightEstimate) EXIT or over it fights (order 60); under it, pushing, the push ends (leave: steps back, pushEnd); on
--the line, with a tower of ours that reaches the cell of the line closest to the fight (lineTower) it stays, else a step
--back (backStep, order 68); back, with the tower of its step alive it stays, else another step; back over
--START_ESTIMATE it holds (a line backstep why=hold, once a step). Back, out of a fight, QUIET_FRAMES after its last
--contact, with both estimates over START_ESTIMATE, at the front where it would go now (order 54) and where it stands: on
--the line. True if it moved
function MilitaryTM:armyFight(LINE, frame)
	if LINE.anchor ~= FRONT_KEY then
		return false
	end
	if self.army == "back" and not LINE.fighting then
		local buildingstm, estimate = self.ai.buildingstm, 0
		local x, z = buildingstm:ClosestFront(buildingstm.enemyX, buildingstm.enemyZ)
		if x and frame - LINE.contactFrame >= MilitaryTM.QUIET_FRAMES then
			estimate = mathMin(self:Estimate(LINE, x, z, nil), self:Estimate(LINE, self.backX, self.backZ, nil))
		end
		if estimate <= START_ESTIMATE then
			return false
		end
		self.backX, self.backZ, self.backTower, self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY] = nil, nil, 0, x, z
		self.backFrom = nil
		self:armyTo(LINE, "line", "vantaggio", frame, estimate, 0)
		return true
	end
	if not LINE.fighting or frame - LINE.fightFrame < MilitaryTM.MIN_ENGAGE then
		return false
	end
	local estimate, fightX, fightZ = self:fightEstimate(LINE)
	if self.army == "back" and estimate > START_ESTIMATE and not self.backHold then
		self.backHold = true
		self:backstepLine(frame, self.backX, self.backZ, self.backRange, estimate, "hold")
		return false
	elseif estimate >= MilitaryTM.EXIT then
		return false
	elseif self.army == "push" then
		self:endLineFight(LINE, "left", frame)
		self:pushEnd(LINE, "leave", frame, estimate)
		return true
	elseif self.army == "line" then
		if self:lineTower(fightX, fightZ) > 0 then
			return false
		end
		self.backFrom = "line"
	elseif self.backTower > 0 and self:towerAlive(self.backTower) then
		return false
	end
	return self:backStep(LINE, frame, estimate)
end

--a step back of the army (order 68, see the top) from where the closest blob of the ground is (stepPoint): its fight
--ends, a line backstep. At the limit after a push the army is on the line again (why svantaggio); at the middle of the
--base where it already stands back nothing. True if it moved
function MilitaryTM:backStep(LINE, frame, estimate)
	local x, z, range, why = self:stepPoint(LINE)
	if not x or self.army == "back" and why == "limit" and x == self.backX and z == self.backZ then
		return false
	end
	self:backstepLine(frame, x, z, range, estimate, why)
	if LINE.fighting then
		self:endLineFight(LINE, "back", frame)
	end
	if why == "limit" and self.backFrom == "push" then --the old line
		self.backX, self.backZ, self.backTower, self.backFrom = nil, nil, 0, nil
		self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY] = x, z
		self:armyTo(LINE, "line", "svantaggio", frame, estimate, 0)
		return true
	end
	local tower = self:stepTower(x, z)
	local how = self.army == "back" and "passo" or "svantaggio"
	self.backX, self.backZ, self.backTower, self.backHold, self.backRange = x, z, tower, false, range
	self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY] = x, z
	self:armyTo(LINE, "back", how, frame, estimate, tower)
	return true
end

--where the next step goes (order 68): from the closest blob of the ground that hits the ground to the middle of the
--army, toward the middle of our base, the longest range of its enemies (blobRange) + STEP_OUT (why step); never farther
--from the middle of the base than the middle of the army is, else on the same way as far from it as the army (order 86,
--why army); the middle of the base if it is closer than that (limit). After a push (backFrom push) never closer to the
--middle of the base than the old line (the front point closest to the enemy, limit). x, z, the range and why; nil
--without a blob or a base
function MilitaryTM:stepPoint(LINE)
	local buildingstm = self.ai.buildingstm
	local baseX, baseZ = buildingstm:BaseCentre()
	if not baseX then
		return nil
	end
	local best, least = nil, HUGE ---@type table?, number
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local distance = Toolbox.DistanceSquared(BLOB.POS.x, BLOB.POS.z, LINE.x, LINE.z)
		if BLOB.KNOWN.THREAT.G + BLOB.GUESS.THREAT.G > 0 and distance < least then
			best, least = BLOB, distance
		end
	end
	if not best then
		return nil
	end
	local range = self:blobRange(best)
	local out, far = range + STEP_OUT, Toolbox.Distance(best.POS.x, best.POS.z, baseX, baseZ)
	local x, z, why, how = baseX, baseZ, "limit", "step"
	local atArmy = far - Toolbox.Distance(LINE.x, LINE.z, baseX, baseZ) --the step as far from the base as the army
	if atArmy > out then
		out, how = atArmy, "army"
	end
	if far > out then
		x, z, why = best.POS.x + (baseX - best.POS.x) * out / far, best.POS.z + (baseZ - best.POS.z) * out / far, how
	end
	if self.backFrom == "push" then
		local lineX, lineZ = buildingstm:ClosestFront(buildingstm.enemyX, buildingstm.enemyZ)
		local behind = lineX and Toolbox.Distance(lineX, lineZ, baseX, baseZ)
		if behind and Toolbox.Distance(x, z, baseX, baseZ) <= behind then
			x, z, why = lineX, lineZ, "limit"
		end
	end
	return x, z, range, why
end

--the longest range on the ground of the blob (order 68): of its buildings (KNOWN.RANGE) and of the mobile enemies seen
--in its cells (as blobSpeed); 0 if none seen
function MilitaryTM:blobRange(BLOB)
	local enemyam, blobsam, grid = self.ai.enemyam, self.ai.blobsam, self.ai.gridgm
	local SIGHT, range = enemyam.SIGHT, BLOB.KNOWN.RANGE.G or 0
	for n = 1, enemyam:InSight() do
		local SEEN = SIGHT[n]
		local i = grid:RawPosToIndex(SEEN.x, SEEN.z)
		if i and not SEEN.UNIT.isImmobile and blobsam:BlobAt("G", i) == BLOB then
			range = mathMax(range, SEEN.UNIT.RANGE.G or 0)
		end
	end
	return range
end

--a finished tower of ours of the ground that reaches x, z, the closest (order 68: the step stands at it): its ID, 0 if
--none
function MilitaryTM:stepTower(x, z)
	local best, least = 0, HUGE
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		local range = CARD.UNIT.RANGE.G
		local distance = CARD.finished and CARD.x and range > 0 and Toolbox.DistanceSquared(CARD.x, CARD.z, x, z)
			or HUGE
		if distance <= range * range and distance < least then
			best, least = CARD.id, distance
		end
	end
	return best
end

--"[SGO bb] <frame> <team> backstep from=line x=1500 z=2300 range=600 estimate=0.42 why=step": a step back of the army
--(order 68), where it started (push, line), the step, the range used, the estimate and why (step, army, hold, limit)
function MilitaryTM:backstepLine(frame, x, z, range, estimate, why)
	if DebugGM.BLACKBOX then
		local text = "from=%s x=%d z=%d range=%d estimate=%.2f why=%s"
		local line = string.format(text, self.backFrom or "-", x or 0, z or 0, range, mathMin(estimate, 99), why)
		DebugGM.BB(frame, self.teamId, "backstep", line)
	end
end

--the army goes to the state to (line, push, back), why (vantaggio, svantaggio, passo, vuoto, t2, t3, meta): its units
--to their new places at once; a line frontline "from=line to=back why=svantaggio units=20 estimate=0.62 tower=4512"
function MilitaryTM:armyTo(LINE, to, why, frame, estimate, tower)
	local from = self.army
	self.army = to
	for n = 1, LINE and LINE.count or 0 do
		LINE.MEMBERS[n].lineX = nil
	end
	if LINE and to ~= "push" then
		self:linePlaces(LINE, frame)
	end
	if DebugGM.BLACKBOX then
		local text = "from=%s to=%s why=%s units=%d estimate=%.2f tower=%d"
		local count = LINE and LINE.count or 0
		local line = string.format(text, from, to, why, count, mathMin(estimate, 99), tower)
		DebugGM.BB(frame, self.teamId, "frontline", line)
	end
end

--a finished tower of ours of the ground that reaches, from where it is, the cell of the line closest to x, z (order 59):
--its ID, 0 if none
function MilitaryTM:lineTower(x, z)
	local XS, ZS, cells = self.ai.buildingstm:Line()
	local cellX, cellZ, closest = nil, nil, HUGE ---@type number?, number?, number
	for k = 1, cells do
		local distance = Toolbox.DistanceSquared(XS[k], ZS[k], x, z)
		if distance < closest then
			cellX, cellZ, closest = XS[k], ZS[k], distance
		end
	end
	for _, CARD in ipairs(cellX and self.ai.alliesam:List(self.teamId, "turret") or NO_BUILDERS) do
		local range = CARD.UNIT.RANGE.G
		if
			CARD.finished
			and CARD.x
			and range > 0
			and Toolbox.DistanceSquared(CARD.x, CARD.z, cellX, cellZ) <= range * range
		then
			return CARD.id
		end
	end
	return 0
end

--the tower id of ours is alive and finished (order 59)
function MilitaryTM:towerAlive(id)
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		if CARD.id == id then
			return CARD.finished == true
		end
	end
	return false
end

-- the push (order 39; its target by the vote from order 67, military_targets.lua)

--the fields of a candidate kept in the target of a push or of a gather (copyTarget)
local TARGET_FIELDS = {
	"i",
	"x",
	"z",
	"centreX",
	"centreZ",
	"spotCount",
	"geoCount",
	"chokeX",
	"chokeZ",
	"chokeWidth",
	"material",
	"appetite",
	"trust",
	"success",
	"estimate",
	"enemy",
	"boldness",
	"target",
	"distance",
	"vote",
	"defended",
	"exitAt", --nil in a candidate: none until the first look of the push (pushExitAt, order 72)
}

--the candidate FROM in TO (a table of its own, kept while it is a target), with its spots and geos; TO
local function copyTarget(FROM, TO)
	for _, field in ipairs(TARGET_FIELDS) do
		TO[field] = FROM[field]
	end
	for _, kind in ipairs(MilitaryTM.TARGET_KINDS) do
		TO[kind] = FROM[kind]
	end
	TO.SPOTS, TO.GEOS = TO.SPOTS or {}, TO.GEOS or {}
	for n = 1, FROM.spotCount do
		TO.SPOTS[n] = FROM.SPOTS[n]
	end
	for n = 1, FROM.geoCount do
		TO.GEOS[n] = FROM.GEOS[n]
	end
	Toolbox.ClearTail(TO.SPOTS, FROM.spotCount)
	Toolbox.ClearTail(TO.GEOS, FROM.geoCount)
	TO.kind = MilitaryTM.KindOf(FROM)
	return TO
end
MilitaryTM.CopyTarget = copyTarget --the target of the push among the candidates (pushVote, order 72)

--order 57-bis: the push arrived, something still to build there (pushSpot, pushGeo, pushTowerX: pushNeeds) and no
--builder may take it (pushBuilder, order 62: the same check as at the start): the push ends (nobuilder), and the next
--target is another cell (pushSkip)
function MilitaryTM:pushNoBuilder(frame)
	local T = self.pushArrived and self.PUSH
	if not T or not (self.pushSpot or self.pushGeo or self.pushTowerX) or self:pushBuilder() then
		return
	end
	self.pushSkip = T.i
	self:pushEnd(self.LINES[FRONT_KEY], "nobuilder", frame, 0)
end

--what is still to build at the target T (order 67): the first spot of it free or of the enemy, not ours nor promised
--(pushSpot); else the first geo so (pushGeo); else the point of its breach or choke while no tower of ours covers it,
--built or under way or that a builder goes to make (pushTowerX, pushTowerZ; a choke for its whole width: chokeCover)
function MilitaryTM:pushNeeds(T)
	local buildingstm, ecoam = self.ai.buildingstm, self.ai.ecoam
	self.pushSpot, self.pushGeo, self.pushTowerX, self.pushTowerZ = nil, nil, nil, nil
	for n = 1, T.spotCount do
		local k = T.SPOTS[n]
		local state = ecoam:SpotState(buildingstm.SPOTS[k])
		if not self.pushSpot and buildingstm.SPOT_STATE[k] == 0 and (state == "free" or state == "enemy") then
			self.pushSpot = k
		end
	end
	for n = 1, T.geoCount do
		local g = T.GEOS[n]
		local state = ecoam:SpotState(buildingstm.GEOS[g])
		if not self.pushGeo and buildingstm.GEO_STATE[g] == 0 and (state == "free" or state == "enemy") then
			self.pushGeo = g
		end
	end
	local builderstm = self.ai.builderstm
	if T.breach > 0 then
		local x, z = T.centreX, T.centreZ
		local planned = builderstm.Planned and builderstm:Planned("G", x, z)
		if not self.ai.alliesam:TeamCovers(self.teamId, "G", x, z) and not planned then
			self.pushTowerX, self.pushTowerZ = x, z
		end
	elseif T.choke > 0 and self:chokeCover(T, false) < T.chokeWidth then
		self.pushTowerX, self.pushTowerZ = T.chokeX, T.chokeZ
	end
end

--the width of the choke of T that our towers of the ground cover from its neck, 2 * range each (finished only with
--finished)
function MilitaryTM:chokeCover(T, finished)
	local width = 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		local range = CARD.UNIT.RANGE.G
		local near = CARD.x
			and range > 0
			and Toolbox.DistanceSquared(CARD.x, CARD.z, T.chokeX, T.chokeZ) <= range * range
		if near and (CARD.finished or not finished) then
			width = width + 2 * range
		end
	end
	return width
end

--the target T is done (order 67, pandaro: «preso» by kind): every spot ours with its tower (pushDone) or taken by an
--ally; every geo ours finished and covered, or taken; the breach covered by a tower of ours finished; the choke for its
--whole width (chokeCover); no enemy building known left in the cell; no enemy builder known in it; no wreck in it
function MilitaryTM:pushFinished(T)
	local buildingstm, ecoam, alliesam = self.ai.buildingstm, self.ai.ecoam, self.ai.alliesam
	for n = 1, T.spotCount do
		local k = T.SPOTS[n]
		local state = ecoam:SpotState(buildingstm.SPOTS[k])
		local taken = buildingstm.SPOT_STATE[k] == 0 and state ~= "free" and state ~= "enemy"
		if not taken and not self:pushDone(k) then
			return false
		end
	end
	for n = 1, T.geoCount do
		local g = T.GEOS[n]
		local spot, id = buildingstm.GEOS[g], buildingstm.GEO_STATE[g]
		local state = ecoam:SpotState(spot)
		local CARD = id > 0 and alliesam:Unit(id)
		local built = CARD and CARD.finished and alliesam:TeamCovers(self.teamId, "G", spot.x, spot.z, true)
		if not built and not (id == 0 and state ~= "free" and state ~= "enemy") then
			return false
		end
	end
	if T.breach > 0 and not alliesam:TeamCovers(self.teamId, "G", T.centreX, T.centreZ, true) then
		return false
	elseif T.choke > 0 and self:chokeCover(T, true) < T.chokeWidth then
		return false
	end
	local enemyam = self.ai.enemyam
	for _, BUILDING in pairs(enemyam.STATICS or NO_BUILDERS) do
		if BUILDING.INDEX == T.i then
			return false
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST or NO_BUILDERS) do
		local UNIT = ENEMY.UNIT
		if ENEMY.INDEX == T.i and type(UNIT) == "table" and MilitaryTM.IsEnemyBuilder(UNIT) then
			return false
		end
	end
	local rez, reclaim = ecoam:Wrecks(T.i)
	return rez + reclaim <= 0
end

--the target of the push if it still is one, else nil (order 67): it ends when it is done (pushFinished: done), its
--estimate there (what we see now, pushNow: order 71) under 1 - the boldness of the target now (pushExitAt, order 72;
--exit: pandaro, the army steps back, order 68), our advanced lab starts (t2, order 59) or our lab of level 3 is built
--(t3: order 72, pandaro, back after order 68). What is still to build there (pushNeeds) at every look
function MilitaryTM:pushKeep()
	local T = self.PUSH
	if not T then
		return nil
	end
	local LINE = self.LINES[FRONT_KEY]
	local event = (self:pushFinished(T) and "done")
		or (LINE and LINE.count > 0 and self:pushNow(LINE, T) < self:pushExitAt(T) and "exit")
		or (self.ai.tactictm:Input("t2Building") > 0 and "t2")
		or (self.ai.tactictm:T3Building() and "t3")
		or nil
	if event then
		self:pushEnd(LINE, event, spGetGameFrame(), T.success or 0)
		return nil
	end
	self:pushNeeds(T)
	return T
end

--the push builds there (order 67): its target, or the one of the gather, has a spot, a geo, the breach or a choke
--(TargetBuilds): its expander goes with it (BuildersTM:pushRepair)
function MilitaryTM:PushBuilds()
	local T = self.PUSH or self.gatherX and self.GATHER
	return T ~= nil and MilitaryTM.TargetBuilds(T)
end

--our extractor is finished on the spot k, and a tower of ours finished covers it, or none comes (none under way, none
--that a builder goes to make: BuildersTM:Planned, none of a pair still to make: BuildersTM:PairPending)
function MilitaryTM:pushDone(k)
	local buildingstm, alliesam, builderstm = self.ai.buildingstm, self.ai.alliesam, self.ai.builderstm
	local _, _, finished = buildingstm:Extractor(k)
	if not finished then
		return false
	end
	local x, z = buildingstm:SpotAt(k)
	if alliesam:TeamCovers(self.teamId, "G", x, z, true) then
		return true
	end
	local coming = alliesam:TeamCovers(self.teamId, "G", x, z)
		or builderstm.Planned and builderstm:Planned("G", x, z)
		or builderstm.PairPending and builderstm:PairPending(-k)
	return not coming
end

--an enemy tower known covers the spot k, for the builder of the faction (towerAt)
function MilitaryTM:towerOn(k)
	return self:towerAt(self.ai.buildingstm:SpotAt(k))
end

--the metal of the enemy towers known that cover x, z (the static blobs that hit the ground and reach it), the black box
function MilitaryTM:towerMetal(x, z)
	local metal = 0
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("STATIC")) do
		if BLOB.KNOWN.THREAT.G > 0 and self:inFight(BLOB, x, z, 0, "G") then
			metal = metal + BLOB.metal
		end
	end
	return metal
end

--where the group of the push goes (order 56, pandaro: it destroys first the towers that cover its point): the enemy
--tower known closest to x, z of those that cover it (towerMetal), x, z with none. The point of the target: its spot,
--else its geo, else the neck of its choke, else the centre of its cell (order 67: for the builders it stays in the cell)
function MilitaryTM:pushPoint(x, z)
	local bestX, bestZ, closest = x, z, HUGE
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("STATIC")) do
		if BLOB.KNOWN.THREAT.G > 0 and self:inFight(BLOB, x, z, 0, "G") then
			local distance = Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
			if distance < closest then
				bestX, bestZ, closest = BLOB.POS.x, BLOB.POS.z, distance
			end
		end
	end
	return bestX, bestZ
end

--the scout of the push (order 56, pandaro: a push is weighed with scouts, lost ones too, never blind): when a gather
--starts, the scout of the team closest to the spot (not a radar plane, nor one with an attack) leaves
--what it does and goes there by its road (scoutRoad), whatever the danger; arrived, dead or out of time, its trip is
--over (pushScoutState: arrived, going, dead, timeout, none). One a push: the scout of the push before, if still going,
--scouts again as the others
function MilitaryTM:sendPushScout(x, z, frame)
	if self.pushScout then
		self.pushScout.pushTrip = false
	end
	self.pushScout, self.pushScoutState = nil, "none"
	local best, closest = nil, HUGE ---@type table?, number
	for _, scout in ipairs(self.SCOUTS) do
		local scoutX, scoutZ = scout:Position()
		if scoutX and not scout.radarPlane and not scout.withSquad and not scout.hunt then
			local distance = Toolbox.DistanceSquared(x, z, scoutX, scoutZ)
			if distance < closest then
				best, closest = scout, distance
			end
		end
	end
	local i = best and self.ai.gridgm:RawPosToIndex(x, z)
	if not best or not i then
		return
	end
	if best.aggress then
		self:endAggress(best, "push", frame)
	end
	self:endScoutTrip(best, "push", frame)
	self:release(best)
	local scoutX, scoutZ = best:Position()
	best.targetCell, best.targetX, best.targetZ, best.pushTrip = i, x, z, true
	local TRIP = best.TRIP
	TRIP.on, TRIP.frame, TRIP.cell, TRIP.value = true, frame, i, 0
	TRIP.road = self:scoutRoad(best, scoutX, scoutZ, x, z, frame)
	self.pushScout, self.pushScoutState = best, "going"
end

--the trip of the scout of the push is over: how (arrived, timeout, dead)
function MilitaryTM:PushScoutOver(scout, how)
	if scout.pushTrip then
		scout.pushTrip = false
		self.pushScoutState = how
	end
end

--the push ends: the target falls, and its point is no longer a point of the line (order 53); the army back on the line
--(order 59): its fight ends, all go by MOVE to their places, the called too; a line push (of the army, if any). Order
--68: left (leave, exit) it steps back toward the old line (backStep), on the line without an enemy blob
function MilitaryTM:pushEnd(LINE, event, frame, estimate, quiet)
	local T = self.PUSH
	if not T then
		return
	end
	local ARMY = self.LINES[FRONT_KEY]
	if ARMY and ARMY.fighting then
		self:endLineFight(ARMY, "left", frame)
	end
	self.PUSH, self.repairFrame = nil, nil --order 57-bis: the commander and the rez back to their jobs at once
	self.pushSpot, self.pushGeo, self.pushTowerX, self.pushTowerZ = nil, nil, nil, nil
	if self.pushArrived then
		self.pushArrived = false
		self.ai.alliesam:PushAt(self.teamId, nil, nil)
	end
	if ARMY then
		ARMY.arriveFrame = nil
	end
	local leave = event == "leave" or event == "exit"
	local why = (leave and "svantaggio") or (event == "t2" and "t2") or (event == "t3" and "t3") or "meta"
	self.backFrom = leave and "push" or nil --order 68: back by steps to the old line at most
	if not (leave and ARMY and self:backStep(ARMY, frame, estimate)) then
		self.backFrom = nil
		self:armyTo(ARMY, "line", why, frame, estimate, 0)
	end
	self.ai.buildingstm:DrawPush(nil) --DA CANCELLARE
	if quiet then --its line already written
		return
	elseif LINE then
		self:pushLine(LINE, T, event, frame, estimate)
	else
		self:pushText(T, event, frame, 0, 0, 0, 0, estimate)
	end
end

--GATHER_SHARE of the units of the line are within GATHER_REACH of x, z (order 42)
local function gathered(LINE, x, z)
	local there, far = 0, GATHER_REACH * GATHER_REACH
	for n = 1, LINE.count do
		local unitX, unitZ = LINE.MEMBERS[n]:Position()
		there = there + ((unitX and Toolbox.DistanceSquared(unitX, unitZ, x, z) <= far) and 1 or 0)
	end
	return LINE.count > 0 and there >= GATHER_SHARE * LINE.count
end

--the army starts a push (order 53): no push going, units in the army (one is enough), nothing that blocks it
--(pushBlock), a target by the vote (pushVote, order 67). First it gathers (order 42) at the cell of the section closest
--to the point of the target (gatherX, gatherZ; a line push gather), and goes once GATHER_SHARE of its units are within
--GATHER_REACH of it, or after GATHER_SECONDS. While it gathers the vote is made again at every turn: another target
--that wins takes its place, with its gather point (the time of the gather goes on); none, or what gatherFalls says, and
--the gather falls (a line push cancel). After the start the target stays (order 67, pandaro). The army goes there whole
--(push); the units out after it go to the army (JOIN_KEY, order 85). While none goes nor gathers, a line pushwait with the
--first reason that stops it (pushWait); a line pushvote at every choice of the target (pushVoteLine)
function MilitaryTM:pushStart(frame)
	if self.PUSH then
		self:pushHold(frame)
		return
	end
	local LINE = self.LINES[FRONT_KEY]
	local count = LINE and LINE.count or 0
	if self.gatherX then
		local why = self:gatherFalls(count)
		local best = nil ---@type table?
		if not why then
			local _
			_, best, why = self:pushVote(LINE)
		end
		if not best then
			self.gatherX, why = nil, why or "spots"
			local G = self.GATHER
			local estimate = (self.PUSH_TARGET_AT[G.i] or G).success or 0
			self:pushText(G, "cancel", frame, count, LINE and LINE.force or 0, 0, 0, estimate, why)
		elseif best.i ~= self.GATHER.i then
			self:gatherAt(best)
			self:pushVoteLine("switch", frame)
		end
	end
	if not self.gatherX and not self:gatherStart(LINE, count, frame) then
		return
	end
	if
		not gathered(LINE, self.gatherX, self.gatherZ)
		and frame - self.gatherFrame < GATHER_SECONDS * Toolbox.SECOND
	then
		return
	end
	local T = copyTarget(self.GATHER, self.PUSH_TARGET)
	local estimate = T.success
	self.ai.buildingstm:DrawPush(LINE.x or self.gatherX, LINE.z or self.gatherZ, T.x, T.z) --DA CANCELLARE
	self.PUSH, self.gatherX, self.pushSkip = T, nil, nil
	self:pushNeeds(T)
	LINE.killedAll, LINE.lostAll, LINE.arriveFrame = 0, 0, nil --of this push (the black box)
	self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY] = self:pushPoint(T.x, T.z)
	--order 58: the post of who goes to the army is one at once, not only at the next lookPosts (React runs between)
	local x, z = self:armyAt()
	if x and not self.POST_ORDER[JOIN_KEY] then
		self.postCount = self:addPost(self.postCount, JOIN_KEY, x, z)
		self.POST_ORDER[JOIN_KEY] = self.postCount
	end
	self:armyTo(LINE, "push", "vantaggio", frame, estimate, 0)
	local seen = self.pushScoutState == "arrived" and "yes"
		or self.pushScoutState == "going" and "no"
		or self.pushScoutState
	local extra = string.format(" scout=%s towers=%d startAt=%.2f", seen, self:towerMetal(T.x, T.z), self:StartAt())
	self:pushText(T, "start", frame, LINE.count, LINE.force, 0, 0, estimate, nil, extra)
	self:pushVoteLine("start", frame)
end

--the hold (order 72, pandaro: the push arrived and held stayed 8 minutes with no take and no vote, 71-guarda): the
--push arrived votes again at every turn, its target among the candidates (pushVote); another one tried with a vote
--higher than the one of the target is the new target (pushSwitch). Never with a building of ours under way on the
--target (pushBuilding: «it does not leave the towers half made»)
function MilitaryTM:pushHold(frame)
	local T, LINE = self.PUSH, self.LINES[FRONT_KEY]
	if not (T and self.pushArrived and LINE and LINE.count > 0) or self:pushBuilding(T) then
		return
	end
	local _, best = self:pushVote(LINE)
	local CURRENT = self.PUSH_TARGET_AT[T.i]
	if best and best ~= CURRENT and (not CURRENT or best.vote > CURRENT.vote) then
		self:pushSwitch(LINE, best, CURRENT and CURRENT.vote or 0, frame)
	end
end

--a building of ours under way in the cell of the target, or in the one of its choke point (order 72)
function MilitaryTM:pushBuilding(T)
	local grid = self.ai.gridgm
	local choke = T.choke > 0 and T.chokeX and grid:RawPosToIndex(T.chokeX, T.chokeZ) or nil
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "UNFINISHED")) do
		if CARD.INDEX and (CARD.INDEX == T.i or CARD.INDEX == choke) then
			return true
		end
	end
	return false
end

--the push goes to the target best from where the army is (order 72): no gather, no step back to the line; it is not
--arrived any more, what is still to build is the one of the new target, its units take their new places. A line push
--event=switch of the new target, with " from=812 to=845 voteFrom=0.62 voteTo=0.80" (the cells and the votes) and
--the metal killed and lost of the old one; a line pushvote event=switch
function MilitaryTM:pushSwitch(LINE, best, voteFrom, frame)
	local T = self.PUSH ---@type table
	local from = T.i
	if self.pushArrived then
		self.pushArrived = false
		self.ai.alliesam:PushAt(self.teamId, nil, nil)
	end
	LINE.arriveFrame = nil
	copyTarget(best, T)
	self:pushNeeds(T)
	self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY] = self:pushPoint(T.x, T.z)
	for n = 1, LINE.count do
		LINE.MEMBERS[n].lineX = nil
	end
	self.ai.buildingstm:DrawPush(LINE.x, LINE.z, T.x, T.z) --DA CANCELLARE
	if DebugGM.BLACKBOX then
		local extra = string.format(" from=%d to=%d voteFrom=%.2f voteTo=%.2f", from, T.i, voteFrom, T.vote)
		self:pushText(T, "switch", frame, LINE.count, LINE.force, LINE.killedAll, LINE.lostAll, T.success, nil, extra)
	end
	LINE.killedAll, LINE.lostAll = 0, 0 --of this push (the black box)
	self:pushVoteLine("switch", frame)
end

--what keeps the army from a push (order 59), nil if nothing: not on the line (back), in a fight under START_ESTIMATE
--with start, under EXIT for the gather (fight, order 60), our advanced lab being built (t2), our lab of level 3 being
--built (t3: order 72, pandaro, back after order 68). No builder for a target where it builds: the vote (order 67)
function MilitaryTM:pushBlock(start)
	return (self.army ~= "line" and "back")
		or (self:armyLosing(start and START_ESTIMATE or MilitaryTM.EXIT) and "fight")
		or (self.ai.tactictm:Input("t2Building") > 0 and "t2")
		or (self.ai.tactictm:T3Building() and "t3")
		or nil
end

--a builder may take the spot of a push (order 62, pandaro: one check, at the start and at the arrival): the expander of
--the push (BuildersTM.pushExpanderID), or an expander of level 1 ready and not fled; the commander, not fled, only
--without a builder of level 1 alive
function MilitaryTM:pushBuilder()
	local builderstm = self.ai.builderstm
	if not builderstm then
		return false
	elseif builderstm.pushExpanderID then
		return true
	end
	local commander, t1 = false, false
	for _, builder in ipairs(builderstm.LIST) do
		if builder.isCommander then
			commander = builder.ready and not builder.home
		elseif not TacticTM.IsAdvanced(builder.UNIT) then
			t1 = true
			if builder.post == "expansion" and builder.ready and not builder.home then
				return true
			end
		end
	end
	return commander and not t1
end

--the gather goes to the target T (a candidate of the vote): kept in GATHER, its point at the cell of the section
--closest to the point of T (gatherX, gatherZ)
function MilitaryTM:gatherAt(T)
	local G = copyTarget(T, self.GATHER)
	local x, z = self.ai.buildingstm:ClosestFront(G.x, G.z)
	self.gatherX, self.gatherZ = x or G.x, z or G.z
	return G
end

--a gather starts, if nothing stops it: true if so; else a line pushwait with the first reason (nofront, back, fight,
--t2, t3, spots: no candidate, estimate: none tried, nobuilder: only where it builds and no builder)
function MilitaryTM:gatherStart(LINE, count, frame)
	local reason = (count == 0 and "nofront") or self:pushBlock(true)
	local candidates, best, why = 0, nil, nil ---@type integer, table?, string?
	if count > 0 then
		candidates, best, why = self:pushVote(LINE)
	end
	reason = reason or (candidates == 0 and "spots") or (not best and why) or nil
	if reason then
		if DebugGM.BLACKBOX and (reason ~= self.waitReason or frame - self.waitFrame >= WAIT_FRAMES) then
			local estimate = candidates > 0 and self.PUSH_TARGETS[1].success or 0
			self:pushWait(reason, frame, LINE, candidates, estimate)
		end
		return false
	end
	---@cast best table
	local G = self:gatherAt(best)
	self.gatherFrame, self.waitReason = frame, nil
	self:sendPushScout(G.x, G.z, frame)
	self:pushText(G, "gather", frame, count, LINE.force, 0, 0, G.success)
	self:pushVoteLine("gather", frame)
	return true
end

--why the gather falls (order 53), nil if it goes on: no unit in the army (nofront), pushBlock (back, fight, t2: order
--59). Its target by the vote: pushStart
function MilitaryTM:gatherFalls(count)
	if count == 0 then
		return "nofront"
	end
	return self:pushBlock(false)
end

--"[SGO bb] <frame> <team> pushwait why=spots units=23 fighting=yes spots=3 estimate=1.40 defense=6 attack=0": the
--reason, the units of the front line, the line in a fight, the candidates of a push (order 67), the success of the
--first of the vote (0 with none), the units of the squads in a defense and in an attack
function MilitaryTM:pushWait(reason, frame, LINE, spots, estimate)
	self.waitReason, self.waitFrame = reason, frame
	local defense, attack = 0, 0
	for _, SQUAD in ipairs(self.SQUADS) do
		local name = SQUAD.MISSION and SQUAD.MISSION.name
		defense = defense + (name == "defense" and #SQUAD.MEMBERS or 0)
		attack = attack + (name == "attack" and #SQUAD.MEMBERS or 0)
	end
	local fighting = LINE and LINE.fighting and "yes" or "no"
	local text = "why=%s units=%d fighting=%s spots=%d estimate=%.2f defense=%d attack=%d"
	local count = LINE and LINE.count or 0
	estimate = math.min(estimate, 99) --huge with no enemy at the spot: string.format refuses inf
	local line = string.format(text, reason, count, fighting, spots, estimate, defense, attack)
	DebugGM.BB(frame, self.teamId, "pushwait", line)
end

--"[SGO bb] <frame> <team> pushvote event=gather candidates=7 winner=812 c1=emex+tower:812:420:1.00:0.80:1.60:0.45:
--0.30:0.84:y c2=... c3=..." (order 67) at every choice of the target (event: gather, switch, start): of the first 3 of
--the vote, kind, cell, material, appetite, trust, success, boldness, distance, vote, and y if it may be tried, else n;
--the winner the cell of the target
function MilitaryTM:pushVoteLine(event, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local T = self.PUSH or self.GATHER
	local line = string.format("event=%s candidates=%d winner=%d", event, self.pushTargetCount, T and T.i or 0)
	for n = 1, math.min(3, self.pushTargetCount) do
		local C = self.PUSH_TARGETS[n]
		line = line
			.. string.format(
				" c%d=%s:%d:%d:%.2f:%.2f:%.2f:%.2f:%.2f:%.2f:%s",
				n,
				MilitaryTM.KindOf(C),
				C.i,
				C.material,
				C.appetite,
				C.trust,
				math.min(C.success, 99),
				C.boldness,
				C.distance,
				C.vote,
				C.try and "y" or "n"
			)
	end
	DebugGM.BB(frame, self.teamId, "pushvote", line)
end

--"[SGO bb] <frame> <team> boldness mex=0.50 advantage=0.40 area=0.30 cover=0.60 tech=0.00 target=1.00 boldness=0.56
--mexq=1.00 areaq=1.00 allymexq=1.00 allyareaq=1.00" once a minute (order 67, at lookBoldness): the signals of the
--boldness, the target one of the target of the push or of the gather (none: -, and the boldness without it); the
--quotas of the team and of the alliance of mex and area (order 83)
function MilitaryTM:boldnessLine(frame)
	if not DebugGM.BLACKBOX or frame < (self.boldLineFrame or -math.huge) + Toolbox.MINUTE then
		return
	end
	self.boldLineFrame = frame --its own minute: the vote looks at the boldness too (lookBoldness)
	self:lookBoldness(frame)
	local B = self:boldSignals()
	local T = self.PUSH or self.gatherX and self.GATHER
	local target = T and T.target or 0
	local bold = MilitaryTM.Boldness(B.mex, B.advantage, B.area, B.cover, target, B.tech)
	local text = "mex=%.2f advantage=%.2f area=%.2f cover=%.2f tech=%.2f target=%s boldness=%.2f"
		.. " mexq=%.2f areaq=%.2f allymexq=%.2f allyareaq=%.2f"
	local line = string.format(
		text,
		B.mex,
		B.advantage,
		B.area,
		B.cover,
		B.tech,
		T and string.format("%.2f", target) or "-",
		bold,
		B.mexQ,
		B.areaQ,
		B.allyMexQ,
		B.allyAreaQ
	)
	DebugGM.BB(frame, self.teamId, "boldness", line)
end

--the army that pushes at its target: arrives (its middle within LINE_MOVE of the middle of its places, or GATHER_SHARE
--of its units within GATHER_REACH of the point: order 57-bis; it leaves past twice that, and not so many there), and
--holds it: a line push hold every HOLD_FRAMES while there. Order 53 (pandaro): at the first arrive of the push its point
--is a point of the line of the alliance (AlliesAM:PushAt) until the push ends, only where it builds (order 67: the line
--moves only with what we build): the expander of the push builds there, the towers vote on the new line
function MilitaryTM:linePush(LINE, frame)
	local T = self.PUSH
	if LINE.anchor ~= FRONT_KEY or not T or not LINE.placeX then
		LINE.arriveFrame = nil
		return
	end
	local distance = Toolbox.DistanceSquared(LINE.x, LINE.z, LINE.placeX, LINE.placeZ)
	local there = gathered(LINE, T.x, T.z) --order 57-bis: spread, but there
	if LINE.arriveFrame and distance > 4 * LINE_MOVE * LINE_MOVE and not there then
		LINE.arriveFrame = nil
	elseif not LINE.arriveFrame and (distance <= LINE_MOVE * LINE_MOVE or there) then
		LINE.arriveFrame, LINE.holdFrame = frame, frame
		if not self.pushArrived then
			self.pushArrived = true
			if MilitaryTM.TargetBuilds(T) then
				self.ai.alliesam:PushAt(self.teamId, T.x, T.z)
			end
		end
		self:pushLine(LINE, T, "arrive", frame, 0)
	elseif LINE.arriveFrame and frame - LINE.holdFrame >= HOLD_FRAMES then
		LINE.holdFrame = frame
		self:pushLine(LINE, T, "hold", frame, 0)
	end
end

local WHY_EVENTS = { arrive = true, hold = true, leave = true, exit = true } --the lines with pushWhy

--"[SGO bb] <frame> <team> push spot=12 x=3000 z=2500 event=leave units=9 metal=1200 killed=800 lost=450
--estimate=0.35 repair=2 cell=812 kind=emex+tower end=exit": the first spot of the target (0 with none) and its point,
--the units and their metal, the metal of the enemies killed in its fights and of its units dead (order 53; 0 for a
--gather or a cancel), the estimate (of a gather, a start, a cancel or an end: the success there from order 67, else 0),
--the units that repair; a cancel ends with why=<reason> (gatherFalls, pushVote). Order 67: the cell and the kinds of
--the target, and at its end why (end: finished, exit, t2, t3, dead, nobuilder, recall)
function MilitaryTM:pushLine(LINE, T, event, frame, estimate)
	local extra = WHY_EVENTS[event] and DebugGM.BLACKBOX and self:pushWhy(T) or nil
	self:pushText(T, event, frame, LINE.count, LINE.force, LINE.killedAll, LINE.lostAll, estimate, nil, extra)
end

--order 70 (pandaro: why do the pushes leave? the black box only): the numbers of the last look at the target in the
--lines arrive, hold, leave and exit: " est=0.85 trust=0.00 age=45 arrival=12.3 seen=n enemy=800 blobs=2 exitAt=0.50": the estimate
--without the trust, the trust, the age of what we know of the target (0 seen now), the seconds the closest enemy army
--takes to come (-1 if none, or its speed not known), if its cell is in sight or on the radar now, the metal of the mobile
--enemies in the estimate how many blobs and the estimate under which the push on its way ends (order 72: 1 - the
--boldness of its target at the last look, pushExitAt). -1 for what was not looked at yet
function MilitaryTM:pushWhy(T)
	local text = " est=%.2f trust=%.2f age=%d arrival=%.1f seen=%s enemy=%d blobs=%d exitAt=%.2f"
	local estimate = mathMin(T.estimate or -1, 99)
	return string.format(
		text,
		estimate,
		T.trust or -1,
		T.age or -1,
		T.arrival and T.arrival < HUGE and T.arrival or -1,
		T.seen and "y" or "n",
		T.enemy or -1,
		T.blobs or -1,
		T.exitAt or -1
	)
end

local END_OF = { done = "finished", leave = "exit", exit = "exit", t2 = "t2", t3 = "t3", dead = "dead" }
END_OF.nobuilder, END_OF.recall = "nobuilder", "recall"

function MilitaryTM:pushText(T, event, frame, units, metal, killed, lost, estimate, why, extra)
	if not DebugGM.BLACKBOX then
		return
	end
	estimate = math.min(estimate, 99) --as in pushWait
	local text = "spot=%d x=%d z=%d event=%s units=%d metal=%d killed=%d lost=%d estimate=%.2f repair=%d"
	local spot = T.spotCount > 0 and T.SPOTS[1] or 0
	local line = string.format(text, spot, T.x, T.z, event, units, metal, killed, lost, estimate, self:pushRepairers())
	line = why and line .. " why=" .. why or line
	line = extra and line .. extra or line
	line = line .. string.format(" cell=%d kind=%s", T.i, T.kind or MilitaryTM.KindOf(T))
	line = END_OF[event] and line .. " end=" .. END_OF[event] or line
	DebugGM.BB(frame, self.teamId, "push", line)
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
			LINE.killed, LINE.killedAll = LINE.killed + UNIT.metalCost, LINE.killedAll + UNIT.metalCost
		end
	end
end

--the fight of the line is over (how: over, its blob still there; gone, its blob is not; dead, no unit left; left, its
--group retreated): its line
--linefight in the black box
function MilitaryTM:endLineFight(LINE, how, frame)
	LINE.fighting = false
	if not DebugGM.BLACKBOX then
		return
	end
	local text = string.format(
		"post=%d units=%d metal=%d frames=%d killed=%d lost=%d how=%s far=%d orders=%d targets=%d gap=%d called=%d line=%d"
			.. " army=%s outside=%d",
		LINE.anchor == FRONT_KEY and self.PUSH and self:pushPost() or LINE.anchor, --its target while the army pushes
		LINE.units,
		LINE.blobMetal,
		frame - LINE.fightFrame,
		LINE.killed,
		LINE.lost,
		how,
		LINE.far or 0,
		LINE.orders,
		LINE.targets,
		LINE.gap,
		LINE.called,
		LINE.count,
		self.army,
		LINE.outside or 0
	)
	DebugGM.BB(frame, self.teamId, "linefight", text)
end

--the target of the push in the line linefight (order 59): its first spot, else its cell (order 67)
function MilitaryTM:pushPost()
	local T = self.PUSH ---@type table
	return T.spotCount > 0 and T.SPOTS[1] or T.i
end

--order 64: the push for the commander (CommanderB:mayPush): the cell of its target, and the army in advantage there
--(order 67: its success over START_ESTIMATE, as at its start); nil out of a push
function MilitaryTM:PushAdvantage()
	local T, LINE = self.PUSH, self.LINES[FRONT_KEY]
	if not T or not LINE or self.army ~= "push" then
		return nil, false
	end
	return T.i, self:pushNow(LINE, T) > START_ESTIMATE
end

--the repair of the push (order 52, pandaro): from the gather to the end of the push the commander (CommanderB) and the
--builders at the front with no job (BuildersTM:pushRepair) go with the army, behind it (Behind), by FIGHT (order 59);
--nil out of a push
function MilitaryTM:PushRepair()
	if not (self.PUSH or self.gatherX) then
		return nil
	end
	return self:Behind()
end

--behind the army (order 59, in every state): the middle of its units, moved toward the middle of the base by the
--longest range on the ground of its units (to the middle of the base at most); the radius: the distance from the place
--to the unit of the army farthest from it. With the distance a place moves before its order is given again
--(LINE_MOVE); nil without units. Once a frame
function MilitaryTM:Behind()
	local frame = spGetGameFrame()
	if self.repairFrame == frame then
		return self.repairX, self.repairZ, self.repairRadius, LINE_MOVE
	end
	self.repairFrame, self.repairX = frame, nil
	local LINE = self.LINES[FRONT_KEY]
	local count, x, z, range = 0, 0, 0, 0
	for n = 1, LINE and LINE.count or 0 do
		local MEMBER = LINE.MEMBERS[n]
		local unitX, unitZ = MEMBER:Position()
		if unitX then
			count, x, z = count + 1, x + unitX, z + unitZ
			range = math.max(range, MEMBER.UNIT.RANGE.G or 0)
		end
	end
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if count == 0 or not baseX then
		return nil
	end
	x, z = x / count, z / count
	local far = Toolbox.Distance(x, z, baseX, baseZ)
	if far > 0 then
		local back = math.min(range, far) / far
		x, z = x + (baseX - x) * back, z + (baseZ - z) * back
	end
	local radius = 0
	for n = 1, LINE.count do
		local unitX, unitZ = LINE.MEMBERS[n]:Position()
		if unitX then
			radius = math.max(radius, Toolbox.Distance(x, z, unitX, unitZ))
		end
	end
	self.repairX, self.repairZ, self.repairRadius = x, z, radius
	return x, z, radius, LINE_MOVE
end

--the unit (a builder, a rez) at x, z stands still (no command) with work in its reach (order 59): wrecks in its cell
--(EcoAM:Wrecks), or a wounded unit of the team within its build distance. Its FIGHT is given again then
function MilitaryTM:WorkNear(behaviour, x, z)
	if spGetUnitCurrentCommand(behaviour.id) then
		return false
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local rez, reclaim = 0, 0
	if i then
		rez, reclaim = self.ai.ecoam:Wrecks(i)
	end
	if rez + reclaim > 0 then
		return true
	end
	for _, id in ipairs(spGetUnitsInCylinder(x, z, behaviour.UNIT.buildDistance or 0, self.teamId)) do
		local health, most = spGetUnitHealth(id)
		if health and health < most then
			return true
		end
	end
	return false
end

--the units that repair for the push now (the line push): the commander, the builders and the rez
function MilitaryTM:pushRepairers()
	local count, builderstm = 0, self.ai.builderstm
	for _, builder in ipairs(builderstm and builderstm.LIST or NO_BUILDERS) do
		count = count + ((builder.pushX or builder.armyX) and 1 or 0) --order 59: the commander behind the army
	end
	for _, support in ipairs(self.ai.squadstm.SUPPORTS) do
		count = count + (support.pushX and 1 or 0)
	end
	return count
end

-- the help to a neighbour (order 83, pandaro: the alarm is the gap between the teams; only the neighbour ahead helps,
-- by its gap, and only on the stretch of front of who is behind: its front narrows, behind it does with its units; no
-- one crosses the map, the help goes by a chain)
--The share of a team for the help: the mean of its quotas of mex and area (ControlAM:Quotas). The neighbours: the teams
--of SGO of the alliance alive on the border of ours (ControlAM:Neighbours). For every neighbour with a lower share the
--part of the army of the front line sent is (ours - its) / (ours + its); the parts of two summed, at most 1. Where: the
--units sent are points of the line of the neighbour (BuildingsTM:SectionOf, the cells out of our lane), in the stretch
--of it closest to us, as many cells as the part of its section; they are not of its hunts nor of its pushes, they
--stay ours and come back when the gap falls. Made again at every turn of the line (linePoints, once a frame), only
--with the army on the line. The black box: "[SGO bb] 5400 1 help to=2 share=1.10 their=0.40 part=0.47 units=6" when
--the part changes

function MilitaryTM:initHelp()
	self.HELP_X, self.HELP_Z = {}, {} ---@type number[], number[] the points of the front line with the stretches helped
	self.HELP_TEAM = {} ---@type integer[] point -> the team whose stretch it is, ours too
	self.HELP_PART = {} ---@type table<integer, number> team -> the part of the army of the line sent to it, 0 if none
	self.HELP_THEIR = {} ---@type table<integer, number> team -> its share at the last look
	self.HELP_WRITTEN = {} ---@type table<integer, number> team -> the part of its last line help
	self.HELP_UNITS = {} ---@type table<integer, integer> team -> our units on its stretch at the last linePlaces
	self.HELP_SUM = {} ---@type table<integer, number> team -> the weights of its points (helpWeights)
	self.HELP_CELLS, self.HELP_CX, self.HELP_CZ = {}, {}, {} ---@type integer[], number[], number[] a section of another team
	self.SIDE_X, self.SIDE_Z, self.SIDE_T = {}, {}, {} ---@type number[], number[], integer[] the stretches before ours
	self.helpShare = 0 ---@type number our share at the last look
	self.helpFrame = -1 ---@type integer
	self.helpCount = 0 ---@type integer the points of HELP_X, 0 with no help
end

local function shareOf(controlam, team) --of a team for the help: the mean of its quotas of mex and area
	local mex, area = controlam:Quotas(team)
	return (mex + area) / 2
end

--the points of the front line (linePoints): the cells of our section XS, ZS, and the stretches of the neighbours
--helped, in order along the line; our section alone with no help
function MilitaryTM:helpPoints(XS, ZS, cells)
	local frame = spGetGameFrame()
	if frame ~= self.helpFrame then
		self.helpFrame = frame
		self:lookHelp(XS, ZS, cells)
	end
	if self.helpCount == 0 then
		return XS, ZS, cells
	end
	return self.HELP_X, self.HELP_Z, self.helpCount
end

--the parts of the neighbours (see the top), in HELP_PART
function MilitaryTM:helpParts()
	local controlam, alliesam, ecoam = self.ai.controlam, self.ai.alliesam, self.ai.ecoam
	local PART, THEIR, sum = self.HELP_PART, self.HELP_THEIR, 0
	for team in pairs(PART) do
		PART[team] = 0
	end
	if BuildingsTM.AREAS_ON or not controlam.Quotas then
		return 0
	end
	local share = shareOf(controlam, self.teamId)
	self.helpShare = share
	local NEIGHBOURS = controlam:Neighbours(self.teamId)
	for _, team in ipairs(alliesam.TEAMS) do
		local near = team ~= self.teamId and (NEIGHBOURS[team] or 0) > 0 and not alliesam.DEAD[team]
		if near and ecoam:isOurs(team) then
			local their = shareOf(controlam, team)
			THEIR[team] = their
			if their < share then
				PART[team] = (share - their) / (share + their)
				sum = sum + PART[team]
			end
		end
	end
	if sum > 1 then --at most 1 in all
		for team, part in pairs(PART) do
			PART[team] = part / sum
		end
		sum = 1
	end
	return sum
end

--the stretch of the neighbour team closest to our section (its cells out of our lane, as many as its part of them),
--from the cell closest to us outward: in SIDE_* before our first point, else after our last (in HELP_*, from count)
function MilitaryTM:helpStretch(team, XS, ZS, cells, before, count)
	local buildingstm, controlam = self.ai.buildingstm, self.ai.controlam
	local CELLS, CX, CZ = self.HELP_CELLS, self.HELP_CX, self.HELP_CZ
	local n, out = buildingstm:SectionOf(team, CELLS, CX, CZ), 0
	for k = 1, n do --out of our lane
		if controlam:LaneCode(self.teamId, CELLS[k]) == 0 then
			out = out + 1
			CELLS[out], CX[out], CZ[out] = CELLS[k], CX[k], CZ[k]
		end
	end
	if out == 0 then
		return before, count
	end
	local first = Toolbox.DistanceSquared(CX[1], CZ[1], XS[1], ZS[1])
	local last = Toolbox.DistanceSquared(CX[out], CZ[out], XS[1], ZS[1])
	local firstEnd = Toolbox.DistanceSquared(CX[1], CZ[1], XS[cells], ZS[cells])
	local lastEnd = Toolbox.DistanceSquared(CX[out], CZ[out], XS[cells], ZS[cells])
	local atStart = mathMin(first, last) < mathMin(firstEnd, lastEnd) --closer to our first point
	local fromFirst = atStart and first <= last or not atStart and firstEnd <= lastEnd
	local take = mathMin(out, math.ceil(self.HELP_PART[team] * out))
	for m = 1, take do
		local k = fromFirst and m or out - m + 1 --from the cell closest to us
		if atStart then
			before = before + 1
			self.SIDE_X[before], self.SIDE_Z[before], self.SIDE_T[before] = CX[k], CZ[k], team
		else
			count = count + 1
			self.HELP_X[count], self.HELP_Z[count], self.HELP_TEAM[count] = CX[k], CZ[k], team
		end
	end
	return before, count
end

--the help made again (see the top): HELP_X, HELP_Z, HELP_TEAM and helpCount, 0 with no help
function MilitaryTM:lookHelp(XS, ZS, cells)
	self.helpCount = 0
	if self.army ~= "line" or self:helpParts() <= 0 then
		return
	end
	local HX, HZ, HT = self.HELP_X, self.HELP_Z, self.HELP_TEAM
	local before, after = 0, 0
	for _, team in ipairs(self.ai.alliesam.TEAMS) do
		if (self.HELP_PART[team] or 0) > 0 then
			before, after = self:helpStretch(team, XS, ZS, cells, before, after)
		end
	end
	if before + after == 0 then
		return
	end
	--the stretches after ours are in HELP_* from 1: moved after the place of ours and of the ones before
	local shift = before + cells
	for k = after, 1, -1 do
		HX[shift + k], HZ[shift + k], HT[shift + k] = HX[k], HZ[k], HT[k]
	end
	for k = 1, before do --the ones before ours from the farthest: SIDE_* from the closest
		local m = before - k + 1
		HX[k], HZ[k], HT[k] = self.SIDE_X[m], self.SIDE_Z[m], self.SIDE_T[m]
	end
	for k = 1, cells do
		HX[before + k], HZ[before + k], HT[before + k] = XS[k], ZS[k], self.teamId
	end
	self.helpCount = shift + after
	Toolbox.ClearTail(HX, self.helpCount)
	Toolbox.ClearTail(HZ, self.helpCount)
	Toolbox.ClearTail(HT, self.helpCount)
end

--the weights of the points (LINE_W summed, lineWeights) so that the stretch of every neighbour helped has its part of
--the total and ours the rest (a neighbour with no point gives its part back to us); the new total, 1
function MilitaryTM:helpWeights(points, total)
	local W, SUM, TEAMS, PART = self.LINE_W, self.HELP_SUM, self.HELP_TEAM, self.HELP_PART
	for team in pairs(SUM) do
		SUM[team] = 0
	end
	local previous = 0
	for k = 1, points do
		SUM[TEAMS[k]] = (SUM[TEAMS[k]] or 0) + W[k] - previous
		previous = W[k]
	end
	local ours = 1
	for team, part in pairs(PART) do
		ours = ours - ((SUM[team] or 0) > 0 and part or 0)
	end
	previous = 0
	local sum = 0
	for k = 1, points do
		local team = TEAMS[k]
		local weight = W[k] - previous
		previous = W[k]
		local target = team == self.teamId and mathMax(ours, 0) or PART[team] or 0
		sum = sum + (SUM[team] > 0 and weight * target / SUM[team] or 0)
		W[k] = sum
	end
	return sum > 0 and sum or total
end

--a line help for every neighbour whose part changed since its last one (see the top)
function MilitaryTM:helpLines(frame)
	if not DebugGM.BLACKBOX then
		return
	end
	for team, part in pairs(self.HELP_PART) do
		local rounded = mathFloor(part * 100 + 0.5) / 100
		if rounded ~= (self.HELP_WRITTEN[team] or 0) then
			self.HELP_WRITTEN[team] = rounded
			DebugGM.BB(
				frame,
				self.teamId,
				"help",
				string.format(
					"to=%d share=%.2f their=%.2f part=%.2f units=%d",
					team,
					self.helpShare,
					self.HELP_THEIR[team] or 0,
					part,
					self.helpCount > 0 and self.HELP_UNITS[team] or 0
				)
			)
		end
	end
end
