shard_include("toolbox")

--is a place safe for a builder (order 95, pandaro: one answer for an extractor, a geothermal, a tower, a radar), methods
--of ControlAM, on the balance of control_quota.lua, for a builder that flies the one of who fires in the air
--(AirSwitch.Flies): no tower of the enemy known covers the place nor the road to it
--(order 43), and the units and the towers of the alliance that may fire there are worth SAFE_ENTER times the enemies
--that may, the ones remembered too (EnemyAM.MEMORY: who goes there would find them); for the commander its own Strength
--in place of ours. The type of the builder, its unit ID and where it is are given by who asks. For many places at once the
--cells that it reaches in safety, by one search (SafeCells). And if it holds where it
--is (StayRatio): who asks says under what it flees; if an enemy tower covers the base of a team (LookHome); and the
--threat on what is ours (BaseThreat). And what the alliance lost on the road that SafeRoad has just found (RoadLost)

local SAFE_ENTER = 1.2 --@tune 1 1.5 ours over the enemy from which a builder goes there; over 1, where it is lost
ControlAM.SAFE_ENTER = SAFE_ENTER
local COMMANDER_PART = 2 / 3 --pandaro: the part of its metal that a commander with its health full is worth (Strength)

local spGetUnitHealth = Spring.GetUnitHealth

function ControlAM:initSafe()
	self.ROAD = {} ---@type number[] the turns of the last road of SafeRoad: x, z in a row
	self.CELL_FOES = {} ---@type table<integer, number> cell -> the metal of the enemies at its centre (cellUnsafe)
	self.CELL_OURS = {} ---@type table<integer, number> cell -> and of ours
	self.UNSAFE_FRAME = {} ---@type table<integer, integer> cell -> the frame it was asked
	self.SHUT = nil ---@type table? a dense layer: 1 in a cell that SafeCells does not enter
	self.SAFE_FROM = {} ---@type integer[] the cell where the search of SafeCells starts
	self.CROSSED = {} ---@type table<integer, integer?> cell -> the last look of RoadLost that crossed it
	self.looked = 0 ---@type integer how many looks so far
	--of the last RoadLost: the metal lost on the cells, the most of a cell and which (-1 none), how many cells, elmos
	self.LOSSES = { lost = 0, worst = 0, worstCell = -1, cells = 0, length = 0 } ---@type table
	self.HOME_FIRED = {} ---@type table<integer, boolean> team of SGO -> LookHome, as it was last looked at
end

--what the commander unitID is worth against the enemies near it (order 116, pandaro): COMMANDER_PART of its metal by its
--health; nil for another builder, that counts who is around it
function ControlAM:Strength(UNIT, unitID)
	if UNIT.category ~= "commander" or not unitID then
		return nil
	end
	local health, most = spGetUnitHealth(unitID)
	return health and most > 0 and UNIT.metalCost * COMMANDER_PART * health / most or 0
end

--looks if an enemy tower known covers the middle of the base of the team, for UNIT, the type of the builder of its faction
--(nil: none yet, no). For StayRatio, till the next look: BuildersTM asks it at its turn, before who flees (flee)
function ControlAM:LookHome(teamId, UNIT)
	local x, z = self.ai.alliesam:Base(teamId)
	self.HOME_FIRED[teamId] = x ~= nil and UNIT ~= nil and self.ai.enemyam:TowersAt(x, z, UNIT) > 0
end

--ours over the enemies seen that may fire soon at the builder unitID of type UNIT of teamId at x, z (RatioAt), nil with
--none: what makes it flee there, and stay in flight; ours and theirs too. Of the commander only its Strength counts. The
--enemy towers only in a cell that they cover, as for its road (SafeRoad passes close to them), and not while one covers the middle of
--the base of teamId too (LookHome): no shelter from it
function ControlAM:StayRatio(UNIT, x, z, teamId, unitID)
	local covered = not self.HOME_FIRED[teamId] and self.ai.enemyam:TowersAt(x, z, UNIT) > 0
	local which, strength = covered and "seen" or "mobile", self:Strength(UNIT, unitID)
	return self:RatioAt(x, z, which, nil, strength, AirSwitch.Flies(UNIT))
end

