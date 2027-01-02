shard_include("toolbox")
shard_include("debug_gm")
shard_include("order_queue")
shard_include("air_switch")

--the air of the team (order 146: a module of its own; its units are AirB): the planes of the enemy in sight, the
--antiair of the enemy, the air of the team (order 77, pandaro): the modes, the rally point, what the lab of planes
--makes, the patrol of the line of the fighters (the strike of the hidden mode is in air_bomb.lua). The kinds of
--planes (AirKind, from the categories of ArmyGM): fighter (they shoot planes only), bomber (they hit the ground as they
--pass), gunship (the other armed planes of the ground: they make a squad of MilitaryTM); the others (scouts, transports,
--torpedoers, drones) are none.
--The patrol of the line (the line mode): the fighters PATROL along a path of one point a point of our line (TacticTM:
--Line, the section of the team; ORDER_RECORDS at most, evenly), in a loop. Every point is moved toward the middle of our
--base (AlliesAM:Base, its cell) by half the longest range on the air of the antiair the enemy can have (LINE_AA
--of its sides: the T1 one and the flak, from the data); then LINE_STEP more at a time while the antiair of the enemy
--(EnemyAM, layer A, with what hit our units unseen: EnemyAM:HitAt) reaches a fighter there, the base at most. Looked at
--every AIR_LOOK_FRAMES; given again only when a point changed. The black box: a line airline a minute
--With AirSwitch.ON (order 147, pandaro) no modes, no strike and no patrol: the fighters intercept from the rally point, and
--how many they are is another count (air_hunt.lua)
AirTM = class(Module)

--TEMPORARY: the numbers of the air. Metal as EnemyAM counts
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
local AIR_LOOK_FRAMES = 90 --@tune 45 180 frames between two looks of the air (the mode, the rally point, the strike, the line)
--order 77 (pandaro): the group of the hidden mode, by kind (PlaneKind)
local GROUP = { fighter = 10, scout = 1, bomber = 10 } ---@type table<string, integer>
AirTM.GROUP = GROUP
--order 77 (pandaro): the antiair of the enemy that the line of the fighters keeps from, by side: the T1 one, the flak
local LINE_AA = { arm = { "armrl", "armflak" }, cor = { "corrl", "corflak" }, leg = { "legrl", "legflak" } }
local LINE_STEP = 64 --@tune 32 256 elmos a point of the line steps back at a time while the antiair reaches it
local MINUTE = 1800 --frames between two lines airline

--the trace of the failures (SGO 3, task 4): kind -> unit ID of a target -> what failed there. bomb: a target whose
--bombers retreated, died or did not arrive (air_bomb.lua)
local TRACE_KINDS = { "bomb" }
--a failure holds against a squad with less than FORCE_AGAIN times the force that failed (the user: unless something
--changes: the force, or what is known of the target)
local FORCE_AGAIN = 2 --@tune 1.5 3

local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt
local mathMax = math.max
local mathMin = math.min
local mathFloor = math.floor
local HUGE = math.huge

--the categories of ArmyGM of the planes and their kind of the air
---@type table<string, string>
local AIR_KINDS = { fighter = "fighter", bomber = "bomber", gunship = "gunship" }

--the kind of a plane: fighter, bomber (that hits the ground: a bomber with no damage there is none), gunship; nil else
function AirTM.AirKind(UNIT)
	if UNIT.mtype ~= "air" then
		return nil
	end
	local kind = AIR_KINDS[UNIT.category]
	if kind == "bomber" and (UNIT.DPS and UNIT.DPS.G or 0) <= 0 then
		return nil
	end
	return kind
end

function AirTM:Name()
	return "AirTM"
end

function AirTM:internalName()
	return "airtm"
end

function AirTM:Scope()
	return "team"
end

function AirTM:Init()
	self.teamId = self.ai.id ---@type integer
	self.aaWant, self.aaWantFrame = 0, -HUGE ---@type number, number of AAWant
	self.aaLine = 0 ---@type number the threat of the air at the last line aa
	self.airStopGo, self.airStopFrame = 1, -HUGE ---@type number, number of AirGo: its value, when
	self.airStopLine = 1 ---@type number the value at the last line airstop
	---@type table<string, table<integer, table?>> the trace of the failures: kind -> target -> till, force, known, lost, WHO
	self.FAILED = {}
	for _, kind in ipairs(TRACE_KINDS) do
		self.FAILED[kind] = {}
	end
	self.nextForget = Toolbox.MINUTE ---@type integer the next sweep of the trace
	self.nextLine = Toolbox.MINUTE ---@type integer the next line air of the black box
	self.bombs, self.bombed = 0, 0 ---@type integer, integer the strikes, and their targets killed (order 77, air_bomb.lua)
	self:initAir()
	self:initBombs()
	self:initHunt()
