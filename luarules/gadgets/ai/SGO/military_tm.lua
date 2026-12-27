shard_include("toolbox")
shard_include("debug_gm")
shard_include("schedule")

--what the units that fight do, simply and cheaply: no micro, no paths of its own. MilitaryTM knows who is of what and in
--which place it stands; the orders are given by the units (MilitaryB). The units of a movement network (mtype) gather
--in a squad, a list of units (military_squads.lua): the army of the ground takes a post in the lines at once (military_escort.lua), and in a
--push goes out of the line; a small group of raiders apart waits behind it and goes to who passes it (order 112,
--military_intercept.lua): when, and against whom, is for TacticTM (tactic_push.lua,
--tactic_leak.lua: order 90), asked at its place in the turn; the units with no post (the opening, with
--no front, and the gunships) stay at the rally point of the lab, and fight or gather there with an enemy in contact
--(military_engage.lua). A squad gets at most one order a turn. The support (radar, jammer, shield, targeting, rez) makes no
--squad (military_supports.lua). A wounded unit goes to be repaired from the squad that forms at its rally point, and forms
--again once repaired (military_repair.lua). The missions, of units that go alone, are in their own files: the scouts, each
--to the cell of the best value (military_scout.lua), and the air (military_air.lua). Two turns (SCHEDULE of ai.lua): Plan,
--the army and the squads not in contact; React, the squads with an enemy in contact (inContact).
--Order 90: the attack, the raid and the defense, with the squads that went out for them, are gone (off since the orders
--42 and 54 and the decision 83; the tag tolto/missioni): their columns of the black box stay, at 0
MilitaryTM = class(Module)

--TEMPORARY: the numbers of the squads. Force and threat are in metal, as EnemyAM counts
local REACHED = 350 --@tune 175 700 elmos from the rally point where a squad, or a unit, is there
local DRAW_FRAMES = 30 --frames between two drawings, while they are on
MilitaryTM.REACHED = REACHED
--the counts of the squads, for the summary and the black box: units lost, cells scouted, units wounded, back repaired
--and back unrepaired, wounded dead on the way
local COUNTS = {
	"lost",
	"scouted",
	"wounded",
	"repaired",
	"unrepaired",
	"woundedDead",
	"bombs", --the strikes of the air, and their targets killed (order 77, military_bomb.lua)
	"bombed",
	"formFights", --squads that form that FIGHT to an enemy in contact
	"rezFights", --the FIGHTs and the RECLAIMs of the rez
	"reclaims",
	"rezHeals", --the wounded of the line taken by a rez (order 95)
}
MilitaryTM.COUNTS = COUNTS
--the trace of the failures (SGO 3, task 4): kind -> unit ID of a target -> what failed there. bomb: a target whose
--bombers retreated, died or did not arrive (military_bomb.lua)
local TRACE_KINDS = { "bomb" }
local NO_MISSIONS = {} --the black box off (UnitDead)
--a failure holds against a squad with less than FORCE_AGAIN times the force that failed (the user: unless something
--changes: the force, or what is known of the target)
local FORCE_AGAIN = 2 --@tune 1.5 3
MilitaryTM.MISSIONS = {} ---@type table<string, table> name -> the mission of its file
--the core does not name the missions: it asks their fields and calls their hooks. alone: its units (Accepts) make no
--squad: AddUnit, RemoveUnit. Hooks of the team, in the order of the names of the missions: Init(tm), RoundEnd(tm, frame)
--(the end of the turn), Seen(tm, unitID, UNIT, x, z, frame) (an enemy came into sight), Killed(tm, UNIT, x, z) (an enemy
--died, black box only)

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

