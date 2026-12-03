BuildGM = class(Module) --where the terrain lets every building stand, on every centre of its grid: the engine's rule

--CGameHelper::TestUnitBuildSquare, terrain only: the centre snaps to a grid of BLOCK elmos (Pos2BuildPos), the height
--of the building h comes from the 4 corners of the square up and left of the centre (GetBuildHeight), and every
--square of the footprint, with the height of its middle (the average of its corners), must be within maxHeightDif of
--h, unless the building floats and the square is at 0 or below, and within the water depths of the building. A
--footprint starts on an even square and has an even size: it is a window of whole blocks. Objects and units in the
--way are not looked at, nor the building mask of the map (no getter: BAR sets none), nor the geo spots
local SQUARE = Game.squareSize --elmos
local BLOCK = 2 * SQUARE --elmos: BUILD_SQUARE_SIZE
local EDGE = 0.875 --GetGroundHeight reads the last corner of a row 1 elmo inside: there it is this far along the square
local BYTE = 256
local MAX_CODES = 255 --of a window, one byte in its rows
local NOTHING = 1 --the code of a centre where no entry of the window fits
local HUGE = math.huge

--how the slope of a footprint is checked: not (a floater kept on water by its depths), against the average of the
--corners (levelGround), against the height at the centre, or only on the squares above 0 (a floater that can stand
--on land: the slow way, on its own window)
local SLOPE_NONE, SLOPE_LEVEL, SLOPE_POINT, SLOPE_FLOAT = 0, 1, 2, 3

function BuildGM:Name()
	return "BuildGM"
end

function BuildGM:internalName()
	return "buildgm"
end

function BuildGM:Scope()
	return "global"
end

