--[[
	Aetheris/Components/Slider.luau

	Draggable value slider; the drag mechanics are a port of Rayfield Gen 2. The
	pill is a child of the fill and rides its leading edge.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
	Based on Rayfield Gen 2 code (MPL-2.0)
	https://github.com/SiriusSoftwareLtd/rayfield-gen2
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Tween = require("../Utils/Tween")
local IconProvider = require("../Utils/IconProvider")
local WallpaperManager = require("../Utils/WallpaperManager")
local ThemeManager = require("../Themes/ThemeManager")
local Constants = require("../Constants")
local ComponentRow = require("./ComponentRow")
local ValueReadout = require("./ValueReadout")
local ComponentAPI = require("../Utils/ComponentAPI")
local UUID = require("../Utils/UUID")

local Slider = {}
Slider.__index = Slider

local TWEEN_INFO = TweenInfo.new(0.45, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local HELD_INFO = TweenInfo.new(0.3, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local FOLLOW_INFO = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local TRACK_HEIGHT = 6
local HANDLE_REST = Vector2.new(18, 18)
local HANDLE_HELD = Vector2.new(22, 22)
local RESET_SIZE = Vector2.new(22, 22)
local RESET_ICON_SIZE = Vector2.new(12, 12)

local function decimalsOf(step)
	local decimals = 0
	while decimals < 6 do
		local scaled = step * 10 ^ decimals
		if math.abs(scaled - math.round(scaled)) < 1e-9 then
			break
		end
		decimals += 1
	end
	return decimals
end

-- Snap to a grid anchored at range[1]; a zero-anchored grid cannot express it.
local function snapTo(range, increment, value)
	local snapped = range[1] + math.round((value - range[1]) / increment) * increment
	return math.clamp(snapped, range[1], range[2])
end

local function fillSize(ratio)
	return UDim2.fromScale(ratio, 1)
end

local function handleOffset()
	return UDim2.fromScale(1, 0.5)
end

local function ratioFromPointer(x, left, travel)
	return math.clamp((x - left) / travel, 0, 1)
end

function Slider.new(parent, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local spinEnabled = (Settings.SpinningEnabled == nil) and true or Settings.SpinningEnabled
	local self = setmetatable({}, Slider)
	self._theme = theme

	local name = Settings.Name or "Slider"
	local min = Settings.Min or 0
	local max = Settings.Max or 100
	local increment = Settings.Increment or 1
	local default = Settings.Default or 50
	local precision = Settings.Precision or decimalsOf(increment)

	if min > max then
		min, max = max, min
	end
	if increment <= 0 then
		increment = 1
	end

	local row, label = ComponentRow.new(parent, {
		Name = name,
		RowName = name .. "Slider",
		Theme = theme,
		Height = 52,
		LabelWidth = 0.5,
		LabelHeight = 0.4,
		LabelTextSize = 14,
		LabelPosition = UDim2.fromScale(0, 0.05),
		LabelAnchorPoint = Vector2.new(0, 0),
		BindLabelColor = false,
		BindLabelTransparency = false,
	})
	label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), label.TextTransparency)

	local holder = Instance.new("Frame")
	holder.Name = UUID.Static("SliderHolder")
	holder.BorderSizePixel = 0
	holder.BackgroundColor3 = theme.Undercolor
	holder.BackgroundTransparency = 0
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Size = UDim2.new(0.9, 0, 0, TRACK_HEIGHT)
	holder.Position = UDim2.fromScale(0.5, 0.68)
	holder.BorderColor3 = Color3.fromRGB(255, 255, 255)
	holder.Parent = row
	local holderCorner = Instance.new("UICorner")
	holderCorner.CornerRadius = UDim.new(1, 0)
	holderCorner.Parent = holder
	local holderStroke = Instance.new("UIStroke")
	holderStroke.Color = theme.AccentColor or Color3.fromRGB(255, 255, 255)
	holderStroke.Transparency = 0.86
	holderStroke.Thickness = 1
	holderStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	holderStroke.Parent = holder
	local holderShadow = Instance.new("UIShadow")
	holderShadow.ShowBehindParent = false
	holderShadow.Color = theme.ComponentShadowColor or Color3.new(0, 0, 0)
	holderShadow.Transparency = 0.72
	holderShadow.BlurRadius = UDim.new(0, 6)
	holderShadow.Offset = UDim2.fromOffset(0, 2)
	holderShadow.Parent = holder

	local visual = Instance.new("Frame")
	visual.Name = UUID.Static("SliderVisual")
	visual.BorderSizePixel = 0
	visual.BackgroundColor3 = (theme and theme.PrimaryColor)
	visual.Size = UDim2.fromScale(0, 1)
	visual.BorderColor3 = Color3.fromRGB(0, 0, 0)
	visual.Parent = holder
	local visualCorner = Instance.new("UICorner")
	visualCorner.CornerRadius = UDim.new(1, 0)
	visualCorner.Parent = visual

	local backImage = Instance.new("ImageLabel")
	backImage.Name = UUID.Static("BackImage")
	backImage.BorderSizePixel = 0
	backImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	backImage.ImageTransparency = 0.5
	backImage.AnchorPoint = Vector2.new(0.5, 0.5)
	WallpaperManager.ApplyThumb(backImage, theme, "Base")
	backImage:SetAttribute(UUID.Static("IsThemeSheen"), true)
	backImage.Size = UDim2.fromScale(1, 1)
	backImage.BorderColor3 = Color3.fromRGB(0, 0, 0)
	backImage.BackgroundTransparency = 1
	backImage.Position = UDim2.fromScale(0.5, 0.5)
	backImage.Parent = visual
	backImage.Visible = not (theme and theme.WallpaperEnabled == false)
	local backCorner = Instance.new("UICorner")
	backCorner.CornerRadius = UDim.new(1, 0)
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

	local thumb = Instance.new("ImageButton")
	thumb.Name = UUID.Static("SliderButton")
	thumb.BorderSizePixel = 0
	thumb.AutoButtonColor = false
	thumb.ImageTransparency = 1
	thumb.BackgroundTransparency = 0
	thumb.BackgroundColor3 = theme.AccentColor or Color3.fromRGB(255, 255, 255)
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.Position = handleOffset()
	thumb.Image = ""
	thumb.Size = UDim2.fromOffset(HANDLE_REST.X, HANDLE_REST.Y)
	thumb.BorderColor3 = Color3.fromRGB(0, 0, 0)
	thumb.Parent = visual
	local thumbCorner = Instance.new("UICorner")
	thumbCorner.CornerRadius = UDim.new(1, 0)
	thumbCorner.Parent = thumb
	local thumbShadow = Instance.new("UIShadow")
	thumbShadow.Color = theme.AccentColor or Color3.fromRGB(255, 255, 255)
	thumbShadow.Transparency = 0.55
	thumbShadow.BlurRadius = UDim.new(0, 10)
	thumbShadow.Offset = UDim2.fromOffset(0, 2)
	thumbShadow.Parent = thumb
	local thumbStroke = Instance.new("UIStroke")
	thumbStroke.Color = Color3.fromRGB(255, 255, 255)
	thumbStroke.Transparency = 1
	thumbStroke.Thickness = 1
	thumbStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	thumbStroke.Parent = thumb
	local thumbDot = Instance.new("Frame")
	thumbDot.Name = UUID.Static("SliderThumbDot")
	thumbDot.BorderSizePixel = 0
	thumbDot.AnchorPoint = Vector2.new(0.5, 0.5)
	thumbDot.Position = UDim2.fromScale(0.5, 0.5)
	thumbDot.Size = UDim2.fromOffset(6, 6)
	thumbDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	thumbDot.BackgroundTransparency = 0.1
	thumbDot.ZIndex = 3
	thumbDot.Parent = thumb
	local thumbDotCorner = Instance.new("UICorner")
	thumbDotCorner.CornerRadius = UDim.new(1, 0)
	thumbDotCorner.Parent = thumbDot

	local controlHolder = Instance.new("Frame")
	controlHolder.Name = UUID.Static("ControlHolder")
	controlHolder.AnchorPoint = Vector2.new(1, 0)
	controlHolder.Position = UDim2.new(1, 0, 0, 2)
	controlHolder.Size = UDim2.fromOffset(120, 20)
	controlHolder.BackgroundTransparency = 1
	controlHolder.Parent = row

	local controlLayout = Instance.new("UIListLayout")
	controlLayout.FillDirection = Enum.FillDirection.Horizontal
	controlLayout.Padding = UDim.new(0, 6)
	controlLayout.SortOrder = Enum.SortOrder.LayoutOrder
	controlLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	controlLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	controlLayout.Parent = controlHolder

	local readout = ValueReadout.new(controlHolder, {
		Theme = theme,
		Width = 48,
		Height = 20,
		TextSize = 11,
		OdometerHeight = 17,
		CornerRadius = 6,
		LayoutOrder = 1,
	})

	local percentLabel = Instance.new("TextLabel")
	percentLabel.Name = UUID.Static("PercentageStat")
	percentLabel.LayoutOrder = 2
	-- A zero-width wrapping label renders one glyph per line.
	percentLabel.TextWrapped = false
	percentLabel.TextTruncate = Enum.TextTruncate.None
	percentLabel.BorderSizePixel = 0
	percentLabel.Size = UDim2.fromOffset(0, 18)
	percentLabel.AutomaticSize = Enum.AutomaticSize.X
	percentLabel.TextSize = 11
	percentLabel.TextYAlignment = Enum.TextYAlignment.Center
	percentLabel.TextTransparency = theme.SecondaryTextTransparency
	percentLabel.BackgroundColor3 = Color3.fromRGB(55, 55, 55)
	percentLabel.FontFace = Constants.Font(Enum.FontWeight.Bold)
	percentLabel.TextColor3 = theme.SecondaryTextColor
	percentLabel.BackgroundTransparency = 1
	percentLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), percentLabel.TextTransparency)
	percentLabel.Parent = controlHolder

	local resetBtn = Instance.new("ImageButton")
	resetBtn.Name = UUID.Static("ResetButton")
	resetBtn.LayoutOrder = 3
	resetBtn.BorderSizePixel = 0
	resetBtn.AutoButtonColor = false
	resetBtn.Image = ""
	resetBtn.BackgroundColor3 = theme.Undercolor or Color3.fromRGB(55, 55, 55)
	resetBtn.BackgroundTransparency = 1
	resetBtn.Size = UDim2.fromOffset(RESET_SIZE.X, RESET_SIZE.Y)
	resetBtn.BorderColor3 = Color3.fromRGB(0, 0, 0)
	resetBtn.Parent = controlHolder
	local resetCorner = Instance.new("UICorner")
	resetCorner.CornerRadius = UDim.new(1, 0)
	resetCorner.Parent = resetBtn
	local resetIcon = Instance.new("ImageLabel")
	resetIcon.Name = UUID.Static("ResetIcon")
	resetIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	resetIcon.Position = UDim2.fromScale(0.5, 0.5)
	resetIcon.Size = UDim2.fromOffset(RESET_ICON_SIZE.X, RESET_ICON_SIZE.Y)
	resetIcon.BackgroundTransparency = 1
	resetIcon.BorderSizePixel = 0
	resetIcon.Image = IconProvider.Get("rotate-ccw") or "rbxassetid://110116685948665"
	resetIcon.ImageColor3 = theme.AccentColor or Color3.fromRGB(255, 255, 255)
	resetIcon.ImageTransparency = 0.2
	resetIcon.Parent = resetBtn

	local currentValue = snapTo({ min, max }, increment, default)
	local isDragging = false
	local isHovered = false
	local dragConnection = nil

	local function formatValue(val)
		return string.format("%." .. precision .. "f", val)
	end

	local function renderProgress(info)
		local span = max - min
		local ratio = (span ~= 0) and math.clamp((currentValue - min) / span, 0, 1) or 0
		local size = fillSize(ratio)
		Tween.CancelProperty(visual, "Size")
		if info then
			Tween.Play(visual, info, { Size = size })
		else
			visual.Size = size
		end
	end

	local function setHeld(held, instant)
		local target = held and HANDLE_HELD or HANDLE_REST
		local transparency = held and 0.7 or 0
		local strokeTransparency = held and 0.6 or 1
		if instant then
			Tween.CancelAll(thumb)
			Tween.CancelAll(thumbStroke)
			thumb.Size = UDim2.fromOffset(target.X, target.Y)
			thumb.BackgroundTransparency = transparency
			thumbStroke.Transparency = strokeTransparency
			renderProgress(nil)
			return
		end
		Tween.Play(thumb, HELD_INFO, {
			Size = UDim2.fromOffset(target.X, target.Y),
			BackgroundTransparency = transparency,
		})
		Tween.Play(thumbStroke, HELD_INFO, { Transparency = strokeTransparency })
		renderProgress(HELD_INFO)
	end

	local function updateVisibility(instant)
		local active = isHovered or isDragging
		local target = active and 0 or 0.5
		percentLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), target)
		if instant then
			Tween.CancelProperty(percentLabel, "TextTransparency")
			Tween.CancelProperty(backImage, "ImageTransparency")
			percentLabel.TextTransparency = target
			backImage.ImageTransparency = target
			return
		end
		Tween.Play(percentLabel, "Fast", { TextTransparency = target })
		Tween.Play(backImage, "Fast", { ImageTransparency = target })
	end

	local function updateFromMouse()
		if self:IsLocked() then
			return
		end
		local travel = math.max(holder.AbsoluteSize.X, 0)
		if travel <= 0 then
			return
		end
		local ratio = ratioFromPointer(UserInputService:GetMouseLocation().X, holder.AbsolutePosition.X, travel)
		local value = snapTo({ min, max }, increment, min + ratio * (max - min))
		if value ~= currentValue then
			local up = value > currentValue
			currentValue = value
			renderProgress(FOLLOW_INFO)
			readout:SetValue(formatValue(value), up)
			percentLabel.Text = math.round(ratio * 100) .. "%"
			if Settings.Callback then
				Settings.Callback(value)
			end
		end
	end

	local function endDrag()
		if not isDragging then
			return
		end
		isDragging = false
		setHeld(false)
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		updateVisibility()
	end

	local function beginDrag(_input)
		if self:IsLocked() then
			return
		end
		isDragging = true
		setHeld(true)
		updateFromMouse()
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		dragConnection = RunService.RenderStepped:Connect(function()
			if not isDragging then
				if dragConnection then
					dragConnection:Disconnect()
					dragConnection = nil
				end
				return
			end
			updateFromMouse()
		end)
	end

	thumb.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			beginDrag(input)
		end
	end)

	holder.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			beginDrag(input)
		end
	end)

	local inputEndedConnection = UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			endDrag()
		end
	end)

	-- Window focus loss ends the drag because InputEnded may not fire.
	local focusReleasedConnection = UserInputService.WindowFocusReleased:Connect(endDrag)

	thumb.MouseEnter:Connect(function()
		isHovered = true
		updateVisibility()
	end)
	thumb.MouseLeave:Connect(function()
		isHovered = false
		updateVisibility()
	end)

	local function updateSlider(value, snapSmooth)
		value = snapTo({ min, max }, increment, value)
		local up = value >= currentValue
		currentValue = value
		local span = max - min
		local ratio = (span ~= 0) and math.clamp((value - min) / span, 0, 1) or 0
		renderProgress(snapSmooth and TWEEN_INFO or nil)
		percentLabel.Text = math.round(ratio * 100) .. "%"
		readout:SetValue(formatValue(value), snapSmooth and up or nil)
		if Settings.Callback then
			Settings.Callback(value)
		end
	end

	readout.OnCommit = function(value)
		if self:IsLocked() then
			return
		end
		updateSlider(value, true)
	end

	resetBtn.MouseButton1Click:Connect(function()
		if self:IsLocked() then
			return
		end
		updateSlider(default, true)
		TweenService:Create(
			resetIcon,
			TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Rotation = resetIcon.Rotation + 360 }
		):Play()
		TweenService:Create(
			resetBtn,
			TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(RESET_SIZE.X - 4, RESET_SIZE.Y - 4) }
		):Play()
		task.delay(0.12, function()
			if resetBtn.Parent then
				TweenService:Create(
					resetBtn,
					TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Size = UDim2.fromOffset(RESET_SIZE.X, RESET_SIZE.Y) }
				):Play()
			end
		end)
	end)
	resetBtn.MouseEnter:Connect(function()
		Tween.Play(resetBtn, "Fast", { BackgroundTransparency = 0.84 })
		Tween.Play(resetIcon, "Fast", { ImageTransparency = 0 })
	end)
	resetBtn.MouseLeave:Connect(function()
		Tween.Play(resetBtn, "Fast", { BackgroundTransparency = 1 })
		Tween.Play(resetIcon, "Fast", { ImageTransparency = 0.2 })
	end)

	local function startSpin()
		if not spinEnabled then
			return
		end
		gradient.Rotation = 0
		Tween.StartSpin(gradient, { Rotation = 360 }, "SpinIdle")
	end
	local function stopSpin()
		Tween.StopSpin(gradient)
	end
	startSpin()

	local function disconnectAll()
		endDrag()
		stopSpin()
		-- Disconnect service signals with the slider, or the closure keeps the window subtree alive.
		if inputEndedConnection then
			inputEndedConnection:Disconnect()
			inputEndedConnection = nil
		end
		if focusReleasedConnection then
			focusReleasedConnection:Disconnect()
			focusReleasedConnection = nil
		end
	end
	row.Destroying:Connect(disconnectAll)

	updateSlider(currentValue, false)
	updateVisibility(true)

	ThemeManager.BindColor(holder, "BackgroundColor3", "Undercolor")
	ThemeManager.BindColor(holderStroke, "Color", "AccentColor")
	ThemeManager.BindColor(holderShadow, "Color", "ComponentShadowColor")
	ThemeManager.BindColor(visual, "BackgroundColor3", "PrimaryColor")
	ThemeManager.BindColor(thumb, "BackgroundColor3", "AccentColor")
	ThemeManager.BindColor(thumbShadow, "Color", "AccentColor")
	ThemeManager.BindColor(resetBtn, "BackgroundColor3", "Undercolor")
	ThemeManager.BindColor(resetIcon, "ImageColor3", "AccentColor")
	ThemeManager.Bind(backImage, "Visible", "WallpaperEnabled", {
		transform = function(v)
			return v ~= false
		end,
	})

	ThemeManager.Register(row, self)

	local function resetInteraction()
		isHovered = false
		isDragging = false
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		setHeld(false, true)
		updateVisibility(true)
		Tween.CancelAll(resetBtn)
		Tween.CancelAll(resetIcon)
		resetBtn.Size = UDim2.fromOffset(RESET_SIZE.X, RESET_SIZE.Y)
		resetBtn.BackgroundTransparency = 1
		resetIcon.ImageTransparency = 0.2
		if readout.ResetInteraction then
			readout:ResetInteraction()
		end
	end

	ComponentAPI.Apply(self, {
		Root = row,
		Label = label,
		Name = name,
		Flag = Settings.Flag,
		Reset = resetInteraction,
		OnLockChanged = function(_, locked)
			if locked then
				endDrag()
			end
		end,
		Methods = {
			UpdateValue = function(_, newValue)
				updateSlider(newValue, true)
			end,
			GetValue = function()
				return currentValue
			end,
			EnableSpinning = function(_, enabled)
				if enabled then
					startSpin()
				else
					stopSpin()
				end
			end,
			ApplyTheme = function(me, newTheme)
				theme = ThemeManager.GetTheme(newTheme)
				me._theme = theme
				local accent = theme.AccentColor or Color3.fromRGB(255, 255, 255)
				label.TextColor3 = theme.PrimaryTextColor or label.TextColor3
				local labelTransparency = theme.PrimaryTextTransparency or 0.45
				label.TextTransparency = labelTransparency
				label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), labelTransparency)
				percentLabel.TextColor3 = theme.SecondaryTextColor or percentLabel.TextColor3
				WallpaperManager.ApplyThumb(backImage, theme, "Base")
				holder.BackgroundColor3 = theme.Undercolor or holder.BackgroundColor3
				holder.BackgroundTransparency = 0
				holderStroke.Color = accent
				holderShadow.Color = theme.ComponentShadowColor or holderShadow.Color
				visual.BackgroundColor3 = theme.PrimaryColor or visual.BackgroundColor3
				visual.BackgroundTransparency = 0
				thumb.BackgroundColor3 = accent
				thumb.BackgroundTransparency = if isDragging then 0.7 else 0
				thumbShadow.Color = accent
				thumbStroke.Transparency = if isDragging then 0.6 else 1
				resetBtn.BackgroundColor3 = theme.Undercolor or resetBtn.BackgroundColor3
				resetBtn.BackgroundTransparency = 1
				resetIcon.ImageColor3 = accent
				resetIcon.ImageTransparency = 0.2
				updateVisibility(true)
				renderProgress(nil)
			end,
			Destroy = function()
				disconnectAll()
				ThemeManager.UnbindInstance(holder)
				ThemeManager.UnbindInstance(holderStroke)
				ThemeManager.UnbindInstance(holderShadow)
				ThemeManager.UnbindInstance(visual)
				ThemeManager.UnbindInstance(thumb)
				ThemeManager.UnbindInstance(thumbShadow)
				ThemeManager.UnbindInstance(resetBtn)
				ThemeManager.UnbindInstance(resetIcon)
				readout:Destroy()
				if row.Parent then
					row:Destroy()
				end
			end,
		},
	})
	return self
end

return Slider
