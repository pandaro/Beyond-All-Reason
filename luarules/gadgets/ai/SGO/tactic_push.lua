shard_include("utility")

--what the army of the ground does, and against whom (order 90), methods of TacticTM. MilitaryTM knows who is in the
--army and where each one stands: it asks here the state of the army and its target, and says what happens (its line
--gone, how many are there, arrived, called back to a hunt). Nothing here gives an order. Every decision is taken in the
--turn of the army, where MilitaryTM asks it: the end of a push before the posts (pushKeep, makePosts), fight or go back
--in the turn of its line (armyFight), the rest once its lines are made (armyTurn).
--The army has a state (army, order 59): line, on our line; push, all of it to a target beyond the line; back, on the
--line moved back.
--A push (order 53), one at a time, to a target by the vote (order 67, pushVote; the cells of our
--lane past the line, with spots, the breach, chokes, enemy buildings and builders known, wrecks), the one tried with
--the highest vote (tried over StartAt, order 75), only with the army on the line (order 59: never from back), no
--fight of the army under START_ESTIMATE, our advanced lab not being built (t2Building); where it builds, a builder
--that may take it (an expander of level 1 or the commander, alive and not fled: pushBuilder). First it gathers at the cell
--of the section closest to the point of the target, and goes once GATHER_SHARE of its units are within GATHER_REACH of
--it, never before (order 88); it gathers only while GATHER_SHARE of the metal of the army of the ground of the team is of
--the army of the line (armySparse, why sparsi); while it gathers the vote is made again at every turn and another target
--that wins takes its place, none and the gather falls (why=estimate, nobuilder, spots); when the gather starts the scout
--closest to the point goes there (order 56, MilitaryTM:sendPushScout). The gather falls (a line push cancel, gatherFalls)
--and an open push ends (back on the line by MOVE) when the army is not on the line, fights under EXIT (order 60: a fight
--between EXIT and START_ESTIMATE only keeps a new push from starting) or the advanced lab starts (t2). After the start
--the target stays until it is done (pushFinished: what «taken» is for its kinds), its estimate there (without the trust,
--order 71) falls under 1 - the boldness (exit), or the army is gone. Order 72 (pandaro), the hold: arrived, the push
--votes again at every turn (pushHold), its target among the candidates, and goes from where it is to another one tried
--with a higher vote (pushSwitch), never with a building of ours under way on its target (pushBuilding). A building order
--beyond the line calls a push to its place (order 90): tactic_call.lua. No gather while
--the army comes back from a push (returning, why rientro).
--Fight or go back (order 59, pandaro; armyFight), in a fight for MIN_ENGAGE, its estimate (fightEstimate): EXIT or
--over (order 60, pandaro; START_ESTIMATE before) it fights (MilitaryTM:lineFight); under it, pushing, the push ends
--(leave), and on the line or after a push (leave, exit) the army goes back. On the line again as soon as the estimates at
--the front and against the closest blob are over START_ESTIMATE (backEstimate), or at once with no unit left (order 86,
--why vuoto: the new units have their post at the front again). These estimates count the armies of the other teams of the
--alliance there: the army does not leave a fight that the alliance holds. The push (its vote, its start, its exit) counts
--the team alone. The units with no post (the opening) gather or fight, by the squad alone: formLeaves.
--Who may pass the line (order 90, MayGo). Pandaro: "no unit but a scout that goes to scout may go out of the line, for no
--reason. In the push the army goes beyond the line: only then. That is the way to advance, one does not go out for
--anything else". Order 95 (pandaro): but who is called on who hits a building or a builder of ours, to its range, if the
--alliance is even there (MayCallOut, EvenThere). For the army, all that goes by MilitaryB, the rez too; not the builders
--and the commander (by the boldness), nor the planes (the reviewer: the line is on the ground).
--The black box: a line frontline at every change of state; a line push at every step of a push: gather, cancel, start,
--arrive, hold (once a minute), done, recall, t2, t3, leave, exit, dead, nobuilder (order 67: with the cell and the kinds
--of the target, and end= at its end); a line pushvote at every choice of the target, a line boldness once a minute

--The targets of a push (order 67, pandaro: the pushes vote their target).
--The candidates (pushCandidates): cells of the grid (GridGM), in our lane and past the line as the spots of a push of
--order 53, each with one or more of these things:
--  mex, geo: a free spot (BuildingsTM:PushSpots, PushGeos), done once our extractor and a tower are finished there;
--  emex: an extractor or geothermal of the enemy known (EnemyAM.STATICS), destroyed first, then its spot as a free one
--  if it is a spot of a push;
--  breach: a cell of the open breach (StaticTM:openBreach), done once a tower of ours finished covers it;
--  choke: an open choke of our lane (StaticTM:laneChokes) with its neck in the cell, done once towers of ours finished
--  cover it for its whole width (their ranges, 2 * range each, at least its width);
--  eco, lab, nano, radar, jammer, tower: the enemy buildings known there (EnemyAM.STATICS), done once all destroyed;
--  builder: the enemy builders known there (EnemyAM.LIST: commanders, cons, engineers; not the planes), done once dead
--  or out of the cell;
--  wreck: the wrecks of the cell (EcoAM:Wrecks), done once reclaimed (the rez goes alone, as before).
--A cell never seen (ScoutedAM:Seen) is no candidate, but one with an enemy building or builder known (seen in the los):
--the dots of the radar with no type count for nothing. The cells of the other things are in our lane (InLane), past
--the line (BehindLine false) and reached from the middle of the base by the builder of the faction (MapGM:Reachable), all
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
--  blob of the ground that hits the ground, its distance over its speed: EnemyAM:Speed); 1 with no enemy army
--  known, or one with no speed known); 1 with an enemy building known there (order 95): it does not expire;
--  trust is for the vote and the gathering only: after the start the push goes by the estimate;
--  success = the estimate of the army there (Estimate, and the enemy armies that are closer to it than our army, not in
--  that fight: pushEstimate) * trust. It is tried over StartAt (order 75: 2 (1 - boldness), was 1), at ENTER at
--  least if an enemy tower known covers the point (towerAt), as before; one that builds only with a builder of the
--  push (pushBuilder);
--  boldness, of the team, by ControlAM (control_quota.lua: its formula and its signals), made again (MakeBold) here
--  only: at a vote, at every turn of a push on its way, once a minute; its signal target is ours: 1 with no enemy
--  there, else 1 - 1 / success, 0 at least;
--  vote = appetite * (1 - (1 - boldness) * distance), the distance the mean of the one from the middle of our army and
--  the one from the middle of our base, each over the highest of the candidates.
--The target is the candidate tried with the highest vote; why it may not be tried (why): defended (under StartAt,
--or under ENTER below an enemy tower), skip (pushSkip), nobuilder. The black box: a line pushall once a minute with all
--the candidates of the vote (pushAllLine, order 69). VOTE_MODE: 1 log (this one); 2 sum (off): material / the
--highest + choke + breach + (1 - the distance from the army / the highest) + (1 - the one from the base / the highest),
--no success in it; 3 split (off): as log, with material / the highest in place of the logarithm (a number, for the suite)

--TEMPORARY: the numbers of the push
local GATHER_SHARE = 0.75 --@tune 0.5 1 of the units of the front line at the gather point before a push goes (order 42); of the metal of the army on the line for a gather (order 88)
local BANZAI_ARMY = 1.5 --@tune 1 3 our army over the one of an enemy team (the average) over which, in overflow, it stays
local START_ESTIMATE = 1 --the estimate over which the army fights (order 59); a push starts over StartAt (order 75)
local CALL_EVEN = 1 --@tune 0.8 2 ours, with the allies, over theirs from which a called unit goes out of the line
local WAIT_FRAMES = 450 --a line pushwait at least every 15 seconds while no push goes (order 40)
local FRONT_KEY = 0 --the post of the army (military_escort.lua)

local spGetGameFrame = Spring.GetGameFrame
local mathLog, mathMax, mathMin, mathSqrt = math.log, math.max, math.min, math.sqrt
local HUGE = math.huge
local NO_BUILDERS = {} --no enemy known (pushFinished)

-- the candidates

local VOTE_MODE = 1 --@tune 1 3
local ENERGY_METAL = 65 --energy for a metal (pandaro: energy / 65)
local RADAR_PART = 0.01 --of the radar range, in metal (pandaro)
local JAMMER_PART = 0.02 --of the jamming range, in metal (pandaro)
local BUILDER_PART = { 0.75, 0.5 } --of an enemy builder of level 1, of level 2 or more (pandaro)
local COMMANDER_PART = 1

--the kinds of a candidate, in the order of its name in the black box (KindOf)
local KINDS =
	{ "mex", "geo", "emex", "breach", "choke", "eco", "lab", "nano", "radar", "jammer", "tower", "builder", "wreck" }
TacticTM.TARGET_KINDS = KINDS

