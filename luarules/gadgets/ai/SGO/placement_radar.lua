--where the next radar goes: the middle of the base, an extractor of ours, the place of the push. Methods of PlacementTM (placement_tm.lua). Who makes it, and when, is for BuildersTM
--(builders_static.lua) and CommanderTM

--the user (order 32): in the neutral territory we do not know a place not in radar nor in sight now and not seen in the
--last KNOWN_AGE frames (ScoutedAM:Known): for the radar of the push (order 43: no more in keepArea)
local KNOWN_AGE = 1800 --@tune 900 3600

--a radar of type defID may go at x, z: how far the closest radar of the alliance is (AlliesAM:RadarDistance), if at half
--its reach or more (block 2, pandaro: no radar closer than that to another), else nil
function PlacementTM:RadarGap(defID, x, z)
	local reach = self.ai.armygm.DEFS[defID].radarDistance or 0
	local distance = self.ai.alliesam:RadarDistance(self.ai.id, x, z)
	return reach > 0 and distance >= reach / 2 and distance or nil
end

--where the next radar goes (order 58): the middle of the base if no radar covers it (base); else, of our extractors where
--the team may work and the point of pushRadar (mex, push), those far enough from every radar (RadarGap), the farthest
--from them. The kind, x, z and how far the closest radar is; nil if none
function PlacementTM:RadarPlace(defID)
	local buildingstm, tactictm = self.ai.buildingstm, self.ai.tactictm
	local reach = self.ai.armygm.DEFS[defID].radarDistance or 0
	local baseX, baseZ = buildingstm:BaseCentre()
	local base = baseX and self:RadarGap(defID, baseX, baseZ)
	if base and base >= reach then
		return "base", baseX, baseZ, base
	end
	local kind, bestX, bestZ, most = nil, nil, nil, 0 ---@type string?, number?, number?, number
	for k = 1, buildingstm:SpotCount() do
		local x, z = buildingstm:Extractor(k)
		local distance = x and tactictm:MayWork(x, z) and self:RadarGap(defID, x, z)
		if distance and distance > most then
			kind, bestX, bestZ, most = "mex", x, z, distance
		end
	end
	local pushX, pushZ = self:pushRadar(defID, reach)
	local distance = pushX and self:RadarGap(defID, pushX, pushZ)
	if distance and distance > most then
		kind, bestX, bestZ, most = "push", pushX, pushZ, distance
	end
	if kind then
		return kind, bestX, bestZ, most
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
	return self.ai.alliesam:RadarDistance(self.ai.id, x, z) < reach
end

--the revisore (order 35): x, z is closer to the middle of our base than to the start of every enemy team alive
--(EnemyAM:ClosestStart); false without a base
function PlacementTM:ourSide(x, z, baseX, baseZ)
	if not baseX then
		return false
	end
	local _, _, least = self.ai.enemyam:ClosestStart(x, z)
	return not least or least > Toolbox.DistanceSquared(x, z, baseX, baseZ)
end