local spGetGameFrame = Spring.GetGameFrame
local mathFloor = math.floor
local HUGE = math.huge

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
	self.teamId = self.ai.id ---@type integer
	self.SQUADS = {} ---@type table[] all the squads, in a row
	self.FORMING = {} ---@type table<string, table?> mtype -> the squad that forms at its rally point
	self.RALLY = {} ---@type table<string, table?> mtype -> x, z of its rally point (the door of its lab)
	self.UNITS_OF = {} ---@type table<string, integer> mtype -> its units in the squads
	self.squadCount = 0 ---@type integer the squads made so far, for their ids
	self.BY_ID = {} ---@type table<integer, table?> unit ID -> its MilitaryB, ready
	self.SUPPORTS = {} ---@type table[] the MilitaryB of the support units, in a row
	self.turns = 0 ---@type integer the turns so far (Plan, React): the orders of a squad are counted by turn
	self.turnOrdersMost = 0 ---@type integer the most orders that a squad had in a turn (1, by construction)
	self.orders = 0 ---@type integer the orders to whole squads so far
	self.sameOrders = 0 ---@type integer the orders to whole squads not given again: the squad had them (OrderSquad)
	self.unitOrders = 0 ---@type integer the orders to the units so far (Ordered)
	self.FORCE_OF = {} ---@type table<string, number> mtype -> the metal of its squads, for Force
	self.SCOUTS = {} ---@type table[] the MilitaryB of the scouts
	self.CLAIMED = {} ---@type table<integer, integer> cell -> the scout that goes there
	self.REZ_WHY = {} ---@type table<string, integer> why of ALT -> the rez, for the line rez (military_rez.lua)
	self.rezFightsLine = 0 ---@type integer the FIGHTs of the rez at the last line rez
	self.reclaimsLine = 0 ---@type integer the RECLAIMs of the rez at the last line rez (order 59)
	self.rezMetal = 0 ---@type number the metal of the units resurrected by our rez
	self.AVOID_CELLS = {} ---@type integer[] the cells near a blob to avoid
	self.WOUNDED = {} ---@type table[] the MilitaryB of the units being repaired, in a row
	self.LINE_WOUNDED = {} ---@type table[] the MilitaryB of the wounded of the line, for the rez (lookLineWounded)
	self:initEscort()
	self:initInterceptors()
	self.MISSION_LIST = MilitaryTM.MissionList() ---@type table[]
	for _, MISSION in ipairs(self.MISSION_LIST) do
		if MISSION.Init then
			MISSION.Init(self)
		end
	end
	self.aaWant, self.aaWantFrame = 0, -HUGE ---@type number, number military_air.lua
	self.aaLine = 0 ---@type number the threat of the air at the last line aa
	--of AirGo (military_air.lua): its value, at its last line, when, the antiair of the enemy in metal
	self.airStopGo, self.airStopLine = 1, 1 ---@type number, number
	self.airStopFrame, self.airAntiair = -HUGE, 0 ---@type number, number
	---@type number?, number?, integer the base centre of the last look and its zone (ZonesGM:BaseZone)
	self.baseX, self.baseZ, self.baseZone = nil, nil, 0
	---@type integer[], table[], integer[] a queue of commands that a mission makes: commands, params, options
	self.QUEUE_CMDS, self.QUEUE_PARAMS, self.QUEUE_OPTS = {}, {}, {}
	self.nextStats = Toolbox.MINUTE ---@type integer the next summary [SGO military] and line military of the black box
	---@type table<string, table<integer, table?>> the trace of the failures: kind -> target -> till, force, known, lost, WHO
	self.FAILED = {}
	for _, kind in ipairs(TRACE_KINDS) do
		self.FAILED[kind] = {}
	end
	self.nextForget = Toolbox.MINUTE ---@type integer the next sweep of the trace
	self.gathers = 0 ---@type integer the places that a squad that forms went to under a turret (military_engage.lua)
	self.FIGHT = nil ---@type table? the last estimate (military_engage.lua), of ControlAM.NewFight
	self.counts = {} ---@type table<string, number> of COUNTS
	for _, name in ipairs(COUNTS) do
		self.counts[name] = 0
	end
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.nextDraw = 0 ---@type integer
	self.DRAW_FROM, self.DRAW_TO = { x = 0, z = 0 }, { x = 0, z = 0 } ---@type table, table
end

-- the squads

-- the units: MilitaryB tells when one is there, when it is idle and when it dies

function MilitaryTM:Add(behaviour) --a unit that fights is there (a lab made it)
	self.BY_ID[behaviour.id] = behaviour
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
		self:Door(mtype, x, z) --the door of its lab
		local SQUAD = self.FORMING[mtype]
		if SQUAD then
			SQUAD.rallyX, SQUAD.rallyZ = self:coveredRally(SQUAD, x, z)
		end
	end
	if MilitaryTM.IsSupport(UNIT) or behaviour.rez then
		self:addSupport(behaviour)
		return
	end
	self:guardJoin(behaviour)
	self:toSquad(behaviour)
end

