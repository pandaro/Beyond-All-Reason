shard_include("utility")

--what the army of the ground does, and against whom (order 90), methods of TacticTM. MilitaryTM knows who is in the
--army and where each one stands: it asks here the state of the army and its target, and says what happens (its line
--gone, how many are there, arrived, called back to a leak). Nothing here gives an order. Every decision is taken in the
--turn of the army, where MilitaryTM asks it: the end of a push before the posts (pushKeep, makePosts), fight or go back
--in the turn of its line (armyFight), the rest once its lines are made (armyTurn).
--The army is in one phase at a time (phase, order 104): line, at its places on our line; gather, a target is chosen, it
--gathers for it; advance, from the start of the push to its arrival; arrive, its median point is in the cell of the
--target; retreat, on its way back to the line. On the line, or on its way there, it may stand behind it (behind: the
--line moved back, order 88). Over the phase fight, yes or no: an enemy known may fire and we do not win large there,
--theirs > 0 and edge <= 2 * holdRatio (below), where the phase looks: line and gather, the cell of the line with the most
--enemy on it; else our unit with the most enemy on it. On the line with fight the army holds (Holds): no gather
--starts, and the one going falls. The counts of a phase in LINE.PHASE, from its start (newPhase): only the black box
--reads them.
--A push (order 53), one at a time, to the target of the vote (order 104, pushVote: tactic_target.lua), only with the army
--on the line (order 59: never from back), not where it holds (Holds), our advanced lab not being built (t2Building); where
--it builds, a builder that may take it (an expander of level 1 or the commander, alive and not fled: pushBuilder). First it gathers at the cell
--of the section closest to the point of the target, and goes once GATHER_SHARE of its units are within GATHER_REACH of
--it (gathered: farther for a wide row), never before (order 88); it gathers only while GATHER_SHARE of the metal of
--the army of the ground of the team is of
--the army of the line (armySparse, why sparsi); while it gathers the vote is made again at every turn and another target
--that wins takes its place, none and the gather falls (why=estimate, nobuilder, nocell); when the gather starts the scout
--closest to the point goes there (order 56, MilitaryTM:sendPushScout). The gather falls (a line push cancel, gatherFalls)
--when the army is behind the line or holds; it and an open push (back on the line by MOVE) when the advanced lab starts (t2). After
--the start, while it advances, only the cells that come in sight are voted against the target (order 104, marchVote):
--one with a higher vote that the army wins takes its place at once (pushSwitch). The push goes on until its target is done (pushFinished: what «taken» is for its kinds), the army would lose there
--(exit) or loses where it is (leave: the count below), or the army is gone. Order 72 (pandaro), the hold: arrived, the push
--votes again at every turn (pushHold), its target in the race, and goes from where it is to another one tried
--with a higher vote (pushSwitch), never with a building of ours under way on its target (pushBuilding); a target with
--nothing to build nor to destroy is done at the arrival: it is out of that vote, and any other that wins takes its place
--(order 110). A building order beyond the line calls a push to its place (order 90): tactic_call.lua. No gather while
--the army comes back from a push (retreat, why rientro).
--One count for the army (order 102, pandaro), always of the whole army of the line, whoever fires. localRatio, at a
--place: its metal as if it were there, with our towers and the allies that may fire there, over the enemies known that
--may, towers too (ControlAM:LocalRatio). exchange: (the enemies there + killed) / (the enemies there + lost), with the
--same enemy, from its first contact on, back too (MilitaryTM:lineFoes). edge: the two multiplied, huge with no enemy
--there. holdRatio, of the same place: 2 * advance * caution, how far it is between the bases (ControlAM:Advance, 0
--ours) by 1 - the boldness with no target (BoldNow). Two steps (order 103), each looks at one place, to leave and to take
--again, and in between it goes on with what it does:
--  ahead, where our unit with the most enemy on it is, of the army in a push, of the ones called to a fight on the line:
--    edge under holdRatio, all leave, to their places on the line; the army is on the line, not back. On the line it
--    answers an attack with edge over twice holdRatio at the place of the attack (Answers);
--  the line, its cell with the most enemy on it: edge under holdRatio, all behind it (back); back, edge over twice it, on
--    the line again; or at once with no unit left (order 86, why vuoto: the new units have their post at the front
--    again), on a leak neither: who answers one in our base comes back;
--  a push goes: localRatio at the target times the trust over twice holdRatio, and edge over it where the army is;
--  a push ends: edge under holdRatio where it is (leave), or localRatio under it at the target (exit).
--The commander (PushAdvantage) goes by the estimate, of the team alone. The units
--with no post (the opening) gather or fight, by the squad alone: formLeaves.
--Who may pass the line (order 90, MayGo). Pandaro: "no unit but a scout that goes to scout may go out of the line, for no
--reason. In the push the army goes beyond the line: only then. That is the way to advance, one does not go out for
--anything else". Order 95 (pandaro): but who is called on who hits a building or a builder of ours, to its range, if the
--army answers it (MayCallOut, Answers). For the army, all that goes by MilitaryB, the rez too; not the builders
--and the commander (by the boldness), nor the planes (the reviewer: the line is on the ground).
--The black box: a line phase at every change of phase (newPhase); a line frontline at every change of state; a line push
--at every step of a push: gather, cancel, start,
--arrive, hold (once a minute), done, recall, t2, leave, exit, dead, nobuilder (order 67: with the cell of the
--target and what it has, and end= at its end); a line pushvote at every choice of the target, a line boldness once a minute

