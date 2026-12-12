return function(_Config, _Session, _Chase, _Store, Idle)
	local STYLES = { "bounce", "sway", "hover" }
	local function each(check)
		for _, style in STYLES do
			for i = 0, 2000 do
				check(style, Idle.offset(style, i / 100), i / 100)
			end
		end
	end
	return {
		{ "robots never sink into the dock", function()
			each(function(style, cf) assert(cf.Y >= 0, style .. " went down to " .. cf.Y) end)
		end },
		{ "robots stay on their spot", function()
			each(function(style, cf)
				assert(cf.Y <= 1.5 and math.abs(cf.X) < 0.01 and math.abs(cf.Z) < 0.01, style .. " moved to " .. tostring(cf.Position))
			end)
		end },
		{ "every style really moves", function()
			for _, style in STYLES do
				local a, b = Idle.offset(style, 0.3), Idle.offset(style, 1.1)
				assert(a ~= b, style .. " stands still")
			end
		end },
		{ "movement is smooth, without jumps", function()
			for _, style in STYLES do
				for i = 1, 1200 do
					local a, b = Idle.offset(style, (i - 1) / 60), Idle.offset(style, i / 60)
					assert((a.Position - b.Position).Magnitude < 0.2 and a.UpVector:Dot(b.UpVector) > 0.999 and a.LookVector:Dot(b.LookVector) > 0.999, style .. " jumped")
				end
			end
		end },
		{ "flying robots hover and unknown ones bounce", function()
			assert(Idle.styleOf("jellywatt") == "hover")
			assert(Idle.styleOf("something new") == "bounce")
		end },
	}
end
