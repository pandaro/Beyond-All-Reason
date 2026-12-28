--the fights and the contact of the squads of MilitaryTM. The estimate (Estimate, by ControlAM): the metal of the squad,
--but its antiair, and of our turrets whose range on its layer covers the place of the fight, over the metal of the enemy
--blobs within its circle that hits that layer, seen or dots of the radar; a mobile blob there counts whole. The armies of
--our allies do not count. What the army does (back, on the line, in a push, an attack) is by the count of TacticTM (readAt). The circle of a squad
--(Circle) is where it fights: the
--farthest that one of its armed units reaches with its range (but the one of an artillery), its sight or its radar
--(ArmyGM), and at least the range of
--the enemy that hit it, while it is there (hitterNear): an attacker not seen is an enemy where it hit from (EnemyAM:HitAt), and
--so in the fight. A squad for it is whoever has MEMBERS, UNIT, force and hitRange: a line of the army
--(military_escort.lua) and a scout alone too (military_scout.lua).
--The contact: only the units with no post in the lines (military_escort.lua: the opening, with no front, and the
--gunships). A squad hit since its last turn, with an enemy blob within its reach, or with who hit it still there and in
--range of it (lookContact, once in its turn): under EXIT it gathers (gather, decision
--19: the force gathers where it has cover) at the closest place covered by a turret of ours (within WALL_COVER of its
--range) farther from the enemy than it is, but with the metal in overflow and an army over BANZAI_ARMY times the one of an
--enemy team ("banzai"); else, or with no such place, it FIGHTs to the enemy (fightForming). Out of contact, under EXIT,
--it does not go to an enemy of the radar or the memory

--TEMPORARY: the numbers of the contact and of the estimate
local EXIT = 0.5 --@tune 0.1 1.1 (order 34, pandaro) our metal over theirs under which a squad that forms gathers
local ARRIVE_FRAMES = 150 --@tune 90 300 frames within which a mobile blob that comes toward a squad arrives (arriving)
local WALL_COVER = 0.75 --@tune 0.5 1 share of the range of a turret of ours within which a squad gathers under it
MilitaryTM.EXIT = EXIT
MilitaryTM.WALL_COVER = WALL_COVER

local KINDS = { "STATIC", "G", "A", "S" } --of EnemyAM

local mathSqrt = math.sqrt
local mathMax = math.max

-- the estimate

--the circle of the squad, where it fights: the farthest that one of its units reaches (ArmyGM, engage: the range, but
--of an artillery, the sight or the radar of an armed unit), and the range of the enemy that hit it (hitFrom)
function MilitaryTM:Circle(SQUAD)
	local MEMBERS, circle = SQUAD.MEMBERS, SQUAD.hitRange
	for n = 1, #MEMBERS do
		local engage = MEMBERS[n].UNIT.engage
		if engage > circle then
			circle = engage
		end
	end
	return circle
end

--the enemy attackerID (ATTACKER, of ArmyGM) hit the squad: who hit it is the one with the longest range, till hitterNear
--forgets it
function MilitaryTM:hitFrom(SQUAD, ATTACKER, attackerID)
	if ATTACKER.maxRange >= SQUAD.hitRange then
		SQUAD.hitID, SQUAD.hitRange = attackerID, ATTACKER.maxRange
	end
end

--who hit the squad is known where it is, not only remembered (EnemyAM:PlaceOf), and has one of its units in its range;
--else it is forgotten
function MilitaryTM:hitterNear(SQUAD)
	if not SQUAD.hitID then
		return false
	end
	local x, z, remembered = self.ai.enemyam:PlaceOf(SQUAD.hitID)
	local MEMBERS, reach2 = SQUAD.MEMBERS, SQUAD.hitRange * SQUAD.hitRange
	for n = 1, x and not remembered and #MEMBERS or 0 do
		local unitX, unitZ = MEMBERS[n]:Position()
		if unitX and Toolbox.DistanceSquared(unitX, unitZ, x, z) <= reach2 then
			return true
		end
	end
	SQUAD.hitID, SQUAD.hitRange = nil, 0
	return false
end

--the mobile blob comes toward x, z and is within circle of it (its radius too) in ARRIVE_FRAMES, at the mean
--velocity of its units
function MilitaryTM:arriving(BLOB, x, z, circle)
	local VELOCITY = BLOB.VELOCITY
	local vx, vz = VELOCITY and VELOCITY.x or 0, VELOCITY and VELOCITY.z or 0
	local dx, dz = BLOB.POS.x - x, BLOB.POS.z - z
	local toward, speed2 = dx * vx + dz * vz, vx * vx + vz * vz
	if toward >= 0 or speed2 <= 0 then
		return false
	end
	local t = math.min(-toward / speed2, ARRIVE_FRAMES / Toolbox.SECOND) ---@type number the closest it gets, in seconds
	local reach = circle + BLOB.radius
	dx, dz = dx + vx * t, dz + vz * t
	return dx * dx + dz * dz <= reach * reach
end

