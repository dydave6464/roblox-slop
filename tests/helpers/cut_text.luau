-- The texts under `root` that do not fit their box, measured as the game measures them: { "name: text, 118 in 89" }.
-- A size of text that is large enough to read says nothing about this: UiKit.text stops there and cuts the rest.
return function(w, root)
	local screen = w.load("UiScreen")
	local out = {}
	local function look(parent)
		for _, gui in parent:GetChildren() do
			if gui.ClassName == "TextLabel" and gui.Text ~= "" and gui.Visible then
				local room, font = screen.sizeOf(gui), if string.find(gui.FontFace.Family, "LuckiestGuy", 1, true) then "display" else "body"
				local size = screen.textBounds(gui.Text, font, gui.TextSize, if gui.TextWrapped then room.X else nil)
				local wide = size.X
				-- letters without the room under the line: a line may fill its box
				local high = if gui.TextWrapped then size.Y else gui.TextSize
				if gui.TextWrapped then
					for word in string.gmatch(gui.Text, "%S+") do -- a word is not broken
						wide = math.max(wide, screen.textBounds(word, font, gui.TextSize).X)
					end
				end
				if wide > room.X + 0.5 or high > room.Y + 0.5 then
					table.insert(out, string.format("%s: %s, %dx%d in %dx%d", gui.Name, gui.Text, wide, high, room.X, room.Y))
				end
			end
			if not gui:IsA("GuiObject") or gui.Visible then
				look(gui)
			end
		end
	end
	look(root)
	return out
end
