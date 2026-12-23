shard_include("builders_b")

--the commander (order 49, pandaro): a BuildersB (its orders and events), here only what it does after the opening; what
--it chooses is in CommanderTM (order 94).
--Order 64 (pandaro): the commander is managed only here and in CommanderTM; the other modules give it no job, they answer
--the questions of the two
--(the push and its estimate: TacticTM:PushAdvantage; the army; the level of the enemy army: EnemyAM:ArmyLevel; the
--open breach of the vote of the towers: StaticTM:openBreach; the T2 of the extractors: BuildersTM.t2Mex). Order 65 (pandaro): it never leaves a job half done: a change of
--step, or of following the push, waits while a building of its own is under way, or the other one of its pair of
--extractor and tower (BuildersTM:pairStart) is still to make (busy); only its flight leaves it. Its steps
--(chosen by CommanderTM:NextStep), with a line commander at every change:
--1 expander (order 51): among the free and safe extractors of its lane, of the ones ahead of it (a shorter road to the
--centre of the lane than its own; the centre, order 66 (pandaro): half way straight ahead of its start, toward the
--enemy start in front, the cell of the lane within a cell of that line that it reaches with the highest
--TacticTM:Middle, CommanderTM:laneCentre) the one with the shortest road from it; with none ahead, the one with the
--shortest road (CommanderTM:Expand); without one, the towers of the line as before (frontNano, frontTower).
--Order 87 (pandaro: «put the limits back»): only the extractors before the middle (TacticTM:FootPart of the
--spot under 0.5, as commanderPoints; with none it stays here, the towers of the line). It leaves the expansion for the front, never to come back, at an enemy tower between
--it and the advance (order 65, pandaro: the expanders all there no more): in Expand, the first extractor in that order
--not stopped by a mobile enemy is under the fire of a known enemy tower of the ground, or its road is
--(ControlAM:SafeRoad, static; towerAhead). Order 87: for home (4) and for the T2 of the extractors (3) as from any
--other step
--2 front: its place with the army (CommanderTM:ArmyPlace), by FIGHT; its jobs only in the area of the army from there
--(its radius), the first it can do (CommanderTM:armyJob): with the army arrived at the goal of the push the extractor
--of the spot, if no builder of level 1 goes with the push nor is in the area (that one makes it); an LLT by the vote, only the cells of the area
--(CommanderTM:armyTower); the nano turret of the line in the area (BuildersTM:frontNano); the radar of RadarPlace. Never past the
--line (TacticTM:BehindLine) but when it follows a push: it follows one only by itself (pushTurn), with the army in
--advantage (the estimate at the spot of the push over the one of its start), no enemy unit of level 2 in the field,
--and safe at its place (BuildersTM:stayRatio); then its place and its jobs never farther from our base than the middle
--of the army (ArmyPlace, MayWork). Out of a push it does not follow: it waits at the cell of its section of the line
--closest to it
--3 t2mex: it follows the T2 of the extractors (BuildersTM.t2Mex) that leads, while the breach of the vote of the towers
--is closed (openBreach, looked at every HELP_RECHECK); with none to follow any more back to 1 (order 87, the reviewer),
--or to 2 if an enemy tower took it out of the expansion
--4 home: the jobs of the eco in the base, as when it flees home (BuildersTM:limitOf home), with an enemy unit of level
--3 seen (EnemyAM:ArmyLevel); then to 2 or 3 again. Order 95: also while a lab of level 2 of ours is under way, that it
--helps (CommanderTM:t2Yard, T2_YARD_HOME); then to 1 or 2, as it was, or 3. Order 68 (pandaro): no more home with the army back: at the front,
--with the army back it makes an LLT on its line once a retreat (CommanderTM:stepTower, order 88), behind the army at
--its place as always.
--Order 95: with no lab of ours at all it makes the T1 lab again, at any step, before the jobs of the step.
--A point of the front line of the alliance as expander (CommanderTM:LinePoint, TacticTM:makeLine).
--It flees when every builder does (BuildersTM:flee, order 50), its own metal with ours by its health (order 95). Where (CommanderTM:Flee; order 87, pandaro: the units are
--its defence), by the distance from the middle of the base, its own and that of the middle of the army (CommanderTM:ArmyMiddle): with the army
--ahead of it the army is called on the enemy that threatens it, as for a raid (TacticTM:HuntCall), and it goes home;
--with the army behind it it goes into the middle of the army, and stops there; with none, home. By the road with the
--least threat (BuildersB:order, order 95). In the army, with no
--known enemy that may fire where it stands (ControlAM:RatioAt nil) and its health not full, home to be repaired
--(CommanderTM:fleeArmy).
--Stopped, in the army or at home, it hides (fleeTurn, order 87, pandaro): cloaked till the flight is over, only with an
--energy income of the team of CLOAK_INCOME or more, and at once no more under it or with the energy over, not again
--in that flight. Home to hide it takes no job (hidden it cannot work: the engine shows who builds); with less
--income the jobs of the base, as every builder
--The dgun (order 52, pandaro), in a turn of its own every few frames (CommanderTM:LookDgun), at any step and fleeing
--too (dgun): see there; why it does not fire, in
--the black box (order 53, dgunNo)
CommanderB = class(BuildersB)

