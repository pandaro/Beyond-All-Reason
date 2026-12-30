--the lines of MilitaryTM on the posts (order 36; on the builders from decision 82, order 23): the units of a squad
--that forms, with no mission, do not wait at its rally point. They are one group, the army (order 59, pandaro: one
--group only, forward or back), at the front post (the cell of our section of the front closest to the enemy of the
--line: TacticTM:ClosestFront, enemyX, enemyZ); with no line (the opening) at our building closest to the enemy.
--What the army does, its state and its push, is for TacticTM (order 90, tactic_push.lua); here, where its units stand:
--line, on the cells of the section by their weights (order 50, linePlaces), by MOVE; push, the whole army by FIGHT to the
--goal (TacticTM:pushPoint of its target); back, by MOVE on the same line moved back (order 88, backPoints); while it
--gathers, around the middle it had when the gather started (order 139).
--Order 88 (the reviewer), in place of order 85: the units out
--of the lab while the army gathers or pushes do not go to it, they wait on the line (JOIN_KEY, a line of its own at the
--cell of the section closest to the enemy), and go with the next push, or in a block to the army that is out (order 118,
--BLOCK_KEY: when, and who, is for TacticTM, tactic_reinforce.lua). The block is a line of its own, by MOVE to the middle of
--the army; nobody of it is called to a fight on its way, and it is of the army only once it is there (BlockArrives).
--Order 88 (pandaro: once the line is drawn the units stay on it): out of the army that pushes no unit has an order
--beyond the line (TacticTM:Beyond): a place there is brought back onto it (linePlace), one of an arc there is not
--given (arcPlaces, as order 84 for the leaks). The group of raiders (order 112) has a post of its own between the base
--and the line, or on a leak: tactic_guard.lua, military_intercept.lua. Order 90: who may pass is asked to TacticTM (MayGo, tactic_push.lua), by
--who chooses the place and last by MilitaryB before it gives the order (Gate).
--Order 88 (pandaro: they go and come back all together; waitPlace): on the way to the target a unit closer to it than the
--middle of the army by more than GATHER_REACH stops where it is till the middle is there too; not one in contact, nor
--one under a known enemy tower. After
--the push every unit has its place on the line at once, no gather point; while the middle of the army is beyond the line
--(the phase retreat) one farther back than it by more than LINE_MOVE, along the way of the line, goes only across till
--the middle is there too; not one a known enemy may fire at (the reviewer).
--Order 88 (pandaro: a line that goes back, not a heap of units; out of the range of the enemies, not on the towers), in
--place of the steps of order 68: back, the points of its section all go back by the same depth, along the way of the
--line, just out of the range of every known mobile enemy of the ground (backPoints, looked at at every turn; with none
--that reaches them, on the line), a point never past the height of the middle of our base. Nobody is called: its units
--keep their places and fire at who comes in their range. The commander makes an LLT at the line once a retreat
--(CommanderTM:stepTower). A line hold every 30 seconds (holdLine).
--The places of the army on the line: on the cells, on the side of the enemy, across the way to the enemy, a unit
--every LINE_SPACING (order 59: on the point, no step ahead); a line with one point (the gather, the push, who waits, the
--block) in rows, two or more, as wide as the median range on the ground of its units, the shortest in front (rowsOrder,
--RowShape); a place under the fire of
--a known enemy tower steps back
--(clearOfTowers), but in a push (order 95: under the towers it has to destroy it stays, underTowers); a MOVE to its place, given again only once the place moved more than LINE_MOVE. The enemy: the
--closest blob of the ground if it is closer than the closest base of an enemy team, else that base (EnemyAM:Side).
--A blob of the ground within the reach of a contact of one of its units, or that comes toward a cell of the section
--(the post, for the other lines; arriving): the line fights (order 56, lineFight). At every turn the targets are the
--blobs in contact now, the closest to the line first: all the units go to it (order 102), who may not to the next; a
--unit with a place at none keeps the one in the line. The called FIGHT to a place on an
--arc around their target, on our side, for the army that is out the side where its middle is (arcPlaces); an order is
--given again only to a unit whose place moved more than LINE_MOVE. Order 95 (pandaro): the ones of the army on the line
--go beyond it, up to their arc, on who hits a
--building or a builder of ours (TacticTM:MayCallOut); else, and once the
--target is no more so, they take their place in the line. Order 103: the army on the line answers an attack only if it
--wins there, and leaves it if it loses (TacticTM:Answers, armyFight): else all keep their places. Order 84 (pandaro: on a leak no FIGHT, never past our line):
--the ones on a leak MOVE (the ones that hunt it are not called, order 107), and a place of their arc beyond our line is not given: the unit is called no more, and takes
--its place; order 88: of every line but the army that pushes. The first turn with none in contact nor coming, and no called
--unit on its way to a place with an enemy near (lineHeld), the fight is over and the units go back to their places.
--Order 43: only a blob in the lane of the team (TacticTM:InLane) or, order 88, across in its section of the line
--(InPart); a blob of the fight out of both ends it at once (out); the army that is out sees every one (order 104). The black
--box has a line linefight at the end of every fight of a line (post: the spot while the army pushes, its cell without
--one), a line spread every 30 seconds, a line linetarget when the target of a line in a fight changes, with why it left
--the one before (aimLine)

--TEMPORARY: the numbers of the lines
local LINE_SPACING = 60 --@tune 40 120 elmos between two units of a line
local ARC_RANGE = 0.8 --@tune 0.6 1 of the shortest range of the called: the radius of their arc (arcPlaces)
local LINE_MOVE = 150 --@tune 50 350 elmos a place moves, or a unit is away from it, before its MOVE is given again
MilitaryTM.LINE_MOVE = LINE_MOVE --the repair of the push too (PushRepair)
MilitaryTM.LINE_SPACING = LINE_SPACING --the step back too (stepBack, order 61)
local GATHER_REACH = 600 --@tune 300 1200 elmos from the middle of the army within which a unit is there (orders 42, 139)
MilitaryTM.GATHER_REACH = GATHER_REACH --who is near a unit beyond the line (military_over.lua)

local FRONT_KEY, BUILDING_KEY = Toolbox.FRONT_KEY, Toolbox.BUILDING_KEY
local JOIN_KEY, GUARD_KEY, BLOCK_KEY = Toolbox.JOIN_KEY, Toolbox.GUARD_KEY, Toolbox.BLOCK_KEY
local STEP_OUT = 100 --elmos past the range of the enemies where the line back stands (order 68, order 88)
local SPREAD_FRAMES = 900 --a line spread and a line hold every 30 seconds (orders 42, 88)

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local NO_BUILDERS = {} --the builders of a team without BuildersTM (pushRepairers)
local mathSqrt = math.sqrt
local mathMax = math.max
local mathMin = math.min
local mathFloor = math.floor
local mathCeil = math.ceil
local mathExp = math.exp
local HUGE = math.huge
local PI = math.pi

local function byLineKey(a, b) --along the line, the first cell first, or from the front row to the last (linePlaces)
	if a.lineKey ~= b.lineKey then
		return a.lineKey < b.lineKey
	end
	return a.id < b.id --the same order at every turn
end

--the lineKey of the units of a line from the place first to last: how far along the way its place in the row is, else
--where it is (linePlaces)
local function keysAlong(MEMBERS, first, last, wayX, wayZ)
	for n = first, last do
		local behaviour = MEMBERS[n]
		local x, z = behaviour.rowX, behaviour.rowZ
		if not (behaviour.lineX and x) then
			x, z = behaviour:Position()
		end
		behaviour.lineKey = x and x * wayX + z * wayZ or HUGE
	end
end

local function sortPart(MEMBERS, first, last) --by lineKey, from the place first to last: almost in order already
	for n = first + 1, last do
		local behaviour, place = MEMBERS[n], n
		while place > first and byLineKey(behaviour, MEMBERS[place - 1]) do
			MEMBERS[place] = MEMBERS[place - 1]
			place = place - 1
		end
		MEMBERS[place] = behaviour
	end
