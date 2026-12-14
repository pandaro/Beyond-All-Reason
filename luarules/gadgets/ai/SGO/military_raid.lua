--the mission raid of MilitaryTM (T78; T80: as the user made them, 10 December 2026). Only the raiders (ArmyGM: fast
--and cheap for their level) take it, and a squad of raid is of one kind of unit: the kind of raider with the most metal
--in the squad (raidKind); the others stay forming, and other kinds make other squads. The same speed, the same road and
--the same start keep them together: no waits on the way ("i raid sono veloci").
--The targets: what is isolated and free, and the concentrations of it if a safe road reaches them (decisions 42 and D,
--order 14): first what has buildpower (its builders and the units that repair, in sight, and its nano turrets: rank 1),
--then all the rest that is unarmed (rank 2), never the walls; the armed units are for the fights. A target of a lower
--rank comes first, then the score; in an open order raid of StrategyAM, those within
--RAID_ORDER_RADIUS of its point (the point itself if none is known). The score of a target for the squad:
--  value = the metal of the targets within RAID_GROUP of it, itself too (a concentration is worth more)
--  guard = RAID_RISK_HALF / (RAID_RISK_HALF + risk), risk: the threat where it is (ThreatAM, the turrets too)
--  away = army / (army + RAID_ARMY_HALF), army: the seconds for the closest armed mobile blob of the enemy to come
--         to it, at its speed (ARMY_SPEED at least); 1 without one
--  safe = RAID_DANGER_HALF / (RAID_DANGER_HALF + danger), danger: the elmos of its road (PathGM with the costs of
--         RaidCosts) within the reach of the blobs that shoot
--  score = value * guard * away * safe / (seconds of the road at the speed of the raiders + RAID_TIME)
--A builder is a target only within RAID_BUILDER_SECONDS in a straight line: farther, it is gone when the raid comes.
--The RAID_CHOICES best by the score with a straight road and no danger have their road looked at; the best of them that
--the raiders reach, whose need they have and where they are in time (the kill, the health of the target over the dps
--of the raiders, before the army comes: the user, "il tempo per uccidere il bersaglio è minore del tempo d'arrivo dei
--nemici"; the road is in the score) is the goal. The need: the metal with which the estimate at the
--target is RAID_ENTER, at least RAID_UNITS raiders.
--The way: the squad gathers first at its middle unit (MOVE, if one is farther than RAID_GATHER), then every unit has the
--whole dearer road in its queue, MOVE from turn to turn, and at the end ATTACK on the target if it is in sight, else
--FIGHT there (queueRoad).
--Surprise and exit, at every turn (what we see changes): the estimate at the squad under RAID_ENTER means more than we
--thought is there. With its target in its circle the raid goes on only if it is in time: the seconds to kill the
--target under the seconds for the army to come in its circle; else, and on the way, all leave together at once
--(left): to the next target that it is in
--time for, far from them, or home along the dearer road. Once the target is gone it chains: the next target from where
--it is.
--With no target, ESCORT_UNITS raiders GUARD a builder of ours that builds farther than ESCORT_DISTANCE from the base
--centre, until it comes back within half of that, dies, or a target is there. Raids and escorts take RAID_SHARE of the
--metal of our squads at most: the cheap and fast units are most of the army of level 1. The black box has a line raid
--at the end of every raid.
--Suspended (decision 83, order 23): with RAIDS false the mission raid is not offered (nor its escort of raiders),
--RaidWant is 0 and the consideration raid of CompositionTM is 1 for every unit; the raiders are units of the attack
--like the others, in the lines of the squad that forms (military_escort.lua)

--the switch of the raids: false, no mission raid (decision 83: only the attack, until attack and defense are right)
local RAIDS = false
MilitaryTM.RAIDS = RAIDS

local LEVEL_RANK = { urgent = 1, high = 2, normal = 3, hold = 4 } ---@type table<string, integer> the first first (was of StrategyAM)

--TEMPORARY: the numbers of the raid. Force and value are in metal
local RAID_ENTER = 1.26 --@tune 1.1 1.58 estimate at the target over which a raid goes, and under which it must be in time
local RAID_UNITS = 3 --@tune 2 6 raiders at least in a raid (their metal, of the cheapest)
local RAID_ORDER_RADIUS = 6 --@tune 3 12 cells from the point of an order of StrategyAM where its targets are
local RAID_GROUP = 600 --@tune 300 1200 elmos from a target within which the other targets add their metal to its value
local RAID_RISK_HALF = 100 --@tune 50 300 the threat (metal) where a target is at which it is worth half
local RAID_ARMY_HALF = 20 --@tune 10 40 seconds for an army of the enemy to come to a target at which it is worth half
local ARMY_SPEED = 50 --@tune 30 90 elmos a second of an army of the enemy whose speed is not measured (it stands)
local RAID_DANGER_HALF = 800 --@tune 400 1600 elmos of a road within the reach of blobs that shoot at which a target is worth half
local RAID_TIME = 30 --@tune 15 60 seconds added to the road: the closest targets are not all
local RAID_CHOICES = 4 --@tune 2 8 the best targets by score whose road and need are looked at
local RAID_BUILDER_SECONDS = 20 --@tune 10 40 seconds in a straight line within which a builder is a target: it moves
local RAID_GATHER = 300 --@tune 150 600 elmos from its middle unit beyond which a unit makes the squad gather before it goes
local RAID_LOOK_FRAMES = 60 --@tune 30 120 frames between two looks at the targets of the team
local LEFT_FRAMES = 900 --@tune 450 1800 frames a target left is not taken again
local ROUTE_COST = 60 --@tune 24 240 added to a step into a cell within the reach of a blob that shoots (a straight step is 12)
local ROUTE_MARGIN = 200 --@tune 100 400 elmos beyond the range of a blob where its cells are dearer
local ROUTE_REACH = 400 --@tune 200 800 the least range of a blob for its cells, a mobile one (BlobsAM knows the range of buildings)
local ROUTE_STEP = 400 --elmos between two points of a road whose danger is measured
local ESCORT_UNITS = 2 --@tune 1 2 raiders that guard a builder
local ESCORT_DISTANCE = 0.17 --@tune 0.08 0.34 of the diagonal of the map: from the base centre beyond which a builder is escorted
local RAID_SHARE = 0.3 --@tune 0.15 0.5 share of the metal of our squads at most in raids and escorts (the raiders are most of the army of level 1)
local RAID_WANT_HALF = 4 --@tune 2 8 the demand of raids at which the raiders wanted are half of RAID_SHARE (RaidWant)
local RAID_ORDER_DEMAND = 3 --@tune 1 6 the demand of an open order raid of StrategyAM, as undefended targets
--the categories of ArmyGM of the enemy economy that a raid takes, and of the builders
---@type table<string, boolean>
local ECONOMY = {
	mex = true,
	wind = true,
	solar = true,
	tidal = true,
	geo = true,
	fusion = true,
	converter = true,
	estor = true,
	mstor = true,
}
local BUILDERS = { con = true, engineer = true } ---@type table<string, boolean> for the record (raidKill)
--the categories of ArmyGM that are never a target of a raid: the walls (decision D), the mines, what nobody fights
local NO_TARGET = { wall = true, mine = true, object = true } ---@type table<string, boolean>
local KINDS = { "STATIC", "G", "S" } --the blobs that make a road dearer
local CAUGHT_KINDS = { "G", "A", "S" } --the mobile blobs that may catch a raid on its way (raidCaught)

local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt
local mathMax = math.max
local mathMin = math.min
local HUGE = math.huge

local MISSION = {
	name = "raid",
	mode = "raid", --its own way (MISSION.Go): gathered, then the dearer road in the queue of every unit
	endsOnArrival = false,
	engagesOnArrival = true,
	follows = false,
	avoids = false,
	joins = false,
	leaves = true, --no retreat of military_engage.lua: it leaves on its own (raidExit)
	goesOn = true, --a retreat does not join it: the units that join it do not fit
	unfollowed = true, --too fast for the supports
	OPTION = {
		name = "military:raid",
		family = "military",
		mode = "raid",
		CONSIDERATIONS = {
			{ input = "raidReady", curve = "linear", from = 0, to = 1 },
		},
	},
}
if RAIDS then
	MilitaryTM.MISSIONS.raid = MISSION
end

--the state of a squad for the raid: the kind of its raiders (raidKind), at the frame kindFrame with kindCount units of
--kindForce; the last look of an escort at the targets
function MISSION.NewState()
	return { kind = false, kindFrame = -1, kindCount = 0, kindForce = 0, look = 0 }
end

--the record of its line raid (DebugGM.BLACKBOX)
function MISSION.NewLog()
	return {
		on = false,
		frame = 0,
		units = 0,
		force = 0,
		killed = 0,
		eco = 0,
		kind = "",
		target = "",
		order = "",
		mode = "",
		def = "", --the kind of its raiders
		stayed = 0, --the turns it went on after a surprise, in time
	}
end

local function isRaider(behaviour)
	return behaviour.UNIT.raider == true and not behaviour.isScout
end

--the kind of raider of the squad: the name of its raiders with the most metal (of two as much, the first name); kept
--while the squad has the same units at the frame. False if it has none
local function raidKind(SQUAD)
	return MilitaryTM.SquadKind(SQUAD, SQUAD.STATE.raid, isRaider)
end

function MISSION.Init(tm)
	tm:initRaids()
end

function MISSION.Killed(tm, UNIT, x, z)
	tm:raidKill(UNIT, x, z)
end

function MISSION.Accepts(behaviour) --a squad with a raider in it: the raiders take it
	return behaviour ~= nil and not behaviour.isScout
end

--a raider, of the kind of the squad (raidKind) if a squad is given
function MISSION.Fits(behaviour, SQUAD)
	local UNIT = behaviour.UNIT
	return UNIT.raider == true and not behaviour.isScout and (SQUAD == nil or UNIT.name == raidKind(SQUAD))
end

function MISSION.Need(_, _, GOAL)
	return GOAL.need
end

--the best target that the raiders of the squad take; else a builder to escort
function MISSION.Choose(tm, SQUAD, x, z, GOAL)
	return tm:chooseRaid(SQUAD, x, z, GOAL) or tm:chooseEscort(SQUAD, x, z, GOAL)
end

--a target is over once dead or no longer known; an escort once its builder is dead, back near the base, or idle
function MISSION.Over(tm, _, GOAL)
	if GOAL.builder > 0 then
		return not tm:escortGoesOn(GOAL.builder)
	end
	if GOAL.raidKind == "order" then
		return not tm:orderOpen(GOAL.raidOrder)
	end
	return not tm:targetAlive(GOAL.raidId, GOAL.raidKind)
end

--the most units of a squad of the mission: ESCORT_UNITS for an escort
function MISSION.Units(_, _, GOAL)
	return GOAL.builder > 0 and ESCORT_UNITS or nil
end

--the way: GUARD the builder for an escort; else gathered, then along the dearer road (raidStart)
function MISSION.Go(tm, SQUAD)
	local GOAL = SQUAD.GOAL
	if GOAL.builder <= 0 then
		tm:raidStart(SQUAD)
		return true
	end
	SQUAD.phase, SQUAD.arrived = "guard", true --an escort never arrives: it follows
	if SQUAD.dirty then
		tm.squadstm:rebuild(SQUAD)
	end
	tm.squadstm:CountOrder(SQUAD)
	SQUAD.serial, SQUAD.timeout = SQUAD.serial + 1, HUGE
	tm.squadstm:OnUnit(SQUAD.IDS, CMD.GUARD, GOAL.builder)
	return true
end

--at its turn: an escort ends once its raiders could take a target, looked at every RAID_LOOK_FRAMES. A raid with its
--target in its circle has arrived; a surprise that it is not in time for makes all leave (raidExit); a squad
--that gathers goes once STEP_SHARE of it is there, or its order is dropped. True: the turn is done
function MISSION.Turn(tm, SQUAD, frame)
	local GOAL = SQUAD.GOAL
	if GOAL.builder > 0 then
		local STATE = SQUAD.STATE.raid
		if frame - STATE.look < RAID_LOOK_FRAMES then
			return false
		end
		STATE.look = frame
		if tm:chooseRaid(SQUAD, SQUAD.centreX, SQUAD.centreZ, tm.NEXT) then --its raiders could raid
			tm:endMission(SQUAD, "over", frame)
			tm:afterMission(SQUAD)
			return true
		end
		return false
	end
	local TRIP = SQUAD.LOG.TRIP --its arrival, for the line raid: it ATTACKs there, it is never idle at the goal
	local near = tm:inCircle(SQUAD, GOAL.x, GOAL.z)
	if near and TRIP.on and TRIP.arrived < 0 then
		TRIP.arrived = frame - TRIP.frame
	end
	if tm:raidExit(SQUAD, frame) then
		return true
	end
	if SQUAD.phase == "gather" then
		if tm.squadstm:IdleAt(SQUAD, SQUAD.waitX, SQUAD.waitZ) or frame >= SQUAD.timeout then
			tm:raidRoad(SQUAD)
		end
		return true
	end
	return false
end

--its trip ended (how: ENDS of military_tm.lua): a failure (MilitaryTM.FAILURES: it left, retreated, died, did not
--arrive) goes to the trace of its target for LEFT_FRAMES, against any force; the line raid of the black box
function MISSION.Ended(tm, SQUAD, how, frame, outcome)
	local RAID = SQUAD.LOG.raid
	if not RAID.on then
		return
	end
	RAID.on = false
	tm.RAID_ENDS[how] = (tm.RAID_ENDS[how] or 0) + 1
	if MilitaryTM.FAILURES[outcome] and SQUAD.GOAL.raidId > 0 then
		tm:Fail("raid", SQUAD.GOAL.raidId, frame, LEFT_FRAMES, RAID.force, nil, SQUAD.LOG.TRIP.lost)
	end
	if not DebugGM.BLACKBOX then
		return
	end
	local TRIP = SQUAD.LOG.TRIP
	local road = TRIP.road < HUGE and math.floor(TRIP.road) or -1
	local arrived = TRIP.on and TRIP.arrived or -1 --the frames to the target, -1 if it did not arrive
	local text = string.format(
		"squad=%d target=%s kind=%s order=%s units=%d force=%d killed=%d eco=%d lost=%d frames=%d mode=%s road=%d"
			.. " arrived=%s frames_per_1000=%d def=%s stayed=%d how=%s id=%d outcome=%s",
		SQUAD.id,
		RAID.target,
		RAID.kind,
		RAID.order,
		RAID.units,
		RAID.force,
		RAID.killed,
		RAID.eco,
		SQUAD.LOG.TRIP.lost,
		frame - RAID.frame,
		RAID.mode,
		road,
		arrived >= 0 and "yes" or "no",
		(arrived >= 0 and road > 0) and math.floor(arrived * 1000 / road) or -1,
		RAID.def,
		RAID.stayed,
		how == "over" and (RAID.kind == "escort" and "escort" or "chain") or how,
		SQUAD.GOAL.raidId,
		outcome
	)
	DebugGM.BB(frame, tm.teamId, "raid", text)
end

--it starts: its record
function MISSION.Started(tm, SQUAD, frame)
	local RAID, GOAL = SQUAD.LOG.raid, SQUAD.GOAL
	RAID.on, RAID.frame, RAID.units, RAID.force, SQUAD.STATE.raid.look = true, frame, #SQUAD.MEMBERS, SQUAD.force, frame
	RAID.killed, RAID.eco, RAID.stayed = 0, 0, 0
	RAID.kind = GOAL.builder > 0 and "escort" or GOAL.raidKind
	RAID.target = GOAL.builder > 0 and tostring(GOAL.builder) or tostring(GOAL.raidId)
	RAID.order = GOAL.raidOrder ~= "" and GOAL.raidOrder or "-"
	RAID.mode = RAID.kind == "escort" and "guard" or "raid"
	RAID.def = raidKind(SQUAD) or "-"
	tm.counts.raids = tm.counts.raids + 1
end

-- the input of TacticTM

TacticTM.AddInput("raidReady", function(tactic, SQUAD) --of the squad that picks: RaidReady
	return tactic.ai.militarytm:RaidReady(SQUAD)
end, true)

if RAIDS then
	TacticTM.AddOption(MISSION.OPTION)
end

--1 if the squad has a raider and a target or a builder to escort is there, else 0
function MilitaryTM:RaidReady(SQUAD)
	if not RAIDS or not SQUAD or self:fitCount(SQUAD, MISSION.Fits) == 0 or self:raidsFull(SQUAD) then
		return 0
	end
	return (self:raidTargetFor(SQUAD) or self:escortFor(SQUAD)) and 1 or 0
end

--the raids and escorts but the squad have RAID_SHARE of the metal of our squads, or more
function MilitaryTM:raidsFull(SQUAD)
	local raids, army = 0, 0 ---@type number, number
	for _, OTHER in ipairs(self.SQUADS) do
		army = army + OTHER.force
		if OTHER ~= SQUAD and OTHER.MISSION == MISSION then
			raids = raids + OTHER.force
		end
	end
	return raids >= RAID_SHARE * army
end

-- what CompositionTM asks

--the share of the metal of the army that the raiders should be, a curve of the demand of raids: RAID_SHARE * demand /
--(demand + RAID_WANT_HALF), 0 without demand, half of RAID_SHARE at RAID_WANT_HALF, RAID_SHARE at the most. The demand:
--the targets of the team with no threat where they are, RAID_ORDER_DEMAND for an open order raid, and the builders of
--ours to escort. Again every RAID_LOOK_FRAMES
function MilitaryTM:RaidWant()
	if not RAIDS then
		return 0
	end
	local frame = spGetGameFrame()
	if frame - self.raidWantFrame < RAID_LOOK_FRAMES then
		return self.raidWant
	end
	local TARGETS, gridgm, threatam = self.RAID_TARGETS, self.ai.gridgm, self.ai.threatam ---@type table, table, table
	local demand = 0 ---@type number
	for n = 1, self:RaidTargets() do
		local TARGET = TARGETS[n] --[[@as table]]
		local i = gridgm:RawPosToIndex(TARGET.x, TARGET.z)
		if i and threatam:ThreatFor(TARGET.UNIT, i) <= 0 then
			demand = demand + 1
		end
	end
	if self:raidOrder() then
		demand = demand + RAID_ORDER_DEMAND
	end
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		if self:escorted(builder.id) then
			demand = demand + 1
		end
	end
	self.raidWant, self.raidDemand, self.raidWantFrame = RAID_SHARE * demand / (demand + RAID_WANT_HALF), demand, frame
	return self.raidWant
end

-- the targets of the team

function MilitaryTM:initRaids()
	self.RAID_TARGETS = {} ---@type table[] the targets of the team at the last look: reused
	self.raidTargetCount, self.raidLook = 0, -RAID_LOOK_FRAMES ---@type integer, integer
	self.RAID_ENDS = {} ---@type table<string, integer> how the raids ended
	self.RAID_SCORES = {} ---@type number[] of the targets, for the squad that chooses
	self.raidCostsFrame = 0 ---@type integer
	self.raidWant, self.raidDemand, self.raidWantFrame = 0, 0, -RAID_LOOK_FRAMES ---@type number, number, integer
end

--the target is alive and known: a building seen, or a mobile unit (builder, mobile) in sight or on the radar
function MilitaryTM:targetAlive(unitID, kind)
	local enemyam = self.ai.enemyam
	if kind == "builder" or kind == "mobile" then
		return enemyam.ENEMIES[unitID] ~= nil and enemyam:Alive(unitID)
	end
	return enemyam.STATICS[unitID] ~= nil
end

function MilitaryTM:orderOpen(key) --the order of StrategyAM of the team with the key is open
	local strategyam = self.ai.strategyam ---@type table?
	for _, ORDER in ipairs(strategyam and strategyam:Orders(self.teamId) or {}) do
		if ORDER.key == key then
			return true
		end
	end
	return false
end

--a target of the team: where, its unit, kind (mex, eco, radar, nano, static; builder, mobile), its rank (1 with
--buildpower, 2 else), its metal and the seconds for the army of the enemy to come there (armyTime: to the target
--itself, no squad is chosen yet)
function MilitaryTM:addRaidTarget(unitID, UNIT, x, z, kind, rank)
	local n = self.raidTargetCount + 1
	local TARGET = self.RAID_TARGETS[n] or {}
	self.RAID_TARGETS[n], self.raidTargetCount = TARGET, n
	TARGET.id, TARGET.x, TARGET.z, TARGET.kind, TARGET.UNIT, TARGET.rank = unitID, x, z, kind, UNIT, rank
	TARGET.value, TARGET.army, TARGET.worth = UNIT.metalCost, self:armyTime(x, z, 0), 0
end

--the targets of the team, every RAID_LOOK_FRAMES: the unarmed buildings seen (the nano turrets of rank 1), and the
--unarmed units in sight (EnemyAM:InSight; the builders, rank 1); never NO_TARGET. The value of each is the metal of the
--targets within RAID_GROUP of it, itself too
function MilitaryTM:RaidTargets()
	local frame = spGetGameFrame()
	if frame - self.raidLook < RAID_LOOK_FRAMES then
		return self.raidTargetCount
	end
	self.raidLook, self.raidTargetCount = frame, 0
	self:forgetFailed("raid", frame) --the targets left that died or went out of sight too
	local enemyam = self.ai.enemyam
	for unitID, BUILDING in pairs(enemyam.STATICS) do
		local UNIT = BUILDING.UNIT
		local category = UNIT.category
		if UNIT.maxRange <= 0 and not NO_TARGET[category] and not self:Failed("raid", unitID, frame) then
			local kind = (category == "mex" or category == "radar" or category == "nano") and category
				or ECONOMY[category] and "eco"
				or "static"
			self:addRaidTarget(unitID, UNIT, BUILDING.POS.x, BUILDING.POS.z, kind, category == "nano" and 1 or 2)
		end
	end
	local SIGHT = enemyam.SIGHT ---@type table[]
	for n = 1, enemyam:InSight() do
		local ENEMY = SIGHT[n] --[[@as table]]
		local UNIT = ENEMY.UNIT
		if UNIT.maxRange <= 0 and not NO_TARGET[UNIT.category] and not self:Failed("raid", ENEMY.id, frame) then
			local builds = UNIT.isBuilder == true
			self:addRaidTarget(ENEMY.id, UNIT, ENEMY.x, ENEMY.z, builds and "builder" or "mobile", builds and 1 or 2)
		end
	end
	local TARGETS, count = self.RAID_TARGETS, self.raidTargetCount
	Toolbox.ClearTail(TARGETS, count)
	local group = RAID_GROUP * RAID_GROUP
	for n = 1, count do
		local TARGET = TARGETS[n] --[[@as table]]
		for k = n + 1, count do
			local OTHER = TARGETS[k] --[[@as table]]
			if Toolbox.DistanceSquared(TARGET.x, TARGET.z, OTHER.x, OTHER.z) <= group then
				TARGET.value, OTHER.value = TARGET.value + OTHER.UNIT.metalCost, OTHER.value + TARGET.UNIT.metalCost
			end
		end
	end
	return count
end

--the seconds for the closest armed mobile blob of the enemy on the ground to come within circle of x, z (its radius
--too), at its speed, ARMY_SPEED at least; 0 if it is there, huge without one
function MilitaryTM:armyTime(x, z, circle)
	local least = HUGE
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		if BLOB.KNOWN.THREAT.G > 0 or BLOB.GUESS.metal > 0 then
			local far = mathSqrt(Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)) - circle - BLOB.radius
			least = mathMin(least, mathMax(far, 0) / mathMax(BLOB.speed or 0, ARMY_SPEED))
		end
	end
	return least