--the unit joins the squad that forms in its network, and goes to its post, or to its rally point if it is far
function MilitaryTM:toSquad(behaviour)
	local SQUAD = self:enlist(behaviour)
	local x, z = behaviour:Position()
	if not x then
		return
	end
	if SQUAD.mtype ~= "air" and self:lineUnit(behaviour) then --straight to its post (military_escort.lua), not to the rally point
		SQUAD.escorting = true
	elseif Toolbox.DistanceSquared(x, z, SQUAD.rallyX, SQUAD.rallyZ) > REACHED * REACHED then --from another lab
		behaviour:Order(
			CMD.MOVE,
			SQUAD.rallyX,
			SQUAD.rallyZ,
			behaviour:TimeoutTo(x, z, SQUAD.rallyX, SQUAD.rallyZ),
			"rally"
		)
	end
end

function MilitaryTM:Remove(behaviour) --a unit that fights is dead
	self.BY_ID[behaviour.id] = nil
	self.counts.lost = self.counts.lost + 1
	if DebugGM.BLACKBOX then
		self:fallen(behaviour)
		self:InterceptorDead(behaviour)
		self:OverDead(behaviour)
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
		self:removeSupport(behaviour)
		return
	end
	self:LineDead(behaviour)
	self:leave(behaviour)
	self:guardDead(behaviour)
end

--the line fallen of the black box: the unit, its metal, where it was (placeOf), the units of its squad, if its line was
--in a fight (engaged), how far from the base centre, its squad, and if it was called to that fight
function MilitaryTM:fallen(behaviour)
	local SQUAD, LINE = behaviour.squad, behaviour.post and self.LINES[behaviour.post]
	local engaged = LINE and LINE.fighting
	local x, z = behaviour:Position()
	local text = string.format(
		"def=%s metal=%d place=%s units=%d engaged=%d base=%d squad=%d called=%d",
		behaviour.UNIT.name or "?",
		behaviour.UNIT.metalCost,
		self:placeOf(behaviour),
		SQUAD and #SQUAD.MEMBERS or 0,
		engaged and 1 or 0,
		x and mathFloor(self:BaseDistance(x, z)) or -1,
		SQUAD and SQUAD.id or 0,
		engaged and behaviour.called == LINE.fightId and 1 or 0
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "fallen", text)
end

--a unit has nothing more to do: a plane of the air, a wounded unit at the place of its repair, a rez in its cell
function MilitaryTM:Idle(behaviour)
	if behaviour.airKind then --a plane of the air (order 77, military_air.lua)
		self:AirIdle(behaviour)
	elseif behaviour.wounded then
		self:repairIdle(behaviour)
	elseif behaviour.rez then
		self:rezIdle(behaviour)
	end
end

-- what TacticTM asks

--the metal of the network of movement with the most (all its squads)
function MilitaryTM:Force()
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

-- the trace of the failures (TRACE_KINDS)

--a failure of kind on the target id at frame, that holds for frames: force (of the squad that failed; nil or 0: against
--any force), known (what was known of the target: another value lets a squad try again; nil: not looked at), lost (the
--metal it cost). A failure on a target that still holds adds to it: the latest frame, the most force, the metal lost
function MilitaryTM:Fail(kind, id, frame, frames, force, known, lost)
	local TRACE = self.FAILED[kind]
	local RECORD = TRACE[id]
	if not RECORD or frame >= RECORD.till then
		RECORD = RECORD or {}
		RECORD.force, RECORD.lost, RECORD.known = 0, 0, nil
		TRACE[id] = RECORD
	end
	RECORD.till = frame + frames
	RECORD.force, RECORD.known = math.max(RECORD.force, force or 0), known
	RECORD.lost = RECORD.lost + (lost or 0)
end

--a failure of kind on the target id holds at frame against a squad of this force (nil: any) that knows known of the
--target (nil: not looked at). One past its frame is removed: the trace does not grow
function MilitaryTM:Failed(kind, id, frame, force, known)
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
	return not stronger and not changed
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

--an enemy that comes into the sight of the ally team (not an object): every mission hears it (MISSION.Seen)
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
	local MISSIONS = self.MISSION_LIST
	for n = 1, #MISSIONS do
		local Seen = MISSIONS[n].Seen
		if Seen then
			Seen(self, unitID, UNIT, x, z, frame)
		end
	end
end

