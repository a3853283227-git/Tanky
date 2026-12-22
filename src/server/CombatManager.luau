--!strict
-- CombatManager.luau: Hitscan rifles, Aim Style damage/spread modifiers, Giga Sniper, Grenade Launcher, and Air-Slam / Ground Melee.

local Players = game:GetService("Players")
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
	splashRadius: number,
	life: number,
}

local CombatManager = {}

local projectilesFolder: Folder
local activeProjectiles: { ActiveProjectile } = {}

local MAX_HITSCAN_RANGE = 540

local function fireTracer(fromPos: Vector3, toPos: Vector3, color: Color3, thickness: number, shooterUserId: number?)
	if (toPos - fromPos).Magnitude < 0.8 then
		return
	end
	Remotes.Get("EffectFX"):FireAllClients({
		kind = "Tracer",
		fromPos = fromPos,
		toPos = toPos,
		color = color,
		thickness = thickness,
		shooterUserId = shooterUserId,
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
	if tDef.id == "GigaSniper" then
		return 3.6
	elseif tDef.id == "PiercingDMR" then
		return 2.5 + bulletRadius * 0.6
	elseif tDef.id == "Shotgun" then
		return 1.75 + bulletRadius * 0.4
	elseif tDef.id == "SMG" then
		return 1.55 + bulletRadius * 0.4
	end
	return 1.9 + bulletRadius * 0.65
end

local function applySpread(dir: Vector3, spreadDeg: number): Vector3
	if spreadDeg <= 0.01 then
		return dir.Unit
	end
	local rad = math.rad(spreadDeg)
	local yawOff = (math.random() - 0.5) * 2 * rad
	local pitchOff = (math.random() - 0.5) * 2 * rad
	local baseCF = CFrame.lookAt(Vector3.zero, dir.Unit)
	return (baseCF * CFrame.Angles(pitchOff, yawOff, 0)).LookVector.Unit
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

-- GIGA SNIPER: Penetrates EVERY wall & terrain obstacle, carves craters along the whole line, one-shots EVERY enemy in path, and launches shooter off the map!
local function fireGigaSniper(rec: TankManager.PlayerRecord, rayOrigin: Vector3, visualOrigin: Vector3, direction: Vector3, derived: any)
	local dir = direction.Unit
	local endPos = rayOrigin + dir * MAX_HITSCAN_RANGE

	local arena = workspace:FindFirstChild("TankyArena")
	if arena then
		local wallFolders: { Instance } = {}
		local dw = arena:FindFirstChild("DestructibleWalls")
		local tw = arena:FindFirstChild("TempWalls")
		if dw then
			table.insert(wallFolders, dw)
		end
		if tw then
			table.insert(wallFolders, tw)
		end

		if #wallFolders > 0 then
			local wallParams = RaycastParams.new()
			wallParams.FilterType = Enum.RaycastFilterType.Include
			wallParams.FilterDescendantsInstances = wallFolders

			local cursor = rayOrigin
			local remaining = MAX_HITSCAN_RANGE
			for _ = 1, 24 do
				if remaining <= 2 then
					break
				end
				local hit = workspace:Raycast(cursor, dir * remaining, wallParams)
				if not hit then
					break
				end
				ArenaManager.CarveImpact(hit.Position, 3.6, hit.Instance, dir)
				local advance = hit.Distance + 3.2
				cursor = rayOrigin + dir * ((cursor - rayOrigin).Magnitude + advance)
				remaining -= advance
			end
		end
	end

	for _, targetRec in ipairs(TankManager.GetAllRecords()) do
		if targetRec ~= rec and targetRec.alive and targetRec.tank and targetRec.team ~= rec.team then
			local targetCenter = targetRec.tank.chassis.Position + Vector3.new(0, 2.0, 0)
			local toTarget = targetCenter - rayOrigin
			local proj = toTarget:Dot(dir)
			if proj > 0 and proj <= MAX_HITSCAN_RANGE then
				local closestPt = rayOrigin + dir * proj
				local perpDist = (targetCenter - closestPt).Magnitude
				if perpDist <= 4.4 then
					TankManager.DamageTank(targetRec, 9999, rec, closestPt, (dir + Vector3.new(0, 0.35, 0)).Unit * derived.knockback)
				end
			end
		end
	end

	Remotes.Get("EffectFX"):FireAllClients({
		kind = "GigaBeam",
		fromPos = visualOrigin,
		toPos = endPos,
		shooterUserId = rec.player and rec.player.UserId or nil,
	})

	TankManager.TriggerGigaLaunch(rec, -dir)
end

-- Standard hitscan for Assault Rifle, SMG, Shotgun pellets, and Piercing DMR
local function fireHitscan(rec: TankManager.PlayerRecord, rayOrigin: Vector3, visualOrigin: Vector3, direction: Vector3, derived: any, finalDamage: number)
	local palette = TankConfig.TEAM_COLORS[rec.team] or TankConfig.TEAM_COLORS.Blue
	local tDef = derived.turret
	local rad = derived.bulletRadius
	local carveRadius = getCarveRadius(tDef, rad)
	local tracerThickness = math.clamp(rad * 0.24, 0.14, 0.36)
	local tankHitRadius = math.max(1.25, rad * 1.15)

	local segStart = rayOrigin
	local tracerStart = visualOrigin
	local dir = direction.Unit
	local pierceLeft = tDef.pierceWalls
	local shooterUid = rec.player and rec.player.UserId or nil
	local worldParams = makeExcludeParams(rec)
	local tanksFolder = workspace:FindFirstChild("TankyTanks")

	local function spherecastEnemy(origin: Vector3, unitDir: Vector3, maxDist: number): (RaycastResult?, TankManager.PlayerRecord?)
		if not tanksFolder or maxDist <= 0.2 then
			return nil, nil
		end
		local enemies: { Instance } = {}
		for _, m in ipairs(tanksFolder:GetChildren()) do
			if m:IsA("Model") and m ~= (rec.tank and rec.tank.model) and m:GetAttribute("Team") ~= rec.team then
				table.insert(enemies, m)
				local ownerUid = m:GetAttribute("OwnerUserId")
				if typeof(ownerUid) == "number" then
					local otherPlr = Players:GetPlayerByUserId(ownerUid)
					if otherPlr and otherPlr.Character then
						table.insert(enemies, otherPlr.Character)
					end
				end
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

	for _ = 1, (1 + tDef.pierceWalls + 1) do
		local worldHit = workspace:Raycast(segStart, dir * MAX_HITSCAN_RANGE, worldParams)
		local checkDist = if worldHit then worldHit.Distance else MAX_HITSCAN_RANGE

		local enemyHit, enemyRec = spherecastEnemy(segStart, dir, checkDist)
		if enemyHit and enemyRec then
			local hitPos = enemyHit.Position
			local visualFrom = if (hitPos - rayOrigin).Magnitude < (visualOrigin - rayOrigin).Magnitude then segStart else tracerStart
			fireTracer(visualFrom, hitPos, palette.shot, tracerThickness, shooterUid)

			local kbDir = (dir + Vector3.new(0, 0.2, 0)).Unit
			TankManager.DamageTank(enemyRec, finalDamage, rec, hitPos, kbDir * derived.knockback)
			Remotes.Get("EffectFX"):FireAllClients({
				kind = "Impact",
				position = hitPos,
				color = palette.shot,
			})
			break
		end

		if not worldHit then
			fireTracer(tracerStart, segStart + dir * 240, palette.shot, tracerThickness, shooterUid)
			break
		end

		local hitPart = worldHit.Instance
		local hitPos = worldHit.Position

		local hitRec = TankManager.GetRecordFromPart(hitPart)
		if hitRec then
			if hitRec == rec or hitRec.team == rec.team then
				segStart = hitPos + dir * 1.5
				tracerStart = segStart
				continue
			else
				local visualFrom = if (hitPos - rayOrigin).Magnitude < (visualOrigin - rayOrigin).Magnitude then segStart else tracerStart
				fireTracer(visualFrom, hitPos, palette.shot, tracerThickness, shooterUid)
				local kbDir = (dir + Vector3.new(0, 0.2, 0)).Unit
				TankManager.DamageTank(hitRec, finalDamage, rec, hitPos, kbDir * derived.knockback)
				Remotes.Get("EffectFX"):FireAllClients({
					kind = "Impact",
					position = hitPos,
					color = palette.shot,
				})
				break
			end
		end

		local visualFrom = if (hitPos - rayOrigin).Magnitude < (visualOrigin - rayOrigin).Magnitude then segStart else tracerStart
		fireTracer(visualFrom, hitPos, palette.shot, tracerThickness, shooterUid)

		local isDestructible = hitPart:GetAttribute("Destructible") == true

		if isDestructible then
			ArenaManager.CarveImpact(hitPos, carveRadius, hitPart, dir)
			if pierceLeft > 0 then
				pierceLeft -= 1
				segStart = hitPos + dir * 2.4
				tracerStart = segStart
				continue
			end
		else
			Remotes.Get("EffectFX"):FireAllClients({
				kind = "Impact",
				position = hitPos,
				color = Color3.fromRGB(220, 210, 195),
			})
		end

		break
	end
end

local function spawnProjectile(rec: TankManager.PlayerRecord, origin: Vector3, direction: Vector3, derived: any, finalDamage: number)
	local tDef = derived.turret
	local rad = math.clamp(derived.bulletRadius * 0.55, 0.35, 0.8)
	local vel = (direction.Unit + Vector3.new(0, 0.38, 0)).Unit * tDef.speed

	local p = Instance.new("Part")
	p.Name = "GrenadeRound"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(rad * 1.5, rad * 1.5, rad * 1.5)
	p.CFrame = CFrame.new(origin)
	p.Color = Color3.fromRGB(72, 76, 64)
	p.Material = Enum.Material.Metal
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = true
	p.Parent = projectilesFolder

	table.insert(activeProjectiles, {
		part = p,
		owner = rec,
		position = origin,
		startPos = origin,
		velocity = vel,
		radius = rad,
		carveRadius = getCarveRadius(tDef, rad),
		damage = finalDamage,
		knockback = derived.knockback,
		gravity = tDef.gravity,
		splashRadius = tDef.splashRadius,
		life = 3.5,
	})
end

function CombatManager.FireFromRecord(
	rec: TankManager.PlayerRecord,
	aimPos: Vector3,
	clientRayOrigin: Vector3?,
	clientRayDir: Vector3?,
	clientFocusAlpha: number?
)
	if not rec.alive or not rec.tank then
		return
	end
	if rec.tank.model:GetAttribute("GigaLaunched") == true then
		return
	end
	if typeof(aimPos) ~= "Vector3" then
		return
	end

	local derived = TankConfig.ComputeDerived(rec.loadout)
	local tDef = derived.turret
	local styleDef = derived.aimStyle
	local now = os.clock()
	if now - rec.lastFireTime < derived.cooldown * 0.88 then
		return
	end
	rec.lastFireTime = now

	local localAim = rec.tank.chassis.CFrame:PointToObjectSpace(aimPos)
	rec.turretYaw = math.atan2(-localAim.X, -localAim.Z)

	local chassisPos = rec.tank.chassis.Position
	local turretCenter = (rec.tank.chassis.CFrame * CFrame.new(0, rec.tank.turretBaseY + 0.55, 0)).Position

	-- Compute Aim Style damage bonus & Focus spread
	local styleDamageMult = styleDef.damageMult or 1.0
	local extraSpreadDeg = 0
	if styleDef.id == "Focus" then
		local v = rec.tank.chassis.AssemblyLinearVelocity
		local horizSpeed = Vector3.new(v.X, 0, v.Z).Magnitude
		local isAirborne = math.abs(v.Y) > 4.0
		local focusAlpha = if typeof(clientFocusAlpha) == "number" then math.clamp(clientFocusAlpha, 0, 1) else 0
		if isAirborne then
			focusAlpha = 0
		elseif horizSpeed > 10 then
			focusAlpha = math.min(focusAlpha, 0.2)
		elseif horizSpeed > 6.5 then
			focusAlpha = math.min(focusAlpha, 0.55)
		end
		styleDamageMult = 1.0 + (styleDef.damageMult - 1.0) * focusAlpha
		extraSpreadDeg = (1.0 - focusAlpha) * (styleDef.maxMoveSpreadDeg or 6.5)
	end

	local finalDamage = if tDef.oneShot then 9999 else derived.damage * styleDamageMult

	local useCrosshairRay = typeof(clientRayOrigin) == "Vector3"
		and typeof(clientRayDir) == "Vector3"
		and clientRayDir.Magnitude > 0.1
		and (clientRayOrigin - chassisPos).Magnitude <= 38

	for _, muzzle in ipairs(rec.tank.muzzles) do
		local muzzleCF = computeServerMuzzleCFrame(rec, muzzle)
		local muzzlePos = muzzleCF.Position

		local rayOrigin: Vector3
		local baseDir: Vector3
		if useCrosshairRay and clientRayOrigin and clientRayDir then
			rayOrigin = clientRayOrigin
			baseDir = clientRayDir.Unit
		else
			rayOrigin = turretCenter
			local centerDiff = aimPos - turretCenter
			baseDir = if centerDiff.Magnitude > 0.5 then centerDiff.Unit else muzzleCF.LookVector
		end

		Remotes.Get("EffectFX"):FireAllClients({
			kind = "MuzzleFlash",
			position = muzzlePos,
			color = Color3.fromRGB(255, 206, 128),
			shooterUserId = rec.player and rec.player.UserId or nil,
		})

		if tDef.pierceAll then
			local shotDir = if extraSpreadDeg > 0.05 then applySpread(baseDir, extraSpreadDeg) else baseDir
			fireGigaSniper(rec, rayOrigin, muzzlePos, shotDir, derived)
		elseif tDef.isHitscan then
			local pellets = tDef.pellets or 1
			local spreadDeg = (tDef.spreadDeg or 0) + extraSpreadDeg
			for _ = 1, pellets do
				local shotDir = applySpread(baseDir, spreadDeg)
				fireHitscan(rec, rayOrigin, muzzlePos, shotDir, derived, finalDamage)
			end
		else
			local shotDir = if extraSpreadDeg > 0.05 then applySpread(baseDir, extraSpreadDeg) else baseDir
			local projOrigin = if (aimPos - turretCenter).Magnitude < (muzzlePos - turretCenter).Magnitude then turretCenter + shotDir * 2.2 else muzzlePos
			spawnProjectile(rec, projOrigin, shotDir, derived, finalDamage)
		end
	end
end

-- Air-Slam (instant aerial teleport drop) & Ground Melee Strike
local function handleMeleeAction(player: Player, mode: any, arg1: any, arg2: any, arg3: any)
	local rec = TankManager.GetRecord(player)
	if not rec or not rec.alive or not rec.tank then
		return
	end
	if rec.tank.model:GetAttribute("GigaLaunched") == true then
		return
	end
	if typeof(mode) ~= "string" then
		return
	end

	local now = os.clock()
	local palette = TankConfig.TEAM_COLORS[rec.team] or TankConfig.TEAM_COLORS.Blue
	local chassis = rec.tank.chassis

	if mode == "AirSlam" then
		if now - rec.lastAirSlamTime < 2.75 then
			return
		end
		if typeof(arg1) ~= "Vector3" or typeof(arg2) ~= "Vector3" or typeof(arg3) ~= "number" then
			return
		end
		local airOrigin: Vector3 = arg1
		local landPos: Vector3 = arg2
		local dropHeight = math.clamp(arg3, 6, 65)

		-- Sanity check proximity to player's live/just-teleported chassis
		local horizDiff = Vector3.new(landPos.X - chassis.Position.X, 0, landPos.Z - chassis.Position.Z).Magnitude
		if horizDiff > 18 or (airOrigin - landPos).Magnitude > 145 then
			return
		end

		rec.lastAirSlamTime = now
		rec.lastMeleeTime = now

		local slamRadius = 15
		local slamDamage = math.clamp(55 + dropHeight * 2.2, 55, 130)

		-- Carve nearby destructible wall blocks on impact
		ArenaManager.CarveImpact(landPos + Vector3.new(0, 1.5, 0), 6.5, nil, Vector3.new(0, -1, 0))

		-- Damage & launch every enemy in the slam radius
		for _, targetRec in ipairs(TankManager.GetAllRecords()) do
			if targetRec ~= rec and targetRec.alive and targetRec.tank and targetRec.team ~= rec.team then
				local targetPos = targetRec.tank.chassis.Position
				local diff = targetPos - landPos
				local dist = diff.Magnitude
				if dist <= slamRadius + 2.5 then
					local falloff = math.clamp(1 - (dist / (slamRadius + 2.5)) * 0.45, 0.45, 1.0)
					local flatOut = Vector3.new(diff.X, 0, diff.Z)
					local pushDir = if flatOut.Magnitude > 0.1 then (flatOut.Unit + Vector3.new(0, 0.65, 0)).Unit else Vector3.new(0, 1, 0)
					TankManager.DamageTank(
						targetRec,
						slamDamage * falloff,
						rec,
						targetPos,
						pushDir * (54 * falloff)
					)
				end
			end
		end

		Remotes.Get("EffectFX"):FireAllClients({
			kind = "AirSlam",
			position = landPos,
			airOrigin = airOrigin,
			radius = slamRadius,
			color = palette.primary,
		})
	elseif mode == "Strike" then
		if now - rec.lastMeleeTime < 0.55 then
			return
		end
		rec.lastMeleeTime = now

		local lookDir = if typeof(arg3) == "Vector3" and arg3.Magnitude > 0.1 then arg3.Unit else CFrame.Angles(0, rec.turretYaw, 0).LookVector
		local myPos = chassis.Position + Vector3.new(0, 1.5, 0)

		for _, targetRec in ipairs(TankManager.GetAllRecords()) do
			if targetRec ~= rec and targetRec.alive and targetRec.tank and targetRec.team ~= rec.team then
				local targetPos = targetRec.tank.chassis.Position + Vector3.new(0, 1.5, 0)
				local diff = targetPos - myPos
				local dist = diff.Magnitude
				if dist <= 8.5 then
					local dirTo = if dist > 0.05 then diff.Unit else lookDir
					if dist <= 4.0 or dirTo:Dot(lookDir) >= 0.25 then
						TankManager.DamageTank(
							targetRec,
							48,
							rec,
							targetPos,
							(dirTo + Vector3.new(0, 0.28, 0)).Unit * 34
						)
						Remotes.Get("EffectFX"):FireAllClients({
							kind = "Impact",
							position = targetPos,
							color = palette.shot,
						})
					end
				end
			end
		end
	end
end

function CombatManager.Init()
	projectilesFolder = Instance.new("Folder")
	projectilesFolder.Name = "TankyProjectiles"
	projectilesFolder.Parent = workspace

	Remotes.Get("Fire").OnServerEvent:Connect(function(player, aimPos, clientOrigin, clientDir, clientFocusAlpha)
		local rec = TankManager.GetRecord(player)
		if not rec then
			return
		end
		CombatManager.FireFromRecord(rec, aimPos, clientOrigin, clientDir, clientFocusAlpha)
	end)

	Remotes.Get("MeleeAction").OnServerEvent:Connect(handleMeleeAction)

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

				local targetRec = TankManager.GetRecordFromPart(hitPart)
				if targetRec and targetRec.team ~= proj.owner.team then
					local kbDir = (proj.velocity.Unit + Vector3.new(0, 0.25, 0)).Unit
					TankManager.DamageTank(targetRec, proj.damage, proj.owner, hitPos, kbDir * proj.knockback)
					if proj.splashRadius > 0 then
						explodeSplash(proj.owner, hitPos, proj.splashRadius, proj.damage, proj.knockback, Color3.fromRGB(255, 148, 64))
					end
					proj.part:Destroy()
					table.remove(activeProjectiles, i)
					continue
				end

				local isDestructible = hitPart:GetAttribute("Destructible") == true
				if isDestructible then
					ArenaManager.CarveImpact(hitPos, proj.carveRadius, hitPart, proj.velocity.Unit)
				end

				if proj.splashRadius > 0 then
					explodeSplash(proj.owner, hitPos, proj.splashRadius, proj.damage, proj.knockback, Color3.fromRGB(255, 148, 64))
				else
					Remotes.Get("EffectFX"):FireAllClients({
						kind = "Impact",
						position = hitPos,
						color = Color3.fromRGB(220, 200, 170),
					})
				end

				proj.part:Destroy()
				table.remove(activeProjectiles, i)
				continue
			end

			proj.position = nextPos
			proj.part.CFrame = CFrame.new(nextPos)
		end
	end)
end

return CombatManager