end

--the open order raid of the team, the highest level first (urgent, high, normal), nil if none
function MilitaryTM:raidOrder()
	local strategyam = self.ai.strategyam ---@type table?
	local best = nil ---@type table?
	for _, ORDER in ipairs(strategyam and strategyam:Orders(self.teamId) or {}) do
		if ORDER.kind == "raid" and (not best or (LEVEL_RANK[ORDER.level] or 9) < (LEVEL_RANK[best.level] or 9)) then
			best = ORDER
		end
	end
	return best
end

--the score of the target for the squad at x, z with a straight road and no danger: its worth (value * guard * away, in
--TARGET.worth) over the seconds of the road at speed and RAID_TIME; 0 out of an order (ORDER: within
--RAID_ORDER_RADIUS of its point), dead, or left
function MilitaryTM:raidScore(SQUAD, TARGET, x, z, ORDER, speed)
	local left = self:Failed("raid", TARGET.id, spGetGameFrame())
	if left or not self:targetAlive(TARGET.id, TARGET.kind) then
		return 0
	elseif
		ORDER
		and Toolbox.DistanceSquared(TARGET.x, TARGET.z, ORDER.x, ORDER.z)
			> (RAID_ORDER_RADIUS * self.ai.gridgm.gridSize) ^ 2
	then
		return 0
	end
	local i = self.ai.gridgm:RawPosToIndex(TARGET.x, TARGET.z)
	if not i or speed <= 0 then --at the edge of the map
		return 0
	end
	local far = mathSqrt(Toolbox.DistanceSquared(x, z, TARGET.x, TARGET.z))
	local mobile = TARGET.kind == "builder" or TARGET.kind == "mobile"
	if mobile and far / speed > RAID_BUILDER_SECONDS then --it will be gone
		return 0
	end
	local guard = RAID_RISK_HALF / (RAID_RISK_HALF + self.ai.threatam:ThreatFor(SQUAD.UNIT, i))
	local army = TARGET.army
	local away = army >= HUGE and 1 or army / (army + RAID_ARMY_HALF)
	TARGET.worth = TARGET.value * guard * away
	return TARGET.worth / (far / speed + RAID_TIME)
