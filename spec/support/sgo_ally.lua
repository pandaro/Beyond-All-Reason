-- An ally team object of SGO to run one of its ally modules on: 4 x 3 cells of the real GridGM, invented units, and
-- the module with its Init done. Everything runs in an environment of its own, so no global of the suite changes.
local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local ROOT = "luarules/gadgets/ai/"

local SgoAlly = {
	ALLY = 1, -- the ally team of the object, with teams 1 and 2
	ENEMY_TEAM = 0, -- in ally team 0
	ENEMY_TEAM2 = 3, -- in ally team 0 too
	GAIA_TEAM = 9, -- in ally team 5
	LAND = 1, -- cell 1, 1
	DEEP = 12, -- cell 4, 3: its water is 100 deep
	SHALLOW = 11, -- cell 4, 2: its water is 20 deep
	MOD_OPTIONS = {}, -- what Spring.GetModOptions gives, when the modules are read
}

local ALLY_OF_TEAM = { [0] = 0, [1] = 1, [2] = 1, [3] = 0, [9] = 5 }

local NO_RANGE = { G = 0, A = 0, S = 0, W = 0 }

-- name -> the fields of ArmyGM's UNIT that differ from a ground unit of 100 metal and 500 hp, armed on the ground (its
-- dps: a tenth of its metal in every layer it shoots)
local UNITS = {
	tank = {},
	con = { maxRange = 0, RANGE = NO_RANGE, metalCost = 60 },
	plane = { LAYER = "A", metalCost = 80 },
	sub = { LAYER = "S", metalCost = 200 },
	amphibious = { LAYER = "X", metalCost = 150 },
	turret = { isImmobile = true, metalCost = 300, RANGE = { G = 500, A = 0, S = 0, W = 500 } },
	flak = { isImmobile = true, metalCost = 400, RANGE = { G = 0, A = 900, S = 0, W = 0 }, maxRange = 900 },
	lab = {
		isImmobile = true,
		isFactory = true,
		BUILDS = { "nano", "tank", "armck" },
		metalCost = 700,
		maxRange = 0,
		RANGE = NO_RANGE,
	},
	mex = { category = "mex", isImmobile = true, LAYER = "X", metalCost = 50, maxRange = 0, RANGE = NO_RANGE },
	ship = { mtype = "shp", metalCost = 600, RANGE = { G = 700, A = 0, S = 0, W = 700 }, maxRange = 700 },
	charges = { mtype = "shp", metalCost = 900, RANGE = { G = 0, A = 0, S = 400, W = 0 }, maxRange = 400 },
	hover = { mtype = "hov", metalCost = 120 },
	torpedoes = {
		isImmobile = true,
		needsWater = true,
		metalCost = 180,
		RANGE = { G = 0, A = 0, S = 250, W = 250 },
		maxRange = 250,
	},
	armck = { maxRange = 0, RANGE = NO_RANGE, metalCost = 110, mtype = "bot", BUILDS = { "mex" } },
	geo = { category = "geo", isImmobile = true, metalCost = 500, maxRange = 0, RANGE = NO_RANGE },
	commander = { category = "commander", LAYER = "X", metalCost = 2700, RANGE = { G = 300, A = 0, S = 300, W = 300 } },
	armcom = { category = "commander", LAYER = "X", metalCost = 2700, mtype = "amp" },
	shipyard = {
		isImmobile = true,
		isFactory = true,
		BUILDS = { "mex", "ship" },
		needsWater = true,
		metalCost = 700,
		maxRange = 0,
		RANGE = NO_RANGE,
	},
	nano = { isImmobile = true, BUILDS = { "mex" }, metalCost = 200, maxRange = 0, RANGE = NO_RANGE },
	hat = { isImmobile = true, category = "object", metalCost = 1, maxRange = 0, RANGE = NO_RANGE },
	fighter = { LAYER = "A", mtype = "air", metalCost = 90, maxRange = 400, RANGE = { G = 0, A = 400, S = 0, W = 0 } },
	airlab = {
		isImmobile = true,
		isFactory = true,
		BUILDS = { "con", "fighter" },
		metalCost = 800,
		maxRange = 0,
		RANGE = NO_RANGE,
	},
	silo = { isImmobile = true, category = "nuke", techLevel = 2, metalCost = 8000, maxRange = 0, RANGE = NO_RANGE },
	-- the armed units of level 2
	tank2 = { techLevel = 2, metalCost = 400 },
	bot2 = { techLevel = 2, metalCost = 250, mtype = "bot" },
	plane2 = { techLevel = 2, LAYER = "A", mtype = "air", metalCost = 300 },
	ship2 = { techLevel = 2, mtype = "shp", metalCost = 900 },
	fusion = {
		isImmobile = true,
		category = "fusion",
		techLevel = 2,
		energyMake = 750,
		metalCost = 3300,
		maxRange = 0,
		RANGE = NO_RANGE,
	},
	-- the planes of the threat of the air (order 63): a gunship and a bomber hit the ground; a scout, a builder do not
	gunship = { LAYER = "A", mtype = "air", category = "gunship", metalCost = 150 },
	bomber = {
		LAYER = "A",
		mtype = "air",
		category = "bomber",
		metalCost = 140,
		RANGE = { G = 200, A = 0, S = 0, W = 0 },
	},
	airscout = { LAYER = "A", mtype = "air", category = "airscout", metalCost = 30, maxRange = 0, RANGE = NO_RANGE },
	aircon = { LAYER = "A", mtype = "air", category = "builder", metalCost = 110, maxRange = 0, RANGE = NO_RANGE },
	drone = { LAYER = "A", mtype = "air", category = "drone", metalCost = 20 }, -- armed on the ground
}

