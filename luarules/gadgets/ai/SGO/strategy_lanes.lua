--the lanes of StrategyAM (the user, 9 December 2026): the enemy a team faces and the line it holds, from the starts alone.
--The map is made symmetric by a transformation (about the centre, an axis, or a diagonal of a square map); the one of the
--starts is found once a game (Symmetry), and the enemy a team faces is the enemy start closest to the image of its own
--start. The lane is the segment orthogonal to the line from the start to that enemy, halfway, as long as the front of the
--team: on each side half the way to the ally next to it there, at most half of LANE_MAX. It is cut to the kind of its
--middle (land or sea, ZonesGM); a lane in the sea is all the sea it crosses
StrategyLanes = {}

--TEMPORARY. Elmos: the longest lane, without allies at its sides. About the front of one player on a map for 8 to 16
local LANE_MAX = 3000 --@tune 1500 6000
local STEP = 64 --@tune 32 128 elmos between two points of a lane that are read, about two squares of ZonesGM
--elmos: a transformation whose images of the starts fall on average within this of a start of another alliance is a
--symmetry of the starts. Isthmus 4 against 4 (T63c): the centre 64, the diagonal 803 (6 of 8 starts within 540, the
--other two at 1800 and 2360: their images are starts nobody took), the axes about 4000
local FACING_TOLERANCE = 1000 --@tune 500 2000
--elmos: a lane whose middle is this close to the lane of an ally is the same lane (Overlap)
local LANE_OVERLAP = 500 --@tune 250 1000

StrategyLanes.LANE_MAX = LANE_MAX
StrategyLanes.FACING_TOLERANCE = FACING_TOLERANCE
StrategyLanes.LANE_OVERLAP = LANE_OVERLAP

---@class SgoTransform
---@field name string centre, x, z, diagonal or antidiagonal
---@field image fun(x: number, z: number): number, number
---@field error number? of Symmetry: the mean distance from the image of a start to the closest start of another alliance
---@field ahead number? of Symmetry: the mean distance from a start to that start

--the transformations of a map of width by height that may be its symmetry: about the centre, about the axis across x (x
--mirrored), about the axis across z, and on a square map about the diagonal x = z and the other one x + z = width.
---@return SgoTransform[]
function StrategyLanes.Transforms(width, height)
	---@type SgoTransform[]
	local LIST = {
		{
			name = "centre",
			image = function(x, z)
				return width - x, height - z
			end,
		},
		{
			name = "x",
			image = function(x, z)
				return width - x, z
			end,
		},
		{
			name = "z",
			image = function(x, z)
				return x, height - z
			end,
		},
	}
	if width == height then
		LIST[4] = {
			name = "diagonal",
			image = function(x, z)
				return z, x
			end,
		}
		LIST[5] = {
			name = "antidiagonal",
			image = function(x, z)
				return width - z, width - x
			end,
		}
	end
	return LIST
end

local function distance(ax, az, bx, bz)
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

local function pointToSegment(px, pz, ax, az, bx, bz)
	local dx, dz = bx - ax, bz - az
	local length2 = dx * dx + dz * dz
	local t = length2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (pz - az) * dz) / length2)) or 0
	return distance(px, pz, ax + t * dx, az + t * dz)
end

--whether the segments a1-a2 and b1-b2 cross: each has the ends of the other on its two sides
local function cross(ax1, az1, ax2, az2, bx1, bz1, bx2, bz2)
	local function side(ox, oz, ex, ez, px, pz)
		return (ex - ox) * (pz - oz) - (ez - oz) * (px - ox)
	end
	return side(ax1, az1, ax2, az2, bx1, bz1) * side(ax1, az1, ax2, az2, bx2, bz2) < 0
		and side(bx1, bz1, bx2, bz2, ax1, az1) * side(bx1, bz1, bx2, bz2, ax2, az2) < 0
end