end

--the metal that the raiders of the squad need at x, z: the estimate there RAID_ENTER, at least RAID_UNITS of the
--cheapest raider
function MilitaryTM:raidNeed(SQUAD, x, z, cheapest)
	self:Estimate(SQUAD, x, z, nil)
	return mathMax(self:NeedOfFight(RAID_ENTER), RAID_UNITS * cheapest)
end

--the seconds for dps to kill the unit (its health now, EnemyAM, else the whole one of UNIT); 0 without one, huge without
--dps
local function killTime(enemyam, unitID, UNIT, dps)
	if unitID <= 0 or not UNIT then
		return 0
	elseif dps <= 0 then
		return HUGE
	end
	return (enemyam:Health(unitID) or UNIT.hp or 0) / dps
end

--the best target (see the top of the file) whose need the raiders of the squad have and that they are in time for; in
--the order of StrategyAM if one is open (its point if it has no target known). In GOAL; false if none
function MilitaryTM:chooseRaid(SQUAD, x, z, GOAL)
	local force, cheapest, count, speed, dps = self:fitForce(SQUAD, MISSION.Fits)
	if count == 0 or self:raidsFull(SQUAD) then
		return false
	end
	local ORDER = self:raidOrder()
	local TARGET, need = self:bestRaidTarget(SQUAD, x, z, ORDER, force, cheapest, speed, dps)
	local tx, tz, kind, id = nil, nil, "", 0 ---@type number?, number?, string, integer
	if TARGET then
		tx, tz, kind, id = TARGET.x, TARGET.z, TARGET.kind, TARGET.id
	elseif ORDER and self.ai.mapgm:Reachable(SQUAD.mtype, x, z, ORDER.x, ORDER.z) then
		need = self:raidNeed(SQUAD, ORDER.x, ORDER.z, cheapest)
		if need <= force then
			tx, tz, kind = ORDER.x, ORDER.z, "order"
		end
	end
	if not tx then
		return false
	end
	self:raidGoal(GOAL, tx, tz, need, kind, id, ORDER and ORDER.key or "", 0)
	return true
