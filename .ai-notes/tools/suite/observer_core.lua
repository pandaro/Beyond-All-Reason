-- The logic of the suite's observer, the same in its two wrappers: suite_observer.lua (an unsynced gadget, in the
-- games of SGO played by the suite) and suite_observer_widget.lua (a widget, in the replays of real games).
-- suite.py pastes this file into a wrapper where it says --@CORE@: the official game of a replay is not ours, and a
-- user widget cannot count on reaching another file of its folder.
-- Returns newObserver(options) -> the call-ins, forwarded by the wrapper:
--   options.prefix   the path of the CSV files before the name of the table ("suite_", "LuaUI/Config/suite_")
--   options.commands write the table of the commands given to the units (comandi)
--   options.speed    the game at the highest speed (setmaxspeed, setminspeed 100) from frame 1: a command of the
--                    observer, so that it does not end up in the replay as the debug commands of the startscript do
--   options.lastAttacker  the attacker of a damage from Spring.GetUnitLastAttacker: the widget handler of the game
--                    gives a widget's UnitDamaged no attacker (a dead attacker is lost, its damage not counted)
--   options.quit     leave the engine at the end of the game, or at the end of the demo (a replay goes on after both)

local TICK_FRAMES = 900 -- team resources every 30 s
local SNAPSHOT_FRAMES = 450 -- unit positions and health every 15 s
local DAMAGE_FRAMES = 1800 -- damage sums every minute
local SQUARE = 8 -- positions in heightmap squares (elmo / 8)
local COMMAND_REPEAT_FRAMES = 15 -- the same command to the same unit on the same target within this: one row
-- the commands whose one parameter is a unit or a feature, by name in CMD or in the game's own commands
local UNIT_TARGET_COMMANDS = {
	"ATTACK",
	"GUARD",
	"REPAIR",
	"RECLAIM",
	"CAPTURE",
	"LOAD_UNITS",
	"LOAD_ONTO",
	"RESURRECT",
	"MANUALFIRE",
	"UNIT_SET_TARGET",
	"UNIT_SET_TARGET_NO_GROUND",
	"AREA_GUARD",
}

local spGetAllUnits = Spring.GetAllUnits
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitDefID = Spring.GetUnitDefID
local spGetFeatureDefID = Spring.GetFeatureDefID
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitLastAttacker = Spring.GetUnitLastAttacker
local spGetTeamResources = Spring.GetTeamResources
local spGetTeamStatsHistory = Spring.GetTeamStatsHistory
local spGetTeamUnitCount = Spring.GetTeamUnitCount
local spGetTeamList = Spring.GetTeamList
local spGetTeamInfo = Spring.GetTeamInfo
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetTeamLuaAI = Spring.GetTeamLuaAI
local spGetAIInfo = Spring.GetAIInfo
local spGetGameFrame = Spring.GetGameFrame
local mathFloor = math.floor

