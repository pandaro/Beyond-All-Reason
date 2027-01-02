---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- order 155 (pandaro): the energy by levels of the storage, one for every role (ENERGY_LEVELS of management_tm.lua)
describe("SGO ManagementTM, the levels of the energy", function()
	local world ---@type table
	local ids ---@type table<string, integer>
	local managementtm, builderstm, commandertm ---@type table, table, table
	local builder, commander ---@type table, table
	local fusions ---@type integer
	local VALUES ---@type table<string, number>

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	before_each(function()
		world = SgoTeam.new({ { x = 300, y = 10, z = 300 } })
		ids, fusions, VALUES = world.ids, 0, {}
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		managementtm, builderstm, commandertm = world.ai.managementtm, world.ai.builderstm, world.ai.commandertm
		SgoTeam.place(world, 10, "armcom", cell(3, 3))
		SgoTeam.place(world, 20, "armck", cell(3, 3))
		commander, builder = SgoTeam.behaviour(world, 10), SgoTeam.behaviour(world, 20)
		commander.ready, builder.ready = true, true
		managementtm.OPENING.over = true
		world.ai.labstm.T1Again = function() end
		for _, reader in ipairs({ "Input", "Peek" }) do
			local read = managementtm[reader]
			managementtm[reader] = function(self, name)
				return name == "fusions" and fusions or VALUES[name] or read(self, name)
			end
		end
		world.ai.economytm.EnergyKind, world.ai.economytm.wind = nil, 30 -- the wind is what the eco makes
	end)

	local function levels(energy, metal, ask)
		VALUES.energyLevel, VALUES.metalLevel, VALUES.energyAsk = energy, metal, ask
	end

	local function wants(role, energy, metal, ask)
		levels(energy, metal, ask)
		local wanted, rule = managementtm:RoleEnergy(role)
		return wanted and rule or false
	end

	it("the eco: under half always, up to 80% only with more consumed than made, over it never", function()
		assert.is_false(wants("eco", 0.6, 0.5, 1))
		assert.equal("ask", wants("eco", 0.6, 0.5, 1.1))
		assert.equal("low", wants("eco", 0.4, 0, 0.5))
		assert.is_false(wants("eco", 0.81, 1, 3))
	end)

	it("the eco of level 2 as well, with the fusion: between them only the extractors", function()
		local function jobs(energy, ask)
			levels(energy, 0.5, ask)
			local JOBS, count = managementtm:T2EcoJobs()
			return table.concat(JOBS, ",", 1, count)
		end
		assert.equal("mex2", jobs(0.6, 1))
		assert.equal("fusion,ageo,mex2", jobs(0.6, 1.1))
		assert.equal("fusion,ageo,mex2", jobs(0.4, 0.5))
		assert.equal("aconverter,mex2", jobs(0.81, 3))
		fusions = 1 -- the 5% is of level 1 alone
		assert.equal("fusion,ageo,mex2", jobs(0.4, 0.5))
		managementtm.ENERGY_LEVELS = false
		assert.equal("fusion,ageo,mex2", jobs(0.6, 1))
	end)

	it("who expands under 10%, a static under 5%, with some metal; a helper and level 2 never", function()
		assert.equal("level", wants("expansion", 0.08, 0.06, 2))
		assert.is_false(wants("expansion", 0.08, 0.04, 2))
		assert.is_false(wants("expansion", 0.11, 0.5, 2))
		assert.is_false(wants("static", 0.08, 0.5, 2))
		assert.equal("level", wants("static", 0.04, 0.06, 0.5))
		assert.is_false(wants("static", 0.04, 0.04, 2))
		assert.is_false(wants("helper", 0, 1, 2))
		assert.is_false(wants("advanced", 0, 1, 2))
	end)

	it("with a fusion finished never over 5%, whatever the role", function()
		fusions = 1
		assert.is_false(wants("expansion", 0.08, 0.5, 2))
		assert.is_false(wants("eco", 0.3, 0.5, 2))
		assert.equal("fusion", wants("eco", 0.04, 0, 0.5))
		assert.equal("fusion", wants("expansion", 0.04, 0.06, 0.5))
		assert.is_false(wants("helper", 0.04, 0.5, 2))
	end)

	it("a wall of panels no more: the metal high and the energy at 20%", function()
		assert.is_false(wants("expansion", 0.2, 0.9, 2))
		managementtm.ENERGY_LEVELS = false
		assert.equal("wall", wants("expansion", 0.2, 0.9, 0))
	end)

	describe("who builds", function()
		local function made(unit) -- what it goes to make, and its need
			local UNIT = world.ai.armygm.DEFS[unit.defID or 0]
			return { UNIT and UNIT.name, unit.need }
		end

		local function jobOf(post, energy, metal, ask)
			levels(energy, metal, ask)
			builderstm:release(builder)
			builder.post = post
			builderstm:roleJob(builder)
			return made(builder)
		end

		it("the eco chooses which, the others only the solar, where the wind is strong too", function()
			builderstm.homeJob = function()
				return false
			end
			assert.same({ "armwin", "energy:eco" }, jobOf("eco", 0.4, 0.5, 1))
			assert.same({ "armsolar", "energy:expansion" }, jobOf("expansion", 0.08, 0.5, 1))
			assert.same({ "armsolar", "energy:static" }, jobOf("static", 0.04, 0.5, 1))
			fusions = 1
			assert.same({ "armsolar", "energy:eco" }, jobOf("eco", 0.04, 0.5, 1))
		end)

		it("a static does not walk back to the base for it", function()
			builderstm.tryOutpost = function()
				return false
			end
			builderstm.staticJob = function(_, unit)
				unit.need = "tower"
				return true
			end
			assert.same({ nil, "tower" }, jobOf("static", 0.04, 0.5, 1))
			assert.equal("armsolar", jobOf("expansion", 0.04, 0.5, 1)[1])
		end)

		it("one of level 2 that is not the eco never, at the front neither", function()
			SgoTeam.place(world, 40, "armack", cell(3, 3))
			local advanced = SgoTeam.behaviour(world, 40)
			levels(0, 1, 2)
			for _, post in ipairs({ "mex", "static" }) do
				builderstm:release(advanced)
				advanced.ready, advanced.post = true, post
				builderstm:roleJob(advanced)
				local UNIT = world.ai.armygm.DEFS[advanced.defID or 0]
				assert.is_nil(UNIT and world.env.BuildingKinds[UNIT.name] == "fusion" or nil)
				assert.is_not.equal("t2eco:energy", advanced.need)
			end
		end)

		it("the commander by the role of its step, and never while it helps", function()
			local BY_STEP = {}
			builderstm.expanderMex, builderstm.follow =
				function(_, unit)
					unit.need = "expansion"
					return true
				end, function(_, unit)
					unit:Clear()
					unit.need = "follow"
					return true
				end
			builderstm.t2Mex, builderstm.t2Eco = commander, commander
			commandertm.armyJob = function()
				return true
			end
			commandertm.homeJob, commandertm.t2LabJob = commandertm.armyJob, commandertm.armyJob
			for _, LEVEL in ipairs({ { 0.08, 1 }, { 0.04, 1 }, { 0.4, 1 } }) do
				for step = 1, 6 do
					commandertm.NextStep = function()
						return step, "spec"
					end
					levels(LEVEL[1], 0.5, LEVEL[2])
					builderstm:release(commander)
					commandertm:Job(10)
					BY_STEP[#BY_STEP + 1] = commander.defID == ids.armsolar and "1"
						or commander.defID == ids.armwin and "w"
						or "0"
				end
			end
			-- expansion, front, t2mex, home, t2lab, t2eco: at 8%, 4%, 40%
			assert.equal("100w00" .. "110w00" .. "000w00", table.concat(BY_STEP))
			managementtm.ENERGY_LEVELS = false
			commandertm.NextStep = function()
				return 1, "spec"
			end
			builderstm:release(commander)
			levels(0.04, 0.5, 2)
			commandertm:Job(10)
			assert.is_nil(commander.defID)
		end)

		it("in the black box a line for every generator, in the opening too: who, the role and the rule", function()
			world.env.DebugGM.BLACKBOX = true
			jobOf("expansion", 0.08, 0.5, 1)
			local LINES = {}
			local function seen()
				for _, line in ipairs(world.echoes) do
					LINES[#LINES + 1] = line:match("energybuild .*")
				end
				world.echoes = {}
			end
			seen()
			managementtm.OPENING.over = false
			managementtm.OpeningJobs = function()
				return { "startEnergy" }, 1
			end
			builderstm:release(commander)
			assert.is_true(builderstm:openingJob(commander, nil))
			seen()
			assert.same({
				"energybuild unit=20 who=t1 role=expansion def=armsolar rule=level energy=0.080 metal=0.500 ask=1.00 levels=1",
				"energybuild unit=10 who=commander role=opening def=armwin rule=startEnergy energy=0.080 metal=0.500 ask=1.00"
					.. " levels=1",
			}, LINES)
		end)
	end)
end)