--a candidate, used again: the counts of every kind, its cell, its point, and the spots and geos of a push in it
local function newTarget()
	local T = { SPOTS = {}, GEOS = {}, spotCount = 0, geoCount = 0 }
	for _, kind in ipairs(KINDS) do
		T[kind] = 0
	end
	return T
end

function TacticTM:initTargets()
	self.PUSH_TARGETS = {} ---@type table[] the candidates of the last pushCandidates, by the vote after pushVote
	self.pushTargetCount = 0 ---@type integer how many in PUSH_TARGETS
	self.PUSH_TARGET_AT = {} ---@type table<integer, table?> cell -> its candidate in PUSH_TARGETS
	self.CANDIDATE_SPOTS, self.CANDIDATE_GEOS = {}, {} ---@type integer[], integer[] of PushSpots and PushGeos
	self.ENEMY_POWER = {} ---@type table<string, number> side and level -> build power (enemyBuildPower)
	self.BLOB_SPEED = {} ---@type table<integer, number> blob ID -> its speed, for a vote (enemyArrival)
end

--the candidate of the cell i, a new one if it has none; its point the centre of the cell until a thing gives another
function TacticTM:pushTargetAt(i)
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
	T.material, T.call = 0, nil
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
function TacticTM.BuildingValue(UNIT, worth, buildPower)
	local production = Players.EnergyOf(UNIT) / ENERGY_METAL + (UNIT.extractsMetal or 0) * (worth or 0)
	local rebuild = buildPower > 0 and (UNIT.buildTime or 0) / buildPower or 0
	local value = UNIT.metalCost + (UNIT.buildSpeed or 0) + production * rebuild
	return value + (UNIT.radarDistance or 0) * RADAR_PART + (UNIT.radarDistanceJam or 0) * JAMMER_PART
end

function TacticTM.BuilderValue(UNIT) --the value of an enemy builder (see the top)
	local part = UNIT.category == "commander" and COMMANDER_PART or BUILDER_PART[math.min(levelOf(UNIT), 2)]
	return (UNIT.metalCost + (UNIT.buildSpeed or 0)) * part
end

--the build power of the enemy builder of the level of UNIT (see the top), kept by side and level; 0 if none
function TacticTM:enemyBuildPower(UNIT)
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
function TacticTM:spotWorth(x, z)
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
function TacticTM:pushCell(i, UNIT, baseX, baseZ)
	local POS = self.ai.gridgm.CELLS[i].POS
	return self:InLane(POS.x, POS.z)
		and self:BehindLine(POS.x, POS.z) == false
		and self.ai.mapgm:Reachable(UNIT.mtype, baseX, baseZ, POS.x, POS.z)
end

--the candidate has an enemy building known: seen once, it is there until it dies (EnemyAM.STATICS)
local function hasBuilding(T)
	return T.emex + T.eco + T.lab + T.nano + T.radar + T.jammer + T.tower > 0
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

--an enemy builder of the candidates: mobile, not a plane, a commander, con or engineer
local function isBuilder(UNIT)
	local category = UNIT.category
	return not UNIT.isImmobile
		and UNIT.mtype ~= "air"
		and (category == "commander" or category == "con" or category == "engineer")
end
TacticTM.IsEnemyBuilder = isBuilder

--the candidates of a push in PUSH_TARGETS (see the top); how many. Without the builder of the faction or the middle of the
--base, none
function TacticTM:pushCandidates()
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
		T.material = T.material + (MEX and TacticTM.BuildingValue(MEX, buildingstm.SPOTS[k].metal, power) or 0)
		setPoint(T, x, z, 3)
	end
	local GEOS = self.CANDIDATE_GEOS
	for n = 1, buildingstm:PushGeos(UNIT, baseX, baseZ, GEOS) do
		local spot = buildingstm.GEOS[GEOS[n]]
		local T = self:pushTargetAt(grid:RawPosToIndex(spot.x, spot.z))
		local enemy = self.ai.ecoam:SpotState(spot) == "enemy"
		T.geo = T.geo + (enemy and 0 or 1)
		T.geoCount = T.geoCount + 1
		T.GEOS[T.geoCount] = GEOS[n]
		T.material = T.material + (GEO and TacticTM.BuildingValue(GEO, 0, power) or 0)
		setPoint(T, spot.x, spot.z, 2)
	end
	self:breachCandidates(UNIT, baseX, baseZ)
	self:enemyCandidates(UNIT, baseX, baseZ)
	self:wreckCandidates(UNIT, baseX, baseZ)
	self:dropUnseen()
	if not self.PUSH then --order 90: a push going is not left for a call
		self:callCandidates(power)
	end
	return self.pushTargetCount
end

--the cells of the open breach and the open chokes of our lane as candidates (StaticTM, see the top)
function TacticTM:breachCandidates(UNIT, baseX, baseZ)
	local statictm, grid = self.ai.statictm, self.ai.gridgm
	for n = 1, statictm:openBreach() do
		local i = grid:RawPosToIndex(statictm.BREACH_X[n], statictm.BREACH_Z[n])
		if i and self:pushCell(i, UNIT, baseX, baseZ) then
			local T = self:pushTargetAt(i)
			T.breach = 1
		end
	end
	statictm:laneChokes()
	for n = 1, statictm.chokeCount do
		local x, z = statictm.CHOKE_X[n], statictm.CHOKE_Z[n]
		local i = grid:RawPosToIndex(x, z)
		if i and self:pushCell(i, UNIT, baseX, baseZ) then
			local T = self:pushTargetAt(i)
			T.choke, T.chokeX, T.chokeZ, T.chokeWidth = 1, x, z, statictm.CHOKE_W[n]
			setPoint(T, x, z, 1)
		end
	end
end

--the enemy buildings known (EnemyAM.STATICS) and the enemy builders known (EnemyAM.LIST, with their type) by cell, as
--candidates: known, so seen
function TacticTM:enemyCandidates(UNIT, baseX, baseZ)
	local enemyam = self.ai.enemyam
	for _, BUILDING in pairs(enemyam.STATICS or {}) do
		local i = BUILDING.INDEX
		if self.PUSH_TARGET_AT[i] or self:pushCell(i, UNIT, baseX, baseZ) then
			local T = self:pushTargetAt(i)
			local BUILT = BUILDING.UNIT
			local kind = buildingKind(BUILT)
			T[kind], T.known = T[kind] + 1, true
			local worth = (BUILT.extractsMetal or 0) > 0 and self:spotWorth(BUILDING.POS.x, BUILDING.POS.z) or 0
			T.material = T.material + TacticTM.BuildingValue(BUILT, worth, self:enemyBuildPower(BUILT))
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST or {}) do
		local i, ENEMY_UNIT = ENEMY.INDEX, ENEMY.UNIT
		if i and type(ENEMY_UNIT) == "table" and isBuilder(ENEMY_UNIT) then
			if self.PUSH_TARGET_AT[i] or self:pushCell(i, UNIT, baseX, baseZ) then
				local T = self:pushTargetAt(i)
				T.builder, T.known = T.builder + 1, true
				T.material = T.material + TacticTM.BuilderValue(ENEMY_UNIT)
			end
		end
	end
end

--the cells with wrecks (EcoAM:Wrecks), as candidates
function TacticTM:wreckCandidates(UNIT, baseX, baseZ)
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
function TacticTM:dropUnseen()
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

--we build there: a spot (free or of the enemy), a geo, the breach, a choke (the builder of the push is needed); a call,
--by who made it (order 90)
function TacticTM.TargetBuilds(T)
	return T.call ~= nil or T.spotCount + T.geoCount + T.breach + T.choke > 0
end

--the name of the kinds of the candidate, as "emex+tower": the black box
function TacticTM.KindOf(T)
	local name = nil ---@type string?
	for _, kind in ipairs(KINDS) do
		if T[kind] > 0 then
			name = name and name .. "+" .. kind or kind
		end
	end
	return name or "none"
end

--the fields of a candidate kept in the target of a push or of a gather (copyTarget)
local TARGET_FIELDS = {
	"i",
	"x",
	"z",
	"centreX",
	"centreZ",
	"spotCount",
	"geoCount",
	"chokeX",
	"chokeZ",
	"chokeWidth",
	"material",
	"appetite",
	"trust",
	"success",
	"estimate",
	"enemy",
	"boldness",
	"target",
	"distance",
	"vote",
	"defended",
	"call", --order 90: the building order that called it (tactic_call.lua), nil if none
	"exitAt", --nil in a candidate: none until the first look of the push (pushExitAt, order 72)
}
--the candidate FROM in TO (a table of its own, kept while it is a target), with its spots and geos; TO
local function copyTarget(FROM, TO)
	for _, field in ipairs(TARGET_FIELDS) do
		TO[field] = FROM[field]
	end
	for _, kind in ipairs(TacticTM.TARGET_KINDS) do
		TO[kind] = FROM[kind]
	end
	TO.SPOTS, TO.GEOS = TO.SPOTS or {}, TO.GEOS or {}
	for n = 1, FROM.spotCount do
		TO.SPOTS[n] = FROM.SPOTS[n]
	end
	for n = 1, FROM.geoCount do
		TO.GEOS[n] = FROM.GEOS[n]
	end
	Toolbox.ClearTail(TO.SPOTS, FROM.spotCount)
	Toolbox.ClearTail(TO.GEOS, FROM.geoCount)
	TO.kind = TacticTM.KindOf(FROM)
	return TO
