--where a builder of BuildersTM builds when its job says what and not where: the spot of an extractor, the place near the
--middle of the base, the tower of the base, the middle of the nano turrets. BuildersTM gives the builder (its BuildersB)
--and makes it build there; PlacementTM chooses and promises the place (BuildingsTM)

local ROAD_CHOICES = 3 --@tune 2 6 the closest spots in a straight line whose path is measured: the closest by road is taken
local LAB_TOWERS = 1 --@tune 1 2 light laser towers in the cell of the lab, if there is room: else in a cell of the role mix
local LAB_KEY = "factory" --the labs in the lists of AlliesAM: their category of ArmyGM
--the user (order 32): no spot in the neutral territory where we do not know: not in radar nor in sight now and not seen
--in the last KNOWN_AGE frames (ScoutedAM:Known; keepArea)
local KNOWN_AGE = 1800 --@tune 900 3600
--order 40: the next extractor is one of the SPOT_TRIES free spots closest to the middle of the base, counted before the
--ones with threat or not known are left; none of them safe, no extractor
local SPOT_TRIES = 5 --@tune 3 10
PlacementTM.ROAD_CHOICES = ROAD_CHOICES --for the help of BuildersTM, that measures the road the same way
PlacementTM.KNOWN_AGE = KNOWN_AGE --for the radar of the push (BuildersTM:pushRadar)
PlacementTM.SPOT_TRIES = SPOT_TRIES --read from the object: the specs change it

function PlacementTM:initSpots() --tables used again by every call
	self.SPOT_LIST = {} ---@type integer[] the spots that BuildingsTM gives
	self.ROAD_XS, self.ROAD_ZS = {}, {} ---@type number[], number[] the places whose road is measured (PathGM:ClosestByRoad)
	self.ROAD_COUNTS = { paths = 0, pathMs = 0, roadDiffers = 0 } ---@type table<string, number> for [SGO builders]
	self.SAFE_ROAD = {} ---@type number[] the turns of the last road of SafeRoad: x, z in a row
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
--commander where it may work (BuildersTM:CommanderMay). Without them the next extractor (nextMex)
function PlacementTM:Mex(builder, defID, centreX, centreZ, reach)
	if not centreX then
		return self:nextMex(builder, defID)
	end
	local SPOTS = self.SPOT_LIST
	local count, x, z = self:spotsFor(builder, centreX, centreZ, reach)
	if builder.isCommander then
		count = self:keepArea(SPOTS, count, true)
	end
	if count == 0 then
		return nil
	end
	return self:takeSpot(builder, defID, x, z, count, "TakeSpot")
end

--the next extractor of a builder, the commander too (order 14bis, pandaro; order 40): the candidates are the SPOT_TRIES
--free spots closest to the middle of the base that it reaches (no extractor on them and no builder that goes there:
--BuildingsTM:Spots), counted before the ones with threat for it, in the territory of the enemy or neutral and not known
--(keepArea), for the commander where it may not work, or with threat on the road (safeSpot) are left. Of the safe
--ones, a builder that expands (builder.expanding: it finished an extractor and goes on) takes the closest to it, so that
--it does not walk back; else (from the base, just out, after a flight or another job; order 32) the closest to the
--middle of the base. In a straight line. None safe: none. The builder expands from then on
function PlacementTM:nextMex(builder, defID)
	local key, spotX, spotZ = self:nextSpot(builder, defID)
	builder.expanding = builder.expanding or key ~= nil
	return key, spotX, spotZ
end

--the SPOT_TRIES spots of SPOTS closest to the middle of the base baseX, baseZ, of the first count ones, as the first in
--SPOTS, then the ones with threat for UNIT there left and keepArea: how many are kept
function PlacementTM:candidates(UNIT, SPOTS, count, baseX, baseZ, commander)
	local buildingstm, threatam, grid = self.ai.buildingstm, self.ai.threatam, self.ai.gridgm
	local tries = math.min(count, self.SPOT_TRIES)
	for t = 1, tries do
		local best, least = t, math.huge
		for n = t, count do
			local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
			local distance = (spotX - baseX) ^ 2 + (spotZ - baseZ) ^ 2
			if distance < least then
				best, least = n, distance
			end
		end
		SPOTS[t], SPOTS[best] = SPOTS[best], SPOTS[t]
	end
	local kept = 0
	for n = 1, tries do
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
		if threatam:ThreatFor(UNIT, grid:RawPosToIndex(spotX, spotZ)) <= 0 then
			kept = kept + 1
			SPOTS[kept] = SPOTS[n]
		end
	end
	Toolbox.ClearTail(SPOTS, kept)
	return self:keepArea(SPOTS, kept, commander)
