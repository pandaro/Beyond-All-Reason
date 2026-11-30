---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, LAND, DEEP = SgoAlly.ENEMY_TEAM, SgoAlly.LAND, SgoAlly.DEEP
local gas = SgoAlly.gas

describe("SGO AlliesAM", function()
	local alliesam ---@type table
	local world ---@type table

	before_each(function()
		alliesam, world = SgoAlly.new("allies_am", "AlliesAM")
	end)

	local function round() -- a turn for each of teams 1 and 2
		alliesam:Update()
		alliesam:Update()
	end

	local function own(teamId, i)
		return world.grid:GetCell(i, alliesam.OWN[teamId])
	end

	local function ally(i)
		return world.grid:GetCell(i, alliesam.ALLY)
	end

	it("is an ally module named alliesam", function()
		assert.same({ "AlliesAM", "alliesam", "ally" }, { alliesam:Name(), alliesam:internalName(), alliesam:Scope() })
	end)

	it("counts armed and unarmed, mobile and immobile apart, by layer", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "con", 1, LAND)
		world:place(12, "plane", 1, LAND)
		world:place(13, "turret", 1, LAND)
		world:place(14, "lab", 1, LAND)
		world:place(15, "sub", 1, DEEP)
		round()

		local CELL = own(1, LAND)
		assert.same({ 100, 80, 0 }, gas(CELL.ARMED))
		assert.same({ 60, 0, 0 }, gas(CELL.UNARMED))
		assert.same({ 300, 0, 0 }, gas(CELL.TURRETS))
		assert.same({ 700, 0, 0 }, gas(CELL.BUILDINGS))
		assert.same({ 0, 0, 200 }, gas(own(1, DEEP).ARMED))
	end)

	it("counts layer X by the water of the cell", function()
		world:place(10, "amphibious", 1, LAND)
		world:place(11, "amphibious", 1, DEEP)
		world:place(12, "mex", 1, DEEP)
		round()

		assert.same({ 150, 0, 0 }, gas(own(1, LAND).ARMED))
		assert.same({ 0, 0, 150 }, gas(own(1, DEEP).ARMED))
		assert.same({ 0, 0, 50 }, gas(own(1, DEEP).BUILDINGS))
	end)

	it("has OWN for every team of the alliance and ALLY for all of them, without the enemies", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "tank", 2, LAND)
		world:place(12, "con", 2, 5)
		world:place(13, "tank", ENEMY, LAND)
		round()

		assert.same({ 100, 0, 0 }, gas(own(1, LAND).ARMED))
		assert.same({ 100, 0, 0 }, gas(own(2, LAND).ARMED))
		assert.same({ 200, 0, 0 }, gas(ally(LAND).ARMED))
		assert.same({ 60, 0, 0 }, gas(ally(5).UNARMED))
		assert.is_nil(alliesam.OWN[ENEMY])
		assert.is_nil(own(1, 5))
	end)

	it("counts one team a turn, and ALLY changes when all of them are counted", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "tank", 2, LAND)
		alliesam:Update()
		assert.same({ 100, 0, 0 }, gas(own(1, LAND).ARMED))
		assert.is_nil(own(2, LAND))
		assert.is_nil(ally(LAND))

		alliesam:Update()
		assert.same({ 200, 0, 0 }, gas(ally(LAND).ARMED))

		world:place(11, "tank", 2, 5)
		alliesam:Update()
		assert.same({ 200, 0, 0 }, gas(ally(LAND).ARMED))
	end)

	it("starts again every round: a unit that moves or dies leaves nothing behind", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "tank", 2, LAND)
		round()
		world:place(10, "tank", 1, 5)
		world.units[11] = nil
		round()

		assert.is_nil(own(1, LAND))
		assert.is_nil(own(2, LAND))
		assert.same({ 5 }, alliesam.ALLY.LIST)
		assert.same({ 100, 0, 0 }, gas(ally(5).ARMED))
		round()
		assert.same({ 5 }, alliesam.ALLY.LIST)
		assert.same({ 100, 0, 0 }, gas(ally(5).ARMED))
	end)

	it("skips what is being built, the hats and what is out of the map", function()
		world:place(10, "lab", 1, LAND).nanoframe = true
		world:place(11, "hat", 1, LAND)
		world:place(12, "plane", 1, LAND).z = 5000
		round()

		assert.same({}, alliesam.OWN[1].LIST)
		assert.same({}, alliesam.ALLY.LIST)
	end)

	it("marks the cells in the order of the units", function()
		for unitID, i in ipairs({ 7, 3, 12, 3, 1 }) do
			world:place(unitID, "tank", unitID % 2 + 1, i)
		end
		round()

		assert.same({ 3, 7, 12, 1 }, alliesam.ALLY.LIST)
	end)

	it("draws only when asked, once a round", function()
		world:place(10, "tank", 1, LAND)
		round()
		assert.same({}, world.drawings)

		alliesam.drawDebug = true
		round()
		assert.same({ "EraseAll", 12 }, world.drawings[1])
		assert.equal(2, #world.drawings)
	end)
end)