end

--its turn: the look of the air, the failures past their frame, of every kind, once a minute, the line air of the black box
function AirTM:Update()
	local frame = spGetGameFrame()
	self:turnAir(frame)
	if AirSwitch.ON then
		self:turnHunt(frame)
	end
	if frame >= self.nextForget then
		self.nextForget = frame + Toolbox.MINUTE
		for _, kind in ipairs(TRACE_KINDS) do
			self:forgetFailed(kind, frame)
		end
	end
	if DebugGM.BLACKBOX and frame >= self.nextLine then
		self.nextLine = self.nextLine + Toolbox.MINUTE
		DebugGM.BB(frame, self.teamId, "air", self:AirText())
		if AirSwitch.ON then
			DebugGM.BB(frame, self.teamId, "fighters", self:fightersText())
		end
	end
end

--a unit dies, of any team; the black box only: an enemy is killed for the strike near it
function AirTM:UnitDead(unit)
	if DebugGM.BLACKBOX then
		local UNIT, metal, x, z = self.ai.enemyam:DeadWorth(unit)
		if UNIT then
			self:StrikeKilled(metal, x, z)
		end
	end
end

-- the trace of the failures (TRACE_KINDS)

--a failure of kind on the target id at frame, that holds for frames: force (of the squad that failed; nil or 0: against
--any force), known (what was known of the target: another value lets a squad try again; nil: not looked at), lost (the
--metal it cost). A failure on a target that still holds adds to it: the latest frame, the most force, the metal lost
function AirTM:Fail(kind, id, frame, frames, force, known, lost)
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
function AirTM:Failed(kind, id, frame, force, known)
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
function AirTM:FailedCost(kind, id, frame)
	local RECORD = self.FAILED[kind][id]
	if RECORD and frame < RECORD.till then
		return RECORD.lost
	end
	return 0
end

function AirTM:forgetFailed(kind, frame) --every failure of kind past its frame is removed
	local TRACE = self.FAILED[kind]
	for id, RECORD in pairs(TRACE) do
		if frame >= RECORD.till then
			TRACE[id] = nil
		end
	end
end

-- what LabsTM asks

--the metal of the mobile antiair wanted (order 63, pandaro): AA_PART of the threat of the air (EnemyAM:GunshipMetal), held
--between AA_LEAST and AA_MOST of the metal of our army of the ground (AlliesAM: the army, alive or in a lab, without its
--planes); 0 without a gunship of the enemy seen. An armed drone is one of them (D95-35), but calls for no tower
--(EnemyAM:AirThreat). Again every AA_LOOK_FRAMES; a line aa at every change of the threat of a tenth (or from or to 0)
function AirTM:AAWant()
	local frame = spGetGameFrame()
	if frame - self.aaWantFrame < AA_LOOK_FRAMES then
		return self.aaWant
	end
	local alliesam = self.ai.alliesam ---@type table
	local threat = self.ai.enemyam:GunshipMetal() ---@type number
	local _, army = alliesam:ArmyMetal(self.teamId, 0)
	local ground = mathMax(0, army - alliesam:AirMetal(self.teamId))
	local want = threat > 0 and mathMax(AA_LEAST * ground, math.min(AA_PART * threat, AA_MOST * ground)) or 0
	self.aaWant, self.aaWantFrame = want, frame
	local last = self.aaLine
	if (threat > 0) ~= (last > 0) or last > 0 and math.abs(threat - last) >= AA_LINE_STEP * last then
		self.aaLine = threat
		if DebugGM.BLACKBOX then
			local text = string.format(
				"threat=%d want=%d have=%d ground=%d",
				threat,
				want,
				alliesam:AntiairMetal(self.teamId),
				ground
			)
			DebugGM.BB(frame, self.teamId, "aa", text)
		end
	end
	return want
end

