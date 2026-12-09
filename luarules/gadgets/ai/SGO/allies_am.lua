shard_include("toolbox")
shard_include("debug_gm")
shard_include("players")

AlliesAM = class(Players) --where the units of the ally team are, of AIs and humans

local LAYERS = Toolbox.LAYERS ---@type string[]
local KINDS = { "ARMED", "UNARMED", "TURRETS", "BUILDINGS" } --mobile armed and unarmed, immobile armed and unarmed
local CHANNEL = DebugGM.CHANNELS.alliesam ---@type integer of the drawings

local spGetTeamUnits = Spring.GetTeamUnits
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetTeamResources = Spring.GetTeamResources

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
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self:EchoDebug("AlliesAM START")
	local grid = self.ai.gridgm
	self.TEAMS = Spring.GetTeamList(self.ai.allyId) or {} ---@type integer[]
	self.turn = 1 --the place in TEAMS of the next team to count
	self.OWN = {} ---@type table<integer, table> team -> sparse layer
	self.AIR = {} ---@type table<integer, boolean> team -> it has a lab that makes planes, or armed planes, at its last count
	for _, teamId in ipairs(self.TEAMS) do
		self.OWN[teamId] = grid:NewLayer(resetCell)
		self.AIR[teamId] = false
	end
	self.ALLY = grid:NewLayer(resetCell) --CAUTION: another table every round, do not keep it
	self.NEXT_ALLY = grid:NewLayer(resetCell) --the ALLY of this round, not finished
	self:turrets()
	self:initPlayers(self.TEAMS)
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
		self:compareTurrets()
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
	local air = false
	local units = spGetTeamUnits(teamId) or {}
	for _, unitID in ipairs(units) do
		local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unitID)] ---@type table?
		if UNIT and UNIT.category ~= "object" and not spGetUnitIsBeingBuilt(unitID) then
			self:countUnit(unitID, UNIT, OWN)
			air = air or self:isAir(UNIT)
		end
	end
	self.AIR[teamId] = air
	local CARD = self.PLAYERS[teamId]
	local _, _, _, income = spGetTeamResources(teamId, "energy")
	CARD.income = income or 0
	local metal, storage = spGetTeamResources(teamId, "metal")
	CARD.metalHeld = metal and storage and storage > 0 and metal / storage or 0
end

function AlliesAM:isAir(UNIT) --an armed plane, or a lab that makes planes
	if UNIT.isImmobile then
		return Toolbox.MakesAir(UNIT, self.ai.armygm.UNITS)
	end
	return UNIT.mtype == "air" and UNIT.maxRange > 0
end

function AlliesAM:AirAlly(teamId) --another team of the alliance has planes or makes them, at its last count
	for _, otherId in ipairs(self.TEAMS) do
		if otherId ~= teamId and self.AIR[otherId] then
			return true
		end
	end
	return false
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
	if kind == "TURRETS" then
		self:seeTurret(unitID, UNIT, i)
	end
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

-- the turrets, for CoverAM: the units of the human allies give no events when they are made

function AlliesAM:turrets() --of every team of the alliance, as they were at the last round
	self.TURRETS = {} ---@type table<integer, table?> unit ID -> TURRET
	self.TURRET_LIST = {} ---@type table[] the same in a row, and the ones that are gone until the round ends
	self.round = 1 ---@type integer
end

function AlliesAM:seeTurret(unitID, UNIT, i) --it is there at this round
	local TURRET = self.TURRETS[unitID]
	if not TURRET or TURRET.UNIT ~= UNIT or TURRET.INDEX ~= i then --another unit can have the ID of a dead one
		TURRET = { id = unitID, UNIT = UNIT, INDEX = i, covers = false } --covers: CoverAM knows it
		self.TURRETS[unitID] = TURRET
		self.TURRET_LIST[#self.TURRET_LIST + 1] = TURRET
	end
	TURRET.round = self.round
end

function AlliesAM:compareTurrets() --tell CoverAM the turrets that this round has more or less than the last one
	local LIST = self.TURRET_LIST
	for n = #LIST, 1, -1 do --backward: dropTurret moves the last one
		local TURRET = LIST[n]
		if TURRET.round ~= self.round then
			self:dropTurret(n)
		elseif not TURRET.covers then
			TURRET.covers = true
			self.ai.coveram:AddTurret(TURRET)
		end
	end
	self.round = self.round % 2 + 1 --only this round and the last one matter
end

function AlliesAM:dropTurret(n) --out of TURRET_LIST, the last one takes its place
	local LIST = self.TURRET_LIST
	local TURRET = LIST[n] ---@type table
	LIST[n] = LIST[#LIST]
	LIST[#LIST] = nil
	local unitID = TURRET.id ---@type integer
	if self.TURRETS[unitID] == TURRET then --not another unit with its ID
		self.TURRETS[unitID] = nil
	end
	self.ai.coveram:RemoveTurret(TURRET)
end

-- the players (Players): what the allies have, exact, from the events of their units

function AlliesAM:UnitCreated(unit, unitDefId, teamId)
	local CARD = self.PLAYERS[teamId] ---@type PlayerCard?
	local FACTS = CARD and self:factsOf(unitDefId)
	if not CARD or not FACTS then
		return
	end
	local unitID = unit:ID()
	local x, _, z = spGetUnitPosition(unitID)
	if not CARD.DEFS[unitDefId] then
		self:seeDef(CARD, unitDefId, FACTS, nil, x, z)
	end
	if FACTS.tracked and not self.TRACKED[unitID] then
		self:unitStarted(unitID, CARD, self.ai.armygm.DEFS[unitDefId], FACTS, "placed", false, x, z)
	end
end

function AlliesAM:UnitBuilt(unit, unitDefId, teamId)
	if self.PLAYERS[teamId] then
		self:unitFinished(unit:ID())
	end
end

function AlliesAM:UnitDead(unit)
	self:unitGone(unit:ID())
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function AlliesAM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	for _, i in ipairs(self.ALLY.LIST) do
		local CELL, label = self.ALLY:Get(i), ""
		for _, kind in ipairs(KINDS) do
			local METAL = CELL[kind]
			label = label .. string.format("%s G%d A%d S%d ", string.lower(kind), METAL.G, METAL.A, METAL.S)
		end
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.greenGlass, label, CHANNEL)
	end
end
