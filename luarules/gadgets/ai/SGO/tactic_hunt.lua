--the hunt of the army (order 54, pandaro: intercept what is seen coming, the bases must never be reached at cost 0),
--methods of TacticTM (order 90, once in MilitaryTM): which enemy groups are hunted, with how much force, where
--it stands, when it attacks and ends. Who goes: MilitaryTM (military_hunt.lua), that asks here, at the start
--of its turn (huntLook). A hunt (HUNT) is written here only: MilitaryTM gives the units that went (HuntGrew),
--what its line killed and lost (huntOver, HuntLineGone).
--Hunted (order 71, pandaro): every blob of the ground of EnemyAM (seen or on the radar, one scout too) that passed our
--line (TacticTM:BehindLine), not one that comes: the line of the army does for it. One hunt a blob for a team, from the
--turn it is seen, with nobody free too: who comes free later goes. Order 84
--(pandaro: one leak, and all the teams step in): a blob past the line of the alliance (BehindLine is on the line of the
--alliance, but for the points of the push and of the commander of an ally, that move only its own: order 95), of every
--lane; the metal and the number of the hunters of all the teams on a blob add up
--(SignalsAM:SetHunters, Hunters), so that two teams do not send twice each. With how much force (huntEnough): the metal of
--the hunters HUNT_TIMES the stake or more, the metal of the blob that shoots, seen and guessed (EnemyAM.ArmedMetal: a
--builder alone does not call half the front), and their number HUNT_TIMES its units, armed or not, or more (order 84), and
--not one more (order 65, pandaro: twice the metal estimated; before, an estimate a bit over 1).
--Attack or stand (pandaro: while they are weak they go to the point where the enemy would go, strong enough they go
--at it; huntControl): r, the force of the hunters assigned of the alliance over the one that attacks where the group is
--(huntRatio): 0 at our start, at once with who is there, HUNT_TIMES from the middle of the map on. The post goes from the
--finished building of the alliance closest to the group (huntPoint), at 0, to the group, at 1 (order 84, pandaro: by a
--gradient, not a yes or no), never beyond our line; under 1 they stand (HuntStands): their line calls nobody on the
--enemy, and lets go who it had called. The group lost: at that building (order 84, pandaro: in a cone of shadow the
--hunters stand on the point of their base closest to the last sight), and they fight what comes as every line.
--Who is in a hunt stays in it (pandaro: who is called on a point stays there). It ends
--(order 84, pandaro: only with the enemy dead or out of our territory) when all the units marked of the prey are dead
--(killed: huntMark), or it is no more past the line, nor hitting our things (home, huntWanted); the reviewer: lost, when
--where it was last is in our sight or on our radar and empty (gone; it takes it again if it comes back), a fact, not a
--time; or lost with nobody in the hunt (unseen: no radar is made for it); then the post goes and its units go back to the
--front. A blob gone with another one on the cell where it was last, not hunted, is the same group under another name (order 54ter): the hunt
--follows it. Order 68: the blob lost, a radar that reaches where it was last if none does (order 84: at every turn, not
--once; huntRadar).
--Order 87 (pandaro: the units are the defence of the commander): the commander that flees with the army ahead of it calls
--it (HuntCall): the blob of the ground closest to it (the reviewer), of the ones with a mobile enemy that may fire at it
--(order 95, ControlAM:BlobFiring), with none no call, is hunted as one past the line, even if it is not
--(huntWanted), by the rules above; till those end the hunt, or the flight is over (home). The lab makes nothing more
--for it (HuntGap: only past the line). In the line hunt event=start passed=call.
--A line hunt in the black box at the start, at every control (event=control, why stand, attack or lost, with r and
--the post), at the end, and when nobody goes to a blob to hunt (event=none, huntNone); who
--goes: event=go (MilitaryTM:huntGo). Order 70 (the black box only, the game does not change): at the
--control why=lost how many of the units of the prey are alive, in the los, on the radar, ghosts, in another blob

local HUNT_TIMES = 2 --the metal of the hunters, times the armed one of the blob, from which no more go (order 65, pandaro)
local MIDDLE = 0.5 --p of the middle of the map (ControlAM:FootPart): from there on the hunt attacks at HUNT_TIMES
local FIRST_KEY = -3 --the post of the first hunt: the army 0, a building -1, who goes to the army -2 (military_escort.lua)

