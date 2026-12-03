DebugGM = class(Module) --the chat command that switches the drawings of the modules on and off while the game runs

--false: Init does not register the command, and nothing of DebugGM is left in the game
local REGISTER_COMMAND = true ---@type boolean
local COMMAND = "sgodebug" --/luarules sgodebug <module> [on|off], /luarules sgodebug off, /luarules sgodebug
local HELP = "SGO drawings: sgodebug <module> [on|off], sgodebug off (all of them), sgodebug (the list)"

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
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("DebugGM START")
	if REGISTER_COMMAND and gadgetHandler then
		gadgetHandler:AddChatAction(COMMAND, function(_, _, WORDS)
			self:Command(WORDS)
		end, HELP)
	end
	self:EchoDebug("DebugGM STOP")
end

--the modules of every scope that have drawings: ours, the ones of the ally teams and of the teams of the AIs of this
--type that the client hosts. In OUT, once each
function DebugGM:Drawers(OUT)
	local SEEN = {} ---@type table<table, boolean>
	local function add(container)
		for _, module in ipairs(container.modules or {}) do
			if type(module.drawDebug) == "boolean" and not SEEN[module] then
				SEEN[module] = true
				OUT[#OUT + 1] = module
			end
		end
	end
	add(self.ai)
	for _, team in ipairs(self.ai.AIs or {}) do
		if team.ally and not SEEN[team.ally] then
			SEEN[team.ally] = true
			add(team.ally)
		end
		add(team)
	end
	return OUT
end

function DebugGM:Switch(module, on) --draw what the module has now, or take its drawings away
	module.drawDebug = on
	if on then
		if module.DrawDebug then
			module:DrawDebug()
		end
	else
		for _, channel in ipairs(module.drawChannels or {}) do
			module.map:EraseAll(channel)
		end
	end
end

function DebugGM:Command(WORDS) --WORDS: the arguments of the command
	local DRAWERS = self:Drawers({})
	local name = WORDS[1] and string.lower(WORDS[1])
	if not name then
		self:Say(self:List(DRAWERS))
		return
	end
	if name == "off" then
		for _, module in ipairs(DRAWERS) do
			self:Switch(module, false)
		end
		self:Say("all the drawings off")
		return
	end
	local state = WORDS[2] and string.lower(WORDS[2])
	if state ~= nil and state ~= "on" and state ~= "off" then
		self:Say("'" .. WORDS[2] .. "' is not on or off")
		return
	end
	local found = 0
	for _, module in ipairs(DRAWERS) do
		if string.lower(module:Name()) == name or module:internalName() == name then
			found = found + 1
			local on = state == "on" or (state == nil and not module.drawDebug)
			self:Switch(module, on)
			name = string.lower(module:Name())
			state = on and "on" or "off"
		end
	end
	if found == 0 then
		self:Say("no module '" .. WORDS[1] .. "' with drawings; " .. self:List(DRAWERS))
	else
		self:Say(name .. " " .. state .. " (" .. found .. (found == 1 and " object)" or " objects)"))
	end
end

function DebugGM:List(DRAWERS) --the names of the modules with drawings, and the ones that are on
	local NAMES, ON = {}, {}
	for _, module in ipairs(DRAWERS) do
		local name = module:Name()
		if not NAMES[name] then
			NAMES[name] = true
			ON[#ON + 1] = name
		end
	end
	table.sort(ON)
	return "drawings of: " .. table.concat(ON, " ")
end

function DebugGM:Say(text)
	Spring.Echo("[SGO debug] " .. text)
end
