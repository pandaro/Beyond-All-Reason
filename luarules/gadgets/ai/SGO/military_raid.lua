--the mission raid of MilitaryTM (T78): only the raiders (ArmyGM: fast and cheap for their level) take it; the others
--of the squad stay forming. Its goal is the enemy economy: in an open order raid of StrategyAM (a concentration of it,
--with its level) the best target within RAID_ORDER_RADIUS of the order (the order point itself if none is known);
--without one, alone, the best known: a building of the economy (mex, energy, storage) or a builder seen, of value over
--(risk + 1) (ThreatAM: the turrets too), farther from the centre of the enemy (its start) the better, nearer to the
--squad the better. It needs the force with which the estimate at the target is RAID_ENTER (higher than the ENTER of an
--attack), at least RAID_UNITS raiders. It goes along a path that the blobs of the enemy that shoot make dearer (PathGM
--with COSTS, as T76), as MOVE from turn to turn, and strikes at the target: ATTACK on it if seen, else FIGHT. Once the
--target is gone it chains: it picks again from where it is, the closest good target first. No fight with an army: an
--armed mobile blob in its fight or arriving with which the estimate is under RAID_ENTER makes it leave the target for
--another (left, and the target is not taken again for LEFT_FRAMES), not a retreat to the rally point. With no target,
--ESCORT_UNITS raiders GUARD a builder of ours that builds farther than ESCORT_DISTANCE from the base centre, until it
--comes back within half of that, dies, or a target is there. Raids and escorts take RAID_SHARE of the metal of our
--squads at most: the cheap and fast units are most of the army of level 1. The black box has a line raid at the end
--of every raid

--TEMPORARY: the numbers of the raid. Force and value are in metal
local RAID_ENTER = 1.6 --@tune 1.2 2.5 estimate at the target over which a raid goes, and under which an army makes it leave
local RAID_UNITS = 3 --@tune 2 6 raiders at least in a raid (their metal, of the cheapest)
local RAID_ORDER_RADIUS = 1500 --@tune 750 3000 elmos from the point of an order of StrategyAM where its targets are
local RAID_PERIPHERY = 1500 --@tune 750 3000 elmos from the centre of the enemy at which a target is worth half
local RAID_NEAR = 2000 --@tune 1000 4000 elmos from the squad at which a target is worth half
local RAID_CHOICES = 4 --@tune 2 8 the best targets by score whose estimate is measured
local RAID_ARRIVED = 400 --@tune 200 800 elmos from its target within which a raid has arrived (the line raid)
local RAID_LOOK_FRAMES = 60 --@tune 30 120 frames between two looks at the targets of the team
local LEFT_FRAMES = 900 --@tune 450 1800 frames a target left for an army is not taken again
local ROUTE_COST = 60 --@tune 24 240 added to a step into a cell within the reach of a blob that shoots (a straight step is 12)
local ROUTE_MARGIN = 200 --@tune 100 400 elmos beyond the range of a blob where its cells are dearer
local ROUTE_REACH = 400 --@tune 200 800 the least range of a blob for its cells, a mobile one (BlobsAM knows the range of buildings)
local ESCORT_UNITS = 2 --@tune 1 2 raiders that guard a builder
local ESCORT_DISTANCE = 2000 --@tune 1000 4000 elmos from the base centre beyond which a builder is escorted
--TEMPORARY (T78, part 2): every squad of raid gets one of the ways in turn, to compare them (the user, 9 December 2026:
--"vediamo così se non aspettano troppo e poi vediamo se il fight non rallenta"); false: route for all
local RAID_MODES = { "fight", "steps", "escort" } ---@type string[]|false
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
local BUILDERS = { con = true, engineer = true } ---@type table<string, boolean>
local KINDS = { "STATIC", "G", "S" } --the blobs that make a road dearer

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitIsBuilding = Spring.GetUnitIsBuilding
local mathSqrt = math.sqrt
local mathMax = math.max