--TEMPORARY: the numbers of the push
local GATHER_SHARE = 0.75 --@tune 0.5 1 of the units of the front line at the gather point before a push goes (order 42); of the metal of the army on the line for a gather (order 88)
local BANZAI_ARMY = 1.5 --@tune 1 3 our army over the one of an enemy team (the average) over which, in overflow, it stays
local START_ESTIMATE = 1 --the estimate at the target over which the army that pushes is in advantage, for the commander (PushAdvantage)
local WAIT_FRAMES = 450 --a line pushwait at least every 15 seconds while no push goes (order 40)
local FRONT_KEY = 0 --the post of the army (military_escort.lua)

local spGetGameFrame = Spring.GetGameFrame
local mathMin = math.min
local NO_BUILDERS = {} --no enemy known (pushFinished)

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
	--what is still to build at the target of the push (pushNeeds): a spot, a geo, the point of a breach or a choke
	self.pushSpot, self.pushGeo = nil, nil ---@type integer?, integer?
	self.pushTowerX, self.pushTowerZ = nil, nil ---@type number?, number?
	--the phase of the army: line, gather, advance, arrive, retreat; the frame it started; behind the line; in a fight
	self.phase, self.phaseFrame = "line", 0 ---@type string, integer
	self.behind, self.fight = false, false ---@type boolean, boolean
	self.retreats = 0 ---@type integer the times it went back
	self.pushSkip = nil ---@type integer? the cell of the last push ended with no builder: not the next target (57-bis)
	self.waitReason, self.waitFrame = nil, 0 ---@type string?, integer the last line pushwait
	self.gatherX, self.gatherZ = nil, nil ---@type number?, number? where the army gathers (order 42), in that phase
	--the last count of the army, where it is, at the line, at a target and at an attack (readAt)
	self.READS = { here = { at = "here" }, line = { at = "line" } } ---@type table<string, table>
	self.READS.target, self.READS.attack = { at = "target" }, { at = "attack" }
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
	local COUNTS = LINE and LINE.PHASE or MilitaryTM.NewCounts()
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
	self.phase, self.phaseFrame = phase, frame
	for name in pairs(COUNTS) do
		COUNTS[name] = 0
	end
end

--what the army does, at the end of its turn (turnLines), its lines known: a push with nobody ends, and so does the
--stand back; a push with no builder ends (pushNoBuilder), one gathers, starts or votes again (pushStart), after the calls
--of the builders (turnCalls, order 90)
function TacticTM:armyTurn(frame)
	local ARMY = self.ai.militarytm.LINES[FRONT_KEY]
	if self.PUSH and not ARMY then --order 57-bis: nobody goes there
		self:pushEnd(nil, "dead", frame, 0)
	end
	if not ARMY then
		self.fight = false
		if self.phase == "retreat" then
			self:newPhase("line", nil, frame)
		end
		--order 86: an army with no unit does not stand back; with its units on a leak it still has them
		if self.behind and not self.ai.militarytm:ArmyOnLeak() then
			self:armyTo(nil, self.phase, false, "vuoto", frame, 0)
		end
	end
	self:pushNoBuilder(frame)
	self:turnCalls(frame)
	self:pushStart(frame)
	self:callLines(frame)
	self:boldnessLine(frame)
end

function TacticTM:armyReturns(LINE, frame) --the army back from a push: until its middle is behind the line (order 88)
	if self.phase == "retreat" and not self:Beyond(LINE.x, LINE.z) then
		self:newPhase("line", LINE, frame)
	end
end

--the army goes to phase, behind the line or not, why (vantaggio, svantaggio, vuoto, t2, meta): its units to their
--new places at once; a line frontline "from=line to=back why=svantaggio units=20 estimate=0.62" (State) and the count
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

--the count of the army of LINE at x, z (see the top), kept in READS by at: here, line, target, attack; at a target no fight
--was: the exchange is 1
function TacticTM:readAt(at, LINE, x, z)
	local READ, controlam, force = self.READS[at], self.ai.controlam, 0
	for n = 1, LINE.count do
		force = force + MilitaryTM.FightMetal(LINE.MEMBERS[n].UNIT)
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	READ.x, READ.z = x, z
	READ.localRatio, READ.ours, READ.theirs = controlam:LocalRatio(x, z, self.teamId, force)
	READ.killed, READ.lost = LINE.foeKilled, LINE.foeLost
	READ.exchange = 1
	if at ~= "target" and READ.theirs > 0 then
		READ.exchange = (READ.theirs + READ.killed) / (READ.theirs + READ.lost)
	end
	READ.edge = READ.localRatio * READ.exchange
	READ.advance = i and controlam:Advance(i) or 0
	READ.caution = 1 - controlam:BoldNow(self.teamId)
	READ.holdRatio = 2 * READ.advance * READ.caution
	return READ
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

