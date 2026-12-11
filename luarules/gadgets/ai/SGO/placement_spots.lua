--where a builder of BuildersTM builds when its job says what and not where: the spot of an extractor, the place near the
--middle of the base, the tower of the base, the middle of the nano turrets. BuildersTM gives the builder (its BuildersB)
--and makes it build there; PlacementTM chooses and promises the place (BuildingsTM)

local ROAD_CHOICES = 3 --@tune 2 6 the closest spots in a straight line whose path is measured: the closest by road is taken
local LAB_TOWERS = 1 --@tune 1 2 light laser towers in the cell of the lab, if there is room: else in a cell of the role mix
local LAB_KEY = "factory" --the labs in the lists of AlliesAM: their category of ArmyGM
PlacementTM.ROAD_CHOICES = ROAD_CHOICES --for the help of BuildersTM, that measures the road the same way

function PlacementTM:initSpots() --tables used again by every call
	self.SPOT_LIST = {} ---@type integer[] the spots that BuildingsTM gives
	self.ROAD_XS, self.ROAD_ZS = {}, {} ---@type number[], number[] the places whose road is measured (PathGM:ClosestByRoad)
	self.ROAD_COUNTS = { paths = 0, pathMs = 0, roadDiffers = 0 } ---@type table<string, number> for [SGO builders]
end

--the spots the builder may take, in SPOT_LIST, the closest first: within reach of centreX, centreZ if given; how many,
--and x, z of the builder
function PlacementTM:spotsFor(builder, centreX, centreZ, reach)
	local x, _, z = Spring.GetUnitPosition(builder.id)
	return self.ai.buildingstm:Spots(builder.UNIT, x, z, self.SPOT_LIST, centreX, centreZ, reach), x, z
end

--the spot for the extractor defID of the builder: the closest by road of the closest ones in a straight line; within
--reach of centreX, centreZ if given; where TacticTM expands with expansion; where the commander may work
--(BuildersTM:CommanderMay) for the commander. Promised to it: its key and x, z; nil if none
function PlacementTM:Mex(builder, defID, centreX, centreZ, reach, expansion)
	local SPOTS = self.SPOT_LIST
	local count, x, z = self:spotsFor(builder, centreX, centreZ, reach)
	if expansion or builder.isCommander then
		count = self:keepArea(SPOTS, count, expansion, builder.isCommander)
	end
	if count == 0 then
		return nil
	end
	return self:takeSpot(builder, defID, x, z, count, "TakeSpot")
end

--the spot for the advanced extractor defID of the builder at x, z, on an extractor of ours (BuildingsTM:Upgrades): the
--closest by road of the closest ones in a straight line. Promised to it: its key and x, z; nil if none
function PlacementTM:Mex2(builder, defID, x, z)
	local count = self.ai.buildingstm:Upgrades(defID, builder.UNIT, x, z, self.SPOT_LIST)
	if count == 0 then
		return nil
	end
	return self:takeSpot(builder, defID, x, z, count, "TakeUpgrade")
end

--of the first count spots of SPOT_LIST, the closest by road of the ROAD_CHOICES first, then the others in order, the
--first that BuildingsTM promises to the builder (take: TakeSpot or TakeUpgrade): its key and x, z; nil if none
function PlacementTM:takeSpot(builder, defID, x, z, count, take)
	local buildingstm, SPOTS = self.ai.buildingstm, self.SPOT_LIST
	local first = self:closestByRoad(builder, x, z, math.min(count, ROAD_CHOICES))
	for attempt = 0, count - 1 do
		local n = attempt == 0 and first or attempt < first and attempt or attempt + 1
		if n <= count then
			local key, spotX, spotZ = buildingstm[take](buildingstm, SPOTS[n], defID, builder.id)
			if key then
				return key, spotX, spotZ
			end
		end
	end
end

--of the first count spots of the list, in order, the ones where TacticTM expands with expansion, else in our area; for
--the commander, also where it may work (BuildersTM:CommanderMay)
function PlacementTM:keepArea(SPOTS, count, expansion, commander)
	local tactictm, kept = self.ai.tactictm, 0 ---@type table, integer
	for n = 1, count do
		local spotX, spotZ = self.ai.buildingstm:SpotAt(SPOTS[n])
		local area = expansion and tactictm:InExpansion(spotX, spotZ)
			or not expansion and tactictm:InOurArea(spotX, spotZ)
		if area and (not commander or self.ai.builderstm:CommanderMay(spotX, spotZ)) then
			kept = kept + 1
			SPOTS[kept] = SPOTS[n]
		end
	end
	for n = #SPOTS, kept + 1, -1 do
		SPOTS[n] = nil
	end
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
	local best = self.ai.pathgm:ClosestByRoad(builder.UNIT.mtype, self.ai.allyId, x, z, XS, ZS, count)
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

--the light laser tower defID of the base: in the cell of the lab if there is room, else in a cell of the role mix; on the
--free place closest to the middle of the buildings of the base, promised to the builder: its key and x, z; nil if none
function PlacementTM:BaseTower(defID, builder)
	local x, z = self.ai.buildingstm:BaseCentre()
	if not x then
		return nil
	end
	local key, placeX, placeZ = self:PlaceInLab(defID, builder.id, x, z, LAB_TOWERS)
	if not key then
		return self:NearBase("mix", defID, builder)
	end
	return key, placeX, placeZ
end

--the place near which the nano turrets go: a lab of ours, the first finished in the list of AlliesAM, else the first
--under way; else the middle of the base (BuildingsTM:BaseCentre); nil if none
function PlacementTM:NanoCentre()
	local x, z = nil, nil ---@type number?, number?
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, LAB_KEY)) do
		if CARD.x and CARD.finished then
			return CARD.x, CARD.z
		elseif CARD.x and not x then
			x, z = CARD.x, CARD.z
		end
	end
	if not x then
		return self.ai.buildingstm:BaseCentre()
	end
	return x, z
end

--a place for the tower defID in a cell of the role, the free one closest to x, z, within range of x, z: promised to the
--builder, its key and x, z; nil if none, or if the closest is out of range (its promise is undone)
function PlacementTM:PlaceWithin(role, defID, builder, x, z, range)
	local key, placeX, placeZ = self:PlaceNear(role, defID, builder.id, builder.UNIT, x, z)
	if key and (placeX - x) ^ 2 + (placeZ - z) ^ 2 > range * range then
		self.ai.buildingstm:Release(key, builder.id)
		return nil
	end
	return key, placeX, placeZ
end