--order 87 (pandaro: in the first minutes the cloak may choke us): the energy income of the team from which it hides
local CLOAK_INCOME = 1000 --@tune 500 2000
--the cloak of BAR (luarules/gadgets/unit_cloak.lua): it refuses CMD.CLOAK, the one of ShardUnit:Cloak
local CMD_WANT_CLOAK = GameCMD and GameCMD.WANT_CLOAK
local CLOAK, UNCLOAK = { 1 }, { 0 } ---@type number[], number[] its parameters

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetTeamResources = Spring.GetTeamResources
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spGetUnitDefID = Spring.GetUnitDefID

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
	--the dgun: the allies by it (x, z, metal; stripMetal), and the shot given, for its line (dgunLine)
	self.NEAR_X, self.NEAR_Z, self.NEAR_M = {}, {}, {} ---@type number[], number[], number[]
	self.DGUN_PARAMS = { 0, CMD.MANUALFIRE, 0, 0 } ---@type number[] of CMD.INSERT: first, the command, no option, target
	self.dgunID = nil ---@type integer? the target of the shot given
	self.dgunFrame, self.dgunSeen = 0, false ---@type integer, boolean when given, and its command seen
	self.dgunLast = 0 ---@type integer the frame it was given, or last seen firing
	self.dgunName, self.dgunMetal, self.dgunAllies, self.dgunEnergy = "", 0, 0, 0 ---@type string, number, number, number
	self.DGUN_IN = {} ---@type table<integer, integer> enemy in the range of the dgun -> the look it was there (dgunNo)
	self.dgunLook = 0 ---@type integer
	self.walkX, self.walkZ = nil, nil ---@type number?, number? where its last MOVE went (walkTo)
	self.walkFrame = -1 ---@type integer the orderFrame of that MOVE: another one, and an order came after it
	--order 87, of the flight: the cloak on, and no more cloak in this flight (the income or the energy ended it)
	self.hidden, self.hideOver = false, false ---@type boolean, boolean
	BuildersB.Init(self)
	local DEF = UnitDefs[self.UNIT.defId]
	self.cloakCost = DEF and DEF.cloakCost or 0 ---@type number the energy a second of the cloak, standing
end

function CommanderB:OwnerDead() --no more a point of the front line
	self.ai.signalsam:CommanderAt(self.ai.builderstm.teamId, nil, nil)
	if self.dgunID then
		self:dgunLine(self.game:Frame())
	end
	self.ai.tactictm:HuntCall(self.id)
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

--order 65 (pandaro): a building of its own under way (begun, not helped nor reclaimed), or the extractor or the tower
--of its pair still to make or ordered (pairStart, pairJob): it finishes it before it changes (see the top)
function CommanderB:busy()
	local job = self.job
	if not job or job == "assist" or job == "reclaim" then
		return false
	end
	return self.buildingID ~= nil or self.pairNext ~= nil or self.need == "pair" or self.need == "pairTower"
end

function CommanderB:stepTurn(frame)
	local commandertm = self.ai.commandertm
	local step, why = commandertm:NextStep(self.id, frame)
	if step ~= self.CARD.step and not self:busy() then
		commandertm:SetStep(self.id, frame, step, why)
		local builderstm = self.ai.builderstm
		builderstm:release(self)
		builderstm:posts(nil)
		builderstm:assign(self)
	elseif self.job == "follow" then --order 95: with no lab at all it leaves the one it follows (CommanderTM:Job)
		self.ai.builderstm:tryT1Again(self, true)
	end
end

--order 64: at the front it follows the push or not (CommanderTM:MayPush); at a change it leaves its job (a job at the next turns),
--a line commanderpush; order 65: not while busy; order 90: it does not leave a building beyond the line, that has called
--the push, to follow it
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
	self.hideOver = false
	return self.ai.commandertm:Flee(self.id)
end

--why it may not be cloaked now: income (the average one of the team, EconomyTM, under CLOAK_INCOME), energy (not more
--than a second of the cloak stored); nil if it may
function CommanderB:cloakNo()
	if self.ai.economytm:Now("energy", "income") < CLOAK_INCOME then
		return "income"
	elseif (spGetTeamResources(self.ai.id, "energy") or 0) <= self.cloakCost then
		return "energy"
	end
	return nil
