--the contact of the squads of MilitaryTM, and the estimate of a fight. An active squad is engaged on an event (a unit of
--it hit, an enemy that comes into sight within its reach: its sight, or its range if longer), at its turn (an enemy
--blob there)
--and at the goal of an attack while the target is there; it is no longer engaged after QUIET_FRAMES without contact,
--or when it retreats. Engaged, it gets no new order while its target stays within REACHED of the goal, and follows it
--with one FIGHT once it goes farther. At every turn of an engaged squad the fight is estimated (Estimate): the metal of
--the squad and of our turrets within its circle that hit its layer, over the metal of the enemy blobs within it that
--hits that layer, seen or dots of the radar; a mobile blob there counts whole. It stays while the estimate is EXIT or
--more, and for MIN_ENGAGE at least, else it retreats. It does
--not retreat in the zone of the base or under our turrets ("back to the wall"), nor with the metal in overflow and an
--army over BANZAI_ARMY times the one of an enemy team ("banzai"). At the wall under EXIT it gathers at once (gather,
--decision 19: the force gathers where it has cover): it joins the closest squad of the defense of its network in its
--fight if together they estimate EXIT or more, else it goes to the closest place covered by a turret of ours (within WALL_COVER
--of its range) farther from the enemy than it is, else it stays and fights. A squad that forms, hit or with an enemy
--blob within its reach, does the same; else, with no mission, it FIGHTs to the enemy (turnForming). On the way, it retreats only if the estimate at its
--target is under EXIT. Where to (RetreatPoint): the closest safe place of a turret of ours, an anchor under our turrets
--and a squad of ours near (it joins it), else back along its road until the estimate is ENTER, else the rally point.
--An enemy in the fight faster than the slowest unit of the squad (outrun, T80: in T78 the units that fell retreating
--were caught: 24% within 5 s, 21% in 5 to 20 s, 24% after 20 s) makes it stay and fight, or retreat only to a turret
--of ours within RETREAT_TURRET: who runs does not shoot.
--The units of value (long range) do not go first: one order a turn for the whole squad, and they are the slowest. The
--attack needs the metal with which the estimate is ENTER (NeedOfFight). A mission says how its squads engage (ENGAGE).
--The circle of a squad (Circle) is where it fights: the farthest that one of its armed units reaches with its range,
--its sight or its radar (ArmyGM), and at least the range of the enemy that hit it last, within QUIET_FRAMES.
--Engaged, a squad with nothing of the enemy in its fight that was hit within QUIET_FRAMES has an attacker not seen: the
--metal of the enemy is the one of the dearest that hit it then (EstimateEngaged), instead of none

--TEMPORARY: the numbers of the contact and of the estimate
local QUIET_FRAMES = 300 --@tune 150 600 frames without contact after which a squad is no longer engaged
local ENTER = 1.5 --@tune 1 3 our metal over theirs over which an attack starts, and a place is safe
local EXIT = 0.9 --@tune 0.7 1.1 our metal over theirs under which a squad engaged for MIN_ENGAGE retreats
local MIN_ENGAGE = 150 --@tune 60 300 frames an engaged squad stays, whatever the estimate
local BANZAI_ARMY = 1.5 --@tune 1 3 our army over the one of an enemy team (the average) over which, in overflow, it never retreats
local RETREAT_JOIN = 1500 --@tune 750 3000 elmos from the squad within which a squad of ours is a place to retreat to
local HURT_FRAMES = 150 --@tune 60 300 frames after the last damage that a squad takes before it kites
local ARRIVE_FRAMES = 150 --@tune 90 300 frames within which a mobile blob that comes toward an engaged squad outruns it
local RETREAT_TURRET = 800 --@tune 400 1600 elmos from the squad within which a turret of ours is where it goes from a faster enemy
local OUTRUN = 1 --@tune 0.8 1.5 the speed of an enemy over the one of the slowest unit of the squad times this outruns it
local WALL_COVER = 0.75 --@tune 0.5 1 share of the range of a turret of ours within which a squad gathers under it
--the kiting: where a squad of longer range keeps the closest enemy in contact, between the range of the enemy (0) and
--its own (1)
local KITE = 0.5 --@tune 0.25 0.75
MilitaryTM.ENTER, MilitaryTM.EXIT = ENTER, EXIT
MilitaryTM.WALL_COVER = WALL_COVER

local KINDS = { "STATIC", "G", "A", "S" } --of BlobsAM
local MOBILE_KINDS = { G = true, A = true, S = true } ---@type table<string, boolean>

local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt
local mathMax = math.max

-- the estimate

--the fight of a squad, in metal, used again
function MilitaryTM:newFight()
	local FIGHT = {
		ours = 0, --the squad and our turrets
		squad = 0, --the squad (and the one with it)
		turrets = 0, --our turrets in it that hit the layer of the squad
		enemy = 0, --what of the enemy blobs in it hits that layer
		radius = 0, --its circle (Circle of the squad, of the larger with the one with it)
		blobs = 0, --how many blobs of the enemy
		known = 0, --how many of them with units seen
		estimate = 1, --ours over enemy, huge with no enemy
		unseen = false, --the enemy is an attacker not seen (EstimateEngaged)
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

function MilitaryTM:inCircle(SQUAD, x, z) --x, z is within the circle of the squad, from its middle
	return self:inCircleOf(SQUAD, x, z, SQUAD.centreX, SQUAD.centreZ)
end

function MilitaryTM:inCircleOf(SQUAD, x, z, cx, cz) --x, z is within the circle of the squad from cx, cz
	local circle = self:Circle(SQUAD)
	return Toolbox.DistanceSquared(x, z, cx, cz) <= circle * circle
end

--the enemy that hit the squad (ATTACKER, of ArmyGM) at frame: the circle reaches its range, and an attacker not seen is
--worth its metal; the longest range and the most metal of the ones that hit it within QUIET_FRAMES
function MilitaryTM:hitFrom(SQUAD, ATTACKER, frame)
	local range, metal = ATTACKER.maxRange, ATTACKER.metalCost
	if frame - SQUAD.hitFrame < QUIET_FRAMES then
		range, metal = mathMax(range, SQUAD.hitRange), mathMax(metal, SQUAD.hitMetal)
	end
	SQUAD.hitRange, SQUAD.hitMetal, SQUAD.hitFrame = range, metal, frame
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

--the blob is in the fight at x, z: within circle of it (Circle), the radius of the blob too
function MilitaryTM:inFight(BLOB, x, z, circle)
	local reach = circle + BLOB.radius
	return Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z) <= reach * reach
