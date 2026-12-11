-- Writes, every minute of game, one line per team: units, factories, metal extractors, metal, energy and, for a Shard
-- team, aiHostPlayer; "SUMMARY" lines at the end frame, or at the end of the game, which then quits the engine. Copied to luarules/gadgets/ by run_engine_game.sh, never
-- committed there.

local gadget = gadget ---@type Gadget

function gadget:GetInfo()
	return {
		name = "Shard engine game",
		desc = "Reports every team once a minute in a test game",
		author = "Shard",
		date = "November 2026",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = true,
	}
end

if not gadgetHandler:IsSyncedCode() then
	-- nobody presses "ready" in a headless game: ask the test environment helper, as the test runner does,
	-- every two seconds until the game starts
	local lastAsked = nil
	local updatesToQuit = nil
	function gadget:GameOver()
		updatesToQuit = 30
		gadgetHandler:UpdateCallIn("Update")
	end

	function gadget:Update()
		if updatesToQuit then
			updatesToQuit = updatesToQuit - 1
			if updatesToQuit == 0 then
				Spring.SendCommands("quitforce")
			end
			return
		end
		if Spring.GetGameFrame() > 0 then
			gadgetHandler:RemoveCallIn("Update")
			return
		end
		local now = os.clock()
		if lastAsked == nil or now - lastAsked > 2 then
			lastAsked = now
			Spring.SendCommands("luarules setTestReadyPlayers")
		end
	end
	return
end

local TAG = "[SHARD-GAME]"
local FRAMES_PER_MINUTE = 1800
-- run_engine_game.sh replaces the next line with the last frame of the game
local END_FRAME = 27000

local factoryDefs = {}
local extractorDefs = {}
for unitDefID, unitDef in pairs(UnitDefs) do
	if unitDef.isFactory then
		factoryDefs[unitDefID] = true
	end
	if (unitDef.extractsMetal or 0) > 0 then
		extractorDefs[unitDefID] = true
	end
end

local function report(label)
	for _, teamID in ipairs(Spring.GetTeamList()) do
		local units = Spring.GetTeamUnits(teamID) or {}
		local factories, extractors = 0, 0
		for i = 1, #units do
			local unitDefID = Spring.GetUnitDefID(units[i])
			if factoryDefs[unitDefID] then
				factories = factories + 1
			end
			if extractorDefs[unitDefID] then
				extractors = extractors + 1
			end
		end
		local metal = Spring.GetTeamResources(teamID, "metal") or 0
		local energy = Spring.GetTeamResources(teamID, "energy") or 0
		local luaAI = Spring.GetTeamLuaAI(teamID) or ""
		local host = Spring.GetTeamRulesParam(teamID, "aiHostPlayer")
		Spring.Echo(
			string.format(
				"%s %s team %d %s: units %d, factories %d, mexes %d, metal %.0f, energy %.0f, aiHostPlayer %s",
				TAG,
				label,
				teamID,
				luaAI ~= "" and luaAI or "-",
				#units,
				factories,
				extractors,
				metal,
				energy,
				tostring(host)
			)
		)
	end
end

-- how long the engine waits before it gives a dead unit's ID to a new unit
local deadAt = {}
local reuses, reuseMin, reuseMax, reuseSum = 0, nil, nil, 0
local deaths = 0

function gadget:UnitDestroyed(unitID)
	deadAt[unitID] = Spring.GetGameFrame()
	deaths = deaths + 1
end

function gadget:UnitCreated(unitID)
	local died = deadAt[unitID]
	if died == nil then
		return
	end
	deadAt[unitID] = nil
	local gap = Spring.GetGameFrame() - died
	reuses = reuses + 1
	reuseSum = reuseSum + gap
	reuseMin = math.min(reuseMin or gap, gap)
	reuseMax = math.max(reuseMax or gap, gap)
end

-- the build ladder of the teams of a Lua AI (read by .ai-notes/tools/scaletta.py): a line for every building finished,
-- and the finished buildings by type at minutes 5, 10 and 15
local LADDER_MINUTES = { [5] = true, [10] = true, [15] = true }
local ladderClass = {}
for unitDefID, unitDef in pairs(UnitDefs) do
	if unitDef.isImmobile then
		local level = tonumber(unitDef.customParams and unitDef.customParams.techlevel) or 1
		if unitDef.isFactory then
			ladderClass[unitDefID] = level >= 2 and "lab2" or "lab"
		elseif (unitDef.extractsMetal or 0) > 0 then
			ladderClass[unitDefID] = "mex"
		elseif unitDef.isBuilder then
			ladderClass[unitDefID] = "nano"
		elseif #(unitDef.weapons or {}) > 0 then
			ladderClass[unitDefID] = "tower"
		else
			ladderClass[unitDefID] = "other"
		end
	end
end

local function luaAIOf(teamID)
	local luaAI = Spring.GetTeamLuaAI(teamID) or ""
	return luaAI ~= "" and luaAI or nil
end

function gadget:UnitFinished(unitID, unitDefID, teamID)
	local class = ladderClass[unitDefID]
	local luaAI = class and luaAIOf(teamID)
	if luaAI then
		Spring.Echo(
			string.format(
				"%s built frame=%d team=%d ai=%s class=%s def=%s",
				TAG,
				Spring.GetGameFrame(),
				teamID,
				luaAI,
				class,
				UnitDefs[unitDefID].name
			)
		)
	end
end

local function ladderCounts(minute)
	for _, teamID in ipairs(Spring.GetTeamList()) do
		local luaAI = luaAIOf(teamID)
		if luaAI then
			local count = {}
			for _, unitID in ipairs(Spring.GetTeamUnits(teamID) or {}) do
				local unitDefID = Spring.GetUnitDefID(unitID)
				if ladderClass[unitDefID] and not Spring.GetUnitIsBeingBuilt(unitID) then
					local name = UnitDefs[unitDefID].name
					count[name] = (count[name] or 0) + 1
				end
			end
			local names = {}
			for name in pairs(count) do
				names[#names + 1] = name
			end
			table.sort(names)
			for i, name in ipairs(names) do
				names[i] = name .. "=" .. count[name]
			end
			Spring.Echo(
				string.format(
					"%s buildings minute=%d team=%d ai=%s %s",
					TAG,
					minute,
					teamID,
					luaAI,
					table.concat(names, " ")
				)
			)
		end
	end
end

function gadget:GameOver(winningAllyTeams)
	local frame = Spring.GetGameFrame()
	report("SUMMARY")
	Spring.Echo(
		string.format(
			"%s GAME OVER frame %d minute %.1f winning ally teams: %s",
			TAG,
			frame,
			frame / FRAMES_PER_MINUTE,
			table.concat(winningAllyTeams or {}, " ")
		)
	)
end

function gadget:GameFrame(n)
	if n == END_FRAME then
		report("SUMMARY")
		Spring.Echo(
			string.format(
				"%s SUMMARY unit IDs: %d deaths, %d IDs reused, after %s to %s frames (average %s)",
				TAG,
				deaths,
				reuses,
				tostring(reuseMin),
				tostring(reuseMax),
				reuses > 0 and string.format("%.0f", reuseSum / reuses) or "-"
			)
		)
	elseif n > 0 and n % FRAMES_PER_MINUTE == 0 and n < END_FRAME then
		report(string.format("minute %2d", n / FRAMES_PER_MINUTE))
	end
	if n > 0 and n % FRAMES_PER_MINUTE == 0 and LADDER_MINUTES[n / FRAMES_PER_MINUTE] then
		ladderCounts(n / FRAMES_PER_MINUTE)
	end
end
