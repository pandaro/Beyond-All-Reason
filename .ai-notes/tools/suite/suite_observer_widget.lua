-- The suite's observer in a replay: a widget in LuaUI/Widgets of the engine's write dir (suite.py puts it there as
-- suite_observer_replay.lua, with observer_core.lua pasted where it says --@CORE@). The game of a replay is the
-- official one and cannot be changed; a user widget can, and in a replay sees every team. It writes the same tables
-- as the gadget, in LuaUI/Config (where a user widget may write), with the commands, at the highest speed, and
-- leaves the engine at the end of the game.

function widget:GetInfo()
	return {
		name = "Suite Observer",
		desc = "Night suite: writes the data of a replay for every team to CSV files",
		author = "SGO suite",
		date = "December 2026",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = true,
	}
end

local newObserver --@CORE@

local observer = newObserver({
	prefix = "LuaUI/Config/suite_",
	commands = true,
	speed = Spring.IsReplay(),
	quit = Spring.IsReplay(),
	lastAttacker = true,
})

for name, callIn in pairs(observer) do
	widget[name] = function(_, ...)
		return callIn(...)
	end
end