end

--the mobile blob comes toward x, z and is within circle of it (its radius too) in ARRIVE_FRAMES, at the velocity of its
--centre (the outrun)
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
--units seen (BlobsAM, KNOWN.THREAT) and the dots of the radar (GUESS.THREAT)
function MilitaryTM:addEnemies(FIGHT, x, z, TARGET, layer)
	local blobsam, circle = self.ai.blobsam, FIGHT.radius
	local blobs, known, metal = 0, 0, 0
	for k = 1, #KINDS do
		local BLOBS = blobsam:Blobs(KINDS[k])
		for n = 1, #BLOBS do
			local BLOB = BLOBS[n]
			if BLOB == TARGET or self:inFight(BLOB, x, z, circle) then
				blobs = blobs + 1
				known = known + (BLOB.KNOWN.count > 0 and 1 or 0)
				metal = metal + BLOB.KNOWN.THREAT[layer] + BLOB.GUESS.THREAT[layer]
			end
		end
	end
	FIGHT.blobs, FIGHT.known, FIGHT.enemy = blobs, known, metal
end

--the fight of the squad at x, z (its target TARGET, a blob, counted wherever it is), in the layer of the squad there:
--the metal of the squad (and of the squad WITH, if given) and of our turrets within the circle of the squad (Circle,
--the larger of the two with WITH) that hit that layer, over the metal of the enemy blobs within it that hits it; huge
--if none. In self.FIGHT, used again: read it before the next one
function MilitaryTM:Estimate(SQUAD, x, z, TARGET, WITH)
	local FIGHT = self.FIGHT or self:newFight()
	local layer = self:layerAt(SQUAD, x, z)
	FIGHT.radius, FIGHT.squad, FIGHT.unseen = self:Circle(SQUAD), SQUAD.force, false
	if WITH then
		FIGHT.radius, FIGHT.squad = mathMax(FIGHT.radius, self:Circle(WITH)), FIGHT.squad + WITH.force
	end
	self:addTurrets(FIGHT, x, z, layer)
	self:addEnemies(FIGHT, x, z, TARGET, layer)
	FIGHT.ours = FIGHT.squad + FIGHT.turrets
	return ratioOf(FIGHT)
end

--the metal that a squad needs to estimate ratio (ENTER if nil) in the fight just estimated (self.FIGHT): ratio times
--the metal of the enemy, less our turrets; 0 at least
function MilitaryTM:NeedOfFight(ratio)
	local FIGHT = self.FIGHT or self:newFight()
	return mathMax(0, (ratio or ENTER) * FIGHT.enemy - FIGHT.turrets)
end

-- the contact

function MilitaryTM:engages(SQUAD) --active, and its mission engages
	return SQUAD.state == "active" and SQUAD.MISSION ~= false and SQUAD.MISSION.ENGAGE ~= false
end

--the squad is engaged from this frame, if it was not; by: what started it (hit, seen, near, arrive), for the black box
function MilitaryTM:engage(SQUAD, frame, by)
	SQUAD.contactFrame = frame
	if not SQUAD.engaged and self:engages(SQUAD) then
		SQUAD.engaged = frame
		self:startEngagement(SQUAD, frame, by)
	end
end

function MilitaryTM:disengage(SQUAD, how, frame) --no longer engaged: how it ended
	if SQUAD.engaged then
		self:endEngagement(SQUAD, how, frame)
	end
	SQUAD.engaged = false
end

--a unit of the squad is hit: a contact, that engages it
function MilitaryTM:Contact(SQUAD, frame)
	self:engage(SQUAD, frame, "hit")
end

--the squad is in contact, its turn is React's: active and engaged, or forming with a contact within QUIET_FRAMES (as
--turnForming tells it)
function MilitaryTM:inContact(SQUAD, frame)
	if SQUAD.state == "forming" then
		return SQUAD.contactFrame > 0 and frame - SQUAD.contactFrame < QUIET_FRAMES
	end
	return SQUAD.state == "active" and SQUAD.engaged ~= false and SQUAD.engaged ~= nil
end

--engaged with no contact for QUIET_FRAMES: an enemy blob within its reach (enemyNear) is a contact now
function MilitaryTM:quiet(SQUAD, frame)
	if not SQUAD.engaged then
		return false
	elseif self:enemyNear(SQUAD) then
		SQUAD.contactFrame = frame
	end
	return frame - SQUAD.contactFrame >= QUIET_FRAMES
end

--the contact is over: at the goal of an attack nothing is left to fight there, the attack is over
function MilitaryTM:afterQuiet(SQUAD, frame)
	self:disengage(SQUAD, "quiet", frame)
	if SQUAD.arrived and SQUAD.MISSION.engagesOnArrival then
		self:endMission(SQUAD, "over", frame)
		self:afterMission(SQUAD)
	end
end

function MilitaryTM:squadRange(SQUAD) --the longest range of its units
	local MEMBERS, range = SQUAD.MEMBERS, 0
	for n = 1, #MEMBERS do
		range = mathMax(range, MEMBERS[n].UNIT.maxRange or 0)
	end
	return range
end

