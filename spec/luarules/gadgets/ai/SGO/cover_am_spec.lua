---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local LAND, DEEP = SgoAlly.LAND, SgoAlly.DEEP
local gasw = SgoAlly.gasw

describe("SGO CoverAM", function()
	local coveram ---@type table
	local alliesam ---@type table
	local world ---@type table

	before_each(function()
		alliesam, world = SgoAlly.new("allies_am", "AlliesAM")
		coveram = SgoAlly.add(world, "cover_am", "CoverAM")
	end)

	local function round() -- a turn for each of teams 1 and 2
		world:turn(alliesam)
		world:turn(alliesam)
	end

	local function cover(i)
		local COVER = coveram.COVER
		return gasw({ G = COVER.G:Get(i), A = COVER.A:Get(i), S = COVER.S:Get(i), W = COVER.W:Get(i) })
	end

	local function emptyCells()
		local empty = 0
		for i = 1, 12 do
			local CELL = cover(i)
			if CELL[1] == 0 and CELL[2] == 0 and CELL[3] == 0 and CELL[4] == 0 then
				empty = empty + 1
			end
		end
		return empty
	end

	it("is an ally module named coveram, without Update", function()
		assert.same({ "CoverAM", "coveram", "ally" }, { coveram:Name(), coveram:internalName(), coveram:Scope() })
		assert.equal(world.grid.Update, coveram.Update) -- the one of AIBase
	end)

	it("has the metal of the turrets of the alliance everywhere in their range, in the layers they hit", function()
		world:place(10, "turret", 1, LAND)
		world:place(11, "flak", 2, LAND)
		world:place(12, "torpedoes", 2, DEEP)
		world:place(13, "tank", 1, DEEP)
		round()

		assert.same({ 300, 400, 0, 300 }, cover(LAND))
		assert.same({ 300, 400, 0, 300 }, cover(world.grid:GridToIndex(3, 1)))
		assert.same({ 0, 400, 180, 180 }, cover(world.grid:GridToIndex(4, 2)))
		assert.same({ 0, 400, 180, 180 }, cover(DEEP))
	end)

	it("is 0 again when the turrets are gone", function()
		world:place(10, "turret", 1, LAND)
		world:place(11, "flak", 2, 6)
		world:place(12, "turret", 2, 6)
		round()
		round()
		assert.same({ 600, 400, 0, 600 }, cover(2))

		world.units[12] = nil
		round()
		assert.same({ 300, 400, 0, 300 }, cover(2))

		world.units[10], world.units[11] = nil, nil
		round()
		assert.equal(12, emptyCells())
	end)

	it("takes back to 0 what the floats leave", function()
		world:place(10, "turret", 1, LAND)
		round()
		coveram.COVER.G:Add(2, 0.4)
		coveram.COVER.G:Add(4, -0.4)
		world.units[10] = nil
		round()

		assert.equal(12, emptyCells())
	end)

	it("tells ControlAM the cells that come to or go back to 0, by layer, and only those", function()
		local function sorted(list)
			table.sort(list)
			return list
		end
		local cells = { 1, 2, 3, 4, 5, 7 } -- the range of 2 cells from the corner
		world:place(10, "turret", 1, LAND)
		round()
		assert.same(
			{ cells, {}, {}, cells },
			{ sorted(world.changed[1].G), world.changed[1].A, world.changed[1].S, sorted(world.changed[1].W) }
		)
		assert.equal(1, #world.changed)
		assert.same({}, coveram.COVER_CHANGED.G)

		world:place(11, "turret", 1, LAND)
		round()
		assert.same({ {}, {} }, { world.changed[2].G, world.changed[2].W })

		world.units[10] = nil
		round()
		assert.same({ {}, {} }, { world.changed[3].G, world.changed[3].W })

		world.units[11] = nil
		round()
		assert.same(
			{ cells, {}, {}, cells },
			{ sorted(world.changed[4].G), world.changed[4].A, world.changed[4].S, sorted(world.changed[4].W) }
		)
	end)

	it("draws only when asked, when a turret comes or goes", function()
		world:place(10, "torpedoes", 1, LAND)
		round()
		assert.same({}, world.drawings)

		coveram.drawDebug = true
		world:place(11, "torpedoes", 1, LAND)
		round()
		assert.same({ "EraseAll", 5 }, world.drawings[1])
		assert.equal(1 + 3, #world.drawings)
		round()
		assert.equal(1 + 3, #world.drawings)

		world.units[10], world.drawings = nil, {}
		round()
		assert.equal(1 + 3, #world.drawings)

		world.units[11], world.drawings = nil, {}
		world:place(12, "tank", 1, LAND)
		world:place(13, "turret", 1, LAND)
		round()
		assert.equal("cover G300 A0 S0 W300", world.drawings[#world.drawings][5])
	end)
end)