return function(options)
	local prefix = options.prefix
	local gaiaTeamID = Spring.GetGaiaTeamID()
	local maxUnits = Game.maxUnits

	local files = {}
	local unitCategory = {} -- unitDefID -> category
	local unitCost = {} -- unitDefID -> metal cost
	local unitBuildSpeed = {} -- unitDefID -> build power of a mobile builder
	local teamValue = {} -- teamID -> { esercito =, eco =, costruttori =, buildpower = }
	local damageSums = {} -- attackerTeam * 1024 + victimTeam -> damage
	local teamDiedFrame = {}
	local commandName = {} -- cmdID -> name, from CMD and the game's own commands
	local unitTarget = {} -- cmdID -> true: with one parameter, a unit or a feature (else a value, as a state)
	local lastCommand = {} -- unitID -> cmdID of the last row written for it
	local lastTarget = {} -- unitID -> its target, as one number
	local lastCommandFrame = {} -- unitID -> its frame
	local finished = false
	local speedSet = false

	local function openTable(name, header)
		local file = io.open(prefix .. name .. ".csv", "w")
		if not file then
			Spring.Echo("[Suite Observer] cannot open " .. prefix .. name .. ".csv")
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
		if
			(unitDef.extractsMetal or 0) > 0
			or (unitDef.energyMake or 0) > 0
			or (unitDef.windGenerator or 0) > 0
			or (unitDef.tidalGenerator or 0) > 0
			or params.energyconv_capacity
			or (unitDef.metalStorage or 0) > 0
			or (unitDef.energyStorage or 0) > 0
		then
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
		local factionPrefix = string.sub(unitDef.name, 1, 3)
		if factionPrefix == "arm" or factionPrefix == "cor" or factionPrefix == "leg" then
			return factionPrefix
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
			writeRow(
				"tipi",
				table.concat({
					unitDefID,
					unitDef.name,
					unitDef.metalCost or 0,
					unitDef.energyCost or 0,
					unitDef.buildTime or 0,
					unitCategory[unitDefID],
					factionOf(unitDef),
					domainOf(unitDef),
				}, ",")
			)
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
				writeRow(
					"squadre_oss",
					table.concat({
						teamID,
						allyTeamID,
						aiName(teamID),
						side or "",
						square(x or 0),
						square(z or 0),
						teamDiedFrame[teamID] or "",
						winning[allyTeamID] and 1 or 0,
					}, ",")
				)
			end
		end
	end

	-- metal and energy thrown away at full storage since the start (order 82): metalExcess and energyExcess of the last
	-- entry of the stats history, summed by the engine at every team slow update (CTeam::SlowUpdate) over what stays
	-- above the storage after the overflow shared to the allies (that is metalSent, not counted here); an entry every
	-- 15 s, so up to 15 s old. The excess of GetTeamResources is only that of the last slow update.
	local function wasted(teamID)
		local count = spGetTeamStatsHistory(teamID)
		local stats = count and count > 0 and spGetTeamStatsHistory(teamID, count)
		stats = stats and stats[1]
		if not stats then
			return 0, 0
		end
		return stats.metalExcess or 0, stats.energyExcess or 0
	end

	local function writeTick(frame)
		for teamID, value in pairs(teamValue) do
			local mCur, mSto, _, mInc, mExp, _, mSent, mRec = spGetTeamResources(teamID, "metal")
			local eCur, eSto, _, eInc, eExp, _, eSent, eRec = spGetTeamResources(teamID, "energy")
			local mWasted, eWasted = wasted(teamID)
			writeRow(
				"squadre_tick",
				table.concat({
					frame,
					teamID,
					mathFloor(mCur or 0),
					mathFloor(mSto or 0),
					mInc or 0,
					mExp or 0,
					mathFloor(mSent or 0),
					mathFloor(mRec or 0),
					mathFloor(eCur or 0),
					mathFloor(eSto or 0),
					eInc or 0,
					eExp or 0,
					mathFloor(eSent or 0),
					mathFloor(eRec or 0),
					spGetTeamUnitCount(teamID) or 0,
					mathFloor(value.esercito),
					mathFloor(value.eco),
					mathFloor(value.costruttori),
					mathFloor(value.buildpower),
					mathFloor(mWasted),
					mathFloor(eWasted),
				}, ",")
			)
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
				file:write(
					frame,
					",",
					unitID,
					",",
					square(x),
					",",
					square(z),
					",",
					mathFloor(health / maxHealth * 100),
					"\n"
				)
			end
		end
		file:flush()
	end

	local function writeDamage(frame)
		local minute = mathFloor(frame / DAMAGE_FRAMES)
		for key, damage in pairs(damageSums) do
			writeRow(
				"danni_minuto",
				table.concat({ minute, mathFloor(key / 1024), key % 1024, mathFloor(damage) }, ",")
			)
			damageSums[key] = nil
		end
	end

	local function writeEvent(frame, event, unitID, unitDefID, teamID, killerTeam, killerDefID, fromTeam)
		local x, _, z = spGetUnitPosition(unitID)
		writeRow(
			"unita_eventi",
			table.concat({
				frame,
				event,
				unitID,
				unitDefID,
				teamID,
				x and square(x) or "",
				z and square(z) or "",
				killerTeam or "",
				killerDefID or "",
				fromTeam or "",
			}, ",")
		)
	end

	-- A command: its target is a place (3 or more parameters: x, y, z and for an area its radius), a unit or a
	-- feature (1 parameter that is one of them; a feature id comes after Game.maxUnits), or a value (a state, a
	-- number). A build command (negative id) names what it builds. The same command to the same unit on the same
	-- target within COMMAND_REPEAT_FRAMES of the last row is not written again.
	local function writeCommand(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOpts, playerID, fromLua)
		local frame = spGetGameFrame()
		local count = cmdParams and #cmdParams or 0
		local p1, p3 = cmdParams and cmdParams[1], cmdParams and cmdParams[3]
		local x, z, radius, targetID, targetDefID, targetKind, value
		local target = 0
		if count >= 3 then
			x, z = square(p1), square(p3)
			radius = cmdParams[4] and mathFloor(cmdParams[4]) or nil
			target = x * 65536 + z
		elseif count == 1 then
			local defID = unitTarget[cmdID] and p1 >= 0 and p1 < maxUnits and spGetUnitDefID(p1) or nil
			if defID then
				targetID, targetDefID, targetKind = p1, defID, "unita"
			elseif unitTarget[cmdID] and p1 >= maxUnits and spGetFeatureDefID(p1 - maxUnits) then
				targetID, targetDefID, targetKind = p1 - maxUnits, spGetFeatureDefID(p1 - maxUnits), "feature"
			else
				value = p1
			end
			target = -1 - p1
		end
		if
			lastCommand[unitID] == cmdID
			and lastTarget[unitID] == target
			and frame - lastCommandFrame[unitID] <= COMMAND_REPEAT_FRAMES
		then
			return
		end
		lastCommand[unitID], lastTarget[unitID], lastCommandFrame[unitID] = cmdID, target, frame
		local file = files.comandi
		if not file then
			return
		end
		local queued = cmdOpts and (cmdOpts.shift or (cmdOpts.coded and cmdOpts.coded % 64 >= 32)) and 1 or 0
		file:write(
			frame,
			",",
			teamID,
			",",
			unitID,
			",",
			unitDefID or "",
			",",
			cmdID,
			",",
			commandName[cmdID] or (cmdID < 0 and "build" or ""),
			",",
			x or "",
			",",
			z or "",
			",",
			radius or "",
			",",
			targetID or "",
			",",
			targetDefID or "",
			",",
			targetKind or "",
			",",
			value or "",
			",",
			cmdID < 0 and -cmdID or "",
			",",
			queued,
			",",
			cmdOpts and cmdOpts.coded or "",
			",",
			playerID or "",
			",",
			fromLua and 1 or 0,
			"\n"
		)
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

	local observer = {}

	function observer.Initialize()
		openTable("tipi", "def_id,nome_interno,metallo,energia,tempo_costruzione,categoria,fazione,dominio")
		openTable("squadre_oss", "team,ally,ai_engine,lato,partenza_x,partenza_z,frame_eliminata,vinto")
		openTable(
			"squadre_tick",
			"frame,team,m_corrente,m_scorta,m_entrata,m_uscita,m_inviato,m_ricevuto,e_corrente,e_scorta,e_entrata,e_uscita,e_inviato,e_ricevuto,unita,valore_esercito_m,valore_eco_m,valore_costruttori_m,buildpower,m_spreco_cum,e_spreco_cum"
		)
		openTable("unita_eventi", "frame,evento,unit_id,def_id,team,x,z,killer_team,killer_def_id,da_team")
		openTable("danni_minuto", "minuto,team_att,team_vitt,danno")
		openTable("snapshot", "frame,unit_id,x,z,salute")
		openTable("fine", "frame,motivo")
		if options.commands then
			openTable(
				"comandi",
				"frame,team,unit_id,def_id,cmd_id,comando,x,z,raggio,bersaglio_id,bersaglio_def_id,bersaglio_tipo,valore,costruisce_def_id,in_coda,opzioni,giocatore,da_lua"
			)
			-- CMD maps a command's id to its name too (its constants, as OPT_RIGHT, share numbers with commands)
			local gameCommands = Game.CustomCommands and Game.CustomCommands.GameCMD or {}
			for id, name in pairs(CMD) do
				if type(id) == "number" and type(name) == "string" then
					commandName[id] = string.lower(name)
				end
			end
			for name, id in pairs(gameCommands) do
				if type(id) == "number" and not commandName[id] then
					commandName[id] = string.lower(name)
				end
			end
			for _, name in ipairs(UNIT_TARGET_COMMANDS) do
				local id = CMD[name] or gameCommands[name]
				if id then
					unitTarget[id] = true
				end
			end
		end
		writeTypes()
		if options.speed then
			-- before the start too: the time a replay spends before it (the start positions) would run at real time
			Spring.SendCommands("setmaxspeed 100", "setminspeed 100")
		end
		for _, teamID in ipairs(spGetTeamList()) do
			if teamID ~= gaiaTeamID then
				teamValue[teamID] = { esercito = 0, eco = 0, costruttori = 0, buildpower = 0 }
			end
		end
	end

	function observer.GameFrame(frame)
		if options.speed and not speedSet and frame >= 1 then
			speedSet = true
			Spring.SendCommands("setmaxspeed 100", "setminspeed 100")
		end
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

	function observer.UnitCreated(unitID, unitDefID, teamID)
		writeEvent(spGetGameFrame(), "nata", unitID, unitDefID, teamID)
	end

	function observer.UnitFinished(unitID, unitDefID, teamID)
		changeValue(teamID, unitDefID, 1)
		writeEvent(spGetGameFrame(), "finita", unitID, unitDefID, teamID)
	end

	function observer.UnitDestroyed(unitID, unitDefID, teamID, attackerID, attackerDefID, attackerTeam)
		local _, _, _, _, buildProgress = spGetUnitHealth(unitID)
		if not buildProgress or buildProgress >= 1 then
			changeValue(teamID, unitDefID, -1)
		end
		writeEvent(spGetGameFrame(), "morta", unitID, unitDefID, teamID, attackerTeam, attackerDefID)
		lastCommand[unitID], lastTarget[unitID], lastCommandFrame[unitID] = nil, nil, nil
	end

	function observer.UnitGiven(unitID, unitDefID, newTeam, oldTeam)
		local _, _, _, _, buildProgress = spGetUnitHealth(unitID)
		if not buildProgress or buildProgress >= 1 then
			changeValue(oldTeam, unitDefID, -1)
			changeValue(newTeam, unitDefID, 1)
		end
		writeEvent(spGetGameFrame(), "ceduta", unitID, unitDefID, newTeam, nil, nil, oldTeam)
	end

	function observer.UnitDamaged(
		unitID,
		unitDefID,
		teamID,
		damage,
		paralyzer,
		weaponDefID,
		projectileID,
		attackerID,
		attackerDefID,
		attackerTeam
	)
		if options.lastAttacker and not attackerTeam and not paralyzer then
			local lastAttacker = spGetUnitLastAttacker(unitID)
			attackerTeam = lastAttacker and spGetUnitTeam(lastAttacker)
		end
		if paralyzer or not attackerTeam or damage <= 0 then
			return
		end
		local key = attackerTeam * 1024 + teamID
		damageSums[key] = (damageSums[key] or 0) + damage
	end

	if options.commands then
		function observer.UnitCommand(
			unitID,
			unitDefID,
			teamID,
			cmdID,
			cmdParams,
			cmdOpts,
			cmdTag,
			playerID,
			fromSynced,
			fromLua
		)
			writeCommand(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOpts, playerID, fromLua)
		end
	end

	function observer.TeamDied(teamID)
		teamDiedFrame[teamID] = spGetGameFrame()
	end

	function observer.GameOver(winningAllyTeams)
		finish("gameover", winningAllyTeams)
		if options.quit then
			Spring.SendCommands("quitforce")
		end
	end

	function observer.Shutdown()
		finish("shutdown")
	end

	-- A replay that ends without the end of its game (cut short, or a game left by everyone): past the end of the demo
	-- a headless engine goes on simulating an empty game for ever.
	if options.quit then
		function observer.AddConsoleLine(line)
			if not finished and string.find(line, "End of demo reached", 1, true) then
				finish("fine_demo")
				Spring.SendCommands("quitforce")
			end
		end
	end

	return observer
end