end

--the target A of score a comes before B of score b: a lower rank, else a higher score
local function ranksBefore(A, a, B, b)
	return A.rank < B.rank or A.rank == B.rank and a > b
end

--of the targets of the team, the RAID_CHOICES best by rank, then raidScore for the squad; of them, the best by rank,
--then the score with the road (see the top of the file) that the squad reaches, whose need is the force or less and that
--it is in time for (the kill before the army of the enemy is in its circle, armyTime). The target and its need
function MilitaryTM:bestRaidTarget(SQUAD, x, z, ORDER, force, cheapest, speed, dps)
	local TARGETS, count, SCORES = self.RAID_TARGETS, self:RaidTargets(), self.RAID_SCORES
	local circle = self:Circle(SQUAD)
	for n = 1, count do
		SCORES[n] = self:raidScore(SQUAD, TARGETS[n], x, z, ORDER, speed)
	end
	local BEST, bestScore, bestNeed = nil, 0, 0 ---@type table?, number, number
	for _ = 1, mathMin(RAID_CHOICES, count) do
		local k = 0
		for n = 1, count do
			if SCORES[n] > 0 and (k == 0 or ranksBefore(TARGETS[n], SCORES[n], TARGETS[k], SCORES[k])) then
				k = n
			end
		end
		if k == 0 then
			break
		end
		SCORES[k] = 0
		local TARGET = TARGETS[k] --[[@as table]]
		if self.ai.mapgm:Reachable(SQUAD.mtype, x, z, TARGET.x, TARGET.z) then
			local road, danger = self:raidRoadOf(SQUAD, x, z, TARGET.x, TARGET.z)
			local seconds = road / speed
			local army = self:armyTime(TARGET.x, TARGET.z, circle)
			if killTime(self.ai.enemyam, TARGET.id, TARGET.UNIT, dps) < army then
				local score = TARGET.worth * RAID_DANGER_HALF / (RAID_DANGER_HALF + danger) / (seconds + RAID_TIME)
				if score > 0 and (not BEST or ranksBefore(TARGET, score, BEST, bestScore)) then
					local need = self:raidNeed(SQUAD, TARGET.x, TARGET.z, cheapest)
					if need <= force then
						BEST, bestScore, bestNeed = TARGET, score, need
					end
				end
			end
		end
	end
	return BEST, bestNeed
