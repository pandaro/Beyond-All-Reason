shard_include("faction_lists")

--the wounded of MilitaryTM (micro of level 1): a unit hit under RETREAT_HEALTH never leaves its squad alone (T78: 40%
--of the metal of the army died as wounded out of their squad); it goes to be repaired only with its squad: when the
--squad retreats, and at its retreat point (WoundedRetreat), if a nano turret of ours is within REPAIR_REACH of the unit;
--and when the squad that forms stands still at its rally point with a nano turret within REPAIR_REACH of it
--(WoundedAtRally). The supports that follow the squad go with it the same
--way. It goes, as MOVE with a timeout, near the closest nano
--turret of ours, which repairs it on its patrol (NanosB); with none, to the rally point of its network. A wounded
--unit that dies on its way is counted (woundedDead, a line wounded_dead in the black box), and as lost on the trip it
--left. The short list of the wounded is looked at every turn: over
--REPAIRED_HEALTH the unit is back in the squad that forms in its network (a support follows a squad again); idle there
--with no health won for REPAIR_STALL frames, it is back unrepaired

--TEMPORARY: the numbers of the repair
local RETREAT_HEALTH = 0.5 --@tune 0.25 0.75 share of its health under which a unit goes to be repaired (BARb behaviour.json, retreat)
local REPAIRED_HEALTH = 0.9 --@tune 0.6 1 share of its health over which it is back
local REPAIR_STALL = 450 --@tune 225 900 frames idle where it is repaired, with no health won, after which it is back unrepaired
local NANO_NEAR = 0.5 --@tune 0.25 1 share of the build distance of a nano turret, from it, where the unit waits
local REPAIR_REACH = 1500 --@tune 750 3000 elmos from a wounded unit within which a nano turret of ours makes it go

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local mathSqrt = math.sqrt
local NANO_KEY = "nano" --the category of ArmyGM of a nano turret, and its key in the lists of AlliesAM

-- the nano turrets of ours that repair: the cards of AlliesAM (x, z, UNIT), finished, of a nano turret of FactionLists,
-- that NanosB makes patrol (behaviours.lua): one with no orders does not repair (nanos_b.lua)

local function repairs(CARD)
	local FACTION = FactionLists[CARD.UNIT.side] ---@type table?
	return CARD.finished and CARD.x ~= nil and FACTION ~= nil and FACTION.nano == CARD.UNIT.name
end

--the card of the nano turret of ours that repairs closest to x, z; nil if none
function MilitaryTM:closestNano(x, z)
	local best, closest = nil, math.huge ---@type table?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, NANO_KEY)) do
		if repairs(CARD) then
			local distance = Toolbox.DistanceSquared(x, z, CARD.x, CARD.z)
			if distance < closest then
				best, closest = CARD, distance
			end
		end
	end
	return best
end

function MilitaryTM:hasNano() --a nano turret of ours that repairs
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, NANO_KEY)) do
		if repairs(CARD) then
			return true
		end
	end
	return false
end

-- the wounded

--a unit of a squad, or a support, is hit (MilitaryB:OwnerDamaged; attacker: the unit of the framework, nil if unknown;
--the damage): the squad keeps the frame of the damage (military_engage.lua), its circle reaches the range of the
--attacker, and it is in contact. The unit stays in its squad, whatever its health: it goes to be repaired with the squad (WoundedRetreat,
--WoundedAtAnchor)
function MilitaryTM:Damaged(behaviour, attacker, damage)
	local SQUAD, frame = behaviour.squad, spGetGameFrame()
	local attackerID = attacker and attacker:ID()
	local ATTACKER = attackerID and self.ai.armygm.DEFS[spGetUnitDefID(attackerID) or 0] ---@type table?
	if SQUAD then
		if ATTACKER then
			self:hitFrom(SQUAD, ATTACKER, frame)
		end
		if (damage or 0) > 0 then
			SQUAD.hurtFrame = frame
		end
		self:Contact(SQUAD, frame)
		self:LineHit(behaviour, frame)
	end
	behaviour.hitBy = DebugGM.BLACKBOX and ATTACKER and ATTACKER.name or behaviour.hitBy --who hit it last (huntdead)
	self:stepBack(behaviour, ATTACKER or nil, attackerID, frame)
	behaviour.unrepaired = false --back unrepaired, it may go again once hit again