end

--the numbers of a fight (ControlAM.NewFight) kept from the last estimate for the lines of the black box: the next
--estimate writes over it; -1 without one
local FIGHT_FIELDS = { "squad", "turrets", "allies", "enemy", "radius", "blobs", "known" }
local function keepFight(TO, FROM)
	for _, field in ipairs(FIGHT_FIELDS) do
		TO[field] = FROM and FROM[field] or -1
	end
end

-- the vote (3)

local MOBILE = { "G", "A", "S" } --the mobile kinds of EnemyAM

--the appetite of a candidate: its material over the highest (by their logarithm, or as they are with split), choke, breach
function TacticTM.Appetite(material, most, choke, breach, split)
	local part = 0
	if most > 0 and split then
		part = material / most
	elseif most > 0 then
		part = mathLog(1 + material) / mathLog(1 + most)
	end
	return part + choke + breach
end

--the trust in what we know of a cell, from 0 to 1 (order 73): (1 - age / time) * arrival / (arrival + age); age, time of
--the game and the seconds the closest enemy army takes to come (nil: none, or its speed not known: the factor is 1).
--Not asked for a cell with an enemy building known (pushSuccess)
function TacticTM.Trust(age, time, arrival)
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

--the vote of log and split
function TacticTM.VoteOf(appetite, boldness, distance)
	return appetite * (1 - (1 - boldness) * distance)
end

--an enemy tower known covers x, z for the builder of the faction (EnemyAM:ThreatParts, static)
function TacticTM:towerAt(x, z)
	local FACTION = self.ai.builderstm.FACTION ---@type table?
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	return UNIT ~= nil and i ~= nil and self.ai.enemyam:ThreatParts(UNIT, i) > 0
end

--the estimate of the line at x, z for a push (see the top): Estimate, with the mobile blobs of the enemy not in its fight
--that are closer to x, z than the middle of the line, all that they hit of its layer. The estimate, the metal of the
--enemy in it, and (order 70, the black box) how many blobs: the one of the fight and the ones added. allies: with the
--armies of our allies there, only where the army goes at the exit (pushEnd); a push is voted and kept without
function TacticTM:pushEstimate(LINE, x, z, allies)
	local militarytm = self.ai.militarytm
	local estimate = militarytm:Estimate(LINE, x, z, nil, allies)
	local FIGHT = militarytm.FIGHT
	if not FIGHT then
		return estimate, 0, 0
	end
	local layer, ours, enemy = militarytm:layerAt(LINE, x, z), FIGHT.ours, FIGHT.enemy
	local far = Toolbox.DistanceSquared(LINE.x, LINE.z, x, z)
	local more, blobs = 0, FIGHT.enemy > 0 and 1 or 0
	for _, kind in ipairs(MOBILE) do
		for _, BLOB in ipairs(self.ai.enemyam:Blobs(kind)) do
			local threat = BLOB.KNOWN.THREAT[layer] + BLOB.GUESS.THREAT[layer]
			local closer = threat > 0 and Toolbox.DistanceSquared(BLOB.POS.x, BLOB.POS.z, x, z) < far
			if closer and not ControlAM.InFight(BLOB, x, z, FIGHT.radius, layer) then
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
--if its speed is not known. The speeds of the blobs (EnemyAM:Speed) kept in BLOB_SPEED for a vote
function TacticTM:enemyArrival(x, z)
	local best, least = nil, HUGE ---@type table?, number
	for _, BLOB in ipairs(self.ai.enemyam:Blobs("G")) do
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
		speed = self.ai.enemyam:Speed(best)
		self.BLOB_SPEED[best.id] = speed
	end
	return speed > 0 and mathSqrt(least) / speed or nil
end

--the success of the push of the line at the candidate (see the top), in T: estimate, enemy, trust, success, defended
function TacticTM:pushSuccess(LINE, T)
	local estimate, enemy, blobs = self:pushEstimate(LINE, T.x, T.z)
	local scoutedam = self.ai.scoutedam
	local seen = scoutedam:Known(T.i, 0)
	local age = seen and 0 or scoutedam:Age(T.i) / Toolbox.SECOND --seen now: 0 (order 68)
	local arrival = self:enemyArrival(T.x, T.z)
	local trust = hasBuilding(T) and 1 or TacticTM.Trust(age, self.ai.game:Frame() / Toolbox.SECOND, arrival)
	T.estimate, T.enemy, T.trust = estimate, enemy, trust
	T.blobs, T.age, T.arrival, T.seen = blobs, age, arrival, seen --order 70, the black box (pushWhy)
	if DebugGM.BLACKBOX then --the numbers of its estimate, the enemy and the blobs with the ones added (pushEstimate)
		T.FIGHT = T.FIGHT or ControlAM.NewFight()
		keepFight(T.FIGHT, self.ai.militarytm.FIGHT)
		T.FIGHT.enemy, T.FIGHT.blobs = enemy, blobs
	end
	T.success = trust > 0 and estimate * trust or 0
	T.defended = self:towerAt(T.x, T.z)
	return T.success
end

--the estimate of the push going, at the target (order 71, pandaro): what we see now, without the trust; in T.success too
function TacticTM:pushNow(LINE, T)
	self:pushSuccess(LINE, T)
	T.success = T.estimate
	return T.estimate
end

--the estimate under which the push on its way ends (order 71, pandaro), at every turn (order 72): 1 - the boldness of
--its target T now, with the signals of now (MakeBold) and the target one from the estimate of now (after pushNow, as in
--the vote); in T.exitAt (the black box: pushWhy)
function TacticTM:pushExitAt(T)
	self.ai.controlam:MakeBold(self.teamId, Spring.GetGameFrame())
	T.exitAt = 1 - self:boldnessOf(T)
	return T.exitAt
end

--the estimate over which a candidate is tried and a push starts (order 75, pandaro: "proviamo"): 2 (1 - boldness),
--the boldness of the team with the target signal at 0 (BoldNow, as order 73: the target signal comes from
--the estimate itself); 1 at 0.5 as the old START_ESTIMATE, 2 at 0, 0 at 1: twice the exit on the march (1 - boldness)
function TacticTM:StartAt()
	return 2 * (1 - self.ai.controlam:BoldNow(self.teamId))
end

--the boldness of a candidate T (target: see the top) with the last signals (MakeBold)
function TacticTM:boldnessOf(T)
	local target = T.enemy <= 0 and 1 or (T.success > 0 and mathMax(0, 1 - 1 / T.success) or 0)
	T.target = target
	return self.ai.controlam:BoldFor(self.teamId, target)
end

local function byVote(a, b) --of two with the same vote, the one with more material (Utility.Sort)
	return a.material > b.material
end

--the vote of the candidates of the line (see the top): PUSH_TARGETS by the vote, the best first, each with try (it
--may be tried). How many, and the target (the first tried; nil if none) and why none (estimate, nobuilder). Order 72:
--with the push arrived (the hold, TacticTM:pushHold) its target is a candidate, if the cells do not give it. Order 90:
--a call goes whatever its estimate, and before the others
function TacticTM:pushVote(LINE)
	local count = self:pushCandidates()
	local PUSH = self.pushArrived and self.PUSH ---@type table|false|nil
	if PUSH and not self.PUSH_TARGET_AT[PUSH.i] then --order 72: the target of the push held is a candidate
		local C = copyTarget(PUSH, self:pushTargetAt(PUSH.i))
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
	self.ai.controlam:MakeBold(self.teamId, frame)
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
			T.appetite = TacticTM.Appetite(T.material, most, T.choke, T.breach, true)
			T.vote = T.appetite + (1 - fromArmy) + (1 - fromBase)
		else
			T.appetite = TacticTM.Appetite(T.material, most, T.choke, T.breach, VOTE_MODE == 3)
			T.vote = TacticTM.VoteOf(T.appetite, T.boldness, T.distance)
		end
		T.score = T.vote
		local tower = T.defended and T.success < MilitaryTM.ENTER --ENTER at least under a tower, as before
		local enough = T.success > startAt and not tower
		T.why = not enough and "defended" or (T.i == self.pushSkip and "skip") or nil
		T.why = not T.call and T.why or nil
		T.try = T.why == nil
		if T.try and not T.call and TacticTM.TargetBuilds(T) then
			if builder == nil then
				builder = self:pushBuilder()
			end
			T.try, reason = builder, builder and reason or "nobuilder"
			T.why = not builder and "nobuilder" or nil
		end
	end
	Utility.Sort(TARGETS, count, byVote)
	self:pushAllLine(frame, count)
	local best = nil ---@type table?
	for n = 1, count do
		local T = TARGETS[n]
		if T.call then
			return count, T, nil
		end
		best = best or T.try and T or nil
	end
	return count, best, not best and reason or nil
