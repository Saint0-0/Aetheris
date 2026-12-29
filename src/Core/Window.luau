--[[
	Aetheris/Core/Window.luau

	Builds the main window shell and exposes tabs, themes, popups and
	notifications. Teardown disconnects listeners and cancels pending tweens.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)

local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Tween = require("../Utils/Tween")
local PageFade = require("../Utils/PageFade")
local Interaction = require("../Utils/Interaction")
local Sound = require("../Utils/Sound")
local Aurora = require("../Utils/Aurora")
local Security = require("../Utils/Security")
local IconProvider = require("../Utils/IconProvider")
local TabGroup = require("./TabGroup")
local UINotification = require("../Popups/UINotification")
local Changelog = require("../Popups/Changelog")
local UIChangelog = require("./UIChangelog")
local DropdownPopUp = require("../Popups/DropdownPopUp")
local ColorPickerPopUp = require("../Popups/ColorPickerPopUp")
local Popover = require("../Popups/Popover")
local Tooltip = require("../Components/Tooltip")
local ThemeManager = require("../Themes/ThemeManager")
local CustomThemeManager = require("../Themes/CustomThemeManager")
local WallpaperManager = require("../Utils/WallpaperManager")
local SearchFilter = require("./SearchFilter")
local SettingsTabGroup = require("./Settings/SettingsTabGroup")
local SettingsSystem = require("./Settings/PageBuilder")
local SettingsStore = require("./Settings/SettingsStore")
local ConfigManager = require("./Settings/ConfigManager")
local PremiumMode = require("./PremiumMode")
local PageAwareness = require("../Utils/PageAwareness")
local LayoutBatch = require("../Utils/LayoutBatch")
local ScrollBar = require("../Utils/ScrollBar")
local Hyperlinks = require("../Utils/Hyperlinks")
local Lockable = require("../Utils/Lockable")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")

local Window = {}
Window.__index = Window

Window.AnimationStyle = "Smooth"
Window.DragStyle = "Instant"

-- Premium entitlement lives here, keyed by window, so no public window field or
-- options table can grant access after construction.
local premiumState = setmetatable({}, { __mode = "k" })
local activeWindows = setmetatable({}, { __mode = "k" })

local function isDark(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) < 0.5
end

local function stampWash(gradient, base, t)
	gradient.Rotation = 90
	local top = t and t.WindowWashTop
	local bottom = t and t.WindowWashBottom
	if typeof(top) == "Color3" and typeof(bottom) == "Color3" then
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, top),
			ColorSequenceKeypoint.new(1, bottom),
		})
		return
	end
	-- Fallback for a theme table that predates the derived wash keys.
	local level = if isDark(base) then 0.9 else 0.96
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(level, level, level)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
end

local function offsetPair(a, b, fallback)
	if type(a) ~= "number" and type(b) ~= "number" then
		return fallback
	end
	return UDim2.fromOffset(a or 0, b or 0)
end

-- Accepts a UDim2, a Vector2, { width, height } or the two-UDim form { { 0, 700 }, { 0, 360 } }.
local function resolveSize(value, fallback)
	if value == nil then
		return fallback
	end
	local kind = typeof(value)
	if kind == "UDim2" then
		return value
	end
	if kind == "Vector2" then
		return UDim2.fromOffset(value.X, value.Y)
	end
	if type(value) ~= "table" then
		return fallback
	end
	local x = value[1] or value.X or value.x or value.Width or value.width
	local y = value[2] or value.Y or value.y or value.Height or value.height
	if type(x) == "table" or type(y) == "table" then
		local ux = type(x) == "table" and x or { 0, x or 0 }
		local uy = type(y) == "table" and y or { 0, y or 0 }
		return UDim2.new(ux[1] or 0, ux[2] or 0, uy[1] or 0, uy[2] or 0)
	end
	return offsetPair(x, y, fallback)
end

-- Only a size that does not fit the viewport is rewritten, so a scale size keeps following the screen.
local VIEWPORT_MARGIN = 16

local function clampToViewport(size)
	local camera = workspace.CurrentCamera
	local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
	if viewport.X <= 0 or viewport.Y <= 0 then
		return size
	end
	local width = size.X.Scale * viewport.X + size.X.Offset
	local height = size.Y.Scale * viewport.Y + size.Y.Offset
	local maxWidth = math.max(320, viewport.X - VIEWPORT_MARGIN)
	local maxHeight = math.max(320, viewport.Y - VIEWPORT_MARGIN)
	if width <= maxWidth and height <= maxHeight then
		return size
	end
	return UDim2.fromOffset(math.floor(math.min(width, maxWidth)), math.floor(math.min(height, maxHeight)))
end

