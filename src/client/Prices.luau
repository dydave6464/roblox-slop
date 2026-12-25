-- Robux prices, asked from Roblox while the game runs: the game itself never names one.
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Monetization = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Monetization"))

local Prices = {}

local AGAIN = 30 -- seconds after no answer, and only when somebody asks for the price

type Entry = { state: string, robux: number?, at: number }
local entries: { [string]: Entry } = {}
local listeners: { () -> () } = {}

local function fetch(entry: Entry, id: number, kind: string)
	entry.state = "asking"
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(id, if kind == "pass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
		end)
		local robux = if ok and type(info) == "table" then info.PriceInRobux else nil
		if kind == "pass" and ok and type(info) == "table" and info.IsForSale == false then
			robux = nil -- only passes: for developer products IsForSale says nothing
		end
		entry.at = os.clock()
		if type(robux) == "number" and robux > 0 then
			entry.state, entry.robux = "price", robux
		else
			entry.state, entry.robux = "none", nil
		end
		for _, f in table.clone(listeners) do
			task.spawn(f)
		end
	end)
end

-- kind: "pass" or "pack"; key: its name in Monetization.
-- "soon": not for sale yet (id 0). "asking". "price", with the number. "none": no answer, or off sale now.
function Prices.get(kind: string, key: string): (string, number?)
	local list = (if kind == "pass" then Monetization.passes else Monetization.packs) :: any
	local product = list[key]
	if not product or product.id == 0 then
		return "soon", nil
	end
	local name = kind .. ":" .. key
	local entry = entries[name]
	if not entry then
		entry = { state = "none", at = -math.huge }
		entries[name] = entry
	end
	if entry.state == "none" and os.clock() - entry.at >= AGAIN then
		fetch(entry, product.id, kind)
	end
	return entry.state, entry.robux
end

-- f runs after every answer. Answers a function that ends it.
function Prices.onChange(f: () -> ()): () -> ()
	table.insert(listeners, f)
	return function()
		local at = table.find(listeners, f)
		if at then
			table.remove(listeners, at)
		end
	end
end

return Prices