end

--"[SGO bb] <frame> <team> pushall candidates=31 all=emex+tower:812:420:1.00:0.80:1.60:0.45:0.30:0.84:y:-;mex:..."
--once a minute at a vote (order 69): all its candidates by the vote, as c1-c3 of pushvote (kind, cell, material,
--appetite, trust, success, boldness, distance, vote, y if it may be tried, else n) and why not (see the top; - if tried)
function TacticTM:pushAllLine(frame, count)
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
				TacticTM.KindOf(C),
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

-- the state of the army

function TacticTM:initPush() --the state of the army, and its push
	--order 67: the target of the push, one at a time (a copy of a candidate of the vote, pushVote), nil if
	--none; the target of the gather, while gatherX; their tables
	self.PUSH, self.PUSH_TARGET, self.GATHER = nil, {}, {} ---@type table?, table, table
	--what is still to build at the target of the push (pushNeeds): a spot, a geo, the point of a breach or a choke
	self.pushSpot, self.pushGeo = nil, nil ---@type integer?, integer?
	self.pushTowerX, self.pushTowerZ = nil, nil ---@type number?, number?
	self.pushArrived = false ---@type boolean the push has arrived at its target: a point of the line (order 53)
	self.army = "line" ---@type string the state of the army: line, push, back (order 59)
	self.retreats = 0 ---@type integer the times it went back
	self.pushSkip = nil ---@type integer? the cell of the last push ended with no builder: not the next target (57-bis)
	self.waitReason, self.waitFrame = nil, 0 ---@type string?, integer the last line pushwait
	self.gatherX, self.gatherZ = nil, nil ---@type number?, number? a push gathers (order 42)
	self.returning = false ---@type boolean the army comes back from a push, its middle beyond the line (order 88)
	--the black box: what the last backEstimate looked at (backLooked, pushWait)
	self.BACK = ControlAM.NewFight() ---@type table
	self:backLooked(-1, -1, nil, -1)
end

--what the army does, at the end of its turn (turnLines), its lines known: a push with nobody ends, and so does the
--stand back; a push with no builder ends (pushNoBuilder), one gathers, starts or votes again (pushStart), after the calls
--of the builders (turnCalls, order 90)
function TacticTM:armyTurn(frame)
	local ARMY = self.ai.militarytm.LINES[FRONT_KEY]
	self.returning = self.returning and ARMY ~= nil
	if self.PUSH and not ARMY then --order 57-bis: nobody goes there
		self:pushEnd(nil, "dead", frame, 0)
	end
	if self.army == "back" and not ARMY then --order 86: an army with no unit does not stand back
		self:armyTo(nil, "line", "vuoto", frame, 0)
	end
	self:pushNoBuilder(frame)
	self:turnCalls(frame)
	self:pushStart(frame)
	self:callLines(frame)
	self:boldnessLine(frame)
end

function TacticTM:armyReturns(LINE) --the army back from a push: until its middle is behind the line (order 88)
	self.returning = self.returning and self:Beyond(LINE.x, LINE.z)
end

--the army goes to the state to (line, push, back), why (vantaggio, svantaggio, vuoto, t2, t3, meta): its units to their
--new places at once; a line frontline "from=line to=back why=svantaggio units=20 estimate=0.62" and, with FIGHT, the
--fight of that estimate (keepFight), " ours=1200 turrets=300 allies=900 enemy=2400 radius=700 blobs=2 known=1": the
--metal of the army but its antiair, of our turrets, of the armies of the allies (0 to a push: not asked for) and of the
--enemy, the circle, the blobs and how many of them with units seen
function TacticTM:armyTo(LINE, to, why, frame, estimate, FIGHT)
	local militarytm = self.ai.militarytm
	local from = self.army
	self.army = to
	self.retreats = self.retreats + (to == "back" and 1 or 0)
	militarytm:newPlaces(LINE)
	if LINE and to ~= "push" then
		militarytm:linePlaces(LINE, frame)
	end
	if DebugGM.BLACKBOX then
		local text = "from=%s to=%s why=%s units=%d estimate=%.2f"
		local count = LINE and LINE.count or 0
		local line = string.format(text, from, to, why, count, mathMin(estimate, 99))
		if FIGHT then
			line = line
				.. string.format(
					" ours=%d turrets=%d allies=%d enemy=%d radius=%d blobs=%d known=%d",
					FIGHT.squad or -1,
					FIGHT.turrets or -1,
					FIGHT.allies or -1,
					FIGHT.enemy or -1,
					FIGHT.radius or -1,
					FIGHT.blobs or -1,
					FIGHT.known or -1
				)
		end
		if to == "back" then --not looked at yet
			self:backLooked(-1, -1, nil, -1)
		end
		DebugGM.BB(frame, self.teamId, "frontline", line)
	end
end

--the why of an order that sends a unit where the army goes (its place in the line, behind it)
function TacticTM:armyWhy()
	return self.army == "push" and "push" or self.gatherX and "gather" or self.returning and "return" or "place"
end

-- fight or go back

--the estimate of the fight of the line where its blob is (order 42), with the metal of the whole line; at its middle if
--the blob is gone; allies: with the armies of our allies there. The estimate, and where
function TacticTM:fightEstimate(LINE, allies)
	local BLOB = self.ai.enemyam:BlobByID(LINE.blob)
	local x, z = LINE.x, LINE.z
	if BLOB then
		x, z = BLOB.POS.x, BLOB.POS.z
	end
	return self.ai.militarytm:Estimate(LINE, x, z, BLOB, allies), x, z
end

--the army in a fight with its estimate limit or under (order 59), any time; else false. For the push (pushBlock):
--START_ESTIMATE for a new one, EXIT for the gather (order 60). Without the allies, as the vote: the army may stay in a
--fight that holds with them (armyFight) and start no push
function TacticTM:armyLosing(limit)
	local LINE = self.ai.militarytm.LINES[FRONT_KEY]
	return LINE ~= nil and LINE.fighting and self:fightEstimate(LINE) <= limit
end

--fight or go back (order 59, pandaro; see the top): only the army, in a fight for MIN_ENGAGE, by its estimate there
--(fightEstimate, with the armies of our allies there) EXIT or over it fights (order 60); under it, pushing, the push ends
--(leave: back, pushEnd), on the line it goes back (order 88: a tower of ours no longer keeps it there). Back, with
--backEstimate over START_ESTIMATE, on the line at once, in a fight or not. True if it moved
function TacticTM:armyFight(LINE, frame)
	if LINE.anchor ~= FRONT_KEY then
		return false
	elseif self.army == "back" then
		local estimate = self:backEstimate(LINE)
		if estimate <= START_ESTIMATE then
			return false
		end
		self:armyTo(LINE, "line", "vantaggio", frame, estimate, self.BACK)
		return true
	elseif not LINE.fighting or frame - LINE.fightFrame < MilitaryTM.MIN_ENGAGE then
		return false
	end
	local estimate = self:fightEstimate(LINE, true)
	if estimate >= MilitaryTM.EXIT then
		return false
	elseif self.army == "push" then
		self:pushEnd(LINE, "leave", frame, estimate)
	else
		self.ai.militarytm:endLineFight(LINE, "back", frame)
		self:armyTo(LINE, "back", "svantaggio", frame, estimate, self.ai.militarytm.FIGHT)
	end
	return true
end

--the estimate with which the army back goes on the line again (order 88, the reviewer): the lower of the one at the
--front (the cell of the section closest to the enemy, order 54) and the one against the blob of the ground that hits the
--ground closest to the army, both with the armies of our allies there, as when it goes back; 0 without a line. With the
--black box both kept in BACK
function TacticTM:backEstimate(LINE)
	local militarytm = self.ai.militarytm
	local x, z = self:ClosestFront(self.enemyX, self.enemyZ)
	if not x then
		if DebugGM.BLACKBOX then
			self:backLooked(-1, -1, nil, -1)
		end
		return 0
	end
	local best, least = nil, HUGE ---@type table?, number
	for _, BLOB in ipairs(self.ai.enemyam:Blobs("G")) do
		local distance = Toolbox.DistanceSquared(BLOB.POS.x, BLOB.POS.z, LINE.x, LINE.z)
		if BLOB.KNOWN.THREAT.G + BLOB.GUESS.THREAT.G > 0 and distance < least then
			best, least = BLOB, distance
		end
	end
	local estimate = militarytm:Estimate(LINE, x, z, nil, true)
	if DebugGM.BLACKBOX then
		self:backLooked(estimate, -1, militarytm.FIGHT, -1)
	end
	if not best then
		return estimate
	end
	local against = militarytm:Estimate(LINE, best.POS.x, best.POS.z, best, true)
	if DebugGM.BLACKBOX then
		self:backLooked(estimate, against, against < estimate and militarytm.FIGHT or self.BACK, least, best.id)
	end
	return mathMin(estimate, against)
