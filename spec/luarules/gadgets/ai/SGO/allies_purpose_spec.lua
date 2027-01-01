---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local LAND = SgoAlly.LAND

describe("SGO AlliesAM: the units by purpose", function()
	local alliesam ---@type table
	local world ---@type table
	local ids ---@type table<string, integer>

	before_each(function()
		alliesam, world = SgoAlly.new("allies_am", "AlliesAM")
		world.env.VFS.Include("luarules/gadgets/ai/SGO/lots_gm.lua")
		ids = world.ids
	end)

	-- the unit goes in a lab of the team: AlliesAM hears it first, then LabsTM of the team tells the purpose
	local function created(unitID, name, team, purpose)
		world:place(unitID, name, team, LAND).nanoframe = true
		alliesam:UnitCreated(world:engineUnit(unitID), ids[name], team)
		if purpose then
			alliesam:SetPurpose(team, unitID, ids[name], purpose)
		end
	end

	-- the unit is dead: AlliesAM hears it first, then every team of SGO
	local function dead(unitID)
		alliesam:UnitDead(world:engineUnit(unitID))
		alliesam:PurposeGone(1, unitID)
		alliesam:PurposeGone(2, unitID)
		world.units[unitID] = nil
	end

	it("has the purpose on the card, until its team tells it is dead", function()
		created(10, "tank", 1, "army")
		created(11, "con", 1)
		local CARD = alliesam:Unit(10)
		assert.same({ "army", 1 }, { CARD.purpose, CARD.purposeTeam })
		assert.equal("army", alliesam:PurposeOfUnit(1, 10))
		assert.is_nil(alliesam:PurposeOfUnit(2, 10))
		assert.is_nil(alliesam:PurposeOfUnit(1, 11))
		assert.is_nil(alliesam:PurposeOfUnit(1, 99))
		alliesam:UnitDead(world:engineUnit(10))
		assert.equal("army", alliesam:PurposeOfUnit(1, 10)) -- LabsTM did not hear of it yet
		assert.same({ 1, 100 }, { alliesam:Alive(1, "army") })
		alliesam:PurposeGone(2, 10) -- it dies for every AI: not of this team
		assert.same({ 1, 100 }, { alliesam:Alive(1, "army") })
		alliesam:PurposeGone(1, 10)
		assert.is_nil(alliesam:PurposeOfUnit(1, 10))
		assert.same({ 0, 0 }, { alliesam:Alive(1, "army") })
		alliesam:PurposeGone(1, 10) -- once
		assert.same({ 0, 0 }, { alliesam:Alive(1, "army") })
	end)

	it("counts the builders and the units that fight by kind, the rez by network, each team apart", function()
		created(10, "armck", 1, "builder")
		created(11, "bot2", 1, "army")
		created(12, "armck", 1, "rez")
		created(13, "armck", 2, "builder")
		assert.same({ 1, 110 }, { alliesam:Alive(1, "builder") })
		assert.same({ 1, 0 }, { alliesam:Builders(1, "bot1"), alliesam:Builders(1, "bot2") })
		assert.same({ 0, 1 }, { alliesam:Fighters(1, "bot1"), alliesam:Fighters(1, "bot2") })
		assert.same({ 1, 0 }, { alliesam:Rez(1, "bot"), alliesam:Rez(1, "veh") })
		assert.same({ 1, 0, 0 }, {
			alliesam:Builders(2, "bot1"),
			alliesam:Fighters(2, "bot2"),
			alliesam:Rez(2, "bot"),
		})
		dead(10)
		dead(11)
		dead(12)
		assert.same({ 0, 0, 0, 1 }, {
			alliesam:Builders(1, "bot1"),
			alliesam:Fighters(1, "bot2"),
			alliesam:Rez(1, "bot"),
			alliesam:Builders(2, "bot1"),
		})
	end)

	it("counts a unit of the army made for a lot of scouts as a scout, and not as army", function()
		created(10, "bot2", 1, "scout")
		created(11, "airscout", 1, "scout")
		assert.same({ 2, 280 }, { alliesam:Alive(1, "scout") })
		assert.same(
			{ 1, 1, 0 },
			{ alliesam:Scouts(1, "ground"), alliesam:Scouts(1, "air"), alliesam:Scouts(1, "radar") }
		)
		assert.equal(1, alliesam:Fighters(1, "bot2"))
		assert.same({ 0, 0 }, { alliesam:ArmyMetal(1, ids.bot2) })
		dead(10)
		assert.same({ 0, 1 }, { alliesam:Scouts(1, "ground"), alliesam:Scouts(1, "air") })
	end)

	it("has the metal of the army by unit and in all, of its antiair and of its planes", function()
		created(10, "bot2", 1, "army")
		created(11, "bot2", 1, "army")
		created(12, "bomber", 1, "army")
		created(13, "gunship", 1, "army")
		world.DEFS[ids.bomber].DPS = { G = 10 }
		assert.same({ 500, 790 }, { alliesam:ArmyMetal(1, ids.bot2) })
		assert.same({ 0, 790 }, { alliesam:ArmyMetal(1, ids.tank) })
		assert.same({ [ids.bot2] = 500, [ids.bomber] = 140, [ids.gunship] = 150 }, alliesam:ArmyByUnit(1))
		assert.same({}, alliesam:ArmyByUnit(2))
		assert.same({ 290, 140 }, { alliesam:AirMetal(1) })
		assert.same({ 0, 790 }, { alliesam:AntiairMetal(1) })
		world.DEFS[ids.bot2].category = "antiair"
		assert.same({ 500, 790 }, { alliesam:AntiairMetal(1) })
		assert.same({ 0, 790 }, { alliesam:ArtilleryMetal(1) })
		world.DEFS[ids.bot2].artillery = true
		assert.same({ 500, 790 }, { alliesam:ArtilleryMetal(1) })
		dead(11)
		assert.same({ 250, 540 }, { alliesam:ArmyMetal(1, ids.bot2) })
	end)

	-- order 152 (pandaro)
	it(
		"has the metal alive of the army and of the economy of a team: finished, not dead, no commander, no tower",
		function()
			local ECONOMY = { "mex", "solar", "wind", "tidal", "fusion", "geo", "estor", "mstor", "converter" }
			local DEF = world.DEFS[ids.armck]
			local function add(unitID, category, fields) -- a unit of 110 metal of the category
				local UNIT = {
					defId = 900 + unitID,
					name = "made" .. unitID,
					category = category,
					metalCost = 110,
					maxRange = 0,
				}
				for name, value in pairs(fields or {}) do
					UNIT[name] = value
				end
				world.DEFS[UNIT.defId] = setmetatable(UNIT, { __index = DEF })
				alliesam.ALL[#alliesam.ALL + 1] = { id = unitID, team = 1, finished = true, UNIT = UNIT }
			end
			for n, category in ipairs(ECONOMY) do
				add(n, category, { isImmobile = true, metalCost = 10 })
			end
			assert.same({ 0, 90 }, { alliesam:LivingMetal(1) })
			add(20, "attack", { maxRange = 200 })
			add(21, "antiair", { maxRange = 200 })
			add(22, "fighter", { maxRange = 200 })
			assert.same({ 330, 90 }, { alliesam:LivingMetal(1) })
			for n, category in ipairs({ "commander", "drone", "turret", "con", "rez", "factory", "nano" }) do
				local shoots = n <= 3 and 200 or 0
				add(30 + n, category, { maxRange = shoots, isImmobile = category == "turret" or n > 5 })
			end
			assert.same({ 330, 90 }, { alliesam:LivingMetal(1) })
			alliesam.ALL[10].finished = false
			alliesam.ALL[11].team = 2
			assert.same({ 110, 90 }, { alliesam:LivingMetal(1) })
			assert.same({ 110, 0 }, { alliesam:LivingMetal(2) })
		end
	)

	it("loses the metal of a unit dead from that", function()
		created(10, "tank", 1, "army")
		assert.same({ 0, 0 }, { alliesam:LivingMetal(1) })
		world.units[10].nanoframe = nil
		alliesam:UnitBuilt(world:engineUnit(10), ids.tank, 1)
		assert.same({ 100, 0 }, { alliesam:LivingMetal(1) })
		dead(10)
		assert.same({ 0, 0 }, { alliesam:LivingMetal(1) })
	end)

	it("has the metal of the army alive of a level: not in a lab, not the scouts, nor of another team", function()
		for unitID, name in pairs({ [10] = "bot2", [11] = "tank2", [12] = "tank", [13] = "bot2" }) do
			created(unitID, name, 1, "army")
		end
		created(14, "bot2", 1, "scout")
		created(15, "bot2", 2, "army")
		assert.equal(0, alliesam:ArmyOfLevel(1, 2)) -- in a lab
		for _, unitID in ipairs({ 10, 11, 12, 14, 15 }) do
			world.units[unitID].nanoframe = nil
			alliesam:UnitBuilt(world:engineUnit(unitID), alliesam:Unit(unitID).defId, alliesam:Unit(unitID).team)
		end
		assert.same({ 650, 100 }, { alliesam:ArmyOfLevel(1, 2), alliesam:ArmyOfLevel(1, 1) })
		dead(11)
		assert.equal(250, alliesam:ArmyOfLevel(1, 2))
	end)

	it("makes the card of a unit that is there before its event, and the event finds it", function()
		world:place(10, "tank", 1, LAND)
		alliesam:SetPurpose(1, 10, ids.tank, "army")
		local CARD = alliesam:Unit(10)
		assert.same({ "army", true }, { CARD.purpose, CARD.finished })
		alliesam:UnitCreated(world:engineUnit(10), ids.tank, 1)
		assert.equal(CARD, alliesam:Unit(10))
		assert.equal("army", alliesam:PurposeOfUnit(1, 10))
	end)

	it("goes with the unit to another team of SGO: dead for the first, new for the second", function()
		created(10, "tank", 1, "army")
		alliesam:UnitDead(world:engineUnit(10)) -- UnitTaken
		alliesam:PurposeGone(1, 10)
		alliesam:PurposeGone(2, 10)
		world.units[10].team = 2
		alliesam:UnitGiven(world:engineUnit(10), ids.tank, 2)
		alliesam:SetPurpose(2, 10, ids.tank, "army")
		assert.same({ 0, 1 }, { (alliesam:Alive(1, "army")), (alliesam:Alive(2, "army")) })
		assert.is_nil(alliesam:PurposeOfUnit(1, 10))
		assert.equal("army", alliesam:PurposeOfUnit(2, 10))
	end)

	it("starts again from 0 for a team whose AI starts again, and not for the others", function()
		created(10, "tank", 1, "army")
		created(11, "tank", 2, "army")
		alliesam:ClearPurposes(1)
		assert.same({ 0, 0 }, { alliesam:ArmyMetal(1, ids.tank) })
		assert.is_nil(alliesam:PurposeOfUnit(1, 10))
		alliesam:SetPurpose(1, 10, ids.tank, "army") -- the seed of LabsTM
		alliesam:SetPurpose(1, 10, ids.tank, "army") -- its event, heard again
		assert.same({ 100, 100 }, { alliesam:ArmyMetal(1, ids.tank) })
		assert.same({ 100, 100 }, { alliesam:ArmyMetal(2, ids.tank) })
	end)

	it("counts once a unit told twice: by the seed of LabsTM, then by its event when the AI starts late", function()
		created(10, "bot2", 1, "army")
		created(11, "airscout", 1, "scout")
		created(12, "armck", 1, "builder")
		created(13, "armck", 1, "rez")
		for unitID, purpose in pairs({ [10] = "army", [11] = "scout", [12] = "builder", [13] = "rez" }) do
			alliesam:SetPurpose(1, unitID, alliesam:Unit(unitID).defId, purpose)
		end
		assert.same({ 1, 250 }, { alliesam:Alive(1, "army") })
		assert.same({ 250, 250 }, { alliesam:ArmyMetal(1, ids.bot2) })
		assert.same({ 1, 1 }, { (alliesam:Alive(1, "scout")), alliesam:Scouts(1, "air") })
		assert.same({ 1, 1 }, { alliesam:Builders(1, "bot1"), alliesam:Rez(1, "bot") })
		dead(10)
		assert.same({ 0, 0 }, { alliesam:Alive(1, "army") })
		assert.same({ 0, 0 }, { alliesam:ArmyMetal(1, ids.bot2) })
	end)

	it("counts a unit told with another purpose, or by another team, only for the last", function()
		created(10, "bot2", 1, "scout")
		alliesam:SetPurpose(1, 10, ids.bot2, "army")
		assert.same({ 0, 1 }, { (alliesam:Alive(1, "scout")), (alliesam:Alive(1, "army")) })
		alliesam:counted(10, ids.bot2, 2) -- it went to the other team with no event
		alliesam:SetPurpose(2, 10, ids.bot2, "army")
		assert.same({ 0, 1 }, { (alliesam:Alive(1, "army")), (alliesam:Alive(2, "army")) })
	end)

	it("does not change with a card that goes with no event: only LabsTM tells", function()
		created(10, "tank", 1, "army")
		alliesam:remove(alliesam:Unit(10))
		assert.same({ 1, 100 }, { alliesam:Alive(1, "army") })
	end)
end)
