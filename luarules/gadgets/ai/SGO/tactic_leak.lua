--the leaks (order 54, pandaro: intercept what is seen coming, the bases must never be reached at cost 0), methods of
--TacticTM: which enemy groups are past our line, where they are, when each is over. Who answers is the group of raiders of
--the team, never the line (order 112, pandaro): its size, which leak it goes to and where it waits are in
--tactic_guard.lua; how it goes there in military_intercept.lua. MilitaryTM asks here at the start of its turn (leakLook).
--A leak (LEAK, order 71, pandaro): every blob of the ground of EnemyAM (seen or on the radar, one scout too) that passed
--our line (TacticTM:BehindLine), in any section of the alliance (order 84), not one that comes: the line of the army does
--for it. One leak a blob for a team, from the turn it is seen past the line, whether somebody goes or not.
--Who hunts it goes, each on its own, to where it meets the group (order 107, pandaro: go, and that is all: LeakPrey,
--MilitaryTM:huntPlaces), never beyond our line. The group lost: at the finished building of the alliance closest to it
--(leakPoint; order 84, pandaro: in a cone of shadow the group stands on the point of their base closest to the last
--sight), and they fight what comes as every line. It ends
--(order 84, pandaro: only with the enemy dead or out of our territory) when all the units marked of the group are dead
--(killed: leakMark), or none of them is still past the line, nor its blob hits our things (home, leakBlob); a blob that
--joins the ones at the front has its centre there: who came in is still the leak (leakInside); the reviewer: lost, when
--where it was last is in our sight or on our radar and empty (gone; it is one again if it comes back), a fact, not a
--time; or lost with nobody on the leak (unseen: no radar is made for it). A blob gone with another one on the cell where
--it was last, not a leak yet, is the same group under another name (order 54ter): the leak follows it. Order 68: the
--blob lost, a radar that reaches where it was last if none does (order 84: at every turn, not once; leakRadar).
--A line leak in the black box at the start, at every post (event=post, why attack or lost, and the
--post), when it comes closer to our base than to the line (event=inbase), at the end; who
--goes: event=hunt, the group (tactic_guard.lua), and event=go, each unit (MilitaryTM:interceptGo). Order 70 (the black
--box only, the game does not change): at the
--post why=lost how many of the units of the group are alive, in the los, on the radar, ghosts, in another blob

local FIRST_KEY = -3 --the key of the first leak in the black box; the next ones go down
local GUARD_KEY = Toolbox.GUARD_KEY

local HUGE = math.huge

local function blobUnits(BLOB) --the units of the blob, seen and dots (as the line start)
	return BLOB.KNOWN.count + BLOB.GUESS.count
end

function TacticTM:initLeaks()
	self.LEAKS = {} ---@type table[] the leaks, in order of start
	self.nextLeak = FIRST_KEY ---@type integer the key of the next leak
end

--the leak is BLOB (its own, or the one with a new name, leakNext): its place, and its units marked. passed: its centre is
--past our line, or, with the centre out of it, some of its units still are (inside: they are the leak, not the whole
--blob), or it still hits our things (EnemyAM:HitsOurs): the line that falls back behind it, with what it destroyed, does
--not send it home
function TacticTM:leakBlob(LEAK, BLOB)
	local x, z, IN, inX, inZ = BLOB.POS.x, BLOB.POS.z, nil, nil, nil
	LEAK.passed = self:BehindLine(x, z)
	if not LEAK.passed then
		IN, inX, inZ = self:leakInside(LEAK, BLOB)
		BLOB, x, z = IN or BLOB, inX or x, inZ or z
		LEAK.passed = IN ~= nil or self.ai.enemyam:HitsOurs(BLOB)
	end
	LEAK.inside = IN ~= nil
	LEAK.blobId, LEAK.blobX, LEAK.blobZ = BLOB.id, x, z
	LEAK.hits = DebugGM.BLACKBOX and self.ai.enemyam:HitsOurs(BLOB) --for the line event=end only
	if LEAK.passed and not IN then
		self:leakMark(LEAK, BLOB)
	end
end

