--the lines of MilitaryTM on the posts (order 36; on the builders from decision 82, order 23): the units of a squad
--that forms, with no mission, do not wait at its rally point. They are one group, the army (order 59, pandaro: one
--group only, forward or back), at the front post (the cell of our section of the front closest to the enemy of the
--line: TacticTM:ClosestFront, enemyX, enemyZ); with no line (the opening) at our building closest to the enemy.
--What the army does, its state and its push, is for TacticTM (order 90, tactic_push.lua); here, where its units stand:
--line, on the cells of the section by their weights (order 50, linePlaces), by MOVE; push, the whole army by FIGHT to the
--goal (TacticTM:pushPoint of its target); back, by MOVE on the same line moved back (order 88, backPoints); while it
--gathers, at the gather point.
--Order 88 (the reviewer), in place of order 85: the units out
--of the lab while the army gathers or pushes do not go to it, they wait on the line (JOIN_KEY, a line of its own at the
--cell of the section closest to the enemy), and go with the next push.
--Order 88 (pandaro: once the line is drawn the units stay on it): out of the army that pushes no unit has an order
--beyond the line (TacticTM:Beyond): a place there is brought back onto it (linePlace), one of an arc there is not
--given (arcPlaces, as order 84 for the hunts). Order 90: who may pass is asked to TacticTM (MayGo, tactic_push.lua), by
--who chooses the place and last by MilitaryB before it gives the order (Gate).
--Order 88 (pandaro: they go and come back all together; waitPlace): on the way to the target a unit closer to it than the
--middle of the army by more than GATHER_REACH stops where it is till the middle is there too; not one in contact, nor
--one under a known enemy tower. After
--the push every unit has its place on the line at once, no gather point; while the middle of the army is beyond the line
--(TacticTM.returning) one farther back than it by more than LINE_MOVE, along the way of the line, goes only across till
--the middle is there too; not one a known enemy may fire at (the reviewer).
--Order 88 (pandaro: a line that goes back, not a heap of units; out of the range of the enemies, not on the towers), in
--place of the steps of order 68: back, the points of its section all go back by the same depth, along the way of the
--line, just out of the range of every known mobile enemy of the ground (backPoints, looked at at every turn; with none
--that reaches them, on the line), a point never past the height of the middle of our base. Nobody is called: its units
--keep their places and fire at who comes in their range. The commander makes an LLT at the line once a retreat
--(CommanderTM:stepTower). A line hold every 30 seconds (holdLine).
--The places of the army on the line: on the cells, on the side of the enemy, across the way to the enemy, a unit
--every LINE_SPACING (order 59: on the point, no step ahead); a place under the fire of a known enemy tower steps back
--(clearOfTowers), but in a push (order 95: under the towers it has to destroy it stays, underTowers); a MOVE to its place, given again only once the place moved more than LINE_MOVE. The enemy: the
--closest blob of the ground if it is closer than the closest start of an enemy team, else that start (enemySide).
--A blob of the ground within the reach of a contact of one of its units, or that comes toward a cell of the section
--(the post, for the other lines; arriving): the line fights (order 56, lineFight). At every turn the targets are the
--blobs in contact now, the closest to the line first; for each, from the unit closest to it, the units it needs to
--have the estimate ENTER there, all of the line if not enough; who is not needed at the first goes to the next. A
--unit called stays called until the fight ends; who is not called keeps its place. The called FIGHT to a place on an
--arc around their target, on our side (arcPlaces); an order is given again only to a unit whose place moved more
--than LINE_MOVE. Order 95 (pandaro): the ones of the army on the line go beyond it, up to their arc, on who hits a
--building or a builder of ours, if the alliance is even there (TacticTM:MayCallOut, EvenThere); else, and once the
--target is no more so, they take their place in the line. Order 84 (pandaro: in a hunt no FIGHT, never past our line):
--the ones of a hunt MOVE, and a place of their arc beyond our line is not given: the unit is called no more, and takes
--its place; order 88: of every line but the army that pushes. QUIET_FRAMES without a contact, the fight is over and the units go back to their places at once.
--Order 43: only a blob in the lane of the team (TacticTM:InLane) or, order 88, across in its section of the line
--(InPart); a blob of the fight out of both ends it at once (out). The black
--box has a line linefight at the end of every fight of a line (post: the spot while the army pushes, its cell without
--one), a line spread every 30 seconds

