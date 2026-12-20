--the air of MilitaryTM (T81, 10 December 2026): what the planes of the squads are, the planes of the enemy in sight, the
--antiair of the enemy, and the mission airpatrol of the fighters. The kinds of planes (AirKind, from the categories
--of ArmyGM): fighter (they shoot planes only), bomber (they hit the ground as they pass), gunship (the other armed
--planes of the ground); the others (scouts, transports, torpedoers, drones) are none.
--airpatrol: the fighters, all of them, in a squad. Its goal, in this order:
--  escort: a squad of bombers on its way (military_bomb.lua) with no escort, GUARD on its first unit for the whole
--          trip (the user: "scortano i bombardieri"); at most as many fighters as its bombers, ESCORT_FIGHTERS at least
--  patrol: PATROL over what we protect (the base, the squads of ours on the ground),
--          where the pressure of the air of the enemy is highest: the metal of its bombers and gunships seen within
--          PATROL_RADIUS and the damage that planes did to us there (DamageAM, fading); the base if none. Not where
--          the antiair of the enemy (ThreatAM, layer A) is over AIR_RISK. From the point PATROL_SPAN cells toward the
--          middle of the map, and back
--Intercept (an event, UnitEnteredLos, and at every AIR_LOOK_FRAMES): a bomber or a gunship of the enemy in sight
--within INTERCEPT_RADIUS of the patrol point, out of its antiair, ATTACK on it; the fighters of the enemy are left
--alone (the user: they do not hurt us). It ends once the target is dead, out of sight, under antiair, or after
--INTERCEPT_FRAMES; then the patrol again. The fighters never attack the ground: they have no weapon for it.
--A patrol looks at a better point every AIR_LOOK_FRAMES: one with AIR_MOVE times the pressure of its own.
--The black box: a line airpatrol at the end of every intercept and of every mission

--TEMPORARY: the numbers of the air. Metal as ThreatAM counts
local AA_PART = 0.1 --order 63 (pandaro): the mobile antiair wanted, a part of the metal of the gunships of the enemy
local AA_LEAST = 0.01 --order 63: the mobile antiair wanted, at least this part of the metal of our army of the ground
local AA_MOST = 0.1 --order 63: and at most this part
local AA_LINE_STEP = 0.1 --a change of the threat of the air this big has its line aa (order 63: a tenth)
local AA_LOOK_FRAMES = 150 --@tune 60 300 frames between two looks at the demand of antiair
--the stop of the air (AirGo): the antiair of the enemy over the metal of our planes
local AIR_STOP_FROM = 1.5 --@tune 1 3 the ratio up to which the planes are made in full
local AIR_STOP_TO = 4 --@tune 2 8 the ratio from which no plane is made
local AIR_STOP_LEAST = 300 --@tune 150 600 metal: our planes count at least this
local AIR_STOP_FRAMES = 300 --@tune 150 600 frames between two looks
local AIR_STOP_STEP = 0.25 --@tune 0.1 0.5 a change of AirGo this big has its line airstop
local AIR_RISK = 0 --@tune 0 300 the threat of the antiair of the enemy (ThreatAM, A) over which a plane does not go
local PATROL_RADIUS = 1500 --@tune 750 3000 elmos from a point of ours within which the air of the enemy presses on it
local PATROL_SPAN = 2.5 --@tune 1 5 cells of the patrol, from its point toward the middle of the map
local INTERCEPT_RADIUS = 2500 --@tune 1200 4000 elmos from the patrol point within which a plane of the enemy is intercepted
local INTERCEPT_FRAMES = 900 --@tune 450 1800 frames an intercept lasts at most
local AIR_LOOK_FRAMES = 90 --@tune 45 180 frames between two looks of a patrol at the air of the enemy
local AIR_MOVE = 1.5 --@tune 1.2 3 the pressure of another point over the one of the patrol that moves it there
local ESCORT_FIGHTERS = 2 --@tune 1 4 fighters at least with an escort
local DAMAGE_WEIGHT = 1 --@tune 0.5 3 the weight of a metal of the damage by planes against a metal of planes seen
--order 77 (pandaro): the group of the hidden mode, by kind (PlaneKind)
local GROUP = { fighter = 10, scout = 1, bomber = 10 } ---@type table<string, integer>

local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt
local mathMax = math.max
local HUGE = math.huge

-- the planes of the enemy in sight

