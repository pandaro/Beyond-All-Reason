--where a builder of BuildersTM builds when its job says what and not where: the spot of an extractor (free and safe,
--its road too: ControlAM), the place near the middle of the base. BuildersTM
--gives the builder (its BuildersB) and makes it build there; PlacementTM chooses and promises the place (BuildingsTM)

local ROAD_CHOICES = 3 --@tune 2 6 the closest spots in a straight line whose path is measured: the closest by road is taken
PlacementTM.ROAD_CHOICES = ROAD_CHOICES --for the help of BuildersTM, that measures the road the same way

function PlacementTM:initSpots() --tables used again by every call
	self.SPOT_LIST = {} ---@type integer[] the spots that BuildingsTM gives
	self.EMPTY_LIST = {} ---@type integer[] the empty spots of Mex2 (order 58)
	self.SPOT_DISTANCE = {} ---@type number[] the distance of the spots of SPOT_LIST in Mex2, by their place there
	self.ROAD_XS, self.ROAD_ZS = {}, {} ---@type number[], number[] the places whose road is measured (PathGM:ClosestByRoad)
	self.ROAD_COUNTS = { paths = 0, pathMs = 0, roadDiffers = 0 } ---@type table<string, number> for [SGO builders]
	self.SAFE_LIST = {} ---@type integer[] the free and safe spots at the last SafeSpots
	self.safeFrame, self.safeCount = -1, 0 ---@type integer, integer
end

--the spots the builder may take, in SPOT_LIST, the closest first: within reach of centreX, centreZ if given; how many,
--and x, z of the builder
function PlacementTM:spotsFor(builder, centreX, centreZ, reach)
	local x, _, z = Spring.GetUnitPosition(builder.id)
	return self.ai.buildingstm:Spots(builder.UNIT, x, z, self.SPOT_LIST, centreX, centreZ, reach), x, z
end

--the spot for the extractor defID of the builder, promised to it: its key and x, z; nil if none. With centreX, centreZ
--(the jobs of the opening) the closest by road of the closest ones in a straight line within reach of them; for the
--commander where it may work (keepArea). Without them the next extractor (nextMex)
function PlacementTM:Mex(builder, defID, centreX, centreZ, reach)
	if not centreX then
		return self:nextMex(builder, defID)
	end
	local SPOTS = self.SPOT_LIST
	local count, x, z = self:spotsFor(builder, centreX, centreZ, reach)
	if builder.isCommander then
		count = self:keepArea(SPOTS, count)
	end
	if count == 0 then
		return nil
	end
	return self:takeSpot(builder, defID, x, z, count, "TakeSpot")
end

--the next extractor of a builder, the commander too (order 42, pandaro: «il mex più vicino a me è libero? Vado. No?
--Faccio altro»): one spot only, the closest to the builder that it reaches with no extractor of the alliance on it nor
--promised to another builder, where the team may work (BuildingsTM:ClosestSpot, order 43). It takes it if it is free
--and safe: free for EcoAM (no enemy extractor, no building of another team) and safe for it (BuildingsTM:Spots), and
--with a safe road (safeSpot). Else no extractor: the builder does something else. The commander by its own rule
--(frontMex)
function PlacementTM:nextMex(builder, defID)
	if builder.isCommander then
		return self:frontMex(builder, defID)
	end
	local buildingstm, SPOTS = self.ai.buildingstm, self.SPOT_LIST
	local x, _, z = Spring.GetUnitPosition(builder.id)
	local k = x and buildingstm:ClosestSpot(builder.UNIT, x, z)
	local free = false
	if k then --only that spot is looked at
		local spotX, spotZ = buildingstm:SpotAt(k)
		for n = 1, buildingstm:Spots(builder.UNIT, x, z, SPOTS, spotX, spotZ, 0) do
			free = free or SPOTS[n] == k
		end
	end
	if not free or not self:safeSpot(builder, x, z, k) then
		return nil
	end
	return buildingstm:TakeSpot(k, defID, builder.id)
end

