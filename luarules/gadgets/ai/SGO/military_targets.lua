shard_include("utility")

--the targets of a push (order 67, pandaro: the pushes vote their target), methods of MilitaryTM.
--The candidates (pushCandidates): cells of the grid (GridGM), in our lane and past the line as the spots of a push of
--order 53, each with one or more of these things:
--  mex, geo: a free spot (BuildingsTM:PushSpots, PushGeos), done once our extractor and a tower are finished there;
--  emex: an extractor or geothermal of the enemy known (EnemyAM.STATICS), destroyed first, then its spot as a free one
--  if it is a spot of a push;
--  breach: a cell of the open breach (BuildersTM:openBreach), done once a tower of ours finished covers it;
--  choke: an open choke of our lane (BuildersTM:laneChokes) with its neck in the cell, done once towers of ours finished
--  cover it for its whole width (their ranges, 2 * range each, at least its width);
--  eco, lab, nano, radar, jammer, tower: the enemy buildings known there (EnemyAM.STATICS), done once all destroyed;
--  builder: the enemy builders known there (EnemyAM.LIST: commanders, cons, engineers; not the planes), done once dead
--  or out of the cell;
--  wreck: the wrecks of the cell (EcoAM:Wrecks), done once reclaimed (the rez goes alone, as before).
--A cell never seen (ScoutedAM:Seen) is no candidate, but one with an enemy building or builder known (seen in the los):
--the dots of the radar with no type count for nothing. The cells of the other things are in our lane (InLane), past
--the line (Passed false) and reached from the middle of the base by the builder of the faction (MapGM:Reachable), all
--of them by the centre of the cell. The builder of the push (pushBuilder) is needed only where we build: mex, geo,
--breach, choke (build). The point of a candidate: its first spot, else its geo, else the neck of its choke, else the
--centre of the cell.
--The material of a candidate (order 67, 2), in metal: what we take from them and what we gain, every thing of the cell
--summed. An enemy building (BuildingValue): its metal + its build power + its production * the time to build it again
--(its build time over the build power of the enemy builder of its level: the T1 builder of its side, FactionLists, or
--for level 2 and more the con of the first advanced lab that one makes: enemyBuildPower); the production, metal a
--second: its energy (Players.EnergyOf) over ENERGY_METAL + the metal it extracts at the closest spot. A radar its radar
--range * RADAR_PART more, a jammer its jamming range * JAMMER_PART (pandaro). The towers count there too, and in the
--estimate (pandaro: twice). An enemy builder (BuilderValue): (metal + build power) * BUILDER_PART of its level, a
--commander * COMMANDER_PART. What we gain: a spot of a push (free, or of the enemy: we take it after) as an extractor
--of ours with our builder of the faction in place of theirs; a geo so with our geothermal; the wrecks their metal

--The vote (order 67, 3; pushVote), for every candidate:
--  appetite = log(1 + material) / log(1 + the highest material of the candidates) + choke (1 or 0) + breach (1 or 0);
--  trust = 1 - the age of what we know of the cell (ScoutedAM:Age; 0 if its centre is in our sight or radar now, as
--  ScoutedAM:Known: order 68), (1 - age / the time of the game) * arrival / (arrival + age), from 0 to 1 (order 73,
--  pandaro: a cell never seen is 0; arrival = the seconds the closest enemy army takes to come there (the closest
--  blob of the ground that hits the ground, its distance over its speed: blobSpeed); 1 with no enemy army known, or
--  one with no speed known);
--  trust is for the vote and the gathering only: after the start the push goes by the estimate (MilitaryEscort);
--  success = the estimate of the army there (Estimate, and the enemy armies that are closer to it than our army, not in
--  that fight: pushEstimate) * trust. It is tried over StartAt (order 75: 2 (1 - boldness), was 1), at ENTER at
--  least if an enemy tower known covers the point (towerAt), as before; one that builds only with a builder of the
--  push (pushBuilder);
--  boldness, from 0 to 1 = (mex + advantage + area + cover + target + tech) / 5 (boldSignals): mex our
--  extractors finished (of the alliance) over them and the enemy ones (EcoAM, the spots of the enemy); advantage the
--  metal of the armed mobile units of the alliance finished over it and the army of the enemy known (EnemyAM:ArmyMetal and
--  the pile); area the cells behind our line (Passed) over the cells our builder of the faction reaches from the base;
--  cover the cells in our radar or sight over all (area and cover once a minute: lookBoldness); target 1 with no enemy
--  there, else 1 - 1 / success, 0 at least; tech the level
--  of the armed mobile units of the alliance finished, by their metal, less the one of the enemy known (level 1 with
--  none), from -2 to 2 (pandaro: a T2 alone weighs little). No signal of the enemy labs (order 69, pandaro: two labs
--  of a player do not fear more than one);
--  vote = appetite * (1 - (1 - boldness) * distance), the distance the mean of the one from the middle of our army and
--  the one from the middle of our base, each over the highest of the candidates.
--The target is the candidate tried with the highest vote; why it may not be tried (why): defended (under StartAt,
--or under ENTER below an enemy tower), skip (pushSkip), nobuilder. The black box: a line pushall once a minute with all
--the candidates of the vote (pushAllLine, order 69). VOTE_MODE: 1 log (this one); 2 sum (off): material / the
--highest + choke + breach + (1 - the distance from the army / the highest) + (1 - the one from the base / the highest),
--no success in it; 3 split (off): as log, with material / the highest in place of the logarithm (a number, for the suite)

