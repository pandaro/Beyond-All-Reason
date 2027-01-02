--the posts of the builders (order 49, pandaro: better to finish a few things fast than to start many). Methods of
--BuildersTM (builders_tm.lua). After the opening a few builders have a post (BuildersB.post), the others help.
--Level 1, the commander not counted, filled in this order (order 57, pandaro): one eco; up to 3 expanders; one static; a
--second eco, only with more than 5 builders in all (levels 1 and 2, the commander not counted); the others help. Level 2:
--mex, eco, static (order 50, pandaro: one on mex); order 72
--(pandaro: no helper of level 2; block 2: but the one of the extractors with no job, that follows the static of level 2:
--t2Job; order 135: and the one of the eco with no job, that follows another eco of level 2: t2EcoJob)
--then again mex, eco, static..., so that every builder of level 2 has one. A builder of a
--post keeps it: it loses it dead, fled (AlliesAM:Fled), or given to an ally; an expander only dead or given (fled, it expands
--again when back). An empty post is taken by the helper of its level closest to where the one that held it left it; an
--expander by the helper closest to a free and safe spot (PlacementTM:SafeSpots); else by the first out. An expander with
--no extractor nor geothermal keeps its post and helps meanwhile: it looks at the extractors again when a builder
--finishes a job (Ready).
--A helper follows one builder with one order (follow: a guard): the static (of level 2, else of level 1, else the
--commander as the static, CommanderTM), the first of
--the extractors of level 2, the eco (of level 2, else of level 1): the one with the highest need / (1 + buildpower of
--its helpers / its own buildpower); of two as high the one with less help, then static, extractors, eco. An expander of
--level 1 only when every other with a need over 0 has helpers with its own buildpower at least (half of its time is
--the road). The needs, 0 to 1: static, the enemy over the enemy and ours that may fire at it (ControlAM:MetalAt, order 50);
--extractors, the ones to upgrade over our finished ones; eco, the energy missing from the storage or the
--metal stored, the higher (energy short, or nobody spends the metal).
--A helper changes only when the one it follows dies, flees or has no job (leads), when it takes a post, or when the
--builder of level 2 of the static or the eco comes out (the helpers of the one of level 1 go to it, once); behind an
--expander it chooses again at every extractor done. A line post at every change, a line posts a minute

local FIRST_EXPANDERS = 3 --the expanders (order 57, pandaro: posts 2 to 4)
local SECOND_ECO = 5 --a second eco with more builders than these in all (order 57, pandaro)
local NO_BUILDERS = {} ---@type table[]
local NEEDS = { "static", "mex", "eco" } ---@type string[] the kinds a helper follows, in the order of two as high

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame

function BuildersTM:initPosts()
	self.LEFT_X, self.LEFT_Z, self.LEFT_WHY = {}, {}, {} ---@type table<string, number>, table<string, number>, table<string, string> level..post -> where and why its holder left it
	self.eco1, self.static1 = nil, nil ---@type table?, table? the eco and the static of level 1
	self.t2Mex, self.t2Eco, self.t2Static = nil, nil, nil ---@type table?, table?, table? the leaders of level 2
	self.postsFrame = 0 ---@type integer the frame of the last line posts
	self.T2_OUT = {} ---@type integer[] the unit IDs of the advanced builders out, in order
	self.firstMex = 0 ---@type integer the advanced extractors started by the first advanced builder
end

local function levelOf(builder)
	return LotsGM.IsAdvanced(builder.UNIT) and 2 or 1
end

-- the roles

--after the opening a builder of level 1 has a post or helps (see the top): eco, expansion, static, or helper. An eco
--builder makes the jobs of the eco, never towers nor extractors; one of the expansion takes the next extractor
--(PlacementTM:nextMex), the first tower of NEXT and the towers of StaticTM in our area, and does not come back to
--the base for its jobs; a static the defences of the front and the rest of the role support of STAI (staticJob). The
--commander works only where the team may (TacticTM:MayWork; order 43: CommanderTM)

