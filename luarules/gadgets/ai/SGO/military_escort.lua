--the lines of MilitaryTM on the posts (order 36; on the builders from decision 82, order 23): the units of a squad
--that forms, with no mission, do not wait at its rally point. They are one group, the army (order 59, pandaro: one
--group only, forward or back), at the front post (the cell of our section of the front closest to the enemy of the
--line: BuildingsTM:ClosestFront, enemyX, enemyZ); with no line (the opening) at our building closest to the enemy.
--The army has a state (army): line, on the cells of the section by their weights (order 50, linePlaces), by MOVE; push,
--the whole army by FIGHT to the goal (pushPoint of the spot of the push); back, by MOVE on the same line moved back
--(order 88, backPoints).
--A push (order 53), one at a time, to a target by the vote (order 67, military_targets.lua: pushVote; the cells of our
--lane past the line, with spots, the breach, chokes, enemy buildings and builders known, wrecks), the one tried with
--the highest vote (tried over StartAt, order 75), only with the army on the line (order 59: never from back), no
--fight of the army under START_ESTIMATE, our advanced lab not being built (t2Building); where it builds, a builder
--that may take it (an expander of level 1 or the commander, alive and not fled: pushBuilder). First it gathers at the cell of the section closest to
--the point of the target, and goes once GATHER_SHARE of its units are within GATHER_REACH of it, never before (order
--88); it gathers only while GATHER_SHARE of the metal of the army of the ground of the team is of the army of the line
--(armySparse, why sparsi); while it gathers the vote is made again at every turn and another target that wins takes its place,
--none and the gather falls (why=estimate, nobuilder, spots); when the gather starts the scout closest to the point
--goes there (order 56, sendPushScout). The gather falls (a line push cancel, gatherFalls) and an open push ends (back
--on the line by MOVE) when the army is not on the line, fights under EXIT (order 60: a fight between EXIT and
--START_ESTIMATE only keeps a new push from starting) or the advanced lab starts (t2). After the start the target stays
--until it is done (pushFinished: what «taken» is for its kinds), its estimate there (without the trust, order 71) falls
--under 1 - the boldness (exit), or the
--army is gone. Order 72 (pandaro), the hold: arrived, the push votes again at every turn (pushHold), its target among
--the candidates, and goes from where it is to another one tried with a higher vote (pushSwitch), never with a
--building of ours under way on its target (pushBuilding). Order 88 (the reviewer), in place of order 85: the units out
--of the lab while the army gathers or pushes do not go to it, they wait on the line (JOIN_KEY, a line of its own at the
--cell of the section closest to the enemy), and go with the next push.
--Order 88 (pandaro: once the line is drawn the units stay on it): out of the army that pushes no unit has an order
--beyond the line (BuildingsTM:Beyond): a place there is brought back onto it (linePlace), one of an arc there is not
--given (arcPlaces, as order 84 for the hunts). Order 90: who may pass is asked to TacticTM (MayGo, tactic_push.lua), by
--who chooses the place and last by MilitaryB before it gives the order (Gate).
--Order 88 (pandaro: they go and come back all together; waitPlace): on the way to the target a unit closer to it than the
--middle of the army by more than GATHER_REACH stops where it is till the middle is there too; not one in contact. After
--the push every unit has its place on the line at once, no gather point; while the middle of the army is beyond the line
--(returning) one farther back than it by more than LINE_MOVE, along the way of the line, goes only across till the middle
--is there too; not one a known enemy may fire at (the reviewer). No gather while it comes back (why rientro).
--Fight or go back (order 59, pandaro; armyFight), in a fight for MIN_ENGAGE, its estimate (fightEstimate): EXIT or
--over (order 60, pandaro; START_ESTIMATE before) it fights (lineFight); under it, pushing, the push ends (leave), and on
--the line or after a push (leave, exit) the army goes back.
--Order 88 (pandaro: a line that goes back, not a heap of units; out of the range of the enemies, not on the towers), in
--place of the steps of order 68: back, the points of its section all go back by the same depth, along the way of the
--line, just out of the range of every known mobile enemy of the ground (backPoints, looked at at every turn; with none
--that reaches them, on the line), a point never past the height of the middle of our base. Nobody is called: its units
--keep their places and fire at who comes in their range. On the line again as soon as the estimates at the front and
--against the closest blob are over START_ESTIMATE (backEstimate), or at once with no unit left (order 86, why vuoto:
--the new units have their post at the front again, turnLines). The commander makes an LLT at the line once a retreat
--(CommanderB:stepTower). A line frontline at every change of state; a line hold every 30 seconds (holdLine).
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
--their arc beyond our line is not given: the unit is called no more, and takes its place; order 88: of every line but
--the army that pushes. QUIET_FRAMES without a contact, the fight is over and the units go back to their places at once.
--Order 43: only a blob in the lane of the team (BuildingsTM:InLane) or, order 88, across in its section of the line
--(InPart); a blob of the fight out of both ends it at once (out). The black
--box has a line push at every step of a push: gather, cancel, start, arrive, hold (once a minute), done, recall,
--t2, t3, leave, exit, dead, nobuilder (order 67: with the cell and the kinds of the target, and end= at its end); a line
--pushvote at every choice of the target, a line boldness once a minute; a line linefight at the end of every fight of a
--line (post: the spot while the army pushes, its cell without one); a line frontline at every change of state of the army; a line spread every 30 seconds

