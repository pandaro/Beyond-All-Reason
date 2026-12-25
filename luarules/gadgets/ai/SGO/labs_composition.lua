shard_include("toolbox")
shard_include("utility")
shard_include("debug_gm")

--which unit a lab makes for a lot of the army or of the scouts, and how many, methods of LabsTM: a utility on the data
--of the units of the purpose that the lab builds (LotsGM, ArmyGM), against what is known of the enemy (EnemyAM) and of the map
--(MapGM, ControlAM). labs_score.lua decides why a lot is made, labs_tm.lua orders it. Every consideration is a datum of the
--candidate passed through a curve of Utility; the score is their product, a consideration at 0 is a veto. The unit is
--drawn among the best TOP, each with a chance that grows with its score: not always the best one. Order 53 (a test): the
--army of the ground of the labs of bots from the fixed list of ArmyList (fromList)

--TEMPORARY, all the numbers: a first tuning, to be measured. dps, hp, speed and sight are over the best of the
--candidates of the lab (1 for the best); cost is the seconds of metal income that a unit costs; outrange is the range on
--the ground over the one of the towers seen; reach the part of the targets that the unit reaches from the lab; returns
--the part of the metal of the army of the team, alive or in a lab, that is of the unit: the more, the less it is wanted.
--The army of an advanced lab (army2, order 33): cost from T2_COST_FROM to T2_COST_TO seconds of income, the rest as army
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
		--the mobile antiair while the team lacks it (T81): lack, for an antiair, and 1 - lack for the others; lack is the
		--part of the metal of antiair that MilitaryTM wants (AAWant: a part of the gunships of the enemy seen) that the
		--army has not: 1 with none, 0 with enough or with no demand. Twice the score of the others with none and the
		--demand, half with enough of it
		{ input = "aa", curve = "linear", from = 0, to = 1, floor = 0.5 },
		--bigger units once we know who is there and where (T79): 1 - HEAVY * known * (1 - metal over the dearest
		--candidate), known of MilitaryTM (0 to 1); 1 for a raider and with known 0
		{ input = "heavy", curve = "linear", from = 0, to = 1 },
	},
	scout = {
		{ input = "speed", curve = "linear", from = 0, to = 1, floor = 0.3 },
		{ input = "sight", curve = "linear", from = 0, to = 1, floor = 0.5 },
		{ input = "cost", curve = "inverse", from = 2, to = 6, floor = 0.3 },
		{ input = "reach", curve = "linear", from = 0, to = 0.5 },
	},
}
CONSIDERATIONS.army2 = {}
for n, C in ipairs(CONSIDERATIONS.army) do
	CONSIDERATIONS.army2[n] = C.input ~= "cost" and C
		or { input = "cost", curve = "inverse", from = T2_COST_FROM, to = T2_COST_TO, floor = C.floor }
end
LabsTM.CONSIDERATIONS = CONSIDERATIONS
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
--order 95: the part of the metal of the army of the team, alive or in a lab, that is of mobile artillery (artilleryUnit)
local ARTILLERY_SHARE = 0.15 --@tune 0.05 0.25
local LAYERS = { "G", "A", "S" } ---@type string[] of the mobile enemies, as EnemyAM counts them

local spGetUnitPosition = Spring.GetUnitPosition
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetGameFrame = Spring.GetGameFrame

function LabsTM:initComposition()
	self.RECORDS = {} ---@type table[] the candidates of the last choice, scored, the highest first
	self.recordCount = 0 ---@type integer
	self.LAYER_PARTS = { G = 1, A = 0, S = 0 } ---@type table<string, number> layer -> part of the mobile enemies there
	self.BEST = {} ---@type table<string, number> input -> the best of the candidates
	self.TARGETS = {} ---@type number[] x, z of the targets of the reach, in a row
	self.targetCount = 0 ---@type integer
	self.REACH = {} ---@type table<string, number?> mtype -> the part of the targets it reaches, for the last choice
	self.towerRange = 0 ---@type number the range on the ground of the towers seen, by their metal; 0 if none
	---@type table<integer, table<string, string|false>?> lab unit ID -> purpose -> why it has no candidate, false if it has
	self.UNREACHED = {}
	self.FIGHTER_PLANES = {} ---@type table<integer, integer[]> lab def ID of planes -> its army that shoots planes
	self.BOMBERS = {} ---@type table<integer, integer[]> lab def ID of planes -> its bombers
	self.aaLackPart = 0 ---@type number the part of the mobile antiair wanted that the army has not, at the last choice
	self.heavyWeight, self.mostMetal = 0, 1 ---@type number, number of heavy: HEAVY * known, the dearest candidate
	self.RAIDERS = {} ---@type integer[] the raiders of the candidates, for a lot of a leak (order 84)
