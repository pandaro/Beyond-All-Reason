shard_include("toolbox")
shard_include("debug_gm")

CoverAM = class(Module) --what our turrets cover, of AIs and humans: AlliesAM tells which come and go

local LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
local CHANNEL = DebugGM.CHANNELS.coveram ---@type integer of the drawings
local MAX_VERSION = Toolbox.MAX_VERSION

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
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.COVER = Toolbox.NewThreat(self.ai.gridgm) --in metal, by the layer the turrets hit
	self.COVER_CHANGED = Toolbox.NewChanged() --the cells of COVER that came to or left 0, for ControlAM
	self.coverVersion = 0 ---@type integer another number when COVER changes, for StaticAM
end

function CoverAM:AddTurret(TURRET) --UNIT in the cell INDEX
	Toolbox.AddThreat(self.ai.gridgm, self.COVER, TURRET.UNIT, TURRET.INDEX, self.COVER_CHANGED)
	self.coverVersion = self.coverVersion % MAX_VERSION + 1
	self.ai.controlam:Changed(self.COVER_CHANGED)
	self:DrawDebug()
end

function CoverAM:RemoveTurret(TURRET)
	Toolbox.RemoveThreat(self.ai.gridgm, self.COVER, TURRET.UNIT, TURRET.INDEX, self.COVER_CHANGED)
	self.coverVersion = self.coverVersion % MAX_VERSION + 1
	self.ai.controlam:Changed(self.COVER_CHANGED)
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
