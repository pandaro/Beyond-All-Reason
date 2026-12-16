---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- order 49: the posts of the builders and the helpers (builders_posts.lua)
describe("SGO BuildersTM, the posts and the helpers (order 49)", function()
	local world ---@type table
	local builderstm ---@type table
	local tactictm ---@type table
	local B ---@type table<integer, table>
	local safe, mex, upgrades ---@type integer, boolean, integer
	local taken ---@type integer? the spots of the area taken; nil: the four spots less the safe ones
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
		safe, mex, upgrades, NEED, taken = 4, false, 0, nil, nil
		local buildingstm = world.ai.buildingstm
		buildingstm.areaSpots, buildingstm.areaMade = 4, true
		for i = 1, world.grid.gridArea do
			buildingstm.LANE[i], buildingstm.AREA[i] = true, true
		end
		buildingstm.AreaTaken = function()
			return taken or #SPOTS - safe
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

	it("the expanders wanted: 3 x safe / (safe + taken), rounded, from 1 to 3 (order 50)", function()
		local WANTED = {}
		for _, case in ipairs({ { 20, 4 }, { 5, 8 }, { 0, 8 }, { 0, 0 }, { 10, 10 } }) do
			safe, taken = case[1], case[2]
			WANTED[#WANTED + 1] = builderstm:expandersWanted()
		end
		assert.same({ 3, 1, 1, 1, 2 }, WANTED) -- 2.5 up; 1.15; 0; nothing at all; 1.5 up
		assert.same({ 10, 10 }, { builderstm.safe, builderstm.taken })
		world.ai.buildingstm.areaMade = false -- before the areas
		assert.equal(3, builderstm:expandersWanted())
	end)

	it("are filled in order: eco, the expanders wanted but the commander, static; the others help", function()
		out(21)
		assert.equal("eco", posts(21))
		out(22)
		assert.equal("eco,expansion", posts(21, 22))
		outMany(23, 24)
		assert.equal("eco,expansion,expansion,static", posts(21, 22, 23, 24))
		outMany(25, 27)
		assert.equal("eco,expansion,expansion,static,helper,helper,helper", posts(21, 22, 23, 24, 25, 26, 27))
		assert.same({ "eco", "helper" }, { tactictm:BuilderRole(B[21]), tactictm:BuilderRole(B[25]) })
		assert.same({ 1, 2, 1 }, { lines("to=eco why=fill"), lines("to=expansion why=short"), lines("to=static why=fill") })
		B[10].home = true -- the commander fled: no more an expander; three wanted of level 1 at the next count
		builderstm:Ready(B[25])
		assert.equal("expansion", posts(25))
	end)

	it("the expanders counted again when a job is done: of too many a helper, a helper an expander", function()
		mex = true
		outMany(21, 24)
		mex = false
		builderstm:Ready(B[23]) -- no extractor now: it keeps its post and helps
		assert.same({ "expansion", "follow" }, { posts(23), B[23].job })
		safe = 1 -- 1 wanted, the commander
		builderstm:Ready(B[24])
		assert.equal("expansion,helper", posts(22, 23)) -- 22 at its extractor: it stays
		assert.equal(1, lines("unit=23 level=1 from=expansion to=helper why=few"))
		B[22].job = "mex" -- its extractor done: a helper
		builderstm:Ready(B[22])
		assert.same({ "helper", "follow" }, { posts(22), B[22].job })
		world.units[23].x, world.units[23].z = 1000, 650 -- by the spot 3
		safe = 4 -- 3 wanted: the helper closest to a free and safe spot first
		builderstm:Ready(B[21])
		assert.equal("expansion,expansion", posts(22, 23))
		assert.equal(2, lines("unit=23 level=1 from=helper to=expansion why=short")) -- out, and now
	end)

	it("an expander with no extractor keeps its post and helps; with one, it takes it when a job is done", function()
		out(21)
		out(22)
		assert.same({ "expansion", "21", "help:eco" }, { posts(22), follows(22), B[22].need })
		mex = true
		builderstm:Ready(B[21])
		assert.same({ "expansion", "mex" }, { posts(22), B[22].job })
	end)

	it("a post of level 1 dead: the helper closest to where it was takes it; none, it waits for one", function()
		outMany(21, 24)
		out(25, "armck", 1000, 900)
		out(26, "armck", 200, 200)
		world.units[21].x, world.units[21].z = 300, 300
		dies(21)
		assert.same({ "eco", "helper" }, { B[26].post, B[25].post or "helper" })
		assert.equal(1, lines("unit=26 level=1 from=helper to=eco why=dead"))
		dies(24) -- the static: 25 the only helper
		assert.equal("static", B[25].post)
		dies(22) -- no helper: one expander
		assert.equal(1, builderstm:holders(1, "expansion"))
		out(27)
		assert.equal("expansion", B[27].post)
		assert.equal(1, lines("unit=27 level=1 from=helper to=expansion why=dead"))
		B[23].home = true -- fled: it leaves its post, back it helps
		builderstm:posts(nil)
		assert.equal(1, lines("unit=23 level=1 from=expansion to=helper why=fled"))
	end)

	it("of level 2: mex, eco, static; a post dead taken by the closest helper of level 2, else by the next out", function()
		outMany(21, 24)
		out(41, "armack")
		out(42, "armack")
		out(43, "armack")
		out(44, "armack")
		assert.equal("mex,eco,static,helper", posts(41, 42, 43, 44))
		assert.same({ B[41], B[42], B[43] }, { builderstm.t2Mex, builderstm.t2Eco, builderstm.t2Static })
		dies(42)
		assert.same({ "eco", builderstm.t2Eco }, { B[44].post, B[44] })
		dies(43) -- no helper of level 2: the static of level 1 has none to give
		assert.same({ nil, "static" }, { builderstm.t2Static, B[24].post })
		out(45, "armack")
		assert.equal("static", B[45].post)
		dies(41)
		assert.is_nil(builderstm.t2Mex)
		out(46, "armack")
		assert.same({ "mex", B[46] }, { B[46].post, builderstm.t2Mex })
	end)

	it("of level 2, the fourth: a helper, with many extractors to upgrade too (order 50: one on mex)", function()
		outMany(21, 24)
		upgrades = 12
		for unitID = 41, 46 do
			out(unitID, "armack")
		end
		assert.equal("mex,eco,static,helper,helper,helper", posts(41, 42, 43, 44, 45, 46))
		assert.equal(1, builderstm:holders(2, "mex"))
	end)

	describe("a helper", function()
		before_each(function()
			mex = true
			outMany(21, 24) -- eco 21, expanders 22 and 23 at their extractors, static 24
			mex = false
			out(41, "armack") -- the first of the extractors of level 2
		end)

		it("follows the highest need over its help: three needs apart", function()
			NEED = { static = 0.9, mex = 0.5, eco = 0.2 }
			outMany(25, 27)
			assert.equal("24,41,24", follows(25, 26, 27)) -- 0.9; 0.45 < 0.5; 0.45 > 0.33 > 0.2
		end)

		it("follows the highest need over its help: three needs the same; of two as high static, mex, eco", function()
			NEED = { static = 0.5, mex = 0.5, eco = 0.5 }
			outMany(25, 27)
			assert.equal("24,41,21", follows(25, 26, 27))
		end)

		it("with no need: the one with less help, then static, mex, eco", function()
			NEED = { static = 0, mex = 0, eco = 0 }
			B[22].job, B[23].job = "follow", "follow" -- the expanders follow: none to help
			B[22].leaderID, B[23].leaderID = 41, 41
			outMany(25, 27)
			assert.equal("24,21,24", follows(25, 26, 27))
		end)

		it("does not change when the needs change: only when the one it follows dies, flees or has no job", function()
			NEED = { static = 0.9, mex = 0, eco = 0 }
			out(25)
			NEED = { static = 0, mex = 0, eco = 0.9 }
			builderstm:Ready(B[21])
			builderstm:postsTurn(150)
			assert.equal("24", follows(25))
			B[24].waiting = true -- no job: it chooses again at the next turns
			builderstm:postsTurn(300)
			assert.same({ "0", true }, { follows(25), B[25].waiting })
			builderstm:Ready(B[25])
			assert.equal("21", follows(25))
			B[21].home = true
			builderstm:postsTurn(450)
			assert.equal("0", follows(25))
		end)

		it("follows an expander of level 1 last, when the others with a need have help enough", function()
			NEED = { static = 0.5, mex = 0, eco = 0 }
			out(25) -- the static has no help: there
			out(26) -- its help as its buildpower: the expander with less help
			out(27)
			assert.equal("24,22,23", follows(25, 26, 27))
			B[22].job = "mex"
			builderstm:Ready(B[22]) -- its extractor done: its helpers choose again
			assert.same({ "0", true }, { follows(26), B[26].waiting })
		end)

		it("of the static and of the eco goes to the builder of level 2 of its role when it comes out", function()
			NEED = { static = 0.9, mex = 0, eco = 0.5 }
			outMany(25, 26)
			assert.equal("24,21", follows(25, 26))
			out(42, "armack") -- the eco of level 2
			assert.equal("24,42", follows(25, 26))
			out(43, "armack") -- the static of level 2
			assert.equal("43,42", follows(25, 26))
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
		outMany(21, 25)
		builderstm:postsTurn(1800)
		local text = "posts static=24 expanders=22,23 wanted=3 safe=4 taken=0 eco=21 t2mex=0 t2eco=0 t2static=0"
			.. " hstatic=1/0 hexp=0/0 heco=0/0 ht2mex=0/0 ht2eco=0/0 ht2static=0/0 hcommander=0/0 commander=expansion"
		assert.equal(1, lines(text))
	end)
end)
