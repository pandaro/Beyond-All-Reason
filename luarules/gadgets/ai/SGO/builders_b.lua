shard_include("order_queue")
shard_include("build_priority")

--how a builder works: the orders of the job that BuildersTM gives it, and the building it is bound to. The events of the
--buildings reach it through BuildersTM: a behaviour hears only the events of its own unit
BuildersB = class(Behaviour)

local PRIORITY = 100 --of the behaviours of a builder, the one that has it
local EXIT_REACH = 8 --@tune 4 16 squares around the middle of the corridor where a free square is looked for, to leave a block
local ORDER_NEVER = 1000000 --frames: a builder that had no order had its last one this long before the start

--the fields of the job of a builder with its building begun (KeepSite)
local SITE_FIELDS =
	{ "job", "need", "why", "opening", "key", "defID", "x", "z", "beyond", "buildingID", "atHome", "antiair" }

local CMD_SHARE_UNIT = GameCMD and GameCMD.SHARE_UNIT
local spGetUnitPosition = Spring.GetUnitPosition
local spGetGroundHeight = Spring.GetGroundHeight
local spGetGameFrame = Spring.GetGameFrame

function BuildersB:Name()
	return "BuildersB"
end

function BuildersB:internalName()
	return "buildersb"
end

function BuildersB:Init()
	local engineUnit = self.unit:Internal()
	self.id = engineUnit:ID() ---@type integer
	self.UNIT = self.ai.armygm.UNITS[engineUnit:Name()] ---@type table
	self.isCommander = self.UNIT.category == "commander" ---@type boolean
	--order 60: an engineer of level 2 (LotsGM), it only reclaims (BuildersTM:engineerJob)
	self.engineer = self.ai.lotsgm:PurposeOf(self.UNIT.defId) == "engineer" ---@type boolean
	self.ready = false ---@type boolean built
	self.exit = nil ---@type integer? its place in the order the builders came out (BuildersTM:Ready)
	self.labX, self.labZ = nil, nil ---@type number?, number? the lab it came out of (OwnerCreated)
	self.leaving = false ---@type boolean just out of a lab: its first order leaves the yard, wherever it goes (order)
	self.waiting = false ---@type boolean built, without a job: BuildersTM tries again in its turns
	self.ai.alliesam:FledOver(self.id) --not in flight (BuildersTM:flee): the card lives longer than the AI of the team
	self.why = "lab" ---@type string? who gave its last order (order 88, military_over.lua)
	self.fleeTo = nil ---@type string? where: nano, home; the commander army, call, home (CommanderTM:Flee)
	self.fleeJob = nil ---@type string? the job it left
	self.SITE = nil ---@type table? the job with the building begun that it left to flee (KeepSite)
	self.post = nil ---@type string? its post: eco, expansion, static, of level 2 mex; nil a helper (builders_posts.lua)
	self.orderFrame = -ORDER_NEVER ---@type integer when the last order was given
	self.markFrame = -ORDER_NEVER ---@type integer the orderFrame of the last order with a marker behind it (Mark)
	self.lastOrder = "none" ---@type string
	self.checkFrame = 0 ---@type integer when a builder that helps last looked at the needs
	--order 57: when it arrives at the place of its last build order, by the road it was given (order); where it was at
	--the last look of BuildersTM:stuck, and when
	self.arrivalFrame = 0 ---@type integer
	self.stuckX, self.stuckZ, self.stuckFrame = 0, 0, 0 ---@type number, number, integer
	--its last extractor (BuildersTM:pairStart): the place, the key and the type; with a tower too (orders 53, 96), what
	--comes next, tower or mex (nil none), and the extractor made (false if none, or once its radar
	--is asked: BuildersTM:expanderRadar)
	self.pairNext = nil ---@type string?
	self.pairX, self.pairZ, self.pairKey, self.pairDef, self.pairJob = 0, 0, 0, 0, "mex" ---@type number, number, integer, integer, string
	self.pairID = false ---@type integer|false
	self.pairTower, self.pairCell = 0, 0 ---@type integer, integer the tower of who expands and its cell, of a pair
	--order 108: after a job of its post an antiair tower may come (BuildersTM:AntiairJob): the post it did it for, nil if
	--none since its last antiair tower, and where
	self.airAfter = nil ---@type string?
	self.airX, self.airZ = 0, 0 ---@type number, number
	self.mexFrame = nil ---@type integer? when it took the spot of SeeMex, nil once its end is written (MexEnd)
	--the places where its orders failed since it last had them all to choose from (BuildersTM:assign)
	self.TRIED = {} ---@type table<integer, true?>
	BuildPriority.Born(self)
	self:Clear()
	--the arrays of the orders, used again
	self.BUILD_PARAMS = { 0, 0, 0, 0 } ---@type number[] x, y, z, facing
	self.GUARD_PARAMS = { 0 } ---@type number[] also of a reclaim
	self.MOVE_PARAMS = { 0, 0, 0 } ---@type number[]
	self.AREA_PARAMS = { 0, 0, 0, 0 } ---@type number[] x, y, z, radius (ReclaimArea)
	self.COMMANDS, self.PARAMS, self.OPTIONS = {}, {}, {} ---@type integer[], table[], integer[] a queue (order)
	self.MARK_COMMANDS = { CMD.REMOVE, CMD.WAIT } ---@type integer[] the queue of Mark
	self.MARK_PARAMS, self.MARK_OPTIONS = { { CMD.WAIT }, { 0 } }, { CMD.OPT_ALT, CMD.OPT_SHIFT } ---@type number[][], integer[]
	self.MOVES = {} ---@type number[][] the places of its MOVE commands (queueMove)
	self:SetPriority(PRIORITY)
	self.ai.builderstm:Add(self)
