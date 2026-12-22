--the estimate of a fight, and the contact of the squads of MilitaryTM. The estimate (Estimate): the metal of the squad and
--of our turrets within its circle that hit its layer, over the metal of the enemy blobs within it that hits that layer,
--seen or dots of the radar; a mobile blob there counts whole. The circle of a squad (Circle) is where it fights: the
--farthest that one of its armed units reaches with its range, its sight or its radar (ArmyGM), and at least the range of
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

--the fight of a squad, in metal, used again
function MilitaryTM:newFight()
	local FIGHT = {
		ours = 0, --the squad and our turrets
		squad = 0, --the squad
		turrets = 0, --our turrets in it that hit the layer of the squad
		enemy = 0, --what of the enemy blobs in it hits that layer
		radius = 0, --its circle (Circle)
		blobs = 0, --how many blobs of the enemy
		known = 0, --how many of them with units seen
		estimate = 1, --ours over enemy, huge with no enemy
	}
	self.FIGHT = FIGHT
	return FIGHT
end

local function ratioOf(FIGHT) --ours over enemy, huge with no enemy
	FIGHT.estimate = FIGHT.enemy > 0 and FIGHT.ours / FIGHT.enemy or math.huge
	return FIGHT.estimate
end

--the circle of the squad, where it fights: the farthest that one of its units reaches (ArmyGM, engage: the range, the
--sight or the radar of an armed unit), and the range of the enemy that hit it within QUIET_FRAMES (Damaged)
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

--the metal of the turrets of our alliance (AlliesAM, their places in its register) within the circle of the fight of
--x, z that hit layer
function MilitaryTM:addTurrets(FIGHT, x, z, layer)
	local radius, metal = FIGHT.radius * FIGHT.radius, 0
	for _, TURRET in ipairs(self.ai.alliesam.TURRET_LIST) do
		if Toolbox.DistanceSquared(x, z, TURRET.x, TURRET.z) <= radius then
			metal = metal + TURRET.UNIT.THREAT[layer]
		end
	end
	FIGHT.turrets = metal
end

--the blob is in the fight at x, z: within circle of it (Circle), the radius of the blob too, and, of a blob with
--buildings, their longest range on layer (EnemyAM, KNOWN.RANGE: decision 85, a turret that reaches us is in the fight;
--nil: G); the range of the mobile blobs does not count
function MilitaryTM:inFight(BLOB, x, z, circle, layer)
	local reach = circle + BLOB.radius + BLOB.KNOWN.RANGE[layer or "G"]
	return Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z) <= reach * reach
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

--the blobs of the enemy in the fight at x, z, and TARGET wherever it is: the metal of what of them hits layer, the
--units seen (EnemyAM, KNOWN.THREAT) and the dots of the radar (GUESS.THREAT)
function MilitaryTM:addEnemies(FIGHT, x, z, TARGET, layer)
	local enemyam, circle = self.ai.enemyam, FIGHT.radius
	local blobs, known, metal = 0, 0, 0
	for k = 1, #KINDS do
		local BLOBS = enemyam:Blobs(KINDS[k])
		for n = 1, #BLOBS do
			local BLOB = BLOBS[n]
			if BLOB == TARGET or self:inFight(BLOB, x, z, circle, layer) then
				blobs = blobs + 1
				known = known + (BLOB.KNOWN.count > 0 and 1 or 0)
				metal = metal + BLOB.KNOWN.THREAT[layer] + BLOB.GUESS.THREAT[layer]
			end
		end
	end
	FIGHT.blobs, FIGHT.known, FIGHT.enemy = blobs, known, metal
end

--TEMPORARY (order 94, 3A): the estimate is going to ControlAM; until then its value, and its fight, are held against
--the ones here, that count
local FIELDS = { "estimate", "ours", "squad", "turrets", "enemy", "radius", "blobs", "known" }

local function shown(value) --in the text of a difference: huge as 99
	return math.min(value, 99)
end

local function probeText(old, new, FIGHT, PROBE) --"value=2.000/3.000 enemy=324.000/216.000": what differs, old/new
	local PARTS = { string.format("value=%.3f/%.3f", shown(old), shown(new)) }
	for _, field in ipairs(FIELDS) do
		local a, b = FIGHT[field], PROBE[field]
		if a ~= b then
			if field == "estimate" then
				a, b = shown(a), shown(b)
			end
			PARTS[#PARTS + 1] = string.format("%s=%.3f/%.3f", field, a, b)
		end
	end
	return table.concat(PARTS, " ")
end

function MilitaryTM:probeEstimate(SQUAD, x, z, TARGET, layer, old) --self.FIGHT is the fight just estimated, not touched
	local FIGHT, PROBE = self.FIGHT, self.PROBE_FIGHT or ControlAM.NewFight()
	self.PROBE_FIGHT = PROBE
	local new = self.ai.controlam:Estimate(PROBE, SQUAD.force, FIGHT.radius, layer, x, z, TARGET)
	local same = old == new
	for n = 1, #FIELDS do
		same = same and FIGHT[FIELDS[n]] == PROBE[FIELDS[n]]
	end
	DebugGM.Probe("estimate", self.teamId, same, not same and probeText(old, new, FIGHT, PROBE) or nil)
end

--the fight of the squad at x, z (its target TARGET, a blob, counted wherever it is), in the layer of the squad there:
--the metal of the squad and of our turrets within the circle of the squad (Circle) that hit that layer, over the metal of
--the enemy blobs within it that hits it; huge if none. In self.FIGHT, used again: read it before the next one
function MilitaryTM:Estimate(SQUAD, x, z, TARGET)
	local FIGHT = self.FIGHT or self:newFight()
	local layer = self:layerAt(SQUAD, x, z)
	FIGHT.radius, FIGHT.squad = self:Circle(SQUAD), SQUAD.force
	self:addTurrets(FIGHT, x, z, layer)
	self:addEnemies(FIGHT, x, z, TARGET, layer)
	FIGHT.ours = FIGHT.squad + FIGHT.turrets
	local estimate = ratioOf(FIGHT)
	if DebugGM.LINES.probe then
		self:probeEstimate(SQUAD, x, z, TARGET, layer, estimate)
	end
	return estimate
end

--the metal that a squad needs to estimate ratio (ENTER if nil) in the fight just estimated (self.FIGHT): ratio times
--the metal of the enemy, less our turrets; 0 at least
function MilitaryTM:NeedOfFight(ratio)
	local FIGHT = self.FIGHT or self:newFight()
	return mathMax(0, (ratio or ENTER) * FIGHT.enemy - FIGHT.turrets)
end

-- the contact

--the squad had a contact within QUIET_FRAMES (as turnForming tells it): its turn is React's
function MilitaryTM:inContact(SQUAD, frame)
	return SQUAD.contactFrame > 0 and frame - SQUAD.contactFrame < QUIET_FRAMES
end

--the reach of a contact of the squad: the longest range or sight of its units
function MilitaryTM:contactReach(SQUAD)
	local MEMBERS, reach = SQUAD.MEMBERS, 0
	for n = 1, #MEMBERS do
		local UNIT = MEMBERS[n].UNIT
		reach = mathMax(reach, UNIT.maxRange or 0, UNIT.sightDistance or 0)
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
			if hurts and self:inFight(BLOB, x, z, circle, layer) then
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