--the reach of a contact of the squad: where it sees, the longest sight of its units, or range if longer (range: the
--longest of its units if nil)
function MilitaryTM:contactReach(SQUAD, range)
	local MEMBERS, reach = SQUAD.MEMBERS, range or self:squadRange(SQUAD)
	for n = 1, #MEMBERS do
		reach = mathMax(reach, MEMBERS[n].UNIT.sightDistance or 0)
	end
	return reach
end

--an enemy blob that we know of (seen) within the reach of a contact of the squad (contactReach) from its middle, its
--radius too: a contact
function MilitaryTM:enemyNear(SQUAD)
	local reach, blobsam = self:contactReach(SQUAD), self.ai.blobsam
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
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

--an enemy that comes into sight at x, z: a contact of the active squads that have it within their reach (contactReach)
function MilitaryTM:seenNear(x, z, frame)
	for _, SQUAD in ipairs(self.SQUADS) do
		if self:engages(SQUAD) then
			local reach = self:contactReach(SQUAD)
			if Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z) <= reach * reach then
				self:engage(SQUAD, frame, "seen")
			end
		end
	end
end

-- the attacker not seen

--the fight of an engaged squad at its middle (Estimate). With nothing of the enemy in it and the squad hit within
--QUIET_FRAMES, the attacker is not seen: the enemy is worth the metal of the dearest that hit it then (hitFrom)
function MilitaryTM:EstimateEngaged(SQUAD, frame)
	local value = self:Estimate(SQUAD, SQUAD.centreX, SQUAD.centreZ, self:goalTarget(SQUAD))
	local FIGHT = self.FIGHT or self:newFight()
	if FIGHT.enemy > 0 or SQUAD.hitMetal <= 0 or frame - SQUAD.hitFrame >= QUIET_FRAMES then
		return value
	end
	FIGHT.enemy, FIGHT.unseen = SQUAD.hitMetal, true
	return ratioOf(FIGHT)
end

-- the turn of an engaged squad

--its back is to the wall: at its anchor (a defense), in the zone of the base, or under our turrets
function MilitaryTM:atWall(SQUAD, x, z)
	local ENGAGE = SQUAD.MISSION and SQUAD.MISSION.ENGAGE
	if ENGAGE and ENGAGE.wallAtGoal then
		local GOAL = SQUAD.GOAL
		if GOAL.hold and self:inCircleOf(SQUAD, x, z, GOAL.x, GOAL.z) then
			return true
		end
	end
	if self.baseZone > 0 and self.ai.zonesgm:ZoneAt(x, z) == self.baseZone then
		return true
	end
	return self:UnderTurrets(SQUAD, x, z)
end

function MilitaryTM:UnderTurrets(SQUAD, x, z) --our turrets cover x, z in the layer of the squad there (CoverAM)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	return i ~= nil and self.ai.coveram.COVER[self:layerAt(SQUAD, x, z)]:Get(i) > 0
end

--the army of the enemy known (EnemyAM:ArmyMetal) over its teams: the army of an enemy team, on average
function MilitaryTM:EnemyArmyPerTeam()
	local enemyam, teams = self.ai.enemyam, 0
	for _ in pairs(enemyam.ENEMY_TEAMS) do
		teams = teams + 1
	end
	return enemyam:ArmyMetal() / math.max(teams, 1)
end

--the metal is in overflow and our army is over BANZAI_ARMY times the one of an enemy team, on average
function MilitaryTM:banzai()
	if self.ai.economytm:Now("metal", "excess") <= 0 then
		return false
	end
	local army = 0
	for _, SQUAD in ipairs(self.SQUADS) do
		army = army + SQUAD.force
	end
	return army > 0 and army >= BANZAI_ARMY * self:EnemyArmyPerTeam()
end

--it may retreat: not with its back to the wall, nor in banzai
function MilitaryTM:mayRetreat(SQUAD)
	return not self:atWall(SQUAD, SQUAD.centreX, SQUAD.centreZ) and not self:banzai()
end

-- the kiting (SGO 3, task 8)

--the range of the squad for kiting on the layer: the shortest of its units that shoot there; 0 if none
function MilitaryTM:kitingRange(SQUAD, layer)
	local MEMBERS, range = SQUAD.MEMBERS, math.huge
	for n = 1, #MEMBERS do
		local reach = MEMBERS[n].UNIT.RANGE[layer] or 0
		if reach > 0 and reach < range then
			range = reach
		end
	end
	return range < math.huge and range or 0
end

--an engaged squad fights at a distance (the user, SGO 3 task 8) when its range (kitingRange) is over the one of the
--enemies in contact (seen, armed, mobile, not planes, within its range or its sight if longer; their longest range on the
--layer of the squad) and none of them is faster than its slowest unit; not with its back to the wall (task 1). It keeps
--the closest of them at KITE between their range and its own: closer, SquadsTM takes it back that far (KeepAway);
--farther, no order, so it does not chase beyond its range. True if it kites: no other order in this turn; false
--if it does not, or its road home does not take it that far from them (it fights as without kiting)
function MilitaryTM:kite(SQUAD)
	local x, z = SQUAD.centreX, SQUAD.centreZ
	local layer = self:layerAt(SQUAD, x, z)
	local range = self:kitingRange(SQUAD, layer)
	if range <= 0 or self:atWall(SQUAD, x, z) then
		return false
	end
	local enemyam, speed, reach = self.ai.enemyam, self.squadstm:slowestSpeed(SQUAD), self:contactReach(SQUAD, range)
	local SIGHT, closest, enemyRange = enemyam.SIGHT, reach * reach, 0 ---@type table, number, number
	local ex, ez = nil, nil ---@type number?, number?
	for n = 1, enemyam:InSight() do
		local SEEN = SIGHT[n] --[[@as table]]
		local UNIT = SEEN.UNIT ---@type table
		if UNIT.mtype ~= "air" and not UNIT.isImmobile and UNIT.maxRange > 0 then
			local distance = Toolbox.DistanceSquared(x, z, SEEN.x, SEEN.z)
			if distance <= reach * reach then
				if (UNIT.speed or 0) > speed then
					return false
				end
				enemyRange = mathMax(enemyRange, UNIT.RANGE[layer] or 0)
				if distance <= closest then
					closest, ex, ez = distance, SEEN.x, SEEN.z
				end
			end
		end
	end
	if not ex or enemyRange >= range then
		return false
	end
	local keep = enemyRange + KITE * (range - enemyRange)
	if closest < keep * keep then
		if not self.squadstm:KeepAway(SQUAD, ex, ez, keep) then
			return false
		end
		self.counts.kiteBacks = self.counts.kiteBacks + 1
	end
	self.counts.kites = self.counts.kites + 1
	return true