--the planes of the enemy in the los of the alliance at this frame (EnemyAM:InSight): their unit ID, x, z, kind and
--unit, in AIR_SEEN (used again); how many
function MilitaryTM:EnemyAir()
	local frame = spGetGameFrame()
	if self.airSeenFrame == frame then
		return self.airSeenCount
	end
	local SEEN, count = self.AIR_SEEN, 0
	local enemyam = self.ai.enemyam ---@type table
	local SIGHT = enemyam.SIGHT ---@type table[]
	for n = 1, enemyam:InSight() do
		local ENEMY = SIGHT[n] --[[@as table]]
		local UNIT = ENEMY.UNIT ---@type table
		if UNIT.mtype == "air" then
			count = count + 1
			local PLANE = SEEN[count] or {}
			PLANE.id, PLANE.x, PLANE.z, PLANE.UNIT = ENEMY.id, ENEMY.x, ENEMY.z, UNIT
			PLANE.kind = MilitaryTM.AirKind(UNIT) or "other"
			SEEN[count] = PLANE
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
		if harmful and Toolbox.DistanceSquared(x, z, PLANE.x, PLANE.z) <= reach then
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

--the metal of the mobile antiair wanted (order 63, pandaro): AA_PART of the threat of the air (EnemyAM:GunshipMetal), held
--between AA_LEAST and AA_MOST of the metal of our army of the ground (LabsTM: the army, alive or in a lab, without its
--planes); 0 without a gunship of the enemy seen. Again every AA_LOOK_FRAMES; a line aa at every change of the threat
--of a tenth (or from or to 0)
function MilitaryTM:AAWant()
	local frame = spGetGameFrame()
	if frame - self.aaWantFrame < AA_LOOK_FRAMES then
		return self.aaWant
	end
	local labstm = self.ai.labstm ---@type table
	local threat = self.ai.enemyam:GunshipMetal() ---@type number
	local _, army = labstm:ArmyMetal()
	local ground = mathMax(0, army - labstm:AirMetal())
	local want = threat > 0 and mathMax(AA_LEAST * ground, math.min(AA_PART * threat, AA_MOST * ground)) or 0
	self.aaWant, self.aaDemand, self.aaWantFrame = want, threat, frame
	local last = self.aaLine
	if (threat > 0) ~= (last > 0) or last > 0 and math.abs(threat - last) >= AA_LINE_STEP * last then
		self.aaLine = threat
		if DebugGM.BLACKBOX then
			local text =
				string.format("threat=%d want=%d have=%d ground=%d", threat, want, labstm:AntiairMetal(), ground)
			DebugGM.BB(frame, self.teamId, "aa", text)
		end
	end
	return want
end

