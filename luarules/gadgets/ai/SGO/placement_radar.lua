--where the next radar goes, by what a radar is worth at each place: the middle of the base, an extractor of ours, the
--place of the push. Methods of PlacementTM (placement_tm.lua). Who makes it, and when, is for BuildersTM
--(builders_static.lua) and CommanderTM

local RADAR_KEY = "radar" --the category of ArmyGM of a radar, and its key in the lists of AlliesAM
--the user (order 32): in the neutral territory we do not know a place not in radar nor in sight now and not seen in the
--last KNOWN_AGE frames (ScoutedAM:Known): for the radar of the push (order 43: no more in keepArea)
local KNOWN_AGE = 1800 --@tune 900 3600

--order 58 (pandaro): what a radar at x, z is worth, with d the distance from the closest radar of the alliance
--(RadarDistance) and R the reach of ours: 0 under R, else (2R - d) / R, 1 just out of it and 0 at twice it and over;
--and d
function PlacementTM:radarValue(x, z, reach)
	local distance = self:RadarDistance(x, z)
	if distance < reach or reach <= 0 then
		return 0, distance
	end
	return math.max((2 * reach - distance) / reach, 0), distance
end

--where the next radar goes (order 58): the middle of the base if no radar covers it (base, first: else the value would
--be 0 everywhere); else, of our extractors where the team may work and the point of pushRadar, the one of the highest
--value (radarValue) over 0 (mex, push). The kind, x, z, d and the value; nil if none
function PlacementTM:RadarPlace(defID)
	local buildingstm, tactictm = self.ai.buildingstm, self.ai.tactictm
	local reach = self.ai.armygm.DEFS[defID].radarDistance or 0
	local baseX, baseZ = buildingstm:BaseCentre()
	if baseX then
		local value, distance = self:radarValue(baseX, baseZ, reach)
		if distance >= reach then
			return "base", baseX, baseZ, distance, value
		end
	end
	local bestKind, bestX, bestZ, bestD, best = nil, nil, nil, 0, 0 ---@type string?, number?, number?, number, number
	for k = 1, buildingstm:SpotCount() do
		local x, z = buildingstm:Extractor(k)
		if x and tactictm:MayWork(x, z) then
			local value, distance = self:radarValue(x, z, reach)
			if value > best then
				bestKind, bestX, bestZ, bestD, best = "mex", x, z, distance, value
			end
		end
	end
	local pushX, pushZ = self:pushRadar(defID, reach)
	if pushX then
		local value, distance = self:radarValue(pushX, pushZ, reach)
		if value > best then
			bestKind, bestX, bestZ, bestD, best = "push", pushX, pushZ, distance, value
		end
	end
	if bestKind then
		return bestKind, bestX, bestZ, bestD, best
	end
end

--the radar of the push (order 36, pandaro: a spot stays known because a radar covers it): the next spot not known (free,
--neutral, past our side, not known, where the team may work (order 43), not covered by a radar of the alliance, the
--closest to the middle of the base); the radar
--just behind the line, toward the base by the radius of the radar, on the front point closest to that spot, if from
--there it covers it: its x, z; nil if not
function PlacementTM:pushRadar(defID, reach)
	local buildingstm, tactictm, grid = self.ai.buildingstm, self.ai.tactictm, self.ai.gridgm
	local baseX, baseZ = buildingstm:BaseCentre()
	if not baseX then
		return nil
	end
	local bestX, bestZ, least = nil, nil, math.huge ---@type number?, number?, number
	for k = 1, buildingstm:SpotCount() do
		local x, z = buildingstm:SpotAt(k)
		local i = grid:RawPosToIndex(x, z)
		local distance = (x - baseX) ^ 2 + (z - baseZ) ^ 2
		if
			i
			and distance < least
			and not buildingstm:Extractor(k)
			and self.ai.ecoam:SpotState(buildingstm.SPOTS[k]) == "free"
		then
			local neutral = self.ai.controlam:TerritoryAt("G", i) == "neutral"
			local unknown = not self.ai.scoutedam:Known(i, KNOWN_AGE)
			local away = neutral and unknown and not self:ourSide(x, z, baseX, baseZ)
			if away and tactictm:MayWork(x, z) and not self:radarWithin(x, z, reach) then
				bestX, bestZ, least = x, z, distance
			end
		end
	end
	local frontX, frontZ = nil, nil ---@type number?, number?
	if bestX then
		frontX, frontZ = tactictm:ClosestFront(bestX, bestZ)
	end
	if not frontX then
		return nil
	end
	local back = math.max(math.sqrt((baseX - frontX) ^ 2 + (baseZ - frontZ) ^ 2), 1)
	local apart = self.ai.armygm.DEFS[defID].radius or 0
	local x, z = frontX + (baseX - frontX) * apart / back, frontZ + (baseZ - frontZ) * apart / back
	if (x - bestX) ^ 2 + (z - bestZ) ^ 2 > reach * reach then
		return nil
	end
	return x, z
end

--a radar of the alliance (order 43), built or under way, or one that a builder of ours goes to make, within reach of x, z
function PlacementTM:radarWithin(x, z, reach)
	return self:RadarDistance(x, z) < reach
end

--elmos from x, z to the closest radar of the alliance, built or under way, or one that a builder of ours goes to make;
--huge if none (order 58)
function PlacementTM:RadarDistance(x, z)
	local least, alliesam = math.huge, self.ai.alliesam
	for _, team in ipairs(alliesam.TEAMS) do --of the alliance (order 43)
		for _, CARD in ipairs(alliesam:List(team, RADAR_KEY)) do
			if CARD.x then
				least = math.min(least, (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2)
			end
		end
	end
	for _, other in ipairs(self.ai.builderstm.LIST) do
		if other.job == "radar" and other.x and not other.buildingID then
			least = math.min(least, (other.x - x) ^ 2 + (other.z - z) ^ 2)
		end
	end
	return math.sqrt(least)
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
