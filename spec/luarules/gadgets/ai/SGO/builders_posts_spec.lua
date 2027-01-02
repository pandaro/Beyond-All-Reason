---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- order 49: the posts of the builders and the helpers (builders_posts.lua)
describe("SGO BuildersTM, the posts and the helpers (order 49)", function()
	local world ---@type table
	local builderstm ---@type table
	local managementtm ---@type table
	local B ---@type table<integer, table>
	local safe, mex, upgrades ---@type integer, boolean, integer
	local NEED ---@type table<string, number>?

	-- four spots: two near the start (384, 384), two far east
	local SPOTS = {
		{ x = 300, y = 10, z = 300 },
		{ x = 500, y = 10, z = 300 },
		{ x = 1000, y = 10, z = 700 },
		{ x = 900, y = 10, z = 500 },
	}

	before_each(function()
		world = SgoTeam.new(SPOTS)
		local _
		_, builderstm = SgoTeam.load(world)
		managementtm = world.ai.managementtm
		world.ai.labstm.T1Again = function() -- the team has its lab: none to make again (S8)
			return nil
		end
		world.env.DebugGM.BLACKBOX = true
		local UNITS = world.ai.armygm.UNITS
		UNITS.armck.buildSpeed, UNITS.armack.buildSpeed, UNITS.armcom.buildSpeed = 90, 180, 300
		safe, mex, upgrades, NEED = 4, false, 0, nil
		world.ai.placementtm.SafeSpots = function(self)
			for n = 1, safe do
				self.SAFE_LIST[n] = (n - 1) % #SPOTS + 1
			end
			return safe
		end
		world.ai.buildingstm.UpgradeCount = function()
			return upgrades
		end
		-- the jobs, made up: every one taken
		builderstm.expanderPair = function() end -- the extractors have no place: no tower to look for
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
			unit:Clear()
			unit.job, unit.need = "defence", "static:tower"
			return true
		end
		builderstm.intentJob = function(_, unit)
			unit:Clear()
			unit.job, unit.need = "eco", "eco:job"
			return true
		end
		builderstm.tryMex2 = function(_, unit)
			unit:Clear()
			unit.job = "mex2"
			return true
		end
		builderstm.frontTower = function(_, unit)
			unit:Clear()
			unit.job = "defence"
			return true
		end
		builderstm.nanoFirst = function()
			return false
		end
		managementtm.RoleEnergy = function()
			return false
		end
		local needOf = builderstm.needOf
		builderstm.needOf = function(self, kind, leader)
			if NEED then
				return NEED[kind]
			end
			return needOf(self, kind, leader)
		end
		SgoTeam.place(world, 10, "armcom", 1, 384, 384)
		SgoTeam.behaviour(world, 10).ready = true -- an expander: it counts
		B = builderstm.BUILDERS
	end)

	-- a builder out of the lab at x, z (384, 384 if not given): its job now
	local function out(unitID, name, x, z)
		SgoTeam.place(world, unitID, name or "armck", 1, x or 384, z or 384)
		local builder = SgoTeam.behaviour(world, unitID)
		builder:OwnerBuilt()
		return builder
	end

	local function outMany(first, last, name)
		for unitID = first, last do
			out(unitID, name or "armck")
		end
	end

	local function posts(...) -- the posts of the builders unitID..., helper for none
		local POSTS = {}
		for n, unitID in ipairs({ ... }) do
			POSTS[n] = B[unitID].post or "helper"
		end
		return table.concat(POSTS, ",")
	end

	local function follows(...) -- the units that the builders unitID... follow, 0 if none
		local LEADERS = {}
		for n, unitID in ipairs({ ... }) do
			LEADERS[n] = B[unitID].job == "follow" and B[unitID].leaderID or 0
		end
		return table.concat(LEADERS, ",")
	end

	local function lines(text) -- the lines of the black box with text
		local count = 0
		for _, line in ipairs(world.echoes) do
			count = count + (line:find(text, 1, true) and 1 or 0)
		end
		return count
	end

	local function dies(unitID)
		B[unitID]:OwnerDead()
		world.units[unitID] = nil
	end

	-- order 57: eco, up to 3 expanders, static, a second eco over 5 builders, then only helpers
	local function filled(count) -- the posts after each of count builders of level 1 out
		local SEEN = {}
		for unitID = 21, 20 + count do
			out(unitID)
			local POSTS = {}
			for other = 21, unitID do
				POSTS[#POSTS + 1] = posts(other)
			end
			SEEN[unitID - 20] = table.concat(POSTS, ",")
		end
		return SEEN
	end

	it("are filled in order: eco, three expanders, static, second eco, the others helpers", function()
		local SEEN = filled(9)
		assert.same({
			"eco",
			"eco,expansion",
			"eco,expansion,expansion,expansion,static",
			"eco,expansion,expansion,expansion,static,eco",
			"eco,expansion,expansion,expansion,static,eco,helper,helper,helper",
		}, { SEEN[1], SEEN[2], SEEN[5], SEEN[6], SEEN[9] })
		assert.same({ "eco", "helper" }, { builderstm:BuilderRole(B[21]), builderstm:BuilderRole(B[29]) })
		assert.same(
			{ 2, 3, 1 },
			{ lines("to=eco why=fill"), lines("to=expansion why=short"), lines("to=static why=fill") }
		)
		SgoTeam.fled(world, 10, true) -- the commander fled: still three expanders of level 1
		builderstm:Ready(B[29])
		assert.equal(3, builderstm:holders(1, "expansion"))
		dies(25) -- the static dead: a helper takes its post
		assert.equal(1, builderstm:holders(1, "static"))
	end)

	it(
		"an expander fled keeps its post, nobody takes it; back it expands; dead, the closest to a spot takes it",
		function()
			outMany(21, 26)
			out(27, "armck", 1000, 650) -- by the spot 3
			out(28)
			SgoTeam.fled(world, 22, true) -- fled
			builderstm:posts(nil)
			assert.same({ "expansion", "helper", "helper" }, { posts(22), posts(27), posts(28) })
			assert.equal(0, lines("from=expansion"))
			SgoTeam.fled(world, 22, false) -- back, its health full: an extractor again
			mex = true
			builderstm:assign(B[22])
			assert.same({ "expansion", "mex" }, { posts(22), B[22].job })
			dies(22)
			assert.same({ "expansion", "helper" }, { posts(27), posts(28) })
			assert.equal(1, lines("unit=27 level=1 from=helper to=expansion why=dead"))
		end
	)

	it("no helper of level 1: the free and safe spots are not counted for an expander wanted", function()
		local asked = 0
		local SafeSpots = world.ai.placementtm.SafeSpots
		world.ai.placementtm.SafeSpots = function(self)
			asked = asked + 1
			return SafeSpots(self)
		end
		assert.is_nil(builderstm:spotHelper())
		assert.equal(0, asked)
		outMany(21, 27)
		assert.equal("helper", posts(27))
		asked = 0
		assert.equal(B[27], builderstm:spotHelper())
		assert.equal(1, asked)
	end)

	it("an expander with no extractor keeps its post and helps; with one, it takes it when a job is done", function()
		out(21)
		out(22)
		assert.same({ "expansion", "21", "help:eco" }, { posts(22), follows(22), B[22].need })
		mex = true
		builderstm:Ready(B[21])
		assert.same({ "expansion", "mex" }, { posts(22), B[22].job })
	end)

	it("a post of level 1 dead or fled: the helper closest to where it was takes it; none, it waits for one", function()
		outMany(21, 26)
		out(27, "armck", 1000, 900)
		out(28, "armck", 200, 200)
		world.units[21].x, world.units[21].z = 300, 300
		dies(21)
		assert.same({ "eco", "helper" }, { B[28].post, B[27].post or "helper" })
		assert.equal(1, lines("unit=28 level=1 from=helper to=eco why=dead"))
		dies(25) -- the static: 27 the only helper (26 the second eco)
		assert.equal("static", B[27].post)
		dies(22) -- no helper: two expanders
		assert.equal(2, builderstm:holders(1, "expansion"))
		out(29)
		assert.equal("expansion", B[29].post)
		assert.equal(1, lines("unit=29 level=1 from=helper to=expansion why=dead"))
		SgoTeam.fled(world, 27, true) -- the static fled: it leaves its post, back it helps
		builderstm:posts(nil)
		assert.equal(1, lines("unit=27 level=1 from=static to=helper why=fled"))
	end)

	-- order 72 (pandaro): no helper of level 2, every one has a post
	it("of level 2: mex, eco, static, then again; a post dead taken by the next out", function()
		outMany(21, 26)
		out(41, "armack")
		out(42, "armack")
		out(43, "armack")
		out(44, "armack")
		assert.equal("mex,eco,static,mex", posts(41, 42, 43, 44))
		assert.same({ B[41], B[42], B[43] }, { builderstm.t2Mex, builderstm.t2Eco, builderstm.t2Static })
		dies(42)
		assert.is_nil(builderstm.t2Eco)
		dies(43) -- the static of level 1 keeps its post
		assert.same({ nil, "static" }, { builderstm.t2Static, B[25].post })
		out(45, "armack")
		out(46, "armack")
		assert.equal("eco,static", posts(45, 46))
		dies(41)
		assert.same({ "mex", B[44] }, { B[44].post, builderstm.t2Mex })
	end)

	it("of level 2, six: two of each post, with many extractors to upgrade too", function()
		outMany(21, 26)
		upgrades = 12
		for unitID = 41, 46 do
			out(unitID, "armack")
		end
		assert.equal("mex,eco,static,mex,eco,static", posts(41, 42, 43, 44, 45, 46))
		assert.equal(2, builderstm:holders(2, "mex"))
	end)

	-- order 72 (pandaro): «they are technology: they are helped, they do not help»
	it("of level 2 with no job of its post waits where it is, a line t2idle once; never a help", function()
		outMany(21, 26)
		builderstm.frontTower = function()
			return false
		end
		builderstm.tryMex2 = function()
			return false
		end
		for _, name in ipairs({ "tryAconverter", "tryFusion", "tryAgeo" }) do
			builderstm[name] = function()
				return false
			end
		end
		for unitID = 41, 44 do
			out(unitID, "armack")
		end
		assert.equal("mex,eco,static,mex", posts(41, 42, 43, 44))
		assert.same({ true, true, true, true }, { B[41].waiting, B[42].waiting, B[43].waiting, B[44].waiting })
		assert.equal("0,0,0,0", follows(41, 42, 43, 44))
		assert.same({ false, false }, { B[42].helping == true, B[43].helping == true })
		assert.equal(1, lines("t2idle unit=41 post=mex why=notower"))
		assert.equal(1, lines("t2idle unit=42 post=eco why=noeco stored="))
		assert.equal(1, lines("t2idle unit=43 post=static why=notower"))
		builderstm:assign(B[43]) -- looked at again (Update): still nothing, not written again
		assert.equal(1, lines("t2idle unit=43 post=static why=notower"))
		assert.is_true(B[43].waiting)
	end)

	-- order 131 (pandaro): in place of the wait a plasma, the last thing of all
	describe("a plasma for who has nothing to do", function()
		local function nothing() -- no job of their own left, for the static of level 1 and for the ones of level 2
			local NO =
				{ "frontTower", "tryMex2", "tryAconverter", "tryFusion", "tryAgeo", "staticJob", "helpJob", "tryHelp" }
			for _, name in ipairs(NO) do
				builderstm[name] = function()
					return false
				end
			end
		end

		local function foe() -- a known enemy tower
			local i = world.grid:RawPosToIndex(900, 640)
			local UNIT = world.DEFS[world.ids.armhlt]
			world.statics[900] = { id = 900, UNIT = UNIT, INDEX = i, POS = { x = 900, z = 640 } }
		end

		local function made(builder)
			return { builder.job, builder.defID and world.DEFS[builder.defID].name, builder.need }
		end

		local function line(atX) -- our line, and the area of the team behind it
			world.ai.tactictm.Ahead = function(_, x)
				return x - atX
			end
			world.ai.tactictm.BehindLine = function(_, x)
				return x < atX
			end
			world.ai.tactictm.InArea = function()
				return true
			end
		end

		before_each(function()
			outMany(21, 26)
			line(700)
		end)

		it("the advanced builders the small one of level 2, with a line; the eco waits", function()
			nothing()
			foe()
			for unitID = 41, 43 do
				out(unitID, "armack")
			end
			assert.equal("mex,eco,static", posts(41, 42, 43))
			assert.same({ "defence", "armamb", "plasma" }, made(B[41]))
			assert.same({ "defence", "armamb", "plasma" }, made(B[43]))
			assert.is_true(B[42].waiting)
			assert.equal(0, lines("why=notower"))
			assert.equal(1, lines("plasma unit=43 level=2 def=armamb x="))
			assert.equal(2, lines(" metal=440 ms="))
			assert.is_nil(world.ai.statictm:classOf(world.ids.armamb)) -- not a heavy one
		end)

		it("with no place for the small one the one of long range, that is no big yard", function()
			local AMB = world.DEFS[world.ids.armamb]
			nothing()
			foe()
			AMB.RANGE.G = 100 -- no place behind the line has the enemy tower in it
			line(600)
			out(41, "armack")
			AMB.RANGE.G = 1380
			assert.same({ "defence", "armbrtha", "plasma" }, made(B[41]))
			assert.equal(1, lines("plasma unit=41 level=2 def=armbrtha x="))
			assert.equal(0, lines("why=notower"))
			assert.is_true(managementtm:YardFree(world.ids.armfus, B[42]))
			assert.equal(0, #managementtm.YARDS)
		end)

		it("with no enemy tower in range of any place it waits, a line t2idle", function()
			nothing()
			out(41, "armack")
			assert.is_true(B[41].waiting)
			assert.equal(1, lines("t2idle unit=41 post=mex why=notower"))
			builderstm:assign(B[41])
			assert.equal(1, lines("t2idle unit=41 post=mex why=notower"))
		end)

		it("who has a job makes that", function()
			foe()
			out(41, "armack")
			out(42, "armack")
			out(43, "armack")
			assert.same({ "mex2", "defence" }, { B[41].job, B[43].job })
			assert.is_nil(B[43].defID)
			assert.equal(0, lines(" plasma unit="))
		end)

		it("the static of level 1 the one of level 1, with nobody to help; not fled, not the others", function()
			foe()
			assert.equal("static", posts(25))
			builderstm:assign(B[25])
			assert.equal("static:tower", B[25].need)
			nothing()
			local help = true
			builderstm.tryHelp = function(_, unit)
				if help then
					unit:Clear()
					unit.job = "assist"
				end
				return help
			end
			builderstm:assign(B[25])
			assert.equal("assist", B[25].job)
			help = false
			SgoTeam.fled(world, 25, true)
			builderstm.intentJob = function()
				return false
			end
			builderstm:assign(B[25])
			assert.is_true(B[25].waiting)
			SgoTeam.fled(world, 25, false)
			builderstm:assign(B[25])
			assert.same({ "defence", "armguard", "plasma" }, made(B[25]))
			assert.equal(1, lines("plasma unit=25 level=1 def=armguard x="))
			builderstm:assign(B[21]) -- the eco
			assert.is_true(B[21].waiting)
		end)

		-- orders 131 item 3 and 132 item 2 together (order 135)
		it("an advanced builder that flees takes no extractor, no tower and no plasma; back, it does", function()
			nothing()
			foe()
			for unitID = 41, 43 do
				out(unitID, "armack")
			end
			assert.equal("mex,eco,static", posts(41, 42, 43))
			assert.same({ "plasma", "plasma" }, { B[41].need, B[43].need })
			local asked = 0
			for _, name in ipairs({ "frontTower", "tryMex2", "tryFusion" }) do
				builderstm[name] = function(_, unit)
					asked = asked + 1
					unit:Clear()
					unit.job = name
					return true
				end
			end
			for unitID = 41, 43 do
				builderstm:release(B[unitID])
				SgoTeam.fled(world, unitID, true)
				builderstm:assign(B[unitID])
				assert.same({ nil, true }, { B[unitID].job, B[unitID].need ~= "plasma" })
			end
			assert.equal(0, asked)
			builderstm.frontTower = function()
				return false
			end
			builderstm.tryMex2 = builderstm.frontTower
			SgoTeam.fled(world, 41, false)
			builderstm:assign(B[41])
			assert.same({ "defence", "armamb", "plasma" }, made(B[41]))
		end)

		it("comes after the places where an order failed, and never goes on one of them", function()
			nothing()
			foe()
			local buildingstm = world.ai.buildingstm
			out(41, "armack")
			local key = B[41].key
			local x, z = B[41].x, B[41].z
			buildingstm:Failed(key, 41, x, z)
			builderstm:release(B[41])
			local CHOICES = {}
			builderstm.frontTower = function()
				CHOICES[#CHOICES + 1] = buildingstm.choice
				return false
			end
			builderstm:assign(B[41])
			assert.equal(2, CHOICES[#CHOICES])
			assert.is_true(#CHOICES >= 2)
			assert.equal("plasma", B[41].need)
			assert.are_not.equal(key, B[41].key)
			assert.equal(0, lines("why=notower"))
		end)

		it("one left under way is taken up again", function()
			SgoTeam.place(world, 700, "armguard", 1, 500, 500).beingBuilt = true
			world.ai.controlam.SafeRoad = function()
				return 0
			end
			assert.is_true(builderstm:resumeTower(B[25]))
			assert.same({ "assist", 700, "resumetower" }, { B[25].job, B[25].buildingID, B[25].need })
		end)
	end)

	-- block 2 (pandaro: «it helps the front: the static T2 at the front, if there is one»)
	it("of level 2 on the extractors with no job follows the static of level 2 that leads; its jobs again", function()
		outMany(21, 26)
		local tower, upgrade = true, false
		builderstm.frontTower = function(_, unit)
			if tower and unit.post == "static" then
				unit:Clear()
				unit.job = "defence"
			end
			return tower and unit.post == "static"
		end
		builderstm.tryMex2 = function(_, unit)
			if upgrade then
				unit:Clear()
				unit.job = "mex2"
			end
			return upgrade
		end
		for _, name in ipairs({ "tryAconverter", "tryFusion", "tryAgeo" }) do
			builderstm[name] = function()
				return false
			end
		end
		for unitID = 41, 43 do
			out(unitID, "armack")
		end
		assert.equal("mex,eco,static", posts(41, 42, 43))
		assert.same({ true, true, "defence" }, { B[41].waiting, B[42].waiting, B[43].job }) -- out before the static
		builderstm:assign(B[41]) -- looked at again (Update)
		builderstm:assign(B[42])
		assert.equal("43,0,0", follows(41, 42, 43)) -- not the eco
		assert.same({ "help:t2static", true, false }, { B[41].need, B[41].helping, builderstm:leads(B[41]) })
		assert.equal(1, lines("t2idle unit=41 post=mex why=notower")) -- the one of before
		local orders, left = #world.orders, builderstm.counts.leftHelp
		builderstm:recheck(B[41], 0) -- still none of its own: it goes on, no new order
		assert.same({ "43", orders, left }, { follows(41), #world.orders, builderstm.counts.leftHelp })
		upgrade = true
		builderstm:recheck(B[41], 0)
		assert.same({ "mex2", false, left + 1 }, { B[41].job, B[41].helping, builderstm.counts.leftHelp })
		upgrade = false
		builderstm:Ready(B[41])
		assert.equal("43", follows(41))
		local resumeYard = builderstm.resumeYard -- a big yard that nobody works on comes before the help, as for one that waits
		builderstm.resumeYard = function(_, unit)
			unit:Assist(960, false)
			return true
		end
		builderstm:recheck(B[41], 0)
		assert.same({ "assist", 960 }, { B[41].job, B[41].buildingID })
		builderstm.resumeYard = resumeYard
		SgoTeam.fled(world, 41, true) -- fled: not to the front
		builderstm:release(B[41])
		builderstm:assign(B[41])
		assert.same({ true, "0" }, { B[41].waiting, follows(41) })
		SgoTeam.fled(world, 41, false)
		builderstm:assign(B[41])
		assert.equal("43", follows(41))
		tower = false -- the static with no tower to make: nobody to help, it waits as before
		builderstm:Ready(B[43])
		builderstm:postsTurn(0)
		builderstm:assign(B[41])
		assert.same({ true, true, "0,0" }, { B[41].waiting, B[43].waiting, follows(41, 43) })
	end)

	-- order 135, 133 item 1 (pandaro: «the economy T2 may assist the economy T2, if it has nothing else to do»)
	describe("of level 2 on the eco with no job", function()
		local CAN ---@type table<integer, boolean> who can make the fusion

		before_each(function()
			outMany(21, 26)
			CAN = { [42] = true }
			for _, name in ipairs({ "tryAconverter", "tryFusion", "tryAgeo", "tryMex2" }) do
				builderstm[name] = function(_, unit)
					if unit.post ~= "eco" or name ~= "tryFusion" or not CAN[unit.id] then
						return false
					end
					unit:Clear()
					unit.job = "fusion"
					return true
				end
			end
			builderstm.frontTower = function()
				return false
			end
			managementtm.T2EcoJobs = function()
				return { "fusion" }, 1, false
			end
			managementtm.EnergyLine = function() end
			for unitID = 41, 45 do
				out(unitID, "armack")
			end
			assert.equal("mex,eco,static,mex,eco", posts(41, 42, 43, 44, 45))
		end)

		it("follows another eco of level 2 that has one, and takes its own as soon as it can", function()
			assert.same({ "fusion", "42", "help:t2eco", true }, { B[42].job, follows(45), B[45].need, B[45].helping })
			assert.equal(0, lines("unit=45 post=eco why=noeco"))
			assert.equal("0,0,0", follows(41, 43, 44)) -- the others not
			local orders = #world.orders
			world.frame = 151
			builderstm:recheck(B[45], world.frame) -- still none of its own: no new order
			assert.same({ "42", orders }, { follows(45), #world.orders })
			CAN[45] = true
			builderstm:recheck(B[45], world.frame)
			assert.same({ "fusion", false }, { B[45].job, B[45].helping })
		end)

		it("follows nobody if the other has none either, and the two never follow each other", function()
			CAN[42] = false
			builderstm:Ready(B[42]) -- its fusion done: the one that follows it does not lead
			assert.same({ true, "0,42" }, { B[42].waiting, follows(42, 45) })
			builderstm:postsTurn(0)
			builderstm:assign(B[42])
			builderstm:assign(B[45])
			assert.same({ true, true, "0,0" }, { B[42].waiting, B[45].waiting, follows(42, 45) })
			assert.equal(1, lines("t2idle unit=45 post=eco why=noeco stored=false"))
		end)

		it("in flight follows nobody, and nobody follows one in flight", function()
			assert.equal("42", follows(45))
			SgoTeam.fled(world, 45, true)
			builderstm:release(B[45])
			builderstm:assign(B[45])
			assert.same({ true, "0" }, { B[45].waiting, follows(45) })
			SgoTeam.fled(world, 45, false)
			SgoTeam.fled(world, 42, true)
			builderstm:assign(B[45])
			assert.same({ true, "0" }, { B[45].waiting, follows(45) })
		end)
	end)

	-- orders 72 and 109 (pandaro): the eco of level 2
	it("of level 2 on the eco: converters with the storage over 80%, else energy; then extractors", function()
		managementtm.ENERGY_LEVELS = false -- the rule of before order 155: energy_levels_spec.lua has the one of now
		managementtm.EnergyLine = function() end
		outMany(21, 26)
		out(41, "armack")
		out(42, "armack") -- the eco
		local TRIED, TAKE = {}, {} ---@type string[], table<string, boolean>
		for _, name in ipairs({ "tryAconverter", "tryFusion", "tryAgeo", "tryMex2" }) do
			builderstm[name] = function()
				TRIED[#TRIED + 1] = name
				return TAKE[name] == true
			end
		end
		local VALUES = { energyLevel = 0.81, energyAsk = 0 } -- the consumption low, all along
		local Input = managementtm.Input
		managementtm.Input = function(self, name)
			return VALUES[name] or Input(self, name)
		end
		managementtm.Converters = function() -- they do not eat: the energy is asked all the same
			return 600, 0
		end
		local function eco(names) -- what the eco tries, and the job it takes
			TRIED, TAKE = {}, {}
			for name in names:gmatch("%S+") do
				TAKE[name] = true
			end
			local took = builderstm:t2EcoJob(B[42])
			return table.concat(TRIED, ","), took and B[42].need or "none"
		end
		assert.same({ "tryAconverter", "t2eco:aconverter" }, { eco("tryAconverter") })
		assert.same({ "tryAconverter,tryMex2", "t2mex" }, { eco("tryMex2 tryFusion tryAgeo") }) -- over: no energy
		VALUES.energyLevel = 0.77 -- under: the fusion, the advanced geothermal, the extractors; no converter
		assert.same({ "tryFusion", "t2eco:energy" }, { eco("tryFusion tryAconverter") })
		assert.same({ "tryFusion,tryAgeo", "t2eco:energy" }, { eco("tryAgeo") })
		assert.same({ "tryFusion,tryAgeo,tryMex2", "t2mex" }, { eco("tryMex2 tryAconverter") })
		assert.same({ "tryFusion,tryAgeo,tryMex2", "none" }, { eco("") })
		assert.equal(1, lines("t2idle unit=42 post=eco why=noeco stored=false"))
	end)

	describe("a helper", function()
		before_each(function()
			mex = true
			outMany(21, 26) -- eco 21, expanders 22 to 24 at their extractors, static 25, second eco 26
			mex = false
			out(41, "armack") -- the first of the extractors of level 2
		end)

		it("follows the highest need over its help: three needs apart", function()
			NEED = { static = 0.9, mex = 0.5, eco = 0.2 }
			outMany(27, 29)
			assert.equal("25,41,25", follows(27, 28, 29)) -- 0.9; 0.45 < 0.5; 0.45 > 0.33 > 0.2
		end)

		it("follows the highest need over its help: three needs the same; of two as high static, mex, eco", function()
			NEED = { static = 0.5, mex = 0.5, eco = 0.5 }
			outMany(27, 29)
			assert.equal("25,41,21", follows(27, 28, 29))
		end)

		it("with no need: the one with less help, then static, mex, eco", function()
			NEED = { static = 0, mex = 0, eco = 0 }
			B[22].job, B[23].job, B[24].job = "follow", "follow", "follow" -- the expanders follow: none to help
			B[22].leaderID, B[23].leaderID, B[24].leaderID = 41, 41, 41
			outMany(27, 29)
			assert.equal("25,21,25", follows(27, 28, 29))
		end)

		it("does not change when the needs change: only when the one it follows dies, flees or has no job", function()
			NEED = { static = 0.9, mex = 0, eco = 0 }
			out(27)
			NEED = { static = 0, mex = 0, eco = 0.9 }
			builderstm:Ready(B[21])
			builderstm:postsTurn(150)
			assert.equal("25", follows(27))
			B[25].waiting = true -- no job: it chooses again at the next turns
			builderstm:postsTurn(300)
			assert.same({ "0", true }, { follows(27), B[27].waiting })
			builderstm:Ready(B[27])
			assert.equal("21", follows(27))
			SgoTeam.fled(world, 21, true)
			builderstm:postsTurn(450)
			assert.equal("0", follows(27))
		end)

		it("follows an expander of level 1 last, when the others with a need have help enough", function()
			NEED = { static = 0.5, mex = 0, eco = 0 }
			out(27) -- the static has no help: there
			out(28) -- its help as its buildpower: the expander with less help
			out(29)
			assert.equal("25,22,23", follows(27, 28, 29))
			B[22].job = "mex"
			builderstm:Ready(B[22]) -- its extractor done: its helpers choose again
			assert.same({ "0", true }, { follows(28), B[28].waiting })
		end)

		-- order 57: two that follow each other stood for 7 minutes (56-guarda)
		it("does not follow one that helps a builder; who helps one with nothing to build takes another job", function()
			out(27)
			B[41]:Assist(27, false)
			assert.is_false(builderstm:leads(B[41]))
			world.units[41].cmd = SgoTeam.CMD.GUARD
			B[27].defID = nil
			world.frame = 100
			builderstm:check(B[41])
			assert.equal("mex2", B[41].job)
		end)

		-- order 57 (pandaro): the T1 help the T2, not the other way; order 72: the T2 never help
		it("of level 1 follows one of level 2 too", function()
			NEED = { static = 0, mex = 0.9, eco = 0 }
			out(27)
			assert.equal("41", follows(27))
		end)

		it("of the static and of the eco goes to the builder of level 2 of its role when it comes out", function()
			NEED = { static = 0.9, mex = 0, eco = 0.5 }
			outMany(27, 28)
			assert.equal("25,21", follows(27, 28))
			out(42, "armack") -- the eco of level 2
			assert.equal("25,42", follows(27, 28))
			out(43, "armack") -- the static of level 2
			assert.equal("43,42", follows(27, 28))
		end)
	end)

	describe("the needs", function()
		it("of the eco: the energy missing or the metal stored, the higher", function()
			world.energy, world.storage, world.metal, world.metalStorage = 1000, 1000, 500, 1000
			world.ai.economytm:Update()
			assert.equal(0.5, builderstm:needOf("eco")) -- energy full, metal still
			world.energy, world.metal = 250, 0
			world.frame = 450
			world.ai.economytm:Update()
			assert.equal(0.75, builderstm:needOf("eco")) -- energy short, metal spent
		end)

		it("of the extractors: the ones to upgrade over our finished ones, 0 without one", function()
			local mexes = 0
			out(41, "armack")
			world.ai.buildingstm.Count = function() -- two of them promised or under way
				return mexes + 2, 2
			end
			assert.equal(0, builderstm:needOf("mex", B[41]))
			upgrades, mexes = 2, 8
			assert.equal(0.25, builderstm:needOf("mex", B[41]))
			upgrades = 8
			assert.equal(1, builderstm:needOf("mex", B[41]))
		end)

		it("of the static: the enemy over the enemy and ours that may fire at it", function()
			local leader = out(21)
			assert.equal(0, builderstm:needOf("static", leader))
			local LIST = world.ai.enemyam.LIST
			LIST[#LIST + 1] = { UNIT = world.DEFS[world.ids.armwar], x = 600, z = 384 }
			SgoTeam.place(world, 801, "armwar", 1, 500, 384)
			local ALL = world.ai.alliesam.ALL
			ALL[#ALL + 1] = { id = 801, team = SgoTeam.TEAM, UNIT = world.DEFS[world.ids.armwar], finished = true }
			assert.equal(0.5, builderstm:needOf("static", leader))
		end)
	end)

	it("write a line posts a minute", function()
		NEED = { static = 0.9, mex = 0, eco = 0 }
		mex = true
		outMany(21, 27)
		builderstm:postsTurn(1800)
		local text = "posts n=3 eco2=26 static=25 expanders=22,23,24 eco=21 t2mex=0 t2eco=0 t2static=0"
			.. " hstatic=1/0 hexp=0/0 heco=0/0 ht2mex=0/0 ht2eco=0/0 ht2static=0/0 hcommander=0/0 commander=expansion"
		assert.equal(1, lines(text))
	end)
end)