end

-- what labs_tm.lua asks

--the candidates of the purpose that the lab makes, and true if they are the army for a lab without scouts (corlab and
--leglab): then the scout is the cheapest of its army (the user), one a lot
function LabsTM:Candidates(labDefId, purpose)
	local lotsgm = self.ai.lotsgm
	local CANDIDATES = lotsgm:Candidates(labDefId, purpose)
	if purpose == "scout" and (not CANDIDATES or #CANDIDATES == 0) then
		return lotsgm:Candidates(labDefId, "army"), true
	end
	return CANDIDATES, false
end

--the unit def ID of a lot of a purpose that is not composed (builder, rez) for the lab of labDefId, and one: the first of
--the candidates of LotsGM, the cheapest; nil if the lab builds none
function LabsTM:Builder(labDefId, purpose)
	local CANDIDATES = self.ai.lotsgm:Candidates(labDefId, purpose)
	return CANDIDATES and CANDIDATES[1], 1
end

--the unit def ID and the number of units of a lot of the purpose (army or scout) for the lab (a record of LABS); nil if
--the lab builds none of the purpose, or none that reaches a target or hits the enemies seen. Order 84: a lot of the army
--of the ground for the gap of a leak (leakLot) has the id of its blob too
function LabsTM:Choose(rec, purpose)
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
	self:lookAround(labX, labZ, air and not bombers)
	local leakId, gap, key = nil, 0, 0 ---@type integer?, number, integer
	if purpose == "army" and not air then
		leakId, gap, key = self.ai.tactictm:LeakGap()
	end
	if leakId then
		local defId, count = self:leakLot(rec, CANDIDATES, CONSIDER, leakId, gap, key)
		if defId then
			return defId, count, leakId
		end
	end
	local artillery = purpose == "army" and not air and self:artilleryUnit(CANDIDATES, advanced)
	if artillery then
		self:unreached(rec, purpose, false)
		return artillery, 1
	end
	local listed = purpose == "army" and not air and ArmyList.ON and self:fromList(CANDIDATES, advanced)
	if listed then
		self:unreached(rec, purpose, false)
		return listed, self:CountOf(self.ai.armygm.DEFS[listed])
	end
	self:heavyOf(CANDIDATES)
	self:scoreUnits(CANDIDATES, CONSIDER)
	local RECORD = self:draw(TOP)
	if not RECORD then
		self:unreached(rec, purpose, self:reachesAny() and "hits" or "reaches")
		return nil
	end
	self:unreached(rec, purpose, false)
	local count = self:CountOf(RECORD.UNIT)
	if DebugGM.LINES.compositionStats then
		self:unitLine(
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
--if they are the fast ones, the raiders): with the gap of a leak (TacticTM:LeakGap), the lot is of the raiders of the
--candidates only (UNIT.raider of ArmyGM: the others have a veto), scored and drawn as every lot, as many as the gap in
--metal over the cost of one (LOT_MIN at least, no LOT_MAX). A line "[SGO bb] <frame> <team> leak event=lab key=-3
--blob=12 gap=380 unit=armflash count=4"; with no raider scored, unit=none count=0 and nil: the lot as before
function LabsTM:leakLot(rec, CANDIDATES, CONSIDER, leakId, gap, key)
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
		self:scoreUnits(RAIDERS, CONSIDER)
		RECORD = self:draw(TOP)
	end
	local size = RECORD and math.max(math.ceil(gap / math.max(RECORD.UNIT.metalCost, 1)), LOT_MIN) or 0
	if DebugGM.BLACKBOX then
		local text = "event=lab key=%d blob=%d gap=%d unit=%s count=%d"
		local unit = RECORD and RECORD.UNIT.name or "none"
		DebugGM.BB(spGetGameFrame(), self.teamId, "leak", string.format(text, key, leakId, gap, unit, size))
	end
	if RECORD then
		self:unreached(rec, "army", false)
		return RECORD.UNIT.defId, size
	end
	return nil
end

--the army of a lab of planes: its bombers when MilitaryTM wants a bomber (AirWant, order 77), and true; else its fighters
function LabsTM:airArmy(labDefId, CANDIDATES)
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
	return self:fighterPlanes(labDefId, CANDIDATES), false
end

--the army of a lab of planes is mostly fighters (the user, T63c): the planes of its army that shoot planes more than the
--ground; all of its army if none. Once a lab
function LabsTM:fighterPlanes(labDefId, CANDIDATES)
	local LIST = self.FIGHTER_PLANES[labDefId]
	if not LIST then
		LIST = {}
		for _, defId in ipairs(CANDIDATES) do
			local UNIT = self.ai.armygm.DEFS[defId] ---@type table
			if UNIT.mtype == "air" and UNIT.DPS.A > 0 and UNIT.DPS.A >= UNIT.DPS.G then
				LIST[#LIST + 1] = defId
			end
		end
		LIST = #LIST > 0 and LIST or CANDIDATES
		self.FIGHTER_PLANES[labDefId] = LIST
	end
	return LIST
end

--order 62: the army of a lab of level 3, of its candidates in ArmyList.T3, the one the army has the least metal of,
--alive or in a lab (ArmyMetal), of two the lowest ID; a line t3 of the black box; nil if none listed
function LabsTM:T3Unit(rec, CANDIDATES)
	local DEFS = self.ai.armygm.DEFS
	local best, held = nil, math.huge ---@type integer?, number
	for _, defId in ipairs(CANDIDATES) do
		local metal = self.ai.alliesam:ArmyMetal(self.teamId, defId)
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

--the metal a unit of the army may cost: the seconds of metal income where the cost of the vote ends (to of cost: 11 at
--level 1, T2_COST_TO at 2)
function LabsTM:mostCost(advanced)
	local seconds = advanced and T2_COST_TO or LIST_SECONDS
	return seconds * math.max(self.ai.economytm:Now("metal", "income"), INCOME_LEAST)
end

--order 95: the mobile artillery (TacticTM:Artillery) that the lab makes now, whether the lab votes or has the
--list; nil if none. One that reaches a target, of a cost admitted (mostCost), with which the artillery is at most
--ARTILLERY_SHARE of the metal of the army: so never before the army it stands with. Not while the mobile antiair
--lacks (aaLack), nor in a lot of a leak, nor with no tower to outrange (TacticTM:TowerReach). Of more, the one the army
--has the least metal of (leastHeld)
function LabsTM:artilleryUnit(CANDIDATES, advanced)
	local range = self.ai.tactictm:TowerReach()
	if not range then
		return nil
	end
	local held, army = self.ai.alliesam:ArtilleryMetal(self.teamId, range)
	local room = (ARTILLERY_SHARE * army - held) / (1 - ARTILLERY_SHARE) --the metal of one with which it is the share
	if room <= 0 or self.aaLackPart > 0 then
		return nil
	end
	return self:leastHeld(CANDIDATES, "artillery", math.min(room, self:mostCost(advanced)))
end

--order 53 (pandaro, a test): the unit of the army of a lab of bots from the list (ArmyList.UNITS), nil if none
--of its candidates is listed and reaches a target (reachOf): the vote. With the mobile antiair lacking (aaLack), the
--antiair of the lab that reaches, as before by its share. Else of the listed ones admitted the one the army has the
--least metal of, alive or in a lab (ArmyMetal), of two the cheapest: admitted when it costs at most mostCost and, of its
--kind, one (none of the team alive or in a lab), metal (the metal stored over ManagementTM.ENERGY_FULL of the storage),
--energy (so the energy, and at most one every ArmyList.SNIPE units of the army). None admitted: the cheapest base
function LabsTM:fromList(CANDIDATES, advanced)
	local LIST, DEFS = ArmyList.UNITS, self.ai.armygm.DEFS
	local antiair = self.aaLackPart > 0 and self:leastHeld(CANDIDATES, "antiair", 0)
	if antiair then
		return antiair
	end
	local best = self:leastHeld(CANDIDATES, "list", self:mostCost(advanced))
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

--of the candidates that reach a target (reachOf), the ones wanted: antiair, of the category; list, listed (ArmyList) and
--admitted (listAdmits); artillery, listed or not, if admitted, but with no wait for the metal full (kind metal), as its
--share is its limit; the last two of a cost of metal at most most. The one the army has the least metal of, of two the
--cheapest, then the lowest ID; nil if none
function LabsTM:leastHeld(CANDIDATES, want, most)
	local DEFS, LIST = self.ai.armygm.DEFS, ArmyList.UNITS
	local best, held, cost = nil, math.huge, math.huge ---@type integer?, number, number
	for _, defId in ipairs(CANDIDATES) do
		local UNIT = DEFS[defId]
		local kind = LIST[UNIT.name]
		local fit = false
		if want == "antiair" then
			fit = UNIT.category == "antiair"
		elseif UNIT.metalCost <= most and want == "artillery" then
			fit = self.ai.tactictm:Artillery(UNIT) and (not kind or kind == "metal" or self:listAdmits(defId, kind))
		elseif UNIT.metalCost <= most then
			fit = kind and self:listAdmits(defId, kind)
		end
		if fit and self:reachOf(UNIT.mtype) > 0 then
			local metal = self.ai.alliesam:ArmyMetal(self.teamId, defId)
			if metal < held or metal == held and (UNIT.metalCost < cost or UNIT.metalCost == cost and defId < best) then
				best, held, cost = defId, metal, UNIT.metalCost
			end
		end
	end
	return best
end

--the unit of the list of this kind may be made now (fromList)
function LabsTM:listAdmits(defId, kind)
	local RULE = ArmyList.RATIO[self.ai.armygm.DEFS[defId].name]
	if RULE and self:unitCount(RULE.short) < RULE.ratio * (self:unitCount(RULE.long) + 1) then
		return false --order 74: too few units of short range for one more of long
	end
	if kind == "base" then
		return true
	elseif kind == "one" then
		return self.ai.alliesam:ArmyMetal(self.teamId, defId) <= 0
	end
	local resource = kind == "metal" and "metal" or "energy"
	if self.ai.economytm:Part(resource, 0) <= ManagementTM.ENERGY_FULL then
		return false
	elseif kind == "metal" then
		return true
	end
	local DEFS, units, own = self.ai.armygm.DEFS, 0, 0
	for armyDefId, metal in pairs(self.ai.alliesam:ArmyByUnit(self.teamId)) do
		local count = metal / math.max(DEFS[armyDefId].metalCost, 1)
		units, own = units + count, own + (armyDefId == defId and count or 0)
	end
	return own + 1 <= units / ArmyList.SNIPE
end

--the units of these names, alive or in a lab (ArmyMetal over the cost)
function LabsTM:unitCount(NAMES)
	local UNITS, count = self.ai.armygm.UNITS, 0 ---@type table<string, table?>, number
	for _, name in ipairs(NAMES) do
		local UNIT = UNITS[name]
		if UNIT then
			count = count + self.ai.alliesam:ArmyMetal(self.teamId, UNIT.defId) / math.max(UNIT.metalCost, 1)
		end
	end
	return count
end

function LabsTM:cheapest(CANDIDATES) --the unit def ID of the one with the least metal; of two, the lowest ID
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

function LabsTM:CountOf(UNIT) --the units of a lot: LOT_METAL over the cost of one, between LOT_MIN and LOT_MAX
	local count = math.floor(LOT_METAL / math.max(UNIT.metalCost, 1) + 0.5)
	return math.min(math.max(count, LOT_MIN), LOT_MAX)
end

-- what the enemy is

--the part of the mobile enemies in every layer (all in the air for the fighters of a lab of planes, air), the towers
--seen, and the targets: the enemies and the buildings seen and the points of ControlAM contested; the starts of the
--enemies if nothing is seen
function LabsTM:lookAround(labX, labZ, air)
	self.labX, self.labZ = labX, labZ
	local enemyam = self.ai.enemyam
	enemyam:LayerParts(self.LAYER_PARTS)
	if air then
		local PARTS = self.LAYER_PARTS
		PARTS.G, PARTS.A, PARTS.S = 0, 1, 0
	end
	self.towerRange = enemyam:TowerRange()
	self.targetCount = 0
	for _, kind in ipairs({ "G", "S", "STATIC" }) do
		for _, BLOB in ipairs(self.ai.enemyam:Blobs(kind)) do
			self:addTarget(BLOB.POS.x, BLOB.POS.z)
		end
	end
	if self.targetCount == 0 then
		for teamId in pairs(enemyam.ENEMY_TEAMS) do
			local x, _, z = spGetTeamStartPosition(teamId)
			if x and x >= 0 and not enemyam.DEAD[teamId] then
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
	self:aaLack()
end

--the part of the metal of mobile antiair wanted (MilitaryTM:AAWant, order 63) that the army has not
function LabsTM:aaLack()
	local militarytm = self.ai.militarytm ---@type table
	local want = militarytm.AAWant and militarytm:AAWant() or 0
	local metal = self.ai.alliesam:AntiairMetal(self.teamId)
	self.aaLackPart = want > 0 and math.max(0, want - metal) / want or 0
end

function LabsTM:heavyOf(CANDIDATES) --for heavy: what we know, and the metal of the dearest candidate
	local militarytm, DEFS = self.ai.militarytm, self.ai.armygm.DEFS ---@type table, table
	self.heavyWeight = HEAVY * (militarytm.Known and militarytm:Known() or 0)
	self.mostMetal = 1
	for _, defId in ipairs(CANDIDATES) do
		self.mostMetal = math.max(self.mostMetal, DEFS[defId].metalCost)
	end
end

function LabsTM:addTarget(x, z)
	local n = self.targetCount + 1
	self.TARGETS[2 * n - 1], self.TARGETS[2 * n], self.targetCount = x, z, n
end

function LabsTM:reachOf(mtype) --the part of the targets that the mtype reaches from the lab, once a choice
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

local UNIT_INPUTS = {} ---@type table<string, fun(self: table, UNIT: table): number>

function UNIT_INPUTS.dps(self, UNIT) --per metal, on the layers by the part of the enemies there
	local PARTS, DPS_METAL = self.LAYER_PARTS, UNIT.DPS_METAL
	local dps = 0 ---@type number
	for _, layer in ipairs(LAYERS) do
		dps = dps + PARTS[layer] * DPS_METAL[layer]
	end
	return dps
end

function UNIT_INPUTS.hp(_, UNIT)
	return UNIT.hpMetal
end

function UNIT_INPUTS.speed(_, UNIT)
	return UNIT.speed
end

function UNIT_INPUTS.sight(_, UNIT)
	return UNIT.sightDistance
end

function UNIT_INPUTS.cost(self, UNIT)
	return UNIT.metalCost / math.max(self.ai.economytm:Now("metal", "income"), INCOME_LEAST)
end

function UNIT_INPUTS.outrange(self, UNIT)
	return self.towerRange > 0 and UNIT.RANGE.G / self.towerRange or NO_TOWERS
end

function UNIT_INPUTS.reach(self, UNIT)
	return self:reachOf(UNIT.mtype)
end

function UNIT_INPUTS.returns(self, UNIT) --the part of the metal of the army that is of the unit; 0 without an army
	local metal, total = self.ai.alliesam:ArmyMetal(self.teamId, UNIT.defId)
	return total > 0 and metal / total or 0
end

function UNIT_INPUTS.aa(self, UNIT) --the lack of mobile antiair, for one; what is not lacking, for the others
	return UNIT.category == "antiair" and self.aaLackPart or 1 - self.aaLackPart
end

function UNIT_INPUTS.heavy(self, UNIT) --1 - HEAVY * known * (1 - its metal over the dearest candidate); 1 for a raider
	if UNIT.raider then
		return 1
	end
	return 1 - self.heavyWeight * (1 - UNIT.metalCost / self.mostMetal)
end

LabsTM.UNIT_INPUTS = UNIT_INPUTS

--the inputs that are over the best of the candidates
---@type table<string, boolean>
local RELATIVE = { dps = true, hp = true, speed = true, sight = true }

-- the choice

function LabsTM:record(n) --the record of the n-th candidate, made once and used again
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
function LabsTM:scoreUnits(CANDIDATES, CONSIDER)
	local DEFS, BEST = self.ai.armygm.DEFS, self.BEST
	for _, C in ipairs(CONSIDER) do
		BEST[C.input] = 0
	end
	for n, defId in ipairs(CANDIDATES) do
		local RECORD = self:record(n)
		RECORD.UNIT = DEFS[defId]
		for k, C in ipairs(CONSIDER) do
			local value = UNIT_INPUTS[C.input](self, RECORD.UNIT)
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
function LabsTM:draw(top)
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

function LabsTM:reachesAny() --some candidate of the last choice reaches a target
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
function LabsTM:unreached(rec, purpose, why)
	local LAB = self.UNREACHED[rec.id] or {}
	self.UNREACHED[rec.id] = LAB
	if LAB[purpose] == why then
		return
	end
	LAB[purpose] = why
	if why and DebugGM.LINES.composition then
		local PARTS = self.LAYER_PARTS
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
				PARTS.G,
				PARTS.A,
				PARTS.S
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
function LabsTM:unitLine(rec, purpose, RECORD, count, CONSIDER, ms)
	local PARTS = self.LAYER_PARTS
	local more = string.format(
		"purpose=%s count=%d metal=%d enemy=G:%.2f,A:%.2f,S:%.2f towers=%d ms=%.3f",
		purpose,
		count,
		RECORD.UNIT.metalCost,
		PARTS.G,
		PARTS.A,
		PARTS.S,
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
