GridGM = class(Module)

function GridGM:Name()
	return "GridGM"
end

function GridGM:internalName()
	return "gridgm"
end

function GridGM:Scope()
	return "global"
end

function GridGM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("GridGM START")
	self:basicGridInfo()
	self:createCells()
	self:buildNeighbours()
	self:resetFlood()
	self.KERNELS = {} ---@type table<number, table?> range -> edge -> the weights of Spread, made the first time
	self.trimCells = {} ---@type integer[] the cells of Trim
	self.distanceCells = {} ---@type integer[] the queue of Distances
	self:EchoDebug("GridGM STOP")
end

local MAX_STAMP = 16777215 --CAUTION: the engine's numbers are floats, integers are exact up to 2^24

local function clearTail(list, n) --drop what a longer use left in list after n
	local k = n + 1
	while list[k] ~= nil do
		list[k] = nil
		k = k + 1
	end
end

-- geometry

function GridGM:basicGridInfo() --capture the map size and set the grid geometry
	local mapSize = self.map:MapDimensions()
	self.elmoMapSizeX = mapSize.x * 8
	self.elmoMapSizeZ = mapSize.z * 8
	self.gridSize = 256 --the only place in SGO that holds the cell size
	self.gridSizeHalf = self.gridSize / 2
	self.gridSideX = self.elmoMapSizeX / self.gridSize
	self.gridSideZ = self.elmoMapSizeZ / self.gridSize
	self.gridSideMax = math.max(self.gridSideX, self.gridSideZ)
	self.gridArea = self.gridSideX * self.gridSideZ
	if self.DebugEnabled then
		self:EchoDebug("grid size", self.gridSize, "grid area", self.gridArea, self.gridSideX, self.gridSideZ)
	end
end

function GridGM:createCells() --the cells of the grid, one for every index
	self.CELLS = {} ---@type table<integer, table>
	for X = 1, self.gridSideX do
		for Z = 1, self.gridSideZ do
			local i = self:GridToIndex(X, Z)
			local CELL = {}
			CELL.INDEX = i --the cell index in CELLS
			CELL.X = X --the cell coordinate X on the grid
			CELL.Z = Z --the cell coordinate Z on the grid
			CELL.POS = self:cellCentre(X, Z) --the cell position
			self.CELLS[i] = CELL
		end
	end
end

function GridGM:cellCentre(X, Z) --a new position at the centre of the cell X, Z, on the ground
	local POS = {}
	POS.x = X * self.gridSize - self.gridSizeHalf
	POS.z = Z * self.gridSize - self.gridSizeHalf
	POS.y = self.map:GetGroundHeight(POS.x, POS.z)
	return POS
end

-- conversions

function GridGM:GridToIndex(X, Z) --the index of the cell X, Z in CELLS: X outside, Z inside
	return (X - 1) * self.gridSideZ + Z
end

function GridGM:IndexToGrid(i) --the X, Z of the cell i
	local CELL = self.CELLS[i]
	return CELL.X, CELL.Z
end

function GridGM:IsCellInGrid(X, Z)
	if X < 1 or Z < 1 or X > self.gridSideX or Z > self.gridSideZ then
		return nil
	end
	return true
end

function GridGM:PosToGrid(pos)
	return self:RawPosToGrid(pos.x, pos.y, pos.z)
end

function GridGM:RawPosToGrid(x, y, z)
	local X = math.ceil(x / self.gridSize)
	local Z = math.ceil(z / self.gridSize)
	if self.DebugEnabled and not self:IsCellInGrid(X, Z) then
		self:EchoDebug(X, Z, "is out of GRID", x, z)
	end
	return X, Z
end

function GridGM:PosToIndex(pos) --the index of the cell holding pos, nil out of the grid
	return self:RawPosToIndex(pos.x, pos.z)
end

