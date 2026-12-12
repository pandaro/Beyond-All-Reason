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

-- Only in the suite's own copy of the game; never shipped. suite.py pastes observer_core.lua where it says --@CORE@
-- and sets COMMANDS (the table of the commands, on with the option of a card or of the loop).

local COMMANDS = false

local newObserver --@CORE@

-- The highest speed only in a headless game that is not a replay: never in a game watched live, never when its
-- replay is watched (the debug commands of the startscript did it, and the replay ran them again).
local observer = newObserver({
	prefix = "suite_",
	commands = COMMANDS,
	speed = Platform ~= nil and Platform.isHeadless and not Spring.IsReplay(),
	quit = false,
})

for name, callIn in pairs(observer) do
	gadget[name] = function(_, ...)
		return callIn(...)
	end
end
