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
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")

local Section = {}
Section.__index = Section

local CORNER_SECTION = 6
local CHEVRON_EXPANDED = 0
local CHEVRON_COLLAPSED = -90
local SEARCH_EXPANDED_ATTR = UUID.Static("SectionSearchExpanded")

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
	local layout = Instance.new("UIListLayout")
	layout.Name = UUID.Static("SectionUIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 10)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	local padding = Instance.new("UIPadding")
	padding.Name = UUID.Static("SectionUIPadding")
	padding.PaddingTop = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 15)
	padding.PaddingLeft = UDim.new(0, 15)
	padding.PaddingBottom = UDim.new(0, 20)
	padding.Parent = frame
	self.Frame = frame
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
		header.Parent = frame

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
	body.Parent = frame
	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.Name = UUID.Static("SectionBodyLayout")
	bodyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Parent = body
	self.Body = body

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
		self:_syncBody()
	end)
	self:_syncBody(true)
	return self
end

function Section:_isSearchExpanded()
	return self.Frame ~= nil and self.Frame:GetAttribute(SEARCH_EXPANDED_ATTR) == true
end

function Section:_isEffectivelyCollapsed()
	return self.Collapsed == true and not self:_isSearchExpanded()
end

function Section:_syncBody(instant)
	if not self.Body then
		return
	end
	local collapsed = self:_isEffectivelyCollapsed()
	self.Body.Visible = not collapsed
	if self.Chevron then
		local rotation = if collapsed then CHEVRON_COLLAPSED else CHEVRON_EXPANDED
		if instant then
			Tween.CancelProperty(self.Chevron, "Rotation")
			self.Chevron.Rotation = rotation
		elseif self.Chevron.Rotation ~= rotation then
			Tween.Play(self.Chevron, "Fast", { Rotation = rotation })
		end
	end
end

function Section:IsCollapsed()
	return self:_isEffectivelyCollapsed()
end

function Section:SetCollapsed(collapsed, instant)
	self.Collapsed = collapsed == true
	self:_syncBody(instant == true)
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

-- Premium marks register with the owning window so SetPremiumMode can relock
-- them. Like every client-side lock, this is presentation only.
function Section:_premium(Settings, component)
	if
		type(Settings) == "table"
		and Settings.Premium == true
		and component
		and self._window
		and self._window._registerPremium
	then
		self._window:_registerPremium(component)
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
