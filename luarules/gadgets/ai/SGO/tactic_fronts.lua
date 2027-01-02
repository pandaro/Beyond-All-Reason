--what one line for the whole map costs where the map has more than one front (order 149, 5, pandaro; FrontsAM), methods of
--TacticTM: the black box only, no choice reads it. Once a minute, the lines frontside, frontcost and reach

function TacticTM:initFronts()
	self.frontsMinute = 0 ---@type integer of the last lines
end

--where a unit was sent: its place in its line, else the place of its last order; nil if it had none
local function sentTo(behaviour)
	if behaviour.lineX then
		return behaviour.lineX, behaviour.lineZ
	end
	local x, z = behaviour.PARAMS[1], behaviour.PARAMS[3]
	if x ~= 0 or z ~= 0 then
		return x, z
	end
end

--at the end of the turn of the army (armyTurn): the fronts counted the first time, then the lines of the minute
function TacticTM:frontsTurn(frame)
	local frontsam = self.ai.frontsam ---@type table? none in some specs
	if not DebugGM.BLACKBOX or not frontsam then
		return
	end
	local FRONTS, minute = frontsam:Fronts(self.teamId, frame), math.floor(frame / Toolbox.MINUTE)
	if not FRONTS or minute == self.frontsMinute then
		return
	end
	self.frontsMinute = minute
	frontsam:Look(minute)
	local alone = 0 --the metal of the enemy known on the fronts where the alliance has nobody
	for front, FRONT in ipairs(FRONTS) do
		if FRONT.allies > 0 or FRONT.theirs > 0 then
			self:frontSideLine(front, FRONT, frame)
		end
		alone = alone + (FRONT.allies == 0 and FRONT.theirs or 0)
	end
	self:frontCostLine(FRONTS, alone, frame)
	self:reachLine(frame)
	frontsam:AreasLook(self.teamId, minute, frame)
end

--"[SGO bb] <frame> <team> frontside front=1 kind=land ours=3000 allies=8000 theirs=5000 mex=6 allymex=17 theirmex=9": of a
--front where one of the two sides has an army: the metal of ours, of the whole alliance (ours too) and of the enemy known;
--the extractors of the same three
function TacticTM:frontSideLine(front, FRONT, frame)
	local text = "front=%d kind=%s ours=%d allies=%d theirs=%d mex=%d allymex=%d theirmex=%d"
	text = string.format(
		text,
		front,
		FRONT.kind,
		FRONT.army[self.teamId] or 0,
		FRONT.allies,
		FRONT.theirs,
		FRONT.mexes[self.teamId] or 0,
		FRONT.allyMexes,
		FRONT.theirMexes
	)
	DebugGM.BB(frame, self.teamId, "frontside", text)
end

