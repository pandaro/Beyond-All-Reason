--the victory of the army (orders 104, 5, and 111, 2, pandaro: the army takes the place, the builder comes after and holds it with a
--tower), methods of TacticTM, in the turn of the army (pushStart). An army arrived has won its target with no fight there
--(fight: tactic_push.lua), no damage taken nor given since its last turn, and nothing of the enemy known in the
--cell, but a plane (seen, or remembered and not found gone: IsFoe); a target that is an enemy commander is not won while he
--lives (tactic_commander.lua), nor one whose point a known enemy tower covers, finished (order 144, pandaro: on trial,
--covered). Then, whatever the target:
--  the front passes there: its point is a point of our line, not of the allies' (SignalsAM:PushAt), till the push ends;
--  who waits (JOIN_KEY) stays on the line without it (HomeLine);
--  a builder comes (BuildersTM:victoryTurn, that reads WON);
--  the army that wins there large goes on, at once and whole, to the next target (order 140, pandaro: onwardLook), else it
--  waits there for the tower.
--A tower known later that covers it, at any time: the place is won no more (victoryLost), its point leaves the line and its
--builder goes there no more; the tower gone, it is won as every place.
--The victory is over, in this order, the first three before the look at the next target:
--  done       any tower of the alliance finished covers the point of the target: the army is of the line, that passes there;
--  hold       the line without the place won (HomeLine) is in a fight in another cell (theirs > 0 and edge <= 2 * holdRatio at
--             readHome, exchange 1: the army did not fight there), and who is on it would not win it alone (lineAlone, order
--             118): the army goes back to defend, the place is left. The enemy on the way to the place won does not count;
--  nobuilder  nobody may come: no builder of level 1 but the eco, no commander free (BuildersTM:VictoryBuilder);
--             one with a building begun may come later: the army waits for it
--  fight      again a fight there: the army fights, and goes back if it loses, as in every push (armyFight, pushKeep).
--             The push goes on: with no fight any more it has won again. The point of the front and the builder stay
--  onward     the army goes on (victoryOnward).
--The first three end the push. t2, leave, exit and dead too, as at every other time of it.
--Onward: the count of a start (targetWins, with the guess) made at the place won is over its bar, and there is another target:
--the one under it in the stack, if the army would start for it (order 141, pandaro: tactic_stack.lua), with none there the vote (pushVote). With no memory of the pushes yet, or nothing guessed there, nothing is known: it waits. The change is
--the one of the march (pushSwitch): from where it is, no gather, no step back. The push goes on, so the place won stays one:
--its point is of the line till the next place is won, and its builder comes and does its jobs; dead or
--fled, no other is called, for the army is not there. A push that ends then leaves it that place, its tower made or not (order 141,
--pandaro). The next place won takes its place in WON, and the builder, but for what it has
--begun. No place won by a push is voted again before its end (WON_CELLS, isHeld): with no tower yet the army would go back
--and forth

local FRONT_KEY, JOIN_KEY = Toolbox.FRONT_KEY, Toolbox.JOIN_KEY

function TacticTM:initVictory()
	--the place won: i its cell, x, z the point of the target, SPOTS and GEOS of its cell; waits: the army waits for the tower;
	--held: its push is not over; alone: the ratio of who is on the line, at the last turn with the line attacked, avoided:
	--it kept the army from going back (lineAlone); lineX, lineZ: where alone was read; onward: the army went on without the
	--tower; proof: the last count there, for the black box (onwardProof).
	--nil once the push ended with the army there and no tower. A new table for every place: BuildersTM keeps it
	self.WON = nil ---@type table?
	self.WON_CELLS = {} ---@type table<integer, boolean?> the cells of the places won by this push
	self.blows = nil ---@type number? the damage taken and given since the arrival, at the last turn; nil before the first
end

function TacticTM:foesIn(i) --something of the enemy is known in the cell i (IsFoe)
	local enemyam = self.ai.enemyam
	for _, BUILDING in pairs(enemyam.STATICS) do
		if BUILDING.INDEX == i then
			return true
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST) do
		if ENEMY.INDEX == i and TacticTM.IsFoe(ENEMY.UNIT) then
			return true
		end
	end
	for _, GONE in pairs(enemyam.MEMORY) do
		if GONE.INDEX == i and not GONE.out and TacticTM.IsFoe(GONE.UNIT) then
			return true
		end
	end
	for _, GONE in pairs(enemyam.COMMANDERS_GONE) do
		if not GONE.out and self.ai.gridgm:RawPosToIndex(GONE.x, GONE.z) == i then
			return true
		end
	end
	return false
end

