shard_include("toolbox")
shard_include("debug_gm")

DamageAM = class(Module) --where the units of the ally team are hit (DAMAGE), and where they hit (DEALT)

local LAYERS = Toolbox.LAYERS ---@type string[]
local DECAY_FRAMES = 300 --@tune 150 600 a cell fades every 10 seconds
local DECAY = 0.9 --@tune 0.45 1 what is left of it; with math.floor it reaches 0
local CHANNEL = DebugGM.CHANNELS.damageam ---@type integer of the drawings
--order 46, the black box only, no choice reads it: for every team of SGO and every type of tower of the ground of
--its (category turret, a range on the ground), the damage dealt in metal (dealt) and the metal of its towers finished
--(UnitBuilt), both halved every WORTH_HALF_LIFE frames, so the sums follow the game; a line towerworth a minute for each
local WORTH_HALF_LIFE = 5400 --@tune 2700 10800
--order 49, to look at only (pandaro), no choice reads it: DEALT, the twin of DAMAGE, the damage dealt by the alliance to
--the enemies in metal, in the cell of the unit hit by its layer, fading the same; tower, of it, the part by the towers of
--the ground of the alliance. With the black box, the damage dealt by every tower of the ground of a team of SGO since it
--was finished: a line towerdealt when it dies, and at the end for the ones alive (GameEnd, or END_FRAMES before the
--frame of quitforce: the timed games end with no event)
local END_FRAMES = 100
--order 144, the black box only, no choice reads it: who hits what (pairHit). Every minute a line pair for each pair with
--damage in it, both ways: the team and the type that hit, the team and the type hit, the damage in metal (metalOf)
--order 146, 8, the black box only, no choice reads it: the same hits, of who is known, by the type of ours since the start of
--the game, with the metal spent by the alliance on it (TRADES, TradeOf): not the units given nor the ones resurrected
local UNKNOWN = "from=-1 by=?" --who hit is not known: it died before its shot arrived

local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetUnitHealth = Spring.GetUnitHealth

function DamageAM:Name()
	return "DamageAM"
end

function DamageAM:internalName()
	return "damageam"
end

function DamageAM:Scope()
	return "ally"
end

--the damage in metal, by the layer of the units hit; tower: of it, the one by our towers (DEALT)
local function resetCell(CELL)
	CELL.frame = 0 --of the first hit, then of the last fading
	for _, layer in ipairs(LAYERS) do
		CELL[layer] = 0
	end
	CELL.tower = 0
end

local function isTower(UNIT) --a tower of the ground: category turret, a range on the ground
	return UNIT ~= nil and UNIT.isImmobile == true and UNIT.category == "turret" and (UNIT.RANGE.G or 0) > 0
end

function DamageAM:Init()
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.DAMAGE = self.ai.gridgm:NewLayer(resetCell)
	self.DEALT = self.ai.gridgm:NewLayer(resetCell)
	--the black box: the towers of the ground of the teams of SGO finished, unitID -> team, defID, i, frame, dealt
	self.TOWERS = {} ---@type table<integer, table?>
	self.quitFrame = DebugGM.QuitFrame() ---@type integer?
	self.endDone = false ---@type boolean the lines towerdealt of the end written
	--the black box (DebugGM.BLACKBOX): of our units, the frame of the last line hit and the unit of ArmyGM that hit
	--last (false if unknown); of the enemies, the team of ours that hit last
	self.HIT_LINE, self.HIT_BY, self.DEALER = {}, {}, {} ---@type table<integer, integer?>, table<integer, table|false|nil>, table<integer, integer?>
	self.HIT_ID = {} ---@type table<integer, integer?> of our units: the unit ID of who hit last, nil if unknown (line lost)
	self.HIT_FRAME = {} ---@type table<integer, integer?> of our units: the frame of the last hit (line lost)
	self.DESTROYED = {} ---@type table<integer, table?> of the enemies: count, metal of what they hit last (Destroyed)
	self.DEALER_DEF = {} ---@type table<integer, integer?> of the enemies: the unit def ID of ours that hit last
	--of our units hit last by a building: 1 if its blob had units seen (KNOWN.count) at the hit, else 0 (line lost)
	self.HIT_KNOWN = {} ---@type table<integer, integer?>
	self.WORTH = {} ---@type table<integer, table<integer, table>> team -> unit def ID -> dealt, spent, frame (worthOf)
	self.worthFrame = 0 ---@type integer the frame of the last lines towerworth
	--the damage in metal of the minute pairMinute: a team of ours (-1: an enemy hit by who is not known) -> the pair as
	--the line pair says it -> metal
	self.PAIRS, self.pairMinute = {}, 0 ---@type table<integer, table<string, number>>, integer
	--the black box: the unit def ID of ours -> dealt and taken (the one of the enemy -> metal), spent (tradeOf)
	self.TRADES = {} ---@type table<integer, table?>
