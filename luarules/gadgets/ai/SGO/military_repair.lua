--the wounded of MilitaryTM (micro of level 1): a unit hit under RETREAT_HEALTH leaves its squad (or the squad it
--follows) and goes, as MOVE with a timeout, near the closest nano turret of ours, which repairs it on its patrol
--(NanosB); with none, to the rally point of its network. The short list of the wounded is looked at every turn: over
--REPAIRED_HEALTH the unit is back in the squad that forms in its network (a support follows a squad again); idle there
--with no health won for REPAIR_STALL frames, it is back unrepaired

--TEMPORARY: the numbers of the repair
local RETREAT_HEALTH = 0.5 --@tune 0.25 0.75 share of its health under which a unit goes to be repaired (BARb behaviour.json, retreat)
local REPAIRED_HEALTH = 0.9 --@tune 0.6 1 share of its health over which it is back
local REPAIR_STALL = 450 --@tune 225 900 frames idle where it is repaired, with no health won, after which it is back unrepaired
local NANO_NEAR = 0.5 --@tune 0.25 1 share of the build distance of a nano turret, from it, where the unit waits

local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt

-- the nano turrets of ours, from NanosB

function MilitaryTM:AddNano(nano) --built
	local x, _, z = spGetUnitPosition(nano.id)
	if x then
		nano.x, nano.z = x, z
		self.NANOS[#self.NANOS + 1] = nano
	end
end

function MilitaryTM:RemoveNano(nano) --dead
	local NANOS = self.NANOS
	for n = 1, #NANOS do
		if NANOS[n] == nano then
			NANOS[n] = NANOS[#NANOS]
			NANOS[#NANOS] = nil
			return
		end
	end
end

function MilitaryTM:closestNano(x, z) --the NanosB, nil if none
	local best, closest = nil, math.huge ---@type table?, number
	for _, nano in ipairs(self.NANOS) do
		local distance = self:distanceSquared(x, z, nano.x, nano.z)
		if distance < closest then
			best, closest = nano, distance
		end
	end
	return best
end

-- the wounded

--a unit of a squad, or a support, is hit (MilitaryB:OwnerDamaged; attacker: the unit of the framework, nil if unknown):
--under RETREAT_HEALTH it goes to be repaired
function MilitaryTM:Damaged(behaviour, attacker)
	self:hitBy(behaviour, attacker)
	if behaviour.squad then
		self:Contact(behaviour.squad, spGetGameFrame())
	end
	if behaviour.wounded or not (behaviour.squad or behaviour.support) then
		return
	end
	local health, maxHealth = spGetUnitHealth(behaviour.id)
	if not health or health >= RETREAT_HEALTH * maxHealth then
		return
	end
	if behaviour.support then
		behaviour.attached, behaviour.guarded, behaviour.waiting = false, false, false
	else
		self:leave(behaviour, "repair")
	end
	behaviour.wounded, behaviour.health, behaviour.repairFrame, behaviour.idleThere = true, health, 0, false
	self.WOUNDED[#self.WOUNDED + 1] = behaviour
	self.counts.wounded = self.counts.wounded + 1
	self:toRepair(behaviour)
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
		local far = mathSqrt(self:distanceSquared(x, z, nano.x, nano.z))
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
	behaviour:Order(CMD.MOVE, toX, toZ, self:unitTimeout(behaviour, x, z, toX, toZ))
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
		local health, maxHealth = spGetUnitHealth(behaviour.id)
		if health then
			if health >= REPAIRED_HEALTH * maxHealth then
				self:healed(behaviour, true)
			elseif health > behaviour.health then
				behaviour.health, behaviour.repairFrame = health, frame
			elseif behaviour.idleThere and frame - behaviour.repairFrame > REPAIR_STALL then
				self:healed(behaviour, false)
			elseif behaviour.idleThere and behaviour.repairAt == "rally" and #self.NANOS > 0 then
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
	if not behaviour.support then
		self:toSquad(behaviour, false)
	end
end
