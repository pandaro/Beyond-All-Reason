shard_include("toolbox")
shard_include("debug_gm")

ScoutedAM = class(Module) --when we last saw every cell, how old our look at the map is on average, the part covered

--A look at every cell (a sweep) takes SWEEP_FRAMES, whatever the period of the module (SCHEDULE of ai.lua): the cells
--of a turn are the part of the map for the frames since the last one. The first turn looks at all of them. The age of a
--cell is known within a sweep
local SWEEP_FRAMES = 900 --@tune 450 1800
local SHARE_FRAMES = 300 --frames a share of SeenShare is kept
local CHANNEL = DebugGM.CHANNELS.scoutedam ---@type integer of the drawings

local spIsPosInLos = Spring.IsPosInLos
local spIsPosInRadar = Spring.IsPosInRadar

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
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.SCOUTED = self.ai.gridgm:NewDense() --the last frame the centre of the cell was in los, 0 if never
	self.SEEN = self.ai.gridgm:NewDense() --the same, never made older by Unscout (SeenAge)
	--cell -> the last frame a scout of the alliance arrived there: seen then, before the sweep looks at it. Only the scouts
	--read it (scoutTop)
	self.ARRIVED = {} ---@type table<integer, integer>
	self.COVERED = self.ai.gridgm:NewDense() --1: the centre of the cell was in our sight or radar at its last look
	self.coveredCells = 0 ---@type integer the sum of COVERED
	self.cursor = 0 ---@type integer the last cell looked at
	self.lastFrame = nil ---@type integer? of the last turn
	self.seenSum = 0 ---@type integer the sum of SCOUTED in the sweep so far
	self.meanSeen = 0 ---@type number the mean of SCOUTED over the cells at the end of the last sweep
	--"mtype component" -> the cells where the component of mtype is (SeenShare), its share seen and when
	self.REACHED, self.SHARE, self.SHARE_FRAME = {}, {}, {} ---@type table<string, integer[]>, table<string, number>, table<string, integer>
	self.COMPONENTS = {} ---@type integer[] of MapGM:ComponentsIn, used again
	self.IN = {} ---@type table<string, table<integer, boolean>> "mtype component" -> its cells, as a set (SafeSeenShare)
	self.SAFE_CELLS = {} ---@type integer[] the cells of the last SafeSeenShare, used again
	--of the flood of SafeSeenShare: the cells of the component, the cells it may cross, the cell it starts from
	self.safeIn, self.safeStart = {}, 0 ---@type table<integer, boolean>, integer
	---@param _ integer
	---@return boolean
	self.safeCross = function(_)
		return false
	end
	---@param i integer
	self.acceptSafe = function(i)
		return i == self.safeStart or self.safeIn[i] == true and self.safeCross(i) == true
	end
end

--the cells of the frames since the last turn, in order of index, then again from the first; at the end of a sweep the
--mean of SCOUTED
function ScoutedAM:Update()
	local area = self.ai.gridgm.gridArea ---@type integer
	local frame = self.game:Frame()
	local elapsed = self.lastFrame and frame - self.lastFrame or SWEEP_FRAMES
	self.lastFrame = frame
	for _ = 1, math.min(math.ceil(area * elapsed / SWEEP_FRAMES), area) do
		self.cursor = self.cursor % area + 1
		self:look(self.cursor, frame)
		if self.cursor == area then
			self.meanSeen, self.seenSum = self.seenSum / area, 0
			self:DrawDebug()
		end
	end
end

function ScoutedAM:look(i, frame)
	local POS = self.ai.gridgm.CELLS[i].POS ---@type table
	local allyId = self.ai.allyId
	local seen = spIsPosInLos(POS.x, POS.y, POS.z, allyId)
	if seen then
		self.SCOUTED:Set(i, frame)
		self.SEEN:Set(i, frame)
	end
	self.seenSum = self.seenSum + self.SCOUTED:Get(i)
	local covered = (seen or spIsPosInRadar(POS.x, POS.y, POS.z, allyId)) and 1 or 0
	self.coveredCells = self.coveredCells + covered - self.COVERED:Get(i)
	self.COVERED:Set(i, covered)
end

function ScoutedAM:MeanAge() --the age of the cells on average, by the last sweep: an older cell is old
	return self.game:Frame() - self.meanSeen
end

function ScoutedAM:Unscouted() --the mean age over the time of the game: 1 nothing ever seen, 0 all in sight
	local frame = self.game:Frame()
	return frame > 0 and self:MeanAge() / frame or 0
end

function ScoutedAM:Age(i) --the frames since the cell i was last seen, the whole game if never
	return self.game:Frame() - self.SCOUTED:Get(i)
end

--as Age, but a cell to explore again (Unscout) is as old as it is: the age of what we know of it (the vote of the push)
function ScoutedAM:SeenAge(i)
	return self.game:Frame() - self.SEEN:Get(i)
end

