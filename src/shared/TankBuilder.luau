--!strict
-- TankBuilder.luau: Builds a clean arcade 3D tank with a fixed circular cylinder collisionbox, decoupled HullMotor, and client-rendered TurretMotor.

local TankConfig = require(script.Parent.TankConfig)

local TankBuilder = {}

local DARK_METAL = Color3.fromRGB(58, 66, 78)
local DARK_RIM = Color3.fromRGB(40, 46, 56)
local BARREL_COLOR = Color3.fromRGB(165, 174, 188)

local function makePart(props: {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	shape: Enum.PartType?,
	material: Enum.Material?,
	canCollide: boolean?,
	massless: boolean?,
	transparency: number?,
	parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.name
	p.Size = props.size
	p.CFrame = props.cframe
	p.Color = props.color
	p.Shape = props.shape or Enum.PartType.Block
	p.Material = props.material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = if props.canCollide ~= nil then props.canCollide else false
	p.Massless = if props.massless ~= nil then props.massless else true
	p.Transparency = props.transparency or 0
	p.Anchored = false
	p.Parent = props.parent
	return p
end

local function weld(part0: BasePart, part1: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = part0
	w.Part1 = part1
	w.Parent = part0
end

export type BuiltTank = {
	model: Model,
	chassis: Part,
	hullPivot: Part,
	hullMotor: Motor6D,
	turretPivot: Part,
	turretMotor: Motor6D,
	turretBaseY: number,
	seat: Seat,
	muzzles: { Attachment },
	entityMode: string,
}

function TankBuilder.Build(loadout: TankConfig.Loadout, teamName: string, spawnCFrame: CFrame, entityMode: string?): BuiltTank
	local mode = entityMode or "Tank"
	local palette = TankConfig.TEAM_COLORS[teamName] or TankConfig.TEAM_COLORS.Blue
	local armorScale = 0.88 + loadout.stats.Armor * 0.06
	local barrelRadius = 0.45 + loadout.stats.BulletSize * 0.1
	local muzzleRingScale = 1.24 + loadout.stats.Force * 0.08

	-- Extract initial facing yaw from spawnCFrame, but keep Chassis world-aligned (fixed collision orientation!)
	local spawnLook = spawnCFrame.LookVector
	local initialYaw = math.atan2(-spawnLook.X, -spawnLook.Z)
	local rootCF = CFrame.new(spawnCFrame.Position) -- Fixed upright orientation (never spins in yaw!)

	local model = Instance.new("Model")
	model.Name = "TankModel"

	-- Primary physics root (non-colliding upright anchor; fixed circular cylinder handles all collisions)
	local chassisHeight = 2.0
	local chassisW = 6.2 * armorScale
	local chassisL = 7.4 * armorScale
	local collisionDiameter = if mode == "Character" then (3.6 * armorScale) else (6.4 * armorScale)

	local chassis = makePart({
		name = "Chassis",
		size = Vector3.new(2.0, chassisHeight, 2.0),
		cframe = rootCF,
		color = palette.secondary,
		canCollide = false,
		massless = false,
		transparency = 1,
		parent = model,
	})
	chassis.CustomPhysicalProperties = PhysicalProperties.new(1.6, 0.35, 0.05, 1, 1)
	model.PrimaryPart = chassis

	-- Fixed 360-degree circular cylinder collider (flat bottom on floor, zero snagging corners!)
	local collider = makePart({
		name = "CollisionCylinder",
		size = Vector3.new(chassisHeight, collisionDiameter, collisionDiameter),
		cframe = rootCF * CFrame.Angles(0, 0, math.rad(90)),
		color = palette.secondary,
		shape = Enum.PartType.Cylinder,
		canCollide = true,
		massless = true,
		transparency = 1,
		parent = model,
	})
	collider.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.05, 1, 1)
	weld(chassis, collider)

	-- Unified gap-free arcade hitbox covering full hull/character height
	local hitboxHeight = if mode == "Character" then 5.8 else 5.2
	local hitboxDiameter = if mode == "Character" then (4.4 * armorScale) else (7.0 * armorScale)
	local hitbox = makePart({
		name = "TankHitbox",
		size = Vector3.new(hitboxHeight, hitboxDiameter, hitboxDiameter),
		cframe = rootCF * CFrame.new(0, (hitboxHeight - chassisHeight) * 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = palette.primary,
		shape = Enum.PartType.Cylinder,
		canCollide = false,
		massless = true,
		transparency = 1,
		parent = model,
	})
	weld(chassis, hitbox)

	-- Physics attachments for movement & surface alignment
	local rootAtt = Instance.new("Attachment")
	rootAtt.Name = "RootAttachment"
	rootAtt.Parent = chassis

	local linVel = Instance.new("LinearVelocity")
	linVel.Name = "DriveVelocity"
	linVel.Attachment0 = rootAtt
	linVel.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	linVel.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	linVel.MaxAxesForce = Vector3.new(150000, 0, 150000)
	linVel.VectorVelocity = Vector3.zero
	linVel.Enabled = true
	linVel.Parent = chassis

	local alignOri = Instance.new("AlignOrientation")
	alignOri.Name = "HullAlign"
	alignOri.Attachment0 = rootAtt
	alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOri.MaxTorque = 360000
	alignOri.Responsiveness = 48
	alignOri.CFrame = CFrame.identity
	alignOri.Enabled = true
	alignOri.Parent = chassis

	-- 1. HULL VISUAL PIVOT + MOTOR6D (visual hull rotates smoothly without changing collisionbox!)
	local hullCF = rootCF * CFrame.Angles(0, initialYaw, 0)
	local hullPivot = makePart({
		name = "HullPivot",
		size = Vector3.new(1, 1, 1),
		cframe = hullCF,
		color = palette.secondary,
		transparency = 1,
		parent = model,
	})

	local hullMotor = Instance.new("Motor6D")
	hullMotor.Name = "HullMotor"
	hullMotor.Part0 = chassis
	hullMotor.Part1 = hullPivot
	hullMotor.C0 = CFrame.Angles(0, initialYaw, 0)
	hullMotor.C1 = CFrame.new()
	hullMotor.Parent = chassis

	local hullType = loadout.hull
	local turretBaseY = 1.15

	-- CHARACTER SHOOTER MODE: upright Roblox character + sleek arcade handheld/shoulder blaster (same movement & weapons!)
	if mode == "Character" then
		turretBaseY = 2.0

		-- Subtle team-colored movement gear ring under feet
		local ringColor = if hullType == "Hover" or hullType == "Rubber" then palette.accent else palette.primary
		local gearDisc = makePart({
			name = "CharacterGearRing",
			size = Vector3.new(0.22, 3.2, 3.2),
			cframe = hullCF * CFrame.new(0, -0.82, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = ringColor,
			shape = Enum.PartType.Cylinder,
			material = if hullType == "Hover" then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			parent = model,
		})
		weld(hullPivot, gearDisc)

		local turretCF = rootCF * CFrame.new(0, turretBaseY, 0) * CFrame.Angles(0, initialYaw, 0)
		local turretPivot = makePart({
			name = "TurretPivot",
			size = Vector3.new(1, 1, 1),
			cframe = turretCF,
			color = palette.primary,
			transparency = 1,
			parent = model,
		})

		local turretMotor = Instance.new("Motor6D")
		turretMotor.Name = "TurretMotor"
		turretMotor.Part0 = chassis
		turretMotor.Part1 = turretPivot
		turretMotor.C0 = CFrame.new(0, turretBaseY, 0) * CFrame.Angles(0, initialYaw, 0)
		turretMotor.C1 = CFrame.new()
		turretMotor.Parent = chassis

		model:SetAttribute("TurretYaw", initialYaw)
		model:SetAttribute("HullYaw", initialYaw)

		-- Seat kept disabled as a clean reference anchor (character welds upright in TankManager)
		local seat = Instance.new("Seat")
		seat.Name = "CommanderSeat"
		seat.Size = Vector3.new(2, 0.4, 2)
		seat.CFrame = turretCF * CFrame.new(0, 0, 0)
		seat.Transparency = 1
		seat.CanCollide = false
		seat.Massless = true
		seat.Disabled = true
		seat.Parent = model
		weld(turretPivot, seat)

		-- Team glow backpack strip
		local pack = makePart({
			name = "TeamPack",
			size = Vector3.new(1.5, 1.4, 0.55),
			cframe = turretCF * CFrame.new(0, 0.45, 0.85),
			color = palette.secondary,
			parent = model,
		})
		weld(turretPivot, pack)

		local packLight = makePart({
			name = "TeamLight",
			size = Vector3.new(1.1, 0.3, 0.2),
			cframe = turretCF * CFrame.new(0, 0.55, 1.15),
			color = palette.shot,
			material = Enum.Material.Neon,
			parent = model,
		})
		weld(turretPivot, packLight)

		-- Handheld / side-mounted arcade blaster aligned to turret aim
		local muzzles: { Attachment } = {}
		local gunRad = math.clamp(barrelRadius * 0.62, 0.25, 0.55)
		local function addBlaster(offsetX: number, length: number, rad: number, tiltUpRad: number?, isBox: boolean?, ringColorOverride: Color3?)
			local tilt = tiltUpRad or 0
			local baseCF = turretCF * CFrame.new(offsetX, 0.45, -0.4) * CFrame.Angles(tilt, 0, 0)
			local body = makePart({
				name = "BlasterBody",
				size = Vector3.new(rad * 2.2, rad * 2.2, 1.4),
				cframe = baseCF * CFrame.new(0, 0, -0.5),
				color = palette.primary,
				parent = model,
			})
			weld(turretPivot, body)

			local barrelPart: Part
			if isBox then
				barrelPart = makePart({
					name = "Barrel",
					size = Vector3.new(rad * 1.9, rad * 1.9, length),
					cframe = baseCF * CFrame.new(0, 0, -1.0 - length * 0.5),
					color = BARREL_COLOR,
					parent = model,
				})
			else
				barrelPart = makePart({
					name = "Barrel",
					size = Vector3.new(length, rad * 1.8, rad * 1.8),
					cframe = baseCF * CFrame.new(0, 0, -1.0 - length * 0.5) * CFrame.Angles(0, math.rad(90), 0),
					color = BARREL_COLOR,
					shape = Enum.PartType.Cylinder,
					parent = model,
				})
			end
			weld(turretPivot, barrelPart)

			local ring = makePart({
				name = "MuzzleRing",
				size = Vector3.new(0.4, rad * 2.3, rad * 2.3),
				cframe = baseCF * CFrame.new(0, 0, -1.0 - length - 0.1) * CFrame.Angles(0, math.rad(90), 0),
				color = ringColorOverride or palette.accent,
				shape = Enum.PartType.Cylinder,
				parent = model,
			})
			weld(turretPivot, ring)

			local att = Instance.new("Attachment")
			att.Name = "Muzzle"
			att.Parent = turretPivot
			att.WorldCFrame = baseCF * CFrame.new(0, 0, -1.0 - length - 0.45)
			table.insert(muzzles, att)
		end

		local tType = loadout.turret
		if tType == "Twin" then
			addBlaster(-1.45, 2.5, gunRad * 0.85)
			addBlaster(1.45, 2.5, gunRad * 0.85)
		elseif tType == "Ricochet" then
			addBlaster(1.45, 2.7, gunRad, 0, false, palette.accent)
		elseif tType == "Drill" then
			addBlaster(1.45, 2.4, gunRad * 1.15, 0, false, palette.accent)
		elseif tType == "Mortar" then
			addBlaster(1.45, 2.2, gunRad * 1.35, math.rad(24), false, palette.accent)
		elseif tType == "Builder" then
			addBlaster(1.45, 2.5, gunRad * 1.1, 0, true, palette.accent)
		else
			addBlaster(1.45, 2.9, gunRad, 0, false, palette.primary)
		end

		return {
			model = model,
			chassis = chassis,
			hullPivot = hullPivot,
			hullMotor = hullMotor,
			turretPivot = turretPivot,
			turretMotor = turretMotor,
			turretBaseY = turretBaseY,
			seat = seat,
			muzzles = muzzles,
			entityMode = mode,
		}
	end

	if hullType == "Treads" then
		local body = makePart({
			name = "HullBody",
			size = Vector3.new(chassisW * 0.72, 1.5, chassisL * 0.88),
			cframe = hullCF * CFrame.new(0, 0.15, 0),
			color = palette.secondary,
			parent = model,
		})
		weld(hullPivot, body)

		for _, side in ipairs({ -1, 1 }) do
			local tread = makePart({
				name = "Tread",
				size = Vector3.new(1.35 * armorScale, 1.65, chassisL),
				cframe = hullCF * CFrame.new(side * chassisW * 0.43, -0.15, 0),
				color = DARK_METAL,
				parent = model,
			})
			weld(hullPivot, tread)
		end

		local bumper = makePart({
			name = "FrontBumper",
			size = Vector3.new(chassisW * 0.65, 0.6, 0.65),
			cframe = hullCF * CFrame.new(0, 0.05, -chassisL * 0.47),
			color = palette.accent,
			parent = model,
		})
		weld(hullPivot, bumper)
	elseif hullType == "Wallclimber" then
		local body = makePart({
			name = "HullBody",
			size = Vector3.new(chassisW * 0.7, 1.5, chassisL * 0.82),
			cframe = hullCF * CFrame.new(0, 0.15, 0.25),
			color = palette.secondary,
			parent = model,
		})
		weld(hullPivot, body)

		for _, side in ipairs({ -1, 1 }) do
			local tx = side * chassisW * 0.44
			local tread = makePart({
				name = "MainTread",
				size = Vector3.new(1.35 * armorScale, 1.65, chassisL * 0.88),
				cframe = hullCF * CFrame.new(tx, -0.15, 0.25),
				color = DARK_METAL,
				parent = model,
			})
			weld(hullPivot, tread)

			local noseCF = hullCF * CFrame.new(tx, 0.3, -chassisL * 0.44) * CFrame.Angles(math.rad(38), 0, 0)
			local nose = makePart({
				name = "ClimberNose",
				size = Vector3.new(1.3 * armorScale, 1.25, 2.5),
				cframe = noseCF,
				color = DARK_METAL,
				parent = model,
			})
			weld(hullPivot, nose)

			for _, offsetZ in ipairs({ -0.8, 0.0, 0.8 }) do
				local claw = makePart({
					name = "ClimberClaw",
					size = Vector3.new(1.5 * armorScale, 0.45, 0.45),
					cframe = noseCF * CFrame.new(0, -0.52, offsetZ),
					color = palette.accent,
					parent = model,
				})
				weld(hullPivot, claw)
			end
		end

		local bar = makePart({
			name = "ClimberBar",
			size = Vector3.new(chassisW * 0.74, 0.5, 0.6),
			cframe = hullCF * CFrame.new(0, 0.35, -chassisL * 0.44),
			color = palette.accent,
			parent = model,
		})
		weld(hullPivot, bar)
	elseif hullType == "Hover" then
		turretBaseY = 1.35
		local disc = makePart({
			name = "HoverBody",
			size = Vector3.new(1.3, chassisW * 1.05, chassisW * 1.05),
			cframe = hullCF * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = palette.secondary,
			shape = Enum.PartType.Cylinder,
			parent = model,
		})
		weld(hullPivot, disc)

		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local pod = makePart({
					name = "HoverPod",
					size = Vector3.new(0.95, 1.6, 1.6),
					cframe = hullCF * CFrame.new(sx * chassisW * 0.38, -0.25, sz * chassisL * 0.34) * CFrame.Angles(0, 0, math.rad(90)),
					color = DARK_METAL,
					shape = Enum.PartType.Cylinder,
					parent = model,
				})
				weld(hullPivot, pod)

				local glow = makePart({
					name = "HoverGlow",
					size = Vector3.new(0.28, 1.25, 1.25),
					cframe = hullCF * CFrame.new(sx * chassisW * 0.38, -0.68, sz * chassisL * 0.34) * CFrame.Angles(0, 0, math.rad(90)),
					color = palette.accent,
					shape = Enum.PartType.Cylinder,
					material = Enum.Material.Neon,
					parent = model,
				})
				weld(hullPivot, glow)
			end
		end
	elseif hullType == "Spring" then
		turretBaseY = 1.4
		local deck = makePart({
			name = "SpringDeck",
			size = Vector3.new(chassisW * 0.9, 1.15, chassisL * 0.85),
			cframe = hullCF * CFrame.new(0, 0.45, 0),
			color = palette.secondary,
			parent = model,
		})
		weld(hullPivot, deck)

		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local leg = makePart({
					name = "PistonLeg",
					size = Vector3.new(1.3, 0.7, 0.7),
					cframe = hullCF * CFrame.new(sx * chassisW * 0.36, -0.3, sz * chassisL * 0.32) * CFrame.Angles(0, 0, math.rad(90)),
					color = palette.accent,
					shape = Enum.PartType.Cylinder,
					parent = model,
				})
				weld(hullPivot, leg)

				local foot = makePart({
					name = "SpringFoot",
					size = Vector3.new(0.45, 1.35, 1.35),
					cframe = hullCF * CFrame.new(sx * chassisW * 0.36, -0.82, sz * chassisL * 0.32) * CFrame.Angles(0, 0, math.rad(90)),
					color = DARK_METAL,
					shape = Enum.PartType.Cylinder,
					parent = model,
				})
				weld(hullPivot, foot)
			end
		end
	else -- Rubber
		turretBaseY = 1.2
		local bumper = makePart({
			name = "RubberRing",
			size = Vector3.new(1.3, chassisW * 1.24, chassisW * 1.24),
			cframe = hullCF * CFrame.new(0, 0.0, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = palette.accent,
			shape = Enum.PartType.Cylinder,
			parent = model,
		})
		weld(hullPivot, bumper)

		local core = makePart({
			name = "RubberCore",
			size = Vector3.new(1.65, chassisW * 0.92, chassisW * 0.92),
			cframe = hullCF * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = palette.secondary,
			shape = Enum.PartType.Cylinder,
			parent = model,
		})
		weld(hullPivot, core)
	end

	-- 2. TURRET PIVOT + MOTOR6D (client-rendered independently of hull!)
	local turretCF = rootCF * CFrame.new(0, turretBaseY, 0) * CFrame.Angles(0, initialYaw, 0)
	local turretPivot = makePart({
		name = "TurretPivot",
		size = Vector3.new(1, 1, 1),
		cframe = turretCF,
		color = palette.primary,
		transparency = 1,
		parent = model,
	})

	local turretMotor = Instance.new("Motor6D")
	turretMotor.Name = "TurretMotor"
	turretMotor.Part0 = chassis
	turretMotor.Part1 = turretPivot
	turretMotor.C0 = CFrame.new(0, turretBaseY, 0) * CFrame.Angles(0, initialYaw, 0)
	turretMotor.C1 = CFrame.new()
	turretMotor.Parent = chassis

	model:SetAttribute("TurretYaw", initialYaw)
	model:SetAttribute("HullYaw", initialYaw)

	-- 3. TURRET SHAPE (Dome / Cylinder / Box)
	local topHatchY = 1.8
	if loadout.shape == "Dome" then
		local dome = makePart({
			name = "TurretDome",
			size = Vector3.new(5.2, 4.1, 5.2),
			cframe = turretCF * CFrame.new(0, 0.05, 0),
			color = palette.primary,
			shape = Enum.PartType.Ball,
			parent = model,
		})
		weld(turretPivot, dome)
		topHatchY = 1.85
	elseif loadout.shape == "Cylinder" then
		local cyl = makePart({
			name = "TurretCylinder",
			size = Vector3.new(2.2, 4.9, 4.9),
			cframe = turretCF * CFrame.new(0, 0.85, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = palette.primary,
			shape = Enum.PartType.Cylinder,
			parent = model,
		})
		weld(turretPivot, cyl)
		topHatchY = 1.95
	else -- Box
		local box = makePart({
			name = "TurretBox",
			size = Vector3.new(4.6, 2.2, 4.8),
			cframe = turretCF * CFrame.new(0, 0.85, 0.15),
			color = palette.primary,
			parent = model,
		})
		weld(turretPivot, box)
		topHatchY = 1.95
	end

	-- 4. OPEN HATCH + SEAT (Avatar pops out of hatch!)
	local hatchOffset = CFrame.new(0, topHatchY, 0.35)
	local hatchRim = makePart({
		name = "HatchRim",
		size = Vector3.new(0.42, 2.4, 2.4),
		cframe = turretCF * hatchOffset * CFrame.Angles(0, 0, math.rad(90)),
		color = DARK_RIM,
		shape = Enum.PartType.Cylinder,
		parent = model,
	})
	weld(turretPivot, hatchRim)

	local hatchLid = makePart({
		name = "HatchLid",
		size = Vector3.new(0.24, 2.1, 2.1),
		cframe = turretCF * hatchOffset * CFrame.new(0, 0.78, 1.25) * CFrame.Angles(math.rad(-68), 0, math.rad(90)),
		color = DARK_METAL,
		shape = Enum.PartType.Cylinder,
		parent = model,
	})
	weld(turretPivot, hatchLid)

	local seat = Instance.new("Seat")
	seat.Name = "CommanderSeat"
	seat.Size = Vector3.new(2, 0.4, 2)
	seat.CFrame = turretCF * CFrame.new(0, topHatchY - 1.35, 0.35)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.Massless = true
	seat.Disabled = true
	seat.Parent = model
	weld(turretPivot, seat)

	-- 5. BARREL(S) + MUZZLE ATTACHMENTS
	local muzzles: { Attachment } = {}
	local bY = 0.85

	local function addBarrel(offsetX: number, length: number, rad: number, tiltUpRad: number?, isBox: boolean?, ringColor: Color3?)
		local tilt = tiltUpRad or 0
		local baseCF = turretCF * CFrame.new(offsetX, bY, -1.6) * CFrame.Angles(tilt, 0, 0)
		local barrelPart: Part
		if isBox then
			barrelPart = makePart({
				name = "Barrel",
				size = Vector3.new(rad * 2.1, rad * 2.1, length),
				cframe = baseCF * CFrame.new(0, 0, -length * 0.5),
				color = BARREL_COLOR,
				parent = model,
			})
		else
			barrelPart = makePart({
				name = "Barrel",
				size = Vector3.new(length, rad * 2, rad * 2),
				cframe = baseCF * CFrame.new(0, 0, -length * 0.5) * CFrame.Angles(0, math.rad(90), 0),
				color = BARREL_COLOR,
				shape = Enum.PartType.Cylinder,
				parent = model,
			})
		end
		weld(turretPivot, barrelPart)

		local ringRad = rad * muzzleRingScale
		local ring: Part
		if isBox then
			ring = makePart({
				name = "MuzzleRing",
				size = Vector3.new(ringRad * 2.1, ringRad * 2.1, 0.55),
				cframe = baseCF * CFrame.new(0, 0, -length - 0.12),
				color = ringColor or palette.primary,
				parent = model,
			})
		else
			ring = makePart({
				name = "MuzzleRing",
				size = Vector3.new(0.55, ringRad * 2, ringRad * 2),
				cframe = baseCF * CFrame.new(0, 0, -length - 0.12) * CFrame.Angles(0, math.rad(90), 0),
				color = ringColor or palette.primary,
				shape = Enum.PartType.Cylinder,
				parent = model,
			})
		end
		weld(turretPivot, ring)

		local att = Instance.new("Attachment")
		att.Name = "Muzzle"
		att.Parent = turretPivot
		att.WorldCFrame = baseCF * CFrame.new(0, 0, -length - 0.65)
		table.insert(muzzles, att)
	end

	local tType = loadout.turret
	if tType == "Twin" then
		addBarrel(-0.85, 4.1, barrelRadius * 0.72)
		addBarrel(0.85, 4.1, barrelRadius * 0.72)
	elseif tType == "Ricochet" then
		addBarrel(0, 4.2, barrelRadius * 1.05, 0, false, palette.accent)
	elseif tType == "Drill" then
		addBarrel(0, 3.6, barrelRadius * 1.12, 0, false, palette.accent)
		local tip = makePart({
			name = "DrillTip",
			size = Vector3.new(1.5, barrelRadius * 1.5, barrelRadius * 1.5),
			cframe = turretCF * CFrame.new(0, bY, -6.1) * CFrame.Angles(0, math.rad(90), 0),
			color = palette.accent,
			shape = Enum.PartType.Cylinder,
			parent = model,
		})
		weld(turretPivot, tip)
	elseif tType == "Mortar" then
		addBarrel(0, 3.4, barrelRadius * 1.38, math.rad(28), false, palette.accent)
	elseif tType == "Builder" then
		addBarrel(0, 3.8, barrelRadius * 1.08, 0, true, palette.accent)
	else -- Basic
		addBarrel(0, 4.6, barrelRadius, 0, false, palette.primary)
	end

	-- Team glow strip on back of turret
	local badge = makePart({
		name = "TeamLight",
		size = Vector3.new(1.8, 0.35, 0.3),
		cframe = turretCF * CFrame.new(0, 0.9, 2.45),
		color = palette.shot,
		material = Enum.Material.Neon,
		parent = model,
	})
	weld(turretPivot, badge)

	return {
		model = model,
		chassis = chassis,
		hullPivot = hullPivot,
		hullMotor = hullMotor,
		turretPivot = turretPivot,
		turretMotor = turretMotor,
		turretBaseY = turretBaseY,
		seat = seat,
		muzzles = muzzles,
		entityMode = mode,
	}
end

return TankBuilder
