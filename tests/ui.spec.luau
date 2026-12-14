return function(Config, Ui, Short)
	return {
		{ "numbers are short, without a useless .0", function()
			for number, text in { [0] = "0", [999] = "999", [1234] = "1.2K", [50000] = "50K", [250000] = "250K", [999999] = "999K", [1350000] = "1.3M", [3e9] = "3B", [360.75] = "360" } do
				assert(Short(number) == text, text .. " is " .. Short(number))
			end
		end },
		{ "every event has an icon", function()
			for id in Config.Traits do
				assert(Ui.Icons[id], id .. " has no icon")
				assert(string.find(Ui.image(id), tostring(Ui.Icons[id]), 1, true))
			end
		end },
		{ "a card fills while the player saves, and never too far", function()
			assert(Ui.saved(0, 100) == 0 and Ui.saved(25, 100) == 0.25 and Ui.saved(100, 100) == 1 and Ui.saved(1e9, 100) == 1)
			assert(Ui.saved(-5, 100) == 0 and Ui.saved(nil, 100) == 0 and Ui.saved(50, 0) == 1)
			assert(Ui.saved(50, nil) == 0, "nothing left to buy")
		end },
		{ "filling works at every point, also almost empty and almost full", function()
			local card = Instance.new("Frame")
			for i = 0, 200 do
				Ui.fill(card, i / 200)
			end
			assert(#card:GetChildren() == 1, "more than one fill")
			assert(card.Fill.Color.Keypoints[1].Value == Ui.Full, "full is green")
		end },
		{ "cards are smaller on a phone, but never tiny", function()
			local phone, low = Ui.scale(390)
			local computer, lowToo = Ui.scale(1080)
			assert(phone >= 0.74 and phone < computer and computer <= 1.1)
			assert(low == true and lowToo == false)
		end },
	}
end
