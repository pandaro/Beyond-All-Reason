--the posts of the builders (order 49, pandaro: better to finish a few things fast than to start many). Methods of
--BuildersTM (builders_tm.lua). After the opening a few builders have a post (BuildersB.post), the others help.
--Level 1, filled in this order: one eco; the expanders wanted (expandersWanted; the commander counted while it expands,
--commanderExpands); one static. Level 2: mex, eco, static; then more mex while the extractors to upgrade over
--MEX2_PER_BUILDER, up, are more than the ones of level 2 on mex (as in order 48), else helpers. A builder of a post
--keeps it: it loses it dead, fled (home), given to an ally, or as an expander of too many. An empty post is taken by the
--helper of its level closest to where the one that held it left it; an expander wanted by the helper closest to a free
--and safe spot (PlacementTM:SafeSpots); else by the first out. The expanders wanted are counted again when a builder
--finishes a job (Ready), not at every turn: with fewer wanted, the expander with no extractor now is a helper, else the
--next one that finishes. An expander with no extractor nor geothermal keeps its post and helps meanwhile: it looks at
--the extractors again when the count is made.
--A helper follows one builder with one order (follow: a guard): the static (of level 2, else of level 1, else the
--commander as the static, CommanderB), the first of
--the extractors of level 2, the eco (of level 2, else of level 1): the one with the highest need / (1 + buildpower of
--its helpers / its own buildpower); of two as high the one with less help, then static, extractors, eco. An expander of
--level 1 only when every other with a need over 0 has helpers with its own buildpower at least (half of its time is
--the road). The needs, 0 to 1: static, the enemy over the enemy and ours within BALANCE_REACH of it (balanceParts);
--extractors, the ones to upgrade over the spots of the area, up to 1; eco, the energy missing from the storage or the
--metal stored, the higher (energy short, or nobody spends the metal).
--A helper changes only when the one it follows dies, flees or has no job (leads), when it takes a post, or when the
--builder of level 2 of the static or the eco comes out (the helpers of the one of level 1 go to it, once); behind an
--expander it chooses again at every extractor done. A line post at every change, a line posts a minute

local MEX2_PER_BUILDER = 3 --@tune 2 5 extractors to upgrade for every builder of level 2 on mex
local EXPANDERS_MOST = 3 --pandaro: the expanders, the commander too, from 1 to 3
local MINUTE = 1800 --frames between two lines posts
local NEEDS = { "static", "mex", "eco" } ---@type string[] the kinds a helper follows, in the order of two as high
local EXTRACTOR_JOBS = { mex = true, mex2 = true, geo = true } ---@type table<string, boolean>

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame

function BuildersTM:initPosts()
	self.wanted = nil ---@type integer? the expanders wanted, the commander too (expandersWanted)
	self.safe, self.area = 0, 0 ---@type integer, integer the free and safe spots and the spots of the area then
	self.LEFT_X, self.LEFT_Z, self.LEFT_WHY = {}, {}, {} ---@type table<string, number>, table<string, number>, table<string, string> level..post -> where and why its holder left it
	self.eco1, self.static1 = nil, nil ---@type table?, table? the eco and the static of level 1
	self.t2Mex, self.t2Eco, self.t2Static = nil, nil, nil ---@type table?, table?, table? the leaders of level 2
	self.postsFrame = 0 ---@type integer the frame of the last line posts
end

local function levelOf(builder)
	return TacticTM.IsAdvanced(builder.UNIT) and 2 or 1
end

--a builder of a post or a helper: not the commander, out (exit), not fled, not on its way to an ally
function BuildersTM:counted(builder)
	return not builder.isCommander
		and builder.exit ~= nil
		and not builder.home
		and self.ai.tactictm.T2.GIFT.unitID ~= builder.id
end

--the commander counts as an expander (it expands, alive and not fled)
function BuildersTM:commanderExpands()
	local commander = self:Commander()
	return commander ~= nil and commander.ready and not commander.home and commander.step == 1
end