--TEMPORARY: the numbers of the lines
local LINE_SPACING = 60 --@tune 40 120 elmos between two units of a line
local HUNT_SPACING = 80 --@tune 60 120 elmos between two units of the line of a hunt (order 71, the reviewer)
local ARC_RANGE = 0.8 --@tune 0.6 1 of the shortest range of the called: the radius of their arc (arcPlaces)
local LINE_MOVE = 150 --@tune 50 350 elmos a place moves, or a unit is away from it, before its MOVE is given again
MilitaryTM.LINE_MOVE = LINE_MOVE --the repair of the push too (PushRepair)
MilitaryTM.LINE_SPACING = LINE_SPACING --the step back too (stepBack, order 61)
local GATHER_REACH = 600 --@tune 300 1200 elmos from the gather point within which a unit is there (order 42)
MilitaryTM.GATHER_REACH = GATHER_REACH --who is near a unit beyond the line (military_over.lua)

--the posts: the army 0, our building closest to the enemy (no line) -1, the units that wait on the line while the army
--gathers or pushes -2 (order 88), the hunts from -3 (military_hunt.lua)
local FRONT_KEY, BUILDING_KEY, JOIN_KEY = 0, -1, -2
local STEP_OUT = 100 --elmos past the range of the enemies where the line back stands (order 68, order 88)
local SPREAD_FRAMES = 900 --a line spread and a line hold every 30 seconds (orders 42, 88)

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGetUnitHealth = Spring.GetUnitHealth
local NO_BUILDERS = {} --the builders of a team without BuildersTM (pushRepairers)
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
	self.ONE_X, self.ONE_Z = {}, {} ---@type number[], number[] the one point of the places of a line (linePoints)
	self.spreadFrame, self.holdFrame = -SPREAD_FRAMES, -SPREAD_FRAMES ---@type integer, integer the last lines spread, hold
	self.HOLD_WIDE, self.HOLD_DEEP = {}, {} ---@type number[], number[] where its units are, across and along (holdLine)
	self.LINE_W, self.LINE_ENEMY = {}, {} ---@type number[], number[] by point: the weights summed, the enemy (lineWeights)
	--of the front line at its last linePlaces, for the line spread: the highest and the lowest weight, the cell of the
	--highest, the most advanced builder (its ID and cell, 0 if none)
	self.weightMost, self.weightLeast, self.weightCell, self.advancedID, self.advancedCell = 0, 0, 0, 0, 0
	self.LINE_TARGETS, self.lineTargetCount = {}, 0 ---@type table[], integer the blobs a line fights, closest first (lineEnemy)
	self.LINE_DISTANCES = {} ---@type number[] by place in LINE_TARGETS: its squared distance from the middle of the line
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
--the push if it is still one (pushKeep), else at the front; while it pushes or gathers, the
--post of who waits on the line (order 88: last, the new units go there; at the front too); without a line, our building
--closest to the enemy
function MilitaryTM:makePosts()
	local tactictm, count = self.ai.tactictm, 0
	local _, _, fronts = tactictm:Line()
	if fronts > 0 then
		local T = tactictm:pushKeep()
		for _, HUNT in ipairs(tactictm.HUNTS) do --at its control point while in control (order 66)
			count = self:addPost(count, HUNT.key, HUNT.controlX or HUNT.aimX, HUNT.controlZ or HUNT.aimZ)
		end
		local x, z = tactictm:ClosestFront(tactictm.enemyX, tactictm.enemyZ)
		if T then
			count = self:addPost(count, FRONT_KEY, tactictm:pushPoint(T.x, T.z))
		else
			count = self:addPost(count, FRONT_KEY, x, z)
		end
		if T or tactictm.gatherX then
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
	self.ai.tactictm:huntLook(frame)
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

