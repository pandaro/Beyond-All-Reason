shard_include("toolbox")

--the role of the team (the user, 9 December 2026): the flags of StrategyAM, read when they change (FlagsVersion), mix
--the profiles of the roles (TacticTM.PROFILES): the weight of every option and the shares of the metal are the mean of
--the ones of the roles, each by its flag. Without StrategyAM, generalist 100. A role whose flag is at its LAB_MIN has a
--lab of its own (air: a lab of planes; water: a shipyard; front: a lab of the land), the option lab:role; under it, no
--lab but towers of the role (tactic_orders.lua). The army of the labs is split between the roles of the labs by their
--flags (labRoleQuota). A flag that comes to DRASTIC: once, the labs that do not serve the role are reclaimed and the
--builders work only for the role (Stopped)
--TEMPORARY, all the numbers
local LAB_MIN = { front = 30, air = 30, water = 30 } ---@type table<string, integer> the flag of a role that has its lab
local DRASTIC = 100 --@tune 50 100 the flag that makes a drastic action, once a role
local ROLE_HALF_LIFE = 2700 --@tune 1350 5400 frames: the army made by the labs of every role counts half after so long (labRoleQuota)
local ROLE_RECHECK = 900 --@tune 450 1800 frames between two choices of the lab of a role
--TEMPORARY, the user: after the opening the builders of level 1 alive, in the order they came out, are eco one every
--ECO_EVERY, the first of them (decision 68: the 1st, the 4th, the 7th...: with 1 to 3, 1; with 4 to 6, 2); the others
--and the commander expansion. When one dies the row is shorter and the places are counted again (BuilderRole).
--An eco builder makes the jobs of the eco, never towers nor extractors (BuildersTM); one of the expansion takes the next
--extractor (PlacementTM:nextMex), the first tower of NEXT and the towers of PlacementTM in our area, and does not come
--back to the base for its jobs. The commander works only where it may (BuildersTM:CommanderMay)
local ECO_EVERY = 3 --@tune 2 6
--pandaro (order 25): two builders of level 1 static, fixed, that make the defences and the rest of the role support of
--STAI (BuildersTM:staticJob). The first is the first builder of level 1 out of the row of the eco (an eco builder never
--becomes static) after the STATIC_AFTER[1]th builder of the expansion out, the second after the STATIC_AFTER[2]th: the
--builders of level 1 that were ever of the expansion, the commander not. One that dies leaves its place to the next of
--level 1 that comes out, not of the eco; none is taken among the ones alive. A static is out of the row of the eco
--(rowPlace) and is not escorted (MilitaryTM:expanding)
local STATIC_AFTER = { 3, 5 } ---@type integer[]
--the energy of a builder of level 1 after the opening, by its role (RoleEnergy), before its other jobs; no cap on how many
--make it at once. Eco, of STAI (taskshst.lua, solar of the role eco): the energy level under ECO_ENERGY_LEVEL, or the
--energy asked over ECO_ENERGY_FLOW times the energy spent (pull / expense, 1 with nothing spent) with the energy level
--under ECO_FLOW_LEVEL (it is asked more than it is spent and the storage is really being used: with the metal short
--the energy is not spent and the storage overflows), or the income under ECO_ENERGY_INCOME
local ECO_ENERGY_LEVEL = 0.75 --@tune 0.5 0.9
local ECO_ENERGY_FLOW = 1.25 --@tune 1 1.5
local ECO_FLOW_LEVEL = 0.5 --@tune 0.25 0.75
local ECO_ENERGY_INCOME = 50 --@tune 30 100
local EXPANSION_ENERGY_LEVEL = 0.05 --@tune 0.02 0.1 expansion and the commander, of STAI (solar of the role expansion)
--every role, the user (decision 61: the best metal storage is the solar panel): the metal level over WALL_METAL_LEVEL
--and the energy level under WALL_ENERGY_LEVEL
local WALL_METAL_LEVEL = 0.75 --@tune 0.5 0.9
local WALL_ENERGY_LEVEL = 0.25 --@tune 0.1 0.4
--the batches of the labs are not stopped by an urgent order while metal and energy stored are at this part of the
--storage or over (labsStocked)
local LAB_STOCK = 0.1 --@tune 0.05 0.5
local STOCKED = { "metal", "energy" } ---@type string[]
--the kind of lab of every role: of the land, of planes, a shipyard; and the flags each kind serves
local LAB_KIND = { front = "land", eco = "land", generalist = "land", air = "air", water = "water" } ---@type table<string, string>
local LAB_KINDS = { "land", "air", "water" } ---@type string[]
local ROLE_NAMES = { "front", "air", "eco", "water", "generalist" } ---@type string[] as StrategyAM.FLAG_NAMES
local LAB_ROLES = { "front", "air", "water" } ---@type string[] the roles with a lab of their own
local SHARE_NAMES = { "eco", "defence", "army" } ---@type string[]
local NAVAL = { shp = true, sub = true } ---@type table<string, boolean> the mtypes of the army of a shipyard