end

function CommanderB:mayHide()
	return CMD_WANT_CLOAK ~= nil and not self.hideOver and not self:cloakNo()
end

--its turn while it flees, after BuildersTM:flee
function CommanderB:fleeTurn(frame)
	local why = self.hidden and self:cloakNo()
	if why then
		self.hideOver = true
		self:hide(frame, false, why)
	end
	if self.ai.commandertm:FleeTurn(self.id, frame) then
		self:Clear() --no more looked at for a job (BuildersTM:Update)
		self:hide(frame, true)
	end
end

function CommanderB:stopped(frame) --with no job, and its last order over
	local late = frame - self.orderFrame > BuildersTM.ORDER_GRACE
	return late and not self.job and not spGetUnitCurrentCommand(self.id)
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
	self.hideOver = false
	self.ai.commandertm:FleeOver(self.id)
end

--the dgun (order 52, pandaro). A shot given waits for its command (CMD.MANUALFIRE) to come and go, then for the shot on
--its way: until its target is dead, BuildersTM.ORDER_GRACE frames at most since it was given or last seen firing; then
--its line dgun. Else it fires with more energy stored than a shot costs, at the
--known enemy of the ground (EnemyAM LIST with its type: not of the air, not under the water, not a commander, to whom
--the dgun does no harm) within the range of the dgun of the most metal whose strip (stripMetal) has no more metal of the
--alliance than it; the first of two. Where it is now (EnemyAM:Where): its place in LIST is of the last turn of EnemyAM,
--and says only whose place to ask (MayBeNear). The allies are looked at with the first enemy in range.
--The shot goes in front of its orders (CMD.INSERT at 0), so after it the commander goes on with them: its job, its
--place promised and its building stay
function CommanderB:dgun(frame)
	local enemyam = self.ai.enemyam
	if self.dgunID then
		local firing = spGetUnitCurrentCommand(self.id) == CMD.MANUALFIRE
		self.dgunSeen = self.dgunSeen or firing
		self.dgunLast = firing and frame or self.dgunLast
		--given and not come yet, or fired and still on its way: not a second one at the same enemy
		if firing or enemyam:Alive(self.dgunID) and frame - self.dgunLast <= BuildersTM.ORDER_GRACE then
			self:dgunNo(frame, "pending", 0, 0)
			return
		end
		self:dgunLine(frame)
	end
	local UNIT = self.UNIT
	local range, cost = UNIT.dgunRange or 0, UNIT.dgunCost or 0
	local energy = range > 0 and spGetTeamResources(self.ai.id, "energy") or 0
	local x, _, z = spGetUnitPosition(self.id)
	if energy <= cost or not x then
		self:dgunNo(frame, "energy", energy, 0)
		return
	end
	local near = nil ---@type integer? the allies by it (nearAllies)
	local BEST, most, allies = nil, 0, 0 ---@type table?, number, number
	for _, ENEMY in ipairs(enemyam.LIST) do
		local TARGET = ENEMY.UNIT
		local can = TARGET and TARGET.mtype ~= "air" and TARGET.mtype ~= "sub"
		local dearer = can and TARGET.category ~= "commander" and (TARGET.metalCost or 0) > most
		if dearer and enemyam:MayBeNear(ENEMY, x, z, range) then
			local enemyX, enemyZ = enemyam:Where(ENEMY.id)
			if enemyX and (enemyX - x) ^ 2 + (enemyZ - z) ^ 2 <= range * range then
				near = near or self:nearAllies(x, z, range + (UNIT.dgunHalf or 0))
				local metal = self:stripMetal(near, x, z, enemyX, enemyZ)
				if metal <= TARGET.metalCost then
					BEST, most, allies = ENEMY, TARGET.metalCost, metal
				end
			end
		end
	end
	if BEST then
		self.dgunID, self.dgunSeen = BEST.id, false
		self.dgunFrame, self.dgunLast = frame, frame
		self.dgunName, self.dgunMetal, self.dgunAllies, self.dgunEnergy = BEST.UNIT.name, most, allies, energy
		self.DGUN_PARAMS[4] = BEST.id
		self.game:GiveOrder(self.id, CMD.INSERT, self.DGUN_PARAMS, CMD.OPT_ALT, "1-1")
	end
	self:dgunNo(frame, not BEST and "look" or nil, energy, near or 0)
end

