-- Player plots: turning wings with labels inside the display cubes, owner signs,
-- the owner's window "Your Plot" (place wings and take them away) and the "Plot" HUD button.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")

local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiGrid = require(script.Parent.UiGrid)
local UiKit = require(script.Parent.UiKit)
local LimitNote = require(script.Parent.LimitNote)
local Inventory = require(script.Parent.Inventory)
local WingPicture = require(script.Parent.WingPicture)
local WingLooks = require(script.Parent.WingLooks)
local WingVisuals = require(script.Parent.WingVisuals)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Rules = require(Shared:WaitForChild("Rules"))
local Assets = require(Shared:WaitForChild("Assets"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

-- The panel closes when the player is no longer at the plot (the same numbers as the server check).
local EDGE_MARGIN = 10
local HEIGHT_LIMIT = 40
local DISPLAY_FONT = Font.new(Assets.fonts.display.family, (Enum.FontWeight :: any)[Assets.fonts.display.weight])
local FIT = 6.9 -- the wing is scaled to fit this many studs inside a 7 stud cube, however it is turned
-- They sway round the front of their plot: turning all the way round, a pair is a thin line for a third of the time.
local SWAY, SWAY_SPEED = 0.5, 0.8 -- radians to each side; radians of its wave per second
local TURN_DISTANCE = 120 -- studs from the camera; wings further away stand still, facing the front
local TURN_LESS = 40 -- over the last studs before that they sway less and less, so none jumps
local TURN_WHOLE = 60 -- nearer than this they turn in every frame, beyond it in every second one
-- Twelve full plots are 144 pairs with 8,000 bones and over a million triangles, most of them across the station.
-- There a small glow in the wing's colour is even seen better than its dark body.
local SHOW, KEEP = 230, 260 -- studs from the camera: built within the first, taken away beyond the second
local LINGER = 20 -- seconds beyond it before that; a camera that circles far out would have them all built again each time
local FINE, FINE_KEEP = 130, 150 -- the same for particles, lights and splinters
-- The glow in a cube whose wing is not there: a wedge, leaning like a wing. All are one opaque shape, so they are drawn
-- in one go; a picture in each cube cost 150 draw calls from above.
local GLOW_SIZE = Vector3.new(0.5, 4.6, 2.4)
local GLOW_LEAN = CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(math.rad(35), 0, 0)
local LOOK = 0.25 -- seconds between two looks at the distances
local BUILD = 0.002 -- seconds a frame in which wings are built; at least one is

local PlotUi = {}

local panel = nil
local openPlot = nil -- the plot model whose panel is open
local pickCube = nil -- the cube number whose wing is being chosen, or nil for all cubes
local chosenId = nil -- the wing chosen for it
local page: any = nil -- what is in the open window, and keys of what it shows
local busy = false
local displays = {} -- cube part -> { key, model, offset, label, fine, near, still, left }; without a model if it could not be built
local waiting = {} -- cube part -> true: its wing is to be built, or to change
local glows = {} -- cube part -> the glowing part that stands in for a wing that is not there
local wingFolder = nil
-- cube part -> what to undo when it streams out. The same part, with its connections and children,
-- comes back when the player does, so without this each visit would add another set.
local watchedCubes = {}

local REASONS = {
	bad_cube = "That cube is not available.",
	not_owned = "You do not own that wing.",
	too_far = "You are too far from your plot.",
	no_plot = "You do not have a plot yet. Try again in a moment.",
	no_profile = "Your data is still loading. Try again in a moment.",
	bad_request = "That request was not valid.",
	cooldown = "Wait a moment, then try again.",
	busy = "You are already on your way.",
	defeated = "You cannot travel right now.",
	error = "Something went wrong. Try again.",
}

local function reasonText(reason)
	return REASONS[reason] or "That did not work."
end

local function starText(stars)
	return string.rep("\u{2605}", stars or 0)
end

local function capitalise(text)
	return text:sub(1, 1):upper() .. text:sub(2)
end

local function wingTitle(wing)
	local text = Catalog.wings[wing.wingType].name
	if (wing.stars or 0) > 0 then
		text ..= " " .. starText(wing.stars)
	end
	if wing.mutation ~= "normal" then
		text ..= " (" .. Catalog.mutations[wing.mutation].name .. ")"
	end
	return text
end

-- Wings in the world ---------------------------------------------------------------

local function getWingFolder()
	if wingFolder and wingFolder.Parent then
		return wingFolder
	end
	wingFolder = Instance.new("Folder")
	wingFolder.Name = "PlotWings"
	wingFolder.Parent = workspace
	return wingFolder
end

local function removeDisplay(cube)
	waiting[cube] = nil
	local d = displays[cube]
	if not d then
		return
	end
	displays[cube] = nil
	if d.model then
		d.model:Destroy()
	end
	if d.label then
		d.label:Destroy()
	end
end

local function light(plate): Color3
	return Color3.fromRGB(plate.top[1], plate.top[2], plate.top[3])
end

-- Name and mutation over a cube. The lower third stays free: there the income of the wing will stand.
local function makeLabel(cube, wingType, mutation, stars)
	local def = Catalog.wings[wingType]
	local gui = Instance.new("BillboardGui")
	gui.Name = "WingLabel"
	gui.Adornee = cube
	gui.Size = UDim2.fromScale(7.4, 3.2) -- studs; a 1.6 stud gap to the neighbour at the 9 stud cube spacing
	-- front labels sit just above their cube (9.1 to 12.3 studs up), back ones from 16.2, so that from
	-- the platform the back row's labels show above the front row's
	local backRow = (cube:GetAttribute("Cube") or 0) > Catalog.constants.plotCubes
	gui.StudsOffset = Vector3.new(0, if backRow then 8.8 else 5.2, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	local function line(text: string, y: number, high: number, wide: number, align)
		local label = UiKit.text(gui, text, { size = 24, box = UDim2.fromScale(wide, high), position = UDim2.fromScale(0, y), align = align })
		label.TextScaled = true -- the text grows as you come closer
		return label
	end
	local name = line(def.name, 0, 0.37, 1)
	if def.rarity == "exclusive" then
		-- the premium rainbow, still: Ui's moving light only runs on the screen
		local keys = {}
		for i, c in UiTheme.rainbow do
			table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#UiTheme.rainbow - 1), Color3.fromRGB(c[1], c[2], c[3])))
		end
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new(keys)
		gradient.Parent = name
	else
		name.TextColor3 = light(UiTheme.rarity[def.rarity])
	end
	local count = math.min(stars or 0, Catalog.constants.maxStars)
	local mutated = UiTheme.mutation[mutation]
	local second = line(if mutated then Catalog.mutations[mutation].name else capitalise(def.rarity), 0.38, 0.28, if count > 0 then 0.58 else 1, if count > 0 then Enum.TextXAlignment.Right else nil)
	second.TextColor3 = if mutated then light(UiTheme.plates[mutated]) else name.TextColor3
	for i = 1, count do
		UiKit.icon(gui, "star", { size = UDim2.fromScale(0.12, 0.28), position = UDim2.fromScale(0.6 + (i - 1) * 0.12, 0.38) }).Name = "Star"
	end
	gui.Parent = cube
	return gui
end

-- A still copy of the wing model. A worn model is animated by WingVisuals, which rewrites the wing
-- joints every frame at full size, so a scaled-down one would come apart. The clone is not animated.
local function buildStatic(wingType, mutation, stars)
	local ok, built = pcall(WingVisuals.build, wingType, mutation, stars)
	if not ok or not built then
		return nil
	end
	local model = built:Clone()
	built:Destroy()
	local root = model.PrimaryPart
	if not root then
		return model
	end
	root.Anchored = true
	-- the orbiting splinters are placed by the animation; set them in a fixed ring instead, each turned
	-- as WingVisuals turns them, but by no angle that shows only its thin end from the front
	local _, size = WingPicture.seen(model)
	local radius = size.X * 0.35
	local sparks = {}
	for _, part in model:GetChildren() do
		if part.Name:match("^Orbiter") then
			table.insert(sparks, part)
		end
	end
	for i, spark in sparks do
		local joint = spark:FindFirstChildOfClass("Weld")
		if joint then
			local a = i / #sparks * math.pi * 2
			local turn = math.pi * (1 / 3 + 4 / 3 * i / #sparks)
			joint.C0 = CFrame.new(math.cos(a) * radius, size.Y * 0.35 + math.sin(a) * radius * 0.4, math.sin(a) * radius * 0.3 + 1.2)
				* CFrame.Angles(turn, turn * 0.5, 0)
		end
	end
	return model
end

-- What is too small to be seen from afar, with its switch as it was built (particles rest under ReducedMotion).
local function fineOf(model)
	local fine = {}
	for _, d in model:GetDescendants() do
		if d:IsA("ParticleEmitter") or d:IsA("Light") then
			if d.Enabled then
				table.insert(fine, d)
			end
		elseif string.match(d.Name, "^Orbiter") and d:IsA("BasePart") then
			table.insert(fine, d)
		end
	end
	return fine
end

local function showFine(d, near: boolean)
	if d.near == near then
		return
	end
	d.near = near
	for _, one in d.fine do
		if one:IsA("BasePart") then
			one.LocalTransparencyModifier = if near then 0 else 1
		else
			one.Enabled = near
		end
	end
end

-- Where a wing stands now: its broad side to the front of the plot, seen as on the back of its wearer.
local function poseOf(cube, offset: CFrame, away: number): CFrame
	local sway = SWAY * math.sin(os.clock() * SWAY_SPEED) * math.clamp((TURN_DISTANCE - away) / TURN_LESS, 0, 1)
	return cube.CFrame * CFrame.Angles(0, math.pi + sway, 0) * offset
end

-- Rebuild the wing in one cube, `away` studs from the camera, when its attributes differ from what is shown.
local function refreshCube(cube, away: number)
	local wingType = cube:GetAttribute("WingType")
	local mutation = cube:GetAttribute("Mutation")
	local stars = cube:GetAttribute("Stars")
	local key = if type(wingType) == "string" then wingType .. "|" .. tostring(mutation) .. "|" .. tostring(stars) else nil
	local existing = displays[cube]
	if (existing and existing.key) == key then
		return
	end
	removeDisplay(cube)
	if not key or Catalog.wings[wingType] == nil then
		return
	end
	local model = buildStatic(wingType, mutation or "normal", stars or 0)
	if not model then
		displays[cube] = { key = key, fine = {} } -- not again at every look
		return
	end
	model:PivotTo(CFrame.new())
	local box, size = WingPicture.seen(model)
	local scale = math.min(FIT / math.max(size.Y, math.sqrt(size.X ^ 2 + size.Z ^ 2), 0.1), 1)
	if scale < 1 then
		model:ScaleTo(scale)
	end
	-- keep the middle of the wings on the cube's centre while it turns
	local offset = (box.Rotation + box.Position * scale):Inverse()
	model:PivotTo(poseOf(cube, offset, away))
	model.Parent = getWingFolder()
	displays[cube] = { key = key, model = model, offset = offset, label = makeLabel(cube, wingType, mutation, stars), fine = fineOf(model) }
end

-- While a cube has a wing but no model of it (far away, or waiting), a glow in the wing's colour stands there.
local function updateGlow(cube)
	local wingType, d, glow = cube:GetAttribute("WingType"), displays[cube], glows[cube]
	if not watchedCubes[cube] or Catalog.wings[wingType or ""] == nil or d and d.model then
		if glow then
			glows[cube] = nil
			glow:Destroy()
		end
		return
	end
	if not glow then
		glow = Instance.new("WedgePart")
		glow.Name = "FarWing"
		glow.Size = GLOW_SIZE
		glow.CFrame = cube.CFrame * GLOW_LEAN
		glow.Material = Enum.Material.Neon
		glow.Anchored = true
		glow.CanCollide, glow.CanQuery, glow.CanTouch, glow.CastShadow = false, false, false, false
		glow.Parent = getWingFolder()
		glows[cube] = glow
	end
	local _, _, edge = WingLooks.colors(wingType, cube:GetAttribute("Mutation") or "normal")
	glow.Color = edge:Lerp(Color3.new(), 0.15)
end

-- The wing of this cube is built in one of the next frames (buildNearest), or goes at once.
local function askCube(cube)
	if cube:GetAttribute("WingType") == nil then
		removeDisplay(cube)
	else
		waiting[cube] = true
	end
	updateGlow(cube)
end

-- All parts hang on the first one, which stands still in the world: it takes them along, for half of what PivotTo costs.
local function turn(d, at: CFrame)
	local root = d.model.PrimaryPart
	if root then
		root.CFrame = at
	else
		d.model:PivotTo(at)
	end
end

local function unwatchCube(cube)
	local watched = watchedCubes[cube]
	if not watched then
		return
	end
	watchedCubes[cube] = nil
	for _, connection in watched.connections do
		connection:Disconnect()
	end
	watched.edges:Destroy()
	removeDisplay(cube)
	updateGlow(cube)
end

local function watchCube(cube)
	if watchedCubes[cube] then
		return
	end
	-- glowing edges so the clear cube reads as a case; hidden with the cube (locked second row)
	local edges = Instance.new("SelectionBox")
	edges.Name = "Edges"
	edges.Color3 = Color3.fromRGB(170, 215, 255)
	edges.LineThickness = 0.06
	edges.Transparency = 0.4
	edges.Adornee = cube
	edges.Visible = cube.Transparency < 1
	edges.Parent = cube
	local connections = {
		cube:GetPropertyChangedSignal("Transparency"):Connect(function()
			edges.Visible = cube.Transparency < 1
		end),
	}
	watchedCubes[cube] = { connections = connections, edges = edges }
	for _, name in { "WingType", "Mutation", "Stars" } do
		table.insert(connections, cube:GetAttributeChangedSignal(name):Connect(function()
			task.defer(function()
				if watchedCubes[cube] then -- not streamed out meanwhile
					askCube(cube)
				end
			end)
		end))
	end
	askCube(cube)
end

-- What stays far away goes, what comes near is asked for.
local function lookAround(eye: Vector3)
	for cube in watchedCubes do
		local away, d = (cube.Position - eye).Magnitude, displays[cube]
		if d then
			d.left = if away > KEEP then d.left or os.clock() else nil
			if d.left and os.clock() - d.left >= LINGER then
				removeDisplay(cube)
				updateGlow(cube)
			else
				showFine(d, away < (if d.near then FINE_KEEP else FINE))
			end
		elseif away < SHOW then
			askCube(cube)
		end
	end
end

local function isOwn(cube): boolean
	local plot = cube.Parent
	return plot ~= nil and plot:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId
end

-- All at once they would hold up the game for a third of a second whenever the station appears.
-- The player's own come first, then the nearest.
local function buildNearest(eye: Vector3)
	if next(waiting) == nil then
		return
	end
	local order = {}
	for cube in waiting do
		local away = (cube.Position - eye).Magnitude
		if away < SHOW or displays[cube] then
			table.insert(order, { cube = cube, away = away, own = isOwn(cube) })
		else
			waiting[cube] = nil -- lookAround asks again
		end
	end
	table.sort(order, function(a, b)
		if a.own ~= b.own then
			return a.own
		end
		return a.away < b.away
	end)
	local began = os.clock()
	for _, one in order do
		waiting[one.cube] = nil
		local before = displays[one.cube]
		local near = before ~= nil and before.near == true
		refreshCube(one.cube, one.away)
		updateGlow(one.cube)
		local d = displays[one.cube]
		if d then
			showFine(d, one.away < (if near then FINE_KEEP else FINE))
		end
		if os.clock() - began >= BUILD then
			break
		end
	end
end

-- Signs ---------------------------------------------------------------------------

local function refreshSign(plot)
	local sign = plot:FindFirstChild("OwnerSign", true)
	local label = sign and sign:FindFirstChild("Label")
	if label then
		local name = plot:GetAttribute("OwnerName")
		label.Text = if type(name) == "string" then name .. "'s plot" else "Empty plot"
		label.FontFace = DISPLAY_FONT
	end
end

local watchedPlots = {}

-- Also called when a plot streams back in: its sign then says "Empty plot" again, as World built it.
local function watchPlot(plot)
	refreshSign(plot)
	if watchedPlots[plot] then
		return
	end
	watchedPlots[plot] = true
	plot:GetAttributeChangedSignal("OwnerName"):Connect(function()
		refreshSign(plot)
	end)
	plot.DescendantAdded:Connect(function(inst)
		if inst.Name == "OwnerSign" or inst.Name == "Label" then
			task.defer(refreshSign, plot)
		end
	end)
end

-- Window --------------------------------------------------------------------------

-- call() -> true | nil, reason
local function perform(call, successText)
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		local ok, result, reason = pcall(call)
		busy = false
		if not ok then
			Ui.notify(reasonText("error"), "bad")
		elseif result then
			Ui.notify(successText, "good")
		else
			Ui.notify(reasonText(reason), "bad")
		end
		PlotUi.render()
	end)
	PlotUi.render()
end

local function place(cube, wing)
	if busy then
		return
	end
	pickCube, chosenId = nil, nil
	perform(function()
		return Remotes.ask("PlaceWing", cube, wing.id)
	end, wingTitle(wing) .. " is on display.")
end

local function remove(cube)
	if busy then
		return
	end
	pickCube, chosenId = nil, nil
	perform(function()
		return Remotes.ask("ClearCube", cube)
	end, "Cube " .. cube .. " is empty again.")
end

local function wingIn(profile, cube: number)
	local id = profile.plot[tostring(cube)]
	return if id then Rules.findWing(profile, id) else nil
end

local function wingKey(wing)
	return if wing then table.concat({ wing.id, wing.wingType, wing.mutation, tostring(wing.stars or 0) }, "|") else ""
end

-- All cubes -----------------------------------------------------------------------

-- The tile of a cube: its wing, a "+", or a lock.
local function drawCube(cell: Frame, cube: number, wing, locked: boolean)
	local w, h, phone = page.cell.X, page.cell.Y, page.phone
	local tile
	if wing then
		local name = string.gsub(Catalog.wings[wing.wingType].name, " Wings$", "")
		local least = if phone then 16 else 18
		local long = Ui.textBounds(name, "display", least).X > w - 8 -- "Advanced Mechanical": two lines
		tile = Inventory.wingTile(cell, { wingType = wing.wingType, mutation = wing.mutation, stars = wing.stars }, math.min(w, h), {
			w = w, h = h,
			stars = 0, -- they stand higher, over the name
			name = if locked or long then nil else name,
			onClick = if locked then nil else function()
				pickCube, chosenId = cube, nil
				PlotUi.render()
			end,
		})
		local lift = 0
		if long and not locked then
			local high = math.ceil(least * 2.5)
			lift = high - 28
			UiKit.text(tile, name, { name = "Words", size = least, wrap = true, z = 5, box = UDim2.fromOffset(w - 8, high), position = UDim2.fromOffset(4, h - high - 10) })
		end
		UiKit.stars(tile, wing.stars or 0, if phone then 26 else 34, UDim2.new(0.5, 0, 0, h - (if locked then 82 elseif phone then 52 else 66) - lift))
		if locked then
			-- the pass is gone, but a wing left here still counts as displayed: its owner must be able to take it out
			UiKit.button(tile, {
				name = "TakeAway", text = "Take away", color = "red", size = UDim2.fromOffset(w - 16, 48), position = UDim2.fromOffset(8, h - 62), textSize = if phone then 20 else 26,
				onClick = function()
					remove(cube)
				end,
			})
		end
	else
		tile = UiKit.tile(cell, {
			w = w, h = h, color = if locked then "grey" else "sky", art = if locked then "lock" else nil, name = if locked then "Second Row" else "Empty",
			onClick = function()
				if locked then
					(require(script.Parent.StoreUi) :: any).open()
				else
					pickCube, chosenId = cube, nil
					PlotUi.render()
				end
			end,
		})
		if not locked then
			UiKit.text(tile, "+", { name = "Plus", size = if phone then 90 else 120, box = UDim2.new(1, 0, 0.84, 0) })
		end
	end
	local number = UiKit.key(tile, tostring(cube), { side = if phone then 28 else 36, position = UDim2.fromOffset(-5, -6) })
	number.Name = "Number"
end

local function openCubes(body: Frame)
	local w, h, phone = Inventory.room(body)
	if phone then -- one row to push sideways
		page.cell = Vector2.new(148, 200)
		page.list = UiKit.list(body, { across = true, gap = 14, pad = 12, size = UDim2.fromOffset(w, h) })
		page.rows = Inventory.rowCache()
	else
		local room = w - 36
		local cols = math.clamp((room + 16) // 200, 1, 4)
		page.cell = Vector2.new((room - (cols - 1) * 16) // cols, 220)
		page.grid = UiGrid.new(body, { tile = page.cell, step = page.cell + Vector2.new(16, 20), size = UDim2.fromOffset(w, h - 4), position = UDim2.fromOffset(0, 2) })
		UiKit.text(panel.head, "You can still wear these wings.", { size = 20, font = "body", light = "text", align = Enum.TextXAlignment.Right, box = UDim2.new(1, -10, 0, 30), position = UDim2.fromOffset(0, 36) }) -- between the window's edge and the tiles
	end
end

local function renderCubes(profile)
	local open = Rules.plotCubes(profile)
	local items = {}
	for cube = 1, Catalog.constants.plotCubesPass do
		local wing, locked = wingIn(profile, cube), cube > open
		table.insert(items, {
			id = "cube" .. cube,
			key = wingKey(wing) .. "|" .. tostring(locked),
			draw = function(cell)
				drawCube(cell, cube, wing, locked)
			end,
		})
	end
	if page.grid then
		page.grid.set(items)
		return
	end
	for _, item in items do
		item.build = function()
			local cell = Inventory.box(page.list, "Tile", { x = 0, y = 0, w = page.cell.X, h = page.cell.Y })
			item.draw(cell)
			return cell
		end
	end
	page.rows.sync(items)
end

-- The wing for one cube --------------------------------------------------------------

local function openPicker(body: Frame)
	for key, part in Inventory.beside(body) do
		page[key] = part
	end
	local phone = page.phone
	local side = if phone then 48 else 56
	UiKit.button(panel.head, {
		name = "ToCubes", text = "", art = "arrow", turn = -90, color = "blue", size = UDim2.fromOffset(side, side), position = UDim2.new(1, -side - 8, 0, if phone then -3 else -1),
		onClick = function()
			pickCube, chosenId = nil, nil
			PlotUi.render()
		end,
	})
end

-- The chosen wing with "Place"; without a choice the one that stands in the cube. That one can be taken away.
local function drawPicked(cube: number, wing, chosen: boolean, full: boolean)
	local phone, wide = page.phone, page.wide
	UiKit.clear(page.pane)
	page.buttons = {}
	if not wing then
		UiKit.text(Inventory.pane(page.pane, nil, phone), "Choose a wing for cube " .. cube, {
			size = if phone then 22 else 28, fit = true, wrap = true, ink = "muted", box = UDim2.new(1, -32, 1, 0), position = UDim2.fromOffset(16, 0),
		})
		return
	end
	local what = Inventory.wingInfo(wing)
	local face = Inventory.pane(page.pane, what.rarity, phone)
	local side, high = if phone then 8 else 14, if phone then 50 else 64
	local inner = page.high - (if phone then 5 else 9)
	Inventory.info(face, what, wide, inner - high - (if phone then 14 else 28), phone)
	local room, y = wide - 2 * side, inner - high - (if phone then 7 else 12)
	local both = chosen and full
	if chosen then
		table.insert(page.buttons, UiKit.button(face, {
			name = "Place", text = "Place", color = "green", size = UDim2.fromOffset(if both then room - 138 else room, high), position = UDim2.fromOffset(side, y), textSize = if phone then 26 else 38,
			onClick = function()
				place(cube, wing)
			end,
		}))
	end
	if full then
		table.insert(page.buttons, UiKit.button(face, {
			name = "TakeAway", text = "Take away", color = "red", size = UDim2.fromOffset(if both then 128 else room, high), position = UDim2.fromOffset(if both then side + room - 128 else side, y),
			textSize = if both then 20 elseif phone then 26 else 38,
			onClick = function()
				remove(cube)
			end,
		}))
	end
end

local function renderPicker(profile)
	local cube = pickCube :: number
	local wings = {}
	for _, wing in profile.wings do
		if not Rules.isDisplayed(profile, wing.id) then
			table.insert(wings, wing)
		end
	end
	local chosen = nil
	for _, wing in wings do
		if wing.id == chosenId then
			chosen = wing
		end
	end
	chosenId = if chosen then chosen.id else nil
	local items = {}
	for _, wing in Inventory.sorted(wings) do
		local id = wing.id
		table.insert(items, Inventory.wingItem(wing, page.tile, function()
			return { selected = id == chosenId, tick = id == profile.equippedWing }
		end, function()
			chosenId = id
			PlotUi.render()
		end))
	end
	page.grid.set(items)
	if #wings == 0 and not page.nothing then
		page.nothing = Inventory.nothing(page.body, "plot", "Every wing you own is already on display.", page.gridBox)
	elseif #wings > 0 and page.nothing then
		page.nothing:Destroy()
		page.nothing = nil
	end

	local current = wingIn(profile, cube)
	local shown = chosen or current
	local key = wingKey(shown) .. "|" .. tostring(chosen ~= nil) .. "|" .. tostring(current ~= nil) .. "|" .. (if shown then LimitNote.of(shown) or "" else "")
	if key ~= page.key then
		page.key = key
		drawPicked(cube, shown, chosen ~= nil, current ~= nil)
	end
	for _, button in page.buttons do
		UiKit.setButton(button, if busy then { busy = true } else { enabled = true })
	end
end

function PlotUi.render()
	local profile = State.get()
	if not page or not profile then
		return
	end
	if pickCube and pickCube > Rules.plotCubes(profile) then
		pickCube, chosenId = nil, nil
	end
	local step = pickCube or 0
	if page.step ~= step then -- the cubes and the choice for one are different pages: each starts empty and at its top
		local body = page.body
		UiKit.clear(body)
		UiKit.clear(panel.head)
		page = { body = body, phone = Ui.view().kind == "phone", step = step }
		panel.setTitle(if pickCube then "Cube " .. pickCube else "Your Plot");
		(if pickCube then openPicker else openCubes)(body)
	end
	(if pickCube then renderPicker else renderCubes)(profile)
end

local function atPlot(plot)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local platform = plot:FindFirstChild("Platform")
	if not root or not platform then
		return false
	end
	local at = platform.CFrame:PointToObjectSpace(root.Position)
	local outX = math.max(math.abs(at.X) - platform.Size.X / 2, 0)
	local outZ = math.max(math.abs(at.Z) - platform.Size.Z / 2, 0)
	return outX * outX + outZ * outZ <= EDGE_MARGIN * EDGE_MARGIN and math.abs(at.Y) <= HEIGHT_LIMIT
end

-- Whether the player stands on their own plot.
function PlotUi.isHome(): boolean
	for _, plot in CollectionService:GetTagged("Plot") do
		if plot:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId then
			return atPlot(plot)
		end
	end
	return false
end

local function taggedAncestor(instance, tagName)
	local current = instance
	while current do
		if CollectionService:HasTag(current, tagName) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function onPrompt(prompt, triggerer)
	if triggerer ~= Players.LocalPlayer or not taggedAncestor(prompt, "PlotPanel") then
		return
	end
	local plot = taggedAncestor(prompt, "Plot")
	local ownerId = plot and plot:GetAttribute("OwnerUserId")
	if ownerId ~= Players.LocalPlayer.UserId then
		local name = plot and plot:GetAttribute("OwnerName")
		Ui.notify(if type(name) == "string" then "This plot belongs to " .. name .. "." else "This plot is empty.", "info")
		return
	end
	pickCube, chosenId = nil, nil
	openPlot = plot
	panel.open()
	PlotUi.render()
end

local function goToPlot()
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		local ok, result, reason = pcall(function()
			return Remotes.fn("GoToPlot"):InvokeServer()
		end)
		busy = false
		if not ok then
			Ui.notify(reasonText("error"), "bad")
		elseif not result then
			Ui.notify(reasonText(reason), "bad")
		end
	end)
end

function PlotUi.start()
	Ui.addPage("Plot", {
		id = "plot", title = "Your Plot", art = "plot", order = 1,
		show = function(body)
			page = { body = body }
			if not State.get() then
				UiKit.text(body, "Loading...", { size = 24, ink = "muted" })
			end
			PlotUi.render()
		end,
		hide = function()
			page = nil
			UiKit.clear(panel.head)
		end,
	})
	panel = Ui.window("Plot", { title = "Your Plot", art = "plot" })
	State.onChange(PlotUi.render)
	Ui.hudButton("plot", "Plot", goToPlot)

	for _, cube in CollectionService:GetTagged("PlotCube") do
		watchCube(cube)
	end
	CollectionService:GetInstanceAddedSignal("PlotCube"):Connect(watchCube)
	CollectionService:GetInstanceRemovedSignal("PlotCube"):Connect(unwatchCube)
	for _, plot in CollectionService:GetTagged("Plot") do
		watchPlot(plot)
	end
	CollectionService:GetInstanceAddedSignal("Plot"):Connect(watchPlot)

	-- shown as plain parts until their meshes were here
	WingVisuals.onArrived(function(wingType)
		for cube, d in displays do
			if cube:GetAttribute("WingType") == wingType then
				d.key = nil -- the plain ones stay until its turn comes
				waiting[cube] = true
			end
		end
	end)

	ProximityPromptService.PromptTriggered:Connect(onPrompt)
	local looked, frame = -math.huge, 0
	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local eye = camera and camera.CFrame.Position
		if eye then
			if os.clock() - looked >= LOOK then
				looked = os.clock()
				lookAround(eye)
			end
			buildNearest(eye)
		end
		frame += 1
		for cube, d in displays do
			if d.model and d.model.Parent and cube.Parent and eye then
				local away = (cube.Position - eye).Magnitude
				local still = away > TURN_DISTANCE
				if away <= TURN_WHOLE or not still and (frame + (cube:GetAttribute("Cube") or 0)) % 2 == 0 or still and not d.still then
					turn(d, poseOf(cube, d.offset, away))
					d.still = still
				end
			end
		end
		if panel.isOpen() and openPlot and not atPlot(openPlot) then
			panel.close()
		end
	end)
end

return PlotUi