end

function MilitaryTM:initEscort()
	self.POSTS = {} ---@type integer[] the keys of the posts this turn, in order: GUARD_KEY, FRONT_KEY (and BLOCK_KEY, JOIN_KEY), or BUILDING_KEY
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

--the posts of the turn (POSTS): with a line, the group of raiders (order 112), then the army: at the goal of
--the push if it is still one (pushKeep), else at the front; while it pushes or gathers, the
--post of the block that goes to the army, if any, at the middle of the army, and the one
--of who waits on the line (order 88: last, the new units go there; at the front too, but not at the place won: HomeLine); without a line, our building
--closest to the enemy
function MilitaryTM:makePosts()
	local tactictm, count = self.ai.tactictm, 0
	local _, _, fronts = tactictm:Line()
	if fronts > 0 then
		local T = tactictm:pushKeep()
		if tactictm.guardX then --where TacticTM stands it (guardLook)
			count = self:addPost(count, GUARD_KEY, tactictm.guardX, tactictm.guardZ)
		end
		local x, z = tactictm:ClosestFront(tactictm.enemyX, tactictm.enemyZ)
		if T then
			count = self:addPost(count, FRONT_KEY, tactictm:pushPoint(T))
		else
			count = self:addPost(count, FRONT_KEY, x, z)
		end
		local ARMY = T and tactictm.BLOCK and self.LINES[FRONT_KEY]
		if ARMY then
			count = self:addPost(count, BLOCK_KEY, ARMY.x, ARMY.z)
		end
		if T or tactictm.phase == "gather" then
			count = self:addPost(count, JOIN_KEY, tactictm:ClosestHome(tactictm.enemyX, tactictm.enemyZ))
		end
	else
		local x, z = self:frontBuilding()
		if x then
			count = self:addPost(count, BUILDING_KEY, x, z)
		end
	end
	Toolbox.ClearTail(self.POSTS, count)
	self.postCount = count
end

--at the start of the turn: the leaks (order 54) and the group of raiders, the posts, and the units that keep theirs
--(it is still a post)
function MilitaryTM:lookPosts(frame)
	local ORDER, POSTS = self.POST_ORDER, self.POSTS
	for key in pairs(ORDER) do
		ORDER[key] = nil
	end
	self.ai.tactictm:leakLook(frame)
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

--our building closest to the enemy (its base closest to ours, EnemyAM:ClosestBase): its x, z, nil if none
function MilitaryTM:frontBuilding()
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	local enemyX, enemyZ = nil, nil ---@type number?, number?
	if baseX then
		enemyX, enemyZ = self.ai.enemyam:ClosestBase(baseX, baseZ)
	end
	if not enemyX then
		return nil
	end
	local bestX, bestZ, closest = nil, nil, math.huge ---@type number?, number?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "BUILDING")) do
		if CARD.x then
			local distance = Toolbox.DistanceSquared(CARD.x, CARD.z, enemyX, enemyZ)
			if distance < closest then
				bestX, bestZ, closest = CARD.x, CARD.z, distance
			end
		end
	end
	return bestX, bestZ
end

--the post of a unit: of the group of raiders its own, if there is a line; else the one it has, if lookPosts kept
--it, else the last, the front post (a spot only with the push), if it reaches it; nil if none
function MilitaryTM:postOf(behaviour)
	if behaviour.guard and self.POST_ORDER[GUARD_KEY] then
		return GUARD_KEY
	end
	local key = behaviour.post
	if key and self.POST_ORDER[key] then
		return key
	end
	local post = self.POSTS[self.postCount]
	local x, z = behaviour:Position()
	if post and x and self.ai.mapgm:Reachable(behaviour.UNIT.mtype, x, z, self.POST_X[post], self.POST_Z[post]) then
		return post
	end
end

--where a unit is, for the line fallen: scout, support; with no post forming (in a squad) or none; at its post
--building, join (it waits on the line), reinforce (of the block that goes to the army),
--guard (of the group of raiders, that waits) or leak; of the army its state (TacticTM:State), and on the line way (from the
--lab, never in line yet)
function MilitaryTM:placeOf(behaviour)
	local post, tactictm = behaviour.post, self.ai.tactictm
	if behaviour.isScout then
		return "scout"
	elseif behaviour.support then
		return "support"
	elseif not post then
		return behaviour.squad and "forming" or "none"
	elseif tactictm:GuardWaits(post) then
		return "guard"
	elseif post == BLOCK_KEY then
		return "reinforce"
	elseif post ~= FRONT_KEY then
		return post == BUILDING_KEY and "building" or post == JOIN_KEY and "join" or "leak"
	elseif not behaviour.inLine and not tactictm.behind and not tactictm:Out() then
		return "way"
	end
	return tactictm:State()
end

--the unit goes to its post (postOf); true if it has one
function MilitaryTM:lineUnit(behaviour)
	local post = self:postOf(behaviour)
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

--the counts of a phase of the army: the metal of the damage it took and gave (UnitDamaged; the exchange of
--TacticTM:readAt), the metal lost and killed (LineDead, LineKill), the turns in a fight
function MilitaryTM.NewCounts()
	return { hurt = 0, dealt = 0, lost = 0, killed = 0, fights = 0 }
end

function MilitaryTM.ClearCounts(COUNTS) --a phase starts (TacticTM:newPhase)
	for name in pairs(COUNTS) do
		COUNTS[name] = 0
	end
end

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
		SEEN = {}, --blob ID -> true: the targets it had in this fight
		--blob ID -> the attacks that the army on the line answers in this fight: true, or out beyond the line too
		--(TacticTM:Answers, MayCallOut)
		ANSWERED = {},
		orderFrame = 0, --its last orders
		gap = 0, --the most frames without orders with a contact
		held = 0, --the turns with no contact that a unit on its way kept in the fight (lineHeld), the black box
		called = 0, --the most units called
		asked = 0, --the black box, summed over the turns of the fight: the units chosen for a target (arcPlaces), and
		refusedLine = 0, --the ones with a place beyond the line, and nobody there to go out for (TacticTM:MayCallOut)
		refusedFar = 0, --farther from the target of the push than the army
		refusedStep = 0, --that step back, and keep the order they have
		refusedBack = 0, --of the army back, that calls nobody
		refusedWeak = 0, --of the army on the line, that does not answer the attack (TacticTM:Answers)
		refusedTower = 0, --beyond the line, on who hits our things, the place under an enemy tower
		out = 0, --the ones with a place beyond the line, given
		blobMetal = 0,
		fightFrame = 0,
		units = 0, --at the start of the fight
		fallen = 0, --its units dead in the fight
		AIM = nil, --its target of the turn before, the black box only (lineAim)
		killed = 0, --metal, the black box only
		lost = 0, --metal, the black box only
		range = 0, --the longest range of its units
		deepX = 0, --from the row where the middle unit stands to the point (linePlaces, with one point)
		deepZ = 0,
		force = 0, --metal of its units, for Estimate (a line is a squad for it: MEMBERS, UNIT, force, hitRange)
		UNIT = nil, --the UNIT of the squad of its first unit (its layer)
		hitRange = 0, --for Circle: a line keeps no hit
		holdFrame = 0, --its last line push arrive or hold
		lostAll = 0, --metal of its units dead, fight or not (the black box)
		killedAll = 0, --metal of the enemies killed in its fights, by the raiders always (the black box, order 53)
		PHASE = MilitaryTM.NewCounts(), --since the phase of the army started (TacticTM:newPhase)
	}
end

--the unit in the line of its post, if it is one (turnLines); UNIT: the one of its squad
function MilitaryTM:lineAdd(behaviour, UNIT, turn)
	local anchor = behaviour.post
	if anchor and self.POST_ORDER[anchor] then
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
			tactictm:LeakLineGone(LINE)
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
		reach = mathMax(reach, MilitaryTM.ArmyRange(UNIT), UNIT.sightDistance or 0)
		range = mathMax(range, MilitaryTM.ArmyRange(UNIT))
	end
	if placed == 0 then
		return false
	end
	LINE.x, LINE.z, LINE.reach, LINE.range = sumX / placed, sumZ / placed, reach, range
	return true
