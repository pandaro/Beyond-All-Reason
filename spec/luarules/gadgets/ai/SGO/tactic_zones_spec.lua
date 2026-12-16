---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD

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

		-- order 46: the group of the towers
		describe("in the group of the towers (order 46)", function()
			local mex, safe ---@type boolean, integer
			local B ---@type table<integer, table>

			before_each(function()
				assert.are.equal("eco,expansion,expansion,eco,expansion", builders(5))
				world.env.DebugGM.BLACKBOX = true
				mex, safe = false, 3
				placementtm.SafeSpots = function()
					return safe
				end
				builderstm.tryGeo = function()
					return false
				end
				builderstm.tryMex = function(_, unit)
					if mex then
						unit:Clear()
						unit.job = "mex"
					end
					return mex
				end
				builderstm.staticJob = function(_, unit)
					unit.need = "static:hole"
					return true
				end
				B = builderstm.BUILDERS
				for unitID = 21, 25 do
					B[unitID].ready = true
				end
				B[10].ready = true
			end)

			local function roles(...) -- the roles of the builders unitID...
				local ROLES = {}
				for n, unitID in ipairs({ ... }) do
					ROLES[n] = tactictm:BuilderRole(B[unitID])
				end
				return table.concat(ROLES, ",")
			end

			local function guards(unitID) -- the unit that the last order of unitID guards, nil if none
				for n = #world.orders, 1, -1 do
					local order = world.orders[n]
					if order.unit == unitID then
						return order.commands[1] == CMD.GUARD and order.params[1][1] or nil
					end
				end
			end

			local function lines(text) -- the lines towergroup with text
				local count = 0
				for _, line in ipairs(world.echoes) do
					count = count + (line:find("towergroup " .. text, 1, true) and 1 or 0)
				end
				return count
			end

			it(
				"a chief: the first expander with no extractor, never eco; the next ones follow it, one order",
				function()
					assert.is_true(builderstm:roleJob(B[22]))
					assert.same({ B[22], "static:hole" }, { builderstm.chief, B[22].need })
					assert.equal(1, lines("event=chief unit=22 why=nomex"))
					-- the row without the chief: 24 is no more eco, 25 is
					assert.equal("eco,static,expansion,expansion,eco", roles(21, 22, 23, 24, 25))
					assert.is_true(builderstm:roleJob(B[23]))
					assert.same({ "follow", 22, 22, true }, { B[23].job, B[23].leaderID, guards(23), B[23].follower })
					assert.equal(1, lines("event=follow unit=23 why=nomex"))
					local orders = #world.orders
					assert.is_true(builderstm:roleJob(B[23])) -- it follows already: no order
					assert.equal(orders, #world.orders)
					mex, safe = true, 9
					assert.is_true(builderstm:roleJob(B[22])) -- the chief never expands again
					assert.same({ B[22], "static:hole" }, { builderstm.chief, B[22].need })
					-- the chief in the place of an eco: the eco before it dies, the next one is eco, not the chief
					B[21]:OwnerDead()
					assert.equal("static,eco", roles(22, 23))
				end
			)

			it("a follower expands with the expanders short, not with the chief at a tower; one at a time", function()
				builderstm:roleJob(B[22])
				builderstm:roleJob(B[23])
				builderstm:roleJob(B[24])
				assert.equal("static,static", roles(23, 24))
				safe, mex = 6, true -- 2 expanders wanted, none
				B[22].buildingID = 900 -- the chief at its tower
				builderstm:groupTurn(150)
				assert.same({ true, true }, { B[23].follower, B[24].follower })
				B[22].buildingID = nil
				builderstm:groupTurn(300)
				assert.same({ false, "mex", true }, { B[23].follower, B[23].job, B[24].follower })
				assert.equal("expansion,static", roles(23, 24))
				assert.equal(1, lines("event=leave unit=23 why=short"))
				builderstm:groupTurn(400) -- not before HELP_RECHECK
				assert.is_true(B[24].follower)
				builderstm:groupTurn(450)
				assert.is_false(B[24].follower)
			end)

			it("the chief dead: the first follower is chief and the others follow it; with none, no chief", function()
				builderstm:roleJob(B[22])
				builderstm:roleJob(B[24])
				builderstm:roleJob(B[23])
				B[22]:OwnerDead()
				builderstm:groupTurn(1)
				assert.same({ B[23], true, 23 }, { builderstm.chief, B[23].waiting, guards(24) }) -- 23 came out first
				assert.equal(1, lines("event=promote unit=23 why=dead"))
				B[23]:OwnerDead()
				builderstm:groupTurn(2)
				assert.equal(B[24], builderstm.chief)
				B[24]:OwnerDead()
				builderstm:groupTurn(3)
				assert.is_nil(builderstm.chief)
				assert.equal(1, lines("event=promote unit=24 why=dead"))
				assert.equal("expansion", roles(25)) -- the row: 21 and 25
				builderstm:roleJob(B[25]) -- the next expander with no extractor
				assert.equal(B[25], builderstm.chief)
				assert.equal(1, lines("event=chief unit=25 why=nomex"))
			end)

			it(
				"the chief fled: a follower is chief, the old one follows it when back; nobody follows it home",
				function()
					builderstm:roleJob(B[22])
					builderstm:roleJob(B[23])
					assert.is_true(builderstm:commanderJob(B[10]))
					assert.same({ "follow", 22 }, { B[10].job, guards(10) })
					B[22].home = true
					builderstm:groupTurn(1)
					assert.same({ B[23], true, 23 }, { builderstm.chief, B[22].follower, guards(10) })
					assert.same(
						{ 1, 1 },
						{ lines("event=promote unit=23 why=fled"), lines("event=follow unit=22 why=fled") }
					)
					B[22].home = false -- back
					assert.is_true(builderstm:roleJob(B[22]))
					assert.same({ "follow", 23 }, { B[22].job, guards(22) })
					-- the chief fled with no follower: no chief, the old one an expander, the commander leaves it
					B[22]:OwnerDead()
					B[23].home = true
					builderstm:groupTurn(2)
					assert.same({ nil, "expansion", nil, true }, {
						builderstm.chief,
						roles(23),
						B[10].job,
						B[10].waiting,
					})
					assert.equal(1, lines("event=leave unit=23 why=fled"))
				end
			)

			it("the commander: its extractor first, then it follows the chief; home for the T2", function()
				builderstm:roleJob(B[22])
				assert.is_true(builderstm:commanderJob(B[10]))
				assert.same({ "follow", 22 }, { B[10].job, guards(10) })
				builderstm:groupTurn(1800)
				assert.equal(1, lines("chief=22 followers=0 mex=0 mexfollow=0 eco=0 ecofollow=0 defence=0 defencefollow=0 commander=chief"))
				mex = true -- every HELP_RECHECK it looks at its extractor
				builderstm:groupTurn(1950)
				assert.equal("mex", B[10].job)
				mex = false
				builderstm:commanderJob(B[10])
				assert.equal("follow", B[10].job)
				world.ai.enemyam.T2_SEEN = { [SgoTeam.ENEMY_TEAM] = 1 }
				builderstm:flee(2000)
				assert.same({ true, true }, { B[10].home, B[10].t2back })
				assert.are_not.equal("follow", B[10].job)
				builderstm:groupTurn(3600)
				assert.equal(1, lines("chief=22 followers=0 mex=0 mexfollow=0 eco=0 ecofollow=0 defence=0 defencefollow=0 commander=none"))
			end)

			-- order 48: the roles over the roles
			describe("and the builders of level 2 (order 48)", function()
				before_each(function()
					world.ai.tactictm.RoleEnergy = function()
						return false
					end
					builderstm.nanoFirst = function()
						return false
					end
					builderstm.intentJob = function(_, unit) -- the jobs of level 1 of the eco, and of level 2
						unit:Clear()
						unit.job, unit.need = "eco", "eco:job"
						return true
					end
				end)

				local function t2(unitID, exit) -- a builder of level 2 out, at work
					SgoTeam.place(world, unitID, "armack", cell(2, 2))
					local builder = SgoTeam.behaviour(world, unitID)
					builder.exit, builder.ready, builder.job = exit, true, "mex2"
					builderstm:t2Roles()
					return builder
				end

				local function echoed(text) -- the lines with text
					local count = 0
					for _, line in ipairs(world.echoes) do
						count = count + (line:find(text, 1, true) and 1 or 0)
					end
					return count
				end

				local function follows(...) -- the units that the builders unitID... guard now, 0 if none
					local GUARDS = {}
					for n, unitID in ipairs({ ... }) do
						GUARDS[n] = B[unitID].job == "follow" and B[unitID].leaderID or 0
					end
					return table.concat(GUARDS, ",")
				end

				it("the eco: all but the first of the row follow the eco of level 2; dead, fled, idle", function()
					t2(41, 11)
					t2(42, 12)
					assert.is_true(builderstm:roleJob(B[24]))
					assert.is_true(builderstm:roleJob(B[21])) -- the first of the row: the jobs of level 1
					assert.same({ "0,42", 42, "eco:job" }, { follows(21, 24), guards(24), B[21].need })
					B[42].waiting = true -- with no job: it leaves at the next look, every HELP_RECHECK
					builderstm:groupTurn(150)
					assert.same({ "0", true }, { follows(24), B[24].waiting })
					assert.equal(1, lines("event=leave unit=24 why=t2"))
					B[42].waiting, B[42].job = false, "fusion"
					builderstm:roleJob(B[24])
					assert.equal("42", follows(24))
					B[42].home = true -- fled: nobody follows it
					builderstm:groupTurn(300)
					assert.equal("0", follows(24))
					B[42].home = false
					builderstm:t2Roles() -- every turn
					builderstm:roleJob(B[24])
					assert.equal("42", follows(24))
					B[42]:OwnerDead()
					builderstm:groupTurn(450)
					assert.same({ "0", true }, { follows(24), B[24].waiting })
					builderstm:roleJob(B[24]) -- back to the jobs of level 1
					assert.equal("eco:job", B[24].need)
				end)

				it("the eco: one that changes place in the row follows the builder of level 2 of its role", function()
					t2(41, 11)
					t2(42, 12)
					builderstm:roleJob(B[24])
					B[21]:OwnerDead() -- the row: 22 eco and first, 23, 24 of the expansion, 25 eco
					assert.equal("eco,expansion,expansion,eco", roles(22, 23, 24, 25))
					builderstm:groupTurn(150)
					assert.equal("41", follows(24)) -- an expander now, it follows the first of the extractors
					assert.is_true(builderstm:roleJob(B[25]))
					assert.is_true(builderstm:roleJob(B[22])) -- the first of the row
					assert.same({ "42,0" }, { follows(25, 22) })
				end)

				it("the expansion: the expanders that ExpandersShort asks stay, the others follow; none with no spot", function()
					mex = true
					t2(41, 11)
					builderstm:roleJob(B[22])
					builderstm:roleJob(B[23])
					builderstm:roleJob(B[25]) -- 3 safe spots: 1 wanted, the last one
					assert.same({ "41,41,0", "mex" }, { follows(22, 23, 25), B[25].job })
					B[25]:OwnerDead() -- the expanders short: one at a time, an extractor taken
					builderstm:groupTurn(150)
					assert.same({ "0,41", "mex" }, { follows(22, 23), B[22].job })
					assert.equal(1, lines("event=leave unit=22 why=short"))
					safe = 0
					builderstm:roleJob(B[22]) -- no spot: it follows too
					assert.equal("41", follows(22))
				end)

				it("the expansion: one with no extractor follows the first of level 2, not the group; dead, it is chief", function()
					t2(41, 11)
					assert.is_true(builderstm:roleJob(B[22]))
					assert.same({ "41", nil }, { follows(22), builderstm.chief })
					B[41].home = true
					builderstm:groupTurn(150)
					assert.same({ "0", true }, { follows(22), B[22].waiting })
					B[41].home = false
					builderstm:roleJob(B[22])
					B[41]:OwnerDead()
					builderstm:groupTurn(300)
					builderstm:roleJob(B[22])
					assert.equal(B[22], builderstm.chief)
				end)

				it("the static: the followers of the chief follow the defence of level 2; the chief stays", function()
					builderstm:roleJob(B[22]) -- the chief
					builderstm:roleJob(B[23])
					builderstm:roleJob(B[24])
					t2(41, 11)
					t2(42, 12)
					t2(43, 13)
					builderstm:groupTurn(150)
					assert.same({ "0,43,43", "static:hole" }, { follows(22, 23, 24), B[22].need })
					builderstm:groupTurn(1800)
					assert.equal(1, lines("chief=22 followers=0 mex=41 mexfollow=0 eco=42 ecofollow=0 defence=43 defencefollow=2"))
					B[43].waiting = true -- no job: back to the chief
					builderstm:groupTurn(1950)
					assert.equal("22,22", follows(23, 24))
					B[43].waiting = false
					builderstm:groupTurn(2100)
					assert.equal("43,43", follows(23, 24))
					B[43].home = true -- fled: no defence with two counted
					builderstm:groupTurn(2250)
					assert.same({ "22,22", nil }, { follows(23, 24), builderstm.t2Defence })
					B[43].home = false
					builderstm:groupTurn(2400)
					assert.equal("43,43", follows(23, 24))
					B[43]:OwnerDead()
					builderstm:groupTurn(2550)
					assert.equal("22,22", follows(23, 24))
					B[23]:OwnerDead()
					B[24]:OwnerDead() -- the chief alone: its own jobs
					t2(44, 14)
					builderstm:groupTurn(2700)
					assert.is_true(builderstm:roleJob(B[22]))
					assert.same({ "0", B[22] }, { follows(22), builderstm.chief })
				end)

				it("the commander: the first of the extractors, then the defence; both dead, its jobs", function()
					B[10].job = nil
					t2(41, 11)
					assert.is_true(builderstm:commanderJob(B[10]))
					assert.equal("41", follows(10))
					builderstm:groupTurn(1800)
					assert.equal(1, echoed("commander=t2mex"))
					t2(42, 12)
					t2(43, 13)
					builderstm:groupTurn(1950)
					assert.equal("43", follows(10))
					builderstm:groupTurn(3600)
					assert.equal(1, echoed("commander=t2defence"))
					B[43]:OwnerDead()
					builderstm:groupTurn(3750)
					assert.equal("41", follows(10))
					B[41]:OwnerDead() -- 42 is the first of the extractors now
					builderstm:groupTurn(3900)
					assert.equal("42", follows(10))
					B[42]:OwnerDead()
					builderstm:groupTurn(4050)
					assert.same({ "0", true }, { follows(10), B[10].waiting })
				end)

				it("the commander: no t2Back while it follows one of level 2; home, it follows one again; hurt", function()
					world.ai.enemyam.T2_SEEN = { [SgoTeam.ENEMY_TEAM] = 1 }
					t2(41, 11)
					builderstm:commanderJob(B[10])
					builderstm:flee(10)
					assert.same({ false, false, "41" }, { B[10].home, B[10].t2back, follows(10) })
					B[41].waiting = true -- none leads: home for the T2
					builderstm:flee(20)
					assert.same({ true, true }, { B[10].home, B[10].t2back })
					B[41].waiting = false
					builderstm:flee(30) -- one leads again: back, with its health full
					assert.same({ false, false }, { B[10].home, B[10].t2back })
					assert.equal(1, echoed("event=t2follow"))
					builderstm:commanderJob(B[10]) -- waiting: its job at the next turn
					assert.equal("41", follows(10))
					world.units[10].health = 50 -- hurt: home, and back to follow when healed
					builderstm:flee(40)
					assert.same({ true, "0" }, { B[10].home, follows(10) })
					world.units[10].health = 100
					builderstm:flee(50)
					builderstm:commanderJob(B[10])
					assert.same({ false, "41" }, { B[10].home, follows(10) })
				end)
			end)
		end)

		-- order 48: the roles of the builders of level 2
		describe("of level 2 (order 48)", function()
			local upgrades ---@type integer
			local B ---@type table<integer, table>

			before_each(function()
				world.env.DebugGM.BLACKBOX = true
				upgrades = 0
				world.ai.buildingstm.UpgradeCount = function()
					return upgrades
				end
				B = builderstm.BUILDERS
			end)

			local function advanced(count) -- builders of level 2 out up to count, IDs 41..., in the order of their IDs
				for n = 1, count do
					if not B[40 + n] then
						SgoTeam.place(world, 40 + n, "armack", cell(2, 2))
						local builder = SgoTeam.behaviour(world, 40 + n)
						builder.exit, builder.ready = 10 + n, true
					end
				end
				builderstm:t2Roles()
			end

			local function t2roles(...) -- the roles of level 2 of the builders unitID...
				local ROLES = {}
				for n, unitID in ipairs({ ... }) do
					ROLES[n] = B[unitID].t2role or "none"
				end
				return table.concat(ROLES, ",")
			end

			local function lines(text) -- the lines t2role with text
				local count = 0
				for _, line in ipairs(world.echoes) do
					count = count + (line:find("t2role " .. text, 1, true) and 1 or 0)
				end
				return count
			end

			it("the first mex, the second eco, the third defence when it comes out", function()
				advanced(2)
				assert.same({ "mex,eco", nil }, { t2roles(41, 42), builderstm.t2Defence })
				advanced(3)
				assert.equal("mex,eco,defence", t2roles(41, 42, 43))
				assert.same({ B[41], B[42], B[43] }, { builderstm.t2Mex, builderstm.t2Eco, builderstm.t2Defence })
				assert.same({ 1, 1, 1 }, {
					lines("unit=41 role=mex why=first"),
					lines("unit=42 role=eco why=second"),
					lines("unit=43 role=defence why=third"),
				})
				builderstm:t2Roles() -- no change, no line
				assert.equal(1, lines("unit=43 role=defence"))
			end)

			it("the first dead: the defence stays, the others counted without it", function()
				advanced(3)
				B[41]:OwnerDead()
				builderstm:t2Roles()
				assert.equal("mex,defence", t2roles(42, 43))
				assert.equal(1, lines("unit=42 role=mex why=first"))
			end)

			it("the defence dead: the third again with three, none with two", function()
				advanced(4)
				assert.equal("mex,eco,defence,follow", t2roles(41, 42, 43, 44))
				B[43]:OwnerDead()
				builderstm:t2Roles()
				assert.same({ "mex,eco,defence", B[44] }, { t2roles(41, 42, 44), builderstm.t2Defence })
				B[44]:OwnerDead()
				builderstm:t2Roles()
				assert.same({ "mex,eco", nil }, { t2roles(41, 42), builderstm.t2Defence })
			end)

			it("the defence fled: the role passes; back, it takes the place it has", function()
				advanced(4)
				B[43].home = true
				builderstm:t2Roles()
				assert.equal("mex,eco,none,defence", t2roles(41, 42, 43, 44))
				assert.equal(1, lines("unit=43 role=none why=fled"))
				B[43].home = false
				builderstm:t2Roles()
				assert.equal("mex,eco,follow,defence", t2roles(41, 42, 43, 44))
			end)

			it("the fourth: mex with many extractors to upgrade, else it follows the defence", function()
				upgrades = 4 -- 2 wanted: the first and the fourth
				advanced(5)
				assert.equal("mex,eco,defence,mex,follow", t2roles(41, 42, 43, 44, 45))
				assert.same({ 1, 1 }, { lines("unit=44 role=mex why=many"), lines("unit=45 role=follow why=few") })
				builderstm.tryMex2 = function()
					return false
				end
				assert.is_true(builderstm:t2RoleJob(B[45]))
				assert.same({ "follow", 43 }, { B[45].job, B[45].leaderID })
				upgrades = 3 -- 1 wanted: the fourth follows too; the one that follows the defence goes on
				builderstm:t2Roles()
				assert.equal("follow,follow", t2roles(44, 45))
				assert.same({ "follow", 43 }, { B[45].job, B[45].leaderID })
				upgrades = 9 -- 3 wanted: the fifth leaves the defence for its jobs
				builderstm:t2Roles()
				assert.same({ "mex", true }, { t2roles(45), B[45].waiting })
			end)

			it("the eco: the jobs of today but the advanced extractors first, then the extractors", function()
				advanced(2)
				local noMex, mex2 = nil, false
				builderstm.intentJob = function(_, _, without)
					noMex = without
					return false
				end
				builderstm.tryMex2 = function()
					mex2 = true
					return true
				end
				assert.is_true(builderstm:t2RoleJob(B[42]))
				assert.same({ true, true, "t2mex" }, { noMex, mex2, B[42].need })
			end)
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

	end)
end)
