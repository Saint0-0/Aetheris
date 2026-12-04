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
local Icons = require("../Assets/Icons")
local WallpaperManager = require("../Utils/WallpaperManager")
local ThemeManager = require("../Themes/ThemeManager")
local ActiveTheme = require("../Themes/ActiveTheme")
local Constants = require("../Constants")
local ComponentRow = require("./ComponentRow")
local ValueReadout = require("./ValueReadout")
local ComponentAPI = require("../Utils/ComponentAPI")
local PageAwareness = require("../Utils/PageAwareness")
local UUID = require("../Utils/UUID")

local Slider = {}
Slider.__index = Slider

local TWEEN_INFO = TweenInfo.new(0.45, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local HELD_INFO = TweenInfo.new(0.3, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local FOLLOW_INFO = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local HANDLE_REST = Vector2.new(35, 15)
local HANDLE_HELD = Vector2.new(41, 17)

-- Float error must not inflate the decimal count.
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

	-- Keep the range ascending and the increment positive for clamp and snap.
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
	})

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
	-- Page fades make the holder translucent, so the shadow must not sit behind the track.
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
	thumb.Parent = visual -- carried by the fill, not positioned on the track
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
	controlHolder.AnchorPoint = Vector2.new(1, 0)
	controlHolder.Position = UDim2.fromScale(1, 0.05)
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
	-- A zero-width label with wrapping on renders one glyph per line; let the
	-- automatic width hug the text and keep it on a single line.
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
	percentLabel.Parent = controlHolder

	local resetBtn = Instance.new("ImageButton")
	resetBtn.Name = UUID.Static("ResetButton")
	resetBtn.LayoutOrder = 3
	resetBtn.BorderSizePixel = 0
	resetBtn.AutoButtonColor = false
	resetBtn.BackgroundTransparency = 1
	resetBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	resetBtn.Image = Icons["rotate-ccw"] or "rbxassetid://110116685948665"
	resetBtn.ImageColor3 = theme.AccentColor
	resetBtn.Size = UDim2.fromOffset(13, 13)
	resetBtn.BorderColor3 = Color3.fromRGB(0, 0, 0)
	-- UIListLayout owns the slot position; anchoring would shift it out.
	resetBtn.AnchorPoint = Vector2.new(0, 0)
	resetBtn.Parent = controlHolder
	local resetAspect = Instance.new("UIAspectRatioConstraint")
	resetAspect.Parent = resetBtn

	local currentValue = snapTo({ min, max }, increment, default)
	local isDragging = false
	local isHovered = false
	local dragConnection = nil

	local function formatValue(val)
		return string.format("%." .. precision .. "f", val)
	end

	-- One Size write moves fill and pill; the Tween registry avoids races.
	local function renderProgress(info)
		local span = max - min
		local ratio = (span ~= 0) and math.clamp((currentValue - min) / span, 0, 1) or 0
		local size = fillSize(ratio)
		if info then
			Tween.Play(visual, info, { Size = size })
		else
			Tween.CancelAll(visual)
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
		isDragging = true
		setHeld(true)
		updateFromMouse()
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		-- Per-frame follow while held; it stops itself when the drag ends.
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

	-- Losing window focus also ends the drag, since InputEnded may not fire.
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
		-- The first paint snaps because no digit precedes it.
		readout:SetValue(formatValue(value), snapSmooth and up or nil)
		if Settings.Callback then
			Settings.Callback(value)
		end
	end

	readout.OnCommit = function(value)
		updateSlider(value, true)
	end

	resetBtn.MouseButton1Click:Connect(function()
		updateSlider(default, true)
		TweenService:Create(
			resetBtn,
			TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Rotation = resetBtn.Rotation + 360 }
		):Play()
		-- Squash and pop so the click reads even if the spin is missed.
		TweenService:Create(
			resetBtn,
			TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(10, 10) }
		):Play()
		task.delay(0.12, function()
			if resetBtn.Parent then
				TweenService:Create(
					resetBtn,
					TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Size = UDim2.fromOffset(13, 13) }
				):Play()
			end
		end)
	end)
	resetBtn.MouseEnter:Connect(function()
		resetBtn.ImageColor3 = (ActiveTheme.theme or theme).AccentColor
		Tween.Play(resetBtn, "Fast", { ImageTransparency = 0.2 })
	end)
	resetBtn.MouseLeave:Connect(function()
		resetBtn.ImageColor3 = (ActiveTheme.theme or theme).AccentColor
		Tween.Play(resetBtn, "Fast", { ImageTransparency = 0 })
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
		-- Service signals outlive the row, so drop them with the slider or the
		-- closure keeps the whole window subtree alive.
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
	updateVisibility()

	-- Off-page the fill collapses; instant snaps it at registration.
	PageAwareness.Register(row, {
		Gate = "PageAnimations",
		OnInactive = function(instant)
			if instant then
				visual.Size = fillSize(0)
			else
				Tween.Play(visual, "Fast", { Size = fillSize(0) })
			end
		end,
		OnActive = function()
			renderProgress(TWEEN_INFO)
		end,
	})

	ThemeManager.BindColor(label, "TextColor3", "PrimaryTextColor")
	ThemeManager.BindTransparency(label, "TextTransparency", "PrimaryTextTransparency")
	ThemeManager.BindColor(holder, "BackgroundColor3", "Undercolor")
	ThemeManager.BindColor(visual, "BackgroundColor3", "PrimaryColor")
	ThemeManager.BindColor(resetBtn, "ImageColor3", "AccentColor")
	ThemeManager.BindColor(percentLabel, "TextColor3", "SecondaryTextColor")
	ThemeManager.BindTransparency(percentLabel, "TextTransparency", "SecondaryTextTransparency")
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
		isDragging = false
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		setHeld(false, true)
		updateVisibility(true)
		Tween.CancelAll(resetBtn)
		resetBtn.ImageColor3 = (ActiveTheme.theme or theme).AccentColor
		resetBtn.ImageTransparency = 0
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
				WallpaperManager.ApplyThumb(backImage, theme, "Base")
				holder.BackgroundTransparency = 0
				visual.BackgroundTransparency = 0
				resetBtn.ImageTransparency = 0
				thumb.BackgroundTransparency = if isDragging then 0.7 else 0
				thumbStroke.Transparency = if isDragging then 0.6 else 1
				backImage.ImageTransparency = 0.5
				-- The fill is state-driven; a theme switch must not leave it mid-fade.
				renderProgress()
				updateVisibility()
			end,
			Destroy = function()
				disconnectAll()
				ThemeManager.UnbindInstance(label)
				ThemeManager.UnbindInstance(holder)
				ThemeManager.UnbindInstance(visual)
				ThemeManager.UnbindInstance(resetBtn)
				ThemeManager.UnbindInstance(percentLabel)
				readout:Destroy()
				ThemeManager.UnbindInstance(holderShadow)
				ThemeManager.UnbindInstance(thumb)
				ThemeManager.UnbindInstance(thumbStroke)
				if row.Parent then
					row:Destroy()
				end
			end,
		},
	})
	return self
end

return Slider