end

function DamageAM:Update()
	self:fade(self.DAMAGE)
	self:fade(self.DEALT)
	self:DrawDebug()
	self:worthLines()
	self:pairLines(math.floor(self.game:Frame() / Toolbox.MINUTE))
	if self.quitFrame and self.game:Frame() >= self.quitFrame - END_FRAMES then
		self:towersEnd()
	end
end

function DamageAM:GameEnd()
	self:towersEnd()
end

-- what the others ask

--the metal lost by the alliance in the cell i, all the layers of DAMAGE, as it has faded till now
function DamageAM:LostAt(i)
	local CELL = self.DAMAGE:GetMarked(i)
	return CELL and CELL.G + CELL.A + CELL.S or 0
end

function DamageAM:LostNear(i) --in it and in the cells around it
	local metal = self:LostAt(i)
	for _, j in ipairs(self.ai.gridgm.NEIGHBOURS[i]) do
		metal = metal + self:LostAt(j)
	end
	return metal
end

--what the type defID of ours has done so far, with the black box: dealt and taken (unit def ID of the enemy -> damage in
--metal) and spent, the metal of the ones that the alliance has made; nil if nothing. Read only
function DamageAM:TradeOf(defID)
	return self.TRADES[defID]
end

-- the events

function DamageAM:UnitDamaged(unit, attacker, damage)
	if DebugGM.BLACKBOX then
		self:pairHit(unit, attacker, damage)
	end
	if unit:AllyTeam() == self.ai.allyId then
		self:received(unit, attacker, damage)
	elseif attacker and attacker:AllyTeam() == self.ai.allyId then
		self:dealt(unit, damage, attacker)
	end
end

--for the black box: a unit of ours lost, or an enemy that we hit last killed; a tower of ours, its line towerdealt
function DamageAM:UnitDead(unit)
	if DebugGM.BLACKBOX then
		self:bbDead(unit:ID())
	end
	if self.TOWERS[unit:ID()] then
		self:towerLine(unit:ID(), "dead")
		self.TOWERS[unit:ID()] = nil
	end
end

function DamageAM:received(unit, attacker, damage)
	if not self:isHit(attacker, damage) then
		return
	end
	local unitID = unit:ID()
	local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unitID)] ---@type table?
	if not UNIT or UNIT.category == "object" then
		return
	end
	local x, _, z = spGetUnitPosition(unitID)
	local attackerDef = attacker and spGetUnitDefID(attacker:ID()) ---@type integer?
	if attacker and self.ai.enemyam then
		self.ai.enemyam:UnknownHit(attacker:ID(), attacker:Team(), attackerDef, unit:Team(), x, z)
		if UNIT.isImmobile or UNIT.isBuilder and UNIT.category ~= "rez" then --a rez goes with the army
			self.ai.enemyam:Struck(attacker:ID(), unit:Team())
		end
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return
	end
	local metal = self:metalOf(UNIT, unitID, damage:Damage())
	local layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	self:addTo(self.DAMAGE, i, layer, metal)
	local ATTACKER = attackerDef and self.ai.armygm.DEFS[attackerDef] ---@type table?
	if DebugGM.BLACKBOX then
		self.HIT_KNOWN[unitID] = ATTACKER and ATTACKER.isImmobile and self:towerKnown(attacker:ID()) or nil
		self:bbHit(unitID, unit:Team(), UNIT, x, z, ATTACKER or false, attacker and attacker:ID(), damage:Damage())
	end
end