end

--the blob is one of ours for a line: in the lane of the team (order 43), or across in its section of the line (order 88,
--the reviewer: TacticTM:InPart); every one for the army that is out (order 104, pandaro: the lane does not count for it)
function MilitaryTM:lineOurs(LINE, BLOB)
	local tactictm, POS = self.ai.tactictm, BLOB.POS
	return LINE.anchor == FRONT_KEY and tactictm:Out() or tactictm:InLane(POS.x, POS.z) or tactictm:InPart(POS.x, POS.z)
end

--a blob of the ground in contact with the line or that comes toward it, the closest to its middle, nil if none (order
--42); all of them in LINE_TARGETS, the closest first, lineTargetCount of them (order 56): in contact with one of its units (within the reach of the line, its radius too), or it comes toward (arriving) a
--cell of the section (the army on the line; back, a point of the line back) or the post (the others, the army pushing).
--In a fight a called unit keeps the contact with a target of that fight up to its own range: the place of an artillery,
--whose range is not in the reach of the line, is out of that reach, and once there it would go back to the line
function MilitaryTM:lineEnemy(LINE)
	local tactictm = self.ai.tactictm
	local x, z, reach, MEMBERS = LINE.x, LINE.z, LINE.reach, LINE.MEMBERS
	local XS, ZS, points = tactictm:Line()
	if LINE.anchor == FRONT_KEY and tactictm.behind then
		XS, ZS, points = self:backPoints()
	elseif LINE.anchor ~= FRONT_KEY or tactictm:Out() then
		XS, ZS, points = self.ONE_X, self.ONE_Z, 1
		XS[1], ZS[1] = self.POST_X[LINE.anchor], self.POST_Z[LINE.anchor]
	end
	local TARGETS, DISTANCES, count = self.LINE_TARGETS, self.LINE_DISTANCES, 0
	for _, BLOB in ipairs(self.ai.enemyam:Blobs("G")) do
		local found = false
		local lane = self:lineOurs(LINE, BLOB) --out of the lane: not ours (order 43)
		local fought = LINE.fighting and LINE.SEEN[BLOB.id]
		for n = 1, lane and LINE.count or 0 do
			local behaviour = MEMBERS[n]
			local unitX = behaviour.lineAtX
			local mine = fought and behaviour.called == LINE.fightId
			local far = mine and mathMax(reach, behaviour.UNIT.maxRange or 0) or reach
			if unitX and ControlAM.InFight(BLOB, unitX, behaviour.lineAtZ, far) then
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

--the black box alone (order 144, pandaro: the spy on the exchange of order 143): the enemy of the line, of the targets of
--now (LINE_TARGETS): with none of the ones it had among them it is another one, and the metal of the dead starts again;
--with no target it stays. FOES, foeKilled and foeLost are there from its first call only
function MilitaryTM:lineFoes(LINE)
	LINE.FOES, LINE.foeKilled, LINE.foeLost = LINE.FOES or {}, LINE.foeKilled or 0, LINE.foeLost or 0
	local FOES, TARGETS, count = LINE.FOES, self.LINE_TARGETS, self.lineTargetCount
	local same = count == 0 or next(FOES) == nil
	for t = 1, count do
		same = same or FOES[TARGETS[t].id] ~= nil
	end
	if not same then
		LINE.foeKilled, LINE.foeLost = 0, 0
		for id in pairs(FOES) do
			FOES[id] = nil
		end
	end
	for t = 1, count do
		FOES[TARGETS[t].id] = true
	end
end

--a unit called to this fight is still on its way to its place there, and an enemy is near that place, within the reach
--of the line or its own range (the contact of lineEnemy): one that stopped before the contact does not end the fight
--with the units half way
function MilitaryTM:lineHeld(LINE)
	local BLOBS, MEMBERS = self.ai.enemyam:Blobs("G"), LINE.MEMBERS
	for n = 1, LINE.count do
		local behaviour = MEMBERS[n]
		local x, z = behaviour.fightX, behaviour.fightZ
		if x and behaviour.called == LINE.fightId and spGetUnitCurrentCommand(behaviour.id) then
			local reach = mathMax(LINE.reach, behaviour.UNIT.maxRange or 0)
			for k = 1, #BLOBS do
				if ControlAM.InFight(BLOBS[k], x, z, reach) and self:lineOurs(LINE, BLOBS[k]) then
					return true
				end
			end
		end
	end
	return false
end

--the line fights (lineFight at every turn with a target; it ends at the first turn without, and its units go back to
--their places, but while one of them is on its way to an enemy: lineHeld, with no new order nor target; at once when
--its last target left the lane), or starts to fight a blob in contact or that comes, or keeps its places. The group of
--raiders that hunts a leak (TacticTM:LeakPrey: each goes to it on its own, huntPlaces) or waits (GuardWaits: it goes only
--to who passes the line) has its places and no fight; one with the leak lost fights
function MilitaryTM:turnLine(LINE, frame)
	local tactictm = self.ai.tactictm
	if not self:lineCentre(LINE) then
		return
	end
	if tactictm:LeakPrey(LINE.anchor) or tactictm:GuardWaits(LINE.anchor) then
		if LINE.fighting then
			self:endLineFight(LINE, "hunt", frame)
		end
		self:linePlaces(LINE, frame)
		return
	end
	if LINE.anchor == FRONT_KEY then
		tactictm:armyReturns(LINE, frame)
	end
	self:linePush(LINE, frame)
	self:lineSpread(LINE, frame)
	local BLOB = self:lineEnemy(LINE)
	if DebugGM.BLACKBOX and LINE.anchor == FRONT_KEY then
		self:lineFoes(LINE)
	end
	if tactictm:armyFight(LINE, frame) then
		return
	end
	if LINE.fighting then
		if BLOB then
			LINE.blob = BLOB.id
			LINE.gap = mathMax(LINE.gap, frame - LINE.orderFrame)
			self:lineFight(LINE, frame)
			self:lineFar(LINE)
			return
		end
		local FOUGHT = self.ai.enemyam:BlobByID(LINE.blob)
		local out = FOUGHT ~= nil and not self:lineOurs(LINE, FOUGHT) --out of the lane (order 43)
		if not out and self:lineHeld(LINE) then
			LINE.held = LINE.held + 1
			self:lineFar(LINE)
			return
		end
		self:endLineFight(LINE, out and "out" or FOUGHT and "over" or "gone", frame)
		self:linePlaces(LINE, frame)
		return
	end
	if BLOB then
		self.fightSerial = self.fightSerial + 1
		LINE.fighting, LINE.blob, LINE.blobMetal, LINE.fightFrame = true, BLOB.id, BLOB.metal, frame
		LINE.units, LINE.killed, LINE.lost, LINE.fallen, LINE.held = LINE.count, 0, 0, 0, 0
		LINE.far, LINE.fightId, LINE.orders, LINE.targets, LINE.gap, LINE.called = 0, self.fightSerial, 0, 0, 0, 0
		LINE.asked, LINE.refusedLine, LINE.refusedFar, LINE.refusedStep, LINE.refusedBack = 0, 0, 0, 0, 0
		LINE.refusedWeak, LINE.refusedTower, LINE.out = 0, 0, 0
		LINE.orderFrame = frame
		tactictm:forecastFight(LINE, BLOB, frame)
		for id in pairs(LINE.SEEN) do
			LINE.SEEN[id], LINE.ANSWERED[id] = nil, nil
		end
		self:lineFight(LINE, frame)
		self:lineFar(LINE)
		return
	end
	self:linePlaces(LINE, frame)
end

local function byFightKey(a, b) --by the radius, then by the angle (arcPlaces)
	return a.fightKey < b.fightKey
