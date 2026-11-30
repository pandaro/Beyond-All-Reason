shard_include("behaviour")
BehaviourFactory = class(AIBase)

function BehaviourFactory:Init()
	self.DebugEnabled = false
	self.behaviours = shard_include("behaviours") --unit name -> list of behaviour classes
end

function BehaviourFactory:AddBehaviours(unit) --give the unit the behaviours listed for its name, if any
	if not unit then
		self:Warn("AddBehaviours was asked to provide behaviours to a nil unit")
		return
	end
	local list = self.behaviours[unit:Internal():Name()]
	if not list then
		return
	end
	for _, behaviourClass in ipairs(list) do
		local behaviour = behaviourClass()
		behaviour:SetAI(self.ai)
		behaviour:SetUnit(unit)
		behaviour:Init()
		unit:AddBehaviour(behaviour)
	end
end
