--the antiair towers (order 63, pandaro): only with a threat of the air (EnemyAM:GunshipMetal over 0). Methods of StaticTM
--(static_tm.lua)

local TURRET_KEY = "turret" --the category of ArmyGM of a tower, and its key in the lists of AlliesAM

local spGetGameFrame = Spring.GetGameFrame

--the towers of the air the builder makes: the light one (aa1: the cheapest of level 1), the big one (aa2: the dearest of
--level 1) and the flak (the cheapest tower of level 2 that hits planes); nil for one it does not make
function StaticTM:antiairDefs(builder)
	local aa1 = self:TowerOf(builder.UNIT, "A", "cheapest")
	local aa2 = self:TowerOf(builder.UNIT, "A", "dearest")
	local UNITS, flak, least = self.ai.armygm.UNITS, nil, math.huge ---@type table, integer?, number
	for _, name in ipairs(builder.UNIT.BUILDS or {}) do
		local UNIT = UNITS[name] ---@type table?
		local tower = UNIT and UNIT.isImmobile and UNIT.category == "turret" and (UNIT.techLevel or 1) >= 2
		if tower and UNIT.RANGE.A > 0 and (UNIT.DPS and UNIT.DPS.A or 0) > 0 and UNIT.metalCost < least then
			flak, least = UNIT.defId, UNIT.metalCost
		end
	end
	return aa1, aa2, flak
end

--the antiair tower for the builder: with a threat of the air, the base first, then the line. Where (base or line), the
--key of the place promised, the tower and x, z; nil if none
function StaticTM:Antiair(builder)
	local threat, airX, airZ = self.ai.enemyam:GunshipMetal()
	self:antiairDone()
	if threat <= 0 then
		return nil
	end
	local aa1, aa2, flak = self:antiairDefs(builder)
	local t2 = self.ai.tactictm:T2Finished()
	local baseID, lineID = t2 and flak or not t2 and aa2 or nil, flak or aa1
	local key, x, z = self:antiairBase(builder, baseID)
	if key then
		self:antiairLineOf("base", baseID, x, z)
		return "base", key, baseID, x, z
	end
	key, x, z = self:antiairLine(builder, lineID, airX, airZ)
	if key then
		self:antiairLineOf("line", lineID, x, z)
		return "line", key, lineID, x, z
	end
	return nil
end

--an antiair tower of ours, built or under way, at x, z within reach; one in the base (InBase) if base, one out of it
--else; or a builder of ours that goes to make one there (BuildersTM:AntiairJob: aa base or line)
function StaticTM:antiairWithin(x, z, reach, base)
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		local air = CARD.x and CARD.UNIT.RANGE.A > 0 and (CARD.UNIT.RANGE.G or 0) == 0
		if
			air
			and self.ai.builderstm:InBase(CARD.x, CARD.z) == base
			and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach * reach
		then
			return true
		end
	end
	local where, DEFS = base and "base" or "line", self.ai.armygm.DEFS
	for _, other in ipairs(self.ai.builderstm.LIST) do
		local going = other.job == "defence" and other.aa == where and not other.buildingID and other.x
		if going and DEFS[other.defID].RANGE.A > 0 and (other.x - x) ^ 2 + (other.z - z) ^ 2 <= reach * reach then
			return true
		end
	end
	return false
end

--the base (pandaro): one medium antiair near the lab of the highest level and the nano turrets (NanoCentre), the big
--one of level 1, or the flak with a T2 of ours finished (defID); one for the team, made again if it dies. The key of
--the place promised and x, z; nil if none
function StaticTM:antiairBase(builder, defID)
	local x, z = self.ai.placementtm:NanoCentre()
	if
		not defID
		or not x
		or self:antiairWithin(x, z, math.huge, true)
		or not self.ai.builderstm:mayDefend(builder, defID, x, z)
	then
		return nil
	end
	local key, placeX, placeZ = self.ai.placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, x, z, "A")
	if not key then
		return nil
	end
	if not self.ai.builderstm:InBase(placeX, placeZ) then
		self.ai.buildingstm:Release(key, builder.id)
		return nil
	end
	return key, placeX, placeZ
end

--the line (pandaro): only the light one of level 1 or the flak (defID), one for every cell of our towers of the ground
--finished in our lane (a group), the group closest to the planes of the enemy (x, z) first; a group is covered by an
--antiair of ours out of the base within the range on the air of the tower; the place the free one closest to its
--first tower, within that range, behind the line (BuildingsTM:Passed, never ahead), in our lane, safe (safeTower). The
--key of the place promised and x, z; nil if none
function StaticTM:antiairLine(builder, defID, airX, airZ)
	if not defID then
		return nil
	end
	local range = self.ai.armygm.DEFS[defID].RANGE.A
	local grid, buildingstm = self.ai.gridgm, self.ai.buildingstm
	local best, bestX, bestZ, least = nil, nil, nil, math.huge ---@type integer?, number?, number?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		local i = CARD.finished and CARD.x and (CARD.UNIT.RANGE.G or 0) > 0 and grid:RawPosToIndex(CARD.x, CARD.z)
		if i and i ~= best and buildingstm:InLane(CARD.x, CARD.z) and not self.ai.builderstm:InBase(CARD.x, CARD.z) then
			local distance = (CARD.x - airX) ^ 2 + (CARD.z - airZ) ^ 2
			if distance < least and not self:antiairWithin(CARD.x, CARD.z, range, false) then
				best, bestX, bestZ, least = i, CARD.x, CARD.z, distance
			end
		end
	end
	if not best or not self.ai.builderstm:mayDefend(builder, defID, bestX, bestZ) then
		return nil
	end
	local key, placeX, placeZ = self.ai.placementtm:PlaceWithin("outpost", defID, builder, bestX, bestZ, range, "A")
	if not key then
		return nil
	end
	local behind = buildingstm:Passed(placeX, placeZ) ~= false and buildingstm:InLane(placeX, placeZ)
	if not behind or not self.ai.builderstm:safeTower(builder, placeX, placeZ) then
		buildingstm:Release(key, builder.id)
		return nil
	end
	return key, placeX, placeZ
end

--a line aatower start: a tower of the air of the base or of the line (where) ordered
function StaticTM:antiairLineOf(where, defID, x, z)
	if DebugGM.BLACKBOX then
		local i, name = self.ai.gridgm:RawPosToIndex(x, z) or 0, self.ai.armygm.DEFS[defID].name
		local text = string.format("event=start where=%s name=%s cell=%d", where, name, i)
		DebugGM.BB(spGetGameFrame(), self.teamId, "aatower", text)
	end
end

--a line aatower finished for every antiair tower of ours finished not told yet (base or line, name, cell)
function StaticTM:antiairDone()
	if not DebugGM.BLACKBOX then
		return
	end
	local DONE = self.AA_DONE
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		local air = CARD.finished and CARD.x and CARD.UNIT.RANGE.A > 0 and (CARD.UNIT.RANGE.G or 0) == 0
		if air and not DONE[CARD.id] then
			DONE[CARD.id] = true
			local where = self.ai.builderstm:InBase(CARD.x, CARD.z) and "base" or "line"
			local i = self.ai.gridgm:RawPosToIndex(CARD.x, CARD.z) or 0
			local text = string.format("event=finished where=%s name=%s cell=%d", where, CARD.UNIT.name, i)
			DebugGM.BB(spGetGameFrame(), self.teamId, "aatower", text)
		end
	end
end
