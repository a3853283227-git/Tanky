--!strict
-- TankConfig.luau: Trade-off core configuration — unified Points budget (0 / -cost / +bonus), modular Fire Modes & Barrels, 5 Aim Styles (incl. Blink), and explicit +X/-Y trade-off stats.

export type StatMap = {
	Power: number,
	RapidFire: number,
	Plating: number,
	Agility: number,
	Impact: number,
	Caliber: number,
}

export type Loadout = {
	fireMode: string,
	barrel: string,
	aimStyle: string,
	stats: StatMap,
}

local TankConfig = {}

TankConfig.BASE_POINTS = 12
TankConfig.STAT_MIN = 0
TankConfig.STAT_MAX = 5
TankConfig.ARENA_RESET_SECONDS = 300
TankConfig.ARENA_SIZE = 360
TankConfig.BLOCK_SIZE = 6

-- Every single stat point is an explicit "Increase X, Decrease Y" Trade-off!
TankConfig.STAT_ORDER = {
	{ id = "Power", label = "Power", tradeoff = "+Damage / -Fire Rate" },
	{ id = "RapidFire", label = "Rapid Fire", tradeoff = "+Fire Rate / +Spread" },
	{ id = "Plating", label = "Plating", tradeoff = "+Max HP / -Speed" },
	{ id = "Agility", label = "Agility", tradeoff = "+Speed & Jump / -Max HP" },
	{ id = "Impact", label = "Impact", tradeoff = "+Knockback & Carve / +Recoil" },
	{ id = "Caliber", label = "Caliber", tradeoff = "+Hit Size / -Fire Rate" },
}

-- Fire Modes (cost > 0 spends Points, cost == 0 free, cost < 0 GRANTS Points!)
TankConfig.FIRE_MODES = {
	Auto = {
		id = "Auto",
		label = "Auto",
		cost = 0,
		desc = "Balanced automatic fire with zero base self-recoil.",
		cooldown = 0.21,
		damage = 22,
		pellets = 1,
		spreadDeg = 0.55,
		knockback = 18,
		selfRecoil = 0,
		sizeMult = 0.85,
		recoilZ = 0.22,
		recoilPitch = 0.08,
		adsFov = 54,
	},
	Rapid = {
		id = "Rapid",
		label = "Rapid",
		cost = 0,
		desc = "High fire-rate SMG action with lighter shots and wider spread.",
		cooldown = 0.115,
		damage = 13.5,
		pellets = 1,
		spreadDeg = 2.0,
		knockback = 11,
		selfRecoil = 2.0,
		sizeMult = 0.72,
		recoilZ = 0.16,
		recoilPitch = 0.06,
		adsFov = 58,
	},
	Heavy = {
		id = "Heavy",
		label = "Heavy",
		cost = 0,
		desc = "Slow precision action with heavy per-shot impact.",
		cooldown = 0.62,
		damage = 54,
		pellets = 1,
		spreadDeg = 0.15,
		knockback = 32,
		selfRecoil = 8.0,
		sizeMult = 1.05,
		recoilZ = 0.36,
		recoilPitch = 0.16,
		adsFov = 44,
	},
	Scatter = {
		id = "Scatter",
		label = "Scatter",
		cost = 2,
		desc = "6-pellet pump blast that shreds up close (-2 pts).",
		cooldown = 0.80,
		damage = 13.5,
		pellets = 6,
		spreadDeg = 4.6,
		knockback = 15,
		selfRecoil = 11.0,
		sizeMult = 0.78,
		recoilZ = 0.48,
		recoilPitch = 0.24,
		adsFov = 58,
	},
	SingleShot = {
		id = "SingleShot",
		label = "Single-Shot",
		cost = -3,
		desc = "Long manual reload between shots — grants +3 extra Points!",
		cooldown = 1.32,
		damage = 56,
		pellets = 1,
		spreadDeg = 0.2,
		knockback = 30,
		selfRecoil = 9.0,
		sizeMult = 1.0,
		recoilZ = 0.42,
		recoilPitch = 0.20,
		adsFov = 48,
	},
}

TankConfig.FIRE_MODE_ORDER = { "Auto", "Rapid", "Heavy", "Scatter", "SingleShot" }