--pandaro: 3 x the free and safe spots / the spots of the area, rounded, from 1 to 3; 3 before the areas
function BuildersTM:expandersWanted()
	self.safe, self.area = self.ai.placementtm:SafeSpots(), self.ai.buildingstm.areaSpots
	if self.area <= 0 then
		return EXPANDERS_MOST
	end
	local wanted = math.floor(EXPANDERS_MOST * self.safe / self.area + 0.5)
	return math.max(1, math.min(EXPANDERS_MOST, wanted))
end

function BuildersTM:t2MexWanted() --the builders of level 2 on mex: the extractors to upgrade over MEX2_PER_BUILDER, up; 1 at least
	local defID = self.DEFS.mex2
	local upgrades = defID and self.ai.buildingstm:UpgradeCount(defID) or 0
	return math.max(math.ceil(upgrades / MEX2_PER_BUILDER), 1)
end

--the posts again (see the top) after the opening: the ones left, the empty ones taken, the expanders of too many
--helpers. finisher: the builder that finished a job (Ready), the expanders counted again
function BuildersTM:posts(finisher)
	if not self.ai.tactictm:OpeningOver() then
		return
	end
	local gift = self.ai.tactictm.T2.GIFT.unitID
	for _, builder in ipairs(self.LIST) do
		if builder.post and (builder.home or builder.id == gift) then
			self:leavePost(builder, builder.home and "fled" or "gift")
		end
	end
	if finisher or not self.wanted then
		self.wanted = self:expandersWanted()
	end
	local expanders = math.max(self.wanted - (self:commanderExpands() and 1 or 0), 0)
	self:fill(1, "eco", 1)
	self:fewer(1, "expansion", expanders)
	self:fill(1, "expansion", expanders)
	self:fill(1, "static", 1)
	self:fill(2, "mex", 1)
	self:fill(2, "eco", 1)
	self:fill(2, "static", 1)
	local mex2 = self:t2MexWanted()
	self:fewer(2, "mex", mex2)
	self:fill(2, "mex", mex2)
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
		if x then
			best = self:closestHelper(level, x, z)
		elseif post == "expansion" then
			best, why = self:spotHelper(), "short"
		end
		best = best or self:firstHelper(level)
		if not best then
			return
		end
		why = why or (level == 2 and post == "mex" and self:holders(2, "mex") > 0 and "many") or "fill"
		self.LEFT_X[key], self.LEFT_Z[key], self.LEFT_WHY[key] = nil, nil, nil
		self:setPost(best, post, why)
	end
end

--holders of the post over count: the ones with no extractor now (a job of EXTRACTOR_JOBS) are helpers, the last out first;
--of level 2 never the first of the extractors
function BuildersTM:fewer(level, post, count)
	local over = self:holders(level, post) - count
	local first = level == 2 and post == "mex" and self:holder(2, "mex")
	for n = #self.LIST, 1, -1 do
		local builder = self.LIST[n]
		if over <= 0 then
			return
		end
		local idle = not EXTRACTOR_JOBS[builder.job or ""]
		if builder.post == post and levelOf(builder) == level and builder ~= first and idle then
			self:setPost(builder, nil, "few")
			over = over - 1
		end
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
			local _ = self:tryGeo(builder) or self:expanderMex(builder)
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
	builder.need = "follow"
	return true
end

--a builder leads: alive, not fled, with a job (not waiting, not following)
function BuildersTM:leads(leader)
	return leader ~= nil
		and self.BUILDERS[leader.id] == leader
		and not leader.home
		and not leader.waiting
		and leader.job ~= nil
		and leader.job ~= "follow"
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

function BuildersTM:leaderOf(kind) --the builder that a helper follows for kind, if it leads; nil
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
	elseif self:leads(second) then
		return second
	end
	local commander = kind == "static" and not second and self:Commander() --order 49: the commander is the static
	return commander and commander.step == 2 and self:leads(commander) and commander or nil
end

