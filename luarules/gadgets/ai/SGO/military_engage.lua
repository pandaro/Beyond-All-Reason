--the fights and the contact of the squads of MilitaryTM. The estimate (Estimate, by ControlAM): the metal of the squad,
--but its antiair, and of our turrets whose range on its layer covers the place of the fight, over the metal of the enemy
--blobs within its circle that hits that layer, seen or dots of the radar; a mobile blob there counts whole. The armies of
--our allies there count only for who asks it (TacticTM: the army goes back, or on the line again). The circle of a squad
--(Circle) is where it fights: the
--farthest that one of its armed units reaches with its range (but the one of an artillery), its sight or its radar
--(ArmyGM), and at least the range of
--the enemy that hit it last, within QUIET_FRAMES: an attacker not seen is an enemy where it hit from (EnemyAM:HitAt), and
--so in the fight. A squad for it is whoever has MEMBERS, UNIT, force, hitFrame and hitRange: a line of the army
--(military_escort.lua) and a scout alone too (military_scout.lua).
--The contact: only the units with no post in the lines (military_escort.lua: the opening, with no front, and the
--gunships). A squad hit, or with an enemy blob within its reach, for QUIET_FRAMES: under EXIT it gathers (gather, decision
--19: the force gathers where it has cover) at the closest place covered by a turret of ours (within WALL_COVER of its
--range) farther from the enemy than it is, but with the metal in overflow and an army over BANZAI_ARMY times the one of an
--enemy team ("banzai"); else, or with no such place, it FIGHTs to the enemy (fightForming)

--TEMPORARY: the numbers of the contact and of the estimate
local QUIET_FRAMES = 300 --@tune 150 600 frames without contact after which a fight is over
--ENTER and EXIT: the values of pandaro (13 December 2026, decision 89), to be tuned
local ENTER = 3 --@tune 1 10 our metal over theirs that a fight of a line calls for
local EXIT = 0.5 --@tune 0.1 1.1 (order 34, pandaro; 0.3 before) our metal over theirs under which it goes back
local MIN_ENGAGE = 150 --@tune 60 300 frames the army stays in a fight, whatever the estimate
local ARRIVE_FRAMES = 150 --@tune 90 300 frames within which a mobile blob that comes toward a squad arrives (arriving)
local WALL_COVER = 0.75 --@tune 0.5 1 share of the range of a turret of ours within which a squad gathers under it
MilitaryTM.ENTER, MilitaryTM.EXIT, MilitaryTM.QUIET_FRAMES = ENTER, EXIT, QUIET_FRAMES
MilitaryTM.WALL_COVER = WALL_COVER
MilitaryTM.MIN_ENGAGE = MIN_ENGAGE

local KINDS = { "STATIC", "G", "A", "S" } --of EnemyAM

local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt
local mathMax = math.max

-- the estimate

--the circle of the squad, where it fights: the farthest that one of its units reaches (ArmyGM, engage: the range, but
--of an artillery, the sight or the radar of an armed unit), and the range of the enemy that hit it within
--QUIET_FRAMES (Damaged)
function MilitaryTM:Circle(SQUAD)
	local MEMBERS, circle = SQUAD.MEMBERS, 0
	if spGetGameFrame() - SQUAD.hitFrame < QUIET_FRAMES then
		circle = SQUAD.hitRange
	end
	for n = 1, #MEMBERS do
		local engage = MEMBERS[n].UNIT.engage
		if engage > circle then
			circle = engage
		end
	end
	return circle
end

--the enemy that hit the squad (ATTACKER, of ArmyGM) at frame: the circle reaches its range, the longest of the ones that
--hit it within QUIET_FRAMES
function MilitaryTM:hitFrom(SQUAD, ATTACKER, frame)
	local range = ATTACKER.maxRange
	if frame - SQUAD.hitFrame < QUIET_FRAMES then
		range = mathMax(range, SQUAD.hitRange)
	end
	SQUAD.hitRange, SQUAD.hitFrame = range, frame
end

--the mobile blob comes toward x, z and is within circle of it (its radius too) in ARRIVE_FRAMES, at the velocity of its
--centre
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

--the range of a unit of ours where the longest one makes wider a contact, a line or its weights: none of an artillery
--(UNIT.artillery of ArmyGM), that fires from behind. Its own place and fight are by its maxRange
function MilitaryTM.ArmyRange(UNIT)
	return UNIT.artillery and 0 or UNIT.maxRange or 0