end

--the units for the targets of the line (LINE_TARGETS, the closest first; order 56, pandaro: the line turns toward who
--attacks it). For each target that it answers (TacticTM:Answers, order 103: of the army on the line) all the units with
--no place yet (order 102, pandaro: all go), so all to the closest, and to the next ones who may not go to the ones
--before: to arcPlaces. A unit called before and given no place now is back in its place (linePlaces). The army back calls nobody (order 88, the reviewer): all keep their places; nor the
--block on its way to the army
function MilitaryTM:lineFight(LINE, frame)
	local TARGETS, MEMBERS = self.LINE_TARGETS, LINE.MEMBERS
	local pass, ordered, called = self.fightPass + 1, 0, 0
	self.fightPass = pass
	local back, block = LINE.anchor == FRONT_KEY and self.ai.tactictm.behind, LINE.anchor == BLOCK_KEY
	if DebugGM.BLACKBOX then
		self:lineAim(LINE)
	end
	for t = 1, (back or block) and 0 or self.lineTargetCount do
		ordered = ordered + self:fightTarget(LINE, TARGETS[t], pass)
	end
	for n = 1, LINE.count do --given no place: called no more
		local behaviour = MEMBERS[n]
		if behaviour.placePass ~= pass then
			behaviour.called, behaviour.fightX, behaviour.outX = nil, nil, nil
		end
	end
	if back and self.lineTargetCount > 0 and DebugGM.BLACKBOX then
		LINE.refusedBack = (LINE.refusedBack or 0) + LINE.count
	end
	if DebugGM.BLACKBOX then
		self:aimLine(LINE, back and "back" or block and "block" or nil, frame)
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
	local free, tactictm = 0, self.ai.tactictm
	for n = 1, LINE.count do
		local behaviour = MEMBERS[n]
		if behaviour.placePass ~= pass then
			free = free + 1
			FREE[free] = behaviour
		end
	end
	Toolbox.ClearTail(FREE, free)
	if free == 0 then
		return 0
	end
	if DebugGM.BLACKBOX and LINE.AIM.id == BLOB.id then
		LINE.AIM.free = free
	end
	if not LINE.SEEN[BLOB.id] then
		LINE.targets, LINE.SEEN[BLOB.id] = LINE.targets + 1, true
	end
	if LINE.anchor == FRONT_KEY and not tactictm:Out() and not tactictm:Answers(LINE, BLOB) then
		LINE.refusedWeak = (LINE.refusedWeak or 0) + (DebugGM.BLACKBOX and free or 0)
		if DebugGM.BLACKBOX and LINE.AIM.id == BLOB.id then
			LINE.AIM.why = "refusedWeak"
		end
		return 0
	end
	local ordered = self:arcPlaces(LINE, BLOB, tactictm:MayCallOut(LINE, BLOB))
	if DebugGM.BLACKBOX then
		self:aimTook(LINE, BLOB, pass)
	end
	return ordered
end

-- the target of a line in a fight, turn by turn: the black box only

local AIM_WHY = { refusedWeak = "weak", refusedLine = "line", refusedFar = "far", refusedTower = "tower" }

--LINE.AIM at the start of a pass of lineFight. id, x, z: the target of the turn before and where it was, id 0 if none
--took the units, nil at the first turn of a fight; IDS, idCount, HAD: its units (TacticTM:leakMark); free: the units
--offered to it in this pass; why: what refused it, a count of the line linefight; NEXT: the target of this pass, that
--gave a place to the most units, units of them
function MilitaryTM:lineAim(LINE)
	local AIM = LINE.AIM
	if not AIM then
		AIM = { x = 0, z = 0, IDS = {}, idCount = 0, HAD = {} }
		LINE.AIM = AIM
	end
	AIM.why, AIM.NEXT, AIM.units, AIM.free = nil, nil, 0, 0
end

function MilitaryTM:aimTook(LINE, BLOB, pass) --the units that were free for BLOB (FIGHT_UNITS) and have a place there
	local AIM, FREE, took = LINE.AIM, self.FIGHT_UNITS, 0
	for n = 1, #FREE do
		took = took + (FREE[n].placePass == pass and 1 or 0)
	end
	if took > AIM.units then
		AIM.NEXT, AIM.units = BLOB, took
	end
end

--why the target of the turn before is not the one of this pass: none (there was none); dead (all its units), gone (no
--blob has its name: made again under another one, joined to another, lost); nobody: back (the army back calls nobody)
--or block (on its way to the army); of the blobs of the line (LINE_TARGETS) farther (only that: a closer one took
--as many units as were left for it, or more) or refused, weak (the count of the forces, TacticTM:Answers), line (the
--place beyond the line, TacticTM:MayCallOut), far (in a push, too far from its target) or tower (the place under an
--enemy tower); of the others lane (out of our lane and section) or away (not in contact, and it does not come toward
--the line)
function MilitaryTM:aimWhy(LINE, BLOB, nobody)
	local AIM, TARGETS, closer = LINE.AIM, self.LINE_TARGETS, false
	if AIM.id == 0 then
		return "none"
	elseif not BLOB then
		return self.ai.tactictm:leakKilled(AIM) and "dead" or "gone"
	elseif nobody then
		return nobody
	end
	for t = 1, self.lineTargetCount do
		if TARGETS[t] == BLOB then
			return closer and AIM.free <= AIM.units and "farther" or AIM_WHY[AIM.why]
		end
		closer = closer or TARGETS[t] == AIM.NEXT
	end
	return self:lineOurs(LINE, BLOB) and "away" or "lane"
end

--"[SGO bb] <frame> <team> linetarget post=0 from=12 to=15 why=weak units=12 of=14 hits=0 army=line fromX=600 fromZ=800
--toX=900 toZ=700": the target of the line in this turn of a fight is not the one of the turn before: the blob before and
--the one of this turn (0: none takes them, they go back to their places), why (aimWhy), how many units have a place at the new one,
--of how many; if the one before hits a building or a builder of ours (with why=line it may, and the army does not win
--there to go out), the state of the army; where the one before is, or was last, and where the new one is. Nothing at
--the first turn of a fight, nor at its end (the line linefight)
function MilitaryTM:aimLine(LINE, nobody, frame)
	local AIM, tactictm, enemyam = LINE.AIM, self.ai.tactictm, self.ai.enemyam
	local NEXT = AIM.NEXT
	local id, x, z = NEXT and NEXT.id or 0, NEXT and NEXT.POS.x or 0, NEXT and NEXT.POS.z or 0
	if AIM.id and AIM.id ~= id then
		local BLOB = enemyam:BlobByID(AIM.id)
		local text = "post=%d from=%d to=%d why=%s units=%d of=%d hits=%d army=%s fromX=%d fromZ=%d toX=%d toZ=%d"
		local why, hits = self:aimWhy(LINE, BLOB, nobody), BLOB and enemyam:HitsOurs(BLOB) and 1 or 0
		local fromX, fromZ = BLOB and BLOB.POS.x or AIM.x, BLOB and BLOB.POS.z or AIM.z
		local units, count, army = AIM.units, LINE.count, tactictm:State()
		local line = string.format(text, LINE.anchor, AIM.id, id, why, units, count, hits, army, fromX, fromZ, x, z)
		DebugGM.BB(frame, self.teamId, "linetarget", line)
	end
	AIM.id, AIM.x, AIM.z, AIM.NEXT = id, x, z, nil --the blobs are used again
	if NEXT then
		tactictm:leakMark(AIM, NEXT)
	end
end