--the enemy for x, z: the closest start of an enemy team alive (EnemyAM.STARTS, DEAD); nil, nil if none is known (order 90)
function MilitaryTM:enemySide(x, z)
	local bestX, bestZ, closest = nil, nil, HUGE ---@type number?, number?, number
	local DEAD = self.ai.enemyam.DEAD
	for team, START in pairs(self.ai.enemyam.STARTS) do
		local distance = Toolbox.DistanceSquared(x, z, START.x, START.z)
		if distance < closest and not DEAD[team] then
			bestX, bestZ, closest = START.x, START.z, distance
		end
	end
	return bestX, bestZ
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

--where a unit is, for the line fallen: scout, wounded, support; with no post forming (in a squad) or none; at its post
--building, join (it waits on the line) or hunt; of the army push or back, and on the line way (from the lab, never in
--line yet), gather, return (from a push) or line
function MilitaryTM:placeOf(behaviour)
	local post, tactictm = behaviour.post, self.ai.tactictm
	if behaviour.isScout then
		return "scout"
	elseif behaviour.wounded then
		return "wounded"
	elseif behaviour.support then
		return "support"
	elseif not post then
		return behaviour.squad and "forming" or "none"
	elseif post ~= FRONT_KEY then
		return post == BUILDING_KEY and "building" or post == JOIN_KEY and "join" or "hunt"
	elseif tactictm.army ~= "line" then
		return tactictm.army
	elseif not behaviour.inLine then
		return "way"
	end
	return tactictm.gatherX and "gather" or tactictm.returning and "return" or "line"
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
		SEEN = {}, --blob ID -> the last pass of lineFight in which it let the units out of the line, 0 if none: its targets
		orderFrame = 0, --its last orders
		gap = 0, --the most frames without orders with a contact
		called = 0, --the most units called
		asked = 0, --the black box, summed over the turns of the fight: the units chosen for a target (arcPlaces), and
		refusedLine = 0, --the ones with a place beyond the line, and nobody there to go out for (TacticTM:MayCallOut)
		refusedFar = 0, --farther from the target of the push than the army
		refusedStep = 0, --that step back, and keep the order they have
		refusedBack = 0, --of the army back, that calls nobody
		refusedWeak = 0, --beyond the line, on who hits our things, the alliance not even there
		refusedTower = 0, --so, the alliance even, the place under an enemy tower
		out = 0, --the ones with a place beyond the line, given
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
		placeX = nil, --the middle of its places, at its last linePlaces; nil after armyOut, until the new ones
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
	local tactictm = self.ai.tactictm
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
			if anchor == FRONT_KEY and tactictm.PUSH then
				tactictm:pushEnd(LINE, "dead", frame, 0)
			end
			tactictm:HuntLineGone(LINE)
			LINES[anchor] = nil
		else
			self:turnLine(LINE, frame)
		end
	end
	tactictm:armyTurn(frame)
	self:holdLine(frame)
	self:overLook(frame)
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
--the reviewer: TacticTM:InPart)
function MilitaryTM:lineOurs(BLOB)
	local tactictm, POS = self.ai.tactictm, BLOB.POS
	return tactictm:InLane(POS.x, POS.z) or tactictm:InPart(POS.x, POS.z)
end

--a blob of the ground in contact with the line or that comes toward it, the closest to its middle, nil if none (order
--42); all of them in LINE_TARGETS, the closest first, lineTargetCount of them (order 56): in contact with one of its units (within the reach of the line, its radius too), or it comes toward (arriving) a
--cell of the section (the army on the line; back, a point of the line back) or the post (the others, the army pushing)
function MilitaryTM:lineEnemy(LINE)
	local tactictm = self.ai.tactictm
	local x, z, reach, MEMBERS = LINE.x, LINE.z, LINE.reach, LINE.MEMBERS
	local XS, ZS, points = tactictm:Line()
	if LINE.anchor == FRONT_KEY and tactictm.army == "back" then
		XS, ZS, points = self:backPoints()
	elseif LINE.anchor ~= FRONT_KEY or tactictm.army ~= "line" then
		XS, ZS, points = self.ONE_X, self.ONE_Z, 1
		XS[1], ZS[1] = self.POST_X[LINE.anchor], self.POST_Z[LINE.anchor]
	end
	local TARGETS, DISTANCES, count = self.LINE_TARGETS, self.LINE_DISTANCES, 0
	for _, BLOB in ipairs(self.ai.enemyam:Blobs("G")) do
		local found = false
		local lane = self:lineOurs(BLOB) --out of the lane: not ours (order 43)
		for n = 1, lane and LINE.count or 0 do
			local unitX = MEMBERS[n].lineAtX
			if unitX and ControlAM.InFight(BLOB, unitX, MEMBERS[n].lineAtZ, reach) then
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
			local k = count
			while k > 0 and DISTANCES[k] > distance do
				TARGETS[k + 1], DISTANCES[k + 1] = TARGETS[k], DISTANCES[k]
				k = k - 1
			end
			TARGETS[k + 1], DISTANCES[k + 1], count = BLOB, distance, count + 1
		end
	end
	Toolbox.ClearTail(TARGETS, count)
	Toolbox.ClearTail(DISTANCES, count)
	self.lineTargetCount = count
	return TARGETS[1]
