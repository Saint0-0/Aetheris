--[[
	Aetheris/Components/Button.luau

	Clickable action row with colour-only hover feedback, a background click
	bounce (the surface scales, never the rendered text) and an optional
	fingerprint icon. Clicks run the callback and flash without stacking on
	rapid input.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Tween = require("../Utils/Tween")
local IconProvider = require("../Utils/IconProvider")
local ComponentRow = require("./ComponentRow")
local ComponentAPI = require("../Utils/ComponentAPI")
local Lockable = require("../Utils/Lockable")
local UUID = require("../Utils/UUID")
local Button = {}
Button.__index = Button
function Button.new(parent, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, Button)
	self._theme = theme
	local name = Settings.Name or "Button"
	local callback = Settings.Callback or function() end
	local FINGERPRINT_IMAGE = IconProvider.Get("fingerprint-pattern")
	local row, label = ComponentRow.new(parent, {
		Name = name,
		RowName = name .. " [Button]",
		Theme = theme,
		Clickable = true,
		LabelWidth = 0.486,
		LabelPosition = UDim2.new(0, 10, 0.5, 0),
		BackgroundColor = (theme and theme.ComponentBackgroundColor),
		BackgroundTransparency = 1,
		ComponentContainer = true,
		BindLabelColor = false,
		BindLabelTransparency = false,
	})
	label.ZIndex = 2
	local surface = Instance.new("Frame")
	surface.Name = UUID.Static("ButtonSurface")
	surface.BorderSizePixel = 0
	surface.BackgroundColor3 = (theme and theme.ComponentBackgroundColor) or Color3.fromRGB(31, 32, 34)
	surface.BackgroundTransparency = (theme and theme.ComponentBackgroundTransparency) or 0.985
	surface.AnchorPoint = Vector2.new(0.5, 0.5)
	surface.Size = UDim2.fromScale(1, 1)
	surface.Position = UDim2.fromScale(0.5, 0.5)
	surface.Parent = row
	local surfaceCorner = Instance.new("UICorner")
	surfaceCorner.CornerRadius = UDim.new(0, 6)
	surfaceCorner.Parent = surface
	local surfaceScale = Instance.new("UIScale")
	surfaceScale.Scale = 1
	surfaceScale.Parent = surface
	local buttonColor = Instance.new("Frame")
	buttonColor.Name = UUID.Static("ButtonColor")
	buttonColor.BorderSizePixel = 0
	buttonColor.BackgroundColor3 = (theme and theme.PrimaryColor)
	buttonColor.BackgroundTransparency = 1
	buttonColor.AnchorPoint = Vector2.new(0.5, 0.5)
	buttonColor.Size = UDim2.fromScale(1, 1)
	buttonColor.Position = UDim2.fromScale(0.5, 0.5)
	buttonColor.Parent = surface
	local colorCorner = Instance.new("UICorner")
	colorCorner.CornerRadius = UDim.new(0, 6)
	colorCorner.Parent = buttonColor
	local fingerprint = Instance.new("ImageLabel")
	fingerprint.Name = UUID.Static("Fingerprint")
	fingerprint.BorderSizePixel = 0
	fingerprint.BackgroundTransparency = 1
	fingerprint.ImageTransparency = 0.5
	fingerprint.AnchorPoint = Vector2.new(0.5, 0.5)
	fingerprint.Image = FINGERPRINT_IMAGE
	fingerprint.ImageColor3 = (theme and theme.AccentColor)
	fingerprint.Size = UDim2.fromOffset(24, 24)
	fingerprint.Position = UDim2.new(1, -30, 0.5, 0)
	fingerprint.Parent = row
	local fpAspect = Instance.new("UIAspectRatioConstraint")
	fpAspect.DominantAxis = Enum.DominantAxis.Height
	fpAspect.Parent = fingerprint
	self.Row = row
	self.Label = label
	self.ButtonColor = buttonColor
	self.Fingerprint = fingerprint
	self.Callback = callback
	local FINGERPRINT_BASE = 0.5
	local FINGERPRINT_HOVER = 0.2
	local isHovered = false
	local bounceToken = 0

	local function rowRestTransparency(t)
		return (t and t.ComponentBackgroundTransparency) or 0.985
	end

	local function rowHoverTransparency(t)
		return math.clamp(rowRestTransparency(t) - 0.12, 0, 1)
	end

	row.MouseEnter:Connect(function()
		isHovered = true
		Tween.CancelProperty(surface, "BackgroundTransparency")
		Tween.Play(surface, "Smooth", {
			BackgroundTransparency = rowHoverTransparency(theme),
		})
		Tween.CancelAll(fingerprint)
		Tween.Play(fingerprint, "Smooth", {
			ImageTransparency = FINGERPRINT_HOVER,
		})
	end)
	row.MouseLeave:Connect(function()
		isHovered = false
		Tween.CancelProperty(surface, "BackgroundTransparency")
		Tween.Play(surface, "Smooth", {
			BackgroundTransparency = rowRestTransparency(theme),
		})
		Tween.CancelAll(fingerprint)
		Tween.Play(fingerprint, "Smooth", {
			ImageTransparency = FINGERPRINT_BASE,
		})
	end)
	local function performClick()
		if not Lockable.CanNotify(self) then
			return
		end
		bounceToken += 1
		local token = bounceToken
		Tween.Play(surfaceScale, "PressIn", {
			Scale = 0.96,
		})
		task.delay(0.08, function()
			if bounceToken ~= token or not row.Parent then
				return
			end
			Tween.Play(surfaceScale, "PressOut", {
				Scale = 1,
			})
		end)
		Tween.CancelProperty(buttonColor, "BackgroundTransparency")
		Tween.CancelAll(fingerprint)
		Tween.Play(buttonColor, "Click", {
			BackgroundTransparency = 0.15,
		})
		Tween.Play(fingerprint, "Click", {
			ImageTransparency = 0.1,
		})
		task.delay(0.12, function()
			if not row.Parent then
				return
			end
			Tween.Play(buttonColor, "Release", {
				BackgroundTransparency = 1,
			})
			Tween.Play(fingerprint, "Smooth", {
				ImageTransparency = isHovered and FINGERPRINT_HOVER or FINGERPRINT_BASE,
			})
		end)
		self.Callback()
	end
	row.MouseButton1Click:Connect(performClick)

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		row.BackgroundColor3 = t.ComponentBackgroundColor or row.BackgroundColor3
		surface.BackgroundColor3 = t.ComponentBackgroundColor or surface.BackgroundColor3
		local restTransparency = rowRestTransparency(t)
		surface:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), restTransparency)
		Tween.CancelProperty(surface, "BackgroundTransparency")
		surface.BackgroundTransparency = isHovered and rowHoverTransparency(t) or restTransparency
		label.TextColor3 = t.PrimaryTextColor or Color3.fromRGB(255, 255, 255)
		local textTransparency = t.PrimaryTextTransparency or 0.45
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
		Tween.CancelProperty(label, "TextTransparency")
		label.TextTransparency = textTransparency
		buttonColor.BackgroundColor3 = t.PrimaryColor or buttonColor.BackgroundColor3
		Tween.CancelProperty(buttonColor, "BackgroundTransparency")
		buttonColor.BackgroundTransparency = 1
		fingerprint.ImageColor3 = t.AccentColor or fingerprint.ImageColor3
		Tween.CancelProperty(fingerprint, "ImageTransparency")
		fingerprint.ImageTransparency = isHovered and FINGERPRINT_HOVER or FINGERPRINT_BASE
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, row)

	local function resetInteraction()
		isHovered = false
		bounceToken += 1
		Tween.CancelAll(surface)
		Tween.CancelAll(surfaceScale)
		Tween.CancelAll(fingerprint)
		Tween.CancelAll(buttonColor)
		surfaceScale.Scale = 1
		surface.BackgroundTransparency = rowRestTransparency(theme)
		fingerprint.ImageTransparency = FINGERPRINT_BASE
		buttonColor.BackgroundTransparency = 1
	end

	self.Destroy = function(_self)
		if unregisterTheme then
			unregisterTheme()
			unregisterTheme = nil
		end
		bounceToken += 1
		Tween.CancelAll(row)
		Tween.CancelAll(surface)
		Tween.CancelAll(surfaceScale)
		Tween.CancelAll(buttonColor)
		Tween.CancelAll(fingerprint)
		if row.Parent then
			row:Destroy()
		end
	end

	ComponentAPI.Apply(self, {
		Root = row,
		Label = label,
		Name = name,
		Reset = resetInteraction,
		Methods = {
			Click = function()
				performClick()
			end,
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
		},
	})
	return self
end
return Button
