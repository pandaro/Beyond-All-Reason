---@class ShardMap
---@field ai table the object whose map this is, set by its Init
---@field metalSpots table[]?
---@field geoSpots table[]
local map = {}
-- the metal spots of BAR's api_resource_spot_finder, read from its game rules params when first asked for
map.metalSpots = nil
map.geoSpots = shard_include("spring_lua/geo")

local math_cos = math.cos
local math_sin = math.sin
local math_random = math.random
local math_sqrt = math.sqrt
local math_pi = math.pi
local Spring_GetGroundHeight = Spring.GetGroundHeight

-- FindClosestBuildSite: the rings of candidate sites, in elmos
local BUILD_SITE_SEARCH_RADIUS = 500
local BUILD_SITE_SPACING = 50
local BUILD_SITE_FIRST_RING = 50
local PATH_RADIUS = 8 -- how close to the goal a path must end, in elmos
local WAYPOINT_RADIUS = 64 -- how close to a waypoint a unit counts as there, in elmos
local PATH_END_SLACK = 1.1 -- a path whose next waypoint is within this many radii of the goal reaches it
local ELMOS_PER_SQUARE = 8

function map:FindClosestBuildSite(unittype, builderpos, searchradius, minimumdistance, validFunction) -- returns Position
	-- validFunction takes a position and returns a position or nil if the position is not valid
	validFunction = validFunction or function(position)
		return position
	end
	searchradius = searchradius or BUILD_SITE_SEARCH_RADIUS
	minimumdistance = minimumdistance or BUILD_SITE_SPACING
	local twicePi = math_pi * 2
	local angleIncMult = twicePi / minimumdistance
	local bx, bz = builderpos.x, builderpos.z
	local maxX = Game.mapSizeX --[[@as number]]
	local maxZ = Game.mapSizeZ --[[@as number]]
	for radius = BUILD_SITE_FIRST_RING, searchradius, minimumdistance do
		local angleInc = radius * twicePi * angleIncMult
		local initAngle = math_random() * twicePi
		for angle = initAngle, initAngle + twicePi, angleInc do
			local dx, dz = radius * math_cos(angle), radius * math_sin(angle)
			local x, z = bx + dx, bz + dz
			if x < 0 then
				x = 0
			elseif x > maxX then
				x = maxX
			end
			if z < 0 then
				z = 0
			elseif z > maxZ then
				z = maxZ
			end
			local y = Spring_GetGroundHeight(x, z)
			local buildable, position = self:CanBuildHere(unittype, { x = x, y = y, z = z })
			if buildable then
				position = validFunction(position)
				if position then
					return position
				end
			end
		end
	end
	local lastDitch, lastDitchPos = self:CanBuildHere(unittype, builderpos)
	if lastDitch then
		lastDitchPos = validFunction(lastDitchPos)
		if lastDitchPos then
			return lastDitchPos
		end
	end
end

function map:CanBuildHere(unittype, position) -- returns boolean
	local newX, newY, newZ = Spring.Pos2BuildPos(unittype:ID(), position.x, position.y, position.z)
	local blocked = Spring.TestBuildOrder(unittype:ID(), newX, newY, newZ, 1) == 0
	return not blocked, { x = newX, y = newY, z = newZ }
end

function map:TestMoveOrder(UnitDefID, p) -- returns boolean
	return Spring.TestMoveOrder(UnitDefID, p.x, p.y, p.z)
end

function map:RequestPath(moveClass, POS1, POS2, radius) -- returns a path
	radius = radius or PATH_RADIUS
	if not moveClass then
		return
	end
	if not POS1 or not POS2 then
		return
	end
	local metapath = Spring.RequestPath(moveClass, POS1.x, POS1.y, POS1.z, POS2.x, POS2.y, POS2.z, radius)
	if not metapath then
		return
	end
	local waypoints, pathStartIdx = metapath:GetPathWayPoints()
	if not waypoints then
		return
	end
	if #waypoints == 0 then
		return
	end
	return waypoints, pathStartIdx
end

function map:GetPathObject(moveID, start_x, start_y, start_z, end_x, end_y, end_z, radius)
	if not moveID or not start_x or not start_y or not start_z or not end_x or not end_y or not end_z then
		return
	end
	radius = radius or PATH_RADIUS
	return Spring.RequestPath(moveID, start_x, start_y, start_z, end_x, end_y, end_z, radius)
end