end

--the line fights (lineFight at every turn with a target; it ends after QUIET_FRAMES without contact, or at once when its
--last target left the lane, and its units go back to their places), or starts to fight a blob in contact or that
--comes, or keeps its places
function MilitaryTM:turnLine(LINE, frame)
	local tactictm = self.ai.tactictm
	if not self:lineCentre(LINE) then
		return
	end
	if LINE.anchor == FRONT_KEY then
		tactictm:armyReturns(LINE)
	end
	self:linePush(LINE, frame)
	self:lineSpread(LINE, frame)
	if tactictm:armyFight(LINE, frame) then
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
		local FOUGHT = self.ai.enemyam:BlobByID(LINE.blob)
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
		LINE.asked, LINE.refusedLine, LINE.refusedFar, LINE.refusedStep, LINE.refusedBack = 0, 0, 0, 0, 0
		LINE.refusedWeak, LINE.refusedTower, LINE.out = 0, 0, 0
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
--little, or changes its name on the spot, gets no new order), each from the closest to it, until their metal
--(FightMetal: none of an antiair) is the metal with which the estimate there is ENTER (NeedOfFight). ENTER, 3: with forces
--that all fire together, who is N times stronger loses about 1 - sqrt(1 - 1/N^2) of its units: all when even, 25% at 1.5, 13% at 2, 6% at 3, 3% at 4;
--over 3 there is little to gain. Not enough: all of them. A unit called before and not taken now keeps its order
--(nobody goes back while there is a contact); the others keep their places (linePlaces). The taken to arcPlaces. The
--army back calls nobody (order 88, the reviewer): all keep their places
function MilitaryTM:lineFight(LINE, frame)
	local TARGETS, MEMBERS = self.LINE_TARGETS, LINE.MEMBERS
	local pass, ordered, called = self.fightPass + 1, 0, 0
	self.fightPass = pass
	local back = LINE.anchor == FRONT_KEY and self.ai.tactictm.army == "back"
	for t = 1, back and 0 or self.lineTargetCount do
		ordered = ordered + self:fightTarget(LINE, TARGETS[t], pass)
	end
	for n = 1, LINE.count do --called no more: taken and given no place; out for a target that lets nobody out now
		local behaviour = MEMBERS[n]
		local taken = behaviour.fightPass == pass
		if behaviour.placePass ~= pass and (taken or behaviour.outX and LINE.SEEN[behaviour.outFor] ~= pass) then
			behaviour.called, behaviour.fightX, behaviour.outX = nil, nil, nil
		end
	end
	if back and self.lineTargetCount > 0 and DebugGM.BLACKBOX then
		LINE.refusedBack = (LINE.refusedBack or 0) + LINE.count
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
	local free, tactictm = 0, self.ai.tactictm
	local hits = tactictm:MayCallOut(LINE, BLOB)
	for n = 1, LINE.count do
		local behaviour = MEMBERS[n]
		--on who hits our things also the ones that a target before took and gave no place
		if behaviour.fightPass ~= pass or hits and behaviour.placePass ~= pass then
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
	self:Estimate(LINE, targetX, targetZ, BLOB, hits)
	local need, metal, take = self:NeedOfFight(MilitaryTM.ENTER), 0, 0
	while take < free and (take == 0 or metal < need) do
		take = take + 1
		metal = metal + MilitaryTM.FightMetal(FREE[take].UNIT) --an antiair goes too, and fills nothing
	end
	if metal < need then
		take = free
	end
	--of the taken only the ones there, as the allies (ControlAM:Estimate): who is far on the line is not there yet
	local there, near = 0, hits and self.FIGHT.radius + BLOB.radius or 0
	for n = 1, take do
		local behaviour = FREE[n]
		local x, z = behaviour.lineAtX, behaviour.lineAtZ
		behaviour.fightPass = pass
		if hits and x and Toolbox.DistanceSquared(x, z, targetX, targetZ) <= near * near then
			there = there + MilitaryTM.FightMetal(behaviour.UNIT)
		end
	end
	local out = hits and tactictm:EvenThere(there)
	if not LINE.SEEN[BLOB.id] then
		LINE.targets = LINE.targets + 1
	end
	LINE.SEEN[BLOB.id] = out and pass or 0
	return self:arcPlaces(LINE, BLOB, take, out, hits and "refusedWeak" or "refusedLine")
