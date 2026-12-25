-- How a node looks while it is mined out: not at all. What was there is remembered and comes back with it. What changes
-- on a node meanwhile (its shape may be made late: MineralShapes) goes through NodeLooks.change.
local NodeLooks = {}

local remembered = {} -- [node] = { [instance] = { [property] = value } } while it is hidden
local known = {} -- [node] = true: its end is waited for

local OFF = {
	{ class = "BasePart", values = { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false } },
	{ class = "Light", values = { Enabled = false } },
	{ class = "ParticleEmitter", values = { Enabled = false } },
	{ class = "Decal", values = { Transparency = 1 } }, -- a Texture is one too
}

local function switchOff(saved, inst)
	for _, kind in OFF do
		if inst:IsA(kind.class) then
			saved[inst] = {}
			for name, value in kind.values do
				saved[inst][name] = inst[name]
				inst[name] = value
			end
			return
		end
	end
end

function NodeLooks.isHidden(node): boolean
	return remembered[node] ~= nil
end

function NodeLooks.hide(node)
	if remembered[node] then
		return
	end
	if not known[node] then
		known[node] = true
		node.Destroying:Connect(function()
			remembered[node], known[node] = nil, nil
		end)
	end
	local saved = {}
	remembered[node] = saved
	switchOff(saved, node)
	for _, d in node:GetDescendants() do
		switchOff(saved, d)
	end
end

function NodeLooks.show(node)
	local saved = remembered[node]
	remembered[node] = nil
	for inst, values in saved or {} do
		if inst == node or inst.Parent then
			for name, value in values do
				inst[name] = value
			end
		end
	end
end

-- Lets `alter` change what the node looks like when it is there. One that is mined out stays hidden: nobody sees it come
-- and go, since it all happens in one frame.
function NodeLooks.change(node, alter: () -> ())
	local hidden = remembered[node] ~= nil
	NodeLooks.show(node)
	alter()
	if hidden then
		NodeLooks.hide(node)
	end
end

return NodeLooks