--the air goes (1) or stops (0) (T81, as aa_threat of BARb): the antiair of the enemy (EnemyAM:Antiair, the metal of
--its antiair seen and remembered) over the metal of our planes (LabsTM:AirMetal, at least AIR_STOP_LEAST):
--1 up to AIR_STOP_FROM, 0 from AIR_STOP_TO, a line between; the planes are made again as the ratio falls. TacticTM
--weighs the flag of the air by it, CompositionTM the bombers. Every AIR_STOP_FRAMES; a line airstop at every change of
--AIR_STOP_STEP
function MilitaryTM:AirGo()
	local frame = spGetGameFrame()
	if frame - self.airStopFrame < AIR_STOP_FRAMES then
		return self.airStopGo
	end
	self.airStopFrame = frame
	local antiair = self.ai.enemyam:Antiair() ---@type number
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
	for _, TOWER in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		towers = towers + (TOWER.UNIT.RANGE.A > 0 and 1 or 0)
	end
	local C, go, aaWant = self.counts, self:AirGo(), self:AAWant()
	return string.format(
		"fighters=%d bombers=%d gunships=%d air_metal=%d air_scouts=%d radar_planes=%d enemy_air=%d enemy_aa=%d"
			.. " go=%.2f aa_want=%d aa_mobile=%d aa_towers=%d intercepts=%d bombs=%d bombed=%d",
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

-- the air of the team (order 77, pandaro): the fighters, the bombers and the scouts of the air make no squad, they are
-- the mission air, alone. Two modes: hidden while no threat of the air is seen (EnemyAM:AirThreat: a plane, or a lab
-- of planes finished or under way); line from the first one seen, for good (a line airmode at the change). Hidden: the
-- lab of planes makes GROUP (10 fighters, 1 scout, 10 bombers) and stops; line: only fighters. With AirGo at 0 it
-- makes none (the stop of the air). All our planes wait at the rally point: of the cells on the edge of the map, the
-- one farthest from the enemy known closest to it (the cells of its mobile units and of its buildings, EnemyAM, and the
-- starts of the enemy teams alive); looked at every AIR_LOOK_FRAMES, moved only to a farther one

local AIR = {
	name = "air",
	alone = true, --each plane alone: AddUnit, RemoveUnit; the group is MilitaryTM.PLANES
	OPTION = nil,
}
MilitaryTM.MISSIONS.air = AIR

function AIR.Init(tm)
	tm:initAir()
end

function AIR.Accepts(behaviour) --a plane of ours: a fighter, a bomber, a scout of the air
	return behaviour ~= nil and MilitaryTM.PlaneKind(behaviour) ~= nil
end

function AIR.AddUnit(tm, plane)
	tm:addPlane(plane)
end

function AIR.RemoveUnit(tm, plane)
	tm:removePlane(plane)
end

function AIR.RoundEnd(tm, frame)
	tm:turnAir(frame)
end

--the kind of a plane of ours: fighter, bomber (MilitaryTM.AirKind), scout (a scout of the air: of a lot of scouts);
--nil else
function MilitaryTM.PlaneKind(behaviour)
	local UNIT = behaviour.UNIT
	if UNIT.mtype ~= "air" then
		return nil
	elseif behaviour.isScout then
		return "scout"
	end
	local kind = MilitaryTM.AirKind(UNIT)
	return (kind == "fighter" or kind == "bomber") and kind or nil
end

function MilitaryTM:initAir()
	self.PLANES = {} ---@type table[] the MilitaryB of our planes, in a row
	self.airMode = "" ---@type string hidden or line; "" before the first look
	self.rallyX, self.rallyZ = nil, nil ---@type number?, number? the rally point of the planes
	self.airLook = -AIR_LOOK_FRAMES ---@type integer the frame of the last look of the air
	self.FOES = {} ---@type number[] x, z of the enemy known, in a row (knownFoes)
	self.foeCount = 0 ---@type integer
end

function MilitaryTM:addPlane(plane) --it is there: in the group, and where the mode wants it
	local PLANES = self.PLANES
	PLANES[#PLANES + 1] = plane
	plane.airKind = MilitaryTM.PlaneKind(plane) ---@type string
	plane.airAt = "" ---@type string where its last order sent it: rally
	self:AirMode()
	self:toRally(plane)
end

function MilitaryTM:removePlane(plane) --it is dead
	local PLANES = self.PLANES
	for n = #PLANES, 1, -1 do
		if PLANES[n] == plane then
			table.remove(PLANES, n)
			return
		end
	end
end

--the mode of the air: hidden, or line from the first threat of the air seen (EnemyAM:AirThreat), for good. A line
--airmode of the black box at a change ("mode=hidden why=start" at the first look)
function MilitaryTM:AirMode()
	if self.airMode == "line" then
		return "line"
	end
	local seen, why = self.ai.enemyam:AirThreat()
	local mode = seen and "line" or "hidden"
	if mode ~= self.airMode then
		self.airMode = mode
		if DebugGM.BLACKBOX then
			DebugGM.BB(spGetGameFrame(), self.teamId, "airmode", string.format("mode=%s why=%s", mode, why or "start"))
		end
	end
	return mode
end

--our planes by kind, alive or in a lab: fighters, bombers (LabsTM, the army by its metal), scouts (of the air and
--radar planes, ordered too)
function MilitaryTM:AirMade()
	local labstm, DEFS = self.ai.labstm, self.ai.armygm.DEFS ---@type table, table
	local fighters, bombers = 0, 0
	for defId, metal in pairs(labstm.ARMY_METAL) do
		local UNIT = DEFS[defId] ---@type table?
		local kind = UNIT and UNIT.metalCost > 0 and MilitaryTM.AirKind(UNIT)
		if kind == "fighter" then
			fighters = fighters + math.floor(metal / UNIT.metalCost + 0.5)
		elseif kind == "bomber" then
			bombers = bombers + math.floor(metal / UNIT.metalCost + 0.5)
		end
	end
	return fighters, bombers, labstm:Scouts("air") + labstm:Scouts("radar")
end

--the kind of plane that a lab of planes makes now: hidden, the first of GROUP that we have fewer of (fighters, the
--scout, bombers), nil with all of them; line, a fighter; nil with AirGo at 0
function MilitaryTM:AirWant()
	if self:AirGo() <= 0 then
		return nil
	elseif self:AirMode() == "line" then
		return "fighter"
	end
	local fighters, bombers, scouts = self:AirMade()
	if fighters < GROUP.fighter then
		return "fighter"
	elseif scouts < GROUP.scout then
		return "scout"
	elseif bombers < GROUP.bomber then
		return "bomber"
	end
	return nil
end

--the look of the air, every AIR_LOOK_FRAMES with planes: the mode, the rally point (the planes there go to the new one)
function MilitaryTM:turnAir(frame)
	if #self.PLANES == 0 or frame - self.airLook < AIR_LOOK_FRAMES then
		return
	end
	self.airLook = frame
	self:AirMode()
	if self:lookRally() then
		for _, plane in ipairs(self.PLANES) do
			if plane.airAt == "rally" then
				self:toRally(plane)
			end
		end
	end
end

function MilitaryTM:toRally(plane) --MOVE to the rally point, never dropped
	if not self.rallyX then
		self:lookRally()
	end
	if self.rallyX then
		plane.airAt = "rally"
		plane:Order(CMD.MOVE, self.rallyX, self.rallyZ, nil)
	end
end

--x, z of the enemy known in FOES: the cells of its mobile units and of its buildings (EnemyAM), the starts of the
--enemy teams alive
function MilitaryTM:knownFoes()
	local enemyam, grid = self.ai.enemyam, self.ai.gridgm ---@type table, table
	local FOES, count = self.FOES, 0
	for pass = 1, 2 do
		for _, i in ipairs(pass == 1 and enemyam.MOBILE_CELLS.LIST or enemyam.ENEMY_STATIC.LIST) do
			local POS = grid.CELLS[i].POS
			FOES[2 * count + 1], FOES[2 * count + 2], count = POS.x, POS.z, count + 1
		end
	end
	for team, START in pairs(enemyam.STARTS) do
		if not enemyam.DEAD[team] then
			FOES[2 * count + 1], FOES[2 * count + 2], count = START.x, START.z, count + 1
		end
	end
	self.foeCount = count
end

function MilitaryTM:foeDistance(x, z) --the distance squared from x, z to the enemy of FOES closest to it; huge if none
	local FOES, least = self.FOES, HUGE
	for n = 1, self.foeCount do
		local dx, dz = FOES[2 * n - 1] - x, FOES[2 * n] - z
		least = math.min(least, dx * dx + dz * dz)
	end
	return least
end

--the rally point (see GROUP) looked at again: the cell on the edge farthest from the enemy known (knownFoes); it moves
--there only if that is farther than the rally point now. True if it moved
function MilitaryTM:lookRally()
	self:knownFoes()
	local grid = self.ai.gridgm
	local sideX, sideZ = grid.gridSideX, grid.gridSideZ
	local bestX, bestZ, far = nil, nil, -1 ---@type number?, number?, number
	for X = 1, sideX do
		local step = (X == 1 or X == sideX) and 1 or math.max(sideZ - 1, 1)
		for Z = 1, sideZ, step do
			local POS = grid.CELLS[grid:GridToIndex(X, Z)].POS
			local distance = self:foeDistance(POS.x, POS.z)
			if distance > far then
				bestX, bestZ, far = POS.x, POS.z, distance
			end
		end
	end
	if not bestX or self.rallyX and far <= self:foeDistance(self.rallyX, self.rallyZ) then
		return false
	end
	self.rallyX, self.rallyZ = bestX, bestZ
	return true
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
		tm.squadstm:merge(SQUAD, OTHER)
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
		if STATE.guarded ~= tm:escortLeader(GOAL.airEscort) and tm.squadstm:mayOrder(SQUAD) then
			tm:airGo(SQUAD)
		end
		return true
	end
	if frame - STATE.look < AIR_LOOK_FRAMES or not tm.squadstm:mayOrder(SQUAD) then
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
			and Toolbox.DistanceSquared(GOAL.x, GOAL.z, OTHER.GOAL.x, OTHER.GOAL.z) <= near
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
--of the squad: the middle of the base and the active squads of ours on the ground; the base if none presses. In GOAL; false without a base nor a squad
function MilitaryTM:choosePatrol(SQUAD, GOAL)
	local BEST = self.PATROL_BEST
	BEST.x, BEST.z, BEST.pressure = nil, nil, -1
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if baseX then
		self:patrolCandidate(SQUAD, baseX, baseZ)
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
	GOAL.blobId, GOAL.blobKind, GOAL.cell, GOAL.POINT = 0, "", 0, false
	GOAL.threat, GOAL.need, GOAL.road = 0, 0, 0
	GOAL.raidKind, GOAL.raidId, GOAL.builder = "", 0, 0
end

-- the way

--the order of the squad: GUARD the first unit of its bombers (escort); else from its point PATROL to PATROL_SPAN
--toward the middle of the map. The squad never times out (it arrives at once), and its orders have no timeout: the
--outbox takes only a game frame. One order for each plane: '2-1' takes one unit
function MilitaryTM:airGo(SQUAD)
	local GOAL, STATE = SQUAD.GOAL, SQUAD.STATE.airpatrol
	SQUAD.phase, SQUAD.arrived = "air", true
	if SQUAD.dirty then
		self.squadstm:rebuild(SQUAD)
	end
	self.squadstm:CountOrder(SQUAD)
	SQUAD.serial, SQUAD.timeout = SQUAD.serial + 1, HUGE
	if GOAL.airEscort > 0 then
		STATE.guarded = self:escortLeader(GOAL.airEscort)
		if STATE.guarded > 0 then
			self.squadstm:OnUnit(SQUAD.IDS, CMD.GUARD, STATE.guarded)
		end
		return
	end
	local grid = self.ai.gridgm
	local midX, midZ = grid.gridSideX * grid.gridSize / 2, grid.gridSideZ * grid.gridSize / 2
	local dx, dz = midX - GOAL.x, midZ - GOAL.z
	local length = mathSqrt(dx * dx + dz * dz)
	local toX, toZ = GOAL.x, GOAL.z
	if length > 1 then
		local span = math.min(PATROL_SPAN * grid.gridSize, length)
		toX, toZ = GOAL.x + dx / length * span, GOAL.z + dz / length * span
	end
	local CMDS, PARAMS, OPTS = self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS
	local FROM, TO = PARAMS[1] or {}, PARAMS[2] or {}
	FROM[1], FROM[2], FROM[3] = GOAL.x, self.squadstm:Ground(GOAL.x, GOAL.z), GOAL.z
	TO[1], TO[2], TO[3] = toX, self.squadstm:Ground(toX, toZ), toZ
	CMDS[1], PARAMS[1], OPTS[1] = CMD.MOVE, FROM, 0
	CMDS[2], PARAMS[2], OPTS[2] = CMD.PATROL, TO, CMD.OPT_SHIFT
	for k = #CMDS, 3, -1 do
		CMDS[k], OPTS[k] = nil, nil
	end
	self.squadstm:QueueToMembers(SQUAD, CMDS, PARAMS, OPTS, nil)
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
			local distance = Toolbox.DistanceSquared(GOAL.x, GOAL.z, PLANE.x, PLANE.z)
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
		self.squadstm:rebuild(SQUAD)
	end
	self.squadstm:CountOrder(SQUAD)
	SQUAD.serial = SQUAD.serial + 1
	self.squadstm:OnUnit(SQUAD.IDS, CMD.ATTACK, best.id, frame + INTERCEPT_FRAMES)
	return true
end

--how the intercept is over: killed, gone (out of sight), antiair (its target under it), timeout; nil if not
function MilitaryTM:interceptOver(SQUAD, frame)
	local STATE = SQUAD.STATE.airpatrol
	local target, enemyam = STATE.target, self.ai.enemyam ---@type integer, table
	if not enemyam:Alive(target) then
		return "killed"
	end
	local ENEMY = enemyam.ENEMIES[target] ---@type table?
	if not ENEMY or ENEMY.set ~= "los" then
		return "gone"
	end
	local x, z = enemyam:Where(target)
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
			if self.squadstm:mayOrder(SQUAD) then
				self:intercept(SQUAD, frame)
			else
				SQUAD.STATE.airpatrol.look = -AIR_LOOK_FRAMES
			end
		end
	end
end
