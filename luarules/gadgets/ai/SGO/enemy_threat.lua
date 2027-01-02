shard_include("toolbox")
shard_include("debug_gm")
shard_include("schedule")
shard_include("faction_lists")
shard_include("air_switch")

--where the enemies shoot, in metal, by the layer they hit, methods of EnemyAM: the buildings by the events, the mobile
--enemies in the steps of UpdateThreat, a turn of its own in the calendar (ai.lua). A building fires at a cell if the centre
--is within its true range and TOWER_MARGIN of where it stands (order 138, pandaro); a mobile enemy by whole cells, rounded up

local LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
--elmos: the median of the longest weapon of BAR's armed mobiles is 600 in the air and submerged, 620 to 625 on the ground
local UNKNOWN_RANGE = 600 --@tune 300 1200
local TOWER_MARGIN = 1.1 --times the range of a building (pandaro)
EnemyAM.UNKNOWN_RANGE = UNKNOWN_RANGE --the range of a dot of the radar, read by ControlAM too
EnemyAM.TOWER_MARGIN = TOWER_MARGIN --how far the army stands from a tower (TacticTM:outOfTowers)
--THREAT_MOBILE is made again a layer a step, a step every Schedule.STEP frames: with 1000 mobile enemies all over a
--12288 x 12288 map, all of them in one step take 4.5 ms. S is the first, in the step of the grouping: the cheapest
local TURNS = { "S", "G", "A", "W" } ---@type string[]
local CHANNEL = DebugGM.CHANNELS.enemyam ---@type integer of the drawings
--added to a step of a road into a cell with only mobile enemies that shoot there (RoadCosts; a straight step is 12)
local AVOID_COST = 60 --@tune 24 240
EnemyAM.AVOID_COST = AVOID_COST

function EnemyAM:initThreat()
	self.THREAT_STATIC = Toolbox.NewThreat(self.ai.gridgm) --the buildings, by the events
	self.REACH_CELLS = {} ---@type integer[] of fireCells, used again
	self.YARD_FIRE = nil ---@type table? the dense layer of YardFire, used again
	self.THREAT_CHANGED = Toolbox.NewChanged() --the cells of THREAT_STATIC that came to or left 0, for ControlAM
	self.ROAD_COSTS = {} ---@type table<string, table> kind of a type -> COSTS, a dense layer, and the version (RoadCosts)
	self.threatVersion = 0 ---@type integer another number when what RoadCosts reads changes (threatChanged)
	self.lightRange = nil ---@type number? the least range of the light towers (TowerMayCover)
	self:makeThreatMobile()
end

function EnemyAM:UpdateThreat() --the steps owed since the last turn
	for _ = 1, Schedule.Steps(self, "threatStepFrame", self.game:Frame()) do
		self:threatStep()
	end
end

function EnemyAM:threatStep()
	self.threatPlace = self.threatPlace % #TURNS + 1
	if self.threatPlace == 1 then
		self:groupMobiles()
	end
	local layer = TURNS[self.threatPlace] --[[@as string]]
	local before = #self.TOUCHED[layer]
	self:clearThreat(layer)
	self:spreadMobiles(layer)
	if before + #self.TOUCHED[layer] > 0 then
		self:threatChanged()
	end
end

--THREAT_STATIC, THREAT_MOBILE or who is in the memory and where (toMemory, unpile, lookMemory) changed
function EnemyAM:threatChanged()
	self.threatVersion = self.threatVersion % Toolbox.MAX_VERSION + 1
end

-- what the others ask

function EnemyAM:ThreatFor(UNIT, i) --what a unit of type UNIT risks in the cell i
	local layer = Toolbox.ThreatLayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	return self.THREAT_STATIC[layer]:Get(i) + self.THREAT_MOBILE[layer]:Get(i)
end

function EnemyAM:ThreatParts(UNIT, i) --the same, of the enemy turrets and of the mobile enemies apart
	local layer = Toolbox.ThreatLayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	return self.THREAT_STATIC[layer]:Get(i), self.THREAT_MOBILE[layer]:Get(i)
end