local spGetGameFrame = Spring.GetGameFrame

local INPUTS = TacticTM.INPUTS
local PROFILES = TacticTM.PROFILES

TacticTM.LAB_MIN, TacticTM.DRASTIC = LAB_MIN, DRASTIC

--the profile of the flags (role -> points, that add up to 100) in OUT: the weights and the shares after the opening are
--the mean of the ones of the roles by their flags; the opening is the same for all. Without flags, generalist
function TacticTM.Mix(FLAGS, OUT)
	local total = 0
	for _, role in ipairs(ROLE_NAMES) do
		total = total + (FLAGS[role] or 0)
	end
	local WEIGHTS, AFTER = OUT.WEIGHTS, OUT.SHARES.after
	for name in pairs(WEIGHTS) do
		WEIGHTS[name] = nil
	end
	for _, name in ipairs(SHARE_NAMES) do
		AFTER[name] = 0
	end
	for _, role in ipairs(ROLE_NAMES) do
		local part = total > 0 and (FLAGS[role] or 0) / total or role == "generalist" and 1 or 0
		local PROFILE = PROFILES[role] --[[@as table]]
		if part > 0 then
			for name, weight in pairs(PROFILE.WEIGHTS) do
				WEIGHTS[name] = (WEIGHTS[name] or 0) + part * weight
			end
			for _, name in ipairs(SHARE_NAMES) do
				AFTER[name] = AFTER[name] + part * PROFILE.SHARES.after[name]
			end
		end
	end
	OUT.SHARES.opening = PROFILES.generalist.SHARES.opening
	return OUT
end

function TacticTM:initRoles()
	self.FLAGS = { generalist = 100 } ---@type table<string, integer> the flags of the team, a copy
	self.flagsVersion = -1 ---@type integer of StrategyAM, at the last read
	self.flagsRead = false ---@type boolean
	---@type table the profile of the team: the mix of the ones of the roles
	self.PROFILE = { SHARES = { after = {} }, layer = "G", WEIGHTS = {} }
	self.WEIGHTS = self.PROFILE.WEIGHTS ---@type table<string, number>
	TacticTM.Mix(self.FLAGS, self.PROFILE)
	self.DRASTIC_DONE = {} ---@type table<string, boolean> role -> its drastic action was done
	self.drasticRole = nil ---@type string? the role of the last drastic action
	self.RECLAIM = {} ---@type table<integer, boolean?> unit ID of a lab of ours to reclaim for a drastic action
	self.ROLE_MADE = { land = 0, air = 0, water = 0 } ---@type table<string, number> the army made by kind, halved
	self.roleMadeFrame = 0 ---@type integer
	self.KIND_OF_LAB = {} ---@type table<integer, string?> lab def ID -> land, air or water
	self.roleLabId, self.roleLabFrame = nil, 0 ---@type integer?, integer the lab of a role to build, and when chosen
	self.roleLabRole = nil ---@type string?
	self.ECO = {} ---@type table<integer, boolean?> unit ID of a builder of ours of the role eco (BuilderRole)
	self.ecoVersion = -1 ---@type integer BuildersTM.version when the eco were looked at
	self.STATIC = {} ---@type table<integer, integer?> unit ID of a static builder of ours -> its place in STATIC_AFTER
	self.STATIC_OF = {} ---@type table<integer, integer?> place in STATIC_AFTER -> the unit ID of its static builder
	self.ROLED = {} ---@type table<integer, boolean?> unit ID of a builder of the row that had a role after the opening
	self.EXPANDED = {} ---@type table<integer, boolean?> unit ID of a builder of level 1 that was ever of the expansion
	self.expansionMade = 0 ---@type integer the builders of EXPANDED
	self.NEW = {} ---@type table[] the builders with no role yet, in the order they came out (ecoCheck), used again
