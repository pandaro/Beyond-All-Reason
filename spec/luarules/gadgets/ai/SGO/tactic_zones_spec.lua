---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO TacticTM, the expansion by zones", function()
	local world ---@type table
	local tactictm ---@type table
	local placementtm ---@type table
	local builderstm ---@type table
	local nextID ---@type integer

	-- one spot in zone 1, one in zone 2, two in zone 3
	local SPOTS = {
		{ x = 300, y = 10, z = 300 },
		{ x = 700, y = 10, z = 200 },
		{ x = 700, y = 10, z = 600 },
		{ x = 900, y = 10, z = 600 },
	}
	-- zone 1 west of x 512, with the start; east of it, 2 north of z 384 and 3 south; 4 has no cell, next to 2 only
	local ZONES = {
		{ x = 256, z = 384, METALS = { 1 } },
		{ x = 768, z = 192, METALS = { 2 } },
		{ x = 768, z = 576, METALS = { 3, 4 } },
		{ x = 1000, z = 50, METALS = {} },
	}
	local CHOKES = {
		{ x = 512, z = 200, a = 1, b = 2 },
		{ x = 512, z = 600, a = 1, b = 3 },
		{ x = 768, z = 384, a = 2, b = 3 },
		{ x = 900, z = 100, a = 2, b = 4 },
	}

	local function zoneAt(x, z)
		return x < 512 and 1 or z < 384 and 2 or 3
	end

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	-- a building of ours at x, z, started and finished: its unit ID
	local function built(name, x, z)
		nextID = nextID + 1
		SgoTeam.place(world, nextID, name, 1, x, z)
		SgoTeam.created(world, nextID)
		SgoTeam.finished(world, nextID)
		return nextID
	end

	local function cover(x, z) -- a turret of the alliance covers the cell of x, z on the ground
		world.cover[world.grid:RawPosToIndex(x, z)] = 100
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		SgoTeam.zones(world, ZONES, CHOKES, zoneAt)
		local _
		_, builderstm = SgoTeam.load(world)
		tactictm, placementtm = world.ai.tactictm, world.ai.placementtm
		SgoTeam.place(world, 10, "armcom", cell(2, 2))
		SgoTeam.behaviour(world, 10)
		world.flows.energy.income, world.flows.energy.pull = 100, 50
		world.ai.economytm:Update()
		tactictm:Update()
		nextID = 500
	end)

	describe("the zones", function()
		it("are first the free spots of our zones: no NEXT while the zone of the start has one", function()
			assert.are.same({ 1 }, select(2, tactictm:OurZones()))
			assert.are.equal(1, tactictm:Phase())
			assert.is_nil(tactictm:NextZone())
			built("armmex", 300, 300)
			assert.are.equal(2, tactictm:Phase())
			assert.is_not_nil(tactictm:NextZone())
		end)

		it("are looked at again on events only", function()
			built("armmex", 300, 300)
			tactictm:NextZone()
			local looks = tactictm.zoneLooks
			world.frame = 300
			tactictm:Update()
			tactictm:NextZone()
			assert.are.equal(looks, tactictm.zoneLooks)
			world.ai.controlam.pointsVersion = 1 -- the territory changed
			tactictm:Update()
			assert.are.equal(looks + 1, tactictm.zoneLooks)
		end)

		it("choose as NEXT the one next to ours with more free spots and fewer chokes to close", function()
			built("armmex", 300, 300)
			assert.are.equal(3, tactictm:NextZone()) -- 2 spots and 1 choke against 1 spot and 2 chokes
			assert.are.same({ 2, 1 }, { tactictm.NEXT_VALUES[1], tactictm.NEXT_VALUES[2] })
		end)

		it("have these scores, to the last digit", function()
			built("armmex", 300, 300)
			assert.same({ 3, 0.27242451114443683 }, { tactictm:NextZone(), tactictm.nextScore })
			world.traffic[cell(3, 3)] = 500
			cover(900, 100)
			world.threat[cell(4, 2)] = 100
			world.ai.controlam.pointsVersion = 1
			assert.same({ 2, 0.14433634020241373 }, { tactictm:NextZone(), tactictm.nextScore })
			assert.same({ 1, 1, 0.37523430180355316, 0, 0, 0 }, tactictm.NEXT_VALUES)
		end)

		it("keep NEXT while its score is over 0, even when another one is better now", function()
			built("armmex", 300, 300)
			assert.are.equal(3, tactictm:NextZone())
			world.traffic[cell(3, 3)] = 500 -- zone 3 worse than zone 2, with a choke less to close
			cover(900, 100)
			world.ai.controlam.pointsVersion = 1
			assert.are.equal(3, tactictm:NextZone())
			world.threat[cell(4, 2)] = 100 -- a veto
			world.ai.controlam.pointsVersion = 2
			assert.are.equal(2, tactictm:NextZone())
		end)

		it("have a veto in the territory of the enemy, and where the threat is over our force", function()
			for X = 3, 4 do
				world.territory[cell(X, 3)] = "enemy" -- half of the cells of zone 3
			end
			built("armmex", 300, 300)
			assert.are.equal(2, tactictm:NextZone())
			world.territory = {}
			world.threat[cell(4, 1)] = 100 -- in zone 2, and our army is 0
			world.ai.controlam.pointsVersion = 1
			assert.are.equal(3, tactictm:NextZone())
			world.threat[cell(4, 2)] = 100
			world.ai.controlam.pointsVersion = 2
			assert.is_nil(tactictm:NextZone())
		end)

		it("with no place for the first tower are not asked for it again until the next look", function()
			built("armmex", 300, 300)
			tactictm:NextZone()
			built("armmex", 700, 600)
			assert.are.equal(3, tactictm:FirstTowerZone())
			tactictm:FirstTowerFailed(3)
			assert.is_nil(tactictm:FirstTowerZone())
			assert.is_nil(tactictm:FirstTowerZone())
			tactictm.zonesDirty = true
			assert.are.equal(3, tactictm:FirstTowerZone())
		end)

		it("make NEXT ours with an extractor and the first tower there, and then choose another", function()
			built("armmex", 300, 300)
			tactictm:NextZone() -- a turn: NEXT is 3
			built("armmex", 700, 600)
			assert.are.equal(3, tactictm:NextZone()) -- an extractor alone: not ours yet
			assert.is_nil(tactictm:OurZones()[3])
			assert.are.equal(3, tactictm:FirstTowerZone())
			built("armllt", 680, 560)
			assert.is_nil(tactictm:FirstTowerZone())
			assert.is_true(tactictm:OurZones()[3])
			assert.are.equal(1, tactictm:Phase()) -- the spot left in zone 3
			assert.is_nil(tactictm:NextZone())
			built("armmex", 900, 600)
			assert.are.equal(2, tactictm:NextZone())
		end)

		it("count as the first tower one that reaches a choke of NEXT", function()
			built("armmex", 300, 300)
			tactictm:NextZone() -- a turn: NEXT is 3
			built("armmex", 700, 600)
			built("armllt", 400, 600) -- in zone 1, 112 from the choke to zone 3
			tactictm:NextZone()
			assert.is_true(tactictm:OurZones()[3])
		end)

		it("are drawn: ours, NEXT and their chokes", function()
			built("armmex", 300, 300)
			tactictm:Update()
			tactictm.drawDebug = true
			world.drawings = {}
			tactictm:DrawDebug()
			local LABELS = {}
			for _, DRAWING in ipairs(world.drawings) do
				if DRAWING[1] == "DrawCircle" then
					LABELS[#LABELS + 1] = DRAWING[5]
				end
			end
			assert.are.same({ "ours 1 open phase 2", "next 3 open phase 2" }, LABELS)
		end)
	end)

	describe("PlacementTM", function()
		it("says a zone is closed when every choke to a zone not ours is covered on the ground", function()
			assert.are.equal(2, placementtm:OpenChokes(1))
			assert.is_false(placementtm:Closed(1))
			cover(512, 200)
			cover(512, 600)
			assert.is_true(placementtm:Closed(1))
			assert.are.equal(1, placementtm:OpenChokes(3)) -- the choke to zone 1, ours, does not count
		end)
	end)

	describe("the builders", function()
		-- of the lab, the commander apart, out in the order of their IDs (BuildersB.exit): their roles in order
		local function builders(count)
			local ROLES = {}
			for n = 1, count do
				SgoTeam.place(world, 20 + n, "armck", cell(2, 2))
				SgoTeam.behaviour(world, 20 + n).exit = n
			end
			builderstm.exits, builderstm.version = count, builderstm.version + 1
			for n = 1, count do
				ROLES[n] = world.ai.tactictm:BuilderRole(builderstm.BUILDERS[20 + n])
			end
			return table.concat(ROLES, ",")
		end

		-- an eco builder of level 1 in the base, ID 20, the first out: the others come after it as the expansion
		local function eco()
			SgoTeam.place(world, 20, "armck", cell(2, 2))
			SgoTeam.behaviour(world, 20).exit, builderstm.exits = 1, 1
		end

		it("are eco the first one out, and the commander is of the expansion", function()
			assert.are.equal("expansion", world.ai.tactictm:BuilderRole(builderstm.BUILDERS[10]))
			assert.are.equal("eco", builders(1))
		end)

		-- order 36: no static is born (a job of the static makes them, order 39)
		it("are eco the 1st, the 4th, the 7th of the row in the order they came out (decision 68)", function()
			local roles = "eco,expansion,expansion,eco,expansion,expansion,eco" -- order 36: no static is born
			assert.are.equal(roles, builders(7))
			SgoTeam.place(world, 30, "armck", 1, 900, 600) -- not out yet: not in the row
			assert.are.equal("expansion", tactictm:BuilderRole(SgoTeam.behaviour(world, 30)))
		end)

		-- order 39: the job first, then the role; the expanders wanted are the free and safe spots / 3, up
		it("change between expansion and static only with a job of the new role taken", function()
			assert.are.equal("eco,expansion,expansion,eco", builders(4))
			world.env.DebugGM.BLACKBOX = true
			local safe, mex, static = 3, false, true
			placementtm.SafeSpots = function()
				return safe
			end
			builderstm.tryGeo = function()
				return false
			end
			builderstm.tryMex = function()
				return mex
			end
			builderstm.staticJob = function(_, builder)
				builder.need = static and "static:hole" or builder.need
				return static
			end
			local B22, B23 = builderstm.BUILDERS[22], builderstm.BUILDERS[23]
			local function roles()
				return tactictm:BuilderRole(B22) .. "," .. tactictm:BuilderRole(B23)
			end
			-- no extractor: a job of the static, and it is static
			assert.is_true(builderstm:roleJob(B22))
			assert.are.equal("static,expansion", roles())
			local LINE = world.echoes[#world.echoes]
			assert.truthy(
				string.find(LINE, "role unit=22 from=expansion to=static job=static:hole safe=3 wanted=1", 1, true)
			)
			-- a static: an extractor only with the expanders short (1 wanted, 1 there): its own job
			mex = true
			assert.is_true(builderstm:roleJob(B22))
			assert.are.equal("static,expansion", roles())
			safe = 6 -- 2 wanted: it takes the extractor, and is an expander
			assert.is_true(builderstm:roleJob(B22))
			assert.are.same({ "expansion,expansion", "expansion" }, { roles(), B22.need })
			-- no job of the static: the role stays
			mex, static = false, false
			builderstm.tryFirstTower = function()
				return false
			end
			builderstm:roleJob(B23)
			assert.are.equal("expansion,expansion", roles())
		end)

		it("are counted again when one dies: the row is shorter", function()
			assert.are.equal("eco,expansion,expansion,eco", builders(4))
			builderstm.BUILDERS[22]:OwnerDead()
			local ROLES = {}
			for n, unitID in ipairs({ 21, 23, 24 }) do
				ROLES[n] = tactictm:BuilderRole(builderstm.BUILDERS[unitID])
			end
			assert.are.equal("eco,expansion,expansion", table.concat(ROLES, ","))
			builderstm.BUILDERS[21]:OwnerDead()
			assert.are.equal("eco", tactictm:BuilderRole(builderstm.BUILDERS[23]))
		end)

		it("of the expansion take the spot closest to them, whatever its zone (orders 33, 42)", function()
			eco()
			SgoTeam.place(world, 21, "armck", 1, 900, 500)
			local builder = SgoTeam.behaviour(world, 21)
			builder:OwnerBuilt()
			assert.are.same({ 900, 600 }, { builder.x, builder.z })
			assert.are.equal("expansion", builder.need)
		end)

		it("of the eco do not take the spots", function()
			for n = 1, 3 do
				SgoTeam.place(world, 20 + n, "armck", cell(2, 2))
				SgoTeam.behaviour(world, 20 + n)
			end
			local eco = builderstm.BUILDERS[21]
			eco:OwnerBuilt()
			assert.are_not.equal(-world.ids.armmex, eco.defID and -eco.defID)
		end)

		it("of the expansion make the first tower of NEXT, one at a time", function()
			SgoTeam.loadLabs(world)
			-- order 39: after the extractors and the jobs of the static, here none
			builderstm.tryMex = function()
				return false
			end
			builderstm.staticJob = function()
				return false
			end
			eco()
			built("armmex", 300, 300)
			tactictm:NextZone() -- a turn: NEXT is 3
			built("armmex", 700, 600)
			SgoTeam.place(world, 21, "armck", 1, 600, 600)
			local builder = SgoTeam.behaviour(world, 21)
			builder:OwnerBuilt()
			assert.are.equal("firstTower", builder.need)
			local TOWER = world.DEFS[builder.defID] -- the one of CompositionTM
			assert.are.equal("turret", TOWER.category)
			assert.is_true(tactictm:TowerOfZone(3, builder.x, builder.z, TOWER.RANGE.G))
			SgoTeam.place(world, 22, "armck", 1, 600, 600)
			local other = SgoTeam.behaviour(world, 22)
			other:OwnerBuilt()
			assert.are_not.equal("firstTower", other.need)
		end)
	end)
end)