function TacticTM:readLine(LINE) --at the cell of the section with the most enemy on it, the first if none; nil without
	local controlam, most, at = self.ai.controlam, 0, 1
	local XS, ZS, cells = self:Line()
	for k = 1, cells do
		local theirs = controlam:FoesAt(XS[k], ZS[k])
		if theirs > most then
			most, at = theirs, k
		end
	end
	return cells > 0 and self:readAt("line", LINE, XS[at], ZS[at]) or nil
end

--the army on the line answers the attack of BLOB: with edge over twice holdRatio there; then it goes on till it leaves
--(armyFight) or the fight is over. A line attack event=go
function TacticTM:Answers(LINE, BLOB)
	if not LINE.ANSWERED[BLOB.id] then
		local READ = self:readAt("attack", LINE, BLOB.POS.x, BLOB.POS.z)
		if READ.edge <= 2 * READ.holdRatio then
			return false
		end
		LINE.ANSWERED[BLOB.id] = true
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
	LINE.PHASE.fights = LINE.PHASE.fights + (self.fight and 1 or 0)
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
		self:fightAt(LINE, READ)
		if READ.edge >= READ.holdRatio then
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
	if self.behind then
		if not READ or READ.edge <= 2 * READ.holdRatio then
			return false
		end
		self:armyTo(LINE, self.phase, false, "vantaggio", frame, READ.edge, READ)
		return true
	elseif READ and READ.edge < READ.holdRatio then
		if LINE.fighting then
			militarytm:endLineFight(LINE, "back", frame)
		end
		self:armyTo(LINE, self.phase, true, "svantaggio", frame, READ.edge, READ)
		return true
	elseif not LINE.fighting then
		return false
	end
	READ = self:readHere(LINE, true)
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
--atX=1200 atZ=800 theirs=2200 atOurs=1760 foeKilled=300 foeLost=120" (99 for huge)
function TacticTM:readText(READ)
	if not DebugGM.BLACKBOX or not READ.edge then --not read yet
		return ""
	end
	return string.format(
		" localRatio=%.2f exchange=%.2f edge=%.2f advance=%.2f caution=%.2f holdRatio=%.2f at=%s atX=%d atZ=%d"
			.. " theirs=%d atOurs=%d foeKilled=%d foeLost=%d",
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
		READ.killed,
		READ.lost
	)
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
	local army = 0
	for _, SQUAD in ipairs(self.ai.militarytm.SQUADS) do
		army = army + SQUAD.force
	end
	return army > 0 and army >= BANZAI_ARMY * self:EnemyArmyPerTeam()
end

-- the push

--order 57-bis: the push arrived, something still to build there (pushSpot, pushGeo, pushTowerX: pushNeeds) and no
--builder may take it (pushBuilder, order 62: the same check as at the start): the push ends (nobuilder), and the next
--target is another cell (pushSkip)
function TacticTM:pushNoBuilder(frame)
	local T = self.phase == "arrive" and self.PUSH
	if not T or not (self.pushSpot or self.pushGeo or self.pushTowerX) or self:pushBuilder() then
		return
	end
	local x, z = self:pushPoint(T.x, T.z)
	if x ~= T.x or z ~= T.z then --order 95: the army is on the tower that covers it, nobody builds there yet
		return
	end
	self.pushSkip = T.i
	self:pushEnd(self.ai.militarytm.LINES[FRONT_KEY], "nobuilder", frame, 0)
end

--what is still to build at the target T (order 67): the first spot of it free or of the enemy, not ours nor promised
--(pushSpot); else the first geo so (pushGeo); else the point of its breach or choke while no tower of ours covers it,
--built or under way or that a builder goes to make (pushTowerX, pushTowerZ; a choke for its whole width: chokeCover).
--Nothing of a call (order 90): who made it builds
function TacticTM:pushNeeds(T)
	local buildingstm, ecoam = self.ai.buildingstm, self.ai.ecoam
	self.pushSpot, self.pushGeo, self.pushTowerX, self.pushTowerZ = nil, nil, nil, nil
	if T.call then
		return
	end
	for n = 1, T.spotCount do
		local k = T.SPOTS[n]
		local state = ecoam:SpotState(buildingstm.SPOTS[k])
		if not self.pushSpot and buildingstm.SPOT_STATE[k] == 0 and (state == "free" or state == "enemy") then
			self.pushSpot = k
		end
	end
	for n = 1, T.geoCount do
		local g = T.GEOS[n]
		local state = ecoam:SpotState(buildingstm.GEOS[g])
		if not self.pushGeo and buildingstm.GEO_STATE[g] == 0 and (state == "free" or state == "enemy") then
			self.pushGeo = g
		end
	end
	if T.breach > 0 then
		local x, z = T.centreX, T.centreZ
		if not self.ai.alliesam:Covered(self.teamId, "G", x, z) then
			self.pushTowerX, self.pushTowerZ = x, z
		end
	elseif T.choke > 0 and self:chokeCover(T, false) < T.chokeWidth then
		self.pushTowerX, self.pushTowerZ = T.chokeX, T.chokeZ
	end
end

