--where a builder of BuildersTM builds when its job says what and not where: the spot of an extractor, the place near the
--middle of the base, the tower of the base, the middle of the nano turrets. BuildersTM gives the builder (its BuildersB)
--and makes it build there; PlacementTM chooses and promises the place (BuildingsTM)

local ROAD_CHOICES = 3 --@tune 2 6 the closest spots in a straight line whose path is measured: the closest by road is taken
local LAB_TOWERS = 1 --@tune 1 2 light laser towers in the cell of the lab, if there is room: else in a cell of the role mix
local LAB_KEY = "factory" --the labs in the lists of AlliesAM: their category of ArmyGM
--the user (order 32): no spot in the neutral territory where we do not know: not in radar nor in sight now and not seen
--in the last KNOWN_AGE frames (ScoutedAM:Known): the contested spots and the radar of the push (order 43: no more in
--keepArea)
local KNOWN_AGE = 1800 --@tune 900 3600
--order 43 (pandaro): elmos within which a mobile enemy seen only on the radar (no type) is at a place or on a road
local DOT_REACH = 600 --@tune 300 1200
--order 44 (pandaro): elmos between two towers of different types, the radius of their explosion (TowerRoom)
local TOWER_APART = 130 --@tune 60 260
--order 45 (pandaro): the part of its range between two towers of the same type on the ground (TowerRoom)
local SAME_APART = 0.5 --@tune 0.3 1
PlacementTM.ROAD_CHOICES = ROAD_CHOICES --for the help of BuildersTM, that measures the road the same way
PlacementTM.KNOWN_AGE = KNOWN_AGE --for the radar of the push (BuildersTM:pushRadar)

function PlacementTM:initSpots() --tables used again by every call
	self.SPOT_LIST = {} ---@type integer[] the spots that BuildingsTM gives
	self.EMPTY_LIST = {} ---@type integer[] the empty spots of Mex2 (order 58)
	self.SPOT_DISTANCE = {} ---@type number[] the distance of the spots of SPOT_LIST in Mex2, by their place there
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
--and safe as before: free for EcoAM and with no threat for it (BuildingsTM:Spots: no enemy extractor, no building of
--another team), and with a road without threat (safeSpot). Else no extractor: the builder does something else. Order 87
--(pandaro): the commander only before the middle (BuildingsTM:FootPart under 0.5)
function PlacementTM:nextMex(builder, defID)
	local buildingstm, SPOTS = self.ai.buildingstm, self.SPOT_LIST
	local x, _, z = Spring.GetUnitPosition(builder.id)
	local k = x and buildingstm:ClosestSpot(builder.UNIT, x, z, builder.isCommander and 0.5 or nil)
	local free = false
	for n = 1, k and buildingstm:Spots(builder.UNIT, x, z, SPOTS) or 0 do
		free = free or SPOTS[n] == k
	end
	if not free or not self:safeSpot(builder, x, z, k) then
		return nil
	end
	return buildingstm:TakeSpot(k, defID, builder.id)
end

--the spot for the advanced extractor defID of the builder at x, z (order 58, pandaro: the closest, no precedence): on an
--extractor of ours (BuildingsTM:Upgrades), or empty by the rules of the expander of level 1 (nextMex: free and safe,
--BuildingsTM:Spots; where the team may work, keepArea; behind the line, behindLine), in one list by their distance; the
--closest by road of the closest ones in a straight line. Promised to it: its key and x, z, and true if empty; nil if none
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
--(BuildingsTM:Spots from the middle of the base), kept by keepArea, behind the line (BuildingsTM:Passed, order 53; any
--without a line); in SAFE_LIST, how many. Once a frame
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

