shard_include("toolbox")
shard_include("debug_gm")

--how many fronts the map has, and which one is of a team (orders 149 and 155, pandaro): with more than one there is a line
--for each (MULTILINE, TacticTM). And what the two sides have on each: the black box only, no choice reads it.
--The front of a team (OfTeam), once: the closest to its start, across; of a front the middle of its stretches counts.
--The count, once, at the start (Fronts):
--  the middle line: straight, square to the way from the middle of our bases to the middle of theirs and half way
--  (ControlAM:EnemyWay), from edge to edge. It is walked for the land, where the bots pass, and for the sea, where the
--  ships do; hovers and amphibious make no front (pandaro). Where they do not pass the stretch ends. Of the land only the
--  stretches of an area where both sides have a base; of the sea every water that the line crosses: it is on both sides;
--  two stretches are one front if the road from one to the other is shorter than the one back home, the shorter of the two
--  (pandaro); so are the ones linked by a chain of them. With no road between them they are two. No other number.
--  home is the part of their area closest to the middle of our bases, and the roads go by the parts of the cells (MapGM,
--  PathGM); a cell is of the front with the shortest road to it, one for the land and one for the sea.
--Every minute (Look), what each side has on a front: the armed mobile units but the planes and the commanders
--(of the enemy the ones known, as EnemyAM), and the extractors finished
FrontsAM = class(Module)

local MULTILINE = 1 --@tune 0 1 1: with more than one front a line for each; off one line for the map, whatever the fronts
local MEDIUMS = { { kind = "land", mtype = "bot" }, { kind = "sea", mtype = "shp" } } ---@type table[]
local WALKERS = { bot = true, veh = true, spider = true } ---@type table<string, boolean>
local STEP = Game.squareSize --elmos between two points of the middle line
local HUGE = math.huge

local spGetUnitPosition = Spring.GetUnitPosition
local spGetTimerMicros = Spring.GetTimerMicros
local spDiffTimers = Spring.DiffTimers

function FrontsAM:Name()
	return "FrontsAM"
end

function FrontsAM:internalName()
	return "frontsam"
end

function FrontsAM:Scope()
	return "ally"
end

function FrontsAM:Init()
	--the fronts, the ones of the land first: kind, stretches, width (elmos), vehicles (the part of it where they pass too),
	--x, z (its middle), home and road (elmos: back home, to the closest other front; huge with none), cells, metals; and
	--of the last minute army, mexes (team -> metal, extractors), allies, theirs (metal), allyMexes, theirMexes
	self.FRONTS = nil ---@type table[]? nil before the count
	self.MULTILINE = MULTILINE > 0 ---@type boolean
	self.acrossX, self.acrossZ = 0, 0 ---@type number, number along the middle line, at the count
	self.TEAM_FRONT = {} ---@type table<integer, integer> team of the alliance -> its front (OfTeam)
	self.writer = nil ---@type integer? the team that writes for the alliance (Writes)
	self.OF_CELL = { land = {}, sea = {} } ---@type table<string, table<integer, integer?>> kind -> cell -> its place in FRONTS
	self.METAL_FRONT = {} ---@type integer[] by place in MapGM.METALS: the front of the spot, 0 with none
	self.minute = -1 ---@type integer of the last Look
	self.areaMinute = -1 ---@type integer of the last line areas (fronts_areas.lua)
	self.AREA_DUE = nil ---@type table<integer, boolean>? by place in MapGM.METALS; with the two below at every line areas
	self.AREA_REACH = nil ---@type table<string, table<integer, boolean>>? class -> the spots that it reaches
	self.AREA_COMPONENTS = nil ---@type table<string, table<integer, boolean>>? class -> its components by our bases
end

-- the count

