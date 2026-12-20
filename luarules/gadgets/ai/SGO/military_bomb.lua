--the strike of the hidden mode of the air (order 77, pandaro; it took the place of the mission bomb of T81). Once the
--whole group (GROUP of military_air.lua: 10 fighters, 1 scout, 10 bombers) is at the rally point, all of it leaves in
--the same turn, on the same road, to the target: the scout, then the fighters in a narrow fan, then the bombers in a
--row abreast, BOMBER_SPACING apart, so that one antiair does not take them all at once (pandaro). Every plane has the
--road in its queue with an offset to its side (the fighters FIGHTER_SPACING apart, the bombers BOMBER_SPACING), and an
--approach point APPROACH before the target; the scout and the fighters, faster, get there first by themselves. On the
--target the bombers ATTACK its place, the fighters PATROL from the approach point over it, the scout passes over it.
--The strike is over once the target is dead (or no longer known), its bombers are dead, or the ones alive are idle
--after their run (they dropped their bombs: no munitions left), or past its timeout; then every plane of it goes back to
--the rally point, and the lab makes the group again (AirWant). A switch to the line mode ends it too.
--The target: the building of the enemy seen that makes the biggest "boom" (the user): its value is the metal of what
--dies when it dies, itself and the chain: the buildings of the enemy within the explosion at its death (ArmyGM:
--damage, radius, edge, from the data) whose health the damage there reaches (the damages of the explosions add up),
--and the ones that those kill, and so on (fusions, advanced fusions, geothermals and converters blow up their
--neighbours: a concentration of fusions is the best target). A lab is worth FACTORY_WEIGHT of its metal (the user: a
--good target, not the best). The energy of a building is worth a metal every BOMB_ENERGY.
--  score = value * safe / (seconds of the straight line at the speed of the bombers + BOMB_TIME)
--  safe = BOMB_RISK_HALF / (BOMB_RISK_HALF + risk), risk: the antiair of the enemy (ThreatAM, layer A) summed on the
--         cells of the road (AirRoad: the planes go around the antiair, AIR_COST more for every cell under it)
--The road of the BOMB_CHOICES best by value over the straight line is looked at. A strike that did not kill its target
--goes to the trace of the failures (kind bomb). The black box: a line airstrike at the start and at the end of a strike

--TEMPORARY: the numbers of the strikes. Metal as ThreatAM counts
local BOMB_LOOK_FRAMES = 300 --@tune 150 600 frames between two looks at the targets and their chains
local BOMB_RISK_HALF = 300 --@tune 100 1000 the antiair on the road (metal summed on its cells) at which a target is worth half
local BOMB_TIME = 30 --@tune 15 60 seconds added to the road
local BOMB_CHOICES = 4 --@tune 2 8 the best targets in a straight line whose road is looked at
local BOMB_ENERGY = 60 --@tune 30 120 the energy of a building worth a metal of the value
local FACTORY_WEIGHT = 0.5 --@tune 0.25 1 the part of the metal of a lab in its value
local CHAIN_MOST = 40 --buildings in a chain at most (a cost, not a choice)
local AIR_COST = 60 --@tune 24 240 added to a step into a cell under the antiair of the enemy (a straight step is 12)
local BOMBER_SPACING = 50 --pandaro: elmos between two bombers, side by side
local FIGHTER_SPACING = 25 --@tune 10 50 elmos between two fighters, side by side: a narrow fan
local APPROACH = 400 --@tune 200 800 elmos before the target of the last point of the road, where the row closes on it
local RALLY_REACH = 512 --@tune 256 1024 elmos from the rally point where a plane is there
local STRIKE_GRACE = 30 --frames after the start before which an idle bomber has not done its run (an order on its way)
local STRIKE_RADIUS = 600 --elmos from the target where an enemy that dies is killed by the strike (the black box only)

local spGetGameFrame = Spring.GetGameFrame
local mathMax = math.max
local mathMin = math.min
local mathFloor = math.floor
local mathSqrt = math.sqrt
local HUGE = math.huge

