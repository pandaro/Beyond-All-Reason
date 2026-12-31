---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- air_hunt.lua (order 147): the fighters that intercept, with AirSwitch.ON. A map of 4 x 3 cells; the enemy toward +z,
-- our side of the line z under 512; the base of an ally at 128, 128; the rally point far from the fighters
local SpecEnv = VFS.Include("spec/support/spec_env.lua")
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local HUNT = 15
local TURN = 90 -- AIR_LOOK_FRAMES

describe("SGO air_hunt", function()
	local M ---@type table the military world of SgoTeam
	local world, airtm, enemyam, tactictm ---@type table, table, table, table

	-- a group in the air: one blob, a plane of each name (false: a dot of the radar) at x, z
	local function group(id, x, z, NAMES)
		local BLOB = M.newBlob(id, x, z, 100)
		world.blobs.A[#world.blobs.A + 1] = BLOB
		for n, name in ipairs(NAMES) do
			local unitID = id * 10 + n
			SgoTeam.place(world, unitID, name or "armfig", 1, x, z, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = unitID, set = name and "los" or "radar", layer = "A", x = x, z = z }
			ENEMY.UNIT = name and world.DEFS[world.ids[name]] or nil
			ENEMY.INDEX = world.grid:RawPosToIndex(x, z)
			world.enemies[#world.enemies + 1] = ENEMY
			world.enemyUnits[unitID] = ENEMY
		end
		return BLOB
	end

	local function moveTo(unitID, x, z)
		world.units[unitID].x, world.units[unitID].z = x, z
	end

	local function hunt()
		world.frame = world.frame + HUNT
		airtm:Hunt()
	end

	local function ordersOf(unitID)
		local found = {}
		for _, order in ipairs(world.orders) do
			if order.unit == unitID then
				found[#found + 1] = order
			end
		end
		return found
	end

	-- the last order of the unit: its command and its numbers
	local function orderOf(unitID)
		local ORDERS = ordersOf(unitID)
		local order = ORDERS[#ORDERS]
		local PARAMS = order.params[1]
		if order.commands[1] == CMD.ATTACK then
			return CMD.ATTACK, PARAMS[1]
		end
		return order.commands[1], PARAMS[1], PARAMS[3]
	end

	before_each(function()
		M = SgoTeam.military()
		world, airtm = M.world, M.airtm
		world.env.AirSwitch.ON = true
		world.env.DebugGM.BLACKBOX = true
		enemyam, tactictm = world.ai.enemyam, world.ai.tactictm
		enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 128, z = 700 }
		tactictm.wayX, tactictm.wayZ = 0, 1
		tactictm.Ahead = function(_, _, z)
			return z - 512
		end
		world.ai.alliesam.ClosestBase = function(_, x, z)
			return 128, 128, (x - 128) ^ 2 + (z - 128) ^ 2
		end
	end)

	describe("the prey", function()
		local function prey()
			M.turn(TURN)
			return airtm.PREY.count > 0 and airtm.PREY.id or nil
		end

		before_each(function()
			M.unit("armfig", 900, 100)
		end)

		it("is the group with the most damage on the ground over its distance from the closest base", function()
			group(1, 384, 128, { "armfig", "armfig", "armfig" }) -- fighters: 0, but the closest
			assert.equal(1, prey())
			group(2, 896, 128, { "armthund" }) -- 300 / 768
			assert.equal(2, prey())
			group(3, 640, 128, { "armthund" }) -- 300 / 512
			assert.equal(3, prey())
			group(4, 896, 384, { "armthund", "armthund" }) -- 600 / 809
			assert.equal(4, prey())
		end)

		it("of two worth the same, dots, is the closest to a base", function()
			group(1, 896, 128, { false })
			group(2, 640, 128, { false })
			assert.equal(2, prey())
		end)

		-- order 148, 7 (pandaro)
		it("counts what a plane does in a pass, on the water too; in the air only if none does any below", function()
			group(1, 640, 128, { false })
			group(2, 896, 128, { "armfig" })
			assert.equal(2, prey()) -- none does any below: the most in the air, before the closest
			world.DEFS[world.ids.armfig].airHarm = 100000
			group(3, 896, 384, { "armthund" })
			assert.equal(3, prey())
			local BOMBER = world.DEFS[world.ids.armthund]
			local harm = BOMBER.harm
			BOMBER.harm = 0
			assert.equal(2, prey())
			BOMBER.harm = 1 -- of a pass, or on the water: no dps on the ground
			assert.equal(3, prey())
			BOMBER.harm, world.DEFS[world.ids.armfig].airHarm = harm, nil
		end)

		it("is only of who passed the line; none beyond it, none without a line", function()
			group(1, 384, 640, { "armthund" })
			assert.is_nil(prey())
			local BLOB = group(2, 384, 384, { "armthund", "armthund" })
			world.enemies[3].z = 600 -- one of the group is still beyond
			assert.equal(2, prey())
			assert.same({ 1, 21 }, { airtm.PREY.count, airtm.PREY.IDS[1] })
			assert.equal(2, BLOB.id)
			tactictm.Ahead = function() end
			assert.is_nil(prey())
		end)

		it("is not looked for without planes of ours", function()
			airtm.PLANES = {}
			group(1, 384, 128, { "armthund" })
			assert.is_nil(prey())
		end)
	end)

	describe("the hunt", function()
		local fighter ---@type table

		before_each(function()
			fighter = M.unit("armfig", 960, 40)
		end)

		it("goes to where it meets it, ATTACK in the range, then back to the rally point", function()
			group(1, 128, 384, { "armthund" })
			M.turn(TURN)
			hunt()
			assert.same({ CMD.MOVE, 128, 384 }, { orderOf(fighter.id) })
			local count = #ordersOf(fighter.id)
			hunt()
			assert.equal(count, #ordersOf(fighter.id)) -- the same place: not given again
			moveTo(fighter.id, 128 + 600, 384)
			hunt()
			assert.same({ CMD.ATTACK, 11 }, { orderOf(fighter.id) })
			count = #ordersOf(fighter.id)
			hunt()
			assert.equal(count, #ordersOf(fighter.id))
			moveTo(11, 128, 600) -- back over the line: not followed
			hunt()
			assert.same({ CMD.MOVE, airtm.rallyX, airtm.rallyZ }, { orderOf(fighter.id) })
			assert.equal("rally", fighter.airAt)
		end)

		it("is never sent ahead of the line", function()
			group(1, 128, 500, { "armthund" })
			enemyam.MeetPoint = function()
				return 200, 700, 3
			end
			M.turn(TURN)
			hunt()
			assert.same({ CMD.MOVE, 200, 512 }, { orderOf(fighter.id) })
		end)

		it("does not patrol the line nor strike: with nobody to intercept it waits", function()
			world.airThreat, world.airThreatWhy = 50, "plane"
			M.turn(TURN)
			hunt()
			assert.equal("rally", fighter.airAt)
			assert.same({ CMD.MOVE, airtm.rallyX, airtm.rallyZ }, { orderOf(fighter.id) })
		end)

		it("the black box: where and when it meets the prey, then where and when it did", function()
			group(1, 128, 384, { "armthund" })
			enemyam.MeetPoint = function()
				return 200, 384, 2.5
			end
			M.turn(TURN)
			assert.equal(
				1,
				#M.lines(
					" airhunt event=start key=1 blob=1 planes=1 metal=145 harm=300 airharm=0 distance=256 bx=128 bz=384 "
						.. "fighters=1 x=200 z=384 cell=%d+ secs=2%.5$"
				)
			)
			moveTo(fighter.id, 500, 384)
			hunt()
			enemyam.Alive = function()
				return false
			end
			world.enemyUnits[11] = nil
			hunt()
			assert.equal(
				1,
				#M.lines(
					" airhunt event=end key=1 end=dead dead=1 lasted=1%.0 x=200 z=384 cell=%d+ secs=2%.5 "
						.. "metx=128 metz=384 metcell=%d+ metsecs=0%.5 off=72$"
				)
			)
		end)
	end)

	describe("how many", function()
		local known ---@type number

		before_each(function()
			known = 0
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM, 7 }
			enemyam.KnownMetal = function()
				return known
			end
			for _ = 1, 3 do
				M.unit("armfig") -- 219 metal
			end
		end)

		it("fighters as long as nothing is known of the enemy, whatever its antiair", function()
			airtm.AirGo = function()
				return 0
			end
			world.certainty = 0
			assert.equal("fighter", airtm:AirWant())
		end)

		it("SAFE_ENTER times the ones seen and remembered, over the part of the enemy known", function()
			group(1, 384, 640, { "armfig" })
			enemyam.MEMORY[99] = { id = 99, UNIT = world.DEFS[world.ids.armfig], metal = 73 }
			enemyam.MEMORY[98] = { id = 98, UNIT = world.DEFS[world.ids.armpw], metal = 54 }
			world.certainty = 1
			assert.is_nil(airtm:AirWant()) -- 1.2 * 146 = 175
			world.certainty = 0.5
			assert.equal("fighter", airtm:AirWant()) -- 350
			assert.equal(
				"ours=219 mine=219 seen=73 remembered=73 certainty=0.50 guess=292 wanted=350",
				airtm:fightersText()
			)
		end)

		it("without one of theirs known, fewer the more of the enemy is known", function()
			known = 1000
			local WANTED = {}
			for n, certainty in ipairs({ 0.2, 0.5, 0.8, 1 }) do
				world.certainty = certainty
				WANTED[n] = math.floor(select(5, airtm:fightersWanted()) + 0.5)
			end
			assert.same({ 4800, 1200, 300, 0 }, WANTED)
			assert.is_nil(airtm:AirWant())
			world.airThreat = 50 -- an airport seen
			assert.equal("fighter", airtm:AirWant())
		end)

		it("counts the ones of every ally", function()
			group(1, 384, 640, { "armfig", "armfig", "armfig" }) -- 263
			assert.equal("fighter", airtm:AirWant())
			SgoTeam.place(world, 500, "armfig", 1, 100, 100, 7)
			assert.is_nil(airtm:AirWant())
		end)
	end)

	it("the hunt has a turn of its own, the last of the calendar, only with the switch on", function()
		local function calendar(on)
			local env = SpecEnv.new({
				ShardAI = {},
				class = function()
					return {}
				end,
				AirSwitch = { ON = on },
			})
			env.shard_include = function() end
			env.VFS.Include("luarules/gadgets/ai/SGO/ai.lua")
			return env.SGO.SCHEDULE
		end
		local OFF, ON = calendar(false), calendar(true)
		assert.equal(#OFF + 1, #ON)
		assert.same({ "AirTM", "Hunt", HUNT }, ON[#ON])
		assert.same({ "ScoutTM", "Update", 57 }, OFF[#OFF])
	end)

	it("off: no prey looked for, nothing counted, no line of the black box", function()
		world.env.AirSwitch.ON = false
		airtm.turnHunt = function()
			error("the hunt with the switch off")
		end
		airtm.fightersWanted = airtm.turnHunt
		M.unit("armfig")
		group(1, 384, 384, { "armthund" })
		M.turn(TURN)
		M.turn(1800)
		assert.equal("fighter", airtm:AirWant())
		assert.same({}, M.lines(" airhunt "))
		assert.same({}, M.lines(" fighters ours="))
		assert.equal("hidden", airtm.airMode)
	end)
end)
