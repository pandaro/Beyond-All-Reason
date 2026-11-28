local MAX_SITE_POINTS = 300 --the most points FindClosestBuildSite tries in one call
local MAX_SEARCHES_PER_FRAME = 2 --the most queue steps with a site search in one frame, for the whole team
local ZONE_REFERENCE_UNITS = { "armshltx", "corgant" } --a big building: a zone cell is good when it fits there
local ZONE_GROW_CELLS = 12 --the cells the economy zone grows by, when all its cells are full
local ZONE_MAX_TESTS = 200 --the most cells tested by one growth of the zone
local MAX_ZONE_POINTS = 60 --the most points ZoneSite tries in one call
local ZONE_CELL_FAILS = 2 --the failed searches before a cell is full for a building size
local MAX_ASSISTANTS = 4 --the most assistants on one construction

BuildingsHST = class(Module)

function BuildingsHST:Name()
	return "BuildingsHST"
end

function BuildingsHST:internalName()
	return "buildingshst"
end

function BuildingsHST:Scope()
	return "team"
end

function BuildingsHST:Init()
	self.DebugEnabled = false
	self.dontBuildRects = {}
	self.sketch = {}
	self.builders = {}
	self.roles = {}
	self.allyMex = {}
	self.trampledCells = {} --positions of the most trampled cells, TasksHST holds this table
	self.ownImmobile = {} --the own buildings, their mean position is CENTER
	self.rectOutsets = {} --the outsets of every unit name in CalculateRect, false for none
	self.checkRect = {} --the rectangle of the point that CheckBuildPos checks
	self.workers = {} --the BuildersBST of every builder, by builder ID: told when their job ends
	self.searchFrame = -1 --the frame of the searches counted in searches
	self.searches = 0 --the queue steps with a site search in searchFrame
	self.zone = nil --the economy zone: the good cells around the center, nearest first; built at the first use
	self.zoneState = {} --per cell index of the zone: the failed searches and fullness per building size
	self.zoneFrontier = {} --the cells next to the zone, not tested yet
	self.zoneSeen = {} --the cell indexes already queued or tested
	self.zoneOffsets = {} --per building size, the points of a cell, nearest to its center first
	self.zonePos = {} --the point that ZoneSite checks
	self:DontBuildOnMetalOrGeoSpots()

	-- Shared rectangle helper so we can test pure logic without spinning up AI.
	self.factoryRect = VFS.Include("common/stai_factory_rect.lua")
end

function BuildingsHST:GetFacing(p)
	local x = p.x
	local z = p.z
	local facing = 3
	local NSEW = "north"
	if math.abs(Game.mapSizeX - 2 * x) > math.abs(Game.mapSizeZ - 2 * z) then
		if 2 * x > Game.mapSizeX then
			facing = 3 --east
			NSEW = "est"
		else
			facing = 1 --weast
			NSEW = "west"
		end
	else
		if 2 * z > Game.mapSizeZ then
			facing = 2 --south
			NSEW = "south"
		else
			facing = 0 -- north
			NSEW = "north"
		end
	end
	return facing, NSEW
end

function BuildingsHST:PlansOverlap(position, unitName)
	local rect = { position = position, unitName = unitName }
	self:CalculateRect(rect)
	for i, plan in pairs(self.builders) do
		if self.ai.tool:RectsOverlap(rect, plan) then
			return true
		end
	end
	return false
end
-- keeps amphibious/hover cons from zigzagging from the water to the land too far
function BuildingsHST:LandWaterFilter(pos, unitTypeToBuild, builder)
	local builderName = builder:Name()
	local mtype = self.ai.armyhst.unitTable[builderName].mtype
	if mtype ~= "amp" and mtype ~= "hov" and not self.ai.armyhst.commanderList[builderName] then
		-- don't bother with units that aren't amphibious
		return true
	end
	local unitName = unitTypeToBuild:Name()
	if self.ai.armyhst.unitTable[unitName].extractsMetal > 0 or self.ai.armyhst.unitTable[unitName].buildOptions then
		-- leave mexes and factories alone
		return true
	end
	-- where is the con?
	local builderPos = builder:GetPosition()
	local water = self.ai.maphst:MobilityNetworkHere("shp", builderPos)
	-- is this a land or a water unit we're building?
	local waterBuildOrder = self.ai.armyhst.unitTable[unitName].needsWater
	-- if this is a movement from land to water or water to land, check the self.ai.tool:distance
	if water then
		if self.DebugEnabled then
			self:EchoDebug(builderName .. " is in water")
		end
	else
		if self.DebugEnabled then
			self:EchoDebug(builderName .. " is on land")
		end
	end
	if waterBuildOrder then
		if self.DebugEnabled then
			self:EchoDebug(unitName .. " would be in water")
		end
	else
		if self.DebugEnabled then
			self:EchoDebug(unitName .. " would be on land")
		end

	end
	if (water and not waterBuildOrder) or (not water and waterBuildOrder) then
		if self.DebugEnabled then
			self:EchoDebug("builder would traverse the shore to build " .. unitName)
		end
		local dist = self.ai.tool:distance(pos, builderPos)
		if dist > 250 then
			if self.DebugEnabled then
				self:EchoDebug("build too far away from shore to build " .. unitName)
			end
			return false
		else
			return true
		end
	else
		return true
	end
end

