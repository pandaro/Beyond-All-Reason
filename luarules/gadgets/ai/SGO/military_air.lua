--the air of MilitaryTM (T81, 10 December 2026): what the planes of the squads are, the planes of the enemy in sight, the
--antiair of the enemy, and the mission airpatrol of the fighters. The kinds of planes (AirKind, from the categories
--of ArmyGM): fighter (they shoot planes only), bomber (they hit the ground as they pass), gunship (the other armed
--planes of the ground); the others (scouts, transports, torpedoers, drones) are none.
--airpatrol: the fighters, all of them, in a squad. Its goal, in this order:
--  escort: a squad of bombers on its way (military_bomb.lua) with no escort, GUARD on its first unit for the whole
--          trip (the user: "scortano i bombardieri"); at most as many fighters as its bombers, ESCORT_FIGHTERS at least
--  patrol: PATROL over what we protect (the base and the anchors of the defense, the squads of ours on the ground),
--          where the pressure of the air of the enemy is highest: the metal of its bombers and gunships seen within
--          PATROL_RADIUS and the damage that planes did to us there (DamageAM, fading); the base if none. Not where
--          the antiair of the enemy (ThreatAM, layer A) is over AIR_RISK. From the point to PATROL_SPAN toward the
--          middle of the map, and back
--Intercept (an event, UnitEnteredLos, and at every AIR_LOOK_FRAMES): a bomber or a gunship of the enemy in sight
--within INTERCEPT_RADIUS of the patrol point, out of its antiair, ATTACK on it; the fighters of the enemy are left
--alone (the user: they do not hurt us). It ends once the target is dead, out of sight, under antiair, or after
--INTERCEPT_FRAMES; then the patrol again. The fighters never attack the ground: they have no weapon for it.
--A patrol looks at a better point every AIR_LOOK_FRAMES: one with AIR_MOVE times the pressure of its own.
--The black box: a line airpatrol at the end of every intercept and of every mission

--TEMPORARY: the numbers of the air. Metal as ThreatAM counts
local AA_SHARE = 0.2 --@tune 0.1 0.35 the most of the metal of the army that the mobile antiair is (AAWant)
local AA_WANT_HALF = 600 --@tune 300 1500 metal of the demand of antiair at which half of AA_SHARE is wanted
local AA_LOOK_FRAMES = 150 --@tune 60 300 frames between two looks at the demand of antiair
--the stop of the air (AirGo): the antiair of the enemy over the metal of our planes
local AIR_STOP_FROM = 1.5 --@tune 1 3 the ratio up to which the planes are made in full
local AIR_STOP_TO = 4 --@tune 2 8 the ratio from which no plane is made
local AIR_STOP_LEAST = 300 --@tune 150 600 metal: our planes count at least this
local AIR_STOP_FRAMES = 300 --@tune 150 600 frames between two looks
local AIR_STOP_STEP = 0.25 --@tune 0.1 0.5 a change of AirGo this big has its line airstop
local AA_MEMORY_HALF = 5400 --@tune 2700 10800 frames: a mobile antiair of the enemy out of sight counts half after so long
local AIR_RISK = 0 --@tune 0 300 the threat of the antiair of the enemy (ThreatAM, A) over which a plane does not go
local PATROL_RADIUS = 1500 --@tune 750 3000 elmos from a point of ours within which the air of the enemy presses on it
local PATROL_SPAN = 600 --@tune 300 1200 elmos of the patrol, from its point toward the middle of the map
local INTERCEPT_RADIUS = 2500 --@tune 1200 4000 elmos from the patrol point within which a plane of the enemy is intercepted
local INTERCEPT_FRAMES = 900 --@tune 450 1800 frames an intercept lasts at most
local AIR_LOOK_FRAMES = 90 --@tune 45 180 frames between two looks of a patrol at the air of the enemy
local AIR_MOVE = 1.5 --@tune 1.2 3 the pressure of another point over the one of the patrol that moves it there
local ESCORT_FIGHTERS = 2 --@tune 1 4 fighters at least with an escort
local DAMAGE_WEIGHT = 1 --@tune 0.5 3 the weight of a metal of the damage by planes against a metal of planes seen

local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsDead = Spring.GetUnitIsDead
local mathSqrt = math.sqrt
local mathMax = math.max
local HUGE = math.huge

-- the planes of the enemy in sight

