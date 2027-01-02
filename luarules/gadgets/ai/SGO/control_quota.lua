shard_include("toolbox")
shard_include("debug_gm")
shard_include("faction_lists")
shard_include("air_switch")

--the territory and the quotas of the alliance (order 83, pandaro: every team knows how much is due to it, not where),
--methods of ControlAM.
--The territory, the rule of the closest cell: every cell of the grid goes to the team of the closest building of the
--alliance (AlliesAM, every building of a team alive, finished or under way), or to its start while it has none (the
--start is its first building); the cell is held (Held) if that building is closer than the closest enemy building known
--(EnemyAM.STATICS, and the bases of the enemy teams alive, Players:Base: pandaro counts the buildings only; the base is
--there from the first frame, so that the enemy half is not ours before the enemy is seen). The distances are
--in a straight line from the centre of the cell, one fill from many sources on the grid (GridGM.NEIGHBOURS): every cell
--takes the source of a neighbour if it is closer, until none changes. Looked at again every Schedule.STEP frames at most,
--when asked (territoryCheck), and made again only if the sources changed (spread).
--The lane of a team (LaneCode): its cells (1, 3 on the border), and the cells of another team of the alliance that
--touch one of its (2); the border is of both (pandaro: the overlaps are wanted). The territory of a team: the cells of
--its lane that are held.
--The quota (fixed, from the start): of the cells, the cells of the map a bot reaches (MapGM.NETWORKS of QUOTA_FOOT, the
--AREA_FOOT of Advance) over the alliances at the start; of the extractors, the metal spots (EcoAM) over the
--alliances; of a team, the one of the alliance over our teams alive. What we hold: the extractors finished
--and alive, by team and in all, at every turn (lookMex); the held cells a bot reaches, each worth ours over ours plus
--theirs of the metal that may fire at its centre (MetalAt, the balance, order 50), 1 with no enemy there (contested: the
--ones with an enemy), a part of the map a step (areaStep): a cell looked at puts what it is worth, and its team, in
--place of what it was. The quotas: held over quota, by team and of the alliance, no cap; who reads them makes nothing
--again. The line quota of the black box a minute for every team of SGO here
--The armies of the two sides (Armies): the metal and the level of ours and of the enemy known, for the boldness.
--ArmyRatio: the army of a team over the one of an enemy team on average, another account than Armies, by another formula;
--ArmyShare: the same two armies, ours over both, with theirs grown by what we may not have seen (order 143, pandaro).
--The metal due (MetalDue): what the metal spots give a second, divided as the quota of the extractors
--The boldness, one for each team (BOLD): how much a team may dare, from the quotas, the armies and the cover of the map;
--made at every turn (lookBold), who reads it makes nothing again. 0 at least, no cap (order 83, pandaro: everything measured) =
--(mex + advantage + area + cover + tech) / 5: mex the quota of the extractors of the team times the one of the
--alliance over the alliances at the start, area the same of the cells (order 83, pandaro: the quotas of the team
--balanced with the ones of the alliance; Quotas; at par, our half, 0.5); advantage the metal of the armed mobile units
--of the alliance finished over it and the army of the enemy known (Armies, tech too); cover the cells in our radar or
--sight over all (ScoutedAM:Covered); tech the
--level of the armed mobile units of the alliance finished, by their metal, less the one of the enemy known (level 1
--with none), from -2 to 2 (pandaro: a T2 alone weighs little). No signal of the enemy labs (order 69, pandaro: two labs
--of a player do not fear more than one).
--The balance: who may fire at a point, of the alliance and of the enemy (MetalAt, RatioAt). There are two: of who fires at
--the ground, and of who fires in the air, for a builder that flies (AirSwitch.Flies; order 147, pandaro: danger is who can
--hit it), read only when one asks. A unit that fires at both is in both. If a builder may go there is in control_safe.lua.
--Estimate: how much our metal is worth over theirs in a fight, by force, circle and layer, with the armies of the other
--teams of the alliance there if who asks wants them; who asks keeps the result. CloserEnemies: the mobile enemies out of
--that fight that are closer to it than a point of who asks

local QUOTA_FOOT = "bot"
--order 95: the seconds ahead a builder looks (RatioAt): in them who moves comes closer. One turn of BuildersTM at least
local FLEE_AHEAD = 2 --@tune 0 6
--pandaro: the same for the commander, that leaves about 15 seconds before it would die; only of the enemies that come
--closer: one that stands still or goes away counts by its range alone (order 132)
local COMMANDER_AHEAD = 10
local REACH_FADE = 1.2 --@tune 1 1.5 pandaro: a unit may fire at a point up to its range on the ground times this (2 vetoed things reasonably near)
--the ratio of the armies (ArmyRatio): the metal added to both, so that it is about 1 while both are small
local ADVANTAGE_EVEN = 300 --@tune 150 600
local KINDS = { "STATIC", "G", "A", "S" } --the blobs of EnemyAM
local MOBILE = { "G", "A", "S" } --the mobile ones
local HUGE = math.huge
local NONE = -1 --the label of a cell with no team: team 0 is a team

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitVelocity = Spring.GetUnitVelocity

-- the balance (order 50, moved here from BuildersTM by order 83: the same count for the cells contested)

--the part of its metal a unit of range on the ground may fire at a point distance squared from it (order 50,
--pandaro): 1 within its range, then less in a straight line to 0 at range * REACH_FADE; 0 with no range
local function reachPart(range, distance)
	local far = range * REACH_FADE
	if range <= 0 or distance >= far * far then
		return 0
	elseif distance <= range * range then
		return 1
	end
	return (far - math.sqrt(distance)) / (far - range)
end
ControlAM.ReachPart = reachPart

