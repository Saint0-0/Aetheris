--[[
	Aetheris/Components/Toggle.luau

	Boolean switch row with an optional confirmation. An IsOn attribute keeps
	the on/off look stable across theme switches.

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

local function luminance(color)
	return color.R * 0.299 + color.G * 0.587 + color.B * 0.114
end

-- The off state is a muted midtone with a small accent pull, visible without glare.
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
		-- The on/off state owns the label opacity.
		BindLabelTransparency = false,
	})

	local toggleInterractionHolder = Instance.new("Frame")
	toggleInterractionHolder.Name = UUID.Static("InterractionHolder")
	toggleInterractionHolder.BackgroundTransparency = 1
	toggleInterractionHolder.AnchorPoint = Vector2.new(1, 0.5)
	toggleInterractionHolder.Size = UDim2.new(0, 65, 1, 0)
	toggleInterractionHolder.Position = UDim2.fromScale(1, 0.5)
	toggleInterractionHolder.Parent = row

	local track = Instance.new("Frame")
	track.Name = UUID.Static("ToggleSlidingFrame")
	track.BorderSizePixel = 0
	track.BackgroundColor3 = theme.SecondaryColor
	track.BackgroundTransparency = 0.9
	track.AnchorPoint = Vector2.new(0.5, 0.5)
	track.Size = UDim2.fromOffset(34, 2)
	track.Position = UDim2.fromScale(0.5, 0.5)
	track.Parent = toggleInterractionHolder
	self.track = track

	local thumb = Instance.new("TextButton")
	thumb.Name = UUID.Static("Toggle")
	thumb.BorderSizePixel = 0
	thumb.BackgroundColor3 = (theme and theme.PrimaryColor)
	thumb.BackgroundTransparency = 1
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.Size = UDim2.fromOffset(14, 14)
	thumb.Position = UDim2.new(0, -6, 0.5, 0)
	thumb.Text = ""
	thumb.TextTransparency = 1
	thumb.AutoButtonColor = false
	thumb.Parent = track
	-- Seed live-theme attributes so applyState has colours before first apply.
	thumb:SetAttribute(UUID.Static("ThemePrimary"), theme.PrimaryColor)
	thumb:SetAttribute(UUID.Static("ThemeSecondary"), theme.SecondaryColor)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.Parent = thumb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = thumb

	local stroke = Instance.new("UIStroke")
	stroke.Transparency = (theme and theme.StrokeTransparency) or 0.7
	stroke.Thickness = 1.5
	stroke.Color = theme.PrimaryColor
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = thumb

	local state = default
	local offPos = UDim2.new(0, -6, 0.5, 0)
	local onPos = UDim2.new(0, 41, 0.5, 0)
	local confirmationPending = false

	-- State apply swaps between the accent and a contrast-aware off colour.
	local offSpec = { value = resolveOffColor(theme) }
	local thumbColorBinding = ThemeManager.BindColor(thumb, "BackgroundColor3", {
		On = "PrimaryColor",
		Off = offSpec,
	}, { state = state and "On" or "Off", duration = 0.2 })
	local trackColorBinding = ThemeManager.BindColor(track, "BackgroundColor3", {
		On = "PrimaryColor",
		Off = offSpec,
	}, { state = state and "On" or "Off", duration = 0.2 })
	local strokeColorBinding = ThemeManager.BindColor(stroke, "Color", {
		On = "PrimaryColor",
		Off = offSpec,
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
		trackColorBinding:SetState(stateKey)
		strokeColorBinding:SetState(stateKey)
		local targetPos = state and onPos or offPos
		local targetBgTransparency = state and 0 or 0.08
		local targetStrokeTransparency = state and 0 or 0.12
		local targetTrackTransparency = state and 0 or 0.58
		local targetLabelTransparency = state and 0.1 or 0.45
		-- The state apply changes the stroke, so keep the PageFade base in sync.
		stroke:SetAttribute(UUID.Static("PageFadeBase"), targetStrokeTransparency)
		if animate then
			Tween.Play(thumb, "Fast", {
				Position = targetPos,
				BackgroundTransparency = targetBgTransparency,
			})
			Tween.Play(stroke, "Fast", {
				Transparency = targetStrokeTransparency,
			})
			Tween.Play(label, "Fast", {
				TextTransparency = targetLabelTransparency,
			})
			Tween.Play(track, "Fast", {
				BackgroundTransparency = targetTrackTransparency,
			})
		else
			thumb:SetAttribute(UUID.Static("IsOn"), state)
			thumb.Position = targetPos
			thumb.BackgroundTransparency = targetBgTransparency
			stroke.Transparency = targetStrokeTransparency
			label.TextTransparency = targetLabelTransparency
			track.BackgroundTransparency = targetTrackTransparency
		end
		if fireCallback and Settings.Callback then
			Settings.Callback(state)
		end
	end

	-- Dimming is visual only; state keeps the real value for restore.
	local dimmed = false
	local function setDimmed(on, instant)
		dimmed = on
		if on then
			if instant then
				-- Snap at registration so the first restore has distance to cover.
				thumb.Position = offPos
				thumb.BackgroundTransparency = 1
				stroke.Transparency = 1
				track.BackgroundTransparency = 1
			else
				Tween.Play(thumb, "Fast", { Position = offPos, BackgroundTransparency = 1 })
				Tween.Play(stroke, "Fast", { Transparency = 1 })
				Tween.Play(track, "Fast", { BackgroundTransparency = 1 })
			end
		else
			applyState(state, true, false)
		end
	end

	local function handleClick()
		-- One confirmation at a time; further clicks are ignored.
		if confirmationPending then
			return
		end
		local intendedState = not state
		-- Confirmation guards turning on; off applies immediately.
		if confirmEnabled and ShowNotification and intendedState then
			confirmationPending = true
			ShowNotification({
				Title = Locale.resolve(confirm.Title or "Confirm Action"),
				Description = Locale.resolve(confirm.Description or "Are you sure you want to change this setting?"),
				TitleColor = confirm.TitleColor,
				ConfirmText = Locale.resolve(confirm.ConfirmText or "Yes"),
				CancelText = Locale.resolve(confirm.CancelText or "No"),
				OnConfirm = function()
					confirmationPending = false
					-- Apply the state captured when the prompt opened.
					applyState(intendedState, true, true)
				end,
				OnCancel = function()
					-- Cancel only unlocks; it never applies the pending state.
					confirmationPending = false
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

	-- Apply the default look without firing the callback.
	applyState(default, false, false)

	-- Re-stamp the resting state; a switch cancels the tweens mid-fade.
	local unregisterTheme = ThemeManager.OnThemeApplied(function(newTheme)
		theme = ThemeManager.GetTheme(newTheme)
		self._theme = theme
		self._themeResolved = theme
		offSpec.value = resolveOffColor(theme)
		thumb:SetAttribute(UUID.Static("ThemePrimary"), theme.PrimaryColor)
		thumb:SetAttribute(UUID.Static("ThemeSecondary"), theme.SecondaryColor)
		applyState(state, false, false)
		-- Re-collapse so an off-page toggle does not pop back.
		if dimmed then
			setDimmed(true)
		end
	end, row)

	-- Collapse off-page and tween back to state on focus.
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
			-- Snap an in-flight on/off tween to its final state.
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
				-- Programmatic updates bypass confirmation, which is for clicks.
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
				Tween.CancelAll(stroke)
				Tween.CancelAll(label)
				ThemeManager.UnbindInstance(label)
				ThemeManager.UnbindInstance(thumb)
				ThemeManager.UnbindInstance(track)
				ThemeManager.UnbindInstance(stroke)
				if row and row.Parent then
					row:Destroy()
				end
			end,
		},
	})
	return self
end
return Toggle
