shard_include("toolbox")
shard_include("debug_gm")
shard_include("schedule")

--what we control: the territory of every cell, by the armed turrets; the places that count, the groups of metal spots,
--the geos and the chokes of the land, and who holds them; the front, by the paths from the bases
ControlAM = class(Module)

--of MapGM, with the paths from the bases: air goes straight, spider almost everywhere
local MTYPES = { "veh", "bot", "amp", "hov", "shp", "sub" } ---@type string[]
local BUILDER = "amp" --the mtype of the builder that is threatened at a point, on land or in the water
local BASE_REACH = 6 --@tune 3 12 cells: a base is on a network no farther than this, the size of a base
local LINKS_SIZE = 2400 --@tune 1200 4800 cells linked in a step (a step every Schedule.STEP frames)
local ROUND = 20 --@tune 10 40 steps, as EcoAM: that is who tells the bases and the spots. More than the mtypes twice, 1 and 1
local FAR = 16777215 --CAUTION: the engine's numbers are floats, integers are exact up to 2^24
local LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
local STATES = { "neutral", "ours", "enemy", "contested" } ---@type string[] of the territory, by the code: 1 + ours + 2 * enemy
local CODES = {} ---@type table<string, integer> the name of a state -> its code
for code, name in ipairs(STATES) do
	CODES[name] = code
end
local NEUTRAL = CODES.neutral
local MAX_VERSION = 16777215 --CAUTION: the engine's numbers are floats, integers are exact up to 2^24
local CHANNEL = DebugGM.CHANNELS.controlam ---@type integer of the drawings
--cells of the grid from a builder of a team of SGO within which a point is near it, for WhereFor: 600 elmos on the grid
--of 256, the distance the intruders were measured with
local BUILDER_NEAR = 2.34375 --@tune 1.5 4

local spGetUnitPosition = Spring.GetUnitPosition

function ControlAM:Name()
	return "ControlAM"
end

function ControlAM:internalName()
	return "controlam"
end

function ControlAM:Scope()
	return "ally"
end

function ControlAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	--the layers of the drawings, each switched apart (/luarules sgodebug controlam <layer> on|off): the territory of
	--the class drawLayer, and the points. Only the points at first
	self.DRAW_LAYER_ORDER = { "territory", "points" } ---@type string[]
	self.DRAW_LAYERS = { territory = false, points = true } ---@type table<string, boolean>
	self.drawLayer = "G" ---@type string the class of target whose territory is drawn
	self:EchoDebug("ControlAM START")
	self:territory()
	self:grounds()
	self:resources()
	self:points()
	self:bases()
	self.TEAM_PLACES = {} ---@type table<integer, table> team of SGO -> what it told of its places (teamPlaces)
	self.turn = 0 ---@type integer the place in the round of the last step
	self.stepFrame = nil ---@type integer? the frame the steps reached (Schedule.Steps)
	--another number when a point changes its territory, our spots or a position, for PlacementTM
	self.pointsVersion = 0 ---@type integer
	self:EchoDebug("ControlAM STOP")
end

function ControlAM:Update() --the steps owed since the last turn
	for _ = 1, Schedule.Steps(self, "stepFrame", self.game:Frame()) do
		self:step()
	end
end

function ControlAM:step() --the links of the grounds, that never change, and then the state of the points
	if not self.ready then
		self:nextLinks()
		return
	end
	self.turn = self.turn % ROUND + 1
	if self.turn == 1 then
		self:lookBases()
	elseif self.turn == ROUND then --with the paths from the bases of this round
		self:lookPoints()
		self:DrawDebug()
	else
		self:nextDistances()
	end
end

-- what the others ask

function ControlAM:TerritoryAt(class, i) --neutral, ours, enemy or contested: of the cell i, for the target class G, A, S or W
	return STATES[self:stateOf(class, i)]
end

--where x, z is for the team of SGO teamId: "base" in the zone of its base (of its start while it has no base), "zone"
--in a zone of its, "builder" within BUILDER_NEAR cells of one of its builders (only if builders); nil elsewhere. The
--places of the builders are asked to the engine once a frame
function ControlAM:WhereFor(teamId, x, z, builders)
	local TEAM = self.TEAM_PLACES[teamId]
	if not TEAM then
		return nil
	end
	local zonesgm = self.ai.zonesgm
	local zone = zonesgm and zonesgm:ZoneOf(x, z) or 0
	local base = TEAM.base > 0 and TEAM.base or TEAM.start
	if zone > 0 and zone == base then
		return "base"
	elseif zone > 0 and TEAM.ZONES[zone] then
		return "zone"
	elseif builders and self:nearBuilder(TEAM, x, z) then
		return "builder"
	end
	return nil
