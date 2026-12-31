--the builder of the victory (orders 104, 5, and 111, 2, pandaro), methods of BuildersTM. The army has won a place (TacticTM.WON,
--tactic_victory.lua) and waits there: the builder closest to it comes (VictoryBuilder), taken from what it does, but
--not one with a building of its own begun (order 116, pandaro): with all of them busy it is asked again at every turn. There
--(victoryJob), before any other job (assign), its need victory:
--  first the light tower that covers the point of the target (mexTower), while the push is not over, and after it if the
--  army had gone on (order 141, pandaro); a light one begun by
--  who died or fled, finished, never one of another class (order 135, pandaro: it does the job it is called for); with no
--  place for it now, the rest, then it waits there and asks again, but with the push over it is done;
--  then the extractors and the geothermals of the cell still free; an extractor refused by the engine, that holds the spot
--  busy in the frame when the one on it dies, asked again at the next turn, once a place (wonRefused);
--  then the radar, if none of the alliance reaches the point;
--then its own jobs again. The lane does not count. It flees as every builder (flee); on its way it does not leave the job for
--the count at the place (dropLost) while the push is not over, nor for its tower after it. The army that goes on without the tower (order 140, pandaro)
--leaves it its jobs there. Dead or fled, the closest after it comes, only while the army waits; one is looked for once even if a tower holds the place already, for the rest. A push that ends
--with the army there and no tower, or the next place won: it leaves what it has not begun. The tower and the buildings are of its own side (DefOf). The commander that
--helps the T2 (CommanderTM:HelpsT2) is not called, and one that begins to help it is of the victory no more

local spGetUnitPosition = Spring.GetUnitPosition

function BuildersTM:initVictory()
	self.WON = nil ---@type table? the place its builder is for (TacticTM.WON)
	self.wonBuilder = nil ---@type table? the builder of the victory
	self.wonFrame, self.wonThere = 0, false ---@type integer, boolean when it was sent; it got there (victoryLine)
	self.wonRefused = nil ---@type integer? the frame when the engine first refused an extractor there (victoryMex)
	self.wonAsked, self.wonDone = false, false ---@type boolean, boolean a builder was looked for; nothing is left to do there
	self.wonTower = false ---@type boolean the black box: the line of its tower is written
end

--who comes to x, z: the closest builder of level 1 that makes the light tower and gets there, not the eco, not fled; the
--commander only with none of those alive, and not while it helps the T2. Not one with a building of its own begun (not helped
--nor reclaimed). nil if none may now; whether there is one, fled or busy too; and how many are busy
function BuildersTM:VictoryBuilder(x, z)
	local mapgm, alliesam = self.ai.mapgm, self.ai.alliesam
	local best, least, any, commander = nil, math.huge, false, nil ---@type table?, number, boolean, table?
	local busyCount, commanderBusy = 0, false ---@type integer, boolean
	for _, builder in ipairs(self.LIST) do
		local unitX, _, unitZ = spGetUnitPosition(builder.id)
		local may = builder.ready and unitX and self:DefOf(builder, "llt") ~= nil
		may = may and self.ai.tactictm:FlyerMay(builder.UNIT, x, z)
		may = may and mapgm:Reachable(builder.UNIT.mtype, unitX, unitZ, x, z)
		local busy = builder.buildingID ~= nil and builder.job ~= "assist" and builder.job ~= "reclaim"
		if may and builder.isCommander then
			commander = not self.ai.commandertm:HelpsT2(builder.id) and builder or commander
			commanderBusy = busy
		elseif may and not builder.engineer and builder.post ~= "eco" and not LotsGM.IsAdvanced(builder.UNIT) then
			local distance = Toolbox.DistanceSquared(x, z, unitX, unitZ)
			any = true
			busyCount = busyCount + (busy and 1 or 0)
			if distance < least and not busy and not alliesam:Fled(builder.id) then
				best, least = builder, distance
			end
		end
	end
	if not any and commander then
		local free = not commanderBusy and not alliesam:Fled(commander.id)
		return free and commander or nil, true, commanderBusy and 1 or 0
	end
	return best, any, busyCount
end

