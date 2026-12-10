--which unit a lab makes for a lot of the army or of the scouts, and how many: a utility on the data of the units of the
--purpose that the lab builds (LotsGM, ArmyGM), against what is known of the enemy (EnemyAM, BlobsAM) and of the map
--(MapGM, ControlAM). TacticTM decides why a lot is made, LabsTM orders it. Every consideration is a datum of the
--candidate passed through a curve of TacticTM; the score is their product, a consideration at 0 is a veto. The unit is
--drawn among the best TOP, each with a chance that grows with its score: not always the best one. The same utility
--chooses the tower that a builder makes for the defence of a point (ChooseTower): the best one, not drawn
CompositionTM = class(Module)

shard_include("toolbox")

--TEMPORARY, all the numbers: a first tuning, to be measured. dps, hp, speed and sight are over the best of the
--candidates of the lab (1 for the best); cost is the seconds of metal income that a unit costs; outrange is the range on
--the ground over the one of the towers seen; reach the part of the targets that the unit reaches from the lab; returns
--the part of the metal of the army of the team, alive or in a lab, that is of the unit: the more, the less it is wanted.
--Of a tower, dps and range are on the layer of the threat, over the best of the towers that the builder makes
local CONSIDERATIONS = {
	army = {
		{ input = "dps", curve = "linear", from = 0, to = 1 }, --a unit that hits none of the enemies seen is no army
		{ input = "hp", curve = "linear", from = 0, to = 1, floor = 0.3 },
		{ input = "outrange", curve = "linear", from = 0.8, to = 1.1, floor = 0.5 },
		{ input = "speed", curve = "linear", from = 0, to = 1, floor = 0.6 },
		--BARb factory.json, the income tiers of armlab (2, 25, 35, 50, 100): armrock and armham (120, 130) in full
		--from 25 of income, about 5 seconds; armwar (270) from 25 to 35, about 11 seconds
		{ input = "cost", curve = "inverse", from = 5, to = 11, floor = 0.2 },
		{ input = "reach", curve = "linear", from = 0, to = 0.5 },
		{ input = "returns", curve = "inverse", from = 0.1, to = 0.4, floor = 0.1 },
		--the raiders while the team lacks them (T78): lack, for a raider, and 1 - lack for the others; lack is the part of
		--the share of raiders that MilitaryTM wants (RaidWant) that the army has not: 1 with none, 0 with enough or with
		--no demand of raids. Twice the score of the others with no raider and the demand, half with enough of them
		{ input = "raid", curve = "linear", from = 0, to = 1, floor = 0.5 },
		--the mobile antiair while the team lacks it (T81), as raid: lack is the part of the share of antiair that
		--MilitaryTM wants (AAWant: the planes of the enemy seen and the damage they did) that the army has not
		{ input = "aa", curve = "linear", from = 0, to = 1, floor = 0.5 },
		--bigger units once we know who is there and where (T79): 1 - HEAVY * known * (1 - metal over the dearest
		--candidate), known of MilitaryTM (0 to 1); 1 for a raider (their share is the raid's) and with known 0
		{ input = "heavy", curve = "linear", from = 0, to = 1 },
	},
	scout = {
		{ input = "speed", curve = "linear", from = 0, to = 1, floor = 0.3 },
		{ input = "sight", curve = "linear", from = 0, to = 1, floor = 0.5 },
		{ input = "cost", curve = "inverse", from = 2, to = 6, floor = 0.3 },
		{ input = "reach", curve = "linear", from = 0, to = 0.5 },
	},
	tower = {
		{ input = "towerDps", curve = "linear", from = 0, to = 1, floor = 0.3 },
		{ input = "towerRange", curve = "linear", from = 0, to = 1, floor = 0.5 },
		{ input = "hp", curve = "linear", from = 0, to = 1, floor = 0.5 },
		--armllt (85) in full up to 8 seconds of income, armhlt (440) from 15 of income on, armguard (1250) never early
		{ input = "cost", curve = "inverse", from = 8, to = 30, floor = 0.05 },
	},
}
CompositionTM.CONSIDERATIONS = CONSIDERATIONS
local TOP = 3 --@tune 2 6 the candidates among which the unit is drawn
local DRAW_POWER = 1 --@tune 0.5 2 the chance of a candidate is its score to this power
local LOT_METAL = 300 --@tune 150 600 the metal of a lot: its units are this over the cost of one, between LOT_MIN and LOT_MAX
local LOT_MIN = 1 --@tune 1 2
local LOT_MAX = 5 --@tune 3 10
local INCOME_LEAST = 1 --@tune 0.5 2 metal a second: the income under it counts as this
local NO_TOWERS = 2 --@tune 1 4 the outrange when no tower is seen: over every curve
local HEAVY = 0.5 --@tune 0.25 0.75 of heavy: how much less the cheapest unit is worth once we know everything
--the bombers of a lab of planes (T81): the most of the metal of our planes that they are, with a building of the enemy to
--bomb (MilitaryTM:Booms) and by the stop of the air (MilitaryTM:AirGo); never before a fighter
local BOMB_SHARE = 0.35 --@tune 0.2 0.5
local LAYERS = { "G", "A", "S" } ---@type string[] of the mobile enemies, as EnemyAM counts them
--a line "[SGO composition]" at every choice: the unit, how many, the first TOP with their scores, the considerations of
--the one chosen, the part of the mobile enemies in every layer and the time of the choice. Set it to true, the lines are
--in infolog.txt. The line of a lab that has no candidate for the purpose, because none reaches a target or none hits
--the enemies seen, is written always, once until it changes
local STATS = false ---@type boolean

local spGetUnitPosition = Spring.GetUnitPosition
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetGameFrame = Spring.GetGameFrame

function CompositionTM:Name()
	return "CompositionTM"
end

function CompositionTM:internalName()
	return "compositiontm"
end

function CompositionTM:Scope()
	return "team"
end

function CompositionTM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("CompositionTM START")
	self.teamId = self.ai.id ---@type integer
	self.RECORDS = {} ---@type table[] the candidates of the last choice, scored, the highest first
	self.recordCount = 0 ---@type integer
	self.WEIGHTS = { G = 1, A = 0, S = 0 } ---@type table<string, number> layer -> part of the mobile enemies there
	self.BEST = {} ---@type table<string, number> input -> the best of the candidates
	self.TARGETS = {} ---@type number[] x, z of the targets of the reach, in a row
	self.targetCount = 0 ---@type integer
	self.REACH = {} ---@type table<string, number?> mtype -> the part of the targets it reaches, for the last choice
	self.towerRange = 0 ---@type number the range on the ground of the towers seen, by their metal; 0 if none
	self.towerLayer = "G" ---@type string the layer of the threat of the tower that is chosen
	---@type table<integer, table<string, integer[]>> builder def ID -> layer -> the towers it makes that hit it
	self.TOWERS = {}
	---@type table<integer, table<string, string|false>?> lab unit ID -> purpose -> why it has no candidate, false if it has
	self.UNREACHED = {}
	self.FIGHTERS = {} ---@type table<integer, integer[]> lab def ID of planes -> its army that shoots planes
	self.BOMBERS = {} ---@type table<integer, integer[]> lab def ID of planes -> its bombers
	self.raidLackPart = 0 ---@type number the part of the raiders wanted that the army has not, at the last choice
	self.aaLackPart = 0 ---@type number the same of the mobile antiair
	self.heavyWeight, self.mostMetal = 0, 1 ---@type number, number of heavy: HEAVY * known, the dearest candidate
	self:EchoDebug("CompositionTM STOP")
end

-- what LabsTM asks

--the candidates of the purpose that the lab makes, and true if they are the army for a lab without scouts (corlab and
--leglab): then the scout is the cheapest of its army (the user), one a lot
function CompositionTM:Candidates(labDefId, purpose)
	local lotsgm = self.ai.lotsgm
	local CANDIDATES = lotsgm:Candidates(labDefId, purpose)
	if purpose == "scout" and (not CANDIDATES or #CANDIDATES == 0) then
		return lotsgm:Candidates(labDefId, "army"), true
	end
	return CANDIDATES, false
end

--the unit def ID and the number of units of a lot of the purpose (army or scout) for the lab (a record of LabsTM); nil if
--the lab builds none of the purpose, or none that reaches a target or hits the enemies seen
function CompositionTM:Choose(rec, purpose)
	local CANDIDATES, stand = self:Candidates(rec.UNIT.defId, purpose)
	local CONSIDER = CONSIDERATIONS[purpose]
	if not CANDIDATES or #CANDIDATES == 0 or not CONSIDER then
		return nil
	end
	if stand then
		return self:cheapest(CANDIDATES), 1
	end
	local air = purpose == "army" and Toolbox.MakesAir(rec.UNIT, self.ai.armygm.UNITS)
	local bombers = false
	if air then
		CANDIDATES, bombers = self:airArmy(rec.UNIT.defId, CANDIDATES)
	end
	local start = STATS and Spring.GetTimerMicros() or 0 ---@type any
	local labX, _, labZ = spGetUnitPosition(rec.id)
	if not labX then
		return nil
	end
	self:look(labX, labZ, air and not bombers)
	self:heavyOf(CANDIDATES)
	self:score(CANDIDATES, CONSIDER)
	local RECORD = self:draw(TOP)
	if not RECORD then
		self:unreached(rec, purpose, self:reachesAny() and "hits" or "reaches")
		return nil
	end
	self:unreached(rec, purpose, false)
	local count = self:CountOf(RECORD.UNIT)
	if STATS then
		self:writeLine(
			rec,
			purpose,
			RECORD,
			count,
			CONSIDER,
			Spring.DiffTimers(Spring.GetTimerMicros(), start, true, true)
		)
	end
	return RECORD.UNIT.defId, count
end

--the army of a lab of planes: its bombers while the team lacks them (bombLack), and true; else its fighters
function CompositionTM:airArmy(labDefId, CANDIDATES)
	local BOMBERS = self.BOMBERS[labDefId]
	if not BOMBERS then
		BOMBERS = {}
		for _, defId in ipairs(CANDIDATES) do
			local UNIT = self.ai.armygm.DEFS[defId] ---@type table
			if UNIT.mtype == "air" and UNIT.category == "bomber" and UNIT.DPS.G > 0 then
				BOMBERS[#BOMBERS + 1] = defId
			end
		end
		self.BOMBERS[labDefId] = BOMBERS
	end
	if #BOMBERS > 0 and self:bombLack() then
		return BOMBERS, true
	end
	return self:fighters(labDefId, CANDIDATES), false
end

--the bombers are under BOMB_SHARE of the metal of our planes, by AirGo, with a building of the enemy to bomb; never
--without planes (the fighters first)
function CompositionTM:bombLack()
	local militarytm = self.ai.militarytm ---@type table
	if not (militarytm.Booms and militarytm:Booms() > 0) then
		return false
	end
	local air, bombers = self.ai.labstm:AirMetal()
	local go = militarytm.AirGo and militarytm:AirGo() or 1
	return air > 0 and bombers / air < BOMB_SHARE * go
end

--the army of a lab of planes is mostly fighters (the user, T63c): the planes of its army that shoot planes more than the
--ground; all of its army if none. Once a lab
function CompositionTM:fighters(labDefId, CANDIDATES)
	local LIST = self.FIGHTERS[labDefId]
	if not LIST then
		LIST = {}
		for _, defId in ipairs(CANDIDATES) do
			local UNIT = self.ai.armygm.DEFS[defId] ---@type table
			if UNIT.mtype == "air" and UNIT.DPS.A > 0 and UNIT.DPS.A >= UNIT.DPS.G then
				LIST[#LIST + 1] = defId
			end
		end
		LIST = #LIST > 0 and LIST or CANDIDATES
		self.FIGHTERS[labDefId] = LIST
	end
	return LIST
end

function CompositionTM:cheapest(CANDIDATES) --the unit def ID of the one with the least metal; of two, the lowest ID
	local DEFS = self.ai.armygm.DEFS
	local best, least = nil, math.huge ---@type integer?, number
	for _, defId in ipairs(CANDIDATES) do
		local metal = DEFS[defId].metalCost or math.huge
		if metal < least or metal == least and best and defId < best then
			best, least = defId, metal
		end
	end
	return best
end

--the tower of level 1 that a builder of type BUILDER makes against the threat on the layer (G or A): the best of the
--armed buildings it makes that hit the layer; nil if none. And its record: score, VALUES, RESULTS
function CompositionTM:ChooseTower(BUILDER, layer)
	local CANDIDATES = self:towersOf(BUILDER, layer)
	if #CANDIDATES == 0 then
		return nil
	end
	self.towerLayer = layer
	self:score(CANDIDATES, CONSIDERATIONS.tower)
	local RECORD = self.RECORDS[1] --[[@as table]]
	if RECORD.score <= 0 then
		return nil
	end
	return RECORD.UNIT.defId, RECORD
end

function CompositionTM:towersOf(BUILDER, layer) --made once for a builder and a layer
	local BY_LAYER = self.TOWERS[BUILDER.defId] or {}
	self.TOWERS[BUILDER.defId] = BY_LAYER
	local LIST = BY_LAYER[layer]
	if LIST then
		return LIST
	end
	LIST = {}
	local UNITS = self.ai.armygm.UNITS
	for _, name in ipairs(BUILDER.BUILDS) do
		local UNIT = UNITS[name] ---@type table?
		local tower = UNIT and UNIT.isImmobile and UNIT.category == "turret" and UNIT.techLevel < 2
		if UNIT and tower and UNIT.DPS[layer] > 0 and UNIT.RANGE[layer] > 0 then
			LIST[#LIST + 1] = UNIT.defId
		end
	end
	BY_LAYER[layer] = LIST
	return LIST
end

function CompositionTM:CountOf(UNIT) --the units of a lot: LOT_METAL over the cost of one, between LOT_MIN and LOT_MAX
	local count = math.floor(LOT_METAL / math.max(UNIT.metalCost, 1) + 0.5)
	return math.min(math.max(count, LOT_MIN), LOT_MAX)
end

function CompositionTM:LabGone(rec) --a lab that dies
	self.UNREACHED[rec.id] = nil
end

-- what the enemy is

--the part of the mobile enemies in every layer (all in the air for the fighters of a lab of planes, air), the towers
--seen, and the targets: the enemies and the buildings seen and the points of ControlAM contested; the starts of the
--enemies if nothing is seen
function CompositionTM:look(labX, labZ, air)
	self.labX, self.labZ = labX, labZ
	self:weigh()
	if air then
		local WEIGHTS = self.WEIGHTS
		WEIGHTS.G, WEIGHTS.A, WEIGHTS.S = 0, 1, 0
	end
	self:towers()
	self.targetCount = 0
	for _, kind in ipairs({ "G", "S", "STATIC" }) do
		for _, BLOB in ipairs(self.ai.blobsam:Blobs(kind)) do
			self:addTarget(BLOB.POS.x, BLOB.POS.z)
		end
	end
	if self.targetCount == 0 then
		for teamId in pairs(self.ai.enemyam.ENEMY_TEAMS) do
			local x, _, z = spGetTeamStartPosition(teamId)
			if x and x >= 0 then
				self:addTarget(x, z)
			end
		end
	end
	for _, POINT in ipairs(self.ai.controlam:Points()) do
		if POINT.territory == "contested" then
			self:addTarget(POINT.POS.x, POINT.POS.z)
		end
	end
	for mtype in pairs(self.REACH) do
		self.REACH[mtype] = nil
	end
	self:raidLack()
	self:aaLack()
end

--the part of the raiders wanted (MilitaryTM:RaidWant, a share of the metal of the army) that the army has not: 1 with
--no raider, 0 with enough of them or with no demand of raids
function CompositionTM:raidLack()
	local want = self.ai.militarytm:RaidWant()
	local metal, total = self.ai.labstm:RaiderMetal()
	local share = total > 0 and metal / total or 0
	self.raidLackPart = want > 0 and math.max(0, want - share) / want or 0
end

function CompositionTM:aaLack() --the same of the mobile antiair (MilitaryTM:AAWant)
	local militarytm = self.ai.militarytm ---@type table
	local want = militarytm.AAWant and militarytm:AAWant() or 0
	local metal, total = self.ai.labstm:AntiairMetal()
	local share = total > 0 and metal / total or 0
	self.aaLackPart = want > 0 and math.max(0, want - share) / want or 0
end

function CompositionTM:heavyOf(CANDIDATES) --for heavy: what we know, and the metal of the dearest candidate
	local militarytm, DEFS = self.ai.militarytm, self.ai.armygm.DEFS ---@type table, table
	self.heavyWeight = HEAVY * (militarytm.Known and militarytm:Known() or 0)
	self.mostMetal = 1
	for _, defId in ipairs(CANDIDATES) do
		self.mostMetal = math.max(self.mostMetal, DEFS[defId].metalCost)
	end
end

function CompositionTM:addTarget(x, z)
	local n = self.targetCount + 1
	self.TARGETS[2 * n - 1], self.TARGETS[2 * n], self.targetCount = x, z, n
end

function CompositionTM:weigh() --the metal of the mobile enemies by layer, as parts of the whole; all on G without any
	local enemyam, WEIGHTS = self.ai.enemyam, self.WEIGHTS
	local guess = enemyam:UnknownMetal()
	local total = 0
	for _, layer in ipairs(LAYERS) do
		WEIGHTS[layer] = 0
	end
	for _, ENEMY in ipairs(enemyam.LIST) do
		local layer = ENEMY.layer
		if ENEMY.INDEX and WEIGHTS[layer] and not ENEMY.unknownPlace then
			local metal = ENEMY.UNIT and ENEMY.UNIT.metalCost or guess
			WEIGHTS[layer] = WEIGHTS[layer] + metal
			total = total + metal
		end
	end
	for _, layer in ipairs(LAYERS) do
		WEIGHTS[layer] = total > 0 and WEIGHTS[layer] / total or layer == "G" and 1 or 0
	end
end

function CompositionTM:towers() --the range on the ground of the towers seen, the average by their metal
	local metal, sum = 0, 0 ---@type number, number
	for _, BUILDING in pairs(self.ai.enemyam.STATICS) do
		local UNIT = BUILDING.UNIT
		if UNIT.category == "turret" and UNIT.RANGE.G > 0 then
			metal = metal + UNIT.metalCost
			sum = sum + UNIT.metalCost * UNIT.RANGE.G
		end
	end
	self.towerRange = metal > 0 and sum / metal or 0
end

function CompositionTM:reachOf(mtype) --the part of the targets that the mtype reaches from the lab, once a choice
	local part = self.REACH[mtype]
	if part then
		return part
	end
	local mapgm = self.ai.mapgm ---@type table
	local TARGETS, reached = self.TARGETS, 0
	for n = 1, self.targetCount do
		if mapgm:Reachable(mtype, self.labX, self.labZ, TARGETS[2 * n - 1], TARGETS[2 * n]) then
			reached = reached + 1
		end
	end
	part = self.targetCount > 0 and reached / self.targetCount or 0
	self.REACH[mtype] = part
	return part
end

-- the inputs of a candidate: one small function each, a number

local INPUTS = {} ---@type table<string, fun(self: table, UNIT: table): number>

function INPUTS.dps(self, UNIT) --per metal, on the layers by the part of the enemies there
	local WEIGHTS, DPS_METAL = self.WEIGHTS, UNIT.DPS_METAL
	local dps = 0 ---@type number
	for _, layer in ipairs(LAYERS) do
		dps = dps + WEIGHTS[layer] * DPS_METAL[layer]
	end
	return dps
end

function INPUTS.hp(_, UNIT)
	return UNIT.hpMetal
end

function INPUTS.speed(_, UNIT)
	return UNIT.speed
end

function INPUTS.sight(_, UNIT)
	return UNIT.sightDistance
end

function INPUTS.cost(self, UNIT)
	return UNIT.metalCost / math.max(self.ai.economytm:Now("metal", "income"), INCOME_LEAST)
end

function INPUTS.outrange(self, UNIT)
	return self.towerRange > 0 and UNIT.RANGE.G / self.towerRange or NO_TOWERS
end

function INPUTS.reach(self, UNIT)
	return self:reachOf(UNIT.mtype)
end

function INPUTS.returns(self, UNIT) --the part of the metal of the army that is of the unit; 0 without an army
	local metal, total = self.ai.labstm:ArmyMetal(UNIT.defId)
	return total > 0 and metal / total or 0
end

function INPUTS.raid(self, UNIT) --the lack of raiders, for a raider; what is not lacking, for the others
	return UNIT.raider and self.raidLackPart or 1 - self.raidLackPart
end

function INPUTS.aa(self, UNIT) --the lack of mobile antiair, for one; what is not lacking, for the others
	return UNIT.category == "antiair" and self.aaLackPart or 1 - self.aaLackPart
end

function INPUTS.heavy(self, UNIT) --1 - HEAVY * known * (1 - its metal over the dearest candidate); 1 for a raider
	if UNIT.raider then
		return 1
	end
	return 1 - self.heavyWeight * (1 - UNIT.metalCost / self.mostMetal)
end

function INPUTS.towerDps(self, UNIT)
	return UNIT.DPS_METAL[self.towerLayer]
end

function INPUTS.towerRange(self, UNIT)
	return UNIT.RANGE[self.towerLayer]
end

CompositionTM.INPUTS = INPUTS

--the inputs that are over the best of the candidates
---@type table<string, boolean>
local RELATIVE = { dps = true, hp = true, speed = true, sight = true, towerDps = true, towerRange = true }

-- the choice

function CompositionTM:record(n) --the record of the n-th candidate, made once and used again
	local RECORD = self.RECORDS[n]
	if not RECORD then
		RECORD = { UNIT = nil, score = 0, VALUES = {}, RESULTS = {} }
		self.RECORDS[n] = RECORD
	end
	return RECORD
end

--every candidate scored: the inputs, the relative ones over the best (0 for all if the best is 0: none of them hits the
--enemies seen), through the curves
function CompositionTM:score(CANDIDATES, CONSIDER)
	local DEFS, BEST = self.ai.armygm.DEFS, self.BEST
	for _, C in ipairs(CONSIDER) do
		BEST[C.input] = 0
	end
	for n, defId in ipairs(CANDIDATES) do
		local RECORD = self:record(n)
		RECORD.UNIT = DEFS[defId]
		for k, C in ipairs(CONSIDER) do
			local value = INPUTS[C.input](self, RECORD.UNIT)
			RECORD.VALUES[k] = value
			BEST[C.input] = math.max(BEST[C.input], value)
		end
	end
	self.recordCount = #CANDIDATES
	for n = 1, self.recordCount do
		local RECORD = self.RECORDS[n] --[[@as table]]
		local score = 1
		for k, C in ipairs(CONSIDER) do
			local value = RECORD.VALUES[k]
			if RELATIVE[C.input] then
				local best = BEST[C.input]
				value = best > 0 and value / best or 0
				RECORD.VALUES[k] = value
			end
			RECORD.RESULTS[k] = TacticTM.Curve(C, value)
			score = score * RECORD.RESULTS[k]
		end
		RECORD.score = score
	end
	self:sort()
end

local function before(a, b)
	return a.score > b.score or a.score == b.score and a.UNIT.defId < b.UNIT.defId
end

function CompositionTM:sort() --the records of the choice, the highest score first
	local RECORDS = self.RECORDS
	for n = 2, self.recordCount do
		local RECORD = RECORDS[n]
		local m = n
		while m > 1 and before(RECORD, RECORDS[m - 1]) do
			RECORDS[m] = RECORDS[m - 1]
			m = m - 1
		end
		RECORDS[m] = RECORD
	end
end

--one of the first top over 0, with a chance of its score to DRAW_POWER: CompositionTM.Draw of the scores and a draw
function CompositionTM:draw(top)
	local count = 0
	for n = 1, math.min(top, self.recordCount) do
		if
			(self.RECORDS[n] --[[@as table]]).score > 0
		then
			count = n
		end
	end
	if count == 0 then
		return nil
	end
	local n = CompositionTM.Draw(self.RECORDS, count, math.random()) ---@type integer
	return self.RECORDS[n]
end

--the place among the first count of RECORDS (scored, the highest first) for a draw r from 0 to 1: each has the part of
--the draws of its score to DRAW_POWER
---@param RECORDS table[]
---@param count integer
---@param r number
---@return integer
function CompositionTM.Draw(RECORDS, count, r)
	local total = 0 ---@type number
	for n = 1, count do
		total = total + (RECORDS[n] --[[@as table]]).score ^ DRAW_POWER
	end
	local at = r * total
	for n = 1, count do
		local weight = (RECORDS[n] --[[@as table]]).score ^ DRAW_POWER
		if at < weight then
			return n
		end
		at = at - weight
	end
	return count
end

function CompositionTM:reachesAny() --some candidate of the last choice reaches a target
	for n = 1, self.recordCount do
		if
			self:reachOf((self.RECORDS[n] --[[@as table]]).UNIT.mtype) > 0
		then
			return true
		end
	end
	return false
end

--the line of a lab that has no candidate (why: "reaches" or "hits"; false if it has), once until it changes
function CompositionTM:unreached(rec, purpose, why)
	local LAB = self.UNREACHED[rec.id] or {}
	self.UNREACHED[rec.id] = LAB
	if LAB[purpose] == why then
		return
	end
	LAB[purpose] = why
	if why then
		local WEIGHTS = self.WEIGHTS
		Spring.Echo(
			string.format(
				"[SGO composition] team=%d lab=%d name=%s frame=%d purpose=%s none %s targets=%d enemy=G:%.2f,A:%.2f,S:%.2f",
				self.teamId,
				rec.id,
				rec.UNIT.name,
				spGetGameFrame(),
				purpose,
				why,
				self.targetCount,
				WEIGHTS.G,
				WEIGHTS.A,
				WEIGHTS.S
			)
		)
	end
end

-- the stats

--"[SGO composition] team=0 lab=900 name=armlab frame=3000 purpose=army chose=armpw x6 top=armpw:0.62,armham:0.40,...
--why=dps:1.00>1.00,... enemy=G:1.00,A:0.00,S:0.00 towers=0 ms=0.120"
function CompositionTM:writeLine(rec, purpose, RECORD, count, CONSIDER, ms)
	local TOP_PARTS, WHY = {}, {}
	for n = 1, math.min(TOP, self.recordCount) do
		local OTHER = self.RECORDS[n] --[[@as table]]
		TOP_PARTS[n] = string.format("%s:%.2f", OTHER.UNIT.name, OTHER.score)
	end
	for k, C in ipairs(CONSIDER) do
		WHY[k] = string.format("%s:%.2f>%.2f", C.input, RECORD.VALUES[k], RECORD.RESULTS[k])
	end
	local WEIGHTS = self.WEIGHTS
	Spring.Echo(
		string.format(
			"[SGO composition] team=%d lab=%d name=%s frame=%d purpose=%s chose=%s x%d metal=%d top=%s why=%s"
				.. " enemy=G:%.2f,A:%.2f,S:%.2f towers=%d ms=%.3f",
			self.teamId,
			rec.id,
			rec.UNIT.name,
			spGetGameFrame(),
			purpose,
			RECORD.UNIT.name,
			count,
			RECORD.UNIT.metalCost,
			table.concat(TOP_PARTS, ","),
			table.concat(WHY, ","),
			WEIGHTS.G,
			WEIGHTS.A,
			WEIGHTS.S,
			self.towerRange,
			ms
		)
	)
end
