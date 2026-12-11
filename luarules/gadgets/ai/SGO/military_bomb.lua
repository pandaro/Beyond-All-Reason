--the mission bomb of MilitaryTM (T81, 10 December 2026). Only the bombers (military_air.lua: AirKind) take it, and a
--squad of bombers is of one kind of unit (bombKind, as the raids): they go together.
--The target: the building of the enemy seen that makes the biggest "boom" (the user): its value is the metal of what
--dies when it dies, itself and the chain: the buildings of the enemy within the explosion at its death (ArmyGM:
--damage, radius, edge, from the data) whose health the damage there reaches (the damages of the explosions add up),
--and the ones that those kill, and so on (fusions, advanced fusions, geothermals and converters blow up their
--neighbours: a concentration of fusions is the best target). A lab is worth FACTORY_WEIGHT of its metal (the user: a
--good target, not the best). The energy of a building is worth a metal every BOMB_ENERGY.
--  score = value * order * safe / (seconds of the straight line at the speed of the bombers + BOMB_TIME)
--  order = BOMB_ORDER_BOOST within BOMB_ORDER_RADIUS of an open order bomb of StrategyAM (a concentration of its
--          economy), 1 else
--  safe = BOMB_RISK_HALF / (BOMB_RISK_HALF + risk), risk: the antiair of the enemy (ThreatAM, layer A) summed on the
--         cells of the road (AirRoad: the planes go around the antiair, AIR_COST more for every cell under it)
--The road of the BOMB_CHOICES best by value over the straight line is looked at. Need: BOMB_UNITS bombers of its kind.
--The way: every bomber has the road in its queue (MOVE from turn to turn), and ATTACK on the place of the target at the
--end. Once the target is dead the mission is over: another target, or home. A squad of
--fighters escorts it (military_air.lua). The black box has a line bomb at the end of every mission

--TEMPORARY: the numbers of the bombs. Metal as ThreatAM counts
local BOMB_UNITS = 3 --@tune 2 6 bombers at least of a squad that bombs (its kind, the cheapest)
local BOMB_LOOK_FRAMES = 300 --@tune 150 600 frames between two looks at the targets and their chains
local BOMB_ORDER_RADIUS = 1500 --@tune 750 3000 elmos from the point of an order bomb where its targets are
local BOMB_ORDER_BOOST = 2 --@tune 1 4 the score of a target of an order bomb over the others
local BOMB_RISK_HALF = 300 --@tune 100 1000 the antiair on the road (metal summed on its cells) at which a target is worth half
local BOMB_TIME = 30 --@tune 15 60 seconds added to the road
local BOMB_CHOICES = 4 --@tune 2 8 the best targets in a straight line whose road is looked at
local BOMB_ENERGY = 60 --@tune 30 120 the energy of a building worth a metal of the value
local FACTORY_WEIGHT = 0.5 --@tune 0.25 1 the part of the metal of a lab in its value
local CHAIN_MOST = 40 --buildings in a chain at most (a cost, not a choice)
local AIR_COST = 60 --@tune 24 240 added to a step into a cell under the antiair of the enemy (a straight step is 12)

local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitIsDead = Spring.GetUnitIsDead
local mathSqrt = math.sqrt
local mathMax = math.max
local mathMin = math.min
local mathFloor = math.floor
local HUGE = math.huge
local RANK = { urgent = 1, high = 2, normal = 3, hold = 4 } ---@type table<string, integer> of the levels of an order

local MISSION = {
	name = "bomb",
	mode = "bomb", --its own way (MISSION.Go): the road in the queue, ATTACK at the end
	endsOnArrival = false,
	engagesOnArrival = false,
	follows = false,
	ENGAGE = false, --the planes are never engaged
	avoids = false,
	joins = false,
	leaves = true,
	unfollowed = true, --planes: no support goes with them
	escorted = true, --the fighters escort its squads (military_air.lua)
	OPTION = {
		name = "military:bomb",
		family = "military",
		mode = "bomb",
		CONSIDERATIONS = {
			{ input = "bombersReady", curve = "linear", from = 0, to = 1 },
		},
	},
}
MilitaryTM.MISSIONS.bomb = MISSION

