shard_include("debug_gm")
shard_include("toolbox")
shard_include("utility")

--order 153 (pandaro): in the opening, for the energy buildings and the first lab, of the places that there are the one with
--the shortest road on foot of who makes it, from where it is now: in a straight line the closest may be up a cliff, a long
--way around (Rustcrown Canyon, Angel Crossing). Methods of PlacementTM (placement_tm.lua)

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition

local KEY_STEP = BuildingsTM.KEY_STEP ---@type integer

function PlacementTM:initRoad()
	---@type table[] the places of roadList: i, n (0: of a cell not opened), x, z, score (minus the distance squared from the
	--builder), road (its length, nil not asked), given
	self.ROAD_PLACES = {}
end

local function lowerKey(a, b) --of two places as close, the lower key
	return a.i * KEY_STEP + a.n < b.i * KEY_STEP + b.n
end

--the places for defID in ROAD_PLACES, from the closest to the builder in a straight line: the free ones of the cells of the
--role opened (with same: of the building defID), not of a lab, and of each cell around the middle of the base that may open
--for it (BuildingsTM:candidates) the closest one, of a lab the one whose door opens (labDoor). How many; 0 after the
--opening
function PlacementTM:roadList(role, defID, builder, same)
	local buildingstm, placesgm, LIST = self.ai.buildingstm, self.ai.placesgm, self.ROAD_PLACES
	local OPEN, CELLS, cells = buildingstm.OPEN, self.NEAR_CELLS, 0
	local x, _, z = spGetUnitPosition(builder.id)
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if not x or not baseX or self.ai.managementtm:OpeningOver() then
		return 0
	end
	for _, i in ipairs(OPEN.LIST) do
		local CELL = OPEN:Get(i)
		if role ~= "lab" and CELL.role == role and (not same or CELL.defID == defID) then
			cells = cells + 1
			CELLS[cells] = i
		end
	end
	local count = cells > 0 and buildingstm:FreePlaces(CELLS, cells, defID, x, z, LIST) or 0
	for k = 1, buildingstm:candidates(role, baseX, baseZ, true) do
		local i = buildingstm.CANDIDATES[k] --[[@as integer]]
		if buildingstm:canOpen(i, role, defID, builder.UNIT) then
			local placeX, placeZ ---@type number?, number?
			if role == "lab" then
				placeX, placeZ = self:labDoor(i, defID)
			else
				local PLACES = placesgm:Places(role, defID, i)
				local least = math.huge
				for n = 1, #PLACES / 2 do
					local distance = Toolbox.DistanceSquared(PLACES[2 * n - 1], PLACES[2 * n], x, z)
					if distance < least then
						placeX, placeZ, least = PLACES[2 * n - 1], PLACES[2 * n], distance
					end
				end
			end
			count = count + 1
			local PLACE = LIST[count] or {}
			LIST[count] = PLACE
			PLACE.i, PLACE.n, PLACE.x, PLACE.z = i, 0, placeX, placeZ
			PLACE.score = -Toolbox.DistanceSquared(placeX, placeZ, x, z)
		end
	end
	for k = 1, count do
		LIST[k].road, LIST[k].given = nil, false
	end
	Utility.Sort(LIST, count, lowerKey)
	return count
end

--of the first count places of ROAD_PLACES not given yet, the one with the shortest road from the builder
--(PathGM:RoadLength, the one of ClosestByRoad), given; with no road to any, the closest in a straight line; nil if none is
--left. The roads are asked from the closest place on, till one is farther in a straight line than the best road: a few
function PlacementTM:nextByRoad(count, defID, builder)
	local pathgm, LIST = self.ai.pathgm, self.ROAD_PLACES
	local x, _, z = spGetUnitPosition(builder.id)
	local best, asked, near = nil, 0, nil ---@type table?, integer, number?
	for k = 1, count do
		local PLACE = LIST[k]
		if not PLACE.given then
			local straight = math.sqrt(-PLACE.score)
			if best and straight >= best.road then
				break
			end
			near, asked = near or straight, asked + 1
			PLACE.road = PLACE.road
				or pathgm:RoadLength(builder.UNIT.mtype, self.ai.alliesam.LAB_LIST, x, z, PLACE.x, PLACE.z)
			if not best or PLACE.road < best.road then
				best = PLACE
			end
		end
	end
	if not best then
		return nil
	end
	best.given = true
	if DebugGM.BLACKBOX then
		local text = "def=%s unit=%d cell=%d x=%d z=%d road=%d straight=%d closest=%d asked=%d of=%d"
		local name, road = self.ai.armygm.DEFS[defID].name, math.min(best.road, 99999)
		local straight = math.sqrt(-best.score)
		text = string.format(text, name, builder.id, best.i, best.x, best.z, road, straight, near, asked, count)
		DebugGM.BB(spGetGameFrame(), self.teamId, "placeroad", text)
	end
	return best
end

--in the opening, the place for the energy building defID with the shortest road of the builder (roadList, nextByRoad) that
--is not refused, promised to it, its cell opened if it is a new one: its key and x, z; nil if none: the caller goes on as
--after the opening
function PlacementTM:RoadPlace(role, defID, builder, same)
	local buildingstm = self.ai.buildingstm
	local OPEN, count = buildingstm.OPEN, self:roadList(role, defID, builder, same)
	local fromX, _, fromZ = spGetUnitPosition(builder.id)
	local PLACE = self:nextByRoad(count, defID, builder)
	while PLACE do
		local i, n, key, x, z = PLACE.i, PLACE.n, nil, nil, nil ---@type integer, integer, integer?, number?, number?
		if n > 0 then
			key, x, z = buildingstm:tryPlace(i, OPEN:Get(i), n, builder.id)
		elseif n < 0 then
			key, x, z = buildingstm:tryExtra(i, OPEN:Get(i), defID, -n, builder.id)
		elseif not buildingstm:refusal(i, nil, 1, PLACE.x, PLACE.z, defID) then
			buildingstm:open(i, role, defID, "road")
			self.NEAR_CELLS[1] = i
			key, x, z = self:takeNearest(self.NEAR_CELLS, 1, defID, builder.id, fromX, fromZ) --laid out as it was opened
		end
		if key then
			return key, x, z
		end
		PLACE = self:nextByRoad(count, defID, builder)
	end
end
