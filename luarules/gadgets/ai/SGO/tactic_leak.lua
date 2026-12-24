--the leaks (order 54, pandaro: intercept what is seen coming, the bases must never be reached at cost 0), methods of
--TacticTM (order 90, once in MilitaryTM): which enemy groups are a leak in our land, with how much force we answer,
--where our interceptors stand, when they attack and when it ends. Who goes: MilitaryTM (military_intercept.lua), that
--asks here, at the start of its turn (leakLook). A leak (LEAK) is written here only: MilitaryTM gives the units that
--went (LeakGrew), what its line killed and lost (interceptOver, LeakLineGone).
--A leak (order 71, pandaro): every blob of the ground of EnemyAM (seen or on the radar, one scout too) that passed our
--line (TacticTM:BehindLine), not one that comes: the line of the army does for it. One leak a blob for a team, from the
--turn it is seen, with nobody free too: who comes free later goes. Order 84
--(pandaro: one leak, and all the teams step in): a blob past the line of the alliance (BehindLine is on the line of the
--alliance, but for the points of the push and of the commander of an ally, that move only its own: order 95), of every
--lane; the metal and the number of the interceptors of all the teams on a blob add up
--(SignalsAM:SetInterceptors, Interceptors), so that two teams do not send twice each. With how much force (leakEnough):
--the metal of the interceptors LEAK_TIMES the stake or more, the metal of the blob that shoots, seen and guessed
--(EnemyAM.ArmedMetal: a builder alone does not call half the front), and their number LEAK_TIMES its units, armed or
--not, or more (order 84), and not one more (order 65, pandaro: twice the metal estimated; before, an estimate a bit
--over 1).
--Attack or stand (pandaro: while they are weak they go to the point where the enemy would go, strong enough they go
--at it; leakPost): r, the force of the interceptors assigned of the alliance over the one that attacks where the group
--is (leakRatio): 0 at our start, at once with who is there, LEAK_TIMES from the middle of the map on. The post goes
--from the finished building of the alliance closest to the group (leakPoint), at 0, to the group, at 1 (order 84,
--pandaro: by a gradient, not a yes or no), never beyond our line; under 1 they stand (LeakStands): their line calls
--nobody on the enemy, and lets go who it had called. The group lost: at that building (order 84, pandaro: in a cone of
--shadow the interceptors stand on the point of their base closest to the last sight), and they fight what comes as
--every line. Who is on a leak stays on it (pandaro: who is called on a point stays there). It ends
--(order 84, pandaro: only with the enemy dead or out of our territory) when all the units marked of the group are dead
--(killed: leakMark), or it is no more past the line, nor hitting our things (home, leakIs); the reviewer: lost, when
--where it was last is in our sight or on our radar and empty (gone; it is one again if it comes back), a fact, not a
--time; or lost with nobody on the leak (unseen: no radar is made for it); then the post goes and its units go back to
--the front. A blob gone with another one on the cell where it was last, not a leak yet, is the same group under another
--name (order 54ter): the leak follows it. Order 68: the blob lost, a radar that reaches where it was last if none does
--(order 84: at every turn, not once; leakRadar).
--Order 87 (pandaro: the units are the defence of the commander): the commander that flees with the army ahead of it
--calls the army (ArmyCall): the blob of the ground closest to it (the reviewer), of the ones with a mobile enemy that
--may fire at it (order 95, ControlAM:BlobFiring), with none no call, is answered as a leak, even if it is not past the
--line (leakIs), by the rules above; till those end it, or the flight is over (home). The lab makes nothing more
--for it (LeakGap: only past the line). In the line leak event=start passed=call.
--A line leak in the black box at the start, at every post (event=post, why stand, attack or lost, with r and
--the post), at the end, and when nobody goes to a leak (event=none, leakNone); who
--goes: event=go (MilitaryTM:interceptGo). Order 70 (the black box only, the game does not change): at the
--post why=lost how many of the units of the group are alive, in the los, on the radar, ghosts, in another blob