function BuildingsHST:GetBuildSpacing(unitTypeToBuild)
	local army = self.ai.armyhst
	local spacing = 100
	local un = unitTypeToBuild:Name()
	if army.factoryMobilities[un] then
		spacing = 100
	elseif army._mex_[un] then
		spacing = 50
	end
	return spacing
end

function BuildingsHST:DontBuildRectangle(x1, z1, x2, z2, unitID)
	x1 = math.ceil(x1)
	z1 = math.ceil(z1)
	x2 = math.ceil(x2)
	z2 = math.ceil(z2)
	table.insert(self.dontBuildRects, { x1 = x1, z1 = z1, x2 = x2, z2 = z2, unitID = unitID })
end

function BuildingsHST:DoBuildRectangleByUnitID(unitID)
	for i, rect in pairs(self.dontBuildRects) do
		if rect.unitID == unitID then
			table.remove(self.dontBuildRects, i)
		end
	end
end

function BuildingsHST:DontBuildOnMetalOrGeoSpots()
	for i, p in pairs(self.ai.maphst.allSpots) do
		self:DontBuildRectangle(p.x - 40, p.z - 40, p.x + 40, p.z + 40)
	end
end

function BuildingsHST:FindClosestBuildSite(unittype, bx, by, bz, minDist, maxDist, builder, recycledPos) -- returns Position
	local math_sin = math.sin
	local math_cos = math.cos
	local math_floor = math.floor
	local math_random = math.random

	maxDist = maxDist or 390
	minDist = minDist or 1
	if minDist < 1 then
		minDist = 1
	end
	local unitName = unittype:Name()
	if not self:depthFitsNear(unitName, bx, bz, maxDist) then
		self:EchoDebug("no ground with the water depth of", unitName, "near", bx, bz)
		return
	end

	local twicePi = math.pi * 2
	local spacing = self:siteSpacing(unitName)
	local maxX, maxZ = Game.mapSizeX, Game.mapSizeZ
	self:EchoDebug("maxDist", maxDist)
	local step = (maxDist - minDist) / 100
	local maxtest = step > 10 and step or 10
	local checkpos = recycledPos or {}
	local points = 0
	for radius = minDist, maxDist, maxtest do
		local ringPoints = math_floor(twicePi * radius / spacing) --the points of this ring, spacing apart
		if ringPoints < 1 then
			ringPoints = 1
		end
		local angleInc = twicePi / ringPoints
		local initAngle = math_random() * twicePi
		for n = 0, ringPoints - 1 do
			if points >= MAX_SITE_POINTS then
				self:EchoDebug("no site for", unitName, "in", points, "points, up to radius", radius)
				return
			end
			points = points + 1
			local angle = initAngle + n * angleInc
			local x = bx + radius * math_cos(angle)
			local z = bz + radius * math_sin(angle)
			if x < 0 then
				x = 0
			elseif x > maxX then
				x = maxX
			end
			if z < 0 then
				z = 0
			elseif z > maxZ then
				z = maxZ
			end
			local y = map:GetGroundHeight(x, z)
			checkpos.x = x
			checkpos.y = y
			checkpos.z = z
			local check, px, py, pz = self:CheckBuildPos(checkpos, unittype, builder)
			if check then
				checkpos.x = px
				checkpos.y = py
				checkpos.z = pz
				return checkpos
			end
		end
	end
end

function BuildingsHST:siteSpacing(unitName) --elmos between two points tried on a ring: the width of the building
	local utable = self.ai.armyhst.unitTable[unitName]
	return math.max(utable.xsize, utable.zsize) * 8
end

function BuildingsHST:depthFits(unitName, y) --unitName can be built at the water depth over the ground height y
	local utable = self.ai.armyhst.unitTable[unitName]
	local depth = -y
	return depth >= utable.minWaterDepth and depth <= utable.maxWaterDepth
end

function BuildingsHST:depthFitsNear(unitName, x, z, range) --false when no ground within range of x, z fits depthFits
	local utable = self.ai.armyhst.unitTable[unitName]
	local reach = range + math.max(utable.xsize, utable.zsize) * 4 --the footprint of a building at range sticks out of it
	local lowest, highest = self.ai.maphst:HeightsNear(x, z, reach)
	if not lowest then
		return true
	end
	return -lowest >= utable.minWaterDepth and -highest <= utable.maxWaterDepth
end

function BuildingsHST:CanBuildHere(unittype, x, y, z) -- returns boolean
	local newX, newY, newZ = Spring.Pos2BuildPos(unittype:ID(), x, y, z)
	local buildable = Spring.TestBuildOrder(unittype:ID(), newX, newY, newZ, 1) --TODO check if it really necessary

	if self.DebugEnabled then
		self:EchoDebug("canbuildhere", unittype:Name(), newX, newY, newZ, buildable)
	end
	if buildable == 0 then
		buildable = false
	end
	return buildable, newX, newY, newZ
end