local VOTE_MODE = 1 --@tune 1 3
local ENERGY_METAL = 65 --energy for a metal (pandaro: energy / 65)
local RADAR_PART = 0.01 --of the radar range, in metal (pandaro)
local JAMMER_PART = 0.02 --of the jamming range, in metal (pandaro)
local BUILDER_PART = { 0.75, 0.5 } --of an enemy builder of level 1, of level 2 or more (pandaro)
local COMMANDER_PART = 1

--the kinds of a candidate, in the order of its name in the black box (KindOf)
local KINDS =
	{ "mex", "geo", "emex", "breach", "choke", "eco", "lab", "nano", "radar", "jammer", "tower", "builder", "wreck" }
MilitaryTM.TARGET_KINDS = KINDS

--a candidate, used again: the counts of every kind, its cell, its point, and the spots and geos of a push in it
local function newTarget()
	local T = { SPOTS = {}, GEOS = {}, spotCount = 0, geoCount = 0 }
	for _, kind in ipairs(KINDS) do
		T[kind] = 0
	end
	return T
end

function MilitaryTM:initTargets()
	self.PUSH_TARGETS = {} ---@type table[] the candidates of the last pushCandidates, by the vote after pushVote
	self.pushTargetCount = 0 ---@type integer how many in PUSH_TARGETS
	self.PUSH_TARGET_AT = {} ---@type table<integer, table?> cell -> its candidate in PUSH_TARGETS
	self.CANDIDATE_SPOTS, self.CANDIDATE_GEOS = {}, {} ---@type integer[], integer[] of PushSpots and PushGeos
	self.ENEMY_POWER = {} ---@type table<string, number> side and level -> build power (enemyBuildPower)
	self.BLOB_SPEED = {} ---@type table<integer, number> blob ID -> its speed, for a vote (enemyArrival)
	--the signals of the boldness (boldSignals), area and cover once a minute (lookBoldness, at frame)
	self.BOLD = { mex = 0, advantage = 0, area = 0, cover = 0, tech = 0, frame = -math.huge }
end

--the candidate of the cell i, a new one if it has none; its point the centre of the cell until a thing gives another
function MilitaryTM:pushTargetAt(i)
	local T = self.PUSH_TARGET_AT[i]
	if T then
		return T
	end
	local count = self.pushTargetCount + 1
	T = self.PUSH_TARGETS[count] or newTarget()
	self.PUSH_TARGETS[count], self.pushTargetCount, self.PUSH_TARGET_AT[i] = T, count, T
	for _, kind in ipairs(KINDS) do
		T[kind] = 0
	end
	local POS = self.ai.gridgm.CELLS[i].POS
	T.i, T.x, T.z, T.centreX, T.centreZ, T.point = i, POS.x, POS.z, POS.x, POS.z, nil
	T.spotCount, T.geoCount, T.chokeX, T.chokeZ, T.chokeWidth, T.known = 0, 0, nil, nil, 0, false
	T.material = 0
	return T
end

--the point of the candidate: the first that sets it of spot (3), geo (2), choke (1); the centre with none
local function setPoint(T, x, z, rank)
	if not T.point or rank > T.point then
		T.x, T.z, T.point = x, z, rank
	end
end

local function levelOf(UNIT) --1, 2, 3... (EnemyAM)
	return math.max(1, math.floor(UNIT.techLevel or 1))
end

