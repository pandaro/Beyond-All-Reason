Toolbox = {} --helpers for every scope: no state, no ai, no game

Toolbox.SECOND = Game.gameSpeed --frames in a second of the game
Toolbox.MINUTE = 60 * Game.gameSpeed --frames
--CAUTION: the engine's numbers are floats, integers are exact up to 2^24: the top of a counter that goes around, and a
--distance farther than any
Toolbox.MAX_VERSION = 16777215
--elmos: a place this close to a base of ours (Players:Base) is in it (AlliesAM:InBase, StaticAM:InBases, order 54)
local BASE_REACH = 1500 --@tune 750 3000
Toolbox.BASE_REACH = BASE_REACH
Toolbox.CELL_COVER = 0.71 --of the side of a cell: a circle from its middle that covers it, a bit over half the diagonal

--the posts of the lines of the army, the keys of MilitaryTM.LINES (military_escort.lua)
Toolbox.FRONT_KEY = 0 --the army
Toolbox.BUILDING_KEY = -1 --our building closest to the enemy, with no line
Toolbox.JOIN_KEY = -2 --the units that wait on the line while the army gathers or pushes
Toolbox.GUARD_KEY = -3 --the group of raiders (raider_tm.lua)
Toolbox.BLOCK_KEY = -4 --the units on their way from the line to the army that is out (tactic_reinforce.lua)

function Toolbox.GoesOut(key) --the units of the post go beyond the line in a push: the army, and the block that goes to it
	return key == Toolbox.FRONT_KEY or key == Toolbox.BLOCK_KEY
end

--elmos of water where an amphibious unit counts as submerged: BAR's land units go no deeper (MAX_SHALLOW of gamedata/movedefs.lua)
local DEEP = 20

--GetGroundHeight clamps x and z to the size of the map less 1 elmo: on the last vertex of a row or column it
--interpolates, and the height of the corner comes back from that
local SQUARE = Game.squareSize --elmos
local EDGE = 0.875 --on the last vertex the read is 1 elmo inside: this far along the square

--order 64 (pandaro): never an aggressive move. A unit of ours put to hold position (CMD.MOVE_STATE 0) by its behaviour,
--if it does not hold it (LabsB, BuildersB, MilitaryB, when it is there): a lab once finished, so its units are born so;
--a unit given, or raised, too. True if the order went
local HOLD_PARAMS = { 0 }
function Toolbox.Hold(game, unitID)
	local _, moveState = Spring.GetUnitStates(unitID, false)
	if not moveState or moveState == 0 then
		return false
	end
	game:GiveOrder(unitID, CMD.MOVE_STATE, HOLD_PARAMS, 0, "1-1")
	return true
end

--the game forbids the building defId to the team, or to its builders of type builderDefId (api_build_blocking.lua: the
--tides and the shipyards on lava, the wind generators where there is little wind, what the options of the match leave
--out): every order for it is refused, wherever. The answer of now: a ban may come and go
local TEAM_KEYS = {} ---@type table<integer, string?> unit def ID -> the name of its rules param
local BUILDER_KEYS = {} ---@type table<integer, table<integer, string>?> builder def ID -> unit def ID -> the same
---@return boolean
function Toolbox.IsForbidden(teamId, defId, builderDefId)
	local key = TEAM_KEYS[defId] or "unitdef_blocked_" .. defId
	TEAM_KEYS[defId] = key
	if Spring.GetTeamRulesParam(teamId, key) ~= nil then
		return true
	elseif not builderDefId then
		return false
	end
	local KEYS = BUILDER_KEYS[builderDefId] or {}
	BUILDER_KEYS[builderDefId] = KEYS
	KEYS[defId] = KEYS[defId] or "builder_blocked_" .. builderDefId .. "_" .. defId
	return Spring.GetTeamRulesParam(teamId, KEYS[defId]) ~= nil
end