--the air goes (1) or stops (0) (T81, as aa_threat of BARb): the antiair of the enemy (EnemyAM:Antiair, the metal of
--its antiair seen and remembered) over the metal of our planes (AlliesAM:AirMetal, at least AIR_STOP_LEAST):
--1 up to AIR_STOP_FROM, 0 from AIR_STOP_TO, a line between; the planes are made again as the ratio falls. At 0
--AirWant asks for no plane. Every AIR_STOP_FRAMES
function AirTM:AirGo()
	local frame = spGetGameFrame()
	if frame - self.airStopFrame >= AIR_STOP_FRAMES then
		self.airStopGo, self.airStopFrame = self:airStop(false), frame
	end
	return self.airStopGo
end

--the count of AirGo as it is now, and the antiair of the enemy; forLine: for the black box (EnemyAM:Antiair). A line
--airstop at every change of AIR_STOP_STEP
function AirTM:airStop(forLine)
	local antiair = self.ai.enemyam:Antiair(forLine) ---@type number
	local air = self.ai.alliesam:AirMetal(self.teamId)
	local ratio = antiair / mathMax(air, AIR_STOP_LEAST)
	local go = mathMax(0, math.min(1, (AIR_STOP_TO - ratio) / (AIR_STOP_TO - AIR_STOP_FROM)))
	local changed = math.abs(go - self.airStopLine) >= AIR_STOP_STEP or go ~= self.airStopLine and (go == 0 or go == 1)
	if changed then
		self.airStopLine = go
		if DebugGM.BLACKBOX then
			local text = string.format("go=%.2f antiair=%d air=%d ratio=%.2f", go, antiair, air, ratio)
			DebugGM.BB(spGetGameFrame(), self.teamId, "airstop", text)
		end
	end
	return go, antiair
end

--the line air of the black box, every minute (T81): our planes of the army by kind (alive or in a lab) and their metal,
--the scouts of the air and the radar planes, the metal of the planes of the enemy in sight (EnemyAM) and of its antiair
--(airStop), what AirGo would say now, the last AAWant that a lab asked (0 if none did), our mobile antiair (its metal)
--and our towers that hit planes, the strikes (order 77) and their targets killed
function AirTM:AirText()
	local labstm, alliesam, DEFS = self.ai.labstm, self.ai.alliesam, self.ai.armygm.DEFS ---@type table, table, table
	local fighters, bombers, gunships = 0, 0, 0
	for defId, metal in pairs(alliesam:ArmyByUnit(self.teamId)) do
		local UNIT = DEFS[defId] ---@type table?
		local kind = UNIT and AirTM.AirKind(UNIT)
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
	for _, TOWER in ipairs(alliesam:List(self.teamId, "turret")) do
		towers = towers + (TOWER.UNIT.RANGE.A > 0 and 1 or 0)
	end
	local go, antiair = self:airStop(true)
	return string.format(
		"fighters=%d bombers=%d gunships=%d air_metal=%d air_scouts=%d radar_planes=%d enemy_air=%d enemy_aa=%d"
			.. " go=%.2f aa_want=%d aa_mobile=%d aa_towers=%d bombs=%d bombed=%d",
		fighters,
		bombers,
		gunships,
		alliesam:AirMetal(self.teamId),
		labstm:Scouts("air"),
		labstm:Scouts("radar"),
		self.ai.enemyam:AirMetal(),
		antiair,
		go,
		self.aaWant,
		alliesam:AntiairMetal(self.teamId),
		towers,
		self.bombs,
		self.bombed
	)
end

-- the air of the team (order 77, pandaro): the fighters, the bombers and the scouts of the air make no squad. Two modes: hidden while no threat of the air is seen (EnemyAM:AirThreat: a plane, or a lab
-- of planes finished or under way); line from the first one seen, for good (a line airmode at the change). Hidden: the
-- lab of planes makes GROUP (10 fighters, 1 scout, 10 bombers) and stops; line: only fighters. With AirGo at 0 it
-- makes none (the stop of the air). All our planes wait at the rally point: of the cells on the edge of the map, the
-- one farthest from the enemy known closest to it (the cells of its mobile units and of its buildings, EnemyAM, and the
-- bases of the enemy teams alive); looked at every AIR_LOOK_FRAMES, moved only to a farther one