--whether two lanes are one: of the same kind, they face the same enemy, cross, or the middle of one is within
--LANE_OVERLAP of the other. The lanes of two allies side by side meet at their ends: those are two
function StrategyLanes.Overlap(A, B)
	if A.kind ~= B.kind then
		return false
	elseif A.facing == B.facing or cross(A.x1, A.z1, A.x2, A.z2, B.x1, B.z1, B.x2, B.z2) then
		return true
	end
	local ax, az, bx, bz = (A.x1 + A.x2) / 2, (A.z1 + A.z2) / 2, (B.x1 + B.x2) / 2, (B.z1 + B.z2) / 2
	return math.min(pointToSegment(ax, az, B.x1, B.z1, B.x2, B.z2), pointToSegment(bx, bz, A.x1, A.z1, A.x2, A.z2))
		< LANE_OVERLAP
end

--of the starts of LIST that are not of the alliance ally, the one closest to x, z and how far; nil if none
local function closestOther(LIST, ally, x, z)
	local best, least = nil, math.huge ---@type table?, number
	for _, OTHER in ipairs(LIST) do
		local d = OTHER.ally ~= ally and distance(x, z, OTHER.x, OTHER.z) or math.huge
		if d < least then
			best, least = OTHER, d
		end
	end
	return best, least
end

--the symmetry of the starts, once a game. STARTS: { team, ally, x, z } of every team with a start. For every
--transformation, its error: the mean distance from the image of every start to the closest start of another alliance;
--its ahead: the mean distance from every start to that start, the enemy it faces. Of the ones with an error within
--FACING_TOLERANCE, the one with the shortest ahead: the enemy straight in front; with none, the one of the least error.
--The chosen one (name, image, error, ahead), and all of them with their numbers, in the order of Transforms; nil without
--two alliances
---@param STARTS table[]
---@param width number
---@param height number
---@return SgoTransform? chosen
---@return SgoTransform[] LIST
function StrategyLanes.Symmetry(STARTS, width, height)
	local LIST = StrategyLanes.Transforms(width, height)
	local anyValid = false
	for _, TRANSFORM in ipairs(LIST) do
		local errors, ahead, count = 0, 0, 0 ---@type number, number, integer
		for _, START in ipairs(STARTS) do
			local x, z = TRANSFORM.image(START.x, START.z)
			local ENEMY, d = closestOther(STARTS, START.ally, x, z)
			if ENEMY then
				errors, count = errors + d, count + 1
				ahead = ahead + distance(START.x, START.z, ENEMY.x, ENEMY.z)
			end
		end
		TRANSFORM.error = count > 0 and errors / count or math.huge
		TRANSFORM.ahead = count > 0 and ahead / count or math.huge
		anyValid = anyValid or TRANSFORM.error <= FACING_TOLERANCE
	end
	local chosen = nil ---@type SgoTransform?
	local least = math.huge
	for _, TRANSFORM in ipairs(LIST) do
		local mean, ahead = TRANSFORM.error or math.huge, TRANSFORM.ahead or math.huge
		if anyValid and mean <= FACING_TOLERANCE then
			chosen, least = ahead < least and TRANSFORM or chosen, math.min(least, ahead)
		elseif not anyValid and mean < least then
			chosen, least = TRANSFORM, mean
		end
	end
	return chosen, LIST
end

--the enemy start closest to the image of START by TRANSFORM (from Symmetry), and how far it fell from it. ENEMIES: {
--team, x, z }; nil without enemies
function StrategyLanes.Facing(START, ENEMIES, TRANSFORM)
	local x, z = TRANSFORM.image(START.x, START.z)
	local best, least = nil, math.huge ---@type table?, number
	for _, ENEMY in ipairs(ENEMIES) do
		local d = distance(x, z, ENEMY.x, ENEMY.z)
		if d < least then
			best, least = ENEMY, d
		end
	end
	return best, least
end