end

--order 61 (pandaro): a unit of a line (post), in any state of the army, hit by who it cannot reach steps back out of
--its range. Who it cannot reach: the attacker known (its unit and where it is) with its range on the ground longer than
--the range of the unit: a building always, a mobile only while the unit is not called in a fight of the line (there
--the estimate decides). Where: on the way from the attacker to the unit, at its range + LINE_SPACING from it (nothing
--if the unit is there or farther), out of the known towers from there (clearOfTowers). The attacker unknown: only with
--the cell of the unit under the fire of known towers (ThreatAM.THREAT_STATIC, layer G), to the place of clearOfTowers.
--A MOVE (unitTimeout); until its timeout (stepUntil) linePlace and arcPlaces give it no order and a new hit no step;
--then it is back as before (its place and its arc given again). A line stepback in the black box
function MilitaryTM:stepBack(behaviour, ATTACKER, attackerID, frame)
	local LINE = behaviour.post and self.LINES[behaviour.post]
	if not LINE or behaviour.wounded or frame < (behaviour.stepUntil or 0) then
		return
	end
	local x, z = behaviour:Position()
	if not x then
		return
	end
	local range, reach, kind = behaviour.UNIT.maxRange or 0, 0, "ignoto"
	local attackerX, attackerZ, _ = nil, nil, nil ---@type number?, number?, number?
	if ATTACKER then
		attackerX, _, attackerZ = spGetUnitPosition(attackerID)
	end
	local toX, toZ, before = x, z, -1
	if attackerX then
		reach, kind = ATTACKER.RANGE.G, ATTACKER.isImmobile and "building" or "mobile"
		local far = reach + MilitaryTM.LINE_SPACING
		before = mathSqrt(Toolbox.DistanceSquared(attackerX, attackerZ, x, z))
		local called = LINE.fighting and behaviour.called == LINE.fightId
		if reach <= range or kind == "mobile" and called or before >= far or before <= 0 then
			return
		end
		toX, toZ = attackerX + (x - attackerX) * far / before, attackerZ + (z - attackerZ) * far / before
		toX, toZ = self:clearOfTowers(toX, toZ)
	else
		local i = self.ai.gridgm:RawPosToIndex(x, z)
		if not i or self.ai.threatam.THREAT_STATIC.G:Get(i) <= 0 then
			return
		end
		toX, toZ = self:clearOfTowers(x, z)
	end
	toX, toZ = math.min(Game.mapSizeX - 8, math.max(8, toX)), math.min(Game.mapSizeZ - 8, math.max(8, toZ))
	local timeout = self.squadstm:unitTimeout(behaviour, x, z, toX, toZ)
	behaviour:Order(CMD.MOVE, toX, toZ, timeout, "step")
	behaviour.stepUntil, behaviour.lineX, behaviour.fightX = timeout, nil, nil
	if DebugGM.BLACKBOX then
		local after = attackerX and mathSqrt(Toolbox.DistanceSquared(attackerX, attackerZ, toX, toZ)) or -1
		local text = "def=%s by=%s kind=%s range=%d reach=%d before=%d after=%d moved=%d x=%d z=%d"
		local moved = mathSqrt(Toolbox.DistanceSquared(x, z, toX, toZ))
		local by = attackerX and ATTACKER.name or "ignoto"
		local line = string.format(text, behaviour.UNIT.name, by, kind, range, reach, before, after, moved, x, z)
		DebugGM.BB(frame, self.teamId, "stepback", line)
	end
end

--its health under RETREAT_HEALTH: the health then, false if not (and for a unit back unrepaired, not hit since)
function MilitaryTM:hurt(behaviour)
	if behaviour.unrepaired then
		return false
	end
	local health, maxHealth = self.squadstm:Health(behaviour.id)
	return health ~= nil and health < RETREAT_HEALTH * maxHealth and health
end

