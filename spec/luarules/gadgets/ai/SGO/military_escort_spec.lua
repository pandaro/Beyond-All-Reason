---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- military_escort.lua (decision 67, order 14): the units of the squad that forms GUARD the builders in expansion
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD

describe("SGO military_escort", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table
	local SQUAD, list ---@type table, table
	local ROLES ---@type table<integer, string> unit ID of a builder -> its role

	-- a builder of ours at x, z with its role
	local function builder(id, role, x, z)
		SgoTeam.place(world, id, "armck", 1, x, z)
		ROLES[id] = role
		local LIST = world.ai.builderstm.LIST
		LIST[#LIST + 1] = { id = id, ready = true }
	end

	local seen = 0 -- the orders looked at by guards
	-- builder unit ID -> how many orders GUARD on it since the last call; the units have the command
	local function guards()
		local COUNT = {}
		for n = seen + 1, #world.orders do
			local order = world.orders[n]
			if order.commands[1] == CMD.GUARD then
				local target = order.params[1][1]
				COUNT[target] = (COUNT[target] or 0) + 1
				world.units[order.unit].cmd, world.units[order.unit].cmdParam = CMD.GUARD, target
			end
		end
		seen = #world.orders
		return COUNT
	end

	local function escortTurn()
		militarytm:lookEscorts()
		M.nextTurn()
		return militarytm:escortSquad(SQUAD)
	end

	-- a squad of 4 armpw that forms at the base, with no mission
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		list = M.army(4)
		M.atBase(list)
		M.turn()
		SQUAD = M.squadOf(list[1])
		ROLES = {}
		world.ai.builderstm.LIST = {}
		world.ai.tactictm.BuilderRole = function(_, BUILDER)
			return ROLES[BUILDER.id]
		end
		world.env.DebugGM.BLACKBOX = true
		seen = #world.orders
	end)

	-- order 23 (decision 82): the units stand in lines in front of their builder (a MOVE), no longer GUARD it
	it("splits the units in equal parts on the builders in expansion, the commander too; never on an eco", function()
		builder(601, "expansion", 500, 500)
		builder(602, "expansion", 900, 500)
		builder(603, "eco", 300, 300)
		assert.is_true(escortTurn())
		assert.same({ [601] = 2, [602] = 2 }, militarytm.ESCORTED)
		assert.is_true(SQUAD.escorting)
		assert.equal(4, #M.lines("escort unit=%d+ builder=60[12] count="))
		assert.same({}, guards()) -- no GUARD
	end)

	-- order 26: a unit leaves its builder only if the builder dies or leaves the expansion: no rebalancing
	it("gives the units of a dead builder to the others; a new builder takes only the units with none", function()
		builder(601, "expansion", 500, 500)
		builder(602, "expansion", 900, 500)
		escortTurn()
		table.remove(world.ai.builderstm.LIST, 2) -- 602 is dead
		assert.is_true(escortTurn())
		assert.same({ [601] = 4 }, militarytm.ESCORTED)
		assert.equal(4, #M.lines("escort unit=%d+ builder=601 count=")) -- its two units: two lines more
		builder(604, "expansion", 700, 700)
		escortTurn()
		assert.same({ [601] = 4, [604] = 0 }, militarytm.ESCORTED)
	end)

	it("with no builder in expansion: no escort, the squad forms at its rally point", function()
		builder(603, "eco", 300, 300)
		assert.is_false(escortTurn())
		assert.same({}, guards())
	end)

	it("ends with a mission: the units escort nobody", function()
		builder(601, "expansion", 500, 500)
		escortTurn()
		SQUAD.MISSION = { name = "attack" }
		militarytm:lookEscorts()
		assert.is_nil(list[1].escort)
		assert.is_false(SQUAD.escorting)
		assert.same({ [601] = 0 }, militarytm.ESCORTED)
	end)
end)
