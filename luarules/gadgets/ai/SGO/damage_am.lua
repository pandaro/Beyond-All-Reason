shard_include("toolbox")

DamageAM = class(Module) --where the units of the ally team are hit

local LAYERS = Toolbox.LAYERS ---@type string[]
local DECAY_FRAMES = 300 --a cell fades every 10 seconds
local DECAY = 0.9 --what is left of it; with math.floor it reaches 0
local CHANNEL = 13 --CAUTION: the keys of the widget reach 9, but it starts on the first channel drawn

local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition

function DamageAM:Name()
	return "DamageAM"
end

function DamageAM:internalName()
	return "damageam"
end

function DamageAM:Scope()
	return "ally"
end

local function resetCell(CELL) --the damage in metal, by the layer of the units hit
	CELL.frame = 0 --of the first hit, then of the last fading
	for _, layer in ipairs(LAYERS) do
		CELL[layer] = 0
	end
end

function DamageAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean how to see the drawings: MapGM:Init
	self.drawChannels = { CHANNEL } ---@type integer[] what DebugGM erases when the drawings go off
	self:EchoDebug("DamageAM START")
	self.DAMAGE = self.ai.gridgm:NewLayer(resetCell)
	self:EchoDebug("DamageAM STOP")
end

function DamageAM:Update()
	self:fade()
	self:DrawDebug()
end

function DamageAM:UnitDamaged(unit, attacker, damage)
	if unit:AllyTeam() ~= self.ai.allyId or not self:isHit(attacker, damage) then
		return
	end
	local unitID = unit:ID()
	local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unitID)] ---@type table?
	if not UNIT or UNIT.category == "object" then
		return
	end
	local x, _, z = spGetUnitPosition(unitID)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return
	end
	local layer = Toolbox.LayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
	self:addDamage(i, layer, self:metalOf(UNIT, damage:Damage()))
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
	return left
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function DamageAM:DrawDebug()
	if not self.drawDebug then
		return
	end
	self.map:EraseAll(CHANNEL)
	for _, i in ipairs(self.DAMAGE.LIST) do
		local CELL = self.DAMAGE:Get(i)
		local label = string.format("damage G%d A%d S%d", CELL.G, CELL.A, CELL.S)
		self.ai.gridgm:DrawCell(self.map, i, COLOURS.yellowGlass, label, CHANNEL)
	end
end
