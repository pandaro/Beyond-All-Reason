shard_include("toolbox")

AlliesAM = class(Module) --where the units of the ally team are, of AIs and humans

local LAYERS = Toolbox.LAYERS ---@type string[]
local KINDS = { "ARMED", "UNARMED", "TURRETS", "BUILDINGS" } --mobile armed and unarmed, immobile armed and unarmed
local CHANNEL = 12 --CAUTION: the keys of the widget reach 9, but it starts on the first channel drawn

local spGetTeamUnits = Spring.GetTeamUnits
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt

function AlliesAM:Name()
	return "AlliesAM"
end

function AlliesAM:internalName()
	return "alliesam"
end

function AlliesAM:Scope()
	return "ally"
end

local function resetCell(CELL) --CELL[kind][layer], in metal
	for _, kind in ipairs(KINDS) do
		CELL[kind] = CELL[kind] or {}
		for _, layer in ipairs(LAYERS) do
			CELL[kind][layer] = 0
		end
	end
end

function AlliesAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean how to see the drawings: MapGM:Init
	self:EchoDebug("AlliesAM START")
	local grid = self.ai.gridgm
	self.TEAMS = Spring.GetTeamList(self.ai.allyId) or {} ---@type integer[]
	self.turn = 1 --the place in TEAMS of the next team to count
	self.OWN = {} ---@type table<integer, table> team -> sparse layer
	for _, teamId in ipairs(self.TEAMS) do
		self.OWN[teamId] = grid:NewLayer(resetCell)
	end
	self.ALLY = grid:NewLayer(resetCell) --CAUTION: another table every round, do not keep it
	self.NEXT_ALLY = grid:NewLayer(resetCell) --the ALLY of this round, not finished
	self:EchoDebug("AlliesAM STOP")
end

function AlliesAM:Update() --one team a turn, ALLY is ready when all of them are counted
	local teamId = self.TEAMS[self.turn]
	if not teamId then
		return
	end
	self:countTeam(teamId)
	self.turn = self.turn + 1
	if self.turn > #self.TEAMS then
		self.turn = 1
		self:swapAlly()
		self:DrawDebug()
	end
end

function AlliesAM:swapAlly()
	self.ALLY, self.NEXT_ALLY = self.NEXT_ALLY, self.ALLY
	self.NEXT_ALLY:Clear()
	self:EchoDebug("ally cells", #self.ALLY.LIST)
end

function AlliesAM:countTeam(teamId) --OWN of the team again, and its part of NEXT_ALLY
	local OWN = self.OWN[teamId]
	OWN:Clear()
	local units = spGetTeamUnits(teamId) or {}
	for _, unitID in ipairs(units) do
		local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unitID)] ---@type table?
		if UNIT and UNIT.category ~= "object" and not spGetUnitIsBeingBuilt(unitID) then
			self:countUnit(unitID, UNIT, OWN)
		end
	end
end

function AlliesAM:countUnit(unitID, UNIT, OWN)
	local x, _, z = spGetUnitPosition(unitID)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then --a plane can leave the map
		return
	end
	local kind = self:kindOf(UNIT)
	local layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	self:addMetal(OWN, i, kind, layer, UNIT.metalCost)
	self:addMetal(self.NEXT_ALLY, i, kind, layer, UNIT.metalCost)
end

function AlliesAM:kindOf(UNIT)
	if UNIT.isImmobile then
		return UNIT.maxRange > 0 and "TURRETS" or "BUILDINGS"
	end
	return UNIT.maxRange > 0 and "ARMED" or "UNARMED"
end

function AlliesAM:addMetal(LAYER, i, kind, layer, metal)
	local METAL = LAYER:Get(i)[kind]
	METAL[layer] = METAL[layer] + metal
	LAYER:Mark(i)
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function AlliesAM:DrawDebug()
	if not self.drawDebug then
		return
	end
	self.map:EraseAll(CHANNEL)
	for _, i in ipairs(self.ALLY.LIST) do
		local CELL, label = self.ALLY:Get(i), ""
		for _, kind in ipairs(KINDS) do
			local METAL = CELL[kind]
			label = label .. string.format("%s G%d A%d S%d ", string.lower(kind), METAL.G, METAL.A, METAL.S)
		end
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.greenGlass, label, CHANNEL)
	end
end