--TEMPORARY: the numbers of the lines
local LINE_SPACING = 60 --@tune 40 120 elmos between two units of a line
local HUNT_SPACING = 80 --@tune 60 120 elmos between two units of the line of a hunt (order 71, the reviewer)
local ARC_RANGE = 0.8 --@tune 0.6 1 of the shortest range of the called: the radius of their arc (arcPlaces)
local LINE_MOVE = 150 --@tune 50 350 elmos a place moves, or a unit is away from it, before its MOVE is given again
MilitaryTM.LINE_MOVE = LINE_MOVE --the repair of the push too (PushRepair)
MilitaryTM.LINE_SPACING = LINE_SPACING --the step back too (stepBack, order 61)
local GATHER_SHARE = 0.75 --@tune 0.5 1 of the units of the front line at the gather point before a push goes (order 42); of the metal of the army on the line for a gather (order 88)
local GATHER_REACH = 600 --@tune 300 1200 elmos from the gather point within which a unit is there (order 42)
MilitaryTM.GATHER_REACH = GATHER_REACH --who is near a unit beyond the line (military_over.lua)

--the posts: the army 0, our building closest to the enemy (no line) -1, the units that wait on the line while the army
--gathers or pushes -2 (order 88), the hunts from -3 (military_hunt.lua)
local FRONT_KEY, BUILDING_KEY, JOIN_KEY = 0, -1, -2
local HOLD_FRAMES = 1800 --a line push hold of a group at its spot, once a minute
local START_ESTIMATE = 1 --the estimate over which the army fights (order 59); a push starts over StartAt (order 75)
local STEP_OUT = 100 --elmos past the range of the enemies where the line back stands (order 68, order 88)
local WAIT_FRAMES = 450 --a line pushwait at least every 15 seconds while no push goes (order 40)
local SPREAD_FRAMES = 900 --a line spread and a line hold every 30 seconds (orders 42, 88)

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
	--the points of the line back (backPoints, order 88), by how much it went back, the frame they are of
	self.BACK_X, self.BACK_Z = {}, {} ---@type number[], number[]
	self.depth, self.backFrame = 0, -1 ---@type number, integer
	self.LINES = {} ---@type table<integer, table?> post -> its line
	self.ENEMY_STARTS = nil ---@type number[]? x and z of the starts of the enemy teams, in a row, once known
	self.ONE_X, self.ONE_Z = {}, {} ---@type number[], number[] the one point of the places of a line (linePoints)
	self.spreadFrame, self.holdFrame = -SPREAD_FRAMES, -SPREAD_FRAMES ---@type integer, integer the last lines spread, hold
	self.HOLD_WIDE, self.HOLD_DEEP = {}, {} ---@type number[], number[] where its units are, across and along (holdLine)
	self.LINE_W, self.LINE_ENEMY = {}, {} ---@type number[], number[] by point: the weights summed, the enemy (lineWeights)
	--of the front line at its last linePlaces, for the line spread: the highest and the lowest weight, the cell of the
	--highest, the most advanced builder (its ID and cell, 0 if none)
	self.weightMost, self.weightLeast, self.weightCell, self.advancedID, self.advancedCell = 0, 0, 0, 0, 0
	self.LINE_TARGETS, self.lineTargetCount = {}, 0 ---@type table[], integer the blobs a line fights, closest first (lineEnemy)
	self.FIGHT_UNITS = {} ---@type table[] the units free for a target (lineFight)
	self.fightSerial, self.fightPass = 0, 0 ---@type integer, integer a fight of a line, a pass of lineFight
	self.pushScout, self.pushScoutState = nil, "none" ---@type table?, string the scout of the push (sendPushScout)
end

function MilitaryTM:initPush() --the state of the army, and its push
	--order 67: the target of the push, one at a time (a copy of a candidate of the vote, military_targets.lua), nil if
	--none; the target of the gather, while gatherX; their tables
	self.PUSH, self.PUSH_TARGET, self.GATHER = nil, {}, {} ---@type table?, table, table
	--what is still to build at the target of the push (pushNeeds): a spot, a geo, the point of a breach or a choke
	self.pushSpot, self.pushGeo = nil, nil ---@type integer?, integer?
	self.pushTowerX, self.pushTowerZ = nil, nil ---@type number?, number?
	self.pushArrived = false ---@type boolean the push has arrived at its target: a point of the line (order 53)
	self.army = "line" ---@type string the state of the army: line, push, back (order 59)
	self.retreats = 0 ---@type integer the times it went back
	self.pushSkip = nil ---@type integer? the cell of the last push ended with no builder: not the next target (57-bis)
	self.waitReason, self.waitFrame = nil, 0 ---@type string?, integer the last line pushwait
	self.gatherX, self.gatherZ = nil, nil ---@type number?, number? a push gathers (order 42)
	self.returning = false ---@type boolean the army comes back from a push, its middle beyond the line (order 88)
end

function MilitaryTM:addPost(count, key, x, z) --the post key at x, z after the count ones; the new count
	count = count + 1
	self.POSTS[count], self.POST_X[key], self.POST_Z[key] = key, x, z
	return count
end

--the posts of the turn (POSTS): with a line, the hunts (order 54, military_hunt.lua), then the army: at the goal of
--the push if it is still one (pushKeep), else at the front; while it pushes or gathers, the
--post of who waits on the line (order 88: last, the new units go there; at the front too); without a line, our building
--closest to the enemy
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
			count = self:addPost(count, FRONT_KEY, x, z)
		end
		if T or self.gatherX then
			count = self:addPost(count, JOIN_KEY, x, z)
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
--(it is still a post)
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
		for _, behaviour in ipairs(SQUAD.MEMBERS) do
			if not (behaviour.post and ORDER[behaviour.post]) then
				behaviour.post, behaviour.lineX = nil, nil
			end
		end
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
	end
	return behaviour.post ~= nil
