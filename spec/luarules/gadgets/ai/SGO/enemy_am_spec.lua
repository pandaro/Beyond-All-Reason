---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ALLY, ENEMY, GAIA, LAND, DEEP = SgoAlly.ALLY, SgoAlly.ENEMY_TEAM, SgoAlly.GAIA_TEAM, SgoAlly.LAND, SgoAlly.DEEP

describe("SGO EnemyAM", function()
	local enemyam ---@type table
	local world ---@type table

	before_each(function()
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM")
	end)

	-- events of the engine, for a unit put in the world before
	local function see(event, unitID)
		local unit = world.units[unitID]
		enemyam[event](enemyam, unitID, unit.team, ALLY, world.ids[unit.name])
	end

	local function seen(unitID, name, i, team)
		world:place(unitID, name, team or ENEMY, i)
		see("UnitEnteredLos", unitID)
	end

	local function onRadar(unitID, name, i, y)
		world:place(unitID, name, ENEMY, i, y)
		see("UnitEnteredRadar", unitID)
	end

	local function setOf(unitID)
		local data = enemyam.ENEMIES[unitID]
		return data and data.set
	end

	-- the metal of a kind in a cell, G, A and S, after a turn, as the drawing makes it
	local function mobile(kind, i)
		enemyam:Update()
		enemyam:mobileMetal()
		local CELL = enemyam.ENEMY_MOBILE:GetMarked(i)
		return CELL and SgoAlly.gas(CELL[kind]) or { 0, 0, 0 }
	end

	describe("the black box", function()
		local zone ---@type integer the zone of every place but the start of the team 1, in the zone 3

		before_each(function()
			world.env.DebugGM.BLACKBOX = true
			zone = 0
			world.ally.zonesgm = {
				ZoneOf = function(_, x)
					return x == -1 and 3 or zone
				end,
			}
			-- its start in the zone 3; what BuildersTM of team 1 tells SignalsAM: a builder
			world.ally.alliesam = { STARTS = { { x = -1, z = -1 } } }
			world.ally.signalsam:TeamBuilder(1, 30, true)
			world:place(30, "con", 1, DEEP)
		end)

		-- the territory of the team 1 (order 89): the cell LAND only, if ours
		local function territoryOf1(ours)
			local CODE, HELD = {}, {}
			for i = 1, world.grid.gridArea do
				CODE[i], HELD[i] = ours and i == LAND and 1 or 0, true
			end
			world.ally.controlam.LANE_CODE[1], world.ally.controlam.HELD = CODE, HELD
		end

		local function wheres()
			local WHERE = {}
			for _, line in ipairs(world.echoes) do
				WHERE[#WHERE + 1] = line:match("unit=(%d+) def=(%a+)") .. " " .. line:match("where=(%a+)")
			end
			return WHERE
		end

		it("writes a line intruder of an enemy seen in our territory, once, not of a plane", function()
			territoryOf1(true)
			seen(10, "tank", LAND)
			seen(11, "fighter", LAND)
			onRadar(12, "tank", LAND)
			see("UnitLeftLos", 10)
			see("UnitEnteredLos", 10)

			local POS = world.grid.CELLS[LAND].POS
			assert.equal(
				string.format("[SGO bb] 0 1 intruder unit=10 def=tank x=%d z=%d where=zone", POS.x, POS.z),
				world.echoes[1]
			)
			assert.equal(2, #world.echoes)
			assert.truthy(world.echoes[2]:find("unit=12 def=radar", 1, true))
		end)

		it(
			"finds the enemy that comes near a builder of ours, or in the base, at a look every BB_SCAN_FRAMES",
			function()
				world:place(40, "tank", SgoAlly.ENEMY_TEAM2, LAND) -- never seen; without it its team is dead (teamdead)
				seen(10, "tank", LAND)
				seen(11, "tank", LAND)
				assert.same({}, world.echoes)

				world:place(10, "tank", ENEMY, DEEP)
				enemyam:Update()
				zone = 3
				world.frame = 29
				enemyam:Update()
				assert.same({ "10 builder" }, wheres())

				world.frame = 30
				enemyam:Update()
				assert.same({ "10 builder", "11 base" }, wheres())
			end
		)

		it("writes a line response once, at the first hit of ours, and forgets a dead intruder", function()
			zone = 3
			seen(10, "tank", LAND)
			world.frame = 100
			enemyam:BBResponse(10, world.DEFS[world.ids.tank])
			enemyam:BBResponse(10, world.DEFS[world.ids.tank])
			assert.equal("[SGO bb] 100 1 response unit=10 def=tank frames=100 by=damage", world.echoes[2])
			assert.equal(2, #world.echoes)

			enemyam:UnitDead(world:engineUnit(10))
			assert.is_nil(enemyam.INTRUDED[1][10])
		end)

		it("writes nothing with the black box off, nor looks for intruders (the hunt is gone, order 23)", function()
			world.env.DebugGM.BLACKBOX = false
			zone = 3
			world.frame = 60
			seen(10, "tank", LAND)
			enemyam:Update()

			assert.same({}, world.echoes)
			assert.is_nil(enemyam.INTRUDED[1] and enemyam.INTRUDED[1][10])
		end)
	end)

	it("is an ally module named enemyam", function()
		assert.same({ "EnemyAM", "enemyam", "ally" }, { enemyam:Name(), enemyam:internalName(), enemyam:Scope() })
	end)

	describe("sets", function()
		it("puts a mobile enemy in the los, and forgets it when it leaves the los off radar", function()
			seen(10, "tank", LAND)
			assert.equal("los", setOf(10))
			assert.equal("tank", enemyam.ENEMIES[10].UNIT.name)

			see("UnitLeftLos", 10)

			assert.is_nil(setOf(10))
			assert.same({}, enemyam.LIST)
		end)

		it("keeps a dot of the radar without its type, and forgets it off radar", function()
			onRadar(10, "tank", LAND)
			assert.equal("radar", setOf(10))
			assert.is_nil(enemyam.ENEMIES[10].UNIT)

			see("UnitLeftRadar", 10)

			assert.is_nil(setOf(10))
		end)

		it("has a unit in one set, whatever the order of the events", function()
			onRadar(10, "tank", LAND)
			see("UnitEnteredLos", 10)
			seen(11, "tank", LAND)
			see("UnitEnteredRadar", 11)

			assert.same({ "los", "los", 2 }, { setOf(10), setOf(11), #enemyam.LIST })

			see("UnitLeftRadar", 11) -- the los still sees it
			assert.equal("los", setOf(11))

			see("UnitLeftLos", 11) -- no ghost: it left the radar before
			assert.is_nil(setOf(11))
		end)

		it("makes a ghost of its type of a unit that leaves the los on radar", function()
			seen(10, "tank", LAND)
			see("UnitEnteredRadar", 10)
			see("UnitLeftLos", 10)

			assert.equal("ghost", setOf(10))
			assert.equal("tank", enemyam.ENEMIES[10].UNIT.name)

			see("UnitLeftRadar", 10)
			assert.is_nil(setOf(10))

			see("UnitEnteredRadar", 10) -- out of the pile: a ghost of its type again
			assert.equal("ghost", setOf(10))
			assert.equal("tank", enemyam.ENEMIES[10].UNIT.name)
		end)

		it("takes a ghost back in the los", function()
			onRadar(10, "tank", LAND)
			see("UnitEnteredLos", 10)
			see("UnitLeftLos", 10)
			see("UnitEnteredLos", 10)

			assert.same({ "los", 1 }, { setOf(10), #enemyam.LIST })
		end)

		it("forgets a dead unit in every set, its radar too", function()
			seen(10, "tank", LAND)
			onRadar(11, "tank", LAND)
			seen(12, "tank", LAND)
			see("UnitEnteredRadar", 12)
			see("UnitLeftLos", 12)
			for unitID = 10, 12 do
				enemyam:UnitDead(world:engineUnit(unitID))
			end
			assert.same({}, enemyam.LIST)
			assert.same({}, enemyam.ENEMIES)

			seen(12, "tank", LAND) -- a new unit with the ID of the dead
			see("UnitLeftLos", 12)
			assert.is_nil(setOf(12))
		end)

		it("takes no unit of ours, of gaia, or that is dying", function()
			seen(10, "tank", LAND, 1)
			seen(11, "turret", LAND, 2)
			seen(12, "tank", LAND, GAIA)
			world:place(13, "turret", ENEMY, LAND).dead = true
			see("UnitEnteredLos", 13)
			see("UnitEnteredRadar", 13)

			assert.same({}, enemyam.LIST)
			assert.same({}, enemyam.ENEMY_STATIC.LIST)
		end)

		it("keeps the places of the others when one leaves", function()
			for unitID = 10, 14 do
				seen(unitID, "tank", LAND)
			end
			see("UnitLeftLos", 11)
			see("UnitLeftLos", 14)

			local ids = {}
			for n, data in ipairs(enemyam.LIST) do
				ids[n] = data.id
				assert.equal(n, data.place)
			end
			assert.same({ 10, 13, 12 }, ids)
		end)
	end)

	describe("ENEMY_STATIC", function()
		it("keeps a building with its place and metal", function()
			seen(20, "turret", LAND)
			seen(22, "lab", LAND)
			seen(21, "flak", LAND)
			local CELL = enemyam.ENEMY_STATIC:GetMarked(LAND)

			assert.equal(1400, CELL.metal)
			assert.same({ x = 128, y = 10, z = 128 }, CELL.BUILDINGS[1].POS)
			assert.equal(CELL.BUILDINGS[1], enemyam.STATICS[20])
			assert.same({}, enemyam.LIST)
		end)

		it("BuildingOn: a building seen under a footprint, as the square of its longer side, until it dies", function()
			world.DEFS[world.ids.lab].xsize, world.DEFS[world.ids.lab].zsize = 6, 4 -- 24 elmos from the middle
			seen(22, "lab", LAND) -- at 128, 128
			assert.is_nil(enemyam:BuildingOn(128, 128 + 32, 8, 8))
			assert.equal(22, enemyam:BuildingOn(128, 128 + 31, 8, 8).id)
			assert.equal(22, enemyam:BuildingOn(128 + 31, 128, 8, 8).id)
			enemyam:UnitDead(world:engineUnit(22))
			assert.is_nil(enemyam:BuildingOn(128, 128, 8, 8))
		end)

		it("adds a building once, and it stays out of sight and off radar", function()
			seen(20, "turret", LAND)
			see("UnitEnteredRadar", 20)
			see("UnitLeftLos", 20)
			see("UnitLeftRadar", 20)
			see("UnitEnteredRadar", 20)
			assert.is_nil(setOf(20))
			see("UnitEnteredLos", 20)
			enemyam:Update()

			assert.equal(300, enemyam.ENEMY_STATIC:GetMarked(LAND).metal)
			assert.same({}, enemyam.LIST)
		end)

		it("knows a dot of the radar as a building only once it is seen", function()
			onRadar(20, "turret", LAND)
			assert.equal("radar", setOf(20))

			see("UnitEnteredLos", 20)

			assert.is_nil(setOf(20))
			assert.same({ LAND }, enemyam.ENEMY_STATIC.LIST)
		end)

		it("drops a dead building, and its metal", function()
			seen(20, "turret", LAND)
			seen(21, "flak", LAND)
			seen(22, "lab", LAND)
			enemyam:UnitDead(world:engineUnit(21))
			local CELL = enemyam.ENEMY_STATIC:GetMarked(LAND)

			assert.same({ 1000, 2 }, { CELL.metal, #CELL.BUILDINGS })

			enemyam:UnitDead(world:engineUnit(22))
			assert.same({ 300, 1 }, { CELL.metal, #CELL.BUILDINGS })

			enemyam:UnitDead(world:engineUnit(20))
			assert.is_nil(enemyam.ENEMY_STATIC:GetMarked(LAND))
			assert.same({}, enemyam.STATICS)
			seen(23, "mex", LAND) -- the cell starts empty
			assert.same({ 50, 1 }, { CELL.metal, #CELL.BUILDINGS })
		end)

		it("counts the armed buildings that come and go, once each (order 136)", function()
			seen(20, "turret", LAND)
			see("UnitEnteredLos", 20)
			seen(21, "mex", LAND)
			assert.equal(1, enemyam.towerChanges)
			enemyam:UnitDead(world:engineUnit(21))
			enemyam:UnitDead(world:engineUnit(20))
			assert.equal(2, enemyam.towerChanges)
		end)

		it("has a building of layer X by the water of its cell", function()
			seen(20, "mex", LAND)
			seen(21, "mex", DEEP)
			seen(22, "mex", SgoAlly.SHALLOW)

			local STATICS = enemyam.STATICS
			assert.same({ "G", "S", "G" }, { STATICS[20].layer, STATICS[21].layer, STATICS[22].layer })
		end)

		it("tells the threat every building once when it comes, and when it dies", function()
			for _, method in ipairs({ "AddStaticThreat", "RemoveStaticThreat" }) do
				enemyam[method] = function(_, BUILDING)
					world.calls[#world.calls + 1] = { method, BUILDING.UNIT.name, BUILDING.INDEX }
				end
			end
			seen(20, "turret", LAND)
			seen(21, "lab", 5)
			see("UnitEnteredRadar", 20)
			see("UnitLeftLos", 20)
			see("UnitEnteredLos", 20)
			seen(10, "tank", LAND)
			seen(22, "hat", LAND)
			assert.same({ { "AddStaticThreat", "turret", LAND }, { "AddStaticThreat", "lab", 5 } }, world.calls)

			world.calls = {}
			for _, unitID in ipairs({ 20, 10, 22, 20 }) do
				enemyam:UnitDead(world:engineUnit(unitID))
			end
			assert.same({ { "RemoveStaticThreat", "turret", LAND } }, world.calls)
		end)

		it("does not count a hat, seen or on radar after", function()
			seen(20, "hat", LAND)
			see("UnitEnteredRadar", 20)
			enemyam:Update()

			assert.same({}, enemyam.ENEMY_STATIC.LIST)
			assert.same({}, enemyam.MOBILE_CELLS.LIST)

			onRadar(21, "hat", LAND)
			enemyam:Update()
			assert.equal(LAND, enemyam.ENEMIES[21].INDEX)
			see("UnitEnteredLos", 21)
			enemyam:Update()
			assert.is_nil(enemyam.ENEMIES[21].INDEX)
		end)
	end)

	describe("UNKNOWN_STATIC", function()
		-- the unit IDs in the list, after a turn
		local function unknown()
			enemyam:Update()
			local ids = {}
			for n, data in ipairs(enemyam.UNKNOWN_STATIC) do
				ids[n] = data.id
				assert.equal(n, data.unknownPlace)
			end
			return ids
		end

		it("keeps a dot that never moved, out of ENEMY_MOBILE", function()
			world.frame = 1800
			onRadar(10, "turret", LAND)
			onRadar(11, "tank", 5)
			world.units[11].speed = 0.1

			assert.same({ 11, 10 }, unknown())
			assert.same({ 0, 0, 0 }, mobile("UNKNOWN", LAND))
			assert.same({}, enemyam.MOBILE_CELLS.LIST)
			local data = enemyam.UNKNOWN_STATIC[2]
			assert.same({ LAND, 128, 128 }, { data.INDEX, data.x, data.z })
			assert.equal(2, #enemyam.LIST) -- it stays an enemy on radar: the threat counts it

			world.frame = 9000
			assert.same({ 11, 10 }, unknown())
		end)

		it("makes a dot mobile as soon as it moves, for ever", function()
			onRadar(10, "tank", LAND)
			world.units[10].speed = 0
			assert.same({ 10 }, unknown())

			world.units[10].speed = 0.11
			assert.same({}, unknown())
			assert.same({ 120, 0, 0 }, mobile("UNKNOWN", LAND))

			world.units[10].speed = 0
			assert.same({}, unknown())
			see("UnitLeftRadar", 10)
			see("UnitEnteredRadar", 10)
			assert.same({}, unknown())
			assert.same({ 120, 0, 0 }, mobile("UNKNOWN", LAND))

			enemyam:UnitDead(world:engineUnit(10))
			onRadar(10, "turret", LAND) -- a new unit with the ID of the dead
			world.units[10].speed = 0
			assert.same({ 10 }, unknown())
		end)

		it("is never a dot in the air, not even after it lands", function()
			onRadar(10, "plane", LAND)
			world.units[10].speed = 0
			world.units[10].y = world.ground + 100
			assert.same({}, unknown())
			assert.same({ 0, 120, 0 }, mobile("UNKNOWN", LAND))

			world.units[10].y = world.ground
			assert.same({}, unknown())
			assert.same({ 120, 0, 0 }, mobile("UNKNOWN", LAND))
		end)

		it("takes out a dot that takes off", function()
			onRadar(10, "plane", LAND)
			world.units[10].speed = 0
			assert.same({ 10 }, unknown())
			world.units[10].y = world.ground + 100
			assert.same({}, unknown())
		end)

		it("takes a unit seen in los back from the pile as a ghost of its type, not a dot", function()
			seen(10, "tank", LAND)
			see("UnitLeftLos", 10)
			see("UnitEnteredRadar", 10)
			world.units[10].speed = 0

			assert.same({}, unknown())
			assert.same({ 0, 0, 0 }, mobile("UNKNOWN", LAND))
			assert.same({ 100, 0, 0 }, mobile("ARMED", LAND))
		end)

		it("forgets a dot that is seen, dead, off radar or out of the map", function()
			for unitID = 10, 15 do
				onRadar(unitID, unitID == 11 and "tank" or "turret", LAND)
				world.units[unitID].speed = 0
			end
			assert.same({ 15, 14, 13, 12, 11, 10 }, unknown())

			see("UnitEnteredLos", 10)
			see("UnitEnteredLos", 11)
			enemyam:UnitDead(world:engineUnit(12))
			see("UnitLeftRadar", 13)
			world.units[14].x = -50
			assert.same({ 15 }, unknown())
			assert.same({ LAND }, enemyam.ENEMY_STATIC.LIST)

			world.units[14].x = 128
			assert.same({ 15, 14 }, unknown())
		end)

		it("gives another version only when the immobile enemies change", function()
			local version = enemyam.staticVersion
			local function changed()
				enemyam:Update()
				local old = version
				version = enemyam.staticVersion
				return version ~= old
			end

			seen(10, "tank", LAND)
			onRadar(11, "tank", LAND)
			assert.is_false(changed())
			seen(20, "turret", LAND)
			assert.is_true(changed())
			see("UnitLeftLos", 20)
			see("UnitEnteredLos", 20)
			assert.is_false(changed())
			onRadar(21, "turret", 5)
			assert.is_true(changed())
			assert.is_false(changed())
			world:place(21, "turret", ENEMY, 6)
			assert.is_true(changed())
			see("UnitLeftRadar", 21)
			assert.is_true(changed())
			enemyam:UnitDead(world:engineUnit(10))
			assert.is_false(changed())
			enemyam:UnitDead(world:engineUnit(20))
			assert.is_true(changed())
			assert.is_false(changed())
		end)
	end)

	-- order 124 (pandaro)
	it("an enemy of level 3 seen once is a fact for the rest of the match", function()
		world.DEFS[world.ids.tank2].techLevel = 3
		seen(10, "bot2", LAND)
		enemyam:Update()
		assert.same({ 2, false }, { enemyam:ArmyLevel(), enemyam:T3Seen() })
		seen(11, "tank2", LAND)
		enemyam:Update()
		assert.same({ 3, true }, { enemyam:ArmyLevel(), enemyam:T3Seen() })
		enemyam:UnitDead(world:engineUnit(11))
		enemyam:Update()
		assert.same({ 2, true }, { enemyam:ArmyLevel(), enemyam:T3Seen() })
	end)

	-- order 143: of the metal of the army that appeared, the part known already
	describe("Certainty", function()
		local function counts()
			local E = enemyam
			return { E.reappeared, E.appeared, E.appearedNew, E.returns, E.returnedUnits }
		end

		it("is 0 while nothing appeared, and with new ones alone", function()
			assert.equal(0, enemyam:Certainty())
			seen(10, "tank", LAND) -- 100
			see("UnitEnteredLos", 10) -- once
			assert.equal(0, enemyam:Certainty())
			assert.same({ 0, 100, 1, 0, 0 }, counts())
		end)

		it("rises when one lost is seen again, or comes back on the radar, once", function()
			seen(10, "tank", LAND)
			see("UnitLeftLos", 10)
			see("UnitEnteredLos", 10)
			assert.equal(1 / 2, enemyam:Certainty())
			see("UnitLeftLos", 10)
			see("UnitEnteredRadar", 10)
			see("UnitEnteredLos", 10)
			see("UnitLeftLos", 10) -- still on the radar: a ghost
			see("UnitEnteredLos", 10)
			assert.equal(2 / 3, enemyam:Certainty())
			assert.same({ 200, 300, 1, 2, 1 }, counts())
		end)

		it("rises when one lost hits us from out of the sight", function()
			seen(10, "tank", LAND)
			see("UnitLeftLos", 10)
			enemyam:UnknownHit(10, ENEMY, world.ids.tank, 1, 0, 0)
			assert.equal(1 / 2, enemyam:Certainty())
		end)

		it("counts a dot of the radar when its type is known, as new", function()
			onRadar(10, "tank", LAND)
			assert.same({ 0, 0, 0, 0, 0 }, counts())
			see("UnitEnteredLos", 10)
			assert.same({ 0, 100, 1, 0, 0 }, counts())
		end)

		it("does not change with one that dies in the memory", function()
			seen(10, "tank", LAND)
			see("UnitLeftLos", 10)
			enemyam:UnitDead(world:engineUnit(10))
			assert.same({ 0, 100, 1, 0, 0 }, counts())
		end)

		it("counts no commander, no builder and no building", function()
			for unitID, name in pairs({ [10] = "commander", [11] = "con", [12] = "turret" }) do
				seen(unitID, name, LAND)
				see("UnitLeftLos", unitID)
				see("UnitEnteredLos", unitID)
			end
			assert.same({ 0, 0, 0, 0, 0 }, counts())
		end)
	end)

	-- order 125: before the next turn of the module
	describe("an enemy remembered that is found again has its place at once", function()
		local cases = {
			{ "in the los", "los", "UnitEnteredLos" },
			{ "on the radar", "ghost", "UnitEnteredRadar" },
			{ "when it hits us", "hit" },
		}
		for _, case in ipairs(cases) do
			it(case[1] .. ", the one where it is, not the one remembered", function()
				seen(10, "tank", LAND)
				enemyam:Update()
				see("UnitLeftLos", 10)
				assert.is_not_nil(enemyam.MEMORY[10])
				local POS = world.grid.CELLS[5].POS
				world:place(10, "tank", ENEMY, 5)
				if case[3] then
					see(case[3], 10)
				else
					enemyam:UnknownHit(10, ENEMY, world.ids.tank, 1, 0, 0)
				end

				local data = enemyam.ENEMIES[10]
				assert.same({ case[2], 5, POS.x, POS.z, "G" }, { data.set, data.INDEX, data.x, data.z, data.layer })
				assert.is_true(enemyam:MobileMayFire(POS.x, POS.z))
			end)
		end
	end)

	describe("an enemy that hit us out of the los and the radar", function()
		local function hitBy(unitID, name, i, team) -- it is at i when it hits a unit of our team 1
			world:place(unitID, name, team or ENEMY, i)
			enemyam:UnknownHit(unitID, team or ENEMY, world.ids[name], 1, 0, 0)
		end

		it("is an enemy with its ID, its type and the place it hit from", function()
			hitBy(40, "tank", LAND)
			assert.same({ "hit", "tank", 1 }, { setOf(40), enemyam.ENEMIES[40].UNIT.name, #enemyam.LIST })
			assert.same({ 100, 0, 0 }, mobile("ARMED", LAND))
			assert.equal(100, enemyam:ArmyMetal())
		end)

		it("is one enemy for every hit of the same unit, and moves to the place of the last one", function()
			hitBy(40, "tank", LAND)
			hitBy(40, "tank", 2)
			assert.equal(1, #enemyam.LIST)
			assert.same({ 100, 0, 0 }, mobile("ARMED", 2))
			assert.same({ 0, 0, 0 }, mobile("ARMED", LAND))
		end)

		it("stays where it hit from, and not where it goes", function()
			hitBy(40, "tank", LAND)
			world:place(40, "tank", ENEMY, 2)
			assert.same({ 100, 0, 0 }, mobile("ARMED", LAND))
		end)

		it("goes, mobile, at the first turn without a hit", function()
			hitBy(40, "tank", LAND)
			enemyam:Update()
			assert.equal("hit", setOf(40))
			enemyam:Update()
			assert.same({ nil, 0, 100 }, { setOf(40), #enemyam.LIST, (enemyam:PileMetal()) }) -- known: in the pile
		end)

		it("stays as long as it hits again every turn, however far apart the hits are", function()
			for turn = 1, 20 do
				world.frame = turn * 400
				hitBy(40, "tank", LAND)
				world.frame = turn * 400 + 399
				enemyam:Update()
				assert.equal("hit", setOf(40))
			end
		end)

		it("is forgotten, not of the army, at the first turn without a hit", function()
			hitBy(43, "commander", LAND)
			enemyam:Update()
			assert.equal("hit", setOf(43))
			enemyam:Update()
			assert.same({ nil, nil, 0 }, { setOf(43), enemyam.MEMORY[43], #enemyam.LIST })
		end)

		-- order 124: its explosion, or its last shot, comes after its UnitDead
		for _, case in ipairs({ { "a mobile unit", "tank" }, { "a tower", "turret" } }) do
			it("is not put among the enemies once dead: " .. case[1], function()
				world.env.DebugGM.BLACKBOX = true
				seen(40, case[2], LAND)
				enemyam:UnitDead(world:engineUnit(40))
				world.units[40].dead = true -- the engine has it still
				enemyam:UnknownHit(40, ENEMY, world.ids[case[2]], 1, 0, 0)
				enemyam:Update()
				enemyam:Update()
				assert.same({ nil, nil, nil }, { setOf(40), enemyam.STATICS[40], enemyam.MEMORY[40] })
				assert.same({ 0, 0 }, { #enemyam.LIST, (enemyam:PileMetal()) })
				assert.is_nil(enemyam.ENEMY_STATIC:GetMarked(LAND))
				for _, line in ipairs(world.echoes) do
					assert.is_nil(line:find(" hitenemy ", 1, true))
				end
			end)
		end

		it("has one line hitenemy, also when it hits again from the memory", function()
			world.env.DebugGM.BLACKBOX = true
			hitBy(40, "tank", LAND)
			enemyam:Update()
			enemyam:Update()
			assert.is_not_nil(enemyam.MEMORY[40])
			hitBy(40, "tank", LAND)
			assert.equal("hit", setOf(40))
			local lines = 0
			for _, line in ipairs(world.echoes) do
				lines = lines + (line:find(" hitenemy ", 1, true) and 1 or 0)
			end
			assert.equal(1, lines)
		end)

		it("is in the memory at the first turn without a hit, in the cell of its last hit, until seen", function()
			hitBy(40, "tank", LAND)
			world:place(40, "tank", ENEMY, 2) -- it went away
			enemyam:Update()
			enemyam:Update()
			assert.same({ LAND, { 40 } }, { enemyam.MEMORY[40].INDEX, enemyam.MEMORY_CELLS:Get(LAND).IDS })
			assert.same({ LAND }, enemyam.MEMORY_CELLS.LIST)
			see("UnitEnteredLos", 40)
			assert.same({ "los", {}, 0 }, { setOf(40), enemyam.MEMORY_CELLS.LIST, (enemyam:PileMetal()) })
			assert.is_nil(enemyam.MEMORY[40])
		end)

		it("in the memory: PileMetal as the pile, the cell to explore, still seen (order 85)", function()
			local scoutedam = world.ally.scoutedam
			local looked = 0
			world.inLos = function() -- the last cell is not in sight, the others are
				looked = looked + 1
				return looked < world.grid.gridArea
			end
			world.frame = 6000
			scoutedam:Update()
			local mean = math.floor(6000 * (world.grid.gridArea - 1) / world.grid.gridArea)
			assert.is_true(mean < 6000)
			world.inLos = function()
				return false
			end
			world.frame = 9000
			hitBy(40, "tank", LAND)
			enemyam:Update()
			world.frame = 9300
			enemyam:Update()
			assert.same({ 100, 1 }, { enemyam:PileMetal() })
			assert.same({ 9300 - mean, true, 3300 }, { scoutedam:Age(LAND), scoutedam:Seen(LAND), scoutedam:Age(2) })
			assert.equal(3300, scoutedam:SeenAge(LAND)) -- what we know of it is not older (order 95)
		end)

		it("stays, a building, until it dies", function()
			hitBy(41, "turret", LAND)
			assert.same({ nil, "turret" }, { setOf(41), enemyam.STATICS[41].UNIT.name })
			world.frame = 100000
			enemyam:Update()
			assert.is_not_nil(enemyam.STATICS[41])
			enemyam:UnitDead(world:engineUnit(41))
			assert.is_nil(enemyam.STATICS[41])
		end)

		it("is the same enemy in the los and on the radar, and nothing new from a unit seen", function()
			hitBy(40, "tank", LAND)
			see("UnitEnteredRadar", 40)
			assert.same({ "ghost", "tank", 1 }, { setOf(40), enemyam.ENEMIES[40].UNIT.name, #enemyam.LIST })
			see("UnitEnteredLos", 40)
			assert.same({ "los", 1 }, { setOf(40), #enemyam.LIST })
			hitBy(40, "tank", 2)
			assert.equal("los", setOf(40))
			seen(42, "tank", LAND)
			hitBy(42, "tank", 2)
			assert.equal("los", setOf(42))
		end)

		-- order 125: a dot of the radar never seen
		it("a dot that hits us is a ghost of its type, remembered off radar", function()
			onRadar(40, "tank", LAND)
			enemyam:Update()
			hitBy(40, "tank", LAND)
			assert.same({ "ghost", "tank", 1 }, { setOf(40), enemyam.ENEMIES[40].UNIT.name, #enemyam.LIST })
			assert.same({ 0, 0, 0 }, mobile("UNKNOWN", LAND))
			assert.same({ 100, 0, 0 }, mobile("ARMED", LAND))
			assert.is_nil(enemyam.PLAYERS[ENEMY].HITS[world.ids.tank]) -- unknownHit is of one off radar
			see("UnitLeftRadar", 40)
			assert.equal("tank", enemyam.MEMORY[40].UNIT.name)
		end)

		it("a dot that hits us and is a building goes from the mobile ones to the buildings, until it dies", function()
			onRadar(41, "turret", LAND)
			world.units[41].speed = 0
			enemyam:Update()
			assert.equal(1, #enemyam.UNKNOWN_STATIC)
			hitBy(41, "turret", LAND)
			assert.same({ nil, 0, 0 }, { setOf(41), #enemyam.LIST, #enemyam.UNKNOWN_STATIC })
			assert.equal("turret", enemyam.STATICS[41].UNIT.name)
			see("UnitLeftRadar", 41)
			assert.equal(300, enemyam.ENEMY_STATIC:GetMarked(LAND).metal)
			enemyam:UnitDead(world:engineUnit(41))
			assert.is_nil(enemyam.STATICS[41])
		end)
	end)

	describe("ENEMY_MOBILE", function()
		it("is made only while the drawing is on (order 128)", function()
			seen(10, "tank", LAND)
			enemyam:Update()
			assert.same({ {}, { LAND } }, { enemyam.ENEMY_MOBILE.LIST, enemyam.MOBILE_CELLS.LIST })
		end)

		it("counts the units in los by what they are and their layer", function()
			seen(10, "tank", LAND)
			seen(11, "con", LAND)
			seen(12, "plane", LAND)
			seen(13, "sub", DEEP)

			assert.same({ 100, 80, 0 }, mobile("ARMED", LAND))
			assert.same({ 60, 0, 0 }, mobile("UNARMED", LAND))
			assert.same({ 0, 0, 200 }, mobile("ARMED", DEEP))
			assert.same({ 0, 0, 0 }, mobile("UNKNOWN", LAND))
		end)

		it("sums the army of the enemy known, without the commanders, and the part of it in the air", function()
			seen(10, "tank", LAND)
			seen(11, "con", LAND) -- unarmed
			seen(12, "plane", LAND)
			seen(13, "commander", LAND)
			onRadar(14, "plane", LAND, 61) -- a dot that flies, the average of the tank and the plane: 90
			enemyam:Update()
			assert.same({ 100 + 80 + 90, 80 + 90 }, { enemyam:ArmyMetal(), enemyam:AirMetal() })
			see("UnitLeftLos", 12)
			enemyam:Update()
			assert.same({ 100 + 90, 90 }, { enemyam:ArmyMetal(), enemyam:AirMetal() }) -- the plane is remembered
		end)

		it("GunshipMetal: gunships, bombers, armed drones; no fighter, scout, air builder, unarmed drone", function()
			seen(10, "gunship", LAND)
			seen(11, "bomber", LAND)
			seen(12, "fighter", LAND)
			seen(13, "airscout", LAND)
			seen(14, "aircon", LAND)
			seen(16, "drone", LAND) -- D95-35
			onRadar(15, "plane", LAND, 61) -- a dot: its type is not known
			enemyam:Update()
			assert.equal(150 + 140 + 20, enemyam:GunshipMetal())
			enemyam:UnitDead(world:engineUnit(10))
			enemyam:Update()
			assert.equal(140 + 20, enemyam:GunshipMetal())
			local DRONE = world.DEFS[world.ids.drone]
			DRONE.DPS = { G = 0, A = 0, S = 0 }
			enemyam:Update()
			assert.equal(140, enemyam:GunshipMetal())
		end)

		it("puts the army that left the los and the radar in the pile, in no cell, until seen again or dead", function()
			seen(10, "tank", LAND)
			seen(11, "con", LAND) -- unarmed: not of the army
			enemyam:Update()
			see("UnitLeftLos", 10)
			see("UnitLeftLos", 11)
			enemyam:Update()
			assert.same({ 0, 100, 1 }, { enemyam:ArmyMetal(), enemyam:PileMetal() })
			assert.equal(100, enemyam:KnownMetal())
			assert.same({ 0, 0, 0 }, mobile("ARMED", LAND))
			world.frame = 5400 * 7 -- it does not fade
			enemyam:Update()
			assert.same({ 100, 1 }, { enemyam:PileMetal() })
			see("UnitEnteredLos", 10) -- seen again: in its cell, out of the pile
			enemyam:Update()
			assert.same({ 100, 0, 0 }, { enemyam:ArmyMetal(), enemyam:PileMetal() })
			assert.equal(100, enemyam:KnownMetal())
			see("UnitLeftLos", 10)
			enemyam:Update()
			assert.same({ 100, 1 }, { enemyam:PileMetal() })
			enemyam:UnitDead(world:engineUnit(10))
			enemyam:Update()
			assert.same({ 0, 0 }, { enemyam:PileMetal() })
		end)

		it("puts in the pile the army that left anywhere, and not a dot of the radar never seen", function()
			world.territories["G " .. LAND] = "enemy"
			seen(10, "tank", LAND)
			enemyam:Update()
			see("UnitLeftLos", 10)
			onRadar(14, "plane", LAND, 61)
			enemyam:Update()
			see("UnitLeftRadar", 14)
			enemyam:Update()
			assert.same({ 100, 1 }, { enemyam:PileMetal() })
		end)

		it("counts a unit of layer X by the water of its cell", function()
			seen(10, "amphibious", LAND)
			seen(11, "amphibious", DEEP)

			assert.same({ 150, 0, 0 }, mobile("ARMED", LAND))
			assert.same({ 0, 0, 150 }, mobile("ARMED", DEEP))
		end)

		it("counts a ghost as what it is, and a dot of the radar once, as unknown", function()
			world.frame = 1800
			seen(10, "tank", LAND)
			see("UnitEnteredRadar", 10)
			see("UnitLeftLos", 10)
			onRadar(11, "tank", LAND)

			assert.same({ 100, 0, 0 }, mobile("ARMED", LAND))
			assert.same({ 0, 0, 0 }, mobile("UNARMED", LAND))
			assert.same({ 100, 0, 0 }, mobile("UNKNOWN", LAND))
		end)

		it("takes the layer of a dot of the radar from its height, over the ground or the water", function()
			onRadar(10, "plane", LAND, 61)
			onRadar(11, "tank", 2, 60)
			onRadar(12, "sub", DEEP, -16)
			onRadar(13, "tank", 11, -15)
			assert.same({ 0, 120, 0 }, mobile("UNKNOWN", LAND))
			assert.same({ 120, 0, 0 }, mobile("UNKNOWN", 2))
			assert.same({ 0, 0, 120 }, mobile("UNKNOWN", DEEP))
			assert.same({ 120, 0, 0 }, mobile("UNKNOWN", 11))

			world.ground = -100
			world.units[10].y = 51
			world.units[11].y = 50
			assert.same({ 0, 120, 0 }, mobile("UNKNOWN", LAND))
			assert.same({ 120, 0, 0 }, mobile("UNKNOWN", 2))
		end)

		it("keeps the cell of every unit it counted, and the layer of a dot of the radar", function()
			seen(10, "tank", LAND)
			onRadar(11, "plane", 5, 61)
			seen(12, "hat", LAND)
			assert.is_nil(enemyam.ENEMIES[11].INDEX)
			assert.is_nil(enemyam.ENEMIES[12].INDEX)
			enemyam:Update()
			local ENEMIES = enemyam.ENEMIES
			assert.same({ LAND, 5 }, { ENEMIES[10].INDEX, ENEMIES[11].INDEX })
			assert.same({ "G", "A" }, { ENEMIES[10].layer, ENEMIES[11].layer })
			assert.same({ 128, 128 }, { ENEMIES[10].x, ENEMIES[10].z })
			assert.is_nil(ENEMIES[12].INDEX)

			world:place(10, "tank", ENEMY, 7)
			world.units[11].x = -50
			enemyam:Update()
			assert.equal(7, ENEMIES[10].INDEX)
			assert.is_nil(ENEMIES[11].INDEX)
		end)

		it("starts again every turn: a unit that moves leaves nothing behind", function()
			seen(10, "tank", LAND)
			enemyam:Update()
			world:place(10, "tank", ENEMY, 5)

			assert.same({ 0, 0, 0 }, mobile("ARMED", LAND))
			assert.same({ 100, 0, 0 }, mobile("ARMED", 5))
			assert.same({ 5 }, enemyam.MOBILE_CELLS.LIST)
		end)

		it("forgets a unit the engine does not have any more, and skips one out of the map", function()
			for unitID = 10, 13 do
				seen(unitID, "tank", LAND)
			end
			world.units[11] = nil
			world.units[13] = nil
			world.units[12].x = -50

			assert.same({ 100, 0, 0 }, mobile("ARMED", LAND))
			assert.same({ "los", "los" }, { setOf(10), setOf(12) })
			assert.equal(2, #enemyam.LIST)
		end)

		it("marks the cells in the same order for the same events", function()
			local function play()
				enemyam, world = SgoAlly.new("enemy_am", "EnemyAM")
				for unitID = 12, 1, -1 do
					seen(unitID, "tank", unitID)
				end
				see("UnitLeftLos", 4)
				seen(30, "turret", 7)
				seen(31, "turret", 3)
				enemyam:Update()
				return { enemyam.MOBILE_CELLS.LIST, enemyam.ENEMY_STATIC.LIST }
			end

			local lists = play()
			assert.same({ { 2, 3, 1, 5, 6, 7, 8, 9, 10, 11, 12 }, { 7, 3 } }, lists)
			assert.same(lists, play())
		end)
	end)

	describe("what the military reads (SGO 3, task 3.4)", function()
		it("Where, Alive: of the engine, now", function()
			seen(10, "tank", LAND)
			local unit = world.units[10]
			assert.same({ unit.x, unit.z, true }, {
				select(1, enemyam:Where(10)),
				select(2, enemyam:Where(10)),
				enemyam:Alive(10),
			})
			unit.dead = true
			assert.is_false(enemyam:Alive(10))
		end)

		it("PlaceOf: now, where it hit from, or remembered; nil if dead, seen empty or not known", function()
			local function place(unitID)
				return { enemyam:PlaceOf(unitID) }
			end
			local HERE, THERE = world.grid.CELLS[LAND].POS, world.grid.CELLS[2].POS
			assert.same({}, place(10))
			seen(10, "tank", LAND)
			world:place(10, "tank", ENEMY, 2)
			assert.same({ THERE.x, THERE.z, false }, place(10))
			onRadar(11, "tank", LAND)
			assert.same({ HERE.x, HERE.z, false }, place(11))
			seen(20, "turret", LAND)
			assert.same({ HERE.x, HERE.z, false }, place(20))
			world:place(40, "tank", ENEMY, LAND)
			enemyam:UnknownHit(40, ENEMY, world.ids.tank, 1, 0, 0)
			world:place(40, "tank", ENEMY, 2) -- it went away: not known
			assert.same({ HERE.x, HERE.z, false }, place(40))
			see("UnitLeftLos", 10)
			assert.same({ THERE.x, THERE.z, true }, place(10))
			enemyam.MEMORY[10].out = true
			assert.same({}, place(10))
			enemyam:UnitDead(world:engineUnit(20))
			assert.same({}, place(20))
		end)

		-- order 142 (pandaro)
		it("CommanderAt: seen, a ghost, remembered out of the army; nil if never seen, seen empty or dead", function()
			local HERE, THERE = world.grid.CELLS[LAND].POS, world.grid.CELLS[2].POS
			local function place()
				return { enemyam:CommanderAt(10) }
			end
			onRadar(10, "commander", LAND)
			assert.same({}, place()) -- a dot
			see("UnitEnteredLos", 10)
			assert.same({ HERE.x, HERE.z, false }, place())
			assert.is_true(enemyam:InLos(10))
			see("UnitLeftLos", 10)
			world:place(10, "commander", ENEMY, 2)
			assert.same({ THERE.x, THERE.z, false }, place()) -- on the radar
			assert.is_false(enemyam:InLos(10))
			see("UnitLeftRadar", 10)
			world:place(10, "commander", ENEMY, LAND)
			assert.same({ THERE.x, THERE.z, true }, place())
			assert.same({ 0, 0, nil }, { enemyam:PileMetal(), select(2, enemyam:PileMetal()), enemyam.MEMORY[10] })
			assert.same({}, { enemyam:PlaceOf(10) })
			see("UnitEnteredRadar", 10)
			assert.same({ HERE.x, HERE.z, false }, place()) -- found again: a ghost, of its type
			assert.is_nil(enemyam.COMMANDERS_GONE[10])
			see("UnitLeftRadar", 10)
			world.inLos = function()
				return true
			end
			enemyam:Update()
			assert.same({}, place())
			world.inLos = function()
				return false
			end
			enemyam:Update()
			assert.same({}, place()) -- not back when that place is out of sight again
			see("UnitEnteredLos", 10)
			see("UnitLeftLos", 10)
			see("UnitEnteredLos", 10)
			enemyam:UnitDead(world:engineUnit(10))
			assert.same({}, place())
		end)

		it("the commanders alive and at the start, by the events; a decoy, or one of ours, is not one", function()
			local function born(unitID, name, team)
				world:place(unitID, name, team, LAND)
				enemyam:UnitCreated(world:engineUnit(unitID), world.ids[name], team)
			end
			world.DEFS[world.ids.fighter].category = "decoy"
			born(10, "commander", ENEMY)
			born(11, "commander", SgoAlly.ENEMY_TEAM2)
			born(12, "commander", 1)
			born(13, "fighter", ENEMY)
			enemyam:Update()
			assert.same({ 2, 2 }, { enemyam.commandersAlive, enemyam.commandersStart })
			assert.same({ [10] = ENEMY, [11] = SgoAlly.ENEMY_TEAM2 }, enemyam.COMMANDERS)
			world.frame = 500
			enemyam:UnitDead(world:engineUnit(11))
			enemyam:UnitDead(world:engineUnit(11))
			enemyam:UnitDead(world:engineUnit(13))
			enemyam:Update()
			assert.same({ 1, 2 }, { enemyam.commandersAlive, enemyam.commandersStart })
			assert.same({ { id = 11, team = SgoAlly.ENEMY_TEAM2, frame = 500 } }, enemyam.FALLEN)
		end)

		it("Health: of an enemy in our sight, nil out of it", function()
			seen(10, "tank", LAND)
			world.units[10].health = 40
			assert.equal(40, enemyam:Health(10))
			world.units[10].hidden = true
			assert.is_nil(enemyam:Health(10))
		end)

		it("MayBeNear: by the place at the last turn and the road of a turn, 500; true if it is not known", function()
			local ENEMY = { x = 1000, z = 100 }
			assert.is_true(enemyam:MayBeNear(ENEMY, 900, 100, 250))
			assert.is_true(enemyam:MayBeNear(ENEMY, 250, 100, 250)) -- 750 away: the reach and the road
			assert.is_false(enemyam:MayBeNear(ENEMY, 249, 100, 250))
			ENEMY.hitX = 1 -- its place is the one of its hit, that may be older
			assert.is_true(enemyam:MayBeNear(ENEMY, 249, 100, 250))
			assert.is_true(enemyam:MayBeNear({}, 249, 100, 250)) -- no turn since it was seen
		end)

		it("InSight: the enemies in the los with their unit and place, once a frame, again after a change", function()
			seen(10, "tank", LAND)
			seen(11, "plane", LAND)
			onRadar(12, "tank", LAND)
			assert.equal(2, enemyam:InSight())
			assert.same({ 10, "plane" }, { enemyam.SIGHT[1].id, enemyam.SIGHT[2].UNIT.name })
			local reads = world.positionReads[10]
			assert.equal(2, enemyam:InSight())
			assert.equal(reads, world.positionReads[10]) -- the same frame: not read again
			seen(13, "con", LAND)
			assert.equal(3, enemyam:InSight())
			enemyam:UnitLeftLos(11)
			assert.equal(2, enemyam:InSight())
			world.units[10].x = world.units[10].x + 50
			world.frame = world.frame + 1
			enemyam:InSight()
			assert.equal(world.units[10].x, enemyam.SIGHT[1].x)
		end)

		it(
			"Antiair: its buildings, and its mobile antiair remembered halving every AA_MEMORY_HALF until dead",
			function()
				world.DEFS[world.ids.tank].RANGE = { G = 0, A = 300, S = 0, W = 0 } -- 100 metal
				seen(20, "flak", LAND) -- 400
				assert.equal(400, enemyam:Antiair())
				seen(10, "tank", LAND)
				assert.equal(500, enemyam:Antiair())
				enemyam:UnitLeftLos(10)
				world.frame = world.frame + 5400
				assert.equal(450, enemyam:Antiair())
				world.units[10].dead = true
				world.frame = world.frame + 1
				assert.equal(400, enemyam:Antiair())
				assert.is_nil(enemyam.AA_SEEN[10])
			end
		)
	end)

	describe("the threat of the air (order 77)", function()
		it("is seen with the first enemy that flies in the los, once", function()
			assert.is_nil(enemyam:AirThreat())
			seen(10, "tank", LAND)
			assert.is_nil(enemyam:AirThreat())
			world.frame = 300
			seen(11, "fighter", LAND)
			world.frame = 600
			seen(12, "airlab", LAND)
			assert.same({ 300, "plane" }, { enemyam:AirThreat() })
		end)

		it("is seen with a lab that makes planes, not with another lab", function()
			seen(20, "lab", LAND)
			assert.is_nil(enemyam:AirThreat())
			world.frame = 900
			seen(21, "airlab", LAND)
			assert.same({ 900, "lab" }, { enemyam:AirThreat() })
		end)

		-- order 95, D95-35: the drone counts for the mobile antiair
		it("is not seen with a drone, a plane after it is", function()
			seen(10, "drone", LAND)
			enemyam:Update()
			assert.is_nil(enemyam:AirThreat())
			assert.equal(20, enemyam:GunshipMetal())
			world.frame = 300
			seen(11, "fighter", LAND)
			assert.same({ 300, "plane" }, { enemyam:AirThreat() })
		end)

		it("is not seen with a dot of the radar that flies", function()
			world.frame = 120
			onRadar(11, "tank", 5, world.ground + 100)
			enemyam:Update()
			assert.is_nil(enemyam:AirThreat())
			world.frame = 300
			seen(12, "airlab", LAND)
			assert.same({ 300, "lab" }, { enemyam:AirThreat() })
			world.frame = 600
			seen(13, "fighter", LAND)
			assert.same({ 300, "lab" }, { enemyam:AirThreat() })
		end)

		it("is not seen with a unit of ours", function()
			seen(10, "fighter", LAND, ALLY)
			assert.is_nil(enemyam:AirThreat())
		end)
	end)

	it("draws only when asked, a cell for every marked cell", function()
		seen(10, "tank", LAND)
		seen(20, "turret", DEEP)
		onRadar(21, "turret", 5)
		enemyam:Update()
		assert.same({}, world.drawings)

		enemyam.drawDebug = true
		enemyam:Update()
		assert.same({ "EraseAll", 3 }, world.drawings[1])
		assert.equal(4, #world.drawings)
		assert.same({ x = 768, z = 512 }, world.drawings[2][2])
	end)

	-- order 102, pandaro
	it("Base: the middle by metal of the unarmed buildings known, and the start till its place is seen", function()
		local START, seeing = { x = 100, z = 100 }, false
		enemyam.STARTS[ENEMY] = START
		world.inLos = function(x)
			return seeing and x == START.x
		end
		enemyam:Update()
		assert.same({ 100, 100 }, { enemyam:Base(ENEMY) }) -- nothing known
		local LAB, MEX = world.grid.CELLS[LAND].POS, world.grid.CELLS[LAND + 2].POS
		local function middle(start) -- a lab of 700, an extractor of 50; the start as a commander
			local sum = 750 + start
			local x = (LAB.x * 700 + MEX.x * 50 + START.x * start) / sum
			local z = (LAB.z * 700 + MEX.z * 50 + START.z * start) / sum
			local baseX, baseZ = enemyam:Base(ENEMY)
			assert.near(x, baseX, 1e-6)
			assert.near(z, baseZ, 1e-6)
		end
		seen(10, "lab", LAND)
		seen(11, "mex", LAND + 2)
		seen(12, "turret", LAND + 3) -- it shoots
		seen(13, "tank", LAND + 3) -- it moves
		seen(14, "lab", LAND + 3, SgoAlly.ENEMY_TEAM2) -- of another team
		middle(2700)
		seeing = true
		enemyam:Update()
		middle(0) -- its place seen, for good
		seeing = false
		enemyam:Update()
		middle(0)
		world.units[10].dead = true
		enemyam:removeStatic(10)
		assert.same({ MEX.x, MEX.z }, { enemyam:Base(ENEMY) })
		enemyam:removeStatic(11)
		assert.same({ 100, 100 }, { enemyam:Base(ENEMY) }) -- none again
		enemyam.STARTS[ENEMY] = nil
		assert.is_nil(enemyam:Base(ENEMY))
	end)

	it("ClosestBase: the base closest to a point, of the teams alive, and its distance squared (order 95)", function()
		enemyam.STARTS = { [ENEMY] = { x = 100, z = 100 }, [SgoAlly.ENEMY_TEAM2] = { x = 900, z = 100 } }
		enemyam.BASES = {}
		assert.same({ 100, 100, 300 ^ 2 + 40 ^ 2 }, { enemyam:ClosestBase(400, 140) })
		assert.same({ 900, 100, 200 ^ 2 }, { enemyam:ClosestBase(700, 100) })
		enemyam.DEAD = { [ENEMY] = true }
		assert.same({ 900, 100, 500 ^ 2 + 40 ^ 2 }, { enemyam:ClosestBase(400, 140) })
		enemyam.DEAD[SgoAlly.ENEMY_TEAM2] = true
		assert.is_nil(enemyam:ClosestBase(400, 140))
		enemyam.STARTS, enemyam.DEAD = {}, {}
		assert.is_nil(enemyam:ClosestBase(400, 140))
	end)

	-- order 95: without a unit alive; pandaro, 24 December: without a mobile unit, builder or army, nor a lab
	it("an enemy team is dead without a mobile unit nor a lab, whether we saw it or not", function()
		world.env.DebugGM.BLACKBOX = true
		world:place(20, "tank", ENEMY, LAND) -- never seen; the other enemy team has only a tower and an extractor
		world:place(22, "turret", SgoAlly.ENEMY_TEAM2, LAND)
		world:place(23, "mex", SgoAlly.ENEMY_TEAM2, LAND)
		world.frame = 1 -- from the first turn
		enemyam:Update()
		enemyam:Update()
		assert.same({ [SgoAlly.ENEMY_TEAM2] = true }, enemyam.DEAD)
		world.units[20] = nil
		enemyam:Update()
		assert.same({ [ENEMY] = true, [SgoAlly.ENEMY_TEAM2] = true }, enemyam.DEAD)
		world:place(21, "mex", ENEMY, LAND) -- a building that is no lab: still dead
		enemyam:Update()
		assert.same({ [ENEMY] = true, [SgoAlly.ENEMY_TEAM2] = true }, enemyam.DEAD)
		world:place(24, "lab", ENEMY, LAND)
		enemyam:Update()
		assert.same({ [SgoAlly.ENEMY_TEAM2] = true }, enemyam.DEAD)
		local LINES = {}
		for _, line in ipairs(world.echoes) do
			LINES[#LINES + 1] = string.find(line, " teamdead ", 1, true) and line or nil
		end
		assert.same({
			"[SGO bb] 1 3 teamdead dead=1 ally=1",
			"[SGO bb] 1 0 teamdead dead=1 ally=1",
			"[SGO bb] 1 0 teamdead dead=0 ally=1",
		}, LINES)
	end)

	describe("the players", function()
		before_each(function()
			world.env.DebugGM.LINES.event = true
		end)

		local function kinds(from) -- the kinds of the events after the first from, in a row
			local KINDS = {}
			for n, EVENT in ipairs(SgoAlly.events(world)) do
				if n > (from or 0) then
					KINDS[#KINDS + 1] = EVENT.kind
				end
			end
			return KINDS
		end

		local function last()
			local EVENTS = SgoAlly.events(world)
			return EVENTS[#EVENTS].text
		end

		it("knows whether the commander and a lab of a team were seen", function()
			assert.same({ false, false }, { enemyam:Sighted(ENEMY) })
			seen(10, "commander", LAND)
			assert.same({ true, false }, { enemyam:Sighted(ENEMY) })
			seen(11, "shipyard", DEEP)
			assert.same({ true, true }, { enemyam:Sighted(ENEMY) })
		end)

		it("knows the part of the commanders and labs of the teams alive that were seen", function()
			enemyam.ENEMY_LIST, enemyam.DEAD = { ENEMY }, {}
			assert.equal(0, enemyam:SightedShare())
			seen(10, "commander", LAND)
			assert.equal(0.5, enemyam:SightedShare())
			enemyam.ENEMY_LIST = { ENEMY, SgoAlly.ENEMY_TEAM2 }
			assert.equal(0.25, enemyam:SightedShare())
			enemyam.DEAD = { [SgoAlly.ENEMY_TEAM2] = true }
			assert.equal(0.5, enemyam:SightedShare()) -- a dead team does not count
			seen(11, "shipyard", DEEP)
			assert.equal(1, enemyam:SightedShare())
			enemyam.DEAD = { [ENEMY] = true, [SgoAlly.ENEMY_TEAM2] = true }
			assert.equal(1, enemyam:SightedShare()) -- no team left to see
		end)

		it("has a card for every enemy team, none for gaia", function()
			assert.equal(ENEMY, enemyam:Player(ENEMY).team)
			assert.is_nil(enemyam:Player(GAIA))
			assert.is_nil(enemyam:Player(1))
		end)

		it("deduces the lab that makes a unit seen, once", function()
			seen(10, "ship", DEEP)
			seen(11, "ship", DEEP)

			local LAB = enemyam:Player(ENEMY).LABS.naval1
			assert.same({ "naval", 1, "deduced", 0 }, { LAB.kind, LAB.level, LAB.state, LAB.alive })
			assert.same({ "class", "lab" }, kinds())
			assert.equal("kind=naval level=1 name=ship state=deduced", last())
		end)

		it("deduces no lab from a unit of another side: resurrected or taken", function()
			world.DEFS[world.ids.ship].side = "cor" -- the enemy plays armada
			seen(10, "ship", DEEP)

			assert.is_nil(enemyam:Player(ENEMY).LABS.naval1)
			assert.same({ "class" }, kinds())
		end)

		it("deduces no lab from a unit of its side resurrected, or given by another team", function()
			world:place(10, "ship", ENEMY, DEEP).RULES = { resurrected = 1 }
			see("UnitEnteredLos", 10)
			assert.is_nil(enemyam:Player(ENEMY).LABS.naval1)

			world.frame = 300
			world:place(11, "ship", ENEMY, DEEP)
			enemyam:UnitCreated(world:engineUnit(11), world.ids.ship, ENEMY) -- finished: from another team
			enemyam:UnitDead(world:engineUnit(10))
			see("UnitEnteredLos", 11)
			assert.is_nil(enemyam:Player(ENEMY).LABS.naval1)

			world:place(12, "ship", ENEMY, DEEP).nanoframe = true
			enemyam:UnitCreated(world:engineUnit(12), world.ids.ship, ENEMY) -- a nanoframe: from a lab
			world.units[12].nanoframe = false
			see("UnitEnteredLos", 12)
			assert.equal("deduced", enemyam:Player(ENEMY).LABS.naval1.state)
		end)

		it("sees a lab started, then finished in the los, and forgets it when it dies", function()
			world:place(10, "shipyard", ENEMY, DEEP).nanoframe = true
			see("UnitEnteredLos", 10)
			assert.same({ "started", 1 }, { enemyam:Player(ENEMY).LABS.naval1.state, #kinds() })

			world.units[10].nanoframe = false
			enemyam:UnitBuilt(world:engineUnit(10), world.ids.shipyard, ENEMY)
			assert.same(
				{ "finished", "kind=naval level=1 state=finished" },
				{ enemyam:Player(ENEMY).LABS.naval1.state, last() }
			)

			enemyam:UnitDead(world:engineUnit(10))
			assert.same(
				{ "finished", 0 },
				{ enemyam:Player(ENEMY).LABS.naval1.state, enemyam:Player(ENEMY).LABS.naval1.alive }
			)
		end)

		it("does not see a lab finish out of the los", function()
			world:place(10, "shipyard", ENEMY, DEEP).nanoframe = true
			see("UnitEnteredLos", 10)
			world.units[10].hidden = true
			enemyam:UnitBuilt(world:engineUnit(10), world.ids.shipyard, ENEMY)

			assert.equal("started", enemyam:Player(ENEMY).LABS.naval1.state)
		end)

		it("knows a big project from its fields, and counts it while it lives", function()
			seen(10, "silo", LAND)

			assert.same({ "tier", "class", "bigProject", "bigProject" }, kinds())
			assert.matches("^kind=nuke name=silo state=finished ", last())
			assert.same({ 1, 1 }, { enemyam:Player(ENEMY).bigProjects, enemyam:Player(ENEMY).BIG.nuke })

			enemyam:UnitDead(world:engineUnit(10))
			assert.same({ 0, 0 }, { enemyam:Player(ENEMY).bigProjects, enemyam:Player(ENEMY).BIG.nuke })
		end)

		it("tells the first level 2 and each class once", function()
			seen(10, "fusion", LAND)
			seen(11, "fusion", LAND)

			assert.same({ "tier", "class", "eco", "energyTier", "energyTier" }, kinds())
			assert.same({ 2, 2 }, { enemyam:Player(ENEMY).level, enemyam:Player(ENEMY).ECO.fusion })
			assert.equal(2, enemyam:Player(ENEMY).energyTier) -- 1500 energy
			assert.equal(1500, enemyam:Player(ENEMY).energy)
		end)

		it("tells a concentration of the economy in a zone, and again when it grows enough", function()
			world.ally.zonesgm = {
				ZoneAt = function()
					return 7
				end,
			}
			for unitID = 10, 13 do
				seen(unitID, "mex", LAND) -- 50 metal each
			end

			seen(20, "fusion", LAND)
			seen(21, "fusion", LAND)
			seen(22, "fusion", LAND)

			local told = {}
			for _, EVENT in ipairs(SgoAlly.events(world)) do
				if EVENT.kind == "ecoCluster" then
					told[#told + 1] = EVENT.text:match("^metal=%d+ state=%a+")
				end
			end
			assert.same({ "metal=3500 state=new", "metal=6800 state=grown" }, told)

			for unitID = 20, 22 do
				enemyam:UnitDead(world:engineUnit(unitID))
			end
			assert.equal(200, enemyam.ZONE_ECO[7].metal) -- the extractors left
		end)

		it("tells a hit from an enemy neither in the los nor on radar, once for every type of a team", function()
			world:place(30, "ship", ENEMY, DEEP)
			world:place(31, "ship", ENEMY, DEEP)
			enemyam:UnknownHit(30, ENEMY, world.ids.ship)
			enemyam:UnknownHit(31, ENEMY, world.ids.ship)

			assert.same({ "unknownHit", "class", "lab" }, kinds())
			assert.equal("level=1 name=ship", SgoAlly.events(world)[1].text)

			seen(32, "tank", LAND)
			enemyam:UnknownHit(32, ENEMY, world.ids.tank)
			onRadar(33, "tank", LAND)
			enemyam:UnknownHit(33, ENEMY, world.ids.tank)
			assert.equal(0, #kinds(4))

			world:place(34, "tank", ENEMY, LAND)
			enemyam:UnknownHit(34, ENEMY, world.ids.tank)
			assert.same({ "unknownHit" }, kinds(4))
		end)

		it("tells which team an unknown enemy hit and where, and puts its new classes there", function()
			world:place(30, "flak", ENEMY, DEEP)
			enemyam:UnknownHit(30, ENEMY, world.ids.flak, 1, 100, 200)

			assert.same({ "unknownHit", "class" }, kinds())
			assert.equal("hit=1 level=1 name=flak x=100 z=200", SgoAlly.events(world)[1].text)
			assert.equal("class=antiair name=flak x=100 z=200", last())
		end)

		it("gives no class of the sea to a building in the water", function()
			world.DEFS[world.ids.torpedoes].mtype = "sub"
			seen(10, "torpedoes", DEEP)
			assert.same({}, enemyam:Player(ENEMY).CLASSES)
		end)

	end)

	describe("the dots of the radar", function()
		local TEAM_B = SgoAlly.ENEMY_TEAM2

		-- the metal of the dot unitID of team, moving on the radar in the cell i, after a turn
		local function dot(unitID, team, i, y)
			world:place(unitID, "tank", team, i, y)
			see("UnitEnteredRadar", unitID)
			enemyam:Update()
			return (enemyam:DotWorth(enemyam.ENEMIES[unitID]))
		end

		it("is worth DOT_METAL while no armed mobile unit of its team is known, at any frame", function()
			assert.equal(120, dot(10, ENEMY, LAND))
			world.frame = 54000
			assert.equal(120, dot(11, ENEMY, LAND))
			assert.same({ 240, 240 }, { enemyam:ArmyMetal(), enemyam.dotMetal })
		end)

		it("is worth the average of the armed mobile units of its team known: seen, that hit us, remembered", function()
			seen(20, "tank", LAND)
			seen(21, "hover", LAND)
			seen(22, "bot2", LAND)
			seen(23, "con", LAND) -- unarmed
			seen(24, "commander", LAND)
			seen(26, "turret", LAND)
			world:place(25, "tank", ENEMY, LAND)
			enemyam:UnknownHit(25, ENEMY, world.ids.tank) -- it hit us
			enemyam:UnknownHit(25, ENEMY, world.ids.tank)
			local average = (100 + 120 + 250 + 100) / 4

			assert.equal(average, dot(10, ENEMY, LAND))
			assert.equal(120, dot(11, TEAM_B, LAND))
			assert.equal(average, dot(12, ENEMY, LAND, 61)) -- it flies
			assert.equal(average, dot(13, ENEMY, SgoAlly.DEEP, -16)) -- under the water
			see("UnitLeftLos", 22) -- remembered
			world.inLos = function() -- its last place seen empty: alive still
				return true
			end
			assert.equal(average, dot(14, ENEMY, LAND))
			assert.equal(2, enemyam.memoryOut) -- the bot, and the tank that hit us and did not hit again
		end)

		it(
			"follows the units of its team that live: the dead count no more, and none left is DOT_METAL again",
			function()
				seen(20, "tank", LAND)
				seen(21, "tank2", LAND)
				assert.equal(250, dot(10, ENEMY, LAND))
				enemyam:UnitDead(world:engineUnit(20))
				enemyam:Update()
				assert.equal(400, (enemyam:DotWorth(enemyam.ENEMIES[10])))
				see("UnitLeftLos", 21)
				enemyam:UnitDead(world:engineUnit(21)) -- dead out of sight
				enemyam:Update()
				assert.equal(120, (enemyam:DotWorth(enemyam.ENEMIES[10])))
			end
		)

		it(
			"has the average of the longest ranges of the same units too; 600 while none is known (order 143)",
			function()
				dot(10, ENEMY, LAND)
				assert.same({ 120, 600 }, { enemyam:DotWorth(enemyam.ENEMIES[10]) })
				seen(20, "tank", LAND)
				seen(21, "ship", SgoAlly.DEEP)
				enemyam:Update()
				assert.same({ 350, 500 }, { enemyam:DotWorth(enemyam.ENEMIES[10]) })
			end
		)

		describe("that never moved (order 143)", function()
			before_each(function()
				local TURRET = world.DEFS[world.ids.turret]
				TURRET.category, TURRET.metalCost, TURRET.RANGE = "turret", 90, { G = 500, A = 0, S = 0, W = 500 }
				world.ally.armygm.UNITS.armllt = { metalCost = 85, RANGE = { G = 430 } }
				world.ally.armygm.UNITS.corllt = { metalCost = 80, RANGE = { G = 435 } }
				seen(20, "tank2", LAND) -- the list of the other ones
				onRadar(10, "turret", LAND)
				enemyam:Update()
				assert.equal(10, enemyam.UNKNOWN_STATIC[1].id)
			end)

			local function worth()
				return { enemyam:DotWorth(enemyam.ENEMIES[10]) }
			end

			it("is a light tower while no building of its team is seen", function()
				assert.same({ 85, 430 }, worth())
				seen(21, "turret", LAND, TEAM_B)
				assert.same({ 85, 430 }, worth())
			end)

			it(
				"is the average of the buildings: who does not fire has metal 0, the range is of the guns alone",
				function()
					seen(21, "mex", LAND)
					seen(22, "fusion", LAND)
					assert.same({ 0, 0 }, worth())
					seen(23, "turret", LAND)
					see("UnitEnteredLos", 23) -- once
					assert.same({ 30, 500 }, worth())
					enemyam:UnitDead(world:engineUnit(22))
					assert.same({ 45, 500 }, worth())
					enemyam:UnitDead(world:engineUnit(23))
					assert.same({ 0, 0 }, worth())
					enemyam:UnitDead(world:engineUnit(21))
					assert.same({ 85, 430 }, worth())
				end
			)

			it("is on the other list once it moves", function()
				seen(21, "turret", LAND)
				assert.same({ 90, 500 }, worth())
				world.units[10].speed = 1
				enemyam:Update()
				assert.same({ 400, 300 }, worth())
			end)

			it("writes a line dotseen when it is seen first, with what it was worth and what it is", function()
				world.env.DebugGM.BLACKBOX = true
				seen(21, "mex", LAND)
				seen(22, "turret", LAND)
				world.echoes = {}
				see("UnitEnteredLos", 10)
				see("UnitEnteredLos", 10)
				local LINES = {}
				for _, line in ipairs(world.echoes) do
					LINES[#LINES + 1] = line:match("dotseen.*")
				end
				assert.same({
					"dotseen unit=10 def=turret cat=turret by=los metal=45 range=500 truemetal=90 truerange=500 fires=yes"
						.. " buildings=2 guns=1",
				}, LINES)
			end)
		end)

		it("writes a line enemy every minute for the teams of SGO", function()
			world.env.DebugGM.BLACKBOX = true
			world:place(40, "tank", SgoAlly.ENEMY_TEAM2, LAND) -- never seen; without it its team is dead (teamdead)
			seen(20, "tank2", LAND)
			seen(21, "tank", LAND)
			world:place(10, "tank", ENEMY, LAND)
			see("UnitEnteredRadar", 10)
			enemyam:Update()
			assert.same({}, world.echoes)
			world.frame = 1800
			enemyam:Update()
			local text = "dots=1 dot_metal=250 known=500 army=750 pile=0 pile_metal=0 memory_ground=0 memory_out=0"
			assert.equal("[SGO bb] 1800 1 enemy " .. text, world.echoes[1])
			world.frame = 3599
			enemyam:Update()
			assert.equal(1, #world.echoes)
		end)
	end)
end)
