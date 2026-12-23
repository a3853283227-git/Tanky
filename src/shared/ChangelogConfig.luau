--!strict
-- ChangelogConfig.luau: In-game update log (simple and spoiler-free).

local ChangelogConfig = {}

ChangelogConfig.CurrentVersion = "v0.020"

ChangelogConfig.Releases = {
	{
		version = "v0.020",
		date = "23-12-2026",
		notes = {
			"Renamed project to Trade-off!",
			"Replaced preset guns with a modular Gun Builder (Fire Mode + Barrel + Aim Style) using one unified Points budget where items cost Points, cost 0 Points, or GRANT extra Points for accepting handicaps.",
			"Every stat row is now an explicit Increase X / Decrease Y trade-off (Power, Rapid Fire, Plating, Agility, Impact, Caliber).",
			"Added Blink Aim Style (+6 pts): crosshair jumps to a brand-new screen spot after every shot with a quick tracking trail.",
		},
	},
	{
		version = "v0.019",
		date = "23-12-2026",
		notes = {
			"Switched fully to a First-Person Only shooter and removed tanks from gameplay and loadout.",
			"You can now see your own torso and legs when looking down in first-person, with strafe/slide/wallrun camera tilt and FOV boosts.",
			"Added 4 skill-based Aim Styles in [B] Loadout: Center, Right-Offset (+25% DMG), Sweep (+40% DMG), and Focus (+35% DMG when steady).",
			"Added Wallrun + Wall-Jump along vertical arena walls and Air-Slam Melee ([F]) to teleport straight down from mid-air for shockwave AoE damage.",
		},
	},
	{
		version = "v0.018",
		date = "22-12-2026",
		notes = {
			"Fixed first-person camera shaking and physics wobble by anchoring the camera to the stable chassis root and replacing the rolling ball collider with a zero-friction cylinder + ramp lookahead.",
			"Re-aligned both real Roblox R6 viewmodel arms directly from shoulders to pistol grip and handguard.",
		},
	},
	{
		version = "v0.017",
		date = "22-12-2026",
		notes = {
			"First-person viewmodel now uses your real Roblox R6 arms with your own Shirt and skin color.",
			"Switched bullet tracers to lightweight Beams fired directly from your client barrel for zero desync.",
			"Removed the tank hitbox from Character Mode and switched to a smooth spherical ramp collider so walking up wedges feels effortless.",
			"Added a fast ground Slide (C / LeftCtrl / LeftShift) with crouch dip, downhill boost, and slide-jump cancel.",
		},
	},
	{
		version = "v0.016",
		date = "22-12-2026",
		notes = {
			"Added a first-person gun viewmodel with R6-style arms and smooth recoil, sway, walk bob, landing dip, pump/bolt action, and right-click ADS.",
			"Characters now stay strictly upright on ramps and play standard Roblox R15 running, jumping, and idle animations.",
			"Shots now travel straight along your exact crosshair center line so nothing blocks clear shots except real cover.",
		},
	},
	{
		version = "v0.015",
		date = "22-12-2026",
		notes = {
			"Switched default gameplay to Character Mode with procedural running, jumping, and rifle-holding animations.",
			"Overhauled visuals to a grounded tactical style: concrete, brick, slate, diamond-plate ramps, atmospheric lighting, dust/spark FX, and a sleek dark HUD.",
			"Replaced arcade cannons with 6 real 3D firearms: Assault Rifle, SMG, Tactical Shotgun, Piercing DMR, Grenade Launcher, and the all-piercing one-shot Giga Sniper (which blasts you off the map!).",
		},
	},
	{
		version = "v0.014",
		date = "22-12-2026",
		notes = {
			"Enabled full free jumping with Space across all movement styles in Character Mode (plus wall-kicks and a double-jump for Spring style).",
		},
	},
	{
		version = "v0.013",
		date = "22-12-2026",
		notes = {
			"Added a live Tank / Character Mode toggle in the Admin panel so you can compare playing as your Roblox character with handheld blasters in the exact same arena.",
		},
	},
	{
		version = "v0.012",
		date = "22-12-2026",
		notes = {
			"Added a solid gap-free tank hitbox and BulletSize-scaled Spherecast hit detection so shots reliably connect with enemy tanks and bots instead of slipping past to the ground behind them.",
		},
	},
	{
		version = "v0.011",
		date = "22-12-2026",
		notes = {
			"Your own tank model now fades completely transparent in first-person view for an unobstructed sightline.",
			"Fixed close-range shots so your own barrel can never block or invert your aim and bullets.",
		},
	},
	{
		version = "v0.010",
		date = "22-12-2026",
		notes = {
			"Doubled the arena size (360x360) with a central +12 plateau, east/west +8 flank terraces, and wide ramps.",
			"Added smooth ramp-slope physics for all tanks and bots plus extended weapon range across the larger arena.",
		},
	},
	{
		version = "v0.009",
		date = "22-12-2026",
		notes = {
			"Added a third-person MouseLock toggle in the Admin panel (free cursor + RMB camera orbit in third-person, automatic mouse lock in first-person).",
		},
	},
	{
		version = "v0.008",
		date = "22-12-2026",
		notes = {
			"Removed the Apply button — all loadout and statpoint changes now apply instantaneously.",
		},
	},
	{
		version = "v0.007",
		date = "22-12-2026",
		notes = {
			"Direct cannons now hit instantaneously with crisp neon tracers.",
			"Upgraded tank collision to a fixed smooth cylinder and moved turret/hull rendering fully to the client.",
			"Balanced bot aim with human reaction lag and spread, lowered base movement speed by 50%, and added a global speed control in Admin.",
			"Added a slim vertical reload bar right beside the crosshair.",
		},
	},
	{
		version = "v0.006",
		date = "22-12-2026",
		notes = {
			"Made shots much faster with crisp arcade tracers so hits land almost immediately.",
			"Upgraded walls to carve out bite-sized voxel chunks on every hit instead of disappearing whole after 2 shots.",
		},
	},
	{
		version = "v0.005",
		date = "22-12-2026",
		notes = {
			"Added full scroll zoom all the way into commander first-person view inside the hatch.",
		},
	},
	{
		version = "v0.004",
		date = "22-12-2026",
		notes = {
			"Fixed camera mouse sensitivity to match native Roblox settings 1:1.",
			"Moved the Admin panel shortcut to the J key.",
		},
	},
	{
		version = "v0.003",
		date = "22-12-2026",
		notes = {
			"Switched all tanks to snappy direct camera-relative WASD movement.",
			"Raised camera crosshair above your character and tuned mouse sensitivity to match Roblox settings.",
			"Removed self-recoil from the Basic Cannon while keeping enemy knockback.",
			"Cleaned up the HUD in English (hidden own overhead bar, compact HP bar, clean timer) and added bot simulation controls.",
		},
	},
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
