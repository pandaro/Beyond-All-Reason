shard_include("toolbox")
shard_include("debug_gm")

DamageAM = class(Module) --where the units of the ally team are hit (DAMAGE), and where they hit (DEALT)

local LAYERS = Toolbox.LAYERS ---@type string[]
local DECAY_FRAMES = 300 --@tune 150 600 a cell fades every 10 seconds
local DECAY = 0.9 --@tune 0.45 1 what is left of it; with math.floor it reaches 0
local CHANNEL = DebugGM.CHANNELS.damageam ---@type integer of the drawings
--order 49, to look at only (pandaro), no choice reads it: DEALT, the twin of DAMAGE, the damage dealt by the alliance to
--the enemies in metal, in the cell of the unit hit by its layer, fading the same; tower, of it, the part by the towers of
--the ground of the alliance. With the black box, the damage dealt by every tower of the ground of a team of SGO since it
--was finished: a line towerdealt when it dies, and at the end for the ones alive (GameEnd, or END_FRAMES before the
--frame of quitforce: the timed games end with no event)
local END_FRAMES = 100

local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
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
	self:initEver() --damage_ever.lua
	self.PAIRS, self.pairMinute = {}, 0 ---@type table<integer, table<string, number>>, integer
end

function DamageAM:Update()
	self.MOST.lost = self:fade(self.DAMAGE)
	if self:showsDealt() then
		self.MOST.dealt = self:fade(self.DEALT)
	end
	self:DrawDebug()
	self:worthLines()
	self:tollLines("look")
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

-- the events

function DamageAM:UnitDamaged(unit, attacker, damage)
	if DebugGM.BLACKBOX then
		self:pairHit(unit, attacker, damage)
	end
	if unit:AllyTeam() == self.ai.allyId then
		self:received(unit, attacker, damage)
	elseif self:showsDealt() and attacker and attacker:AllyTeam() == self.ai.allyId then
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
	self:everHit("lost", i, self:addTo(self.DAMAGE, i, layer, metal), metal)
	local ATTACKER = attackerDef and self.ai.armygm.DEFS[attackerDef] ---@type table?
	if DebugGM.BLACKBOX then
		self.HIT_KNOWN[unitID] = ATTACKER and ATTACKER.isImmobile and self:towerKnown(attacker:ID()) or nil
		self:bbHit(unitID, unit:Team(), UNIT, x, z, ATTACKER or false, attacker and attacker:ID(), damage:Damage())
	end
end

function DamageAM:showsDealt() --somebody looks at DEALT, the black box or the drawing: else it is not counted
	return DebugGM.BLACKBOX or self.drawDebug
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
		self:everHit("dealt", i, CELL, metal)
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
	local WORTH = DebugGM.BLACKBOX and self:worthOf(teamId, unitDefId)
	if WORTH then
		WORTH.spent = WORTH.spent + self.ai.armygm.DEFS[unitDefId].metalCost
		local x, _, z = spGetUnitPosition(unit:ID())
		local i = x and self.ai.gridgm:RawPosToIndex(x, z) or 0
		self.TOWERS[unit:ID()] = { team = teamId, defID = unitDefId, i = i, frame = self.game:Frame(), dealt = 0 }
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

function DamageAM:fade(LAYER) --of DAMAGE or DEALT: lower the cells whose time has come, drop the empty ones; the most of any cell
	local frame, most = self.game:Frame(), 0 ---@type integer, number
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
		most = math.max(most, CELL.G + CELL.A + CELL.S)
	end
	return most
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

shard_include("damage_ever")
shard_include("damage_lines")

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
