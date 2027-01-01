--the raid (order 150, pandaro), methods of RaiderTM: with RAIDS, what the team has over its defence goes for what the enemy
--leaves undefended while the army holds them. The defence (raidKeep): two raiders and the metal of the leaks open now.
--When (raidMay): our team has a push out (TacticTM:Out), there is metal over the defence, and a target. One raid at a time, its
--units (raidPick) of one network, the ones most ahead first: no more of the group, for good.
--Where (raidVote): the cells of the enemy known with buildings that do not shoot, but the ones in the stack of the army of a team of
--ours, and only where the raid wins by the bar of the army (over twice holdRatio of LocalRatio, with its metal of now):
--  inside = 1 - from the raid to their base
--  vote = undefended / (undefended + defences) * ((1 - inside) * close to us + inside * close to their base) * from the
--  closest army, of ours or of the enemy
--every distance over the one between the bases, at most 1; close to us is the road with the costs of the scouts, one search
--for all (PathGM:Fan). It is voted at the start, and when the target is over: nothing of it left (done), or not won any more
--(loses); never at every turn. A raid that could not start is voted again only when what it has or what is known of the
--buildings of the enemy changes (raidNews).
--How (raidMove): along the road voted, all together, by MOVE, never FIGHT: they fire on their own. It may pass the line
--(TacticTM:mayPass). It does not come back, for a leak nor with the push over.
--With no target (raidExplore): of the cells behind the line of the enemy (ControlAM:EnemyAhead) that it reaches, out of the
--fire of the towers known and not in sight, the one not seen for longest and close to their base; till it is in sight, or
--a target is known.
--The black box: lines raid (raidLine, raidNo), and raidleak for every leak (RaidLeak)

local HUGE = math.huge
local BARE_NOT = { wall = true, mine = true, hive = true, object = true } ---@type table<string, true?> no shot, and no target

function RaiderTM:initRaid()
	self.RAID = nil ---@type table? the one that is out: see raidPick
	self.raids = 0 ---@type integer the ones so far
	self.raidOver, self.raidVersion = nil, nil ---@type number?, integer? what the last vote for a start was made with (raidNews)
	self.raidWhy = nil ---@type string? why that vote gave none
	self.raidFrame = -Toolbox.MINUTE ---@type integer the frame of the last line event=no
end

function RaiderTM:raidKeep() --the metal that stays for the defence while a raid leaves or is out
	local _, open = self.ai.forecasttm:LeakForecast()
	return self:Pair() + open
end

function RaiderTM:RaidForce() --the metal and the number of the raid that is out
	local RAID = self.RAID
	return RAID and RAID.metal or 0, RAID and #RAID.UNITS or 0
end

--at every turn of RaiderTM, before the group is looked at; fronts: no line, no start
function RaiderTM:raidTurn(frame, fronts)
	if self.RAID then
		self:raidOn(self.RAID, frame)
	elseif self.RAIDS and fronts > 0 and self.ai.tactictm:Out() then
		self:raidMay(frame)
	else
		self.raidOver = nil
	end
end

-- the start

local function byAhead(a, b)
	if a.raidAhead ~= b.raidAhead then
		return a.raidAhead > b.raidAhead
	end
	return a.id < b.id
end