--a known enemy tower fires at the cell of x, z (EnemyAM:TowersAt): not the ones under way in our sight (YardFire), nor with
--only guns that cover our base too (as pushPoint: no place is out of the range of those)
function TacticTM:covered(x, z)
	local enemyam = self.ai.enemyam
	local fire = enemyam:TowersAt(x, z)
	if fire <= 0 or not enemyam:TowerOver(x, z, self.ai.alliesam:Base(self.teamId)) then
		return false
	end
	local FIRE = enemyam:YardFire()
	return fire - (FIRE and FIRE:Get(self.ai.gridgm:RawPosToIndex(x, z)) or 0) >= Toolbox.MIN_THREAT
end

--at every turn, whatever the army does: the place won is so no more under a known enemy tower (see the top)
function TacticTM:victoryLost(frame)
	local WON = self.WON
	if not WON or not self:covered(WON.x, WON.z) then
		return
	end
	if WON.waits then
		self:victoryLine("end", frame, "covered")
	else
		self:victoryLine("covered", frame, WON.onward and "onward" or "fight")
	end
	if WON.held then
		self.ai.signalsam:PushAt(self.teamId, nil, nil)
	end
	WON.waits, WON.held = false, false
	self.WON, self.WON_CELLS[WON.i] = nil, nil
end

--the turn of the army LINE that has arrived (see the top)
function TacticTM:victoryTurn(LINE, frame)
	local T, WON = self.PUSH, self.WON ---@type table, table?
	local blows = LINE.PHASE.hurt + LINE.PHASE.dealt
	local quiet = blows == self.blows
	self.blows = blows
	local waits = WON ~= nil and WON.waits and WON.i == T.i
	if self.fight then
		if WON and waits then
			WON.waits = false
			self:victoryLine("end", frame, "fight")
		end
		return
	elseif not waits and (not quiet or T.com or self:foesIn(T.i) or self:covered(T.x, T.z)) then
		return
	elseif not waits then
		WON = self:victoryStarts(T, frame)
	end
	---@cast WON table
	local onward = self:onwardLook(LINE, WON)
	if not waits then
		self:victoryLine("won", frame, T.kind, DebugGM.BLACKBOX and self:aloneText(T.i) or nil)
	end
	local _, any = self.ai.builderstm:VictoryBuilder(WON.x, WON.z)
	local hold, READ = self:lineCalls(LINE, WON)
	local why = (self.ai.alliesam:HoldsPlace(WON.x, WON.z) and "done") or (hold and "hold") or (not any and "nobuilder")
	if why then
		self:pushEnd(LINE, why, frame, READ and READ.edge or 0)
	elseif onward then
		local best, wins = self:stackUnder(LINE, frame)
		local under = best ~= nil
		if not under then
			local _
			_, best = self:pushVote(LINE)
			wins = best ~= nil
		end
		if wins then
			self:victoryOnward(LINE, best, frame, under)
		end
	end
end

--the line without the place won calls the army back (hold: see the top), and the count there; alone, avoided, lineX and lineZ
--in WHERE: WON, or STAND of an army that stands (tactic_cover.lua)
function TacticTM:lineCalls(LINE, WHERE)
	local READ = self:readHome(LINE)
	local attacked = READ and READ.theirs > 0 and self.ai.gridgm:RawPosToIndex(READ.x, READ.z) ~= self.PUSH.i
	local alone = attacked and self:lineAlone(READ, WHERE)
	local held = attacked and READ.edge <= 2 * READ.holdRatio
	WHERE.avoided = WHERE.avoided or held and alone
	return held and not alone, READ
end

--the army would start a push for the place where it is, that it has won (see the top)
function TacticTM:onwardLook(LINE, WON)
	local T = self.PUSH ---@type table
	self:lookKnown()
	local wins = self:targetWins(LINE, T, true)
	if DebugGM.BLACKBOX then
		WON.proof = self:onwardProof(T)
	end
	return wins and self.memory ~= nil and T.guess > 0
end

--" ours=1200 guess=900 trust=1.00 bar=1.40 memory=0.450 known=2000": the count of onwardLook: over the bar, ours over the
--guess, times the trust; the memory and the army known (memoryText)
function TacticTM:onwardProof(T)
	local READ = self.READS.target
	local text = " ours=%d guess=%d trust=%.2f bar=%.2f %s"
	return string.format(text, READ.ours, T.guess, T.trust, 2 * READ.holdRatio, self:memoryText())
end