--"[SGO bb] <frame> <team> frontcost fronts=3 army=5000 cannot=400 other=0 push=yes pushfront=1 armyfront=2 pushmetal=3200
--alone=600": how many fronts; of the units in the lines of the team (not the raiders) the metal, the one sent to a place
--where it cannot go, and the one sent to a front that is not the one where it is; if the target of the push is on another
--front than most of the army (none: no push, or one of the two is on no front), the front of the target and the one with
--most of the army (0: none), the metal of the army on another front than the target; the metal of the enemy known on the
--fronts where the alliance has nobody
function TacticTM:frontCostLine(FRONTS, alone, frame)
	local frontsam, mapgm = self.ai.frontsam, self.ai.mapgm
	local army, cannot, other, most, ON = 0, 0, 0, 0, {} ---@type number, number, number, integer, table<integer, number>
	for anchor, LINE in pairs(self.ai.militarytm.LINES) do
		for n = 1, LINE.count do
			local behaviour = LINE.MEMBERS[n]
			local UNIT, x, z = behaviour.UNIT, behaviour:Position()
			local front = x and frontsam:At(UNIT.mtype, x, z) or 0
			local toX, toZ = sentTo(behaviour)
			army = army + UNIT.metalCost
			if x and toX then
				local to = frontsam:At(UNIT.mtype, toX, toZ)
				if mapgm:ComponentAt(UNIT.mtype, x, z) > 0 and not mapgm:Reachable(UNIT.mtype, x, z, toX, toZ) then
					cannot = cannot + UNIT.metalCost
				elseif front > 0 and to > 0 and front ~= to then
					other = other + UNIT.metalCost
				end
			end
			if anchor == Toolbox.FRONT_KEY then
				ON[front] = (ON[front] or 0) + UNIT.metalCost
			end
		end
	end
	ON[0] = nil
	for front = 1, #FRONTS do
		most = (ON[front] or 0) > (ON[most] or 0) and front or most
	end
	local PUSH = self.PUSH
	local target, apart, away = PUSH and frontsam:At(nil, PUSH.goX, PUSH.goZ) or 0, "none", 0
	if target > 0 and most > 0 then
		apart = target ~= most and "yes" or "no"
		for front, metal in pairs(ON) do
			away = away + (front ~= target and metal or 0)
		end
	end
	local text = "fronts=%d army=%d cannot=%d other=%d push=%s pushfront=%d armyfront=%d pushmetal=%d alone=%d"
	text = string.format(text, #FRONTS, army, cannot, other, apart, target, most, away, alone)
	DebugGM.BB(frame, self.teamId, "frontcost", text)
end

--the metal spots to take ahead of the line that UNIT reaches from our lab (raceCells)
function TacticTM:spotsAhead(UNIT, baseX, baseZ)
	local buildingstm, OUT, ahead = self.ai.buildingstm, {}, 0 ---@type table, integer[], integer
	local x, z = self:roadStart(UNIT, baseX, baseZ)
	for n = 1, buildingstm:OpenSpots(UNIT, x, z, OUT) do
		local spot = buildingstm.SPOTS[OUT[n]]
		ahead = ahead + ((self:AheadNow(spot.x, spot.z) or -1) >= 0 and 1 or 0)
	end
	return ahead
end

--"[SGO bb] <frame> <team> reach army=5000 nopost=3000 could=2500 mtype=amp spots=0 armyspots=12" (order 149 bis): the army that
--cannot fight for where it is sent. Of its units on the ground the metal; of the ones with no post (MilitaryTM:postOf: the one point of the
--front closest to the enemy, that they do not reach) the metal, and the part that reaches another point of the line; the mobility with most of
--the metal; the metal spots to take ahead of the line that the builder of the faction reaches, the only ones in the race of the targets,
--and the ones that a unit of that mobility reaches
function TacticTM:reachLine(frame)
	local ai = self.ai
	local baseX, baseZ = ai.alliesam:Base(self.teamId)
	local FACTION = ai.builderstm and ai.builderstm.FACTION ---@type table?
	local BUILDER = FACTION and ai.armygm.UNITS[FACTION.builder] ---@type table?
	if not baseX or not BUILDER then
		return
	end
	local XS, ZS, count = self.FRONT_X, self.FRONT_Z, self.frontCount
	local army, nopost, could, METAL, most = 0, 0, 0, {}, nil ---@type number, number, number, table<string, number>, table?
	for _, SQUAD in ipairs(ai.militarytm.SQUADS) do
		for _, behaviour in ipairs(SQUAD.mtype ~= "air" and SQUAD.MEMBERS or {}) do
			local UNIT, x, z = behaviour.UNIT, behaviour:Position()
			local cost, mtype, reaches = UNIT.metalCost, UNIT.mtype, false
			army, METAL[mtype] = army + cost, (METAL[mtype] or 0) + cost
			most = (not most or METAL[mtype] > METAL[most.mtype]) and UNIT or most
			for n = 1, x and not behaviour.post and count or 0 do
				reaches = reaches or ai.mapgm:Reachable(mtype, x, z, XS[n], ZS[n])
			end
			nopost = nopost + (behaviour.post and 0 or cost)
			could = could + (reaches and cost or 0)
		end
	end
	if not most then
		return
	end
	local text = "army=%d nopost=%d could=%d mtype=%s spots=%d armyspots=%d"
	local spots, armySpots = self:spotsAhead(BUILDER, baseX, baseZ), self:spotsAhead(most, baseX, baseZ)
	DebugGM.BB(frame, self.teamId, "reach", string.format(text, army, nopost, could, most.mtype, spots, armySpots))
end