local AIR_KINDS = { "fighter", "scout", "bomber" } ---@type string[] the kinds of a strike (PlaneKind), in its lines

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
	--the strike: on, its target (unit ID, name, value, x, z), its risk, when it started and its timeout, its road (x,
	--z in a row, the target last), its planes by kind at the start (AT), the enemies killed near the target (and their
	--metal), its planes lost by kind (LOST), the force of its bombers
	self.STRIKE = {
		on = false,
		id = 0,
		name = "",
		value = 0,
		x = 0,
		z = 0,
		risk = 0,
		frame = 0,
		timeout = 0,
		ROAD = {},
		roadCount = 0,
		AT = { fighter = 0, scout = 0, bomber = 0 },
		killed = 0,
		killedMetal = 0,
		LOST = { fighter = 0, scout = 0, bomber = 0 },
		force = 0,
	}
	self.STRIKE_CMDS, self.STRIKE_PARAMS, self.STRIKE_OPTS = {}, {}, {} ---@type integer[], table[], integer[]
end

-- the targets and their chains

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
		Toolbox.ClearTail(NEAR, n)
	end
	return count
end

--the damage of the explosion of the building k at the building j: full at the centre, down to its edge
function MilitaryTM:boomAt(k, j)
	local BOOM = self.BOOM
	local radius = BOOM.RADIUS[k] --[[@as number]]
	local ratio = Toolbox.Distance(BOOM.X[j], BOOM.Z[j], BOOM.X[k], BOOM.Z[k]) / radius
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

--the best target for bombers of type UNIT, force metal (the cheapest cheapest, the slowest at speed) at x, z (the
--score above): its place in BOOM and the risk of its road; nil if none
function MilitaryTM:chooseBomb(UNIT, force, cheapest, speed, x, z)
	if not UNIT or speed <= 0 or force < cheapest then
		return nil
	end
	local BOOM, frame = self.BOOM, spGetGameFrame()
	local CANDIDATES, SCORES, n = self.BOMB_CANDIDATES, self.BOMB_SCORES, 0
	for k = 1, self:Booms() do
		local value = 0 ---@type number
		if TARGETS[BOOM.CATEGORY[k]] and self:bombAlive(BOOM.ID[k]) then --the look is BOMB_LOOK_FRAMES old
			value = self:BoomValue(k)
		end
		--a target where bombers failed lately is not taken again with less than twice their force, or as it was
		if value > 0 and not self:Failed("bomb", BOOM.ID[k], frame, force, mathFloor(value)) then
			local seconds = Toolbox.Distance(BOOM.X[k], BOOM.Z[k], x, z) / speed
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
		local _, road = self:AirRoad(UNIT, x, z, BOOM.X[k], BOOM.Z[k])
		local risk = road + self:FailedCost("bomb", BOOM.ID[k], frame) --the road that cost bombers lately is riskier
		local score = topScore * BOMB_RISK_HALF / (BOMB_RISK_HALF + risk)
		if score > bestScore then
			best, bestScore, bestRisk = k, score, risk
		end
	end
	for m = #CANDIDATES, n + 1, -1 do
		CANDIDATES[m], SCORES[m] = nil, nil
	end
	return best, bestRisk
end

-- the strike

--the planes at the rally point now (airAt rally, within RALLY_REACH), by kind in STRIKE.AT; the force of the bombers
--there, the metal of the cheapest, their speed (of the slowest) and one of their UNITs
function MilitaryTM:atRally()
	local AT = self.STRIKE.AT
	AT.fighter, AT.scout, AT.bomber = 0, 0, 0
	local force, cheapest, speed, UNIT = 0, HUGE, HUGE, nil ---@type number, number, number, table?
	local reach = RALLY_REACH * RALLY_REACH
	for _, plane in ipairs(self.PLANES) do
		local x, z = plane:Position()
		local there = plane.airAt == "rally" and x and Toolbox.DistanceSquared(x, z, self.rallyX, self.rallyZ) <= reach
		if there then
			AT[plane.airKind] = AT[plane.airKind] + 1
			if plane.airKind == "bomber" then
				local BOMBER = plane.UNIT
				force, cheapest, UNIT = force + BOMBER.metalCost, mathMin(cheapest, BOMBER.metalCost), BOMBER
				speed = mathMin(speed, BOMBER.speed or 0)
			end
		end
	end
	return force, cheapest, speed < HUGE and speed or 0, UNIT
end

--hidden, with no strike on: the whole group at the rally point (GROUP) and a target, the strike starts (true)
function MilitaryTM:tryStrike(frame)
	if not self.rallyX then
		return false
	end
	local force, cheapest, speed, UNIT = self:atRally()
	local AT = self.STRIKE.AT
	for _, kind in ipairs(AIR_KINDS) do
		if AT[kind] < self.GROUP[kind] then
			return false
		end
	end
	local k, risk = self:chooseBomb(UNIT, force, cheapest, speed, self.rallyX, self.rallyZ)
	if not k then
		return false
	end
	self:startStrike(frame, k, risk, force, UNIT)
	return true
