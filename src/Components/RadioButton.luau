--[[
	Aetheris/Components/RadioButton.luau

	Single borderless radio row; create it through RadioButtonGroup so selection
	stays unique. An IsSelected attribute keeps the look across theme switches.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Tween = require("../Utils/Tween")
local WallpaperManager = require("../Utils/WallpaperManager")
local ComponentRow = require("./ComponentRow")
local ComponentAPI = require("../Utils/ComponentAPI")
local Lockable = require("../Utils/Lockable")
local UUID = require("../Utils/UUID")
local RadioButton = {}
RadioButton.__index = RadioButton

local HOVER_FILL_STEP = 0.06
local PRESS_FILL_STEP = 0.12

function RadioButton.new(parent, group, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, RadioButton)
	self._theme = theme
	local name = Settings.Name or "Radio Button"
	local callback = Settings.Callback
	local function restTransparency(t)
		return (t and t.InputBackgroundTransparency) or 1
	end
	local function labelRestTransparency(t)
		return (t and t.PrimaryTextTransparency) or 0.45
	end
	local row, label = ComponentRow.new(parent, {
		Name = name,
		RowName = name .. "RadioButton",
		Theme = theme,
		LabelWidth = 0.48591,
		Clickable = true,
		BindLabelColor = false,
		BindLabelTransparency = false,
	})
	label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), label.TextTransparency)
	local holder = Instance.new("Frame")
	holder.Name = UUID.Static("RadioHolderFrame")
	holder.BorderSizePixel = 0
	holder.BackgroundColor3 = (theme and theme.InputBackgroundColor) or Color3.fromRGB(255, 255, 255)
	local holderRest = restTransparency(theme)
	holder.BackgroundTransparency = holderRest
	holder:SetAttribute(UUID.Static("IsInputBackground"), true)
	holder:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), holderRest)
	holder.AnchorPoint = Vector2.new(1, 0.5)
	holder.Size = UDim2.fromOffset(45, 29)
	holder.Position = UDim2.fromScale(1, 0.5)
	holder.BorderColor3 = Color3.fromRGB(0, 0, 0)
	holder.Parent = row
	local holderCorner = Instance.new("UICorner")
	holderCorner.CornerRadius = UDim.new(0, 6)
	holderCorner.Parent = holder
	local button = Instance.new("TextButton")
	button.Name = UUID.Static("RadioButtonElement")
	button.BorderSizePixel = 0
	button.TextTransparency = 1
	button.AutoButtonColor = false
	button.BackgroundColor3 = (theme and theme.PrimaryColor) or Color3.fromRGB(13, 44, 177)
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromScale(1, 1)
	button.BorderColor3 = Color3.fromRGB(0, 0, 0)
	button.Text = ""
	button.Parent = holder
	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 6)
	btnCorner.Parent = button
	local backImage = Instance.new("ImageLabel")
	backImage.Name = UUID.Static("BackImage")
	backImage.BorderSizePixel = 0
	backImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	backImage.ImageTransparency = 1
	backImage.AnchorPoint = Vector2.new(0.5, 0.5)
	WallpaperManager.ApplyThumb(backImage, theme, "Base")
	backImage:SetAttribute(UUID.Static("IsThemeSheen"), true)
	backImage.Size = UDim2.fromScale(1, 1)
	backImage.BorderColor3 = Color3.fromRGB(0, 0, 0)
	backImage.BackgroundTransparency = 1
	backImage.Position = UDim2.fromScale(0.5, 0.5)
	backImage.Parent = button
	backImage.Visible = not (theme and theme.WallpaperEnabled == false)
	local backCorner = Instance.new("UICorner")
	backCorner.CornerRadius = UDim.new(0, 6)
	backCorner.Parent = backImage
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.000, 1),
		NumberSequenceKeypoint.new(0.324, 0.80625),
		NumberSequenceKeypoint.new(0.600, 0.6875),
		NumberSequenceKeypoint.new(0.726, 0.55),
		NumberSequenceKeypoint.new(0.844, 0.36875),
		NumberSequenceKeypoint.new(1.000, 0),
	})
	gradient.Parent = backImage
	local activatedImage = Instance.new("ImageLabel")
	activatedImage.Name = UUID.Static("ActivatedImage")
	activatedImage.ImageTransparency = 1
	activatedImage.AnchorPoint = Vector2.new(0.5, 0.5)
	activatedImage.Image = "rbxassetid://8445470984"
	activatedImage.ImageRectSize = Vector2.new(96, 96)
	activatedImage.ImageRectOffset = Vector2.new(804, 904)
	local iconOverride = Settings.Icon
	if type(iconOverride) == "string" and iconOverride ~= "" then
		activatedImage.Image = iconOverride
		activatedImage.ImageRectSize = Vector2.new(0, 0)
		activatedImage.ImageRectOffset = Vector2.new(0, 0)
	end
	activatedImage.Size = UDim2.fromOffset(17, 17)
	activatedImage.BackgroundTransparency = 1
	activatedImage.Position = UDim2.fromScale(0.5, 0.5)
	activatedImage.Parent = button
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.DominantAxis = Enum.DominantAxis.Height
	aspect.Parent = activatedImage
	self.Row = row
	self.Label = label
	self.Button = button
	self.Holder = holder
	self.ActivatedImage = activatedImage
	self.BackImage = backImage
	self.Gradient = gradient
	self.Group = group
	self.IsSelected = false

	local baseSize = activatedImage.Size
	local expandedSize =
		UDim2.new(baseSize.X.Scale * 1.20, baseSize.X.Offset, baseSize.Y.Scale * 1.20, baseSize.Y.Offset)
	local hovered = false
	local pressed = false

	local function holderFillTransparency()
		local rest = restTransparency(theme)
		if pressed then
			return math.max(0, rest - PRESS_FILL_STEP)
		end
		if hovered then
			return math.max(0, rest - HOVER_FILL_STEP)
		end
		return rest
	end
	local function applyHolderFill()
		Tween.Play(holder, "Fast", { BackgroundTransparency = holderFillTransparency() })
	end

	local function playOn()
		Tween.Play(label, "OnOff", {
			TextTransparency = labelRestTransparency(theme),
		})
		Tween.Play(button, "OnOff", {
			BackgroundTransparency = 0,
		})
		Tween.CancelProperty(activatedImage, "Size")
		Tween.CancelProperty(activatedImage, "ImageColor3")
		activatedImage.Size = baseSize
		activatedImage.ImageColor3 = Color3.fromRGB(255, 255, 255)
		Tween.Play(activatedImage, "OnOff", {
			ImageTransparency = 0,
		})
		Tween.Play(backImage, "OnOff", {
			ImageTransparency = 0,
		})
	end

	local function playOff()
		Tween.Play(label, "OnOff", {
			TextTransparency = labelRestTransparency(theme),
		})
		Tween.Play(button, "OnOff", {
			BackgroundTransparency = 1,
		})
		Tween.CancelProperty(activatedImage, "Size")
		Tween.CancelProperty(activatedImage, "ImageColor3")
		activatedImage.Size = baseSize
		activatedImage.ImageColor3 = Color3.fromRGB(180, 180, 180)
		Tween.Play(activatedImage, "OnOff", {
			ImageTransparency = 1,
		})
		Tween.Play(backImage, "OnOff", {
			ImageTransparency = 1,
		})
	end

	local function enterHover()
		hovered = true
		applyHolderFill()
		if self.IsSelected then
			Tween.Play(activatedImage, "HoverIn", {
				Size = expandedSize,
				ImageColor3 = Color3.fromRGB(255, 255, 255),
			})
		end
	end
	local function leaveHover()
		hovered = false
		pressed = false
		applyHolderFill()
		local isOn = self.IsSelected
		local targetColor = isOn and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(180, 180, 180)
		Tween.Play(activatedImage, "HoverOut", {
			Size = baseSize,
			ImageColor3 = targetColor,
		})
	end
	local function pressDown()
		pressed = true
		applyHolderFill()
	end
	local function pressUp()
		pressed = false
		applyHolderFill()
	end
	local function resetInteraction()
		hovered = false
		pressed = false
		Tween.CancelAll(label)
		Tween.CancelAll(holder)
		Tween.CancelAll(button)
		Tween.CancelAll(activatedImage)
		Tween.CancelAll(backImage)
		local isOn = self.IsSelected
		label.TextTransparency = labelRestTransparency(theme)
		holder.BackgroundTransparency = restTransparency(theme)
		button.BackgroundTransparency = isOn and 0 or 1
		activatedImage.ImageTransparency = isOn and 0 or 1
		activatedImage.Size = baseSize
		activatedImage.ImageColor3 = isOn and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(180, 180, 180)
		backImage.ImageTransparency = isOn and 0 or 1
	end
	local function handleClick()
		if self:IsLocked() then
			return
		end
		if self.Group then
			self.Group:Select(self)
		end
	end
	row.MouseButton1Click:Connect(handleClick)
	for _, hit in ipairs({ holder, button }) do
		hit.MouseEnter:Connect(enterHover)
		hit.MouseLeave:Connect(leaveHover)
	end
	button.MouseButton1Down:Connect(pressDown)
	button.MouseButton1Up:Connect(pressUp)
	button.MouseButton1Click:Connect(handleClick)

	local function startSpin()
		gradient.Rotation = 0
		Tween.StartSpin(gradient, { Rotation = 360 }, "SpinIdle")
	end
	local function stopSpin()
		Tween.StopSpin(gradient)
	end
	startSpin()

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		Tween.CancelAll(label)
		Tween.CancelAll(holder)
		Tween.CancelAll(button)
		Tween.CancelAll(activatedImage)
		Tween.CancelAll(backImage)
		hovered = false
		pressed = false
		label.TextColor3 = t.PrimaryTextColor or label.TextColor3
		local textTransparency = labelRestTransparency(t)
		label.TextTransparency = textTransparency
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
		holder.BackgroundColor3 = t.InputBackgroundColor or holder.BackgroundColor3
		local rest = restTransparency(t)
		holder.BackgroundTransparency = rest
		holder:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), rest)
		button.BackgroundColor3 = t.PrimaryColor or button.BackgroundColor3
		WallpaperManager.ApplyThumb(backImage, t, "Base")
		backImage.Visible = not (t.WallpaperEnabled == false)
		-- ApplyTheme cancels in-flight tweens, so snap the state directly.
		local isOn = self.IsSelected
		button.BackgroundTransparency = isOn and 0 or 1
		activatedImage.ImageTransparency = isOn and 0 or 1
		activatedImage.Size = baseSize
		activatedImage.ImageColor3 = isOn and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(180, 180, 180)
		backImage.ImageTransparency = isOn and 0 or 1
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, row)

	ComponentAPI.Apply(self, {
		Root = row,
		Label = label,
		Name = name,
		Reset = resetInteraction,
		Methods = {
			SetSelected = function(me, selected)
				me.IsSelected = selected
				me.Button:SetAttribute(UUID.Static("IsSelected"), selected)
				if selected then
					playOn()
					if callback and Lockable.CanNotify(me) then
						callback(me)
					end
				else
					playOff()
				end
			end,
			GetSelected = function(me)
				return me.IsSelected
			end,
			EnableSpinning = function(_self, enabled)
				if enabled then
					startSpin()
				else
					stopSpin()
				end
			end,
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
			Destroy = function(me)
				stopSpin()
				Tween.CancelAll(label)
				Tween.CancelAll(holder)
				Tween.CancelAll(button)
				Tween.CancelAll(activatedImage)
				Tween.CancelAll(backImage)
				if unregisterTheme then
					unregisterTheme()
					unregisterTheme = nil
				end
				if me.Row and me.Row.Parent then
					me.Row:Destroy()
				end
			end,
		},
	})
	return self
end
return RadioButton
