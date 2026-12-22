--!strict
-- CombatManager.luau: Fast server-authoritative arcade projectiles, voxel wall carving, ricochets, piercing, mortar AoE, and bullet collisions.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local Remotes = require(Shared.Remotes)

local ArenaManager = require(script.Parent.ArenaManager)
local TankManager = require(script.Parent.TankManager)

type ActiveProjectile = {
	part: Part,
	owner: TankManager.PlayerRecord,
	position: Vector3,
	startPos: Vector3,
	velocity: Vector3,
	radius: number,
	carveRadius: number,
	damage: number,
	knockback: number,
	gravity: number,
	bouncesLeft: number,
	pierceLeft: number,
	splashRadius: number,
	buildsCover: boolean,
	life: number,
}

local CombatManager = {}

local projectilesFolder: Folder
local activeProjectiles: { ActiveProjectile } = {}

local function fireTracer(fromPos: Vector3, toPos: Vector3, color: Color3, thickness: number)
	if (toPos - fromPos).Magnitude < 1 then
		return
	end
	Remotes.Get("EffectFX"):FireAllClients({
		kind = "Tracer",
		fromPos = fromPos,
		toPos = toPos,
		color = color,
		thickness = thickness,
	})
end

local function explodeSplash(proj: ActiveProjectile, center: Vector3)
	local r = proj.splashRadius
	if r <= 0 then
		return
	end

	Remotes.Get("EffectFX"):FireAllClients({
		kind = "Explosion",
		position = center,
		radius = r,
		color = proj.part.Color,
	})

	-- Carve a chunky voxel crater out of nearby walls
	ArenaManager.CarveImpact(center, math.clamp(r * 0.52, 4.0, 9.0), nil, Vector3.new(0, 1, 0))

	-- Damage enemy tanks in splash radius
	local tanksFolder = workspace:FindFirstChild("TankyTanks")
	if tanksFolder then
		for _, model in ipairs(tanksFolder:GetChildren()) do
			if model:IsA("Model") and model.PrimaryPart then
				local targetRec = TankManager.GetRecordFromPart(model.PrimaryPart)
				if targetRec and targetRec.alive and targetRec.team ~= proj.owner.team then
					local diff = model.PrimaryPart.Position - center
					local dist = diff.Magnitude
					if dist <= r + 3 then
						local falloff = math.clamp(1 - (dist / (r + 3)) * 0.5, 0.35, 1)
						local dir = if dist > 0.01 then diff.Unit else Vector3.new(0, 1, 0)
						TankManager.DamageTank(
							targetRec,
							proj.damage * falloff,
							proj.owner,
							model.PrimaryPart.Position,
							(dir + Vector3.new(0, 0.45, 0)).Unit * proj.knockback * falloff
						)
					end
				end
			end
		end
	end
end

local function spawnProjectile(rec: TankManager.PlayerRecord, origin: Vector3, direction: Vector3, derived: any)
	local palette = TankConfig.TEAM_COLORS[rec.team] or TankConfig.TEAM_COLORS.Blue
	local tDef = derived.turret
	local rad = derived.bulletRadius

	local vel = direction.Unit * tDef.speed
	if tDef.id == "Mortar" then
		vel = (direction.Unit + Vector3.new(0, 0.48, 0)).Unit * tDef.speed
	end

	local p = Instance.new("Part")
	p.Name = "ArcadeShot"
	if tDef.buildsCover then
		p.Shape = Enum.PartType.Block
		p.Size = Vector3.new(rad * 1.8, rad * 1.8, rad * 1.8)
		p.CFrame = CFrame.new(origin)
	else
		-- Sleek fast arcade bolt aligned along velocity
		local boltLen = math.clamp(tDef.speed * 0.016, 2.2, 8.0)
		p.Shape = Enum.PartType.Block
		p.Size = Vector3.new(rad * 1.1, rad * 1.1, boltLen)
		p.CFrame = CFrame.lookAt(origin, origin + vel)
	end
	p.Color = palette.shot
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = false
	p.Parent = projectilesFolder

	-- Carve radius scales smoothly with BulletSize and turret wall power (small crisp bite per hit)
	local baseCarve = 2.0 + rad * 0.85
	if tDef.id == "Ricochet" then
		baseCarve = 1.65
	elseif tDef.id == "Drill" then
		baseCarve = 2.8 + rad * 0.7
	end

	table.insert(activeProjectiles, {
		part = p,
		owner = rec,
		position = origin,
		startPos = origin,
		velocity = vel,
		radius = rad,
		carveRadius = baseCarve,
		damage = derived.damage,
		knockback = derived.knockback,
		gravity = tDef.gravity,
		bouncesLeft = tDef.bounces,
		pierceLeft = tDef.pierceWalls,
		splashRadius = tDef.splashRadius,
		buildsCover = tDef.buildsCover,
		life = 2.5,
	})
end

function CombatManager.FireFromRecord(rec: TankManager.PlayerRecord, aimPos: Vector3)
	if not rec.alive or not rec.tank then
		return
	end
	if typeof(aimPos) ~= "Vector3" then
		return
	end

	local derived = TankConfig.ComputeDerived(rec.loadout)
	local now = os.clock()
	if now - rec.lastFireTime < derived.cooldown * 0.88 then
		return
	end
	rec.lastFireTime = now

	for _, muzzle in ipairs(rec.tank.muzzles) do
		local origin = muzzle.WorldPosition
		local diff = aimPos - origin
		local dir = if diff.Magnitude > 1 then diff.Unit else muzzle.WorldCFrame.LookVector
		spawnProjectile(rec, origin, dir, derived)

		Remotes.Get("EffectFX"):FireAllClients({
			kind = "MuzzleFlash",
			position = origin,
			color = (TankConfig.TEAM_COLORS[rec.team] or TankConfig.TEAM_COLORS.Blue).shot,
		})
	end