function BuildingsHST:CheckBuildPos(pos, unitTypeToBuild, builder) --true and the build position; cheapest checks first
	if not pos then
		return
	end
	local unitName = unitTypeToBuild:Name()
	if not self:depthFits(unitName, pos.y) then
		self:EchoDebug("blocked by the water depth")
		return
	end
	if not self.ai.gridhst:isInMap(pos) then
		return
	end
	local rect = self.checkRect
	rect.position = pos
	rect.unitName = unitName
	rect.x1, rect.z1, rect.x2, rect.z2 = nil, nil, nil, nil
	self:CalculateRect(rect)
	-- don't build where you shouldn't (metal spots, geo spots, factory lanes)
	for i, dont in pairs(self.dontBuildRects) do
		if self.ai.tool:RectsOverlap(rect, dont) then
			self:EchoDebug("blocked by a dontBuildRect")
			return
		end
	end
	-- don't build on top of current build orders
	for i, plan in pairs(self.builders) do
		if self.ai.tool:RectsOverlap(rect, plan) then
			self:EchoDebug("blocked by a plan")
			return
		end
	end
	-- is it too far away from an amphibious constructor?
	if not self:LandWaterFilter(pos, unitTypeToBuild, builder) then
		self:EchoDebug("blocked by a land/water filter")
		return
	end
	-- sanity check: is it REALLY possible to build here?
	local range = self:GetBuildSpacing(unitTypeToBuild)
	local neighbours = game:getUnitsInCylinder(pos, range) --security distance between buildings prevent units stuck --TODO refine and TEST
	for idx, unitID in pairs(neighbours) do
		local neighbourName = self.game:GetUnitByID(unitID):Name()
		local mobile = self.ai.armyhst.unitTable[neighbourName].speed > 0
		if not mobile and unitName ~= neighbourName then
			self:EchoDebug("blocked by a building")
			return
		end
	end
	local buildable, px, py, pz = self:CanBuildHere(unitTypeToBuild, pos.x, pos.y, pos.z)
	if not buildable then
		if self.DebugEnabled then
			self:EchoDebug("not buildable here", unitName, pos.x, pos.y, pos.z, px, py, pz)
		end
		return
	end
	-- don't build where the builder can't go
	if not self.ai.maphst:UnitCanGoHere(builder, pos) then
		self:EchoDebug("blocked by unitCanGoHere")
		return
	end
	return true, px, py, pz
end

function BuildingsHST:searchPosNearCategories(utype, builder, minDist, maxDist, categories, neighbours, number)
	if not categories then
		return
	end
	self:EchoDebug(categories, "search pos near categories")
	local army = self.ai.armyhst
	local builderName = builder:Name()
	local unitName = utype:Name()
	local p = {}
	maxDist = maxDist or 390
	if type(maxDist) == "string" then
		maxDist = army.unitTable[builderName][maxDist]
	end
	local supports = self:supportUnits(builder, categories)
	for index = 1, #supports do
		local unit = self.game:GetUnitByID(supports[index])
		local bx, by, bz = unit:GetRawPos()
		if
			self:depthFitsNear(unitName, bx, bz, maxDist)
			and (not neighbours or not self:unitsNearCheck(bx, by, bz, maxDist, number, neighbours))
		then
			local position = self:FindClosestBuildSite(utype, bx, by, bz, minDist, maxDist, builder, p)
			if position then
				return position
			end
		end
	end
end

