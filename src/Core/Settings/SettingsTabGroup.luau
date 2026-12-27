--[[
	Aetheris/Core/Settings/SettingsTabGroup.luau

	Docked settings tab bar of circular icon-only buttons over one column per page.
	Owns tab creation, active/inactive bindings and page crossfades.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("../../Utils/Tween")
local Section = require("../Section")
local WallpaperManager = require("../../Utils/WallpaperManager")
local ThemeManager = require("../../Themes/ThemeManager")
local PageFade = require("../../Utils/PageFade")
local PageAwareness = require("../../Utils/PageAwareness")
local ScrollBar = require("../../Utils/ScrollBar")
local Interaction = require("../../Utils/Interaction")
local Lockable = require("../../Utils/Lockable")
local SearchFilter = require("../SearchFilter")
local Constants = require("../../Constants")
local UUID = require("../../Utils/UUID")

local TAB_SIZE = 40
local TAB_HOVER_SCALE = 1.18
local TAB_PRESS_SCALE = 0.94
local BAR_HEIGHT = 56
local BAR_BOTTOM = 2
local TOOLTIP_GAP = 11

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
	local level = if isDark(base) then 0.9 else 0.96
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(level, level, level)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
end

local function settingsTitleWrap(resolved)
	return '<font weight="500">Settings | </font>' .. resolved
end

local SettingsTabGroup = {}
SettingsTabGroup.__index = SettingsTabGroup

local SettingsTabHandle = {}
SettingsTabHandle.__index = SettingsTabHandle

function SettingsTabHandle:Section(Settings)
	Settings = Settings or {}
	local section = Section.new(self._contentParent or self.Page, Settings, self._theme, self.Window, true)
	Lockable.SetParent(section, self)
	return section
end

function SettingsTabHandle:Scroller()
	if self._scroller then
		return self._scroller
	end
	local theme = self._theme or {}
	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = UUID.Static("SettingsScroller")
	scroller.Active = true
	scroller.BorderSizePixel = 0
	scroller.BackgroundTransparency = 1
	scroller.AnchorPoint = Vector2.new(0.5, 0)
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.CanvasSize = UDim2.fromScale(0, 0)
	scroller.Position = UDim2.fromScale(0.5, 0)
	scroller.Size = UDim2.new(1, 0, 1, -Constants.SettingsBottomReserve)
	scroller.BorderColor3 = Color3.fromRGB(0, 0, 0)
	scroller.LayoutOrder = 1
	scroller.Parent = self.Page

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroller

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingLeft = UDim.new(0, 5)
	padding.PaddingRight = UDim.new(0, 15)
	padding.Parent = scroller

	ScrollBar.Attach(scroller, theme)

	self._scroller = scroller
	self._contentParent = scroller
	return scroller
end

function SettingsTabGroup.new(window, theme)
	theme = ThemeManager.GetTheme(theme)
	local self = setmetatable({}, SettingsTabGroup)
	self.Window = window
	self._theme = theme or {}
	self.Tabs = {}
	self.ActiveTab = nil

	self.Bar = Instance.new("Frame")
	self.Bar.Name = UUID.Static("SettingsTabBar")
	self.Bar.BorderSizePixel = 0
	self.Bar.BackgroundColor3 = theme.PopupBackgroundColor or Color3.fromRGB(15, 15, 16)
	self.Bar.BackgroundTransparency = 0
	self.Bar.AnchorPoint = Vector2.new(0.5, 1)
	self.Bar.Position = UDim2.new(0.5, 0, 1, -BAR_BOTTOM)
	self.Bar.Size = UDim2.fromOffset(0, BAR_HEIGHT)
	self.Bar.AutomaticSize = Enum.AutomaticSize.X
	self.Bar.BorderColor3 = Color3.fromRGB(0, 0, 0)
	self.Bar.ZIndex = 2
	self.Bar.Parent = window.SettingsPages

	local barWash = Instance.new("UIGradient")
	stampWash(barWash, self.Bar.BackgroundColor3, theme)
	barWash.Parent = self.Bar
	self._barWash = barWash

	local BarCorner = Instance.new("UICorner")
	BarCorner.CornerRadius = UDim.new(1, 0)
	BarCorner.Parent = self.Bar

	local BarStroke = Instance.new("UIStroke")
	BarStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	BarStroke.Parent = self.Bar
	ThemeManager.BindColor(self.Bar, "BackgroundColor3", "PopupBackgroundColor")
	ThemeManager.BindColor(BarStroke, "Color", "StrokeColor")
	ThemeManager.BindTransparency(BarStroke, "Transparency", "StrokeTransparency")

	local BarLayout = Instance.new("UIListLayout")
	BarLayout.Padding = UDim.new(0, 8)
	BarLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	BarLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	BarLayout.SortOrder = Enum.SortOrder.LayoutOrder
	BarLayout.FillDirection = Enum.FillDirection.Horizontal
	BarLayout.Parent = self.Bar

	local BarPadding = Instance.new("UIPadding")
	BarPadding.PaddingLeft = UDim.new(0, 6)
	BarPadding.PaddingRight = UDim.new(0, 6)
	BarPadding.Parent = self.Bar

	self.Content = Instance.new("Frame")
	self.Content.Name = UUID.Static("SettingsContent")
	self.Content.BorderSizePixel = 0
	self.Content.BackgroundTransparency = 1
	self.Content.AnchorPoint = Vector2.new(0.5, 0.5)
	self.Content.Position = UDim2.fromScale(0.5, 0.5)
	self.Content.Size = UDim2.fromScale(0.983, 1)
	self.Content.BorderColor3 = Color3.fromRGB(0, 0, 0)
	self.Content.Parent = window.SettingsPages

	ThemeManager.Register(self.Bar, self)

	return self
end

function SettingsTabGroup:_pauseSpin(gradient)
	if not gradient then
		return
	end
	Tween.SetSpinWanted(gradient, false)
end

function SettingsTabGroup:_resumeSpin(gradient, _reset)
	if not gradient then
		return
	end
	if not Tween.SetSpinWanted(gradient, true) then
		Tween.StartSpin(gradient, { Rotation = 360 }, "SpinIdle")
	end
end

function SettingsTabGroup:Tab(Settings)
	Settings = Settings or {}
	local name = Settings.Name or "Settings"
	local theme = self._theme or {}

	local Holder = Instance.new("Frame")
	Holder.Name = UUID.Generate()
	Holder.BorderSizePixel = 0
	Holder.BackgroundTransparency = 1
	Holder.Size = UDim2.fromOffset(TAB_SIZE, TAB_SIZE)
	Holder.LayoutOrder = #self.Tabs + 1
	Holder.Parent = self.Bar

	local Button = Instance.new("TextButton")
	Button.Name = UUID.Generate()
	Button.BorderSizePixel = 0
	Button.AutoButtonColor = false
	Button.BackgroundColor3 = theme.InactiveTabButtonColor
	Button.BackgroundTransparency = theme.InactiveTabButtonTransparency
	Button.Size = UDim2.fromScale(1, 1)
	Button.BorderColor3 = Color3.fromRGB(0, 0, 0)
	Button.Text = ""
	Button.Parent = Holder

	local ButtonCorner = Instance.new("UICorner")
	ButtonCorner.CornerRadius = UDim.new(1, 0)
	ButtonCorner.Parent = Button

	local buttonScale = Instance.new("UIScale")
	buttonScale.Scale = 1
	buttonScale.Parent = Button

	local BackImage = Instance.new("ImageLabel")
	BackImage.Name = UUID.Static("BackImage")
	BackImage.BorderSizePixel = 0
	BackImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	BackImage.ImageTransparency = 1
	BackImage.AnchorPoint = Vector2.new(0.5, 0.5)
	WallpaperManager.ApplyThumb(BackImage, theme, "Base")
	BackImage.Size = UDim2.fromScale(1, 1)
	BackImage.BorderColor3 = Color3.fromRGB(0, 0, 0)
	BackImage.BackgroundTransparency = 1
	BackImage.Position = UDim2.fromScale(0.5, 0.5)
	BackImage.Parent = Button
	BackImage:SetAttribute(UUID.Static("IsTabBackdrop"), true)
	BackImage.Visible = theme.WallpaperEnabled ~= false

	local BackImageCorner = Instance.new("UICorner")
	BackImageCorner.CornerRadius = UDim.new(1, 0)
	BackImageCorner.Parent = BackImage

	local BackImageGradient = Instance.new("UIGradient")
	BackImageGradient.Rotation = 0
	BackImageGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.000, 0),
		NumberSequenceKeypoint.new(0.150, 0.09),
		NumberSequenceKeypoint.new(0.320, 0.30),
		NumberSequenceKeypoint.new(0.500, 0.52),
		NumberSequenceKeypoint.new(0.680, 0.74),
		NumberSequenceKeypoint.new(0.850, 0.93),
		NumberSequenceKeypoint.new(1.000, 1),
	})
	BackImageGradient.Parent = BackImage

	local Lift = Instance.new("Frame")
	Lift.Name = UUID.Static("TabLift")
	Lift.BorderSizePixel = 0
	Lift.BackgroundColor3 = Color3.new(1, 1, 1)
	Lift.BackgroundTransparency = 1
	Lift.Size = UDim2.fromScale(1, 1)
	Lift.BorderColor3 = Color3.fromRGB(0, 0, 0)
	Lift.Parent = Button

	local LiftCorner = Instance.new("UICorner")
	LiftCorner.CornerRadius = UDim.new(1, 0)
	LiftCorner.Parent = Lift

	local TabImage = Instance.new("ImageLabel")
	TabImage.Name = UUID.Static("TabImage")
	TabImage.BorderSizePixel = 0
	TabImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	TabImage.ImageTransparency = theme.InactiveTabIconTransparency
	TabImage.AnchorPoint = Vector2.new(0.5, 0.5)
	local iconValue = Settings.Icon
	TabImage.Image = (type(iconValue) == "string" and iconValue ~= "") and iconValue or "rbxassetid://8445470392"
	TabImage.ImageColor3 = theme.InactiveTabIconColor
	TabImage.Size = UDim2.fromOffset(18, 18)
	TabImage.BorderColor3 = Color3.fromRGB(0, 0, 0)
	TabImage.BackgroundTransparency = 1
	TabImage.Position = UDim2.fromScale(0.5, 0.5)
	TabImage.Parent = Button

	local Page = Instance.new("Frame")
	Page.Name = UUID.Generate()
	Page.BorderSizePixel = 0
	Page.BackgroundTransparency = 1
	Page.Size = UDim2.fromScale(1, 1)
	Page.BorderColor3 = Color3.fromRGB(0, 0, 0)
	Page.Visible = true
	local FadeLayer = PageFade.Layer(self.Content, UUID.Generate())
	FadeLayer.Visible = false
	Page.Parent = FadeLayer

	local tab = setmetatable({
		Window = self.Window,
		Name = name,
		Holder = Holder,
		Button = Button,
		BackImage = BackImage,
		BackImageGradient = BackImageGradient,
		TabImage = TabImage,
		Page = Page,
		FadeLayer = FadeLayer,
		_theme = theme,
	}, SettingsTabHandle)
	tab._bgHandle = ThemeManager.BindColor(
		Button,
		"BackgroundColor3",
		{ Active = "ActiveTabButtonColor", Inactive = "InactiveTabButtonColor" },
		{ state = "Inactive", duration = 0.2 }
	)
	tab._bgTransHandle = ThemeManager.BindTransparency(
		Button,
		"BackgroundTransparency",
		{ Active = "ActiveTabButtonTransparency", Inactive = "InactiveTabButtonTransparency" },
		{ state = "Inactive", duration = 0.2 }
	)
	tab._iconColorHandle = ThemeManager.BindColor(
		TabImage,
		"ImageColor3",
		{ Active = "ActiveTabIconColor", Inactive = "InactiveTabIconColor" },
		{ state = "Inactive", duration = 0.2 }
	)
	tab._iconTransHandle = ThemeManager.BindTransparency(
		TabImage,
		"ImageTransparency",
		{ Active = "ActiveTabIconTransparency", Inactive = "InactiveTabIconTransparency" },
		{ state = "Inactive", duration = 0.2 }
	)

	Button.MouseButton1Click:Connect(function()
		if tab:IsLocked() then
			return
		end
		self:SetActiveTab(tab)
	end)

	Button.MouseEnter:Connect(function()
		tab._hovered = true
		Tween.Play(buttonScale, "HoverIn", { Scale = TAB_HOVER_SCALE })
		Tween.Play(Lift, "Lift", { BackgroundTransparency = 0.95 })
		local tip = self.Window and self.Window.Tooltip
		if tip then
			tip:ShowAt(Button, name, "Top", TOOLTIP_GAP)
		end
	end)
	Button.MouseLeave:Connect(function()
		tab._hovered = false
		Tween.Play(buttonScale, "HoverOut", { Scale = 1 })
		Tween.Play(Lift, "Lift", { BackgroundTransparency = 1 })
		local tip = self.Window and self.Window.Tooltip
		if tip then
			tip:Hide()
		end
	end)

	local function heldScale(factor)
		return (tab._hovered and TAB_HOVER_SCALE or 1) * factor
	end
	Button.MouseButton1Down:Connect(function()
		Tween.Play(buttonScale, "PressIn", { Scale = heldScale(TAB_PRESS_SCALE) })
	end)
	Button.MouseButton1Up:Connect(function()
		Tween.Play(buttonScale, "PressOut", { Scale = heldScale(1) })
	end)

	Interaction.Register(Button, function()
		tab._hovered = false
		Tween.CancelAll(buttonScale)
		Tween.CancelAll(Lift)
		buttonScale.Scale = 1
		Lift.BackgroundTransparency = 1
	end)

	Lockable.Attach(tab, {
		Root = Button,
		Style = "iconTab",
		Parent = self.Window,
		OnLockChanged = function(_, locked)
			if locked and self.ActiveTab == tab then
				if self.Window and self.Window._ensureUnlockedActiveTab then
					self.Window:_ensureUnlockedActiveTab()
				end
			end
		end,
	})
	if Settings.Locked == true then
		tab:Lock(Settings.LockReason)
	end

	table.insert(self.Tabs, tab)

	if (Settings.Active or self.ActiveTab == nil) and not tab:IsLocked() then
		self:SetActiveTab(tab)
	end

	return tab
