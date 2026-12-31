shard_include("builders_b")

--the commander (order 49, pandaro): a BuildersB (its orders and events), here only what it does after the opening; what
--it chooses is in CommanderTM (order 94).
--Order 64 (pandaro): the commander is managed only here and in CommanderTM; the other modules give it no job, they answer
--the questions of the two
--(the push and its estimate: TacticTM:PushAdvantage; the army; the level of the enemy army: EnemyAM:ArmyLevel, T3Seen; the T2 of the extractors and of the economy: BuildersTM.t2Mex, t2Eco). Order 65 (pandaro): it never leaves a job half done: a change of
--step, or of following the push, waits while a building of its own is under way (busy); only its flight leaves it.
--Block 2 (pandaro): to follow the T2 of the extractors it does not leave a building it took either, not begun yet
--(taken). Free, it looks at its step before its next job
--(CommanderTM:Job). Its steps
--(chosen by CommanderTM:NextStep), with a line commander at every change:
--1 expander: the next extractor (BuildersTM:expanderMex, PlacementTM:frontMex: of the ones it
--may take, by the rule drawn for the team: the closest, or toward the enemy). Order 87 (pandaro: «put the limits
--back»): only before the middle (ControlAM:Advance of the spot under 0.5, as
--commanderPoints); with none it stays here: the towers of the line (frontNano, frontTower). Order 87: for
--home (4) and for the T2 of the extractors (3) as from any other step
--2 front: no rule of NextStep leads here (order 124); its place with the army (CommanderTM:ArmyPlace), by FIGHT; its jobs only in the area of the army from there
--(its radius), the first it can do (CommanderTM:armyJob): an LLT by the vote, only the cells of the area
--(CommanderTM:armyTower); the nano turret of the line in the area (BuildersTM:frontNano); the radar of RadarPlaces. Never past the
--line (TacticTM:BehindLine) but when it follows a push: it follows one only by itself (pushTurn), with the army in
--advantage (the estimate at the spot of the push over the one of its start), no enemy unit of level 2 in the field,
--and safe at its place (ControlAM:StayRatio); then its place and its jobs never farther from our base than the middle
--of the army (ArmyPlace, MayWork). Out of a push it does not follow: it waits at the cell of its section of the line
--closest to it
--3 t2mex: it follows the T2 of the extractors (BuildersTM.t2Mex) while it leads (it has a job: BuildersTM:leads; block
--2, pandaro: not beside one with no job), when that one makes an antiair tower too; a breach
--of the line is of the other builders and of the army (order 108, pandaro); with none to follow any more back to 1 (order 87, the reviewer)
--4 home: the jobs of the eco in the base, as when it flees home (BuildersTM:limitOf home), from the first enemy unit of
--level 3 seen (EnemyAM:T3Seen) to the end of the match, while there is no T2 of the economy to follow (6). Order 68 (pandaro): no more home with the army back: at the front,
--with the army back it makes an LLT on its line once a retreat (CommanderTM:stepTower, order 88), behind the army at
--its place as always.
--5 t2lab (pandaro, 26 December 2026): with no T2 of the extractors yet, from when a builder of ours takes the advanced
--lab: it guards that builder, then the lab, till its first advanced builder is out, that is the T2 of the extractors (3);
--it does nothing else, and leaves a building it took but has not begun (busy). The builder dead or gone before the yard,
--back to the step it had (CommanderTM:t2LabWork)
--6 t2eco (order 124, pandaro): from the first enemy unit of level 3 seen to the end of the match it follows the T2 of the
--economy, the one in the base (BuildersTM.t2Eco), with a job or not; that one gone, the next one, or home (4)
--With no lab of ours at all it leaves its steps only if no builder can make it: the opening is open again (S8).
--A point of the front line of its team as expander (CommanderTM:LinePoint, TacticTM:makeLine).
--It flees (CommanderTM:Flees; order 116, pandaro) when the enemies near are worth its strength or more (ControlAM:Strength:
--it alone, by its health; order 132, pandaro: one that comes closer counts with 10 seconds of its way, one that stands
--still or goes away only by its range), or with less than a third of its health. Where (CommanderTM:Flee; order 87, pandaro: the units are
--its defence), by the distance from the middle of the base, its own and that of the middle of the army (CommanderTM:ArmyMiddle): with the army
--ahead of it it goes home, and nobody is called (order 112, pandaro);
--with the army behind it it goes into the middle of the army, and stops there; with none, home. With less than a third
--of its health home, always, also when it is in the army or on its way there (order 132, pandaro). By the road with the
--least threat (BuildersB:order, order 95). In the army, with no
--known enemy that may fire where it stands (ControlAM:RatioAt nil) and its health not full, home to be repaired
--(CommanderTM:fleeArmy).
--Stopped, in the army or at home, it hides (fleeTurn, order 87, pandaro): cloaked till the flight is over, only with an
--energy income of the team of CLOAK_INCOME (commander_tm.lua) or more, and at once no more under it or with the energy over, not again
--in that flight. Home to hide it takes no job (hidden it cannot work: the engine shows who builds); with less
--income the jobs of the base, as every builder
--The dgun (order 52, pandaro), in a turn of its own every few frames (CommanderTM:LookDgun), at any step and fleeing
--too: CommanderTM chooses the target and writes why it does not fire (dgunTarget, dgunNo), here the shot (Shoot)
CommanderB = class(BuildersB)

