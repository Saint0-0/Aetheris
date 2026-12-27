--[[
	Aetheris/Core/Section.luau

	A card inside a tab column that hosts components. Sections are plain Frames;
	the fade engine captures their contents individually.
	Builders forward the section theme; windowed sections register controls for configs.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Toggle = require("../Components/Toggle")
local Slider = require("../Components/Slider")
local Keybind = require("../Components/Keybind")
local Divider = require("../Components/Divider")
local TextInput = require("../Components/TextInput")
local RadioButtonGroup = require("../Components/RadioButtonGroup")
local Video = require("../Components/Video")
local Viewport = require("../Components/Viewport")
local Status = require("../Components/Status")
local DataTable = require("../Components/DataTable")
local Graph = require("../Components/Graph")
local Dropdown = require("../Components/Dropdown")
local ProgressBar = require("../Components/ProgressBar")
local Stepper = require("../Components/Stepper")
local Carousel = require("../Components/Carousel")
local Button = require("../Components/Button")
local Label = require("../Components/Label")
local Paragraph = require("../Components/Paragraph")
local ColorPicker = require("../Components/ColorPicker")
local LiveStat = require("../Components/LiveStat")
local Console = require("../Components/Console")
local CodeView = require("../Components/CodeView")
local ThemeManager = require("../Themes/ThemeManager")
local Tween = require("../Utils/Tween")
local IconProvider = require("../Utils/IconProvider")
local Lockable = require("../Utils/Lockable")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")

local TweenService = game:GetService("TweenService")

local Section = {}
Section.__index = Section

local CORNER_SECTION = 6
local CHEVRON_EXPANDED = 0
local CHEVRON_COLLAPSED = -90
local SEARCH_EXPANDED_ATTR = UUID.Static("SectionSearchExpanded")
local FOLD_INFO = TweenInfo.new(0.32, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

local function contentHeight(frame)
	if not frame then
		return 0
	end
	local offset = frame.Size.Y.Offset
	if offset > 0 then
		return offset
	end
	local absolute = frame.AbsoluteSize.Y
	if absolute > 0 then
		return absolute
	end
	return 0
end

-- Fallback for a body that has never been laid out while visible.
local function stackedHeight(container, padding)
	if not container then
		return 0
	end
	local total = 0
	local count = 0
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") and child.Visible then
			local height = child.Size.Y.Offset
			if height <= 0 then
				height = child.AbsoluteSize.Y
			end
			if height > 0 then
				total += height
				count += 1
			end
		end
	end
	if count > 1 then
		total += (padding or 0) * (count - 1)
	end
	return total
end

function Section.new(parent, Settings, theme, window, noSave)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	if not theme or type(theme) ~= "table" then
		theme = ThemeManager.GetTheme(nil)
	end
	local self = setmetatable({}, Section)
	self._theme = theme
	self._window = window
	self._noSave = noSave == true
	self._sectionName = Settings.Name or ""
	local hasTitle = Settings.Name ~= nil and Settings.Name ~= ""
	local collapsible = Settings.Collapsible
	if collapsible == nil then
		collapsible = hasTitle
	end
	self.Collapsible = collapsible == true
	self.Collapsed = Settings.Collapsed == true
	if window then
		self._notify = function(s)
			return window:UINotification(s)
		end
		self._openDropdown = function(id, s)
			return window:DropdownPopUp(id, s)
		end
		self._openColorPicker = function(id, s)
			return window:ColorPickerPopUp(id, s)
		end
	end
	-- A plain frame: the fade engine captures each child, so no group texture softens the card.
	local frame = Instance.new("Frame")
	frame.Name = UUID.Generate("Section")
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = theme.SectionBackgroundColor
	frame.BackgroundTransparency = theme.SectionBackgroundTransparency
	frame.ClipsDescendants = true
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Size = UDim2.fromScale(1, 0)
	frame.BorderColor3 = Color3.fromRGB(0, 0, 0)
	frame:SetAttribute(UUID.Static("IsSection"), true)
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.Name = UUID.Static("SectionUICorner")
	corner.CornerRadius = UDim.new(0, CORNER_SECTION)
	corner.Parent = frame
	-- The card body sits in its own frame so the lock overlay can cover the
	-- whole section as a sibling without the list layout treating it as a row.
	local content = Instance.new("Frame")
	content.Name = UUID.Static("SectionContent")
	content.BorderSizePixel = 0
	content.BackgroundTransparency = 1
	content.Size = UDim2.fromScale(1, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.Name = UUID.Static("SectionUIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 10)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = content
	local padding = Instance.new("UIPadding")
	padding.Name = UUID.Static("SectionUIPadding")
	padding.PaddingTop = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 15)
	padding.PaddingLeft = UDim.new(0, 15)
	padding.PaddingBottom = UDim.new(0, 20)
	padding.Parent = content
	self.Frame = frame
	self.Content = content
	self.Layout = layout
	self.Padding = padding
	self.Parent = parent
	if hasTitle then
		local header = Instance.new("TextButton")
		header.Name = UUID.Static("SectionHeader")
		header.BorderSizePixel = 0
		header.BackgroundTransparency = 1
		header.AutoButtonColor = false
		header.Text = ""
		header.Size = UDim2.fromScale(1, 0)
		header.AutomaticSize = Enum.AutomaticSize.Y
		header.LayoutOrder = -1
		header.Active = self.Collapsible
		header.Parent = content

		local title = Instance.new("TextLabel")
		title.Name = UUID.Static("SectionTitle")
		title.BackgroundTransparency = 1
		title.BorderSizePixel = 0
		title.Text = Settings.Name
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextYAlignment = Enum.TextYAlignment.Center
		title.TextSize = 13
		title.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
		title.TextColor3 = theme.TitleTextColor or Color3.fromRGB(255, 255, 255)
		title.TextTransparency = 0.7
		title.AutomaticSize = Enum.AutomaticSize.Y
		title.Size = UDim2.new(1, if self.Collapsible then -22 else 0, 0, 0)
		title.Position = UDim2.fromScale(0, 0)
		title.Parent = header
		self.Title = title
		self.Header = header

		if self.Collapsible then
			local chevron = Instance.new("ImageLabel")
			chevron.Name = UUID.Static("SectionChevron")
			chevron.BorderSizePixel = 0
			chevron.BackgroundTransparency = 1
			chevron.Image = IconProvider.Get("chevron-down", "chevron-right") or ""
			chevron.ImageColor3 = theme.TitleTextColor or Color3.fromRGB(255, 255, 255)
			chevron.ImageTransparency = 0.35
			chevron.AnchorPoint = Vector2.new(1, 0.5)
			chevron.Position = UDim2.fromScale(1, 0.5)
			chevron.Size = UDim2.fromOffset(14, 14)
			chevron.Rotation = if self.Collapsed then CHEVRON_COLLAPSED else CHEVRON_EXPANDED
			chevron.Parent = header
			self.Chevron = chevron
			ThemeManager.BindColor(chevron, "ImageColor3", "TitleTextColor")
			header.MouseButton1Click:Connect(function()
				self:ToggleCollapsed()
			end)
		end
	end

	local body = Instance.new("Frame")
	body.Name = UUID.Static("SectionBody")
	body.BorderSizePixel = 0
	body.BackgroundTransparency = 1
	body.Size = UDim2.fromScale(1, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.LayoutOrder = 0
	body.Parent = content
	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.Name = UUID.Static("SectionBodyLayout")
	bodyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Parent = body
	self.Body = body
	self.BodyLayout = bodyLayout

	ThemeManager.BindColor(frame, "BackgroundColor3", "SectionBackgroundColor")
	ThemeManager.BindTransparency(frame, "BackgroundTransparency", "SectionBackgroundTransparency")
	if self.Title then
		ThemeManager.BindColor(self.Title, "TextColor3", "TitleTextColor")
	end
	-- Keep the cached theme current so components added later inherit the live palette.
	ThemeManager.OnThemeApplied(function(newTheme)
		self._theme = ThemeManager.GetTheme(newTheme)
	end, frame)
	frame:GetAttributeChangedSignal(SEARCH_EXPANDED_ATTR):Connect(function()
		if self._destroyed then
			return
		end
		self:_snapState(self:_isEffectivelyCollapsed())
	end)
	frame.Destroying:Connect(function()
		self._destroyed = true
		self:_abandonFold()
	end)
	Lockable.Attach(self, { Root = frame, Style = "section", CoversDescendants = true })
	if Settings.Locked == true then
		self:Lock(Settings.LockReason)
	end
	if Settings.Premium == true and window and window._registerPremium then
		window:_registerPremium(self)
	end
	self:_snapState(self:_isEffectivelyCollapsed())
	return self
end

function Section:_isSearchExpanded()
	return self.Frame ~= nil and self.Frame:GetAttribute(SEARCH_EXPANDED_ATTR) == true
end

function Section:_isEffectivelyCollapsed()
	return self.Collapsed == true and not self:_isSearchExpanded()
end

function Section:_canAnimate()
	if self._destroyed then
		return false
	end
	local window = self._window
	if window and (window._destroyed or window._minimized) then
		return false
	end
	local frame = self.Frame
	if not frame or not frame.Parent or not frame.Visible then
		return false
	end
	if frame.AbsoluteSize.Y <= 0 then
		return false
	end
	return true
end

function Section:_cancelFold()
	local fold = self._fold
	if not fold then
		return
	end
	if fold.connection then
		fold.connection:Disconnect()
		fold.connection = nil
	end
	if fold.tween then
		fold.tween:Cancel()
		fold.tween = nil
	end
	if fold.arrow then
		fold.arrow:Cancel()
		fold.arrow = nil
	end
end

-- Temporarily wrap the header and body in one clipped slot so the card can
-- shrink to the header and grow back without the rows jumping layout.
function Section:_beginFold()
	local frame = self.Frame
	local body = self.Body
	if not frame or not body or self._destroyed then
		return nil
	end
	local header = self.Header
	-- Expansion needs the real rows visible to measure them.
	body.Visible = true
	local rows = {}
	local closed = 0
	if header then
		table.insert(rows, header)
		closed = contentHeight(header)
	end
	table.insert(rows, body)
	local bodyHeight = contentHeight(body)
	if bodyHeight <= 0 then
		local fallbackPadding = self.BodyLayout and self.BodyLayout.Padding.Offset or 0
		bodyHeight = stackedHeight(body, fallbackPadding)
	end
	local gap = if header and self.Layout then self.Layout.Padding.Offset else 0
	local height = closed + gap + bodyHeight

	local content = self.Content or frame
	local clip = Instance.new("Frame")
	clip.Name = UUID.Static("SectionFold")
	clip.BorderSizePixel = 0
	clip.BackgroundTransparency = 1
	clip.ClipsDescendants = true
	clip.LayoutOrder = -1
	clip.Size = UDim2.new(1, 0, 0, closed)
	clip.Parent = content

	local clipLayout = Instance.new("UIListLayout")
	clipLayout.Name = UUID.Static("SectionFoldLayout")
	clipLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	clipLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	clipLayout.Padding = if self.Layout then self.Layout.Padding else UDim.new(0, 10)
	clipLayout.SortOrder = Enum.SortOrder.LayoutOrder
	clipLayout.Parent = clip

	if header then
		header.LayoutOrder = -1
		header.Parent = clip
	end
	body.LayoutOrder = 0
	body.Parent = clip

	self._fold = {
		clip = clip,
		rows = rows,
		closed = closed,
		height = height,
	}
	return self._fold
end

function Section:_finishFold()
	local fold = self._fold
	if not fold then
		return
	end
	self:_cancelFold()
	self._fold = nil
	local collapsed = self:_isEffectivelyCollapsed()
	local clip = fold.clip
	local content = self.Content or self.Frame
	for _, row in ipairs(fold.rows) do
		if row.Parent == clip then
			row.Parent = content
		end
	end
	if self.Header then
		self.Header.LayoutOrder = -1
	end
	if self.Body then
		self.Body.LayoutOrder = 0
		self.Body.Visible = not collapsed
	end
	if self.Chevron then
		Tween.CancelProperty(self.Chevron, "Rotation")
		self.Chevron.Rotation = if collapsed then CHEVRON_COLLAPSED else CHEVRON_EXPANDED
	end
	if clip then
		clip:Destroy()
	end
end

function Section:_abandonFold()
	self:_cancelFold()
	self._fold = nil
end

function Section:_snapState(collapsed)
	self:_finishFold()
	if self.Body then
		self.Body.Visible = not collapsed
	end
	if self.Chevron then
		Tween.CancelProperty(self.Chevron, "Rotation")
		self.Chevron.Rotation = if collapsed then CHEVRON_COLLAPSED else CHEVRON_EXPANDED
	end
end

function Section:_animateTo(collapsed)
	if not self.Body then
		return
	end
	local fold = self._fold
	if not fold then
		if self.Body.Visible == not collapsed then
			if self.Chevron then
				Tween.CancelProperty(self.Chevron, "Rotation")
				self.Chevron.Rotation = if collapsed then CHEVRON_COLLAPSED else CHEVRON_EXPANDED
			end
			return
		end
		fold = self:_beginFold()
		if not fold then
			self:_snapState(collapsed)
			return
		end
		fold.clip.Size = UDim2.new(1, 0, 0, if collapsed then fold.height else fold.closed)
	else
		self:_cancelFold()
	end
	local active = self._fold
	if not active then
		return
	end
	if active.height <= active.closed then
		self:_finishFold()
		return
	end
	local target = if collapsed then active.closed else active.height
	local tween = TweenService:Create(active.clip, FOLD_INFO, { Size = UDim2.new(1, 0, 0, target) })
	active.tween = tween
	if self.Chevron then
		local arrow = TweenService:Create(self.Chevron, FOLD_INFO, {
			Rotation = if collapsed then CHEVRON_COLLAPSED else CHEVRON_EXPANDED,
		})
		active.arrow = arrow
		arrow:Play()
	end
	active.connection = tween.Completed:Connect(function(state)
		if state ~= Enum.PlaybackState.Completed then
			return
		end
		if self._fold == active and active.tween == tween then
			self:_finishFold()
		end
	end)
	tween:Play()
end

function Section:IsCollapsed()
	return self:_isEffectivelyCollapsed()
end

function Section:SetCollapsed(collapsed, instant)
	if self._destroyed then
		return self
	end
	collapsed = collapsed == true
	local wasCollapsed = self:_isEffectivelyCollapsed()
	self.Collapsed = collapsed
	local target = self:_isEffectivelyCollapsed()
	if wasCollapsed == target and not self._fold then
		return self
	end
	if instant == true or not self:_canAnimate() then
		self:_snapState(target)
	else
		self:_animateTo(target)
	end
	return self
end

function Section:Collapse(instant)
	return self:SetCollapsed(true, instant)
end

function Section:Expand(instant)
	return self:SetCollapsed(false, instant)
end

-- `Section:Toggle` builds a Toggle row, so the section fold toggles through this name.
function Section:ToggleCollapsed(instant)
	if self:_isEffectivelyCollapsed() then
		return self:Expand(instant)
	end
	if self:_isSearchExpanded() then
		self.Frame:SetAttribute(SEARCH_EXPANDED_ATTR, false)
	end
	return self:Collapse(instant)
end

function Section:_wrapCallback(kind, Settings)
	local manager = self._noSave and nil or (self._window and self._window.ConfigManager)
	if not manager then
		return Settings
	end
	Settings = Settings or {}
	local original = Settings.Callback
	Settings.Callback = function(...)
		if original then
			original(...)
		end
		manager:NotifyChanged()
	end
	if kind == "Keybind" then
		local originalRebind = Settings.OnRebind
		Settings.OnRebind = function(...)
			if originalRebind then
				originalRebind(...)
			end
			manager:NotifyChanged()
		end
	end
	return Settings
end

-- Every component inherits the section lock, and Premium marks register with
-- the owning window so entitlement changes relock them. Like every
-- client-side lock, this is presentation only.
function Section:_premium(Settings, component)
	if component then
		Lockable.SetParent(component, self)
		if
			type(Settings) == "table"
			and Settings.Premium == true
			and self._window
			and self._window._registerPremium
		then
			self._window:_registerPremium(component)
		end
	end
	return component
end

function Section:_register(kind, Settings, component)
	local manager = self._noSave and nil or (self._window and self._window.ConfigManager)
	if not manager or not component then
		return component
	end
	if Settings and Settings.NoSave then
		return component
	end
	manager:Register(kind, self._sectionName, component)
	return component
end

function Section:Toggle(Settings, ShowNotification)
	Settings = self:_wrapCallback("Toggle", Settings)
	ShowNotification = ShowNotification or self._notify
	return self:_premium(
		Settings,
		self:_register("Toggle", Settings, Toggle.new(self.Body, Settings, ShowNotification, self._theme))
	)
end
function Section:Slider(Settings)
	Settings = self:_wrapCallback("Slider", Settings)
	return self:_premium(Settings, self:_register("Slider", Settings, Slider.new(self.Body, Settings, self._theme)))
end
function Section:Keybind(Settings)
	Settings = self:_wrapCallback("Keybind", Settings)
	return self:_premium(Settings, self:_register("Keybind", Settings, Keybind.new(self.Body, Settings, self._theme)))
end
function Section:Button(Settings)
	return self:_premium(Settings, Button.new(self.Body, Settings, self._theme))
end
function Section:Label(Settings)
	return self:_premium(Settings, Label.new(self.Body, Settings, self._theme, self._window))
end
function Section:Divider(Settings)
	return self:_premium(Settings, Divider.new(self.Body, Settings, self._theme))
end
function Section:TextInput(Settings)
	Settings = self:_wrapCallback("TextInput", Settings)
	return self:_premium(
		Settings,
		self:_register("TextInput", Settings, TextInput.new(self.Body, Settings, self._theme))
	)
end
function Section:RadioButtonGroup(Settings)
	Settings = Settings or {}
	local group = RadioButtonGroup.new(self.Body, self._theme, self._window)
	if Settings.Name ~= nil then
		group._name = Settings.Name
	end
	if Settings.Flag ~= nil and tostring(Settings.Flag) ~= "" then
		group._flag = tostring(Settings.Flag)
	end
	return self:_premium(Settings, self:_register("RadioButtonGroup", Settings, group))
end
function Section:Video(Settings)
	return self:_premium(Settings, Video.new(self.Body, Settings, self._theme))
end
function Section:Carousel(Settings)
	return self:_premium(Settings, Carousel.new(self.Body, Settings, self._theme))
end
function Section:Viewport(Settings)
	return self:_premium(Settings, Viewport.new(self.Body, Settings, self._theme))
end
function Section:Status(Settings)
	return self:_premium(Settings, Status.new(self.Body, Settings, self._theme))
end
function Section:DataTable(Settings)
	return self:_premium(Settings, DataTable.new(self.Body, Settings, self._theme, self._window))
end
function Section:Graph(Settings)
	return self:_premium(Settings, Graph.new(self.Body, Settings, self._theme))
end
function Section:Dropdown(Settings, ShowPopup)
	Settings = self:_wrapCallback("Dropdown", Settings)
	ShowPopup = ShowPopup or self._openDropdown
	return self:_premium(
		Settings,
		self:_register("Dropdown", Settings, Dropdown.new(self.Body, Settings, ShowPopup, self._theme))
	)
end
function Section:ProgressBar(Settings)
	return self:_premium(Settings, ProgressBar.new(self.Body, Settings, self._theme))
end
function Section:LiveStat(Settings)
	return self:_premium(Settings, LiveStat.new(self.Body, Settings, self._theme))
end
function Section:Console(Settings)
	return self:_premium(Settings, Console.new(self.Body, Settings, self._theme))
end
function Section:CodeView(Settings)
	return self:_premium(Settings, CodeView.new(self.Body, Settings, self._theme))
end
function Section:Stepper(Settings)
	Settings = self:_wrapCallback("Stepper", Settings)
	return self:_premium(Settings, self:_register("Stepper", Settings, Stepper.new(self.Body, Settings, self._theme)))
end
function Section:Paragraph(Settings)
	return self:_premium(Settings, Paragraph.new(self.Body, Settings, self._theme, self._window))
end
function Section:ColorPicker(Settings, ShowPopup)
	Settings = self:_wrapCallback("ColorPicker", Settings)
	ShowPopup = ShowPopup or self._openColorPicker
	return self:_premium(
		Settings,
		self:_register("ColorPicker", Settings, ColorPicker.new(self.Body, Settings, ShowPopup, self._theme))
	)
end

return Section