end

--what the team of SGO tells of its places: the zones it holds (TacticTM, at every look of its zones: zone -> true), the
--zone of its start (TacticTM, when it knows the zones), the zone of its base (MilitaryTM, when the centre of its base
--moves; 0 if not known), and its builders (BuildersTM: one came, true, or went, false)
function ControlAM:TeamZones(teamId, OURS)
	local ZONES = self:teamPlaces(teamId).ZONES
	for zone in pairs(ZONES) do
		ZONES[zone] = nil
	end
	for zone, ours in pairs(OURS) do
		ZONES[zone] = ours
	end
end

function ControlAM:TeamStart(teamId, zone)
	self:teamPlaces(teamId).start = zone
end

function ControlAM:TeamBase(teamId, zone)
	self:teamPlaces(teamId).base = zone
end

function ControlAM:TeamBuilder(teamId, unitID, came)
	local BUILDERS = self:teamPlaces(teamId).BUILDERS
	for n, other in ipairs(BUILDERS) do
		if other == unitID then
			BUILDERS[n] = BUILDERS[#BUILDERS]
			BUILDERS[#BUILDERS] = nil
			break
		end
	end
	if came then
		BUILDERS[#BUILDERS + 1] = unitID
	end
end

function ControlAM:IsHostile(class, i) --enemy or contested
	return self.ai.threatam.THREAT_STATIC[class]:Get(i) > 0
end

function ControlAM:Count(class, state) --the cells in the state (its name) for the class
	return self.COUNT[class][CODES[state]]
end

function ControlAM:Resources(i) --of the metal spots and geos in the cell, 1 for the richest cell
	return self.RESOURCES:Get(i) / self.richest
end

--the path from our base over the path from the enemy's: 1 is the frontier; nil without one of them, for a mtype that is
--not of MTYPES, and until its ground is ready
function ControlAM:Ratio(i, mtype)
	local GROUND = self:groundOf(mtype)
	local ours = GROUND and GROUND.OURS:Get(i) or FAR
	local enemy = GROUND and GROUND.ENEMY:Get(i) or FAR
	if ours == FAR or enemy == FAR then
		return
	end
	return (ours + 1) / (enemy + 1) --never 0 over 0: a step is 12 long
end

function ControlAM:Position(i, mtype) --1 on the frontier, 0 in the bases and where there is no Ratio
	local ratio = self:Ratio(i, mtype)
	return ratio and math.min(ratio, 1 / ratio) or 0
end

--the groups of spots, the geos and the chokes of the land: kind (group, geo or choke), INDEX, the cell closest to POS,
--POS, CELLS, SPOTS. A group has its GROUP of MapGM; a choke, of ZonesGM, has width (elmos), ZONES (its two zones), value
--(the width of the narrowest choke over its width: 1 for the narrowest) and CELLS from end to end through its neck.
--ENTRY: mtype -> the cell of its scores; SCORES: mtype -> { position = Position there }, for the mtypes that get there
--when their ground is ready. The state: territory (ours, enemy, contested, neutral), threat (for who builds or passes
--there), COUNT of its spots by who has them (free, ours, ally, enemy)
function ControlAM:Points()
	return self.POINTS
end

-- the territory: who owns each cell by the armed turrets, in each class of target, from COVER (CoverAM) and
-- THREAT_STATIC (ThreatAM)

-- the places of the teams of SGO

function ControlAM:teamPlaces(teamId) --made at the first thing the team tells
	local TEAM = self.TEAM_PLACES[teamId]
	if not TEAM then
		TEAM = {
			ZONES = {}, ---@type table<integer, boolean?> zone -> it is of the team
			start = 0, ---@type integer
			base = 0, ---@type integer
			BUILDERS = {}, ---@type integer[] unit IDs
			X = {}, ---@type number[] where the builders were at frame, the first placed of them
			Z = {}, ---@type number[]
			placed = 0, ---@type integer
			frame = -1, ---@type integer
		}
		self.TEAM_PLACES[teamId] = TEAM
	end
	return TEAM
end

local function placeBuilders(TEAM, frame) --where its builders are now
	local placed = 0
	for _, unitID in ipairs(TEAM.BUILDERS) do
		local x, _, z = spGetUnitPosition(unitID)
		if x then
			placed = placed + 1
			TEAM.X[placed], TEAM.Z[placed] = x, z
		end
	end
	TEAM.placed, TEAM.frame = placed, frame
end

function ControlAM:nearBuilder(TEAM, x, z) --within BUILDER_NEAR cells of a builder of the team
	local frame = self.game:Frame()
	if TEAM.frame ~= frame then
		placeBuilders(TEAM, frame)
	end
	local near = (BUILDER_NEAR * self.ai.gridgm.gridSize) ^ 2
	local X, Z = TEAM.X, TEAM.Z
	for k = 1, TEAM.placed do
		if (X[k] - x) ^ 2 + (Z[k] - z) ^ 2 <= near then
			return true
		end
	end
	return false
end

function ControlAM:territory()
	self.STATE = {} ---@type table<string, table> class -> dense, the code of the state of every cell
	self.COUNT = {} ---@type table<string, integer[]> class -> the cells in each state, by the code
	self.VERSION = {} ---@type table<string, integer> class -> another number when a cell changes state
	for _, layer in ipairs(LAYERS) do
		self.VERSION[layer] = 0
		self.STATE[layer] = self.ai.gridgm:NewDense(NEUTRAL)
		self.COUNT[layer] = { self.ai.gridgm.gridArea, 0, 0, 0 }
	end
end

function ControlAM:stateOf(class, i) --the code, from the turrets of both sides
	local ours = self.ai.coveram.COVER[class]:Get(i) > 0
	local enemy = self.ai.threatam.THREAT_STATIC[class]:Get(i) > 0
	return 1 + (ours and 1 or 0) + (enemy and 2 or 0)
end

--the event: CoverAM and ThreatAM tell the cells that came to or left 0, by class; the lists are empty after
function ControlAM:Changed(CHANGED)
	for _, class in ipairs(LAYERS) do
		local list = CHANGED[class]
		for n = #list, 1, -1 do
			self:refresh(class, list[n])
			list[n] = nil
		end
	end
	self:DrawDebug()
end

function ControlAM:refresh(class, i)
	local STATE, COUNT = self.STATE[class], self.COUNT[class]
	local old, new = STATE:Get(i), self:stateOf(class, i)
	if new ~= old then
		COUNT[old] = COUNT[old] - 1
		COUNT[new] = COUNT[new] + 1
		STATE:Set(i, new)
		self.VERSION[class] = self.VERSION[class] % MAX_VERSION + 1
	end
end

-- the grounds: for every mtype the cells of its networks, the steps between them and the paths from the bases

function ControlAM:grounds()
	self.GROUNDS = {} ---@type table<string, any>
	for _, mtype in ipairs(MTYPES) do
		self.GROUNDS[mtype] = self:newGround(mtype)
	end
	self.ready = false ---@type boolean all the grounds are linked
	self.job, self.done = 1, 0 ---@type integer, number the mtype whose ground is linked, and its cells done
end

function ControlAM:groundOf(mtype) --nil for a mtype without paths, or until its ground is linked
	local GROUND = self.GROUNDS[mtype]
	return GROUND and GROUND.ready and GROUND or nil
end

function ControlAM:newGround(mtype)
	local grid = self.ai.gridgm
	local GROUND = { mtype = mtype, CELLS = {}, ready = false } ---@type table
	GROUND.NETWORKS = self.ai.mapgm.NETWORKS[mtype] --[[@as any]]
	for i = 1, grid.gridArea do
		if GROUND.NETWORKS:Get(i) > 0 then
			GROUND.CELLS[#GROUND.CELLS + 1] = i
		end
	end
	GROUND.LINKS = {} ---@type table<integer, integer[]> index -> the cells one step from it
	GROUND.OURS = grid:NewDense(FAR) --the paths from our bases and from the ones of the enemy
	GROUND.ENEMY = grid:NewDense(FAR)
	return GROUND
end

--LINKS_SIZE cells of the ground of a mtype a step, in the order of MTYPES; a ground with all its cells linked is ready,
--and the points have its scores
function ControlAM:nextLinks()
	local GROUND = self.GROUNDS[MTYPES[self.job]]
	local CELLS = GROUND.CELLS
	local last = math.min(self.done + LINKS_SIZE, #CELLS)
	for n = self.done + 1, last do
		self:link(GROUND, CELLS[n])
	end
	self.done = last
	if last < #CELLS then
		return
	end
	GROUND.ready = true
	for _, POINT in ipairs(self.POINTS) do
		self:enterPoint(GROUND, POINT)
	end
	self.job, self.done = self.job + 1, 0
	self.ready = self.job > #MTYPES
	if self.ready then
		self:EchoDebug("ready", #self.POINTS, "points")
	end
end

--a step goes to a cell of the networks where MapGM links the two cells: a component crosses their border, or for a
--diagonal the borders of a cell at the side
function ControlAM:link(GROUND, i)
	local near = self.ai.gridgm.NEIGHBOURS[i] ---@type integer[]
	local list = {} ---@type integer[]
	for _, j in ipairs(near) do
		if GROUND.NETWORKS:Get(j) > 0 and self.ai.mapgm:Linked(GROUND.mtype, i, j) then
			list[#list + 1] = j
		end
	end
	GROUND.LINKS[i] = #list == #near and near or list
end

-- the resources

function ControlAM:resources() --a geo counts as the average of the metal spots
	local mapgm = self.ai.mapgm
	self.RESOURCES = self.ai.gridgm:NewDense()
	self.richest = 1 ---@type number the cell with more, never 0
	local metal = 0 ---@type number
	for _, spot in ipairs(mapgm.METALS) do
		metal = metal + spot.metal
	end
	local geo = metal > 0 and metal / #mapgm.METALS or 1
	local most = 0 ---@type number
	for _, i in ipairs(mapgm.RESOURCES.LIST) do
		local CELL = mapgm.RESOURCES:Get(i)
		local value = CELL.metal + #CELL.GEOS * geo
		self.RESOURCES:Set(i, value)
		most = math.max(most, value)
	end
	self.richest = most > 0 and most or 1
end

-- the points

local NONE = {} ---@type table[]

function ControlAM:points()
	self.POINTS = {} ---@type table[]
	local mapgm = self.ai.mapgm
	for _, GROUP in ipairs(mapgm.SPOT_GROUPS) do
		if GROUP.metal > 0 then --the ones of geos only are with the geos
			local POINT = self:newPoint("group", GROUP.POS, GROUP.CELLS, GROUP.SPOTS)
			POINT.GROUP = GROUP
		end
	end
	for _, spot in ipairs(mapgm.GEOS) do
		local i = self.ai.gridgm:PosToIndex(spot)
		if i then
			self:newPoint("geo", spot, { i }, { spot })
		end
	end
	self:chokes()
end

function ControlAM:chokes() --of ZonesGM, between two zones of the land: the ones of the sea are for later
	local zonesgm = self.ai.zonesgm
	local LAND = {} ---@type table[]
	local narrowest = math.huge ---@type number
	for _, CHOKE in ipairs(zonesgm and zonesgm:Chokes() or NONE) do
		local ZONE = zonesgm:Zone(CHOKE.a)
		if ZONE and ZONE.kind == "land" then
			LAND[#LAND + 1] = CHOKE
			narrowest = math.min(narrowest, CHOKE.width)
		end
	end
	for _, CHOKE in ipairs(LAND) do
		local POS = { x = CHOKE.x, z = CHOKE.z }
		local CELLS = self:cellsOn(CHOKE.x1, CHOKE.z1, POS.x, POS.z, {})
		self:cellsOn(POS.x, POS.z, CHOKE.x2, CHOKE.z2, CELLS)
		if #CELLS > 0 then
			local POINT = self:newPoint("choke", POS, CELLS, NONE)
			POINT.width = CHOKE.width
			POINT.ZONES = { CHOKE.a, CHOKE.b }
			POINT.value = narrowest / CHOKE.width --a narrower passage is closed with fewer towers
		end
	end
end

--the cells that the segment from x1, z1 to x2, z2 crosses, in order, added to CELLS if they are not its last one
function ControlAM:cellsOn(x1, z1, x2, z2, CELLS)
	local grid = self.ai.gridgm
	local steps = math.max(1, math.ceil(math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) / (grid.gridSize / 4)))
	for n = 0, steps do
		local i = grid:RawPosToIndex(x1 + (x2 - x1) * n / steps, z1 + (z2 - z1) * n / steps)
		if i and i ~= CELLS[#CELLS] then
			CELLS[#CELLS + 1] = i
		end
	end
	return CELLS
end

function ControlAM:newPoint(kind, POS, CELLS, SPOTS)
	local POINT = { kind = kind, POS = POS, CELLS = CELLS, SPOTS = SPOTS } ---@type table
	POINT.INDEX = self:closestCell(CELLS, POS)
	POINT.ENTRY = {}
	POINT.SCORES = {}
	POINT.UNIT = self.ai.armygm.UNITS[self.ai.mapgm.EXAMPLES[BUILDER]] --the one that is threatened there
	POINT.territory = "neutral"
	POINT.threat = 0
	POINT.COUNT = { free = 0, ours = 0, ally = 0, enemy = 0 }
	self.POINTS[#self.POINTS + 1] = POINT
	return POINT
end

function ControlAM:enterPoint(GROUND, POINT) --its cell for the mtype of the ground: the one closest to POS in its networks
	local i = self:closestCell(POINT.CELLS, POINT.POS, GROUND.NETWORKS)
	if i then
		POINT.ENTRY[GROUND.mtype] = i
		POINT.SCORES[GROUND.mtype] = { position = self:Position(i, GROUND.mtype) }
	end
end

function ControlAM:closestCell(CELLS, POS, NETWORKS) --the cell of the list closest to POS, with NETWORKS only of the ones in them
	local best ---@type integer?
	local least = math.huge ---@type number
	for _, i in ipairs(CELLS) do
		local CENTRE = self.ai.gridgm.CELLS[i].POS
		local distance = (CENTRE.x - POS.x) ^ 2 + (CENTRE.z - POS.z) ^ 2
		if distance < least and (not NETWORKS or NETWORKS:Get(i) > 0) then
			best, least = i, distance
		end
	end
	return best
end

-- the state of the points

function ControlAM:lookPoints()
	local changed = false
	for _, POINT in ipairs(self.POINTS) do
		local territory, ours = POINT.territory, POINT.COUNT.ours
		self:countSpots(POINT)
		self:lookCells(POINT)
		changed = changed or territory ~= POINT.territory or ours ~= POINT.COUNT.ours
		for mtype, VALUES in pairs(POINT.SCORES) do
			local position = self:Position(POINT.ENTRY[mtype], mtype)
			changed = changed or position ~= VALUES.position
			VALUES.position = position
		end
	end
	if changed then
		self.pointsVersion = self.pointsVersion % MAX_VERSION + 1
	end
end

function ControlAM:countSpots(POINT)
	local COUNT = POINT.COUNT
	COUNT.free, COUNT.ours, COUNT.ally, COUNT.enemy = 0, 0, 0, 0
	for _, spot in ipairs(POINT.SPOTS) do
		local state = self.ai.ecoam:SpotState(spot)
		COUNT[state] = COUNT[state] + 1
	end
end

function ControlAM:lookCells(POINT) --the territory, contested if some cells are ours and some of the enemy, and the worst threat
	local UNIT = POINT.UNIT
	local ours, enemy, threat = false, false, 0
	for _, i in ipairs(POINT.CELLS) do
		local class = Toolbox.ThreatLayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
		local territory = self:TerritoryAt(class, i)
		ours = ours or territory == "ours" or territory == "contested"
		enemy = enemy or territory == "enemy" or territory == "contested"
		threat = math.max(threat, self.ai.threatam:ThreatFor(UNIT, i))
	end
	POINT.threat = threat
	POINT.territory = enemy and (ours and "contested" or "enemy") or ours and "ours" or "neutral"
end

-- the bases: the paths from them are made again only when they move, a ground and a side a step

function ControlAM:bases()
	self.BASES = { OURS = {}, ENEMY = {} } ---@type table<string, integer[]>
	self.LOOKED = {} ---@type integer[] the cells of the last look
	self.ENTRIES = {} ---@type integer[] the cells of the networks where the visit starts
	self.area = {} ---@type integer[] the cells around a base
	self.SIDES = {} ---@type table[]
	for _, mtype in ipairs(MTYPES) do
		self.SIDES[#self.SIDES + 1] = { GROUND = self.GROUNDS[mtype], name = "OURS", stale = false }
		self.SIDES[#self.SIDES + 1] = { GROUND = self.GROUNDS[mtype], name = "ENEMY", stale = false }
	end
end

local function clear(list)
	for n = #list, 1, -1 do
		list[n] = nil
	end
end

function ControlAM:lookBases()
	clear(self.LOOKED)
	for _, TEAM in ipairs(self.ai.ecoam.TEAM_LIST) do
		self.LOOKED[#self.LOOKED + 1] = TEAM.ANCHOR
	end
	self:moveBase("OURS")
	clear(self.LOOKED)
	if self:lookEnemy() then
		self:moveBase("ENEMY")
	end
end

function ControlAM:lookEnemy() --the cells of its base in LOOKED; false if they are not known yet
	if #self.ai.enemyam.ENEMY_STATIC.LIST == 0 then --no building of the enemies is known: where they started
		self.ai.ecoam:AddEnemyStarts(self.LOOKED)
		return true
	end
	local BASE = self.ai.blobsam.ENEMY_BASE
	self.LOOKED[1] = BASE and self.ai.gridgm:RawPosToIndex(BASE.x, BASE.z)
	return self.LOOKED[1] ~= nil
end

function ControlAM:moveBase(name) --to the cells of LOOKED, if they are not the ones it has
	local CELLS, LOOKED = self.BASES[name], self.LOOKED
	local moved = #CELLS ~= #LOOKED
	for n = 1, #LOOKED do
		moved = moved or CELLS[n] ~= LOOKED[n]
	end
	if not moved then
		return
	end
	self:EchoDebug("base", name, #LOOKED, LOOKED[1])
	self.BASES[name], self.LOOKED = LOOKED, CELLS
	for _, SIDE in ipairs(self.SIDES) do
		SIDE.stale = SIDE.stale or SIDE.name == name
	end
end

function ControlAM:nextDistances()
	for _, SIDE in ipairs(self.SIDES) do
		if SIDE.stale then
			SIDE.stale = false
			self:makeDistances(SIDE.GROUND, SIDE.name)
			return
		end
	end
end

--the shortest paths from the bases to every cell, with PathGM:Dijkstra: a diagonal step is longer than a straight one
function ControlAM:makeDistances(GROUND, name)
	clear(self.ENTRIES)
	for _, i in ipairs(self.BASES[name]) do
		self.ENTRIES[#self.ENTRIES + 1] = self:NearNetwork(GROUND, i)
	end
	local LAYER = GROUND[name]
	LAYER:Clear()
	local pathgm = self.ai.pathgm
	for k = 1, pathgm:Dijkstra(GROUND.LINKS, self.ENTRIES) do
		local i = pathgm.ORDER[k]
		LAYER:Set(i, pathgm.DISTANCE[i])
	end
end

function ControlAM:NearNetwork(GROUND, i) --the cell of the networks closest to i, within BASE_REACH; nil if none
	local grid, area = self.ai.gridgm, self.area
	local X, Z = grid:IndexToGrid(i)
	local best ---@type integer?
	local least = math.huge ---@type number
	for n = 1, grid:AreaCells(X, Z, BASE_REACH, area) do
		local j = area[n]
		local nextX, nextZ = grid:IndexToGrid(j)
		local distance = (nextX - X) ^ 2 + (nextZ - Z) ^ 2
		if distance < least and GROUND.NETWORKS:Get(j) > 0 then
			best, least = j, distance
		end
	end
	return best
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
local STATE_COLOURS = { "whiteGlass", "greenGlass", "redGlass", "yellowGlass" } ---@type string[] by the code
local KIND_COLOURS = { group = "white", geo = "yellow", choke = "red" } ---@type table<string, string>

function ControlAM:DrawDebug() --the layers that are on
	if not DebugGM.Clear(self) then
		return
	end
	if self.DRAW_LAYERS.territory then
		self:drawTerritory()
	end
	if self.DRAW_LAYERS.points then
		self:drawPoints()
	end
end

function ControlAM:drawTerritory() --of the class drawLayer: a colour for every state, the label only off neutral
	local STATE = self.STATE[self.drawLayer]
	for i = 1, self.ai.gridgm.gridArea do
		local code = STATE:Get(i)
		local label = code ~= NEUTRAL and self.drawLayer .. " " .. STATES[code] or nil
		self.ai.gridgm:DrawCell(self.map, i, COLOURS[STATE_COLOURS[code]], label, CHANNEL)
	end
end

function ControlAM:drawPoints() --with their state, and the width of a choke
	for _, POINT in ipairs(self.POINTS) do
		local kind = POINT.width and string.format("choke %d", POINT.width) or POINT.kind
		local label = string.format("%s %s threat %d", kind, POINT.territory, POINT.threat)
		self.map:DrawPoint(POINT.POS, COLOURS[KIND_COLOURS[POINT.kind]], label, CHANNEL)
	end
end