--the role of a builder: the commander of the expansion while it expands, else commander; an advanced builder is
--advanced; in the opening a builder of level 1 is of the opening; after it, its post (eco, expansion, static) or helper
--(BuildersB.post)
function BuildersTM:BuilderRole(builder)
	if builder.isCommander then
		return self.ai.commandertm:Step(builder.id) == 1 and "expansion" or "commander"
	elseif LotsGM.IsAdvanced(builder.UNIT) then
		return "advanced"
	elseif not self.ai.managementtm:OpeningOver() then
		return "opening"
	end
	return builder.post or "helper"
end

--the builder expands now, whatever unit it is (order 96, pandaro: the rules look at the role of the moment, not at the
--name): the post of the extractors, of level 1 or 2, or the commander at that step
function BuildersTM:Expands(builder)
	return builder.post == "mex" or self:BuilderRole(builder) == "expansion"
end

--a builder of a post or a helper: not the commander, out (exit), not fled, not on its way to an ally
function BuildersTM:counted(builder) --order 60: not an engineer (engineerJob)
	return not builder.isCommander
		and not builder.engineer
		and builder.exit ~= nil
		and not self.ai.alliesam:Fled(builder.id)
		and self.ai.labstm.T2.GIFT.unitID ~= builder.id
end

--order 60 (pandaro): the legal number of the builders of level 1, the first five posts (one eco, up to 3
--expanders, one static); and the builders of level 1 alive, in a lab too, the commander not counted
function BuildersTM:LegalBuilders()
	local alive = 0
	for _, builder in ipairs(self.LIST) do
		alive = alive + ((not builder.isCommander and levelOf(builder) == 1) and 1 or 0)
	end
	return 2 + FIRST_EXPANDERS, alive
end

function BuildersTM:Crew() --the builders of level 1 out, not the commander, not fled (counted)
	local count = 0
	for _, builder in ipairs(self.LIST) do
		count = count + ((levelOf(builder) == 1 and self:counted(builder)) and 1 or 0)
	end
	return count
end

function BuildersTM:allBuilders() --the builders of level 1 and 2 out, not the commander, not fled (counted)
	local count = 0
	for _, builder in ipairs(self.LIST) do
		count = count + (self:counted(builder) and 1 or 0)
	end
	return count
end

--the posts again (see the top) after the opening: the ones left, the empty ones taken. finisher: the builder that
--finished a job (Ready), the expanders with no extractor look again. With the opening open the ones of level 1 stay as
--they are; the ones of level 2, that do not play it, go on (order 95)
function BuildersTM:posts(finisher)
	local over = self.ai.managementtm:OpeningOver()
	local gift = self.ai.labstm.T2.GIFT.unitID
	for _, builder in ipairs(self.LIST) do
		local looked = builder.post and (over or levelOf(builder) == 2)
		if looked and builder.id == gift then
			self:leavePost(builder, "gift")
		elseif looked and builder.post ~= "expansion" and self.ai.alliesam:Fled(builder.id) then
			self:leavePost(builder, "fled")
		end
	end
	if over then
		self:fill(1, "eco", 1)
		self:fill(1, "expansion", FIRST_EXPANDERS)
		self:fill(1, "static", 1)
		if self:allBuilders() > SECOND_ECO then
			self:fill(1, "eco", 2)
		end
	end
	for count = 1, self:holders(2, nil) + self:holders(2, "mex") do --order 72: one more of each, until none is left
		self:fill(2, "mex", count)
		self:fill(2, "eco", count)
		self:fill(2, "static", count)
	end
	if finisher then
		self:expandAgain()
	end
	self:leaders()
end

function BuildersTM:leavePost(builder, why) --dead, fled or given: where it left the post, for the one that takes it
	local key = levelOf(builder) .. builder.post
	local x, _, z = spGetUnitPosition(builder.id)
	self.LEFT_X[key], self.LEFT_Z[key], self.LEFT_WHY[key] = x, z, why
	self:setPost(builder, nil, why)
end

--the builders of the level with the post, how many
function BuildersTM:holders(level, post)
	local count = 0
	for _, builder in ipairs(self.LIST) do
		if builder.post == post and levelOf(builder) == level then
			count = count + 1
		end
	end
	return count
end