end

function PlacementTM:nextSpot(builder, defID)
	local buildingstm, SPOTS = self.ai.buildingstm, self.SPOT_LIST
	local x, _, z = Spring.GetUnitPosition(builder.id)
	local baseX, baseZ = buildingstm:BaseCentre()
	baseX, baseZ = baseX or x, baseZ or z
	local count = buildingstm:Spots(builder.UNIT, x, z, SPOTS, nil, nil, nil, true)
	count = self:candidates(builder.UNIT, SPOTS, count, baseX, baseZ, builder.isCommander)
	local fromX, fromZ = baseX, baseZ
	if builder.expanding then
		fromX, fromZ = x, z
	end
	while count > 0 do
		local best, least = 1, math.huge
		for n = 1, count do
			local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
			local distance = (spotX - fromX) ^ 2 + (spotZ - fromZ) ^ 2
			if distance < least then
				best, least = n, distance
			end
		end
		local key, spotX, spotZ ---@type integer?, number?, number?
		if self:safeSpot(builder, x, z, SPOTS[best]) then
			key, spotX, spotZ = buildingstm:TakeSpot(SPOTS[best], defID, builder.id)
		end
		if key then
			return key, spotX, spotZ
		end
		SPOTS[best] = SPOTS[count]
		count = count - 1
	end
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
		if n <= count and self:safeSpot(builder, x, z, SPOTS[n]) then
			local key, spotX, spotZ = buildingstm[take](buildingstm, SPOTS[n], defID, builder.id)
			if key then
				return key, spotX, spotZ
			end
		end
	end
end

--order 36: the free and safe spots, the ones nextMex gives: the candidates of nextMex (order 40) for the builder of
--level 1 of the faction from the middle of the base; in SAFE_LIST, how many. Once a frame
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
		local SAFE = self.SAFE_LIST
		count = self:candidates(UNIT, SAFE, self.ai.buildingstm:Spots(UNIT, x, z, SAFE, nil, nil, nil, true), x, z, false)
	end
	self.safeCount = count
	return count
end

-- the road of a builder (P7, order 31)

--the builder at x, z reaches the spot k by a road with no threat for it (SafeRoad): else the spot is left as one with
--threat
function PlacementTM:safeSpot(builder, x, z, k)
	local spotX, spotZ = self.ai.buildingstm:SpotAt(k)
	return self:SafeRoad(builder.UNIT, x, z, spotX, spotZ) ~= nil
end

--the road of a builder of type UNIT from x, z to toX, toZ: the threat of ThreatAM for it on the cells it crosses, but
--the cell where it stands (it leaves it anyway). With threat on the shortest road, the road where a step into a cell
--with threat costs more (ThreatAM:RoadCosts, the costs of the squads too), if that one crosses none. In SAFE_ROAD
--x and z of its turns (PathGM, turnsOnly), the last at toX, toZ: how many; 0 when the shortest road crosses no threat
--(or there is none: the order goes as before); nil when every road crosses a threat
function PlacementTM:SafeRoad(UNIT, x, z, toX, toZ)
	local pathgm, ROAD = self.ai.pathgm, self.SAFE_ROAD
	local count = pathgm:Path(UNIT.mtype, self.ai.allyId, x, z, toX, toZ, ROAD, nil, true)
	if count == 0 or not self:roadThreat(UNIT, x, z, count) then
		return 0
	end
	count = pathgm:Path(UNIT.mtype, self.ai.allyId, x, z, toX, toZ, ROAD, self.ai.threatam:RoadCosts(UNIT), true)
	if count > 0 and not self:roadThreat(UNIT, x, z, count) then
		return count
	end
end

