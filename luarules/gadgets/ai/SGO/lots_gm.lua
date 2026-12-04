--the types of unit that a lab makes in a lot, and for every lab the units of each type that it can build, the cheapest
--first. They depend only on the unit data (ArmyGM), so they are made once for the game; what to make is for LabsTM
LotsGM = class(Module)

--TEMPORARY, until TacticTM (the ideas for the types: hp, speed, range and damage are not looked at): the types in order,
--the first that a unit matches is its type. A unit matches by its category (ArmyGM) or by its role (ArmyLists)
LotsGM.TYPES = {
	{ name = "builder", categories = { "con" } },
	{ name = "rez", categories = { "rez" } },
	{ name = "scout", roles = { "scout" } },
	{ name = "light", roles = { "raider" } },
	{ name = "medium", roles = { "battle", "artillery", "rocketer" } },
	{ name = "heavy", roles = { "break" } },
	{ name = "antiair", categories = { "antiair" }, roles = { "antiair" } },
}

function LotsGM:Name()
	return "LotsGM"
end

function LotsGM:internalName()
	return "lotsgm"
end

function LotsGM:Scope()
	return "global"
end

function LotsGM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("LotsGM START")
	self.TYPE_OF = {} ---@type table<integer, string?> unit def ID -> its type; nil if it is of none
	self.CANDIDATES = {} ---@type table<integer, table<string, integer[]>> lab def ID -> type -> unit def IDs by cost
	self:classify()
	self:candidates()
	self:EchoDebug("LotsGM STOP")
end

local function listed(LIST, value) --is value in LIST, which may be nil
	for _, item in ipairs(LIST or {}) do
		if item == value then
			return true
		end
	end
	return false
end

function LotsGM:classify() --the type of every unit that moves
	for defId, UNIT in ipairs(self.ai.armygm.DEFS) do
		if not UNIT.isImmobile then
			for _, TYPE in ipairs(LotsGM.TYPES) do
				if listed(TYPE.categories, UNIT.category) or UNIT.role and listed(TYPE.roles, UNIT.role) then
					self.TYPE_OF[defId] = TYPE.name
					break
				end
			end
		end
	end
end

function LotsGM:candidates() --for every lab (a factory of ArmyGM): what it builds of each type, by metal cost
	local armygm = self.ai.armygm
	local function cheaper(a, b)
		local costA, costB = armygm.DEFS[a].metalCost, armygm.DEFS[b].metalCost
		return costA < costB or costA == costB and a < b
	end
	for defId, UNIT in ipairs(armygm.DEFS) do
		if UNIT.isFactory then
			local LISTS = {} ---@type table<string, integer[]>
			for _, name in ipairs(UNIT.BUILDS) do
				local built = armygm.UNITS[name] ---@type table?
				local typeName = built and self.TYPE_OF[built.defId]
				if built and typeName then
					LISTS[typeName] = LISTS[typeName] or {}
					table.insert(LISTS[typeName], built.defId)
				end
			end
			for _, LIST in pairs(LISTS) do
				table.sort(LIST, cheaper)
			end
			self.CANDIDATES[defId] = LISTS
		end
	end
end

function LotsGM:TypeOf(defId) --the type of the unit, nil if it is of none
	return self.TYPE_OF[defId]
end

function LotsGM:Candidates(labDefId, typeName) --the unit def IDs the lab builds of the type, the cheapest first; nil if none
	local LISTS = self.CANDIDATES[labDefId]
	return LISTS and LISTS[typeName]
end