end

--the black box: in BACK the two estimates of backEstimate, at the front and against the closest blob (its ID, 0 with
--none, and its distance squared), and the fight FIGHT of the lower of them; -1 for what was not looked at
function TacticTM:backLooked(front, against, FIGHT, far, blob)
	local BACK = self.BACK
	keepFight(BACK, FIGHT)
	BACK.front, BACK.against, BACK.far, BACK.blob = front, against, far, blob or 0
end

--a squad that forms, in contact, does not fight: under EXIT, not in banzai
function TacticTM:formLeaves(SQUAD)
	return self.ai.militarytm:Estimate(SQUAD, SQUAD.centreX, SQUAD.centreZ, nil) < MilitaryTM.EXIT and not self:banzai()
end

--the army of the enemy known (EnemyAM:ArmyMetal, without the pile) over its teams: the army of an enemy team, on average
function TacticTM:EnemyArmyPerTeam()
	return self.ai.enemyam:ArmyPerTeam(false)
end

--the metal is in overflow and our army is over BANZAI_ARMY times the one of an enemy team, on average
function TacticTM:banzai()
	if self.ai.economytm:Now("metal", "excess") <= 0 then
		return false
	end
	local army = 0
	for _, SQUAD in ipairs(self.ai.militarytm.SQUADS) do
		army = army + SQUAD.force
	end
	return army > 0 and army >= BANZAI_ARMY * self:EnemyArmyPerTeam()
end

-- the push

--order 57-bis: the push arrived, something still to build there (pushSpot, pushGeo, pushTowerX: pushNeeds) and no
--builder may take it (pushBuilder, order 62: the same check as at the start): the push ends (nobuilder), and the next
--target is another cell (pushSkip)
function TacticTM:pushNoBuilder(frame)
	local T = self.pushArrived and self.PUSH
	if not T or not (self.pushSpot or self.pushGeo or self.pushTowerX) or self:pushBuilder() then
		return
	end
	self.pushSkip = T.i
	self:pushEnd(self.ai.militarytm.LINES[FRONT_KEY], "nobuilder", frame, 0)
end

--what is still to build at the target T (order 67): the first spot of it free or of the enemy, not ours nor promised
--(pushSpot); else the first geo so (pushGeo); else the point of its breach or choke while no tower of ours covers it,
--built or under way or that a builder goes to make (pushTowerX, pushTowerZ; a choke for its whole width: chokeCover).
--Nothing of a call (order 90): who made it builds
function TacticTM:pushNeeds(T)
	local buildingstm, ecoam = self.ai.buildingstm, self.ai.ecoam
	self.pushSpot, self.pushGeo, self.pushTowerX, self.pushTowerZ = nil, nil, nil, nil
	if T.call then
		return
	end
	for n = 1, T.spotCount do
		local k = T.SPOTS[n]
		local state = ecoam:SpotState(buildingstm.SPOTS[k])
		if not self.pushSpot and buildingstm.SPOT_STATE[k] == 0 and (state == "free" or state == "enemy") then
			self.pushSpot = k
		end
	end
	for n = 1, T.geoCount do
		local g = T.GEOS[n]
		local state = ecoam:SpotState(buildingstm.GEOS[g])
		if not self.pushGeo and buildingstm.GEO_STATE[g] == 0 and (state == "free" or state == "enemy") then
			self.pushGeo = g
		end
	end
	local builderstm = self.ai.builderstm
	if T.breach > 0 then
		local x, z = T.centreX, T.centreZ
		local planned = builderstm.Planned and builderstm:Planned("G", x, z)
		if not self.ai.alliesam:TeamCovers(self.teamId, "G", x, z) and not planned then
			self.pushTowerX, self.pushTowerZ = x, z
		end
	elseif T.choke > 0 and self:chokeCover(T, false) < T.chokeWidth then
		self.pushTowerX, self.pushTowerZ = T.chokeX, T.chokeZ
	end
end

--the width of the choke of T that our towers of the ground cover from its neck, 2 * range each (finished only with
--finished)
function TacticTM:chokeCover(T, finished)
	local width = 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		local range = CARD.UNIT.RANGE.G
		local near = CARD.x
			and range > 0
			and Toolbox.DistanceSquared(CARD.x, CARD.z, T.chokeX, T.chokeZ) <= range * range
		if near and (CARD.finished or not finished) then
			width = width + 2 * range
		end
	end
	return width
end

--the target T is done (order 67, pandaro: «preso» by kind): every spot ours with its tower (pushDone) or taken by an
--ally; every geo ours finished and covered, or taken; the breach covered by a tower of ours finished; the choke for its
--whole width (chokeCover); no enemy building known left in the cell; no enemy builder known in it; no wreck in it
function TacticTM:pushFinished(T)
	local buildingstm, ecoam, alliesam = self.ai.buildingstm, self.ai.ecoam, self.ai.alliesam
	for n = 1, T.spotCount do
		local k = T.SPOTS[n]
		local state = ecoam:SpotState(buildingstm.SPOTS[k])
		local taken = buildingstm.SPOT_STATE[k] == 0 and state ~= "free" and state ~= "enemy"
		if not taken and not self:pushDone(k) then
			return false
		end
	end
	for n = 1, T.geoCount do
		local g = T.GEOS[n]
		local spot, id = buildingstm.GEOS[g], buildingstm.GEO_STATE[g]
		local state = ecoam:SpotState(spot)
		local CARD = id > 0 and alliesam:Unit(id)
		local built = CARD and CARD.finished and alliesam:TeamCovers(self.teamId, "G", spot.x, spot.z, true)
		if not built and not (id == 0 and state ~= "free" and state ~= "enemy") then
			return false
		end
	end
	if T.breach > 0 and not alliesam:TeamCovers(self.teamId, "G", T.centreX, T.centreZ, true) then
		return false
	elseif T.choke > 0 and self:chokeCover(T, true) < T.chokeWidth then
		return false
	end
	local enemyam = self.ai.enemyam
	for _, BUILDING in pairs(enemyam.STATICS or NO_BUILDERS) do
		if BUILDING.INDEX == T.i then
			return false
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST or NO_BUILDERS) do
		local UNIT = ENEMY.UNIT
		if ENEMY.INDEX == T.i and type(UNIT) == "table" and TacticTM.IsEnemyBuilder(UNIT) then
			return false
		end
	end
	local rez, reclaim = ecoam:Wrecks(T.i)
	return rez + reclaim <= 0
end

--the target of the push if it still is one, else nil (order 67): it ends when it is done (pushFinished: done), its
--estimate there (what we see now, pushNow: order 71) under 1 - the boldness of the target now (pushExitAt, order 72;
--exit: pandaro, the army goes back), our advanced lab starts (t2, order 59) or our lab of level 3 is built
--(t3: order 72, pandaro, back after order 68). A call (order 90): when its order is over (callOver), done or nobuilder.
--What is still to build there (pushNeeds) at every look
function TacticTM:pushKeep()
	local T = self.PUSH
	if not T then
		return nil
	end
	local LINE = self.ai.militarytm.LINES[FRONT_KEY]
	local over = T.call and self:callOver(T.call)
	local event = (over and over ~= "done" and "nobuilder")
		or ((over or not T.call and self:pushFinished(T)) and "done")
		or (LINE and LINE.count > 0 and self:pushNow(LINE, T) < self:pushExitAt(T) and "exit")
		or (self.ai.labstm:Input("t2Building") > 0 and "t2")
		or (self.ai.labstm:T3Building() and "t3")
		or nil
	if event then
		self:pushEnd(LINE, event, spGetGameFrame(), T.success or 0)
		return nil
	end
	self:pushNeeds(T)
	return T
end

--the push builds there (order 67): its target, or the one of the gather, has a spot, a geo, the breach or a choke
--(TargetBuilds): its expander goes with it (BuildersTM:pushRepair); not with a call (order 90), who builds is there
function TacticTM:PushBuilds()
	local T = self.PUSH or self.gatherX and self.GATHER
	return T ~= nil and not T.call and TacticTM.TargetBuilds(T)
end

--our extractor is finished on the spot k, and a tower of ours finished covers it, or none comes (none under way, none
--that a builder goes to make: BuildersTM:Planned, none of a pair still to make: BuildersTM:PairPending)
function TacticTM:pushDone(k)
	local buildingstm, alliesam, builderstm = self.ai.buildingstm, self.ai.alliesam, self.ai.builderstm
	local _, _, finished = buildingstm:Extractor(k)
	if not finished then
		return false
	end
	local x, z = buildingstm:SpotAt(k)
	if alliesam:TeamCovers(self.teamId, "G", x, z, true) then
		return true
	end
	local coming = alliesam:TeamCovers(self.teamId, "G", x, z)
		or builderstm.Planned and builderstm:Planned("G", x, z)
		or builderstm.PairPending and builderstm:PairPending(-k)
	return not coming
