--the line of the team (order 36, pandaro): a perceiver of BuildingsTM, by the events. Its points are our extractors
--finished and our armed buildings finished (the category turret of ArmyGM); the line is the convex hull of them and of
--the middle of the base. The enemy is the closest to the middle of the base of the starts of the enemy teams alive and
--of the enemy buildings known (EnemyAM); without them, the mirror of our start through the middle of the map (EnemyOf,
--the one of the statics of order 33). The front is the sides of the hull that face the enemy: the outward normal of the
--side and the way from the middle of the base to the enemy (both of length 1) have a dot product over FRONT_FACING, so
--that the sides on a flank stay out; the front points are the ends of those sides, in order along the line. Made again
--at the next turn after one of our extractors or armed buildings is finished or dies, not at every turn. Drawn on the
--channel of BuildingsTM, and with markers on the map (DebugGM.LINES.front); a line line in the black box at every change

local FRONT_FACING = 0.3 --@tune 0 0.7

local spGetUnitDefID = Spring.GetUnitDefID
local spGetGameFrame = Spring.GetGameFrame
local spGetTeamStartPosition = Spring.GetTeamStartPosition

function BuildingsTM:initLine()
	self.lineDirty = true ---@type boolean an extractor or an armed building of ours came or went: the line is made again
	self.HULL_X, self.HULL_Z = {}, {} ---@type number[], number[] the points, then the hull counterclockwise
	self.hullCount, self.pointCount = 0, 0 ---@type integer, integer
	self.HX, self.HZ = {}, {} ---@type number[], number[] the hull while it is made
	self.ORDER = {} ---@type integer[] the points by x, then z
	self.FRONT_SIDE = {} ---@type boolean[] side k (from point k to the next of the hull) faces the enemy
	self.FRONT_X, self.FRONT_Z = {}, {} ---@type number[], number[] the front points, in order along the line
	self.frontCount = 0 ---@type integer
	self.enemyX, self.enemyZ, self.enemyKnown = 0, 0, false ---@type number, number, boolean the enemy of the line
	self.MARKS = {} ---@type number[] x, y, z of the markers of the front drawn, in a row (DA CANCELLARE)
end

--the enemy of x, z: the closest of the starts of the enemy teams alive and of the enemy buildings known (EnemyAM): x, z
--and true; without them, the mirror of our start through the middle of the map, and false
function BuildingsTM:EnemyOf(x, z)
	local enemyam = self.ai.enemyam
	local least, bestX, bestZ = math.huge, nil, nil ---@type number, number?, number?
	for team, START in pairs(enemyam.STARTS or {}) do
		local distance = (START.x - x) ^ 2 + (START.z - z) ^ 2
		if distance < least and not enemyam.DEAD[team] then
			least, bestX, bestZ = distance, START.x, START.z
		end
	end
	for _, BUILDING in pairs(enemyam.STATICS or {}) do
		local distance = (BUILDING.POS.x - x) ^ 2 + (BUILDING.POS.z - z) ^ 2
		if distance < least then
			least, bestX, bestZ = distance, BUILDING.POS.x, BUILDING.POS.z
		end
	end
	if bestX then
		return bestX, bestZ, true
	end
	local grid = self.ai.gridgm
	local startX, _, startZ = spGetTeamStartPosition(self.teamId)
	startX, startZ = startX or x, startZ or z
	return grid.elmoMapSizeX - startX, grid.elmoMapSizeZ - startZ, false
end

--the front points in order along the line, x and z in two lists, and how many; 0 without a line. Do not change them
function BuildingsTM:Line()
	if self.lineDirty then
		self:makeLine()
	end
	return self.FRONT_X, self.FRONT_Z, self.frontCount
end

--the front point closest to x, z: its x, z and the distance squared; nil without a line
function BuildingsTM:ClosestFront(x, z)
	local XS, ZS, count = self:Line()
	local best, least = 0, math.huge
	for n = 1, count do
		local distance = (XS[n] - x) ^ 2 + (ZS[n] - z) ^ 2
		if distance < least then
			best, least = n, distance
		end
	end
	if best == 0 then
		return nil
	end
	return XS[best], ZS[best], least
