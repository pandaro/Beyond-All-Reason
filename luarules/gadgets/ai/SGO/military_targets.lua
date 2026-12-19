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
--centre of the cell

--the kinds of a candidate, in the order of its name in the black box (kindOf)
local KINDS = { "mex", "geo", "emex", "breach", "choke", "eco", "lab", "nano", "radar", "jammer", "tower", "builder", "wreck" }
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
	return T
end

--the point of the candidate: the first that sets it of spot (3), geo (2), choke (1); the centre with none
local function setPoint(T, x, z, rank)
	if not T.point or rank > T.point then
		T.x, T.z, T.point = x, z, rank
	end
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
	local grid = self.ai.gridgm
	local SPOTS = self.CANDIDATE_SPOTS
	for n = 1, buildingstm:PushSpots(UNIT, baseX, baseZ, baseX, baseZ, SPOTS) do
		local k = SPOTS[n]
		local x, z = buildingstm:SpotAt(k)
		local T = self:pushTargetAt(grid:RawPosToIndex(x, z))
		local enemy = self.ai.ecoam:SpotState(buildingstm.SPOTS[k]) == "enemy"
		T.mex = T.mex + (enemy and 0 or 1) --the enemy one is its extractor (emex: enemyCandidates)
		T.spotCount = T.spotCount + 1
		T.SPOTS[T.spotCount] = k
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
			local kind = buildingKind(BUILDING.UNIT)
			T[kind], T.known = T[kind] + 1, true
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST or {}) do
		local i, ENEMY_UNIT = ENEMY.INDEX, ENEMY.UNIT
		if i and type(ENEMY_UNIT) == "table" and isBuilder(ENEMY_UNIT) then
			if self.PUSH_TARGET_AT[i] or self:pushCell(i, UNIT, baseX, baseZ) then
				local T = self:pushTargetAt(i)
				T.builder, T.known = T.builder + 1, true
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
			T.wreck = 1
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