function BuildersTM:holder(level, post) --the first out of the builders of the level with the post, nil if none
	local best = nil ---@type table?
	for _, builder in ipairs(self.LIST) do
		if builder.post == post and levelOf(builder) == level and (not best or builder.exit < best.exit) then
			best = builder
		end
	end
	return best
end

--the post taken by helpers of the level up to count holders (see the top)
function BuildersTM:fill(level, post, count)
	local key = level .. post
	for _ = self:holders(level, post) + 1, count do
		local x, z, why = self.LEFT_X[key], self.LEFT_Z[key], self.LEFT_WHY[key]
		local best = nil ---@type table?
		if post == "expansion" then
			best, why = self:spotHelper(), why or "short"
		elseif x then
			best = self:closestHelper(level, x, z)
		end
		best = best or self:firstHelper(level)
		if not best then
			return
		end
		why = why or "fill"
		self.LEFT_X[key], self.LEFT_Z[key], self.LEFT_WHY[key] = nil, nil, nil
		self:setPost(best, post, why)
	end
end

function BuildersTM:firstHelper(level) --the helper of the level out first, nil if none
	local best = nil ---@type table?
	for _, builder in ipairs(self.LIST) do
		if not builder.post and levelOf(builder) == level and self:counted(builder) then
			if not best or builder.exit < best.exit then
				best = builder
			end
		end
	end
	return best
end

function BuildersTM:closestHelper(level, x, z) --the helper of the level closest to x, z, nil if none
	local best, least = nil, math.huge ---@type table?, number
	for _, builder in ipairs(self.LIST) do
		if not builder.post and levelOf(builder) == level and self:counted(builder) then
			local bx, _, bz = spGetUnitPosition(builder.id)
			local distance = bx and (bx - x) ^ 2 + (bz - z) ^ 2 or math.huge
			if distance < least or not best then
				best, least = builder, distance
			end
		end
	end
	return best
end

function BuildersTM:spotHelper() --the helper of level 1 closest to a free and safe spot, nil if none or no spot
	if not self:firstHelper(1) then --before the spots, that are long to count
		return nil
	end
	local placementtm, buildingstm = self.ai.placementtm, self.ai.buildingstm
	local best, least = nil, math.huge ---@type table?, number
	for n = 1, placementtm:SafeSpots() do
		local x, z = buildingstm:SpotAt(placementtm.SAFE_LIST[n])
		local helper = self:closestHelper(1, x, z)
		local hx, _, hz = spGetUnitPosition(helper and helper.id or -1)
		local distance = hx and (hx - x) ^ 2 + (hz - z) ^ 2 or math.huge
		if helper and (distance < least or not best) then
			best, least = helper, distance
		end
	end
	return best
end

--the builder takes the post (nil: a helper), a line post. One that takes a post leaves what it helps: its job at the
--next turns
function BuildersTM:setPost(builder, post, why)
	local from = builder.post
	builder.post = post
	if post and (builder.job == "follow" or builder.helping) then
		self:release(builder)
		builder:Wait()
	end
	if DebugGM.BLACKBOX then
		local text = string.format(
			"unit=%d level=%d from=%s to=%s why=%s",
			builder.id,
			levelOf(builder),
			from or "helper",
			post or "helper",
			why
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "post", text)
	end
end

--the expanders of level 1 that help, with no extractor: an extractor or a geothermal again if there is one
function BuildersTM:expandAgain()
	for _, builder in ipairs(self.LIST) do
		if builder.post == "expansion" and builder.job == "follow" and levelOf(builder) == 1 then
			if self:tryGeo(builder) or self:expanderMex(builder) then
				self:pairStart(builder) --the extractor kept for its radar (expanderRadar), as in assign
			end
		end
	end
end

--the leaders: the eco and the static of level 1, the ones of level 2. A builder of level 2 of the static or of the eco
--that comes out takes the helpers of the one of level 1 (once)
function BuildersTM:leaders()
	self.eco1, self.static1 = self:holder(1, "eco"), self:holder(1, "static")
	self.t2Mex = self:holder(2, "mex")
	local t2Static, t2Eco = self:holder(2, "static"), self:holder(2, "eco")
	if t2Static and t2Static ~= self.t2Static then
		self:passHelpers(self.static1, t2Static)
	end
	if t2Eco and t2Eco ~= self.t2Eco then
		self:passHelpers(self.eco1, t2Eco)
	end
	self.t2Static, self.t2Eco = t2Static, t2Eco