--the spots of SPOTS behind the line (BuildingsTM:Passed; all without a line), kept in order; how many (order 53)
function PlacementTM:behindLine(SPOTS, count)
	local buildingstm, kept = self.ai.buildingstm, 0
	for n = 1, count do
		local x, z = buildingstm:SpotAt(SPOTS[n])
		if buildingstm:Passed(x, z) ~= false or buildingstm:BoldReach(x, z) then
			kept = kept + 1
			SPOTS[kept] = SPOTS[n]
		end
	end
	Toolbox.ClearTail(SPOTS, kept)
	return kept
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
--(or there is none: the order goes as before); nil when every road crosses a threat, and the threat of the last road
--(roadThreat: static, an enemy tower, or mobile; order 50)
function PlacementTM:SafeRoad(UNIT, x, z, toX, toZ)
	local pathgm, ROAD = self.ai.pathgm, self.SAFE_ROAD
	local count = pathgm:Path(UNIT.mtype, self.ai.allyId, x, z, toX, toZ, ROAD, nil, true)
	local first = count > 0 and self:roadThreat(UNIT, x, z, count)
	if not first then
		return 0
	end
	count = pathgm:Path(UNIT.mtype, self.ai.allyId, x, z, toX, toZ, ROAD, self.ai.threatam:RoadCosts(UNIT), true)
	local threat = count > 0 and self:roadThreat(UNIT, x, z, count)
	if count > 0 and not threat then
		return count
	end
	return nil, threat or first
end

--a cell with threat for UNIT on the count turns of SAFE_ROAD from x, z, but the cell of x, z: looked at every half cell.
--Order 43: a cell with only mobile threat does not count if our army outweighs the enemies (Outweighs), asked once.
--Order 50: static at the first cell with the threat of an enemy tower, else mobile if a cell has the other, else false
function PlacementTM:roadThreat(UNIT, x, z, count)
	local grid, threatam, ROAD = self.ai.gridgm, self.ai.threatam, self.SAFE_ROAD
	local start, step = grid:RawPosToIndex(x, z), grid.gridSizeHalf
	local toX, toZ = ROAD[2 * count - 1], ROAD[2 * count]
	local weighed, found = nil, false ---@type boolean?, string|false
	local lastX, lastZ = x, z
	for k = 1, count do
		local pointX = ROAD[2 * k - 1] --[[@as number]]
		local pointZ = ROAD[2 * k] --[[@as number]]
		local steps = math.max(1, math.ceil(Toolbox.Distance(pointX, pointZ, lastX, lastZ) / step))
		for s = 1, steps do
			local i = grid:RawPosToIndex(lastX + (pointX - lastX) * s / steps, lastZ + (pointZ - lastZ) * s / steps)
			local static, mobile = 0, 0
			if i and i ~= start then
				static, mobile = threatam:ThreatParts(UNIT, i)
			end
			if static > 0 then
				return "static"
			elseif mobile > 0 then
				if weighed == nil then
					weighed = self:Outweighs(UNIT, x, z, toX, toZ)
				end
				found = not weighed and "mobile" or found
			end
		end
		lastX, lastZ = pointX, pointZ
	end
	return found
end

local function toSegment(px, pz, ax, az, bx, bz) --the distance squared from p to the segment a - b
	local dx, dz = bx - ax, bz - az
	local length = dx * dx + dz * dz
	local s = length > 0 and math.max(0, math.min(1, ((px - ax) * dx + (pz - az) * dz) / length)) or 0
	return (px - ax - s * dx) ^ 2 + (pz - az - s * dz) ^ 2
end

--order 43 (pandaro): the enemy at a place is weighed against our units that arrive there first. A builder of type UNIT
--at x, z going to toX, toZ: the metal of the mobile enemies (EnemyAM) whose range on the ground (DOT_REACH for a dot of
--the radar) reaches the place or the straight road to it, against the metal of the army of the ground of the team
--(finished, mobile, armed on the ground, not builders) that arrives at the place, in a straight line at its speed, before
--the builder. True if ours is more
function PlacementTM:Outweighs(UNIT, x, z, toX, toZ)
	local enemyam, enemy = self.ai.enemyam, 0
	for _, ENEMY in ipairs(enemyam.LIST) do
		local reach = ENEMY.UNIT and ENEMY.UNIT.RANGE.G or DOT_REACH
		if ENEMY.x and reach > 0 and toSegment(ENEMY.x, ENEMY.z, x, z, toX, toZ) <= reach * reach then
			enemy = enemy + (ENEMY.UNIT and ENEMY.UNIT.metalCost or enemyam:DotMetal(ENEMY))
		end
	end
	if enemy <= 0 then
		return true
	end
	local time, ours = Toolbox.Distance(x, z, toX, toZ) / math.max(UNIT.speed or 0, 1), 0
	for _, CARD in ipairs(self.ai.alliesam.ALL) do
		local ARMY = CARD.UNIT
		if CARD.team == self.teamId and CARD.finished and not ARMY.isImmobile and not ARMY.isBuilder then
			local unitX, _, unitZ = nil, nil, nil
			if ARMY.RANGE.G > 0 and ARMY.mtype ~= "air" and (ARMY.speed or 0) > 0 then
				unitX, _, unitZ = Spring.GetUnitPosition(CARD.id)
			end
			if unitX and Toolbox.Distance(unitX, unitZ, toX, toZ) / ARMY.speed < time then
				ours = ours + ARMY.metalCost
			end
		end
	end
	return ours > enemy
