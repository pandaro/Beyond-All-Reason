-- A small game for the real modules of SGO: all of them, but BuildGM, ArmyGM and the tables that MapGM reads from the
-- terrain, which are invented. The calendar of ai.lua, the order of modules.lua, the events in the order of the
-- framework, and an engine that carries out the orders: units walk, build, shoot and die. Nothing in it is random but
-- math.random of SGO, by a seed: the same game twice gives the same orders
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local ROOT = "luarules/gadgets/ai/"
local TEAM, ALLY, ENEMY = SgoTeam.TEAM, SgoTeam.ALLY, SgoTeam.ENEMY_TEAM
local GAIA = 9
local CMD = SgoTeam.CMD
local CELL = 256
local STEP = 15 -- frames between two steps of the engine
local REACH = 130 -- elmos a builder builds from
local STRIDE = 3 -- times the speed of the units: a small map, a short game

-- "." land, "#" where nobody goes
local MAP = {
	"............",
	"............",
	".....##.....",
	".....##.....",
	"............",
	".....##.....",
	"............",
	"............",
}

local SPOTS = {}
for _, PLACE in ipairs({
	{ 2, 4 },
	{ 1, 5 },
	{ 2, 6 },
	{ 3, 3 },
	{ 4, 5 },
	{ 4, 1 },
	{ 4, 8 },
	{ 6, 1 },
	{ 7, 5 },
	{ 6, 8 },
	{ 9, 2 },
	{ 9, 5 },
	{ 9, 7 },
	{ 11, 3 },
	{ 11, 6 },
	{ 12, 4 },
}) do
	SPOTS[#SPOTS + 1] = { x = PLACE[1] * CELL - 64, y = 10, z = PLACE[2] * CELL - 64, metal = 2 }
end

local LAND = { "bot", "veh", "amp", "hov", "spider" } -- the mtypes of the map
local FINE_SIZE = 64 -- elmos of a square of MapGM.FINE

local SEED = 20270102 -- of math.random
local MEX_METAL, PANEL_ENERGY = 8, 56 -- of an extractor and of a solar or wind, in a second
local BUILD_FRAMES = 0.5 -- of a builder, for each metal of the building

local SgoGame = { TEAM = TEAM, CMD = CMD }

-- the map

local function passes(X, Z)
	local row = MAP[Z]
	return row ~= nil and X >= 1 and X <= #row and row:sub(X, X) == "."
end

local function newClass(grid, mtype) -- a class of MapGM: a part for each cell, one component
	local CLASS = { mtype = mtype, nodes = 0, CELL = {}, COMP = {}, NEAR = {}, PORTALS = {} }
	CLASS.FIRST_NODE, CLASS.PARTS = {}, {}
	local PART = {}
	for i = 1, grid.gridArea do
		CLASS.FIRST_NODE[i], CLASS.PARTS[i] = 0, 0
		if passes(grid:IndexToGrid(i)) then
			CLASS.nodes = CLASS.nodes + 1
			CLASS.CELL[CLASS.nodes], CLASS.COMP[CLASS.nodes], PART[i] = i, 1, CLASS.nodes
			CLASS.FIRST_NODE[i], CLASS.PARTS[i] = CLASS.nodes, 1
		end
	end
	for part = 1, CLASS.nodes do
		local X, Z = grid:IndexToGrid(CLASS.CELL[part])
		CLASS.NEAR[part], CLASS.PORTALS[part] = {}, {}
		for _, j in ipairs(grid.NEIGHBOURS[CLASS.CELL[part]]) do
			local nextX, nextZ = grid:IndexToGrid(j)
			if PART[j] and passes(X, nextZ) and passes(nextX, Z) then
				table.insert(CLASS.NEAR[part], PART[j])
				if nextX == X or nextZ == Z then -- the whole side of the cell
					CLASS.PORTALS[part][PART[j]] = { 0, CELL / 8 - 1 }
				end
			end
		end
	end
	return CLASS, PART
end

-- MapGM with the tables that its Init reads from the terrain written by hand
local function newMapGM(world)
	local grid, PARTS = world.grid, {}
	local mapgm = world.env.MapGM()
	mapgm.ai, mapgm.drawDebug = { gridgm = grid }, false
	mapgm:drawLayers()
	mapgm.map = world.grid.map
	mapgm.METALS, mapgm.GEOS, mapgm.metalMap = world.spots, {}, false
	mapgm.BUILDABLE, mapgm.BUILDABLE_SUB = grid:NewDense(1), grid:NewDense(0)
	mapgm.TERRAIN = { DEPTH = grid:NewDense(0) }
	mapgm.RESOURCES = grid:NewLayer(function(CELL)
		CELL.METALS, CELL.GEOS, CELL.metal = {}, {}, 0
	end)
	mapgm:scanSpots(mapgm.METALS, "METALS")
	mapgm:spotGroups()
	mapgm.CLASSES, mapgm.NETWORKS, mapgm.NETWORK_DATA = {}, {}, {}
	for _, mtype in ipairs(LAND) do
		mapgm.CLASSES[mtype], PARTS[mtype] = newClass(grid, mtype)
		mapgm.NETWORKS[mtype] = grid:NewDense(0)
		for i in pairs(PARTS[mtype]) do
			mapgm.NETWORKS[mtype]:Set(i, 1)
		end
		mapgm.NETWORK_DATA[mtype] =
			{ AREA = { mapgm.CLASSES[mtype].nodes }, METALS = { mapgm.METALS }, GEOS = { mapgm.GEOS } }
	end
	mapgm.EXAMPLES = { bot = "armpw", veh = "armtank", amp = "armcom" }
	mapgm.CLASSES.air = { mtype = "air", everywhere = true }
	mapgm.NETWORKS.air = grid:NewDense(1)
	mapgm.NETWORK_DATA.air = { AREA = { grid.gridArea }, METALS = {}, GEOS = {} }
	for _, mtype in ipairs({ "shp", "sub" }) do -- no water: they go nowhere
		mapgm.NETWORKS[mtype] = grid:NewDense(0)
		mapgm.NETWORK_DATA[mtype] = { AREA = {}, METALS = {}, GEOS = {} }
	end
	function mapgm:PartAt(mtype, x, z)
		return PARTS[mtype] and PARTS[mtype][grid:RawPosToIndex(x, z) or 0] or 0
	end
	function mapgm:ComponentAt(mtype, x, z)
		return (mtype == "air" or self:PartAt(mtype, x, z) > 0) and 1 or 0
	end
	function mapgm:ComponentsIn(mtype, i, OUT)
		local there = self.NETWORKS[mtype] and self.NETWORKS[mtype]:Get(i) > 0
		OUT[1], OUT[2] = there and 1 or nil, there and 1024 or nil
		return there and 1 or 0
	end
	function mapgm:Linked(mtype, i, j)
		return self:NetworkAt(mtype, i) > 0 and self:NetworkAt(mtype, j) > 0
	end
	function mapgm:InReach(mtype, x1, z1, x2, z2)
		return self:Reachable(mtype, x1, z1, x2, z2)
	end
	local side = CELL / FINE_SIZE
	local FINE = { size = FINE_SIZE, sideX = #MAP[1] * side, sideZ = #MAP * side, PASS = {}, BIT = { com = 1 } }
	for fz = 0, FINE.sideZ - 1 do
		for fx = 0, FINE.sideX - 1 do
			local open = passes(math.floor(fx / side) + 1, math.floor(fz / side) + 1)
			FINE.PASS[fz * FINE.sideX + fx + 1] = open and 1 or 0
		end
	end
	mapgm.FINE = FINE
	return mapgm
end

-- the fields of ArmyGM that SgoTeam does not write, as it writes them
local DEFAULTS = {
	official = true,
	energyCost = 0,
	buildSpeed = 0,
	buildDistance = 128,
	isBuilder = false,
	isFactory = false,
	canCloak = false,
	stealth = false,
	isTransport = false,
	needsWater = false,
	minWaterDepth = -1000,
	floats = false,
	extractsMetal = 0,
	energyMake = 0,
	windGenerator = 0,
	tidalGenerator = 0,
	energyStorage = 0,
	metalStorage = 0,
	energyConv = 0,
	radarDistance = 0,
	radarDistanceJam = 0,
	sonarDistance = 0,
	arcRange = 0,
	strikeRange = 0,
	strikeDamage = 0,
	dgunRange = 0,
	dgunHalf = 0,
	dgunCost = 0,
	dgunWeapon = 0,
	carries = false,
	paralyzer = false,
	threat = 0,
	artillery = false,
	raider = false,
	hpMetal = 1,
	boomDamage = 0,
	boomRadius = 0,
	boomEdge = 0,
}

local function fillDefs(armygm)
	for _, UNIT in ipairs(armygm.DEFS) do
		for field, value in pairs(DEFAULTS) do
			if UNIT[field] == nil then
				UNIT[field] = value
			end
		end
		UNIT.LAYER = UNIT.mtype == "air" and "A" or "G"
		UNIT.radius = (UNIT.xsize or 2) * 4
		UNIT.DPS_METAL = UNIT.DPS_METAL or { G = 0, A = 0, S = 0, W = 0 }
		UNIT.threat = UNIT.maxRange > 0 and UNIT.metalCost or 0
		UNIT.raider = UNIT.name == "armflea" or UNIT.name == "armpw"
		UNIT.isBuilder = UNIT.isBuilder or UNIT.category == "con" or UNIT.category == "commander"
	end
	armygm.raidRange, armygm.commanderMetal = 261, 2700
end

-- the engine

local function allyOf(team)
	return team == ENEMY and ALLY + 1 or team == TEAM and ALLY or GAIA
end

local function distance(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

local function sortedIDs(units)
	local IDS = {}
	for id in pairs(units) do
		IDS[#IDS + 1] = id
	end
	table.sort(IDS)
	return IDS
end

local function addSpring(game) -- the functions that SgoTeam has not, or has made up
	local world, Spring = game.world, game.world.env.Spring
	local units = world.units
	local function seen(x, z) -- in the sight of a unit of ours
		for _, unit in ipairs(game.OURS) do
			if (unit.x - x) ^ 2 + (unit.z - z) ^ 2 <= unit.UNIT.sightDistance ^ 2 then
				return true
			end
		end
		return false
	end
	game.seen = seen
	Spring.IsPosInLos = function(x, _, z)
		return seen(x, z)
	end
	Spring.IsUnitInLos = function(unitID)
		return units[unitID] ~= nil and units[unitID].inLos == true
	end
	Spring.GetGaiaTeamID = function()
		return GAIA
	end
	Spring.GetTeamList = function(ally)
		return ally == ALLY and { TEAM } or ally == ALLY + 1 and { ENEMY } or ally and {} or { ENEMY, TEAM, GAIA }
	end
	Spring.GetTeamAllyTeamID = allyOf
	Spring.GetTeamInfo = function(team)
		return team, 0, false, true, "armada", allyOf(team)
	end
	Spring.GetTeamLuaAI = function(team)
		return team == TEAM and "SGO" or ""
	end
	Spring.GetAIInfo = function() end
	Spring.TestMoveOrder = function()
		return true
	end
	Spring.GetModOptions = function()
		return {}
	end
	Spring.GetAllFeatures = function()
		return {}
	end
	Spring.GetMapStartPositions = function()
		return {}
	end
	Spring.GetGameRulesParam = function() end
	Spring.GetUnitResources = function()
		return 0, 0, 0, 0
	end
	Spring.GetUnitHealth = function(unitID)
		local unit = units[unitID]
		if unit then
			return unit.hp, unit.hpMost, 0, 0, unit.progress
		end
	end
	Spring.GetUnitIsBeingBuilt = function(unitID)
		local unit = units[unitID]
		if unit then
			return unit.beingBuilt == true, unit.progress
		end
	end
	Spring.GetTeamUnitsByDefs = function(team, DEF_IDS)
		local WANTED, LIST = {}, {}
		for _, defID in ipairs(DEF_IDS) do
			WANTED[defID] = true
		end
		for _, id in ipairs(Spring.GetTeamUnits(team)) do
			LIST[#LIST + 1] = WANTED[units[id].UNIT.defId] and id or nil
		end
		return LIST
	end
	for _, name in ipairs({ "MarkerAddLine", "MarkerAddPoint", "MarkerErasePosition" }) do
		Spring[name] = function(...)
			world.drawings[#world.drawings + 1] = { name, ... }
		end
	end
end

-- the events, to the modules of the alliance and then of the team, as the framework; then to the behaviours of the unit
local function tell(game, event, ...)
	local AIBase = game.world.env.AIBase
	for _, module in ipairs(game.MODULES) do
		if module[event] ~= AIBase[event] then
			module[event](module, ...)
		end
	end
end

local function own(unit, event, ...)
	for _, behaviour in ipairs(unit.BEHAVIOURS) do
		behaviour[event](behaviour, ...)
	end
end

function SgoGame.add(game, team, name, x, z, progress, builderID) -- a unit comes; progress 1: finished
	local world = game.world
	local UNIT = world.ai.armygm.UNITS[name]
	game.lastID = game.lastID + 1
	local id = game.lastID
	local unit = { id = id, name = name, UNIT = UNIT, team = team, x = x, z = z, facing = 0, progress = 0 }
	unit.hpMost = UNIT.hp > 0 and UNIT.hp or UNIT.category == "commander" and 3000 or UNIT.isImmobile and 800 or 400
	unit.hp, unit.beingBuilt, unit.QUEUE, unit.BEHAVIOURS, unit.moveState = unit.hpMost, true, {}, {}, 0
	world.units[id] = unit
	unit.ENGINE = SgoTeam.engineUnit(world, id)
	tell(game, "UnitCreated", unit.ENGINE, UNIT.defId, team, builderID)
	if team == TEAM then
		for _, class in ipairs(game.BEHAVIOURS[name] or {}) do
			local behaviour = class()
			behaviour:SetAI(world.ai)
			behaviour:SetUnit({
				engineID = id,
				Internal = function()
					return unit.ENGINE
				end,
			})
			behaviour:Init()
			unit.BEHAVIOURS[#unit.BEHAVIOURS + 1] = behaviour
		end
		own(unit, "OwnerCreated", unit.ENGINE, UNIT.defId, team, builderID)
	end
	if progress == 1 then
		SgoGame.finish(game, unit)
	end
	return unit
end

function SgoGame.finish(game, unit)
	unit.beingBuilt, unit.progress = nil, 1
	tell(game, "UnitBuilt", unit.ENGINE, unit.UNIT.defId, unit.team)
	own(unit, "OwnerBuilt")
end

function SgoGame.kill(game, unit)
	if game.world.units[unit.id] then
		unit.hp, unit.dying = 0, true
		tell(game, "UnitDead", unit.ENGINE)
		own(unit, "OwnerDead")
		game.world.units[unit.id] = nil
		game.deaths = game.deaths + (unit.team == TEAM and 1 or 0)
	end
end

local function newOrder(cmd, PARAMS, timeout)
	return { cmd = cmd, PARAMS = PARAMS or {}, timeout = timeout }
end

-- an order of world.orders in the queue of its unit: shift behind the others, INSERT before them, REMOVE takes away
local function take(game, ORDER)
	local unit = game.world.units[ORDER.unit]
	if not unit then
		return
	end
	local QUEUE = unit.QUEUE
	for n, cmd in ipairs(ORDER.commands) do
		local PARAMS, options = ORDER.params and ORDER.params[n] or {}, ORDER.options and ORDER.options[n] or 0
		if cmd == CMD.INSERT then
			table.insert(QUEUE, 1, newOrder(PARAMS[2], { PARAMS[4] }, ORDER.timeout))
		elseif cmd == CMD.REMOVE then
			for k = #QUEUE, 1, -1 do
				if QUEUE[k].cmd == PARAMS[1] then
					table.remove(QUEUE, k)
				end
			end
		elseif unit.UNIT.isFactory then
			if cmd < 0 then
				QUEUE[#QUEUE + 1] = newOrder(cmd)
			elseif cmd == CMD.MOVE then
				unit.rallyX, unit.rallyZ = PARAMS[1], PARAMS[3]
			end
		elseif cmd < 0 or cmd == CMD.WAIT or (cmd >= CMD.MOVE and cmd < CMD.MOVE_STATE) or cmd == CMD.RECLAIM then
			if options ~= CMD.OPT_SHIFT then
				for k = #QUEUE, 1, -1 do
					QUEUE[k] = nil
				end
			end
			QUEUE[#QUEUE + 1] = newOrder(cmd, PARAMS, ORDER.timeout)
		end
	end
	unit.idle = false
end

local function walk(unit, x, z, reach) -- a step toward x, z; true when it is there
	local far = math.sqrt((unit.x - x) ^ 2 + (unit.z - z) ^ 2)
	if far <= reach then
		unit.vx, unit.vz = 0, 0
		return true
	end
	local way = math.min(far, unit.UNIT.speed * STRIDE * STEP / 30)
	unit.vx, unit.vz = (x - unit.x) / far * way / STEP, (z - unit.z) / far * way / STEP
	unit.x, unit.z = unit.x + (x - unit.x) / far * way, unit.z + (z - unit.z) / far * way
	return far - way <= reach
end

local function work(game, builder, building) -- a step of a builder on a building; true when it is finished
	local part = STEP / (30 + BUILD_FRAMES * building.UNIT.metalCost)
	building.progress = math.min(1, building.progress + part)
	game.used = game.used + building.UNIT.metalCost * part
	builder.building = building.id
	if building.progress >= 1 and building.beingBuilt then
		SgoGame.finish(game, building)
	end
	return building.progress >= 1
end

-- a step of the first order of the unit; true when it is over
local function carryOut(game, unit, ORDER)
	local units, PARAMS, cmd = game.world.units, ORDER.PARAMS, ORDER.cmd
	unit.building = nil
	if unit.UNIT.isFactory then
		local MADE = units[ORDER.id or 0]
		if not ORDER.id then
			local name = game.world.DEFS[-cmd].name
			ORDER.id = SgoGame.add(game, unit.team, name, unit.x, unit.z + 16, 0, unit.id).id
		elseif not MADE then
			return true
		elseif work(game, unit, MADE) then
			if units[MADE.id] and #MADE.QUEUE == 0 then
				MADE.QUEUE[1] = newOrder(CMD.MOVE, { unit.rallyX or unit.x, 0, unit.rallyZ or unit.z + 120 })
			end
			return true
		end
		return false
	elseif cmd < 0 then
		if not walk(unit, PARAMS[1], PARAMS[3], REACH) then
			return false
		end
		local building = units[ORDER.id or 0]
		if not ORDER.id then
			for _, other in ipairs(game.LIST) do -- what stands there
				if other.UNIT.isImmobile and distance(other, { x = PARAMS[1], z = PARAMS[3] }) < 24 then
					if other.team ~= unit.team or not other.beingBuilt then
						return true
					end
					building = other
				end
			end
			building = building
				or SgoGame.add(game, unit.team, game.world.DEFS[-cmd].name, PARAMS[1], PARAMS[3], 0, unit.id)
			ORDER.id = building.id
		end
		return not units[ORDER.id] or work(game, unit, units[ORDER.id])
	elseif cmd == CMD.MOVE or cmd == CMD.FIGHT then
		return walk(unit, PARAMS[1], PARAMS[3], 16)
	elseif cmd == CMD.PATROL then
		return false
	elseif cmd == CMD.ATTACK then
		local target = units[PARAMS[1]]
		return not target or walk(unit, target.x, target.z, unit.UNIT.maxRange) and false
	elseif cmd == CMD.GUARD then
		local leader = units[PARAMS[1]]
		if not leader then
			return true
		elseif walk(unit, leader.x, leader.z, REACH) then
			local building = leader.beingBuilt and leader or units[leader.building or 0]
			if building and building.beingBuilt then
				work(game, unit, building)
			end
		end
		return false
	elseif cmd == CMD.RECLAIM and not PARAMS[3] then
		local target = units[PARAMS[1]]
		if target and walk(unit, target.x, target.z, REACH) then
			target.hp = target.hp - target.hpMost * STEP / 60
			if target.hp <= 0 then
				SgoGame.kill(game, target)
			end
		end
		return not units[PARAMS[1]]
	elseif cmd == CMD.WAIT then
		return false
	end
	return true
end

local function obey(game, unit)
	local QUEUE = unit.QUEUE
	local ORDER = QUEUE[1]
	if ORDER and (ORDER.timeout and game.world.frame > ORDER.timeout or carryOut(game, unit, ORDER)) then
		for k = 1, #QUEUE do
			if QUEUE[k] == ORDER then
				table.remove(QUEUE, k)
				break
			end
		end
	end
	if #QUEUE == 0 then
		unit.vx, unit.vz = 0, 0
		if not unit.idle and not unit.beingBuilt then
			unit.idle = true
			tell(game, "UnitIdle", unit.ENGINE)
			own(unit, "OwnerIdle")
		end
	end
end

local function showQueue(unit) -- what Spring.GetUnitCurrentCommand and GetFactoryCommands read
	local FIRST, LAST = unit.QUEUE[1], unit.QUEUE[#unit.QUEUE]
	unit.cmd, unit.cmdParam, unit.lastCmd, unit.mark, unit.queue = nil, nil, nil, nil, {}
	if LAST and LAST.cmd == CMD.WAIT then
		unit.mark, LAST = LAST.PARAMS[1], unit.QUEUE[#unit.QUEUE - 1]
	end
	if FIRST and FIRST.cmd ~= CMD.WAIT then
		unit.cmd, unit.cmdParam, unit.lastCmd = FIRST.cmd, FIRST.PARAMS[1], LAST and LAST.cmd
		unit.queue[1] = { id = FIRST.cmd }
	end
end

local function fight(game) -- every armed unit at the closest one of the others in its range
	local OURS, FOES = game.OURS, game.FOES
	local function shoot(LIST, AT)
		for _, unit in ipairs(LIST) do
			local target, least = nil, math.huge
			for _, other in ipairs(unit.beingBuilt and {} or AT) do
				local layer = other.UNIT.mtype == "air" and "A" or "G"
				local far = distance(unit, other)
				if far < least and far <= unit.UNIT.RANGE[layer] and other.hp > 0 then
					target, least = other, far
				end
			end
			if target then
				local damage = unit.UNIT.DPS[target.UNIT.mtype == "air" and "A" or "G"] * STEP / 30
				target.hp = target.hp - damage
				local DAMAGE = {
					Damage = function()
						return damage
					end,
					Attacker = function()
						return unit.ENGINE
					end,
					DamageType = function()
						return 1
					end,
				}
				tell(game, "UnitDamaged", target.ENGINE, unit.ENGINE, DAMAGE)
				own(target, "OwnerDamaged", unit.ENGINE, DAMAGE)
				if target.hp <= 0 then
					SgoGame.kill(game, target)
				end
			end
		end
	end
	shoot(OURS, FOES)
	shoot(FOES, OURS)
end

local function look(game) -- the enemies that come into our sight or leave it
	for _, unit in ipairs(game.FOES) do
		local seen = game.seen(unit.x, unit.z)
		if seen ~= (unit.inLos == true) then
			unit.inLos = seen
			tell(game, seen and "UnitEnteredLos" or "UnitLeftLos", unit.id, unit.team, ALLY, unit.UNIT.defId)
		end
	end
end

local function lists(game) -- the units, by ID: all, ours, theirs
	game.LIST, game.OURS, game.FOES = {}, {}, {}
	for _, id in ipairs(sortedIDs(game.world.units)) do
		local unit = game.world.units[id]
		game.LIST[#game.LIST + 1] = unit
		local LIST = unit.team == TEAM and game.OURS or game.FOES
		LIST[#LIST + 1] = unit
	end
end

local function economy(game) -- the metal by the extractors, the energy by the panels
	local world, mexes, panels = game.world, 0, 0
	for _, unit in ipairs(game.OURS) do
		mexes = mexes + ((unit.UNIT.category == "mex" and not unit.beingBuilt) and 1 or 0)
		panels = panels + ((unit.UNIT.category == "solar" or unit.UNIT.category == "wind") and 1 or 0)
	end
	local metal, energy = 2 + MEX_METAL * mexes, 30 + PANEL_ENERGY * panels
	local used = game.used * 30 / STEP
	world.metal = math.max(0, math.min(world.metalStorage, world.metal + metal * STEP / 30 - game.used))
	world.energy = math.max(0, math.min(world.storage, world.energy + energy * STEP / 30 - 8 * game.used))
	world.flows.metal.income, world.flows.metal.expense, world.flows.metal.pull = metal, used, used
	world.flows.energy.income, world.flows.energy.expense, world.flows.energy.pull = energy, 8 * used, 8 * used
	local LAST = world.history[#world.history]
	LAST.metalProduced = LAST.metalProduced + metal * STEP / 30
	LAST.metalUsed = LAST.metalUsed + game.used
	LAST.energyProduced = LAST.energyProduced + energy * STEP / 30
	LAST.energyUsed = LAST.energyUsed + 8 * game.used
	game.used = 0
	if world.frame % 450 == 0 then
		local NEXT = {}
		for key, value in pairs(LAST) do
			NEXT[key] = value
		end
		NEXT.frame = world.frame
		world.history[#world.history + 1] = NEXT
	end
end

-- the game

local function newContainer(world, scope, wider, id)
	local container = setmetatable(
		{ modules = {}, id = id, allyId = scope ~= "global" and ALLY or nil },
		{ __index = wider }
	)
	function container.Name()
		return "SGO"
	end
	function container.Scope()
		return scope
	end
	container.game, container.map = {}, {}
	setmetatable(container.game, { __index = world.game })
	container.game.ai = container
	setmetatable(container.map, {
		__index = function(_, name)
			return function(_, ...)
				world.drawings[#world.drawings + 1] = { name, ... }
			end
		end,
	})
	return container
end

local FAKES = { "gridgm", "armygm", "mapgm", "buildgm" }

-- the modules as ShardAI:LoadModule gives them to the three objects, and their Init in the order of the framework
local function newModules(game, CLASSES)
	local world = game.world
	local global = newContainer(world, "global", nil, nil)
	local ally = newContainer(world, "ally", global, nil)
	local team = newContainer(world, "team", ally, TEAM)
	global.allyId = nil
	for _, name in ipairs(FAKES) do
		global[name] = world.ai[name]
	end
	local AIS = { team }
	global.AIs, ally.AIs, team.AIs = AIS, AIS, false
	team.ally, team.global, ally.global = ally, global, global
	world.ai, game.MODULES = team, {}
	for _, container in ipairs({ global, ally, team }) do
		for _, class in ipairs(CLASSES) do
			local name = class.internalName and class:internalName()
			if class.Scope and class:Scope() == container.Scope() and not global[name] then
				local module = class()
				container[name] = module
				container.modules[#container.modules + 1] = module
				module:SetAI(container)
			end
		end
		for _, module in ipairs(container.modules) do
			world.env.ai = container
			module:Init()
			game.MODULES[#game.MODULES + 1] = module
		end
	end
end

-- the files of SGO run once each, as in the framework; DEBUG: BLACKBOX, and LINES, the names of the ones on
local function includeOnce(env, DEBUG)
	local RESULTS = {}
	env.shard_include = function(name)
		if RESULTS[name] == nil then
			RESULTS[name] = { env.VFS.Include(ROOT .. "SGO/" .. name .. ".lua") }
			if name == "debug_gm" then
				env.DebugGM.BLACKBOX = DEBUG.BLACKBOX == true
				for line in pairs(env.DebugGM.LINES) do
					env.DebugGM.LINES[line] = DEBUG.LINES == "all" or (DEBUG.LINES or {})[line] == true
				end
			end
		end
		return RESULTS[name][1]
	end
end

-- a new game. DEBUG: what of the debug is on: BLACKBOX; LINES, the names of the lines, or "all"; DRAW, the list of the
-- arguments of the chat command sgodebug, each a list of words. Nothing of it without
function SgoGame.new(DEBUG)
	DEBUG = DEBUG or {}
	local world = SgoTeam.new(SPOTS, #MAP[1], #MAP)
	local env = world.env
	local game =
		{ world = world, lastID = 0, used = 0, deaths = 0, OURS = {}, FOES = {}, LIST = {}, taken = 0, stamped = 0 }
	world.starts[TEAM] = { x = 1.5 * CELL, z = 4.5 * CELL }
	world.starts[ENEMY] = { x = 10.5 * CELL, z = 4.5 * CELL }
	world.history = { { frame = 0, metalProduced = 0, metalUsed = 0, energyProduced = 0, energyUsed = 0 } }
	world.metal, world.energy = 1000, 1000
	local state = SEED
	env.math.random = function(low, high)
		state = (state * 16807) % 2147483647
		local part = state / 2147483647
		if not low then
			return part
		elseif not high then
			low, high = 1, low
		end
		return low + math.floor(part * (high - low + 1))
	end
	env.Game.extractorRadius, env.Game.mapSizeX, env.Game.mapSizeZ = 80, #MAP[1] * CELL, #MAP * CELL
	env.Game.gameSpeed = 30
	addSpring(game)
	fillDefs(world.ai.armygm)
	for defID, UNIT in ipairs(world.DEFS) do
		env.UnitDefs[defID] = { xsize = UNIT.xsize, zsize = UNIT.zsize }
	end
	env.ShardAI = env.class(env.AIBase)
	env.UnitHandler = env.class(env.AIBase)
	includeOnce(env, DEBUG)
	env.shard_include("ai")
	local CLASSES = env.shard_include("modules")
	game.env = env
	world.ai.mapgm = newMapGM(world)
	newModules(game, CLASSES)
	env.ai = world.ai
	game.BEHAVIOURS = env.shard_include("behaviours")
	lists(game)
	for _, WORDS in ipairs(DEBUG.DRAW or {}) do
		world.ai.debuggm:Command(WORDS)
	end
	return game
end

function SgoGame.frame(game) -- a frame: the engine, then the modules in the order of the loader
	local world = game.world
	world.frame = world.frame + 1
	if world.frame % STEP == 0 then
		for n = game.taken + 1, #world.orders do
			take(game, world.orders[n])
		end
		game.taken = #world.orders
		lists(game)
		for _, unit in ipairs(game.LIST) do
			if world.units[unit.id] and not unit.beingBuilt then
				obey(game, unit)
			end
			showQueue(unit)
		end
		lists(game)
		look(game)
		fight(game)
		lists(game)
		economy(game)
	end
	local AIBase = game.env.AIBase
	for _, module in ipairs(game.MODULES) do
		if module.Update ~= AIBase.Update then
			module:Update()
		end
	end
	for n = game.stamped + 1, #world.orders do
		world.orders[n].frame = world.frame
	end
	game.stamped = #world.orders
end

return SgoGame
