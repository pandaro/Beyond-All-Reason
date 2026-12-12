shard_include("toolbox")
shard_include("debug_gm")
shard_include("strategy_reactions")
shard_include("schedule")
shard_include("squads_tm")

--what the units that fight do, simply and cheaply: no micro, no paths of its own, one order for a whole squad.
--MilitaryTM decides and SquadsTM (squads_tm.lua) does: the squads as things, their units, their orders and the way to
--the goal are of SquadsTM, which MilitaryTM asks in its turn. The
--units of a movement network (mtype) gather in a squad at the rally point of the lab (forming); the squad picks a
--mission of TacticTM (the family military: attack, defense) at every unit that comes and at every turn, and takes it
--when its force is at least what the mission needs; the units beyond SPLIT times the need stay forming
--(military_squads.lua). Then it is active: it keeps its goal until the mission is over, the threat makes it retreat, it
--does not arrive in time (the timeout of its orders), or the base needs it urgently; the units that come later make a
--new squad. In contact, or at the goal of an attack, it is engaged (military_engage.lua): the fight is estimated at its
--turns, and it stays or retreats; on the way it retreats if the estimate at its target is too low. A squad gets at most
--one order a turn: what an event cannot order waits for the turn. A retreating squad goes to its retreat point (military_engage.lua), and from there picks again or joins the squad that
--forms at the rally point. The support (radar,
--jammer, shield, targeting, antiair) makes no squad: it guards a unit of an active squad (squads_supports.lua). A
--wounded unit goes to be repaired only with its squad (a retreat, a garrison at its anchor) and forms again once
--repaired (military_repair.lua). The missions are in
--their own files (military_attack.lua, military_defense.lua, military_scout.lua), the ways to go in squads_move.lua.
--The scouts go each alone to the cell of the best value (military_scout.lua). Two paces (SCHEDULE of ai.lua): Plan, the
--army and the squads not in contact; React, more often, the squads engaged or with an enemy in contact (inContact)
MilitaryTM = class(Module)

--TEMPORARY: the numbers of the squads. Force and threat are in metal, as ThreatAM counts
local REACHED = 350 --@tune 175 700 elmos from its goal (or from the rally point, in a retreat) where a squad has arrived
--frames between two summaries [SGO military] (DebugGM.LINES.militaryStats, with a line at the end of every trip of a
--squad: its mission, units, force, arrived, frames per 1000 elmos, losses on the way, how it ended) and of the lines
--mission and military of the black box (DebugGM.BLACKBOX), the same
local STATS_FRAMES = 1800
local DRAW_FRAMES = 30 --frames between two drawings, while they are on
MilitaryTM.REACHED = REACHED
--how a trip ends: its mission is over, the squad retreats, it does not arrive in time, the base needs it, it is dead,
--its last units went to be repaired, it joined the squad of its attack (military_squads.lua), it gathered with its back
--to the wall (military_engage.lua)
local ENDS = { "over", "retreat", "timeout", "urgent", "dead", "repair", "joined", "left", "gather" }
--the counts of the squads, for the summary and the black box: units lost, cells scouted, units wounded, back repaired
--and back unrepaired, wounded dead on the way, squads split, supports and antiair with an attack attached, chases of a
--garrison, squads joined to an attack and garrisons that went with one, roads that avoid a bad contact and waits
local COUNTS = {
	"lost",
	"scouted",
	"wounded",
	"repaired",
	"unrepaired",
	"woundedDead",
	"split",
	"chases",
	"joined",
	"garrisoned",
	"avoided",
	"waited",
	"interposed",
	"hunts",
	"raids",
	"stood", --squads that stayed in a fight under EXIT: the enemy is faster (military_engage.lua)
	"intercepts", --of the patrols of fighters (military_air.lua)
	"bombs", --missions of the bombers, and their targets killed (military_bomb.lua)
	"bombed",
	"gathered", --squads that joined a squad of the defense with their back to the wall (military_engage.lua)
	"formFights", --squads that form that FIGHT to an enemy in contact
	"kites", --turns of a squad that fights at a distance, and the ones that took it back (military_engage.lua)
	"kiteBacks",
}
MilitaryTM.COUNTS = COUNTS
--how an engagement ends: no contact, a retreat, all dead, or its mission ended otherwise; where a retreat goes
local ENGAGE_ENDS = { "quiet", "retreat", "dead", "over", "timeout", "urgent", "repair", "joined", "left", "gather" }
local RETREAT_KINDS = { "turret", "anchor", "squad", "road", "rally", "cover" } --cover: it gathers (military_engage.lua)
--the trace of the failures (SGO 3, task 4): kind -> unit ID of a target -> what failed there. raid: a target left
--(military_raid.lua); aggress: a prey that a scout gave up (military_scout.lua); bomb: a target whose bombers retreated,
--died or did not arrive (military_bomb.lua); hunt: a prey whose hunt timed out or lost its hunters (military_hunt.lua)
local TRACE_KINDS = { "raid", "aggress", "bomb", "hunt" }
--a failure holds against a squad with less than FORCE_AGAIN times the force that failed (the user: unless something
--changes: the force, or what is known of the target)
local FORCE_AGAIN = 2 --@tune 1.5 3
--the outcomes of a mission that are failures (SquadsTM:Outcome): they go to the trace of their mission, if it has one
MilitaryTM.FAILURES = { retreat = true, destroyed = true, expired = true, refused = true } ---@type table<string, boolean>
local STATES = { "forming", "active", "retreating", "engaged" } --engaged: active, and engaged (military_engage.lua)
MilitaryTM.MISSIONS = {} ---@type table<string, table> name -> the mission of its file
--the core does not name the missions: it asks their fields and calls their hooks. Fields: defends (it holds a point or
--an anchor: the core pulls its garrisons, gathers with them, hunts from them), pullsGarrisons (taken, it takes the
--garrisons near its road: military_squads.lua), aaWhenHit (an antiair goes with it only once planes hit it: squads_supports.lua), unfollowed
--(no support goes with it), goesOn (a retreat does not join it), alone (its units make no squad: AddUnit, RemoveUnit).
--Hooks of the team, in the order of the names of the missions: Init(tm), RoundStart(tm, frame) and RoundEnd(tm, frame)
--(the turn, before and after the squads), Seen(tm, UNIT, x, z, frame) (an enemy came into sight), Killed(tm, UNIT, x,
--z) (an enemy died, black box only). The hooks of a squad (Accepts, Fits, Need, Choose, Over, Units, Go, Join, Turn,
--Started, Ended, NewState, NewLog) are in the files of the missions
MilitaryTM.NO_MISSION = {} ---@type table the fields of no mission: all nil

--its mission defends (a point or an anchor)
function MilitaryTM.Defends(SQUAD)
	return (SQUAD.MISSION or MilitaryTM.NO_MISSION).defends == true
end

