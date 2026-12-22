shard_include("toolbox")

--the kinds of the labs of the team, and the lines (methods of TacticTM)
local NAVAL = { shp = true, sub = true } ---@type table<string, boolean> the mtypes of the army of a shipyard

local spGetGameFrame = Spring.GetGameFrame

local INPUTS = TacticTM.INPUTS

-- the kinds of the labs

--land, air (it makes planes) or water (most of its army are ships or subs), once a lab def
function TacticTM:LabKind(defId)
	local kind = self.KIND_OF_LAB[defId]
	if kind then
		return kind
	end
	local armygm = self.ai.armygm
	local UNIT = armygm.DEFS[defId]
	kind = "land"
	if Toolbox.MakesAir(UNIT, armygm.UNITS) then
		kind = "air"
	else
		local ARMY, naval = self.ai.lotsgm:Candidates(defId, "army") or {}, 0
		for _, armyId in ipairs(ARMY) do
			naval = naval + (NAVAL[armygm.DEFS[armyId].mtype] and 1 or 0)
		end
		kind = #ARMY > 0 and naval * 2 > #ARMY and "water" or "land"
	end
	self.KIND_OF_LAB[defId] = kind
	return kind
end

--the labs of level 1 of the kind that the commander and the builder of the team build, the cheapest first
function TacticTM:labsOfKind(kind)
	local FACTION = self.ai.builderstm.FACTION
	local UNITS, LIST, SEEN = self.ai.armygm.UNITS, {}, {}
	for _, builder in ipairs(FACTION and { FACTION.commander, FACTION.builder } or {}) do
		for _, name in ipairs(UNITS[builder] and UNITS[builder].BUILDS or {}) do
			local LAB = UNITS[name]
			if LAB and LAB.isFactory and (LAB.techLevel or 1) < 2 and not SEEN[name] then
				SEEN[name] = true
				if self:LabKind(LAB.defId) == kind then
					LIST[#LIST + 1] = LAB
				end
			end
		end
	end
	table.sort(LIST, function(a, b)
		return a.metalCost < b.metalCost or a.metalCost == b.metalCost and a.defId < b.defId
	end)
	return LIST
end

function TacticTM:hasLabOf(kind) --a lab of ours of the kind, built, under way or promised
	for _, rec in pairs(self.ai.labstm:Labs()) do
		if self:LabKind(rec.UNIT.defId) == kind then
			return true
		end
	end
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		if
			builder.job == "lab"
			and builder.defID
			and not builder.buildingID
			and self:LabKind(builder.defID) == kind
		then
			return true
		end
	end
	return false
end

--the lab of the land of tactic_labs.lua (ChooseLab, without the shipyards), or the cheapest lab of planes or shipyard
--with a place
function TacticTM:labOfKind(kind)
	if kind == "land" then
		local EXCEPT = {}
		for _, LAB in ipairs(self:labsOfKind("water")) do
			EXCEPT[LAB.defId] = true
		end
		return (self:ChooseLab(self.ai.builderstm.side, EXCEPT, true))
	end
	local COMMANDER = self.ai.armygm.UNITS[self.ai.builderstm.FACTION.commander]
	for _, LAB in ipairs(self:labsOfKind(kind)) do
		if self.ai.placementtm:LabSite(LAB.defId, COMMANDER) then
			return LAB.defId
		end
	end
end

--of the lab that asks: huge for a lab not of the land while a lab of ours of the land is ready (it makes no army), else 0
--(the split of the army by the flags of the roles, with the flags of the generalist alone). 0 for the team
function INPUTS.labRoleQuota(self, rec)
	if not rec or self:LabKind(rec.UNIT.defId) == "land" then
		return 0
	end
	for _, other in pairs(self.ai.labstm:Labs()) do
		if other.ready and self:LabKind(other.UNIT.defId) == "land" then
			return math.huge
		end
	end
	return 0
end

-- the lines

function TacticTM:roleLine(event, text) --"[SGO tactic] team=1 frame=900 gift armack 5012 -> team 4"
	if DebugGM.LINES.tactic then
		Spring.Echo(string.format("[SGO tactic] team=%d frame=%d %s %s", self.teamId, spGetGameFrame(), event, text))
	end
end