local function closestParts(CLASS, CELLS, x, z) --component -> its part closest to x, z, by the centre of its cell; and of all of them
	local PARTS, FAR, closest, least = {}, {}, 0, HUGE ---@type table<integer, integer>, table<integer, number>, integer, number
	for part = 1, CLASS.nodes do
		local POS, component = CELLS[CLASS.CELL[part]].POS, CLASS.COMP[part]
		local far = Toolbox.DistanceSquared(x, z, POS.x, POS.z)
		if far < (FAR[component] or HUGE) then
			PARTS[component], FAR[component] = part, far
		end
		if far < least then
			closest, least = part, far
		end
	end
	return PARTS, closest
end

--of every component of CLASS the part closest to x, z, by the centre of its cell
function FrontsAM:ClosestParts(CLASS, x, z)
	return (closestParts(CLASS, self.ai.gridgm.CELLS, x, z))
end

--the components where the bases alive of PLAYERS are, or the point x, z where none is known: the closest one to each
function FrontsAM:componentsOf(CLASS, mtype, PLAYERS, x, z)
	local FOUND, mapgm = {}, self.ai.mapgm ---@type table<integer, boolean>, table
	local function add(baseX, baseZ)
		local part = mapgm:PartAt(mtype, baseX, baseZ)
		if part == 0 then
			part = select(2, closestParts(CLASS, self.ai.gridgm.CELLS, baseX, baseZ))
		end
		FOUND[CLASS.COMP[part] or 0] = true
	end
	for team in pairs(PLAYERS.STARTS) do
		if not PLAYERS.DEAD[team] then
			add(PLAYERS:Base(team))
		end
	end
	if not next(FOUND) then
		add(x, z)
	end
	return FOUND
end