--the planes of the enemy in the los of the alliance at this frame (EnemyAM): their unit ID, x, z, kind and unit, in
--AIR_SEEN (used again); how many
function MilitaryTM:EnemyAir()
	local frame = spGetGameFrame()
	if self.airSeenFrame == frame then
		return self.airSeenCount
	end
	local SEEN, count = self.AIR_SEEN, 0
	local enemyam = self.ai.enemyam ---@type table?
	for _, ENEMY in ipairs(enemyam and enemyam.LIST or {}) do
		local UNIT = ENEMY.UNIT
		if ENEMY.set == "los" and UNIT and UNIT.mtype == "air" then
			local x, _, z = spGetUnitPosition(ENEMY.id)
			if x then
				count = count + 1
				local PLANE = SEEN[count] or {}
				PLANE.id, PLANE.x, PLANE.z, PLANE.UNIT = ENEMY.id, x, z, UNIT
				PLANE.kind = MilitaryTM.AirKind(UNIT) or "other"
				SEEN[count] = PLANE
			end
		end
	end
	self.airSeenFrame, self.airSeenCount = frame, count
	return count
end

--the antiair of the enemy (ThreatAM, layer A) that a plane UNIT risks at x, z; 0 out of the map
function MilitaryTM:AirRisk(UNIT, x, z)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	return i and self.ai.threatam:ThreatFor(UNIT, i) or 0
end

--the pressure of the air of the enemy on x, z: the metal of its bombers and gunships in sight within PATROL_RADIUS, and
--DAMAGE_WEIGHT times the damage that planes did to us there (DamageAM)
function MilitaryTM:AirPressure(x, z)
	local pressure, reach = 0, PATROL_RADIUS * PATROL_RADIUS ---@type number, number
	local SEEN = self.AIR_SEEN
	for n = 1, self:EnemyAir() do
		local PLANE = SEEN[n] --[[@as table]]
		local harmful = PLANE.kind == "bomber" or PLANE.kind == "gunship"
		if harmful and self:distanceSquared(x, z, PLANE.x, PLANE.z) <= reach then
			pressure = pressure + PLANE.UNIT.metalCost
		end
	end
	local damageam = self.ai.damageam ---@type table?
	if damageam and damageam.AirDamage then
		pressure = pressure + DAMAGE_WEIGHT * damageam:AirDamage(x, z, PATROL_RADIUS)
	end
	return pressure
end

-- what CompositionTM asks

--the share of the metal of the army that the mobile antiair should be (T81), a curve of the demand: AA_SHARE * demand /
--(demand + AA_WANT_HALF), 0 without demand, half of AA_SHARE at AA_WANT_HALF, AA_SHARE at the most. The demand: the
--metal of the bombers and gunships of the enemy in sight, and the damage that planes did to the ally team (DamageAM,
--fading), DAMAGE_WEIGHT a metal. Again every AA_LOOK_FRAMES
function MilitaryTM:AAWant()
	local frame = spGetGameFrame()
	if frame - self.aaWantFrame < AA_LOOK_FRAMES then
		return self.aaWant
	end
	local demand, SEEN = 0, self.AIR_SEEN ---@type number, table[]
	for n = 1, self:EnemyAir() do
		local PLANE = SEEN[n] --[[@as table]]
		if PLANE.kind == "bomber" or PLANE.kind == "gunship" then
			demand = demand + PLANE.UNIT.metalCost
		end
	end
	local damageam = self.ai.damageam ---@type table?
	if damageam and damageam.AirDamage then
		demand = demand + DAMAGE_WEIGHT * damageam:AirDamage()
	end
	self.aaWant, self.aaDemand, self.aaWantFrame = AA_SHARE * demand / (demand + AA_WANT_HALF), demand, frame
	return self.aaWant
end

