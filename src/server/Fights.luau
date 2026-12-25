-- Who is in a guardian's fight, decided here five times a second, and which of their three weapon
-- slots they hold. Everybody's client builds guns and poses from the attributes set here on the
-- character: Fighting (planet id), GunWing, GunWingId, GunMutation, GunStars, GunSlot. Boss asks this module who
-- is in; it asks Boss for the fights.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Flight = require(script.Parent.Flight)
local Limiter = require(script.Parent.Limiter)
local Meditation = require(script.Parent.Meditation)
local Remotes = require(script.Parent.Remotes)
local GunRules = require(ReplicatedStorage.Shared.GunRules)
local Rules = require(ReplicatedStorage.Shared.Rules)

local CHECK_INTERVAL = 0.2
local DOWN_AFTER = 4 -- seconds in the fight after which nobody may still be up in the air
local DOWN_HEIGHT = 40 -- studs above the arena's ground that count as up in the air
local DOWN_EDGE = 8 -- studs inside the arena's edge where such a player is put
local STAND = 5 -- studs above the ground they are put at
local SELECT_GAP = 0.1 -- seconds between two changes; the last one asked for in between comes after it

local ATTRIBUTES = { "Fighting", "GunWing", "GunWingId", "GunMutation", "GunStars", "GunSlot" }

local Fights = {}

type Fighter = {
	planetId: string,
	character: Model,
	humanoid: Humanoid,
	since: number,
	slot: number,
	wingId: string?,
	wingType: string?,
	choice: string?, -- the player's, as far as it is about the held weapon, when that was taken; see choiceOf
	readyAt: number, -- no shot before this time, while the weapon changes
	wanted: number?, -- a slot asked for too soon after the last one
	walkSpeed: number, -- the humanoid's own values, to put back
	jumpHeight: number,
	useJumpPower: boolean,
}

local fighters: { [Player]: Fighter } = {}
local defeated: { [Player]: Fighter } = setmetatable({}, { __mode = "k" }) :: any -- let go of because they were defeated

function Fights.planetOf(player: Player): string?
	local f = fighters[player]
	return if f then f.planetId else nil
end

-- The fight in which the player's body was defeated: this module may have let go of it before anybody hears of that.
function Fights.defeatedIn(player: Player): string?
	local f = fighters[player] or defeated[player]
	return if f and f.character == player.Character then f.planetId else nil
end

-- The wing in the player's hands; nil outside a fight and while the weapon changes. `early`: seconds
-- of the change to forgive, because messages do not arrive evenly.
function Fights.wingOf(player: Player, early: number?)
	local f = fighters[player]
	if not f or os.clock() < f.readyAt - (early or 0) then
		return nil
	end
	local profile = Data.get(player)
	return if profile then Rules.findWing(profile, f.wingId) else nil
end

---------------------------------------------------------------- weapon
-- What the player has chosen that is about a wing held in a slot: the worn wing, the choice for that slot,
-- and whether the wing is the choice for the other one. Anything else leaves it in the hands.
local function choiceOf(profile, slot: number, wingId: string): string
	local chosen = profile.gunSlots or {}
	local own, other = chosen[tostring(slot)], chosen[tostring(5 - slot)]
	return table.concat({ tostring(profile.equippedWing), tostring(own), tostring(other == wingId) }, "|")
end

-- The weapon in the hands, as Rules.gunSlots wants it: nil when the player has chosen otherwise.
local function heldOf(profile, f: Fighter?)
	if f and f.wingId and f.choice == choiceOf(profile, f.slot, f.wingId) then
		return { slot = f.slot, id = f.wingId }
	end
	return nil
end

-- The slots of a fighter, and whether the held wing keeps its place in them; the clients work out the
-- same from GunSlot and GunWingId.
local function slotsOf(profile, f: Fighter)
	local held = heldOf(profile, f)
	return Rules.gunSlots(profile, held), held ~= nil
end

-- Puts the wing of a slot into the hands (slot 1 if there is no such slot) and shows it; without `slot`
-- what is there goes on, as far as it can. Only another weapon than the one held brings the pause. False
-- if the player has no wing for a gun at all.
local function hold(player: Player, f: Fighter, slot: number?): boolean
	local profile = Data.get(player)
	if not profile then
		return false
	end
	local slots, kept = slotsOf(profile, f)
	if not slot then
		slot = f.slot
		for i, wing in if kept then slots else {} do
			if wing.id == f.wingId then
				slot = i -- a slot before it may be gone
			end
		end
	end
	if not slots[slot] then
		slot = 1
	end
	local wing = slots[slot]
	if not wing then
		return false
	end
	if f.wingId and (f.wingId ~= wing.id or f.wingType ~= wing.wingType) then
		f.readyAt = os.clock() + GunRules.SWITCH
	end
	f.slot, f.wingId, f.wingType, f.choice = slot, wing.id, wing.wingType, choiceOf(profile, slot, wing.id)
	f.character:SetAttribute("GunWing", wing.wingType)
	f.character:SetAttribute("GunWingId", wing.id)
	f.character:SetAttribute("GunMutation", wing.mutation or "normal")
	f.character:SetAttribute("GunStars", wing.stars or 0)
	f.character:SetAttribute("GunSlot", slot)
	return true
end