local MISSION = {
	name = "raid",
	mode = "route", --of military_move.lua: along a path made dearer by the blobs that shoot
	endsOnArrival = false,
	engagesOnArrival = true,
	follows = false,
	ENGAGE = { wallAtGoal = false },
	avoids = false,
	joins = false,
	OPTION = {
		name = "military:raid",
		family = "military",
		mode = "raid",
		CONSIDERATIONS = {
			{ input = "raidReady", curve = "linear", from = 0, to = 1 },
		},
	},
}
MilitaryTM.MISSIONS.raid = MISSION

function MISSION.Accepts(behaviour) --a squad with a raider in it: the raiders take it
	return behaviour ~= nil and not behaviour.isScout
end

function MISSION.Fits(behaviour) --a raider
	return behaviour.UNIT.raider == true and not behaviour.isScout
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

--the way: GUARD the builder for an escort; else along the dearer path (military_move.lua), as the way of the squad
--(RAID_MODES: one in turn for every squad, kept while it raids)
function MISSION.Go(tm, SQUAD)
	local GOAL = SQUAD.GOAL
	if GOAL.builder <= 0 then
		if RAID_MODES and not SQUAD.raidMode then
			tm.raidModeTurn = tm.raidModeTurn % #RAID_MODES + 1
			SQUAD.raidMode = RAID_MODES[tm.raidModeTurn]
		end
		return false
	end
	SQUAD.phase, SQUAD.arrived = "guard", true --an escort never arrives: it follows
	if SQUAD.dirty then
		tm:rebuild(SQUAD)
	end
	tm:CountOrder(SQUAD)
	SQUAD.serial, SQUAD.timeout = SQUAD.serial + 1, math.huge
	tm.GUARD_PARAMS[1] = GOAL.builder
	tm.game:GiveOrder(SQUAD.IDS, CMD.GUARD, tm.GUARD_PARAMS, 0, "1-2")
	return true
end

--at the target: ATTACK it if it is in sight, else FIGHT there (false)
function MISSION.Strike(tm, SQUAD)
	local GOAL = SQUAD.GOAL
	local ENEMY = GOAL.raidId > 0 and tm.ai.enemyam.ENEMIES[GOAL.raidId] ---@type table?
	if not ENEMY or ENEMY.set ~= "los" then
		return false
	end
	if SQUAD.dirty then
		tm:rebuild(SQUAD)
	end
	tm:CountOrder(SQUAD)
	SQUAD.serial = SQUAD.serial + 1
	local far = mathSqrt(tm:distanceSquared(SQUAD.centreX, SQUAD.centreZ, GOAL.x, GOAL.z))
	SQUAD.timeout = tm:Timeout(tm:slowestSpeed(SQUAD), far)
	tm.ATTACK_PARAMS[1] = GOAL.raidId
	tm.game:GiveOrder(SQUAD.IDS, CMD.ATTACK, tm.ATTACK_PARAMS, 0, "1-2", SQUAD.timeout)
	return true
end

--at its turn: an army that it cannot fight makes it leave the target; an escort ends once its raiders could take a
--target, looked at every RAID_LOOK_FRAMES (true: the turn is done). A raid within RAID_ARRIVED of its target has arrived
function MISSION.Turn(tm, SQUAD, frame)
	local GOAL = SQUAD.GOAL
	if GOAL.builder > 0 then
		local RAID = SQUAD.RAID
		if frame - RAID.look < RAID_LOOK_FRAMES then
			return false
		end
		RAID.look = frame
		if tm:chooseRaid(SQUAD, SQUAD.centreX, SQUAD.centreZ, tm.NEXT) then --its raiders could raid
			tm:endMission(SQUAD, "over", frame)
			tm:afterMission(SQUAD)
			return true
		end
		return false
	end
	if SQUAD.phase == "escort" and SQUAD.leader then
		tm:escortSpread(SQUAD)
	end
	local TRIP = SQUAD.TRIP --its arrival, for the line raid: it ATTACKs there, it is never idle at the goal
	local near = tm:distanceSquared(SQUAD.centreX, SQUAD.centreZ, GOAL.x, GOAL.z) <= RAID_ARRIVED * RAID_ARRIVED
	if near and TRIP.on and TRIP.arrived < 0 then
		TRIP.arrived = frame - TRIP.frame
	end
	if tm:atWall(SQUAD, SQUAD.centreX, SQUAD.centreZ) or not tm:armyNear(SQUAD) then
		return false
	end
	if tm:Estimate(SQUAD, SQUAD.centreX, SQUAD.centreZ, nil, true) >= RAID_ENTER then
		return false
	end
	tm.RAID_LEFT[GOAL.raidId] = frame
	tm:endMission(SQUAD, "left", frame)
	tm:afterMission(SQUAD)
	return true
