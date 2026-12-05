---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local MINUTE = 1800

describe("SGO TacticTM", function()
	local world ---@type table
	local tactictm ---@type table
	local ids ---@type table<string, integer>

	local SPOTS = {
		{ x = 300, y = 10, z = 300 },
		{ x = 500, y = 10, z = 300 },
		{ x = 1000, y = 10, z = 700 },
	}

	before_each(function()
		world = SgoTeam.new(SPOTS)
		ids = world.ids
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		tactictm = world.ai.tactictm
		SgoTeam.place(world, 20, "armck", 1)
		SgoTeam.behaviour(world, 20) -- the side of the team
	end)

	-- a turn of EconomyTM and of TacticTM at the frame
	local function turnAt(frame)
		world.frame = frame
		world.ai.economytm:Update()
		tactictm:Update()
	end

	local function intent(name)
		for _, RECORD in ipairs(tactictm:Intents()) do
			if RECORD.name == name then
				return RECORD
			end
		end
	end

	local function names()
		local INTENTS, count = tactictm:Intents()
		local list = {}
		for n = 1, count do
			list[n] = INTENTS[n].name
		end
		return list
	end

	describe("the curves", function()
		local Curve = function(C, x)
			return world.env.TacticTM.Curve(C, x)
		end

		it("are linear and inverse between from and to, and flat outside", function()
			local C = { curve = "linear", from = 2, to = 6 }
			assert.are.same({ 0, 0, 0.5, 1, 1 }, { Curve(C, -1), Curve(C, 2), Curve(C, 4), Curve(C, 6), Curve(C, 9) })
			C.curve = "inverse"
			assert.are.same({ 1, 0.5, 0 }, { Curve(C, 2), Curve(C, 4), Curve(C, 6) })
		end)

		it("are soft at both ends of a threshold, and logistic around their middle", function()
			local SOFT = { curve = "soft", from = 0, to = 10 }
			assert.are.same({ 0, 0.5, 1 }, { Curve(SOFT, 0), Curve(SOFT, 5), Curve(SOFT, 10) })
			assert.is_true(Curve(SOFT, 1) < 0.1) -- 0.028: flatter than the line at the ends
			local LOGISTIC = { curve = "logistic", mid = 600, slope = 0.012 }
			assert.are.equal(0.5, Curve(LOGISTIC, 600))
			assert.is_true(Curve(LOGISTIC, 300) < 0.03)
			assert.is_true(Curve(LOGISTIC, 900) > 0.97)
		end)

		it("give at least their floor, which takes the veto away", function()
			local C = { curve = "linear", from = 0, to = 1, floor = 0.4 }
			assert.are.same({ 0.4, 0.7, 1 }, { Curve(C, 0), Curve(C, 0.5), Curve(C, 1) })
		end)
	end)

	describe("the score", function()
		it("is the product of the considerations by the weight of the profile", function()
			turnAt(0) -- three spots free, the energy full, the metal low: the considerations of mex at 1
			assert.are.equal(0.8, intent("mex").score)
			assert.are.same({ 3, 1, 0.2 }, intent("mex").VALUES)
			assert.are.same({ 1, 1, 1 }, intent("mex").RESULTS)
		end)

		it("is 0 with a consideration at 0, a veto: the intent is not counted", function()
			turnAt(0)
			local _, count = tactictm:Intents()
			for k = 1, #SPOTS do
				world.ai.buildingstm:TakeSpot(k, ids.armmex, 102 + k)
			end
			turnAt(1)
			assert.are.equal(0, intent("mex").score)
			local _, after = tactictm:Intents()
			assert.are.equal(count - 1, after)
		end)

		it("orders the intents: energy before extractors when the energy is short, else the extractors", function()
			world.energy, world.metal = 100, 600
			turnAt(0)
			assert.are.equal("energy", names()[1])
			assert.is_true(intent("mex").score > 0)
			world.energy = 1000
			turnAt(16 * 30) -- the short average of EconomyTM has only the full readings
			assert.are.equal("mex", names()[1])
			assert.is_true(intent("energy").score < intent("mex").score)
		end)

		it("lets two energy buildings be under way while the energy is short, else one", function()
			world.energy = 100
			turnAt(0)
			assert.are.equal(2, intent("energy").pending)
			world.energy = 1000
			turnAt(16 * 30)
			assert.are.equal(1, intent("energy").pending)
		end)
	end)

	describe("the start", function()
		it("is START_BUILDERS builders of the labs: no lot that fights, and no scout, before them", function()
			local function builderAt(unitID)
				SgoTeam.place(world, unitID, "armck", 1).beingBuilt = true
				SgoTeam.created(world, unitID)
			end
			builderAt(31)
			builderAt(32)
			turnAt(0)
			for _, name in ipairs({ "batch:light", "batch:medium", "batch:scout" }) do
				assert.are.equal(0, intent(name).score)
			end
			assert.is_true(intent("batch:builder").score > 0)
			builderAt(33)
			turnAt(1)
			assert.is_true(intent("batch:light").score > 0)
			assert.is_true(intent("batch:scout").score > 0)
		end)
	end)

	describe("the share of the army", function()
		-- a unit of the team started and finished at the frame
		local nextID = 1000
		local function finished(name, frame)
			nextID = nextID + 1
			world.frame = frame
			SgoTeam.place(world, nextID, name, 1).beingBuilt = true
			SgoTeam.created(world, nextID)
			SgoTeam.finished(world, nextID)
		end

		local function share(frame)
			turnAt(frame)
			return tactictm.VALUES.armyShare
		end

		it("is ARMY_SHARE with nothing finished", function()
			assert.are.equal(0.5, share(0))
		end)

		it("is the metal of the units that fight over the metal of all, in the last ARMY_MINUTES", function()
			finished("armck", 10) -- 110
			finished("armpw", 20) -- 54
			finished("armpw", 30)
			assert.are.equal(108 / 218, share(40))
			assert.are.equal(1, share(10 + 3 * MINUTE)) -- the builder is out of the window
			assert.are.equal(0.5, share(30 + 3 * MINUTE)) -- and all
		end)

		it("over its target makes the labs want builders, under it units that fight", function()
			for _ = 1, 5 do
				finished("armck", 10)
			end
			turnAt(20)
			assert.is_true(intent("batch:light").score > intent("batch:builder").score)
			for _ = 1, 20 do
				finished("armpw", 30)
			end
			turnAt(40)
			assert.is_true(intent("batch:builder").score > intent("batch:light").score)
		end)
	end)

	describe("a pick", function()
		local GROUP = { who = "army:bot" }
		local executor ---@type table
		local force, ratio ---@type number, number

		before_each(function()
			force, ratio = 1000, 0
			world.ai.attacktm = {
				Force = function()
					return force
				end,
				BestRatio = function()
					return ratio
				end,
			}
			executor = { refused = {}, asked = {} }
			function executor.Accept(this, RECORD, who)
				assert.are.equal(GROUP, who)
				this.asked[#this.asked + 1] = RECORD.name
				return not this.refused[RECORD.name]
			end
		end)

		local function pick()
			local RECORD = tactictm:Pick(GROUP, "army", executor, GROUP)
			return RECORD and RECORD.name
		end

		it("is the best intent of the family that the executor does", function()
			assert.are.equal("army:attack", pick())
			executor.refused["army:attack"] = true
			assert.are.equal("army:hold", pick())
			assert.are.same({ "army:attack", "army:attack", "army:hold" }, executor.asked)
		end)

		it("is none when the executor does none, or all are vetoed", function()
			executor.refused["army:attack"], executor.refused["army:hold"] = true, true
			assert.is_nil(pick())
			assert.is_nil(tactictm.CHOSEN[GROUP])
		end)

		it("keeps its intent while another beats it by no more than COMMIT", function()
			assert.are.equal("army:attack", pick())
			force = 560 -- attack 0.38, hold 0.42: 10% more
			assert.is_true(tactictm:Keeps(GROUP, "army", GROUP))
			assert.are.equal("army:attack", pick())
			force = 500 -- attack 0.23, hold 0.45: 95% more
			assert.is_false(tactictm:Keeps(GROUP, "army", GROUP))
			assert.are.equal("army:hold", pick())
		end)

		it("is new after the intent is let go: the best one", function()
			assert.are.equal("army:attack", pick())
			force = 560
			tactictm:Release(GROUP)
			assert.are.equal("army:hold", pick())
		end)

		it("leaves an intent that is vetoed", function()
			assert.are.equal("army:attack", pick())
			ratio = 1 -- no blob it beats
			assert.is_false(tactictm:Keeps(GROUP, "army", GROUP))
			assert.are.equal("army:hold", pick())
		end)

		it("is kept against an intent that the executor failed at its pick", function()
			force = 500
			world.points = { { POS = { x = 500, z = 600 }, threat = 300, territory = "ours" } }
			world.ai.controlam = {
				Points = function()
					return world.points
				end,
			}
			executor.refused["army:defend"] = true
			world.frame = 1
			assert.are.equal("army:hold", pick())
			assert.is_true(tactictm:Keeps(GROUP, "army", GROUP))
			executor.refused["army:defend"] = nil
			assert.are.equal("army:defend", pick())
		end)
	end)

	describe("the cells not seen", function()
		it("are a part of the map, at the end of every round of the cells", function()
			local old = {}
			world.ai.scoutedam.Age = function(_, i)
				return old[i] and 6000 or 0
			end
			for i = 1, 6 do
				old[i] = true
			end
			turnAt(0) -- the 12 cells in a turn
			assert.are.equal(0.5, tactictm.VALUES.unscouted)
		end)
	end)

	describe("the line", function()
		it("has the first three options, their scores and the considerations of the first", function()
			turnAt(0)
			local INTENTS = tactictm:Intents()
			tactictm:writeLine({ who = "lab:600" }, INTENTS[3], INTENTS, nil)
			assert.matches(
				"^%[SGO tactic%] team=1 frame=0 who=lab:600 chose=batch:builder top=mex:0.80,army:hold:0.50,"
					.. "batch:builder:0.26 why=spots:3.00>1.00,energyLevel:1.00>1.00,metalLevel:0.20>1.00$",
				world.echoes[#world.echoes]
			)
		end)
	end)
end)