end

-- the flags

--in the turn: the flags of StrategyAM when they changed; the profile mixed again, and a flag that came to DRASTIC
function TacticTM:watchRoles()
	local strategyam = self.ai.strategyam
	local version = strategyam and strategyam:FlagsVersion(self.teamId)
	if not version or version == self.flagsVersion then
		return
	end
	self.flagsVersion = version
	local FLAGS = strategyam:Flags(self.teamId)
	if not FLAGS then
		return
	end
	local BEFORE, first = self.FLAGS, not self.flagsRead
	self.flagsRead, self.FLAGS = true, {}
	for name, value in pairs(FLAGS) do
		self.FLAGS[name] = value
	end
	TacticTM.Mix(self.FLAGS, self.PROFILE)
	self.roleLabFrame = 0
	self:rolesLine()
	for _, role in ipairs(ROLE_NAMES) do
		local arrived = (self.FLAGS[role] or 0) >= DRASTIC and (BEFORE[role] or 0) < DRASTIC
		if arrived and not first and role ~= "generalist" then
			self:drastic(role)
		end
	end
end

function TacticTM:Flags() --the flags of the team now: do not change them
	return self.FLAGS
end

--the flags that a kind of lab serves; of the air, by the stop of the air (MilitaryTM:AirGo, T81)
function TacticTM:flagOfKind(kind)
	local total = 0
	for _, role in ipairs(ROLE_NAMES) do
		total = total + (LAB_KIND[role] == kind and (self.FLAGS[role] or 0) or 0)
	end
	return kind == "air" and total * self:airGo() or total
end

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

function TacticTM:hasLabOf(kind) --a lab of ours of the kind, built, under way or promised, not to reclaim
	for _, rec in pairs(self.ai.labstm:Labs()) do
		if not self.RECLAIM[rec.id] and self:LabKind(rec.UNIT.defId) == kind then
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

--the unit def ID of the lab of a role to build, and the role: of the roles whose flag is at their LAB_MIN, the highest
--flag first, the first without a lab of its kind; nil if none. After a drastic action, only of its role. Chosen again
--every ROLE_RECHECK, and when the flags change
function TacticTM:RoleLab()
	local frame = spGetGameFrame()
	if not self.ai.builderstm.FACTION or frame < self.roleLabFrame then
		return self.roleLabId, self.roleLabRole
	end
	self.roleLabFrame = frame + ROLE_RECHECK
	local before = self.roleLabId
	local chosen, chosenRole, best = nil, nil, 0 ---@type integer?, string?, number
	for _, role in ipairs(LAB_ROLES) do
		local flag = (self.FLAGS[role] or 0) * (role == "air" and self:airGo() or 1)
		local allowed = not self.drasticRole or self.drasticRole == role
		if allowed and flag >= LAB_MIN[role] and flag > best and not self:hasLabOf(LAB_KIND[role]) then
			local defId = self:labOfKind(LAB_KIND[role])
			if defId then
				chosen, chosenRole, best = defId, role, flag
			end
		end
	end
	self.roleLabId, self.roleLabRole = chosen, chosenRole
	if chosen and chosen ~= before then
		local UNIT = self.ai.armygm.DEFS[chosen] ---@type table
		self:roleLine("lab", string.format("role=%s lab=%s", chosenRole, UNIT.name))
	end
	return self.roleLabId, self.roleLabRole
end

