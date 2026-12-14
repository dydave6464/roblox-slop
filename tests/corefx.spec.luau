return function(Config, _Session, _Guard, _Store, _Idle, CoreEffects)
	local ORDER = { "scrap", "wind-up", "battery", "turbo", "laser", "fusion", "starcore", "galaxy", "black-hole", "infinity" }
	local SEEN_FROM_AFAR = { starcore = true, galaxy = true, ["black-hole"] = true, infinity = true }
	return {
		{ "every core rarity has its own effect", function()
			for rarity in Config.Income do
				assert(CoreEffects.Looks[rarity], rarity .. " has no effect")
			end
		end },
		{ "only the rarities from laser up may shine", function()
			for i, rarity in ORDER do
				assert(CoreEffects.shines(rarity) == (i >= 5), rarity .. " has the wrong shine")
			end
			assert(CoreEffects.shines("nonsense") == false, "an unknown rarity shines")
		end },
		{ "rarer cores light up a bigger area", function()
			for i = 2, #ORDER do
				local a, b = CoreEffects.Looks[ORDER[i - 1]], CoreEffects.Looks[ORDER[i]]
				assert(b.range > a.range, ORDER[i] .. " is not bigger than " .. ORDER[i - 1])
			end
		end },
		{ "cores float over their spot and never sink", function()
			for _, rarity in ORDER do
				for i = 0, 2000 do
					local p = CoreEffects.motion(rarity, i / 100).Position
					assert(p.Y >= 0 and p.Y <= 1 and p.X == 0 and p.Z == 0, rarity .. " moved to " .. tostring(p))
				end
			end
		end },
		{ "every core turns", function()
			for _, rarity in ORDER do
				local a, b = CoreEffects.motion(rarity, 0).LookVector, CoreEffects.motion(rarity, 1.3).LookVector
				assert(a:Dot(b) < 0.999, rarity .. " does not turn")
			end
		end },
		{ "the wind-up core rests between ticks", function()
			local resting, turning = 0, 0
			for i = 1, 600 do
				local a, b = CoreEffects.motion("wind-up", (i - 1) / 60).LookVector, CoreEffects.motion("wind-up", i / 60).LookVector
				if (a - b).Magnitude < 1e-4 then
					resting += 1
				else
					turning += 1
				end
			end
			assert(resting > turning and turning > 0, resting .. " frames still, " .. turning .. " turning")
		end },
		{ "the light changes but never goes out", function()
			for _, rarity in ORDER do
				local low, high = math.huge, -math.huge
				for i = 0, 2000 do
					local v = CoreEffects.glow(rarity, i / 100)
					low, high = math.min(low, v), math.max(high, v)
				end
				assert(low >= 0.4 and high <= 1, rarity .. " goes from " .. low .. " to " .. high)
				assert(high - low > 0.1, rarity .. " does not change")
			end
		end },
		-- More than 3 flashes a second can cause seizures
		{ "no light flashes more than 3 times a second", function()
			for _, rarity in ORDER do
				for second = 0, 20 do
					local peaks = 0
					for i = 1, 99 do
						local t = second + i / 100
						local v = CoreEffects.glow(rarity, t)
						if v > CoreEffects.glow(rarity, t - 0.01) and v >= CoreEffects.glow(rarity, t + 0.01) then
							peaks += 1
						end
					end
					assert(peaks <= 3, rarity .. " flashed " .. peaks .. " times")
				end
			end
		end },
		{ "a carried core has fewer particles and no beam", function()
			for _, rarity in ORDER do
				local road, held = CoreEffects.view(rarity, 10, false), CoreEffects.view(rarity, 10, true)
				assert(held.particles > 0 and held.particles < road.particles, rarity .. " particles")
				assert(held.beam == 0, rarity .. " has a beam while carried")
			end
		end },
		{ "far away only a starcore or rarer still shows, by its beam", function()
			for _, rarity in ORDER do
				local far = CoreEffects.view(rarity, 600, false)
				assert(far.particles == 0 and not far.light, rarity .. " is not simplified")
				assert((far.beam > 0) == (SEEN_FROM_AFAR[rarity] == true), rarity .. " beam " .. far.beam)
			end
		end },
		{ "the infinity core goes through every colour, slowly", function()
			local seen = {}
			for i = 0, 1200 do
				local a, b = CoreEffects.color("infinity", i / 60), CoreEffects.color("infinity", (i + 1) / 60)
				assert(math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.05, "the colour jumped")
				local hue = a:ToHSV()
				seen[math.floor(hue * 6) % 6] = true
			end
			for part = 0, 5 do
				assert(seen[part], "a colour is missing")
			end
		end },
		{ "the other cores keep their own colour", function()
			for _, rarity in ORDER do
				assert(rarity == "infinity" or CoreEffects.color(rarity, 3) == nil, rarity)
			end
		end },
		{ "an unknown rarity gets no effect instead of an error", function()
			assert(CoreEffects.Looks["something new"] == nil)
			assert(CoreEffects.motion("something new", 2) == CFrame.identity)
		end },
	}
end