end

--a squad that forms: every unit to a post (lineUnit); their places and fights are at the end of the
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
		turn = -1, --the turn (MilitaryTM.turns) it was looked at last
		x = 0, --the middle of its units
		z = 0,
		reach = 0, --the reach of a contact of its units (MilitaryTM:contactReach)
		fighting = false, --it fights since fightFrame
		blob = 0, --its first target, the last turn with one
		fightId = 0, --the fight, behaviour.called of its units called (order 56)
		orders = 0, --the turns it gave orders in the fight, the black box
		targets = 0, --the targets it had, the black box
		SEEN = {}, --blob ID -> true, the targets it had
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

--the lines of the units of the squads that form: their units, their places, their fights; a line with
--no unit left, or whose post is no longer one, ends its fight, lets its spot go and goes
function MilitaryTM:turnLines(frame)
	local LINES, turn = self.LINES, self.turns
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.escorting then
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
	self:armyTurn(frame)
	self:holdLine(frame)
	self:overLook(frame)
end

--what the army does, at the end of its turn (turnLines), its lines known: a push with nobody ends, and so does the
--stand back; a push with no builder ends (pushNoBuilder), one gathers, starts or votes again (pushStart)
function MilitaryTM:armyTurn(frame)
	local ARMY = self.LINES[FRONT_KEY]
	self.returning = self.returning and ARMY ~= nil
	if self.PUSH and not ARMY then --order 57-bis: nobody goes there
		self:pushEnd(nil, "dead", frame, 0)
	end
	if self.army == "back" and not ARMY then --order 86: an army with no unit does not stand back
		self:armyTo(nil, "line", "vuoto", frame, 0)
	end
	self:pushNoBuilder(frame)
	self:pushStart(frame)
	self:boldnessLine(frame)
end

function MilitaryTM:armyReturns(LINE) --the army back from a push: until its middle is behind the line (order 88)
	self.returning = self.returning and self.ai.buildingstm:Beyond(LINE.x, LINE.z)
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

--the blob is one of ours for a line: in the lane of the team (order 43), or across in its section of the line (order 88,
--the reviewer: BuildingsTM:InPart)
function MilitaryTM:lineOurs(BLOB)
	local buildingstm, POS = self.ai.buildingstm, BLOB.POS
	return buildingstm:InLane(POS.x, POS.z) or buildingstm:InPart(POS.x, POS.z)
end

--a blob of the ground in contact with the line or that comes toward it, the closest to its middle, nil if none (order
--42); all of them in LINE_TARGETS, the closest first, lineTargetCount of them (order 56): in contact with one of its units (within the reach of the line, its radius too), or it comes toward (arriving) a
--cell of the section (the army on the line; back, a point of the line back) or the post (the others, the army pushing)
function MilitaryTM:lineEnemy(LINE)
	local x, z, reach, MEMBERS = LINE.x, LINE.z, LINE.reach, LINE.MEMBERS
	local XS, ZS, points = self.ai.buildingstm:Line()
	if LINE.anchor == FRONT_KEY and self.army == "back" then
		XS, ZS, points = self:backPoints()
	elseif LINE.anchor ~= FRONT_KEY or self.army ~= "line" then
		XS, ZS, points = self.ONE_X, self.ONE_Z, 1
		XS[1], ZS[1] = self.POST_X[LINE.anchor], self.POST_Z[LINE.anchor]
	end
	local TARGETS, count = self.LINE_TARGETS, 0
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local found = false
		local lane = self:lineOurs(BLOB) --out of the lane: not ours (order 43)
		for n = 1, lane and LINE.count or 0 do
			local unitX = MEMBERS[n].lineAtX
			if unitX and self:inFight(BLOB, unitX, MEMBERS[n].lineAtZ, reach) then
				found = true
				break
			end
		end
		for n = 1, (found or not lane) and 0 or points do
			if XS[n] and self:arriving(BLOB, XS[n], ZS[n], reach) then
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
	if not self:lineCentre(LINE) then
		return
	end
	if LINE.anchor == FRONT_KEY then
		self:armyReturns(LINE)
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
		if FOUGHT and not self:lineOurs(FOUGHT) then --out of the lane (order 43)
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
--army back calls nobody (order 88, the reviewer): all keep their places
function MilitaryTM:lineFight(LINE, frame)
	local TARGETS, MEMBERS = self.LINE_TARGETS, LINE.MEMBERS
	local pass, ordered, called = self.fightPass + 1, 0, 0
	self.fightPass = pass
	local back = LINE.anchor == FRONT_KEY and self.army == "back"
	for t = 1, back and 0 or self.lineTargetCount do
		ordered = ordered + self:fightTarget(LINE, TARGETS[t], pass)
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
--not cross. A FIGHT only to a unit not called yet, or whose place moved more than LINE_MOVE; how many. A place where the
--unit may not go (TacticTM:MayGo, order 90) is not given: it is called no more, and takes its place in the line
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
		behaviour.fightRadius = mathMax(LINE_SPACING, ARC_RANGE * (behaviour.UNIT.maxRange or 0))
		behaviour.fightKey = behaviour.fightRadius * 16 + angle
	end
	for n = take + 1, #FREE do
		FREE[n].fightKey = HUGE
	end
	table.sort(FREE, byFightKey)
	local ordered, first, radius, far = 0, 1, 0, LINE_MOVE * LINE_MOVE
	local frame = spGetGameFrame()
	local hunt, tactictm = LINE.anchor < JOIN_KEY, self.ai.tactictm --of a hunt (order 84)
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
			local new = behaviour.called ~= LINE.fightId or not behaviour.fightX --after a stepBack too (order 61)
			local stepping = frame < (behaviour.stepUntil or 0)
			local moved = new or Toolbox.DistanceSquared(x, z, behaviour.fightX, behaviour.fightZ) > far
			local _, _, may = tactictm:MayGo(behaviour, x, z, LINE)
			if not may then
				behaviour.called, behaviour.fightX = nil, nil
			elseif unitX and not stepping and moved then
				local command = hunt and CMD.MOVE or CMD.FIGHT
				local timeout = behaviour:TimeoutTo(unitX, unitZ, x, z)
				behaviour:Order(command, x, z, timeout, hunt and "hunt" or "fight")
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

