DebugGM = class(Module) --the chat command that switches the drawings of the modules on and off while the game runs

--the channel of every module that draws, by its internal name: the widget "Shard Help: Draw and timer"
--(luaui/Widgets/shard_help_draw.lua) shows one channel at a time, chosen with c and then 1 to 9. What is perceived
--first, then the decisions
---@type table<string, integer>
DebugGM.CHANNELS = {
	mapgm = 1, --spots, room to build, networks: its layers are switched apart (DRAW_LAYERS)
	controlam = 2, --what we control: territory and points, and the zones and their chokes
	zonesgm = 2,
	enemyam = 3, --the enemy seen, its blobs, and where it shoots: its layers are switched apart
	damageam = 4, --damage, and the holes of our defence
	staticam = 4,
	scoutedam = 5, --what we see
	alliesam = 6, --allies, with what our turrets cover (its layers are switched apart), and eco
	ecoam = 6,
	buildingstm = 7, --the base
	tactictm = 8, --the decisions
	militarytm = 9, --the army
}
local FIRST, LAST = 1, 9 --the channels that the keys of the widget reach

--false: Init does not register the command. The lines, the markers and the black box have their own switches
local REGISTER_COMMAND = true ---@type boolean
local COMMAND = "sgodebug"
local HELP = "SGO drawings: sgodebug all on|off, sgodebug <1-9> on|off, sgodebug <module> [<layer>] on|off,"
	.. " sgodebug (the list)"

--the black box (the user: "not visual debug, but written debug"): lines "[SGO bb] <frame> <team> <kind> key=value ..."
--of what happens in a game, to read it in writing; they are the measures of the tuning too (.ai-notes/taratura.md),
--and .ai-notes/tools/blackbox.py makes a page of them. Some of the kinds: hit, lost and kill (DamageAM), intruder
--and response (EnemyAM), tower, push and hunt (TacticTM), yard (ManagementTM), military and oltre (MilitaryTM), gate
--(MilitaryB), team (DebugGM, of every team); every line says its fields where it is written. false in the commit
DebugGM.BLACKBOX = false ---@type boolean
DebugGM.BB_HIT_FRAMES = 90 --frames at least between two lines hit of the same unit
local BB_TEAM_FRAMES = 1800 --a line team of every team every minute
local PROBE_FRAMES = 1800 --the lines probe every minute
local PROBE_DIFFS = 5 --the differences of an account that are written, of all the teams

--the lines of SGO in infolog.txt, by family: a family is written only while its switch here is on. In development the
--families of rare events are on, the measures of a test game off. The black box (BLACKBOX) and the chat command
--(REGISTER_COMMAND) have their own switches above; the mod option sgo_event_lines = 1 turns event on too
---@type table<string, boolean>
DebugGM.LINES = {
	idle = true, --[SGO idle] a builder (BuildersTM), a lab (LabsB) or a nano turret (NanosB) that stops
	lab = true, --[SGO lab] the choice of a kind of lab (TacticTM), a lab with nothing to ask (LabsTM)
	reclaim = true, --[SGO reclaim] the room for a nano turret in a cell of the energy (BuildersTM)
	tactic = true, --[SGO tactic] the gifts (TacticTM), the jobs of a static builder (BuildersTM), the towers of a builder by cost (StaticTM)
	t2 = true, --[SGO t2] the steps of the level 2 (TacticTM, ManagementTM, BuildersTM, LabsTM)
	cell = true, --[SGO cell] a cell given to a role, and the role of the cell next to it that chose it (BuildingsTM)
	composition = true, --[SGO composition] a lab whose candidates reach or hit nothing, once until it changes
	order = true, --[SGO order] an order that the outbox refused: who, what (OrderQueue, MilitaryTM:OrderSquad)
	tacticStats = false, --[SGO tactic], [SGO management] every choice, a summary; [SGO opening] (TacticTM, ManagementTM)
	compositionStats = false, --[SGO composition] every unit chosen, with the time of the choice (CompositionTM)
	economyStats = false, --[SGO economy] every entry of the history, with the trends and the intents (EconomyTM, asked by ManagementTM)
	buildersStats = false, --[SGO builders] what the builders did, every minute (BuildersTM)
	buildersMeasure = false, --the milliseconds of the paths of the choice of the spots, in [SGO builders] (BuildersTM)
	buildingsMeasure = false, --the milliseconds of the trap test, in [SGO builders] (BuildingsTM)
	labsStats = false, --[SGO labs] what the labs did, every minute, with their events (LabsTM)
	staticStats = false, --[SGO static] entries, weakest choke and breaches at 5, 10 and 20 minutes (StaticAM)
	militaryStats = false, --[SGO military] a summary every minute (MilitaryTM)
	zonesStats = false, --[SGO zones] the zones, necks, chokes and anchors when they are made (ZonesGM)
	event = false, --[SGO event] every event of the players (Players)
	schedule = true, --[SGO schedule] the most turns and ms of the modules in a frame, every minute (Schedule)
	probe = true, --TEMPORARY (order 94, 3A). [SGO probe] an account that changes module, the old value against the new (Probe)
	mark = true, --not a line: a marker "SGO <team>" on the map, for this client, at the commander of a team of SGO
	front = true, --DA CANCELLARE (order 36). Not a line: the front of a team of SGO with markers on the map, for this client (BuildingsTM:Line)
}
--the classes of the lines lost: categories of ArmyGM
local ENERGY = { solar = true, wind = true, tidal = true, fusion = true, geo = true, estor = true } ---@type table<string, boolean>
local BUILDERS = { con = true, engineer = true, rez = true, commander = true } ---@type table<string, boolean>