--the value of a building (see the top): with an extraction at a spot of worth (the metal of the spot of MapGM), and the
--build power of the builder that would make it again (0: no production counted)
function MilitaryTM.BuildingValue(UNIT, worth, buildPower)
	local production = Players.EnergyOf(UNIT) / ENERGY_METAL + (UNIT.extractsMetal or 0) * (worth or 0)
	local rebuild = buildPower > 0 and (UNIT.buildTime or 0) / buildPower or 0
	local value = UNIT.metalCost + (UNIT.buildSpeed or 0) + production * rebuild
	return value + (UNIT.radarDistance or 0) * RADAR_PART + (UNIT.radarDistanceJam or 0) * JAMMER_PART
end

function MilitaryTM.BuilderValue(UNIT) --the value of an enemy builder (see the top)
	local part = UNIT.category == "commander" and COMMANDER_PART or BUILDER_PART[math.min(levelOf(UNIT), 2)]
	return (UNIT.metalCost + (UNIT.buildSpeed or 0)) * part
end

--the build power of the enemy builder of the level of UNIT (see the top), kept by side and level; 0 if none
function MilitaryTM:enemyBuildPower(UNIT)
	local level = math.min(levelOf(UNIT), 2)
	local key = tostring(UNIT.side) .. level
	local power = self.ENEMY_POWER[key]
	if power then
		return power
	end
	local UNITS, FACTION = self.ai.armygm.UNITS, FactionLists and FactionLists[UNIT.side] ---@type table, table?
	local BUILDER = FACTION and UNITS[FACTION.builder] ---@type table?
	if BUILDER and level >= 2 then
		local ADVANCED = nil ---@type table?
		for _, name in ipairs(BUILDER.BUILDS) do
			local LAB = UNITS[name]
			if not ADVANCED and LAB and LAB.isFactory and levelOf(LAB) >= 2 then
				for _, made in ipairs(LAB.BUILDS) do
					local CON = UNITS[made]
					if not ADVANCED and CON and CON.category == "con" and not CON.isImmobile then
						ADVANCED = CON
					end
				end
			end
		end
		BUILDER = ADVANCED
	end
	power = BUILDER and BUILDER.buildSpeed or 0
	self.ENEMY_POWER[key] = power
	return power
end

--the metal of the spot of a push closest to x, z within the reach of an extractor (EcoAM:takeSpot), 0 if none
function MilitaryTM:spotWorth(x, z)
	local best, least = 0, (Game.extractorRadius or 0) ^ 2
	for _, spot in ipairs(self.ai.buildingstm.SPOTS) do
		local distance = (spot.x - x) ^ 2 + (spot.z - z) ^ 2
		if distance <= least then
			best, least = spot.metal or 0, distance
		end
	end
	return best
end

--the cell i of a thing that is not a spot: in our lane, past the line, reached from the middle of the base by UNIT
function MilitaryTM:pushCell(i, UNIT, baseX, baseZ)
	local buildingstm, POS = self.ai.buildingstm, self.ai.gridgm.CELLS[i].POS
	return buildingstm:InLane(POS.x, POS.z)
		and buildingstm:Passed(POS.x, POS.z) == false
		and self.ai.mapgm:Reachable(UNIT.mtype, baseX, baseZ, POS.x, POS.z)
end

--the kind of an enemy building of the candidates
local function buildingKind(UNIT)
	local category = UNIT.category
	if category == "mex" or category == "geo" then
		return "emex"
	elseif UNIT.isFactory then
		return "lab"
	elseif category == "nano" or category == "radar" or category == "jammer" then
		return category
	elseif (UNIT.maxRange or 0) > 0 then
		return "tower"
	end
	return "eco"
end
MilitaryTM.BuildingKind = buildingKind

--an enemy builder of the candidates: mobile, not a plane, a commander, con or engineer
local function isBuilder(UNIT)
	local category = UNIT.category
	return not UNIT.isImmobile
		and UNIT.mtype ~= "air"
		and (category == "commander" or category == "con" or category == "engineer")
end
MilitaryTM.IsEnemyBuilder = isBuilder