end

function BuildersB:Clear() --no job: no place promised to it
	if self.mexFrame then
		self:MexEnd("lost")
	end
	self.ai.alliesam:Unpromise(self.id)
	self.job = nil ---@type string? mex, solar, wind, storage, nano, lab, llt, assist, reclaim, seemex, reclaimmex
	self.need = nil ---@type string? why: the name of the intent, help, or the job of the opening
	self.opening = false ---@type boolean the job is of the opening (ManagementTM:OpeningJobs)
	self.helping = false ---@type boolean it helps because it has no need to do
	self.key = nil ---@type integer? the place that BuildingsTM promised it
	self.defID = nil ---@type integer? what it builds
	self.x, self.z = nil, nil ---@type number?, number? where
	self.beyond = false ---@type boolean what it builds is beyond the line (CommanderB:pushTurn)
	self.buildingID = nil ---@type integer? the building it made, or helps
	self.atHome = false ---@type boolean the tower or the radar near its lab (BuildersTM:tryHome): an eco keeps it
	self.antiair = false ---@type boolean what it builds is a tower of the air (BuildersTM:AntiairJob): an eco keeps it
	self.assistLab = false ---@type boolean the building it helps is a lab
	self.nanoID = nil ---@type integer? of a reclaim: the nano turret that goes on the place of the panel
	self.foeMexID = nil ---@type integer? the extractor of the enemy that it reclaims (ReclaimMex)
	self.shelterID = nil ---@type integer? the nano turret of ours that it fled to and guards (BuildersTM:shelter)
	self.leaderID = nil ---@type integer? the builder that it follows (Follow)
	self.rezCell = nil ---@type integer? the cell of wrecks of an engineer (ReclaimArea)
	self.waiting = false
end

