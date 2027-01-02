shard_include("toolbox")

--the register of the engagements of the alliance: which team of SGO took what, for the others to see. Intentions, not
--facts, so no perceiver holds them; and no choice is made here: who chooses writes, who asks reads. It has no turn: who
--sees an owner go away or come back tells it (TeamGone, TeamBack, EcoAM). It keeps too, for the lines of the
--black box only, the base and the builders that each team tells (ControlAM:WhereFor)
SignalsAM = class(Module)

--cells of the grid from a builder of a team of SGO within which a point is near it (NearBuilder): 600 elmos on the grid
--of 256, the distance the intruders were measured with
local BUILDER_NEAR = 2.34375 --@tune 1.5 4

local spGetUnitPosition = Spring.GetUnitPosition

function SignalsAM:Name()
	return "SignalsAM"
end

function SignalsAM:internalName()
	return "signalsam"
end

function SignalsAM:Scope()
	return "ally"
end

function SignalsAM:Init()
	self.CLAIM = {} ---@type table<integer, integer?> index -> the team that took it (Claim)
	self.CLAIM_ROLE = {} ---@type table<integer, string?> index -> its role, for the drawing
	self.CLAIMED = {} ---@type integer[] the cells taken, in order
	self.FREED = {} ---@type table<integer, table?> team dead -> the cells freed at its death, each with its role after it
	self.SCOUT_CELLS = {} ---@type table<integer, integer?> cell -> the team whose scout goes there (ScoutTo)
	--order 49: the commander of every team of SGO that expands or is the static, a point of its front line (CommanderAt)
	self.COMMANDER_X, self.COMMANDER_Z = {}, {} ---@type table<integer, number?>, table<integer, number?> team -> x, z
	--order 53: the place won by the push of every team of SGO, till its end, a point of its front line (PushAt)
	self.PUSH_X, self.PUSH_Z = {}, {} ---@type table<integer, number?>, table<integer, number?> team -> x, z
	--order 138: the points of the line of the alliance destroyed, that the team that had them still holds (PointFalls)
	self.FALLEN = {} ---@type table[]
	--order 138: the gather for a push of every team of SGO, till it goes or falls (GatherAt)
	self.GATHERS = {} ---@type table<integer, table?>
	self.commanderVersion = 0 ---@type integer one more at every change of a commander, of a push or of FALLEN
	--order 112: where the group of raiders of every team of SGO is, its middle; nil without one (GuardAt)
	self.GUARD_X, self.GUARD_Z = {}, {} ---@type table<integer, number?>, table<integer, number?> team -> x, z
	--order 150: where the army of every team of SGO is, its middle, nil without one (ArmyAt); and the targets of its push (StackIs)
	self.ARMY_X, self.ARMY_Z = {}, {} ---@type table<integer, number?>, table<integer, number?> team -> x, z
	self.STACKS = {} ---@type table<integer, table[]> team -> its TacticTM.STACK
	--order 151: what the raids of the alliance learned (RaidLearns), nil before the end of the first; and the metal of the
	--damage that they did and took while the cell was their target (RaidHits)
	self.raidMemory = nil ---@type number?
	self.RAID_DEALT, self.RAID_HURT = {}, {} ---@type table<integer, number?>, table<integer, number?> cell -> metal
	self.T2_LAB = {} ---@type table<integer, boolean?> team of SGO -> it has an advanced lab, or a builder took one
	self.airTeam = nil ---@type integer|false|nil the team that starts with the lab of planes (AirTeam); nil before the draw
	--order 156: the first lab of every team of SGO, from its order on, a unit def ID (FirstLab)
	self.FIRST_LABS = {} ---@type table<integer, integer?>
	self.TEAM_PLACES = {} ---@type table<integer, table?> team of SGO -> what it told of its places (teamPlaces)
end

-- the cells taken by the teams (decision 78)