local LEAK_TIMES = 2 --the metal of the interceptors, times the armed one of the blob, from which no more go (order 65, pandaro)
local MIDDLE = 0.5 --p of the middle of the map (ControlAM:FootPart): from there on the interceptors attack at LEAK_TIMES
local FIRST_KEY = -3 --the post of the first leak: the army 0, a building -1, who goes to the army -2 (military_escort.lua)

local HUGE = math.huge

local function blobUnits(BLOB) --the units of the blob, seen and dots (as the line start)
	return BLOB.KNOWN.count + BLOB.GUESS.count
end

function TacticTM:initLeaks()
	self.LEAKS = {} ---@type table[] the leaks, in order of start
	self.nextLeak = FIRST_KEY ---@type integer the post of the next leak
	self.LEAK_LACK = {} ---@type table<integer, true?> blob id -> its interceptors of the alliance are not enough (order 84)
	self.CALLS = {} ---@type table<integer, integer?> commander that flees -> the blob it calls the army on (order 87)
end

--order 87: the commander unitID, that flees at x, z, calls the army on the blob of the ground closest to it that may
--fire at it (order 95, ControlAM:BlobFiring): true, false without one; without x its flight is over, no more call
function TacticTM:ArmyCall(unitID, x, z)
	local BLOB = x and self.ai.controlam:BlobFiring(x, z)
	self.CALLS[unitID] = BLOB and BLOB.id or nil
	return BLOB ~= nil
end

function TacticTM:armyCalled(blobId) --a commander that flees calls the army on the blob (order 87)
	for _, id in pairs(self.CALLS) do
		if id == blobId then
			return true
		end
	end
	return false
end

--the blob is a leak: past our line, or called (order 87), or already a leak (LEAK, nil: not) and still hitting our
--things (EnemyAM:HitsOurs): the line that falls back behind it, with what it destroyed, does not send it home
function TacticTM:leakIs(BLOB, LEAK)
	return self:BehindLine(BLOB.POS.x, BLOB.POS.z)
		or self:armyCalled(BLOB.id)
		or LEAK ~= nil and self.ai.enemyam:HitsOurs(BLOB)
end

--the leak is BLOB (its own, or the one with a new name, leakNext): the call follows it (order 87); its place, and
--whether it is a leak only for the call
function TacticTM:leakBlob(LEAK, BLOB)
	for unitID, id in pairs(self.CALLS) do
		if id == LEAK.blobId then
			self.CALLS[unitID] = BLOB.id
		end
	end
	local x, z = BLOB.POS.x, BLOB.POS.z
	LEAK.blobId, LEAK.blobX, LEAK.blobZ = BLOB.id, x, z
	LEAK.passed = self:leakIs(BLOB, LEAK)
	LEAK.called = not self:BehindLine(x, z) and self:armyCalled(BLOB.id)
	LEAK.hits = DebugGM.BLACKBOX and self.ai.enemyam:HitsOurs(BLOB) --for the line event=end only
end

