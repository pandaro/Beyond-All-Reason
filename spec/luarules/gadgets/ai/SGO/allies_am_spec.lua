---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, LAND, DEEP = SgoAlly.ENEMY_TEAM, SgoAlly.LAND, SgoAlly.DEEP
local gas = SgoAlly.gas

describe("SGO AlliesAM", function()
	local alliesam ---@type table
	local world ---@type table

	before_each(function()
		alliesam, world = SgoAlly.new("allies_am", "AlliesAM")
	end)

	local function round() -- a turn for each of teams 1 and 2
		alliesam:Update()
		alliesam:Update()
	end

	local function own(teamId, i)
		return world.grid:GetCell(i, alliesam.OWN[teamId])
	end

	local function ally(i)
		return world.grid:GetCell(i, alliesam.ALLY)
	end

	it("is an ally module named alliesam", function()
		assert.same({ "AlliesAM", "alliesam", "ally" }, { alliesam:Name(), alliesam:internalName(), alliesam:Scope() })
	end)

	it("counts armed and unarmed, mobile and immobile apart, by layer", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "con", 1, LAND)
		world:place(12, "plane", 1, LAND)
		world:place(13, "turret", 1, LAND)
		world:place(14, "lab", 1, LAND)
		world:place(15, "sub", 1, DEEP)
		round()

		local CELL = own(1, LAND)
		assert.same({ 100, 80, 0 }, gas(CELL.ARMED))
		assert.same({ 60, 0, 0 }, gas(CELL.UNARMED))
		assert.same({ 300, 0, 0 }, gas(CELL.TURRETS))
		assert.same({ 700, 0, 0 }, gas(CELL.BUILDINGS))
		assert.same({ 0, 0, 200 }, gas(own(1, DEEP).ARMED))
	end)

	it("knows an ally of the air: another team of the alliance with armed planes or a lab of planes", function()
		world:place(10, "plane", 1, LAND)
		world:place(11, "tank", 2, LAND)
		round()
		assert.is_false(alliesam:AirAlly(1)) -- a plane of the veh mtype
		assert.is_false(alliesam:AirAlly(2))
		world:place(12, "fighter", 1, LAND)
		round()
		assert.is_false(alliesam:AirAlly(1)) -- its own planes
		assert.is_true(alliesam:AirAlly(2))
		world.units[12] = nil
		world:place(13, "airlab", 2, LAND)
		round()
		assert.is_true(alliesam:AirAlly(1))
		assert.is_false(alliesam:AirAlly(2))
		world.units[13].nanoframe = true -- being built: not yet
		round()
		assert.is_false(alliesam:AirAlly(1))
	end)

	it("counts layer X by the water of the cell", function()
		world:place(10, "amphibious", 1, LAND)
		world:place(11, "amphibious", 1, DEEP)
		world:place(12, "mex", 1, DEEP)
		round()

		assert.same({ 150, 0, 0 }, gas(own(1, LAND).ARMED))
		assert.same({ 0, 0, 150 }, gas(own(1, DEEP).ARMED))
		assert.same({ 0, 0, 50 }, gas(own(1, DEEP).BUILDINGS))
	end)

	it("has OWN for every team of the alliance and ALLY for all of them, without the enemies", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "tank", 2, LAND)
		world:place(12, "con", 2, 5)
		world:place(13, "tank", ENEMY, LAND)
		round()

		assert.same({ 100, 0, 0 }, gas(own(1, LAND).ARMED))
		assert.same({ 100, 0, 0 }, gas(own(2, LAND).ARMED))
		assert.same({ 200, 0, 0 }, gas(ally(LAND).ARMED))
		assert.same({ 60, 0, 0 }, gas(ally(5).UNARMED))
		assert.is_nil(alliesam.OWN[ENEMY])
		assert.is_nil(own(1, 5))
	end)

	it("counts one team a turn, and ALLY changes when all of them are counted", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "tank", 2, LAND)
		alliesam:Update()
		assert.same({ 100, 0, 0 }, gas(own(1, LAND).ARMED))
		assert.is_nil(own(2, LAND))
		assert.is_nil(ally(LAND))

		alliesam:Update()
		assert.same({ 200, 0, 0 }, gas(ally(LAND).ARMED))

		world:place(11, "tank", 2, 5)
		alliesam:Update()
		assert.same({ 200, 0, 0 }, gas(ally(LAND).ARMED))
	end)

	it("starts again every round: a unit that moves or dies leaves nothing behind", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "tank", 2, LAND)
		round()
		world:place(10, "tank", 1, 5)
		world.units[11] = nil
		round()

		assert.is_nil(own(1, LAND))
		assert.is_nil(own(2, LAND))
		assert.same({ 5 }, alliesam.ALLY.LIST)
		assert.same({ 100, 0, 0 }, gas(ally(5).ARMED))
		round()
		assert.same({ 5 }, alliesam.ALLY.LIST)
		assert.same({ 100, 0, 0 }, gas(ally(5).ARMED))
	end)

	it("skips what is being built, the hats and what is out of the map", function()
		world:place(10, "lab", 1, LAND).nanoframe = true
		world:place(11, "hat", 1, LAND)
		world:place(12, "plane", 1, LAND).z = 5000
		round()

		assert.same({}, alliesam.OWN[1].LIST)
		assert.same({}, alliesam.ALLY.LIST)
	end)

	it("marks the cells in the order of the units", function()
		for unitID, i in ipairs({ 7, 3, 12, 3, 1 }) do
			world:place(unitID, "tank", unitID % 2 + 1, i)
		end
		round()

		assert.same({ 3, 7, 12, 1 }, alliesam.ALLY.LIST)
	end)

	describe("the turrets", function()
		local function roundCalls() -- what CoverAM was told in a round
			world.calls = {}
			round()
			return world.calls
		end

		it("tells CoverAM a turret of any team of the alliance once, when the round ends", function()
			world:place(10, "turret", 1, LAND)
			world:place(11, "flak", 2, 5)
			alliesam:Update()
			assert.same({}, world.calls)

			alliesam:Update()
			assert.same({ { "AddTurret", "flak", 5 }, { "AddTurret", "turret", LAND } }, world.calls)
			assert.same({}, roundCalls())
			assert.same({}, roundCalls())
		end)

		it("tells only the immobile armed ones that are built, in the map, and ours", function()
			for unitID, name in ipairs({ "tank", "con", "lab", "mex", "hat" }) do
				world:place(unitID, name, 1, LAND)
			end
			world:place(10, "turret", 1, LAND).nanoframe = true
			world:place(11, "turret", 1, LAND).x = -50
			world:place(12, "turret", ENEMY, LAND)
			assert.same({}, roundCalls())

			world.units[10].nanoframe = nil
			assert.same({ { "AddTurret", "turret", LAND } }, roundCalls())
		end)

		it("tells a turret that is gone at the end of the round, and forgets it", function()
			for unitID = 10, 13 do
				world:place(unitID, "turret", 1, unitID - 5)
			end
			round()
			world.units[11], world.units[13] = nil, nil

			assert.same({ { "RemoveTurret", "turret", 8 }, { "RemoveTurret", "turret", 6 } }, roundCalls())
			assert.equal(2, #alliesam.TURRET_LIST)
			assert.same({ true, false }, { alliesam.TURRETS[10] ~= nil, alliesam.TURRETS[11] ~= nil })
			assert.same({}, roundCalls())
		end)

		it("adds again a turret that comes back, and not one that changes team in the alliance", function()
			world:place(10, "turret", 1, LAND)
			world:place(11, "turret", 1, 5)
			round()
			world.units[10] = nil
			round()
			world:place(10, "turret", 1, LAND)
			world.units[11].team = 2

			assert.same({ { "AddTurret", "turret", LAND } }, roundCalls())
		end)

		it("takes another unit with the ID of a dead turret for another turret", function()
			world:place(10, "turret", 1, LAND)
			round()
			world:place(10, "flak", 1, LAND)
			assert.same({ { "AddTurret", "flak", LAND }, { "RemoveTurret", "turret", LAND } }, roundCalls())

			world:place(10, "flak", 1, 5)
			assert.same({ { "AddTurret", "flak", 5 }, { "RemoveTurret", "flak", LAND } }, roundCalls())
			assert.equal("flak", alliesam.TURRETS[10].UNIT.name)
			assert.same({}, roundCalls())
		end)
	end)

	it("draws only when asked, once a round", function()
		world:place(10, "tank", 1, LAND)
		round()
		assert.same({}, world.drawings)

		alliesam.drawDebug = true
		round()
		assert.same({ "EraseAll", 6 }, world.drawings[1])
		assert.equal(2, #world.drawings)
	end)

	describe("the players", function()
		local function kinds()
			local KINDS = {}
			for _, EVENT in ipairs((alliesam:Events(0))) do
				KINDS[#KINDS + 1] = EVENT.kind .. " " .. EVENT.team
			end
			return KINDS
		end

		it("follows the labs and the economy of the allies from their events", function()
			world:place(10, "lab", 2, LAND)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.lab, 2)
			alliesam:UnitBuilt(world:engineUnit(10), world.ids.lab, 2)
			world:place(11, "fusion", 1, LAND)
			alliesam:UnitCreated(world:engineUnit(11), world.ids.fusion, 1)
			world:place(12, "tank", ENEMY, LAND)
			alliesam:UnitCreated(world:engineUnit(12), world.ids.tank, ENEMY)

			assert.same({ "lab 2", "lab 2", "tier 1", "class 1", "eco 1" }, kinds())
			assert.same({ "finished", 1 }, { alliesam:Player(2).LABS.bot1.state, alliesam:Player(2).LABS.bot1.alive })
			assert.same({ 2, 1 }, { alliesam:Player(1).level, alliesam:Player(1).ECO.fusion })
			assert.is_nil(alliesam:Player(ENEMY))

			alliesam:UnitDead(world:engineUnit(11))
			assert.equal(0, alliesam:Player(1).ECO.fusion)
		end)

		local function build(unitID, name, team) -- created and finished
			world:place(unitID, name, team, LAND)
			alliesam:UnitCreated(world:engineUnit(unitID), world.ids[name], team)
			alliesam:UnitBuilt(world:engineUnit(unitID), world.ids[name], team)
		end

		local function tiers()
			local TIERS = {}
			for _, EVENT in ipairs((alliesam:Events(0))) do
				if EVENT.kind == "energyTier" then
					TIERS[#TIERS + 1] = EVENT.team .. ":" .. EVENT.DATA.tier
				end
			end
			return TIERS
		end

		it("puts every player in an absolute tier of its energy, that doubles from ENERGY_FIRST", function()
			build(10, "fusion", 1)
			build(11, "fusion", 2)
			build(12, "fusion", 2)
			build(13, "fusion", 2)

			assert.same({ 1, 3 }, { alliesam:EnergyTier(1), alliesam:EnergyTier(2) })
			assert.same({ 750, 2250 }, { alliesam:Player(1).energy, alliesam:Player(2).energy })
			assert.same({ "1:1", "2:1", "2:2", "2:3" }, tiers())

			alliesam:UnitDead(world:engineUnit(13))
			alliesam:UnitDead(world:engineUnit(12))
			alliesam:UnitDead(world:engineUnit(11))
			assert.same({ 1, 0 }, { alliesam:EnergyTier(1), alliesam:EnergyTier(2) })
			assert.same({ "2:2", "2:1", "2:0" }, { tiers()[5], tiers()[6], tiers()[7] })
		end)

		it("counts the tiers from 500, and compares no player in tier 0", function()
			local Players = world.env.Players
			assert.same({ 0, 1, 1, 2, 4, 5 }, {
				Players.TierOf(499),
				Players.TierOf(500),
				Players.TierOf(999),
				Players.TierOf(1000),
				Players.TierOf(4000),
				Players.TierOf(8000),
			})
			assert.same({ 2, -1 }, { Players.TierDifference(3, 1), Players.TierDifference(1, 2) })
			assert.is_nil(Players.TierDifference(0, 3))
			assert.is_nil(Players.TierDifference(3, 0))
		end)

		it("writes a line for every event only with the mod option sgo_event_lines", function()
			build(10, "lab", 1)
			assert.same({}, world.echoes)

			SgoAlly.MOD_OPTIONS = { sgo_event_lines = "1" }
			local loud, loudWorld = SgoAlly.new("allies_am", "AlliesAM")
			SgoAlly.MOD_OPTIONS = {}
			loudWorld:place(10, "lab", 1, LAND)
			loud:UnitCreated(loudWorld:engineUnit(10), loudWorld.ids.lab, 1)
			assert.matches("^%[SGO event%] lab team 1 ally=1 frame=0 ", loudWorld.echoes[1])
		end)

		it("reads the exact income and the metal held of every ally at its count", function()
			world.energy[1], world.energy[2] = 100, 300
			world.metal[1] = { 250, 1000 }
			round()
			assert.same({ 100, 300 }, { alliesam:Player(1).income, alliesam:Player(2).income })
			assert.same({ 0.25, 0 }, { alliesam:Player(1).metalHeld, alliesam:Player(2).metalHeld })
		end)

		it("tells where a unit of a new class is", function()
			world:place(10, "flak", 1, LAND)
			alliesam:UnitCreated(world:engineUnit(10), world.ids.flak, 1)

			local DATA = alliesam:Events(0)[1].DATA
			local POS = world.grid.CELLS[LAND].POS
			assert.same({ class = "antiair", name = "flak", x = POS.x, z = POS.z }, DATA)
		end)

		it("puts an enemy in a tier of the energy of its buildings seen", function()
			local enemyam = SgoAlly.add(world, "enemy_am", "EnemyAM")
			world:place(20, "fusion", ENEMY, LAND)
			enemyam:UnitEnteredLos(20, ENEMY, SgoAlly.ALLY, world.ids.fusion)

			assert.same({ 0, 1 }, { alliesam:EnergyTier(1), enemyam:EnergyTier(ENEMY) })
		end)
	end)
end)