--the metal of a unit of ours in a fight: none of an antiair, that hits only the air (ArmyGM: a category of the mobile
--ones of the surface, never a plane). By the category, not by THREAT on the layer where the squad stands: the planes, in
--the air, hit the ground
function MilitaryTM.FightMetal(UNIT)
	return UNIT.category ~= "antiair" and UNIT.metalCost or 0
end

function MilitaryTM.LineMetal(LINE) --of the units of a line (FightMetal)
	local metal = 0
	for n = 1, LINE.count do
		metal = metal + MilitaryTM.FightMetal(LINE.MEMBERS[n].UNIT)
	end
	return metal
end

--the range of a unit of ours where the longest one makes wider a contact, a line or its weights: none of an artillery
--(UNIT.artillery of ArmyGM), that fires from behind. Its own place and fight are by its maxRange
function MilitaryTM.ArmyRange(UNIT)
	return UNIT.artillery and 0 or UNIT.maxRange or 0
end

--the fight of the squad at x, z (its target TARGET, a blob, counted wherever it is), by ControlAM:Estimate, that knows no
--squad: its force but the antiair (FightMetal), its circle (Circle) and its layer there. In self.FIGHT, used again: read it before the next one.
--A line (anchor) is asked for only for the commander (TacticTM:pushEstimate), that counts an enemy tower under way whole
function MilitaryTM:Estimate(SQUAD, x, z, TARGET)
	local FIGHT = self.FIGHT or ControlAM.NewFight()
	self.FIGHT = FIGHT
	local MEMBERS, force = SQUAD.MEMBERS, SQUAD.force
	for n = 1, #MEMBERS do
		local UNIT = MEMBERS[n].UNIT
		force = force - ((UNIT.metalCost or 0) - MilitaryTM.FightMetal(UNIT))
	end
	local circle, layer = self:Circle(SQUAD), self:layerAt(SQUAD, x, z)
	return self.ai.controlam:Estimate(FIGHT, force, circle, layer, x, z, TARGET, not SQUAD.anchor)
end

-- the contact

--the contact of the squad, once in its turn: hit since the last one, who hit it still there, or an enemy near (not for
--a squad in the lines, that fight on their own)
function MilitaryTM:lookContact(SQUAD)
	local near = self:hitterNear(SQUAD) --always: it forgets who is gone
	SQUAD.contact = SQUAD.hit or near or not SQUAD.escorting and self:enemyNear(SQUAD)
	SQUAD.hit = false
end

--the squad was in contact at its last turn, or was hit since: its turn is React's
function MilitaryTM:inContact(SQUAD)
	return SQUAD.contact
end

--the reach of a contact of the squad: the longest range (ArmyRange) or sight of its units
function MilitaryTM:contactReach(SQUAD)
	local MEMBERS, reach = SQUAD.MEMBERS, 0
	for n = 1, #MEMBERS do
		local UNIT = MEMBERS[n].UNIT
		reach = mathMax(reach, MilitaryTM.ArmyRange(UNIT), UNIT.sightDistance or 0)
	end
	return reach
end

--an enemy blob that we know of (seen) within the reach of a contact of the squad (contactReach) from its middle, its
--radius too: a contact
function MilitaryTM:enemyNear(SQUAD)
	local reach, enemyam = self:contactReach(SQUAD), self.ai.enemyam
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(enemyam:Blobs(kind)) do
			local far = reach + BLOB.radius
			if BLOB.KNOWN.count > 0 then
				if Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, BLOB.POS.x, BLOB.POS.z) <= far * far then
					return true
				end
			end
		end
	end
	return false
end

-- the units that form with no post: they gather where they have cover, or fight

--forming and attacked, under EXIT: the squad goes to the closest place covered by a turret of ours farther from the enemy
--(coverPoint), and forms there; one that FIGHTs with that place in the cell where it forms goes back to where it forms.
--False if none: it stays and fights
function MilitaryTM:gather(SQUAD)
	local x, z = self:coverPoint(SQUAD)
	if not x then
		return false
	end
	local gridgm = self.ai.gridgm
	local same = gridgm:RawPosToIndex(x, z) == gridgm:RawPosToIndex(SQUAD.rallyX, SQUAD.rallyZ)
	if not same then --a new place: in another cell than where it forms
		self.gathers = self.gathers + 1
		SQUAD.rallyX, SQUAD.rallyZ, SQUAD.formFight = x, z, false
		self:OrderSquad(SQUAD, CMD.MOVE, x, z)
	elseif SQUAD.formFight then
		SQUAD.formFight = false
		self:OrderSquad(SQUAD, CMD.MOVE, SQUAD.rallyX, SQUAD.rallyZ)
	end
	return true
end

local function inFight(_, BLOB, x, z, circle, layer) --for EnemyAM:ClosestBlob
	return ControlAM.InFight(BLOB, x, z, circle, layer)
end