end

--the turn of an engaged squad: the fight is estimated. First it kites (kite), whatever the estimate, while that works:
--it took no damage in HURT_FRAMES and has no attacker not seen. Else, under EXIT (not in banzai) with its back to the wall
--it gathers at once (a lone unit there dies before MIN_ENGAGE), elsewhere after MIN_ENGAGE it retreats; at EXIT or
--more it kites, if it did not try. True if the turn is done (it kites, gathers or retreats)
function MilitaryTM:turnEngaged(SQUAD, frame)
	local estimate = self:EstimateEngaged(SQUAD, frame)
	self:noteEngagement(SQUAD, estimate, frame)
	local FIGHT = self.FIGHT or self:newFight()
	local kiting = not FIGHT.unseen and frame - SQUAD.hurtFrame >= HURT_FRAMES
	if kiting and self:kite(SQUAD) then
		return true
	end
	if estimate >= EXIT or SQUAD.MISSION.leaves or self:banzai() then
		return not kiting and self:kite(SQUAD)
	end
	if self:atWall(SQUAD, SQUAD.centreX, SQUAD.centreZ) then
		return self:gather(SQUAD, frame)
	end
	if frame - SQUAD.engaged < MIN_ENGAGE then
		return false
	end
	if self:outrun(SQUAD) then --it would be caught: to a turret of ours near, else it fights
		local x, z = self:turretNear(SQUAD)
		if not x then
			self.counts.stood = self.counts.stood + 1
			return false
		end
		self:endMission(SQUAD, "retreat", frame)
		self.RETREATS.turret = self.RETREATS.turret + 1
		self:back(SQUAD, x, z, "turret", nil)
		return true
	end
	self:endMission(SQUAD, "retreat", frame)
	self:retreat(SQUAD)
	return true
end

-- the wall: the force gathers where it has cover

--under EXIT with its back to the wall, or forming and attacked: the squad joins the closest squad of the defense of its
--network (gatherSquad), else goes to the closest place covered by a turret of ours farther from the enemy (coverPoint):
--active, it retreats there; forming, it forms there. False if none: it stays and fights
function MilitaryTM:gather(SQUAD, frame)
	local OTHER = self:gatherSquad(SQUAD)
	if OTHER then
		if SQUAD.MISSION then
			self:endMission(SQUAD, "gather", frame)
		end
		self.counts.gathered = self.counts.gathered + 1
		self.squadstm:merge(SQUAD, OTHER, "gather")
		return true
	end
	local x, z = self:coverPoint(SQUAD)
	if not x then
		return false
	end
	if SQUAD.state ~= "forming" then
		self.RETREATS.cover = self.RETREATS.cover + 1
		self:endMission(SQUAD, "gather", frame)
		self:back(SQUAD, x, z, "cover", nil)
		return true
	end
	local gridgm = self.ai.gridgm
	local moving = gridgm:RawPosToIndex(x, z) == gridgm:RawPosToIndex(SQUAD.rallyX, SQUAD.rallyZ)
	if not moving then --a new place: in another cell than where it forms
		self.RETREATS.cover = self.RETREATS.cover + 1
		SQUAD.rallyX, SQUAD.rallyZ, SQUAD.formFight = x, z, false
		self.squadstm:Order(SQUAD, CMD.MOVE, x, z, math.huge)
	end
	return true
end

--the closest squad of the defense of its network in its fight (within its circle), active, at the wall and reached,
--if together they estimate EXIT or more in the fight of the squad; nil else
function MilitaryTM:gatherSquad(SQUAD)
	local x, z, mtype, circle = SQUAD.centreX, SQUAD.centreZ, SQUAD.mtype, self:Circle(SQUAD)
	local BEST, closest = nil, circle * circle ---@type table?, number
	for _, OTHER in ipairs(self.SQUADS) do
		if
			OTHER ~= SQUAD
			and MilitaryTM.Defends(OTHER)
			and OTHER.mtype == mtype
			and OTHER.state == "active"
			and #OTHER.MEMBERS > 0
		then
			local distance = Toolbox.DistanceSquared(x, z, OTHER.centreX, OTHER.centreZ)
			if
				distance <= closest
				and self:atWall(OTHER, OTHER.centreX, OTHER.centreZ)
				and self.ai.mapgm:Reachable(mtype, x, z, OTHER.centreX, OTHER.centreZ)
			then
				BEST, closest = OTHER, distance
			end
		end
	end
	if BEST and self:Estimate(SQUAD, x, z, self:goalTarget(SQUAD), BEST) >= EXIT then
		return BEST
	end
	return nil
end