--the width of the choke of T that our towers of the ground cover from its neck, 2 * range each (finished only with
--finished)
function TacticTM:chokeCover(T, finished)
	local width = 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		local range = CARD.UNIT.RANGE.G
		local near = CARD.x
			and range > 0
			and Toolbox.DistanceSquared(CARD.x, CARD.z, T.chokeX, T.chokeZ) <= range * range
		if near and (CARD.finished or not finished) then
			width = width + 2 * range
		end
	end
	return width
end

--an enemy builder: mobile, not a plane, a commander, con or engineer
local function isBuilder(UNIT)
	local category = UNIT.category
	return not UNIT.isImmobile
		and UNIT.mtype ~= "air"
		and (category == "commander" or category == "con" or category == "engineer")
end

--the target T is done (order 67, pandaro: «preso» by kind): every spot ours with its tower (pushDone) or taken by an
--ally; every geo ours finished and covered, or taken; the breach covered by a tower of ours finished; the choke for its
--whole width (chokeCover); no enemy building known left in the cell; no enemy builder known in it
function TacticTM:pushFinished(T)
	local buildingstm, ecoam, alliesam = self.ai.buildingstm, self.ai.ecoam, self.ai.alliesam
	for n = 1, T.spotCount do
		local k = T.SPOTS[n]
		local state = ecoam:SpotState(buildingstm.SPOTS[k])
		local taken = buildingstm.SPOT_STATE[k] == 0 and state ~= "free" and state ~= "enemy"
		if not taken and not self:pushDone(k) then
			return false
		end
	end
	for n = 1, T.geoCount do
		local g = T.GEOS[n]
		local spot, id = buildingstm.GEOS[g], buildingstm.GEO_STATE[g]
		local state = ecoam:SpotState(spot)
		local CARD = id > 0 and alliesam:Unit(id)
		local built = CARD and CARD.finished and alliesam:TeamCovers(self.teamId, "G", spot.x, spot.z, true)
		if not built and not (id == 0 and state ~= "free" and state ~= "enemy") then
			return false
		end
	end
	if T.breach > 0 and not alliesam:TeamCovers(self.teamId, "G", T.centreX, T.centreZ, true) then
		return false
	elseif T.choke > 0 and self:chokeCover(T, true) < T.chokeWidth then
		return false
	end
	local enemyam = self.ai.enemyam
	for _, BUILDING in pairs(enemyam.STATICS or NO_BUILDERS) do
		if BUILDING.INDEX == T.i then
			return false
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST or NO_BUILDERS) do
		local UNIT = ENEMY.UNIT
		if ENEMY.INDEX == T.i and type(UNIT) == "table" and isBuilder(UNIT) then
			return false
		end
	end
	return true
end

--the target of the push if it still is one, else nil (order 67): it ends when it is done (pushFinished: done), the army
--would lose there (targetLost: exit, order 102) or our advanced lab starts (t2, order 59). Our lab of level 3 under way
--ends it no more (pandaro, 24 December; it did from order 72). A call (order 90): when its order is over (callOver), done
--or nobuilder; it keeps its target on the march too. While it advances a cell that comes in sight may take the place of
--the target, that one lost or not (marchVote). What is still to build there (pushNeeds) at every look
function TacticTM:pushKeep()
	local T = self.PUSH
	if not T then
		return nil
	end
	local LINE = self.ai.militarytm.LINES[FRONT_KEY]
	local here, t2 = LINE ~= nil and LINE.count > 0, self.ai.labstm:Input("t2Building") > 0
	if here and not t2 and not T.call and self.phase == "advance" then
		local best, vote = self:marchVote(LINE)
		if best then
			self:pushSwitch(LINE, best, vote, spGetGameFrame())
			return T
		end
	end
	local over = T.call and self:callOver(T.call)
	local done = not T.call and (self.phase == "arrive" or not T.empty) and self:pushFinished(T)
	local event = (over and over ~= "done" and "nobuilder")
		or ((over or done) and "done")
		or (here and self:targetLost(LINE, T) and "exit")
		or (t2 and "t2")
		or nil
	if event then
		self:pushEnd(LINE, event, spGetGameFrame(), T.targetRatio or 0)
		return nil
	end
	self:pushNeeds(T)
	return T
end

function TacticTM:targetLost(LINE, T) --localRatio at the target of the push under holdRatio, by the signals of now
	self.ai.controlam:MakeBold(self.teamId, spGetGameFrame())
	local READ = self:readAt("target", LINE, T.centreX, T.centreZ)
	T.targetRatio = READ.localRatio
	return READ.localRatio < READ.holdRatio
end

--the push builds there (order 67): its target, or the one of the gather, has a spot, a geo, the breach or a choke
--(TargetBuilds): its expander goes with it (BuildersTM:pushRepair); not with a call (order 90), who builds is there
function TacticTM:PushBuilds()
	local T = self.PUSH or self.phase == "gather" and self.GATHER
	return T ~= nil and not T.call and TacticTM.TargetBuilds(T)
end