--the arrays of the balance in B: OURS_X, OURS_Z, OURS_M, OURS_R, OURS_V (the speed, elmos a second, 0 of a tower and of
--a dot of the radar), OURS_TEAM (the team of a mobile unit, NONE of a tower), FOES_*, oursCount, foesCount; of the enemies the first
--foesMobile are the mobile ones, then up to foesMoving the ones remembered, the towers after. FOES_ID: their unit ID;
--FOES_DOT_V: FOES_V, but of a dot its speed now, if the engine gives it: for the commander, and for FoesAt with ahead;
--frame: when it was read (balance); FOES_ARMY: FOES_M for the army, 0 of a tower under way in our sight (EnemyAM:UnderWay): it does not fire yet;
--FOES_WAY_X, FOES_WAY_Z: where a mobile one goes now (0, 0: still), false if not known: for the commander
function ControlAM.NewBalance(B)
	B.OURS_X, B.OURS_Z, B.OURS_M, B.OURS_R = {}, {}, {}, {} ---@type number[], number[], number[], number[]
	B.FOES_X, B.FOES_Z, B.FOES_M, B.FOES_R = {}, {}, {}, {} ---@type number[], number[], number[], number[]
	B.OURS_V, B.FOES_V, B.FOES_DOT_V = {}, {}, {} ---@type number[], number[], number[]
	B.FOES_ARMY = {} ---@type number[]
	B.FOES_WAY_X, B.FOES_WAY_Z = {}, {} ---@type (number|false)[], (number|false)[]
	B.OURS_TEAM = {} ---@type integer[]
	B.FOES_ID = {} ---@type integer[]
	B.oursCount, B.foesCount = 0, 0 ---@type integer, integer
	B.foesMobile, B.foesMoving = 0, 0 ---@type integer, integer
	return B
end

--the units of the balance in B (NewBalance), with the modules of the alliance of ai: the mobile enemies of the ground
--known with a weapon on the ground, and the gunships and armed drones known (order 63, EnemyAM.Gunship: their range on the
--ground and their metal; not the bombers, that pass and hit only what is under them), or dots not of the air (range
--EnemyAM.UNKNOWN_RANGE); the ones remembered where they were last (order 95, EnemyAM.GoneRange); and the known enemy
--towers of the ground (order 50); the army of the ground of the alliance finished (mobile, armed on the ground, not builders) and its towers of
--the ground finished. With air, of who fires in the air, by its range there: every mobile enemy known, the planes too,
--the dots of the air, the ones remembered, the towers; and what of ours hits those: the army, the planes too, and the towers
function ControlAM.BalanceUnits(ai, B, air)
	local layer = air and "A" or "G"
	local enemyam, OX, OZ, OM, OR, ours = ai.enemyam, B.OURS_X, B.OURS_Z, B.OURS_M, B.OURS_R, 0
	local FX, FZ, FM, FR, foes = B.FOES_X, B.FOES_Z, B.FOES_M, B.FOES_R, 0
	local OV, FV, FD, FI = B.OURS_V, B.FOES_V, B.FOES_DOT_V, B.FOES_ID
	local WX, WZ, FA = B.FOES_WAY_X, B.FOES_WAY_Z, B.FOES_ARMY
	for _, ENEMY in ipairs(enemyam.LIST) do
		local UNIT = ENEMY.UNIT
		local fires = UNIT and (air or UNIT.mtype ~= "air" or EnemyAM.Gunship(UNIT) and UNIT.category ~= "bomber")
		local range = fires and UNIT.RANGE[layer] or 0
		local mobile = range > 0 and not UNIT.isImmobile
		if ENEMY.x and (mobile or not UNIT and (ENEMY.layer == "A") == (air == true)) then
			foes = foes + 1
			FX[foes], FZ[foes], FI[foes] = ENEMY.x, ENEMY.z, ENEMY.id
			FM[foes] = UNIT and UNIT.metalCost or enemyam:DotMetal(ENEMY)
			FA[foes] = FM[foes]
			FR[foes] = UNIT and range or ai.enemyam.UNKNOWN_RANGE
			FV[foes] = UNIT and UNIT.speed or 0
			local wayX, _, wayZ, speed = spGetUnitVelocity(ENEMY.id) --elmos a frame
			FD[foes] = UNIT and FV[foes] or (speed or 0) * Toolbox.SECOND
			WX[foes], WZ[foes] = wayX or false, wayZ or false
		end
	end
	B.foesMobile = foes
	for unitID, GONE in pairs(enemyam.MEMORY or {}) do
		local range = EnemyAM.GoneRange(GONE, air)
		if range > 0 then
			foes = foes + 1
			FX[foes], FZ[foes], FM[foes], FR[foes] = GONE.x, GONE.z, GONE.metal, range
			FV[foes], FI[foes] = GONE.UNIT.speed or 0, unitID
			FD[foes], FA[foes] = FV[foes], GONE.metal
			WX[foes], WZ[foes] = false, false
		end
	end
	B.foesMoving = foes
	for _, BUILDING in pairs(enemyam.STATICS or {}) do --a building seen is not in LIST
		local UNIT, POS = BUILDING.UNIT, BUILDING.POS
		if UNIT.category == "turret" and (UNIT.RANGE[layer] or 0) > 0 then
			foes = foes + 1
			FX[foes], FZ[foes], FM[foes], FR[foes] = POS.x, POS.z, UNIT.metalCost, UNIT.RANGE[layer]
			FV[foes], FD[foes], FI[foes] = 0, 0, BUILDING.id
			FA[foes] = enemyam:UnderWay(BUILDING.id) and 0 or UNIT.metalCost
			WX[foes], WZ[foes] = false, false
		end
	end
	for _, CARD in ipairs(ai.alliesam.ALL) do
		local UNIT, x, z = CARD.UNIT, nil, nil
		if CARD.finished and (UNIT.RANGE[layer] or 0) > 0 then
			if UNIT.isImmobile then
				if UNIT.category == "turret" then
					x, z = CARD.x, CARD.z
				end
			elseif not UNIT.isBuilder and (air or UNIT.mtype ~= "air") then
				x, _, z = spGetUnitPosition(CARD.id)
			end
		end
		if x then
			ours = ours + 1
			OX[ours], OZ[ours], OM[ours], OR[ours] = x, z, UNIT.metalCost, UNIT.RANGE[layer]
			OV[ours] = not UNIT.isImmobile and UNIT.speed or 0
			B.OURS_TEAM[ours] = UNIT.isImmobile and NONE or CARD.team
		end
	end
	B.oursCount, B.foesCount = ours, foes