--the enemy building BUILDING hits the layer in the cell with that centre: within its true range and TOWER_MARGIN
local function fires(BUILDING, layer, CENTRE)
	local UNIT, POS = BUILDING.UNIT, BUILDING.POS
	local reach = UNIT.THREAT[layer] > 0 and UNIT.RANGE[layer] * TOWER_MARGIN or 0
	return reach > 0 and Toolbox.DistanceSquared(CENTRE.x, CENTRE.z, POS.x, POS.z) <= reach * reach
end

--the costs of a road of a unit of type UNIT (order 33, pandaro), for the second road of ControlAM:SafeRoad (PathGM:
--added to a step into the cell, a straight step is 12): in a cell, the metal of the enemy turrets that cover it
--(THREAT_STATIC); in a cell with only mobile enemies that shoot there, AVOID_COST; else 0. And
--AVOID_COST more for every enemy remembered on the ground that reaches the cell (order 95, GoneRange); for one that flies
--(AirSwitch.Flies) every one remembered that reaches it in the air.
--One layer for all the types of a kind (Toolbox.ThreatKind, or the ones that fly), made again when the threat changed
function EnemyAM:RoadCosts(UNIT)
	local air = AirSwitch.Flies(UNIT)
	local kind = air and "air" or Toolbox.ThreatKind(UNIT)
	local KEPT = self.ROAD_COSTS[kind] or { COSTS = self.ai.gridgm:NewDense(0), version = -1 }
	self.ROAD_COSTS[kind] = KEPT
	local COSTS = KEPT.COSTS
	if KEPT.version == self.threatVersion then
		return COSTS
	end
	KEPT.version = self.threatVersion
	local DEPTH, STATIC, MOBILE = self.ai.mapgm.TERRAIN.DEPTH, self.THREAT_STATIC, self.THREAT_MOBILE
	for i = 1, COSTS.size do
		local layer = Toolbox.ThreatLayerAt(UNIT, DEPTH:Get(i))
		local static = STATIC[layer]:Get(i)
		COSTS:Set(i, static >= 1 and math.floor(static) or MOBILE[layer]:Get(i) > 0 and AVOID_COST or 0)
	end
	local grid = self.ai.gridgm
	for _, GONE in pairs(self.MEMORY) do
		local range = EnemyAM.GoneRange(GONE, air)
		if range > 0 then --whole numbers, as PathGM wants: THREAT_EDGE is 1
			grid:Spread(COSTS, GONE.INDEX, AVOID_COST, grid:RangeInCells(range), Toolbox.THREAT_EDGE)
		end
	end
	return COSTS
end

--the metal of the enemy towers known that cover the cell of x, z: for a unit of type UNIT, in the layer it is in there
--(ThreatParts); without UNIT, on the ground. 0 with none, or out of the map. Which tower: TowerOver
function EnemyAM:TowersAt(x, z, UNIT)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return 0
	end
	return UNIT and (self:ThreatParts(UNIT, i)) or self.THREAT_STATIC.G:Get(i)
end

--the part of THREAT_STATIC on the ground that the enemy buildings under way in our sight now make (UnderWay): a dense
--layer, made again at every call; nil with none
function EnemyAM:YardFire()
	local grid, FIRE = self.ai.gridgm, nil ---@type table, table?
	for _, BUILDING in pairs(self.STATICS) do
		local threat = BUILDING.UNIT.THREAT.G
		if threat > 0 and self:UnderWay(BUILDING.id) then
			if not FIRE then
				FIRE = self.YARD_FIRE or grid:NewDense()
				self.YARD_FIRE = FIRE
				FIRE:Clear()
			end
			for n = 1, self:fireCells(BUILDING, "G") do
				FIRE:Add(self.REACH_CELLS[n], threat)
			end
		end
	end
	return FIRE
end

--an enemy tower may fire at a scout of type UNIT at x, z (pandaro, 24 December): one known (ThreatParts), or a building of
--which the radar gives only the place (UNKNOWN_STATIC), by the range of a light tower: the least of the ones of the factions
function EnemyAM:TowerMayCover(x, z, UNIT)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if i and self:ThreatParts(UNIT, i) > 0 then
		return true
	end
	if not self.lightRange then
		self.lightRange = UNKNOWN_RANGE
		for _, FACTION in pairs(FactionLists) do
			local UNIT = self.ai.armygm.UNITS[FACTION.llt] ---@type table?
			self.lightRange = math.min(self.lightRange, UNIT and UNIT.RANGE.G or UNKNOWN_RANGE)
		end
	end
	for _, ENEMY in ipairs(self.UNKNOWN_STATIC) do
		if ENEMY.x and Toolbox.DistanceSquared(x, z, ENEMY.x, ENEMY.z) <= self.lightRange * self.lightRange then
			return true
		end
	end
	return false
