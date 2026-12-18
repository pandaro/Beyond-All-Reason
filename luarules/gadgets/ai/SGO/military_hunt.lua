--the hunt of MilitaryTM (order 54, pandaro: intercept what is seen coming, the bases must never be reached at cost 0):
--a post of the lines (military_escort.lua) for every enemy group hunted, in place of the defense of the squad that
--forms. Hunted: every blob of the ground of BlobsAM (seen or on the radar, one scout too) that passed our line
--(BuildingsTM:Passed), or that is closer to its wait point than to the closest start of an enemy team (enemySide) and
--from whose cell a free path goes to a base of the alliance (StaticAM:FreeNext). The wait point: where that path crosses
--the line, on our side (the first cell of the path behind the line); not farther toward it. A blob past the line: the
--blob itself. The hunt is of the team whose lane has that point (BuildingsTM:InLane); one hunt a blob.
--Who goes (huntUnits), the units added one at a time until the metal of the hunters is HUNT_TIMES the metal of the blob
--(seen and guessed) or more, and not one more (order 65, pandaro: twice the metal estimated; before, an estimate a bit
--over 1): first the units of the army never at their place yet (out of the lab: inLine), the ones
--that wait on the line while it pushes (order 59), and all of it while it stands back; then, only for a blob past the line, the ones in the line, the closest first, of at least
--CHASE_SPEED of the speed of the blob. Never the units of the push, from the gather to its end (the army in line
--while it gathers, all of it while it pushes); but with the blob in our base (BuildersTM:InBase) and the others under the
--metal, the ones of the push come the same way, the closest first and fast enough (a line push recall with how
--many came back and how many stay); the push, or the gather, goes on with the others, and ends with none left. Under
--the metal out of the base, none goes; in the base all that may go, as many as they are.
--They go together (order 65): first they gather by MOVE at the place of the hunter closest to the wait point when the
--hunt starts (gatherX, gatherZ), and the hunt goes once GATHER_SHARE of its units are within GATHER_REACH of it, or
--after GATHER_SECONDS (the numbers of the gather of the push, military_escort.lua). A hunt grows by the same rule only
--while it gathers; once gone, no unit more. The post of a hunt is its gather point, then its wait point (the blob, past
--the line), where its units FIGHT (linePlace), and its line fights what comes as every line. It ends when the blob is gone (dead or forgotten: gone), or not past the line and closer to
--its start than to its wait point (home); then the post goes and its units go back to the front. A blob gone with
--another one on the cell where it was last, not hunted, is the same group under another name (order 54ter): the hunt
--follows it. A line hunt in the black box at the start, when it goes from the gather and at the end

local CHASE_SPEED = 0.95 --@tune 0.8 1.1 part of the speed of the blob from which a unit in the line hunts it past the line (order 40)
local HUNT_TIMES = 2 --the metal of the hunters, times the one of the blob, from which no more go (order 65, pandaro)
local FIRST_KEY = -3 --the post of the first hunt: the army 0, a building -1, who waits while the army pushes -2
local FRONT_KEY, WAIT_KEY = 0, -2

local NONE = {} ---@type table[]
local HUGE = math.huge

local function closerFirst(a, b) --the units by huntDistance, the closest first
	return a.huntDistance < b.huntDistance
end

function MilitaryTM:initHunt()
	self.HUNTS = {} ---@type table[] the hunts going, in order of start
	self.nextHunt = FIRST_KEY ---@type integer the post of the next hunt
	self.HUNTERS = { MEMBERS = {}, force = 0 } ---@type table the units of a hunt and their metal (huntKinds)
	self.HUNT_LAB, self.HUNT_LINE, self.HUNT_PUSH = {}, {}, {} ---@type table[], table[], table[] the units by kind
end

-- the target

