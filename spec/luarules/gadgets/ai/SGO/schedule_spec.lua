---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local SCHEDULE = "luarules/gadgets/ai/SGO/schedule.lua"

describe("SGO Schedule", function()
	local env ---@type table

	before_each(function()
		env = SpecEnv.new({ Spring = { Echo = function() end } })
		env.VFS.Include(SCHEDULE)
	end)

	describe("the steps of a module that splits its work", function()
		-- the steps owed at each frame of FRAMES, to one clock
		local function stepsAt(FRAMES, every)
			local object, STEPS = {}, {}
			for n, frame in ipairs(FRAMES) do
				STEPS[n] = env.Schedule.Steps(object, "clock", frame, every)
			end
			return STEPS, object.clock
		end

		it("go one every 57 frames, the turn of the 8v8 before the calendar: one a turn at that pace", function()
			assert.equal(57, env.Schedule.STEP)
			assert.same({ { 1, 1, 1, 1 }, 171 + 100 }, { stepsAt({ 100, 157, 214, 271 }) })
		end)

		it("are owed from the frames gone by, the rest kept: none in a turn too early, more in a late one", function()
			-- every 15 frames: a step at the fourth turn, 60 frames, and 3 left; at the eighth
			assert.same({ 1, 0, 0, 0, 1, 0, 0, 0, 1 }, (stepsAt({ 0, 15, 30, 45, 60, 75, 90, 105, 120 })))
			-- every 150 frames: 2 and 36 left, 3 and 15 left, 2 and 51 left...
			assert.same({ 1, 2, 3, 2, 3 }, (stepsAt({ 0, 150, 300, 450, 600 })))
			assert.same({ 1, 0, 2 }, (stepsAt({ 0, 0, 30 }, 15))) -- another pace, and a turn twice in a frame
		end)

		it("start with one at the first turn, and at most 20 after a long stop, from the frame on", function()
			local STEPS, clock = stepsAt({ 5000, 5000 + 57 * 30, 5000 + 57 * 31 })
			assert.same({ { 1, 20, 1 }, 5000 + 57 * 31 }, { STEPS, clock })
		end)
	end)
end)
