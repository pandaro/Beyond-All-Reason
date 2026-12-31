---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- forecast_incoming.lua (order 146, 6, pandaro): the lines incoming of the enemy groups that come to our line, the black box
-- alone
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO ForecastTM:IncomingTurn", function()
	local M, world, tactictm, BLOB ---@type table, table, table, table
	local frame ---@type integer
	local owner ---@type table? the group on every cell (BlobAt)

	local function turn(x, z, vx, vz) -- a second after the last one, the group there with that velocity
		BLOB.POS.x, BLOB.POS.z = x or BLOB.POS.x, z or BLOB.POS.z
		BLOB.VELOCITY.x, BLOB.VELOCITY.z = vx or BLOB.VELOCITY.x, vz or BLOB.VELOCITY.z
		frame = frame + 30
		world.ai.forecasttm:IncomingTurn(frame)
	end

	local function texts()
		local OUT = {}
		for n, line in ipairs(M.lines(" incoming ")) do
			OUT[n] = line:match(" incoming (.*)$")
		end
		return OUT
	end

	-- the line from north to south at x = 300, the enemy to the east; our section all of it; the army at 300, 400
	before_each(function()
		M = SgoTeam.military()
		world, tactictm = M.world, M.world.ai.tactictm
		tactictm.wayX, tactictm.wayZ, tactictm.cutWayX, tactictm.cutWayZ = 1, 0, 1, 0
		tactictm.LINE_X, tactictm.LINE_Z, tactictm.lineCount = { 300, 300 }, { 0, 768 }, 2
		tactictm.cutLow, tactictm.cutHigh = 0, 768
		tactictm.FRONT_X, tactictm.FRONT_Z, tactictm.frontCount = { 300 }, { 384 }, 1
		tactictm.holdAt = function()
			return 0.8
		end
		local UNIT = world.ai.armygm.UNITS.armpw
		local function member(x)
			return {
				UNIT = UNIT,
				Position = function()
					return x, 400
				end,
			}
		end
		world.ai.militarytm.LINES[0] = { count = 2, MEMBERS = { member(300), member(300 - 100 * UNIT.speed) } }
		world.ai.controlam.LocalRatio = function(_, _, _, _, force, _, whole)
			assert.is_true(whole)
			return force / 400, force, 400
		end
		world.ai.enemyam.BlobAt = function()
			return owner
		end
		world.env.DebugGM.BLACKBOX = true
		BLOB = M.newBlob(7, 1000, 400, 400)
		world.blobs.G[1], frame, owner, world.echoes = BLOB, 0, nil, {}
	end)

	it("a group on its way: when it gets there and whether we hold, then where and when it did", function()
		turn(1000, 400, -50, 0)
		assert.same({}, texts()) -- seen once: it may turn
		turn(950)
		local metal = world.ai.armygm.UNITS.armpw.metalCost
		local start = "event=start group=7 metal=400 threat=400 units=1 fromcell=%d cell=%d x=300 z=400 secs=13.0 meansecs=13.0 ahead=650"
			.. " speed=50 pace=50 state=line ours=%d intime=%d theirs=400 ratio=%.2f holdratio=0.80 holds=no edgesecs=7.9"
		local function cell(x)
			return world.grid:RawPosToIndex(x, 400)
		end
		assert.same({ start:format(cell(950), cell(300), 2 * metal, metal, 2 * metal / 400) }, texts())
		for x = 900, 600, -50 do
			turn(x)
		end
		assert.equal(1, #texts())
		BLOB.metal = 300
		turn(550) -- a cell from ours
		local over = "event=end group=7 metal=300 cell=%d x=550 z=400 secs=8.0 end=arrive tocell=%d tosecs=13.0"
			.. " age15=-1.0 told15=-1.0 mean15=-1.0 age30=-1.0 told30=-1.0 mean30=-1.0 toedge=7.9 edge15=-1.0 edge30=-1.0"
		assert.equal(over:format(cell(550), cell(300)), texts()[2])
		-- order 149 bis: believed once it has come for 5 seconds and its edge needs 3.9
		local COMES = M.lines(" comes ")
		assert.equal(1, #COMES)
		local comes = " comes group=7 end=arrive metal=300 secs=8.0 sure=yes surefor=4.0 sureedge=3.9 suremetal=400"
		assert.truthy(COMES[1]:find(comes, 1, true), COMES[1])
		turn(700, nil, -50)
		turn(650)
		assert.equal(2, #texts()) -- not as far as at the start: still the same trip
		turn(980)
		turn(950)
		assert.equal(3, #texts())
	end)

	-- order 148 (pandaro): a group is one unit, halfway from its mean speed to that of its fastest
	it(
		"at the speed halfway to the fastest seen in it, and at the end what it foretold 15 and 30 seconds before",
		function()
			world.ai.enemyam.Speed = function()
				return 30
			end
			turn(1000, 400, -10, 0)
			turn(990) -- frame 60; at 20 elmos a second, not 10
			assert.truthy(texts()[1]:find(" secs=34.5 meansecs=69.0 ahead=690 speed=10 pace=20 ", 1, true), texts()[1])
			frame = 10 * 30
			turn(800) -- 11 s: 25 from the line, 50
			turn(790, nil, 0, 10) -- 12 s: it goes along the line
			frame = 26 * 30
			turn(550, nil, -10, 0) -- 27 s: there
			local over = texts()[2]
			assert.truthy(over:find(" secs=25.0 end=arrive .* tosecs=34.5 "), over)
			assert.truthy(over:find(" age15=15.0 told15=-1.0 mean15=-1.0 age30=-1.0 ", 1, true), over)
			world.ai.forecasttm.TRIPS, world.echoes, frame = {}, {}, 0
			turn(1000)
			turn(990) -- 2 s
			frame = 16 * 30
			turn(800) -- 17 s
			frame = 32 * 30
			turn(550) -- 33 s
			assert.truthy(
				texts()[2]:find(" age15=16.0 told15=25.0 mean15=50.0 age30=31.0 told30=34.5 mean30=69.0 "),
				texts()[2]
			)
		end
	)

	-- order 149, 3 (pandaro)
	it("the seconds of its edge: its radius and a cell less, 0 at least, at the speed halfway", function()
		local cell = world.grid.gridSize
		world.ai.enemyam.Speed = function()
			return 30
		end
		BLOB.radius = 100
		turn(1000, 400, -10, 0)
		turn(990) -- 690 from the line, at 20 a second
		local edge = string.format("%.1f", (690 - 100 - cell) / 20)
		assert.truthy(texts()[1]:find(" secs=34.5 .* edgesecs=" .. edge .. "$"), texts()[1])
		frame = 16 * 30
		turn(400, nil, -10) -- 100 from the line, and its edge is on it; not on a cell of ours yet
		assert.truthy(
			texts()[2]:find(" end=arrive .* toedge=" .. edge .. " edge15=" .. edge .. " edge30=%-1.0$"),
			texts()[2]
		)
		world.ai.forecasttm.TRIPS, world.echoes, frame, tactictm.FRONT_Z[1] = {}, {}, 0, 5000 -- our cell far
		turn(1000)
		turn(990)
		BLOB.radius = 2000
		turn(900)
		assert.equal(0, world.ai.forecasttm.TRIPS[7].TOLD[2].edge)
	end)

	it("holds with the ratio at holdRatio or over it", function()
		world.ai.controlam.LocalRatio = function()
			return math.huge, 500, 0
		end
		turn(1000, 400, -50, 0)
		turn(950)
		assert.truthy(texts()[1]:find(" ours=500 .* theirs=0 ratio=99.00 holdratio=0.80 holds=yes edgesecs="))
	end)

	it("turns back, joins another group, is gone, or there is no line of ours any more", function()
		local function ends(how, act)
			world.blobs.G[1], tactictm.frontCount, world.ai.forecasttm.TRIPS, world.echoes = BLOB, 1, {}, {}
			turn(1000, 400, -50, 0)
			turn(800)
			act()
			assert.equal(2, #texts())
			assert.equal(how, texts()[2]:match(" end=(%a+)"))
		end
		ends("back", function()
			turn(850, nil, 50)
			assert.equal(1, #texts())
			turn(1060)
		end)
		ends("gone", function()
			world.blobs.G[1] = nil
			turn()
		end)
		ends("joined", function()
			world.blobs.G[1], owner = nil, BLOB
			turn()
		end)
		ends("noline", function()
			tactictm.frontCount = 0
			turn()
		end)
	end)

	-- order 147 (pandaro): 717 trips of 980 ended at the turn after, the group was on the line already
	it("not one that is on our line already, at another point of it: its trip starts once it has left it", function()
		tactictm.FRONT_X[2], tactictm.FRONT_Z[2], tactictm.frontCount = 700, 700, 2
		turn(750, 600, -50, 0)
		turn(700)
		turn(650)
		assert.same({}, texts())
		turn(1020, 100)
		turn(1000)
		assert.equal(1, #texts())
	end)

	it(
		"not one that stands, goes along the line, out of our section or away, nor with nothing for the ground",
		function()
			local function none(vx, vz)
				world.ai.forecasttm.TRIPS = {}
				turn(1000, 400, vx, vz)
				turn(990)
				assert.same({}, texts())
			end
			none(0, 0)
			none(0, 50)
			none(50, 0)
			none(-50, 50) -- south of the line
			BLOB.KNOWN.THREAT.G = 0
			none(-50, 0)
			BLOB.KNOWN.THREAT.G, tactictm.cutHigh = 400, 300
			none(-50, 0)
		end
	)

	it("with the black box off nothing is looked at; with it on the line is not made again", function()
		tactictm.lineCheck = function()
			error("the line is made again")
		end
		turn(1000, 400, -50, 0)
		turn(950)
		assert.equal(1, #texts())
		world.env.DebugGM.BLACKBOX, world.ai.forecasttm.TRIPS = false, {}
		world.ai.enemyam.Blobs = function()
			error("asked")
		end
		turn(900)
		assert.is_nil(next(world.ai.forecasttm.TRIPS))
		assert.equal(1, #texts())
	end)
end)
