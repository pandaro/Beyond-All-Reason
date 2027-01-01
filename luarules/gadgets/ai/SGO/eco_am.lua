shard_include("toolbox")
shard_include("debug_gm")
shard_include("schedule")

--what the teams of SGO of the alliance share about the economy: the anchor of every team (ControlAM), the starts, and who
--has every metal spot; and the metal in the wrecks on the map, by cell of GridGM (order 30: how many rez,
--MilitaryTM:RezWant; for the others too: Wrecks, WreckMetal), and in its other objects (eco_ground.lua). For one of them, what stands on a place or who arrives
--there first (TakenBy, PromisedFirst, SpotTaken), and the work near a unit that repairs (WorkNear), read when asked
EcoAM = class(Module)

--steps of a round, a step every Schedule.STEP frames: 38 seconds. What it looks at is slow: an extractor takes as long
--to be built
local ROUND = 20 --@tune 10 40
local WRECK_FIRST = 3 --the first step of the round that reads the wrecks (1 and 2: the teams and the spots)
local CHANNEL = DebugGM.CHANNELS.ecoam ---@type integer of the drawings

local spGetTeamUnitsByDefs = Spring.GetTeamUnitsByDefs
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetAllFeatures = Spring.GetAllFeatures
local spGetFeatureDefID = Spring.GetFeatureDefID
local spGetFeatureResources = Spring.GetFeatureResources
local spGetFeatureResurrect = Spring.GetFeatureResurrect
local spGetFeaturePosition = Spring.GetFeaturePosition
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGetUnitHealth = Spring.GetUnitHealth
local mathCeil = math.ceil

function EcoAM:Name()
	return "EcoAM"
end

function EcoAM:internalName()
	return "ecoam"
end

function EcoAM:Scope()
	return "ally"
end

function EcoAM:Init()
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self:unitTypes()
	self:resetTeams()
	self:spots()
	self.turn = 0 ---@type integer the place in the round of the last step
	self.stepFrame = nil ---@type integer? the frame the steps reached (Schedule.Steps)
	self:wreckInit()
	self:groundInit()
end

function EcoAM:Update() --what was born on the ground, and the steps owed since the last turn
	self:lookGround()
	for _ = 1, Schedule.Steps(self, "stepFrame", self.game:Frame()) do
		self:step()
	end
end

function EcoAM:step() --the teams, then the spots; the other steps of the round do nothing
	self.turn = self.turn % ROUND + 1
	if self.turn == 1 then
		self:lookTeams()
	elseif self.turn == 2 then
		self:lookSpots()
		self:DrawDebug()
	end
	if self.turn >= WRECK_FIRST then
		self:lookWrecks()
	end
end

-- the wrecks: what the engine says, beyond the fog of war (LuaRules reads it all). Every round, from its step
-- WRECK_FIRST, the features of the map in slices, one a step: never the whole map in a frame. The metal left in every
-- wreck (a feature of a unit, customParams.fromunit: no trees, no rocks), in two dense layers of GridGM: the wrecks that
-- can be resurrected and the ones that can only be reclaimed. Read while the next round counts them: the last whole one

function EcoAM:wreckInit()
	self.WRECK_DEFS = {} ---@type table<integer, boolean?> feature def ID -> true for the wreck of a unit
	for defId, DEF in pairs(FeatureDefs or {}) do
		local PARAMS = DEF.customParams
		if PARAMS and PARAMS.fromunit then
			self.WRECK_DEFS[defId] = true
		end
	end
	local grid = self.ai.gridgm
	--the last whole round (WRECK) and the one being counted (NEXT): resurrectable, only to reclaim
	self.WRECK = { rez = grid:NewDense(0), reclaim = grid:NewDense(0), rezMetal = 0, reclaimMetal = 0 }
	self.WRECK_NEXT = { rez = grid:NewDense(0), reclaim = grid:NewDense(0), rezMetal = 0, reclaimMetal = 0 }
	self.FEATURES = {} ---@type integer[] the features of the round
	self.featureNext = 1 ---@type integer the next one to read
end

