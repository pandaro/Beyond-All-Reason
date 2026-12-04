---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- LotsGM on the units of the table of the T1 bot labs, with the roles of the real lists (army_lists.lua) and the
-- categories that ArmyGM gives them: what each lab builds of each type, the cheapest first
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local ROOT = "luarules/gadgets/ai/"

-- lab -> type -> {name, metal cost} in the order of the cost
local EXPECTED = {
	armlab = {
		builder = { { "armck", 110 } },
		rez = { { "armrectr", 130 } },
		scout = { { "armflea", 21 } },
		light = { { "armpw", 54 } },
		medium = { { "armrock", 120 }, { "armham", 130 } },
		heavy = { { "armwar", 270 } },
		antiair = { { "armjeth", 125 } },
	},
	corlab = {
		builder = { { "corck", 120 } },
		rez = { { "cornecro", 130 } },
		light = { { "corak", 43 } },
		medium = { { "corstorm", 110 }, { "corthud", 140 } },
		antiair = { { "corcrash", 125 } },
	},
	leglab = {
		builder = { { "legck", 100 } },
		rez = { { "legrezbot", 130 } },
		light = { { "leggob", 30 }, { "legcen", 140 } },
		medium = { { "leglob", 60 }, { "legbal", 160 } },
		heavy = { { "legkark", 310 } },
		antiair = { { "legaabot", 120 } },
	},
}
-- what ArmyGM says of a unit that the type does not tell by its role
local CATEGORY_OF = { builder = "con", rez = "rez", antiair = "antiair" }
-- units that a lab builds and no type wants: the engineers
local OTHERS = {
	armlab = { "armfark" },
	corlab = { "corfast" },
	leglab = { "legaceb" },
}

describe("SGO LotsGM", function()
	local world ---@type table
	local env ---@type table
	local lotsgm ---@type table
	local ids ---@type table<string, integer>

	-- the units of EXPECTED and OTHERS, with the roles of the real lists; labs first
	local function newArmy()
		local DEFS, UNITS, defIds = {}, {}, {}
		local function add(UNIT)
			UNIT.defId = #DEFS + 1
			DEFS[UNIT.defId], UNITS[UNIT.name] = UNIT, UNIT
			defIds[UNIT.name] = UNIT.defId
		end
		local ROLES = {}
		for role, names in pairs(env.ArmyLists) do
			for _, name in ipairs(names) do
				ROLES[name] = role
			end
		end
		local BUILDS = {}
		for lab, TYPES in pairs(EXPECTED) do
			BUILDS[lab] = {}
			for typeName, LIST in pairs(TYPES) do
				for _, ENTRY in ipairs(LIST) do
					table.insert(BUILDS[lab], ENTRY[1])
					add({
						name = ENTRY[1],
						metalCost = ENTRY[2],
						category = CATEGORY_OF[typeName] or "attack",
						role = not CATEGORY_OF[typeName] and ROLES[ENTRY[1]] or nil,
						isImmobile = false,
						BUILDS = {},
					})
				end
			end
			for _, name in ipairs(OTHERS[lab]) do
				table.insert(BUILDS[lab], name)
				add({ name = name, metalCost = 100, category = "engineer", isImmobile = false, BUILDS = {} })
			end
		end
		for lab, LIST in pairs(BUILDS) do
			table.sort(LIST) -- the names in a way that is not the order of the cost
			add({
				name = lab,
				metalCost = 500,
				category = "factory",
				isImmobile = true,
				isFactory = true,
				BUILDS = LIST,
			})
		end
		return { DEFS = DEFS, UNITS = UNITS }, defIds
	end

	before_each(function()
		world = SgoTeam.new({})
		env = world.env
		env.VFS.Include(ROOT .. "SGO/army_lists.lua")
		env.VFS.Include(ROOT .. "SGO/lots_gm.lua")
		local armygm
		armygm, ids = newArmy()
		lotsgm = env.LotsGM()
		lotsgm.ai, lotsgm.game = { armygm = armygm }, world.game
		lotsgm:Init()
	end)

	local function names(labName, typeName)
		local result = {}
		for _, defId in ipairs(lotsgm:Candidates(ids[labName], typeName) or {}) do
			result[#result + 1] = lotsgm.ai.armygm.DEFS[defId].name
		end
		return result
	end

	describe("the candidates of a lab", function()
		for lab, TYPES in pairs(EXPECTED) do
			it("are the units of the table for " .. lab .. ", the cheapest first", function()
				for typeName, LIST in pairs(TYPES) do
					local expected = {}
					for _, ENTRY in ipairs(LIST) do
						expected[#expected + 1] = ENTRY[1]
					end
					assert.are.same(expected, names(lab, typeName), lab .. " " .. typeName)
				end
			end)
		end

		it("are none for a type that the lab does not build: no scout and no heavy in the corlab", function()
			assert.is_nil(lotsgm:Candidates(ids.corlab, "scout"))
			assert.is_nil(lotsgm:Candidates(ids.corlab, "heavy"))
		end)

		it("leave out the units of no type: an engineer", function()
			assert.is_nil(lotsgm:TypeOf(ids.armfark))
			assert.are.equal("light", lotsgm:TypeOf(ids.armpw))
		end)

		it("are made for the factories only", function()
			assert.is_nil(lotsgm:Candidates(ids.armpw, "light"))
		end)

		it("take the first type that a unit matches", function()
			assert.are.equal("builder", lotsgm:TypeOf(ids.armck))
			assert.are.equal("heavy", lotsgm:TypeOf(ids.armwar))
			assert.are.equal("antiair", lotsgm:TypeOf(ids.armjeth))
		end)
	end)

	describe("the roles of the real lists", function()
		it("are the ones of the types that the table says, and the units are there", function()
			local ROLES = {}
			for role, list in pairs(env.ArmyLists) do
				for _, name in ipairs(list) do
					ROLES[name] = role
				end
			end
			local TYPE_ROLES = {}
			for _, TYPE in ipairs(env.LotsGM.TYPES) do
				TYPE_ROLES[TYPE.name] = TYPE.roles
			end
			for lab, TYPES in pairs(EXPECTED) do
				for typeName, LIST in pairs(TYPES) do
					for _, ENTRY in ipairs(LIST) do
						if not CATEGORY_OF[typeName] then
							local found = false
							for _, role in ipairs(TYPE_ROLES[typeName]) do
								found = found or ROLES[ENTRY[1]] == role
							end
							assert.is_true(found, lab .. " " .. ENTRY[1] .. " is " .. tostring(ROLES[ENTRY[1]]))
						end
					end
				end
			end
		end)
	end)
end)