function GridGM:RawPosToIndex(x, z) --the index of the cell holding x, z, nil out of the grid
	local X, Z = self:RawPosToGrid(x, nil, z)
	if not self:IsCellInGrid(X, Z) then
		return
	end
	return self:GridToIndex(X, Z)
end

function GridGM:PosToCell(pos) --the cell of CELLS holding pos, nil out of the grid
	local i = self:PosToIndex(pos)
	if not i then
		return
	end
	return self.CELLS[i]
end

function GridGM:RawPosToCell(x, z) --the cell of CELLS holding x, z, nil out of the grid
	local i = self:RawPosToIndex(x, z)
	if not i then
		return
	end
	return self.CELLS[i]
end

function GridGM:GridToPos(X, Z) --a new position at the centre of the cell X, Z, nil out of the grid
	if not self:IsCellInGrid(X, Z) then
		self:Warn(X, Z, "is not in the grid")
		return
	end
	return self:cellCentre(X, Z)
end

function GridGM:GridToRawPos(X, Z) --x, y, z of the centre of the cell X, Z, nil out of the grid
	local POS = self:GridToPos(X, Z)
	if not POS then
		return
	end
	return POS.x, POS.y, POS.z
end

function GridGM:RawPosIsInMap(x, y, z) --x, y, z back if in the map, nil if not
	if (x <= 0) or (x > self.elmoMapSizeX) or (z <= 0) or (z > self.elmoMapSizeZ) then
		if self.DebugEnabled then
			self:EchoDebug("bad position: " .. x .. ", " .. z)
		end
		return nil
	end
	return x, y, z
end

function GridGM:isInMap(pos) --pos back if in the map, nil if not
	if not self:RawPosIsInMap(pos.x, pos.y, pos.z) then
		return nil
	end
	return pos
end

function GridGM:RangeInCells(range) --the range of Spread for a range in elmos, rounded up
	return math.ceil(range / self.gridSize)
end

function GridGM:GetCell(i, layer) --the data of the cell i in layer if marked, nil if not or if i is nil
	return layer:GetMarked(i)
end

-- neighbours

function GridGM:buildNeighbours() --the adjacent cells of every cell, once: no edge checks in the callers
	self.NEIGHBOURS = {} ---@type table<integer, integer[]> index -> the 8 adjacent indexes, edges excluded
	self.NEIGHBOURS4 = {} ---@type table<integer, integer[]> index -> the 4 orthogonal indexes, edges excluded
	self.NEAR = {} ---@type table<integer, integer[]> index -> the 24 indexes within 2 cells, edges excluded: a hole of one cell is crossed
	for i = 1, self.gridArea do
		local X, Z = self:IndexToGrid(i)
		self.NEIGHBOURS[i] = self:adjacentCells(X, Z, false)
		self.NEIGHBOURS4[i] = self:adjacentCells(X, Z, true)
		self.NEAR[i] = self:nearCells(X, Z, 2)
	end
end