--the stretches of the line through x, z along acrossX, acrossZ where mtype passes, on the components that MAY says (nil:
--any): component, points, vehicles, x, z (their sums), PARTS. One that begins on a part where another has been is that one
function FrontsAM:stretches(CLASS, mtype, MAY, x, z, acrossX, acrossZ)
	local grid, mapgm, LIST, OF_PART, NOW = self.ai.gridgm, self.ai.mapgm, {}, {}, nil ---@type table, table, table[], table<integer, table>, table?
	local reach = math.ceil((grid.elmoMapSizeX + grid.elmoMapSizeZ) / STEP)
	for n = -reach, reach do
		local pointX, pointZ = x + n * STEP * acrossX, z + n * STEP * acrossZ
		local part = mapgm:PartAt(mtype, pointX, pointZ) --0 out of the map
		local component = CLASS.COMP[part]
		if not component or MAY and not MAY[component] then
			NOW = nil
		else
			if not NOW or NOW.component ~= component then
				NOW = OF_PART[part]
				if not NOW then
					NOW = { component = component, points = 0, vehicles = 0, x = 0, z = 0, PARTS = {} }
					LIST[#LIST + 1] = NOW
				end
			end
			if OF_PART[part] ~= NOW then
				OF_PART[part] = NOW
				NOW.PARTS[#NOW.PARTS + 1] = part
			end
			NOW.points, NOW.x, NOW.z = NOW.points + 1, NOW.x + pointX, NOW.z + pointZ
			NOW.vehicles = NOW.vehicles + (mapgm:ComponentAt("veh", pointX, pointZ) > 0 and 1 or 0)
		end
	end
	return LIST
end

--the roads from every stretch of LIST: home, and ROADS, to each of the others by its place; elmos, huge with none. And
--the stretch closest to every cell: its place, by cell
function FrontsAM:roads(CLASS, LIST, HOME)
	local pathgm = self.ai.pathgm
	local DISTANCE, TOUCHED, CELL = pathgm.DISTANCE, pathgm.TOUCHED, CLASS.CELL
	local scale = self.ai.gridgm.gridSize / pathgm.STRAIGHT --elmos in one of the length of a path
	local OWNER, LEAST = {}, {} ---@type table<integer, integer>, table<integer, number>
	for place, STRETCH in ipairs(LIST) do
		local reached = pathgm:FromParts(CLASS, STRETCH.PARTS)
		STRETCH.home, STRETCH.ROADS = DISTANCE[HOME[STRETCH.component]] * scale, {}
		for other, OTHER in ipairs(LIST) do
			local road = HUGE
			for _, part in ipairs(OTHER.component == STRETCH.component and OTHER.PARTS or {}) do
				road = math.min(road, DISTANCE[part] * scale)
			end
			STRETCH.ROADS[other] = road
		end
		for n = 1, reached do
			local part = TOUCHED[n]
			local i, far = CELL[part], DISTANCE[part]
			if far < (LEAST[i] or HUGE) then
				OWNER[i], LEAST[i] = place, far
			end
		end
	end
	return OWNER
end

local function joined(LIST) --by place of a stretch: the lowest place of the ones that are one front with it
	local FRONT_OF = {} ---@type integer[]
	for place = 1, #LIST do
		FRONT_OF[place] = place
	end
	for place, STRETCH in ipairs(LIST) do
		for other = 1, place - 1 do
			local from, to = FRONT_OF[place], FRONT_OF[other]
			if from ~= to and STRETCH.ROADS[other] < math.min(STRETCH.home, LIST[other].home) then
				for n = 1, #LIST do
					local front = FRONT_OF[n]
					FRONT_OF[n] = (front == from or front == to) and math.min(from, to) or front
				end
			end
		end
	end
	return FRONT_OF
end

--the fronts of the stretches of LIST at the end of FRONTS, and the front of every cell in OF_CELL
function FrontsAM:addFronts(kind, LIST, OWNER)
	local FRONTS, FRONT_OF, PLACE = self.FRONTS, joined(LIST), {} ---@type table[], integer[], table<integer, integer>
	for place, STRETCH in ipairs(LIST) do
		local first = FRONT_OF[place]
		if first == place then
			FRONTS[#FRONTS + 1] =
				{ kind = kind, stretches = 0, points = 0, vehicles = 0, x = 0, z = 0, home = HUGE, road = HUGE }
			PLACE[place] = #FRONTS
		end
		local FRONT = FRONTS[PLACE[first]]
		FRONT.stretches, FRONT.home = FRONT.stretches + 1, math.min(FRONT.home, STRETCH.home)
		FRONT.points, FRONT.vehicles = FRONT.points + STRETCH.points, FRONT.vehicles + STRETCH.vehicles
		FRONT.x, FRONT.z = FRONT.x + STRETCH.x, FRONT.z + STRETCH.z
		for other, road in ipairs(STRETCH.ROADS) do
			FRONT.road = FRONT_OF[other] ~= first and math.min(FRONT.road, road) or FRONT.road
		end
	end
	for _, front in pairs(PLACE) do
		local FRONT = FRONTS[front]
		FRONT.width, FRONT.vehicles = FRONT.points * STEP, FRONT.vehicles / FRONT.points
		FRONT.x, FRONT.z, FRONT.cells, FRONT.metals = FRONT.x / FRONT.points, FRONT.z / FRONT.points, 0, 0
	end
	for i, place in pairs(OWNER) do
		local front = PLACE[FRONT_OF[place]]
		self.OF_CELL[kind][i] = front
		FRONTS[front].cells = FRONTS[front].cells + 1
	end
end

--the fronts, counted at the first call with a base of ours known; nil before. The lines front (frontLines) under the team
--that asks first
function FrontsAM:Fronts(team, frame)
	local wayX, wayZ, enemyX, enemyZ = self.ai.controlam:EnemyWay()
	if self.FRONTS or not wayX then
		return self.FRONTS
	end
	local start = spGetTimerMicros()
	local mapgm, alliesam = self.ai.mapgm, self.ai.alliesam
	local baseX, baseZ = alliesam:MiddleBase()
	self.FRONTS = {}
	self.acrossX, self.acrossZ = -wayZ, wayX
	for _, MEDIUM in ipairs(MEDIUMS) do
		local mtype, MAY = MEDIUM.mtype, nil ---@type string, table<integer, boolean>?
		local CLASS = mapgm.CLASSES[mtype]
		if CLASS and CLASS.nodes > 0 then
			if MEDIUM.kind == "land" then
				MAY = {}
				local THEIRS = self:componentsOf(CLASS, mtype, self.ai.enemyam, enemyX, enemyZ)
				for component in pairs(self:componentsOf(CLASS, mtype, alliesam, baseX, baseZ)) do
					MAY[component] = THEIRS[component]
				end
			end
			local LIST = self:stretches(CLASS, mtype, MAY, (baseX + enemyX) / 2, (baseZ + enemyZ) / 2, -wayZ, wayX)
			local OWNER = self:roads(CLASS, LIST, (closestParts(CLASS, self.ai.gridgm.CELLS, baseX, baseZ)))
			self:addFronts(MEDIUM.kind, LIST, OWNER)
		end
	end
	for n, spot in ipairs(mapgm.METALS) do
		local front = self:At(nil, spot.x, spot.z)
		self.METAL_FRONT[n] = front
		if front > 0 then
			self.FRONTS[front].metals = self.FRONTS[front].metals + 1
		end
	end
	if DebugGM.BLACKBOX then
		self:frontLines(team, frame, spDiffTimers(spGetTimerMicros(), start, true, true))
	end
	return self.FRONTS
end

--the front of a team of the alliance (see the top), for a line for each front: nil with one front or none, with MULTILINE
--off, or while no start of it is known
function FrontsAM:OfTeam(team)
	local front = self.TEAM_FRONT[team]
	if front or not self.MULTILINE then
		return front
	end
	local FRONTS = self:Fronts(team, Spring.GetGameFrame())
	local startX, startZ = self.ai.alliesam:Start(team)
	if not FRONTS or #FRONTS < 2 or not startX then
		return nil
	end
	local least = HUGE
	for n, FRONT in ipairs(FRONTS) do
		local away = math.abs((FRONT.x - startX) * self.acrossX + (FRONT.z - startZ) * self.acrossZ)
		if away < least then
			front, least = n, away
		end
	end
	self.TEAM_FRONT[team] = front
	return front
end

function FrontsAM:AtSea(team) --the front of the team is of the sea
	local front = self:OfTeam(team)
	return front ~= nil and self.FRONTS[front].kind == "sea"
end

function FrontsAM:HasTeam(front) --a team of the alliance alive has that front
	local alliesam = self.ai.alliesam
	for _, team in ipairs(alliesam.TEAMS) do
		if not alliesam.DEAD[team] and self:OfTeam(team) == front then
			return true
		end
	end
	return false
end

function FrontsAM:Writes(team) --the team writes and draws what is of no team: one of the alliance alive that asks
	if not self.writer or self.ai.alliesam.DEAD[self.writer] then
		self.writer = team
	end
	return self.writer == team
end

--"[SGO bb] <frame> <team> front front=1 fronts=3 kind=sea width=2100 vehicles=0.00 metals=12 road=-1 home=3400 stretches=2
--cells=310 x=3072 z=900 ms=84.2": one for every front at the count: how many they are, of the land or of the sea, how
--wide on the middle line, the part of it where the vehicles pass too, the metal spots in its area, the road to the closest
--other front (-1: none) and the one back home, how many stretches it is made of, its cells, the middle of its stretches,
--the milliseconds of the whole count. With no front one line, front=0
function FrontsAM:frontLines(team, frame, ms)
	local NONE = {
		kind = "none",
		width = 0,
		vehicles = 0,
		metals = 0,
		home = HUGE,
		road = HUGE,
		stretches = 0,
		cells = 0,
		x = 0,
		z = 0,
	}
	local count = #self.FRONTS
	for front = math.min(1, count), count do
		local FRONT = self.FRONTS[front] or NONE
		local text = "front=%d fronts=%d kind=%s width=%d vehicles=%.2f metals=%d road=%d home=%d stretches=%d cells=%d"
			.. " x=%d z=%d ms=%.1f"
		text = string.format(
			text,
			front,
			count,
			FRONT.kind,
			FRONT.width,
			FRONT.vehicles,
			FRONT.metals,
			FRONT.road < HUGE and FRONT.road or -1,
			FRONT.home < HUGE and FRONT.home or -1,
			FRONT.stretches,
			FRONT.cells,
			FRONT.x,
			FRONT.z,
			ms
		)
		DebugGM.BB(frame, team, "front", text)
	end
end

-- what is on a front

--the front of who goes as mtype, at x, z: its place in FRONTS, 0 with none. Of what goes on the land and on the water, and
--of a place (mtype nil): the one of the land where a bot may stand there, else the one of the sea
function FrontsAM:At(mtype, x, z)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local land, sea = self.OF_CELL.land[i or 0] or 0, self.OF_CELL.sea[i or 0] or 0
	if WALKERS[mtype] then
		return land
	elseif mtype and self.ai.mapgm:Swims(mtype) then
		return sea
	elseif self.ai.mapgm:ComponentAt("bot", x, z) > 0 then
		return land
	end
	return sea
end

local function isArmy(UNIT) --as EnemyAM counts an army, but the planes
	return not UNIT.isImmobile
		and (UNIT.maxRange or 0) > 0
		and UNIT.category ~= "commander"
		and UNIT.category ~= "object"
		and UNIT.mtype ~= "air"
end
FrontsAM.IsArmy = isArmy --for the areas (fronts_areas.lua)

--what each side has on every front, once a minute for all the teams (see the top)
function FrontsAM:Look(minute)
	if minute == self.minute then
		return
	end
	self.minute = minute
	local ai, FRONTS = self.ai, self.FRONTS or {}
	for _, FRONT in ipairs(FRONTS) do
		FRONT.army, FRONT.mexes = {}, {}
		FRONT.allies, FRONT.theirs, FRONT.allyMexes, FRONT.theirMexes = 0, 0, 0, 0
	end
	for _, CARD in ipairs(ai.alliesam.ALL) do
		local UNIT, team = CARD.UNIT, CARD.team
		local army = isArmy(UNIT)
		local x, _, z = nil, nil, nil
		if CARD.finished and not CARD.dead and (army or UNIT.category == "mex") then
			x, _, z = spGetUnitPosition(CARD.id)
		end
		local FRONT = x and FRONTS[self:At(army and UNIT.mtype or nil, x, z)]
		if FRONT and army then
			FRONT.army[team] = (FRONT.army[team] or 0) + UNIT.metalCost
			FRONT.allies = FRONT.allies + UNIT.metalCost
		elseif FRONT then
			FRONT.mexes[team] = (FRONT.mexes[team] or 0) + 1
			FRONT.allyMexes = FRONT.allyMexes + 1
		end
	end
	local function theirs(ENEMY)
		if ENEMY.UNIT and isArmy(ENEMY.UNIT) then
			local x, z = ai.enemyam:PlaceOf(ENEMY.id)
			local FRONT = x and FRONTS[self:At(ENEMY.UNIT.mtype, x, z)]
			if FRONT then
				FRONT.theirs = FRONT.theirs + ENEMY.UNIT.metalCost
			end
		end
	end
	for _, ENEMY in ipairs(ai.enemyam.LIST) do
		theirs(ENEMY)
	end
	for _, GONE in pairs(ai.enemyam.MEMORY) do
		theirs(GONE)
	end
	for n, spot in ipairs(ai.mapgm.METALS) do
		local FRONT = FRONTS[self.METAL_FRONT[n]]
		if FRONT and ai.ecoam:SpotState(spot) == "enemy" then
			FRONT.theirMexes = FRONT.theirMexes + 1
		end
	end
end

shard_include("fronts_areas")
