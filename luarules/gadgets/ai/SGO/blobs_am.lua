shard_include("toolbox")
shard_include("debug_gm")
shard_include("schedule")

BlobsAM = class(Module) --the enemies in lumps: the mobile ones by layer, and all that is immobile in one kind

local LAYERS = Toolbox.LAYERS ---@type string[]
local THREAT_LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
local STATIC = "STATIC" --the kind of the immobile ones: the others are the layers
--the ground, where the squads fight, is made again at every turn (SGO 3, task 6: made once a round, its blobs were up
--to 11 s old in a game of 8 SGO, and the estimate of a fight fell when they were made again, in 55 engagements out of
--61 that fell); the other layers a kind a step, a step every Schedule.STEP frames, and then steps without them: slower
--than THREAT_MOBILE, that has a round of 4 steps
local GROUND = "G"
local OTHER_LAYERS = { "A", "S" } ---@type string[]
local ROUND = 6 --@tune 3 12
local FRAMES = 30 --a second
local CHANNEL = DebugGM.CHANNELS.blobsam ---@type integer of the drawings

function BlobsAM:Name()
	return "BlobsAM"
end

function BlobsAM:internalName()
	return "blobsam"
end

function BlobsAM:Scope()
	return "ally"
end

function BlobsAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self:EchoDebug("BlobsAM START")
	self:kinds()
	self:resetBlobs()
	self.turn = 0 ---@type integer the place in the round of the last step
	self.stepFrame = nil ---@type integer? the frame the steps reached (Schedule.Steps)
	self.staticVersion = 0 ---@type integer the one of EnemyAM that the immobile blobs were made from
	self.ENEMY_BASE = nil ---@type table? x, z and metal: the centre of all the immobile blobs. CAUTION: to judge in game, it can mislead
	self.BASE = {} --the table of ENEMY_BASE
	self:EchoDebug("BlobsAM STOP")
end

function BlobsAM:Update() --what changes at every turn, then the steps owed since the last one
	self:look()
	for _ = 1, Schedule.Steps(self, "stepFrame", self.game:Frame()) do
		self:step()
	end
end

function BlobsAM:look() --the immobile ones when they changed, and the ground
	local version = self.ai.enemyam.staticVersion
	if version ~= self.staticVersion then --only when they changed
		self.staticVersion = version
		self:makeStatics()
	end
	self:makeMobiles(GROUND)
end

function BlobsAM:step() --a kind of the other layers, or the drawings, or nothing
	self.turn = self.turn % ROUND + 1
	local layer = OTHER_LAYERS[self.turn]
	if layer then
		self:makeMobiles(layer)
	elseif self.turn == #OTHER_LAYERS + 1 then
		self:DrawDebug()
	end
end

-- what the others ask

--the blobs of a kind (G, A, S or STATIC), the one with more cells first. CAUTION: the list and its blobs are used again:
--keep the id, not the blob
function BlobsAM:Blobs(kind)
	return self.KINDS[kind].BLOBS
end

function BlobsAM:BuiltFrame(kind) --when the blobs of a kind were made
	return self.KINDS[kind].frame
end

function BlobsAM:BlobAt(kind, i) --the blob of the kind that holds the cell i, nil if none
	return self.KINDS[kind].OWNER[i]
end

function BlobsAM:BlobByID(id) --nil if it is gone
	return self.BY_ID[id]
end

--how much of the blob can be within radius of x, z in seconds, from where its members were when it was made: the
--share of the metal of its armed units seen, each at the speed of its type, and the share of the metal of its dots of
--the radar, at dotSpeed (elmos a second); 0 where it has none
---@return number armed, number dots
function BlobsAM:Reach(BLOB, x, z, radius, seconds, dotSpeed)
	local dx, dz = BLOB.POS.x - x, BLOB.POS.z - z
	local far = radius + BLOB.spread + seconds * math.max(BLOB.fastest, dotSpeed)
	if dx * dx + dz * dz > far * far then
		return 0, 0
	end
	local MEMBERS = BLOB.MEMBERS
	local X, Z, SPEED, METAL, ARMED, DOT =
		MEMBERS.X, MEMBERS.Z, MEMBERS.SPEED, MEMBERS.METAL, MEMBERS.ARMED, MEMBERS.DOT
	local armed, dots = 0, 0
	for n = 1, MEMBERS.count do
		local dot = DOT[n]
		if dot or ARMED[n] then
			local reach = radius + (dot and dotSpeed or SPEED[n]) * seconds
			dx, dz = X[n] - x, Z[n] - z
			if dx * dx + dz * dz <= reach * reach then
				if dot then
					dots = dots + METAL[n]
				else
					armed = armed + METAL[n]
				end
			end
		end
	end
	local KNOWN, GUESS = BLOB.KNOWN, BLOB.GUESS
	return KNOWN.armed > 0 and armed / KNOWN.armed or 0, GUESS.metal > 0 and dots / GUESS.metal or 0