end

--the road of the squad from x, z to toX, toZ along the path that RaidCosts makes dearer: its length, and the elmos of
--it within the reach of the blobs that shoot (in a dearer cell), measured every ROUTE_STEP
function MilitaryTM:raidRoadOf(SQUAD, x, z, toX, toZ)
	local PATH, COSTS, gridgm = self.PATH, self:RaidCosts(), self.ai.gridgm
	local count = self.ai.pathgm:Path(SQUAD.mtype, self.ai.allyId, x, z, toX, toZ, PATH, COSTS, true)
	local length, danger, lastX, lastZ = 0, 0, x, z ---@type number, number, number, number
	for n = 1, count do
		local pointX = PATH[2 * n - 1] --[[@as number]]
		local pointZ = PATH[2 * n] --[[@as number]]
		local far = Toolbox.Distance(pointX, pointZ, lastX, lastZ)
		local steps = mathMax(1, math.ceil(far / ROUTE_STEP))
		for s = 1, steps do
			local i = gridgm:RawPosToIndex(lastX + (pointX - lastX) * s / steps, lastZ + (pointZ - lastZ) * s / steps)
			if i and COSTS:Get(i) > 0 then
				danger = danger + far / steps
			end
		end
		length, lastX, lastZ = length + far, pointX, pointZ
	end
	return length, danger
