--!strict
-- ChangelogConfig.luau: In-game update log (simple and spoiler-free).

local ChangelogConfig = {}

ChangelogConfig.CurrentVersion = "v0.002"

ChangelogConfig.Releases = {
	{
		version = "v0.002",
		date = "22-12-2026",
		notes = {
			"Assigned Tanky its own dedicated Rojo sync port and place lock.",
		},
	},
	{
		version = "v0.001",
		date = "22-12-2026",
		notes = {
			"Fixed cannon muzzle alignment so shots properly hit arena walls and tanks.",
			"Spawn camera now faces the center of the arena on both teams.",
			"Moved the Loadout button below the top bar and smoothed Rubber hull wall bounces.",
		},
	},
}

return ChangelogConfig