--the places of the units of FIGHT_UNITS (order 56): on an arc around the target, on
--our side (centred on the way from the target to the point of the line closest to it: linePoints; for the army that is
--out to the middle of its units, its one point is the goal and may be past the target), at ARC_RANGE of the
--range of the unit, a unit every LINE_SPACING, at most a half circle; a full arc goes on one LINE_SPACING farther.
--Different ranges make different arcs. The units of an arc in the order of their angle around the target, so they do
--not cross. A FIGHT only to a unit not called yet, or whose place moved more than LINE_MOVE; how many. A place where the
--unit may not go (TacticTM:MayGo, order 90) is not given: it is called no more, and takes its place in the line; with
--out (TacticTM:MayCallOut) beyond the line it is, but under an enemy tower
function MilitaryTM:arcPlaces(LINE, BLOB, out)
	local FREE = self.FIGHT_UNITS
	local take = #FREE
	local targetX, targetZ = BLOB.POS.x, BLOB.POS.z
	local leak, tactictm = LINE.anchor == GUARD_KEY, self.ai.tactictm --on a leak (order 84)
	local pushing = LINE.anchor == FRONT_KEY and tactictm:Out()
	local XS, ZS, points = self:linePoints(LINE)
	local pointX, pointZ, closest = LINE.x, LINE.z, HUGE
	for k = 1, pushing and 0 or points do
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
	table.sort(FREE, byFightKey)
	local ordered, first, radius, far = 0, 1, 0, LINE_MOVE * LINE_MOVE
	local frame = spGetGameFrame()
	--the black box: in the push the target is what refuses a place (TacticTM:MayGo), with out only a tower
	local refused = pushing and "refusedFar" or out and "refusedTower" or "refusedLine"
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
			local stepping = self:Steps(behaviour, frame)
			local moved = new or Toolbox.DistanceSquared(x, z, behaviour.fightX, behaviour.fightZ) > far
			local _, _, may = tactictm:MayGo(behaviour, x, z, LINE, BLOB)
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
					if LINE.AIM.id == BLOB.id then
						LINE.AIM.why = refused
					end
				end
			elseif unitX and not stepping and moved then
				local command = leak and CMD.MOVE or CMD.FIGHT
				local timeout = behaviour:TimeoutTo(unitX, unitZ, x, z)
				behaviour.outX, behaviour.outZ = over and x or nil, over and z or nil --before the gate looks
				behaviour:Order(command, x, z, timeout, leak and "leak" or "fight")
				behaviour.called, behaviour.fightX, behaviour.fightZ = LINE.fightId, x, z
				behaviour.stepUntil = 0
				behaviour.lineX, behaviour.waitX = nil, nil --back to its place after the fight, or it waits where it is then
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

--the most advanced builder of ours (order 50): of the builders of the team, the commander too, not fled, in our lane and
--out of the base, the closest to the enemy (EnemyAM:ClosestBase); x, z, its buildpower and ID; nil if none
function MilitaryTM:advancedBuilder()
	local builderstm, tactictm = self.ai.builderstm, self.ai.tactictm
	local bestX, bestZ, best, least = nil, nil, nil, HUGE ---@type number?, number?, table?, number
	for _, builder in ipairs(builderstm.LIST) do
		local x, _, z = nil, nil, nil
		if not self.ai.alliesam:Fled(builder.id) then
			x, _, z = spGetUnitPosition(builder.id)
		end
		if x and tactictm:InLane(x, z) and not self.ai.alliesam:InBase(self.teamId, x, z) then
			local _, _, toEnemy = self.ai.enemyam:ClosestBase(x, z)
			local distance = toEnemy or HUGE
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
--longest of the line, but the artillery. In LINE_W summed along the line; the sum of all of them. With front, the numbers of
--the line spread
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
--the ground (EnemyAM:TowersAt); the middle of the base at most (order 50, pandaro)
function MilitaryTM:clearOfTowers(x, z)
	local grid, enemyam = self.ai.gridgm, self.ai.enemyam
	if enemyam:TowersAt(x, z) <= 0 then
		return x, z
	end
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId) --only here: it goes through our buildings (order 61)
	if not baseX then
		return x, z
	end
	local length = mathSqrt(Toolbox.DistanceSquared(x, z, baseX, baseZ))
	for step = 1, mathFloor(length / grid.gridSize) do
		local pointX = x + (baseX - x) * step * grid.gridSize / length
		local pointZ = z + (baseZ - z) * step * grid.gridSize / length
		if grid:RawPosToIndex(pointX, pointZ) and enemyam:TowersAt(pointX, pointZ) <= 0 then --never out of the map
			return pointX, pointZ
		end
	end
	return baseX, baseZ
end

--a known enemy may fire at a unit of the ground at x, z: a tower (TowersAt) or a mobile one (EnemyAM:MobileMayFire)
function MilitaryTM:underFire(x, z)
	local enemyam = self.ai.enemyam
	return enemyam:TowersAt(x, z) > 0 or enemyam:MobileMayFire(x, z)
end

--the points of the army back (order 88, pandaro): the cells of its section, all moved back toward us along the way of
--the line, by STEP_OUT more than where no enemy fires at them (EnemyAM:BackDepth), so the line keeps its form; on the
--line if none does; a point never past the height of the middle of our base (the reviewer). In BACK_X, BACK_Z; how many. Once a frame
function MilitaryTM:backPoints()
	local BACK_X, BACK_Z, frame = self.BACK_X, self.BACK_Z, spGetGameFrame()
	if self.backFrame == frame then
		return BACK_X, BACK_Z, #BACK_X
	end
	self.backFrame = frame
	local buildingstm, tactictm = self.ai.buildingstm, self.ai.tactictm
	local XS, ZS, cells = tactictm:Line()
	local wayX, wayZ = tactictm.wayX, tactictm.wayZ
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	local depth = self.ai.enemyam:BackDepth(XS, ZS, cells, wayX, wayZ)
	self.depth = depth > 0 and depth + STEP_OUT or 0
	for k = 1, cells do
		depth = self.depth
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
--army back (order 88), else its one point: the post (the goal of the push), its median point at the start of the gather while it gathers;
--XS, ZS, how many
function MilitaryTM:linePoints(LINE)
	local tactictm = self.ai.tactictm
	local ONE_X, ONE_Z = self.ONE_X, self.ONE_Z
	if LINE.anchor == FRONT_KEY and tactictm.behind then
		return self:backPoints()
	elseif LINE.anchor == FRONT_KEY and not tactictm:Out() then
		if tactictm.phase == "gather" then
			ONE_X[1], ONE_Z[1] = tactictm.gatherX, tactictm.gatherZ
			return ONE_X, ONE_Z, 1
		end
		local XS, ZS, cells = tactictm:Line()
		if cells > 0 then
			return XS, ZS, cells
		end
	end
	local x = self.POST_X[LINE.anchor]
	ONE_X[1], ONE_Z[1] = x, self.POST_Z[LINE.anchor]
	return ONE_X, ONE_Z, x and 1 or 0
end

--the target of the push while a known enemy tower covers it, for the army and the block that goes to it (LINE), nil if
--not: the army is there to destroy that
--tower, and stays under its fire, places and units (linePlaces, stepBack). The estimate decides if it leaves (pushKeep). Nil
--too while it stands out of their fire (order 144, pandaro: tactic_cover.lua)
function MilitaryTM:underTowers(LINE)
	local tactictm = self.ai.tactictm
	local T = Toolbox.GoesOut(LINE.anchor) and tactictm:Out() and not tactictm.stands and tactictm.PUSH or nil
	return T and self.ai.enemyam:TowersAt(T.x, T.z) > 0 and T or nil
end

local MEDIAN = {} ---@type number[] the numbers of a median, used again

local function medianOf(count) --of the first count of MEDIAN, the lower of the two in the middle; nil if none
	Toolbox.ClearTail(MEDIAN, count)
	table.sort(MEDIAN)
	return MEDIAN[mathFloor((count + 1) / 2)]
end

--the range on the ground of a unit in the rows: 0 if it does not fire at the ground, or from behind (an artillery)
local function rowRange(UNIT)
	return UNIT.artillery and 0 or UNIT.RANGE.G
end

