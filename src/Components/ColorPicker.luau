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
local Lockable = require("../Utils/Lockable")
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
	self._hovered = false
	self.Callback = callback
	self.ShowPopup = ShowPopup
	self._popupId = name .. "ColorPicker"
	-- PageFade can leave a free component's shadow, swatch, chevron and label
	-- transparent, so remember their rest and put them back on every refresh.
	local SHADOW_TRANSPARENCY = 0.5
	local CHEVRON_REST = 0.5
	local CHEVRON_HOVER = 0
	displayShadow:SetAttribute(UUID.Static("PageFadeBase"), SHADOW_TRANSPARENCY)
	displayShadow:SetAttribute(UUID.Static("ThemeLive_Transparency"), SHADOW_TRANSPARENCY)
	display:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), 0)
	chevron:SetAttribute(UUID.Static("ThemeLive_ImageTransparency"), CHEVRON_REST)
	local function reassert()
		local t = self._theme or theme
		display.BackgroundTransparency = 0
		display:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), 0)
		display.BackgroundColor3 = self._currentColor
		displayShadow.Color = self._currentColor
		displayShadow.Transparency = SHADOW_TRANSPARENCY
		displayShadow:SetAttribute(UUID.Static("PageFadeBase"), SHADOW_TRANSPARENCY)
		displayShadow:SetAttribute(UUID.Static("ThemeLive_Transparency"), SHADOW_TRANSPARENCY)
		chevron.ImageTransparency = if self._hovered then CHEVRON_HOVER else CHEVRON_REST
		chevron:SetAttribute(UUID.Static("ThemeLive_ImageTransparency"), CHEVRON_REST)
		chevron.ImageColor3 = (t and t.AccentColor) or chevron.ImageColor3
		local textTransparency = (t and t.PrimaryTextTransparency) or 0.45
		label.TextColor3 = (t and t.PrimaryTextColor) or Color3.fromRGB(255, 255, 255)
		label.TextTransparency = textTransparency
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
	end
	local function updateDisplay()
		reassert()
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
		self._hovered = true
		Tween.Play(chevron, ICON_IN, { ImageTransparency = CHEVRON_HOVER })
	end)
	row.MouseLeave:Connect(function()
		self._hovered = false
		Tween.Play(chevron, ICON_OUT, { ImageTransparency = CHEVRON_REST })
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
		self._hovered = false
		Tween.CancelAll(chevron)
		Tween.CancelAll(displayScale)
		displayScale.Scale = 1
		reassert()
	end
	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		reassert()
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
				if not noCallback and Lockable.CanNotify(me) then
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
				if not noCallback and Lockable.CanNotify(me) then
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
							if not Lockable.CanNotify(me) then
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
						OnClose = function()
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
				reassert()
			end,
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
		},
	})
	return self
end
return ColorPicker