end

--the places of the first take units of FIGHT_UNITS (order 56): on an arc around the target, on
--our side (centred on the way from the target to the point of the line closest to it: linePoints), at ARC_RANGE of the
--range of the unit, a unit every LINE_SPACING, at most a half circle; a full arc goes on one LINE_SPACING farther.
--Different ranges make different arcs. The units of an arc in the order of their angle around the target, so they do
--not cross. A FIGHT only to a unit not called yet, or whose place moved more than LINE_MOVE; how many. A place where the
--unit may not go (TacticTM:MayGo, order 90) is not given: it is called no more, and takes its place in the line; with
--out (fightTarget) beyond the line it is, but under an enemy tower. refused: the count of the ones not given, else
function MilitaryTM:arcPlaces(LINE, BLOB, take, out, refused)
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
	--the black box: in the push the target is what refuses a place (TacticTM:MayGo), with out only a tower
	local pushing = LINE.anchor == FRONT_KEY and tactictm.army == "push" and tactictm.PUSH
	refused = pushing and "refusedFar" or out and "refusedTower" or refused
	if DebugGM.BLACKBOX then
		LINE.asked = (LINE.asked or 0) + take
	end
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
			local over = false --beyond the line, and it may (order 95): not under an enemy tower, it would step back
			if out and not may then
				local controlam = self.ai.controlam
				over = controlam:MetalAt(x, z) <= controlam:MetalAt(x, z, "moving")
			end
			if DebugGM.BLACKBOX and over then
				LINE.out = (LINE.out or 0) + 1
			end
			if may or over then
				behaviour.placePass = self.fightPass
			end
			if not may and not over then --lineFight calls it no more, if no other target gives it a place
				if DebugGM.BLACKBOX then
					LINE[refused] = (LINE[refused] or 0) + 1
				end
			elseif unitX and not stepping and moved then
				local command = hunt and CMD.MOVE or CMD.FIGHT
				local timeout = behaviour:TimeoutTo(unitX, unitZ, x, z)
				behaviour.outX, behaviour.outZ = over and x or nil, over and z or nil --before the gate looks
				behaviour.outFor = over and BLOB.id or nil
				behaviour:Order(command, x, z, timeout, hunt and "hunt" or "fight")
				behaviour.called, behaviour.fightX, behaviour.fightZ = LINE.fightId, x, z
				behaviour.lineX = nil --back to its place after the fight
				ordered = ordered + 1
			elseif unitX and moved and DebugGM.BLACKBOX then --it steps back
				LINE.refusedStep = (LINE.refusedStep or 0) + 1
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
	for _, BLOB in ipairs(self.ai.enemyam:Blobs("G")) do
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
	local builderstm, tactictm = self.ai.builderstm, self.ai.tactictm
	local bestX, bestZ, best, least = nil, nil, nil, HUGE ---@type number?, number?, table?, number
	for _, builder in ipairs(builderstm.LIST) do
		local x, _, z = nil, nil, nil
		if not self.ai.alliesam:Fled(builder.id) then
			x, _, z = spGetUnitPosition(builder.id)
		end
		if x and tactictm:InLane(x, z) and not builderstm:InBase(x, z) then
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
	local BLOBS = self.ai.enemyam:Blobs("G")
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
--the ground (EnemyAM.THREAT_STATIC, layer G); the middle of the base at most (order 50, pandaro)
function MilitaryTM:clearOfTowers(x, z)
	local grid, STATIC = self.ai.gridgm, self.ai.enemyam.THREAT_STATIC.G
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

