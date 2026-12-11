shard_include("toolbox")
shard_include("debug_gm")
shard_include("eco_lists")
shard_include("schedule")

EcoAM = class(Module) --where the economy goes: the regions to build on, the nuclei of every team and the zones of metal

local KINDS = { "T1", "T2", "ADVANCED" } ---@type string[] of the layouts, in the order a team takes them
local ONE = { T1 = true, T2 = true } ---@type table<string, boolean?> with the lab in the anchor: a team has one of them
--a cell is to build on where more than this part of it has room for a T3 lab: 4 of the 5 points of MapGM.BUILDABLE
--TODO on land only: the nuclei under water (MapGM.BUILDABLE_SUB) come later
local ROOM = 0.75 --@tune 0.375 1
local REACH = 6 --@tune 3 12 cells from the anchor to the nanos of an advanced nucleus: 1536 elmos, the size of a base
--steps of a round, a step every Schedule.STEP frames: 38 seconds. What it looks at is slower: an extractor takes as
--long to be built, and a nucleus is chosen once
local ROUND = 20 --@tune 10 40
local SPOT_REACH = 100 --@tune 50 200 elmos from a spot to the extractor that takes it, about the extractor radius of the maps
local BUILDER = "armck" --who is threatened in a zone of metal: a land builder
local COMMANDER = "armcom" --the builder of a team without a lab: the commanders all move in the same way
local CHANNEL = DebugGM.CHANNELS.ecoam ---@type integer of the drawings

local spGetTeamInfo = Spring.GetTeamInfo
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetTeamUnitsByDefs = Spring.GetTeamUnitsByDefs
local spGetUnitDefID = Spring.GetUnitDefID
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
	self:regions()
	self:variants()
	self:unitTypes()
	self:resetTeams()
	self:front()
	self:zones()
	self.turn = 0 ---@type integer the place in the round of the last step
	self.stepFrame = nil ---@type integer? the frame the steps reached (Schedule.Steps)
	self:EchoDebug("EcoAM STOP")
end

function EcoAM:Update() --the steps owed since the last turn
	for _ = 1, Schedule.Steps(self, "stepFrame", self.game:Frame()) do
		self:step()
	end
end

function EcoAM:step() --the teams, the zones, and then a nucleus a step
	self.turn = self.turn % ROUND + 1
	if self.turn == 1 then
		self:lookTeams()
	elseif self.turn == 2 then
		self:lookZones()
		self:DrawDebug()
	else
		self:searchNext()
	end
end

-- what the others ask

local NONE = {} ---@type table[] the list of a team that is not of SGO, or dead

function EcoAM:Nuclei(teamId) --the nuclei of a team: kind, score, INDEX (the lab, or the nanos), CELLS and their LETTERS now
	local TEAM = self.TEAMS[teamId]
	return TEAM and TEAM.NUCLEI or NONE
end

function EcoAM:CellRole(i) --the letter of the cell i and the team that has it, nil if none
	return self.ROLE[i], self.OWNER[i]
end

--the score of the best T1 layout with the lab in the cell i, 0 if none. The cells of the nuclei are not free, but the ones of
--teamId, optional, are: they go away if its first lab is elsewhere
function EcoAM:LabScore(i, teamId)
	local CELL = self.ai.gridgm.CELLS[i]
	for _, VARIANT in ipairs(self.VARIANTS.T1) do
		if self:fits(VARIANT, CELL, teamId, true) then
			return VARIANT.SCHEME.score
		end
	end
	return 0
end

--the groups of spots of a team: GROUP (of MapGM), SPOTS (spot, state and team of each), COUNT by state, territory, threat.
--CAUTION: the list and its zones are used again
function EcoAM:MetalZones(teamId)
	local TEAM = self.TEAMS[teamId]
	return TEAM and TEAM.ZONES or NONE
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

function EcoAM:Regions() --the regions to build on: CELLS, area (in cells) and POS, the centre
	return self.REGIONS
end

-- the regions

