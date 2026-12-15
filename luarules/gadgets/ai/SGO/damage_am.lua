shard_include("toolbox")
shard_include("debug_gm")

DamageAM = class(Module) --where the units of the ally team are hit

local LAYERS = Toolbox.LAYERS ---@type string[]
local DECAY_FRAMES = 300 --@tune 150 600 a cell fades every 10 seconds
local DECAY = 0.9 --@tune 0.45 1 what is left of it; with math.floor it reaches 0
local CHANNEL = DebugGM.CHANNELS.damageam ---@type integer of the drawings
--TEMPORARY: the metal of the units without weapons (economy, builders, labs) of a team lost within BIG_DAMAGE_WINDOW
--frames from the first hit that makes a big damage, received by an ally or dealt by us to an enemy (an event)
local BIG_DAMAGE_METAL = 1000 --@tune 500 2000
local BIG_DAMAGE_WINDOW = 900 --@tune 450 1800
--order 46, the black box only, no choice reads it: for every team of SGO and every type of tower of the ground of
--its (category turret, a range on the ground), the damage dealt in metal (dealt) and the metal of its towers finished
--(UnitBuilt), both halved every WORTH_HALF_LIFE frames, so the sums follow the game; a line towerworth a minute for each
local WORTH_HALF_LIFE = 5400 --@tune 2700 10800
local MINUTE = 1800 --frames between two rounds of lines towerworth

local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt

function DamageAM:Name()
	return "DamageAM"
end

function DamageAM:internalName()
	return "damageam"
end

function DamageAM:Scope()
	return "ally"
end

local function resetCell(CELL) --the damage in metal, by the layer of the units hit; air: of it, the one by planes
	CELL.frame = 0 --of the first hit, then of the last fading
	for _, layer in ipairs(LAYERS) do
		CELL[layer] = 0
	end
	CELL.air = 0
end

function DamageAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self:EchoDebug("DamageAM START")
	self.DAMAGE = self.ai.gridgm:NewLayer(resetCell)
	self.WINDOWS = {} ---@type table<integer, table?> team -> { start, the frame of its first hit; metal, lost since }
	--the black box (DebugGM.BLACKBOX): of our units, the frame of the last line hit and the unit of ArmyGM that hit
	--last (false if unknown); of the enemies, the team of ours that hit last
	self.HIT_LINE, self.HIT_BY, self.DEALER = {}, {}, {} ---@type table<integer, integer?>, table<integer, table|false|nil>, table<integer, integer?>
	self.DEALER_DEF = {} ---@type table<integer, integer?> of the enemies: the unit def ID of ours that hit last
	--of our units hit last by a building: 1 if its blob had units seen (KNOWN.count) at the hit, else 0 (line lost)
	self.HIT_KNOWN = {} ---@type table<integer, integer?>
	self.WORTH = {} ---@type table<integer, table<integer, table>> team -> unit def ID -> dealt, spent, frame (worthOf)
	self.worthFrame = 0 ---@type integer the frame of the last lines towerworth
	self:EchoDebug("DamageAM STOP")
end

function DamageAM:Update()
	self:fade()
	self:DrawDebug()
	self:worthLines()
end

function DamageAM:UnitDamaged(unit, attacker, damage)
	if unit:AllyTeam() == self.ai.allyId then
		self:received(unit, attacker, damage)
	elseif attacker and attacker:AllyTeam() == self.ai.allyId then
		self:dealt(unit, damage, attacker)
	end
end

