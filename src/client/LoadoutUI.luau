--!strict
-- LoadoutUI.luau: Trade-off HUD & Modular Gun Builder — unified Points budget (0 / -cost / +bonus), Fire Mode + Barrel + 5 Aim Styles (incl. Blink trail) + explicit +X/-Y stats, and [J] Admin.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TankConfig = require(Shared.TankConfig)
local Remotes = require(Shared.Remotes)

local TankCamera = require(script.Parent.TankCamera)
local TankController = require(script.Parent.TankController)

local LoadoutUI = {}

local localPlayer = Players.LocalPlayer
local playerState = {
	team = "Blue",
	loadout = TankConfig.GetDefaultLoadout(),
	level = 1,
	xp = 0,
	xpNeeded = 100,
	hp = 100,
	maxHP = 100,
	alive = true,
}

local draftLoadout: TankConfig.Loadout = TankConfig.GetDefaultLoadout()
local drawerOpen = false
local adminOpen = false
local hitMarkerUntil = 0

-- UI references
local screenGui: ScreenGui
local blueScoreLbl: TextLabel
local redScoreLbl: TextLabel
local timerLbl: TextLabel
local hpFill: Frame
local hpText: TextLabel
local slamPill: Frame
local slamFill: Frame
local slamText: TextLabel
local levelLbl: TextLabel
local xpFill: Frame
local sweepTrack: Frame
local blinkTrailLine: Frame
local crosshairFrame: Frame
local chTop: Frame
local chBottom: Frame
local chLeft: Frame
local chRight: Frame
local reloadTrack: Frame
local reloadFill: Frame
local toastLbl: TextLabel
local drawerFrame: Frame
local pointsBannerLbl: TextLabel
local fireModeDescLbl: TextLabel
local barrelDescLbl: TextLabel
local aimStyleDescLbl: TextLabel
local adminFrame: Frame? = nil
local adminStatusLbl: TextLabel? = nil
local adminModeBtn: TextButton? = nil
local adminSpeedLbl: TextButton? = nil
local adminCamDebugBtn: TextButton? = nil

local fireModeButtons: { [string]: TextButton } = {}
local barrelButtons: { [string]: TextButton } = {}
local aimStyleButtons: { [string]: TextButton } = {}
local statValueLabels: { [string]: TextLabel } = {}
local statBarFills: { [string]: Frame } = {}

local function isLocalAdmin(): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and localPlayer.UserId == game.CreatorId then
		return true
	end
	return false
end

local function cloneLoadout(src: TankConfig.Loadout): TankConfig.Loadout
	return TankConfig.SanitizeLoadout({
		fireMode = src.fireMode,
		barrel = src.barrel,
		aimStyle = src.aimStyle,
		stats = {
			Power = src.stats.Power,
			RapidFire = src.stats.RapidFire,
			Plating = src.stats.Plating,
			Agility = src.stats.Agility,
			Impact = src.stats.Impact,
			Caliber = src.stats.Caliber,
		},
	})
end

