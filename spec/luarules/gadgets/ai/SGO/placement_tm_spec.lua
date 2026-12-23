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
			assert.equal(-1, world.ai.alliesam:NanoDistance(SgoTeam.TEAM, 500, 500))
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
					assert.near(
						math.sqrt((x - NANO.x) ^ 2 + (z - NANO.z) ^ 2),
						world.ai.alliesam:NanoDistance(SgoTeam.TEAM, x, z),
						1e-9
					)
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
			local controlam = world.ai.controlam
			assert.equal(0, controlam:SafeRoad(UNIT, x, z, 900, 650))
			threatAt((x + 900) / 2, (z + 650) / 2)
			world.costPaths["900 650"] = { 900, 128 }
			assert.equal(2, controlam:SafeRoad(UNIT, x, z, 900, 650))
			assert.same({ 900, 128, 900, 650 }, controlam.ROAD)
			threatAt(900, 128)
			assert.same({ nil, "static", 2 }, { controlam:SafeRoad(UNIT, x, z, 900, 650) }) -- its turns, for who flees
			-- the cell where it stands does not count
			world.threat = {}
			threatAt(x, z)
			assert.equal(0, controlam:SafeRoad(UNIT, x, z, 900, 650))
		end)

		it("does not cross a cell lost to the mobile enemies, unless our army is stronger there (order 95)", function()
			local UNIT, controlam = world.ai.armygm.UNITS.armck, world.ai.controlam
			local WAR = world.ai.armygm.UNITS.armwar
			local x, z = world.units[20].x, world.units[20].z
			world.enemies[1] = { UNIT = WAR, x = (x + 900) / 2, z = (z + 650) / 2 }
			assert.same({ nil, "mobile", 1 }, { controlam:SafeRoad(UNIT, x, z, 900, 650) })
			for n = 1, 2 do
				SgoTeam.place(world, 40 + n, "armwar", 1, (x + 900) / 2, (z + 650) / 2)
				world.ai.alliesam.ALL[n] = world.ai.alliesam:Unit(40 + n)
			end
			assert.equal(0, controlam:SafeRoad(UNIT, x, z, 900, 650))
		end)

		it("leaves a spot that it reaches only through a threat", function()
			local x, z = world.units[20].x, world.units[20].z
			local builder = world.ai.builderstm.BUILDERS[20]
			assert.is_true(placementtm:safeSpot(builder, x, z, 3))
			threatAt((x + 1000) / 2, (z + 700) / 2)
			assert.is_false(placementtm:safeSpot(builder, x, z, 3))
		end)
	end)
end)
