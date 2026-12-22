--!strict
-- TankConfig.luau: Shared definitions for movement gear, grounded 3D firearms (incl. Giga Sniper), stats, and arena.

export type StatMap = {
	Armor: number,
	Mobility: number,
	BulletSize: number,
	Force: number,
	FireRate: number,
	Damage: number,
}

export type Loadout = {
	shape: string,
	hull: string,
	turret: string,
	stats: StatMap,
}

local TankConfig = {}

TankConfig.STAT_BUDGET = 15
TankConfig.STAT_MIN = 0
TankConfig.STAT_MAX = 5
TankConfig.ARENA_RESET_SECONDS = 300 -- 5-minute map reset in TvT
TankConfig.ARENA_SIZE = 360
TankConfig.BLOCK_SIZE = 6
TankConfig.UNLOCK_ALL_FOR_PLAYTEST = true

TankConfig.STAT_ORDER = {
	{ id = "Armor", label = "Armor (HP & Weight)" },
	{ id = "Mobility", label = "Mobility (Speed)" },
	{ id = "BulletSize", label = "Caliber (Impact)" },
	{ id = "Force", label = "Force (Knockback)" },
	{ id = "FireRate", label = "Fire Rate" },
	{ id = "Damage", label = "Damage" },
}

TankConfig.SHAPES = {
	{ id = "Dome", label = "Dome" },
	{ id = "Cylinder", label = "Cylinder" },
	{ id = "Box", label = "Box" },
}

TankConfig.HULLS = {
	Treads = {
		id = "Treads",
		label = "Standard",
		desc = "Balanced traction and extra armor.",
		unlockLevel = 1,
		speedMult = 1.0,
		turnRate = 2.6,
		hpBonus = 15,
		canStrafe = false,
		canWallClimb = false,
		canWallHover = false,
		jumpPower = 0,
		bounceFactor = 0.0,
	},
	Wallclimber = {
		id = "Wallclimber",
		label = "Wallclimber",
		desc = "Grip gear that scales vertical walls.",
		unlockLevel = 1,
		speedMult = 0.96,
		turnRate = 2.7,
		hpBonus = 10,
		canStrafe = false,
		canWallClimb = true,
		canWallHover = false,
		jumpPower = 0,
		bounceFactor = 0.0,
	},
	Hover = {
		id = "Hover",
		label = "Hover Pack",
		desc = "Agile directional glide and wall hovering.",
		unlockLevel = 2,
		speedMult = 1.12,
		turnRate = 3.2,
		hpBonus = -10,
		canStrafe = true,
		canWallClimb = false,
		canWallHover = true,
		jumpPower = 0,
		bounceFactor = 0.0,
	},
	Spring = {
		id = "Spring",
		label = "Jump Rig",
		desc = "Boosted jump height and mid-air double-jump.",
		unlockLevel = 3,
		speedMult = 1.02,
		turnRate = 2.8,
		hpBonus = 0,
		canStrafe = false,
		canWallClimb = false,
		canWallHover = false,
		jumpPower = 58,
		bounceFactor = 0.0,
	},
	Rubber = {
		id = "Rubber",
		label = "Ricochet Suit",
		desc = "Rebounds hard off concrete walls.",
		unlockLevel = 4,
		speedMult = 1.08,
		turnRate = 3.0,
		hpBonus = 5,
		canStrafe = false,
		canWallClimb = false,
		canWallHover = false,
		jumpPower = 0,
		bounceFactor = 1.35,
	},
}

TankConfig.HULL_ORDER = { "Treads", "Wallclimber", "Hover", "Spring", "Rubber" }