--the units marked of the leak that are still past our line, seen or remembered, and not in the blob of another leak: from
--now on only they are marked. Their blob (BLOB if one is in it) and their middle; nil if none
function TacticTM:leakInside(LEAK, BLOB)
	local enemyam, IDS = self.ai.enemyam, LEAK.IDS
	local IN, count, sumX, sumZ = nil, 0, 0, 0 ---@type table?, integer, number, number
	for n = 1, LEAK.idCount do
		local id = IDS[n]
		local ENEMY = enemyam:Alive(id) and (enemyam.ENEMIES[id] or enemyam.MEMORY[id])
		local OWN = ENEMY and ENEMY.INDEX and not ENEMY.out and enemyam:BlobAt("G", ENEMY.INDEX)
		local OTHER = OWN and self:leakOf(OWN.id)
		if OWN and (not OTHER or OTHER == LEAK) and self:BehindLine(ENEMY.x, ENEMY.z) then
			count, sumX, sumZ = count + 1, sumX + ENEMY.x, sumZ + ENEMY.z
			IDS[count] = id
			IN = IN == BLOB and BLOB or OWN
		end
	end
	if not IN then
		return nil
	end
	LEAK.idCount = count
	return IN, sumX / count, sumZ / count
end

--the leaks are looked at (they end, or their post moves), then a leak for every blob past the line, of every section of
--the alliance (order 84); then the group of raiders (guardLook); with no line, every leak ends and none starts
function TacticTM:leakLook(frame)
	local enemyam, LEAKS = self.ai.enemyam, self.LEAKS
	local _, _, fronts = self:Line()
	local _, _, guards = self.ai.militarytm:GuardMiddle()
	for n = #LEAKS, 1, -1 do
		local LEAK = LEAKS[n]
		local BLOB = enemyam:BlobByID(LEAK.blobId) or self:leakNext(LEAK)
		if BLOB then
			self:leakBlob(LEAK, BLOB)
		end
		local how = (fronts == 0 and "noline")
			or (not (BLOB and LEAK.passed) and self:leakKilled(LEAK) and "killed")
			or (not BLOB and self:leakEmpty(LEAK) and "gone")
			or (BLOB and not LEAK.passed and "home")
			or (not BLOB and (LEAK ~= self.guardTarget or guards == 0) and "unseen")
		if how then
			self:leakEnd(n, how, frame)
		else
			self:leakPost(LEAK, frame, BLOB)
		end
	end
	if fronts > 0 then
		for _, BLOB in ipairs(enemyam:Blobs("G")) do
			if not self:leakOf(BLOB.id) and self:BehindLine(BLOB.POS.x, BLOB.POS.z) then
				self:leakNew(BLOB, frame)
			end
		end
	end
	self:guardLook(fronts, frame)
end