--the most units of a row of a line with one point: as many as stand within the median rowRange of the ones that have it
--(two rows with none: no range to keep), at most half of them; and how far from the point the rows of its first units go
function MilitaryTM.RowShape(LINE, units)
	local fires = 0
	for n = 1, LINE.count do
		local ground = rowRange(LINE.MEMBERS[n].UNIT)
		if ground > 0 then
			fires = fires + 1
			MEDIAN[fires] = ground
		end
	end
	local half, range = mathMax(1, mathCeil(LINE.count / 2)), medianOf(fires)
	local most = range and mathMin(mathFloor(range / LINE_SPACING) + 1, half) or half
	local wide, deep = (most - 1) / 2, mathCeil(units / most) - 1
	return most, mathSqrt(wide * wide + deep * deep) * LINE_SPACING
end

--from the front row to the last: the shortest range on the ground first, who has none and the artillery last
local function rowsOrder(MEMBERS, count)
	for n = 1, count do
		local ground = rowRange(MEMBERS[n].UNIT)
		MEMBERS[n].lineKey = ground > 0 and ground or HUGE
	end
	table.sort(MEMBERS, byLineKey)
end

--every unit of the line to its place (order 42; order 50, pandaro): the units in order along the line (from the first
--point of linePoints to the last: lineKey; by their place in the row, else where they are), and the ones of a point
--along its row, so they do not cross and keep their order, also when the enemy is on the other side; the metal of the line follows the weights of the points (lineWeights): a unit goes to the point where the half
--of its metal falls (weightPoint). The place: on its point (order 59, pandaro), the units of a point across the way to
--the enemy (EnemyAM:Side), a unit every LINE_SPACING; the units of a line with one point in rows (rowsOrder, RowShape),
--the first on the point, each other one LINE_SPACING farther back from the enemy; on a leak whose group is lost with
--no way at all (the enemy is on the point) all on the point, no row; who hunts a leak has a place of its own
--(huntPlaces), and so the group of raiders that waits (guardPlaces); every place out of the
--fire of the enemy towers (clearOfTowers,
--order 61: every place, not only the middle), but of the army that pushes: with a tower over its target they stay
--(underTowers), else one under fire is on the point of the target. A MOVE only to a unit whose place moved more than LINE_MOVE since its
--last one, or that is farther than LINE_MOVE from it once that order is over
function MilitaryTM:linePlaces(LINE, frame)
	local PREY = self.ai.tactictm:LeakPrey(LINE.anchor)
	if PREY then
		return self:huntPlaces(LINE, PREY, frame, true)
	elseif self.ai.tactictm:GuardWaits(LINE.anchor) then
		return self:guardPlaces(LINE, frame)
	end
	local XS, ZS, points = self:linePoints(LINE)
	local MEMBERS, count = LINE.MEMBERS, LINE.count
	if points == 0 or count == 0 then
		return
	end
	if points > 1 then
		keysAlong(MEMBERS, 1, count, XS[points] - XS[1], ZS[points] - ZS[1])
		table.sort(MEMBERS, byLineKey)
	end
	local range, metal = 0, 0
	for n = 1, count do
		range = mathMax(range, MilitaryTM.ArmyRange(MEMBERS[n].UNIT))
		metal = metal + (MEMBERS[n].UNIT.metalCost or 0)
	end
	local total = points
	if points > 1 then
		total = self:lineWeights(XS, ZS, points, range, LINE.anchor == FRONT_KEY)
	end
	local most, back = count, 0 --the most units of a row, how far behind the point it is
	if points == 1 then
		most = MilitaryTM.RowShape(LINE, count)
		rowsOrder(MEMBERS, count)
	end
	local pushing = Toolbox.GoesOut(LINE.anchor) and self.ai.tactictm:Out()
	local under = self:underTowers(LINE) ~= nil or self.ai.tactictm.stands --who stands has all its places out of their fire (standPoint)
	local leak = LINE.anchor == GUARD_KEY
	local first, before = 1, 0
	while first <= count do
		local after = before + (MEMBERS[first].UNIT.metalCost or 0)
		local point = points > 1 and self:weightPoint((before + after) / 2, metal, total, points) or 1
		local last = first
		while last < count and last - first + 1 < most do
			local upTo = after + (MEMBERS[last + 1].UNIT.metalCost or 0)
			if points > 1 and self:weightPoint((after + upTo) / 2, metal, total, points) ~= point then
				break
			end
			last, after = last + 1, upTo
		end
		local anchorX, anchorZ = XS[point], ZS[point]
		local enemyX, enemyZ = self.ai.enemyam:Side(anchorX, anchorZ)
		local dx, dz = (enemyX or anchorX) - anchorX, (enemyZ or anchorZ) - anchorZ
		local length = mathSqrt(dx * dx + dz * dz)
		if length > 0 then
			dx, dz = dx / length, dz / length
			if points == 1 and back == 0 then
				local deep = mathFloor((mathCeil(count / 2) - 1) / most) * LINE_SPACING
				LINE.deepX, LINE.deepZ = dx * deep, dz * deep
			end
			keysAlong(MEMBERS, first, last, -dz, dx)
			sortPart(MEMBERS, first, last)
		end
		if length > 0 or leak and enemyX then --on a leak with the enemy on the point: all there, dx and dz are 0
			for n = first, last do
				if not LINE.fighting or MEMBERS[n].called ~= LINE.fightId then --the called fight (order 56)
					local side = (n - (first + last) / 2) * LINE_SPACING
					local x, z = anchorX - dz * side - dx * back, anchorZ + dx * side - dz * back
					MEMBERS[n].rowX, MEMBERS[n].rowZ = x, z
					if not pushing then
						x, z = self:clearOfTowers(x, z)
					elseif not under and self.ai.enemyam:TowersAt(x, z) > 0 then --the target is out of their fire: there, not back toward the base
						x, z = anchorX, anchorZ
					end
					self:linePlace(MEMBERS[n], x, z, frame)
				end
			end
		end
		first, before = last + 1, after
		back = points == 1 and back + LINE_SPACING or 0
	end
end

--where a unit of the army, at unitX, unitZ, goes now for its place x, z (order 88, see the top): there, or, while it
--waits for the middle of the army (waitX, waitZ: where it stopped), where it stopped on the way to the target, at the
--height where it stopped on the way back
function MilitaryTM:waitPlace(behaviour, unitX, unitZ, x, z)
	local tactictm = self.ai.tactictm
	local LINE, T = self.LINES[FRONT_KEY], tactictm.PUSH
	local out = tactictm.phase == "advance" and T
	local wait, wayX, wayZ = false, tactictm.wayX, tactictm.wayZ
	if LINE and out then
		local ahead = Toolbox.Distance(LINE.x, LINE.z, T.x, T.z) - Toolbox.Distance(unitX, unitZ, T.x, T.z)
		local tower = self.ai.enemyam:TowersAt(unitX, unitZ) > 0 --under a tower it does not stand still
		wait = not tower and ahead > (behaviour.waitX and 0 or GATHER_REACH)
		for _, BLOB in ipairs(wait and self.ai.enemyam:Blobs("G") or NO_BUILDERS) do
			wait = wait and not ControlAM.InFight(BLOB, unitX, unitZ, LINE.reach)
		end
	elseif LINE and tactictm.phase == "retreat" then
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
--pandaro: who fires from afar stops at its range, who has a short one goes on) only, but while it stands out of the fire of the
--towers (order 144, pandaro): by MOVE, not to stop under it. Order 84 (pandaro): on a leak by
--MOVE, never FIGHT; and a unit on a leak past our line (TacticTM:BehindLine false) has its MOVE again at every turn,
--its place the same or not. True if it had an order. Order 88: where the unit may not go beyond the line (TacticTM:MayGo) it is
--brought back onto it; one of the army may wait on its way (waitPlace). A
--unit within LINE_MOVE of its place is in line (inLine, order 54) from then on, whatever its post (order 54ter), until
--its squad takes a mission. always (order 115, pandaro): the MOVE again whatever the place and the timeout (huntPlaces)
function MilitaryTM:linePlace(behaviour, x, z, frame, always)
	local far, post, tactictm = LINE_MOVE * LINE_MOVE, behaviour.post, self.ai.tactictm
	local pushing = post == FRONT_KEY and tactictm:Out() and not tactictm.stands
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
	local out = unitX and post == GUARD_KEY and tactictm:BehindLine(unitX, unitZ) == false
	if unitX and (always or moved or away or out) and not self:Steps(behaviour, frame) then
		behaviour.stepUntil = 0
		local timeout = behaviour:TimeoutTo(unitX, unitZ, goX, goZ)
		behaviour.lineX, behaviour.lineZ, behaviour.lineTimeout = goX, goZ, timeout
		local why = post == FRONT_KEY and tactictm:armyWhy() or "place"
		if post == BLOCK_KEY then
			why = "reinforce"
		elseif post == GUARD_KEY then
			why = tactictm:GuardWaits(post) and "guard" or "leak"
		end
		behaviour:Order(pushing and CMD.FIGHT or CMD.MOVE, goX, goZ, timeout, why)
		return true
	end
	return false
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