--the state of a squad for the bombing: the kind of its bombers (bombKind), at the frame kindFrame with kindCount units
function MISSION.NewState()
	return { kind = false, kindFrame = -1, kindCount = 0 }
end

function MISSION.NewLog() --the record of its line bomb (DebugGM.BLACKBOX)
	return { on = false, frame = 0, units = 0, force = 0, target = "", value = 0, order = "", risk = 0, def = "" }
end

--the kind of bomber of the squad: its name with the most metal (of two as much, the first name); false if none
local function bombKind(SQUAD)
	local MEMBERS, frame = SQUAD.MEMBERS, spGetGameFrame()
	local STATE = SQUAD.STATE.bomb
	if STATE.kindFrame == frame and STATE.kindCount == #MEMBERS then
		return STATE.kind
	end
	local best, most = false, 0 ---@type string|false, number
	for n = 1, #MEMBERS do
		local UNIT = MEMBERS[n].UNIT
		local name = UNIT.name
		if MilitaryTM.AirKind(UNIT) == "bomber" and name ~= best then
			local metal = 0 ---@type number
			for k = 1, #MEMBERS do
				if MEMBERS[k].UNIT.name == name then
					metal = metal + MEMBERS[k].UNIT.metalCost
				end
			end
			if metal > most or metal == most and best and name < best then
				best, most = name, metal
			end
		end
	end
	STATE.kind, STATE.kindFrame, STATE.kindCount = best, frame, #MEMBERS
	return best
end

function MISSION.Init(tm)
	tm:initBombs()
end

function MISSION.Accepts(behaviour)
	return behaviour ~= nil and not behaviour.isScout
end

function MISSION.Fits(behaviour, SQUAD) --a bomber, of the kind of the squad if one is given
	local UNIT = behaviour.UNIT
	return MilitaryTM.AirKind(UNIT) == "bomber" and (SQUAD == nil or UNIT.name == bombKind(SQUAD))
end

function MISSION.Need(_, _, GOAL)
	return GOAL.need
end

function MISSION.Choose(tm, SQUAD, x, z, GOAL)
	return tm:chooseBomb(SQUAD, x, z, GOAL)
end

function MISSION.Over(tm, _, GOAL) --its target is dead or no longer known
	return not tm:bombAlive(GOAL.bombId)
end

function MISSION.Gone(_, SQUAD) --over, and its target is not dead: it went out of what we know
	return spGetUnitIsDead(SQUAD.GOAL.bombId) == false
end

function MISSION.Go(tm, SQUAD)
	tm:bombRoad(SQUAD)
	return true
end

function MISSION.Join(tm, SQUAD) --a unit that joins takes the road from where the squad is
	tm:bombRoad(SQUAD)
	return true
end

function MISSION.Started(tm, SQUAD, frame)
	local BOMB, GOAL = SQUAD.LOG.bomb, SQUAD.GOAL
	BOMB.on, BOMB.frame, BOMB.units, BOMB.force = true, frame, #SQUAD.MEMBERS, SQUAD.force
	BOMB.target, BOMB.value, BOMB.order = GOAL.bombName, GOAL.bombValue, GOAL.raidOrder ~= "" and GOAL.raidOrder or "-"
	BOMB.risk, BOMB.def = GOAL.threat, bombKind(SQUAD) or "-"
	tm.counts.bombs = tm.counts.bombs + 1
end