end

--the strike to the building k of BOOM: the road of the air from the rally point, and the queue of every plane there
function MilitaryTM:startStrike(frame, k, risk, force, UNIT)
	local STRIKE, BOOM = self.STRIKE, self.BOOM
	STRIKE.on, STRIKE.id, STRIKE.name, STRIKE.value = true, BOOM.ID[k], BOOM.NAME[k], mathFloor(self:BoomValue(k))
	STRIKE.x, STRIKE.z, STRIKE.risk, STRIKE.frame, STRIKE.force = BOOM.X[k], BOOM.Z[k], risk, frame, force
	STRIKE.killed, STRIKE.killedMetal = 0, 0
	for _, kind in ipairs(AIR_KINDS) do
		STRIKE.LOST[kind] = 0
	end
	local count = self:AirRoad(UNIT, self.rallyX, self.rallyZ, STRIKE.x, STRIKE.z)
	local ROAD, length, lastX, lastZ = STRIKE.ROAD, 0, self.rallyX, self.rallyZ ---@type number[], number, number, number
	for n = 1, 2 * count do
		ROAD[n] = self.AIR_ROAD[n]
	end
	Toolbox.ClearTail(ROAD, 2 * count)
	STRIKE.roadCount = count
	for n = 1, count do
		length, lastX, lastZ =
			length + Toolbox.Distance(ROAD[2 * n - 1], ROAD[2 * n], lastX, lastZ), ROAD[2 * n - 1], ROAD[2 * n]
	end
	STRIKE.timeout = self.squadstm:Timeout(mathMax(UNIT.speed or 0, 1), length)
	local AT, place = STRIKE.AT, { fighter = 0, scout = 0, bomber = 0 }
	local reach = RALLY_REACH * RALLY_REACH
	for _, plane in ipairs(self.PLANES) do
		local x, z = plane:Position()
		if plane.airAt == "rally" and x and Toolbox.DistanceSquared(x, z, self.rallyX, self.rallyZ) <= reach then
			local kind = plane.airKind
			local spacing = kind == "bomber" and BOMBER_SPACING or kind == "fighter" and FIGHTER_SPACING or 0
			place[kind] = place[kind] + 1
			self:strikeQueue(plane, (place[kind] - (AT[kind] + 1) / 2) * spacing)
		end
	end
	self.counts.bombs = self.counts.bombs + 1
	if DebugGM.BLACKBOX then
		local text = string.format(
			"event=start target=%s id=%d value=%d risk=%d fighters=%d scouts=%d bombers=%d road=%d x=%d z=%d",
			STRIKE.name,
			STRIKE.id,
			STRIKE.value,
			risk,
			AT.fighter,
			AT.scout,
			AT.bomber,
			mathFloor(length),
			STRIKE.x,
			STRIKE.z
		)
		DebugGM.BB(frame, self.teamId, "airstrike", text)
	end
end

--the queue of a plane of the strike: the road, side away from it, every point moved square to the way into it; the
--approach point APPROACH before the target (if the last stretch is longer); then by its kind ATTACK the place of the
--target (a bomber), PATROL over it (a fighter), MOVE over it (the scout). One timeout, the one of the strike
function MilitaryTM:strikeQueue(plane, side)
	local STRIKE = self.STRIKE
	local ROAD, count = STRIKE.ROAD, STRIKE.roadCount
	local CMDS, PARAMS, OPTS = self.STRIKE_CMDS, self.STRIKE_PARAMS, self.STRIKE_OPTS
	local n, lastX, lastZ = 0, self.rallyX, self.rallyZ
	local function add(cmd, x, z)
		n = n + 1
		local POINT = PARAMS[n] or {}
		POINT[1], POINT[2], POINT[3] = x, self.squadstm:Ground(x, z), z
		CMDS[n], PARAMS[n], OPTS[n] = cmd, POINT, n == 1 and 0 or CMD.OPT_SHIFT
	end
	for k = 1, count do
		local x, z = ROAD[2 * k - 1], ROAD[2 * k]
		local dx, dz = x - lastX, z - lastZ
		local length = mathSqrt(dx * dx + dz * dz)
		local acrossX, acrossZ = 0, 0
		if length > 0 then
			acrossX, acrossZ = -dz / length * side, dx / length * side
		end
		if k < count then
			add(CMD.MOVE, x + acrossX, z + acrossZ)
		else
			if length > APPROACH then
				local back = APPROACH / length
				add(CMD.MOVE, x - dx * back + acrossX, z - dz * back + acrossZ)
			end
			local kind = plane.airKind
			if kind == "bomber" then
				add(CMD.ATTACK, x, z)
			elseif kind == "fighter" then
				add(CMD.PATROL, x + acrossX, z + acrossZ)
			else
				add(CMD.MOVE, x, z)
			end
		end
		lastX, lastZ = x, z
	end
	for k = #CMDS, n + 1, -1 do
		CMDS[k], OPTS[k] = nil, nil
	end
	plane.airAt, plane.airIdle = "strike", false
	self.squadstm:UnitQueue(plane, CMDS, PARAMS, OPTS, STRIKE.timeout)