--the range on the ground of a known mobile enemy of the ground (a dot not of the air: ThreatAM.UNKNOWN_RANGE); 0 if it
--is not one, or has none
local function groundRange(ai, ENEMY)
	local UNIT = ENEMY.UNIT
	if not ENEMY.x then
		return 0
	elseif not UNIT then
		return ENEMY.layer ~= "A" and ai.threatam.UNKNOWN_RANGE or 0
	end
	return not UNIT.isImmobile and UNIT.mtype ~= "air" and UNIT.RANGE.G or 0
end

--a known enemy may fire at a unit of the ground at x, z: a mobile one (groundRange) or a tower (THREAT_STATIC)
function MilitaryTM:underFire(x, z)
	local ai = self.ai
	local i = ai.gridgm:RawPosToIndex(x, z)
	if i and ai.threatam.THREAT_STATIC.G:Get(i) > 0 then
		return true
	end
	for _, ENEMY in ipairs(ai.enemyam.LIST) do
		local range = groundRange(ai, ENEMY)
		if range > 0 and Toolbox.DistanceSquared(ENEMY.x, ENEMY.z, x, z) <= range * range then
			return true
		end
	end
	return false
end

--how much the line goes back (order 88): the least with which no known mobile enemy of the ground may fire at any of the
--cells points XS, ZS moved back by it along the way of the line (groundRange), and STEP_OUT more; 0 if none may. An enemy reaches a point moved back from its first to its
--last depth: under the last one the line goes on to it, and all are looked at again
function MilitaryTM:backDepth(XS, ZS, cells)
	local wayX, wayZ = self.ai.buildingstm.wayX, self.ai.buildingstm.wayZ
	local depth, again = 0, cells > 0
	while again do
		again = false
		for _, ENEMY in ipairs(self.ai.enemyam.LIST) do
			local range = groundRange(self.ai, ENEMY)
			for k = 1, range > 0 and cells or 0 do
				local dx, dz = ENEMY.x - XS[k], ENEMY.z - ZS[k]
				local ahead, aside = dx * wayX + dz * wayZ, dz * wayX - dx * wayZ
				local half = mathSqrt(mathMax(0, range * range - aside * aside))
				if depth >= -half - ahead and depth < half - ahead then
					depth, again = half - ahead, true
				end
			end
		end
	end
	return depth > 0 and depth + STEP_OUT or 0
end

--the points of the army back (order 88, pandaro): the cells of its section, all moved back by backDepth, toward us along
--the way of the line, so the line keeps its form; a point never past the height of the middle of our base (the
--reviewer). In BACK_X, BACK_Z; how many. Once a frame
function MilitaryTM:backPoints()
	local BACK_X, BACK_Z, frame = self.BACK_X, self.BACK_Z, spGetGameFrame()
	if self.backFrame == frame then
		return BACK_X, BACK_Z, #BACK_X
	end
	self.backFrame = frame
	local buildingstm = self.ai.buildingstm
	local XS, ZS, cells = buildingstm:Line()
	local wayX, wayZ = buildingstm.wayX, buildingstm.wayZ
	local baseX, baseZ = buildingstm:BaseCentre()
	self.depth = self:backDepth(XS, ZS, cells)
	for k = 1, cells do
		local depth = self.depth
		if baseX then
			depth = mathMin(depth, mathMax(0, (XS[k] - baseX) * wayX + (ZS[k] - baseZ) * wayZ))
		end
		BACK_X[k], BACK_Z[k] = XS[k] - depth * wayX, ZS[k] - depth * wayZ
	end
	Toolbox.ClearTail(BACK_X, cells)
	Toolbox.ClearTail(BACK_Z, cells)
	return BACK_X, BACK_Z, cells
end

