shard_include("utility")

--what the army of the ground does, and against whom (order 90), methods of TacticTM. MilitaryTM knows who is in the
--army and where each one stands: it asks here the state of the army and its target, and says what happens (its line
--gone, how many are there, arrived). Nothing here gives an order. Every decision is taken in the
--turn of the army, where MilitaryTM asks it: the end of a push before the posts (pushKeep, makePosts), fight or go back
--in the turn of its line (armyFight), the rest once its lines are made (armyTurn).
--The army is in one phase at a time (phase, order 104): line, at its places on our line; gather, a target is chosen, it
--gathers for it; advance, from the start of the push to its arrival; arrive, its median point is in the cell of the
--target; retreat, on its way back to the line. On the line, or on its way there, it may stand behind it (behind: the
--line moved back, order 88). Over the phase fight, yes or no: an enemy known may fire and we do not win large there,
--theirs > 0 and edge <= 2 * holdRatio (below), where the phase looks: line and gather, the cell of the line with the most
--enemy on it; else our unit with the most enemy on it. On the line with fight the army holds (Holds): no gather
--starts, and the one going falls. The counts of a phase in LINE.PHASE, from its start (newPhase): hurt and
--dealt make the exchange (below) and say if the place is won (victoryTurn: no blow since the turn before); lost, killed
--and fights are only for the black box.
--A push (order 53), one at a time, to the target of the vote (order 104, pushVote: tactic_target.lua), only with the army
--on the line (order 59: never from back), not where it holds (Holds), our advanced lab not being built (t2Building). It
--asks nobody that builds (order 104, pandaro: the army chooses by itself). First it gathers around
--its middle (order 139, pandaro), its median point (order 140, pandaro: MilitaryTM.MedianOf; one unit far alone does not
--move it), and goes, from where it is, once GATHER_SHARE of its units are within GATHER_REACH of
--it (gatherReach: farther for a big army in its rows), never before (order 88). Its places are around the middle it had
--when the gather started, out of the fire of the enemy towers, and stay there; the part is taken from the middle of now,
--so it is gathered wherever its units come together, and one that is together already goes at once. It gathers only while GATHER_SHARE of the
--metal of
--the army of the ground of the team is of
--the army of the line (armySparse, why sparse: who comes out of the labs meanwhile waits on the line and does not count,
--order 124); while it gathers the vote is made again at every turn and another target
--that wins takes its place, and moves nobody, none and the gather falls (why=estimate, guess, nocell); when the gather starts the scout
--closest to the point goes there (order 56, ScoutTM:sendPushScout). The gather falls (a line push cancel, gatherFalls)
--when the army is behind the line or holds; it and an open push (back on the line by MOVE) when the advanced lab starts (t2).
--Gathered, with another team of the alliance that gathers, it may wait for it (order 138, pandaro: mayStart): by chance,
--drawn once, the part of that army that is there over GATHER_SHARE; till that one goes, its gather falls or it comes no
--closer to its middle from a turn of it to the next (still: it may never be there), then it goes at
--its next turn, to its own target. Who is waited for waits for nobody. While it waits it still gathers. After
--the start, while it advances, a cell that comes in sight takes the place of the target at once (pushSwitch), and that one waits
--under it, if it is better, closer to where the push left from and closer to the army (order 141, pandaro: tactic_stack.lua). A target that is an enemy
--commander is followed where he goes (order 142, pandaro: tactic_commander.lua). Arrived, it fights there; it has won, and
--goes on to the next target if it wins there large, else waits for a tower (order 140, pandaro: tactic_victory.lua). Under a known
--enemy tower it goes to take it, or stands out of its range (order 144, pandaro: tactic_cover.lua). The push goes on until its victory is over (done, hold,
--nobuilder), the army would lose there (exit) or loses where it is (leave: the count below), the commander it was after is
--not known any more and there is no other target (gone), or the army is gone. No
--gather while the army comes back from a push (retreat, why returning).
--One count for the army (order 102, pandaro), always of the whole army of the line, whoever fires. localRatio, at a
--place: its metal as if it were there, with our towers and the allies that may fire there, over the enemies known that
--may, towers too (ControlAM:LocalRatio). exchange: (the enemies there + dealt) / (the enemies there + hurt), the damage
--that the units of the army gave and took, in metal, since its phase started (order 143, pandaro: LINE.PHASE), not what
--towers and allies killed near it. edge: the two multiplied, huge with no enemy
--there. holdRatio, of the same place: 2 * advance * caution, how far it is between the bases (ControlAM:Advance, 0
--ours) by 1 - the boldness with no target (BoldNow). Two steps (order 103), each looks at one place, to leave and to take
--again, and in between it goes on with what it does:
--  ahead, where our unit with the most enemy on it is, of the army in a push, of the ones called to a fight on the line:
--    edge under holdRatio, all leave, to their places on the line; the army is on the line, not back. On the line it
--    answers an attack with edge over twice holdRatio at the place of the attack (Answers);
--  the line, its cell with the most enemy on it: edge under holdRatio, all behind it (back); back, edge over twice it, on
--    the line again; or at once with no unit left (order 86, why empty: the new units have their post at the front
--    again);
--  a push goes: localRatio at the target, against the enemy guessed there (guessed), times the trust over twice holdRatio,
--    and edge over it where the army is;
--  a push ends: edge under holdRatio where it is (leave), or localRatio under it at the target (exit; not with the army
--    arrived there under a known enemy tower, that stands out of its range: tactic_cover.lua).
--With an enemy commander for target holdRatio is less in these two (order 142, pandaro: TacticTM:barOf).
--The commander (PushAdvantage) goes by the estimate, of the team alone. The units
--with no post (the opening) gather or fight, by the squad alone: formLeaves.
--Who may pass the line (order 90, MayGo). Pandaro: "no unit but a scout that goes to scout may go out of the line, for no
--reason. In the push the army goes beyond the line: only then. That is the way to advance, one does not go out for
--anything else". Order 95 (pandaro): but who is called on who hits a building or a builder of ours, to its range, if the
--army answers it (MayCallOut, Answers). For the army, all that goes by MilitaryB, the rez too; not the builders
--and the commander (by the boldness), nor the planes (the reviewer: the line is on the ground).
--The black box: a line phase at every change of phase (newPhase); a line frontline at every change of state; a line push
--at every step of a push: gather, cancel, start,
--arrive, hold (once a minute), done, t2, leave, exit, dead (order 67: with the cell of the
--target and what it has, and end= at its end); a line pushvote at every choice of the target, a line boldness once a minute

--TEMPORARY: the numbers of the push
local GATHER_SHARE = 0.75 --@tune 0.5 1 of the units of the front line near its middle before a push goes (orders 42, 139); of the metal of the army on the line for a gather (order 88)
local BANZAI_ARMY = 1.5 --@tune 1 3 our army over the one of an enemy team (the average) over which, in overflow, it stays
local START_ESTIMATE = 1 --the estimate at the target over which the army that pushes is in advantage, for the commander (PushAdvantage)
local WAIT_FRAMES = 450 --a line pushwait at least every 15 seconds while no push goes (order 40)
local FRONT_KEY = Toolbox.FRONT_KEY

