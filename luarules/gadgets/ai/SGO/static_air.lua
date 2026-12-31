--the antiair towers (order 91, pandaro: "build the antiair in the base when there is a threat of the air; build it at
--the front when there is a threat of the air"). The threat is there from the first plane, or lab of planes, of the enemy
--seen (EnemyAM:AirThreat), and does not go away with it. Which one and where is said by the post of the builder (order
--108, pandaro); when, by BuildersTM:AntiairJob:
--eco: in the base, near the lab of the highest level (AlliesAM:NanoCentre): the light one, then the heavy one if the
--income holds it (StaticTM:held); of level 2 the flak
--who expands: beside the extractor it has just made, its cheapest one: the light one, of level 2 the flak
--static: the same one where the planes that cross the line are taken: its range behind the line, toward the base
--None within twice the range of one of ours as dear, or dearer. Methods of StaticTM (static_tm.lua)

local TURRET_KEY = "turret" --the category of ArmyGM of a tower, and its key in the lists of AlliesAM
local APART = 2 --order 108 (pandaro): no antiair tower within so many ranges of one as dear

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition

--the antiair tower for the builder, with a threat of the air, by its post (see the top). Where (base, mex or line), the
--key of the place promised, the tower and x, z; nil if none
function StaticTM:Antiair(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	if not x or not self.ai.enemyam:AirThreat() then
		return nil
	end
	local where, defID, toX, toZ = "line", nil, nil, nil ---@type string, integer?, number?, number?
	if builder.post == "eco" then
		where = "base"
		defID, toX, toZ = self:airBase(builder)
	elseif builder.post == "static" then
		defID, toX, toZ = self:airFront(builder, x, z)
	elseif self.ai.builderstm:Expands(builder) then
		where, toX, toZ = "mex", builder.airX, builder.airZ
		defID = self:byCost(builder.UNIT, "A")[1]
		defID = defID and self:airOpen(builder, defID, toX, toZ) and defID or nil
	end
	if not defID then
		return nil
	end
	defID = self.ai.builderstm:DefAt(builder, defID, toX, toZ) --in the water its twin (order 147)
	local range = self.ai.armygm.DEFS[defID].RANGE.A
	local key, placeX, placeZ = self:PlaceWithin("outpost", defID, builder, toX, toZ, range, "A")
	--too close to another one, ahead of the line, or where the builder would flee (order 95, as BuildersTM:dropUnsafe: else it flees, comes back
	--and is sent there again)
	local why = nil ---@type string?
	if not key then
		why = "place"
	elseif self.ai.tactictm:BehindLine(placeX, placeZ) == false then
		why = "ahead"
	elseif self:airCovered(defID, placeX, placeZ) then
		why = "covered"
	elseif self.ai.builderstm:fleesAt(builder, placeX, placeZ) then
		why = "flee"
	end
	if why then
		if key then
			self.ai.buildingstm:Release(key, builder.id)
		end
		local cell = self.ai.gridgm:RawPosToIndex(toX, toZ) or 0
		self.AA_FAILED[cell] = self.ai.buildingstm.choice
		self:antiairNoPlace(builder, where, defID, cell, why)
		return nil
	end
	self:antiairLineOf(builder, where, defID, placeX, placeZ)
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

--the tower of the base: the cheapest that is not there yet, nor a dearer one, and the point; nil if none. A heavy one
--that the income does not hold is skipped, and the next is looked at (order 96, pandaro)
function StaticTM:airBase(builder)
	local x, z = self.ai.alliesam:NanoCentre(self.teamId, self.ai.alliesam:Base(self.teamId))
	for _, defID in ipairs(x and self:byCost(builder.UNIT, "A") or {}) do
		local held = self:classOf(defID) ~= "airheavy" or self:held(self.ai.armygm.DEFS[defID])
		if held and self:airOpen(builder, defID, x, z) then
			return defID, x, z
		end
	end
	return nil
end

--the tower of the front: the cheapest of the builder, and the point open closest to it (x, z) of the ones behind the
--cells of our section of the line: by the range of the tower, the base at most; nil if none
function StaticTM:airFront(builder, x, z)
	local buildingstm = self.ai.buildingstm
	local defID = self:byCost(builder.UNIT, "A")[1]
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if not defID or not baseX then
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

--the point x, z wants the tower of the air defID and the builder may make it there (mayDefend): a place was not missing
--there since the buildings changed (AA_FAILED, StaticTM:buildingsChanged) or places where an order failed were as the
--others again, but with more of these given now (BuildingsTM:LastChoice), and none of ours covers it (airCovered)
function StaticTM:airOpen(builder, defID, x, z)
	local buildingstm = self.ai.buildingstm
	if self.forgiven ~= buildingstm.forgiven then
		self.forgiven = buildingstm.forgiven
		self:pointsAgain()
	end
	local missing = self.AA_FAILED[self.ai.gridgm:RawPosToIndex(x, z) or 0]
	if missing and missing >= buildingstm.choice or self:airCovered(defID, x, z) then
		return false
	end
	return self.ai.builderstm:mayDefend(builder, defID, x, z)
end

--a tower of the air of ours as dear as defID, or dearer, is close to x, z (airReaches): there, under way or that a
--builder goes to make
function StaticTM:airCovered(defID, x, z)
	local DEFS = self.ai.armygm.DEFS
	local cost = DEFS[defID].metalCost
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		if CARD.x and self.airReaches(CARD.UNIT, cost, CARD.x - x, CARD.z - z) then
			return true
		end
	end
	for _, other in ipairs(self.ai.builderstm.LIST) do
		local going = other.job == "defence" and not other.buildingID and other.x
		if going and self.airReaches(DEFS[other.defID], cost, other.x - x, other.z - z) then
			return true
		end
	end
	return false
end

--a point so far from a tower of the air only (not of the ground), of that metal cost at least, is within APART times its
--range
function StaticTM.airReaches(UNIT, cost, awayX, awayZ)
	local range = (UNIT.RANGE.G or 0) == 0 and UNIT.metalCost >= cost and UNIT.RANGE.A or 0
	return range > 0 and awayX * awayX + awayZ * awayZ <= (APART * range) ^ 2
end

--a line aatower start: a tower of the air ordered, where (base, mex or line), and by whom: its post and level
function StaticTM:antiairLineOf(builder, where, defID, x, z)
	if DebugGM.BLACKBOX then
		local i, name = self.ai.gridgm:RawPosToIndex(x, z) or 0, self.ai.armygm.DEFS[defID].name
		local level = LotsGM.IsAdvanced(builder.UNIT) and 2 or 1
		local text = "event=start where=%s name=%s cell=%d unit=%d role=%s level=%d"
		text = string.format(text, where, name, i, builder.id, tostring(builder.post), level)
		DebugGM.BB(spGetGameFrame(), self.teamId, "aatower", text)
	end
end

--a line aatower noplace: the point (its cell) of a tower of the air is left, and why: place (none free within range), or
--the place found is ahead of the line, covered by another one, or where the builder would flee
function StaticTM:antiairNoPlace(builder, where, defID, cell, why)
	if DebugGM.BLACKBOX then
		local text = "event=noplace where=%s name=%s cell=%d unit=%d why=%s"
		text = string.format(text, where, self.ai.armygm.DEFS[defID].name, cell, builder.id, why)
		DebugGM.BB(spGetGameFrame(), self.teamId, "aatower", text)
	end
end

--a line aatower finished: a unit has just been finished, if it is an antiair tower of ours (base or line, name, cell)
function StaticTM:antiairDone(unitID)
	local CARD = DebugGM.BLACKBOX and self.ai.alliesam:Unit(unitID)
	if not CARD or CARD.team ~= self.teamId or not CARD.x or not StaticTM.IsTower(CARD.UNIT) then
		return
	end
	if CARD.UNIT.RANGE.A > 0 and (CARD.UNIT.RANGE.G or 0) == 0 then
		local where = self.ai.alliesam:InBase(self.teamId, CARD.x, CARD.z) and "base" or "line"
		local i = self.ai.gridgm:RawPosToIndex(CARD.x, CARD.z) or 0
		local text = string.format("event=finished where=%s name=%s cell=%d", where, CARD.UNIT.name, i)
		DebugGM.BB(spGetGameFrame(), self.teamId, "aatower", text)
	end
end
