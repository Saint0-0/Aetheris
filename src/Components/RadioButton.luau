--[[
	Aetheris/Components/RadioButton.luau

	Single radio row; create it through RadioButtonGroup so selection stays
	unique. An IsSelected attribute keeps the look across theme switches.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Tween = require("../Utils/Tween")
local WallpaperManager = require("../Utils/WallpaperManager")
local ComponentRow = require("./ComponentRow")
local ComponentAPI = require("../Utils/ComponentAPI")
local UUID = require("../Utils/UUID")
local RadioButton = {}
RadioButton.__index = RadioButton
function RadioButton.new(parent, group, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, RadioButton)
	self._theme = theme
	local name = Settings.Name or "Radio Button"
	local default = Settings.Default or false
	local callback = Settings.Callback
	local row, label = ComponentRow.new(parent, {
		Name = name,
		RowName = name .. "RadioButton",
		Theme = theme,
		LabelWidth = 0.48591,
	})
	-- Unselected pill uses the InputBackground tint; painted over when selected.
	local holder = Instance.new("Frame")
	holder.Name = UUID.Static("RadioHolderFrame")
	holder.BorderSizePixel = 0
	holder.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
	holder.BackgroundTransparency = theme.InputBackgroundTransparency or 1
	holder:SetAttribute(UUID.Static("IsInputBackground"), true)
	holder.AnchorPoint = Vector2.new(1, 0.5)
	holder.Size = UDim2.fromOffset(45, 29)
	holder.Position = UDim2.fromScale(1, 0.5)
	holder.BorderColor3 = Color3.fromRGB(0, 0, 0)
	holder.Parent = row
	local holderCorner = Instance.new("UICorner")
	holderCorner.CornerRadius = UDim.new(0, 6)
	holderCorner.Parent = holder
	local holderStroke = Instance.new("UIStroke")
	holderStroke.Transparency = theme.StrokeTransparency or 0.4
	holderStroke.Thickness = 0.7
	holderStroke.Color = theme.StrokeColor
	holderStroke.Parent = holder
	local bounceScale = Instance.new("UIScale")
	bounceScale.Scale = 1
	bounceScale.Parent = holder
	local button = Instance.new("TextButton")
	button.Name = UUID.Static("RadioButtonElement")
	button.BorderSizePixel = 0
	button.TextTransparency = 1
	button.AutoButtonColor = false
	button.BackgroundColor3 = (theme and theme.PrimaryColor)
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
	-- Settings.Icon replaces the default mark and clears the sprite crop.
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
	self.HolderStroke = holderStroke
	self.ActivatedImage = activatedImage
	self.BackImage = backImage
	self.Gradient = gradient
	self.Group = group
	self.IsSelected = false

	local baseSize = activatedImage.Size
	local expandedSize =
		UDim2.new(baseSize.X.Scale * 1.20, baseSize.X.Offset, baseSize.Y.Scale * 1.20, baseSize.Y.Offset)

	-- Transparencies are tweened; current values are the starting point.
	local function playOn()
		Tween.Play(label, "OnOff", {
			TextTransparency = theme.PrimaryTextTransparency,
		})
		Tween.Play(button, "OnOff", {
			BackgroundTransparency = 0,
		})
		Tween.Play(activatedImage, "OnOff", {
			ImageTransparency = 0,
			Size = baseSize,
			ImageColor3 = Color3.fromRGB(255, 255, 255),
		})
		Tween.Play(backImage, "OnOff", {
			ImageTransparency = 0,
		})
		Tween.Play(holderStroke, "OnOff", {
			Transparency = 1,
		})
		-- Selection changes the stroke, so keep the PageFade base in sync.
		holderStroke:SetAttribute(UUID.Static("PageFadeBase"), 1)
	end

	local function playOff()
		Tween.Play(label, "OnOff", {
			TextTransparency = theme.PrimaryTextTransparency,
		})
		Tween.Play(button, "OnOff", {
			BackgroundTransparency = 1,
		})
		Tween.Play(activatedImage, "OnOff", {
			ImageTransparency = 1,
			Size = baseSize,
			ImageColor3 = Color3.fromRGB(180, 180, 180),
		})
		Tween.Play(backImage, "OnOff", {
			ImageTransparency = 1,
		})
		Tween.Play(holderStroke, "OnOff", {
			Transparency = theme.StrokeTransparency or 0.4,
		})
		holderStroke:SetAttribute(UUID.Static("PageFadeBase"), theme.StrokeTransparency or 0.4)
	end

	-- Hovering either the holder or the button drives the same visuals.
	local function enterHover()
		Tween.Play(bounceScale, "HoverIn", { Scale = 1.02 })
		if self.IsSelected then
			Tween.Play(activatedImage, "HoverIn", {
				Size = expandedSize,
				ImageColor3 = Color3.fromRGB(255, 255, 255),
			})
			Tween.Play(holderStroke, "HoverIn", {
				Transparency = 1,
			})
		else
			Tween.Play(holderStroke, "HoverIn", {
				Transparency = (theme.StrokeTransparency or 0.4) * 0.5,
			})
		end
	end
	local function leaveHover()
		Tween.Play(bounceScale, "HoverOut", { Scale = 1 })
		local isOn = self.IsSelected
		local targetColor = isOn and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(180, 180, 180)
		Tween.Play(activatedImage, "HoverOut", {
			Size = baseSize,
			ImageColor3 = targetColor,
		})
		Tween.Play(holderStroke, "HoverOut", {
			Transparency = isOn and 1 or (theme.StrokeTransparency or 0.4),
		})
	end
	local function pressDown()
		Tween.Play(bounceScale, "Fast", { Scale = 0.97 })
	end
	local function pressUp()
		Tween.Play(bounceScale, "HoverIn", { Scale = 1.02 })
	end
	local function resetInteraction()
		Tween.CancelAll(bounceScale)
		Tween.CancelAll(button)
		Tween.CancelAll(activatedImage)
		Tween.CancelAll(backImage)
		bounceScale.Scale = 1
		local isOn = self.IsSelected
		button.BackgroundTransparency = isOn and 0 or 1
		activatedImage.ImageTransparency = isOn and 0 or 1
		activatedImage.Size = baseSize
		activatedImage.ImageColor3 = isOn and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(180, 180, 180)
		backImage.ImageTransparency = isOn and 0 or 1
		Tween.CancelProperty(holderStroke, "Transparency")
		holderStroke.Transparency = isOn and 1 or (ThemeManager.Get("StrokeTransparency") or 0.4)
	end
	local function handleClick()
		if self.Group then
			self.Group:Select(self)
		end
	end
	for _, hit in ipairs({ holder, button }) do
		hit.MouseEnter:Connect(enterHover)
		hit.MouseLeave:Connect(leaveHover)
	end
	-- The button fills the holder, so its click covers the whole pill.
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

	if default then
		self._default = true
	end
	-- Stateless properties are bindings, needing no ApplyTheme body.
	ThemeManager.BindColor(label, "TextColor3", "PrimaryTextColor")
	ThemeManager.BindTransparency(label, "TextTransparency", "PrimaryTextTransparency")
	ThemeManager.BindColor(button, "BackgroundColor3", "PrimaryColor")
	ThemeManager.BindColor(holder, "BackgroundColor3", "InputBackgroundColor")
	ThemeManager.BindTransparency(holder, "BackgroundTransparency", "InputBackgroundTransparency")
	ThemeManager.BindColor(holderStroke, "Color", "StrokeColor")
	-- Selected hides the stroke; Unselected reads the theme value.
	self._strokeHandle = ThemeManager.BindTransparency(
		holderStroke,
		"Transparency",
		{ Selected = { value = 1 }, Unselected = "StrokeTransparency" },
		{ state = "Unselected" }
	)
	ThemeManager.Register(row, self)
	ComponentAPI.Apply(self, {
		Root = row,
		Label = label,
		Name = name,
		Reset = resetInteraction,
		Methods = {
			SetSelected = function(me, selected)
				me.IsSelected = selected
				me.Button:SetAttribute(UUID.Static("IsSelected"), selected)
				if me._strokeHandle then
					me._strokeHandle:SetState(selected and "Selected" or "Unselected")
				end
				if selected then
					playOn()
					if callback then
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
			ApplyTheme = function(me, newTheme)
				theme = ThemeManager.GetTheme(newTheme)
				me._theme = theme
				if me._strokeHandle then
					me._strokeHandle:SetState(me.IsSelected and "Selected" or "Unselected")
				end
				holderStroke:SetAttribute(UUID.Static("PageFadeBase"), holderStroke.Transparency)
				WallpaperManager.ApplyThumb(backImage, theme, "Base")
				backImage.Visible = not (theme.WallpaperEnabled == false)
				-- Re-apply state directly; ApplyTheme cancels in-flight tweens.
				if me.IsSelected then
					button.BackgroundTransparency = 0
					activatedImage.ImageTransparency = 0
					activatedImage.ImageColor3 = Color3.fromRGB(255, 255, 255)
					backImage.ImageTransparency = 0
				else
					button.BackgroundTransparency = 1
					activatedImage.ImageTransparency = 1
					backImage.ImageTransparency = 1
				end
			end,
			Destroy = function(_self)
				stopSpin()
				Tween.CancelAll(label)
				Tween.CancelAll(button)
				Tween.CancelAll(activatedImage)
				Tween.CancelAll(backImage)
				Tween.CancelAll(holderStroke)
				ThemeManager.UnbindInstance(label)
				ThemeManager.UnbindInstance(button)
				ThemeManager.UnbindInstance(holder)
				ThemeManager.UnbindInstance(holderStroke)
				ThemeManager.Unregister(row)
				if row and row.Parent then
					row:Destroy()
				end
			end,
		},
	})
	return self
end
return RadioButton
