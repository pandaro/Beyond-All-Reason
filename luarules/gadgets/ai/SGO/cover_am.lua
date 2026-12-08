shard_include("toolbox")
shard_include("debug_gm")

CoverAM = class(Module) --what our turrets cover, of AIs and humans: AlliesAM tells which come and go

local LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
local CHANNEL = DebugGM.CHANNELS.coveram ---@type integer of the drawings
local MAX_VERSION = 16777215 --CAUTION: the engine's numbers are floats, integers are exact up to 2^24

function CoverAM:Name()
	return "CoverAM"
end

function CoverAM:internalName()
	return "coveram"
end

function CoverAM:Scope()
	return "ally"
end

function CoverAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self:EchoDebug("CoverAM START")
	self.COVER = Toolbox.NewThreat(self.ai.gridgm) --in metal, by the layer the turrets hit
	self.CHANGED = Toolbox.NewChanged() --the cells of COVER that came to or left 0, for ControlAM
	self.version = 0 ---@type integer another number when COVER changes, for StaticAM
	self:EchoDebug("CoverAM STOP")
end

function CoverAM:AddTurret(TURRET) --UNIT in the cell INDEX
	self:EchoDebug("add", TURRET.UNIT.name, TURRET.INDEX)
	Toolbox.AddThreat(self.ai.gridgm, self.COVER, TURRET.UNIT, TURRET.INDEX, self.CHANGED)
	self.version = self.version % MAX_VERSION + 1
	self.ai.controlam:Changed(self.CHANGED)
	self:DrawDebug()
end

function CoverAM:RemoveTurret(TURRET)
	self:EchoDebug("remove", TURRET.UNIT.name, TURRET.INDEX)
	Toolbox.RemoveThreat(self.ai.gridgm, self.COVER, TURRET.UNIT, TURRET.INDEX, self.CHANGED)
	self.version = self.version % MAX_VERSION + 1
	self.ai.controlam:Changed(self.CHANGED)
	self:DrawDebug()
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function CoverAM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	for i = 1, self.ai.gridgm.gridArea do
		local label, covered = "cover", false
		for _, layer in ipairs(LAYERS) do
			local cover = self.COVER[layer]:Get(i)
			covered = covered or cover > 0
			label = label .. " " .. layer .. math.floor(cover)
		end
		if covered then
			self.ai.gridgm:DrawCell(self.map, i, COLOURS.aquaGlass, label, CHANNEL)
		end
	end
end