--it walks to x, z: no job; why: who sends it (military_over.lua). In flight by the road with the least threat (order)
function BuildersB:Move(x, z, why)
	self.why = why
	local MOVE = self.MOVE_PARAMS
	MOVE[1], MOVE[2], MOVE[3] = x, spGetGroundHeight(x, z), z
	if self.ai.alliesam:Fled(self.id) then
		self:order(CMD.MOVE, MOVE, x, z)
		return
	end
	self.game:GiveOrder(self.id, CMD.MOVE, MOVE, 0, "1-1")
	self.orderFrame = spGetGameFrame()
end

function BuildersB:Fight(x, z, why) --it goes to x, z by FIGHT (order 59: it repairs and reclaims on its way): no job
	self.why = why
	local MOVE = self.MOVE_PARAMS
	MOVE[1], MOVE[2], MOVE[3] = x, spGetGroundHeight(x, z), z
	self.game:GiveOrder(self.id, CMD.FIGHT, MOVE, 0, "1-1")
	self.orderFrame = spGetGameFrame()
end

function BuildersB:Position() --x, z; nil if it is gone (MilitaryTM:RezCell, of an engineer)
	local x, _, z = spGetUnitPosition(self.id)
	return x, z
end

--order 60: an engineer reclaims the area x, z, radius (its cell of wrecks i): job wrecks
function BuildersB:ReclaimArea(i, x, z, radius)
	self:Clear()
	self.job, self.rezCell, self.why = "wrecks", i, "rez"
	local AREA = self.AREA_PARAMS
	AREA[1], AREA[2], AREA[3], AREA[4] = x, spGetGroundHeight(x, z), z, radius
	self.game:GiveOrder(self.id, CMD.RECLAIM, AREA, 0, "1-1")
	self.orderFrame = spGetGameFrame()
	self.lastOrder = "wrecks " .. i
end

--the unit is given to an ally (BuildersTM:Ready; which one: LabsTM:GiftOut), at high priority: the game leaves it the one
--that it has
function BuildersB:GiveTo(team)
	BuildPriority.Give(self, false)
	self.game:GiveOrder(self.id, CMD_SHARE_UNIT, { team }, 0, "1-1")
end

function BuildersB:Wait() --no job to give it now
	self:Clear()
	self.waiting = true
end

function BuildersB:Build(job, key, defID, x, z)
	self:Clear()
	self.job, self.key, self.defID, self.x, self.z = job, key, defID, x, z
	self.why = MilitaryTM.JobWhy(job)
	self.beyond = self.ai.tactictm:Beyond(x, z)
	local PARAMS = self.BUILD_PARAMS
	PARAMS[1], PARAMS[2], PARAMS[3] = x, spGetGroundHeight(x, z), z
	PARAMS[4] = self.ai.buildingstm:FacingOf(key)
	local halfX, halfZ = self.ai.placesgm:HalfOf(defID, PARAMS[4])
	self:order(-defID, PARAMS, x, z)
	local tower = Toolbox.TowerPromised(self) and defID or nil
	self.ai.alliesam:Promise(self.ai.id, self.id, x, z, halfX, halfZ, self.arrivalFrame, tower, defID)
	self.lastOrder = string.format("%s %d,%d", job, x, z)
end

--a marker behind its last order: a WAIT at the end of its queue, with the frame of that order, that the engine never
--drops; the marker before it goes. Seen there, the order has arrived too (BuildersTM:dropped); the next order takes it away
function BuildersB:Mark()
	self.MARK_PARAMS[2][1] = self.orderFrame
	if OrderQueue.Give(self, self.MARK_COMMANDS, self.MARK_PARAMS, self.MARK_OPTIONS, nil) then
		self.markFrame = self.orderFrame
	end
end

--guard the building: it helps while it is built, and the order does not end with it, so the builder is never idle
--before the next job; that comes from the events of the building. A lab is guarded while it makes something
function BuildersB:Assist(unitID, isLab)
	self:Clear()
	self.job, self.buildingID, self.assistLab = "assist", unitID, isLab
	self.why = "help"
	self.GUARD_PARAMS[1] = unitID
	local x, _, z = spGetUnitPosition(unitID)
	self:order(CMD.GUARD, self.GUARD_PARAMS, x or 0, z or 0)
	self.lastOrder = "assist " .. unitID