--the cloak of BAR (luarules/gadgets/unit_cloak.lua): it refuses CMD.CLOAK, the one of ShardUnit:Cloak
local CMD_WANT_CLOAK = GameCMD and GameCMD.WANT_CLOAK
local CLOAK, UNCLOAK = { 1 }, { 0 } ---@type number[], number[] its parameters

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetTeamResources = Spring.GetTeamResources
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitWeaponState = Spring.GetUnitWeaponState

function CommanderB:Name()
	return "CommanderB"
end

function CommanderB:internalName()
	return "commanderb"
end

function CommanderB:Init()
	--its card, with its step: made first, BuildersB.Init adds it to BuildersTM, that asks its step
	local id = self.unit:Internal():ID() ---@type integer
	self.CARD = self.ai.commandertm:Add(id, self) ---@type table read here, written by CommanderTM
	--the dgun: the shot given, for its line (dgunLine)
	self.DGUN_PARAMS = { 0, CMD.MANUALFIRE, 0, 0 } ---@type number[] of CMD.INSERT: first, the command, no option, target
	self.DGUN_REMOVE = { CMD.MANUALFIRE } ---@type integer[] of CMD.REMOVE with alt: every order of that command
	self.dgunID = nil ---@type integer? the target of the shot given
	self.dgunFrame, self.dgunSeen = 0, false ---@type integer, boolean when given, and its command or its shot seen
	self.dgunLast = 0 ---@type integer the frame it was given, or last seen firing
	self.dgunReload = 0 ---@type number the frame its dgun is loaded again, as it was when the shot was given
	self.dgunName, self.dgunMetal, self.dgunAllies, self.dgunEnergy = "", 0, 0, 0 ---@type string, number, number, number
	self.walkX, self.walkZ = nil, nil ---@type number?, number? where its last MOVE went (walkTo)
	self.walkFrame = -1 ---@type integer the orderFrame of that MOVE: another one, and an order came after it
	--order 87, of the flight: the cloak ordered on; whether the game has its order (read by CommanderTM:mayHide)
	self.hidden, self.canCloak = false, CMD_WANT_CLOAK ~= nil ---@type boolean, boolean
	BuildersB.Init(self)
	local DEF = UnitDefs[self.UNIT.defId]
	self.cloakCost = DEF and DEF.cloakCost or 0 ---@type number the energy a second of the cloak, standing
end

function CommanderB:OwnerDead() --no more a point of the front line
	self.ai.signalsam:CommanderAt(self.ai.builderstm.teamId, nil, nil)
	if self.dgunID then
		self:dgunLine(self.game:Frame())
	end
	BuildersB.OwnerDead(self)
	self.ai.commandertm:Remove(self.id)
end

--its turn (BuildersTM:Update): its flight; after the opening, out of home, its step and the push; then its point of the
--front line. The dgun has its own (CommanderTM:LookDgun)
function CommanderB:Turn(frame)
	if self.ready and self.ai.alliesam:Fled(self.id) then
		self:fleeTurn(frame)
	end
	if not self.ready then
		return
	elseif not self.ai.managementtm:OpeningOver() then
		self.ai.signalsam:CommanderAt(self.ai.builderstm.teamId, nil, nil) --open again (order 95): no point of the line
		return
	end
	if not self.ai.alliesam:Fled(self.id) then
		self:stepTurn(frame)
		self:pushTurn(frame)
	end
	self.ai.commandertm:LinePoint(self.id)
