--where a builder of BuildersTM builds when its job says what and not where: the spot of an extractor (free and safe,
--its road too: ControlAM), the place near the middle of the base. BuildersTM
--gives the builder (its BuildersB) and makes it build there; PlacementTM chooses and promises the place (BuildingsTM)

local ROAD_CHOICES = 3 --@tune 2 6 the closest spots in a straight line whose path is measured: the closest by road is taken
PlacementTM.ROAD_CHOICES = ROAD_CHOICES --for the help of BuildersTM, that measures the road the same way
--the rules of the next extractor of the commander (frontMex); pandaro, 27 December: each team has one for the whole game
local COMMANDER_RULES = { "closest", "toward", "advance" } ---@type string[]
local COMMANDER_WEIGHTS = { 1, 4, 1 } ---@type integer[] the chances of each in the draw, the choice of pandaro
local COMMANDER_DRAW = 0 --@tune 0 1 0 every team "toward"; 1 drawn for each team by COMMANDER_WEIGHTS (for the release)
local COMMANDER_RULE = 0 --@tune 0 3 0 by COMMANDER_DRAW; else that one of COMMANDER_RULES, for every team (the trials)
local COMMANDER_BEHIND = 0.1 --@tune 0 0.5 the cosine a spot behind or beside counts for: with 0.1, as one straight ahead ten times farther (pandaro: much less likely, never excluded)

---@return string rule the one of COMMANDER_RULES for a team
local function chooseRule()
	if COMMANDER_RULE > 0 then
		return COMMANDER_RULES[COMMANDER_RULE]
	end
	if COMMANDER_DRAW == 0 then
		return "toward"
	end
	local total = 0
	for _, weight in ipairs(COMMANDER_WEIGHTS) do
		total = total + weight
	end
	local left, n = math.random(total), 0
	repeat
		n = n + 1
		left = left - COMMANDER_WEIGHTS[n]
	until left <= 0
	return COMMANDER_RULES[n]
end

function PlacementTM:initSpots() --tables used again by every call
	self.SPOT_LIST = {} ---@type integer[] the spots that BuildingsTM gives
	self.EMPTY_LIST = {} ---@type integer[] the empty spots of Mex2 (order 58)
	self.OPEN_LIST = {} ---@type integer[] the spots not ours of nextMex (order 111)
	self.MEX_VALUE = {} ---@type table<integer, number> the value of each spot (takeBest)
	self.MEX_LOST = {} ---@type table<integer, number?> the metal lost on its road; nil: not looked at yet
	self.ROAD_XS, self.ROAD_ZS = {}, {} ---@type number[], number[] the places whose road is measured (PathGM:ClosestByRoad)
	self.ROAD_COUNTS = { paths = 0, pathMs = 0, roadDiffers = 0 } ---@type table<string, number> for [SGO builders]
	self.SAFE_LIST = {} ---@type integer[] the free and safe spots at the last SafeSpots
	self.safeFrame, self.safeCount = -1, 0 ---@type integer, integer
	self.commanderRule = chooseRule() ---@type string
	if DebugGM.BLACKBOX then --"[SGO bb] <frame> <team> mexrule rule=toward"
		DebugGM.BB(Spring.GetGameFrame(), self.teamId, "mexrule", "rule=" .. self.commanderRule)
	end
end

--the spots the builder may take, in SPOT_LIST, the closest first: within reach of centreX, centreZ if given; how many,
--and x, z of the builder
function PlacementTM:spotsFor(builder, centreX, centreZ, reach)
	local x, _, z = Spring.GetUnitPosition(builder.id)
	return self.ai.buildingstm:Spots(builder.UNIT, x, z, self.SPOT_LIST, centreX, centreZ, reach, builder.id), x, z
end

