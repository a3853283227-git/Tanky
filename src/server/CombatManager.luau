--!strict
-- CombatManager.luau: Instant hitscan direct cannons, fast lobbed arc cannons, voxel wall carving, ricochets, piercing, and mortar AoE.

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

local MAX_HITSCAN_RANGE = 540

local function fireTracer(fromPos: Vector3, toPos: Vector3, color: Color3, thickness: number)
	if (toPos - fromPos).Magnitude < 0.8 then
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

local function computeServerMuzzleCFrame(rec: TankManager.PlayerRecord, muzzle: Attachment): CFrame
	local tank = rec.tank
	if not tank then
		return muzzle.WorldCFrame
	end
	local turretWorldCF = tank.chassis.CFrame * CFrame.new(0, tank.turretBaseY, 0) * CFrame.Angles(0, rec.turretYaw, 0)
	return turretWorldCF * muzzle.CFrame
end

local function getCarveRadius(tDef: any, bulletRadius: number): number
	if tDef.id == "Ricochet" then
		return 1.65
	elseif tDef.id == "Drill" then
		return 2.8 + bulletRadius * 0.7
	end
	return 2.0 + bulletRadius * 0.85
end

local function makeExcludeParams(rec: TankManager.PlayerRecord): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excludeList: { Instance } = { projectilesFolder }
	if rec.tank then
		table.insert(excludeList, rec.tank.model)
	end
	if rec.player and rec.player.Character then
		table.insert(excludeList, rec.player.Character)
	end
	params.FilterDescendantsInstances = excludeList
	return params
end

local function explodeSplash(owner: TankManager.PlayerRecord, center: Vector3, r: number, damage: number, knockback: number, color: Color3)
	if r <= 0 then
		return
	end

	Remotes.Get("EffectFX"):FireAllClients({
		kind = "Explosion",
		position = center,
		radius = r,
		color = color,
	})

	ArenaManager.CarveImpact(center, math.clamp(r * 0.52, 4.0, 9.0), nil, Vector3.new(0, 1, 0))

	local tanksFolder = workspace:FindFirstChild("TankyTanks")
	if tanksFolder then
		for _, model in ipairs(tanksFolder:GetChildren()) do
			if model:IsA("Model") and model.PrimaryPart then
				local targetRec = TankManager.GetRecordFromPart(model.PrimaryPart)
				if targetRec and targetRec.alive and targetRec.team ~= owner.team then
					local diff = model.PrimaryPart.Position - center
					local dist = diff.Magnitude
					if dist <= r + 3 then
						local falloff = math.clamp(1 - (dist / (r + 3)) * 0.5, 0.35, 1)
						local dir = if dist > 0.01 then diff.Unit else Vector3.new(0, 1, 0)
						TankManager.DamageTank(
							targetRec,
							damage * falloff,
							owner,
							model.PrimaryPart.Position,
							(dir + Vector3.new(0, 0.45, 0)).Unit * knockback * falloff
						)
					end
				end
			end
		end
	end
end