local function inPlace(behaviour, x, z) --a unit at x, z is within LINE_MOVE of the place it was given last (linePlace)
	local placeX = behaviour.lineX
	return placeX ~= nil and Toolbox.DistanceSquared(x, z, placeX, behaviour.lineZ) <= LINE_MOVE * LINE_MOVE
end

--"[SGO bb] <frame> <team> hold state=line units=20 inplace=17 low=-1200 high=900 cells=9 depth=0 wide=1800 deep=240"
--(order 88, pandaro: is the line held?), every SPREAD_FRAMES, in every state (gather: on the line, at its places):
--the units of the army, the ones within LINE_MOVE of their place; the section: its first and last cell across, how many,
--by how much it went back; how wide the army is across and how deep along the way of the line, without the tenth of its
--units farthest on each side
function MilitaryTM:holdLine(frame)
	local tactictm = self.ai.tactictm
	if not DebugGM.BLACKBOX or frame - self.holdFrame < SPREAD_FRAMES then
		return
	end
	self.holdFrame = frame
	local LINE, back = self.LINES[FRONT_KEY], tactictm.behind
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
			inplace = inplace + (inPlace(behaviour, x, z) and 1 or 0)
		end
	end
	local text = string.format(
		"state=%s units=%d inplace=%d low=%d high=%d cells=%d depth=%d wide=%d deep=%d",
		tactictm:State(),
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

--a hit of a unit of the army, or on it, its metal in the counts of the phase (DamageAM: what a hit is)
function MilitaryTM:UnitDamaged(unit, attacker, damage)
	local LINE = self.LINES[FRONT_KEY]
	local OURS = LINE and self.BY_ID[unit:ID()]
	local DEALER = LINE and not OURS and attacker and self.BY_ID[attacker:ID()]
	local behaviour, damageam = OURS or DEALER, self.ai.damageam
	if not behaviour or behaviour.post ~= FRONT_KEY then
		return
	elseif OURS and damageam:isHit(attacker, damage) then
		local metal = damageam:metalOf(behaviour.UNIT, behaviour.id, damage:Damage())
		LINE.PHASE.hurt = LINE.PHASE.hurt + metal
		if DebugGM.BLACKBOX then
			local x, z = behaviour:Position()
			self.ai.tactictm:CoverHit(attacker and attacker:ID(), metal, x ~= nil and inPlace(behaviour, x, z))
		end
	elseif DEALER and damageam:isHit(nil, damage) and self.ai.enemyam.ENEMY_TEAMS[unit:Team()] then
		local unitID = unit:ID()
		local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unitID) or 0] ---@type table?
		LINE.PHASE.dealt = LINE.PHASE.dealt + (UNIT and damageam:metalOf(UNIT, unitID, damage:Damage()) or 0)
	end
end

function MilitaryTM:newPlaces(LINE) --its units, if any, take a new place, whatever the one they have (linePlace)
	if LINE then
		LINE.deepX, LINE.deepZ = 0, 0 --of the rows at the point before (linePush)
	end
	for n = 1, LINE and LINE.count or 0 do
		LINE.MEMBERS[n].lineX = nil
	end
end

-- the army in a push: its scout, how it goes out and leaves (TacticTM: tactic_push.lua)

--the scout of the push (order 56, pandaro: a push is weighed with scouts, lost ones too, never blind): when a gather
--starts, the scout of the team closest to the spot (not a radar plane, nor one on a leak) leaves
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
		if scoutX and not scout.radarPlane and not scout.leak then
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
	TRIP.on, TRIP.frame, TRIP.cell, TRIP.value, TRIP.roads = true, frame, i, 0, 0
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
	return ARMY
end

--how many units of the line are within reach of x, z (order 42); with enough, it stops counting there
function MilitaryTM:unitsNear(LINE, x, z, reach, enough)
	local there, far = 0, reach * reach
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local unitX, unitZ = behaviour:Position()
		if unitX and Toolbox.DistanceSquared(unitX, unitZ, x, z) <= far then
			there = there + 1
		end
		if there == enough then
			return there
		end
	end
	return there
end

--the army goes out to x, z, the goal of a push that starts or changes its target: its post is there, its units take
--their new places, the metal killed and lost is of this push (the black box)
function MilitaryTM:armyOut(LINE, x, z)
	LINE.killedAll, LINE.lostAll = 0, 0
	self:joinOpens()
	self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY] = x, z
	self:newPlaces(LINE)
end

--the army in a push has another post for the same target, at x, z (tactic_cover.lua): it leaves its fight, and its units go
--there at once, all together
function MilitaryTM:NewPost(LINE, frame, x, z)
	if LINE.fighting then
		self:endLineFight(LINE, "left", frame)
	end
	self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY] = x, z
	self:newPlaces(LINE)
	self:linePlaces(LINE, frame)
end

--a gather or a push starts: the post of who waits on the line, at the front post, is one at once, not only at the next
--lookPosts (order 58: React runs between; order 124: who comes out of the lab then is not called to the gather)
function MilitaryTM:joinOpens()
	local frontX, frontZ = self.POST_X[FRONT_KEY], self.POST_Z[FRONT_KEY]
	if frontX and not self.POST_ORDER[JOIN_KEY] then
		self.postCount = self:addPost(self.postCount, JOIN_KEY, frontX, frontZ)
		self.POST_ORDER[JOIN_KEY] = self.postCount
	end
end

--the units of the line, the closest to x, z first
function MilitaryTM:ClosestFirst(LINE, x, z)
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local unitX, unitZ = behaviour:Position()
		behaviour.lineKey = unitX and Toolbox.DistanceSquared(unitX, unitZ, x, z) or HUGE
	end
	table.sort(LINE.MEMBERS, byLineKey)
end

--the units of UNITS leave the line that waits for the army that is out: a line of their own (BLOCK_KEY), on their way at
--once. Their post is one at once too, as in joinOpens
function MilitaryTM:BlockGoes(UNITS, frame)
	local ARMY, WAITING = self.LINES[FRONT_KEY], self.LINES[JOIN_KEY]
	self.POST_X[BLOCK_KEY], self.POST_Z[BLOCK_KEY] = ARMY.x, ARMY.z
	self.POST_ORDER[BLOCK_KEY] = self.postCount
	for n = 1, #UNITS do
		local behaviour = UNITS[n]
		behaviour.post, behaviour.lineX = BLOCK_KEY, nil
		self:lineAdd(behaviour, WAITING.UNIT, self.turns)
	end
	self:linePlaces(self.LINES[BLOCK_KEY], frame)
end

function MilitaryTM:BlockArrives() --the units of the block are of the army
	local LINE = self.LINES[BLOCK_KEY]
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		behaviour.post, behaviour.lineX = FRONT_KEY, nil
	end
end