end

--of the enemy buildings seen that cover the cell of x, z on the ground, as THREAT_STATIC counts them (fires), the
--one closest to x, z (BUILDING of STATICS); nil if none. With farX, farZ, not the ones that cover that cell too: a gun
--of so long a range is far behind, with all that stands around it
function EnemyAM:TowerOver(x, z, farX, farZ)
	local grid = self.ai.gridgm
	local i = grid:RawPosToIndex(x, z)
	if not i then
		return nil
	end
	local far = farX and grid:RawPosToIndex(farX, farZ)
	local best, least = nil, math.huge ---@type table?, number
	for _, BUILDING in pairs(self.STATICS) do
		if fires(BUILDING, "G", grid.CELLS[i].POS) and not (far and fires(BUILDING, "G", grid.CELLS[far].POS)) then
			local distance = Toolbox.DistanceSquared(x, z, BUILDING.POS.x, BUILDING.POS.z)
			if distance < least then
				best, least = BUILDING, distance
			end
		end
	end
	return best
end

--in LIST the enemy buildings seen that fire at the ground, but the ones that cover the cell of farX, farZ too (as
--TowerOver); how many
function EnemyAM:TowersBut(LIST, farX, farZ)
	local grid, count = self.ai.gridgm, 0
	local far = farX and grid:RawPosToIndex(farX, farZ)
	for _, BUILDING in pairs(self.STATICS) do
		if BUILDING.UNIT.THREAT.G > 0 and not (far and fires(BUILDING, "G", grid.CELLS[far].POS)) then
			count = count + 1
			LIST[count] = BUILDING
		end
	end
	Toolbox.ClearTail(LIST, count)
	return count
end

--the range on the ground of ENEMY, a known mobile enemy of the ground (a dot not of the air: UNKNOWN_RANGE); 0 if it is
--not one, or has none
function EnemyAM.GroundRange(ENEMY)
	local UNIT = ENEMY.UNIT
	if not ENEMY.x then
		return 0
	elseif not UNIT then
		return ENEMY.layer ~= "A" and UNKNOWN_RANGE or 0
	end
	return not UNIT.isImmobile and UNIT.mtype ~= "air" and UNIT.RANGE.G or 0
end

--a known mobile enemy of the ground may fire at x, z on the ground: one of the list (GroundRange), or one remembered
--where it was last (GoneRange): who fires from out of the sight is in the one or in the other between two of its shots
function EnemyAM:MobileMayFire(x, z)
	for _, ENEMY in ipairs(self.LIST) do
		local range = EnemyAM.GroundRange(ENEMY)
		if range > 0 and Toolbox.DistanceSquared(ENEMY.x, ENEMY.z, x, z) <= range * range then
			return true
		end
	end
	for _, GONE in pairs(self.MEMORY) do
		local range = EnemyAM.GoneRange(GONE)
		if range > 0 and Toolbox.DistanceSquared(GONE.x, GONE.z, x, z) <= range * range then
			return true
		end
	end
	return false
end

--the least depth, from this one on, at which ENEMY of that range reaches none of the points of BackDepth. It reaches a
--point moved back from its first to its last depth: under the last one the points go on to it
local function depthOut(depth, ENEMY, range, XS, ZS, cells, wayX, wayZ)
	for k = 1, range > 0 and cells or 0 do
		local dx, dz = ENEMY.x - XS[k], ENEMY.z - ZS[k]
		local ahead, aside = dx * wayX + dz * wayZ, dz * wayX - dx * wayZ
		local half = math.sqrt(math.max(0, range * range - aside * aside))
		if depth >= -half - ahead and depth < half - ahead then
			depth = half - ahead
		end
	end
	return depth
end

