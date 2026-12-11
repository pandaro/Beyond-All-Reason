local gadget = gadget ---@type Gadget

function gadget:GetInfo()
	return {
		name = "Suite Observer",
		desc = "Night suite: writes game data for every team to CSV files in the write dir",
		author = "SGO suite",
		date = "December 2026",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = true,
	}
end

if gadgetHandler:IsSyncedCode() then
	return
end

-- Only in the suite's own copy of the game; never shipped.

local TICK_FRAMES = 900 -- team resources every 30 s
local SNAPSHOT_FRAMES = 450 -- unit positions and health every 15 s
local DAMAGE_FRAMES = 1800 -- damage sums every minute
local SQUARE = 8 -- positions in heightmap squares (elmo / 8)
local FILE_PREFIX = "suite_"

local spGetAllUnits = Spring.GetAllUnits
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitHealth = Spring.GetUnitHealth
local spGetTeamResources = Spring.GetTeamResources
local spGetTeamUnitCount = Spring.GetTeamUnitCount
local spGetTeamList = Spring.GetTeamList
local spGetTeamInfo = Spring.GetTeamInfo
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetTeamLuaAI = Spring.GetTeamLuaAI
local spGetAIInfo = Spring.GetAIInfo
local spGetGameFrame = Spring.GetGameFrame
local mathFloor = math.floor
local gaiaTeamID = Spring.GetGaiaTeamID()

local files = {}
local unitCategory = {} -- unitDefID -> category
local unitCost = {} -- unitDefID -> metal cost
local unitBuildSpeed = {} -- unitDefID -> build power of a mobile builder
local teamValue = {} -- teamID -> { esercito =, eco =, costruttori =, buildpower = }
local damageSums = {} -- attackerTeam * 1024 + victimTeam -> damage
local teamDiedFrame = {}
local finished = false

local function openTable(name, header)
	local file = io.open(FILE_PREFIX .. name .. ".csv", "w")
	if not file then
		Spring.Echo("[Suite Observer] cannot open " .. FILE_PREFIX .. name .. ".csv")
		return
	end
	file:write(header, "\n")
	files[name] = file
end

local function writeRow(name, row)
	local file = files[name]
	if file then
		file:write(row, "\n")
	end
end

local function square(value)
	return mathFloor(value / SQUARE)
end

local function categoryOf(unitDef)
	local params = unitDef.customParams or {}
	if params.iscommander then
		return "comandante"
	end
	if unitDef.isFactory then
		return "fabbrica"
	end
	local weapons = unitDef.weapons and #unitDef.weapons or 0
	if unitDef.isBuilder and unitDef.canMove then
		return "costruttore"
	end
	if (unitDef.extractsMetal or 0) > 0 or (unitDef.energyMake or 0) > 0 or (unitDef.windGenerator or 0) > 0
		or (unitDef.tidalGenerator or 0) > 0 or params.energyconv_capacity or (unitDef.metalStorage or 0) > 0
		or (unitDef.energyStorage or 0) > 0 then
		return "eco"
	end
	if not unitDef.canMove and weapons > 0 then
		return "difesa"
	end
	if unitDef.canMove and weapons > 0 then
		return "esercito"
	end
	return "altro"
end

local function domainOf(unitDef)
	if unitDef.canFly then
		return "aria"
	end
	if not unitDef.canMove then
		return "edificio"
	end
	local moveName = unitDef.moveDef and unitDef.moveDef.name and string.lower(unitDef.moveDef.name) or ""
	if string.find(moveName, "boat", 1, true) then
		return "mare"
	end
	if string.find(moveName, "hover", 1, true) or string.sub(moveName, 1, 1) == "a" then
		return "anfibio"
	end
	return "terra"
end

local function factionOf(unitDef)
	local prefix = string.sub(unitDef.name, 1, 3)
	if prefix == "arm" or prefix == "cor" or prefix == "leg" then
		return prefix
	end
	return ""
end

local function valueKey(category)
	if category == "esercito" or category == "difesa" or category == "comandante" then
		return "esercito"
	end
	if category == "costruttore" or category == "fabbrica" then
		return "costruttori"
	end
	if category == "eco" then
		return "eco"
	end
	return nil