--the next extractor of the commander (pandaro, 24 December): of the spots that it may take now (free, safe and reached:
--BuildingsTM:Spots; where the team may work: keepArea; by the line: behindLine; order 87: before the middle, p under
--0.5) the one of the highest value, near times ahead. near: 1 the closest to it, the others the distance of the closest
--over their own. ahead: 1 the one closest to the middle on foot between us and the enemy, 0 at our start: p
--(ControlAM:FootPart) over the highest of the list. The two that divide are the same for the whole list, so the value
--is p over the distance: the way toward the front that each elmo of walk gives. If its road is not safe none, as nextMex
function PlacementTM:frontMex(builder, defID)
	local buildingstm, controlam, SPOTS = self.ai.buildingstm, self.ai.controlam, self.SPOT_LIST
	if not Spring.GetUnitPosition(builder.id) then
		return nil
	end
	local count, x, z = self:spotsFor(builder)
	count = self:behindLine(SPOTS, self:keepArea(SPOTS, count))
	local best, most = nil, -1 ---@type integer?, number
	for n = 1, count do
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
		local p = controlam:FootPart(self.ai.gridgm:RawPosToIndex(spotX, spotZ)) or 0
		local value = p / math.max(Toolbox.Distance(x, z, spotX, spotZ), 1)
		if p < 0.5 and value > most then
			best, most = SPOTS[n], value
		end
	end
	if not best or not self:safeSpot(builder, x, z, best) then
		return nil
	end
	return buildingstm:TakeSpot(best, defID, builder.id)
end

--the spot for the advanced extractor defID of the builder at x, z (order 58, pandaro: the closest, no precedence): on an
--extractor of ours (BuildingsTM:Upgrades), or empty by the rules of the expander of level 1 (nextMex: free and safe,
--BuildingsTM:Spots; where the team may work, keepArea; behind the line or as far ahead as the boldness lets,
--behindLine), in one list by their distance; the closest by road of the closest ones in a straight line. Promised to
--it: its key and x, z, and true if empty; nil if none
function PlacementTM:Mex2(builder, defID, x, z)
	local buildingstm, SPOTS, EMPTY, DISTANCE = self.ai.buildingstm, self.SPOT_LIST, self.EMPTY_LIST, self.SPOT_DISTANCE
	local empty = self:behindLine(EMPTY, self:keepArea(EMPTY, buildingstm:Spots(builder.UNIT, x, z, EMPTY)))
	local count = buildingstm:Upgrades(defID, builder.UNIT, x, z, SPOTS)
	for n = 1, count do
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
		DISTANCE[n] = (spotX - x) ^ 2 + (spotZ - z) ^ 2
	end
	for e = 1, empty do --by insertion: the lists are short
		local spotX, spotZ = buildingstm:SpotAt(EMPTY[e])
		local distance = (spotX - x) ^ 2 + (spotZ - z) ^ 2
		local n = count + 1
		while n > 1 and DISTANCE[n - 1] > distance do
			SPOTS[n], DISTANCE[n] = SPOTS[n - 1], DISTANCE[n - 1]
			n = n - 1
		end
		SPOTS[n], DISTANCE[n], count = EMPTY[e], distance, count + 1
	end
	if count == 0 then
		return nil
	end
	local key, spotX, spotZ = self:takeSpot(builder, defID, x, z, count, nil)
	return key, spotX, spotZ, key ~= nil and buildingstm.SPOT_STATE[-key] == -builder.id
end

--of the first count spots of SPOT_LIST, the closest by road of the ROAD_CHOICES first, then the others in order, the
--first that BuildingsTM promises to the builder (take: TakeSpot or TakeUpgrade; nil: TakeSpot for a spot without an
--extractor, else TakeUpgrade): its key and x, z; nil if none
function PlacementTM:takeSpot(builder, defID, x, z, count, take)
	local buildingstm, SPOTS = self.ai.buildingstm, self.SPOT_LIST
	local first = self:closestByRoad(builder, x, z, math.min(count, ROAD_CHOICES))
	for attempt = 0, count - 1 do
		local n = attempt == 0 and first or attempt < first and attempt or attempt + 1
		if n <= count and self:safeSpot(builder, x, z, SPOTS[n]) then
			local how = take or buildingstm.SPOT_STATE[SPOTS[n]] == 0 and "TakeSpot" or "TakeUpgrade"
			local key, spotX, spotZ = buildingstm[how](buildingstm, SPOTS[n], defID, builder.id)
			if key then
				return key, spotX, spotZ
			end
		end
	end