function Window.new(Settings, AccessGrant)
	Settings = Settings or {}

	local startSize = clampToViewport(resolveSize(Settings.Size, UDim2.fromScale(0.72026, 0.96995)))
	local startPosition = resolveSize(Settings.Position, UDim2.fromScale(0.013, 0.015))

	SettingsStore.Load()
	local savedTheme = SettingsStore.Get("Theme")
	local savedKey = SettingsStore.Get("MinimizeKey")
	if savedTheme ~= nil then
		Settings.Theme = savedTheme
	end
	if savedKey ~= nil then
		Settings.MinimizeKey = savedKey
	end
	Sound.SetVolume(SettingsStore.Get("Volume"))
	Tween.SpinsEnabled = SettingsStore.Get("SpinsEnabled")
	Constants.SetFontAsset(SettingsStore.Get("Font"))

	-- Register saved custom themes before resolving the startup theme name.
	CustomThemeManager.LoadAll()
	local resolvedTheme = ThemeManager.GetTheme(Settings.Theme)
	local theme = resolvedTheme
	local activeThemeName = type(Settings.Theme) == "string" and Settings.Theme or ThemeManager.DefaultTheme
	local brandImage = Constants.AssetUrl(Settings.BrandImage) or Constants.BrandImage

	local player = Players.LocalPlayer
	local secureMode = Settings.AETHERIS_SECUREMODE == true
	UUID.SetSecureMode(secureMode)

	local self

	local animationStyle = Settings.AnimationStyle or "Smooth"
	local dragStyle = Settings.DragStyle or "Instant"
	Window.AnimationStyle = animationStyle
	Window.DragStyle = dragStyle

	local dragInputConnection
	local dragStepConnection
	local resizeInputConnection
	local resizeEndedConnection
	local cancelResize
	local resizeBusy
	local scheduleCompactResolve
	local minimizeKeyConnection
	local inputEndedConnection
	local clockStopped = false

	local ScreenGui = Instance.new("ScreenGui")
	ScreenGui.Name = Settings.ScreenGuiName or UUID.Static("Aetheris")
	ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	ScreenGui.ResetOnSpawn = false
	if Settings.DisplayOrder ~= nil then
		ScreenGui.DisplayOrder = Settings.DisplayOrder
	end
	ScreenGui.IgnoreGuiInset = Settings.IgnoreGuiInset == true
	if secureMode then
		Security.Apply(ScreenGui, { Parent = Settings.Parent, Player = player })
	elseif Settings.Parent ~= nil then
		ScreenGui.Parent = Settings.Parent
	else
		local playerGui = player and player:FindFirstChild("PlayerGui")
		if not playerGui and player then
			playerGui = player:WaitForChild("PlayerGui", 5)
		end
		ScreenGui.Parent = playerGui or game:GetService("CoreGui")
	end

	local MainFrame = Instance.new("Frame")
	MainFrame.Name = UUID.Static("Window")
	MainFrame.BorderSizePixel = 0
	MainFrame.BackgroundColor3 = theme.WindowColor or Color3.fromRGB(15, 15, 15)
	MainFrame.BackgroundTransparency = theme.WindowTransparency or 0.1
	MainFrame.AnchorPoint = Vector2.new(0, 0)
	MainFrame.Size = startSize
	MainFrame.Position = startPosition
	MainFrame.BorderColor3 = theme.StrokeColor or Color3.fromRGB(41, 41, 41)
	MainFrame:SetAttribute(UUID.Static("SkipFadeRoots"), true)
	MainFrame.Parent = ScreenGui

	local DragFrame = Instance.new("Frame")
	DragFrame.AnchorPoint = Vector2.new(0.5, 0)
	DragFrame.Name = UUID.Static("DragFrame")
	DragFrame.Position = UDim2.fromScale(0.5, 0)
	DragFrame.Size = UDim2.new(1, 0, 0, 60)
	DragFrame.BackgroundTransparency = 1
	DragFrame.Parent = MainFrame

	do
		local dragging = false
		local dragStart
		local dragStartPosition
		local dragTarget
		local dragCurrent

		local function stopDragStep()
			if dragStepConnection then
				dragStepConnection:Disconnect()
				dragStepConnection = nil
			end
		end

		local function flushDrag(dt)
			if self and self._destroyed then
				stopDragStep()
				return
			end
			if dragStyle == "Smooth" then
				local target = dragTarget
				if not target then
					if not dragging then
						stopDragStep()
					end
					return
				end
				local current = dragCurrent or target
				local blend = 1 - (1 - 0.45) ^ (math.clamp(dt or 0, 0, 0.1) * 60)
				local x = current.X + (target.X - current.X) * blend
				local y = current.Y + (target.Y - current.Y) * blend
				if math.abs(target.X - x) < 0.5 and math.abs(target.Y - y) < 0.5 then
					dragCurrent = target
					dragTarget = nil
					MainFrame.Position = UDim2.fromOffset(target.X, target.Y)
					if not dragging then
						stopDragStep()
					end
					return
				end
				dragCurrent = Vector2.new(x, y)
				MainFrame.Position = UDim2.fromOffset(x, y)
			else
				local target = dragTarget
				if target then
					dragCurrent = target
					dragTarget = nil
					MainFrame.Position = UDim2.fromOffset(target.X, target.Y)
				end
				if not dragging then
					stopDragStep()
				end
			end
		end

		local function ensureDragStep()
			if not dragStepConnection then
				dragStepConnection = RunService.RenderStepped:Connect(flushDrag)
			end
		end

		-- InputChanged can fire several times per frame, so the newest target is written once per RenderStepped.
		DragFrame.InputBegan:Connect(function(input)
			if
				self._destroyed
				or not (
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				)
			then
				return
			end
			do
				dragging = true
				dragStart = input.Position
				dragStartPosition = MainFrame.AbsolutePosition
				dragCurrent = dragStartPosition
				dragTarget = dragStartPosition

				if inputEndedConnection then
					inputEndedConnection:Disconnect()
				end
				inputEndedConnection = UserInputService.InputEnded:Connect(function(endInput)
					if
						endInput.UserInputType == Enum.UserInputType.MouseButton1
						or endInput.UserInputType == Enum.UserInputType.Touch
					then
						dragging = false
						if dragStyle ~= "Smooth" then
							dragTarget = nil
							dragCurrent = nil
							stopDragStep()
						elseif not dragTarget then
							dragCurrent = nil
							stopDragStep()
						end
						if inputEndedConnection then
							inputEndedConnection:Disconnect()
							inputEndedConnection = nil
						end
					end
				end)
			end
		end)

		dragInputConnection = UserInputService.InputChanged:Connect(function(input)
			if
				dragging
				and not (self and self._destroyed)
				and (
					input.UserInputType == Enum.UserInputType.MouseMovement
					or input.UserInputType == Enum.UserInputType.Touch
				)
			then
				local delta = input.Position - dragStart
				dragTarget = dragStartPosition + Vector2.new(delta.X, delta.Y)
				ensureDragStep()
			end
		end)
	end

	local MainFrameCorner = Instance.new("UICorner")
	MainFrameCorner.CornerRadius = UDim.new(0, 12)
	MainFrameCorner.Parent = MainFrame

	local shellWash = Instance.new("UIGradient")
	shellWash.Name = UUID.Static("WindowWash")
	stampWash(shellWash, theme.WindowColor, theme)
	shellWash.Parent = MainFrame

	local MainFrameScale = Instance.new("UIScale")
	MainFrameScale.Name = UUID.Static("WindowScale")
	MainFrameScale.Scale = SettingsStore.Get("UIScale") or 1
	MainFrameScale.Parent = MainFrame

	local MainFrameShadow = Instance.new("UIShadow")
	MainFrameShadow.Color = theme.MainframeShadowColor or MainFrameShadow.Color
	MainFrameShadow.Transparency = 0.45
	MainFrameShadow.BlurRadius = UDim.new(0, 26)
	MainFrameShadow.Offset = UDim2.fromOffset(0, 10)
	MainFrameShadow.Parent = MainFrame

	local MainFrameSizeConstraint = Instance.new("UISizeConstraint")
	MainFrameSizeConstraint.MinSize = Vector2.new(425, 360)
	MainFrameSizeConstraint.Parent = MainFrame

	local function newWallpaper(parent, name)
		local image = Instance.new("ImageLabel")
		image.Name = UUID.Static(name)
		image.BorderSizePixel = 0
		image.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		image.BackgroundTransparency = 1
		WallpaperManager.ApplyTo(image, theme, "Base")
		image.Size = UDim2.fromScale(1, 1)
		image.ScaleType = Enum.ScaleType.Crop
		image.Parent = parent

		local melt = Instance.new("UIGradient")
		melt.Rotation = 90
		melt.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.18, 0),
			NumberSequenceKeypoint.new(0.4, 0.45),
			NumberSequenceKeypoint.new(0.6, 0.85),
			NumberSequenceKeypoint.new(0.78, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		melt.Parent = image

		return image
	end

	local windowWallpaper = newWallpaper(MainFrame, "WindowWallpaper")
	local windowWallpaperCorner = Instance.new("UICorner")
	windowWallpaperCorner.CornerRadius = MainFrameCorner.CornerRadius
	windowWallpaperCorner.Parent = windowWallpaper

	local ContentBackground = Instance.new("Frame")
	ContentBackground.Name = UUID.Static("ContentBackground")
	ContentBackground.BorderSizePixel = 0
	ContentBackground.BackgroundColor3 = theme.ContentBackgroundColor or theme.WindowColor
	ContentBackground.BackgroundTransparency = theme.ContentBackgroundTransparency or theme.WindowTransparency or 0
	ContentBackground.AnchorPoint = Vector2.new(1, 0.5)
	ContentBackground.Position = UDim2.fromScale(1, 0.5)
	ContentBackground.Size = UDim2.new(1, -186, 1, 0)
	ContentBackground.ZIndex = 0
	ContentBackground.Parent = MainFrame

	local ContentBackgroundCorner = Instance.new("UICorner")
	ContentBackgroundCorner.TopLeftRadius = UDim.new(0, 0)
	ContentBackgroundCorner.BottomLeftRadius = UDim.new(0, 0)
	ContentBackgroundCorner.TopRightRadius = UDim.new(0, 12)
	ContentBackgroundCorner.BottomRightRadius = UDim.new(0, 12)
	ContentBackgroundCorner.Parent = ContentBackground

	local contentWallpaper = newWallpaper(ContentBackground, "ContentWallpaper")
	local contentWallpaperCorner = Instance.new("UICorner")
	contentWallpaperCorner.TopLeftRadius = ContentBackgroundCorner.TopLeftRadius
	contentWallpaperCorner.BottomLeftRadius = ContentBackgroundCorner.BottomLeftRadius
	contentWallpaperCorner.TopRightRadius = ContentBackgroundCorner.TopRightRadius
	contentWallpaperCorner.BottomRightRadius = ContentBackgroundCorner.BottomRightRadius
	contentWallpaperCorner.Parent = contentWallpaper

	local function refreshWallpapers(t)
		t = t or {}
		WallpaperManager.ApplyTo(windowWallpaper, t, "Base")
		WallpaperManager.ApplyTo(contentWallpaper, t, "Base")
		local trans = math.clamp(SettingsStore.Get("WallpaperTransparency") or 0.85, 0, 1)
		local windowOn = SettingsStore.Get("WindowWallpaperEnabled") == true
		local contentOn = SettingsStore.Get("ContentWallpaperEnabled") == true
		if contentOn and windowOn then
			windowOn = false
		end
		windowWallpaper.ImageTransparency = trans
		windowWallpaper.Visible = windowOn and t.WallpaperEnabled ~= false
		contentWallpaper.ImageTransparency = trans
		contentWallpaper.Visible = contentOn and t.WallpaperEnabled ~= false
	end
	refreshWallpapers(theme)

	local aurora = Aurora.new(MainFrame, {
		Theme = theme,
		CornerRadius = MainFrameCorner.CornerRadius,
		Enabled = SettingsStore.Get("AuroraEnabled") ~= false,
		Transparency = SettingsStore.Get("AuroraTransparency"),
	})

	local WindowControls = Instance.new("Frame")
	WindowControls.Name = UUID.Static("WindowControls")
	WindowControls.BorderSizePixel = 0
	WindowControls.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	WindowControls.BackgroundTransparency = 1
	WindowControls.AnchorPoint = Vector2.new(1, 0)
	WindowControls.Size = UDim2.fromScale(0.10926, 0.04715)
	WindowControls.Position = UDim2.new(0.99, 0, 0, 12)
	WindowControls.BorderColor3 = Color3.fromRGB(0, 0, 0)
	WindowControls.Parent = MainFrame

	local WindowControlsLayout = Instance.new("UIListLayout")
	WindowControlsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	WindowControlsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	WindowControlsLayout.Padding = UDim.new(0, 6)
	WindowControlsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	WindowControlsLayout.FillDirection = Enum.FillDirection.Horizontal
	WindowControlsLayout.Parent = WindowControls

	local function makeControlButton(name, icon, layoutOrder, parent)
		local btn = Instance.new("ImageButton")
		btn.Name = UUID.Static("WindowControl:" .. name)
		btn.BackgroundTransparency = 1
		btn.ImageTransparency = 0.5
		btn.ImageColor3 = theme.WindowControlColor or Color3.fromRGB(203, 213, 225)
		btn.Image = icon
		btn.Size = UDim2.fromOffset(15, 15)
		btn.LayoutOrder = layoutOrder
		btn.Parent = parent
		local aspect = Instance.new("UIAspectRatioConstraint")
		aspect.DominantAxis = Enum.DominantAxis.Height
		aspect.Parent = btn
		local scale = Instance.new("UIScale")
		scale.Scale = 1
		scale.Parent = btn
		btn.MouseEnter:Connect(function()
			Tween.Play(scale, "HoverIn", { Scale = 1.25 })
			Tween.Play(btn, "Fast", { ImageTransparency = 0.1 })
		end)
		btn.MouseLeave:Connect(function()
			Tween.Play(scale, "HoverOut", { Scale = 1 })
			Tween.Play(btn, "Fast", { ImageTransparency = 0.5 })
		end)
		btn.MouseButton1Down:Connect(function()
			Tween.Play(scale, "Fast", { Scale = 0.9 })
		end)
		btn.MouseButton1Up:Connect(function()
			Tween.Play(scale, "HoverIn", { Scale = 1.25 })
		end)
		Interaction.Register(btn, function()
			Tween.CancelAll(btn)
			Tween.CancelAll(scale)
			btn.ImageTransparency = 0.5
			scale.Scale = 1
		end)
		return btn
	end

	local MinimizeButton = makeControlButton(
		"MinimizeButton",
		IconProvider.Get("minimize") or "rbxassetid://121304296213645",
		1,
		WindowControls
	)
	local MaximizeButton = makeControlButton(
		"MaximizeButton",
		IconProvider.Get("maximize") or "rbxassetid://76045941763188",
		2,
		WindowControls
	)
	local CloseButton =
		makeControlButton("CloseButton", IconProvider.Get("x") or "rbxassetid://110786993356448", 3, WindowControls)
	local SettingsButton = makeControlButton("SettingsButton", IconProvider.Get("settings"), 0, WindowControls)

	local PageTitle = Instance.new("TextLabel")
	PageTitle.Name = UUID.Static("PageTitle")
	PageTitle.TextWrapped = true
	PageTitle.BorderSizePixel = 0
	PageTitle.TextSize = 14
	PageTitle.TextXAlignment = Enum.TextXAlignment.Left
	PageTitle.TextTransparency = 0.3
	PageTitle.BackgroundTransparency = 1
	PageTitle.FontFace = Constants.Font(Enum.FontWeight.Regular)
	PageTitle.TextColor3 = theme.TitleTextColor
	PageTitle.RichText = true
	PageTitle.AutomaticSize = Enum.AutomaticSize.X
	PageTitle.Size = UDim2.fromScale(0, 0.06849)
	PageTitle.Position = UDim2.new(0, 200, 0.045, 0)
	PageTitle.BorderColor3 = Color3.fromRGB(0, 0, 0)
	PageTitle.Text = '<font weight="500">Settings | </font>General'
	PageTitle.Parent = MainFrame

	local PageTitleDivider = Instance.new("Frame")
	PageTitleDivider.Name = UUID.Static("ComponentDivider")
	PageTitleDivider.BorderSizePixel = 0
	PageTitleDivider.BackgroundColor3 = theme.TertiaryColor
	PageTitleDivider.BackgroundTransparency = theme.SectionDividerTransparency or 0.9
	PageTitleDivider.Size = UDim2.new(0.8, 0, 0, 1)
	PageTitleDivider.Position = UDim2.fromScale(0, 1.2)
	PageTitleDivider.BorderColor3 = Color3.fromRGB(0, 0, 0)
	PageTitleDivider.Parent = PageTitle

	local Content = Instance.new("Frame")
	Content.Name = UUID.Static("Content")
	Content.BorderSizePixel = 0
	Content.BackgroundTransparency = 1
	Content.Size = UDim2.new(1, -200, 0.83149, 0)
	Content.Position = UDim2.new(0, 200, 0.14851, 0)
	Content.BorderColor3 = Color3.fromRGB(0, 0, 0)
	Content.Parent = MainFrame

	local PopUpsLayer = Instance.new("Frame")
	PopUpsLayer.Name = UUID.Static("PopUps")
	PopUpsLayer.BorderSizePixel = 0
	PopUpsLayer.BackgroundTransparency = 1
	PopUpsLayer.Active = false
	PopUpsLayer.ZIndex = 52
	PopUpsLayer.AnchorPoint = Content.AnchorPoint
	PopUpsLayer.Size = Content.Size
	PopUpsLayer.Position = Content.Position
	PopUpsLayer.Parent = MainFrame
	local function mirrorPopupsRect()
		PopUpsLayer.AnchorPoint = Content.AnchorPoint
		PopUpsLayer.Size = Content.Size
		PopUpsLayer.Position = Content.Position
	end
	Content:GetPropertyChangedSignal("Size"):Connect(mirrorPopupsRect)
	Content:GetPropertyChangedSignal("Position"):Connect(mirrorPopupsRect)
	Content:GetPropertyChangedSignal("AnchorPoint"):Connect(mirrorPopupsRect)

	local PopoverLayer = Instance.new("Frame")
	PopoverLayer.Name = UUID.Static("Popovers")
	PopoverLayer.BorderSizePixel = 0
	PopoverLayer.BackgroundTransparency = 1
	PopoverLayer.Active = false
	PopoverLayer.Size = UDim2.fromScale(1, 1)
	PopoverLayer.Position = UDim2.fromScale(0, 0)
	PopoverLayer.ZIndex = 60
	PopoverLayer.Parent = ScreenGui

	local Notifications = Instance.new("Frame")
	Notifications.Name = UUID.Static("Notifications")
	Notifications.BorderSizePixel = 0
	Notifications.BackgroundTransparency = 1
	Notifications.Active = false
	Notifications.AnchorPoint = Vector2.new(0.5, 0.5)
	Notifications.Size = UDim2.fromScale(1, 1)
	Notifications.Position = UDim2.fromScale(0.5, 0.5)
	Notifications.ZIndex = 999
	Notifications.Parent = ScreenGui

	local NotificationsLayout = Instance.new("UIListLayout")
	NotificationsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	NotificationsLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	NotificationsLayout.Padding = UDim.new(0, 8)
	NotificationsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	NotificationsLayout.Parent = Notifications

	local NotificationsPadding = Instance.new("UIPadding")
	NotificationsPadding.PaddingBottom = UDim.new(0, 14)
	NotificationsPadding.Parent = Notifications

	local SettingsPages = Instance.new("Frame")
	SettingsPages.Name = UUID.Static("SettingsPages")
	SettingsPages.Visible = false
	SettingsPages.BorderSizePixel = 0
	SettingsPages.BackgroundTransparency = 1
	SettingsPages.AnchorPoint = Vector2.new(0.5, 0.5)
	SettingsPages.ClipsDescendants = true
	SettingsPages.Size = UDim2.fromScale(0.983, 1)
	SettingsPages.Position = UDim2.fromScale(0.5, 0.5)
	SettingsPages.BorderColor3 = Color3.fromRGB(0, 0, 0)
	SettingsPages.Parent = Content

	local TabContent = Instance.new("Frame")
	TabContent.Name = UUID.Static("TabContent")
	TabContent.BorderSizePixel = 0
	TabContent.BackgroundTransparency = 1
	TabContent.AnchorPoint = Vector2.new(0.5, 0.5)
	TabContent.ClipsDescendants = true
	TabContent.Size = UDim2.fromScale(1, 1)
	TabContent.Position = UDim2.fromScale(0.5, 0.5)
	TabContent.BorderColor3 = Color3.fromRGB(0, 0, 0)
	TabContent.Parent = Content

	local TabContentPadding = Instance.new("UIPadding")
	TabContentPadding.PaddingTop = UDim.new(0, 10)
	TabContentPadding.PaddingRight = UDim.new(0, 5)
	TabContentPadding.PaddingLeft = UDim.new(0, 2)
	TabContentPadding.PaddingBottom = UDim.new(0, 10)
	TabContentPadding.Parent = TabContent

	local Sidebar = Instance.new("Frame")
	Sidebar.Name = UUID.Static("Sidebar")
	Sidebar.BorderSizePixel = 0
	Sidebar.BackgroundColor3 = theme.SidebarColor or Color3.fromRGB(21, 21, 21)
	Sidebar.BackgroundTransparency = theme.SidebarTransparency or 1
	Sidebar.AnchorPoint = Vector2.new(0, 0)
	Sidebar.Size = UDim2.fromScale(0.41348, 1)
	Sidebar.Position = UDim2.fromScale(0, 0)
	Sidebar.BorderColor3 = Color3.fromRGB(0, 0, 0)
	Sidebar.Parent = MainFrame

	local SidebarPadding = Instance.new("UIPadding")
	SidebarPadding.PaddingTop = UDim.new(0, 10)
	SidebarPadding.PaddingRight = UDim.new(0, 5)
	SidebarPadding.PaddingLeft = UDim.new(0, 5)
	SidebarPadding.PaddingBottom = UDim.new(0, 15)
	SidebarPadding.Parent = Sidebar

	local SidebarCorner = Instance.new("UICorner")
	SidebarCorner.TopLeftRadius = UDim.new(0, 12)
	SidebarCorner.BottomLeftRadius = UDim.new(0, 12)
	SidebarCorner.TopRightRadius = UDim.new(0, 0)
	SidebarCorner.BottomRightRadius = UDim.new(0, 0)
	SidebarCorner.Parent = Sidebar

	local SidebarSizeConstraint = Instance.new("UISizeConstraint")
	SidebarSizeConstraint.MinSize = Vector2.new(178, 328)
	SidebarSizeConstraint.MaxSize = Vector2.new(186, 99999)
	SidebarSizeConstraint.Parent = Sidebar

	local TabList = Instance.new("ScrollingFrame")
	TabList.Name = UUID.Static("TabList")
	TabList.Active = true
	TabList.ScrollingDirection = Enum.ScrollingDirection.Y
	TabList.BorderSizePixel = 0
	TabList.BackgroundTransparency = 1
	TabList.VerticalScrollBarPosition = Enum.VerticalScrollBarPosition.Left
	TabList.AutomaticCanvasSize = Enum.AutomaticSize.None
	TabList.Size = UDim2.new(1, 0, 1, -145)
	TabList.Position = UDim2.fromOffset(0, 94)
	TabList.BorderColor3 = Color3.fromRGB(0, 0, 0)
	TabList.Parent = Sidebar
	local tabListScrollBar = ScrollBar.Attach(TabList, theme, { Side = "Left" })

	local TabListLayout = Instance.new("UIListLayout")
	TabListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	TabListLayout.Padding = UDim.new(0, 12)
	TabListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	TabListLayout.Parent = TabList

	-- AutomaticCanvasSize can leave stale scroll extent, so size the canvas from
	-- the layout. Measure both scroll sizes before writing either.
	local TAB_LIST_TRAILING_PAD = 8
	local function measureTabListCanvas()
		if (self and self._destroyed) or not TabList.Parent then
			return nil
		end
		local content = TabListLayout.AbsoluteContentSize
		local compact = TabListLayout.FillDirection == Enum.FillDirection.Horizontal
		local canvasWidth, canvasHeight
		if compact then
			local compactPad = TabList:FindFirstChild(UUID.Static("CompactPad"))
			local leftPad = 0
			if compactPad and compactPad:IsA("UIPadding") then
				leftPad = compactPad.PaddingLeft.Offset
			end
			canvasWidth = math.ceil(content.X + leftPad + TAB_LIST_TRAILING_PAD)
			canvasHeight = 0
		else
			canvasWidth = 0
			canvasHeight = math.ceil(content.Y + TAB_LIST_TRAILING_PAD)
		end
		local canvasSize = if compact then UDim2.new(0, canvasWidth, 1, 0) else UDim2.fromOffset(0, canvasHeight)
		local maxScroll = math.max(
			(if compact then canvasWidth else canvasHeight)
				- (if compact then TabList.AbsoluteSize.X else TabList.AbsoluteSize.Y),
			0
		)
		local position = TabList.CanvasPosition
		local nextX = math.min(position.X, if compact then maxScroll else position.X)
		local nextY = math.min(position.Y, if compact then position.Y else maxScroll)
		return {
			canvasSize = canvasSize,
			changed = canvasSize ~= TabList.CanvasSize,
			position = Vector2.new(nextX, nextY),
			reposition = nextX ~= position.X or nextY ~= position.Y,
		}
	end
	local function applyTabListCanvas(plan)
		if (self and self._destroyed) or not TabList.Parent then
			return
		end
		if plan.changed then
			TabList.CanvasSize = plan.canvasSize
		end
		if plan.reposition then
			TabList.CanvasPosition = plan.position
		end
	end
	local function syncTabListCanvas()
		if self and self._destroyed then
			return
		end
		-- Normal queue: canvas extent waits out a resize drag with the other
		-- sidebar layout work.
		LayoutBatch.Enqueue(TabList, measureTabListCanvas, applyTabListCanvas)
	end
	TabListLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(syncTabListCanvas)
	TabList:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncTabListCanvas)
	TabList.ChildAdded:Connect(syncTabListCanvas)
	TabList.ChildRemoved:Connect(syncTabListCanvas)
	syncTabListCanvas()

	local SearchBar = Instance.new("Frame")
	SearchBar.Name = UUID.Static("SearchBar")
	SearchBar.BorderSizePixel = 0
	SearchBar.BackgroundColor3 = theme.SearchBarBackgroundColor
	SearchBar.BackgroundTransparency = 1
	SearchBar:SetAttribute(UUID.Static("IsSearchFocused"), false)
	SearchBar.Size = UDim2.new(1, 0, 0, 26)
	SearchBar.Position = UDim2.fromOffset(0, 48)
	SearchBar.BorderColor3 = Color3.fromRGB(0, 0, 0)
	SearchBar.Parent = Sidebar

	local SearchBoxCorner = Instance.new("UICorner")
	SearchBoxCorner.CornerRadius = UDim.new(0, 6)
	SearchBoxCorner.Parent = SearchBar

	-- Fades in while the search box is focused so the field lifts off the sidebar.
	local SearchBarShadow = Instance.new("UIShadow")
	SearchBarShadow.Name = UUID.Static("PanelShadow")
	SearchBarShadow.ShowBehindParent = false
	SearchBarShadow.BlurRadius = UDim.new(0, 18)
	SearchBarShadow.Offset = UDim2.fromOffset(0, 6)
	SearchBarShadow.Transparency = 1
	SearchBarShadow.Color = theme.PopupShadowColor or theme.NotificationShadowColor or Color3.fromRGB(0, 0, 0)
	SearchBarShadow.Parent = SearchBar

	local SearchBoxStroke = Instance.new("UIStroke")
	SearchBoxStroke.Transparency = 1
	SearchBoxStroke.Color = theme.StrokeColor
	SearchBoxStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	SearchBoxStroke.Parent = SearchBar

	local SearchBox = Instance.new("TextBox")
	SearchBox.Name = UUID.Static("SearchBox")
	SearchBox.TextXAlignment = Enum.TextXAlignment.Left
	SearchBox.PlaceholderColor3 = theme.SecondaryTextColor or Color3.fromRGB(100, 100, 100)
	SearchBox.BorderSizePixel = 0
	SearchBox.TextTruncate = Enum.TextTruncate.AtEnd
	SearchBox.TextTransparency = theme.PrimaryTextTransparency
	SearchBox.TextSize = 12
	SearchBox.TextColor3 = theme.PrimaryTextColor
	SearchBox.BackgroundTransparency = 1
	SearchBox.FontFace = Constants.Font(Enum.FontWeight.Medium)
	SearchBox.PlaceholderText = "Search..."
	SearchBox.Size = UDim2.fromScale(0.7921, 1)
	SearchBox.Position = UDim2.fromScale(0.17991, 0)
	SearchBox.BorderColor3 = Color3.fromRGB(0, 0, 0)
	SearchBox.Text = ""
	SearchBox.Parent = SearchBar

	local SearchIcon = Instance.new("ImageLabel")
	SearchIcon.Name = UUID.Static("SearchIcon")
	SearchIcon.BorderSizePixel = 0
	SearchIcon.BackgroundTransparency = 1
	SearchIcon.ImageTransparency = 0.5
	SearchIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	IconProvider.Apply(SearchIcon, "search")
	SearchIcon.ImageColor3 = theme.SecondaryColor
	SearchIcon.Size = UDim2.fromOffset(12, 12)
	SearchIcon.BorderColor3 = Color3.fromRGB(0, 0, 0)
	SearchIcon.Position = UDim2.fromScale(0.09543, 0.5)
	SearchIcon.Parent = SearchBar

	local SearchBarBottomDivider = Instance.new("Frame")
	SearchBarBottomDivider.Name = UUID.Static("BottomDivider")
	SearchBarBottomDivider.BorderSizePixel = 0
	SearchBarBottomDivider.BackgroundColor3 = theme.TertiaryColor
	SearchBarBottomDivider.BackgroundTransparency = 0.9
	SearchBarBottomDivider.AnchorPoint = Vector2.new(0.5, 0.5)
	SearchBarBottomDivider.Size = UDim2.new(0.8, 0, 0, 1)
	SearchBarBottomDivider.Position = UDim2.new(0.5, 0, 0, 35)
	SearchBarBottomDivider.BorderColor3 = Color3.fromRGB(0, 0, 0)
	SearchBarBottomDivider.Parent = SearchBar

	SearchBar.BackgroundTransparency = 1
	SearchBox.Focused:Connect(function()
		SearchBar:SetAttribute(UUID.Static("IsSearchFocused"), true)
		local liveTheme = self._theme or theme
		Tween.Play(SearchBar, "Fast", { BackgroundTransparency = liveTheme.SearchBarBackgroundTransparency or 0 })
		Tween.Play(SearchBarShadow, "Fast", { Transparency = 0.45 })
		SearchBoxStroke.Color = liveTheme.StrokeColor or SearchBoxStroke.Color
		Tween.Play(SearchBoxStroke, "Fast", { Transparency = liveTheme.StrokeTransparency or 0.95 })
		Tween.Play(SearchIcon, "Fast", { ImageTransparency = 0.2 })
		Tween.Play(SearchBarBottomDivider, "Fast", { BackgroundTransparency = 0.2 })
	end)
	SearchBox.FocusLost:Connect(function()
		SearchBar:SetAttribute(UUID.Static("IsSearchFocused"), false)
		Tween.Play(SearchBar, "Fast", { BackgroundTransparency = 1 })
		Tween.Play(SearchBarShadow, "Fast", { Transparency = 1 })
		Tween.Play(SearchBoxStroke, "Fast", { Transparency = 1 })
		Tween.Play(SearchIcon, "Fast", { ImageTransparency = 0.5 })
		Tween.Play(SearchBarBottomDivider, "Fast", { BackgroundTransparency = 0.9 })
	end)

	SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
		if self and self.ApplySearch and SearchBox.Parent then
			self:ApplySearch()
		end
	end)

	local SidebarDivider = Instance.new("Frame")
	SidebarDivider.Name = UUID.Static("Divider")
	SidebarDivider.BorderSizePixel = 0
	SidebarDivider.BackgroundColor3 = theme.TertiaryColor
	SidebarDivider.BackgroundTransparency = 0.9
	SidebarDivider.AnchorPoint = Vector2.new(0.5, 1)
	SidebarDivider.Size = UDim2.new(0.8, 1, 0, 1)
	SidebarDivider.Position = UDim2.new(0.5, 0, 1, -48)
	SidebarDivider.BorderColor3 = Color3.fromRGB(0, 0, 0)
	SidebarDivider.Parent = Sidebar

	local UserInfo = Instance.new("Frame")
	UserInfo.Name = UUID.Static("UserInfo")
	UserInfo.BorderSizePixel = 0
	UserInfo.BackgroundTransparency = 1
	UserInfo.AnchorPoint = Vector2.new(0.5, 1)
	UserInfo.Size = UDim2.new(1, 0, 0, 50)
	UserInfo.Position = UDim2.new(0.5, 0, 1, 8)
	UserInfo.BorderColor3 = Color3.fromRGB(0, 0, 0)
	UserInfo.Parent = Sidebar

	local UserInfoPadding = Instance.new("UIPadding")
	UserInfoPadding.PaddingRight = UDim.new(0, 10)
	UserInfoPadding.PaddingLeft = UDim.new(0, 10)
	UserInfoPadding.Parent = UserInfo

	local UserInfoGroup = Instance.new("Frame")
	UserInfoGroup.Name = UUID.Static("InformationGroup")
	UserInfoGroup.BorderSizePixel = 0
	UserInfoGroup.BackgroundTransparency = 1
	UserInfoGroup.Size = UDim2.fromScale(1, 0.85)
	UserInfoGroup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	UserInfoGroup.Parent = UserInfo

	local UserInfoGroupLayout = Instance.new("UIListLayout")
	UserInfoGroupLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	UserInfoGroupLayout.SortOrder = Enum.SortOrder.LayoutOrder
	UserInfoGroupLayout.FillDirection = Enum.FillDirection.Horizontal
	UserInfoGroupLayout.Parent = UserInfoGroup

	local PlayerHeadshot = Instance.new("ImageLabel")
	PlayerHeadshot.Name = UUID.Static("PlayerHeadshot")
	PlayerHeadshot.BorderSizePixel = 0
	PlayerHeadshot.BackgroundTransparency = 1
	PlayerHeadshot.Image = "rbxthumb://type=AvatarBust&id=" .. (player and player.UserId or 1) .. "&w=48&h=48"
	PlayerHeadshot.Size = UDim2.fromOffset(32, 32)
	PlayerHeadshot.BorderColor3 = Color3.fromRGB(0, 0, 0)
	PlayerHeadshot.LayoutOrder = 1
	PlayerHeadshot.Parent = UserInfoGroup

	local PlayerHeadshotCorner = Instance.new("UICorner")
	PlayerHeadshotCorner.CornerRadius = UDim.new(0, 10)
	PlayerHeadshotCorner.Parent = PlayerHeadshot

	SettingsButton.MouseButton1Click:Connect(function()
		if SettingsPages.Visible then
			SettingsPages.Visible = false
			TabContent.Visible = true
			if self.TabGroup then
				self.TabGroup:SyncTitle()
			end
		else
			TabContent.Visible = false
			SettingsPages.Visible = true
			if self.SettingsTabGroup then
				self.SettingsTabGroup:RefreshTitle()
			end
		end
		PageAwareness.Refresh(self)
	end)

	local NameContainer = Instance.new("Frame")
	NameContainer.Name = UUID.Static("NameContainer")
	NameContainer.BorderSizePixel = 0
	NameContainer.BackgroundTransparency = 1
	NameContainer.Size = UDim2.new(0.95823, -42, 0, 32)
	NameContainer.Position = UDim2.fromScale(0.22278, 0.19619)
	NameContainer.BorderColor3 = Color3.fromRGB(0, 0, 0)
	NameContainer.LayoutOrder = 2
	NameContainer.Parent = UserInfoGroup

	local NameContainerPadding = Instance.new("UIPadding")
	NameContainerPadding.Name = UUID.Static("UserAndDisplayFrameUIPadding")
	NameContainerPadding.PaddingTop = UDim.new(0, 3)
	NameContainerPadding.PaddingLeft = UDim.new(0, 8)
	NameContainerPadding.Parent = NameContainer

	local NameContainerLayout = Instance.new("UIListLayout")
	NameContainerLayout.Name = UUID.Static("UserAndDisplayFrameUIListLayout")
	NameContainerLayout.Padding = UDim.new(0, 4)
	NameContainerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	NameContainerLayout.Parent = NameContainer

	local Username = Instance.new("TextButton")
	Username.Name = UUID.Static("Username")
	Username.TextTruncate = Enum.TextTruncate.SplitWord
	Username.AutoButtonColor = false
	Username.BorderSizePixel = 0
	Username.TextSize = 12
	Username.TextXAlignment = Enum.TextXAlignment.Left
	Username.TextTransparency = 0.7
	Username.TextYAlignment = Enum.TextYAlignment.Top
	Username.BackgroundTransparency = 1
	Username.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	Username.TextColor3 = theme.TitleTextColor
	Username.Size = UDim2.fromScale(1, 0)
	Username.BorderColor3 = Color3.fromRGB(0, 0, 0)
	Username.Text = "@" .. (player and player.Name or "Guest")
	Username.LayoutOrder = 1
	Username.AutomaticSize = Enum.AutomaticSize.XY
	Username.Parent = NameContainer

	local DisplayName = Instance.new("TextButton")
	DisplayName.Name = UUID.Static("DisplayName")
	DisplayName.AutoButtonColor = false
	DisplayName.BorderSizePixel = 0
	DisplayName.TextXAlignment = Enum.TextXAlignment.Left
	DisplayName.TextTransparency = 0.3
	DisplayName.TextSize = 13
	DisplayName.TextColor3 = theme.TitleTextColor
	DisplayName.BackgroundTransparency = 1
	DisplayName.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	DisplayName.AutomaticSize = Enum.AutomaticSize.XY
	DisplayName.Size = UDim2.fromScale(1, 0)
	DisplayName.BorderColor3 = Color3.fromRGB(0, 0, 0)
	DisplayName.Text = player and player.DisplayName or "Guest"
	DisplayName.Parent = NameContainer

	local originalDisplayName = DisplayName.Text
	local originalUsername = Username.Text
	local function maskOf()
		return "********"
	end
	local autoMask = SettingsStore.Get("MaskDisplayName") == true
	local manualMask = false
	local function isMasked()
		return autoMask or manualMask
	end
	local maskFading = false

	local function applyMask(animate)
		local showMask = isMasked()
		if animate then
			maskFading = true
			Tween.Play(DisplayName, "Fast", { TextTransparency = 1 })
			Tween.Play(Username, "Fast", { TextTransparency = 1 })
			task.delay(0.2, function()
				if self._destroyed or not DisplayName.Parent then
					return
				end
				DisplayName.Text = showMask and maskOf() or originalDisplayName
				Username.Text = showMask and maskOf() or originalUsername
				Tween.Play(DisplayName, "Smooth", { TextTransparency = 0.3 })
				Tween.Play(Username, "Smooth", { TextTransparency = 0.7 })
				maskFading = false
			end)
		else
			DisplayName.Text = showMask and maskOf() or originalDisplayName
			Username.Text = showMask and maskOf() or originalUsername
		end
	end
	applyMask(false)

	local function setMaskEnabled(on, animate)
		on = on == true
		if autoMask == on and not manualMask then
			return
		end
		autoMask = on
		manualMask = false
		SettingsStore.Set("MaskDisplayName", on)
		if self and self._maskToggle and self._maskToggle.GetState and self._maskToggle:GetState() ~= on then
			self._maskToggle:UpdateState(on)
		end
		applyMask(animate ~= false)
	end

	local function onNameClick()
		if maskFading then
			return
		end
		if autoMask then
			self:Toast({
				Title = "Auto-mask is on",
				Description = "Turn auto-mask off to show your name?",
				Duration = 5,
				Actions = {
					{
						Text = "Turn off",
						Callback = function()
							self:SetMaskEnabled(false, true)
						end,
					},
					{
						Text = "Leave on",
						Callback = function() end,
					},
				},
			})
		else
			manualMask = not manualMask
			applyMask(true)
		end
	end
	DisplayName.MouseButton1Click:Connect(onNameClick)
	Username.MouseButton1Click:Connect(onNameClick)

	local TimeLabel = Instance.new("TextLabel")
	TimeLabel.Name = UUID.Static("TimeLabel")
	TimeLabel.TextWrapped = true
	TimeLabel.BorderSizePixel = 0
	TimeLabel.TextSize = 12
	TimeLabel.TextXAlignment = Enum.TextXAlignment.Left
	TimeLabel.TextTransparency = 0.3
	TimeLabel.TextScaled = true
	TimeLabel.BackgroundTransparency = 1
	TimeLabel.FontFace = Constants.Font(Enum.FontWeight.Regular)
	TimeLabel.TextColor3 = theme.TitleTextColor
	TimeLabel.RichText = true
	TimeLabel.Size = UDim2.fromScale(0.1, 0.7)
	TimeLabel.BorderColor3 = Color3.fromRGB(0, 0, 0)
	local function clockText()
		local t = os.date("*t")
		return "<b>" .. string.format("%02d", t.hour) .. "</b><br /><br />" .. string.format("%02d", t.min)
	end
	TimeLabel.Text = clockText()
	TimeLabel.LayoutOrder = 3
	TimeLabel.AutomaticSize = Enum.AutomaticSize.XY
	TimeLabel.Position = UDim2.fromScale(0.83, 0.89262)
	TimeLabel.Parent = UserInfoGroup

	task.spawn(function()
		while not clockStopped do
			task.wait(1)
			if clockStopped or not TimeLabel.Parent then
				break
			end
			TimeLabel.Text = clockText()
		end
	end)

	local ScriptInfo = Instance.new("Frame")
	ScriptInfo.Name = UUID.Static("ScriptInfo")
	ScriptInfo.BorderSizePixel = 0
	ScriptInfo.BackgroundTransparency = 1
	ScriptInfo.Size = UDim2.new(0.84065, 0, 0, 42)
	ScriptInfo.BorderColor3 = Color3.fromRGB(0, 0, 0)
	ScriptInfo.Parent = Sidebar

	local ScriptInfoGroup = Instance.new("Frame")
	ScriptInfoGroup.Name = UUID.Static("InformationGroup")
	ScriptInfoGroup.BorderSizePixel = 0
	ScriptInfoGroup.BackgroundTransparency = 1
	ScriptInfoGroup.Size = UDim2.fromScale(1, 1)
	ScriptInfoGroup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	ScriptInfoGroup.Parent = ScriptInfo

	local ScriptInfoGroupLayout = Instance.new("UIListLayout")
	ScriptInfoGroupLayout.Padding = UDim.new(0, 8)
	ScriptInfoGroupLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	ScriptInfoGroupLayout.SortOrder = Enum.SortOrder.LayoutOrder
	ScriptInfoGroupLayout.FillDirection = Enum.FillDirection.Horizontal
	ScriptInfoGroupLayout.Parent = ScriptInfoGroup

	local ScriptLogo = Instance.new("ImageLabel")
	ScriptLogo.Name = UUID.Static("ScriptLogo")
	ScriptLogo.BorderSizePixel = 0
	ScriptLogo.BackgroundTransparency = 1
	ScriptLogo.Image = brandImage
	ScriptLogo.Size = UDim2.fromOffset(40, 32)
	ScriptLogo.BorderColor3 = Color3.fromRGB(0, 0, 0)
	ScriptLogo.LayoutOrder = 1
	ScriptLogo.Parent = ScriptInfoGroup

	local ScriptLogoUICorner = Instance.new("UICorner")
	ScriptLogoUICorner.CornerRadius = UDim.new(0, 6)
	ScriptLogoUICorner.Parent = ScriptLogo

	local ScriptInfoContainer = Instance.new("Frame")
	ScriptInfoContainer.Name = UUID.Static("ScriptInfoContainer")
	ScriptInfoContainer.BorderSizePixel = 0
	ScriptInfoContainer.BackgroundTransparency = 1
	ScriptInfoContainer.Size = UDim2.new(0.95823, -42, 0, 32)
	ScriptInfoContainer.Position = UDim2.fromScale(0.22278, 0.19619)
	ScriptInfoContainer.BorderColor3 = Color3.fromRGB(0, 0, 0)
	ScriptInfoContainer.LayoutOrder = 2
	ScriptInfoContainer.Parent = ScriptInfoGroup

	local ScriptInfoContainerLayout = Instance.new("UIListLayout")
	ScriptInfoContainerLayout.Name = UUID.Static("UserAndDisplayFrameUIListLayout")
	ScriptInfoContainerLayout.Padding = UDim.new(0, 4)
	ScriptInfoContainerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	ScriptInfoContainerLayout.Parent = ScriptInfoContainer

	local ScriptName = Instance.new("TextLabel")
	ScriptName.Name = UUID.Static("ScriptName")
	ScriptName.TextTruncate = Enum.TextTruncate.SplitWord
	ScriptName.BorderSizePixel = 0
	ScriptName.TextSize = 13
	ScriptName.TextXAlignment = Enum.TextXAlignment.Left
	ScriptName.TextTransparency = 0.3
	ScriptName.TextYAlignment = Enum.TextYAlignment.Top
	ScriptName.BackgroundTransparency = 1
	ScriptName.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	ScriptName.TextColor3 = theme.TitleTextColor
	ScriptName.Size = UDim2.fromScale(1.36294, 0.44828)
	ScriptName.RichText = true
	ScriptName.BorderColor3 = Color3.fromRGB(0, 0, 0)
	ScriptName.Text = if secureMode then "" else "Aetheris | Jailbreak"
	ScriptName.LayoutOrder = 1
	ScriptName.AutomaticSize = Enum.AutomaticSize.XY
	ScriptName.Position = UDim2.fromScale(0, 0)
	ScriptName.Parent = ScriptInfoContainer

	local tagGradients = {}

	local function restampThemeGradients(t)
		local accent = t.AccentColor or Color3.fromRGB(108, 140, 255)
		local base = t.PopupBackgroundColor or t.WindowColor or Color3.fromRGB(20, 20, 22)
		stampWash(shellWash, t.WindowColor, t)
		for _, g in ipairs(tagGradients) do
			local pill = g and g.Parent
			if pill then
				local pinnedBase = g:GetAttribute(UUID.Static("TagBaseColor"))
				local pinnedAccent = g:GetAttribute(UUID.Static("TagAccentColor"))
				local fill = (typeof(pinnedBase) == "Color3") and pinnedBase or base
				local hue = (typeof(pinnedAccent) == "Color3") and pinnedAccent or accent
				pill.BackgroundColor3 = fill
				g.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), hue)
				local glow = pill:FindFirstChildOfClass("UIShadow")
				if glow then
					glow.Color = fill
				end
			end
		end
	end
	restampThemeGradients(theme)

	local TagsContainer = Instance.new("Frame")
	TagsContainer.Name = UUID.Static("ScriptTags")
	TagsContainer.BorderSizePixel = 0
	TagsContainer.BackgroundTransparency = 1
	TagsContainer.Size = UDim2.new(1, 0, 0, 14)
	TagsContainer.LayoutOrder = 4
	TagsContainer.Parent = ScriptInfoContainer

	local TagsLayout = Instance.new("UIListLayout")
	TagsLayout.Name = UUID.Static("ScriptTagsLayout")
	TagsLayout.FillDirection = Enum.FillDirection.Horizontal
	TagsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	TagsLayout.Padding = UDim.new(0, 4)
	TagsLayout.Parent = TagsContainer

	local TAG_GAP = 4
	local function buildTag(spec, index, total)
		local name, txtColor, bgColor, accColor
		if type(spec) == "table" then
			name = spec.Name or spec.Text or ""
			txtColor = spec.TextColor
			bgColor = spec.BackgroundColor
			accColor = spec.AccentColor
		else
			name = tostring(spec)
		end

		local widthOffset = -(TAG_GAP * (total - 1)) / total

		local pill = Instance.new("Frame")
		pill.Name = UUID.Generate("TagPill")
		pill.BorderSizePixel = 0
		pill.BackgroundColor3 = bgColor or theme.PopupBackgroundColor or theme.WindowColor or Color3.fromRGB(20, 20, 22)
		pill.BackgroundTransparency = 0
		pill.Size = UDim2.new(1 / total, widthOffset, 0, 14)
		pill.BorderColor3 = Color3.fromRGB(0, 0, 0)
		pill.LayoutOrder = index
		pill.Parent = TagsContainer

		local pillCorner = Instance.new("UICorner")
		pillCorner.CornerRadius = UDim.new(1, 0)
		pillCorner.Parent = pill

		local pillGradient = Instance.new("UIGradient")
		pillGradient.Rotation = -55
		if bgColor then
			pillGradient:SetAttribute(UUID.Static("TagBaseColor"), bgColor)
		end
		if accColor then
			pillGradient:SetAttribute(UUID.Static("TagAccentColor"), accColor)
		end
		pillGradient.Color = ColorSequence.new(
			Color3.fromRGB(255, 255, 255),
			accColor or theme.AccentColor or Color3.fromRGB(108, 140, 255)
		)
		pillGradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 0.12),
		})
		pillGradient.Parent = pill
		table.insert(tagGradients, pillGradient)

		local glow = Instance.new("UIShadow")
		glow.Color = bgColor or theme.PopupBackgroundColor or theme.WindowColor or Color3.fromRGB(20, 20, 22)
		glow.Transparency = 0.6
		glow.BlurRadius = UDim.new(0, 8)
		glow.Spread = UDim2.fromOffset(1, 1)
		glow.Parent = pill

		local label = Instance.new("TextLabel")
		label.Name = UUID.Static("TagText")
		label.BorderSizePixel = 0
		label.BackgroundTransparency = 1
		label.Text = name
		label.TextSize = 8
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.TextTransparency = 0.1
		label.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
		label.TextColor3 = txtColor or theme.TitleTextColor
		label.RichText = true
		label.Size = UDim2.fromScale(1, 1)
		label.Parent = pill

		if txtColor then
			ThemeManager.SetColorOverride(label, "TextColor3", txtColor)
		else
			ThemeManager.BindColor(label, "TextColor3", "TitleTextColor")
		end
	end

	local function buildTags(list)
		for _, c in ipairs(TagsContainer:GetChildren()) do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		for i = #tagGradients, 1, -1 do
			tagGradients[i] = nil
		end
		if type(list) ~= "table" then
			return
		end
		local total = math.min(#list, 3)
		for i = 1, total do
			buildTag(list[i], i, total)
		end
	end
	buildTags(Settings.Tags)

	local ResizeButton = Instance.new("ImageButton")
	ResizeButton.Name = UUID.Static("ResizeButton")
	ResizeButton.BorderSizePixel = 0
	ResizeButton.AutoButtonColor = false
	ResizeButton.ImageTransparency = 1
	ResizeButton.BackgroundTransparency = 1
	ResizeButton.AnchorPoint = Vector2.new(1, 1)
	ResizeButton.Image = "rbxassetid://8445471173"
	ResizeButton.ImageRectSize = Vector2.new(96, 96)
	ResizeButton.ImageRectOffset = Vector2.new(704, 804)
	ResizeButton.Size = UDim2.fromOffset(28, 28)
	ResizeButton.BorderColor3 = Color3.fromRGB(0, 0, 0)
	ResizeButton.Position = UDim2.fromScale(0.99, 0.99)
	ResizeButton.Parent = MainFrame
	Interaction.Register(ResizeButton, function()
		Tween.CancelProperty(ResizeButton, "ImageTransparency")
		ResizeButton.ImageTransparency = 1
	end)

	if Settings.Title then
		ScriptName.Text = Settings.Title
	end

	self = setmetatable({}, Window)
	self.AnimationStyle = animationStyle
	self.DragStyle = dragStyle
	self.MainFrameShadow = MainFrameShadow
	self.Aurora = aurora
	self.SetMaskEnabled = function(_me, on, animate)
		setMaskEnabled(on, animate)
	end

	self._theme = theme

	local granted, premiumReason = PremiumMode.ReadGrant(AccessGrant)
	local verified = granted == true
	premiumState[self] = {
		verified = verified,
		reason = premiumReason,
		mode = verified,
	}
	self._premiumItems = {}

	self.SetWindowWallpaper = function(_me, on)
		SettingsStore.Set("WindowWallpaperEnabled", on == true)
		SettingsStore.Flush()
		refreshWallpapers(_me._theme)
	end
	self.SetContentWallpaper = function(_me, on)
		SettingsStore.Set("ContentWallpaperEnabled", on == true)
		SettingsStore.Flush()
		refreshWallpapers(_me._theme)
	end
	self.SetWallpaperTransparency = function(_me, value)
		SettingsStore.Set("WallpaperTransparency", math.clamp(value, 0, 1))
		refreshWallpapers(_me._theme)
	end

	self._themeName = activeThemeName
	self._brandImage = brandImage

	local mk = Settings.MinimizeKey
	if type(mk) ~= "string" or mk == "" then
		self._minimizeKey = "M"
	else
		self._minimizeKey = (#mk == 1) and string.upper(mk) or mk
	end

	self.Base = ScreenGui
	self.MainFrame = MainFrame
	self.MainFrameScale = MainFrameScale
	self.StartSize = startSize
	self.StartPosition = startPosition
	self.Notifications = Notifications
	self.ContentBackground = ContentBackground
	self.Content = Content
	self.PopUpsFolder = PopUpsLayer
	self.PopoverLayer = PopoverLayer
	self.SettingsPages = SettingsPages
	self.TabContent = TabContent
	self.Sidebar = Sidebar
	self.TabList = TabList
	self.SearchBox = SearchBox
	self.PageTitle = PageTitle
	self.ScriptName = ScriptName
	self.WindowControls = WindowControls

	do
		-- Retargeted short tween per pointer move, like WindUI: the frame eases
		-- toward the latest pointer position instead of jumping every frame.
		local RESIZE_INFO = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local resizing = false
		local resizeHovered = false
		local resizeStart
		local resizeStartSize
		local resizeScale = 1
		local resizeTarget = nil
		local resizeTween = nil
		local resizeDoneConnection = nil
		local resizeHoldActive = false

		local function releaseResizeHold()
			if resizeHoldActive then
				resizeHoldActive = false
				LayoutBatch.Release(self)
			end
		end

		local function settleResize()
			if resizing or resizeTween then
				return
			end
			releaseResizeHold()
			if scheduleCompactResolve then
				scheduleCompactResolve()
			end
		end

		local function clearResizeTween(cancel)
			if resizeDoneConnection then
				resizeDoneConnection:Disconnect()
				resizeDoneConnection = nil
			end
			local handle = resizeTween
			resizeTween = nil
			if handle and cancel then
				Tween.Cancel(handle)
			end
		end

		local function retargetResize(target)
			if self._destroyed or resizeTarget == target then
				return
			end
			resizeTarget = target
			if not resizeHoldActive then
				resizeHoldActive = true
				LayoutBatch.Hold(self)
			end
			clearResizeTween(true)
			if MainFrame.Size == target then
				settleResize()
				return
			end
			local handle = Tween.Play(MainFrame, RESIZE_INFO, { Size = target })
			resizeTween = handle
			resizeDoneConnection = handle.Tween.Completed:Connect(function(state)
				if resizeTween ~= handle then
					return
				end
				if resizeDoneConnection then
					resizeDoneConnection:Disconnect()
					resizeDoneConnection = nil
				end
				resizeTween = nil
				if state == Enum.PlaybackState.Completed then
					settleResize()
				elseif not resizing then
					resizeTarget = nil
					releaseResizeHold()
				end
			end)
		end

		resizeBusy = function()
			return resizing or resizeTween ~= nil
		end

		cancelResize = function()
			resizing = false
			if resizeEndedConnection then
				resizeEndedConnection:Disconnect()
				resizeEndedConnection = nil
			end
			clearResizeTween(true)
			resizeTarget = nil
			releaseResizeHold()
		end

		local function updateResizeVisual()
			local target = 1
			if resizing then
				target = 0
			elseif resizeHovered then
				target = 0.5
			end
			Tween.Play(ResizeButton, "Fast", { ImageTransparency = target })
		end
		ResizeButton.MouseEnter:Connect(function()
			if resizing then
				return
			end
			resizeHovered = true
			updateResizeVisual()
		end)
		ResizeButton.MouseLeave:Connect(function()
			resizeHovered = false
			updateResizeVisual()
		end)

		ResizeButton.InputBegan:Connect(function(input)
			if self._destroyed or resizing then
				return
			end
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				resizing = true
				if not resizeHoldActive then
					resizeHoldActive = true
					LayoutBatch.Hold(self)
				end
				if resizeTween then
					-- A settle tween from the last release is still moving; freeze
					-- at the visible size so the new drag starts where it looks.
					resizeTarget = nil
					clearResizeTween(true)
				end
				updateResizeVisual()
				resizeStart = input.Position
				-- AbsoluteSize is post-UIScale, so dividing it back out stops a scaled window growing on every resize.
				resizeScale = MainFrameScale.Scale
				if resizeScale <= 0 then
					resizeScale = 1
				end
				resizeStartSize = MainFrame.AbsoluteSize / resizeScale

				if resizeEndedConnection then
					resizeEndedConnection:Disconnect()
				end
				resizeEndedConnection = UserInputService.InputEnded:Connect(function(endInput)
					if
						endInput.UserInputType == Enum.UserInputType.MouseButton1
						or endInput.UserInputType == Enum.UserInputType.Touch
					then
						resizing = false
						updateResizeVisual()
						if resizeEndedConnection then
							resizeEndedConnection:Disconnect()
							resizeEndedConnection = nil
						end
						settleResize()
					end
				end)
			end
		end)

		resizeInputConnection = UserInputService.InputChanged:Connect(function(input)
			if
				resizing
				and not self._destroyed
				and (
					input.UserInputType == Enum.UserInputType.MouseMovement
					or input.UserInputType == Enum.UserInputType.Touch
				)
			then
				local delta = input.Position - resizeStart
				local minSize = MainFrameSizeConstraint.MinSize
				local newWidth = math.max(minSize.X, resizeStartSize.X + delta.X / resizeScale)
				local newHeight = math.max(minSize.Y, resizeStartSize.Y + delta.Y / resizeScale)
				retargetResize(UDim2.fromOffset(newWidth, newHeight))
			end
		end)
	end

	local tooltip = Tooltip.new(ScreenGui, theme)
	self.Tooltip = tooltip

	local function minimizePreset()
		return animationStyle == "Snappy" and "WindowToggleSnappy" or "WindowToggle"
	end

	local function windowFadePreset()
		return animationStyle == "Snappy" and "WindowToggleSnappy" or PageFade.WINDOW_PRESET
	end

	local PILL_CROSS = 64
	local PILL_MAIN_PAD = 15
	local pill = Instance.new("CanvasGroup")
	pill.Name = UUID.Generate("MinimizePill")
	pill.AutomaticSize = Enum.AutomaticSize.None
	pill.Size = UDim2.fromOffset(PILL_CROSS, PILL_CROSS)

	local pillLayout
	local pillScroll
	local pillPad

	local PILL_SIDES = {
		right = { anchor = Vector2.new(1, 0.5), position = UDim2.new(1, -12, 0.5, 0), tip = "Left" },
		left = { anchor = Vector2.new(0, 0.5), position = UDim2.new(0, 12, 0.5, 0), tip = "Right" },
		top = { anchor = Vector2.new(0.5, 0), position = UDim2.new(0.5, 0, 0, 12), tip = "Bottom" },
		bottom = { anchor = Vector2.new(0.5, 1), position = UDim2.new(0.5, 0, 1, -12), tip = "Top" },
	}
	local function currentPillSide()
		local s = SettingsStore.Get("PillPosition")
		return PILL_SIDES[s] and s or "right"
	end

	local function updatePillSize()
		if not (pillScroll and pillLayout) then
			return
		end
		local side = currentPillSide()
		local horizontal = (side == "top" or side == "bottom")
		local count = (self.TabGroup and #self.TabGroup.Tabs) or 0
		local content = count > 0 and (count * 40 + (count - 1) * 8) or 40
		local canvas = content + PILL_MAIN_PAD * 2

		local viewport = ScreenGui.AbsoluteSize
		if viewport.X <= 0 or viewport.Y <= 0 then
			local cam = workspace.CurrentCamera
			viewport = (cam and cam.ViewportSize) or Vector2.new(1920, 1080)
		end
		local scrollable = count > 7
		local limit = horizontal and math.max(160, viewport.X * 0.8) or math.max(160, viewport.Y * 0.6)
		local visible = scrollable and math.min(canvas, limit) or canvas

		if horizontal then
			pill.Size = UDim2.fromOffset(visible + 8, PILL_CROSS)
			pillScroll.CanvasSize = UDim2.fromOffset(canvas, 0)
		else
			pill.Size = UDim2.fromOffset(PILL_CROSS, visible + 8)
			pillScroll.CanvasSize = UDim2.fromOffset(0, canvas)
		end
		pillScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
		pillScroll.ScrollingEnabled = scrollable
		if not scrollable then
			pillScroll.CanvasPosition = Vector2.new(0, 0)
		end
	end

	local function applyPillPosition()
		local side = currentPillSide()
		local def = PILL_SIDES[side]
		pill.AnchorPoint = def.anchor
		pill.Position = def.position
		local horizontal = (side == "top" or side == "bottom")
		if pillLayout then
			pillLayout.FillDirection = horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical
			pillLayout.HorizontalAlignment = horizontal and Enum.HorizontalAlignment.Left
				or Enum.HorizontalAlignment.Center
			pillLayout.VerticalAlignment = horizontal and Enum.VerticalAlignment.Center or Enum.VerticalAlignment.Top
		end
		if pillScroll then
			pillScroll.ScrollingDirection = horizontal and Enum.ScrollingDirection.X or Enum.ScrollingDirection.Y
			pillScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
		end
		if pillPad then
			local cross = 8
			local main = PILL_MAIN_PAD
			pillPad.PaddingTop = UDim.new(0, horizontal and cross or main)
			pillPad.PaddingBottom = UDim.new(0, horizontal and cross or main)
			pillPad.PaddingLeft = UDim.new(0, horizontal and main or cross)
			pillPad.PaddingRight = UDim.new(0, horizontal and main or cross)
		end
		updatePillSize()
	end
	local function pillTooltipSide()
		return PILL_SIDES[currentPillSide()].tip
	end
	self.SetPillPosition = function(_self, side)
		SettingsStore.Set("PillPosition", side)
		applyPillPosition()
	end

	do
		local COMPACT_ENTER = 672
		local COMPACT_EXIT = 712
		local compact = false
		local saved = nil
		local initialized = false

		local function captureExpanded()
			return {
				tabListSize = TabList.Size,
				tabListPos = TabList.Position,
				tabListAnchor = TabList.AnchorPoint,
				tabListFill = TabListLayout.FillDirection,
				tabListScrollDir = TabList.ScrollingDirection,
				tabListVBarPos = TabList.VerticalScrollBarPosition,
				tabListParent = TabList.Parent,
				tabListZ = TabList.ZIndex,
				searchBarSize = SearchBar.Size,
				searchBarPos = SearchBar.Position,
				searchBarParent = SearchBar.Parent,
				searchBarAnchor = SearchBar.AnchorPoint,
				searchBarLayoutOrder = SearchBar.LayoutOrder,
				searchBarDividerPos = SearchBarBottomDivider.Position,
				contentSize = Content.Size,
				contentPos = Content.Position,
				contentBgSize = ContentBackground.Size,
				contentBgPos = ContentBackground.Position,
				contentBgAnchor = ContentBackground.AnchorPoint,
				pageTitlePos = PageTitle.Position,
				pageTitleVisible = PageTitle.Visible,
				settingsPagesPos = SettingsPages.Position,
				tabContentPos = TabContent.Position,
				tabContentPadTop = TabContentPadding.PaddingTop,
				scriptInfoParent = ScriptInfo.Parent,
				scriptInfoSize = ScriptInfo.Size,
				scriptInfoPos = ScriptInfo.Position,
				sidebarVisible = Sidebar.Visible,
				minSize = MainFrameSizeConstraint.MinSize,
			}
		end

		local function styleTabButton(btn, horizontal)
			if not btn or not btn:IsA("TextButton") then
				return
			end
			btn.ZIndex = 60
			local tabName = btn:FindFirstChild(UUID.Static("TabName"))
			local tabImage = btn:FindFirstChild(UUID.Static("TabImage"))
			if tabName then
				tabName.ZIndex = 61
			end
			if tabImage then
				tabImage.ZIndex = 61
			end
			if horizontal then
				btn.Size = UDim2.fromOffset(100, 30)
				if tabImage then
					tabImage.AnchorPoint = Vector2.new(0, 0.5)
					tabImage.Position = UDim2.new(0, 12, 0.5, 0)
				end
				if tabName then
					tabName.AnchorPoint = Vector2.new(0, 0.5)
					tabName.Position = UDim2.new(0, 34, 0.5, 0)
					tabName.Size = UDim2.new(1, -44, 1, 0)
				end
			else
				btn.Size = UDim2.new(0.849, 0, 0, 40)
				if tabImage then
					tabImage.AnchorPoint = Vector2.new(0, 0.5)
					tabImage.Position = UDim2.new(0, 15, 0.5, 0)
				end
				if tabName then
					tabName.AnchorPoint = Vector2.new(0.5, 0.5)
					tabName.Position = UDim2.fromScale(0.647, 0.5)
					tabName.Size = UDim2.fromScale(0.636, 0.714)
				end
			end
		end

		local function restyleTabButtons(horizontal)
			for _, child in ipairs(TabList:GetChildren()) do
				styleTabButton(child, horizontal)
			end
		end

		local function applyCompact(on)
			if not saved then
				saved = captureExpanded()
			end
			if on then
				TabList.LayoutOrder = -1
				TabList.ZIndex = 50
				TabList.ClipsDescendants = true
				TabList.Parent = MainFrame
				Sidebar.Visible = false
				TabList.ScrollingDirection = Enum.ScrollingDirection.X
				TabList:SetAttribute(UUID.Static("CompactNoScrollbar"), true)
				ScrollBar.SetEnabled(tabListScrollBar, false)
				TabList.AutomaticCanvasSize = Enum.AutomaticSize.None
				TabList.CanvasPosition = Vector2.new(0, 0)
				TabList.AnchorPoint = Vector2.new(0.5, 0)
				TabList.Position = UDim2.new(0.5, 0, 0, 65)
				TabList.Size = UDim2.new(0.95, 0, 0, 40)
				local compactPad = TabList:FindFirstChild(UUID.Static("CompactPad"))
				if not compactPad then
					compactPad = Instance.new("UIPadding")
					compactPad.Name = UUID.Static("CompactPad")
					compactPad.Parent = TabList
				end
				compactPad.PaddingBottom = UDim.new(0, 4)
				compactPad.PaddingLeft = UDim.new(0, 7)
				for _, child in ipairs(TabList:GetChildren()) do
					if child:GetAttribute(UUID.Static("IsDivider")) then
						child.Visible = false
					end
				end
				TabListLayout.FillDirection = Enum.FillDirection.Horizontal
				TabListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
				TabListLayout.VerticalAlignment = Enum.VerticalAlignment.Top
				restyleTabButtons(true)
				SearchBar.Parent = WindowControls
				SearchBar.AnchorPoint = Vector2.new(0, 0)
				SearchBar.LayoutOrder = -1
				SearchBar.Size = UDim2.fromOffset(120, 20)
				SearchBar.Position = UDim2.fromScale(0, 0)
				SearchBarBottomDivider.Position = UDim2.new(0.5, 0, 0, 30)
				SearchBarBottomDivider.Visible = false
				Content.Size = UDim2.new(1, -16, 1, -124)
				Content.Position = UDim2.fromOffset(8, 90)
				Tween.Play(Content, "Smooth", { Position = UDim2.fromOffset(8, 100) })
				ContentBackground.AnchorPoint = Vector2.new(0, 0)
				ContentBackground.Size = UDim2.fromScale(1, 1)
				ContentBackground.Position = UDim2.fromScale(0, 0)
				ContentBackgroundCorner.TopLeftRadius = UDim.new(0, 12)
				ContentBackgroundCorner.BottomLeftRadius = UDim.new(0, 12)
				ContentBackgroundCorner.TopRightRadius = UDim.new(0, 12)
				ContentBackgroundCorner.BottomRightRadius = UDim.new(0, 12)
				contentWallpaperCorner.TopLeftRadius = ContentBackgroundCorner.TopLeftRadius
				contentWallpaperCorner.BottomLeftRadius = ContentBackgroundCorner.BottomLeftRadius
				contentWallpaperCorner.TopRightRadius = ContentBackgroundCorner.TopRightRadius
				contentWallpaperCorner.BottomRightRadius = ContentBackgroundCorner.BottomRightRadius
				PageTitle.Visible = false
				SettingsPages.Position = UDim2.new(0.5, 0, 0.5, 12)
				TabContent.Position = UDim2.fromScale(0.5, 0.55)
				TabContentPadding.PaddingTop = UDim.new(0, 0)
				ScriptInfo.Parent = MainFrame
				ScriptInfo.Size = UDim2.fromOffset(200, 40)
				ScriptInfo.Position = UDim2.fromOffset(5, 5)
				if self.TabGroup and self.TabGroup.SetCompact then
					self.TabGroup:SetCompact(true)
				end
				MainFrameSizeConstraint.MinSize = Vector2.new(425, 380)
				TabList.Position = UDim2.new(0.5, 0, 0, 60)
				syncTabListCanvas()
				Tween.Play(TabList, "Smooth", { Position = UDim2.new(0.5, 0, 0, 65) })
			else
				Tween.CancelProperty(Content, "Position")
				Tween.CancelProperty(TabList, "Position")
				if not saved then
					return
				end
				Sidebar.Visible = saved.sidebarVisible
				TabList.Parent = saved.tabListParent
				TabList.ZIndex = saved.tabListZ
				TabList.Size = saved.tabListSize
				TabList.Position = saved.tabListPos
				TabList.AnchorPoint = saved.tabListAnchor
				local compactPad = TabList:FindFirstChild(UUID.Static("CompactPad"))
				if compactPad then
					compactPad:Destroy()
				end
				for _, child in ipairs(TabList:GetChildren()) do
					if child:GetAttribute(UUID.Static("IsDivider")) then
						child.Visible = true
					end
				end
				TabList.ScrollingDirection = saved.tabListScrollDir
				TabList:SetAttribute(UUID.Static("CompactNoScrollbar"), false)
				ScrollBar.SetEnabled(tabListScrollBar, true)
				TabList.AutomaticCanvasSize = Enum.AutomaticSize.None
				TabList.VerticalScrollBarPosition = saved.tabListVBarPos
				TabListLayout.FillDirection = saved.tabListFill
				TabListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
				TabListLayout.VerticalAlignment = Enum.VerticalAlignment.Top
				restyleTabButtons(false)
				SearchBar.Parent = saved.searchBarParent
				SearchBar.AnchorPoint = saved.searchBarAnchor
				SearchBar.LayoutOrder = saved.searchBarLayoutOrder
				SearchBar.Size = saved.searchBarSize
				SearchBar.Position = saved.searchBarPos
				SearchBarBottomDivider.Position = saved.searchBarDividerPos
				SearchBarBottomDivider.Visible = true
				Content.Size = saved.contentSize
				Content.Position = saved.contentPos
				ContentBackground.AnchorPoint = saved.contentBgAnchor
				ContentBackground.Size = saved.contentBgSize
				ContentBackground.Position = saved.contentBgPos
				ContentBackgroundCorner.TopLeftRadius = UDim.new(0, 0)
				ContentBackgroundCorner.BottomLeftRadius = UDim.new(0, 0)
				ContentBackgroundCorner.TopRightRadius = UDim.new(0, 12)
				ContentBackgroundCorner.BottomRightRadius = UDim.new(0, 12)
				contentWallpaperCorner.TopLeftRadius = ContentBackgroundCorner.TopLeftRadius
				contentWallpaperCorner.BottomLeftRadius = ContentBackgroundCorner.BottomLeftRadius
				contentWallpaperCorner.TopRightRadius = ContentBackgroundCorner.TopRightRadius
				contentWallpaperCorner.BottomRightRadius = ContentBackgroundCorner.BottomRightRadius
				PageTitle.Position = saved.pageTitlePos
				PageTitle.Visible = saved.pageTitleVisible
				SettingsPages.Position = saved.settingsPagesPos
				TabContent.Position = saved.tabContentPos
				TabContentPadding.PaddingTop = saved.tabContentPadTop
				ScriptInfo.Parent = saved.scriptInfoParent
				ScriptInfo.Size = saved.scriptInfoSize
				ScriptInfo.Position = saved.scriptInfoPos
				if self.TabGroup and self.TabGroup.SetCompact then
					self.TabGroup:SetCompact(false)
				end
				MainFrameSizeConstraint.MinSize = saved.minSize
				syncTabListCanvas()
				saved = nil
			end
		end

		self.SetCompact = function(_self, on)
			local want = on and true or false
			if want == compact then
				return
			end
			compact = want
			applyCompact(want)
		end

		local resolveToken = {}
		local function measureResolve()
			if self._destroyed then
				return nil
			end
			local mode = SettingsStore.Get("CompactMode") or "auto"
			if mode == "always" then
				return if compact then nil else true
			elseif mode == "never" then
				return if compact then false else nil
			end
			if not initialized then
				return nil
			end
			local w = MainFrame.AbsoluteSize.X
			if not compact and w < COMPACT_ENTER then
				return true
			end
			if compact and w > COMPACT_EXIT then
				return false
			end
			return nil
		end
		local function applyResolve(wantCompact)
			if self._destroyed or wantCompact == compact then
				return
			end
			compact = wantCompact
			applyCompact(wantCompact)
		end
		local function resolveNow()
			local plan = measureResolve()
			if plan ~= nil then
				applyResolve(plan)
			end
		end
		-- Width reads stay in the measure phase so a resize frame does not force
		-- a synchronous layout from this deferred callback.
		local function scheduleResolve()
			if self._destroyed then
				return
			end
			if resizeBusy and resizeBusy() then
				return
			end
			LayoutBatch.Enqueue(resolveToken, measureResolve, applyResolve, true)
		end
		scheduleCompactResolve = scheduleResolve
		self._ResolveCompact = resolveNow

		TabList.ChildAdded:Connect(function(child)
			if not compact then
				return
			end
			if child:GetAttribute(UUID.Static("IsDivider")) then
				child.Visible = false
			else
				styleTabButton(child, true)
			end
		end)

		MainFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(scheduleResolve)
		task.defer(function()
			initialized = true
			scheduleResolve()
		end)
	end
	pill.BackgroundColor3 = theme.PopupBackgroundColor or Color3.fromRGB(15, 15, 16)
	pill.BackgroundTransparency = 1
	pill.BorderSizePixel = 0
	pill.Visible = false
	pill.ZIndex = 1500
	pill.Parent = ScreenGui
	self.MinimizePill = pill

	local pillCorner = Instance.new("UICorner")
	pillCorner.CornerRadius = UDim.new(1, 0)
	pillCorner.Parent = pill
	local pillStroke = Instance.new("UIStroke")
	pillStroke.Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255)
	pillStroke.Transparency = 1
	pillStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	pillStroke:SetAttribute(UUID.Static("PageFadeBase"), 1)
	pillStroke.Parent = pill
	local pillShadow = Instance.new("UIShadow")
	pillShadow.Color = theme.PopupShadowColor or Color3.fromRGB(0, 0, 0)
	pillShadow.BlurRadius = UDim.new(0, 16)
	pillShadow.Transparency = 1
	pillShadow:SetAttribute(UUID.Static("PageFadeBase"), 1)
	pillShadow.Parent = pill
	local pillScale = Instance.new("UIScale")
	pillScale.Scale = 1
	pillScale.Parent = pill

	local pillWash = Instance.new("Frame")
	pillWash.Name = UUID.Static("PillWash")
	pillWash.BorderSizePixel = 0
	pillWash.BackgroundColor3 = theme.PopupBackgroundColor or Color3.fromRGB(15, 15, 16)
	pillWash.BackgroundTransparency = 0
	pillWash.Size = UDim2.fromScale(1, 1)
	pillWash.BorderColor3 = Color3.fromRGB(0, 0, 0)
	pillWash.Parent = pill
	local pillWashCorner = Instance.new("UICorner")
	pillWashCorner.CornerRadius = UDim.new(1, 0)
	pillWashCorner.Parent = pillWash
	local pillWashGradient = Instance.new("UIGradient")
	stampWash(pillWashGradient, pillWash.BackgroundColor3, theme)
	pillWashGradient.Parent = pillWash

	local PILL_REST_GROUP = 0.55
	local PILL_HOVER_GROUP = 0
	local PILL_REST_SCALE = 0.85
	local PILL_HOVER_SCALE = 1
	local pillHovered = false
	pill.GroupTransparency = PILL_REST_GROUP

	local function applyPillShadow()
		pillShadow.Transparency = (pillHovered and pill.Visible) and 0.5 or 1
	end

	local function applyPillStroke()
		local live = self._theme or theme
		pillStroke.Transparency = (pillHovered and pill.Visible) and (live.StrokeTransparency or 0.93) or 1
	end

	pill.MouseEnter:Connect(function()
		pillHovered = true
		Tween.Play(pill, "Fast", { GroupTransparency = PILL_HOVER_GROUP })
		Tween.Play(pillScale, "HoverIn", { Scale = PILL_HOVER_SCALE })
		applyPillShadow()
		applyPillStroke()
	end)
	pill.MouseLeave:Connect(function()
		pillHovered = false
		Tween.Play(pill, "Fast", { GroupTransparency = PILL_REST_GROUP })
		Tween.Play(pillScale, "HoverOut", { Scale = PILL_REST_SCALE })
		applyPillShadow()
		applyPillStroke()
	end)

	pillScroll = Instance.new("ScrollingFrame")
	pillScroll.Name = UUID.Static("MinimizePillScroll")
	pillScroll.Active = true
	pillScroll.BackgroundTransparency = 1
	pillScroll.BorderSizePixel = 0
	pillScroll.ClipsDescendants = true
	pillScroll.VerticalScrollBarPosition = Enum.VerticalScrollBarPosition.Right
	pillScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	pillScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	pillScroll.CanvasSize = UDim2.fromScale(0, 0)
	pillScroll.Size = UDim2.new(1, -8, 1, -8)
	pillScroll.Position = UDim2.fromOffset(4, 4)
	pillScroll.Parent = pill
	ScrollBar.Attach(pillScroll, theme, { Inset = 3 })

	pillPad = Instance.new("UIPadding")
	pillPad.PaddingTop = UDim.new(0, 4)
	pillPad.PaddingBottom = UDim.new(0, 4)
	pillPad.PaddingLeft = UDim.new(0, 4)
	pillPad.PaddingRight = UDim.new(0, 4)
	pillPad.Parent = pillScroll
	pillLayout = Instance.new("UIListLayout")
	pillLayout.Padding = UDim.new(0, 8)
	pillLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	pillLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	pillLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pillLayout.Parent = pillScroll
	applyPillPosition()

	local minimizeWindow
	local restoreWindow
	local pillButtonByTab = {}

	local function stylePillContainer(t)
		pill.BackgroundColor3 = t.PopupBackgroundColor or Color3.fromRGB(15, 15, 16)
		pill.BackgroundTransparency = 0.05
		pill.GroupTransparency = PILL_REST_GROUP
		pillWash.BackgroundColor3 = t.PopupBackgroundColor or Color3.fromRGB(15, 15, 16)
		stampWash(pillWashGradient, pillWash.BackgroundColor3, t)
		pillStroke.Color = t.StrokeColor or Color3.fromRGB(255, 255, 255)
		applyPillStroke()
		pillShadow.Color = t.PopupShadowColor or Color3.fromRGB(0, 0, 0)
		applyPillShadow()
	end

	local DEFAULT_TAB_ICON = "rbxassetid://8445470392"
	local function tabIconImage(tab)
		local image = tab.TabImage and tab.TabImage.Image
		if type(image) == "string" and image ~= "" then
			return image
		end
		return DEFAULT_TAB_ICON
	end

	local function stylePillButton(btn, tab, t, isActive)
		btn.BackgroundColor3 = t.ActiveTabButtonColor or t.PrimaryColor or Color3.fromRGB(99, 102, 241)
		btn.BackgroundTransparency = isActive and 0.1 or 1
		local back = btn:FindFirstChild(UUID.Static("BackImage"))
		if back then
			WallpaperManager.ApplyThumb(back, t, "Base")
			back.ImageTransparency = isActive and 0 or 1
			local wasActive = btn:GetAttribute(UUID.Static("PillActive")) == true
			if isActive ~= wasActive then
				btn:SetAttribute(UUID.Static("PillActive"), isActive)
				local grad = back:FindFirstChildOfClass("UIGradient")
				if grad then
					if isActive then
						Tween.StartSpin(grad, { Rotation = 360 }, "SpinIdle")
					else
						Tween.StopSpin(grad)
					end
				end
			end
		end
		local icon = btn:FindFirstChild(UUID.Static("PillIcon"))
		if icon then
			local locked = type(tab.IsLocked) == "function" and tab:IsLocked()
			local iconColor = isActive and (t.ActiveTabIconColor or Color3.fromRGB(255, 255, 255))
				or (t.InactiveTabIconColor or Color3.fromRGB(200, 200, 200))
			local iconTransparency = isActive and (t.ActiveTabIconTransparency or 0.08)
				or (t.InactiveTabIconTransparency or 0.5)
			if locked then
				iconTransparency = math.min(1, iconTransparency + 0.35)
			end
			icon.Image = tabIconImage(tab)
			icon.ImageColor3 = iconColor
			icon.ImageTransparency = iconTransparency
		end
	end

	local function createPillButton(tab, i, t)
		local isActive = (tab == (self.TabGroup and self.TabGroup.ActiveTab))
		local btn = Instance.new("TextButton")
		btn.Name = UUID.Generate("PillTab")
		btn.Size = UDim2.fromOffset(40, 40)
		btn.BackgroundColor3 = t.ActiveTabButtonColor or t.PrimaryColor or Color3.fromRGB(99, 102, 241)
		btn.BackgroundTransparency = isActive and 0.1 or 1
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.LayoutOrder = i
		btn.ZIndex = 1501
		btn.Parent = pillScroll
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = btn
		local btnScale = Instance.new("UIScale")
		btnScale.Scale = 1
		btnScale.Parent = btn
		local back = Instance.new("ImageLabel")
		back.Name = UUID.Static("BackImage")
		back.BorderSizePixel = 0
		back.BackgroundTransparency = 1
		WallpaperManager.ApplyThumb(back, t, "Base")
		back.ImageTransparency = isActive and 0 or 1
		back.Size = UDim2.fromScale(1, 1)
		back.ZIndex = 1501
		back.Parent = btn
		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(1, 0)
		bc.Parent = back
		local grad = Instance.new("UIGradient")
		grad.Rotation = 0
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.000, 0),
			NumberSequenceKeypoint.new(0.150, 0.09),
			NumberSequenceKeypoint.new(0.320, 0.30),
			NumberSequenceKeypoint.new(0.500, 0.52),
			NumberSequenceKeypoint.new(0.680, 0.74),
			NumberSequenceKeypoint.new(0.850, 0.93),
			NumberSequenceKeypoint.new(1.000, 1),
		})
		grad.Parent = back
		local lift = Instance.new("Frame")
		lift.Name = UUID.Static("PillLift")
		lift.BorderSizePixel = 0
		lift.BackgroundColor3 = Color3.new(1, 1, 1)
		lift.BackgroundTransparency = 1
		lift.Size = UDim2.fromScale(1, 1)
		lift.ZIndex = 1501
		lift.Parent = btn
		local liftCorner = Instance.new("UICorner")
		liftCorner.CornerRadius = UDim.new(1, 0)
		liftCorner.Parent = lift
		local icon = Instance.new("ImageLabel")
		icon.Name = UUID.Static("PillIcon")
		icon.BorderSizePixel = 0
		icon.BackgroundTransparency = 1
		icon.Image = tabIconImage(tab)
		icon.ImageColor3 = isActive and (t.ActiveTabIconColor or Color3.fromRGB(255, 255, 255))
			or (t.InactiveTabIconColor or Color3.fromRGB(200, 200, 200))
		icon.ImageTransparency = isActive and (t.ActiveTabIconTransparency or 0.08)
			or (t.InactiveTabIconTransparency or 0.5)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromOffset(18, 18)
		icon.ZIndex = 1502
		icon.Parent = btn
		local hovered = false
		btn.MouseEnter:Connect(function()
			hovered = true
			Tween.Play(btnScale, "HoverIn", { Scale = 1.18 })
			Tween.Play(lift, "Lift", { BackgroundTransparency = 0.95 })
			tooltip:ShowAt(btn, tab.Name, pillTooltipSide(), 11)
		end)
		btn.MouseLeave:Connect(function()
			hovered = false
			Tween.Play(btnScale, "HoverOut", { Scale = 1 })
			Tween.Play(lift, "Lift", { BackgroundTransparency = 1 })
			tooltip:Hide()
		end)
		btn.MouseButton1Down:Connect(function()
			Tween.Play(btnScale, "PressIn", { Scale = (hovered and 1.18 or 1) * 0.94 })
		end)
		btn.MouseButton1Up:Connect(function()
			Tween.Play(btnScale, "PressOut", { Scale = hovered and 1.18 or 1 })
		end)
		btn.MouseButton1Click:Connect(function()
			if type(tab.IsLocked) == "function" and tab:IsLocked() then
				return
			end
			if self.SettingsPages then
				self.SettingsPages.Visible = false
			end
			if self.TabContent then
				self.TabContent.Visible = true
			end
			if self.TabGroup then
				self.TabGroup:SetActiveTab(tab)
			end
			if tab and tab.FadeLayer then
				tab.FadeLayer.Visible = true
				PageFade.Snap(tab.FadeLayer, 0)
			end
			restoreWindow()
		end)
		pillButtonByTab[tab] = btn
		stylePillButton(btn, tab, t, isActive)
	end

	local function buildPill(themeOverride)
		local t = themeOverride or self._theme or theme
		tooltip:SetTheme(t)
		stylePillContainer(t)
		if not self.TabGroup then
			return
		end
		local live = {}
		for _, tab in ipairs(self.TabGroup.Tabs) do
			live[tab] = true
		end
		for tab, btn in pairs(pillButtonByTab) do
			if not live[tab] then
				btn:Destroy()
				pillButtonByTab[tab] = nil
			end
		end
		for i, tab in ipairs(self.TabGroup.Tabs) do
			local btn = pillButtonByTab[tab]
			if not btn then
				createPillButton(tab, i, t)
			else
				btn.LayoutOrder = i
				stylePillButton(btn, tab, t, tab == self.TabGroup.ActiveTab)
			end
		end
		updatePillSize()
	end

	self._refreshPill = buildPill

	local minimizeState = "shown"

	-- Page layers are skipped by the shell fade, so minimize and restore fade them explicitly.
	local minimizedPageLayers = {}

	local function visiblePageLayer()
		local settingsGroup = self.SettingsTabGroup
		if self.SettingsPages and self.SettingsPages.Visible and settingsGroup and settingsGroup.ActiveTab then
			return settingsGroup.ActiveTab.FadeLayer
		end
		local tab = self.TabGroup and self.TabGroup.ActiveTab
		return tab and tab.FadeLayer or nil
	end

	minimizeWindow = function()
		if minimizeState ~= "shown" then
			return
		end
		minimizeState = "minimizing"
		self._minimized = true
		ScrollBar.DismissAll()
		if self._popover then
			self._popover:Hide()
		end
		Sound.Play("UIClose")
		self._windowFaded = true
		buildPill()
		table.clear(minimizedPageLayers)
		local activeLayer = visiblePageLayer()
		if activeLayer and activeLayer.Visible then
			minimizedPageLayers[#minimizedPageLayers + 1] = activeLayer
			PageFade.Hide(activeLayer, false, nil, windowFadePreset())
		end
		PageFade.Hide(MainFrame, false, function()
			MainFrame.Visible = false
			-- Components retract after the window is invisible, so the collapse is never in plain sight.
			PageAwareness.Refresh(self, true)
			pillHovered = false
			pill.Visible = true
			pill.BackgroundTransparency = 0.05
			pill.GroupTransparency = 1
			pillScale.Scale = 0.7
			PageFade.FadeDecorations(pill, true, true)
			Tween.Play(pill, "Fast", { GroupTransparency = PILL_REST_GROUP })
			PageFade.FadeDecorations(pill, false, false)
			Tween.Play(pillScale, "HoverIn", { Scale = PILL_REST_SCALE })
			applyPillShadow()
			applyPillStroke()
			minimizeState = "hidden"
		end, windowFadePreset())
	end

	restoreWindow = function()
		if minimizeState ~= "hidden" then
			return
		end
		minimizeState = "restoring"
		self._minimized = false
		Sound.Play("UIOpen")
		tooltip:Hide()
		MainFrame.Visible = true
		ScrollBar.RestoreAll()
		-- Components settle before the fade starts so the opening fade restores a settled page.
		PageAwareness.Refresh(self, true)
		for _, layer in ipairs(minimizedPageLayers) do
			if layer.Parent then
				PageFade.Show(layer, false, nil, windowFadePreset())
			end
		end
		table.clear(minimizedPageLayers)
		local activeLayer = visiblePageLayer()
		if activeLayer then
			activeLayer.Visible = true
			PageFade.Show(activeLayer, false, nil, windowFadePreset())
		end
		PageFade.Show(MainFrame, false, function()
			self._windowFaded = false
			minimizeState = "shown"
		end, windowFadePreset())
		pillHovered = false
		applyPillShadow()
		applyPillStroke()
		Tween.Play(pill, "Fast", { GroupTransparency = 1 })
		PageFade.FadeDecorations(pill, true, false)
		Tween.Play(pillScale, "Fast", { Scale = 0.85 })
		task.delay(0.3, function()
			if self._destroyed or not pill.Parent then
				return
			end
			pill.Visible = false
			pillScale.Scale = 1
			pillHovered = false
			applyPillShadow()
			applyPillStroke()
		end)
	end

	self.ToggleMinimize = function()
		if self._destroyed then
			return
		end
		if minimizeState == "shown" then
			minimizeWindow()
		elseif minimizeState == "hidden" then
			restoreWindow()
		end
	end

	MinimizeButton.MouseButton1Click:Connect(function()
		self.ToggleMinimize()
	end)

	minimizeKeyConnection = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if input.KeyCode.Name == self._minimizeKey and self.ToggleMinimize then
			self.ToggleMinimize()
		end
	end)

	self.ResetLayout = function()
		if cancelResize then
			cancelResize()
		end
		Tween.Play(MainFrame, minimizePreset(), {
			Size = startSize,
			Position = startPosition,
		})
	end

	local preMaxSize = MainFrame.Size
	local preMaxPosition = MainFrame.Position
	MaximizeButton.MouseButton1Click:Connect(function()
		if cancelResize then
			cancelResize()
		end
		local isFull = MainFrame.Size.X.Scale >= 0.999 and MainFrame.Size.Y.Scale >= 0.999
		if isFull then
			Tween.Play(MainFrame, "Fast", {
				Size = preMaxSize,
				Position = preMaxPosition,
			})
		else
			preMaxSize = MainFrame.Size
			preMaxPosition = MainFrame.Position
			Tween.Play(MainFrame, "Fast", {
				Size = UDim2.fromScale(1, 1),
				Position = UDim2.fromScale(0, 0),
			})
		end
	end)

	self._teardown = function()
		if self._destroyed then
			return
		end
		self._destroyed = true

		if dragInputConnection then
			dragInputConnection:Disconnect()
			dragInputConnection = nil
		end
		if dragStepConnection then
			dragStepConnection:Disconnect()
			dragStepConnection = nil
		end
		if resizeInputConnection then
			resizeInputConnection:Disconnect()
			resizeInputConnection = nil
		end
		if cancelResize then
			cancelResize()
		end
		LayoutBatch.Release(self)
		if minimizeKeyConnection then
			minimizeKeyConnection:Disconnect()
			minimizeKeyConnection = nil
		end
		if inputEndedConnection then
			inputEndedConnection:Disconnect()
			inputEndedConnection = nil
		end
		clockStopped = true

		PageAwareness.Detach(self)

		SettingsStore.Flush()
		if self.ConfigManager then
			self.ConfigManager:Flush()
			self.ConfigManager:Destroy()
			self.ConfigManager = nil
		end
		if self.TabGroup and self.TabGroup.Destroy then
			self.TabGroup:Destroy()
		end
		if self.SettingsTabGroup and self.SettingsTabGroup.Destroy then
			self.SettingsTabGroup:Destroy()
		end
		if self._premiumItems then
			for _, item in ipairs(self._premiumItems) do
				if type(item) == "table" then
					if item._premiumOwner == self then
						item._premiumOwner = nil
					end
					Lockable.Detach(item)
				end
			end
			self._premiumItems = nil
		end
		premiumState[self] = nil

		Tween.StopSpinsUnder(ScreenGui)
		Tween.CancelAllUnder(ScreenGui)

		if self.Aurora then
			self.Aurora:Destroy()
			self.Aurora = nil
		end

		if self._notification then
			self._notification:Destroy()
			self._notification = nil
		end
		if self._dropdownPopups then
			for _, popup in pairs(self._dropdownPopups) do
				popup:Destroy()
			end
			self._dropdownPopups = nil
		end
		if self._colorPickerPopups then
			for _, popup in pairs(self._colorPickerPopups) do
				popup:Destroy()
			end
			self._colorPickerPopups = nil
		end
		if self._toasts then
			for i = #self._toasts, 1, -1 do
				local toast = self._toasts[i]
				if toast and toast.Destroy then
					toast:Destroy()
				end
			end
			self._toasts = nil
		end
		self._activePopUp = nil
		self._popover = nil
	end

	local function doClose()
		self:Destroy()
	end

	CloseButton.MouseButton1Click:Connect(function()
		if not SettingsStore.Get("ConfirmClose") then
			doClose()
			return
		end
		local appName = (ScriptName.Text ~= "" and ScriptName.Text) or "the UI"
		self:UINotification({
			Title = string.format("Close %s?", appName),
			Description = string.format('Are you sure you want to <font color="#FF0000">close</font> %s?', appName),
			TitleColor = Color3.fromRGB(255, 0, 0),
			ConfirmText = "Yes, close it",
			CancelText = "No, keep it open",
			OnConfirm = doClose,
		})
	end)

	self.TabGroup = TabGroup.new(self, theme)
	self.SettingsTabGroup = SettingsTabGroup.new(self, theme)
	PageAwareness.Attach(self)

	self.ConfigManager = ConfigManager.new(self)

	SettingsSystem.BuildDefaultPages(self)

	if type(Settings.SettingsPages) == "table" then
		for _, page in ipairs(Settings.SettingsPages) do
			local tab = self.SettingsTabGroup:Tab({
				Name = page.Name or "Settings",
				Icon = page.Icon,
				Active = page.Active,
				Locked = page.Locked == true,
				LockReason = page.LockReason,
			})
			if type(page.Build) == "function" then
				tab:Scroller()
				page.Build(self, tab)
			end
		end
	end

	if Settings.DefaultSettingsPage then
		self.SettingsTabGroup:SetActiveTabByName(Settings.DefaultSettingsPage)
	end

	ThemeManager.ApplyTheme(self, theme)

	Sound.Play("UIStart")
	local startupTab = self.TabGroup and self.TabGroup.ActiveTab
	if startupTab and startupTab.FadeLayer then
		startupTab.FadeLayer.Visible = true
		PageFade.Show(startupTab.FadeLayer, false, nil, PageFade.WINDOW_PRESET)
	end
	PageFade.Snap(MainFrame, 1)
	PageFade.Show(MainFrame, false, nil, PageFade.WINDOW_PRESET)

	self.GetActivePage = function(me)
		if me.SettingsPages and me.SettingsPages.Visible then
			local stab = me.SettingsTabGroup and me.SettingsTabGroup.ActiveTab
			return stab and stab.Page or nil
		end
		local tab = me.TabGroup and me.TabGroup.ActiveTab
		return tab and tab.ContentScroller or nil
	end

	self.ApplySearch = function(me)
		local text = me.SearchBox and me.SearchBox.Text or ""
		if text == "" then
			SearchFilter.ClearAll()
			return
		end
		local page = me:GetActivePage()
		if not page then
			return
		end
		SearchFilter.Apply(page, text, me._theme)
	end

	ThemeManager.BindColor(MainFrame, "BackgroundColor3", "WindowColor")
	ThemeManager.BindTransparency(MainFrame, "BackgroundTransparency", "WindowTransparency")
	ThemeManager.BindColor(ContentBackground, "BackgroundColor3", "ContentBackgroundColor")
	ThemeManager.BindTransparency(ContentBackground, "BackgroundTransparency", "ContentBackgroundTransparency")
	ThemeManager.BindColor(Sidebar, "BackgroundColor3", "SidebarColor")
	ThemeManager.BindTransparency(Sidebar, "BackgroundTransparency", "SidebarTransparency")
	ThemeManager.BindColor(MainFrameShadow, "Color", "MainframeShadowColor")
	ThemeManager.BindColor(ResizeButton, "ImageColor3", "TitleTextColor")
	for _, ctrl in ipairs({ MinimizeButton, MaximizeButton, CloseButton }) do
		if ctrl then
			ThemeManager.BindColor(ctrl, "ImageColor3", "WindowControlColor")
		end
	end
	ThemeManager.BindColor(PageTitle, "TextColor3", "TitleTextColor")
	ThemeManager.BindColor(PageTitleDivider, "BackgroundColor3", "TertiaryColor")
	ThemeManager.BindTransparency(PageTitleDivider, "BackgroundTransparency", "SectionDividerTransparency")
	ThemeManager.BindColor(SearchBar, "BackgroundColor3", "SearchBarBackgroundColor")
	ThemeManager.BindColor(SearchBox, "TextColor3", "PrimaryTextColor")
	ThemeManager.BindTransparency(SearchBox, "TextTransparency", "PrimaryTextTransparency")
	ThemeManager.BindColor(SearchBox, "PlaceholderColor3", "SecondaryTextColor")
	ThemeManager.BindColor(SearchIcon, "ImageColor3", "SecondaryColor")
	ThemeManager.BindColor(SearchBoxStroke, "Color", "StrokeColor")
	ThemeManager.BindColor(SearchBarBottomDivider, "BackgroundColor3", "TertiaryColor")
	ThemeManager.BindColor(SidebarDivider, "BackgroundColor3", "TertiaryColor")
	ThemeManager.BindColor(SettingsButton, "ImageColor3", "AccentColor")
	ThemeManager.BindColor(ScriptName, "TextColor3", "TitleTextColor")
	ThemeManager.BindColor(Username, "TextColor3", "TitleTextColor")
	ThemeManager.BindColor(DisplayName, "TextColor3", "TitleTextColor")
	ThemeManager.BindColor(TimeLabel, "TextColor3", "TitleTextColor")
	ThemeManager.BindColor(pill, "BackgroundColor3", "PopupBackgroundColor")
	ThemeManager.BindColor(pillStroke, "Color", "StrokeColor")
	ThemeManager.BindColor(pillShadow, "Color", "PopupShadowColor")

	self.ApplyTheme = function(me, newTheme)
		local t = ThemeManager.GetTheme(newTheme)
		me._theme = t
		restampThemeGradients(t)

		refreshWallpapers(t)

		local searchFocused = SearchBar:GetAttribute(UUID.Static("IsSearchFocused"))
		SearchBarShadow.Color = t.PopupShadowColor or t.NotificationShadowColor or SearchBarShadow.Color
		if searchFocused then
			SearchBar.BackgroundTransparency = t.SearchBarBackgroundTransparency or 0
			SearchBoxStroke.Transparency = t.StrokeTransparency or 0.95
			SearchBarShadow.Transparency = 0.45
		else
			SearchBar.BackgroundTransparency = 1
			SearchBoxStroke.Transparency = 1
			SearchBarShadow.Transparency = 1
		end

		if me._refreshPill then
			me._refreshPill(t)
		end

		if tooltip and tooltip.SetTheme then
			tooltip:SetTheme(t)
		end

		local function refreshPopups(popups)
			if not popups then
				return
			end
			for id, popup in pairs(popups) do
				if popup.ApplyTheme then
					popup:ApplyTheme(t)
				elseif popup.Destroy then
					popup:Destroy()
					popups[id] = nil
				end
			end
		end
		refreshPopups(me._dropdownPopups)
		refreshPopups(me._colorPickerPopups)

		if me._notification then
			if me._notification.ApplyTheme then
				me._notification:ApplyTheme(t)
			else
				me._notification:Destroy()
				me._notification = nil
			end
		end

		if me._toasts then
			for i = #me._toasts, 1, -1 do
				local toast = me._toasts[i]
				if toast and toast.Root then
					if toast.ApplyTheme then
						toast:ApplyTheme(t)
					end
				else
					table.remove(me._toasts, i)
				end
			end
		end

		-- Re-highlight the filtered page on a theme switch and reapply if it missed the query.
		SearchFilter.RefreshTheme(t, me.Base)
		if me.SearchBox and me.SearchBox.Text ~= "" and me.ApplySearch then
			local page = me:GetActivePage()
			if page and SearchFilter.GetQuery(page) ~= string.lower(me.SearchBox.Text) then
				me:ApplySearch()
			end
		end
	end

	self:ApplyTheme(theme)

	do
		local win = self

		local function makeChangelog(entries, version, title, storeKey)
			local changelog = Changelog.new(PopUpsLayer, {
				Theme = theme,
				Version = version,
				Title = title,
				Entries = entries,
			})
			function changelog.Show(me)
				if me.IsOpen or not me.Popup or not me.Popup.Parent then
					return
				end
				win:_claimPopup(me)
				if version ~= "" then
					SettingsStore.Set(storeKey, version)
				end
				me:Open()
			end
			return changelog
		end

		local uiVersion = UIChangelog.Version or ""
		local uiChangelog
		local uiDue = false
		if type(UIChangelog.Entries) == "table" and UIChangelog.Entries[1] ~= nil then
			uiChangelog = makeChangelog(UIChangelog.Entries, uiVersion, "Aetheris Changelog", "UIChangeLogVersion")
			self._uiChangelog = uiChangelog
			self.AetherisChangelog = uiChangelog
			uiDue = uiVersion ~= "" and SettingsStore.Get("UIChangeLogVersion") ~= uiVersion
		end

		local entries = Settings.Changelog
		local scriptVersion = Settings.Version
		if type(scriptVersion) ~= "string" then
			scriptVersion = ""
		end
		local scriptChangelog
		local scriptDue = false
		if type(entries) == "table" and entries[1] ~= nil then
			scriptChangelog = makeChangelog(entries, scriptVersion, "Changelog", "ChangelogVersion")
			self._changelog = scriptChangelog
			self.Changelog = scriptChangelog
			scriptDue = scriptVersion ~= "" and SettingsStore.Get("ChangelogVersion") ~= scriptVersion
		end

		if uiDue then
			uiChangelog.OnClose = function(reason)
				uiChangelog.OnClose = nil
				if reason == "user" and scriptDue and win._changelog == scriptChangelog then
					scriptChangelog:Show()
				end
			end
			task.delay(1, function()
				if not win._destroyed and win._uiChangelog == uiChangelog then
					uiChangelog:Show()
				end
			end)
		elseif scriptDue then
			task.delay(1, function()
				if not win._destroyed and win._changelog == scriptChangelog then
					scriptChangelog:Show()
				end
			end)
		end
	end

	task.defer(function()
		if self.ConfigManager and not self._destroyed then
			self.ConfigManager:AutoLoad()
		end
	end)

	activeWindows[self] = true
	return self
