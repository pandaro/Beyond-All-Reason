---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local SECOND = 30

-- order 89 (pandaro): no normal fusion with an advanced one alive; one big yard at a time. What ManagementTM took from
-- the tactics is in the specs of labs_score, labs_t2 and builders_tm
describe("SGO ManagementTM", function()
	local world ---@type table
	local ids ---@type table<string, integer>
	local managementtm, labstm, builderstm ---@type table, table, table
	local eco ---@type table the eco of level 2
	local nextID ---@type integer
	local T3 ---@type integer the def ID of armshltx

	-- two spots far from the builders
	local SPOTS = { { x = 300, y = 10, z = 700 }, { x = 1000, y = 10, z = 700 } }

	-- the parts of the storages full, after the short average of EconomyTM. The energy is wanted (order 52): asked 1.2
	-- times the income
	local function stored(metal, energy, pull)
		world.metal, world.energy = metal * world.metalStorage, energy * 1000
		world.flows.metal.income, world.flows.energy.income, world.flows.energy.pull = 90, 3000, pull or 3600
		world.frame = world.frame + 16 * SECOND
		world.ai.economytm:Update()
		managementtm:refresh(true)
	end

	local function builder(name, x, z, post) -- of the team at x, z, with no job
		nextID = nextID + 1
		SgoTeam.place(world, nextID, name, 1, x, z)
		local behaviour = SgoTeam.behaviour(world, nextID)
		behaviour.ready, behaviour.post, behaviour.exit = true, post, nextID
		return behaviour
	end

	-- a building of the team at x, z, started by the builder (nil: nobody), finished if given
	local function make(name, x, z, builderID, finished)
		nextID = nextID + 1
		SgoTeam.place(world, nextID, name, 1, x, z).beingBuilt = true
		SgoTeam.created(world, nextID, builderID)
		if finished then
			SgoTeam.finished(world, nextID)
		end
		return nextID
	end

	local function start(unit) -- the building that the builder goes to make, started: its unit ID
		return make(world.DEFS[unit.defID].name, unit.x, unit.z, unit.id, false)
	end

	local function lines(text) -- the lines of the black box with text
		local count = 0
		for _, line in ipairs(world.echoes) do
			count = count + (line:find(text, 1, true) and 1 or 0)
		end
		return count
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		ids, nextID = world.ids, 1000
		SgoTeam.load(world)
		labstm = SgoTeam.loadLabs(world)
		managementtm, builderstm = world.ai.managementtm, world.ai.builderstm
		world.env.DebugGM.BLACKBOX = true
		SgoTeam.place(world, 10, "armcom", world.grid:GridToIndex(2, 2))
		SgoTeam.behaviour(world, 10)
		-- the lab of level 3, that armack builds
		local DEFS = world.DEFS
		T3 = #DEFS + 1
		DEFS[T3] = { defId = T3, name = "armshltx", isImmobile = true, isFactory = true, techLevel = 3, side = "arm" }
		DEFS[T3].BUILDS, DEFS[T3].metalCost, DEFS[T3].category = { "armvang" }, 7900, "factory"
		DEFS[T3].xsize, DEFS[T3].zsize = 18, 18
		DEFS[T3 + 1] = {
			defId = T3 + 1,
			name = "armvang",
			mtype = "bot",
			xsize = 6,
			zsize = 6,
			BUILDS = {},
			techLevel = 3,
			side = "arm",
		}
		-- a tower that costs as a big yard
		DEFS[T3 + 2] = { defId = T3 + 2, name = "armanni", isImmobile = true, techLevel = 2, side = "arm", BUILDS = {} }
		DEFS[T3 + 2].metalCost, DEFS[T3 + 2].category, DEFS[T3 + 2].xsize, DEFS[T3 + 2].zsize = 3500, "turret", 4, 4
		for defId = T3, T3 + 2 do
			world.ai.armygm.UNITS[DEFS[defId].name] = DEFS[defId]
			ids[DEFS[defId].name] = defId
		end
		table.insert(DEFS[ids.armack].BUILDS, "armshltx")
		labstm.T2Finished = function() -- an advanced lab of ours finished: the T3 is due by the economy
			return true
		end
		eco = builder("armack", 400, 400, "eco")
		stored(0.5, 0.4)
	end)

	describe("the fusions with an advanced one of ours", function()
		local advanced ---@type integer

		before_each(function()
			advanced = make("armafus", 900, 200, nil, false)
		end)

		it("under way: the normal ones as before", function()
			stored(0.95, 0.6) -- a second yard may be opened
			assert.is_true(builderstm:tryFusion(eco))
			assert.equal(ids.armfus, eco.defID)
		end)

		it(
			"finished: another advanced one under 80% of the energy, with little consumed; never a normal one",
			function()
				managementtm.ENERGY_LEVELS = false -- the rule of before order 155: energy_levels_spec.lua has the one of now
				SgoTeam.finished(world, advanced)
				stored(0.5, 0.77, 100) -- order 109 (pandaro): the consumption does not count, nor do the converters
				assert.is_true(builderstm:t2EcoJob(eco))
				assert.equal(ids.armafus, eco.defID)
				eco:Build("mex2", -1, ids.armmoho, 300, 700)
				stored(0.5, 0.81)
				builderstm:t2EcoJob(eco)
				assert.is_true(eco.defID ~= ids.armafus and eco.defID ~= ids.armfus)
				local UNIT = world.ai.armygm.UNITS.armack -- one that does not build it: no normal one either
				UNIT.BUILDS, builderstm.CAN_BUILD[UNIT.defId] = { "armmoho", "armfus" }, nil
				stored(0.5, 0.4)
				assert.is_false(builderstm:tryFusion(eco))
			end
		)

		it("lost: the normal ones again", function()
			SgoTeam.finished(world, advanced)
			SgoTeam.dead(world, advanced)
			stored(0.5, 1)
			assert.is_true(builderstm:tryFusion(eco))
			assert.equal(ids.armfus, eco.defID)
		end)
	end)

	describe("the big yard", function()
		-- pandaro, 23 December 2026 (D95-28): taken holds back as started, of any kind
		it("a fusion that a builder goes to, or under way: no other fusion, no advanced one, no T3", function()
			local other = builder("armack", 420, 400, "mex")
			assert.is_true(builderstm:tryFusion(other)) -- it goes to it
			assert.is_false(managementtm:YardFree(ids.armfus, eco))
			assert.is_false(builderstm:tryFusion(eco))
			assert.is_false(managementtm:YardFree(ids.armafus, eco))
			assert.is_false(labstm:T3Due(eco))
			assert.is_true(managementtm:YardFree(ids.armafus, other)) -- the one that goes to it may change its mind
			start(other)
			assert.is_false(managementtm:YardFree(ids.armafus, eco))
			assert.is_false(builderstm:tryFusion(eco))
			assert.is_true(labstm:T3Due()) -- due, but the yard is not free
			assert.is_false(labstm:T3Due(eco))
			assert.is_false(builderstm:tryT3(eco))
			SgoTeam.finished(world, other.buildingID)
			assert.is_true(labstm:T3Due(eco))
		end)

		it("the T3 only taken by a builder: no fusion till it dies, flees or takes another job", function()
			local function taken() -- a builder that goes to make the T3
				local other = builder("armack", 420, 400, "mex")
				other:Build("lab", 1, T3, 900, 200)
				assert.equal(1, #managementtm:Yards())
				assert.is_false(builderstm:tryFusion(eco))
				return other
			end
			local other = taken()
			SgoTeam.dead(world, other.id)
			other:OwnerDead()
			assert.is_true(managementtm:YardFree(ids.armfus, eco))
			other = taken()
			builderstm:leave(other, 1, world.frame)
			assert.is_true(managementtm:YardFree(ids.armfus, eco))
			other = taken()
			other:Build("mex2", -1, ids.armmoho, 300, 700)
			assert.is_true(builderstm:tryFusion(eco))
		end)

		it("one only taken, a second with the storages full enough; two taken, never a third", function()
			builder("armack", 420, 400, "mex"):Build("lab", 1, T3, 900, 200)
			assert.is_false(managementtm:YardFree(ids.armfus, eco))
			stored(0.91, 0.51)
			assert.is_true(builderstm:tryFusion(eco))
			assert.is_false(managementtm:YardFree(ids.armfus, builder("armack", 440, 400, "static")))
		end)

		it("the T3 under way: no fusion; finished, a fusion", function()
			local lab = make("armshltx", 900, 200, nil, false)
			assert.is_false(builderstm:tryFusion(eco))
			assert.is_nil(eco.job)
			SgoTeam.finished(world, lab)
			assert.is_true(builderstm:tryFusion(eco))
		end)

		it("a second one with the metal over 90% and the energy over 50%, never a third", function()
			make("armfus", 900, 200, nil, false)
			for _, CASE in ipairs({ { 0.91, 0.49, false }, { 0.89, 0.51, false }, { 0.91, 0.51, true } }) do
				stored(CASE[1], CASE[2])
				assert.equal(CASE[3], managementtm:YardFree(ids.armfus, eco))
			end
			assert.is_true(builderstm:tryFusion(eco))
			start(eco)
			local other = builder("armack", 420, 400, "mex")
			assert.is_false(managementtm:YardFree(ids.armfus, other))
			assert.is_false(builderstm:tryFusion(other))
		end)

		it("is by the cost: a tower of 3,500 is none, nor is an advanced converter", function()
			make("armanni", 900, 200, nil, false)
			make("armmmkr", 1000, 200, nil, false)
			assert.same({}, managementtm:Yards())
			assert.is_true(managementtm:YardFree(ids.armfus, eco))
			make("armfus", 700, 200, nil, false)
			assert.is_true(managementtm:YardFree(ids.armmmkr, eco)) -- not a big one: always
			assert.is_true(managementtm:YardFree(ids.armanni, eco))
		end)

		it("not free: the eco of level 2 goes on with the next job of its list", function()
			make("armfus", 900, 200, builder("armack", 850, 200, "mex").id, false)
			local AGEO = 0
			builderstm.tryAgeo = function()
				AGEO = AGEO + 1
				return false
			end
			assert.is_true(builderstm:t2EcoJob(eco))
			assert.same({ 1, "mex2", "t2mex" }, { AGEO, eco.job, eco.need })
		end)
	end)

	describe("a yard that nobody works on", function()
		local maker, yard ---@type table, integer

		before_each(function()
			eco.waiting = false
			maker = builder("armack", 880, 200, "mex")
			assert.is_true(builderstm:tryFusion(maker))
			yard = start(maker)
			managementtm:Update()
		end)

		local function loseMaker()
			SgoTeam.dead(world, maker.id)
			maker:OwnerDead()
		end

		it("is finished by the first builder of level 2 free, before any other job", function()
			builderstm:assign(eco) -- its builder works on it: the eco has jobs of its own
			assert.are_not.equal("yard", eco.need)
			builderstm:release(eco)
			loseMaker()
			local con = builder("armck", 400, 420, nil) -- of level 1: not it
			builderstm:assign(con)
			assert.are_not.equal("yard", con.need)
			builderstm:release(con)
			builderstm:assign(eco)
			assert.same({ "assist", yard, "yard" }, { eco.job, eco.buildingID, eco.need })
			assert.equal(CMD.GUARD, world.orders[#world.orders].commands[1])
			assert.equal(1, lines("yard event=resume def=armfus unit=" .. yard .. " by=" .. eco.id .. " second=no"))
			local other = builder("armack", 420, 400, "static")
			builderstm:assign(other) -- one is on it
			assert.are_not.equal("yard", other.need)
			SgoTeam.finished(world, yard)
			for _, YARD in ipairs(managementtm:Yards()) do -- the free ones may go to another
				assert.are_not.equal(yard, YARD.id)
			end
		end)

		it("by the eco of level 2 first, if it waits", function()
			loseMaker()
			local other = builder("armack", 420, 400, "static")
			eco.waiting = true
			assert.is_false(builderstm:resumeYard(other))
			eco.waiting = false -- it has a job: not free
			assert.is_true(builderstm:resumeYard(other))
			assert.equal(yard, other.buildingID)
		end)

		it("not by one that fled", function()
			loseMaker()
			SgoTeam.fled(world, eco.id, true)
			assert.is_false(builderstm:resumeYard(eco))
		end)
	end)

	-- order 95: the one of an advanced lab died: 2,600 of metal, no big yard, stood there with the pushes stopped
	describe("a lab that nobody works on", function()
		local function leave(name) -- a lab in the base, its maker dead: its unit ID
			local maker = builder("armck", 380, 400, nil)
			local lab = make(name, 400, 300, nil, false)
			maker.job, maker.buildingID = "lab", lab
			assert.is_false(builderstm:resumeLab(eco)) -- its maker works on it
			SgoTeam.dead(world, maker.id)
			maker:OwnerDead()
			return lab
		end

		before_each(function()
			eco.waiting = false
		end)

		for _, name in ipairs({ "armlab", "armalab" }) do
			it("is finished by the first builder free, before any other job: " .. name, function()
				local lab = leave(name)
				builderstm.openingJob = function()
					error("a job before the lab")
				end
				local con = builder("armck", 400, 420, "eco") -- of level 1 too
				builderstm:assign(con)
				assert.same({ "assist", lab, "resumelab" }, { con.job, con.buildingID, con.need })
				assert.equal(CMD.GUARD, world.orders[#world.orders].commands[1])
				assert.is_false(builderstm:resumeLab(eco)) -- one is on it
				builderstm.openingJob = nil -- the true one again
				SgoTeam.finished(world, lab)
				assert.are_not.equal(lab, con.buildingID)
			end)
		end

		-- D95-21 (pandaro): as the lab to make again (S8), of level 1 or 2
		it("not by the commander while a builder can finish it; by it when none can", function()
			SgoTeam.place(world, 10, "armcom", 1, 380, 300)
			local commander = SgoTeam.behaviour(world, 10)
			eco:OwnerDead()
			SgoTeam.dead(world, eco.id)
			for _, name in ipairs({ "armlab", "armalab" }) do
				local maker = builder("armck", 380, 400, "eco")
				local lab = make(name, 400, 300, nil, false)
				maker.job, maker.buildingID = "lab", lab
				local con = builder("armck", 400, 420, "eco")
				maker:Clear() -- it left it
				con.job = "solar" -- it comes when that is done
				assert.is_false(builderstm:resumeLab(commander))
				maker:OwnerDead()
				SgoTeam.dead(world, maker.id)
				assert.is_false(builderstm:resumeLab(commander))
				con.post = "static" -- not in the base, where the lab is
				assert.is_true(builderstm:resumeLab(commander))
				assert.same({ "assist", lab, "resumelab" }, { commander.job, commander.buildingID, commander.need })
				commander:Clear()
				con.post = "eco"
				SgoTeam.fled(world, con.id, true)
				assert.is_true(builderstm:resumeLab(commander))
				commander:Clear()
				con:OwnerDead()
				SgoTeam.dead(world, con.id)
				SgoTeam.dead(world, lab)
			end
		end)

		it("by an eco that follows and by a builder that helps too, at their next look", function()
			local lab = leave("armalab")
			local con = builder("armck", 400, 420, "eco")
			builderstm:follow(con, eco)
			builderstm:ecoRecheck(con, world.frame)
			assert.same({ "assist", lab, "resumelab" }, { con.job, con.buildingID, con.need })
			builderstm:release(con)
			con:Assist(eco.id, false)
			con.helping = true
			builderstm:recheck(con, world.frame)
			assert.same({ lab, "resumelab", false }, { con.buildingID, con.need, con.helping })
		end)

		it("not by one that fled, nor by an expander out of the base; not the one of level 3", function()
			local lab = leave("armalab")
			SgoTeam.fled(world, eco.id, true)
			assert.is_false(builderstm:resumeLab(eco))
			SgoTeam.fled(world, eco.id, false)
			builderstm.limitOf = function()
				return "expansion"
			end
			assert.is_false(builderstm:resumeLab(eco))
			builderstm.limitOf = function() end
			SgoTeam.finished(world, lab)
			make("armshltx", 900, 200, nil, false) -- a big yard: resumeYard
			assert.is_false(builderstm:resumeLab(eco))
		end)
	end)

	it("the lines of the black box keep no input of the frame for who chooses after them", function()
		local economytm, part = world.ai.economytm, 0.3
		economytm.Part = function()
			return part
		end
		local YARD = { UNIT = world.DEFS[ids.armfus], id = 900, second = false }
		eco.defID = ids.armfus
		local WRITE = {
			yard = function()
				managementtm:YardResumed(YARD, eco)
			end,
			energybuild = function()
				managementtm:EnergyLine(eco, "eco", "low")
			end,
		}
		local VALUES = { yard = " metal=0.30 energy=0.30", energybuild = " energy=0.300 metal=0.300 ask=1.20 " }
		for kind, write in pairs(WRITE) do
			world.frame, part, economytm.NOW.energy.pull = world.frame + 1, 0.3, 3600
			write()
			assert.equal(1, lines(VALUES[kind]))
			part, economytm.NOW.energy.pull = 0.9, 6000 -- the turn of EconomyTM comes after it
			local READ = {}
			for n, name in ipairs({ "metalLevel", "energyLevel", "energyAsk" }) do
				READ[n] = managementtm:Input(name)
			end
			assert.same({ 0.9, 0.9, 2 }, READ)
			part, world.echoes = 0.3, {}
			write() -- what a choice has read in the frame is what the line says
			assert.equal(1, lines("=0.90"))
		end
	end)

	describe("the lines yard of the black box", function()
		it("open, done with its seconds, dead; blocked once until the yards change", function()
			assert.is_true(builderstm:tryFusion(eco))
			managementtm:Update()
			assert.equal(
				1,
				lines("yard event=open def=armfus unit=0 by=" .. eco.id .. " second=no metal=0.50 energy=0.40")
			)
			local yard = start(eco)
			local other = builder("armack", 420, 400, "mex")
			for _ = 1, 3 do
				assert.is_false(builderstm:tryFusion(other))
			end
			assert.equal(1, lines("yard event=blocked def=armfus unit=0 by=" .. other.id))
			assert.is_false(labstm:T3Due(other))
			assert.equal(1, lines("yard event=blocked def=armshltx"))
			stored(0.95, 0.6)
			assert.is_true(builderstm:tryFusion(other))
			managementtm:Update()
			assert.equal(
				1,
				lines("yard event=open def=armfus unit=0 by=" .. other.id .. " second=yes metal=0.95 energy=0.60")
			)
			SgoTeam.finished(world, yard)
			managementtm:Update()
			assert.equal(
				1,
				lines("yard event=done def=armfus unit=" .. yard .. " by=0 second=no metal=0.95 energy=0.60 seconds=16")
			)
			builderstm:release(other) -- it no longer goes to it
			managementtm:Update()
			assert.equal(1, lines("yard event=dead def=armfus unit=0 by=0 second=yes"))
			local lost = make("armfus", 900, 200, nil, false)
			managementtm:Update()
			assert.equal(1, lines("yard event=open def=armfus unit=" .. lost .. " by=0"))
			SgoTeam.dead(world, lost)
			managementtm:Update()
			assert.equal(1, lines("yard event=dead def=armfus unit=" .. lost))
		end)
	end)
end)