end

--its trip ended (how: ENDS of military_tm.lua): the line raid of the black box
function MISSION.Ended(tm, SQUAD, how, frame)
	local RAID = SQUAD.RAID
	if not RAID.on then
		return
	end
	RAID.on = false
	tm.RAID_ENDS[how] = (tm.RAID_ENDS[how] or 0) + 1
	if not DebugGM.BLACKBOX then
		return
	end
	local TRIP = SQUAD.TRIP
	local road = TRIP.road < math.huge and math.floor(TRIP.road) or -1
	local arrived = TRIP.on and TRIP.arrived or -1 --the frames to the target, -1 if it did not arrive
	local text = string.format(
		"squad=%d target=%s kind=%s order=%s units=%d force=%d killed=%d eco=%d lost=%d frames=%d mode=%s road=%d"
			.. " arrived=%s frames_per_1000=%d spread=%d how=%s",
		SQUAD.id,
		RAID.target,
		RAID.kind,
		RAID.order,
		RAID.units,
		RAID.force,
		RAID.killed,
		RAID.eco,
		SQUAD.TRIP.lost,
		frame - RAID.frame,
		RAID.mode,
		road,
		arrived >= 0 and "yes" or "no",
		(arrived >= 0 and road > 0) and math.floor(arrived * 1000 / road) or -1,
		RAID.samples > 0 and math.floor(RAID.spread / RAID.samples) or -1,
		how == "over" and (RAID.kind == "escort" and "escort" or "chain") or how
	)
	DebugGM.BB(frame, tm.teamId, "raid", text)
end

--it starts: its record
function MISSION.Started(tm, SQUAD, frame)
	local RAID, GOAL = SQUAD.RAID, SQUAD.GOAL
	RAID.on, RAID.frame, RAID.units, RAID.force, RAID.look = true, frame, #SQUAD.MEMBERS, SQUAD.force, frame
	RAID.killed, RAID.eco = 0, 0
	RAID.kind = GOAL.builder > 0 and "escort" or GOAL.raidKind
	RAID.target = GOAL.builder > 0 and tostring(GOAL.builder) or tostring(GOAL.raidId)
	RAID.order = GOAL.raidOrder ~= "" and GOAL.raidOrder or "-"
	RAID.mode = RAID.kind == "escort" and "guard" or SQUAD.raidMode or "route"
	RAID.spread, RAID.samples = 0, 0
	tm.counts.raids = tm.counts.raids + 1
end

-- the input of TacticTM

TacticTM.AddInput("raidReady", function(tactic, SQUAD) --of the squad that picks: RaidReady
	return tactic.ai.militarytm:RaidReady(SQUAD)
end, true)

TacticTM.AddOption(MISSION.OPTION)

--1 if the squad has a raider and a target or a builder to escort is there, else 0
function MilitaryTM:RaidReady(SQUAD)
	if not SQUAD or self:fitCount(SQUAD, MISSION.Fits) == 0 or self:raidsFull(SQUAD) then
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

