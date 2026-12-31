shard_include("toolbox")
shard_include("debug_gm")
shard_include("schedule")

--what the units that fight do, simply and cheaply: no micro, no paths of its own. MilitaryTM knows who is of what and in
--which place it stands; the orders are given by the units (MilitaryB). The units of a movement network (mtype) gather
--in a squad, a list of units (military_squads.lua): the army of the ground takes a post in the lines at once (military_escort.lua), and in a
--push goes out of the line: when, and against whom, is for TacticTM (tactic_push.lua: order 90), asked at its place in the
--turn; the units with no post (the opening, with
--no front, and the gunships) stay at the rally point of the lab, and fight or gather there with an enemy in contact
--(military_engage.lua). A squad gets at most one order a turn. The support (radar, jammer, shield, targeting, rez) makes no
--squad (military_supports.lua). A wounded unit stays in its squad: a rez heals the ones of the line
--(military_repair.lua). The planes, but the gunships, the scouts and the group of raiders have modules of their own (order
--146: AirTM, air_tm.lua; ScoutTM, scout_tm.lua; RaiderTM, raider_tm.lua). Two turns (SCHEDULE of ai.lua): Plan,
--the army and the squads not in contact; React, the squads with an enemy in contact (inContact).
--Order 90: the attack, the raid and the defense, with the squads that went out for them, are gone (off since the orders
--42 and 54 and the decision 83; the tag tolto/missioni): their columns of the black box stay, at 0
MilitaryTM = class(Module)

--TEMPORARY: the numbers of the squads. Force and threat are in metal, as EnemyAM counts
local REACHED = 350 --@tune 175 700 elmos from the rally point where a squad, or a unit, is there
local DRAW_FRAMES = 30 --frames between two drawings, while they are on
MilitaryTM.REACHED = REACHED
--the counts of the squads, for the summary and the black box: units lost
local COUNTS = {
	"lost",
	"formFights", --squads that form that FIGHT to an enemy in contact
	"rezFights", --the FIGHTs and the RECLAIMs of the rez
	"reclaims",
	"rezHeals", --the wounded of the line taken by a rez (order 95)
}
MilitaryTM.COUNTS = COUNTS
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
	self.UNITS_OF = {} ---@type table<string, integer> mtype -> its units of the army, the group of raiders too (Muster)
	self.squadCount = 0 ---@type integer the squads made so far, for their ids
	self.BY_ID = {} ---@type table<integer, table?> unit ID -> its MilitaryB, ready
	self.SUPPORTS = {} ---@type table[] the MilitaryB of the support units, in a row
	self.turns = 0 ---@type integer the turns so far (Plan, React): the orders of a squad are counted by turn
	self.turnOrdersMost = 0 ---@type integer the most orders that a squad had in a turn (1, by construction)
	self.orders = 0 ---@type integer the orders to whole squads so far
	self.sameOrders = 0 ---@type integer the orders to whole squads not given again: the squad had them (OrderSquad)
	self.unitOrders = 0 ---@type integer the orders to the units so far (Ordered)
	self.FORCE_OF = {} ---@type table<string, number> mtype -> the metal of those units, for Force
	self.REZ_WHY = {} ---@type table<string, integer> why of ALT -> the rez, for the line rez (military_rez.lua)
	self.rezFightsLine = 0 ---@type integer the FIGHTs of the rez at the last line rez
	self.reclaimsLine = 0 ---@type integer the RECLAIMs of the rez at the last line rez (order 59)
	self.rezMetal = 0 ---@type number the metal of the units resurrected by our rez
	self.LINE_WOUNDED = {} ---@type table[] the MilitaryB of the wounded of the line, for the rez (lookLineWounded)
	self:initEscort()
	---@type number?, number?, integer the base centre of the last look and its zone (ZonesGM:BaseZone)
	self.baseX, self.baseZ, self.baseZone = nil, nil, 0
	self.nextStats = Toolbox.MINUTE ---@type integer the next summary [SGO military] and line military of the black box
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
	self:Muster(behaviour)
	if behaviour.support or MilitaryTM.IsSupport(behaviour.UNIT) or behaviour.rez then
		self:addSupport(behaviour)
	else
		self:toSquad(behaviour)
	end
end

--a unit of the ground, or a gunship, is there: the first of its network makes the rally point, in front of the door of its
--lab; it counts in its network, but a support (UNITS_OF, FORCE_OF)
function MilitaryTM:Muster(behaviour)
	local UNIT = behaviour.UNIT
	local mtype = UNIT.mtype
	local x, z = behaviour:Position()
	if x and ((self.UNITS_OF[mtype] or 0) == 0 or not self.RALLY[mtype]) then --the first
		self:Door(mtype, x, z)
		local SQUAD = self.FORMING[mtype]
		if SQUAD then
			SQUAD.rallyX, SQUAD.rallyZ = self:coveredRally(SQUAD, x, z)
		end
	end
	if not (MilitaryTM.IsSupport(UNIT) or behaviour.rez) then
		self.UNITS_OF[mtype] = (self.UNITS_OF[mtype] or 0) + 1
		self.FORCE_OF[mtype] = (self.FORCE_OF[mtype] or 0) + UNIT.metalCost
	end
end

function MilitaryTM:Dismiss(behaviour) --a unit counted in its network (Muster) is dead
	local UNIT = behaviour.UNIT
	self.UNITS_OF[UNIT.mtype] = self.UNITS_OF[UNIT.mtype] - 1
	self.FORCE_OF[UNIT.mtype] = self.FORCE_OF[UNIT.mtype] - UNIT.metalCost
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

