--[[
	Aetheris/Components/ColorPicker.luau

	Color swatch row: clicking opens PopUps/ColorPickerPopUp, created lazily
	through the supplied ShowPopup factory. Callback receives a Color3 and an
	alpha, seeded by Settings.Alpha.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("../Utils/Tween")
local IconProvider = require("../Utils/IconProvider")
local ThemeManager = require("../Themes/ThemeManager")
local ComponentRow = require("./ComponentRow")
local ComponentAPI = require("../Utils/ComponentAPI")
local UUID = require("../Utils/UUID")
local ColorPicker = {}
ColorPicker.__index = ColorPicker
local ICON_IN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ICON_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ALPHA_MAX = 255

local function clamp(value, min, max)
	return math.max(min, math.min(max, value))
end

function ColorPicker.new(parent, Settings, ShowPopup, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, ColorPicker)
	self._theme = theme
	local name = Settings.Name or "Color"
	local defaultColor = Settings.Default or Color3.fromRGB(255, 0, 0)
	local defaultAlpha = clamp(tonumber(Settings.Alpha) or ALPHA_MAX, 0, ALPHA_MAX)
	local callback = Settings.Callback or function() end
	local row, label = ComponentRow.new(parent, {
		Name = name,
		RowName = name .. " [ColorPicker]",
		Theme = theme,
		Clickable = true,
		LabelWidth = 0.486,
		LabelTextSize = 13,
		BackgroundColor = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 1,
		CornerRadius = 6,
		Stroke = false,
		ComponentContainer = false,
		BindLabelColor = false,
		BindLabelTransparency = false,
	})
	local headerBar = Instance.new("Frame")
	headerBar.Name = UUID.Static("HeaderBar")
	headerBar.BorderSizePixel = 0
	headerBar.BackgroundTransparency = 1
	headerBar.AnchorPoint = Vector2.new(0.5, 0.5)
	headerBar.Size = UDim2.new(1, 0, 0, 32)
	headerBar.Position = UDim2.fromScale(0.5, 0.5)
	headerBar.Parent = row
	local display = Instance.new("TextButton")
	display.Name = UUID.Static("ColorDisplay")
	display.BorderSizePixel = 0
	display.AutoButtonColor = false
	display.BackgroundColor3 = defaultColor
	display.AnchorPoint = Vector2.new(1, 0.5)
	display.Size = UDim2.fromOffset(24, 24)
	display.Position = UDim2.fromScale(1, 0.5)
	display.Text = ""
	display.Parent = headerBar
	local displayCorner = Instance.new("UICorner")
	displayCorner.CornerRadius = UDim.new(0.5, 0)
	displayCorner.Parent = display
	local displayScale = Instance.new("UIScale")
	displayScale.Parent = display
	local displayShadow = Instance.new("UIShadow")
	displayShadow.Color = defaultColor
	displayShadow.Transparency = 0.5
	displayShadow.BlurRadius = UDim.new(0, 20)
	displayShadow.Parent = display
	local chevron = Instance.new("ImageLabel")
	chevron.Name = UUID.Static("Chevron")
	chevron.BorderSizePixel = 0
	chevron.BackgroundTransparency = 1
	chevron.ImageTransparency = 0.5
	chevron.ImageColor3 = (theme and theme.AccentColor)
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	IconProvider.Apply(chevron, "chevron-down")
	chevron.Size = UDim2.fromOffset(20, 20)
	chevron.Position = UDim2.new(1, -40, 0.5, 0)
	chevron.Parent = headerBar
	self.Row = row
	self.Label = label
	self.HeaderBar = headerBar
	self.Display = display
	self.DisplayShadow = displayShadow
	self.Chevron = chevron
	self._currentColor = defaultColor
	self._alpha = defaultAlpha
	self._isOpen = false
	self.Callback = callback
	self.ShowPopup = ShowPopup
	self._popupId = name .. "ColorPicker"
	-- PageFade can leave a UIShadow invisible, so re-assert it after a fade.
	local SHADOW_TRANSPARENCY = 0.5
	displayShadow:SetAttribute(UUID.Static("PageFadeBase"), SHADOW_TRANSPARENCY)
	local function updateDisplay()
		display.BackgroundColor3 = self._currentColor
		displayShadow.Color = self._currentColor
		displayShadow.Transparency = SHADOW_TRANSPARENCY
	end
	row.MouseButton1Click:Connect(function()
		if self:IsLocked() then
			return
		end
		self:TogglePopup()
	end)
	display.MouseButton1Click:Connect(function()
		if self:IsLocked() then
			return
		end
		self:TogglePopup()
	end)
	row.MouseEnter:Connect(function()
		Tween.Play(chevron, ICON_IN, { ImageTransparency = 0 })
	end)
	row.MouseLeave:Connect(function()
		Tween.Play(chevron, ICON_OUT, { ImageTransparency = 0.5 })
	end)
	display.MouseButton1Down:Connect(function()
		Tween.Play(displayScale, "PressIn", { Scale = 0.94 })
	end)
	display.MouseButton1Up:Connect(function()
		Tween.Play(displayScale, "PressOut", { Scale = 1 })
	end)
	display.MouseLeave:Connect(function()
		Tween.Play(displayScale, "PressOut", { Scale = 1 })
	end)
	local function resetInteraction()
		Tween.CancelAll(chevron)
		Tween.CancelAll(displayScale)
		chevron.ImageTransparency = 0.5
		displayScale.Scale = 1
	end
	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		label.TextColor3 = t.PrimaryTextColor or Color3.fromRGB(255, 255, 255)
		local textTransparency = t.PrimaryTextTransparency or 0.45
		label.TextTransparency = textTransparency
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
		chevron.ImageColor3 = t.AccentColor or chevron.ImageColor3
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, row)
	self.Destroy = function(me)
		if me._isOpen and me._popup and me._popup.Close then
			me._popup:Close()
		end
		if unregisterTheme then
			unregisterTheme()
			unregisterTheme = nil
		end
		Tween.CancelAll(chevron)
		Tween.CancelAll(displayScale)
		if row.Parent then
			row:Destroy()
		end
	end
	updateDisplay()
	ComponentAPI.Apply(self, {
		Root = row,
		Label = label,
		Name = name,
		Flag = Settings.Flag,
		Reset = resetInteraction,
		OnName = function(me, newName)
			label.Text = newName
			me._popupId = newName .. "ColorPicker"
		end,
		OnLockChanged = function(me, locked)
			if locked then
				me:ClosePopup()
				if me._popup and me._popup.Close then
					me._popup:Close()
				end
			end
		end,
		Methods = {
			SetColor = function(me, newColor, noCallback)
				if typeof(newColor) ~= "Color3" then
					return
				end
				if newColor == me._currentColor then
					return
				end
				me._currentColor = newColor
				updateDisplay()
				if not noCallback then
					me.Callback(newColor, me._alpha)
				end
			end,
			GetColor = function(me)
				return me._currentColor
			end,
			SetAlpha = function(me, newAlpha, noCallback)
				local alpha = clamp(tonumber(newAlpha) or me._alpha, 0, ALPHA_MAX)
				if alpha == me._alpha then
					return
				end
				me._alpha = alpha
				updateDisplay()
				if not noCallback then
					me.Callback(me._currentColor, alpha)
				end
			end,
			GetAlpha = function(me)
				return me._alpha
			end,
			TogglePopup = function(me)
				me._isOpen = not me._isOpen
				local targetRotation = me._isOpen and 180 or 0
				Tween.Play(me.Chevron, "Smooth", { Rotation = targetRotation })
				if me._isOpen and me.ShowPopup then
					me._popup = me.ShowPopup(me._popupId, {
						Title = me.Label.Text,
						CurrentColor = me._currentColor,
						CurrentAlpha = me._alpha,
						OnConfirm = function(newColor, newAlpha)
							if me:IsLocked() then
								me:ClosePopup()
								return
							end
							me._currentColor = newColor
							me._alpha = clamp(tonumber(newAlpha) or ALPHA_MAX, 0, ALPHA_MAX)
							updateDisplay()
							me.Callback(newColor, me._alpha)
							me:ClosePopup()
						end,
						OnCancel = function()
							me:ClosePopup()
						end,
					})
				elseif me._popup and me._popup.Close then
					me._popup:Close()
				end
			end,
			ClosePopup = function(me)
				me._isOpen = false
				Tween.Play(me.Chevron, "Smooth", { Rotation = 0 })
			end,
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
		},
	})
	return self
end
return ColorPicker