end

-- kinds

function BlobsAM:kinds()
	self.KINDS = {} ---@type table<string, table> layer or STATIC -> the blobs and what makes them
	for _, layer in ipairs(LAYERS) do
		self.KINDS[layer] = self:newKind(layer, self.ai.gridgm.NEAR)
	end
	self.KINDS[STATIC] = self:newKind(STATIC, self.ai.gridgm.NEIGHBOURS)
end

function BlobsAM:newKind(name, NEIGHBOURS)
	local KIND = { name = name, NEIGHBOURS = NEIGHBOURS }
	KIND.CELLS = self.ai.gridgm:NewLayer() --the cells with enemies, no data
	KIND.BLOBS, KIND.OLD = {}, {} --OLD: the blobs of the time before, only while the new ones are made
	KIND.OWNER, KIND.OLD_OWNER = {}, {} --index -> the blob that holds the cell
	KIND.frame = 0 --when BLOBS was made
	function KIND.accept(i)
		return KIND.CELLS:IsMarked(i)
	end
	return KIND
end

-- the blobs, a table for each: used again

function BlobsAM:resetBlobs()
	self.BY_ID = {} ---@type table<integer, table?> id -> BLOB
	self.SPARE = {} ---@type table[] the blobs to use again
	self.REGIONS = {} ---@type integer[][] the lists of Regions
	self.FOUND = {} ---@type table[] the enemies of the kind that is being made
	self.lastID = 0 ---@type integer
end

local function zeroLayers(NUMBERS)
	for _, layer in ipairs(THREAT_LAYERS) do
		NUMBERS[layer] = 0
	end
end

local function newBlob()
	local BLOB = { CELLS = {}, POS = {}, VELOCITY = {} }
	BLOB.KNOWN = { THREAT = {}, RANGE = {}, DPS = {}, HP = {}, ARMED_HP = {} }
	BLOB.GUESS = {}
	--what it holds, one by one (Reach): where, the speed of its type (elmos a second), its metal, armed or not, a dot
	--of the radar or not; count of them
	BLOB.MEMBERS = { count = 0, X = {}, Z = {}, SPEED = {}, METAL = {}, ARMED = {}, DOT = {} }
	return BLOB
end

local function resetBlob(BLOB)
	BLOB.id = nil
	BLOB.metal = 0 --known and guessed
	BLOB.POS.x, BLOB.POS.z = 0, 0 --the centre by the metal
	BLOB.VELOCITY.x, BLOB.VELOCITY.z = 0, 0 --elmos a second, 0 for a new blob and for the immobile ones
	BLOB.speed = 0
	BLOB.keptVelocity = false --it joined or split: VELOCITY is the one of the time before
	BLOB.OLD, BLOB.parent, BLOB.joined = nil, nil, nil --only while the blobs are made: see link
	BLOB.child, BLOB.split = nil, nil
	local KNOWN, GUESS = BLOB.KNOWN, BLOB.GUESS
	KNOWN.count, KNOWN.armed, KNOWN.unarmed = 0, 0, 0 --units or buildings seen in los, and their metal
	KNOWN.factory = false
	zeroLayers(KNOWN.THREAT) --metal, by the layer they hit: whole in each
	zeroLayers(KNOWN.RANGE) --the longest, of the buildings only
	zeroLayers(KNOWN.DPS) --damage a second, by the layer they hit: whole in each, as THREAT
	zeroLayers(KNOWN.HP) --health, by the layer of threat where they are (Toolbox.ThreatLayerAt): in one only
	zeroLayers(KNOWN.ARMED_HP) --the same of the ones that shoot: what fights back (MilitaryTM:Estimate)
	GUESS.count, GUESS.metal = 0, 0 --dots of the radar
	BLOB.MEMBERS.count = 0
	BLOB.fastest = 0 --the speed of its fastest unit seen
	BLOB.spread = 0 --elmos from its centre to its farthest member
