-- The page "Codes" of the window "Settings": a field, "Redeem", and the answer in words. The server knows the codes.
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Rewards = require(Shared:WaitForChild("Rewards"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local LONGEST = 60 -- more than any code has, with room for spaces

local CodesUi = {}

local page: any = nil -- the page on screen: field, button, answer
local typed = "" -- stays when the page is drawn again
local answer = { text = "", good = false }
local asking = false

local REASONS = {
	unknown = "That code does not work. Check the letters.",
	used = "You have used this code already.",
	over = "This code is over.",
	too_many = "Too many tries. Wait a minute, then try again.",
	inventory_full = "Make room for a wing first. The code still works then.",
	no_profile = "Your data is still loading. Try again in a moment.",
	error = "Something went wrong. Try again.",
}

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function render()
	if not page then
		return
	end
	UiKit.setButton(page.button, if asking then { busy = true } else { enabled = true })
	page.answer.Text = answer.text
	page.answer.TextColor3 = rgb(if answer.good then UiTheme.ink.good else UiTheme.ink.bad)
end

local function redeem()
	if asking then
		return
	end
	local code = string.gsub(typed, "%s+", "")
	if code == "" then
		answer = { text = "Type a code first.", good = false }
		render()
		return
	end
	local sent = typed
	asking = true
	answer = { text = "", good = false }
	render()
	task.spawn(function()
		local ok, given, reason = pcall(function()
			return Remotes.fn("RedeemCode"):InvokeServer(code)
		end)
		asking = false
		if ok and given then
			answer = { text = "You got " .. Rewards.text(given) .. "!", good = true }
			if typed == sent then -- else the next code is being typed
				typed = ""
				if page then
					page.field.Text = ""
				end
			end
			Sounds.play("reward_rare")
		else
			answer = { text = (if ok then REASONS[reason] else REASONS.error) or "That did not work.", good = false }
			Sounds.play("purchase_error")
		end
		if not page then -- closed during the wait
			Ui.notify(answer.text, if answer.good then "good" else "bad")
			answer = { text = "", good = false }
		end
		render()
	end)
end

local function show(body: Frame)
	local phone = Ui.view().kind == "phone"
	local frame = body.Parent :: Frame
	local w = frame.Size.X.Offset + body.Size.X.Offset
	local side, high = if phone then 10 else 24, if phone then 52 else 64
	local buttonW = if phone then 140 else w - 2 * side
	-- on a phone all in the upper half: the keyboard covers the lower one
	local top = if phone then 10 else 62
	if not phone then
		UiKit.text(body, "Do you have a code?", { name = "Title", size = 28, font = "display", ink = "text", box = UDim2.fromOffset(w, 40), position = UDim2.fromOffset(0, 14) })
	end
	local fieldW = if phone then w - 2 * side - buttonW - 10 else w - 2 * side
	local plate = UiKit.plate(body, "white", { name = "FieldPlate", size = UDim2.fromOffset(fieldW, high), position = UDim2.fromOffset(side, top), corner = 12, stroke = 4, lip = 4, gloss = false })
	local field = Instance.new("TextBox")
	field.Name = "Field"
	field.BackgroundTransparency = 1
	field.Size = UDim2.new(1, -24, 1, 0)
	field.Position = UDim2.fromOffset(12, 0)
	field.FontFace = Font.fromEnum(Enum.Font.BuilderSansExtraBold)
	field.TextSize = if phone then 22 else 26
	field.TextColor3 = rgb(UiTheme.ink.text)
	field.PlaceholderText = "Type a code"
	field.PlaceholderColor3 = rgb(UiTheme.ink.muted)
	field.TextXAlignment = Enum.TextXAlignment.Left
	field.TextTruncate = Enum.TextTruncate.AtEnd
	field.ClearTextOnFocus = false
	field.ZIndex = 3
	field.Text = typed
	field:GetPropertyChangedSignal("Text"):Connect(function()
		if #field.Text > LONGEST then
			field.Text = string.sub(field.Text, 1, LONGEST)
		end
		typed = field.Text
	end)
	field.FocusLost:Connect(function(enter: boolean)
		if enter then
			redeem()
		end
	end)
	field.Parent = plate.face
	local button = UiKit.button(body, {
		name = "Redeem", text = "Redeem", color = "green", size = UDim2.fromOffset(buttonW, high), textSize = if phone then 24 else 34, onClick = redeem,
		position = if phone then UDim2.fromOffset(w - side - buttonW, top) else UDim2.fromOffset(side, top + high + 18),
	})
	local below = if phone then top + high + 6 else top + 2 * high + 30
	page = {
		field = field, button = button,
		answer = UiKit.text(body, "", {
			name = "Answer", size = if phone then 18 else 24, fit = true, wrap = true, ink = "bad",
			box = UDim2.fromOffset(w - 2 * side, if phone then 66 else 84), position = UDim2.fromOffset(side, below),
		}),
	}
	render()
end

function CodesUi.start()
	Ui.addPage("Settings", {
		id = "codes", title = "Codes", art = "coins", order = 2, show = show,
		hide = function()
			page = nil
			if not asking then
				answer = { text = "", good = false }
			end
		end,
	})
end

return CodesUi