--the builder unitID of type UNIT (nil: any one of it) may work at x, z: true; else false and what is in the way: tower,
--mobile, road (out of the map). The range of the enemies is longer by its build distance: it may stand so far from x, z
function ControlAM:SafeAt(UNIT, x, z, unitID)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return false, "road"
	end
	if self.ai.enemyam:ThreatParts(UNIT, i) > 0 then
		return false, "tower"
	end
	local margin, strength, air = UNIT.buildDistance or 0, self:Strength(UNIT, unitID), AirSwitch.Flies(UNIT)
	local ratio = self:RatioAt(x, z, nil, margin, strength, air)
	if not ratio or ratio >= SAFE_ENTER then
		return true
	end
	ratio = self:RatioAt(x, z, "moving", margin, strength, air)
	return false, ratio and ratio < SAFE_ENTER and "mobile" or "tower"
end

--the same for the builder unitID of type UNIT that goes there from where it is: the place, then the road
function ControlAM:SafeTo(UNIT, unitID, x, z)
	local unitX, _, unitZ = Spring.GetUnitPosition(unitID)
	if not unitX then
		return false, "road"
	end
	local safe, why = self:SafeAt(UNIT, x, z, unitID)
	if safe and self:SafeRoad(UNIT, unitX, unitZ, x, z, unitID) == nil then
		return false, "road"
	end
	return safe, why
end

--the cells that the builder unitID of type UNIT reaches from x, z with no threat on the way (as roadThreat: no enemy tower
--that covers them, not lost to the mobile enemies), in OUT, the closest by road first: how many. One search for all of
--them; a cell is looked at with SafeAt before a building is made there
function ControlAM:SafeCells(UNIT, unitID, x, z, OUT)
	local grid, enemyam, pathgm = self.ai.gridgm, self.ai.enemyam, self.ai.pathgm
	local GROUND, start = self:groundOf(UNIT.mtype), grid:RawPosToIndex(x, z) ---@type table?, integer?
	if start and GROUND then
		start = self:NearNetwork(GROUND, start)
	elseif UNIT.mtype ~= "air" then
		start = nil
	end
	local count = 0
	if start then
		local SHUT, COSTS = self.SHUT or grid:NewDense(0), enemyam:RoadCosts(UNIT)
		local strength, air = self:Strength(UNIT, unitID), AirSwitch.Flies(UNIT)
		self.SHUT = SHUT
		for i = 1, SHUT.size do
			local threat = i ~= start and COSTS:Get(i) > 0
			threat = threat and (enemyam:ThreatParts(UNIT, i) > 0 or self:cellUnsafe(i, strength, air))
			SHUT:Set(i, threat and 1 or 0)
		end
		self.SAFE_FROM[1] = start
		count = pathgm:Dijkstra(GROUND and GROUND.LINKS or grid.NEIGHBOURS, self.SAFE_FROM, nil, SHUT)
		for k = 1, count do
			OUT[k] = pathgm.ORDER[k]
		end
	end
	Toolbox.ClearTail(OUT, count)
	return count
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

--the road of the builder unitID of type UNIT from x, z to toX, toZ: what is on the cells it crosses, but the cell where it
--stands (it leaves it anyway). With threat on the shortest road, the road where a step into a cell with threat costs
--more (EnemyAM:RoadCosts), if that one crosses none. In ROAD x and z of its turns (PathGM, turnsOnly), the last at
--toX, toZ: how many; 0 when the shortest road crosses no threat (or there is none: the order goes as before); nil when
--that second road crosses a threat too (it is the cheapest by those costs: a longer one with no threat may be there),
--and the threat of the last road (roadThreat: static, an enemy tower, or mobile; order 50), and how many turns it has:
--the road with the least threat, for one that flees (BuildersB:order)
function ControlAM:SafeRoad(UNIT, x, z, toX, toZ, unitID)
	local pathgm, ROAD, LAB_LIST = self.ai.pathgm, self.ROAD, self.ai.alliesam.LAB_LIST
	local strength = self:Strength(UNIT, unitID)
	local count = pathgm:Path(UNIT.mtype, LAB_LIST, x, z, toX, toZ, ROAD, nil, true)
	local first = count > 0 and self:roadThreat(UNIT, x, z, count, strength)
	if not first then
		return 0
	end
	local COSTS = UNIT.mtype ~= "air" and self.ai.enemyam:RoadCosts(UNIT) or nil --the air goes straight, whatever it costs
	count = pathgm:Path(UNIT.mtype, LAB_LIST, x, z, toX, toZ, ROAD, COSTS, true)
	local threat = count > 0 and self:roadThreat(UNIT, x, z, count, strength)
	if count > 0 and not threat then
		return count
	end
	return nil, threat or first, count