function SignalsAM:Claim(i, teamId, role) --the cell i is taken by the team for the role (BuildingsTM:open), for good
	self.CLAIM[i], self.CLAIM_ROLE[i] = teamId, role
	self.CLAIMED[#self.CLAIMED + 1] = i
end

function SignalsAM:Owner(i) --the team that took the cell i, nil if none
	return self.CLAIM[i]
end

--dead, or no longer here (EcoAM:dropTeam): its cells are free, kept in mind for TeamBack; its raiders, its gather, the
--cells of its scouts and the points it held gone
function SignalsAM:TeamGone(teamId)
	local FREED = {} ---@type table
	for k = #self.CLAIMED, 1, -1 do
		local i = self.CLAIMED[k]
		if self.CLAIM[i] == teamId then
			FREED[#FREED + 1] = i
			FREED[#FREED + 1] = self.CLAIM_ROLE[i]
			self.CLAIM[i], self.CLAIM_ROLE[i] = nil, nil
			table.remove(self.CLAIMED, k)
		end
	end
	self.FREED[teamId] = FREED
	self.FIRST_LABS[teamId] = nil
	self:GuardAt(teamId, nil, nil)
	self:ArmyAt(teamId, nil, nil)
	self:GatherEnds(teamId, "dead")
	for n = #self.FALLEN, 1, -1 do
		if self.FALLEN[n].team == teamId then
			self:PointOut(self.FALLEN[n])
		end
	end
	for i, team in pairs(self.SCOUT_CELLS) do
		if team == teamId then
			self.SCOUT_CELLS[i] = nil
		end
	end
end

--alive again (EcoAM:newTeam): the cells freed at its death are its own again, but the ones that another team took since
function SignalsAM:TeamBack(teamId)
	local FREED = self.FREED[teamId]
	for k = 1, FREED and #FREED or 0, 2 do
		if not self.CLAIM[FREED[k]] then
			self:Claim(FREED[k], teamId, FREED[k + 1])
		end
	end
	self.FREED[teamId] = nil
end

function SignalsAM:DrawClaims(map, channel) --the cells taken, with their role and team, in the drawing of EcoAM
	for _, i in ipairs(self.CLAIMED) do
		local label = self.CLAIM_ROLE[i] .. " team " .. self.CLAIM[i]
		self.ai.gridgm:DrawCell(map, i, Toolbox.COLOURS.aquaGlass, label, channel)
	end
end

-- the cells where the scouts go (MilitaryTM:pickCell)

function SignalsAM:ScoutTo(i, teamId) --a scout of the team goes to the cell i: no other of the alliance does
	self.SCOUT_CELLS[i] = teamId
end

function SignalsAM:ScoutOff(i, teamId) --it no longer goes there; nothing if the cell is of another team since (TeamGone)
	if self.SCOUT_CELLS[i] == teamId then
		self.SCOUT_CELLS[i] = nil
	end
end

-- the points of the front line of their team (TacticTM:commanderPoints). The ones of a
-- dead team stay: who reads them leaves them out

--order 49: the commander of the team at x, z (the centre of its cell), a point of the front line of its team
--(TacticTM:makeLine); nil, nil if it is none
function SignalsAM:CommanderAt(team, x, z)
	if self.COMMANDER_X[team] ~= x or self.COMMANDER_Z[team] ~= z then
		self.COMMANDER_X[team], self.COMMANDER_Z[team] = x, z
		self.commanderVersion = self.commanderVersion + 1
	end
end

--orders 53, 104: the push of the team has won x, z, a point of the front line of the team
--(TacticTM:makeLine) until it ends; nil, nil at its end
function SignalsAM:PushAt(team, x, z)
	if self.PUSH_X[team] ~= x or self.PUSH_Z[team] ~= z then
		self.PUSH_X[team], self.PUSH_Z[team] = x, z
		self.commanderVersion = self.commanderVersion + 1
	end
end

--order 138 (pandaro): a point of the line of the alliance, an extractor or a tower of the team, was destroyed: it stays one,
--the same for all, until the team tells that it does not hold it (PointOut). POINT: team, mex (an extractor), x, z, halfX,
--halfZ (its footprint), frame
function SignalsAM:PointFalls(POINT)
	self.FALLEN[#self.FALLEN + 1] = POINT
	self.commanderVersion = self.commanderVersion + 1
end

function SignalsAM:PointOut(POINT)
	for n, OTHER in ipairs(self.FALLEN) do
		if OTHER == POINT then
			table.remove(self.FALLEN, n)
			self.commanderVersion = self.commanderVersion + 1
			return
		end
	end
end

-- the gathers for a push (TacticTM:pushStart)

--order 138 (pandaro): the army of the team gathers, and part of it, from 0 to 1, is together, its units far elmos
--from its middle on average. Its GATHER, a new one for every gather: team, part, far, still (it came no closer since its turn before), over
--(GatherEnds), nil till then; and of TacticTM:mayStart: waits, the GATHER of the team it waits for, and waitFrame
function SignalsAM:GatherAt(team, part, far)
	local GATHER = self.GATHERS[team]
	if not GATHER then
		GATHER = { team = team }
		self.GATHERS[team] = GATHER
	end
	GATHER.still = GATHER.far ~= nil and far >= GATHER.far
	GATHER.part, GATHER.far = part, far
	return GATHER
end

function SignalsAM:GatherEnds(team, how) --start, cancel or dead: who waits for it has its GATHER, and reads over
	local GATHER = self.GATHERS[team]
	if GATHER then
		GATHER.over = how
		self.GATHERS[team] = nil
	end
end

-- the groups of raiders

--order 112: the middle of the group of raiders of the team now (RaiderTM:guardLook), for the ones of the others to know
--which is closer to a leak (TacticTM:helpWhy); nil, nil with none
function SignalsAM:GuardAt(team, x, z)
	self.GUARD_X[team], self.GUARD_Z[team] = x, z
end

-- the armies, for the raids of the others (raider_raid.lua; order 150, pandaro)

function SignalsAM:ArmyAt(team, x, z) --the middle of the army of the team now (TacticTM:armyTurn); nil, nil with none
	self.ARMY_X[team], self.ARMY_Z[team] = x, z
end

function SignalsAM:StackIs(team, STACK) --once: the table that the team keeps the targets of its push in, empty out of one
	self.STACKS[team] = STACK
end

function SignalsAM:InStacks(i) --the cell i is a target of the push of a team alive
	for team, STACK in pairs(self.STACKS) do
		for n = 1, self.ai.alliesam.DEAD[team] and 0 or #STACK do
			if STACK[n].i == i then
				return true
			end
		end
	end
	return false
end

-- the raids (raider_raid.lua; order 151, pandaro), of all the teams together

function SignalsAM:RaidLearns(memory) --a raid is over: the part of the army of the enemy known that a raid finds, 0 to 1
	self.raidMemory = memory
end

function SignalsAM:RaidHits(i, dealt, hurt) --of a raid that has the cell i for target, wherever it is; it never fades
	self.RAID_DEALT[i] = (self.RAID_DEALT[i] or 0) + dealt
	self.RAID_HURT[i] = (self.RAID_HURT[i] or 0) + hurt
end

--the metal done over the one done and taken with the cell i for target, 1 with neither; and the two
function SignalsAM:RaidShare(i)
	local dealt, hurt = self.RAID_DEALT[i] or 0, self.RAID_HURT[i] or 0
	return dealt + hurt > 0 and dealt / (dealt + hurt) or 1, dealt, hurt
end

-- the advanced labs of the teams, for the gifts of the others (LabsTM)

function SignalsAM:SetT2Lab(team, has) --the team has an advanced lab, under way too, or a builder that goes to make it
	self.T2_LAB[team] = has
end

function SignalsAM:HasT2Lab(team)
	return self.T2_LAB[team] == true
end

--order 147 (pandaro): the team of SGO that starts with the lab of planes of the alliance, false for none (LabsTM:drawAir)
function SignalsAM:AirTeam(team)
	self.airTeam = team
end

--order 156 (pandaro): the team orders its first lab (LabsTM:FirstOrdered): the others count it before it is there
function SignalsAM:FirstLab(team, defId)
	self.FIRST_LABS[team] = defId
end

-- the base and the builders of the teams of SGO, for ControlAM:WhereFor, so only for the black box. The ones of a dead
-- team stay

function SignalsAM:TeamBase(teamId, zone) --the zone of its base (MilitaryTM, when its centre moves); 0 if not known
	self:teamPlaces(teamId).base = zone
end

function SignalsAM:TeamBuilder(teamId, unitID, came) --a builder of the team came, true, or went, false (BuildersTM)
	local BUILDERS = self:teamPlaces(teamId).BUILDERS
	for n, other in ipairs(BUILDERS) do
		if other == unitID then
			BUILDERS[n] = BUILDERS[#BUILDERS]
			BUILDERS[#BUILDERS] = nil
			break
		end
	end
	if came then
		BUILDERS[#BUILDERS + 1] = unitID
	end
end

function SignalsAM:teamPlaces(teamId) --made at the first thing the team tells
	local TEAM = self.TEAM_PLACES[teamId]
	if not TEAM then
		TEAM = {
			base = 0, ---@type integer
			BUILDERS = {}, ---@type integer[] unit IDs
			X = {}, ---@type number[] where the builders were at frame, the first placed of them
			Z = {}, ---@type number[]
			placed = 0, ---@type integer
			frame = -1, ---@type integer
		}
		self.TEAM_PLACES[teamId] = TEAM
	end
	return TEAM
end

function SignalsAM:BaseOf(teamId) --the zone of the base of the team; 0 if not told
	local TEAM = self.TEAM_PLACES[teamId]
	return TEAM and TEAM.base or 0
end

local function placeBuilders(TEAM, frame) --where its builders are now
	local placed = 0
	for _, unitID in ipairs(TEAM.BUILDERS) do
		local x, _, z = spGetUnitPosition(unitID)
		if x then
			placed = placed + 1
			TEAM.X[placed], TEAM.Z[placed] = x, z
		end
	end
	TEAM.placed, TEAM.frame = placed, frame
end

--within BUILDER_NEAR cells of a builder of the team; false if it told nothing. The engine is asked where the builders
--are once a frame
function SignalsAM:NearBuilder(teamId, x, z)
	local TEAM = self.TEAM_PLACES[teamId]
	if not TEAM then
		return false
	end
	local frame = self.game:Frame()
	if TEAM.frame ~= frame then
		placeBuilders(TEAM, frame)
	end
	local near = (BUILDER_NEAR * self.ai.gridgm.gridSize) ^ 2
	local X, Z = TEAM.X, TEAM.Z
	for k = 1, TEAM.placed do
		if (X[k] - x) ^ 2 + (Z[k] - z) ^ 2 <= near then
			return true
		end
	end
	return false
end