--the mean distance of the units of an escort from its leader, for the line raid
function MilitaryTM:escortSpread(SQUAD)
	local x, z = SQUAD.leader:Position()
	if not x then
		return
	end
	local RAID, MEMBERS = SQUAD.RAID, SQUAD.MEMBERS
	local sum = 0 ---@type number
	for n = 1, #MEMBERS do
		local mx, mz = MEMBERS[n]:Position()
		if mx then
			sum = sum + mathSqrt(self:distanceSquared(x, z, mx, mz))
		end
	end
	RAID.spread, RAID.samples = RAID.spread + sum / mathMax(#MEMBERS - 1, 1), RAID.samples + 1
end

-- what CompositionTM asks

--the share of the metal of the army that the raiders should be, a curve of the demand of raids: RAID_SHARE * demand /
--(demand + RAID_WANT_HALF), 0 without demand, half of RAID_SHARE at RAID_WANT_HALF, RAID_SHARE at the most. The demand:
--the targets of the team with no threat where they are, RAID_ORDER_DEMAND for an open order raid, and the builders of
--ours to escort. Again every RAID_LOOK_FRAMES
function MilitaryTM:RaidWant()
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
	self.RAID_TARGETS = {} ---@type table[] the targets of the team at the last look, the best first: reused
	self.raidTargetCount, self.raidLook = 0, -RAID_LOOK_FRAMES ---@type integer, integer
	self.RAID_LEFT = {} ---@type table<integer, integer?> unit ID of a target left -> when
	self.RAID_ENDS = {} ---@type table<string, integer> how the raids ended
	self.raidCostsFrame = 0 ---@type integer
	self.raidModeTurn = 0 ---@type integer the last of RAID_MODES given
	self.raidWant, self.raidDemand, self.raidWantFrame = 0, 0, -RAID_LOOK_FRAMES ---@type number, number, integer
	self.ATTACK_PARAMS = self.ATTACK_PARAMS or { 0 } ---@type number[]
end

--the target is alive and known: a building of the economy seen, or a builder in sight or on the radar
function MilitaryTM:targetAlive(unitID, kind)
	local enemyam = self.ai.enemyam
	if kind == "builder" then
		return enemyam.ENEMIES[unitID] ~= nil and spGetUnitIsDead(unitID) == false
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

--a target of the team: where, its unit, kind (mex, eco, builder), value and how far from the centre of the enemy
function MilitaryTM:addRaidTarget(unitID, UNIT, x, z, kind, enemyX, enemyZ)
	local n = self.raidTargetCount + 1
	local TARGET = self.RAID_TARGETS[n] or {}
	self.RAID_TARGETS[n], self.raidTargetCount = TARGET, n
	local periphery = 1 ---@type number
	if enemyX then
		local d = mathSqrt(self:distanceSquared(x, z, enemyX, enemyZ))
		periphery = d / (d + RAID_PERIPHERY)
	end
	TARGET.id, TARGET.x, TARGET.z, TARGET.kind, TARGET.UNIT = unitID, x, z, kind, UNIT
	TARGET.value = UNIT.metalCost * periphery
end

--the targets of the team, every RAID_LOOK_FRAMES: the buildings of the economy seen and the builders in sight
function MilitaryTM:RaidTargets()
	local frame = spGetGameFrame()
	if frame - self.raidLook < RAID_LOOK_FRAMES then
		return self.raidTargetCount
	end
	self.raidLook, self.raidTargetCount = frame, 0
	local strategyam, enemyam = self.ai.strategyam, self.ai.enemyam ---@type table?, table
	local enemyX, enemyZ = nil, nil ---@type number?, number?
	if strategyam then
		_, enemyX, enemyZ = strategyam:Facing(self.teamId)
	end
	for unitID, BUILDING in pairs(enemyam.STATICS) do
		local UNIT = BUILDING.UNIT
		if ECONOMY[UNIT.category] and (self.RAID_LEFT[unitID] or -LEFT_FRAMES) <= frame - LEFT_FRAMES then
			local kind = UNIT.category == "mex" and "mex" or "eco"
			self:addRaidTarget(unitID, UNIT, BUILDING.POS.x, BUILDING.POS.z, kind, enemyX, enemyZ)
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST) do
		local UNIT = ENEMY.UNIT
		if UNIT and BUILDERS[UNIT.category] and ENEMY.set == "los" then
			local left = (self.RAID_LEFT[ENEMY.id] or -LEFT_FRAMES) > frame - LEFT_FRAMES
			local x, _, z = spGetUnitPosition(ENEMY.id)
			if x and not left then
				self:addRaidTarget(ENEMY.id, UNIT, x, z, "builder", enemyX, enemyZ)
			end
		end
	end
	for n = #self.RAID_TARGETS, self.raidTargetCount + 1, -1 do
		self.RAID_TARGETS[n] = nil
	end
	return self.raidTargetCount
end