function MilitaryTM:Lost(behaviour) --a unit that fights is dead, of any role (MilitaryB:OwnerDead): the counts of the team
	self.counts.lost = self.counts.lost + 1
	if DebugGM.BLACKBOX then
		self:fallen(behaviour)
		self:OverDead(behaviour)
	end
end

function MilitaryTM:Remove(behaviour) --a unit of its own is dead
	self.BY_ID[behaviour.id] = nil
	if behaviour.support then
		self:removeSupport(behaviour)
		return
	end
	self:LineDead(behaviour)
	self:leave(behaviour)
	self:Dismiss(behaviour)
end

--the line fallen of the black box: the unit, its metal, where it was (Place), the units of its squad, if its line was
--in a fight (engaged), how far from the base centre, its squad, and if it was called to that fight
function MilitaryTM:fallen(behaviour)
	local mtype, LINE = behaviour.UNIT.mtype, behaviour.post and self.LINES[behaviour.post]
	local SQUAD = behaviour.squad or behaviour.guard and self.FORMING[mtype] or nil --a raider of the group: the one of its network
	local engaged = LINE and LINE.fighting
	local x, z = behaviour:Position()
	local text = string.format(
		"def=%s metal=%d place=%s units=%d engaged=%d base=%d squad=%d called=%d",
		behaviour.UNIT.name or "?",
		behaviour.UNIT.metalCost,
		behaviour:Place(),
		SQUAD and self.UNITS_OF[mtype] or 0,
		engaged and 1 or 0,
		x and mathFloor(self:BaseDistance(x, z)) or -1,
		SQUAD and SQUAD.id or 0,
		engaged and behaviour.called == LINE.fightId and 1 or 0
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "fallen", text)
end

--a unit has nothing more to do: a rez in its cell, a unit of a line that stepped back
function MilitaryTM:Idle(behaviour)
	if behaviour.rez then
		self:rezIdle(behaviour)
	elseif behaviour.post then
		self:stepArrived(behaviour)
	end
end

-- what TacticTM asks

--the metal of the network of movement with the most, and of all of them: the army, the group of raiders too
function MilitaryTM:Force()
	local most, all = 0, 0 ---@type number, number
	for _, force in pairs(self.FORCE_OF) do
		most, all = math.max(most, force), all + force
	end
	return most, all
end

-- the events

--a unit dies, of any team: an enemy is killed for the lines near it (LineKill)
function MilitaryTM:UnitDead(unit)
	local UNIT, metal, x, z = self.ai.enemyam:DeadWorth(unit)
	if UNIT then
		self.ai.forecasttm:GapKilled(UNIT, metal)
		self:LineKill(UNIT, metal, x, z)
	end
end

-- the turn: Plan (the army and the squads out of contact) and React (the squads in contact), each with its period in
-- the calendar (ai.lua); Update is both in one turn, every squad once

function MilitaryTM:Update()
	self:turn("all")
end

function MilitaryTM:Plan() --the lines: all but the squads in contact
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
	self:lookPosts()
end

function MilitaryTM:planEnd(frame) --after the squads: the lines, the supports, drawings, stats
	self:turnLines(frame)
	self:turnSupports()
	if self.drawDebug and frame >= self.nextDraw then
		self.nextDraw = frame + DRAW_FRAMES
		self:DrawDebug()
	end
	if (DebugGM.LINES.militaryStats or DebugGM.BLACKBOX) and frame >= self.nextStats then
		self.nextStats = self.nextStats + Toolbox.MINUTE
		if DebugGM.LINES.militaryStats then
			self:writeSummary(frame)
		end
		if DebugGM.BLACKBOX then
			DebugGM.BB(frame, self.teamId, "military", self:summaryText())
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
	if not self:mayOrder(SQUAD) then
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

-- debug drawing: the squads and their rally points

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
end

-- the stats

function MilitaryTM:writeSummary(frame)
	DebugGM.Line(string.format("[SGO military] team=%d frame=%d summary %s", self.teamId, frame, self:summaryText()))
end

--the squads that form, the scouts, the counts
function MilitaryTM:summaryText()
	local parts = {}
	for n, SQUAD in ipairs(self.SQUADS) do
		parts[n] = string.format("%s:%d:forming", SQUAD.mtype, self.UNITS_OF[SQUAD.mtype])
	end
	local killed, died = self.ai.economytm:UnitTotals()
	local scouttm = self.ai.scouttm
	return string.format(
		"forming=%d squads=%s scouts=%d lost=%d scouted=%d team_killed=%d team_died=%d %s",
		#parts,
		#parts > 0 and table.concat(parts, ",") or "-",
		#scouttm.SCOUTS,
		self.counts.lost,
		scouttm.scouted,
		killed,
		died,
		self:CountsText()
	)
end

--"supports=1 form_fights=3 orders=40 same_orders=2 orders_turn_most=1 retreats=cover:0": the supports now, the squads
--that form that went to fight, the orders to whole squads and the most of them that a squad had in a turn, the places it
--gathered at (cover), for the summary and the black box
function MilitaryTM:CountsText()
	local C = self.counts
	return string.format(
		"supports=%d form_fights=%d orders=%d same_orders=%d orders_turn_most=%d retreats=cover:%d",
		#self.SUPPORTS,
		C.formFights,
		self.orders,
		self.sameOrders,
		self.turnOrdersMost,
		self.gathers
	)
end

--the black box only (ControlAM:WhereFor): the zone of the base, looked at again when the base centre moves
function MilitaryTM:baseZoneAt(x, z)
	if DebugGM.BLACKBOX and (x ~= self.baseX or z ~= self.baseZ) then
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
shard_include("military_rez")
shard_include("military_over")