--the metal of the army of the ground of the team alive (order 88): the units of the squads, on their way
--too; no scouts, no supports, nor the group of raiders (order 112: it never goes in a push), nor who
--waits on the line (JOIN_KEY; order 124, pandaro: a unit out of the lab does not make the gather fall)
function MilitaryTM:armyMetal()
	local metal, waiting = 0, self.POST_ORDER[JOIN_KEY] and JOIN_KEY or false
	for _, SQUAD in ipairs(self.SQUADS) do
		for _, behaviour in ipairs(SQUAD.mtype ~= "air" and SQUAD.MEMBERS or NO_BUILDERS) do
			local out = behaviour.guard or behaviour.post == waiting
			metal = metal + (out and 0 or behaviour.UNIT.metalCost)
		end
	end
	return metal
end

--the median of the units of the line along an axis (lineCentre: where they are this turn, by key)
local function medianAt(LINE, key)
	local count = 0
	for n = 1, LINE.count do
		local at = LINE.MEMBERS[n][key]
		if at then
			count = count + 1
			MEDIAN[count] = at
		end
	end
	return medianOf(count)
end

--the median point of the units of the line, one axis at a time (lineCentre: where they are this turn), that one far alone
--does not move; its mean with no unit there
function MilitaryTM.MedianOf(LINE)
	return medianAt(LINE, "lineAtX") or LINE.x, medianAt(LINE, "lineAtZ") or LINE.z
end

--the army that pushes arrives, once for a target, when its median point is in the cell of the target (order 104, pandaro):
--half of it is there on either axis, whatever the ones far behind; or as far behind it as its middle row (deepX, deepZ),
--where that point is with all at their places. Then it holds it: a line push hold once a minute while there
function MilitaryTM:linePush(LINE, frame)
	local tactictm = self.ai.tactictm
	local T = tactictm.PUSH
	if LINE.anchor ~= FRONT_KEY or not T then
		return
	elseif tactictm.phase == "advance" then
		local grid, x, z = self.ai.gridgm, MilitaryTM.MedianOf(LINE)
		if grid:RawPosToIndex(x, z) == T.i or grid:RawPosToIndex(x + LINE.deepX, z + LINE.deepZ) == T.i then
			LINE.holdFrame = frame
			tactictm:pushArrives(LINE, frame)
			tactictm:pushLine(LINE, T, "arrive", frame, 0)
		end
	elseif frame - LINE.holdFrame >= Toolbox.MINUTE then
		LINE.holdFrame = frame
		tactictm:pushLine(LINE, T, "hold", frame, 0)
	end
end

--the army answers this attack till the fight is over: true, or "out" beyond the line too (TacticTM:Answers, MayCallOut)
function MilitaryTM:LineAnswers(LINE, blobId, answer)
	LINE.ANSWERED[blobId] = answer
end

function MilitaryTM:PhaseFight(LINE) --a turn of its phase in a fight (TacticTM:fightAt)
	LINE.PHASE.fights = LINE.PHASE.fights + 1
end

--a unit of a line dies: its metal is lost to its line, and to the fight of its line
function MilitaryTM:LineDead(behaviour)
	local LINE = behaviour.post and self.LINES[behaviour.post]
	if LINE then
		LINE.lostAll = LINE.lostAll + behaviour.UNIT.metalCost
		LINE.PHASE.lost = LINE.PHASE.lost + behaviour.UNIT.metalCost
		LINE.foeLost = LINE.foeLost and LINE.foeLost + behaviour.UNIT.metalCost
	end
	if LINE and LINE.anchor == FRONT_KEY then
		self.ai.tactictm:CoverLost(behaviour.UNIT.metalCost)
	end
	if LINE and LINE.fighting then
		LINE.lost, LINE.fallen = LINE.lost + behaviour.UNIT.metalCost, LINE.fallen + 1
	end
end

--an enemy died at x, z, worth metal (UnitDead): killed by the lines with a unit that has it within the reach of the line (not from its
--middle: a line is wider than its reach, and the ones lost count wherever they are); killed, killedAll: in a fight, but
--killedAll of the raiders always, they hunt without one (GuardFree). The ones of the army are told to TacticTM (PushKills)
function MilitaryTM:LineKill(UNIT, metal, x, z)
	for _, LINE in pairs(self.LINES) do
		if self:unitsNear(LINE, x, z, LINE.reach, 1) > 0 then
			LINE.PHASE.killed = LINE.PHASE.killed + metal
			LINE.foeKilled = LINE.foeKilled and LINE.foeKilled + metal
			if LINE.anchor == FRONT_KEY then
				self.ai.tactictm:PushKills(UNIT, metal)
			end
			if LINE.fighting then
				LINE.killed = LINE.killed + metal
			end
			if LINE.fighting or LINE.anchor == GUARD_KEY then
				LINE.killedAll = LINE.killedAll + metal
			end
		end
	end
end

--the fight of the line is over (how: over, its blob still there; gone, its blob is not; dead, no unit left; left, its
--group retreated; back, the army went back; leave, it left the fight for its places; hunt, the raiders hunt or wait):
--its line linefight in the black box, with at its end " asked=40 refused=line:4,far:0,step:2,back:0,weak:0,tower:0
--out=0": of the units chosen for its targets the ones with no order, by why, and the ones let beyond the line (newLine),
--summed over the turns of the fight, not units apart; held=3: the turns that lineHeld kept it open
function MilitaryTM:endLineFight(LINE, how, frame)
	local tactictm = self.ai.tactictm
	LINE.fighting = false
	if not DebugGM.BLACKBOX then
		return
	end
	if LINE.AIM then
		LINE.AIM.id = nil
	end
	if LINE.anchor == FRONT_KEY then
		tactictm:forecastLook("line", "end", how, LINE, frame)
	end
	local text = string.format(
		"post=%d units=%d metal=%d frames=%d killed=%d lost=%d how=%s far=%d orders=%d targets=%d gap=%d called=%d line=%d"
			.. " army=%s asked=%d refused=line:%d,far:%d,step:%d,back:%d,weak:%d,tower:%d out=%d held=%d",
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
		tactictm:State(),
		LINE.asked or 0,
		LINE.refusedLine or 0,
		LINE.refusedFar or 0,
		LINE.refusedStep or 0,
		LINE.refusedBack or 0,
		LINE.refusedWeak or 0,
		LINE.refusedTower or 0,
		LINE.out or 0,
		LINE.held or 0
	)
	DebugGM.BB(frame, self.teamId, "linefight", text)
end

--the repair of the push (order 52, pandaro): from the gather to the end of the push the commander (CommanderB) and the
--builders at the front with no job (BuildersTM:pushRepair) go with the army, behind it (Behind), by FIGHT (order 59);
--nil out of a push
function MilitaryTM:PushRepair()
	local tactictm = self.ai.tactictm
	if not (tactictm.PUSH or tactictm.phase == "gather") then
		return nil
	end
	return self:Behind()
end

--behind the army (order 59, in every state): the middle of its units, moved toward the middle of the base by the
--longest range on the ground of its units, but the artillery (to the middle of the base at most); the radius: the
--distance from the place to the unit of the army farthest from it. With the distance a place moves before its order is
--given again (LINE_MOVE); nil without units. Once a frame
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
			range = math.max(range, MEMBER.UNIT.artillery and 0 or MEMBER.UNIT.RANGE.G or 0)
		end
	end
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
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

--the units that repair for the push now (the line push): the commander, the builders and the rez
function MilitaryTM:pushRepairers()
	local count, builderstm, commandertm = 0, self.ai.builderstm, self.ai.commandertm
	for _, builder in ipairs(builderstm and builderstm.LIST or NO_BUILDERS) do
		--order 59: the commander behind the army
		count = count + ((builder.pushX or commandertm:WithArmy(builder.id)) and 1 or 0)
	end
	for _, support in ipairs(self.SUPPORTS) do
		count = count + (support.rez and support.pushX and 1 or 0)
	end
	return count
end