--the range on the ground of a known mobile enemy of the ground (a dot not of the air: EnemyAM.UNKNOWN_RANGE); 0 if it
--is not one, or has none
local function groundRange(ai, ENEMY)
	local UNIT = ENEMY.UNIT
	if not ENEMY.x then
		return 0
	elseif not UNIT then
		return ENEMY.layer ~= "A" and ai.enemyam.UNKNOWN_RANGE or 0
	end
	return not UNIT.isImmobile and UNIT.mtype ~= "air" and UNIT.RANGE.G or 0
end

--a known enemy may fire at a unit of the ground at x, z: a mobile one (groundRange) or a tower (THREAT_STATIC)
function MilitaryTM:underFire(x, z)
	local ai = self.ai
	local i = ai.gridgm:RawPosToIndex(x, z)
	if i and ai.enemyam.THREAT_STATIC.G:Get(i) > 0 then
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
	local wayX, wayZ = self.ai.tactictm.wayX, self.ai.tactictm.wayZ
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
	local buildingstm, tactictm = self.ai.buildingstm, self.ai.tactictm
	local XS, ZS, cells = tactictm:Line()
	local wayX, wayZ = tactictm.wayX, tactictm.wayZ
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
	local tactictm = self.ai.tactictm
	local ONE_X, ONE_Z = self.ONE_X, self.ONE_Z
	if LINE.anchor == FRONT_KEY and tactictm.army == "line" then
		if tactictm.gatherX then
			ONE_X[1], ONE_Z[1] = tactictm.gatherX, tactictm.gatherZ
			return ONE_X, ONE_Z, 1
		end
		local XS, ZS, cells = tactictm:Line()
		if cells > 0 then
			return XS, ZS, cells
		end
	elseif LINE.anchor == FRONT_KEY and tactictm.army == "back" then
		return self:backPoints()
	end
	local x = self.POST_X[LINE.anchor]
	ONE_X[1], ONE_Z[1] = x, self.POST_Z[LINE.anchor]
	return ONE_X, ONE_Z, x and 1 or 0
end

--the target of the push of the army while a known enemy tower covers it, nil if not: the army is there to destroy that
--tower, and stays under its fire, places and units (linePlaces, stepBack). The estimate decides if it leaves (pushKeep)
function MilitaryTM:underTowers(LINE)
	local tactictm = self.ai.tactictm
	local T = LINE.anchor == FRONT_KEY and tactictm.army == "push" and tactictm.PUSH or nil
	local i = T and self.ai.gridgm:RawPosToIndex(T.x, T.z)
	return i and self.ai.enemyam.THREAT_STATIC.G:Get(i) > 0 and T or nil
end