--the candidates of a push in PUSH_TARGETS (see the top); how many. Without the builder of the faction or the middle of the
--base, none
function MilitaryTM:pushCandidates()
	local AT = self.PUSH_TARGET_AT
	for i in pairs(AT) do
		AT[i] = nil
	end
	self.pushTargetCount = 0
	local buildingstm, builderstm = self.ai.buildingstm, self.ai.builderstm
	local FACTION = builderstm and builderstm.FACTION ---@type table?
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	local baseX, baseZ = buildingstm:BaseCentre()
	if not UNIT or not baseX then
		return 0
	end
	local grid, UNITS = self.ai.gridgm, self.ai.armygm.UNITS
	local MEX, GEO, power = UNITS[FACTION.mex], UNITS[FACTION.geo], UNIT.buildSpeed or 0 ---@type table?, table?, number
	local SPOTS = self.CANDIDATE_SPOTS
	for n = 1, buildingstm:PushSpots(UNIT, baseX, baseZ, baseX, baseZ, SPOTS) do
		local k = SPOTS[n]
		local x, z = buildingstm:SpotAt(k)
		local T = self:pushTargetAt(grid:RawPosToIndex(x, z))
		local enemy = self.ai.ecoam:SpotState(buildingstm.SPOTS[k]) == "enemy"
		T.mex = T.mex + (enemy and 0 or 1) --the enemy one is its extractor (emex: enemyCandidates)
		T.spotCount = T.spotCount + 1
		T.SPOTS[T.spotCount] = k
		T.material = T.material + (MEX and MilitaryTM.BuildingValue(MEX, buildingstm.SPOTS[k].metal, power) or 0)
		setPoint(T, x, z, 3)
	end
	local GEOS = self.CANDIDATE_GEOS
	for n = 1, buildingstm.PushGeos and buildingstm:PushGeos(UNIT, baseX, baseZ, GEOS) or 0 do
		local spot = buildingstm.GEOS[GEOS[n]]
		local T = self:pushTargetAt(grid:RawPosToIndex(spot.x, spot.z))
		local enemy = self.ai.ecoam:SpotState(spot) == "enemy"
		T.geo = T.geo + (enemy and 0 or 1)
		T.geoCount = T.geoCount + 1
		T.GEOS[T.geoCount] = GEOS[n]
		T.material = T.material + (GEO and MilitaryTM.BuildingValue(GEO, 0, power) or 0)
		setPoint(T, spot.x, spot.z, 2)
	end
	self:breachCandidates(UNIT, baseX, baseZ)
	self:enemyCandidates(UNIT, baseX, baseZ)
	self:wreckCandidates(UNIT, baseX, baseZ)
	self:dropUnseen()
	return self.pushTargetCount
end

--the cells of the open breach and the open chokes of our lane as candidates (BuildersTM, see the top)
function MilitaryTM:breachCandidates(UNIT, baseX, baseZ)
	local builderstm, grid = self.ai.builderstm, self.ai.gridgm
	if not builderstm.openBreach then
		return
	end
	for n = 1, builderstm:openBreach() do
		local i = grid:RawPosToIndex(builderstm.BREACH_X[n], builderstm.BREACH_Z[n])
		if i and self:pushCell(i, UNIT, baseX, baseZ) then
			local T = self:pushTargetAt(i)
			T.breach = 1
		end
	end
	builderstm:laneChokes()
	for n = 1, builderstm.chokeCount do
		local x, z = builderstm.CHOKE_X[n], builderstm.CHOKE_Z[n]
		local i = grid:RawPosToIndex(x, z)
		if i and self:pushCell(i, UNIT, baseX, baseZ) then
			local T = self:pushTargetAt(i)
			T.choke, T.chokeX, T.chokeZ, T.chokeWidth = 1, x, z, builderstm.CHOKE_W[n]
			setPoint(T, x, z, 1)
		end
	end
end

--the enemy buildings known (EnemyAM.STATICS) and the enemy builders known (EnemyAM.LIST, with their type) by cell, as
--candidates: known, so seen
function MilitaryTM:enemyCandidates(UNIT, baseX, baseZ)
	local enemyam = self.ai.enemyam
	for _, BUILDING in pairs(enemyam.STATICS or {}) do
		local i = BUILDING.INDEX
		if self.PUSH_TARGET_AT[i] or self:pushCell(i, UNIT, baseX, baseZ) then
			local T = self:pushTargetAt(i)
			local BUILT = BUILDING.UNIT
			local kind = buildingKind(BUILT)
			T[kind], T.known = T[kind] + 1, true
			local worth = (BUILT.extractsMetal or 0) > 0 and self:spotWorth(BUILDING.POS.x, BUILDING.POS.z) or 0
			T.material = T.material + MilitaryTM.BuildingValue(BUILT, worth, self:enemyBuildPower(BUILT))
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST or {}) do
		local i, ENEMY_UNIT = ENEMY.INDEX, ENEMY.UNIT
		if i and type(ENEMY_UNIT) == "table" and isBuilder(ENEMY_UNIT) then
			if self.PUSH_TARGET_AT[i] or self:pushCell(i, UNIT, baseX, baseZ) then
				local T = self:pushTargetAt(i)
				T.builder, T.known = T.builder + 1, true
				T.material = T.material + MilitaryTM.BuilderValue(ENEMY_UNIT)
			end
		end
	end
