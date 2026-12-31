shard_include("toolbox")
shard_include("debug_gm")
shard_include("players")
shard_include("schedule")
shard_include("faction_lists")

--the units of the ally team, of AIs and humans: the one register of them in SGO, and where they are.
--
--The register has a card for every unit of every team of the alliance: its ID, team, type (the UNIT of ArmyGM),
--whether it is finished, whether it came from another team, and for a building its place, cell and footprint, read
--from the engine once, when the unit comes. A mobile unit has no place in its card: who wants it asks the engine.
--A card comes with the events (UnitCreated, UnitBuilt, UnitGiven, UnitDead), and the count of a team, one a step (a
--step every Schedule.STEP frames), makes the register right without them: a unit counted that has no card gets one, a
--card whose unit no count of the round found goes at the end of the round. An ally module hears the events of every
--unit of the game, of the humans and of the other AIs too (the loader delivers them to every ally object:
--DeliverToShared of loader/delivery.lua), from the first event or frame on; the count is there for what happens before,
--and for a unit whose ID came back without them.
--A dead unit leaves its lists at once, and its card can still be read (Unit) until the next turn of the module: the
--modules of a team hear of the death after this one.
--
--The cards are read by unit (Unit), and by team and key (List); the lists are the register's own, read
--only. TeamCovers tells whether a place is in range of a tower of a team, InRadar in reach of a radar of the alliance; Near and
--StripMetal our metal in the strip of a shot. The keys are the category of ArmyGM of the unit, and four more from its fields: BUILDING (immobile), ARMED
--(immobile, it shoots), RADAR (immobile, with a radar) and UNFINISHED (being built). A gun of LongGuns has the key
--GUN_KEY in place of its category: it is no tower for who asks what is covered. TURRET_LIST is the armed buildings but the guns
--of the alliance that are finished and in the map, the ones in the cover (finish, remove), for ControlAM and MilitaryTM;
--LAB_LIST the labs of the alliance, built or under way, with their footprint, that
--who asks PathGM for a road gives it, and that StaticAM defends. The units of a team of SGO by purpose are in
--allies_purpose.lua; the flight of a builder of SGO is on its card too (SetFled, told by BuildersTM)
AlliesAM = class(Players)

local LAYERS = Toolbox.LAYERS ---@type string[]
local KINDS = { "ARMED", "UNARMED", "TURRETS", "BUILDINGS" } --mobile armed and unarmed, immobile armed and unarmed
local CHANNEL = DebugGM.CHANNELS.alliesam ---@type integer of the drawings
local SQUARE = 8 --elmos of a square of the footprint
local GUN_KEY = "gun" --the key of the guns of LongGuns in the lists
local EMPTY = {} --the list of a key that no unit has
--TEMPORARY, to be measured
local RADAR_LEAST = 1000 --@tune 500 2000 elmos of radar from which a building of the alliance is a radar for the cover of the extractors

local spGetTeamUnits = Spring.GetTeamUnits
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitBuildFacing = Spring.GetUnitBuildFacing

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
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.DRAW_LAYER_ORDER = { "units", "cover" } ---@type string[]
	self.DRAW_LAYERS = { units = true, cover = false } ---@type table<string, boolean>
	self.TEAMS = Spring.GetTeamList(self.ai.allyId) or {} ---@type integer[]
	self.turn = 1 --the place in TEAMS of the next team to count
	self.stepFrame = nil ---@type integer? the frame the steps reached (Schedule.Steps)
	self.ALLY = self.ai.gridgm:NewLayer(resetCell) --the metal of the units by cell, only for the drawing (countUnits)
	self:register()
	self:initPlayers(self.TEAMS)
	self:initCover()
	self:initPurposes()
end

function AlliesAM:Update() --the dead of the last turn forgotten, the teams dead, then the steps owed since it
	self:forgetDead()
	self:lookDead(self.TEAMS)
	self:lookStarts(self.TEAMS)
	for _ = 1, Schedule.Steps(self, "stepFrame", self.game:Frame()) do
		self:step()
	end
end

function AlliesAM:step() --one team a step, the register is right when all of them are counted
	local teamId = self.TEAMS[self.turn]
	if not teamId then
		return
	end
	self:countTeam(teamId)
	self.turn = self.turn + 1
	if self.turn > #self.TEAMS then
		self.turn = 1
		self:reconcile()
		self:DrawDebug()
	end