--a unit dies, of any team: an enemy is killed for the lines near it (LineKill) and, for the black box only, for the
--missions (MISSION.Killed); the danger of a scout, or the prey given up, that it was ends (EnemyDead). What it was,
--from the unit of the framework
function MilitaryTM:UnitDead(unit)
	self:EnemyDead(unit:ID())
	local TYPE, team = unit:Type(), unit:Team()
	local UNIT = TYPE and self.ai.armygm.DEFS[TYPE:ID()] ---@type table?
	if not UNIT or not team or UNIT.category == "object" or unit:IsBeingBuilt() then
		return
	end
	local x, _, z = unit:GetRawPos()
	if not x then
		return
	end
	if self.ai.enemyam.ENEMY_TEAMS[team] ~= nil then
		for _, MISSION in ipairs(DebugGM.BLACKBOX and self.MISSION_LIST or NO_MISSIONS) do
			if MISSION.Killed then
				MISSION.Killed(self, UNIT, x, z)
			end
		end
		self:LineKill(UNIT, x, z)
	end
end

-- the turn: Plan (the army and the squads out of contact) and React (the squads in contact), each with its period in
-- the calendar (ai.lua); Update is both in one turn, every squad once

function MilitaryTM:Update()
	self:turn("all")
end

function MilitaryTM:Plan() --the lines, the scouts, the air: all but the squads in contact
	self:turn("plan")
end

function MilitaryTM:React() --only the squads in contact (inContact): they gather or fight
	self:turn("react")
end

--which: "all", "plan" or "react". A squad is turned by the one of its contact; the rest of the army by plan
function MilitaryTM:turn(which)
	local frame = spGetGameFrame()
	self.turns = self.turns + 1 --every squad may have an order again
	local plan = which ~= "react"
	if plan then
		self:planStart(frame)
	end
	local SQUADS = self.SQUADS
	for n = #SQUADS, 1, -1 do
		local SQUAD = SQUADS[n]
		if SQUAD and not SQUAD.gone and (which == "all" or (which == "react") == self:inContact(SQUAD)) then
			self:turnSquad(SQUAD)
		end
	end
	if plan then
		self:planEnd(frame)
	end
end

function MilitaryTM:planStart(frame) --before the squads: the zone of the base, the posts of the lines
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if baseX then
		self:baseZoneAt(baseX, baseZ)
	end
	self:lookPosts(frame)
end

function MilitaryTM:planEnd(frame) --after the squads: the lines, the wounded, the supports, the scouts, drawings, traces, stats
	local MISSIONS = self.MISSION_LIST
	self:turnLines(frame)
	self:turnWounded()
	self:turnSupports()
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
		self.nextForget = frame + Toolbox.MINUTE
		for _, kind in ipairs(TRACE_KINDS) do
			self:forgetFailed(kind, frame)
		end
	end
	if (DebugGM.LINES.militaryStats or DebugGM.BLACKBOX) and frame >= self.nextStats then
		self.nextStats = self.nextStats + Toolbox.MINUTE
		if DebugGM.LINES.militaryStats then
			self:writeSummary(frame)
		end
		if DebugGM.BLACKBOX then
			DebugGM.BB(frame, self.teamId, "military", self:summaryText())
			DebugGM.BB(frame, self.teamId, "air", self:AirText())
			DebugGM.BB(frame, self.teamId, "rez", self:RezText())
		end
	end
end

--its contact is looked at first (lookContact, military_engage.lua); attacked under EXIT, it gathers (turnForming; not a
--squad in the lines), else its units stand in lines on the posts (postSquad, military_escort.lua), else it fights an
--enemy in contact (fightForming). Nothing if the squad had an order in this turn already
function MilitaryTM:turnSquad(SQUAD)
	if #SQUAD.MEMBERS == 0 or not self:centre(SQUAD) then
		return
	end
	self:lookContact(SQUAD)
	if not self:mayOrder(SQUAD) or self:WoundedAtRally(SQUAD) then
		return
	end
	if not SQUAD.escorting and self:turnForming(SQUAD) then --the lines fight on their own
		return
	end
	if not self:postSquad(SQUAD) and self:mayOrder(SQUAD) then
		self:fightForming(SQUAD)
	end
end

--the layer of threat for the squad at x, z; out of the grid (its edge too: RawPosToIndex) as on land
function MilitaryTM:layerAt(SQUAD, x, z)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local depth = i and self.ai.mapgm.TERRAIN.DEPTH:Get(i) or 0
	return Toolbox.ThreatLayerAt(SQUAD.UNIT, depth)
end

-- debug drawing: the squads and their rally points, and the scouts

local COLOURS = Toolbox.COLOURS ---@type table<string, number[]>
local CHANNEL = DebugGM.CHANNELS.militarytm ---@type integer of the drawings

