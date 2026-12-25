-- Where everything of the interface stands, in design pixels: x, y from the top left corner under Roblox's top bar.
-- Plain numbers, no Roblox types. Icons may hang over a box by up to 6; two boxes never touch.
local UiLayout = {}

export type Box = { x: number, y: number, w: number, h: number }
export type View = { w: number, h: number, kind: "mouse" | "tablet" | "phone", scale: number, jump: { left: number, top: number, size: number } }
export type State = { flying: boolean?, fight: boolean?, bar: boolean?, menu: number?, slots: number?, flock: boolean?, crew: number?, leave: boolean? }

local INSET = 58 -- Roblox's top bar, in screen pixels
local BUTTONS = 180 -- its own buttons at the left end of that, in screen pixels

-- One factor for the whole interface, and which of the two layouts is drawn.
-- width, height: the whole viewport in screen pixels. setting: 0.9, 1 or 1.15 ("UI size").
function UiLayout.view(width: number, height: number, touch: boolean, setting: number?): View
	local kind = if touch then "tablet" else "mouse"
	local least = if touch then { 1000, 700 } else { 900, 560 }
	if width < least[1] or height < least[2] then
		kind = "phone" -- also a small tablet, and a small window on a computer
	end
	local s
	if kind == "phone" then
		local small = math.min(width, height) <= 500 -- where Roblox draws its small jump button
		s = math.clamp(math.min(width / 800, height / 360), 1, if small then 1.2 else 1.7)
		s = math.min(s, width / 640, (height - INSET) / 302) -- a screen below 640 x 360
	else
		s = math.clamp(math.min(width / 1280, height / 720), if touch then 1 else 0.9, 3)
		-- a larger setting never makes less room than the layout needs
		s = math.min(s * (setting or 1), math.max(s, math.min(width / 1000, (height - INSET) / (if touch then 642 else 558))))
	end
	-- Roblox's own jump button: its left and top edge, from the right and the bottom
	local big = touch and math.min(width, height) > 500
	local jump = if big then { left = 170 / s, top = 210 / s, size = 120 / s } else { left = 95, top = 90, size = 70 / s }
	return { w = width / s, h = (height - INSET) / s, kind = kind, scale = s, jump = jump }
end

local function box(x, y, w, h): Box
	return { x = x, y = y, w = w, h = h }
end

-- In the Star Arena the guardian's head is where its bar would be: there the bar moves up between Roblox's own buttons.
local function raise(bar: Box, view: View): Box
	local wide = math.min(bar.w, view.w - 2 * BUTTONS / view.scale)
	return box((view.w - wide) / 2, (8 - INSET) / view.scale, wide, bar.h)
end

