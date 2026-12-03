shard_include("toolbox")

ScoutedAM = class(Module) --when we last saw every cell

--20 to 35 us a turn, 0.1% of a frame. With a turn every 4 frames, the 2304 cells of a 12288 x 12288 map take 72 frames
local CELLS_PER_TURN = 128
local OLD = 5400 --frames: the debug drawing shows the cells not seen for 3 minutes
local CHANNEL = 14 --CAUTION: the keys of the widget reach 9, but it starts on the first channel drawn

local spIsPosInLos = Spring.IsPosInLos

function ScoutedAM:Name()
	return "ScoutedAM"
end

function ScoutedAM:internalName()
	return "scoutedam"
end

function ScoutedAM:Scope()
	return "ally"
end

function ScoutedAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean how to see the drawings: MapGM:Init
	self.drawChannels = { CHANNEL } ---@type integer[] what DebugGM erases when the drawings go off
	self:EchoDebug("ScoutedAM START")
	self.SCOUTED = self.ai.gridgm:NewDense() --the last frame the centre of the cell was in los, 0 if never
	self.cursor = 0 ---@type integer the last cell looked at
	self:EchoDebug("ScoutedAM STOP")
end

function ScoutedAM:Update() --some cells a turn, in order of index, then again from the first
	local area = self.ai.gridgm.gridArea ---@type integer
	local frame = self.game:Frame()
	for _ = 1, math.min(CELLS_PER_TURN, area) do
		self.cursor = self.cursor % area + 1
		self:look(self.cursor, frame)
		if self.cursor == area then
			self:DrawDebug()
		end
	end
end

function ScoutedAM:look(i, frame)
	local POS = self.ai.gridgm.CELLS[i].POS ---@type table
	if spIsPosInLos(POS.x, POS.y, POS.z, self.ai.allyId) then
		self.SCOUTED:Set(i, frame)
	end
end

function ScoutedAM:Age(i) --the frames since the cell i was last seen, the whole game if never
	return self.game:Frame() - self.SCOUTED:Get(i)
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function ScoutedAM:DrawDebug()
	if not self.drawDebug then
		return
	end
	self.map:EraseAll(CHANNEL)
	for i = 1, self.ai.gridgm.gridArea do
		local age = self:Age(i)
		if age > OLD then
			self.ai.gridgm:DrawCell(self.map, i, COLOURS.blackGlass, math.floor(age / 30) .. "s", CHANNEL)
		end
	end
end