end

--the cells with wrecks (EcoAM:Wrecks), as candidates
function MilitaryTM:wreckCandidates(UNIT, baseX, baseZ)
	local ecoam, grid = self.ai.ecoam, self.ai.gridgm
	for i = 1, grid.gridArea do
		local rez, reclaim = ecoam:Wrecks(i)
		if rez + reclaim > 0 and (self.PUSH_TARGET_AT[i] or self:pushCell(i, UNIT, baseX, baseZ)) then
			local T = self:pushTargetAt(i)
			T.wreck, T.material = 1, T.material + rez + reclaim
		end
	end
end

--out of PUSH_TARGETS the cells never seen (ScoutedAM:Seen), but the ones with an enemy known (see the top)
function MilitaryTM:dropUnseen()
	local scoutedam, PUSH_TARGETS, AT, count = self.ai.scoutedam, self.PUSH_TARGETS, self.PUSH_TARGET_AT, 0
	for n = 1, self.pushTargetCount do
		local T = PUSH_TARGETS[n]
		if T.known or scoutedam:Seen(T.i) then
			count = count + 1
			PUSH_TARGETS[n], PUSH_TARGETS[count] = PUSH_TARGETS[count], T
		else
			AT[T.i] = nil
		end
	end
	self.pushTargetCount = count
end

--we build there: a spot (free or of the enemy), a geo, the breach, a choke (the builder of the push is needed)
function MilitaryTM.TargetBuilds(T)
	return T.spotCount + T.geoCount + T.breach + T.choke > 0
end

--the name of the kinds of the candidate, as "emex+tower": the black box
function MilitaryTM.KindOf(T)
	local name = nil ---@type string?
	for _, kind in ipairs(KINDS) do
		if T[kind] > 0 then
			name = name and name .. "+" .. kind or kind
		end
	end
	return name or "none"
end

-- the vote (3)

local mathLog, mathMax, mathMin, mathSqrt = math.log, math.max, math.min, math.sqrt
local HUGE = math.huge
local MOBILE = { "G", "A", "S" } --the mobile kinds of BlobsAM

--the appetite of a candidate: its material over the highest (by their logarithm, or as they are with split), choke, breach
function MilitaryTM.Appetite(material, most, choke, breach, split)
	local part = 0
	if most > 0 and split then
		part = material / most
	elseif most > 0 then
		part = mathLog(1 + material) / mathLog(1 + most)
	end
	return part + choke + breach
end

--the trust in what we know of a cell, from 0 to 1 (order 73): (1 - age / time) * arrival / (arrival + age); age, time of
--the game and the seconds the closest enemy army takes to come (nil: none, or its speed not known: the factor is 1)
function MilitaryTM.Trust(age, time, arrival)
	local part
	if time <= 0 then
		part = age <= 0 and 1 or 0
	else
		part = mathMin(1, mathMax(0, 1 - age / time))
	end
	if not arrival or arrival == HUGE or age <= 0 then
		return part
	end
	return part * arrival / (arrival + age)
end

--the boldness from its signals (see the top), from 0 to 1
function MilitaryTM.Boldness(mex, advantage, area, cover, target, tech)
	return mathMin(1, mathMax(0, (mex + advantage + area + cover + target + tech) / 5))
end

--the vote of log and split
function MilitaryTM.VoteOf(appetite, boldness, distance)
	return appetite * (1 - (1 - boldness) * distance)
end

--an enemy tower known covers x, z for the builder of the faction (ThreatAM:ThreatParts, static)
function MilitaryTM:towerAt(x, z)
	local FACTION = self.ai.builderstm.FACTION ---@type table?
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	return UNIT ~= nil and i ~= nil and self.ai.threatam:ThreatParts(UNIT, i) > 0
end