end

function Window:SetTitle(text)
	self.ScriptName.Text = text
end

function Window:IsPremium()
	local state = premiumState[self]
	return state ~= nil and state.verified == true
end

function Window:IsPremiumMode()
	local state = premiumState[self]
	return state ~= nil and state.mode == true
end

function Window:_premiumLockReason()
	local state = premiumState[self]
	return (state and state.reason) or "Requires premium access"
end

-- Premium marks are presentation locks. A client-side lock is a convenience,
-- never access control; only the key verification result gates IsPremium.
function Window:_registerPremium(item)
	if type(item) ~= "table" or type(item._SetLockSource) ~= "function" then
		return item
	end
	if item._premiumOwner == self then
		return item
	end
	item._premiumOwner = self
	self._premiumItems = self._premiumItems or {}
	table.insert(self._premiumItems, item)
	local state = premiumState[self]
	item:_SetLockSource("premium", not (state and state.mode), self:_premiumLockReason())
	return item
end

function Window:_ensureUnlockedActiveTab()
	local main = self.TabGroup
	if main and main.ActiveTab and main.ActiveTab:IsLocked() then
		for _, tab in ipairs(main.Tabs) do
			if not tab:IsLocked() then
				main:SetActiveTab(tab)
				break
			end
		end
	end
	local settings = self.SettingsTabGroup
	if settings and settings.ActiveTab and settings.ActiveTab:IsLocked() then
		for _, tab in ipairs(settings.Tabs) do
			if not tab:IsLocked() then
				settings:SetActiveTab(tab)
				break
			end
		end
	end
