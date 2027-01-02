shard_include("toolbox")
shard_include("utility")
shard_include("faction_lists")
shard_include("air_switch")

--which lab the team builds and the cadence of its builders, methods of LabsTM.
--the kind of the labs of the team (the user, 7 December 2026): the first lab, and another T1 lab only when no lab of
--ours reaches the targets (the option lab). A utility on the T1 labs that the commander builds but the ones that
--make planes (the air is a role of its own), each at the place where BuildingsTM would open it now (LabSite); a lab
--without one, as a shipyard with no water near the start, is out. The considerations, as the ones of the options: vote,
--the rating of STAI (STAI/labshst.lua, factoriesRating): the part of the map and the part of the metal spots in the
--network (MapGM) of every unit of the army of the lab at its place, on average over the units, each over the best lab,
--and their mean; reach, the part of the targets that the units reach from there, on average over the units (a ship or a
--sub, also the ones within its range on the ground from its water: MapGM:InReach): a veto at 0. The score is their
--product by the weight of the lab: HOVER_WEIGHT for a lab of hovers (the user: little efficient, avoided as much as
--possible), VEHICLE_WEIGHT for one of vehicles (order 156, pandaro: to be tuned on more maps; 1, as the bots), 1 for the others. TEMPORARY, all the numbers
local LAB_CONSIDERATIONS = {
	{ input = "vote", curve = "linear", from = 0, to = 1 },
	{ input = "reach", curve = "linear", from = 0, to = 0.5 },
}
local HOVER_WEIGHT = 0.05 --@tune 0.025 0.1
local VEHICLE_WEIGHT = 1 --@tune 0.9 1.1
--order 77 (pandaro: the air works without what makes its lab be born; that is decided later): the switch of the lab of
--planes, here only. On, once an advanced lab of ours is finished (T2Finished), the T1 lab of planes of the faction
--(labOfKind), one: while none of ours is built, under way or taken by a builder (hasLabOf). Its place is the one of
--every lab (PlacementTM:Place, the cell of LabSite: one place, none to choose among). Off, no lab of planes, as before.
--Off since order 79 (pandaro: for now no lab of planes). Whatever the switch, the lab of planes is the first lab of a team
--where no lab of the land has a place (FirstLab, order 145, pandaro)
local AIR_LAB = false
--order 147 (pandaro), with AirSwitch.ON: a team of the alliance, one, starts with the lab of planes in place of the lab of
--the land (drawAir). An alliance of PLAYERS_NONE has none, one of PLAYERS_ALL has it for sure
local PLAYERS_NONE, PLAYERS_LEAST, PLAYERS_ALL = 1, 4, 8

local spGetGameFrame = Spring.GetGameFrame

local INPUTS = LabsTM.INPUTS --of the options (labs_score.lua)

function LabsTM:initLabs() --for FirstLab and NewLab, at the Init of LabsTM
	self.labBegun = false ---@type boolean a lab of ours was there, under way too: the first one is chosen no more
	self.FIRST = nil ---@type table? the last choice of FirstLab, for its line: defId, RECORDS, COUNT
	self.newLabId = nil ---@type integer? the other lab of the last choice
	self.newLabKnown = false ---@type boolean it is chosen since the last ChoiceTurn
	self.newLabWritten = false ---@type boolean its line is written
	--the scouts of ScoutBatch, one draw a team
	self.openingScouts = math.random(Openings.SCOUTS_LEAST, Openings.SCOUTS_MOST) ---@type integer
	self.scoutsAsked = 0 ---@type integer of them, what the metal buys
	self.scoutLab = nil ---@type table|false|nil the first lab of the team while it makes them; nil before, false after
end