local HUGE = math.huge

local function blobUnits(BLOB) --the units of the blob, seen and dots (as the line start)
	return BLOB.KNOWN.count + BLOB.GUESS.count
end

function TacticTM:initHunt()
	self.HUNTS = {} ---@type table[] the hunts going, in order of start
	self.nextHunt = FIRST_KEY ---@type integer the post of the next hunt
	self.HUNT_LACK = {} ---@type table<integer, true?> blob id -> its hunters of the alliance are not enough (order 84)
	self.CALLS = {} ---@type table<integer, integer?> commander that flees -> the blob it calls the army on (order 87)
end

--order 87: the commander unitID, that flees at x, z, calls the army on the blob of the ground closest to it that may fire
--at it (order 95, ControlAM:BlobFiring): true, false without one; without x its flight is over, no more call
function TacticTM:HuntCall(unitID, x, z)
	local BLOB = x and self.ai.controlam:BlobFiring(x, z)
	self.CALLS[unitID] = BLOB and BLOB.id or nil
	return BLOB ~= nil
end

function TacticTM:huntCalled(blobId) --a commander that flees calls the army on the blob (order 87)
	for _, id in pairs(self.CALLS) do
		if id == blobId then
			return true
		end
	end
	return false
end

--the blob is one to hunt: past our line, or called (order 87), or already hunted (HUNT, nil: not) and still hitting our
--things (EnemyAM:HitsOurs): the line that falls back behind it, with what it destroyed, does not send it home
function TacticTM:huntWanted(BLOB, HUNT)
	return self:BehindLine(BLOB.POS.x, BLOB.POS.z)
		or self:huntCalled(BLOB.id)
		or HUNT ~= nil and self.ai.enemyam:HitsOurs(BLOB)
end

--the hunt goes to BLOB (its own, or the one with a new name, huntNext): the call follows it (order 87); its place, and
--whether it is hunted only for the call
function TacticTM:huntBlob(HUNT, BLOB)
	for unitID, id in pairs(self.CALLS) do
		if id == HUNT.blobId then
			self.CALLS[unitID] = BLOB.id
		end
	end
	local x, z = BLOB.POS.x, BLOB.POS.z
	HUNT.blobId, HUNT.blobX, HUNT.blobZ, HUNT.x, HUNT.z = BLOB.id, x, z, x, z
	HUNT.passed = self:huntWanted(BLOB, HUNT)
	HUNT.called = not self:BehindLine(x, z) and self:huntCalled(BLOB.id)
	HUNT.hits = DebugGM.BLACKBOX and self.ai.enemyam:HitsOurs(BLOB) --for the line event=end only
end

