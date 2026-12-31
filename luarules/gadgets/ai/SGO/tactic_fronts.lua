--what one line for the whole map costs where the map has more than one front (order 149, 5, pandaro; FrontsAM), methods of
--TacticTM: the black box only, no choice reads it. Once a minute, the lines frontside and frontcost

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