--our extractor is finished on the spot k, and a tower of ours finished covers it, or none comes (none under way, none
--that a builder goes to make: AlliesAM:Covered, none of a pair still to make: BuildersTM:PairPending)
function TacticTM:pushDone(k)
	local buildingstm, alliesam, builderstm = self.ai.buildingstm, self.ai.alliesam, self.ai.builderstm
	local _, _, finished = buildingstm:Extractor(k)
	if not finished then
		return false
	end
	local x, z = buildingstm:SpotAt(k)
	if alliesam:TeamCovers(self.teamId, "G", x, z, true) then
		return true
	end
	local coming = alliesam:Covered(self.teamId, "G", x, z) or builderstm.PairPending and builderstm:PairPending(-k)
	return not coming
end

--an enemy tower known covers the spot k, for the builder of the faction (EnemyAM:TowersAt)
function TacticTM:towerOn(k)
	local x, z = self.ai.buildingstm:SpotAt(k)
	return self.ai.enemyam:TowersAt(x, z, self.ai.builderstm.BUILDER) > 0
end

--where the group of the push goes (order 56, pandaro: it destroys first the towers that cover its point): the enemy
--tower known closest to x, z of those that cover it (EnemyAM:TowerOver), x, z with none, with one that cannot be reached
--by land, or with only guns that cover our base too: the estimate, made at the target, says nothing of what is around
--those. The point of the target: its spot,
--else its geo, else the neck of its choke, else the centre of its cell (order 67: for the builders it stays in the cell)
function TacticTM:pushPoint(x, z)
	local FACTION = self.ai.builderstm.FACTION ---@type table?
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	local TOWER = UNIT and self.ai.enemyam:TowerOver(x, z, self.ai.alliesam:Base(self.teamId))
	local POS = TOWER and TOWER.POS
	if POS and self.ai.mapgm:Reachable(UNIT.mtype, x, z, POS.x, POS.z) then
		return POS.x, POS.z
	end
	return x, z
end

--the longest range on the ground of the enemy towers known that cover a cell of our section of the line, or the target of
--the push or of its gather (order 103, 5, pandaro); nil with none. Once a frame
function TacticTM:TowerReach()
	local frame = spGetGameFrame()
	if self.towerFrame == frame then
		return self.towerReach
	end
	self.towerFrame, self.towerReach = frame, nil
	local T = self.PUSH or self.phase == "gather" and self.GATHER
	local XS, ZS, count = self:Line()
	for _, TOWER in pairs(self.ai.enemyam.STATICS) do
		local range, POS = TOWER.UNIT.RANGE.G, TOWER.POS
		if TOWER.UNIT.THREAT.G > 0 and range > (self.towerReach or 0) then
			local covers = T and Toolbox.DistanceSquared(POS.x, POS.z, T.x, T.z) <= range * range
			for n = 1, covers and 0 or count do
				if Toolbox.DistanceSquared(POS.x, POS.z, XS[n], ZS[n]) <= range * range then
					covers = true
					break
				end
			end
			self.towerReach = covers and range or self.towerReach
		end
	end
	return self.towerReach
end

--the unit is an artillery now: it shoots farther than the towers that cover the line or the target (TowerReach)
function TacticTM:Artillery(UNIT)
	return UNIT.artilleryRange > (self:TowerReach() or math.huge)
end

--the push arrives at its target T (linePush). Order 53 (pandaro): its point is a point of our line, not of the allies'
--(SignalsAM:PushAt), until the push ends, only where it builds (order 67: the line moves only with what we build): the
--expander of the push builds there, the towers vote on the new line
function TacticTM:pushArrives(T, LINE, frame)
	self:newPhase("arrive", LINE, frame)
	if TacticTM.TargetBuilds(T) then
		self.ai.signalsam:PushAt(self.teamId, T.x, T.z)
	end
end

--the push ends: the target falls, and its point is no longer a point of the line (order 53); the army back on the line
--(order 59): its fight ends, all go by MOVE to their places, the called too; a line push (of the army, if any). It is on
--the line, whatever ended the push (order 103): if it stays there says the line, not where it was (armyFight); its units come back together
--(retreat, order 88)
function TacticTM:pushEnd(LINE, event, frame, estimate, quiet)
	local T = self.PUSH
	if not T then
		return
	end
	local ARMY = self.ai.militarytm:armyLeaves(frame)
	local READ = ARMY and ARMY.count > 0 and self:readHere(ARMY) or nil
	local phase = ARMY and self:Beyond(ARMY.x, ARMY.z) and "retreat" or "line"
	if self.phase == "arrive" then
		self.ai.signalsam:PushAt(self.teamId, nil, nil)
	end
	local leave = event == "leave" or event == "exit"
	local why = (leave and "svantaggio") or (event == "t2" and "t2") or "meta"
	self:armyTo(ARMY, phase, false, why, frame, READ and READ.edge or estimate, READ)
	self.PUSH = nil
	self.pushSpot, self.pushGeo, self.pushTowerX, self.pushTowerZ = nil, nil, nil, nil
	self:DrawPush(nil) --DA CANCELLARE
	if quiet then --its line already written
		return
	elseif LINE then
		self:pushLine(LINE, T, event, frame, estimate)
	else
		self:pushText(T, event, frame, 0, 0, 0, 0, estimate)
	end
end

