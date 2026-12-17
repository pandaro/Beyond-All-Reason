shard_include("toolbox")
shard_include("debug_gm")

--where the defence of the alliance has holes: the cells where the armed enemies try to pass (traffic), the entries
--from there, and the cheapest paths of the land from the entries to what we have, with our turrets as weights. It
--knows; it decides nothing. An enemy counts once when it enters a cell, in two grids: its metal, and its metal times
--how close the cell was to our territory then. The traffic of a cell is read as its share of the cell with the most of
--the second (the busiest cell is 1, the others in proportion), rounded to a tenth: at most 10 steps, and under 0.05 it
--is 0. It halves in HALF_LIFE frames of the game: the enemies of now are the blobs of BlobsAM.
--The free paths (order 54, pandaro: the bases must never be reached at cost 0): a cell is closed when its centre is in
--the range on the ground of a tower of the alliance, finished, under way or that a builder of an AI of ours goes to make
--(as BuildersTM:coveredAt), and it is out of the bases (InBases); a free path enters no closed cell. Of every base, the
--shortest free path from the entries (FreePath); of every cell, whether a free path goes from it to a base and the next
--cell of the shortest (FreeNext). Made again only when the closed cells, the entries or the targets change
StaticAM = class(Module)

local MTYPE = "bot" --the ground of the paths (ControlAM): the widest of the land
local HALF_LIFE = 9000 --@tune 3600 18000 frames in which the traffic halves: 5 minutes
local STEPS = 10 --the share of the traffic is read in tenths
local LEAST_SHARE = 0.5 / STEPS --under this share of the most a cell reads 0, and it leaves the hot cells
local ENTRIES = 5 --@tune 3 10
--TEMPORARY: the entries are chosen again when the traffic in all changed by more than this part since the last choice
local ENTRY_CHANGE = 0.2 --@tune 0.1 0.4
local ENTRY_SPACING = 3 --@tune 2 6 TEMPORARY, cells: two entries are farther than this from each other
local BORDER = 2 --@tune 1 4 TEMPORARY, cells: a choke outside our territory this close to it is on the border
local COVER_WEIGHT = 120 --@tune 60 240 TEMPORARY: what a step into the cell with most cover adds, 10 straight steps; the others less
local FAR = Toolbox.MAX_VERSION --a cell that no path reaches
local FAR_CELLS = 65535 --of the distances to our territory: no territory at all
local TURRET_KEY = "turret" --the key of AlliesAM of the towers
local MAX_VERSION = Toolbox.MAX_VERSION
--the frames of a line [SGO static] for every ally team (5, 10 and 20 minutes), with DebugGM.LINES.staticStats
local STATS_FRAMES = { 9000, 18000, 36000 } ---@type integer[]
local CHANNEL = DebugGM.CHANNELS.staticam ---@type integer of the drawings

function StaticAM:Name()
	return "StaticAM"
end

function StaticAM:internalName()
	return "staticam"
end

function StaticAM:Scope()
	return "ally"
end

function StaticAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	--the layers of the drawings, each switched apart (/luarules sgodebug staticam <layer> on|off)
	self.DRAW_LAYER_ORDER = { "traffic", "entries", "breach", "weak" } ---@type string[]
	self.DRAW_LAYERS = { traffic = true, entries = true, breach = true, weak = true } ---@type table<string, boolean>
	self:EchoDebug("StaticAM START")
	local grid = self.ai.gridgm
	self.TRAFFIC = grid:NewDense() --metal times how close to our territory, at each passage
	self.METAL = grid:NewDense() --metal, at each passage
	self.HOT = {} ---@type integer[] the cells with traffic
	self.PASSED = {} ---@type table<integer, integer?> enemy -> the cell where it was counted last, while EnemyAM has it
	self.decayFrame = 0 ---@type integer the frame of the traffic now
	self.total = 0 ---@type number the traffic of all the cells (TRAFFIC)
	self.most = 0 ---@type number the most traffic of a cell (TRAFFIC), the hits taken there too: its share is 1
	self.mostAlone = 0 ---@type number the same without the hits
	self.NEAR = grid:NewDense(FAR_CELLS) --cells from our territory, or from our bases
	self.SOURCES = {} ---@type integer[] of NEAR
	self.territoryVersion = -1 ---@type integer the one of ControlAM for NEAR
	self.baseCells = nil ---@type integer[]? the bases of ControlAM for NEAR
	--the entries are in order of index
	self.ENTRY_CELLS, self.NEXT_ENTRIES = {}, {} ---@type integer[], integer[]
	self.TARGET_CELLS, self.NEXT_TARGETS = {}, {} ---@type integer[], integer[]
	self.TARGET_KINDS, self.NEXT_KINDS = {}, {} ---@type string[], string[] base, group or eco
	self.LAB_CELLS = {} ---@type integer[] of EcoAM:LabCells
	self.TARGETS = {} ---@type table[] kind and INDEX
	self.TARGET_ZONES, self.NEXT_ZONES = {}, {} ---@type table<integer, boolean?>, table<integer, boolean?> with a target
	self.entryTotal = nil ---@type number? the traffic at the last choice of the entries, nil to choose again
	self.entryTerritory = -1 ---@type integer the version of ControlAM at that choice
	self.version = 0 ---@type integer another number when the entries, the paths or Weak() change, for PlacementTM
	self.BREACH = {} ---@type table<integer, table?> target cell -> cost and CELLS, from the entry to it
	self.COSTS = grid:NewDense() --of a step into a cell, by its cover
	self.PATHS = grid:NewDense() --how many cheapest paths go through a cell
	self.PATH_CELLS = {} ---@type integer[] the cells with PATHS
	self.WEAK = {} ---@type table[]
	self.coverVersion = -1 ---@type integer the one of CoverAM at the last paths
	self.stale = false ---@type boolean the paths are to make again
	self.dijkstras = 0 ---@type integer
	self.nextStats = 1 ---@type integer the place in STATS_FRAMES
	--the free paths (order 54): the closed cells now and the ones of the last paths, by cell and in a list
	self.CLOSED, self.NEXT_CLOSED = grid:NewDense(), grid:NewDense()
	self.CLOSED_LIST, self.NEXT_CLOSED_LIST = {}, {} ---@type integer[], integer[]
	self.BASE_X, self.BASE_Z = {}, {} ---@type number[], number[] the starts of the teams of the alliance alive
	self.FREE = {} ---@type table<integer, integer[]?> base target cell -> its free path from the entry, the entry first
	self.FREE_NEXT = grid:NewDense() --the next cell toward the closest base on a free path, -1 in a base, 0 with none
	self.freeStale = true ---@type boolean the free paths are to make again
	self.freeSearches = 0 ---@type integer
	self:initReach()
	self:EchoDebug("StaticAM STOP")
end

function StaticAM:Update()
	self:near()
	self:decay()
	self:count()
	local GROUND = self.ai.controlam.GROUNDS[MTYPE] ---@type table?
	if GROUND and GROUND.ready then
		self:lookTargets(GROUND)
		if self:entriesDue() then
			self:lookEntries(GROUND)
		end
		if self.stale or self.ai.coveram.version ~= self.coverVersion then
			self:penetrate(GROUND)
		end
		if self:closedChanged() or self.freeStale then
			self:freePaths(GROUND)
		end
		self:reachLook(GROUND)
	end
	self:stats()
	self:DrawDebug()
end

-- what the others ask

function StaticAM:hits(i) --taken in the cell i, in metal (DamageAM)
	local CELL = self.ai.damageam.DAMAGE:GetMarked(i)
	return CELL and CELL.G or 0
end

function StaticAM:TrafficMetal(i) --of the cell i in metal, with the hits taken there
	return self.METAL:Get(i) + self:hits(i)
end

function StaticAM:weighted(i) --of the cell i by how close to our territory, with the hits taken there
	return self.TRAFFIC:Get(i) + self:hits(i)
end

--of the cell i, as its share of the most of a cell (weighted), 0 to 1 in tenths: under 0.05 it is 0
function StaticAM:Traffic(i)
	local most = self.most
	if most <= 0 then
		return 0
	end
	return math.min(math.floor(STEPS * self:weighted(i) / most + 0.5) / STEPS, 1)
end

function StaticAM:Entries() --the cells where the enemy comes from, in order of index
	return self.ENTRY_CELLS
end

function StaticAM:Targets() --what the paths go to: kind (base, group or eco) and INDEX
	return self.TARGETS
end

--the cheapest path from the entries to the target in the cell i: its cost, and its cells from the entry; nil if none
function StaticAM:Breach(i)
	local BREACH = self.BREACH[i]
	if BREACH then
		return BREACH.cost, BREACH.CELLS
	end
end

--the shortest free path from the entries to the base target in the cell i (order 54): its cells from the entry, the
--entry first; nil if none
function StaticAM:FreePath(i)
	return self.FREE[i]
end

