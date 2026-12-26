--[[
	Aetheris/Components/Slider.luau

	Draggable value slider ported from Rayfield Gen 2: title over an odometer
	on the left, a short pill track on the right, stacked under 300 px. The
	only Aetheris addition is the spinning wallpaper sheen inside the fill.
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
local Constants = require("../Constants")
local ValueReadout = require("./ValueReadout")
local ComponentAPI = require("../Utils/ComponentAPI")
local UUID = require("../Utils/UUID")

local Slider = {}
Slider.__index = Slider

local TWEEN_INFO = TweenInfo.new(0.45, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local HELD_INFO = TweenInfo.new(0.3, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local FOLLOW_INFO = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local NARROW_WIDTH = 300
local HANDLE_REST = Vector2.new(35, 20)
local HANDLE_HELD = Vector2.new(41, 22)
local TRACK_HOVER_LIFT = 0.12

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

local function trackColor(theme)
	return (theme and theme.Undercolor) or Color3.fromRGB(30, 30, 30)
end

local function trackHoverColor(theme)
	return trackColor(theme):Lerp(Color3.new(1, 1, 1), TRACK_HOVER_LIFT)
end

local function makeGlow(parent, color, blur, transparency)
	local glow = Instance.new("UIShadow")
	glow.Name = UUID.Generate("SliderGlow")
	glow.Color = color
	glow.Transparency = transparency
	glow.BlurRadius = UDim.new(0, blur)
	glow.Offset = UDim2.fromOffset(0, 0)
	glow.Parent = parent
	return glow
end

function Slider.new(parent, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, Slider)
	self._theme = theme

	local name = Settings.Name or "Slider"
	local min = if Settings.Min ~= nil then Settings.Min else 0
	local max = if Settings.Max ~= nil then Settings.Max else 100
	local increment = Settings.Increment or 1
	local default = if Settings.Default ~= nil then Settings.Default else 50
	local precision = Settings.Precision or decimalsOf(increment)
	local spinning = (Settings.SpinningEnabled == nil) and true or Settings.SpinningEnabled

	if min > max then
		min, max = max, min
	end
	if increment <= 0 then
		increment = 1
	end

	local row = Instance.new("Frame")
	row.Name = UUID.Generate("Slider")
	row.BorderSizePixel = 0
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(0.5, 0.5)
	row.Position = UDim2.fromScale(0.5, 0.5)
	row.Size = UDim2.new(1, -20, 0, 65)
	row.Parent = parent

	-- Left: title stacked over the value readout (side by side while narrow).
	local container = Instance.new("Frame")
	container.Name = UUID.Static("SliderLabel")
	container.BorderSizePixel = 0
	container.BackgroundTransparency = 1
	container.AnchorPoint = Vector2.new(0, 0.5)
	container.Position = UDim2.new(0, 20, 0.5, 0)
	container.Size = UDim2.fromOffset(170, 33)
	container.ZIndex = 5
	container.Parent = row

	local containerLayout = Instance.new("UIListLayout")
	containerLayout.Padding = UDim.new(0, 2)
	containerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	containerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	containerLayout.Parent = container

	local titleContainer = Instance.new("Frame")
	titleContainer.Name = UUID.Static("SliderTitleContainer")
	titleContainer.Size = UDim2.new(1, 0, 0, 16)
	titleContainer.BackgroundTransparency = 1
	titleContainer.BorderSizePixel = 0
	titleContainer.ZIndex = 5
	titleContainer.Parent = container

	local titleLayout = Instance.new("UIListLayout")
	titleLayout.Padding = UDim.new(0, 5)
	titleLayout.FillDirection = Enum.FillDirection.Horizontal
	titleLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	titleLayout.SortOrder = Enum.SortOrder.LayoutOrder
	titleLayout.Parent = titleContainer

	-- Narrow layout lets the title row flex so the value sits against the right edge.
	local titleFlex = Instance.new("UIFlexItem")
	titleFlex.FlexMode = Enum.UIFlexMode.None
	titleFlex.Parent = titleContainer

	local title = Instance.new("TextLabel")
	title.Name = UUID.Static("ElementName")
	title.Text = name
	title.Size = UDim2.new(1, 0, 0, 16)
	title.BorderSizePixel = 0
	title.BackgroundTransparency = 1
	title.TextSize = 16
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.RichText = true
	title.LayoutOrder = 1
	title.ZIndex = 5
	title.FontFace = Constants.Font(Enum.FontWeight.Medium)
	title.TextColor3 = (theme and theme.PrimaryTextColor) or Color3.fromRGB(255, 255, 255)
	title.TextTransparency = (theme and theme.PrimaryTextTransparency) or 0.45
	title:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), title.TextTransparency)
	title.Parent = titleContainer

	local titleShrink = Instance.new("UIFlexItem")
	titleShrink.FlexMode = Enum.UIFlexMode.Shrink
	titleShrink.Parent = title

	local readout = ValueReadout.new(container, {
		Theme = theme,
		Size = UDim2.new(1, 0, 0, 16),
		TextSize = 15,
		OdometerHeight = 16,
		Alignment = Enum.HorizontalAlignment.Left,
		Bare = true,
		ClearTextOnFocus = false,
		LayoutOrder = 1,
	})
	readout.Instance.ZIndex = 6
	local reel = readout.Instance:FindFirstChild(UUID.Static("Reel"))
	if reel then
		reel.ZIndex = 7
	end

	-- Right: the track. It starts transparent until the value is drawn in.
	local track = Instance.new("Frame")
	track.Name = UUID.Static("SliderTrack")
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, -15, 0.5, 0)
	track.Size = UDim2.fromOffset(222, 14)
	track.BorderSizePixel = 0
	track.BackgroundColor3 = trackColor(theme)
	track.BackgroundTransparency = 0
	track.Parent = row

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0, 13)
	trackCorner.Parent = track

	local progress = Instance.new("Frame")
	progress.Name = UUID.Static("SliderProgress")
	progress.AnchorPoint = Vector2.new(0, 0.5)
	progress.Position = UDim2.fromScale(0, 0.5)
	progress.Size = UDim2.fromScale(0, 1)
	progress.BackgroundColor3 = (theme and theme.PrimaryColor) or Color3.fromRGB(13, 44, 177)
	progress.BorderSizePixel = 0
	progress.BackgroundTransparency = 0
	progress.ZIndex = 2
	progress.Parent = track

	local progressCorner = Instance.new("UICorner")
	progressCorner.CornerRadius = UDim.new(0, 13)
	progressCorner.Parent = progress

	local gradient = Instance.new("UIGradient")
	gradient.Offset = Vector2.new(0, 0.5)
	gradient.Rotation = 2
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(1, 0),
	})
	gradient.Parent = progress

	-- Aetheris keeps its spinning wallpaper sheen inside the fill.
	local backImage = Instance.new("ImageLabel")
	backImage.Name = UUID.Static("BackImage")
	backImage.BorderSizePixel = 0
	backImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	backImage.BackgroundTransparency = 1
	backImage.AnchorPoint = Vector2.new(0.5, 0.5)
	backImage.Position = UDim2.fromScale(0.5, 0.5)
	backImage.Size = UDim2.fromScale(1, 1)
	backImage.ImageTransparency = 0.5
	backImage.ZIndex = 1
	WallpaperManager.ApplyThumb(backImage, theme, "Base")
	backImage:SetAttribute(UUID.Static("IsThemeSheen"), true)
	backImage.Visible = not (theme and theme.WallpaperEnabled == false)
	backImage.Parent = progress

	local backCorner = Instance.new("UICorner")
	backCorner.CornerRadius = UDim.new(1, 0)
	backCorner.Parent = backImage

	local sheenGradient = Instance.new("UIGradient")
	sheenGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.000, 1),
		NumberSequenceKeypoint.new(0.324, 0.80625),
		NumberSequenceKeypoint.new(0.600, 0.6875),
		NumberSequenceKeypoint.new(0.726, 0.55),
		NumberSequenceKeypoint.new(0.844, 0.36875),
		NumberSequenceKeypoint.new(1.000, 0),
	})
	sheenGradient.Parent = backImage

	local progressGlow = makeGlow(
		progress,
		(theme and (theme.AccentColor or theme.PrimaryColor)) or Color3.fromRGB(14, 45, 178),
		20,
		0.55
	)

	local handle = Instance.new("Frame")
	handle.Name = UUID.Static("SliderHandle")
	handle.AnchorPoint = Vector2.new(0.5, 0.5)
	handle.Position = handleOffset()
	handle.Size = UDim2.fromOffset(HANDLE_REST.X, HANDLE_REST.Y)
	handle.BorderSizePixel = 0
	handle.ZIndex = 50
	handle.BackgroundColor3 = (theme and theme.PrimaryTextColor) or Color3.fromRGB(255, 255, 255)
	handle.BackgroundTransparency = 0
	handle.Parent = progress

	local handleCorner = Instance.new("UICorner")
	handleCorner.CornerRadius = UDim.new(1, 0)
	handleCorner.Parent = handle

	makeGlow(handle, Color3.fromRGB(255, 255, 255), 10, 0.8)

	local handleStroke = Instance.new("UIStroke")
	handleStroke.Color = (theme and theme.StrokeColor) or Color3.fromRGB(255, 255, 255)
	handleStroke.Transparency = 1
	handleStroke.Thickness = 1
	handleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	handleStroke.Parent = handle

	local interact = Instance.new("TextButton")
	interact.Name = UUID.Static("SliderInteract")
	interact.BackgroundTransparency = 1
	interact.AutoButtonColor = false
	interact.Size = UDim2.fromScale(1, 1)
	interact.Text = ""
	interact.TextTransparency = 1
	interact.ZIndex = 10
	interact.Parent = track

	local currentValue = snapTo({ min, max }, increment, default)
	local isDragging = false
	local isHovered = false
	local draggingTouch = nil
	local dragConnection = nil
	local destroyed = false

	local function formatValue(val)
		return string.format("%." .. precision .. "f", val)
	end

	local function renderProgress(info)
		local span = max - min
		local ratio = (span ~= 0) and math.clamp((currentValue - min) / span, 0, 1) or 0
		local size = fillSize(ratio)
		if info then
			Tween.Play(progress, info, { Size = size })
		else
			Tween.CancelProperty(progress, "Size")
			progress.Size = size
		end
	end

	local function setHeld(held, instant)
		local target = held and HANDLE_HELD or HANDLE_REST
		local transparency = held and 0.7 or 0
		local strokeTransparency = held and 0.6 or 1
		if instant then
			Tween.CancelProperty(handle, "Size")
			Tween.CancelProperty(handle, "BackgroundTransparency")
			Tween.CancelProperty(handleStroke, "Transparency")
			handle.Size = UDim2.fromOffset(target.X, target.Y)
			handle.BackgroundTransparency = transparency
			handleStroke.Transparency = strokeTransparency
			renderProgress(nil)
			return
		end
		Tween.Play(handle, HELD_INFO, {
			Size = UDim2.fromOffset(target.X, target.Y),
			BackgroundTransparency = transparency,
		})
		Tween.Play(handleStroke, HELD_INFO, { Transparency = strokeTransparency })
		renderProgress(HELD_INFO)
	end

	local function updateFromMouse()
		if destroyed or self:IsLocked() then
			return
		end
		local travel = math.max(track.AbsoluteSize.X, 0)
		if travel <= 0 then
			return
		end
		local pointerX = if draggingTouch then draggingTouch.Position.X else UserInputService:GetMouseLocation().X
		local ratio = ratioFromPointer(pointerX, track.AbsolutePosition.X, travel)
		local value = snapTo({ min, max }, increment, min + ratio * (max - min))
		if value ~= currentValue then
			currentValue = value
			renderProgress(FOLLOW_INFO)
			-- Glued to the handle while dragging, so the readout snaps instead of rolling.
			readout:SetValue(formatValue(value))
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
		draggingTouch = nil
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		setHeld(false)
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

	local function updateSlider(value, snapSmooth)
		value = snapTo({ min, max }, increment, value)
		local up = value >= currentValue
		currentValue = value
		renderProgress(snapSmooth and TWEEN_INFO or nil)
		readout:SetValue(formatValue(value), snapSmooth and up or nil)
		if Settings.Callback then
			Settings.Callback(value)
		end
	end

	readout.OnCommit = function(value)
		if destroyed or self:IsLocked() then
			return
		end
		updateSlider(value, true)
	end

	interact.InputBegan:Connect(function(input)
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

	row.MouseEnter:Connect(function()
		if destroyed then
			return
		end
		isHovered = true
		Tween.Play(track, TWEEN_INFO, { BackgroundColor3 = trackHoverColor(theme) })
	end)
	row.MouseLeave:Connect(function()
		if destroyed then
			return
		end
		isHovered = false
		Tween.Play(track, TWEEN_INFO, { BackgroundColor3 = trackColor(theme) })
	end)

	local function startSpin()
		if not spinning then
			return
		end
		sheenGradient.Rotation = 0
		Tween.StartSpin(sheenGradient, { Rotation = 360 }, "SpinIdle")
	end
	local function stopSpin()
		Tween.StopSpin(sheenGradient)
	end
	startSpin()

	local function applyTheme(newTheme)
		theme = ThemeManager.GetTheme(newTheme) or theme
		self._theme = theme
		local textColor = (theme and theme.PrimaryTextColor) or Color3.fromRGB(255, 255, 255)
		local textTransparency = (theme and theme.PrimaryTextTransparency) or 0.45
		title.TextColor3 = textColor
		title.TextTransparency = textTransparency
		title:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
		Tween.CancelProperty(track, "BackgroundColor3")
		track.BackgroundColor3 = if isHovered then trackHoverColor(theme) else trackColor(theme)
		progress.BackgroundColor3 = (theme and theme.PrimaryColor) or progress.BackgroundColor3
		progressGlow.Color = (theme and (theme.AccentColor or theme.PrimaryColor)) or progressGlow.Color
		handle.BackgroundColor3 = textColor
		handleStroke.Color = (theme and theme.StrokeColor) or Color3.fromRGB(255, 255, 255)
		WallpaperManager.ApplyThumb(backImage, theme, "Base")
		backImage.Visible = not (theme and theme.WallpaperEnabled == false)
	end

	local function applyLayout()
		if destroyed then
			return
		end
		local width = row.AbsoluteSize.X
		local mode = if width > 0 and width < NARROW_WIDTH then "narrow" else "wide"
		if self._layoutMode == mode then
			return
		end
		self._layoutMode = mode

		if mode == "narrow" then
			row.Size = UDim2.new(1, -20, 0, 70)
			container.AnchorPoint = Vector2.new(0, 0)
			container.Position = UDim2.fromOffset(20, 14)
			container.Size = UDim2.new(1, -40, 0, 16)
			containerLayout.FillDirection = Enum.FillDirection.Horizontal
			titleFlex.FlexMode = Enum.UIFlexMode.Fill
			readout.Instance.AutomaticSize = Enum.AutomaticSize.X
			readout.Instance.Size = UDim2.fromOffset(0, 16)
			track.AnchorPoint = Vector2.new(0.5, 1)
			track.Position = UDim2.new(0.5, 0, 1, -14)
			track.Size = UDim2.new(1, -30, 0, 14)
		else
			row.Size = UDim2.new(1, -20, 0, 65)
			container.AnchorPoint = Vector2.new(0, 0.5)
			container.Position = UDim2.new(0, 20, 0.5, 0)
			container.Size = UDim2.fromOffset(170, 33)
			containerLayout.FillDirection = Enum.FillDirection.Vertical
			titleFlex.FlexMode = Enum.UIFlexMode.None
			readout.Instance.AutomaticSize = Enum.AutomaticSize.None
			readout.Instance.Size = UDim2.new(1, 0, 0, 16)
			track.AnchorPoint = Vector2.new(1, 0.5)
			track.Position = UDim2.new(1, -15, 0.5, 0)
			track.Size = UDim2.fromOffset(222, 14)
		end
	end

	row:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)

	local function cleanup()
		isDragging = false
		draggingTouch = nil
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		stopSpin()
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
		cleanup()
	end)

	local function resetInteraction()
		isHovered = false
		isDragging = false
		draggingTouch = nil
		if dragConnection then
			dragConnection:Disconnect()
			dragConnection = nil
		end
		if destroyed then
			return
		end
		Tween.CancelProperty(track, "BackgroundColor3")
		track.BackgroundColor3 = trackColor(theme)
		setHeld(false, true)
		if readout.ResetInteraction then
			readout:ResetInteraction()
		end
	end

	applyLayout()
	updateSlider(currentValue, false)
	applyTheme(theme)

	ThemeManager.Register(row, self)

	ComponentAPI.Apply(self, {
		Root = row,
		Label = title,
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
				cleanup()
				Tween.CancelAllUnder(row)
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