end

local function addMember(BLOB, x, z, speed, metal, armed, dot)
	local MEMBERS = BLOB.MEMBERS
	local n = MEMBERS.count + 1
	MEMBERS.count = n
	MEMBERS.X[n], MEMBERS.Z[n], MEMBERS.SPEED[n], MEMBERS.METAL[n] = x, z, speed, metal
	MEMBERS.ARMED[n], MEMBERS.DOT[n] = armed, dot
	if speed > BLOB.fastest then
		BLOB.fastest = speed
	end
end

function BlobsAM:takeBlob()
	local BLOB = table.remove(self.SPARE) or newBlob()
	resetBlob(BLOB)
	return BLOB
end

function BlobsAM:newID()
	self.lastID = self.lastID + 1
	return self.lastID
end

-- the two makers

function BlobsAM:makeMobiles(layer) --where EnemyAM counted them
	local KIND = self.KINDS[layer]
	local guess = self.ai.enemyam:UnknownMetal()
	self:start(KIND)
	for _, ENEMY in ipairs(self.ai.enemyam.LIST) do
		if ENEMY.INDEX and ENEMY.layer == layer and not ENEMY.unknownPlace then --no INDEX: out of the map, or not counted yet
			self:find(KIND, ENEMY)
		end
	end
	self:regions(KIND)
	for _, ENEMY in ipairs(self.FOUND) do
		local BLOB = KIND.OWNER[ENEMY.INDEX]
		if ENEMY.UNIT then
			self:addKnown(BLOB, ENEMY.UNIT, ENEMY.x, ENEMY.z, ENEMY.INDEX)
		else
			self:addGuess(BLOB, guess, ENEMY.x, ENEMY.z)
		end
	end
	self:finish(KIND)
end

function BlobsAM:makeStatics() --the buildings seen, and the dots of the radar that never moved
	local KIND = self.KINDS[STATIC]
	local enemyam = self.ai.enemyam
	self:start(KIND)
	for _, i in ipairs(enemyam.ENEMY_STATIC.LIST) do
		KIND.CELLS:Mark(i)
	end
	for _, ENEMY in ipairs(enemyam.UNKNOWN_STATIC) do
		self:find(KIND, ENEMY)
	end
	self:regions(KIND)
	for _, i in ipairs(enemyam.ENEMY_STATIC.LIST) do
		self:addBuildings(KIND.OWNER[i], enemyam.ENEMY_STATIC:Get(i).BUILDINGS, i)
	end
	for _, ENEMY in ipairs(self.FOUND) do
		self:addGuess(KIND.OWNER[ENEMY.INDEX], ENEMY.metal, ENEMY.x, ENEMY.z)
	end
	self:finish(KIND)
	self:findBase()
end

function BlobsAM:start(KIND) --the blobs become the old ones
	KIND.BLOBS, KIND.OLD = KIND.OLD, KIND.BLOBS
	KIND.OWNER, KIND.OLD_OWNER = KIND.OLD_OWNER, KIND.OWNER
	KIND.CELLS:Clear()
	local FOUND = self.FOUND
	for n = #FOUND, 1, -1 do
		FOUND[n] = nil
	end
end