--the speed of the fastest unit seen in the cells of the blob (0 if none seen)
function MilitaryTM:blobSpeed(BLOB)
	local enemyam, blobsam, grid, speed = self.ai.enemyam, self.ai.blobsam, self.ai.gridgm, 0
	local SIGHT = enemyam.SIGHT
	for n = 1, enemyam:InSight() do
		local SEEN = SIGHT[n]
		local i = grid:RawPosToIndex(SEEN.x, SEEN.z)
		if i and not SEEN.UNIT.isImmobile and blobsam:BlobAt("G", i) == BLOB then
			speed = math.max(speed, SEEN.UNIT.speed or 0)
		end
	end
	return speed
end

--where the hunt of the blob is (see the top): passed (the blob past the line) and x, z; nil if the blob has not passed
--the line and no free path goes from its cell to a base. The path is followed for at most the cells of the grid
function MilitaryTM:huntPoint(BLOB)
	local buildingstm, grid, staticam = self.ai.buildingstm, self.ai.gridgm, self.ai.staticam
	local x, z = BLOB.POS.x, BLOB.POS.z
	if buildingstm:Passed(x, z) then
		return true, x, z
	end
	local i = grid:RawPosToIndex(x, z)
	for _ = 1, i and grid.gridArea or 0 do
		local next = staticam:FreeNext(i)
		if not next then
			return nil
		elseif next < 0 then --in a base: there
			local POS = grid.CELLS[i].POS
			return false, POS.x, POS.z
		end
		i = next
		local POS = grid.CELLS[i].POS
		if buildingstm:Passed(POS.x, POS.z) then
			return false, POS.x, POS.z
		end
	end
	return nil
end

--the blob is closer to the closest start of an enemy team (enemySide) than to x, z
function MilitaryTM:huntHome(BLOB, x, z)
	local homeX, homeZ = self:enemySide(BLOB.POS.x, BLOB.POS.z)
	local home = homeX and Toolbox.DistanceSquared(BLOB.POS.x, BLOB.POS.z, homeX, homeZ) or HUGE
	return home < Toolbox.DistanceSquared(BLOB.POS.x, BLOB.POS.z, x, z)
end

-- the hunts, at the start of the turn (lookPosts), before the posts are made

