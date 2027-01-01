--the line of a side (order 39, pandaro), one code for ours (tactic_line.lua) and for the one of the enemy
--(control_line.lua; order 150, pandaro): from its points, with the way toward the other side, to the points on it, the line
--from edge to edge of the map, and how far ahead of it a place is. Functions with no state: who asks has the tables
FrontLine = {}

--a building of that type is a point of the line: an extractor, or a tower that hits the ground
function FrontLine.IsPoint(UNIT)
	return UNIT.category == "mex" or UNIT.category == "turret" and Toolbox.GuardRange(UNIT) > 0
end

--of the count points XS, ZS the ones on the line, in ON in order across: no other point ahead within 45 degrees; how far
--across every point is, in ACROSS; how many are on it
function FrontLine.On(XS, ZS, count, wayX, wayZ, ON, ACROSS)
	local on = 0
	for p = 1, count do
		local front = true
		for q = 1, count do
			local dx, dz = XS[q] - XS[p], ZS[q] - ZS[p]
			local ahead = dx * wayX + dz * wayZ
			if ahead > 0 and math.abs(dz * wayX - dx * wayZ) < ahead then
				front = false
				break
			end
		end
		if front then
			on = on + 1
			ON[on] = p
		end
		ACROSS[p] = ZS[p] * wayX - XS[p] * wayZ
	end
	Toolbox.ClearTail(ON, on)
	Toolbox.ClearTail(ACROSS, count)
	table.sort(ON, function(a, b)
		return ACROSS[a] < ACROSS[b] or ACROSS[a] == ACROSS[b] and a < b
	end)
	return on
end

--how far from x, z along dx, dz to the edge of the map (just inside it)
local function toEdge(grid, x, z, dx, dz)
	local far = math.huge
	local maxX, maxZ = grid.elmoMapSizeX - 1, grid.elmoMapSizeZ - 1
	if dx > 0 then
		far = math.min(far, (maxX - x) / dx)
	elseif dx < 0 then
		far = math.min(far, (1 - x) / dx)
	end
	if dz > 0 then
		far = math.min(far, (maxZ - z) / dz)
	elseif dz < 0 then
		far = math.min(far, (1 - z) / dz)
	end
	return math.max(far, 0)
end

--the line, in LX, LZ: the on points of ON in order across, the two ends on the edge; how many points, 0 with none on it
function FrontLine.Join(grid, XS, ZS, ON, on, wayX, wayZ, LX, LZ)
	local count = 0
	if on > 0 then
		local acrossX, acrossZ = -wayZ, wayX
		local x, z = XS[ON[1]], ZS[ON[1]]
		local far = toEdge(grid, x, z, -acrossX, -acrossZ)
		LX[1], LZ[1], count = x - far * acrossX, z - far * acrossZ, 1
		for n = 1, on do
			count = count + 1
			LX[count], LZ[count] = XS[ON[n]], ZS[ON[n]]
		end
		x, z = XS[ON[on]], ZS[ON[on]]
		far = toEdge(grid, x, z, acrossX, acrossZ)
		count = count + 1
		LX[count], LZ[count] = x + far * acrossX, z + far * acrossZ
	end
	Toolbox.ClearTail(LX, count)
	Toolbox.ClearTail(LZ, count)
	return count
end

--how far x, z is ahead of the line of count points, along its way, from the point of the line at the same across (past an
--end of it, from that end); negative behind it; 0 without a line
function FrontLine.Ahead(LX, LZ, count, wayX, wayZ, x, z)
	local across, last = z * wayX - x * wayZ, count - 1
	for n = 1, last do
		local ax, az, bx, bz = LX[n], LZ[n], LX[n + 1], LZ[n + 1]
		local from, to = az * wayX - ax * wayZ, bz * wayX - bx * wayZ
		if across <= to or n == last then
			local s = to > from and math.max(0, math.min(1, (across - from) / (to - from))) or 0
			return (x - ax - s * (bx - ax)) * wayX + (z - az - s * (bz - az)) * wayZ
		end
	end
	return 0
end
