--[[
	Aetheris/Components/Toggle.luau

	Boolean switch row with an optional confirmation. A 34x2 track with a dot
	that slides past both ends; an IsOn attribute keeps it stable across themes.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Tween = require("../Utils/Tween")
local ComponentRow = require("./ComponentRow")
local ComponentAPI = require("../Utils/ComponentAPI")
local Lockable = require("../Utils/Lockable")
local UUID = require("../Utils/UUID")
local Toggle = {}
Toggle.__index = Toggle

local KNOB_OFF_POS = UDim2.new(0, 9, 0.5, 0)
local KNOB_ON_POS = UDim2.new(0, 35, 0.5, 0)
local TRACK_OFF_TRANSPARENCY = 0.72
local TRACK_ON_TRANSPARENCY = 0.1
local KNOB_OFF_TRANSPARENCY = 0.5
local GLOW_ON_TRANSPARENCY = 0.55

local function luminance(color)
	return color.R * 0.299 + color.G * 0.587 + color.B * 0.114
end

-- Off dot: a mid tone between surface and text, nudged towards the accent.
local function resolveOffColor(theme)
	local surface = (theme and (theme.ComponentBackgroundColor or theme.WindowColor)) or Color3.fromRGB(24, 24, 27)
	local text = (theme and theme.PrimaryTextColor) or Color3.fromRGB(235, 238, 244)
	local accent = (theme and (theme.AccentColor or theme.PrimaryColor)) or Color3.fromRGB(96, 165, 250)
	local dark = luminance(surface) < 0.4
	local midtone = surface:Lerp(text, dark and 0.42 or 0.55)
	return midtone:Lerp(accent, 0.11)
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
	toggleInterractionHolder.Size = UDim2.fromOffset(44, 16)
	toggleInterractionHolder.Position = UDim2.fromScale(1, 0.5)
	toggleInterractionHolder.Parent = row

	local track = Instance.new("Frame")
	track.Name = UUID.Static("ToggleSlidingFrame")
	track.BorderSizePixel = 0
	track.BackgroundColor3 = theme.AccentColor or theme.PrimaryColor
	track.BackgroundTransparency = TRACK_OFF_TRANSPARENCY
	track.AnchorPoint = Vector2.new(0.5, 0.5)
	track.Size = UDim2.fromOffset(34, 2)
	track.Position = UDim2.fromScale(0.5, 0.5)
	track.Parent = toggleInterractionHolder
	self.track = track

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track

	local thumb = Instance.new("TextButton")
	thumb.Name = UUID.Static("Toggle")
	thumb.BorderSizePixel = 0
	thumb.BackgroundColor3 = theme.AccentColor or theme.PrimaryColor
	thumb.BackgroundTransparency = KNOB_OFF_TRANSPARENCY
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.Size = UDim2.fromOffset(13, 13)
	thumb.Position = KNOB_OFF_POS
	thumb.Text = ""
	thumb.TextTransparency = 1
	thumb.AutoButtonColor = false
	thumb.Parent = toggleInterractionHolder
	thumb:SetAttribute(UUID.Static("ThemePrimary"), theme.PrimaryColor)
	thumb:SetAttribute(UUID.Static("ThemeSecondary"), theme.SecondaryColor)

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = thumb

	local thumbScale = Instance.new("UIScale")
	thumbScale.Name = UUID.Static("ToggleKnobScale")
	thumbScale.Parent = thumb

	-- UIShadow has no outline, so the on state reads by light instead of a border.
	local glow = Instance.new("UIShadow")
	glow.Name = UUID.Static("ToggleGlow")
	glow.Color = theme.AccentColor or theme.PrimaryColor
	glow.Transparency = 1
	glow.BlurRadius = UDim.new(0, 10)
	glow.Parent = thumb

	local state = default
	local pendingNotification = nil

	local function confirmationOpen()
		return pendingNotification ~= nil and pendingNotification.IsOpen == true
	end

	local knobOffSpec = { value = resolveOffColor(theme) }
	local trackOffSpec = { value = resolveOffColor(theme) }
	local trackOnAlpha = { value = TRACK_ON_TRANSPARENCY }
	local trackOffAlpha = { value = TRACK_OFF_TRANSPARENCY }
	local glowOnSpec = { value = GLOW_ON_TRANSPARENCY }
	local glowOffSpec = { value = 1 }

	local thumbColorBinding = ThemeManager.BindColor(thumb, "BackgroundColor3", {
		On = "AccentColor",
		Off = knobOffSpec,
	}, { state = state and "On" or "Off", duration = 0.2 })
	local trackColorBinding = ThemeManager.BindColor(track, "BackgroundColor3", {
		On = "AccentColor",
		Off = trackOffSpec,
	}, { state = state and "On" or "Off", duration = 0.2 })
	local trackAlphaBinding = ThemeManager.BindTransparency(track, "BackgroundTransparency", {
		On = trackOnAlpha,
		Off = trackOffAlpha,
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
		local bindingInstant = not animate
		thumbColorBinding:SetState(stateKey, bindingInstant)
		trackColorBinding:SetState(stateKey, bindingInstant)
		trackAlphaBinding:SetState(stateKey, bindingInstant)
		glowAlphaBinding:SetState(stateKey, bindingInstant)
		local targetPos = state and KNOB_ON_POS or KNOB_OFF_POS
		local targetBgTransparency = state and 0 or KNOB_OFF_TRANSPARENCY
		local targetLabelTransparency = state and 0.1 or 0.45
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), targetLabelTransparency)
		thumb:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), targetBgTransparency)
		if animate then
			Tween.Play(thumb, "Fast", {
				Position = targetPos,
				BackgroundTransparency = targetBgTransparency,
			})
			Tween.Play(label, "Fast", {
				TextTransparency = targetLabelTransparency,
			})
		else
			Tween.CancelProperty(thumb, "Position")
			Tween.CancelProperty(thumb, "BackgroundTransparency")
			Tween.CancelProperty(label, "TextTransparency")
			thumb.Position = targetPos
			thumb.BackgroundTransparency = targetBgTransparency
			label.TextTransparency = targetLabelTransparency
		end
		if fireCallback and Settings.Callback and Lockable.CanNotify(self) then
			Settings.Callback(state)
		end
	end

	local function setKnobScale(scale)
		Tween.Play(thumbScale, "Fast", { Scale = scale })
	end
	thumb.MouseEnter:Connect(function()
		setKnobScale(1.16)
	end)
	thumb.MouseLeave:Connect(function()
		setKnobScale(1)
	end)
	thumb.MouseButton1Down:Connect(function()
		setKnobScale(0.9)
	end)
	thumb.MouseButton1Up:Connect(function()
		setKnobScale(1.16)
	end)

	local function handleClick()
		if self:IsLocked() then
			return
		end
		-- A confirm toast hidden by a tab switch never runs its callbacks.
		if confirmationOpen() then
			return
		end
		pendingNotification = nil
		local intendedState = not state
		-- Confirmation guards only user-driven turns on; programmatic sets bypass it.
		if confirmEnabled and ShowNotification and intendedState then
			pendingNotification = ShowNotification({
				Title = confirm.Title or "Confirm Action",
				Description = confirm.Description or "Are you sure you want to change this setting?",
				TitleColor = confirm.TitleColor,
				ConfirmText = confirm.ConfirmText or "Yes",
				CancelText = confirm.CancelText or "No",
				OnConfirm = function()
					pendingNotification = nil
					if self:IsLocked() then
						return
					end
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
		thumb:SetAttribute(UUID.Static("ThemePrimary"), theme.PrimaryColor)
		thumb:SetAttribute(UUID.Static("ThemeSecondary"), theme.SecondaryColor)
		knobOffSpec.value = resolveOffColor(theme)
		trackOffSpec.value = resolveOffColor(theme)
		applyState(state, false, false)
	end, row)

	local function resetInteraction()
		Tween.CancelAll(thumbScale)
		thumbScale.Scale = 1
		applyState(state, false, false)
	end

	ComponentAPI.Apply(self, {
		Root = row,
		Label = label,
		Name = name,
		Flag = Settings.Flag,
		Reset = resetInteraction,
		OnLockChanged = function(_, locked)
			-- A confirmation toast must not fire after the toggle becomes locked.
			if locked and pendingNotification then
				local pending = pendingNotification
				pendingNotification = nil
				if type(pending.Close) == "function" then
					pcall(pending.Close, pending)
				end
			end
		end,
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
				Tween.CancelAll(glow)
				Tween.CancelAll(label)
				Tween.CancelAll(thumbScale)
				ThemeManager.UnbindInstance(label)
				ThemeManager.UnbindInstance(thumb)
				ThemeManager.UnbindInstance(track)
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
