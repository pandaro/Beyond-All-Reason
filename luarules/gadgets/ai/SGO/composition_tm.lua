--which unit a lab makes for a lot of the army or of the scouts, and how many: a utility on the data of the units of the
--purpose that the lab builds (LotsGM, ArmyGM), against what is known of the enemy (EnemyAM, BlobsAM) and of the map
--(MapGM, ControlAM). TacticTM decides why a lot is made, LabsTM orders it. Every consideration is a datum of the
--candidate passed through a curve of TacticTM; the score is their product, a consideration at 0 is a veto. The unit is
--drawn among the best TOP, each with a chance that grows with its score: not always the best one. The same utility
--chooses the tower that a builder makes for the defence of a point (ChooseTower): the best one, not drawn. Order 53 (a
--test): the army of the ground of the labs of bots from the fixed list of ArmyList (fromList)
CompositionTM = class(Module)

shard_include("toolbox")
shard_include("faction_lists")
shard_include("utility")
shard_include("debug_gm")

--TEMPORARY, all the numbers: a first tuning, to be measured. dps, hp, speed and sight are over the best of the
--candidates of the lab (1 for the best); cost is the seconds of metal income that a unit costs; outrange is the range on
--the ground over the one of the towers seen; reach the part of the targets that the unit reaches from the lab; returns
--the part of the metal of the army of the team, alive or in a lab, that is of the unit: the more, the less it is wanted.
--Of a tower, dps and range are on the layer of the threat, over the best of the towers that the builder makes.
--The army of an advanced lab (army2, order 33): cost from T2_COST_FROM to T2_COST_TO seconds of income, the rest as army
--the plasma (order 44, pandaro: better not to make it than to make it badly): off, the towers of the ground of level 1
--with a range of PLASMA_RANGE or more (armguard, corpun, legcluster: 1,000) are not towers of a builder (towersOf)
local PLASMA_ON = false
local PLASMA_RANGE = 1000
local T2_COST_FROM = 15 --@tune 10 20
local T2_COST_TO = 40 --@tune 25 60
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
		--MilitaryTM wants (AAWant: a part of the gunships of the enemy seen, in metal) that the army has not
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
CONSIDERATIONS.army2 = {}
for n, C in ipairs(CONSIDERATIONS.army) do
	CONSIDERATIONS.army2[n] = C.input ~= "cost" and C
		or { input = "cost", curve = "inverse", from = T2_COST_FROM, to = T2_COST_TO, floor = C.floor }
end
CompositionTM.CONSIDERATIONS = CONSIDERATIONS
local LIST_SECONDS = 0 --the to of the cost of the army (11 seconds): the dearest unit of the list of level 1 (fromList)
for _, C in ipairs(CONSIDERATIONS.army) do
	LIST_SECONDS = C.input == "cost" and C.to or LIST_SECONDS
end
local TOP = 3 --@tune 2 6 the candidates among which the unit is drawn
local DRAW_POWER = 1 --@tune 0.5 2 the chance of a candidate is its score to this power
local LOT_METAL = 300 --@tune 150 600 the metal of a lot: its units are this over the cost of one, between LOT_MIN and LOT_MAX
local LOT_MIN = 1 --@tune 1 2
local LOT_MAX = 5 --@tune 3 10
local INCOME_LEAST = 1 --@tune 0.5 2 metal a second: the income under it counts as this
local NO_TOWERS = 2 --@tune 1 4 the outrange when no tower is seen: over every curve
local HEAVY = 0.5 --@tune 0.25 0.75 of heavy: how much less the cheapest unit is worth once we know everything
local LAYERS = { "G", "A", "S" } ---@type string[] of the mobile enemies, as EnemyAM counts them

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
	---@type table<integer, table<string, table>> builder def ID -> layer -> ALL, the towers by metal cost, and LIGHT
	self.BY_COST = {}
	---@type table<integer, table<string, string|false>?> lab unit ID -> purpose -> why it has no candidate, false if it has
	self.UNREACHED = {}
	self.FIGHTERS = {} ---@type table<integer, integer[]> lab def ID of planes -> its army that shoots planes
	self.BOMBERS = {} ---@type table<integer, integer[]> lab def ID of planes -> its bombers
	self.raidLackPart = 0 ---@type number the part of the raiders wanted that the army has not, at the last choice
	self.aaLackPart = 0 ---@type number the same of the mobile antiair
	self.heavyWeight, self.mostMetal = 0, 1 ---@type number, number of heavy: HEAVY * known, the dearest candidate
	self.RAIDERS = {} ---@type integer[] the raiders of the candidates, for a lot of a hunt (order 84)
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