local function phone(view: View, s: State): { [string]: Box }
	local b = {}
	local W, H = view.w, view.h
	local right, above = W - view.jump.left, H - view.jump.top - 80 -- the thumb's buttons stand round the jump button
	local narrow = W < 700
	-- the guardian's bar: between the small Coins and the edge in a fight, else between the Coins and the map button
	local from, room = if s.fight then 150 else 172, if s.fight then W - 160 else W - 314
	local wide = math.min(400, room)
	local bar = box(math.max(from, (W - wide) / 2), 4, wide, 42)
	local texts = box(bar.x, 60, bar.w, 38)
	if s.leave then
		bar = raise(bar, view)
		texts.y = math.max(4, bar.y + bar.h + 14)
	end
	if s.fight then
		b.coins = box(14, 6, 126, 34)
		b.leave = if s.leave then box(14, 50, 62, 50) else nil -- in the Star Arena (ArenaUi)
		b.boss = bar
		b.toasts = texts
		b.fire = box(right - 96, H - 98, 84, 84)
		b.roll = box(right - 2, above, 72, 72)
		local left, last = 228, right - 104
		local n = s.slots or 3
		local w1 = math.clamp((last - left - 12) / 3, 64, 96)
		local x = left + (last - left - (3 * w1 + 12)) / 2
		for i = 1, n do
			b["slot" .. i] = box(x + (i - 1) * (w1 + 6), H - 72, w1, 64)
		end
		b.health = box(x, H - 104, 3 * w1 + 12, 24)
		b.crew = if s.crew then box(14, 104, 130, math.min(s.crew, 3) * 25) else nil -- crewmates who fight, too
		return b
	end
	local cw = if narrow then { 130, 128, 128 } else { 150, 138, 150 } -- each has room for "88.8Qad", the longest number
	local x = 14
	b.boss = if s.bar then bar else nil -- in the place of two counters and the event
	for i, name in if s.bar then { "coins" } else { "coins", "aura", "pack" } do
		b[name] = box(x, 4, cw[i], 38)
		x += cw[i] + (if narrow then 10 else 12)
	end
	b.sound = box(W - 68, 6, 58, 54)
	b.map = box(W - 134, 6, 58, 54)
	b.event = if s.bar then nil else box(W - 200, 6, 58, 54)
	b.planet = box(W - 150, 66, 140, 62)
	local mh = math.clamp(H - 251, 51, 70)
	for i = 1, 3 do
		b["menu" .. i] = box(14 + (i - 1) * (if narrow then 72 else 82), 51, if narrow then 66 else 74, mh)
	end
	local free = b.menu3.x + b.menu3.w + 8 -- right of the menu
	local thumb = right - 137 -- left edge of the buttons at the right thumb
	b.main = box(right - 137, H - 106, 110, 92) -- Fly
	b.upper = box(right - 1, above, 80, 72) -- Meditate
	if s.flying then
		b.cruise = box(right - 89, above, 80, 60)
		b.up = box(right - 205, H - 142, 62, 62)
		b.down = box(right - 205, H - 74, 62, 62)
		thumb = right - 205
		if s.flock then -- "Together", at the Boost button in the place of the planet: it is far away
			b.flock, b.planet = box(W - 176, 92, 166, 30), nil
		end
	end
	local top = 48
	if thumb - 8 - 228 >= 204 then
		b.tracker = box(math.clamp(W / 2 - 102, 228, thumb - 8 - 204), H - 54, 204, 48)
	else -- no room at the bottom
		b.tracker = box(free, 48, 204, 48)
		top = 102
	end
	room = (if b.cruise then b.cruise.x - 8 else W - 158) - free
	b.toasts = box(free, if top == 48 then 66 else top, math.min(408, room), if top == 48 then 82 else 40)
	b.toasts.x = math.clamp(W / 2 - b.toasts.w / 2, free, free + room - b.toasts.w)
	b.request = box(b.toasts.x, 66, b.toasts.w, 94)
	b.title = box(14, H - 62, thumb - 8 - 14, 58)
	return b
end