function map:TestPath(moveID, start_x, start_y, start_z, end_x, end_y, end_z, radius, uname)
	local pathObject = self:GetPathObject(moveID, start_x, start_y, start_z, end_x, end_y, end_z, radius)
	if not pathObject then
		return
	end
	radius = radius or WAYPOINT_RADIUS
	local nextPositionX, nextPositionY, nextPositionZ = self:NextPath(pathObject, end_x, end_y, end_z, radius)
	if not nextPositionX then
		return
	end
	if nextPositionX and nextPositionY and nextPositionZ then
		nextPositionY = self:GetGroundHeight(nextPositionX, nextPositionZ)
		local x = end_x - nextPositionX
		local y = end_y - nextPositionY
		local z = end_z - nextPositionZ
		local dist = math_sqrt((x * x) + (y * y) + (z * z))
		if dist <= radius * PATH_END_SLACK then
			return dist, nextPositionX, nextPositionY, nextPositionZ
		end
	end
	local wp = self:GetPathWaypoints(pathObject)
	wp = wp[#wp]
	wp[2] = Spring.GetGroundHeight(wp[1], wp[3])
	local x = end_x - wp[1]
	local y = end_y - wp[2]
	local z = end_z - wp[3]
	local dist = math_sqrt((x * x) + (y * y) + (z * z))
	return dist, wp[1], wp[2], wp[3]
end

function map:NextPath(pathObject, posx, posy, posz, radius)
	if not pathObject or not posx or not posy or not posz then
		return
	end
	radius = radius or WAYPOINT_RADIUS
	local nextPositionX, nextPositionY, nextPositionZ = pathObject:Next(posx, posy, posz, radius)
	return nextPositionX, nextPositionY, nextPositionZ
end

function map:PathTest(moveID, start_x, start_y, start_z, end_x, end_y, end_z, radius)
	if not moveID or not start_x or not start_y or not start_z or not end_x or not end_y or not end_z then
		return
	end
	radius = radius or PATH_RADIUS
	if Spring.RequestPath(moveID, start_x, start_y, start_z, end_x, end_y, end_z, radius) then
		return true
	end
end

function map:GetPathWaypoints(pathObject)
	if not pathObject then
		return
	end
	return pathObject:GetPathWayPoints()
end
function map:GetMapFeatures()
	local fv = Spring.GetAllFeatures()
	if not fv then
		return {}
	end
	local f = {}
	for i = 1, #fv do
		f[i] = Shard:shardify_feature(fv[i])
	end
	return f
end

function map:GetMapFeaturesAt(position, radius)
	local fv = Spring.GetFeaturesInSphere(position.x, position.y, position.z, radius)
	if not fv then
		return {}
	end
	local f = {}
	for i = 1, #fv do
		f[i] = Shard:shardify_feature(fv[i])
	end
	return f
end

-- mex_count is nil until the spot finder ran, and -1 on a metal map, where there are no spots
local function MetalSpots(self)
	local spots = self.metalSpots
	if spots ~= nil then
		return spots
	end
	local count = Spring.GetGameRulesParam("mex_count")
	spots = {}
	for i = 1, count or 0 do
		local x = Spring.GetGameRulesParam("mex_x" .. i) --[[@as number?]]
		local z = Spring.GetGameRulesParam("mex_z" .. i) --[[@as number?]]
		if x ~= nil and z ~= nil then
			local y = Spring.GetGameRulesParam("mex_y" .. i) or Spring.GetGroundHeight(x, z)
			spots[#spots + 1] = { x = x, y = y, z = z }
		end
	end
	if count ~= nil then
		self.metalSpots = spots
	end
	return spots
end

function map:SpotCount() -- returns the nubmer of metal spots
	return #MetalSpots(self)
end

function map:GetSpot(idx) -- returns a Position for the given spot
	return MetalSpots(self)[idx]
end

function map:GetMetalSpots() -- returns a table of spot positions
	local fv = MetalSpots(self)
	local f = {}
	for i = 1, #fv do
		f[i] = fv[i]
	end
	return f
end

function map:GeoCount() -- returns the nubmer of metal spots
	return #self.geoSpots
end

function map:GetGeo(idx)
	return self.geoSpots[idx]
end

function map:GetGeoSpots() -- returns a table of spot positions
	local fv = self.geoSpots
	local f = {}
	for i = 1, #fv do
		f[i] = fv[i]
	end
	return f
end

function map:MapDimensions() -- returns a Position holding the dimensions of the map
	return {
		x = Game.mapSizeX / ELMOS_PER_SQUARE,
		z = Game.mapSizeZ / ELMOS_PER_SQUARE,
		y = 0,
	}
end

function map:MapElmo() -- returns a Position holding the dimensions of the map
	return {
		x = Game.mapSizeX,
		z = Game.mapSizeZ,
		y = 0,
	}
end

function map:MapName() -- returns the name of this map
	return Game.mapName
end

function map:GetWind()
	local _, _, _, strenght = Spring.GetWind()
	return strenght

end

function map:AverageWind() -- returns (minwind+maxwind)/2
	return (Game.windMin + (Game.windMax - Game.windMin) / 2)
end

function map:MinimumWindSpeed() -- returns minimum windspeed
	return Game.windMin
end

function map:MaximumWindSpeed() -- returns maximum wind speed
	return Game.windMax
end

function map:MaximumHeight() -- returns maximum map height
	local _, maxHeight = Spring.GetGroundExtremes()
	return maxHeight
end

function map:MinimumHeight() -- returns minimum map height
	local minHeight = Spring.GetGroundExtremes()
	return minHeight
end

function map:GetGroundHeight(x, z)
	return Spring.GetGroundHeight(x, z)
end

function map:TidalStrength() -- returns tidal strength
	return Game.tidal
end

-- DRAWING FUNCTIONS

-- the team a drawing is filed under: the team of this AI, or of the first team AI in an ally team or global scope
local function drawTeam(ai)
	if ai.id then
		return ai.id
	end
	return ai.AIs and ai.AIs[1] and ai.AIs[1].id
end

function map:DrawRectangle(pos1, pos2, color, label, filled, channel)
	channel = channel or 1
	color = color or {}
	if Script.LuaUI("ShardDrawAddRectangle") then
		Script.LuaUI.ShardDrawAddRectangle(
			pos1.x,
			pos1.z,
			pos2.x,
			pos2.z,
			{ color[1], color[2], color[3], color[4] },
			label,
			filled,
			drawTeam(self.ai),
			channel
		)
	end
end

function map:EraseRectangle(pos1, pos2, color, label, filled, channel)
	channel = channel or 1
	color = color or {}
	if Script.LuaUI("ShardDrawEraseRectangle") then
		Script.LuaUI.ShardDrawEraseRectangle(
			pos1.x,
			pos1.z,
			pos2.x,
			pos2.z,
			{ color[1], color[2], color[3], color[4] },
			label,
			filled,
			drawTeam(self.ai),
			channel
		)
	end
end

function map:DrawCircle(pos, radius, color, label, filled, channel)
	channel = channel or 1
	color = color or {}
	if Script.LuaUI("ShardDrawAddCircle") then
		Script.LuaUI.ShardDrawAddCircle(
			pos.x,
			pos.z,
			radius,
			{ color[1], color[2], color[3], color[4] },
			label,
			filled,
			drawTeam(self.ai),
			channel
		)
	end
end

function map:EraseCircle(pos, radius, color, label, filled, channel)
	channel = channel or 1
	color = color or {}
	if Script.LuaUI("ShardDrawEraseCircle") then
		Script.LuaUI.ShardDrawEraseCircle(
			pos.x,
			pos.z,
			radius,
			{ color[1], color[2], color[3], color[4] },
			label,
			filled,
			drawTeam(self.ai),
			channel
		)
	end
end

function map:DrawLine(pos1, pos2, color, label, arrow, channel)
	channel = channel or 1
	color = color or {}
	if Script.LuaUI("ShardDrawAddLine") then
		Script.LuaUI.ShardDrawAddLine(
			pos1.x,
			pos1.z,
			pos2.x,
			pos2.z,
			{ color[1], color[2], color[3], color[4] },
			label,
			arrow,
			drawTeam(self.ai),
			channel
		)
	end
end

function map:EraseLine(pos1, pos2, color, label, arrow, channel)
	channel = channel or 1
	color = color or {}
	if Script.LuaUI("ShardDrawEraseLine") then
		Script.LuaUI.ShardDrawEraseLine(
			pos1.x,
			pos1.z,
			pos2.x,
			pos2.z,
			{ color[1], color[2], color[3], color[4] },
			label,
			arrow,
			drawTeam(self.ai),
			channel
		)
	end
end

function map:DrawPoint(pos, color, label, channel)
	channel = channel or 1
	color = color or {}
	if Script.LuaUI("ShardDrawAddPoint") then
		Script.LuaUI.ShardDrawAddPoint(
			pos.x,
			pos.z,
			{ color[1], color[2], color[3], color[4] },
			label,
			drawTeam(self.ai),
			channel
		)
	end
end

function map:ErasePoint(pos, color, label, channel)
	channel = channel or 1
	color = color or {}
	if Script.LuaUI("ShardDrawErasePoint") then
		Script.LuaUI.ShardDrawErasePoint(
			pos.x,
			pos.z,
			{ color[1], color[2], color[3], color[4] },
			label,
			drawTeam(self.ai),
			channel
		)
	end
end

function map:EraseAll(channel)
	channel = channel or 1
	if Script.LuaUI("ShardDrawClearShapes") then
		Script.LuaUI.ShardDrawClearShapes(drawTeam(self.ai), channel)
	end
end

function map:DisplayDrawings(onOff)
	if Script.LuaUI("ShardDrawDisplay") then
		Script.LuaUI.ShardDrawDisplay(onOff)
	end
end

function map:SaveTable(tableinput, tablename, filename)
	if Script.LuaUI("ShardSaveTable") then
		Script.LuaUI.ShardSaveTable(tableinput, tablename, filename)
	end
end

-- END DRAWING FUNCTIONS

return map
