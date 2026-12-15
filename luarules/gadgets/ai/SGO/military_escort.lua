--the lines of MilitaryTM on the builders (decision 82, order 23): the units of a squad that forms, with no mission, do
--not wait at its rally point. They go to the builders of ours in expansion or static alive, the commander too
--(expanding): the units of a squad all go to the same builder, the one farthest from the base centre (order 34; the
--one with the fewest before) of the ones on our side (order 35); when it dies, or is no longer in expansion, all go to the next farthest. With no builder
--in expansion that it reaches, the squad goes to our building closest to the enemy, and leaves it for a builder once
--one reaches it. The units of a builder (its line) do not
--follow it: they stand still in a small line in front of it, on the side of the enemy, at LINE_AHEAD (their longest
--range and 100) from it, across the way to the enemy, a unit every LINE_SPACING; a MOVE to its place, given again only
--once the place moved more than LINE_MOVE (the builder walks, the enemy changes side). The enemy: the closest blob of the
--ground within LINE_SIGHT of the builder, else the closest start of an enemy team, else the front (TacticTM:FrontPoint).
--A blob of the ground that comes toward the line (arriving) or is within the reach of a contact of its units: the line
--FIGHTs to it, one order for the fight; QUIET_FRAMES without a contact, the fight is over and the units go back to
--their places at once. It does not chase what goes away, nor look for anything. Once the squad takes a mission (an attack when it has its size, a
--defense) its units leave the lines and go whole, as before. The black box has a line escort when a unit takes or
--changes its builder, and a line linefight at the end of every fight of a line

--TEMPORARY: the numbers of the lines
local LINE_AHEAD = 100 --@tune 0 400 elmos beyond the longest range of its units at which a line stands from its builder
local LINE_SPACING = 60 --@tune 40 120 elmos between two units of a line
local LINE_SIGHT = 2500 --@tune 1500 4000 elmos from the builder within which a blob of the ground gives the enemy side
local LINE_MOVE = 150 --@tune 50 350 elmos a place moves, or a unit is away from it, before its MOVE is given again

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local mathSqrt = math.sqrt
local mathMax = math.max
local mathMin = math.min

function MilitaryTM:initEscort()
	--unit ID of a builder in expansion (or of the building of the fallback) -> its units of escort, this turn
	self.ESCORTED = {} ---@type table<integer, integer?>
	self.ESCORT_IDS = {} ---@type integer[] the builders in expansion, in the order of BuildersTM.LIST
	self.escortBuilders = 0 ---@type integer how many in ESCORT_IDS
	self.lineBuilding = nil ---@type integer? our building closest to the enemy, for the units that reach no builder
	self.LINES = {} ---@type table<integer, table?> unit ID of a builder (or building) -> its line
	self.ENEMY_STARTS = nil ---@type number[]? x and z of the starts of the enemy teams, in a row, once known
end

--the builder is expanding, and so escorted: in expansion or static (TacticTM:BuilderRole; the static since order 33),
--or the second builder of the opening
function MilitaryTM:expanding(builder)
	local tactictm = self.ai.tactictm
	local role = tactictm:BuilderRole(builder)
	if builder.home then --fled with its health low (BuildersTM:flee)
		return false
	end
	return role == "expansion" or role == "static" or role == "opening" and tactictm:OpeningSlot(builder) == "builder2"
end