end

--order 65 (pandaro): a building of its own under way (begun, not helped nor reclaimed): it finishes it before it
--changes (see the top)
function CommanderB:busy()
	local job = self.job
	if not job or job == "assist" or job == "reclaim" then
		return false
	end
	return self.buildingID ~= nil
end

--block 2 (pandaro: it finishes the job it took): a building of its own taken, begun or not (its place promised). It
--holds it only from the step of the T2 of the extractors (stepTurn): for home, for the T2 of the economy and for the push it is as busy says
function CommanderB:taken()
	return self.key ~= nil and self.job ~= "reclaim"
end

function CommanderB:stepTurn(frame)
	local commandertm = self.ai.commandertm
	local step, why = commandertm:NextStep(self.id, frame)
	if step ~= self.CARD.step and not self:busy() and not (step == 3 and self:taken()) then
		commandertm:SetStep(self.id, frame, step, why)
		local builderstm = self.ai.builderstm
		builderstm:release(self)
		builderstm:posts(nil)
		builderstm:assign(self)
	elseif step == 5 and step == self.CARD.step and not self:busy() and commandertm:T2LabNew(self.id) then
		self.ai.builderstm:release(self)
		self.ai.builderstm:assign(self)
	elseif step == 6 and self.job == "follow" and self.leaderID ~= self.ai.builderstm.t2Eco.id then
		self:Job() --another builder has that post
	end
end

--order 64: at the front it follows the push or not (CommanderTM:MayPush); at a change it leaves its job (a job at the next turns),
--a line commanderpush; order 65: not while busy; order 90: it does not leave a building beyond the line to
--follow the push
function CommanderB:pushTurn(frame)
	local commandertm = self.ai.commandertm
	local follows, why = false, "step"
	if self.CARD.step == 2 then
		follows, why = commandertm:MayPush(self.id)
	end
	if follows ~= self.CARD.pushing and not self:busy() and not (follows and self.beyond) then
		commandertm:SetPush(self.id, frame, follows, why or "go")
		self.ai.builderstm:release(self)
		self:Wait()
	end
end

--its job after the opening, out of home (BuildersTM:assign), the one CommanderTM:Job chooses: true
function CommanderB:Job()
	return self.ai.commandertm:Job(self.id)
end

--order 64: a MOVE to x, z, not given again while it walks there (its job looked at again at every turn)
function CommanderB:walkTo(x, z, why)
	local cmdID = spGetUnitCurrentCommand(self.id)
	--the dgun in front of its MOVE, that comes after, if no other order took its place (a job); not for longer than a
	--turn, it would go after its target
	local shoots = cmdID == CMD.MANUALFIRE and self.orderFrame == self.walkFrame
	shoots = shoots and spGetGameFrame() - self.dgunFrame < Schedule.STEP
	if cmdID ~= CMD.MOVE and not shoots or self.walkX ~= x or self.walkZ ~= z then
		self.walkX, self.walkZ = x, z
		self:Move(x, z, why)
		self.walkFrame = self.orderFrame
	end
end

-- the flight (order 87, see the top)

--it leaves (BuildersTM:leave, its job released), where CommanderTM:Flee chooses: army, call, home, for the line bflee
function CommanderB:Flee()
	return self.ai.commandertm:Flee(self.id)
end

--its turn while it flees, after BuildersTM:flee
function CommanderB:fleeTurn(frame)
	if self.ai.commandertm:FleeTurn(self.id, frame) then
		self:Clear() --no more looked at for a job (BuildersTM:Update)
		self:hide(frame, true)
	end
end

function CommanderB:stopped(frame) --with no job, and its last order over
	local late = frame - self.orderFrame > BuildersTM.ORDER_GRACE
	return late and not self.job and not BuildersTM.CommandOf(self.id)
end