local spGetGameFrame = Spring.GetGameFrame
local mathMax, mathMin = math.max, math.min

--the estimate of the line at x, z for a push (see the top): Estimate, with the mobile blobs of the enemy not in its fight
--that are closer to x, z than the middle of the line (ControlAM:CloserEnemies). Only for the commander, without the armies of
--our allies there
function TacticTM:pushEstimate(LINE, x, z)
	local militarytm = self.ai.militarytm
	local estimate = militarytm:Estimate(LINE, x, z, nil)
	local FIGHT = militarytm.FIGHT
	if not FIGHT then
		return estimate
	end
	local layer = militarytm:layerAt(LINE, x, z)
	local more = self.ai.controlam:CloserEnemies(layer, FIGHT.radius, LINE.x, LINE.z, x, z)
	return more > 0 and FIGHT.ours / (FIGHT.enemy + more) or estimate
end

-- the state of the army

function TacticTM:initPush() --the state of the army, and its push
	--order 67: the target of the push, one at a time (targetOf), nil if none; the target of the gather, in its phase; their tables
	self.PUSH, self.PUSH_TARGET, self.GATHER = nil, {}, {} ---@type table?, table, table
	--the phase of the army: line, gather, advance, arrive, retreat; the frame it started; behind the line; in a fight
	self.phase, self.phaseFrame = "line", 0 ---@type string, integer
	self.behind, self.fight = false, false ---@type boolean, boolean
	self.COUNTS = MilitaryTM.NewCounts() ---@type table<string, number> the LINE.PHASE of the last army: for the line phase of one gone
	self.retreats = 0 ---@type integer the times it went back
	self.waitReason, self.waitFrame = nil, 0 ---@type string?, integer the last line pushwait
	self.gatherX, self.gatherZ = nil, nil ---@type number?, number? in the gather its median point when it started: its places are there
	--the last count of the army, where it is, at the line, at the line without the place won, at a target and at an attack (readAt)
	self.READS = { here = { at = "here" }, line = { at = "line" }, home = { at = "home" } } ---@type table<string, table>
	self.READS.target, self.READS.attack = { at = "target" }, { at = "attack" }
	self.READS.forecast = { at = "forecast" } --of ForecastTM:Starts
	--what the pushes find (pushFinds). The memory, the part of the army of the enemy known that a push finds, from 0 to 1,
	--nil before the first one that counts (pushLearns), that the start of the next ones reads (guessed); known, the
	--metal of that army as last read (lookKnown). FOUND only for the memory and for the black box: of the push that goes, for the target it has: the most enemy on our unit with the most on it
	--(theirs), the metal killed (killed), the most of the two together (all); and the highest all of its targets (most)
	self.memory, self.known = nil, 0 ---@type number?, number
	self.FOUND = { theirs = 0, killed = 0, all = 0, most = 0 } ---@type table<string, number>
end

function TacticTM:Out() --the army is out, in a push: on its way or arrived
	return self.phase == "advance" or self.phase == "arrive"
end

function TacticTM:State() --the phase, or back: the black box
	return self.behind and "back" or self.phase
end

function TacticTM:Holds() --a fight on the line: no push starts nor gathers
	return self.fight and (self.phase == "line" or self.phase == "gather")
end

--the army goes to phase: before its target changes. Its counts start again (LINE.PHASE): the metal of the damage it took and gave,
--the one lost and killed, its turns in a fight. "[SGO bb] <frame> <team> phase from=advance to=arrive fight=no
--frames=900 hurt=310 dealt=520 lost=120 killed=400 fights=4 units=20 cell=812": what the phase that ends was, the cell of its
--target (0 with none)
function TacticTM:newPhase(phase, LINE, frame)
	if phase == self.phase then
		return
	end
	local COUNTS = LINE and LINE.PHASE or self.COUNTS
	if DebugGM.BLACKBOX then
		local T = self.PUSH or self.phase == "gather" and self.GATHER
		local text = "from=%s to=%s fight=%s frames=%d hurt=%d dealt=%d lost=%d killed=%d fights=%d units=%d cell=%d"
		text = string.format(
			text,
			self.phase,
			phase,
			self.fight and "yes" or "no",
			frame - self.phaseFrame,
			COUNTS.hurt,
			COUNTS.dealt,
			COUNTS.lost,
			COUNTS.killed,
			COUNTS.fights,
			LINE and LINE.count or 0,
			T and T.i or 0
		)
		DebugGM.BB(frame, self.teamId, "phase", text)
	end
	if self.phase == "gather" then
		self:waitEnds(phase == "advance", frame)
		self.ai.signalsam:GatherEnds(self.teamId, phase == "advance" and "start" or "cancel")
	end
	self.phase, self.phaseFrame = phase, frame
	self.ai.forecasttm:PhaseEnds(COUNTS)
	MilitaryTM.ClearCounts(COUNTS)
	self.stands = false --only arrived (coverStands)
end

--what the army does, at the end of its turn (turnLines), its lines known: a push with nobody ends, and so does the
--stand back; one gathers, starts or votes again (pushStart)
function TacticTM:armyTurn(frame)
	local ARMY = self.ai.militarytm.LINES[FRONT_KEY]
	self.COUNTS = ARMY and ARMY.PHASE or self.COUNTS
	self.ai.signalsam:ArmyAt(self.teamId, ARMY and ARMY.x, ARMY and ARMY.z)
	if self.PUSH and not ARMY then --order 57-bis: nobody goes there
		self:pushEnd(nil, "dead", frame, 0)
	end
	if not ARMY then
		self.fight = false
		if self.phase == "retreat" then
			self:newPhase("line", nil, frame)
		end
		if self.behind then --order 86: an army with no unit does not stand back
			self:armyTo(nil, self.phase, false, "empty", frame, 0)
		end
	end
	self:victoryLost(frame)
	self:pushStart(frame)
	self:reinforceTurn(frame)
	self:fallenLines()
	self:boldnessLine(frame)
	self.ai.forecasttm:IncomingTurn(frame)
	self.ai.forecasttm:CrossTurn(frame)
	self:frontsTurn(frame)
end

function TacticTM:armyReturns(LINE, frame) --the army back from a push: until its middle is behind the line (order 88)
	if self.phase == "retreat" and not self:Beyond(LINE.x, LINE.z) then
		self:newPhase("line", LINE, frame)
	end
end

