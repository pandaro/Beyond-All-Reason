--the victory of the army (orders 104, 5, and 111, 2, pandaro: the army takes the place, the builder comes after and holds it with a
--tower), methods of TacticTM, in the turn of the army (pushStart). An army arrived has won its target with no fight there
--(fight: tactic_push.lua), no damage taken nor given since its last turn, and nothing of the enemy known in the
--cell, but a plane (seen, or remembered and not found gone: IsFoe). Then, whatever the target:
--  the front passes there: its point is a point of our line, not of the allies' (SignalsAM:PushAt), till the push ends;
--  who waits (JOIN_KEY) stays on the line without it (HomeLine);
--  a builder comes (BuildersTM:victoryTurn, that reads WON);
--  the army waits there and chooses no other target.
--The victory is over:
--  done       any tower of the alliance finished covers the point of the target: the army is of the line, that passes there;
--  hold       the line without the place won (HomeLine) is in a fight in another cell (theirs > 0 and edge <= 2 * holdRatio at
--             readHome, exchange 1: the army did not fight there), and who is on it would not win it alone (lineAlone, order
--             118): the army goes back to defend, the place is left. The enemy on the way to the place won does not count;
--  nobuilder  nobody may come: no builder of level 1 but the eco, no commander free (BuildersTM:VictoryBuilder);
--             one with a building begun may come later: the army waits for it
--  fight      again a fight there: the army fights, and goes back if it loses, as in every push (armyFight, pushKeep).
--             The push goes on: with no fight any more it has won again. The point of the front and the builder stay
--The first three end the push. t2, leave, exit and dead too, as at every other time of it

local FRONT_KEY, JOIN_KEY = Toolbox.FRONT_KEY, Toolbox.JOIN_KEY

function TacticTM:initVictory()
	--the place won: i its cell, x, z the point of the target, SPOTS and GEOS of its cell; waits: the army waits for the tower;
	--held: its push is not over; alone: the ratio of who is on the line, at the last turn with the line attacked, avoided:
	--it kept the army from going back (lineAlone); lineX, lineZ: where alone was read.
	--nil once the push ended without a tower. A new table for every place: BuildersTM keeps it
	self.WON = nil ---@type table?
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
	return false
end

--the turn of the army LINE that has arrived (see the top)
function TacticTM:victoryTurn(LINE, frame)
	local T, WON = self.PUSH, self.WON ---@type table, table?
	local blows = LINE.PHASE.hurt + LINE.PHASE.dealt
	local quiet = blows == self.blows
	self.blows = blows
	local waits = WON ~= nil and WON.waits
	if self.fight then
		if WON and waits then
			WON.waits = false
			self:victoryLine("end", frame, "fight")
		end
		return
	elseif not waits and (not quiet or self:foesIn(T.i)) then
		return
	elseif not waits then
		WON = self:victoryStarts(T, frame)
	end
	---@cast WON table
	local _, any = self.ai.builderstm:VictoryBuilder(WON.x, WON.z)
	local READ = self:readHome(LINE)
	local attacked = READ and READ.theirs > 0 and self.ai.gridgm:RawPosToIndex(READ.x, READ.z) ~= T.i
	local alone = attacked and self:lineAlone(READ, WON)
	local held = attacked and READ.edge <= 2 * READ.holdRatio
	WON.avoided = WON.avoided or held and alone
	local why = (self.ai.alliesam:HoldsPlace(WON.x, WON.z) and "done")
		or (held and not alone and "hold")
		or (not any and "nobuilder")
	if why then
		self:pushEnd(LINE, why, frame, READ and READ.edge or 0)
	end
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
	if not WON or not WON.held then
		WON = { i = T.i, x = T.x, z = T.z, SPOTS = { unpack(T.SPOTS) }, GEOS = { unpack(T.GEOS) }, held = true }
		self.WON = WON
	end
	WON.waits, WON.frame, WON.alone, WON.avoided = true, frame, nil, false
	self.ai.signalsam:PushAt(self.teamId, T.x, T.z)
	self:victoryLine("won", frame, T.kind, DebugGM.BLACKBOX and self:aloneText(T.i) or nil)
	return WON
end

--the push ends (pushEnd), why its event: the place won stays one only with its tower (done), for what is left to its builder
function TacticTM:victoryEnds(why, frame)
	local WON = self.WON
	if not WON or not WON.held then
		return
	elseif WON.waits then
		self:victoryLine("end", frame, why)
	end
	WON.waits, WON.held = false, false
	self.WON = why == "done" and WON or nil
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
		self:voteCells(VOTED, count, LINE.x, LINE.z)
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
	local i = self:aloneTarget(won)
	return string.format(" alone=%s alonecell=%d", i and "yes" or "no", i or 0)
end

--"[SGO bb] <frame> <team> victory event=won cell=812 x=3000 z=2500 why=mex frames=0 army=2400 line=600 alone=no alonecell=0":
--the army has won its target, why what it has (KindOf); event=end, why it is over (see the top) and after how many frames.
--army, line: the metal of the army there and of who waits on the line. With the line attacked while the army was there,
--event=end has " lineratio=1.40 avoided=yes linex=700 linez=500": alone, avoided (no if it ends with hold), lineX and lineZ
--of WON. Its builder: BuildersTM:victoryLine
function TacticTM:victoryLine(event, frame, why, extra)
	local WON, LINES = self.WON, self.ai.militarytm.LINES
	if DebugGM.BLACKBOX and WON then
		local ARMY, WAITING = LINES[FRONT_KEY], LINES[JOIN_KEY]
		if event == "end" and WON.alone then
			local avoided = WON.avoided and why ~= "hold" and "yes" or "no"
			extra = " lineratio=%.2f avoided=%s linex=%d linez=%d"
			extra = string.format(extra, math.min(WON.alone, 99), avoided, WON.lineX, WON.lineZ)
		end
		local text = "event=%s cell=%d x=%d z=%d why=%s frames=%d army=%d line=%d%s"
		local army, line = ARMY and ARMY.force or 0, WAITING and WAITING.force or 0
		text = string.format(text, event, WON.i, WON.x, WON.z, why, frame - WON.frame, army, line, extra or "")
		DebugGM.BB(frame, self.teamId, "victory", text)
	end
end
