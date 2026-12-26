---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, GAIA, LAND, DEEP = SgoAlly.ENEMY_TEAM, SgoAlly.GAIA_TEAM, SgoAlly.LAND, SgoAlly.DEEP
local gas = SgoAlly.gas

local GUN = 4 -- a weapon def ID
local FALL = -2 -- an engine damage: no weapon

describe("SGO DamageAM", function()
	local damageam ---@type table
	local world ---@type table

	before_each(function()
		local module, newWorld = SgoAlly.new("damage_am", "DamageAM")
		damageam, world = module, newWorld
		newWorld:place(1, "tank", ENEMY, 5)
	end)

	-- a hit on a unit, from the enemy tank unless another attacker is given (false: none)
	local function hit(unitID, amount, attackerID, weapon, paralyzer)
		local attacker = attackerID ~= false and world:engineUnit(attackerID or 1) or nil
		damageam:UnitDamaged(world:engineUnit(unitID), attacker, {
			paralyzer = paralyzer or false,
			Damage = function()
				return amount
			end,
			DamageType = function()
				return weapon or GUN
			end,
		})
	end

	local function damageAt(i)
		local CELL = damageam.DAMAGE:GetMarked(i)
		return CELL and gas(CELL)
	end

	local function turnAt(frame)
		world.frame = frame
		damageam:Update()
	end

	it("is an ally module named damageam", function()
		assert.same({ "DamageAM", "damageam", "ally" }, { damageam:Name(), damageam:internalName(), damageam:Scope() })
	end)

	it("adds up the damage in metal, in the cell and the layer of the unit hit", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "plane", 2, LAND)
		world:place(12, "sub", 1, DEEP)
		hit(10, 50)
		hit(10, 100)
		hit(11, 250)
		hit(12, 5)

		assert.same({ 30, 40, 0 }, damageAt(LAND))
		assert.same({ 0, 0, 2 }, damageAt(DEEP))
		assert.same({ LAND, DEEP }, damageam.DAMAGE.LIST)
	end)

	it("counts a unit of layer X by the water of its cell", function()
		world:place(10, "amphibious", 1, LAND)
		world:place(11, "amphibious", 1, DEEP)
		hit(10, 500)
		hit(11, 500)

		assert.same({ 150, 0, 0 }, damageAt(LAND))
		assert.same({ 0, 0, 150 }, damageAt(DEEP))
	end)

	it("counts the metal of the unit at most", function()
		world:place(10, "tank", 1, LAND)
		hit(10, 9000)

		assert.same({ 100, 0, 0 }, damageAt(LAND))
	end)

	it("counts a hit with no attacker, if a weapon made it", function()
		world:place(10, "tank", 1, LAND)
		hit(10, 50, false)
		assert.same({ 10, 0, 0 }, damageAt(LAND))

		hit(10, 50, false, FALL)
		assert.same({ 10, 0, 0 }, damageAt(LAND))
	end)

	it("does not count paralysis, hits of our own side, hits on others, hats, or units out of the map", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "tank", 2, LAND)
		world:place(12, "hat", 1, LAND)
		world:place(13, "tank", GAIA, LAND)
		world:place(14, "plane", 1, LAND).x = -10
		hit(10, 50, 1, GUN, true)
		hit(10, 50, 11)
		hit(1, 50, 10)
		hit(12, 50)
		hit(13, 50)
		hit(14, 50)

		assert.same({}, damageam.DAMAGE.LIST)
	end)

	it("tells EnemyAM who hits a building or a builder of ours, not a unit of the army (order 95)", function()
		local struck, enemyam = {}, damageam.ai.enemyam
		damageam.ai.enemyam = {
			UnknownHit = function() end,
			Struck = function(_, id, thing)
				struck[#struck + 1] = { id, thing and true or false }
			end,
		}
		local CON = damageam.ai.armygm.DEFS[world.ids.con]
		local category = CON.category
		CON.isBuilder = true
		world:place(10, "tank", 1, LAND)
		world:place(11, "con", 1, LAND)
		world:place(12, "mex", 2, LAND)
		hit(10, 50)
		hit(11, 50, 1, GUN, true) -- a paralysis
		assert.same({ { 1, false } }, struck)
		hit(11, 50)
		hit(12, 50)
		CON.category = "rez"
		hit(11, 50)
		assert.same({ { 1, false }, { 1, true }, { 1, true }, { 1, false } }, struck)
		damageam.ai.enemyam, CON.isBuilder, CON.category = enemyam, nil, category
	end)

	it("fades by a tenth every 300 frames, rounded down", function()
		world:place(10, "tank", 1, LAND)
		world.frame = 100
		hit(10, 500)
		turnAt(399)
		assert.same({ 100, 0, 0 }, damageAt(LAND))

		turnAt(400)
		assert.same({ 90, 0, 0 }, damageAt(LAND))
		turnAt(699)
		assert.same({ 90, 0, 0 }, damageAt(LAND))
		turnAt(700)
		turnAt(1000)
		assert.same({ 72, 0, 0 }, damageAt(LAND))
	end)

	it("fades under fire too: a hit does not put the fading off", function()
		world:place(10, "tank", 1, LAND)
		hit(10, 500)
		world.frame = 299
		hit(10, 500)
		turnAt(300)

		assert.same({ 180, 0, 0 }, damageAt(LAND))
	end)

	it("drops a cell at 0 in all the layers, and the next hit starts it again", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "plane", 1, LAND)
		world:place(12, "tank", 1, 5)
		hit(10, 5)
		hit(11, 25)
		hit(12, 500)
		turnAt(300)
		assert.same({ 0, 3, 0 }, damageAt(LAND))
		turnAt(600)
		turnAt(900)
		assert.same({ 0, 1, 0 }, damageAt(LAND))
		turnAt(1200)

		assert.is_nil(damageAt(LAND))
		assert.same({ 5 }, damageam.DAMAGE.LIST)
		hit(10, 500)
		turnAt(1499)
		assert.same({ 100, 0, 0 }, damageAt(LAND))
	end)

	it("fades every cell whose time has come, in a turn", function()
		for i = 1, 4 do
			world:place(10, "tank", 1, i)
			hit(10, i % 2 == 0 and 5 or 500)
		end
		turnAt(300)

		assert.same({ 1, 3 }, damageam.DAMAGE.LIST)
		assert.same({ 90, 0, 0 }, damageAt(1))
		assert.same({ 90, 0, 0 }, damageAt(3))
	end)

	it("draws only when asked, a cell for every marked cell", function()
		world:place(10, "tank", 1, LAND)
		hit(10, 50)
		damageam:Update()
		assert.same({}, world.drawings)

		damageam.drawDebug = true
		damageam:Update()
		assert.same({ "EraseAll", 4 }, world.drawings[1])
		assert.equal(2, #world.drawings)
	end)

	-- order 49: DEALT, to look at only
	it(
		"adds up the damage dealt by the alliance in the cell and the layer of the enemy hit; tower: by towers",
		function()
			SgoAlly.add(world, "enemy_am", "EnemyAM")
			world.DEFS[world.ids.turret].category = "turret"
			world:place(40, "turret", 1, LAND)
			world:place(42, "tank", 2, LAND) -- of an ally
			hit(1, 250, 40) -- 50 of the 100 of the tank
			hit(1, 100, 42)
			local CELL = damageam.DEALT:GetMarked(5)
			assert.same({ { 70, 0, 0 }, 50, {} }, { gas(CELL), CELL.tower, damageam.DAMAGE.LIST })
			turnAt(300) -- it fades as DAMAGE
			assert.same({ { 63, 0, 0 }, 45 }, { gas(CELL), CELL.tower })
			damageam.drawDebug = true
			damageam:Update()
			assert.equal(2, #world.drawings)
		end
	)

	describe("the black box", function()
		local least ---@type number how far the closest tower of the ground finished is, for AlliesAM
		local zone ---@type integer the zone of every place but the start of the team 1, in the zone 3

		before_each(function()
			world.env.DebugGM.BLACKBOX = true
			zone = 3
			world.ally.zonesgm = {
				ZoneOf = function(_, x)
					return x == -1 and 3 or zone
				end,
			}
			least = math.huge
			world.ally.alliesam = {
				STARTS = { { x = -1, z = -1 } }, -- in the zone 3
				TowerDistance = function(_, x, z, finished)
					assert.same({ LAND, true }, { world.grid:RawPosToIndex(x, z), finished })
					return least
				end,
			}
		end)

		-- the territory of the team 1 (order 89): the cell LAND only, if ours
		local function territoryOf1(ours)
			local CODE, HELD = {}, {}
			for i = 1, world.grid.gridArea do
				CODE[i], HELD[i] = ours and i == LAND and 1 or 0, true
			end
			world.ally.controlam.LANE_CODE[1], world.ally.controlam.HELD = CODE, HELD
		end

		local function dead(unitID)
			damageam:UnitDead(world:engineUnit(unitID))
		end

		it("writes a line hit of a unit of a team of SGO, one in BB_HIT_FRAMES at most for a unit", function()
			world:place(10, "tank", 1, LAND)
			world:place(11, "tank", 2, LAND) -- not of SGO
			local POS = world.grid.CELLS[LAND].POS
			hit(10, 50)
			hit(11, 50)
			world.frame = 89
			hit(10, 50)
			local line = string.format("[SGO bb] 0 1 hit def=tank x=%d z=%d attacker=tank damage=50", POS.x, POS.z)
			assert.same({ line }, world.echoes)

			world.frame = 90
			hit(10, 20, false)
			assert.equal(2, #world.echoes)
			assert.truthy(world.echoes[2]:find("^%[SGO bb%] 90 1 hit def=tank .* attacker=%? damage=20$"))
		end)

		it("writes a line lost with the class, the place for the team and the unit that hit last", function()
			world:place(10, "mex", 1, LAND)
			world:place(11, "commander", 1, LAND)
			world:place(12, "turret", 1, LAND)
			world:place(13, "geo", 1, LAND)
			world:place(14, "lab", 1, LAND)
			hit(10, 10)
			world.frame = 50
			dead(10)
			zone = 4
			territoryOf1(true)
			dead(11)
			territoryOf1(false)
			dead(12)
			dead(13)
			dead(14)

			local POS = world.grid.CELLS[LAND].POS
			assert.equal(
				string.format(
					"[SGO bb] 50 1 lost def=mex class=mex x=%d z=%d where=base attacker=tank metal=50 unit=10 cat=mex"
						.. " terr=ours by=unit known=- hit=50 tower=-1 attackerid=1", -- known: only for a building that hit (order 23)
					POS.x,
					POS.z
				),
				world.echoes[2]
			)
			local WHAT = {}
			for n = 3, #world.echoes do
				WHAT[#WHAT + 1] = world.echoes[n]:match("class=(%a+)") .. " " .. world.echoes[n]:match("where=(%a+)")
			end
			assert.same({ "builder zone", "tower out", "energy out", "other out" }, WHAT)
		end)

		it("counts what an enemy unit hit last before it died, for the line of a leak (order 112)", function()
			world:place(2, "tank", ENEMY, 5)
			world:place(10, "mex", 1, LAND)
			world:place(11, "turret", 1, LAND)
			world:place(12, "tank", 1, LAND)
			hit(10, 10, 2)
			hit(11, 10, 2)
			hit(12, 10) -- another
			assert.same({ 0, 0 }, { damageam:Destroyed(2) })
			dead(10)
			dead(11)
			dead(12)
			local metal = world.DEFS[world.ids.mex].metalCost + world.DEFS[world.ids.turret].metalCost
			assert.same({ 2, metal }, { damageam:Destroyed(2) })
			assert.same({ 0, 0 }, { damageam:Destroyed(3) })
		end)

		it("tells in the line lost its unit, its category, the territory of its cell and what hit it last", function()
			world:place(2, "turret", ENEMY, 5)
			world:place(3, "fighter", ENEMY, 5)
			world.DEFS[world.ids.con].category = "con"
			world.DEFS[world.ids.lab].category = "factory"
			world:place(10, "con", 1, LAND)
			world:place(11, "lab", 1, LAND)
			world:place(12, "tank", 1, LAND)
			world:place(13, "commander", 1, LAND)
			world.territories["G " .. LAND] = "contested"
			hit(10, 10, 2)
			hit(11, 10, 3)
			hit(12, 10)
			dead(10)
			dead(11)
			dead(12)
			dead(13)
			local WHAT = {}
			for _, line in ipairs(world.echoes) do
				local unit, cat, terr, by, known =
					line:match(" lost .* unit=(%d+) cat=(%a+) terr=(%a+) by=(%S+) known=(%S+) hit=%-?%d+ tower=")
				if unit then
					WHAT[#WHAT + 1] = table.concat({ unit, cat, terr, by, known }, " ")
				end
			end
			-- known (order 23): the building that hit was in a blob with units seen, 1, else 0; "-" not a building
			assert.same({
				"10 con contested tower 0",
				"11 factory contested air -",
				"12 attack contested unit -",
				"13 commander contested ? -",
			}, WHAT)
		end)

		it("tells in the line lost the frames since its last hit, -1 if never hit (order 95)", function()
			world:place(10, "mex", 1, LAND)
			world:place(11, "mex", 1, LAND)
			hit(10, 10)
			world.frame = 30 -- within BB_HIT_FRAMES: no line hit, but a hit
			hit(10, 10)
			world.frame = 230
			dead(10)
			dead(11)
			assert.truthy(world.echoes[2]:find(" lost .* unit=10 .* hit=200 tower="))
			assert.truthy(world.echoes[3]:find(" lost .* unit=11 .* hit=%-1 tower="))
		end)

		it("tells in the line lost how far our closest tower was, of an extractor or a builder, and who hit", function()
			world.DEFS[world.ids.con].category = "con"
			world:place(2, "turret", ENEMY, 5)
			least = 300.7
			local function tail(name, ...) -- of the line lost of a unit with these hits, the attackers
				world:place(10, name, 1, LAND)
				for _, attackerID in ipairs({ ... }) do
					hit(10, 10, attackerID)
				end
				dead(10)
				return world.echoes[#world.echoes]:match(" lost .* hit=%-?%d+ (tower=.*)$")
			end
			assert.equal("tower=300 attackerid=2", tail("mex", 1, 2)) -- the last
			assert.equal("tower=300 attackerid=-", tail("con", 1, false)) -- unknown after a known one
			assert.equal("tower=300 attackerid=-", tail("commander")) -- the one of before is forgotten
			assert.equal("tower=- attackerid=1", tail("tank", 1))
			world.DEFS[world.ids.con].category = "rez"
			assert.equal("tower=- attackerid=1", tail("con", 1))
			least = math.huge
			assert.equal("tower=-1 attackerid=1", tail("mex", 1))
			hit(10, 10)
			world:place(10, "mex", 1, LAND).nanoframe = true -- no line, but forgotten too
			dead(10)
			assert.is_nil(next(damageam.HIT_ID))
		end)

		it("writes nothing of a unit under construction, of another team, or with the black box off", function()
			world:place(10, "tank", 1, LAND).nanoframe = true
			world:place(11, "tank", 2, LAND)
			world:place(12, "tank", 1, LAND)
			dead(10)
			dead(11)
			world.env.DebugGM.BLACKBOX = false
			dead(12)
			hit(12, 50)

			assert.same({}, world.echoes)
		end)

		it("writes a line kill for the team of ours that hit an enemy last, and a response to its intruder", function()
			SgoAlly.add(world, "enemy_am", "EnemyAM")
			world.env.DebugGM.BLACKBOX = true -- the file of EnemyAM read debug_gm.lua again
			world:place(20, "tank", ENEMY, LAND)
			world:place(21, "tank", 1, LAND)
			world.ally.enemyam:UnitEnteredLos(20, ENEMY, SgoAlly.ALLY, world.ids.tank)
			world.frame = 40
			hit(20, 30, 21)
			hit(20, 30, 21)
			dead(20)

			local POS = world.grid.CELLS[LAND].POS
			assert.same({
				string.format("[SGO bb] 0 1 intruder unit=20 def=tank x=%d z=%d where=base", POS.x, POS.z),
				"[SGO bb] 40 1 response unit=20 def=tank frames=40 by=damage",
				string.format("[SGO bb] 40 1 kill def=tank class=army x=%d z=%d metal=100 killer=tank", POS.x, POS.z),
			}, world.echoes)
		end)

		it(
			"are a line towerworth a minute: the damage and the metal of every tower of the ground, halved (order 46)",
			function()
				SgoAlly.add(world, "enemy_am", "EnemyAM")
				world.env.DebugGM.BLACKBOX = true
				world.DEFS[world.ids.turret].category = "turret"
				world:place(40, "turret", 1, LAND)
				world:place(41, "turret", 2, LAND) -- team 2 is not of SGO
				world:place(42, "tank", 1, LAND) -- not a tower
				hit(1, 250, 40) -- 50 of the 100 of the tank
				hit(1, 50, 41)
				hit(1, 50, 42)
				damageam:UnitBuilt(world:engineUnit(40), world.ids.turret, 1) -- 300
				damageam:UnitBuilt(world:engineUnit(41), world.ids.turret, 2)
				world.env.DebugGM.BLACKBOX = false -- off: nothing counted
				hit(1, 250, 40)
				damageam:UnitBuilt(world:engineUnit(40), world.ids.turret, 1)
				world.env.DebugGM.BLACKBOX = true
				world.echoes = {}
				turnAt(5400) -- a half life
				assert.same({ "[SGO bb] 5400 1 towerworth def=turret dealt=25 spent=150 ratio=0.17" }, world.echoes)
				turnAt(7000) -- not a minute after
				assert.equal(1, #world.echoes)
			end
		)

		it(
			"are a line towerdealt of every tower of the ground of SGO: when it dies, and at the end (order 49)",
			function()
				SgoAlly.add(world, "enemy_am", "EnemyAM")
				world.env.DebugGM.BLACKBOX = true
				world.DEFS[world.ids.turret].category = "turret"
				world:place(40, "turret", 1, LAND)
				world:place(41, "turret", 1, LAND)
				world:place(43, "turret", 2, LAND) -- team 2 is not of SGO
				damageam:UnitBuilt(world:engineUnit(40), world.ids.turret, 1)
				world.frame = 900
				damageam:UnitBuilt(world:engineUnit(41), world.ids.turret, 1)
				damageam:UnitBuilt(world:engineUnit(43), world.ids.turret, 2)
				hit(1, 250, 40)
				hit(1, 100, 41)
				hit(1, 100, 43)
				world.frame = 2700
				dead(40)
				damageam:GameEnd()
				damageam:GameEnd() -- once
				local LINES = {}
				for _, line in ipairs(world.echoes) do
					LINES[#LINES + 1] = line:find("towerdealt", 1, true) and line or nil
				end
				local text = "[SGO bb] 2700 1 towerdealt unit=%d def=turret cell=%d dealt=%d minutes=%.1f event=%s"
				assert.same({
					string.format(text, 40, LAND, 50, 1.5, "dead"),
					string.format(text, 41, LAND, 20, 1, "end"),
				}, LINES)
			end
		)

		it("are the lines towerdealt of the end before quitforce, the timed games having no end", function()
			world.DEFS[world.ids.turret].category = "turret"
			world:place(40, "turret", 1, LAND)
			damageam:UnitBuilt(world:engineUnit(40), world.ids.turret, 1)
			damageam.quitFrame = 3000
			local function lines()
				local LINES = {}
				for _, line in ipairs(world.echoes) do
					LINES[#LINES + 1] = line:find("towerdealt", 1, true) and line or nil
				end
				return LINES
			end
			turnAt(2899)
			assert.same({}, lines())
			turnAt(2900)
			turnAt(2950)
			local text = "[SGO bb] 2900 1 towerdealt unit=40 def=turret cell=%d dealt=0 minutes=1.6 event=end"
			assert.same({ string.format(text, LAND) }, lines())
		end)

		it(
			"are a line aakill for a plane killed by a unit or a tower of ours of the ground that hits planes",
			function()
				SgoAlly.add(world, "enemy_am", "EnemyAM")
				world.env.DebugGM.BLACKBOX = true
				world:place(30, "fighter", ENEMY, LAND)
				world:place(31, "flak", 1, LAND)
				world.ally.enemyam:UnitEnteredLos(30, ENEMY, SgoAlly.ALLY, world.ids.fighter)
				world.frame = 40
				hit(30, 30, 31)
				dead(30)
				local found = 0
				for _, line in ipairs(world.echoes) do
					if line == "[SGO bb] 40 1 aakill def=fighter metal=90 killer=flak static=yes" then
						found = found + 1
					end
				end
				assert.equal(1, found)
			end
		)
	end)

	describe("the events", function()
		local enemyam, alliesam ---@type table, table

		before_each(function()
			enemyam = SgoAlly.add(world, "enemy_am", "EnemyAM")
			alliesam = SgoAlly.add(world, "allies_am", "AlliesAM")
		end)

		local function kinds(module)
			local KINDS = {}
			for _, EVENT in ipairs((module:Events(0))) do
				KINDS[#KINDS + 1] = EVENT.kind
			end
			return KINDS
		end

		it("tells EnemyAM of a hit from an enemy it did not know", function()
			world:place(10, "tank", 1, LAND)
			hit(10, 50)

			assert.same({ "unknownHit", "lab" }, kinds(enemyam)) -- the lab that makes it, deduced
			local POS = world.grid.CELLS[LAND].POS
			assert.same({ name = "tank", level = 1, hit = 1, x = POS.x, z = POS.z }, enemyam:Events(0)[1].DATA)
		end)

		it("tells a big damage to the units without weapons of an ally, within the window", function()
			world:place(10, "fusion", 2, LAND) -- 3300 metal, 500 hp
			world:place(11, "tank", 2, LAND)
			hit(11, 500)
			hit(10, 100) -- 660
			world.frame = 1000
			hit(10, 100) -- the window is over: 660 again
			assert.same({}, kinds(alliesam))

			world.frame = 1100
			hit(10, 100)
			assert.same({ "bigDamage" }, kinds(alliesam))
			local EVENT = alliesam:Events(0)[1]
			assert.same({ 2, "received", 1320 }, { EVENT.team, EVENT.DATA.direction, EVENT.DATA.metal })
			assert.equal("tank", EVENT.DATA.attacker) -- the type of the unit that hit last
		end)

		it("tells a big damage that we deal to an enemy", function()
			world:place(20, "fusion", ENEMY, LAND)
			world:place(21, "tank", 1, LAND)
			hit(20, 200, 21)

			assert.same({ "bigDamage" }, kinds(enemyam))
			assert.same({ ENEMY, "dealt" }, { enemyam:Events(0)[1].team, enemyam:Events(0)[1].DATA.direction })
			hit(20, 200, 21, nil, true) -- a paralysis
			assert.equal(1, #kinds(enemyam))
		end)
	end)
end)