--the army goes to phase, behind the line or not, why (advantage, disadvantage, empty, t2, goal): its units to their
--new places at once; a line frontline "from=line to=back why=disadvantage units=20 estimate=0.62" (State) and the count
--READ it goes by (readText); the estimate: its edge, of a push localRatio times the trust
function TacticTM:armyTo(LINE, phase, behind, why, frame, estimate, READ)
	local militarytm = self.ai.militarytm
	local from = self:State()
	self:newPhase(phase, LINE, frame)
	self.behind = behind
	self.retreats = self.retreats + (behind and 1 or 0)
	militarytm:newPlaces(LINE)
	if LINE and not self:Out() then
		militarytm:linePlaces(LINE, frame)
	end
	if DebugGM.BLACKBOX then
		local text = "from=%s to=%s why=%s units=%d estimate=%.2f"
		local count = LINE and LINE.count or 0
		local line = string.format(text, from, self:State(), why, count, mathMin(estimate, 99))
			.. (READ and self:readText(READ) or "")
		DebugGM.BB(frame, self.teamId, "frontline", line)
	end
end

--the why of an order that sends a unit where the army goes (its place in the line, behind it)
function TacticTM:armyWhy()
	return self:Out() and "push" or self.phase == "line" and "place" or self.phase
end

-- fight or go back

--the count of the army of LINE at x, z (see the top), kept in READS by at: here, line, home, target, attack; at a target,
--and at home for the army that is out, no fight was: the exchange is 1. whole: see LocalRatio
function TacticTM:readAt(at, LINE, x, z, whole)
	local READ = self.READS[at]
	READ.x, READ.z = x, z
	READ.localRatio, READ.ours, READ.theirs =
		self.ai.controlam:LocalRatio(x, z, self.teamId, MilitaryTM.LineMetal(LINE), 0, whole)
	READ.dealt, READ.hurt = LINE.PHASE.dealt, LINE.PHASE.hurt
	READ.exchange = 1
	if at ~= "target" and at ~= "home" and READ.theirs > 0 then
		READ.exchange = (READ.theirs + READ.dealt) / (READ.theirs + READ.hurt)
	end
	READ.edge = READ.localRatio * READ.exchange
	READ.holdRatio, READ.advance, READ.caution = self:holdAt(x, z)
	READ.risk = 1
	if DebugGM.BLACKBOX then
		self:oldCount(at, LINE, READ)
	end
	return READ
end

--the spy on the exchange of order 143 (order 144, pandaro), the black box alone: the count of before, by the metal of the dead,
--ours and the ones killed near the line whoever did it, since the army met the enemy it has (MilitaryTM:lineFoes). In
--READ: oldExchange, oldEdge (nil for a line that does not count them), and flip (spy)
function TacticTM:oldCount(at, LINE, READ)
	READ.oldExchange, READ.oldEdge, READ.flip = 1, nil, false
	if not LINE.foeKilled then
		return
	elseif at ~= "target" and at ~= "home" and READ.theirs > 0 then
		READ.oldExchange = (READ.theirs + LINE.foeKilled) / (READ.theirs + LINE.foeLost)
	end
	READ.oldEdge = READ.localRatio * READ.oldExchange
end

--a decision by READ: the army moves with edge under the bar, or (over) over it. flip: by the count of before it is another
--one, in the lines with READ (readText). One that moves nobody has no line: then "[SGO bb] <frame> <team> oldcount
--stays=push", and READ: push, it does not leave the push; line, not behind it; back, not on it again; called, not leave the
--fight; attack, not answer it; at every turn that it is so
function TacticTM:spy(stays, READ, bar, over)
	if not READ.oldEdge then
		return
	end
	local moves, old = READ.edge < bar, READ.oldEdge < bar
	if over then
		moves, old = READ.edge > bar, READ.oldEdge > bar
	end
	READ.flip = moves ~= old
	if READ.flip and not moves then
		DebugGM.BB(spGetGameFrame(), self.teamId, "oldcount", "stays=" .. stays .. self:readText(READ))
	end
end

function TacticTM:holdAt(x, z) --holdRatio of a place (see the top), and the advance and the caution it is made of
	local i, controlam = self.ai.gridgm:RawPosToIndex(x, z), self.ai.controlam
	local advance, caution = i and controlam:Advance(i) or 0, 1 - controlam:BoldNow(self.teamId)
	return 2 * advance * caution, advance, caution
end

--where our unit with the most enemy on it is, the middle of the army if none has any; with called only of the units
--called to its fight, nil if none of them has any
function TacticTM:readHere(LINE, called)
	local controlam, most, atX, atZ = self.ai.controlam, 0, LINE.x, LINE.z
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local x, z = behaviour:Position()
		local looked = x and (not called or behaviour.called == LINE.fightId)
		local theirs = looked and controlam:FoesAt(x, z) or 0
		if theirs > most then
			most, atX, atZ = theirs, x, z
		end
	end
	if called and most == 0 then
		return nil
	end
	return self:readAt("here", LINE, atX, atZ)
end

function TacticTM:readLine(LINE) --at the cell of the section with the most enemy on it (linePressed); nil without
	local x, z = self:linePressed(0, self:Line())
	return x and self:readAt("line", LINE, x, z) or nil
end

--so of HomeLine, for the army at a place won: the line bent out to that place is not the one to defend
function TacticTM:readHome(LINE)
	local x, z = self:linePressed(0, self:HomeLine())
	return x and self:readAt("home", LINE, x, z) or nil
end

--of the cells of a line (XS, ZS: Line, HomeLine) the one with the most enemy on it, with the one that may be there in
--ahead seconds: the first if none, nil without a line
function TacticTM:linePressed(ahead, XS, ZS, cells)
	local controlam, most, at = self.ai.controlam, 0, 1
	for k = 1, cells do
		local theirs = controlam:FoesAt(XS[k], ZS[k], ahead)
		if theirs > most then
			most, at = theirs, k
		end
	end
	if cells > 0 then
		return XS[at], ZS[at]
	end
end

--the army on the line wins where BLOB is: edge over twice holdRatio there, and the count READ
function TacticTM:winsAt(LINE, BLOB)
	local READ = self:readAt("attack", LINE, BLOB.POS.x, BLOB.POS.z)
	self:spy("attack", READ, 2 * READ.holdRatio, true)
	return READ.edge > 2 * READ.holdRatio, READ
end

--the army on the line answers the attack of BLOB: if it wins there (winsAt); then it goes on till it leaves
--(armyFight) or the fight is over. A line attack event=go
function TacticTM:Answers(LINE, BLOB)
	if not LINE.ANSWERED[BLOB.id] then
		local wins, READ = self:winsAt(LINE, BLOB)
		if not wins then
			return false
		end
		self.ai.militarytm:LineAnswers(LINE, BLOB.id, true)
		self:attackLine(LINE, "go", spGetGameFrame(), READ)
	end
	return true
end

--"[SGO bb] <frame> <team> attack event=leave units=20 called=8" and the count READ it goes by (readText)
function TacticTM:attackLine(LINE, event, frame, READ)
	if DebugGM.BLACKBOX then
		local text = string.format("event=%s units=%d called=%d", event, LINE.count, LINE.called or 0)
		DebugGM.BB(frame, self.teamId, "attack", text .. self:readText(READ))
	end
end