function MilitaryTM:nanoWithin(behaviour, reach) --a nano turret of ours within reach of the unit
	local x, z = behaviour:Position()
	local nano = x and self:closestNano(x, z)
	return nano ~= nil and Toolbox.DistanceSquared(x, z, nano.x, nano.z) <= reach * reach
end

--the unit leaves its squad (a support, the squad it follows) and goes to be repaired; the trip it leaves is kept, for
--its losses
function MilitaryTM:wound(behaviour)
	local SQUAD = behaviour.squad
	local TRIP = SQUAD and SQUAD.LOG.TRIP
	behaviour.tripSquad, behaviour.tripFrame = TRIP and TRIP.on and SQUAD or false, TRIP and TRIP.frame or 0
	if behaviour.support then
		behaviour.attached, behaviour.guarded, behaviour.waiting = false, false, false
		behaviour.rezX = nil --a rez: its FIGHT again once back
	else
		self.squadstm:leave(behaviour, "repair")
	end
	local health = self:hurt(behaviour) or 0
	behaviour.wounded, behaviour.health, behaviour.repairFrame, behaviour.idleThere = true, health, 0, false
	behaviour.woundFrame = spGetGameFrame()
	self.WOUNDED[#self.WOUNDED + 1] = behaviour
	self.counts.wounded = self.counts.wounded + 1
	self:toRepair(behaviour)
end

--the squad retreats, or is at its retreat point: its units, and the supports that follow it, under RETREAT_HEALTH with
--a nano turret of ours within REPAIR_REACH go to be repaired; the others go with it (the squad can be gone after this)
function MilitaryTM:WoundedRetreat(SQUAD)
	local MEMBERS = SQUAD.MEMBERS
	for n = #MEMBERS, 1, -1 do
		local behaviour = MEMBERS[n]
		if behaviour and self:hurt(behaviour) and self:nanoWithin(behaviour, REPAIR_REACH) then
			self:wound(behaviour)
		end
	end
	self:woundSupports(SQUAD, nil, nil)
end

--the supports that follow the squad, under RETREAT_HEALTH, with a nano turret of ours within REPAIR_REACH of them (of
--x, z if given)
function MilitaryTM:woundSupports(SQUAD, x, z)
	local SUPPORTS = self.SUPPORTS
	for n = #SUPPORTS, 1, -1 do
		local support = SUPPORTS[n]
		if support.attached == SQUAD and not support.wounded and self:hurt(support) then
			if x and self:nanoNear(x, z) or not x and self:nanoWithin(support, REPAIR_REACH) then
				self:wound(support)
			end
		end
	end
end

function MilitaryTM:nanoNear(x, z) --a nano turret of ours within REPAIR_REACH of x, z
	local nano = self:closestNano(x, z)
	return nano ~= nil and Toolbox.DistanceSquared(x, z, nano.x, nano.z) <= REPAIR_REACH * REPAIR_REACH
end

--where the squad stands still: the place where it forms, once there and out of contact (inContact); nil if it does
--not stand still
function MilitaryTM:standsAt(SQUAD)
	local x, z = SQUAD.rallyX, SQUAD.rallyZ
	if SQUAD.state ~= "forming" or self:inContact(SQUAD, spGetGameFrame()) then
		return nil, nil
	elseif Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z) > MilitaryTM.REACHED * MilitaryTM.REACHED then
		return nil, nil
	end
	return x, z
end

--the squad stands still where it forms (standsAt) with a nano turret of ours within REPAIR_REACH of it: its units and
--supports under RETREAT_HEALTH go to be repaired; true if the squad is gone after this
function MilitaryTM:WoundedAtRally(SQUAD)
	local x, z = self:standsAt(SQUAD)
	if not x or not self:nanoNear(x, z) then
		return false
	end
	local MEMBERS = SQUAD.MEMBERS
	for n = #MEMBERS, 1, -1 do
		local behaviour = MEMBERS[n]
		if behaviour and self:hurt(behaviour) then
			self:wound(behaviour)
		end
	end
	self:woundSupports(SQUAD, x, z)
	return SQUAD.gone
end