--the air goes (1) or stops (0) (T81, as aa_threat of BARb): the antiair of the enemy (the metal of its buildings that
--hit planes, seen and alive, and of its mobile units of the ground that hit planes, seen, then remembered halving every
--AA_MEMORY_HALF out of sight, until they die) over the metal of our planes (LabsTM:AirMetal, at least AIR_STOP_LEAST):
--1 up to AIR_STOP_FROM, 0 from AIR_STOP_TO, a line between; the planes are made again as the ratio falls. TacticTM
--weighs the flag of the air by it, CompositionTM the bombers. Every AIR_STOP_FRAMES; a line airstop at every change of
--AIR_STOP_STEP
function MilitaryTM:AirGo()
	local frame = spGetGameFrame()
	if frame - self.airStopFrame < AIR_STOP_FRAMES then
		return self.airStopGo
	end
	self.airStopFrame = frame
	local enemyam, SEEN, METAL = self.ai.enemyam, self.AA_SEEN, self.AA_METAL ---@type table, table, table
	local antiair = 0 ---@type number
	for _, BUILDING in pairs(enemyam.STATICS) do
		if BUILDING.UNIT.RANGE.A > 0 then
			antiair = antiair + BUILDING.UNIT.metalCost
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST) do
		local UNIT = ENEMY.UNIT
		if UNIT and UNIT.mtype ~= "air" and not UNIT.isImmobile and UNIT.RANGE.A > 0 then
			SEEN[ENEMY.id], METAL[ENEMY.id] = frame, UNIT.metalCost
		end
	end
	for id, seen in pairs(SEEN) do
		if spGetUnitIsDead(id) ~= false then
			SEEN[id], METAL[id] = nil, nil
		else
			antiair = antiair + METAL[id] * 0.5 ^ ((frame - seen) / AA_MEMORY_HALF)
		end
	end
	local air = self.ai.labstm:AirMetal()
	local ratio = antiair / mathMax(air, AIR_STOP_LEAST)
	local go = mathMax(0, math.min(1, (AIR_STOP_TO - ratio) / (AIR_STOP_TO - AIR_STOP_FROM)))
	local changed = math.abs(go - self.airStopLine) >= AIR_STOP_STEP or go ~= self.airStopLine and (go == 0 or go == 1)
	if changed then
		self.airStopLine = go
		if DebugGM.BLACKBOX then
			local text = string.format("go=%.2f antiair=%d air=%d ratio=%.2f", go, antiair, air, ratio)
			DebugGM.BB(frame, self.teamId, "airstop", text)
		end
	end
	self.airStopGo, self.airAntiair = go, antiair
	return go
end

--the line air of the black box, every minute (T81): our planes of the army by kind (alive or in a lab) and their metal,
--the scouts of the air and the radar planes, the metal of the planes of the enemy in sight (EnemyAM) and of its antiair
--(AirGo), AirGo, AAWant, our mobile antiair (its metal) and our towers that hit planes, the intercepts, the bombings and
--their targets killed
function MilitaryTM:AirText()
	local labstm, DEFS = self.ai.labstm, self.ai.armygm.DEFS ---@type table, table
	local fighters, bombers, gunships = 0, 0, 0
	for defId, metal in pairs(labstm.ARMY_METAL or {}) do
		local UNIT = DEFS[defId] ---@type table?
		local kind = UNIT and MilitaryTM.AirKind(UNIT)
		local count = UNIT and kind and math.floor(metal / UNIT.metalCost + 0.5) or 0
		if kind == "fighter" then
			fighters = fighters + count
		elseif kind == "bomber" then
			bombers = bombers + count
		elseif kind == "gunship" then
			gunships = gunships + count
		end
	end
	local towers = 0
	for _, TOWER in ipairs(self.ai.statictm:Towers()) do
		towers = towers + (TOWER.UNIT.RANGE.A > 0 and 1 or 0)
	end
	local C, go, aaWant = self.counts, self:AirGo(), self:AAWant()
	return string.format(
		"fighters=%d bombers=%d gunships=%d air_metal=%d air_scouts=%d radar_planes=%d enemy_air=%d enemy_aa=%d"
			.. " go=%.2f aa_want=%.2f aa_mobile=%d aa_towers=%d intercepts=%d bombs=%d bombed=%d",
		fighters,
		bombers,
		gunships,
		labstm:AirMetal(),
		labstm:Scouts("air"),
		labstm:Scouts("radar"),
		self.ai.enemyam:AirMetal(),
		self.airAntiair,
		go,
		aaWant,
		labstm:AntiairMetal(),
		towers,
		C.intercepts,
		C.bombs,
		C.bombed
	)
end

-- the mission airpatrol

local MISSION = {
	name = "airpatrol",
	mode = "air", --its own way (MISSION.Go): PATROL, GUARD or ATTACK
	endsOnArrival = false,
	engagesOnArrival = false,
	follows = false,
	ENGAGE = false, --the planes are never engaged: no estimate, no retreat
	avoids = false,
	joins = false,
	leaves = true,
	unfollowed = true, --planes: no support goes with them
	OPTION = {
		name = "military:airpatrol",
		family = "military",
		mode = "airpatrol",
		CONSIDERATIONS = {
			{ input = "fightersReady", curve = "linear", from = 0, to = 1 },
		},
	},
}
MilitaryTM.MISSIONS.airpatrol = MISSION