--the unit def ID of a lot of a purpose that is not composed (builder, rez) for the lab of labDefId, and one: the first of
--the candidates of LotsGM, the cheapest; nil if the lab builds none
function CompositionTM:Builder(labDefId, purpose)
	local CANDIDATES = self.ai.lotsgm:Candidates(labDefId, purpose)
	return CANDIDATES and CANDIDATES[1], 1
end

--the unit def ID and the number of units of a lot of the purpose (army or scout) for the lab (a record of LabsTM); nil if
--the lab builds none of the purpose, or none that reaches a target or hits the enemies seen. Order 84: a lot of the army
--of the ground for the gap of a hunt (huntLot) has the id of its blob too
function CompositionTM:Choose(rec, purpose)
	local CANDIDATES, stand = self:Candidates(rec.UNIT.defId, purpose)
	local advanced = purpose == "army" and (rec.UNIT.techLevel or 1) >= 2
	local CONSIDER = CONSIDERATIONS[advanced and "army2" or purpose]
	if not CANDIDATES or #CANDIDATES == 0 or not CONSIDER then
		return nil
	end
	local t3 = purpose == "army" and (rec.UNIT.techLevel or 1) >= 3 and self:T3Unit(rec, CANDIDATES)
	if t3 then
		return t3, 1
	elseif stand then
		return self:cheapest(CANDIDATES), 1
	end
	local air = purpose == "army" and Toolbox.MakesAir(rec.UNIT, self.ai.armygm.UNITS)
	local bombers = false
	if air then
		CANDIDATES, bombers = self:airArmy(rec.UNIT.defId, CANDIDATES)
	end
	local start = DebugGM.LINES.compositionStats and Spring.GetTimerMicros() or 0 ---@type any
	local labX, _, labZ = spGetUnitPosition(rec.id)
	if not labX then
		return nil
	end
	self:look(labX, labZ, air and not bombers)
	local militarytm = self.ai.militarytm
	local huntId, gap, key = nil, 0, 0 ---@type integer?, number, integer
	if purpose == "army" and not air and militarytm then
		huntId, gap, key = militarytm:HuntGap()
	end
	if huntId then
		local defId, count = self:huntLot(rec, CANDIDATES, CONSIDER, huntId, gap, key)
		if defId then
			return defId, count, huntId
		end
	end
	local listed = purpose == "army" and not air and ArmyList.ON and self:fromList(CANDIDATES, advanced)
	if listed then
		self:unreached(rec, purpose, false)
		return listed, self:CountOf(self.ai.armygm.DEFS[listed])
	end
	self:heavyOf(CANDIDATES)
	self:score(CANDIDATES, CONSIDER)
	local RECORD = self:draw(TOP)
	if not RECORD then
		self:unreached(rec, purpose, self:reachesAny() and "hits" or "reaches")
		return nil
	end
	self:unreached(rec, purpose, false)
	local count = self:CountOf(RECORD.UNIT)
	if DebugGM.LINES.compositionStats then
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

--order 84 (pandaro: in a leak the lab makes only the units to intercept, up to 4 times the stake; here the metal does,
--if they are the fast ones, the raiders): with the gap of a hunt (MilitaryTM:HuntGap), the lot is of the raiders of the
--candidates only (UNIT.raider of ArmyGM: the others have a veto), scored and drawn as every lot, as many as the gap in
--metal over the cost of one (LOT_MIN at least, no LOT_MAX). A line "[SGO bb] <frame> <team> hunt event=lab key=-3
--blob=12 gap=380 unit=armflash count=4"; with no raider scored, unit=none count=0 and nil: the lot as before
function CompositionTM:huntLot(rec, CANDIDATES, CONSIDER, huntId, gap, key)
	local RAIDERS, DEFS, count = self.RAIDERS, self.ai.armygm.DEFS, 0
	for _, defId in ipairs(CANDIDATES) do
		if DEFS[defId].raider then
			count = count + 1
			RAIDERS[count] = defId
		end
	end
	Toolbox.ClearTail(RAIDERS, count)
	local RECORD = nil ---@type table?
	if count > 0 then
		self:heavyOf(RAIDERS)
		self:score(RAIDERS, CONSIDER)
		RECORD = self:draw(TOP)
	end
	local size = RECORD and math.max(math.ceil(gap / math.max(RECORD.UNIT.metalCost, 1)), LOT_MIN) or 0
	if DebugGM.BLACKBOX then
		local text = "event=lab key=%d blob=%d gap=%d unit=%s count=%d"
		local unit = RECORD and RECORD.UNIT.name or "none"
		DebugGM.BB(spGetGameFrame(), self.teamId, "hunt", string.format(text, key, huntId, gap, unit, size))
	end
	if RECORD then
		self:unreached(rec, "army", false)
		return RECORD.UNIT.defId, size
	end
	return nil