local function makeCorner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function makeStroke(parent: Instance, color: Color3, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1
	s.Transparency = 0.25
	s.Parent = parent
end

local function buttonTint(active: boolean, cost: number): Color3
	if active then
		if cost < 0 then
			return Color3.fromRGB(168, 124, 48) -- warm amber active for +Points trade-offs
		elseif cost > 0 then
			return Color3.fromRGB(64, 118, 166) -- crisp blue active for paid upgrades
		end
		return Color3.fromRGB(74, 108, 142)
	end
	if cost < 0 then
		return Color3.fromRGB(40, 36, 28)
	end
	return Color3.fromRGB(30, 33, 38)
end

local function refreshDrawerVisuals()
	for id, btn in pairs(fireModeButtons) do
		local def = TankConfig.FIRE_MODES[id]
		btn.BackgroundColor3 = buttonTint(draftLoadout.fireMode == id, def.cost)
	end
	for id, btn in pairs(barrelButtons) do
		local def = TankConfig.BARRELS[id]
		btn.BackgroundColor3 = buttonTint(draftLoadout.barrel == id, def.cost)
	end
	for id, btn in pairs(aimStyleButtons) do
		local def = TankConfig.AIM_STYLES[id]
		btn.BackgroundColor3 = buttonTint(draftLoadout.aimStyle == id, def.cost)
	end

	local fmDef = TankConfig.FIRE_MODES[draftLoadout.fireMode] or TankConfig.FIRE_MODES.Auto
	local barDef = TankConfig.BARRELS[draftLoadout.barrel] or TankConfig.BARRELS.Standard
	local aimDef = TankConfig.AIM_STYLES[draftLoadout.aimStyle] or TankConfig.AIM_STYLES.Center

	if fireModeDescLbl then
		fireModeDescLbl.Text = fmDef.desc
	end
	if barrelDescLbl then
		barrelDescLbl.Text = barDef.desc
	end
	if aimStyleDescLbl then
		aimStyleDescLbl.Text = aimDef.desc
	end

	local pts = TankConfig.GetPointsBreakdown(draftLoadout)
	pointsBannerLbl.Text = string.format("POINTS: %d left  (Budget %d)", pts.remaining, pts.totalBudget)
	if pts.remaining > 0 then
		pointsBannerLbl.TextColor3 = Color3.fromRGB(124, 224, 162)
	else
		pointsBannerLbl.TextColor3 = Color3.fromRGB(234, 206, 128)
	end

	for _, entry in ipairs(TankConfig.STAT_ORDER) do
		local v = (draftLoadout.stats :: any)[entry.id] or 0
		if statValueLabels[entry.id] then
			statValueLabels[entry.id].Text = tostring(v)
		end
		if statBarFills[entry.id] then
			statBarFills[entry.id].Size = UDim2.fromScale(v / TankConfig.STAT_MAX, 1)
		end
	end
end

local function pushLiveLoadout()
	draftLoadout = TankConfig.SanitizeLoadout(draftLoadout)
	refreshDrawerVisuals()
	Remotes.Get("UpdateLoadout"):FireServer(draftLoadout)
end

local function syncOverlayLock()
	local anyOpen = drawerOpen or adminOpen
	TankCamera.SetOverlayOpen(anyOpen)
	crosshairFrame.Visible = (not anyOpen) and TankCamera.IsMouseLocked()
end

local function setDrawerOpen(open: boolean)
	drawerOpen = open
	if open and adminOpen then
		adminOpen = false
		if adminFrame then
			adminFrame.Visible = false
		end
	end
	drawerFrame.Visible = open
	if open then
		draftLoadout = cloneLoadout(playerState.loadout)
		refreshDrawerVisuals()
	end
	syncOverlayLock()
end

local function setAdminOpen(open: boolean)
	if not adminFrame then
		return
	end
	adminOpen = open
	if open and drawerOpen then
		drawerOpen = false
		drawerFrame.Visible = false
	end
	adminFrame.Visible = open
	syncOverlayLock()
end

function LoadoutUI.ShowToast(text: string, color: Color3?)
	toastLbl.Text = text
	toastLbl.TextColor3 = color or Color3.fromRGB(255, 224, 96)
	toastLbl.Visible = true
	task.delay(2.4, function()
		if toastLbl.Text == text then
			toastLbl.Visible = false
		end
	end)
end

function LoadoutUI.FlashHitMarker()
	hitMarkerUntil = os.clock() + 0.13
end

function LoadoutUI.ApplyServerState(data: any)
	playerState = data
	TankController.SetLoadout(data.loadout)

	local hpRatio = math.clamp(data.hp / math.max(1, data.maxHP), 0, 1)
	hpFill.Size = UDim2.fromScale(hpRatio, 1)
	hpText.Text = string.format("%d / %d HP", math.max(0, math.round(data.hp)), math.round(data.maxHP))

	levelLbl.Text = string.format("LVL %d", data.level)
	xpFill.Size = UDim2.fromScale(math.clamp(data.xp / math.max(1, data.xpNeeded), 0, 1), 1)
end

function LoadoutUI.UpdateHUD()
	local bScore = ReplicatedStorage:GetAttribute("BlueScore") or 0
	local rScore = ReplicatedStorage:GetAttribute("RedScore") or 0
	blueScoreLbl.Text = tostring(bScore)
	redScoreLbl.Text = tostring(rScore)

	local rem = ReplicatedStorage:GetAttribute("ArenaResetTimer") :: number? or 300
	local mins = math.floor(rem / 60)
	local secs = rem % 60
	timerLbl.Text = string.format("%d:%02d", mins, secs)

	local anyOpen = drawerOpen or adminOpen
	local showCrosshair = (not anyOpen) and TankCamera.IsMouseLocked()
	local aim = TankController.GetAimUIState()

	crosshairFrame.Visible = showCrosshair
	crosshairFrame.Position = UDim2.new(aim.nx, -12, aim.ny, -12)

	sweepTrack.Visible = showCrosshair and (aim.style == "Sweep")

	-- Blink flash trail connecting old -> new crosshair spot so your eyes lock onto it instantly!
	if showCrosshair and aim.style == "Blink" and aim.blinkFlashAlpha > 0.02 then
		local cam = workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		local p0 = Vector2.new(aim.prevBlinkX * vp.X, aim.prevBlinkY * vp.Y)
		local p1 = Vector2.new(aim.nx * vp.X, aim.ny * vp.Y)
		local diff = p1 - p0
		local len = diff.Magnitude
		if len > 4 then
			local mid = (p0 + p1) * 0.5
			blinkTrailLine.Position = UDim2.fromOffset(mid.X, mid.Y)
			blinkTrailLine.Size = UDim2.fromOffset(len, 2)
			blinkTrailLine.Rotation = math.deg(math.atan2(diff.Y, diff.X))
			blinkTrailLine.BackgroundTransparency = 1 - aim.blinkFlashAlpha * 0.85
			blinkTrailLine.Visible = true
		else
			blinkTrailLine.Visible = false
		end
	else
		blinkTrailLine.Visible = false
	end

	-- Dynamic crosshair gap (Focus shrinks when steady, expands when moving/airborne)
	local gap = 5
	if aim.style == "Focus" then
		gap = math.round(2 + (1 - aim.focusAlpha) * 18)
	end
	chTop.Position = UDim2.fromOffset(11, 11 - gap - 7)
	chBottom.Position = UDim2.fromOffset(11, 13 + gap)
	chLeft.Position = UDim2.fromOffset(11 - gap - 7, 11)
	chRight.Position = UDim2.fromOffset(13 + gap, 11)

	local chColor = Color3.new(1, 1, 1)
	if os.clock() < hitMarkerUntil then
		chColor = Color3.fromRGB(255, 86, 86)
	elseif aim.style == "Focus" and aim.focusAlpha >= 0.90 then
		chColor = Color3.fromRGB(116, 232, 212)
	elseif aim.style == "Sweep" then
		chColor = Color3.fromRGB(244, 214, 126)
	elseif aim.style == "Blink" then
		chColor = Color3.fromRGB(255, 168, 224)
	elseif aim.style == "RightOffset" then
		chColor = Color3.fromRGB(186, 216, 248)
	end
	chTop.BackgroundColor3 = chColor
	chBottom.BackgroundColor3 = chColor
	chLeft.BackgroundColor3 = chColor
	chRight.BackgroundColor3 = chColor

	local prog = TankController.GetReloadProgress()
	if prog < 0.995 then
		reloadTrack.Visible = true
		reloadFill.Size = UDim2.fromScale(1, prog)
	else
		reloadTrack.Visible = false
	end

	slamFill.Size = UDim2.fromScale(aim.airSlamProgress, 1)
	if aim.isAirborneHigh and aim.airSlamReady then
		slamText.Text = "[F] AIR SLAM!"
		slamFill.BackgroundColor3 = Color3.fromRGB(228, 162, 62)
	elseif aim.airSlamReady then
		slamText.Text = "[F] SLAM READY"
		slamFill.BackgroundColor3 = Color3.fromRGB(64, 94, 124)
	else
		slamText.Text = "[F] RECHARGING"
		slamFill.BackgroundColor3 = Color3.fromRGB(54, 58, 66)
	end

	if adminStatusLbl and adminModeBtn then
		local botCount = ReplicatedStorage:GetAttribute("BotCount") :: number? or 0
		local mode = ReplicatedStorage:GetAttribute("BotAIMode") :: string? or "Active"
		adminStatusLbl.Text = string.format("Bots: %d  |  Mode: %s", botCount, mode)
		adminModeBtn.Text = if mode == "Active" then "Switch AI -> Dummy" else "Switch AI -> Active"
	end
	if adminSpeedLbl then
		local mult = (ReplicatedStorage:GetAttribute("GlobalSpeedMult") :: number?) or 1.0
		adminSpeedLbl.Text = string.format("Speed: %.2fx", mult)
	end
	if adminCamDebugBtn then
		local dbg = TankCamera.GetThirdPersonDebug()
		adminCamDebugBtn.Text = if dbg then "Camera: 3P Debug (Scroll)" else "Camera: 1P Only"
		adminCamDebugBtn.BackgroundColor3 = if dbg then Color3.fromRGB(118, 86, 174) else Color3.fromRGB(58, 96, 128)
	end
end

function LoadoutUI.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TradeOffHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.Parent = playerGui

	-- 1. TOP SCORE + TIMER
	local topBar = Instance.new("Frame")
	topBar.Size = UDim2.fromOffset(250, 38)
	topBar.Position = UDim2.new(0.5, -125, 0, 14)
	topBar.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	topBar.BackgroundTransparency = 0.14
	topBar.BorderSizePixel = 0
	topBar.Parent = screenGui
	makeCorner(topBar, 6)
	makeStroke(topBar, Color3.fromRGB(70, 76, 84))

	blueScoreLbl = Instance.new("TextLabel")
	blueScoreLbl.Size = UDim2.new(0.3, 0, 1, 0)
	blueScoreLbl.BackgroundTransparency = 1
	blueScoreLbl.Text = "0"
	blueScoreLbl.TextColor3 = Color3.fromRGB(122, 168, 212)
	blueScoreLbl.Font = Enum.Font.GothamBlack
	blueScoreLbl.TextSize = 19
	blueScoreLbl.Parent = topBar

	timerLbl = Instance.new("TextLabel")
	timerLbl.Size = UDim2.new(0.4, 0, 1, 0)
	timerLbl.Position = UDim2.fromScale(0.3, 0)
	timerLbl.BackgroundTransparency = 1
	timerLbl.Text = "5:00"
	timerLbl.TextColor3 = Color3.fromRGB(220, 224, 230)
	timerLbl.Font = Enum.Font.GothamBold
	timerLbl.TextSize = 15
	timerLbl.Parent = topBar

	redScoreLbl = Instance.new("TextLabel")
	redScoreLbl.Size = UDim2.new(0.3, 0, 1, 0)
	redScoreLbl.Position = UDim2.fromScale(0.7, 0)
	redScoreLbl.BackgroundTransparency = 1
	redScoreLbl.Text = "0"
	redScoreLbl.TextColor3 = Color3.fromRGB(208, 108, 106)
	redScoreLbl.Font = Enum.Font.GothamBlack
	redScoreLbl.TextSize = 19
	redScoreLbl.Parent = topBar

	-- 2. TOP LEFT: BUILD GUN BUTTON + LEVEL
	local topLeft = Instance.new("Frame")
	topLeft.Size = UDim2.fromOffset(172, 66)
	topLeft.Position = UDim2.fromOffset(16, 68)
	topLeft.BackgroundTransparency = 1
	topLeft.Parent = screenGui

	local openBtn = Instance.new("TextButton")
	openBtn.Size = UDim2.fromOffset(164, 32)
	openBtn.BackgroundColor3 = Color3.fromRGB(34, 38, 44)
	openBtn.Text = "[B] Build Gun"
	openBtn.TextColor3 = Color3.fromRGB(232, 236, 240)
	openBtn.Font = Enum.Font.GothamBold
	openBtn.TextSize = 13
	openBtn.BorderSizePixel = 0
	openBtn.Parent = topLeft
	makeCorner(openBtn, 6)
	makeStroke(openBtn, Color3.fromRGB(82, 88, 98))
	openBtn.MouseButton1Click:Connect(function()
		setDrawerOpen(not drawerOpen)
	end)

	levelLbl = Instance.new("TextLabel")
	levelLbl.Size = UDim2.fromOffset(164, 16)
	levelLbl.Position = UDim2.fromOffset(0, 38)
	levelLbl.BackgroundTransparency = 1
	levelLbl.Text = "LVL 1"
	levelLbl.TextXAlignment = Enum.TextXAlignment.Left
	levelLbl.TextColor3 = Color3.fromRGB(214, 218, 224)
	levelLbl.Font = Enum.Font.GothamBold
	levelLbl.TextSize = 12
	levelLbl.Parent = topLeft

	local xpBg = Instance.new("Frame")
	xpBg.Size = UDim2.fromOffset(164, 6)
	xpBg.Position = UDim2.fromOffset(0, 56)
	xpBg.BackgroundColor3 = Color3.fromRGB(24, 26, 30)
	xpBg.BorderSizePixel = 0
	xpBg.Parent = topLeft
	makeCorner(xpBg, 3)

	xpFill = Instance.new("Frame")
	xpFill.Size = UDim2.fromScale(0, 1)
	xpFill.BackgroundColor3 = Color3.fromRGB(186, 162, 104)
	xpFill.BorderSizePixel = 0
	xpFill.Parent = xpBg
	makeCorner(xpFill, 3)

	-- 3. BOTTOM HUD: COMPACT HP BAR + [F] AIR-SLAM PILL
	local bottomBox = Instance.new("Frame")
	bottomBox.Size = UDim2.fromOffset(310, 34)
	bottomBox.Position = UDim2.new(0.5, -155, 1, -50)
	bottomBox.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	bottomBox.BackgroundTransparency = 0.16
	bottomBox.BorderSizePixel = 0
	bottomBox.Parent = screenGui
	makeCorner(bottomBox, 6)
	makeStroke(bottomBox, Color3.fromRGB(70, 76, 84))

	local hpBg = Instance.new("Frame")
	hpBg.Size = UDim2.new(1, -14, 0, 20)
	hpBg.Position = UDim2.fromOffset(7, 7)
	hpBg.BackgroundColor3 = Color3.fromRGB(34, 38, 44)
	hpBg.BorderSizePixel = 0
	hpBg.Parent = bottomBox
	makeCorner(hpBg, 4)

	hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = Color3.fromRGB(72, 152, 108)
	hpFill.BorderSizePixel = 0
	hpFill.Parent = hpBg
	makeCorner(hpFill, 4)

	hpText = Instance.new("TextLabel")
	hpText.Size = UDim2.fromScale(1, 1)
	hpText.BackgroundTransparency = 1
	hpText.Text = "100 / 100 HP"
	hpText.TextColor3 = Color3.new(1, 1, 1)
	hpText.Font = Enum.Font.GothamBold
	hpText.TextSize = 12
	hpText.Parent = hpBg

	slamPill = Instance.new("Frame")
	slamPill.Size = UDim2.fromOffset(118, 34)
	slamPill.Position = UDim2.new(0.5, 165, 1, -50)
	slamPill.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	slamPill.BackgroundTransparency = 0.16
	slamPill.BorderSizePixel = 0
	slamPill.Parent = screenGui
	makeCorner(slamPill, 6)
	makeStroke(slamPill, Color3.fromRGB(70, 76, 84))

	local slamBg = Instance.new("Frame")
	slamBg.Size = UDim2.new(1, -10, 0, 20)
	slamBg.Position = UDim2.fromOffset(5, 7)
	slamBg.BackgroundColor3 = Color3.fromRGB(34, 38, 44)
	slamBg.BorderSizePixel = 0
	slamBg.Parent = slamPill
	makeCorner(slamBg, 4)

	slamFill = Instance.new("Frame")
	slamFill.Size = UDim2.fromScale(1, 1)
	slamFill.BackgroundColor3 = Color3.fromRGB(64, 94, 124)
	slamFill.BorderSizePixel = 0
	slamFill.Parent = slamBg
	makeCorner(slamFill, 4)

	slamText = Instance.new("TextLabel")
	slamText.Size = UDim2.fromScale(1, 1)
	slamText.BackgroundTransparency = 1
	slamText.Text = "[F] SLAM READY"
	slamText.TextColor3 = Color3.new(1, 1, 1)
	slamText.Font = Enum.Font.GothamBold
	slamText.TextSize = 10
	slamText.Parent = slamBg

	-- 4. DYNAMIC CROSSHAIR + SWEEP RAIL + BLINK TRAIL + RELOAD BAR
	sweepTrack = Instance.new("Frame")
	sweepTrack.Name = "SweepRail"
	sweepTrack.AnchorPoint = Vector2.new(0.5, 0.5)
	sweepTrack.Position = UDim2.fromScale(0.5, 0.5)
	sweepTrack.Size = UDim2.new(0.40, 0, 0, 2)
	sweepTrack.BackgroundColor3 = Color3.fromRGB(244, 214, 126)
	sweepTrack.BackgroundTransparency = 0.72
	sweepTrack.BorderSizePixel = 0
	sweepTrack.Visible = false
	sweepTrack.Parent = screenGui

	blinkTrailLine = Instance.new("Frame")
	blinkTrailLine.Name = "BlinkTrail"
	blinkTrailLine.AnchorPoint = Vector2.new(0.5, 0.5)
	blinkTrailLine.BackgroundColor3 = Color3.fromRGB(255, 168, 224)
	blinkTrailLine.BorderSizePixel = 0
	blinkTrailLine.Visible = false
	blinkTrailLine.Parent = screenGui

	crosshairFrame = Instance.new("Frame")
	crosshairFrame.Size = UDim2.fromOffset(24, 24)
	crosshairFrame.Position = UDim2.new(0.5, -12, 0.5, -12)
	crosshairFrame.BackgroundTransparency = 1
	crosshairFrame.Parent = screenGui

	local function makeTick(size: UDim2, pos: UDim2): Frame
		local f = Instance.new("Frame")
		f.Size = size
		f.Position = pos
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.BorderSizePixel = 0
		f.Parent = crosshairFrame
		return f
	end

	chTop = makeTick(UDim2.fromOffset(2, 7), UDim2.fromOffset(11, 0))
	chBottom = makeTick(UDim2.fromOffset(2, 7), UDim2.fromOffset(11, 17))
	chLeft = makeTick(UDim2.fromOffset(7, 2), UDim2.fromOffset(0, 11))
	chRight = makeTick(UDim2.fromOffset(7, 2), UDim2.fromOffset(17, 11))

	reloadTrack = Instance.new("Frame")
	reloadTrack.Name = "CrosshairReload"
	reloadTrack.Size = UDim2.fromOffset(3, 24)
	reloadTrack.Position = UDim2.fromOffset(30, 0)
	reloadTrack.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	reloadTrack.BackgroundTransparency = 0.25
	reloadTrack.BorderSizePixel = 0
	reloadTrack.Visible = false
	reloadTrack.Parent = crosshairFrame
	makeCorner(reloadTrack, 2)

	reloadFill = Instance.new("Frame")
	reloadFill.Name = "ReloadFill"
	reloadFill.AnchorPoint = Vector2.new(0, 1)
	reloadFill.Position = UDim2.fromScale(0, 1)
	reloadFill.Size = UDim2.fromScale(1, 0)
	reloadFill.BackgroundColor3 = Color3.fromRGB(228, 216, 178)
	reloadFill.BorderSizePixel = 0
	reloadFill.Parent = reloadTrack
	makeCorner(reloadFill, 2)

	-- 5. TOAST BANNER
	toastLbl = Instance.new("TextLabel")
	toastLbl.Size = UDim2.fromOffset(360, 36)
	toastLbl.Position = UDim2.new(0.5, -180, 0, 68)
	toastLbl.BackgroundColor3 = Color3.fromRGB(22, 26, 36)
	toastLbl.BackgroundTransparency = 0.2
	toastLbl.Text = ""
	toastLbl.TextColor3 = Color3.fromRGB(255, 224, 96)
	toastLbl.Font = Enum.Font.GothamBlack
	toastLbl.TextSize = 18
	toastLbl.Visible = false
	toastLbl.Parent = screenGui
	makeCorner(toastLbl, 8)

	-- 6. TRADE-OFF MODULAR GUN BUILDER ([B])
	drawerFrame = Instance.new("Frame")
	drawerFrame.Size = UDim2.fromOffset(500, 560)
	drawerFrame.Position = UDim2.new(0.5, -250, 0.5, -280)
	drawerFrame.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	drawerFrame.BackgroundTransparency = 0.04
	drawerFrame.BorderSizePixel = 0
	drawerFrame.Visible = false
	drawerFrame.Parent = screenGui
	makeCorner(drawerFrame, 8)
	makeStroke(drawerFrame, Color3.fromRGB(76, 82, 92), 1.5)

	local header = Instance.new("TextLabel")
	header.Size = UDim2.new(0.56, 0, 0, 32)
	header.Position = UDim2.fromOffset(14, 10)
	header.BackgroundTransparency = 1
	header.Text = "TRADE-OFF · BUILD YOUR GUN"
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextColor3 = Color3.fromRGB(234, 236, 240)
	header.Font = Enum.Font.GothamBlack
	header.TextSize = 14
	header.Parent = drawerFrame

	pointsBannerLbl = Instance.new("TextLabel")
	pointsBannerLbl.Size = UDim2.new(0.42, -14, 0, 32)
	pointsBannerLbl.Position = UDim2.new(0.58, 0, 0, 10)
	pointsBannerLbl.BackgroundTransparency = 1
	pointsBannerLbl.Text = "POINTS: 3 left (Budget 12)"
	pointsBannerLbl.TextXAlignment = Enum.TextXAlignment.Right
	pointsBannerLbl.TextColor3 = Color3.fromRGB(124, 224, 162)
	pointsBannerLbl.Font = Enum.Font.GothamBold
	pointsBannerLbl.TextSize = 13
	pointsBannerLbl.Parent = drawerFrame

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -24, 1, -104)
	scroll.Position = UDim2.fromOffset(12, 46)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.CanvasSize = UDim2.fromOffset(0, 820)
	scroll.ScrollBarThickness = 5
	scroll.Parent = drawerFrame

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 7)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	local function addSectionTitle(title: string, order: number)
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, 0, 0, 18)
		lbl.BackgroundTransparency = 1
		lbl.Text = title
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = Color3.fromRGB(165, 180, 205)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 11
		lbl.LayoutOrder = order
		lbl.Parent = scroll
		return lbl
	end

	local function addDescLabel(order: number): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -8, 0, 24)
		lbl.BackgroundTransparency = 1
		lbl.Text = ""
		lbl.TextWrapped = true
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = Color3.fromRGB(178, 192, 212)
		lbl.Font = Enum.Font.Gotham
		lbl.TextSize = 11
		lbl.LayoutOrder = order
		lbl.Parent = scroll
		return lbl
	end

	local function addButtonGrid(items: { { id: string, label: string } }, cols: number, order: number, store: { [string]: TextButton }, onPick: (string) -> ())
		local rows = math.ceil(#items / cols)
		local gridHolder = Instance.new("Frame")
		gridHolder.Size = UDim2.new(1, -6, 0, rows * 34 + (rows - 1) * 5)
		gridHolder.BackgroundTransparency = 1
		gridHolder.LayoutOrder = order
		gridHolder.Parent = scroll

		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.new(1 / cols, -5, 0, 32)
		grid.CellPadding = UDim2.fromOffset(5, 5)
		grid.Parent = gridHolder

		for _, item in ipairs(items) do
			local btn = Instance.new("TextButton")
			btn.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
			btn.Text = item.label
			btn.TextColor3 = Color3.new(1, 1, 1)
			btn.Font = Enum.Font.GothamMedium
			btn.TextSize = 11
			btn.BorderSizePixel = 0
			btn.Parent = gridHolder
			makeCorner(btn, 6)
			btn.MouseButton1Click:Connect(function()
				onPick(item.id)
				pushLiveLoadout()
			end)
			store[item.id] = btn
		end
	end

	-- FIRE MODE
	addSectionTitle("FIRE MODE  (0 free · -cost · +bonus points)", 1)
	local fmItems = {}
	for _, id in ipairs(TankConfig.FIRE_MODE_ORDER) do
		local def = TankConfig.FIRE_MODES[id]
		table.insert(fmItems, { id = id, label = string.format("%s · %s", def.label, TankConfig.FormatCostTag(def.cost)) })
	end
	addButtonGrid(fmItems, 3, 2, fireModeButtons, function(id)
		draftLoadout.fireMode = id
	end)
	fireModeDescLbl = addDescLabel(3)

	-- BARREL
	addSectionTitle("BARREL  (special traits & handicaps)", 4)
	local barItems = {}
	for _, id in ipairs(TankConfig.BARREL_ORDER) do
		local def = TankConfig.BARRELS[id]
		table.insert(barItems, { id = id, label = string.format("%s · %s", def.label, TankConfig.FormatCostTag(def.cost)) })
	end
	addButtonGrid(barItems, 3, 5, barrelButtons, function(id)
		draftLoadout.barrel = id
	end)
	barrelDescLbl = addDescLabel(6)

	-- AIM STYLE
	addSectionTitle("AIM STYLE  (harder aim = more Points!)", 7)
	local aimItems = {}
	for _, id in ipairs(TankConfig.AIM_STYLE_ORDER) do
		local def = TankConfig.AIM_STYLES[id]
		table.insert(aimItems, { id = id, label = string.format("%s · %s", def.label, TankConfig.FormatCostTag(def.cost)) })
	end
	addButtonGrid(aimItems, 3, 8, aimStyleButtons, function(id)
		draftLoadout.aimStyle = id
	end)
	aimStyleDescLbl = addDescLabel(9)

	-- TRADE-OFF STATS (+X / -Y)
	addSectionTitle("TRADE-OFF STATS  (1 pt each · every rank increases X, decreases Y)", 10)

	for idx, entry in ipairs(TankConfig.STAT_ORDER) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 38)
		row.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
		row.BorderSizePixel = 0
		row.LayoutOrder = 11 + idx
		row.Parent = scroll
		makeCorner(row, 6)

		local nameL = Instance.new("TextLabel")
		nameL.Size = UDim2.new(0.48, 0, 0, 18)
		nameL.Position = UDim2.fromOffset(8, 2)
		nameL.BackgroundTransparency = 1
		nameL.Text = entry.label
		nameL.TextXAlignment = Enum.TextXAlignment.Left
		nameL.TextColor3 = Color3.fromRGB(236, 240, 248)
		nameL.Font = Enum.Font.GothamBold
		nameL.TextSize = 12
		nameL.Parent = row

		local tradeL = Instance.new("TextLabel")
		tradeL.Size = UDim2.new(0.48, 0, 0, 16)
		tradeL.Position = UDim2.fromOffset(8, 19)
		tradeL.BackgroundTransparency = 1
		tradeL.Text = entry.tradeoff
		tradeL.TextXAlignment = Enum.TextXAlignment.Left
		tradeL.TextColor3 = Color3.fromRGB(218, 184, 114)
		tradeL.Font = Enum.Font.GothamMedium
		tradeL.TextSize = 10
		tradeL.Parent = row

		local barBg = Instance.new("Frame")
		barBg.Size = UDim2.new(0.24, 0, 0, 8)
		barBg.Position = UDim2.new(0.51, 0, 0.5, -4)
		barBg.BackgroundColor3 = Color3.fromRGB(16, 19, 26)
		barBg.BorderSizePixel = 0
		barBg.Parent = row
		makeCorner(barBg, 4)

		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = Color3.fromRGB(72, 148, 224)
		fill.BorderSizePixel = 0
		fill.Parent = barBg
		makeCorner(fill, 4)
		statBarFills[entry.id] = fill

		local minusBtn = Instance.new("TextButton")
		minusBtn.Size = UDim2.fromOffset(24, 24)
		minusBtn.Position = UDim2.new(1, -84, 0.5, -12)
		minusBtn.BackgroundColor3 = Color3.fromRGB(54, 62, 78)
		minusBtn.Text = "-"
		minusBtn.TextColor3 = Color3.new(1, 1, 1)
		minusBtn.Font = Enum.Font.GothamBold
		minusBtn.TextSize = 14
		minusBtn.BorderSizePixel = 0
		minusBtn.Parent = row
		makeCorner(minusBtn, 5)

		local valLbl = Instance.new("TextLabel")
		valLbl.Size = UDim2.fromOffset(24, 24)
		valLbl.Position = UDim2.new(1, -58, 0.5, -12)
		valLbl.BackgroundTransparency = 1
		valLbl.Text = "0"
		valLbl.TextColor3 = Color3.new(1, 1, 1)
		valLbl.Font = Enum.Font.GothamBold
		valLbl.TextSize = 13
		valLbl.Parent = row
		statValueLabels[entry.id] = valLbl

		local plusBtn = Instance.new("TextButton")
		plusBtn.Size = UDim2.fromOffset(24, 24)
		plusBtn.Position = UDim2.new(1, -32, 0.5, -12)
		plusBtn.BackgroundColor3 = Color3.fromRGB(56, 152, 245)
		plusBtn.Text = "+"
		plusBtn.TextColor3 = Color3.new(1, 1, 1)
		plusBtn.Font = Enum.Font.GothamBold
		plusBtn.TextSize = 14
		plusBtn.BorderSizePixel = 0
		plusBtn.Parent = row
		makeCorner(plusBtn, 5)

		minusBtn.MouseButton1Click:Connect(function()
			local cur = (draftLoadout.stats :: any)[entry.id] or 0
			if cur > TankConfig.STAT_MIN then
				(draftLoadout.stats :: any)[entry.id] = cur - 1
				pushLiveLoadout()
			end
		end)

		plusBtn.MouseButton1Click:Connect(function()
			local cur = (draftLoadout.stats :: any)[entry.id] or 0
			local pts = TankConfig.GetPointsBreakdown(draftLoadout)
			if cur < TankConfig.STAT_MAX and pts.remaining > 0 then
				(draftLoadout.stats :: any)[entry.id] = cur + 1
				pushLiveLoadout()
			end
		end)
	end

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.new(1, -28, 0, 38)
	closeBtn.Position = UDim2.new(0, 14, 1, -48)
	closeBtn.BackgroundColor3 = Color3.fromRGB(64, 72, 88)
	closeBtn.Text = "Close [B]"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 13
	closeBtn.BorderSizePixel = 0
	closeBtn.Parent = drawerFrame
	makeCorner(closeBtn, 8)
	closeBtn.MouseButton1Click:Connect(function()
		setDrawerOpen(false)
	end)

	-- 7. CREATOR / STUDIO ADMIN PANEL ([J])
	if isLocalAdmin() then
		local adminToggle = Instance.new("TextButton")
		adminToggle.Name = "AdminToggle"
		adminToggle.Size = UDim2.fromOffset(110, 32)
		adminToggle.Position = UDim2.new(1, -126, 0, 68)
		adminToggle.BackgroundColor3 = Color3.fromRGB(34, 38, 44)
		adminToggle.Text = "[J] Admin"
		adminToggle.TextColor3 = Color3.fromRGB(224, 194, 116)
		adminToggle.Font = Enum.Font.GothamBold
		adminToggle.TextSize = 13
		adminToggle.BorderSizePixel = 0
		adminToggle.Parent = screenGui
		makeCorner(adminToggle, 6)
		makeStroke(adminToggle, Color3.fromRGB(132, 112, 68))
		adminToggle.MouseButton1Click:Connect(function()
			setAdminOpen(not adminOpen)
		end)

		local panel = Instance.new("Frame")
		panel.Name = "AdminPanel"
		panel.Size = UDim2.fromOffset(250, 372)
		panel.Position = UDim2.new(1, -266, 0, 110)
		panel.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
		panel.BackgroundTransparency = 0.04
		panel.BorderSizePixel = 0
		panel.Visible = false
		panel.Parent = screenGui
		makeCorner(panel, 8)
		makeStroke(panel, Color3.fromRGB(92, 84, 66), 1.5)
		adminFrame = panel

		local aTitle = Instance.new("TextLabel")
		aTitle.Size = UDim2.new(1, -24, 0, 26)
		aTitle.Position = UDim2.fromOffset(12, 10)
		aTitle.BackgroundTransparency = 1
		aTitle.Text = "ADMIN SIMULATION"
		aTitle.TextXAlignment = Enum.TextXAlignment.Left
		aTitle.TextColor3 = Color3.fromRGB(255, 206, 92)
		aTitle.Font = Enum.Font.GothamBlack
		aTitle.TextSize = 14
		aTitle.Parent = panel

		local aStatus = Instance.new("TextLabel")
		aStatus.Size = UDim2.new(1, -24, 0, 18)
		aStatus.Position = UDim2.fromOffset(12, 36)
		aStatus.BackgroundTransparency = 1
		aStatus.Text = "Bots: 0  |  Mode: Active"
		aStatus.TextXAlignment = Enum.TextXAlignment.Left
		aStatus.TextColor3 = Color3.fromRGB(190, 204, 224)
		aStatus.Font = Enum.Font.GothamMedium
		aStatus.TextSize = 12
		aStatus.Parent = panel
		adminStatusLbl = aStatus

		local function addAdminBtn(text: string, y: number, color: Color3, actionName: string): TextButton
			local btn = Instance.new("TextButton")
			btn.Size = UDim2.new(1, -24, 0, 34)
			btn.Position = UDim2.fromOffset(12, y)
			btn.BackgroundColor3 = color
			btn.Text = text
			btn.TextColor3 = Color3.new(1, 1, 1)
			btn.Font = Enum.Font.GothamBold
			btn.TextSize = 13
			btn.BorderSizePixel = 0
			btn.Parent = panel
			makeCorner(btn, 7)
			btn.MouseButton1Click:Connect(function()
				Remotes.Get("AdminAction"):FireServer(actionName)
			end)
			return btn
		end

		addAdminBtn("+ Spawn Enemy Bot", 64, Color3.fromRGB(220, 72, 82), "SpawnEnemyBot")
		addAdminBtn("+ Spawn Ally Bot", 106, Color3.fromRGB(56, 152, 245), "SpawnAllyBot")
		adminModeBtn = addAdminBtn("Switch AI -> Dummy", 148, Color3.fromRGB(118, 86, 210), "ToggleBotMode")
		addAdminBtn("Clear All Bots", 190, Color3.fromRGB(82, 92, 112), "ClearBots")
		addAdminBtn("Reset Arena Walls", 232, Color3.fromRGB(48, 178, 124), "ResetWalls")

		local speedRow = Instance.new("Frame")
		speedRow.Size = UDim2.new(1, -24, 0, 34)
		speedRow.Position = UDim2.fromOffset(12, 278)
		speedRow.BackgroundTransparency = 1
		speedRow.Parent = panel

		local speedDown = Instance.new("TextButton")
		speedDown.Size = UDim2.fromOffset(44, 34)
		speedDown.BackgroundColor3 = Color3.fromRGB(64, 72, 90)
		speedDown.Text = "-"
		speedDown.TextColor3 = Color3.new(1, 1, 1)
		speedDown.Font = Enum.Font.GothamBlack
		speedDown.TextSize = 16
		speedDown.BorderSizePixel = 0
		speedDown.Parent = speedRow
		makeCorner(speedDown, 7)
		speedDown.MouseButton1Click:Connect(function()
			Remotes.Get("AdminAction"):FireServer("SpeedDown")
		end)

		local speedMid = Instance.new("TextButton")
		speedMid.Size = UDim2.new(1, -96, 1, 0)
		speedMid.Position = UDim2.fromOffset(48, 0)
		speedMid.BackgroundColor3 = Color3.fromRGB(36, 44, 60)
		speedMid.Text = "Speed: 1.00x"
		speedMid.TextColor3 = Color3.fromRGB(255, 224, 96)
		speedMid.Font = Enum.Font.GothamBold
		speedMid.TextSize = 13
		speedMid.BorderSizePixel = 0
		speedMid.Parent = speedRow
		makeCorner(speedMid, 7)
		speedMid.MouseButton1Click:Connect(function()
			Remotes.Get("AdminAction"):FireServer("SpeedReset")
		end)
		adminSpeedLbl = speedMid

		local speedUp = Instance.new("TextButton")
		speedUp.Size = UDim2.fromOffset(44, 34)
		speedUp.Position = UDim2.new(1, -44, 0, 0)
		speedUp.BackgroundColor3 = Color3.fromRGB(56, 152, 245)
		speedUp.Text = "+"
		speedUp.TextColor3 = Color3.new(1, 1, 1)
		speedUp.Font = Enum.Font.GothamBlack
		speedUp.TextSize = 16
		speedUp.BorderSizePixel = 0
		speedUp.Parent = speedRow
		makeCorner(speedUp, 7)
		speedUp.MouseButton1Click:Connect(function()
			Remotes.Get("AdminAction"):FireServer("SpeedUp")
		end)

		local camBtn = Instance.new("TextButton")
		camBtn.Name = "CamDebugToggle"
		camBtn.Size = UDim2.new(1, -24, 0, 34)
		camBtn.Position = UDim2.fromOffset(12, 322)
		camBtn.BackgroundColor3 = Color3.fromRGB(58, 96, 128)
		camBtn.Text = "Camera: 1P Only"
		camBtn.TextColor3 = Color3.new(1, 1, 1)
		camBtn.Font = Enum.Font.GothamBold
		camBtn.TextSize = 12
		camBtn.BorderSizePixel = 0
		camBtn.Parent = panel
		makeCorner(camBtn, 7)
		camBtn.MouseButton1Click:Connect(function()
			TankCamera.SetThirdPersonDebug(not TankCamera.GetThirdPersonDebug())
		end)
		adminCamDebugBtn = camBtn
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.B then
			setDrawerOpen(not drawerOpen)
		elseif input.KeyCode == Enum.KeyCode.J and adminFrame then
			setAdminOpen(not adminOpen)
		end
	end)

	refreshDrawerVisuals()
	TankCamera.SetOverlayOpen(false)
end

return LoadoutUI
