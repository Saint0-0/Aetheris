--[[
	Aetheris/Components/Paragraph.luau

	Container with a title and a wrapped description body. Themed properties are
	declarative bindings, so a theme switch needs no ApplyTheme body.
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
	container.BackgroundColor3 = (theme and theme.ComponentBackgroundColor)
	container.BackgroundTransparency = (theme and theme.ComponentBackgroundTransparency) or 0.985
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.Size = UDim2.fromScale(1, 0)
	container:SetAttribute(UUID.Static("IsComponentContainer"), true)
	container.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = container
	local stroke = Instance.new("UIStroke")
	stroke.Transparency = (theme and theme.StrokeTransparency) or 0.95
	stroke.Color = (theme and theme.StrokeColor)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = container
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = UUID.Static("ElementName")
	titleLabel.TextWrapped = true
	titleLabel.BorderSizePixel = 0
	titleLabel.TextSize = 15
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTransparency = (theme and theme.PrimaryTextTransparency) or 0.3
	titleLabel.BackgroundColor3 = Color3.fromRGB(55, 55, 55)
	titleLabel.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	titleLabel.TextColor3 = (theme and theme.PrimaryTextColor)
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
	descLabel.TextTransparency = (theme and theme.SecondaryTextTransparency) or 0.45
	descLabel.BackgroundColor3 = Color3.fromRGB(55, 55, 55)
	descLabel.FontFace = Constants.Font(Enum.FontWeight.Medium)
	descLabel.TextColor3 = (theme and theme.SecondaryTextColor)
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
			TextColor3 = theme and theme.SecondaryTextColor,
			LinkColor3 = theme and theme.AccentColor,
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

	self.Container = container
	self.TitleLabel = titleLabel
	self.DescLabel = descLabel
	ThemeManager.BindColor(container, "BackgroundColor3", "ComponentBackgroundColor")
	ThemeManager.BindTransparency(container, "BackgroundTransparency", "ComponentBackgroundTransparency")
	ThemeManager.BindColor(stroke, "Color", "StrokeColor")
	ThemeManager.BindTransparency(stroke, "Transparency", "StrokeTransparency")
	ThemeManager.BindColor(titleLabel, "TextColor3", "PrimaryTextColor")
	ThemeManager.BindTransparency(titleLabel, "TextTransparency", "PrimaryTextTransparency")
	ThemeManager.BindColor(descLabel, "TextColor3", "SecondaryTextColor")
	ThemeManager.BindTransparency(descLabel, "TextTransparency", "SecondaryTextTransparency")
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
			Destroy = function(_self)
				if container and container.Parent then
					container:Destroy()
				end
			end,
		},
	})
	return self
end
return Paragraph