--how far the lane may go on each side of its middle: half the way to the closest ally on that side, an ally that is more
--to the side than ahead or behind (else it shares no front), at most half of laneMax. dirX, dirZ: toward the enemy;
--the side + is toward dirZ, -dirX
function StrategyLanes.Sides(START, ALLIES, dirX, dirZ, laneMax)
	local plus, minus = laneMax / 2, laneMax / 2
	for _, ALLY in ipairs(ALLIES) do
		local px, pz = ALLY.x - START.x, ALLY.z - START.z
		local along, across = px * dirX + pz * dirZ, -px * dirZ + pz * dirX
		if math.abs(across) > math.abs(along) then
			if across > 0 then
				plus = math.min(plus, across / 2)
			else
				minus = math.min(minus, -across / 2)
			end
		end
	end
	return plus, minus
end

--the kind most points of the segment have, from mx, mz along ux, uz, from -minus to plus; of the middle on a tie, land
--if the middle has none. kindAt(x, z): "land", "sea", or nil on an obstacle or out of the map
function StrategyLanes.KindOf(kindAt, mx, mz, ux, uz, plus, minus)
	local land, sea = 0, 0
	for t = -minus, plus, STEP do
		local kind = kindAt(mx + ux * t, mz + uz * t)
		land = land + (kind == "land" and 1 or 0)
		sea = sea + (kind == "sea" and 1 or 0)
	end
	if land ~= sea then
		return land > sea and "land" or "sea"
	end
	return kindAt(mx, mz) or "land"
end

--how far the segment of its kind goes from the middle along ux, uz, up to reach: the last point of the kind before a point
--of the other kind; the obstacles do not stop it
function StrategyLanes.Reach(kindAt, kind, mx, mz, ux, uz, reach)
	local last, seen = 0, false
	for t = 0, reach, STEP do
		local here = kindAt(mx + ux * t, mz + uz * t)
		if here == kind then
			last, seen = t, true
		elseif here and seen then
			break
		end
	end
	return last
end

---@class StrategyLane
---@field facing integer the enemy team it faces
---@field reflection string the transformation that found it: centre, x, z, diagonal or antidiagonal
---@field kind string land or sea
---@field x1 number
---@field z1 number
---@field x2 number
---@field z2 number
---@field x number the middle of the segment
---@field z number
---@field distance number from the start to the enemy start it faces

--the lane of a team. START: { x, z }; ENEMIES and ALLIES: { team, x, z }, the allies without the team; map: { width,
--height, kindAt, laneMax }; TRANSFORM: the symmetry (Symmetry). Nil without enemies or with the enemy on the start
---@return StrategyLane?
function StrategyLanes.Lane(START, ENEMIES, ALLIES, map, TRANSFORM)
	local ENEMY = StrategyLanes.Facing(START, ENEMIES, TRANSFORM)
	local reflection = TRANSFORM.name
	if not ENEMY then
		return nil
	end
	local length = distance(START.x, START.z, ENEMY.x, ENEMY.z)
	if length == 0 then
		return nil
	end
	local dirX, dirZ = (ENEMY.x - START.x) / length, (ENEMY.z - START.z) / length
	local ux, uz = -dirZ, dirX
	local mx, mz = (START.x + ENEMY.x) / 2, (START.z + ENEMY.z) / 2
	local plus, minus = StrategyLanes.Sides(START, ALLIES, dirX, dirZ, map.laneMax or LANE_MAX)
	local kind = StrategyLanes.KindOf(map.kindAt, mx, mz, ux, uz, plus, minus)
	if kind == "sea" then --all the sea it crosses
		local across = distance(0, 0, map.width, map.height)
		plus, minus = across, across
	end
	plus = StrategyLanes.Reach(map.kindAt, kind, mx, mz, ux, uz, plus)
	minus = StrategyLanes.Reach(map.kindAt, kind, mx, mz, -ux, -uz, minus)
	local x1, z1, x2, z2 = mx - ux * minus, mz - uz * minus, mx + ux * plus, mz + uz * plus
	return {
		facing = ENEMY.team,
		reflection = reflection,
		kind = kind,
		x1 = x1,
		z1 = z1,
		x2 = x2,
		z2 = z2,
		x = (x1 + x2) / 2,
		z = (z1 + z2) / 2,
		distance = length,
	}
end