--a cell with threat for UNIT on the count turns of SAFE_ROAD from x, z, but the cell of x, z: looked at every half cell
function PlacementTM:roadThreat(UNIT, x, z, count)
	local grid, threatam, ROAD = self.ai.gridgm, self.ai.threatam, self.SAFE_ROAD
	local start, step = grid:RawPosToIndex(x, z), grid.gridSizeHalf
	local lastX, lastZ = x, z
	for k = 1, count do
		local pointX = ROAD[2 * k - 1] --[[@as number]]
		local pointZ = ROAD[2 * k] --[[@as number]]
		local steps = math.max(1, math.ceil(Toolbox.Distance(pointX, pointZ, lastX, lastZ) / step))
		for s = 1, steps do
			local i = grid:RawPosToIndex(lastX + (pointX - lastX) * s / steps, lastZ + (pointZ - lastZ) * s / steps)
			if i and i ~= start and threatam:ThreatFor(UNIT, i) > 0 then
				return true
			end
		end
		lastX, lastZ = pointX, pointZ
	end
	return false
end

--of the first count spots of the list, in order, the ones out of the territory of the enemy (ControlAM: enemy or
--contested, on the ground) and, in the neutral one, on our side (ourSide, order 35) or known (ScoutedAM:Known,
--KNOWN_AGE); for the commander, also where it may work (BuildersTM:CommanderMay)
function PlacementTM:keepArea(SPOTS, count, commander)
	local controlam, grid, kept = self.ai.controlam, self.ai.gridgm, 0 ---@type table, table, integer
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	for n = 1, count do
		local spotX, spotZ = self.ai.buildingstm:SpotAt(SPOTS[n])
		local i = grid:RawPosToIndex(spotX, spotZ)
		local territory = controlam:TerritoryAt("G", i)
		local ours = territory ~= "enemy" and territory ~= "contested"
		ours = ours
			and (
				territory ~= "neutral"
				or not i
				or self:ourSide(spotX, spotZ, baseX, baseZ)
				or self.ai.scoutedam:Known(i, KNOWN_AGE)
			)
		if ours and (not commander or self.ai.builderstm:CommanderMay(spotX, spotZ)) then
			kept = kept + 1
			SPOTS[kept] = SPOTS[n]
		end
	end
	Toolbox.ClearTail(SPOTS, kept)
	return kept
end

--the revisore (order 35): x, z is closer to the middle of our base than to the start of every enemy team alive
--(EnemyAM.STARTS); false without a base
function PlacementTM:ourSide(x, z, baseX, baseZ)
	if not baseX then
		return false
	end
	local enemyam = self.ai.enemyam
	local ours = (x - baseX) ^ 2 + (z - baseZ) ^ 2
	for team, START in pairs(enemyam.STARTS or {}) do
		if not enemyam.DEAD[team] and (x - START.x) ^ 2 + (z - START.z) ^ 2 <= ours then
			return false
		end
	end
	return true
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

--pandaro (orders 34, 35): a tower defID of the layer goes at x, z only if no tower of ours of the same type (defID),
--built, under way or that another builder of ours goes to make, is within the range of defID on the layer from there
function PlacementTM:TowerRoom(defID, layer, x, z, builder)
	local reach = self.ai.armygm.DEFS[defID].RANGE[layer] ^ 2
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		if CARD.x and CARD.UNIT.defId == defID and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach then
			return false
		end
	end
	for _, other in ipairs(self.ai.builderstm.LIST) do
		local planned = other ~= builder and other.job == "defence" and not other.buildingID
		if planned and other.defID == defID and (other.x - x) ^ 2 + (other.z - z) ^ 2 <= reach then
			return false
		end
	end
	return true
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
--builder, its key and x, z; nil if none, or if the closest is out of range or, for a tower of the layer, without room
--(TowerRoom): its promise is undone
function PlacementTM:PlaceWithin(role, defID, builder, x, z, range, layer)
	local key, placeX, placeZ = self:PlaceNear(role, defID, builder.id, builder.UNIT, x, z)
	local far = key and (placeX - x) ^ 2 + (placeZ - z) ^ 2 > range * range
	if key and (far or layer and not self:TowerRoom(defID, layer, placeX, placeZ, builder)) then
		self.ai.buildingstm:Release(key, builder.id)
		return nil
	end
	return key, placeX, placeZ
end