--the estimate of the line at x, z for a push (see the top): Estimate, with the mobile blobs of the enemy not in its fight
--that are closer to x, z than the middle of the line, all that they hit of its layer. The estimate, the metal of the
--enemy in it, and (order 70, the black box) how many blobs: the one of the fight and the ones added
function MilitaryTM:pushEstimate(LINE, x, z)
	local estimate = self:Estimate(LINE, x, z, nil)
	local FIGHT = self.FIGHT
	if not FIGHT then
		return estimate, 0, 0
	end
	local layer, ours, enemy = self:layerAt(LINE, x, z), FIGHT.ours, FIGHT.enemy
	local far = Toolbox.DistanceSquared(LINE.x, LINE.z, x, z)
	local more, blobs = 0, FIGHT.enemy > 0 and 1 or 0
	for _, kind in ipairs(MOBILE) do
		for _, BLOB in ipairs(self.ai.blobsam:Blobs(kind)) do
			local threat = BLOB.KNOWN.THREAT[layer] + BLOB.GUESS.THREAT[layer]
			local closer = threat > 0 and Toolbox.DistanceSquared(BLOB.POS.x, BLOB.POS.z, x, z) < far
			if closer and not self:inFight(BLOB, x, z, FIGHT.radius, layer) then
				more = more + threat
				blobs = blobs + 1
			end
		end
	end
	if more == 0 then
		return estimate, enemy, blobs
	end
	return ours / (enemy + more), enemy + more, blobs
end

--the seconds the closest enemy army (a blob of the ground that hits the ground) takes to come to x, z; nil if none, or
--if its speed is not known. The speeds of the blobs kept in BLOB_SPEED for a vote
function MilitaryTM:enemyArrival(x, z)
	local best, least = nil, HUGE ---@type table?, number
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local distance = Toolbox.DistanceSquared(BLOB.POS.x, BLOB.POS.z, x, z)
		if BLOB.KNOWN.THREAT.G + BLOB.GUESS.THREAT.G > 0 and distance < least then
			best, least = BLOB, distance
		end
	end
	if not best then
		return nil
	end
	local speed = self.BLOB_SPEED[best.id]
	if not speed then
		speed = self:blobSpeed(best)
		self.BLOB_SPEED[best.id] = speed
	end
	return speed > 0 and mathSqrt(least) / speed or nil
end

--the success of the push of the line at the candidate (see the top), in T: estimate, enemy, trust, success, defended
function MilitaryTM:pushSuccess(LINE, T)
	local estimate, enemy, blobs = self:pushEstimate(LINE, T.x, T.z)
	local scoutedam = self.ai.scoutedam
	local seen = scoutedam:Known(T.i, 0)
	local age = seen and 0 or scoutedam:Age(T.i) / Toolbox.SECOND --seen now: 0 (order 68)
	local arrival = self:enemyArrival(T.x, T.z)
	local trust = MilitaryTM.Trust(age, self.ai.game:Frame() / Toolbox.SECOND, arrival)
	T.estimate, T.enemy, T.trust = estimate, enemy, trust
	T.blobs, T.age, T.arrival, T.seen = blobs, age, arrival, seen --order 70, the black box (pushWhy)
	T.success = trust > 0 and estimate * trust or 0
	T.defended = self:towerAt(T.x, T.z)
	return T.success
end

--the estimate of the push going, at the target (order 71, pandaro): what we see now, without the trust; in T.success too
function MilitaryTM:pushNow(LINE, T)
	self:pushSuccess(LINE, T)
	T.success = T.estimate
	return T.estimate
end

--the estimate under which the push on its way ends (order 71, pandaro), at every turn (order 72): 1 - the boldness of
--its target T now, with the signals of now (lookBoldness, boldSignals) and the target one from the estimate of now (after
--pushNow, as in the vote); in T.exitAt (the black box: pushWhy)
function MilitaryTM:pushExitAt(T)
	self:lookBoldness(Spring.GetGameFrame())
	self:boldSignals()
	T.exitAt = 1 - self:boldnessOf(T)
	return T.exitAt
end

local function level(UNIT) --of a unit in the tech: 1 to 3, as Players.Facts
	return mathMin(3, mathMax(1, math.floor(UNIT.techLevel or 1)))
end

local function isArmy(UNIT) --a mobile unit that shoots, not a commander (EnemyAM)
	return not UNIT.isImmobile and (UNIT.maxRange or 0) > 0 and UNIT.category ~= "commander"
end