--the need of kind at leader, 0 to 1 (see the top)
function BuildersTM:needOf(kind, leader)
	if kind == "static" then
		local x, _, z = spGetUnitPosition(leader.id)
		if not x then
			return 0
		end
		self:balanceUnits()
		local foes, ours = self:balanceParts(x, z)
		return foes > 0 and foes / (foes + ours) or 0
	elseif kind == "mex" then
		local defID = self.DEFS.mex2
		local upgrades = defID and self.ai.buildingstm:UpgradeCount(defID) or 0
		return math.min(upgrades / math.max(self.ai.buildingstm.areaSpots, 1), 1)
	end
	local economytm = self.ai.economytm
	local energy, metal = economytm:Now("energy", "storage"), economytm:Now("metal", "storage")
	local short = energy > 0 and 1 - economytm:Now("energy", "level") / energy or 0
	local still = metal > 0 and economytm:Now("metal", "level") / metal or 0
	return math.max(short, still, 0)
end

--the one a helper follows (see the top): the builder, and its kind (static, mex, eco, expansion); nil if none
function BuildersTM:helpTarget(builder)
	local best, bestKind, bestValue, bestHelp = nil, nil, -1, math.huge ---@type table?, string?, number, number
	local enough = true
	for _, kind in ipairs(NEEDS) do
		local leader = self:leaderOf(kind)
		if leader and leader ~= builder then
			local need, power = self:needOf(kind, leader), math.max(leader.UNIT.buildSpeed or 0, 1)
			local help = self:helpPower(leader, builder)
			local value = need / (1 + help / power)
			enough = enough and (need <= 0 or help >= power)
			if value > bestValue or value == bestValue and help < bestHelp then
				best, bestKind, bestValue, bestHelp = leader, kind, value, help
			end
		end
	end
	local expander = enough and self:expanderToHelp(builder)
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
		if other ~= builder and other.post == "expansion" and levelOf(other) == 1 and self:leads(other) then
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
		if builder.job == "follow" and builder.ready and not builder.home and not builder.isCommander then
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

--"[SGO bb] <frame> <team> posts static=21 expanders=22,23 wanted=2 safe=5 area=13 eco=24 t2mex=41 t2eco=0 t2static=0
--hstatic=1/0 hexp=0/0 heco=2/0 ht2mex=1/1 ht2eco=0/0 ht2static=0/0 hcommander=0/0 commander=expansion" a minute: the
--posts (0 if none), the helpers of level 1/2 of each (hexp: of all the expanders of level 1), what the commander does
function BuildersTM:postsMinute(frame)
	if not DebugGM.BLACKBOX or frame < self.postsFrame + MINUTE then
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
		"static=%d expanders=%s wanted=%d safe=%d area=%d eco=%d t2mex=%d t2eco=%d t2static=%d hstatic=%s hexp=%d/%d"
			.. " heco=%s ht2mex=%s ht2eco=%s ht2static=%s hcommander=%s commander=%s",
		id(self.static1),
		#EXPANDERS > 0 and table.concat(EXPANDERS, ",") or "0",
		self.wanted or 0,
		self.safe,
		self.area,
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

function BuildersTM:commanderText() --what the commander does, for the line posts: home, else its step (CommanderB)
	local commander = self:Commander()
	if not commander then
		return "none"
	end
	return commander.home and "home" or commander:StepName()
end

--the jobs of a builder of level 2 by its post: mex the advanced extractors; eco the jobs of today but the advanced
--extractors, then those; static the tower of level 2 by the vote (frontTower); else the jobs of today. A helper helps
function BuildersTM:t2Job(builder)
	local post = builder.post
	if post == "mex" and self:tryMex2(builder) then
		builder.need = "t2mex"
		return true
	elseif post == "eco" then
		if self:intentJob(builder, true) then
			return true
		elseif self:tryMex2(builder) then
			builder.need = "t2mex"
			return true
		end
		return false
	elseif post == "static" and self:frontTower(builder, false) then
		builder.need = "t2tower"
		return true
	elseif not post then
		return self:helpJob(builder)
	end
	return self:intentJob(builder, false)
end