--the closest enemy blob in the fight of the squad (within its circle of its middle) that hurts its layer; nil if none
function MilitaryTM:fightEnemy(SQUAD)
	local x, z, blobsam, circle = SQUAD.centreX, SQUAD.centreZ, self.ai.blobsam, self:Circle(SQUAD)
	local layer = self:layerAt(SQUAD, x, z)
	local BEST, closest = nil, math.huge ---@type table?, number
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local hurts = BLOB.KNOWN.THREAT[layer] + BLOB.GUESS.THREAT[layer] > 0
			if hurts and self:inFight(BLOB, x, z, circle) then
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
--contact now). Under EXIT (not in banzai) it gathers (gather: true). Its fight over (formFight), it goes back to where
--it forms (true). False else: it picks a mission, and fights if it has none (fightForming)
function MilitaryTM:turnForming(SQUAD, frame)
	if self:enemyNear(SQUAD) then
		SQUAD.contactFrame = frame
	end
	if SQUAD.contactFrame <= 0 or frame - SQUAD.contactFrame >= QUIET_FRAMES then
		if SQUAD.formFight then
			SQUAD.formFight = false
			self.squadstm:Order(SQUAD, CMD.MOVE, SQUAD.rallyX, SQUAD.rallyZ, math.huge)
			return true
		end
		return false
	end
	return self:EstimateEngaged(SQUAD, frame) < EXIT and not self:banzai() and self:gather(SQUAD, frame)
end

--a squad that forms with no mission, not gathered: the closest enemy of its fight within the reach of a contact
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
	self.squadstm:Order(SQUAD, CMD.FIGHT, BLOB.POS.x, BLOB.POS.z, math.huge)
	return true
end

--an armed mobile blob of the enemy in the fight of the squad, or arriving, goes faster than OUTRUN times its slowest
--unit (its speed measured by BlobsAM)
function MilitaryTM:outrun(SQUAD)
	local x, z, speed = SQUAD.centreX, SQUAD.centreZ, self.squadstm:slowestSpeed(SQUAD) * OUTRUN
	local circle = self:Circle(SQUAD)
	for kind in pairs(MOBILE_KINDS) do
		for _, BLOB in ipairs(self.ai.blobsam:Blobs(kind)) do
			local armed = BLOB.KNOWN.THREAT.G > 0 or BLOB.GUESS.metal > 0
			if armed and (BLOB.speed or 0) > speed then
				if self:inFight(BLOB, x, z, circle) or self:arriving(BLOB, x, z, circle) then
					return true
				end
			end
		end
	end
	return false
end

--the closest turret of ours within RETREAT_TURRET of the squad that it reaches: x, z; nil if none
function MilitaryTM:turretNear(SQUAD)
	local x, z, mapgm = SQUAD.centreX, SQUAD.centreZ, self.ai.mapgm
	local bestX, bestZ, closest = nil, nil, RETREAT_TURRET * RETREAT_TURRET ---@type number?, number?, number
	for _, TURRET in ipairs(self.ai.alliesam.TURRET_LIST) do
		local turretX, turretZ = TURRET.x, TURRET.z
		local distance = Toolbox.DistanceSquared(x, z, turretX, turretZ)
		if distance <= closest and mapgm:Reachable(SQUAD.mtype, x, z, turretX, turretZ) then
			bestX, bestZ, closest = turretX, turretZ, distance
		end
	end
	return bestX, bestZ
end

--on the way, not engaged: an enemy near engages it; the estimate at the target (the blob of an attack, the goal of
--another mission) under EXIT, where its back is not to the wall, makes it retreat (true)
function MilitaryTM:turnOnTheWay(SQUAD, frame)
	if self:enemyNear(SQUAD) then
		self:engage(SQUAD, frame, "near")
		return false
	end
	if SQUAD.MISSION.leaves then --it leaves on its own (a raid)
		return false
	end
	local GOAL, TARGET = SQUAD.GOAL, self:goalTarget(SQUAD)
	local x, z = GOAL.x, GOAL.z
	if TARGET then
		x, z = TARGET.POS.x, TARGET.POS.z
	end
	if self:Estimate(SQUAD, x, z, TARGET) >= EXIT or self:atWall(SQUAD, x, z) then
		return false
	end
	self:endMission(SQUAD, "retreat", frame)
	self:retreat(SQUAD)
	return true
end

-- the retreat

--the place is out of the fight of the squad: farther than its circle (and their radius) from the blobs of the enemy in
--it, from the squad's middle
function MilitaryTM:outOfReach(SQUAD, x, z)
	local blobsam, circle = self.ai.blobsam, self:Circle(SQUAD)
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			if self:inFight(BLOB, SQUAD.centreX, SQUAD.centreZ, circle) and self:inFight(BLOB, x, z, circle) then
				return false
			end
		end
	end
	return true
end

--the place is safe for the squad: out of reach of its fight, and its estimate there ENTER or more
function MilitaryTM:safeAt(SQUAD, x, z)
	return self:outOfReach(SQUAD, x, z) and self:Estimate(SQUAD, x, z, nil) >= ENTER
end