function Toolbox.Distance(x1, z1, x2, z2) --elmos between two points of the map
	return math.sqrt((x1 - x2) ^ 2 + (z1 - z2) ^ 2)
end

function Toolbox.DistanceSquared(x1, z1, x2, z2) --the square of Distance, to compare without the root
	local dx, dz = x1 - x2, z1 - z2
	return dx * dx + dz * dz
end

--elmos from x, z along the count points of ROAD (x and z of each, in a row), after length elmos already done (0 if nil);
--and the last point, x, z with none
function Toolbox.RoadLength(ROAD, count, x, z, length)
	length = length or 0
	for n = 1, count do
		local nextX, nextZ = ROAD[2 * n - 1], ROAD[2 * n]
		length = length + Toolbox.Distance(x, z, nextX, nextZ)
		x, z = nextX, nextZ
	end
	return length, x, z
end

function Toolbox.Ramp(x, low, high) --x linear from 0 at low to 1 at high
	return math.min(math.max((x - low) / (high - low), 0), 1)
end

--the middle of the first count behaviours of LIST, and how many units it is of: the ones that are there; nil, nil, 0
--with none
function Toolbox.Middle(LIST, count)
	local sumX, sumZ, placed = 0, 0, 0 ---@type number, number, integer
	for n = 1, count do
		local x, z = LIST[n]:Position()
		if x then
			sumX, sumZ, placed = sumX + x, sumZ + z, placed + 1
		end
	end
	if placed == 0 then
		return nil, nil, 0
	end
	return sumX / placed, sumZ / placed, placed
end

function Toolbox.SlowestSpeed(LIST) --of the behaviours of LIST, in elmos a second; 0 with none
	local least = math.huge ---@type number
	for n = 1, #LIST do
		least = math.min(least, LIST[n].UNIT.speed or 0)
	end
	return least < math.huge and least or 0
end

function Toolbox.ClearTail(list, n) --drop what a longer use left in list after n: 0 empties it
	for k = #list, n + 1, -1 do
		list[k] = nil
	end
end

function Toolbox.Drop(LIST, value) --the first value equal out of LIST, the others in their order; true if it was there
	for n = 1, #LIST do
		if LIST[n] == value then
			table.remove(LIST, n)
			return true
		end
	end
	return false
end

--sets of nodes, PARENT[node] the parent of the node (itself for a root): the root of the set of node, halving the path
function Toolbox.Find(PARENT, node)
	local up = PARENT[node]
	while up ~= node do
		local upper = PARENT[up]
		PARENT[node] = upper
		node, up = upper, PARENT[upper]
	end
	return node
end

function Toolbox.Union(PARENT, root, other) --two roots: the higher goes under the lower, so a root is the first node of its set
	if root < other then
		PARENT[other] = root
		return root
	end
	PARENT[root] = other
	return other
end

--the heights of the corners of the squares in the row of vertices w (from 0, sideX + 1 by sideZ + 1 in the map), as
--the heightmap holds them, in CORNERS: vertex v at CORNERS[v + base]; BEFORE is the row w - 1 in the same way (read on
--the last row only). The engine reads the ground up to 1 elmo from the end of the map: the last row and column are
--worked out from there and from the corner before
function Toolbox.ReadCorners(CORNERS, BEFORE, w, sideX, sideZ, base)
	local getHeight = Spring.GetGroundHeight
	local last = w == sideZ
	local z = last and w * SQUARE - 1 or w * SQUARE
	for v = 0, sideX - 1 do
		local height = getHeight(v * SQUARE, z)
		if last then --along Z from the corner above
			height = BEFORE[v + base] + (height - BEFORE[v + base]) / EDGE
		end
		CORNERS[v + base] = height
	end
	local height = getHeight(sideX * SQUARE - 1, z)
	if last then --the corner of the map, from the triangle of its two neighbours
		height = (height - (1 - EDGE) * (CORNERS[sideX - 1 + base] + BEFORE[sideX + base])) / (1 - 2 * (1 - EDGE))
	else
		height = CORNERS[sideX - 1 + base] + (height - CORNERS[sideX - 1 + base]) / EDGE
	end
	CORNERS[sideX + base] = height