end

--the army of a lab of planes: its bombers when MilitaryTM wants a bomber (AirWant, order 77), and true; else its fighters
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
	if #BOMBERS > 0 and self.ai.militarytm:AirWant() == "bomber" then
		return BOMBERS, true
	end
	return self:fighters(labDefId, CANDIDATES), false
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

--order 62: the army of a lab of level 3, of its candidates in ArmyList.T3, the one the army has the least metal of,
--alive or in a lab (LabsTM:ArmyMetal), of two the lowest ID; a line t3 of the black box; nil if none listed
function CompositionTM:T3Unit(rec, CANDIDATES)
	local DEFS, labstm = self.ai.armygm.DEFS, self.ai.labstm
	local best, held = nil, math.huge ---@type integer?, number
	for _, defId in ipairs(CANDIDATES) do
		local metal = labstm:ArmyMetal(defId)
		if ArmyList.T3[DEFS[defId].name] and (metal < held or metal == held and defId < best) then
			best, held = defId, metal
		end
	end
	if best and DebugGM.BLACKBOX then
		local text = string.format("event=unit lab=%d name=%s held=%d", rec.id, DEFS[best].name, held)
		DebugGM.BB(Spring.GetGameFrame(), self.teamId, "t3", text)
	end
	return best
end

--order 53 (pandaro, a test): the unit of the army of a lab of bots from the list (ArmyList.UNITS), nil if none
--of its candidates is listed and reaches a target (reachOf): the vote. With the mobile antiair lacking (aaLack), the
--antiair of the lab that reaches, as before by its share. Else of the listed ones admitted the one the army has the
--least metal of, alive or in a lab (LabsTM:ArmyMetal), of two the cheapest: admitted when it costs at most the seconds
--of metal income where the cost of the vote ends (to of cost: 11 at level 1, T2_COST_TO at 2) and, of its kind, one
--(none of the team alive or in a lab), metal (the metal stored over ManagementTM.ENERGY_FULL of the storage), energy (so
--the energy, and fewer than one every ARMY_LIST_SNIPE units of the army). None admitted: the cheapest base
function CompositionTM:fromList(CANDIDATES, advanced)
	local LIST, DEFS = ArmyList.UNITS, self.ai.armygm.DEFS
	local antiair = self.aaLackPart > 0 and self:leastHeld(CANDIDATES, true, 0)
	if antiair then
		return antiair
	end
	local seconds = advanced and T2_COST_TO or LIST_SECONDS
	local best =
		self:leastHeld(CANDIDATES, false, seconds * math.max(self.ai.economytm:Now("metal", "income"), INCOME_LEAST))
	if best then
		return best
	end
	local cheapest, least = nil, math.huge ---@type integer?, number
	for _, defId in ipairs(CANDIDATES) do
		local UNIT = DEFS[defId]
		if LIST[UNIT.name] == "base" and self:reachOf(UNIT.mtype) > 0 and UNIT.metalCost < least then
			cheapest, least = defId, UNIT.metalCost
		end
	end
	return cheapest
end

--of the candidates that reach a target (reachOf), of the category antiair (antiair true), or listed (ArmyList) and
--admitted (listAdmits) with a cost of metal at most most: the one the army has the least metal of, of two the cheapest,
--then the lowest ID; nil if none
function CompositionTM:leastHeld(CANDIDATES, antiair, most)
	local DEFS, labstm, LIST = self.ai.armygm.DEFS, self.ai.labstm, ArmyList.UNITS
	local best, held, cost = nil, math.huge, math.huge ---@type integer?, number, number
	for _, defId in ipairs(CANDIDATES) do
		local UNIT = DEFS[defId]
		local kind = LIST[UNIT.name]
		local fit = antiair and UNIT.category == "antiair"
			or not antiair and kind and UNIT.metalCost <= most and self:listAdmits(defId, kind)
		if fit and self:reachOf(UNIT.mtype) > 0 then
			local metal = labstm:ArmyMetal(defId)
			if metal < held or metal == held and (UNIT.metalCost < cost or UNIT.metalCost == cost and defId < best) then
				best, held, cost = defId, metal, UNIT.metalCost
			end
		end
	end
	return best
end

