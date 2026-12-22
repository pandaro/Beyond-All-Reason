---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO PlacementTM", function()
	local world ---@type table
	local placementtm ---@type table
	local ids ---@type table<string, integer>

	before_each(function()
		world = SgoTeam.new({
			{ x = 300, y = 10, z = 300 },
			{ x = 500, y = 10, z = 300 },
			{ x = 1000, y = 10, z = 700 },
		})
		ids = world.ids
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		placementtm = world.ai.placementtm
		SgoTeam.place(world, 20, "armck", 1)
		SgoTeam.behaviour(world, 20) -- the side of the team
	end)

	-- order 73 (pandaro): the economy on the free place closest to a nano turret of ours finished
	describe("the economy near the nano turrets (order 73)", function()
		local UNIT, buildingstm, first

		local function nano(unitID, X, Z) -- finished in the cell X, Z of the grid
			SgoTeam.place(world, unitID, "armnanotc", world.grid:GridToIndex(X, Z))
			SgoTeam.finished(world, unitID)
		end

		before_each(function()
			UNIT = world.ai.armygm.UNITS.armck
			buildingstm = world.ai.buildingstm
			assert.is_truthy(placementtm:Place("lab", ids.armlab, 99, UNIT)) -- the first cell of the base
			first = buildingstm:firstCell()
		end)

		it("none without a nano turret finished: nil, nothing taken; no distance", function()
			assert.is_nil(placementtm:EcoPlace("solar", ids.armsolar, 98, UNIT, true))
			assert.equal(-1, placementtm:NanoDistance(500, 500))
		end)

		for _, step in ipairs({ { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } }) do
			it(
				string.format(
					"a nano turret %d, %d cells away: the cell that opens is the closest to it",
					step[1],
					step[2]
				),
				function()
					local X, Z = world.grid:IndexToGrid(first)
					if not world.grid:IsCellInGrid(X + step[1], Z + step[2]) then
						return
					end
					nano(701, X + step[1], Z + step[2])
					local NANO = world.units[701]
					local function away(i) -- the distance from the middle of the cell i to the nano turret
						local POS = world.grid.CELLS[i].POS
						return math.sqrt((POS.x - NANO.x) ^ 2 + (POS.z - NANO.z) ^ 2)
					end
					local least = math.huge
					for k = 1, buildingstm:candidates("solar") do
						local i = buildingstm.CANDIDATES[k]
						if buildingstm:canOpen(i, "solar", ids.armsolar, UNIT) then
							least = math.min(least, away(i))
						end
					end
					local key, x, z = placementtm:EcoPlace("solar", ids.armsolar, 98, UNIT, true)
					assert.is_truthy(key)
					local i = math.floor(key / 256)
					assert.equal("solar", buildingstm.OPEN:Get(i).role)
					assert.near(least, away(i), 1e-9)
					assert.near(math.sqrt((x - NANO.x) ^ 2 + (z - NANO.z) ^ 2), placementtm:NanoDistance(x, z), 1e-9)
				end
			)
		end
	end)

	describe("the road of a builder (order 31)", function()
		local function threatAt(x, z)
			world.threat[world.grid:RawPosToIndex(x, z)] = 10
		end

		it("goes straight without threat, else by the road of the costs if it has none, else there is none", function()
			local UNIT = world.ai.armygm.UNITS.armck
			local x, z = world.units[20].x, world.units[20].z
			assert.equal(0, placementtm:SafeRoad(UNIT, x, z, 900, 650))
			threatAt((x + 900) / 2, (z + 650) / 2)
			world.costPaths["900 650"] = { 900, 128 }
			assert.equal(2, placementtm:SafeRoad(UNIT, x, z, 900, 650))
			assert.same({ 900, 128, 900, 650 }, placementtm.SAFE_ROAD)
			threatAt(900, 128)
			assert.is_nil(placementtm:SafeRoad(UNIT, x, z, 900, 650))
			-- the cell where it stands does not count
			world.threat = {}
			threatAt(x, z)
			assert.equal(0, placementtm:SafeRoad(UNIT, x, z, 900, 650))
		end)

		it("leaves a spot that it reaches only through a threat", function()
			local x, z = world.units[20].x, world.units[20].z
			local builder = world.ai.builderstm.BUILDERS[20]
			assert.is_true(placementtm:safeSpot(builder, x, z, 3))
			threatAt((x + 1000) / 2, (z + 700) / 2)
			assert.is_false(placementtm:safeSpot(builder, x, z, 3))
		end)
	end)

	describe("the room of a tower", function()

		it("is only out of half the range of the new one from our towers of its type (orders 34, 45)", function()
			local range = world.DEFS[ids.armllt].RANGE.G * 0.5 -- SAME_APART on the ground
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			assert.is_false(placementtm:TowerRoom(ids.armllt, "G", 1000, 900 - range))
			assert.is_true(placementtm:TowerRoom(ids.armllt, "G", 1000, 900 - range - 1))
			local LIST = world.ai.builderstm.LIST
			local planned = { id = 77, job = "defence", x = 200, z = 700, defID = ids.armllt } -- on its way to make one
			LIST[#LIST + 1] = planned
			assert.is_false(placementtm:TowerRoom(ids.armllt, "G", 200, 700))
			assert.is_true(placementtm:TowerRoom(ids.armllt, "G", 200, 700, 77)) -- its own
			planned.job = "llt" -- the one of the base
			assert.is_false(placementtm:TowerRoom(ids.armllt, "G", 200, 700))
			assert.is_true(placementtm:TowerRoom(ids.armllt, "G", 200, 700, 77))
			LIST[#LIST] = nil
		end)

		it("for a tower of another type is only out of TOWER_APART, 130 (order 44)", function()
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			assert.is_false(placementtm:TowerRoom(ids.armrl, "A", 1000, 900 - 130))
			assert.is_true(placementtm:TowerRoom(ids.armrl, "A", 1000, 900 - 131))
			assert.is_false(placementtm:TowerRoom(ids.armbeamer, "G", 1130, 900))
			assert.is_true(placementtm:TowerRoom(ids.armbeamer, "G", 1131, 900))
			local LIST = world.ai.builderstm.LIST
			LIST[#LIST + 1] = { id = 77, job = "defence", x = 200, z = 700, defID = ids.armllt }
			assert.is_false(placementtm:TowerRoom(ids.armbeamer, "G", 300, 700)) -- promised to another builder
			assert.is_true(placementtm:TowerRoom(ids.armbeamer, "G", 331, 700))
			LIST[#LIST].job = "llt" -- the one of the base
			assert.is_false(placementtm:TowerRoom(ids.armbeamer, "G", 300, 700))
			assert.is_true(placementtm:TowerRoom(ids.armbeamer, "G", 331, 700))
			LIST[#LIST] = nil
		end)

		it("keeps two light laser towers 215 apart, two antiair towers their whole range (order 45)", function()
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			SgoTeam.place(world, 901, "armrl", 1, 3000, 900)
			assert.is_false(placementtm:TowerRoom(ids.armllt, "G", 1200, 900))
			assert.is_true(placementtm:TowerRoom(ids.armllt, "G", 1230, 900))
			assert.is_false(placementtm:TowerRoom(ids.armrl, "A", 3230, 900))
		end)

		it("counts the places left for it from 0 at every PlaceInCell, one that ends at once too", function()
			local UNIT = world.ai.armygm.UNITS.armck
			world.env.DebugGM.BLACKBOX = true
			placementtm.TowerRoom = function()
				return false
			end
			local cell ---@type integer?
			for i = 1, #world.ai.gridgm.CELLS do
				assert.is_nil(placementtm:PlaceInCell("outpost", ids.armllt, 20, UNIT, i, "G"))
				if placementtm.roomRefused > 0 then
					cell = i
					break
				end
			end
			assert.is_truthy(cell)
			local refused = placementtm.roomRefused
			placementtm:PlaceInCell("outpost", ids.armllt, 20, UNIT, cell, "G")
			assert.equal(refused, placementtm.roomRefused) -- not summed to the ones before
			assert.is_nil(placementtm:PlaceInCell("lab", ids.armllt, 20, UNIT, cell, "G")) -- open for another role
			assert.equal(0, placementtm.roomRefused)
		end)
	end)
end)