end

function BuildingsTM:Update()
	if self.lineDirty then
		self:makeLine()
	end
end

--an extractor or an armed building of ours finished or dead: the line is made again at the next turn
function BuildingsTM:lineEvent(unit)
	local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unit:ID()) or 0] ---@type table?
	if UNIT and UNIT.isImmobile and (UNIT.category == "mex" or UNIT.category == "turret") then
		self.lineDirty = true
	end
end

--the points: our extractors finished, our armed buildings finished and the middle of the base; how many
function BuildingsTM:linePoints(baseX, baseZ)
	local XS, ZS, count = self.HULL_X, self.HULL_Z, 1
	XS[1], ZS[1] = baseX, baseZ
	for k = 1, #self.SPOTS do
		local x, z, finished = self:Extractor(k)
		if finished then
			count = count + 1
			XS[count], ZS[count] = x, z
		end
	end
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		if CARD.finished and CARD.x then
			count = count + 1
			XS[count], ZS[count] = CARD.x, CARD.z
		end
	end
	return count
end

local function cross(ax, az, bx, bz, cx, cz) --of the turn a -> b -> c: over 0 counterclockwise
	return (bx - ax) * (cz - az) - (bz - az) * (cx - ax)
end

--the convex hull of the count points of HULL_X, HULL_Z, counterclockwise, in their place (the monotone chain): how many
function BuildingsTM:hull(count)
	local XS, ZS, ORDER = self.HULL_X, self.HULL_Z, self.ORDER
	for n = 1, count do
		ORDER[n] = n
	end
	Toolbox.ClearTail(ORDER, count)
	table.sort(ORDER, function(a, b)
		return XS[a] < XS[b] or XS[a] == XS[b] and ZS[a] < ZS[b]
	end)
	local HX, HZ, size = self.HX, self.HZ, 0
	for pass = 1, 2 do
		local floor = size + 1
		for step = 1, count do
			local n = ORDER[pass == 1 and step or count + 1 - step]
			local x, z = XS[n], ZS[n]
			while size >= floor + 1 and cross(HX[size - 1], HZ[size - 1], HX[size], HZ[size], x, z) <= 0 do
				size = size - 1
			end
			size = size + 1
			HX[size], HZ[size] = x, z
		end
		size = size - 1 --the last is the first of the other half
	end
	if count == 1 then
		size = 1
	end
	for n = 1, size do
		XS[n], ZS[n] = HX[n], HZ[n]
	end
	Toolbox.ClearTail(XS, size)
	Toolbox.ClearTail(ZS, size)
	return size
end