function INPUTS.roleLab(self) --1 if the lab of a role is wanted (RoleLab), else 0
	return self:RoleLab() and 1 or 0
end

-- the army of the labs, split by the flags

function TacticTM:decayRoles(frame) --the army made, halved every ROLE_HALF_LIFE
	local factor = 0.5 ^ ((frame - self.roleMadeFrame) / ROLE_HALF_LIFE)
	self.roleMadeFrame = frame
	for _, kind in ipairs(LAB_KINDS) do
		self.ROLE_MADE[kind] = self.ROLE_MADE[kind] * factor
	end
end

function TacticTM:roleCreated(UNIT, builderId) --a unit of the army of a lab of ours: its metal for the kind of the lab
	local rec = builderId and self.ai.labstm and self.ai.labstm:Labs()[builderId]
	if not rec or self.ai.lotsgm:PurposeOf(UNIT.defId) ~= "army" then
		return
	end
	self:decayRoles(spGetGameFrame())
	local kind = self:LabKind(rec.UNIT.defId)
	self.ROLE_MADE[kind] = self.ROLE_MADE[kind] + UNIT.metalCost
end

--of the lab that asks: the part of the army made by the labs of its kind over the part of the flags of its kind among
--the kinds of our labs that are ready; 0 without army made, or without flags of the kinds of our labs; huge if its kind
--has no flag while another has. 0 for the team
function INPUTS.labRoleQuota(self, rec)
	if not rec then
		return 0
	end
	self:decayRoles(spGetGameFrame())
	local READY, flags = {}, 0
	for _, other in pairs(self.ai.labstm:Labs()) do
		local kind = self:LabKind(other.UNIT.defId)
		if other.ready and not READY[kind] then
			READY[kind] = true
			flags = flags + self:flagOfKind(kind)
		end
	end
	local made = self.ROLE_MADE.land + self.ROLE_MADE.air + self.ROLE_MADE.water
	local kind = self:LabKind(rec.UNIT.defId)
	local target = flags > 0 and self:flagOfKind(kind) / flags or 0
	if flags == 0 then
		return 0
	elseif target == 0 then
		return math.huge
	end
	return made > 0 and self.ROLE_MADE[kind] / made / target or 0
end

-- the drastic actions

