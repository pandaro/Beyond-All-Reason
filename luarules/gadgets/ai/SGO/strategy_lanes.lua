--the lanes of StrategyAM (the user, 9 December 2026): the enemy a team faces and the line it holds, from the starts alone,
--once at the start. The enemy it faces is the enemy start closest to the reflection of its own start: the maps are made
--symmetric about the centre or about one of the two axes, and the reflection that falls closest to an enemy start says
--which. The lane is the segment orthogonal to the line from the start to that enemy, halfway, as long as the front of the
--team: on each side half the way to the ally next to it there, at most half of LANE_MAX. It is cut to the kind of its
--middle (land or sea, ZonesGM); a lane in the sea is all the sea it crosses
StrategyLanes = {}

--TEMPORARY. Elmos: the longest lane, without allies at its sides. About the front of one player on a map for 8 to 16
local LANE_MAX = 3000
local STEP = 64 --elmos between two points of a lane that are read, about two squares of ZonesGM
--elmos: two reflections that fall within this of an enemy start are as good, the start boxes are not exact
local FACING_TOLERANCE = 300

StrategyLanes.LANE_MAX = LANE_MAX

--the three reflections of x, z on a map of width by height: about the centre, about the axis across x (x mirrored) and
--about the axis across z; in OUT, as { x, z, name }
function StrategyLanes.Reflections(x, z, width, height, OUT)
	OUT[1] = { x = width - x, z = height - z, name = "centre" }
	OUT[2] = { x = width - x, z = z, name = "x" }
	OUT[3] = { x = x, z = height - z, name = "z" }
	return OUT
end

local function distance(ax, az, bx, bz)
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

--the enemy start closest to a reflection of START, of the reflection that falls closest to one. ENEMIES: { team, x, z }
--by team. A map symmetric both ways has two reflections on enemy starts: of those that fall within FACING_TOLERANCE of
--the closest, the enemy closest to START, the one straight in front. Its team, the name of the reflection, and how far it
--fell from that start; nil without enemies. Of two equal, the first reflection (the centre, then x, then z)
function StrategyLanes.Facing(START, ENEMIES, width, height)
	local CANDIDATES, closest = {}, math.huge
	for _, REFLECTION in ipairs(StrategyLanes.Reflections(START.x, START.z, width, height, {})) do
		local best, bestDistance = nil, math.huge
		for _, ENEMY in ipairs(ENEMIES) do
			local d = distance(REFLECTION.x, REFLECTION.z, ENEMY.x, ENEMY.z)
			if d < bestDistance then
				best, bestDistance = ENEMY, d
			end
		end
		CANDIDATES[#CANDIDATES + 1] = { ENEMY = best, name = REFLECTION.name, distance = bestDistance }
		closest = math.min(closest, bestDistance)
	end
	local chosen, ahead = nil, math.huge ---@type table?, number
	for _, CANDIDATE in ipairs(CANDIDATES) do
		local ENEMY = CANDIDATE.ENEMY
		if ENEMY and CANDIDATE.distance <= closest + FACING_TOLERANCE then
			local d = distance(START.x, START.z, ENEMY.x, ENEMY.z)
			if d < ahead then
				chosen, ahead = CANDIDATE, d
			end
		end
	end
	if chosen then
		return chosen.ENEMY, chosen.name, chosen.distance
	end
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
---@field reflection string the reflection that found it: centre, x or z
---@field kind string land or sea
---@field x1 number
---@field z1 number
---@field x2 number
---@field z2 number
---@field x number the middle of the segment
---@field z number
---@field distance number from the start to the enemy start it faces

--the lane of a team. START: { x, z }; ENEMIES and ALLIES: { team, x, z }, the allies without the team; map: { width,
--height, kindAt, laneMax }. Nil without enemies or with the enemy on the start
---@return StrategyLane?
function StrategyLanes.Lane(START, ENEMIES, ALLIES, map)
	local ENEMY, reflection = StrategyLanes.Facing(START, ENEMIES, map.width, map.height)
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
