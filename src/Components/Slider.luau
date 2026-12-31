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

local Tween = require("../Utils/Tween")
local WallpaperManager = require("../Utils/WallpaperManager")
local ThemeManager = require("../Themes/ThemeManager")
local IconProvider = require("../Utils/IconProvider")
local Constants = require("../Constants")
local ComponentRow = require("./ComponentRow")
local ValueReadout = require("./ValueReadout")
local ComponentAPI = require("../Utils/ComponentAPI")
local Lockable = require("../Utils/Lockable")
local UUID = require("../Utils/UUID")

local Slider = {}
Slider.__index = Slider

local TWEEN_INFO = TweenInfo.new(0.45, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local HELD_INFO = TweenInfo.new(0.3, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local FOLLOW_INFO = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local HANDLE_REST = Vector2.new(35, 15)
local HANDLE_HELD = Vector2.new(41, 17)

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
	local spinning = Settings.SpinningEnabled ~= false
	local self = setmetatable({}, Slider)
	self._theme = theme

	local name = Settings.Name or "Slider"
	local min = if Settings.Min ~= nil then Settings.Min else 0
	local max = if Settings.Max ~= nil then Settings.Max else 100
	local increment = if Settings.Increment ~= nil then Settings.Increment else 1
	local default = if Settings.Default ~= nil then Settings.Default else 50
	if increment <= 0 then
		increment = 1
	end
	local precision = if Settings.Precision ~= nil then Settings.Precision else decimalsOf(increment)

	if min > max then
		min, max = max, min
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
	holder.Size = UDim2.new(0.9, 0, 0, 4)
	holder.Position = UDim2.new(0.5, 0, 0.62, 5)
	holder.BorderColor3 = Color3.fromRGB(255, 255, 255)
	holder.Parent = row
	local holderCorner = Instance.new("UICorner")
	holderCorner.CornerRadius = UDim.new(0, 4)
	holderCorner.Parent = holder
	local holderShadow = Instance.new("UIShadow")
	holderShadow.ShowBehindParent = false
	holderShadow.Parent = holder

	local visual = Instance.new("Frame")
	visual.Name = UUID.Static("SliderVisual")
	visual.BorderSizePixel = 0
	visual.BackgroundColor3 = (theme and theme.PrimaryColor)
	visual.Size = UDim2.fromScale(0, 1)
	visual.BorderColor3 = Color3.fromRGB(0, 0, 0)
	visual.Parent = holder
	local visualCorner = Instance.new("UICorner")
	visualCorner.CornerRadius = UDim.new(0, 4)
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
	backCorner.CornerRadius = UDim.new(0, 4)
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
	thumb.Image = "rbxasset://textures/ui/GuiImagePlaceholder.png"
	thumb.Size = UDim2.fromOffset(HANDLE_REST.X, HANDLE_REST.Y)
	thumb.BorderColor3 = Color3.fromRGB(0, 0, 0)
	thumb.Parent = visual
	local thumbCorner = Instance.new("UICorner")
	thumbCorner.CornerRadius = UDim.new(1, 0)
	thumbCorner.Parent = thumb
	local thumbStroke = Instance.new("UIStroke")
	thumbStroke.Color = theme.AccentColor or Color3.fromRGB(255, 255, 255)
	thumbStroke.Transparency = 1
	thumbStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	thumbStroke.Parent = thumb

	local controlHolder = Instance.new("Frame")
	controlHolder.Name = UUID.Static("ControlHolder")
	controlHolder.AnchorPoint = Vector2.new(1, 0.5)
	controlHolder.Position = UDim2.fromScale(1, 0.25)
	controlHolder.Size = UDim2.fromOffset(50, 10)
	controlHolder.BackgroundTransparency = 1
	controlHolder.Parent = row

	local controlLayout = Instance.new("UIListLayout")
	controlLayout.FillDirection = Enum.FillDirection.Horizontal
	controlLayout.Padding = UDim.new(0, 5)
	controlLayout.SortOrder = Enum.SortOrder.LayoutOrder
	controlLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	controlLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	controlLayout.Parent = controlHolder

	local readout = ValueReadout.new(controlHolder, {
		Theme = theme,
		Width = 45,
		Height = 17,
		TextSize = 11,
		OdometerHeight = 16,
		CornerRadius = 4,
		LayoutOrder = 1,
	})

	local percentLabel = Instance.new("TextLabel")
	percentLabel.Name = UUID.Static("PercentageStat")
	percentLabel.LayoutOrder = 2
	-- A zero-width wrapping label renders one glyph per line.
	percentLabel.TextWrapped = false
	percentLabel.TextTruncate = Enum.TextTruncate.None
	percentLabel.BorderSizePixel = 0
	percentLabel.Size = UDim2.fromOffset(0, 16)
	percentLabel.AutomaticSize = Enum.AutomaticSize.X
	percentLabel.TextSize = 11
	percentLabel.TextYAlignment = Enum.TextYAlignment.Center
	percentLabel.TextTransparency = theme.SecondaryTextTransparency
	percentLabel.BackgroundColor3 = Color3.fromRGB(55, 55, 55)
	percentLabel.FontFace = Constants.Font(Enum.FontWeight.Bold)
	percentLabel.TextColor3 = theme.SecondaryTextColor
	percentLabel.BackgroundTransparency = 1
	percentLabel.Text = "0%"
	percentLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), percentLabel.TextTransparency)
	percentLabel.Parent = controlHolder

	local resetBtn = Instance.new("ImageButton")
	resetBtn.Name = UUID.Static("ResetButton")
	resetBtn.LayoutOrder = 3
	resetBtn.BorderSizePixel = 0
	resetBtn.AutoButtonColor = false
	resetBtn.BackgroundTransparency = 1
	resetBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	resetBtn.Image = IconProvider.Get("rotate-ccw") or "rbxassetid://110116685948665"
	resetBtn.ImageColor3 = theme.AccentColor
	resetBtn.Size = UDim2.fromOffset(13, 13)
	resetBtn.BorderColor3 = Color3.fromRGB(0, 0, 0)
	resetBtn.AnchorPoint = Vector2.new(0, 0)
	resetBtn.Parent = controlHolder
	local resetAspect = Instance.new("UIAspectRatioConstraint")
	resetAspect.Parent = resetBtn

	local currentValue = snapTo({ min, max }, increment, default)
	local isDragging = false
	local isHovered = false
	local draggingTouch = nil
	local dragConnection = nil
	local destroyed = false
	local resetToken = 0
	local resetHovered = false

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
		if destroyed or self:IsLocked() then
			return
		end
		local travel = math.max(holder.AbsoluteSize.X, 0)
		if travel <= 0 then
			return
		end
		local pointerX = if draggingTouch then draggingTouch.Position.X else UserInputService:GetMouseLocation().X
		local ratio = ratioFromPointer(pointerX, holder.AbsolutePosition.X, travel)
		local value = snapTo({ min, max }, increment, min + ratio * (max - min))
		if value ~= currentValue then
			local up = value > currentValue
			currentValue = value
			renderProgress(FOLLOW_INFO)
			readout:SetValue(formatValue(value), up)
			percentLabel.Text = math.round(ratio * 100) .. "%"
			if Settings.Callback and Lockable.CanNotify(self) then
				Settings.Callback(value)
			end
		end
	end

	local function endDrag()
		if not isDragging then
			return
		end
		isDragging = false
		draggingTouch = nil
		setHeld(false)
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		updateVisibility()
	end

	local function beginDrag(input)
		if destroyed or isDragging or self:IsLocked() then
			return
		end
		isDragging = true
		if input and input.UserInputType == Enum.UserInputType.Touch then
			draggingTouch = input
		else
			draggingTouch = nil
		end
		setHeld(true)
		updateFromMouse()
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		dragConnection = RunService.RenderStepped:Connect(function()
			if destroyed or not isDragging then
				if dragConnection then
					dragConnection:Disconnect()
					dragConnection = nil
				end
				return
			end
			if self:IsLocked() then
				endDrag()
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
		if Settings.Callback and Lockable.CanNotify(self) then
			Settings.Callback(value)
		end
	end

	readout.OnCommit = function(value)
		if destroyed or self:IsLocked() then
			return
		end
		updateSlider(value, true)
	end

	local function triggerReset()
		if destroyed or self:IsLocked() then
			return
		end
		resetToken += 1
		local token = resetToken
		updateSlider(default, true)
		Tween.Play(
			resetBtn,
			TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Rotation = resetBtn.Rotation + 360 }
		)
		Tween.Play(
			resetBtn,
			TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(10, 10) }
		)
		task.delay(0.12, function()
			if destroyed or resetToken ~= token or not resetBtn.Parent then
				return
			end
			Tween.Play(
				resetBtn,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Size = UDim2.fromOffset(13, 13) }
			)
		end)
	end

	resetBtn.MouseButton1Click:Connect(triggerReset)
	resetBtn.MouseEnter:Connect(function()
		resetHovered = true
		resetBtn.ImageColor3 = theme.AccentColor
		Tween.Play(resetBtn, "Fast", { ImageTransparency = 0.2 })
	end)
	resetBtn.MouseLeave:Connect(function()
		resetHovered = false
		resetBtn.ImageColor3 = theme.AccentColor
		Tween.Play(resetBtn, "Fast", { ImageTransparency = 0 })
	end)

	local function startSpin()
		if not spinning then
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
	row.Destroying:Connect(function()
		destroyed = true
		disconnectAll()
	end)

	local function applyTheme(newTheme)
		theme = ThemeManager.GetTheme(newTheme) or theme
		self._theme = theme
		label.TextColor3 = theme.PrimaryTextColor or label.TextColor3
		local labelTransparency = theme.PrimaryTextTransparency or 0.45
		label.TextTransparency = labelTransparency
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), labelTransparency)
		percentLabel.TextColor3 = theme.SecondaryTextColor or percentLabel.TextColor3
		WallpaperManager.ApplyThumb(backImage, theme, "Base")
		holder.BackgroundTransparency = 0
		visual.BackgroundTransparency = 0
		Tween.CancelProperty(resetBtn, "ImageTransparency")
		resetBtn.ImageTransparency = if resetHovered then 0.2 else 0
		thumb.BackgroundTransparency = if isDragging then 0.7 else 0
		thumbStroke.Transparency = if isDragging then 0.6 else 1
		updateVisibility(true)
		renderProgress(nil)
	end

	updateSlider(currentValue, false)
	updateVisibility(true)
	applyTheme(theme)

	ThemeManager.BindColor(holder, "BackgroundColor3", "Undercolor")
	ThemeManager.BindColor(visual, "BackgroundColor3", "PrimaryColor")
	ThemeManager.BindColor(resetBtn, "ImageColor3", "AccentColor")
	ThemeManager.BindColor(holderShadow, "Color", "ComponentShadowColor")
	ThemeManager.BindColor(thumb, "BackgroundColor3", "AccentColor")
	ThemeManager.BindColor(thumbStroke, "Color", "AccentColor")
	ThemeManager.Bind(backImage, "Visible", "WallpaperEnabled", {
		transform = function(v)
			return v ~= false
		end,
	})

	ThemeManager.Register(row, self)

	local function resetInteraction()
		isHovered = false
		resetHovered = false
		isDragging = false
		draggingTouch = nil
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		if destroyed then
			return
		end
		resetToken += 1
		Tween.CancelAll(resetBtn)
		resetBtn.Rotation = 0
		resetBtn.Size = UDim2.fromOffset(13, 13)
		resetBtn.ImageTransparency = 0
		resetBtn.ImageColor3 = theme.AccentColor
		setHeld(false, true)
		updateVisibility(true)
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
				spinning = enabled == true
				if spinning then
					startSpin()
				else
					stopSpin()
				end
			end,
			ApplyTheme = function(me, newTheme)
				applyTheme(newTheme)
				me._theme = theme
			end,
			Destroy = function()
				destroyed = true
				disconnectAll()
				Tween.CancelAllUnder(row)
				ThemeManager.UnbindInstance(holder)
				ThemeManager.UnbindInstance(visual)
				ThemeManager.UnbindInstance(resetBtn)
				ThemeManager.UnbindInstance(holderShadow)
				ThemeManager.UnbindInstance(thumb)
				ThemeManager.UnbindInstance(thumbStroke)
				ThemeManager.UnbindInstance(backImage)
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