function EcoAM:lookWrecks() --a slice of the features of the round; at its first step the list, at its last the swap
	local NEXT = self.WRECK_NEXT
	if self.turn == WRECK_FIRST then
		self.FEATURES, self.featureNext = spGetAllFeatures() or {}, 1
		NEXT.rez:Clear()
		NEXT.reclaim:Clear()
		NEXT.rezMetal, NEXT.reclaimMetal = 0, 0
	end
	local FEATURES = self.FEATURES
	local last = self.turn == ROUND and #FEATURES
		or self.featureNext - 1 + mathCeil(#FEATURES / (ROUND - WRECK_FIRST + 1))
	for n = self.featureNext, math.min(last, #FEATURES) do
		self:readWreck(FEATURES[n], NEXT)
	end
	self.featureNext = last + 1
	if self.turn == ROUND then
		self.WRECK, self.WRECK_NEXT = NEXT, self.WRECK
	end
end

function EcoAM:readWreck(featureID, NEXT)
	local defId = spGetFeatureDefID(featureID)
	if not (defId and self.WRECK_DEFS[defId]) then
		return
	end
	local metal = spGetFeatureResources(featureID)
	local x, _, z = spGetFeaturePosition(featureID)
	local i = metal and metal > 0 and x and self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return
	end
	local name = spGetFeatureResurrect(featureID)
	if name and name ~= "" then
		NEXT.rez:Add(i, metal)
		NEXT.rezMetal = NEXT.rezMetal + metal
	else
		NEXT.reclaim:Add(i, metal)
		NEXT.reclaimMetal = NEXT.reclaimMetal + metal
	end
end

function EcoAM:Wrecks(i) --the metal in the wrecks of the cell i: resurrectable, only to reclaim (the last whole round)
	local WRECK = self.WRECK
	return WRECK.rez:Get(i), WRECK.reclaim:Get(i)
end

function EcoAM:WreckMetal() --the metal in the wrecks of the map: resurrectable, only to reclaim
	return self.WRECK.rezMetal, self.WRECK.reclaimMetal
end

shard_include("eco_ground")

-- what the others ask

function EcoAM:SpotState(spot) --who has a spot of MapGM: free, ours (a team of SGO), ally or enemy. CAUTION: free on a metal map
	local SPOT = self.SPOT_OF[spot]
	return SPOT and SPOT.state or "free"
end

--a building of another team of the alliance (the register of AlliesAM) or of the enemy seen (EnemyAM) stands where
--defID would stand at x, z facing so, or on the point x, z if defID is nil: its name and whose (ally, enemy); nil if
--none. The buildings of the team that asks are on its own places and spots (BuildingsTM)
function EcoAM:TakenBy(teamId, x, z, defID, facing)
	local halfX, halfZ = 0, 0
	if defID then
		halfX, halfZ = self.ai.placesgm:HalfOf(defID, facing)
	end
	local CARD = self.ai.alliesam:BuildingOn(x, z, halfX, halfZ, teamId)
	if CARD then
		return CARD.UNIT.name, "ally"
	end
	local BUILDING = self.ai.enemyam:BuildingOn(x, z, halfX, halfZ)
	if BUILDING then
		return BUILDING.UNIT.name, "enemy"
	end
	return nil
end

--a builder of another team of the alliance goes to build on the spot (AlliesAM:Promise) and arrives there no later than
--one of the team, of type UNIT, at x, z at frame. Only the spots: who asks for a place in a cell is not known here. Asked
--when a spot is chosen (SpotTaken) and on the way to it (BuildersTM:placeTaken)
function EcoAM:PromisedFirst(teamId, UNIT, x, z, spot, frame)
	local seconds = UNIT.speed > 0 and Toolbox.Distance(spot.x, spot.z, x, z) / UNIT.speed or 0
	return self.ai.alliesam:PromiseOn(spot.x, spot.z, 0, 0, teamId, frame + seconds * Toolbox.SECOND) ~= nil
end

--a building of another team on the spot, or a builder of another team that arrives there first
function EcoAM:SpotTaken(teamId, UNIT, x, z, spot, frame)
	return self:TakenBy(teamId, spot.x, spot.z) ~= nil or self:PromisedFirst(teamId, UNIT, x, z, spot, frame)
end

--the unit unitID of the team, of type UNIT (a builder, a rez), at x, z stands still (no command) with work in its reach
--(order 59): wrecks in its cell (Wrecks), or another unit of the team wounded within its build distance; one
--under construction only if the unit can assist (a rez cannot)
function EcoAM:WorkNear(teamId, unitID, UNIT, x, z)
	if spGetUnitCurrentCommand(unitID) then
		return false
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local rez, reclaim = 0, 0
	if i then
		rez, reclaim = self:Wrecks(i)
	end
	if rez + reclaim > 0 then
		return true
	end
	for _, id in ipairs(spGetUnitsInCylinder(x, z, UNIT.buildDistance or 0, teamId)) do
		local health, most = spGetUnitHealth(id)
		local wounded = id ~= unitID and health and health < most
		if wounded and (UNIT.canAssist or not spGetUnitIsBeingBuilt(id)) then
			return true
		end
	end
	return false
end

function EcoAM:StartOf(teamId) --the cell of the start of a team of ours (AlliesAM:Start), nil if there is none
	local x, z = self.ai.alliesam:Start(teamId)
	return x and self.ai.gridgm:RawPosToIndex(x, z)
end

-- the unit types

function EcoAM:unitTypes() --the unit def IDs to ask the engine for
	self.FACTORIES = {} ---@type integer[]
	self.COMMANDERS = {} ---@type integer[]
	for _, UNIT in ipairs(self.ai.armygm.DEFS) do
		if UNIT.isFactory then
			self.FACTORIES[#self.FACTORIES + 1] = UNIT.defId
		elseif UNIT.category == "commander" then
			self.COMMANDERS[#self.COMMANDERS + 1] = UNIT.defId
		end
	end
end

-- the teams of SGO in the alliance that are alive

function EcoAM:resetTeams()
	self.TEAMS = {} ---@type table<integer, any> team -> TEAM
	self.TEAM_LIST = {} ---@type table[] the same in a row
end

function EcoAM:newTeam(teamId)
	local TEAM = { id = teamId } ---@type table
	TEAM.ANCHOR = nil --the cell of the first lab, or of the start
	TEAM.START = nil --the cell of the start
	TEAM.labID = nil
	TEAM.hadLab = false --a lab of it was finished: the anchor stays there
	self.TEAMS[teamId] = TEAM
	self.TEAM_LIST[#self.TEAM_LIST + 1] = TEAM
	self.ai.signalsam:TeamBack(teamId)
end

function EcoAM:isOurs(teamId) --an AI of SGO that runs here
	for _, AI in ipairs(self.ai.AIs) do
		if AI.id == teamId then
			return true
		end
	end
	return false
end

function EcoAM:lookTeams()
	local DEAD = self.ai.alliesam.DEAD
	for _, AI in ipairs(self.ai.AIs) do
		if not self.TEAMS[AI.id] and not DEAD[AI.id] then
			self:newTeam(AI.id)
		end
	end
	for n = #self.TEAM_LIST, 1, -1 do --backward: dropTeam takes one out
		local TEAM = self.TEAM_LIST[n] ---@type table
		if self:isOurs(TEAM.id) and not DEAD[TEAM.id] then
			self:findAnchor(TEAM)
		else
			self:dropTeam(n)
		end
	end
end

function EcoAM:dropTeam(n) --dead, or no longer here: SignalsAM frees what it took
	local TEAM = table.remove(self.TEAM_LIST, n) ---@type any
	self.ai.signalsam:TeamGone(TEAM.id)
	self.TEAMS[TEAM.id] = nil
end

-- the anchor

function EcoAM:findAnchor(TEAM)
	local i, isBuilt = self:labCell(TEAM)
	if not i and TEAM.hadLab then --its labs are dead: the anchor stays there until there is another one
		return
	end
	i = i or self:startCell(TEAM)
	if i ~= TEAM.ANCHOR then
		TEAM.ANCHOR = i
	end
	TEAM.hadLab = TEAM.hadLab or isBuilt == true
end

function EcoAM:labCell(TEAM) --the cell of the first lab, and if it is finished; nil without labs
	local labID = TEAM.labID
	if not labID or spGetUnitIsDead(labID) ~= false or spGetUnitTeam(labID) ~= TEAM.id then
		labID = self:anyUnit(TEAM.id, self.FACTORIES)
		TEAM.labID = labID
	end
	if not labID then
		return
	end
	local x, _, z = spGetUnitPosition(labID)
	return self.ai.gridgm:RawPosToIndex(x, z), not spGetUnitIsBeingBuilt(labID)
end

function EcoAM:startCell(TEAM) --where it started, or where its commander was when it was not known
	if not TEAM.START then
		TEAM.START = self:StartOf(TEAM.id)
	end
	if not TEAM.START then
		local commanderID = self:anyUnit(TEAM.id, self.COMMANDERS)
		if commanderID then
			local x, _, z = spGetUnitPosition(commanderID)
			TEAM.START = self.ai.gridgm:RawPosToIndex(x, z)
		end
	end
	return TEAM.START
end

function EcoAM:anyUnit(teamId, DEF_IDS) --the one with the lowest ID, nil if none
	local best ---@type integer?
	local units = spGetTeamUnitsByDefs(teamId, DEF_IDS) or {} ---@type integer[]
	for _, unitID in ipairs(units) do
		if not best or unitID < best then
			best = unitID
		end
	end
	return best
end

-- the metal spots

function EcoAM:spots() --every spot of the groups of MapGM (on a metal map: a cell, MapGM:spotGroups)
	self.SPOTS = {} ---@type table[]
	self.SPOT_OF = {} ---@type table<table, table?> spot of MapGM -> SPOT
	for _, GROUP in ipairs(self.ai.mapgm.SPOT_GROUPS) do
		for _, spot in ipairs(GROUP.SPOTS) do
			local SPOT = { spot = spot, state = "free" } --free, ours (a team of SGO), ally or enemy
			self.SPOTS[#self.SPOTS + 1] = SPOT
			self.SPOT_OF[spot] = SPOT
		end
	end
end

--the extractors of metal and geothermal of the alliance, built or under way, from the register of AlliesAM (their
--places), and the ones of the enemy that ENEMY_STATIC has: the spot of each is taken
function EcoAM:lookSpots()
	if #self.SPOTS == 0 then
		return
	end
	for _, SPOT in ipairs(self.SPOTS) do
		SPOT.state = "free"
	end
	local ENEMY_STATIC = self.ai.enemyam.ENEMY_STATIC
	for _, i in ipairs(ENEMY_STATIC.LIST) do
		for _, BUILDING in ipairs(ENEMY_STATIC:Get(i).BUILDINGS) do
			if BUILDING.UNIT.category == "mex" or BUILDING.UNIT.category == "geo" then
				self:takeSpot(BUILDING.POS.x, BUILDING.POS.z, "enemy")
			end
		end
	end
	local alliesam = self.ai.alliesam
	for _, teamId in ipairs(alliesam.TEAMS) do
		local state = self:isOurs(teamId) and "ours" or "ally"
		self:takeSpots(alliesam:List(teamId, "mex"), state)
		self:takeSpots(alliesam:List(teamId, "geo"), state)
	end
end

function EcoAM:takeSpots(CARDS, state) --the extractors of the cards of the register take their spots
	for _, CARD in ipairs(CARDS) do
		if CARD.x then
			self:takeSpot(CARD.x, CARD.z, state)
		end
	end
end

function EcoAM:takeSpot(x, z, state) --the extractor at x, z takes the closest spot, if it is close enough
	local grid = self.ai.gridgm
	local i = grid:RawPosToIndex(x, z)
	if not i then
		return
	end
	local spot, least = self:closestSpot(i, x, z, nil, Game.extractorRadius ^ 2) --the reach of an extractor on this map
	for _, j in ipairs(grid.NEIGHBOURS[i]) do
		spot, least = self:closestSpot(j, x, z, spot, least)
	end
	local SPOT = spot and self.SPOT_OF[spot]
	if SPOT then
		SPOT.state = state
	end
end

function EcoAM:closestSpot(i, x, z, spot, least) --the spot of the cell i no farther than least (squared), or spot; and its distance
	local CELL = self.ai.mapgm.RESOURCES:GetMarked(i)
	if not CELL then
		return spot, least
	end
	spot, least = self:closestOf(CELL.METALS, x, z, spot, least)
	return self:closestOf(CELL.GEOS, x, z, spot, least)
end

function EcoAM:closestOf(SPOTS, x, z, spot, least)
	for _, other in ipairs(SPOTS) do
		local dx, dz = other.x - x, other.z - z
		local distance = dx * dx + dz * dz
		if distance <= least then
			spot, least = other, distance
		end
	end
	return spot, least
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
local STATE_COLOURS = { free = "white", ours = "green", ally = "aqua", enemy = "red" } ---@type table<string, string>

function EcoAM:DrawDebug() --the cells taken (SignalsAM), with their role and team, and the spots with who has them
	if not DebugGM.Clear(self) then
		return
	end
	self.ai.signalsam:DrawClaims(self.map, CHANNEL)
	for _, SPOT in ipairs(self.SPOTS) do
		self.map:DrawPoint(SPOT.spot, COLOURS[STATE_COLOURS[SPOT.state]], SPOT.state, CHANNEL)
	end
end