end

--an enemy of the type UNIT, known, is in the balance (BalanceUnits), for its metalCost: it fires at the ground
function ControlAM.InBalance(UNIT)
	if (UNIT.RANGE.G or 0) <= 0 then
		return false
	elseif UNIT.isImmobile then
		return UNIT.category == "turret"
	end
	return UNIT.mtype ~= "air" or EnemyAM.Gunship(UNIT) and UNIT.category ~= "bomber"
end

--the metal of the units first to last that may fire at x, z, with their range longer by margin and by where they may be
--in ahead seconds; with WAY_X and WAY_Z (FOES_WAY_X, FOES_WAY_Z) that only if its way now brings it closer to x, z, or
--is not known
local function metalAt(XS, ZS, MS, RS, VS, first, last, x, z, margin, ahead, WAY_X, WAY_Z)
	local metal = 0
	for n = first, last do
		local reach, wayX = RS[n] + margin, WAY_X and WAY_X[n]
		if not wayX or wayX * (x - XS[n]) + WAY_Z[n] * (z - ZS[n]) > 0 then
			reach = reach + VS[n] * ahead
		end
		metal = metal + MS[n] * reachPart(reach, (XS[n] - x) ^ 2 + (ZS[n] - z) ^ 2)
	end
	return metal
end

--the units of the balance now, once a frame for all the teams that ask; with air of the one of who fires in the air
function ControlAM:balance(air)
	local frame = self.game:Frame()
	local B = air and self.BALANCE_AIR or self.BALANCE
	if B.frame ~= frame then
		B.frame = frame
		ControlAM.BalanceUnits(self.ai, B, air)
	end
	return B
end

--the metal of the enemies known that may fire at x, z (order 50); which: nil all of them; "army" all, as the army
--counts them (FOES_ARMY); "seen" not the ones remembered; "moving" not the towers; "mobile" neither. SPEEDS: FOES_V, or FOES_DOT_V. With closer, ahead only for the
--ones that come closer to x, z
local function foesAt(B, x, z, which, margin, ahead, SPEEDS, closer)
	local seen = which == "seen"
	local last = (seen or which == "mobile") and B.foesMobile or which == "moving" and B.foesMoving or B.foesCount
	local X, Z, R, V = B.FOES_X, B.FOES_Z, B.FOES_R, SPEEDS or B.FOES_V
	local M = which == "army" and B.FOES_ARMY or B.FOES_M
	local WAY_X, WAY_Z = closer and B.FOES_WAY_X, B.FOES_WAY_Z
	local metal = metalAt(X, Z, M, R, V, 1, last, x, z, margin, ahead, WAY_X, WAY_Z)
	return metal + (seen and metalAt(X, Z, M, R, V, B.foesMoving + 1, B.foesCount, x, z, margin, ahead) or 0)
end

local function oursAt(B, x, z, ahead) --and of the alliance
	return metalAt(B.OURS_X, B.OURS_Z, B.OURS_M, B.OURS_R, B.OURS_V, 1, B.oursCount, x, z, 0, ahead)
end

--who may fire at x, z: the metal of the enemies (which: see foesAt; without, army) and of ours; with no enemy there
--ours is not counted, 0: nobody weighs it alone. air: for one that flies (balance)
function ControlAM:MetalAt(x, z, which, air)
	local B = self:balance(air)
	local foes = foesAt(B, x, z, which or "army", 0, 0)
	return foes, foes > 0 and oursAt(B, x, z, 0) or 0
end

--only the enemies of MetalAt, as the army counts them (or which: see foesAt); with ahead, the ones that may be there in so
--many seconds too, a dot of the radar at the speed it has now
function ControlAM:FoesAt(x, z, ahead, which)
	local B = self:balance()
	return foesAt(B, x, z, which or "army", 0, ahead or 0, B.FOES_DOT_V)
end

--an enemy known, but the unit ID but, may fire at x, z
function ControlAM:MayFire(x, z, but)
	local B = self:balance()
	for n = 1, B.foesCount do
		local distance = Toolbox.DistanceSquared(B.FOES_X[n], B.FOES_Z[n], x, z)
		if B.FOES_ID[n] ~= but and reachPart(B.FOES_R[n], distance) > 0 then
			return true
		end
	end
	return false
end

--order 102: how the army of teamId would stand at x, z: its metal force, as if it were there, with our towers and the
--armies of the other teams that may fire there, over the enemies known that may (ahead: see FoesAt); huge with none.
--Ours and theirs too; with no enemy there ours is only force, but with whole
function ControlAM:LocalRatio(x, z, teamId, force, ahead, whole)
	local B = self:balance()
	local ours, theirs = force, self:FoesAt(x, z, ahead)
	for n = 1, (theirs > 0 or whole) and B.oursCount or 0 do
		if B.OURS_TEAM[n] ~= teamId then
			ours = ours + B.OURS_M[n] * reachPart(B.OURS_R[n], Toolbox.DistanceSquared(B.OURS_X[n], B.OURS_Z[n], x, z))
		end
	end
	return theirs > 0 and ours / theirs or HUGE, ours, theirs
end

--ours over the enemies (which: see foesAt) that may fire at x, z, nil with no enemy; with margin, elmos, the range of
--the enemies is longer by it: for one that may stand anywhere so far from x, z. Both sides as they may be in FLEE_AHEAD
--seconds, for one that leaves before the hits (order 95). With strength (Strength), for the commander: ours is that
--alone, the enemies as they may be in COMMANDER_AHEAD seconds, the ones that come closer to x, z (order 132, pandaro).
--Ours and theirs too. air: for one that flies (balance)
function ControlAM:RatioAt(x, z, which, margin, strength, air)
	local B = self:balance(air)
	local ahead, SPEEDS = strength and COMMANDER_AHEAD or FLEE_AHEAD, strength and B.FOES_DOT_V or B.FOES_V
	local foes = foesAt(B, x, z, which, margin or 0, ahead, SPEEDS, strength ~= nil)
	if foes <= 0 then
		return nil, strength, 0
	end
	local ours = strength or oursAt(B, x, z, ahead)
	return ours / foes, ours, foes