--the points of the places of a line: the cells of the section for the army on the line (order 42), moved back for the
--army back (order 88), else its one point: the post (the goal of the push), the gather point while the army gathers;
--XS, ZS, how many
function MilitaryTM:linePoints(LINE)
	local ONE_X, ONE_Z = self.ONE_X, self.ONE_Z
	if LINE.anchor == FRONT_KEY and self.army == "line" then
		if self.gatherX then
			ONE_X[1], ONE_Z[1] = self.gatherX, self.gatherZ
			return ONE_X, ONE_Z, 1
		end
		local XS, ZS, cells = self.ai.buildingstm:Line()
		if cells > 0 then
			return XS, ZS, cells
		end
	elseif LINE.anchor == FRONT_KEY and self.army == "back" then
		return self:backPoints()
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
--order 61: every place, not only the middle). A MOVE only to a unit whose place moved more than LINE_MOVE since its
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
	end
	local sumX, sumZ, placed, first, before = 0, 0, 0, 1, 0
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
			for n = first, last do
				if not LINE.fighting or MEMBERS[n].called ~= LINE.fightId then --the called fight (order 56)
					local space = LINE.anchor < JOIN_KEY and HUNT_SPACING or LINE_SPACING
					local side = (n - (first + last) / 2) * space
					local x, z = anchorX - dz * side, anchorZ + dx * side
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
end

--where a unit of the army, at unitX, unitZ, goes now for its place x, z (order 88, see the top): there, or, while it
--waits for the middle of the army (waitX, waitZ: where it stopped), where it stopped on the way to the target, at the
--height where it stopped on the way back
function MilitaryTM:waitPlace(behaviour, unitX, unitZ, x, z)
	local LINE, T = self.LINES[FRONT_KEY], self.PUSH
	local out = self.army == "push" and T and not self.pushArrived
	local wait, wayX, wayZ = false, self.ai.buildingstm.wayX, self.ai.buildingstm.wayZ
	if LINE and out then
		local ahead = Toolbox.Distance(LINE.x, LINE.z, T.x, T.z) - Toolbox.Distance(unitX, unitZ, T.x, T.z)
		wait = ahead > (behaviour.waitX and 0 or GATHER_REACH)
		for _, BLOB in ipairs(wait and self.ai.blobsam:Blobs("G") or NO_BUILDERS) do
			wait = wait and not self:inFight(BLOB, unitX, unitZ, LINE.reach)
		end
	elseif LINE and self.returning then
		local ahead = (LINE.x - unitX) * wayX + (LINE.z - unitZ) * wayZ
		wait = ahead > (behaviour.waitX and 0 or LINE_MOVE) and not self:underFire(unitX, unitZ)
	end
	if not wait then
		behaviour.waitX = nil
		return x, z
	elseif not behaviour.waitX then
		behaviour.waitX, behaviour.waitZ = unitX, unitZ
	end
	if out then
		return behaviour.waitX, behaviour.waitZ
	end
	--its height over the place, where it stopped, or where it is if it was moved back (order 90: never ahead of it)
	local stopped = (behaviour.waitX - x) * wayX + (behaviour.waitZ - z) * wayZ
	local up = mathMax(0, mathMin(stopped, (unitX - x) * wayX + (unitZ - z) * wayZ))
	return x + up * wayX, z + up * wayZ
end

--the unit to its place x, z (in the map), as linePlaces says, by MOVE; by FIGHT in the army that pushes (order 53,
--pandaro: who fires from afar stops at its range, who has a short one goes on) only. Order 84 (pandaro): in a hunt by
--MOVE, never FIGHT; and a unit of a hunt past our line (BuildingsTM:Passed false) has its MOVE again at every turn,
--its place the same or not; the place. Order 88: where the unit may not go beyond the line (TacticTM:MayGo) it is
--brought back onto it; one of the army may wait on its way (waitPlace). A
--unit within LINE_MOVE of its place is in line (inLine, order 54) from then on, whatever its post (order 54ter), until
--its squad takes a mission
function MilitaryTM:linePlace(behaviour, x, z, frame)
	local far, post, buildingstm = LINE_MOVE * LINE_MOVE, behaviour.post, self.ai.buildingstm
	local pushing = post == FRONT_KEY and self.army == "push"
	x, z = self.ai.tactictm:MayGo(behaviour, x, z)
	x, z = mathMin(Game.mapSizeX - 8, mathMax(8, x)), mathMin(Game.mapSizeZ - 8, mathMax(8, z))
	local unitX, unitZ = behaviour:Position()
	local goX, goZ = x, z
	if unitX and post == FRONT_KEY then
		goX, goZ = self:waitPlace(behaviour, unitX, unitZ, x, z)
	end
	local distance = unitX and Toolbox.DistanceSquared(unitX, unitZ, goX, goZ) or HUGE
	local moved = not behaviour.lineX or Toolbox.DistanceSquared(goX, goZ, behaviour.lineX, behaviour.lineZ) > far
	local away = unitX and frame >= (behaviour.lineTimeout or 0) and distance > far
	behaviour.inLine = behaviour.inLine or distance <= far
	local out = unitX and post and post < JOIN_KEY and buildingstm:Passed(unitX, unitZ) == false
	if unitX and (moved or away or out) and frame >= (behaviour.stepUntil or 0) then --not while it steps back (stepBack, order 61)
		local timeout = behaviour:TimeoutTo(unitX, unitZ, goX, goZ)
		behaviour.lineX, behaviour.lineZ, behaviour.lineTimeout = goX, goZ, timeout
		local why = post == FRONT_KEY and self:armyWhy() or (post and post < JOIN_KEY) and "hunt" or "place"
		behaviour:Order(pushing and CMD.FIGHT or CMD.MOVE, goX, goZ, timeout, why)
	end
	return x, z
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
		"units=%d cells=%d near=%d metal=%d wmax=%.2f wmin=%.2f maxcell=%d builder=%d bcell=%d bmetal=%d",
		LINE.count,
		cells,
		near,
		LINE.force,
		self.weightMost,
		self.weightLeast,
		self.weightCell,
		self.advancedID,
		self.advancedCell,
		builderMetal
	)
	DebugGM.BB(frame, self.teamId, "spread", text)