--the army goes on to best, the one under in the stack or the one of the vote, without the tower: what it found there is learnt
--(pushLearns), and it finds again from zero
function TacticTM:victoryOnward(LINE, best, frame, under)
	local WON = self.WON ---@type table
	WON.waits, WON.onward = false, true
	self:victoryLine("end", frame, "onward", " to=" .. best.i)
	self:pushLearns()
	self:newPhase("advance", LINE, frame)
	self:stackOut(#self.STACK, "won", frame)
	if under then
		self:stackNext(LINE, best, frame)
	else
		self:pushSwitch(LINE, best, frame, "onward")
		self:stackBase(LINE, "vote", frame)
	end
	self.FOUND.most = 0
	self:marchStart()
end

--who is on the line now (JOIN_KEY) wins alone where READ was taken, with what fires there of ours: its ratio in WON.alone,
--the place in lineX, lineZ
function TacticTM:lineAlone(READ, WON)
	local WAITING = self.ai.militarytm.LINES[JOIN_KEY]
	local force = WAITING and MilitaryTM.LineMetal(WAITING) or 0
	WON.lineX, WON.lineZ = READ.x, READ.z
	WON.alone = self.ai.controlam:LocalRatio(READ.x, READ.z, self.teamId, force)
	return WON.alone > 2 * READ.holdRatio
end

function TacticTM:victoryStarts(T, frame) --the army has won T: WON, and the point of the front
	local WON = self.WON
	if not WON or not WON.held or WON.i ~= T.i then
		WON = { i = T.i, x = T.x, z = T.z, SPOTS = { unpack(T.SPOTS) }, GEOS = { unpack(T.GEOS) }, held = true }
		self.WON = WON
	end
	WON.waits, WON.frame, WON.alone, WON.avoided = true, frame, nil, false
	self.WON_CELLS[T.i] = true
	self.ai.signalsam:PushAt(self.teamId, T.x, T.z)
	self:coverEnds("won", frame)
	return WON
end

--the push ends (pushEnd), why its event: the place won stays one with its tower (done), or if the army had gone on, its
--tower made or not (order 141, pandaro), for what is left to its builder
function TacticTM:victoryEnds(why, frame)
	local WON = self.WON
	if not WON or not WON.held then
		return
	elseif WON.waits then
		self:victoryLine("end", frame, why)
	end
	local stays = why == "done" or WON.onward and not WON.waits
	WON.waits, WON.held = false, false
	for i in pairs(self.WON_CELLS) do
		self.WON_CELLS[i] = nil
	end
	self.WON = stays and WON or nil
end

--if the units that wait on the line (JOIN_KEY) would have a target by themselves, but the cell won (order 111, 4, pandaro):
--the vote and the look of pushVote with them alone. Only for the black box: it leaves what a choice reads as it was. The
--cell, nil if none
function TacticTM:aloneTarget(won)
	local LINE = self.ai.militarytm.LINES[JOIN_KEY]
	if not LINE or LINE.count == 0 then
		return nil
	end
	self:lookKnown()
	local count, VOTED = self:raceCells(), {}
	for n = 1, count do
		VOTED[n] = self.RACE[n]
	end
	if count > 0 then
		self:voteCells(VOTED, count, LINE)
		table.sort(VOTED, TacticTM.ByVote)
	end
	for n = 1, count do
		if VOTED[n].i ~= won and self:mayTake(LINE, VOTED[n], true) then
			return VOTED[n].i
		end
	end
	return nil
end

function TacticTM:aloneText(won) --the end of the line won: " alone=yes alonecell=845", no and 0 with none (aloneTarget)
	local SPEEDS = self.BLOB_SPEED
	self.BLOB_SPEED = {}
	local i = self:aloneTarget(won)
	self.BLOB_SPEED = SPEEDS
	return string.format(" alone=%s alonecell=%d", i and "yes" or "no", i or 0)
end

--"[SGO bb] <frame> <team> victory event=won cell=812 x=3000 z=2500 why=mex frames=0 army=2400 line=600 alone=no alonecell=0":
--the army has won its target, why what it has (KindOf); event=end, why it is over (see the top) and after how many frames.
--A place won no more (victoryLost) is event=end why=covered, or event=covered with that end already written: why=onward, the
--army has gone on, or fight.
--army, line: the metal of the army there and of who waits on the line. Both events end with the last count there
--(onwardProof), event=end why=onward has " to=845", the cell of the next target, before it. With the line attacked while the army was there,
--event=end has " lineratio=1.40 avoided=yes linex=700 linez=500": alone, avoided (no if it ends with hold), lineX and lineZ
--of WON. Its builder: BuildersTM:victoryLine
function TacticTM:victoryLine(event, frame, why, extra)
	local WON, LINES = self.WON, self.ai.militarytm.LINES
	if DebugGM.BLACKBOX and WON then
		local ARMY, WAITING = LINES[FRONT_KEY], LINES[JOIN_KEY]
		if event == "end" and WON.alone then
			local avoided = WON.avoided and why ~= "hold" and "yes" or "no"
			local alone = " lineratio=%.2f avoided=%s linex=%d linez=%d"
			alone = string.format(alone, math.min(WON.alone, 99), avoided, WON.lineX, WON.lineZ)
			extra = alone .. (extra or "")
		end
		local text = "event=%s cell=%d x=%d z=%d why=%s frames=%d army=%d line=%d%s"
		local army, line = ARMY and ARMY.force or 0, WAITING and WAITING.force or 0
		text = string.format(text, event, WON.i, WON.x, WON.z, why, frame - WON.frame, army, line, extra or "")
		text = text .. (WON.proof or "")
		DebugGM.BB(frame, self.teamId, "victory", text)
	end
end