function BlobsAM:find(KIND, ENEMY)
	self.FOUND[#self.FOUND + 1] = ENEMY
	KIND.CELLS:Mark(ENEMY.INDEX)
end

function BlobsAM:regions(KIND) --a blob for every region, without its numbers
	local REGIONS, count = self.ai.gridgm:Regions(KIND.accept, KIND.NEIGHBOURS, self.REGIONS, KIND.CELLS.LIST)
	for n = 1, count do
		local BLOB = self:takeBlob()
		BLOB.kind = KIND.name
		BLOB.CELLS, REGIONS[n] = REGIONS[n], BLOB.CELLS --the old list is for the next Regions
		KIND.BLOBS[n] = BLOB
		for _, i in ipairs(BLOB.CELLS) do
			KIND.OWNER[i] = BLOB
		end
	end
end

-- the numbers

local function addMetal(BLOB, metal, x, z) --POS is the sum of the places until the centre is found
	BLOB.metal = BLOB.metal + metal
	BLOB.POS.x = BLOB.POS.x + metal * x
	BLOB.POS.z = BLOB.POS.z + metal * z
end

--a unit or a building seen, at x, z in the cell i: its metal, its threat and its damage a second where it has threat
--(ArmyGM: none for what reaches everywhere), its health in the layer of threat of where it is
function BlobsAM:addKnown(BLOB, UNIT, x, z, i)
	addMetal(BLOB, UNIT.metalCost, x, z)
	addMember(BLOB, x, z, UNIT.speed or 0, UNIT.metalCost, UNIT.maxRange > 0, false)
	local KNOWN = BLOB.KNOWN
	KNOWN.count = KNOWN.count + 1
	if UNIT.maxRange > 0 then
		KNOWN.armed = KNOWN.armed + UNIT.metalCost
	else
		KNOWN.unarmed = KNOWN.unarmed + UNIT.metalCost
	end
	local THREAT, THREAT_OF_UNIT, DPS, DPS_OF_UNIT = KNOWN.THREAT, UNIT.THREAT, KNOWN.DPS, UNIT.DPS
	for n = 1, #THREAT_LAYERS do
		local layer = THREAT_LAYERS[n]
		local threat = THREAT_OF_UNIT[layer]
		THREAT[layer] = THREAT[layer] + threat
		if threat > 0 then
			DPS[layer] = DPS[layer] + DPS_OF_UNIT[layer]
		end
	end
	local layer = Toolbox.ThreatLayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	KNOWN.HP[layer] = KNOWN.HP[layer] + UNIT.hp
	if UNIT.maxRange > 0 then
		KNOWN.ARMED_HP[layer] = KNOWN.ARMED_HP[layer] + UNIT.hp
	end
end

function BlobsAM:addGuess(BLOB, metal, x, z)
	addMetal(BLOB, metal, x, z)
	addMember(BLOB, x, z, 0, metal, false, true)
	BLOB.GUESS.count = BLOB.GUESS.count + 1
	BLOB.GUESS.metal = BLOB.GUESS.metal + metal
end

function BlobsAM:addBuildings(BLOB, BUILDINGS, i) --of the cell i
	local KNOWN = BLOB.KNOWN
	for _, BUILDING in ipairs(BUILDINGS) do
		local UNIT = BUILDING.UNIT
		self:addKnown(BLOB, UNIT, BUILDING.POS.x, BUILDING.POS.z, i)
		KNOWN.factory = KNOWN.factory or UNIT.isFactory
		for _, layer in ipairs(THREAT_LAYERS) do
			KNOWN.RANGE[layer] = math.max(KNOWN.RANGE[layer], UNIT.RANGE[layer])
		end
	end
end

local function isBigger(BLOB, OTHER) --more cells, or more metal; the first cell is of one blob only
	if #BLOB.CELLS ~= #OTHER.CELLS then
		return #BLOB.CELLS > #OTHER.CELLS
	elseif BLOB.metal ~= OTHER.metal then
		return BLOB.metal > OTHER.metal
	end
	return BLOB.CELLS[1] < OTHER.CELLS[1]
end

function BlobsAM:finish(KIND) --the numbers that need the sums, the IDs, and the old blobs are spare
	local frame = self.game:Frame()
	for _, BLOB in ipairs(KIND.BLOBS) do
		self:measure(BLOB)
	end
	table.sort(KIND.BLOBS, isBigger)
	for _, BLOB in ipairs(KIND.BLOBS) do --the biggest chooses first
		self:follow(BLOB, self:oldOf(KIND, BLOB))
	end
	for _, BLOB in ipairs(KIND.BLOBS) do
		if not BLOB.id then
			self:follow(BLOB, self:oldNear(KIND, BLOB))
			BLOB.id = BLOB.id or self:newID()
		end
		self.BY_ID[BLOB.id] = BLOB
	end
	if KIND.name ~= STATIC then
		self:velocities(KIND, frame - KIND.frame)
	end
	self:dropOld(KIND)
	KIND.frame = frame
	self:EchoDebug(KIND.name, "blobs", #KIND.BLOBS, "cells", #KIND.CELLS.LIST)
end

function BlobsAM:measure(BLOB) --centre, reliability and radius
	local CELLS, POS = self.ai.gridgm.CELLS, BLOB.POS
	if BLOB.metal > 0 then
		POS.x, POS.z = POS.x / BLOB.metal, POS.z / BLOB.metal
		BLOB.reliability = (BLOB.KNOWN.armed + BLOB.KNOWN.unarmed) / BLOB.metal
	else --units that cost no metal
		local CELL = CELLS[BLOB.CELLS[1]]
		POS.x, POS.z = CELL.POS.x, CELL.POS.z
		BLOB.reliability = 1
	end
	local farthest = 0 ---@type number squared
	for _, i in ipairs(BLOB.CELLS) do
		local CELL_POS = CELLS[i].POS
		local dx, dz = CELL_POS.x - POS.x, CELL_POS.z - POS.z
		farthest = math.max(farthest, dx * dx + dz * dz)
	end
	BLOB.radius = math.sqrt(farthest) + self.ai.gridgm.gridSizeHalf
	local MEMBERS, spread = BLOB.MEMBERS, 0 ---@type table, number squared
	for n = 1, MEMBERS.count do
		local dx, dz = MEMBERS.X[n] - POS.x, MEMBERS.Z[n] - POS.z
		spread = math.max(spread, dx * dx + dz * dz)
	end
	BLOB.spread = math.sqrt(spread)
end

local function isBetter(OLD, BEST) --more cells in common; of two with as many, the biggest
	if not BEST then
		return true
	elseif OLD.shared ~= BEST.shared then
		return OLD.shared > BEST.shared
	end
	return isBigger(OLD, BEST)
end

function BlobsAM:oldOf(KIND, BLOB) --the old blob, not taken yet, with more cells in common; of two, the biggest
	local BEST
	for _, i in ipairs(BLOB.CELLS) do
		local OLD = KIND.OLD_OWNER[i]
		if OLD and OLD.id then
			if OLD.sharedWith ~= BLOB then
				OLD.sharedWith, OLD.shared = BLOB, 0
			end
			OLD.shared = OLD.shared + 1
			if isBetter(OLD, BEST) then
				BEST = OLD
			end
		end
	end
	return BEST
end

function BlobsAM:oldNear(KIND, BLOB) --a unit that changes cell has none in common: the old blob, not taken yet, with the closest centre within 2 cells
	if KIND.name == STATIC then
		return
	end
	return self:nearest(KIND, BLOB, KIND.OLD_OWNER, true)
end

function BlobsAM:nearest(KIND, BLOB, OWNER, notTaken) --the blob of OWNER with the closest centre, within 2 cells of BLOB
	local BEST ---@type table?
	local least
	for _, i in ipairs(BLOB.CELLS) do
		for _, j in ipairs(KIND.NEIGHBOURS[i]) do
			local OTHER = OWNER[j]
			if OTHER and (OTHER.id or not notTaken) then
				local dx, dz = OTHER.POS.x - BLOB.POS.x, OTHER.POS.z - BLOB.POS.z
				local distance = dx * dx + dz * dz
				if not BEST or distance < least then
					BEST, least = OTHER, distance
				end
			end
		end
	end
	return BEST
end

function BlobsAM:follow(BLOB, OLD) --take the id of the old one, if any
	if OLD then
		BLOB.id, OLD.id = OLD.id, nil
		BLOB.OLD = OLD
	end
end

-- the velocity: not measured when blobs join or split, the centre jumps

function BlobsAM:velocities(KIND, frames)
	self:linkSame(KIND)
	self:linkNear(KIND)
	for _, BLOB in ipairs(KIND.BLOBS) do
		local OLD = BLOB.parent --nil for a blob that comes from nowhere
		if BLOB.joined or OLD and OLD.split then
			self:keepVelocity(BLOB, OLD)
		elseif OLD and frames > 0 then
			self:measureVelocity(BLOB, OLD, frames)
		elseif OLD then --made again in the same frame: the velocity of the time before, as it was
			BLOB.VELOCITY.x, BLOB.VELOCITY.z, BLOB.speed = OLD.VELOCITY.x, OLD.VELOCITY.z, OLD.speed
			BLOB.keptVelocity = OLD.keptVelocity
		end
	end
	for _, BLOB in ipairs(KIND.BLOBS) do --its tables will be of other blobs
		BLOB.OLD, BLOB.parent, BLOB.joined = nil, nil, nil
	end
	for _, OLD in ipairs(KIND.OLD) do
		OLD.child, OLD.split = nil, nil
	end
end

local function link(BLOB, OLD) --something of OLD is in BLOB
	BLOB.parent = BLOB.parent or OLD
	BLOB.joined = BLOB.joined or BLOB.parent ~= OLD
	OLD.child = OLD.child or BLOB
	OLD.split = OLD.split or OLD.child ~= BLOB
end

function BlobsAM:linkSame(KIND) --the blobs with the id of an old one, or with cells in common
	for _, BLOB in ipairs(KIND.BLOBS) do
		if BLOB.OLD then
			link(BLOB, BLOB.OLD)
		end
		for _, i in ipairs(BLOB.CELLS) do
			local OLD = KIND.OLD_OWNER[i]
			if OLD then
				link(BLOB, OLD)
			end
		end
	end
end

function BlobsAM:linkNear(KIND) --what is left has changed cells: the closest within 2 cells, as for the ids
	for _, BLOB in ipairs(KIND.BLOBS) do
		if not BLOB.parent then
			local OLD = self:nearest(KIND, BLOB, KIND.OLD_OWNER)
			if OLD then
				link(BLOB, OLD)
			end
		end
	end
	for _, OLD in ipairs(KIND.OLD) do
		if not OLD.child then
			local BLOB = self:nearest(KIND, OLD, KIND.OWNER)
			if BLOB then
				link(BLOB, OLD)
			end
		end
	end
end

function BlobsAM:keepVelocity(BLOB, OLD)
	BLOB.keptVelocity = true
	BLOB.VELOCITY.x, BLOB.VELOCITY.z = OLD.VELOCITY.x, OLD.VELOCITY.z
	BLOB.speed = OLD.speed
end

function BlobsAM:measureVelocity(BLOB, OLD, frames) --how far the centre went since the time before
	local VELOCITY = BLOB.VELOCITY
	VELOCITY.x = (BLOB.POS.x - OLD.POS.x) * FRAMES / frames
	VELOCITY.z = (BLOB.POS.z - OLD.POS.z) * FRAMES / frames
	BLOB.speed = math.sqrt(VELOCITY.x * VELOCITY.x + VELOCITY.z * VELOCITY.z)
end

function BlobsAM:dropOld(KIND)
	local OLD_BLOBS = KIND.OLD
	for n = #OLD_BLOBS, 1, -1 do
		local OLD = OLD_BLOBS[n]
		for _, i in ipairs(OLD.CELLS) do
			KIND.OLD_OWNER[i] = nil
		end
		if OLD.id then --nobody took it
			self.BY_ID[OLD.id] = nil
		end
		OLD.sharedWith = nil
		OLD_BLOBS[n] = nil
		self.SPARE[#self.SPARE + 1] = OLD
	end
end

function BlobsAM:findBase()
	local x, z = 0, 0 ---@type number, number
	local metal = 0
	for _, BLOB in ipairs(self.KINDS[STATIC].BLOBS) do
		x = x + BLOB.POS.x * BLOB.metal
		z = z + BLOB.POS.z * BLOB.metal
		metal = metal + BLOB.metal
	end
	self.ENEMY_BASE = metal > 0 and self.BASE or nil
	if metal > 0 then
		self.BASE.x, self.BASE.z, self.BASE.metal = x / metal, z / metal, metal
	end
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
local KIND_COLOURS = { G = "red", A = "aqua", S = "blue", STATIC = "purple" } ---@type table<string, string> the cells in its Glass

function BlobsAM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	self:drawKind(self.KINDS[STATIC])
	for _, layer in ipairs(LAYERS) do
		self:drawKind(self.KINDS[layer])
	end
	local BASE = self.ENEMY_BASE
	if BASE then
		self.map:DrawCircle(BASE, self.ai.gridgm.gridSize, COLOURS.yellow, "enemy base", false, CHANNEL)
	end
end

function BlobsAM:drawKind(KIND)
	local colour = KIND_COLOURS[KIND.name]
	for _, BLOB in ipairs(KIND.BLOBS) do
		for _, i in ipairs(BLOB.CELLS) do
			self.ai.gridgm:DrawCell(self.map, i, COLOURS[colour .. "Glass"], nil, CHANNEL)
		end
		local known = BLOB.reliability * 100
		local label = string.format("%s%d metal %d, %d%%, %d e/s", KIND.name, BLOB.id, BLOB.metal, known, BLOB.speed)
		self.map:DrawPoint(BLOB.POS, COLOURS[colour], label, CHANNEL)
	end
end