--the state of a squad for the patrol: the last look, its intercept (target 0 if none) since targetFrame, the unit of the
--bombers it guards
function MISSION.NewState()
	return { look = 0, target = 0, targetFrame = 0, guarded = 0 }
end

function MISSION.NewLog() --the record of its lines airpatrol (DebugGM.BLACKBOX)
	return { on = false, frame = 0, kind = "", units = 0, intercepts = 0, killed = 0, targetName = "", targetMetal = 0 }
end

--a bomber or a gunship of the enemy came into sight (MilitaryTM:UnitEnteredLos): the patrols intercept it
function MISSION.Seen(tm, UNIT, _, _, frame)
	local kind = MilitaryTM.AirKind(UNIT)
	if kind == "bomber" or kind == "gunship" then
		tm:AirSeen(frame)
	end
end

function MISSION.Accepts(behaviour)
	return behaviour ~= nil and not behaviour.isScout
end

function MISSION.Fits(behaviour) --a fighter
	return MilitaryTM.AirKind(behaviour.UNIT) == "fighter" and not behaviour.isScout
end

function MISSION.Need(tm, SQUAD) --all its fighters go: what they are
	return (tm:fitForce(SQUAD, MISSION.Fits))
end

--an escort if a squad of bombers needs one, else the patrol point
function MISSION.Choose(tm, SQUAD, _, _, GOAL)
	return tm:chooseEscortOfBombers(SQUAD, GOAL) or tm:choosePatrol(SQUAD, GOAL)
end

--an escort is over once its bombers are gone or no longer bomb; a patrol never (it moves at its turn)
function MISSION.Over(tm, _, GOAL)
	if GOAL.airEscort > 0 then
		return tm:bombersOf(GOAL.airEscort) == nil
	end
	return false
end