--the signals of the boldness but target (see the top), in BOLD; area and cover of the last lookBoldness
function MilitaryTM:boldSignals()
	local BOLD, alliesam, enemyam = self.BOLD, self.ai.alliesam, self.ai.enemyam
	local mex, ours, oursLevel = 0, 0, 0
	for _, team in ipairs(alliesam.TEAMS) do
		for _, CARD in ipairs(alliesam:List(team, "mex")) do
			mex = mex + (CARD.finished and 1 or 0)
		end
	end
	for _, CARD in ipairs(alliesam.ALL) do
		local UNIT = CARD.UNIT
		if CARD.finished and UNIT and isArmy(UNIT) then
			ours, oursLevel = ours + UNIT.metalCost, oursLevel + UNIT.metalCost * level(UNIT)
		end
	end
	local theirMex = 0
	for _, SPOT in ipairs(self.ai.ecoam.SPOTS or {}) do
		theirMex = theirMex + (SPOT.state == "enemy" and 1 or 0)
	end
	local theirs, theirsLevel = 0, 0
	for _, ENEMY in ipairs(enemyam.LIST) do
		local UNIT = ENEMY.UNIT
		if type(UNIT) == "table" and isArmy(UNIT) then
			theirs, theirsLevel = theirs + UNIT.metalCost, theirsLevel + UNIT.metalCost * level(UNIT)
		end
	end
	for _, UNIT in pairs(enemyam.PILE_UNIT or {}) do
		theirs, theirsLevel = theirs + UNIT.metalCost, theirsLevel + UNIT.metalCost * level(UNIT)
	end
	local army = enemyam:ArmyMetal() + enemyam:PileMetal()
	BOLD.mex = mex + theirMex > 0 and mex / (mex + theirMex) or 0
	BOLD.advantage = ours + army > 0 and ours / (ours + army) or 0
	local oursTech = ours > 0 and oursLevel / ours or 1
	BOLD.tech = oursTech - (theirs > 0 and theirsLevel / theirs or 1)
	return BOLD
end

--area and cover of the boldness (see the top), once a minute; true if made again
function MilitaryTM:lookBoldness(frame)
	local BOLD = self.BOLD
	if frame < BOLD.frame + Toolbox.MINUTE then
		return false
	end
	BOLD.frame = frame
	local grid, buildingstm, mapgm = self.ai.gridgm, self.ai.buildingstm, self.ai.mapgm
	local FACTION = self.ai.builderstm.FACTION ---@type table?
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	local baseX, baseZ = buildingstm:BaseCentre()
	local allyId, behind, reached, covered = self.ai.allyId, 0, 0, 0
	for i = 1, grid.gridArea do
		local POS = grid.CELLS[i].POS
		if UNIT and baseX and mapgm:Reachable(UNIT.mtype, baseX, baseZ, POS.x, POS.z) then
			reached = reached + 1
			behind = behind + (buildingstm:Passed(POS.x, POS.z) == true and 1 or 0)
		end
		local seen = Spring.IsPosInLos(POS.x, POS.y, POS.z, allyId) or Spring.IsPosInRadar(POS.x, POS.y, POS.z, allyId)
		covered = covered + (seen and 1 or 0)
	end
	BOLD.area = reached > 0 and behind / reached or 0
	BOLD.cover = covered / grid.gridArea
	return true
end

--the estimate over which a candidate is tried and a push starts (order 75, pandaro: "proviamo"): 2 (1 - boldness),
--the boldness of the team with the target signal at 0 (BuildersTM:boldNow, as order 73: the target signal comes from
--the estimate itself); 1 at 0.5 as the old START_ESTIMATE, 2 at 0, 0 at 1: twice the exit on the march (1 - boldness)
function MilitaryTM:StartAt()
	return 2 * (1 - self.ai.builderstm:boldNow())
end

--the boldness of a candidate T (target: see the top) with the signals of BOLD
function MilitaryTM:boldnessOf(T)
	local BOLD = self.BOLD
	local target = T.enemy <= 0 and 1 or (T.success > 0 and mathMax(0, 1 - 1 / T.success) or 0)
	T.target = target
	return MilitaryTM.Boldness(BOLD.mex, BOLD.advantage, BOLD.area, BOLD.cover, target, BOLD.tech)
end

local function byVote(a, b) --of two with the same vote, the one with more material (Utility.Sort)
	return a.material > b.material
end