end

-- the armies

local function level(UNIT) --of a unit in the tech: 1 to 3, as Players.Facts
	return math.min(3, math.max(1, math.floor(UNIT.techLevel or 1)))
end

local function isArmy(UNIT) --a mobile unit that shoots, not a commander; an object too (EnemyAM leaves it out)
	return not UNIT.isImmobile and (UNIT.maxRange or 0) > 0 and UNIT.category ~= "commander"
end

--the armies of the two sides now (for the boldness, lookBold), counted again at every call: the advantage, the metal of
--ours (the armed mobile units of the alliance finished) over it and the army of the enemy known
--(EnemyAM:KnownMetal), 0 with none; the tech, our level by metal less the one of the enemy known (LIST and MEMORY), 1 with none
function ControlAM:Armies()
	local alliesam, enemyam = self.ai.alliesam, self.ai.enemyam
	local ours, oursLevel = 0, 0 ---@type number, number
	for _, CARD in ipairs(alliesam.ALL) do
		local UNIT = CARD.UNIT
		if CARD.finished and UNIT and isArmy(UNIT) then
			ours, oursLevel = ours + UNIT.metalCost, oursLevel + UNIT.metalCost * level(UNIT)
		end
	end
	local theirs, theirsLevel = 0, 0 ---@type number, number
	for _, ENEMY in ipairs(enemyam.LIST) do
		local UNIT = ENEMY.UNIT
		if type(UNIT) == "table" and isArmy(UNIT) then
			theirs, theirsLevel = theirs + UNIT.metalCost, theirsLevel + UNIT.metalCost * level(UNIT)
		end
	end
	for _, GONE in pairs(enemyam.MEMORY or {}) do
		local UNIT = GONE.UNIT
		theirs, theirsLevel = theirs + UNIT.metalCost, theirsLevel + UNIT.metalCost * level(UNIT)
	end
	local army = enemyam:KnownMetal()
	local oursTech = ours > 0 and oursLevel / ours or 1
	return ours + army > 0 and ours / (ours + army) or 0, oursTech - (theirs > 0 and theirsLevel / theirs or 1)
end

--in metal: the army of the team, alive or in a lab, by purpose (AlliesAM:ArmyMetal), and the one of an enemy team on
--average (EnemyAM:ArmyPerTeam, the mobile enemies that shoot, seen or guessed on the radar, and the ones seen before that
--are in its pile, without a place)
local function teamArmies(self, teamId)
	local _, ours = self.ai.alliesam:ArmyMetal(teamId, 0)
	return ours, self.ai.enemyam:ArmyPerTeam(true)
end

--the army of the team over the enemy's (teamArmies), both with ADVANTAGE_EVEN: the advantage of LabsTM
function ControlAM:ArmyRatio(teamId)
	local ours, theirs = teamArmies(self, teamId)
	return (ours + ADVANTAGE_EVEN) / (theirs + ADVANTAGE_EVEN)
end

local function shareOf(ours, theirs) --0.5 at par, and with no army on either side
	return ours + theirs > 0 and ours / (ours + theirs) or 0.5
end

--the army of the team over it and the enemy's (teamArmies), for the advanced lab. Order 143, pandaro: to the enemy's we
--add as much as ours for what we do not see: the part of the map that is dark (ScoutedAM:Covered) times the part of
--their army that we do not know (EnemyAM:Certainty). Then, for who writes it: the share without it, the cover, the
--certainty, the two armies and what is added
function ControlAM:ArmyShare(teamId)
	local ours, theirs = teamArmies(self, teamId)
	local cover, certainty = self.ai.scoutedam:Covered(), self.ai.enemyam:Certainty()
	local dark = ours * (1 - cover) * (1 - certainty)
	return shareOf(ours, theirs + dark), shareOf(ours, theirs), cover, certainty, ours, theirs, dark
end

-- the boldness

--from its signals, 0 at least; no cap (order 83, pandaro)
function ControlAM.Boldness(mex, advantage, area, cover, tech)
	return math.max(0, (mex + advantage + area + cover + tech) / 5)
end

--the signals of the team as last made (lookBold), all at 0 before: mex, advantage, area, cover, tech; the quotas mex and
--area come from (order 83)
function ControlAM:BoldOf(teamId)
	local B = self.BOLD[teamId]
	if not B then
		B = { mex = 0, advantage = 0, area = 0, cover = 0, tech = 0 }
		B.mexQ, B.areaQ, B.allyMexQ, B.allyAreaQ = 0, 0, 0, 0
		self.BOLD[teamId] = B
	end
	return B
end

--the signals of the boldness of every team of SGO here (EcoAM:isOurs); the cover and the armies, the same for all, once.
--Never without the modules they come from (some specs)
function ControlAM:lookBold()
	local ai = self.ai
	local alliesam, ecoam = ai.alliesam, ai.ecoam
	if not (alliesam and ai.enemyam and ecoam and ai.scoutedam) then
		return
	end
	local cover, alliances = ai.scoutedam:Covered(), self:Alliances()
	local advantage, tech = self:Armies()
	for _, team in ipairs(alliesam.TEAMS) do
		if ecoam:isOurs(team) then
			local B = self:BoldOf(team)
			local mexQ, areaQ, allyMexQ, allyAreaQ = self:Quotas(team)
			B.cover, B.advantage, B.tech = cover, advantage, tech
			B.mexQ, B.areaQ, B.allyMexQ, B.allyAreaQ = mexQ, areaQ, allyMexQ, allyAreaQ
			B.mex, B.area = mexQ * allyMexQ / alliances, areaQ * allyAreaQ / alliances
		end
	end
end

--the boldness of the team by its last signals; 0 before the first lookBold
function ControlAM:BoldNow(teamId)
	local B = self:BoldOf(teamId)
	return ControlAM.Boldness(B.mex, B.advantage, B.area, B.cover, B.tech)
end

-- a fight

