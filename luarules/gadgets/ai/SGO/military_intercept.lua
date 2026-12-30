--the group of raiders of MilitaryTM (order 112, pandaro; order 54): who is in it, and how it goes to a leak. When, to
--which one, where it waits and how many it wants is for TacticTM (tactic_guard.lua). A raider that comes out of a lab while
--the group is under its quota joins it (guardJoin), for good; nobody else ever does. In
--the lines it is a post of its own (GUARD_KEY, military_escort.lua).
--Waiting: a row parallel to our line, a bit as a fan (guardPlaces), and it fights nobody: who passes the line is a leak.
--On a leak, order 107 (pandaro): each on its own, by MOVE (order 84: never FIGHT), to where it meets
--the enemy of the group closest to it (huntPlaces), again and again, in a turn of its own (Hunt, order 115). The
--group lost, they stand at the post of the leak (TacticTM:leakPost), in rows (linePlaces), and fight what comes as every line.
--The black box: a line leak event=go for every unit that goes (TacticTM:leakGo), event=meet
--for every hunter at every turn of the army (huntPlaces), a line leakdead when one of the group dies on a leak (InterceptorDead, order 70)

local GUARD_KEY = Toolbox.GUARD_KEY

local HUGE = math.huge

local spGetGameFrame = Spring.GetGameFrame

function MilitaryTM:initInterceptors()
	self.GUARDS = {} ---@type table[] the MilitaryB of the group
end

-- the group

