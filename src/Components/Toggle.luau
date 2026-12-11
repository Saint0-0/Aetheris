--[[
	Aetheris/Components/Toggle.luau

	Boolean switch row with an optional confirmation. A Rayfield-shaped pill
	track with a sliding knob, an accent bloom behind the on knob and a
	theme-derived off knob. An IsOn attribute keeps the state stable across
	theme switches.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Tween = require("../Utils/Tween")
local ComponentRow = require("./ComponentRow")
local ComponentAPI = require("../Utils/ComponentAPI")
local Locale = require("../Utils/Locale")
local PageAwareness = require("../Utils/PageAwareness")
local UUID = require("../Utils/UUID")
local Toggle = {}
Toggle.__index = Toggle

local WHITE = Color3.fromRGB(255, 255, 255)
local TRACK_DARK = Color3.fromRGB(0, 0, 0)
local TRACK_REST_STROKE = 0.85
local KNOB_REST_STROKE = 0.7
local KNOB_OFF_POS = UDim2.new(1, -47, 0.5, 0)
local KNOB_ON_POS = UDim2.new(1, -28, 0.5, 0)

local function luminance(color)
	return color.R * 0.299 + color.G * 0.587 + color.B * 0.114
end

-- Rayfield reads these from dedicated theme keys. Aetheris derives them from
-- the existing palette so every shipped and custom theme gets the switch
-- without a single new key in THEME_KEYS.
local function resolvePalette(theme)
	local surface = (theme and (theme.ComponentBackgroundColor or theme.WindowColor)) or Color3.fromRGB(24, 24, 27)
	local text = (theme and theme.PrimaryTextColor) or Color3.fromRGB(235, 238, 244)
	local accent = (theme and (theme.AccentColor or theme.PrimaryColor)) or Color3.fromRGB(96, 165, 250)
	local dark = luminance(surface) < 0.4
	return {
		dark = dark,
		track = dark and TRACK_DARK or surface:Lerp(text, 0.45),
		trackTransparency = dark and 0.9 or 0.12,
		knobOffTransparency = dark and 0.8 or 0.05,
		knobStrokeOn = accent:Lerp(WHITE, 0.35),
		glowTransparency = dark and 0.4 or 0.85,
	}
end

function Toggle.new(parent, Settings, ShowNotification, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, Toggle)
	self._theme = theme
	self._themeResolved = theme
	local name = Settings.Name or "Toggle"
	local default = Settings.Default or false
	local confirm = Settings.Confirm or {}
	local confirmEnabled = confirm.Enabled or false

	local row, label = ComponentRow.new(parent, {
		Name = name,
		RowName = name .. " [Toggle]",
		Theme = theme,
		Clickable = true,
		LabelWidth = 0.486,
		BindLabelTransparency = false,
	})

	local toggleInterractionHolder = Instance.new("Frame")
	toggleInterractionHolder.Name = UUID.Static("InterractionHolder")
	toggleInterractionHolder.BackgroundTransparency = 1
	toggleInterractionHolder.AnchorPoint = Vector2.new(1, 0.5)
	toggleInterractionHolder.Size = UDim2.new(0, 65, 1, 0)
	toggleInterractionHolder.Position = UDim2.fromScale(1, 0.5)
	toggleInterractionHolder.Parent = row

	local palette = resolvePalette(theme)

	local track = Instance.new("Frame")
	track.Name = UUID.Static("ToggleSlidingFrame")
	track.BorderSizePixel = 0
	track.BackgroundColor3 = palette.track
	track.BackgroundTransparency = palette.trackTransparency
	track.AnchorPoint = Vector2.new(0.5, 0.5)
	track.Size = UDim2.fromOffset(50, 21)
	track.Position = UDim2.fromScale(0.5, 0.5)
	track.Parent = toggleInterractionHolder
	self.track = track

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0, 15)
	trackCorner.Parent = track

	local trackStroke = Instance.new("UIStroke")
	trackStroke.Transparency = TRACK_REST_STROKE
	trackStroke.Thickness = 1
	trackStroke.Color = theme.StrokeColor or WHITE
	trackStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	trackStroke:SetAttribute(UUID.Static("PageFadeBase"), TRACK_REST_STROKE)
	trackStroke.Parent = track
	ThemeManager.BindColor(trackStroke, "Color", "StrokeColor")

	-- Depth wash on the inside of the pill, as in Rayfield. Hidden on light
	-- themes where the track colour carries the switch instead.
	local overlay = Instance.new("Frame")
	overlay.Name = UUID.Static("ToggleOverlay")
	overlay.BorderSizePixel = 0
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = WHITE
	overlay.BackgroundTransparency = palette.dark and 0 or 1
	overlay.Parent = track

	local overlayCorner = Instance.new("UICorner")
	overlayCorner.CornerRadius = UDim.new(0, 15)
	overlayCorner.Parent = overlay

	local overlayGradient = Instance.new("UIGradient")
	overlayGradient.Rotation = 90
	overlayGradient.Color = ColorSequence.new(Color3.fromRGB(30, 30, 30))
	overlayGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.35),
	})
	overlayGradient.Parent = overlay

	local thumb = Instance.new("TextButton")
	thumb.Name = UUID.Static("Toggle")
	thumb.BorderSizePixel = 0
	thumb.BackgroundColor3 = theme.AccentColor or theme.PrimaryColor
	thumb.BackgroundTransparency = 1
	thumb.AnchorPoint = Vector2.new(0, 0.5)
	thumb.Size = UDim2.fromOffset(25, 17)
	thumb.Position = KNOB_OFF_POS
	thumb.Text = ""
	thumb.TextTransparency = 1
	thumb.AutoButtonColor = false
	thumb.Parent = track
	thumb:SetAttribute(UUID.Static("ThemePrimary"), theme.PrimaryColor)
	thumb:SetAttribute(UUID.Static("ThemeSecondary"), theme.SecondaryColor)

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = thumb

	local thumbStroke = Instance.new("UIStroke")
	thumbStroke.Transparency = 1
	thumbStroke.Thickness = 1
	thumbStroke.Color = WHITE
	thumbStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	thumbStroke.Parent = thumb

	local glow = Instance.new("UIShadow")
	glow.Color = theme.AccentColor or theme.PrimaryColor
	glow.Transparency = 1
	glow.BlurRadius = UDim.new(0, 20)
	glow.Parent = thumb

	local state = default
	local pendingNotification = nil

	local function confirmationOpen()
		return pendingNotification ~= nil and pendingNotification.IsOpen == true
	end

	local knobOffSpec = { value = WHITE }
	local strokeOnSpec = { value = palette.knobStrokeOn }
	local strokeOffSpec = { value = WHITE }
	local glowOnSpec = { value = palette.glowTransparency }
	local glowOffSpec = { value = 1 }

	local thumbColorBinding = ThemeManager.BindColor(thumb, "BackgroundColor3", {
		On = "AccentColor",
		Off = knobOffSpec,
	}, { state = state and "On" or "Off", duration = 0.2 })
	local strokeColorBinding = ThemeManager.BindColor(thumbStroke, "Color", {
		On = strokeOnSpec,
		Off = strokeOffSpec,
	}, { state = state and "On" or "Off", duration = 0.2 })
	ThemeManager.BindColor(glow, "Color", "AccentColor")
	local glowAlphaBinding = ThemeManager.BindTransparency(glow, "Transparency", {
		On = glowOnSpec,
		Off = glowOffSpec,
	}, { state = state and "On" or "Off", duration = 0.2 })
	ThemeManager.BindColor(label, "TextColor3", "PrimaryTextColor")

	local function applyState(newState, animate, fireCallback)
		if state == newState and fireCallback then
			return
		end
		state = newState
		thumb:SetAttribute(UUID.Static("IsOn"), state)
		local stateKey = state and "On" or "Off"
		thumbColorBinding:SetState(stateKey)
		strokeColorBinding:SetState(stateKey)
		glowAlphaBinding:SetState(stateKey)
		local targetPos = state and KNOB_ON_POS or KNOB_OFF_POS
		local targetBgTransparency = state and 0 or palette.knobOffTransparency
		local targetStrokeTransparency = state and 0 or KNOB_REST_STROKE
		local targetLabelTransparency = state and 0.1 or 0.45
		thumbStroke:SetAttribute(UUID.Static("PageFadeBase"), targetStrokeTransparency)
		if animate then
			Tween.Play(thumb, "Fast", {
				Position = targetPos,
				BackgroundTransparency = targetBgTransparency,
			})
			Tween.Play(thumbStroke, "Fast", {
				Transparency = targetStrokeTransparency,
			})
			Tween.Play(label, "Fast", {
				TextTransparency = targetLabelTransparency,
			})
		else
			thumb.Position = targetPos
			thumb.BackgroundTransparency = targetBgTransparency
			thumbStroke.Transparency = targetStrokeTransparency
			label.TextTransparency = targetLabelTransparency
		end
		if fireCallback and Settings.Callback then
			Settings.Callback(state)
		end
	end

	local dimmed = false
	local function setDimmed(on, instant)
		dimmed = on
		if on then
			if instant then
				thumb.Position = KNOB_OFF_POS
				thumb.BackgroundTransparency = 1
				thumbStroke.Transparency = 1
				track.BackgroundTransparency = 1
				trackStroke.Transparency = 1
				overlay.BackgroundTransparency = 1
				glow.Transparency = 1
			else
				Tween.Play(thumb, "Fast", { Position = KNOB_OFF_POS, BackgroundTransparency = 1 })
				Tween.Play(thumbStroke, "Fast", { Transparency = 1 })
				Tween.Play(track, "Fast", { BackgroundTransparency = 1 })
				Tween.Play(trackStroke, "Fast", { Transparency = 1 })
				Tween.Play(overlay, "Fast", { BackgroundTransparency = 1 })
				Tween.Play(glow, "Fast", { Transparency = 1 })
			end
		else
			track.BackgroundTransparency = palette.trackTransparency
			trackStroke.Transparency = TRACK_REST_STROKE
			overlay.BackgroundTransparency = palette.dark and 0 or 1
			applyState(state, true, false)
		end
	end

	local function handleClick()
		-- A confirm toast hidden by a tab switch never runs its callbacks, so the
		-- guard reads the toast itself instead of a flag that can stick forever.
		if confirmationOpen() then
			return
		end
		pendingNotification = nil
		local intendedState = not state
		-- Confirmation guards only user-driven turns on; programmatic sets bypass it.
		if confirmEnabled and ShowNotification and intendedState then
			pendingNotification = ShowNotification({
				Title = Locale.resolve(confirm.Title or "Confirm Action"),
				Description = Locale.resolve(confirm.Description or "Are you sure you want to change this setting?"),
				TitleColor = confirm.TitleColor,
				ConfirmText = Locale.resolve(confirm.ConfirmText or "Yes"),
				CancelText = Locale.resolve(confirm.CancelText or "No"),
				OnConfirm = function()
					pendingNotification = nil
					applyState(intendedState, true, true)
				end,
				OnCancel = function()
					pendingNotification = nil
				end,
			})
		else
			applyState(intendedState, true, true)
		end
	end

	row.MouseButton1Click:Connect(function()
		handleClick()
	end)
	thumb.MouseButton1Click:Connect(function()
		handleClick()
	end)

	applyState(default, false, false)

	local unregisterTheme = ThemeManager.OnThemeApplied(function(newTheme)
		theme = ThemeManager.GetTheme(newTheme)
		self._theme = theme
		self._themeResolved = theme
		palette = resolvePalette(theme)
		thumb:SetAttribute(UUID.Static("ThemePrimary"), theme.PrimaryColor)
		thumb:SetAttribute(UUID.Static("ThemeSecondary"), theme.SecondaryColor)
		strokeOnSpec.value = palette.knobStrokeOn
		glowOnSpec.value = palette.glowTransparency
		track.BackgroundColor3 = palette.track
		track.BackgroundTransparency = palette.trackTransparency
		overlay.BackgroundTransparency = palette.dark and 0 or 1
		applyState(state, false, false)
		if dimmed then
			setDimmed(true)
		end
	end, row)

	PageAwareness.Register(row, {
		Gate = "PageAnimations",
		OnInactive = function(instant)
			setDimmed(true, instant)
		end,
		OnActive = function()
			setDimmed(false)
		end,
	})

	local function resetInteraction()
		if dimmed then
			setDimmed(true, true)
		else
			applyState(state, false, false)
		end
	end

	ComponentAPI.Apply(self, {
		Root = row,
		Label = label,
		Name = name,
		Flag = Settings.Flag,
		Reset = resetInteraction,
		Methods = {
			UpdateState = function(_self, newState)
				if typeof(newState) ~= "boolean" then
					warn("[Toggle] UpdateState expected a boolean, got:", typeof(newState))
					return
				end
				if newState ~= state then
					applyState(newState, true, true)
				end
			end,
			GetState = function(_self)
				return state
			end,
			Destroy = function(_self)
				if unregisterTheme then
					unregisterTheme()
					unregisterTheme = nil
				end
				Tween.CancelAll(thumb)
				Tween.CancelAll(track)
				Tween.CancelAll(thumbStroke)
				Tween.CancelAll(trackStroke)
				Tween.CancelAll(overlay)
				Tween.CancelAll(glow)
				Tween.CancelAll(label)
				ThemeManager.UnbindInstance(label)
				ThemeManager.UnbindInstance(thumb)
				ThemeManager.UnbindInstance(track)
				ThemeManager.UnbindInstance(thumbStroke)
				ThemeManager.UnbindInstance(trackStroke)
				ThemeManager.UnbindInstance(glow)
				if row and row.Parent then
					row:Destroy()
				end
			end,
		},
	})
	return self
end
return Toggle