end

--an enemy tower known covers the spot k, for the builder of the faction (towerAt)
function TacticTM:towerOn(k)
	return self:towerAt(self.ai.buildingstm:SpotAt(k))
end

--the metal of the enemy towers known that cover x, z: of what hits the ground in the static blobs that reach it, not of
--the other buildings there; the black box
function TacticTM:towerMetal(x, z)
	local metal = 0
	for _, BLOB in ipairs(self.ai.enemyam:Blobs("STATIC")) do
		if BLOB.KNOWN.THREAT.G > 0 and ControlAM.InFight(BLOB, x, z, 0, "G") then
			metal = metal + BLOB.KNOWN.THREAT.G
		end
	end
	return metal
end

--where the group of the push goes (order 56, pandaro: it destroys first the towers that cover its point): the enemy
--tower known closest to x, z of those that cover it (towerMetal), x, z with none. The point of the target: its spot,
--else its geo, else the neck of its choke, else the centre of its cell (order 67: for the builders it stays in the cell)
function TacticTM:pushPoint(x, z)
	local bestX, bestZ, closest = x, z, HUGE
	for _, BLOB in ipairs(self.ai.enemyam:Blobs("STATIC")) do
		if BLOB.KNOWN.THREAT.G > 0 and ControlAM.InFight(BLOB, x, z, 0, "G") then
			local distance = Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
			if distance < closest then
				bestX, bestZ, closest = BLOB.POS.x, BLOB.POS.z, distance
			end
		end
	end
	return bestX, bestZ
end

--the push arrives at its target T (linePush). Order 53 (pandaro): at the first arrive its point is a point of our line,
--not of the allies' (SignalsAM:PushAt), until the push ends, only where it builds (order 67: the line moves only with what we
--build): the expander of the push builds there, the towers vote on the new line
function TacticTM:pushArrives(T)
	if self.pushArrived then
		return
	end
	self.pushArrived = true
	if TacticTM.TargetBuilds(T) then
		self.ai.signalsam:PushAt(self.teamId, T.x, T.z)
	end
end

--the push ends: the target falls, and its point is no longer a point of the line (order 53); the army back on the line
--(order 59): its fight ends, all go by MOVE to their places, the called too; a line push (of the army, if any). Order
--88: lost (leave, exit) with the estimate under EXIT it is back; its units come back together (returning). That estimate
--is with the armies of our allies there, as in armyFight: the exit is told without them (pushKeep), so it is made again
function TacticTM:pushEnd(LINE, event, frame, estimate, quiet)
	local T = self.PUSH
	if not T then
		return
	end
	local ARMY = self.ai.militarytm:armyLeaves(frame)
	self.PUSH = nil
	self.pushSpot, self.pushGeo, self.pushTowerX, self.pushTowerZ = nil, nil, nil, nil
	if self.pushArrived then
		self.pushArrived = false
		self.ai.signalsam:PushAt(self.teamId, nil, nil)
	end
	local leave = event == "leave" or event == "exit"
	local why = (leave and "svantaggio") or (event == "t2" and "t2") or (event == "t3" and "t3") or "meta"
	--the fight of that estimate, for the black box: of leave the one of armyFight, just made
	local there, FIGHT = estimate, event == "leave" and self.ai.militarytm.FIGHT or nil
	if event == "exit" and ARMY then
		local enemy, blobs
		there, enemy, blobs = self:pushEstimate(ARMY, T.x, T.z, true)
		FIGHT = self.ai.militarytm.FIGHT
		if FIGHT then
			FIGHT.enemy, FIGHT.blobs = enemy, blobs
		end
	end
	local back = leave and ARMY and there < MilitaryTM.EXIT
	self.returning = ARMY ~= nil and self:Beyond(ARMY.x, ARMY.z)
	self:armyTo(ARMY, back and "back" or "line", why, frame, there, FIGHT)
	self:DrawPush(nil) --DA CANCELLARE
	if quiet then --its line already written
		return
	elseif LINE then
		self:pushLine(LINE, T, event, frame, estimate)
	else
		self:pushText(T, event, frame, 0, 0, 0, 0, estimate)
	end
end

function TacticTM:gathered(LINE, x, z) --GATHER_SHARE of the units of the line are near x, z (unitsNear, order 42)
	return LINE.count > 0 and self.ai.militarytm:unitsNear(LINE, x, z) >= GATHER_SHARE * LINE.count
end

--the army starts a push (order 53): no push going, units in the army (one is enough), nothing that blocks it
--(pushBlock), a target by the vote (pushVote, order 67). First it gathers (order 42) at the cell of the section closest
--to the point of the target (gatherX, gatherZ; a line push gather), and goes once GATHER_SHARE of its units are within
--GATHER_REACH of it. While it gathers the vote is made again at every turn: another target
--that wins takes its place, with its gather point; none, or what gatherFalls says, and
--the gather falls (a line push cancel). After the start the target stays (order 67, pandaro). The army goes there whole
--(push); the units out after it wait on the line (JOIN_KEY, order 88). While none goes nor gathers, a line pushwait with the
--first reason that stops it (pushWait); a line pushvote at every choice of the target (pushVoteLine)
function TacticTM:pushStart(frame)
	local militarytm = self.ai.militarytm
	if self.PUSH then
		self:pushHold(frame)
		return
	end
	local LINE = militarytm.LINES[FRONT_KEY]
	local count = LINE and LINE.count or 0
	if self.gatherX then
		local why = self:gatherFalls(count)
		local best = nil ---@type table?
		if not why then
			local _
			_, best, why = self:pushVote(LINE)
		end
		if not best then
			self.gatherX, why = nil, why or "spots"
			local G = self.GATHER
			local estimate = (self.PUSH_TARGET_AT[G.i] or G).success or 0
			self:pushText(G, "cancel", frame, count, LINE and LINE.force or 0, 0, 0, estimate, why)
		elseif best.i ~= self.GATHER.i or best.call ~= self.GATHER.call then
			self:gatherAt(best)
			self:pushVoteLine("switch", frame)
		end
	end
	if not self.gatherX and not self:gatherStart(LINE, count, frame) then
		return
	end
	if not self:gathered(LINE, self.gatherX, self.gatherZ) then
		return
	end
	local T = copyTarget(self.GATHER, self.PUSH_TARGET)
	local estimate = (self.PUSH_TARGET_AT[T.i] or T).success --of the vote of now, not of the start of the gather
	self:DrawPush(LINE.x or self.gatherX, LINE.z or self.gatherZ, T.x, T.z) --DA CANCELLARE
	self.PUSH, self.gatherX, self.pushSkip = T, nil, nil
	self:pushNeeds(T)
	militarytm:armyOut(LINE, self:pushPoint(T.x, T.z))
	self:armyTo(LINE, "push", "vantaggio", frame, estimate, (self.PUSH_TARGET_AT[T.i] or T).FIGHT)
	local seen = militarytm.pushScoutState == "arrived" and "yes"
		or militarytm.pushScoutState == "going" and "no"
		or militarytm.pushScoutState
	local extra = string.format(" scout=%s towers=%d startAt=%.2f", seen, self:towerMetal(T.x, T.z), self:StartAt())
	self:pushText(T, "start", frame, LINE.count, LINE.force, 0, 0, estimate, nil, extra)
	self:pushVoteLine("start", frame)
	if T.call then
		T.call.pushed = true
		self:callLine(T.call, "taken", frame, "")
	end
end

--the hold (order 72, pandaro: the push arrived and held stayed 8 minutes with no take and no vote, 71-guarda): the
--push arrived votes again at every turn, its target among the candidates (pushVote); another one tried with a vote
--higher than the one of the target is the new target (pushSwitch). Never with a building of ours under way on the
--target (pushBuilding: «it does not leave the towers half made»), nor from a call (order 90: it ends with its order)
function TacticTM:pushHold(frame)
	local T, LINE = self.PUSH, self.ai.militarytm.LINES[FRONT_KEY]
	if not (T and self.pushArrived and LINE and LINE.count > 0) or T.call or self:pushBuilding(T) then
		return
	end
	local _, best = self:pushVote(LINE)
	local CURRENT = self.PUSH_TARGET_AT[T.i]
	if best and best ~= CURRENT and (not CURRENT or best.vote > CURRENT.vote) then
		self:pushSwitch(LINE, best, CURRENT and CURRENT.vote or 0, frame)
	end
end

--a building of ours under way in the cell of the target, or in the one of its choke point (order 72)
function TacticTM:pushBuilding(T)
	local grid = self.ai.gridgm
	local choke = T.choke > 0 and T.chokeX and grid:RawPosToIndex(T.chokeX, T.chokeZ) or nil
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "UNFINISHED")) do
		if CARD.INDEX and (CARD.INDEX == T.i or CARD.INDEX == choke) then
			return true
		end
	end
	return false
end

