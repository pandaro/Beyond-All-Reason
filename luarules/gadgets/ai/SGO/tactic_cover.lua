--the place of a push under a known enemy tower (order 144, pandaro), methods of TacticTM: what the army that has arrived does
--about it, at every turn, before its victory (pushStart). Pandaro: "does it go at once to take it? does it depend on the
--estimate? if so fine, if not no"; "it places itself out of the range of the tower + 10%, and stays there if it cannot kill it".
--The tower (coverTower): known, finished, that covers the point of the target: one in its cell first, else the closest. Not a
--gun that covers our base too, as in pushPoint: no place is out of its range. Nor with an enemy commander for target.
--  in the cell of the target: the army is on it already, as on every target, till it loses there (targetLost);
--  in another cell, that the army would start for (targetWins): it goes there at once and whole, from where it is, no gather
--  (pushSwitch, why tower). The place stays under it in the stack of the targets: the army comes back to it. A cell out of
--  the race, behind the line or with a centre where nobody walks, counts too: the target is then the tower itself (raceCell);
--  else it stands (stands): all together, by MOVE, at the first point from the target toward our base, a cell at a time, where
--  all its rows are out of the true range of every known tower and TOWER_MARGIN (standPoint). No place of a fight is under a
--  tower either (MayGo), and nobody is held under their fire (MilitaryTM:underTowers).
--It stands till, asked again at every turn, the army would start for the cell of the tower: it goes. No tower covers the place
--any more: it goes back to it, to win it as every place. The line that needs it (lineCalls: hold), leave, t2 and dead end the
--push as at every other time of it; the target lost (exit) does not: it does not come back to the line (pandaro)

local FRONT_KEY = Toolbox.FRONT_KEY
local MOST = 99 --an estimate, at most: huge with no enemy known

function TacticTM:initCover()
	self.stands = false ---@type boolean the army stands out of the fire of the towers that cover its target, till its phase ends (newPhase)
	self.TOWERS = {} ---@type table[] the enemy towers that count here (lookTowers), used again
	self.TOWER_CELL = {} ---@type integer[] the cell of the one that covers, for raceCells
	self.STAND = {} ---@type table what lineCalls finds while the army stands
	--the black box alone: the choice that goes (coverLook); who has hit the army in this push, by unit ID (CoverHit)
	self.COVER = nil ---@type table?
	self.HIT_US = {} ---@type table<integer, boolean?>
end

local function covers(TOWER, x, z, spread) --x, z is within its true range and TOWER_MARGIN, and spread more
	local reach = TOWER.UNIT.RANGE.G * EnemyAM.TOWER_MARGIN + spread
	return Toolbox.DistanceSquared(x, z, TOWER.POS.x, TOWER.POS.z) <= reach * reach
end

function TacticTM:lookTowers()
	self.ai.enemyam:TowersBut(self.TOWERS, self.ai.alliesam:Base(self.teamId))
end

--no tower of the last lookTowers covers x, z, nor what is within spread of it. The point itself, not its cell (TowersAt)
function TacticTM:outOfTowers(x, z, spread)
	for _, TOWER in ipairs(self.TOWERS) do
		if covers(TOWER, x, z, spread) then
			return false
		end
	end
	return true
end

function TacticTM:coverTower(T) --the tower that covers the target T of the army that has arrived (see the top); nil if none
	local enemyam = self.ai.enemyam
	if self.phase ~= "arrive" or T.com or enemyam:TowersAt(T.x, T.z) <= 0 then
		return nil
	end
	self:lookTowers()
	local best, inside, least = nil, false, math.huge ---@type table?, boolean, number
	for _, TOWER in ipairs(self.TOWERS) do
		local here = TOWER.INDEX == T.i
		local distance = Toolbox.DistanceSquared(T.x, T.z, TOWER.POS.x, TOWER.POS.z)
		local closer = here and not inside or here == inside and distance < least
		if closer and covers(TOWER, T.centreX, T.centreZ, 0) and not enemyam:UnderWay(TOWER.id) then
			best, inside, least = TOWER, here, distance
		end
	end
	return best
end

