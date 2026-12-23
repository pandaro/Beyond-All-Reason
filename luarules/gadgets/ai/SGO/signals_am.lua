shard_include("toolbox")

--the register of the engagements of the alliance: which team of SGO took what, for the others to see. Intentions, not
--facts, so no perceiver holds them; and no choice is made here: who chooses writes, who asks reads. It has no turn: who
--sees an owner go away tells it (TeamGone, EcoAM)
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
