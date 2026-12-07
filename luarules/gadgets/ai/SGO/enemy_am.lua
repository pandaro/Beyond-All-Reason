shard_include("toolbox")
shard_include("debug_gm")

EnemyAM = class(Module) --what we know of the enemies, from the events of the los and of the radar

local LAYERS = Toolbox.LAYERS ---@type string[]
local THREAT_LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
local KINDS = { "ARMED", "UNARMED", "UNKNOWN" } --of the mobile enemies
local FLYING = 50 --elmos over the ground or the water: a dot of the radar this high flies
local UNDER = 15 --elmos under the water: a dot this low is submerged, subs go no shallower
local STILL = 0.1 --elmos a frame: a dot of the radar slower than this has not moved, the buildings have 0
--TEMPORARY, the user: an enemy of the army that leaves the los and the radar is not forgotten at once: its metal is
--remembered, and halves every ENEMY_MEMORY_HALF frames (the information gets old, it decides nothing), until it is
--seen again, dies, or is under MEMORY_LEAST. Only the ones that left in our territory or a contested one (TerritoryAM,
--in their layer at the last turn): in a free for all the others fight elsewhere
local ENEMY_MEMORY_HALF = 5400
local MEMORY_LEAST = 1 --metal
local CHANNEL = DebugGM.CHANNELS.enemyam ---@type integer of the drawings

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitVelocity = Spring.GetUnitVelocity
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetGroundHeight = Spring.GetGroundHeight

function EnemyAM:Name()
	return "EnemyAM"
end

function EnemyAM:internalName()
	return "enemyam"
end

function EnemyAM:Scope()
	return "ally"
end

function EnemyAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self:EchoDebug("EnemyAM START")
	self:teams()
	self:sets()
	self:static()
	self:unknownStatic()
	self:mobile()
	self.airFrame = nil ---@type integer? when an enemy that flies, or a lab that makes one, was first seen
	self.airWhy = nil ---@type string? what it was: plane, lab or dot and its name
	self.extractors = 0 ---@type integer the enemy extractors seen, alive
	--of the mobile enemies at the last turn, in metal: the ones that shoot and the dots of the radar; the ones that fly
	self.armyMetal, self.airMetal = 0, 0 ---@type number, number
	--the enemies of the army out of the los and the radar: unit ID -> their metal, and when they left
	self.MEMORY_METAL, self.MEMORY_FRAME = {}, {} ---@type table<integer, number?>, table<integer, integer?>
	self.rememberedMetal = 0 ---@type number at the last turn, with the halving
	self:EchoDebug("EnemyAM STOP")
end

function EnemyAM:Update()
	self:countMobiles()
	self:DrawDebug()
end

-- who is an enemy

function EnemyAM:teams() --the teams of the other ally teams, without the critters of gaia
	self.ENEMY_TEAMS = {} ---@type table<integer, boolean?>
	local gaia = Spring.GetGaiaTeamID()
	for _, teamId in ipairs(Spring.GetTeamList() or {}) do
		if teamId ~= gaia and Spring.GetTeamAllyTeamID(teamId) ~= self.ai.allyId then
			self.ENEMY_TEAMS[teamId] = true
		end
	end
end

function EnemyAM:isEnemy(unitID, unitTeam) --CAUTION: a unit that is dying can still enter the los
	return self.ENEMY_TEAMS[unitTeam] and spGetUnitIsDead(unitID) == false
end

-- the sets: a mobile enemy is in one set, a building never leaves the los

function EnemyAM:sets()
	self.ENEMIES = {} ---@type table<integer, table?> unit ID -> its data
	self.LIST = {} --the same data in a row
	self.ONRADAR = {} ---@type table<integer, boolean?> unit ID -> true, in the los too
end

