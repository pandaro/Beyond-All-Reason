Utility = {} --the engine of the scores of the choices: no state, no ai, no game, out of the three roles

--a choice scores its candidates, each a record with VALUES (the data of its considerations) and RESULTS (their curves),
--and NAMES (the input of each) when its inputs are read by name. A consideration C has an input and a curve (from, to;
--or mid, slope), a floor and a ceiling; or a list any (the highest of its considerations) or all (their product), with
--a floor. The score of a candidate is a weight times the product of its considerations

local mathExp = math.exp

local function clamp(x)
	return x < 0 and 0 or x > 1 and 1 or x
end

local CURVES = {
	linear = function(C, x)
		return clamp((x - C.from) / (C.to - C.from))
	end,
	inverse = function(C, x)
		return 1 - clamp((x - C.from) / (C.to - C.from))
	end,
	soft = function(C, x)
		local t = clamp((x - C.from) / (C.to - C.from))
		return t * t * (3 - 2 * t)
	end,
	logistic = function(C, x)
		return 1 / (1 + mathExp(-C.slope * (x - C.mid)))
	end,
}

--the value from 0 to 1 of a consideration C for the datum x
function Utility.Curve(C, x)
	local floor = C.floor or 0
	return floor + ((C.ceiling or 1) - floor) * CURVES[C.curve](C, x)
end

--the datum of an input: read is a table (input -> datum) or a function (owner, input, context) -> datum
local function datum(read, owner, input, context)
	if type(read) == "table" then
		return read[input]
	end
	return read(owner, input, context)
end

--what a consideration gives: its curve on its input, the most of the ones of any, the product of the ones of all, with
--its floor; and the datum and the input of the one that decides (the highest of any, the lowest of all)
---@return number result, number value, string input
function Utility.Consider(C, read, owner, context)
	local LIST = C.any or C.all
	if not LIST then
		local value = datum(read, owner, C.input, context)
		return Utility.Curve(C, value), value, C.input
	end
	local product, best, bestValue, bestInput = 1, nil, 0, "-" ---@type number, number?, number, string
	for _, SUB in ipairs(LIST) do
		local result, value, input = Utility.Consider(SUB, read, owner, context)
		product = product * result
		if not best or (C.any and result > best or C.all and result < best) then
			best, bestValue, bestInput = result, value, input
		end
	end
	local floor = C.floor or 0
	return floor + (1 - floor) * (C.any and best or product), bestValue, bestInput
end

--the score of a candidate: weight times the product of its considerations, in their order. With read, each
--consideration is read by its input (Consider) and its datum, result and input go in RECORD.VALUES, RESULTS, NAMES;
--without, the data are already in RECORD.VALUES, one a consideration, and the results go in RECORD.RESULTS
function Utility.Score(RECORD, CONSIDERATIONS, weight, read, owner, context)
	local score, VALUES, RESULTS = weight, RECORD.VALUES, RECORD.RESULTS
	if read then
		local NAMES = RECORD.NAMES
		for n = 1, #CONSIDERATIONS do
			local result, value, input = Utility.Consider(CONSIDERATIONS[n], read, owner, context)
			VALUES[n], RESULTS[n], NAMES[n] = value, result, input
			score = score * result
		end
		return score
	end
	for n = 1, #CONSIDERATIONS do
		local result = Utility.Curve(CONSIDERATIONS[n], VALUES[n])
		RESULTS[n] = result
		score = score * result
	end
	return score
end

--weight times the results of the first count considerations of the record, in their order: a part of its score
function Utility.Product(RECORD, count, weight)
	local score, RESULTS = weight, RECORD.RESULTS
	for n = 1, count do
		score = score * RESULTS[n]
	end
	return score
end

--a datum over the best of the candidates (an input relative to them): 0 if the best is 0
function Utility.OverBest(value, best)
	return best > 0 and value / best or 0
end

--the first count records of LIST by score, the highest first; of two as high, tiebreak(a, b) says if a goes first.
--Stable: in place, by insertion
function Utility.Sort(LIST, count, tiebreak)
	for n = 2, count do
		local RECORD = LIST[n]
		local m = n
		while m > 1 do
			local OTHER = LIST[m - 1]
			if not (RECORD.score > OTHER.score or RECORD.score == OTHER.score and tiebreak(RECORD, OTHER)) then
				break
			end
			LIST[m] = OTHER
			m = m - 1
		end
		LIST[m] = RECORD
	end
end

--the place among the first count of LIST for a draw r from 0 to 1: each has the part of the draws of its weight, the
--element itself or its field, to power if given
---@return integer
function Utility.Draw(LIST, count, r, field, power)
	local total = 0 ---@type number
	for n = 1, count do
		local weight = field and LIST[n][field] or LIST[n]
		total = total + (power and weight ^ power or weight)
	end
	local at = r * total
	for n = 1, count do
		local weight = field and LIST[n][field] or LIST[n]
		weight = power and weight ^ power or weight
		if at < weight then
			return n
		end
		at = at - weight
	end
	return count
end

--the line of a choice, the same for every one: "[SGO <family>] team=<team> frame=<frame> who=<who> chose=<chose>
--score=<score> top=<name:score,...> why=<input:value>result,...>", then more if given. RECORD: the chosen one, scored
--by Score (its NAMES, else the input of each of CONSIDERATIONS); LIST: the first count looked at, the best first, of
--which the first TOP_COUNT that keep accepts (all without keep) go in top, named by nameOf
local TOP_COUNT = 3
function Utility.ChoiceLine(family, team, frame, who, chose, RECORD, CONSIDERATIONS, LIST, count, nameOf, keep, more)
	local TOP = {}
	for n = 1, count do
		local OTHER = LIST[n]
		if #TOP >= TOP_COUNT then
			break
		elseif not keep or keep(OTHER) then
			TOP[#TOP + 1] = string.format("%s:%.2f", nameOf(OTHER), OTHER.score)
		end
	end
	local WHY, NAMES = {}, RECORD.NAMES
	for n, C in ipairs(CONSIDERATIONS) do
		local input = NAMES and NAMES[n] or C.input or "-"
		WHY[n] = string.format("%s:%.2f>%.2f", input, RECORD.VALUES[n] or 0, RECORD.RESULTS[n] or 0)
	end
	local text = string.format(
		"[SGO %s] team=%d frame=%d who=%s chose=%s score=%.2f top=%s why=%s",
		family,
		team,
		frame,
		who,
		chose,
		RECORD.score or 0,
		table.concat(TOP, ","),
		table.concat(WHY, ",")
	)
	return more and text .. " " .. more or text
end