function DamageAM:dealt(unit, damage, attacker) --by us to an enemy
	local weapon, enemyam = damage:DamageType(), self.ai.enemyam ---@type integer?, table?
	if damage.paralyzer or not weapon or weapon < 0 or not (enemyam and enemyam.ENEMY_TEAMS[unit:Team()]) then
		return
	end
	local unitID = unit:ID()
	local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unitID)] ---@type table?
	if not UNIT or UNIT.category == "object" then
		return
	end
	local x, _, z = spGetUnitPosition(unitID)
	local metal = self:metalOf(UNIT, unitID, damage:Damage())
	local attackerID = attacker:ID()
	local defID = spGetUnitDefID(attackerID)
	local tower = isTower(defID and self.ai.armygm.DEFS[defID])
	local i = x and self.ai.gridgm:RawPosToIndex(x, z)
	if i then
		local CELL = self:addTo(self.DEALT, i, Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i)), metal)
		CELL.tower = CELL.tower + (tower and metal or 0)
	end
	local TOWER = self.TOWERS[attackerID]
	if TOWER then
		TOWER.dealt = TOWER.dealt + metal
	end
	if DebugGM.BLACKBOX then
		local team = attacker:Team()
		self.DEALER[unitID], self.DEALER_DEF[unitID] = team, defID
		enemyam:BBResponse(unitID, UNIT)
		local WORTH = self:worthOf(team, defID)
		if WORTH then
			WORTH.dealt = WORTH.dealt + metal
		end
	end
end

--a tower of the ground of ours finished: its metal (towerworth), and it is counted for its line towerdealt
function DamageAM:UnitBuilt(unit, unitDefId, teamId)
	if DebugGM.BLACKBOX and unit:AllyTeam() == self.ai.allyId then
		self:tradeSpent(unit:ID(), unitDefId)
	end
	local WORTH = DebugGM.BLACKBOX and self:worthOf(teamId, unitDefId)
	if WORTH then
		WORTH.spent = WORTH.spent + self.ai.armygm.DEFS[unitDefId].metalCost
		local x, _, z = spGetUnitPosition(unit:ID())
		local i = x and self.ai.gridgm:RawPosToIndex(x, z) or 0
		self.TOWERS[unit:ID()] = { team = teamId, defID = unitDefId, i = i, frame = self.game:Frame(), dealt = 0 }
	end
end

--the sums of towerworth of a tower of the ground of a team of SGO, halved up to now; nil for another unit or team
function DamageAM:worthOf(team, defID)
	local UNIT = defID and self.ai.armygm.DEFS[defID] ---@type table?
	local tower = UNIT and UNIT.isImmobile and UNIT.category == "turret" and (UNIT.RANGE.G or 0) > 0
	if not tower or not team or not DebugGM.TeamAI(self.ai, team) then
		return nil
	end
	local frame, BY_TEAM = self.game:Frame(), self.WORTH[team] or {}
	self.WORTH[team] = BY_TEAM
	local WORTH = BY_TEAM[defID] or { dealt = 0, spent = 0, frame = frame }
	BY_TEAM[defID] = WORTH
	local fade = 0.5 ^ ((frame - WORTH.frame) / WORTH_HALF_LIFE)
	WORTH.dealt, WORTH.spent, WORTH.frame = WORTH.dealt * fade, WORTH.spent * fade, frame
	return WORTH
end

--"[SGO bb] <frame> <team> towerworth def=armllt dealt=1200 spent=850 ratio=1.41" a minute, for every team and tower
--with something counted (ratio - with nothing spent)
function DamageAM:worthLines()
	local frame = self.game:Frame()
	if not DebugGM.BLACKBOX or frame < self.worthFrame + Toolbox.MINUTE then
		return
	end
	self.worthFrame = frame
	local DEFS = self.ai.armygm.DEFS
	for team, BY_TEAM in pairs(self.WORTH) do
		for defID in pairs(BY_TEAM) do
			local WORTH = self:worthOf(team, defID) ---@cast WORTH table
			local ratio = WORTH.spent > 0 and string.format("%.2f", WORTH.dealt / WORTH.spent) or "-"
			local text = "def=%s dealt=%d spent=%d ratio=%s"
			text = string.format(text, DEFS[defID].name, WORTH.dealt, WORTH.spent, ratio)
			DebugGM.BB(frame, team, "towerworth", text)
		end
	end
end

-- the black box