--the push goes to the target best from where the army is (order 72): no gather, no step back to the line; it is not
--arrived any more, what is still to build is the one of the new target, its units take their new places. A line push
--event=switch of the new target, with " from=812 to=845 voteFrom=0.62 voteTo=0.80" (the cells and the votes) and
--the metal killed and lost of the old one; a line pushvote event=switch
function TacticTM:pushSwitch(LINE, best, voteFrom, frame)
	local T = self.PUSH ---@type table
	local from = T.i
	if self.pushArrived then
		self.pushArrived = false
		self.ai.signalsam:PushAt(self.teamId, nil, nil)
	end
	copyTarget(best, T)
	self:pushNeeds(T)
	self:DrawPush(LINE.x, LINE.z, T.x, T.z) --DA CANCELLARE
	if DebugGM.BLACKBOX then
		local extra = string.format(" from=%d to=%d voteFrom=%.2f voteTo=%.2f", from, T.i, voteFrom, T.vote)
		self:pushText(T, "switch", frame, LINE.count, LINE.force, LINE.killedAll, LINE.lostAll, T.success, nil, extra)
	end
	self.ai.militarytm:armyOut(LINE, self:pushPoint(T.x, T.z)) --after its line: the metal is of the old target
	self:pushVoteLine("switch", frame)
end

--what keeps the army from a push (order 59), nil if nothing: not on the line (back), in a fight under START_ESTIMATE
--with start, under EXIT for the gather (fight, order 60), our advanced lab being built (t2), our lab of level 3 being
--built (t3: order 72, pandaro, back after order 68), the army on its way back from a push (rientro) or not together
--(sparsi: order 88). No builder for a target where it builds: the vote (order 67)
function TacticTM:pushBlock(start)
	return (self.army ~= "line" and "back")
		or (self:armyLosing(start and START_ESTIMATE or MilitaryTM.EXIT) and "fight")
		or (self.ai.labstm:Input("t2Building") > 0 and "t2")
		or (self.ai.labstm:T3Building() and "t3")
		or (self.returning and "rientro")
		or (self:armySparse() and "sparsi")
		or nil
end

--under GATHER_SHARE of the metal of the army of the ground (armyMetal) is of the army of the line (order 88)
function TacticTM:armySparse()
	local militarytm = self.ai.militarytm
	local LINE = militarytm.LINES[FRONT_KEY]
	return (LINE and LINE.force or 0) < GATHER_SHARE * militarytm:armyMetal()
end

--a builder may take the spot of a push (order 62, pandaro: one check, at the start and at the arrival): the expander of
--the push (BuildersTM.pushExpanderID), or an expander of level 1 ready and not fled; the commander, not fled, only
--without a builder of level 1 alive
function TacticTM:pushBuilder()
	local builderstm = self.ai.builderstm
	if not builderstm then
		return false
	elseif builderstm.pushExpanderID then
		return true
	end
	local commander, t1 = false, false
	for _, builder in ipairs(builderstm.LIST) do
		if builder.isCommander then
			commander = builder.ready and not self.ai.alliesam:Fled(builder.id)
		elseif not LotsGM.IsAdvanced(builder.UNIT) then
			t1 = true
			if builder.post == "expansion" and builder.ready and not self.ai.alliesam:Fled(builder.id) then
				return true
			end
		end
	end
	return commander and not t1
end

--the gather goes to the target T (a candidate of the vote): kept in GATHER, its point at the cell of the section
--closest to the point of T (gatherX, gatherZ)
function TacticTM:gatherAt(T)
	local G = copyTarget(T, self.GATHER)
	local x, z = self:ClosestFront(G.x, G.z)
	self.gatherX, self.gatherZ = x or G.x, z or G.z
	return G
end

--a gather starts, if nothing stops it: true if so; else a line pushwait with the first reason (nofront, back, fight,
--t2, t3, rientro, sparsi, spots: no candidate, estimate: none tried, nobuilder: only where it builds and no builder)
function TacticTM:gatherStart(LINE, count, frame)
	local reason = (count == 0 and "nofront") or self:pushBlock(true)
	local candidates, best, why = 0, nil, nil ---@type integer, table?, string?
	if count > 0 then
		candidates, best, why = self:pushVote(LINE)
	end
	reason = reason or (candidates == 0 and "spots") or (not best and why) or nil
	if reason then
		if DebugGM.BLACKBOX and (reason ~= self.waitReason or frame - self.waitFrame >= WAIT_FRAMES) then
			local estimate = candidates > 0 and self.PUSH_TARGETS[1].success or 0
			self:pushWait(reason, frame, LINE, candidates, estimate)
		end
		return false
	end
	---@cast best table
	local G = self:gatherAt(best)
	self.waitReason = nil
	self.ai.militarytm:sendPushScout(G.x, G.z, frame)
	self:pushText(G, "gather", frame, count, LINE.force, 0, 0, G.success)
	self:pushVoteLine("gather", frame)
	return true
end

--why the gather falls (order 53), nil if it goes on: no unit in the army (nofront), pushBlock (back, fight, t2: order
--59). Its target by the vote: pushStart
function TacticTM:gatherFalls(count)
	if count == 0 then
		return "nofront"
	end
	return self:pushBlock(false)
end

--order 64: the push for the commander (CommanderTM:MayPush): the cell of its target, and the army in advantage there
--(order 67: its success over START_ESTIMATE, as at its start); nil out of a push
function TacticTM:PushAdvantage()
	local T, LINE = self.PUSH, self.ai.militarytm.LINES[FRONT_KEY]
	if not T or not LINE or self.army ~= "push" then
		return nil, false
	end
	return T.i, self:pushNow(LINE, T) > START_ESTIMATE
end

--back units of the push went to a hunt in the base, of its count units and metal, left stay (huntRecall): a line push
--recall; the push, or the gather, ends with none left
function TacticTM:pushRecalled(back, left, count, metal, frame)
	local T = self.PUSH or self.GATHER
	if DebugGM.BLACKBOX then
		self:pushText(T, "recall", frame, count, metal, 0, 0, 0, nil, string.format(" back=%d left=%d", back, left))
	end
	if left > 0 then
		return
	elseif self.PUSH then
		self:pushEnd(nil, "recall", frame, 0, true)
	else
		self.gatherX = nil
	end
end

-- the lines of the black box

--"[SGO bb] <frame> <team> pushwait why=spots units=23 fighting=yes spots=3 estimate=1.40 defense=6 attack=0": the
--reason, the units of the front line, the line in a fight, the candidates of a push (order 67), the success of the
--first of the vote (0 with none); defense and attack, the units of the squads that went out, no more (order 90). Of
--back, what keeps the army there (backEstimate, backLooked): " front=0.80 against=0.55 blob=12 far=900 ours=1200
--turrets=0 allies=600 enemy=2200", the two estimates, the blob and how far it is, the metal of the lower one
function TacticTM:pushWait(reason, frame, LINE, spots, estimate)
	self.waitReason, self.waitFrame = reason, frame
	local fighting = LINE and LINE.fighting and "yes" or "no"
	local text = "why=%s units=%d fighting=%s spots=%d estimate=%.2f defense=0 attack=0"
	local count = LINE and LINE.count or 0
	estimate = math.min(estimate, 99) --huge with no enemy at the spot: string.format refuses inf
	local line = string.format(text, reason, count, fighting, spots, estimate)
	if reason == "back" then
		local BACK = self.BACK
		line = line
			.. string.format(
				" front=%.2f against=%.2f blob=%d far=%d ours=%d turrets=%d allies=%d enemy=%d",
				mathMin(BACK.front, 99),
				mathMin(BACK.against, 99),
				BACK.blob,
				BACK.far > 0 and mathSqrt(BACK.far) or BACK.far,
				BACK.squad,
				BACK.turrets,
				BACK.allies,
				BACK.enemy
			)
	end
	DebugGM.BB(frame, self.teamId, "pushwait", line)
end