--at the start of the turn: the builders in expansion, the building of the fallback, and how many units escort each. A
--unit of a squad that no longer forms, or with a mission, escorts nobody
function MilitaryTM:lookEscorts()
	local ESCORTED, IDS = self.ESCORTED, self.ESCORT_IDS
	for unitID in pairs(ESCORTED) do
		ESCORTED[unitID] = nil
	end
	local count = 0
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		if builder.ready and self:expanding(builder) then
			count = count + 1
			IDS[count], ESCORTED[builder.id] = builder.id, 0
		end
	end
	self.escortBuilders = count
	self.lineBuilding = self:frontBuilding()
	if self.lineBuilding then
		ESCORTED[self.lineBuilding] = ESCORTED[self.lineBuilding] or 0
	end
	for _, SQUAD in ipairs(self.SQUADS) do
		local free = SQUAD.state ~= "forming" or SQUAD.MISSION or SQUAD.gone
		for _, behaviour in ipairs(SQUAD.MEMBERS) do
			local unitID = behaviour.escort
			if free then
				behaviour.escort, behaviour.lineX = nil, nil
			elseif unitID and ESCORTED[unitID] then
				ESCORTED[unitID] = ESCORTED[unitID] + 1
			end
		end
		SQUAD.escorting = SQUAD.escorting and not free
	end
end

--the enemy for x, z: the closest start of an enemy team, else the front; nil, nil if none
function MilitaryTM:enemySide(x, z)
	local STARTS = self.ENEMY_STARTS
	if not STARTS then
		STARTS = {}
		for teamId in pairs(self.ai.enemyam.ENEMY_TEAMS) do
			local startX, _, startZ = spGetTeamStartPosition(teamId)
			if startX and startX >= 0 then
				STARTS[#STARTS + 1], STARTS[#STARTS + 2] = startX, startZ
			end
		end
		self.ENEMY_STARTS = #STARTS > 0 and STARTS or nil
	end
	local bestX, bestZ, closest = nil, nil, math.huge ---@type number?, number?, number
	for n = 1, STARTS and #STARTS or 0, 2 do
		local distance = Toolbox.DistanceSquared(x, z, STARTS[n], STARTS[n + 1])
		if distance < closest then
			bestX, bestZ, closest = STARTS[n], STARTS[n + 1], distance
		end
	end
	if bestX then
		return bestX, bestZ
	end
	return self.ai.tactictm:FrontPoint()
end

--our building closest to the enemy (enemySide of the base centre): the unit ID, nil if none
function MilitaryTM:frontBuilding()
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local enemyX, enemyZ = nil, nil ---@type number?, number?
	if baseX then
		enemyX, enemyZ = self:enemySide(baseX, baseZ)
	end
	if not enemyX then
		return nil
	end
	local best, closest = nil, math.huge ---@type integer?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "BUILDING")) do
		if CARD.x then
			local distance = Toolbox.DistanceSquared(CARD.x, CARD.z, enemyX, enemyZ)
			if distance < closest then
				best, closest = CARD.id, distance
			end
		end
	end
	return best
end

--the builder of a squad that forms (order 34: the escort stays together): its own (SQUAD.escortId) while it is escorted
--(lookEscorts) and on our side, else of the builders in expansion on our side (OurSide, order 35) that the unit at x, z
--reaches, the one farthest from the base centre; else the building of the fallback if it reaches it; nil if none
function MilitaryTM:squadEscort(SQUAD, behaviour, x, z)
	local ESCORTED, IDS, mapgm = self.ESCORTED, self.ESCORT_IDS, self.ai.mapgm
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local current = SQUAD.escortId
	if current and ESCORTED[current] and current ~= self.lineBuilding and baseX then
		local builderX, _, builderZ = spGetUnitPosition(current)
		if builderX and self:OurSide(builderX, builderZ, baseX, baseZ) then
			return current
		end
	end
	local best, farthest = nil, -1 ---@type integer?, number
	for n = 1, baseX and self.escortBuilders or 0 do
		local builderX, _, builderZ = spGetUnitPosition(IDS[n])
		local far = builderX and Toolbox.DistanceSquared(builderX, builderZ, baseX, baseZ) or -1
		far = far >= 0 and self:OurSide(builderX, builderZ, baseX, baseZ) and far or -1
		if far > farthest and mapgm:Reachable(behaviour.UNIT.mtype, x, z, builderX, builderZ) then
			best, farthest = IDS[n], far
		end
	end
	local building = self.lineBuilding
	if not best and building then
		local buildingX, _, buildingZ = spGetUnitPosition(building)
		if buildingX and mapgm:Reachable(behaviour.UNIT.mtype, x, z, buildingX, buildingZ) then
			best = building
		end
	end
	SQUAD.escortId = best
	return best
