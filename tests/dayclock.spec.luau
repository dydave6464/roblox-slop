return function(Config, DayClock, EventClock)
	local HOUR = 3600 * 490000 -- the start of some hour, and of an event
	local HOME = 540
	local function near(a, b)
		return math.abs(a - b) < 0.01
	end
	return {
		{ "9 minutes of day, then 1 minute of night", function()
			local nights = 0
			for now = HOUR, HOUR + 599 do
				nights += if DayClock.at(Config, now).night then 1 else 0
			end
			assert(nights == 60, nights)
		end },
		{ "day and night change at the exact second", function()
			assert(DayClock.at(Config, HOUR + 419.9).night == false)
			assert(DayClock.at(Config, HOUR + 420).night == true)
			assert(DayClock.at(Config, HOUR + 479.9).night == true)
			assert(DayClock.at(Config, HOUR + 480).night == false)
		end },
		{ "it says when the day or night started and ends", function()
			local day, night = DayClock.at(Config, HOUR), DayClock.at(Config, HOUR + 430)
			assert(day.starts == HOUR - 120 and day.ends == HOUR + 420)
			assert(night.starts == HOUR + 420 and night.ends == HOUR + 480)
		end },
		{ "a round is as long as the time between two events", function()
			assert(Config.Day.DaySeconds + Config.Day.NightSeconds == Config.Events.Every)
		end },
		{ "an event is always in the day, with its countdown", function()
			for now = HOUR, HOUR + 6000 do
				local event, after = EventClock.at(Config, now)
				if event or after.starts - now <= Config.Events.WarnSeconds then
					assert(not DayClock.at(Config, now).night, "an event at night, second " .. now - HOUR)
				end
			end
		end },
		{ "an admin can choose how much is left of the day or the night", function()
			for _, now in { HOUR, HOUR + 100.5, HOUR + 333, HOUR + 590 } do
				for _, night in { true, false } do
					for _, left in { 10, 35, 59 } do
						local there = now + DayClock.shift(Config, now, night, left)
						local phase = DayClock.at(Config, there)
						assert(phase.night == night and near(phase.ends - there, left), tostring(night) .. " " .. left)
					end
				end
			end
		end },
		{ "the light changes calmly, and never jumps at the border", function()
			local last = select(2, DayClock.sky(Config, HOUR, 13.6))
			for tenth = 1, 6000 do
				local hour, dark = DayClock.sky(Config, HOUR + tenth / 10, 13.6)
				assert(hour >= 0 and hour < 24 and dark >= 0 and dark <= 1)
				assert(math.abs(dark - last) < 0.1, "a jump at " .. tenth / 10)
				last = dark
			end
		end },
		{ "it is fully dark at night and the normal hour by day", function()
			local hour, dark = DayClock.sky(Config, HOUR + 450, 13.6)
			assert(near(hour, 0) and dark == 1)
			hour, dark = DayClock.sky(Config, HOUR, 13.6)
			assert(near(hour, 13.6) and dark == 0)
		end },
		{ "the wall is up all night, and gone by day", function()
			assert(DayClock.wall(Config, HOUR) == 0)
			assert(DayClock.wall(Config, HOUR + 420) == 0, "it starts under the ground")
			assert(DayClock.wall(Config, HOUR + 422) == 1 and DayClock.wall(Config, HOUR + 479.9) == 1)
			local sinking = DayClock.wall(Config, HOUR + 481)
			assert(sinking > 0 and sinking < 1, "it sinks in the morning")
			assert(DayClock.wall(Config, HOUR + 490) == 0)
		end },
		{ "at night nobody stays on the road", function()
			assert(DayClock.leaves(Vector3.new(0, 4, HOME - 1), HOME, false))
			assert(DayClock.leaves(Vector3.new(-60, 4, -800), HOME, false))
			assert(DayClock.leaves(Vector3.new(0, 4, HOME + 0.5), HOME, false), "where the wall comes up")
			assert(not DayClock.leaves(Vector3.new(-34, 4, HOME + 1.5), HOME, false), "leaning against the wall from home")
			assert(not DayClock.leaves(Vector3.new(0, 4, HOME + 30), HOME, false), "by the spawn")
			assert(not DayClock.leaves(Vector3.new(180, 4, 500), HOME, false), "looking at the robot display")
		end },
		{ "in the last second of the night nobody waits beside the road for a head start", function()
			assert(not DayClock.last(Config, HOUR + 470) and DayClock.last(Config, HOUR + 479.5), "only the last second")
			assert(not DayClock.last(Config, HOUR + 419.5), "not at the end of the day")
			assert(DayClock.leaves(Vector3.new(75, 4, 455), HOME, true))
		end },
		{ "an egg that isn't home yet is lost, also beside the road", function()
			assert(DayClock.leaves(Vector3.new(180, 4, 500), HOME, true))
			assert(not DayClock.leaves(Vector3.new(0, 4, HOME + 30), HOME, true), "home is home")
		end },
	}
end