--a fight, in metal: who asks for the estimates (Estimate) keeps it and uses it again
function ControlAM.NewFight()
	return {
		ours = 0, --the squad and our turrets
		squad = 0, --the squad
		turrets = 0, --our turrets that reach its place and hit the layer of the squad
		enemy = 0, --what of the enemy blobs in it hits that layer
		radius = 0, --its circle
		blobs = 0, --how many blobs of the enemy
		known = 0, --how many of them with units seen
		estimate = 1, --ours over enemy, huge with no enemy
	}
end

--the metal of the turrets of our alliance (AlliesAM, their places in its register) whose range on layer covers x, z, the
--place of the fight, however wide its circle is: the sight or the radar of a squad makes no turret shoot farther. The
--ones of the enemy count if they reach the circle, where our units are (InFight)
local function addTurrets(alliesam, FIGHT, x, z, layer)
	local metal = 0
	for _, TURRET in ipairs(alliesam.TURRET_LIST) do
		local range = TURRET.UNIT.RANGE[layer]
		if range > 0 and Toolbox.DistanceSquared(x, z, TURRET.x, TURRET.z) <= range * range then
			metal = metal + TURRET.UNIT.THREAT[layer]
		end
	end
	FIGHT.turrets = metal
end

--the blob is in the fight at x, z: within circle of it, the radius of the blob too, and, of a blob with buildings,
--their longest range on layer (EnemyAM, KNOWN.RANGE: decision 85, a turret that reaches us is in the fight; nil: G);
--the range of the mobile blobs does not count
function ControlAM.InFight(BLOB, x, z, circle, layer)
	local reach = circle + BLOB.radius + BLOB.KNOWN.RANGE[layer or "G"]
	return Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z) <= reach * reach
end

--the mobile blobs of the enemy that hit layer and are closer to x, z than fromX, fromZ is, but the ones in the fight
--there, of circle radius (InFight): the metal of what of them hits the layer (EnemyAM.BlobThreat), and how many
function ControlAM:CloserEnemies(layer, radius, fromX, fromZ, x, z)
	local far = Toolbox.DistanceSquared(fromX, fromZ, x, z)
	local metal, count = 0, 0
	for k = 1, #MOBILE do
		local BLOBS = self.ai.enemyam:Blobs(MOBILE[k])
		for n = 1, #BLOBS do
			local BLOB = BLOBS[n]
			local threat = EnemyAM.BlobThreat(BLOB, layer)
			local closer = threat > 0 and Toolbox.DistanceSquared(BLOB.POS.x, BLOB.POS.z, x, z) < far
			if closer and not ControlAM.InFight(BLOB, x, z, radius, layer) then
				metal, count = metal + threat, count + 1
			end
		end
	end
	return metal, count
end

--the blobs of the enemy in the fight at x, z, and TARGET wherever it is: the metal of what of them hits layer
--(EnemyAM.BlobThreat); with army, without the towers under way in our sight (YardThreat)
local function addEnemies(enemyam, FIGHT, x, z, TARGET, layer, army)
	local circle, blobs, known, metal = FIGHT.radius, 0, 0, 0
	for k = 1, #KINDS do
		local BLOBS = enemyam:Blobs(KINDS[k])
		for n = 1, #BLOBS do
			local BLOB = BLOBS[n]
			if BLOB == TARGET or ControlAM.InFight(BLOB, x, z, circle, layer) then
				blobs = blobs + 1
				known = known + (BLOB.KNOWN.count > 0 and 1 or 0)
				local yards = army and enemyam:YardThreat(BLOB, layer) or 0
				metal = metal + math.max(0, EnemyAM.BlobThreat(BLOB, layer) - yards)
			end
		end
	end
	FIGHT.blobs, FIGHT.known, FIGHT.enemy = blobs, known, metal
end

--the fight at x, z of a force of ours (metal) in layer, whose circle is radius, with TARGET, a blob of EnemyAM or nil,
--counted wherever it is: the force and our turrets whose range on the layer covers x, z, over the metal of the enemy
--blobs within the circle that hits it; huge if none. With army, an enemy tower under way in our sight weighs nothing. In
--FIGHT too (NewFight), of who asks
function ControlAM:Estimate(FIGHT, force, radius, layer, x, z, TARGET, army)
	FIGHT.radius, FIGHT.squad = radius, force
	addTurrets(self.ai.alliesam, FIGHT, x, z, layer)
	addEnemies(self.ai.enemyam, FIGHT, x, z, TARGET, layer, army)
	FIGHT.ours = FIGHT.squad + FIGHT.turrets
	FIGHT.estimate = FIGHT.enemy > 0 and FIGHT.ours / FIGHT.enemy or HUGE
	return FIGHT.estimate
end

-- the territory

function ControlAM:initQuota()
	--the closest source of the alliance and of the enemy of every cell: its distance squared, its place; the team of
	--the one of the alliance (NONE: none)
	self.OUR_D, self.OUR_X, self.OUR_Z, self.LABEL = {}, {}, {}, {} ---@type number[], number[], number[], integer[]
	self.ENEMY_D, self.ENEMY_X, self.ENEMY_Z = {}, {}, {} ---@type number[], number[], number[]
	self.FILL = {} ---@type integer[] the queue of the fill
	--the sources of the two sides at the last look, i, x, z and team of each in a row (source): count of these numbers, -1
	--before the first look; at, changed: of the look under way
	self.OUR_SOURCES = { count = -1, at = 0, changed = false } ---@type table
	self.ENEMY_SOURCES = { count = -1, at = 0, changed = false } ---@type table
	self.HELD = {} ---@type boolean[] cell -> it is held
	self.LANE_CODE = {} ---@type table<integer, integer[]> team -> cell -> 0 out, 1 its, 2 of another on its border, 3 its on the border
	self.laneVersion = 0 ---@type integer another number when the territory is made again (lanes)
	self.TEAM_CELLS, self.TEAM_BORDER = {}, {} ---@type table<integer, integer>, table<integer, integer> held, of a bot
	self.HOLD_MEX, self.HOLD_AREA = {}, {} ---@type table<integer, number>, table<integer, number> team -> held
	self.AREA_TEAM = {} ---@type (integer|false)[] cell -> the team it counts for in HOLD_AREA, false for none
	self.AREA_VALUE = {} ---@type number[] cell -> what it is worth there
	self.areaPlace = nil ---@type integer? the last cell looked at by areaStep, nil before the first step
	self.territoryFrame = nil ---@type integer? the frame it was made
	self.alliances = nil ---@type integer? at the start, once asked
	self.footCells = nil ---@type integer? the cells a bot reaches, once asked
	self.metalSpots = nil ---@type integer? the spots with metal, not the geothermals, once asked
	self.spotIncome = nil ---@type number? the metal a second of all the spots with extractors of level 1, once asked
	self.quotaLineFrame = -HUGE ---@type number of the last lines quota
	self.allyMex, self.allyArea = 0, 0 ---@type number, number held by the alliance
	self.BALANCE = ControlAM.NewBalance({}) ---@type table the units of the balance (balance), read at its frame
	self.BALANCE_AIR = ControlAM.NewBalance({}) ---@type table the same, of who fires in the air
	self.BOLD = {} ---@type table<integer, table> team -> the signals of its boldness (BoldOf)
