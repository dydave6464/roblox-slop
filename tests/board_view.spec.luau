-- The leaderboards of the station, as a client draws them: pages of ten, the own place below.
local Boards = require("../src/shared/Boards")
local Client = require("./helpers/map_client")
local roblox = require("@lune/roblox")
local V3, CF = roblox.Vector3, roblox.CFrame

local function start()
	local w = Client.new({ width = 1280, height = 662 })
	local env = getfenv(w.load("UiKit").text)
	w.newInstance("ModuleScript", "Boards", env.game:GetService("ReplicatedStorage"):FindFirstChild("Shared")).props.module = Boards
	w.screens = {}
	for i, id in Boards.order do
		local screen = w.newInstance("Part", "Screen")
		screen.Size, screen.Position = V3.new(12, 14, 0.2), V3.new(i * 13, 10, 0)
		screen:SetAttribute("Board", id)
		w.screens[id] = screen
		if i < 3 then -- the third streams in later
			w.collection:AddTag(screen, "LeaderBoard")
		end
	end
	w.player.UserId = 7
	w.camera.CFrame = CF.new(0, 10, 40)
	getfenv(w.load("BoardView").start).task.spawn(w.load("BoardView").start)
	w.collection:AddTag(w.screens.book, "LeaderBoard")
	function w.board(id)
		return w.find("Board_" .. (id or "coins"), "Page")
	end
	-- the rows that show: { place, name, value, picture }
	function w.rows(id)
		local out = {}
		for i = 1, 10 do
			local row = w.board(id):FindFirstChild("Row" .. i)
			if row and row.Visible then
				local face = row:FindFirstChild("Face")
				table.insert(out, {
					face:FindFirstChild("Place").Text, face:FindFirstChild("PlayerName").Text, face:FindFirstChild("Value").Text, face:FindFirstChild("Picture").Image,
				})
			end
		end
		return out
	end
	function w.own(id)
		local face = w.board(id):FindFirstChild("Own"):FindFirstChild("Face")
		return { face:FindFirstChild("Place").Text, face:FindFirstChild("PlayerName").Text, face:FindFirstChild("Value").Text }
	end
	return w
end

local function best(count, name)
	local rows = {}
	for i = 1, count do
		rows[i] = { id = 100 + i, name = (name or "Player ") .. i, text = (count + 1 - i) .. "M" }
	end
	return rows
end