end

--the squares of a block of side by side squares, from 0, column and row: index column * side + row + 1. Is the
--rectangle of wide by deep squares from column, row free of what Fill marked (outside the block counts as free)
function Toolbox.IsClear(SQUARES, side, column, row, wide, deep)
	for c = math.max(0, column), math.min(side - 1, column + wide - 1) do
		for r = math.max(0, row), math.min(side - 1, row + deep - 1) do
			if SQUARES[c * side + r + 1] then
				return false
			end
		end
	end
	return true
end

function Toolbox.Fill(SQUARES, side, column, row, wide, deep) --mark the rectangle
	for c = math.max(0, column), math.min(side - 1, column + wide - 1) do
		for r = math.max(0, row), math.min(side - 1, row + deep - 1) do
			SQUARES[c * side + r + 1] = true
		end
	end
end

Toolbox.LAYERS = { "G", "A", "S" } ---@type string[] surface, air, submerged

function Toolbox.LayerAt(UNIT, depth) --the layer that a unit of type UNIT counts in, where the water is this deep
	if UNIT.LAYER ~= "X" then
		return UNIT.LAYER
	end
	return depth > DEEP and "S" or "G"
end

--a factory that makes some unit that flies; UNITS is ArmyGM.UNITS
function Toolbox.MakesAir(UNIT, UNITS)
	if not UNIT.isFactory then
		return false
	end
	for _, name in ipairs(UNIT.BUILDS) do
		local BUILT = UNITS[name]
		if BUILT and BUILT.mtype == "air" then
			return true
		end
	end
	return false
end

--a builder (BuildersB) goes to make a tower that shoots, not there yet: of the defence, or the light laser one of the
--base and of the retreat
function Toolbox.TowerPromised(builder)
	local job = builder.job
	return (job == "defence" or job == "llt") and not builder.buildingID and builder.x ~= nil
end

--a tower of ours against what comes on the surface, on land and on the water (order 147): its range on the ground, or
--afloat for the torpedo launcher, that hits nothing on land; 0 for a tower of the air only
function Toolbox.GuardRange(UNIT)
	local RANGE = UNIT.RANGE
	local ground = RANGE.G or 0
	return ground > 0 and ground or RANGE.W or 0
end

--x, z, so far from it (squared), is in that range; of the torpedo launcher only a place in the water: it closes nothing on land
function Toolbox.Guards(UNIT, x, z, squared)
	local range = Toolbox.GuardRange(UNIT)
	return range > 0 and squared <= range * range and ((UNIT.RANGE.G or 0) > 0 or Spring.GetGroundHeight(x, z) < 0)
end

--what the weapons hit: the layers, and W, what is in the water but not under it. A weapon that hits more than one is whole
--in each of them: read only one
Toolbox.THREAT_LAYERS = { "G", "A", "S", "W" } ---@type string[]

local function isAfloat(UNIT, depth) --of a unit that counts in the layer G
	if UNIT.LAYER == "X" then
		return depth > 0
	end
	return UNIT.mtype == "shp" or UNIT.isImmobile and UNIT.needsWater or UNIT.floats and depth > 0
end

function Toolbox.ThreatLayerAt(UNIT, depth) --the layer of threat for a unit of type UNIT, where the water is this deep
	local layer = Toolbox.LayerAt(UNIT, depth)
	if layer == "G" and isAfloat(UNIT, depth) then
		return "W"
	end
	return layer
end

function Toolbox.ThreatKind(UNIT) --two types of the same kind have the same layer of threat, whatever the depth
	if UNIT.LAYER ~= "G" then
		return UNIT.LAYER
	end
	return isAfloat(UNIT, 0) and "W" or isAfloat(UNIT, 1) and "floats" or "G"