end

function CombatManager.Init()
	projectilesFolder = Instance.new("Folder")
	projectilesFolder.Name = "TankyProjectiles"
	projectilesFolder.Parent = workspace

	Remotes.Get("Fire").OnServerEvent:Connect(function(player, aimPos)
		local rec = TankManager.GetRecord(player)
		if not rec then
			return
		end
		CombatManager.FireFromRecord(rec, aimPos)
	end)

	RunService.Heartbeat:Connect(function(dt)
		-- 1. Simulate all active projectiles via raycast steps
		for i = #activeProjectiles, 1, -1 do
			local proj = activeProjectiles[i]
			proj.life -= dt
			if proj.life <= 0 then
				proj.part:Destroy()
				table.remove(activeProjectiles, i)
				continue
			end

			proj.velocity += Vector3.new(0, -proj.gravity * dt, 0)
			local step = proj.velocity * dt
			local nextPos = proj.position + step

			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local excludeList: { Instance } = { projectilesFolder }
			if proj.owner.tank then
				table.insert(excludeList, proj.owner.tank.model)
			end
			if proj.owner.player and proj.owner.player.Character then
				table.insert(excludeList, proj.owner.player.Character)
			end
			params.FilterDescendantsInstances = excludeList

			local result = workspace:Raycast(proj.position, step, params)
			if result then
				local hitPart = result.Instance
				local hitPos = result.Position
				local hitNormal = result.Normal

				-- Flash crisp tracer streak on hit so ultra-fast shots read clearly
				fireTracer(proj.startPos, hitPos, proj.part.Color, math.clamp(proj.radius * 0.45, 0.25, 0.8))

				-- Check if we hit an enemy tank
				local targetRec = TankManager.GetRecordFromPart(hitPart)
				if targetRec then
					if targetRec.team ~= proj.owner.team then
						local kbDir = (proj.velocity.Unit + Vector3.new(0, 0.25, 0)).Unit
						TankManager.DamageTank(targetRec, proj.damage, proj.owner, hitPos, kbDir * proj.knockback)
						if proj.splashRadius > 0 then
							explodeSplash(proj, hitPos)
						end
						proj.part:Destroy()
						table.remove(activeProjectiles, i)
						continue
					end
				end

				-- Check wall / terrain hit
				local isDestructible = hitPart:GetAttribute("Destructible") == true

				if proj.buildsCover then
					ArenaManager.SpawnTemporaryCover(hitPos + hitNormal * (TankConfig.BLOCK_SIZE * 0.5), proj.owner.team)
					proj.part:Destroy()
					table.remove(activeProjectiles, i)
					continue
				end

				if proj.bouncesLeft > 0 then
					proj.bouncesLeft -= 1
					if isDestructible then
						ArenaManager.CarveImpact(hitPos, proj.carveRadius, hitPart, proj.velocity.Unit)
					end
					proj.velocity = proj.velocity - 2 * proj.velocity:Dot(hitNormal) * hitNormal
					proj.position = hitPos + hitNormal * 0.4
					proj.startPos = proj.position
					proj.part.CFrame = CFrame.lookAt(proj.position, proj.position + proj.velocity)
					continue
				end

				if isDestructible then
					ArenaManager.CarveImpact(hitPos, proj.carveRadius, hitPart, proj.velocity.Unit)
					if proj.pierceLeft > 0 then
						proj.pierceLeft -= 1
						proj.position = hitPos + proj.velocity.Unit * 2.4
						proj.startPos = proj.position
						proj.part.CFrame = CFrame.lookAt(proj.position, proj.position + proj.velocity)
						continue
					end
				end

				if proj.splashRadius > 0 then
					explodeSplash(proj, hitPos)
				else
					Remotes.Get("EffectFX"):FireAllClients({
						kind = "Impact",
						position = hitPos,
						color = proj.part.Color,
					})
				end

				proj.part:Destroy()
				table.remove(activeProjectiles, i)
				continue
			end

			proj.position = nextPos
			if proj.buildsCover then
				proj.part.CFrame = CFrame.new(nextPos)
			else
				proj.part.CFrame = CFrame.lookAt(nextPos, nextPos + proj.velocity)
			end
		end

		-- 2. Bullet-vs-bullet collisions
		local toRemove: { [number]: boolean } = {}
		for a = 1, #activeProjectiles do
			if toRemove[a] then
				continue
			end
			local pa = activeProjectiles[a]
			for b = a + 1, #activeProjectiles do
				if toRemove[b] then
					continue
				end
				local pb = activeProjectiles[b]
				if pa.owner.team ~= pb.owner.team then
					local dist = (pa.position - pb.position).Magnitude
					if dist <= (pa.radius + pb.radius) * 1.15 then
						if pa.radius > pb.radius * 1.25 then
							toRemove[b] = true
						elseif pb.radius > pa.radius * 1.25 then
							toRemove[a] = true
						else
							toRemove[a] = true
							toRemove[b] = true
						end
						Remotes.Get("EffectFX"):FireAllClients({
							kind = "Impact",
							position = (pa.position + pb.position) * 0.5,
							color = Color3.new(1, 1, 1),
						})
					end
				end
			end
		end

		for idx = #activeProjectiles, 1, -1 do
			if toRemove[idx] then
				activeProjectiles[idx].part:Destroy()
				table.remove(activeProjectiles, idx)
			end
		end
	end)
end

return CombatManager
