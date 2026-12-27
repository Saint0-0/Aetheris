--[[
	Aetheris/Components/Label.luau

	Borderless text label with an optional translucent container and a floating
	halo shadow. One live theme repaint keeps the container, shadow, text and
	hyperlinks in sync.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Constants = require("../Constants")
local ComponentAPI = require("../Utils/ComponentAPI")
local Lockable = require("../Utils/Lockable")
local Hyperlinks = require("../Utils/Hyperlinks")
local UUID = require("../Utils/UUID")
local Label = {}
Label.__index = Label

local PANEL_SHADOW_BLUR = 18
local PANEL_SHADOW_OFFSET_Y = 6
local PANEL_SHADOW_REST = 0.45

local function getFontWeight(weight)
	if typeof(weight) == "EnumItem" then
		return weight
	end
	local weightMap = {
		Regular = Enum.FontWeight.Regular,
		Medium = Enum.FontWeight.Medium,
		SemiBold = Enum.FontWeight.SemiBold,
		Bold = Enum.FontWeight.Bold,
		Heavy = Enum.FontWeight.Heavy,
		ExtraBold = Enum.FontWeight.ExtraBold,
	}
	return weightMap[weight] or Enum.FontWeight.Regular
end
local function backgroundRest(theme, showContainer)
	if not showContainer then
		return 1
	end
	return (theme and theme.ComponentBackgroundTransparency) or 0.985
end
local function textRest(theme, customTransparency)
	if customTransparency ~= nil then
		return customTransparency
	end
	return (theme and theme.PrimaryTextTransparency) or 0.45
end
function Label.new(parent, Settings, theme, window)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, Label)
	self._theme = theme
	local text = Settings.Text or "Label"
	local hasLinks = Hyperlinks.hasLinks(text)
	local showContainer = (Settings.ShowContainer == nil) and true or Settings.ShowContainer
	local showStroke = ((Settings.ShowStroke == nil) and true or Settings.ShowStroke) and showContainer
	local fontWeight = getFontWeight(Settings.FontWeight or "Regular")
	local textSize = Settings.TextSize or 14
	local customTextTransparency = Settings.TextTransparency
	local paddingOverride = Settings.Padding
	local container = Instance.new("Frame")
	container.Name = UUID.Generate("Label")
	container.BorderSizePixel = 0
	container.BackgroundColor3 = (theme and theme.ComponentBackgroundColor) or Color3.fromRGB(255, 255, 255)
	local containerTransparency = backgroundRest(theme, showContainer)
	container.BackgroundTransparency = containerTransparency
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.Size = UDim2.fromScale(1, 0)
	container:SetAttribute(UUID.Static("IsComponentContainer"), true)
	container:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), containerTransparency)
	container.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = container
	local panelShadow = Instance.new("UIShadow")
	panelShadow.Name = UUID.Static("PanelShadow")
	panelShadow.ShowBehindParent = false
	panelShadow.BlurRadius = UDim.new(0, PANEL_SHADOW_BLUR)
	panelShadow.Offset = UDim2.fromOffset(0, PANEL_SHADOW_OFFSET_Y)
	panelShadow.Transparency = PANEL_SHADOW_REST
	panelShadow.Color = (theme and (theme.PopupShadowColor or theme.NotificationShadowColor)) or Color3.fromRGB(0, 0, 0)
	panelShadow.Enabled = not not showContainer
	panelShadow.Parent = container
	local padding = Instance.new("UIPadding")
	if paddingOverride then
		padding.PaddingTop = UDim.new(0, paddingOverride.Top or 0)
		padding.PaddingBottom = UDim.new(0, paddingOverride.Bottom or 0)
		padding.PaddingLeft = UDim.new(0, paddingOverride.Left or 0)
		padding.PaddingRight = UDim.new(0, paddingOverride.Right or 0)
	else
		padding.PaddingTop = UDim.new(0, 15)
		padding.PaddingBottom = UDim.new(0, 15)
		padding.PaddingLeft = UDim.new(0, 11)
		padding.PaddingRight = UDim.new(0, 11)
	end
	padding.Parent = container
	local label = Instance.new("TextLabel")
	label.Name = UUID.Static("ElementName")
	label.FontFace = Constants.Font(fontWeight)
	label.Text = text
	label.RichText = true
	label.TextColor3 = (theme and theme.PrimaryTextColor) or Color3.fromRGB(255, 255, 255)
	label.TextSize = textSize
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.fromScale(0, 0.5)
	label.TextTransparency = textRest(theme, customTextTransparency)
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), label.TextTransparency)
	label.Parent = container

	local renderer
	if hasLinks then
		label.Visible = false
		label.Size = UDim2.fromOffset(0, 0)
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Text = Hyperlinks.plain(text)
		renderer = Hyperlinks.render(container, {
			Text = text,
			Position = UDim2.fromOffset(0, 0),
			Width = UDim2.fromScale(1, 0),
			TextSize = textSize,
			FontFace = Constants.Font(fontWeight),
			TextColor3 = theme and theme.PrimaryTextColor,
			LinkColor3 = theme and theme.AccentColor,
			TextTransparency = textRest(theme, customTextTransparency),
			TextThemeKey = "PrimaryTextColor",
			LinkThemeKey = "AccentColor",
			TransparencyThemeKey = customTextTransparency == nil and "PrimaryTextTransparency" or nil,
			OnAction = function(action, target, linkLabel)
				if not window or not Lockable.CanNotify(self) then
					return
				end
				if action == "copy" then
					window:CopyToClipboard(target or linkLabel, linkLabel)
				elseif action == "page" then
					window:NavigateTo(target or linkLabel)
				end
			end,
		})
	end

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		container.BackgroundColor3 = t.ComponentBackgroundColor or container.BackgroundColor3
		local background = backgroundRest(t, self._showContainer)
		container.BackgroundTransparency = background
		container:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), background)
		panelShadow.Color = t.PopupShadowColor or t.NotificationShadowColor or panelShadow.Color
		label.TextColor3 = t.PrimaryTextColor or label.TextColor3
		local transparency = textRest(t, customTextTransparency)
		label.TextTransparency = transparency
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), transparency)
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, container)

	self.Container = container
	self.Corner = corner
	self.Padding = padding
	self.Label = label
	self._panelShadow = panelShadow
	self._showContainer = showContainer
	self._showStroke = showStroke
	self._fontWeight = fontWeight
	self._hasCustomTextTransparency = (customTextTransparency ~= nil)
	ComponentAPI.Apply(self, {
		Root = container,
		Label = label,
		Name = Settings.Text,
		OnName = hasLinks and function(_, newName)
			label.Text = Hyperlinks.plain(newName)
			if renderer then
				renderer:SetText(newName)
			end
		end or nil,
		Methods = {
			SetTextTransparency = function(_, transparency)
				customTextTransparency = transparency
				self._hasCustomTextTransparency = (transparency ~= nil)
				local value = textRest(theme, customTextTransparency)
				label.TextTransparency = value
				label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), value)
				if renderer then
					renderer:SetTransparency(transparency)
				end
			end,
			SetFontWeight = function(_, weight)
				local newWeight = getFontWeight(weight)
				self._fontWeight = newWeight
				label.FontFace = Constants.Font(newWeight)
				if renderer then
					renderer:SetFont(Constants.Font(newWeight))
				end
			end,
			SetShowContainer = function(_, show)
				self._showContainer = show
				panelShadow.Enabled = not not show
				local transparency = backgroundRest(theme, show)
				container.BackgroundTransparency = transparency
				container:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), transparency)
			end,
			SetShowStroke = function(_, show)
				self._showStroke = show
			end,
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
			Destroy = function(_self)
				if unregisterTheme then
					unregisterTheme()
					unregisterTheme = nil
				end
				if container and container.Parent then
					container:Destroy()
				end
			end,
		},
	})
	return self
end
return Label
