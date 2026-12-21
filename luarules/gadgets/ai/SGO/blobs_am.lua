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

--order 84: the hunters of the team on the blob id, their metal and their number (MilitaryTM, military_hunt.lua); the
--hunts of the teams of the alliance on a blob add up. A blob that goes takes them with it (dropOld)
function BlobsAM:SetHunters(team, id, metal, count)
	local H = self:hunted(id, metal + count)
	if H then
		H.METAL[team], H.COUNT[team] = metal, count
	end
end

--order 84: the metal of the raiders that the labs of the team make for the blob id (LabsTM), while it is there
function BlobsAM:SetOrdered(team, id, metal)
	local H = self:BlobByID(id) and self:hunted(id, metal)
	if H then
		H.ORDERED[team] = metal
	end
end

function BlobsAM:hunted(id, some) --the account of the blob id; made if some is over 0; nil if none
	local H = self.HUNTED[id]
	if not H and some > 0 then
		H = { METAL = {}, COUNT = {}, ORDERED = {} }
		self.HUNTED[id] = H
	end
	return H
end

--the metal and the number of the hunters of the alliance on the blob id, but the ones of skipTeam (nil: of all), and the
--metal of the raiders made for it
function BlobsAM:Hunters(id, skipTeam)
	local H, metal, count, ordered = self.HUNTED[id], 0, 0, 0
	if not H then
		return 0, 0, 0
	end
	for team, part in pairs(H.METAL) do
		if team ~= skipTeam then
			metal, count = metal + part, count + H.COUNT[team]
		end
	end
	for team, part in pairs(H.ORDERED) do
		ordered = ordered + (team ~= skipTeam and part or 0)
	end
	return metal, count, ordered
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
	--the hunts of the alliance (order 84): blob id -> METAL, COUNT and ORDERED, team -> the metal and the number of its
	--hunters, and the metal of the raiders its labs make for the blob (LabsTM)
	self.HUNTED = {} ---@type table<integer, table?>
end

local function zeroLayers(NUMBERS)
	for _, layer in ipairs(THREAT_LAYERS) do
		NUMBERS[layer] = 0
	end
end

local function newBlob()
	local BLOB = { CELLS = {}, POS = {}, VELOCITY = {} }
	BLOB.KNOWN = { THREAT = {}, RANGE = {} }
	BLOB.GUESS = { THREAT = {} }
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
	GUESS.count, GUESS.metal = 0, 0 --dots of the radar
	zeroLayers(GUESS.THREAT) --their metal, by the layers they may hit (Toolbox.DotHits)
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

--where EnemyAM counted them. Order 85 (pandaro): the ground has the units of the memory of EnemyAM too, in the cell of
--their last place, as guessed ones with their metal, everywhere (the reviewer: the hunt starts only past the line, as
--before); not one whose last place was seen empty (out: in the whole force only, PileMetal), until found again
function BlobsAM:makeMobiles(layer)
	local KIND = self.KINDS[layer]
	local enemyam = self.ai.enemyam
	self:start(KIND)
	for _, ENEMY in ipairs(enemyam.LIST) do
		if ENEMY.INDEX and ENEMY.layer == layer and not ENEMY.unknownPlace then --no INDEX: out of the map, or not counted yet
			self:find(KIND, ENEMY)
		end
	end
	if layer == GROUND then
		self:findMemory(KIND, enemyam)
	end
	self:regions(KIND)
	for _, ENEMY in ipairs(self.FOUND) do
		local BLOB = KIND.OWNER[ENEMY.INDEX]
		if ENEMY.memory then
			self:addGuess(BLOB, ENEMY, ENEMY.metal)
		elseif ENEMY.UNIT then
			self:addKnown(BLOB, ENEMY.UNIT, ENEMY.x, ENEMY.z)
		else
			self:addGuess(BLOB, ENEMY, self.ai.enemyam:DotMetal(ENEMY))
		end
	end
	self:finish(KIND)
end

function BlobsAM:findMemory(KIND, enemyam) --the units of the memory of the ground, not seen empty
	local CELLS = enemyam.MEMORY_CELLS
	for _, i in ipairs(CELLS.LIST) do
		local IDS = CELLS:Get(i).IDS
		for n = 1, #IDS do
			local GONE = enemyam.MEMORY[IDS[n]]
			if GONE and GONE.layer == GROUND and not GONE.out then
				self:find(KIND, GONE)
			end
		end
	end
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
		self:addBuildings(KIND.OWNER[i], enemyam.ENEMY_STATIC:Get(i).BUILDINGS)
	end
	for _, ENEMY in ipairs(self.FOUND) do
		self:addGuess(KIND.OWNER[ENEMY.INDEX], ENEMY, ENEMY.metal)
	end
	self:finish(KIND)
	self:findBase()
end

function BlobsAM:start(KIND) --the blobs become the old ones
	KIND.BLOBS, KIND.OLD = KIND.OLD, KIND.BLOBS
	KIND.OWNER, KIND.OLD_OWNER = KIND.OLD_OWNER, KIND.OWNER
	KIND.CELLS:Clear()
	local FOUND = self.FOUND
	Toolbox.ClearTail(FOUND, 0)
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

--a unit or a building seen, at x, z: its metal, and its threat (ArmyGM: none for what reaches everywhere)
function BlobsAM:addKnown(BLOB, UNIT, x, z)
	addMetal(BLOB, UNIT.metalCost, x, z)
	local KNOWN = BLOB.KNOWN
	KNOWN.count = KNOWN.count + 1
	if UNIT.maxRange > 0 then
		KNOWN.armed = KNOWN.armed + UNIT.metalCost
	else
		KNOWN.unarmed = KNOWN.unarmed + UNIT.metalCost
	end
	local THREAT, THREAT_OF_UNIT = KNOWN.THREAT, UNIT.THREAT
	for n = 1, #THREAT_LAYERS do
		local layer = THREAT_LAYERS[n]
		THREAT[layer] = THREAT[layer] + THREAT_OF_UNIT[layer]
	end
end

--a dot of the radar (ENEMY) worth metal: in the layers it may hit too
function BlobsAM:addGuess(BLOB, ENEMY, metal)
	addMetal(BLOB, metal, ENEMY.x, ENEMY.z)
	local GUESS = BLOB.GUESS
	GUESS.count, GUESS.metal = GUESS.count + 1, GUESS.metal + metal
	local HITS = Toolbox.DotHits(ENEMY)
	for n = 1, #HITS do
		GUESS.THREAT[HITS[n]] = GUESS.THREAT[HITS[n]] + metal
	end
end

function BlobsAM:addBuildings(BLOB, BUILDINGS) --of a cell
	local KNOWN = BLOB.KNOWN
	for _, BUILDING in ipairs(BUILDINGS) do
		local UNIT = BUILDING.UNIT
		self:addKnown(BLOB, UNIT, BUILDING.POS.x, BUILDING.POS.z)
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
	VELOCITY.x = (BLOB.POS.x - OLD.POS.x) * Toolbox.SECOND / frames
	VELOCITY.z = (BLOB.POS.z - OLD.POS.z) * Toolbox.SECOND / frames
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
			self.HUNTED[OLD.id] = nil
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