--the fight of the army where READ was taken (see the top), nil for no place
function TacticTM:fightAt(LINE, READ)
	self.fight = READ ~= nil and READ.theirs > 0 and READ.edge <= 2 * READ.holdRatio
	if self.fight then
		self.ai.militarytm:PhaseFight(LINE)
	end
end

--the two steps, and the fight (see the top). True if the army moved: the push ends, the fight is left, back or on the
--line again
function TacticTM:armyFight(LINE, frame)
	if LINE.anchor ~= FRONT_KEY then
		return false
	end
	local militarytm = self.ai.militarytm
	if self:Out() then
		local READ = self:readHere(LINE)
		self:pushFinds(READ.theirs)
		self:fightAt(LINE, READ)
		local bar = self:barOf(READ, self.PUSH)
		self:spy("push", READ, bar)
		if READ.edge >= bar then
			return false
		end
		self:pushEnd(LINE, "leave", frame, READ.edge)
		return true
	end
	if self.phase == "retreat" then
		self:fightAt(LINE, self:readHere(LINE))
	end
	local READ = self:readLine(LINE)
	if self.phase ~= "retreat" then
		self:fightAt(LINE, READ)
	end
	if READ then
		self:spy(self.behind and "back" or "line", READ, (self.behind and 2 or 1) * READ.holdRatio, self.behind)
	end
	if self.behind then
		if not READ or READ.edge <= 2 * READ.holdRatio then
			return false
		end
		self:armyTo(LINE, self.phase, false, "advantage", frame, READ.edge, READ)
		return true
	elseif READ and READ.edge < READ.holdRatio then
		if LINE.fighting then
			militarytm:endLineFight(LINE, "back", frame)
		end
		self:armyTo(LINE, self.phase, true, "disadvantage", frame, READ.edge, READ)
		return true
	elseif not LINE.fighting then
		return false
	end
	READ = self:readHere(LINE, true)
	if READ then
		self:spy("called", READ, READ.holdRatio)
	end
	if not READ or READ.edge >= READ.holdRatio then
		return false
	end
	self:attackLine(LINE, "leave", frame, READ)
	militarytm:endLineFight(LINE, "leave", frame)
	militarytm:newPlaces(LINE)
	militarytm:linePlaces(LINE, frame)
	return true
end

--the black box: a count, " localRatio=0.80 exchange=1.20 edge=0.96 advance=0.45 caution=0.60 holdRatio=0.54 at=here
--atX=1200 atZ=800 theirs=2200 atOurs=1760 dealt=300 hurt=120" (99 for huge), " risk=0.67" if holdRatio counts for less (barOf),
--" oldexchange=1.10 oldedge=0.88", and " flip=yes" if by that edge the decision is another one (oldCount, spy)
function TacticTM:readText(READ)
	if not DebugGM.BLACKBOX or not READ.edge then --not read yet
		return ""
	end
	local more = READ.risk < 1 and string.format(" risk=%.2f", READ.risk) or ""
	if READ.oldEdge then
		local old = string.format(" oldexchange=%.2f oldedge=%.2f", READ.oldExchange, mathMin(READ.oldEdge, 99))
		more = more .. old .. (READ.flip and " flip=yes" or "")
	end
	return string.format(
		" localRatio=%.2f exchange=%.2f edge=%.2f advance=%.2f caution=%.2f holdRatio=%.2f at=%s atX=%d atZ=%d"
			.. " theirs=%d atOurs=%d dealt=%d hurt=%d",
		mathMin(READ.localRatio, 99),
		READ.exchange,
		mathMin(READ.edge, 99),
		READ.advance,
		READ.caution,
		READ.holdRatio,
		READ.at,
		READ.x,
		READ.z,
		READ.theirs,
		READ.ours,
		READ.dealt,
		READ.hurt
	) .. more
end

--a squad that forms, in contact, does not fight: under EXIT, not in banzai
function TacticTM:formLeaves(SQUAD)
	return self.ai.militarytm:Estimate(SQUAD, SQUAD.centreX, SQUAD.centreZ, nil) < MilitaryTM.EXIT and not self:banzai()
end

--the army of the enemy known (EnemyAM:ArmyMetal, without the pile) over its teams: the army of an enemy team, on average
function TacticTM:EnemyArmyPerTeam()
	return self.ai.enemyam:ArmyPerTeam(false)
end

--the metal is in overflow and our army is over BANZAI_ARMY times the one of an enemy team, on average
function TacticTM:banzai()
	if self.ai.economytm:Now("metal", "excess") <= 0 then
		return false
	end
	local _, army = self.ai.militarytm:Force()
	return army > 0 and army >= BANZAI_ARMY * self:EnemyArmyPerTeam()
end

-- the push

--the target of the push if it still is one, else nil (order 67): it ends when the army
--would lose there (targetLost: exit, order 102) or our advanced lab starts (t2, order 59). Our lab of level 3 under way
--ends it no more (pandaro, 24 December; it did from order 72). While it advances a cell that comes in sight may go on
--top of the target, that one lost or not (stackMarch), and with the target lost the army goes to one under it (stackLost). Its other end is the one of its victory (victoryTurn)
function TacticTM:pushKeep()
	local T = self.PUSH
	if not T then
		return nil
	end
	local LINE = self.ai.militarytm.LINES[FRONT_KEY]
	local here, t2 = LINE ~= nil and LINE.count > 0, self.ai.labstm:Input("t2Building") > 0
	local frame = spGetGameFrame()
	if here and T.com and not self:chase(LINE, frame) then
		return nil
	end
	local march = here and not t2 and self.phase == "advance"
	local best = march and self:stackMarch(LINE, frame)
	if best then
		self:pushSwitch(LINE, best, frame, "stack")
		return T
	end
	local lost = here and not self:coverTower(T) and self:targetLost(LINE, T)
	if lost and march and self:stackLost(LINE, frame) then
		return T
	end
	local event = lost and "exit" or t2 and "t2"
	if event then
		self:pushEnd(LINE, event, spGetGameFrame(), T.targetRatio or 0)
		return nil
	end
	return T
end

function TacticTM:targetLost(LINE, T) --localRatio at the target of the push under holdRatio
	local READ = self:readTarget(LINE, T)
	T.targetRatio = READ.localRatio
	return READ.localRatio < self:barOf(READ, T)
end

--where the group of the push goes (order 56, pandaro: it destroys first the towers that cover its point): the enemy
--tower known closest to x, z of those that cover it (EnemyAM:TowerOver), x, z with none, with one that cannot be reached
--by land, or with only guns that cover our base too: the estimate, made at the target, says nothing of what is around
--those. With no tower the centre of the cell of the target T (goX, goZ: targetOf). A commander: where he is, no tower first.
--While the army stands out of the fire of the towers that cover its target, where it stands (tactic_cover.lua)
function TacticTM:pushPoint(T)
	local x, z = T.x, T.z
	if T.com then
		return x, z
	elseif self.stands then
		return self:standPoint(T)
	end
	local FACTION = self.ai.builderstm.FACTION ---@type table?
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	local TOWER = UNIT and self.ai.enemyam:TowerOver(x, z, self.ai.alliesam:Base(self.teamId))
	local POS = TOWER and TOWER.POS
	if POS and self.ai.mapgm:Reachable(UNIT.mtype, x, z, POS.x, POS.z) then
		return POS.x, POS.z
	end
	return T.goX, T.goZ