--a flag came to DRASTIC, once a role: the ready labs of ours of the kinds that do not serve the role are reclaimed (but
--the last one that makes our builders: else the team would have none), and the builders work only for the role
function TacticTM:drastic(role)
	if self.DRASTIC_DONE[role] then
		return
	end
	self.DRASTIC_DONE[role], self.drasticRole = true, role
	local keeps, LIST = false, {}
	for _, rec in pairs(self.ai.labstm:Labs()) do
		local builders = self.ai.lotsgm:Candidates(rec.UNIT.defId, "builder")
		local serves = self:LabKind(rec.UNIT.defId) == LAB_KIND[role]
		if rec.ready and not serves then
			self.RECLAIM[rec.id] = true
		elseif builders and #builders > 0 then
			keeps = true
		end
	end
	if not keeps then --no lab left that makes builders: the one of the lowest ID that does stays
		local kept = nil ---@type integer?
		for id in pairs(self.RECLAIM) do
			local rec = self.ai.labstm:Labs()[id]
			local builders = rec and self.ai.lotsgm:Candidates(rec.UNIT.defId, "builder")
			if builders and #builders > 0 and (not kept or id < kept) then
				kept = id
			end
		end
		if kept then
			self.RECLAIM[kept] = nil
		end
	end
	for id in pairs(self.RECLAIM) do
		LIST[#LIST + 1] = id
	end
	table.sort(LIST)
	self.roleLabFrame = 0
	self:roleLine("drastic", string.format("%s reclaim=%s", role, #LIST > 0 and table.concat(LIST, ",") or "none"))
end

function TacticTM:DrasticLab() --a lab of ours to reclaim for a drastic action, the lowest ID; nil if none
	local found = nil ---@type integer?
	for id in pairs(self.RECLAIM) do
		if self.ai.labstm:Labs()[id] and (not found or id < found) then
			found = id
		end
	end
	return found
end

--the role of a builder of BuildersTM, eco, expansion or static (see ECO_EVERY, STATIC_AFTER): the commander is of the
--expansion, an advanced builder is advanced; in the opening a builder of level 1 is of the opening; after it, eco,
--static or expansion (ecoCheck)
function TacticTM:BuilderRole(builder)
	if builder.isCommander then
		return "expansion"
	elseif TacticTM.IsAdvanced(builder.UNIT) then
		return "advanced"
	elseif not self:OpeningOver() then
		return "opening"
	end
	self:ecoCheck()
	return self.ECO[builder.id] and "eco" or self.STATIC[builder.id] and "static" or "expansion"
end

--the eco and the static, when the builders change (BuildersTM.version). The static that died leave their places. The
--builders of level 1 out with no role yet, in the order they came out: static if not eco by their place, with a place
--of STATIC_AFTER free whose count of builders of the expansion is made. Then the eco: of the builders of the row alive
--(not static), in the order they came out (BuildersB.exit), the 1st, the 1st + ECO_EVERY... (decision 68). A line eco
--for one that becomes eco, expansion for one that leaves it or is new, static for a new static
function TacticTM:ecoCheck()
	local builderstm, ECO = self.ai.builderstm, self.ECO
	if builderstm.version == self.ecoVersion then
		return
	end
	self.ecoVersion = builderstm.version
	for unitID in pairs(ECO) do
		if not builderstm.BUILDERS[unitID] then
			ECO[unitID] = nil
		end
	end
	for unitID in pairs(self.ROLED) do
		if not builderstm.BUILDERS[unitID] then --an ID used again is a new builder
			self.ROLED[unitID], self.EXPANDED[unitID] = nil, nil
		end
	end
	for unitID, slot in pairs(self.STATIC) do
		if not builderstm.BUILDERS[unitID] then
			self.STATIC[unitID], self.STATIC_OF[slot] = nil, nil
			self:roleLine("staticdead", string.format("unit=%d slot=%d", unitID, slot))
		end
	end
	self:newRoles()
	for _, builder in ipairs(builderstm.LIST) do
		local place = self:rowPlace(builder)
		local eco = place ~= nil and (place - 1) % ECO_EVERY == 0
		if place and not eco and not self.EXPANDED[builder.id] then
			self.EXPANDED[builder.id], self.expansionMade = true, self.expansionMade + 1
		end
		if eco ~= (ECO[builder.id] == true) or place and not self.ROLED[builder.id] then
			self:roleLine(eco and "eco" or "expansion", string.format("unit=%d place=%d", builder.id, place or 0))
		end
		ECO[builder.id] = eco or nil
		self.ROLED[builder.id] = place and true or self.ROLED[builder.id]
	end
end

local function byExit(a, b)
	return a.exit < b.exit
end

--the builders of the row with no role yet, in the order they came out: one that is not eco by its place, with a place
--of STATIC_AFTER free and at least as many builders of the expansion made, becomes static; the others count for the
--expansion as they come
function TacticTM:newRoles()
	local NEW, count = self.NEW, 0
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		if self:inRow(builder) and not self.ROLED[builder.id] then
			count = count + 1
			NEW[count] = builder
		end
	end
	for n = #NEW, count + 1, -1 do
		NEW[n] = nil
	end
	table.sort(NEW, byExit)
	for _, builder in ipairs(NEW) do
		local place = self:rowPlace(builder) --[[@as integer]]
		local slot = (place - 1) % ECO_EVERY ~= 0 and self:freeStatic() or nil
		if slot then
			self.STATIC[builder.id], self.STATIC_OF[slot], self.ROLED[builder.id] = slot, builder.id, true
			self:roleLine("static", string.format("unit=%d slot=%d expansion=%d", builder.id, slot, self.expansionMade))
		elseif (place - 1) % ECO_EVERY ~= 0 and not self.EXPANDED[builder.id] then
			self.EXPANDED[builder.id], self.expansionMade = true, self.expansionMade + 1
		end
	end
end

function TacticTM:freeStatic() --the first place of STATIC_AFTER with no static whose builders of the expansion were made
	for slot, after in ipairs(STATIC_AFTER) do
		if not self.STATIC_OF[slot] and self.expansionMade >= after then
			return slot
		end
	end
end

function TacticTM:inRow(builder) --of level 1, not the commander, came out, not static
	return builder.exit ~= nil
		and not builder.isCommander
		and not TacticTM.IsAdvanced(builder.UNIT)
		and not self.STATIC[builder.id]
end

--the place of the builder in the row of the builders of level 1 alive that came out, by their order; nil if not in it
function TacticTM:rowPlace(builder)
	if not self:inRow(builder) then
		return nil
	end
	local place = 1
	for _, other in ipairs(self.ai.builderstm.LIST) do
		if other ~= builder and self:inRow(other) and other.exit < builder.exit then
			place = place + 1
		end
	end
	return place
end

--energy asked over energy spent (pull / expense); 1 with nothing spent
function TacticTM:energyAskedSpent()
	local economytm = self.ai.economytm
	local expense = economytm:Now("energy", "expense")
	if expense <= 0 then
		return 1
	end
	return economytm:Now("energy", "pull") / expense
end

--the builder of level 1, of role (BuilderRole), makes energy now: by the rule of its role (see ECO_ENERGY_LEVEL), or
--with the metal high and the energy low whatever its role. Never an advanced builder: its energy is the option energy.
--Never once a fusion of ours is finished (order 34, as the option energy)
function TacticTM:RoleEnergy(role)
	local energyLevel = self:Input("energyLevel")
	if role == "advanced" or self:Input("fusions") > 0 then
		return false
	elseif self:Input("metalLevel") > WALL_METAL_LEVEL and energyLevel < WALL_ENERGY_LEVEL then
		return true
	elseif role == "eco" then
		return energyLevel < ECO_ENERGY_LEVEL
			or (energyLevel < ECO_FLOW_LEVEL and self:energyAskedSpent() > ECO_ENERGY_FLOW)
			or self:Input("energyIncome") < ECO_ENERGY_INCOME
	end
	return energyLevel < EXPANSION_ENERGY_LEVEL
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

function TacticTM:roleDead(unitID)
	if self.RECLAIM[unitID] then
		self.RECLAIM[unitID] = nil
		self:roleLine("reclaimed", string.format("lab=%d", unitID))
	end
end

--the option is not done now: every one but the orders and the army while an urgent order stops the spending
--(EconomyTM:Blocked), but the batches of the labs and the nano turrets (order 13) with metal and energy in storage
--(labsStocked); after a drastic action, the labs of the land of both levels for a role that is not of the land
function TacticTM:Stopped(RECORD)
	local family = RECORD.family
	if family ~= "army" and RECORD.name ~= "order" and self.ai.economytm:Blocked() then
		if family ~= "batch" and RECORD.name ~= "buildpower" or not self:labsStocked() then
			return true
		end
	end
	local role = self.drasticRole
	return role ~= nil and (RECORD.name == "lab" or RECORD.name == "lab:t2") and LAB_KIND[role] ~= "land"
end

-- the lines

--"[SGO tactic] team=1 frame=0 flags front=100 air=0 eco=0 water=0 generalist=0 shares=0.30/0.20/0.50"
function TacticTM:rolesLine()
	local PARTS = {}
	local AFTER = self.PROFILE.SHARES.after ---@type table<string, number>
	for n, role in ipairs(ROLE_NAMES) do
		PARTS[n] = role .. "=" .. (self.FLAGS[role] or 0)
	end
	local text = "%s shares=%.2f/%.2f/%.2f"
	self:roleLine("flags", string.format(text, table.concat(PARTS, " "), AFTER.eco, AFTER.defence, AFTER.army))
end

function TacticTM:roleLine(event, text) --"[SGO tactic] team=1 frame=900 drastic air reclaim=5012"
	if DebugGM.LINES.tactic then
		Spring.Echo(string.format("[SGO tactic] team=%d frame=%d %s %s", self.teamId, spGetGameFrame(), event, text))
	end
end
