--the forecast of the exchange (order 144, pandaro: "a simulation of the forecast of the exchange, measure a delta, and
--correct the estimates by the damage too, not only by the mass"), methods of ForecastTM. One thing of it is read by a
--choice: the correction of the team, by the start of a push (order 148, pandaro: TacticTM:targetWins, START_FIX). So the
--forecast is made with the black box off too; the lines are of the black box alone.
--One at a time: of a push (where=push), from its start, or from a new target, to its end or to another target; of a fight of
--the army on the line (where=line, MilitaryTM: linefight), from its start to its end.
--Expected (the square law of Lanchester): the stronger loses strong - sqrt(strong^2 - weak^2), the weaker all it has. Ours
--is the count of a start (readAt): the army as if it were there, with our towers and allies that may fire there. The enemy:
--in a push the one guessed there (guessed), on the line the one read.
--True: the damage in metal that the units of the army gave and took since then, over all its phases (LINE.PHASE).
--The deviation: the true exchange over the expected one, both as in readAt, with the enemy of the forecast above and below. None
--(-1) with no enemy there, or with no blow given nor taken: nothing was measured.
--The two corrections of the expected exchange, one of the place (its cell) and one of the team, by the deviation
--(ForecastTM.Corrected); 1 before. At the arrival and at the
--end both count from what they were at the start: a forecast counts once
--Beside it, the black box only (order 149, pandaro): the same with what is given and taken halfway (Halfway), with a
--correction of the team of its own (halfFix); at the end of the lines (half...)
--Before a push (order 146, pandaro), at every start and at every target that the guess stops (pushstop), a line pushlook:
--what the alliance lost there lately (DamageAM: DAMAGE, that fades), the last push of the team on that cell (LAST_PUSH: one for
--every target a push had) and three guesses of the enemy side by side, each with its ratio, that ratio over the bar and
--if the push would go by it: the one of now, the higher of it and of the metal lost there, and it over the correction
--of the team

function ForecastTM:initExchange()
	--the one that goes: where, i, frame, ours, read (theirs), guess, gives, takes (expected), dealt and hurt before the phase
	--of now (PhaseEnds), place, team: the corrections at its start (nil: none)
	self.FORECAST = nil ---@type table?
	self.PLACE_FIX, self.teamFix = {}, nil ---@type table<integer, number?>, number?
	self.halfFix = nil ---@type number? teamFix with the exchange halfway
	--of the last push of the team on the cell: ours at its start, the exchange, how it ended (why) and when (frame)
	self.LAST_PUSH = {} ---@type table<integer, table?>
end

--what each side does to the other, till one is no more: what the enemy loses, what we lose
function ForecastTM.Lanchester(ours, theirs)
	local left = math.sqrt(math.abs(ours - theirs) * (ours + theirs))
	if ours > theirs then
		return theirs, ours - left
	end
	return theirs - left, ours
end

--the same, halfway between that law, where all fire together, and the linear one, one against one: each gives as much as it
--takes, till the smaller is no more (order 149, pandaro: by the law alone what we take is less than half of the true one)
function ForecastTM.Halfway(ours, theirs)
	local gives, takes = ForecastTM.Lanchester(ours, theirs)
	local least = math.min(ours, theirs)
	return (gives + least) / 2, (takes + least) / 2
end

local function exchangeOf(there, dealt, hurt) --as readAt; nil with no enemy there
	return there > 0 and (there + dealt) / (there + hurt) or nil
end

--a forecast for the army LINE at x, z: a new target (where: push; com: its commander) or the enemy of a fight on the line
function ForecastTM:Starts(where, LINE, x, z, com, frame)
	if self.FORECAST then --a push starts with a fight on the line still open
		self:Look(self.FORECAST.where, "end", where, LINE, frame)
	end
	local tactictm = self.ai.tactictm
	local push = where == "push"
	local hidden = com and tactictm:comHidden(com)
	local READ = tactictm:readAt("forecast", LINE, x, z, push and (tactictm.memory or 0) > 0 or hidden ~= nil)
	READ.theirs = READ.theirs + (hidden or 0)
	local i = self.ai.gridgm:RawPosToIndex(x, z) or 0
	tactictm:lookKnown()
	local guess = push and tactictm:guessed(READ.theirs) or READ.theirs
	local gives, takes = ForecastTM.Lanchester(READ.ours, guess)
	self.FORECAST = {
		where = where,
		i = i,
		frame = frame,
		ours = READ.ours,
		read = READ.theirs,
		guess = guess,
		gives = gives,
		takes = takes,
		dealt = -LINE.PHASE.dealt,
		hurt = -LINE.PHASE.hurt,
		place = self.PLACE_FIX[i],
		team = self.teamFix,
	}
	if DebugGM.BLACKBOX then
		local F = self.FORECAST
		F.halfGives, F.halfTakes = ForecastTM.Halfway(READ.ours, guess)
		F.halfTeam = self.halfFix
		F.x, F.z = x, z
		self:gatheredLine("start", LINE, frame)
		self:levelsLine(LINE, frame)
	end
	self:exchangeLine("start", frame, "")
end

function ForecastTM:FightStarts(LINE, BLOB, frame) --a fight of LINE starts with BLOB (MilitaryTM:turnLine): of the army, on the line
	local phase = self.ai.tactictm.phase
	if LINE.anchor == Toolbox.FRONT_KEY and (phase == "line" or phase == "gather") then
		self:Starts("line", LINE, BLOB.POS.x, BLOB.POS.z, nil, frame)
	end
end

function ForecastTM:PhaseEnds(COUNTS) --the phase of the army ends (TacticTM:newPhase), its counts start again
	local F = self.FORECAST
	if F then
		F.dealt, F.hurt = F.dealt + COUNTS.dealt, F.hurt + COUNTS.hurt
	end
end

--the army has arrived (event: arrive), or the forecast is over (end), why: the event of the push, switch, or how the fight ended
function ForecastTM:Look(where, event, why, LINE, frame)
	local F = self.FORECAST
	if not F or F.where ~= where then
		return
	end
	local COUNTS = LINE and LINE.PHASE or self.ai.tactictm.COUNTS
	local dealt, hurt = F.dealt + COUNTS.dealt, F.hurt + COUNTS.hurt
	local expected, deviation = exchangeOf(F.guess, F.gives, F.takes), nil ---@type number?, number?
	if expected and dealt + hurt > 0 then
		deviation = exchangeOf(F.guess, dealt, hurt) / expected
		self.PLACE_FIX[F.i] = ForecastTM.Corrected(F.place, deviation)
		self.teamFix = ForecastTM.Corrected(F.team, deviation)
	end
	local text = " why=%s seconds=%d dealt=%d taken=%d exchange=%.3f deviation=%.3f newplace=%.3f newteam=%.3f"
	text = string.format(
		text,
		why,
		(frame - F.frame) / Toolbox.SECOND,
		dealt,
		hurt,
		exchangeOf(F.guess, dealt, hurt) or -1,
		deviation or -1,
		self.PLACE_FIX[F.i] or 1,
		self.teamFix or 1
	)
	self:halfLook(F, dealt, hurt)
	self:exchangeLine(event, frame, text)
	if event == "arrive" then
		self:gatheredLine(event, LINE, frame)
	end
	if event == "end" then
		if where == "push" and DebugGM.BLACKBOX then --of PushLook
			local exchange = exchangeOf(F.guess, dealt, hurt) or -1
			self.LAST_PUSH[F.i] = { ours = F.ours, exchange = exchange, why = why, frame = frame }
		end
		self.FORECAST = nil
	end
end

function ForecastTM:halfLook(F, dealt, hurt) --the deviation of the exchange halfway, and its correction of the team; as Look
	if not DebugGM.BLACKBOX or not F.halfGives then
		return
	end
	local expected = exchangeOf(F.guess, F.halfGives, F.halfTakes)
	F.halfDeviation = nil
	if expected and dealt + hurt > 0 then
		F.halfDeviation = exchangeOf(F.guess, dealt, hurt) / expected
		self.halfFix = ForecastTM.Corrected(F.halfTeam, F.halfDeviation)
	end
end

--the exchange foretold by the levels alone, when a forecast starts (order 149 bis), the black box only: the level of our army, the average by
--metal, over the one of the army of the enemies known. Of 2,427 pushes the fifth with the lowest ratio traded 1.1, the one with the
--highest 2.4. "[SGO bb] <frame> <team> levels where=push cell=812 ours=1.90 theirs=1.20 known=3000 ratio=1.58": known: their metal; theirs and
--ratio -1 with no enemy known
function ForecastTM:levelsLine(LINE, frame)
	if not DebugGM.BLACKBOX or not LINE then
		return
	end
	local F, levels, metal = self.FORECAST, 0, 0 ---@type table, number, number
	for n = 1, LINE.count do
		local UNIT = LINE.MEMBERS[n].UNIT
		levels, metal = levels + math.floor(UNIT.techLevel or 1) * UNIT.metalCost, metal + UNIT.metalCost
	end
	if metal == 0 then
		return
	end
	local theirs, known = self.ai.enemyam:KnownLevel()
	local text = "where=%s cell=%d ours=%.2f theirs=%.2f known=%d ratio=%.2f"
	text =
		string.format(text, F.where, F.i, levels / metal, theirs or -1, known, theirs and levels / metal / theirs or -1)
	DebugGM.BB(frame, self.teamId, "levels", text)
end

--how the army is, when a forecast starts and when it arrives (order 149 bis, pandaro), the black box only: nothing that the vote of the
--target has tells how a push will trade (2,200 pushes on 73 maps), so this is what it does not have. "[SGO bb] <frame> <team>
--gathered event=arrive where=push cell=812 units=20 metal=3000 health=0.85 spread=300 away=900 first=400 last=2500 slow=30 level2=0.20":
--its units, their metal and the part of their health that they have; by metal, how far they are from their middle and from the target, elmos; how
--far the closest and the farthest one is; the seconds that the last one needs there after the first; the part of the level 2
function ForecastTM:gatheredLine(event, LINE, frame)
	if not DebugGM.BLACKBOX or not LINE then
		return
	end
	local F, metal, health, level2, middleX, middleZ = self.FORECAST, 0, 0, 0, 0, 0 ---@type table, number, number, number, number, number
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local x, z = behaviour:Position()
		if x then
			local cost = behaviour.UNIT.metalCost
			local now, most = Spring.GetUnitHealth(behaviour.id)
			metal = metal + cost
			health = health + cost * (now and most and most > 0 and now / most or 1)
			level2 = level2 + ((behaviour.UNIT.techLevel or 1) > 1 and cost or 0)
			middleX, middleZ = middleX + (x - middleX) * cost / metal, middleZ + (z - middleZ) * cost / metal
		end
	end
	if metal == 0 then
		return
	end
	local spread, away, first, last, soonest, latest = 0, 0, math.huge, 0, math.huge, 0
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local x, z = behaviour:Position()
		if x then
			local part, distance = behaviour.UNIT.metalCost / metal, Toolbox.Distance(x, z, F.x, F.z)
			local seconds = distance / math.max(behaviour.UNIT.speed, 1)
			spread, away = spread + part * Toolbox.Distance(x, z, middleX, middleZ), away + part * distance
			first, last = math.min(first, distance), math.max(last, distance)
			soonest, latest = math.min(soonest, seconds), math.max(latest, seconds)
		end
	end
	local text =
		"event=%s where=%s cell=%d units=%d metal=%d health=%.2f spread=%d away=%d first=%d last=%d slow=%d level2=%.2f"
	text = string.format(
		text,
		event,
		F.where,
		F.i,
		LINE.count,
		metal,
		health / metal,
		spread,
		away,
		first,
		last,
		latest - soonest,
		level2 / metal
	)
	DebugGM.BB(frame, self.teamId, "gathered", text)
end

--"[SGO bb] <frame> <team> forecast event=start where=push cell=812 ours=5000 read=2000 guess=3000 expdealt=3000 exptaken=1000
--expected=1.500 fixplace=1.000 fixteam=0.900 byplace=1.500 byteam=1.350": the exchange expected (-1 with no enemy there), the two
--corrections of now and the exchange as each one corrects it; event=arrive and end repeat them, with " why=exit seconds=48
--dealt=2500 taken=1800 exchange=1.146 deviation=0.764 newplace=0.764 newteam=0.832" (Look). Last, of all: " halfdealt=2500
--halftaken=1500 halfexpected=1.222 halffixteam=1.000 halfdeviation=0.938 halfnewteam=0.969", the exchange halfway: what is
--given and taken, the exchange expected, its correction of the team at the start, the deviation (-1.000 at the start) and the
--correction now
function ForecastTM:exchangeLine(event, frame, extra)
	if not DebugGM.BLACKBOX then
		return
	end
	local F = self.FORECAST ---@type table
	local expected, place, team = exchangeOf(F.guess, F.gives, F.takes) or -1, F.place or 1, F.team or 1
	local text = "event=%s where=%s cell=%d ours=%d read=%d guess=%d expdealt=%d exptaken=%d expected=%.3f fixplace=%.3f fixteam=%.3f"
		.. " byplace=%.3f byteam=%.3f"
	text = string.format(
		text,
		event,
		F.where,
		F.i,
		F.ours,
		F.read,
		F.guess,
		F.gives,
		F.takes,
		expected,
		place,
		team,
		expected > 0 and expected * place or -1,
		expected > 0 and expected * team or -1
	)
	local half = string.format(
		" halfdealt=%d halftaken=%d halfexpected=%.3f halffixteam=%.3f halfdeviation=%.3f halfnewteam=%.3f",
		F.halfGives or 0,
		F.halfTakes or 0,
		F.halfGives and exchangeOf(F.guess, F.halfGives, F.halfTakes) or -1,
		F.halfTeam or 1,
		F.halfDeviation or -1,
		self.halfFix or 1
	)
	DebugGM.BB(frame, self.teamId, "forecast", text .. extra .. half)
end

--of the enemy guessed at a target: ours over it times the trust, that over the bar (99 at most) and if it is over it, as
--targetWins; names: of the four in the line
local function guessText(names, theirs, ours, trust, bar)
	local ratio = theirs > 0 and ours / theirs * trust or trust > 0 and math.huge or 0
	local over = bar > 0 and ratio / bar or ratio > 0 and math.huge or 0
	local goes = ratio > bar and "yes" or "no"
	return string.format(names, theirs, math.min(ratio, 99), math.min(over, 99), goes)
end

--"[SGO bb] <frame> <team> pushlook event=stop cell=812 lostcell=120 lostnear=300 lastmin=4.5 lastours=5000 lastexchange=0.700
--lastend=exit ours=1200 read=0 trust=0.95 bar=1.400 guess=900 ratio=1.27 over=0.90 goes=no hitguess=900 hitratio=1.27
--hitover=0.90 hitgoes=no fixteam=0.800 fixguess=1125 fixratio=1.01 fixover=0.72 fixgoes=no halfteam=0.950 halfguess=947
--halfratio=1.20 halfover=0.86 halfgoes=no" (see the top; half: with the correction of the team halfway), event=start or stop: the metal lost in the cell and with the ones around it; the minutes since the last push there ended, what it
--had, its exchange (-1 with no enemy there) and its end (lastmin=-1.0, none with no push there); what we would have there, the
--enemy read, the trust and the bar (twice holdRatio: barOf)
function ForecastTM:PushLook(event, LINE, T, frame)
	local damageam = self.ai.damageam ---@type table?
	if not DebugGM.BLACKBOX or not damageam then --none in some specs
		return
	end
	local tactictm = self.ai.tactictm
	local LAST, READ = self.LAST_PUSH[T.i], tactictm.READS.target
	--whole: with none guessed the count of the target has not our towers and allies in it
	local force = MilitaryTM.LineMetal(LINE)
	local _, ours = self.ai.controlam:LocalRatio(T.centreX, T.centreZ, self.teamId, force, 0, true)
	local near, bar, fix = damageam:LostNear(T.i), 2 * tactictm:barOf(READ, T), self.teamFix or 1
	local text = "event=%s cell=%d lostcell=%d lostnear=%d lastmin=%.1f lastours=%d lastexchange=%.3f lastend=%s ours=%d read=%d"
		.. " trust=%.2f bar=%.3f"
	text = string.format(
		text,
		event,
		T.i,
		damageam:LostAt(T.i),
		near,
		LAST and (frame - LAST.frame) / Toolbox.MINUTE or -1,
		LAST and LAST.ours or -1,
		LAST and LAST.exchange or -1,
		LAST and LAST.why or "none",
		ours,
		READ.theirs,
		T.trust,
		bar
	)
	text = text .. guessText(" guess=%d ratio=%.2f over=%.2f goes=%s", T.guess, ours, T.trust, bar)
	local hit = math.max(T.guess, near)
	text = text .. guessText(" hitguess=%d hitratio=%.2f hitover=%.2f hitgoes=%s", hit, ours, T.trust, bar)
	text = text .. string.format(" fixteam=%.3f", fix)
	text = text .. guessText(" fixguess=%d fixratio=%.2f fixover=%.2f fixgoes=%s", T.guess / fix, ours, T.trust, bar)
	local half = self.halfFix or 1
	text = text .. string.format(" halfteam=%.3f", half)
	text = text
		.. guessText(" halfguess=%d halfratio=%.2f halfover=%.2f halfgoes=%s", T.guess / half, ours, T.trust, bar)
	DebugGM.BB(frame, self.teamId, "pushlook", text)
end
