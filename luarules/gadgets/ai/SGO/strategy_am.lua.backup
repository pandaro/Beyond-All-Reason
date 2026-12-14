shard_include("toolbox")
shard_include("debug_gm")
shard_include("players")
shard_include("strategy_lanes")
shard_include("strategy_reactions")
shard_include("trace")

--the strategist of the alliance (the user, 2-9 December 2026): the flags of the roles of every team of SGO, the lane of
--every team of the alliance, the urgent orders and the big projects. It reads EnemyAM, AlliesAM and ZonesGM and decides
--at events: the start, the events of EnemyAM and AlliesAM, the death of a team. At its turn (Update, SGO.SCHEDULE) it
--looks only at the rows that change with the time (timed) and at the orders that expire. The teams of SGO
--read it (Flags, Lane, Orders, Facing); the humans and the other AIs are seen, not commanded.
--The flags are always all there and add up to 100: the share of metal, energy and buildpower of the team that goes to
--each. The roles are stable: they change only when a team dies or an ally that is not of SGO starts a lab of planes; the
--reactions (strategy_reactions.lua) move them while their state holds, and give orders
StrategyAM = class(Module)

local FLAG_NAMES = { "front", "air", "eco", "water", "generalist" } ---@type string[]
--TEMPORARY, all the numbers. The share of the flag of its role that a team gets at the start, the rest to generalist
local ROLE_SHARE = 100 --@tune 50 100
---@type integer
local BIG_TIER = 5 --@tune 3 10 the tier of energy of all the alliance together (Players.TierOf) that opens a big project
---@type number
local BIG_HELD = 0.5 --@tune 0.25 1 and the part of the metal storage full of one team of SGO at least
local BIG_PROJECTS = { "lrpc", "experimental", "nuke" } --the kinds, the one the alliance has fewest of first
local CHANNEL = DebugGM.CHANNELS.strategyam ---@type integer of the drawings
--an order bomb is done by the mission bomb of MilitaryTM (T81; false in T80, when no mission bombed): false, a far
--concentration is raided, or hit by a long range cannon
local BOMBS = true ---@type boolean
--the concentration of the attacks of a team (Concentration): the part of it that a team without a lane keeps, the share
--that every open order of defence of the team takes away (1 / (1 + THREATENED) each), and the least with an open raid
--of a concentration of the enemy economy
local NO_LANE = 0.5 --@tune 0.25 1
local THREATENED = 0.5 --@tune 0.25 1
local BIG_TARGET = 0.8 --@tune 0.5 1
local NONE = {} ---@type table[] no orders
--who carries out an order with a place, by its kind: the categories of ArmyGM of the units of the team that go there (of
--attack, only the raiders). An order expires when the closest of them could have been there (distance over speed) and
--none took it (Taken): it leaves a trace that keeps its key closed as long again. The others do not expire
local EXECUTORS = {
	defence = { "commander", "con", "engineer" },
	sweep = { "airscout", "attack" },
	raid = { "attack" },
	bomb = { "bomber" },
}

StrategyAM.FLAG_NAMES = FLAG_NAMES

local spEcho = Spring.Echo
local spGetTeamInfo = Spring.GetTeamInfo
local spGetTeamStartPosition = Spring.GetTeamStartPosition

function StrategyAM:Name()
	return "StrategyAM"
end

function StrategyAM:internalName()
	return "strategyam"
end

function StrategyAM:Scope()
	return "ally"
end

function StrategyAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self:EchoDebug("StrategyAM START")
	self:teams()
	self.LANES = {} ---@type table<integer, StrategyLane?> team of the alliance -> its lane
	self.BASE = {} ---@type table<integer, table<string, integer>?> team of SGO -> the flags of its role
	self.FLAGS = {} ---@type table<integer, table<string, integer>> team of SGO -> the flags, with the reactions
	self.STATES = {} ---@type table<integer, table<string, boolean>> team of SGO -> the STATES rows that hold
	self.ORDERS = {} ---@type table<integer, table[]> team of SGO -> its open orders
	for _, team in ipairs(self.SGO_LIST) do
		self.STATES[team], self.ORDERS[team] = {}, {}
	end
	self.TRACE = Trace.New("order") ---@type table team:key of the orders that expired (expire)
	self.redraw = false ---@type boolean the flags changed since the last drawing
	self.OUT = {} ---@type table[] the orders an EVENTS row gives, the same table every time
	self.VERSION = {} ---@type table<integer, integer> team of SGO -> one more at every change of its flags
	self:symmetry()
	self:lanes()
	self:roles()
	self:refresh()
	self:DrawDebug()
	self:EchoDebug("StrategyAM STOP")
end

-- the teams