end

function AlliesAM:countTeam(teamId) --every unit of the team has its card, seen in this round
	local units = spGetTeamUnits(teamId) or {}
	for _, unitID in ipairs(units) do
		self:counted(unitID, spGetUnitDefID(unitID), teamId)
	end
end

function AlliesAM:countUnits() --ALLY again, for the drawing: the units finished of the alliance
	self.ALLY:Clear()
	for _, CARD in ipairs(self.ALL) do
		if CARD.finished then
			self:countUnit(CARD)
		end
	end
end

function AlliesAM:countUnit(CARD) --a building where its card says, a mobile unit where it is now
	local UNIT, i = CARD.UNIT, CARD.INDEX
	if not UNIT.isImmobile then
		local x, _, z = spGetUnitPosition(CARD.id)
		i = x and self.ai.gridgm:RawPosToIndex(x, z)
	end
	if not i then --a plane can leave the map
		return
	end
	local METAL = self.ALLY:Get(i)[self:kindOf(UNIT)]
	local layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	METAL[layer] = METAL[layer] + UNIT.metalCost
	self.ALLY:Mark(i)
end

function AlliesAM:kindOf(UNIT)
	if UNIT.isImmobile then
		return UNIT.maxRange > 0 and "TURRETS" or "BUILDINGS"
	end
	return UNIT.maxRange > 0 and "ARMED" or "UNARMED"
end

-- the register

