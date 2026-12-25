-- The Star Arena for the player: a banner when the way in to an event opens, the goal line with "Join" while it is
-- open and with "Leave" while they are there, in the guardian's fight a "Leave" button of its own. First Flight keeps
-- the line until it is done: a beginner has both in the button beside the map. The server (Arena) decides everything;
-- this only asks.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GoalLine = require(script.Parent.GoalLine)
local Remotes = require(script.Parent.Remotes)
local Ui = require(script.Parent.Ui)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Gather = require(Shared:WaitForChild("Gather"))

local EVENT = "arena" -- its button beside the map
local WORTH_SAYING = 10 -- seconds: less is not announced

local LOOKS = {
	leviathan = {
		art = "skull", color = "purple", text = "A giant guardian comes to the Star Arena. Fight it together!", short = "Fight it together!",
		there = "Fight the Rift Leviathan together",
	},
	star_heart = {
		art = "crystal", color = "magenta", text = "A giant crystal grows in the Star Arena. Break it together!", short = "Break it together!",
		there = "Break the Star Heart together",
	},
}

local ArenaUi = {}

export type Event = { kind: string, id: string, opensAt: number, startsAt: number, endsAt: number, joinUntil: number }

local player = Players.LocalPlayer
local event: Event? = nil -- what ArenaEvent last said
local announced: string? = nil -- the id of the event that had its banner
local busy = false -- on the way there or back
local buttonKey = "" -- what the event button was set for

local function now(): number
	return workspace:GetServerTimeNow()
end

local function isThere(): boolean
	return player:GetAttribute("InArena") == true
end

-- The event of this server, from the opening of its way in to its end; for the signs.
function ArenaUi.current(): Event?
	return event
end

local function mayJoin(): boolean
	return event ~= nil and not isThere() and now() < event.joinUntil
end

local refresh: () -> ()

-- The server answers when the trip is over; a refusal it says itself.
local function ask(name: string)
	if busy then
		return
	end
	busy = true
	refresh()
	task.spawn(function()
		local called, err = pcall(Remotes.ask, name)
		busy = false
		if not called then
			warn(name .. ": " .. tostring(err))
			Ui.notify("That did not work. Try again.", "answer")
		end
		refresh()
	end)
end

local function join()
	if mayJoin() then
		ask("ArenaJoin")
	end
end

local function leave()
	if isThere() then
		ask("ArenaLeave")
	end
end

---------------------------------------------------------------- the line
-- What an event of this kind says in the line while the player is there; `longest` is the longest it can be.
type Teller = { longest: string, say: () -> string? }
local tellers: { [string]: Teller } = {}
function ArenaUi.tell(kind: string, longest: string, say: () -> string?)
	tellers[kind] = { longest = longest, say = say }
end

local function clockOf(own: Event): () -> string
	return function()
		local at = now()
		return Format.time((if at < own.startsAt then own.startsAt else own.endsAt) - at)
	end
end

local function goal(): GoalLine.Goal?
	local own = event
	if busy then
		return nil
	end
	local there = isThere()
	if not there and not mayJoin() then
		return nil
	end
	local button = if there then { text = "Leave", color = "orange", onClick = leave } else { text = "Join", color = "green", onClick = join }
	if not own then
		return { text = "Back to where you came from", tag = "Arena", color = "purple", button = button }
	end
	local look, name = LOOKS[own.kind], Gather.kinds[own.kind].name
	local teller = if there and now() >= own.startsAt then tellers[own.kind] else nil
	if teller and teller.say() then
		return { text = teller.longest, live = teller.say, tag = "Arena", color = look.color, clock = clockOf(own), button = button }
	end
	local text = if now() < own.startsAt then name .. " starts in" elseif there then look.there else name .. " ends in"
	return { text = text, tag = "Arena", color = look.color, clock = clockOf(own), button = button }
end

-- The button beside the map: also where the line has no place, beside a guardian or under a notice.
local function showButton()
	local own = event
	if isThere() and not busy and GoalLine.isTaken() then
		if buttonKey ~= "leave" then
			buttonKey = "leave"
			Ui.setEvent(EVENT, { art = "arrow", color = "orange", endsAt = math.huge, text = "Leave", stays = true, onClick = leave })
		end
		return
	end
	local endsAt = if own then (if now() < own.startsAt then own.startsAt else own.joinUntil) else 0
	local key = if own and mayJoin() and announced == own.id .. " done" then `{own.id} {endsAt}` else ""
	if key == buttonKey then
		return
	end
	buttonKey = key
	if own and key ~= "" then
		local look = LOOKS[own.kind]
		Ui.setEvent(EVENT, { art = look.art, color = look.color, endsAt = endsAt, onClick = join })
	else
		Ui.setEvent(EVENT, nil)
	end
end

local function announce(own: Event)
	if announced == own.id or announced == own.id .. " done" then
		return
	end
	announced = own.id
	local function done()
		if announced == own.id then
			announced = own.id .. " done" -- its button comes after the banner
			showButton()
		end
	end
	local at = now()
	if isThere() or not mayJoin() or own.startsAt - at < WORTH_SAYING then
		done()
		return
	end
	local look = LOOKS[own.kind]
	Ui.banner({
		art = look.art, color = look.color, title = Gather.kinds[own.kind].name, text = look.text, short = look.short, endsAt = own.startsAt,
		action = "Join", onAction = join, onDone = done,
	})
end

---------------------------------------------------------------- start
local leaveButton: TextButton? = nil

function refresh()
	if event and now() >= event.endsAt then
		event = nil
	end
	if event then
		announce(event)
	end
	GoalLine.refresh()
	showButton()
	Ui.setState({ leave = isThere() })
	if leaveButton then
		leaveButton.Visible = isThere()
	end
end

local function onEvent(data: any)
	event = if type(data) == "table" and LOOKS[data.kind] and type(data.joinUntil) == "number" then data else nil
	refresh()
end

function ArenaUi.start()
	leaveButton = Ui.hudButton("leave", "Leave", leave)
	GoalLine.setSecond(goal)
	player:GetAttributeChangedSignal("InArena"):Connect(refresh)
	local heard = false
	Remotes.event("ArenaEvent").OnClientEvent:Connect(function(data)
		heard = true
		onEvent(data)
	end)
	refresh()
	task.spawn(function()
		local ok, running = pcall(Remotes.ask, "GetArenaEvent")
		if ok and not heard then -- what arrived meanwhile is newer than this answer
			onEvent(running)
		end
	end)
	while true do
		task.wait(1)
		local ok, err = pcall(refresh)
		if not ok then
			warn("ArenaUi: " .. tostring(err))
		end
	end
end

return ArenaUi