TankConfig.TURRETS = {
	AssaultRifle = {
		id = "AssaultRifle",
		label = "Assault Rifle",
		tier = 1,
		unlockLevel = 1,
		desc = "Reliable automatic rifle with zero self-recoil.",
		cooldown = 0.22,
		damageMult = 0.56,
		wallDamageMult = 0.85,
		speed = 540,
		isHitscan = true,
		pellets = 1,
		spreadDeg = 0.5,
		sizeMult = 0.85,
		knockbackMult = 0.55,
		selfRecoilMult = 0.0,
		gravity = 2,
		bounces = 0,
		pierceWalls = 0,
		pierceAll = false,
		oneShot = false,
		selfLaunchOffMap = false,
		splashRadius = 0,
		barrels = 1,
		buildsCover = false,
	},
	SMG = {
		id = "SMG",
		label = "SMG",
		tier = 1,
		unlockLevel = 1,
		desc = "High fire-rate close-quarters submachine gun.",
		cooldown = 0.12,
		damageMult = 0.34,
		wallDamageMult = 0.65,
		speed = 500,
		isHitscan = true,
		pellets = 1,
		spreadDeg = 2.0,
		sizeMult = 0.72,
		knockbackMult = 0.35,
		selfRecoilMult = 0.12,
		gravity = 2,
		bounces = 0,
		pierceWalls = 0,
		pierceAll = false,
		oneShot = false,
		selfLaunchOffMap = false,
		splashRadius = 0,
		barrels = 1,
		buildsCover = false,
	},
	Shotgun = {
		id = "Shotgun",
		label = "Tactical Shotgun",
		tier = 2,
		unlockLevel = 2,
		desc = "6-pellet spread that shreds enemies and walls up close.",
		cooldown = 0.82,
		damageMult = 0.36,
		wallDamageMult = 0.9,
		speed = 480,
		isHitscan = true,
		pellets = 6,
		spreadDeg = 4.8,
		sizeMult = 0.78,
		knockbackMult = 0.45,
		selfRecoilMult = 0.48,
		gravity = 2,
		bounces = 0,
		pierceWalls = 0,
		pierceAll = false,
		oneShot = false,
		selfLaunchOffMap = false,
		splashRadius = 0,
		barrels = 1,
		buildsCover = false,
	},
	PiercingDMR = {
		id = "PiercingDMR",
		label = "Piercing DMR",
		tier = 2,
		unlockLevel = 3,
		desc = "Precision marksman rifle that pierces through 1 wall.",
		cooldown = 0.68,
		damageMult = 1.45,
		wallDamageMult = 1.45,
		speed = 580,
		isHitscan = true,
		pellets = 1,
		spreadDeg = 0.12,
		sizeMult = 1.0,
		knockbackMult = 1.05,
		selfRecoilMult = 0.42,
		gravity = 0,
		bounces = 0,
		pierceWalls = 1,
		pierceAll = false,
		oneShot = false,
		selfLaunchOffMap = false,
		splashRadius = 0,
		barrels = 1,
		buildsCover = false,
	},
	GrenadeLauncher = {
		id = "GrenadeLauncher",
		label = "Grenade Launcher",
		tier = 3,
		unlockLevel = 4,
		desc = "Fires heavy explosive rounds over cover to blow big craters.",
		cooldown = 1.18,
		damageMult = 1.55,
		wallDamageMult = 2.4,
		speed = 215,
		isHitscan = false,
		pellets = 1,
		spreadDeg = 0.3,
		sizeMult = 1.25,
		knockbackMult = 1.4,
		selfRecoilMult = 0.65,
		gravity = 185,
		bounces = 0,
		pierceWalls = 0,
		pierceAll = false,
		oneShot = false,
		selfLaunchOffMap = false,
		splashRadius = 15,
		barrels = 1,
		buildsCover = false,
	},
	GigaSniper = {
		id = "GigaSniper",
		label = "Giga Sniper",
		tier = 3,
		unlockLevel = 5,
		desc = "Pierces every wall and one-shots anything — launches you off the map.",
		cooldown = 1.8,
		damageMult = 100.0,
		wallDamageMult = 3.2,
		speed = 900,
		isHitscan = true,
		pellets = 1,
		spreadDeg = 0.0,
		sizeMult = 1.35,
		knockbackMult = 3.0,
		selfRecoilMult = 12.0,
		gravity = 0,
		bounces = 0,
		pierceWalls = 99,
		pierceAll = true,
		oneShot = true,
		selfLaunchOffMap = true,
		splashRadius = 0,
		barrels = 1,
		buildsCover = false,
	},
}

TankConfig.TURRET_ORDER = { "AssaultRifle", "SMG", "Shotgun", "PiercingDMR", "GrenadeLauncher", "GigaSniper" }

