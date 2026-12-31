--which leak the group of raiders would go to by other rules, and how its chase went (order 149 bis, pandaro), methods of
--ForecastTM: the black box only, no choice reads it. The rules, beside the one of the game (the closest now):
--  secs  the one that the group meets first (RaiderTM:leakSeconds; the choice of the order 149);
--  stay  the closest now when it is chosen, and then the same one till it is over

local HUGE = math.huge

function ForecastTM:initLeakVote()
	self.LEAK_VOTE = { now = 0, secs = 0, stay = 0 } ---@type table<string, integer> the key of the leak of each rule, 0 if none
end

--at every turn of the group, from x, z, LEAK the one it goes to: a line when the leak of a rule is another one, "[SGO bb] <frame> <team> leakvote
--now=-3 nowsecs=8.1 secs=-4 secssecs=5.0 stay=-3 staysecs=8.1 leaks=2 guards=4": the key of the leak of each rule, 0 if none, the
--seconds to meet it now, how many leaks of ours the group reaches, how many units it is of
function ForecastTM:LeakVotes(LEAK, x, z, guards, frame)
	if not DebugGM.BLACKBOX or guards == 0 or not x then
		return
	end
	local raidertm, tactictm, VOTE = self.ai.raidertm, self.ai.tactictm, self.LEAK_VOTE
	local speed, count = raidertm:guardSpeed(), 0
	local FIRST, CLOSEST, STAY = nil, nil, nil ---@type table?, table?, table?
	local firstSecs, closest, seen = HUGE, HUGE, false
	for _, OTHER in ipairs(tactictm.LEAKS) do
		if tactictm:InPart(OTHER.blobX, OTHER.blobZ) and raidertm:guardReaches(OTHER) then
			local attack = OTHER.control == "attack"
			count = count + 1
			if attack and not seen then
				FIRST, CLOSEST, firstSecs, closest, seen = nil, nil, HUGE, HUGE, true
			end
			if attack == seen then
				local secs = raidertm:leakSeconds(OTHER, x, z, speed)
				local distance = Toolbox.DistanceSquared(x, z, OTHER.blobX, OTHER.blobZ)
				if secs < firstSecs then
					FIRST, firstSecs = OTHER, secs
				end
				if distance < closest then
					CLOSEST, closest = OTHER, distance
				end
			end
			STAY = OTHER.key == VOTE.stay and OTHER or STAY
		end
	end
	STAY = STAY or CLOSEST
	local now, first, stay = LEAK and LEAK.key or 0, FIRST and FIRST.key or 0, STAY and STAY.key or 0
	if now == VOTE.now and first == VOTE.secs and stay == VOTE.stay then
		return
	end
	VOTE.now, VOTE.secs, VOTE.stay = now, first, stay
	local text = "now=%d nowsecs=%.1f secs=%d secssecs=%.1f stay=%d staysecs=%.1f leaks=%d guards=%d"
	local nowSecs = LEAK and math.min(raidertm:leakSeconds(LEAK, x, z, speed), 9999) or -1
	local staySecs = STAY and math.min(raidertm:leakSeconds(STAY, x, z, speed), 9999) or -1
	text = string.format(text, now, nowSecs, first, FIRST and math.min(firstSecs, 9999) or -1, stay, staySecs, count, guards)
	DebugGM.BB(frame, self.teamId, "leakvote", text)
end

--a unit of the group that hunts, at distance from the enemy of the leak closest to it, that goes at vx, vz, the enemy at dx, dz from it: the least gap so far,
--and how often that enemy runs away (MeetLook)
function ForecastTM:chaseLook(range, dx, dz, vx, vz)
	local MEET = self.MEET
	local gap = math.max(math.sqrt(dx * dx + dz * dz) - range, 0)
	MEET.firstGap, MEET.least = MEET.firstGap or gap, math.min(MEET.least or HUGE, gap)
	MEET.looks = (MEET.looks or 0) + 1
	MEET.runs = (MEET.runs or 0) + (dx * vx + dz * vz > 0 and 1 or 0)
	MEET.speeds = (MEET.speeds or 0) + math.sqrt(vx * vx + vz * vz)
end

--with the line intercept event=end: "[SGO bb] <frame> <team> chase key=-3 how=gone secs=6.1 tosecs=12.0 first=900 least=410 speed=60 ours=87
--runs=0.70 looks=40 dmetal=54 life=9.3 inleaks=2": how it ended, after how many seconds of the foretold ones; the elmos from the range of the first unit that saw the
--enemy to it, and the least of all; the mean speed of that enemy, the one of the group, the part of the looks in which it went away
--from us; the metal that the leak has destroyed so far, its age in seconds, how many leaks are open
function ForecastTM:chaseLine(LEAK, how, frame)
	local MEET = self.MEET
	local looks = MEET.looks or 0
	local _, metal = self.ai.tactictm:leakDestroyed(LEAK)
	local text = "key=%d how=%s secs=%.1f tosecs=%.1f first=%d least=%d speed=%d ours=%d runs=%.2f looks=%d dmetal=%d life=%.1f inleaks=%d"
	text = string.format(
		text,
		LEAK.key,
		how,
		(frame - MEET.frame) / Toolbox.SECOND,
		MEET.secs,
		MEET.firstGap or -1,
		MEET.least or -1,
		looks > 0 and MEET.speeds / looks or 0,
		self.ai.raidertm:guardSpeed(),
		looks > 0 and MEET.runs / looks or 0,
		looks,
		metal,
		(frame - LEAK.frame) / Toolbox.SECOND,
		#self.ai.tactictm.LEAKS
	)
	DebugGM.BB(frame, self.teamId, "chase", text)
	MEET.firstGap, MEET.least, MEET.looks, MEET.runs, MEET.speeds = nil, nil, nil, nil, nil
end
