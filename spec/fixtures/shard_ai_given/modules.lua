---@diagnostic disable: undefined-global

-- Two team modules for the specs of UnitGiven: one hears it through UnitCreated and MyUnitBuilt, as AIBase calls
-- them, the other redefines UnitGiven itself. Their calls go to SpecLog as in specmodules.lua.
local function record(self, event, ...)
	SpecLog[#SpecLog + 1] = { event, self:internalName(), self.ai, ... }
end

local function teamModule(className, internalName)
	local moduleClass = class(Module)
	function moduleClass:Name()
		return className
	end
	function moduleClass:internalName()
		return internalName
	end
	function moduleClass:Scope()
		return "team"
	end
	return moduleClass
end

local SpecCreatedBuilt = teamModule("SpecCreatedBuilt", "speccreatedbuilt")
function SpecCreatedBuilt:UnitCreated(...)
	record(self, "UnitCreated", ...)
end
function SpecCreatedBuilt:MyUnitBuilt(...)
	record(self, "MyUnitBuilt", ...)
end

local SpecGivenOnly = teamModule("SpecGivenOnly", "specgivenonly")
function SpecGivenOnly:UnitGiven(...)
	record(self, "UnitGiven", ...)
end
function SpecGivenOnly:UnitCreated(...)
	record(self, "UnitCreated", ...)
end
function SpecGivenOnly:UnitBuilt(...)
	record(self, "UnitBuilt", ...)
end

return { SpecCreatedBuilt, SpecGivenOnly }