end

local function changeValue(teamID, unitDefID, sign)
	local value = teamValue[teamID]
	if not value then
		return
	end
	local key = valueKey(unitCategory[unitDefID])
	if key then
		value[key] = value[key] + sign * unitCost[unitDefID]
	end
	value.buildpower = value.buildpower + sign * (unitBuildSpeed[unitDefID] or 0)
end

local function aiName(teamID)
	local luaAI = spGetTeamLuaAI(teamID)
	if luaAI and luaAI ~= "" then
		return luaAI
	end
	local _, _, _, isAI = spGetTeamInfo(teamID, false)
	if isAI then
		local _, _, _, shortName = spGetAIInfo(teamID)
		return shortName or "ai"
	end
	return "player"
end

local function writeTypes()
	for unitDefID, unitDef in pairs(UnitDefs) do
		unitCategory[unitDefID] = categoryOf(unitDef)
		unitCost[unitDefID] = unitDef.metalCost or 0
		if unitDef.isBuilder and unitDef.canMove then
			unitBuildSpeed[unitDefID] = unitDef.buildSpeed or 0
		end
		writeRow("tipi", table.concat({
			unitDefID, unitDef.name, unitDef.metalCost or 0, unitDef.energyCost or 0, unitDef.buildTime or 0,
			unitCategory[unitDefID], factionOf(unitDef), domainOf(unitDef),
		}, ","))
	end
end

local function writeTeams(winners)
	local winning = {}
	for _, allyTeamID in ipairs(winners or {}) do
		winning[allyTeamID] = true
	end
	for _, teamID in ipairs(spGetTeamList()) do
		if teamID ~= gaiaTeamID then
			local _, _, _, _, side, allyTeamID = spGetTeamInfo(teamID, false)
			local x, _, z = spGetTeamStartPosition(teamID)
			writeRow("squadre_oss", table.concat({
				teamID, allyTeamID, aiName(teamID), side or "", square(x or 0), square(z or 0),
				teamDiedFrame[teamID] or "", winning[allyTeamID] and 1 or 0,
			}, ","))
		end
	end
end

local function writeTick(frame)
	for teamID, value in pairs(teamValue) do
		local mCur, mSto, _, mInc, mExp, _, mSent, mRec = spGetTeamResources(teamID, "metal")
		local eCur, eSto, _, eInc, eExp, _, eSent, eRec = spGetTeamResources(teamID, "energy")
		writeRow("squadre_tick", table.concat({
			frame, teamID,
			mathFloor(mCur or 0), mathFloor(mSto or 0), mInc or 0, mExp or 0, mathFloor(mSent or 0), mathFloor(mRec or 0),
			mathFloor(eCur or 0), mathFloor(eSto or 0), eInc or 0, eExp or 0, mathFloor(eSent or 0), mathFloor(eRec or 0),
			spGetTeamUnitCount(teamID) or 0, mathFloor(value.esercito), mathFloor(value.eco), mathFloor(value.costruttori),
			mathFloor(value.buildpower),
		}, ","))
	end
end

local function writeSnapshot(frame)
	local file = files.snapshot
	if not file then
		return
	end
	local units = spGetAllUnits()
	for i = 1, #units do
		local unitID = units[i]
		local x, _, z = spGetUnitPosition(unitID)
		local health, maxHealth = spGetUnitHealth(unitID)
		if x and health and maxHealth and maxHealth > 0 then
			file:write(frame, ",", unitID, ",", square(x), ",", square(z), ",", mathFloor(health / maxHealth * 100), "\n")
		end
	end
	file:flush()
end

local function writeDamage(frame)
	local minute = mathFloor(frame / DAMAGE_FRAMES)
	for key, damage in pairs(damageSums) do
		writeRow("danni_minuto", table.concat({ minute, mathFloor(key / 1024), key % 1024, mathFloor(damage) }, ","))
		damageSums[key] = nil
	end
end

