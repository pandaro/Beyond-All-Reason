---@diagnostic disable: undefined-field

local SpecEnv = VFS.Include("spec/support/spec_env.lua")

describe("SGO Utility", function()
	local Utility ---@type table

	before_each(function()
		local env = SpecEnv.new({})
		env.VFS.Include("luarules/gadgets/ai/SGO/utility.lua")
		Utility = env.Utility
	end)

	describe("the curves", function()
		local function Curve(C, x)
			return Utility.Curve(C, x)
		end

		it("are linear and inverse between from and to, and flat outside", function()
			local C = { curve = "linear", from = 2, to = 6 }
			assert.are.same({ 0, 0, 0.5, 1, 1 }, { Curve(C, -1), Curve(C, 2), Curve(C, 4), Curve(C, 6), Curve(C, 9) })
			C.curve = "inverse"
			assert.are.same({ 1, 0.5, 0 }, { Curve(C, 2), Curve(C, 4), Curve(C, 6) })
		end)

		it("are soft at both ends of a threshold, and logistic around their middle", function()
			local SOFT = { curve = "soft", from = 0, to = 10 }
			assert.are.same({ 0, 0.5, 1 }, { Curve(SOFT, 0), Curve(SOFT, 5), Curve(SOFT, 10) })
			assert.are.equal(0.1 * 0.1 * (3 - 2 * 0.1), Curve(SOFT, 1)) -- 0.028: flatter than the line at the ends
			local LOGISTIC = { curve = "logistic", mid = 600, slope = 0.012 }
			assert.are.equal(0.5, Curve(LOGISTIC, 600))
			assert.are.equal(1 / (1 + math.exp(3.6)), Curve(LOGISTIC, 300))
			assert.are.equal(1 / (1 + math.exp(-3.6)), Curve(LOGISTIC, 900))
		end)

		it("give at least their floor, which takes the veto away, and at most their ceiling", function()
			local C = { curve = "linear", from = 0, to = 1, floor = 0.4 }
			assert.are.same({ 0.4, 0.7, 1 }, { Curve(C, 0), Curve(C, 0.5), Curve(C, 1) })
			C.ceiling = 0.8
			assert.are.same({ 0.4, 0.6000000000000001, 0.8 }, { Curve(C, 0), Curve(C, 0.5), Curve(C, 1) })
		end)
	end)

	describe("a consideration", function()
		local HALF = { curve = "linear", from = 0, to = 2, input = "a" } -- a = 1: 0.5
		local FULL = { curve = "linear", from = 0, to = 1, input = "b" } -- b = 1: 1
		local NONE = { curve = "linear", from = 1, to = 2, input = "c" } -- c = 0: 0
		local DATA = { a = 1, b = 1, c = 0 }

		it("reads its input in a table, or with a function of the owner and the context", function()
			assert.are.same({ 0.5, 1, "a" }, { Utility.Consider(HALF, DATA) })
			local asked = {}
			local function read(owner, input, context)
				asked[#asked + 1] = { owner, input, context }
				return 2
			end
			assert.are.same({ 1, 2, "a" }, { Utility.Consider(HALF, read, "me", "here") })
			assert.are.same({ { "me", "a", "here" } }, asked)
		end)

		it("with any: the highest, with the datum and input of it; with all: the product, and the lowest's", function()
			assert.are.same({ 1, 1, "b" }, { Utility.Consider({ any = { HALF, FULL, NONE } }, DATA) })
			assert.are.same({ 0, 0, "c" }, { Utility.Consider({ all = { HALF, FULL, NONE } }, DATA) })
			assert.are.same({ 0.5, 1, "a" }, { Utility.Consider({ all = { FULL, HALF } }, DATA) })
			assert.are.same({ 0.6, 0, "c" }, { Utility.Consider({ all = { HALF, NONE }, floor = 0.6 }, DATA) })
			assert.are.same({ 0.8, 1, "a" }, { Utility.Consider({ any = { NONE, HALF }, floor = 0.6 }, DATA) })
		end)
	end)

	describe("the score of a candidate", function()
		local HALF = { curve = "linear", from = 0, to = 2, input = "a" }
		local QUARTER = { curve = "linear", from = 0, to = 4, input = "b" }

		it("is the weight times the product of its considerations, read by input, in VALUES, RESULTS, NAMES", function()
			local RECORD = { VALUES = {}, RESULTS = {}, NAMES = {} }
			assert.are.equal(0.8 * 0.5 * 0.25, Utility.Score(RECORD, { HALF, QUARTER }, 0.8, { a = 1, b = 1 }))
			assert.are.same({ { 1, 1 }, { 0.5, 0.25 }, { "a", "b" } }, { RECORD.VALUES, RECORD.RESULTS, RECORD.NAMES })
		end)

		it("takes the data already in VALUES, one a consideration, without a reader", function()
			local RECORD = { VALUES = { 1, 2 }, RESULTS = {} }
			assert.are.equal(1.0 * 0.5 * 0.5, Utility.Score(RECORD, { HALF, QUARTER }, 1.0))
			assert.are.same({ 0.5, 0.5 }, RECORD.RESULTS)
			assert.are.equal(0.3 * 0.5, Utility.Product(RECORD, 1, 0.3))
			assert.are.equal(0.3, Utility.Product(RECORD, 0, 0.3))
		end)

		it("over the best of the candidates: the share of the best, 0 if the best is 0", function()
			assert.are.same({ 0.25, 1, 0 }, { Utility.OverBest(1, 4), Utility.OverBest(4, 4), Utility.OverBest(3, 0) })
		end)
	end)

	describe("the order", function()
		local function byName(a, b)
			return a.name < b.name
		end

		it("is the highest score first; of two as high the tiebreak decides, only among the first count", function()
			local LIST = {
				{ score = 0.2, name = "a" },
				{ score = 0.5, name = "c" },
				{ score = 0.5, name = "b" },
				{ score = 0.9, name = "d" },
				{ score = 1, name = "e" },
			}
			Utility.Sort(LIST, 4, byName)
			local names = {}
			for n, RECORD in ipairs(LIST) do
				names[n] = RECORD.name
			end
			assert.are.same({ "d", "b", "c", "a", "e" }, names)
		end)

		it("keeps the order of two the tiebreak does not part", function()
			local LIST = { { score = 1, name = "x" }, { score = 1, name = "x", second = true } }
			Utility.Sort(LIST, 2, byName)
			assert.is_true(LIST[2].second)
		end)
	end)

	describe("the draw", function()
		it("gives each of the first count the part of the draws of its weight, never one of weight 0", function()
			local Draw = Utility.Draw
			assert.are.equal(1, Draw({ 1, 1, 1 }, 3, 0))
			assert.are.equal(2, Draw({ 1, 1, 1 }, 3, 0.34))
			assert.are.equal(3, Draw({ 1, 1, 1 }, 3, 0.99))
			assert.are.equal(1, Draw({ 1, 0, 3 }, 3, 0.2))
			assert.are.equal(3, Draw({ 1, 0, 3 }, 3, 0.25))
			assert.are.equal(2, Draw({ 0, 1, 0 }, 3, 0))
			assert.are.equal(2, Draw({ 0, 1, 0 }, 3, 0.99))
		end)

		it("of records, by a field to a power", function()
			local RECORDS = { { score = 0.8 }, { score = 0.4 }, { score = 0.2 } }
			local COUNT = { 0, 0, 0 }
			for k = 0, 999 do
				local n = Utility.Draw(RECORDS, 3, (k + 0.5) / 1000, "score", 1)
				COUNT[n] = COUNT[n] + 1
			end
			assert.same({ 571, 286, 143 }, COUNT) -- 0.8, 0.4 and 0.2 of 1.4
			assert.are.equal(1, Utility.Draw(RECORDS, 1, 0.99, "score", 1))
			-- squared: 0.64, 0.16 and 0.04 of 0.84
			assert.are.equal(1, Utility.Draw(RECORDS, 3, 0.76, "score", 2))
			assert.are.equal(2, Utility.Draw(RECORDS, 3, 0.77, "score", 2))
		end)
	end)

	describe("the line of a choice", function()
		it(
			"has who, the chosen, its score, the best ones kept, and input, value and result of each consideration",
			function()
				local CONSIDERATIONS = { { input = "a" }, { input = "b" } }
				local LIST = {
					{ name = "x", score = 0.8, kind = 1 },
					{ name = "y", score = 0.5, kind = 2 },
					{ name = "z", score = 0.4, kind = 1 },
					{ name = "w", score = 0.3, kind = 1 },
					{ name = "v", score = 0.2, kind = 1 },
				}
				local RECORD = { score = 0.5, VALUES = { 3, 0.25 }, RESULTS = { 1, 0.5 }, NAMES = { nil, "c" } }
				local function nameOf(R)
					return R.name
				end
				local function kind1(R)
					return R.kind == 1
				end
				assert.are.equal(
					"[SGO f] team=1 frame=30 who=lab chose=y score=0.50 top=x:0.80,z:0.40,w:0.30 why=a:3.00>1.00,c:0.25>0.50 n=2",
					Utility.ChoiceLine("f", 1, 30, "lab", "y", RECORD, CONSIDERATIONS, LIST, 5, nameOf, kind1, "n=2")
				)
				assert.are.equal(
					"[SGO f] team=1 frame=30 who=- chose=none score=0.00 top= why=",
					Utility.ChoiceLine(
						"f",
						1,
						30,
						"-",
						"none",
						{ VALUES = {}, RESULTS = {} },
						{},
						LIST,
						0,
						nameOf,
						nil,
						nil
					)
				)
			end
		)
	end)
end)
