--[[
	Aetheris/Components/Paragraph.luau

	Borderless card with a title, a wrapped description body and a floating
	halo shadow. One live theme repaint keeps the container, shadow, text and
	hyperlinks in sync.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Constants = require("../Constants")
local ComponentAPI = require("../Utils/ComponentAPI")
local Hyperlinks = require("../Utils/Hyperlinks")
local Locale = require("../Utils/Locale")
local UUID = require("../Utils/UUID")
local Paragraph = {}
Paragraph.__index = Paragraph

local PANEL_SHADOW_BLUR = 18
local PANEL_SHADOW_OFFSET_Y = 6
local PANEL_SHADOW_REST = 0.45

function Paragraph.new(parent, Settings, theme, window)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, Paragraph)
	self._theme = theme
	local title = Settings.Title or "Paragraph"
	local description = Settings.Description or ""
	local hasLinks = Hyperlinks.hasLinks(description)
	local container = Instance.new("Frame")
	container.Name = UUID.Generate("Paragraph")
	container.BorderSizePixel = 0
	container.BackgroundColor3 = (theme and theme.ComponentBackgroundColor) or Color3.fromRGB(255, 255, 255)
	local containerTransparency = (theme and theme.ComponentBackgroundTransparency) or 0.985
	container.BackgroundTransparency = containerTransparency
	container:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), containerTransparency)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.Size = UDim2.fromScale(1, 0)
	container:SetAttribute(UUID.Static("IsComponentContainer"), true)
	container.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = container

	-- Mask the shadow behind the translucent panel so only the outer halo shows.
	local panelShadow = Instance.new("UIShadow")
	panelShadow.Name = UUID.Static("PanelShadow")
	panelShadow.ShowBehindParent = false
	panelShadow.BlurRadius = UDim.new(0, PANEL_SHADOW_BLUR)
	panelShadow.Offset = UDim2.fromOffset(0, PANEL_SHADOW_OFFSET_Y)
	panelShadow.Transparency = PANEL_SHADOW_REST
	panelShadow.Color = (theme and (theme.PopupShadowColor or theme.NotificationShadowColor)) or Color3.fromRGB(0, 0, 0)
	panelShadow.Parent = container

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = UUID.Static("ElementName")
	titleLabel.TextWrapped = true
	titleLabel.BorderSizePixel = 0
	titleLabel.TextSize = 15
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	local titleTransparency = (theme and theme.PrimaryTextTransparency) or 0.3
	titleLabel.TextTransparency = titleTransparency
	titleLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), titleTransparency)
	titleLabel.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	titleLabel.TextColor3 = (theme and theme.PrimaryTextColor) or Color3.fromRGB(255, 255, 255)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Size = UDim2.new(0.909, 0, 0, 20)
	titleLabel.AutomaticSize = Enum.AutomaticSize.Y
	titleLabel.Text = title
	titleLabel.AnchorPoint = Vector2.new(0, 0.5)
	titleLabel.Position = UDim2.fromOffset(11, 18)
	titleLabel.Parent = container

	local descLabel = Instance.new("TextLabel")
	descLabel.Name = UUID.Static("LabelDescription")
	descLabel.BorderSizePixel = 0
	descLabel.TextSize = 14
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	local descTransparency = (theme and theme.SecondaryTextTransparency) or 0.45
	descLabel.TextTransparency = descTransparency
	descLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), descTransparency)
	descLabel.FontFace = Constants.Font(Enum.FontWeight.Medium)
	descLabel.TextColor3 = (theme and theme.SecondaryTextColor) or Color3.fromRGB(200, 200, 200)
	descLabel.BackgroundTransparency = 1
	descLabel.Position = UDim2.fromOffset(11, 38)
	descLabel.Parent = container

	local linkRenderer
	local setDescription
	if hasLinks then
		-- The hidden proxy keeps the full text for search; the renderer owns the visuals.
		descLabel.TextWrapped = false
		descLabel.Size = UDim2.fromOffset(0, 0)
		descLabel.Visible = false
		Locale.set(descLabel, "Text", Hyperlinks.plain(description))
		linkRenderer = Hyperlinks.render(container, {
			Text = description,
			Position = UDim2.fromOffset(11, 38),
			Width = UDim2.fromScale(0.91, 0),
			TextSize = 14,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			TextColor3 = (theme and theme.SecondaryTextColor) or Color3.fromRGB(200, 200, 200),
			LinkColor3 = (theme and theme.AccentColor) or Color3.fromRGB(96, 165, 250),
			TextTransparency = (theme and theme.SecondaryTextTransparency) or 0.45,
			TextThemeKey = "SecondaryTextColor",
			LinkThemeKey = "AccentColor",
			TransparencyThemeKey = "SecondaryTextTransparency",
			BottomPadding = 15,
			OnAction = function(action, target, label)
				if not window then
					return
				end
				if action == "copy" then
					window:CopyToClipboard(target or label, label)
				elseif action == "page" then
					window:NavigateTo(target or label)
				end
			end,
		})
		setDescription = function(newDesc)
			Locale.set(descLabel, "Text", Hyperlinks.plain(newDesc))
			linkRenderer:SetText(newDesc)
		end
	else
		descLabel.TextWrapped = true
		descLabel.Size = UDim2.fromScale(0.91, 0)
		descLabel.AutomaticSize = Enum.AutomaticSize.Y
		Locale.set(descLabel, "Text", description)
		local descPadding = Instance.new("UIPadding")
		descPadding.PaddingBottom = UDim.new(0, 15)
		descPadding.Parent = descLabel
		setDescription = function(newDesc)
			Locale.set(descLabel, "Text", newDesc)
		end
	end

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		container.BackgroundColor3 = t.ComponentBackgroundColor or container.BackgroundColor3
		local background = t.ComponentBackgroundTransparency or 0.985
		container.BackgroundTransparency = background
		container:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), background)
		panelShadow.Color = t.PopupShadowColor or t.NotificationShadowColor or panelShadow.Color
		titleLabel.TextColor3 = t.PrimaryTextColor or titleLabel.TextColor3
		local titleAlpha = t.PrimaryTextTransparency or 0.3
		titleLabel.TextTransparency = titleAlpha
		titleLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), titleAlpha)
		descLabel.TextColor3 = t.SecondaryTextColor or descLabel.TextColor3
		local descAlpha = t.SecondaryTextTransparency or 0.45
		descLabel.TextTransparency = descAlpha
		descLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), descAlpha)
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, container)

	self.Container = container
	self.TitleLabel = titleLabel
	self.DescLabel = descLabel
	self._panelShadow = panelShadow
	ComponentAPI.Apply(self, {
		Root = container,
		Label = titleLabel,
		Name = title,
		Methods = {
			SetTitle = function(_, newTitle)
				Locale.set(titleLabel, "Text", newTitle)
			end,
			SetDescription = function(_, newDesc)
				setDescription(newDesc)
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
return Paragraph
