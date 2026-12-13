shard_include("toolbox")
shard_include("debug_gm")
shard_include("schedule")

--what the teams of SGO of the alliance share about the economy: the cells taken by every team (BuildingsTM, decision 78),
--the anchor of every team (ControlAM), the starts, and who has every metal spot
EcoAM = class(Module)

--steps of a round, a step every Schedule.STEP frames: 38 seconds. What it looks at is slow: an extractor takes as long
--to be built
local ROUND = 20 --@tune 10 40
local CHANNEL = DebugGM.CHANNELS.ecoam ---@type integer of the drawings

local spGetTeamInfo = Spring.GetTeamInfo
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetTeamUnitsByDefs = Spring.GetTeamUnitsByDefs
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt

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
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self:EchoDebug("EcoAM START")
	self:unitTypes()
	self:resetTeams()
	self:spots()
	self.turn = 0 ---@type integer the place in the round of the last step
	self.stepFrame = nil ---@type integer? the frame the steps reached (Schedule.Steps)
	self:EchoDebug("EcoAM STOP")
end

function EcoAM:Update() --the steps owed since the last turn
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
end

-- what the others ask

function EcoAM:Claim(i, teamId, role) --the cell i is taken by the team for the role (BuildingsTM:open), for good
	self.CLAIM[i], self.CLAIM_ROLE[i] = teamId, role
	self.CLAIMED[#self.CLAIMED + 1] = i
end

function EcoAM:Owner(i) --the team that took the cell i, nil if none
	return self.CLAIM[i]
end

function EcoAM:LabCells(LIST) --the cells taken for a lab by the teams, at the end of LIST
	for _, i in ipairs(self.CLAIMED) do
		if self.CLAIM_ROLE[i] == "lab" then
			LIST[#LIST + 1] = i
		end
	end
	return LIST
end

function EcoAM:SpotState(spot) --who has a spot of MapGM: free, ours (a team of SGO), ally or enemy. CAUTION: free on a metal map
	local SPOT = self.SPOT_OF[spot]
	return SPOT and SPOT.state or "free"
end

function EcoAM:StartOf(teamId) --the cell of the start position of a team, nil if there is none
	local x, _, z = spGetTeamStartPosition(teamId)
	return x and self.ai.gridgm:RawPosToIndex(x, z)
end

function EcoAM:AddEnemyStarts(LIST) --the cells where the enemies started, at the end of LIST
	for teamId in pairs(self.ai.enemyam.ENEMY_TEAMS) do
		LIST[#LIST + 1] = self:StartOf(teamId)
	end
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
	self.CLAIM = {} ---@type table<integer, integer?> index -> the team that took it (Claim)
	self.CLAIM_ROLE = {} ---@type table<integer, string?> index -> its role
	self.CLAIMED = {} ---@type integer[] the cells taken, in order
end

function EcoAM:newTeam(teamId)
	local TEAM = { id = teamId } ---@type table
	TEAM.ANCHOR = nil --the cell of the first lab, or of the start
	TEAM.START = nil --the cell of the start
	TEAM.labID = nil
	TEAM.hadLab = false --a lab of it was finished: the anchor stays there
	self.TEAMS[teamId] = TEAM
	self.TEAM_LIST[#self.TEAM_LIST + 1] = TEAM
end

local function isAlive(teamId)
	local _, _, isDead = spGetTeamInfo(teamId, false)
	return not isDead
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
	for _, AI in ipairs(self.ai.AIs) do
		if not self.TEAMS[AI.id] and isAlive(AI.id) then
			self:newTeam(AI.id)
		end
	end
	for n = #self.TEAM_LIST, 1, -1 do --backward: dropTeam takes one out
		local TEAM = self.TEAM_LIST[n] ---@type table
		if self:isOurs(TEAM.id) and isAlive(TEAM.id) then
			self:findAnchor(TEAM)
		else
			self:dropTeam(n)
		end
	end
end

function EcoAM:dropTeam(n) --dead, or no longer here: the cells it took are free
	local TEAM = table.remove(self.TEAM_LIST, n) ---@type any
	self:EchoDebug("drop team", TEAM.id)
	for k = #self.CLAIMED, 1, -1 do
		local i = self.CLAIMED[k]
		if self.CLAIM[i] == TEAM.id then
			self.CLAIM[i], self.CLAIM_ROLE[i] = nil, nil
			table.remove(self.CLAIMED, k)
		end
	end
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
		self:EchoDebug("anchor", TEAM.id, i)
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
			local SPOT = { spot = spot, state = "free", team = nil } --free, ours (a team of SGO), ally or enemy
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
		SPOT.state, SPOT.team = "free", nil
	end
	local ENEMY_STATIC = self.ai.enemyam.ENEMY_STATIC
	for _, i in ipairs(ENEMY_STATIC.LIST) do
		for _, BUILDING in ipairs(ENEMY_STATIC:Get(i).BUILDINGS) do
			if BUILDING.UNIT.category == "mex" or BUILDING.UNIT.category == "geo" then
				self:takeSpot(BUILDING.POS.x, BUILDING.POS.z, "enemy", nil)
			end
		end
	end
	local alliesam = self.ai.alliesam
	for _, teamId in ipairs(alliesam.TEAMS) do
		local state = self:isOurs(teamId) and "ours" or "ally"
		self:takeSpots(alliesam:List(teamId, "mex"), state, teamId)
		self:takeSpots(alliesam:List(teamId, "geo"), state, teamId)
	end
end

function EcoAM:takeSpots(CARDS, state, teamId) --the extractors of the cards of the register take their spots
	for _, CARD in ipairs(CARDS) do
		if CARD.x then
			self:takeSpot(CARD.x, CARD.z, state, teamId)
		end
	end
end

function EcoAM:takeSpot(x, z, state, teamId) --the extractor at x, z takes the closest spot, if it is close enough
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
		SPOT.state, SPOT.team = state, teamId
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

function EcoAM:DrawDebug() --the cells taken, with their role and team, and the spots with who has them
	if not DebugGM.Clear(self) then
		return
	end
	for _, i in ipairs(self.CLAIMED) do
		local label = self.CLAIM_ROLE[i] .. " team " .. self.CLAIM[i]
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.aquaGlass, label, CHANNEL)
	end
	for _, SPOT in ipairs(self.SPOTS) do
		self.map:DrawPoint(SPOT.spot, COLOURS[STATE_COLOURS[SPOT.state]], SPOT.state, CHANNEL)
	end
end
