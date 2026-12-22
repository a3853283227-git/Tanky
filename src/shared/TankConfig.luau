--!strict
-- TankConfig.luau: Gedeelde definities voor rompen, turrets, vormen, stats en arena.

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
TankConfig.ARENA_RESET_SECONDS = 300 -- 5 minuten map-reset in TvT
TankConfig.ARENA_SIZE = 180
TankConfig.BLOCK_SIZE = 6
TankConfig.UNLOCK_ALL_FOR_PLAYTEST = true -- Zet op false zodra je echte level-locks wilt forceren

TankConfig.STAT_ORDER = {
	{ id = "Armor", label = "Armor (HP & Massa)" },
	{ id = "Mobility", label = "Mobiliteit (Snelheid)" },
	{ id = "BulletSize", label = "Kogelgrootte" },
	{ id = "Force", label = "Kracht (Recoil & Push)" },
	{ id = "FireRate", label = "Vuurtempo" },
	{ id = "Damage", label = "Schade" },
}

TankConfig.SHAPES = {
	{ id = "Dome", label = "Koepel" },
	{ id = "Cylinder", label = "Cilinder" },
	{ id = "Box", label = "Blok" },
}

TankConfig.HULLS = {
	Treads = {
		id = "Treads",
		label = "Rups (Basis)",
		desc = "Allround grip en stabiele besturing.",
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
		desc = "Klauw-rupsen aan de voorkant: rijdt recht tegen muren op!",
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
		label = "Zweef-romp",
		desc = "Strafet soepel opzij en kan langs de zijkant van muren zweven.",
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
		label = "Spring-romp",
		desc = "Druk op Spatie om over kogels en lage dekking te springen.",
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
		label = "Rubber-romp",
		desc = "Stuitert snoeihard van muren en andere tanks af.",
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
	Basic = {
		id = "Basic",
		label = "Basis Kanon",
		tier = 1,
		unlockLevel = 1,
		desc = "Strak arcade-kanon met gebalanceerde kogel.",
		cooldown = 0.62,
		damageMult = 1.0,
		wallDamageMult = 1.0,
		speed = 135,
		sizeMult = 1.0,
		recoilMult = 1.0,
		gravity = 8,
		bounces = 0,
		pierceWalls = 0,
		splashRadius = 0,
		barrels = 1,
		buildsCover = false,
	},
	Twin = {
		id = "Twin",
		label = "Twin Kanon",
		tier = 1,
		unlockLevel = 1,
		desc = "Dubbele loop met hoge druk op korte afstand.",
		cooldown = 0.48,
		damageMult = 0.62,
		wallDamageMult = 0.7,
		speed = 130,
		sizeMult = 0.78,
		recoilMult = 0.75,
		gravity = 8,
		bounces = 0,
		pierceWalls = 0,
		splashRadius = 0,
		barrels = 2,
		buildsCover = false,
	},
	Ricochet = {
		id = "Ricochet",
		label = "Stuiterkanon",
		tier = 2,
		unlockLevel = 2,
		desc = "Kaatst tot 3x via muren — sterk zolang de map nog heel is!",
		cooldown = 0.72,
		damageMult = 0.95,
		wallDamageMult = 0.45,
		speed = 145,
		sizeMult = 0.92,
		recoilMult = 0.9,
		gravity = 2,
		bounces = 3,
		pierceWalls = 0,
		splashRadius = 0,
		barrels = 1,
		buildsCover = false,
	},
	Drill = {
		id = "Drill",
		label = "Boorkanon",
		tier = 2,
		unlockLevel = 3,
		desc = "Vreet dwars door 1 muur heen en sloopt dikke dekking.",
		cooldown = 0.95,
		damageMult = 1.15,
		wallDamageMult = 2.1,
		speed = 95,
		sizeMult = 1.15,
		recoilMult = 1.25,
		gravity = 4,
		bounces = 0,
		pierceWalls = 1,
		splashRadius = 0,
		barrels = 1,
		buildsCover = false,
	},
	Mortar = {
		id = "Mortar",
		label = "Mortier",
		tier = 3,
		unlockLevel = 4,
		desc = "Lobt zware granaten over muren met explosieve sloop-AoE.",
		cooldown = 1.25,
		damageMult = 1.35,
		wallDamageMult = 2.4,
		speed = 105,
		sizeMult = 1.35,
		recoilMult = 1.45,
		gravity = 85,
		bounces = 0,
		pierceWalls = 0,
		splashRadius = 15,
		barrels = 1,
		buildsCover = false,
	},
	Builder = {
		id = "Builder",
		label = "Blok-schieter",
		tier = 3,
		unlockLevel = 5,
		desc = "Plaatst bij inslag een tijdelijk dekking-blok op de map!",
		cooldown = 1.05,
		damageMult = 0.75,
		wallDamageMult = 0.5,
		speed = 100,
		sizeMult = 1.25,
		recoilMult = 0.85,
		gravity = 24,
		bounces = 0,
		pierceWalls = 0,
		splashRadius = 0,
		barrels = 1,
		buildsCover = true,
	},
}

TankConfig.TURRET_ORDER = { "Basic", "Twin", "Ricochet", "Drill", "Mortar", "Builder" }

TankConfig.TEAM_COLORS = {
	Blue = {
		primary = Color3.fromRGB(56, 152, 245),
		secondary = Color3.fromRGB(36, 96, 178),
		accent = Color3.fromRGB(248, 206, 62),
		shot = Color3.fromRGB(100, 220, 255),
	},
	Red = {
		primary = Color3.fromRGB(236, 74, 86),
		secondary = Color3.fromRGB(158, 42, 54),
		accent = Color3.fromRGB(255, 192, 66),
		shot = Color3.fromRGB(255, 120, 96),
	},
}

function TankConfig.GetDefaultLoadout(): Loadout
	return {
		shape = "Dome",
		hull = "Wallclimber",
		turret = "Basic",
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

	-- Shape
	for _, s in ipairs(TankConfig.SHAPES) do
		if s.id == raw.shape then
			result.shape = s.id
			break
		end
	end

	-- Hull
	if typeof(raw.hull) == "string" and TankConfig.HULLS[raw.hull] then
		local hullDef = TankConfig.HULLS[raw.hull]
		if TankConfig.UNLOCK_ALL_FOR_PLAYTEST or playerLevel >= hullDef.unlockLevel then
			result.hull = raw.hull
		end
	end

	-- Turret
	if typeof(raw.turret) == "string" and TankConfig.TURRETS[raw.turret] then
		local turretDef = TankConfig.TURRETS[raw.turret]
		if TankConfig.UNLOCK_ALL_FOR_PLAYTEST or playerLevel >= turretDef.unlockLevel then
			result.turret = raw.turret
		end
	end

	-- Stats (strict budget check)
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
	local turret = TankConfig.TURRETS[loadout.turret] or TankConfig.TURRETS.Basic
	local st = loadout.stats

	local maxHP = 100 + hull.hpBonus + st.Armor * 24
	local moveSpeed = (34 + st.Mobility * 5.2 - st.Armor * 1.1) * hull.speedMult
	local turnRate = hull.turnRate + st.Mobility * 0.22
	local bulletRadius = (0.75 + st.BulletSize * 0.24) * turret.sizeMult
	local knockback = (28 + st.Force * 14) * turret.recoilMult
	local recoilImpulse = (12 + st.Force * 10) * turret.recoilMult
	local cooldown = math.max(0.18, turret.cooldown * (1 - st.FireRate * 0.085))
	local damage = (22 + st.Damage * 7) * turret.damageMult
	local wallDamage = (28 + st.Damage * 8 + st.Force * 5) * turret.wallDamageMult
	local massScale = 0.85 + st.Armor * 0.12

	return {
		hull = hull,
		turret = turret,
		maxHP = maxHP,
		moveSpeed = math.max(18, moveSpeed),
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
