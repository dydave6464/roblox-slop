-- The window Rewards with the pages Daily and Quests, its button in the menu with a "!" while something can be claimed,
-- and the offer of the daily reward: at most once after joining, when nothing else wants the player's eyes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyUi = require(script.Parent.DailyUi)
local FightController = require(script.Parent.FightController)
local GoalLine = require(script.Parent.GoalLine)
local QuestsUi = require(script.Parent.QuestsUi)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Daily = require(Shared:WaitForChild("Daily"))
local Explore = require(Shared:WaitForChild("Explore"))
local Format = require(Shared:WaitForChild("Format"))

local WINDOW = "Rewards"
local LOOK = 1 -- seconds between two looks at the clock
local FIRST_WAIT = 4 -- the pay for the time away and the news about portals come first
local STEP, QUIET = 0.5, 1.5 -- nothing else may have been there for so long
local PATIENCE = 60 -- seconds of playing after which the offer is not made any more

local RewardsUi = {}

local window: any = nil
local purse: any = nil -- the Coins in the head of the window
local dots: { [string]: boolean } = {}
local byItself = false -- it is open, and nobody asked for it
local opened = false -- the player has seen it since joining

local function setPurse()
	local profile = State.get()
	if purse and profile then
		purse.set(Format.short(profile.coins), profile.coins)
	end
end

local function drawHead()
	UiKit.clear(window.head)
	local phone = Ui.view().kind == "phone"
	local w, h = if phone then 136 else 220, if phone then 36 else 50
	purse = UiKit.counter(window.head, {
		art = "coins", color = "gold", textSize = if phone then 22 else 30, size = UDim2.fromOffset(w, h), position = UDim2.new(1, -w - 6, 0.5, -h / 2),
		format = function(n)
			return Format.short(math.floor(n))
		end,
	})
	setPurse()
end

local function readyPage(profile): string?
	return if DailyUi.isReady(profile) then "daily" elseif QuestsUi.isReady(profile) then "quests" else nil
end

local function open(page: string?)
	opened = true
	if page then
		window.setPage(page)
	end
	drawHead()
	window.open()
end

local function setDots()
	local profile = State.get()
	for id, page in if profile then { daily = DailyUi, quests = QuestsUi } else {} do
		local ready = page.isReady(profile)
		if dots[id] ~= ready then -- setting it draws the badge anew
			dots[id] = ready
			Ui.setDot("rewards", id, ready)
		end
	end
end

-- Another window, the rewards of a fight, a trade request, a fight, or news that wait for their turn.
local function isTaken(profile): boolean
	return GoalLine.isCovered() or FightController.isFighting() or (profile.portalNews ~= nil and Explore.portalNews(profile) ~= nil)
end

local function offer()
	task.wait(FIRST_WAIT)
	local quiet, waited = 0, 0
	while not opened and waited < PATIENCE do
		local profile = State.get()
		if not profile or profile.firstFlight.pickaxe == nil then
			quiet = 0 -- a new player gets it in this session too, after the fifth step
		elseif not Daily.isOffered(profile, workspace:GetServerTimeNow()) then
			return
		elseif isTaken(profile) then
			quiet = 0
			if not Ui.anyOpen() then
				waited += STEP
			end
		elseif quiet >= QUIET then
			open("daily")
			byItself = true
			return
		else
			quiet += STEP
			waited += STEP
		end
		task.wait(STEP)
	end
end

function RewardsUi.start()
	window = Ui.window(WINDOW, { title = "Rewards", art = "gift", tabs = true })
	window.onClose(function()
		byItself = false
	end)
	FightController.onChange(function()
		if byItself and FightController.isFighting() then
			window.close() -- it would keep the player from shooting
		end
	end)
	local function target(): GuiObject?
		return purse and purse.frame
	end
	DailyUi.setup(target)
	QuestsUi.setup(target)
	Ui.addPage(WINDOW, DailyUi.page)
	Ui.addPage(WINDOW, QuestsUi.page)
	Ui.hudButton("rewards", "Rewards", function()
		if window.isOpen() then
			window.close()
		else
			local profile = State.get()
			open(profile and readyPage(profile))
		end
	end)
	local kind = Ui.view().kind
	Ui.onLayout(function()
		if kind ~= Ui.view().kind then
			kind = Ui.view().kind
			if window.isOpen() then
				drawHead()
			end
		end
	end)
	State.onChange(function()
		setPurse()
		setDots()
	end)
	task.spawn(function()
		while true do
			task.wait(LOOK) -- a day may end, and a claim that was refused leaves its "!"
			setDots()
			if window.isOpen() then
				DailyUi.look()
				QuestsUi.look()
			end
		end
	end)
	local offering = false
	State.onChange(function()
		if not offering then
			offering = true
			offer() -- onChange runs this in its own thread
		end
	end)
end

return RewardsUi