--order 53, the black box only: a line dgunno for every real enemy (the engine, not EnemyAM) mobile of the ground, not
--a commander, that comes within the range of the dgun (it was not there at the look before) while no shot is given:
--why (pending: a shot waits for its command; energy: not more than a shot costs; with look, of the enemy: type, EnemyAM
--does not know its type; allies, the metal of the alliance in its strip is more than its own; other). why nil: a shot
--is given, no line; near: the allies of nearAllies
function CommanderB:dgunNo(frame, why, energy, near)
	local range = self.UNIT.dgunRange or 0
	local x, _, z = spGetUnitPosition(self.id)
	if not DebugGM.BLACKBOX or range <= 0 or not x then
		return
	end
	self.dgunLook = self.dgunLook + 1
	local IN, look, allyId, DEFS = self.DGUN_IN, self.dgunLook, self.ai.allyId, self.ai.armygm.DEFS
	for _, id in ipairs(spGetUnitsInCylinder(x, z, range) or {}) do --CAUTION: a table, the black box only
		local TARGET = spGetUnitAllyTeam(id) ~= allyId and DEFS[spGetUnitDefID(id) or 0] ---@type table|false
		local ground = TARGET and not TARGET.isImmobile and TARGET.mtype ~= "air" and TARGET.mtype ~= "sub"
		if ground and TARGET.category ~= "commander" then
			local enters = IN[id] ~= look - 1
			IN[id] = look
			if enters and why then
				self:dgunNoLine(frame, id, TARGET, why, energy, near, x, z)
			end
		end
	end
	for id, seen in pairs(IN) do
		if seen ~= look then
			IN[id] = nil
		end
	end
end

--"[SGO bb] <frame> <team> dgunno unit=10 target=500 def=leghelios metal=160 distance=200 why=allies allies=240
--energy=1800" (dgunNo); with look, the reason of the enemy
function CommanderB:dgunNoLine(frame, id, TARGET, why, energy, near, x, z)
	local targetX, _, targetZ = spGetUnitPosition(id)
	local ENEMY = self.ai.enemyam.ENEMIES[id]
	local allies = 0
	if why == "look" then
		why = "other"
		if not ENEMY or not ENEMY.UNIT then
			why = "type"
		elseif targetX then
			allies = self:stripMetal(near, x, z, targetX, targetZ)
			why = allies > (TARGET.metalCost or 0) and "allies" or why
		end
	end
	local distance = targetX and math.sqrt((targetX - x) ^ 2 + (targetZ - z) ^ 2) or 0
	local text = string.format(
		"unit=%d target=%d def=%s metal=%d distance=%d why=%s allies=%d energy=%d",
		self.id,
		id,
		TARGET.name,
		TARGET.metalCost or 0,
		distance,
		why,
		allies,
		energy
	)
	DebugGM.BB(frame, self.ai.builderstm.teamId, "dgunno", text)
end

--the units of the alliance but itself within reach of x, z: in NEAR_X, NEAR_Z, NEAR_M (a building at the place of its
--card, a mobile unit where it is now; its whole metal); how many
function CommanderB:nearAllies(x, z, reach)
	local NX, NZ, NM, count = self.NEAR_X, self.NEAR_Z, self.NEAR_M, 0
	for _, CARD in ipairs(self.ai.alliesam.ALL) do
		local unitX, unitZ = CARD.x, CARD.z
		if not CARD.UNIT.isImmobile then
			unitX, _, unitZ = spGetUnitPosition(CARD.id)
		end
		if CARD.id ~= self.id and unitX and (unitX - x) ^ 2 + (unitZ - z) ^ 2 <= reach * reach then
			count = count + 1
			NX[count], NZ[count], NM[count] = unitX, unitZ, CARD.UNIT.metalCost or 0
		end
	end
	return count
end

--the metal of the first near allies of nearAllies in the strip of a shot from x, z toward toX, toZ: as long as the range
--of the dgun from x, z, its half width dgunHalf on each side of the line (a unit by its middle)
function CommanderB:stripMetal(near, x, z, toX, toZ)
	local length = math.sqrt((toX - x) ^ 2 + (toZ - z) ^ 2)
	local UNIT = self.UNIT
	local alongX, alongZ = length > 0 and (toX - x) / length or 1, length > 0 and (toZ - z) / length or 0
	local metal = 0
	for n = 1, near do
		local dx, dz = self.NEAR_X[n] - x, self.NEAR_Z[n] - z
		local along = dx * alongX + dz * alongZ
		if along >= 0 and along <= UNIT.dgunRange and math.abs(dx * alongZ - dz * alongX) <= UNIT.dgunHalf then
			metal = metal + self.NEAR_M[n]
		end
	end
	return metal
end

--the line dgun of the shot given: its target, its metal, the metal of the alliance in its strip, the energy stored, the
--command seen (given) and the target dead or dying since (hit)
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