function EcoAM:regions()
	local BUILDABLE = self.ai.mapgm.BUILDABLE
	self.CAN_BUILD = {} ---@type table<integer, boolean?> index -> true
	for i = 1, self.ai.gridgm.gridArea do
		self.CAN_BUILD[i] = BUILDABLE:Get(i) > ROOM or nil
	end
	self.REGIONS = {} ---@type table[]
	local function accept(i)
		return self.CAN_BUILD[i] == true
	end
	for n, CELLS in ipairs(self.ai.gridgm:Regions(accept)) do
		self.REGIONS[n] = { CELLS = CELLS, area = #CELLS, POS = self:centreOf(CELLS) }
	end
	self:EchoDebug("regions", #self.REGIONS)
end

function EcoAM:centreOf(CELLS) --a new position, the average of the cells
	local x, z = 0, 0 ---@type number, number
	for _, i in ipairs(CELLS) do
		local POS = self.ai.gridgm.CELLS[i].POS
		x = x + POS.x
		z = z + POS.z
	end
	return { x = x / #CELLS, z = z / #CELLS }
end

-- the variants: every layout turned and mirrored, as cells from the one of the lab or, without it, of the nanos

function EcoAM:variants()
	self.VARIANTS = {} ---@type table<string, table[]> kind -> the variants, the highest score first
	for _, kind in ipairs(KINDS) do
		self.VARIANTS[kind] = {}
	end
	for _, SCHEME in ipairs(EcoLists) do
		self:variantsOf(SCHEME)
	end
	for _, kind in ipairs(KINDS) do
		self:sortVariants(self.VARIANTS[kind])
	end
end

function EcoAM:sortVariants(VARIANTS) --of two with the same score, the first of the list
	for n, VARIANT in ipairs(VARIANTS) do
		VARIANT.place = n
	end
	table.sort(VARIANTS, function(a, b)
		if a.SCHEME.score ~= b.SCHEME.score then
			return a.SCHEME.score > b.SCHEME.score
		end
		return a.place < b.place
	end)
end

function EcoAM:variantsOf(SCHEME) --only the ones that are not the same
	local VARIANTS = self.VARIANTS[SCHEME.kind]
	local MADE = {} ---@type table<string, boolean?>
	local CELLS = self:cellsOf(SCHEME)
	for _ = 1, 2 do
		for _ = 1, 4 do
			local VARIANT, key = self:newVariant(SCHEME, CELLS)
			if not MADE[key] then
				MADE[key] = true
				VARIANTS[#VARIANTS + 1] = VARIANT
			end
			for _, CELL in ipairs(CELLS) do --a quarter of a turn
				CELL.dX, CELL.dZ = -CELL.dZ, CELL.dX
			end
		end
		for _, CELL in ipairs(CELLS) do --the mirror
			CELL.dX = -CELL.dX
		end
	end
end

function EcoAM:cellsOf(SCHEME) --the cells of a layout without the X, from its first L or, without it, its first N
	local CELLS = {}
	for row, letters in ipairs(SCHEME.ROWS) do
		for column = 1, #letters do
			local letter = string.sub(letters, column, column)
			if letter ~= "X" then
				CELLS[#CELLS + 1] = { dX = column, dZ = row, letter = letter }
			end
		end
	end
	local centreX, centreZ = self:centreOfScheme(CELLS)
	for _, CELL in ipairs(CELLS) do
		CELL.dX, CELL.dZ = CELL.dX - centreX, CELL.dZ - centreZ
	end
	return CELLS
end

function EcoAM:centreOfScheme(CELLS)
	for _, letter in ipairs({ "L", "N" }) do
		for _, CELL in ipairs(CELLS) do
			if CELL.letter == letter then
				return CELL.dX, CELL.dZ
			end
		end
	end
	error("a layout without L and N")
end

function EcoAM:newVariant(SCHEME, CELLS) --the variant, and a key that only the ones with the same cells have
	local VARIANT = { SCHEME = SCHEME, DX = {}, DZ = {}, LETTERS = {} }
	VARIANT.minX, VARIANT.maxX, VARIANT.minZ, VARIANT.maxZ = 0, 0, 0, 0
	local KEY = {} ---@type string[]
	for n, CELL in ipairs(CELLS) do
		VARIANT.DX[n], VARIANT.DZ[n], VARIANT.LETTERS[n] = CELL.dX, CELL.dZ, CELL.letter
		VARIANT.minX, VARIANT.maxX = math.min(VARIANT.minX, CELL.dX), math.max(VARIANT.maxX, CELL.dX)
		VARIANT.minZ, VARIANT.maxZ = math.min(VARIANT.minZ, CELL.dZ), math.max(VARIANT.maxZ, CELL.dZ)
		KEY[n] = string.format("%d %d %s", CELL.dX, CELL.dZ, CELL.letter)
	end
	table.sort(KEY)
	return VARIANT, table.concat(KEY, ",")
end

-- the unit types

function EcoAM:unitTypes() --the unit def IDs to ask the engine for
	self.FACTORIES = {} ---@type integer[]
	self.COMMANDERS = {} ---@type integer[]
	self.BUILDER_MTYPE = {} ---@type table<integer, string?> unit def ID of a lab -> the mtype of the first builder it makes
	for _, UNIT in ipairs(self.ai.armygm.DEFS) do
		if UNIT.isFactory then
			self.FACTORIES[#self.FACTORIES + 1] = UNIT.defId
			self.BUILDER_MTYPE[UNIT.defId] = self:builderMtype(UNIT)
		elseif UNIT.category == "commander" then
			self.COMMANDERS[#self.COMMANDERS + 1] = UNIT.defId
		end
	end
end

function EcoAM:builderMtype(LAB) --nil if it makes no mobile builder
	for _, name in ipairs(LAB.BUILDS) do
		local UNIT = self.ai.armygm.UNITS[name]
		if not UNIT.isImmobile and #UNIT.BUILDS > 0 then
			return UNIT.mtype
		end
	end
end

-- the teams of SGO in the alliance that are alive

function EcoAM:resetTeams()
	self.TEAMS = {} ---@type table<integer, any> team -> TEAM
	self.TEAM_LIST = {} ---@type table[] the same in a row
	self.nextTeam = 0 ---@type integer the place in TEAM_LIST of the last one that looked for a nucleus
	self.ROLE = {} ---@type table<integer, string?> index -> letter of the cell in its nucleus
	self.OWNER = {} ---@type table<integer, integer?> index -> team
	self.territoryVersion = 0 ---@type integer the one of ControlAM at the last look
	self.area = {} ---@type integer[] the cells that findPlace tries
	self.BEST = {} ---@type table the place that findPlace found
end

function EcoAM:newTeam(teamId)
	local TEAM = { id = teamId, NUCLEI = {}, ZONES = {} } ---@type table
	TEAM.ANCHOR = nil --the cell of the first lab, or of the start
	TEAM.START = nil --the cell of the start
	TEAM.mtype = self.ai.armygm.UNITS[COMMANDER].mtype --of its builders: the ones of its lab, when it has one
	TEAM.labID = nil
	TEAM.hadLab = false --a lab of it was finished: its nuclei stay where they are
	TEAM.settled = false --there is no room for another nucleus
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
			self:freeLost(TEAM)
		else
			self:dropTeam(n)
		end
	end
	local version = self.ai.controlam.VERSION.G
	if version ~= self.territoryVersion then --some place may be free again
		self.territoryVersion = version
		self:unsettle()
	end
	self.frontReady = nil
end

function EcoAM:dropTeam(n) --dead, or no longer here: what it had is free
	local TEAM = table.remove(self.TEAM_LIST, n) ---@type any
	self:EchoDebug("drop team", TEAM.id)
	self:releaseAll(TEAM)
	self.TEAMS[TEAM.id] = nil
end

function EcoAM:unsettle() --every team looks for room again
	for _, TEAM in ipairs(self.TEAM_LIST) do
		TEAM.settled = false
	end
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
		if not TEAM.hadLab then --they were around the start
			self:releaseAll(TEAM)
		end
		TEAM.ANCHOR = i
		self:unsettle()
	end
	self:findMtype(TEAM)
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

function EcoAM:findMtype(TEAM) --how the builders of its lab move: it keeps the one it has without a lab, or if they are none
	local LAB = TEAM.labID and self.ai.armygm.DEFS[spGetUnitDefID(TEAM.labID)] ---@type table?
	local mtype = LAB and self.BUILDER_MTYPE[LAB.defId] or TEAM.mtype
	if mtype ~= TEAM.mtype then
		TEAM.mtype = mtype
		self:unsettle()
	end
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

-- the cells of the nuclei

--a cell of two nuclei has the letter of the last one: the N of the T2 comes after the E of the T1
function EcoAM:markAll(TEAM)
	for _, NUCLEUS in ipairs(TEAM.NUCLEI) do
		for n, i in ipairs(NUCLEUS.CELLS) do
			self.ROLE[i], self.OWNER[i] = NUCLEUS.VARIANT.LETTERS[n], TEAM.id
		end
	end
	for _, NUCLEUS in ipairs(TEAM.NUCLEI) do
		for n, i in ipairs(NUCLEUS.CELLS) do
			NUCLEUS.LETTERS[n] = self.ROLE[i]
		end
	end
end

function EcoAM:release(TEAM, n)
	local NUCLEUS = table.remove(TEAM.NUCLEI, n)
	self:EchoDebug("release", TEAM.id, NUCLEUS.kind, NUCLEUS.INDEX)
	for _, i in ipairs(NUCLEUS.CELLS) do
		self.ROLE[i], self.OWNER[i] = nil, nil
	end
	self:markAll(TEAM)
	self:unsettle()
end

function EcoAM:releaseAll(TEAM)
	for n = #TEAM.NUCLEI, 1, -1 do
		self:release(TEAM, n)
	end
end

function EcoAM:freeLost(TEAM) --the nuclei with a cell of the enemy, or contested
	for n = #TEAM.NUCLEI, 1, -1 do
		if self:isLost(TEAM.NUCLEI[n]) then
			self:release(TEAM, n)
		end
	end
end

function EcoAM:isLost(NUCLEUS)
	for _, i in ipairs(NUCLEUS.CELLS) do
		if self.ai.controlam:IsHostile("G", i) then
			return true
		end
	end
	return false
end

--for a letter of a nucleus of that kind. ownToo: what the team has counts as free
function EcoAM:isFree(i, letter, kind, teamId, ownToo)
	if not self.CAN_BUILD[i] or self.ai.controlam:IsHostile("G", i) then
		return false
	end
	local owner = self.OWNER[i]
	if not owner then
		return true
	end
	return owner == teamId and (ownToo or self:shares(i, letter, kind))
end

--two nuclei of a team have the same lab, and the nanos of its T2 can take a cell of economy of its T1: they are always at
--a side of the lab
function EcoAM:shares(i, letter, kind)
	local role = self.ROLE[i]
	return letter == "L" and role == "L" or kind == "T2" and letter == "N" and role == "E"
end

function EcoAM:fits(VARIANT, CELL, teamId, ownToo) --the variant with its lab, or its nanos, in the cell
	local grid = self.ai.gridgm ---@type table
	local X, Z = CELL.X, CELL.Z
	if not grid:IsCellInGrid(X + VARIANT.minX, Z + VARIANT.minZ) then
		return false
	elseif not grid:IsCellInGrid(X + VARIANT.maxX, Z + VARIANT.maxZ) then
		return false
	end
	local DX, DZ, LETTERS, kind = VARIANT.DX, VARIANT.DZ, VARIANT.LETTERS, VARIANT.SCHEME.kind
	for n = 1, #LETTERS do
		if not self:isFree(grid:GridToIndex(X + DX[n], Z + DZ[n]), LETTERS[n], kind, teamId, ownToo) then
			return false
		end
	end
	return true
end

function EcoAM:isReached(TEAM, VARIANT, CELL) --by the builders of the team, from the anchor; true if the anchor is in no network
	local grid, mapgm = self.ai.gridgm, self.ai.mapgm
	local network = mapgm:NetworkAt(TEAM.mtype, TEAM.ANCHOR)
	for n = 1, network > 0 and #VARIANT.LETTERS or 0 do
		local i = grid:GridToIndex(CELL.X + VARIANT.DX[n], CELL.Z + VARIANT.DZ[n])
		if mapgm:NetworkAt(TEAM.mtype, i) ~= network then
			return false
		end
	end
	return true
end

-- the choice of the nuclei: one for a team a step, so that the teams that are close take the room in turns

function EcoAM:searchNext()
	for _ = 1, #self.TEAM_LIST do
		self.nextTeam = self.nextTeam % #self.TEAM_LIST + 1
		local TEAM = self.TEAM_LIST[self.nextTeam] ---@type any
		if not TEAM.settled then
			TEAM.settled = not self:addNucleus(TEAM)
			return
		end
	end
end

function EcoAM:addNucleus(TEAM) --true if there was room for one
	if not TEAM.ANCHOR then
		return false
	end
	for _, kind in ipairs(KINDS) do
		local best = self:bestScore(TEAM, kind)
		if not (ONE[kind] and best > 0) and self:findPlace(TEAM, kind, best) then
			self:takePlace(TEAM)
			return true
		end
	end
	return false
end

function EcoAM:bestScore(TEAM, kind) --of the nuclei it has of this kind, 0 if none
	local best = 0
	for _, NUCLEUS in ipairs(TEAM.NUCLEI) do
		if NUCLEUS.kind == kind then
			best = math.max(best, NUCLEUS.score)
		end
	end
	return best
end

function EcoAM:findPlace(TEAM, kind, least) --the best one in BEST; false if none. No layout with less than the score least
	local BEST, area = self.BEST, self.area
	BEST.VARIANT = nil ---@type any
	local grid = self.ai.gridgm
	local ANCHOR = grid.CELLS[TEAM.ANCHOR]
	for n = 1, grid:AreaCells(ANCHOR.X, ANCHOR.Z, ONE[kind] and 0 or REACH, area) do
		local i = area[n]
		if self:isFree(i, ONE[kind] and "L" or "N", kind, TEAM.id) then --all the variants have it
			self:tryVariants(TEAM, kind, least, grid.CELLS[i])
		end
	end
	return BEST.VARIANT ~= nil
end

function EcoAM:tryVariants(TEAM, kind, least, CELL)
	local BEST = self.BEST
	for _, VARIANT in ipairs(self.VARIANTS[kind]) do
		local score = VARIANT.SCHEME.score
		if score < least or BEST.VARIANT and score < BEST.VARIANT.SCHEME.score then
			return --and so are all the next ones
		end
		if self:fits(VARIANT, CELL, TEAM.id) and self:isReached(TEAM, VARIANT, CELL) then
			self:comparePlace(TEAM, VARIANT, CELL)
		end
	end
end

--the score, then the farthest from the front, so behind the lab if there is room there, then the closest to the anchor
function EcoAM:comparePlace(TEAM, VARIANT, CELL)
	local BEST = self.BEST
	local front, base = self:frontOf(VARIANT, CELL), self:distanceSquared(CELL.INDEX, TEAM.ANCHOR)
	if BEST.VARIANT and BEST.VARIANT.SCHEME.score == VARIANT.SCHEME.score then
		if front < BEST.front or front == BEST.front and base >= BEST.base then
			return
		end
	end
	BEST.VARIANT, BEST.CELL, BEST.front, BEST.base = VARIANT, CELL, front, base
end

function EcoAM:distanceSquared(i, j) --between the centres of two cells, in elmos
	local CELLS = self.ai.gridgm.CELLS
	local POS = CELLS[i].POS ---@type table
	local OTHER = CELLS[j].POS ---@type table
	local dx, dz = POS.x - OTHER.x, POS.z - OTHER.z
	return dx * dx + dz * dz
end

function EcoAM:takePlace(TEAM) --the place in BEST becomes a nucleus
	local BEST = self.BEST
	local VARIANT = BEST.VARIANT ---@type table
	local CELL = BEST.CELL ---@type table
	local NUCLEUS = { CELLS = {}, LETTERS = {} }
	NUCLEUS.VARIANT = VARIANT
	NUCLEUS.SCHEME = VARIANT.SCHEME
	NUCLEUS.kind = VARIANT.SCHEME.kind
	NUCLEUS.score = VARIANT.SCHEME.score
	NUCLEUS.INDEX = CELL.INDEX --the cell of the lab, or of the nanos
	NUCLEUS.front = BEST.front --the cells to the front, when it was chosen
	NUCLEUS.base = math.sqrt(BEST.base) --the elmos to the anchor, when it was chosen
	for n = 1, #VARIANT.LETTERS do
		NUCLEUS.CELLS[n] = self.ai.gridgm:GridToIndex(CELL.X + VARIANT.DX[n], CELL.Z + VARIANT.DZ[n])
	end
	TEAM.NUCLEI[#TEAM.NUCLEI + 1] = NUCLEUS
	self:markAll(TEAM)
	self:EchoDebug("nucleus", TEAM.id, NUCLEUS.kind, CELL.X, CELL.Z, "front", NUCLEUS.front, "base", NUCLEUS.base)
end

-- the front: made only for a step that has a place to compare, once a round

function EcoAM:front()
	self.FRONT = self.ai.gridgm:NewDense(self.ai.gridgm.gridSideMax) --in cells, the side of the map without a front
	self.FRONT_CELLS = {} ---@type integer[]
	self.frontReady = nil ---@type boolean? true until the next round
end

function EcoAM:frontOf(VARIANT, CELL) --the cells from the front to the closest cell of a place
	if not self.frontReady then
		self:makeFront()
	end
	local grid = self.ai.gridgm
	local least = math.huge
	for n = 1, #VARIANT.LETTERS do
		local i = grid:GridToIndex(CELL.X + VARIANT.DX[n], CELL.Z + VARIANT.DZ[n])
		least = math.min(least, self.FRONT:Get(i))
	end
	return least
end

function EcoAM:makeFront()
	self.frontReady = true
	local FRONT_CELLS = self.FRONT_CELLS
	for n = #FRONT_CELLS, 1, -1 do
		FRONT_CELLS[n] = nil
	end
	local controlam = self.ai.controlam
	local hostile = controlam:Count("G", "enemy") + controlam:Count("G", "contested")
	for i = 1, hostile > 0 and self.ai.gridgm.gridArea or 0 do
		if controlam:IsHostile("G", i) then
			FRONT_CELLS[#FRONT_CELLS + 1] = i
		end
	end
	self:addToFront(self.ai.enemyam.ENEMY_STATIC.LIST)
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		self:addToFront(BLOB.CELLS)
	end
	if #self.ai.enemyam.ENEMY_STATIC.LIST == 0 then --no building of the enemies is known
		self:AddEnemyStarts(FRONT_CELLS)
	end
	self.ai.gridgm:Distances(FRONT_CELLS, self.FRONT)
end

function EcoAM:addToFront(CELLS)
	for _, i in ipairs(CELLS) do
		self.FRONT_CELLS[#self.FRONT_CELLS + 1] = i
	end
end

-- the zones of metal

function EcoAM:zones() --one for every group of spots; a metal map has none
	self.ZONES = {} ---@type table[]
	self.SPOT_OF = {} ---@type table<table, table?> spot of MapGM -> SPOT
	if self.ai.mapgm.metalMap then
		return
	end
	for n, GROUP in ipairs(self.ai.mapgm.SPOT_GROUPS) do
		local ZONE = { GROUP = GROUP, SPOTS = {}, COUNT = {} }
		ZONE.territory = "neutral" --of its cells: contested if they are of both
		ZONE.threat = 0 --for a land builder, the worst of its cells
		ZONE.team = nil --who has it
		for k, spot in ipairs(GROUP.SPOTS) do
			ZONE.SPOTS[k] = { spot = spot, state = "free", team = nil } --free, ours (a team of SGO), ally or enemy
			self.SPOT_OF[spot] = ZONE.SPOTS[k]
		end
		self.ZONES[n] = ZONE
	end
end

function EcoAM:lookZones()
	if #self.ZONES == 0 then
		return
	end
	self:findExtractors()
	for _, TEAM in ipairs(self.TEAM_LIST) do
		for n = #TEAM.ZONES, 1, -1 do
			TEAM.ZONES[n] = nil
		end
	end
	for _, ZONE in ipairs(self.ZONES) do
		self:countSpots(ZONE)
		self:lookCells(ZONE)
		self:giveZone(ZONE)
	end
end

--the extractors of metal and geothermal of the alliance, built or under way, from the register of AlliesAM (their
--places), and the ones of the enemy that ENEMY_STATIC has: the spot of each is taken
function EcoAM:findExtractors()
	for _, SPOT in pairs(self.SPOT_OF) do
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
	local spot, least = self:closestSpot(i, x, z, nil, SPOT_REACH * SPOT_REACH)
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

function EcoAM:countSpots(ZONE)
	local COUNT = ZONE.COUNT
	COUNT.free, COUNT.ours, COUNT.ally, COUNT.enemy = 0, 0, 0, 0
	for _, SPOT in ipairs(ZONE.SPOTS) do
		COUNT[SPOT.state] = COUNT[SPOT.state] + 1
	end
end

function EcoAM:lookCells(ZONE) --the territory and the threat of its cells
	local BUILDER_UNIT = self.ai.armygm.UNITS[BUILDER]
	local ours, enemy, threat = false, false, 0
	for _, i in ipairs(ZONE.GROUP.CELLS) do
		local territory = self.ai.controlam:TerritoryAt("G", i)
		ours = ours or territory == "ours" or territory == "contested"
		enemy = enemy or territory == "enemy" or territory == "contested"
		threat = math.max(threat, self.ai.threatam:ThreatFor(BUILDER_UNIT, i))
	end
	ZONE.threat = threat
	ZONE.territory = enemy and (ours and "contested" or "enemy") or ours and "ours" or "neutral"
end

function EcoAM:giveZone(ZONE) --to the team with the closest anchor; not a zone of the enemy, or all taken by the others
	ZONE.team = nil
	if ZONE.territory == "enemy" or ZONE.COUNT.free + ZONE.COUNT.ours == 0 then
		return
	end
	local TEAM = self:closestTeam(ZONE.GROUP.POS)
	if TEAM then
		ZONE.team = TEAM.id
		TEAM.ZONES[#TEAM.ZONES + 1] = ZONE
	end
end

function EcoAM:closestTeam(POS)
	local BEST ---@type table?
	local least = math.huge ---@type number squared
	for _, TEAM in ipairs(self.TEAM_LIST) do
		local ANCHOR = self.ai.gridgm.CELLS[TEAM.ANCHOR] ---@type table?
		if ANCHOR then
			local dx, dz = POS.x - ANCHOR.POS.x, POS.z - ANCHOR.POS.z
			local distance = dx * dx + dz * dz
			if distance < least then
				BEST, least = TEAM, distance
			end
		end
	end
	return BEST
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
local LETTER_COLOURS = { L = "white", N = "aqua", E = "yellow", A = "red", C = "purple" } ---@type table<string, string> the cells in its Glass

function EcoAM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	for i = 1, self.ai.gridgm.gridArea do
		local letter = self.ROLE[i]
		if letter then
			local label = letter .. " team " .. self.OWNER[i]
			self.ai.gridgm:DrawCell(self.map, i, COLOURS[LETTER_COLOURS[letter] .. "Glass"], label, CHANNEL)
		end
	end
	for _, ZONE in ipairs(self.ZONES) do
		local label = "metal " .. (ZONE.team and "team " .. ZONE.team or "nobody")
		self.map:DrawPoint(ZONE.GROUP.POS, ZONE.team and COLOURS.green or COLOURS.white, label, CHANNEL)
	end
end