end

local function seed(D, SX, SZ, LABEL, i, x, z, label, POS) --x, z the source of the cell i if it is the closest
	local d = (POS.x - x) ^ 2 + (POS.z - z) ^ 2
	if d < D[i] then
		D[i], SX[i], SZ[i] = d, x, z
		if LABEL then
			LABEL[i] = label
		end
	end
end

local function source(SOURCES, i, x, z, label) --the next one of the look
	local n = SOURCES.at
	if SOURCES[n + 1] ~= i or SOURCES[n + 2] ~= x or SOURCES[n + 3] ~= z or SOURCES[n + 4] ~= label then
		SOURCES[n + 1], SOURCES[n + 2], SOURCES[n + 3], SOURCES[n + 4] = i, x, z, label
		SOURCES.changed = true
	end
	SOURCES.at = n + 4
end

--the fill from the sources seeded: a cell takes the source of a neighbour if it is closer, until none changes
function ControlAM:fill(D, SX, SZ, LABEL)
	local grid = self.ai.gridgm
	local CELLS, NEIGHBOURS, QUEUE = grid.CELLS, grid.NEIGHBOURS, self.FILL
	local n = 0
	for i = 1, grid.gridArea do
		if D[i] < HUGE then
			n = n + 1
			QUEUE[n] = i
		end
	end
	local head = 1
	while head <= n do
		local i = QUEUE[head]
		local x, z, list = SX[i], SZ[i], NEIGHBOURS[i]
		for k = 1, #list do
			local j = list[k]
			local POS = CELLS[j].POS
			local d = (POS.x - x) ^ 2 + (POS.z - z) ^ 2
			if d < D[j] then
				D[j], SX[j], SZ[j] = d, x, z
				if LABEL then
					LABEL[j] = LABEL[i]
				end
				n = n + 1
				QUEUE[n] = j
			end
		end
		head = head + 1
	end
end

function ControlAM:seedAllies()
	local grid, alliesam, SOURCES = self.ai.gridgm, self.ai.alliesam, self.OUR_SOURCES
	for _, team in ipairs(alliesam.TEAMS) do
		if not alliesam.DEAD[team] then
			local START = alliesam.STARTS[team]
			local i = START and grid:RawPosToIndex(START.x, START.z)
			if i then
				source(SOURCES, i, START.x, START.z, team)
			end
			for _, CARD in ipairs(alliesam:List(team, "BUILDING")) do
				i = CARD.x and grid:RawPosToIndex(CARD.x, CARD.z)
				if i then
					source(SOURCES, i, CARD.x, CARD.z, team)
				end
			end
		end
	end
end

function ControlAM:seedEnemies()
	local grid, enemyam, SOURCES = self.ai.gridgm, self.ai.enemyam, self.ENEMY_SOURCES
	for team in pairs(enemyam.STARTS or {}) do
		if not enemyam.DEAD[team] then
			local baseX, baseZ = enemyam:Base(team)
			local i = grid:RawPosToIndex(baseX, baseZ)
			if i then
				source(SOURCES, i, baseX, baseZ, NONE)
			end
		end
	end
	for _, BUILDING in pairs(enemyam.STATICS or {}) do
		source(SOURCES, BUILDING.INDEX, BUILDING.POS.x, BUILDING.POS.z, NONE)
	end
end

--the end of a look at the sources of a side: the closest one of every cell again if they are not the ones of the look
--before, in their order; true if so
function ControlAM:spread(SOURCES, D, SX, SZ, LABEL)
	local changed = SOURCES.changed or SOURCES.at ~= SOURCES.count
	SOURCES.count, SOURCES.at, SOURCES.changed = SOURCES.at, 0, false
	if not changed then
		return false
	end
	local CELLS = self.ai.gridgm.CELLS
	for i = 1, self.ai.gridgm.gridArea do
		D[i] = HUGE
		if LABEL then
			LABEL[i] = NONE
		end
	end
	for n = 1, SOURCES.count, 4 do
		local i = SOURCES[n]
		seed(D, SX, SZ, LABEL, i, SOURCES[n + 1], SOURCES[n + 2], SOURCES[n + 3], CELLS[i].POS)
	end
	self:fill(D, SX, SZ, LABEL)
	return true
end

--the cells of every lane (see the top), its border with the other teams, and the cells held of a bot of each
function ControlAM:lanes()
	self.laneVersion = self.laneVersion % Toolbox.MAX_VERSION + 1
	local grid, LABEL, HELD, CODES = self.ai.gridgm, self.LABEL, self.HELD, self.LANE_CODE
	local NETWORKS, CELLS, BORDER = self.ai.mapgm.NETWORKS[QUOTA_FOOT], self.TEAM_CELLS, self.TEAM_BORDER
	for team, CODE in pairs(CODES) do
		for i = 1, grid.gridArea do
			CODE[i] = LABEL[i] == team and 1 or 0
		end
		CELLS[team], BORDER[team] = 0, 0
	end
	local NEIGHBOURS = grid.NEIGHBOURS
	for i = 1, grid.gridArea do
		local team = LABEL[i]
		local list = NEIGHBOURS[i]
		local held = team ~= NONE and HELD[i] and (not NETWORKS or NETWORKS:Get(i) > 0) and 1 or 0
		for k = 1, team ~= NONE and #list or 0 do
			local other = LABEL[list[k]]
			local CODE = other ~= NONE and other ~= team and CODES[other]
			if CODE and CODE[i] == 0 then --i is on the border of other: of both
				CODE[i] = 2
				CODES[team][i] = 3
				BORDER[other] = BORDER[other] + held
			end
		end
		if held > 0 then
			CELLS[team] = CELLS[team] + 1
			BORDER[team] = BORDER[team] + (CODES[team][i] == 3 and 1 or 0)
		end
	end