--the kind of a plane of ours: fighter, bomber (AirTM.AirKind), scout (a scout of the air: of a lot of scouts);
--nil else
function AirTM.PlaneKind(behaviour)
	local UNIT = behaviour.UNIT
	if UNIT.mtype ~= "air" then
		return nil
	elseif behaviour.isScout then
		return "scout"
	end
	local kind = AirTM.AirKind(UNIT)
	return (kind == "fighter" or kind == "bomber") and kind or nil
end

function AirTM:initAir()
	self.PLANES = {} ---@type table[] the AirB of our planes, in a row
	self.airMode = "" ---@type string hidden or line; "" before the first look
	self.rallyX, self.rallyZ = nil, nil ---@type number?, number? the rally point of the planes
	self.airLook = -AIR_LOOK_FRAMES ---@type integer the frame of the last look of the air
	self.FOES = {} ---@type number[] x, z of the enemy known, in a row (knownFoes)
	self.foeCount = 0 ---@type integer
	--the patrol of the line: its points, the retreat of each past airBack, how many; the line queue (PATROL on each);
	--airBack, how many times it was given, the frame of the last line airline
	self.AIR_LINE_X, self.AIR_LINE_Z, self.AIR_LINE_EXTRA, self.airLineCount = {}, {}, {}, 0 ---@type number[], number[], number[], integer
	self.AIR_LINE_CMDS, self.AIR_LINE_PARAMS, self.AIR_LINE_OPTS = {}, {}, {} ---@type integer[], table[], integer[]
	self.airBack, self.airLineGiven, self.airLineMinute = 0, 0, -HUGE ---@type number, integer, number
end

