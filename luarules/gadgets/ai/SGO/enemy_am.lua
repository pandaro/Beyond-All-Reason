shard_include("toolbox")

EnemyAM = class(Module) --what we know of the enemies, from the events of the los and of the radar

local LAYERS = Toolbox.LAYERS ---@type string[]
local THREAT_LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
local KINDS = { "ARMED", "UNARMED", "UNKNOWN" } --of the mobile enemies
local FLYING = 50 --elmos over the ground or the water: a dot of the radar this high flies
local UNDER = 15 --elmos under the water: a dot this low is submerged, subs go no shallower
local CHANNEL = 11 --CAUTION: the keys of the widget reach 9, but it starts on the first channel drawn

local spGetUnitPosition = Spring.GetUnitPosition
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
	self.drawDebug = false ---@type boolean how to see the drawings: MapGM:Init
	self:EchoDebug("EnemyAM START")
	self:teams()
	self:sets()
	self:static()
	self:mobile()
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
	if not ENEMY then
		ENEMY = { id = unitID, place = #self.LIST + 1 } --place in LIST
		self.ENEMIES[unitID] = ENEMY
		self.LIST[ENEMY.place] = ENEMY
	end
	ENEMY.set = set
	ENEMY.UNIT = UNIT
end

function EnemyAM:drop(unitID) --out of its set; the last of LIST takes its place
	local ENEMY = self.ENEMIES[unitID]
	if not ENEMY then
		return
	end
	local LIST = self.LIST
	local LAST = LIST[#LIST]
	LIST[ENEMY.place] = LAST
	LAST.place = ENEMY.place
	LIST[#LIST] = nil
	self.ENEMIES[unitID] = nil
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
	else
		self:put(unitID, "los", UNIT) --an object too, so that it is not taken for an unknown dot
	end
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
		self:drop(unitID)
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
		self:drop(unitID)
	end
end

function EnemyAM:UnitDead(unit) --dead or of another team, seen or not; one that changes team enters the los again after this
	local unitID = unit:ID()
	self.ONRADAR[unitID] = nil
	self:drop(unitID)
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
	local CELL = self.ENEMY_STATIC:Get(i)
	self.ENEMY_STATIC:Mark(i)
	CELL.BUILDINGS[#CELL.BUILDINGS + 1] = BUILDING
	self:countStatic(CELL, BUILDING)
	self.ai.threatam:AddStatic(BUILDING)
end

function EnemyAM:removeStatic(unitID) --its cell is counted again: the longest range can be another
	local BUILDING = self.STATICS[unitID]
	if not BUILDING then
		return
	end
	self.STATICS[unitID] = nil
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
	local guess = self:UnknownMetal()
	local LIST = self.LIST
	for n = #LIST, 1, -1 do --backward: drop moves the last one
		self:countMobile(LIST[n], guess)
	end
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
	ENEMY.INDEX = nil --the cell it was in at this turn, nil out of the map
	if UNIT and UNIT.category == "object" then
		return
	end
	local x, y, z = spGetUnitPosition(ENEMY.id)
	if not x then
		self:drop(ENEMY.id)
		return
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then --a plane can leave the map
		return
	end
	ENEMY.INDEX = i
	if UNIT then
		local kind = UNIT.maxRange > 0 and "ARMED" or "UNARMED"
		local layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
		self.ENEMY_MOBILE[kind][layer]:Add(i, UNIT.metalCost)
	else
		ENEMY.layer = self:unknownLayer(x, y, z) --only of a dot of the radar
		ENEMY.afloat = spGetGroundHeight(x, z) < 0 --on the water, or under it
		self.ENEMY_MOBILE.UNKNOWN[ENEMY.layer]:Add(i, guess)
	end
	self.MOBILE_CELLS:Mark(i)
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
	if not self.drawDebug then
		return
	end
	self.map:EraseAll(CHANNEL)
	for _, i in ipairs(self.ENEMY_STATIC.LIST) do
		local CELL = self.ENEMY_STATIC:Get(i)
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.purpleGlass, "static " .. CELL.metal, CHANNEL)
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