end

--the extent of the first count VALUES, without the tenth of them farthest on each side (holdLine)
local function extent(VALUES, count)
	if count == 0 then
		return 0
	end
	Toolbox.ClearTail(VALUES, count)
	table.sort(VALUES)
	local out = mathFloor(count / 10)
	return VALUES[count - out] - VALUES[1 + out]
end

--"[SGO bb] <frame> <team> hold state=line units=20 inplace=17 low=-1200 high=900 cells=9 depth=0 wide=1800 deep=240"
--(order 88, pandaro: is the line held?), every SPREAD_FRAMES, in every state (gather: on the line, at the gather point):
--the units of the army, the ones within LINE_MOVE of their place; the section: its first and last cell across, how many,
--by how much it went back; how wide the army is across and how deep along the way of the line, without the tenth of its
--units farthest on each side
function MilitaryTM:holdLine(frame)
	if not DebugGM.BLACKBOX or frame - self.holdFrame < SPREAD_FRAMES then
		return
	end
	self.holdFrame = frame
	local buildingstm, LINE, back = self.ai.buildingstm, self.LINES[FRONT_KEY], self.army == "back"
	local XS, ZS, cells = buildingstm:Line()
	local wayX, wayZ = buildingstm.wayX, buildingstm.wayZ
	local low, high = 0, 0
	for k = 1, cells do
		local across = ZS[k] * wayX - XS[k] * wayZ
		low, high = k > 1 and mathMin(low, across) or across, k > 1 and mathMax(high, across) or across
	end
	if back then
		self:backPoints() --depth
	end
	local WIDE, DEEP, count, inplace = self.HOLD_WIDE, self.HOLD_DEEP, 0, 0
	for n = 1, LINE and LINE.count or 0 do
		local behaviour = LINE.MEMBERS[n]
		local x, z = behaviour:Position()
		if x then
			count = count + 1
			WIDE[count], DEEP[count] = z * wayX - x * wayZ, x * wayX + z * wayZ
			local placeX = behaviour.lineX
			if placeX and Toolbox.DistanceSquared(x, z, placeX, behaviour.lineZ) <= LINE_MOVE * LINE_MOVE then
				inplace = inplace + 1
			end
		end
	end
	local text = string.format(
		"state=%s units=%d inplace=%d low=%d high=%d cells=%d depth=%d wide=%d deep=%d",
		self.gatherX and "gather" or self.army,
		LINE and LINE.count or 0,
		inplace,
		low,
		high,
		cells,
		back and self.depth or 0,
		extent(WIDE, count),
		extent(DEEP, count)
	)
	DebugGM.BB(frame, self.teamId, "hold", text)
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
--(fightEstimate) EXIT or over it fights (order 60); under it, pushing, the push ends (leave: back, pushEnd), on the line
--it goes back (order 88: a tower of ours no longer keeps it there). Back, with backEstimate over START_ESTIMATE, on the
--line at once, in a fight or not. True if it moved
function MilitaryTM:armyFight(LINE, frame)
	if LINE.anchor ~= FRONT_KEY then
		return false
	elseif self.army == "back" then
		local estimate = self:backEstimate(LINE)
		if estimate <= START_ESTIMATE then
			return false
		end
		self:armyTo(LINE, "line", "vantaggio", frame, estimate)
		return true
	elseif not LINE.fighting or frame - LINE.fightFrame < MilitaryTM.MIN_ENGAGE then
		return false
	end
	local estimate = self:fightEstimate(LINE)
	if estimate >= MilitaryTM.EXIT then
		return false
	elseif self.army == "push" then
		self:pushEnd(LINE, "leave", frame, estimate)
	else
		self:endLineFight(LINE, "back", frame)
		self:armyTo(LINE, "back", "svantaggio", frame, estimate)
	end
	return true
end

--the estimate with which the army back goes on the line again (order 88, the reviewer): the lower of the one at the
--front (the cell of the section closest to the enemy, order 54) and the one against the blob of the ground that hits the
--ground closest to the army; 0 without a line
function MilitaryTM:backEstimate(LINE)
	local buildingstm = self.ai.buildingstm
	local x, z = buildingstm:ClosestFront(buildingstm.enemyX, buildingstm.enemyZ)
	if not x then
		return 0
	end
	local best, least = nil, HUGE ---@type table?, number
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local distance = Toolbox.DistanceSquared(BLOB.POS.x, BLOB.POS.z, LINE.x, LINE.z)
		if BLOB.KNOWN.THREAT.G + BLOB.GUESS.THREAT.G > 0 and distance < least then
			best, least = BLOB, distance
		end
	end
	local estimate = self:Estimate(LINE, x, z, nil)
	return best and mathMin(estimate, self:Estimate(LINE, best.POS.x, best.POS.z, best)) or estimate
end

function MilitaryTM:newPlaces(LINE) --its units, if any, take a new place, whatever the one they have (linePlace)
	for n = 1, LINE and LINE.count or 0 do
		LINE.MEMBERS[n].lineX = nil
	end
end