end

--the push arrives at its target (linePush): what comes there is its victory (tactic_victory.lua)
function TacticTM:pushArrives(LINE, frame)
	self.ai.forecasttm:Look("push", "arrive", "arrive", LINE, frame)
	self:newPhase("arrive", LINE, frame)
	self.blows = nil
end

--the push ends: the target falls, and its point is no longer a point of the line (order 53); the army back on the line
--(order 59): its fight ends, all go by MOVE to their places, the called too; a line push (of the army, if any). It is on
--the line, whatever ended the push (order 103): if it stays there says the line, not where it was (armyFight); its units come back together
--(retreat, order 88)
function TacticTM:pushEnd(LINE, event, frame, estimate)
	local T = self.PUSH
	if not T then
		return
	end
	self.ai.forecasttm:Look("push", "end", event, LINE, frame)
	self:pushLearns()
	self:victoryEnds(event, frame)
	self:stackEnds(event, frame)
	self:coverOver(event, frame)
	self:chaseEnds((event == "exit" or event == "leave") and event or "end", frame)
	self:blockEnds("late", frame)
	self.ai.signalsam:PushAt(self.teamId, nil, nil) --before Beyond: the line without it
	local ARMY = self.ai.militarytm:armyLeaves(frame)
	local READ = ARMY and ARMY.count > 0 and self:readHere(ARMY) or nil
	if READ then
		local bar = self:barOf(READ, T) --for its lines
		if event == "leave" then
			self:spy("push", READ, bar)
		end
	end
	local phase = ARMY and self:Beyond(ARMY.x, ARMY.z) and "retreat" or "line"
	local leave = event == "leave" or event == "exit"
	local why = (leave and "disadvantage") or (event == "t2" and "t2") or "goal"
	self:armyTo(ARMY, phase, false, why, frame, READ and READ.edge or estimate, READ)
	self.PUSH = nil
	self:DrawPush(nil) --TO DELETE
	if LINE then
		self:pushLine(LINE, T, event, frame, estimate)
	else
		self:pushText(T, event, frame, 0, 0, 0, 0, estimate)
	end
end

--how far a unit of the line may be to be there: GATHER_REACH (order 42), or the places of GATHER_SHARE of them in its rows
--(MilitaryTM.RowShape, order 95) with LINE_MOVE, if farther
local function gatherReach(LINE)
	local _, far = MilitaryTM.RowShape(LINE, GATHER_SHARE * LINE.count)
	return mathMax(MilitaryTM.GATHER_REACH, far + MilitaryTM.LINE_MOVE)
end

function TacticTM:gathered(LINE, x, z) --GATHER_SHARE of the units of the line are at x, z (unitsNear)
	return self.ai.militarytm:unitsNear(LINE, x, z, gatherReach(LINE)) >= GATHER_SHARE * LINE.count
end

local FAR = {} ---@type number[] elmos from the median point of the army to each of its units, used again

--how the army stands around middleX, middleZ, its median point of now (order 140, pandaro): the part of its units, from 0 to 1, within
--gatherReach of it, and how far they are on average. How far each one is, in FAR
function TacticTM:gatherLook(LINE, middleX, middleZ)
	local reach, near, sum, count = gatherReach(LINE), 0, 0, 0
	for n = 1, LINE.count do
		local x, z = LINE.MEMBERS[n]:Position()
		if x then
			local far = Toolbox.Distance(x, z, middleX, middleZ)
			near, sum, count = near + (far <= reach and 1 or 0), sum + far, count + 1
			FAR[count] = far
		end
	end
	Toolbox.ClearTail(FAR, count)
	return near / LINE.count, count > 0 and sum / count or 0
end

--how wide the army is, for the black box: elmos from its median point within which GATHER_SHARE of its units are (FAR)
local function gatherWide(LINE)
	table.sort(FAR)
	return FAR[math.ceil(GATHER_SHARE * LINE.count)] or 0
end

--the gather of the other team of the alliance that is the farthest on, of the ones that wait for nobody and come closer to
--their middle (still); nil if none
function TacticTM:gatherAhead()
	local best = nil ---@type table?
	for _, team in ipairs(self.ai.alliesam.TEAMS) do
		local OTHER = team ~= self.teamId and self.ai.signalsam.GATHERS[team]
		if OTHER and not OTHER.waits and not OTHER.still and (not best or OTHER.part > best.part) then
			best = OTHER
		end
	end
	return best
end

--the army has gathered (GATHER: SignalsAM:GatherAt): true if it goes, false if it waits for another team (see the top).
--"[SGO bb] <frame> <team> gatherwait event=draw chance=0.67 waits=yes other=3 part=0.50" at the draw
function TacticTM:mayStart(GATHER, frame)
	if GATHER.waits then
		return GATHER.waits.over ~= nil or GATHER.waits.still
	end
	for _, OTHER in pairs(self.ai.signalsam.GATHERS) do
		if OTHER.waits == GATHER then
			return true
		end
	end
	local OTHER = self:gatherAhead()
	if not OTHER then
		return true
	end
	local chance = mathMin(1, OTHER.part / GATHER_SHARE)
	local waits = math.random() < chance
	if waits then
		GATHER.waits, GATHER.waitFrame = OTHER, frame
	end
	if DebugGM.BLACKBOX then
		local text = "event=draw chance=%.2f waits=%s other=%d part=%.2f"
		text = string.format(text, chance, waits and "yes" or "no", OTHER.team, OTHER.part)
		DebugGM.BB(frame, self.teamId, "gatherwait", text)
	end
	return not waits
end

--the gather ends: a line "gatherwait event=end other=3 how=start frames=400 goes=yes" if it waited: how the gather waited
--for ended (start, cancel, dead), still if it does not come closer, own if this one fell before it
function TacticTM:waitEnds(goes, frame)
	local GATHER = self.ai.signalsam.GATHERS[self.teamId]
	local OTHER = GATHER and GATHER.waits
	if OTHER and DebugGM.BLACKBOX then
		local text = "event=end other=%d how=%s frames=%d goes=%s"
		text = string.format(
			text,
			OTHER.team,
			OTHER.over or OTHER.still and "still" or "own",
			frame - GATHER.waitFrame,
			goes and "yes" or "no"
		)
		DebugGM.BB(frame, self.teamId, "gatherwait", text)
	end
end

