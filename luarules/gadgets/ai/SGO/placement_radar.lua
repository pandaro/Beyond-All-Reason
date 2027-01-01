--where the next radar goes: the middle of the base, an extractor or a tower of ours, the place of the push. Methods of PlacementTM (placement_tm.lua). Who makes it, and when, is for BuildersTM
--(builders_static.lua) and CommanderTM

--order 153 (pandaro; half before): the part of its reach that a radar keeps from every other one of the alliance
local RADAR_GAP = 2 / 3 --@tune 0.5 1

local function fartherFirst(A, B) --of the places of RadarPlaces; of two as far (all, with no radar) the first found
	if A.distance ~= B.distance then
		return A.distance > B.distance
	end
	return A.n < B.n
end

--a radar of type defID may go at x, z: how far the closest radar of the alliance is (AlliesAM:RadarDistance), if at
--RADAR_GAP of its reach or more (block 2, pandaro: no radar closer than that to another), else nil
function PlacementTM:RadarGap(defID, x, z)
	local reach = self.ai.armygm.DEFS[defID].radarDistance or 0
	local distance = self.ai.alliesam:RadarDistance(x, z)
	return reach > 0 and distance >= reach * RADAR_GAP and distance or nil
end

--where the next radar may go (order 58), in order, for who asks to take the first that it can: the middle of the base if
--no radar covers it (base); then, of our extractors and our towers of the ground (block 2, pandaro: «on our tower»; the line is made of these two), finished (an extractor under way has its
--builder there, that makes the radar once it is done: BuildersTM:expanderRadar), where the team may work, and the point of pushRadar (mex, tower, push), those
--far enough from every radar (RadarGap), the farthest from them first. If it is safe there, and if there is a free
--place, is asked by who takes it (BuildersTM:tryOutpost)
---@return table[] of { kind, x, z, distance, n }, distance to the closest radar
function PlacementTM:RadarPlaces(defID)
	local buildingstm, tactictm = self.ai.buildingstm, self.ai.tactictm
	local reach = self.ai.armygm.DEFS[defID].radarDistance or 0
	local PLACES = {} ---@type table[] a few, and only when a radar is asked
	local function add(kind, x, z)
		local distance = self:RadarGap(defID, x, z)
		if distance then
			PLACES[#PLACES + 1] = { kind = kind, x = x, z = z, distance = distance, n = #PLACES }
		end
	end
	for k = 1, buildingstm:SpotCount() do
		local x, z, finished = buildingstm:Extractor(k)
		if finished and tactictm:MayWork(x, z) then
			add("mex", x, z)
		end
	end
	for _, CARD in ipairs(self.ai.alliesam:List(self.ai.id, "turret")) do
		if CARD.finished and CARD.x and Toolbox.GuardRange(CARD.UNIT) > 0 and tactictm:MayWork(CARD.x, CARD.z) then
			add("tower", CARD.x, CARD.z)
		end
	end
	local pushX, pushZ = self:pushRadar(defID, reach)
	if pushX then
		add("push", pushX, pushZ)
	end
	table.sort(PLACES, fartherFirst)
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	local base = baseX and self:RadarGap(defID, baseX, baseZ)
	if base and base >= reach then
		table.insert(PLACES, 1, { kind = "base", x = baseX, z = baseZ, distance = base, n = 0 })
	end
	return PLACES
end

--the radar of the push (order 36, pandaro: a spot stays known because a radar covers it): the next spot not known (free,
--neutral, past our side, not in our sight nor on our radar now (ScoutedAM:Known), where the team may work (order 43),
--not covered by a radar of the alliance, the closest to the middle of the base); the radar just behind the line, toward the base by the radius of the radar, on the front point closest to that spot, if from
--there it covers it: its x, z; nil if not
function PlacementTM:pushRadar(defID, reach)
	local buildingstm, tactictm, grid = self.ai.buildingstm, self.ai.tactictm, self.ai.gridgm
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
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
			local unknown = not self.ai.scoutedam:Known(i)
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

--a radar of the alliance (order 43), built or under way, or one that a builder of it goes to make, within reach of x, z
function PlacementTM:radarWithin(x, z, reach)
	return self.ai.alliesam:RadarDistance(x, z) < reach
end

--the reviewer (order 35): x, z is closer to the middle of our base than to the base of every enemy team alive
--(EnemyAM:ClosestBase); false without a base
function PlacementTM:ourSide(x, z, baseX, baseZ)
	if not baseX then
		return false
	end
	local _, _, least = self.ai.enemyam:ClosestBase(x, z)
	return not least or least > Toolbox.DistanceSquared(x, z, baseX, baseZ)
end
