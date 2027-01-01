shard_include("debug_gm")

--the free place of a lab near the base, when no nano turret reaches one (PlacementTM:LabPlace). Order 153 (pandaro): one
--refused is not the end, the next one near is tried at once, before any other job of the builder; a cell is opened only for
--the place that is taken. Methods of PlacementTM (placement_tm.lua)

local spGetGameFrame = Spring.GetGameFrame

local KEY_STEP = BuildingsTM.KEY_STEP ---@type integer

--a place for the lab defID for the builder, promised to it: the one free of the cells open for that lab, else of the cells
--that may open, from the best one (bestCandidate; of the first lab, the shortest road: placement_road.lua), the first place that is not refused (labRefused). Its key and x, z; nil
--with every one refused
function PlacementTM:freeLab(defID, builder)
	local buildingstm, REFUSED = self.ai.buildingstm, self.LAB_REFUSED
	local OPEN = buildingstm.OPEN
	for _, i in ipairs(OPEN.LIST) do
		local CELL = OPEN:Get(i)
		local free = CELL.role == "lab" and CELL.defID == defID and CELL.STATE[1] == 0 and not CELL.DROPPED[1]
		if free and not buildingstm:isFailed(i * KEY_STEP + 1) then
			if not self:labRefused(builder, defID, i, CELL, 1, CELL.PLACES[1], CELL.PLACES[2]) then
				return buildingstm:promise(i, CELL, 1, builder.id)
			end
		end
	end
	for i in pairs(REFUSED) do
		REFUSED[i] = nil
	end
	local first = self.ai.managementtm:LabCount() == 0 and self.ai.labstm:LabKind(defID) ~= "air"
	local count = first and self:roadList("lab", defID, builder) or 0
	local i, near = self:nextLab(defID, builder, count, REFUSED)
	while i do
		local PLACES = self.ai.placesgm:Places("lab", defID, i)
		local n = buildingstm:labOpens(i, defID)
		while n do
			if not self:labRefused(builder, defID, i, nil, n, PLACES[2 * n - 1], PLACES[2 * n]) then
				buildingstm:open(i, "lab", defID, near, n)
				return buildingstm:promise(i, OPEN:Get(i), 1, builder.id)
			end
			n = buildingstm:labOpens(i, defID, n)
		end
		REFUSED[i] = true
		i, near = self:nextLab(defID, builder, count, REFUSED)
	end
end

--the next cell where the lab may go, and the role that chose it: of the count places by road (nextByRoad), then by the base
--(bestCandidate), not one of REFUSED
function PlacementTM:nextLab(defID, builder, count, REFUSED)
	local PLACE = self:nextByRoad(count, defID, builder)
	if PLACE then
		return PLACE.i, "road"
	end
	return self:bestCandidate("lab", defID, builder.UNIT, REFUSED)
end

--the place n of the cell i, at x, z, is not for the lab defID of the builder now: BuildingsTM:refusal says why, or it would
--flee there (danger: BuildersTM:fleesAt). CELL nil: a cell not opened. In the black box a line for each: "[SGO bb] <frame>
--<team> labrefused cell=58 place=2 x=600 z=520 lab=armlab unit=10 open=no why=trap by=armcom"; of a place that the engine
--refuses, the building of the alliance on it, else what is there (BuildersTM:blockedCause: "why=engine cause=...")
function PlacementTM:labRefused(builder, defID, i, CELL, n, x, z)
	local buildingstm, builderstm = self.ai.buildingstm, self.ai.builderstm
	local why, by = buildingstm:refusal(i, CELL, n, x, z, defID, self.ai.placesgm:FacingOf(i))
	if not why and builderstm:fleesAt(builder, x, z) then
		why = "danger"
	end
	if why and DebugGM.BLACKBOX then
		local text = "cell=%d place=%d x=%d z=%d lab=%s unit=%d open=%s why=%s %s"
		if why == "engine" then
			local facing = self.ai.placesgm:FacingOf(i)
			local CARD = self.ai.alliesam:BuildingOn(x, z, self.ai.placesgm:HalfOf(defID, facing))
			by = CARD and CARD.UNIT.name
		end
		local cause = why == "engine" and not by and builderstm:blockedCause(defID, x, z) or "by=" .. (by or "-")
		local name = self.ai.armygm.DEFS[defID].name
		text = string.format(text, i, n, x, z, name, builder.id, CELL and "yes" or "no", why, cause)
		DebugGM.BB(spGetGameFrame(), self.teamId, "labrefused", text)
	end
	return why ~= nil
end