--the missions in the order of their names: the core calls their hooks in this order
function MilitaryTM.MissionList()
	local NAMES, LIST = {}, {} ---@type string[], table[]
	for name in pairs(MilitaryTM.MISSIONS) do
		NAMES[#NAMES + 1] = name
	end
	table.sort(NAMES)
	for n, name in ipairs(NAMES) do
		LIST[n] = MilitaryTM.MISSIONS[name]
	end
	return LIST
end
--the categories of ArmyGM of the planes and their kind of the air (military_air.lua)
---@type table<string, string>
local AIR_KINDS = { fighter = "fighter", bomber = "bomber", gunship = "gunship" }

--the kind of a plane: fighter, bomber (that hits the ground: a bomber with no damage there is none), gunship; nil else
function MilitaryTM.AirKind(UNIT)
	if UNIT.mtype ~= "air" then
		return nil
	end
	local kind = AIR_KINDS[UNIT.category]
	if kind == "bomber" and (UNIT.DPS and UNIT.DPS.G or 0) <= 0 then
		return nil
	end
	return kind
end

--the Fits of the missions of the ground (attack, defense): not a fighter nor a bomber, which have missions of their own
--(military_air.lua, military_bomb.lua)
function MilitaryTM.NotAirMission(behaviour)
	local kind = MilitaryTM.AirKind(behaviour.UNIT)
	return kind ~= "fighter" and kind ~= "bomber"
end

local spGetGameFrame = Spring.GetGameFrame
local mathFloor = math.floor
local mathMin = math.min
local mathSqrt = math.sqrt
local HUGE = math.huge

--the kind of the squad among its members that accept(behaviour) says yes to: their name with the most metal (of two as
--much, the first name); false if none. Kept in STATE (kind, kindFrame, kindCount, kindForce) while the squad has the
--same units and force at the frame
function MilitaryTM.SquadKind(SQUAD, STATE, accept)
	local MEMBERS, frame = SQUAD.MEMBERS, spGetGameFrame()
	if STATE.kindFrame == frame and STATE.kindCount == #MEMBERS and STATE.kindForce == SQUAD.force then
		return STATE.kind
	end
	local best, most = false, 0 ---@type string|false, number
	for n = 1, #MEMBERS do
		local name = MEMBERS[n].UNIT.name
		if accept(MEMBERS[n]) and name ~= best then
			local metal = 0 ---@type number
			for k = 1, #MEMBERS do
				if MEMBERS[k].UNIT.name == name and accept(MEMBERS[k]) then
					metal = metal + MEMBERS[k].UNIT.metalCost
				end
			end
			if metal > most or metal == most and best and name < best then
				best, most = name, metal
			end
		end
	end
	STATE.kind, STATE.kindFrame, STATE.kindCount, STATE.kindForce = best, frame, #MEMBERS, SQUAD.force
	return best
end

function MilitaryTM:Name()
	return "MilitaryTM"
end

function MilitaryTM:internalName()
	return "militarytm"
end

function MilitaryTM:Scope()
	return "team"
end

function MilitaryTM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("MilitaryTM START")
	self.teamId = self.ai.id ---@type integer
	local squadstm = self.ai.squadstm ---@type table the executor: the squads, their units, their orders
	self.squadstm = squadstm
	--of SquadsTM, read here (it writes them): all the squads, the one that forms by network, the rally points, the
	--units by network, the supports
	self.SQUADS = squadstm.SQUADS ---@type table[] all the squads, in a row
	self.FORMING = squadstm.FORMING ---@type table<string, table?> mtype -> the squad that forms at its rally point
	self.RALLY = squadstm.RALLY ---@type table<string, table?> mtype -> x, z of its rally point
	self.UNITS_OF = squadstm.UNITS_OF ---@type table<string, integer> mtype -> its units in the squads
	self.SUPPORTS = squadstm.SUPPORTS ---@type table[] the MilitaryB of the support units, in a row
	self.FORCE_OF = {} ---@type table<string, number> mtype -> the metal of its squads, for Force
	self.SCOUTS = {} ---@type table[] the MilitaryB of the scouts
	self.CLAIMED = {} ---@type table<integer, integer> cell -> the scout that goes there
	self.PATH = {} ---@type number[] what PathGM:Path gives
	self.ROUTE = {} ---@type number[] the points of a road, x and z in a row (military_route.lua)
	self.AVOID_COSTS = nil ---@type table? the costs of a road that avoids, a dense layer of GridGM (military_route.lua)
	self.AVOID_CELLS = {} ---@type integer[] the cells near a blob to avoid
	---@type number[], table[], string[] the blobs as good as the best one, how far they are, and their kinds
	self.TIED, self.TIED_BLOBS, self.TIED_KINDS = {}, {}, {}
	self.TIED_NEEDS = {} ---@type number[] the force that they need (military_attack.lua)
	---@type number[], table[] what a squad that joins lacks, and the squad to join (false if none)
	self.TIED_LACKS, self.TIED_LEADS = {}, {}
	---@type integer[], number[], number[] the closest of the tied in a straight line: their place in TIED, x, z
	self.CHOICE, self.CHOICE_X, self.CHOICE_Z = {}, {}, {}
	---@type table[], number[] the blobs of BestRatio, and the ratio of their need at the target alone
	self.ORDER_BLOBS, self.ORDER_LOW = {}, {}
	self.LEAD, self.joinWhole = false, false ---@type table|false, boolean the join of the last chooseAttack
	self.limitFrame, self.targetLimit = -1, 1 ---@type integer, integer TargetLimit, for the frame
	--the goal that a mission chooses for a squad before the squad takes it
	self.NEXT = {
		x = 0,
		z = 0,
		blobId = 0,
		blobKind = "",
		cell = 0,
		POINT = false,
		hold = false,
		anchor = "",
		threat = 0,
		need = 0,
		road = 0,
		raidKind = "", --of a raid (military_raid.lua): the kind of its target, its unit, the key of its order, a builder
		raidId = 0,
		raidOrder = "",
		builder = 0,
		airEscort = 0, --of the planes (military_air.lua, military_bomb.lua): the squad of bombers that it escorts,
		airPressure = 0, --the pressure of the air of the enemy at its patrol point, its target of the bombs
		bombId = 0,
		bombName = "",
		bombValue = 0,
	}
	self.WOUNDED = {} ---@type table[] the MilitaryB of the units being repaired, in a row
	self.ANCHORS = {} ---@type table[] of the defense at this frame: x, z, threat, kind ("base", "held"); reused
	self.anchorCount, self.anchorsFrame = 0, -1 ---@type integer, integer
	self.defendFrame, self.defendThreat = -1, 0 ---@type integer, number DefendThreat, for the frame
	self.outmatched = false ---@type boolean the last chooseDefence found a point that the squad does not hold
	self:initAnchors()
	self:initInterpose()
	self:initHunts()
	self.MISSION_LIST = MilitaryTM.MissionList() ---@type table[]
	for _, MISSION in ipairs(self.MISSION_LIST) do
		if MISSION.Init then
			MISSION.Init(self)
		end
	end
	self.AIR_SEEN, self.airSeenFrame, self.airSeenCount = {}, -1, 0 ---@type table[], integer, integer military_air.lua
	self.PATROL_BEST = { x = nil, z = nil, pressure = -1 } ---@type table the patrol point found so far, reused
	self.aaWant, self.aaDemand, self.aaWantFrame = 0, 0, -HUGE ---@type number, number, number military_air.lua
	--of AirGo (military_air.lua): its value, at its last line, when, the antiair of the enemy in metal
	self.airStopGo, self.airStopLine = 1, 1 ---@type number, number
	self.airStopFrame, self.airAntiair = -HUGE, 0 ---@type number, number
	--the mobile antiair of the enemy seen: unit ID -> the frame it was last seen, its metal
	self.INTERPOSE_ENDS = {} ---@type table<string, integer> how the interpositions ended
	---@type number?, number?, integer the base centre of the last look and its zone (ZonesGM:BaseZone)
	self.baseX, self.baseZ, self.baseZone = nil, nil, 0
	---@type integer[], table[], integer[] a queue of commands that a mission makes: commands, params, options
	self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS = {}, {}, {}
	self.nextStats = STATS_FRAMES ---@type integer
	---@type table<string, table<integer, table?>> the trace of the failures: kind -> target -> till, force, known, lost, WHO
	self.FAILED = {}
	for _, kind in ipairs(TRACE_KINDS) do
		self.FAILED[kind] = {}
	end
	self.nextForget = STATS_FRAMES ---@type integer the next sweep of the trace
	self.OUTCOMES = {} ---@type table<string, integer> how the missions came out (SquadsTM:Outcome)
	--the metal that the best mission lacked in the last pick (assign: the first one whose need the force did not reach)
	self.lacking = 0 ---@type number
	---@type table<string, integer> where the retreats went
	self.RETREATS = { turret = 0, anchor = 0, squad = 0, road = 0, rally = 0, cover = 0 }
	---@type table the retreat point found so far (military_engage.lua): x, z, kind, JOIN, distance squared; reused
	self.RETREAT_BEST = { x = nil, z = nil, kind = "", JOIN = nil, distance = 0 }
	self.ENGAGED = { started = 0 } ---@type table<string, integer> the engagements started, and how they ended
	self.FIGHT = nil ---@type table? the last estimate (military_engage.lua)
	self.counts = {} ---@type table<string, number> of COUNTS
	for _, name in ipairs(COUNTS) do
		self.counts[name] = 0
	end
	self.ENDED = {} ---@type table<string, integer> how a trip ends -> how many
	for _, how in ipairs(ENDS) do
		self.ENDED[how] = 0
	end
	---@type table<string, integer>, table<string, integer> mission (or hold) -> its trips, the ones that arrived
	self.TRIPS, self.ARRIVED = {}, {}
	self.STATE_COUNT = {} ---@type table<string, integer> for the summary
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.nextDraw = 0 ---@type integer
	self.DRAW_FROM, self.DRAW_TO = { x = 0, z = 0 }, { x = 0, z = 0 } ---@type table, table
	self:EchoDebug("MilitaryTM STOP")
end

-- the squads

-- the units: MilitaryB tells when one is there, when it is idle and when it dies

function MilitaryTM:Add(behaviour) --a unit that fights is there (a lab made it)
	for _, MISSION in ipairs(self.MISSION_LIST) do
		if MISSION.alone and MISSION.Accepts(behaviour) then --it goes alone (the scouts)
			MISSION.AddUnit(self, behaviour)
			return
		end
	end
	local UNIT = behaviour.UNIT
	local mtype = UNIT.mtype
	local x, z = behaviour:Position()
	if x and ((self.UNITS_OF[mtype] or 0) == 0 or not self.RALLY[mtype]) then --the first of its network: in front of
		self.squadstm:Door(mtype, x, z) --the door of its lab
		local SQUAD = self.FORMING[mtype]
		if SQUAD and not SQUAD.formAnchor then
			SQUAD.rallyX, SQUAD.rallyZ = self:coveredRally(SQUAD, x, z)
		end
	end
	if MilitaryTM.IsSupport(UNIT) then
		self.squadstm:addSupport(behaviour)
		return
	end
	self:toSquad(behaviour, true)
end

--the unit joins the squad that forms in its network, and goes to its rally point if it is far; the squad picks a
--mission if pick
function MilitaryTM:toSquad(behaviour, pick)
	local SQUAD = self.squadstm:enlist(behaviour)
	local x, z = behaviour:Position()
	if not x then
		return
	end
	if Toolbox.DistanceSquared(x, z, SQUAD.rallyX, SQUAD.rallyZ) > REACHED * REACHED then --from another lab
		behaviour:Order(
			CMD.MOVE,
			SQUAD.rallyX,
			SQUAD.rallyZ,
			self.squadstm:unitTimeout(behaviour, x, z, SQUAD.rallyX, SQUAD.rallyZ)
		)
	end
	if pick and self.squadstm:mayOrder(SQUAD) then
		self:pick(SQUAD)
	end
end

function MilitaryTM:Remove(behaviour) --a unit that fights is dead
	self.counts.lost = self.counts.lost + 1
	if DebugGM.BLACKBOX then
		self:fallen(behaviour)
		self:memberLost(behaviour)
	end
	for _, MISSION in ipairs(self.MISSION_LIST) do
		if MISSION.alone and MISSION.Accepts(behaviour) then
			MISSION.RemoveUnit(self, behaviour)
			return
		end
	end
	if behaviour.wounded then
		self:woundedDead(behaviour)
		self:unwound(behaviour)
	end
	if behaviour.support then
		self.squadstm:removeSupport(behaviour)
		return
	end
	if behaviour.hunt then
		self:hunterDead(behaviour)
	end
	local SQUAD = behaviour.squad
	if SQUAD and SQUAD.LOG.TRIP.on then
		SQUAD.LOG.TRIP.lost = SQUAD.LOG.TRIP.lost + 1
	end
	self.squadstm:leave(behaviour, "dead")
end

--the line fallen of the black box: the unit, its metal, where it was (SquadPlace of its squad, or scout, support,
--wounded), the units of its squad, its mission (hold for a garrison), engaged or not, how far from the base centre;
--retreating, where to (back) and since how many frames (since, -1 if not retreating), and its squad
function MilitaryTM:fallen(behaviour)
	local SQUAD, place = behaviour.squad, "none"
	if behaviour.isScout then
		place = "scout"
	elseif behaviour.hunt then
		place = "hunt"
	elseif behaviour.wounded then
		place = "wounded"
	elseif behaviour.support then
		place = "support"
	elseif SQUAD then
		place = self:SquadPlace(SQUAD)
	end
	local x, z = behaviour:Position()
	local mission = SQUAD and SQUAD.MISSION and (SQUAD.GOAL.hold and "hold" or SQUAD.MISSION.name) or "-"
	local back = SQUAD and SQUAD.state == "retreating"
	local text = string.format(
		"def=%s metal=%d place=%s units=%d mission=%s engaged=%d base=%d back=%s since=%d squad=%d",
		behaviour.UNIT.name or "?",
		behaviour.UNIT.metalCost,
		place,
		SQUAD and #SQUAD.MEMBERS or 0,
		mission,
		SQUAD and SQUAD.engaged and 1 or 0,
		x and mathFloor(self:BaseDistance(x, z)) or -1,
		back and SQUAD.backKind or "-",
		back and spGetGameFrame() - SQUAD.backFrame or -1,
		SQUAD and SQUAD.id or 0
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "fallen", text)
end

--a unit of a squad has nothing more to do: the squad has reached its step (squads_move.lua), its goal, the place of
--its chase, or the rally point of its retreat when STEP_SHARE of its units are idle there. A wounded unit is at the
--place of its repair. What needs an order waits for the turn if the squad had one in this turn
function MilitaryTM:Idle(behaviour)
	if behaviour.wounded then
		self:repairIdle(behaviour)
		return
	end
	local SQUAD = behaviour.squad
	if not SQUAD then
		return
	end
	behaviour.idleSerial = SQUAD.serial
	if SQUAD.chase then
		if self.squadstm:mayOrder(SQUAD) and self.squadstm:IdleAt(SQUAD, SQUAD.chaseX, SQUAD.chaseZ) then
			self:endChase(SQUAD)
		end
	elseif SQUAD.state == "retreating" then
		if self.squadstm:IdleAt(SQUAD, SQUAD.backX, SQUAD.backZ) then
			self:backThere(SQUAD)
		end
	elseif SQUAD.state == "active" and not SQUAD.arrived and not MilitaryMove.Idle(self.squadstm, SQUAD, behaviour) then
		if self.squadstm:IdleAt(SQUAD, SQUAD.GOAL.x, SQUAD.GOAL.z) then
			self:arrive(SQUAD, spGetGameFrame())
		end
	end
end

--at the goal: the trip is measured; an attack is engaged there (its end, if its mission ends at the arrival, is for
--the turn: no order here)
function MilitaryTM:arrive(SQUAD, frame)
	SQUAD.arrived = true
	local TRIP = SQUAD.LOG.TRIP
	if TRIP.on and TRIP.arrived < 0 then
		TRIP.arrived = frame - TRIP.frame
	end
	if SQUAD.joining and self:JoinNow(SQUAD) then
		return
	end
	if SQUAD.MISSION.engagesOnArrival then
		self:engage(SQUAD, frame, "arrive")
	end
end

-- what TacticTM asks

--the metal of the squad; without one, the metal of the network of movement with the most (all its squads)
function MilitaryTM:Force(SQUAD)
	if SQUAD then
		return SQUAD.force
	end
	local FORCE_OF = self.FORCE_OF
	for mtype in pairs(FORCE_OF) do
		FORCE_OF[mtype] = 0
	end
	local most = 0 ---@type number
	for _, OTHER in ipairs(self.SQUADS) do
		local force = (FORCE_OF[OTHER.mtype] or 0) + OTHER.force
		FORCE_OF[OTHER.mtype] = force
		most = math.max(most, force)
	end
	return most
end

--the squad takes the intent of TacticTM (its mode: a mission) if the mission finds a goal for it and its force is
--enough: true if so
--of the units of the squad that fit a mission (Fits: of a raid, the raiders of its kind): their metal, the metal of the cheapest, how many, their speed (of the
--slowest, elmos a second) and their damage a second on the ground
function MilitaryTM:fitForce(SQUAD, Fits)
	local force, cheapest, count, speed, dps = 0, HUGE, 0, HUGE, 0 ---@type number, number, integer, number, number
	for _, behaviour in ipairs(SQUAD.MEMBERS) do
		if Fits(behaviour, SQUAD) then
			local UNIT = behaviour.UNIT
			force, cheapest, count = force + UNIT.metalCost, mathMin(cheapest, UNIT.metalCost), count + 1
			speed, dps = mathMin(speed, UNIT.speed or 0), dps + (UNIT.DPS and UNIT.DPS.G or 0)
		end
	end
	return force, cheapest, count, speed < HUGE and speed or 0, dps
end

function MilitaryTM:fitCount(SQUAD, Fits)
	local _, _, count = self:fitForce(SQUAD, Fits)
	return count
end

function MilitaryTM:Accept(INTENT, SQUAD)
	local MISSION = MilitaryTM.MISSIONS[INTENT.mode]
	if not MISSION or not MISSION.Accepts(SQUAD.MEMBERS[1]) then
		return false
	elseif MISSION.Fits and self:fitCount(SQUAD, MISSION.Fits) == 0 then
		return false
	end
	return self:assign(SQUAD, MISSION, false)
end

--the squad takes the mission, from where its first unit is, if the mission finds a goal and the force is enough (or
--urgent): a defense joins the squad of its network that defends there already, if that one has less than SPLIT times
--the need. A squad that has the same goal keeps it, with no order. Not urgent, its units beyond SPLIT times the need
--stay forming (split)
function MilitaryTM:assign(SQUAD, MISSION, urgent)
	local behaviour = SQUAD.MEMBERS[1]
	local x, z = nil, nil ---@type number?, number?
	if behaviour then
		x, z = behaviour:Position()
	end
	if not x or SQUAD.state == "retreating" then
		return false
	end
	local NEXT = self.NEXT
	self.LEAD, self.joinWhole = false, false
	if not MISSION.Choose(self, SQUAD, x, z, NEXT) then
		return false
	end
	local need = MISSION.Need(self, SQUAD, NEXT)
	local near, GOAL = REACHED * REACHED, SQUAD.GOAL
	local same = SQUAD.MISSION == MISSION and NEXT.hold == GOAL.hold and NEXT.POINT == GOAL.POINT
	if same and NEXT.blobId == GOAL.blobId and Toolbox.DistanceSquared(NEXT.x, NEXT.z, GOAL.x, GOAL.z) <= near then
		return true
	end
	local wasForming = self.FORMING[SQUAD.mtype] == SQUAD
	if MISSION.joins then
		for _, OTHER in ipairs(self.SQUADS) do
			local there = OTHER ~= SQUAD and OTHER.mtype == SQUAD.mtype and OTHER.MISSION == MISSION
			if there and Toolbox.DistanceSquared(NEXT.x, NEXT.z, OTHER.GOAL.x, OTHER.GOAL.z) <= near then
				if not urgent and (SQUAD.force + OTHER.force < need or self:Full(OTHER.force, need)) then
					if self.lacking <= 0 and SQUAD.force + OTHER.force < need then
						self.lacking = need - SQUAD.force - OTHER.force
					end
					return false
				end
				local REST = not urgent and self:split(SQUAD, need, OTHER.force) or nil
				self.squadstm:merge(SQUAD, OTHER)
				self.squadstm:placeRest(REST, wasForming)
				return true
			end
		end
	end
	local force = MISSION.Fits and self:fitForce(SQUAD, MISSION.Fits) or SQUAD.force
	if not urgent and force < need then
		if self.lacking <= 0 then
			self.lacking = need - force
		end
		return false
	end
	local LEAD, whole = self.LEAD, self.joinWhole
	local UNFIT = MISSION.Fits and self.squadstm:splitUnfit(SQUAD, MISSION.Fits) or nil
	local most = MISSION.Units and MISSION.Units(self, SQUAD, NEXT)
	local REST = not urgent and not whole and self:split(SQUAD, need, 0) or nil
	if most and #SQUAD.MEMBERS > most then
		REST = self.squadstm:keepUnits(SQUAD, most, REST)
	end
	local frame = spGetGameFrame()
	if SQUAD.MISSION then
		self:endMission(SQUAD, "over", frame)
	end
	SQUAD.chase = false
	for key, value in pairs(NEXT) do
		GOAL[key] = value
	end
	if GOAL.road <= 0 then
		GOAL.road = self.ai.pathgm:RoadLength(SQUAD.mtype, self.ai.allyId, x, z, GOAL.x, GOAL.z)
	end
	if wasForming then
		self.squadstm:formed(SQUAD)
	end
	SQUAD.state, SQUAD.MISSION, SQUAD.arrived, SQUAD.formFight = "active", MISSION, false, false
	SQUAD.avoidFrame, SQUAD.avoiding, SQUAD.waiting = frame, false, false
	self.squadstm:centre(SQUAD)
	MilitaryMove.Go(self.squadstm, SQUAD, x, z)
	if SQUAD.gone then --its Go merged it into another squad (a patrol of the air): only what it left out stays to place
		self.squadstm:placeRest(UNFIT, wasForming)
		self.squadstm:placeRest(REST, wasForming)
		return true
	end
	self:startTrip(SQUAD, frame)
	if MISSION.Started then
		MISSION.Started(self, SQUAD, frame)
	end
	SQUAD.joining = LEAD
	self.squadstm:placeRest(UNFIT, wasForming)
	self.squadstm:placeRest(REST, wasForming)
	if MISSION.pullsGarrisons then
		self:pullGarrisons(SQUAD)
	end
	return true
end

-- the trace of the failures (TRACE_KINDS)

--a failure of kind on the target id at frame, that holds for frames: force (of the squad that failed; nil or 0: against
--any force), known (what was known of the target: another value lets a squad try again; nil: not looked at), lost (the
--metal it cost), who (the id of the squad that failed: only that one is kept off; nil: all). A failure on a target
--that still holds adds to it: the latest frame, the most force, the metal lost, the squads
function MilitaryTM:Fail(kind, id, frame, frames, force, known, lost, who)
	local TRACE = self.FAILED[kind]
	local RECORD = TRACE[id]
	if not RECORD or frame >= RECORD.till then
		RECORD = RECORD or { WHO = {} }
		RECORD.force, RECORD.lost, RECORD.known = 0, 0, nil
		for squad in pairs(RECORD.WHO) do
			RECORD.WHO[squad] = nil
		end
		TRACE[id] = RECORD
	end
	RECORD.till = frame + frames
	RECORD.force, RECORD.known = math.max(RECORD.force, force or 0), known
	RECORD.lost = RECORD.lost + (lost or 0)
	if who then
		RECORD.WHO[who] = true
	end
end

--a failure of kind on the target id holds at frame against a squad of this force (nil: any) that knows known of the
--target (nil: not looked at) and whose id is who (nil: any squad). One past its frame is removed: the trace does not grow
function MilitaryTM:Failed(kind, id, frame, force, known, who)
	local TRACE = self.FAILED[kind]
	local RECORD = TRACE[id]
	if not RECORD then
		return false
	elseif frame >= RECORD.till then
		TRACE[id] = nil
		return false
	end
	local stronger = force ~= nil and RECORD.force > 0 and force >= FORCE_AGAIN * RECORD.force
	local changed = known ~= nil and RECORD.known ~= nil and known ~= RECORD.known
	return not stronger and not changed and (who == nil or RECORD.WHO[who] == true)
end

--the metal that the failures on the target id cost, while they hold (0 if none)
---@return number
function MilitaryTM:FailedCost(kind, id, frame)
	local RECORD = self.FAILED[kind][id]
	if RECORD and frame < RECORD.till then
		return RECORD.lost
	end
	return 0
end

function MilitaryTM:forgetFailed(kind, frame) --every failure of kind past its frame is removed
	local TRACE = self.FAILED[kind]
	for id, RECORD in pairs(TRACE) do
		if frame >= RECORD.till then
			TRACE[id] = nil
		end
	end
end

-- the events

--an enemy that comes into the sight of the ally team (not an object): a contact of the squads near it
--(military_engage.lua), and of every mission (MISSION.Seen)
function MilitaryTM:UnitEnteredLos(unitID, unitTeam, allyTeam, unitDefID)
	local enemyam = self.ai.enemyam ---@type table?
	if allyTeam ~= self.ai.allyId or not (enemyam and enemyam.ENEMY_TEAMS[unitTeam]) then
		return
	end
	local UNIT = self.ai.armygm.DEFS[unitDefID] ---@type table?
	if not UNIT or UNIT.category == "object" then
		return
	end
	local x, z = enemyam:Where(unitID)
	if not x then
		return
	end
	local frame = spGetGameFrame()
	self:seenNear(x, z, frame)
	local MISSIONS = self.MISSION_LIST
	for n = 1, #MISSIONS do
		local Seen = MISSIONS[n].Seen
		if Seen then
			Seen(self, UNIT, x, z, frame)
		end
	end
end

--a unit dies, of any team (for the black box only): an enemy is killed for the missions (MISSION.Killed), and for the
--engagements near it (military_engage.lua). What it was, from the unit of the framework
function MilitaryTM:UnitDead(unit)
	if not DebugGM.BLACKBOX then
		return
	end
	local TYPE, team = unit:Type(), unit:Team()
	local UNIT = TYPE and self.ai.armygm.DEFS[TYPE:ID()] ---@type table?
	if not UNIT or not team or UNIT.category == "object" or unit:IsBeingBuilt() then
		return
	end
	local x, _, z = unit:GetRawPos()
	if not x then
		return
	end
	local ours, enemy = unit:AllyTeam() == self.ai.allyId, self.ai.enemyam.ENEMY_TEAMS[team] ~= nil
	if enemy then
		for _, MISSION in ipairs(self.MISSION_LIST) do
			if MISSION.Killed then
				MISSION.Killed(self, UNIT, x, z)
			end
		end
	end
	self:engageDeath(UNIT, x, z, ours, enemy)
end

-- the turn: Plan (the army and the squads out of contact) and React (the squads in contact), each with its period in
-- the calendar (ai.lua); Update is both in one turn, every squad once

function MilitaryTM:Update()
	self:turn("all")
end

function MilitaryTM:Plan() --missions, targets, formation, roads, anchors, hunts, scouts: all but the squads in contact
	self:turn("plan")
end

function MilitaryTM:React() --only the squads in contact (inContact): engaged, retreat, gathering, kiting
	self:turn("react")
end

--which: "all", "plan" or "react". A squad is turned by the one of its contact; the rest of the army by plan
function MilitaryTM:turn(which)
	local frame = spGetGameFrame()
	self.squadstm:NewTurn()
	local plan = which ~= "react"
	if plan then
		self:planStart(frame)
	end
	local SQUADS = self.SQUADS
	for n = #SQUADS, 1, -1 do
		local SQUAD = SQUADS[n]
		if SQUAD and not SQUAD.gone and (which == "all" or (which == "react") == self:inContact(SQUAD, frame)) then
			self:turnSquad(SQUAD, frame)
		end
	end
	if plan then
		self:planEnd(frame)
	end
end

function MilitaryTM:planStart(frame) --before the squads: anchors, urgent defence, intruders, hunts, interposing
	self:Anchors()
	local MISSIONS = self.MISSION_LIST
	for n = 1, #MISSIONS do
		local RoundStart = MISSIONS[n].RoundStart
		if RoundStart then
			RoundStart(self, frame)
		end
	end
	self:readIntruders()
	self:Hunts(frame)
	self:Interpose(frame)
end

function MilitaryTM:planEnd(frame) --after the squads: the wounded, the supports, the scouts, drawings, traces, stats
	local MISSIONS = self.MISSION_LIST
	self:turnWounded(frame)
	self.squadstm:turnSupports()
	for n = 1, #MISSIONS do
		local RoundEnd = MISSIONS[n].RoundEnd
		if RoundEnd then
			RoundEnd(self, frame)
		end
	end
	if self.drawDebug and frame >= self.nextDraw then
		self.nextDraw = frame + DRAW_FRAMES
		self:DrawDebug()
	end
	if frame >= self.nextForget then --the failures past their frame, of every kind
		self.nextForget = frame + STATS_FRAMES
		for _, kind in ipairs(TRACE_KINDS) do
			self:forgetFailed(kind, frame)
		end
	end
	if (DebugGM.LINES.militaryStats or DebugGM.BLACKBOX) and frame >= self.nextStats then
		self.nextStats = self.nextStats + STATS_FRAMES
		if DebugGM.LINES.militaryStats then
			self:writeSummary(frame)
		end
		if DebugGM.BLACKBOX then
			DebugGM.BB(frame, self.teamId, "military", self:summaryText())
			DebugGM.BB(frame, self.teamId, "air", self:AirText())
		end
	end
	if DebugGM.BLACKBOX then
		self:AnchorLines(frame)
	end
end

--the squad picks a mission of TacticTM (lacking: the metal the best one lacked); a squad joined to another lets its
--intent go
function MilitaryTM:pick(SQUAD)
	self.lacking = 0
	self.ai.tactictm:Pick(SQUAD, "military", self, SQUAD)
	if SQUAD.gone then
		self.ai.tactictm:Release(SQUAD)
	end
end

--forming, attacked under EXIT, it gathers (turnForming, military_engage.lua), else it picks a mission (with none, it
--fights an enemy in contact: fightForming; one that formed away from the rally point goes there); active, it keeps
--its goal until its mission is over (or it has arrived and the mission ends there), it was engaged and the contact is
--over (quiet), the estimate makes it retreat (engaged, or on the way: military_engage.lua), or its last order is
--dropped before it arrives (a garrison at its anchor stays there: no new pick); a chase whose order is dropped, or that
--is there, goes back to the anchor, engaged or not; an attack follows its target that went beyond REACHED of the goal; what the events
--could not order on the way is done (squads_move.lua). Retreating, it is back when the order to its retreat point is
--dropped (or there: Idle). Nothing if the squad had an order in this turn already
function MilitaryTM:turnSquad(SQUAD, frame)
	if
		#SQUAD.MEMBERS == 0
		or not self.squadstm:centre(SQUAD)
		or not self.squadstm:mayOrder(SQUAD)
		or self:WoundedAtAnchor(SQUAD)
	then
		return
	end
	if SQUAD.state == "forming" then
		if self:turnForming(SQUAD, frame) then
			return
		end
		self:pick(SQUAD)
		local forming = not SQUAD.gone and SQUAD.state == "forming"
		if forming and self:waitOver(SQUAD, frame) then
			return
		end
		if forming and self.squadstm:mayOrder(SQUAD) and self:fightForming(SQUAD) then
			return
		end
		local away = forming and self.FORMING[SQUAD.mtype] ~= SQUAD
		if away and self.squadstm:mayOrder(SQUAD) then
			self:goBack(SQUAD)
		end
	elseif SQUAD.state == "retreating" then
		if frame >= SQUAD.timeout then
			self:backThere(SQUAD)
		end
	elseif SQUAD.MISSION.Over(self, SQUAD, SQUAD.GOAL, frame) or SQUAD.arrived and SQUAD.MISSION.endsOnArrival then
		self:endMission(SQUAD, "over", frame)
		self:afterMission(SQUAD)
	elseif SQUAD.MISSION.Turn and SQUAD.MISSION.Turn(self, SQUAD, frame) then
		return
	elseif SQUAD.joining and self:JoinNow(SQUAD) then
		return
	elseif SQUAD.chase and (frame >= SQUAD.timeout or self.squadstm:IdleAt(SQUAD, SQUAD.chaseX, SQUAD.chaseZ)) then
		self:endChase(SQUAD)
	elseif self:quiet(SQUAD, frame) then
		self:afterQuiet(SQUAD, frame)
	elseif SQUAD.engaged then
		if not self:turnEngaged(SQUAD, frame) and not self:follow(SQUAD) then
			MilitaryMove.Check(self.squadstm, SQUAD)
		end
	elseif self:engages(SQUAD) and self:turnOnTheWay(SQUAD, frame) then
		return
	elseif self:TurnOnTheRoad(SQUAD, frame) then
		return
	elseif not SQUAD.arrived and frame >= SQUAD.timeout then
		self:endMission(SQUAD, "timeout", frame)
		self:goBack(SQUAD)
	elseif not self:follow(SQUAD) then
		MilitaryMove.Check(self.squadstm, SQUAD)
	end
end

--the trip of the mission ends (how: ENDS), and its intent: the squad has no goal
function MilitaryTM:endMission(SQUAD, how, frame)
	self:endTrip(SQUAD, how, frame)
	self:disengage(SQUAD, how, frame)
	self:endInterpose(SQUAD, how, frame)
	SQUAD.MISSION, SQUAD.arrived, SQUAD.phase, SQUAD.leader, SQUAD.chase = false, false, "", false, false
	SQUAD.joining, SQUAD.avoiding, SQUAD.waiting = false, false, false
	self.ai.tactictm:Release(SQUAD)
end

-- the wait of a squad that forms (SGO 3, task 5)

--a squad that forms waits for the force that its best mission lacks (lacking, of the last pick) only as long as the labs
--take to make it and bring it (waitFrames), from the first turn it lacks it; at the end it joins a squad with a goal
--(joinGoal), at every turn until it can. Nothing to wait for (no mission lacked force): no wait. True if it joined
function MilitaryTM:waitOver(SQUAD, frame)
	local WAIT = SQUAD.LOG.WAIT
	if self.lacking <= 0 then
		SQUAD.waitUntil = -1
		return false
	elseif SQUAD.waitUntil < 0 then
		local frames, rate = self:waitFrames(SQUAD, self.lacking)
		SQUAD.waitUntil = frame + frames
		WAIT.from, WAIT.lacking, WAIT.rate, WAIT.over = frame, self.lacking, rate, false
	end
	if frame < SQUAD.waitUntil then
		return false
	end
	local JOIN = self:joinGoal(SQUAD)
	if not WAIT.over or JOIN then
		WAIT.over = true
		if DebugGM.BLACKBOX then
			local text = string.format(
				"squad=%d mtype=%s units=%d force=%d lacking=%d rate=%.1f frames=%d joined=%s",
				SQUAD.id,
				SQUAD.mtype,
				#SQUAD.MEMBERS,
				SQUAD.force,
				mathMin(WAIT.lacking, 1e9),
				WAIT.rate,
				frame - WAIT.from,
				JOIN and (MilitaryTM.Defends(JOIN) and "garrison" or "squad") or "no"
			)
			DebugGM.BB(frame, self.teamId, "wait", text)
		end
	end
	if not JOIN then
		return false
	end
	self.squadstm:merge(SQUAD, JOIN, "joined")
	return true
end

--the frames for the labs to make lacking metal of units of the network of the squad (LabsTM:ArmyRate, metal a second)
--and for them to come from the door of the network (RALLY) to the squad, at its slowest speed; 0 if no lab makes them
--or the lack has no end. And the rate
function MilitaryTM:waitFrames(SQUAD, lacking)
	local rate = self.ai.labstm:ArmyRate(SQUAD.mtype)
	if rate <= 0 or lacking >= HUGE then
		return 0, rate
	end
	local seconds = lacking / rate
	local DOOR, speed = self.RALLY[SQUAD.mtype], self.squadstm:slowestSpeed(SQUAD)
	if DOOR and speed > 0 then
		seconds = seconds + mathSqrt(Toolbox.DistanceSquared(DOOR.x, DOOR.z, SQUAD.centreX, SQUAD.centreZ)) / speed
	end
	return mathFloor(seconds * Toolbox.SECOND), rate
end

--the squad of the network with a goal that the squad may join and reaches: active, of a mission that takes its units
--and that others follow; a garrison first (the defense holds the base), then the closest. nil if none
function MilitaryTM:joinGoal(SQUAD)
	local behaviour, x, z = SQUAD.MEMBERS[1], SQUAD.centreX, SQUAD.centreZ
	local best, bestDefends, closest = nil, false, HUGE ---@type table?, boolean, number
	for _, OTHER in ipairs(self.SQUADS) do
		local MISSION = OTHER.MISSION
		local may = OTHER ~= SQUAD and not OTHER.gone and OTHER.state == "active" and OTHER.mtype == SQUAD.mtype
		if may and MISSION and not MISSION.unfollowed and MISSION.Accepts(behaviour) then
			local defends = MilitaryTM.Defends(OTHER)
			local distance = Toolbox.DistanceSquared(x, z, OTHER.centreX, OTHER.centreZ)
			local better = defends and not bestDefends or defends == bestDefends and distance < closest
			if better and self.ai.mapgm:Reachable(SQUAD.mtype, x, z, OTHER.centreX, OTHER.centreZ) then
				best, bestDefends, closest = OTHER, defends, distance
			end
		end
	end
	return best
end

function MilitaryTM:afterMission(SQUAD) --its mission is over: another from where it is, or back to the rally point
	self:pick(SQUAD)
	if not SQUAD.gone and not SQUAD.MISSION then
		self:goBack(SQUAD)
	end
end

--MOVE to where the squad of its network forms (an anchor, military_anchors.lua), else to the rally point of its network:
--back home, not a retreat from a fight (its kind "home", for the line fallen: T81)
function MilitaryTM:goBack(SQUAD)
	local FORMING, RALLY = self.FORMING[SQUAD.mtype], self.RALLY[SQUAD.mtype]
	if FORMING and FORMING ~= SQUAD then
		SQUAD.rallyX, SQUAD.rallyZ = FORMING.rallyX, FORMING.rallyZ
	elseif RALLY then
		SQUAD.rallyX, SQUAD.rallyZ = RALLY.x, RALLY.z
	end
	self:back(SQUAD, SQUAD.rallyX, SQUAD.rallyZ, "home", nil)
end

--the layer of threat for the squad at x, z; out of the grid (its edge too: RawPosToIndex) as on land
function MilitaryTM:layerAt(SQUAD, x, z)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local depth = i and self.ai.mapgm.TERRAIN.DEPTH:Get(i) or 0
	return Toolbox.ThreatLayerAt(SQUAD.UNIT, depth)
end

-- debug drawing: the squads, what they do and where, and the scouts

local COLOURS = Toolbox.COLOURS ---@type table<string, number[]>
local CHANNEL = DebugGM.CHANNELS.militarytm ---@type integer of the drawings
---@type table<string, number[]>
local GOAL_COLOURS = { attack = COLOURS.red, defense = COLOURS.yellow, hold = COLOURS.green, retreating = COLOURS.blue }

function MilitaryTM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local FROM, TO = self.DRAW_FROM, self.DRAW_TO
	for _, SQUAD in ipairs(self.SQUADS) do
		if #SQUAD.MEMBERS > 0 then
			local GOAL, MISSION = SQUAD.GOAL, SQUAD.MISSION
			local doing = MISSION and (GOAL.hold and "hold" or MISSION.name) or SQUAD.state
			FROM.x, FROM.z = SQUAD.centreX, SQUAD.centreZ
			local label = string.format(
				"%s %d: %d units, %d metal, %s",
				SQUAD.mtype,
				SQUAD.id,
				#SQUAD.MEMBERS,
				SQUAD.force,
				doing
			)
			self.map:DrawCircle(FROM, 150, COLOURS.white, label, false, CHANNEL)
			TO.x, TO.z = MISSION and GOAL.x or SQUAD.rallyX, MISSION and GOAL.z or SQUAD.rallyZ
			self.map:DrawLine(FROM, TO, GOAL_COLOURS[doing] or COLOURS.white, doing, true, CHANNEL)
			if MISSION and MISSION.follows then --its target is a blob
				local target = "target " .. GOAL.blobKind .. " " .. GOAL.blobId
				self.map:DrawCircle(TO, 200, COLOURS.red, target, false, CHANNEL)
			end
		end
	end
	for _, scout in ipairs(self.SCOUTS) do
		local x, z = scout:Position()
		if x and scout.targetCell then
			FROM.x, FROM.z, TO.x, TO.z = x, z, scout.targetX, scout.targetZ
			self.map:DrawLine(FROM, TO, COLOURS.aqua, "scout", true, CHANNEL)
		end
	end
end

-- the stats

function MilitaryTM:startTrip(SQUAD, frame)
	local TRIP, GOAL = SQUAD.LOG.TRIP, SQUAD.GOAL
	TRIP.on, TRIP.mission, TRIP.frame = true, GOAL.hold and "hold" or SQUAD.MISSION.name, frame
	TRIP.units, TRIP.force, TRIP.road, TRIP.arrived, TRIP.lost = #SQUAD.MEMBERS, SQUAD.force, GOAL.road, -1, 0
	TRIP.avoided, TRIP.waited = 0, 0
	TRIP.orders = SQUAD.orderTurn == self.squadstm.turn and SQUAD.turnOrders or 0 --the order that starts it
end

--the line of the trip to the goal of a mission, arrived or not, how it ended (ENDS) and its outcome (SquadsTM:Outcome),
--that its mission hears (MISSION.Ended: a failure goes to its trace)
function MilitaryTM:endTrip(SQUAD, how, frame)
	local TRIP = SQUAD.LOG.TRIP
	local outcome = self.squadstm:Outcome(SQUAD, how)
	if SQUAD.MISSION and SQUAD.MISSION.Ended then
		SQUAD.MISSION.Ended(self, SQUAD, how, frame, outcome)
	end
	if not TRIP.on then
		return
	end
	TRIP.on = false
	self.OUTCOMES[outcome] = (self.OUTCOMES[outcome] or 0) + 1
	local mission = TRIP.mission
	self.TRIPS[mission] = (self.TRIPS[mission] or 0) + 1
	self.ARRIVED[mission] = (self.ARRIVED[mission] or 0) + (TRIP.arrived >= 0 and 1 or 0)
	self.ENDED[how] = (self.ENDED[how] or 0) + 1
	if not (DebugGM.LINES.militaryStats or DebugGM.BLACKBOX) then
		return
	end
	local road = TRIP.road < HUGE and TRIP.road or -1
	local pace = (TRIP.arrived >= 0 and road > 0) and mathFloor(TRIP.arrived * 1000 / road) or -1
	local text = string.format(
		"mission=%s mtype=%s squad=%d units=%d force=%d road=%d arrived=%s frames_per_1000=%d lost=%d orders=%d"
			.. " avoided=%d waited=%d end=%s outcome=%s",
		TRIP.mission,
		SQUAD.mtype,
		SQUAD.id,
		TRIP.units,
		TRIP.force,
		mathFloor(road),
		TRIP.arrived >= 0 and "yes" or "no",
		pace,
		TRIP.lost,
		TRIP.orders,
		TRIP.avoided,
		TRIP.waited,
		how,
		outcome
	)
	if DebugGM.LINES.militaryStats then
		DebugGM.Line(string.format("[SGO military] team=%d frame=%d trip %s", self.teamId, frame, text))
	end
	if DebugGM.BLACKBOX then
		DebugGM.BB(frame, self.teamId, "mission", text)
	end
end

function MilitaryTM:writeSummary(frame)
	DebugGM.Line(string.format("[SGO military] team=%d frame=%d summary %s", self.teamId, frame, self:summaryText()))
end

function MilitaryTM:summaryText() --the squads by state and what they do, the scouts, the trips, the counts
	local STATE_COUNT = self.STATE_COUNT
	for _, state in ipairs(STATES) do
		STATE_COUNT[state] = 0
	end
	local parts = {}
	for _, SQUAD in ipairs(self.SQUADS) do
		STATE_COUNT[SQUAD.state] = STATE_COUNT[SQUAD.state] + 1
		STATE_COUNT.engaged = STATE_COUNT.engaged + (SQUAD.engaged and 1 or 0)
		local doing = SQUAD.MISSION and (SQUAD.GOAL.hold and "hold" or SQUAD.MISSION.name) or SQUAD.state
		parts[#parts + 1] = string.format("%s:%d:%s", SQUAD.mtype, #SQUAD.MEMBERS, doing)
	end
	local trips = {}
	for name, count in pairs(self.TRIPS) do
		trips[#trips + 1] = string.format("%s:%d/%d", name, count, self.ARRIVED[name])
	end
	table.sort(trips)
	local ends = {}
	for _, how in ipairs(ENDS) do
		ends[#ends + 1] = string.format("%s:%d", how, self.ENDED[how])
	end
	local killed, died = self.ai.economytm:UnitTotals()
	return string.format(
		"forming=%d active=%d engaged=%d retreating=%d squads=%s scouts=%d trips=%s ends=%s lost=%d scouted=%d"
			.. " team_killed=%d team_died=%d %s",
		STATE_COUNT.forming,
		STATE_COUNT.active,
		STATE_COUNT.engaged,
		STATE_COUNT.retreating,
		#parts > 0 and table.concat(parts, ",") or "-",
		#self.SCOUTS,
		#trips > 0 and table.concat(trips, ",") or "-",
		table.concat(ends, ","),
		self.counts.lost,
		self.counts.scouted,
		killed,
		died,
		self:CountsText()
	)
end

--"wounded=2 repaired=1 unrepaired=0 split=3 attached=1 aa_attack=0 chases=4 supports=1 repairing=1 orders=40
--orders_turn_most=1 engagements=5 engage_ends=quiet:2,retreat:1,... retreats=turret:1,road:0,squad:0,rally:0": the
--counts of the squads (COUNTS but lost and scouted), the supports and units being repaired now, the orders to whole
--squads and the most of them that a squad had in a turn, the engagements and how they ended, where the retreats went,
--for the summary and the black box
function MilitaryTM:CountsText()
	local C, squadstm = self.counts, self.squadstm
	local S = squadstm.counts ---@type table<string, integer>
	return string.format(
		"wounded=%d repaired=%d unrepaired=%d wounded_dead=%d split=%d attached=%d aa_attack=%d aa_garrison=%d"
			.. " chases=%d supports=%d"
			.. " repairing=%d joined=%d garrisoned=%d avoided=%d waited=%d interposed=%d hunts=%d raids=%d stood=%d"
			.. " gathered=%d form_fights=%d kites=%d kite_backs=%d"
			.. " orders=%d same_orders=%d orders_turn_most=%d engagements=%d engage_ends=%s retreats=%s",
		C.wounded,
		C.repaired,
		C.unrepaired,
		C.woundedDead,
		C.split,
		S.attached,
		S.aaAttack,
		S.aaGarrison,
		C.chases,
		#self.SUPPORTS,
		#self.WOUNDED,
		C.joined,
		C.garrisoned,
		C.avoided,
		C.waited,
		C.interposed,
		C.hunts,
		C.raids,
		C.stood,
		C.gathered,
		C.formFights,
		C.kites,
		C.kiteBacks,
		squadstm.orders,
		squadstm.sameOrders,
		squadstm.turnOrdersMost,
		self.ENGAGED.started,
		self:keyedText(self.ENGAGED, ENGAGE_ENDS),
		self:keyedText(self.RETREATS, RETREAT_KINDS)
	)
end

function MilitaryTM:keyedText(COUNT, KEYS) --"a:1,b:0" of the keys in order
	local parts = {}
	for n, key in ipairs(KEYS) do
		parts[n] = key .. ":" .. (COUNT[key] or 0)
	end
	return table.concat(parts, ",")
end

shard_include("military_engage")
shard_include("military_route")
shard_include("military_squads")
shard_include("military_repair")
shard_include("military_attack")
shard_include("military_defense")
shard_include("military_anchors")
shard_include("military_interpose")
shard_include("military_hunt")
shard_include("military_raid")
shard_include("military_air")
shard_include("military_bomb")
shard_include("military_scout")