--where a squad retreats: the closest safe place (safeAt) that it reaches, of a turret of ours and an anchor under our
--turrets (UnderTurrets) nearer than the rally point, a squad of ours of its network within RETREAT_JOIN (it joins it
--there), and the first safe point of its road to the rally point (a point every ROUTE_STEP, RoutePoints: T81, in T80
--75-80% of the units dead retreating went to the rally point, more than 20 s away); the rally point only if none.
--x, z, the kind (turret, anchor, squad, road, rally), and the squad to join
function MilitaryTM:RetreatPoint(SQUAD)
	local x, z = SQUAD.centreX, SQUAD.centreZ
	local RALLY, mtype = self.RALLY[SQUAD.mtype], SQUAD.mtype
	local rallyX, rallyZ = RALLY and RALLY.x or SQUAD.rallyX, RALLY and RALLY.z or SQUAD.rallyZ
	local BEST = self.RETREAT_BEST ---@type table
	local rally = Toolbox.DistanceSquared(x, z, rallyX, rallyZ)
	BEST.x, BEST.z, BEST.kind, BEST.JOIN, BEST.distance = nil, nil, "", nil, math.huge
	for _, TURRET in ipairs(self.ai.alliesam.TURRET_LIST) do
		if Toolbox.DistanceSquared(x, z, TURRET.x, TURRET.z) < rally then
			self:retreatCandidate(SQUAD, TURRET.x, TURRET.z, "turret", nil)
		end
	end
	for k = 1, self:Anchors() do
		local ANCHOR = self.ANCHORS[k] --[[@as table]]
		local nearer = Toolbox.DistanceSquared(x, z, ANCHOR.x, ANCHOR.z) < rally
		if nearer and self:UnderTurrets(SQUAD, ANCHOR.x, ANCHOR.z) then
			self:retreatCandidate(SQUAD, ANCHOR.x, ANCHOR.z, "anchor", nil)
		end
	end
	local near = RETREAT_JOIN * RETREAT_JOIN
	for _, OTHER in ipairs(self.SQUADS) do
		local goesOn = OTHER.MISSION and OTHER.MISSION.goesOn --a raid: the units that join it do not fit
		if
			OTHER ~= SQUAD
			and OTHER.mtype == mtype
			and OTHER.state ~= "retreating"
			and #OTHER.MEMBERS > 0
			and not goesOn
		then
			if Toolbox.DistanceSquared(x, z, OTHER.centreX, OTHER.centreZ) < near then
				self:retreatCandidate(SQUAD, OTHER.centreX, OTHER.centreZ, "squad", OTHER)
			end
		end
	end
	local ROUTE = self.ROUTE
	for n = 1, self:RoutePoints(mtype, x, z, rallyX, rallyZ) - 1 do --the last one is the rally point
		local pointX, pointZ = ROUTE[2 * n - 1], ROUTE[2 * n]
		if Toolbox.DistanceSquared(x, z, pointX, pointZ) >= BEST.distance then
			break
		end
		if self:safeAt(SQUAD, pointX, pointZ) then
			BEST.x, BEST.z, BEST.kind, BEST.JOIN, BEST.distance = pointX, pointZ, "road", nil, 0
			break
		end
	end
	local kind = BEST.kind ---@type string set by retreatCandidate, or the road
	if kind ~= "" then
		return BEST.x, BEST.z, kind, BEST.JOIN
	end
	return rallyX, rallyZ, "rally", nil
end

--the place x, z is the retreat point (RETREAT_BEST) if it is closer to the squad than the best so far, it reaches it
--and it is safe there
function MilitaryTM:retreatCandidate(SQUAD, x, z, kind, JOIN)
	local BEST = self.RETREAT_BEST
	local distance = Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z)
	if distance >= BEST.distance or not self.ai.mapgm:Reachable(SQUAD.mtype, SQUAD.centreX, SQUAD.centreZ, x, z) then
		return
	end
	if self:safeAt(SQUAD, x, z) then
		BEST.x, BEST.z, BEST.kind, BEST.JOIN, BEST.distance = x, z, kind, JOIN, distance
	end
end

--MOVE to its retreat point (RetreatPoint)
function MilitaryTM:retreat(SQUAD)
	local x, z, kind, JOIN = self:RetreatPoint(SQUAD)
	self.RETREATS[kind] = self.RETREATS[kind] + 1
	self:back(SQUAD, x, z, kind, JOIN)
end

--MOVE to x, z, retreating, its wounded to be repaired; there (Idle) or once the order is dropped, it is back
--(backThere)
function MilitaryTM:back(SQUAD, x, z, kind, JOIN)
	SQUAD.state, SQUAD.backFrame = "retreating", spGetGameFrame()
	SQUAD.backX, SQUAD.backZ, SQUAD.backKind, SQUAD.backJoin = x, z, kind, JOIN or false
	local road = self.ai.pathgm:RoadLength(SQUAD.mtype, self.ai.allyId, SQUAD.centreX, SQUAD.centreZ, x, z)
	self.squadstm:Order(SQUAD, CMD.MOVE, x, z, road)
	self:WoundedRetreat(SQUAD)
end

--at its retreat point: at the rally point it forms (or joins the squad that forms); it joins the squad it retreated to
--if that one is still near; elsewhere it forms there, and picks again at its turn (else it goes to the rally point)
function MilitaryTM:backThere(SQUAD)
	self:WoundedRetreat(SQUAD)
	if SQUAD.gone then
		return
	end
	local JOIN = SQUAD.backJoin
	if SQUAD.backKind == "rally" or SQUAD.backKind == "home" then
		self.squadstm:toForming(SQUAD)
	elseif JOIN and not JOIN.gone and JOIN.mtype == SQUAD.mtype and JOIN.state ~= "retreating" then
		self.squadstm:merge(SQUAD, JOIN)
	else
		SQUAD.state = "forming"
	end
end

-- the target, and following it

--the target of an attack: the blob of the goal, or one of its kind that holds the cell of the goal; nil if gone
function MilitaryTM:target(GOAL)
	local blobsam = self.ai.blobsam ---@type table
	return blobsam:BlobByID(GOAL.blobId) or blobsam:BlobAt(GOAL.blobKind, GOAL.cell)
end

function MilitaryTM:goalTarget(SQUAD) --the blob that its mission goes to, nil if none
	if SQUAD.MISSION and SQUAD.MISSION.follows then
		return self:target(SQUAD.GOAL)
	end
	return nil
end

--the target of an attack is farther than REACHED from the goal: the goal goes there, and the squad FIGHTs to it (true);
--an attack whose target went where the squad does not reach is over (true)
function MilitaryTM:follow(SQUAD)
	local BLOB = self:goalTarget(SQUAD)
	if not BLOB then
		return false
	end
	local GOAL, x, z = SQUAD.GOAL, BLOB.POS.x, BLOB.POS.z
	if Toolbox.DistanceSquared(x, z, GOAL.x, GOAL.z) <= MilitaryTM.REACHED * MilitaryTM.REACHED then
		return false
	end
	if not self.ai.mapgm:Reachable(SQUAD.mtype, SQUAD.centreX, SQUAD.centreZ, x, z) then
		self:endMission(SQUAD, "over", spGetGameFrame())
		self:afterMission(SQUAD)
		return true
	end
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.cell = x, z, BLOB.id, self.ai.gridgm:RawPosToIndex(x, z)
	if SQUAD.waiting then --it waits for its force: its goal follows, it does not (military_route.lua)
		return false
	end
	SQUAD.arrived = false
	self.squadstm:Order(SQUAD, CMD.FIGHT, x, z, mathSqrt(Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z)))
	return true
