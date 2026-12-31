shard_include("air_switch")

--the fighters that intercept (order 147, pandaro), methods of AirTM; only with AirSwitch.ON, in place of the modes of
--air_tm.lua (the patrol of the line, the strike). As the raiders on a leak (raider_hunt.lua), but in the air, and with
--all our land for theirs: a group in the air (a blob of the layer A) that passed the line of the alliance is a prey, of
--whichever ally it is behind, and only its planes past the line are.
--The prey is the group with the most damage on the land or the water (EnemyAM:Harm, from the data of its types: of each plane the
--higher of its dps and of the damage of one pass; 0 for who is only a dot) over its distance from the base of an ally
--closest to it; if no group has any, the one with the most damage in the air over that distance; of two worth the same
--(scouts, dots: 0) the one closer to that base (order 148, pandaro). Chosen at every turn. Then, in a turn of its own (Hunt, ai.lua), each fighter on its own: to where it
--meets the plane of the prey closest to it (EnemyAM:MeetPoint), ATTACK with that in its range; never sent ahead of our
--line, nor after who went back over it. With no prey they wait at the rally point (lookRally).
--How many (fightersWanted): the metal of the fighters of the alliance up to SAFE_ENTER times the ones of the enemy: seen and
--remembered over the part of the enemy that we know (EnemyAM:Certainty). With no fighter of theirs known: as many as we can
--once a plane or a lab of planes was seen; else as if all of their army that we do not know were fighters, so the more we
--know the fewer. AirGo is not asked: they fight over our land.
--The black box: a line airhunt for each prey, event=start when it is taken and event=end when it is over or left for
--another; a line fighters once a minute

local HUGE = math.huge
local mathMax = math.max
local stringFormat = string.format

local spGetGameFrame = Spring.GetGameFrame

local function newPrey() --id: of the blob; IDS: its planes past the line, the first count; x, z: their middle
	return { id = nil, IDS = {}, count = 0, harm = 0, airHarm = 0, metal = 0, x = 0, z = 0, distance = 0 }
end

function AirTM:initHunt()
	self.PREY, self.OTHER_PREY = newPrey(), newPrey() ---@type table, table OTHER_PREY: only while one is chosen
	self.preyKey = 0 ---@type integer the preys taken so far
	self.PREY_LOG = {} ---@type table the black box: of the prey of now, what the line of its end says
end

--in PREY the planes of the blob past our line, with their damage on the land or the water and in the air, metal, middle and the distance from
--the base of an ally closest to it; whether there is one
function AirTM:pastLine(BLOB, PREY)
	local enemyam, tactictm, IDS = self.ai.enemyam, self.ai.tactictm, PREY.IDS ---@type table, table, integer[]
	local count, metal, x, z = 0, 0, 0, 0
	for _, ENEMY in ipairs(enemyam.LIST) do
		if
			ENEMY.layer == "A"
			and ENEMY.INDEX
			and ENEMY.set ~= "hit" --it hit us out of the los and the radar: where it is nobody knows
			and enemyam:BlobAt("A", ENEMY.INDEX) == BLOB
			and tactictm:BehindLine(ENEMY.x, ENEMY.z)
		then
			local UNIT = ENEMY.UNIT
			count = count + 1
			IDS[count], x, z = ENEMY.id, x + ENEMY.x, z + ENEMY.z
			metal = metal + (UNIT and UNIT.metalCost or enemyam:DotMetal(ENEMY))
		end
	end
	PREY.id, PREY.count, PREY.metal = BLOB.id, count, metal
	if count == 0 then
		return false
	end
	PREY.harm, PREY.airHarm = enemyam:Harm(IDS, count)
	PREY.x, PREY.z = x / count, z / count
	local _, _, least = self.ai.alliesam:ClosestBase(PREY.x, PREY.z)
	PREY.distance = mathMax(1, math.sqrt(least or HUGE))
	return true
end

local function isWorthMore(PREY, BEST)
	local worth, best = PREY.harm / PREY.distance, BEST.harm / BEST.distance
	if worth == 0 and best == 0 then
		worth, best = PREY.airHarm / PREY.distance, BEST.airHarm / BEST.distance
	end
	return worth > best or worth == best and PREY.distance < BEST.distance
end

--the turn: the prey chosen again
function AirTM:turnHunt(frame)
	local old = self.PREY.count > 0 and self.PREY.id or nil
	self.PREY.count = 0
	if #self.PLANES > 0 then
		for _, BLOB in ipairs(self.ai.enemyam:Blobs("A")) do
			local OTHER = self.OTHER_PREY
			if self:pastLine(BLOB, OTHER) and (self.PREY.count == 0 or isWorthMore(OTHER, self.PREY)) then
				self.PREY, self.OTHER_PREY = OTHER, self.PREY
			end
		end
	end
	local new = self.PREY.count > 0 and self.PREY.id or nil
	if DebugGM.BLACKBOX and new ~= old then
		self:huntEnd(new and "other" or nil, frame)
		if new then
			self:huntStart(frame)
		end
	end
