---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local LAND, DEEP = SgoAlly.LAND, SgoAlly.DEEP
local gasw = SgoAlly.gasw

describe("SGO AlliesAM, the cover", function()
	local alliesam ---@type table
	local world ---@type table

	before_each(function()
		alliesam, world = SgoAlly.new("allies_am", "AlliesAM")
	end)

	local function round() -- a turn for each of teams 1 and 2
		world:turn(alliesam)
		world:turn(alliesam)
	end

	local function cover(i)
		local COVER = alliesam.COVER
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
		alliesam.COVER.G:Add(2, 0.4)
		alliesam.COVER.G:Add(4, -0.4)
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
		assert.same({}, alliesam.COVER_CHANGED.G)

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

	-- order 125
	it(
		"CellDefence: a tower counts once, under way, finished in the same frame and after the count; dead, no more",
		function()
			world.DEFS[world.ids.turret].category = "turret"
			local unit = world:place(10, "turret", 1, LAND)
			unit.nanoframe = true
			alliesam:UnitCreated(world:engineUnit(10), world.ids.turret, 1)
			assert.equal(300, alliesam:CellDefence(1, LAND))
			unit.nanoframe = nil
			alliesam:UnitBuilt(world:engineUnit(10), world.ids.turret, 1)
			assert.equal(300, alliesam:CellDefence(1, LAND))
			assert.equal(1, #world.changed)
			round()
			assert.equal(300, alliesam:CellDefence(1, LAND))
			alliesam:UnitDead(world:engineUnit(10))
			assert.equal(0, alliesam:CellDefence(1, LAND))
			assert.equal(2, #world.changed)
		end
	)

	it("Covered: a tower of the team there, under way or planned; with allied one there of any team", function()
		local turret, x, z = world.ids.turret, world.grid.CELLS[LAND].POS.x, world.grid.CELLS[LAND].POS.z
		world.DEFS[turret].category = "turret"
		local function covered(layer, apart) --for the team 1, for the team 2, and with the allies for the team 1
			local atX = x + (apart or 0)
			return {
				alliesam:Covered(1, layer or "G", atX, z),
				alliesam:Covered(2, layer or "G", atX, z),
				alliesam:Covered(1, layer or "G", atX, z, true),
			}
		end
		assert.same({ false, false, false }, covered())
		world:place(10, "turret", 2, LAND).nanoframe = true
		alliesam:UnitCreated(world:engineUnit(10), turret, 2)
		assert.same({ false, true, true }, covered("G", 500)) -- under way
		assert.same({ false, false, false }, covered("G", 501)) -- its range is 500
		assert.same({ false, false, false }, covered("A"))
		alliesam:UnitBuilt(world:engineUnit(10), turret, 2)
		assert.same({ false, true, true }, covered())
		alliesam:UnitDead(world:engineUnit(10))
		assert.same({ false, false, false }, covered())
		alliesam:Promise(1, 50, x, z, 16, 16, 300, turret, turret)
		assert.same({ true, false, true }, covered())
		alliesam:Unpromise(50)
		alliesam:Promise(2, 51, x, z, 16, 16, 300, turret, turret) -- the promise of an ally does not count
		assert.same({ false, true, false }, covered())
	end)

	it("HoldsPlace: a tower of the ground finished of any team of the alliance covers the point", function()
		local turret, flak, POS = world.ids.turret, world.ids.flak, world.grid.CELLS[LAND].POS
		world.DEFS[turret].category, world.DEFS[flak].category = "turret", "turret"
		world:place(10, "flak", 1, LAND) -- of the air alone
		alliesam:UnitCreated(world:engineUnit(10), flak, 1)
		alliesam:UnitBuilt(world:engineUnit(10), flak, 1)
		world:place(11, "turret", 2, LAND).nanoframe = true
		alliesam:UnitCreated(world:engineUnit(11), turret, 2)
		assert.is_false(alliesam:HoldsPlace(POS.x, POS.z)) -- under way
		world.units[11].nanoframe = nil
		alliesam:UnitBuilt(world:engineUnit(11), turret, 2)
		assert.is_true(alliesam:HoldsPlace(POS.x + 500, POS.z)) -- its range
		assert.is_false(alliesam:HoldsPlace(POS.x + 501, POS.z))
	end)

	it("CellDefence: the towers there of the alliance, the ones under way or promised of the team only", function()
		local turret, POS = world.ids.turret, world.grid.CELLS[LAND].POS
		world.DEFS[turret].category = "turret"
		local far = world.grid:GridToIndex(4, 3) -- out of the range of 500
		local function defence()
			return { alliesam:CellDefence(1, LAND), alliesam:CellDefence(2, LAND), alliesam:CellDefence(2, far) }
		end
		assert.same({ 0, 0, 0 }, defence())
		alliesam:Promise(2, 50, POS.x, POS.z, 16, 16, 300, nil, turret) -- a job that is not of a tower: it counts
		alliesam:Promise(1, 51, POS.x, POS.z, 16, 16, 300, nil, world.ids.mex)
		assert.same({ 0, 300, 0 }, defence())
		alliesam:Unpromise(50)
		world:place(10, "turret", 2, LAND).nanoframe = true
		alliesam:UnitCreated(world:engineUnit(10), turret, 2)
		assert.same({ 0, 300, 0 }, defence())
		world.units[10].nanoframe = nil
		alliesam:UnitBuilt(world:engineUnit(10), turret, 2)
		round()
		round()
		assert.same({ 300, 300, 0 }, defence())
	end)

	it("CellDefence: a finished tower defends a cell only if its range gets to the centre (order 131)", function()
		local turret = world.ids.turret -- its range is 500: 2 cells in COVER
		world.DEFS[turret].category = "turret"
		local inside, edge = world.grid:GridToIndex(2, 2), world.grid:GridToIndex(3, 1) -- 362 and 512 away
		world:place(10, "turret", 2, LAND)
		round()
		round()
		assert.same({ 300, 300 }, { alliesam.COVER.G:Get(inside), alliesam.COVER.G:Get(edge) })
		assert.same({ 300, 0 }, { alliesam:CellDefence(1, inside), alliesam:CellDefence(1, edge) }) -- of an ally
		assert.same({ 300, 0 }, { alliesam:CellDefence(2, inside), alliesam:CellDefence(2, edge) })
	end)

	-- order 131: what the others read of our towers, with a gun of LongGuns and with a tower as good
	it("a gun, promised, under way or finished, defends nothing: no territory, no breach, no choke, no cell", function()
		local turret, POS = world.ids.turret, world.grid.CELLS[LAND].POS
		world.DEFS[turret].category = "turret"
		world.env.VFS.Include("luarules/gadgets/ai/SGO/static_am.lua")
		local staticam = { SHUT = world.grid:NewDense(0), SHUT_LIST = {}, ai = world.ally }
		setmetatable(staticam, { __index = world.env.StaticAM })
		world.ally.alliesam = alliesam
		local function defends() -- by cell: COVER (ControlAM:TerritoryAt), CellDefence, Covered (OpenBreach, OpenChokes)...
			local SEEN = { version = alliesam.coverVersion, told = #world.changed, turrets = #alliesam.TURRET_LIST }
			for i = 1, world.grid.gridArea do
				local x, z = world.grid.CELLS[i].POS.x, world.grid.CELLS[i].POS.z
				local covered, held = alliesam:Covered(1, "G", x, z, true), alliesam:HoldsPlace(x, z)
				SEEN[i] = { cover(i), alliesam:CellDefence(1, i), covered, held, alliesam:TowerDistance(x, z) }
			end
			staticam:shutCells() -- the ways of the enemy that our towers close
			SEEN.shut = #staticam.SHUT_LIST
			return SEEN
		end
		local function stages(name) -- how many of the three stages change what is defended
			world.DEFS[turret].name = name
			alliesam.KEYS_OF = {}
			local BEFORE, changed = defends(), 0
			local function look()
				changed = changed + (pcall(assert.same, BEFORE, defends()) and 0 or 1)
			end
			alliesam:Promise(1, 50, POS.x, POS.z, 16, 16, 300, turret, turret)
			look()
			alliesam:Unpromise(50)
			world:place(10, "turret", 1, LAND).nanoframe = true
			alliesam:UnitCreated(world:engineUnit(10), turret, 1)
			look()
			world.units[10].nanoframe = nil
			alliesam:UnitBuilt(world:engineUnit(10), turret, 1)
			round()
			look()
			assert.equal(10, alliesam:List(1, "BUILDING")[1].id) -- it is there
			alliesam:UnitDead(world:engineUnit(10))
			world.units[10] = nil
			return changed
		end
		assert.equal(3, stages("turret"))
		for _, name in ipairs({ "armguard", "corpun", "legcluster", "armamb", "cortoast", "legacluster" }) do
			assert.equal(0, stages(name), name)
		end
		world.DEFS[turret].category = "lrpc" -- as ArmyGM
		for _, name in ipairs({ "armbrtha", "corint", "leglrpc" }) do
			assert.equal(0, stages(name), name)
		end
	end)

	it("RadarDistance: the radars of the alliance, there or promised by any team of it (order 128)", function()
		local radar, POS = world.ids.mex, world.grid.CELLS[LAND].POS
		world.DEFS[radar].category = "radar"
		local function distance() -- from 100 elmos beside the cell
			return alliesam:RadarDistance(POS.x + 100, POS.z)
		end
		assert.equal(math.huge, distance())
		alliesam:Promise(1, 50, POS.x + 100, POS.z + 300, 16, 16, 300, nil, radar)
		assert.equal(300, distance())
		alliesam:Promise(2, 52, POS.x + 100, POS.z + 200, 16, 16, 300, nil, radar)
		assert.equal(200, distance())
		alliesam:Unpromise(52)
		alliesam:Promise(2, 51, POS.x + 100, POS.z, 16, 16, 300, nil, world.ids.nano) -- no radar
		assert.equal(300, distance())
		world:place(10, "mex", 2, LAND).nanoframe = true
		alliesam:UnitCreated(world:engineUnit(10), radar, 2)
		assert.equal(100, distance()) -- under way, of an ally
		alliesam:UnitDead(world:engineUnit(10))
		assert.equal(300, distance())
		alliesam:Unpromise(50)
		assert.equal(math.huge, distance())
	end)

	it("TowerDistance: the towers of the ground of the alliance, there or promised; finished, only those", function()
		local turret, flak, POS = world.ids.turret, world.ids.flak, world.grid.CELLS[LAND].POS
		world.DEFS[turret].category, world.DEFS[flak].category = "turret", "turret"
		local function distances() -- all, and the finished ones alone, from 100 elmos beside the cell
			return { alliesam:TowerDistance(POS.x + 100, POS.z), alliesam:TowerDistance(POS.x + 100, POS.z, true) }
		end
		assert.same({ math.huge, math.huge }, distances())
		alliesam:Promise(1, 50, POS.x + 100, POS.z + 300, 16, 16, 300, turret, turret)
		alliesam:Promise(1, 51, POS.x + 100, POS.z + 10, 16, 16, 300, flak, flak) -- of the air alone
		alliesam:Promise(2, 52, POS.x + 100, POS.z + 20, 16, 16, 300, nil, world.ids.mex) -- no tower
		assert.same({ 300, math.huge }, distances())
		alliesam:Promise(2, 53, POS.x + 100, POS.z + 200, 16, 16, 300, turret, turret) -- of another team
		assert.same({ 200, math.huge }, distances())
		world:place(10, "turret", 2, LAND).nanoframe = true
		alliesam:UnitCreated(world:engineUnit(10), turret, 2)
		assert.same({ 100, math.huge }, distances()) -- under way
		world.units[10].nanoframe = nil
		alliesam:UnitBuilt(world:engineUnit(10), turret, 2)
		assert.same({ 100, 100 }, distances())
		alliesam:UnitDead(world:engineUnit(10))
		assert.same({ 200, math.huge }, distances())
	end)

	it("draws only when asked, at the end of every round", function()
		world:place(10, "torpedoes", 1, LAND)
		round()
		assert.same({}, world.drawings)

		alliesam.drawDebug = true
		alliesam.DRAW_LAYERS.units, alliesam.DRAW_LAYERS.cover = false, true
		world:place(11, "torpedoes", 1, LAND)
		round()
		assert.same({ "EraseAll", 6 }, world.drawings[1])
		assert.equal(1 + 3, #world.drawings)
		round()
		assert.equal(2 * (1 + 3), #world.drawings)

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