--"[SGO bb] <frame> <team> pushvote event=gather candidates=7 winner=812 c1=emex+tower:812:420:1.00:0.80:1.60:0.45:
--0.30:0.84:y c2=... c3=..." (order 67) at every choice of the target (event: gather, switch, start): of the first 3 of
--the vote, kind, cell, material, appetite, trust, success, boldness, distance, vote, and y if it may be tried, else n;
--the winner the cell of the target
function TacticTM:pushVoteLine(event, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local T = self.PUSH or self.GATHER
	local line = string.format("event=%s candidates=%d winner=%d", event, self.pushTargetCount, T and T.i or 0)
	for n = 1, math.min(3, self.pushTargetCount) do
		local C = self.PUSH_TARGETS[n]
		line = line
			.. string.format(
				" c%d=%s:%d:%d:%.2f:%.2f:%.2f:%.2f:%.2f:%.2f:%s",
				n,
				TacticTM.KindOf(C),
				C.i,
				C.material,
				C.appetite,
				C.trust,
				math.min(C.success, 99),
				C.boldness,
				C.distance,
				C.vote,
				C.try and "y" or "n"
			)
	end
	DebugGM.BB(frame, self.teamId, "pushvote", line)
end

--"[SGO bb] <frame> <team> boldness mex=0.50 advantage=0.40 area=0.30 cover=0.60 tech=0.00 target=1.00 boldness=0.56
--mexq=1.00 areaq=1.00 allymexq=1.00 allyareaq=1.00" once a minute (order 67): the signals of the
--boldness, the target one of the target of the push or of the gather (none: -, and the boldness without it); the
--quotas of the team and of the alliance of mex and area (order 83). The signals are made again here for the game too
--(BoldNow): with the black box off only the line is not written
function TacticTM:boldnessLine(frame)
	if frame < (self.boldLineFrame or -math.huge) + Toolbox.MINUTE then
		return
	end
	self.boldLineFrame = frame --its own minute: the vote makes the boldness too (MakeBold)
	local controlam = self.ai.controlam
	local B = controlam:MakeBold(self.teamId, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local T = self.PUSH or self.gatherX and self.GATHER
	local target = T and T.target or 0
	local bold = controlam:BoldFor(self.teamId, target)
	local text = "mex=%.2f advantage=%.2f area=%.2f cover=%.2f tech=%.2f target=%s boldness=%.2f"
		.. " mexq=%.2f areaq=%.2f allymexq=%.2f allyareaq=%.2f"
	local line = string.format(
		text,
		B.mex,
		B.advantage,
		B.area,
		B.cover,
		B.tech,
		T and string.format("%.2f", target) or "-",
		bold,
		B.mexQ,
		B.areaQ,
		B.allyMexQ,
		B.allyAreaQ
	)
	DebugGM.BB(frame, self.teamId, "boldness", line)
end

local WHY_EVENTS = { arrive = true, hold = true, leave = true, exit = true } --the lines with pushWhy

--"[SGO bb] <frame> <team> push spot=12 x=3000 z=2500 event=leave units=9 metal=1200 killed=800 lost=450
--estimate=0.35 repair=2 cell=812 kind=emex+tower call=- end=exit": the first spot of the target (0 with none) and its point,
--the units and their metal, the metal of the enemies killed in its fights and of its units dead (order 53; 0 for a
--gather or a cancel), the estimate (of a gather, a start, a cancel or an end: the success there from order 67, else 0),
--the units that repair; a cancel ends with why=<reason> (gatherFalls, pushVote). Order 67: the cell and the kinds of
--the target, and at its end why (end: finished, exit, t2, t3, dead, nobuilder, recall). Order 90: the builder that
--called it (- if none)
function TacticTM:pushLine(LINE, T, event, frame, estimate)
	local extra = WHY_EVENTS[event] and DebugGM.BLACKBOX and self:pushWhy(T) or nil
	self:pushText(T, event, frame, LINE.count, LINE.force, LINE.killedAll, LINE.lostAll, estimate, nil, extra)
end

--order 70 (pandaro: why do the pushes leave? the black box only): the numbers of the last look at the target in the
--lines arrive, hold, leave and exit: " ours=1200 turrets=0 est=0.85 trust=0.00 age=45 arrival=12.3 seen=n enemy=800 blobs=2 exitAt=0.50":
--the metal of the army but its antiair and of our turrets in the estimate, the estimate
--without the trust, the trust, the age of what we know of the target (0 seen now), the seconds the closest enemy army
--takes to come (-1 if none, or its speed not known), if its cell is in sight or on the radar now, the metal of the mobile
--enemies in the estimate how many blobs and the estimate under which the push on its way ends (order 72: 1 - the
--boldness of its target at the last look, pushExitAt). -1 for what was not looked at yet. All without the allies; the
--estimate= of a leave is the one of the fight, with them: what it is made of is in the line frontline of that frame
function TacticTM:pushWhy(T)
	local text = " ours=%d turrets=%d est=%.2f trust=%.2f age=%d arrival=%.1f seen=%s enemy=%d blobs=%d exitAt=%.2f"
	local estimate, FIGHT = mathMin(T.estimate or -1, 99), T.FIGHT
	return string.format(
		text,
		FIGHT and FIGHT.squad or -1,
		FIGHT and FIGHT.turrets or -1,
		estimate,
		T.trust or -1,
		T.age or -1,
		T.arrival and T.arrival < HUGE and T.arrival or -1,
		T.seen and "y" or "n",
		T.enemy or -1,
		T.blobs or -1,
		T.exitAt or -1
	)
end

local END_OF = { done = "finished", leave = "exit", exit = "exit", t2 = "t2", t3 = "t3", dead = "dead" }
END_OF.nobuilder, END_OF.recall = "nobuilder", "recall"

function TacticTM:pushText(T, event, frame, units, metal, killed, lost, estimate, why, extra)
	if not DebugGM.BLACKBOX then
		return
	end
	estimate = math.min(estimate, 99) --as in pushWait
	local text = "spot=%d x=%d z=%d event=%s units=%d metal=%d killed=%d lost=%d estimate=%.2f repair=%d"
	local spot = T.spotCount > 0 and T.SPOTS[1] or 0
	local line = string.format(
		text,
		spot,
		T.x,
		T.z,
		event,
		units,
		metal,
		killed,
		lost,
		estimate,
		self.ai.militarytm:pushRepairers()
	)
	line = why and line .. " why=" .. why or line
	line = extra and line .. extra or line
	line = line
		.. string.format(" cell=%d kind=%s call=%s", T.i, T.kind or TacticTM.KindOf(T), T.call and T.call.id or "-")
	line = END_OF[event] and line .. " end=" .. END_OF[event] or line
	DebugGM.BB(frame, self.teamId, "push", line)
end

--the target of the push in the line linefight (order 59): its first spot, else its cell (order 67)
function TacticTM:pushPost()
	local T = self.PUSH ---@type table
	return T.spotCount > 0 and T.SPOTS[1] or T.i
end

-- who may pass the line

--the unit may go beyond the line to x, z: a plane; a scout that scouts (not one in a hunt); the army that pushes, of one
--unit too; a rez behind it (rezBehind); who comes back from a push, only to a point no farther ahead than where it is
--(waitPlace: all together); a called unit, only to the place given beyond the line (arcPlaces). Never a wounded unit
function TacticTM:mayPass(behaviour, x, z)
	local push = self.army == "push"
	if behaviour.UNIT.mtype == "air" or behaviour.isScout and not behaviour.hunt then
		return true
	elseif behaviour.wounded then
		return false
	elseif push then
		return behaviour.post == FRONT_KEY or behaviour.rez and behaviour.pushX ~= nil
	elseif x == behaviour.outX and z == behaviour.outZ then
		return true
	elseif not self.returning or behaviour.post ~= FRONT_KEY then
		return false
	end
	local unitX, unitZ = behaviour:Position()
	--1: the rounding
	return unitX ~= nil and (x - unitX) * self.wayX + (z - unitZ) * self.wayZ <= 1
end

--the units of LINE called on BLOB may go out of the line to it (order 95): the army on the line, not while it gathers or
--comes back from a push, and only on who hits a building or a builder of ours (EnemyAM:HitsOurs); if the alliance is even
--there too (EvenThere)
function TacticTM:MayCallOut(LINE, BLOB)
	return LINE.anchor == FRONT_KEY
		and self.army == "line"
		and not self.gatherX
		and not self.returning
		and self.ai.enemyam:HitsOurs(BLOB)
end

--the alliance is even in the fight just estimated with the allies (MilitaryTM.FIGHT), with metal the force of ours there
function TacticTM:EvenThere(metal)
	local FIGHT = self.ai.militarytm.FIGHT
	return metal + FIGHT.turrets + FIGHT.allies >= CALL_EVEN * FIGHT.enemy
end

--where the unit may go that wants to go to x, z: there, and true; beyond the line (TacticTM:Beyond), if it may not
--pass (mayPass), the same point brought back onto the line along its way, and false. Nobody (nil: the post of a hunt)
--never passes. LINE: x, z is a place of its line on the arc of a fight: beyond the line only in the push (else see
--MayCallOut), and there (1b, the reviewer: who runs away is not followed) no farther from the target of the push than the middle of the army, or
--than the reach of the line. The last who asks is MilitaryB, before it gives an order (gate)
function TacticTM:MayGo(behaviour, x, z, LINE)
	local T = LINE and LINE.anchor == FRONT_KEY and self.army == "push" and self.PUSH
	local far = false
	if T then
		local most = math.max(Toolbox.Distance(LINE.x, LINE.z, T.x, T.z), LINE.reach)
		far = Toolbox.Distance(x, z, T.x, T.z) > most
	end
	if not self:Beyond(x, z) then
		return x, z, not far
	elseif T and not far or not LINE and behaviour and self:mayPass(behaviour, x, z) then
		return x, z, true
	end
	local ahead = self:Ahead(x, z)
	return x - ahead * self.wayX, z - ahead * self.wayZ, false
end