end

--how the strike is over: killed (its target dead or no longer known), bombers (none alive), done (the ones alive idle
--after their run), timeout; nil if not
function MilitaryTM:strikeOver(frame)
	local STRIKE = self.STRIKE
	if not self:bombAlive(STRIKE.id) then
		return "killed"
	end
	local bombers, idle = 0, 0
	for _, plane in ipairs(self.PLANES) do
		if plane.airAt == "strike" and plane.airKind == "bomber" then
			bombers = bombers + 1
			idle = idle + ((plane.airIdle and plane.airIdleFrame >= STRIKE.frame + STRIKE_GRACE) and 1 or 0)
		end
	end
	if bombers == 0 then
		return "bombers"
	elseif idle == bombers then
		return "done"
	elseif frame >= STRIKE.timeout then
		return "timeout"
	end
	return nil
end

--the strike ends (how: strikeOver, or line): its planes go back to the rally point; a target not killed goes to the
--trace of the failures; its line airstrike
function MilitaryTM:endStrike(frame, how)
	local STRIKE = self.STRIKE
	STRIKE.on = false
	for _, plane in ipairs(self.PLANES) do
		if plane.airAt == "strike" then
			self:toRally(plane)
		end
	end
	local killed = not self.ai.enemyam:Alive(STRIKE.id)
	local LOST = STRIKE.LOST
	if killed then
		self.counts.bombed = self.counts.bombed + 1
	else
		local lost = 0 ---@type number
		for _, kind in ipairs(AIR_KINDS) do
			lost = lost + LOST[kind]
		end
		local frames = mathMax(frame - STRIKE.frame, BOMB_LOOK_FRAMES)
		self:Fail("bomb", STRIKE.id, frame, frames, STRIKE.force, STRIKE.value, lost)
	end
	if DebugGM.BLACKBOX then
		local AT = STRIKE.AT
		local text = string.format(
			"event=end target=%s id=%d how=%s dead=%s fighters=%d scouts=%d bombers=%d killed=%d killed_metal=%d"
				.. " lost_fighters=%d lost_scouts=%d lost_bombers=%d frames=%d",
			STRIKE.name,
			STRIKE.id,
			how,
			killed and "yes" or "no",
			AT.fighter,
			AT.scout,
			AT.bomber,
			STRIKE.killed,
			STRIKE.killedMetal,
			LOST.fighter,
			LOST.scout,
			LOST.bomber,
			frame - STRIKE.frame
		)
		DebugGM.BB(frame, self.teamId, "airstrike", text)
	end
end

--a plane of ours dead: lost to the strike if it was in it
function MilitaryTM:strikeLost(plane)
	if self.STRIKE.on and plane.airAt == "strike" then
		local LOST = self.STRIKE.LOST
		LOST[plane.airKind] = LOST[plane.airKind] + 1
	end
end

--an enemy dead (the black box only): killed by the strike within STRIKE_RADIUS of its target
function MilitaryTM:StrikeKilled(UNIT, x, z)
	local STRIKE = self.STRIKE
	if STRIKE.on and Toolbox.DistanceSquared(x, z, STRIKE.x, STRIKE.z) <= STRIKE_RADIUS * STRIKE_RADIUS then
		STRIKE.killed, STRIKE.killedMetal = STRIKE.killed + 1, STRIKE.killedMetal + (UNIT.metalCost or 0)
	end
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
	Toolbox.ClearTail(ROAD, 2 * n)
	return n, risk
end