end

--a cell with threat for UNIT on the count turns of ROAD from x, z, but the cell of x, z: looked at every half cell.
--Order 50: static at the first cell that an enemy tower covers, else mobile if one is lost to the mobile enemies
--(cellUnsafe; strength, of the commander), else false. The towers only by the cells they
--cover: the second road passes close to them
function ControlAM:roadThreat(UNIT, x, z, count, strength)
	local grid, enemyam, ROAD = self.ai.gridgm, self.ai.enemyam, self.ROAD
	local start, step = grid:RawPosToIndex(x, z), grid.gridSizeHalf
	local found, air = false, AirSwitch.Flies(UNIT) ---@type string|false, boolean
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
				elseif not found and self:cellUnsafe(i, strength, air) then
					found = "mobile"
				end
			end
		end
		lastX, lastZ = pointX, pointZ
	end
	return found
end

--the metal that the alliance lost lately (DamageAM:LostAt: it fades) on the cells of a road from x, z to toX, toZ, by the
--first count turns of ROAD, the last one toX, toZ (0: the straight line),
--through freeX, freeZ first if given: each cell once, the ones of the two ends too. In LOSSES, used again by every call
function ControlAM:RoadLost(x, z, toX, toZ, count, freeX, freeZ)
	local LOSSES, ROAD = self.LOSSES, self.ROAD
	LOSSES.lost, LOSSES.worst, LOSSES.worstCell, LOSSES.cells, LOSSES.length = 0, 0, -1, 0, 0
	self.looked = self.looked + 1
	if freeX then
		self:lostAlong(x, z, freeX, freeZ)
		x, z = freeX, freeZ
	end
	for k = 1, count - 1 do
		self:lostAlong(x, z, ROAD[2 * k - 1], ROAD[2 * k])
		x, z = ROAD[2 * k - 1], ROAD[2 * k]
	end
	self:lostAlong(x, z, toX, toZ)
	return LOSSES
end

function ControlAM:lostAlong(x, z, toX, toZ) --a straight part of the road of RoadLost, looked at every half cell as roadThreat
	local grid, damageam, LOSSES = self.ai.gridgm, self.ai.damageam, self.LOSSES
	local length = Toolbox.Distance(x, z, toX, toZ)
	LOSSES.length = LOSSES.length + length
	local steps = math.max(1, math.ceil(length / grid.gridSizeHalf))
	for s = 0, steps do
		local i = grid:RawPosToIndex(x + (toX - x) * s / steps, z + (toZ - z) * s / steps)
		if i and self.CROSSED[i] ~= self.looked then
			self.CROSSED[i] = self.looked
			local lost = damageam:LostAt(i)
			LOSSES.cells, LOSSES.lost = LOSSES.cells + 1, LOSSES.lost + lost
			if lost > LOSSES.worst then
				LOSSES.worst, LOSSES.worstCell = lost, i
			end
		end
	end
end

--ours, or the strength of the commander, are under SAFE_ENTER times the mobile enemies, the ones remembered too, at the
--centre of the cell i, where they are now (MetalAt: the second road passes close to them too); both sides counted once a
--frame, whoever asks. air: for one that flies (balance)
function ControlAM:cellUnsafe(i, strength, air)
	local frame, k = self.game:Frame(), air and -i or i --what is for one that flies is kept at the index below zero
	if self.UNSAFE_FRAME[k] ~= frame then
		local POS = self.ai.gridgm.CELLS[i].POS
		self.CELL_FOES[k], self.CELL_OURS[k] = self:MetalAt(POS.x, POS.z, "moving", air)
		self.UNSAFE_FRAME[k] = frame
	end
	local foes = self.CELL_FOES[k]
	return foes > 0 and (strength or self.CELL_OURS[k]) < SAFE_ENTER * foes
end
