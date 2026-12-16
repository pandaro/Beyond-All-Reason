---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- order 49: the commander, CommanderB (commander_b.lua): its steps, its point of the line, its flight; order 50: out of
-- the expansion
describe("SGO CommanderB (order 49)", function()
	local world ---@type table
	local builderstm ---@type table
	local buildingstm ---@type table
	local commander ---@type table
	local B ---@type table<integer, table>
	local MIDDLE ---@type table<integer, number>

	-- four spots: two near the start (384, 384), two far east
	local SPOTS = {
		{ x = 300, y = 10, z = 300 },
		{ x = 500, y = 10, z = 300 },
		{ x = 1000, y = 10, z = 700 },
		{ x = 900, y = 10, z = 500 },
	}

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		buildingstm, builderstm = SgoTeam.load(world)
		world.env.DebugGM.BLACKBOX = true
		local UNITS = world.ai.armygm.UNITS
		UNITS.armck.buildSpeed, UNITS.armack.buildSpeed, UNITS.armcom.buildSpeed = 90, 180, 300
		UNITS.armcom.metalCost = 1000
		buildingstm.areaSpots = 4
		local placementtm = world.ai.placementtm
		placementtm.SafeSpots = function(self) -- all four free and safe: three expanders wanted
			for n = 1, 4 do
				self.SAFE_LIST[n] = n
			end
			return 4
		end
		MIDDLE = {}
		buildingstm.Middle = function(_, i)
			return MIDDLE[i] or 0
		end
		SgoTeam.place(world, 10, "armcom", 1, 384, 384)
		commander = SgoTeam.behaviour(world, 10)
		commander.ready = true
		B = builderstm.BUILDERS
	end)

	local function lines(text) -- the lines of the black box with text
		local count = 0
		for _, line in ipairs(world.echoes) do
			count = count + (line:find(text, 1, true) and 1 or 0)
		end
		return count
	end

	describe("as expander", function()
		it("takes the spot of its lane with the shortest road from it, then to the centre of the lane", function()
			buildingstm.areaMade = true
			for i = 1, world.grid.gridArea do
				buildingstm.LANE[i] = true
			end
			MIDDLE[cell(4, 1)] = 1 -- the centre north east: the spot 2 on the way, not the closest 1
			assert.is_true(commander:expand())
			assert.same({ "mex", 500, 300 }, { commander.job, commander.x, commander.z })
			world.ai.alliesam:Unpromise(10)
			buildingstm.SPOT_STATE[2] = 0
			MIDDLE[cell(4, 1)], MIDDLE[cell(1, 3)] = 0, 1 -- the centre south west: the spot 1
			assert.is_true(commander:expand())
			assert.same({ 300, 300 }, { commander.x, commander.z })
		end)

		-- order 50: the lane the cells (4, 2) and (4, 3), its centre (4, 2): the spot 4 first, then 3
		local function eastLane()
			buildingstm.areaMade = true
			buildingstm.LANE[cell(4, 2)], buildingstm.LANE[cell(4, 3)], buildingstm.LANE[cell(4, 4)] = true, true, true
			MIDDLE[cell(4, 2)] = 1
		end

		it("finds an enemy tower ahead on its next extractor, or on the road to it", function()
			eastLane()
			world.threat[cell(4, 2)] = 85
			assert.is_false(commander:expand())
			assert.is_true(commander.towerAhead)
			world.threat[cell(4, 2)], commander.towerAhead = nil, false
			world.threat[cell(3, 2)] = 85 -- on the road, every road
			assert.is_false(commander:expand())
			assert.is_true(commander.towerAhead)
		end)

		it("goes on with an enemy tower in its lane not in the way", function()
			eastLane()
			world.threat[cell(4, 4)] = 85
			world.ai.enemyam.LIST[1] = { UNIT = world.DEFS[world.ids.armllt], x = 896, z = 896 }
			assert.is_true(commander:expand())
			assert.same({ false, 900, 500 }, { commander.towerAhead, commander.x, commander.z })
		end)

		it("passes to the next extractor at a mobile enemy on the first", function()
			eastLane()
			world.mobileThreat[cell(4, 2)] = 270
			world.ai.enemyam.LIST[1] = { UNIT = world.DEFS[world.ids.armwar], x = 900, z = 500 }
			assert.is_true(commander:expand())
			assert.same({ false, 1000, 700 }, { commander.towerAhead, commander.x, commander.z })
		end)

		it("takes only a spot of its lane", function()
			buildingstm.areaMade = true
			buildingstm.LANE[cell(4, 2)], buildingstm.LANE[cell(4, 3)] = true, true
			MIDDLE[cell(4, 2)] = 1
			assert.is_true(commander:expand())
			assert.same({ 900, 500 }, { commander.x, commander.z })
		end)
	end)

	describe("its steps", function()
		local upgrades ---@type integer

		before_each(function()
			upgrades = 0
			buildingstm.UpgradeCount = function()
				return upgrades
			end
			-- the jobs, made up: every one taken, but the extractors
			builderstm.tryGeo = function()
				return false
			end
			builderstm.tryMex = function()
				return false
			end
			commander.expand = function()
				return false
			end
			builderstm.frontNano = function()
				return false
			end
			for _, name in ipairs({ "staticJob", "frontTower", "intentJob", "tryMex2" }) do
				builderstm[name] = function(_, unit)
					unit:Clear()
					unit.job = name
					return true
				end
			end
			builderstm.nanoFirst = function()
				return false
			end
			world.ai.tactictm.RoleEnergy = function()
				return false
			end
			builderstm.needOf = function()
				return 0
			end
		end)

		local function out(unitID, name)
			SgoTeam.place(world, unitID, name or "armck", 1, 384, 384)
			local builder = SgoTeam.behaviour(world, unitID)
			builder:OwnerBuilt()
			return builder
		end

		local function dies(unitID)
			B[unitID]:OwnerDead()
			world.units[unitID] = nil
		end

		local function turn()
			world.frame = world.frame + 30
			commander:Turn(world.frame)
			return commander.step, commander.job == "follow" and commander.leaderID or 0
		end

		it("leaves the expansion at one expander wanted with a builder of level 1 to take the post (order 50)", function()
			builderstm.expandersWanted = function()
				return 1
			end
			out(21) -- eco
			out(22) -- static: no builder of level 1 for the post, it stays
			assert.same({ 1, 0 }, { turn() })
			assert.equal("static", B[22].post)
			out(23) -- a helper: it leaves the expansion and helps the static
			assert.same({ 3, 22 }, { turn() })
			assert.same({ "expansion", "commander" }, { B[23].post, world.ai.tactictm:BuilderRole(commander) })
			assert.equal(1, lines("commander unit=10 step=3 name=static1 from=1 why=expanders leader=22"))
			B[23].home = true -- never an expander again
			builderstm:posts(nil)
			assert.same({ 3, 22 }, { turn() })
		end)

		it("stays an expander with more than one expander wanted", function()
			for unitID = 21, 27 do
				out(unitID)
			end
			assert.same({ 1, 0 }, { turn() })
		end)

		it("leaves the expansion for the static at an enemy tower ahead", function()
			out(21)
			commander.towerAhead = true
			assert.same({ 2, 0 }, { turn() })
			assert.same({ "staticJob" }, { commander.job })
			assert.equal(1, lines("why=tower leader=0"))
		end)

		it("goes up the six steps, and down when the one it follows dies", function()
			for unitID = 21, 23 do -- eco, two expanders: no static
				out(unitID)
			end
			commander.towerAhead = true
			assert.same({ 2, 0 }, { turn() })
			assert.equal(B[10], builderstm:leaderOf("static")) -- it is the static: helpers follow it
			out(24) -- out of the expansion: three expanders of level 1
			assert.same({ 2, 0 }, { turn() })
			out(25) -- the static of level 1
			assert.same({ 3, 25 }, { turn() })
			out(41, "armack") -- of level 2 the extractors
			assert.same({ 4, 41 }, { turn() })
			out(42, "armack") -- the eco
			out(43, "armack") -- the static
			assert.same({ 5, 43 }, { turn() })
			out(26)
			builderstm:follow(B[26], B[43]) -- 90 of 180
			assert.same({ 5, 43 }, { turn() })
			out(27)
			builderstm:follow(B[27], B[43]) -- 180, of level 1 only: it helps the eco
			assert.same({ 6, 42 }, { turn() })
			assert.equal(1, lines("step=6 name=t2eco from=5 why=up leader=42"))
			builderstm:release(B[27]) -- it stays while the two are there
			B[27]:Wait()
			assert.same({ 6, 42 }, { turn() })
			dies(42)
			assert.same({ 5, 43 }, { turn() })
			dies(43)
			assert.same({ 4, 41 }, { turn() })
			dies(41)
			assert.same({ 3, 25 }, { turn() })
			B[26].home, B[27].home = true, true -- no helper to take the static
			dies(25)
			assert.same({ 2, 0 }, { turn() })
			assert.equal("staticJob", commander.job)
		end)

		it("helps the eco of level 2 with a builder of level 2 among the helpers of the static", function()
			out(21)
			commander.towerAhead = true
			out(41, "armack")
			out(42, "armack")
			out(43, "armack")
			assert.same({ 5, 43 }, { turn() })
			out(44, "armack") -- a helper of level 2: 180
			builderstm:follow(B[44], B[43])
			assert.same({ 6, 42 }, { turn() })
		end)

		it("is a point of the line as expander or static, not when it helps nor dead", function()
			local alliesam = world.ai.alliesam
			out(21)
			turn()
			assert.same({ 384, 384 }, { alliesam.COMMANDER_X[SgoTeam.TEAM], alliesam.COMMANDER_Z[SgoTeam.TEAM] })
			local version = alliesam.commanderVersion
			world.units[10].x = 400 -- the same cell: no change
			turn()
			assert.equal(version, alliesam.commanderVersion)
			world.units[10].x = 700
			turn()
			assert.same({ 640, version + 1 }, { alliesam.COMMANDER_X[SgoTeam.TEAM], alliesam.commanderVersion })
			for unitID = 22, 25 do
				out(unitID)
			end
			commander.towerAhead = true
			turn() -- it helps the static
			assert.same({ 3, nil }, { commander.step, alliesam.COMMANDER_X[SgoTeam.TEAM] })
			B[25].home = true
			dies(24) -- no helper: it is the static
			turn()
			assert.same({ 2, 640 }, { commander.step, alliesam.COMMANDER_X[SgoTeam.TEAM] })
			commander:OwnerDead()
			assert.is_nil(alliesam.COMMANDER_X[SgoTeam.TEAM])
		end)

		it("writes its step in the line posts", function()
			out(21)
			assert.equal("expansion", builderstm:commanderText())
			commander.towerAhead = true
			turn()
			assert.equal("static", builderstm:commanderText())
		end)
	end)

	describe("its flight", function()
		local function enemies(count) -- count enemy armwar (270 of metal each) by it
			local LIST = world.ai.enemyam.LIST
			for n = 1, count do
				LIST[n] = { UNIT = world.DEFS[world.ids.armwar], x = 500, z = 384 }
			end
			for n = count + 1, #LIST do
				LIST[n] = nil
			end
		end

		local function flee(health)
			world.units[10].health = health
			world.frame = world.frame + 30
			builderstm:flee(world.frame)
			return commander.home
		end

		it("stays with ours stronger, or no enemy, and flees with the enemy stronger, wounded sooner", function()
			enemies(3) -- 810 over 1000
			assert.is_false(flee(100))
			enemies(4) -- 1080 over 1000
			assert.is_true(flee(100))
			assert.equal(1, lines("bflee unit=10 def=armcom event=leave health=1.00 to=home job=nil ratio=1.08"))
		end)

		it("flees at the same enemy wounded", function()
			enemies(3) -- 810 over 1000; over 900 at 90 of its health
			assert.is_false(flee(100))
			assert.is_true(flee(80))
			enemies(0)
			assert.is_false(flee(100)) -- full and none at the place it left: back
			assert.equal(1, lines("bflee unit=10 def=armcom event=back to=home job=nil seconds=1 ratio=0.00"))
		end)

		it("stays with no enemy even wounded", function()
			enemies(0)
			assert.is_false(flee(30))
		end)

		it("comes back with its health full only if the place it left is no more the enemy's", function()
			enemies(4)
			assert.is_true(flee(100))
			world.units[10].x, world.units[10].z = 128, 128 -- home, far from them
			assert.is_true(flee(100))
			enemies(2)
			assert.is_true(flee(90)) -- the place free, its health not full
			assert.is_false(flee(100))
			assert.is_true(commander.waiting)
		end)
	end)
end)