end

function Window:SetPremiumMode(enabled)
	local state = premiumState[self]
	if not state then
		return false
	end
	-- Turning premium mode on needs the verified key result; turning it off is
	-- always allowed. This only hides or shows presentation locks.
	if enabled == true and not state.verified then
		return false
	end
	state.mode = enabled == true
	local locked = not state.mode
	local reason = self:_premiumLockReason()
	self._premiumItems = self._premiumItems or {}
	for _, item in ipairs(self._premiumItems) do
		if type(item) == "table" and type(item._SetLockSource) == "function" then
			item:_SetLockSource("premium", locked, reason)
		end
	end
	self:_ensureUnlockedActiveTab()
	if self._refreshPill then
		self._refreshPill()
	end
	return state.mode
end

function Window:Close()
	self:Destroy()
end

function Window:NavigateTo(name)
	if type(name) ~= "string" or name == "" then
		return false
	end
	local settingsGroup = self.SettingsTabGroup
	local settingsTab
	if settingsGroup then
		for _, candidate in ipairs(settingsGroup.Tabs) do
			if candidate.Name == name then
				settingsTab = candidate
				break
			end
		end
	end
	if settingsTab then
		if type(settingsTab.IsLocked) == "function" and settingsTab:IsLocked() then
			return false
		end
		local fromMain = self.SettingsPages ~= nil and not self.SettingsPages.Visible
		local same = settingsGroup.ActiveTab == settingsTab
		if fromMain then
			local currentMain = self.TabGroup and self.TabGroup.ActiveTab
			if currentMain and currentMain.ContentScroller then
				PageAwareness.SetActiveIn(currentMain.ContentScroller, false, true)
			end
		end
		if self.TabContent then
			self.TabContent.Visible = false
		end
		if self.SettingsPages then
			self.SettingsPages.Visible = true
		end
		settingsGroup:SetActiveTab(settingsTab)
		settingsGroup:RefreshTitle()
		if fromMain and same then
			PageAwareness.Refresh(self)
		end
		return true
	end
	local tabGroup = self.TabGroup
	local tab
	if tabGroup then
		for _, candidate in ipairs(tabGroup.Tabs) do
			if candidate.Name == name then
				tab = candidate
				break
			end
		end
	end
	if tab then
		if type(tab.IsLocked) == "function" and tab:IsLocked() then
			return false
		end
		local wasSettings = self.SettingsPages ~= nil and self.SettingsPages.Visible
		local same = tabGroup.ActiveTab == tab
		if wasSettings then
			local activeSettings = settingsGroup and settingsGroup.ActiveTab
			if activeSettings and activeSettings.Page then
				PageAwareness.SetActiveIn(activeSettings.Page, false, true)
			end
		end
		if self.SettingsPages then
			self.SettingsPages.Visible = false
		end
		if self.TabContent then
			self.TabContent.Visible = true
		end
		tabGroup:SetActiveTab(tab)
		tabGroup:SyncTitle()
		if wasSettings and same then
			PageAwareness.Refresh(self)
		end
		return true
	end
	return false
