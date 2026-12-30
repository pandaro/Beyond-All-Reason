shard_include("toolbox")
shard_include("debug_gm")
shard_include("schedule")
shard_include("players")
shard_include("faction_lists")

EnemyAM = class(Players) --what we know of the enemies, from the events of the los and of the radar

local LAYERS = Toolbox.LAYERS ---@type string[]
local KINDS = { "ARMED", "UNARMED", "UNKNOWN" } --of the mobile enemies
local FLYING = 50 --@tune 25 100 elmos over the ground or the water: a dot of the radar this high flies
local UNDER = 15 --@tune 8 30 elmos under the water: a dot this low is submerged, subs go no shallower
local STILL = 0.1 --@tune 0.05 0.2 elmos a frame: a dot of the radar slower than this has not moved, the buildings have 0
--the enemy seen is not forgotten (the user, decision 64): an enemy of the army seen that leaves the los and the radar,
--or that hit us unseen and did not hit again in a turn, goes in the memory, until it dies (or is reclaimed, or changes
--team). Seen again, on the radar or hitting us, it leaves the memory and is in its set again; lost again, in the memory
--again. Order 85 (pandaro): the memory is a grid, in the cell of the last place of the unit (MEMORY, MEMORY_CELLS), and
--that cell is to be explored again (ScoutedAM:Unscout); it counts in the whole force of the enemy (PileMetal: the
--advantage, t2Due)
local CHANNEL = DebugGM.CHANNELS.enemyam ---@type integer of the drawings
--TEMPORARY: the metal of the buildings of the economy seen and alive in a zone of ZonesGM that makes a concentration of
--the enemy economy, and how much it grows for another event
local ECO_CLUSTER_METAL = 1500 --@tune 750 3000
local ECO_CLUSTER_GROWTH = 1.5 --@tune 1.1 3
local INTRUDER_FRAMES = 30 --the mobile enemies are looked at for intruders this often (black box only)
--a mobile antiair of the enemy out of sight counts half after so long (Antiair, the stop of the air of MilitaryTM)
local AA_MEMORY_HALF = 5400 --@tune 2700 10800 frames
local SQUARE = 8 --elmos of a square of the footprint
--a dot of the radar that moved, never seen in the los, while no armed mobile unit of its team is known (DotWorth): its
--metal, the average cost of the armed units of level 1 of an army (90 to 140 in the games of the suite), and its range,
--in elmos: the median of the longest weapon of BAR's armed mobiles is 600 in the air and submerged, 620 to 625 on the ground
local DOT_METAL = 120 --@tune 90 140
local DOT_RANGE = 600 --@tune 300 1200
--the longest road of a mobile enemy in a turn of EnemyAM (57 frames: up to 263 elmos a second), see MayBeNear
local TURN_ROAD = 500 --@tune 400 700 elmos

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitVelocity = Spring.GetUnitVelocity
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitHealth = Spring.GetUnitHealth
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spIsUnitInLos = Spring.IsUnitInLos
local spIsPosInLos = Spring.IsPosInLos
local spIsPosInRadar = Spring.IsPosInRadar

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
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.DRAW_LAYER_ORDER = { "enemies", "blobs", "threat" } ---@type string[]
	self.DRAW_LAYERS = { enemies = true, blobs = true, threat = false } ---@type table<string, boolean>
	self:teams()
	self:sets()
	self:static()
	self:unknownStatic()
	self:mobile()
	self:dots()
	--when the first enemy plane, or lab that makes one, was seen (no dot of the radar), and why: plane or lab (AirThreat)
	self.threatFrame, self.threatWhy = nil, nil ---@type integer?, string?
	--of the mobile enemies at the last turn, in metal: the ones that shoot and the dots of the radar; the ones that fly
	self.armyMetal, self.airMetal = 0, 0 ---@type number, number
	self.gunshipMetal = 0 ---@type number of the gunships seen at the last turn (GunshipMetal)
	self.armyLevel = 0 ---@type integer the highest level of the armed mobile enemies seen at the last turn (ArmyLevel)
	self.t3Seen = false ---@type boolean one of level 3 or more was seen, for the rest of the match (T3Seen)
	self:memory()
	self:players()
	--team of SGO of ours -> unit ID of an enemy that was an intruder of it -> the frame it was (its line intruder in
	--the black box), false once it had its line response
	self.INTRUDED = {} ---@type table<integer, table<integer, integer|false|nil>>
	self.intruderScan = 0 ---@type integer the frame of the next look for intruders
	--enemy team -> the frame its commander, and a lab of it, were first seen (T79: what the scouts look for first)
	self.COMMANDER_SEEN, self.LAB_SEEN = {}, {} ---@type table<integer, integer?>, table<integer, integer?>
	self:military()
	self:initThreat()
	self:initBlobs()
end

function EnemyAM:Update()
	self:countStart()
	self:lookDead(self.ENEMY_LIST)
	self:lookStarts(self.ENEMY_LIST)
	self:lookMemory()
	self:countMobiles()
	self:enemyLine()
	self:scanIntruders()
	self:DrawDebug()
end

-- who is an enemy