--the open order raid of the team, the highest level first (urgent, high, normal), nil if none
function MilitaryTM:raidOrder()
	local strategyam = self.ai.strategyam ---@type table?
	local best, RANK = nil, { urgent = 1, high = 2, normal = 3, hold = 4 } ---@type table?, table<string, integer>
	for _, ORDER in ipairs(strategyam and strategyam:Orders(self.teamId) or {}) do
		if ORDER.kind == "raid" and (not best or (RANK[ORDER.level] or 9) < (RANK[best.level] or 9)) then
			best = ORDER
		end
	end
	return best
end

--the score of the target for the squad at x, z: its value over (risk + 1), less the farther it is; 0 out of an order
--(ORDER: within RAID_ORDER_RADIUS of its point), dead, or left for an army
function MilitaryTM:raidScore(SQUAD, TARGET, x, z, ORDER)
	local left = self.RAID_LEFT[TARGET.id]
	if left and spGetGameFrame() - left < LEFT_FRAMES or not self:targetAlive(TARGET.id, TARGET.kind) then
		return 0
	elseif
		ORDER and self:distanceSquared(TARGET.x, TARGET.z, ORDER.x, ORDER.z) > RAID_ORDER_RADIUS * RAID_ORDER_RADIUS
	then
		return 0
	end
	local i = self.ai.gridgm:RawPosToIndex(TARGET.x, TARGET.z)
	if not i then --at the edge of the map
		return 0
	end
	local risk = self.ai.threatam:ThreatFor(SQUAD.UNIT, i)
	local far = mathSqrt(self:distanceSquared(x, z, TARGET.x, TARGET.z))
	return TARGET.value / (risk + 1) * RAID_NEAR / (RAID_NEAR + far)
end

--the metal of the raiders of the squad, the metal of its cheapest raider, and how many
function MilitaryTM:fitForce(SQUAD, Fits)
	local force, cheapest, count = 0, math.huge, 0 ---@type number, number, integer
	for _, behaviour in ipairs(SQUAD.MEMBERS) do
		if Fits(behaviour) then
			local metal = behaviour.UNIT.metalCost
			force, cheapest, count = force + metal, math.min(cheapest, metal), count + 1
		end
	end
	return force, cheapest, count
end

function MilitaryTM:fitCount(SQUAD, Fits)
	local _, _, count = self:fitForce(SQUAD, Fits)
	return count
end

--the force that the raiders of the squad need at x, z: the estimate there RAID_ENTER, at least RAID_UNITS of the
--cheapest raider
function MilitaryTM:raidNeed(SQUAD, x, z, cheapest)
	self:Estimate(SQUAD, x, z, nil)
	return mathMax(self:NeedOfFight(SQUAD, RAID_ENTER), RAID_UNITS * cheapest)
end

--the best target (raidScore) whose need the raiders of the squad have, of the RAID_CHOICES best by score, that the
--squad reaches; in the order of StrategyAM if one is open (its point if it has no target known). In GOAL; false if none
function MilitaryTM:chooseRaid(SQUAD, x, z, GOAL)
	local force, cheapest, count = self:fitForce(SQUAD, MISSION.Fits)
	if count == 0 or self:raidsFull(SQUAD) then
		return false
	end
	local ORDER = self:raidOrder()
	local TARGET, need = self:bestRaidTarget(SQUAD, x, z, ORDER, force, cheapest)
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

--of the targets of the team, the RAID_CHOICES best by score for the squad; the first whose need is the force or less
--and that the squad reaches; and its need
function MilitaryTM:bestRaidTarget(SQUAD, x, z, ORDER, force, cheapest)
	local TARGETS, count = self.RAID_TARGETS, self:RaidTargets()
	local SCORES = self.RAID_SCORES or {}
	self.RAID_SCORES = SCORES
	for n = 1, count do
		SCORES[n] = self:raidScore(SQUAD, TARGETS[n], x, z, ORDER)
	end
	for _ = 1, math.min(RAID_CHOICES, count) do
		local best = 0
		for n = 1, count do
			if SCORES[n] > 0 and (best == 0 or SCORES[n] > SCORES[best]) then
				best = n
			end
		end
		if best == 0 then
			break
		end
		SCORES[best] = 0
		local TARGET = TARGETS[best] --[[@as table]]
		if self.ai.mapgm:Reachable(SQUAD.mtype, x, z, TARGET.x, TARGET.z) then
			local need = self:raidNeed(SQUAD, TARGET.x, TARGET.z, cheapest)
			if need <= force then
				return TARGET, need
			end
		end
	end
	return nil, 0
