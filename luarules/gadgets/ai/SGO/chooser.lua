shard_include("utility")
shard_include("debug_gm")

--what the two deciders of the team that choose by a utility have in common (order 89): ManagementTM (the economy) and
--LabsTM (the labs and their lots) are made from it. Not a module of its own. A class made from it has:
--OPTIONS: every option (a building, a lot of the labs) has a name, a family (build with its job, what
--BuildersTM builds, and pending, how many may be under way at once, none if not given; batch with its type) and a few
--CONSIDERATIONS, each a datum passed through a curve from 0 to 1 (Utility); its score is their
--product by the weight of the option (WEIGHTS), and a consideration at 0 is a veto. The intents are the options by score
--INPUTS: the data, a small function each, and INPUT_ORDER, their names in the order they are worked out: an input that
--reads another one reads it with Input, and comes after it in INPUT_ORDER (in the refresh, one that comes later still
--has its value of before); GROUP_INPUTS: the ones that depend on who picks. An option may read an input of the other
--decider, asked to it (OTHER, its internal name), not worked out here
--curves from 0 to 1 of a datum x. linear: 0 at from, 1 at to; inverse: the other way; soft: as linear, smooth at both
--ends. floor (optional) is the least a curve gives: over 0, it is no veto;
--ceiling (optional, 1 if not given) the most.
--A consideration any is the most of its considerations (an "or"), all is their product (an "and"); both with a floor
Chooser = class(Module)

Chooser.GROUP_INPUTS = {} ---@type table<string, boolean?>

local spGetGameFrame = Spring.GetGameFrame

function Chooser:initChoices()
	self.teamId = self.ai.id ---@type integer
	self.VALUES = {} ---@type table<string, number> input -> its value for the team, at valuesFrame
	self.valuesFrame = -1 ---@type integer
	self.INPUT_FRAME = {} ---@type table<string, integer?> input -> the frame it was worked out alone at (Input)
	self.INTENTS = {} ---@type table[] the options scored for the team, the highest first
	self.intentCount = 0 ---@type integer the ones over 0
	for rank, OPTION in ipairs(self.OPTIONS) do
		self.INTENTS[rank] = self:newRecord(OPTION, rank)
	end
	local WEIGHTS = {} ---@type table<string, number> of the team: a copy of the ones of the class
	for name, weight in pairs(self.WEIGHTS) do
		WEIGHTS[name] = weight
	end
	self.WEIGHTS = WEIGHTS
	self.BUILDERS = { who = "builders" } --who the line of the builders is about
	self.LOOKED = nil ---@type table? the first intent to build at the last look
end

function Chooser:newRecord(OPTION, rank)
	return {
		OPTION = OPTION,
		rank = rank, --its place in OPTIONS
		name = OPTION.name,
		family = OPTION.family,
		job = OPTION.job,
		type = OPTION.type,
		pending = OPTION.pending,
		score = 0,
		VALUES = {}, --consideration -> the datum (of an any or all, of the one that decides)
		RESULTS = {}, --consideration -> what its curve gave
		NAMES = {}, --consideration -> the input of its datum
	}
end

-- what the executors ask

--the options for the team, the highest score first: records with name, family, job, type, mode, pending (how many of
--its buildings may be under way, nil no limit) and score; and how many have a score over 0. Do not change them
function Chooser:Intents()
	self:refresh(false)
	return self.INTENTS, self.intentCount
end

function Chooser:firstBuild() --the record of the first intent to build, nil if none
	for n = 1, self.intentCount do
		local RECORD = self.INTENTS[n] --[[@as table]]
		if RECORD.family == "build" then
			return RECORD
		end
	end
end

-- the turn

--in the turn, only with DebugGM.LINES.tacticStats: a line when the first intent to build has changed, by the intents as
--last worked out for who asked them (Intents, Input): a line works out nothing, as an input may choose (LabsTM:NewLab)
function Chooser:look()
	if not DebugGM.LINES.tacticStats then
		return
	end
	local now = self:firstBuild()
	if now and now ~= self.LOOKED then
		self:writeLine(self.BUILDERS, now, self.INTENTS, "build")
	end
	self.LOOKED = now
end

--before any input of the frame is read: what the module drops first (LabsTM: the spending out of its window)
function Chooser:dropOld(_) end