--every unit of the line to its place (order 42; order 50, pandaro): the units in order along the line (from the first
--point of linePoints to the last: lineKey; by their place, else where they are), so they do not cross and keep their
--order; the metal of the line follows the weights of the points (lineWeights): a unit goes to the point where the half
--of its metal falls (weightPoint). The place: on its point (order 59, pandaro), the units of a point across the way to
--the enemy (lineEnemySide), a unit every LINE_SPACING; every place out of the fire of the enemy towers (clearOfTowers,
--order 61: every place, not only the middle), but of the army that pushes: with a tower over its target they stay
--(underTowers), else one under fire is on the point of the target. A MOVE only to a unit whose place moved more than LINE_MOVE since its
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
	local pushing = LINE.anchor == FRONT_KEY and self.ai.tactictm.army == "push"
	local under, STATIC = self:underTowers(LINE), self.ai.enemyam.THREAT_STATIC.G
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
					local i = pushing and not under and self.ai.gridgm:RawPosToIndex(x, z)
					if not pushing then
						x, z = self:clearOfTowers(x, z)
					elseif i and STATIC:Get(i) > 0 then --the target is out of their fire: there, not back toward the base
						x, z = anchorX, anchorZ
					end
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
	local tactictm = self.ai.tactictm
	local LINE, T = self.LINES[FRONT_KEY], tactictm.PUSH
	local out = tactictm.army == "push" and T and not tactictm.pushArrived
	local wait, wayX, wayZ = false, tactictm.wayX, tactictm.wayZ
	if LINE and out then
		local ahead = Toolbox.Distance(LINE.x, LINE.z, T.x, T.z) - Toolbox.Distance(unitX, unitZ, T.x, T.z)
		local i = self.ai.gridgm:RawPosToIndex(unitX, unitZ)
		local tower = i and self.ai.enemyam.THREAT_STATIC.G:Get(i) > 0 --under a tower it does not stand still
		wait = not tower and ahead > (behaviour.waitX and 0 or GATHER_REACH)
		for _, BLOB in ipairs(wait and self.ai.enemyam:Blobs("G") or NO_BUILDERS) do
			wait = wait and not ControlAM.InFight(BLOB, unitX, unitZ, LINE.reach)
		end
	elseif LINE and tactictm.returning then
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
--MOVE, never FIGHT; and a unit of a hunt past our line (TacticTM:BehindLine false) has its MOVE again at every turn,
--its place the same or not; the place. Order 88: where the unit may not go beyond the line (TacticTM:MayGo) it is
--brought back onto it; one of the army may wait on its way (waitPlace). A
--unit within LINE_MOVE of its place is in line (inLine, order 54) from then on, whatever its post (order 54ter), until
--its squad takes a mission
function MilitaryTM:linePlace(behaviour, x, z, frame)
	local far, post, tactictm = LINE_MOVE * LINE_MOVE, behaviour.post, self.ai.tactictm
	local pushing = post == FRONT_KEY and tactictm.army == "push"
	x, z = tactictm:MayGo(behaviour, x, z)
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
	local out = unitX and post and post < JOIN_KEY and tactictm:BehindLine(unitX, unitZ) == false
	if unitX and (moved or away or out) and frame >= (behaviour.stepUntil or 0) then --not while it steps back (stepBack, order 61)
		local timeout = behaviour:TimeoutTo(unitX, unitZ, goX, goZ)
		behaviour.lineX, behaviour.lineZ, behaviour.lineTimeout = goX, goZ, timeout
		local why = post == FRONT_KEY and tactictm:armyWhy() or (post and post < JOIN_KEY) and "hunt" or "place"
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
	local XS, ZS, cells = self.ai.tactictm:Line()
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
	local tactictm = self.ai.tactictm
	if not DebugGM.BLACKBOX or frame - self.holdFrame < SPREAD_FRAMES then
		return
	end
	self.holdFrame = frame
	local LINE, back = self.LINES[FRONT_KEY], tactictm.army == "back"
	local XS, ZS, cells = tactictm:Line()
	local wayX, wayZ = tactictm.wayX, tactictm.wayZ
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
		tactictm.gatherX and "gather" or tactictm.army,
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

function MilitaryTM:newPlaces(LINE) --its units, if any, take a new place, whatever the one they have (linePlace)
	for n = 1, LINE and LINE.count or 0 do
		LINE.MEMBERS[n].lineX = nil
	end
end

-- the army in a push: its scout, how it goes out and leaves (TacticTM: tactic_push.lua)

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

function MilitaryTM:unitsNear(LINE, x, z) --how many units of the line are within GATHER_REACH of x, z (order 42)
	local there, far = 0, GATHER_REACH * GATHER_REACH
	for n = 1, LINE.count do
		local unitX, unitZ = LINE.MEMBERS[n]:Position()
		there = there + ((unitX and Toolbox.DistanceSquared(unitX, unitZ, x, z) <= far) and 1 or 0)
	end
	return there
end

--the army goes out to x, z, the goal of a push that starts or changes its target: its post is there, its units take
--their new places, the metal killed and lost is of this push (the black box). Order 58: the post of who waits on the
--line is one at once, not only at the next lookPosts (React runs between)
function MilitaryTM:armyOut(LINE, x, z)
	LINE.killedAll, LINE.lostAll, LINE.arriveFrame = 0, 0, nil
	LINE.placeX, LINE.placeZ = nil, nil --the old places say nothing of the target (linePush)
	local frontX, frontZ = self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY]
	self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY] = x, z
	if frontX and not self.POST_ORDER[JOIN_KEY] then
		self.postCount = self:addPost(self.postCount, JOIN_KEY, frontX, frontZ)
		self.POST_ORDER[JOIN_KEY] = self.postCount
	end
	self:newPlaces(LINE)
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