--the army goes to the state to (line, push, back), why (vantaggio, svantaggio, vuoto, t2, t3, meta): its units to their
--new places at once; a line frontline "from=line to=back why=svantaggio units=20 estimate=0.62"
function MilitaryTM:armyTo(LINE, to, why, frame, estimate)
	local from = self.army
	self.army = to
	self.retreats = self.retreats + (to == "back" and 1 or 0)
	self:newPlaces(LINE)
	if LINE and to ~= "push" then
		self:linePlaces(LINE, frame)
	end
	if DebugGM.BLACKBOX then
		local text = "from=%s to=%s why=%s units=%d estimate=%.2f"
		local count = LINE and LINE.count or 0
		local line = string.format(text, from, to, why, count, mathMin(estimate, 99))
		DebugGM.BB(frame, self.teamId, "frontline", line)
	end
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
--exit: pandaro, the army goes back), our advanced lab starts (t2, order 59) or our lab of level 3 is built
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
--starts, the scout of the team closest to the spot (not a radar plane, nor one in a hunt) leaves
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
		if scoutX and not scout.radarPlane and not scout.hunt then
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

--the army leaves the target of its push: its fight is over, it is no more there; its line, nil if none
function MilitaryTM:armyLeaves(frame)
	local ARMY = self.LINES[FRONT_KEY]
	if ARMY and ARMY.fighting then
		self:endLineFight(ARMY, "left", frame)
	end
	self.repairFrame = nil --order 57-bis: the commander and the rez back to their jobs at once
	if ARMY then
		ARMY.arriveFrame = nil
	end
	return ARMY
end

--the push ends: the target falls, and its point is no longer a point of the line (order 53); the army back on the line
--(order 59): its fight ends, all go by MOVE to their places, the called too; a line push (of the army, if any). Order
--88: lost (leave, exit) with the estimate under EXIT it is back; its units come back together (returning)
function MilitaryTM:pushEnd(LINE, event, frame, estimate, quiet)
	local T = self.PUSH
	if not T then
		return
	end
	local ARMY = self:armyLeaves(frame)
	self.PUSH = nil
	self.pushSpot, self.pushGeo, self.pushTowerX, self.pushTowerZ = nil, nil, nil, nil
	if self.pushArrived then
		self.pushArrived = false
		self.ai.alliesam:PushAt(self.teamId, nil, nil)
	end
	local leave = event == "leave" or event == "exit"
	local why = (leave and "svantaggio") or (event == "t2" and "t2") or (event == "t3" and "t3") or "meta"
	local back = leave and ARMY and estimate < MilitaryTM.EXIT
	self.returning = ARMY ~= nil and self.ai.buildingstm:Beyond(ARMY.x, ARMY.z)
	self:armyTo(ARMY, back and "back" or "line", why, frame, estimate)
	self.ai.buildingstm:DrawPush(nil) --DA CANCELLARE
	if quiet then --its line already written
		return
	elseif LINE then
		self:pushLine(LINE, T, event, frame, estimate)
	else
		self:pushText(T, event, frame, 0, 0, 0, 0, estimate)
	end
end

function MilitaryTM:unitsNear(LINE, x, z) --how many units of the line are within GATHER_REACH of x, z (order 42)
	local there, far = 0, GATHER_REACH * GATHER_REACH
	for n = 1, LINE.count do
		local unitX, unitZ = LINE.MEMBERS[n]:Position()
		there = there + ((unitX and Toolbox.DistanceSquared(unitX, unitZ, x, z) <= far) and 1 or 0)
	end
	return there
end

function MilitaryTM:gathered(LINE, x, z) --GATHER_SHARE of the units of the line are near x, z (unitsNear, order 42)
	return LINE.count > 0 and self:unitsNear(LINE, x, z) >= GATHER_SHARE * LINE.count
end

--the army starts a push (order 53): no push going, units in the army (one is enough), nothing that blocks it
--(pushBlock), a target by the vote (pushVote, order 67). First it gathers (order 42) at the cell of the section closest
--to the point of the target (gatherX, gatherZ; a line push gather), and goes once GATHER_SHARE of its units are within
--GATHER_REACH of it. While it gathers the vote is made again at every turn: another target
--that wins takes its place, with its gather point; none, or what gatherFalls says, and
--the gather falls (a line push cancel). After the start the target stays (order 67, pandaro). The army goes there whole
--(push); the units out after it wait on the line (JOIN_KEY, order 88). While none goes nor gathers, a line pushwait with the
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
	if not self:gathered(LINE, self.gatherX, self.gatherZ) then
		return
	end
	local T = copyTarget(self.GATHER, self.PUSH_TARGET)
	local estimate = T.success
	self.ai.buildingstm:DrawPush(LINE.x or self.gatherX, LINE.z or self.gatherZ, T.x, T.z) --DA CANCELLARE
	self.PUSH, self.gatherX, self.pushSkip = T, nil, nil
	self:pushNeeds(T)
	self:armyOut(LINE, self:pushPoint(T.x, T.z))
	self:armyTo(LINE, "push", "vantaggio", frame, estimate)
	local seen = self.pushScoutState == "arrived" and "yes"
		or self.pushScoutState == "going" and "no"
		or self.pushScoutState
	local extra = string.format(" scout=%s towers=%d startAt=%.2f", seen, self:towerMetal(T.x, T.z), self:StartAt())
	self:pushText(T, "start", frame, LINE.count, LINE.force, 0, 0, estimate, nil, extra)
	self:pushVoteLine("start", frame)
end