--at every turn: the place won changed or was left, the builder of it dead or fled, another one sent
function BuildersTM:victoryTurn(frame)
	local WON, builder = self.ai.tactictm.WON, self.wonBuilder
	if WON ~= self.WON then
		if builder then
			local left = self.BUILDERS[builder.id] ~= builder and "dead" or builder.buildingID and "begun" or "left"
			self:victoryLine("lost", builder, frame, left)
		end
		self.WON, self.wonBuilder, self.wonAsked, self.wonDone = WON, nil, false, false
		self.wonRefused, self.wonTower = nil, false
		if builder and builder.need == "victory" and not builder.buildingID and self.BUILDERS[builder.id] then
			self:release(builder)
			self:assign(builder)
		end
		builder = nil
	end
	if not WON then
		return
	end
	local dead = builder and self.BUILDERS[builder.id] ~= builder
	local why = dead and "dead" or builder and self:victoryLost(builder)
	if why then
		self:victoryLine("lost", builder, frame, why)
		builder, self.wonBuilder = nil, nil
	end
	--done, and the tower lost while the army still waits: again
	local lost = self.wonDone and WON.waits and not self.ai.alliesam:HoldsPlace(WON.x, WON.z)
	if not builder and (lost or not self.wonDone) and (WON.waits or not self.wonAsked) then
		local first = not self.wonAsked
		self.wonAsked, self.wonDone = true, false
		local called, _, busyCount = self:VictoryBuilder(WON.x, WON.z)
		builder = called
		if builder then
			self.wonBuilder, self.wonFrame, self.wonThere = builder, frame, false
			self:victoryLine("go", builder, frame, builder.need or "none", busyCount)
			self:release(builder)
			self:assign(builder)
		elseif first and busyCount > 0 and DebugGM.BLACKBOX then
			local text = string.format("event=busy cell=%d busy=%d", WON.i, busyCount)
			DebugGM.BB(frame, self.teamId, "victory", text)
		end
	end
	if builder and not self.wonThere then
		local x, _, z = spGetUnitPosition(builder.id)
		if x and Toolbox.Distance(x, z, WON.x, WON.z) <= (builder.UNIT.buildDistance or 0) then
			self.wonThere = true
			self:victoryLine("there", builder, frame, builder.need or "none")
		end
	end
end

--why the builder of the victory, alive, is so no more, nil if it is: fled, or t2, the commander that helps the T2 now
function BuildersTM:victoryLost(builder)
	return self.ai.alliesam:Fled(builder.id) and "fled"
		or builder.isCommander and self.ai.commandertm:HelpsT2(builder.id) and "t2"
		or nil
end

--the job of the builder of the victory (see the top): true if it has one, or waits there for the tower or for the next
--turn, an extractor refused in this frame
function BuildersTM:victoryJob(builder)
	local WON = self.WON
	if builder ~= self.wonBuilder or not WON or self:victoryLost(builder) then
		return false
	end
	local over = not WON.held
	local tower = over and not WON.onward or self.ai.alliesam:HoldsPlace(WON.x, WON.z)
	if tower and not self.wonTower then
		self.wonTower = true
		self:victoryLine("tower", builder, Spring.GetGameFrame(), self.wonThere and "there" or "away")
	end
	local took = not tower and self:victoryTower(builder, WON)
	took = took or self:victoryMex(builder, WON.SPOTS, "mex") or self:victoryMex(builder, WON.GEOS, "geo")
	if not took and (not tower and not over or self.wonRefused == Spring.GetGameFrame()) then
		builder:Wait()
		return true
	elseif not took then
		took = self:victoryRadar(builder, WON)
		self:victoryLine("done", builder, Spring.GetGameFrame(), took and "radar" or "none")
		self.wonBuilder, self.wonDone = nil, true
	end
	if took then
		builder.need = "victory"
	end
	return took
end

--the light tower of ours under way that covers the point, else a new one: true if taken
function BuildersTM:victoryTower(builder, WON)
	local statictm = self.ai.statictm
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		local light = CARD.x and not CARD.finished and statictm:classOf(CARD.UNIT.defId) == "light"
		local squared = light and Toolbox.DistanceSquared(CARD.x, CARD.z, WON.x, WON.z)
		if squared and Toolbox.Guards(CARD.UNIT, WON.x, WON.z, squared) then
			builder:Assist(CARD.id, false)
			return true
		end
	end
	return self:mexTower(builder, WON.x, WON.z)