function TacticTM:leakNew(BLOB, frame) --a leak starts
	local LEAK = { key = self.nextLeak, frame = frame, units = 0, killed = 0, lost = 0, dead = 0 }
	LEAK.IDS, LEAK.idCount, LEAK.HAD = {}, 0, {}
	self:leakBlob(LEAK, BLOB)
	self.nextLeak = self.nextLeak - 1
	self.LEAKS[#self.LEAKS + 1] = LEAK
	self:leakStart(LEAK, BLOB, frame)
	self:leakPost(LEAK, frame, BLOB)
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
--who the leak is, to see if the blob lost is its units dead (leakKilled, order 71), gone or only the blob made again. LEAK:
--or the target of a line in a fight (MilitaryTM:aimLine)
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
			if DebugGM.BLACKBOX and not LEAK.HAD[ENEMY.id] then --what it had destroyed before it was of the leak
				local had, metal = self.ai.damageam:Destroyed(ENEMY.id)
				LEAK.HAD[ENEMY.id] = { count = had, metal = metal }
			end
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

--the line of the group with no unit left (MilitaryTM:turnLines): what it killed and lost stays with its leak
function TacticTM:LeakLineGone(LINE)
	local LEAK = LINE.anchor == GUARD_KEY and self.guardTarget
	if LEAK then
		LEAK.killed, LEAK.lost = LEAK.killed + LINE.killedAll, LEAK.lost + LINE.lostAll
	end
end

--order 84 (the reviewer: the lost enemy that never dies): where the blob was last is in our sight or on our radar now
--(ScoutedAM:Known) and no blob of the ground is there: it is not there
function TacticTM:leakEmpty(LEAK)
	local i = self.ai.gridgm:RawPosToIndex(LEAK.blobX, LEAK.blobZ)
	return i ~= nil and self.ai.scoutedam:Known(i) and not self.ai.enemyam:BlobAt("G", i)
end

--where our group stands with the enemy lost: the finished building of the alliance closest to x, z; nil if none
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

--the point of a lost leak: the building (leakPoint), where the blob was last with none; never beyond the line
function TacticTM:leakStand(LEAK)
	local x, z = self:leakPoint(LEAK.blobX, LEAK.blobZ)
	return self:MayGo(nil, x or LEAK.blobX, z or LEAK.blobZ)
end

--the post of the leak, at every turn (see the top): LEAK.control attack, and the post the blob, or lost without BLOB, and
--the post the point (leakStand); neither beyond the line (order 90). At a change of control its units take their new
--place at once (lineX); a line leak event=post then, or once the post moved (leakMoved)
function TacticTM:leakPost(LEAK, frame, BLOB)
	local militarytm = self.ai.militarytm
	local why = BLOB and "attack" or "lost"
	if BLOB then
		LEAK.controlX, LEAK.controlZ = self:MayGo(nil, LEAK.blobX, LEAK.blobZ)
	else
		LEAK.controlX, LEAK.controlZ = self:leakStand(LEAK)
		self:leakRadar(LEAK, frame) --at every turn (order 84): till it is made
	end
	local changed = why ~= LEAK.control
	if changed then
		LEAK.control = why
		if LEAK == self.guardTarget then
			militarytm:newPlaces(militarytm.LINES[GUARD_KEY])
		end
	end
	if changed or self:leakMoved(LEAK) then
		self:leakPostLine(LEAK, why, frame)
	end
	if BLOB and not LEAK.inBase and self:InPart(LEAK.blobX, LEAK.blobZ) then
		self:leakInBase(LEAK, frame)
	end
end

--the black box only: the leak of ours is closer to our base than to the line now, once: "[SGO bb] <frame> <team> leak
--event=inbase key=-3 blob=12 x=640 z=384 frames=210": how long after its start
function TacticTM:leakInBase(LEAK, frame)
	if DebugGM.BLACKBOX and self:nearBase(self.teamId, LEAK.blobX, LEAK.blobZ) then
		LEAK.inBase = true
		local text = "event=inbase key=%d blob=%d x=%d z=%d frames=%d"
		local line = string.format(text, LEAK.key, LEAK.blobId, LEAK.blobX, LEAK.blobZ, frame - LEAK.frame)
		DebugGM.BB(frame, self.teamId, "leak", line)
	end
end

function TacticTM:LeakPrey(key) --the blob that the units on the post key hunt; nil if they hunt none, or it is lost
	local LEAK = key == GUARD_KEY and self.guardTarget
	return LEAK and LEAK.control == "attack" and self.ai.enemyam:BlobByID(LEAK.blobId) or nil
end

--the black box only: the post of the leak is farther than MilitaryTM.LINE_MOVE from the one last written
function TacticTM:leakMoved(LEAK)
	local move = MilitaryTM.LINE_MOVE
	return DebugGM.BLACKBOX
		and Toolbox.DistanceSquared(LEAK.controlX, LEAK.controlZ, LEAK.saidX, LEAK.saidZ) > move * move
end

--"[SGO bb] <frame> <team> leak event=post key=-3 x=292 z=242 why=attack postx=384 postz=384 bx=384
--bz=384": the point (leakStand), why, the post and the place of the blob, the last one
--if it is lost; why=lost with leakLostText
function TacticTM:leakPostLine(LEAK, why, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	LEAK.saidX, LEAK.saidZ = LEAK.controlX, LEAK.controlZ
	local x, z = self:leakStand(LEAK)
	local text = "event=post key=%d x=%d z=%d why=%s postx=%d postz=%d bx=%d bz=%d"
	local line = string.format(text, LEAK.key, x, z, why, LEAK.controlX, LEAK.controlZ, LEAK.blobX, LEAK.blobZ)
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
	local builder, covered = self.ai.builderstm:LeakRadar(x, z, LEAK.controlX, LEAK.controlZ)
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

--the leak n ends (how: gone, home, killed, unseen, noline): the group on it leaves it, its scout scouts again; a line leak,
--with its blob, the units that went, the ones still there, the ones dead in it, hits if the blob, when it was last there,
--had just hit a building or a builder of ours (EnemyAM:HitsOurs), inbase if it was once closer to our base than to the
--line (only of a leak in our section), and what its units destroyed since (leakDestroyed)
function TacticTM:leakEnd(n, how, frame)
	local LEAK = table.remove(self.LEAKS, n)
	local left = 0
	if LEAK == self.guardTarget then
		local _, _, guards = self.ai.militarytm:GuardMiddle()
		left = guards
		self:guardLeave()
	end
	self.ai.scouttm:ScoutLeaves(LEAK)
	if DebugGM.BLACKBOX then
		local text = "event=end key=%d how=%s x=%d z=%d passed=%s units=%d frames=%d killed=%d lost=%d"
			.. " blob=%d left=%d dead=%d hits=%s inbase=%s destroyed=%d dmetal=%d"
		local destroyed, metal = self:leakDestroyed(LEAK)
		local line = string.format(
			text,
			LEAK.key,
			how,
			LEAK.blobX,
			LEAK.blobZ,
			LEAK.passed and "yes" or "no",
			LEAK.units,
			frame - LEAK.frame,
			LEAK.killed,
			LEAK.lost,
			LEAK.blobId,
			left,
			LEAK.dead,
			LEAK.hits and "yes" or "no",
			LEAK.inBase and "yes" or "no",
			destroyed,
			metal
		)
		DebugGM.BB(frame, self.teamId, "leak", line)
	end
end

--the black box only: how many units and buildings of the teams of SGO died with an enemy of the leak as the last that hit
--them (DamageAM:Destroyed), since that enemy is in the leak, and their metal
function TacticTM:leakDestroyed(LEAK)
	local damageam, count, metal = self.ai.damageam, 0, 0
	for id, HAD in pairs(LEAK.HAD) do
		local nowCount, nowMetal = damageam:Destroyed(id)
		count, metal = count + nowCount - HAD.count, metal + nowMetal - HAD.metal
	end
	return count, metal
end

--"[SGO bb] <frame> <team> leak event=start key=-3 x=1500 z=2300 enemies=2 metal=120 seen=yes passed=yes force=270
--stake=120 blob=12 owners=0,2": the units of the blob (seen and dots), its metal, seen (a unit seen) or radar, the metal
--of our group of raiders, the metal of the blob that shoots, its ID, and the teams whose section it is in (InPartOf)
function TacticTM:leakStart(LEAK, BLOB, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local OWNERS = {} --once a leak: a table is fine
	for _, team in ipairs(self.ai.alliesam.TEAMS) do
		if self:InPartOf(team, LEAK.blobX, LEAK.blobZ) then
			OWNERS[#OWNERS + 1] = tostring(team)
		end
	end
	local text =
		"event=start key=%d x=%d z=%d enemies=%d metal=%d seen=%s passed=%s force=%d stake=%d blob=%d owners=%s"
	local line = string.format(
		text,
		LEAK.key,
		LEAK.blobX,
		LEAK.blobZ,
		blobUnits(BLOB),
		BLOB.metal,
		BLOB.KNOWN.count > 0 and "yes" or "radar",
		LEAK.passed and "yes" or "no",
		(self.ai.militarytm:GuardForce()),
		EnemyAM.ArmedMetal(BLOB),
		BLOB.id,
		#OWNERS > 0 and table.concat(OWNERS, ",") or "-"
	)
	DebugGM.BB(frame, self.teamId, "leak", line)
end

--the black box only: a unit that goes to the leak now: "[SGO bb] <frame> <team> leak event=go key=-3 blob=12 unit=4021
--def=armpw from=mine secs=7.4": why the group goes (mine, closer, inbase: guardChoose), or
--scout, one that goes to see it; the seconds to where the blob is, in a straight line (MilitaryB:SecondsFor)
function TacticTM:leakGo(LEAK, behaviour, from, secs, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local text = "event=go key=%d blob=%d unit=%d def=%s from=%s secs=%.1f"
	local name = behaviour.UNIT.name or "?"
	local line = string.format(text, LEAK.key, LEAK.blobId, behaviour.id, name, from, math.min(secs, 999))
	DebugGM.BB(frame, self.teamId, "leak", line)
end