function BuildingsHST:supportUnits(builder, categories) --the own units of categories, once each, nearest first
	local army = self.ai.armyhst
	local builderID = builder:ID()
	local supports = {}
	local distances = {}
	for i, cat in pairs(categories) do
		for name, _ in pairs(army[cat]) do
			local units = self.game:GetTeamUnitsByDefs(self.ai.id, army.unitTable[name].defId)
			for index, uID in pairs(units) do
				if not distances[uID] then
					local dist = self.game:GetUnitSeparation(uID, builderID)
					if dist then
						distances[uID] = dist
						supports[#supports + 1] = uID
					end
				end
			end
		end
	end
	table.sort(supports, function(a, b)
		return distances[a] < distances[b]
	end)
	return supports
end

function BuildingsHST:searchPosInList(utype, builder, minDist, maxDist, list, neighbours, number)

	if self.DebugEnabled then
		self:EchoDebug("search pos in list for", utype:Name())
	end
	local maxDist = maxDist or 390
	local d = math.huge
	local p
	local tmpDist
	local tmpPos = {}
	if not list then
		return
	end
	for index, pos in pairs(self.ai.tool:sortByDistance(builder:GetPosition(), list)) do
		if
			self:depthFitsNear(utype:Name(), pos.x, pos.z, maxDist)
			and (not neighbours or not self:unitsNearCheck(pos.x, pos.y, pos.z, maxDist, number, neighbours))
		then
			tmpPos = self:FindClosestBuildSite(utype, pos.x, pos.y, pos.z, minDist, maxDist, builder, tmpPos)
			if tmpPos and tmpPos.x then
				if self.DebugEnabled then
					self:EchoDebug("found Position in list at: ", tmpPos.x, tmpPos.z, "for", utype:Name())
				end
				return tmpPos

			end
		end
	end
end

function BuildingsHST:BuildNearNano(builder, utype, minDist, maxDist)
	minDist = minDist or 50
	maxDist = maxDist or 390
	local nanoCount, nanos = self.ai.tool:countFinished({ "_nano_" })
	for i, id in pairs(nanos) do
		local nanoUnit = game:GetUnitByID(id)
		-- 		local nanoPos = nanoUnit:GetPosition()
		local bx, by, bz = nanoUnit:GetRawPos()
		-- 		local p = self:ClosestBuildSpot(builder, nanoPos, utype, 10, nil, nil, maxDist)
		local p = self:FindClosestBuildSite(utype, bx, by, bz, nil, maxDist, builder)
		if p then
			if self.DebugEnabled then
				self:EchoDebug("found Position for near nano hotspot at: " .. p.x .. " " .. p.z)
			end
		end
	end
end

function BuildingsHST:unitsNearCheck(x, y, z, range, number, targets)
	if not range or not x then
		return
	end
	number = number or 1
	local counter = 0
	for i, target in pairs(targets) do
		for builder, project in pairs(self.builders) do
			if
				not project.unitID and project.unitName == target
				or (self.ai.armyhst[target] and self.ai.armyhst[target][project.unitName])
			then
				if
					self.ai.tool:RawDistance(project.position.x, project.position.y, project.position.z, x, y, z)
					< range
				then
					counter = counter + 1
					if counter >= number then
						self:EchoDebug(" block by a project", counter, project.unitName)
						return true
					end
				end
			end
		end
	end
	local neighbours = self.game:getUnitsInCylinder({ x = x, z = z }, range)
	if not neighbours then
		return false
	end
	for idx, unitID in pairs(neighbours) do
		local unitName = self.game:GetUnitByID(unitID):Name()
		for i, target in pairs(targets) do
			if unitName == target or (self.ai.armyhst[target] and self.ai.armyhst[target][unitName]) then
				counter = counter + 1
				if counter >= number then
					self:EchoDebug(" block by a building", counter, unitName)
					return true
				end
			end
		end
	end
	return
end

function BuildingsHST:CheckForDuplicates(unitName)
	if unitName == nil then
		return true
	end
	local utable = self.ai.armyhst.unitTable[unitName]
	local isFactory = self.ai.armyhst.factoryMobilities[unitName]
	self:EchoDebug("looking for duplicate plan for ", unitName)
	for i, plan in pairs(self.builders) do
		local factoryPlanned = self.ai.armyhst.factoryMobilities[plan.unitName]
		if isFactory and factoryPlanned then
			return true
		end
		if plan.unitName == unitName then
			return true
		end
	end
	self:EchoDebug("looking for duplicate construction for ", unitName)
	for unitID, construct in pairs(self.sketch) do
		if construct.unitName == unitName then
			self:EchoDebug("there is already one of this")
			return true
		end
	end
	return false
end

function BuildingsHST:UnitCreated(unit, unitDefId, teamId, builderID)
	if teamId == self.ai.id and UnitDefs[unitDefId].speed == 0 then
		self.ownImmobile[unit:ID()] = unitDefId
	end
	self:getCenter()
	local unitName = unit:Name()
	local position = unit:GetPosition()
	local unitID = unit:ID()
	local planned = false
	local project = self.builders[builderID]
	if project and project.unitName == unitName and self.ai.tool:PositionWithinRect(position, project) then
		self:EchoDebug(project.builderName, " began constructing ", unitName)
		if self.ai.armyhst.unitTable[unitName].speed == 0 then
			self:DontBuildRectangle(project.x1, project.z1, project.x2, project.z2, unitID)
		end
		project.frame = self.game:Frame()
		project.unitID = unitID
		self.sketch[unitID] = project
		self.builders[builderID] = project
		planned = true
	end
	if not planned and self.ai.armyhst.unitTable[unitName].speed == 0 then
		-- for when we're restarting the AI, or other contingency
		local rect = { position = position, unitName = unitName }
		self:CalculateRect(rect)
		self:DontBuildRectangle(rect.x1, rect.z1, rect.x2, rect.z2, unitID)
	end
end

function BuildingsHST:MyUnitBuilt(unit)
	local unitID = unit:ID()
	local done = self.sketch[unitID]
	if done then
		self:EchoDebug(done.builderName, done.builderID, " completed ", done.unitName, unitID)
		self:ClearMyProjects(done.builderID)
		self:JobEnded(done)
	end
end

function BuildingsHST:JobEnded(project) --the builder and the assistants of a project get their next job at once
	local worker = self.workers[project.builderID]
	if worker then
		worker:JobDone()
	end
	if project.assistants then
		for assistantID in pairs(project.assistants) do
			worker = self.workers[assistantID]
			if worker then
				worker:JobDone()
			end
		end
	end
end

function BuildingsHST:UnitDead(unit)
	local unitID = unit:ID()
	self.ownImmobile[unitID] = nil
	self:getCenter()
	local sketch = self.sketch[unitID]
	if sketch then
		self:ClearMyProjects(sketch.builderID)
		self:JobEnded(sketch)
	end
	self:DoBuildRectangleByUnitID(unitID)
	self:ZoneCellFreed(unit)
end

function BuildingsHST:GetCenter() --CENTER: the mean of the own buildings; with none, the commander position; with no commander, the last CENTER
	if self.buildingsCenter then
		return self.CENTER
	end
	local commander = game:GetUnitByID(self.commanderID) --nil without a registered commander
	local x, y, z
	if commander then
		x, y, z = commander:GetRawPos()
	end
	if x then
		self.CENTER = self.CENTER or {}
		self.CENTER.x = x
		self.CENTER.y = y
		self.CENTER.z = z
	end
	return self.CENTER
end

function BuildingsHST:getCenter() --the mean position of the own buildings in CENTER, if there are any; buildingsCenter says if there are
	local x, y, z = 0, 0, 0
	local count = 0
	for uid in pairs(self.ownImmobile) do
		local u = game:GetUnitByID(uid)
		local ux, uy, uz = u:GetRawPos()
		if ux then
			x = x + ux
			y = y + uy
			z = z + uz
			count = count + 1
		end
	end
	self.buildingsCenter = count > 0
	if count == 0 then
		return
	end
	self.CENTER = self.CENTER or {}
	self.CENTER.x = x / count
	self.CENTER.y = y / count
	self.CENTER.z = z / count
end

function BuildingsHST:ClearMyProjects(builderID)
	self.sketch[builderID] = nil
	for id, sketch in pairs(self.sketch) do
		if sketch.builderID == builderID then
			self.sketch[id] = nil
			break
		end
	end
	self.builders[builderID] = nil
end

function BuildingsHST:GetMyProject(builderID)
	local builder = self.builders[builderID]
	local sketch = nil
	if builder then
		sketch = self.sketch[builder.unitID]
	end
	return builder, sketch
end

function BuildingsHST:NewPlan(unitName, position, builderID, builderName)
	if self.DebugEnabled then
		self:EchoDebug(builderName, " plans to build ", unitName .. " at ", position.x, position.z)
	end
	local plan = { unitName = unitName, position = position, builderID = builderID, builderName = builderName }
	self:CalculateRect(plan)
	self.builders[builderID] = plan
end

function BuildingsHST:CalculateFactoryLane(rect)
	local unitName = rect.unitName
	local position = rect.position
	local outX = self.ai.armyhst.unitTable[unitName].xsize * 6
	local outZ = self.ai.armyhst.unitTable[unitName].zsize * 6
	local tall = outZ * 10
	local facing = self:GetFacing(position)
	if facing == 0 then
		rect.x1 = position.x - outX
		rect.x2 = position.x + outX
		rect.z1 = position.z - outZ
		rect.z2 = position.z + tall
	elseif facing == 2 then
		rect.x1 = position.x - outX
		rect.x2 = position.x + outX
		rect.z1 = position.z - tall
		rect.z2 = position.z + outZ
	elseif facing == 1 then
		rect.x1 = position.x - outX
		rect.x2 = position.x + tall
		rect.z1 = position.z - outZ
		rect.z2 = position.z + outZ
	elseif facing == 3 then
		rect.x1 = position.x - tall
		rect.x2 = position.x + outX
		rect.z1 = position.z - outZ
		rect.z2 = position.z + outZ
	end
end

function BuildingsHST:CalculateRect(rect)
	local unitName = rect.unitName
	local unitTable = self.ai.armyhst.unitTable
	local outsets = self.rectOutsets[unitName]
	if outsets == nil then
		outsets = self.factoryRect.getOutsets(unitName, unitTable, self.ai.armyhst.factoryExitSides) or false
		self.rectOutsets[unitName] = outsets
	end

	-- Known exit side -> factory lane handling
	if
		not outsets
		and self.ai.armyhst.factoryExitSides[unitName] ~= nil
		and self.ai.armyhst.factoryExitSides[unitName] ~= 0
	then
		self:CalculateFactoryLane(rect)
		return
	end

	-- Default / factory apron path.
	local position = rect.position
	local outX = outsets and outsets.outX
	local outZ = outsets and outsets.outZ
	if not outX or not outZ then
		return
	end
	rect.x1 = position.x - outX
	rect.z1 = position.z - outZ
	rect.x2 = position.x + outX
	rect.z2 = position.z + outZ
end

function BuildingsHST:RoleCounter(builderName, targetRole)
	local counter = 0
	local globalCount = 0
	local roleCount = 0
	local nameCount = 0
	for id, role in pairs(self.roles) do
		globalCount = globalCount + 1
		if role.builderName == builderName and role.role == targetRole then
			counter = counter + 1
		end
		if role.builderName == builderName then
			nameCount = nameCount + 1
		end
		if role.role == targetRole then
			roleCount = roleCount + 1
		end

	end
	return counter, nameCount, roleCount, globalCount
end

function BuildingsHST:SetRole(builderID)
	local builder = game:GetUnitByID(builderID)
	local name = builder:Name()
	local role = nil
	if self.ai.armyhst.commanderList[name] then
		local _, _, roleCount, _ = self:RoleCounter(nil, "eco")
		local _, _, expandCount, _ = self:RoleCounter(nil, "expand")
		--if roleCount < 1 then
		if
			self.ai.tool:countFinished({ "_nano_" }, self.ai.teamID) == 0
			and self.ai.tool:countMyUnit({ "_nano_" }) == 1
		then
			role = "assist"
		elseif self.ai.tool:countFinished({ "_nano_" }, self.ai.teamID) == 0 then
			role = "starter"
		elseif roleCount >= 1 and expandCount >= 3 then
			role = "assist"
		elseif roleCount >= 1 then
			role = "expand"
		else
			role = "default"
		end
	elseif self.ai.armyhst.unitTable[name].techLevel == 4 then
		if self.roles[builderID] then
			role = self.roles[builderID].role
		elseif self:RoleCounter(name, "expand") < 1 then
			role = "expand"
		elseif self:RoleCounter(name, "eco") < 1 then
			role = "eco"
		elseif self:RoleCounter(name, "expand") < 2 then
			role = "expand"
		elseif self:RoleCounter(name, "support") < 1 then
			role = "support"
		elseif self:RoleCounter(name, "metalMaker") < 1 then
			role = "metalMaker"
		elseif self:RoleCounter(name, "default") < 1 then
			role = "default"
		else
			if math.random() < 0.6 then
				role = "expand"
			else
				role = "support"
			end
		end
	else
		if self.roles[builderID] then
			role = self.roles[builderID].role
		elseif self:RoleCounter(name, "eco") < 1 then
			role = "eco"
		elseif self:RoleCounter(name, "expand") < 3 then
			role = "expand"
		elseif self:RoleCounter(name, "nano") < 1 then
			role = "nano"
		elseif self:RoleCounter(name, "support") < 1 then
			role = "support"
		elseif self:RoleCounter(name, "default") < 1 then
			role = "default"

		else
			if math.random() < 0.6 then
				role = "expand"
			else
				role = "support"
			end
		end
	end
	self.roles[builderID] = {
		role = role,
		builderName = builder:Name(),
	}
	return role
end

function BuildingsHST:NearestBuilderRole(unit, targetRole)
	local unitPos = unit:GetPosition()
	local bestDist = math.huge
	local bestBuilder
	for id, role in pairs(self.ai.buildingshst.roles) do
		local targetUnit = game:GetUnitByID(id)
		local targetPos = targetUnit:GetPosition()
		if not targetRole or targetRole == role.role then
			if self.ai.maphst:UnitCanGoHere(unit, targetPos) then
				local d = self.ai.tool:DISTANCE(unitPos, targetPos)
				if d < bestDist then
					bestDist = d
					bestBuilder = id
				end
			end
		end
	end
	return bestBuilder
end

function BuildingsHST:VisualDBG()

	if not self.ai.drawDebug then
		return
	end
	local ch = 8
	map:EraseAll(ch)
	local colours = {
		starter = { 1, 1, 0, 1 },
		default = { 1, 0, 0, 1 },
		eco = { 0, 1, 0, 1 },
		support = { 0, 0, 1, 1 },
		expand = { 0, 1, 1, 1 },
	}

	for id, role in pairs(self.roles) do
		local builder = game:GetUnitByID(id)

		builder:EraseHighlight(nil, nil, ch)
		builder:DrawHighlight(colours[role.role], role.role, ch)
	end
	map:DrawPoint(self:GetCenter(), { 1, 1, 1, 1 }, "BASE", ch)
	for i, sketch in pairs(self.sketch) do
		map:DrawRectangle(
			{ x = sketch.x1, y = 0, z = sketch.z1 },
			{ x = sketch.x2, y = 0, z = sketch.z2 },
			{ 1, 0, 1, 1 },
			nil,
			true,
			ch
		)
	end
	for i, rect in pairs(self.dontBuildRects) do
		map:DrawRectangle(
			{ x = rect.x1, y = 0, z = rect.z1 },
			{ x = rect.x2, y = 0, z = rect.z2 },
			{ 1, 0, 0, 1 },
			nil,
			true,
			ch
		)
	end
end

function BuildingsHST:ClosestFreeMex(unittype, builder, position) --get the closest free metal spot for the request unittype
	position = position or builder:GetPosition()
	local layer, net = self.ai.maphst:MobilityOfUnit(builder)
	local uname = unittype:Name()
	local spotPosition = true
	if not layer or not net then
		return
	end
	local sortlist = self.ai.tool:sortByDistance(position, self.ai.maphst.networks[layer][net].metals)
	local CELL
	for index, spot in pairs(sortlist) do
		spotPosition = true
		if spotPosition and not self:PlansOverlap(spot, uname) then
			self:EchoDebug(spot.x, spot.z, "dont overlap")
		else
			self:EchoDebug(spot.x, spot.z, "reject cause Plans Overlap")
			spotPosition = false
		end
		if spotPosition and map:CanBuildHere(unittype, spot) then
			self:EchoDebug(spot.x, spot.z, "is buildable")
		else
			self:EchoDebug(spot.x, spot.z, "reject cause CANTBUILDHERE")
			spotPosition = false
		end

		CELL = self.ai.gridhst:GetCell(spot, self.ai.loshst.ENEMY)
		if spotPosition and (not CELL or CELL.ENEMY == 0) then
			self:EchoDebug(spot.x, spot.z, "no enemy")
		else
			self:EchoDebug(spot.x, spot.z, "reject cause ENEMY")
			spotPosition = false
		end
		if spotPosition and self.ai.targethst:IsSafeCell(spot, builder) then
			self:EchoDebug(spot.x, spot.z, "is safe")
		else
			self:EchoDebug(spot.x, spot.z, "reject cause NOTSAFE")
			spotPosition = false
		end

		if spotPosition and self.ai.maphst:UnitCanGoHere(builder, spot) then
			self:EchoDebug(spot.x, spot.z, "is reachable")
		else
			self:EchoDebug(spot.x, spot.z, "reject cause CANT GO HERE")
			spotPosition = false
		end
		if spotPosition == true then
			return spot
		end
	end
end

function BuildingsHST:UnitMexMoveTest(testUnit) --check how many time a unit(i chose commander) walk on a CELL, the analisy is from cell to cell foreach cell, CAUTION is heavy computable
	self:EchoDebug("UnitMexMoveTest  START")
	local counter = 0
	local testUnitName = testUnit.unit:Internal():Name()
	local testUnitPos = testUnit.unit:Internal():GetPosition()
	local ttt = { trampled = 0 }
	local first, firstX, firstZ
	local wpos, wposX, wposZ
	local waypoints
	local total = 0
	self.TRAMPLED = {} --how many times each cell is trampled by non-flying units
	for X = 1, self.ai.gridhst.gridSideX do
		self.TRAMPLED[X] = {}
		for Z = 1, self.ai.gridhst.gridSideZ do
			self.TRAMPLED[X][Z] = 0
		end
	end
	for index1, POS1 in pairs(self.ai.maphst.METALS) do
		waypoints = self.ai.maphst:getPath(testUnitName, testUnitPos, POS1, true)
		if waypoints then
			counter = counter + 1
			first = table.remove(waypoints)

			for i, v in pairs(waypoints) do
				firstX, firstZ = self.ai.gridhst:PosToGrid(first)
				wpos = table.remove(waypoints)
				wposX, wposZ = self.ai.gridhst:PosToGrid(wpos)
				if firstX ~= wposX or firstZ ~= wposZ then
					self.TRAMPLED[firstX][firstZ] = self.TRAMPLED[firstX][firstZ]
						+ (
								2
								+ (
									self.ai.tool:distance(wpos, self.ai.maphst.elmoMapCenter)
									/ self.ai.maphst.elmoMapMaxCenterDistance
								)
							)
							* (1 - (self.ai.tool:distance(testUnitPos, POS1) / self.ai.maphst.elmoMapMaxDistance))
					total = total + 1

					ttt.trampled = math.max(ttt.trampled, self.TRAMPLED[firstX][firstZ])
					first = wpos
				end
			end
		end

	end
	local sum = 0
	local count = 0
	local average = 0
	for X = 1, self.ai.gridhst.gridSideX do --numeric loops keep the cell order
		for Z = 1, self.ai.gridhst.gridSideZ do
			if self.TRAMPLED[X][Z] > 0 then

				sum = sum + self.TRAMPLED[X][Z]
				count = count + 1
			end
		end
	end
	average = sum / count
	self:EchoDebug("average trampled", average)
	for X = 1, self.ai.gridhst.gridSideX do
		for Z = 1, self.ai.gridhst.gridSideZ do
			if self.TRAMPLED[X][Z] < average * 1.5 then
				self.TRAMPLED[X][Z] = nil
			else
				table.insert(self.trampledCells, self.ai.gridhst.CELLS[self.ai.gridhst:GridToIndex(X, Z)].POS)
			end

		end
	end
	if self.DebugEnabled then
		self:EchoDebug(counter, "mobility commander evalutated:", "most trampled", ttt.trampled, "average", average)
	end
end

--[[
function BuildingsHST:BuildNearNano(builder, utype)
-- 	self:EchoDebug("looking for spot near nano hotspots")
-- 	local nanoHots = self.ai.nanohst:GetHotSpots()
-- 	if nanoHots then
-- 		self:EchoDebug("got " .. #nanoHots .. " nano hotspots")
-- 		local hotRadius = self.ai.nanohst:HotBuildRadius()
-- 		for i = 1, #nanoHots do
-- 			local hotPos = nanoHots[i]
-- 			-- find somewhere within hotspot
-- 			local p = self:ClosestBuildSpot(builder, hotPos, utype, 10, nil, nil, hotRadius)
-- 			if p then
-- 				self:EchoDebug('found Position for near nano hotspot at: ' .. hotPos.x ..' ' ..hotPos.z)
-- 				return p
-- 			end
-- 		end
-- 	end
	return self:BuildNearLastNano(builder, utype)
end

function BuildingsHST:BuildNearLastNano(builder, utype)
	self:EchoDebug("looking for spot near last nano")
	local p = nil
	if self.ai.lastNanoBuild then
		self:EchoDebug('found position near last nano')
		-- find somewhere at most 400 away
		p = self:ClosestBuildSpot(builder, self.ai.lastNanoBuild, utype, 30, nil, nil, 400)
	end
	return p
end
]]

-- SEARCH BUDGET

function BuildingsHST:SearchAllowed() --true when the team can still search a site in this frame, and counts it
	local f = self.game:Frame()
	if f ~= self.searchFrame then
		self.searchFrame = f
		self.searches = 0
	end
	if self.searches >= MAX_SEARCHES_PER_FRAME then
		return false
	end
	self.searches = self.searches + 1
	return true
end

-- BUILDERS AND ASSISTANTS

function BuildingsHST:AddWorker(builderID, worker)
	self.workers[builderID] = worker
end

function BuildingsHST:RemoveWorker(builderID) --a dead builder leaves the workers and every assistance
	self.workers[builderID] = nil
	for unitID, sketch in pairs(self.sketch) do
		if sketch.assistants then
			sketch.assistants[builderID] = nil
		end
	end
end

function BuildingsHST:AssistTarget(builder, builderID, pos) --the construction in progress worth assisting most, its unit ID
	local bestID
	local bestScore = 0
	local unitTable = self.ai.armyhst.unitTable
	for unitID, sketch in pairs(self.sketch) do
		if sketch.unitID == unitID and sketch.builderID ~= builderID then
			sketch.assistants = sketch.assistants or {}
			local count = 0
			for _ in pairs(sketch.assistants) do
				count = count + 1
			end
			if count < MAX_ASSISTANTS then
				local dist = self.ai.tool:distance(pos, sketch.position)
				local score = unitTable[sketch.unitName].metalCost / (1 + dist / 500)
				if score > bestScore and self.ai.maphst:UnitCanGoHere(builder, sketch.position) then
					bestScore = score
					bestID = unitID
				end
			end
		end
	end
	if bestID then
		self.sketch[bestID].assistants[builderID] = true
	end
	return bestID
end

-- ECONOMY ZONE: the cells of the grid where a big building fits, grown from the center of the base

function BuildingsHST:ZoneReference() --the unit def ID of the big building that tests the cells
	if self.zoneReference ~= nil then
		return self.zoneReference
	end
	self.zoneReference = false
	for i, name in ipairs(ZONE_REFERENCE_UNITS) do
		if UnitDefNames[name] then
			self.zoneReference = UnitDefNames[name].id
			break
		end
	end
	return self.zoneReference
end

function BuildingsHST:ZoneCellGood(cell) --a big building fits in the middle of the cell
	local defID = self:ZoneReference()
	if not defID then
		return false
	end
	local p = cell.POS
	return Spring.TestBuildOrder(defID, p.x, p.y, p.z, 0) > 0
end

function BuildingsHST:ZoneQueue(X, Z) --queue the cell X, Z for the growth of the zone, once
	local grid = self.ai.gridhst
	if not grid:IsCellInGrid(X, Z) then
		return
	end
	local index = grid:GridToIndex(X, Z)
	if self.zoneSeen[index] then
		return
	end
	self.zoneSeen[index] = true
	self.zoneFrontier[#self.zoneFrontier + 1] = grid.CELLS[index]
end

function BuildingsHST:ZoneStart() --the zone begins at the cell of the center of the base
	local center = self:GetCenter()
	if not center then
		return
	end
	local start = self.ai.gridhst:PosToCell(center)
	if not start then
		return
	end
	self.zone = {}
	self:ZoneQueue(start.X, start.Z)
	self.zoneStartIndex = start.INDEX
	self:ZoneGrow()
end

function BuildingsHST:ZoneGrow() --add up to ZONE_GROW_CELLS good cells, the frontier nearest to the start first
	local added = 0
	local tests = 0
	while #self.zoneFrontier > 0 and added < ZONE_GROW_CELLS and tests < ZONE_MAX_TESTS do
		local cell = table.remove(self.zoneFrontier, 1)
		tests = tests + 1
		local good = self:ZoneCellGood(cell)
		if good then
			self.zone[#self.zone + 1] = cell
			self.zoneState[cell.INDEX] = {}
			added = added + 1
		end
		if good or cell.INDEX == self.zoneStartIndex then
			self:ZoneQueue(cell.X + 1, cell.Z)
			self:ZoneQueue(cell.X - 1, cell.Z)
			self:ZoneQueue(cell.X, cell.Z + 1)
			self:ZoneQueue(cell.X, cell.Z - 1)
		end
	end
	self:EchoDebug("zone grows by", added, "cells in", tests, "tests, now", #self.zone)
	return added
end

function BuildingsHST:ZoneOffsets(spacing) --the points of a cell for a building of this size, nearest to the center first
	local offsets = self.zoneOffsets[spacing]
	if offsets then
		return offsets
	end
	offsets = {}
	local half = self.ai.gridhst.gridSizeHalf - spacing / 2
	if half < 0 then
		half = 0
	end
	for dx = -half, half, spacing do
		for dz = -half, half, spacing do
			offsets[#offsets + 1] = { x = dx, z = dz, d = dx * dx + dz * dz }
		end
	end
	table.sort(offsets, function(a, b)
		return a.d < b.d
	end)
	self.zoneOffsets[spacing] = offsets
	return offsets
end

function BuildingsHST:ZoneSite(utype, builder) --a build position in the economy zone, nearest cell first; nil if none
	if not self.zone then
		self:ZoneStart()
		if not self.zone then
			return
		end
	end
	local spacing = self:siteSpacing(utype:Name())
	local offsets = self:ZoneOffsets(spacing)
	local checkpos = self.zonePos
	local points = 0
	local open = 0
	for i = 1, #self.zone do
		local cell = self.zone[i]
		local state = self.zoneState[cell.INDEX]
		if (state[spacing] or 0) < ZONE_CELL_FAILS then
			open = open + 1
			for o = 1, #offsets do
				if points >= MAX_ZONE_POINTS then
					return
				end
				points = points + 1
				local offset = offsets[o]
				checkpos.x = cell.POS.x + offset.x
				checkpos.z = cell.POS.z + offset.z
				checkpos.y = map:GetGroundHeight(checkpos.x, checkpos.z)
				local check, px, py, pz = self:CheckBuildPos(checkpos, utype, builder)
				if check then
					return { x = px, y = py, z = pz }
				end
			end
			state[spacing] = (state[spacing] or 0) + 1
		end
	end
	if open == 0 then
		self:ZoneGrow() --every cell is full for this size: the zone opens the next cells, used from the next search
	end
end

function BuildingsHST:ZoneCellFreed(unit) --a building lost frees its cell of the zone for every size
	local pos = unit:GetPosition()
	if not pos or not self.zone then
		return
	end
	local cell = self.ai.gridhst:PosToCell(pos)
	if cell and self.zoneState[cell.INDEX] then
		self.zoneState[cell.INDEX] = {}
	end
end
