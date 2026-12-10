---@diagnostic disable: undefined-field, need-check-nil, inject-field

local GAME_PATH = "luarules/gadgets/ai/shard_runtime/spring_lua/game.lua"

-- the eight values of Spring.GetTeamResources for each resource, all different
local RESOURCES = {
	metal = { 100, 1000, 11, 12, 13, 0.5, 1, 2 },
	energy = { 200, 2000, 21, 22, 23, 0.9, 3, 4 },
}

-- Loads game.lua over a fake engine and gives it the AI object `ai`; `calls` collects the GetTeamResources calls.
local function loadGame(ai, calls)
	local env = setmetatable({
		Shard = { resourceIds = { "metal", "energy" } },
		Spring = {
			GetTeamResources = function(teamID, name)
				calls[#calls + 1] = { teamID, name }
				return unpack(RESOURCES[name])
			end,
			GetUnitLosState = function(unitID, allyTeamID, raw)
				calls[#calls + 1] = { unitID, allyTeamID, raw }
				return 0
			end,
		},
	}, { __index = _G })
	local chunk = assert(loadfile(GAME_PATH))
	setfenv(chunk, env)
	local game = chunk()
	game.ai = ai
	return game
end

describe("game resources", function()
	it("keep the values of each resource apart, metal then energy", function()
		local game = loadGame({ id = 3 }, {})

		local metal = game:GetResourceByName("metal")
		local energy = game:GetResourceByName("energy")

		assert.equal(100, metal.currentLevel)
		assert.equal(200, energy.currentLevel)
	end)

	it("have the field names of the engine", function()
		local calls = {}
		local game = loadGame({ id = 3 }, calls)

		assert.same({
			currentLevel = 100,
			storage = 1000,
			pull = 11,
			income = 12,
			expense = 13,
			share = 0.5,
			sent = 1,
			received = 2,
		}, game:GetResourceByName("metal"))
		assert.same({ { 3, "metal" } }, calls)
	end)

	it("are two different tables in GetResources, by index in GetResource", function()
		local game = loadGame({ id = 3 }, {})

		local resources = game:GetResources()

		assert.are_not.equal(resources[1], resources[2])
		assert.equal(100, resources[1].currentLevel)
		assert.equal(200, resources[2].currentLevel)
		assert.equal(resources[2], game:GetResource(2))
	end)

	it("reuse the table of a resource from one call to the next", function()
		local game = loadGame({ id = 3 }, {})

		assert.equal(game:GetResourceByName("energy"), game:GetResourceByName("energy"))
	end)

	it("leave GetUnitLos raw unless told otherwise", function()
		local calls = {}
		local game = loadGame({ id = 3, allyId = 1 }, calls)

		game:GetUnitLos(40)
		game:GetUnitLos(41, false)

		assert.same({ { 40, 1, true }, { 41, 1, false } }, calls)
	end)

	it("are nil for an object without a team and for an unknown name", function()
		local calls = {}
		local shared = loadGame({ allyId = 0 }, calls)
		local game = loadGame({ id = 3 }, calls)

		assert.is_nil(shared:GetResourceByName("metal"))
		assert.is_nil(shared:GetResources())
		assert.is_nil(game:GetResourceByName("water"))
		assert.same({}, calls)
	end)
end)