--the leaks are looked at (they end, or their post moves), then a leak for every blob past the line, of every lane of
--the alliance (order 84), or called (order 87), with none, and the units on every leak (interceptUnits); with no
--line, every leak ends and none starts
function TacticTM:leakLook(frame)
	local militarytm = self.ai.militarytm
	local enemyam, LEAKS = self.ai.enemyam, self.LEAKS
	local _, _, fronts = self:Line()
	self:leakLacks()
	for n = #LEAKS, 1, -1 do
		local LEAK = LEAKS[n]
		local BLOB = enemyam:BlobByID(LEAK.blobId) or self:leakNext(LEAK)
		if BLOB then
			self:leakBlob(LEAK, BLOB)
			self:leakMark(LEAK, BLOB)
		else --who was on it may be dead since
			LEAK.members = militarytm:interceptLeft(LEAK.key)
		end
		local how = (fronts == 0 and "noline")
			or (not BLOB and self:leakKilled(LEAK) and "killed")
			or (not BLOB and self:leakEmpty(LEAK) and "gone")
			or (BLOB and not LEAK.passed and "home")
			or (LEAK.called and not self:armyCalled(LEAK.blobId) and "home") --lost, and the flight is over (order 87)
			or (not BLOB and LEAK.members == 0 and "unseen")
		if how then
			self:leakEnd(n, how, frame)
		else
			if not BLOB then
				self:leakPost(LEAK, frame)
			end
		end
	end
	if fronts == 0 then
		return
	end
	for _, BLOB in ipairs(enemyam:Blobs("G")) do
		local LEAK = self:leakOf(BLOB.id)
		if not LEAK and self:leakIs(BLOB) then --of every lane of the alliance (order 84)
			LEAK = { key = self.nextLeak, frame = frame, units = 0, killed = 0, lost = 0, dead = 0 }
			self:leakBlob(LEAK, BLOB)
			LEAK.IDS, LEAK.idCount = {}, 0
			self:leakMark(LEAK, BLOB)
			self.nextLeak = self.nextLeak - 1
			LEAKS[#LEAKS + 1] = LEAK
		end
		if LEAK then
			LEAK.members = militarytm:interceptUnits(LEAK, BLOB, frame) --it grows only under the metal
			self:leakNone(LEAK, BLOB, frame)
			self:leakPost(LEAK, frame, BLOB)
		end
	end
end

--the force of so many units, of so much metal, on the blob: the lowest of their metal over its armed metal and of their
--number over its units (HUGE with nothing to weigh). The one account of it, metal against metal
function TacticTM:leakForce(BLOB, metal, count)
	local stake, units = EnemyAM.ArmedMetal(BLOB), blobUnits(BLOB)
	return math.min(stake > 0 and metal / stake or HUGE, units > 0 and count / units or HUGE)
end

--order 84: the blobs past the line whose interceptors of the alliance are not enough (SignalsAM:Interceptors), in
--LEAK_LACK
function TacticTM:leakLacks()
	local LACK, enemyam, signalsam = self.LEAK_LACK, self.ai.enemyam, self.ai.signalsam
	for id in pairs(LACK) do
		LACK[id] = nil
	end
	for _, BLOB in ipairs(enemyam:Blobs("G")) do
		local metal, count = signalsam:Interceptors(BLOB.id)
		if self:leakForce(BLOB, metal, count) < LEAK_TIMES and self:leakIs(BLOB, self:leakOf(BLOB.id)) then
			LACK[BLOB.id] = true
		end
	end
end

--the black box only: after interceptUnits, a leak with nobody on it, once for every change of why, till one goes: "[SGO
--bb] <frame> <team> leak event=none blob=12 x=640 z=384 enemies=1 metal=54 stake=54 why=back push=0 back=3 elsewhere=0
--unreach=0 other=2": why allies, the interceptors of the other teams are enough (SignalsAM:Interceptors), else the one
--of the units that do not go (MilitaryTM:interceptWhyNone)
function TacticTM:leakNone(LEAK, BLOB, frame)
	if LEAK.members > 0 or not DebugGM.BLACKBOX then
		LEAK.noneWhy = nil
		return
	end
	local why, units = self.ai.militarytm:interceptWhyNone()
	local metal, count = self.ai.signalsam:Interceptors(BLOB.id)
	why = self:leakEnough(BLOB, metal, count) and "allies" or why
	if why == LEAK.noneWhy then
		return
	end
	LEAK.noneWhy = why
	local text = "event=none blob=%d x=%d z=%d enemies=%d metal=%d stake=%d why=%s%s"
	local x, z, stake = BLOB.POS.x, BLOB.POS.z, EnemyAM.ArmedMetal(BLOB)
	local line = string.format(text, BLOB.id, x, z, blobUnits(BLOB), BLOB.metal, stake, why, units)
	DebugGM.BB(frame, self.teamId, "leak", line)
end