--how far back, against the way wayX, wayZ, the least with which no known mobile enemy of the ground, remembered too, may
--fire at any of the cells points XS, ZS moved back by it (as MobileMayFire); 0 if none may. Once it grows all are looked
--at again
function EnemyAM:BackDepth(XS, ZS, cells, wayX, wayZ)
	local depth, before = 0, -1
	while cells > 0 and depth > before do
		before = depth
		for _, ENEMY in ipairs(self.LIST) do
			depth = depthOut(depth, ENEMY, EnemyAM.GroundRange(ENEMY), XS, ZS, cells, wayX, wayZ)
		end
		for _, GONE in pairs(self.MEMORY) do
			depth = depthOut(depth, GONE, EnemyAM.GoneRange(GONE), XS, ZS, cells, wayX, wayZ)
		end
	end
	return depth
end

-- THREAT_STATIC: only the events change it (addStatic, removeStatic)

function EnemyAM:fireCells(BUILDING, layer) --the cells that BUILDING hits in the layer, in REACH_CELLS; return the count
	local grid, CELLS = self.ai.gridgm, self.REACH_CELLS
	local X, Z = grid:IndexToGrid(BUILDING.INDEX)
	local count = 0
	for n = 1, grid:AreaCells(X, Z, grid:RangeInCells(BUILDING.UNIT.RANGE[layer] * TOWER_MARGIN), CELLS) do
		if fires(BUILDING, layer, grid.CELLS[CELLS[n]].POS) then
			count = count + 1
			CELLS[count] = CELLS[n]
		end
	end
	return count
end