--the inputs of the team and the intents, once a frame unless forced
function Chooser:refresh(force)
	local frame = spGetGameFrame()
	if not force and frame == self.valuesFrame then
		return
	end
	self.valuesFrame = frame
	self:dropOld(frame)
	local VALUES, INPUTS, AT = self.VALUES, self.INPUTS, self.INPUT_FRAME
	for _, name in ipairs(self.INPUT_ORDER) do --but the ones worked out alone in the frame (Input), unless forced
		if force or AT[name] ~= frame then
			VALUES[name] = (INPUTS[name] --[[@as fun(self: table): number]])(self)
		end
	end
	local LIST, count = self.INTENTS, 0
	for n = 1, #LIST do
		local RECORD = LIST[n]
		RECORD.pending = RECORD.OPTION.pending
		self:score(RECORD, nil)
		count = count + (RECORD.score > 0 and 1 or 0)
	end
	self:sort(LIST)
	self.intentCount = count
end

--the value of an input of the team, worked out once a frame: of the refresh of the frame if there was one, else of
--this input alone, that the refresh of the frame does not work out again. For who reads one input and needs no intent
function Chooser:Input(name)
	local frame = spGetGameFrame()
	if frame ~= self.valuesFrame and frame ~= self.INPUT_FRAME[name] then
		self:dropOld(frame)
		self.VALUES[name] = (self.INPUTS[name] --[[@as fun(self: table): number]])(self)
		self.INPUT_FRAME[name] = frame
	end
	return self.VALUES[name]
end

function Chooser:Last(name) --the input as last worked out, 0 if never: for a line or a drawing
	return self.VALUES[name] or 0
end

--the datum of an input for a consideration (Utility.Consider): of the group or the lab CONTEXT for the inputs of a
--group, else the value of the refresh; of the other decider for an input of it
function Chooser.ReadInput(self, input, CONTEXT)
	local INPUT = self.INPUTS[input]
	if not INPUT then
		return self.ai[self.OTHER]:Input(input)
	elseif CONTEXT and self.GROUP_INPUTS[input] then
		return INPUT(self, CONTEXT)
	end
	return self.VALUES[input]
end

--as Input, for a line of the black box: an input not worked out yet in the frame stays so, for who chooses by it later in
--the frame. Not for one that reads other inputs (Input keeps them)
function Chooser:Peek(name)
	local frame = spGetGameFrame()
	if frame == self.valuesFrame or frame == self.INPUT_FRAME[name] then
		return self.VALUES[name]
	end
	return (self.INPUTS[name] --[[@as fun(self: table): number]])(self)
end

--the product of the considerations by the weight of the option (Utility.Score); the inputs of a group or a lab from
--CONTEXT
function Chooser:score(RECORD, CONTEXT)
	local weight = self.WEIGHTS[RECORD.name] or 0
	RECORD.score = Utility.Score(RECORD, RECORD.OPTION.CONSIDERATIONS, weight, Chooser.ReadInput, self, CONTEXT)
end

local function lowerRank(a, b) --of two records as high, the first of OPTIONS first
	return a.rank < b.rank
end

function Chooser:sort(LIST) --by score, the highest first (Utility.Sort); of two as high, the first of OPTIONS first
	Utility.Sort(LIST, #LIST, lowerRank)
end

-- the line of a choice

local function recordName(RECORD)
	return RECORD.name
end

--"[SGO <family>] team=1 frame=900 who=lab:600 chose=batch:light score=0.62 top=batch:light:0.62,batch:scout:0.40,...
--why=armyShare:0.31>0.95,...": the line of the choice (Utility.ChoiceLine), the top of LIST of family, if given
function Chooser:writeLine(who, RECORD, LIST, family)
	local keep = family and function(OTHER)
		return OTHER.family == family
	end or nil
	local CONSIDERATIONS = RECORD.OPTION.CONSIDERATIONS
	local frame = spGetGameFrame()
	local text = Utility.ChoiceLine(
		self.lineFamily,
		self.teamId,
		frame,
		who.who or "-",
		RECORD.name,
		RECORD,
		CONSIDERATIONS,
		LIST,
		#LIST,
		recordName,
		keep
	)
	Spring.Echo(text)
end