--the army that pushes at its target: arrives (its middle within LINE_MOVE of the middle of its places, or GATHER_SHARE
--of its units within GATHER_REACH of the point: order 57-bis; it leaves past twice that, and not so many there), and
--holds it: a line push hold once a minute while there. With no new places yet (armyOut) only its units say it
function MilitaryTM:linePush(LINE, frame)
	local tactictm = self.ai.tactictm
	local T = tactictm.PUSH
	if LINE.anchor ~= FRONT_KEY or not T then
		LINE.arriveFrame = nil
		return
	end
	local distance = LINE.placeX and Toolbox.DistanceSquared(LINE.x, LINE.z, LINE.placeX, LINE.placeZ) or HUGE
	local there = tactictm:gathered(LINE, T.x, T.z) --order 57-bis: spread, but there
	if LINE.arriveFrame and distance > 4 * LINE_MOVE * LINE_MOVE and not there then
		LINE.arriveFrame = nil
	elseif not LINE.arriveFrame and (distance <= LINE_MOVE * LINE_MOVE or there) then
		LINE.arriveFrame, LINE.holdFrame = frame, frame
		tactictm:pushArrives(T)
		tactictm:pushLine(LINE, T, "arrive", frame, 0)
	elseif LINE.arriveFrame and frame - LINE.holdFrame >= Toolbox.MINUTE then
		LINE.holdFrame = frame
		tactictm:pushLine(LINE, T, "hold", frame, 0)
	end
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
--linefight in the black box, with at its end " asked=40 refused=line:4,far:0,step:2,back:0,weak:0,tower:0
--out=0": of the units chosen for its targets the ones with no order, by why, and the ones let beyond the line (newLine),
--summed over the turns of the fight, not units apart
function MilitaryTM:endLineFight(LINE, how, frame)
	local tactictm = self.ai.tactictm
	LINE.fighting = false
	if not DebugGM.BLACKBOX then
		return
	end
	local text = string.format(
		"post=%d units=%d metal=%d frames=%d killed=%d lost=%d how=%s far=%d orders=%d targets=%d gap=%d called=%d line=%d"
			.. " army=%s asked=%d refused=line:%d,far:%d,step:%d,back:%d,weak:%d,tower:%d out=%d",
		LINE.anchor == FRONT_KEY and tactictm.PUSH and tactictm:pushPost() or LINE.anchor, --its target while the army pushes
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
		tactictm.army,
		LINE.asked or 0,
		LINE.refusedLine or 0,
		LINE.refusedFar or 0,
		LINE.refusedStep or 0,
		LINE.refusedBack or 0,
		LINE.refusedWeak or 0,
		LINE.refusedTower or 0,
		LINE.out or 0
	)
	DebugGM.BB(frame, self.teamId, "linefight", text)
end

--the repair of the push (order 52, pandaro): from the gather to the end of the push the commander (CommanderB) and the
--builders at the front with no job (BuildersTM:pushRepair) go with the army, behind it (Behind), by FIGHT (order 59);
--nil out of a push
function MilitaryTM:PushRepair()
	local tactictm = self.ai.tactictm
	if not (tactictm.PUSH or tactictm.gatherX) then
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
--(EcoAM:Wrecks), or another unit of the team wounded within its build distance. Its FIGHT is given again then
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
		if id ~= behaviour.id and health and health < most then
			return true
		end
	end
	return false
end

--the units that repair for the push now (the line push): the commander, the builders and the rez
function MilitaryTM:pushRepairers()
	local count, builderstm, commandertm = 0, self.ai.builderstm, self.ai.commandertm
	for _, builder in ipairs(builderstm and builderstm.LIST or NO_BUILDERS) do
		--order 59: the commander behind the army
		count = count + ((builder.pushX or commandertm:WithArmy(builder.id)) and 1 or 0)
	end
	for _, support in ipairs(self.SUPPORTS) do
		count = count + (support.pushX and 1 or 0)
	end
	return count
end
