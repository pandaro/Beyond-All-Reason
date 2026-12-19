---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- order 49: the posts of the builders and the helpers (builders_posts.lua)
describe("SGO BuildersTM, the posts and the helpers (order 49)", function()
	local world ---@type table
	local builderstm ---@type table
	local tactictm ---@type table
	local B ---@type table<integer, table>
	local safe, mex, upgrades, wanted ---@type integer, boolean, integer, integer
	local expandersWanted ---@type function the real one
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
		tactictm = world.ai.tactictm
		world.env.DebugGM.BLACKBOX = true
		local UNITS = world.ai.armygm.UNITS
		UNITS.armck.buildSpeed, UNITS.armack.buildSpeed, UNITS.armcom.buildSpeed = 90, 180, 300
		safe, mex, upgrades, NEED, wanted = 4, false, 0, nil, 3
		expandersWanted = builderstm.expandersWanted
		builderstm.expandersWanted = function() -- N (order 57), made up: 3 unless a spec says
			return wanted
		end
		local buildingstm = world.ai.buildingstm
		buildingstm.areaSpots, buildingstm.areaMade = 4, true
		for i = 1, world.grid.gridArea do
			buildingstm.LANE[i], buildingstm.AREA[i] = true, true
		end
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
		tactictm.RoleEnergy = function()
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

	-- order 57: eco, up to 3 expanders, static, a second eco over 5 builders, then a static and an expander up to N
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

	it("are filled in order with N = 4: eco, three expanders, static, second eco, static, expander", function()
		wanted = 4
		local SEEN = filled(9)
		assert.same({
			"eco",
			"eco,expansion",
			"eco,expansion,expansion,expansion,static",
			"eco,expansion,expansion,expansion,static,eco",
			"eco,expansion,expansion,expansion,static,eco,static,expansion,helper",
		}, { SEEN[1], SEEN[2], SEEN[5], SEEN[6], SEEN[9] })
		assert.same({ "eco", "helper" }, { tactictm:BuilderRole(B[21]), tactictm:BuilderRole(B[29]) })
		assert.same(
			{ 2, 4, 2 },
			{ lines("to=eco why=fill"), lines("to=expansion why=short"), lines("to=static why=fill") }
		)
		B[10].home = true -- the commander fled: still four expanders of level 1
		builderstm:Ready(B[29])
		assert.equal(4, builderstm:holders(1, "expansion"))
	end)

	it("are filled in order with N = 2: two expanders, the fifth a helper until the sixth", function()
		wanted = 2
		local SEEN = filled(6)
		assert.same({
			"eco,expansion,expansion,static,helper",
			"eco,expansion,expansion,static,eco,helper",
		}, { SEEN[5], SEEN[6] })
	end)

	it("are filled in order with N = 7: a static before every expander from the fourth", function()
		wanted = 7
		local SEEN = filled(15)
		assert.equal(
			"eco,expansion,expansion,expansion,static,eco,static,expansion,static,expansion,static,expansion,static,expansion,helper",
			SEEN[15]
		)
		assert.same({ 7, 5 }, { builderstm:holders(1, "expansion"), builderstm:holders(1, "static") })
		dies(27) -- a static dead: the helper takes it
		assert.equal("static", B[35].post)
		wanted = 3 -- fewer: nobody loses its post
		builderstm:posts(nil)
		assert.equal(7, builderstm:holders(1, "expansion"))
	end)

	it("N: the spots where it may work over the extractors a builder makes crossing the area, at least 1", function()
		builderstm.expandersWanted = expandersWanted
		local buildingstm = world.ai.buildingstm
		world.ai.ecoam.SpotState = function()
			return "free"
		end
		local mayWork = true
		buildingstm.MayWork = function()
			return mayWork
		end
		builderstm.crossFrames, builderstm.mexFrames, builderstm.crossDead = 300, 150, buildingstm.areaDead
		assert.equal(2, builderstm:expandersWanted()) -- 4 spots, 2 a crossing
		builderstm.mexFrames = 300
		assert.equal(4, builderstm:expandersWanted())
		mayWork = false -- no spot where it may work: at least 1
		assert.equal(1, builderstm:expandersWanted())
	end)

	it(
		"an expander fled keeps its post, nobody takes it; back it expands; dead, the closest to a spot takes it",
		function()
			outMany(21, 26)
			out(27, "armck", 1000, 650) -- by the spot 3
			out(28)
			B[22].home = true -- fled
			builderstm:posts(nil)
			assert.same({ "expansion", "helper", "helper" }, { posts(22), posts(27), posts(28) })
			assert.equal(0, lines("from=expansion"))
			B[22].home = false -- back, its health full: an extractor again
			mex = true
			builderstm:assign(B[22])
			assert.same({ "expansion", "mex" }, { posts(22), B[22].job })
			dies(22)
			assert.same({ "expansion", "helper" }, { posts(27), posts(28) })
			assert.equal(1, lines("unit=27 level=1 from=helper to=expansion why=dead"))
		end
	)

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
		B[27].home = true -- the static fled: it leaves its post, back it helps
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

	-- order 72 (pandaro): the eco of level 2
	it("of level 2 on the eco: converters, else energy, else extractors; each under its condition", function()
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
		local VALUES, use, excess = { fusionWanted = 0, energyOver = 1 }, 0, 0
		local Input = tactictm.Input
		tactictm.Input = function(self, name)
			return VALUES[name] or Input(self, name)
		end
		tactictm.Converters = function()
			return 600, use
		end
		local Now = world.ai.economytm.Now
		world.ai.economytm.Now = function(self, resource, field)
			return field == "excess" and excess or Now(self, resource, field)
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
		VALUES.energyOver = 0 -- the storage not enough: no converter; not converting: no energy
		assert.same({ "tryMex2", "t2mex" }, { eco("tryMex2 tryAconverter") })
		use = 100 -- converting, no overflow: the fusion, else the advanced geothermal
		assert.same({ "tryFusion,tryAgeo", "t2eco:energy" }, { eco("tryAgeo") })
		excess = 50 -- it overflows: no energy
		assert.same({ "tryMex2", "none" }, { eco("tryFusion") })
		assert.equal(1, lines("t2idle unit=42 post=eco why=noeco stored=false converting=true overflow=true"))
	end)

	-- order 75 (pandaro): one very big building at a time
	it("waits with a fusion while a very big one is under way, a line bigwait once a change", function()
		outMany(21, 26)
		out(41, "armack")
		local ids, buildingstm = world.ids, world.ai.buildingstm
		local pending, t3 = {}, false ---@type table<integer, integer>, boolean
		buildingstm.CountOf = function(_, defID)
			return 0, pending[defID] or 0, 0
		end
		tactictm.T3Building = function()
			return t3
		end
		tactictm.T3Lab = function()
			return nil
		end
		assert.is_false(builderstm:bigWait(B[41], ids.armfus))
		pending[ids.armafus] = 1 -- promised or started
		assert.is_true(builderstm:bigWait(B[41], ids.armfus))
		assert.is_true(builderstm:bigWait(B[41], ids.armfus)) -- the same: written once
		assert.equal(1, lines("bigwait def=armfus busy=armafus"))
		pending[ids.armafus], pending[ids.armfus] = 0, 1
		assert.is_true(builderstm:bigWait(B[41], ids.armfus))
		assert.equal(1, lines("bigwait def=armfus busy=armfus"))
		pending[ids.armfus], t3 = 0, true -- the lab of level 3
		assert.is_true(builderstm:bigWait(B[41], ids.armafus))
		assert.equal(1, lines("bigwait def=armafus busy=t3"))
		t3 = false
		assert.is_false(builderstm:bigWait(B[41], ids.armafus))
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
			B[21].home = true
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

		it("of the extractors: the ones to upgrade over the spots of the area, up to 1", function()
			upgrades = 2
			assert.equal(0.5, builderstm:needOf("mex"))
			upgrades = 9
			assert.equal(1, builderstm:needOf("mex"))
		end)

		it("of the static: the enemy over the enemy and ours within BALANCE_REACH", function()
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