-- Grounded, muted tactical team palettes
TankConfig.TEAM_COLORS = {
	Blue = {
		primary = Color3.fromRGB(64, 102, 138),
		secondary = Color3.fromRGB(44, 62, 82),
		accent = Color3.fromRGB(168, 154, 112),
		shot = Color3.fromRGB(255, 226, 168),
	},
	Red = {
		primary = Color3.fromRGB(142, 62, 60),
		secondary = Color3.fromRGB(84, 42, 42),
		accent = Color3.fromRGB(184, 148, 102),
		shot = Color3.fromRGB(255, 186, 136),
	},
}

function TankConfig.GetDefaultLoadout(): Loadout
	return {
		shape = "Dome",
		hull = "Treads",
		turret = "AssaultRifle",
		stats = {
			Armor = 3,
			Mobility = 3,
			BulletSize = 2,
			Force = 2,
			FireRate = 2,
			Damage = 3,
		},
	}
end

function TankConfig.SanitizeLoadout(raw: any, playerLevel: number): Loadout
	local result = TankConfig.GetDefaultLoadout()
	if typeof(raw) ~= "table" then
		return result
	end

	for _, s in ipairs(TankConfig.SHAPES) do
		if s.id == raw.shape then
			result.shape = s.id
			break
		end
	end

	if typeof(raw.hull) == "string" and TankConfig.HULLS[raw.hull] then
		local hullDef = TankConfig.HULLS[raw.hull]
		if TankConfig.UNLOCK_ALL_FOR_PLAYTEST or playerLevel >= hullDef.unlockLevel then
			result.hull = raw.hull
		end
	end

	if typeof(raw.turret) == "string" and TankConfig.TURRETS[raw.turret] then
		local turretDef = TankConfig.TURRETS[raw.turret]
		if TankConfig.UNLOCK_ALL_FOR_PLAYTEST or playerLevel >= turretDef.unlockLevel then
			result.turret = raw.turret
		end
	end

	if typeof(raw.stats) == "table" then
		local total = 0
		local cleaned: StatMap = {
			Armor = 0,
			Mobility = 0,
			BulletSize = 0,
			Force = 0,
			FireRate = 0,
			Damage = 0,
		}
		for _, entry in ipairs(TankConfig.STAT_ORDER) do
			local v = math.floor(tonumber(raw.stats[entry.id]) or 0)
			v = math.clamp(v, TankConfig.STAT_MIN, TankConfig.STAT_MAX)
			if total + v > TankConfig.STAT_BUDGET then
				v = math.max(0, TankConfig.STAT_BUDGET - total)
			end
			cleaned[entry.id] = v
			total += v
		end
		result.stats = cleaned
	end

	return result
end

function TankConfig.ComputeDerived(loadout: Loadout)
	local hull = TankConfig.HULLS[loadout.hull] or TankConfig.HULLS.Treads
	local turret = TankConfig.TURRETS[loadout.turret] or TankConfig.TURRETS.AssaultRifle
	local st = loadout.stats

	local maxHP = 100 + hull.hpBonus + st.Armor * 24
	local moveSpeed = (18 + st.Mobility * 2.6 - st.Armor * 0.55) * hull.speedMult
	local turnRate = hull.turnRate + st.Mobility * 0.22
	local bulletRadius = (0.7 + st.BulletSize * 0.22) * turret.sizeMult
	local knockback = (24 + st.Force * 12) * turret.knockbackMult
	local recoilImpulse = if turret.selfRecoilMult > 0 then (10 + st.Force * 8) * turret.selfRecoilMult else 0
	local cooldown = math.max(0.08, turret.cooldown * (1 - st.FireRate * 0.07))
	local damage = if turret.oneShot then 9999 else (22 + st.Damage * 7) * turret.damageMult
	local wallDamage = (28 + st.Damage * 8 + st.Force * 5) * turret.wallDamageMult
	local massScale = 0.85 + st.Armor * 0.12

	return {
		hull = hull,
		turret = turret,
		maxHP = maxHP,
		moveSpeed = math.max(10, moveSpeed),
		turnRate = turnRate,
		bulletRadius = bulletRadius,
		knockback = knockback,
		recoilImpulse = recoilImpulse,
		cooldown = cooldown,
		damage = damage,
		wallDamage = wallDamage,
		massScale = massScale,
	}
end

return TankConfig