--GATHER_SHARE of the units of the line are near x, z (unitsNear, order 42), within GATHER_REACH; with row (the gather,
--order 95) as far as the places of that share in a row whose middle is there, if farther: over 20 units
function TacticTM:gathered(LINE, x, z, row)
	local share, reach = GATHER_SHARE * LINE.count, MilitaryTM.GATHER_REACH
	if row then
		reach = math.max(reach, share * MilitaryTM.LINE_SPACING / 2 + MilitaryTM.LINE_MOVE)
	end
	return LINE.count > 0 and self.ai.militarytm:unitsNear(LINE, x, z, reach) >= share
end

--the army starts a push (order 53): no push going, units in the army (one is enough), nothing that blocks it
--(pushBlock), a target by the vote (pushVote, order 67). First it gathers (order 42) at the cell of the section closest
--to the point of the target (gatherX, gatherZ; a line push gather), and goes once GATHER_SHARE of its units are within
--GATHER_REACH of it. While it gathers the vote is made again at every turn: another target
--that wins takes its place, with its gather point; none, or what gatherFalls says, and
--the gather falls (a line push cancel). After the start the target changes only on the march (marchVote). The army goes there whole
--(push); the units out after it wait on the line (JOIN_KEY, order 88). While none goes nor gathers, a line pushwait with the
--first reason that stops it (pushWait); a line pushvote at every choice of the target (pushVoteLine)
function TacticTM:pushStart(frame)
	local militarytm = self.ai.militarytm
	if self.PUSH then
		self:pushHold(frame)
		return
	end
	local LINE = militarytm.LINES[FRONT_KEY]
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
		elseif best.i ~= self.GATHER.i or best.call ~= self.GATHER.call then
			self:gatherAt(best)
			self:pushVoteLine("switch", frame)
		end
	end
	if self.phase ~= "gather" and not self:gatherStart(LINE, count, frame) then
		return
	end
	if not self:gathered(LINE, self.gatherX, self.gatherZ, true) then
		return
	end
	local T = self:targetOf(self:raceAt(self.GATHER.i), self.PUSH_TARGET) --as it is in the vote of now
	self:DrawPush(LINE.x or self.gatherX, LINE.z or self.gatherZ, T.x, T.z) --DA CANCELLARE
	self.PUSH, self.pushSkip = T, nil
	self:pushNeeds(T)
	militarytm:armyOut(LINE, self:pushPoint(T.x, T.z))
	self:targetWins(LINE, T) --its count, for the lines
	self:armyTo(LINE, "advance", false, "vantaggio", frame, T.targetRatio, self.READS.target)
	local seen = militarytm.pushScoutState == "arrived" and "yes"
		or militarytm.pushScoutState == "going" and "no"
		or militarytm.pushScoutState
	local towers = self.ai.enemyam:TowersAt(T.x, T.z)
	local extra = string.format(" scout=%s towers=%d", seen, towers) .. self:readText(self.READS.target)
	self:pushText(T, "start", frame, LINE.count, LINE.force, 0, 0, T.targetRatio, nil, extra)
	self:pushVoteLine("start", frame)
	self:marchStart()
	if T.call then
		T.call.pushed = true
		self:callLine(T.call, "taken", frame, "")
	end
end

--the hold (order 72, pandaro: the push arrived and held stayed 8 minutes with no take and no vote, 71-guarda): the
--push arrived votes again at every turn, its target in the race (pushVote); another cell that the army wins with a vote
--higher than the one of the target is the new target (pushSwitch), any one if there is nothing to do at the target
--(empty). Never with a building of ours under way on the
--target (pushBuilding: «it does not leave the towers half made»), nor from a call (order 90: it ends with its order)
function TacticTM:pushHold(frame)
	local T, LINE = self.PUSH, self.ai.militarytm.LINES[FRONT_KEY]
	if not (T and self.phase == "arrive" and LINE and LINE.count > 0) or T.call or self:pushBuilding(T) then
		return
	end
	local _, best = self:pushVote(LINE)
	local CURRENT = self:raceAt(T.i)
	if best and best ~= CURRENT and (T.empty or not CURRENT or best.vote > CURRENT.vote) then
		self:pushSwitch(LINE, best, CURRENT and CURRENT.vote or 0, frame)
	end
end

--a building of ours under way in the cell of the target, or in the one of its choke point (order 72)
function TacticTM:pushBuilding(T)
	local grid = self.ai.gridgm
	local choke = T.choke > 0 and T.chokeX and grid:RawPosToIndex(T.chokeX, T.chokeZ) or nil
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "UNFINISHED")) do
		if CARD.INDEX and (CARD.INDEX == T.i or CARD.INDEX == choke) then
			return true
		end
	end
	return false
end