-- Barrels (cost > 0 spends Points, cost == 0 free, cost < 0 GRANTS Points!)
TankConfig.BARRELS = {
	Standard = {
		id = "Standard",
		label = "Standard",
		cost = 0,
		desc = "Balanced tactical barrel with full arena range.",
		isHitscan = true,
		pierceWalls = 0,
		pierceAll = false,
		oneShot = false,
		selfLaunchOffMap = false,
		splashRadius = 0,
		projSpeed = 540,
		gravity = 0,
		maxRange = 540,
		extraSpreadDeg = 0,
		cooldownMult = 1.0,
		carveRadius = 2.0,
	},
	Piercer = {
		id = "Piercer",
		label = "Piercer",
		cost = 3,
		desc = "Shoots cleanly through 1 wall, slightly slower cadence (-3 pts).",
		isHitscan = true,
		pierceWalls = 1,
		pierceAll = false,
		oneShot = false,
		selfLaunchOffMap = false,
		splashRadius = 0,
		projSpeed = 580,
		gravity = 0,
		maxRange = 540,
		extraSpreadDeg = 0,
		cooldownMult = 1.15,
		carveRadius = 2.7,
	},
	Explosive = {
		id = "Explosive",
		label = "Explosive",
		cost = 4,
		desc = "Fires arcing grenade rounds with big splash craters (-4 pts).",
		isHitscan = false,
		pierceWalls = 0,
		pierceAll = false,
		oneShot = false,
		selfLaunchOffMap = false,
		splashRadius = 15,
		projSpeed = 215,
		gravity = 185,
		maxRange = 420,
		extraSpreadDeg = 0.3,
		cooldownMult = 1.45,
		carveRadius = 3.8,
	},
	SawedOff = {
		id = "SawedOff",
		label = "Sawed-Off",
		cost = -3,
		desc = "Short 95-stud range & wider spread — grants +3 extra Points!",
		isHitscan = true,
		pierceWalls = 0,
		pierceAll = false,
		oneShot = false,
		selfLaunchOffMap = false,
		splashRadius = 0,
		projSpeed = 480,
		gravity = 0,
		maxRange = 95,
		extraSpreadDeg = 4.5,
		cooldownMult = 0.95,
		carveRadius = 1.7,
	},
	Giga = {
		id = "Giga",
		label = "Giga Rail",
		cost = -2,
		desc = "Pierces every wall & one-shots anything, but blasts YOU off the map (+2 pts)!",
		isHitscan = true,
		pierceWalls = 99,
		pierceAll = true,
		oneShot = true,
		selfLaunchOffMap = true,
		splashRadius = 0,
		projSpeed = 900,
		gravity = 0,
		maxRange = 540,
		extraSpreadDeg = 0,
		cooldownMult = 2.1,
		carveRadius = 3.8,
	},
}

TankConfig.BARREL_ORDER = { "Standard", "Piercer", "Explosive", "SawedOff", "Giga" }

-- 5 Aim Styles (harder crosshairs GRANT extra Points to spend on power!)
TankConfig.AIM_STYLES = {
	Center = {
		id = "Center",
		label = "Center",
		cost = 0,
		desc = "Classic centered crosshair — reliable aim, 0 bonus points.",
		offsetX = 0.50,
		sweepAmplitude = 0,
		sweepSpeed = 0,
		maxMoveSpreadDeg = 0,
	},
	RightOffset = {
		id = "RightOffset",
		label = "Right-Offset",
		cost = -3,
		desc = "Crosshair locked right (~68%) — shoot at an angle for +3 Points!",
		offsetX = 0.68,
		sweepAmplitude = 0,
		sweepSpeed = 0,
		maxMoveSpreadDeg = 0,
	},
	Focus = {
		id = "Focus",
		label = "Focus",
		cost = -4,
		desc = "Wide spread when moving/jumping; stand still or walk slow to tighten crosshair (+4 pts)!",
		offsetX = 0.50,
		sweepAmplitude = 0,
		sweepSpeed = 0,
		maxMoveSpreadDeg = 6.5,
	},
	Sweep = {
		id = "Sweep",
		label = "Sweep",
		cost = -5,
		desc = "Crosshair glides continuously left & right — time your shots for +5 Points!",
		offsetX = 0.50,
		sweepAmplitude = 0.20,
		sweepSpeed = 2.15,
		maxMoveSpreadDeg = 0,
	},
	Blink = {
		id = "Blink",
		label = "Blink",
		cost = -6,
		desc = "Crosshair jumps to a new spot on screen after EVERY shot — grants +6 Points!",
		offsetX = 0.50,
		sweepAmplitude = 0,
		sweepSpeed = 0,
		maxMoveSpreadDeg = 0,
	},
}

TankConfig.AIM_STYLE_ORDER = { "Center", "RightOffset", "Focus", "Sweep", "Blink" }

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

function TankConfig.FormatCostTag(cost: number): string
	if cost > 0 then
		return string.format("-%d pts", cost)
	elseif cost < 0 then
		return string.format("+%d pts", -cost)
	end
	return "0 pts"
end

function TankConfig.GetDefaultLoadout(): Loadout
	return {
		fireMode = "Auto",
		barrel = "Standard",
		aimStyle = "Center",
		stats = {
			Power = 2,
			RapidFire = 1,
			Plating = 2,
			Agility = 2,
			Impact = 1,
			Caliber = 1,
		},
	}
end

function TankConfig.GetPointsBreakdown(loadout: Loadout): { totalBudget: number, spentOnStats: number, remaining: number }
	local fm = TankConfig.FIRE_MODES[loadout.fireMode] or TankConfig.FIRE_MODES.Auto
	local bar = TankConfig.BARRELS[loadout.barrel] or TankConfig.BARRELS.Standard
	local aim = TankConfig.AIM_STYLES[loadout.aimStyle] or TankConfig.AIM_STYLES.Center

	local totalBudget = TankConfig.BASE_POINTS - fm.cost - bar.cost - aim.cost
	local spent = 0
	for _, entry in ipairs(TankConfig.STAT_ORDER) do
		spent += (loadout.stats :: any)[entry.id] or 0
	end
	return {
		totalBudget = totalBudget,
		spentOnStats = spent,
		remaining = totalBudget - spent,
	}