end

--the territory made again (see the top), what changed of it: each side if its sources did, the rest if one of them did
function ControlAM:lookTerritory()
	local grid = self.ai.gridgm
	local OD, ED, HELD = self.OUR_D, self.ENEMY_D, self.HELD
	self:seedAllies()
	self:seedEnemies()
	local ours = self:spread(self.OUR_SOURCES, OD, self.OUR_X, self.OUR_Z, self.LABEL)
	local theirs = self:spread(self.ENEMY_SOURCES, ED, self.ENEMY_X, self.ENEMY_Z, nil)
	if not ours and not theirs then
		return
	end
	for i = 1, grid.gridArea do
		HELD[i] = OD[i] < ED[i]
	end
	self:lanes()
end

function ControlAM:teamArrays() --the arrays of every team of the alliance, made once
	local grid = self.ai.gridgm
	for _, team in ipairs(self.ai.alliesam.TEAMS) do
		if not self.LANE_CODE[team] then
			local CODE = {}
			for i = 1, grid.gridArea do
				CODE[i] = 0
			end
			self.LANE_CODE[team] = CODE
			self.TEAM_CELLS[team], self.TEAM_BORDER[team] = 0, 0
			self.HOLD_MEX[team], self.HOLD_AREA[team] = 0, 0
		end
	end
end

--looked at again if Schedule.STEP frames passed since it was; never without AlliesAM and EnemyAM (some specs)
function ControlAM:territoryCheck()
	local frame = self.game:Frame()
	if
		self.territoryFrame and frame < self.territoryFrame + Schedule.STEP
		or not (self.ai.alliesam and self.ai.enemyam)
	then
		return
	end
	self.territoryFrame = frame
	self:teamArrays()
	self:lookTerritory()
end

--of the cell i for the team: 0 out of its lane, 1 its, 2 of another team on its border, 3 its on the border
function ControlAM:LaneCode(team, i)
	self:territoryCheck()
	local CODE = self.LANE_CODE[team]
	return CODE and CODE[i] or 0
end

function ControlAM:LaneVersion() --another number when a LaneCode may be another
	self:territoryCheck()
	return self.laneVersion
end

function ControlAM:Held(i) --the closest building of the cell is of the alliance, not of the enemy
	self:territoryCheck()
	return self.HELD[i] == true
end

--the held cells of the lane of the team that a bot reaches: its own (with its border), and of its border (both sides)
function ControlAM:TerritoryCells(team)
	self:territoryCheck()
	return self.TEAM_CELLS[team] or 0, self.TEAM_BORDER[team] or 0
end

-- the quotas

function ControlAM:Alliances() --the alliances at the start, ours too, once asked
	if not self.alliances then
		local SEEN, count = {}, 1
		SEEN[self.ai.allyId] = true
		for _, team in ipairs(self.ai.enemyam.ENEMY_LIST or {}) do
			local ally = Spring.GetTeamAllyTeamID(team)
			if ally and not SEEN[ally] then
				SEEN[ally], count = true, count + 1
			end
		end
		self.alliances = count
	end
	return self.alliances
end

function ControlAM:FootCells() --the cells a bot reaches, once asked
	if not self.footCells then
		local NETWORKS, count = self.ai.mapgm.NETWORKS[QUOTA_FOOT], 0
		for i = 1, self.ai.gridgm.gridArea do
			count = count + ((not NETWORKS or NETWORKS:Get(i) > 0) and 1 or 0)
		end
		self.footCells = count
	end
	return self.footCells
end

function ControlAM:alive() --the teams of the alliance alive, at least 1
	local alliesam, count = self.ai.alliesam, 0
	for _, team in ipairs(alliesam.TEAMS) do
		count = count + (alliesam.DEAD[team] and 0 or 1)
	end
	return math.max(count, 1)
end

function ControlAM:MetalSpots() --the spots with metal, not the geothermals, once asked; no SPOTS in some specs
	if not self.metalSpots then
		local count = 0
		for _, SPOT in ipairs(self.ai.ecoam.SPOTS or {}) do
			count = count + ((SPOT.spot.metal or 0) > 0 and 1 or 0)
		end
		self.metalSpots = count
	end
	return self.metalSpots
end

--the quotas due to the alliance: extractors and cells (see the top)
function ControlAM:AllyDue()
	local alliances = self:Alliances()
	return self:MetalSpots() / alliances, self:FootCells() / alliances
end

--the metal a second due to each of our teams alive: what the spots give with an extractor of level 1 on each (the same for
--every side), over the alliances and the teams alive, as the extractors of Quotas; without the metal a commander makes
function ControlAM:MetalDue()
	if not self.spotIncome then
		local metal = 0
		for _, SPOT in ipairs(self.ai.ecoam.SPOTS) do
			metal = metal + (SPOT.spot.metal or 0) --a geo has none
		end
		self.spotIncome = metal * self.ai.armygm.UNITS[FactionLists.arm.mex].extractsMetal
	end
	return self.spotIncome / self:Alliances() / self:alive()
end

--the quotas of the team and of the alliance, as last looked at (lookMex, areaStep): held over due, no cap. mex, area of the
--team, mex, area of the alliance; 0 where nothing is due
function ControlAM:Quotas(team)
	local mexDue, areaDue = self:AllyDue()
	local alive = self:alive()
	local teamMex, teamArea = mexDue / alive, areaDue / alive
	return teamMex > 0 and (self.HOLD_MEX[team] or 0) / teamMex or 0,
		teamArea > 0 and (self.HOLD_AREA[team] or 0) / teamArea or 0,
		mexDue > 0 and self.allyMex / mexDue or 0,
		areaDue > 0 and self.allyArea / areaDue or 0