--the hunts going are looked at (they end, or their post moves), then a hunt for every blob past the line, of every
--lane of the alliance (order 84), or called (order 87), with none, and the units of every hunt (huntUnits); with no
--line, every hunt ends and none starts
function TacticTM:huntLook(frame)
	local militarytm = self.ai.militarytm
	local enemyam, HUNTS = self.ai.enemyam, self.HUNTS
	local _, _, fronts = self:Line()
	self:huntLacks()
	for n = #HUNTS, 1, -1 do
		local HUNT = HUNTS[n]
		local BLOB = enemyam:BlobByID(HUNT.blobId) or self:huntNext(HUNT)
		if BLOB then
			self:huntBlob(HUNT, BLOB)
			self:huntMark(HUNT, BLOB)
		end
		local how = (fronts == 0 and "noline")
			or (not BLOB and self:huntKilled(HUNT) and "killed")
			or (not BLOB and self:huntEmpty(HUNT) and "gone")
			or (BLOB and not HUNT.passed and "home")
			or (HUNT.called and not self:huntCalled(HUNT.blobId) and "home") --lost, and the flight is over (order 87)
			or (not BLOB and HUNT.members == 0 and "unseen")
		if how then
			self:huntEnd(n, how, frame)
		else
			if not BLOB then
				self:huntControl(HUNT, frame)
			end
		end
	end
	if fronts == 0 then
		return
	end
	for _, BLOB in ipairs(enemyam:Blobs("G")) do
		local HUNT = self:huntOf(BLOB.id)
		if not HUNT and self:huntWanted(BLOB) then --of every lane of the alliance (order 84)
			HUNT = { key = self.nextHunt, frame = frame, units = 0, killed = 0, lost = 0, dead = 0 }
			self:huntBlob(HUNT, BLOB)
			HUNT.IDS, HUNT.idCount = {}, 0
			self:huntMark(HUNT, BLOB)
			self.nextHunt = self.nextHunt - 1
			HUNTS[#HUNTS + 1] = HUNT
		end
		if HUNT then
			HUNT.members = militarytm:huntUnits(HUNT, BLOB, frame) --it grows only under the metal
			self:huntNone(HUNT, BLOB, frame)
			self:huntControl(HUNT, frame, BLOB)
		end
	end
end

--the force of so many units, of so much metal, on the blob: the lowest of their metal over its armed metal and of their
--number over its units (HUGE with nothing to weigh). The one account of it, metal against metal
function TacticTM:huntForce(BLOB, metal, count)
	local stake, units = EnemyAM.ArmedMetal(BLOB), blobUnits(BLOB)
	return math.min(stake > 0 and metal / stake or HUGE, units > 0 and count / units or HUGE)
end

--order 84: the blobs past the line whose hunters of the alliance are not enough (SignalsAM:Hunters), in HUNT_LACK
function TacticTM:huntLacks()
	local LACK, enemyam, signalsam = self.HUNT_LACK, self.ai.enemyam, self.ai.signalsam
	for id in pairs(LACK) do
		LACK[id] = nil
	end
	for _, BLOB in ipairs(enemyam:Blobs("G")) do
		local metal, count = signalsam:Hunters(BLOB.id)
		if self:huntForce(BLOB, metal, count) < HUNT_TIMES and self:huntWanted(BLOB, self:huntOf(BLOB.id)) then
			LACK[BLOB.id] = true
		end
	end
end

--the black box only: after huntUnits, a hunt with nobody in it, once for every change of why, till one goes: "[SGO bb]
--<frame> <team> hunt event=none blob=12 x=640 z=384 enemies=1 metal=54 stake=54 why=back push=0 back=3 elsewhere=0
--unreach=0 other=2": why allies, the hunters of the other teams are enough (SignalsAM:Hunters), else the one of the units
--that do not go (MilitaryTM:huntWhyNone)
function TacticTM:huntNone(HUNT, BLOB, frame)
	if HUNT.members > 0 or not DebugGM.BLACKBOX then
		HUNT.noneWhy = nil
		return
	end
	local why, units = self.ai.militarytm:huntWhyNone()
	local metal, count = self.ai.signalsam:Hunters(BLOB.id)
	why = self:huntEnough(BLOB, metal, count) and "allies" or why
	if why == HUNT.noneWhy then
		return
	end
	HUNT.noneWhy = why
	local text = "event=none blob=%d x=%d z=%d enemies=%d metal=%d stake=%d why=%s%s"
	local x, z, stake = BLOB.POS.x, BLOB.POS.z, EnemyAM.ArmedMetal(BLOB)
	local line = string.format(text, BLOB.id, x, z, blobUnits(BLOB), BLOB.metal, stake, why, units)
	DebugGM.BB(frame, self.teamId, "hunt", line)
end

--order 84 (pandaro: the lab makes up to fill the gap between 2 and 4 times the stake, counting the units already in the
--hunt): of the blobs past the line in our lane (TacticTM:InLane: the territory of the team, and its border with
--another, ControlAM), the one with the largest gap, 2 x HUNT_TIMES its armed metal - the metal of the hunters of the alliance
--on it - the metal of the raiders made for it (SignalsAM:Hunters). Its id, the gap and the key of our hunt of it (0 if
--none); nil, 0, 0 if no gap is over 0 (LabsTM): so for a blob with nothing that shoots
function TacticTM:HuntGap()
	local enemyam, signalsam = self.ai.enemyam, self.ai.signalsam
	local best, most = nil, 0 ---@type integer?, number
	for _, BLOB in ipairs(enemyam:Blobs("G")) do
		local x, z = BLOB.POS.x, BLOB.POS.z
		local metal, _, ordered = signalsam:Hunters(BLOB.id)
		local gap = 2 * HUNT_TIMES * EnemyAM.ArmedMetal(BLOB) - metal - ordered
		if gap > most and self:BehindLine(x, z) and self:InLane(x, z) then
			best, most = BLOB.id, gap
		end
	end
	local HUNT = best and self:huntOf(best)
	return best, most, HUNT and HUNT.key or 0
end

--order 71: all the units marked of the prey are dead (none marked: no)
function TacticTM:huntKilled(HUNT)
	if HUNT.idCount == 0 then
		return false
	end
	local enemyam = self.ai.enemyam
	for n = 1, HUNT.idCount do
		if enemyam:Alive(HUNT.IDS[n]) then
			return false
		end
	end
	return true
end

--the blob on the cell where the blob of the hunt was last, if no hunt has it (the same group under another name); nil
function TacticTM:huntNext(HUNT)
	local i = self.ai.gridgm:RawPosToIndex(HUNT.blobX, HUNT.blobZ)
	local BLOB = i and self.ai.enemyam:BlobAt("G", i)
	if BLOB and not self:huntOf(BLOB.id) then
		return BLOB
	end
	return nil
end

--the enemy units of the ground in the cells of the blob, their IDs in HUNT.IDS (used again), HUNT.idCount of them:
--what the hunt hunts, to see if the blob lost is its units dead (huntKilled, order 71), gone or only the blob made again
function TacticTM:huntMark(HUNT, BLOB)
	local IDS, count, enemyam = HUNT.IDS, 0, self.ai.enemyam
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
	HUNT.idCount = count
end

--what became of the IDs marked, for the line control why=lost: " ids=N alive=N los=N radar=N ghost=N inblob=N other=ID"
--(alive: not dead; los, radar, ghost: the set of EnemyAM; inblob: in a blob of the ground now, other: the one with
--most of them, 0 if none; out: alive and in no set, the pile or gone from our sight)
function TacticTM:huntLostText(HUNT)
	local enemyam = self.ai.enemyam
	local alive, los, radar, ghost, inblob, out = 0, 0, 0, 0, 0, 0
	local PER, other, most = {}, 0, 0 --once a hunt: a table is fine
	for n = 1, HUNT.idCount do
		local id = HUNT.IDS[n]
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
	return string.format(text, HUNT.idCount, alive, los, radar, ghost, inblob, other, out)
end

function TacticTM:huntOf(blobId) --the hunt of the blob, nil if none
	for _, HUNT in ipairs(self.HUNTS) do
		if HUNT.blobId == blobId then
			return HUNT
		end
	end
	return nil
end

function TacticTM:HuntAt(key) --the hunt of the post key, nil if none
	for _, HUNT in ipairs(self.HUNTS) do
		if HUNT.key == key then
			return HUNT
		end
	end
	return nil
end

--added units of MilitaryTM went to the hunt (huntUnits); at its first turn, that has no post yet, the line event=start
function TacticTM:HuntGrew(HUNT, BLOB, added, frame)
	HUNT.units = HUNT.units + added
	if not HUNT.control then
		self:huntStart(HUNT, BLOB, frame)
	end
end

--a line of a hunt with no unit left (MilitaryTM:turnLines): what it killed and lost stays with the hunt
function TacticTM:HuntLineGone(LINE)
	local HUNT = self:HuntAt(LINE.anchor)
	if HUNT then
		HUNT.killed, HUNT.lost = HUNT.killed + LINE.killedAll, HUNT.lost + LINE.lostAll
	end
end

--the black box only: a unit of the hunt of the post key is dead (MilitaryTM:HuntDead)
function TacticTM:HuntLost(key)
	local HUNT = self:HuntAt(key)
	if HUNT then
		HUNT.dead = HUNT.dead + 1
	end
end

--so many hunters, of so much metal, are enough for the blob (order 84, pandaro: against a small unit one big alone does
--not do, it runs away): their force on it (huntForce) is HUNT_TIMES or more, with one hunter at least
function TacticTM:huntEnough(BLOB, metal, count)
	return count > 0 and self:huntForce(BLOB, metal, count) >= HUNT_TIMES
end

--order 84 (the reviewer: the lost enemy that never dies): where the blob was last is in our sight or on our radar now
--(ScoutedAM:Known) and no blob of the ground is there: it is not there
function TacticTM:huntEmpty(HUNT)
	local i = self.ai.gridgm:RawPosToIndex(HUNT.blobX, HUNT.blobZ)
	return i ~= nil and self.ai.scoutedam:Known(i, 0) and not self.ai.enemyam:BlobAt("G", i)
end

--r: the force of the hunters assigned of the alliance on the blob (huntForce) over the one that attacks where the blob
--is, need: HUNT_TIMES x p / MIDDLE (pandaro: 0 in our base, at once with who is there; HUNT_TIMES at the middle), no more
--than HUNT_TIMES past the middle: no more hunters are sent; 1 at most, 0 with no hunter; and need
function TacticTM:huntRatio(BLOB)
	local metal, count = self.ai.signalsam:Hunters(BLOB.id)
	local i = self.ai.gridgm:RawPosToIndex(BLOB.POS.x, BLOB.POS.z)
	local p = i and self.ai.controlam:FootPart(i) or MIDDLE --nil without the starts
	local need = HUNT_TIMES * math.min(p / MIDDLE, 1)
	if count == 0 then
		return 0, need
	end
	return need > 0 and math.min(self:huntForce(BLOB, metal, count) / need, 1) or 1, need
end

--where the hunters stand while they are weak (pandaro: where the enemy would go; the reviewer: our finished building
--closest to it): of the alliance, closest to x, z; nil if none
function TacticTM:huntPoint(x, z)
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

--where the hunt stands, at every turn (see the top): HUNT.control, attack with r 1, stand under it, lost without BLOB; the
--post, r of the way from the point (huntPoint) to the blob, neither beyond the line (order 90). At a change of why its
--units take their new place at once (lineX); a line hunt event=control at a change of why or of r, or once the post
--moved (huntMoved)
function TacticTM:huntControl(HUNT, frame, BLOB)
	local militarytm = self.ai.militarytm
	local r, need = 0, 0
	if BLOB then
		r, need = self:huntRatio(BLOB)
	end
	local why = not BLOB and "lost" or r >= 1 and "attack" or "stand"
	local x, z = self:huntPoint(HUNT.blobX, HUNT.blobZ)
	x, z = self:MayGo(nil, x or HUNT.blobX, z or HUNT.blobZ)
	local toX, toZ = self:MayGo(nil, HUNT.blobX, HUNT.blobZ)
	HUNT.pointX, HUNT.pointZ = x, z
	HUNT.controlX, HUNT.controlZ = x + r * (toX - x), z + r * (toZ - z)
	if why == "lost" then --at every turn (order 84): till it is made
		self:huntRadar(HUNT, frame)
	end
	local text = string.format("%.2f need=%.2f", r, need)
	local changed = why ~= HUNT.control
	if changed then
		HUNT.control = why
		militarytm:newPlaces(militarytm.LINES[HUNT.key])
	end
	if changed or text ~= HUNT.ratioText or self:huntMoved(HUNT) then
		HUNT.ratioText = text
		self:huntControlLine(HUNT, why, text, frame)
	end
end

function TacticTM:HuntStands(key) --the hunt of the post key is weak on its blob: its line attacks nobody (huntControl)
	local HUNT = self:HuntAt(key)
	return HUNT ~= nil and HUNT.control == "stand"
end

--the black box only: the post of the hunt is farther than MilitaryTM.LINE_MOVE from the one last written
function TacticTM:huntMoved(HUNT)
	local move = MilitaryTM.LINE_MOVE
	return DebugGM.BLACKBOX
		and Toolbox.DistanceSquared(HUNT.controlX, HUNT.controlZ, HUNT.saidX, HUNT.saidZ) > move * move
end

--"[SGO bb] <frame> <team> hunt event=control key=-3 x=292 z=242 why=stand r=0.50 need=1.20 postx=338 postz=313 bx=384
--bz=384": the point, why, r, the force that attacks there (huntRatio), the post and the place of the blob, the last one if
--it is lost; why=lost with huntLostText
function TacticTM:huntControlLine(HUNT, why, ratio, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	HUNT.saidX, HUNT.saidZ = HUNT.controlX, HUNT.controlZ
	local text = "event=control key=%d x=%d z=%d why=%s r=%s postx=%d postz=%d bx=%d bz=%d"
	local line = string.format(
		text,
		HUNT.key,
		HUNT.pointX,
		HUNT.pointZ,
		why,
		ratio,
		HUNT.controlX,
		HUNT.controlZ,
		HUNT.blobX,
		HUNT.blobZ
	)
	line = why == "lost" and line .. self:huntLostText(HUNT) or line
	DebugGM.BB(frame, self.teamId, "hunt", line)
end

--order 68 (pandaro: «if they vanish, cover the area with a radar»): the blob of the hunt lost, a radar that reaches
--where it was last if none does (BuildersTM:HuntRadar; order 84: that place, not the post; near the building
--of the post, huntPoint, of an ally too), asked at every turn while it is lost: no builder free, or the builder dead, it is asked
--again. "[SGO bb] <frame> <team> hunt event=radar key=-3 x=292 z=370 cell=6 unit=20": where it was last, the builder
--that goes, none if no builder is free (once until one goes); no line if a radar reaches it
function TacticTM:huntRadar(HUNT, frame)
	local x, z = HUNT.blobX, HUNT.blobZ
	local builder, covered = self.ai.builderstm:HuntRadar(x, z, HUNT.pointX, HUNT.pointZ)
	local none = not covered and not builder
	if covered or none and HUNT.radarNone or not DebugGM.BLACKBOX then
		HUNT.radarNone = none
		return
	end
	HUNT.radarNone = none
	local i = self.ai.gridgm:RawPosToIndex(x, z) or 0
	local text = "event=radar key=%d x=%d z=%d cell=%d unit=%s"
	local unit = builder and tostring(builder.id) or "none"
	DebugGM.BB(frame, self.teamId, "hunt", string.format(text, HUNT.key, x, z, i, unit))
end

--the hunt n ends (how: gone, home, killed, unseen, noline): its post goes, its units go back to the front; a line hunt,
--with its blob, its units still there, the ones dead in it, and hits if the blob, when it was last there, had just hit a
--building or a builder of ours (EnemyAM:HitsOurs)
function TacticTM:huntEnd(n, how, frame)
	local HUNT = table.remove(self.HUNTS, n)
	self.ai.signalsam:SetHunters(self.teamId, HUNT.blobId, 0, 0) --out of the account of the alliance (order 84)
	local left = DebugGM.BLACKBOX and self.ai.militarytm:huntLeft(HUNT) or 0
	local killed, lost = self.ai.militarytm:huntOver(HUNT)
	HUNT.killed, HUNT.lost = HUNT.killed + killed, HUNT.lost + lost
	if DebugGM.BLACKBOX then
		local text = "event=end key=%d how=%s x=%d z=%d passed=%s units=%d frames=%d killed=%d lost=%d"
			.. " blob=%d left=%d dead=%d hits=%s"
		local passed = HUNT.passed and "yes" or "no"
		local line = string.format(
			text,
			HUNT.key,
			how,
			HUNT.x,
			HUNT.z,
			passed,
			HUNT.units,
			frame - HUNT.frame,
			HUNT.killed,
			HUNT.lost,
			HUNT.blobId,
			left,
			HUNT.dead,
			HUNT.hits and "yes" or "no"
		)
		DebugGM.BB(frame, self.teamId, "hunt", line)
	end
end

--"[SGO bb] <frame> <team> hunt event=start key=-2 x=1500 z=2300 enemies=2 metal=120 seen=yes passed=no force=270
--stake=120 blob=12" (passed=call: hunted for a commander that flees, order 87), nobody in it too: the units of the blob
--(seen and dots), its metal, seen (a unit seen) or radar, the hunt point, the metal of the hunters (order 65), the metal
--of the blob that shoots, that they are weighed on, its ID
function TacticTM:huntStart(HUNT, BLOB, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local text = "event=start key=%d x=%d z=%d enemies=%d metal=%d seen=%s passed=%s force=%d stake=%d blob=%d"
	local line = string.format(
		text,
		HUNT.key,
		HUNT.x,
		HUNT.z,
		blobUnits(BLOB),
		BLOB.metal,
		BLOB.KNOWN.count > 0 and "yes" or "radar",
		HUNT.called and "call" or HUNT.passed and "yes" or "no",
		self.ai.militarytm.HUNTERS.force,
		EnemyAM.ArmedMetal(BLOB),
		BLOB.id
	)
	DebugGM.BB(frame, self.teamId, "hunt", line)
end