--the line bomb of the black box; a failure (FAILURES) goes to the trace of the target, for as long as the trip lasted
--(BOMB_LOOK_FRAMES at least): its force, its value then, the metal lost
function MISSION.Ended(tm, SQUAD, how, frame, outcome)
	local BOMB = SQUAD.LOG.bomb
	if not BOMB.on then
		return
	end
	BOMB.on = false
	local killed = spGetUnitIsDead(SQUAD.GOAL.bombId) ~= false
	if killed then
		tm.counts.bombed = tm.counts.bombed + 1
	end
	if MilitaryTM.FAILURES[outcome] then
		local frames = mathMax(frame - BOMB.frame, BOMB_LOOK_FRAMES)
		tm:Fail("bomb", SQUAD.GOAL.bombId, frame, frames, BOMB.force, BOMB.value, SQUAD.LOG.TRIP.lost)
	end
	if DebugGM.BLACKBOX then
		local text = string.format(
			"squad=%d target=%s value=%d order=%s def=%s units=%d force=%d risk=%d killed=%s lost=%d frames=%d how=%s"
				.. " id=%d outcome=%s",
			SQUAD.id,
			BOMB.target,
			BOMB.value,
			BOMB.order,
			BOMB.def,
			BOMB.units,
			BOMB.force,
			BOMB.risk,
			killed and "yes" or "no",
			SQUAD.LOG.TRIP.lost,
			frame - BOMB.frame,
			how,
			SQUAD.GOAL.bombId,
			outcome
		)
		DebugGM.BB(frame, tm.teamId, "bomb", text)
	end
end

TacticTM.AddInput("bombersReady", function(tactic, SQUAD) --of the squad that picks: BombersReady
	return tactic.ai.militarytm:BombersReady(SQUAD)
end, true)

function MilitaryTM:BombersReady(SQUAD) --1 with a bomber in the squad, else 0
	return SQUAD and self:fitCount(SQUAD, MISSION.Fits) > 0 and 1 or 0
end

TacticTM.AddOption(MISSION.OPTION)

-- the targets and their chains

function MilitaryTM:initBombs()
	--the buildings of the enemy seen, every BOMB_LOOK_FRAMES: unit ID, x, z, health, value, explosion, and the ones
	--within its explosion (BOOM_NEAR), in a row; reused
	self.BOOM = { ID = {}, X = {}, Z = {}, HP = {}, VALUE = {}, DAMAGE = {}, RADIUS = {}, EDGE = {}, NAME = {} }
	self.BOOM.CATEGORY, self.BOOM.NEAR, self.BOOM.CHAIN = {}, {}, {}
	self.BOOM.HIT, self.BOOM.HIT_STAMP, self.BOOM.DEAD = {}, {}, {}
	self.boomCount, self.boomFrame, self.boomStamp = 0, -HUGE, 0
	self.BOMB_CANDIDATES, self.BOMB_SCORES = {}, {}
	self.AIR_COSTS, self.airCostsFrame = nil, -HUGE ---@type table?, number
	self.AIR_ROAD = {} ---@type number[] the turns of the road of the air, x and z in a row
end

--a target of the bombs: an economy (mex, energy, storage, converter) or a lab
---@type table<string, boolean>
local TARGETS = {
	mex = true,
	wind = true,
	solar = true,
	tidal = true,
	geo = true,
	fusion = true,
	converter = true,
	estor = true,
	mstor = true,
	factory = true,
	energy = true,
}