--the keys of the lists of a type of unit: its category (GUN_KEY of a gun), and BUILDING, ARMED, RADAR of a building
---@return string[]
function AlliesAM:keysOf(UNIT)
	local KEYS = self.KEYS_OF[UNIT.defId] ---@type string[]?
	if not KEYS then
		KEYS = { LongGuns[UNIT.name] and GUN_KEY or UNIT.category }
		if UNIT.isImmobile then
			KEYS[#KEYS + 1] = "BUILDING"
			if UNIT.maxRange > 0 then
				KEYS[#KEYS + 1] = "ARMED"
			end
			if (UNIT.radarDistance or 0) > 0 then
				KEYS[#KEYS + 1] = "RADAR"
			end
		end
		self.KEYS_OF[UNIT.defId] = KEYS
	end
	return KEYS
end

function AlliesAM:register()
	self.UNITS = {} ---@type table<integer, table?> unit ID -> its card
	self.ALL = {} ---@type table[] the cards in a row, the oldest first
	self.LISTS = {} ---@type table<integer, table<string, table[]>> team -> key -> its cards
	for _, teamId in ipairs(self.TEAMS) do
		self.LISTS[teamId] = {}
	end
	self.AT = {} ---@type table<integer, table[]?> cell -> the cards of the buildings in it
	self.TURRET_LIST = {} ---@type table[] the armed buildings of the alliance, finished and in the map, but the guns
	self.LAB_LIST = {} ---@type table[] the labs of the alliance, built or under way
	self.DEAD_CARDS = {} ---@type table[] the cards of the units dead since the last turn (DEAD is of Players: the teams)
	self.KEYS_OF = {} ---@type table<integer, string[]> unit def ID -> the keys of its lists
	self.PROMISES = {} ---@type table<integer, table[]?> cell -> the places promised to builders there (Promise)
	self.PROMISE_OF = {} ---@type table<integer, table?> builder unit ID -> its promise (StaticAM reads the towers)
	self.round = 1 ---@type integer the rounds of the counts, from 1
	self.NEAR_X, self.NEAR_Z, self.NEAR_M = {}, {}, {} ---@type number[], number[], number[] of the last Near
	self.NEAR_HX, self.NEAR_HZ = {}, {} ---@type number[], number[] the half sides of their footprints; 0 for a mobile unit
end

local function link(LIST, CARD, slot) --CARD at the end of LIST, its place in CARD[slot]
	LIST[#LIST + 1] = CARD
	CARD[slot] = #LIST
end

local function unlink(LIST, CARD, slot) --out of LIST, the last one takes its place
	local n, last = CARD[slot], #LIST
	if not n or LIST[n] ~= CARD then
		return
	end
	local LAST = LIST[last]
	LIST[last] = nil
	if n ~= last then
		LIST[n], LAST[slot] = LAST, n
	end
	CARD[slot] = nil
end

local function linkKey(TEAM_LISTS, key, CARD)
	local LIST = TEAM_LISTS[key] or {}
	TEAM_LISTS[key] = LIST
	LIST[#LIST + 1] = CARD
	CARD.SLOTS[key] = #LIST
end

local function unlinkKey(TEAM_LISTS, key, CARD)
	local LIST, n = TEAM_LISTS[key], CARD.SLOTS[key]
	if not LIST or not n or LIST[n] ~= CARD then
		return
	end
	local last = #LIST
	local LAST = LIST[last]
	LIST[last] = nil
	if n ~= last then
		LIST[n], LAST.SLOTS[key] = LAST, n
	end
	CARD.SLOTS[key] = nil
end

function AlliesAM:linkTeam(CARD) --in the lists of its team
	local TEAM_LISTS = self.LISTS[CARD.team]
	for _, key in ipairs(self:keysOf(CARD.UNIT)) do
		linkKey(TEAM_LISTS, key, CARD)
	end
	if not CARD.finished then
		linkKey(TEAM_LISTS, "UNFINISHED", CARD)
	end
	self:toBase(CARD.team, CARD.id, CARD.UNIT, CARD.x, CARD.z)
end

function AlliesAM:unlinkTeam(CARD)
	local TEAM_LISTS = self.LISTS[CARD.team]
	for _, key in ipairs(self:keysOf(CARD.UNIT)) do
		unlinkKey(TEAM_LISTS, key, CARD)
	end
	unlinkKey(TEAM_LISTS, "UNFINISHED", CARD)
	self:offBase(CARD.team, CARD.id)
end

--the place of a building, once: x, z, its cell, and the half sides of its footprint as it faces
function AlliesAM:place(CARD)
	local UNIT = CARD.UNIT
	local x, _, z = spGetUnitPosition(CARD.id)
	CARD.x, CARD.z = x, z
	CARD.INDEX = x and self.ai.gridgm:RawPosToIndex(x, z) or nil
	local halfX, halfZ = (UNIT.xsize or 0) * SQUARE / 2, (UNIT.zsize or 0) * SQUARE / 2
	if (spGetUnitBuildFacing(CARD.id) or 0) % 2 == 1 then --facing east or west
		halfX, halfZ = halfZ, halfX
	end
	CARD.halfX, CARD.halfZ = halfX, halfZ
end

--a card for a unit of a team of the alliance (nil for a team out of it, or an object); given: it came from another team
function AlliesAM:enter(unitID, defId, teamId, given)
	local UNIT = defId and self.ai.armygm.DEFS[defId] ---@type table?
	if not UNIT or UNIT.category == "object" or not self.LISTS[teamId] then
		return nil
	end
	local CARD = { id = unitID, team = teamId, defId = defId, UNIT = UNIT, finished = false, given = given == true }
	CARD.seen, CARD.dead, CARD.covers, CARD.SLOTS = self.round, false, false, {}
	if UNIT.isImmobile then
		self:place(CARD)
		if CARD.INDEX then
			local AT = self.AT[CARD.INDEX] or {}
			self.AT[CARD.INDEX] = AT
			link(AT, CARD, "cellSlot")
		end
		if UNIT.isFactory then
			link(self.LAB_LIST, CARD, "labSlot")
		end
	end
	self.UNITS[unitID] = CARD
	link(self.ALL, CARD, "allSlot")
	self:linkTeam(CARD)
	if not spGetUnitIsBeingBuilt(unitID) then
		self:finish(CARD)
	end
	return CARD
end

function AlliesAM:finish(CARD) --once; a turret, but a gun, is in the cover (allies_cover.lua) from here on
	if CARD.finished then
		return
	end
	CARD.finished = true
	unlinkKey(self.LISTS[CARD.team], "UNFINISHED", CARD)
	if CARD.UNIT.isImmobile and CARD.UNIT.maxRange > 0 and CARD.INDEX and not LongGuns[CARD.UNIT.name] then
		link(self.TURRET_LIST, CARD, "turretSlot")
		CARD.covers = true
		self:AddTurret(CARD)
	end
end

--out of every list, and of the cover; readable until the next turn
function AlliesAM:remove(CARD)
	if CARD.dead then
		return
	end
	CARD.dead = true
	self:Unpromise(CARD.id) --of a builder whose team did not end it
	self:unlinkTeam(CARD)
	unlink(self.ALL, CARD, "allSlot")
	unlink(self.TURRET_LIST, CARD, "turretSlot")
	unlink(self.LAB_LIST, CARD, "labSlot")
	if CARD.INDEX and self.AT[CARD.INDEX] then
		unlink(self.AT[CARD.INDEX], CARD, "cellSlot")
	end
	if CARD.covers then
		self:RemoveTurret(CARD)
	end
	self.DEAD_CARDS[#self.DEAD_CARDS + 1] = CARD
end

function AlliesAM:forgetDead() --the cards of the dead units are not read any more
	local DEAD = self.DEAD_CARDS
	for n = #DEAD, 1, -1 do
		local CARD = DEAD[n]
		if self.UNITS[CARD.id] == CARD then
			self.UNITS[CARD.id] = nil
		end
		DEAD[n] = nil
	end
end

--the card of a unit counted in the team: a new one if it has none, or if its ID is of a unit of another type now (the
--old one went with no event); seen in this round, finished if the engine says so; nil for an object, and for a unit just
--dead that the engine still gives in its team
function AlliesAM:counted(unitID, defId, teamId)
	local CARD = self.UNITS[unitID]
	if CARD and (CARD.dead or CARD.defId ~= defId) then
		self:remove(CARD)
		CARD = nil
	end
	if not CARD then
		if spGetUnitIsDead(unitID) then
			return nil
		end
		return self:enter(unitID, defId, teamId, false)
	end
	if CARD.team ~= teamId then --it went to another team of the alliance, with no event
		self:unlinkTeam(CARD)
		CARD.team = teamId
		self:linkTeam(CARD)
	end
	CARD.seen = self.round
	if not CARD.finished and not spGetUnitIsBeingBuilt(unitID) then
		self:finish(CARD)
	end
	return CARD
end

function AlliesAM:reconcile() --at the end of a round: the cards that no count of the round found go
	local ALL = self.ALL
	for n = #ALL, 1, -1 do
		local CARD = ALL[n]
		if CARD.seen < self.round then
			self:remove(CARD)
		end
	end
	self.round = self.round + 1
end

--the card of a unit of the alliance (UNITS: id, team, defId, UNIT, finished, given; x, z, INDEX, halfX, halfZ of a
--building; whole: UnitCreated; purpose, purposeTeam: SetPurpose; fled, fledX, fledZ, fledFrame: SetFled), nil if none; a dead one until the
--next turn of the module (dead true). Read only
function AlliesAM:Unit(unitID)
	return self.UNITS[unitID]
end

--the cards of the units of the team with the key (a category of ArmyGM, gun, BUILDING, ARMED, RADAR, UNFINISHED). CAUTION:
--the list of the register, read only and not kept: it changes with the units
function AlliesAM:List(teamId, key)
	local TEAM_LISTS = self.LISTS[teamId]
	return TEAM_LISTS and TEAM_LISTS[key] or EMPTY
end

local function rangeOn(UNIT, layer) --of a tower on the layer; on the ground the one of Toolbox.GuardRange
	return layer == "G" and Toolbox.GuardRange(UNIT) or UNIT.RANGE[layer]
end

--x, z, so far from a tower of type UNIT (squared), is in its range on the layer; on the ground Toolbox.Guards
local function inRange(UNIT, layer, x, z, squared)
	if layer == "G" then
		return Toolbox.Guards(UNIT, x, z, squared)
	end
	local range = UNIT.RANGE[layer]
	return range > 0 and squared <= range * range
end

--a building of the team with the key (List) is finished; with layer, one with a range on it (rangeOn)
function AlliesAM:HasFinished(teamId, key, layer)
	for _, CARD in ipairs(self:List(teamId, key)) do
		if CARD.finished and (not layer or rangeOn(CARD.UNIT, layer) > 0) then
			return true
		end
	end
	return false
end

--a fusion of the team of the kind of FactionLists (fusion, afusion), of any side, finished and alive, wherever it stands
--(given to it too)
function AlliesAM:FusionAlive(teamId, kind)
	for _, CARD in ipairs(self:List(teamId, "fusion")) do
		if CARD.finished and BuildingKinds[CARD.UNIT.name] == kind then
			return true
		end
	end
	return false
end

--x, z is in the base of the team: within Toolbox.BASE_REACH from its middle (true without a middle)
function AlliesAM:InBase(teamId, x, z)
	local baseX, baseZ = self:Base(teamId)
	return not baseX or Toolbox.DistanceSquared(x, z, baseX, baseZ) <= Toolbox.BASE_REACH * Toolbox.BASE_REACH
end

--the place near which the nano turrets of the team go: a lab finished of the highest level (order 58), of two of a
--level the first in the list; else the first under way; and true. Else baseX, baseZ, the middle of the base that the
--caller gives (nil if it has none), and false
function AlliesAM:NanoCentre(teamId, baseX, baseZ)
	local x, z, best = nil, nil, 0 ---@type number?, number?, number
	local underX, underZ = nil, nil ---@type number?, number?
	for _, CARD in ipairs(self:List(teamId, "factory")) do
		local level = CARD.UNIT and CARD.UNIT.techLevel or 1
		if CARD.x and CARD.finished and level > best then
			x, z, best = CARD.x, CARD.z, level
		elseif CARD.x and not underX then
			underX, underZ = CARD.x, CARD.z
		end
	end
	if x then
		return x, z, true
	elseif not underX then
		return baseX, baseZ, false
	end
	return underX, underZ, true
end

--the distance from x, z to the nano turret of the team finished closest to it; -1 if none (the black box, line ecoplace)
function AlliesAM:NanoDistance(teamId, x, z)
	local least = math.huge
	for _, NANO in ipairs(self:List(teamId, "nano")) do
		if NANO.finished and NANO.x then
			least = math.min(least, (NANO.x - x) ^ 2 + (NANO.z - z) ^ 2)
		end
	end
	return least < math.huge and math.sqrt(least) or -1
end

--a tower of the team (the category turret of ArmyGM), built or under way and in its place, has x, z in range on the layer;
--with finished, a tower finished only (order 53)
function AlliesAM:TeamCovers(teamId, layer, x, z, finished)
	for _, CARD in ipairs(self:List(teamId, "turret")) do
		local there = CARD.x and (CARD.finished or not finished)
		if there and inRange(CARD.UNIT, layer, x, z, (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2) then
			return true
		end
	end
	return false
end

--the units of the alliance but skipID within reach of x, z, a building by any part of its footprint: in NEAR_X, NEAR_Z,
--NEAR_M, NEAR_HX, NEAR_HZ (a building at the place of its card, a mobile unit where it is now; its whole metal), until the
--next call; how many
function AlliesAM:Near(x, z, reach, skipID)
	local NX, NZ, NM, HX, HZ, count = self.NEAR_X, self.NEAR_Z, self.NEAR_M, self.NEAR_HX, self.NEAR_HZ, 0
	for _, CARD in ipairs(self.ALL) do
		local unitX, unitZ = CARD.x, CARD.z
		if not CARD.UNIT.isImmobile then
			unitX, _, unitZ = spGetUnitPosition(CARD.id)
		end
		local halfX, halfZ = CARD.halfX or 0, CARD.halfZ or 0
		local farX = unitX and math.max(0, math.abs(unitX - x) - halfX)
		local farZ = unitX and math.max(0, math.abs(unitZ - z) - halfZ)
		if CARD.id ~= skipID and unitX and farX ^ 2 + farZ ^ 2 <= reach * reach then
			count = count + 1
			HX[count], HZ[count] = halfX, halfZ
			NX[count], NZ[count], NM[count] = unitX, unitZ, CARD.UNIT.metalCost or 0
		end
	end
	return count
end

--the metal of the first near units of Near in the strip of a shot from x, z toward toX, toZ: range long from x, z, half
--wide on each side of the line (a mobile unit by its middle, a building if the strip touches its footprint: no side of the
--one nor of the other has them apart)
function AlliesAM:StripMetal(near, x, z, toX, toZ, range, half)
	local length = math.sqrt((toX - x) ^ 2 + (toZ - z) ^ 2)
	local alongX, alongZ = length > 0 and (toX - x) / length or 1, length > 0 and (toZ - z) / length or 0
	local metal, partX, partZ = 0, math.abs(alongX), math.abs(alongZ)
	local stripX, stripZ = partX * range / 2 + partZ * half, partZ * range / 2 + partX * half
	for n = 1, near do
		--from the middle of the strip
		local dx = self.NEAR_X[n] - x - alongX * range / 2
		local dz = self.NEAR_Z[n] - z - alongZ * range / 2
		local halfX, halfZ = self.NEAR_HX[n], self.NEAR_HZ[n]
		local along, across = math.abs(dx * alongX + dz * alongZ), math.abs(dx * alongZ - dz * alongX)
		local touches = along <= range / 2 + halfX * partX + halfZ * partZ
			and across <= half + halfX * partZ + halfZ * partX
		if touches and math.abs(dx) <= stripX + halfX and math.abs(dz) <= stripZ + halfZ then
			metal = metal + self.NEAR_M[n]
		end
	end
	return metal
end

--a radar of the alliance (order 43), built or under way (the buildings of every team of the alliance with RADAR, with a
--reach of RADAR_LEAST or more), reaches x, z
function AlliesAM:InRadar(x, z)
	for _, team in ipairs(self.TEAMS) do
		for _, CARD in ipairs(self:List(team, "RADAR")) do
			local reach = CARD.UNIT.radarDistance
			if reach >= RADAR_LEAST and CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach * reach then
				return true
			end
		end
	end
	return false
end

--the radars of the alliance, built or under way, that count for InRadar
function AlliesAM:Radars()
	local count = 0
	for _, team in ipairs(self.TEAMS) do
		for _, CARD in ipairs(self:List(team, "RADAR")) do
			if CARD.UNIT.radarDistance >= RADAR_LEAST then
				count = count + 1
			end
		end
	end
	return count
end

--the first thing of the list that overlaps, of a team other than skipTeam and, with by, that arrives by then (the
--things with an arrive); nil if none
local function overlapIn(LIST, x, z, halfX, halfZ, skipTeam, by)
	for _, THING in ipairs(LIST or EMPTY) do
		local apart = math.abs(THING.x - x) >= THING.halfX + halfX or math.abs(THING.z - z) >= THING.halfZ + halfZ
		local late = by and THING.arrive and THING.arrive > by
		if not apart and not late and THING.team ~= skipTeam then
			return THING
		end
	end
	return nil
end

local function inWay(x, z, halfX, halfZ, wayX, wayZ, wayHalfX, wayHalfZ) --the footprint is in the way out, if there is one
	return wayX ~= nil and math.abs(wayX - x) < wayHalfX + halfX and math.abs(wayZ - z) < wayHalfZ + halfZ
end

--the card of a building of the alliance, built or under way, of a team other than skipTeam (if given), whose footprint
--overlaps the one of half sides halfX, halfZ at x, z (0, 0: x, z on its footprint); nil if none. A footprint is
--smaller than a cell: the buildings of the cell of x, z and of the ones around it
function AlliesAM:BuildingOn(x, z, halfX, halfZ, skipTeam)
	return self:overlapping(self.AT, x, z, halfX, halfZ, skipTeam)
end

--the promise of a place to a builder of the alliance (Promise) of a team other than skipTeam whose footprint overlaps
--the one of half sides halfX, halfZ at x, z, and, with by, that arrives there by that frame: its PROMISE (team,
--builder, x, z, halfX, halfZ, arrive, tower, defID), nil if none
function AlliesAM:PromiseOn(x, z, halfX, halfZ, skipTeam, by)
	return self:overlapping(self.PROMISES, x, z, halfX, halfZ, skipTeam, by)
end

--a footprint of half sides halfX, halfZ at x, z is before the door of a lab of the alliance, there or promised to a
--builder: in its way out (PlacesGM:WayOut, order 145)
function AlliesAM:BeforeDoor(x, z, halfX, halfZ)
	local placesgm, DEFS = self.ai.placesgm, self.ai.armygm.DEFS
	for _, CARD in ipairs(self.LAB_LIST) do
		local facing = spGetUnitBuildFacing(CARD.id) or 0
		if CARD.x and inWay(x, z, halfX, halfZ, placesgm:WayOut(CARD.defId, CARD.x, CARD.z, facing)) then
			return true
		end
	end
	for _, PROMISE in pairs(self.PROMISE_OF) do
		local defID = DEFS[PROMISE.defID or 0] and DEFS[PROMISE.defID].isFactory and PROMISE.defID
		local facing = defID and placesgm:FacingOf(PROMISE.INDEX)
		if defID and inWay(x, z, halfX, halfZ, placesgm:WayOut(defID, PROMISE.x, PROMISE.z, facing)) then
			return true
		end
	end
	return false
end

--a builder of the team goes to build at x, z, on a footprint of half sides halfX, halfZ, where it arrives at the frame
--arrive: the place is promised to it until Unpromise (its job is over, or its building is there). One for a builder.
--tower: the def ID of the tower that shoots it goes to make (Toolbox.TowerPromised), nil if it is not one, and kept nil
--for a gun of LongGuns; defID: of what it goes to make, whatever it is
function AlliesAM:Promise(teamId, builderID, x, z, halfX, halfZ, arrive, tower, defID)
	self:Unpromise(builderID)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return
	end
	local PROMISE = { team = teamId, builder = builderID, x = x, z = z, halfX = halfX, halfZ = halfZ, INDEX = i }
	local gun = tower and LongGuns[self.ai.armygm.DEFS[tower].name]
	PROMISE.arrive, PROMISE.tower, PROMISE.defID = arrive, not gun and tower or nil, defID
	local LIST = self.PROMISES[i] or {}
	self.PROMISES[i] = LIST
	link(LIST, PROMISE, "cellSlot")
	self.PROMISE_OF[builderID] = PROMISE
end

function AlliesAM:Unpromise(builderID)
	local PROMISE = self.PROMISE_OF[builderID]
	if PROMISE then
		unlink(self.PROMISES[PROMISE.INDEX], PROMISE, "cellSlot")
		self.PROMISE_OF[builderID] = nil
	end
end

--a builder of the team goes to make a tower whose range on the layer reaches x, z (the tower is not there yet)
function AlliesAM:Planned(teamId, layer, x, z)
	local DEFS = self.ai.armygm.DEFS
	for _, PROMISE in pairs(self.PROMISE_OF) do
		if PROMISE.tower and PROMISE.team == teamId then
			if inRange(DEFS[PROMISE.tower], layer, x, z, (PROMISE.x - x) ^ 2 + (PROMISE.z - z) ^ 2) then
				return true
			end
		end
	end
	return false
end

--a builder of the team flees from x, z since the frame, until FledOver (told by its BuildersTM, that chooses it): the
--order is given, so it is a fact of the unit, on its card: made here if the unit is there before its event. The card
--goes with the unit, and the flight with it: a builder given to another team does not flee
function AlliesAM:SetFled(teamId, unitID, defId, x, z, frame)
	local CARD = self:entered(unitID, defId, teamId, false)
	if CARD then
		CARD.fled, CARD.fledX, CARD.fledZ, CARD.fledFrame = true, x, z, frame
	end
end

function AlliesAM:FledOver(unitID)
	local CARD = self:Unit(unitID)
	if CARD then
		CARD.fled, CARD.fledX, CARD.fledZ, CARD.fledFrame = nil, nil, nil, nil
	end
end

function AlliesAM:Fled(unitID) --the unit is in flight; a dead one too, while its card can be read
	local CARD = self:Unit(unitID)
	return CARD ~= nil and CARD.fled == true
end

function AlliesAM:FledFrom(unitID) --x, z, frame: from where the unit fled, and when; nil if it did not
	local CARD = self:Unit(unitID)
	if CARD then
		return CARD.fledX, CARD.fledZ, CARD.fledFrame
	end
	return nil
end

--in CELLS (cell -> a list of things with team, x, z, halfX, halfZ), the first thing of a team other than skipTeam that
--overlaps the footprint at x, z; in the cell of x, z and the ones around it (a footprint is smaller than a cell)
function AlliesAM:overlapping(CELLS, x, z, halfX, halfZ, skipTeam, by)
	local grid = self.ai.gridgm
	local i = grid:RawPosToIndex(x, z)
	if not i then
		return nil
	end
	local THING = overlapIn(CELLS[i], x, z, halfX, halfZ, skipTeam, by)
	for _, j in ipairs(grid.NEIGHBOURS[i]) do
		THING = THING or overlapIn(CELLS[j], x, z, halfX, halfZ, skipTeam, by)
	end
	return THING
end

-- the players (Players): what the allies have, exact, from the events of their units

--a card for the unit, a new one if its ID was of another unit: given, it came from another team
function AlliesAM:entered(unitID, unitDefId, teamId, given)
	local CARD = self.UNITS[unitID]
	if CARD and not CARD.dead and CARD.defId == unitDefId and CARD.team == teamId then
		CARD.given = CARD.given or given
		return CARD
	end
	if CARD then
		self:remove(CARD)
	end
	return self:enter(unitID, unitDefId, teamId, given)
end

function AlliesAM:UnitCreated(unit, unitDefId, teamId)
	local unitID = unit:ID()
	local CARD = self:entered(unitID, unitDefId, teamId, false)
	if CARD then
		CARD.whole = CARD.finished --nobody built it: resurrected, or the commander at the start
		if CARD.UNIT.category == "commander" then
			local x, _, z = spGetUnitPosition(unitID)
			self:startAt(teamId, x, z)
		end
	end
	self:playerUnit(unitID, unitDefId, teamId, CARD)
end

--a unit that changed team: dead for the old one (UnitDead, from UnitTaken), new for this one, built if finished
function AlliesAM:UnitGiven(unit, unitDefId, teamId)
	local unitID = unit:ID()
	local CARD = self:entered(unitID, unitDefId, teamId, true)
	self:playerUnit(unitID, unitDefId, teamId, CARD)
	if CARD and CARD.finished then
		self:unitFinished(unitID)
	end
end

function AlliesAM:UnitBuilt(unit, unitDefId, teamId)
	local unitID = unit:ID()
	local CARD = self.UNITS[unitID]
	if CARD and not CARD.dead then
		self:finish(CARD)
	elseif self.LISTS[teamId] then --its creation went unheard
		self:entered(unitID, unitDefId, teamId, false)
	end
	if self.PLAYERS[teamId] then
		self:unitFinished(unitID)
	end
end

function AlliesAM:UnitDead(unit)
	local unitID = unit:ID()
	local CARD = self.UNITS[unitID]
	if CARD then
		self:remove(CARD)
	end
	self:unitGone(unitID)
end

--the player of the team learns of the unit; the place of a building from its card
function AlliesAM:playerUnit(unitID, unitDefId, teamId, UNIT_CARD)
	local CARD = self.PLAYERS[teamId] ---@type PlayerCard?
	local FACTS = CARD and self:factsOf(unitDefId)
	if not CARD or not FACTS then
		return
	end
	local x, z ---@type number?, number?
	if UNIT_CARD and UNIT_CARD.UNIT.isImmobile then
		x, z = UNIT_CARD.x, UNIT_CARD.z
	else
		local unitX, _, unitZ = spGetUnitPosition(unitID)
		x, z = unitX, unitZ
	end
	if not CARD.DEFS[unitDefId] then
		self:seeDef(CARD, unitDefId, FACTS, nil, x, z)
	end
	if FACTS.tracked and not self.TRACKED[unitID] then --a unit given is there as it came: finished, or not
		local given = UNIT_CARD ~= nil and UNIT_CARD.given
		local verb, built = given and "given" or "placed", given and UNIT_CARD.finished
		self:unitStarted(unitID, CARD, self.ai.armygm.DEFS[unitDefId], FACTS, verb, built, x, z)
	end
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function AlliesAM:DrawDebug() --the layers that are on, each switched apart (/luarules sgodebug alliesam <layer> on|off)
	if not DebugGM.Clear(self) then
		return
	end
	if self.DRAW_LAYERS.units then
		self:drawUnits()
	end
	if self.DRAW_LAYERS.cover then
		self:drawCover()
	end
end

function AlliesAM:drawUnits() --the metal of the units, by cell
	self:countUnits()
	for _, i in ipairs(self.ALLY.LIST) do
		local CELL, label = self.ALLY:Get(i), ""
		for _, kind in ipairs(KINDS) do
			local METAL = CELL[kind]
			label = label .. string.format("%s G%d A%d S%d ", string.lower(kind), METAL.G, METAL.A, METAL.S)
		end
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.greenGlass, label, CHANNEL)
	end
end

shard_include("allies_cover")
shard_include("allies_purpose")