-- True instant hitscan for direct cannons (Basic, Twin, Ricochet, Drill)
-- Uses precise raycast for walls (fits cleanly through carved holes) + BulletSize-scaled Spherecast against enemy tanks so shots never pass through moving bots
local function fireHitscan(rec: TankManager.PlayerRecord, rayOrigin: Vector3, visualOrigin: Vector3, direction: Vector3, derived: any)
	local palette = TankConfig.TEAM_COLORS[rec.team] or TankConfig.TEAM_COLORS.Blue
	local tDef = derived.turret
	local rad = derived.bulletRadius
	local carveRadius = getCarveRadius(tDef, rad)
	local tracerThickness = math.clamp(rad * 0.48, 0.28, 0.85)
	local tankHitRadius = math.max(1.25, rad * 1.2)

	local segStart = rayOrigin
	local tracerStart = visualOrigin
	local dir = direction.Unit
	local bouncesLeft = tDef.bounces
	local pierceLeft = tDef.pierceWalls
	local worldParams = makeExcludeParams(rec)

	local tanksFolder = workspace:FindFirstChild("TankyTanks")

	local function spherecastEnemyTank(origin: Vector3, unitDir: Vector3, maxDist: number): (RaycastResult?, TankManager.PlayerRecord?)
		if not tanksFolder or maxDist <= 0.2 then
			return nil, nil
		end
		local enemies: { Instance } = {}
		for _, m in ipairs(tanksFolder:GetChildren()) do
			if m:IsA("Model") and m ~= (rec.tank and rec.tank.model) and m:GetAttribute("Team") ~= rec.team then
				table.insert(enemies, m)
			end
		end
		if #enemies == 0 then
			return nil, nil
		end
		local tankParams = RaycastParams.new()
		tankParams.FilterType = Enum.RaycastFilterType.Include
		tankParams.FilterDescendantsInstances = enemies
		local hit = workspace:Spherecast(origin, tankHitRadius, unitDir * maxDist, tankParams)
		if hit then
			local targetRec = TankManager.GetRecordFromPart(hit.Instance)
			if targetRec and targetRec ~= rec and targetRec.alive and targetRec.team ~= rec.team then
				return hit, targetRec
			end
		end
		return nil, nil
	end

	for _ = 1, (1 + tDef.bounces + tDef.pierceWalls + 1) do
		local worldHit = workspace:Raycast(segStart, dir * MAX_HITSCAN_RANGE, worldParams)
		local checkDist = if worldHit then worldHit.Distance else MAX_HITSCAN_RANGE

		-- Always check bullet-sized Spherecast against enemy tanks up to the nearest wall/surface
		local enemyHit, enemyRec = spherecastEnemyTank(segStart, dir, checkDist)
		if enemyHit and enemyRec then
			local hitPos = enemyHit.Position
			local visualFrom = if (hitPos - rayOrigin).Magnitude < (visualOrigin - rayOrigin).Magnitude then segStart else tracerStart
			fireTracer(visualFrom, hitPos, palette.shot, tracerThickness)

			local kbDir = (dir + Vector3.new(0, 0.25, 0)).Unit
			TankManager.DamageTank(enemyRec, derived.damage, rec, hitPos, kbDir * derived.knockback)
			Remotes.Get("EffectFX"):FireAllClients({
				kind = "Impact",
				position = hitPos,
				color = palette.shot,
			})
			break
		end

		if not worldHit then
			fireTracer(tracerStart, segStart + dir * 240, palette.shot, tracerThickness)
			break
		end

		local hitPart = worldHit.Instance
		local hitPos = worldHit.Position
		local hitNormal = worldHit.Normal

		-- Never hit own tank or allied tank
		local hitRec = TankManager.GetRecordFromPart(hitPart)
		if hitRec then
			if hitRec == rec or hitRec.team == rec.team then
				segStart = hitPos + dir * 1.5
				tracerStart = segStart
				continue
			else
				local visualFrom = if (hitPos - rayOrigin).Magnitude < (visualOrigin - rayOrigin).Magnitude then segStart else tracerStart
				fireTracer(visualFrom, hitPos, palette.shot, tracerThickness)
				local kbDir = (dir + Vector3.new(0, 0.25, 0)).Unit
				TankManager.DamageTank(hitRec, derived.damage, rec, hitPos, kbDir * derived.knockback)
				Remotes.Get("EffectFX"):FireAllClients({
					kind = "Impact",
					position = hitPos,
					color = palette.shot,
				})
				break
			end
		end

		local visualFrom = if (hitPos - rayOrigin).Magnitude < (visualOrigin - rayOrigin).Magnitude then segStart else tracerStart
		fireTracer(visualFrom, hitPos, palette.shot, tracerThickness)

		local isDestructible = hitPart:GetAttribute("Destructible") == true

		if bouncesLeft > 0 then
			bouncesLeft -= 1
			if isDestructible then
				ArenaManager.CarveImpact(hitPos, carveRadius, hitPart, dir)
			else
				Remotes.Get("EffectFX"):FireAllClients({
					kind = "Impact",
					position = hitPos,
					color = palette.shot,
				})
			end
			dir = (dir - 2 * dir:Dot(hitNormal) * hitNormal).Unit
			segStart = hitPos + hitNormal * 0.35
			tracerStart = segStart
			continue
		end

		if isDestructible then
			ArenaManager.CarveImpact(hitPos, carveRadius, hitPart, dir)
			if pierceLeft > 0 then
				pierceLeft -= 1
				segStart = hitPos + dir * 2.2
				tracerStart = segStart
				continue
			end
		else
			Remotes.Get("EffectFX"):FireAllClients({
				kind = "Impact",
				position = hitPos,
				color = palette.shot,
			})
		end

		break
	end
