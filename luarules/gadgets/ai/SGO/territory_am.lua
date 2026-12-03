shard_include("toolbox")

TerritoryAM = class(Module) --who owns each cell by the armed turrets, in each class of target: from COVER and THREAT_STATIC

local LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
local STATES = { "neutral", "ours", "enemy", "contested" } ---@type string[] by the code: 1 + ours + 2 * enemy
local CODES = {} ---@type table<string, integer> the name of a state -> its code
for code, name in ipairs(STATES) do
	CODES[name] = code
end
local NEUTRAL = CODES.neutral
local MAX_VERSION = 16777215 --CAUTION: the engine's numbers are floats, integers are exact up to 2^24
local STATE_COLOURS = { "whiteGlass", "greenGlass", "redGlass", "yellowGlass" } ---@type string[] by the code
local CHANNEL = 17 --CAUTION: the keys of the widget reach 9, but it starts on the first channel drawn

function TerritoryAM:Name()
	return "TerritoryAM"
end

function TerritoryAM:internalName()
	return "territoryam"
end

function TerritoryAM:Scope()
	return "ally"
end

function TerritoryAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean how to see the drawings: MapGM:Init
	self.drawChannels = { CHANNEL } ---@type integer[] what DebugGM erases when the drawings go off
	self.drawLayer = "G" ---@type string the class of target that is drawn
	self:EchoDebug("TerritoryAM START")
	self.STATE = {} ---@type table<string, table> class -> dense, the code of the state of every cell
	self.COUNT = {} ---@type table<string, integer[]> class -> the cells in each state, by the code
	self.VERSION = {} ---@type table<string, integer> class -> another number when a cell changes state
	for _, layer in ipairs(LAYERS) do
		self.VERSION[layer] = 0
		self.STATE[layer] = self.ai.gridgm:NewDense(NEUTRAL)
		self.COUNT[layer] = { self.ai.gridgm.gridArea, 0, 0, 0 }
	end
	self:EchoDebug("TerritoryAM STOP")
end

-- what the others ask

function TerritoryAM:TerritoryAt(class, i) --neutral, ours, enemy or contested: of the cell i, for the target class G, A, S or W
	return STATES[self:stateOf(class, i)]
end

function TerritoryAM:IsHostile(class, i) --enemy or contested
	return self.ai.threatam.THREAT_STATIC[class]:Get(i) > 0
end

function TerritoryAM:Count(class, state) --the cells in the state (its name) for the class
	return self.COUNT[class][CODES[state]]
end

function TerritoryAM:stateOf(class, i) --the code, from the turrets of both sides
	local ours = self.ai.coveram.COVER[class]:Get(i) > 0
	local enemy = self.ai.threatam.THREAT_STATIC[class]:Get(i) > 0
	return 1 + (ours and 1 or 0) + (enemy and 2 or 0)
end

-- the events: CoverAM and ThreatAM tell the cells that came to or left 0, by class; the lists are empty after

function TerritoryAM:Changed(CHANGED)
	for _, class in ipairs(LAYERS) do
		local list = CHANGED[class]
		for n = #list, 1, -1 do
			self:refresh(class, list[n])
			list[n] = nil
		end
	end
	self:DrawDebug()
end

function TerritoryAM:refresh(class, i)
	local STATE, COUNT = self.STATE[class], self.COUNT[class]
	local old, new = STATE:Get(i), self:stateOf(class, i)
	if new ~= old then
		COUNT[old] = COUNT[old] - 1
		COUNT[new] = COUNT[new] + 1
		STATE:Set(i, new)
		self.VERSION[class] = self.VERSION[class] % MAX_VERSION + 1
	end
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function TerritoryAM:DrawDebug()
	if not self.drawDebug then
		return
	end
	self.map:EraseAll(CHANNEL)
	local STATE = self.STATE[self.drawLayer]
	for i = 1, self.ai.gridgm.gridArea do
		local code = STATE:Get(i)
		self.ai.gridgm:DrawCell(
			self.map,
			i,
			COLOURS[STATE_COLOURS[code]],
			self.drawLayer .. " " .. STATES[code],
			CHANNEL
		)
	end
end