end

--the planes of the prey that went back over the line, died or are lost are no more of it
function AirTM:keepPrey()
	local enemyam, PREY = self.ai.enemyam, self.PREY
	local IDS, count = PREY.IDS, 0
	for n = 1, PREY.count do
		local id = IDS[n]
		local ENEMY = enemyam.ENEMIES[id]
		local x, z = nil, nil ---@type number?, number?
		if ENEMY and ENEMY.set ~= "hit" then
			x, z = enemyam:Where(id)
		end
		if x and self.ai.tactictm:BehindLine(x, z) then
			count = count + 1
			IDS[count] = id
		elseif DebugGM.BLACKBOX then
			self:huntGone(id, x)
		end
	end
	PREY.count = count
end

--the turn of the hunt (SCHEDULE of ai.lua, only with AirSwitch.ON), as often as the one of the raiders
function AirTM:Hunt()
	if #self.PLANES == 0 then
		return
	end
	local PREY, frame = self.PREY, spGetGameFrame()
	if PREY.count > 0 then
		self:keepPrey()
		if PREY.count == 0 and DebugGM.BLACKBOX then
			self:huntEnd(nil, frame)
		end
	end
	for _, plane in ipairs(self.PLANES) do
		if plane.airKind == "fighter" then
			if PREY.count > 0 then
				self:intercept(plane, frame)
			elseif plane.airAt == "hunt" then
				self:toRally(plane)
			end
		end
	end
end

function AirTM:intercept(plane, frame) --a fighter on the plane of the prey closest to it
	local enemyam, tactictm = self.ai.enemyam, self.ai.tactictm
	local x, z = plane:Position()
	local ENEMY = x and enemyam:ClosestOf(self.PREY.IDS, self.PREY.count, x, z)
	if not ENEMY then
		return
	end
	local again = plane.airAt ~= "hunt" or plane.airIdle --a new order for sure
	local id, enemyX, enemyZ, range = ENEMY.id, ENEMY.POS.x, ENEMY.POS.z, plane.UNIT.RANGE.A
	if Toolbox.DistanceSquared(x, z, enemyX, enemyZ) <= range * range then
		if again or plane.airPrey ~= id then
			plane.airAt, plane.airIdle, plane.airPrey = "hunt", false, id
			plane:OrderOnUnit(CMD.ATTACK, id, nil)
		end
		if DebugGM.BLACKBOX then
			self:huntMet(enemyX, enemyZ, frame)
		end
		return
	end
	local toX, toZ = enemyam:MeetPoint(ENEMY, x, z, plane.UNIT.speed or 0)
	local ahead = tactictm:Ahead(toX, toZ) or 0
	if ahead > 0 then --back on the line
		toX, toZ = toX - ahead * tactictm.wayX, toZ - ahead * tactictm.wayZ
	end
	local step = MilitaryTM.LINE_MOVE
	if again or plane.airPrey or Toolbox.DistanceSquared(toX, toZ, plane.airX, plane.airZ) > step * step then
		plane.airAt, plane.airIdle, plane.airPrey = "hunt", false, nil
		plane.airX, plane.airZ = toX, toZ
		plane:Order(CMD.MOVE, toX, toZ, nil)
	end
end

-- how many

--the metal of the fighters of the alliance, in a lab too, of the ones of the enemy known (seen, remembered), what that
--makes over the part of the enemy that we know, and the metal wanted (HUGE: as many as we can)
function AirTM:fightersWanted()
	local alliesam, enemyam = self.ai.alliesam, self.ai.enemyam
	local ours, seen, remembered = 0, 0, 0
	for _, team in ipairs(alliesam.TEAMS) do
		for _, CARD in ipairs(alliesam:List(team, "fighter")) do
			ours = ours + CARD.UNIT.metalCost
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST) do
		if ENEMY.UNIT and ENEMY.UNIT.category == "fighter" then
			seen = seen + ENEMY.UNIT.metalCost
		end
	end
	for _, GONE in pairs(enemyam.MEMORY) do
		if GONE.UNIT.category == "fighter" then
			remembered = remembered + GONE.metal
		end
	end
	local certainty, known = enemyam:Certainty(), seen + remembered
	local guess = HUGE
	if known > 0 then
		guess = certainty > 0 and known / certainty or HUGE
	elseif certainty > 0 and not enemyam:AirThreat() then
		guess = enemyam:KnownMetal() * (1 - certainty) / certainty
	end
	return ours, seen, remembered, guess, ControlAM.SAFE_ENTER * guess
end

function AirTM:FightersDue() --a lab of planes makes one more
	local ours, _, _, _, wanted = self:fightersWanted()
	return ours < wanted
end

-- the black box

local function metalText(metal)
	return metal < HUGE and stringFormat("%d", metal) or "all"
end