end

-- Fast lobbed projectile for arc weapons (Mortar, Block Launcher)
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
		local boltLen = math.clamp(tDef.speed * 0.016, 2.2, 6.0)
		p.Shape = Enum.PartType.Block
		p.Size = Vector3.new(rad * 1.15, rad * 1.15, boltLen)
		p.CFrame = CFrame.lookAt(origin, origin + vel)
	end
	p.Color = palette.shot
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = false
	p.Parent = projectilesFolder

	table.insert(activeProjectiles, {
		part = p,
		owner = rec,
		position = origin,
		startPos = origin,
		velocity = vel,
		radius = rad,
		carveRadius = getCarveRadius(tDef, rad),
		damage = derived.damage,
		knockback = derived.knockback,
		gravity = tDef.gravity,
		bouncesLeft = tDef.bounces,
		pierceLeft = tDef.pierceWalls,
		splashRadius = tDef.splashRadius,
		buildsCover = tDef.buildsCover,
		life = 3.0,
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

	-- Keep server yaw aligned to exact shot target so server muzzle matches client barrel
	local localAim = rec.tank.chassis.CFrame:PointToObjectSpace(aimPos)
	rec.turretYaw = math.atan2(-localAim.X, -localAim.Z)

	local turretCenter = (rec.tank.chassis.CFrame * CFrame.new(0, rec.tank.turretBaseY + 0.85, 0)).Position

	for _, muzzle in ipairs(rec.tank.muzzles) do
		local muzzleCF = computeServerMuzzleCFrame(rec, muzzle)
		local muzzlePos = muzzleCF.Position

		-- Raycast direction from turret center toward aimPos so close walls/enemies never invert the shot behind the barrel
		local centerDiff = aimPos - turretCenter
		local dir = if centerDiff.Magnitude > 0.5 then centerDiff.Unit else muzzleCF.LookVector

		Remotes.Get("EffectFX"):FireAllClients({
			kind = "MuzzleFlash",
			position = muzzlePos,
			color = (TankConfig.TEAM_COLORS[rec.team] or TankConfig.TEAM_COLORS.Blue).shot,
		})

		if derived.turret.isHitscan then
			fireHitscan(rec, turretCenter, muzzlePos, dir, derived)
		else
			local projOrigin = if centerDiff.Magnitude < (muzzlePos - turretCenter).Magnitude then turretCenter + dir * 2.2 else muzzlePos
			spawnProjectile(rec, projOrigin, dir, derived)
		end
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
			local params = makeExcludeParams(proj.owner)

			local result = workspace:Raycast(proj.position, step, params)
			if result then
				local hitPart = result.Instance
				local hitPos = result.Position
				local hitNormal = result.Normal

				local targetRec = TankManager.GetRecordFromPart(hitPart)
				if targetRec then
					if targetRec.team ~= proj.owner.team then
						local kbDir = (proj.velocity.Unit + Vector3.new(0, 0.25, 0)).Unit
						TankManager.DamageTank(targetRec, proj.damage, proj.owner, hitPos, kbDir * proj.knockback)
						if proj.splashRadius > 0 then
							explodeSplash(proj.owner, hitPos, proj.splashRadius, proj.damage, proj.knockback, proj.part.Color)
						end
						proj.part:Destroy()
						table.remove(activeProjectiles, i)
						continue
					end
				end

				local isDestructible = hitPart:GetAttribute("Destructible") == true

				if proj.buildsCover then
					ArenaManager.SpawnTemporaryCover(hitPos + hitNormal * (TankConfig.BLOCK_SIZE * 0.5), proj.owner.team)
					proj.part:Destroy()
					table.remove(activeProjectiles, i)
					continue
				end

				if isDestructible then
					ArenaManager.CarveImpact(hitPos, proj.carveRadius, hitPart, proj.velocity.Unit)
				end

				if proj.splashRadius > 0 then
					explodeSplash(proj.owner, hitPos, proj.splashRadius, proj.damage, proj.knockback, proj.part.Color)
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
	end)
end

return CombatManager