end

function MilitaryTM:raidGoal(GOAL, x, z, need, kind, id, order, builder)
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT = x, z, 0, false
	GOAL.cell, GOAL.threat, GOAL.need, GOAL.road = self.ai.gridgm:RawPosToIndex(x, z) or 0, 0, need, 0
	GOAL.raidKind, GOAL.raidId, GOAL.raidOrder, GOAL.builder = kind, id, order, builder
	self:orderTaken(order)
end

function MilitaryTM:orderTaken(key) --a squad has the order of StrategyAM of the key as its goal: it does not expire
	local strategyam = self.ai.strategyam ---@type table?
	if key ~= "" and strategyam and strategyam.Taken then
		strategyam:Taken(self.teamId, key)
	end
end

--a target for the raiders of the squad (raidReady, an escort that ends): cheap, from the scores only; nil if none
function MilitaryTM:raidTargetFor(SQUAD)
	if self:raidOrder() then
		return true
	end
	local _, _, _, speed = self:fitForce(SQUAD, MISSION.Fits)
	local TARGETS = self.RAID_TARGETS
	for n = 1, self:RaidTargets() do
		if self:raidScore(SQUAD, TARGETS[n], SQUAD.centreX, SQUAD.centreZ, nil, speed) > 0 then
			return true
		end
	end
	return nil
end

-- the way

--the squad goes: it gathers first at its middle unit (the closest to its middle) if a unit is farther than
--RAID_GATHER from it, else along the road at once
function MilitaryTM:raidStart(SQUAD)
	local MEMBERS = SQUAD.MEMBERS
	local gatherX, gatherZ, closest = SQUAD.centreX, SQUAD.centreZ, HUGE
	for n = 1, #MEMBERS do
		local x, z = MEMBERS[n]:Position()
		local distance = x and Toolbox.DistanceSquared(x, z, SQUAD.centreX, SQUAD.centreZ) or HUGE
		if distance < closest then
			gatherX, gatherZ, closest = x, z, distance
		end
	end
	for n = 1, #MEMBERS do
		local x, z = MEMBERS[n]:Position()
		if x and Toolbox.DistanceSquared(x, z, gatherX, gatherZ) > RAID_GATHER * RAID_GATHER then
			SQUAD.phase, SQUAD.waitX, SQUAD.waitZ = "gather", gatherX, gatherZ
			self.squadstm:Order(SQUAD, CMD.MOVE, gatherX, gatherZ, HUGE)
			return
		end
	end
	self:raidRoad(SQUAD)
end

--along the dearer road to the target, in the queue of every unit: ATTACK on it at the end if it is in sight, else FIGHT
function MilitaryTM:raidRoad(SQUAD)
	local GOAL = SQUAD.GOAL
	local ENEMY = GOAL.raidId > 0 and self.ai.enemyam.ENEMIES[GOAL.raidId] ---@type table?
	SQUAD.phase = "raid"
	self:queueRoad(SQUAD, GOAL.x, GOAL.z, CMD.FIGHT, (ENEMY and ENEMY.set == "los") and GOAL.raidId or 0)
end