--order 84 (pandaro: the lab makes up to fill the gap between 2 and 4 times the stake, counting the units already on the
--leak): of the blobs past the line in our lane (TacticTM:InLane: the territory of the team, and its border with
--another, ControlAM), the one with the largest gap, 2 x LEAK_TIMES its armed metal - the metal of the interceptors of
--the alliance on it - the metal of the raiders made for it (SignalsAM:Interceptors). Its id, the gap and the key of our
--leak on it (0 if none); nil, 0, 0 if no gap is over 0 (LabsTM): so for a blob with nothing that shoots
function TacticTM:LeakGap()
	local enemyam, signalsam = self.ai.enemyam, self.ai.signalsam
	local best, most = nil, 0 ---@type integer?, number
	for _, BLOB in ipairs(enemyam:Blobs("G")) do
		local x, z = BLOB.POS.x, BLOB.POS.z
		local metal, _, ordered = signalsam:Interceptors(BLOB.id)
		local gap = 2 * LEAK_TIMES * EnemyAM.ArmedMetal(BLOB) - metal - ordered
		if gap > most and self:BehindLine(x, z) and self:InLane(x, z) then
			best, most = BLOB.id, gap
		end
	end
	local LEAK = best and self:leakOf(best)
	return best, most, LEAK and LEAK.key or 0
end

--order 71: all the units marked of the leak are dead (none marked: no)
function TacticTM:leakKilled(LEAK)
	if LEAK.idCount == 0 then
		return false
	end
	local enemyam = self.ai.enemyam
	for n = 1, LEAK.idCount do
		if enemyam:Alive(LEAK.IDS[n]) then
			return false
		end
	end
	return true
end

--the blob on the cell where the blob of the leak was last, if no leak has it (the same group under another name); nil
function TacticTM:leakNext(LEAK)
	local i = self.ai.gridgm:RawPosToIndex(LEAK.blobX, LEAK.blobZ)
	local BLOB = i and self.ai.enemyam:BlobAt("G", i)
	if BLOB and not self:leakOf(BLOB.id) then
		return BLOB
	end
	return nil
end

--the enemy units of the ground in the cells of the blob, their IDs in LEAK.IDS (used again), LEAK.idCount of them:
--who the leak is, to see if the blob lost is its units dead (leakKilled, order 71), gone or only the blob made again
function TacticTM:leakMark(LEAK, BLOB)
	local IDS, count, enemyam = LEAK.IDS, 0, self.ai.enemyam
	for _, ENEMY in ipairs(enemyam.LIST) do
		if
			ENEMY.INDEX
			and ENEMY.layer == "G"
			and not ENEMY.unknownPlace
			and enemyam:BlobAt("G", ENEMY.INDEX) == BLOB
		then
			count = count + 1
			IDS[count] = ENEMY.id
		end
	end
	LEAK.idCount = count
end

--what became of the IDs marked, for the line event=post why=lost: " ids=N alive=N los=N radar=N ghost=N inblob=N
--other=ID" (alive: not dead; los, radar, ghost: the set of EnemyAM; inblob: in a blob of the ground now, other: the one
--with most of them, 0 if none; out: alive and in no set, the pile or gone from our sight)
function TacticTM:leakLostText(LEAK)
	local enemyam = self.ai.enemyam
	local alive, los, radar, ghost, inblob, out = 0, 0, 0, 0, 0, 0
	local PER, other, most = {}, 0, 0 --once a leak: a table is fine
	for n = 1, LEAK.idCount do
		local id = LEAK.IDS[n]
		if enemyam:Alive(id) then
			alive = alive + 1
			local ENEMY = enemyam.ENEMIES[id]
			local set = ENEMY and ENEMY.set
			los = los + (set == "los" and 1 or 0)
			radar = radar + (set == "radar" and 1 or 0)
			ghost = ghost + (set == "ghost" and 1 or 0)
			out = out + (ENEMY and 0 or 1)
			local BLOB = ENEMY and ENEMY.INDEX and enemyam:BlobAt("G", ENEMY.INDEX)
			if BLOB then
				inblob = inblob + 1
				PER[BLOB.id] = (PER[BLOB.id] or 0) + 1
				if PER[BLOB.id] > most then
					other, most = BLOB.id, PER[BLOB.id]
				end
			end
		end
	end
	local text = " ids=%d alive=%d los=%d radar=%d ghost=%d inblob=%d other=%d out=%d"
	return string.format(text, LEAK.idCount, alive, los, radar, ghost, inblob, other, out)