--the spot for the extractor defID of the builder, promised to it: its key and x, z; nil if none. With centreX, centreZ
--(the jobs of the opening) the closest by road of the closest ones in a straight line within reach of them; for the
--commander where it may work (keepArea). Without them the next extractor (nextMex), then true if the engine refuses it
function PlacementTM:Mex(builder, defID, centreX, centreZ, reach)
	if not centreX then
		return self:nextMex(builder, defID)
	end
	local SPOTS = self.SPOT_LIST
	local count, x, z = self:spotsFor(builder, centreX, centreZ, reach)
	if builder.isCommander then
		count = self:keepArea(SPOTS, count)
	end
	if count == 0 then
		return nil
	end
	return self:takeSpot(builder, defID, x, z, count)
end

--the next extractor of a builder (order 111, pandaro): of the spots not ours that it reaches (BuildingsTM:OpenSpots) the
--one of the highest value (takeBest) that it may take (mayMex); none, and the builder does something else. One that the
--engine refuses, where we know of nothing, is taken all the same (order 135, pandaro: an extractor of the enemy never
--seen, that the builder
--reclaims: BuildersTM:lookMex), and true comes after x, z; only once, till who failed there is forgiven (TakeSpot). The
--commander by its own rule (frontMex)
function PlacementTM:nextMex(builder, defID)
	if builder.isCommander then
		return self:frontMex(builder, defID)
	end
	local OPEN = self.OPEN_LIST
	local x, _, z = Spring.GetUnitPosition(builder.id)
	local count = x and self.ai.buildingstm:OpenSpots(builder.UNIT, x, z, OPEN) or 0
	return self:takeBest(builder, defID, x, z, OPEN, count, "mayMex")
end