end

function Window:CopyToClipboard(text, label)
	if type(text) ~= "string" or text == "" then
		return false
	end
	local copied = false
	if type(setclipboard) == "function" then
		copied = pcall(setclipboard, text)
	end
	self:Toast({
		Title = copied and "Copied" or "Copy failed",
		Description = copied
				and ((label and label ~= "") and (label .. " copied to clipboard") or "Copied to clipboard")
			or "Your executor does not support setclipboard.",
		Duration = 2.5,
	})
	return copied
end

function Window:SetTheme(themeInput, silent)
	if not silent and not Lockable.IsSilent() then
		Sound.Play("ThemeChange")
	end
	if type(themeInput) == "string" then
		self._themeName = themeInput
		SettingsStore.Set("Theme", themeInput)
	elseif type(themeInput) == "table" then
		if type(themeInput.Name) == "string" and themeInput.Name ~= "" then
			self._themeName = themeInput.Name
		end
	end
	ThemeManager.UpdateTheme(self, themeInput)
	if self.ConfigManager then
		self.ConfigManager:NotifyChanged()
	end
end

function Window:SetFont(asset)
	local oldAsset = Constants.FontAsset
	local newAsset = Constants.SetFontAsset(asset)
	SettingsStore.Set("Font", asset)
	if newAsset == oldAsset then
		return
	end
	local base = self.Base
	if not base then
		return
	end
	for _, d in ipairs(base:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
			local ff = d.FontFace
			if ff and ff.Family == oldAsset then
				d.FontFace = Font.new(newAsset, ff.Weight, ff.Style)
			end
		end
	end
	Hyperlinks.RefreshFonts()
end

function Window:OnDestroy(callback)
	if type(callback) ~= "function" then
		warn("[Aetheris] Window:OnDestroy expects a function")
		return
	end
	self._destroyCallbacks = self._destroyCallbacks or {}
	table.insert(self._destroyCallbacks, callback)
end

function Window:Destroy()
	if self._destroyed or self._destroying then
		return
	end
	self._destroying = true

	if self._destroyCallbacks then
		local callbacks = self._destroyCallbacks
		self._destroyCallbacks = nil
		for _, callback in ipairs(callbacks) do
			local ok, err = pcall(callback)
			if not ok then
				warn("[Aetheris] OnDestroy callback errored: " .. tostring(err))
			end
		end
	end

	local closePreset = self.AnimationStyle == "Snappy" and "FadeOut" or "WindowFade"

	Sound.Play("UIClose")

	if self._changelog then
		self._changelog:Destroy()
		self._changelog = nil
		self.Changelog = nil
	end
	if self._uiChangelog then
		self._uiChangelog:Destroy()
		self._uiChangelog = nil
		self.AetherisChangelog = nil
	end
	self:HidePopups()
	local popover = self._popover
	if popover then
		popover:Destroy()
		self._popover = nil
		if self._activePopUp == popover then
			self._activePopUp = nil
		end
	end

	if self._teardown then
		self._teardown()
	end

	self.MainFrame:SetAttribute(UUID.Static("SkipFadeRoots"), false)
	if self.MainFrameShadow then
		Tween.Play(self.MainFrameShadow, closePreset, { Transparency = 1 })
	end
	local closed = false
	local signalAlive = true
	local closeSignal = Instance.new("BindableEvent")
	local closeConn = closeSignal.Event:Connect(function()
		closed = true
	end)
	local function settle()
		if not signalAlive or closed then
			return
		end
		closeSignal:Fire()
	end
	PageFade.Hide(self.MainFrame, false, settle, closePreset)
	-- Bounded wait: finish immediately, or at most 1.5 s if the fade callback never runs.
	local timeout = task.delay(1.5, settle)
	if not closed then
		closeSignal.Event:Wait()
	end
	pcall(task.cancel, timeout)
	signalAlive = false
	closeConn:Disconnect()
	closeSignal:Destroy()
	Tween.CancelAll(self.MainFrame)
	if self.Base then
		self.Base:Destroy()
	end
	self.Base = nil
	activeWindows[self] = nil
	if next(activeWindows) == nil then
		Sound.ReleaseAll()
	end
end

function Window:Tab(name, icon, opts)
	local options = table.clone(type(opts) == "table" and opts or {})
	options.Name = name
	options.Icon = icon
	local tab = self.TabGroup:Tab(options)
	if self._refreshPill then
		self._refreshPill()
	end
	return tab
end

function Window:Plugins(name, icon, opts)
	local options = table.clone(opts or {})
	local tabName = name or options.Title or "Plugins"
	options.Title = options.Title or tabName
	local tab = self.TabGroup:Tab({
		Name = tabName,
		Icon = icon,
		FullWidth = true,
	})
	if self._refreshPill then
		self._refreshPill()
	end
	local HubUI = require("../Hub/HubUI")
	local page, err = HubUI.new(self, tab, options)
	if not page then
		return nil, err
	end
	self:OnDestroy(function()
		page:Destroy()
	end)
	return page
end

function Window:Divider()
	return self.TabGroup:Divider()
end

function Window:UINotification(Settings)
	if type(Settings) ~= "table" then
		warn("[Window:UINotification] Settings is not a table, defaulting to {}")
		Settings = {}
	end

	if self._notification then
		if self._activePopUp == self._notification then
			self._activePopUp = nil
		end
		self._notification:Close()
		self._notification:Destroy()
		self._notification = nil
	end

	Settings.Theme = self._theme
	local notification = UINotification.new(self.PopUpsFolder, Settings)
	self._notification = notification
	self:_claimPopup(notification)
	notification:Open()
	return notification
end

local Notification = require("../Popups/Notification")

local function spawnNotification(self, ntype, Settings)
	if self._destroyed then
		return nil
	end
	if type(Settings) ~= "table" then
		Settings = {}
	end
	Settings.Type = ntype
	local notification = Notification.new(self.Notifications, Settings, self._theme)
	if not self._toasts then
		self._toasts = {}
	end
	for i = #self._toasts, 1, -1 do
		local t = self._toasts[i]
		if not (t and t.Root) then
			if t and t.Destroy then
				t:Destroy()
			end
			table.remove(self._toasts, i)
		end
	end
	table.insert(self._toasts, notification)
	notification:Show()
	return notification
end

function Window:Alert(Settings)
	return spawnNotification(self, "Alert", Settings)
end

function Window:Error(Settings)
	return spawnNotification(self, "Error", Settings)
end

function Window:Toast(Settings)
	return spawnNotification(self, "Variable", Settings)
end

function Window:_claimPopup(popup)
	local active = self._activePopUp
	if active and active ~= popup and active.Dismiss then
		active:Dismiss()
	end
	self._activePopUp = popup
end

function Window:DropdownPopUp(id, Settings)
	if type(Settings) ~= "table" then
		warn("[Window:DropdownPopUp] Settings is not a table, defaulting to {}")
		Settings = {}
	end

	Settings.Theme = self._theme
	Settings.Window = self

	if not self._dropdownPopups then
		self._dropdownPopups = {}
	end

	local popup = self._dropdownPopups[id]
	if not popup then
		popup = DropdownPopUp.new(self.PopUpsFolder, Settings, function()
			if self._dropdownPopups then
				self._dropdownPopups[id] = nil
			end
			if self._activePopUp == popup then
				self._activePopUp = nil
			end
		end)
		self._dropdownPopups[id] = popup
	else
		popup:SetContent(Settings)
	end

	if popup then
		self:_claimPopup(popup)
		popup:Open()
		Sound.Play("Notification")
	end
	return popup
end

function Window:ColorPickerPopUp(id, Settings)
	if type(Settings) ~= "table" then
		warn("[Window:ColorPickerPopUp] Settings is not a table, defaulting to {}")
		Settings = {}
	end

	Settings.Theme = self._theme

	if not self._colorPickerPopups then
		self._colorPickerPopups = {}
	end

	local popup = self._colorPickerPopups[id]
	if not popup then
		popup = ColorPickerPopUp.new(self.PopUpsFolder, Settings, function()
			if self._colorPickerPopups then
				self._colorPickerPopups[id] = nil
			end
			if self._activePopUp == popup then
				self._activePopUp = nil
			end
		end)
		self._colorPickerPopups[id] = popup
		popup:SetContent(Settings)
	else
		popup:SetContent(Settings)
	end

	if popup then
		self:_claimPopup(popup)
		popup:Open()
		Sound.Play("Notification")
	end
	return popup
end

function Window:Popover(Settings)
	if type(Settings) ~= "table" then
		warn("[Window:Popover] Settings is not a table, defaulting to {}")
		Settings = {}
	end

	Settings.Theme = self._theme
	Settings.Window = self

	local popup
	popup = Popover.new(self.PopoverLayer, Settings, function()
		if self._popover == popup then
			self._popover = nil
		end
		if self._activePopUp == popup then
			self._activePopUp = nil
		end
	end)
	if self._popover and self._popover ~= popup then
		self._popover:Hide()
	end
	self._popover = popup
	self:_claimPopup(popup)
	popup:Open()
	return popup
end

function Window:HidePopups()
	if self._notification then
		self._notification:Hide()
	end
	local active = self._activePopUp
	if active then
		if active.Hide then
			active:Hide()
		elseif active.Close then
			active:Close()
		end
	end
	self._activePopUp = nil
end

return Window
