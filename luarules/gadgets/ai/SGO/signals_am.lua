shard_include("toolbox")

--the register of the engagements of the alliance: which team of SGO took what, for the others to see. Intentions, not
--facts, so no perceiver holds them; and no choice is made here: who chooses writes, who asks reads. It has no turn: who
--sees an owner go away or come back tells it (TeamGone, TeamBack, EcoAM; BlobGone, EnemyAM). It keeps too, for the lines of the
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
	--order 49: the commander of every team of SGO that expands or is the static, a point of its front line (CommanderAt)
	self.COMMANDER_X, self.COMMANDER_Z = {}, {} ---@type table<integer, number?>, table<integer, number?> team -> x, z
	--order 53: the spot of the push of every team of SGO, from its arrive to its end, a point of its front line (PushAt)
	self.PUSH_X, self.PUSH_Z = {}, {} ---@type table<integer, number?>, table<integer, number?> team -> x, z
	self.commanderVersion = 0 ---@type integer one more at every change of a commander or of a push
	--the leaks of the alliance (order 84): blob id -> METAL, COUNT and ORDERED, team -> the metal and the number of its
	--interceptors, and the metal of the raiders its labs make for the blob (LabsTM)
	self.LEAKED = {} ---@type table<integer, table?>
	self.T2_LAB = {} ---@type table<integer, boolean?> team of SGO -> it has an advanced lab, or a builder took one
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

--dead, or no longer here (EcoAM:dropTeam): its cells are free, kept in mind for TeamBack; its leaks over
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
	for _, H in pairs(self.LEAKED) do
		H.METAL[teamId], H.COUNT[teamId], H.ORDERED[teamId] = nil, nil, nil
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

--order 53: the push of the team has arrived at its spot x, z, a point of the front line of the team
--(TacticTM:makeLine) until it ends; nil, nil at its end
function SignalsAM:PushAt(team, x, z)
	if self.PUSH_X[team] ~= x or self.PUSH_Z[team] ~= z then
		self.PUSH_X[team], self.PUSH_Z[team] = x, z
		self.commanderVersion = self.commanderVersion + 1
	end
end

-- the interceptors on the blobs of EnemyAM. The ones of a team that is gone leave the account of the blob (TeamGone)

--order 84: the interceptors of the team on the blob id, their metal and their number (MilitaryTM, military_intercept.lua);
--the ones of the teams of the alliance on a blob add up. A blob that goes takes them with it (BlobGone)
function SignalsAM:SetInterceptors(team, id, metal, count)
	local H = self:leaked(id, metal + count)
	if H then
		H.METAL[team], H.COUNT[team] = metal, count
	end
end

--order 84: the metal of the raiders that the labs of the team make for the blob id (LabsTM), while it is there
function SignalsAM:SetOrdered(team, id, metal)
	local H = self.ai.enemyam:BlobByID(id) and self:leaked(id, metal)
	if H then
		H.ORDERED[team] = metal
	end
end

function SignalsAM:leaked(id, some) --the account of the blob id; made if some is over 0; nil if none
	local H = self.LEAKED[id]
	if not H and some > 0 then
		H = { METAL = {}, COUNT = {}, ORDERED = {} }
		self.LEAKED[id] = H
	end
	return H
end

--the metal and the number of the interceptors of the alliance on the blob id, but the ones of skipTeam (nil: of all), and
--the metal of the raiders made for it
function SignalsAM:Interceptors(id, skipTeam)
	local H, metal, count, ordered = self.LEAKED[id], 0, 0, 0
	if not H then
		return 0, 0, 0
	end
	for team, part in pairs(H.METAL) do
		if team ~= skipTeam then
			metal, count = metal + part, count + H.COUNT[team]
		end
	end
	for team, part in pairs(H.ORDERED) do
		ordered = ordered + (team ~= skipTeam and part or 0)
	end
	return metal, count, ordered
end

function SignalsAM:BlobGone(id) --no blob has the id any more (EnemyAM:dropOld)
	self.LEAKED[id] = nil
end

-- the advanced labs of the teams, for the gifts of the others (LabsTM)

function SignalsAM:SetT2Lab(team, has) --the team has an advanced lab, under way too, or a builder that goes to make it
	self.T2_LAB[team] = has
end

function SignalsAM:HasT2Lab(team)
	return self.T2_LAB[team] == true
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