end

function MilitaryTM:raidGoal(GOAL, x, z, need, kind, id, order, builder)
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT, GOAL.hold, GOAL.anchor = x, z, 0, false, false, ""
	GOAL.cell, GOAL.threat, GOAL.need, GOAL.road = self.ai.gridgm:RawPosToIndex(x, z) or 0, 0, need, 0
	GOAL.raidKind, GOAL.raidId, GOAL.raidOrder, GOAL.builder = kind, id, order, builder
end

--a target for the raiders of the squad (raidReady, an escort that ends): cheap, from the scores only; nil if none
function MilitaryTM:raidTargetFor(SQUAD)
	if self:raidOrder() then
		return true
	end
	local TARGETS = self.RAID_TARGETS
	for n = 1, self:RaidTargets() do
		if self:raidScore(SQUAD, TARGETS[n], SQUAD.centreX, SQUAD.centreZ, nil) > 0 then
			return true
		end
	end
	return nil
end

-- the escort of the builders

--a builder of ours that builds farther than ESCORT_DISTANCE from the base centre
function MilitaryTM:escorted(builderId)
	local x, _, z = spGetUnitPosition(builderId)
	if not x or spGetUnitIsDead(builderId) ~= false then
		return false
	end
	return self:BaseDistance(x, z) > ESCORT_DISTANCE and spGetUnitIsBuilding(builderId) ~= nil
end

function MilitaryTM:escortGoesOn(builderId) --the builder escorted is alive and farther than half ESCORT_DISTANCE
	local x, _, z = spGetUnitPosition(builderId)
	return x ~= nil and spGetUnitIsDead(builderId) == false and self:BaseDistance(x, z) > ESCORT_DISTANCE / 2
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
	local best, closest = nil, math.huge ---@type table?, number
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		if self:escorted(builder.id) and self:escortsOf(builder.id) < ESCORT_UNITS then
			local bx, _, bz = spGetUnitPosition(builder.id)
			local distance = self:distanceSquared(x, z, bx, bz)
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
	local bx, _, bz = spGetUnitPosition(builder.id)
	self:raidGoal(GOAL, bx, bz, cheapest, "escort", 0, "", builder.id)
	return true
end

-- the army that a raid does not fight

--an armed mobile blob of the enemy on the ground that comes toward the squad, in its fight or arriving
function MilitaryTM:armyNear(SQUAD)
	local x, z = SQUAD.centreX, SQUAD.centreZ
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local armed = BLOB.KNOWN.DPS.G > 0 or BLOB.GUESS.metal > 0
		local VELOCITY = BLOB.VELOCITY
		local toward = VELOCITY and (BLOB.POS.x - x) * VELOCITY.x + (BLOB.POS.z - z) * VELOCITY.z < 0
		if armed and toward and (self:inFight(BLOB, x, z) or self:arriving(BLOB, x, z)) then
			return true
		end
	end
	return false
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
			if KNOWN.DPS.G > 0 or BLOB.GUESS.metal > 0 then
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

--a unit dies (black box only): an enemy one within ENGAGE_RADIUS of a raid is killed by it, its metal (and as economy)
function MilitaryTM:raidKill(UNIT, x, z)
	local radius = self.ENGAGE_RADIUS * self.ENGAGE_RADIUS
	for _, SQUAD in ipairs(self.SQUADS) do
		local RAID = SQUAD.RAID
		if RAID.on and self:distanceSquared(x, z, SQUAD.centreX, SQUAD.centreZ) <= radius then
			RAID.killed = RAID.killed + UNIT.metalCost
			if ECONOMY[UNIT.category] or BUILDERS[UNIT.category] then
				RAID.eco = RAID.eco + UNIT.metalCost
			end
		end
	end
end