function MilitaryTM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local FROM, TO = self.DRAW_FROM, self.DRAW_TO
	for _, SQUAD in ipairs(self.SQUADS) do
		if #SQUAD.MEMBERS > 0 then
			FROM.x, FROM.z = SQUAD.centreX, SQUAD.centreZ
			local text = "%s %d: %d units, %d metal, forming"
			local label = string.format(text, SQUAD.mtype, SQUAD.id, #SQUAD.MEMBERS, SQUAD.force)
			self.map:DrawCircle(FROM, 150, COLOURS.white, label, false, CHANNEL)
			TO.x, TO.z = SQUAD.rallyX, SQUAD.rallyZ
			self.map:DrawLine(FROM, TO, COLOURS.white, "forming", true, CHANNEL)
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

function MilitaryTM:writeSummary(frame)
	DebugGM.Line(string.format("[SGO military] team=%d frame=%d summary %s", self.teamId, frame, self:summaryText()))
end

--the squads, the scouts, the counts. The columns of the squads that went out (order 90) stay, at 0
function MilitaryTM:summaryText()
	local parts = {}
	for n, SQUAD in ipairs(self.SQUADS) do
		parts[n] = string.format("%s:%d:forming", SQUAD.mtype, #SQUAD.MEMBERS)
	end
	local killed, died = self.ai.economytm:UnitTotals()
	return string.format(
		"forming=%d active=0 engaged=0 retreating=0 squads=%s scouts=%d trips=-"
			.. " ends=over:0,retreat:0,timeout:0,dead:0,repair:0,joined:0,left:0,gather:0,recall:0 lost=%d scouted=%d"
			.. " team_killed=%d team_died=%d %s",
		#parts,
		#parts > 0 and table.concat(parts, ",") or "-",
		#self.SCOUTS,
		self.counts.lost,
		self.counts.scouted,
		killed,
		died,
		self:CountsText()
	)
end

--"wounded=2 repaired=1 unrepaired=0 ... supports=1 repairing=1 ... form_fights=3 ... orders=40 same_orders=2
--orders_turn_most=1 ...": the counts of the squads (COUNTS but lost and scouted), the supports and units being repaired
--now, the orders to whole squads and the most of them that a squad had in a turn, the places it gathered at (cover), for
--the summary and the black box; the columns of the squads that went out (order 90) stay, at 0
function MilitaryTM:CountsText()
	local C = self.counts
	return string.format(
		"wounded=%d repaired=%d unrepaired=%d wounded_dead=%d attached=0 aa_attack=0 aa_garrison=0"
			.. " supports=%d"
			.. " repairing=%d joined=0 avoided=0 waited=0 raids=0"
			.. " gathered=0 form_fights=%d kites=0 kite_backs=0"
			.. " orders=%d same_orders=%d orders_turn_most=%d engagements=0"
			.. " engage_ends=quiet:0,retreat:0,dead:0,over:0,timeout:0,repair:0,joined:0,left:0,gather:0"
			.. " retreats=turret:0,squad:0,road:0,rally:0,cover:%d",
		C.wounded,
		C.repaired,
		C.unrepaired,
		C.woundedDead,
		#self.SUPPORTS,
		#self.WOUNDED,
		C.formFights,
		self.orders,
		self.sameOrders,
		self.turnOrdersMost,
		self.gathers
	)
end

function MilitaryTM:keyedText(COUNT, KEYS) --"a:1,b:0" of the keys in order
	local parts = {}
	for n, key in ipairs(KEYS) do
		parts[n] = key .. ":" .. (COUNT[key] or 0)
	end
	return table.concat(parts, ",")
end

function MilitaryTM:baseZoneAt(x, z) --the zone of the base, looked at again when the base centre moves
	if x ~= self.baseX or z ~= self.baseZ then
		self.baseX, self.baseZ = x, z
		local zonesgm = self.ai.zonesgm ---@type table?
		self.baseZone = zonesgm and zonesgm:BaseZone(x, z) or 0
		self.ai.signalsam:TeamBase(self.teamId, self.baseZone)
	end
end

shard_include("military_engage")
shard_include("military_squads")
shard_include("military_supports")
shard_include("military_repair")
shard_include("military_escort")
shard_include("military_intercept")
shard_include("military_air")
shard_include("military_bomb")
shard_include("military_scout")
shard_include("military_rez")
shard_include("military_over")
