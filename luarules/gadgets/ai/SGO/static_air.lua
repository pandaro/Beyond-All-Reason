--the antiair towers (order 91, pandaro: "build the antiair in the base when there is a threat of the air; build it at
--the front when there is a threat of the air"). The threat is there from the first plane, or lab of planes, of the enemy
--seen (EnemyAM:AirThreat), and does not go away with it. Every builder that looks for a job asks, before its other
--jobs (BuildersTM:AntiairJob). In the base, near the lab of the highest level (AlliesAM:NanoCentre): the light one, then
--the next dearer one, up to the dearest that the income holds. At the front: a light one, or the flak of a builder of
--level 2, where the planes that cross the line are taken: its range behind the line, toward the base. A point is
--covered by a tower of the air of ours as dear, or dearer, that reaches it. Methods of StaticTM (static_tm.lua)

local TURRET_KEY = "turret" --the category of ArmyGM of a tower, and its key in the lists of AlliesAM
local FAILED_FRAMES = 1800 --@tune 450 3600 a point without a place for a tower is left so long

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition

--the flak of a builder of level 2: the cheapest tower of level 2 it makes that hits planes; nil if none
function StaticTM:flakOf(BUILDER)
	local UNITS, flak = self.ai.armygm.UNITS, nil ---@type table, table?
	for _, name in ipairs(BUILDER.BUILDS) do
		local UNIT = UNITS[name] ---@type table?
		local tower = UNIT and UNIT.isImmobile and UNIT.category == TURRET_KEY and (UNIT.techLevel or 1) >= 2
		if tower and UNIT.RANGE.A > 0 and UNIT.DPS.A > 0 and (not flak or UNIT.metalCost < flak.metalCost) then
			flak = UNIT
		end
	end
	return flak
end

--the antiair tower for the builder, with a threat of the air: of the base for one that is in it, else of the front. The
--eco, the commander and one fled home stay in the base. Where (base or line), the key of the place promised, the tower
--and x, z; nil if none
function StaticTM:Antiair(builder)
	self:antiairDone()
	local x, _, z = spGetUnitPosition(builder.id)
	if not x or not self.ai.enemyam:AirThreat() then
		return nil
	end
	local stays = self.ai.alliesam:Fled(builder.id) or builder.isCommander or builder.post == "eco"
	local where, defID, toX, toZ = "base", nil, nil, nil ---@type string, integer?, number?, number?
	if stays or self.ai.builderstm:InBase(x, z) then
		defID, toX, toZ = self:airBase(builder)
	end
	if not defID and not stays then
		where = "line"
		defID, toX, toZ = self:airFront(builder, x, z)
	end
	if not defID then
		return nil
	end
	local range = self.ai.armygm.DEFS[defID].RANGE.A
	local key, placeX, placeZ = self:PlaceWithin("outpost", defID, builder, toX, toZ, range, "A")
	--ahead of the line, or where the builder would flee (order 95, as BuildersTM:dropUnsafe: else it flees, comes back
	--and is sent there again)
	local ahead = key and self.ai.tactictm:BehindLine(placeX, placeZ) == false
	if key and (ahead or self.ai.builderstm:fleesAt(builder, placeX, placeZ, 1)) then
		self.ai.buildingstm:Release(key, builder.id)
		key = nil
	end
	if not key then
		self.AA_FAILED[self.ai.gridgm:RawPosToIndex(toX, toZ) or 0] = spGetGameFrame()
		return nil
	end
	self:antiairLineOf(where, defID, placeX, placeZ)
	return where, key, defID, placeX, placeZ
end

--a place for the tower defID in a cell of the role, the free one closest to x, z with room for a tower of the layer
--(TowerRoom, if layer is given), within range of x, z: promised to the builder, its key and x, z; nil if none, or if it
--is out of range: its promise is undone
function StaticTM:PlaceWithin(role, defID, builder, x, z, range, layer)
	local key, placeX, placeZ = self.ai.placementtm:PlaceNear(role, defID, builder.id, builder.UNIT, x, z, layer)
	if key and (placeX - x) ^ 2 + (placeZ - z) ^ 2 > range * range then
		self.ai.buildingstm:Release(key, builder.id)
		return nil
	end
	return key, placeX, placeZ
end

--the tower of the base: the cheapest that is not there yet, nor a dearer one, and the point; nil if none, or if the
--income does not hold it
function StaticTM:airBase(builder)
	local x, z = self.ai.alliesam:NanoCentre(self.teamId, self.ai.buildingstm:BaseCentre())
	for _, defID in ipairs(x and self:byCost(builder.UNIT, "A") or {}) do
		if self:airOpen(builder, defID, x, z) then
			if self:airHolds(builder, defID) then
				return defID, x, z
			end
			return nil
		end
	end
	return nil
end

--the tower of the front: the cheapest of the builder, and the point open closest to it (x, z) of the ones behind the
--cells of our section of the line: by the range of the tower, the base at most; nil if none
function StaticTM:airFront(builder, x, z)
	local buildingstm = self.ai.buildingstm
	local defID = self:byCost(builder.UNIT, "A")[1]
	local baseX, baseZ = buildingstm:BaseCentre()
	if not defID or not baseX or not self:airHolds(builder, defID) then
		return nil
	end
	local range = self.ai.armygm.DEFS[defID].RANGE.A
	local XS, ZS, count = self.ai.tactictm:Line()
	local bestX, bestZ, least = nil, nil, math.huge ---@type number?, number?, number
	for n = 1, count do
		local wayX, wayZ = baseX - XS[n], baseZ - ZS[n]
		local part = math.min(range / math.max(math.sqrt(wayX * wayX + wayZ * wayZ), 1), 1)
		local pointX, pointZ = XS[n] + wayX * part, ZS[n] + wayZ * part
		local distance = (pointX - x) ^ 2 + (pointZ - z) ^ 2
		if distance < least and self:airOpen(builder, defID, pointX, pointZ) then
			bestX, bestZ, least = pointX, pointZ, distance
		end
	end
	return bestX and defID, bestX, bestZ
end

function StaticTM:airHolds(builder, defID) --the light one of level 1 always, the others if the income holds them
	local UNIT = self.ai.armygm.DEFS[defID]
	return (UNIT.techLevel or 1) < 2 and defID == self:byCost(builder.UNIT, "A")[1]
		or self.ai.economytm:Now("metal", "income") >= UNIT.metalCost * StaticTM.TOWER_INCOME
end

--the point x, z wants the tower of the air defID and the builder may make it there (mayDefend): a place was not missing
--in the last FAILED_FRAMES, and no tower of the air of ours as dear reaches it, there, under way or that a builder goes
--to make
function StaticTM:airOpen(builder, defID, x, z)
	local DEFS, builderstm = self.ai.armygm.DEFS, self.ai.builderstm
	local cost = DEFS[defID].metalCost
	local failed = self.AA_FAILED[self.ai.gridgm:RawPosToIndex(x, z) or 0]
	if failed and spGetGameFrame() - failed < FAILED_FRAMES then
		return false
	end
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		if CARD.x and self.airReaches(CARD.UNIT, cost, CARD.x - x, CARD.z - z) then
			return false
		end
	end
	for _, other in ipairs(builderstm.LIST) do
		local going = other.job == "defence" and not other.buildingID and other.x
		if going and self.airReaches(DEFS[other.defID], cost, other.x - x, other.z - z) then
			return false
		end
	end
	return builderstm:mayDefend(builder, defID, x, z)
end

--a tower of the air only (not of the ground), of that metal cost at least, reaches a point so far from it
function StaticTM.airReaches(UNIT, cost, awayX, awayZ)
	local range = (UNIT.RANGE.G or 0) == 0 and UNIT.metalCost >= cost and UNIT.RANGE.A or 0
	return range > 0 and awayX * awayX + awayZ * awayZ <= range * range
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