--the buildings of the enemy seen, and for each the ones within its explosion; every BOMB_LOOK_FRAMES. How many
function MilitaryTM:Booms()
	local frame = spGetGameFrame()
	if frame - self.boomFrame < BOMB_LOOK_FRAMES then
		return self.boomCount
	end
	self.boomFrame = frame
	local BOOM, count = self.BOOM, 0
	local enemyam = self.ai.enemyam ---@type table?
	for unitID, BUILDING in pairs(enemyam and enemyam.STATICS or {}) do
		local UNIT = BUILDING.UNIT
		if UNIT.category ~= "object" then
			count = count + 1
			BOOM.ID[count], BOOM.X[count], BOOM.Z[count] = unitID, BUILDING.POS.x, BUILDING.POS.z
			BOOM.HP[count], BOOM.NAME[count], BOOM.CATEGORY[count] = UNIT.hp or 0, UNIT.name, UNIT.category
			local value = UNIT.metalCost + (UNIT.energyCost or 0) / BOMB_ENERGY
			BOOM.VALUE[count] = UNIT.category == "factory" and FACTORY_WEIGHT * value or value
			BOOM.DAMAGE[count], BOOM.RADIUS[count] = UNIT.boomDamage or 0, UNIT.boomRadius or 0
			BOOM.EDGE[count], BOOM.DEAD[count], BOOM.HIT_STAMP[count] = UNIT.boomEdge or 0, 0, 0
		end
	end
	self.boomCount = count
	for k = 1, count do
		local NEAR = BOOM.NEAR[k] or {}
		BOOM.NEAR[k] = NEAR
		local n, radius = 0, BOOM.RADIUS[k] ---@type integer, number
		if BOOM.DAMAGE[k] > 0 and radius > 0 then
			local x, z, reach = BOOM.X[k], BOOM.Z[k], radius * radius
			for j = 1, count do
				if j ~= k and (BOOM.X[j] - x) ^ 2 + (BOOM.Z[j] - z) ^ 2 < reach then
					n = n + 1
					NEAR[n] = j
				end
			end
		end
		for j = #NEAR, n + 1, -1 do
			NEAR[j] = nil
		end
	end
	return count
end

--the damage of the explosion of the building k at the building j: full at the centre, down to its edge
function MilitaryTM:boomAt(k, j)
	local BOOM = self.BOOM
	local radius = BOOM.RADIUS[k] --[[@as number]]
	local ratio = mathSqrt((BOOM.X[j] - BOOM.X[k]) ^ 2 + (BOOM.Z[j] - BOOM.Z[k]) ^ 2) / radius
	if ratio >= 1 then
		return 0
	end
	return BOOM.DAMAGE[k] * (1 - ratio) / (1 - ratio * BOOM.EDGE[k])
end

--the value of the building k: its own and the one of the chain that its death starts (CHAIN_MOST at most)
function MilitaryTM:BoomValue(k)
	local BOOM = self.BOOM
	local DEAD, HIT, HIT_STAMP, CHAIN = BOOM.DEAD, BOOM.HIT, BOOM.HIT_STAMP, BOOM.CHAIN
	self.boomStamp = self.boomStamp + 1
	local stamp = self.boomStamp
	DEAD[k], CHAIN[1] = stamp, k
	local value, head, tail = BOOM.VALUE[k], 1, 1 ---@type number, integer, integer
	while head <= tail and tail < CHAIN_MOST do
		local dead = CHAIN[head]
		head = head + 1
		local NEAR = BOOM.NEAR[dead]
		for n = 1, #NEAR do
			local j = NEAR[n]
			if DEAD[j] ~= stamp then
				if HIT_STAMP[j] ~= stamp then
					HIT_STAMP[j], HIT[j] = stamp, 0
				end
				HIT[j] = HIT[j] + self:boomAt(dead, j)
				if HIT[j] >= BOOM.HP[j] and tail < CHAIN_MOST then
					DEAD[j], tail = stamp, tail + 1
					CHAIN[tail] = j
					value = value + BOOM.VALUE[j]
				end
			end
		end
	end
	return value
end

function MilitaryTM:bombAlive(unitID) --a building of the enemy still known
	local enemyam = self.ai.enemyam ---@type table?
	return unitID > 0 and enemyam ~= nil and enemyam.STATICS[unitID] ~= nil
end

--the open order bomb of the team, the highest level first, nil if none
function MilitaryTM:bombOrder()
	local strategyam = self.ai.strategyam ---@type table?
	local best = nil ---@type table?
	for _, ORDER in ipairs(strategyam and strategyam:Orders(self.teamId) or {}) do
		if ORDER.kind == "bomb" and (not best or (RANK[ORDER.level] or 9) < (RANK[best.level] or 9)) then
			best = ORDER
		end
	end
	return best
end