--the line made again: the hull, the sides that face the enemy, the front points; a line line in the black box and the
--drawings if the front changed
function BuildingsTM:makeLine()
	self.lineDirty = false
	local baseX, baseZ = self:BaseCentre()
	local oldCount, changed, count = self.frontCount, false, 0
	local FX, FZ, FRONT = self.FRONT_X, self.FRONT_Z, self.FRONT_SIDE
	local function add(x, z)
		count = count + 1
		changed = changed or FX[count] ~= x or FZ[count] ~= z
		FX[count], FZ[count] = x, z
	end
	local size = 0
	if baseX then
		local enemyX, enemyZ, known = self:EnemyOf(baseX, baseZ)
		self.enemyX, self.enemyZ, self.enemyKnown = enemyX, enemyZ, known
		self.pointCount = self:linePoints(baseX, baseZ)
		size = self:hull(self.pointCount)
		local wayX, wayZ = enemyX - baseX, enemyZ - baseZ
		local length = math.max(math.sqrt(wayX * wayX + wayZ * wayZ), 1)
		wayX, wayZ = wayX / length, wayZ / length
		local XS, ZS = self.HULL_X, self.HULL_Z
		for k = 1, size >= 2 and size or 0 do
			local nextK = k % size + 1
			local sideX, sideZ = XS[nextK] - XS[k], ZS[nextK] - ZS[k]
			local side = math.max(math.sqrt(sideX * sideX + sideZ * sideZ), 1)
			FRONT[k] = (sideZ * wayX - sideX * wayZ) / side > FRONT_FACING --the outward normal: sideZ, -sideX
		end
		local start = 0 --the first side of the front: on a convex hull the sides of the front are one chain
		for k = 1, size >= 2 and size or 0 do
			if FRONT[k] and (start == 0 or not FRONT[(k - 2) % size + 1]) then
				start = k
			end
		end
		for step = 0, start > 0 and size - 1 or -1 do
			local k = (start + step - 1) % size + 1
			if not FRONT[k] then
				break
			end
			local nextK = k % size + 1
			if step == 0 then
				add(XS[k], ZS[k])
			end
			if nextK ~= start then
				add(XS[nextK], ZS[nextK])
			end
		end
	end
	self.hullCount = size
	Toolbox.ClearTail(FRONT, size)
	Toolbox.ClearTail(FX, count)
	Toolbox.ClearTail(FZ, count)
	self.frontCount = count
	if changed or count ~= oldCount then
		self:lineLine()
		self:drawFront() --DA CANCELLARE
		self:DrawDebug()
	end
end

--"[SGO bb] <frame> <team> line points=7 hull=5 front=3 enemy=4100,3900 known=yes"
function BuildingsTM:lineLine()
	if not DebugGM.BLACKBOX then
		return
	end
	local text = string.format(
		"points=%d hull=%d front=%d enemy=%d,%d known=%s",
		self.pointCount,
		self.hullCount,
		self.frontCount,
		self.enemyX,
		self.enemyZ,
		self.enemyKnown and "yes" or "mirror"
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "line", text)
end

--DA CANCELLARE (pandaro, order 36): the drawing of the front with markers is only for watching the games; it goes,
--with its call in makeLine, self.MARKS and DebugGM.LINES.front, when pandaro says so
--the front with markers on the map, for this client only (DebugGM.LINES.front): the old ones erased
function BuildingsTM:drawFront()
	if not DebugGM.LINES.front or not Spring.MarkerAddLine then
		return
	end
	local MARKS = self.MARKS
	for n = 1, #MARKS, 3 do
		Spring.MarkerErasePosition(MARKS[n], MARKS[n + 1], MARKS[n + 2], nil, true, nil, true)
	end
	Toolbox.ClearTail(MARKS, 0)
	local XS, ZS = self.FRONT_X, self.FRONT_Z
	for n = 1, self.frontCount do
		local y = Spring.GetGroundHeight(XS[n], ZS[n])
		MARKS[#MARKS + 1], MARKS[#MARKS + 2], MARKS[#MARKS + 3] = XS[n], y, ZS[n]
		Spring.MarkerAddPoint(XS[n], y, ZS[n], "front " .. self.teamId, true)
		if n > 1 then
			local lastY = Spring.GetGroundHeight(XS[n - 1], ZS[n - 1])
			Spring.MarkerAddLine(XS[n - 1], lastY, ZS[n - 1], XS[n], y, ZS[n], true)
		end
	end
end

--on the channel of BuildingsTM: the sides of the front as lines, the front points as points
function BuildingsTM:drawLine()
	local XS, ZS = self.FRONT_X, self.FRONT_Z
	local colour = Toolbox.COLOURS.red
	for n = 1, self.frontCount do
		self.map:DrawPoint({ x = XS[n], z = ZS[n] }, colour, "front " .. n, DebugGM.CHANNELS.buildingstm)
		if n > 1 then
			local A, B = { x = XS[n - 1], z = ZS[n - 1] }, { x = XS[n], z = ZS[n] }
			self.map:DrawLine(A, B, colour, nil, false, DebugGM.CHANNELS.buildingstm)
		end
	end
end
