--the roads of the vote of the targets where the map has more than one front (order 155, pandaro), methods of TacticTM: near
--the army, the line and the base are told by the road that the army goes, not straight: that one crosses the sea. The army
--goes as the way of moving with the most metal in it, on the ground where the units of that way are. The roads start from
--the part of that ground closest to the middle of the army, from the cells of our section, and from the part closest to
--the middle of our base. Each is a search over the whole map (PathGM:FromParts), kept, and made again only when where it starts from has
--changed. Where the army does not get a road is huge. With one front there is none, and the vote goes straight

local HUGE = math.huge

function TacticTM:initRoads()
	--near, line, home: LENGTH (part -> the length of its road, as PathGM), from and component, what it was made for
	self.ROADS = { near = { LENGTH = {} }, line = { LENGTH = {} }, home = { LENGTH = {} } } ---@type table<string, table>
	self.ROADS.CLASS = nil ---@type table? how the army of the last look goes (MapGM)
end

--the way of moving with the most metal in the army of LINE, and the component where its first unit that stands on one is;
--nil if none does
function TacticTM:armyGround(LINE)
	local mapgm, METAL, GROUND, most = self.ai.mapgm, {}, {}, nil ---@type table, table<string, number>, table<string, integer>, string?
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local mtype, x, z = behaviour.UNIT.mtype, behaviour:Position()
		local CLASS = mapgm.CLASSES[mtype]
		GROUND[mtype] = GROUND[mtype] or x and CLASS and CLASS.COMP and CLASS.COMP[mapgm:PartAt(mtype, x, z)]
		if GROUND[mtype] then
			METAL[mtype] = (METAL[mtype] or 0) + behaviour.UNIT.metalCost
			if not most or METAL[mtype] > METAL[most] or METAL[mtype] == METAL[most] and mtype < most then
				most = mtype
			end
		end
	end
	return most, GROUND[most or ""]
end

--the road name made again, from PARTS, if it was not made for the same CLASS, component and from
function TacticTM:makeRoad(name, CLASS, component, from, PARTS)
	local ROAD, pathgm = self.ROADS[name], self.ai.pathgm
	if ROAD.CLASS == CLASS and ROAD.component == component and ROAD.from == from then
		return
	end
	ROAD.CLASS, ROAD.component, ROAD.from = CLASS, component, from
	local LENGTH = ROAD.LENGTH
	for part in pairs(LENGTH) do
		LENGTH[part] = nil
	end
	for n = 1, pathgm:FromParts(CLASS, PARTS) do
		local part = pathgm.TOUCHED[n]
		LENGTH[part] = pathgm.DISTANCE[part]
	end
end

--the roads for a vote of the army of LINE, at x, z: true if it goes by them (RoadFrom); false with one front, or with no
--unit of the army on any ground
function TacticTM:lookRoads(LINE, x, z)
	local ai = self.ai
	local mtype, component = nil, nil ---@type string?, integer?
	if self.front then
		mtype, component = self:armyGround(LINE)
	end
	if not mtype then
		self.ROADS.CLASS = nil
		return false
	end
	local CLASS, grid, mapgm = ai.mapgm.CLASSES[mtype], ai.gridgm, ai.mapgm
	self.ROADS.CLASS = CLASS
	local part = mapgm:PartAt(mtype, x, z)
	if CLASS.COMP[part] ~= component then
		part = ai.frontsam:ClosestParts(CLASS, x, z)[component]
	end
	self:makeRoad("near", CLASS, component, part, { part })
	local baseX, baseZ = ai.alliesam:Base(self.teamId)
	local base = baseX and grid:RawPosToIndex(baseX, baseZ)
	local HOME = self.ROADS.home
	if HOME.from ~= base or HOME.CLASS ~= CLASS or HOME.component ~= component then
		part = baseX and ai.frontsam:ClosestParts(CLASS, baseX, baseZ)[component]
		self:makeRoad("home", CLASS, component, base, { part })
	end
	local ROAD = self.ROADS.line
	if ROAD.from ~= self.lineChanges or ROAD.CLASS ~= CLASS or ROAD.component ~= component then
		local PARTS = {}
		for n = 1, self.frontCount do
			part = mapgm:PartAt(mtype, self.FRONT_X[n], self.FRONT_Z[n])
			PARTS[#PARTS + 1] = CLASS.COMP[part] == component and part or nil
		end
		self:makeRoad("line", CLASS, component, self.lineChanges, PARTS)
	end
	return true
end

--elmos by the road name of the last lookRoads to x, z; huge if the army does not get there. With inCell, where the place
--itself is not reached, to the closest part of its cell: a spot of a cell whose centre nobody reaches
function TacticTM:RoadFrom(name, x, z, inCell)
	local mapgm, grid, CLASS, LENGTH = self.ai.mapgm, self.ai.gridgm, self.ROADS.CLASS, self.ROADS[name].LENGTH
	local length = LENGTH[mapgm:PartAt(CLASS.mtype, x, z)]
	local i = not length and inCell and grid:RawPosToIndex(x, z) or 0
	local first = i > 0 and CLASS.FIRST_NODE[i] or 0
	for part = first, first > 0 and first + CLASS.PARTS[i] - 1 or -1 do
		length = math.min(length or HUGE, LENGTH[part] or HUGE)
	end
	return length and length * grid.gridSize / self.ai.pathgm.STRAIGHT or HUGE
end