end

function TankConfig.SanitizeLoadout(raw: any): Loadout
	local result = TankConfig.GetDefaultLoadout()
	if typeof(raw) ~= "table" then
		return result
	end

	if typeof(raw.fireMode) == "string" and TankConfig.FIRE_MODES[raw.fireMode] then
		result.fireMode = raw.fireMode
	end
	if typeof(raw.barrel) == "string" and TankConfig.BARRELS[raw.barrel] then
		result.barrel = raw.barrel
	end
	if typeof(raw.aimStyle) == "string" and TankConfig.AIM_STYLES[raw.aimStyle] then
		result.aimStyle = raw.aimStyle
	end

	-- Ensure chosen items don't drop total budget below 0
	local fm = TankConfig.FIRE_MODES[result.fireMode]
	local bar = TankConfig.BARRELS[result.barrel]
	local aim = TankConfig.AIM_STYLES[result.aimStyle]
	local totalBudget = TankConfig.BASE_POINTS - fm.cost - bar.cost - aim.cost
	if totalBudget < 0 then
		result.barrel = "Standard"
		bar = TankConfig.BARRELS.Standard
		totalBudget = TankConfig.BASE_POINTS - fm.cost - bar.cost - aim.cost
	end
	if totalBudget < 0 then
		result.fireMode = "Auto"
		fm = TankConfig.FIRE_MODES.Auto
		totalBudget = TankConfig.BASE_POINTS - fm.cost - bar.cost - aim.cost
	end
	totalBudget = math.max(0, totalBudget)

	local cleaned: StatMap = {
		Power = 0,
		RapidFire = 0,
		Plating = 0,
		Agility = 0,
		Impact = 0,
		Caliber = 0,
	}
	if typeof(raw.stats) == "table" then
		local spent = 0
		for _, entry in ipairs(TankConfig.STAT_ORDER) do
			local v = math.floor(tonumber(raw.stats[entry.id]) or 0)
			v = math.clamp(v, TankConfig.STAT_MIN, TankConfig.STAT_MAX)
			if spent + v > totalBudget then
				v = math.max(0, totalBudget - spent)
			end
			cleaned[entry.id] = v
			spent += v
		end
	end
	result.stats = cleaned

	return result
end

function TankConfig.ComputeDerived(loadout: Loadout)
	local fm = TankConfig.FIRE_MODES[loadout.fireMode] or TankConfig.FIRE_MODES.Auto
	local bar = TankConfig.BARRELS[loadout.barrel] or TankConfig.BARRELS.Standard
	local aim = TankConfig.AIM_STYLES[loadout.aimStyle] or TankConfig.AIM_STYLES.Center
	local st = loadout.stats

	-- Every stat applies BOTH its upside AND its explicit downside!
	local maxHP = math.max(55, 130 + st.Plating * 24 - st.Agility * 12)
	local speedScale = math.max(0.55, 1.0 + st.Agility * 0.11 - st.Plating * 0.06)
	local moveSpeed = 23.5 * speedScale
	local jumpVel = 55 + st.Agility * 3.8 - st.Plating * 1.2

	local damageScale = 1.0 + st.Power * 0.18
	local damage = if bar.oneShot then 9999 else fm.damage * damageScale

	-- Cooldown affected by Power (+10% slower), Caliber (+7% slower), RapidFire (-11% faster), and Barrel
	local cooldownMult = (1.0 + st.Power * 0.10 + st.Caliber * 0.07) * (1.0 - st.RapidFire * 0.11) * bar.cooldownMult
	local cooldown = math.max(0.075, fm.cooldown * math.max(0.35, cooldownMult))

	local spreadDeg = math.max(0, fm.spreadDeg + bar.extraSpreadDeg + st.RapidFire * 1.15)
	local bulletRadius = (0.78 + st.Caliber * 0.24) * fm.sizeMult
	local knockback = fm.knockback * (1.0 + st.Impact * 0.22)
	local recoilImpulse = fm.selfRecoil + st.Impact * 6.5
	local carveRadius = bar.carveRadius + st.Impact * 0.25 + st.Caliber * 0.12
	local massScale = 0.85 + st.Plating * 0.14

	return {
		fireMode = fm,
		barrel = bar,
		aimStyle = aim,
		maxHP = maxHP,
		moveSpeed = math.max(11, moveSpeed),
		jumpVel = math.clamp(jumpVel, 44, 76),
		turnRate = 3.2 + st.Agility * 0.25,
		bulletRadius = bulletRadius,
		knockback = knockback,
		recoilImpulse = recoilImpulse,
		cooldown = cooldown,
		damage = damage,
		spreadDeg = spreadDeg,
		carveRadius = carveRadius,
		massScale = massScale,
	}
end

return TankConfig