end

function SettingsTabGroup:_applyActiveVisuals(t)
	if t._bgHandle then
		t._bgHandle:SetState("Active")
	end
	if t._bgTransHandle then
		t._bgTransHandle:SetState("Active")
	end
	if t._iconColorHandle then
		t._iconColorHandle:SetState("Active")
	end
	if t._iconTransHandle then
		t._iconTransHandle:SetState("Active")
	end
	local theme = self._theme or {}
	t.BackImage.Visible = theme.WallpaperEnabled ~= false
	Tween.Play(t.BackImage, "Fast", { ImageTransparency = 0 })
	self:_resumeSpin(t.BackImageGradient)
end

function SettingsTabGroup:_applyInactiveVisuals(t)
	if t._bgHandle then
		t._bgHandle:SetState("Inactive")
	end
	if t._bgTransHandle then
		t._bgTransHandle:SetState("Inactive")
	end
	if t._iconColorHandle then
		t._iconColorHandle:SetState("Inactive")
	end
	if t._iconTransHandle then
		t._iconTransHandle:SetState("Inactive")
	end
	Tween.Play(t.BackImage, "Fast", { ImageTransparency = 1 })
	self:_pauseSpin(t.BackImageGradient)
end

function SettingsTabGroup:RefreshTitle()
	local w = self.Window
	if not w or not w.PageTitle then
		return
	end
	local name = self.ActiveTab and self.ActiveTab.Name or "Settings"
	w.PageTitle.Text = settingsTitleWrap(name)
