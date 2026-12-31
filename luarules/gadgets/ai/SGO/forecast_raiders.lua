--where and when the group of raiders meets a leak, foretold (order 146, 9, pandaro), methods of ForecastTM: the black box
--only, no choice reads it. One forecast for every leak that the group goes to, by the count of the hunt (RaiderTM:meetOf) of the
--unit that gets there first. It ends when they meet, or when the group leaves the leak before

local HUGE = math.huge

function ForecastTM:initMeet()
	self.MEET = {} ---@type table of the leak that the group is on: key, open, frame, secs, x, z, cell
end

--the first turn that the group is on LEAK with a unit, its enemy known: "[SGO bb] <frame> <team> intercept event=start
--key=-3 blob=12 why=mine units=3 metal=162 theirs=120 unit=4021 enemy=9120 distance=722 x=500 z=384 cell=12 secs=2.3": the
--group and its metal, the metal of the blob; the first unit that meets an enemy, which one (0: the middle of the blob)
--and how far it is in a straight line; where they meet, the cell, in how many seconds (-1: none does, the place is where
--the enemy is)
function ForecastTM:MeetStart(LEAK, why, frame)
	local MEET, BLOB = self.MEET, DebugGM.BLACKBOX and self.ai.enemyam:BlobByID(LEAK.blobId)
	if not BLOB or MEET.key == LEAK.key then
		return
	end
	local raidertm = self.ai.raidertm
	local least, first, enemy, distance = HUGE, nil, 0, 0 ---@type number, integer?, integer, number
	for _, behaviour in ipairs(raidertm.GUARDS) do
		local unitX, unitZ = behaviour:Position()
		if unitX then
			local PREY, id, x, z, secs = raidertm:meetOf(LEAK, BLOB, behaviour, unitX, unitZ)
			if not first or secs and secs < least then
				first, enemy, least = behaviour.id, id, secs or HUGE
				distance = Toolbox.Distance(unitX, unitZ, PREY.POS.x, PREY.POS.z)
				MEET.x, MEET.z = x, z
			end
		end
	end
	if not first then
		return
	end
	MEET.key, MEET.open, MEET.frame, MEET.secs = LEAK.key, true, frame, least < HUGE and least or -1
	MEET.cell = self.ai.gridgm:RawPosToIndex(MEET.x, MEET.z) or -1
	local metal, units = raidertm:GuardForce()
	local text = "event=start key=%d blob=%d why=%s units=%d metal=%d theirs=%d unit=%d enemy=%d distance=%d"
		.. " x=%d z=%d cell=%d secs=%.1f"
	text = string.format(
		text,
		LEAK.key,
		BLOB.id,
		why,
		units,
		metal,
		BLOB.metal,
		first,
		enemy,
		distance,
		MEET.x,
		MEET.z,
		MEET.cell,
		MEET.secs
	)
	DebugGM.BB(frame, self.teamId, "intercept", text)
end

--a unit of the group that hunts, at x, z, and the enemy closest to it: they meet with the enemy in its range
function ForecastTM:MeetLook(LEAK, behaviour, x, z, ENEMY, frame)
	local POS, range = ENEMY.POS, behaviour.UNIT.maxRange or 0
	if self.MEET.open then
		self:chaseLook(range, POS.x - x, POS.z - z, ENEMY.VELOCITY.x, ENEMY.VELOCITY.z)
	end
	if self.MEET.open and Toolbox.DistanceSquared(x, z, POS.x, POS.z) <= range * range then
		self:MeetEnd(LEAK, "met", POS.x, POS.z, frame)
	end
end

--"[SGO bb] <frame> <team> intercept event=end key=-3 blob=12 end=met units=3 metal=162 x=520 z=390 cell=12 secs=2.0 tox=500
--toz=384 tocell=12 tosecs=2.3 off=21": how it ended: met, how the leak ended before (home, killed, gone, unseen, noline:
--TacticTM:leakLook), or left, the group went to another; the group then; where the enemy is, or was last, and the seconds
--since the start; the place, the cell and the seconds foretold, and how far that place is from the one it was
function ForecastTM:MeetEnd(LEAK, how, x, z, frame)
	local MEET = self.MEET
	MEET.open = false
	local metal, units = self.ai.raidertm:GuardForce()
	local text = "event=end key=%d blob=%d end=%s units=%d metal=%d x=%d z=%d cell=%d secs=%.1f"
		.. " tox=%d toz=%d tocell=%d tosecs=%.1f off=%d"
	text = string.format(
		text,
		LEAK.key,
		LEAK.blobId,
		how,
		units,
		metal,
		x,
		z,
		self.ai.gridgm:RawPosToIndex(x, z) or -1,
		(frame - MEET.frame) / Toolbox.SECOND,
		MEET.x,
		MEET.z,
		MEET.cell,
		MEET.secs,
		Toolbox.Distance(x, z, MEET.x, MEET.z)
	)
	DebugGM.BB(frame, self.teamId, "intercept", text)
	self:chaseLine(LEAK, how, frame)
end

--the group leaves LEAK, if it is on one, how: the forecast still open ends, and the next leak has its own
function ForecastTM:MeetLeft(LEAK, how, frame)
	if LEAK and self.MEET.open then
		self:MeetEnd(LEAK, how, LEAK.blobX, LEAK.blobZ, frame)
	end
	self.MEET.key = nil
end