--every unit of the squad has the road from the middle of the squad to x, z, along the path that RaidCosts makes dearer,
--in its queue (OrderQueue): MOVE from turn to turn, and at x, z the command last, or ATTACK on attackId if not 0. One
--timeout, for the road at the speed of the slowest unit; counted if a unit took it
function MilitaryTM:queueRoad(SQUAD, x, z, last, attackId)
	local STEPS, fromX, fromZ = SQUAD.STEPS, SQUAD.centreX, SQUAD.centreZ
	local count = self.ai.pathgm:Path(SQUAD.mtype, self.ai.allyId, fromX, fromZ, x, z, STEPS, self:RaidCosts(), true)
	local CMDS, PARAMS, OPTS = self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS
	local length, lastX, lastZ, n = 0, fromX, fromZ, 0 ---@type number, number, number, integer
	for k = 1, count - 1 do --the turns; the last point of the path is x, z
		local pointX, pointZ = STEPS[2 * k - 1], STEPS[2 * k]
		n = n + 1
		local POINT = PARAMS[n] or {}
		POINT[1], POINT[2], POINT[3] = pointX, self.squadstm:Ground(pointX, pointZ), pointZ
		CMDS[n], PARAMS[n], OPTS[n] = CMD.MOVE, POINT, n == 1 and 0 or CMD.OPT_SHIFT
		length, lastX, lastZ = length + Toolbox.Distance(pointX, pointZ, lastX, lastZ), pointX, pointZ
	end
	length = length + Toolbox.Distance(x, z, lastX, lastZ)
	n = n + 1
	local POINT = PARAMS[n] or {}
	if attackId > 0 then
		POINT[1], POINT[2], POINT[3], CMDS[n] = attackId, nil, nil, CMD.ATTACK
	else
		POINT[1], POINT[2], POINT[3], CMDS[n] = x, self.squadstm:Ground(x, z), z, last
	end
	PARAMS[n], OPTS[n] = POINT, n == 1 and 0 or CMD.OPT_SHIFT
	for k = #CMDS, n + 1, -1 do
		CMDS[k], OPTS[k] = nil, nil
	end
	local timeout = self.squadstm:Timeout(self.squadstm:slowestSpeed(SQUAD), length)
	if self.squadstm:QueueToMembers(SQUAD, CMDS, PARAMS, OPTS, timeout) then
		self.squadstm:CountOrder(SQUAD)
		SQUAD.serial = SQUAD.serial + 1
		SQUAD.timeout = timeout
	end
end

-- surprise and exit

--the estimate at the squad under RAID_ENTER is a surprise: with its target in its circle the raid goes on if it is in
--time (raidInTime: true, the turn is done); else all leave together (raidLeave:
--true). On the way only an enemy that comes toward the squad and reaches it before the target (raidCaught) is looked
--at, not an army near it (T81: in T80 398 raids of 453 left on the way, 9.5 s after the start). False if no surprise,
--or with its back to the wall
function MilitaryTM:raidExit(SQUAD, frame)
	local GOAL, x, z = SQUAD.GOAL, SQUAD.centreX, SQUAD.centreZ
	local circle = self:Circle(SQUAD)
	local there = Toolbox.DistanceSquared(x, z, GOAL.x, GOAL.z) <= circle * circle
	if self:atWall(SQUAD, x, z) or not there and not self:raidCaught(SQUAD, x, z) then
		return false
	end
	if self:Estimate(SQUAD, x, z, nil) >= RAID_ENTER then
		return false
	end
	if there and self:raidInTime(SQUAD, x, z) then
		SQUAD.LOG.raid.stayed = SQUAD.LOG.raid.stayed + 1
		return SQUAD.engaged ~= false --the turn of an engaged squad would retreat
	end
	self:raidLeave(SQUAD, frame)
	return true
end

--an armed mobile blob of the enemy comes toward the squad at x, z and is within its circle (its radius too)
--before the squad is at its target, at the speed of its raiders (in a straight line; the squad as if it stood)
function MilitaryTM:raidCaught(SQUAD, x, z)
	local _, _, _, speed = self:fitForce(SQUAD, MISSION.Fits)
	local GOAL = SQUAD.GOAL
	local seconds = speed > 0 and mathSqrt(Toolbox.DistanceSquared(x, z, GOAL.x, GOAL.z)) / speed or HUGE
	local blobsam, circle = self.ai.blobsam, self:Circle(SQUAD)
	for n = 1, #CAUGHT_KINDS do
		for _, BLOB in ipairs(blobsam:Blobs(CAUGHT_KINDS[n])) do
			local VELOCITY = BLOB.VELOCITY
			local vx, vz = VELOCITY and VELOCITY.x or 0, VELOCITY and VELOCITY.z or 0
			local dx, dz = BLOB.POS.x - x, BLOB.POS.z - z
			local toward = dx * vx + dz * vz
			if toward < 0 and (BLOB.KNOWN.THREAT.G > 0 or BLOB.GUESS.metal > 0) then
				local reach = circle + BLOB.radius
				local a, c = vx * vx + vz * vz, dx * dx + dz * dz - reach * reach
				local disc = toward * toward - a * c --of a t^2 + 2 toward t + c = 0
				if c <= 0 or disc >= 0 and (-toward - mathSqrt(disc)) / a < seconds then
					return true
				end
			end
		end
	end
	return false
end

--in time at x, z: the seconds to kill the target (the raiders of its kind on its health) are under the seconds for the
--army of the enemy to come in the circle of the squad (armyTime)
function MilitaryTM:raidInTime(SQUAD, x, z)
	local _, _, _, _, dps = self:fitForce(SQUAD, MISSION.Fits)
	local GOAL, enemyam = SQUAD.GOAL, self.ai.enemyam ---@type table, table
	local TARGET = GOAL.raidId > 0 and (enemyam.ENEMIES[GOAL.raidId] or enemyam.STATICS[GOAL.raidId]) ---@type table?
	local seconds = killTime(enemyam, GOAL.raidId, TARGET and TARGET.UNIT, dps)
	return seconds < self:armyTime(x, z, self:Circle(SQUAD))
end

--all the squad leaves its target together, at once (a failure: MISSION.Ended puts the target in the trace): to the next
--target that it is in time for (far from the enemy that came), else home along the dearer road
function MilitaryTM:raidLeave(SQUAD, frame)
	self:endMission(SQUAD, "left", frame)
	if not self:assign(SQUAD, MISSION, false) then
		self:raidHome(SQUAD)
	end
end