function EnemyAM:put(unitID, set, UNIT) --in los, radar (its type is not known: no UNIT) or ghost (seen in los, and on radar since)
	local ENEMY = self.ENEMIES[unitID]
	self:forget(unitID)
	if not ENEMY then
		ENEMY = { id = unitID, place = #self.LIST + 1, army = 0 } --place in LIST; army: its metal in armyMetal
		self.ENEMIES[unitID] = ENEMY
		self.LIST[ENEMY.place] = ENEMY
	end
	ENEMY.set = set
	ENEMY.UNIT = UNIT
	if UNIT then --it is mobile, or an object
		self:dropUnknownStatic(ENEMY)
	end
end

--out of its set; the last of LIST takes its place. With remember, its metal in the army at the last turn is remembered
function EnemyAM:drop(unitID, remember)
	local ENEMY = self.ENEMIES[unitID]
	if not ENEMY then
		return
	end
	if remember and ENEMY.army > 0 and self:inOurTerritory(ENEMY) then
		self.MEMORY_METAL[unitID], self.MEMORY_FRAME[unitID] = ENEMY.army, self.game:Frame()
	end
	self:dropUnknownStatic(ENEMY)
	local LIST = self.LIST
	local LAST = LIST[#LIST]
	LIST[ENEMY.place] = LAST
	LAST.place = ENEMY.place
	LIST[#LIST] = nil
	self.ENEMIES[unitID] = nil
end

function EnemyAM:inOurTerritory(ENEMY) --where it was at the last turn
	if not (ENEMY.INDEX and ENEMY.layer) then
		return false
	end
	local state = self.ai.territoryam:TerritoryAt(ENEMY.layer, ENEMY.INDEX)
	return state == "ours" or state == "contested"
end

function EnemyAM:UnitEnteredLos(unitID, unitTeam, allyTeam, unitDefID)
	if not self:isEnemy(unitID, unitTeam) then
		return
	end
	local UNIT = self.ai.armygm.DEFS[unitDefID] ---@type table
	self:EchoDebug("enter los", unitID, UNIT.name)
	if UNIT.isImmobile and UNIT.category ~= "object" then
		self:drop(unitID)
		self:addStatic(unitID, UNIT)
		if Toolbox.MakesAir(UNIT, self.ai.armygm.UNITS) then
			self:airSeen("lab", UNIT.name)
		end
	else
		if UNIT.mtype == "air" and UNIT.category ~= "object" then
			self:airSeen("plane", UNIT.name)
		end
		self.MOVED[unitID] = not UNIT.isImmobile or nil
		self:put(unitID, "los", UNIT) --an object too, so that it is not taken for an unknown dot
	end
end

--the first enemy that flies, or lab that makes one, seen: for the defence against the air (TacticTM)
function EnemyAM:airSeen(kind, name)
	if not self.airFrame then
		self.airFrame, self.airWhy = self.game:Frame(), kind .. ":" .. name
	end
end

function EnemyAM:AirSeen() --when and what, nil if never
	return self.airFrame, self.airWhy
end

function EnemyAM:Extractors() --the enemy extractors seen, alive
	return self.extractors
end

--the metal of the mobile enemies at the last turn that shoot, seen or a ghost, without the commanders, and of the dots of
--the radar that move (at UnknownMetal): the army of the enemy that is known
function EnemyAM:ArmyMetal()
	return self.armyMetal
end

function EnemyAM:AirMetal() --the same of the ones in the air: the threat of the air seen
	return self.airMetal
end

--the metal of the enemies of the army that left the los and the radar, halved every ENEMY_MEMORY_HALF since they left,
--at the last turn
function EnemyAM:RememberedMetal()
	return self.rememberedMetal
end

function EnemyAM:forget(unitID)
	self.MEMORY_METAL[unitID], self.MEMORY_FRAME[unitID] = nil, nil
end

function EnemyAM:remember() --the memory at this turn: the halving, and the ones under MEMORY_LEAST forgotten
	local frame = self.game:Frame()
	local total = 0 ---@type number
	for unitID, metal in pairs(self.MEMORY_METAL) do
		local left = metal * 0.5 ^ ((frame - (self.MEMORY_FRAME[unitID] or frame)) / ENEMY_MEMORY_HALF)
		if left < MEMORY_LEAST then
			self:forget(unitID)
		else
			total = total + left
		end
	end
	self.rememberedMetal = total
end

function EnemyAM:UnitLeftLos(unitID)
	local ENEMY = self.ENEMIES[unitID]
	if not ENEMY then --a building, or not an enemy
		return
	end
	self:EchoDebug("left los", unitID)
	if self.ONRADAR[unitID] then
		self:put(unitID, "ghost", ENEMY.UNIT)
	else
		self:drop(unitID, true)
	end
end

function EnemyAM:UnitEnteredRadar(unitID, unitTeam)
	if not self:isEnemy(unitID, unitTeam) then
		return
	end
	self:EchoDebug("enter radar", unitID)
	self.ONRADAR[unitID] = true
	if not self.ENEMIES[unitID] and not self.STATICS[unitID] then
		self:put(unitID, "radar")
	end
end

function EnemyAM:UnitLeftRadar(unitID)
	self.ONRADAR[unitID] = nil
	local ENEMY = self.ENEMIES[unitID]
	if ENEMY and ENEMY.set ~= "los" then
		self:EchoDebug("left radar", unitID)
		self:drop(unitID, true)
	end
end

function EnemyAM:UnitDead(unit) --dead or of another team, seen or not; one that changes team enters the los again after this
	local unitID = unit:ID()
	self.ONRADAR[unitID] = nil
	self.MOVED[unitID] = nil
	self:drop(unitID)
	self:forget(unitID)
	self:removeStatic(unitID)
end

-- ENEMY_STATIC

local function clearStatic(CELL) --the numbers of a cell, not its list
	CELL.metal = 0
	CELL.factory = false --a factory is there
	for _, layer in ipairs(LAYERS) do
		CELL.METAL[layer] = 0 --by the layer of the buildings
	end
	for _, layer in ipairs(THREAT_LAYERS) do
		CELL.RANGE[layer] = 0 --the longest of their weapons, by the layer they shoot at
	end
end

local function resetStatic(CELL)
	CELL.BUILDINGS = CELL.BUILDINGS or {}
	CELL.METAL = CELL.METAL or {}
	CELL.RANGE = CELL.RANGE or {}
	for n = #CELL.BUILDINGS, 1, -1 do
		CELL.BUILDINGS[n] = nil
	end
	clearStatic(CELL)
end

function EnemyAM:static() --the buildings seen, until they die: only the events change it
	self.STATICS = {} ---@type table<integer, table?> unit ID -> BUILDING
	self.staticVersion = 0 ---@type integer another number when ENEMY_STATIC or UNKNOWN_STATIC changes
	self.ENEMY_STATIC = self.ai.gridgm:NewLayer(resetStatic)
end

function EnemyAM:addStatic(unitID, UNIT) --once
	if self.STATICS[unitID] then
		return
	end
	local x, y, z = spGetUnitPosition(unitID)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return
	end
	local BUILDING = { id = unitID, UNIT = UNIT, INDEX = i, POS = { x = x, y = y, z = z } }
	BUILDING.layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	self.STATICS[unitID] = BUILDING
	self.extractors = self.extractors + (UNIT.category == "mex" and 1 or 0)
	local CELL = self.ENEMY_STATIC:Get(i)
	self.ENEMY_STATIC:Mark(i)
	CELL.BUILDINGS[#CELL.BUILDINGS + 1] = BUILDING
	self:countStatic(CELL, BUILDING)
	self:staticChanged()
	self.ai.threatam:AddStatic(BUILDING)
end

function EnemyAM:removeStatic(unitID) --its cell is counted again: the longest range can be another
	local BUILDING = self.STATICS[unitID]
	if not BUILDING then
		return
	end
	self.STATICS[unitID] = nil
	self.extractors = self.extractors - (BUILDING.UNIT.category == "mex" and 1 or 0)
	self:staticChanged()
	self.ai.threatam:RemoveStatic(BUILDING)
	local CELL = self.ENEMY_STATIC:Get(BUILDING.INDEX)
	for n, OTHER in ipairs(CELL.BUILDINGS) do
		if OTHER == BUILDING then
			table.remove(CELL.BUILDINGS, n)
			break
		end
	end
	if #CELL.BUILDINGS == 0 then
		self.ENEMY_STATIC:Unmark(BUILDING.INDEX)
		return
	end
	clearStatic(CELL)
	for _, OTHER in ipairs(CELL.BUILDINGS) do
		self:countStatic(CELL, OTHER)
	end
end

function EnemyAM:countStatic(CELL, BUILDING) --add a building to the numbers of its cell
	local UNIT = BUILDING.UNIT
	CELL.metal = CELL.metal + UNIT.metalCost
	CELL.METAL[BUILDING.layer] = CELL.METAL[BUILDING.layer] + UNIT.metalCost
	CELL.factory = CELL.factory or UNIT.isFactory
	for _, layer in ipairs(THREAT_LAYERS) do
		CELL.RANGE[layer] = math.max(CELL.RANGE[layer], UNIT.RANGE[layer])
	end
end

local MAX_VERSION = 16777215 --CAUTION: the engine's numbers are floats, integers are exact up to 2^24

function EnemyAM:staticChanged()
	self.staticVersion = self.staticVersion % MAX_VERSION + 1
end

-- UNKNOWN_STATIC: the dots of the radar that never moved. What moves once is mobile until it dies, even if the radar loses it

function EnemyAM:unknownStatic()
	self.UNKNOWN_STATIC = {} ---@type table[] the data of ENEMIES, in LIST too: INDEX, the cell, and metal, the guess
	self.MOVED = {} ---@type table<integer, boolean?> unit ID -> true, seen moving on radar or seen in los to be mobile
end

function EnemyAM:isUnknownStatic(ENEMY) --a dot of the radar; one in the air is mobile, even if it stays still
	if not self.MOVED[ENEMY.id] then
		local _, _, _, speed = spGetUnitVelocity(ENEMY.id)
		self.MOVED[ENEMY.id] = ENEMY.layer == "A" or speed > STILL or nil
	end
	return not self.MOVED[ENEMY.id]
end

function EnemyAM:countUnknownStatic(ENEMY, i, guess) --it is in the cell i; its metal is the guess of the first turn it is seen
	local LIST = self.UNKNOWN_STATIC
	if not ENEMY.unknownPlace then
		ENEMY.unknownPlace = #LIST + 1
		LIST[ENEMY.unknownPlace] = ENEMY
		ENEMY.metal = guess
		self:staticChanged()
	elseif ENEMY.INDEX ~= i then
		self:staticChanged()
	end
end

function EnemyAM:dropUnknownStatic(ENEMY) --if it is there; the last one takes its place
	local place = ENEMY.unknownPlace ---@type integer?
	if not place then
		return
	end
	local LIST = self.UNKNOWN_STATIC
	local LAST = LIST[#LIST] ---@type table
	LIST[place] = LAST
	LAST.unknownPlace = place
	LIST[#LIST] = nil
	ENEMY.unknownPlace = nil
	self:staticChanged()
end

-- ENEMY_MOBILE

function EnemyAM:mobile() --ENEMY_MOBILE[kind][layer], dense: the metal of the mobile enemies
	local grid = self.ai.gridgm
	self.ENEMY_MOBILE = {} ---@type table<string, table<string, table>>
	self.MOBILE_LAYERS = {} --all of them in a row
	for _, kind in ipairs(KINDS) do
		self.ENEMY_MOBILE[kind] = {}
		for _, layer in ipairs(LAYERS) do
			local DENSE = grid:NewDense()
			self.ENEMY_MOBILE[kind][layer] = DENSE
			self.MOBILE_LAYERS[#self.MOBILE_LAYERS + 1] = DENSE
		end
	end
	self.MOBILE_CELLS = grid:NewLayer() --the cells with mobile enemies, no data
end

function EnemyAM:countMobiles() --ENEMY_MOBILE again from the sets
	self:clearMobiles()
	self.armyMetal, self.airMetal = 0, 0
	local guess = self:UnknownMetal()
	local LIST = self.LIST
	for n = #LIST, 1, -1 do --backward: drop moves the last one
		LIST[n].army = 0
		self:countMobile(LIST[n], guess)
	end
	self:remember()
	self:EchoDebug("enemies", #LIST, "cells", #self.MOBILE_CELLS.LIST)
end

function EnemyAM:clearMobiles() --only the cells of the last turn
	local LIST = self.MOBILE_CELLS.LIST ---@type integer[]
	for _, i in ipairs(LIST) do
		for _, DENSE in ipairs(self.MOBILE_LAYERS) do
			DENSE:Set(i, 0)
		end
	end
	self.MOBILE_CELLS:Clear()
end

function EnemyAM:UnknownMetal() --what a unit seen only on radar may cost, more as the game goes on (as STAI/loshst.lua)
	return 30 + self.game:Frame() / 90
end

function EnemyAM:countMobile(ENEMY, guess) --add an enemy to its cell, in one kind and one layer
	local UNIT = ENEMY.UNIT
	if UNIT and UNIT.category == "object" then
		ENEMY.INDEX = nil
		return
	end
	local x, y, z = spGetUnitPosition(ENEMY.id)
	if not x then
		self:drop(ENEMY.id)
		return
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then --a plane can leave the map
		self:dropUnknownStatic(ENEMY)
	elseif UNIT then
		self:countKnown(ENEMY, i)
	else
		self:countUnknown(ENEMY, i, x, y, z, guess)
	end
	ENEMY.INDEX, ENEMY.x, ENEMY.z = i, x, z --where it was at this turn: no INDEX out of the map
end

function EnemyAM:countKnown(ENEMY, i) --seen in los, or a ghost
	local UNIT = ENEMY.UNIT
	local kind = UNIT.maxRange > 0 and "ARMED" or "UNARMED"
	ENEMY.layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	self.ENEMY_MOBILE[kind][ENEMY.layer]:Add(i, UNIT.metalCost)
	if kind == "ARMED" and UNIT.category ~= "commander" then
		self:countArmy(ENEMY, UNIT.metalCost)
	end
	self.MOBILE_CELLS:Mark(i)
end

function EnemyAM:countUnknown(ENEMY, i, x, y, z, guess) --a dot of the radar
	ENEMY.layer = self:unknownLayer(x, y, z)
	ENEMY.afloat = spGetGroundHeight(x, z) < 0 --on the water, or under it
	if self:isUnknownStatic(ENEMY) then
		self:countUnknownStatic(ENEMY, i, guess)
		return
	end
	self:dropUnknownStatic(ENEMY)
	if ENEMY.layer == "A" then
		self:airSeen("dot", "radar")
	end
	self.ENEMY_MOBILE.UNKNOWN[ENEMY.layer]:Add(i, guess)
	self.MOBILE_CELLS:Mark(i)
	self:countArmy(ENEMY, guess)
end

function EnemyAM:countArmy(ENEMY, metal)
	ENEMY.army = metal
	self.armyMetal = self.armyMetal + metal
	if ENEMY.layer == "A" then
		self.airMetal = self.airMetal + metal
	end
end

function EnemyAM:unknownLayer(x, y, z) --of a dot of the radar, from its height
	if y - math.max(0, spGetGroundHeight(x, z)) > FLYING then
		return "A"
	elseif y < -UNDER then
		return "S"
	end
	return "G"
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function EnemyAM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	for _, i in ipairs(self.ENEMY_STATIC.LIST) do
		local CELL = self.ENEMY_STATIC:Get(i)
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.purpleGlass, "static " .. CELL.metal, CHANNEL)
	end
	for _, ENEMY in ipairs(self.UNKNOWN_STATIC) do
		self.ai.gridgm:DrawCell(self.map, ENEMY.INDEX, COLOURS.whiteGlass, "unknown static", CHANNEL)
	end
	for _, i in ipairs(self.MOBILE_CELLS.LIST) do
		local label = self:mobileLabel("armed", self.ENEMY_MOBILE.ARMED, i)
		label = label .. self:mobileLabel("unarmed", self.ENEMY_MOBILE.UNARMED, i)
		label = label .. self:mobileLabel("unknown", self.ENEMY_MOBILE.UNKNOWN, i)
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.redGlass, label, CHANNEL)
	end
end

function EnemyAM:mobileLabel(name, KIND, i)
	return string.format("%s G%d A%d S%d ", name, KIND.G:Get(i), KIND.A:Get(i), KIND.S:Get(i))
end