end

--order 36: the free and safe spots: free, reached and with no threat there for the builder of level 1 of the faction
--(BuildingsTM:Spots from the middle of the base), kept by keepArea and by behindLine (behind the line, or ahead of it
--as far as the boldness lets); in SAFE_LIST, how many. Once a frame
function PlacementTM:SafeSpots()
	local frame = Spring.GetGameFrame()
	if frame == self.safeFrame then
		return self.safeCount
	end
	self.safeFrame = frame
	local FACTION = self.ai.builderstm.FACTION ---@type table?
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	local x, z = self.ai.buildingstm:BaseCentre()
	local count = 0
	if UNIT and x then
		count = self:keepArea(self.SAFE_LIST, self.ai.buildingstm:Spots(UNIT, x, z, self.SAFE_LIST))
	end
	count = self:behindLine(self.SAFE_LIST, count)
	self.safeCount = count
	return count
end

--the spots of SPOTS behind the line (TacticTM:BehindLine; all without a line), or ahead of it as far as the boldness
--lets (BoldReach), kept in order; how many (order 53)
function PlacementTM:behindLine(SPOTS, count)
	local buildingstm, tactictm, kept = self.ai.buildingstm, self.ai.tactictm, 0
	for n = 1, count do
		local x, z = buildingstm:SpotAt(SPOTS[n])
		if tactictm:BehindLine(x, z) ~= false or tactictm:BoldReach(x, z) then
			kept = kept + 1
			SPOTS[kept] = SPOTS[n]
		end
	end
	Toolbox.ClearTail(SPOTS, kept)
	return kept
end

--the builder at x, z reaches the spot k, safe (BuildingsTM), by a safe road too (ControlAM:SafeRoad)
function PlacementTM:safeSpot(builder, x, z, k)
	local spotX, spotZ = self.ai.buildingstm:SpotAt(k)
	return self.ai.controlam:SafeRoad(builder.UNIT, x, z, spotX, spotZ) ~= nil
end

--of the first count spots of the list, in order, the ones where the team may work (TacticTM:MayWork, order 43: the
--territory, if we know the place and if it is on our side are not asked any more)
function PlacementTM:keepArea(SPOTS, count)
	local buildingstm, tactictm, kept = self.ai.buildingstm, self.ai.tactictm, 0 ---@type table, table, integer
	for n = 1, count do
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
		if tactictm:MexMayWork(spotX, spotZ) then
			kept = kept + 1
			SPOTS[kept] = SPOTS[n]
		end
	end
	Toolbox.ClearTail(SPOTS, kept)
	return kept
end

function PlacementTM:closestByRoad(builder, x, z, count) --the place in SPOT_LIST of the closest by road of the first count
	if count == 1 then
		return 1
	end
	local start = DebugGM.LINES.buildersMeasure and Spring.GetTimerMicros() or nil
	local XS, ZS = self.ROAD_XS, self.ROAD_ZS
	for n = 1, count do
		XS[n], ZS[n] = self.ai.buildingstm:SpotAt(self.SPOT_LIST[n])
	end
	local best = self.ai.pathgm:ClosestByRoad(builder.UNIT.mtype, self.ai.alliesam.LAB_LIST, x, z, XS, ZS, count)
	best = best > 0 and best or 1
	local counts = self.ROAD_COUNTS
	counts.paths = counts.paths + count
	counts.roadDiffers = counts.roadDiffers + (best == 1 and 0 or 1)
	if start then
		counts.pathMs = counts.pathMs + Spring.DiffTimers(Spring.GetTimerMicros(), start, true, true)
	end
	return best
end

--a place for defID in a cell of the role, the free one closest to the middle of the base (BuildingsTM:BaseCentre),
--promised to the builder: its key and x, z; nil if none
function PlacementTM:NearBase(role, defID, builder)
	local x, z = self.ai.buildingstm:BaseCentre()
	if not x then
		return nil
	end
	return self:PlaceNear(role, defID, builder.id, builder.UNIT, x, z)
end