end

function ControlAM:lookMex() --the extractors held; never without AlliesAM (some specs)
	local alliesam = self.ai.alliesam
	if not alliesam then
		return
	end
	self.allyMex = 0
	for _, team in ipairs(alliesam.TEAMS) do
		local mex = 0
		if not alliesam.DEAD[team] then
			for _, CARD in ipairs(alliesam:List(team, "mex")) do
				mex = mex + (CARD.finished and 1 or 0)
			end
		end
		self.HOLD_MEX[team] = mex
		self.allyMex = self.allyMex + mex
	end
end

--the cells held, the next part of the map, 1 / ROUND of it; all of it at the first step. Never without AlliesAM and
--EnemyAM (some specs)
function ControlAM:areaStep()
	if not (self.ai.alliesam and self.ai.enemyam) then
		return
	end
	self:territoryCheck()
	local area = self.ai.gridgm.gridArea
	local count = self.areaPlace and math.ceil(area / ControlAM.ROUND) or area
	local i = self.areaPlace or 0
	for _ = 1, count do
		i = i % area + 1
		self:lookHeld(i)
	end
	self.areaPlace = i
end

function ControlAM:lookHeld(i) --what the cell i is worth, and for which team, in place of what it was
	local NETWORKS = self.ai.mapgm.NETWORKS[QUOTA_FOOT]
	local AREA, before = self.HOLD_AREA, self.AREA_TEAM[i]
	if before then
		AREA[before] = AREA[before] - self.AREA_VALUE[i]
		self.allyArea = self.allyArea - self.AREA_VALUE[i]
	end
	local team, value = self.LABEL[i], 0 ---@type integer|false, number
	if self.HELD[i] and team ~= NONE and (not NETWORKS or NETWORKS:Get(i) > 0) then
		local POS = self.ai.gridgm.CELLS[i].POS
		local foes, ours = self:MetalAt(POS.x, POS.z, "seen")
		value = foes > 0 and ours / (ours + foes) or 1
		AREA[team] = AREA[team] + value
		self.allyArea = self.allyArea + value
	else
		team = false
	end
	self.AREA_TEAM[i], self.AREA_VALUE[i] = team, value
end

function ControlAM:contested() --the cells held with an enemy near, and what they are worth
	local count, sum = 0, 0
	for i = 1, self.ai.gridgm.gridArea do
		if self.AREA_TEAM[i] and self.AREA_VALUE[i] < 1 then
			count, sum = count + 1, sum + self.AREA_VALUE[i]
		end
	end
	return count, sum
end

--"[SGO bb] 3600 1 certainty certainty=0.35 reappeared=1190 appeared=3400 new=21 returns=9 returned=6 cover=0.42
--theirs=850 ours=900 dark=339 knownshare=0.51 share=0.43": EnemyAM:Certainty with its two sums, the units of a type not
--known till then, the times one came back and how many units did; then what ArmyShare gives for the team, theirs the army
--known of an enemy team and knownshare the share without the dark
function ControlAM:certaintyLine(frame, team)
	local enemyam = self.ai.enemyam
	local share, knownShare, cover, certainty, ours, theirs, dark = self:ArmyShare(team)
	local text = string.format(
		"certainty=%.2f reappeared=%.0f appeared=%.0f new=%d returns=%d returned=%d",
		certainty,
		enemyam.reappeared,
		enemyam.appeared,
		enemyam.appearedNew,
		enemyam.returns,
		enemyam.returnedUnits
	)
	local armies = " cover=%.2f theirs=%.0f ours=%.0f dark=%.0f knownshare=%.2f share=%.2f"
	text = text .. string.format(armies, cover, theirs, ours, dark, knownShare, share)
	DebugGM.BB(frame, team, "certainty", text)
end

--"[SGO bb] 3600 1 quota mex=5 mexdue=4.3 mexq=1.15 area=80.5 areadue=42.7 areaq=1.89 allymex=9
--allymexdue=13.0 allymexq=0.69 allyarea=200.0 allyareadue=128.0 allyareaq=1.56 contested=12 contestedvalue=7.30": held,
--due and quota of the team and of the alliance, and the cells contested and what they are worth; for every team of
--SGO here (EcoAM:isOurs), once a minute, with the black box (DebugGM.BLACKBOX); the lines certainty and lines (linesLines) with it
function ControlAM:quotaLines(frame)
	local alliesam, ecoam = self.ai.alliesam, self.ai.ecoam
	if
		not DebugGM.BLACKBOX
		or frame < self.quotaLineFrame + Toolbox.MINUTE
		or not (alliesam and self.ai.enemyam and ecoam)
	then
		return
	end
	self.quotaLineFrame = frame
	local mexDue, areaDue = self:AllyDue()
	local alive = self:alive()
	local contested, contestedValue = self:contested()
	local told = false --the lines of the alliance, by its first team of SGO alive
	for _, team in ipairs(alliesam.TEAMS) do
		if not alliesam.DEAD[team] and ecoam:isOurs(team) then
			if not told then
				self:linesLines(frame, team)
				told = true
			end
			local mexQ, areaQ, allyMexQ, allyAreaQ = self:Quotas(team)
			local text = "mex=%d mexdue=%.1f mexq=%.2f area=%.1f areadue=%.1f areaq=%.2f allymex=%d allymexdue=%.1f"
				.. " allymexq=%.2f allyarea=%.1f allyareadue=%.1f allyareaq=%.2f contested=%d contestedvalue=%.2f"
			DebugGM.BB(
				frame,
				team,
				"quota",
				string.format(
					text,
					self.HOLD_MEX[team] or 0,
					mexDue / alive,
					mexQ,
					self.HOLD_AREA[team] or 0,
					areaDue / alive,
					areaQ,
					self.allyMex,
					mexDue,
					allyMexQ,
					self.allyArea,
					areaDue,
					allyAreaQ,
					contested,
					contestedValue
				)
			)
			self:certaintyLine(frame, team)
		end
	end
end