function GridGM:adjacentCells(X, Z, orthogonal) --a new list of the indexes next to X, Z in order of index, edges excluded
	local list = {}
	for cellX = X - 1, X + 1 do
		for cellZ = Z - 1, Z + 1 do
			local around = cellX ~= X or cellZ ~= Z
			local straight = cellX == X or cellZ == Z
			if around and (straight or not orthogonal) and self:IsCellInGrid(cellX, cellZ) then
				list[#list + 1] = self:GridToIndex(cellX, cellZ)
			end
		end
	end
	return list
end

function GridGM:nearCells(X, Z, R) --a new list of the indexes within R cells of X, Z in order of index, X, Z and edges excluded
	local list = {}
	self:AreaCells(X, Z, R, list)
	local own = self:GridToIndex(X, Z)
	for n, i in ipairs(list) do
		if i == own then
			table.remove(list, n)
			break
		end
	end
	return list
end

-- flood fill

function GridGM:resetFlood() --the cells seen by a flood carry its stamp: nothing to empty between floods
	self.floodStamp = 0 ---@type integer
	self.floodSeen = {} ---@type integer[] index -> stamp of the last flood that saw the cell
	for i = 1, self.gridArea do
		self.floodSeen[i] = 0
	end
end

function GridGM:nextStamp()
	if self.floodStamp >= MAX_STAMP then
		self:resetFlood()
	end
	self.floodStamp = self.floodStamp + 1
	return self.floodStamp
end

function GridGM:floodFrom(i, accept, out, NEIGHBOURS, stamp) --breadth first from the accepted cell i, out is the queue; return the count
	local seen = self.floodSeen
	seen[i] = stamp
	out[1] = i
	local n, head = 1, 1
	while head <= n do
		local list = NEIGHBOURS[out[head]]
		for k = 1, #list do
			local j = list[k]
			if seen[j] ~= stamp then
				seen[j] = stamp --seen once, accepted or not
				if accept(j) then
					n = n + 1
					out[n] = j
				end
			end
		end
		head = head + 1
	end
	return n
end

function GridGM:Flood(i, accept, out, NEIGHBOURS) --the region connected to i where accept(index) is true, in out (new if nil); return out and the count
	out = out or {}
	local n = 0
	if accept(i) then
		n = self:floodFrom(i, accept, out, NEIGHBOURS or self.NEIGHBOURS, self:nextStamp())
	end
	clearTail(out, n)
	return out, n
end

--a new list of every region where accept(index) is true, ordered by their lowest index
--OUT, optional, is a list of lists to use again, returned with the count: what is after the count is of a longer use
--CELLS, optional, are the only indexes to start from, and the order of the regions
function GridGM:Regions(accept, NEIGHBOURS, OUT, CELLS)
	NEIGHBOURS = NEIGHBOURS or self.NEIGHBOURS
	local stamp = self:nextStamp() --one stamp for the whole grid: a cell belongs to one region only
	local seen = self.floodSeen
	local REGIONS, count = OUT or {}, 0
	for n = 1, CELLS and #CELLS or self.gridArea do
		local i = CELLS and CELLS[n] or n
		if seen[i] ~= stamp then
			seen[i] = stamp
			if accept(i) then
				count = count + 1
				local region = REGIONS[count] or {}
				REGIONS[count] = region
				clearTail(region, self:floodFrom(i, accept, region, NEIGHBOURS, stamp))
			end
		end
	end
	return REGIONS, count
end

-- distances

--the distance in cells of every cell, the diagonal steps too, from the closest of SOURCES, in layer: its default is the one of a
--cell that nothing reaches, the longest side of the map or more
function GridGM:Distances(SOURCES, layer)
	layer:Clear()
	local VALUES, NEIGHBOURS, queue = layer.VALUES, self.NEIGHBOURS, self.distanceCells
	local far, n = layer.default, 0
	for k = 1, #SOURCES do
		local i = SOURCES[k]
		if VALUES[i] == far then --a source can be there twice
			n = n + 1
			queue[n], VALUES[i] = i, 0
		end
	end
	local head = 1
	while head <= n do
		local i = queue[head]
		local list, distance = NEIGHBOURS[i], VALUES[i] + 1
		for k = 1, #list do
			local j = list[k]
			if VALUES[j] == far then
				n = n + 1
				queue[n], VALUES[j] = j, distance
			end
		end
		head = head + 1
	end
end

-- area and ring

function GridGM:AreaCells(X, Z, R, out) --the indexes of the square of cells within R of X, Z in out, edges excluded; return the count
	local n = 0
	for cellX = math.max(1, X - R), math.min(self.gridSideX, X + R) do
		for cellZ = math.max(1, Z - R), math.min(self.gridSideZ, Z + R) do
			n = n + 1
			out[n] = self:GridToIndex(cellX, cellZ)
		end
	end
	clearTail(out, n)
	return n
end

function GridGM:RingCells(X, Z, R, out) --the indexes of the cells exactly R from X, Z (the border of the square) in out, edges excluded; return the count
	local n = 0
	for cellX = X - R, X + R do
		local step = (cellX == X - R or cellX == X + R) and 1 or 2 * R --inner rows: only the first and last Z
		for cellZ = Z - R, Z + R, step do
			if self:IsCellInGrid(cellX, cellZ) then
				n = n + 1
				out[n] = self:GridToIndex(cellX, cellZ)
			end
		end
	end
	clearTail(out, n)
	return n
end

-- spread with decay

local function spreadWeight(dX, dZ, range, edge) --from 1 in the centre to edge at range, 0 out of it; d in cells between centres
	local d = math.sqrt(dX * dX + dZ * dZ)
	if d == 0 then
		return 1
	elseif d > range then
		return 0
	end
	return 1 - (1 - edge) * d / range
end

function GridGM:spreadKernel(range, edge) --the weights of Spread for range and edge, made once
	local KERNELS = self.KERNELS[range]
	if not KERNELS then
		KERNELS = {}
		self.KERNELS[range] = KERNELS
	end
	if not KERNELS[edge] then
		KERNELS[edge] = self:newKernel(range, edge)
	end
	return KERNELS[edge]
end

function GridGM:newKernel(range, edge) --the weights of a disc, row after row: a row is a column of Z for an X
	local kernel = { reach = math.floor(range), half = {}, centre = {}, weight = {} }
	for dX = -kernel.reach, kernel.reach do
		self:newKernelRow(kernel, dX, range, edge)
	end
	return kernel
end

function GridGM:newKernelRow(kernel, dX, range, edge)
	local half = -1 --how far the row goes on both sides of its centre, -1 if it is empty
	while spreadWeight(dX, half + 1, range, edge) > 0 do
		half = half + 1
	end
	local weights = kernel.weight
	kernel.half[#kernel.half + 1] = half
	kernel.centre[#kernel.centre + 1] = #weights + half + 1 --the place in weight of the centre of the row
	for dZ = -half, half do
		weights[#weights + 1] = spreadWeight(dX, dZ, range, edge)
	end
end

--add value * weight to the dense layer around i; range in cells between centres, the longest side of the map at most; the
--weight goes from 1 in i to edge at range: edge 1 is a full disc, 0 a linear decay. TOUCHED, optional, takes the cells
--that were 0, or with min, the cells that fall from min or more to less than min (a negative value: Trim sets them to 0)
function GridGM:Spread(layer, i, value, range, edge, TOUCHED, min)
	local kernel = self:spreadKernel(math.min(range, self.gridSideMax), edge)
	local CELL = self.CELLS[i]
	local X, Z = CELL.X - kernel.reach - 1, CELL.Z --X + row: the X of the row
	local sideX, sideZ = self.gridSideX, self.gridSideZ
	local VALUES, weights, halves = layer.VALUES, kernel.weight, kernel.half
	for row = math.max(1, 1 - X), math.min(#halves, sideX - X) do --only the rows in the grid
		local half = halves[row]
		local base = (X + row - 1) * sideZ --GridToIndex, inline: this runs for every row
		local shift = kernel.centre[row] - base - Z --from an index to its place in weights
		for index = base + math.max(1, Z - half), base + math.min(sideZ, Z + half) do
			local old = VALUES[index]
			local new = old + value * weights[index + shift]
			if TOUCHED and (min and old >= min and new < min or not min and old == 0) then
				TOUCHED[#TOUCHED + 1] = index
			end
			VALUES[index] = new
		end
	end
end

function GridGM:Trim(layer, i, R, min) --the values under min back to 0, in the square of cells within R of i: what a negative Spread leaves
	local X, Z = self:IndexToGrid(i)
	for n = 1, self:AreaCells(X, Z, R, self.trimCells) do
		local index = self.trimCells[n]
		if layer:Get(index) < min then
			layer:Set(index, 0)
		end
	end
end

-- debug drawing

function GridGM:DrawCell(map, i, colour, label, channel) --the cell i, on the map of the module that draws
	local POS, half = self.CELLS[i].POS, self.gridSizeHalf
	local corner1 = { x = POS.x - half, z = POS.z - half }
	local corner2 = { x = POS.x + half, z = POS.z + half }
	map:DrawRectangle(corner1, corner2, colour, label, true, channel)
end

-- layers

function GridGM:NewLayer(resetCell) --a sparse layer of data with the index of CELLS, see GridLayer
	---@diagnostic disable-next-line: call-non-callable
	return GridLayer(resetCell)
end

function GridGM:NewDense(default) --a dense numeric layer with the index of CELLS, see GridDense
	---@diagnostic disable-next-line: call-non-callable
	return GridDense(self.gridArea, default)
end

GridLayer = class(function(layer, resetCell) --the data of one owner over some cells, with the index of CELLS
	layer.CELLS = {} ---@type table<integer, table> index -> data of the cell, made when needed
	layer.LIST = {} ---@type integer[] the index of the marked cells, in order of arrival
	layer.marked = {} --index -> true for the cells in LIST
	layer.resetCell = resetCell --the owner's function that clears the data of a cell, optional
end)

function GridLayer:Get(i) --the data of the cell i, made the first time; it does not mark the cell
	if self.CELLS[i] then
		return self.CELLS[i]
	end
	local CELL = {}
	if self.resetCell then
		self.resetCell(CELL)
	end
	self.CELLS[i] = CELL
	return CELL
end

function GridLayer:GetMarked(i) --the data of the cell i if it is in LIST, nil if not
	if not self.marked[i] then
		return
	end
	return self.CELLS[i]
end

function GridLayer:IsMarked(i)
	return self.marked[i] == true
end

function GridLayer:Mark(i) --put the cell i in LIST, once
	if self.marked[i] then
		return
	end
	self.marked[i] = true
	self.LIST[#self.LIST + 1] = i
end

function GridLayer:Unmark(i) --take the cell i out of LIST keeping the order of the others, and reset it; the table stays
	if not self.marked[i] then
		return
	end
	local LIST = self.LIST
	for n = 1, #LIST do --LIST is short
		if LIST[n] == i then
			table.remove(LIST, n)
			break
		end
	end
	self.marked[i] = nil
	local CELL = self.CELLS[i]
	if self.resetCell and CELL then
		self.resetCell(CELL)
	end
end

function GridLayer:Clear() --reset the cells in LIST and empty it; the tables stay for the next use
	local LIST = self.LIST
	for n = 1, #LIST do
		local i = LIST[n]
		local CELL = self.CELLS[i]
		if self.resetCell and CELL then
			self.resetCell(CELL)
		end
		self.marked[i] = nil
		LIST[n] = nil
	end
end

GridDense = class(function(layer, size, default) --one number for every cell, with the index of CELLS
	layer.VALUES = {} ---@type number[] index -> value
	layer.size = size --the cells of the grid
	layer.default = default or 0 --the value after Clear
	layer:Clear()
end)

function GridDense:Get(i)
	return self.VALUES[i]
end

function GridDense:Set(i, value)
	self.VALUES[i] = value
end

function GridDense:Add(i, value) --add value to the cell i; return the new value
	local sum = self.VALUES[i] + value
	self.VALUES[i] = sum
	return sum
end

function GridDense:Clear() --every cell back to the default
	local VALUES, default = self.VALUES, self.default
	for i = 1, self.size do
		VALUES[i] = default
	end
end

function GridDense:Max() --the highest value and the lowest index that holds it
	local VALUES = self.VALUES ---@type number[]
	local best, bestIndex = VALUES[1], 1
	for i = 2, self.size do
		if VALUES[i] > best then
			best, bestIndex = VALUES[i], i
		end
	end
	return best, bestIndex
end