--the army starts a push (order 53): no push going, units in the army (one is enough), nothing that blocks it
--(pushBlock), a target by the vote (pushVote, order 67). First it gathers around its middle
--(order 139; a line push gather), and goes once GATHER_SHARE of its units are near the middle of now (gatherLook), if it
--does not wait for another team (mayStart). While it gathers the vote is made again at every turn: another target
--that wins takes its place, the units keep theirs; none, or what gatherFalls says, and
--the gather falls (a line push cancel). After the start the target changes only on the march (tactic_stack.lua) and at a place won (victoryOnward). The army goes there whole
--(push); the units out after it wait on the line (JOIN_KEY, order 88) or go to it in a block
--(tactic_reinforce.lua). While none goes nor gathers, a line pushwait with the
--first reason that stops it (pushWait); a line pushvote at every choice of the target (pushVoteLine)
function TacticTM:pushStart(frame)
	local militarytm = self.ai.militarytm
	local LINE = militarytm.LINES[FRONT_KEY]
	if self.PUSH then
		local here = LINE ~= nil and LINE.count > 0
		if here then
			self:coverTurn(LINE, frame)
		end
		if here and self.phase == "arrive" then
			self:victoryTurn(LINE, frame)
		end
		return
	end
	local count = LINE and LINE.count or 0
	if self.phase == "gather" then
		local why = self:gatherFalls(count)
		local best = nil ---@type table?
		if not why then
			local _
			_, best, why = self:pushVote(LINE)
		end
		if not best then
			self:newPhase("line", LINE, frame)
			local ratio = (self:raceAt(self.GATHER.i) or self.GATHER).targetRatio
			self:pushText(self.GATHER, "cancel", frame, count, LINE and LINE.force or 0, 0, 0, ratio, why or "nocell")
		elseif not TacticTM.SameTarget(best, self.GATHER) then
			self:targetOf(best, self.GATHER)
			self:pushVoteLine("switch", frame)
		elseif best.com then
			self:targetOf(best, self.GATHER) --where he is now
		end
	end
	local starts = self.phase ~= "gather"
	if starts and not self:gatherStart(LINE, count, frame) then
		return
	end
	---@cast LINE table
	local x, z = self.gatherX, self.gatherZ
	if not starts then
		x, z = MilitaryTM.MedianOf(LINE)
	end
	local part, far = self:gatherLook(LINE, x, z)
	local GATHER = self.ai.signalsam:GatherAt(self.teamId, part, far)
	if part < GATHER_SHARE or not self:mayStart(GATHER, frame) then
		return
	end
	local T = self:targetOf(self:raceAt(self.GATHER.i), self.PUSH_TARGET) --as it is in the vote of now
	self:DrawPush(LINE.x, LINE.z, T.x, T.z) --TO DELETE
	self.PUSH = T
	militarytm:armyOut(LINE, self:pushPoint(T))
	self:targetWins(LINE, T, true) --its count, for the lines
	self:armyTo(LINE, "advance", false, "advantage", frame, T.targetRatio, self.READS.target)
	local seen = self.ai.scouttm.pushScoutState ---@type string
	seen = seen == "arrived" and "yes" or seen == "going" and "no" or seen
	local towers = self.ai.enemyam:TowersAt(T.x, T.z)
	local extra = string.format(" scout=%s towers=%d", seen, towers) .. self:readText(self.READS.target)
	extra = extra .. string.format(" %s guess=%d would=%s", self:memoryText(), T.guess, T.readWins and "yes" or "no")
	extra = extra .. TacticTM.startFixText(T)
	extra = extra .. string.format(" wide=%d", gatherWide(LINE))
	self:pushText(T, "start", frame, LINE.count, LINE.force, 0, 0, T.targetRatio, nil, extra)
	self.ai.forecasttm:PushLook("start", LINE, T, frame)
	self.ai.forecasttm:Starts("push", LINE, T.centreX, T.centreZ, T.com, frame)
	self:foundStarts()
	self.FOUND.most = 0
	self:pushVoteLine("start", frame)
	self:stackBase(LINE, "start", frame)
	self:chaseStarts("start", frame)
	self:marchStart()
end

--the push goes to the target best from where the army is (order 72): no gather, no step back to the line; its
--units take their new places. why (order 141): stack, best goes on top of the target; next, back to the one under it;
--onward, the vote from a place won (victoryOnward). A line push event=switch of the new target, with " from=812 to=845"
--(the cells), the memory and the metal killed and lost of the old one; onward with " voteFrom=0.62 voteTo=0.80" (the votes) and
--a line pushvote
function TacticTM:pushSwitch(LINE, best, frame, why)
	local T = self.PUSH ---@type table
	local from, vote, voted = T.i, T.vote or 0, why == "onward"
	self.ai.forecasttm:Look("push", "end", "switch", LINE, frame)
	if self.CHASE and self.CHASE.com ~= best.com then
		self:chaseEnds("switch", frame)
	end
	self:targetOf(best, T)
	self:chaseStarts(why, frame)
	self:DrawPush(LINE.x, LINE.z, T.x, T.z) --TO DELETE
	if DebugGM.BLACKBOX then
		local extra = string.format(" from=%d to=%d", from, T.i)
		extra = voted and extra .. string.format(" voteFrom=%.2f voteTo=%.2f", vote, T.vote) or extra
		extra = extra .. " " .. self:memoryText()
		self:pushText(
			T,
			"switch",
			frame,
			LINE.count,
			LINE.force,
			LINE.killedAll,
			LINE.lostAll,
			T.targetRatio,
			why,
			extra
		)
	end
	self.ai.forecasttm:Starts("push", LINE, T.centreX, T.centreZ, T.com, frame)
	self:foundStarts() --after its line, as armyOut: the metal is of the old target
	self.ai.militarytm:armyOut(LINE, self:pushPoint(T))
	if voted then
		self:pushVoteLine(why, frame)
	end
end

-- what a push finds (order 137), and what the next one guesses from it (order 138, pandaro)

function TacticTM:foundStarts() --the push has a new target
	local FOUND = self.FOUND
	FOUND.theirs, FOUND.killed, FOUND.all = 0, 0, 0
end

--a turn of the army in a push: theirs, the enemy that may fire at our unit with the most on it (armyFight)
function TacticTM:pushFinds(theirs)
	local FOUND = self.FOUND
	FOUND.theirs = mathMax(FOUND.theirs, theirs)
	FOUND.all = mathMax(FOUND.all, theirs + FOUND.killed)
	FOUND.most = mathMax(FOUND.most, FOUND.all)
end

--an enemy worth metal died near the army (MilitaryTM:LineKill): only who fires is found, and one under way when it dies,
--that among the ones there weighs nothing
function TacticTM:PushKills(UNIT, metal)
	if ControlAM.InBalance(UNIT) then
		self.FOUND.killed = self.FOUND.killed + metal
	end
end

function TacticTM:lookKnown() --the army of the enemy known now, once for all the cells of a vote (guessed)
	self.known = self.ai.enemyam:KnownMetal()
	return self.known
end