local function desktop(view: View, s: State, tablet: boolean): { [string]: Box }
	local b = {}
	local W, H = view.w, view.h
	local right, above = W - view.jump.left, H - view.jump.top - 12 -- round Roblox's jump button, tablets only
	local top = 8
	local half = math.min(W / 2 - 270, W - 280 - W / 2) -- free on both sides of the middle
	if s.fight or s.bar then
		local w = math.clamp(2 * half, 440, 650)
		b.boss = box((W - w) / 2, top, w, 98)
		if s.leave then
			b.boss = raise(b.boss, view)
		end
	end
	if s.fight then
		b.coins = box(18, 14, 210, 50)
		b.leave = if s.leave then box(18, 82, 92, 80) else nil -- in the Star Arena (ArenaUi)
		b.toasts = box(W / 2 - 240, b.boss.y + 110, 480, 60)
		local n = s.slots or 3
		if tablet then
			b.fire = box(right - 132, H - 152, 120, 120)
			b.roll = box(right + 8, above - 103, 104, 103)
			local x = math.max(232, math.min(W / 2 - 196, right - 144 - 392))
			for i = 1, n do
				b["slot" .. i] = box(x + (i - 1) * 134, H - 102, 124, 88)
			end
			b.health = box(x, H - 170, 392, 48)
		else
			local x = W / 2 - 244
			for i = 1, n do
				b["slot" .. i] = box(x + (i - 1) * 171, H - 118, 146, 103)
			end
			b.roll = box(x + 534, H - 118, 104, 103)
			b.health = box(x + 6, H - 200, 448, 64)
		end
		b.crew = if s.crew then box(18, 172, 210, math.min(s.crew, 3) * 34) else nil
		return b
	end
	b.sound = box(W - 104, top, 84, 80)
	b.map = box(W - 208, top, 84, 80)
	b.planet = box(W - 272, 96, 254, 132)
	b.event = box(if tablet then W - 280 else W - 104, 236, 84, 80)
	-- the menu: two columns, a third row for more than four; above it the counters
	local count = math.min(s.menu or 4, if tablet then 4 else 6) -- the rest is behind "More"
	local rows = math.ceil(count / 2)
	local foot = if tablet then H - 206 else H - 8 -- a thumb steers below
	local step = if foot - (rows * 124 - 24) >= 8 + 176 + 12 then 124 else 110
	local menuTop = math.min(346, foot - (rows - 1) * step - 100)
	local counterStep = math.clamp((menuTop - 12 - 8 - 56) / 2, 60, 71)
	local countersTop = math.min(112, menuTop - 12 - 2 * counterStep - 56)
	for i, name in { "coins", "aura", "pack" } do
		b[name] = box(18, countersTop + (i - 1) * counterStep, 236, 56)
	end
	for i = 1, count do
		b["menu" .. i] = box(22 + (i - 1) % 2 * 128, menuTop + (i - 1) // 2 * step, 108, 100)
	end
	if not s.bar then
		local g = math.min(354, W / 2 - 270, W - 220 - W / 2)
		b.goal = box(W / 2 - g, top, 2 * g, 62)
	end
	local under = if s.bar then 118 else 80
	b.toasts = box(W / 2 - math.min(240, half), under, math.min(480, 2 * half), 132)
	b.request = box(W / 2 - math.min(280, half), under, math.min(560, 2 * half), 170)
	b.title = box(W / 2 - math.min(380, half), under + 140, math.min(760, 2 * half), 100)
	if tablet then
		b.main = box(math.min(right - 20, W - 190), above - 132, 170, 132) -- Fly or Land, above Roblox's jump button
		if s.flying then
			b.cruise = box(b.main.x - 118, H - 262, 108, 100)
			b.up = box(right - 222, H - 146, 80, 64)
			b.down = box(right - 222, H - 74, 80, 64)
		end
	else
		b.main = box(W - 194, H - 228, 170, 132)
		if s.flying then
			b.cruise = box(W - 314, H - 196, 108, 100)
		end
	end
	if b.cruise and s.flock then -- "Together", over the Boost button
		b.flock = box(b.cruise.x - 106, b.cruise.y - 52, 196, 32)
	end
	local left = if tablet then 228 else 270
	local last = if not tablet then W - 322 elseif s.flying then right - 230 else right - 8
	b.tracker = box(math.max(left, math.min(W / 2 - 146, last - 292)), H - 94, 292, 74)
	return b
end

function UiLayout.boxes(view: View, state: State): { [string]: Box }
	return if view.kind == "phone" then phone(view, state) else desktop(view, state, view.kind == "tablet")
end

-- The size of a window: x, y of its body, so that the title plate and the X above it stay on the screen.
-- tabs: big tabs hang on its left edge (on a phone they stand in its title row).
function UiLayout.window(view: View, w: number?, h: number?, tabs: boolean?): Box
	local phoneKind = view.kind == "phone"
	local maxW = if phoneKind then math.min(784, view.w - 16) else math.min(1080, view.w - (if tabs then 200 else 80))
	local maxH = if phoneKind then math.min(296, view.h - 6) else math.min(606, view.h - 56)
	local width, height = math.min(w or maxW, maxW), math.min(h or maxH, maxH)
	local over = if phoneKind then 0 else 36 -- the title plate hangs over the edge
	local x = (view.w - width) / 2
	return box(if tabs and not phoneKind then math.max(x, 126) else x, over + (view.h - over - height) / 2, width, height)
end

-- A list of `count` tiles in `cols` columns, `step` high each: the first and the last tile to build when the list
-- is scrolled to `y` and shows `h`, with one row more on both sides.
function UiLayout.seen(count: number, cols: number, step: number, y: number, h: number): (number, number)
	local first = math.max(0, y // step - 1)
	local last = math.ceil((y + h) / step) + 1
	return math.min(first * cols + 1, count + 1), math.min(last * cols, count)
end

return UiLayout