function MilitaryTM:guardJoin(behaviour) --a unit is there, out of a lab (Add): in the group, or not
	local UNIT = behaviour.UNIT
	if UNIT.raider and UNIT.mtype ~= "air" and self.ai.tactictm:GuardOpen() then
		behaviour.guard = true
		self.GUARDS[#self.GUARDS + 1] = behaviour
	end
end

function MilitaryTM:guardDead(behaviour) --a unit is gone (Remove)
	local GUARDS = self.GUARDS
	for n = 1, behaviour.guard and #GUARDS or 0 do
		if GUARDS[n] == behaviour then
			table.remove(GUARDS, n)
			return
		end
	end
end

function MilitaryTM:GuardForce() --the metal and the number of the group
	local metal, GUARDS = 0, self.GUARDS
	for n = 1, #GUARDS do
		metal = metal + GUARDS[n].UNIT.metalCost
	end
	return metal, #GUARDS
end

--the middle of the group, and how many units it is of; nil, nil, 0 with none
function MilitaryTM:GuardMiddle()
	local sumX, sumZ, count, GUARDS = 0, 0, 0, self.GUARDS
	for n = 1, #GUARDS do
		local x, z = GUARDS[n]:Position()
		if x then
			sumX, sumZ, count = sumX + x, sumZ + z, count + 1
		end
	end
	if count == 0 then
		return nil, nil, 0
	end
	return sumX / count, sumZ / count, count
end

--the black box only: the group is on the leak, the units that were not yet go now (LEAK.units counts them); why: see
--TacticTM:leakGo
function MilitaryTM:GuardGo(LEAK, why, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	for _, behaviour in ipairs(self.GUARDS) do
		local x, z = behaviour:Position()
		if x and behaviour.leakKey ~= LEAK.key then
			behaviour.leakKey, LEAK.units = LEAK.key, LEAK.units + 1
			local distance = Toolbox.DistanceSquared(x, z, LEAK.blobX, LEAK.blobZ)
			self.ai.tactictm:leakGo(LEAK, behaviour, why, behaviour:SecondsFor(distance), frame)
		end
	end
end

--the group leaves its leak: its units take a new place; what its line killed and lost, no more of the line; 0, 0 without
--a line
function MilitaryTM:GuardFree()
	for _, behaviour in ipairs(self.GUARDS) do
		behaviour.leakKey = nil
	end
	local LINE = self.LINES[GUARD_KEY]
	if not LINE then
		return 0, 0
	end
	self:newPlaces(LINE)
	local killed, lost = LINE.killedAll, LINE.lostAll
	LINE.killedAll, LINE.lostAll = 0, 0
	return killed, lost
end

--the black box only: the seconds till the first of the group meets the blob of the leak (EnemyAM:MeetPoint); nil: none does
function MilitaryTM:GuardMeets(LEAK)
	local BLOB, least = self.ai.enemyam:BlobByID(LEAK.blobId), nil ---@type table?, number?
	for _, behaviour in ipairs(BLOB and self.GUARDS or {}) do
		local x, z = behaviour:Position()
		if x then
			local _, _, secs = self.ai.enemyam:MeetPoint(BLOB, x, z, behaviour.UNIT.speed or 0)
			least = secs and math.min(least or secs, secs) or least
		end
	end
	return least
end

local function byLineKey(a, b) --across, as the row
	return a.lineKey < b.lineKey
end

--the group that waits, at its post (TacticTM:guardWait): a row across the way of our line, a unit every LINE_SPACING, bent
--back at its ends: an arc around the middle of our base, at most a half circle; the units over it one LINE_SPACING
--farther. In order across, so they do not cross; out of the fire of the enemy towers (clearOfTowers)
function MilitaryTM:guardPlaces(LINE, frame)
	local tactictm, MEMBERS, count = self.ai.tactictm, LINE.MEMBERS, LINE.count
	local wayX, wayZ, spacing = tactictm.wayX, tactictm.wayZ, MilitaryTM.LINE_SPACING
	local x, z = self.POST_X[GUARD_KEY], self.POST_Z[GUARD_KEY]
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	local radius = math.max(spacing, baseX and Toolbox.Distance(x, z, baseX, baseZ) or 0)
	local middleX, middleZ = x - radius * wayX, z - radius * wayZ
	for n = 1, count do
		local behaviour = MEMBERS[n]
		local atX, atZ = behaviour.lineX, behaviour.lineZ
		if not atX then
			atX, atZ = behaviour:Position()
		end
		behaviour.lineKey = atX and atZ * wayX - atX * wayZ or HUGE
	end
	table.sort(MEMBERS, byLineKey)
	local first = 1
	while first <= count do
		local last = math.min(count, first + math.floor(math.pi * radius / spacing))
		for n = first, last do
			local angle = (n - (first + last) / 2) * spacing / radius
			local ahead, across = radius * math.cos(angle), radius * math.sin(angle)
			local toX, toZ = middleX + ahead * wayX - across * wayZ, middleZ + ahead * wayZ + across * wayX
			toX, toZ = self:clearOfTowers(toX, toZ)
			self:linePlace(MEMBERS[n], toX, toZ, frame)
		end
		first, radius = last + 1, radius + spacing
	end
end

--order 70 (black box only): a unit on a leak dies: "[SGO bb] <frame> <team> leakdead key=-3 def=armpw cost=54
--by=corak x=1200 z=900 metal=800 here=450": its unit and metal, who hit it last (- if not known), where, the metal
--of the line of the leak (its units at the post) and of those within 1.5 times its range of the place of the death (0
--and 0 if it has no line yet); it counts in its leak
function MilitaryTM:InterceptorDead(behaviour)
	local LEAK = behaviour.guard and behaviour.post == GUARD_KEY and self.ai.tactictm.guardTarget
	if not LEAK then
		return
	end
	LEAK.dead = LEAK.dead + 1
	local x, z = behaviour:Position()
	if not x then
		return
	end
	local LINE = self.LINES[GUARD_KEY]
	local reach = LINE and 1.5 * (LINE.range > 0 and LINE.range or LINE.reach) or 0
	local here = 0
	for n = 1, LINE and LINE.count or 0 do
		local OTHER = LINE.MEMBERS[n]
		local otherX, otherZ = OTHER:Position()
		if OTHER ~= behaviour and otherX and Toolbox.DistanceSquared(x, z, otherX, otherZ) <= reach * reach then
			here = here + OTHER.UNIT.metalCost
		end
	end
	local text = "key=%d def=%s cost=%d by=%s x=%d z=%d metal=%d here=%d"
	local UNIT = behaviour.UNIT
	local name, by, metal = UNIT.name or "?", behaviour.hitBy or "-", LINE and LINE.force or 0
	local line = string.format(text, LEAK.key, name, UNIT.metalCost, by, x, z, metal, here)
	DebugGM.BB(self.game:Frame(), self.teamId, "leakdead", line)
end

--the turn of the hunt (SCHEDULE of ai.lua; order 115, pandaro), more often than the one of the army: a new MOVE to every
--unit that hunts already. Who goes, to which leak and how many are of the turn of the army
function MilitaryTM:Hunt()
	local frame = spGetGameFrame()
	local LINE, BLOB = self.LINES[GUARD_KEY], self.ai.tactictm:LeakPrey(GUARD_KEY)
	if LINE and BLOB then
		self:huntPlaces(LINE, BLOB, frame, false)
	end
end

--order 107 (pandaro: go, and that is all): each unit of the group hunts BLOB on its own: to where it meets, from where it
--is and at its speed (EnemyAM:MeetPoint), the enemy of BLOB closest to it, as fast as that one goes now (order 115:
--EnemyAM:ClosestOf); with none of them in the los or on the radar the middle of BLOB, or of who is left inside our line
--(TacticTM:leakInside). Whoever else is there, out of the
--fire of the enemy towers (clearOfTowers) and not beyond our line (linePlace); a new MOVE every time. With say the black
--box, a line for each: "[SGO bb] <frame> <team> leak event=meet key=-3 blob=12 unit=4021 enemy=9120 speed=87 bx=384
--bz=384 meetx=500 meetz=384 secs=2.3 x=500 z=384": the enemy (0: the middle of BLOB), its speed in elmos a second and
--where it is, where they meet and in how many seconds (never: it is not met), and where the MOVE goes
function MilitaryTM:huntPlaces(LINE, BLOB, frame, say)
	local LEAK, enemyam = self.ai.tactictm.guardTarget, self.ai.enemyam
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local unitX, unitZ = behaviour:Position()
		if unitX and behaviour.post == GUARD_KEY then
			local ENEMY = enemyam:ClosestOf(LEAK.IDS, LEAK.idCount, unitX, unitZ)
			local PREY = ENEMY or BLOB
			local meetX, meetZ, secs = enemyam:MeetPoint(PREY, unitX, unitZ, behaviour.UNIT.speed or 0)
			if not ENEMY and LEAK.inside then
				meetX, meetZ, secs = LEAK.blobX, LEAK.blobZ, nil
			end
			local x, z = self:clearOfTowers(meetX, meetZ)
			if self:linePlace(behaviour, x, z, frame, true) and say and DebugGM.BLACKBOX then
				local text =
					"event=meet key=%d blob=%d unit=%d enemy=%d speed=%d bx=%d bz=%d meetx=%d meetz=%d secs=%s x=%d z=%d"
				local line = string.format(
					text,
					LEAK.key,
					BLOB.id,
					behaviour.id,
					ENEMY and ENEMY.id or 0,
					Toolbox.Distance(PREY.VELOCITY.x, PREY.VELOCITY.z, 0, 0),
					PREY.POS.x,
					PREY.POS.z,
					meetX,
					meetZ,
					secs and string.format("%.1f", secs) or "never",
					behaviour.lineX,
					behaviour.lineZ
				)
				DebugGM.BB(frame, self.teamId, "leak", line)
			end
		end
	end
end