function TacticTM:standPoint(T) --where the army stands (see the top); the middle of our base at most
	local LINE, size = self.ai.militarytm.LINES[FRONT_KEY], self.ai.gridgm.gridSize
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if not baseX then
		return T.goX, T.goZ
	end
	self:lookTowers()
	local spread, _ = 0, nil
	if LINE then
		_, spread = MilitaryTM.RowShape(LINE, LINE.count)
	end
	local length = Toolbox.Distance(T.x, T.z, baseX, baseZ)
	for step = 1, math.floor(length / size) do
		local part = step * size / length
		local x, z = T.x + (baseX - T.x) * part, T.z + (baseZ - T.z) * part
		if self:outOfTowers(x, z, spread) then
			return x, z
		end
	end
	return baseX, baseZ
end

function TacticTM:coverTurn(LINE, frame) --the turn of the army LINE in a push (see the top)
	local T = self.PUSH ---@type table
	self:coverTaken(frame)
	local TOWER = self:coverTower(T)
	if not TOWER then
		if self.stands then
			self:coverGoes(LINE, frame)
		end
		return
	end
	local here, best, wins = TOWER.INDEX == T.i, T, false ---@type boolean, table?, boolean
	local starts = self.stands or not here
	if starts then
		self:lookKnown()
		if not here then
			self.TOWER_CELL[1] = TOWER.INDEX
			self:raceCells(self.TOWER_CELL)
			best = self:raceAt(TOWER.INDEX)
			if not best then
				self:raceCells(self.TOWER_CELL, TOWER.POS)
				best = self:raceAt(TOWER.INDEX)
			end
		end
		wins = best ~= nil and self:targetWins(LINE, best, true)
	else
		wins = not self:targetLost(LINE, T)
	end
	if DebugGM.BLACKBOX then
		local READ = self.READS.target
		local bar = best and (starts and 2 or 1) * READ.holdRatio * READ.risk or -1
		self:coverLook(TOWER, wins and "take" or "stand", best and best.targetRatio or -1, bar, LINE, frame)
	end
	if not wins then
		self:coverStands(LINE, frame)
	elseif not here then
		self:newPhase("advance", LINE, frame)
		self:pushSwitch(LINE, best, frame, "tower")
		self.STACK[#self.STACK].left = frame
		self:stackAdd(T, T.kind)
		self:marchStart()
	elseif self.stands then
		self:coverGoes(LINE, frame)
	end
end

function TacticTM:coverStands(LINE, frame)
	if not self.stands then
		self.stands, self.STAND.alone, self.STAND.avoided = true, nil, false
		self.ai.militarytm:NewPost(LINE, frame, self:pushPoint(self.PUSH))
	end
	local hold, READ = false, nil ---@type boolean, table?
	if not self.fight then
		hold, READ = self:lineCalls(LINE, self.STAND)
	end
	if hold then
		self:pushEnd(LINE, "hold", frame, READ.edge)
	end
end

function TacticTM:coverGoes(LINE, frame) --the army that stands goes to its target
	self:newPhase("advance", LINE, frame)
	self.ai.militarytm:NewPost(LINE, frame, self:pushPoint(self.PUSH))
	self:marchStart()
end

function TacticTM:coverOver(event, frame) --the push is over (pushEnd)
	self:coverEnds(event, frame)
	for id in pairs(self.HIT_US) do
		self.HIT_US[id] = nil
	end
end

-- the black box alone

--the choice of this turn: another one, or another tower to take, ends the one that goes. While the army stands: the time with its
--median point out of the fire, and if a builder would have been called, the place won but for the tower
function TacticTM:coverLook(TOWER, choice, estimate, bar, LINE, frame)
	local COVER, T = self.COVER, self.PUSH ---@type table?, table
	if COVER and (COVER.choice ~= choice or choice == "take" and COVER.TOWER.INDEX ~= TOWER.INDEX) then
		self:coverEnds(choice, frame)
		COVER = nil
	end
	local new = not COVER
	COVER = COVER or { choice = choice, i = T.i, x = T.x, z = T.z, frame = frame, lookFrame = frame }
	COVER.TOWER, COVER.estimate, COVER.bar = TOWER, math.min(estimate, MOST), bar
	if new then
		COVER.stood, COVER.hurt, COVER.byTower, COVER.lost = 0, 0, 0, 0
		COVER.hits, COVER.towerHits, COVER.builders = 0, 0, 0
		self.COVER = COVER
		self:coverLine("start", frame, string.format(" units=%d metal=%d", LINE.count, LINE.force))
	elseif choice == "stand" then
		local x, z = MilitaryTM.MedianOf(LINE)
		COVER.stood = COVER.stood + (self:outOfTowers(x, z, 0) and frame - COVER.lookFrame or 0)
		local quiet = not self.fight and LINE.PHASE.hurt + LINE.PHASE.dealt == self.blows
		if COVER.builders == 0 and quiet and not self:foesIn(T.i) then
			COVER.builders = self.ai.builderstm:VictoryBuilder(T.x, T.z) and 1 or 0
		end
	end
	COVER.lookFrame = frame
end

function TacticTM:coverTaken(frame) --the tower that the army went to take is gone
	local COVER = self.COVER
	if COVER and COVER.choice == "take" and not self.ai.enemyam.STATICS[COVER.TOWER.id] then
		self:coverEnds("taken", frame)
	end
end

--a unit of the army is hit, metal of it, by the unit attackerID (nil: not known); placed: it was at its place (MilitaryTM)
function TacticTM:CoverHit(attackerID, metal, placed)
	local COVER = self.COVER
	if attackerID then
		self.HIT_US[attackerID] = true
	end
	if not COVER then
		return
	end
	local tower = attackerID == COVER.TOWER.id
	COVER.hurt, COVER.byTower = COVER.hurt + metal, COVER.byTower + (tower and metal or 0)
	if placed and self.stands then
		COVER.hits, COVER.towerHits = COVER.hits + 1, COVER.towerHits + (tower and 1 or 0)
	end
end

function TacticTM:CoverLost(metal) --a unit of the army died
	if self.COVER then
		self.COVER.lost = self.COVER.lost + metal
	end
end

function TacticTM:coverEnds(why, frame)
	local COVER = self.COVER
	if COVER then
		local text = " why=%s seconds=%d stood=%d hurt=%d bytower=%d lost=%d hits=%d towerhits=%d builders=%d"
		text = string.format(
			text,
			why,
			(frame - COVER.frame) / Toolbox.SECOND,
			COVER.stood / Toolbox.SECOND,
			COVER.hurt,
			COVER.byTower,
			COVER.lost,
			COVER.hits,
			COVER.towerHits,
			COVER.builders
		)
		self:coverLine("end", frame, text)
		self.COVER = nil
	end
end

--"[SGO bb] <frame> <team> covered event=start choice=stand cell=812 x=3000 z=2500 tower=1234 def=corpun towercell=845 range=1245
--far=900 hit=yes estimate=0.80 bar=1.40 units=12 metal=2400": the army has arrived at the cell, that the tower covers: its true
--range, how far it is from the point, if it has hit the army in this push; the estimate where the tower is and the bar that
--it has to pass (-1 both: nobody walks to the tower); take or stand.
--event=end, the same of then, with " why=leave seconds=90 stood=70 hurt=900 bytower=700 lost=400 hits=3 towerhits=0
--builders=1": taken, the tower is gone; won, the place is; take, stand: the other choice, or another tower to take, has its
--own start; else the event of the end of the push (leave, hold, dead, t2, exit...). The seconds in all, and the ones out of the
--fire of the towers; the damage taken in metal, in all and by that tower; the metal of the dead; the hits on a unit that was at
--its place out of the fire, all and by that tower; 1 if a builder would have been called
function TacticTM:coverLine(event, frame, extra)
	local COVER = self.COVER ---@type table
	local TOWER = COVER.TOWER
	local text =
		"event=%s choice=%s cell=%d x=%d z=%d tower=%d def=%s towercell=%d range=%d far=%d hit=%s estimate=%.2f bar=%.2f"
	text = string.format(
		text,
		event,
		COVER.choice,
		COVER.i,
		COVER.x,
		COVER.z,
		TOWER.id,
		TOWER.UNIT.name,
		TOWER.INDEX,
		TOWER.UNIT.RANGE.G,
		Toolbox.Distance(COVER.x, COVER.z, TOWER.POS.x, TOWER.POS.z),
		self.HIT_US[TOWER.id] and "yes" or "no",
		COVER.estimate,
		COVER.bar
	)
	DebugGM.BB(frame, self.teamId, "covered", text .. extra)
end