end

function TacticTM:leakOf(blobId) --the leak of the blob, nil if none
	for _, LEAK in ipairs(self.LEAKS) do
		if LEAK.blobId == blobId then
			return LEAK
		end
	end
	return nil
end

function TacticTM:LeakAt(key) --the leak of the post key, nil if none
	for _, LEAK in ipairs(self.LEAKS) do
		if LEAK.key == key then
			return LEAK
		end
	end
	return nil
end

--added units of MilitaryTM went to the leak (interceptUnits); at its first turn, that has no post yet, the line
--event=start
function TacticTM:LeakGrew(LEAK, BLOB, added, frame)
	LEAK.units = LEAK.units + added
	if not LEAK.control then
		self:leakStart(LEAK, BLOB, frame)
	end
end

--a line on a leak with no unit left (MilitaryTM:turnLines): what it killed and lost stays with the leak
function TacticTM:LeakLineGone(LINE)
	local LEAK = self:LeakAt(LINE.anchor)
	if LEAK then
		LEAK.killed, LEAK.lost = LEAK.killed + LINE.killedAll, LEAK.lost + LINE.lostAll
	end
end

--the black box only: a unit on the leak of the post key is dead (MilitaryTM:InterceptorDead)
function TacticTM:LeakLost(key)
	local LEAK = self:LeakAt(key)
	if LEAK then
		LEAK.dead = LEAK.dead + 1
	end
end

--so many interceptors, of so much metal, are enough for the blob (order 84, pandaro: against a small unit one big alone
--does not do, it runs away): their force on it (leakForce) is LEAK_TIMES or more, with one interceptor at least
function TacticTM:leakEnough(BLOB, metal, count)
	return count > 0 and self:leakForce(BLOB, metal, count) >= LEAK_TIMES
end

--order 84 (the reviewer: the lost enemy that never dies): where the blob was last is in our sight or on our radar now
--(ScoutedAM:Known) and no blob of the ground is there: it is not there
function TacticTM:leakEmpty(LEAK)
	local i = self.ai.gridgm:RawPosToIndex(LEAK.blobX, LEAK.blobZ)
	return i ~= nil and self.ai.scoutedam:Known(i, 0) and not self.ai.enemyam:BlobAt("G", i)
end

--r: the force of the interceptors assigned of the alliance on the blob (leakForce) over the one that attacks where the
--blob is, need: LEAK_TIMES x p / MIDDLE (pandaro: 0 in our base, at once with who is there; LEAK_TIMES at the middle),
--no more than LEAK_TIMES past the middle: no more interceptors are sent; 1 at most, 0 with no interceptor; and need
function TacticTM:leakRatio(BLOB)
	local metal, count = self.ai.signalsam:Interceptors(BLOB.id)
	local i = self.ai.gridgm:RawPosToIndex(BLOB.POS.x, BLOB.POS.z)
	local p = i and self.ai.controlam:FootPart(i) or MIDDLE --nil without the starts
	local need = LEAK_TIMES * math.min(p / MIDDLE, 1)
	if count == 0 then
		return 0, need
	end
	return need > 0 and math.min(self:leakForce(BLOB, metal, count) / need, 1) or 1, need
end

--where the interceptors stand while they are weak (pandaro: where the enemy would go; the reviewer: our finished
--building closest to it): of the alliance, closest to x, z; nil if none
function TacticTM:leakPoint(x, z)
	local alliesam = self.ai.alliesam
	local bestX, bestZ, closest = nil, nil, HUGE ---@type number?, number?, number
	for _, team in ipairs(alliesam.TEAMS) do
		for _, CARD in ipairs(alliesam:List(team, "BUILDING")) do
			local distance = CARD.finished and CARD.x and Toolbox.DistanceSquared(CARD.x, CARD.z, x, z)
			if distance and distance < closest then
				bestX, bestZ, closest = CARD.x, CARD.z, distance
			end
		end
	end
	return bestX, bestZ
