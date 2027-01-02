--the lines of the black box of the hits, methods of DamageAM: what the towers are worth and dealt (towerworth, towerdealt),
--who hits whom (pair), the hits on our units, the units lost and the enemies killed (hit, lost, kill, aakill). No choice
--reads what is kept for them. damage_am.lua tells the events

--order 46, the black box only, no choice reads it: for every team of SGO and every type of tower of the ground of
--its (category turret, a range on the ground), the damage dealt in metal (dealt) and the metal of its towers finished
--(UnitBuilt), both halved every WORTH_HALF_LIFE frames, so the sums follow the game; a line towerworth a minute for each
local WORTH_HALF_LIFE = 5400 --@tune 2700 10800
--order 144, the black box only, no choice reads it: who hits what (pairHit). Every minute a line pair for each pair with
--damage in it, both ways: the team and the type that hit, the team and the type hit, the damage in metal (metalOf)
local UNKNOWN = "from=-1 by=?" --who hit is not known: it died before its shot arrived

local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt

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

function DamageAM:towersEnd() --the lines towerdealt of the towers alive, once, the lines pair of the last minute, and toll
	if self.endDone then
		return
	end
	self.endDone = true
	self:pairLines(nil)
	self:tollLines("end")
	local IDS = {}
	for unitID in pairs(self.TOWERS) do
		IDS[#IDS + 1] = unitID
	end
	table.sort(IDS)
	for _, unitID in ipairs(IDS) do
		self:towerLine(unitID, "end")
	end
end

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