end

--of the first count spots of the list, in order, the ones where the team may work (BuildingsTM:MayWork, order 43: the
--territory, known and ourSide are not asked any more)
function PlacementTM:keepArea(SPOTS, count)
	local buildingstm, kept = self.ai.buildingstm, 0 ---@type table, integer
	for n = 1, count do
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
		if buildingstm:MexMayWork(spotX, spotZ) then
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

--the light laser tower of the base: in the cell of the lab if there is room, else in a cell of the role mix; on the
--free place closest to the middle of the buildings of the base, promised to the builder: its key, the tower and x, z; nil
--if none
function PlacementTM:BaseTower(builder)
	local defID = self.ai.builderstm.DEFS.llt
	local x, z = self.ai.buildingstm:BaseCentre()
	if not x then
		return nil
	end
	local key, placeX, placeZ = self:PlaceInLab(defID, builder.id, x, z, LAB_TOWERS)
	if not key then
		key, placeX, placeZ = self:NearBase("mix", defID, builder)
	end
	return key, defID, placeX, placeZ
end

--pandaro (orders 34, 35, 44, 45): a tower defID of the layer goes at x, z only if no tower of ours, built, under way or
--that another builder of ours (not builderID) goes to make, is within the range of defID on the layer from there if of
--the same type (SAME_APART of it on the ground G), within TOWER_APART if of another type
function PlacementTM:TowerRoom(defID, layer, x, z, builderID)
	local range = (self.ai.armygm.DEFS[defID].RANGE[layer] * (layer == "G" and SAME_APART or 1)) ^ 2
	local apart = TOWER_APART ^ 2
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		local reach = CARD.UNIT.defId == defID and range or apart
		if CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach then
			return false
		end
	end
	for _, other in ipairs(self.ai.builderstm.LIST) do
		local planned = other.id ~= builderID and other.job == "defence" and not other.buildingID
		local reach = other.defID == defID and range or apart
		if planned and other.x and (other.x - x) ^ 2 + (other.z - z) ^ 2 <= reach then
			return false
		end
	end
	return true
end

--the place near which the nano turrets go: a lab of ours finished of the highest level (order 58), of two of a level the
--first in the list of AlliesAM; else the first under way; and true. Else the middle of the base (BuildingsTM:BaseCentre)
--and false; nil if none
function PlacementTM:NanoCentre()
	local x, z, best = nil, nil, 0 ---@type number?, number?, number
	local underX, underZ = nil, nil ---@type number?, number?
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, LAB_KEY)) do
		local level = CARD.UNIT and CARD.UNIT.techLevel or 1
		if CARD.x and CARD.finished and level > best then
			x, z, best = CARD.x, CARD.z, level
		elseif CARD.x and not underX then
			underX, underZ = CARD.x, CARD.z
		end
	end
	if x then
		return x, z, true
	elseif not underX then
		local baseX, baseZ = self.ai.buildingstm:BaseCentre()
		return baseX, baseZ, false
	end
	return underX, underZ, true
end

--a place for the tower defID in a cell of the role, the free one closest to x, z with room for a tower of the layer
--(TowerRoom, if layer is given), within range of x, z: promised to the builder, its key and x, z; nil if none, or if it
--is out of range: its promise is undone
function PlacementTM:PlaceWithin(role, defID, builder, x, z, range, layer)
	local key, placeX, placeZ = self:PlaceNear(role, defID, builder.id, builder.UNIT, x, z, layer)
	if key and (placeX - x) ^ 2 + (placeZ - z) ^ 2 > range * range then
		self.ai.buildingstm:Release(key, builder.id)
		return nil
	end
	return key, placeX, placeZ
end