end

--where the interceptors of the leak stand, at every turn (see the top): LEAK.control, attack with r 1, stand under it,
--lost without BLOB; the post, r of the way from the point (leakPoint) to the blob, neither beyond the line (order 90).
--At a change of why its units take their new place at once (lineX); a line leak event=post at a change of why or of r,
--or once the post moved (leakMoved)
function TacticTM:leakPost(LEAK, frame, BLOB)
	local militarytm = self.ai.militarytm
	local r, need = 0, 0
	if BLOB then
		r, need = self:leakRatio(BLOB)
	end
	local why = not BLOB and "lost" or r >= 1 and "attack" or "stand"
	local x, z = self:leakPoint(LEAK.blobX, LEAK.blobZ)
	x, z = self:MayGo(nil, x or LEAK.blobX, z or LEAK.blobZ)
	local toX, toZ = self:MayGo(nil, LEAK.blobX, LEAK.blobZ)
	LEAK.pointX, LEAK.pointZ = x, z
	LEAK.controlX, LEAK.controlZ = x + r * (toX - x), z + r * (toZ - z)
	if why == "lost" then --at every turn (order 84): till it is made
		self:leakRadar(LEAK, frame)
	end
	local text = string.format("%.2f need=%.2f", r, need)
	local changed = why ~= LEAK.control
	if changed then
		LEAK.control = why
		militarytm:newPlaces(militarytm.LINES[LEAK.key])
	end
	if changed or text ~= LEAK.ratioText or self:leakMoved(LEAK) then
		LEAK.ratioText = text
		self:leakPostLine(LEAK, why, text, frame)
	end
end

function TacticTM:LeakStands(key) --the interceptors of the leak of the post key are weak: their line attacks nobody
	local LEAK = self:LeakAt(key)
	return LEAK ~= nil and LEAK.control == "stand"
end

--the way the row of the interceptors of the leak of the post key lies across while they attack, their post being the
--group itself: from the point (leakPoint) to the post, the way they stand on while weak; 0, 0 with no finished building
--of the alliance; nil if they do not attack, or with no leak of that post
function TacticTM:LeakWay(key)
	local LEAK = self:LeakAt(key)
	if LEAK and LEAK.control == "attack" then
		return LEAK.controlX - LEAK.pointX, LEAK.controlZ - LEAK.pointZ
	end
	return nil, nil
end

--the black box only: the post of the leak is farther than MilitaryTM.LINE_MOVE from the one last written
function TacticTM:leakMoved(LEAK)
	local move = MilitaryTM.LINE_MOVE
	return DebugGM.BLACKBOX
		and Toolbox.DistanceSquared(LEAK.controlX, LEAK.controlZ, LEAK.saidX, LEAK.saidZ) > move * move
end