--a wounded unit is dead: counted, its line, and lost on the trip it left if that trip goes on
function MilitaryTM:woundedDead(behaviour)
	self.counts.woundedDead = self.counts.woundedDead + 1
	local SQUAD = behaviour.tripSquad
	if SQUAD and SQUAD.LOG.TRIP.on and SQUAD.LOG.TRIP.frame == behaviour.tripFrame then
		SQUAD.LOG.TRIP.lost = SQUAD.LOG.TRIP.lost + 1
	end
	if DebugGM.BLACKBOX then
		local frame, x, z = spGetGameFrame(), behaviour:Position()
		local far = x and mathSqrt(Toolbox.DistanceSquared(x, z, behaviour.repairX, behaviour.repairZ)) or -1
		DebugGM.BB(
			frame,
			self.teamId,
			"wounded_dead",
			string.format(
				"def=%s at=%s frames=%d far=%d x=%d z=%d",
				behaviour.UNIT.name,
				behaviour.repairAt,
				frame - behaviour.woundFrame,
				far,
				x or -1,
				z or -1
			)
		)
	end
end

--MOVE near the closest nano turret of ours, at NANO_NEAR of its build distance (or where it is, if closer); with none,
--to the rally point of its network
function MilitaryTM:toRepair(behaviour)
	local x, z = behaviour:Position()
	if not x then
		return
	end
	local nano = self:closestNano(x, z)
	local toX, toZ = nil, nil ---@type number?, number?
	if nano then
		local far = mathSqrt(Toolbox.DistanceSquared(x, z, nano.x, nano.z))
		local near = (nano.UNIT.buildDistance or 0) * NANO_NEAR
		if far <= near then
			toX, toZ = x, z
		else
			toX, toZ = nano.x + (x - nano.x) * near / far, nano.z + (z - nano.z) * near / far
		end
	else
		local RALLY = self.RALLY[behaviour.UNIT.mtype]
		toX, toZ = RALLY and RALLY.x or x, RALLY and RALLY.z or z
	end
	behaviour.repairAt, behaviour.idleThere = nano and "nano" or "rally", false
	behaviour.repairX, behaviour.repairZ = toX, toZ
	behaviour:Order(CMD.MOVE, toX, toZ, self.squadstm:unitTimeout(behaviour, x, z, toX, toZ), "repair")
end

function MilitaryTM:repairIdle(behaviour) --a wounded unit is where it is repaired (or its order was dropped)
	if not behaviour.idleThere then
		behaviour.idleThere, behaviour.repairFrame = true, spGetGameFrame()
	end
end

--every wounded unit: back over REPAIRED_HEALTH, or idle with no health won for REPAIR_STALL frames; waiting at the rally
--point, to a nano turret built since
function MilitaryTM:turnWounded(frame)
	local WOUNDED = self.WOUNDED
	for n = #WOUNDED, 1, -1 do
		local behaviour = WOUNDED[n]
		local health, maxHealth = self.squadstm:Health(behaviour.id)
		if health then
			if health >= REPAIRED_HEALTH * maxHealth then
				self:healed(behaviour, true)
			elseif health > behaviour.health then
				behaviour.health, behaviour.repairFrame = health, frame
			elseif behaviour.idleThere and frame - behaviour.repairFrame > REPAIR_STALL then
				self:healed(behaviour, false)
			elseif behaviour.idleThere and behaviour.repairAt == "rally" and self:hasNano() then
				self:toRepair(behaviour)
			end
		end
	end
end

function MilitaryTM:unwound(behaviour) --out of the list of the wounded
	behaviour.wounded = false
	local WOUNDED = self.WOUNDED
	for n = 1, #WOUNDED do
		if WOUNDED[n] == behaviour then
			table.remove(WOUNDED, n)
			return
		end
	end
end

--back from the repair: a support follows a squad again at its next turn, the others join the squad that forms
function MilitaryTM:healed(behaviour, repaired)
	self:unwound(behaviour)
	if repaired then
		self.counts.repaired = self.counts.repaired + 1
	else
		self.counts.unrepaired = self.counts.unrepaired + 1
	end
	behaviour.unrepaired = not repaired
	if not behaviour.support then
		self:toSquad(behaviour, false)
	end
end