--the push goes to the target best from where the army is (order 72): no gather, no step back to the line; it is not
--arrived any more, what is still to build is the one of the new target, its units take their new places. A line push
--event=switch of the new target, with " from=812 to=845 voteFrom=0.62 voteTo=0.80" (the cells and the votes) and
--the metal killed and lost of the old one; a line pushvote event=switch
function TacticTM:pushSwitch(LINE, best, voteFrom, frame)
	local T = self.PUSH ---@type table
	local from = T.i
	if self.phase == "arrive" then
		self:newPhase("advance", LINE, frame)
		self.ai.signalsam:PushAt(self.teamId, nil, nil)
	end
	self:targetOf(best, T)
	self:pushNeeds(T)
	self:DrawPush(LINE.x, LINE.z, T.x, T.z) --DA CANCELLARE
	if DebugGM.BLACKBOX then
		local extra = string.format(" from=%d to=%d voteFrom=%.2f voteTo=%.2f", from, T.i, voteFrom, T.vote)
		self:pushText(
			T,
			"switch",
			frame,
			LINE.count,
			LINE.force,
			LINE.killedAll,
			LINE.lostAll,
			T.targetRatio,
			nil,
			extra
		)
	end
	self.ai.militarytm:armyOut(LINE, self:pushPoint(T.x, T.z)) --after its line: the metal is of the old target
	self:pushVoteLine("switch", frame)
end

--what keeps the army from a push and from its gather (order 59), nil if nothing: behind the line (back), a fight on it
--(hold: Holds), our advanced lab being built (t2), the army on its way back from a push (rientro) or not together
--(sparsi: order 88). Our lab of level 3 being built keeps it no more (pandaro, 24 December; it did from order 72). No
--builder for a target where it builds: the vote (order 67)
function TacticTM:pushBlock()
	return (self.behind and "back")
		or (self:Holds() and "hold")
		or (self.ai.labstm:Input("t2Building") > 0 and "t2")
		or (self.phase == "retreat" and "rientro")
		or (self:armySparse() and "sparsi")
		or nil
end

--under GATHER_SHARE of the metal of the army of the ground (armyMetal) is of the army of the line (order 88)
function TacticTM:armySparse()
	local militarytm = self.ai.militarytm
	local LINE = militarytm.LINES[FRONT_KEY]
	return (LINE and LINE.force or 0) < GATHER_SHARE * militarytm:armyMetal()
end

--a builder may take the spot of a push (order 62, pandaro: one check, at the start and at the arrival): the expander of
--the push (BuildersTM.pushExpanderID), or an expander of level 1 ready and not fled; the commander, not fled, only
--without a builder of level 1 alive
function TacticTM:pushBuilder()
	local builderstm = self.ai.builderstm
	if not builderstm then
		return false
	elseif builderstm.pushExpanderID then
		return true
	end
	local commander, t1 = false, false
	for _, builder in ipairs(builderstm.LIST) do
		if builder.isCommander then
			commander = builder.ready and not self.ai.alliesam:Fled(builder.id)
		elseif not LotsGM.IsAdvanced(builder.UNIT) then
			t1 = true
			if builder.post == "expansion" and builder.ready and not self.ai.alliesam:Fled(builder.id) then
				return true
			end
		end
	end
	return commander and not t1
end

--the gather goes to the cell T of the race: its target is kept in GATHER, its point at the cell of the section
--closest to the point of T (gatherX, gatherZ)
function TacticTM:gatherAt(T)
	local G = self:targetOf(T, self.GATHER)
	local x, z = self:ClosestFront(G.x, G.z)
	self.gatherX, self.gatherZ = x or G.x, z or G.z
	return G
end

--a gather starts, if nothing stops it: true if so; else a line pushwait with the first reason (nofront, back, hold,
--t2, rientro, sparsi, nocell: no cell in the race, estimate: the army wins none, nobuilder: only where it builds and no
--builder)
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
	local G = self:gatherAt(best)
	self.waitReason = nil
	self.ai.militarytm:sendPushScout(G.x, G.z, frame)
	self:pushText(G, "gather", frame, count, LINE.force, 0, 0, G.targetRatio)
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

--back units of the push went to a leak in the base, of its count units and metal, left stay (interceptRecall): a line push
--recall; the push, or the gather, ends with none left
function TacticTM:pushRecalled(back, left, count, metal, frame)
	local T = self.PUSH or self.GATHER
	if DebugGM.BLACKBOX then
		self:pushText(T, "recall", frame, count, metal, 0, 0, 0, nil, string.format(" back=%d left=%d", back, left))
	end
	if left > 0 then
		return
	elseif self.PUSH then
		self:pushEnd(nil, "recall", frame, 0, true)
	else
		self:newPhase("line", nil, frame)
	end
end

-- the lines of the black box

--"[SGO bb] <frame> <team> pushwait why=estimate units=23 fighting=yes cells=312 estimate=1.40": the reason, the units of
--the front line, the line in a fight, the cells voted (0: none, or another reason stops it before the vote) and the
--targetRatio of the first of them. Of back, and hold, what keeps the army there: the count at the line (readText)
function TacticTM:pushWait(reason, frame, LINE, cells, estimate)
	self.waitReason, self.waitFrame = reason, frame
	local fighting = LINE and LINE.fighting and "yes" or "no"
	local text = "why=%s units=%d fighting=%s cells=%d estimate=%.2f"
	local count = LINE and LINE.count or 0
	estimate = math.min(estimate, 99) --huge with no enemy at the spot: string.format refuses inf
	local line = string.format(text, reason, count, fighting, cells, estimate)
	if reason == "back" or reason == "hold" then
		line = line .. self:readText(self.READS.line)
	end
	DebugGM.BB(frame, self.teamId, "pushwait", line)
end

