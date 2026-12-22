--!strict
-- LoadoutUI.luau: Clean English arcade HUD, [B] Loadout & 15-Statpoints builder, and [F4] Creator/Studio Admin Panel.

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

-- UI references
local screenGui: ScreenGui
local blueScoreLbl: TextLabel
local redScoreLbl: TextLabel
local timerLbl: TextLabel
local hpFill: Frame
local hpText: TextLabel
local levelLbl: TextLabel
local xpFill: Frame
local crosshairFrame: Frame
local reloadTrack: Frame
local reloadFill: Frame
local toastLbl: TextLabel
local drawerFrame: Frame
local pointsRemainingLbl: TextLabel
local adminFrame: Frame? = nil
local adminStatusLbl: TextLabel? = nil
local adminModeBtn: TextButton? = nil
local adminSpeedLbl: TextButton? = nil
local adminMouseLockBtn: TextButton? = nil
local adminEntityModeBtn: TextButton? = nil

local shapeButtons: { [string]: TextButton } = {}
local hullButtons: { [string]: TextButton } = {}
local turretButtons: { [string]: TextButton } = {}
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
	return {
		shape = src.shape,
		hull = src.hull,
		turret = src.turret,
		stats = {
			Armor = src.stats.Armor,
			Mobility = src.stats.Mobility,
			BulletSize = src.stats.BulletSize,
			Force = src.stats.Force,
			FireRate = src.stats.FireRate,
			Damage = src.stats.Damage,
		},
	}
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

local function getUsedPoints(stats: TankConfig.StatMap): number
	local sum = 0
	for _, entry in ipairs(TankConfig.STAT_ORDER) do
		sum += (stats :: any)[entry.id] or 0
	end
	return sum
end

local function refreshDrawerVisuals()
	for id, btn in pairs(shapeButtons) do
		local active = draftLoadout.shape == id
		btn.BackgroundColor3 = if active then Color3.fromRGB(74, 108, 142) else Color3.fromRGB(30, 33, 38)
	end
	for id, btn in pairs(hullButtons) do
		local active = draftLoadout.hull == id
		btn.BackgroundColor3 = if active then Color3.fromRGB(74, 108, 142) else Color3.fromRGB(30, 33, 38)
	end
	for id, btn in pairs(turretButtons) do
		local active = draftLoadout.turret == id
		btn.BackgroundColor3 = if active then Color3.fromRGB(74, 108, 142) else Color3.fromRGB(30, 33, 38)
	end

	local used = getUsedPoints(draftLoadout.stats)
	local left = TankConfig.STAT_BUDGET - used
	pointsRemainingLbl.Text = string.format("STATPOINTS LEFT: %d / %d", left, TankConfig.STAT_BUDGET)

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
	for _, child in ipairs(crosshairFrame:GetChildren()) do
		if child:IsA("Frame") then
			child.BackgroundColor3 = Color3.fromRGB(255, 92, 92)
		end
	end
	task.delay(0.12, function()
		for _, child in ipairs(crosshairFrame:GetChildren()) do
			if child:IsA("Frame") then
				child.BackgroundColor3 = Color3.new(1, 1, 1)
			end
		end
	end)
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

	-- Keep center crosshair synced with lock state (visible in first-person or locked third-person)
	local anyOpen = drawerOpen or adminOpen
	local lockedCenter = (not anyOpen) and TankCamera.IsMouseLocked()
	crosshairFrame.Visible = lockedCenter

	-- Vertical reload bar beside crosshair (shows while reloading, hides once ready)
	local prog = TankController.GetReloadProgress()
	if prog < 0.995 then
		reloadTrack.Visible = true
		reloadFill.Size = UDim2.fromScale(1, prog)
	else
		reloadTrack.Visible = false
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
	if adminMouseLockBtn then
		local locked = TankCamera.GetThirdPersonMouseLock()
		adminMouseLockBtn.Text = if locked then "3P MouseLock: ON" else "3P MouseLock: OFF (RMB Orbit)"
		adminMouseLockBtn.BackgroundColor3 = if locked then Color3.fromRGB(66, 98, 128) else Color3.fromRGB(58, 62, 70)
	end
	if adminEntityModeBtn then
		local eMode = (ReplicatedStorage:GetAttribute("EntityMode") :: string?) or "Character"
		adminEntityModeBtn.Text = if eMode == "Character" then "Mode: Character -> Tank" else "Mode: Tank -> Character"
		adminEntityModeBtn.BackgroundColor3 = if eMode == "Character" then Color3.fromRGB(58, 108, 86) else Color3.fromRGB(96, 74, 126)
	end
end