local function writeEvent(frame, event, unitID, unitDefID, teamID, killerTeam, killerDefID, fromTeam)
	local x, _, z = spGetUnitPosition(unitID)
	writeRow("unita_eventi", table.concat({
		frame, event, unitID, unitDefID, teamID, x and square(x) or "", z and square(z) or "",
		killerTeam or "", killerDefID or "", fromTeam or "",
	}, ","))
end

local function finish(reason, winners)
	if finished then
		return
	end
	finished = true
	local frame = spGetGameFrame()
	writeDamage(frame)
	writeTeams(winners)
	writeRow("fine", table.concat({ frame, reason }, ","))
	for _, file in pairs(files) do
		file:close()
	end
	files = {}
end

function gadget:Initialize()
	openTable("tipi", "def_id,nome_interno,metallo,energia,tempo_costruzione,categoria,fazione,dominio")
	openTable("squadre_oss", "team,ally,ai_engine,lato,partenza_x,partenza_z,frame_eliminata,vinto")
	openTable("squadre_tick", "frame,team,m_corrente,m_scorta,m_entrata,m_uscita,m_inviato,m_ricevuto,e_corrente,e_scorta,e_entrata,e_uscita,e_inviato,e_ricevuto,unita,valore_esercito_m,valore_eco_m,valore_costruttori_m,buildpower")
	openTable("unita_eventi", "frame,evento,unit_id,def_id,team,x,z,killer_team,killer_def_id,da_team")
	openTable("danni_minuto", "minuto,team_att,team_vitt,danno")
	openTable("snapshot", "frame,unit_id,x,z,salute")
	openTable("fine", "frame,motivo")
	writeTypes()
	for _, teamID in ipairs(spGetTeamList()) do
		if teamID ~= gaiaTeamID then
			teamValue[teamID] = { esercito = 0, eco = 0, costruttori = 0, buildpower = 0 }
		end
	end
end

function gadget:GameFrame(frame)
	if frame % SNAPSHOT_FRAMES == 0 then
		writeSnapshot(frame)
	end
	if frame % TICK_FRAMES == 0 then
		writeTick(frame)
	end
	if frame % DAMAGE_FRAMES == 0 and frame > 0 then
		writeDamage(frame - 1)
	end
end

function gadget:UnitCreated(unitID, unitDefID, teamID)
	writeEvent(spGetGameFrame(), "nata", unitID, unitDefID, teamID)
end

function gadget:UnitFinished(unitID, unitDefID, teamID)
	changeValue(teamID, unitDefID, 1)
	writeEvent(spGetGameFrame(), "finita", unitID, unitDefID, teamID)
end

function gadget:UnitDestroyed(unitID, unitDefID, teamID, attackerID, attackerDefID, attackerTeam)
	local _, _, _, _, buildProgress = spGetUnitHealth(unitID)
	if not buildProgress or buildProgress >= 1 then
		changeValue(teamID, unitDefID, -1)
	end
	writeEvent(spGetGameFrame(), "morta", unitID, unitDefID, teamID, attackerTeam, attackerDefID)
end

function gadget:UnitGiven(unitID, unitDefID, newTeam, oldTeam)
	local _, _, _, _, buildProgress = spGetUnitHealth(unitID)
	if not buildProgress or buildProgress >= 1 then
		changeValue(oldTeam, unitDefID, -1)
		changeValue(newTeam, unitDefID, 1)
	end
	writeEvent(spGetGameFrame(), "ceduta", unitID, unitDefID, newTeam, nil, nil, oldTeam)
end

function gadget:UnitDamaged(unitID, unitDefID, teamID, damage, paralyzer, weaponDefID, projectileID, attackerID, attackerDefID, attackerTeam)
	if paralyzer or not attackerTeam or damage <= 0 then
		return
	end
	local key = attackerTeam * 1024 + teamID
	damageSums[key] = (damageSums[key] or 0) + damage
end

function gadget:TeamDied(teamID)
	teamDiedFrame[teamID] = spGetGameFrame()
end

function gadget:GameOver(winningAllyTeams)
	finish("gameover", winningAllyTeams)
end

function gadget:Shutdown()
	finish("shutdown")
end