function DamageAM:UnitDead(unit) --for the black box: a unit of ours lost, or an enemy that we hit last killed
	if DebugGM.BLACKBOX then
		self:bbDead(unit:ID())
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
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return
	end
	local metal = self:metalOf(UNIT, damage:Damage())
	local layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	self:addDamage(i, layer, metal)
	local ATTACKER = attackerDef and self.ai.armygm.DEFS[attackerDef] ---@type table?
	if ATTACKER and ATTACKER.mtype == "air" then
		local CELL = self.DAMAGE:Get(i)
		CELL.air = CELL.air + metal
	end
	self:bigDamage(self.ai.alliesam, unit:Team(), UNIT, metal, x, z, "received", ATTACKER and ATTACKER.name)
	if DebugGM.BLACKBOX then
		self.HIT_KNOWN[unitID] = ATTACKER and ATTACKER.isImmobile and self:towerKnown(attacker:ID()) or nil
		self:bbHit(unitID, unit:Team(), UNIT, x, z, ATTACKER or false, damage:Damage())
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
	local metal = self:metalOf(UNIT, damage:Damage())
	self:bigDamage(enemyam, unit:Team(), UNIT, metal, x, z, "dealt", nil)
	if DebugGM.BLACKBOX then
		local team, defID = attacker:Team(), spGetUnitDefID(attacker:ID())
		self.DEALER[unitID], self.DEALER_DEF[unitID] = team, defID
		enemyam:BBResponse(unitID, UNIT)
		local WORTH = self:worthOf(team, defID)
		if WORTH then
			WORTH.dealt = WORTH.dealt + metal
		end
	end
end

function DamageAM:UnitBuilt(unit, unitDefId, teamId) --a tower of the ground of ours finished: its metal (towerworth)
	local WORTH = DebugGM.BLACKBOX and self:worthOf(teamId, unitDefId)
	if WORTH then
		WORTH.spent = WORTH.spent + self.ai.armygm.DEFS[unitDefId].metalCost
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
	if not DebugGM.BLACKBOX or frame < self.worthFrame + MINUTE then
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

--a line hit of a unit of a team of SGO, BB_HIT_FRAMES at most from the last one of the unit; its attacker (the unit of
--ArmyGM, false if unknown) is kept for the line lost
function DamageAM:bbHit(unitID, team, UNIT, x, z, ATTACKER, amount)
	self.HIT_BY[unitID] = ATTACKER
	local frame = self.game:Frame()
	local last = self.HIT_LINE[unitID]
	if not DebugGM.TeamAI(self.ai, team) or last and frame - last < DebugGM.BB_HIT_FRAMES then
		return
	end
	self.HIT_LINE[unitID] = frame
	local attacker = ATTACKER and ATTACKER.name or "?"
	local text = string.format("def=%s x=%d z=%d attacker=%s damage=%d", UNIT.name, x, z, attacker, amount)
	DebugGM.BB(frame, team, "hit", text)
end

--the building that hit was in a blob of buildings with units seen (BlobsAM, KNOWN.count > 0): 1, else 0
function DamageAM:towerKnown(attackerID)
	local x, _, z = spGetUnitPosition(attackerID)
	local i = x and self.ai.gridgm:RawPosToIndex(x, z)
	local BLOB = i and self.ai.blobsam and self.ai.blobsam:BlobAt("STATIC", i)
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