--order 85: the cell i is to be explored again (a unit of the memory of EnemyAM was last there): as old as
--the average cell (MeanAge), or older if it was, and Seen and SeenAge stay as they are (the vote of the push does not
--change, orders 67 and 95). Nothing for a cell never seen
function ScoutedAM:Unscout(i)
	local seen = self.SCOUTED:Get(i)
	if seen > 0 then
		self.SCOUTED:Set(i, math.max(1, math.min(seen, math.floor(self.meanSeen))))
	end
end

function ScoutedAM:Arrived(i) --a scout of the alliance arrived at the cell i (MilitaryTM:turnScouts)
	self.ARRIVED[i] = self.game:Frame()
end

function ScoutedAM:Seen(i) --the cell i was ever seen (order 67: a target never seen is no candidate)
	return self.SCOUTED:Get(i) > 0
end

function ScoutedAM:InSight(i) --the centre of the cell i is in our sight now
	local POS = self.ai.gridgm.CELLS[i].POS ---@type table
	return spIsPosInLos(POS.x, POS.y, POS.z, self.ai.allyId)
end

--we know the cell i (order 32): its centre is in our radar or in our sight now
function ScoutedAM:Known(i)
	local POS = self.ai.gridgm.CELLS[i].POS ---@type table
	local allyId = self.ai.allyId
	return spIsPosInLos(POS.x, POS.y, POS.z, allyId) or spIsPosInRadar(POS.x, POS.y, POS.z, allyId)
end

--the part of the cells whose centre was in our sight or in our radar at the last look at each, within a sweep, 0 to 1
--(the boldness of ControlAM)
function ScoutedAM:Covered()
	return self.coveredCells / self.ai.gridgm.gridArea
end

--the part of the cells that mtype reaches from x, z (its component of MapGM is there; all of them for a plane) that were
--ever seen, 0 to 1; kept SHARE_FRAMES. The cells of a component are found once a game
function ScoutedAM:SeenShare(mtype, x, z)
	local mapgm, frame = self.ai.mapgm, self.game:Frame() ---@type table, integer
	local component = mtype == "air" and 1 or mapgm:ComponentAt(mtype, x, z)
	local key = mtype .. " " .. component
	if self.SHARE_FRAME[key] and frame - self.SHARE_FRAME[key] < SHARE_FRAMES then
		return self.SHARE[key]
	end
	local CELLS = self.REACHED[key] or self:reached(mtype, component)
	self.REACHED[key] = CELLS
	local seen = 0
	for n = 1, #CELLS do
		seen = seen + (self.SCOUTED:Get(CELLS[n]) > 0 and 1 or 0)
	end
	self.SHARE[key], self.SHARE_FRAME[key] = #CELLS > 0 and seen / #CELLS or 1, frame
	return self.SHARE[key]
end

--the part of the cells that mtype reaches from x, z (as SeenShare) through cells where Cross(i) is true (the cell of
--x, z whatever it is) that were ever seen, 0 to 1; 1 if none. Not kept: the caller keeps it (Cross is of ControlAM)
function ScoutedAM:SafeSeenShare(mtype, x, z, Cross)
	local gridgm, mapgm = self.ai.gridgm, self.ai.mapgm ---@type table, table
	local start = gridgm:RawPosToIndex(x, z)
	if not start then
		return 0
	end
	local component = mtype == "air" and 1 or mapgm:ComponentAt(mtype, x, z)
	local key = mtype .. " " .. component
	local CELLS = self.REACHED[key] or self:reached(mtype, component)
	self.REACHED[key] = CELLS
	local IN = self.IN[key]
	if not IN then
		IN = {}
		for n = 1, #CELLS do
			IN[CELLS[n]] = true
		end
		self.IN[key] = IN
	end
	self.safeIn, self.safeCross, self.safeStart = IN, Cross, start
	local SAFE, count = gridgm:Flood(start, self.acceptSafe, self.SAFE_CELLS)
	local seen = 0
	for n = 1, count do
		seen = seen + (self.SCOUTED:Get(SAFE[n]) > 0 and 1 or 0)
	end
	return count > 0 and seen / count or 1
end

function ScoutedAM:reached(mtype, component) --the cells where the component of mtype is, in a row
	local CELLS, OUT, mapgm = {}, self.COMPONENTS, self.ai.mapgm ---@type integer[], integer[], table
	for i = 1, self.ai.gridgm.gridArea do
		local there = mtype == "air"
		for k = 1, there and 0 or mapgm:ComponentsIn(mtype, i, OUT) do
			there = there or OUT[2 * k - 1] == component
		end
		if there then
			CELLS[#CELLS + 1] = i
		end
	end
	return CELLS
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function ScoutedAM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local mean = self:MeanAge()
	for i = 1, self.ai.gridgm.gridArea do
		local age = self:Age(i)
		if age > mean then
			self.ai.gridgm:DrawCell(self.map, i, COLOURS.blackGlass, math.floor(age / Toolbox.SECOND) .. "s", CHANNEL)
		end
	end
end