--the unit of the list of this kind may be made now (fromList)
function CompositionTM:listAdmits(defId, kind)
	local RULE = ArmyList.RATIO[self.ai.armygm.DEFS[defId].name]
	if RULE and self:unitCount(RULE.short) < RULE.ratio * (self:unitCount(RULE.long) + 1) then
		return false --order 74: too few units of short range for one more of long
	end
	if kind == "base" then
		return true
	elseif kind == "one" then
		return self.ai.labstm:ArmyMetal(defId) <= 0
	end
	local resource = kind == "metal" and "metal" or "energy"
	local economytm = self.ai.economytm
	local storage = economytm:Now(resource, "storage")
	if storage <= 0 or economytm:Now(resource, "level") / storage <= ManagementTM.ENERGY_FULL then
		return false
	elseif kind == "metal" then
		return true
	end
	local DEFS, units, own = self.ai.armygm.DEFS, 0, 0
	for armyDefId, metal in pairs(self.ai.labstm.ARMY_METAL) do
		local count = metal / math.max(DEFS[armyDefId].metalCost, 1)
		units, own = units + count, own + (armyDefId == defId and count or 0)
	end
	return own + 1 <= units / ArmyList.SNIPE
end

--the units of these names, alive or in a lab (LabsTM:ArmyMetal over the cost)
function CompositionTM:unitCount(NAMES)
	local DEFS, labstm, count = self.ai.armygm.DEFS, self.ai.labstm, 0
	for defId, UNIT in pairs(DEFS) do
		for _, name in ipairs(NAMES) do
			if UNIT.name == name then
				count = count + labstm:ArmyMetal(defId) / math.max(UNIT.metalCost, 1)
			end
		end
	end
	return count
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
	return self:bestTower(self:towersOf(BUILDER, layer), layer)
end