end

function BuildersTM:passHelpers(from, to) --the helpers of from follow to
	for _, builder in ipairs(self.LIST) do
		if from and builder.job == "follow" and builder.leaderID == from.id and not builder.isCommander then
			self:follow(builder, to)
		end
	end
end

--the builder follows the leader, with one order; true
function BuildersTM:follow(builder, leader)
	if builder.job == "follow" and builder.leaderID == leader.id then
		return true
	end
	self:release(builder)
	builder:Follow(leader.id)
	builder.need, builder.checkFrame = "follow", spGetGameFrame() --order 60: an eco looks at its jobs again (ecoRecheck)
	return true
end

--a builder leads: alive, not fled, with a job (not waiting, not following, not helping a builder of ours: order 57,
--two that follow each other)
function BuildersTM:leads(leader)
	return leader ~= nil
		and self.BUILDERS[leader.id] == leader
		and not self.ai.alliesam:Fled(leader.id)
		and not leader.waiting
		and leader.job ~= nil
		and leader.job ~= "follow"
		and not (leader.job == "assist" and self.BUILDERS[leader.buildingID or 0])
end

function BuildersTM:helpPower(leader, except) --the buildpower of the builders that follow leader, but except
	local power = 0
	for _, builder in ipairs(self.LIST) do
		if builder ~= except and builder.job == "follow" and builder.leaderID == leader.id then
			power = power + (builder.UNIT.buildSpeed or 0)
		end
	end
	return power
end

--the builder that the helper follows for kind, if it leads; nil. Order 57: a helper of level 2 only one of level 2, or
--the commander
function BuildersTM:leaderOf(kind, helper)
	local first, second = nil, nil ---@type table?, table?
	if kind == "static" then
		first, second = self.t2Static, self.static1
	elseif kind == "mex" then
		first = self.t2Mex
	else
		first, second = self.t2Eco, self.eco1
	end
	if self:leads(first) then
		return first
	elseif self:leads(second) and levelOf(helper) == 1 then
		return second
	end
	local commander = kind == "static" and not second and self:Commander() --order 49: the commander is the static
	local front = commander and self.ai.commandertm:Step(commander.id) == 2
	return front and self:leads(commander) and commander or nil
end

--the need of kind at leader, 0 to 1 (see the top)
function BuildersTM:needOf(kind, leader)
	if kind == "static" then
		local x, _, z = spGetUnitPosition(leader.id)
		if not x then
			return 0
		end
		local foes, ours = self.ai.controlam:MetalAt(x, z, "seen")
		return foes > 0 and foes / (foes + ours) or 0
	elseif kind == "mex" then
		local defID = self:DefOf(leader, "mex2")
		local total, pending = self.ai.buildingstm:Count() --ours finished: total - pending
		return defID and total > pending and self.ai.buildingstm:UpgradeCount(defID) / (total - pending) or 0
	end
	local economytm = self.ai.economytm
	local short, still = 1 - economytm:Part("energy", 1), economytm:Part("metal", 0)
	return math.max(short, still, 0)
end

--a builder that flies follows none whose job is past the line (order 148, pandaro: TacticTM:FlyerMay)
function BuildersTM:mayFollow(builder, leader)
	return not leader.x or self.ai.tactictm:FlyerMay(builder.UNIT, leader.x, leader.z)
end

--the one a helper follows (see the top): the builder, and its kind (static, mex, eco, expansion); nil if none
function BuildersTM:helpTarget(builder)
	local best, bestKind, bestValue, bestHelp = nil, nil, -1, math.huge ---@type table?, string?, number, number
	local enough = true
	for _, kind in ipairs(NEEDS) do
		local leader = self:leaderOf(kind, builder)
		if leader and leader ~= builder and self:mayFollow(builder, leader) then
			local need, power = self:needOf(kind, leader), math.max(leader.UNIT.buildSpeed or 0, 1)
			local help = self:helpPower(leader, builder)
			local value = need / (1 + help / power)
			enough = enough and (need <= 0 or help >= power)
			if value > bestValue or value == bestValue and help < bestHelp then
				best, bestKind, bestValue, bestHelp = leader, kind, value, help
			end
		end
	end
	local expander = enough and levelOf(builder) == 1 and self:expanderToHelp(builder)
	if expander then
		return expander, "expansion"
	end
	return best, bestKind
