shard_include("toolbox")

--is a place safe for a builder (order 95, pandaro: one answer for an extractor, a geothermal, a tower, a radar), methods
--of ControlAM, on the balance of control_quota.lua: no tower of the enemy known covers the place nor the road to it
--(order 43), and the units and the towers of the alliance that may fire there are worth SAFE_ENTER times the enemies
--that may, the ones remembered too (EnemyAM.MEMORY: who goes there would find them). The type of the builder and where
--it is are given by who asks. And if it holds where it is (StayRatio): who asks says under what it flees; and the
--threat on what is ours (BaseThreat)

local SAFE_ENTER = 1.2 --@tune 1 1.5 ours over the enemy from which a builder goes there; over 1, where it is lost
ControlAM.SAFE_ENTER = SAFE_ENTER

function ControlAM:initSafe()
	self.ROAD = {} ---@type number[] the turns of the last road of SafeRoad: x, z in a row
	self.UNSAFE = {} ---@type table<integer, boolean> cell -> the enemies outweigh us at its centre (cellUnsafe)
	self.UNSAFE_FRAME = {} ---@type table<integer, integer> cell -> the frame it was asked
end

--what a builder of type UNIT is worth in a fight, with the part health of its health: the metal of a commander, else 0
function ControlAM.OwnMetal(UNIT, health)
	return UNIT.category == "commander" and (UNIT.metalCost or 0) * health or 0
end

--ours over the enemies seen that may fire soon at a builder of type UNIT at x, z (RatioAt), nil with none: what makes it
--flee there, and stay in flight. A commander counts itself, with the part health of its health (OwnMetal). The enemy
--towers only in a cell that they cover, as for its road (SafeRoad passes close to them), and not with homeFired, when
--one covers the middle of the base of who asks too: no shelter from it
function ControlAM:StayRatio(UNIT, x, z, health, homeFired)
	local covered = not homeFired and self.ai.enemyam:TowersAt(x, z, UNIT) > 0
	return self:RatioAt(x, z, covered and "seen" or "mobile", nil, ControlAM.OwnMetal(UNIT, health))
end

--a builder of type UNIT may work at x, z: true; else false and what is in the way: tower, mobile, road (out of the
--map). The range of the enemies is longer by its build distance: it may stand so far from x, z.
--A commander fights: its own metal counts with ours there (order 95), as when it flees (StayRatio)
function ControlAM:SafeAt(UNIT, x, z)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return false, "road"
	end
	if self.ai.enemyam:ThreatParts(UNIT, i) > 0 then
		return false, "tower"
	end
	local margin, own = UNIT.buildDistance or 0, ControlAM.OwnMetal(UNIT, 1)
	local ratio = self:RatioAt(x, z, nil, margin, own)
	if not ratio or ratio >= SAFE_ENTER then
		return true
	end
	ratio = self:RatioAt(x, z, "moving", margin, own)
	return false, ratio and ratio < SAFE_ENTER and "mobile" or "tower"
end

--the same for the builder unitID of type UNIT that goes there from where it is: the place, then the road
function ControlAM:SafeTo(UNIT, unitID, x, z)
	local unitX, _, unitZ = Spring.GetUnitPosition(unitID)
	if not unitX then
		return false, "road"
	end
	local safe, why = self:SafeAt(UNIT, x, z)
	if safe and self:SafeRoad(UNIT, unitX, unitZ, x, z) == nil then
		return false, "road"
	end
	return safe, why
end

--the most threat on a point of the alliance or contested (Points), or on x, z, the middle of the base of who asks, for a
--builder of type UNIT; without UNIT or x, or out of the map, only the points
function ControlAM:BaseThreat(UNIT, x, z)
	local most = 0 ---@type number
	for _, POINT in ipairs(self:Points()) do
		if (POINT.territory == "ours" or POINT.territory == "contested") and POINT.threat > most then
			most = POINT.threat
		end
	end
	local i = x and self.ai.gridgm:RawPosToIndex(x, z)
	if UNIT and i then
		most = math.max(most, self.ai.enemyam:ThreatFor(UNIT, i))
	end
	return most
end

-- the road of a builder (P7, order 31)

--the road of a builder of type UNIT from x, z to toX, toZ: what is on the cells it crosses, but the cell where it
--stands (it leaves it anyway). With threat on the shortest road, the road where a step into a cell with threat costs
--more (EnemyAM:RoadCosts), if that one crosses none. In ROAD x and z of its turns (PathGM, turnsOnly), the last at
--toX, toZ: how many; 0 when the shortest road crosses no threat (or there is none: the order goes as before); nil when
--that second road crosses a threat too (it is the cheapest by those costs: a longer one with no threat may be there),
--and the threat of the last road (roadThreat: static, an enemy tower, or mobile; order 50), and how many turns it has:
--the road with the least threat, for one that flees (BuildersB:order)
function ControlAM:SafeRoad(UNIT, x, z, toX, toZ)
	local pathgm, ROAD, LAB_LIST = self.ai.pathgm, self.ROAD, self.ai.alliesam.LAB_LIST
	local count = pathgm:Path(UNIT.mtype, LAB_LIST, x, z, toX, toZ, ROAD, nil, true)
	local first = count > 0 and self:roadThreat(UNIT, x, z, count)
	if not first then
		return 0
	end
	count = pathgm:Path(UNIT.mtype, LAB_LIST, x, z, toX, toZ, ROAD, self.ai.enemyam:RoadCosts(UNIT), true)
	local threat = count > 0 and self:roadThreat(UNIT, x, z, count)
	if count > 0 and not threat then
		return count
	end
	return nil, threat or first, count
end

--a cell with threat for UNIT on the count turns of ROAD from x, z, but the cell of x, z: looked at every half cell.
--Order 50: static at the first cell that an enemy tower covers, else mobile if one is lost to the mobile enemies
--(cellUnsafe), else false. The towers only by the cells they cover: the second road passes close to them
function ControlAM:roadThreat(UNIT, x, z, count)
	local grid, enemyam, ROAD = self.ai.gridgm, self.ai.enemyam, self.ROAD
	local start, step = grid:RawPosToIndex(x, z), grid.gridSizeHalf
	local found = false ---@type string|false
	local lastX, lastZ = x, z
	for k = 1, count do
		local pointX = ROAD[2 * k - 1] --[[@as number]]
		local pointZ = ROAD[2 * k] --[[@as number]]
		local steps = math.max(1, math.ceil(Toolbox.Distance(pointX, pointZ, lastX, lastZ) / step))
		for s = 1, steps do
			local i = grid:RawPosToIndex(lastX + (pointX - lastX) * s / steps, lastZ + (pointZ - lastZ) * s / steps)
			if i and i ~= start then
				if enemyam:ThreatParts(UNIT, i) > 0 then
					return "static"
				elseif not found and self:cellUnsafe(i) then
					found = "mobile"
				end
			end
		end
		lastX, lastZ = pointX, pointZ
	end
	return found
end

--ours are under SAFE_ENTER times the mobile enemies, the ones remembered too, at the centre of the cell i, where they are
--now (MetalAt: the second road passes close to them too); worked out once a frame
function ControlAM:cellUnsafe(i)
	local frame = self.game:Frame()
	if self.UNSAFE_FRAME[i] ~= frame then
		local POS = self.ai.gridgm.CELLS[i].POS
		local foes, ours = self:MetalAt(POS.x, POS.z, "moving")
		self.UNSAFE_FRAME[i], self.UNSAFE[i] = frame, foes > 0 and ours < SAFE_ENTER * foes
	end
	return self.UNSAFE[i]
end