--a hit of the alliance on an enemy or of an enemy on the alliance, by a weapon, not a paralysis, in the sums of the pairs
function DamageAM:pairHit(unit, attacker, damage)
	local weapon, team, unitID, enemyam = damage:DamageType(), unit:Team(), unit:ID(), self.ai.enemyam
	local ours = unit:AllyTeam() == self.ai.allyId
	if damage.paralyzer or not weapon or weapon < 0 or not ours and not (enemyam and enemyam.ENEMY_TEAMS[team]) then
		return
	elseif attacker and ours == (attacker:AllyTeam() == self.ai.allyId) then --a hit of our own side, or between enemies
		return
	end
	local DEFS = self.ai.armygm.DEFS
	local UNIT = DEFS[spGetUnitDefID(unitID)] ---@type table?
	local metal = UNIT and UNIT.category ~= "object" and self:metalOf(UNIT, unitID, damage:Damage()) or 0
	if metal == 0 then
		return
	end
	self:pairLines(math.floor(self.game:Frame() / Toolbox.MINUTE))
	local ATTACKER = attacker and DEFS[spGetUnitDefID(attacker:ID())] ---@type table?
	local by = ATTACKER and string.format("from=%d by=%s", attacker:Team(), ATTACKER.name) or UNKNOWN
	local pair = string.format("%s to=%d def=%s", by, team, UNIT.name)
	local side = ours and team or attacker and attacker:Team() or -1
	local SUMS = self.PAIRS[side] or {}
	self.PAIRS[side] = SUMS
	SUMS[pair] = (SUMS[pair] or 0) + metal
	if ATTACKER then
		local TRADE = self:tradeOf(ours and UNIT.defId or ATTACKER.defId)
		local BY_FOE, foe = ours and TRADE.taken or TRADE.dealt, ours and ATTACKER.defId or UNIT.defId
		BY_FOE[foe] = (BY_FOE[foe] or 0) + metal
	end
end

function DamageAM:tradeOf(defID) --of TRADES, a new one if it is not there
	local TRADE = self.TRADES[defID] or { dealt = {}, taken = {}, spent = 0 }
	self.TRADES[defID] = TRADE
	return TRADE
end

function DamageAM:tradeSpent(unitID, defID) --a unit of the alliance finished: its metal, if it was made
	local UNIT, alliesam = self.ai.armygm.DEFS[defID], self.ai.alliesam ---@type table?, table?
	local CARD = alliesam and alliesam:Unit(unitID) ---@type table?
	if UNIT and CARD and not CARD.given and not CARD.whole then
		local TRADE = self:tradeOf(defID)
		TRADE.spent = TRADE.spent + UNIT.metalCost
	end
end

--"[SGO bb] <frame> <team of ours> pair minute=12 from=0 by=armham to=3 def=corak metal=85.2": the ones of the minute that
--was counted, when another one begins (minute: the one of now, nil at the end)
function DamageAM:pairLines(minute)
	if minute == self.pairMinute then
		return
	end
	for team, SUMS in pairs(self.PAIRS) do
		for pair, metal in pairs(SUMS) do
			local text = string.format("minute=%d %s metal=%.1f", self.pairMinute, pair, metal)
			DebugGM.BB(self.game:Frame(), team, "pair", text)
			SUMS[pair] = nil
		end
	end
	self.pairMinute = minute or self.pairMinute
end

--a line hit of a unit of a team of SGO, BB_HIT_FRAMES at most from the last one of the unit; its attacker (the unit of
--ArmyGM, false if unknown) and its unit ID (nil if unknown) are kept for the line lost
function DamageAM:bbHit(unitID, team, UNIT, x, z, ATTACKER, attackerID, amount)
	self.HIT_BY[unitID], self.HIT_ID[unitID] = ATTACKER, attackerID
	local frame = self.game:Frame()
	self.HIT_FRAME[unitID] = frame
	local last = self.HIT_LINE[unitID]
	if not DebugGM.TeamAI(self.ai, team) or last and frame - last < DebugGM.BB_HIT_FRAMES then
		return
	end
	self.HIT_LINE[unitID] = frame
	local attacker = ATTACKER and ATTACKER.name or "?"
	local text = string.format("def=%s x=%d z=%d attacker=%s damage=%d", UNIT.name, x, z, attacker, amount)
	DebugGM.BB(frame, team, "hit", text)
end

--the units of the teams of SGO dead with the enemy unit as the last that hit them, their number and their metal (a line leak
--event=end); not a proof that it killed them, as attacker in the line lost
function DamageAM:Destroyed(attackerID)
	local D = self.DESTROYED[attackerID]
	return D and D.count or 0, D and D.metal or 0
end

--the building that hit was in a blob of buildings with units seen (EnemyAM, KNOWN.count > 0): 1, else 0
function DamageAM:towerKnown(attackerID)
	local x, _, z = spGetUnitPosition(attackerID)
	local i = x and self.ai.gridgm:RawPosToIndex(x, z)
	local BLOB = i and self.ai.enemyam and self.ai.enemyam:BlobAt("STATIC", i)
	return BLOB and BLOB.KNOWN.count > 0 and 1 or 0