local function selectGun(player: Player, slot: any)
	local f = fighters[player]
	if not f or (slot ~= 1 and slot ~= 2 and slot ~= 3) then
		return
	end
	-- before the look at the slots, which goes through all wings
	if not Limiter.allow(player, "SelectGun", SELECT_GAP) then
		f.wanted = slot
		return
	end
	f.wanted = nil
	local profile = Data.get(player)
	if profile and slotsOf(profile, f)[slot] then
		hold(player, f, slot)
	end
end

-- Remote: chooses the wing of slot 2 or 3 for good; nil lets the slot fill itself.
local function setGunSlot(player: Player, slot: any, wingId: any)
	if wingId ~= nil and type(wingId) ~= "string" then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local ok, reason = Rules.setGunSlot(profile, slot, wingId, heldOf(profile, fighters[player]))
	if not ok then
		return nil, reason
	end
	Data.changed(player)
	return true
end

---------------------------------------------------------------- in and out
local function leave(player: Player)
	local f = fighters[player]
	if not f then
		return
	end
	fighters[player] = nil
	for _, name in ATTRIBUTES do
		f.character:SetAttribute(name, nil)
	end
	f.humanoid.WalkSpeed = f.walkSpeed
	f.humanoid.JumpHeight = f.jumpHeight
	f.humanoid.UseJumpPower = f.useJumpPower
end

local function enter(player: Player, planetId: string, character: Model, humanoid: Humanoid)
	local f: Fighter = {
		planetId = planetId,
		character = character,
		humanoid = humanoid,
		since = os.clock(),
		slot = 1,
		readyAt = 0,
		walkSpeed = humanoid.WalkSpeed,
		jumpHeight = humanoid.JumpHeight,
		useJumpPower = humanoid.UseJumpPower,
	}
	if not hold(player, f, 1) then
		return
	end
	fighters[player] = f
	Meditation.stop(player)
	humanoid.UseJumpPower = false
	humanoid.WalkSpeed = GunRules.RUN
	humanoid.JumpHeight = GunRules.JUMP
	character:SetAttribute("Fighting", planetId) -- last: the clients find the gun's attributes set
end

-- The running fight the player is in or comes into at `position`; the one they are in goes first.
local function fightAt(player: Player, position: Vector3, fights, current: string?)
	local profile = Data.get(player)
	if not profile or not Rules.findWing(profile, profile.equippedWing) then
		return nil
	end
	local found = nil
	for _, fight in fights do
		local dx, dz = position.X - fight.center.X, position.Z - fight.center.Z
		local was = fight.planetId == current
		if
			(fight.open or profile.unlocked[fight.planetId] == true)
			and GunRules.inZone(math.sqrt(dx * dx + dz * dz), position.Y - fight.groundY, fight.radius, was)
		then
			if was then
				return fight
			end
			found = found or fight
		end
	end
	return found
end

-- Straight down, or as near to that as the arena reaches.
local function bringDown(player: Player, position: Vector3, fight)
	local ground = Vector3.new(fight.center.X, fight.groundY + STAND, fight.center.Z)
	local out = Vector3.new(position.X - ground.X, 0, position.Z - ground.Z)
	local limit = fight.radius - DOWN_EDGE
	if out.Magnitude > limit then
		out = out.Unit * limit
	end
	local at = ground + out
	Flight.teleport(player, if out.Magnitude > 1 then CFrame.lookAt(at, ground) else CFrame.new(at))
end

local function check(player: Player, fights)
	local character = player.Character
	local position = Flight.position(player) -- nil for the defeated
	local f = fighters[player]
	if f and (f.character ~= character or not position) then
		leave(player)
		defeated[player] = f
		f = nil
	end
	if not character or not position then
		return
	end
	local fight = fightAt(player, position, fights, f and f.planetId)
	if f and not (fight and fight.planetId == f.planetId) then
		leave(player)
		f = nil
	end
	if not fight then
		return
	end
	-- required here, not at the top: Travel need not be loaded first
	local travelling = require(script.Parent.Travel).isMoving(player) -- held on the way to somewhere else
	if not f then
		if travelling then
			return -- comes in when the trip is over, if it ended here
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			enter(player, fight.planetId, character, humanoid)
		end
		return
	end
	if f.wanted then
		selectGun(player, f.wanted)
	end
	if
		os.clock() - f.since >= DOWN_AFTER
		and position.Y - fight.groundY > DOWN_HEIGHT
		and not travelling
	then
		bringDown(player, position, fight)
	end
end

function Fights.start()
	Remotes.on("SelectGun", selectGun)
	Remotes.handle("SetGunSlot", Limiter.wrap("SetGunSlot", setGunSlot))
	Remotes.on("GunsTold", function(player) -- the line of the first fight has been shown
		local profile = Data.get(player)
		if profile and not profile.gunsTold then
			profile.gunsTold = true
			Data.changed(player)
		end
	end)

	-- a wing sold, traded, evolved or worn in the middle of a fight
	Data.onChanged(function(player)
		local f = fighters[player]
		if f and not hold(player, f) then
			leave(player)
		end
	end)

	Players.PlayerRemoving:Connect(leave)

	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			-- required here, not at the top: Boss uses Fights too
			local listed, fights = pcall(function()
				return require(script.Parent.Boss).fights()
			end)
			if not listed then
				warn("Boss fights failed: " .. tostring(fights))
			elseif #fights > 0 or next(fighters) ~= nil then
				for _, player in Players:GetPlayers() do
					local fine, err = pcall(check, player, fights)
					if not fine then
						warn("Fight check failed: " .. tostring(err))
					end
				end
			end
		end
	end)
end

return Fights