--the best target for the bombers of the squad at x, z (the score above), in GOAL; false if none or not enough bombers
function MilitaryTM:chooseBomb(SQUAD, x, z, GOAL)
	local force, cheapest, count, speed = self:fitForce(SQUAD, MISSION.Fits)
	if count == 0 or speed <= 0 then
		return false
	end
	local need = BOMB_UNITS * cheapest
	if force < need then
		return false
	end
	local ORDER, BOOM, frame = self:bombOrder(), self.BOOM, spGetGameFrame()
	local CANDIDATES, SCORES, n = self.BOMB_CANDIDATES, self.BOMB_SCORES, 0
	local orderReach = BOMB_ORDER_RADIUS * BOMB_ORDER_RADIUS
	for k = 1, self:Booms() do
		local value = 0 ---@type number
		if TARGETS[BOOM.CATEGORY[k]] and self:bombAlive(BOOM.ID[k]) then --the look is BOMB_LOOK_FRAMES old
			value = self:BoomValue(k)
		end
		--a target where bombers failed lately is not taken again with less than twice their force, or as it was
		if value > 0 and not self:Failed("bomb", BOOM.ID[k], frame, force, mathFloor(value)) then
			local seconds = mathSqrt((BOOM.X[k] - x) ^ 2 + (BOOM.Z[k] - z) ^ 2) / speed
			if ORDER and (BOOM.X[k] - ORDER.x) ^ 2 + (BOOM.Z[k] - ORDER.z) ^ 2 <= orderReach then
				value = value * BOMB_ORDER_BOOST
			end
			n = n + 1
			CANDIDATES[n], SCORES[n] = k, value / (seconds + BOMB_TIME)
		end
	end
	local best, bestScore, bestRisk = nil, 0, 0 ---@type integer?, number, number
	for _ = 1, mathMin(BOMB_CHOICES, n) do
		local top, topScore = 0, 0
		for m = 1, n do
			if SCORES[m] > topScore then
				top, topScore = m, SCORES[m]
			end
		end
		if top == 0 then
			break
		end
		SCORES[top] = 0
		local k = CANDIDATES[top]
		local _, road = self:AirRoad(SQUAD.UNIT, x, z, BOOM.X[k], BOOM.Z[k])
		local risk = road + self:FailedCost("bomb", BOOM.ID[k], frame) --the road that cost bombers lately is riskier
		local score = topScore * BOMB_RISK_HALF / (BOMB_RISK_HALF + risk)
		if score > bestScore then
			best, bestScore, bestRisk = k, score, risk
		end
	end
	for m = #CANDIDATES, n + 1, -1 do
		CANDIDATES[m], SCORES[m] = nil, nil
	end
	if not best then
		return false
	end
	MilitaryTM.AirGoal(GOAL, BOOM.X[best], BOOM.Z[best], 0, 0)
	GOAL.need, GOAL.threat, GOAL.bombId = need, bestRisk, BOOM.ID[best]
	GOAL.bombName, GOAL.bombValue = BOOM.NAME[best], mathFloor(self:BoomValue(best))
	GOAL.raidOrder = ORDER and (BOOM.X[best] - ORDER.x) ^ 2 + (BOOM.Z[best] - ORDER.z) ^ 2 <= orderReach and ORDER.key
		or ""
	return true
end

-- the road of the air

--the costs of the roads of the air: AIR_COST in the cells where the antiair of the enemy reaches a plane UNIT (ThreatAM,
--layer A); made again every BOMB_LOOK_FRAMES
function MilitaryTM:airCosts(UNIT)
	local gridgm, frame = self.ai.gridgm, spGetGameFrame()
	local COSTS = self.AIR_COSTS or gridgm:NewDense(0)
	if self.AIR_COSTS and frame - self.airCostsFrame < BOMB_LOOK_FRAMES then
		return COSTS
	end
	self.AIR_COSTS, self.airCostsFrame = COSTS, frame
	local threatam = self.ai.threatam ---@type table
	for i = 1, gridgm.gridArea do
		COSTS:Set(i, threatam:ThreatFor(UNIT, i) > 0 and AIR_COST or 0)
	end
	return COSTS