end

--the fight of the squad at x, z (its target TARGET, a blob, counted wherever it is), by ControlAM:Estimate, that knows no
--squad: its force but the antiair (FightMetal), its circle (Circle) and its layer there; allies: with the
--armies of the other teams of the alliance there. In self.FIGHT, used again: read it before the next one
function MilitaryTM:Estimate(SQUAD, x, z, TARGET, allies)
	local FIGHT = self.FIGHT or ControlAM.NewFight()
	self.FIGHT = FIGHT
	local MEMBERS, force = SQUAD.MEMBERS, SQUAD.force
	for n = 1, #MEMBERS do
		local UNIT = MEMBERS[n].UNIT
		force = force - ((UNIT.metalCost or 0) - MilitaryTM.FightMetal(UNIT))
	end
	local circle, layer, teamId = self:Circle(SQUAD), self:layerAt(SQUAD, x, z), allies and self.teamId or nil
	return self.ai.controlam:Estimate(FIGHT, force, circle, layer, x, z, TARGET, teamId)
end

--the metal that a squad needs to estimate ratio (ENTER if nil) in the fight just estimated (self.FIGHT): ratio times
--the metal of the enemy, less our turrets; 0 at least
function MilitaryTM:NeedOfFight(ratio)
	local FIGHT = self.FIGHT or ControlAM.NewFight()
	return mathMax(0, (ratio or ENTER) * FIGHT.enemy - FIGHT.turrets)
end

-- the contact

--the squad had a contact within QUIET_FRAMES (as turnForming tells it): its turn is React's
function MilitaryTM:inContact(SQUAD, frame)
	return SQUAD.contactFrame > 0 and frame - SQUAD.contactFrame < QUIET_FRAMES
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

--the closest enemy blob in the fight of the squad (within its circle of its middle) that hurts its layer; nil if none
function MilitaryTM:fightEnemy(SQUAD)
	local x, z, enemyam, circle = SQUAD.centreX, SQUAD.centreZ, self.ai.enemyam, self:Circle(SQUAD)
	local layer = self:layerAt(SQUAD, x, z)
	local BEST, closest = nil, math.huge ---@type table?, number
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(enemyam:Blobs(kind)) do
			local hurts = BLOB.KNOWN.THREAT[layer] + BLOB.GUESS.THREAT[layer] > 0
			if hurts and ControlAM.InFight(BLOB, x, z, circle, layer) then
				local distance = Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
				if distance < closest then
					BEST, closest = BLOB, distance
				end
			end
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

--a squad that forms, attacked: a unit hit within QUIET_FRAMES, or an enemy blob within its reach (enemyNear: a
--contact now). Under EXIT (formLeaves) it gathers (gather: true). Its fight over (formFight), it goes back to where
--it forms (true). False else: it fights (fightForming)
function MilitaryTM:turnForming(SQUAD, frame)
	if self:enemyNear(SQUAD) then
		SQUAD.contactFrame = frame
	end
	if SQUAD.contactFrame <= 0 or frame - SQUAD.contactFrame >= QUIET_FRAMES then
		if SQUAD.formFight then
			SQUAD.formFight = false
			self:OrderSquad(SQUAD, CMD.MOVE, SQUAD.rallyX, SQUAD.rallyZ)
			return true
		end
		return false
	end
	return self.ai.tactictm:formLeaves(SQUAD) and self:gather(SQUAD)
end

--a squad that forms, not gathered: the closest enemy of its fight within the reach of a contact
--(contactReach) makes it FIGHT to it, once (formFight, until the contact is over: turnForming). True while it fights
function MilitaryTM:fightForming(SQUAD)
	if SQUAD.formFight then
		return true
	end
	local BLOB = self:fightEnemy(SQUAD)
	if not BLOB then
		return false
	end
	local reach = self:contactReach(SQUAD) + BLOB.radius
	if Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, BLOB.POS.x, BLOB.POS.z) > reach * reach then
		return false
	end
	SQUAD.formFight = true
	self.counts.formFights = self.counts.formFights + 1
	self:OrderSquad(SQUAD, CMD.FIGHT, BLOB.POS.x, BLOB.POS.z)
	return true
end

function MilitaryTM:BaseDistance(x, z) --elmos from the base centre, -1 without one
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	return baseX and mathSqrt(Toolbox.DistanceSquared(x, z, baseX, baseZ)) or -1
end