end

function BuildersB:GoOn() --its own building stopped: the order again, by a guard, and it keeps its job
	self.GUARD_PARAMS[1] = self.buildingID
	local x, _, z = spGetUnitPosition(self.buildingID)
	self:order(CMD.GUARD, self.GUARD_PARAMS, x or 0, z or 0)
	self.lastOrder = "go on " .. self.buildingID
end

function BuildersB:KeepSite() --its job, for when it is back (BuildersTM:leave)
	self.SITE = {}
	for _, field in ipairs(SITE_FIELDS) do
		self.SITE[field] = self[field]
	end
end

function BuildersB:TakeUpSite() --the job of SITE again, on its building, still there (BuildersTM:takeUp)
	self:Clear()
	for _, field in ipairs(SITE_FIELDS) do
		self[field] = self.SITE[field]
	end
	self:GoOn()
end

--fled to the nano turret of ours unitID (BuildersTM:leave): it guards it, so it walks there and repairs it when damaged,
--and is repaired by it; the order does not end while the nano turret is there
function BuildersB:Guard(unitID)
	self:Clear()
	self.shelterID, self.why = unitID, "flee"
	self.GUARD_PARAMS[1] = unitID
	local x, _, z = spGetUnitPosition(unitID)
	self:order(CMD.GUARD, self.GUARD_PARAMS, x or 0, z or 0)
	self.lastOrder = "guard " .. unitID
end

--the builder unitID that it helps (builders_posts.lua): it guards it, so it follows it and helps what it builds; the
--order does not end while that one is there. Its job follow
function BuildersB:Follow(unitID)
	self:Clear()
	self.job, self.leaderID, self.why = "follow", unitID, "help"
	self.GUARD_PARAMS[1] = unitID
	local x, _, z = spGetUnitPosition(unitID)
	self:order(CMD.GUARD, self.GUARD_PARAMS, x or 0, z or 0)
	self.lastOrder = "follow " .. unitID
end

--reclaim the panel whose place, key at x, z, is for the nano turret nanoID: the builder builds it when the panel is gone
function BuildersB:Reclaim(panelID, key, nanoID, x, z)
	self:Clear()
	self.job, self.key, self.buildingID, self.nanoID, self.x, self.z = "reclaim", key, panelID, nanoID, x, z
	self.why = "reclaim"
	self.GUARD_PARAMS[1] = panelID
	self:order(CMD.RECLAIM, self.GUARD_PARAMS, x, z)
	self.lastOrder = "reclaim " .. panelID
end

--it goes to the metal spot key at x, z, promised to it for the extractor defID, that the engine refuses: job seemex. There
--BuildersTM:lookMex says what comes next
function BuildersB:SeeMex(key, defID, x, z)
	self:Clear()
	self.job, self.key, self.defID, self.x, self.z = "seemex", key, defID, x, z
	self.why, self.mexFrame = MilitaryTM.JobWhy("mex"), spGetGameFrame()
	local MOVE = self.MOVE_PARAMS
	MOVE[1], MOVE[2], MOVE[3] = x, spGetGroundHeight(x, z), z
	self:order(CMD.MOVE, MOVE, x, z)
	local halfX, halfZ = self.ai.placesgm:HalfOf(defID, self.ai.buildingstm:FacingOf(key))
	self.ai.alliesam:Promise(self.ai.id, self.id, x, z, halfX, halfZ, self.arrivalFrame, nil, defID)
	self.lastOrder = string.format("seemex %d,%d", x, z)
end