end

--the unit goes to the builder of its squad (squadEscort), or the building of the fallback; true if it has one
function MilitaryTM:lineUnit(behaviour, SQUAD)
	local x, z = behaviour:Position()
	if not x or behaviour.wounded then
		return false
	end
	local best = self:squadEscort(SQUAD, behaviour, x, z)
	if best and best ~= behaviour.escort then
		self:escortTo(behaviour, behaviour.escort, best)
	elseif not best then
		behaviour.escort, behaviour.lineX = nil, nil
	end
	return behaviour.escort ~= nil
end

--a squad that forms, with no mission: every unit with a builder (lineUnit); their places and fights are at the end of
--the turn (turnLines). True if a unit of the squad is in a line: the squad does not go to its rally point
function MilitaryTM:escortSquad(SQUAD)
	if (self.escortBuilders == 0 and not self.lineBuilding) or SQUAD.mtype == "air" then
		SQUAD.escorting = false
		return false
	end
	local any = false
	for _, behaviour in ipairs(SQUAD.MEMBERS) do
		any = self:lineUnit(behaviour, SQUAD) or any
	end
	SQUAD.escorting = any
	return any
end

function MilitaryTM:escortTo(behaviour, from, to) --the unit leaves the builder from (if any) for to
	local ESCORTED = self.ESCORTED
	if from and ESCORTED[from] then
		ESCORTED[from] = ESCORTED[from] - 1
	end
	ESCORTED[to] = (ESCORTED[to] or 0) + 1
	behaviour.escort, behaviour.lineX = to, nil
	if DebugGM.BLACKBOX then
		local text = string.format("unit=%d builder=%d count=%d", behaviour.id, to, ESCORTED[to])
		DebugGM.BB(spGetGameFrame(), self.teamId, "escort", text)
	end
end

-- the lines: places and fights, at the end of the turn

local function newLine(anchor)
	return {
		anchor = anchor,
		MEMBERS = {}, --the MilitaryB in it, this turn
		IDS = {}, --their unit IDs, for the orders
		count = 0,
		turn = -1, --the turn of SquadsTM it was looked at last
		x = 0, --the middle of its units
		z = 0,
		reach = 0, --the reach of a contact of its units (MilitaryTM:contactReach)
		fighting = false, --it FIGHTs to a blob since fightFrame
		blob = 0,
		blobMetal = 0,
		fightFrame = 0,
		contactFrame = 0,
		units = 0, --at the start of the fight
		fallen = 0, --its units dead in the fight
		killed = 0, --metal, the black box only
		lost = 0, --metal
	}
end

--the lines of the units of the squads that form with no mission: their units, their places, their fights; a line with
--no unit left ends its fight and goes
function MilitaryTM:turnLines(frame)
	local LINES, turn = self.LINES, self.squadstm.turn
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.state == "forming" and not SQUAD.MISSION and not SQUAD.gone and SQUAD.escorting then
			for _, behaviour in ipairs(SQUAD.MEMBERS) do
				local anchor = behaviour.escort
				if anchor and not behaviour.wounded then
					local LINE = LINES[anchor]
					if not LINE then
						LINE = newLine(anchor)
						LINES[anchor] = LINE
					end
					if LINE.turn ~= turn then
						LINE.turn, LINE.count = turn, 0
					end
					LINE.count = LINE.count + 1
					LINE.MEMBERS[LINE.count] = behaviour
					LINE.IDS[LINE.count] = behaviour.id
				end
			end
		end
	end
	for anchor, LINE in pairs(LINES) do
		if LINE.turn ~= turn then
			LINE.count = 0
		end
		Toolbox.ClearTail(LINE.MEMBERS, LINE.count)
		Toolbox.ClearTail(LINE.IDS, LINE.count)
		if LINE.count == 0 then
			if LINE.fighting then
				self:endLineFight(LINE, LINE.fallen >= LINE.units and "dead" or "over", frame)
			end
			LINES[anchor] = nil
		else
			self:turnLine(LINE, frame)
		end
	end