local spGetGameFrame = Spring.GetGameFrame
local spGetTeamStatsHistory = Spring.GetTeamStatsHistory
local spGetTeamUnits = Spring.GetTeamUnits
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt

function DebugGM:Name()
	return "DebugGM"
end

function DebugGM:internalName()
	return "debuggm"
end

function DebugGM:Scope()
	return "global"
end

function DebugGM:Init()
	if REGISTER_COMMAND and gadgetHandler then
		gadgetHandler:AddChatAction(COMMAND, function(_, _, WORDS)
			self:Command(WORDS)
		end, HELP)
	end
	self.nextTeams = BB_TEAM_FRAMES ---@type integer the frame of the next lines team
	self.nextProbe = PROBE_FRAMES ---@type integer the frame of the next lines probe
	self.TEAM_AI = {} ---@type table<integer, string> team -> what plays it, for the lines team
	self.MARKED = {} ---@type table<integer, boolean> the teams of SGO whose commander has its marker (mark)
end

-- the black box

function DebugGM.BB(frame, team, kind, text) --a line of the black box
	Spring.Echo(string.format("[SGO bb] %d %d %s %s", frame, team, kind, text))
end

--the frame of "<frame>:quitforce" in the debug commands of the game, nil if none: the timed games end there with no
--event to the modules (profile.lua, DamageAM)
function DebugGM.QuitFrame()
	local MOD_OPTIONS = Spring.GetModOptions and Spring.GetModOptions()
	local frame = string.match(MOD_OPTIONS and MOD_OPTIONS.debugcommands or "", "(%d+):quitforce")
	return frame and tonumber(frame)
end

function DebugGM.Line(text) --a line of the log (the summaries and the lines of the modules)
	Spring.Echo(text)
end

function DebugGM.ClassOf(UNIT) --of a unit of ArmyGM in the lines lost: mex, energy, builder, tower, army or other
	local category = UNIT.category
	if category == "mex" then
		return "mex"
	elseif ENERGY[category] then
		return "energy"
	elseif BUILDERS[category] then
		return "builder"
	elseif UNIT.isImmobile and (UNIT.maxRange or 0) > 0 then
		return "tower"
	elseif not UNIT.isImmobile then
		return "army"
	end
	return "other"
end

function DebugGM.TeamAI(ally, team) --the AI of SGO of the team, from the object of its ally team; nil if none
	for _, AI in ipairs(ally.AIs or {}) do
		if AI.id == team then
			return AI
		end
	end
	return nil
end

--TEMPORARY (order 94, 3A): the probe of an account that changes module. In a list and not in the object: the environment
--is one for all the teams of SGO here
local PROBES = {} ---@type table[] name, team, calls, diff: since the start
local PROBE_OF = {} ---@type table<string, table<integer, table>> name -> team -> of PROBES
local PROBE_WRITTEN = {} ---@type table<string, integer> name -> the differences written