end

local function attackerKind(ATTACKER) --of the unit that hit last: air, tower (a building), unit, or ? if unknown
	if not ATTACKER then
		return "?"
	elseif ATTACKER.mtype == "air" then
		return "air"
	end
	return ATTACKER.isImmobile and "tower" or "unit"
end

--of an extractor or a builder of ours lost (the commander too, not a rez, that goes with the army): elmos to the closest
--tower of the ground of the alliance finished (AlliesAM:TowerDistance), -1 if none; "-" for another unit
function DamageAM:towerFrom(UNIT, class, x, z)
	if class ~= "mex" and class ~= "builder" or UNIT.category == "rez" then
		return "-"
	end
	local distance = self.ai.alliesam:TowerDistance(x, z, true)
	return distance < math.huge and string.format("%d", distance) or "-1"
end

--a unit of a team of SGO of ours is dead (built, not an object): the line lost, with its class, where it was for its
--team (ControlAM:WhereFor, "out" elsewhere) and the unit that hit it last ("?" if none); then its unit ID, its category
--of ArmyGM, the territory of its cell for the ground (ControlAM:TerritoryAt), what hit it last (attackerKind) and how
--many frames before (hit, -1 if never: one that we reclaim, or replace, was not killed by who hit it once), how far our
--closest tower was (towerFrom) and the unit ID of who hit it last (attackerid, "-" if unknown: as attacker, the last that
--hit, not a proof that it killed); an
--enemy that a team of ours hit last: the line kill of that team, with the unit that hit it (killer); a plane killed by
--an antiair of the ground (a unit or a building that hits planes, not a plane) the line aakill too (T81)
function DamageAM:bbDead(unitID)
	local team, defID = spGetUnitTeam(unitID), spGetUnitDefID(unitID)
	local UNIT = defID and self.ai.armygm.DEFS[defID] ---@type table?
	local ATTACKER, dealer, dealerDef = self.HIT_BY[unitID], self.DEALER[unitID], self.DEALER_DEF[unitID]
	local known, hitFrame, attackerID = self.HIT_KNOWN[unitID], self.HIT_FRAME[unitID], self.HIT_ID[unitID]
	self.HIT_FRAME[unitID], self.HIT_LINE[unitID], self.HIT_BY[unitID], self.DEALER[unitID] = nil, nil, nil, nil
	self.DEALER_DEF[unitID], self.HIT_KNOWN[unitID], self.HIT_ID[unitID] = nil, nil, nil
	if not team or not UNIT or UNIT.category == "object" or spGetUnitIsBeingBuilt(unitID) then
		return
	end
	local x, _, z = spGetUnitPosition(unitID)
	local frame = self.game:Frame()
	local AI = DebugGM.TeamAI(self.ai, team)
	if AI and x then
		if attackerID then
			local count, metal = self:Destroyed(attackerID)
			self.DESTROYED[attackerID] = { count = count + 1, metal = metal + UNIT.metalCost }
		end
		local controlam = self.ai.controlam
		local where = controlam:WhereFor(team, x, z, false) or "out"
		local i = self.ai.gridgm:RawPosToIndex(x, z)
		local class = DebugGM.ClassOf(UNIT)
		local text = "def=%s class=%s x=%d z=%d where=%s attacker=%s metal=%d unit=%d cat=%s terr=%s by=%s known=%s hit=%d"
			.. " tower=%s attackerid=%s"
		text = string.format(
			text,
			UNIT.name,
			class,
			x,
			z,
			where,
			ATTACKER and ATTACKER.name or "?",
			UNIT.metalCost,
			unitID,
			UNIT.category,
			i and controlam:TerritoryAt("G", i) or "?",
			attackerKind(ATTACKER),
			known or "-",
			hitFrame and frame - hitFrame or -1,
			self:towerFrom(UNIT, class, x, z),
			attackerID or "-"
		)
		DebugGM.BB(frame, team, "lost", text)
	elseif dealer and x and DebugGM.TeamAI(self.ai, dealer) then
		local KILLER = dealerDef and self.ai.armygm.DEFS[dealerDef] ---@type table?
		local killer = KILLER and KILLER.name or "?"
		local text = string.format(
			"def=%s class=%s x=%d z=%d metal=%d killer=%s",
			UNIT.name,
			DebugGM.ClassOf(UNIT),
			x,
			z,
			UNIT.metalCost,
			killer
		)
		DebugGM.BB(frame, dealer, "kill", text)
		if UNIT.mtype == "air" and KILLER and KILLER.mtype ~= "air" and KILLER.RANGE.A > 0 then
			text = string.format(
				"def=%s metal=%d killer=%s static=%s",
				UNIT.name,
				UNIT.metalCost,
				killer,
				KILLER.isImmobile and "yes" or "no"
			)
			DebugGM.BB(frame, dealer, "aakill", text)
		end
	end