function EnemyAM:teams() --the teams of the other ally teams, without the critters of gaia
	self.ENEMY_TEAMS = {} ---@type table<integer, boolean?>
	self.ENEMY_LIST = {} ---@type integer[] the same in a row
	local gaia = Spring.GetGaiaTeamID()
	for _, teamId in ipairs(Spring.GetTeamList() or {}) do
		if teamId ~= gaia and Spring.GetTeamAllyTeamID(teamId) ~= self.ai.allyId then
			self.ENEMY_TEAMS[teamId] = true
			self.ENEMY_LIST[#self.ENEMY_LIST + 1] = teamId
		end
	end
end

function EnemyAM:isEnemy(unitID, unitTeam) --CAUTION: a unit that is dying can still enter the los
	return self.ENEMY_TEAMS[unitTeam] and spGetUnitIsDead(unitID) == false
end

local function isArmy(UNIT) --a mobile unit that shoots, not a commander
	return not UNIT.isImmobile
		and (UNIT.maxRange or 0) > 0
		and UNIT.category ~= "commander"
		and UNIT.category ~= "object"
end

-- the sets: a mobile enemy is in one set, a building never leaves the los

function EnemyAM:sets()
	self.ENEMIES = {} ---@type table<integer, table?> unit ID -> its data
	self.LIST = {} --the same data in a row
	self.ONRADAR = {} ---@type table<integer, boolean?> unit ID -> true, in the los too
end

--in los, radar (its type is not known: no UNIT), ghost (on the radar, its type known: seen in los, or it hit us)
--or hit (it hit us out of the los and the radar: where it hit from, HitAt); team: its team, kept from the first put
function EnemyAM:put(unitID, set, UNIT, team)
	local ENEMY, GONE = self.ENEMIES[unitID], self.MEMORY[unitID]
	if UNIT and isArmy(UNIT) then
		self:appears(unitID, UNIT.metalCost, GONE, ENEMY)
	end
	self:unpile(unitID)
	self.sightFrame, self.antiairFrame = -1, -1 --InSight and Antiair are read again
	if not ENEMY then
		ENEMY = { id = unitID, team = team, place = #self.LIST + 1, army = 0 } --place in LIST; army: its metal in armyMetal
		self.ENEMIES[unitID] = ENEMY
		self.LIST[ENEMY.place] = ENEMY
		if GONE then --who hit our things is still one when found again
			ENEMY.STRUCK = GONE.STRUCK
		end
	end
	ENEMY.set = set
	ENEMY.UNIT = UNIT
	if UNIT then --it is mobile, or an object
		self:dropUnknownStatic(ENEMY)
		if not ENEMY.x and UNIT.category ~= "object" then
			self:firstPlace(ENEMY)
		end
	end
end

--where an enemy of a known type is when it is put, so that the counts of force have it before the turn that counts it
--(countMobile). Not its place in the memory, that can be minutes old (MayBeNear). A dot waits for that turn, that says
--if it moves
function EnemyAM:firstPlace(ENEMY)
	local x, _, z = spGetUnitPosition(ENEMY.id)
	local i = x and self.ai.gridgm:RawPosToIndex(x, z)
	ENEMY.INDEX, ENEMY.x, ENEMY.z = i, x, z
	if i then
		ENEMY.layer = Toolbox.LayerAt(ENEMY.UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	end
end

--out of its set; the last of LIST takes its place. With pile, one of the army of a known type goes in the memory
function EnemyAM:drop(unitID, pile)
	local ENEMY = self.ENEMIES[unitID]
	if not ENEMY then
		return
	end
	self.sightFrame, self.antiairFrame = -1, -1 --InSight and Antiair are read again
	local UNIT = ENEMY.UNIT
	if pile and UNIT and isArmy(UNIT) then
		self:toMemory(ENEMY)
	elseif pile and UNIT and UNIT.category == "commander" then
		local x, z = self:lastPlace(ENEMY)
		self.COMMANDERS_GONE[unitID] = x and { x = x, z = z, UNIT = UNIT } or nil
	end
	self:dropUnknownStatic(ENEMY)
	local LIST = self.LIST
	local LAST = LIST[#LIST]
	LIST[ENEMY.place] = LAST
	LAST.place = ENEMY.place
	LIST[#LIST] = nil
	self.ENEMIES[unitID] = nil
end

--a plane for the threat of the air: not a drone, that lives by its carrier and calls for no tower of the antiair
local function isPlane(UNIT)
	return UNIT.mtype == "air" and UNIT.category ~= "object" and UNIT.category ~= "drone"
end

function EnemyAM:UnitEnteredLos(unitID, unitTeam, allyTeam, unitDefID)
	if not self:isEnemy(unitID, unitTeam) then
		return
	end
	local UNIT = self.ai.armygm.DEFS[unitDefID] ---@type table
	self:dotSeen(unitID, UNIT, "los")
	self:seePlayer(unitID, unitTeam, unitDefID, UNIT)
	if UNIT.category == "commander" then
		self.COMMANDER_SEEN[unitTeam] = self.COMMANDER_SEEN[unitTeam] or self.game:Frame()
	elseif UNIT.isFactory then
		self.LAB_SEEN[unitTeam] = self.LAB_SEEN[unitTeam] or self.game:Frame()
	end
	if UNIT.isImmobile and UNIT.category ~= "object" then
		self:drop(unitID)
		self:addStatic(unitID, UNIT, unitTeam)
		if Toolbox.MakesAir(UNIT, self.ai.armygm.UNITS) then
			self:airSeen("lab")
		end
	else
		if isPlane(UNIT) then
			self:airSeen("plane")
		end
		self.MOVED[unitID] = not UNIT.isImmobile or nil
		self:put(unitID, "los", UNIT, unitTeam) --an object too, so that it is not taken for an unknown dot
	end
	self:intruder(unitID, UNIT)
end

--order 77: the first plane (isPlane: not a drone) or lab of planes (finished or under way) of the enemy seen, not a dot
--of the radar, is the threat of the air (AirThreat)
function EnemyAM:airSeen(kind)
	if not self.threatFrame then
		self.threatFrame, self.threatWhy = self.game:Frame(), kind
	end
end

function EnemyAM:AirThreat() --order 77: when the threat of the air was seen and why (plane, lab); nil if never
	return self.threatFrame, self.threatWhy
end

function EnemyAM:Sighted(team) --its commander was seen, a lab of it was seen (once, by the los of the alliance)
	return self.COMMANDER_SEEN[team] ~= nil, self.LAB_SEEN[team] ~= nil
end

function EnemyAM:SightedShare() --the commanders and labs seen, over two for each enemy team alive: 0 to 1; 1 without teams
	local seen, teams = 0, 0
	for _, team in ipairs(self.ENEMY_LIST) do
		if not self.DEAD[team] then
			local commander, lab = self:Sighted(team)
			seen, teams = seen + (commander and 1 or 0) + (lab and 1 or 0), teams + 1
		end
	end
	return teams > 0 and seen / (2 * teams) or 1
end

--a building of the enemy seen, alive, whose footprint overlaps the one of half sides halfX, halfZ at x, z: its BUILDING,
--nil if none. Its facing is not known: its footprint is the square of its longer side. In the cell of x, z and the ones
--around it (a footprint is smaller than a cell)
function EnemyAM:BuildingOn(x, z, halfX, halfZ)
	local grid = self.ai.gridgm
	local i = grid:RawPosToIndex(x, z)
	if not i then
		return nil
	end
	local BUILDING = self:overlapIn(i, x, z, halfX, halfZ)
	for _, j in ipairs(grid.NEIGHBOURS[i]) do
		BUILDING = BUILDING or self:overlapIn(j, x, z, halfX, halfZ)
	end
	return BUILDING
end

function EnemyAM:overlapIn(i, x, z, halfX, halfZ) --the first building of the cell i that overlaps; nil if none
	local CELL = self.ENEMY_STATIC:GetMarked(i)
	if not CELL then
		return nil
	end
	for _, BUILDING in ipairs(CELL.BUILDINGS) do
		local UNIT, POS = BUILDING.UNIT, BUILDING.POS
		local half = math.max(UNIT.xsize or 0, UNIT.zsize or 0) * SQUARE / 2
		if math.abs(POS.x - x) < half + halfX and math.abs(POS.z - z) < half + halfZ then
			return BUILDING
		end
	end
	return nil
end

--the metal of the mobile enemies at the last turn that shoot, seen or a ghost, without the commanders, and of the dots of
--the radar that move (at DotWorth): the army of the enemy that is known
function EnemyAM:ArmyMetal()
	return self.armyMetal
end

--order 64: the highest level (1, 2, 3...) of the armed mobile enemies, not commanders, seen at the last turn (in the
--los or a ghost on the radar, alive): the enemy has units of level 2 or 3 in the field (CommanderTM:MayPush); 0 without one
function EnemyAM:ArmyLevel()
	return self.armyLevel
end

--order 124 (pandaro): an enemy of level 3 (as ArmyLevel counts them) was seen: true from the first one to the end of the
--match, also with that one dead or out of sight (CommanderTM:NextStep)
function EnemyAM:T3Seen()
	return self.t3Seen
end

function EnemyAM:AirMetal() --the same of the ones in the air: the threat of the air seen
	return self.airMetal
end

--order 63: the threat of the air, as the mobile antiair measures it (MilitaryTM:AAWant): the metal of the gunships
--of the enemy seen at the last turn, in the los or a ghost on the radar, alive. A gunship: a plane with a weapon that
--hits the ground (gunships, bombers and armed drones: D95-35; not fighters, scouts, builders, transports), read from
--the units
function EnemyAM:GunshipMetal()
	return self.gunshipMetal
end

--a plane with a weapon that hits the ground, not a fighter; a drone too, that fires at who is there (ControlAM.BalanceUnits)
function EnemyAM.Gunship(UNIT)
	return UNIT.mtype == "air" and UNIT.category ~= "fighter" and (UNIT.DPS and UNIT.DPS.G or 0) > 0
end

--the range on the ground of GONE, a unit of the memory, that may still be where it was last; 0 if it is out (that place
--was seen empty), not on the ground, or does not shoot there
function EnemyAM.GoneRange(GONE)
	return GONE.layer == "G" and not GONE.out and GONE.UNIT.RANGE.G or 0
end

--the metal of the enemies of the army in the memory (seen, out of the los and the radar, alive), and how many
function EnemyAM:PileMetal()
	return self.pileMetal, self.pileCount
end

--the metal of the whole army of the enemy known, the one out of sight too: the advantage of the boldness
--(ControlAM:Armies), the guess of a push (TacticTM:guessed)
function EnemyAM:KnownMetal()
	return self.armyMetal + self.pileMetal
end

--the army of an enemy team known, on average: ArmyMetal, with PileMetal if pile, over the enemy teams alive (DEAD).
--What a team of ours reads against its own army (ControlAM:ArmyRatio; TacticTM, banzai)
function EnemyAM:ArmyPerTeam(pile)
	local alive = 0
	for _, team in ipairs(self.ENEMY_LIST) do
		alive = alive + (self.DEAD[team] and 0 or 1)
	end
	return (self.armyMetal + (pile and self.pileMetal or 0)) / math.max(alive, 1)
end

--the metal of the mobile enemies of the list with a place, by layer, as parts of the whole in PARTS (layer -> part): a
--unit seen only on the radar at DotWorth; all on G without any
function EnemyAM:LayerParts(PARTS)
	local total = 0
	for _, layer in ipairs(LAYERS) do
		PARTS[layer] = 0
	end
	for _, ENEMY in ipairs(self.LIST) do
		local layer = ENEMY.layer
		if ENEMY.INDEX and PARTS[layer] and not ENEMY.unknownPlace then
			local metal = ENEMY.UNIT and ENEMY.UNIT.metalCost or self:DotWorth(ENEMY)
			PARTS[layer] = PARTS[layer] + metal
			total = total + metal
		end
	end
	for _, layer in ipairs(LAYERS) do
		PARTS[layer] = total > 0 and PARTS[layer] / total or layer == "G" and 1 or 0
	end
end

function EnemyAM:TowerRange() --the range on the ground of the towers seen, the average by their metal; 0 without one
	local metal, sum = 0, 0 ---@type number, number
	for _, BUILDING in pairs(self.STATICS) do
		local UNIT = BUILDING.UNIT
		if UNIT.category == "turret" and UNIT.RANGE.G > 0 then
			metal = metal + UNIT.metalCost
			sum = sum + UNIT.metalCost * UNIT.RANGE.G
		end
	end
	return metal > 0 and sum / metal or 0
end

-- what the military of the teams reads of the enemies (SGO 3, task 3.4): read here, once for the alliance

function EnemyAM:military()
	--the enemies in the los with their unit, where they were at sightFrame (InSight): id, x, z, UNIT; reused
	self.SIGHT, self.sightFrame, self.sightCount = {}, -1, 0 ---@type table[], integer, integer
	--the mobile antiair seen (Antiair): unit ID -> the frame it was last seen, its metal
	self.AA_SEEN, self.AA_METAL = {}, {} ---@type table<integer, integer?>, table<integer, number?>
	self.antiairFrame, self.antiair = -1, 0 ---@type integer, number
end

function EnemyAM:Where(unitID) --x, z of the unit now; nil if the engine does not give it
	local x, _, z = spGetUnitPosition(unitID)
	return x, z
end

--where an enemy is as far as we know: x, z, and true if it is only remembered (MEMORY); nil if it is dead, never seen, or
--its last place was seen empty
function EnemyAM:PlaceOf(unitID)
	local BUILDING, ENEMY, GONE = self.STATICS[unitID], self.ENEMIES[unitID], self.MEMORY[unitID]
	if BUILDING then
		return BUILDING.POS.x, BUILDING.POS.z, false
	elseif ENEMY and ENEMY.set == "hit" then
		return ENEMY.hitX, ENEMY.hitZ, false
	elseif ENEMY then
		local x, z = self:Where(unitID)
		return x, z, false
	elseif GONE and not GONE.out then
		return GONE.x, GONE.z, true
	end
	return nil
end

--where an enemy commander is as far as we know, as PlaceOf: x, z, and true if it is only remembered; nil if it was never
--seen, or its last place was seen empty. A dot of the radar of no known type may be one: nobody can tell
function EnemyAM:CommanderAt(unitID)
	local GONE, ENEMY = self.COMMANDERS_GONE[unitID], self.ENEMIES[unitID]
	if GONE and not GONE.out then
		return GONE.x, GONE.z, true
	elseif ENEMY and ENEMY.UNIT then
		return self:PlaceOf(unitID)
	end
	return nil
end

function EnemyAM:InLos(unitID) --a mobile enemy in our sight
	local ENEMY = self.ENEMIES[unitID]
	return ENEMY ~= nil and ENEMY.set == "los"
end

--ENEMY may be within reach of x, z now: by its place at the last turn (or when it was put, after it) and the road it
--can have made since (TURN_ROAD), with no call to the engine; true without a place, or if it hit us, whose place may be older. Where it is: Where
function EnemyAM:MayBeNear(ENEMY, x, z, reach)
	local enemyX, enemyZ = ENEMY.x, ENEMY.z
	if not enemyX or ENEMY.hitX then
		return true
	end
	reach = reach + TURN_ROAD
	return (enemyX - x) ^ 2 + (enemyZ - z) ^ 2 <= reach * reach
end

function EnemyAM:Alive(unitID) --neither dead nor dying
	return spGetUnitIsDead(unitID) == false
end

---@return number? health of an enemy in our sight at this frame, nil if it is not
function EnemyAM:Health(unitID)
	return spIsUnitInLos(unitID, self.ai.allyId) and (spGetUnitHealth(unitID)) or nil
end

function EnemyAM:UnderWay(unitID) --in our sight at this frame, and not finished; out of sight nobody can tell: false
	return spIsUnitInLos(unitID, self.ai.allyId) and (spGetUnitIsBeingBuilt(unitID)) or false
end

--the enemies in the los of the alliance with their unit, where they are at this frame, in SIGHT (id, x, z, UNIT; reused);
--how many. Once a frame for all the teams, again after a change of the sets (put, drop)
---@return integer
function EnemyAM:InSight()
	local frame = self.game:Frame()
	if self.sightFrame == frame then
		return self.sightCount
	end
	local SIGHT, count = self.SIGHT, 0
	for _, ENEMY in ipairs(self.LIST) do
		local UNIT = ENEMY.UNIT
		if ENEMY.set == "los" and UNIT then
			local x, _, z = spGetUnitPosition(ENEMY.id)
			if x then
				count = count + 1
				local SEEN = SIGHT[count] or {}
				SEEN.id, SEEN.x, SEEN.z, SEEN.UNIT = ENEMY.id, x, z, UNIT
				SIGHT[count] = SEEN
			end
		end
	end
	self.sightFrame, self.sightCount = frame, count
	return count
end

--the antiair of the enemy, in metal (T81, MilitaryTM:AirGo): its buildings that hit planes, seen and alive, and its
--mobile units of the ground that hit planes, seen, then remembered halving every AA_MEMORY_HALF out of sight until they
--die. Once a frame for all the teams, again after a change of the sets or of the buildings
---@return number
function EnemyAM:Antiair()
	local frame = self.game:Frame()
	if self.antiairFrame == frame then
		return self.antiair
	end
	local SEEN, METAL = self.AA_SEEN, self.AA_METAL
	local antiair = 0 ---@type number
	for _, BUILDING in pairs(self.STATICS) do
		if BUILDING.UNIT.RANGE.A > 0 then
			antiair = antiair + BUILDING.UNIT.metalCost
		end
	end
	for _, ENEMY in ipairs(self.LIST) do
		local UNIT = ENEMY.UNIT
		if UNIT and UNIT.mtype ~= "air" and not UNIT.isImmobile and UNIT.RANGE.A > 0 then
			SEEN[ENEMY.id], METAL[ENEMY.id] = frame, UNIT.metalCost
		end
	end
	for id, seen in pairs(SEEN) do
		if spGetUnitIsDead(id) ~= false then
			SEEN[id], METAL[id] = nil, nil
		else
			antiair = antiair + (METAL[id] or 0) * 0.5 ^ ((frame - seen) / AA_MEMORY_HALF)
		end
	end
	self.antiairFrame, self.antiair = frame, antiair
	return antiair
end

-- the memory (order 85)

local function resetMemory(CELL)
	CELL.IDS = CELL.IDS or {}
	Toolbox.ClearTail(CELL.IDS, 0)
end

function EnemyAM:memory()
	--unit ID -> GONE: id, team, UNIT, metal, INDEX (nil out of the map), x, z, layer and afloat of its last place; memory
	--true; out: its last place was seen empty (lookMemory); STRUCK: its last hit on our things (Struck)
	self.MEMORY = {} ---@type table<integer, table?>
	self.MEMORY_CELLS = self.ai.gridgm:NewLayer(resetMemory) --IDS: the units of the memory last seen in the cell
	self.pileCount, self.pileMetal = 0, 0 ---@type integer, number of the memory, as PileMetal gives them
	--order 142: the commanders seen, out of the los and of the radar: unit ID -> x, z of the last place, UNIT, out (as in
	--MEMORY). Apart: a commander is not of the army, nothing that reads the memory counts it
	self.COMMANDERS_GONE = {} ---@type table<integer, table?>
	--order 143, for Certainty, from the start of the game: the metal of the army that appeared, and the part of it that was in
	--the memory already; how many of a type not known till then (appearedNew), how many times one came back, and who
	self.appeared, self.reappeared = 0, 0 ---@type number, number
	self.appearedNew, self.returns, self.returnedUnits = 0, 0, 0 ---@type integer, integer, integer
	self.RETURNED = {} ---@type table<integer, boolean?> unit ID -> true, counted in returnedUnits
	--of the memory at the last turn: on the ground and not out (in the blobs of the ground), out (the black box)
	self.memoryGround, self.memoryOut = 0, 0 ---@type integer, integer
end

--the last place of an enemy: for one that hit us the place of its last hit, else where it is now, at the event that
--loses it (out of the los without radar, or out of the radar); where it was at the last turn if the engine does not say
function EnemyAM:lastPlace(ENEMY)
	if ENEMY.set == "hit" then
		return ENEMY.hitX, ENEMY.hitZ
	end
	local x, _, z = spGetUnitPosition(ENEMY.id)
	if x then
		return x, z
	end
	return ENEMY.x, ENEMY.z
end

--an armed mobile unit of a known type is put in a set (put), before it leaves the memory: it appeared, again if it was
--there (GONE); one that we have already with its type (ENEMY) goes from a set to another, nothing appears
function EnemyAM:appears(unitID, metal, GONE, ENEMY)
	if GONE then
		self.reappeared, self.returns = self.reappeared + metal, self.returns + 1
		if not self.RETURNED[unitID] then
			self.RETURNED[unitID], self.returnedUnits = true, self.returnedUnits + 1
		end
	elseif ENEMY and ENEMY.UNIT then
		return
	else
		self.appearedNew = self.appearedNew + 1
	end
	self.appeared = self.appeared + metal
end

--how much of their army we know (order 143, pandaro), 0 to 1, one for the alliance: of the metal of the army that
--appeared, the part known already. All new, 0: there is more of it that we never saw. 0 while nothing appeared
function EnemyAM:Certainty()
	return self.appeared > 0 and self.reappeared / self.appeared or 0
end

function EnemyAM:toMemory(ENEMY) --in the cell of its last place, and the cell is to be explored again
	local unitID, UNIT = ENEMY.id, ENEMY.UNIT
	if self.MEMORY[unitID] then
		return
	end
	local x, z = self:lastPlace(ENEMY)
	local i = x and self.ai.gridgm:RawPosToIndex(x, z)
	local GONE = { id = unitID, team = ENEMY.team, UNIT = UNIT, metal = UNIT.metalCost, INDEX = i, x = x, z = z }
	GONE.memory = true
	GONE.STRUCK = ENEMY.STRUCK
	self.MEMORY[unitID] = GONE
	self.pileCount, self.pileMetal = self.pileCount + 1, self.pileMetal + UNIT.metalCost
	if not i then
		return
	end
	GONE.layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	GONE.afloat = spGetGroundHeight(x, z) < 0
	local CELL = self.MEMORY_CELLS:Get(i)
	self.MEMORY_CELLS:Mark(i)
	CELL.IDS[#CELL.IDS + 1] = unitID
	self.ai.scoutedam:Unscout(i)
end

local function seenEmpty(x, z, allyId) --in our sight or on our radar now: true, else nil
	local y = spGetGroundHeight(x, z)
	return spIsPosInLos(x, y, z, allyId) or spIsPosInRadar(x, y, z, allyId) or nil
end

--order 85, the reviewer: a unit of the memory whose last place is in our sight or on our radar now is not there (there,
--it would be seen, and out of the memory): out, it stays in the memory and leaves the blobs (findMemory), until found again.
--Its last place, not the centre of its cell: one that left the los or hit us from out of it is often in a cell whose
--centre we see
function EnemyAM:lookMemory()
	local CELLS, MEMORY, allyId = self.MEMORY_CELLS, self.MEMORY, self.ai.allyId
	local ground, out = 0, 0
	for _, GONE in pairs(self.COMMANDERS_GONE) do
		GONE.out = GONE.out or seenEmpty(GONE.x, GONE.z, allyId)
	end
	for _, i in ipairs(CELLS.LIST) do
		local IDS = CELLS:Get(i).IDS
		for n = 1, #IDS do
			local GONE = MEMORY[IDS[n]]
			if GONE and not GONE.out then
				GONE.out = seenEmpty(GONE.x, GONE.z, allyId)
			end
			if GONE and GONE.out then
				out = out + 1
			elseif GONE and GONE.layer == "G" then
				ground = ground + 1
			end
		end
	end
	self.memoryGround, self.memoryOut = ground, out
end

function EnemyAM:unpile(unitID) --seen again, on the radar, hitting us, or dead: out of the memory if it is there
	self.COMMANDERS_GONE[unitID] = nil
	local GONE = self.MEMORY[unitID]
	if not GONE then
		return
	end
	self.MEMORY[unitID] = nil
	self.pileCount, self.pileMetal = self.pileCount - 1, self.pileMetal - GONE.metal
	local i = GONE.INDEX
	if not i then
		return
	end
	local IDS = self.MEMORY_CELLS:Get(i).IDS
	for n = 1, #IDS do
		if IDS[n] == unitID then
			table.remove(IDS, n)
			break
		end
	end
	if #IDS == 0 then
		self.MEMORY_CELLS:Unmark(i)
	end
end

function EnemyAM:UnitLeftLos(unitID)
	local ENEMY = self.ENEMIES[unitID]
	if not ENEMY then --a building, or not an enemy
		return
	end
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
	self.ONRADAR[unitID] = true
	local ENEMY = self.ENEMIES[unitID]
	local GONE = self.MEMORY[unitID] or self.COMMANDERS_GONE[unitID] --seen before: a ghost, of its type
	if ENEMY and ENEMY.set == "hit" then
		self:put(unitID, "ghost", ENEMY.UNIT)
	elseif not ENEMY and GONE then
		self:put(unitID, "ghost", GONE.UNIT, unitTeam)
	elseif not ENEMY and not self.STATICS[unitID] then
		self:put(unitID, "radar", nil, unitTeam)
		self:intruder(unitID, nil)
	end
end

function EnemyAM:UnitLeftRadar(unitID)
	self.ONRADAR[unitID] = nil
	local ENEMY = self.ENEMIES[unitID]
	if ENEMY and ENEMY.set ~= "los" then
		self:drop(unitID, true)
	end
end

function EnemyAM:UnitCreated(unit, unitDefId, teamId) --of any team, seen or not
	if self.PLAYERS[teamId] then
		self:unitArrived(unit:ID())
		self:commanderBorn(unit:ID(), unitDefId, teamId)
	end
end

function EnemyAM:UnitDead(unit) --dead or of another team, seen or not; one that changes team enters the los again after this
	local unitID = unit:ID()
	self:forgetGiven(unitID)
	self.ONRADAR[unitID] = nil
	self.MOVED[unitID] = nil
	self:drop(unitID)
	self:unpile(unitID)
	self:removeStatic(unitID)
	self:unitGone(unitID)
	self:commanderDies(unitID)
	for _, INTRUDED in pairs(self.INTRUDED) do
		INTRUDED[unitID] = nil
	end
end

-- the intruders

--an enemy seen (UNIT nil: a dot of the radar) is an intruder of a team of SGO of ours the first time it is seen, or
--found at a look, in the base or the territory of that team or near one of its builders (ControlAM:WhereFor), once for the unit
--and the team: the black box has its line intruder (and response, BBResponse); nothing without the black box. Not the
--planes and the objects: the answer is the one of the army on the ground
function EnemyAM:intruder(unitID, UNIT)
	if not DebugGM.BLACKBOX or UNIT and (UNIT.mtype == "air" or UNIT.category == "object") then
		return
	end
	local x, _, z = spGetUnitPosition(unitID)
	if not x then
		return
	end
	local frame = self.game:Frame()
	for _, AI in ipairs(self.ai.AIs or {}) do
		local INTRUDED = self.INTRUDED[AI.id]
		if not INTRUDED then
			INTRUDED = {}
			self.INTRUDED[AI.id] = INTRUDED
		end
		if INTRUDED[unitID] == nil then
			local where = self.ai.controlam:WhereFor(AI.id, x, z, true)
			if where then
				INTRUDED[unitID] = frame
				local text = string.format(
					"unit=%d def=%s x=%d z=%d where=%s",
					unitID,
					UNIT and UNIT.name or "radar",
					x,
					z,
					where
				)
				DebugGM.BB(frame, AI.id, "intruder", text)
			end
		end
	end
end

function EnemyAM:scanIntruders() --every INTRUDER_FRAMES, the mobile enemies in the los or on the radar (black box)
	local frame = self.game:Frame()
	if not DebugGM.BLACKBOX or frame < self.intruderScan then
		return
	end
	self.intruderScan = frame + INTRUDER_FRAMES
	for _, ENEMY in ipairs(self.LIST) do
		self:intruder(ENEMY.id, ENEMY.UNIT)
	end
end

--a team of ours hit an enemy (DamageAM): to every team of SGO of ours whose intruder it is, the line response, once,
--with the frames since its line intruder
function EnemyAM:BBResponse(unitID, UNIT)
	local frame = self.game:Frame()
	for team, INTRUDED in pairs(self.INTRUDED) do
		local since = INTRUDED[unitID]
		if since then
			INTRUDED[unitID] = false
			local text = string.format("unit=%d def=%s frames=%d by=damage", unitID, UNIT.name, frame - since)
			DebugGM.BB(frame, team, "response", text)
		end
	end
end

function EnemyAM:UnitBuilt(unit, unitDefId, teamId) --a unit followed that finishes in the los
	local unitID = unit:ID()
	if self.ENEMY_TEAMS[teamId] and self.TRACKED[unitID] and spIsUnitInLos(unitID, self.ai.allyId) then
		self:unitFinished(unitID)
	end
end

-- ENEMY_STATIC

local function resetStatic(CELL)
	CELL.BUILDINGS = CELL.BUILDINGS or {}
	Toolbox.ClearTail(CELL.BUILDINGS, 0)
	CELL.metal = 0
end

function EnemyAM:static() --the buildings seen, until they die: only the events change it
	self.STATICS = {} ---@type table<integer, table?> unit ID -> BUILDING
	self.staticVersion = 0 ---@type integer another number when ENEMY_STATIC or UNKNOWN_STATIC changes
	self.towerChanges = 0 ---@type integer the armed buildings that came to STATICS or left it so far (towerChanged)
	self.ENEMY_STATIC = self.ai.gridgm:NewLayer(resetStatic)
end

function EnemyAM:towerChanged(UNIT)
	if (UNIT.maxRange or 0) > 0 then
		self.towerChanges = self.towerChanges + 1
	end
end

function EnemyAM:addStatic(unitID, UNIT, team) --once
	if self.STATICS[unitID] then
		return
	end
	self.antiairFrame = -1 --Antiair is read again
	local x, y, z = spGetUnitPosition(unitID)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return
	end
	local BUILDING = { id = unitID, UNIT = UNIT, INDEX = i, POS = { x = x, y = y, z = z }, team = team }
	BUILDING.layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	self.STATICS[unitID] = BUILDING
	self:towerChanged(UNIT)
	self:countBuilding(team, UNIT, 1)
	self:toBase(team, unitID, UNIT, x, z)
	local CELL = self.ENEMY_STATIC:Get(i)
	self.ENEMY_STATIC:Mark(i)
	CELL.BUILDINGS[#CELL.BUILDINGS + 1] = BUILDING
	CELL.metal = CELL.metal + UNIT.metalCost
	self:staticChanged()
	self:AddStaticThreat(BUILDING)
end

function EnemyAM:removeStatic(unitID)
	local BUILDING = self.STATICS[unitID]
	if not BUILDING then
		return
	end
	self.antiairFrame = -1 --Antiair is read again
	self.STATICS[unitID] = nil
	self:towerChanged(BUILDING.UNIT)
	self:countBuilding(BUILDING.team, BUILDING.UNIT, -1)
	self:offBase(BUILDING.team, unitID)
	self:staticChanged()
	self:RemoveStaticThreat(BUILDING)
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
	CELL.metal = CELL.metal - BUILDING.UNIT.metalCost
end

local MAX_VERSION = Toolbox.MAX_VERSION

function EnemyAM:staticChanged()
	self.staticVersion = self.staticVersion % MAX_VERSION + 1
end

-- UNKNOWN_STATIC: the dots of the radar that never moved. What moves once is mobile until it dies, even if the radar loses it

function EnemyAM:unknownStatic()
	self.UNKNOWN_STATIC = {} ---@type table[] the data of ENEMIES, in LIST too: INDEX, the cell
	self.MOVED = {} ---@type table<integer, boolean?> unit ID -> true, seen moving on radar or seen in los to be mobile
end

function EnemyAM:isUnknownStatic(ENEMY) --a dot of the radar; one in the air is mobile, even if it stays still
	if not self.MOVED[ENEMY.id] then
		local _, _, _, speed = spGetUnitVelocity(ENEMY.id)
		self.MOVED[ENEMY.id] = ENEMY.layer == "A" or speed > STILL or nil
	end
	return not self.MOVED[ENEMY.id]
end

function EnemyAM:countUnknownStatic(ENEMY, i) --it is in the cell i
	local LIST = self.UNKNOWN_STATIC
	if not ENEMY.unknownPlace then
		ENEMY.unknownPlace = #LIST + 1
		LIST[ENEMY.unknownPlace] = ENEMY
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

-- the dots of the radar: what they are worth

local function levelOf(UNIT) --1, 2, 3... as Players.Facts, without its bounds
	return math.floor(UNIT.techLevel or 1)
end

function EnemyAM:dots()
	--enemy team -> its armed mobile units known at the last turn (lookKnown), without the commanders, their metal and the
	--sum of their longest ranges
	self.KNOWN_COUNT, self.KNOWN_METAL = {}, {} ---@type table<integer, integer>, table<integer, number>
	self.KNOWN_RANGE = {} ---@type table<integer, number>
	--enemy team -> its buildings seen and alive (countBuilding): how many, how many of them are guns (isGun), the metal and
	--the sum of the ranges of the guns
	self.BUILT = {} ---@type table<integer, table?>
	self.lightMetal, self.lightRange = nil, nil ---@type number?, number? of the light tower (lightTower)
	self.dotCount, self.dotMetal = 0, 0 ---@type integer, number the dots that moved at the last turn, and their metal
	self.nextEnemyLine = Toolbox.MINUTE ---@type number the frame of the next lines enemy, one for every team of SGO
end

function EnemyAM:addArmed(ENEMY) --one of LIST or of MEMORY, if it is of a known type and of the army
	local UNIT, team = ENEMY.UNIT, ENEMY.team
	if UNIT and isArmy(UNIT) then
		self.KNOWN_COUNT[team] = self.KNOWN_COUNT[team] + 1
		self.KNOWN_METAL[team] = self.KNOWN_METAL[team] + UNIT.metalCost
		self.KNOWN_RANGE[team] = self.KNOWN_RANGE[team] + UNIT.maxRange
	end
end

--the armed mobile units of every enemy team alive and known: in sight, a ghost, that hit us, or in the memory, the ones
--seen empty too
function EnemyAM:lookKnown()
	for _, team in ipairs(self.ENEMY_LIST) do
		self.KNOWN_COUNT[team], self.KNOWN_METAL[team], self.KNOWN_RANGE[team] = 0, 0, 0
	end
	for _, ENEMY in ipairs(self.LIST) do
		self:addArmed(ENEMY)
	end
	for _, GONE in pairs(self.MEMORY) do
		self:addArmed(GONE)
	end
end

local function isGun(UNIT) --a building that fires at the ground, not one that reaches everywhere (as ControlAM.InBalance)
	return UNIT.category == "turret" and (UNIT.RANGE.G or 0) > 0
end

function EnemyAM:countBuilding(team, UNIT, sign) --a building of the team comes to STATICS (sign 1) or leaves it (-1)
	local SUM = self.BUILT[team] or { count = 0, guns = 0, metal = 0, range = 0 }
	self.BUILT[team] = SUM
	SUM.count = SUM.count + sign
	if isGun(UNIT) then
		SUM.guns = SUM.guns + sign
		SUM.metal, SUM.range = SUM.metal + sign * UNIT.metalCost, SUM.range + sign * UNIT.RANGE.G
	end
end

--the metal and the range of a light tower: of the ones of the factions (FactionLists) the one of the shortest range
function EnemyAM:lightTower()
	if not self.lightRange then
		for _, FACTION in pairs(FactionLists) do
			local UNIT = self.ai.armygm.UNITS[FACTION.llt] ---@type table?
			if UNIT and UNIT.RANGE.G < (self.lightRange or math.huge) then
				self.lightMetal, self.lightRange = UNIT.metalCost, UNIT.RANGE.G
			end
		end
	end
	return self.lightMetal or DOT_METAL, self.lightRange or DOT_RANGE
end

--what a dot of the radar (ENEMY without UNIT) is worth: its metal and its range, the averages of what we know of its team
--that is alive (order 143, pandaro), on two lists.
--One that moved: the armed mobile units (lookKnown); DOT_METAL and DOT_RANGE while there is none.
--One that never moved (unknownPlace): the buildings seen (countBuilding). Who does not fire has metal 0 there: one fusion
--seen must not make every dot strong. The range is of the guns alone, 0 with none. A light tower while no building is seen
function EnemyAM:DotWorth(ENEMY)
	local team = ENEMY.team
	if ENEMY.unknownPlace then
		local SUM = self.BUILT[team]
		if not SUM or SUM.count == 0 then
			return self:lightTower()
		end
		return SUM.metal / SUM.count, SUM.guns > 0 and SUM.range / SUM.guns or 0
	end
	local count, metal = self.KNOWN_COUNT[team], self.KNOWN_METAL[team] or 0
	if metal == 0 then
		return DOT_METAL, DOT_RANGE
	end
	return metal / count, self.KNOWN_RANGE[team] / count
end

--the black box: a dot that never moved has its type for the first time, seen (by=los) or by its hit on us (by=hit), what
--it was worth till now against what it is: "[SGO bb] <frame> <team> dotseen unit=812 def=armllt cat=turret by=los metal=30
--range=430 truemetal=85 truerange=430 fires=yes buildings=3 guns=1" (the last two: the list of that average). One line
--for the alliance, of its first team of SGO
function EnemyAM:dotSeen(unitID, UNIT, by)
	local ENEMY, AI = self.ENEMIES[unitID], self.ai.AIs and self.ai.AIs[1]
	if not DebugGM.BLACKBOX or not AI or not ENEMY or not ENEMY.unknownPlace then
		return
	end
	local metal, range = self:DotWorth(ENEMY)
	local SUM = self.BUILT[ENEMY.team]
	local text =
		"unit=%d def=%s cat=%s by=%s metal=%.0f range=%.0f truemetal=%d truerange=%d fires=%s buildings=%d guns=%d"
	text = string.format(
		text,
		unitID,
		UNIT.name,
		UNIT.category,
		by,
		metal,
		range,
		UNIT.metalCost,
		UNIT.RANGE.G or 0,
		isGun(UNIT) and "yes" or "no",
		SUM and SUM.count or 0,
		SUM and SUM.guns or 0
	)
	DebugGM.BB(self.game:Frame(), AI.id, "dotseen", text)
end

--every minute, for every team of SGO of the alliance, the line enemy of the black box: the dots that moved and their
--metal, the metal of the army seen or a ghost (known), ArmyMetal, the memory and its metal;
--order 85: of the memory, the units in the blobs of the ground (memory_ground) and the ones seen empty (out)
function EnemyAM:enemyLine()
	if not DebugGM.BLACKBOX then
		return
	end
	local frame = self.game:Frame()
	if frame < self.nextEnemyLine then
		return
	end
	self.nextEnemyLine = frame - frame % Toolbox.MINUTE + Toolbox.MINUTE
	local text = string.format(
		"dots=%d dot_metal=%.0f known=%.0f army=%.0f pile=%d pile_metal=%.0f memory_ground=%d memory_out=%d",
		self.dotCount,
		self.dotMetal,
		self.armyMetal - self.dotMetal,
		self.armyMetal,
		self.pileCount,
		self.pileMetal,
		self.memoryGround,
		self.memoryOut
	)
	for _, AI in ipairs(self.ai.AIs or {}) do
		DebugGM.BB(frame, AI.id, "enemy", text)
	end
end

-- the mobile enemies

local function resetMobile(CELL) --CELL[kind][layer], in metal
	for _, kind in ipairs(KINDS) do
		CELL[kind] = CELL[kind] or {}
		for _, layer in ipairs(LAYERS) do
			CELL[kind][layer] = 0
		end
	end
end

function EnemyAM:mobile()
	self.ENEMY_MOBILE = self.ai.gridgm:NewLayer(resetMobile) --their metal by cell, only for the drawing (mobileMetal)
	self.MOBILE_CELLS = self.ai.gridgm:NewLayer() --the cells with mobile enemies, no data
end

function EnemyAM:countMobiles() --where they are, and their sums, again from the sets
	self.MOBILE_CELLS:Clear()
	self:lookKnown() --before the dots are counted
	self.armyMetal, self.airMetal, self.gunshipMetal = 0, 0, 0
	self.armyLevel = 0
	self.dotCount, self.dotMetal = 0, 0
	local LIST = self.LIST
	for n = #LIST, 1, -1 do --backward: drop moves the last one
		LIST[n].army = 0
		self:countMobile(LIST[n])
	end
end

function EnemyAM:mobileMetal() --ENEMY_MOBILE again, for the drawing: every enemy in its cell, in one kind and one layer
	local MOBILE = self.ENEMY_MOBILE
	MOBILE:Clear()
	for _, ENEMY in ipairs(self.LIST) do
		local UNIT, i = ENEMY.UNIT, ENEMY.INDEX
		if i and ENEMY.layer and not ENEMY.unknownPlace then
			local kind = not UNIT and "UNKNOWN" or UNIT.maxRange > 0 and "ARMED" or "UNARMED"
			local METAL = MOBILE:Get(i)[kind]
			METAL[ENEMY.layer] = METAL[ENEMY.layer] + (UNIT and UNIT.metalCost or (self:DotWorth(ENEMY)))
			MOBILE:Mark(i)
		end
	end
end

function EnemyAM:countMobile(ENEMY) --the cell and the layer of an enemy
	local UNIT = ENEMY.UNIT
	if UNIT and UNIT.category == "object" then
		ENEMY.INDEX = nil
		return
	end
	local x, y, z ---@type number?, number?, number?
	if ENEMY.set == "hit" then
		if not ENEMY.hitNew then
			self:drop(ENEMY.id, true)
			return
		end
		ENEMY.hitNew = false
		x, z = ENEMY.hitX, ENEMY.hitZ
	else
		x, y, z = spGetUnitPosition(ENEMY.id)
	end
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
		self:countUnknown(ENEMY, i, x, y, z)
	end
	ENEMY.INDEX, ENEMY.x, ENEMY.z = i, x, z --where it was at this turn: no INDEX out of the map
end

function EnemyAM:countKnown(ENEMY, i) --seen in los, or a ghost
	local UNIT = ENEMY.UNIT
	ENEMY.layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	if EnemyAM.Gunship(UNIT) then
		self.gunshipMetal = self.gunshipMetal + UNIT.metalCost
	end
	if UNIT.maxRange > 0 and UNIT.category ~= "commander" then
		self:countArmy(ENEMY, UNIT.metalCost)
		self.armyLevel = math.max(self.armyLevel, levelOf(UNIT))
		self.t3Seen = self.t3Seen or self.armyLevel >= 3
	end
	self.MOBILE_CELLS:Mark(i)
end

function EnemyAM:countUnknown(ENEMY, i, x, y, z) --a dot of the radar
	ENEMY.layer = self:unknownLayer(x, y, z)
	ENEMY.afloat = spGetGroundHeight(x, z) < 0 --on the water, or under it
	if self:isUnknownStatic(ENEMY) then
		self:countUnknownStatic(ENEMY, i)
		return
	end
	self:dropUnknownStatic(ENEMY)
	local metal = self:DotWorth(ENEMY)
	self.MOBILE_CELLS:Mark(i)
	self:countArmy(ENEMY, metal)
	self.dotCount, self.dotMetal = self.dotCount + 1, self.dotMetal + metal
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

-- the players (Players): what the enemies showed, and their events

function EnemyAM:players()
	self:initPlayers(self.ENEMY_LIST)
	for teamId, CARD in pairs(self.PLAYERS) do
		local _, _, _, _, side = Spring.GetTeamInfo(teamId, false)
		CARD.side = side and string.sub(string.lower(side), 1, 3) or nil --armada, cortex, legion
	end
	--zone of ZonesGM -> { zone, metal, x, z of the middle by the metal, told: the metal at its last event }
	self.ZONE_ECO = {} ---@type table<integer, table?>
	self:deductions()
end

--unit def ID -> the LAB of the factories that make it, false if they are of more than one kind or level: a unit seen
--says that such a lab is there. From the buildOptions of every factory of ArmyGM (BUILDS)
function EnemyAM:deductions()
	self.DEDUCED = {} ---@type table<integer, table|false>
	local UNITS = self.ai.armygm.UNITS
	for defId, UNIT in pairs(self.ai.armygm.DEFS) do
		local FACTS = UNIT.isFactory and self:factsOf(defId)
		local LAB = FACTS and FACTS.LAB
		for _, name in ipairs(LAB and UNIT.BUILDS or {}) do
			local BUILT = UNITS[name]
			if BUILT and not BUILT.isImmobile then
				local OTHER = self.DEDUCED[BUILT.defId]
				self.DEDUCED[BUILT.defId] = (OTHER == nil or OTHER and OTHER.key == LAB.key) and LAB or false
			end
		end
	end
end

function EnemyAM:seePlayer(unitID, team, defId, UNIT) --in the los
	local CARD, FACTS = self.PLAYERS[team], self:factsOf(defId) ---@type PlayerCard?, PlayerFacts|false
	if not CARD or not FACTS then
		return
	end
	local x, _, z = spGetUnitPosition(unitID)
	local DEDUCED = self:madeByLab(unitID) and self.DEDUCED[defId] or nil --a type seen first not from a lab: again
	if not CARD.DEFS[defId] or (DEDUCED and not CARD.LABS[DEDUCED.key]) then
		self:seeDef(CARD, defId, FACTS, DEDUCED, x, z)
	end
	local built = not spGetUnitIsBeingBuilt(unitID)
	if not FACTS.tracked then
		return
	elseif not self.TRACKED[unitID] then
		self:unitStarted(unitID, CARD, UNIT, FACTS, "seen", built, x, z)
	elseif built then
		self:unitFinished(unitID)
	end
end

--a unit of ours hit by an enemy (DamageAM): one neither in the los nor on the radar is an enemy, and a dot of the radar
--has its type (HitAt). Of the first, once for every type of unit of a team, the event unknownHit: its type says its
--level; hit, x, z: the team of the unit hit and where it is
function EnemyAM:UnknownHit(attackerID, team, defId, hit, x, z)
	local CARD = self.PLAYERS[team] ---@type PlayerCard?
	if not CARD or not defId then
		return
	end
	local UNIT = self.ai.armygm.DEFS[defId] ---@type table?
	local ENEMY = self.ENEMIES[attackerID]
	local unseen = not (ENEMY and ENEMY.set ~= "hit" or self.STATICS[attackerID] or self.ONRADAR[attackerID])
	if UNIT and (unseen or ENEMY and ENEMY.set == "radar") then
		self:HitAt(attackerID, team, UNIT, hit)
	end
	if CARD.HITS[defId] or not unseen then
		return
	end
	CARD.HITS[defId] = true
	local FACTS = self:factsOf(defId)
	local name = UNIT and UNIT.name or "?"
	self:AddEvent(team, "unknownHit", { name = name, level = FACTS and FACTS.level or 0, hit = hit, x = x, z = z })
	local DEDUCED = self:madeByLab(attackerID) and self.DEDUCED[defId] or nil
	if FACTS and (not CARD.DEFS[defId] or (DEDUCED and not CARD.LABS[DEDUCED.key])) then
		self:seeDef(CARD, defId, FACTS, DEDUCED, x, z)
	end
end

--a building or a builder of ours, the commander too, of team hit by the enemy attackerID (DamageAM, after UnknownHit):
--STRUCK, the place it hit from. It is one that hits our things (HitsOurs) while it stays within a cell of that place;
--who goes away is one no more (makeMobiles), until it hits again. frame, team: of its first hit, for the black box
function EnemyAM:Struck(attackerID, team)
	local ENEMY = self.ENEMIES[attackerID]
	local x, _, z = spGetUnitPosition(attackerID)
	if not ENEMY or not x then
		return
	end
	local STRUCK = ENEMY.STRUCK
	if not STRUCK then
		STRUCK = { frame = self.game:Frame(), team = team }
		ENEMY.STRUCK = STRUCK
		self:struckLine(ENEMY, "start")
	end
	STRUCK.x, STRUCK.z = x, z
end

function EnemyAM:stillThere(ENEMY) --within a cell of the place of its last hit on our things
	local STRUCK, cell = ENEMY.STRUCK, self.ai.gridgm.gridSize
	return Toolbox.DistanceSquared(ENEMY.x, ENEMY.z, STRUCK.x, STRUCK.z) <= cell * cell
end

--the black box, for the team hit first: an enemy begins to hit our things, or went away, frames after
function EnemyAM:struckLine(ENEMY, event)
	local STRUCK = ENEMY.STRUCK
	if not DebugGM.BLACKBOX or not DebugGM.TeamAI(self.ai, STRUCK.team) then
		return
	end
	local frame, UNIT = self.game:Frame(), ENEMY.UNIT --no UNIT: a dot of the radar
	local text = string.format("event=%s unit=%d def=%s", event, ENEMY.id, UNIT and UNIT.name or "?")
	if event == "end" then
		text = string.format("%s frames=%d", text, frame - STRUCK.frame)
	end
	DebugGM.BB(frame, STRUCK.team, "struck", text)
end

--one of the blob hit a building or a builder of ours, and is still there: the units called on it stay beyond the line
--(TacticTM:MayCallOut)
function EnemyAM:HitsOurs(BLOB)
	return BLOB.struck
end

--an enemy that hit us out of the los and the radar, of team and type UNIT: one with the same ID, where it is now. A
--building is a building seen (addStatic), until it dies; a mobile unit is in the set hit, in that place, as
--long as it hits again (hitNew): at the first turn without a hit it goes in the memory (countMobile). It moves to the
--place of a later hit. Once it is in the los or on the radar it is the same enemy. A dot of the radar that hits us is a
--ghost of its type, or a building seen. The black box has the line hitenemy of the team hit (hit) for an enemy not
--known, not even in the memory. A dead one is not put anywhere: its explosion and its last shots hit us after its
--UnitDead, and nothing would take it away again
function EnemyAM:HitAt(attackerID, team, UNIT, hit)
	local x, _, z = spGetUnitPosition(attackerID)
	if not x or UNIT.category == "object" or not self:Alive(attackerID) then
		return
	end
	local ENEMY = self.ENEMIES[attackerID]
	local new = not ENEMY and not self.STATICS[attackerID] and not self.MEMORY[attackerID] --before put, that empties it
	self:dotSeen(attackerID, UNIT, "hit")
	if UNIT.isImmobile then
		self:drop(attackerID) --a dot
		self:addStatic(attackerID, UNIT, team)
	elseif ENEMY and ENEMY.set == "radar" then
		self.MOVED[attackerID] = true
		self:put(attackerID, "ghost", UNIT)
	else
		if not ENEMY then
			self.MOVED[attackerID] = true
			self:put(attackerID, "hit", UNIT, team)
			ENEMY = self.ENEMIES[attackerID] --[[@as table]]
		end
		ENEMY.hitX, ENEMY.hitZ, ENEMY.hitNew = x, z, true
	end
	if new and DebugGM.BLACKBOX and DebugGM.TeamAI(self.ai, hit) then
		local text = string.format("unit=%d def=%s x=%d z=%d", attackerID, UNIT.name, x, z)
		DebugGM.BB(self.game:Frame(), hit, "hitenemy", text)
	end
end

function EnemyAM:started(TRACK)
	if TRACK.FACTS.ecoBuilding then
		self:addEco(TRACK, TRACK.UNIT.metalCost)
	end
end

function EnemyAM:gone(TRACK)
	if TRACK.FACTS.ecoBuilding then
		self:addEco(TRACK, -TRACK.UNIT.metalCost)
	end
end

function EnemyAM:zoneOf(x, z) --of ZonesGM, of its cell on an obstacle; 0 if none
	local zonesgm = self.ai.zonesgm
	if not zonesgm or not x then
		return 0
	end
	local zone = zonesgm:ZoneAt(x, z)
	if zone == 0 then
		local i = self.ai.gridgm:RawPosToIndex(x, z)
		zone = i and zonesgm:CellZone(i) or 0
	end
	return zone
end

--to the zone of the building: an event for a new concentration or one grown, after the list of them is made again
function EnemyAM:addEco(TRACK, metal)
	TRACK.zone = TRACK.zone or self:zoneOf(TRACK.x, TRACK.z)
	if TRACK.zone == 0 then
		return
	end
	local ECO = self.ZONE_ECO[TRACK.zone]
		or { zone = TRACK.zone, metal = 0, x = 0, z = 0, told = 0, sumX = 0, sumZ = 0 }
	self.ZONE_ECO[TRACK.zone] = ECO
	ECO.metal = math.max(0, ECO.metal + metal)
	ECO.sumX, ECO.sumZ = ECO.sumX + metal * TRACK.x, ECO.sumZ + metal * TRACK.z
	if ECO.metal > 0 then
		ECO.x, ECO.z = ECO.sumX / ECO.metal, ECO.sumZ / ECO.metal
	else
		ECO.sumX, ECO.sumZ = 0, 0
	end
	if ECO.metal < ECO_CLUSTER_METAL then
		ECO.told = 0
	elseif ECO.told == 0 or ECO.metal >= ECO.told * ECO_CLUSTER_GROWTH then
		local state = ECO.told == 0 and "new" or "grown"
		ECO.told = ECO.metal
		self:AddEvent(
			TRACK.team,
			"ecoCluster",
			{ zone = ECO.zone, metal = ECO.metal, x = ECO.x, z = ECO.z, state = state }
		)
	end
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function EnemyAM:DrawDebug() --the layers that are on, each switched apart (/luarules sgodebug enemyam <layer> on|off)
	if not DebugGM.Clear(self) then
		return
	end
	if self.DRAW_LAYERS.enemies then
		self:drawEnemies()
	end
	if self.DRAW_LAYERS.blobs then
		self:drawBlobs()
	end
	if self.DRAW_LAYERS.threat then
		self:drawThreat()
	end
end

function EnemyAM:drawEnemies() --the buildings seen, and the mobile enemies by cell
	for _, i in ipairs(self.ENEMY_STATIC.LIST) do
		local CELL = self.ENEMY_STATIC:Get(i)
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.purpleGlass, "static " .. CELL.metal, CHANNEL)
	end
	for _, ENEMY in ipairs(self.UNKNOWN_STATIC) do
		self.ai.gridgm:DrawCell(self.map, ENEMY.INDEX, COLOURS.whiteGlass, "unknown static", CHANNEL)
	end
	self:mobileMetal()
	for _, i in ipairs(self.ENEMY_MOBILE.LIST) do
		local CELL, label = self.ENEMY_MOBILE:Get(i), ""
		for _, kind in ipairs(KINDS) do
			local METAL = CELL[kind]
			label = label .. string.format("%s G%d A%d S%d ", string.lower(kind), METAL.G, METAL.A, METAL.S)
		end
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.redGlass, label, CHANNEL)
	end
end

shard_include("enemy_threat")
shard_include("enemy_blobs")