function StrategyAM:teams()
	self.SGO = {} ---@type table<integer, boolean> team -> true, a team of SGO of the alliance
	self.SGO_LIST = {} ---@type integer[]
	for _, AI in ipairs(self.ai.AIs or {}) do
		self.SGO[AI.id] = true
		self.SGO_LIST[#self.SGO_LIST + 1] = AI.id
	end
	table.sort(self.SGO_LIST)
	self.ALLY_LIST = self.ai.alliesam.TEAMS ---@type integer[] every team of the alliance
	self.ENEMY_LIST = self.ai.enemyam.ENEMY_LIST ---@type integer[]
	self.ALLY_SET, self.ENEMY_SET = {}, {} ---@type table<integer, boolean>, table<integer, boolean>
	for _, team in ipairs(self.ALLY_LIST) do
		self.ALLY_SET[team] = true
	end
	for _, team in ipairs(self.ENEMY_LIST) do
		self.ENEMY_SET[team] = true
	end
	self.DEAD = {} ---@type table<integer, boolean> team -> true, it died
	self.STARTS = {} ---@type table<integer, table?> team -> { team, x, z }, nil without a start
	for _, LIST in ipairs({ self.ALLY_LIST, self.ENEMY_LIST }) do
		for _, team in ipairs(LIST) do
			local x, _, z = spGetTeamStartPosition(team)
			local ally = LIST == self.ALLY_LIST and self.ai.allyId or self:allyOf(team)
			self.STARTS[team] = x and x >= 0 and { team = team, ally = ally, x = x, z = z } or nil
		end
	end
end

function StrategyAM:allyOf(team) --the alliance of an enemy team; -1 for all of them where the engine does not say
	return spGetTeamInfo and select(6, spGetTeamInfo(team, false)) or -1
end

function StrategyAM:alive(team)
	return not self.DEAD[team]
end

function StrategyAM:startsOf(LIST, without) --the starts of the teams alive of LIST but without, in a row
	local OUT = {}
	for _, team in ipairs(LIST) do
		if team ~= without and self:alive(team) and self.STARTS[team] then
			OUT[#OUT + 1] = self.STARTS[team]
		end
	end
	return OUT
end

local function isDead(team) --the engine gives a boolean, its stubs a number
	local _, _, dead = spGetTeamInfo(team, false)
	return dead == true
end

function StrategyAM:UnitDead(unit) --the death of a team: the engine marks it dead before its units go
	local team = unit:Team()
	if (self.ALLY_SET[team] or self.ENEMY_SET[team]) and not self.DEAD[team] and isDead(team) then
		self:teamDied(team)
	end
end

function StrategyAM:teamDied(team)
	self.DEAD[team] = true
	if DebugGM.LINES.strategy then
		spEcho(string.format("[SGO strategy] dead team %d ally=%d", team, self.ai.allyId))
	end
	if self.SGO[team] then
		self.ORDERS[team] = {}
	end
	self:lanes()
	self:roles()
	self:refresh()
	self:DrawDebug()
end

-- the lanes

--the symmetry of the starts of every team, once a game (StrategyLanes.Symmetry), and its line with the error and the
--ahead of every transformation: "[SGO strategy] symmetry ally=0 chosen=diagonal centre=64/8391 x=4000/6953 ..."
function StrategyAM:symmetry()
	local grid, STARTS = self.ai.gridgm, {}
	for _, LIST in ipairs({ self.ALLY_LIST, self.ENEMY_LIST }) do
		for _, team in ipairs(LIST) do
			STARTS[#STARTS + 1] = self.STARTS[team]
		end
	end
	local width, height = grid.elmoMapSizeX, grid.elmoMapSizeZ ---@type number, number
	local CHOSEN, LIST = StrategyLanes.Symmetry(STARTS, width, height)
	self.SYMMETRY = CHOSEN
	local PARTS = {}
	for n, TRANSFORM in ipairs(LIST) do
		local mean, ahead = TRANSFORM.error or math.huge, TRANSFORM.ahead or math.huge
		mean, ahead = mean < math.huge and mean or -1, ahead < math.huge and ahead or -1
		PARTS[n] = string.format("%s=%d/%d", TRANSFORM.name, mean, ahead)
	end
	local chosen = self.SYMMETRY and self.SYMMETRY.name or "none"
	if DebugGM.LINES.strategy then
		spEcho(
			string.format(
				"[SGO strategy] symmetry ally=%d chosen=%s %s",
				self.ai.allyId,
				chosen,
				table.concat(PARTS, " ")
			)
		)
	end
end

function StrategyAM:lanes()
	local grid = self.ai.gridgm
	local map = { width = grid.elmoMapSizeX, height = grid.elmoMapSizeZ }
	map.kindAt = function(x, z)
		return self:kindAt(x, z)
	end
	local ENEMIES = self:startsOf(self.ENEMY_LIST)
	for _, team in ipairs(self.ALLY_LIST) do
		local START = self.STARTS[team]
		self.LANES[team] = nil
		local LANE = START
			and self.SYMMETRY
			and self:alive(team)
			and StrategyLanes.Lane(START, ENEMIES, self:startsOf(self.ALLY_LIST, team), map, self.SYMMETRY)
		if START and LANE then
			self.LANES[team] = LANE
			if DebugGM.LINES.strategy then
				spEcho(
					string.format(
						"[SGO strategy] lane team %d ally=%d start %d,%d facing=%d reflection=%s kind=%s from %d,%d to %d,%d",
						team,
						self.ai.allyId,
						START.x,
						START.z,
						LANE.facing,
						LANE.reflection,
						LANE.kind,
						LANE.x1,
						LANE.z1,
						LANE.x2,
						LANE.z2
					)
				)
			end
		end
	end
end

function StrategyAM:kindAt(x, z) --land or sea of ZonesGM, nil on an obstacle or out of the map
	local zonesgm = self.ai.zonesgm
	if not zonesgm then
		return "land"
	end
	local ZONE = zonesgm:Zone(zonesgm:ZoneAt(x, z))
	return ZONE and ZONE.kind
end

-- the roles and the flags

--the role of every team of SGO alive. ENTRIES: { team, distance to the enemy it faces, kind of its lane, LANE }; allies:
--the other teams of the alliance alive; airCovered: an ally not of SGO has a lab of planes. Alone, generalist. Else, from
--the closest to its enemy, a team whose lane is its own (no lane taken before is the same, StrategyLanes.Overlap) takes
--it: front on land, water at sea. The others, from the farthest, take eco, then air (not if it is covered), then the
--kind of their lane. Without any lane of its own, the closest takes the front
---@return table<integer, string>
function StrategyAM.Roles(ENTRIES, allies, airCovered)
	local ROLES = {}
	if #ENTRIES == 1 and allies == 0 then
		ROLES[ENTRIES[1].team] = "generalist"
		return ROLES
	end
	table.sort(ENTRIES, function(a, b)
		return a.distance < b.distance or (a.distance == b.distance and a.team < b.team)
	end)
	local TAKEN, WITHOUT = {}, {} ---@type StrategyLane[], table[]
	for _, ENTRY in ipairs(ENTRIES) do
		local own = ENTRY.LANE ~= nil
		for _, LANE in ipairs(TAKEN) do
			own = own and not StrategyLanes.Overlap(ENTRY.LANE, LANE)
		end
		if own then
			TAKEN[#TAKEN + 1] = ENTRY.LANE
			ROLES[ENTRY.team] = ENTRY.kind == "sea" and "water" or "front"
		else
			WITHOUT[#WITHOUT + 1] = ENTRY
		end
	end
	local BACK = { "eco" } ---@type string[]
	if not airCovered then
		BACK[2] = "air"
	end
	local first = #TAKEN == 0 and 1 or 0 --nobody took a lane: the closest takes the front
	for n = #WITHOUT, 1, -1 do
		local ENTRY = WITHOUT[n]
		local back = n > first and BACK[#WITHOUT - n + 1]
		ROLES[ENTRY.team] = back or (ENTRY.kind == "sea" and "water" or "front")
	end
	return ROLES
end

function StrategyAM.FlagsOf(role) --all the flags: ROLE_SHARE to the role, the rest to generalist
	local FLAGS = {}
	for _, name in ipairs(FLAG_NAMES) do
		FLAGS[name] = 0
	end
	FLAGS.generalist = 100 - ROLE_SHARE
	FLAGS[role] = FLAGS[role] + ROLE_SHARE
	return FLAGS
end

--amount points more to flag (less, if under 0), taken from the others in proportion to what they have (given back to
--them so, if less): the mix of the others stays as it was, and a flag at 0 stays at 0. With nothing to give back to, the
--points go to generalist. The flags stay integers that add up to 100: the points left by the rounding go to the largest
--remainders, the first in FLAG_NAMES on a tie
function StrategyAM.Give(FLAGS, flag, amount)
	local own = FLAGS[flag]
	amount = math.max(-own, math.min(amount, 100 - own))
	local others = 100 - own
	if amount == 0 or (amount > 0 and others == 0) then
		return FLAGS
	end
	FLAGS[flag] = own + amount
	if others == 0 then
		local to = flag == "generalist" and "front" or "generalist"
		FLAGS[to] = FLAGS[to] - amount
		return FLAGS
	end
	local sign, points = amount > 0 and -1 or 1, math.abs(amount)
	local SHARES, given = {}, 0
	for n, name in ipairs(FLAG_NAMES) do
		if name ~= flag then
			local exact = points * FLAGS[name] / others
			SHARES[#SHARES + 1] = { name = name, part = math.floor(exact), rest = exact - math.floor(exact), n = n }
			given = given + math.floor(exact)
		end
	end
	table.sort(SHARES, function(a, b)
		return a.rest > b.rest or (a.rest == b.rest and a.n < b.n)
	end)
	for k, SHARE in ipairs(SHARES) do
		local part = SHARE.part + (k <= points - given and 1 or 0)
		FLAGS[SHARE.name] = FLAGS[SHARE.name] + sign * part
	end
	return FLAGS
end

function StrategyAM:airCovered() --an ally alive that is not of SGO has a lab of planes
	for _, team in ipairs(self.ALLY_LIST) do
		if not self.SGO[team] and self:alive(team) and self:hasAirLab(team) then
			return true
		end
	end
	return false
end

function StrategyAM:hasAirLab(team)
	local CARD = self.ai.alliesam:Player(team)
	for _, LAB in pairs(CARD and CARD.LABS or {}) do
		if LAB.kind == "air" and LAB.alive > 0 then
			return true
		end
	end
	return false
end

function StrategyAM:roles() --the BASE flags of every team of SGO alive, from the lanes
	local ENTRIES, allies = {}, 0
	for _, team in ipairs(self.ALLY_LIST) do
		local LANE = self.LANES[team]
		if self.SGO[team] and self:alive(team) then
			ENTRIES[#ENTRIES + 1] =
				{ team = team, distance = LANE and LANE.distance or 0, kind = LANE and LANE.kind, LANE = LANE }
		elseif self:alive(team) then
			allies = allies + 1
		end
	end
	for team, role in pairs(StrategyAM.Roles(ENTRIES, allies, self:airCovered())) do
		self.BASE[team] = StrategyAM.FlagsOf(role)
	end
end

function StrategyAM:flagsText(FLAGS)
	local TEXT = {}
	for n, name in ipairs(FLAG_NAMES) do
		TEXT[n] = name .. "=" .. FLAGS[name]
	end
	return table.concat(TEXT, " ")
end

function StrategyAM:applyFlags(team) --BASE with the STATES rows that hold, in the order of the table; a line if they change
	local FLAGS = {}
	for name, value in pairs(self.BASE[team] or {}) do
		FLAGS[name] = value
	end
	for _, ROW in ipairs(StrategyReactions.STATES) do
		if ROW.flag and self.STATES[team][ROW.name] then
			StrategyAM.Give(FLAGS, ROW.flag, ROW.amount)
		end
	end
	local OLD = self.FLAGS[team]
	local text = self:flagsText(FLAGS)
	if not OLD or self:flagsText(OLD) ~= text then
		self.FLAGS[team] = FLAGS
		self.VERSION[team] = (self.VERSION[team] or 0) + 1
		self.redraw = true
		if DebugGM.LINES.strategy then
			spEcho(string.format("[SGO strategy] flags team %d %s", team, text))
		end
	end
end

-- the events

--from EnemyAM and AlliesAM (Players:AddEvent), when it happens
function StrategyAM:PlayerEvent(module, EVENT)
	local from = module == self.ai.enemyam and "enemy" or "ally"
	if from == "ally" and EVENT.kind == "lab" and EVENT.DATA.kind == "air" and not self.SGO[EVENT.team] then
		self:roles()
	end
	self:react(from, EVENT)
	self:refresh()
	if self.redraw then
		self:DrawDebug()
	end
end

--the turn: the rows that change with the time, the orders that expire, the flags
function StrategyAM:Update()
	for _, team in ipairs(self.SGO_LIST) do
		if self:alive(team) and self.BASE[team] then
			self:states(team, true)
		end
	end
	self:expire(self.game:Frame())
	for _, team in ipairs(self.SGO_LIST) do
		if self:alive(team) and self.BASE[team] then
			self:applyFlags(team)
		end
	end
	if self.redraw then
		self:DrawDebug()
	end
end

function StrategyAM:react(from, EVENT) --the EVENTS rows of the event
	for _, ROW in ipairs(StrategyReactions.EVENTS) do
		if ROW.from == from and ROW.kind == EVENT.kind and ROW.test(self, EVENT) then
			local OUT = self.OUT
			Toolbox.ClearTail(OUT, 0)
			ROW.answer(self, EVENT, OUT)
			for _, SPEC in ipairs(OUT) do
				self:open(SPEC, ROW)
			end
		end
	end
end

function StrategyAM:refresh() --the STATES rows, the orders done, the big projects, the flags
	for _, team in ipairs(self.SGO_LIST) do
		if self:alive(team) and self.BASE[team] then
			self:states(team)
		end
	end
	self:closeDone()
	self:bigProjects()
	for _, team in ipairs(self.SGO_LIST) do
		if self:alive(team) and self.BASE[team] then
			self:applyFlags(team)
		end
	end
end

function StrategyAM:states(team, timedOnly) --the STATES rows (only the timed ones, with timedOnly)
	local STATES = self.STATES[team]
	for _, ROW in ipairs(StrategyReactions.STATES) do
		local holds = (not timedOnly or ROW.timed) and ROW.holds(self, team) == true
		if timedOnly and not ROW.timed then
			holds = STATES[ROW.name] == true
		end
		if holds ~= (STATES[ROW.name] == true) then
			STATES[ROW.name] = holds
			if ROW.ORDER and holds then
				local SPEC = { team = team }
				for key, value in pairs(ROW.ORDER) do
					SPEC[key] = value
				end
				self:open(SPEC, ROW)
			elseif ROW.ORDER then
				self:close(team, ROW.ORDER.key)
			elseif holds then
				self:reactLine(ROW.name, string.format("%s+%d", ROW.flag, ROW.amount), team)
			end
		end
	end
end

-- the orders

---@class StrategyOrder
---@field kind string antiair, bigProject, intrusion, sweep, raid, bomb, lrpc, defence
---@field level string urgent, high, normal or hold
---@field x number?
---@field z number?
---@field since integer the frame it was given
---@field given integer the frame of its place: since, or the last event of its key that moved it
---@field expires integer? the frame it expires (expire): nil until the team has who carries it out, or without a place
---@field taken boolean? who carries it out took it (Taken): it does not expire
---@field key string one order of a key at a time, for a team (for the alliance, the big projects)
---@field why string the row of the reactions that gave it
---@field size string? of antiair: light or heavy
---@field type string? of defence: antiair, shield, naval or ground
---@field project string? of bigProject: antinuke, lrpc, experimental, nuke

function StrategyAM:reactLine(why, effect, team)
	if DebugGM.LINES.strategy then
		spEcho(string.format("[SGO strategy] react %s -> %s team %d", why, effect, team))
	end
end

function StrategyAM:openOrder(team, key, alliance) --the open order of the key of the team (of the alliance); nil if none
	for _, other in ipairs(alliance and self.SGO_LIST or { team }) do
		for _, ORDER in ipairs(self.ORDERS[other] or NONE) do
			if ORDER.key == key then
				return ORDER
			end
		end
	end
	return nil
end

function StrategyAM:isOpen(team, key, alliance)
	return self:openOrder(team, key, alliance) ~= nil
end

--an order of SPEC to its team. With one of its key open, the new place moves it (and its time to expire starts again);
--with its key in the trace (an order of it expired), none
function StrategyAM:open(SPEC, ROW)
	local team = SPEC.team
	if not team or not self.SGO[team] or not self:alive(team) then
		return
	end
	local frame = self.game:Frame()
	local OPEN = self:openOrder(team, SPEC.key, SPEC.alliance)
	if OPEN then
		if SPEC.x and (SPEC.x ~= OPEN.x or SPEC.z ~= OPEN.z) then
			OPEN.x, OPEN.z, OPEN.given, OPEN.expires = SPEC.x, SPEC.z, frame, nil
			self:orderLine("move", OPEN.key, team)
		end
		return
	end
	if Trace.Failed(self.TRACE, "order", team .. ":" .. SPEC.key, frame) then
		return
	end
	local ORDER = { since = frame, given = frame, why = ROW.name, ROW = ROW }
	for key, value in pairs(SPEC) do
		if key ~= "team" and key ~= "alliance" then
			ORDER[key] = value
		end
	end
	local LIST = self.ORDERS[team]
	LIST[#LIST + 1] = ORDER
	local detail = ORDER.size or ORDER.type or ORDER.project
	local effect = ORDER.kind .. (detail and ":" .. detail or "") .. " " .. ORDER.level
	self:reactLine(ROW.name, effect, team)
end

function StrategyAM:close(team, key)
	local LIST = self.ORDERS[team] or NONE
	for n = #LIST, 1, -1 do
		if LIST[n].key == key then
			self:orderLine("close", key, team)
			table.remove(LIST, n)
		end
	end
end

function StrategyAM:orderLine(what, key, team) --close, move, expire
	if DebugGM.LINES.strategy then
		spEcho(string.format("[SGO strategy] %s %s team %d", what, key, team))
	end
end

--the frames for the closest unit of the team that carries out the order (EXECUTORS) to be at its place, at its speed
--in a straight line; nil without one, or without a place
function StrategyAM:reachFrames(team, ORDER)
	local CATEGORIES = EXECUTORS[ORDER.kind]
	if not CATEGORIES or not ORDER.x then
		return nil
	end
	local alliesam, least = self.ai.alliesam, nil ---@type table, number?
	for _, category in ipairs(CATEGORIES) do
		for _, CARD in ipairs(alliesam:List(team, category)) do
			local UNIT = CARD.UNIT
			if (UNIT.speed or 0) > 0 and CARD.x and (category ~= "attack" or UNIT.raider) then
				local frames = Toolbox.Distance(CARD.x, CARD.z, ORDER.x, ORDER.z) / UNIT.speed * Toolbox.SECOND
				if not least or frames < least then
					least = frames
				end
			end
		end
	end
	return least
end

--the orders with a place that none took in the time for who carries them out to be there: closed, in the trace for as
--long again
function StrategyAM:expire(frame)
	for _, team in ipairs(self.SGO_LIST) do
		local LIST = self.ORDERS[team]
		for n = #LIST, 1, -1 do
			local ORDER = LIST[n]
			if ORDER and not ORDER.taken then
				if not ORDER.expires then
					local frames = self:reachFrames(team, ORDER)
					ORDER.expires = frames and ORDER.given + math.ceil(frames) or nil
				end
				if ORDER.expires and frame >= ORDER.expires then
					Trace.Fail(self.TRACE, "order", team .. ":" .. ORDER.key, frame + ORDER.expires - ORDER.given)
					self:orderLine("expire", ORDER.key, team)
					table.remove(LIST, n)
				end
			end
		end
	end
end

function StrategyAM:closeDone() --the orders whose row says they are done
	for _, team in ipairs(self.SGO_LIST) do
		local LIST = self.ORDERS[team]
		for n = #LIST, 1, -1 do
			local ORDER = LIST[n]
			if ORDER.ROW.done and ORDER.ROW.done(self, ORDER) then
				self:close(team, ORDER.key)
			end
		end
	end
end

-- the big projects: one at a time for the alliance, with its energy high and the metal held; the antinuke out of turn

local BIG_ROW = {
	name = "bigProject",
	done = function(strategy, ORDER) --placed: one more of its kind than when it was given
		return strategy:AllianceBig(ORDER.project) > ORDER.had
	end,
}

function StrategyAM:bigProjects()
	if self:anyBigOpen() then
		return
	end
	local energy, held = 0, 0 ---@type number, number
	for _, team in ipairs(self.ALLY_LIST) do
		local CARD = self.ai.alliesam:Player(team)
		if CARD and self:alive(team) then
			energy = energy + CARD.energy
			held = self.SGO[team] and math.max(held, CARD.metalHeld or 0) or held
		end
	end
	if Players.TierOf(energy) < BIG_TIER or held < BIG_HELD then
		return
	end
	local project, fewest = nil, math.huge
	for _, kind in ipairs(BIG_PROJECTS) do
		if self:AllianceBig(kind) < fewest then
			project, fewest = kind, self:AllianceBig(kind)
		end
	end
	local SPEC = { team = self:BigProjectTeam(), kind = "bigProject", project = project, level = "normal" }
	SPEC.key, SPEC.alliance, SPEC.had = "bigProject:" .. project, true, fewest
	self:open(SPEC, BIG_ROW)
end

function StrategyAM:anyBigOpen()
	for _, team in ipairs(self.SGO_LIST) do
		for _, ORDER in ipairs(self.ORDERS[team]) do
			if ORDER.kind == "bigProject" then
				return true
			end
		end
	end
	return false
end

-- what the rows of the reactions ask

function StrategyAM:Frame()
	return self.game:Frame()
end

function StrategyAM:LastAir() --the frame an enemy plane was last seen (EnemyAM)
	return self.ai.enemyam:LastAir()
end

function StrategyAM:IsSGO(team)
	return team ~= nil and self.SGO[team] == true and self:alive(team)
end

function StrategyAM:BaseFlag(team, flag)
	return self.BASE[team] and self.BASE[team][flag] or 0
end

function StrategyAM:AllianceHasAir() --a team of SGO with air, or an ally with a lab of planes
	for _, team in ipairs(self.SGO_LIST) do
		if self:alive(team) and (self.FLAGS[team] and self.FLAGS[team].air or 0) > 0 then
			return true
		end
	end
	return self:airCovered()
end

--the team of SGO alive closest to x, z; without them, the closest to the enemy it faces. Nil without teams of SGO
function StrategyAM:Exposed(x, z)
	local best, bestDistance = nil, math.huge ---@type integer?, number
	for _, team in ipairs(self.SGO_LIST) do
		local START, LANE = self.STARTS[team], self.LANES[team]
		local d = math.huge
		if x and START then
			d = Toolbox.Distance(START.x, START.z, x, z)
		elseif not x and LANE then
			d = LANE.distance
		end
		if self:alive(team) and (d < bestDistance or not best) then
			best, bestDistance = team, d
		end
	end
	return best
end

function StrategyAM:BigProjectTeam() --the team of SGO alive with eco, else the farthest from its enemy
	local best, bestEco, bestDistance = nil, 0, -1 ---@type integer?, integer, number
	for _, team in ipairs(self.SGO_LIST) do
		if self:alive(team) then
			local eco = self.FLAGS[team] and self.FLAGS[team].eco or 0
			local LANE = self.LANES[team]
			local d = LANE and LANE.distance or 0
			if eco > bestEco or (eco == bestEco and d > bestDistance) then
				best, bestEco, bestDistance = team, eco, d
			end
		end
	end
	return best
end

function StrategyAM:AllianceBig(kind) --the big projects of a kind of the alliance known and alive
	local count = 0
	for _, team in ipairs(self.ALLY_LIST) do
		local CARD = self.ai.alliesam:Player(team)
		count = count + (CARD and CARD.BIG[kind] or 0)
	end
	return count
end

function StrategyAM:DefenceType(name)
	return StrategyReactions.DefenceType(name and self.ai.armygm.UNITS[name])
end

function StrategyAM:TiersBehind(team) --the tiers of energy of the best enemy alive over ours; nil if not compared
	local best = 0
	for _, enemy in ipairs(self.ENEMY_LIST) do
		if self:alive(enemy) then
			best = math.max(best, self.ai.enemyam:EnergyTier(enemy) or 0)
		end
	end
	return Players.TierDifference(best, self.ai.alliesam:EnergyTier(team))
end

function StrategyAM:EnemyHas(class) --an enemy alive showed a unit of the class
	for _, enemy in ipairs(self.ENEMY_LIST) do
		local CARD = self.ai.enemyam:Player(enemy)
		if CARD and self:alive(enemy) and CARD.CLASSES[class] then
			return true
		end
	end
	return false
end

function StrategyAM:Level(team)
	local CARD = self.ai.alliesam:Player(team)
	return CARD and CARD.level or 1
end

function StrategyAM:EnemyLevel() --the highest of the enemies alive
	local level = 1
	for _, enemy in ipairs(self.ENEMY_LIST) do
		local CARD = self.ai.enemyam:Player(enemy)
		if CARD and self:alive(enemy) then
			level = math.max(level, CARD.level)
		end
	end
	return level
end

--how to hit a concentration of the enemy economy at x, z: raid by land if it is close to one of our starts; else bomb
--if a team of SGO has air (and BOMBS); else a long range cannon if one of level 2 has it in range; else raid all the
--same. The kind and the team
function StrategyAM:ClusterAnswer(x, z)
	local close = self:Exposed(x, z)
	local START = close and self.STARTS[close]
	local d = START and Toolbox.Distance(START.x, START.z, x, z) or 0 ---@type number
	local grid = self.ai.gridgm
	if d <= StrategyReactions.RAID_DISTANCE * Toolbox.Distance(0, 0, grid.elmoMapSizeX, grid.elmoMapSizeZ) then
		return "raid", close
	end
	local airTeam, air = nil, 0 ---@type integer?, integer
	for _, team in ipairs(self.SGO_LIST) do
		local flag = self:alive(team) and self.FLAGS[team] and self.FLAGS[team].air or 0
		if flag > air then
			airTeam, air = team, flag
		end
	end
	if airTeam and BOMBS then
		return "bomb", airTeam
	end
	if close and self:Level(close) >= 2 and d <= self:lrpcRange() then
		return "lrpc", close
	end
	return "raid", close
end

function StrategyAM:lrpcRange() --the shortest of the long range plasma cannons, once
	if not self.LRPC_RANGE then
		local range = 0
		for _, UNIT in pairs(self.ai.armygm.UNITS) do
			if UNIT.isLRPC and UNIT.maxRange > 0 then
				range = range == 0 and UNIT.maxRange or math.min(range, UNIT.maxRange)
			end
		end
		self.LRPC_RANGE = range
	end
	return self.LRPC_RANGE
end

function StrategyAM:ClusterAt(zone) --a concentration of the enemy economy is in the zone
	for _, CLUSTER in ipairs(self.ai.enemyam:EcoClusters()) do
		if CLUSTER.zone == zone then
			return true
		end
	end
	return false
end

-- what the teams read

---@return table<string, integer>? flags the flags of a team of SGO: front, air, eco, water, generalist. Read only
function StrategyAM:Flags(team)
	return self.FLAGS[team]
end

---@return StrategyLane? lane of a team of the alliance alive, nil without enemies or a start. Read only
function StrategyAM:Lane(team)
	return self.LANES[team]
end

---@return StrategyOrder[] orders the open orders of a team of SGO, oldest first. Read only
function StrategyAM:Orders(team)
	return self.ORDERS[team] or {}
end

---@return integer version of the flags of a team of SGO: one more at every change, 0 before the first
function StrategyAM:FlagsVersion(team)
	return self.VERSION[team] or 0
end

--the team of SGO did the order of the key (its building finished, or its units): it is closed, with its line
function StrategyAM:Close(team, key)
	self:close(team, key)
end

--who carries out the order of the key of the team took it (a builder goes, a squad has it as its goal): it does not
--expire
function StrategyAM:Taken(team, key)
	local ORDER = self:openOrder(team, key)
	if ORDER then
		ORDER.taken = true
	end
end

---@return integer? team the enemy team a team of the alliance faces
---@return number? x of its start
---@return number? z
function StrategyAM:Facing(team)
	local LANE = self.LANES[team]
	if not LANE then
		return nil
	end
	local START = self.STARTS[LANE.facing]
	if START then
		return LANE.facing, START.x, START.z
	end
end

--how much a team of the alliance concentrates its attacks, 0 to 1: few targets at once with 1, many with 0 (the user,
--9 December 2026: a squad is a risk with many fronts, an advantage once it is decided where to break through). From
--its start, the directions of the enemies alive (the length of the mean of the unit vectors to their starts: 1 all on
--one side, 0 all round) over the alliances of the enemy alive (a free for all has more fronts); NO_LANE of it without a
--lane; over 1 + THREATENED for every open order of defence of the team (our things hit by an attacker); BIG_TARGET at
--least with an open raid of a concentration of the enemy economy. 0 without a start or enemies
---@return number concentration
function StrategyAM:Concentration(team)
	local START = self.STARTS[team]
	if not START then
		return 0
	end
	local sumX, sumZ, count, alliances = 0, 0, 0, 0 ---@type number, number, integer, integer
	local ENEMY_LIST = self.ENEMY_LIST
	for n, enemy in ipairs(ENEMY_LIST) do
		local ENEMY = self:alive(enemy) and self.STARTS[enemy]
		if ENEMY then
			local d = Toolbox.Distance(ENEMY.x, ENEMY.z, START.x, START.z)
			if d > 0 then
				sumX, sumZ, count = sumX + (ENEMY.x - START.x) / d, sumZ + (ENEMY.z - START.z) / d, count + 1
			end
			local ally, first = self:allyOf(enemy), true
			for k = 1, n - 1 do --the first enemy alive of its alliance counts it
				local OTHER = ENEMY_LIST[k]
				if self:alive(OTHER) and self.STARTS[OTHER] and self:allyOf(OTHER) == ally then
					first = false
					break
				end
			end
			alliances = alliances + (first and 1 or 0)
		end
	end
	if count == 0 then
		return 0
	end
	local concentration = math.sqrt(sumX * sumX + sumZ * sumZ) / count / alliances
	if not self.LANES[team] then
		concentration = concentration * NO_LANE
	end
	local raid = false
	for _, ORDER in ipairs(self.ORDERS[team] or NONE) do
		if ORDER.kind == "defence" then
			concentration = concentration / (1 + THREATENED)
		elseif ORDER.kind == "raid" then
			raid = true
		end
	end
	return raid and math.max(concentration, BIG_TARGET) or concentration
end

-- debug drawing: the lanes in a colour for every team, the flags over the starts of the teams of SGO

local COLOURS = Toolbox.COLOURS
local CYCLE = { COLOURS.yellow, COLOURS.aqua, COLOURS.purple, COLOURS.white, COLOURS.green, COLOURS.blue }

function StrategyAM:DrawDebug()
	self.redraw = false
	if not DebugGM.Clear(self) then
		return
	end
	for n, team in ipairs(self.ALLY_LIST) do
		local LANE, colour = self.LANES[team], CYCLE[(n - 1) % #CYCLE + 1]
		if LANE then
			local label = string.format("team %d %s", team, LANE.kind)
			self.map:DrawLine({ x = LANE.x1, z = LANE.z1 }, { x = LANE.x2, z = LANE.z2 }, colour, label, false, CHANNEL)
		end
		local START, FLAGS = self.STARTS[team], self.FLAGS[team]
		if START and FLAGS and self:alive(team) then
			self.map:DrawPoint({ x = START.x, z = START.z }, colour, self:flagsText(FLAGS), CHANNEL)
		end
	end
end
