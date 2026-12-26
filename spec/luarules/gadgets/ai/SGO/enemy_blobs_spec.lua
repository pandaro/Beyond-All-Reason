---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, ALLY = SgoAlly.ENEMY_TEAM, SgoAlly.ALLY
local ROUND = 6
local SIDE_X = 20 -- 20 x 3 cells

describe("SGO EnemyAM, the blobs", function()
	local enemyam ---@type table
	local world ---@type table

	before_each(function()
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM", SIDE_X)
	end)

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z or 1)
	end

	local function seen(unitID, name, X, Z) -- in los, there or moved there
		world:place(unitID, name, ENEMY, cell(X, Z))
		enemyam:UnitEnteredLos(unitID, ENEMY, ALLY, world.ids[name])
	end

	local function onRadar(unitID, name, X, Z, y)
		world:place(unitID, name, ENEMY, cell(X, Z), y)
		enemyam:UnitEnteredRadar(unitID, ENEMY)
	end

	local function dead(unitID)
		enemyam:UnitDead(world:engineUnit(unitID))
	end

	local function round() -- EnemyAM counts, then every step of a round, each with the ground, in this frame
		enemyam:Update()
		for _ = 1, ROUND do
			enemyam:lookBlobs()
			enemyam:blobsStep()
		end
	end

	-- the X, Z of the cells of every blob of a kind, after a round
	local function cells(kind)
		round()
		local list = {}
		for n, BLOB in ipairs(enemyam:Blobs(kind)) do
			list[n] = {}
			for k, i in ipairs(BLOB.CELLS) do
				list[n][k] = { world.grid:IndexToGrid(i) }
			end
			table.sort(list[n], function(a, b)
				return a[1] * 100 + a[2] < b[1] * 100 + b[2]
			end)
		end
		return list
	end

	local function blobAt(kind, X, Z)
		return enemyam:BlobAt(kind, cell(X, Z))
	end

	local function idAt(kind, X, Z)
		local BLOB = blobAt(kind, X, Z)
		if BLOB then
			assert.equal(BLOB, enemyam:BlobByID(BLOB.id))
		end
		return BLOB and BLOB.id
	end

	-- a tank in every cell X of the row 1, from unitID on
	local function tanks(unitID, ...)
		for n, X in ipairs({ ... }) do
			seen(unitID + n - 1, "tank", X)
		end
	end

	it("has no blobs without enemies", function()
		round()
		for _, kind in ipairs({ "G", "A", "S", "STATIC" }) do
			assert.same({}, enemyam:Blobs(kind))
		end
		assert.is_nil(enemyam:BlobByID(1))
		assert.is_nil(blobAt("G", 1))
	end)

	describe("mobile", function()
		it("joins the cells across a hole of one cell, not of two", function()
			tanks(10, 1, 3, 6, 8)

			assert.same({ { { 1, 1 }, { 3, 1 } }, { { 6, 1 }, { 8, 1 } } }, cells("G"))
		end)

		it("joins across a hole in diagonal too", function()
			seen(10, "tank", 1, 1)
			seen(11, "tank", 3, 3)
			seen(12, "tank", 5, 2)

			assert.same({ { { 1, 1 }, { 3, 3 }, { 5, 2 } } }, cells("G"))
		end)

		it("has the blobs of each layer apart, the dots of the radar by their height", function()
			seen(10, "tank", 1)
			seen(11, "plane", 1)
			seen(12, "sub", 2)
			onRadar(13, "tank", 3)
			onRadar(14, "plane", 2, 1, 100)
			onRadar(15, "sub", 5, 1, -40)

			assert.same({ { { 1, 1 }, { 3, 1 } } }, cells("G"))
			assert.same({ { { 1, 1 }, { 2, 1 } } }, cells("A"))
			assert.same({ { { 2, 1 } }, { { 5, 1 } } }, cells("S"))
			assert.same({}, cells("STATIC"))
			assert.equal("A", enemyam:Blobs("A")[1].kind)
		end)

		it("takes every enemy, whatever it costs: armed, unarmed, unknown, and free", function()
			world.DEFS[world.ids.hover].metalCost = 0
			seen(10, "con", 1)
			seen(11, "hover", 4)
			onRadar(12, "tank", 7)

			assert.same({ { { 7, 1 } }, { { 1, 1 } }, { { 4, 1 } } }, { cells("G")[1], cells("G")[2], cells("G")[3] })
			local FREE = blobAt("G", 4)
			assert.same({ 0, 1, 1 }, { FREE.metal, FREE.reliability, FREE.KNOWN.count })
			assert.same({ x = 896, z = 128 }, FREE.POS)
		end)

		it("knows the speed of a blob: its fastest unit in sight, 0 with none", function()
			local DEFS, ids = world.DEFS, world.ids
			DEFS[ids.tank].speed, DEFS[ids.con].speed = 50, 70
			DEFS[ids.hover].speed, DEFS[ids.hat].speed = 90, 200
			seen(10, "tank", 1)
			seen(11, "con", 2)
			seen(12, "hat", 2) -- it does not move
			onRadar(13, "tank", 8)
			seen(14, "hover", 14) -- another blob
			round()
			assert.equal(blobAt("G", 1), blobAt("G", 2))
			assert.same({ 70, 0, 90 }, {
				enemyam:Speed(blobAt("G", 1)),
				enemyam:Speed(blobAt("G", 8)), -- a dot
				enemyam:Speed(blobAt("G", 14)),
			})
		end)

		it("leaves out an object, and what is not counted yet or out of the map", function()
			seen(10, "hat", 1)
			seen(11, "tank", 2)
			world.units[11].x = -50
			enemyam:Update()
			seen(12, "tank", 3)
			for _ = 1, ROUND do
				enemyam:lookBlobs()
				enemyam:blobsStep()
			end

			assert.same({}, enemyam:Blobs("G"))

			round()
			assert.equal(1, #enemyam:Blobs("G"))
			world.units[12].x = -50
			round()
			assert.same({}, enemyam:Blobs("G"))
		end)

		it("has the known part by what it is, and the guessed one apart", function()
			world.frame = 1800
			seen(10, "tank", 1)
			seen(11, "con", 1)
			seen(12, "commander", 2)
			onRadar(13, "tank", 3) -- a dot is worth the armed known, not the commander: 100
			onRadar(14, "tank", 3)
			round()
			local BLOB = enemyam:Blobs("G")[1]

			assert.same({ 3, 2800, 60 }, { BLOB.KNOWN.count, BLOB.KNOWN.armed, BLOB.KNOWN.unarmed })
			assert.same({ 2800, 0, 2700, 2800 }, SgoAlly.gasw(BLOB.KNOWN.THREAT))
			assert.same({ 2, 200 }, { BLOB.GUESS.count, BLOB.GUESS.metal })
			assert.same({ 200, 0, 0, 0 }, SgoAlly.gasw(BLOB.GUESS.THREAT)) -- two dots on the ground hit the ground
			assert.equal(3060, BLOB.metal)
			assert.equal(2860 / 3060, BLOB.reliability)
			assert.equal(3000, world.env.EnemyAM.ArmedMetal(BLOB)) -- all but the builder (order 95)
		end)

		it("has the metal of its dots of the radar in the layers they may hit (Toolbox.DotHits)", function()
			onRadar(13, "plane", 2, 1, 100)
			onRadar(15, "sub", 5, 1, -40)
			round()
			assert.same({ 0, 120, 0, 0 }, SgoAlly.gasw(blobAt("A", 2).GUESS.THREAT))
			assert.same({ 0, 0, 120, 120 }, SgoAlly.gasw(blobAt("S", 5).GUESS.THREAT)) -- under the water
			world.ground = -20 -- on the water
			onRadar(16, "tank", 3, 1, 0)
			round()
			assert.same({ 0, 0, 0, 120 }, SgoAlly.gasw(blobAt("G", 3).GUESS.THREAT))
		end)

		it("counts a ghost as known", function()
			seen(10, "tank", 1)
			enemyam:UnitEnteredRadar(10, ENEMY)
			enemyam:UnitLeftLos(10)
			round()

			local BLOB = enemyam:Blobs("G")[1]
			assert.same({ 100, 0, 1 }, { BLOB.KNOWN.armed, BLOB.GUESS.count, BLOB.reliability })
		end)

		it("counts as known an enemy that hit us out of the los and the radar, where it hit from", function()
			world:place(10, "tank", ENEMY, cell(1))
			enemyam:UnknownHit(10, ENEMY, world.ids.tank, 1, 0, 0)
			world:place(10, "tank", ENEMY, cell(3)) -- it went away, not seen
			round()

			local BLOB = enemyam:Blobs("G")[1]
			assert.same({ 100, 0, 1 }, { BLOB.KNOWN.armed, BLOB.GUESS.count, BLOB.reliability })
			assert.same({ { 1, 1 } }, cells("G")[1])
		end)

		it("tells the blob of who hit a building or a builder of ours, for HIT_FRAMES (order 95)", function()
			seen(10, "tank", 1)
			seen(11, "tank", 9)
			round()
			assert.is_false(enemyam:HitsOurs(blobAt("G", 1)))
			enemyam:Struck(10, true)
			enemyam:Struck(99, true) -- not known
			round()
			assert.is_true(enemyam:HitsOurs(blobAt("G", 1)))
			assert.is_false(enemyam:HitsOurs(blobAt("G", 9)))
			world.frame = world.frame + 299
			assert.is_true(enemyam:HitsOurs(blobAt("G", 1)))
			world.frame = world.frame + 1
			assert.is_false(enemyam:HitsOurs(blobAt("G", 1)))
			round()
			assert.is_false(enemyam:HitsOurs(blobAt("G", 1)))
			enemyam:Struck(10, false) -- too late: a hit on the army alone starts nothing
			round()
			assert.is_false(enemyam:HitsOurs(blobAt("G", 1)))
			enemyam:Struck(10, true)
			world.frame = world.frame + 200
			enemyam:Struck(10, false) -- it turns on the army: still one
			world.frame = world.frame + 200
			round()
			assert.is_true(enemyam:HitsOurs(blobAt("G", 1)))
			seen(10, "tank", 4) -- it goes away, and fires at who follows
			enemyam:Struck(10, false)
			world.frame = world.frame + 100
			round()
			assert.is_false(enemyam:HitsOurs(blobAt("G", 4)))
		end)

		it("tells it of one lost out of sight too, and seen again, for HIT_FRAMES (order 95)", function()
			seen(10, "tank", 1)
			round()
			enemyam:Struck(10, true)
			world.frame = world.frame + 30
			enemyam:UnitLeftLos(10) -- the building that saw it is gone
			round()
			assert.is_true(enemyam:HitsOurs(blobAt("G", 1)))
			world.frame = world.frame + 170
			seen(10, "tank", 1)
			round()
			assert.is_true(enemyam:HitsOurs(blobAt("G", 1)))
			enemyam:Struck(10, false) -- it turns on the army: still one
			world.frame = world.frame + 200
			round()
			assert.is_true(enemyam:HitsOurs(blobAt("G", 1)))
			enemyam:UnitLeftLos(10)
			world.frame = world.frame + 100
			round()
			assert.is_false(enemyam:HitsOurs(blobAt("G", 1)))
		end)

		it("has two units of the memory in cells next to each other, guessed, with their metal (order 85)", function()
			seen(10, "tank", 3)
			seen(11, "tank", 4)
			round()
			enemyam:UnitLeftLos(10)
			enemyam:UnitLeftLos(11)
			round()

			local BLOBS = enemyam:Blobs("G")
			assert.equal(1, #BLOBS)
			local BLOB = BLOBS[1]
			assert.same({ 200, 0, 2, 200 }, { BLOB.metal, BLOB.KNOWN.count, BLOB.GUESS.count, BLOB.GUESS.metal })
			assert.same({ { 3, 1 }, { 4, 1 } }, cells("G")[1])
		end)

		it("has a unit of the memory in the layers that its type hits, as in sight: an antiair (order 95)", function()
			world.DEFS[world.ids.tank].THREAT = { G = 0, A = 100, S = 0, W = 0 } -- an antiair
			seen(10, "tank", 3)
			round()
			assert.same({ 0, 100, 0, 0 }, SgoAlly.gasw(blobAt("G", 3).KNOWN.THREAT))
			enemyam:UnitLeftLos(10)
			round()
			local GUESS = blobAt("G", 3).GUESS
			assert.same({ 0, 100, 0, 0 }, SgoAlly.gasw(GUESS.THREAT))
			assert.same({ 1, 100 }, { GUESS.count, GUESS.metal })
			assert.equal(100, world.env.EnemyAM.ArmedMetal(blobAt("G", 3)))
		end)

		it("BlobThreat: the metal that hits a layer, of the seen, of the dots and of the memory", function()
			world.DEFS[world.ids.tank].THREAT = { G = 0, A = 100, S = 0, W = 0 } -- an antiair
			seen(10, "tank", 3)
			round()
			enemyam:UnitLeftLos(10)
			seen(11, "commander", 3)
			seen(12, "con", 3)
			onRadar(13, "tank", 3) -- a dot, 100 on the ground as the antiair
			round()
			local BLOB, BlobThreat = blobAt("G", 3), world.env.EnemyAM.BlobThreat
			assert.equal(2, BLOB.GUESS.count) -- the antiair and the dot
			assert.same({ 2800, 100 }, { BlobThreat(BLOB, "G"), BlobThreat(BLOB, "A") }) -- not the builder
		end)

		it("leaves out a unit of the memory whose last place is seen empty, and keeps it in PileMetal", function()
			seen(10, "tank", 3)
			round()
			enemyam:UnitLeftLos(10)
			round()
			assert.equal(1, #enemyam:Blobs("G"))
			world.inLos = function()
				return true
			end
			world:place(10, "tank", ENEMY, cell(1)) -- it went away, not seen
			round()
			assert.same({ 0, 100, 1 }, { #enemyam:Blobs("G"), enemyam:PileMetal() })
			world.inLos = function()
				return false
			end
			round()
			assert.equal(0, #enemyam:Blobs("G")) -- out until found again
			enemyam:UnitEnteredLos(10, ENEMY, ALLY, world.ids.tank)
			round()
			assert.same({ 1, 0 }, { #enemyam:Blobs("G"), (enemyam:PileMetal()) })
		end)

		it("is not reliable at all when it has only dots of the radar", function()
			onRadar(10, "tank", 1)
			onRadar(11, "tank", 3)
			round()
			local BLOB = enemyam:Blobs("G")[1]
			assert.equal(0, BLOB.reliability)
			assert.same({ 384, 128 }, { BLOB.POS.x, BLOB.POS.z })
		end)

		it("has its centre by the metal, where the units are, and its radius to the farthest cell", function()
			seen(10, "tank", 1) -- 100 at 128
			seen(11, "ship", 3) -- 600 at 640
			seen(12, "con", 3) -- 60 at 600
			world.units[12].x = 600
			round()

			local BLOB = enemyam:Blobs("G")[1]
			local x = (100 * 128 + 600 * 640 + 60 * 600) / 760
			assert.is_true(math.abs(BLOB.POS.x - x) < 0.001)
			assert.equal(128, BLOB.POS.z)
			assert.is_true(math.abs(BLOB.radius - (x - 128 + 128)) < 0.001)
		end)

		it("makes them again every round, and leaves nothing behind", function()
			tanks(10, 1, 2, 9)
			round()
			assert.equal(2, #enemyam:Blobs("G"))
			dead(12)
			seen(10, "tank", 4)
			round()

			assert.same({ { { 2, 1 }, { 4, 1 } } }, cells("G"))
			assert.is_nil(blobAt("G", 1))
			assert.is_nil(blobAt("G", 9))
			assert.equal(200, blobAt("G", 4).metal)
		end)

		it(
			"makes the ground at every turn, the other layers one a step, and nothing in the others of the round",
			function()
				tanks(10, 1)
				seen(11, "plane", 1)
				seen(12, "sub", 1)
				enemyam:Update()
				local counts = {}
				for turn = 1, ROUND do
					world:turn(enemyam, "UpdateBlobs")
					counts[turn] = { #enemyam:Blobs("G"), #enemyam:Blobs("A"), #enemyam:Blobs("S") }
				end
				assert.same({ { 1, 1, 0 }, { 1, 1, 1 }, { 1, 1, 1 }, { 1, 1, 1 }, { 1, 1, 1 }, { 1, 1, 1 } }, counts)

				dead(10)
				enemyam:Update()
				world:turn(enemyam, "UpdateBlobs")
				assert.equal(0, #enemyam:Blobs("G")) -- at the next turn
				dead(11)
				enemyam:Update()
				world:turn(enemyam, "UpdateBlobs")
				assert.equal(1, #enemyam:Blobs("A")) -- at its step in the round
			end
		)

		it("makes the ground at every turn, and the steps of the other layers every Schedule.STEP frames", function()
			tanks(10, 1)
			enemyam:Update()
			local STEP = world.env.Schedule.STEP ---@type integer
			enemyam:UpdateBlobs() -- the first turn owes a step: A
			assert.same({ 1, 1 }, { enemyam.blobsPlace, #enemyam:Blobs("G") })
			seen(11, "plane", 1)
			seen(12, "sub", 1)
			enemyam:Update()
			world.frame = STEP - 1 -- a turn before the step is owed: only the ground
			enemyam:UpdateBlobs()
			assert.same({ 1, 0 }, { enemyam.blobsPlace, #enemyam:Blobs("A") })
			world.frame = STEP * 3 -- three steps owed: S, two without them; A waits for its own
			enemyam:UpdateBlobs()
			assert.same({ 4, 0, 1 }, { enemyam.blobsPlace, #enemyam:Blobs("A"), #enemyam:Blobs("S") })
		end)
	end)

	describe("ids", function()
		it("stay when the blob moves, and die with it", function()
			tanks(10, 1, 2, 3)
			round()
			local id = idAt("G", 1)
			tanks(10, 3, 4, 5)
			round()
			assert.equal(id, idAt("G", 5))

			for unitID = 10, 12 do
				dead(unitID)
			end
			round()
			assert.is_nil(enemyam:BlobByID(id))
			tanks(10, 3, 4, 5)
			round()
			assert.is_true(idAt("G", 4) > id)
		end)

		it("take the interceptors of the alliance with them, not the ones of a blob that goes on", function()
			local signalsam = world.ally.signalsam
			tanks(10, 1, 9)
			round()
			local gone, stays = idAt("G", 1), idAt("G", 9)
			signalsam:SetInterceptors(1, gone, 54, 1)
			signalsam:SetInterceptors(1, stays, 108, 2)
			dead(10)
			seen(11, "tank", 10) -- moved: another blob with the same id
			round()
			assert.same({ nil, stays }, { enemyam:BlobByID(gone), idAt("G", 10) })
			assert.same({ 0, 0, 0 }, { signalsam:Interceptors(gone) })
			assert.same({ 108, 2, 0 }, { signalsam:Interceptors(stays) })
		end)

		it("follow a blob without cells in common within 2 cells, and are new when it is farther", function()
			tanks(10, 1)
			round()
			local id = idAt("G", 1)
			tanks(10, 3)
			round()
			assert.equal(id, idAt("G", 3))
			tanks(10, 6)
			round()
			assert.is_true(idAt("G", 6) > id)
			assert.is_nil(enemyam:BlobByID(id))
		end)

		it("follow the closest of two, and first the one with cells in common", function()
			tanks(10, 1, 6, 9)
			round()
			local first, second, third = idAt("G", 1), idAt("G", 6), idAt("G", 9)
			for unitID = 10, 12 do
				dead(unitID)
			end
			tanks(20, 4)
			round()
			assert.equal(second, idAt("G", 4))
			assert.is_nil(enemyam:BlobByID(first))

			tanks(21, 8)
			round()
			assert.is_true(idAt("G", 8) > third)
			assert.equal(second, idAt("G", 4))

			tanks(20, 1)
			tanks(21, 4)
			round() -- 4 has the cell of the second in common
			assert.equal(second, idAt("G", 4))
		end)

		it("follow the closest of two that are both within 2 cells, not one that is taken", function()
			for _, X in ipairs({ 2, 3 }) do
				tanks(10, 1, 4)
				round()
				local id = idAt("G", X == 2 and 1 or 4)
				dead(10)
				dead(11)
				tanks(20, X)
				round()
				assert.equal(id, idAt("G", X))
				dead(20)
				round()
			end

			tanks(30, 1, 4, 5, 6)
			seen(34, "ship", 4)
			round()
			local alone, taken = idAt("G", 1), idAt("G", 4)
			for _, unitID in ipairs({ 30, 31, 32, 34 }) do
				dead(unitID)
			end
			tanks(40, 3)
			round() -- the centre of the taken one is closer
			assert.same({ alone, taken }, { idAt("G", 3), idAt("G", 6) })
		end)

		it("are the second choice of an immobile blob too", function()
			for X = 1, 6 do
				seen(X, "mex", X)
			end
			seen(9, "mex", 9)
			round()
			local first, second = idAt("STATIC", 1), idAt("STATIC", 9)
			dead(4)
			for X = 1, 3 do
				seen(20 + X, "mex", X, 2)
			end
			seen(7, "mex", 7)
			seen(8, "mex", 8)
			round() -- 6 cells with 3 of the first; 5 cells with 2 of the first and one of the second

			assert.same({ first, second }, { idAt("STATIC", 1), idAt("STATIC", 9) })
		end)

		it("do not follow an immobile blob", function()
			seen(10, "turret", 1)
			round()
			local id = idAt("STATIC", 1)
			dead(10)
			seen(11, "turret", 2)
			round()
			assert.is_true(idAt("STATIC", 2) > id)
		end)

		it("are one for every blob of every kind", function()
			tanks(10, 1, 5)
			seen(12, "plane", 1)
			seen(13, "turret", 1)
			round()
			local ids = {}
			for _, kind in ipairs({ "G", "A", "S", "STATIC" }) do
				for _, BLOB in ipairs(enemyam:Blobs(kind)) do
					assert.is_nil(ids[BLOB.id])
					ids[BLOB.id] = true
				end
			end
			assert.same({ true, true, true, true }, ids)
		end)

		it("stay with the biggest piece of a blob that splits", function()
			tanks(10, 1, 2, 4, 5, 6)
			seen(16, "ship", 1)
			round()
			local id = idAt("G", 1)
			dead(12)
			dead(13)
			tanks(20, 7, 8)
			round()

			assert.equal(id, idAt("G", 6)) -- 3 cells, 1 in common; the other has 2 cells, 2 in common, and more metal
			assert.is_true(idAt("G", 1) > id)
			assert.equal(2, #enemyam:Blobs("G"))
		end)

		it("stay with the piece of more metal, when the pieces have as many cells", function()
			tanks(10, 1, 2, 3, 4, 5, 6)
			seen(16, "ship", 6)
			round()
			local id = idAt("G", 1)
			dead(12)
			dead(13)
			round()

			assert.equal(id, idAt("G", 6))
			assert.is_true(idAt("G", 1) > id)
		end)

		it("are the ones of the biggest of two blobs that join", function()
			tanks(10, 1, 5, 6)
			round()
			local small, big = idAt("G", 1), idAt("G", 5)
			tanks(20, 3)
			round()

			assert.equal(1, #enemyam:Blobs("G"))
			assert.equal(big, idAt("G", 1))
			assert.is_nil(enemyam:BlobByID(small))
		end)

		it("are the ones of the blob with more metal, when two that join have as many cells in common", function()
			for _, ship in ipairs({ 1, 5 }) do
				enemyam, world = SgoAlly.new("enemy_am", "EnemyAM", SIDE_X)
				tanks(10, 1, 5)
				seen(12, "ship", ship)
				round()
				local id = idAt("G", ship)
				tanks(20, 3)
				round()
				assert.equal(id, idAt("G", 3))
			end
		end)

		it("are the second choice of a piece that does not keep the first", function()
			tanks(10, 1, 2, 3, 4, 5, 6)
			tanks(20, 9)
			round()
			local first, second = idAt("G", 1), idAt("G", 9)
			dead(13)
			dead(14)
			seen(30, "tank", 1, 2)
			seen(31, "tank", 2, 2)
			tanks(40, 7, 8)
			round() -- 5 cells with 3 of the first; 4 cells with one of each

			assert.same({ first, second }, { idAt("G", 1), idAt("G", 9) })
			assert.equal(2, #enemyam:Blobs("G"))
		end)
	end)

	it("counts the cells in common of every blob apart", function()
		tanks(10, 1, 2, 3)
		tanks(20, 6, 7, 8, 9, 10, 11)
		tanks(30, 14, 15)
		round()
		local first, last = idAt("G", 1), idAt("G", 14)
		for _, unitID in ipairs({ 22, 23, 24 }) do
			dead(unitID)
		end
		tanks(40, 5, 13)
		round() -- 1 2 3 5 6 7: 3 of the first and 2 of the second; 11 13 14 15: one of the second, 2 of the last

		assert.equal(first, idAt("G", 7))
		assert.equal(last, idAt("G", 11))
	end)

	describe("velocity", function()
		it("is how far the centre went since the time before, in elmos a second", function()
			tanks(10, 1, 2)
			round()
			local BLOB = blobAt("G", 1)
			assert.same({ 0, 0, 0 }, { BLOB.VELOCITY.x, BLOB.VELOCITY.z, BLOB.speed })

			world.frame = 60
			tanks(10, 2, 3)
			world.units[10].z = 128 + 60
			world.units[11].z = 128 + 60
			round()
			BLOB = blobAt("G", 3)
			assert.same({ 128, 30 }, { BLOB.VELOCITY.x, BLOB.VELOCITY.z })
			assert.is_true(math.abs(BLOB.speed - math.sqrt(128 * 128 + 30 * 30)) < 0.001)

			world.frame = 90
			tanks(10, 3, 4)
			world.units[10].z = 128 + 60
			world.units[11].z = 128 + 60
			round()
			assert.equal(256, blobAt("G", 3).speed)

			dead(10)
			dead(11)
			world.frame = 120
			onRadar(12, "tank", 9) -- the table of another blob
			round()
			assert.equal(0, blobAt("G", 9).speed)
			assert.equal(0, blobAt("G", 9).VELOCITY.x)

			dead(12)
			round()
			tanks(13, 16)
			round()
			assert.same({ 0, 0 }, { blobAt("G", 16).GUESS.count, blobAt("G", 16).GUESS.metal })
		end)

		it("is 0 in the same frame", function()
			tanks(10, 1, 2)
			round()
			tanks(10, 2, 3)
			round()
			assert.equal(0, blobAt("G", 3).speed)
		end)

		-- the speed of the blob at X, and whether it is the one of the time before
		local function speedAt(X)
			local BLOB = blobAt("G", X)
			return { BLOB.VELOCITY.x, BLOB.speed, BLOB.keptVelocity }
		end

		-- two blobs, 1 2 and 9 10, that go a cell a second towards each other
		local function twoBlobs()
			tanks(10, 1, 2)
			tanks(20, 9, 10)
			round()
			world.frame = 30
			tanks(10, 2, 3)
			tanks(20, 8, 9)
			round()
			assert.same({ { 256, 256, false }, { -256, 256, false } }, { speedAt(2), speedAt(8) })
			world.frame = 60
		end

		it("is the one before for two blobs that join, and measured again after", function()
			twoBlobs()
			tanks(10, 3, 4)
			tanks(20, 6, 7)
			local id = idAt("G", 2)
			round()
			assert.equal(1, #enemyam:Blobs("G"))
			assert.same({ 256, 256, true }, speedAt(3))
			assert.equal(id, idAt("G", 3))

			world.frame = 90
			tanks(10, 4, 5)
			tanks(20, 7, 8)
			round()
			assert.same({ 256, 256, false }, speedAt(4))
			world.frame = 120
			tanks(10, 6, 7)
			tanks(20, 9, 10)
			round()
			assert.same({ 512, 512, false }, speedAt(6))
		end)

		it("is the one before for a blob that takes one without cells in common", function()
			twoBlobs()
			tanks(20, 5, 6) -- all its cells are new
			round()
			assert.same({ 256, 256, true }, speedAt(2))
		end)

		it("is the one before for both pieces of a blob that splits", function()
			tanks(10, 1, 2, 3, 4, 5)
			round()
			world.frame = 30
			tanks(10, 2, 3, 4, 5, 6)
			round()
			world.frame = 60
			dead(12)
			dead(13)
			round()
			assert.equal(2, #enemyam:Blobs("G"))
			assert.same({ { 256, 256, true }, { 256, 256, true } }, { speedAt(2), speedAt(6) })
			assert.is_true(idAt("G", 2) ~= idAt("G", 6))

			world.frame = 90
			tanks(10, 1, 2)
			round()
			assert.same({ { -256, 256, false }, { 0, 0, false } }, { speedAt(1), speedAt(6) })
		end)

		it("is the one before for a piece that split without cells in common", function()
			tanks(10, 2, 3)
			tanks(20, 4)
			round()
			world.frame = 30
			tanks(10, 3, 4)
			tanks(20, 5)
			round()
			assert.same({ 256, 256, false }, speedAt(4))
			world.frame = 60
			tanks(20, 7)
			round()
			assert.equal(2, #enemyam:Blobs("G"))
			assert.same({ { 256, 256, true }, { 256, 256, true } }, { speedAt(4), speedAt(7) })
		end)

		it("is the one before for two blobs that pass a piece from one to the other", function()
			tanks(10, 1, 2)
			tanks(20, 6, 7)
			round()
			world.frame = 30
			dead(20)
			tanks(10, 1, 2, 4)
			tanks(21, 7)
			tanks(22, 6)
			round() -- 1 2 4 6 7 are one
			world.frame = 60
			dead(12)
			dead(22)
			round()
			assert.same({ 2, true, true }, { #enemyam:Blobs("G"), speedAt(1)[3], speedAt(7)[3] })
		end)

		it("is the one before for a blob that takes a part of another one", function()
			tanks(10, 1, 2, 3)
			tanks(20, 7, 8, 9, 10)
			round()
			local ids = { idAt("G", 1), idAt("G", 7) }
			world.frame = 30
			tanks(10, 2, 3, 5)
			tanks(20, 7, 10, 11, 12) -- 2 3 5 7 and 10 11 12
			round()
			assert.same(ids, { idAt("G", 2), idAt("G", 10) })
			assert.same({ 2, true, true }, { #enemyam:Blobs("G"), speedAt(5)[3], speedAt(10)[3] })
		end)

		it("is the one before for a blob that joins, whichever of its cells is seen last", function()
			tanks(10, 6)
			tanks(20, 1, 2)
			round()
			world.frame = 30
			tanks(22, 4)
			round()
			assert.same({ 1, true }, { #enemyam:Blobs("G"), speedAt(4)[3] })
		end)

		it("is measured in the same cell, and from the old blob that gave the id", function()
			tanks(10, 1, 4, 5, 6)
			seen(34, "ship", 4)
			round()
			world.frame = 30
			world.units[10].x = 158
			round()
			assert.same({ 30, 30, false }, speedAt(1))

			world.frame = 60
			for _, unitID in ipairs({ 10, 11, 12, 34 }) do
				dead(unitID)
			end
			tanks(40, 3)
			round()
			assert.same({ 640 - 158, 640 - 158, false }, speedAt(3))
		end)

		it("is measured for the blobs that stay apart", function()
			tanks(10, 1)
			tanks(20, 5)
			tanks(30, 12)
			round()
			world.frame = 30
			tanks(10, 2)
			tanks(20, 6)
			dead(30)
			tanks(40, 16) -- from nowhere
			round()
			assert.same({ 256, 256, false }, speedAt(2))
			assert.same({ 256, 256, false }, speedAt(6))
			assert.same({ 0, 0, false }, speedAt(16))
		end)

		it("leaves nothing in the blobs for the next time", function()
			twoBlobs()
			tanks(10, 3, 4)
			tanks(20, 6, 7)
			round()
			round()
			for _, list in ipairs({ enemyam:Blobs("G"), enemyam.SPARE }) do
				for _, BLOB in ipairs(list) do
					local left = { BLOB.OLD, BLOB.parent, BLOB.joined, BLOB.child, BLOB.split }
					assert.same({}, left)
				end
			end
		end)

		it("is 0 for the immobile ones", function()
			seen(10, "turret", 1)
			round()
			world.frame = 60
			seen(11, "lab", 2)
			round()
			assert.same({ 0, 0, 0 }, { blobAt("STATIC", 1).speed, 0, blobAt("STATIC", 1).VELOCITY.x })
		end)
	end)

	describe("immobile", function()
		it("joins the cells in diagonal, without holes", function()
			seen(10, "turret", 1, 1)
			seen(11, "lab", 2, 2)
			seen(12, "mex", 3, 3)
			seen(13, "flak", 5, 3)

			assert.same({ { { 1, 1 }, { 2, 2 }, { 3, 3 } }, { { 5, 3 } } }, cells("STATIC"))
		end)

		it("is one kind for the turrets, the economy, the factories and the dots that never moved", function()
			world.frame = 1800
			seen(10, "turret", 1)
			seen(11, "mex", 2)
			seen(12, "lab", 2)
			seen(13, "flak", 3)
			onRadar(14, "turret", 4)
			round()
			local BLOB = enemyam:Blobs("STATIC")[1]

			assert.equal(1, #enemyam:Blobs("STATIC"))
			assert.same({ 4, 700, 750, true }, {
				BLOB.KNOWN.count,
				BLOB.KNOWN.armed,
				BLOB.KNOWN.unarmed,
				BLOB.KNOWN.factory,
			})
			assert.same({ 300, 400, 0, 300 }, SgoAlly.gasw(BLOB.KNOWN.THREAT))
			assert.same({ 500, 900, 0, 500 }, SgoAlly.gasw(BLOB.KNOWN.RANGE))
			assert.same({ 1, 120 }, { BLOB.GUESS.count, BLOB.GUESS.metal })
			assert.same({ 120, 0, 0, 0 }, SgoAlly.gasw(BLOB.GUESS.THREAT))
			assert.equal(1450 / 1570, BLOB.reliability)
			local x = (300 * 128 + 750 * 384 + 400 * 640 + 120 * 896) / 1570
			assert.is_true(math.abs(BLOB.POS.x - x) < 0.001)
			assert.same({}, enemyam:Blobs("G"))
		end)

		it("passes a dot to the mobile ones when it moves, and to the known ones when it is seen", function()
			onRadar(10, "tank", 1)
			onRadar(11, "turret", 6)
			world.units[10].speed = 0
			assert.same({ { { 1, 1 } }, { { 6, 1 } } }, cells("STATIC"))
			assert.same({}, cells("G"))

			world.units[10].speed = 1
			enemyam:UnitEnteredLos(11, ENEMY, ALLY, world.ids.turret)
			assert.same({ { { 6, 1 } } }, cells("STATIC"))
			assert.same({ { { 1, 1 } } }, cells("G"))
			assert.equal(1, blobAt("STATIC", 6).reliability)
		end)

		it("starts from zero: what a blob was does not stay in the next one", function()
			seen(10, "lab", 1)
			seen(11, "flak", 1)
			round()
			dead(10)
			dead(11)
			round()
			seen(12, "mex", 5)
			round()
			local KNOWN = blobAt("STATIC", 5).KNOWN

			assert.same({ 1, 0, 50, false }, { KNOWN.count, KNOWN.armed, KNOWN.unarmed, KNOWN.factory })
			assert.same({ 0, 0, 0, 0 }, SgoAlly.gasw(KNOWN.RANGE))
			assert.same({ 0, 0, 0, 0 }, SgoAlly.gasw(KNOWN.THREAT))
		end)

		it("is made again only when it changed, at the turn after", function()
			local made = 0
			local makeStatics = enemyam.makeStatics
			function enemyam.makeStatics(...)
				made = made + 1
				return makeStatics(...)
			end
			tanks(30, 1)
			round()
			assert.equal(0, made)
			seen(10, "turret", 1)
			enemyam:UpdateBlobs()
			assert.same({ 1, 1 }, { made, #enemyam:Blobs("STATIC") })
			round()
			round()
			assert.equal(1, made)
			dead(10)
			enemyam:UpdateBlobs()
			assert.same({ 2, 0 }, { made, #enemyam:Blobs("STATIC") })
		end)

		it("keeps the id of a blob that grows", function()
			seen(10, "turret", 1)
			seen(11, "turret", 5)
			round()
			local id = idAt("STATIC", 1)
			seen(12, "mex", 2)
			round()
			assert.equal(id, idAt("STATIC", 2))
			assert.is_true(idAt("STATIC", 5) ~= id)
		end)
	end)

	it("Side: the closest blob of the ground if closer than the closest start alive, else that start", function()
		local function at(X) -- the middle of the cell X of the first row
			return world.grid.CELLS[cell(X)].POS
		end
		local function side(gone) -- from the cell 5; gone: the enemy team is dead
			round()
			enemyam.DEAD[ENEMY] = gone or nil
			return { enemyam:Side(at(5).x, at(5).z) }
		end
		enemyam.STARTS = {}
		assert.same({}, side()) -- nothing known
		enemyam.STARTS[ENEMY] = { x = at(8).x, z = at(8).z } -- at 3 cells
		assert.same({ at(8).x, at(8).z }, side())
		seen(10, "tank", 1) -- at 4
		assert.same({ at(8).x, at(8).z }, side())
		assert.same({ at(1).x, at(1).z }, side(true))
		dead(10)
		seen(11, "tank", 2) -- at 3, as close: the start
		assert.same({ at(8).x, at(8).z }, side())
		dead(11)
		seen(12, "con", 6) -- at 1, unarmed
		assert.same({ at(6).x, at(6).z }, side())
	end)

	describe("ClosestBlob", function()
		local x, z ---@type number, number the centre of the cell 5

		before_each(function()
			world.DEFS[world.ids.turret].THREAT = { G = 100, A = 0, S = 0, W = 0 }
			world.DEFS[world.ids.plane].LAYER = "G" -- an antiair
			world.DEFS[world.ids.plane].THREAT = { G = 0, A = 100, S = 0, W = 0 }
			tanks(10, 2, 8, 9) -- two blobs: at 3 cells, and at 3.5 of more cells, so the first
			seen(20, "turret", 6)
			local POS = world.grid.CELLS[cell(5)].POS
			x, z = POS.x, POS.z
		end)

		local function closest(kind, ...)
			round()
			local BLOB, distance = enemyam:ClosestBlob(kind, x, z, ...)
			return BLOB and { world.grid:IndexToGrid(BLOB.CELLS[1]) },
				distance and math.sqrt(distance) / world.grid.gridSize
		end

		it("is the one with the closest centre, of its kind, and its distance squared; the first of two", function()
			assert.same({ { 2, 1 }, 3 }, { closest("G") })
			assert.same({ { 6, 1 }, 1 }, { closest("STATIC") })
			assert.same({}, { closest("A") })
			seen(30, "tank", 5, 3) -- at 2: joined with none
			assert.same({ { 5, 3 }, 2 }, { closest("G") })
			dead(30)
			dead(12) -- 8 and 2, both at 3
			round()
			local BLOB = enemyam:ClosestBlob("G", x, z)
			assert.equal(enemyam:Blobs("G")[1], BLOB)
		end)

		it("is closer than least, not as close", function()
			round()
			local _, distance = enemyam:ClosestBlob("G", x, z)
			assert.is_nil(enemyam:ClosestBlob("G", x, z, distance))
			assert.is_not_nil(enemyam:ClosestBlob("G", x, z, distance + 1))
		end)

		it("hits the layer: not an unarmed one, nor an antiair for the ground", function()
			seen(30, "con", 5, 1)
			assert.same({ { 5, 1 }, 0 }, { closest("G") })
			assert.same({ { 2, 1 }, 3 }, { closest("G", nil, "G") })
			dead(30)
			seen(31, "plane", 5, 3)
			assert.same({ { 5, 3 }, 2 }, { closest("G") })
			assert.same({ { 2, 1 }, 3 }, { closest("G", nil, "G") })
			assert.same({ { 5, 3 }, 2 }, { closest("G", nil, "A") })
		end)

		it("is one that who asks takes, asked with its arguments", function()
			local WHO, GOT = {}, nil ---@type table, table?
			local function Takes(who, BLOB, ...)
				GOT = { who, ... }
				return #BLOB.CELLS == 2
			end
			assert.same({ { 8, 1 }, 3.5 }, { closest("G", nil, nil, Takes, WHO, "a", "b") })
			assert.equal(WHO, GOT[1])
			assert.same({ x, z, "a", "b" }, { GOT[2], GOT[3], GOT[4], GOT[5] })
		end)
	end)

	it("makes no table when it makes the blobs again", function()
		tanks(10, 1, 2, 5, 9)
		seen(20, "turret", 1)
		round()
		round()
		local tables = {}
		for _, kind in ipairs({ "G", "STATIC" }) do
			for _, list in ipairs({ enemyam.KINDS[kind].BLOBS, enemyam.SPARE }) do
				for _, BLOB in ipairs(list) do
					tables[BLOB] = true
					assert.is_true(list ~= enemyam.SPARE or BLOB.sharedWith == nil)
				end
			end
		end
		for _ = 1, 4 do
			enemyam:staticChanged()
			round()
			for _, kind in ipairs({ "G", "STATIC" }) do
				for _, BLOB in ipairs(enemyam:Blobs(kind)) do
					assert.is_true(tables[BLOB])
				end
			end
		end
	end)

	it("draws only when asked: the cells, and a label for every blob", function()
		tanks(10, 1, 2)
		seen(20, "turret", 5)
		round()
		assert.same({}, world.drawings)

		enemyam.drawDebug = true
		enemyam.DRAW_LAYERS.enemies = false
		enemyam:Update() -- it draws the blobs of the last round
		local names = {}
		for n, drawing in ipairs(world.drawings) do
			names[n] = drawing[1]
			if drawing[1] == "DrawPoint" then
				names[n] = names[n] .. " " .. drawing[4]
			end
		end
		assert.same({
			"EraseAll",
			"DrawRectangle",
			"DrawPoint STATIC1 metal 300, 100%, 0 e/s",
			"DrawRectangle",
			"DrawRectangle",
			"DrawPoint G2 metal 200, 100%, 0 e/s",
		}, names)
		assert.same({ "EraseAll", 3 }, world.drawings[1])
	end)

	describe("where who starts from 0, 0 at 100 a second meets a blob (MeetPoint)", function()
		local function meet(x, z, vx, vz)
			local BLOB = { POS = { x = x, z = z }, VELOCITY = { x = vx, z = vz } }
			local OUT = { enemyam:MeetPoint(BLOB, 0, 0, 100) }
			for n, value in ipairs(OUT) do
				OUT[n] = math.floor(value * 1000 + 0.5) / 1000
			end
			return OUT
		end

		it("still: where it is", function()
			assert.same({ 300, 400, 5 }, meet(300, 400, 0, 0))
			assert.same({ 0, 0, 0 }, meet(0, 0, 0, 0)) -- there already
		end)

		it("it comes: half way, or closer to us if it is faster", function()
			assert.same({ 200, 0, 2 }, meet(400, 0, -100, 0)) -- as fast as us
			assert.same({ 100, 0, 1 }, meet(400, 0, -300, 0))
		end)

		it("it crosses: ahead of it", function()
			assert.same({ 400, 300, 5 }, meet(400, 0, 0, 60))
		end)

		it("it goes away: farther on if it is slower, where it is now if it is as fast or faster", function()
			assert.same({ 200, 0, 2 }, meet(100, 0, 50, 0))
			assert.same({ 100, 0 }, meet(100, 0, 100, 0))
			assert.same({ 100, 0 }, meet(100, 0, 200, 0))
		end)

		it("in the map", function()
			assert.equal(world.env.Game.mapSizeX, meet(1000, 0, 99, 0)[1])
		end)
	end)
end)