--the vote of the candidates of the line (see the top): PUSH_TARGETS by the vote, the best first, each with try (it
--may be tried). How many, and the target (the first tried; nil if none) and why none (estimate, nobuilder). Order 72:
--with the push arrived (the hold, MilitaryTM:pushHold) its target is a candidate, if the cells do not give it
function MilitaryTM:pushVote(LINE)
	local count = self:pushCandidates()
	local PUSH = self.pushArrived and self.PUSH ---@type table|false
	if PUSH and not self.PUSH_TARGET_AT[PUSH.i] then --order 72: the target of the push held is a candidate
		local C = MilitaryTM.CopyTarget(PUSH, self:pushTargetAt(PUSH.i))
		C.kind, C.exitAt, count = nil, nil, self.pushTargetCount
	end
	if count == 0 then
		return 0, nil, nil
	end
	local SPEED = self.BLOB_SPEED
	for id in pairs(SPEED) do
		SPEED[id] = nil
	end
	local frame = Spring.GetGameFrame()
	self:lookBoldness(frame)
	self:boldSignals()
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local TARGETS, most, armyMost, baseMost = self.PUSH_TARGETS, 0, 0, 0
	for n = 1, count do
		local T = TARGETS[n]
		self:pushSuccess(LINE, T)
		T.armyD = mathSqrt(Toolbox.DistanceSquared(LINE.x, LINE.z, T.x, T.z))
		T.baseD = mathSqrt(Toolbox.DistanceSquared(baseX, baseZ, T.x, T.z))
		most, armyMost, baseMost = mathMax(most, T.material), mathMax(armyMost, T.armyD), mathMax(baseMost, T.baseD)
	end
	local builder, reason, startAt = nil, "estimate", self:StartAt() ---@type boolean?, string, number
	for n = 1, count do
		local T = TARGETS[n]
		local fromArmy = armyMost > 0 and T.armyD / armyMost or 0
		local fromBase = baseMost > 0 and T.baseD / baseMost or 0
		T.distance = (fromArmy + fromBase) / 2
		T.boldness = self:boldnessOf(T)
		if VOTE_MODE == 2 then
			T.appetite = MilitaryTM.Appetite(T.material, most, T.choke, T.breach, true)
			T.vote = T.appetite + (1 - fromArmy) + (1 - fromBase)
		else
			T.appetite = MilitaryTM.Appetite(T.material, most, T.choke, T.breach, VOTE_MODE == 3)
			T.vote = MilitaryTM.VoteOf(T.appetite, T.boldness, T.distance)
		end
		T.score = T.vote
		local tower = T.defended and T.success < MilitaryTM.ENTER --ENTER at least under a tower, as before
		T.why = (not (T.success > startAt) or tower) and "defended" or (T.i == self.pushSkip and "skip") or nil
		T.try = T.why == nil
		if T.try and MilitaryTM.TargetBuilds(T) then
			if builder == nil then
				builder = self:pushBuilder()
			end
			T.try, reason = builder, builder and reason or "nobuilder"
			T.why = not builder and "nobuilder" or nil
		end
	end
	Utility.Sort(TARGETS, count, byVote)
	self:pushAllLine(frame, count)
	for n = 1, count do
		if TARGETS[n].try then
			return count, TARGETS[n], nil
		end
	end
	return count, nil, reason
end

--"[SGO bb] <frame> <team> pushall candidates=31 all=emex+tower:812:420:1.00:0.80:1.60:0.45:0.30:0.84:y:-;mex:..."
--once a minute at a vote (order 69): all its candidates by the vote, as c1-c3 of pushvote (kind, cell, material,
--appetite, trust, success, boldness, distance, vote, y if it may be tried, else n) and why not (see the top; - if tried)
function MilitaryTM:pushAllLine(frame, count)
	if not DebugGM.BLACKBOX or frame < (self.pushAllFrame or -HUGE) + Toolbox.MINUTE then
		return
	end
	self.pushAllFrame = frame
	local line = string.format("candidates=%d all=", count)
	for n = 1, count do
		local C = self.PUSH_TARGETS[n]
		line = line
			.. string.format(
				"%s%s:%d:%d:%.2f:%.2f:%.2f:%.2f:%.2f:%.2f:%s:%s",
				n > 1 and ";" or "",
				MilitaryTM.KindOf(C),
				C.i,
				C.material,
				C.appetite,
				C.trust,
				mathMin(C.success, 99),
				C.boldness,
				C.distance,
				C.vote,
				C.try and "y" or "n",
				C.why or "-"
			)
	end
	DebugGM.BB(frame, self.teamId, "pushall", line)
end
