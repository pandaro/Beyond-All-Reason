shard_include("toolbox")

--the roles of the builders and the kinds of the labs of the team (methods of TacticTM).
--after the opening a builder of level 1 has a post or helps (order 49, BuildersTM, builders_posts.lua): eco, expansion,
--static, or helper. An eco builder makes the jobs of the eco, never towers nor extractors (BuildersTM); one of the
--expansion takes the next extractor (PlacementTM:nextMex), the first tower of NEXT and the towers of PlacementTM in our
--area, and does not come back to the base for its jobs; a static the defences of the front and the rest of the role
--support of STAI (BuildersTM:staticJob). The commander works only where the team may (BuildingsTM:MayWork; order 43:
--CommanderB)
--TEMPORARY, all the numbers
--the energy of a builder of level 1 after the opening, by its role (RoleEnergy), before its other jobs; no cap on how many
--make it at once: every role by the rule of the energy (order 52, pandaro: TacticTM:EnergyWanted). And every role, the user (decision 61: the best metal storage is the solar panel): the metal level over WALL_METAL_LEVEL
--and the energy level under WALL_ENERGY_LEVEL
local WALL_METAL_LEVEL = 0.75 --@tune 0.5 0.9
local WALL_ENERGY_LEVEL = 0.25 --@tune 0.1 0.4
--metal and energy stored at this part of the storage or over (labsStocked)
local LAB_STOCK = 0.1 --@tune 0.05 0.5
local STOCKED = { "metal", "energy" } ---@type string[]
local NAVAL = { shp = true, sub = true } ---@type table<string, boolean> the mtypes of the army of a shipyard

local spGetGameFrame = Spring.GetGameFrame

local INPUTS = TacticTM.INPUTS

function TacticTM:airGo() --MilitaryTM:AirGo, 1 without it
	local militarytm = self.ai.militarytm ---@type table?
	return militarytm and militarytm.AirGo and militarytm:AirGo() or 1
end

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

-- the roles of the builders

--the role of a builder of BuildersTM: the commander of the expansion while it expands, else commander; an advanced builder is advanced; in the opening
--a builder of level 1 is of the opening; after it, its post (eco, expansion, static) or helper (BuildersB.post)
function TacticTM:BuilderRole(builder)
	if builder.isCommander then
		return builder.step == 1 and "expansion" or "commander" --CommanderB
	elseif TacticTM.IsAdvanced(builder.UNIT) then
		return "advanced"
	elseif not self:OpeningOver() then
		return "opening"
	end
	return builder.post or "helper"
end

--the builder of level 1, of role (BuilderRole), makes energy now: by the rule of the energy (energyWanted, order 52),
--or with the metal high and the energy low. Never an advanced builder: its energy is the option energy. With a fusion
--of ours finished, only by the rule of the energy (order 58: the storage under FUSION_ENERGY_LOW, as the option energy)
function TacticTM:RoleEnergy(role)
	if role == "advanced" then
		return false
	elseif self:Input("fusions") > 0 then
		return self:Input("energyWanted") == 1
	elseif self:Input("metalLevel") > WALL_METAL_LEVEL and self:Input("energyLevel") < WALL_ENERGY_LEVEL then
		return true
	end
	return self:Input("energyWanted") == 1
end

--with metal and energy in storage a lab alive always makes (the user, order 12): both levels at LAB_STOCK of the storage
--or over
function TacticTM:labsStocked()
	local economytm = self.ai.economytm
	for _, resource in ipairs(STOCKED) do
		local storage = economytm:Now(resource, "storage")
		if storage <= 0 or economytm:Now(resource, "level") < LAB_STOCK * storage then
			return false
		end
	end
	return true
end

-- the lines

function TacticTM:roleLine(event, text) --"[SGO tactic] team=1 frame=900 gift armack 5012 -> team 4"
	if DebugGM.LINES.tactic then
		Spring.Echo(string.format("[SGO tactic] team=%d frame=%d %s %s", self.teamId, spGetGameFrame(), event, text))
	end
end