--a raid of at most metal of the units of the group, the most ahead first, of the network of the first; none of them leaves the group
--yet; nil if no unit is so cheap
function RaiderTM:raidPick(most)
	local tactictm, LIST = self.ai.tactictm, {}
	for _, behaviour in ipairs(self.GUARDS) do
		local x, z = behaviour:Position()
		if x and not behaviour.squad then
			behaviour.raidAhead = tactictm:Ahead(x, z) or 0
			LIST[#LIST + 1] = behaviour
		end
	end
	table.sort(LIST, byAhead)
	local RAID = { UNITS = {}, BY_ID = {}, metal = 0, ROAD = {}, count = 0, at = 1 }
	for _, behaviour in ipairs(LIST) do
		local UNIT = behaviour.UNIT
		if (not RAID.UNIT or RAID.UNIT.mtype == UNIT.mtype) and RAID.metal + UNIT.metalCost <= most then
			RAID.UNIT = RAID.UNIT or UNIT
			RAID.UNITS[#RAID.UNITS + 1], RAID.BY_ID[behaviour.id] = behaviour, behaviour
			RAID.metal = RAID.metal + UNIT.metalCost
		end
	end
	return RAID.UNIT and RAID or nil
end

function RaiderTM:raidMay(frame)
	local over, version = self:GuardForce() - self:raidKeep(), self.ai.enemyam.staticVersion
	if over ~= self.raidOver or version ~= self.raidVersion then
		self.raidOver, self.raidVersion = over, version
		local RAID, T, why = self:raidPick(over), nil, "metal" ---@type table?, table?, string?
		if RAID then
			T, why = self:raidVote(RAID, frame)
		end
		if RAID and T then
			self:raidStart(RAID, T, frame)
			return
		end
		self.raidWhy = why
	end
	if DebugGM.BLACKBOX and frame >= self.raidFrame + Toolbox.MINUTE then
		self.raidFrame = frame
		self:raidNo(frame)
	end
end

function RaiderTM:raidStart(RAID, T, frame)
	local GUARDS, kept = self.GUARDS, 0
	for n = 1, #GUARDS do
		local behaviour = GUARDS[n]
		if RAID.BY_ID[behaviour.id] then
			behaviour.raid, behaviour.post, behaviour.leakKey = true, nil, nil
		else
			kept = kept + 1
			GUARDS[kept] = behaviour
		end
	end
	Toolbox.ClearTail(GUARDS, kept)
	self.raids = self.raids + 1
	self.RAID, self.raidOver = RAID, nil
	RAID.id, RAID.frame, RAID.turnFrame = self.raids, frame, frame
	RAID.targets, RAID.dealt, RAID.hurt, RAID.dealtAll, RAID.hurtAll = 0, 0, 0, 0, 0
	self:raidGoes(RAID, T, "start", frame)
	self:raidMove(RAID, frame)
end

-- the vote

--where the raid is: its middle, and its unit closest to it that stands where its network passes (nil: none)
function RaiderTM:raidPlace(RAID)
	local sumX, sumZ, count = 0, 0, 0
	for _, behaviour in ipairs(RAID.UNITS) do
		local x, z = behaviour:Position()
		if x then
			sumX, sumZ, count = sumX + x, sumZ + z, count + 1
		end
	end
	if count == 0 then
		return nil
	end
	local middleX, middleZ, least, atX, atZ = sumX / count, sumZ / count, HUGE, nil, nil
	for _, behaviour in ipairs(RAID.UNITS) do
		local x, z = behaviour:Position()
		local distance = x and Toolbox.DistanceSquared(x, z, middleX, middleZ) or HUGE
		if distance < least and self.ai.mapgm:ComponentAt(RAID.UNIT.mtype, x, z) > 0 then
			atX, atZ, least = x, z, distance
		end
	end
	return middleX, middleZ, atX, atZ
end

--the metal of the buildings of the cell i that do not shoot, 0 with none, and the dearest of them that a unit of mtype at x, z
--reaches, or the dearest with none reached
function RaiderTM:raidBare(i, mtype, x, z)
	local CELL, mapgm = self.ai.enemyam.ENEMY_STATIC:GetMarked(i), self.ai.mapgm
	local metal, most, BEST, reached = 0, -1, nil, false ---@type number, number, table?, boolean
	for _, BUILDING in ipairs(CELL and CELL.BUILDINGS or {}) do
		local UNIT, POS = BUILDING.UNIT, BUILDING.POS
		if UNIT.maxRange == 0 and UNIT.metalCost > 0 and not BARE_NOT[UNIT.category] then
			local reaches = mapgm:Reachable(mtype, x, z, POS.x, POS.z)
			metal = metal + UNIT.metalCost
			if reaches and not reached or reaches == reached and UNIT.metalCost > most then
				BEST, most, reached = BUILDING, UNIT.metalCost, reaches
			end
		end
	end
	return metal, BEST
end

--the raid of that metal wins at x, z; the metal it takes, and what defends there
function RaiderTM:raidWins(x, z, metal)
	local ratio, ours, theirs = self.ai.controlam:LocalRatio(x, z, self.teamId, metal, 0, true)
	local bar = 2 * self.ai.tactictm:holdAt(x, z)
	return ratio > bar, math.max(0, bar * theirs - (ours - metal)), theirs
end

--how far x, z is from the closest army, of a team of ours or a group of the enemy that hits the ground, over length; at most 1
function RaiderTM:raidLone(x, z, length)
	local signalsam, least = self.ai.signalsam, length * length
	for team, armyX in pairs(signalsam.ARMY_X) do
		least = math.min(least, Toolbox.DistanceSquared(x, z, armyX, signalsam.ARMY_Z[team]))
	end
	local _, enemy = self.ai.enemyam:ClosestBlob("G", x, z, least, "G")
	return math.sqrt(enemy or least) / length
end

--the target of the raid (see the top), or nil and why, the first that leaves none: target (none known), loses, stacks, road. any: as if it
--won everywhere, for the line event=no
function RaiderTM:raidVote(RAID, frame, any)
	local ai, mtype = self.ai, RAID.UNIT.mtype
	local wayX, _, baseX, baseZ, _, length = ai.controlam:EnemyWay()
	local _, _, x, z = self:raidPlace(RAID)
	if not (wayX and x) then
		return nil, "road"
	end
	local function close(distance)
		return 1 - math.min(1, distance / length)
	end
	ai.pathgm:Fan(mtype, x, z, ai.scouttm:ScoutCosts(frame, RAID.UNIT))
	local inside, known, won, free = close(Toolbox.Distance(x, z, baseX, baseZ)), 0, 0, 0
	local BEST, second = nil, 0 ---@type table?, number
	for _, i in ipairs(ai.enemyam.ENEMY_STATIC.LIST) do
		local bare, BUILDING = self:raidBare(i, mtype, x, z)
		if BUILDING then
			known = known + 1
			local toX, toZ = BUILDING.POS.x, BUILDING.POS.z
			local wins, need, defences = self:raidWins(toX, toZ, RAID.metal)
			local road = HUGE
			if wins or any then
				won = won + 1
				if not ai.signalsam:InStacks(i) then
					free, road = free + 1, ai.pathgm:FanLength(toX, toZ)
				end
			end
			if road < HUGE then
				local near, deep = close(road), close(Toolbox.Distance(toX, toZ, baseX, baseZ))
				local lone = self:raidLone(toX, toZ, length)
				local vote = bare / (bare + defences) * ((1 - inside) * near + inside * deep) * lone
				if not BEST or vote > BEST.vote or vote == BEST.vote and road < BEST.road then
					second = BEST and BEST.vote or 0
					BEST = { i = i, x = toX, z = toZ, id = BUILDING.id, vote = vote, road = road, need = need, bare = bare }
					BEST.defences, BEST.inside, BEST.near, BEST.deep, BEST.lone = defences, inside, near, deep, lone
				else
					second = math.max(second, vote)
				end
			end
		end
	end
	if BEST then
		BEST.second, BEST.known = second, known
		return BEST
	end
	return nil, known == 0 and "target" or won == 0 and "loses" or free == 0 and "stacks" or "road"
end

function RaiderTM:raidExplore(RAID, frame) --the cell to look at (see the top), nil if none
	local ai, BEST = self.ai, nil ---@type table, table?
	local controlam, scoutedam = ai.controlam, ai.scoutedam
	local wayX, _, baseX, baseZ, _, length = controlam:EnemyWay()
	local _, _, x, z = self:raidPlace(RAID)
	if not (wayX and x) then
		return nil
	end
	ai.pathgm:Fan(RAID.UNIT.mtype, x, z, ai.scouttm:ScoutCosts(frame, RAID.UNIT))
	for i = 1, ai.gridgm.gridArea do
		local POS = ai.gridgm.CELLS[i].POS
		local road = ai.pathgm:FanLength(POS.x, POS.z)
		local open = road < HUGE and self:raidOpen(i, POS) and (controlam:EnemyAhead(POS.x, POS.z) or 0) < 0
		local deep = 1 - math.min(1, Toolbox.Distance(POS.x, POS.z, baseX, baseZ) / length)
		local age = open and scoutedam:SeenAge(i) / math.max(frame, 1) or 0
		if open and (not BEST or age * deep > BEST.vote or age * deep == BEST.vote and road < BEST.road) then
			BEST = { explore = true, i = i, x = POS.x, z = POS.z, vote = age * deep, road = road, age = age, deep = deep }
		end
	end
	return BEST
end

function RaiderTM:raidOpen(i, POS) --to look at: not in sight, nor under the fire of a tower known
	return not self.ai.scoutedam:InSight(i) and self.ai.enemyam:TowersAt(POS.x, POS.z) <= 0
end

-- the raid that is out

function RaiderTM:raidNews(RAID) --it has another metal than at its last vote, or another building of the enemy is known or gone
	return RAID.votedMetal ~= RAID.metal or RAID.votedVersion ~= self.ai.enemyam.staticVersion
end

function RaiderTM:raidOn(RAID, frame)
	local T = RAID.TARGET
	local how = T and self:raidEnds(RAID, T)
	if how and not T.explore then
		self:raidDone(RAID, T, how, frame)
	end
	if not T and self:raidNews(RAID) or how or T and T.explore and self:raidNews(RAID) then
		local NEW = self:raidVote(RAID, frame)
		if NEW then
			self:raidGoes(RAID, NEW, "target", frame, how)
		elseif how or not T then
			NEW = self:raidExplore(RAID, frame)
			self:raidGoes(RAID, NEW, "explore", frame, how)
		end
		RAID.votedMetal, RAID.votedVersion = RAID.metal, self.ai.enemyam.staticVersion
	end
	self:raidMove(RAID, frame)
	RAID.turnFrame = frame
end

--why the target T is over, nil if it is not: done, nothing there is left that does not shoot; loses; of a cell to look at:
--seen, or fire, a tower known reaches it now. With its building dead and others there, the dearest of them
function RaiderTM:raidEnds(RAID, T)
	if T.explore then
		return self.ai.scoutedam:InSight(T.i) and "seen" or not self:raidOpen(T.i, T) and "fire" or nil
	end
	if not self.ai.enemyam.STATICS[T.id] then
		local _, _, x, z = self:raidPlace(RAID)
		local _, BUILDING = self:raidBare(T.i, RAID.UNIT.mtype, x or T.x, z or T.z)
		if not BUILDING then
			return "done"
		end
		T.id, T.x, T.z = BUILDING.id, BUILDING.POS.x, BUILDING.POS.z
		self:raidAgain(RAID)
	end
	return not self:raidWins(T.x, T.z, RAID.metal) and "loses" or nil
end

function RaiderTM:raidAgain(RAID) --its units have their MOVE again at once (MilitaryTM:linePlace)
	for _, behaviour in ipairs(RAID.UNITS) do
		behaviour.lineX = nil
	end
end

--the raid goes to T, by the road of the search of its vote; nil: nowhere, it stays where it is
function RaiderTM:raidGoes(RAID, T, event, frame, how)
	RAID.TARGET, RAID.targetFrame, RAID.dealt, RAID.hurt = T, frame, 0, 0
	RAID.votedMetal, RAID.votedVersion = RAID.metal, self.ai.enemyam.staticVersion
	if not T then
		return
	end
	RAID.targets = RAID.targets + (T.explore and 0 or 1)
	local _, _, x, z = self:raidPlace(RAID)
	local COSTS, UNIT = self.ai.scouttm:ScoutCosts(frame, RAID.UNIT), RAID.UNIT
	RAID.count = self.ai.pathgm:Path(UNIT.mtype, self.ai.alliesam.LAB_LIST, x, z, T.x, T.z, RAID.ROAD, COSTS)
	RAID.at = 1
	self:raidAgain(RAID)
	self:raidLine(RAID, T, event, how, x, z, frame)
end

--a MOVE to every unit of the raid, to the first point of the road farther from its middle than a cell and what it goes in a
--turn: who is ahead waits there for the others; at the end of the road, to the target
function RaiderTM:raidMove(RAID, frame)
	local T, x, z = RAID.TARGET, self:raidPlace(RAID)
	if not (T and x) then
		return
	end
	local ROAD, n, speed = RAID.ROAD, RAID.at, self:raidSpeed(RAID)
	local reach = self.ai.gridgm.gridSize + speed * (frame - RAID.turnFrame) / Toolbox.SECOND
	while n < RAID.count and Toolbox.DistanceSquared(x, z, ROAD[2 * n - 1], ROAD[2 * n]) < reach * reach do
		n = n + 1
	end
	RAID.at = n
	local toX, toZ = T.x, T.z
	if n < RAID.count then
		toX, toZ = ROAD[2 * n - 1], ROAD[2 * n]
	end
	for _, behaviour in ipairs(RAID.UNITS) do
		self.ai.militarytm:linePlace(behaviour, toX, toZ, frame)
	end
end

function RaiderTM:raidSpeed(RAID) --of its slowest unit
	local least = HUGE
	for _, behaviour in ipairs(RAID.UNITS) do
		least = math.min(least, behaviour.UNIT.speed or 0)
	end
	return least < HUGE and math.max(least, 1) or 1
end

function RaiderTM:raidDead(behaviour, frame) --a unit of the raid is dead; with the last one the raid is over
	local RAID = self.RAID
	if not RAID then
		return
	end
	RAID.BY_ID[behaviour.id] = nil
	RAID.metal = RAID.metal - behaviour.UNIT.metalCost
	for n, other in ipairs(RAID.UNITS) do
		if other == behaviour then
			table.remove(RAID.UNITS, n)
			break
		end
	end
	if #RAID.UNITS == 0 then
		if RAID.TARGET and not RAID.TARGET.explore then
			self:raidDone(RAID, RAID.TARGET, "dead", frame)
		end
		self:raidEnd(RAID, frame)
		self.RAID = nil
	end
end

-- the black box

--a hit of a unit of the raid on an enemy, or on it, its metal (DamageAM: what a hit is)
function RaiderTM:UnitDamaged(unit, attacker, damage)
	local RAID = DebugGM.BLACKBOX and self.RAID
	if not RAID then
		return
	end
	local unitID, damageam = unit:ID(), self.ai.damageam
	local OURS = RAID.BY_ID[unitID]
	if OURS then
		local metal = damageam:isHit(attacker, damage) and damageam:metalOf(OURS.UNIT, unitID, damage:Damage()) or 0
		RAID.hurt, RAID.hurtAll = RAID.hurt + metal, RAID.hurtAll + metal
	elseif attacker and RAID.BY_ID[attacker:ID()] and self.ai.enemyam.ENEMY_TEAMS[unit:Team()] then
		local UNIT = self.ai.armygm.DEFS[Spring.GetUnitDefID(unitID) or 0] ---@type table?
		local metal = UNIT and damageam:isHit(nil, damage) and damageam:metalOf(UNIT, unitID, damage:Damage()) or 0
		RAID.dealt, RAID.dealtAll = RAID.dealt + metal, RAID.dealtAll + metal
	end
end

--"[SGO bb] <frame> <team> raid event=start raid=1 why=- metal=540 units=10 home=162 keep=108 x=3000 z=2500 cell=812 tox=4100
--toz=2500 secs=48.0 vote=0.420 bare=150 defences=0 inside=0.55 near=0.10 deep=0.80 lone=0.90 second=0.310 known=7": the raid
--starts, or goes to another target (event=target, why: how the last one was over); what it has, what stays for the defence and what the defence asks; where
--it is, the cell, the place and the seconds of the road; the vote and its parts, the second vote, how many cells with something bare are
--known. event=explore: a cell to look at, with its vote, age (over the time of the game) and deep
function RaiderTM:raidLine(RAID, T, event, how, x, z, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local ROAD, length, lastX, lastZ = RAID.ROAD, 0, x, z
	for n = 1, RAID.count do
		length = length + Toolbox.Distance(lastX, lastZ, ROAD[2 * n - 1], ROAD[2 * n])
		lastX, lastZ = ROAD[2 * n - 1], ROAD[2 * n]
	end
	local text = "event=%s raid=%d why=%s metal=%d units=%d home=%d keep=%d x=%d z=%d cell=%d tox=%d toz=%d secs=%.1f vote=%.3f"
	text = string.format(
		text,
		event,
		RAID.id,
		how or "-",
		RAID.metal,
		#RAID.UNITS,
		(self:GuardForce()),
		self:raidKeep(),
		x,
		z,
		T.i,
		T.x,
		T.z,
		length / self:raidSpeed(RAID),
		T.vote
	)
	if T.explore then
		text = text .. string.format(" age=%.2f deep=%.2f", T.age, T.deep)
	else
		local parts = " bare=%d defences=%d inside=%.2f near=%.2f deep=%.2f lone=%.2f second=%.3f known=%d"
		text = text
			.. string.format(parts, T.bare, T.defences, T.inside, T.near, T.deep, T.lone, T.second, T.known)
	end
	DebugGM.BB(frame, self.teamId, "raid", text)
end

--"[SGO bb] <frame> <team> raid event=done raid=1 how=done cell=812 secs=61.0 dealt=150 hurt=40 metal=500": a target is over
--(raidEnds; dead: the raid is), the seconds since it was voted, the metal of the damage done and taken since, what the raid
--has left
function RaiderTM:raidDone(RAID, T, how, frame)
	if DebugGM.BLACKBOX then
		local text = "event=done raid=%d how=%s cell=%d secs=%.1f dealt=%d hurt=%d metal=%d"
		local seconds = (frame - RAID.targetFrame) / Toolbox.SECOND
		text = string.format(text, RAID.id, how, T.i, seconds, RAID.dealt, RAID.hurt, RAID.metal)
		DebugGM.BB(frame, self.teamId, "raid", text)
	end
end

--"[SGO bb] <frame> <team> raid event=end raid=1 how=dead secs=300.0 dealt=900 hurt=540 targets=4": the whole raid
function RaiderTM:raidEnd(RAID, frame)
	if DebugGM.BLACKBOX then
		local text = "event=end raid=%d how=dead secs=%.1f dealt=%d hurt=%d targets=%d"
		local seconds = (frame - RAID.frame) / Toolbox.SECOND
		text = string.format(text, RAID.id, seconds, RAID.dealtAll, RAID.hurtAll, RAID.targets)
		DebugGM.BB(frame, self.teamId, "raid", text)
	end
end

--"[SGO bb] <frame> <team> raid event=no why=metal home=108 keep=408 cell=812 missing=462": once a minute while our push is out and
--no raid is: why, the first of metal (none over the defence), target (none known), loses, stacks, road; the metal of the group, what stays; the
--cell of the best vote as if the whole group won everywhere, and the metal missing to win there, one raider at least (0 and -1: no such cell)
function RaiderTM:raidNo(frame)
	local home, keep = self:GuardForce(), self:raidKeep()
	local ALL = self:raidPick(HUGE)
	local T = ALL and self:raidVote(ALL, frame, true)
	local need = T and math.max(T.need, self.RAIDER and self.RAIDER.metalCost or 0) or 0
	local text = "event=no why=%s home=%d keep=%d cell=%d missing=%d"
	text = string.format(text, self.raidWhy, home, keep, T and T.i or 0, T and math.max(0, keep + need - home) or -1)
	DebugGM.BB(frame, self.teamId, "raid", text)
end

--a leak is over: "[SGO bb] <frame> <team> raidleak key=-3 ours=yes raid=540 home=162 metal=300 dmetal=54": if it was of our section, the
--metal of the raid that was out when it started (0: none) and of the raiders left in defence, its metal then, what it destroyed
function RaiderTM:RaidLeak(LEAK, destroyed, frame)
	local text = "key=%d ours=%s raid=%d home=%d metal=%d dmetal=%d"
	local ours = LEAK.ours and "yes" or "no"
	text = string.format(text, LEAK.key, ours, LEAK.raidMetal, LEAK.homeMetal, LEAK.born, destroyed)
	DebugGM.BB(frame, self.teamId, "raidleak", text)
end