end

--the first place of LIST (spots, or geos with kind geo) still free where no order failed, or with a building of ours
--under way: true if taken. With the push over it is safe for the builder (ControlAM:SafeTo). An extractor of ours that has
--just died is still on its spot for EcoAM, till its next round: the registers of the buildings are asked (TakenBy)
function BuildersTM:victoryMex(builder, LIST, kind)
	local buildingstm, defID, geo = self.ai.buildingstm, self:DefOf(builder, kind), kind == "geo"
	if not defID then
		return false
	end
	for _, k in ipairs(LIST) do
		local spot = (geo and buildingstm.GEOS or buildingstm.SPOTS)[k]
		local state = (geo and buildingstm.GEO_STATE or buildingstm.SPOT_STATE)[k]
		local CARD = state > 0 and self.ai.alliesam:Unit(state) ---@type table?
		local whose = self.ai.ecoam:SpotState(spot)
		local gone = whose == "ours" and not geo and not self.ai.ecoam:TakenBy(self.teamId, spot.x, spot.z)
		local free = state == 0 and (whose == "free" or gone) and not buildingstm:PlaceFailed(k, geo)
		if CARD and not CARD.finished and not CARD.dead then
			builder:Assist(state, false)
			return true
		elseif free and (self.WON.held or self.ai.controlam:SafeTo(builder.UNIT, builder.id, spot.x, spot.z)) then
			local madeID = self:DefAt(builder, defID, spot.x, spot.z) --a geothermal in the water has its twin
			local key, x, z = buildingstm[geo and "TakeGeo" or "TakeSpot"](buildingstm, k, madeID, builder.id)
			if key then
				builder:Build(kind, key, madeID, x, z)
				return true
			elseif not geo then
				self.wonRefused = self.wonRefused or Spring.GetGameFrame()
			end
		end
	end
	return false
end

--the radar near the point, if none of the alliance reaches it (tryOutpost): true if taken
function BuildersTM:victoryRadar(builder, WON)
	local defID = self:DefOf(builder, "radar")
	local distance = defID and self.ai.alliesam:RadarDistance(WON.x, WON.z) or 0
	if not defID or distance < (self.ai.armygm.DEFS[defID].radarDistance or 0) then
		return false
	end
	local taken, why = self:tryOutpost(builder, "radar", WON.x, WON.z)
	if taken then
		self:radarLine(builder, "victory", "push", distance)
	else
		self:RadarNo(builder, "victory", "push", WON.x, WON.z, distance, why)
	end
	return taken
end

--"[SGO bb] <frame> <team> victory event=go cell=812 unit=20 def=armck post=expansion why=expansion x=1500 z=2300 far=900
--frames=0 push=on onward=no": the builder of the victory: go, sent, why its need till then; there, the place in its build distance; lost, why
--fled, dead or t2, or with the place no more the one won: begun, it finishes what it builds, or left; tower, the place has
--one finished, why there or away, where the builder is; done, its last job there, why radar or none. onward=yes: the army went on before; push=over: the push has ended. Its post, where it is, how far, the frames since it was sent;
--go also busy=1, the builders with a building begun when it was asked. "event=busy cell=812 busy=2": nobody to send at the
--first asking, for those
function BuildersTM:victoryLine(event, builder, frame, why, busyCount)
	if not DebugGM.BLACKBOX then
		return
	end
	local WON = self.WON ---@type table
	local x, _, z = spGetUnitPosition(builder.id)
	local text = "event=%s cell=%d unit=%d def=%s post=%s why=%s x=%d z=%d far=%d frames=%d push=%s onward=%s"
	text = string.format(
		text,
		event,
		WON.i,
		builder.id,
		builder.UNIT.name,
		builder.isCommander and "commander" or builder.post or "helper",
		why,
		x or 0,
		z or 0,
		x and Toolbox.Distance(x, z, WON.x, WON.z) or -1,
		frame - self.wonFrame,
		WON.held and "on" or "over",
		WON.onward and "yes" or "no"
	)
	if busyCount then
		text = text .. " busy=" .. busyCount
	end
	DebugGM.BB(frame, self.teamId, "victory", text)
end