--the hunts going are looked at (they end, or their post moves), then a hunt for every blob hunted in our lane with none,
--and the units of every hunt (huntUnits); with no line, every hunt ends and none starts
function MilitaryTM:huntLook(frame)
	local _, _, fronts = self.ai.buildingstm:Line()
	local blobsam, HUNTS = self.ai.blobsam, self.HUNTS
	for n = #HUNTS, 1, -1 do --the point of a blob with no free path any more stays where it was
		local HUNT = HUNTS[n]
		local BLOB = blobsam:BlobByID(HUNT.blobId) or self:huntNext(HUNT)
		local passed, x, z = false, HUNT.x, HUNT.z ---@type boolean?, number, number
		if BLOB then
			HUNT.blobId, HUNT.blobX, HUNT.blobZ = BLOB.id, BLOB.POS.x, BLOB.POS.z
			passed, x, z = self:huntPoint(BLOB)
			if passed == nil then
				passed, x, z = false, HUNT.x, HUNT.z
			end
		end
		local how = (fronts == 0 and "noline")
			or (not BLOB and "gone")
			or (not passed and self:huntHome(BLOB, x, z) and "home")
		if how then
			self:huntEnd(n, how, frame)
		else
			HUNT.passed, HUNT.x, HUNT.z = passed, x, z
			self:huntGo(HUNT, frame)
		end
	end
	if fronts == 0 then
		return
	end
	for _, BLOB in ipairs(blobsam:Blobs("G")) do
		local HUNT = self:huntOf(BLOB.id)
		if HUNT then
			if HUNT.gatherX then --it grows only while it gathers (order 65)
				self:huntUnits(HUNT, BLOB, frame)
			end
		else
			local passed, x, z = self:huntPoint(BLOB)
			local hunted = passed or passed == false and not self:huntHome(BLOB, x, z)
			if hunted and self.ai.buildingstm:InLane(x, z) then
				HUNT = { key = self.nextHunt, blobId = BLOB.id, passed = passed, x = x, z = z, frame = frame }
				HUNT.blobX, HUNT.blobZ = BLOB.POS.x, BLOB.POS.z
				HUNT.units, HUNT.killed, HUNT.lost, HUNT.started = 0, 0, 0, false
				if self:huntUnits(HUNT, BLOB, frame) then
					self.nextHunt = self.nextHunt - 1
					HUNTS[#HUNTS + 1] = HUNT
				end
			end
		end
	end
end

--the blob on the cell where the blob of the hunt was last, if no hunt has it (the same group under another name); nil
function MilitaryTM:huntNext(HUNT)
	local i = self.ai.gridgm:RawPosToIndex(HUNT.blobX, HUNT.blobZ)
	local BLOB = i and self.ai.blobsam:BlobAt("G", i)
	if BLOB and not self:huntOf(BLOB.id) then
		return BLOB
	end
	return nil
end

function MilitaryTM:huntOf(blobId) --the hunt of the blob, nil if none
	for _, HUNT in ipairs(self.HUNTS) do
		if HUNT.blobId == blobId then
			return HUNT
		end
	end
	return nil
end

function MilitaryTM:HuntAt(key) --the hunt of the post key, nil if none
	for _, HUNT in ipairs(self.HUNTS) do
		if HUNT.key == key then
			return HUNT
		end
	end
	return nil
end

--the units of the squads that form in the lines, by kind (see the top): in HUNT_LAB, HUNT_LINE (passed: the blob past
--the line; fast enough with speed), HUNT_PUSH (fast enough), the ones that reach x, z, by their distance from it; the
--ones of the hunt key in HUNTERS
function MilitaryTM:huntKinds(key, x, z, speed, passed)
	local LAB, LINE, PUSH, HUNTERS = self.HUNT_LAB, self.HUNT_LINE, self.HUNT_PUSH, self.HUNTERS
	local labs, lines, pushes, hunters, force = 0, 0, 0, 0, 0
	local mapgm, push = self.ai.mapgm, self.pushSpot
	for _, SQUAD in ipairs(self.SQUADS) do
		local free = SQUAD.state == "forming" and not SQUAD.MISSION and not SQUAD.gone and SQUAD.mtype ~= "air"
		for _, behaviour in ipairs(free and SQUAD.MEMBERS or NONE) do
			local post = behaviour.post
			local unitX, unitZ = behaviour:Position()
			if post == key then
				hunters, force = hunters + 1, force + behaviour.UNIT.metalCost
				HUNTERS.MEMBERS[hunters] = behaviour
			elseif post and unitX and not behaviour.wounded and mapgm:Reachable(SQUAD.mtype, unitX, unitZ, x, z) then
				behaviour.huntDistance = Toolbox.DistanceSquared(unitX, unitZ, x, z)
				local front = post == FRONT_KEY
				local fast = speed <= 0 or (behaviour.UNIT.speed or 0) >= CHASE_SPEED * speed
				if push and front or self.gatherX and front and behaviour.inLine then
					if fast then
						pushes = pushes + 1
						PUSH[pushes] = behaviour
					end
				elseif front and (self.backX or not behaviour.inLine) or post == WAIT_KEY then
					labs = labs + 1
					LAB[labs] = behaviour
				elseif front and passed and fast then
					lines = lines + 1
					LINE[lines] = behaviour
				end
			end
		end
	end
	Toolbox.ClearTail(LAB, labs)
	Toolbox.ClearTail(LINE, lines)
	Toolbox.ClearTail(PUSH, pushes)
	Toolbox.ClearTail(HUNTERS.MEMBERS, hunters)
	HUNTERS.force = force
	table.sort(LAB, closerFirst)
	table.sort(LINE, closerFirst)
	table.sort(PUSH, closerFirst)
end

--the hunters with the unit added: their metal is HUNT_TIMES the metal of the blob or more, with one hunter at least
function MilitaryTM:huntEnough(BLOB, behaviour)
	local HUNTERS = self.HUNTERS
	if behaviour then
		HUNTERS.MEMBERS[#HUNTERS.MEMBERS + 1] = behaviour
		HUNTERS.force = HUNTERS.force + behaviour.UNIT.metalCost
	end
	return #HUNTERS.MEMBERS > 0 and HUNTERS.force >= HUNT_TIMES * BLOB.metal
end

--the units of the hunt (see the top), from the units of the lines: true if it has some. They take its post
function MilitaryTM:huntUnits(HUNT, BLOB, frame)
	local speed = HUNT.passed and self:blobSpeed(BLOB) or 0
	self:huntKinds(HUNT.key, HUNT.x, HUNT.z, speed, HUNT.passed)
	local HUNTERS, old = self.HUNTERS, #self.HUNTERS.MEMBERS
	local enough = self:huntEnough(BLOB, nil)
	local labs, lines, recall = 0, 0, false
	for _, LIST in ipairs({ self.HUNT_LAB, self.HUNT_LINE }) do
		for n = 1, enough and 0 or #LIST do
			enough = self:huntEnough(BLOB, LIST[n])
			labs, lines = labs + (LIST == self.HUNT_LAB and 1 or 0), lines + (LIST == self.HUNT_LINE and 1 or 0)
			if enough then
				break
			end
		end
	end
	local PUSH, pushes = self.HUNT_PUSH, 0
	local inBase = self.ai.builderstm:InBase(BLOB.POS.x, BLOB.POS.z)
	for n = 1, (not enough and inBase) and #PUSH or 0 do
		enough, pushes = self:huntEnough(BLOB, PUSH[n]), n
		if enough then
			break
		end
	end
	recall = pushes > 0
	if not enough and not inBase then
		return old > 0
	end
	local MEMBERS = HUNTERS.MEMBERS
	if #MEMBERS == old then
		return old > 0
	end
	for n = old + 1, #MEMBERS do --in line it stays (order 54ter)
		MEMBERS[n].post, MEMBERS[n].lineX = HUNT.key, nil
	end
	if recall then
		self:huntRecall(pushes, frame)
	end
	HUNT.units = HUNT.units + #MEMBERS - old
	if not HUNT.started then
		HUNT.started, HUNT.gatherFrame = true, frame
		HUNT.gatherX, HUNT.gatherZ = self:huntGather(HUNT)
		self:huntStart(HUNT, BLOB, labs, lines, pushes, frame)
	end
	return true
end

--the gather point of a hunt (order 65): where its unit closest to the wait point is; the wait point if none has a place
function MilitaryTM:huntGather(HUNT)
	local bestX, bestZ, closest = HUNT.x, HUNT.z, HUGE
	for _, behaviour in ipairs(self.HUNTERS.MEMBERS) do
		local x, z = behaviour:Position()
		local distance = x and Toolbox.DistanceSquared(x, z, HUNT.x, HUNT.z) or HUGE
		if distance < closest then
			bestX, bestZ, closest = x, z, distance
		end
	end
	return bestX, bestZ
end

--the hunt that gathers goes (order 65) once GATHER_SHARE of the units of its line are within GATHER_REACH of the
--gather point, or after GATHER_SECONDS: its post moves to the wait point, every unit gets its FIGHT there; a line hunt go
function MilitaryTM:huntGo(HUNT, frame)
	if not HUNT.gatherX then
		return
	end
	local LINE = self.LINES[HUNT.key]
	local late = frame - HUNT.gatherFrame >= MilitaryTM.GATHER_SECONDS * Toolbox.SECOND
	if not late and not (LINE and MilitaryTM.Gathered(LINE, HUNT.gatherX, HUNT.gatherZ)) then
		return
	end
	HUNT.gatherX, HUNT.gatherZ = nil, nil
	for n = 1, LINE and LINE.count or 0 do
		LINE.MEMBERS[n].lineX = nil
	end
	if DebugGM.BLACKBOX then
		local text = "event=go key=%d units=%d force=%d seconds=%.1f"
		local units, force = LINE and LINE.count or 0, LINE and LINE.force or 0
		local line = string.format(text, HUNT.key, units, force, (frame - HUNT.gatherFrame) / Toolbox.SECOND)
		DebugGM.BB(frame, self.teamId, "hunt", line)
	end
end

--back units of the push came back for a hunt in the base (order 54ter): a line push recall with how many came back
--and how many stay (the units of its line still at its post; of the front line in line, while it gathers); the push,
--or the gather, ends with none left
function MilitaryTM:huntRecall(back, frame)
	local push = self.pushSpot
	local k = push or self.gatherSpot
	local LINE = self.LINES[FRONT_KEY]
	local count, metal, left = LINE and LINE.count or 0, LINE and LINE.force or 0, 0
	for n = 1, count do
		local behaviour = LINE.MEMBERS[n]
		left = left + ((behaviour.post == FRONT_KEY and (push or behaviour.inLine)) and 1 or 0)
	end
	if DebugGM.BLACKBOX then
		self:pushText(k, "recall", frame, count, metal, 0, 0, 0, nil, string.format(" back=%d left=%d", back, left))
	end
	if left > 0 then
		return
	elseif push then
		self:pushEnd(nil, "recall", frame, 0, true)
	else
		self.gatherX = nil
	end
end

--the hunt n ends (how: gone, home, noline): its post goes, its units go back to the front; a line hunt
function MilitaryTM:huntEnd(n, how, frame)
	local HUNT = table.remove(self.HUNTS, n)
	local LINE = self.LINES[HUNT.key]
	if LINE then
		HUNT.killed, HUNT.lost = HUNT.killed + LINE.killedAll, HUNT.lost + LINE.lostAll
		LINE.killedAll, LINE.lostAll = 0, 0
	end
	if DebugGM.BLACKBOX then
		local text = "event=end key=%d how=%s x=%d z=%d passed=%s units=%d frames=%d killed=%d lost=%d"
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
			HUNT.lost
		)
		DebugGM.BB(frame, self.teamId, "hunt", line)
	end
end

--a line of a hunt with no unit left: what it killed and lost stays with the hunt
function MilitaryTM:HuntLineGone(LINE)
	local HUNT = self:HuntAt(LINE.anchor)
	if HUNT then
		HUNT.killed, HUNT.lost = HUNT.killed + LINE.killedAll, HUNT.lost + LINE.lostAll
	end
end

--"[SGO bb] <frame> <team> hunt event=start key=-2 x=1500 z=2300 enemies=2 metal=120 seen=yes passed=no lab=3 line=1
--push=0 force=270": the units of the blob (seen and dots), its metal, seen (a unit seen) or radar, the hunt point, the
--units from the lab (and a retreat), from the line, from the push (a recall), the metal of the hunters (order 65)
function MilitaryTM:huntStart(HUNT, BLOB, labs, lines, pushes, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local text =
		"event=start key=%d x=%d z=%d enemies=%d metal=%d seen=%s passed=%s lab=%d line=%d push=%d force=%d"
	local line = string.format(
		text,
		HUNT.key,
		HUNT.x,
		HUNT.z,
		BLOB.KNOWN.count + BLOB.GUESS.count,
		BLOB.metal,
		BLOB.KNOWN.count > 0 and "yes" or "radar",
		HUNT.passed and "yes" or "no",
		labs,
		lines,
		pushes,
		self.HUNTERS.force
	)
	DebugGM.BB(frame, self.teamId, "hunt", line)
end