end

--where a dot of the radar is -> the layers it may hit: on the ground G, on the water W, under it S and W, in the air A
local DOT_HITS = { G = { "G" }, W = { "W" }, A = { "A" }, S = { "S", "W" } } ---@type table<string, string[]>

--the layers that a dot of the radar (an ENEMY of EnemyAM with no UNIT: its layer, afloat) may hit
function Toolbox.DotHits(ENEMY)
	return DOT_HITS[ENEMY.layer == "G" and ENEMY.afloat and "W" or ENEMY.layer]
end

--the threat of a unit is full up to its range: the weight at the range, see GridGM:Spread
Toolbox.THREAT_EDGE = 1 --@tune 0.5 1
local MIN_THREAT = 0.5 --of a cell, in metal: less is what the floats leave when a threat is taken away
Toolbox.MIN_THREAT = MIN_THREAT

function Toolbox.NewChanged() --the lists of CHANGED, empty
	local CHANGED = {} ---@type table<string, integer[]>
	for _, layer in ipairs(Toolbox.THREAT_LAYERS) do
		CHANGED[layer] = {}
	end
	return CHANGED
end

function Toolbox.NewThreat(grid) --dense layers of threat, by the layer the weapons hit
	local THREAT = {} ---@type table<string, table>
	for _, layer in ipairs(Toolbox.THREAT_LAYERS) do
		THREAT[layer] = grid:NewDense()
	end
	return THREAT
end

--CHANGED, optional, is layer -> the list that takes the cells that go from 0 to more than 0 (Add) or back (Remove)
function Toolbox.AddThreat(grid, THREAT, UNIT, i, CHANGED) --spread the threat of a unit in the cell i
	for _, layer in ipairs(Toolbox.THREAT_LAYERS) do
		local threat = UNIT.THREAT[layer]
		if threat > 0 then
			local range = grid:RangeInCells(UNIT.RANGE[layer])
			grid:Spread(THREAT[layer], i, threat, range, Toolbox.THREAT_EDGE, CHANGED and CHANGED[layer])
		end
	end
end

function Toolbox.RemoveThreat(grid, THREAT, UNIT, i, CHANGED) --take away what AddThreat added
	for _, layer in ipairs(Toolbox.THREAT_LAYERS) do
		local threat = UNIT.THREAT[layer]
		if threat > 0 then
			local range = grid:RangeInCells(UNIT.RANGE[layer])
			grid:Spread(THREAT[layer], i, -threat, range, Toolbox.THREAT_EDGE, CHANGED and CHANGED[layer], MIN_THREAT)
			grid:Trim(THREAT[layer], i, range, MIN_THREAT)
		end
	end
end

--the only colours of the debug drawings, red, green, blue and alpha: a new one goes here
---@type table<string, number[]>
Toolbox.COLOURS = {
	red = { 1, 0, 0, 1 },
	green = { 0, 1, 0, 1 },
	blue = { 0, 0, 1, 1 },
	aqua = { 0, 1, 1, 1 },
	yellow = { 1, 1, 0, 1 },
	purple = { 1, 0, 1, 1 },
	white = { 1, 1, 1, 1 },

	--transparent, to fill the cells
	redGlass = { 1, 0, 0, 0.3 },
	greenGlass = { 0, 1, 0, 0.3 },
	blueGlass = { 0, 0, 1, 0.3 },
	navyGlass = { 0, 0, 0.5, 0.3 },
	skyGlass = { 0.3, 0.6, 1, 0.3 },
	aquaGlass = { 0, 1, 1, 0.3 },
	yellowGlass = { 1, 1, 0, 0.3 },
	purpleGlass = { 1, 0, 1, 0.3 },
	whiteGlass = { 1, 1, 1, 0.3 },
	blackGlass = { 0, 0, 0, 0.3 },
}