function MISSION.Units(tm, _, GOAL) --of an escort: as many fighters as its bombers, ESCORT_FIGHTERS at least
	if GOAL.airEscort <= 0 then
		return nil
	end
	local BOMBERS = tm:bombersOf(GOAL.airEscort)
	return mathMax(ESCORT_FIGHTERS, BOMBERS and #BOMBERS.MEMBERS or 0)
end

function MISSION.Go(tm, SQUAD) --a patrol joins the one at its point, an escort the one of its bombers, if any
	local GOAL = SQUAD.GOAL
	local OTHER = GOAL.airEscort > 0 and tm:bombersEscorted(GOAL.airEscort, SQUAD) or tm:patrolAt(SQUAD)
	if OTHER then
		tm:merge(SQUAD, OTHER)
		return true
	end
	tm:airGo(SQUAD)
	return true
end

--a unit that joins the squad takes its order
function MISSION.Join(tm, SQUAD)
	tm:airGo(SQUAD)
	return true
end

--at its turn: the intercept is looked at (over, or a new one), the escort follows its bombers, the patrol moves to a
--better point. Always true: no engagement and no timeout for the planes
function MISSION.Turn(tm, SQUAD, frame)
	local AIR, STATE = SQUAD.LOG.airpatrol, SQUAD.STATE.airpatrol
	AIR.units = mathMax(AIR.units, #SQUAD.MEMBERS)
	if STATE.target > 0 then
		local how = tm:interceptOver(SQUAD, frame)
		if how then
			tm:endIntercept(SQUAD, how, frame)
			tm:airGo(SQUAD)
		end
		return true
	end
	local GOAL = SQUAD.GOAL
	if GOAL.airEscort > 0 then
		if STATE.guarded ~= tm:escortLeader(GOAL.airEscort) and tm:mayOrder(SQUAD) then
			tm:airGo(SQUAD)
		end
		return true
	end
	if frame - STATE.look < AIR_LOOK_FRAMES or not tm:mayOrder(SQUAD) then
		return true
	end
	STATE.look = frame
	if tm:intercept(SQUAD, frame) then
		return true
	end
	local NEXT = tm.NEXT
	if tm:choosePatrol(SQUAD, NEXT) and NEXT.airPressure > AIR_MOVE * mathMax(tm:AirPressure(GOAL.x, GOAL.z), 1) then
		GOAL.x, GOAL.z, GOAL.airPressure = NEXT.x, NEXT.z, NEXT.airPressure
		tm:airGo(SQUAD)
	end
	return true
end

function MISSION.Started(_, SQUAD, frame)
	local AIR = SQUAD.LOG.airpatrol
	AIR.on, AIR.frame, SQUAD.STATE.airpatrol.look, AIR.intercepts, AIR.killed = true, frame, frame, 0, 0
	AIR.kind = SQUAD.GOAL.airEscort > 0 and "escort" or "patrol"
	AIR.units = #SQUAD.MEMBERS
end

--the line airpatrol of the mission; its units are the most it had, counted at its turns and at its end (SGO 3, task 2:
--counted at the start they were almost always 1, the others join after)
function MISSION.Ended(tm, SQUAD, how, frame)
	local AIR = SQUAD.LOG.airpatrol
	if not AIR.on then
		return
	end
	AIR.units = mathMax(AIR.units, #SQUAD.MEMBERS)
	if SQUAD.STATE.airpatrol.target > 0 then
		tm:endIntercept(SQUAD, "over", frame)
	end
	AIR.on = false
	if DebugGM.BLACKBOX then
		local text = string.format(
			"squad=%d mission=%s units=%d intercepts=%d killed=%d frames=%d how=%s",
			SQUAD.id,
			AIR.kind,
			AIR.units,
			AIR.intercepts,
			AIR.killed,
			frame - AIR.frame,
			how
		)
		DebugGM.BB(frame, tm.teamId, "airpatrol", text)
	end
end

TacticTM.AddInput("fightersReady", function(tactic, SQUAD) --of the squad that picks: FightersReady
	return tactic.ai.militarytm:FightersReady(SQUAD)
end, true)

function MilitaryTM:FightersReady(SQUAD) --1 with a fighter in the squad, else 0
	return SQUAD and self:fitCount(SQUAD, MISSION.Fits) > 0 and 1 or 0
end

TacticTM.AddOption(MISSION.OPTION)

-- the goal

--the squad of bombers on its way whose escort lacks fighters (none, or fewer than its bombers and ESCORT_FIGHTERS;
--the first), in GOAL; false if none
function MilitaryTM:chooseEscortOfBombers(SQUAD, GOAL)
	for _, OTHER in ipairs(self.SQUADS) do
		if OTHER ~= SQUAD and self:bombersOf(OTHER.id) then
			local ESCORT = self:bombersEscorted(OTHER.id, SQUAD)
			if not ESCORT or #ESCORT.MEMBERS < mathMax(ESCORT_FIGHTERS, #OTHER.MEMBERS) then
				MilitaryTM.AirGoal(GOAL, OTHER.centreX, OTHER.centreZ, OTHER.id, 0)
				return true
			end
		end
	end
	return false
end

--the active squad of bombers with that id (its mission bomb), nil if none
function MilitaryTM:bombersOf(id)
	for _, OTHER in ipairs(self.SQUADS) do
		if OTHER.id == id then
			local bomb = not OTHER.gone and OTHER.state == "active" and OTHER.MISSION and OTHER.MISSION.escorted
			return bomb and #OTHER.MEMBERS > 0 and OTHER or nil
		end
	end
	return nil
end

--another active patrol (not an escort) at the patrol point of the squad, nil if none
function MilitaryTM:patrolAt(SQUAD)
	local GOAL, near = SQUAD.GOAL, self.REACHED * self.REACHED
	if GOAL.airEscort > 0 then
		return nil
	end
	for _, OTHER in ipairs(self.SQUADS) do
		local patrol = OTHER ~= SQUAD and OTHER.MISSION == MISSION and OTHER.GOAL.airEscort <= 0
		if
			patrol
			and #OTHER.MEMBERS > 0
			and self:distanceSquared(GOAL.x, GOAL.z, OTHER.GOAL.x, OTHER.GOAL.z) <= near
		then
			return OTHER
		end
	end
	return nil
end

--the squad of fighters (but BUT) that escorts the squad of bombers id, nil if none
function MilitaryTM:bombersEscorted(id, BUT)
	for _, OTHER in ipairs(self.SQUADS) do
		if OTHER ~= BUT and OTHER.MISSION == MISSION and OTHER.GOAL.airEscort == id and #OTHER.MEMBERS > 0 then
			return OTHER
		end
	end
	return nil
end

function MilitaryTM:escortLeader(id) --the unit ID that an escort of the squad of bombers id guards, 0 if none
	local BOMBERS = self:bombersOf(id)
	return BOMBERS and BOMBERS.MEMBERS[1].id or 0
end

--the point of ours with the highest pressure of the air of the enemy (AirPressure), out of its antiair for the planes
--of the squad: the anchors of the defense (the base first) and the active squads of ours on the ground; the base if
--none presses. In GOAL; false without a base nor a squad
function MilitaryTM:choosePatrol(SQUAD, GOAL)
	local BEST = self.PATROL_BEST
	BEST.x, BEST.z, BEST.pressure = nil, nil, -1
	for k = 1, self:Anchors() do
		local ANCHOR = self.ANCHORS[k] --[[@as table]]
		self:patrolCandidate(SQUAD, ANCHOR.x, ANCHOR.z)
	end
	for _, OTHER in ipairs(self.SQUADS) do
		if OTHER.state == "active" and OTHER.mtype ~= "air" and #OTHER.MEMBERS > 0 then
			self:patrolCandidate(SQUAD, OTHER.centreX, OTHER.centreZ)
		end
	end
	if not BEST.x then
		return false
	end
	MilitaryTM.AirGoal(GOAL, BEST.x, BEST.z, 0, BEST.pressure)
	return true
end

function MilitaryTM:patrolCandidate(SQUAD, x, z) --x, z is the best point so far (PATROL_BEST) if it presses more
	if self:AirRisk(SQUAD.UNIT, x, z) > AIR_RISK then
		return
	end
	local BEST, pressure = self.PATROL_BEST, self:AirPressure(x, z) ---@type table, number
	if pressure > BEST.pressure then
		BEST.x, BEST.z, BEST.pressure = x, z, pressure
	end
end

function MilitaryTM.AirGoal(GOAL, x, z, escort, pressure) --the goal of a mission of the air
	GOAL.x, GOAL.z, GOAL.airEscort, GOAL.airPressure = x, z, escort, pressure
	GOAL.blobId, GOAL.blobKind, GOAL.cell, GOAL.POINT, GOAL.hold, GOAL.anchor = 0, "", 0, false, false, ""
	GOAL.threat, GOAL.need, GOAL.road = 0, 0, 0
	GOAL.raidKind, GOAL.raidId, GOAL.raidOrder, GOAL.builder = "", 0, "", 0
end

-- the way

--the order of the squad: GUARD the first unit of its bombers (escort); else from its point PATROL to PATROL_SPAN
--toward the middle of the map. The squad never times out (it arrives at once), and its orders have no timeout: the
--outbox takes only a game frame. One order for each plane: '2-1' takes one unit
function MilitaryTM:airGo(SQUAD)
	local GOAL, STATE = SQUAD.GOAL, SQUAD.STATE.airpatrol
	SQUAD.phase, SQUAD.arrived = "air", true
	if SQUAD.dirty then
		self:rebuild(SQUAD)
	end
	self:CountOrder(SQUAD)
	SQUAD.serial, SQUAD.timeout = SQUAD.serial + 1, HUGE
	if GOAL.airEscort > 0 then
		STATE.guarded = self:escortLeader(GOAL.airEscort)
		if STATE.guarded > 0 then
			self.GUARD_PARAMS[1] = STATE.guarded
			self.game:GiveOrder(SQUAD.IDS, CMD.GUARD, self.GUARD_PARAMS, 0, "1-2")
		end
		return
	end
	local grid = self.ai.gridgm
	local midX, midZ = grid.gridSideX * grid.gridSize / 2, grid.gridSideZ * grid.gridSize / 2
	local dx, dz = midX - GOAL.x, midZ - GOAL.z
	local length = mathSqrt(dx * dx + dz * dz)
	local toX, toZ = GOAL.x, GOAL.z
	if length > 1 then
		local span = math.min(PATROL_SPAN, length)
		toX, toZ = GOAL.x + dx / length * span, GOAL.z + dz / length * span
	end
	local CMDS, PARAMS, OPTS = self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS
	local FROM, TO = PARAMS[1] or {}, PARAMS[2] or {}
	FROM[1], FROM[2], FROM[3] = GOAL.x, spGetGroundHeight(GOAL.x, GOAL.z), GOAL.z
	TO[1], TO[2], TO[3] = toX, spGetGroundHeight(toX, toZ), toZ
	CMDS[1], PARAMS[1], OPTS[1] = CMD.MOVE, FROM, 0
	CMDS[2], PARAMS[2], OPTS[2] = CMD.PATROL, TO, CMD.OPT_SHIFT
	for k = #CMDS, 3, -1 do
		CMDS[k], OPTS[k] = nil, nil
	end
	self:QueueToMembers(SQUAD, CMDS, PARAMS, OPTS, nil)
end

-- the intercept

--the bomber or gunship of the enemy in sight closest to the patrol point within INTERCEPT_RADIUS of it, out of its
--antiair: ATTACK on it (true); false if none
function MilitaryTM:intercept(SQUAD, frame)
	local GOAL, SEEN = SQUAD.GOAL, self.AIR_SEEN
	local best, closest = nil, INTERCEPT_RADIUS * INTERCEPT_RADIUS ---@type table?, number
	for n = 1, self:EnemyAir() do
		local PLANE = SEEN[n] --[[@as table]]
		if PLANE.kind == "bomber" or PLANE.kind == "gunship" then
			local distance = self:distanceSquared(GOAL.x, GOAL.z, PLANE.x, PLANE.z)
			if distance <= closest and self:AirRisk(SQUAD.UNIT, PLANE.x, PLANE.z) <= AIR_RISK then
				best, closest = PLANE, distance
			end
		end
	end
	if not best then
		return false
	end
	local AIR, STATE = SQUAD.LOG.airpatrol, SQUAD.STATE.airpatrol
	STATE.target, AIR.targetName, STATE.targetFrame = best.id, best.UNIT.name, frame
	AIR.targetMetal, AIR.intercepts = best.UNIT.metalCost, AIR.intercepts + 1
	self.counts.intercepts = self.counts.intercepts + 1
	if SQUAD.dirty then
		self:rebuild(SQUAD)
	end
	self:CountOrder(SQUAD)
	SQUAD.serial = SQUAD.serial + 1
	self.GUARD_PARAMS[1] = best.id
	self.game:GiveOrder(SQUAD.IDS, CMD.ATTACK, self.GUARD_PARAMS, 0, "1-2", frame + INTERCEPT_FRAMES)
	return true
end

--how the intercept is over: killed, gone (out of sight), antiair (its target under it), timeout; nil if not
function MilitaryTM:interceptOver(SQUAD, frame)
	local STATE = SQUAD.STATE.airpatrol
	local target = STATE.target
	if spGetUnitIsDead(target) ~= false then
		return "killed"
	end
	local ENEMY = self.ai.enemyam and self.ai.enemyam.ENEMIES[target] ---@type table?
	if not ENEMY or ENEMY.set ~= "los" then
		return "gone"
	end
	local x, _, z = spGetUnitPosition(target)
	if x and self:AirRisk(SQUAD.UNIT, x, z) > AIR_RISK then
		return "antiair"
	end
	if frame - STATE.targetFrame >= INTERCEPT_FRAMES then
		return "timeout"
	end
	return nil
end

function MilitaryTM:endIntercept(SQUAD, how, frame) --the line airpatrol of the intercept
	local AIR, STATE = SQUAD.LOG.airpatrol, SQUAD.STATE.airpatrol
	if how == "killed" then
		AIR.killed = AIR.killed + 1
	end
	if DebugGM.BLACKBOX then
		local text = string.format(
			"squad=%d intercept=%s metal=%d units=%d frames=%d how=%s",
			SQUAD.id,
			AIR.targetName,
			AIR.targetMetal,
			#SQUAD.MEMBERS,
			frame - STATE.targetFrame,
			how
		)
		DebugGM.BB(frame, self.teamId, "airpatrol", text)
	end
	STATE.target = 0
end

--a plane of the enemy came into sight (MilitaryTM:UnitEnteredLos): every patrol takes an intercept now if it may have
--an order, else it looks at its next turn
function MilitaryTM:AirSeen(frame)
	self.airSeenFrame = -1
	for _, SQUAD in ipairs(self.SQUADS) do
		local patrol = SQUAD.MISSION == MISSION and SQUAD.GOAL.airEscort <= 0 and SQUAD.state == "active"
		if patrol and SQUAD.STATE.airpatrol.target <= 0 and #SQUAD.MEMBERS > 0 then
			if self:mayOrder(SQUAD) then
				self:intercept(SQUAD, frame)
			else
				SQUAD.STATE.airpatrol.look = -AIR_LOOK_FRAMES
			end
		end
	end
end