end

function DamageAM:isHit(attacker, damage) --not a paralysis, nor a collision or a fall (no weapon), nor a hit of our own side
	local weapon = damage:DamageType()
	if damage.paralyzer or not weapon or weapon < 0 then
		return false
	end
	return not attacker or attacker:AllyTeam() ~= self.ai.allyId --no attacker: it died before its shot arrived
end

--the metal that a hit on the unit destroys, the whole unit at most, during its event: the engine gives the whole damage of
--the hit and has taken it from the health already, so what is under 0 was more than the health left
function DamageAM:metalOf(UNIT, unitID, damage)
	local health = spGetUnitHealth(unitID) or 0
	return math.max(0, math.min((damage + math.min(health, 0)) / UNIT.hp, 1)) * UNIT.metalCost
end

function DamageAM:addTo(LAYER, i, layer, metal) --of DAMAGE or DEALT: the cell, with the metal added
	local CELL = LAYER:Get(i)
	if not LAYER:GetMarked(i) then
		CELL.frame = self.game:Frame()
		LAYER:Mark(i)
	end
	CELL[layer] = CELL[layer] + metal
	return CELL
end

function DamageAM:fade(LAYER) --of DAMAGE or DEALT: lower the cells whose time has come, drop the empty ones
	local frame = self.game:Frame()
	local LIST = LAYER.LIST
	for n = #LIST, 1, -1 do --backward: Unmark takes the cell out of LIST
		local CELL = LAYER:Get(LIST[n])
		if frame - CELL.frame >= DECAY_FRAMES then
			CELL.frame = frame
			local left = self:fadeCell(CELL) ---@type number
			if left == 0 then
				LAYER:Unmark(LIST[n])
			end
		end
	end
end

function DamageAM:fadeCell(CELL) --return what is left
	local left = 0
	for _, layer in ipairs(LAYERS) do
		CELL[layer] = math.floor(CELL[layer] * DECAY)
		left = left + CELL[layer]
	end
	CELL.tower = math.floor(CELL.tower * DECAY) --a part of the layers
	return left
end

--"[SGO bb] <frame> <team> towerdealt unit=812 def=armllt cell=212 dealt=1450 minutes=12.5 event=dead": the damage in
--metal of a tower of the ground of a team of SGO, from when it was finished to its death or the end (event=end)
function DamageAM:towerLine(unitID, event)
	local TOWER, frame = self.TOWERS[unitID], self.game:Frame()
	local text = string.format(
		"unit=%d def=%s cell=%d dealt=%d minutes=%.1f event=%s",
		unitID,
		self.ai.armygm.DEFS[TOWER.defID].name,
		TOWER.i,
		TOWER.dealt,
		(frame - TOWER.frame) / Toolbox.MINUTE,
		event
	)
	DebugGM.BB(frame, TOWER.team, "towerdealt", text)
end

function DamageAM:towersEnd() --the lines towerdealt of the towers alive, once, and the lines pair of the last minute
	if self.endDone then
		return
	end
	self.endDone = true
	self:pairLines(nil)
	local IDS = {}
	for unitID in pairs(self.TOWERS) do
		IDS[#IDS + 1] = unitID
	end
	table.sort(IDS)
	for _, unitID in ipairs(IDS) do
		self:towerLine(unitID, "end")
	end
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function DamageAM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	for _, i in ipairs(self.DAMAGE.LIST) do
		local CELL = self.DAMAGE:Get(i)
		local label = string.format("damage G%d A%d S%d", CELL.G, CELL.A, CELL.S)
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.yellowGlass, label, CHANNEL)
	end
	for _, i in ipairs(self.DEALT.LIST) do
		local CELL = self.DEALT:Get(i)
		local label = string.format("dealt G%d A%d S%d towers %d", CELL.G, CELL.A, CELL.S, CELL.tower)
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.greenGlass, label, CHANNEL)
	end
end
