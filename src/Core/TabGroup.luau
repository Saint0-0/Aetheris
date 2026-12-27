--[[
	Aetheris/Core/TabGroup.luau

	Owns sidebar tab buttons and their content containers, and keeps the page
	title in sync with the active tab.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("../Utils/Tween")
local Section = require("./Section")
local WallpaperManager = require("../Utils/WallpaperManager")
local ThemeManager = require("../Themes/ThemeManager")
local PageFade = require("../Utils/PageFade")
local PageAwareness = require("../Utils/PageAwareness")
local ScrollBar = require("../Utils/ScrollBar")
local Interaction = require("../Utils/Interaction")
local Lockable = require("../Utils/Lockable")
local SearchFilter = require("./SearchFilter")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")

local BOUNCE_ACTIVE_FROM = 0.92
local BOUNCE_INACTIVE_FROM = 0.96
local BOUNCE_ACTIVE_INFO = TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local BOUNCE_INACTIVE_INFO = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local function titleWrap(resolved)
	return '<font weight="500">' .. resolved .. "</font>"
end

local function setPageTitle(label, tab)
	label.Text = titleWrap(tab.Name)
end
local TabGroup = {}
TabGroup.__index = TabGroup
local TabHandle = {}
TabHandle.__index = TabHandle
function TabHandle:Section(Settings)
	Settings = Settings or {}
	local side = Settings.Side or "Left"
	local column = side == "Left" and self.ColumnLeft or self.ColumnRight
	column = column or self.ColumnLeft or self.ColumnRight or self.ContentScroller
	local section = Section.new(column, Settings, self._theme, self.Window)
	Lockable.SetParent(section, self)
	return section
end
function TabGroup.new(window, theme)
	theme = ThemeManager.GetTheme(theme)
	local self = setmetatable({}, TabGroup)
	self.Window = window
	self._theme = theme or {}
	self.Tabs = {}
	self.ActiveTab = nil
	ThemeManager.Register(self.Window.TabList, self)
	return self
end
function TabGroup:_pauseSpin(gradient)
	if not gradient then
		return
	end
	Tween.SetSpinWanted(gradient, false)
end
function TabGroup:_resumeSpin(gradient, _reset)
	if not gradient then
		return
	end
	if not Tween.SetSpinWanted(gradient, true) then
		Tween.StartSpin(gradient, { Rotation = 360 }, "SpinIdle")
	end
end
function TabGroup:Tab(Settings)
	Settings = Settings or {}
	local name = Settings.Name or "Tab"
	local theme = self._theme or {}
	if not next(theme) then
		theme = ThemeManager.GetTheme(nil)
		self._theme = theme
	end
	local Button = Instance.new("TextButton")
	Button.Name = UUID.Generate("Tab")
	Button.BorderSizePixel = 0
	Button.AutoButtonColor = false
	Button.BackgroundColor3 = theme.InactiveTabButtonColor
	Button.BackgroundTransparency = 1
	Button.Size = UDim2.new(0.849, 0, 0, 40)
	Button.BorderColor3 = Color3.fromRGB(0, 0, 0)
	Button.Text = ""
	Button.LayoutOrder = #self.Tabs + 1
	Button.Parent = self.Window.TabList
	local ButtonCorner = Instance.new("UICorner")
	ButtonCorner.Parent = Button
	-- Bounce the surface only so the text and icon keep one rendered font size.
	local Surface = Instance.new("Frame")
	Surface.Name = UUID.Static("TabSurface")
	Surface.BorderSizePixel = 0
	Surface.BackgroundColor3 = theme.InactiveTabButtonColor
	Surface.BackgroundTransparency = theme.InactiveTabButtonTransparency
	Surface.AnchorPoint = Vector2.new(0.5, 0.5)
	Surface.Position = UDim2.fromScale(0.5, 0.5)
	Surface.Size = UDim2.fromScale(1, 1)
	Surface.BorderColor3 = Color3.fromRGB(0, 0, 0)
	Surface.ZIndex = 1
	Surface.Parent = Button
	local SurfaceCorner = Instance.new("UICorner")
	SurfaceCorner.CornerRadius = ButtonCorner.CornerRadius
	SurfaceCorner.Parent = Surface
	local TabName = Instance.new("TextLabel")
	TabName.Name = UUID.Static("TabName")
	TabName.BorderSizePixel = 0
	TabName.TextSize = 13
	TabName.TextXAlignment = Enum.TextXAlignment.Left
	TabName.TextTransparency = theme.InactiveTabTextTransparency
	TabName.FontFace = Constants.Font(Enum.FontWeight.Medium)
	TabName.TextColor3 = theme.InactiveTabTextColor
	TabName.BackgroundTransparency = 1
	TabName.AnchorPoint = Vector2.new(0.5, 0.5)
	TabName.Size = UDim2.fromScale(0.636, 0.714)
	TabName.BorderColor3 = Color3.fromRGB(0, 0, 0)
	TabName.Text = name
	TabName.Position = UDim2.fromScale(0.647, 0.5)
	TabName.ZIndex = 2
	TabName.Parent = Button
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
	BackImage.ZIndex = 1
	BackImage.Parent = Surface
	BackImage:SetAttribute(UUID.Static("IsTabBackdrop"), true)
	BackImage.Visible = theme.WallpaperEnabled ~= false
	local BackImageCorner = Instance.new("UICorner")
	BackImageCorner.CornerRadius = UDim.new(0, 6)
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
	local TabImage = Instance.new("ImageLabel")
	TabImage.Name = UUID.Static("TabImage")
	TabImage.BorderSizePixel = 0
	TabImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	TabImage.ImageTransparency = theme.InactiveTabIconTransparency
	TabImage.AnchorPoint = Vector2.new(0, 0.5)
	local iconValue = Settings.Icon
	TabImage.Image = (type(iconValue) == "string" and iconValue ~= "") and iconValue or "rbxassetid://8445470392"
	TabImage.ImageColor3 = theme.InactiveTabIconColor
	TabImage.Size = UDim2.fromOffset(15, 15)
	TabImage.BorderColor3 = Color3.fromRGB(0, 0, 0)
	TabImage.BackgroundTransparency = 1
	TabImage.Position = UDim2.new(0, 15, 0.5, 0)
	TabImage.ZIndex = 2
	TabImage.Parent = Button
	local SelectionStatus = Instance.new("Frame")
	SelectionStatus.Name = UUID.Static("SelectionStatus")
	SelectionStatus.BorderSizePixel = 0
	SelectionStatus.BackgroundColor3 = theme.SecondaryColor
	SelectionStatus.BackgroundTransparency = 1
	SelectionStatus.AnchorPoint = Vector2.new(0.5, 0.5)
	SelectionStatus.Size = UDim2.fromOffset(2, 0)
	SelectionStatus.Position = UDim2.new(0, -5, 0.5, 0)
	SelectionStatus.BorderColor3 = Color3.fromRGB(0, 0, 0)
	SelectionStatus.ZIndex = 2
	SelectionStatus.Parent = Button
	local ContentScroller = Instance.new("ScrollingFrame")
	ContentScroller.Name = UUID.Generate("TabScroller")
	ContentScroller.BorderSizePixel = 0
	ContentScroller.CanvasSize = UDim2.fromScale(0, 0)
	ContentScroller.TopImage = ""
	ContentScroller.BottomImage = ""
	ContentScroller.BackgroundTransparency = 1
	ContentScroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	ContentScroller.ClipsDescendants = false
	ContentScroller.Size = UDim2.fromScale(1, 1)
	ContentScroller.BorderColor3 = Color3.fromRGB(0, 0, 0)
	ContentScroller.Visible = true
	local FadeLayer = PageFade.Layer(self.Window.TabContent, UUID.Generate("TabFade"))
	FadeLayer.Visible = false
	ContentScroller.Parent = FadeLayer
	ScrollBar.Attach(ContentScroller, theme)
	local ContentScrollerPadding = Instance.new("UIPadding")
	ContentScrollerPadding.PaddingTop = UDim.new(0, 5)
	ContentScrollerPadding.PaddingRight = UDim.new(0, 3)
	ContentScrollerPadding.PaddingBottom = UDim.new(0, 5)
	ContentScrollerPadding.Parent = ContentScroller
	local ContentScrollerLayout = Instance.new("UIListLayout")
	ContentScrollerLayout.Padding = UDim.new(0, 12)
	ContentScrollerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	local fullWidth = Settings.FullWidth == true
	ContentScrollerLayout.FillDirection = if fullWidth
		then Enum.FillDirection.Vertical
		else Enum.FillDirection.Horizontal
	ContentScrollerLayout.Parent = ContentScroller
	local ColumnLeft
	local ColumnRight
	if not fullWidth then
		ColumnLeft = Instance.new("Frame")
		ColumnLeft.Name = UUID.Static("Left")
		ColumnLeft.BorderSizePixel = 0
		ColumnLeft.BackgroundTransparency = 1
		ColumnLeft.AutomaticSize = Enum.AutomaticSize.Y
		ColumnLeft.Size = UDim2.new(0.5, -10, 0, 0)
		ColumnLeft.Position = UDim2.fromScale(0.512, 0)
		ColumnLeft.BorderColor3 = Color3.fromRGB(0, 0, 0)
		ColumnLeft.Parent = ContentScroller
		local ColumnLeftLayout = Instance.new("UIListLayout")
		ColumnLeftLayout.Padding = UDim.new(0, 15)
		ColumnLeftLayout.SortOrder = Enum.SortOrder.LayoutOrder
		ColumnLeftLayout.Parent = ColumnLeft
		ColumnRight = Instance.new("Frame")
		ColumnRight.Name = UUID.Static("Right")
		ColumnRight.BorderSizePixel = 0
		ColumnRight.BackgroundTransparency = 1
		ColumnRight.AutomaticSize = Enum.AutomaticSize.Y
		ColumnRight.Size = UDim2.new(0.5, -10, 0, 0)
		ColumnRight.Position = UDim2.fromScale(0.512, 0)
		ColumnRight.LayoutOrder = 1
		ColumnRight.BorderColor3 = Color3.fromRGB(0, 0, 0)
		ColumnRight.Parent = ContentScroller
		local ColumnRightLayout = Instance.new("UIListLayout")
		ColumnRightLayout.Padding = UDim.new(0, 15)
		ColumnRightLayout.SortOrder = Enum.SortOrder.LayoutOrder
		ColumnRightLayout.Parent = ColumnRight
	end
	local tab = setmetatable({
		Window = self.Window,
		Name = name,
		FullWidth = fullWidth,
		Button = Button,
		_surface = Surface,
		_bounceToken = 0,
		TabName = TabName,
		BackImage = BackImage,
		BackImageGradient = BackImageGradient,
		TabImage = TabImage,
		SelectionStatus = SelectionStatus,
		ContentScroller = ContentScroller,
		FadeLayer = FadeLayer,
		ColumnLeft = ColumnLeft,
		ColumnRight = ColumnRight,
		_layout = ContentScrollerLayout,
		_scrollerPadding = ContentScrollerPadding,
		_theme = theme,
	}, TabHandle)
	tab._bgHandle = ThemeManager.BindColor(
		Surface,
		"BackgroundColor3",
		{ Active = "ActiveTabButtonColor", Inactive = "InactiveTabButtonColor" },
		{ state = "Inactive", duration = 0.2 }
	)
	tab._bgTransHandle = ThemeManager.BindTransparency(
		Surface,
		"BackgroundTransparency",
		{ Active = "ActiveTabButtonTransparency", Inactive = "InactiveTabButtonTransparency" },
		{ state = "Inactive", duration = 0.2 }
	)
	tab._nameColorHandle = ThemeManager.BindColor(
		TabName,
		"TextColor3",
		{ Active = "ActiveTabTextColor", Inactive = "InactiveTabTextColor" },
		{ state = "Inactive", duration = 0.2 }
	)
	tab._nameTransHandle = ThemeManager.BindTransparency(
		TabName,
		"TextTransparency",
		{ Active = "ActiveTabTextTransparency", Inactive = "InactiveTabTextTransparency" },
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
	ThemeManager.BindColor(SelectionStatus, "BackgroundColor3", "SecondaryColor")
	Lockable.Attach(tab, {
		Root = Button,
		Style = "tab",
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
	Interaction.Register(Button, function()
		tab._bounceToken = (tab._bounceToken or 0) + 1
		if tab._surface then
			Tween.CancelProperty(tab._surface, "Size")
			tab._surface.Size = UDim2.fromScale(1, 1)
		end
	end)
	Button.MouseButton1Click:Connect(function()
		if tab:IsLocked() then
			return
		end
		local wasSettings = self.Window.SettingsPages.Visible
		self.Window.SettingsPages.Visible = false
		self.Window.TabContent.Visible = true
		if wasSettings then
			PageAwareness.Refresh(self.Window, true)
		end
		self:SetActiveTab(tab)
	end)
	table.insert(self.Tabs, tab)
	if self._compact then
		self:_applyTabCompact(tab, true)
	end
	if (Settings.Active or self.ActiveTab == nil) and not tab:IsLocked() then
		self:SetActiveTab(tab)
	end
	return tab
end
local EXPANDED_COLUMN_SIZE = UDim2.new(0.5, -10, 0, 0)
local EXPANDED_SCROLLER_PAD_RIGHT = UDim.new(0, 3)
local COMPACT_SCROLLER_PAD_RIGHT = UDim.new(0, 10)
function TabGroup:_applyTabCompact(tab, on)
	local layout = tab and tab._layout
	if not layout or not tab.ColumnLeft or not tab.ColumnRight then
		return
	end
	local padding = tab._scrollerPadding
	if on then
		layout.FillDirection = Enum.FillDirection.Vertical
		tab.ColumnLeft.Size = UDim2.fromScale(1, 0)
		tab.ColumnRight.Size = UDim2.fromScale(1, 0)
		tab.ColumnLeft.Position = UDim2.fromScale(0, 0)
		tab.ColumnRight.Position = UDim2.fromScale(0, 0)
		if padding then
			padding.PaddingRight = COMPACT_SCROLLER_PAD_RIGHT
		end
	else
		layout.FillDirection = Enum.FillDirection.Horizontal
		tab.ColumnLeft.Size = EXPANDED_COLUMN_SIZE
		tab.ColumnRight.Size = EXPANDED_COLUMN_SIZE
		tab.ColumnLeft.Position = UDim2.fromScale(0.512, 0)
		tab.ColumnRight.Position = UDim2.fromScale(0.512, 0)
		if padding then
			padding.PaddingRight = EXPANDED_SCROLLER_PAD_RIGHT
		end
	end
end
function TabGroup:SetCompact(on)
	on = on and true or false
	self._compact = on
	for _, tab in ipairs(self.Tabs) do
		self:_applyTabCompact(tab, on)
	end
end
function TabGroup:Divider()
	local theme = self._theme or {}
	local Divider = Instance.new("Frame")
	Divider.Name = UUID.Static("Divider")
	Divider.BorderSizePixel = 0
	Divider.BackgroundColor3 = theme.SectionDividerColor or theme.TertiaryColor
	Divider.BackgroundTransparency = theme.SectionDividerTransparency or 0.5
	Divider.Size = UDim2.new(0.85227, 0, 0, 1)
	Divider.LayoutOrder = #self.Tabs + 1
	Divider.BorderColor3 = Color3.fromRGB(0, 0, 0)
	Divider:SetAttribute(UUID.Static("IsDivider"), true)
	Divider.Parent = self.Window.TabList
	return Divider
end

function TabGroup:_applyTabVisuals(t, active, instant)
	local state = active and "Active" or "Inactive"
	if t._bgHandle then
		t._bgHandle:SetState(state)
	end
	if t._bgTransHandle then
		t._bgTransHandle:SetState(state)
	end
	if t._nameColorHandle then
		t._nameColorHandle:SetState(state)
	end
	if t._nameTransHandle then
		t._nameTransHandle:SetState(state)
	end
	if t._iconColorHandle then
		t._iconColorHandle:SetState(state)
	end
	if t._iconTransHandle then
		t._iconTransHandle:SetState(state)
	end
	local backdrop = if active then 0 else 1
	local selection = if active then 0 else 1
	local selectionSize = if active then UDim2.new(0, 2, 0.7, 0) else UDim2.fromOffset(2, 0)
	t.BackImage:SetAttribute(UUID.Static("ThemeLive_ImageTransparency"), backdrop)
	t.SelectionStatus:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), selection)
	if instant then
		-- A pill switch runs while the window is hidden; the restore fade reads
		-- these attributes, so snap the values instead of tweening into that fade.
		Tween.CancelProperty(t.BackImage, "ImageTransparency")
		Tween.CancelProperty(t.SelectionStatus, "BackgroundTransparency")
		Tween.CancelProperty(t.SelectionStatus, "Size")
		t.BackImage.ImageTransparency = backdrop
		t.SelectionStatus.BackgroundTransparency = selection
		t.SelectionStatus.Size = selectionSize
	else
		Tween.Play(t.BackImage, "Fast", { ImageTransparency = backdrop })
		Tween.Play(t.SelectionStatus, "OnOff", { BackgroundTransparency = selection, Size = selectionSize })
	end
	if active then
		self:_resumeSpin(t.BackImageGradient, true)
	else
		self:_pauseSpin(t.BackImageGradient)
	end
end

function TabGroup:_bounceTab(tab, active, instant)
	local surface = tab and tab._surface
	if not surface then
		return
	end
	tab._bounceToken = (tab._bounceToken or 0) + 1
	Tween.CancelProperty(surface, "Size")
	local w = self.Window
	local allowed = not instant
		and (
			w == nil
			or (
				w._windowFaded ~= true
				and w._minimized ~= true
				and (w.TabContent == nil or w.TabContent.Visible ~= false)
			)
		)
	if not allowed then
		surface.Size = UDim2.fromScale(1, 1)
		return
	end
	local from = if active then BOUNCE_ACTIVE_FROM else BOUNCE_INACTIVE_FROM
	surface.Size = UDim2.fromScale(from, from)
	Tween.Play(surface, if active then BOUNCE_ACTIVE_INFO else BOUNCE_INACTIVE_INFO, { Size = UDim2.fromScale(1, 1) })
end

function TabGroup:SetActiveTab(tab)
	if self._destroyed or tab == nil or (tab.IsLocked and tab:IsLocked()) then
		return false
	end
	local previous = self.ActiveTab
	if previous == tab then
		local title = self.Window and self.Window.PageTitle
		if title then
			setPageTitle(title, tab)
		end
		return true
	end
	self.ActiveTab = tab

	if self.Window and self.Window.HidePopups then
		self.Window:HidePopups()
	end

	if previous and previous.ContentScroller then
		SearchFilter.Clear(previous.ContentScroller)
	end
	local w = self.Window
	if w and w.SearchBox and w.SearchBox.Text ~= "" then
		SearchFilter.Apply(tab.ContentScroller, w.SearchBox.Text, w._theme)
	end

	local title = w and w.PageTitle
	local instant = w ~= nil and w._windowFaded == true
	if previous then
		self:_applyTabVisuals(previous, false, instant)
		self:_bounceTab(previous, false, instant)
	end
	self:_applyTabVisuals(tab, true, instant)
	self:_bounceTab(tab, true, instant)

	if self.Window and self.Window._windowFaded then
		for _, other in ipairs(self.Tabs) do
			if other.FadeLayer then
				local isTarget = (other == tab)
				other.FadeLayer.Visible = isTarget
				if isTarget then
					PageFade.Snap(other.FadeLayer, 0)
				elseif other._shown then
					PageFade.Snap(other.FadeLayer, 1)
				end
			end
		end
		if title then
			setPageTitle(title, tab)
		end
		PageAwareness.QueueRefresh(self.Window, true)
		return true
	end

	if previous == nil then
		PageAwareness.SetActiveIn(tab.ContentScroller, true, true)
		tab.FadeLayer.Visible = true
		PageFade.Snap(tab.FadeLayer, 1)
		PageFade.Show(tab.FadeLayer, false)
		tab._shown = true
		if title then
			setPageTitle(title, tab)
			Tween.Play(title, "Fast", { TextTransparency = 0.4 })
		end
		PageAwareness.QueueRefresh(self.Window, true)
		return true
	end

	PageAwareness.SetActiveIn(tab.ContentScroller, true, true)
	PageAwareness.SetActiveIn(previous.ContentScroller, true, true)
	tab.FadeLayer.Visible = true
	if title then
		setPageTitle(title, tab)
	end
	if not tab._shown then
		tab._shown = true
		PageFade.Snap(tab.FadeLayer, 1)
	end
	PageFade.Crossfade(previous.FadeLayer, tab.FadeLayer, function()
		if previous.FadeLayer then
			previous.FadeLayer.Visible = false
		end
		PageAwareness.SetActiveIn(previous.ContentScroller, false, true)
	end)
	return true
end

function TabGroup:SetActiveTabByName(name)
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

function TabGroup:SyncTitle()
	local w = self.Window
	if w and w.PageTitle and self.ActiveTab then
		setPageTitle(w.PageTitle, self.ActiveTab)
	end
end

function TabGroup:ApplyTheme(newTheme)
	local theme = ThemeManager.GetTheme(newTheme)
	self._theme = theme
	for _, t in ipairs(self.Tabs) do
		t._theme = theme
		WallpaperManager.ApplyThumb(t.BackImage, theme, "Base")
		t.BackImage.Visible = theme.WallpaperEnabled ~= false
	end
	for _, child in ipairs(self.Window.TabList:GetChildren()) do
		if child:GetAttribute(UUID.Static("IsDivider")) then
			child.BackgroundColor3 = theme.SectionDividerColor or theme.TertiaryColor or child.BackgroundColor3
			child.BackgroundTransparency = theme.SectionDividerTransparency or child.BackgroundTransparency
		end
	end
end

function TabGroup:Destroy()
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

return TabGroup