-- the index of a name is its unit def ID
local NAMES = { "tank", "con", "plane", "sub", "amphibious", "turret", "flak" }
for _, name in ipairs({ "lab", "mex", "hat", "ship", "hover", "torpedoes", "commander", "charges", "armck", "geo" }) do
	NAMES[#NAMES + 1] = name
end
NAMES[#NAMES + 1] = "armcom"
NAMES[#NAMES + 1] = "shipyard"
NAMES[#NAMES + 1] = "nano"
NAMES[#NAMES + 1] = "fighter"
NAMES[#NAMES + 1] = "airlab"
NAMES[#NAMES + 1] = "silo"
NAMES[#NAMES + 1] = "fusion"
for _, name in ipairs({ "tank2", "bot2", "plane2", "ship2" }) do
	NAMES[#NAMES + 1] = name
end
for _, name in ipairs({ "gunship", "bomber", "airscout", "aircon", "drone" }) do
	NAMES[#NAMES + 1] = name
end

local function newDefs()
	local DEFS, ids = {}, {}
	for _, name in ipairs(NAMES) do
		local UNIT = {
			name = name,
			defId = #DEFS + 1,
			LAYER = "G",
			metalCost = 100,
			hp = 500,
			isImmobile = false,
			isFactory = false,
			needsWater = false,
			mtype = "veh",
			BUILDS = {},
			category = "attack",
			maxRange = 300,
			RANGE = { G = 300, A = 0, S = 0, W = 300 },
			strikeRange = 0,
			techLevel = 1,
			energyMake = 0,
			canCloak = false,
			stealth = false,
		}
		for field, value in pairs(UNITS[name]) do
			UNIT[field] = value
		end
		UNIT.THREAT, UNIT.DPS = {}, {} -- a tenth of its metal of damage a second where it shoots
		for layer, range in pairs(UNIT.RANGE) do
			UNIT.THREAT[layer] = range > 0 and UNIT.metalCost or 0
			UNIT.DPS[layer] = range > 0 and UNIT.metalCost / 10 or 0
		end
		DEFS[UNIT.defId], ids[name] = UNIT, UNIT.defId
	end
	return DEFS, ids
end

local function newSpring(world)
	return {
		-- the features: world.features, feature ID -> { defId, metal, energy, x, z, rez = the unit it resurrects as, or "" }
		GetAllFeatures = function()
			local list = {}
			for featureID in pairs(world.features) do
				list[#list + 1] = featureID
			end
			table.sort(list)
			return list
		end,
		GetFeatureDefID = function(featureID)
			return world.features[featureID] and world.features[featureID].defId
		end,
		GetFeatureResources = function(featureID)
			local FEATURE = world.features[featureID]
			if FEATURE then
				local energy = FEATURE.energy or 0
				return FEATURE.metal, FEATURE.metal, energy, energy, 1, 1
			end
		end,
		GetFeatureResurrect = function(featureID)
			return world.features[featureID] and world.features[featureID].rez
		end,
		GetFeaturePosition = function(featureID)
			local FEATURE = world.features[featureID]
			if FEATURE then
				return FEATURE.x, 10, FEATURE.z
			end
		end,
		GetGaiaTeamID = function()
			return SgoAlly.GAIA_TEAM
		end,
		GetTeamList = function(allyId)
			local list = {}
			for _, teamId in ipairs({ 0, 1, 2, 3, 9 }) do
				if allyId == nil or ALLY_OF_TEAM[teamId] == allyId then
					list[#list + 1] = teamId
				end
			end
			return list
		end,
		GetTeamAllyTeamID = function(teamId)
			return ALLY_OF_TEAM[teamId]
		end,
		GetTeamUnits = function(teamId)
			local list = {}
			for unitID, unit in pairs(world.units) do
				if unit.team == teamId then
					list[#list + 1] = unitID
				end
			end
			table.sort(list)
			return list
		end,
		GetTeamUnitCount = function(teamId) -- not the ones with dead
			local count = 0
			for _, unit in pairs(world.units) do
				count = count + (unit.team == teamId and not unit.dead and 1 or 0)
			end
			return count
		end,
		GetTeamUnitDefCount = function(teamId, defID) -- the same, of one type
			local count = 0
			for _, unit in pairs(world.units) do
				local counts = unit.team == teamId and not unit.dead and world.ids[unit.name] == defID
				count = count + (counts and 1 or 0)
			end
			return count
		end,
		GetTeamUnitsByDefs = function(teamId, defIDs) -- from the highest unit ID: the engine's order is no one's
			local wanted, list = {}, {}
			for _, defID in ipairs(defIDs) do
				wanted[defID] = true
			end
			for unitID, unit in pairs(world.units) do
				if unit.team == teamId and wanted[world.ids[unit.name]] and not unit.dead then
					list[#list + 1] = unitID
				end
			end
			table.sort(list, function(a, b)
				return a > b
			end)
			return list
		end,
		GetTeamInfo = function(teamId)
			return teamId, 0, false, true, "armada", ALLY_OF_TEAM[teamId]
		end,
		GetTeamStartPosition = function(teamId)
			local POS = world.starts[teamId]
			if POS then
				return POS.x, 10, POS.z
			end
		end,
		-- the units of a team within radius of x, z (by their middle), by their IDs
		GetUnitsInCylinder = function(x, z, radius, teamId)
			local list = {}
			for unitID, unit in pairs(world.units) do
				if unit.team == teamId and (unit.x - x) ^ 2 + (unit.z - z) ^ 2 <= radius * radius then
					list[#list + 1] = unitID
				end
			end
			table.sort(list)
			return list
		end,
		GetUnitHealth = function(unitID) -- world.units[id].health, of 100
			local unit = world.units[unitID]
			if unit then
				return unit.health or 100, 100
			end
		end,
		GetUnitCurrentCommand = function(unitID) -- world.units[id].cmd, nil if it stands still
			return world.units[unitID] and world.units[unitID].cmd
		end,
		GetUnitTeam = function(unitID)
			return world.units[unitID] and world.units[unitID].team
		end,
		GetUnitDefID = function(unitID)
			return world.ids[world.units[unitID].name]
		end,
		GetUnitPosition = function(unitID) -- world.positionReads: unit ID -> the calls for it
			world.positionReads[unitID] = (world.positionReads[unitID] or 0) + 1
			local unit = world.units[unitID]
			if unit then
				return unit.x, unit.y, unit.z
			end
		end,
		GetUnitBuildFacing = function(unitID)
			return world.units[unitID] and world.units[unitID].facing or 0
		end,
		GetUnitVelocity = function(unitID) -- an immobile unit stands still, a mobile one moves unless it has a speed
			local unit = world.units[unitID]
			if unit then
				local UNIT = world.DEFS[world.ids[unit.name]]
				return unit.vx or 0, 0, unit.vz or 0, unit.speed or UNIT.isImmobile and 0 or 1
			end
		end,
		GetUnitIsDead = function(unitID)
			local unit = world.units[unitID]
			if unit then
				return unit.dead == true
			end
		end,
		GetUnitIsBeingBuilt = function(unitID)
			return world.units[unitID].nanoframe == true
		end,
		GetUnitRulesParam = function(unitID, name) -- unit.RULES: name -> value
			local unit = world.units[unitID]
			return unit and unit.RULES and unit.RULES[name]
		end,
		GetGroundHeight = function(x, z)
			return world.groundAt and world.groundAt(x, z) or world.ground
		end,
		IsPosInLos = function(x, y, z, allyId)
			return world.inLos(x, y, z, allyId)
		end,
		-- in radar: world.inRadar(x, z), none if not given
		IsPosInRadar = function(x, _, z)
			return world.inRadar ~= nil and world.inRadar(x, z)
		end,
		IsUnitInLos = function(unitID)
			return world.units[unitID] ~= nil and world.units[unitID].hidden ~= true
		end,
		-- a line of the black box with the black box off is an error
		Echo = function(line)
			if string.find(line, "^%[SGO bb%]") and not world.env.DebugGM.BLACKBOX then
				error("a line of the black box with the black box off: " .. line, 2)
			end
			world.echoes[#world.echoes + 1] = line
		end,
		GetModOptions = function()
			return SgoAlly.MOD_OPTIONS
		end,
	}
end

-- the part of ControlAM that says where a place is for a team of SGO (WhereFor), the real one, on CONTROL, a made-up
-- ControlAM of ally; what the teams tell of their places is in the real SignalsAM
local PLACES = { "WhereFor" }
function SgoAlly.withPlaces(world, ally, CONTROL)
	if not world.env.ControlAM then
		world.env.VFS.Include(ROOT .. "SGO/control_am.lua")
	end
	for _, name in ipairs(PLACES) do
		CONTROL[name] = assert(world.env.ControlAM[name], name)
	end
	CONTROL.ai = ally
	CONTROL.LANE_CODE, CONTROL.HELD = {}, {} -- the territory, not made: a spec writes its cells
	return CONTROL
end

local function newAlly(world)
	local ally = {
		allyId = SgoAlly.ALLY,
		gridgm = world.grid,
		AIs = { { id = 1 } }, -- team 2 of the alliance is not of SGO
		armygm = { DEFS = world.DEFS, UNITS = {}, LIVING = {}, commanderMetal = 2700 },
		mapgm = { TERRAIN = { DEPTH = world.grid:NewDense() } },
		Name = function()
			return "ShardAlly"
		end,
		Scope = function()
			return "ally"
		end,
		controlam = {
			Changed = function(_, CHANGED) -- takes the lists as ControlAM does, and writes them in world.changed
				local changed = {}
				for layer, list in pairs(CHANGED) do
					changed[layer] = { table.unpack(list) }
					for n = #list, 1, -1 do
						list[n] = nil
					end
				end
				world.changed[#world.changed + 1] = changed
			end,
			TerritoryAt = function(_, class, i) -- world.territories ("class i" -> the state), else ours
				return world.territories[class .. " " .. i] or "ours"
			end,
		},
	}
	for _, UNIT in ipairs(world.DEFS) do
		ally.armygm.UNITS[UNIT.name] = UNIT
	end
	for defId, UNIT in ipairs(world.DEFS) do -- as ArmyGM:living
		local own = not UNIT.isImmobile and UNIT.category ~= "object" and UNIT.category ~= "drone"
		if UNIT.isFactory or own then
			ally.armygm.LIVING[#ally.armygm.LIVING + 1] = defId
		end
	end
	ally.mapgm.TERRAIN.DEPTH:Set(SgoAlly.DEEP, 100)
	ally.mapgm.TERRAIN.DEPTH:Set(SgoAlly.SHALLOW, 20)
	SgoAlly.withPlaces(world, ally, ally.controlam)
	return ally
end

local function newModule(env, world, className)
	local module = env[className]()
	module.ai = world.ally
	module.game = {
		Frame = function()
			return world.frame
		end,
		SendToConsole = function(_, ...)
			world.lines[#world.lines + 1] = { ... }
		end,
	}
	module.map = {}
	for _, name in ipairs({ "DrawRectangle", "DrawPoint", "DrawCircle", "DrawLine", "EraseAll" }) do
		module.map[name] = function(_, ...)
			world.drawings[#world.drawings + 1] = { name, ... }
		end
	end
	module:Init()
	world.ally[module:internalName()] = module
	return module
end

-- The module of SGO/<file>.lua and its world: world.frame, world.ground (height) or world.groundAt(x, z), world.units, world.inLos, what it
-- wrote and drew, what a spec notes of its calls (world.calls).
-- sideX: the cells of the map in X, 4 if nil; the index of a cell does not change with it. sideZ: the cells in Z, 3 if nil.
---@return table module
---@return table world
function SgoAlly.new(file, className, sideX, sideZ)
	local world = { frame = 0, ground = 10, units = {}, lines = {}, drawings = {}, calls = {}, changed = {} }
	world.positionReads = {}
	world.starts = {} -- team -> position
	world.territories = {}
	world.echoes = {} -- the lines of Spring.Echo
	world.features = {} -- feature ID -> { defId, metal, x, z, rez }; feature def 1 is a wreck, 2 a rock
	world.featureDefs = { [1] = { customParams = { fromunit = "armpw" } }, [2] = { customParams = {} } }
	world.DEFS, world.ids = newDefs()
	world.inLos = function()
		return false
	end
	local env = SpecEnv.new({ Spring = newSpring(world), UnitDefs = {}, FeatureDefs = world.featureDefs })
	env.shard_include = function(name)
		env.VFS.Include(ROOT .. "SGO/" .. name .. ".lua")
	end
	for _, name in ipairs({ "class", "aibase", "module" }) do
		env.VFS.Include(ROOT .. "shard_runtime/" .. name .. ".lua")
	end
	env.VFS.Include(ROOT .. "SGO/grid_gm.lua")
	world.grid = env.GridGM()
	world.grid.map = {
		MapDimensions = function()
			return { x = (sideX or 4) * 256 / 8, y = 0, z = (sideZ or 3) * 256 / 8 }
		end,
		GetGroundHeight = function()
			return 10
		end,
	}
	world.grid:Init()

	-- a turn of a module that does its work in steps (Schedule.Steps): the frames of one step go by, then its Update, or
	-- its method of the calendar
	function world:turn(module, method)
		self.frame = self.frame + env.Schedule.STEP
		module[method or "Update"](module)
	end

	-- a unit in the middle of the cell i, or moved there
	function world:place(unitID, name, team, i, y)
		local POS = self.grid.CELLS[i].POS
		local unit = self.units[unitID] or {}
		unit.name, unit.team, unit.x, unit.y, unit.z = name, team, POS.x, y or POS.y, POS.z
		self.units[unitID] = unit
		return unit
	end

	-- the unit as the framework gives it in UnitDead and UnitDamaged
	function world:engineUnit(unitID)
		return {
			ID = function()
				return unitID
			end,
			AllyTeam = function()
				return ALLY_OF_TEAM[self.units[unitID].team]
			end,
			Team = function()
				return self.units[unitID].team
			end,
		}
	end

	world.env = env
	world.ally = newAlly(world)
	if file ~= "scouted_am" then -- the real ScoutedAM: EnemyAM puts the cells of its memory to be explored again
		SgoAlly.add(world, "scouted_am", "ScoutedAM")
	end
	SgoAlly.add(world, "signals_am", "SignalsAM") -- the real one: told the teams and the blobs that go away
	return SgoAlly.add(world, file, className), world
end

-- Another module on the ally object of world, the real one.
---@return table module
function SgoAlly.add(world, file, className)
	world.env.VFS.Include(ROOT .. "SGO/" .. file .. ".lua")
	return newModule(world.env, world, className)
end

-- A made-up AlliesAM for a module that reads the register: the teams of the alliance, none dead, and for List the cards (id, team,
-- defId, UNIT, x, z, finished) of the units of world.units of a team with a key (the category, BUILDING, ARMED, RADAR,
-- UNFINISHED), by ID, with the places as they are now in world.units
---@return table alliesam
function SgoAlly.register(world, TEAMS)
	local function hasKey(UNIT, unit, key)
		if key == "UNFINISHED" then
			return unit.nanoframe == true
		elseif key == "BUILDING" then
			return UNIT.isImmobile == true
		elseif key == "ARMED" then
			return UNIT.isImmobile == true and (UNIT.maxRange or 0) > 0
		elseif key == "RADAR" then
			return UNIT.isImmobile == true and (UNIT.radarDistance or 0) > 0
		end
		return UNIT.category == key
	end
	return {
		TEAMS = TEAMS,
		DEAD = {},
		Start = function(_, teamId)
			local POS = world.starts[teamId]
			if POS then
				return POS.x, POS.z
			end
		end,
		List = function(_, teamId, key)
			local IDS, LIST = {}, {}
			for unitID, unit in pairs(world.units) do
				local UNIT = world.DEFS[world.ids[unit.name]]
				if unit.team == teamId and UNIT and hasKey(UNIT, unit, key) then
					IDS[#IDS + 1] = unitID
				end
			end
			table.sort(IDS)
			for n, unitID in ipairs(IDS) do
				local unit = world.units[unitID]
				local defId = world.ids[unit.name]
				LIST[n] = {
					id = unitID,
					team = unit.team,
					defId = defId,
					UNIT = world.DEFS[defId],
					x = unit.x,
					z = unit.z,
					finished = not unit.nanoframe,
				}
			end
			return LIST
		end,
	}
end

-- the steps that every Update of a module that works in steps (Schedule.Steps) does, its turns at FRAMES: its step
-- only counted (the method stepName, "step" if nil; the turn is the method turnName, "Update" if nil)
function SgoAlly.stepsAt(world, module, FRAMES, stepName, turnName)
	stepName = stepName or "step"
	local count, step = 0, module[stepName]
	module[stepName] = function()
		count = count + 1
	end
	local STEPS = {}
	for n, frame in ipairs(FRAMES) do
		world.frame, count = frame, 0
		module[turnName or "Update"](module)
		STEPS[n] = count
	end
	module[stepName] = step
	return STEPS
end

-- the lines [SGO event] that the players wrote (Players:AddEvent, DebugGM.LINES.event on): kind, team, text (its data)
function SgoAlly.events(world)
	local EVENTS = {}
	for _, line in ipairs(world.echoes) do
		local kind, team, text = line:match("^%[SGO event%] (%S+) team (%d+) ally=%d+ frame=%d+ (.*)$")
		if kind then
			EVENTS[#EVENTS + 1] = { kind = kind, team = tonumber(team), text = text }
		end
	end
	return EVENTS
end

-- the G, A and S of a table, in a row
function SgoAlly.gas(LAYERS)
	return { LAYERS.G, LAYERS.A, LAYERS.S }
end

-- the G, A, S and W of a table, in a row
function SgoAlly.gasw(LAYERS)
	return { LAYERS.G, LAYERS.A, LAYERS.S, LAYERS.W }
end

return SgoAlly