function AirTM:Add(plane) --it is there: in the group, and where the mode wants it
	local PLANES = self.PLANES
	PLANES[#PLANES + 1] = plane
	if not AirSwitch.ON then
		self:AirMode()
	end
	self:toRally(plane)
end

function AirTM:AirIdle(plane) --it has nothing more to do (AirB:Idle): a bomber of a strike did its run
	plane.airIdle, plane.airIdleFrame = true, spGetGameFrame()
end

function AirTM:Remove(plane) --it is dead
	self:strikeLost(plane)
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
function AirTM:AirMode()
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
		if mode == "line" and self.STRIKE.on then --the bombers left go back to the rally point, and wait
			self:endStrike(spGetGameFrame(), "line")
		end
	end
	return mode
end

--our planes by kind, alive or in a lab: fighters, bombers (AlliesAM, the army by its metal), scouts (of the air
--and radar planes, ordered too: LabsTM)
function AirTM:AirMade()
	local labstm, alliesam, DEFS = self.ai.labstm, self.ai.alliesam, self.ai.armygm.DEFS ---@type table, table, table
	local fighters, bombers = 0, 0
	for defId, metal in pairs(alliesam:ArmyByUnit(self.teamId)) do
		local UNIT = DEFS[defId] ---@type table?
		local kind = UNIT and UNIT.metalCost > 0 and AirTM.AirKind(UNIT)
		if kind == "fighter" then
			fighters = fighters + math.floor(metal / UNIT.metalCost + 0.5)
		elseif kind == "bomber" then
			bombers = bombers + math.floor(metal / UNIT.metalCost + 0.5)
		end
	end
	return fighters, bombers, labstm:Scouts("air") + labstm:Scouts("radar")
end

--the kind of plane that a lab of planes makes now: hidden, the first of GROUP that we have fewer of (fighters, the
--scout, bombers), nil with all of them; line, a fighter; nil with AirGo at 0. With AirSwitch.ON fighters alone, as many as FightersDue says
function AirTM:AirWant()
	if AirSwitch.ON then
		return self:FightersDue() and "fighter" or nil
	elseif self:AirGo() <= 0 then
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

--the look of the air, every AIR_LOOK_FRAMES with planes: the mode, the rally point (the planes there go to the new one);
--hidden, the strike (air_bomb.lua): over, or a new one; line, the patrol of the line of the fighters
function AirTM:turnAir(frame)
	if #self.PLANES == 0 or frame - self.airLook < AIR_LOOK_FRAMES then
		return
	end
	self.airLook = frame
	local mode = AirSwitch.ON and "hunt" or self:AirMode()
	if self:lookRally() then
		for _, plane in ipairs(self.PLANES) do
			if plane.airAt == "rally" then
				self:toRally(plane)
			end
		end
	end
	if mode == "hunt" then
		return
	elseif mode == "line" then
		self:turnAirLine(frame)
	elseif self.STRIKE.on then
		local how = self:strikeOver(frame)
		if how then
			self:endStrike(frame, how)
		end
	else
		self:tryStrike(frame)
	end
end

function AirTM:toRally(plane) --MOVE to the rally point, never dropped
	if not self.rallyX then
		self:lookRally()
	end
	if self.rallyX then
		plane.airAt, plane.airIdle = "rally", false
		plane:Order(CMD.MOVE, self.rallyX, self.rallyZ, nil)
	end
end

--x, z of the enemy known in FOES: the cells of its mobile units and of its buildings (EnemyAM), the bases of the
--enemy teams alive (Players:Base)
function AirTM:knownFoes()
	local enemyam, grid = self.ai.enemyam, self.ai.gridgm ---@type table, table
	local FOES, count = self.FOES, 0
	for pass = 1, 2 do
		for _, i in ipairs(pass == 1 and enemyam.MOBILE_CELLS.LIST or enemyam.ENEMY_STATIC.LIST) do
			local POS = grid.CELLS[i].POS
			FOES[2 * count + 1], FOES[2 * count + 2], count = POS.x, POS.z, count + 1
		end
	end
	for team in pairs(enemyam.STARTS) do
		if not enemyam.DEAD[team] then
			local baseX, baseZ = enemyam:Base(team)
			FOES[2 * count + 1], FOES[2 * count + 2], count = baseX, baseZ, count + 1
		end
	end
	self.foeCount = count
end

function AirTM:foeDistance(x, z) --the distance squared from x, z to the enemy of FOES closest to it; huge if none
	local FOES, least = self.FOES, HUGE
	for n = 1, self.foeCount do
		local dx, dz = FOES[2 * n - 1] - x, FOES[2 * n] - z
		least = math.min(least, dx * dx + dz * dz)
	end
	return least
end

--the rally point (see GROUP) looked at again: the cell on the edge farthest from the enemy known (knownFoes); it moves
--there only if that is farther than the rally point now. True if it moved
function AirTM:lookRally()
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

-- the patrol of the line

--the longest range on the air of the antiair that the enemy can have (LINE_AA of the sides of its teams; of all the
--sides if none is known), half
function AirTM:airLineBack()
	local enemyam, UNITS = self.ai.enemyam, self.ai.armygm.UNITS
	local PLAYERS, most, known = enemyam.PLAYERS, 0, false ---@type table?, number, boolean
	for _, team in ipairs(enemyam.ENEMY_LIST) do
		local CARD = PLAYERS and PLAYERS[team]
		local NAMES = CARD and CARD.side and LINE_AA[CARD.side]
		if NAMES then
			known = true
			for _, name in ipairs(NAMES) do
				most = mathMax(most, UNITS[name] and UNITS[name].RANGE.A or 0)
			end
		end
	end
	if not known then
		for _, NAMES in pairs(LINE_AA) do
			for _, name in ipairs(NAMES) do
				most = mathMax(most, UNITS[name] and UNITS[name].RANGE.A or 0)
			end
		end
	end
	return most / 2
end

--the point of the patrol for the point x, z of the line: back toward baseX, baseZ, then LINE_STEP more at a time while
--the antiair of the enemy reaches a plane UNIT there, the base at most; its x, z (whole) and the retreat past back
function AirTM:airLinePoint(UNIT, x, z, baseX, baseZ, back)
	local dx, dz = baseX - x, baseZ - z
	local length = mathSqrt(dx * dx + dz * dz)
	if length <= back then
		return baseX, baseZ, 0
	end
	local grid, enemyam = self.ai.gridgm, self.ai.enemyam
	local moved = back
	while moved < length do
		local i = grid:RawPosToIndex(x + dx / length * moved, z + dz / length * moved)
		if not i or enemyam:ThreatFor(UNIT, i) <= 0 then
			break
		end
		moved = mathMin(moved + LINE_STEP, length)
	end
	return mathFloor(x + dx / length * moved), mathFloor(z + dz / length * moved), moved - back
end

--the points of the patrol (airLinePoint) for a fighter UNIT: one a point of the line, ORDER_RECORDS at most taken evenly;
--the middle of the base alone without a line. Whether they changed (then the queue is made again); false without a base
function AirTM:lookAirLine(UNIT)
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	local grid = self.ai.gridgm
	local base = baseX and grid:RawPosToIndex(baseX, baseZ)
	if not base then
		return false
	end
	local POS = grid.CELLS[base].POS --its cell: the middle of the base moves with every building
	baseX, baseZ = POS.x, POS.z
	local XS, ZS, count = self.ai.tactictm:Line()
	local back = self:airLineBack()
	local n = count > 0 and mathMin(count, OrderQueue.ORDER_RECORDS) or 1
	local X, Z, EXTRA = self.AIR_LINE_X, self.AIR_LINE_Z, self.AIR_LINE_EXTRA
	local changed = n ~= self.airLineCount
	for k = 1, n do
		local x, z = baseX, baseZ
		if count > 0 then
			local m = n == 1 and 1 or 1 + mathFloor((k - 1) * (count - 1) / (n - 1) + 0.5)
			x, z = XS[m], ZS[m]
		end
		local px, pz, extra = self:airLinePoint(UNIT, x, z, baseX, baseZ, back)
		changed = changed or px ~= X[k] or pz ~= Z[k]
		X[k], Z[k], EXTRA[k] = px, pz, extra
	end
	Toolbox.ClearTail(X, n)
	Toolbox.ClearTail(Z, n)
	Toolbox.ClearTail(EXTRA, n)
	self.airLineCount, self.airBack = n, back
	if changed then
		local CMDS, PARAMS, OPTS = self.AIR_LINE_CMDS, self.AIR_LINE_PARAMS, self.AIR_LINE_OPTS
		for k = 1, n do
			local POINT = PARAMS[k] or {}
			POINT[1], POINT[2], POINT[3] = X[k], 0, Z[k]
			CMDS[k], PARAMS[k], OPTS[k] = CMD.PATROL, POINT, k == 1 and 0 or CMD.OPT_SHIFT
		end
		for k = #CMDS, n + 1, -1 do
			CMDS[k], OPTS[k] = nil, nil
		end
	end
	return changed
end

function AirTM:toAirLine(plane) --PATROL along the line, in a loop: no timeout
	plane.airAt, plane.airIdle = "line", false
	plane:GiveQueue(self.AIR_LINE_CMDS, self.AIR_LINE_PARAMS, self.AIR_LINE_OPTS, nil)
end

--the line mode, at a look of the air: the points of the patrol again; every fighter not on it, or all of them if they
--changed, takes it; the line airline once a minute
function AirTM:turnAirLine(frame)
	local UNIT ---@type table?
	for _, plane in ipairs(self.PLANES) do
		if plane.airKind == "fighter" then
			UNIT = plane.UNIT
			break
		end
	end
	if not UNIT then
		return
	end
	local changed = self:lookAirLine(UNIT)
	if self.airLineCount == 0 then
		return
	end
	self.airLineGiven = self.airLineGiven + (changed and 1 or 0)
	for _, plane in ipairs(self.PLANES) do
		if plane.airKind == "fighter" and (changed or plane.airAt ~= "line") then
			self:toAirLine(plane)
		end
	end
	if DebugGM.BLACKBOX and frame - self.airLineMinute >= MINUTE then
		self.airLineMinute = frame
		DebugGM.BB(frame, self.teamId, "airline", self:airLineText())
	end
end

--the line airline: the points, airBack, the times the patrol was given, the mean and the most retreat past airBack,
--the fighters on it, the points as x:z
function AirTM:airLineText()
	local X, Z, EXTRA, n = self.AIR_LINE_X, self.AIR_LINE_Z, self.AIR_LINE_EXTRA, self.airLineCount
	local sum, most, fighters = 0, 0, 0
	for k = 1, n do
		sum, most = sum + EXTRA[k], mathMax(most, EXTRA[k])
	end
	for _, plane in ipairs(self.PLANES) do
		fighters = fighters + (plane.airAt == "line" and 1 or 0)
	end
	local text = string.format(
		"points=%d back=%d given=%d extra_mean=%d extra_max=%d fighters=%d at=",
		n,
		self.airBack,
		self.airLineGiven,
		n > 0 and sum / n or 0,
		most,
		fighters
	)
	for k = 1, n do
		text = text .. (k > 1 and "," or "") .. X[k] .. ":" .. Z[k]
	end
	return text
end

shard_include("air_bomb")
shard_include("air_hunt")