--once a minute: "fighters ours=730 mine=365 seen=146 remembered=73 certainty=0.40 guess=547 wanted=657": metal, ours of the
--alliance and mine of this team; all: no end
function AirTM:fightersText()
	local ours, seen, remembered, guess, wanted = self:fightersWanted()
	local mine = 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "fighter")) do
		mine = mine + CARD.UNIT.metalCost
	end
	return stringFormat(
		"ours=%d mine=%d seen=%d remembered=%d certainty=%.2f guess=%s wanted=%s",
		ours,
		mine,
		seen,
		remembered,
		self.ai.enemyam:Certainty(),
		metalText(guess),
		metalText(wanted)
	)
end

--"airhunt event=start key=3 blob=12 planes=4 metal=600 harm=310 airharm=0 distance=900 bx=384 bz=384 fighters=5 x=500 z=384 cell=17
--secs=6.2": the prey (its damage on the land or the water, and in the air, how far from the base of an ally), our fighters, and where and in how
--many seconds the first of them meets it (secs=never)
function AirTM:huntStart(frame)
	local PREY, LOG, enemyam = self.PREY, self.PREY_LOG, self.ai.enemyam
	local fighters, bestX, bestZ, least = 0, PREY.x, PREY.z, nil ---@type integer, number, number, number?
	for _, plane in ipairs(self.PLANES) do
		local x, z = plane:Position()
		local ENEMY = plane.airKind == "fighter" and x and enemyam:ClosestOf(PREY.IDS, PREY.count, x, z)
		if ENEMY then
			fighters = fighters + 1
			local meetX, meetZ, secs = enemyam:MeetPoint(ENEMY, x, z, plane.UNIT.speed or 0)
			if secs and secs < (least or HUGE) then
				bestX, bestZ, least = meetX, meetZ, secs
			end
		end
	end
	self.preyKey = self.preyKey + 1
	LOG.on, LOG.frame, LOG.x, LOG.z, LOG.secs = true, frame, bestX, bestZ, least
	LOG.dead, LOG.why, LOG.metFrame = 0, "lost", nil
	local text =
		"event=start key=%d blob=%d planes=%d metal=%d harm=%d airharm=%d distance=%d bx=%d bz=%d fighters=%d %s"
	DebugGM.BB(
		frame,
		self.teamId,
		"airhunt",
		stringFormat(
			text,
			self.preyKey,
			PREY.id,
			PREY.count,
			PREY.metal,
			PREY.harm,
			PREY.airHarm,
			PREY.distance < HUGE and PREY.distance or -1,
			PREY.x,
			PREY.z,
			fighters,
			self:placeText("", bestX, bestZ, least)
		)
	)
end

function AirTM:placeText(before, x, z, secs) --before: of the names of the fields
	return stringFormat(
		"%sx=%d %sz=%d %scell=%d %ssecs=%s",
		before,
		x,
		before,
		z,
		before,
		self.ai.gridgm:RawPosToIndex(x, z) or 0,
		before,
		secs and stringFormat("%.1f", secs) or "never"
	)
end

function AirTM:huntGone(id, x) --a plane of the prey is no more of it: dead, else gone over the line (x), else lost
	local LOG = self.PREY_LOG
	local dead = not self.ai.enemyam:Alive(id)
	LOG.dead = (LOG.dead or 0) + (dead and 1 or 0)
	LOG.why = dead and "dead" or x and "left" or "lost"
end

function AirTM:huntMet(x, z, frame) --a fighter has it in its range, the first one
	local LOG = self.PREY_LOG
	if not LOG.metFrame then
		LOG.metFrame, LOG.metX, LOG.metZ = frame, x, z
	end
end

--"airhunt event=end key=3 end=dead dead=4 lasted=12.0 x=500 z=384 cell=17 secs=6.2 metx=520 metz=390 metcell=17
--metsecs=6.5 off=21": why (dead, left: back over the line, lost: out of the los and the radar, by the last plane of it;
--other: another prey is worth more), its planes dead while they were hunted, after how many seconds it is over;
--where and when they were to meet, then where and when they did and how far from there (met=no: never in range)
function AirTM:huntEnd(why, frame)
	local LOG = self.PREY_LOG
	if not LOG.on then
		return
	end
	LOG.on = false
	local met = "met=no"
	if LOG.metFrame then
		met = stringFormat(
			"%s off=%d",
			self:placeText("met", LOG.metX, LOG.metZ, (LOG.metFrame - LOG.frame) / Toolbox.SECOND),
			Toolbox.Distance(LOG.x, LOG.z, LOG.metX, LOG.metZ)
		)
	end
	DebugGM.BB(
		frame,
		self.teamId,
		"airhunt",
		stringFormat(
			"event=end key=%d end=%s dead=%d lasted=%.1f %s %s",
			self.preyKey,
			why or LOG.why,
			LOG.dead,
			(frame - LOG.frame) / Toolbox.SECOND,
			self:placeText("", LOG.x, LOG.z, LOG.secs),
			met
		)
	)
end
