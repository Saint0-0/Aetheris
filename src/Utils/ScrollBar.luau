--[[
	Aetheris/Utils/ScrollBar.luau

	One thin custom scrollbar for every Aetheris ScrollingFrame. The native bar
	is switched off and this draws a rounded thumb whose length is clamped, so
	it can never fill the track or run past the frame. Dragging the thumb and
	clicking the track both scroll; the bar fades in while in use.

	The bar is a sibling that mirrors the scroller's Position/Size/AnchorPoint,
	so it follows layouts, page fades and CanvasGroup wrappers without reading
	absolute coordinates every frame.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("./Tween")
local UUID = require("./UUID")
local ThemeManager = require("../Themes/ThemeManager")

local ScrollBar = {}

ScrollBar.THICKNESS = 1
ScrollBar.HIT_WIDTH = 8
ScrollBar.MIN_THUMB = 18
ScrollBar.MAX_THUMB_RATIO = 0.82
ScrollBar.IDLE_TRANSPARENCY = 1
-- TreeFade skips this subtree: the bar owns its own fade, so a window fade
-- must not freeze or restore the thumb mid-scroll.
ScrollBar.FADE_IGNORE = "AetherisScrollBar"
ScrollBar.ACTIVE_TRANSPARENCY = 0.3
ScrollBar.DRAG_TRANSPARENCY = 0.1
ScrollBar.Z_INDEX = 20

local handles = setmetatable({}, { __mode = "k" })

local function fadeThumb(handle)
	local target = ScrollBar.IDLE_TRANSPARENCY
	if handle.dragging then
		target = ScrollBar.DRAG_TRANSPARENCY
	elseif handle.hovering or handle.active then
		target = ScrollBar.ACTIVE_TRANSPARENCY
	end
	Tween.Play(handle.Thumb, "Fast", { BackgroundTransparency = target })
end

function ScrollBar.Attach(scroller, theme, options)
	if not scroller then
		return nil
	end
	local existing = handles[scroller]
	if existing then
		return existing
	end
	options = options or {}

	local thickness = options.Thickness or ScrollBar.THICKNESS
	-- The bar is a 1 px line to look at, but a 1 px grab target is unusable.
	-- The transparent track is wider, so a press or drag near the edge scrubs.
	local hit = math.max(thickness, options.HitWidth or ScrollBar.HIT_WIDTH)
	local inset = options.Inset or 2
	local side = options.Side == "Left" and "Left" or "Right"
	local userInputService = game:GetService("UserInputService")

	local holder = Instance.new("Frame")
	holder.Name = UUID.Generate("ScrollBar")
	holder:SetAttribute(ScrollBar.FADE_IGNORE, true)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.ClipsDescendants = false
	holder.ZIndex = ScrollBar.Z_INDEX

	local track = Instance.new("Frame")
	track.Name = UUID.Static("Track")
	track.BackgroundTransparency = 1
	track.BorderSizePixel = 0
	track.Active = true
	track.ZIndex = holder.ZIndex
	track.Parent = holder

	local thumb = Instance.new("Frame")
	thumb.Name = UUID.Static("Thumb")
	thumb.BorderSizePixel = 0
	thumb.BackgroundColor3 = (theme and (theme.TertiaryColor or theme.AccentColor)) or Color3.fromRGB(150, 150, 150)
	thumb.BackgroundTransparency = ScrollBar.IDLE_TRANSPARENCY
	thumb.Active = true
	thumb.ZIndex = track.ZIndex + 1
	thumb.Parent = track

	local thumbCorner = Instance.new("UICorner")
	thumbCorner.CornerRadius = UDim.new(1, 0)
	thumbCorner.Parent = thumb

	ThemeManager.BindColor(thumb, "BackgroundColor3", "TertiaryColor")

	local handle = {
		Scroller = scroller,
		Holder = holder,
		Track = track,
		Thumb = thumb,
		dragging = false,
		hovering = false,
		active = false,
		suppressed = false,
		horizontal = nil,
		usable = 0,
		thumbLength = ScrollBar.MIN_THUMB,
		linger = nil,
	}

	-- The native bar is what grew too long; the custom thumb replaces it.
	scroller.ScrollBarThickness = 0
	scroller.ScrollBarImageTransparency = 1

	local function mirror()
		local parent = scroller.Parent
		if holder.Parent ~= parent then
			holder.Parent = parent
		end
		if not parent then
			return
		end
		holder.AnchorPoint = scroller.AnchorPoint
		holder.Position = scroller.Position
		holder.Size = scroller.Size
		holder.ZIndex = math.max(scroller.ZIndex + 1, ScrollBar.Z_INDEX)
		track.ZIndex = holder.ZIndex
		thumb.ZIndex = holder.ZIndex + 1
	end

	local function update()
		mirror()
		if not holder.Parent then
			return
		end
		local view = scroller.AbsoluteSize
		local canvas = scroller.AbsoluteCanvasSize
		local horizontal = canvas.X > view.X + 1 and canvas.X - view.X > canvas.Y - view.Y
		if canvas.Y > view.Y + 1 then
			horizontal = false
		end
		local span = horizontal and view.X or view.Y
		local content = horizontal and canvas.X or canvas.Y
		local offset = horizontal and scroller.CanvasPosition.X or scroller.CanvasPosition.Y
		local scrollable = span > 0 and content > span + 1

		holder.Visible = (not handle.suppressed) and scrollable and scroller.Visible
		if not scrollable then
			handle.usable = 0
			return
		end

		if horizontal ~= handle.horizontal then
			handle.horizontal = horizontal
			if horizontal then
				track.AnchorPoint = Vector2.new(0, 1)
				track.Position = UDim2.new(0, inset, 1, -inset)
				track.Size = UDim2.new(1, -inset * 2, 0, hit)
			elseif side == "Left" then
				track.AnchorPoint = Vector2.new(0, 0)
				track.Position = UDim2.fromOffset(inset, inset)
				track.Size = UDim2.new(0, hit, 1, -inset * 2)
			else
				track.AnchorPoint = Vector2.new(1, 0)
				track.Position = UDim2.new(1, -inset, 0, inset)
				track.Size = UDim2.new(0, hit, 1, -inset * 2)
			end
		end

		local usable = (horizontal and view.X or view.Y) - inset * 2
		if usable <= 0 then
			holder.Visible = false
			handle.usable = 0
			return
		end
		local maxLength = math.max(ScrollBar.MIN_THUMB, math.floor(usable * ScrollBar.MAX_THUMB_RATIO))
		local thumbLength = math.clamp(math.floor(usable * (span / content)), ScrollBar.MIN_THUMB, maxLength)
		local travel = math.max(usable - thumbLength, 1)
		local maxScroll = math.max(content - span, 1)
		local progress = math.clamp(offset / maxScroll, 0, 1)

		handle.usable = usable
		handle.thumbLength = thumbLength
		if horizontal then
			thumb.AnchorPoint = Vector2.new(0, 1)
			thumb.Size = UDim2.fromOffset(thumbLength, thickness)
			thumb.Position = UDim2.new(0, math.floor(travel * progress), 1, 0)
		else
			thumb.AnchorPoint = Vector2.new(side == "Left" and 0 or 1, 0)
			thumb.Size = UDim2.fromOffset(thickness, thumbLength)
			thumb.Position = UDim2.new(side == "Left" and 0 or 1, 0, 0, math.floor(travel * progress))
		end
	end

	local function markActive()
		handle.active = true
		fadeThumb(handle)
		if handle.linger then
			task.cancel(handle.linger)
		end
		handle.linger = task.delay(1.1, function()
			handle.linger = nil
			handle.active = false
			fadeThumb(handle)
		end)
	end

	track.MouseEnter:Connect(function()
		handle.hovering = true
		fadeThumb(handle)
	end)
	track.MouseLeave:Connect(function()
		handle.hovering = false
		fadeThumb(handle)
	end)

	thumb.InputBegan:Connect(function(input)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		handle.dragging = true
		handle.active = true
		handle.hovering = true
		fadeThumb(handle)
		local startInput = input.Position
		local view = scroller.AbsoluteSize
		local canvas = scroller.AbsoluteCanvasSize
		local horizontal = handle.horizontal
		local span = horizontal and view.X or view.Y
		local content = horizontal and canvas.X or canvas.Y
		local startOffset = horizontal and scroller.CanvasPosition.X or scroller.CanvasPosition.Y
		local maxScroll = math.max(content - span, 1)
		local travel = math.max(handle.usable - handle.thumbLength, 1)

		local moved
		moved = userInputService.InputChanged:Connect(function(move)
			if
				move.UserInputType ~= Enum.UserInputType.MouseMovement
				and move.UserInputType ~= Enum.UserInputType.Touch
			then
				return
			end
			local delta = horizontal and (move.Position.X - startInput.X) or (move.Position.Y - startInput.Y)
			local value = math.clamp(startOffset + delta * (maxScroll / travel), 0, maxScroll)
			if horizontal then
				scroller.CanvasPosition = Vector2.new(value, scroller.CanvasPosition.Y)
			else
				scroller.CanvasPosition = Vector2.new(scroller.CanvasPosition.X, value)
			end
		end)

		local ended
		ended = userInputService.InputEnded:Connect(function(endInput)
			if
				endInput.UserInputType ~= Enum.UserInputType.MouseButton1
				and endInput.UserInputType ~= Enum.UserInputType.Touch
			then
				return
			end
			handle.dragging = false
			handle.hovering = false
			fadeThumb(handle)
			if moved then
				moved:Disconnect()
				moved = nil
			end
			if ended then
				ended:Disconnect()
				ended = nil
			end
		end)
	end)

	track.InputBegan:Connect(function(input)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		-- The thumb drags itself; a press anywhere else on the strip scrubs to
		-- the pointer and keeps following it, so the 1 px bar stays easy to use.
		if handle.dragging then
			return
		end

		local horizontal = handle.horizontal
		local view = scroller.AbsoluteSize
		local canvas = scroller.AbsoluteCanvasSize
		local span = horizontal and view.X or view.Y
		local content = horizontal and canvas.X or canvas.Y
		local maxScroll = math.max(content - span, 1)

		local function seek(position)
			local origin = horizontal and track.AbsolutePosition.X or track.AbsolutePosition.Y
			local pointer = horizontal and position.X or position.Y
			local travel = math.max(handle.usable - handle.thumbLength, 1)
			local relative = pointer - origin - handle.thumbLength / 2
			local value = math.clamp(relative / travel, 0, 1) * maxScroll
			if horizontal then
				scroller.CanvasPosition = Vector2.new(value, scroller.CanvasPosition.Y)
			else
				scroller.CanvasPosition = Vector2.new(scroller.CanvasPosition.X, value)
			end
		end

		handle.dragging = true
		fadeThumb(handle)
		seek(input.Position)

		local moved
		moved = userInputService.InputChanged:Connect(function(move)
			if
				move.UserInputType ~= Enum.UserInputType.MouseMovement
				and move.UserInputType ~= Enum.UserInputType.Touch
			then
				return
			end
			seek(move.Position)
		end)

		local ended
		ended = userInputService.InputEnded:Connect(function(endInput)
			if
				endInput.UserInputType ~= Enum.UserInputType.MouseButton1
				and endInput.UserInputType ~= Enum.UserInputType.Touch
			then
				return
			end
			handle.dragging = false
			fadeThumb(handle)
			if moved then
				moved:Disconnect()
				moved = nil
			end
			if ended then
				ended:Disconnect()
				ended = nil
			end
		end)

		markActive()
	end)

	scroller:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		update()
		markActive()
	end)
	scroller:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(update)
	scroller:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	scroller:GetPropertyChangedSignal("Position"):Connect(mirror)
	scroller:GetPropertyChangedSignal("Size"):Connect(mirror)
	scroller:GetPropertyChangedSignal("AnchorPoint"):Connect(mirror)
	scroller:GetPropertyChangedSignal("Visible"):Connect(update)
	scroller.AncestryChanged:Connect(mirror)
	scroller.Destroying:Connect(function()
		handles[scroller] = nil
		if holder.Parent then
			holder:Destroy()
		end
	end)

	handles[scroller] = handle
	handle.Update = update
	mirror()
	task.defer(update)
	return handle
end

function ScrollBar.SetEnabled(handle, enabled)
	if not handle then
		return
	end
	handle.suppressed = enabled ~= true
	if handle.Update then
		handle.Update()
	end
end

function ScrollBar.Destroy(handle)
	if not handle then
		return
	end
	if handles[handle.Scroller] == handle then
		handles[handle.Scroller] = nil
	end
	if handle.linger then
		task.cancel(handle.linger)
		handle.linger = nil
	end
	if handle.Holder then
		handle.Holder:Destroy()
	end
end

return ScrollBar