--it reclaims the extractor of the enemy mexID on the spot of SeeMex, that stays promised to it: job reclaimmex
function BuildersB:ReclaimMex(mexID)
	self.job, self.foeMexID = "reclaimmex", mexID
	self.GUARD_PARAMS[1] = mexID
	self:order(CMD.RECLAIM, self.GUARD_PARAMS, self.x, self.z)
	self.lastOrder = "reclaimmex " .. mexID
end

--"[SGO bb] <frame> <team> mexreclaim unit=20 spot=12 end=reclaimed why=- seconds=41": how a spot of SeeMex ended: reclaimed,
--the extractor of the enemy is gone; free, nothing on it any more; nothing, still refused and no extractor of the enemy
--there; lost, the builder left it, why dead, fled or left (a danger there, another job). The seconds since it was taken
function BuildersB:MexEnd(how)
	local frame, start = spGetGameFrame(), self.mexFrame
	self.mexFrame = nil
	if not DebugGM.BLACKBOX then
		return
	end
	local why = "-"
	if how == "lost" then
		local CARD = self.ai.alliesam:Unit(self.id) ---@type table?
		why = (not CARD or CARD.dead) and "dead" or self.ai.alliesam:Fled(self.id) and "fled" or "left"
	end
	local text = "unit=%d spot=%d end=%s why=%s seconds=%d"
	text = string.format(text, self.id, -self.key, how, why, (frame - start) / Toolbox.SECOND)
	DebugGM.BB(frame, self.ai.id, "mexreclaim", text)
end

function BuildersB:arrival(x, z) --the frame when it arrives at x, z in a straight line at its speed
	local unitX, _, unitZ = spGetUnitPosition(self.id)
	local speed = self.UNIT.speed ---@type number
	if not unitX or speed <= 0 then
		return spGetGameFrame()
	end
	return spGetGameFrame() + Toolbox.Distance(x, z, unitX, unitZ) / speed * Toolbox.SECOND
end

function BuildersB:Bind(buildingID) --its building is there: the place is no more a promise
	self.buildingID = buildingID
	self.ai.alliesam:Unpromise(self.id)
end