--the closest enemy blob in the fight of the squad (within its circle of its middle) that hurts its layer; nil if none
function MilitaryTM:fightEnemy(SQUAD)
	local x, z, enemyam, circle = SQUAD.centreX, SQUAD.centreZ, self.ai.enemyam, self:Circle(SQUAD)
	local layer = self:layerAt(SQUAD, x, z)
	local BEST, closest = nil, math.huge ---@type table?, number
	for _, kind in ipairs(KINDS) do
		local BLOB, distance = enemyam:ClosestBlob(kind, x, z, closest, layer, inFight, nil, circle, layer)
		if BLOB then
			BEST, closest = BLOB, distance
		end
	end
	return BEST
end

--the closest place covered by a turret of ours (AlliesAM) that the squad reaches, farther than it from the enemy
--(fightEnemy): of every turret that shoots at the layer of the squad, the closest point within WALL_COVER of its range,
--and the turret itself. x, z; nil if none, or no enemy known in the fight
function MilitaryTM:coverPoint(SQUAD)
	local BLOB = self:fightEnemy(SQUAD)
	if not BLOB then
		return nil
	end
	local x, z = SQUAD.centreX, SQUAD.centreZ
	local enemyX, enemyZ = BLOB.POS.x, BLOB.POS.z
	local away, layer = Toolbox.DistanceSquared(x, z, enemyX, enemyZ), self:layerAt(SQUAD, x, z)
	local bestX, bestZ, closest = nil, nil, math.huge ---@type number?, number?, number
	for _, TURRET in ipairs(self.ai.alliesam.TURRET_LIST) do
		local reach = TURRET.UNIT.RANGE[layer] * WALL_COVER
		if reach > 0 then
			local turretX, turretZ = TURRET.x, TURRET.z
			local distance = mathSqrt(Toolbox.DistanceSquared(x, z, turretX, turretZ))
			local share = distance > reach and reach / distance or 1
			local pointX, pointZ = turretX + (x - turretX) * share, turretZ + (z - turretZ) * share
			local d = self:coverDistance(SQUAD, pointX, pointZ, enemyX, enemyZ, away)
			if d < closest then
				bestX, bestZ, closest = pointX, pointZ, d
			end
			d = self:coverDistance(SQUAD, turretX, turretZ, enemyX, enemyZ, away)
			if d < closest then
				bestX, bestZ, closest = turretX, turretZ, d
			end
		end
	end
	return bestX, bestZ
end

--the squared distance from the squad to x, z, if that place is farther than away (squared) from the enemy at enemyX,
--enemyZ and the squad reaches it; huge else
function MilitaryTM:coverDistance(SQUAD, x, z, enemyX, enemyZ, away)
	if Toolbox.DistanceSquared(x, z, enemyX, enemyZ) <= away then
		return math.huge
	end
	local fromX, fromZ = SQUAD.centreX, SQUAD.centreZ
	if not self.ai.mapgm:Reachable(SQUAD.mtype, fromX, fromZ, x, z) then
		return math.huge
	end
	return Toolbox.DistanceSquared(fromX, fromZ, x, z)
end

--the enemy that the squad fights: the closest of its fight, within the reach of a contact (contactReach); nil if none
function MilitaryTM:formEnemy(SQUAD)
	local BLOB = self:fightEnemy(SQUAD)
	if not BLOB then
		return nil
	end
	local reach = self:contactReach(SQUAD) + BLOB.radius
	if Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, BLOB.POS.x, BLOB.POS.z) > reach * reach then
		return nil
	end
	return BLOB
end

--a squad that forms, in contact (lookContact): under EXIT (formLeaves) it gathers (gather: true). Out of contact, with
--its fight over (formFight, and no formEnemy), it goes back to where it forms (true). False else: it fights
--(fightForming)
function MilitaryTM:turnForming(SQUAD)
	if self:inContact(SQUAD) then
		return self.ai.tactictm:formLeaves(SQUAD) and self:gather(SQUAD)
	elseif SQUAD.formFight and not self:formEnemy(SQUAD) then
		SQUAD.formFight = false
		self:OrderSquad(SQUAD, CMD.MOVE, SQUAD.rallyX, SQUAD.rallyZ)
		return true
	end
	return false
end

--a squad that forms, not gathered: its enemy (formEnemy) makes it FIGHT to it, once (formFight, until there is none:
--turnForming). Out of contact it goes to none that it would leave once in contact (formLeaves). True while it fights
function MilitaryTM:fightForming(SQUAD)
	if SQUAD.formFight then
		return true
	end
	local BLOB = self:formEnemy(SQUAD)
	if not BLOB or not self:inContact(SQUAD) and self.ai.tactictm:formLeaves(SQUAD) then
		return false
	end
	SQUAD.formFight = true
	self.counts.formFights = self.counts.formFights + 1
	self:OrderSquad(SQUAD, CMD.FIGHT, BLOB.POS.x, BLOB.POS.z)
	return true
end

function MilitaryTM:BaseDistance(x, z) --elmos from the base centre, -1 without one
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	return baseX and mathSqrt(Toolbox.DistanceSquared(x, z, baseX, baseZ)) or -1
end