end

--the middle of the units of the line and the reach of their contact; false if none is there
function MilitaryTM:lineCentre(LINE)
	local sumX, sumZ, placed, reach = 0, 0, 0, 0
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local x, z = behaviour:Position()
		if x then
			sumX, sumZ, placed = sumX + x, sumZ + z, placed + 1
		end
		local UNIT = behaviour.UNIT
		reach = mathMax(reach, UNIT.maxRange or 0, UNIT.sightDistance or 0)
	end
	if placed == 0 then
		return false
	end
	LINE.x, LINE.z, LINE.reach = sumX / placed, sumZ / placed, reach
	return true
end

--a blob of the ground in contact with the line (within the reach of its units, its radius too) or that comes toward it
--(arriving): the closest, nil if none
function MilitaryTM:lineEnemy(LINE)
	local x, z, reach = LINE.x, LINE.z, LINE.reach
	local BEST, closest = nil, math.huge ---@type table?, number
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		if self:inFight(BLOB, x, z, reach) or self:arriving(BLOB, x, z, reach) then
			local distance = Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
			if distance < closest then
				BEST, closest = BLOB, distance
			end
		end
	end
	return BEST
end

--the line fights (one FIGHT to its blob, not given again: a blob that goes away is not chased; it ends after
--QUIET_FRAMES without contact, and its units go back to their places at once), or starts to fight a blob in contact or
--that comes, or keeps its places
function MilitaryTM:turnLine(LINE, frame)
	if not self:lineCentre(LINE) then
		return
	end
	local BLOB = self:lineEnemy(LINE)
	if LINE.fighting then
		if BLOB then
			LINE.contactFrame = frame
		end
		if frame - LINE.contactFrame >= MilitaryTM.QUIET_FRAMES then
			self:endLineFight(LINE, self.ai.blobsam:BlobByID(LINE.blob) and "over" or "gone", frame)
			self:linePlaces(LINE, frame)
		end
		return
	end
	if BLOB then
		LINE.fighting, LINE.blob, LINE.blobMetal, LINE.fightFrame = true, BLOB.id, BLOB.metal, frame
		LINE.contactFrame, LINE.units, LINE.killed, LINE.lost, LINE.fallen = frame, LINE.count, 0, 0, 0
		self:lineFight(LINE, BLOB)
		return
	end
	self:linePlaces(LINE, frame)
end

function MilitaryTM:lineFight(LINE, BLOB) --one FIGHT to the blob for all the units of the line
	local slowest = math.huge
	for n = 1, LINE.count do
		slowest = mathMin(slowest, LINE.MEMBERS[n].UNIT.speed or 0)
	end
	local length = mathSqrt(Toolbox.DistanceSquared(LINE.x, LINE.z, BLOB.POS.x, BLOB.POS.z))
	local timeout = self.squadstm:Timeout(slowest < math.huge and slowest or 0, length)
	self.squadstm:IdsOrder(LINE.IDS, CMD.FIGHT, BLOB.POS.x, BLOB.POS.z, timeout)
	for n = 1, LINE.count do --back to its place after the fight
		LINE.MEMBERS[n].lineX = nil
	end
end

--the side of the enemy from x, z: the closest blob of the ground within LINE_SIGHT, else enemySide; nil if none
function MilitaryTM:lineEnemySide(x, z)
	local bestX, bestZ, closest = nil, nil, LINE_SIGHT * LINE_SIGHT ---@type number?, number?, number
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local distance = Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
		if distance <= closest then
			bestX, bestZ, closest = BLOB.POS.x, BLOB.POS.z, distance
		end
	end
	if bestX then
		return bestX, bestZ
	end
	return self:enemySide(x, z)