end

-- the record of an engagement (its line is in the black box)

--what the fight was at its start: for the black box also what started it, where the squad was (SquadPlace), how far
--from the base centre, and how many blobs with units seen were in it
function MilitaryTM:startEngagement(SQUAD, frame, by)
	local RECORD = SQUAD.LOG.ENGAGEMENT
	local estimate = self:EstimateEngaged(SQUAD, frame)
	local FIGHT = self.FIGHT or self:newFight()
	RECORD.frame, RECORD.estimate, RECORD.least = frame, estimate, estimate
	RECORD.unseen = FIGHT.unseen
	RECORD.ours, RECORD.enemy = FIGHT.ours, FIGHT.enemy
	RECORD.units, RECORD.lost, RECORD.killed = #SQUAD.MEMBERS, 0, 0
	RECORD.squadLost, RECORD.armedKilled, RECORD.armedLost = 0, 0, 0
	RECORD.buildingsKilled, RECORD.buildingsLost, RECORD.earlyLost, RECORD.earlySquadLost = 0, 0, 0, 0
	RECORD.by, RECORD.place, RECORD.known = by or "", self:SquadPlace(SQUAD), FIGHT.known
	RECORD.base = self:BaseDistance(SQUAD.centreX, SQUAD.centreZ)
	RECORD.turrets, RECORD.blobs = FIGHT.turrets, FIGHT.blobs
	RECORD.x, RECORD.z = SQUAD.centreX, SQUAD.centreZ
	RECORD.seen = self:seenGround(SQUAD.centreX, SQUAD.centreZ, FIGHT.radius)
	RECORD.age = frame - self.ai.blobsam:BuiltFrame("G")
	self:noteLeast(SQUAD, RECORD, frame)
	self.ENGAGED.started = self.ENGAGED.started + 1
	if SQUAD.interpose then
		SQUAD.LOG.INTERPOSE.engaged = true
	end
end

--where an active squad is: chase (a garrison after an enemy), interpose (a garrison between a blob and our things),
--wait (for its force), anchor (a garrison there), goal
--(arrived), way (on its way); else its state (forming, retreating)
function MilitaryTM:SquadPlace(SQUAD)
	if SQUAD.state ~= "active" then
		return SQUAD.state
	elseif SQUAD.chase then
		return "chase"
	elseif SQUAD.interpose then
		return "interpose"
	elseif SQUAD.waiting then
		return "wait"
	elseif SQUAD.arrived then
		return SQUAD.GOAL.hold and "anchor" or "goal"
	end
	return "way"
end

function MilitaryTM:BaseDistance(x, z) --elmos from the base centre, -1 without one
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	return baseX and mathSqrt(Toolbox.DistanceSquared(x, z, baseX, baseZ)) or -1
end

--the lowest estimate of it (and the fight then, for the black box), and an attacker not seen in it
function MilitaryTM:noteEngagement(SQUAD, estimate, frame)
	local RECORD = SQUAD.LOG.ENGAGEMENT
	if estimate < RECORD.least then
		RECORD.least = estimate
		self:noteLeast(SQUAD, RECORD, frame)
	end
	RECORD.unseen = RECORD.unseen or (self.FIGHT ~= nil and self.FIGHT.unseen)
end

--the fight just estimated (self.FIGHT) is the one of the lowest estimate of the engagement: what was in it, for the
--black box (SGO 3, task 6: why the estimate at the start is optimistic)
function MilitaryTM:noteLeast(SQUAD, RECORD, frame)
	local FIGHT = self.FIGHT or self:newFight()
	RECORD.leastTurrets, RECORD.leastBlobs, RECORD.leastKnown = FIGHT.turrets, FIGHT.blobs, FIGHT.known
	RECORD.leastUnits, RECORD.leastFrame = #SQUAD.MEMBERS, frame
	RECORD.leastOurs, RECORD.leastEnemy = FIGHT.ours, FIGHT.enemy
	RECORD.moved = mathSqrt(Toolbox.DistanceSquared(RECORD.x, RECORD.z, SQUAD.centreX, SQUAD.centreZ))
	RECORD.leastSeen = self:seenGround(SQUAD.centreX, SQUAD.centreZ, FIGHT.radius)
	RECORD.leastAge = frame - self.ai.blobsam:BuiltFrame("G")
end

--the metal of the mobile enemies on the ground that EnemyAM counted at its last turn within circle of x, z: the armed
--ones seen, and the dots of the radar at the metal it guesses (for the black box: against the enemy of the fight, are
--the blobs late?)
function MilitaryTM:seenGround(x, z, circle)
	local enemyam, radius, metal = self.ai.enemyam, circle * circle, 0 ---@type table, number, number
	for _, ENEMY in ipairs(enemyam.LIST) do
		local UNIT = ENEMY.UNIT
		if ENEMY.INDEX and ENEMY.layer == "G" and Toolbox.DistanceSquared(x, z, ENEMY.x, ENEMY.z) <= radius then
			if not UNIT then
				metal = metal + enemyam:DotMetal(ENEMY)
			elseif UNIT.maxRange > 0 then
				metal = metal + UNIT.metalCost
			end
		end
	end
	return metal
end