--the T1 labs that COMMANDER builds (the hovers are 1.5), but the ones that make planes, or with air only them: their UNITs
function LabsTM:labKinds(COMMANDER, air)
	local UNITS = self.ai.armygm.UNITS
	local LIST = {}
	for _, name in ipairs(COMMANDER.BUILDS) do
		local UNIT = UNITS[name] ---@type table?
		local kind = UNIT and UNIT.isFactory and UNIT.techLevel < 2 and Toolbox.MakesAir(UNIT, UNITS) == (air == true)
		if kind and not Toolbox.IsForbidden(self.teamId, UNIT.defId, COMMANDER.defId) then
			LIST[#LIST + 1] = UNIT
		end
	end
	return LIST
end

--x, z of the targets in a row and their count: the ones of the last choice of a unit, else the bases of the
--living enemies (Players:Base)
function LabsTM:labTargets()
	local TARGETS, count = {}, 0
	if self.targetCount > 0 then
		for k = 1, 2 * self.targetCount do
			TARGETS[k] = self.TARGETS[k]
		end
		return TARGETS, self.targetCount
	end
	for teamId in pairs(self.ai.enemyam.ENEMY_TEAMS) do
		local x, z = self.ai.enemyam:Base(teamId)
		if x and not self.ai.enemyam.DEAD[teamId] then
			count = count + 1
			TARGETS[2 * count - 1], TARGETS[2 * count] = x, z
		end
	end
	return TARGETS, count
end

---@class LabRecord
---@field UNIT table the lab
---@field area number
---@field spots number
---@field reach number
---@field finds number the part of its army that reaches a target at least
---@field weight number
---@field kind string? of most of its army: bot, vehicle or hover, as the kinds of Players.Facts
---@field mix number? of the first lab, of bots or of vehicles: its score over the labs of its kind (mixLabs)
---@field score number
---@field vote number
---@field VALUES number[] of the considerations
---@field RESULTS number[] what their curves gave
---@field x number? its place
---@field z number?
---@field out string? why it is out
---@field FRONTS number[]? of the first lab, by front: the part of its army that gets there (labFronts)
---@field front integer? and the front of the team

--the data of a lab at its place: the means over its army of the part of the map, of the spots and of the targets
--reached; its weight; why it is out ("place", "army"; of the first lab also "front", labFronts), nil if it is not
function LabsTM:rateLab(UNIT, COMMANDER, TARGETS, count)
	local mapgm = self.ai.mapgm
	local DEFS = self.ai.armygm.DEFS
	---@type LabRecord
	local REC = {
		UNIT = UNIT,
		area = 0,
		spots = 0,
		reach = 0,
		finds = 0,
		weight = 1,
		score = 0,
		vote = 0,
		VALUES = {},
		RESULTS = {},
	}
	REC.x, REC.z = self.ai.placementtm:LabSite(UNIT.defId, COMMANDER)
	local ARMY = self.ai.lotsgm:Candidates(UNIT.defId, "army") or {}
	if not REC.x then
		REC.out = "place"
		return REC
	elseif #ARMY == 0 then
		REC.out = "army"
		return REC
	end
	local OF = { bot = 0, veh = 0, hov = 0 }
	for _, defId in ipairs(ARMY) do
		local mtype, range = DEFS[defId].mtype, DEFS[defId].RANGE.G
		local area, spots = mapgm:NetworkShare(mtype, REC.x, REC.z)
		local reached = 0
		for n = 1, count do
			if mapgm:InReach(mtype, REC.x, REC.z, TARGETS[2 * n - 1], TARGETS[2 * n], range) then
				reached = reached + 1
			end
		end
		REC.area, REC.spots = REC.area + area, REC.spots + spots
		REC.reach = REC.reach + (count > 0 and reached / count or 0)
		REC.finds = REC.finds + (reached > 0 and 1 / #ARMY or 0)
		OF[mtype] = (OF[mtype] or 0) + 1
	end
	REC.area, REC.spots, REC.reach = REC.area / #ARMY, REC.spots / #ARMY, REC.reach / #ARMY
	local half = #ARMY / 2
	REC.kind = OF.bot > half and "bot" or OF.veh > half and "vehicle" or OF.hov > half and "hover" or nil
	REC.weight = REC.kind == "hover" and HOVER_WEIGHT or REC.kind == "vehicle" and VEHICLE_WEIGHT or 1
	return REC
end

--order 156 (pandaro): a lab is in the vote of the first one only if it gets to the front of the team (FrontsAM:OfTeam) and
--to some targets: most of its army does, from its place (Arrives; finds). One tank in five that swims does not take a lab of
--vehicles to the sea, nor one ship whose guns get to one base a shipyard. The front of a team is one where a lab gets, but one of hovers, that are avoided
--(TeamReaches); with no such front every lab stays in the vote. In REC.FRONTS the part of the army that gets to each front;
--out "front" the ones that do not get to ours, "target" the ones that reach no target. Nothing with one front
function LabsTM:labFronts(RECORDS)
	local frontsam, lotsgm = self.ai.frontsam, self.ai.lotsgm ---@type table?, table none in some specs
	if not frontsam or not frontsam:OfTeam(self.teamId) then
		return
	end
	local DEFS, REACHES = self.ai.armygm.DEFS, {} ---@type table<integer, table>, table<integer, boolean>
	for _, REC in ipairs(RECORDS) do
		REC.FRONTS = {}
		local ARMY = not REC.out and lotsgm:Candidates(REC.UNIT.defId, "army") or {}
		for front in ipairs(frontsam.FRONTS) do
			local arrive = 0
			for _, defId in ipairs(ARMY) do
				local UNIT = DEFS[defId]
				arrive = arrive + (frontsam:Arrives(front, UNIT.mtype, REC.x, REC.z, UNIT.RANGE.G) and 1 or 0)
			end
			REC.FRONTS[front] = #ARMY > 0 and arrive / #ARMY or 0
			if REC.FRONTS[front] > 0.5 and REC.finds > 0.5 and REC.kind ~= "hover" then
				REACHES[front] = true
			end
		end
	end
	frontsam:TeamReaches(self.teamId, REACHES)
	local front = frontsam:OfTeam(self.teamId)
	for _, REC in ipairs(RECORDS) do
		REC.front = front
		if REACHES[front] and not REC.out then
			REC.out = REC.FRONTS[front] <= 0.5 and "front" or REC.finds <= 0.5 and "target" or nil
		end
	end
end

local function lowerDefId(a, b) --of two labs as high, the lower unit def ID first
	return a.UNIT.defId < b.UNIT.defId
end

--order 156 (pandaro): the alliance mixes bots and vehicles. When the best lab is of one of the two, the choice is between the
--two alone: each by what valueOf gives over one and the labs of its kind that the alliance has (COUNT, knownLabs), of any
--faction. The one chosen; of two as good the best without the mix
local function mixLabs(RECORDS, BEST, COUNT, valueOf)
	if BEST.kind ~= "bot" and BEST.kind ~= "vehicle" then
		return BEST
	end
	local CHOSEN = nil ---@type LabRecord?
	for _, REC in ipairs(RECORDS) do
		if REC.kind == "bot" or REC.kind == "vehicle" then
			REC.mix = valueOf(REC) / (1 + (COUNT[REC.kind] or 0))
			local more = not CHOSEN or REC.mix > CHOSEN.mix or REC.mix == CHOSEN.mix and valueOf(REC) > valueOf(CHOSEN)
			CHOSEN = more and REC or CHOSEN
		end
	end
	return CHOSEN
end

local function scoreOf(REC)
	return REC.score
end

local function voteOf(REC) --with no lab that reaches a target
	return REC.out and 0 or REC.vote * REC.weight
end

--the lab of side to build: its unit def ID, nil if none reaches a target (with fallback, the best vote then: a team
--needs a lab), and the records of the labs scored, the best first. EXCEPT: unit def IDs left out. COUNT: for the first lab of
--the team, that goes by its front (labFronts) and by the labs of the alliance (mixLabs) too, how many they are by kind
function LabsTM:ChooseLab(side, EXCEPT, fallback, COUNT)
	local FACTION = FactionLists[side]
	local COMMANDER = FACTION and self.ai.armygm.UNITS[FACTION.commander] ---@type table?
	if not COMMANDER then
		return nil, {}
	end
	local TARGETS, count = self:labTargets()
	local RECORDS = {} ---@type LabRecord[]
	local bestArea, bestSpots = 0, 0 ---@type number, number
	for _, UNIT in ipairs(self:labKinds(COMMANDER)) do
		if not (EXCEPT and EXCEPT[UNIT.defId]) then
			local REC = self:rateLab(UNIT, COMMANDER, TARGETS, count)
			RECORDS[#RECORDS + 1] = REC
			bestArea, bestSpots = math.max(bestArea, REC.area), math.max(bestSpots, REC.spots)
		end
	end
	if COUNT then
		self:labFronts(RECORDS)
	end
	for _, REC in ipairs(RECORDS) do
		REC.vote = (Utility.OverBest(REC.area, bestArea) + Utility.OverBest(REC.spots, bestSpots)) / 2
		REC.VALUES[1], REC.VALUES[2] = REC.vote, REC.reach
		REC.score = Utility.Score(REC, LAB_CONSIDERATIONS, REC.out and 0 or REC.weight)
	end
	Utility.Sort(RECORDS, #RECORDS, lowerDefId)
	local BEST, valueOf = RECORDS[1], scoreOf ---@type LabRecord?, fun(REC: LabRecord): number
	if not BEST or BEST.score <= 0 then
		if not fallback then
			return nil, RECORDS
		end
		BEST, valueOf = nil, voteOf
		for _, REC in ipairs(RECORDS) do
			BEST = voteOf(REC) > (BEST and voteOf(BEST) or 0) and REC or BEST
		end
	end
	BEST = BEST and COUNT and mixLabs(RECORDS, BEST, COUNT, valueOf) or BEST
	return BEST and BEST.UNIT.defId, RECORDS
end

--the labs of the alliance known now, of anybody, by kind (Players.Facts: bot, vehicle, air...): the ones that are there,
--under way too (AlliesAM.LAB_LIST), and the first lab ordered by another team of SGO that has none there yet (SignalsAM)
function LabsTM:knownLabs()
	local alliesam = self.ai.alliesam
	local COUNT, HAS = {}, { [self.teamId] = true } ---@type table<string, integer>, table<integer, boolean>
	local function add(defId)
		local FACTS = alliesam:factsOf(defId)
		local kind = FACTS and FACTS.LAB and FACTS.LAB.kind or "none"
		COUNT[kind] = (COUNT[kind] or 0) + 1
	end
	for _, CARD in ipairs(alliesam.LAB_LIST) do
		HAS[CARD.team] = true
		add(CARD.defId)
	end
	for team, defId in pairs(self.ai.signalsam.FIRST_LABS) do
		if not HAS[team] then
			add(defId)
		end
	end
	return COUNT
end

--the first lab of the team, for BuildersTM. Chosen when the side is known, for who asks before it is there (the builder of
--the faction, the lab that is missing), and again, ordering, every time that the commander is about to begin it, by the labs
--of the alliance known then (order 156, pandaro), till one is begun (labBegun). It is the one of ChooseLab; where no lab
--of the land has a place and no shipyard reaches a target, the lab of planes, behind the base (PlacementTM:bestCandidate;
--order 145, pandaro), and for the team that starts with it (drawAir), if it has a place for it and the alliance has no lab
--of planes of anybody (order 156, pandaro); the lab of FactionLists if no lab is placed. Its line is written the first time (choice=provisional) and when it is ordered (choice=first, FirstOrdered)
function LabsTM:FirstLab(side, ordering)
	local COUNT = self:knownLabs()
	local defId, RECORDS = self:ChooseLab(side, nil, true, COUNT)
	local FACTION = FactionLists[side]
	local COMMANDER = FACTION and self.ai.armygm.UNITS[FACTION.commander] ---@type table?
	local kept = not COMMANDER or RECORDS[1] ~= nil and RECORDS[1].score > 0
	for _, REC in ipairs(RECORDS) do
		kept = kept or REC.x ~= nil and self:LabKind(REC.UNIT.defId) == "land"
	end
	local airId = not kept and self:airPlaced(COMMANDER) or nil
	if AirSwitch.ON and COMMANDER then
		self:drawAir(airId ~= nil)
		local drawn = self.ai.signalsam.airTeam == self.teamId and not COUNT.air
		airId = airId or drawn and self:airPlaced(COMMANDER) or nil
	end
	defId = airId or defId
	local DEFAULT = FACTION and self.ai.armygm.UNITS[FACTION.lab] ---@type table?
	defId = defId or DEFAULT and DEFAULT.defId
	self.FIRST = { defId = defId, RECORDS = RECORDS, COUNT = COUNT }
	if not ordering then
		self:labLine("provisional", defId, RECORDS, self.FIRST)
	end
	return defId
end

--the lab of the last FirstLab is ordered: the others of SGO know it before it is there, and no one calls the team to another
--front
function LabsTM:FirstOrdered()
	local FIRST, frontsam = self.FIRST, self.ai.frontsam ---@type table, table? none in some specs
	self.ai.signalsam:FirstLab(self.teamId, FIRST.defId)
	if frontsam and frontsam:OfTeam(self.teamId) then
		frontsam:Settles(self.teamId)
	end
	self:labLine("first", FIRST.defId, FIRST.RECORDS, FIRST)
end

function LabsTM:airPlaced(COMMANDER) --the unit def ID of the lab of planes of COMMANDER that has a place; nil if none
	for _, UNIT in ipairs(self:labKinds(COMMANDER, true)) do
		if self.ai.placementtm:LabSite(UNIT.defId, COMMANDER) then
			return UNIT.defId
		end
	end
	return nil
end

--how much farther back than the most advanced of the alliance each team of SGO in it starts, by the distance from the
--middle of the map: team -> elmos, their sum and how many they are. A team whose start is not known counts as the most advanced
function LabsTM:airWeights()
	local alliesam = self.ai.alliesam
	local grid = self.ai.gridgm
	local midX, midZ = grid.gridSize * grid.gridSideX / 2, grid.gridSize * grid.gridSideZ / 2
	local FAR, least = {}, math.huge
	for _, team in ipairs(alliesam.TEAMS) do
		local x, z = alliesam:Start(team)
		FAR[team] = x and Toolbox.Distance(x, z, midX, midZ)
		least = math.min(least, FAR[team] or least)
	end
	local WEIGHTS, sum, count = {}, 0, 0
	for _, team in ipairs(alliesam.TEAMS) do
		if self.ai.ecoam:isOurs(team) then
			WEIGHTS[team] = FAR[team] and FAR[team] - least or 0
			sum, count = sum + WEIGHTS[team], count + 1
		end
	end
	return WEIGHTS, sum, count
end

--the team of the alliance that starts with the lab of planes, once a game, at the first lab of the first of our teams
--that asks (SignalsAM.airTeam; false for none). There is one with probability (players - 1) / 7, none in an alliance of
--less than 4: a chance in proportion to airWeights, the same for all if they start as far. placed: this team has no
--place for a lab of the land, so it is the one, with no draw; if that comes out after the draw there are two. A
--team drawn that has no place for the lab of planes starts on the land, and the alliance has none.
--"[SGO bb] <frame> <team> airstart players=5 prob=0.57 roll=0.31 weights=1:0,2:350,4:900 chose=4 why=draw"
function LabsTM:drawAir(placed)
	local signalsam = self.ai.signalsam
	if signalsam.airTeam ~= nil then
		return
	end
	local TEAMS = self.ai.alliesam.TEAMS
	local players = #TEAMS
	local prob = players < PLAYERS_LEAST and 0 or (players - PLAYERS_NONE) / (PLAYERS_ALL - PLAYERS_NONE)
	prob = (placed or AirSwitch.FORCED) and 1 or math.min(prob, 1)
	local WEIGHTS, sum, ours = self:airWeights()
	local roll, chosen = 0, placed and self.teamId or false ---@type number, integer|false
	if not placed then
		roll = math.random()
		local left = math.random()
		for _, team in ipairs(roll < prob and TEAMS or {}) do
			local part = WEIGHTS[team] and (sum > 0 and WEIGHTS[team] / sum or 1 / ours) or 0
			if part > 0 and left >= 0 then
				chosen, left = team, left - part
			end
		end
	end
	signalsam:AirTeam(chosen)
	if DebugGM.BLACKBOX then
		local LIST = {}
		for _, team in ipairs(TEAMS) do
			LIST[#LIST + 1] = WEIGHTS[team] and string.format("%d:%d", team, WEIGHTS[team]) or nil
		end
		local text = "players=%d prob=%.2f roll=%.2f weights=%s chose=%s why=%s"
		local why = placed and "place" or AirSwitch.FORCED and "forced" or "draw"
		text = string.format(text, players, prob, roll, table.concat(LIST, ","), tostring(chosen or "none"), why)
		DebugGM.BB(spGetGameFrame(), self.teamId, "airstart", text)
	end
end

--the unit def ID of another T1 lab to build: the lab of planes (AirLab), first; when every lab of ours that is ready
--has no army that reaches a target or hits the enemies (labs_composition.lua: the lines "none reaches" and "none hits"), the
--best of the other kinds that reaches; nil if none. Chosen once a turn at most, in ChoiceTurn, or at the first question
--after it if the labs stop reaching between two turns: the builders and the labs ask in any frame, and ChooseLab looks for the place of every kind. Its line is written when the choice changes
function LabsTM:NewLab()
	local air = self:AirLab()
	if air then
		return air
	end
	local HAVE = self:labsUnreached()
	if not HAVE then
		self.newLabId, self.newLabKnown, self.newLabWritten = nil, false, false
		return nil
	end
	if not self.newLabKnown then
		self.newLabKnown = true
		local before, RECORDS = self.newLabId, nil
		self.newLabId, RECORDS = self:ChooseLab(self.ai.builderstm.side, HAVE, false)
		if self.newLabId ~= before or not self.newLabWritten then
			self.newLabWritten = true
			self:labLine("none reaches", self.newLabId, RECORDS)
		end
	end
	return self.newLabId
end

--the T1 lab of planes to build (see AIR_LAB): its unit def ID; nil with the switch off, before an advanced lab of ours
--is finished, with one of ours already, or with none that has a place
function LabsTM:AirLab()
	if not AIR_LAB or not self:T2Finished() or self:hasLabOf("air") then
		return nil
	end
	return self:labOfKind("air")
end

--the unit def IDs of our labs if there is one ready and none of the ready ones has army; nil else
function LabsTM:labsUnreached()
	local HAVE, ready = {}, false
	for _, rec in pairs(self:Labs()) do
		local LAB = self.UNREACHED[rec.id]
		if rec.ready and not (LAB and LAB.army) then
			return nil
		end
		ready = ready or rec.ready
		HAVE[rec.UNIT.defId] = true
	end
	return ready and HAVE or nil
end

function INPUTS.newLab(self) --1 if another T1 lab is wanted (NewLab), else 0
	return self:NewLab() and 1 or 0
end

local NO_LAB = { score = 0, VALUES = {}, RESULTS = {}, weight = 0 } --the record of no lab chosen, for its line

local function labName(REC)
	return REC.UNIT.name
end

--"[SGO lab] team=1 frame=0 who=team chose=armlab score=0.62 top=armlab:0.62,armsy:0.00 why=vote:0.80>0.80,reach:1.00>1.00
--choice=first weight=1.00 out=armsy:place reach=armlab:1.00": the line of the choice (Utility.ChoiceLine), the kinds of
--lab scored the best first, the ones left out with why, the reach of the others. Of the first lab (FIRST) also "front=2
--frontreach=armlab:1.00,armvp:0.00 bots=1 vehicles=0": the front of the team (0: one for the map, or none), the part of the
--army of each lab with a place that gets there, the labs of bots and of vehicles counted (knownLabs), and, where they
--are mixed, "mix=armlab:1.00>0.50,armvp:0.95>0.95", the score of each before and after (mixLabs)
function LabsTM:labLine(why, defId, RECORDS, FIRST)
	if not DebugGM.LINES.lab then
		return
	end
	local CHOSEN, OUT, REACHES, GETS, MIX = NO_LAB, {}, {}, {}, {}
	for _, REC in ipairs(RECORDS) do
		CHOSEN = REC.UNIT.defId == defId and REC or CHOSEN
		OUT[#OUT + 1] = REC.out and REC.UNIT.name .. ":" .. REC.out or nil
		REACHES[#REACHES + 1] = not REC.out and string.format("%s:%.2f", REC.UNIT.name, REC.reach) or nil
		GETS[#GETS + 1] = REC.x and REC.front and string.format("%s:%.2f", REC.UNIT.name, REC.FRONTS[REC.front]) or nil
		MIX[#MIX + 1] = REC.mix and string.format("%s:%.2f>%.2f", REC.UNIT.name, REC.score, REC.mix) or nil
	end
	local more = "choice=%s weight=%.2f out=%s reach=%s"
	more = string.format(more, why, CHOSEN.weight, table.concat(OUT, ","), table.concat(REACHES, ","))
	if FIRST then
		local front, COUNT = RECORDS[1] and RECORDS[1].front or 0, FIRST.COUNT
		local text = " front=%d frontreach=%s bots=%d vehicles=%d mix=%s"
		local gets, mix = table.concat(GETS, ","), table.concat(MIX, ",")
		more = more .. string.format(text, front, gets, COUNT.bot or 0, COUNT.vehicle or 0, mix)
	end
	local UNIT = defId and self.ai.armygm.DEFS[defId] ---@type table?
	local chose = UNIT and UNIT.name or "none"
	local CONSIDERATIONS = CHOSEN == NO_LAB and {} or LAB_CONSIDERATIONS
	Spring.Echo(
		Utility.ChoiceLine(
			"lab",
			self.teamId,
			spGetGameFrame(),
			"team",
			chose,
			CHOSEN,
			CONSIDERATIONS,
			RECORDS,
			#RECORDS,
			labName,
			nil,
			more
		)
	)
end

-- the lab of planes (order 77)

local AIR_BATCH = { type = "army", size = 1 } ---@type table the batch of AirBatch, used again

--the batch of a lab of planes: with AirSwitch.ON a builder by the cadence of every lab, or the plane before it
--(BuilderBatch; order 147, pandaro); else a plane that AirTM wants (planeBatch), false if none (the lab stops); nil for a
--lab that makes no planes
function LabsTM:AirBatch(rec, executor)
	if not Toolbox.MakesAir(rec.UNIT, self.ai.armygm.UNITS) then
		return nil
	end
	local BUILDER = AirSwitch.ON and self:BuilderBatch(rec, executor)
	if BUILDER then
		rec.sinceBuilder = BUILDER.type ~= "builder" and rec.sinceBuilder or 0
		return BUILDER
	end
	return self:planeBatch(rec, executor)
end

--one unit of the kind that AirTM wants (AirWant: a scout is a batch of scouts, a fighter or a bomber of the army,
--airArmy) if executor:Accept takes it; false if none
function LabsTM:planeBatch(rec, executor)
	local kind = self.ai.airtm:AirWant()
	if not kind then
		return false
	end
	AIR_BATCH.type = kind == "scout" and "scout" or "army"
	return executor:Accept(AIR_BATCH, rec) and AIR_BATCH or false
end

-- the scouts of the opening (order 120, pandaro: how many is how aggressive the team starts)

local SCOUT_BATCH = { type = "scout", size = 1 } ---@type table the batch of ScoutBatch, used again

--the scouts of the opening, one batch, before any other unit of the first lab of the team that is ready; nil for the labs
--after it. Of a lab without scouts the one of its army with that role (standScout: corak, leggob; order 151, pandaro). The
--ones drawn, but no more than the metal of Openings.SCOUTS_TICKS armflea buys, one at least
function LabsTM:ScoutBatch(rec, executor)
	if self.scoutLab ~= nil then
		return nil
	end
	self.scoutLab = rec
	if executor:Accept(SCOUT_BATCH, rec) then
		local UNITS, UNIT = self.ai.armygm.UNITS, self.ai.armygm.DEFS[rec.chosenDefId]
		local most = Openings.SCOUTS_TICKS * UNITS.armflea.metalCost
		SCOUT_BATCH.size = math.min(self.openingScouts, math.max(1, math.floor(most / math.max(UNIT.metalCost, 1))))
		self.scoutsAsked = SCOUT_BATCH.size
		return SCOUT_BATCH
	end
	self:scoutsOver(rec, 0)
	return nil
end

--the lab rec makes no more scouts of the opening, if it was making them: all are out, or its queue is gone (it is dead, or
--idle), or it makes none. "[SGO bb] <frame> <team> openscouts lab=600 name=armlab drawn=4 asked=4 born=4", once a
--team; asked: what the metal leaves of the ones drawn
function LabsTM:scoutsOver(rec, born)
	if self.scoutLab ~= rec then
		return
	end
	self.scoutLab = false
	if DebugGM.BLACKBOX then
		local text = "lab=%d name=%s drawn=%d asked=%d born=%d"
		text = string.format(text, rec.id, rec.UNIT.name, self.openingScouts, self.scoutsAsked, born)
		DebugGM.BB(spGetGameFrame(), self.teamId, "openscouts", text)
	end
end

-- the cadence of the builders (order 64, pandaro: no least, no most)

local BUILDER_BATCH = { type = "builder", size = 1 }
--order 89 (pandaro: "a military unit, then a builder, then another military unit, and the ratio will begin to grow by the
--rules of before"): with fewer than Openings.FIRST_BUILDERS builders a T1 lab makes a soldier, one, then the builder;
--pandaro, 27 December: with no builder alive nor ordered, the builder at once, before any soldier
local SOLDIER_BATCH = { type = "army", size = 1 }
local BUILDERS_FIRST = 2 --the first builders of an advanced lab, at once; of a T1 lab Openings.FIRST_BUILDERS, one after a
--unit of it
local BUILDERS_AFTER = 3 --then a builder every alive + BUILDERS_AFTER units of the lab (4th after 6, ... 7th after 9)

local function firstBuilders(rec)
	return LotsGM.IsAdvanced(rec.UNIT) and BUILDERS_FIRST or Openings.FIRST_BUILDERS
end

--a builder is due for the lab rec: with the builders of its kind alive or ordered (Builders) fewer than
--firstBuilders, the lab started a unit since its last builder (order 89; an advanced lab, and a lab with none alive
--nor ordered, at once); else it started
--alive + BUILDERS_AFTER units since; with the alive and that count; false alone for a lab that makes no builders
function LabsTM:BuildersDue(rec)
	local kind = self:KindOf(rec)
	if not kind then
		return false
	end
	local alive, since = self:Builders(kind), rec.sinceBuilder or 0
	local after = alive + BUILDERS_AFTER
	if alive < firstBuilders(rec) then
		after = (alive == 0 or LotsGM.IsAdvanced(rec.UNIT)) and 0 or 1
	end
	return since >= after, alive, since
end

--a T1 lab makes no rez before its first builders (firstBuilders), alive or ordered
function LabsTM:RezWaits(rec)
	local kind = not LotsGM.IsAdvanced(rec.UNIT) and self:KindOf(rec)
	return kind and self:Builders(kind) < firstBuilders(rec) or false
end

--a batch of one builder if one is due (BuildersDue) and executor:Accept takes it; a line builder (alive, units since
--the last). Before each of the first ones (firstBuilders) but the first a soldier, whatever the vote and the group of
--raiders want (of a lab of planes, the plane that the air wants: planeBatch); a lab that can make no soldier (its army
--reaches nothing) makes the builder. nil else: the vote
function LabsTM:BuilderBatch(rec, executor)
	local due, alive, since = self:BuildersDue(rec)
	if not due and alive and alive < firstBuilders(rec) then
		local SOLDIER = nil ---@type table|false|nil
		if Toolbox.MakesAir(rec.UNIT, self.ai.armygm.UNITS) then
			SOLDIER = self:planeBatch(rec, executor)
		else
			SOLDIER = executor:Accept(SOLDIER_BATCH, rec) and SOLDIER_BATCH
		end
		if SOLDIER then
			return SOLDIER
		end
		due = true
	end
	if not due or not executor:Accept(BUILDER_BATCH, rec) then
		return nil
	end
	if DebugGM.BLACKBOX then
		local text = string.format("lab=%d alive=%d since=%d", rec.id, alive, since)
		DebugGM.BB(spGetGameFrame(), self.teamId, "builder", text)
	end
	return BUILDER_BATCH
end