function LoadoutUI.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TankyHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.Parent = playerGui

	-- 1. TOP SCORE + TIMER (grounded dark tactical bar)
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

	-- 2. TOP LEFT: LEVEL + LOADOUT BUTTON (below Roblox topbar)
	local topLeft = Instance.new("Frame")
	topLeft.Size = UDim2.fromOffset(172, 66)
	topLeft.Position = UDim2.fromOffset(16, 68)
	topLeft.BackgroundTransparency = 1
	topLeft.Parent = screenGui

	local openBtn = Instance.new("TextButton")
	openBtn.Size = UDim2.fromOffset(164, 32)
	openBtn.BackgroundColor3 = Color3.fromRGB(34, 38, 44)
	openBtn.Text = "[B] Loadout"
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

	-- 3. BOTTOM HUD: COMPACT HP BAR ONLY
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

	-- 4. CROSSHAIR
	crosshairFrame = Instance.new("Frame")
	crosshairFrame.Size = UDim2.fromOffset(24, 24)
	crosshairFrame.Position = UDim2.new(0.5, -12, 0.5, -12)
	crosshairFrame.BackgroundTransparency = 1
	crosshairFrame.Parent = screenGui

	local bars = {
		{ size = UDim2.fromOffset(2, 7), pos = UDim2.fromOffset(11, 0) },
		{ size = UDim2.fromOffset(2, 7), pos = UDim2.fromOffset(11, 17) },
		{ size = UDim2.fromOffset(7, 2), pos = UDim2.fromOffset(0, 11) },
		{ size = UDim2.fromOffset(7, 2), pos = UDim2.fromOffset(17, 11) },
	}
	for _, b in ipairs(bars) do
		local f = Instance.new("Frame")
		f.Size = b.size
		f.Position = b.pos
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.BorderSizePixel = 0
		f.Parent = crosshairFrame
	end

	-- Slim vertical reload bar right beside the crosshair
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

	-- 6. LOADOUT & STATPOINTS DRAWER ([B])
	drawerFrame = Instance.new("Frame")
	drawerFrame.Size = UDim2.fromOffset(440, 520)
	drawerFrame.Position = UDim2.new(0.5, -220, 0.5, -260)
	drawerFrame.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	drawerFrame.BackgroundTransparency = 0.04
	drawerFrame.BorderSizePixel = 0
	drawerFrame.Visible = false
	drawerFrame.Parent = screenGui
	makeCorner(drawerFrame, 8)
	makeStroke(drawerFrame, Color3.fromRGB(72, 78, 88), 1.5)

	local header = Instance.new("TextLabel")
	header.Size = UDim2.new(1, -24, 0, 32)
	header.Position = UDim2.fromOffset(14, 10)
	header.BackgroundTransparency = 1
	header.Text = "LOADOUT & STATPOINTS"
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextColor3 = Color3.fromRGB(234, 236, 240)
	header.Font = Enum.Font.GothamBlack
	header.TextSize = 15
	header.Parent = drawerFrame

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -24, 1, -104)
	scroll.Position = UDim2.fromOffset(12, 46)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.CanvasSize = UDim2.fromOffset(0, 640)
	scroll.ScrollBarThickness = 5
	scroll.Parent = drawerFrame

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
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
		lbl.TextSize = 12
		lbl.LayoutOrder = order
		lbl.Parent = scroll
		return lbl
	end

	local function addButtonGrid(items: { { id: string, label: string } }, cols: number, order: number, store: { [string]: TextButton }, onPick: (string) -> ())
		local rows = math.ceil(#items / cols)
		local gridHolder = Instance.new("Frame")
		gridHolder.Size = UDim2.new(1, -6, 0, rows * 34 + (rows - 1) * 6)
		gridHolder.BackgroundTransparency = 1
		gridHolder.LayoutOrder = order
		gridHolder.Parent = scroll

		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.new(1 / cols, -6, 0, 32)
		grid.CellPadding = UDim2.fromOffset(6, 6)
		grid.Parent = gridHolder

		for _, item in ipairs(items) do
			local btn = Instance.new("TextButton")
			btn.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
			btn.Text = item.label
			btn.TextColor3 = Color3.new(1, 1, 1)
			btn.Font = Enum.Font.GothamMedium
			btn.TextSize = 12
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

	addSectionTitle("MOVEMENT GEAR", 3)
	local hullItems = {}
	for _, id in ipairs(TankConfig.HULL_ORDER) do
		table.insert(hullItems, { id = id, label = TankConfig.HULLS[id].label })
	end
	addButtonGrid(hullItems, 3, 4, hullButtons, function(id)
		draftLoadout.hull = id
	end)

	addSectionTitle("WEAPONS (TIER 1 - 3)", 5)
	local turretItems = {}
	for _, id in ipairs(TankConfig.TURRET_ORDER) do
		local t = TankConfig.TURRETS[id]
		table.insert(turretItems, { id = id, label = string.format("T%d · %s", t.tier, t.label) })
	end
	addButtonGrid(turretItems, 2, 6, turretButtons, function(id)
		draftLoadout.turret = id
	end)

	pointsRemainingLbl = addSectionTitle("STATPOINTS LEFT: 0 / 15", 7)

	-- Stat rows (+/-)
	for idx, entry in ipairs(TankConfig.STAT_ORDER) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 30)
		row.BackgroundColor3 = Color3.fromRGB(30, 35, 48)
		row.BorderSizePixel = 0
		row.LayoutOrder = 10 + idx
		row.Parent = scroll
		makeCorner(row, 6)

		local nameL = Instance.new("TextLabel")
		nameL.Size = UDim2.new(0.45, 0, 1, 0)
		nameL.Position = UDim2.fromOffset(8, 0)
		nameL.BackgroundTransparency = 1
		nameL.Text = entry.label
		nameL.TextXAlignment = Enum.TextXAlignment.Left
		nameL.TextColor3 = Color3.fromRGB(230, 236, 246)
		nameL.Font = Enum.Font.GothamMedium
		nameL.TextSize = 12
		nameL.Parent = row

		local barBg = Instance.new("Frame")
		barBg.Size = UDim2.new(0.27, 0, 0, 8)
		barBg.Position = UDim2.new(0.47, 0, 0.5, -4)
		barBg.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
		barBg.BorderSizePixel = 0
		barBg.Parent = row
		makeCorner(barBg, 4)

		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = Color3.fromRGB(56, 152, 245)
		fill.BorderSizePixel = 0
		fill.Parent = barBg
		makeCorner(fill, 4)
		statBarFills[entry.id] = fill

		local minusBtn = Instance.new("TextButton")
		minusBtn.Size = UDim2.fromOffset(24, 22)
		minusBtn.Position = UDim2.new(1, -84, 0.5, -11)
		minusBtn.BackgroundColor3 = Color3.fromRGB(54, 62, 78)
		minusBtn.Text = "-"
		minusBtn.TextColor3 = Color3.new(1, 1, 1)
		minusBtn.Font = Enum.Font.GothamBold
		minusBtn.TextSize = 14
		minusBtn.BorderSizePixel = 0
		minusBtn.Parent = row
		makeCorner(minusBtn, 5)

		local valLbl = Instance.new("TextLabel")
		valLbl.Size = UDim2.fromOffset(24, 22)
		valLbl.Position = UDim2.new(1, -58, 0.5, -11)
		valLbl.BackgroundTransparency = 1
		valLbl.Text = "0"
		valLbl.TextColor3 = Color3.new(1, 1, 1)
		valLbl.Font = Enum.Font.GothamBold
		valLbl.TextSize = 13
		valLbl.Parent = row
		statValueLabels[entry.id] = valLbl

		local plusBtn = Instance.new("TextButton")
		plusBtn.Size = UDim2.fromOffset(24, 22)
		plusBtn.Position = UDim2.new(1, -32, 0.5, -11)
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
			if cur < TankConfig.STAT_MAX and getUsedPoints(draftLoadout.stats) < TankConfig.STAT_BUDGET then
				(draftLoadout.stats :: any)[entry.id] = cur + 1
				pushLiveLoadout()
			end
		end)
	end

	-- Close button (changes apply instantaneously)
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
		panel.Size = UDim2.fromOffset(250, 418)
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

		-- Global Speed controls for all players & bots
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

		local mlBtn = Instance.new("TextButton")
		mlBtn.Name = "MouseLockToggle"
		mlBtn.Size = UDim2.new(1, -24, 0, 34)
		mlBtn.Position = UDim2.fromOffset(12, 322)
		mlBtn.BackgroundColor3 = Color3.fromRGB(56, 152, 245)
		mlBtn.Text = "3P MouseLock: ON"
		mlBtn.TextColor3 = Color3.new(1, 1, 1)
		mlBtn.Font = Enum.Font.GothamBold
		mlBtn.TextSize = 12
		mlBtn.BorderSizePixel = 0
		mlBtn.Parent = panel
		makeCorner(mlBtn, 7)
		mlBtn.MouseButton1Click:Connect(function()
			TankCamera.SetThirdPersonMouseLock(not TankCamera.GetThirdPersonMouseLock())
		end)
		adminMouseLockBtn = mlBtn

		adminEntityModeBtn = addAdminBtn("Mode: Tank -> Character", 364, Color3.fromRGB(162, 86, 224), "ToggleEntityMode")
	end

	-- Keybinds: B = Loadout drawer, J = Admin panel, Alt = toggle third-person mouse lock
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.B then
			setDrawerOpen(not drawerOpen)
		elseif input.KeyCode == Enum.KeyCode.J and adminFrame then
			setAdminOpen(not adminOpen)
		elseif input.KeyCode == Enum.KeyCode.LeftAlt or input.KeyCode == Enum.KeyCode.RightAlt then
			if not drawerOpen and not adminOpen then
				TankCamera.SetThirdPersonMouseLock(not TankCamera.GetThirdPersonMouseLock())
			end
		end
	end)

	refreshDrawerVisuals()
	TankCamera.SetOverlayOpen(false)
end

return LoadoutUI
