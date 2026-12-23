shard_include("toolbox")

--the register of the engagements of the alliance: which team of SGO took what, for the others to see. Intentions, not
--facts, so no perceiver holds them; and no choice is made here: who chooses writes, who asks reads. It has no turn: who
--sees an owner go away tells it (TeamGone, EcoAM; BlobGone, EnemyAM)
SignalsAM = class(Module)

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
	--order 49: the commander of every team of SGO that expands or is the static, a point of the front line (CommanderAt)
	self.COMMANDER_X, self.COMMANDER_Z = {}, {} ---@type table<integer, number?>, table<integer, number?> team -> x, z
	--order 53: the spot of the push of every team of SGO, from its arrive to its end, a point of the front line (PushAt)
	self.PUSH_X, self.PUSH_Z = {}, {} ---@type table<integer, number?>, table<integer, number?> team -> x, z
	self.commanderVersion = 0 ---@type integer one more at every change of a commander or of a push
	--the hunts of the alliance (order 84): blob id -> METAL, COUNT and ORDERED, team -> the metal and the number of its
	--hunters, and the metal of the raiders its labs make for the blob (LabsTM)
	self.HUNTED = {} ---@type table<integer, table?>
end

-- the cells taken by the teams (decision 78)

function SignalsAM:Claim(i, teamId, role) --the cell i is taken by the team for the role (BuildingsTM:open), for good
	self.CLAIM[i], self.CLAIM_ROLE[i] = teamId, role
	self.CLAIMED[#self.CLAIMED + 1] = i
end

function SignalsAM:Owner(i) --the team that took the cell i, nil if none
	return self.CLAIM[i]
end

function SignalsAM:TeamGone(teamId) --dead, or no longer here (EcoAM:dropTeam): the cells it took are free
	for k = #self.CLAIMED, 1, -1 do
		local i = self.CLAIMED[k]
		if self.CLAIM[i] == teamId then
			self.CLAIM[i], self.CLAIM_ROLE[i] = nil, nil
			table.remove(self.CLAIMED, k)
		end
	end
end

function SignalsAM:DrawClaims(map, channel) --the cells taken, with their role and team, in the drawing of EcoAM
	for _, i in ipairs(self.CLAIMED) do
		local label = self.CLAIM_ROLE[i] .. " team " .. self.CLAIM[i]
		self.ai.gridgm:DrawCell(map, i, Toolbox.COLOURS.aquaGlass, label, channel)
	end
end

-- the points of the front line (BuildingsTM:commanderPoints). The ones of a dead team stay: who reads them leaves them out

--order 49: the commander of the team at x, z (the centre of its cell), a point of the front line of the alliance
--(BuildingsTM:makeLine); nil, nil if it is none
function SignalsAM:CommanderAt(team, x, z)
	if self.COMMANDER_X[team] ~= x or self.COMMANDER_Z[team] ~= z then
		self.COMMANDER_X[team], self.COMMANDER_Z[team] = x, z
		self.commanderVersion = self.commanderVersion + 1
	end
end

--order 53: the push of the team has arrived at its spot x, z, a point of the front line of the alliance
--(BuildingsTM:makeLine) until it ends; nil, nil at its end
function SignalsAM:PushAt(team, x, z)
	if self.PUSH_X[team] ~= x or self.PUSH_Z[team] ~= z then
		self.PUSH_X[team], self.PUSH_Z[team] = x, z
		self.commanderVersion = self.commanderVersion + 1
	end
end

-- the hunters on the blobs of EnemyAM. The ones of a dead team stay in the account of the blob

--order 84: the hunters of the team on the blob id, their metal and their number (MilitaryTM, military_hunt.lua); the
--hunts of the teams of the alliance on a blob add up. A blob that goes takes them with it (BlobGone)
function SignalsAM:SetHunters(team, id, metal, count)
	local H = self:hunted(id, metal + count)
	if H then
		H.METAL[team], H.COUNT[team] = metal, count
	end
end

--order 84: the metal of the raiders that the labs of the team make for the blob id (LabsTM), while it is there
function SignalsAM:SetOrdered(team, id, metal)
	local H = self.ai.enemyam:BlobByID(id) and self:hunted(id, metal)
	if H then
		H.ORDERED[team] = metal
	end
end

function SignalsAM:hunted(id, some) --the account of the blob id; made if some is over 0; nil if none
	local H = self.HUNTED[id]
	if not H and some > 0 then
		H = { METAL = {}, COUNT = {}, ORDERED = {} }
		self.HUNTED[id] = H
	end
	return H
end

--the metal and the number of the hunters of the alliance on the blob id, but the ones of skipTeam (nil: of all), and the
--metal of the raiders made for it
function SignalsAM:Hunters(id, skipTeam)
	local H, metal, count, ordered = self.HUNTED[id], 0, 0, 0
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
	self.HUNTED[id] = nil
end