return function(t)
	t.describe("BoardView", function()
		t.it("draws rows, the own place and what is not known yet", function()
			local w = start()
			t.expect(w.board():FindFirstChild("Title"):FindFirstChild("Face"):FindFirstChild("Text").Text).toBe("Coins earned")
			t.expect(w.board():FindFirstChild("Note").Text).toBe("Loading...")
			w.fire("Boards", { coins = { rows = { { id = 3, name = "Ana", text = "5M" }, { id = 7, name = "Me", text = "1M" } }, place = 2, text = "1M" }, book = { rows = {} } })
			t.expect(w.board():FindFirstChild("Note").Visible).toBe(false)
			t.expect(w.own()).toEqual({ "2", "You", "1M" })
			local rows = w.rows()
			t.expect(#rows).toBe(2)
			t.expect(rows[1][1]).toBe("1")
			t.expect(rows[1][2]).toBe("Ana")
			t.expect(string.find(rows[1][4], "id=3&", 1, true) ~= nil).toBe(true)
			t.expect(w.board("book"):FindFirstChild("Note").Text).toBe("Nobody yet. Be the first!")
			t.expect(w.own("book")).toEqual({ "-", "You", "0" })
			w.fire("Boards", { coins = { rows = { { id = 3, name = "Ana", text = "6M" } }, text = "1M" } })
			t.expect(w.own()).toEqual({ "100+", "You", "1M" })
			t.expect(#w.rows()).toBe(1)
			w.collection:RemoveTag(w.screens.coins, "LeaderBoard")
			t.expect(w.find("Board_coins")).toBeNil()
			w.collection:AddTag(w.screens.coins, "LeaderBoard")
			t.expect(w.rows()[1][3]).toBe("6M")
			t.expect(w.warnings).toEqual({})
			t.expect(w.errors).toEqual({})
		end)
		t.it("turns five pages of ten, 8 seconds each, with the heads of that page only", function()
			local w = start()
			w.fire("Boards", { coins = { rows = best(50), place = 12, text = "9M" }, guardians = { rows = best(4) } })
			for page = 0, 5 do
				local rows = w.rows()
				t.expect(#rows).toBe(10)
				t.expect(rows[1][1]).toBe(tostring(page % 5 * 10 + 1))
				t.expect(rows[10][2]).toBe("Player " .. page % 5 * 10 + 10)
				-- the head beside each name is that player's, and no other heads are asked for
				local wanted, there = { ["7"] = true }, {}
				for i, row in rows do
					local id = tostring(100 + page % 5 * 10 + i)
					t.expect(string.match(row[4], "type=AvatarHeadShot&id=(%d+)&")).toBe(id)
					wanted[id] = true
				end
				for _, gui in w.board():GetDescendants() do
					local id = gui.ClassName == "ImageLabel" and string.match(gui.Image or "", "type=AvatarHeadShot&id=(%d+)&")
					if id then
						there[id] = true
					end
				end
				t.expect(there).toEqual(wanted)
				t.expect(#w.rows("guardians")).toBe(4)
				w.advance(8)
			end
			t.expect(w.own()).toEqual({ "12", "You", "9M" })
		end)
		t.it("shows as many dots as pages, and stays on a page that is still there", function()
			local w = start()
			local function dots()
				local n = 0
				for _, dot in w.board():FindFirstChild("Dots"):GetChildren() do
					n += if dot.Visible and dot.ClassName == "Frame" then 1 else 0
				end
				return n
			end
			w.fire("Boards", { coins = { rows = best(23) } })
			t.expect(dots()).toBe(3)
			w.advance(16)
			t.expect(#w.rows()).toBe(3)
			w.fire("Boards", { coins = { rows = best(25) } })
			t.expect(w.rows()[1][1]).toBe("21")
			w.fire("Boards", { coins = { rows = best(8) } })
			t.expect(w.rows()[1][1]).toBe("1")
			t.expect(dots()).toBe(0)
		end)
		t.it("rests while nobody is near, and is not seen beyond 150 studs", function()
			local w = start()
			t.expect(w.find("Board_coins").MaxDistance).toBe(150)
			w.fire("Boards", { coins = { rows = best(50) } })
			w.camera.CFrame = CF.new(0, 10, 400)
			w.advance(30)
			t.expect(w.rows()[1][1]).toBe("1")
		end)
		t.it("stacks its parts as the plates of the kit need it", function()
			local w = start()
			for id in w.screens do
				t.expect(w.find("Board_" .. id).ZIndexBehavior).toBe(roblox.Enum.ZIndexBehavior.Sibling)
			end
		end)
		t.it("gives gold, silver and bronze to the first three only", function()
			local w = start()
			w.fire("Boards", { coins = { rows = best(20) } })
			local function top(i)
				return w.board():FindFirstChild("Row" .. i):FindFirstChild("Face"):FindFirstChildOfClass("UIGradient").Color
			end
			local function number(i)
				return w.board():FindFirstChild("Row" .. i):FindFirstChild("Face"):FindFirstChild("Value").TextColor3
			end
			local first, other = top(1), top(4)
			local white, yellow = number(1), number(4)
			t.expect(white ~= yellow and number(3) == white).toBe(true) -- yellow would be lost on gold
			t.expect(top(1) ~= top(2) and top(2) ~= top(3) and top(3) ~= top(4)).toBe(true)
			w.advance(8)
			t.expect(top(1)).toEqual(other)
			t.expect(number(1)).toEqual(yellow)
			w.advance(8)
			t.expect(top(1)).toEqual(first)
		end)
		t.it("keeps everything inside the screen, apart from each other, and few in number", function()
			local w = start()
			w.fire("Boards", { coins = { rows = best(50, "A very long player na"), place = 50, text = "123.45Qa" } })
			local canvas = w.find("Board_coins").CanvasSize
			t.expect(canvas.X).toBe(1000)
			t.expect(canvas.Y / canvas.X).toBeCloseTo(14 / 12, 0.001)
			local page = w.board()
			t.expect(#page:GetDescendants() < 330).toBe(true)
			local flat = w.newInstance("Frame", "Flat", w.newInstance("ScreenGui", "Screen", w.playerGui))
			flat.Size = roblox.UDim2.fromOffset(canvas.X, canvas.Y)
			page.Parent = flat
			local last = 0
			for _, name in { "Title", "Row1", "Row2", "Row3", "Row4", "Row5", "Row6", "Row7", "Row8", "Row9", "Row10", "Dots", "Own" } do
				local at = w.box(page:FindFirstChild(name))
				t.expect(at.y >= last and at.x >= 0 and at.x + at.w <= 1000 and at.y + at.h <= canvas.Y).toBe(true)
				last = at.y + at.h
			end
			for _, name in { "Row1", "Own" } do
				local face, right = page:FindFirstChild(name):FindFirstChild("Face"), 0
				for _, part in { "Place", "Picture", "PlayerName", "Value" } do
					local at = w.box(face:FindFirstChild(part))
					t.expect(at.x >= right).toBe(true)
					right = at.x + at.w
				end
				t.expect(right <= w.box(face).x + w.box(face).w).toBe(true)
			end
		end)
	end)
end