end

--the expander of level 1 that leads with the least help, then the closest; nil if none
function BuildersTM:expanderToHelp(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	local best, bestHelp, least = nil, math.huge, math.huge ---@type table?, number, number
	for _, other in ipairs(self.LIST) do
		local expander = other ~= builder and other.post == "expansion" and levelOf(other) == 1
		if expander and self:leads(other) and self:mayFollow(builder, other) then
			local help = self:helpPower(other, builder)
			local ox, _, oz = spGetUnitPosition(other.id)
			local distance = x and ox and (ox - x) ^ 2 + (oz - z) ^ 2 or math.huge
			if help < bestHelp or help == bestHelp and distance < least then
				best, bestHelp, least = other, help, distance
			end
		end
	end
	return best
end

--a helper (or an expander with no extractor) follows the one of helpTarget: true if so
function BuildersTM:helpJob(builder)
	local leader, kind = self:helpTarget(builder)
	if not leader then
		return false
	end
	self:follow(builder, leader)
	builder.need = "help:" .. kind
	return true
end

--the builders that follow the expander of level 1 that finished an extractor choose again (at the next turns)
function BuildersTM:extractorDone(expander)
	for _, builder in ipairs(self.LIST) do
		if builder.job == "follow" and builder.leaderID == expander.id and not builder.isCommander then
			self:release(builder)
			builder:Wait()
		end
	end
end

--every turn: the builders that follow one that does not lead any more choose again (at the next turns); the line of the
--minute
function BuildersTM:postsTurn(frame)
	for _, builder in ipairs(self.LIST) do
		if
			builder.job == "follow"
			and builder.ready
			and not self.ai.alliesam:Fled(builder.id)
			and not builder.isCommander
		then
			local leader = self.BUILDERS[builder.leaderID or 0]
			if not self:leads(leader) then
				self:release(builder)
				builder:Wait()
			end
		end
	end
	self:postsMinute(frame)
end

--the helpers of level 1 and of level 2 of the leader, but the commander; 0, 0 without
function BuildersTM:helpersOf(leader)
	local one, two = 0, 0
	for _, builder in ipairs(self.LIST) do
		if leader and builder.job == "follow" and builder.leaderID == leader.id and not builder.isCommander then
			one, two = one + (levelOf(builder) == 1 and 1 or 0), two + (levelOf(builder) == 2 and 1 or 0)
		end
	end
	return one, two
end

function BuildersTM:helpersText(leader) --"1/0", of helpersOf
	local one, two = self:helpersOf(leader)
	return one .. "/" .. two
end

--"[SGO bb] <frame> <team> posts n=3 eco2=0 static=21 expanders=22,23,25 eco=24 t2mex=41 t2eco=0 t2static=0
--hstatic=1/0 hexp=0/0 heco=2/0 ht2mex=1/1 ht2eco=0/0 ht2static=0/0 hcommander=0/0 commander=expansion" a minute: the
--posts (0 if none), the helpers of level 1/2 of each (hexp: of all the expanders of level 1), what the commander does
function BuildersTM:postsMinute(frame)
	if not DebugGM.BLACKBOX or frame < self.postsFrame + Toolbox.MINUTE then
		return
	end
	self.postsFrame = frame
	local EXPANDERS, HELP = {}, { 0, 0 }
	for _, builder in ipairs(self.LIST) do
		if builder.post == "expansion" and levelOf(builder) == 1 then
			EXPANDERS[#EXPANDERS + 1] = builder.id
			local one, two = self:helpersOf(builder)
			HELP[1], HELP[2] = HELP[1] + one, HELP[2] + two
		end
	end
	local function id(builder)
		return builder and builder.id or 0
	end
	local commander = self:Commander()
	local text = string.format(
		"n=%d eco2=%d static=%d expanders=%s eco=%d t2mex=%d t2eco=%d t2static=%d hstatic=%s hexp=%d/%d"
			.. " heco=%s ht2mex=%s ht2eco=%s ht2static=%s hcommander=%s commander=%s",
		FIRST_EXPANDERS,
		id(self:secondEco()),
		id(self.static1),
		#EXPANDERS > 0 and table.concat(EXPANDERS, ",") or "0",
		id(self.eco1),
		id(self.t2Mex),
		id(self.t2Eco),
		id(self.t2Static),
		self:helpersText(self.static1),
		HELP[1],
		HELP[2],
		self:helpersText(self.eco1),
		self:helpersText(self.t2Mex),
		self:helpersText(self.t2Eco),
		self:helpersText(self.t2Static),
		self:helpersText(commander),
		self:commanderText()
	)
	DebugGM.BB(frame, self.teamId, "posts", text)
end

function BuildersTM:secondEco() --the eco of level 1 out second, nil if none
	local second = nil ---@type table?
	for _, builder in ipairs(self.LIST) do
		if builder.post == "eco" and levelOf(builder) == 1 and builder ~= self.eco1 then
			second = (not second or builder.exit < second.exit) and builder or second
		end
	end
	return second
end

function BuildersTM:commanderText() --what the commander does, for the line posts: home, else its step (CommanderTM)
	local commander = self:Commander()
	if not commander then
		return "none"
	end
	return self.ai.alliesam:Fled(commander.id) and "home" or self.ai.commandertm:StepName(commander.id)
end

-- the builders of level 2

function BuildersTM:T2BuilderOut(builder) --an advanced builder is out
	local LIST = self.T2_OUT
	LIST[#LIST + 1] = builder.id
	self.ai.labstm:t2Line("builder", string.format("unit=%d name=%s builders=%d", builder.id, builder.UNIT.name, #LIST))
end

--the builder is the first advanced one, and has started fewer than Openings.T2_FIRST_MEX advanced extractors: it makes
--them before anything else
function BuildersTM:FirstT2Mex(builder)
	return self.T2_OUT[1] == builder.id and self.firstMex < Openings.T2_FIRST_MEX
end

function BuildersTM:T2MexStarted(builder) --an advanced builder started an advanced extractor
	if self.T2_OUT[1] == builder.id then
		self.firstMex = self.firstMex + 1
	end
end

--order 89 (pandaro): a big yard open (ManagementTM:Yards) that no builder works on, the first opened first: the first
--builder of level 2 free that reaches it finishes it, before any other job, or it would keep the other yards closed
--forever; not one fled, and an eco of level 2 that waits before the others. True if taken
function BuildersTM:resumeYard(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	if self.ai.alliesam:Fled(builder.id) or not x then
		return false
	end
	local managementtm = self.ai.managementtm
	for _, YARD in ipairs(managementtm:Yards()) do
		local CARD = YARD.id and not self:builderOf(YARD.id) and self.ai.alliesam:Unit(YARD.id) ---@type table?
		if CARD and self:mayHelp(builder, x, z, CARD.x, CARD.z, CARD.UNIT) and not self:ecoWaits(builder, CARD) then
			builder:Assist(YARD.id, false)
			builder.need = "yard"
			managementtm:YardResumed(YARD, builder)
			return true
		end
	end
	return false
end

--order 95: a lab of ours of level 1 or 2 under way that no builder works on (its own died, or fled): the builder finishes
--it, before any other job, or it would stop the pushes and the labs (LabsTM: t2Building) and no other would be made; not
--one fled. The lab of level 3 is a big yard (resumeYard). D95-21 (pandaro, as S8): the commander takes up one left only
--if no builder can finish it (labFinisher). True if taken
function BuildersTM:resumeLab(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	if self.ai.alliesam:Fled(builder.id) or not x then
		return false
	end
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "factory")) do
		local yard = CARD.x and not CARD.finished and not LotsGM.IsT3(CARD.UNIT)
		local left = yard and not self:builderOf(CARD.id)
		left = left and (not builder.isCommander or not self:labFinisher(CARD))
		if left and self:mayHelp(builder, x, z, CARD.x, CARD.z, CARD.UNIT) then
			builder:Assist(CARD.id, false)
			builder.need = "resumelab"
			return true
		end
	end
	return false
end

--a builder of ours, not the commander, can finish the lab under way CARD: one that goes for it (counted) and may help it
--where it is (mayHelp: an expander or a static not in the base)
function BuildersTM:labFinisher(CARD)
	for _, other in ipairs(self.LIST) do
		local x, _, z = spGetUnitPosition(other.id)
		if x and self:counted(other) and self:mayHelp(other, x, z, CARD.x, CARD.z, CARD.UNIT) then
			return true
		end
	end
	return false
end

--order 95: a tower of the ground of ours under way that no builder works on (its own died, or fled), the first of the
--list: the builder finishes it before it votes another (frontTower). Not a light one (order 96: as before, but it is no
--more only the one that kept the others closed); only if it
--may make that tower there (mayDefend), the place is safe (ControlAM:SafeAt) and so is the shortest road (it goes by a
--guard, straight). The guns of LongGuns too, after the towers (order 131). Not one fled. True if taken, a line bigtower
--resume
function BuildersTM:resumeTower(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	if self.ai.alliesam:Fled(builder.id) or not x then
		return false
	end
	local statictm, controlam = self.ai.statictm, self.ai.controlam
	for _, towerKey in ipairs(statictm.TOWER_KEYS) do
		for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, towerKey)) do
			local class = statictm:classOf(CARD.UNIT.defId)
			local kind = class == "medium" or class == "heavy" or class == "popup" or LongGuns[CARD.UNIT.name]
			local left = kind and CARD.x and not CARD.finished and not self:builderOf(CARD.id)
			if
				left
				and self:mayDefend(builder, CARD.UNIT.defId, CARD.x, CARD.z)
				and controlam:SafeAt(builder.UNIT, CARD.x, CARD.z, builder.id)
				and controlam:SafeRoad(builder.UNIT, x, z, CARD.x, CARD.z, builder.id) == 0
			then
				builder:Assist(CARD.id, false)
				builder.need = "resumetower"
				statictm:bigLine("resume", CARD.id, "by=" .. builder.id)
				return true
			end
		end
	end
	return false
end

--the builder is not an eco, and an eco of level 2 waits for a job and reaches the building CARD
function BuildersTM:ecoWaits(builder, CARD)
	for _, other in ipairs(builder.post ~= "eco" and self.LIST or NO_BUILDERS) do
		if other.post == "eco" and other.waiting and not self.ai.alliesam:Fled(other.id) and levelOf(other) == 2 then
			local x, _, z = spGetUnitPosition(other.id)
			if x and self:mayHelp(other, x, z, CARD.x, CARD.z, CARD.UNIT) then
				return true
			end
		end
	end
	return false
end

--order 62 (pandaro): the lab of level 3 when it is due (LabsTM:T3Due), by a builder of level 2 that builds it, the eco
--of level 2 first (another only without one), at the place of every lab (PlacementTM:LabPlace), not
--where it would flee (dropUnsafe): true if taken
function BuildersTM:tryT3(builder)
	local labstm = self.ai.labstm
	local defID = labstm:T3Lab(builder)
	if not defID or builder.post ~= "eco" and self:holder(2, "eco") or not labstm:T3Due(builder) then
		return false
	end
	local key, x, z, reached = self.ai.placementtm:LabPlace(defID, builder)
	if not key or self:dropUnsafe(builder, key, x, z) then
		return false
	end
	builder:Build("lab", key, defID, x, z)
	builder.need = "t3lab"
	labstm:T3Taken(math.floor(key / BuildingsTM.KEY_STEP), reached)
	return true
end

--the jobs of a builder of level 2 by its post (order 72, pandaro: «they are technology: they are helped, they do not
--help»; no help, no job of level 1): for all the lab of level 3 first, when it is due (tryT3); mex the advanced
--extractors, else the jobs of the static; static the tower of level 2 by the vote (frontTower): a place for a tower must
--be there, none is an error (notower); eco the economy of level 2 (t2EcoJob). Block 2 (pandaro: «it helps the front: the
--static T2 at the front, if there is one; if there is none, strange!»): the one of the extractors with none of those
--follows the static of level 2 that leads (follow, a guard), and looks at its own jobs again as every one that helps;
--with no static that leads, or fled, it does as the others. Order 131 (pandaro): with no tower either, and nothing left to
--look at again (lastLook), the small plasma (gunJob), with no place for it the one of long range, and only with no place
--for that the wait. True if taken; else false and a line t2idle (t2Idle)
function BuildersTM:t2Job(builder)
	local post = builder.post
	if self:tryT3(builder) then
		return true
	elseif post == "mex" and self:tryMex2(builder) then
		builder.need = "t2mex"
		return true
	elseif post == "eco" then
		return self:t2EcoJob(builder)
	elseif not post then
		return self:t2Idle(builder, "nopost", "")
	elseif self:frontTower(builder, false) then
		builder.need = "t2tower"
		return true
	elseif post == "mex" and self:leads(self.t2Static) and not self.ai.alliesam:Fled(builder.id) then
		self:follow(builder, self.t2Static)
		builder.need, builder.helping = "help:t2static", true --helping: its own jobs again every HELP_RECHECK (recheck)
		return true
	elseif not self:lastLook() then
		builder.idleWhy = builder.waiting and builder.idleWhy or nil --a new wait, for the line of the last look
		return false
	end
	local gun = self:gunJob(builder, "plasma2") or self:gunJob(builder, "lrpc")
	return gun or self:t2Idle(builder, "notower", "")
end

local ONE_UNDER_WAY = { pending = 1 } --of the advanced converter; the fusions by the big yard (order 89)

--how the builder tries a job of ManagementTM:T2EcoJobs, and its need
---@type table<string, {need: string, try: string}>
local T2_ECO = {
	aconverter = { need = "t2eco:aconverter", try = "tryAconverter" },
	fusion = { need = "t2eco:energy", try = "tryFusion" },
	ageo = { need = "t2eco:energy", try = "tryAgeo" },
	mex2 = { need = "t2mex", try = "tryMex2" },
}

--the eco of level 2 (order 72, pandaro): of the jobs that ManagementTM wants, in its order (T2EcoJobs), the first that
--the builder can do. None: it follows another eco of level 2 of the team that has a job (order 135, pandaro: the economy
--of level 2 may assist the economy of level 2), and looks at its own jobs again as every one that helps; with nobody to
--follow it waits (t2idle why=noeco)
function BuildersTM:t2EcoJob(builder)
	local JOBS, count, stored, rule = self.ai.managementtm:T2EcoJobs()
	for n = 1, count do
		local JOB = T2_ECO[JOBS[n]] ---@type table
		if self[JOB.try](self, builder, ONE_UNDER_WAY) then
			builder.need = JOB.need
			if JOB.need == "t2eco:energy" then
				self.ai.managementtm:EnergyLine(builder, "eco", rule)
			end
			return true
		end
	end
	for _, other in ipairs(self.LIST) do
		if other ~= builder and other.post == "eco" and levelOf(other) == 2 and self:leads(other) then
			self:follow(builder, other)
			builder.need, builder.helping = "help:t2eco", true
			return true
		end
	end
	return self:t2Idle(builder, "noeco", " stored=" .. tostring(stored))
end

--a builder of level 2 with no job (order 72): it waits where it is; "[SGO bb] <frame> <team> t2idle unit=12 post=static
--why=notower" (the post, none if none; why: notower, noeco with stored, nopost, nowrecks for
--an engineer) when it stops, or why changes. False
function BuildersTM:t2Idle(builder, why, extra)
	if DebugGM.BLACKBOX and not (builder.waiting and builder.idleWhy == why) then
		local post = builder.engineer and "engineer" or builder.post or "none"
		local text = string.format("unit=%d post=%s why=%s%s", builder.id, post, why, extra)
		DebugGM.BB(spGetGameFrame(), self.teamId, "t2idle", text)
	end
	builder.idleWhy = why
	return false
end