--the push ends, or goes on from a place won, its phase not changed yet: the memory is half of itself and half of the part of the army of the enemy
--known that it found (1 at most; with none known, 1 if it found any), all of it the first time; one that never arrived
--and found nothing does not count
function TacticTM:pushLearns()
	local most, known = self.FOUND.most, self:lookKnown()
	if self.phase == "arrive" or most > 0 then
		self.memory = ForecastTM.Corrected(self.memory, ForecastTM.PartFound(most, known))
	end
end

--the enemy guessed at a target with theirs read there: the memory of the army known now, never under the one read
function TacticTM:guessed(theirs)
	return mathMax(theirs, (self.memory or 0) * self.known)
end

function TacticTM:memoryText() --"memory=0.450 known=2000", -1.000 with no memory: the black box
	return string.format("memory=%.3f known=%d", self.memory or -1, self.known)
end

--what keeps the army from a push and from its gather (order 59), nil if nothing: behind the line (back), a fight on it
--(hold: Holds), our advanced lab being built (t2), the army on its way back from a push (returning) or not together
--(sparse: order 88). Our lab of level 3 being built keeps it no more (pandaro, 24 December; it did from order 72)
function TacticTM:pushBlock()
	return (self.behind and "back")
		or (self:Holds() and "hold")
		or (self.ai.labstm:Input("t2Building") > 0 and "t2")
		or (self.phase == "retreat" and "returning")
		or (self:armySparse() and "sparse")
		or nil
end

--under GATHER_SHARE of the metal of the army of the ground (armyMetal) is of the army of the line (order 88)
function TacticTM:armySparse()
	local militarytm = self.ai.militarytm
	local LINE = militarytm.LINES[FRONT_KEY]
	return (LINE and LINE.force or 0) < GATHER_SHARE * militarytm:armyMetal()
end

--a gather starts, if nothing stops it, its target in GATHER, its places around the median point of the army: true if so; else a line pushwait with the first reason (nofront, back, hold,
--t2, returning, sparse, nocell: no cell with something in the race, estimate: the army wins none, guess: it wins one by the enemy read
--alone)
function TacticTM:gatherStart(LINE, count, frame)
	local reason = (count == 0 and "nofront") or self:pushBlock()
	local cells, best, why = 0, nil, nil ---@type integer, table?, string?
	if not reason then
		cells, best, why = self:pushVote(LINE)
		reason = cells == 0 and "nocell" or not best and why or nil
	end
	if reason then
		if DebugGM.BLACKBOX and (reason ~= self.waitReason or frame - self.waitFrame >= WAIT_FRAMES) then
			self:pushWait(reason, frame, LINE, cells, cells > 0 and self.RACE[1].targetRatio or 0)
		end
		return false
	end
	---@cast best table
	self:newPhase("gather", LINE, frame)
	self.gatherX, self.gatherZ = MilitaryTM.MedianOf(LINE)
	local G = self:targetOf(best, self.GATHER)
	self.waitReason = nil
	self.ai.militarytm:joinOpens()
	self.ai.scouttm:sendPushScout(G.x, G.z, frame)
	local extra = string.format(" centreX=%d centreZ=%d", self.gatherX, self.gatherZ)
	self:pushText(G, "gather", frame, count, LINE.force, 0, 0, G.targetRatio, nil, extra)
	self:pushVoteLine("gather", frame)
	return true
end

--why the gather falls (order 53), nil if it goes on: no unit in the army (nofront), pushBlock (order 59). Its target by the vote: pushStart
function TacticTM:gatherFalls(count)
	if count == 0 then
		return "nofront"
	end
	return self:pushBlock()
end

--order 64: the push for the commander (CommanderTM:MayPush): the cell of its target, and the army in advantage there
--(order 67: its estimate over START_ESTIMATE); nil out of a push
function TacticTM:PushAdvantage()
	local T, LINE = self.PUSH, self.ai.militarytm.LINES[FRONT_KEY]
	if not T or not LINE then
		return nil, false
	end
	return T.i, self:pushEstimate(LINE, T.x, T.z) > START_ESTIMATE
end

-- the lines of the black box

--"[SGO bb] <frame> <team> pushwait why=estimate units=23 fighting=yes cells=312 estimate=1.40 empty=yes": the reason, the units of
--the front line, the line in a fight, the cells voted (0: none, or another reason stops it before the vote) and the
--targetRatio of the first of them; empty: the army would start for a cell with nothing, that is no target (emptyWins). Of back, and hold,
--what keeps the army there: the count at the line (readText)
function TacticTM:pushWait(reason, frame, LINE, cells, estimate)
	self.waitReason, self.waitFrame = reason, frame
	local fighting = LINE and LINE.fighting and "yes" or "no"
	local text = "why=%s units=%d fighting=%s cells=%d estimate=%.2f empty=%s"
	local count = LINE and LINE.count or 0
	estimate = math.min(estimate, 99) --huge with no enemy at the spot: string.format refuses inf
	local voted = reason == "estimate" or reason == "guess" or reason == "nocell"
	local empty = voted and self:emptyWins(LINE) and "yes" or "no"
	local line = string.format(text, reason, count, fighting, cells, estimate, empty)
	if reason == "back" or reason == "hold" then
		line = line .. self:readText(self.READS.line)
	end
	DebugGM.BB(frame, self.teamId, "pushwait", line)
end

function TacticTM:emptyWins(LINE) --the army would start for one of the cells with nothing (EMPTY): the black box alone
	local SPEEDS, wins = self.BLOB_SPEED, false
	self.BLOB_SPEED = {}
	self:lookKnown()
	for _, T in ipairs(self.EMPTY) do
		wins = wins or self:mayTake(LINE, T, true)
	end
	self.BLOB_SPEED = SPEEDS
	return wins
end

--"[SGO bb] <frame> <team> boldness mex=0.50 advantage=0.40 area=0.30 cover=0.60 tech=0.00 boldness=0.36
--mexq=1.00 areaq=1.00 allymexq=1.00 allyareaq=1.00" once a minute (order 67): the
--signals of the boldness; the quotas of the team and of the alliance of mex and area (order 83), as
--ControlAM has them (BoldOf); only with the black box (DebugGM.BLACKBOX)
function TacticTM:boldnessLine(frame)
	if not DebugGM.BLACKBOX or frame < (self.boldLineFrame or -math.huge) + Toolbox.MINUTE then
		return
	end
	self.boldLineFrame = frame
	local controlam = self.ai.controlam
	local B = controlam:BoldOf(self.teamId)
	local text = "mex=%.2f advantage=%.2f area=%.2f cover=%.2f tech=%.2f boldness=%.2f"
		.. " mexq=%.2f areaq=%.2f allymexq=%.2f allyareaq=%.2f"
	local line = string.format(
		text,
		B.mex,
		B.advantage,
		B.area,
		B.cover,
		B.tech,
		controlam:BoldNow(self.teamId),
		B.mexQ,
		B.areaQ,
		B.allyMexQ,
		B.allyAreaQ
	)
	DebugGM.BB(frame, self.teamId, "boldness", line)
end