--of the first count spots of LIST, the one of the highest value that the builder at x, z may take (may: the method that
--says it, mayMex or safeSpot, with the turns of its safe road), promised to it: its key and x, z, true if the engine
--refuses it; nil if none. The value, one for the builders of level 1 and 2 (orders 111 and 147, pandaro):
--  (1 - p) / (distance * (1 + lost / metal))
--near it and toward home, p how far the spot is between us and them (ControlAM:Advance), and by a road where we lose
--little: lost, the metal that the alliance lost lately on the cells it crosses (ControlAM:RoadLost), metal, the one of the
--builder. A road where a builder as it fell counts as twice as long; no spot is ever forbidden for it. The losses only
--lower a value: the spots are looked at from the highest value without them, and once the best one with them is not under
--the next one without, no other road is searched. LIST loses the spots looked at
function PlacementTM:takeBest(builder, defID, x, z, LIST, count, may)
	local buildingstm, controlam, VALUES, LOST = self.ai.buildingstm, self.ai.controlam, self.MEX_VALUE, self.MEX_LOST
	for n = 1, count do
		local k = LIST[n]
		local spotX, spotZ = buildingstm:SpotAt(k)
		local p = controlam:Advance(self.ai.gridgm:RawPosToIndex(spotX, spotZ)) or 0
		VALUES[k], LOST[k] = (1 - p) / math.max(Toolbox.Distance(x, z, spotX, spotZ), 1), nil
	end
	local denied, plain = 0, nil ---@type integer, integer? the first that it may take: the one without the losses
	while count > 0 do
		local best = 1
		for n = 2, count do
			if VALUES[LIST[n]] > VALUES[LIST[best]] then
				best = n
			end
		end
		local k = LIST[best]
		local road = not LOST[k] and self[may](self, builder, x, z, k)
		if road then
			local spotX, spotZ = buildingstm:SpotAt(k)
			LOST[k] = controlam:RoadLost(x, z, spotX, spotZ, road > 0 and road or #controlam.ROAD / 2).lost
			VALUES[k] = VALUES[k] / (1 + LOST[k] / builder.UNIT.metalCost)
			plain = plain or k
		else
			table.remove(LIST, best)
			count = count - 1
			local key, spotX, spotZ, refused = nil, nil, nil, nil ---@type integer?, number?, number?, boolean?
			if not LOST[k] then
				denied = denied + 1
			elseif buildingstm.SPOT_STATE[k] == 0 then
				key, spotX, spotZ, refused = buildingstm:TakeSpot(k, defID, builder.id, may == "mayMex")
			else
				key, spotX, spotZ = buildingstm:TakeUpgrade(k, defID, builder.id)
			end
			if key then
				self:mexLine(builder, x, z, k, denied, refused, plain or k)
				return key, spotX, spotZ, refused
			elseif k == plain then
				plain = nil
			end
		end
	end
	return nil
end

--the builder at x, z may take the spot k now: where the team may work (TacticTM:MexMayWork), behind the line or as far ahead
--as the boldness lets (BoldReach), and free, safe and with a safe road (freeSpot): the turns of this
function PlacementTM:mayMex(builder, x, z, k)
	local tactictm, spotX, spotZ = self.ai.tactictm, self.ai.buildingstm:SpotAt(k)
	return tactictm:MexMayWork(spotX, spotZ)
		and (tactictm:BehindLine(spotX, spotZ) ~= false or tactictm:BoldReach(spotX, spotZ))
		and self:freeSpot(builder, x, z, k)
end

--the spot k is free for EcoAM (no enemy extractor, no building of another team) and safe for the builder at x, z
--(BuildingsTM:SpotFree), and so is its road (safeSpot)
function PlacementTM:freeSpot(builder, x, z, k)
	return self.ai.buildingstm:SpotFree(k, builder.UNIT, x, z) and self:safeSpot(builder, x, z, k)
end

--"[SGO bb] <frame> <team> nextmex unit=20 level=1 spot=12 x=3000 z=2500 value=0.000912 advance=0.31 distance=760 lost=40
--side=behind denied=2 refused=no plain=9 plainlost=800" at every extractor that takeBest takes: the level of the builder,
--the value of the spot, p, distance and lost, whether it is behind the line or ahead of it (none: no line), how many of
--a higher value the builder might not take, and yes if the engine refuses it; the spot that it would have taken
--without the losses on the roads (the same one: spot) and its losses
function PlacementTM:mexLine(builder, x, z, k, denied, refused, plain)
	if not DebugGM.BLACKBOX then
		return
	end
	local spotX, spotZ = self.ai.buildingstm:SpotAt(k)
	local p = self.ai.controlam:Advance(self.ai.gridgm:RawPosToIndex(spotX, spotZ)) or 0
	local behind = self.ai.tactictm:BehindLine(spotX, spotZ)
	local side = behind and "behind" or behind == false and "ahead" or "none"
	local text = "unit=%d level=%d spot=%d x=%d z=%d value=%.6f advance=%.2f distance=%d lost=%d side=%s denied=%d refused=%s"
		.. " plain=%d plainlost=%d"
	text = string.format(
		text,
		builder.id,
		builder.UNIT.techLevel or 1,
		k,
		spotX,
		spotZ,
		self.MEX_VALUE[k],
		p,
		Toolbox.Distance(x, z, spotX, spotZ),
		self.MEX_LOST[k],
		side,
		denied,
		refused and "yes" or "no",
		plain,
		self.MEX_LOST[plain]
	)
	DebugGM.BB(Spring.GetGameFrame(), self.teamId, "nextmex", text)
end

--the next extractor of the commander: of the spots that it may take now (free, safe and reached: BuildingsTM:Spots;
--where the team may work: keepArea; by the line: behindLine; order 87: before the middle, p of ControlAM:Advance under
--0.5) the one of the highest value, by the rule of the team (commanderRule; pandaro, 27 December). closest: the closest
--to it. toward: near, times the cosine of its turn from the way to the closest enemy base, COMMANDER_BEHIND at least: one
--behind or beside that way counts little, never nothing; with no enemy base known, the closest. advance: p over the
--distance, the way toward the front that each elmo of walk gives; p may be 0. If its road is not safe none, as nextMex
function PlacementTM:frontMex(builder, defID)
	local buildingstm, controlam, SPOTS = self.ai.buildingstm, self.ai.controlam, self.SPOT_LIST
	if not Spring.GetUnitPosition(builder.id) then
		return nil
	end
	local count, x, z = self:spotsFor(builder)
	count = self:behindLine(SPOTS, self:keepArea(SPOTS, count))
	local enemyX, enemyZ = nil, nil ---@type number?, number?
	if self.commanderRule == "toward" then
		enemyX, enemyZ = self.ai.enemyam:ClosestBase(x, z)
	end
	local enemyDistance = enemyX and enemyZ and math.max(Toolbox.Distance(x, z, enemyX, enemyZ), 1)
	local advance = self.commanderRule == "advance"
	local best, most = nil, advance and -1 or 0 ---@type integer?, number
	for n = 1, count do
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
		local p = controlam:Advance(self.ai.gridgm:RawPosToIndex(spotX, spotZ)) or 0
		local distance = math.max(Toolbox.Distance(x, z, spotX, spotZ), 1)
		local value = (advance and p or 1) / distance
		if enemyDistance then
			local along = (spotX - x) * (enemyX - x) + (spotZ - z) * (enemyZ - z)
			value = math.max(along / (distance * enemyDistance), COMMANDER_BEHIND) / distance
		end
		if p < 0.5 and value > most then
			best, most = SPOTS[n], value
		end
	end
	if not best or not self:safeSpot(builder, x, z, best) then
		return nil
	end
	return buildingstm:TakeSpot(best, defID, builder.id)
end

--the spot for the advanced extractor defID of the builder at x, z: of the ones with an extractor of ours to upgrade
--(BuildingsTM:Upgrades) and of the empty ones by the permissions of the expander of level 1 (free and safe,
--BuildingsTM:Spots; where the team may work, keepArea; behind the line or as far ahead as the boldness lets,
--behindLine), in one list (order 58, pandaro: no precedence; of two as good, ours), the one of the highest value with a
--safe road (takeBest; order 147, pandaro: the count of level 1, in place of the closest). Promised to
--it: its key and x, z, and true if empty; nil if none
function PlacementTM:Mex2(builder, defID, x, z)
	local buildingstm, SPOTS, EMPTY = self.ai.buildingstm, self.SPOT_LIST, self.EMPTY_LIST
	local empty = self:behindLine(EMPTY, self:keepArea(EMPTY, buildingstm:Spots(builder.UNIT, x, z, EMPTY)))
	local ours = buildingstm:Upgrades(defID, builder.UNIT, x, z, SPOTS)
	for n = 1, empty do
		SPOTS[ours + n] = EMPTY[n]
	end
	local key, spotX, spotZ = self:takeBest(builder, defID, x, z, SPOTS, ours + empty, "safeSpot")
	return key, spotX, spotZ, key ~= nil and buildingstm.SPOT_STATE[-key] == -builder.id
end

--of the first count spots of SPOT_LIST, the closest by road of the ROAD_CHOICES first, then the others in order, the
--first that BuildingsTM promises to the builder: its key and x, z; nil if none
function PlacementTM:takeSpot(builder, defID, x, z, count)
	local buildingstm, SPOTS = self.ai.buildingstm, self.SPOT_LIST
	local first = self:closestByRoad(builder, x, z, math.min(count, ROAD_CHOICES))
	for attempt = 0, count - 1 do
		local n = attempt == 0 and first or attempt < first and attempt or attempt + 1
		if n <= count and self:safeSpot(builder, x, z, SPOTS[n]) then
			local key, spotX, spotZ = buildingstm:TakeSpot(SPOTS[n], defID, builder.id)
			if key then
				return key, spotX, spotZ
			end
		end
	end
end

--order 36: the free and safe spots: free, reached and with no threat there for the builder of level 1 of the faction
--(BuildingsTM:Spots from TacticTM:roadStart: our lab, else the start), kept by keepArea and by behindLine (behind the
--line, or ahead of it as far as the boldness lets); in SAFE_LIST, how many. Once a frame
function PlacementTM:SafeSpots()
	local frame = Spring.GetGameFrame()
	if frame == self.safeFrame then
		return self.safeCount
	end
	self.safeFrame = frame
	local FACTION = self.ai.builderstm.FACTION ---@type table?
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	local x, z = self.ai.alliesam:Base(self.teamId)
	local count = 0
	if UNIT and x then
		x, z = self.ai.tactictm:roadStart(UNIT, x, z)
		count = self:keepArea(self.SAFE_LIST, self.ai.buildingstm:Spots(UNIT, x, z, self.SAFE_LIST))
	end
	count = self:behindLine(self.SAFE_LIST, count)
	self.safeCount = count
	return count
end

--the spots of SPOTS behind the line (TacticTM:BehindLine; all without a line), or ahead of it as far as the boldness
--lets (BoldReach), kept in order; how many (order 53)
function PlacementTM:behindLine(SPOTS, count)
	local buildingstm, tactictm, kept = self.ai.buildingstm, self.ai.tactictm, 0
	for n = 1, count do
		local x, z = buildingstm:SpotAt(SPOTS[n])
		if tactictm:BehindLine(x, z) ~= false or tactictm:BoldReach(x, z) then
			kept = kept + 1
			SPOTS[kept] = SPOTS[n]
		end
	end
	Toolbox.ClearTail(SPOTS, kept)
	return kept
end

--the builder at x, z reaches the spot k, safe (BuildingsTM), by a safe road too: its turns (ControlAM:SafeRoad), else nil
function PlacementTM:safeSpot(builder, x, z, k)
	local spotX, spotZ = self.ai.buildingstm:SpotAt(k)
	return (self.ai.controlam:SafeRoad(builder.UNIT, x, z, spotX, spotZ, builder.id))
end

--of the first count spots of the list, in order, the ones where the team may work (TacticTM:MayWork, order 43: the
--territory, if we know the place and if it is on our side are not asked any more)
function PlacementTM:keepArea(SPOTS, count)
	local buildingstm, tactictm, kept = self.ai.buildingstm, self.ai.tactictm, 0 ---@type table, table, integer
	for n = 1, count do
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
		if tactictm:MexMayWork(spotX, spotZ) then
			kept = kept + 1
			SPOTS[kept] = SPOTS[n]
		end
	end
	Toolbox.ClearTail(SPOTS, kept)
	return kept
end

function PlacementTM:closestByRoad(builder, x, z, count) --the place in SPOT_LIST of the closest by road of the first count
	if count == 1 then
		return 1
	end
	local start = DebugGM.LINES.buildersMeasure and Spring.GetTimerMicros() or nil
	local XS, ZS = self.ROAD_XS, self.ROAD_ZS
	for n = 1, count do
		XS[n], ZS[n] = self.ai.buildingstm:SpotAt(self.SPOT_LIST[n])
	end
	local best = self.ai.pathgm:ClosestByRoad(builder.UNIT.mtype, self.ai.alliesam.LAB_LIST, x, z, XS, ZS, count)
	best = best > 0 and best or 1
	local counts = self.ROAD_COUNTS
	counts.paths = counts.paths + count
	counts.roadDiffers = counts.roadDiffers + (best == 1 and 0 or 1)
	if start then
		counts.pathMs = counts.pathMs + Spring.DiffTimers(Spring.GetTimerMicros(), start, true, true)
	end
	return best
end

--a place for defID in a cell of the role, the free one closest to the middle of the base (AlliesAM:Base),
--promised to the builder: its key and x, z; nil if none
function PlacementTM:NearBase(role, defID, builder)
	local x, z = self.ai.alliesam:Base(self.teamId)
	if not x then
		return nil
	end
	return self:PlaceNear(role, defID, builder.id, builder.UNIT, x, z)
end