function EnemyAM:AddStaticThreat(BUILDING) --whole while it is being built: destroy it, or it will hurt
	BUILDING.seen = self.game:Frame() ---@type integer when it was found (MilitaryTM:towerSeen)
	self:threatChanged()
	for _, layer in ipairs(LAYERS) do
		local LAYER, CHANGED, threat =
			self.THREAT_STATIC[layer], self.THREAT_CHANGED[layer], BUILDING.UNIT.THREAT[layer]
		for n = 1, threat > 0 and self:fireCells(BUILDING, layer) or 0 do
			local i = self.REACH_CELLS[n]
			if LAYER:Add(i, threat) == threat then --it was at 0
				CHANGED[#CHANGED + 1] = i
			end
		end
	end
	self.ai.controlam:Changed(self.THREAT_CHANGED)
end

function EnemyAM:RemoveStaticThreat(BUILDING) --what AddStaticThreat added, in the same cells
	self:threatChanged()
	for _, layer in ipairs(LAYERS) do
		local LAYER, CHANGED, threat =
			self.THREAT_STATIC[layer], self.THREAT_CHANGED[layer], BUILDING.UNIT.THREAT[layer]
		for n = 1, threat > 0 and self:fireCells(BUILDING, layer) or 0 do
			local i = self.REACH_CELLS[n]
			local before = LAYER:Get(i)
			if before - threat >= Toolbox.MIN_THREAT then
				LAYER:Set(i, before - threat)
			else
				LAYER:Set(i, 0) --not what the floats leave
				if before >= Toolbox.MIN_THREAT then
					CHANGED[#CHANGED + 1] = i
				end
			end
		end
	end
	self.ai.controlam:Changed(self.THREAT_CHANGED)
end

-- THREAT_MOBILE: again every round of TURNS, one Spread for all the units of a cell that reach as far at the same layer

function EnemyAM:makeThreatMobile()
	self.THREAT_MOBILE = Toolbox.NewThreat(self.ai.gridgm)
	self.threatPlace = 0 ---@type integer the place in TURNS of the last step
	self.threatStepFrame = nil ---@type integer? the frame the steps reached (Schedule.Steps)
	self.TOUCHED = {} ---@type table<string, integer[]> layer -> the cells of THREAT_MOBILE that are not 0
	self.GROUPS = {} ---@type table<string, table[]> layer -> the groups: range in cells, CELLS and the METAL in each
	self.GROUP_OF = {} ---@type table<string, table<integer, table>> layer -> range in cells -> GROUP
	self.HITS = {} ---@type table<table, table[]?> UNIT -> its groups, with its threat in each
	for _, layer in ipairs(LAYERS) do
		self.TOUCHED[layer] = {}
		self.GROUPS[layer] = {}
		self.GROUP_OF[layer] = {}
	end
end

function EnemyAM:groupOf(layer, range) --the units that reach as far at the same layer; made the first time
	local cells = self.ai.gridgm:RangeInCells(range)
	local GROUP = self.GROUP_OF[layer][cells]
	if not GROUP then
		GROUP = { range = cells, CELLS = {}, METAL = self.ai.gridgm:NewDense() }
		self.GROUP_OF[layer][cells] = GROUP
		local GROUPS = self.GROUPS[layer]
		GROUPS[#GROUPS + 1] = GROUP
	end
	return GROUP
end

function EnemyAM:hitsOf(UNIT) --made the first time
	local HITS = self.HITS[UNIT]
	if HITS then
		return HITS
	end
	HITS = {}
	for _, layer in ipairs(LAYERS) do
		local threat = UNIT.THREAT[layer]
		if threat > 0 then
			HITS[#HITS + 1] = { GROUP = self:groupOf(layer, UNIT.RANGE[layer]), threat = threat }
		end
	end
	self.HITS[UNIT] = HITS
	return HITS
end

function EnemyAM:groupMobiles() --the mobile enemies, where countMobiles found them
	for _, ENEMY in ipairs(self.LIST) do
		if ENEMY.INDEX then --nil out of the map, or not counted yet
			self:groupMobile(ENEMY)
		end
	end
end

function EnemyAM:groupMobile(ENEMY)
	if not ENEMY.UNIT then --a dot of the radar
		local guess = self:DotMetal(ENEMY)
		for _, layer in ipairs(Toolbox.DotHits(ENEMY)) do
			self:addToGroup(self:groupOf(layer, UNKNOWN_RANGE), ENEMY.INDEX, guess)
		end
		return
	end
	local HITS = self:hitsOf(ENEMY.UNIT)
	for n = 1, #HITS do
		self:addToGroup(HITS[n].GROUP, ENEMY.INDEX, HITS[n].threat)
	end
end

function EnemyAM:addToGroup(GROUP, i, threat)
	if GROUP.METAL:Add(i, threat) == threat then --the first of this cell
		GROUP.CELLS[#GROUP.CELLS + 1] = i
	end
end

function EnemyAM:clearThreat(layer) --only the cells of the last round
	local DENSE, TOUCHED = self.THREAT_MOBILE[layer], self.TOUCHED[layer]
	for n = #TOUCHED, 1, -1 do
		DENSE:Set(TOUCHED[n], 0)
		TOUCHED[n] = nil
	end
end

function EnemyAM:spreadMobiles(layer)
	for _, GROUP in ipairs(self.GROUPS[layer]) do
		self:spreadGroup(GROUP, self.THREAT_MOBILE[layer], self.TOUCHED[layer])
	end
end

function EnemyAM:spreadGroup(GROUP, DENSE, TOUCHED) --it is empty after
	local CELLS, METAL = GROUP.CELLS, GROUP.METAL
	for n = #CELLS, 1, -1 do
		local i = CELLS[n]
		self.ai.gridgm:Spread(DENSE, i, METAL:Get(i), GROUP.range, Toolbox.THREAT_EDGE, TOUCHED)
		METAL:Set(i, 0)
		CELLS[n] = nil
	end
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function EnemyAM:drawThreat() --the layer threat of EnemyAM:DrawDebug
	for i = 1, self.ai.gridgm.gridArea do
		local static, staticSum = self:threatLabel("static", self.THREAT_STATIC, i)
		local mobile, mobileSum = self:threatLabel(" mobile", self.THREAT_MOBILE, i)
		if staticSum > 0 then
			self.ai.gridgm:DrawCell(self.map, i, COLOURS.purpleGlass, static .. mobile, CHANNEL)
		elseif mobileSum > 0 then
			self.ai.gridgm:DrawCell(self.map, i, COLOURS.redGlass, mobile, CHANNEL)
		end
	end
end

function EnemyAM:threatLabel(name, THREAT, i) --the label of the layers of a cell, and their sum
	local G, A, S, W = THREAT.G:Get(i), THREAT.A:Get(i), THREAT.S:Get(i), THREAT.W:Get(i)
	return string.format("%s G%d A%d S%d W%d", name, G, A, S, W), G + A + S + W
end