end

function SettingsTabGroup:SetActiveTab(tab)
	if self._destroyed or tab == nil or (tab.IsLocked and tab:IsLocked()) then
		return false
	end
	local previous = self.ActiveTab
	if previous == tab then
		return true
	end
	self.ActiveTab = tab
	self:RefreshTitle()

	if self.Window and self.Window.HidePopups then
		self.Window:HidePopups()
	end

	if previous and previous.Page then
		SearchFilter.Clear(previous.Page)
	end
	local w = self.Window
	if w and w.SearchBox and w.SearchBox.Text ~= "" and tab.Page then
		SearchFilter.Apply(tab.Page, w.SearchBox.Text, w._theme)
	end

	local settingsVisible = w ~= nil and w.SettingsPages ~= nil and w.SettingsPages.Visible and not w._minimized

	if previous == nil then
		if settingsVisible then
			PageAwareness.SetActiveIn(tab.Page, true, true)
			tab.FadeLayer.Visible = true
			PageFade.Snap(tab.FadeLayer, 1)
			PageFade.Show(tab.FadeLayer, false)
			tab._shown = true
			self:_applyActiveVisuals(tab)
			self:_resumeSpin(tab.BackImageGradient, true)
			return true
		end
		tab.FadeLayer.Visible = true
		PageFade.Snap(tab.FadeLayer, 0)
		tab._shown = true
		self:_applyActiveVisuals(tab)
		self:_resumeSpin(tab.BackImageGradient, true)
		return true
	end

	if not settingsVisible then
		previous.FadeLayer.Visible = false
		previous._shown = false
		PageFade.Snap(previous.FadeLayer, 0)
		self:_applyInactiveVisuals(previous)
		tab.FadeLayer.Visible = true
		PageFade.Snap(tab.FadeLayer, 0)
		tab._shown = true
		self:_applyActiveVisuals(tab)
		return true
	end

	self:_applyInactiveVisuals(previous)
	self:_applyActiveVisuals(tab)

	tab.FadeLayer.Visible = true
	PageAwareness.SetActiveIn(tab.Page, true, true)
	PageAwareness.SetActiveIn(previous.Page, true, true)
	if not tab._shown then
		tab._shown = true
		PageFade.Snap(tab.FadeLayer, 1)
	end
	PageFade.Crossfade(previous.FadeLayer, tab.FadeLayer, function()
		if previous.FadeLayer then
			previous.FadeLayer.Visible = false
		end
		PageAwareness.SetActiveIn(previous.Page, false, true)
	end)
	return true
end

function SettingsTabGroup:SetActiveTabByName(name)
	for _, tab in ipairs(self.Tabs) do
		if tab.Name == name then
			if self:SetActiveTab(tab) then
				return tab
			end
			return nil
		end
	end
	return nil
end

function SettingsTabGroup:ApplyTheme(newTheme)
	local theme = ThemeManager.GetTheme(newTheme)
	self._theme = theme
	if self._barWash then
		stampWash(self._barWash, theme.PopupBackgroundColor or Color3.fromRGB(15, 15, 16), theme)
	end
	for _, t in ipairs(self.Tabs) do
		t._theme = theme
		WallpaperManager.ApplyThumb(t.BackImage, theme, "Base")
		t.BackImage.Visible = theme.WallpaperEnabled ~= false
	end
end

function SettingsTabGroup:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	for _, tab in ipairs(self.Tabs or {}) do
		Lockable.Detach(tab)
	end
	self.Tabs = {}
	self.ActiveTab = nil
end

return SettingsTabGroup