--the army goes out to x, z, the goal of a push that starts or changes its target: its post is there, its units take
--their new places, the metal killed and lost is of this push (the black box). Order 58: the post of who waits on the
--line is one at once, not only at the next lookPosts (React runs between)
function MilitaryTM:armyOut(LINE, x, z)
	LINE.killedAll, LINE.lostAll, LINE.arriveFrame = 0, 0, nil
	local frontX, frontZ = self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY]
	self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY] = x, z
	if frontX and not self.POST_ORDER[JOIN_KEY] then
		self.postCount = self:addPost(self.postCount, JOIN_KEY, frontX, frontZ)
		self.POST_ORDER[JOIN_KEY] = self.postCount
	end
	self:newPlaces(LINE)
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
	copyTarget(best, T)
	self:pushNeeds(T)
	self.ai.buildingstm:DrawPush(LINE.x, LINE.z, T.x, T.z) --DA CANCELLARE
	if DebugGM.BLACKBOX then
		local extra = string.format(" from=%d to=%d voteFrom=%.2f voteTo=%.2f", from, T.i, voteFrom, T.vote)
		self:pushText(T, "switch", frame, LINE.count, LINE.force, LINE.killedAll, LINE.lostAll, T.success, nil, extra)
	end
	self:armyOut(LINE, self:pushPoint(T.x, T.z)) --after its line: the metal is of the old target
	self:pushVoteLine("switch", frame)
end

--what keeps the army from a push (order 59), nil if nothing: not on the line (back), in a fight under START_ESTIMATE
--with start, under EXIT for the gather (fight, order 60), our advanced lab being built (t2), our lab of level 3 being
--built (t3: order 72, pandaro, back after order 68), the army on its way back from a push (rientro) or not together
--(sparsi: order 88). No builder for a target where it builds: the vote (order 67)
function MilitaryTM:pushBlock(start)
	return (self.army ~= "line" and "back")
		or (self:armyLosing(start and START_ESTIMATE or MilitaryTM.EXIT) and "fight")
		or (self.ai.tactictm:Input("t2Building") > 0 and "t2")
		or (self.ai.tactictm:T3Building() and "t3")
		or (self.returning and "rientro")
		or (self:armySparse() and "sparsi")
		or nil
end

--the metal of the army of the ground of the team alive (order 88): the units of the squads, in a hunt or on their way
--too, and the wounded; no scouts, no supports
function MilitaryTM:armyMetal()
	local metal = 0
	for _, SQUAD in ipairs(self.SQUADS) do
		for _, behaviour in ipairs(SQUAD.mtype ~= "air" and SQUAD.MEMBERS or NO_BUILDERS) do
			metal = metal + behaviour.UNIT.metalCost
		end
	end
	for _, behaviour in ipairs(self.WOUNDED) do --out of their squad
		if behaviour.UNIT.mtype ~= "air" and not behaviour.support then
			metal = metal + behaviour.UNIT.metalCost
		end
	end
	return metal
end

--under GATHER_SHARE of the metal of the army of the ground (armyMetal) is of the army of the line (order 88)
function MilitaryTM:armySparse()
	local LINE = self.LINES[FRONT_KEY]
	return (LINE and LINE.force or 0) < GATHER_SHARE * self:armyMetal()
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
--t2, t3, rientro, sparsi, spots: no candidate, estimate: none tried, nobuilder: only where it builds and no builder)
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
	self.waitReason = nil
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
--first of the vote (0 with none); defense and attack, the units of the squads that went out, no more (order 90)
function MilitaryTM:pushWait(reason, frame, LINE, spots, estimate)
	self.waitReason, self.waitFrame = reason, frame
	local fighting = LINE and LINE.fighting and "yes" or "no"
	local text = "why=%s units=%d fighting=%s spots=%d estimate=%.2f defense=0 attack=0"
	local count = LINE and LINE.count or 0
	estimate = math.min(estimate, 99) --huge with no enemy at the spot: string.format refuses inf
	local line = string.format(text, reason, count, fighting, spots, estimate)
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

--the push arrives at its target T (linePush). Order 53 (pandaro): at the first arrive its point is a point of the line
--of the alliance (AlliesAM:PushAt) until the push ends, only where it builds (order 67: the line moves only with what we
--build): the expander of the push builds there, the towers vote on the new line
function MilitaryTM:pushArrives(T)
	if self.pushArrived then
		return
	end
	self.pushArrived = true
	if MilitaryTM.TargetBuilds(T) then
		self.ai.alliesam:PushAt(self.teamId, T.x, T.z)
	end
end

--the army that pushes at its target: arrives (its middle within LINE_MOVE of the middle of its places, or GATHER_SHARE
--of its units within GATHER_REACH of the point: order 57-bis; it leaves past twice that, and not so many there), and
--holds it: a line push hold every HOLD_FRAMES while there
function MilitaryTM:linePush(LINE, frame)
	local T = self.PUSH
	if LINE.anchor ~= FRONT_KEY or not T or not LINE.placeX then
		LINE.arriveFrame = nil
		return
	end
	local distance = Toolbox.DistanceSquared(LINE.x, LINE.z, LINE.placeX, LINE.placeZ)
	local there = self:gathered(LINE, T.x, T.z) --order 57-bis: spread, but there
	if LINE.arriveFrame and distance > 4 * LINE_MOVE * LINE_MOVE and not there then
		LINE.arriveFrame = nil
	elseif not LINE.arriveFrame and (distance <= LINE_MOVE * LINE_MOVE or there) then
		LINE.arriveFrame, LINE.holdFrame = frame, frame
		self:pushArrives(T)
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
			.. " army=%s",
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
		self.army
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
	for _, support in ipairs(self.SUPPORTS) do
		count = count + (support.pushX and 1 or 0)
	end
	return count
end