--how it ended: quiet (no contact), retreat, dead, or the mission ended otherwise (over: its target is gone; timeout,
--urgent, repair). The black box has its line engage: the squad, its start and end, the two sides then (metal: ours, the
--squad and our turrets; enemy), the estimate then and the lowest, the units then and now, the metal lost and killed
--near it meanwhile, how it ended, and whether an attacker not seen was counted in it (unseen); then the metal of our
--turrets and the enemy blobs in the fight at the start, and at the lowest estimate (least*: turrets, blobs, those seen,
--units of the squad, the two sides, the frames since the start, the elmos the squad went); the metal of the mobile
--enemies on the ground seen by EnemyAM, and the age of the blobs, then and at the lowest.
--Last, the count without what is not of the fight: the metal of the units of the squad lost (slost), of the mobile and
--armed enemies killed and of ours lost (ekill, elost), of the buildings of both (bkill, blost), each death shared among
--the engaged squads of the team near it; and what was lost while the squad could not retreat, in its first MIN_ENGAGE
--frames (early: of ours mobile and armed; searly: of the squad)
function MilitaryTM:endEngagement(SQUAD, how, frame)
	local ENGAGED = self.ENGAGED
	ENGAGED[how] = (ENGAGED[how] or 0) + 1
	if not DebugGM.BLACKBOX then
		return
	end
	local RECORD = SQUAD.LOG.ENGAGEMENT
	local text = string.format(
		"squad=%d mtype=%s mission=%s start=%d end=%d ours=%d enemy=%d estimate=%.2f least=%.2f"
			.. " units=%d left=%d lost=%d killed=%d how=%s unseen=%d by=%s place=%s base=%d known=%d hold=%d"
			.. " turrets=%d blobs=%d lturrets=%d lblobs=%d lknown=%d lunits=%d lours=%d lenemy=%d"
			.. " lframes=%d moved=%d seen=%d age=%d lseen=%d lage=%d"
			.. " slost=%d ekill=%d elost=%d bkill=%d blost=%d early=%d searly=%d",
		SQUAD.id,
		SQUAD.mtype,
		SQUAD.MISSION and SQUAD.MISSION.name or SQUAD.LOG.TRIP.mission,
		RECORD.frame,
		frame,
		math.floor(RECORD.ours),
		math.floor(RECORD.enemy),
		math.min(RECORD.estimate, 99),
		math.min(RECORD.least, 99),
		RECORD.units,
		#SQUAD.MEMBERS,
		RECORD.lost,
		RECORD.killed,
		how,
		RECORD.unseen and 1 or 0,
		RECORD.by,
		RECORD.place,
		math.floor(RECORD.base),
		RECORD.known,
		SQUAD.GOAL.hold and 1 or 0,
		math.floor(RECORD.turrets),
		RECORD.blobs,
		math.floor(RECORD.leastTurrets),
		RECORD.leastBlobs,
		RECORD.leastKnown,
		RECORD.leastUnits,
		math.floor(RECORD.leastOurs),
		math.floor(RECORD.leastEnemy),
		RECORD.leastFrame - RECORD.frame,
		math.floor(RECORD.moved),
		math.floor(RECORD.seen),
		RECORD.age,
		math.floor(RECORD.leastSeen),
		RECORD.leastAge,
		math.floor(RECORD.squadLost),
		math.floor(RECORD.armedKilled),
		math.floor(RECORD.armedLost),
		math.floor(RECORD.buildingsKilled),
		math.floor(RECORD.buildingsLost),
		math.floor(RECORD.earlyLost),
		math.floor(RECORD.earlySquadLost)
	)
	DebugGM.BB(frame, self.teamId, "engage", text)
end

--a unit died at x, z (for the black box only, MilitaryTM:UnitDead): its metal is lost (of our alliance) or killed (of
--the enemy) in every engagement of ours whose circle reaches it; and in equal parts among them, for the count of
--the mobile and armed units and of the buildings apart (endEngagement)
function MilitaryTM:engageDeath(UNIT, x, z, ours, enemy)
	if not ours and not enemy then
		return
	end
	local SQUADS, near = self.SQUADS, 0
	for _, SQUAD in ipairs(SQUADS) do
		if SQUAD.engaged and self:inCircle(SQUAD, x, z) then
			near = near + 1
		end
	end
	if near == 0 then
		return
	end
	local share, building = UNIT.metalCost / near, UNIT.isImmobile
	local armed, frame = not building and UNIT.maxRange > 0, spGetGameFrame()
	for _, SQUAD in ipairs(SQUADS) do
		if SQUAD.engaged and self:inCircle(SQUAD, x, z) then
			local RECORD = SQUAD.LOG.ENGAGEMENT
			if ours then
				RECORD.lost = RECORD.lost + UNIT.metalCost
				if building then
					RECORD.buildingsLost = RECORD.buildingsLost + share
				elseif armed then
					RECORD.armedLost = RECORD.armedLost + share
					if frame - RECORD.frame < MIN_ENGAGE then
						RECORD.earlyLost = RECORD.earlyLost + share
					end
				end
			else
				RECORD.killed = RECORD.killed + UNIT.metalCost
				if building then
					RECORD.buildingsKilled = RECORD.buildingsKilled + share
				elseif armed then
					RECORD.armedKilled = RECORD.armedKilled + share
				end
			end
		end
	end
end

--a unit of an engaged squad is dead (for the black box only, MilitaryTM:Remove): its metal is lost by the squad, and
--early if in the first MIN_ENGAGE frames of the engagement
function MilitaryTM:memberLost(behaviour)
	local SQUAD = behaviour.squad
	if not SQUAD or not SQUAD.engaged or behaviour.support or behaviour.isScout then
		return
	end
	local RECORD, metal = SQUAD.LOG.ENGAGEMENT, behaviour.UNIT.metalCost
	RECORD.squadLost = RECORD.squadLost + metal
	if spGetGameFrame() - RECORD.frame < MIN_ENGAGE then
		RECORD.earlySquadLost = RECORD.earlySquadLost + metal
	end
end