--the next cell of the shortest free path from the cell i to a base (order 54): -1 if i is in a base, nil if no free path
--goes from i to a base
function StaticAM:FreeNext(i)
	local next = self.FREE_NEXT:Get(i)
	return next ~= 0 and next or nil
end

--x, z is in a base of the alliance: within Toolbox.BASE_REACH of the start of a team alive (order 54)
function StaticAM:InBases(x, z)
	local XS, ZS, reach = self.BASE_X, self.BASE_Z, Toolbox.BASE_REACH
	for n = 1, #XS do
		if (XS[n] - x) ^ 2 + (ZS[n] - z) ^ 2 <= reach * reach then
			return true
		end
	end
	return false
end

--the chokes of the land (kind choke, POINT of ControlAM) and the cells of our territory (kind cell) on the paths: INDEX,
--paths through it, at least 1, and cover. The most paths first, then the least cover
function StaticAM:Weak()
	return self.WEAK
end

-- the traffic

--NEAR again when the territory or the bases change: EnemyAM reads the list of a turn, enemies come and go every turn
function StaticAM:near()
	local control = self.ai.controlam
	local version, BASES = control.VERSION.G, control.BASES.OURS
	if version == self.territoryVersion and BASES == self.baseCells then
		return
	end
	self.territoryVersion, self.baseCells = version, BASES
	local SOURCES = self.SOURCES
	Toolbox.ClearTail(SOURCES, 0)
	for i = 1, self.ai.gridgm.gridArea do
		if control:TerritoryAt("G", i) == "ours" then
			SOURCES[#SOURCES + 1] = i
		end
	end
	for _, i in ipairs(BASES) do
		SOURCES[#SOURCES + 1] = i
	end
	self.ai.gridgm:Distances(SOURCES, self.NEAR)
end

--1 in our territory, down to 0 at the diagonal of the map from it, as the zones of TacticTM are scored; 1 everywhere
--without territory nor bases, where no distance is known
function StaticAM:closeness(i)
	local cells = self.NEAR:Get(i)
	if cells >= FAR_CELLS then
		return 1
	end
	local grid = self.ai.gridgm
	local diagonal = math.sqrt(grid.elmoMapSizeX ^ 2 + grid.elmoMapSizeZ ^ 2)
	return math.max(0, 1 - cells * grid.gridSize / diagonal)
end

--the traffic older by the frames since the last turn: it halves in HALF_LIFE; a cell under LEAST_SHARE of the most
--leaves the hot cells
function StaticAM:decay()
	local frame = self.game:Frame()
	local factor = 0.5 ^ ((frame - self.decayFrame) / HALF_LIFE)
	self.decayFrame = frame
	if factor >= 1 then
		return
	end
	local TRAFFIC, METAL, HOT = self.TRAFFIC, self.METAL, self.HOT
	local least = LEAST_SHARE * self.most * factor
	local total, most = 0, 0
	for n = #HOT, 1, -1 do
		local i = HOT[n]
		local traffic = TRAFFIC:Get(i) * factor
		if traffic < least then
			TRAFFIC:Set(i, 0)
			METAL:Set(i, 0)
			HOT[n] = HOT[#HOT]
			HOT[#HOT] = nil
		else
			TRAFFIC:Set(i, traffic)
			METAL:Set(i, METAL:Get(i) * factor)
			total, most = total + traffic, math.max(most, traffic)
		end
	end
	self.total, self.mostAlone, self.most = total, most, self.most * factor
end

--the armed mobile enemies of the surface in the los at this turn that entered another cell: the list of EnemyAM has
--the set, the type and the cell of each, and its layers of metal mix the ghosts with the ones seen. The cell of an
--enemy is forgotten with it
function StaticAM:count()
	local PASSED = self.PASSED
	for _, ENEMY in ipairs(self.ai.enemyam.LIST) do
		local UNIT, i = ENEMY.UNIT, ENEMY.INDEX
		local armed = UNIT and not UNIT.isImmobile and UNIT.maxRange > 0
		if ENEMY.set == "los" and armed and i and ENEMY.layer == "G" and PASSED[ENEMY.id] ~= i then
			PASSED[ENEMY.id] = i
			self:addTraffic(i, UNIT.metalCost, self:closeness(i))
		end
	end
	local ENEMIES = self.ai.enemyam.ENEMIES
	for unitID in pairs(PASSED) do
		if not ENEMIES[unitID] then
			PASSED[unitID] = nil
		end
	end
	self:mostTraffic()
end

function StaticAM:addTraffic(i, metal, closeness) --a passage of metal in the cell i, closeness 0 to 1
	if self.METAL:Get(i) == 0 then
		self.HOT[#self.HOT + 1] = i
	end
	self.METAL:Add(i, metal)
	local traffic = self.TRAFFIC:Add(i, metal * closeness)
	self.mostAlone, self.most = math.max(self.mostAlone, traffic), math.max(self.most, traffic)
	self.total = self.total + metal * closeness
end

--the most of a cell with the hits: the traffic alone changes in decay and addTraffic, the hits of DamageAM by themselves
function StaticAM:mostTraffic()
	local DAMAGE, most = self.ai.damageam.DAMAGE, self.mostAlone
	for _, i in ipairs(DAMAGE.LIST) do
		most = math.max(most, self:weighted(i))
	end
	self.most = most
end

-- the entries

local function sameList(A, B)
	if #A ~= #B then
		return false
	end
	for n = 1, #A do
		if A[n] ~= B[n] then
			return false
		end
	end
	return true
end

function StaticAM:bump()
	self.version = self.version % MAX_VERSION + 1
end

--the events of a new choice of the entries: the traffic in all, with the hits, the territory, and the zones of the
--targets (an entry is never in one of them)
function StaticAM:entriesDue()
	local total = self.total
	local DAMAGE = self.ai.damageam.DAMAGE
	for _, i in ipairs(DAMAGE.LIST) do
		local CELL = DAMAGE:GetMarked(i)
		total = total + (CELL and CELL.G or 0)
	end
	local territory, last = self.ai.controlam.VERSION.G, self.entryTotal
	if last and territory == self.entryTerritory and math.abs(total - last) <= ENTRY_CHANGE * last then
		return false
	end
	self.entryTotal, self.entryTerritory = total, territory
	return true
end

--the ENTRIES hottest cells out of our territory on the ground, in a land zone with no target of ours, apart; without
--traffic, where the enemies started and the chokes on the border. A new set makes the paths again
function StaticAM:lookEntries(GROUND)
	local NEXT = self.NEXT_ENTRIES
	Toolbox.ClearTail(NEXT, 0)
	for _ = 1, ENTRIES do
		local best = self:hottest(GROUND, self.HOT, nil)
		best = self:hottest(GROUND, self.ai.damageam.DAMAGE.LIST, best)
		if not best then
			break
		end
		NEXT[#NEXT + 1] = best
	end
	if #NEXT == 0 then
		self:fallbackEntries(GROUND, NEXT)
	end
	table.sort(NEXT)
	if not sameList(NEXT, self.ENTRY_CELLS) then
		self.NEXT_ENTRIES, self.ENTRY_CELLS = self.ENTRY_CELLS, NEXT
		self.stale, self.freeStale = true, true
		self:bump()
	end
end

--of the cells of LIST, the one with the largest share of the traffic (over 0) that can be an entry, if it has more than
--best; of two as large, the one with more metal, then the lowest
function StaticAM:hottest(GROUND, LIST, best)
	local most, metal = 0, 0 ---@type number, number
	if best then
		most, metal = self:Traffic(best), self:TrafficMetal(best)
	end
	for _, i in ipairs(LIST) do
		local traffic = self:Traffic(i)
		if traffic > 0 and traffic >= most then
			local cellMetal = self:TrafficMetal(i)
			local more = traffic > most or cellMetal > metal or cellMetal == metal and best ~= nil and i < best
			if more and self:canEnter(GROUND, i) then
				best, most, metal = i, traffic, cellMetal
			end
		end
	end
	return best
end

--in a zone of the land of ZonesGM with no target of ours; every cell on a map without zones
function StaticAM:isAway(i)
	local zonesgm = self.ai.zonesgm
	if #zonesgm:Zones() == 0 then
		return true
	end
	local zone = zonesgm:CellZone(i)
	local ZONE = zonesgm:Zone(zone)
	return ZONE ~= nil and ZONE.kind == "land" and not self.TARGET_ZONES[zone]
end

--on the ground, out of our territory and of the zones of the targets, apart from the entries chosen
function StaticAM:canEnter(GROUND, i)
	if GROUND.NETWORKS:Get(i) == 0 or not self:isAway(i) then
		return false
	end
	local state = self.ai.controlam:TerritoryAt("G", i)
	if state ~= "neutral" and state ~= "enemy" then
		return false
	end
	local grid, NEXT = self.ai.gridgm, self.NEXT_ENTRIES
	local X, Z = grid:IndexToGrid(i)
	for n = 1, #NEXT do
		local otherX, otherZ = grid:IndexToGrid(NEXT[n])
		if math.max(math.abs(otherX - X), math.abs(otherZ - Z)) <= ENTRY_SPACING then
			return false
		end
	end
	return true
end

function StaticAM:fallbackEntries(GROUND, NEXT)
	local control, ecoam = self.ai.controlam, self.ai.ecoam
	for teamId in pairs(self.ai.enemyam.ENEMY_TEAMS) do
		local _, _, isDead = Spring.GetTeamInfo(teamId, false)
		local start = not isDead and ecoam:StartOf(teamId)
		local i = start and control:NearNetwork(GROUND, start)
		if i then
			NEXT[#NEXT + 1] = i
		end
	end
	for _, POINT in ipairs(control:Points()) do
		local i = POINT.ENTRY[MTYPE]
		local near = self.NEAR:Get(POINT.INDEX)
		if POINT.kind == "choke" and i and near > 0 and near <= BORDER and self:isOutside(POINT.INDEX) then
			NEXT[#NEXT + 1] = i
		end
	end
	local last = 0 --once each
	table.sort(NEXT)
	for n = 1, #NEXT do
		if NEXT[n] ~= NEXT[last] then
			last = last + 1
			NEXT[last] = NEXT[n]
		end
	end
	Toolbox.ClearTail(NEXT, last)
end

function StaticAM:isOutside(i)
	local state = self.ai.controlam:TerritoryAt("G", i)
	return state == "neutral" or state == "enemy"
end

-- the targets: the starts of the teams of the alliance, the groups of spots where we have a spot, the cells of the labs
-- of EcoAM

function StaticAM:lookTargets(GROUND)
	local CELLS, KINDS = self.NEXT_TARGETS, self.NEXT_KINDS
	Toolbox.ClearTail(CELLS, 0)
	Toolbox.ClearTail(KINDS, 0)
	local control, ecoam = self.ai.controlam, self.ai.ecoam
	for _, teamId in ipairs(Spring.GetTeamList(self.ai.allyId) or {}) do
		local _, _, isDead = Spring.GetTeamInfo(teamId, false)
		local start = not isDead and ecoam:StartOf(teamId)
		self:addTarget(start and control:NearNetwork(GROUND, start), "base")
	end
	for _, POINT in ipairs(control:Points()) do
		if POINT.kind == "group" and POINT.COUNT.ours > 0 then
			self:addTarget(POINT.ENTRY[MTYPE], "group")
		end
	end
	Toolbox.ClearTail(self.LAB_CELLS, 0)
	for _, i in ipairs(ecoam:LabCells(self.LAB_CELLS)) do
		self:addTarget(control:NearNetwork(GROUND, i), "eco")
	end
	if sameList(CELLS, self.TARGET_CELLS) and sameList(KINDS, self.TARGET_KINDS) then
		return
	end
	self.NEXT_TARGETS, self.TARGET_CELLS = self.TARGET_CELLS, CELLS
	self.NEXT_KINDS, self.TARGET_KINDS = self.TARGET_KINDS, KINDS
	self.TARGETS = {}
	for n, i in ipairs(CELLS) do
		self.TARGETS[n] = { kind = KINDS[n], INDEX = i }
	end
	self.stale, self.freeStale = true, true
	self:lookZones()
end

function StaticAM:lookZones() --the zones of the targets; other ones choose the entries again
	local zonesgm, ZONES = self.ai.zonesgm, self.NEXT_ZONES
	for zone in pairs(ZONES) do
		ZONES[zone] = nil
	end
	local changed = false
	for _, i in ipairs(self.TARGET_CELLS) do
		local zone = zonesgm:CellZone(i)
		ZONES[zone] = true
		changed = changed or not self.TARGET_ZONES[zone]
	end
	for zone in pairs(self.TARGET_ZONES) do
		changed = changed or not ZONES[zone]
	end
	if changed then
		self.TARGET_ZONES, self.NEXT_ZONES = ZONES, self.TARGET_ZONES
		self.entryTotal = nil
	end
end

function StaticAM:addTarget(i, kind) --once each cell
	local CELLS = self.NEXT_TARGETS
	if not i then
		return
	end
	for n = 1, #CELLS do
		if CELLS[n] == i then
			return
		end
	end
	CELLS[#CELLS + 1] = i
	self.NEXT_KINDS[#CELLS] = kind
end

-- the paths: one Dijkstra from all the entries, the cover of the turrets on the steps

function StaticAM:penetrate(GROUND)
	self.stale, self.coverVersion = false, self.ai.coveram.version
	self.dijkstras = self.dijkstras + 1
	self:costs()
	local pathgm = self.ai.pathgm
	pathgm:Dijkstra(GROUND.LINKS, self.ENTRY_CELLS, self.COSTS)
	self:clearPaths()
	local BREACH, WEAK = self.BREACH, self.WEAK
	self.BREACH = {}
	for _, i in ipairs(self.TARGET_CELLS) do
		if pathgm.DISTANCE[i] < FAR then
			self.BREACH[i] = { cost = pathgm.DISTANCE[i], CELLS = self:pathTo(i) }
		end
	end
	self:weak()
	if not self:samePaths(BREACH, WEAK) then
		self:bump()
	end
	self:EchoDebug("paths", #self.ENTRY_CELLS, "entries", #self.TARGET_CELLS, "targets")
end

-- the free paths (order 54, see the top)

--the starts of the teams alive in BASE_X, BASE_Z, the closed cells in NEXT_CLOSED; true if they are not the ones of the
--last free paths, and then they are
function StaticAM:closedChanged()
	local XS, ZS = self.BASE_X, self.BASE_Z
	Toolbox.ClearTail(XS, 0)
	Toolbox.ClearTail(ZS, 0)
	for _, teamId in ipairs(Spring.GetTeamList(self.ai.allyId) or {}) do
		local _, _, isDead = Spring.GetTeamInfo(teamId, false)
		local x, _, z = Spring.GetTeamStartPosition(teamId)
		if not isDead and x then
			XS[#XS + 1], ZS[#ZS + 1] = x, z
		end
	end
	local NEXT, LIST = self.NEXT_CLOSED, self.NEXT_CLOSED_LIST
	for n = #LIST, 1, -1 do
		NEXT:Set(LIST[n], 0)
		LIST[n] = nil
	end
	local alliesam = self.ai.alliesam
	for _, team in ipairs(alliesam.TEAMS) do
		for _, CARD in ipairs(alliesam:List(team, TURRET_KEY)) do
			if CARD.x then
				self:close(CARD.x, CARD.z, CARD.UNIT.RANGE.G)
			end
		end
	end
	local DEFS = self.ai.armygm.DEFS
	for _, AI in ipairs(self.ai.AIs or {}) do
		for _, other in ipairs(AI.builderstm and AI.builderstm.LIST or {}) do
			if other.job == "defence" and not other.buildingID and other.x then
				self:close(other.x, other.z, DEFS[other.defID].RANGE.G)
			end
		end
	end
	local OLD, changed = self.CLOSED, #LIST ~= #self.CLOSED_LIST
	for n = 1, #LIST do
		changed = changed or OLD:Get(LIST[n]) == 0
	end
	if changed then
		self.CLOSED, self.NEXT_CLOSED = NEXT, OLD
		self.CLOSED_LIST, self.NEXT_CLOSED_LIST = LIST, self.CLOSED_LIST
	end
	return changed
end

function StaticAM:close(x, z, range) --the cells out of the bases whose centre is within range of x, z in NEXT_CLOSED
	local grid, NEXT, LIST = self.ai.gridgm, self.NEXT_CLOSED, self.NEXT_CLOSED_LIST
	local here = range > 0 and grid:RawPosToIndex(x, z)
	if not here then
		return
	end
	local X, Z = grid:IndexToGrid(here)
	local R = math.ceil(range / grid.gridSize)
	for cellX = math.max(1, X - R), math.min(grid.gridSideX, X + R) do
		for cellZ = math.max(1, Z - R), math.min(grid.gridSideZ, Z + R) do
			local i = grid:GridToIndex(cellX, cellZ)
			local POS = grid.CELLS[i].POS
			if NEXT:Get(i) == 0 and (POS.x - x) ^ 2 + (POS.z - z) ^ 2 <= range * range then
				if not self:InBases(POS.x, POS.z) then
					NEXT:Set(i, 1)
					LIST[#LIST + 1] = i
				end
			end
		end
	end
end

--two searches with PathGM:Dijkstra on the cells not closed: from the entries, the free path to every base target; from
--the base targets, the next cell toward them of every cell (FREE_NEXT)
function StaticAM:freePaths(GROUND)
	self.freeStale = false
	self.freeSearches = self.freeSearches + 1
	local pathgm, BASES = self.ai.pathgm, self.NEXT_TARGETS
	pathgm:Dijkstra(GROUND.LINKS, self.ENTRY_CELLS, nil, self.CLOSED)
	self.FREE = {}
	Toolbox.ClearTail(BASES, 0)
	for n, i in ipairs(self.TARGET_CELLS) do
		if self.TARGET_KINDS[n] == "base" then
			BASES[#BASES + 1] = i
			if pathgm.DISTANCE[i] < FAR then
				self.FREE[i] = self:pathTo(i, true)
			end
		end
	end
	local NEXT = self.FREE_NEXT
	NEXT:Clear()
	local FROM, ORDER = pathgm.FROM, pathgm.ORDER
	for k = 1, pathgm:Dijkstra(GROUND.LINKS, BASES, nil, self.CLOSED) do
		local i = ORDER[k]
		NEXT:Set(i, FROM[i] == 0 and -1 or FROM[i])
	end
	Toolbox.ClearTail(BASES, 0)
	self:EchoDebug("free paths", #self.CLOSED_LIST, "closed cells")
end

function StaticAM:costs() --COVER_WEIGHT for the cell with most cover of the land, the others by their part of it
	local COVER, COSTS = self.ai.coveram.COVER.G, self.COSTS
	local most = COVER:Max()
	if most <= 0 then
		COSTS:Clear()
		return
	end
	for i = 1, self.ai.gridgm.gridArea do
		COSTS:Set(i, math.floor(COVER_WEIGHT * COVER:Get(i) / most + 0.5))
	end
end

function StaticAM:clearPaths()
	local PATHS, LIST = self.PATHS, self.PATH_CELLS
	for n = #LIST, 1, -1 do
		PATHS:Set(LIST[n], 0)
		LIST[n] = nil
	end
end

function StaticAM:pathTo(i, uncounted) --the cells from the entry to i, counted in PATHS but uncounted
	local FROM, PATHS, LIST = self.ai.pathgm.FROM, self.PATHS, self.PATH_CELLS
	local CELLS = {} ---@type integer[]
	while i ~= 0 do
		CELLS[#CELLS + 1] = i
		if not uncounted and PATHS:Add(i, 1) == 1 then
			LIST[#LIST + 1] = i
		end
		i = FROM[i]
	end
	local count = #CELLS
	for n = 1, math.floor(count / 2) do
		CELLS[n], CELLS[count + 1 - n] = CELLS[count + 1 - n], CELLS[n]
	end
	return CELLS
end

function StaticAM:samePaths(BREACH, WEAK) --the paths and the weak points are the ones of before
	if #WEAK ~= #self.WEAK then
		return false
	end
	for n, OLD in ipairs(WEAK) do
		local NEW = self.WEAK[n] --[[@as table]]
		if OLD.INDEX ~= NEW.INDEX or OLD.kind ~= NEW.kind or OLD.paths ~= NEW.paths or OLD.cover ~= NEW.cover then
			return false
		end
	end
	for i, OLD in pairs(BREACH) do
		local NEW = self.BREACH[i]
		if not NEW or NEW.cost ~= OLD.cost or not sameList(OLD.CELLS, NEW.CELLS) then
			return false
		end
	end
	for i in pairs(self.BREACH) do
		if not BREACH[i] then
			return false
		end
	end
	return true
end

local function weaker(A, B)
	if A.paths ~= B.paths then
		return A.paths > B.paths
	elseif A.cover ~= B.cover then
		return A.cover < B.cover
	elseif A.kind ~= B.kind then
		return A.kind == "choke"
	end
	return A.INDEX < B.INDEX
end

function StaticAM:weak()
	local COVER, PATHS, control = self.ai.coveram.COVER.G, self.PATHS, self.ai.controlam
	local WEAK = {} ---@type table[]
	for _, POINT in ipairs(control:Points()) do
		local i = POINT.INDEX
		if POINT.kind == "choke" and PATHS:Get(i) > 0 then
			WEAK[#WEAK + 1] = { kind = "choke", INDEX = i, POINT = POINT, paths = PATHS:Get(i), cover = COVER:Get(i) }
		end
	end
	for _, i in ipairs(self.PATH_CELLS) do
		if control:TerritoryAt("G", i) == "ours" then
			WEAK[#WEAK + 1] = { kind = "cell", INDEX = i, paths = PATHS:Get(i), cover = COVER:Get(i) }
		end
	end
	table.sort(WEAK, weaker)
	self.WEAK = WEAK
end

-- the numbers of a test game

function StaticAM:stats()
	local at = STATS_FRAMES[self.nextStats]
	if not (DebugGM.LINES.staticStats and at and self.game:Frame() >= at) then
		return
	end
	self.nextStats = self.nextStats + 1
	local base = FAR ---@type number the cheapest path to a base
	for n, i in ipairs(self.TARGET_CELLS) do
		local cost = self:Breach(i)
		if self.TARGET_KINDS[n] == "base" and cost then
			base = math.min(base, cost)
		end
	end
	local choke = "none"
	for _, WEAK in ipairs(self.WEAK) do
		if WEAK.kind == "choke" then
			choke = string.format("%d paths %d cover %d", WEAK.INDEX, WEAK.paths, WEAK.cover)
			break
		end
	end
	Spring.Echo(
		string.format(
			"[SGO static] ally %d frame %d entries %s | weakest choke %s | base breach %s | targets %d dijkstras %d"
				.. " most %d traffic %d cells",
			self.ai.allyId,
			self.game:Frame(),
			table.concat(self.ENTRY_CELLS, ","),
			choke,
			base < FAR and tostring(base) or "none",
			#self.TARGET_CELLS,
			self.dijkstras,
			self.most,
			#self.HOT
		)
	)
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
local LEVEL_COLOURS = { "whiteGlass", "yellowGlass", "redGlass" } ---@type string[] of the traffic, from the lowest
local LEVELS = #LEVEL_COLOURS

function StaticAM:DrawDebug() --the layers that are on
	if not DebugGM.Clear(self) then
		return
	end
	if self.DRAW_LAYERS.traffic then
		self:drawTraffic()
	end
	if self.DRAW_LAYERS.entries then
		self:drawEntries()
	end
	if self.DRAW_LAYERS.breach then
		self:drawBreach()
	end
	if self.DRAW_LAYERS.weak then
		self:drawWeak()
	end
end

function StaticAM:level(i) --of the share of the traffic of the cell, 0 for none
	local traffic = self:Traffic(i)
	return traffic > 0 and math.max(1, math.ceil(LEVELS * traffic)) or 0
end

--a rectangle for every run of cells of the same level on a row, as ZonesGM
function StaticAM:drawTraffic()
	local grid = self.ai.gridgm
	if self.most <= 0 then
		return
	end
	for Z = 1, grid.gridSideZ do
		local level, first = 0, 0
		for X = 1, grid.gridSideX + 1 do
			local i = X <= grid.gridSideX and grid:GridToIndex(X, Z) or 0
			local next = i > 0 and self:level(i) or 0
			if next ~= level then
				if level > 0 then
					self:drawRun(first, grid:GridToIndex(X - 1, Z), COLOURS[LEVEL_COLOURS[level]])
				end
				level, first = next, i
			end
		end
	end
end

function StaticAM:drawRun(first, last, colour)
	local grid = self.ai.gridgm
	local half = grid.gridSizeHalf
	local FIRST, LAST = grid.CELLS[first].POS, grid.CELLS[last].POS
	local corner1 = { x = FIRST.x - half, z = FIRST.z - half }
	local corner2 = { x = LAST.x + half, z = LAST.z + half }
	self.map:DrawRectangle(corner1, corner2, colour, nil, true, CHANNEL)
end

function StaticAM:drawEntries()
	local grid = self.ai.gridgm ---@type table
	for _, i in ipairs(self.ENTRY_CELLS) do
		local label = string.format("entry %.1f", self:Traffic(i))
		self.map:DrawCircle(grid.CELLS[i].POS, grid.gridSizeHalf, COLOURS.purple, label, false, CHANNEL)
	end
end

--a line for every straight stretch of a path, the cost at its target
function StaticAM:drawBreach()
	local CELLS = self.ai.gridgm.CELLS --[[@as table]]
	for _, TARGET in ipairs(self.TARGETS) do
		local cost, PATH = self:Breach(TARGET.INDEX)
		if cost then
			local from, step = 1, nil ---@type integer, number?
			for n = 2, #PATH do
				local next = PATH[n] - PATH[n - 1]
				if step and next ~= step then
					self.map:DrawLine(CELLS[PATH[from]].POS, CELLS[PATH[n - 1]].POS, COLOURS.aqua, nil, false, CHANNEL)
					from = n - 1
				end
				step = next
			end
			local label = string.format("%s %d", TARGET.kind, cost)
			self.map:DrawLine(CELLS[PATH[from]].POS, CELLS[PATH[#PATH]].POS, COLOURS.aqua, label, true, CHANNEL)
		end
	end
end

function StaticAM:drawWeak() --the chokes that paths go through
	for _, WEAK in ipairs(self.WEAK) do
		if WEAK.kind == "choke" then
			local label = string.format("weak %d paths cover %d", WEAK.paths, WEAK.cover)
			self.map:DrawPoint(WEAK.POINT.POS, COLOURS.red, label, CHANNEL)
		end
	end
end

shard_include("static_reach")
