shard_include("debug_gm")

--the metal and the energy in what lies on the ground (order 153, pandaro), by cell of GridGM: for now the objects of the
--map (rocks, trees); the wrecks of the units are counted in eco_am.lua. What the engine says, beyond the fog of war.
--The map is read once, at the first turn of EcoAM, with the commanders on it; after that only by events: an object born is
--read at the next turn (the game may set what it holds after it is made), one gone takes from its cell what was
--counted for it, and is not read again. So an object half reclaimed counts whole till it is gone. No choice reads it: the
--line rez of the black box has the sums (MilitaryTM:RezText). Methods of EcoAM (eco_am.lua)

local spGetAllFeatures = Spring.GetAllFeatures
local spGetFeatureDefID = Spring.GetFeatureDefID
local spGetFeatureResources = Spring.GetFeatureResources
local spGetFeaturePosition = Spring.GetFeaturePosition
local mathCeil = math.ceil

function EcoAM:groundInit()
	local grid = self.ai.gridgm
	self.GROUND = { metal = grid:NewDense(0), energy = grid:NewDense(0), metalSum = 0, energySum = 0 }
	--what was counted of an object, by feature ID: its cell, its metal and its energy
	self.CELL_OF = {} ---@type table<integer, integer?>
	self.METAL_OF = {} ---@type table<integer, integer?>
	self.ENERGY_OF = {} ---@type table<integer, integer?>
	self.BORN = {} ---@type table<integer, boolean?> feature ID -> born since the last turn
	self.groundRead = false ---@type boolean the map was read
end

function EcoAM:lookGround() --at every turn: the whole map once, then what was born
	local BORN = self.BORN
	if not self.groundRead then
		self.groundRead = true
		self:readGround()
		for featureID in pairs(BORN) do
			BORN[featureID] = nil
		end
		return
	end
	for featureID in pairs(BORN) do
		BORN[featureID] = nil
		self:readObject(featureID)
	end
end

--the objects of the map; in the black box, of one team for the alliance, how many, how many of them hold something and the
--milliseconds: "[SGO bb] <frame> <team> ground read=812 kept=790 ms=1.25"
function EcoAM:readGround()
	local start = DebugGM.BLACKBOX and Spring.GetTimerMicros() or nil
	local FEATURES, kept = spGetAllFeatures() or {}, 0
	for _, featureID in ipairs(FEATURES) do
		kept = kept + (self:readObject(featureID) and 1 or 0)
	end
	local AI = self.ai.AIs and self.ai.AIs[1]
	if start and AI then
		local ms = Spring.DiffTimers(Spring.GetTimerMicros(), start, true, true)
		local text = string.format("read=%d kept=%d ms=%.2f", #FEATURES, kept, ms)
		DebugGM.BB(self.game:Frame(), AI.id, "ground", text)
	end
end

--the object counted in its cell: true if so; not one that is gone, is of a unit or holds nothing. In whole numbers, so that
--what is taken away later is what was added
function EcoAM:readObject(featureID)
	local defId = spGetFeatureDefID(featureID)
	if not defId or self.WRECK_DEFS[defId] then
		return false
	end
	local metal, _, energy = spGetFeatureResources(featureID)
	metal, energy = mathCeil(metal or 0), mathCeil(energy or 0)
	local x, _, z = spGetFeaturePosition(featureID)
	local i = (metal > 0 or energy > 0) and x and self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return false
	end
	self.CELL_OF[featureID], self.METAL_OF[featureID], self.ENERGY_OF[featureID] = i, metal, energy
	self:countObject(i, metal, energy)
	return true
end

function EcoAM:countObject(i, metal, energy) --added to the cell i and to the sums of the map
	local GROUND = self.GROUND
	GROUND.metal:Add(i, metal)
	GROUND.energy:Add(i, energy)
	GROUND.metalSum, GROUND.energySum = GROUND.metalSum + metal, GROUND.energySum + energy
end

function EcoAM:FeatureCreated(featureID)
	self.BORN[featureID] = true
end

function EcoAM:FeatureDestroyed(featureID) --resurrected, reclaimed, burnt: one never counted is nothing
	self.BORN[featureID] = nil
	local i = self.CELL_OF[featureID]
	if i then
		self:countObject(i, -self.METAL_OF[featureID], -self.ENERGY_OF[featureID])
		self.CELL_OF[featureID], self.METAL_OF[featureID], self.ENERGY_OF[featureID] = nil, nil, nil
	end
end

function EcoAM:Ground(i) --the metal and the energy in the objects of the map of the cell i, without the wrecks
	return self.GROUND.metal:Get(i), self.GROUND.energy:Get(i)
end

function EcoAM:GroundSum() --the same of the whole map
	return self.GROUND.metalSum, self.GROUND.energySum
end