--"[SGO bb] <frame> <team> push spot=12 x=3000 z=2500 event=leave units=9 metal=1200 killed=800 lost=450
--estimate=0.35 repair=2 cell=812 kind=mex+enemy end=exit": the first spot of the target (0 with none) and its point,
--the units and their metal, the metal of the enemies killed in its fights and of its units dead (order 53; 0 for a
--gather or a cancel), the estimate (of a gather, a start, a cancel or an end: localRatio there times the trust, else 0),
--the units that repair; a cancel ends with why=<reason> (gatherFalls, pushVote). Order 67: the cell and the kinds of
--the target, and at its end why (end: finished, exit, hold, nobuilder, t2, dead): never in the line hold of every minute
--(MilitaryTM:linePush), whose push goes on: it is still PUSH. Order 137: a start with
--" memory=0.450 known=2000 guess=900 would=yes", the memory and the army known (memoryText), the enemy guessed at the
--target (guessed) and if the army would go against the one read alone, then
--" fix=0.860 nofix=yes" (startFixText) and " wide=420" (gatherWide). Order 139: a gather with " centreX=2800 centreZ=2300", the median point of the army; a
--switch, of the old target, and an end with " found=900 foundkill=1100", the most enemy that might fire at our unit with
--the most on it, at a turn, without and with the ones killed till then (FOUND); an end with the new memory and the army known then too. Orders 140, 141: a switch with why=stack, next or onward (pushSwitch)
function TacticTM:pushLine(LINE, T, event, frame, estimate)
	local READ = event == "exit" and self.READS.target or event == "leave" and self.READS.here or nil
	local extra = READ and self:readText(READ) or nil
	self:pushText(T, event, frame, LINE.count, LINE.force, LINE.killedAll, LINE.lostAll, estimate, nil, extra)
end

local END_OF = { done = "finished", leave = "exit", exit = "exit", t2 = "t2", dead = "dead" }
END_OF.hold, END_OF.nobuilder, END_OF.gone = "hold", "nobuilder", "gone"

function TacticTM:pushText(T, event, frame, units, metal, killed, lost, estimate, why, extra)
	if not DebugGM.BLACKBOX then
		return
	end
	estimate = math.min(estimate, 99) --as in pushWait
	local text = "spot=%d x=%d z=%d event=%s units=%d metal=%d killed=%d lost=%d estimate=%.2f repair=%d"
	local spot = T.spotCount > 0 and T.SPOTS[1] or 0
	local line = string.format(
		text,
		spot,
		T.x,
		T.z,
		event,
		units,
		metal,
		killed,
		lost,
		estimate,
		self.ai.militarytm:pushRepairers()
	)
	line = why and line .. " why=" .. why or line
	line = extra and line .. extra or line
	line = line .. string.format(" cell=%d kind=%s", T.i, T.kind)
	local ends = T ~= self.PUSH and END_OF[event]
	if ends or event == "switch" then
		line = line .. string.format(" found=%d foundkill=%d", self.FOUND.theirs, self.FOUND.all)
	end
	line = ends and line .. string.format(" %s end=%s", self:memoryText(), ends) or line
	DebugGM.BB(frame, self.teamId, "push", line)
end

--the target of the push in the line linefight (order 59): its first spot, else its cell (order 67)
function TacticTM:pushPost()
	local T = self.PUSH ---@type table
	return T.spotCount > 0 and T.SPOTS[1] or T.i
end

-- who may pass the line

--the unit may go beyond the line to x, z: a plane; a raid (raider_raid.lua); a scout, one that goes to see a leak too (scoutLeak: from its own
--side of it); the army that pushes, of one unit too, and the block that goes to
--it (BLOCK_KEY); a rez or a radar behind it (rezBehind, radarBehind); who comes back from a push, only to a point no farther ahead than where it is
--(waitPlace: all together); a called unit, only to the place given beyond the line (arcPlaces)
function TacticTM:mayPass(behaviour, x, z)
	if behaviour.UNIT.mtype == "air" or behaviour.isScout or behaviour.raid then
		return true
	elseif self:Out() then
		return Toolbox.GoesOut(behaviour.post) or behaviour.support and behaviour.pushX ~= nil
	elseif x == behaviour.outX and z == behaviour.outZ then
		return true
	elseif self.phase ~= "retreat" or behaviour.post ~= FRONT_KEY then
		return false
	end
	local unitX, unitZ = behaviour:Position()
	--1: the rounding
	return unitX ~= nil and (x - unitX) * self.wayX + (z - unitZ) * self.wayZ <= 1
end

--the units of LINE called on BLOB may go out of the line to it (order 95): the army on the line, not while it gathers or
--comes back from a push, and only on who hits a building or a builder of ours (EnemyAM:HitsOurs), if it answers it
--(Answers). To go out it has to win there (winsAt), each time: who steps away and hits again does not call them out by
--the hit alone
function TacticTM:MayCallOut(LINE, BLOB)
	if LINE.anchor ~= FRONT_KEY then
		return false
	end
	local out = LINE.ANSWERED[BLOB.id] == "out"
	if self.phase ~= "line" or self.behind or not self.ai.enemyam:HitsOurs(BLOB) then
		if out then
			self.ai.militarytm:LineAnswers(LINE, BLOB.id, true)
		end
		return false
	elseif not out and self:winsAt(LINE, BLOB) then
		self.ai.militarytm:LineAnswers(LINE, BLOB.id, "out")
		return true
	end
	return out
end

--where the unit may go that wants to go to x, z: there, and true; beyond the line (TacticTM:Beyond), if it may not
--pass (mayPass), the same point brought back onto the line along its way, and false. Nobody (nil: the post of a leak)
--never passes. LINE: x, z is a place of its line on the arc of a fight around BLOB: beyond the line only in the push (else
--see MayCallOut), and there (1b, the reviewer: who runs away is not followed) the place, or BLOB (a long range stands
--behind the army), no farther from the target of the push than the
--middle of the army, or than the reach of the line, or its own range (an artillery, not in that reach); and, while the army
--stands out of the fire of the towers (tactic_cover.lua), out of it. The last
--who asks is MilitaryB, before it gives an order (gate)
function TacticTM:MayGo(behaviour, x, z, LINE, BLOB)
	local T = LINE and LINE.anchor == FRONT_KEY and self:Out() and self.PUSH
	local far = false
	if T then
		local reach = math.max(LINE.reach, behaviour.UNIT.maxRange or 0)
		local most = math.max(Toolbox.Distance(LINE.x, LINE.z, T.x, T.z), reach)
		far = Toolbox.Distance(x, z, T.x, T.z) > most and Toolbox.Distance(BLOB.POS.x, BLOB.POS.z, T.x, T.z) > most
		far = far or self.stands and not self:outOfTowers(x, z, 0)
	end
	if not self:Beyond(x, z) then
		return x, z, not far
	elseif T and not far or not LINE and behaviour and self:mayPass(behaviour, x, z) then
		return x, z, true
	end
	local ahead = self:Ahead(x, z)
	return x - ahead * self.wayX, z - ahead * self.wayZ, false
end