--a call of the account name for the team: same, the old value and the new are equal. detail: the text of the two
--values, made by who calls only when they are not
function DebugGM.Probe(name, team, same, detail)
	local TEAMS = PROBE_OF[name] or {}
	PROBE_OF[name] = TEAMS
	local COUNT = TEAMS[team]
	if not COUNT then
		COUNT = { name = name, team = team, calls = 0, diff = 0 }
		TEAMS[team], PROBES[#PROBES + 1] = COUNT, COUNT
	end
	COUNT.calls = COUNT.calls + 1
	if same then
		return
	end
	COUNT.diff = COUNT.diff + 1
	local written = PROBE_WRITTEN[name] or 0
	if written < PROBE_DIFFS then
		PROBE_WRITTEN[name] = written + 1
		local text = "[SGO probe] DIFF name=%s team=%d frame=%d %s"
		DebugGM.Line(string.format(text, name, team, spGetGameFrame(), detail or ""))
	end
end

local function probeBefore(A, B) --the order of the lines: the name, then the team
	if A.name ~= B.name then
		return A.name < B.name
	end
	return A.team < B.team
end

function DebugGM:probeLines() --once a minute, the calls and the differences since the start, by account and team
	local frame = spGetGameFrame()
	if not DebugGM.LINES.probe or frame < self.nextProbe then
		return
	end
	self.nextProbe = frame - frame % PROBE_FRAMES + PROBE_FRAMES
	table.sort(PROBES, probeBefore)
	for _, COUNT in ipairs(PROBES) do
		local text = "[SGO probe] name=%s team=%d calls=%d diff=%d"
		DebugGM.Line(string.format(text, COUNT.name, COUNT.team, COUNT.calls, COUNT.diff))
	end
end

--once a minute, the line team of every team but gaia, from the engine's statistics (the totals since the start) and
--its units: ally, who plays it, dead, metal and energy produced and used, metal excess, units killed and died, damage
--dealt and received, the metal of its army (the units of the purpose army of LotsGM, built)
function DebugGM:Update()
	self:probeLines()
	if not DebugGM.BLACKBOX then
		return
	end
	local frame = spGetGameFrame()
	if frame < self.nextTeams then
		return
	end
	self.nextTeams = frame - frame % BB_TEAM_FRAMES + BB_TEAM_FRAMES
	local gaia = Spring.GetGaiaTeamID()
	for _, team in ipairs(Spring.GetTeamList() or {}) do
		if team ~= gaia then
			DebugGM.BB(frame, team, "team", self:teamText(team))
		end
	end
end

--the marker of a team of SGO (LINES.mark): "SGO" and the team, on the map where its commander is when it comes, once,
--for this client only
function DebugGM:UnitCreated(unit, unitDefId, teamId)
	if not DebugGM.LINES.mark or self.MARKED[teamId] then
		return
	end
	local UNIT = self.ai.armygm.DEFS[unitDefId]
	if not UNIT or UNIT.category ~= "commander" or self:teamAI(teamId) ~= "SGO" then
		return
	end
	local x, y, z = Spring.GetUnitPosition(unit:ID())
	if x then
		self.MARKED[teamId] = true
		Spring.MarkerAddPoint(x, y, z, "SGO " .. teamId, true)
	end
end

function DebugGM:teamAI(team) --the Lua AI, the short name of a native AI, or human
	local name = self.TEAM_AI[team]
	if not name then
		local luaAI = Spring.GetTeamLuaAI(team)
		local _, _, _, shortName = Spring.GetAIInfo(team)
		name = (luaAI and luaAI ~= "") and luaAI or shortName or "human"
		self.TEAM_AI[team] = name
	end
	return name
end

function DebugGM:armyMetal(team)
	local lotsgm = self.ai.lotsgm ---@type table?
	if not lotsgm then
		return 0
	end
	local DEFS, metal = self.ai.armygm.DEFS, 0 ---@type table, number
	for _, unitID in ipairs(spGetTeamUnits(team) or {}) do
		local defID = spGetUnitDefID(unitID)
		local UNIT = defID and DEFS[defID] ---@type table?
		if UNIT and lotsgm:PurposeOf(defID) == "army" and not spGetUnitIsBeingBuilt(unitID) then
			metal = metal + UNIT.metalCost
		end
	end
	return metal
end

function DebugGM:teamText(team)
	local count = spGetTeamStatsHistory(team) --[[@as integer?]]
	local SAMPLE = count and count > 0 and (spGetTeamStatsHistory(team, count, count) or {})[1]
	local S = (SAMPLE or {}) --[[@as table]]
	local _, _, dead, _, _, ally = Spring.GetTeamInfo(team, false)
	return string.format(
		"ally=%d ai=%s dead=%d metal_produced=%d metal_used=%d energy_produced=%d energy_used=%d metal_excess=%d"
			.. " units_killed=%d units_died=%d damage_dealt=%d damage_received=%d army_metal=%d",
		ally or -1,
		self:teamAI(team),
		dead and 1 or 0,
		S.metalProduced or 0,
		S.metalUsed or 0,
		S.energyProduced or 0,
		S.energyUsed or 0,
		S.metalExcess or 0,
		S.unitsKilled or 0,
		S.unitsDied or 0,
		S.damageDealt or 0,
		S.damageReceived or 0,
		self:armyMetal(team)
	)
end

-- the channels: the widget erases a whole channel of a team, so a module that draws again erases the others there too

local redrawing = false ---@type boolean
local OTHERS = {} ---@type table[] the modules with drawings, of every scope, while a channel is drawn again

--the modules of every scope that have drawings, from the object of a scope: the global object, the ones of the ally
--teams and of the teams of its AIs. In OUT, once each
local function drawers(global, OUT)
	local SEEN = {} ---@type table<table, boolean>
	local function add(container)
		for _, module in ipairs(container.modules or {}) do
			if type(module.drawDebug) == "boolean" and not SEEN[module] then
				SEEN[module] = true
				OUT[#OUT + 1] = module
			end
		end
	end
	add(global)
	for _, team in ipairs(global.AIs or {}) do
		if team.ally and not SEEN[team.ally] then
			SEEN[team.ally] = true
			add(team.ally)
		end
		add(team)
	end
	return OUT
end

local function globalOf(container) --the global object, from the object of any scope
	local first = container.AIs and container.AIs[1]
	return container.global or first and first.global or container
end

local function teamOf(container) --the team whose channels the map of the object draws on, as shard_runtime's map says
	local first = container.AIs and container.AIs[1]
	return container.id or first and first.id
end

--the channel of the module is erased, and the other modules that are on there, of any scope that draws for the same
--team, draw again
local function eraseChannel(module)
	local channel = DebugGM.CHANNELS[module:internalName()]
	if not channel then
		return
	end
	module.map:EraseAll(channel)
	local team = teamOf(module.ai)
	for n = #OTHERS, 1, -1 do
		OTHERS[n] = nil
	end
	redrawing = true
	for _, other in ipairs(drawers(globalOf(module.ai), OTHERS)) do
		if
			other ~= module
			and other.drawDebug
			and other.DrawDebug
			and DebugGM.CHANNELS[other:internalName()] == channel
			and teamOf(other.ai) == team
		then
			local ok, message = pcall(other.DrawDebug, other)
			if not ok then
				redrawing = false
				error(message)
			end
		end
	end
	redrawing = false
end

--at the start of the drawings of a module: false if they are off. Else its channel is clean for it, with the drawings of
--the others on it drawn again
function DebugGM.Clear(module)
	if not module.drawDebug then
		return false
	end
	if not redrawing then
		eraseChannel(module)
	end
	return true
end

-- the command

--the modules of every scope that have drawings: ours, the ones of the ally teams and of the teams of the AIs of this
--type that the client hosts. In OUT, once each
function DebugGM:Drawers(OUT)
	return drawers(self.ai, OUT)
end

function DebugGM:Switch(module, on) --draw what the module has now, or take its drawings away
	module.drawDebug = on
	if on then
		if module.DrawDebug then
			module:DrawDebug()
		end
	else
		eraseChannel(module)
	end
end

function DebugGM:SwitchLayer(module, layer, on) --a layer of the module; on also switches the module on
	module.DRAW_LAYERS[layer] = on
	if on and not module.drawDebug then
		self:Switch(module, true)
	elseif module.drawDebug and module.DrawDebug then
		module:DrawDebug()
	end
end

function DebugGM:SwitchAll(module, on) --the module and all its layers
	for layer in pairs(module.DRAW_LAYERS or {}) do
		module.DRAW_LAYERS[layer] = on
	end
	self:Switch(module, on)
end

local STATES = { on = true, off = false } ---@type table<string, boolean>

function DebugGM:Command(WORDS) --WORDS: the arguments of the command, as typed: the names are in lower case
	local DRAWERS = self:Drawers({})
	local what, last = WORDS[1], WORDS[#WORDS]
	if not what then
		self:List(DRAWERS)
		return
	end
	local on = STATES[last]
	if on == nil then
		self:Say("'" .. tostring(last) .. "' is not on or off; " .. HELP)
		return
	end
	local state = last
	if what == "all" and #WORDS == 2 then
		for _, module in ipairs(DRAWERS) do
			self:SwitchAll(module, on)
		end
		self:Say("all the drawings " .. state)
		return
	end
	local channel = tonumber(what)
	if channel and #WORDS == 2 then
		if channel < FIRST or channel > LAST or channel % 1 ~= 0 then
			self:Say("no channel " .. what .. ": they are " .. FIRST .. " to " .. LAST)
			return
		end
		local found = 0
		for _, module in ipairs(DRAWERS) do
			if DebugGM.CHANNELS[module:internalName()] == channel then
				found = found + 1
				self:Switch(module, on)
			end
		end
		self:Say("channel " .. channel .. " " .. state .. " (" .. found .. (found == 1 and " object)" or " objects)"))
		return
	end
	local layer = #WORDS == 3 and WORDS[2] or nil
	if #WORDS > 3 or (#WORDS == 3 and not layer) then
		self:Say(HELP)
		return
	end
	self:switchModule(DRAWERS, what, layer, on, state)
end

function DebugGM:switchModule(DRAWERS, name, layer, on, state)
	local found = 0
	for _, module in ipairs(DRAWERS) do
		if module:internalName() == name then
			if layer and (not module.DRAW_LAYERS or module.DRAW_LAYERS[layer] == nil) then
				self:Say("no layer '" .. layer .. "' of " .. name .. "; " .. self:layersText(module))
				return
			end
			found = found + 1
			if layer then
				self:SwitchLayer(module, layer, on)
			else
				self:Switch(module, on)
			end
		end
	end
	if found == 0 then
		self:Say("no module '" .. name .. "' with drawings; sgodebug lists them")
	else
		local what = layer and name .. " " .. layer or name
		self:Say(what .. " " .. state .. " (" .. found .. (found == 1 and " object)" or " objects)"))
	end
end

function DebugGM:layersText(module) --"spots:on buildable:off ...", in the order of the module
	local PARTS = {}
	for _, layer in ipairs(module.DRAW_LAYER_ORDER or {}) do
		PARTS[#PARTS + 1] = layer .. ":" .. (module.DRAW_LAYERS[layer] and "on" or "off")
	end
	return table.concat(PARTS, " ")
end

--a line for every channel: its modules, on (some of their objects are) or off, and the layers of a module that has them
function DebugGM:List(DRAWERS)
	for channel = FIRST, LAST do
		local NAMES, ON, LAYERS = {}, {}, {} ---@type string[], table<string, boolean>, table<string, table?>
		for _, module in ipairs(DRAWERS) do
			local name = module:internalName()
			if DebugGM.CHANNELS[name] == channel then
				if ON[name] == nil then
					NAMES[#NAMES + 1] = name
				end
				ON[name] = ON[name] == true or module.drawDebug == true
				LAYERS[name] = module.DRAW_LAYERS and module or nil
			end
		end
		table.sort(NAMES)
		local PARTS = {}
		for n, name in ipairs(NAMES) do
			PARTS[n] = name .. " " .. (ON[name] and "on" or "off")
			if LAYERS[name] then
				PARTS[n] = PARTS[n] .. " (" .. self:layersText(LAYERS[name]) .. ")"
			end
		end
		self:Say(channel .. ": " .. (#PARTS > 0 and table.concat(PARTS, ", ") or "-"))
	end
end

function DebugGM:Say(text)
	Spring.Echo("[SGO debug] " .. text)
end