--the cloak on or off, one order; "[SGO bb] <frame> <team> commander unit=10 event=cloak to=army income=1200 energy=900
--x=300 z=420", "event=uncloak why=end": end (the flight over), income, energy, home (from the army home)
function CommanderB:hide(frame, on, why)
	self.hidden = on
	self.game:GiveOrder(self.id, CMD_WANT_CLOAK, on and CLOAK or UNCLOAK, 0, "1-1")
	if DebugGM.BLACKBOX then
		local x, _, z = spGetUnitPosition(self.id)
		local line = string.format(
			"unit=%d event=%s%s to=%s income=%d energy=%d x=%d z=%d",
			self.id,
			on and "cloak" or "uncloak",
			why and " why=" .. why or "",
			tostring(self.CARD.fleeStop),
			self.ai.economytm:Now("energy", "income"),
			spGetTeamResources(self.ai.id, "energy") or 0,
			x or 0,
			z or 0
		)
		DebugGM.BB(frame, self.ai.builderstm.teamId, "commander", line)
	end
end

function CommanderB:FleeOver(frame) --it is back (BuildersTM:flee): no cloak, no call
	if self.hidden then
		self:hide(frame, false, "end")
	end
	self.ai.commandertm:FleeOver(self.id)
end

-- the dgun (order 52, pandaro): the shot given; its target is of CommanderTM:dgunTarget

--the frame its dgun is loaded again: past, when it is loaded
function CommanderB:reloadFrame()
	return spGetUnitWeaponState(self.id, self.UNIT.dgunWeapon, "reloadFrame") or 0
end

--a shot given waits for its command (CMD.MANUALFIRE) to come and go, then for the shot on its way: true, no second one
--at the same enemy, until its target is dead, BuildersTM.ORDER_GRACE frames at most since it was given or last seen
--firing; then its line dgun, and false. A command that comes and goes between two looks is not seen: the dgun that loads
--again since the shot was given says that it fired. A command still there after a whole turn (Schedule.STEP) has not fired:
--it is taken away, fleeing too, and the commander goes on with the orders behind it (order 147, pandaro); true at this look
function CommanderB:Shooting(frame)
	if not self.dgunID then
		return false
	end
	local firing = spGetUnitCurrentCommand(self.id) == CMD.MANUALFIRE
	local fired = false
	if not firing and not self.dgunSeen then
		local reload = self:reloadFrame()
		fired = reload ~= self.dgunReload and reload > frame
	end
	self.dgunSeen = self.dgunSeen or firing or fired
	self.dgunLast = (firing or fired) and frame or self.dgunLast
	if firing and frame - self.dgunFrame >= Schedule.STEP then
		self.game:GiveOrder(self.id, CMD.REMOVE, self.DGUN_REMOVE, CMD.OPT_ALT, "1-1") --with alt, by its command
		self:dgunLine(frame)
		return true
	end
	--given and not come yet, or fired and still on its way
	if firing or self.ai.enemyam:Alive(self.dgunID) and frame - self.dgunLast <= BuildersTM.ORDER_GRACE then
		return true
	end
	self:dgunLine(frame)
	return false
end

--the shot at ENEMY, in front of its orders (CMD.INSERT at 0), so after it the commander goes on with them: its job, its
--place promised and its building stay. metal of the target, allies in the strip, energy: for the line dgun
function CommanderB:Shoot(ENEMY, metal, allies, energy, frame)
	self.dgunID, self.dgunSeen = ENEMY.id, false
	self.dgunFrame, self.dgunLast = frame, frame
	self.dgunReload = self:reloadFrame()
	self.dgunName, self.dgunMetal, self.dgunAllies, self.dgunEnergy = ENEMY.UNIT.name, metal, allies, energy
	self.DGUN_PARAMS[4] = ENEMY.id
	self.game:GiveOrder(self.id, CMD.INSERT, self.DGUN_PARAMS, CMD.OPT_ALT, "1-1")
end

--the line dgun of the shot given: its target, its metal, the metal of the alliance in its strip, the energy stored, the
--command or its shot seen (given) and the target dead or dying since (hit)
function CommanderB:dgunLine(frame)
	if DebugGM.BLACKBOX then
		local text = string.format(
			"unit=%d target=%d def=%s metal=%d allies=%d energy=%d given=%d hit=%d",
			self.id,
			self.dgunID,
			self.dgunName,
			self.dgunMetal,
			self.dgunAllies,
			self.dgunEnergy,
			self.dgunSeen and 1 or 0,
			spGetUnitIsDead(self.dgunID) ~= false and 1 or 0
		)
		DebugGM.BB(frame, self.ai.builderstm.teamId, "dgun", text)
	end
	self.dgunID = nil
end
