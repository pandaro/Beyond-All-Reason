shard_include("behaviour")
BehaviourFactory = class(AIBase)

shard_include("behaviours")

-- these get no behaviours
local inactive = {
	armsolar = true,
	-- armamb = true,
	-- armanni = true,
	armbeamer = true,
	-- armbrtha = true,
	armcir = true,
	armclaw = true,
	-- armemp = true,
	armflak = true,
	armguard = true,
	armhlt = true,
	armllt = true,
	armferret = true,
	armpb = true,
	armrl = true,
	-- armvulc = true,
	armadvsol = true,
	armafus = true,
	armgeo = true,
	armageo = true,
	armuwgeo = true,
	armuwageo = true,
	armamex = true,
	armckfus = true,
	armestor = true,
	armfus = true,
	armgmm = true,
	armmakr = true,
	armmex = true,
	armmmkr = true,
	armmoho = true,
	armmstor = true,
	armwin = true,
	armarad = true,
	armdf = true,
	armdrag = true,
	armeyes = true,
	armfort = true,
	armgate = true,
	armjamt = true,
	armmine1 = true,
	armmine2 = true,
	armmine3 = true,
	armrad = true,
	armtarg = true,
	armveil = true,
	armatl = true,
	armdl = true,
	armfflak = true,
	armfhlt = true,
	armfrock = true,
	armfrt = true,
	armgplat = true,
	armtl = true,
	armfmkr = true,
	armtide = true,
	armuwadves = true,
	armuwadvms = true,
	armuwes = true,
	armuwms = true,
	armuwfus = true,
	armuwmme = true,
	armuwmmm = true,
	armason = true,
	armfatf = true,
	armfdrag = true,
	armfgate = true,
	armfmine3 = true,
	armfrad = true,
	armsonar = true,

	-- corbhmth = true,
	-- corbuzz = true,
	-- cordoom = true,
	corerad = true,
	corexp = true,
	corflak = true,
	corhllt = true,
	corhlt = true,
	-- corint = true,
	corllt = true,
	cormadsam = true,
	cormaw = true,
	cormexp = true,
	corpun = true,
	corrl = true,
	-- cortoast = true,
	corvipe = true,
	coradvsol = true,
	corafus = true,
	corageo = true,
	coruwageo = true,
	corestor = true,
	corfus = true,
	corgeo = true,
	coruwgeo = true,
	cormakr = true,
	cormex = true,
	cormmkr = true,
	cormoho = true,
	cormstor = true,
	corsolar = true,
	corwin = true,
	corarad = true,
	cordrag = true,
	coreyes = true,
	corfort = true,
	corgate = true,
	corjamt = true,
	cormine1 = true,
	cormine2 = true,
	cormine3 = true,
	cormine4 = true,
	corrad = true,
	corsd = true,
	corshroud = true,
	cortarg = true,
	coratl = true,
	cordl = true,
	corenaa = true,
	corfhlt = true,
	corfrock = true,
	corfrt = true,
	corgplat = true,
	cortl = true,
	corfmkr = true,
	cortide = true,
	coruwadves = true,
	coruwadvms = true,
	coruwes = true,
	coruwms = true,
	coruwfus = true,
	coruwmme = true,
	coruwmmm = true,
	corason = true,
	corfatf = true,
	corfdrag = true,
	corfgate = true,
	corfmine3 = true,
	corfrad = true,
	corsonar = true,
}

function BehaviourFactory:Init()
	--
end

function BehaviourFactory:AddBehaviours(unit)
	if unit == nil then
		self.game:SendToConsole(
			"Warning: Shard BehaviourFactory:AddBehaviours was asked to provide behaviours to a nil unit"
		)
		return
	end
	if inactive[unit:Internal():Name()] then
		return
	end
	-- add behaviours here
	-- unit:AddBehaviour(behaviour)
	local b = behaviours[unit:Internal():Name()]
	if b == nil then
		b = defaultBehaviours(unit, ai)
	end
	for i, behaviour in ipairs(b) do
		t = behaviour()
		t:SetAI(ai)
		t:SetUnit(unit)
		t:Init()
		unit:AddBehaviour(t)
	end
end