--"[SGO bb] <frame> <team> leak event=post key=-3 x=292 z=242 why=stand r=0.50 need=1.20 postx=338 postz=313 bx=384
--bz=384": the point, why, r, the force that attacks there (leakRatio), the post and the place of the blob, the last one
--if it is lost; why=lost with leakLostText
function TacticTM:leakPostLine(LEAK, why, ratio, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	LEAK.saidX, LEAK.saidZ = LEAK.controlX, LEAK.controlZ
	local text = "event=post key=%d x=%d z=%d why=%s r=%s postx=%d postz=%d bx=%d bz=%d"
	local line = string.format(
		text,
		LEAK.key,
		LEAK.pointX,
		LEAK.pointZ,
		why,
		ratio,
		LEAK.controlX,
		LEAK.controlZ,
		LEAK.blobX,
		LEAK.blobZ
	)
	line = why == "lost" and line .. self:leakLostText(LEAK) or line
	DebugGM.BB(frame, self.teamId, "leak", line)
end

--order 68 (pandaro: «if they vanish, cover the area with a radar»): the blob of the leak lost, a radar that reaches
--where it was last if none does (BuildersTM:LeakRadar; order 84: that place, not the post; near the building
--of the post, leakPoint, of an ally too), asked at every turn while it is lost: no builder free, or the builder dead,
--it is asked again. "[SGO bb] <frame> <team> leak event=radar key=-3 x=292 z=370 cell=6 unit=20": where it was last,
--the builder that goes, none if no builder is free (once until one goes); no line if a radar reaches it
function TacticTM:leakRadar(LEAK, frame)
	local x, z = LEAK.blobX, LEAK.blobZ
	local builder, covered = self.ai.builderstm:LeakRadar(x, z, LEAK.pointX, LEAK.pointZ)
	local none = not covered and not builder
	if covered or none and LEAK.radarNone or not DebugGM.BLACKBOX then
		LEAK.radarNone = none
		return
	end
	LEAK.radarNone = none
	local i = self.ai.gridgm:RawPosToIndex(x, z) or 0
	local text = "event=radar key=%d x=%d z=%d cell=%d unit=%s"
	local unit = builder and tostring(builder.id) or "none"
	DebugGM.BB(frame, self.teamId, "leak", string.format(text, LEAK.key, x, z, i, unit))
end

--the leak n ends (how: gone, home, killed, unseen, noline): its post goes, its units go back to the front; a line leak,
--with its blob, its units still there, the ones dead in it, and hits if the blob, when it was last there, had just hit
--a building or a builder of ours (EnemyAM:HitsOurs)
function TacticTM:leakEnd(n, how, frame)
	local LEAK = table.remove(self.LEAKS, n)
	self.ai.signalsam:SetInterceptors(self.teamId, LEAK.blobId, 0, 0) --out of the account of the alliance (order 84)
	local left = DebugGM.BLACKBOX and self.ai.militarytm:interceptLeft(LEAK.key) or 0
	local killed, lost = self.ai.militarytm:interceptOver(LEAK)
	LEAK.killed, LEAK.lost = LEAK.killed + killed, LEAK.lost + lost
	if DebugGM.BLACKBOX then
		local text = "event=end key=%d how=%s x=%d z=%d passed=%s units=%d frames=%d killed=%d lost=%d"
			.. " blob=%d left=%d dead=%d hits=%s"
		local passed = LEAK.passed and "yes" or "no"
		local line = string.format(
			text,
			LEAK.key,
			how,
			LEAK.blobX,
			LEAK.blobZ,
			passed,
			LEAK.units,
			frame - LEAK.frame,
			LEAK.killed,
			LEAK.lost,
			LEAK.blobId,
			left,
			LEAK.dead,
			LEAK.hits and "yes" or "no"
		)
		DebugGM.BB(frame, self.teamId, "leak", line)
	end
end

--"[SGO bb] <frame> <team> leak event=start key=-2 x=1500 z=2300 enemies=2 metal=120 seen=yes passed=no force=270
--stake=120 blob=12" (passed=call: called by a commander that flees, order 87), with nobody on it too: the units of the
--blob (seen and dots), its metal, seen (a unit seen) or radar, the metal of the interceptors (order 65), the metal
--of the blob that shoots, that they are weighed on, its ID
function TacticTM:leakStart(LEAK, BLOB, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local text = "event=start key=%d x=%d z=%d enemies=%d metal=%d seen=%s passed=%s force=%d stake=%d blob=%d"
	local line = string.format(
		text,
		LEAK.key,
		LEAK.blobX,
		LEAK.blobZ,
		blobUnits(BLOB),
		BLOB.metal,
		BLOB.KNOWN.count > 0 and "yes" or "radar",
		LEAK.called and "call" or LEAK.passed and "yes" or "no",
		self.ai.militarytm.INTERCEPTORS.force,
		EnemyAM.ArmedMetal(BLOB),
		BLOB.id
	)
	DebugGM.BB(frame, self.teamId, "leak", line)
end
