-- The specs of a run are shared out between processes: nothing may get lost, and no failure either.
local Durations = require("./helpers/durations")
local Parts = require("./helpers/parts")

local function said(...)
	return { ok = true, stdout = table.concat({ ... }, "\n") .. "\n", stderr = "" }
end

return function(t)
	t.describe("Parts of a test run", function()
		t.it("are two on a busy computer, three on a half busy one and four on a quiet one", function()
			t.expect(Parts.count(26.5, 10)).toBe(2)
			t.expect(Parts.count(10.1, 10)).toBe(2)
			t.expect(Parts.count(10, 10)).toBe(3)
			t.expect(Parts.count(5, 10)).toBe(3)
			t.expect(Parts.count(4.9, 10)).toBe(4)
			t.expect(Parts.count(0, 64)).toBe(4)
			t.expect(Parts.count(nil, nil)).toBe(2)
		end)
		t.it("have every spec once, the slow ones apart", function()
			local specs = {}
			for name in Durations do
				table.insert(specs, name)
			end
			table.insert(specs, "a_new_one")
			for n = 1, 4 do
				local seen, total = {}, 0
				local parts = Parts.split(specs, Durations, n)
				t.expect(#parts).toBe(n)
				for _, part in parts do
					t.expect(#part > 0).toBe(true)
					for _, name in part do
						t.expect(seen[name]).toBeNil()
						seen[name] = true
						total += 1
					end
				end
				t.expect(total).toBe(#specs)
			end
			t.expect(Parts.split({ "a", "b", "c", "d" }, { a = 9, b = 5, c = 4, d = 1 }, 2)).toEqual({ { "a", "d" }, { "b", "c" } })
			t.expect(Parts.split({ "a" }, {}, 4)).toEqual({ { "a" } })
		end)
		t.it("may take five times as long as is known, and a minute", function()
			t.expect(Parts.limit({ "a", "b" }, { a = 20 })).toBe(163)
			t.expect(Parts.limit({ "b" }, {})).toBe(63)
		end)
		t.it("take a spec by its name or its file", function()
			for _, text in { "trade_ui", "trade_ui.spec", "trade_ui.spec.luau", "tests/trade_ui.spec.luau" } do
				t.expect(Parts.name(text)).toBe("trade_ui")
			end
		end)
	end)

	t.describe("The sum of the parts", function()
		local TWO = { { "a", "b" }, { "c" } }
		local good = said(Parts.line("a", 3, 0, 0.1), Parts.line("b", 4, 0, 12.345))
		t.it("is all tests", function()
			local sum = Parts.sum(TWO, { good, said("a warning", Parts.line("c", 5, 0, 1)) })
			t.expect({ sum.passed, sum.failed, sum.ok, #sum.bad }).toEqual({ 12, 0, true, 0 })
			t.expect(sum.words).toEqual({ "a warning" })
		end)
		t.it("fails with a failed test and names the spec", function()
			local bad = said("FAIL c > x > y: no", Parts.line("c", 5, 2, 1))
			bad.ok = false
			local sum = Parts.sum(TWO, { good, bad })
			t.expect({ sum.passed, sum.failed, sum.ok }).toEqual({ 12, 2, false })
			t.expect(sum.bad).toEqual({ "c" })
			t.expect(sum.words).toEqual({ "FAIL c > x > y: no" })
		end)
		t.it("fails when a part stops early, also when it says that all is well", function()
			for _, ok in { true, false } do
				local short = said(Parts.line("a", 3, 0, 0.1))
				short.ok = ok
				local sum = Parts.sum(TWO, { short, said(Parts.line("c", 5, 0, 1)) })
				t.expect({ sum.passed, sum.failed, sum.ok }).toEqual({ 8, 1, false })
				t.expect(sum.bad).toEqual({ "b" })
			end
		end)
		t.it("keeps what a part has said that was stopped for hanging, and names what it did not finish", function()
			local hung = { ok = false, late = 90, stdout = "FAIL a > x > y: no\n" .. Parts.line("a", 3, 1, 0.1) .. "\n", stderr = "" }
			local sum = Parts.sum(TWO, { hung, said(Parts.line("c", 5, 0, 1)) })
			t.expect({ sum.passed, sum.failed, sum.ok }).toEqual({ 8, 2, false })
			t.expect(sum.bad).toEqual({ "a", "b" })
			t.expect(sum.words).toEqual({ "FAIL a > x > y: no", "FAIL b: did not finish: part 1 of 2 was stopped after 90 seconds" })
		end)
		t.it("fails when a part is missing, says nothing, or ends badly after its last spec", function()
			t.expect(Parts.sum(TWO, { [1] = good }).bad).toEqual({ "c" })
			t.expect(Parts.sum(TWO, { good, said() }).bad).toEqual({ "c" })
			local late = said(Parts.line("c", 5, 0, 1))
			late.ok = false
			local sum = Parts.sum(TWO, { good, late })
			t.expect({ sum.ok, sum.failed }).toEqual({ false, 1 })
			t.expect(sum.bad).toEqual({ "part 2" })
		end)
		t.it("fails when a spec ran twice or in the wrong part", function()
			t.expect(Parts.sum(TWO, { good, said(Parts.line("c", 5, 0, 1), Parts.line("c", 5, 0, 1)) }).ok).toBe(false)
			t.expect(Parts.sum(TWO, { good, said(Parts.line("c", 5, 0, 1), Parts.line("a", 3, 0, 1)) }).ok).toBe(false)
		end)
	end)
end
