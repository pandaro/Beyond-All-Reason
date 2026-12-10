---@diagnostic disable: undefined-field, need-check-nil, inject-field, call-non-callable

local RUNTIME_PATH = "luarules/gadgets/ai/shard_runtime/"

local CMD = { DGUN = 105, RECLAIM = 90, RESURRECT = 125 }
local MAX_UNITS = 32000
local UNIT_ID = 7
local TEAM = 2
local BUILDER_DEF = 1
local WALL_DEF = 2
local NO_DEF_UNIT = 999

-- ShardUnit, ShardUnitType and ShardSpringFeature over a fake engine. Every call to Spring goes to `world.calls`
-- as { name, args... }, every order to `world.orders` as { id, cmd, params }; nothing reads the globals ai, game
-- or map, which stay unset.
local function loadUnits()
	local world = { calls = {}, orders = {} }
	local function recorded(name, ...)
		local results = { ... }
		return function(...)
			world.calls[#world.calls + 1] = { name, ... }
			return unpack(results)
		end
	end
	local env = setmetatable({
		CMD = CMD,
		Game = { maxUnits = MAX_UNITS },
		UnitDefs = {
			[BUILDER_DEF] = { id = BUILDER_DEF, name = "builder", buildOptions = { WALL_DEF } },
			[WALL_DEF] = { id = WALL_DEF, name = "wall", buildOptions = {} },
		},
		FeatureDefs = { [3] = { name = "rock" } },
		Spring = {
			Echo = function() end,
			GetUnitDefID = function(unitID)
				return unitID ~= NO_DEF_UNIT and BUILDER_DEF or nil
			end,
			GetUnitTeam = function()
				return TEAM
			end,
			GetFeatureDefID = function()
				return 3
			end,
			GetUnitLosState = recorded("GetUnitLosState", 15),
			GetUnitBlocking = recorded("GetUnitBlocking", true),
			GetUnitHealth = recorded("GetUnitHealth", 50, 200, 0, 0, 1),
			GetUnitBuildFacing = recorded("GetUnitBuildFacing", 3),
			GetUnitResources = recorded("GetUnitResources", 1, 2, 3, 4),
			GetGameFrame = recorded("GetGameFrame", 450),
			GetUnitPosition = recorded("GetUnitPosition", 10, 20, 30),
		},
		Script = {
			LuaUI = setmetatable({}, {
				__call = function()
					return true
				end,
				__index = function(_, name)
					return function(...)
						world.calls[#world.calls + 1] = { name, ... }
					end
				end,
			}),
		},
	}, { __index = _G })
	env.UnitDefNames = { builder = env.UnitDefs[BUILDER_DEF], wall = env.UnitDefs[WALL_DEF] }
	for _, file in ipairs({ "class", "spring_lua/unittype", "spring_lua/unit", "spring_lua/feature" }) do
		local chunk = assert(loadfile(RUNTIME_PATH .. file .. ".lua"))
		setfenv(chunk, env)
		chunk()
	end
	local shardChunk = assert(loadfile(RUNTIME_PATH .. "spring_lua/shard.lua"))
	setfenv(shardChunk, env)
	env.Shard = shardChunk()
	env.Shard.resourceIds = { "metal", "energy" }
	env.Shard.AIsByTeamID = {
		[TEAM] = {
			game = {
				GiveOrder = function(_, id, cmd, params)
					world.orders[#world.orders + 1] = { id, cmd, params }
					return true
				end,
			},
		},
	}
	world.env = env
	world.unit = env.ShardUnit(UNIT_ID)
	return world
end

local function lastCall(world)
	return world.calls[#world.calls]
end

describe("ShardUnit", function()
	local world, unit

	before_each(function()
		world = loadUnits()
		unit = world.unit
	end)

	it("shares the cached type of its unit def", function()
		assert.equal(world.env.Shard:shardify_unittype(BUILDER_DEF), unit:Type())
		assert.equal(unit:Type(), world.env.ShardUnit(UNIT_ID + 1):Type())
	end)

	it("has no type, and raises no error, when the engine gives no unit def", function()
		assert.is_nil(world.env.ShardUnit(NO_DEF_UNIT):Type())
	end)

	it("asks GetLos of the ally team given, raw unless told otherwise", function()
		assert.equal(15, unit:GetLos(4))
		assert.same({ "GetUnitLosState", UNIT_ID, 4, true }, lastCall(world))

		unit:GetLos(4, false)
		assert.same({ "GetUnitLosState", UNIT_ID, 4, false }, lastCall(world))
	end)

	it("asks IsBlocking of its own unit", function()
		assert.is_true(unit:IsBlocking())
		assert.same({ "GetUnitBlocking", UNIT_ID }, lastCall(world))
	end)

	it("fires DGun as ManualFire", function()
		unit:DGun({ x = 1, y = 2, z = 3 })

		assert.same({ { UNIT_ID, CMD.DGUN, { 1, 2, 3 } } }, world.orders)
	end)

	it("reclaims a feature by its ID after the units", function()
		local feature = world.env.ShardSpringFeature()
		feature:Init(40)

		unit:Reclaim(feature)

		assert.equal("feature", feature.className)
		assert.same({ { UNIT_ID, CMD.RECLAIM, { 40 + MAX_UNITS } } }, world.orders)
	end)

	it("resurrects with Resurrect, the only name left", function()
		local feature = world.env.ShardSpringFeature()
		feature:Init(40)

		unit:Resurrect(feature)

		assert.same({ { UNIT_ID, CMD.RESURRECT, { 40 + MAX_UNITS } } }, world.orders)
		assert.is_nil(unit.Ressurect)
		assert.is_nil(unit.AreaRESURRECT)
	end)

	it("has no MorphInto nor IsMorphing, which no gadget handles", function()
		assert.is_nil(unit.MorphInto)
		assert.is_nil(unit.IsMorphing)
	end)

	it("gives the health values and the health ratio with GetHealthParams", function()
		assert.same({ 50, 200, 0, 0, 1, 0.25 }, { unit:GetHealthParams() })
		assert.is_nil(unit.GetHealtsParams)
	end)

	it("asks GetFacing of its own unit", function()
		assert.equal(3, unit:GetFacing())
		assert.same({ "GetUnitBuildFacing", UNIT_ID }, lastCall(world))
	end)

	it("stamps GetResourceUsage with the game frame", function()
		local usage = unit:GetResourceUsage(2)

		assert.same({ gameframe = 450, rate = 1, generation = 3, consumption = 4 }, usage)
	end)

	it("builds and checks a type given by name without the global game", function()
		assert.is_true(unit:CanBuild("wall"))
		assert.is_falsy(unit:CanBuild("builder"))

		unit:Build("wall", { x = 1, y = 2, z = 3 })

		assert.same({ { UNIT_ID, -WALL_DEF, { 1, 2, 3, 0 } } }, world.orders)
	end)

	it("draws and erases its highlight for its own team without the global ai", function()
		unit:DrawHighlight({ 1, 0, 0, 1 }, "label", 2)
		assert.same({ "ShardDrawAddUnit", UNIT_ID, { 1, 0, 0, 1 }, "label", TEAM, 2 }, lastCall(world))

		unit:EraseHighlight(nil, nil, 2)
		assert.same({ "ShardDrawEraseUnit", UNIT_ID, {}, nil, TEAM, 2 }, lastCall(world))
	end)
end)

describe("ShardUnitType", function()
	it("answers CanRepair and CanCapture from canRepair and canCapture", function()
		local world = loadUnits()
		local def = world.env.UnitDefs[BUILDER_DEF]
		def.canRepair, def.canCapture, def.canCloak = true, true, false

		local unitType = world.env.Shard:shardify_unittype(BUILDER_DEF)

		assert.is_true(unitType:CanRepair())
		assert.is_true(unitType:CanCapture())
	end)
end)
