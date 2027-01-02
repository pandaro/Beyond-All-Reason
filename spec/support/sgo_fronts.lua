---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- A map for FrontsAM, drawn by cells of 256 elmos: "." land, "~" deep water, "#" where nobody goes, "^" a slope for bots
-- alone; "a" and "b" are land with a base of ours and one of theirs, a team each, 1, 2... by rows. The real GridGM, PathGM
-- and FrontsAM; the others made up
local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local PASSES = { bot = { ["."] = true, ["^"] = true }, veh = { ["."] = true }, shp = { ["~"] = true } }

local SgoFronts = {}

-- the class of a mtype as MapGM makes it, with one part for each cell where it passes
local function classOf(grid, GROUND, mtype)
	local CLASS = { mtype = mtype, nodes = 0, CELL = {}, COMP = {}, NEAR = {}, FIRST_NODE = {}, PARTS = {} }
	local PART = {} ---@type table<integer, integer>
	for i = 1, grid.gridArea do
		CLASS.FIRST_NODE[i], CLASS.PARTS[i] = 0, 0
		if PASSES[mtype][GROUND[i]] then
			CLASS.nodes = CLASS.nodes + 1
			CLASS.CELL[CLASS.nodes], PART[i] = i, CLASS.nodes
			CLASS.FIRST_NODE[i], CLASS.PARTS[i] = CLASS.nodes, 1
		end
	end
	local function passes(X, Z)
		return PART[grid:GridToIndex(X, Z)] ~= nil
	end
	for part = 1, CLASS.nodes do
		local X, Z = grid:IndexToGrid(CLASS.CELL[part])
		CLASS.NEAR[part] = {}
		for _, j in ipairs(grid.NEIGHBOURS[CLASS.CELL[part]]) do
			local nextX, nextZ = grid:IndexToGrid(j)
			if PART[j] and (X == nextX or Z == nextZ or passes(X, nextZ) or passes(nextX, Z)) then
				table.insert(CLASS.NEAR[part], PART[j])
			end
		end
	end
	local count = 0
	for part = 1, CLASS.nodes do
		local QUEUE = not CLASS.COMP[part] and { part } or {}
		count = count + #QUEUE
		for _, node in ipairs(QUEUE) do
			CLASS.COMP[node] = CLASS.COMP[node] or count
			for _, near in ipairs(CLASS.NEAR[node]) do
				if not CLASS.COMP[near] then
					CLASS.COMP[near], QUEUE[#QUEUE + 1] = count, near
				end
			end
		end
	end
	return CLASS, PART
end

-- the world of SgoAlly with that map (ROWS) and its spots: world.ally has all of them
---@return table world
function SgoFronts.new(ROWS, METALS)
	local pathgm, world = SgoAlly.new("path_gm", "PathGM", #ROWS[1], #ROWS)
	local ally, grid, GROUND, BASES = world.ally, world.grid, {}, { a = {}, b = {} }
	for Z, row in ipairs(ROWS) do
		for X = 1, #row do
			local char, i = row:sub(X, X), grid:GridToIndex(X, Z)
			if char == "a" or char == "b" then
				table.insert(BASES[char], grid.CELLS[i].POS)
				char = "."
			end
			GROUND[i] = char
		end
	end
	local mapgm, PARTS = { CLASSES = {}, METALS = METALS or {} }, {}
	for mtype in pairs(PASSES) do
		mapgm.CLASSES[mtype], PARTS[mtype] = classOf(grid, GROUND, mtype)
	end
	function mapgm:PartAt(mtype, x, z)
		return PARTS[mtype][grid:RawPosToIndex(x, z) or 0] or 0
	end
	function mapgm:ComponentAt(mtype, x, z)
		return self.CLASSES[mtype] and self.CLASSES[mtype].COMP[self:PartAt(mtype, x, z)] or 0
	end
	function mapgm:Swims(mtype)
		return mtype == "shp"
	end
	function mapgm:Reachable(mtype, x1, z1, x2, z2)
		return self:ComponentAt(mtype, x1, z1) > 0
			and self:ComponentAt(mtype, x1, z1) == self:ComponentAt(mtype, x2, z2)
	end
	function mapgm:InReach(mtype, x1, z1, x2, z2, range) -- by the centres of the cells
		local component = self:ComponentAt(mtype, x1, z1)
		local looks = self:Swims(mtype) and not self:Reachable(mtype, x1, z1, x2, z2)
		for i = 1, looks and grid.gridArea or 0 do
			local POS = grid.CELLS[i].POS
			local near = (POS.x - x2) ^ 2 + (POS.z - z2) ^ 2 <= range * range
			if component > 0 and near and self:ComponentAt(mtype, POS.x, POS.z) == component then
				return true
			end
		end
		return self:Reachable(mtype, x1, z1, x2, z2)
	end
	ally.mapgm = mapgm
	pathgm:Init() -- as many nodes as the parts
	local function side(STARTS)
		local TEAMS, x, z = {}, 0, 0
		for team, POS in ipairs(STARTS) do
			TEAMS[team], x, z = team, x + POS.x / #STARTS, z + POS.z / #STARTS
		end
		local function start(_, team)
			return STARTS[team].x, STARTS[team].z
		end
		return {
			STARTS = STARTS,
			TEAMS = TEAMS,
			DEAD = {},
			ALL = {},
			LIST = {},
			MEMORY = {},
			Base = start,
			Start = start,
			MiddleBase = function()
				return x, z
			end,
		}
	end
	ally.alliesam, ally.enemyam = side(BASES.a), side(BASES.b)
	ally.controlam.EnemyWay = function()
		local x, z = ally.alliesam:MiddleBase()
		local enemyX, enemyZ = ally.enemyam:MiddleBase()
		local dx, dz = enemyX - x, enemyZ - z
		local length = math.sqrt(dx * dx + dz * dz)
		return dx / length, dz / length, enemyX, enemyZ, true, length
	end
	local clock = 0
	world.env.Spring.GetTimerMicros = function()
		clock = clock + 1
		return clock
	end
	world.env.Spring.DiffTimers = function(to, from)
		return to - from
	end
	world.env.Game.squareSize = 8
	SgoAlly.add(world, "fronts_am", "FrontsAM")
	return world
end

return SgoFronts