--"[SGO bb] <frame> <team> boldness mex=0.50 advantage=0.40 area=0.30 cover=0.60 tech=0.00 boldness=0.36
--mexq=1.00 areaq=1.00 allymexq=1.00 allyareaq=1.00 tower=620" (TowerReach, 0 with none) once a minute (order 67): the
--signals of the boldness; the quotas of the team and of the alliance of mex and area (order 83). The signals are made
--again here for the game too (BoldNow): with the black box off only the line is not written
function TacticTM:boldnessLine(frame)
	if frame < (self.boldLineFrame or -math.huge) + Toolbox.MINUTE then
		return
	end
	self.boldLineFrame = frame --its own minute: the vote makes the boldness too (MakeBold)
	local controlam = self.ai.controlam
	local B = controlam:MakeBold(self.teamId, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local text = "mex=%.2f advantage=%.2f area=%.2f cover=%.2f tech=%.2f boldness=%.2f"
		.. " mexq=%.2f areaq=%.2f allymexq=%.2f allyareaq=%.2f tower=%d"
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
		B.allyAreaQ,
		self:TowerReach() or 0
	)
	DebugGM.BB(frame, self.teamId, "boldness", line)
end

--"[SGO bb] <frame> <team> push spot=12 x=3000 z=2500 event=leave units=9 metal=1200 killed=800 lost=450
--estimate=0.35 repair=2 cell=812 kind=mex+enemy call=- end=exit": the first spot of the target (0 with none) and its point,
--the units and their metal, the metal of the enemies killed in its fights and of its units dead (order 53; 0 for a
--gather or a cancel), the estimate (of a gather, a start, a cancel or an end: localRatio there times the trust, else 0),
--the units that repair; a cancel ends with why=<reason> (gatherFalls, pushVote). Order 67: the cell and the kinds of
--the target, and at its end why (end: finished, exit, t2, dead, nobuilder, recall). Order 90: the builder that
--called it (- if none)
function TacticTM:pushLine(LINE, T, event, frame, estimate)
	local READ = event == "exit" and self.READS.target or event == "leave" and self.READS.here or nil
	local extra = READ and self:readText(READ) or nil
	self:pushText(T, event, frame, LINE.count, LINE.force, LINE.killedAll, LINE.lostAll, estimate, nil, extra)
end

local END_OF = { done = "finished", leave = "exit", exit = "exit", t2 = "t2", dead = "dead" }
END_OF.nobuilder, END_OF.recall = "nobuilder", "recall"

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
	line = line .. string.format(" cell=%d kind=%s call=%s", T.i, T.kind, T.call and T.call.id or "-")
	line = END_OF[event] and line .. " end=" .. END_OF[event] or line
	DebugGM.BB(frame, self.teamId, "push", line)
end

--the target of the push in the line linefight (order 59): its first spot, else its cell (order 67)
function TacticTM:pushPost()
	local T = self.PUSH ---@type table
	return T.spotCount > 0 and T.SPOTS[1] or T.i
end

-- who may pass the line

--the unit may go beyond the line to x, z: a plane; a scout, one that goes to see a leak too (scoutLeak: from its own
--side of it); the army that pushes, of one unit too; a rez or a radar behind it (rezBehind, radarBehind); who comes back from a push, only to a point no farther ahead than where it is
--(waitPlace: all together); a called unit, only to the place given beyond the line (arcPlaces). Never a wounded unit
function TacticTM:mayPass(behaviour, x, z)
	if behaviour.UNIT.mtype == "air" or behaviour.isScout then
		return true
	elseif behaviour.wounded then
		return false
	elseif self:Out() then
		return behaviour.post == FRONT_KEY or behaviour.support and behaviour.pushX ~= nil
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
--(Answers)
function TacticTM:MayCallOut(LINE, BLOB)
	return LINE.anchor == FRONT_KEY and self.phase == "line" and not self.behind and self.ai.enemyam:HitsOurs(BLOB)
end

--where the unit may go that wants to go to x, z: there, and true; beyond the line (TacticTM:Beyond), if it may not
--pass (mayPass), the same point brought back onto the line along its way, and false. Nobody (nil: the post of a leak)
--never passes. LINE: x, z is a place of its line on the arc of a fight: beyond the line only in the push (else see
--MayCallOut), and there (1b, the reviewer: who runs away is not followed) no farther from the target of the push than the
--middle of the army, or than the reach of the line, or its own range (an artillery, not in that reach). The last
--who asks is MilitaryB, before it gives an order (gate)
function TacticTM:MayGo(behaviour, x, z, LINE)
	local T = LINE and LINE.anchor == FRONT_KEY and self:Out() and self.PUSH
	local far = false
	if T then
		local reach = math.max(LINE.reach, behaviour.UNIT.maxRange or 0)
		local most = math.max(Toolbox.Distance(LINE.x, LINE.z, T.x, T.z), reach)
		far = Toolbox.Distance(x, z, T.x, T.z) > most
	end
	if not self:Beyond(x, z) then
		return x, z, not far
	elseif T and not far or not LINE and behaviour and self:mayPass(behaviour, x, z) then
		return x, z, true
	end
	local ahead = self:Ahead(x, z)
	return x - ahead * self.wayX, z - ahead * self.wayZ, false
end