--the best of the towers of CANDIDATES against the threat on the layer, and its record; nil if none (ChooseTower)
function CompositionTM:bestTower(CANDIDATES, layer)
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
		local plasma = tower and not PLASMA_ON and (UNIT.RANGE.G or 0) >= PLASMA_RANGE
		if UNIT and tower and not plasma and UNIT.DPS[layer] > 0 and UNIT.RANGE[layer] > 0 then
			LIST[#LIST + 1] = UNIT.defId
		end
	end
	BY_LAYER[layer] = LIST
	return LIST
end

--order 25: the tower of level 1 of a kind that a builder of type BUILDER makes on the layer, for the jobs of the static
--(BuildersTM:staticJob, the role support of STAI); of its towers on the layer by their metal cost (byCost): cheapest the
--first, middle the second, heavy the one before the last, dearest the last; light the best of ChooseTower among all but
--the two dearest (all with three or fewer). nil if none
function CompositionTM:TowerOf(BUILDER, layer, kind)
	local BY = self:byCost(BUILDER, layer)
	local ALL, n = BY.ALL, #BY.ALL
	if n == 0 then
		return nil
	elseif kind == "light" then
		return (self:bestTower(BY.LIGHT, layer))
	elseif kind == "cheapest" then
		return ALL[1]
	elseif kind == "middle" then
		return ALL[math.min(2, n)]
	elseif kind == "heavy" then
		return ALL[math.max(n - 1, 1)]
	end
	return ALL[n]
end

--the towers of towersOf by their metal cost, the cheapest first (of two, the lowest def ID), and the light ones; once a
--builder and a layer, with a line [SGO tactic] towers. Of an advanced builder (order 48) the tower of level 2 of its
--side too (FactionLists.t2tower), if it builds it and hits the layer: only here, so that towersOf and ChooseTower, of the
--orders and of the defence of the points, stay of level 1
function CompositionTM:byCost(BUILDER, layer)
	local BY_LAYER = self.BY_COST[BUILDER.defId] or {}
	self.BY_COST[BUILDER.defId] = BY_LAYER
	if BY_LAYER[layer] then
		return BY_LAYER[layer]
	end
	local DEFS, ALL, LIGHT, NAMES = self.ai.armygm.DEFS, {}, {}, {}
	for n, defId in ipairs(self:towersOf(BUILDER, layer)) do
		ALL[n] = defId
	end
	local FACTION = FactionLists[BUILDER.side] ---@type FactionList?
	local T2 = FACTION and (BUILDER.techLevel or 1) >= 2 and self.ai.armygm.UNITS[FACTION.t2tower] ---@type table?
	local builds = false
	for _, name in ipairs(T2 and BUILDER.BUILDS or {}) do
		builds = builds or name == FACTION.t2tower
	end
	if builds and T2.DPS[layer] > 0 and T2.RANGE[layer] > 0 then
		ALL[#ALL + 1] = T2.defId
	end
	table.sort(ALL, function(a, b)
		local costA, costB = DEFS[a].metalCost, DEFS[b].metalCost
		return costA < costB or costA == costB and a < b
	end)
	for n, defId in ipairs(ALL) do
		LIGHT[n] = (#ALL <= 3 or n <= #ALL - 2) and defId or nil
		NAMES[n] = DEFS[defId].name
	end
	BY_LAYER[layer] = { ALL = ALL, LIGHT = LIGHT }
	if DebugGM.LINES.tactic then
		local text = "[SGO tactic] team=%d towers builder=%s layer=%s by_cost=%s light=%d"
		Spring.Echo(string.format(text, self.ai.id, BUILDER.name, layer, table.concat(NAMES, ","), #LIGHT))
	end
	return BY_LAYER[layer]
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
	local enemyam = self.ai.enemyam
	enemyam:LayerParts(self.WEIGHTS)
	if air then
		local WEIGHTS = self.WEIGHTS
		WEIGHTS.G, WEIGHTS.A, WEIGHTS.S = 0, 1, 0
	end
	self.towerRange = enemyam:TowerRange()
	self.targetCount = 0
	for _, kind in ipairs({ "G", "S", "STATIC" }) do
		for _, BLOB in ipairs(self.ai.blobsam:Blobs(kind)) do
			self:addTarget(BLOB.POS.x, BLOB.POS.z)
		end
	end
	if self.targetCount == 0 then
		for teamId in pairs(enemyam.ENEMY_TEAMS) do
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

--the same of the mobile antiair: the part of the metal wanted (MilitaryTM:AAWant, order 63) that the army has not
function CompositionTM:aaLack()
	local militarytm = self.ai.militarytm ---@type table
	local want = militarytm.AAWant and militarytm:AAWant() or 0
	local metal = self.ai.labstm:AntiairMetal()
	self.aaLackPart = want > 0 and math.max(0, want - metal) / want or 0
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

--the lack of raiders, for a raider; what is not lacking, for the others; 1 for all with the raids off (MilitaryTM.RAIDS)
function INPUTS.raid(self, UNIT)
	if not MilitaryTM.RAIDS then
		return 1
	end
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

local function lowerDefId(a, b) --of two candidates as high, the lower unit def ID first
	return a.UNIT.defId < b.UNIT.defId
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
		local VALUES = RECORD.VALUES
		for k, C in ipairs(CONSIDER) do
			if RELATIVE[C.input] then
				VALUES[k] = Utility.OverBest(VALUES[k], BEST[C.input])
			end
		end
		RECORD.score = Utility.Score(RECORD, CONSIDER, 1)
	end
	Utility.Sort(self.RECORDS, self.recordCount, lowerDefId)
end

--one of the first top over 0, with a chance of its score to DRAW_POWER (Utility.Draw)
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
	local n = Utility.Draw(self.RECORDS, count, math.random(), "score", DRAW_POWER) ---@type integer
	return self.RECORDS[n]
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
	if why and DebugGM.LINES.composition then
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

local function unitName(RECORD)
	return RECORD.UNIT.name
end

--"[SGO composition] team=0 frame=3000 who=900:armlab chose=armpw score=0.62 top=armpw:0.62,armham:0.40,...
--why=dps:1.00>1.00,... purpose=army count=6 metal=54 enemy=G:1.00,A:0.00,S:0.00 towers=0 ms=0.120": the line of the
--choice (Utility.ChoiceLine)
function CompositionTM:writeLine(rec, purpose, RECORD, count, CONSIDER, ms)
	local WEIGHTS = self.WEIGHTS
	local more = string.format(
		"purpose=%s count=%d metal=%d enemy=G:%.2f,A:%.2f,S:%.2f towers=%d ms=%.3f",
		purpose,
		count,
		RECORD.UNIT.metalCost,
		WEIGHTS.G,
		WEIGHTS.A,
		WEIGHTS.S,
		self.towerRange,
		ms
	)
	local who, chose = rec.id .. ":" .. rec.UNIT.name, RECORD.UNIT.name
	local LIST, top = self.RECORDS, self.recordCount
	Spring.Echo(
		Utility.ChoiceLine(
			"composition",
			self.teamId,
			spGetGameFrame(),
			who,
			chose,
			RECORD,
			CONSIDER,
			LIST,
			top,
			unitName,
			nil,
			more
		)
	)
end