--a unit of a team of SGO of ours is dead (built, not an object): the line lost, with its class, where it was for its
--team (ControlAM:WhereFor, "out" elsewhere) and the unit that hit it last ("?" if none); then its unit ID, its category
--of ArmyGM, the territory of its cell for the ground (ControlAM:TerritoryAt) and what hit it last (attackerKind); an
--enemy that a team of ours hit last: the line kill of that team, with the unit that hit it (killer); a plane killed by
--an antiair of the ground (a unit or a building that hits planes, not a plane) the line aakill too (T81)
function DamageAM:bbDead(unitID)
	local team, defID = spGetUnitTeam(unitID), spGetUnitDefID(unitID)
	local UNIT = defID and self.ai.armygm.DEFS[defID] ---@type table?
	local ATTACKER, dealer, dealerDef = self.HIT_BY[unitID], self.DEALER[unitID], self.DEALER_DEF[unitID]
	local known = self.HIT_KNOWN[unitID]
	self.HIT_LINE[unitID], self.HIT_BY[unitID], self.DEALER[unitID] = nil, nil, nil
	self.DEALER_DEF[unitID], self.HIT_KNOWN[unitID] = nil, nil
	if not team or not UNIT or UNIT.category == "object" or spGetUnitIsBeingBuilt(unitID) then
		return
	end
	local x, _, z = spGetUnitPosition(unitID)
	local frame = self.game:Frame()
	local AI = DebugGM.TeamAI(self.ai, team)
	if AI and x then
		local controlam = self.ai.controlam
		local where = controlam:WhereFor(team, x, z, false) or "out"
		local i = self.ai.gridgm:RawPosToIndex(x, z)
		local text = string.format(
			"def=%s class=%s x=%d z=%d where=%s attacker=%s metal=%d unit=%d cat=%s terr=%s by=%s known=%s",
			UNIT.name,
			DebugGM.ClassOf(UNIT),
			x,
			z,
			where,
			ATTACKER and ATTACKER.name or "?",
			UNIT.metalCost,
			unitID,
			UNIT.category,
			i and controlam:TerritoryAt("G", i) or "?",
			attackerKind(ATTACKER),
			known or "-"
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

--the metal lost by the units without weapons of a team: an event of the module of the team when it passes
--BIG_DAMAGE_METAL within BIG_DAMAGE_WINDOW from the first hit, then the window starts again. attacker: the name of the
--type of the unit that hit last, when it is known
function DamageAM:bigDamage(module, team, UNIT, metal, x, z, direction, attacker)
	if not module or UNIT.maxRange > 0 or UNIT.strikeRange > 0 then
		return
	end
	local frame = self.game:Frame()
	local WINDOW = self.WINDOWS[team] or { start = frame, metal = 0 }
	self.WINDOWS[team] = WINDOW
	if frame - WINDOW.start > BIG_DAMAGE_WINDOW then
		WINDOW.start, WINDOW.metal = frame, 0
	end
	WINDOW.metal = WINDOW.metal + metal
	if WINDOW.metal >= BIG_DAMAGE_METAL then
		local DATA = { direction = direction, metal = WINDOW.metal, x = x, z = z, attacker = attacker }
		module:AddEvent(team, "bigDamage", DATA)
		WINDOW.start, WINDOW.metal = frame, 0
	end
end

function DamageAM:isHit(attacker, damage) --not a paralysis, nor a collision or a fall (no weapon), nor a hit of our own side
	local weapon = damage:DamageType()
	if damage.paralyzer or not weapon or weapon < 0 then
		return false
	end
	return not attacker or attacker:AllyTeam() ~= self.ai.allyId --no attacker: it died before its shot arrived
end

function DamageAM:metalOf(UNIT, damage) --the metal that a damage destroys, the whole unit at most
	return math.min(damage / UNIT.hp, 1) * UNIT.metalCost
end

function DamageAM:addDamage(i, layer, metal)
	local CELL = self.DAMAGE:Get(i)
	if not self.DAMAGE:GetMarked(i) then
		CELL.frame = self.game:Frame()
		self.DAMAGE:Mark(i)
	end
	CELL[layer] = CELL[layer] + metal
	self:EchoDebug("damage", i, layer, metal)
end

function DamageAM:fade() --lower the cells whose time has come, drop the empty ones
	local frame = self.game:Frame()
	local LIST = self.DAMAGE.LIST
	for n = #LIST, 1, -1 do --backward: Unmark takes the cell out of LIST
		local CELL = self.DAMAGE:Get(LIST[n])
		if frame - CELL.frame >= DECAY_FRAMES then
			CELL.frame = frame
			local left = self:fadeCell(CELL) ---@type number
			if left == 0 then
				self.DAMAGE:Unmark(LIST[n])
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
	CELL.air = math.floor(CELL.air * DECAY)
	return left + CELL.air
end

--the damage by planes (metal destroyed, fading) in the cells within radius of x, z; without x, in all the cells
function DamageAM:AirDamage(x, z, radius)
	local DAMAGE, gridgm, total = self.DAMAGE, self.ai.gridgm, 0
	local LIST, reach = DAMAGE.LIST, radius and radius * radius or 0
	for n = 1, #LIST do
		local i = LIST[n]
		local CELL = DAMAGE:GetMarked(i)
		if CELL and CELL.air > 0 then
			if not x then
				total = total + CELL.air
			else
				local POS = gridgm.CELLS[i].POS
				if (POS.x - x) ^ 2 + (POS.z - z) ^ 2 <= reach then
					total = total + CELL.air
				end
			end
		end
	end
	return total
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
end