--back along the dearer road, retreating: to the closest safe place (RetreatPoint: a turret, a squad, a safe point of
--the road; T81), else to where the squad of its network forms, else to its rally point
function MilitaryTM:raidHome(SQUAD)
	local x, z, kind, JOIN = self:RetreatPoint(SQUAD)
	if kind == "rally" then
		local FORMING, RALLY = self.FORMING[SQUAD.mtype], self.RALLY[SQUAD.mtype]
		if FORMING and FORMING ~= SQUAD then
			SQUAD.rallyX, SQUAD.rallyZ = FORMING.rallyX, FORMING.rallyZ
		elseif RALLY then
			SQUAD.rallyX, SQUAD.rallyZ = RALLY.x, RALLY.z
		end
		x, z = SQUAD.rallyX, SQUAD.rallyZ
	end
	self.RETREATS[kind] = self.RETREATS[kind] + 1
	SQUAD.state, SQUAD.backX, SQUAD.backZ, SQUAD.backKind, SQUAD.backJoin = "retreating", x, z, kind, JOIN or false
	SQUAD.backFrame = spGetGameFrame()
	self:queueRoad(SQUAD, x, z, CMD.MOVE, 0)
	self:WoundedRetreat(SQUAD)
end

-- the escort of the builders

--a builder of ours that builds farther than ESCORT_DISTANCE from the base centre
function MilitaryTM:escorted(builderId)
	local squadstm = self.squadstm ---@type table
	local x, z = squadstm:Where(builderId)
	if not x or not squadstm:Alive(builderId) then
		return false
	end
	return self:BaseDistance(x, z) > self:escortDistance() and squadstm:Building(builderId)
end

function MilitaryTM:escortDistance() --ESCORT_DISTANCE of the diagonal of the map, in elmos
	local grid = self.ai.gridgm
	return ESCORT_DISTANCE * Toolbox.Distance(0, 0, grid.elmoMapSizeX, grid.elmoMapSizeZ)
end

function MilitaryTM:escortGoesOn(builderId) --the builder escorted is alive and farther than half ESCORT_DISTANCE
	local x, z = self.squadstm:Where(builderId)
	return x ~= nil and self.squadstm:Alive(builderId) and self:BaseDistance(x, z) > self:escortDistance() / 2
end

function MilitaryTM:escortsOf(builderId) --the raiders that guard the builder
	local count = 0
	for _, OTHER in ipairs(self.SQUADS) do
		if OTHER.MISSION == MISSION and OTHER.GOAL.builder == builderId then
			count = count + #OTHER.MEMBERS
		end
	end
	return count
end

--the closest builder of ours to escort (escorted) that has less than ESCORT_UNITS raiders and that the squad reaches;
--nil if none
function MilitaryTM:escortFor(SQUAD, x, z)
	x, z = x or SQUAD.centreX, z or SQUAD.centreZ
	local best, closest = nil, HUGE ---@type table?, number
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		if self:escorted(builder.id) and self:escortsOf(builder.id) < ESCORT_UNITS then
			local bx, bz = self.squadstm:Where(builder.id)
			local distance = Toolbox.DistanceSquared(x, z, bx, bz)
			if distance < closest and self.ai.mapgm:Reachable(SQUAD.mtype, x, z, bx, bz) then
				best, closest = builder, distance
			end
		end
	end
	return best
end

function MilitaryTM:chooseEscort(SQUAD, x, z, GOAL) --in GOAL; false if no builder to escort
	local _, cheapest, count = self:fitForce(SQUAD, MISSION.Fits)
	local builder = count > 0 and not self:raidsFull(SQUAD) and self:escortFor(SQUAD, x, z)
	if not builder then
		return false
	end
	local bx, bz = self.squadstm:Where(builder.id)
	self:raidGoal(GOAL, bx, bz, cheapest, "escort", 0, "", builder.id)
	return true
end

-- the road

--the costs of a road of a raid: ROUTE_COST in the cells within the range of a blob that shoots (ROUTE_REACH at least)
--and ROUTE_MARGIN; a layer of GridGM, used again, made again every RAID_LOOK_FRAMES
function MilitaryTM:RaidCosts()
	local gridgm, frame = self.ai.gridgm, spGetGameFrame()
	local COSTS = self.RAID_COSTS or gridgm:NewDense(0)
	if self.RAID_COSTS and frame - self.raidCostsFrame < RAID_LOOK_FRAMES then
		return COSTS
	end
	self.RAID_COSTS, self.raidCostsFrame = COSTS, frame
	COSTS:Clear()
	self:BlobCosts(COSTS, ROUTE_COST)
	return COSTS
end

--cost in COSTS in the cells within the range of a blob that shoots on the ground (ROUTE_REACH at least) and
--ROUTE_MARGIN: of the roads of the raids and of the scouts (military_scout.lua)
function MilitaryTM:BlobCosts(COSTS, cost)
	local gridgm, blobsam = self.ai.gridgm, self.ai.blobsam
	local CELLS = self.AVOID_CELLS
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local KNOWN = BLOB.KNOWN
			if KNOWN.THREAT.G > 0 or BLOB.GUESS.metal > 0 then
				local reach = mathMax(KNOWN.RANGE.G, ROUTE_REACH) + ROUTE_MARGIN + BLOB.radius
				local X, Z = gridgm:RawPosToGrid(BLOB.POS.x, 0, BLOB.POS.z)
				for k = 1, gridgm:AreaCells(X, Z, gridgm:RangeInCells(reach), CELLS) do
					COSTS:Set(CELLS[k], cost)
				end
			end
		end
	end
end

-- the record

--a unit dies (black box only): an enemy one in the circle of a raid is killed by it, its metal (and as economy)
function MilitaryTM:raidKill(UNIT, x, z)
	for _, SQUAD in ipairs(self.SQUADS) do
		local RAID = SQUAD.LOG.raid
		if RAID.on and self:inCircle(SQUAD, x, z) then
			RAID.killed = RAID.killed + UNIT.metalCost
			if ECONOMY[UNIT.category] or BUILDERS[UNIT.category] then
				RAID.eco = RAID.eco + UNIT.metalCost
			end
		end
	end
end