function BuildGM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("BuildGM START")
	local grid = self.ai.gridgm
	self.sideX, self.sideZ = grid.elmoMapSizeX / SQUARE, grid.elmoMapSizeZ / SQUARE ---@type number, number squares
	self.blocksX, self.blocksZ = self.sideX / 2, self.sideZ / 2 ---@type number, number
	self.CLASS_OF = {} ---@type table<integer, table?> unit def ID -> its class
	self.CLASSES = {} ---@type table[]
	self.WINDOWS = {} ---@type table[] the footprints in blocks, with the classes and facings that have them
	self:classes()
	if #self.WINDOWS > 0 then
		self:scan()
	end
	self:EchoDebug("classes", #self.CLASSES, "windows", #self.WINDOWS)
	self:EchoDebug("BuildGM STOP")
end

-- CLASSES: the buildings that the terrain treats the same

function BuildGM:buildingIDs() --the immobile units of the official sides that something builds, by unit def ID
	local ARMY = self.ai.armygm
	local BUILT, IDS = {}, {}
	for _, UNIT in ipairs(ARMY.DEFS) do
		for _, name in ipairs(UNIT.BUILDS) do
			local BUILT_UNIT = ARMY.UNITS[name]
			if BUILT_UNIT then
				BUILT[BUILT_UNIT.defId] = true
			end
		end
	end
	for defID, UNIT in ipairs(ARMY.DEFS) do
		if BUILT[defID] and UNIT.isImmobile and UNIT.official and UNIT.side ~= "scav" then
			IDS[#IDS + 1] = defID
		end
	end
	return IDS
end

local function slopeRule(CLASS)
	if CLASS.float then
		return CLASS.high <= 0 and SLOPE_NONE or SLOPE_FLOAT
	end
	return CLASS.level and SLOPE_LEVEL or SLOPE_POINT
end

function BuildGM:classes()
	local BY_KEY = {} ---@type table<string, table>
	for _, defID in ipairs(self:buildingIDs()) do
		local unitDef = UnitDefs[defID] ---@type table ArmyGM has the unit
		local CLASS = self:newClass(unitDef)
		if CLASS.xsize % 2 ~= 0 or CLASS.zsize % 2 ~= 0 then
			self:Warn("a footprint of odd squares, left out", unitDef.name, CLASS.xsize, CLASS.zsize)
		else
			CLASS = BY_KEY[CLASS.key] or self:addClass(CLASS, BY_KEY)
			CLASS.DEFS[#CLASS.DEFS + 1] = defID
			self.CLASS_OF[defID] = CLASS
		end
	end
	for _, WINDOW in ipairs(self.WINDOWS) do
		self:rank(WINDOW)
	end
end

function BuildGM:newClass(unitDef) --what the rule reads of a unit def
	local CLASS = {
		xsize = unitDef.xsize, --the footprint facing south, in squares
		zsize = unitDef.zsize,
		dif = unitDef.maxHeightDif, --elmos a square may be above or below the height of the building
		low = -unitDef.maxWaterDepth, --the lowest ground a square may have
		high = -unitDef.minWaterDepth, --the highest
		float = unitDef.floatOnWater == true,
		waterline = unitDef.waterline,
		level = unitDef.levelGround == true,
		needGeo = unitDef.needGeo == true, --the terrain is not enough: it goes on a geo spot
		DEFS = {}, ---@type integer[] the unit def IDs of the class
	}
	CLASS.slope = slopeRule(CLASS)
	local FIELDS = { CLASS.xsize, CLASS.zsize, CLASS.dif, CLASS.low, CLASS.high, CLASS.waterline }
	for k, value in ipairs(FIELDS) do
		FIELDS[k] = string.format("%.17g", value)
	end
	FIELDS[#FIELDS + 1] = tostring(CLASS.float) .. tostring(CLASS.level) .. tostring(CLASS.needGeo)
	CLASS.key = table.concat(FIELDS, " ")
	return CLASS
end

function BuildGM:addClass(CLASS, BY_KEY) --a class and its entries in the windows: one by facing, the same if square
	BY_KEY[CLASS.key] = CLASS
	self.CLASSES[#self.CLASSES + 1] = CLASS
	CLASS.ENTRIES = {} ---@type table<integer, table> facing % 2 -> the entry
	CLASS.ENTRIES[0] = self:addEntry(CLASS, CLASS.xsize / 2, CLASS.zsize / 2)
	CLASS.ENTRIES[1] = CLASS.xsize == CLASS.zsize and CLASS.ENTRIES[0]
		or self:addEntry(CLASS, CLASS.zsize / 2, CLASS.xsize / 2)
	return CLASS
end

function BuildGM:addEntry(CLASS, wide, deep)
	local positive = CLASS.slope == SLOPE_FLOAT
	local WINDOW = nil
	for _, OTHER in ipairs(self.WINDOWS) do
		if OTHER.wide == wide and OTHER.deep == deep and OTHER.positive == positive then
			WINDOW = OTHER
		end
	end
	if not WINDOW then
		WINDOW = { wide = wide, deep = deep, positive = positive, ENTRIES = {} }
		self.WINDOWS[#self.WINDOWS + 1] = WINDOW
	end
	local ENTRY = { CLASS = CLASS, WINDOW = WINDOW, slot = #WINDOW.ENTRIES + 1 }
	WINDOW.ENTRIES[ENTRY.slot] = ENTRY
	return ENTRY
end

local function distinct(VALUES, descending) --VALUES sorted, each once
	table.sort(VALUES, function(a, b)
		if descending then
			return a > b
		end
		return a < b
	end)
	local kept = 0
	for k = 1, #VALUES do
		if kept == 0 or VALUES[k] ~= VALUES[kept] then
			kept = kept + 1
			VALUES[kept] = VALUES[k]
		end
	end
	for k = #VALUES, kept + 1, -1 do
		VALUES[k] = nil
	end
	return VALUES
end

local function placeOf(VALUES, value)
	for k = 1, #VALUES do
		if VALUES[k] == value then
			return k
		end
	end
	return 0
end

--the bounds of the classes of a window in order, and the place of each entry in them: a centre passes the bounds
--up to a place, and with these places an entry fits if its own are not beyond them
function BuildGM:rank(WINDOW)
	local LOWS, HIGHS, LEVELS, POINTS = {}, {}, {}, {} ---@type number[], number[], number[], number[]
	for _, ENTRY in ipairs(WINDOW.ENTRIES) do
		local CLASS = ENTRY.CLASS
		LOWS[#LOWS + 1], HIGHS[#HIGHS + 1] = CLASS.low, CLASS.high
		if CLASS.slope == SLOPE_LEVEL then
			LEVELS[#LEVELS + 1] = CLASS.dif
		elseif CLASS.slope == SLOPE_POINT then
			POINTS[#POINTS + 1] = CLASS.dif
		end
	end
	WINDOW.LOWS, WINDOW.HIGHS = distinct(LOWS), distinct(HIGHS, true) ---@type number[], number[]
	WINDOW.LEVELS, WINDOW.POINTS = distinct(LEVELS, true), distinct(POINTS, true) ---@type number[], number[]
	WINDOW.leastLevel = LEVELS[#LEVELS] or HUGE --a square of corners farther apart than this needs the slow way
	for _, ENTRY in ipairs(WINDOW.ENTRIES) do
		local CLASS = ENTRY.CLASS
		ENTRY.lowPlace, ENTRY.highPlace = placeOf(LOWS, CLASS.low), placeOf(HIGHS, CLASS.high)
		ENTRY.difPlace = placeOf(CLASS.slope == SLOPE_LEVEL and LEVELS or POINTS, CLASS.dif)
	end
	WINDOW.lows, WINDOW.highs, WINDOW.levels, WINDOW.points = #LOWS, #HIGHS, #LEVELS, #POINTS
	--the ends of the bounds, that no value passes: the places of a centre stay between them
	LOWS[0], LOWS[#LOWS + 1] = -HUGE, HUGE
	HIGHS[0], HIGHS[#HIGHS + 1] = HUGE, -HUGE
	LEVELS[0], LEVELS[#LEVELS + 1] = HUGE, -HUGE
	POINTS[0], POINTS[#POINTS + 1] = HUGE, -HUGE
	WINDOW.ROWS = {} ---@type string[] by row of centres from 1: the runs of their codes, see codeRow
	WINDOW.FITS = {} ---@type table<integer, boolean[]> code -> slot of the entry -> it fits
	WINDOW.CODE_OF_MASK = {} ---@type table<number, integer> the entries that fit, as bits -> their code
	WINDOW.CODE_OF_KEY = {} ---@type table<number, integer> the places of a centre in the bounds -> its code
	WINDOW.codes = 0
	self:codeOfMask(WINDOW, 0, {}) --NOTHING
	WINDOW.count = self.blocksX - WINDOW.wide + 1 --centres in a row
end

-- the rule, one centre and one class

--the height of a building with levelGround from the corners of the square up and left of its centre: their
--average, kept within dif of them where it can be
local function levelHeight(average, lowest, highest, dif)
	local low, high = highest - dif, lowest + dif
	if average < low and low < high then
		average = low + 0.01
	end
	if average > high and high > low then
		average = high - 0.01
	end
	return average
end

--CLASS fits on a footprint whose squares go from lowest to highest, from lowestUp to highestUp counting only the
--squares above 0 (HUGE and -HUGE if none), with these corners of the square of the centre and this height at it
local function fitsHere(CLASS, lowest, highest, lowestUp, highestUp, average, cornerLow, cornerHigh, point)
	if lowest < CLASS.low or highest > CLASS.high then
		return false
	end
	local slope = CLASS.slope
	if slope == SLOPE_NONE then
		return true
	end
	local height = point
	if CLASS.level then
		height = levelHeight(average, cornerLow, cornerHigh, CLASS.dif)
	end
	if slope == SLOPE_FLOAT then
		if CLASS.level then
			height = height < 0 and -CLASS.waterline or height
		else
			height = math.max(0, point)
		end
		if lowestUp == HUGE then
			return true
		end
		lowest, highest = lowestUp, highestUp
	end
	return highest - height <= CLASS.dif and height - lowest <= CLASS.dif
end

-- THE SCAN: the corners read once, row by row; blocks of 2 x 2 squares; the lowest and highest square of every
-- window by sliding minimums, along X on a row of blocks and along Z on the rows before. A highest is kept as the
-- lowest of the negated heights: one kind of slide for both

function BuildGM:newScan()
	local deepest, positive = 1, false
	local WIDTHS = {} ---@type table<integer, table> wide -> the slid rows of the blocks: RING[row % depth][channel]
	for _, WINDOW in ipairs(self.WINDOWS) do
		deepest = math.max(deepest, WINDOW.deep)
		positive = positive or WINDOW.positive
		local WIDTH = WIDTHS[WINDOW.wide] or { wide = WINDOW.wide, depth = 1, channels = 2 }
		WIDTH.depth = math.max(WIDTH.depth, WINDOW.deep)
		WIDTH.channels = WINDOW.positive and 4 or WIDTH.channels
		WIDTHS[WINDOW.wide] = WIDTH
		WINDOW.channels = WINDOW.positive and 4 or 2
	end
	local SCAN = {
		BEFORE = {}, --the corners of the row of vertices before, from vertex 0
		CORNERS = {}, --the ones of the row being read
		ring = deepest + 2, --rows of vertices whose centre data are kept
		CENTRES = {}, --by row of vertices % ring: AVERAGE, LOW, HIGH of the square up and left of every vertex, POINT
		BLOCKS = {}, --channel -> the row of blocks: lowest, -highest, and the same for the squares above 0
		channels = positive and 4 or 2,
		WIDTHS = WIDTHS,
		SLIDE = { {}, {}, {}, {} }, --scratch of the slide along X: prefix and suffix minimums of a pair of channels
		BYTES = {}, ---@type integer[] of a row of runs
		FITS = {}, ---@type boolean[] slot -> the entry fits, for a centre done the slow way
	}
	for k = 0, SCAN.ring - 1 do
		SCAN.CENTRES[k] = { AVERAGE = {}, LOW = {}, HIGH = {}, POINT = {} }
	end
	for channel = 1, SCAN.channels do
		SCAN.BLOCKS[channel] = {}
	end
	for _, WIDTH in pairs(WIDTHS) do
		WIDTH.RING = {}
		for k = 0, WIDTH.depth - 1 do
			WIDTH.RING[k] = {}
			for channel = 1, WIDTH.channels do
				WIDTH.RING[k][channel] = {}
			end
		end
	end
	for _, WINDOW in ipairs(self.WINDOWS) do
		WINDOW.PREFIX, WINDOW.SUFFIX = {}, {} --channel -> row; SUFFIX: row % deep -> channel -> row
		for channel = 1, WINDOW.channels do
			WINDOW.PREFIX[channel] = {}
		end
		for k = 0, WINDOW.deep - 1 do
			WINDOW.SUFFIX[k] = {}
			for channel = 1, WINDOW.channels do
				WINDOW.SUFFIX[k][channel] = {}
			end
		end
	end
	return SCAN
end

function BuildGM:scan()
	local SCAN = self:newScan()
	self:readCorners(SCAN, 0)
	for w = 1, self.sideZ do
		SCAN.BEFORE, SCAN.CORNERS = SCAN.CORNERS, SCAN.BEFORE
		self:readCorners(SCAN, w)
		self:centreRow(SCAN, w)
		if w % 2 == 0 then
			self:blockRow(SCAN, w / 2 - 1)
		end
	end
	for _, WINDOW in ipairs(self.WINDOWS) do
		WINDOW.PREFIX, WINDOW.SUFFIX = nil, nil
	end
end

--the corners of the row of vertices w in CORNERS, from vertex 0. GetGroundHeight clamps x and z to the size of the
--map less 1 elmo: on the last vertex of a row or column it interpolates, and the corner comes back from that
function BuildGM:readCorners(SCAN, w)
	local getHeight = Spring.GetGroundHeight
	local CORNERS, BEFORE = SCAN.CORNERS, SCAN.BEFORE
	local sideX = self.sideX
	local last = w == self.sideZ
	local z = last and w * SQUARE - 1 or w * SQUARE
	for v = 0, sideX - 1 do
		local height = getHeight(v * SQUARE, z)
		if last then --along Z from the corner above
			height = BEFORE[v + 1] + (height - BEFORE[v + 1]) / EDGE
		end
		CORNERS[v + 1] = height
	end
	local height = getHeight(sideX * SQUARE - 1, z)
	if last then --the corner of the map, from the triangle of its two neighbours
		height = (height - (1 - EDGE) * (CORNERS[sideX] + BEFORE[sideX + 1])) / (1 - 2 * (1 - EDGE))
	else
		height = CORNERS[sideX] + (height - CORNERS[sideX]) / EDGE
	end
	CORNERS[sideX + 1] = height
end

--for every vertex v from 1 of the row w: the average of the corners of the square up and left of it (the height of
--the middle of that square), its lowest and highest corner, and the height at the vertex
function BuildGM:centreRow(SCAN, w)
	local CENTRES = SCAN.CENTRES[w % SCAN.ring]
	local AVERAGE, LOW, HIGH, POINT = CENTRES.AVERAGE, CENTRES.LOW, CENTRES.HIGH, CENTRES.POINT
	local CORNERS, BEFORE = SCAN.CORNERS, SCAN.BEFORE
	local upLeft, downLeft = BEFORE[1], CORNERS[1]
	for v = 1, self.sideX do
		local upRight, downRight = BEFORE[v + 1], CORNERS[v + 1]
		AVERAGE[v] = (upLeft + upRight + downLeft + downRight) * 0.25
		local low, high = upLeft, upLeft
		low = upRight < low and upRight or low
		high = upRight > high and upRight or high
		low = downLeft < low and downLeft or low
		high = downLeft > high and downLeft or high
		low = downRight < low and downRight or low
		high = downRight > high and downRight or high
		LOW[v], HIGH[v], POINT[v] = low, high, downRight
		upLeft, downLeft = upRight, downRight
	end
end

local function aboveZero(a, b, c, d) --the least and the most of the heights above 0, the most negated; HUGE if none
	local low, high = HUGE, -HUGE
	if a > 0 then
		low, high = a < low and a or low, a > high and a or high
	end
	if b > 0 then
		low, high = b < low and b or low, b > high and b or high
	end
	if c > 0 then
		low, high = c < low and c or low, c > high and c or high
	end
	if d > 0 then
		low, high = d < low and d or low, d > high and d or high
	end
	return low, -high
end

--the row r of blocks from 0, made of the squares of the rows of vertices 2r + 1 and 2r + 2; then its windows
function BuildGM:blockRow(SCAN, r)
	local UP = SCAN.CENTRES[(2 * r + 1) % SCAN.ring].AVERAGE
	local DOWN = SCAN.CENTRES[(2 * r + 2) % SCAN.ring].AVERAGE
	local LOWEST, HIGHEST = SCAN.BLOCKS[1], SCAN.BLOCKS[2] --HIGHEST negated
	local LOWEST_UP, HIGHEST_UP = SCAN.BLOCKS[3], SCAN.BLOCKS[4]
	for b = 1, self.blocksX do
		local a, c, d, e = UP[2 * b - 1], UP[2 * b], DOWN[2 * b - 1], DOWN[2 * b]
		local low, high = a, a
		low = c < low and c or low
		high = c > high and c or high
		low = d < low and d or low
		high = d > high and d or high
		low = e < low and e or low
		high = e > high and e or high
		LOWEST[b], HIGHEST[b] = low, -high
		if LOWEST_UP then
			LOWEST_UP[b], HIGHEST_UP[b] = aboveZero(a, c, d, e)
		end
	end
	for _, WIDTH in pairs(SCAN.WIDTHS) do
		local ROWS = WIDTH.RING[r % WIDTH.depth]
		for channel = 1, WIDTH.channels, 2 do
			local BLOCKS = SCAN.BLOCKS
			self:slideRow(SCAN, BLOCKS[channel], BLOCKS[channel + 1], WIDTH.wide, ROWS[channel], ROWS[channel + 1])
		end
	end
	for _, WINDOW in ipairs(self.WINDOWS) do
		self:slideColumn(SCAN, WINDOW, r)
	end
end

--OUT_LOW[c], OUT_HIGH[c]: the least of LOW and of HIGH from c to c + wide - 1, wherever they are all in the row: at
--once up to 3, else by van Herk, from prefix and suffix minimums on stretches of wide values
function BuildGM:slideRow(SCAN, LOW, HIGH, wide, OUT_LOW, OUT_HIGH)
	local n = self.blocksX
	if wide == 1 then
		for c = 1, n do
			OUT_LOW[c], OUT_HIGH[c] = LOW[c], HIGH[c]
		end
		return
	elseif wide <= 3 then
		local last = wide == 3 and 2 or 1
		for c = 1, n - last do
			local low, high = LOW[c], HIGH[c]
			local a, b = LOW[c + 1], HIGH[c + 1]
			low, high = a < low and a or low, b < high and b or high
			if wide == 3 then
				a, b = LOW[c + 2], HIGH[c + 2]
				low, high = a < low and a or low, b < high and b or high
			end
			OUT_LOW[c], OUT_HIGH[c] = low, high
		end
		return
	end
	local PREFIX_LOW, PREFIX_HIGH, SUFFIX_LOW, SUFFIX_HIGH = SCAN.SLIDE[1], SCAN.SLIDE[2], SCAN.SLIDE[3], SCAN.SLIDE[4]
	local low, high = HUGE, HUGE
	for c = 1, n do
		local a, b = LOW[c], HIGH[c]
		if (c - 1) % wide == 0 then
			low, high = a, b
		else
			low, high = a < low and a or low, b < high and b or high
		end
		PREFIX_LOW[c], PREFIX_HIGH[c] = low, high
	end
	for c = n, 1, -1 do
		local a, b = LOW[c], HIGH[c]
		if c % wide == 0 or c == n then
			low, high = a, b
		else
			low, high = a < low and a or low, b < high and b or high
		end
		SUFFIX_LOW[c], SUFFIX_HIGH[c] = low, high
	end
	for c = 1, n - wide + 1 do
		local a, b = SUFFIX_LOW[c], PREFIX_LOW[c + wide - 1]
		OUT_LOW[c] = a < b and a or b
		a, b = SUFFIX_HIGH[c], PREFIX_HIGH[c + wide - 1]
		OUT_HIGH[c] = a < b and a or b
	end
end

local function leastOf(LOW, HIGH, OTHER_LOW, OTHER_HIGH, OUT_LOW, OUT_HIGH, n) --of two pairs of rows
	for c = 1, n do
		local a, b = LOW[c], OTHER_LOW[c]
		OUT_LOW[c] = a < b and a or b
		a, b = HIGH[c], OTHER_HIGH[c]
		OUT_HIGH[c] = a < b and a or b
	end
end

local function copyOf(LOW, HIGH, OUT_LOW, OUT_HIGH, n)
	for c = 1, n do
		OUT_LOW[c], OUT_HIGH[c] = LOW[c], HIGH[c]
	end
end

--the same along Z, on the rows of the width of the window: a prefix on the stretch of deep rows of r, and the
--suffixes of a stretch when it is complete; then the windows of centres that end at the row r of blocks, if any,
--are the least of a suffix and the prefix, coded
function BuildGM:slideColumn(SCAN, WINDOW, r)
	local deep, n = WINDOW.deep, WINDOW.count
	local WIDTH = SCAN.WIDTHS[WINDOW.wide]
	local ROWS = WIDTH.RING[r % WIDTH.depth]
	if deep == 1 then
		self:codeRow(SCAN, WINDOW, r, ROWS, ROWS)
		return
	end
	local step = r % deep
	local PREFIX = WINDOW.PREFIX
	for channel = 1, WINDOW.channels, 2 do
		local LOW, HIGH = PREFIX[channel], PREFIX[channel + 1]
		if step == 0 then
			copyOf(ROWS[channel], ROWS[channel + 1], LOW, HIGH, n)
		else
			leastOf(ROWS[channel], ROWS[channel + 1], LOW, HIGH, LOW, HIGH, n)
		end
	end
	if step == deep - 1 then
		for k = r, r - deep + 1, -1 do
			local SOURCE, OUT = WIDTH.RING[k % WIDTH.depth], WINDOW.SUFFIX[k % deep]
			for channel = 1, WINDOW.channels, 2 do
				local LOW, HIGH = SOURCE[channel], SOURCE[channel + 1]
				if k == r then
					copyOf(LOW, HIGH, OUT[channel], OUT[channel + 1], n)
				else
					local AFTER = WINDOW.SUFFIX[(k + 1) % deep]
					leastOf(LOW, HIGH, AFTER[channel], AFTER[channel + 1], OUT[channel], OUT[channel + 1], n)
				end
			end
		end
		self:codeRow(SCAN, WINDOW, r - deep + 1, PREFIX, PREFIX)
	elseif r >= deep then
		self:codeRow(SCAN, WINDOW, r - deep + 1, WINDOW.SUFFIX[(r - deep + 1) % deep], PREFIX)
	end
end

-- the codes: what fits on a centre, as one byte of the window

function BuildGM:codeOfMask(WINDOW, mask, FITS) --the code of the entries that fit; nil past MAX_CODES
	local code = WINDOW.CODE_OF_MASK[mask]
	if code or WINDOW.codes >= MAX_CODES then
		return code
	end
	code = WINDOW.codes + 1
	WINDOW.codes = code
	WINDOW.CODE_OF_MASK[mask] = code
	local OWN = {}
	for slot = 1, #WINDOW.ENTRIES do
		OWN[slot] = FITS[slot] == true
	end
	WINDOW.FITS[code] = OWN
	return code
end

--the code of a centre from its places in the bounds: depths passed from below and above, slopes against the level
--and the point height
function BuildGM:codeOfKey(WINDOW, key, lowPlace, highPlace, levelPlace, pointPlace)
	local FITS, mask = {}, 0 ---@type boolean[], number
	for slot, ENTRY in ipairs(WINDOW.ENTRIES) do
		local slope = ENTRY.CLASS.slope
		local fits = ENTRY.lowPlace <= lowPlace and ENTRY.highPlace <= highPlace
		if slope == SLOPE_LEVEL then
			fits = fits and ENTRY.difPlace <= levelPlace
		elseif slope == SLOPE_POINT then
			fits = fits and ENTRY.difPlace <= pointPlace
		end
		FITS[slot] = fits
		mask = fits and mask + 2 ^ (slot - 1) or mask
	end
	local code = self:codeOfMask(WINDOW, mask, FITS) or self:tooManyCodes(WINDOW)
	WINDOW.CODE_OF_KEY[key] = code
	return code
end

function BuildGM:tooManyCodes(WINDOW) --the code of a centre where nothing fits, in place of a new one
	if not WINDOW.full then
		WINDOW.full = true
		self:Warn(
			"more than",
			MAX_CODES,
			"codes for the window",
			WINDOW.wide,
			WINDOW.deep,
			": some centres fit nothing"
		)
	end
	return NOTHING
end

local function least(A, B, c)
	local a, b = A[c], B[c]
	return a < b and a or b
end

--one centre the slow way: every entry by the rule
function BuildGM:codeOfCentre(SCAN, WINDOW, SUFFIX, PREFIX, c, CENTRES, v)
	local lowest, highest = least(SUFFIX[1], PREFIX[1], c), -least(SUFFIX[2], PREFIX[2], c)
	local lowestUp, highestUp = HUGE, -HUGE
	if WINDOW.positive then
		lowestUp, highestUp = least(SUFFIX[3], PREFIX[3], c), -least(SUFFIX[4], PREFIX[4], c)
	end
	local average, low, high, point = CENTRES.AVERAGE[v], CENTRES.LOW[v], CENTRES.HIGH[v], CENTRES.POINT[v]
	local FITS, mask = SCAN.FITS, 0 ---@type boolean[], number
	for slot, ENTRY in ipairs(WINDOW.ENTRIES) do
		local fits = fitsHere(ENTRY.CLASS, lowest, highest, lowestUp, highestUp, average, low, high, point)
		FITS[slot] = fits
		mask = fits and mask + 2 ^ (slot - 1) or mask
	end
	return self:codeOfMask(WINDOW, mask, FITS) or self:tooManyCodes(WINDOW)
end

--the codes of the row of centres row (from 0) of a window, from the least of the suffix and prefix of its channels,
--as runs in ROWS[row + 1]: 3 bytes for each, the first centre from 1 on 2 bytes and the code. The places of a centre
--in the bounds start from the ones of the centre before: on the next one they seldom change
function BuildGM:codeRow(SCAN, WINDOW, row, SUFFIX, PREFIX)
	local CENTRES = SCAN.CENTRES[(2 * row + WINDOW.deep) % SCAN.ring]
	local AVERAGE, LOW, HIGH, POINT = CENTRES.AVERAGE, CENTRES.LOW, CENTRES.HIGH, CENTRES.POINT
	local LOWEST, OTHER_LOWEST, HIGHEST, OTHER_HIGHEST = SUFFIX[1], PREFIX[1], SUFFIX[2], PREFIX[2]
	local LOWS, HIGHS, LEVELS, POINTS = WINDOW.LOWS, WINDOW.HIGHS, WINDOW.LEVELS, WINDOW.POINTS
	local levels, points = WINDOW.levels, WINDOW.points
	local highs1, levels1, points1 = WINDOW.highs + 1, levels + 1, points + 1
	local lowPlace, highPlace, levelPlace, pointPlace = 0, 0, 0, 0
	local leastLevel, slow = WINDOW.leastLevel, WINDOW.positive
	local CODE_OF_KEY = WINDOW.CODE_OF_KEY
	local BYTES, bytes, last = SCAN.BYTES, 0, -1
	local v = WINDOW.wide - 2 --the vertex of the centre
	for c = 1, WINDOW.count do
		v = v + 2
		local code ---@type integer
		if slow or HIGH[v] - LOW[v] > leastLevel then
			code = self:codeOfCentre(SCAN, WINDOW, SUFFIX, PREFIX, c, CENTRES, v)
		else
			local a, b = LOWEST[c], OTHER_LOWEST[c]
			local lowest = a < b and a or b
			a, b = HIGHEST[c], OTHER_HIGHEST[c]
			local highest = a < b and -a or -b
			while LOWS[lowPlace] > lowest do
				lowPlace = lowPlace - 1
			end
			while LOWS[lowPlace + 1] <= lowest do
				lowPlace = lowPlace + 1
			end
			while HIGHS[highPlace] < highest do
				highPlace = highPlace - 1
			end
			while HIGHS[highPlace + 1] >= highest do
				highPlace = highPlace + 1
			end
			local key = 0
			if lowPlace > 0 and highPlace > 0 then
				if highest - lowest <= leastLevel then --the average is between them: every level slope passes
					levelPlace = levels
				elseif levels > 0 then
					local height = AVERAGE[v]
					local most, other = highest - height, height - lowest
					most = other > most and other or most
					while LEVELS[levelPlace] < most do
						levelPlace = levelPlace - 1
					end
					while LEVELS[levelPlace + 1] >= most do
						levelPlace = levelPlace + 1
					end
				end
				if points > 0 then
					local height = POINT[v]
					local most, other = highest - height, height - lowest
					most = other > most and other or most
					while POINTS[pointPlace] < most do
						pointPlace = pointPlace - 1
					end
					while POINTS[pointPlace + 1] >= most do
						pointPlace = pointPlace + 1
					end
				end
				key = ((lowPlace * highs1 + highPlace) * levels1 + levelPlace) * points1 + pointPlace
				code = CODE_OF_KEY[key] or self:codeOfKey(WINDOW, key, lowPlace, highPlace, levelPlace, pointPlace)
			else
				code = NOTHING
			end
		end
		if code ~= last then
			BYTES[bytes + 1], BYTES[bytes + 2], BYTES[bytes + 3] = math.floor(c / BYTE), c % BYTE, code
			bytes = bytes + 3
			last = code
		end
	end
	WINDOW.ROWS[row + 1] = string.char(unpack(BYTES, 1, bytes) --[[@as integer]])
end

-- READING

local function snap(position, size) --Pos2BuildPos on one axis, for a footprint of size squares on it
	if size % 4 == 2 then
		return math.floor(position / BLOCK) * BLOCK + SQUARE
	end
	return math.floor((position + SQUARE) / BLOCK) * BLOCK
end

---@param RUNS string
---@param run integer
local function firstOf(RUNS, run) --the first centre of a run of a row of codes
	local k = 3 * run - 2
	return string.byte(RUNS, k) * BYTE + string.byte(RUNS, k + 1)
end

local function runOf(RUNS, c) --the run of a row of codes that holds the centre c from 1
	local low, high = 1, #RUNS / 3
	while low < high do
		local middle = math.floor((low + high + 1) / 2)
		if firstOf(RUNS, middle) <= c then
			low = middle
		else
			high = middle - 1
		end
	end
	return low
end

function BuildGM:ClassOf(defID) --the class of a building, nil if it has none: see newClass
	return self.CLASS_OF[defID]
end

--x, z where the engine puts the centre of defID asked at x, z: on the grid of BLOCK elmos (Pos2BuildPos)
function BuildGM:Snap(defID, x, z, facing)
	local unitDef = UnitDefs[defID]
	local xsize, zsize = unitDef.xsize, unitDef.zsize
	if (facing or 0) % 2 == 1 then
		xsize, zsize = zsize, xsize
	end
	return snap(x, xsize), snap(z, zsize)
end

--the entry of the class of defID for the facing, and its centre for x, z in the window: column and row from 0; nil
--without a class or with the footprint out of the map
function BuildGM:centreOf(defID, x, z, facing)
	local CLASS = self.CLASS_OF[defID]
	if not CLASS then
		return
	end
	local ENTRY = CLASS.ENTRIES[(facing or 0) % 2]
	local WINDOW = ENTRY.WINDOW
	local column = (snap(x, 2 * WINDOW.wide) / SQUARE - WINDOW.wide) / 2
	local row = (snap(z, 2 * WINDOW.deep) / SQUARE - WINDOW.deep) / 2
	if column < 0 or row < 0 or column >= WINDOW.count or row > self.blocksZ - WINDOW.deep then
		return
	end
	return ENTRY, column, row
end

--true if the terrain lets defID stand with its centre snapped from x, z: depths and slope, nothing in the way
--looked at; false out of the map or without a class
function BuildGM:Fits(defID, x, z, facing)
	local ENTRY, column, row = self:centreOf(defID, x, z, facing)
	if not ENTRY then
		return false
	end
	local WINDOW = ENTRY.WINDOW
	return WINDOW.FITS[string.byte(WINDOW.ROWS[row + 1], 3 * runOf(WINDOW.ROWS[row + 1], column + 1))][ENTRY.slot]
end

function BuildGM:centresIn(X, size, count) --the first and last centre from 0 in the cells X of the grid along an axis
	local cellSquares = self.ai.gridgm.gridSize / SQUARE
	local first = math.ceil(((X - 1) * cellSquares - size) / 2)
	local last = math.floor((X * cellSquares - 1 - size) / 2)
	return math.max(0, first), math.min(count - 1, last)
end

--the centres in the cell i where the terrain lets defID stand with the facing, in OUT: x, z in a row; how many
function BuildGM:SitesIn(defID, i, facing, OUT)
	local CLASS = self.CLASS_OF[defID]
	local count = 0
	if CLASS then
		local ENTRY = CLASS.ENTRIES[(facing or 0) % 2]
		local WINDOW, slot = ENTRY.WINDOW, ENTRY.slot
		local X, Z = self.ai.gridgm:IndexToGrid(i)
		local firstColumn, lastColumn = self:centresIn(X, WINDOW.wide, WINDOW.count)
		local firstRow, lastRow = self:centresIn(Z, WINDOW.deep, self.blocksZ - WINDOW.deep + 1)
		for row = firstRow, lastColumn >= firstColumn and lastRow or -1 do
			local RUNS = WINDOW.ROWS[row + 1]
			local runs = #RUNS / 3
			local run = runOf(RUNS, firstColumn + 1)
			local z = (2 * row + WINDOW.deep) * SQUARE
			for column = firstColumn, lastColumn do
				while run < runs and firstOf(RUNS, run + 1) <= column + 1 do
					run = run + 1
				end
				if WINDOW.FITS[string.byte(RUNS, 3 * run)][slot] then
					OUT[2 * count + 1], OUT[2 * count + 2] = (2 * column + WINDOW.wide) * SQUARE, z
					count = count + 1
				end
			end
		end
	end
	for k = #OUT, 2 * count + 1, -1 do
		OUT[k] = nil
	end
	return count
end

--the height of the corner v, w of the squares now; on the last row or column from where GetGroundHeight reads it
function BuildGM:corner(v, w)
	local getHeight = Spring.GetGroundHeight
	local lastX, lastZ = v == self.sideX, w == self.sideZ
	if lastX and lastZ then
		local height = getHeight(v * SQUARE - 1, w * SQUARE - 1)
		return (height - (1 - EDGE) * (self:corner(v - 1, w) + self:corner(v, w - 1))) / (1 - 2 * (1 - EDGE))
	elseif lastX then
		local before = getHeight((v - 1) * SQUARE, w * SQUARE)
		return before + (getHeight(v * SQUARE - 1, w * SQUARE) - before) / EDGE
	elseif lastZ then
		local before = getHeight(v * SQUARE, (w - 1) * SQUARE)
		return before + (getHeight(v * SQUARE, w * SQUARE - 1) - before) / EDGE
	end
	return getHeight(v * SQUARE, w * SQUARE)
end

--the height h the engine gives defID with its centre snapped from x, z, which the squares are checked against
--(GetBuildHeight), on the ground of now; nil out of the map or without a class
function BuildGM:Height(defID, x, z, facing)
	local ENTRY, column, row = self:centreOf(defID, x, z, facing)
	if not ENTRY then
		return
	end
	local CLASS, WINDOW = ENTRY.CLASS, ENTRY.WINDOW
	local v, w = 2 * column + WINDOW.wide, 2 * row + WINDOW.deep
	local point = self:corner(v, w)
	if not CLASS.level then
		return CLASS.float and math.max(0, point) or point
	end
	local upLeft, upRight, downLeft = self:corner(v - 1, w - 1), self:corner(v, w - 1), self:corner(v - 1, w)
	local low = math.min(upLeft, upRight, downLeft, point)
	local high = math.max(upLeft, upRight, downLeft, point)
	local height = levelHeight((upLeft + upRight + downLeft + point) * 0.25, low, high, CLASS.dif)
	if CLASS.float and height < 0 then
		height = -CLASS.waterline
	end
	return height
end