end

--every unit of the line to its place: in front of the builder toward the enemy at LINE_AHEAD beyond the longest range
--of the line, across, a unit every LINE_SPACING. A MOVE only to a unit whose place moved more than LINE_MOVE since its
--last one, or that is farther than LINE_MOVE from it once that order is over
function MilitaryTM:linePlaces(LINE, frame)
	local anchorX, _, anchorZ = spGetUnitPosition(LINE.anchor)
	if not anchorX then
		return
	end
	local enemyX, enemyZ = self:lineEnemySide(anchorX, anchorZ)
	if not enemyX then
		return
	end
	local dx, dz = enemyX - anchorX, enemyZ - anchorZ
	local length = mathSqrt(dx * dx + dz * dz)
	if length <= 0 then
		return
	end
	dx, dz = dx / length, dz / length
	local range = 0
	for n = 1, LINE.count do
		range = mathMax(range, LINE.MEMBERS[n].UNIT.maxRange or 0)
	end
	local ahead = mathMin(range + LINE_AHEAD, length)
	local centreX, centreZ = anchorX + dx * ahead, anchorZ + dz * ahead
	local far, maxX, maxZ = LINE_MOVE * LINE_MOVE, Game.mapSizeX - 8, Game.mapSizeZ - 8
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local side = (n - (LINE.count + 1) / 2) * LINE_SPACING
		local x = mathMin(maxX, mathMax(8, centreX - dz * side))
		local z = mathMin(maxZ, mathMax(8, centreZ + dx * side))
		local unitX, unitZ = behaviour:Position()
		local moved = not behaviour.lineX or Toolbox.DistanceSquared(x, z, behaviour.lineX, behaviour.lineZ) > far
		local away = unitX
			and frame >= (behaviour.lineTimeout or 0)
			and Toolbox.DistanceSquared(unitX, unitZ, x, z) > far
		if unitX and (moved or away) then
			local timeout = self.squadstm:unitTimeout(behaviour, unitX, unitZ, x, z)
			behaviour.lineX, behaviour.lineZ, behaviour.lineTimeout = x, z, timeout
			behaviour:Order(CMD.MOVE, x, z, timeout)
		end
	end
end

--a unit of ours hit: the line it is in has a contact
function MilitaryTM:LineHit(behaviour, frame)
	local LINE = behaviour.escort and self.LINES[behaviour.escort]
	if LINE and LINE.fighting then
		LINE.contactFrame = frame
	end
end

--a unit of a line dies: its metal is lost to the fight of its line
function MilitaryTM:LineDead(behaviour)
	local LINE = behaviour.escort and self.LINES[behaviour.escort]
	if LINE and LINE.fighting then
		LINE.lost, LINE.fallen = LINE.lost + behaviour.UNIT.metalCost, LINE.fallen + 1
	end
end

--an enemy died at x, z (the black box only): its metal killed by the lines in a fight that have it in their reach
function MilitaryTM:LineKill(UNIT, x, z)
	for _, LINE in pairs(self.LINES) do
		if LINE.fighting and Toolbox.DistanceSquared(x, z, LINE.x, LINE.z) <= LINE.reach * LINE.reach then
			LINE.killed = LINE.killed + UNIT.metalCost
		end
	end
end

--the fight of the line is over (how: over, its blob still there; gone, its blob is not; dead, no unit left): its line
--linefight in the black box
function MilitaryTM:endLineFight(LINE, how, frame)
	LINE.fighting = false
	if not DebugGM.BLACKBOX then
		return
	end
	local text = string.format(
		"builder=%d units=%d metal=%d frames=%d killed=%d lost=%d how=%s",
		LINE.anchor,
		LINE.units,
		LINE.blobMetal,
		frame - LINE.fightFrame,
		LINE.killed,
		LINE.lost,
		how
	)
	DebugGM.BB(frame, self.teamId, "linefight", text)
end