--a builder in a block of ours that goes to another cell leaves it first, to the corridor; one just out of the lab always,
--or it would build from the yard and the lab could not go on; not one that flies: it is over the yard. To build, or to a spot of SeeMex, it goes by the road
--with no threat of ControlAM:SafeRoad (order 31) when the shortest one crosses a threat: MOVE to its turns first;
--in flight (order 95) wherever it goes, and when no road is without threat by the one with the least. The
--frame it arrives, by all the turns, and where it is now (order 57: BuildersTM:stuck)
function BuildersB:order(cmdID, params, toX, toZ)
	local x, _, z = spGetUnitPosition(self.id)
	local buildingstm = self.ai.buildingstm
	local i = x and self.UNIT.mtype ~= "air" and buildingstm:BlockAt(x, z)
	local freeX, freeZ ---@type number?, number?
	if i and (self.leaving or i ~= self.ai.gridgm:RawPosToIndex(toX, toZ)) then
		local corridorX, corridorZ = buildingstm:Corridor(i, x, z)
		local pathgm = self.ai.pathgm
		local half, reach = pathgm:HalfFootprint(self.UNIT.defId), EXIT_REACH * Game.squareSize
		freeX, freeZ =
			pathgm:NearestFree(self.UNIT.mtype, self.ai.alliesam.LAB_LIST, corridorX, corridorZ, nil, reach, half)
	end
	self.leaving = false
	local controlam = self.ai.controlam
	local flees, road = self.ai.alliesam:Fled(self.id), 0
	if x and (cmdID < 0 or flees or self.job == "seemex") then
		local safe, _, least = controlam:SafeRoad(self.UNIT, x, z, toX, toZ, self.id)
		road = safe or flees and least or 0
		if DebugGM.BLACKBOX and (cmdID < 0 or self.job == "seemex") then
			self.ai.forecasttm:PlaceLook(self, x, z, freeX, freeZ, safe, road)
		end
	end
	local frame = spGetGameFrame()
	self.stuckX, self.stuckZ, self.stuckFrame = x or toX, z or toZ, frame
	local length, lastX, lastZ = 0, x or toX, z or toZ
	if freeX then
		length, lastX, lastZ = Toolbox.Distance(lastX, lastZ, freeX, freeZ), freeX, freeZ
	end
	local ROAD = controlam.ROAD
	for k = 1, road - 1 do
		length = length + Toolbox.Distance(lastX, lastZ, ROAD[2 * k - 1], ROAD[2 * k])
		lastX, lastZ = ROAD[2 * k - 1], ROAD[2 * k]
	end
	length = length + Toolbox.Distance(lastX, lastZ, toX, toZ)
	local speed = self.UNIT.speed ---@type number
	self.arrivalFrame = frame + (speed > 0 and length / speed * Toolbox.SECOND or 0)
	if freeX or road > 1 then
		local n = 0
		if freeX then
			n = self:queueMove(n + 1, freeX, freeZ)
			self.ai.builderstm:CountExit()
		end
		for k = 1, road - 1 do --the last turn is where it builds
			n = self:queueMove(n + 1, ROAD[2 * k - 1], ROAD[2 * k])
		end
		n = n + 1
		local COMMANDS, PARAMS, OPTIONS = self.COMMANDS, self.PARAMS, self.OPTIONS
		COMMANDS[n], PARAMS[n], OPTIONS[n] = cmdID, params, CMD.OPT_SHIFT
		Toolbox.ClearTail(COMMANDS, n)
		Toolbox.ClearTail(PARAMS, n)
		Toolbox.ClearTail(OPTIONS, n)
		OrderQueue.Give(self, COMMANDS, PARAMS, OPTIONS, nil)
	elseif not self.game:GiveOrder(self.id, cmdID, params, 0, "1-1") then
		OrderQueue.Refused(self.ai, self:Name(), self.id, cmdID, 1)
	end
	self.orderFrame = frame
end

--the command n of the queue of order: MOVE to x, z (the first without shift); its tables used again. n
function BuildersB:queueMove(n, x, z)
	local MOVES = self.MOVES
	local MOVE = MOVES[n] or { 0, 0, 0 }
	MOVES[n] = MOVE
	MOVE[1], MOVE[2], MOVE[3] = x, spGetGroundHeight(x, z), z
	self.COMMANDS[n], self.PARAMS[n], self.OPTIONS[n] = CMD.MOVE, MOVE, n == 1 and 0 or CMD.OPT_SHIFT
	return n
end

-- the events of its unit

function BuildersB:OwnerCreated(_, _, _, builderId)
	if builderId and self.ai.labstm.LABS[builderId] then
		local x, _, z = spGetUnitPosition(builderId)
		self.labX, self.labZ = x, z
	end
end

function BuildersB:OwnerBuilt()
	self.leaving = self.labX ~= nil
	Toolbox.Hold(self.game, self.id) --order 64: one not out of a lab of ours (given, raised) to hold position too
	self.ai.builderstm:Ready(self)
end

function BuildersB:OwnerDead() --once: BuildersTM:UnitDead calls it before the framework
	if self.ai.builderstm.BUILDERS[self.id] ~= self then
		return
	end
	if DebugGM.BLACKBOX then
		self.ai.builderstm:BBDead(self)
		if self.ready and self.ai.militarytm then
			self.ai.militarytm:OverDead(self)
		end
	end
	self.ai.builderstm:Remove(self)
end

--an idle builder gets no job from here: with a job it waits for the events of its building, and the turns of BuildersTM
--find the orders that failed. Idle means a problem, or the end of the game: written and counted
function BuildersB:OwnerIdle()
	if OrderQueue.GiveRest(self) then
		return
	end
	local builderstm = self.ai.builderstm ---@type table
	builderstm:IdleLine(self, builderstm:Idle(self))
end
