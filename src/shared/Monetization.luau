-- Developer products and game passes. Ids stay 0 in the repository; the real
-- ids are filled in when the products are created on the platform.
return {
	packs = {
		small = { id = 0, name = "Small Coin Pack", minutes = 120, min = 1e4 },
		medium = { id = 0, name = "Medium Coin Pack", minutes = 720, min = 1e5 },
		large = { id = 0, name = "Large Coin Pack", minutes = 4320, min = 1e6 },
	},
	passes = {
		coins2x = { id = 0, name = "2x Coins" },
		backpack = { id = 0, name = "+100 Backpack" },
		meditation2x = { id = 0, name = "2x Meditation" },
		storage = { id = 0, name = "+60 Wing Storage" },
		cubes = { id = 0, name = "Second Row of Cubes" },
		nebula = { id = 0, name = "Nebula Wings" },
	},
}
