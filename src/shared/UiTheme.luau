-- Every colour and text size of the interface. Plain numbers: { r, g, b }, 0 to 255.
local UiTheme = {}

local function hex(s: string): { number }
	return { tonumber(string.sub(s, 1, 2), 16) :: number, tonumber(string.sub(s, 3, 4), 16) :: number, tonumber(string.sub(s, 5, 6), 16) :: number }
end
local function plate(top: string, bottom: string, lip: string)
	return { top = hex(top), bottom = hex(bottom), lip = hex(lip) }
end

UiTheme.plates = {
	blue = plate("46c8ff", "1478f5", "0a3fa8"), -- windows, backpack, Wings
	sky = plate("7fe6ff", "13a9ee", "0868a6"), -- map, sound, energy, help
	green = plate("8dfa3c", "1fbb2c", "0c7420"), -- buy, equip, success, health
	gold = plate("ffe23f", "ff9b0a", "b45200"), -- Coins, titles, Store
	orange = plate("ffb03b", "f4560f", "9d2c02"), -- Fly, nothing else that is big
	red = plate("ff6a4d", "e3152f", "8e0720"), -- close, guardian, alerts
	purple = plate("c983ff", "7a2bf0", "45119c"), -- Aura points, Meditate
	magenta = plate("ff74cf", "df1590", "8a0759"), -- fragments, the "Exclusive" tag
	grey = plate("b9c4da", "7d8aa8", "4c5774"), -- not available
	night = plate("2a3566", "1a2148", "0f1430"), -- guardian's plate, map, tracks
	white = plate("ffffff", "dcebff", "8fa9d6"), -- keys, goal line
	steel = plate("cfdcf2", "8ea2c8", "54678f"), -- the "Common" tag
}
UiTheme.rarity = {
	common = plate("dbe6f7", "93a7cc", "56698f"),
	rare = plate("5fd0ff", "1768f0", "0b3aa0"),
	legendary = plate("ffd93b", "ff7d0a", "a83e00"),
	mythical = plate("ff7ad0", "d8128a", "850757"),
}
UiTheme.rainbow = { hex("ff2f55"), hex("ff9a1f"), hex("ffe838"), hex("35ec6c"), hex("22b8ff"), hex("8445ff"), hex("ff45c8") }
UiTheme.rainbowLip = hex("5a0a86")
UiTheme.tag = { common = "steel", rare = "blue", legendary = "orange", mythical = "magenta", exclusive = "magenta" }
UiTheme.mutation = { shiny = "gold", charged = "sky", celestial = "white", corrupted = "purple" }

UiTheme.outline = hex("0b1030") -- round every plate and every display text
UiTheme.body = { top = hex("f4f9ff"), bottom = hex("cfe2ff") } -- inside of a window
UiTheme.track = { top = hex("141a3c"), bottom = hex("232c5c") } -- empty part of a bar
UiTheme.strip = { color = { 8, 14, 50 }, alpha = 0.6 } -- behind a stat, on a coloured plate
UiTheme.selected = hex("16e0ff")
UiTheme.premiumGlow = { 255, 55, 200 }
UiTheme.dim = 0.45 -- how much black lies over the world behind a window

-- Text on plates, strips and the world: always with the outline.
UiTheme.light = { text = hex("ffffff"), number = hex("ffe23f") }
-- Text without an outline, on a window's body or a white plate.
UiTheme.ink = {
	text = hex("0b1030"), muted = { 70, 80, 120 }, accent = { 0, 92, 158 }, good = { 6, 108, 52 }, bad = { 180, 22, 44 }, price = { 132, 80, 0 },
	common = { 80, 88, 106 }, rare = { 18, 86, 204 }, legendary = { 146, 76, 0 }, mythical = { 164, 16, 148 }, exclusive = { 0, 104, 108 },
}

UiTheme.MIN_TEXT = { mouse = 18, tablet = 18, phone = 16 }
UiTheme.MIN_TOUCH = 48

return UiTheme