end

--the road of a plane UNIT from x, z to toX, toZ around the antiair of the enemy (A* on the cells with airCosts): its
--turns in AIR_ROAD (x, z in a row, the last at toX, toZ), how many, and the risk, the antiair summed on its cells
---@return integer, number
function MilitaryTM:AirRoad(UNIT, x, z, toX, toZ)
	local gridgm, pathgm, threatam, ROAD = self.ai.gridgm, self.ai.pathgm, self.ai.threatam, self.AIR_ROAD
	local from, to = gridgm:RawPosToIndex(x, z), gridgm:RawPosToIndex(toX, toZ)
	if not from or not to then
		return 0, HUGE
	end
	local risk, n = threatam:ThreatFor(UNIT, to), 0
	if from ~= to and pathgm:AStar(gridgm.NEIGHBOURS, from, to, self:airCosts(UNIT)) then
		local length = pathgm:chain(from, to)
		local CHAIN = pathgm.CHAIN
		for k = 2, length - 1 do
			local cell = CHAIN[k]
			risk = risk + threatam:ThreatFor(UNIT, cell)
			if cell - CHAIN[k - 1] ~= CHAIN[k + 1] - cell then --a turn: the centre of the cell
				local POS = gridgm.CELLS[cell].POS
				n = n + 1
				ROAD[2 * n - 1], ROAD[2 * n] = POS.x, POS.z
			end
		end
	end
	n = n + 1
	ROAD[2 * n - 1], ROAD[2 * n] = toX, toZ
	for k = #ROAD, 2 * n + 1, -1 do
		ROAD[k] = nil
	end
	return n, risk
end

--every bomber of the squad has the road of the air to the target in its queue (OrderQueue): MOVE from turn to turn,
--ATTACK on the place of the target at the end. One timeout, for the road at the speed of the slowest; counted if a
--bomber took it
function MilitaryTM:bombRoad(SQUAD)
	local GOAL, fromX, fromZ = SQUAD.GOAL, SQUAD.centreX, SQUAD.centreZ
	SQUAD.phase = "bomb"
	local count = self:AirRoad(SQUAD.UNIT, fromX, fromZ, GOAL.x, GOAL.z)
	local ROAD, CMDS, PARAMS, OPTS = self.AIR_ROAD, self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS
	local length, lastX, lastZ = 0, fromX, fromZ ---@type number, number, number
	for k = 1, count do
		local pointX = ROAD[2 * k - 1] --[[@as number]]
		local pointZ = ROAD[2 * k] --[[@as number]]
		local POINT = PARAMS[k] or {}
		length, lastX, lastZ = length + mathSqrt((pointX - lastX) ^ 2 + (pointZ - lastZ) ^ 2), pointX, pointZ
		if k < count then
			POINT[1], POINT[2], POINT[3], CMDS[k] = pointX, spGetGroundHeight(pointX, pointZ), pointZ, CMD.MOVE
		else --on its place: a building out of sight is not a target the engine takes
			POINT[1], POINT[2], POINT[3], CMDS[k] = pointX, spGetGroundHeight(pointX, pointZ), pointZ, CMD.ATTACK
		end
		PARAMS[k], OPTS[k] = POINT, k == 1 and 0 or CMD.OPT_SHIFT
	end
	for k = #CMDS, count + 1, -1 do
		CMDS[k], OPTS[k] = nil, nil
	end
	if SQUAD.dirty then
		self.squadstm:rebuild(SQUAD)
	end
	local timeout = self.squadstm:Timeout(mathMax(self.squadstm:slowestSpeed(SQUAD), 1), length)
	if self.squadstm:QueueToMembers(SQUAD, CMDS, PARAMS, OPTS, timeout) then
		self.squadstm:CountOrder(SQUAD)
		SQUAD.serial = SQUAD.serial + 1
		SQUAD.timeout = timeout
	end
end
