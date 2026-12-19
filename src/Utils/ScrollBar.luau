--[[
	Aetheris/Utils/ScrollBar.luau

	One thin custom scrollbar for every Aetheris ScrollingFrame, with the native
	bar switched off. The bar is a sibling that mirrors its scroller's
	Position/Size/AnchorPoint, so it follows layouts and page fades without
	reading absolute coordinates.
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
-- Fade skips this subtree because the bar owns its own fade.
ScrollBar.FADE_IGNORE = "AetherisScrollBar"
ScrollBar.ACTIVE_TRANSPARENCY = 0.3
ScrollBar.DRAG_TRANSPARENCY = 0.1
ScrollBar.Z_INDEX = 20

local handles = setmetatable({}, { __mode = "k" })

local function fadeThumb(handle)
	if not handle or handle.destroyed or handle.holderDestroyed then
		return
	end
	local target = ScrollBar.IDLE_TRANSPARENCY
	if not handle.dismissed then
		if handle.dragging then
			target = ScrollBar.DRAG_TRANSPARENCY
		elseif handle.hovering or handle.active then
			target = ScrollBar.ACTIVE_TRANSPARENCY
		end
	end
	local thumb = handle.Thumb
	if not thumb or not thumb.Parent then
		return
	end
	pcall(function()
		Tween.Play(thumb, "Fast", { BackgroundTransparency = target })
	end)
end

function ScrollBar.Attach(scroller, theme, options)
	if not scroller then
		return nil
	end
	local existing = handles[scroller]
	if existing and not existing.destroyed then
		return existing
	end
	handles[scroller] = nil
	options = options or {}

	local thickness = options.Thickness or ScrollBar.THICKNESS
	-- A 1 px grab target is unusable, so the transparent track is wider than the line.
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

	local connections = {}
	local dragConnections = {}

	local function trackConn(connection)
		if connection then
			connections[#connections + 1] = connection
		end
		return connection
	end

	local handle = {
		Scroller = scroller,
		Holder = holder,
		Track = track,
		Thumb = thumb,
		dragging = false,
		hovering = false,
		active = false,
		suppressed = false,
		dismissed = false,
		destroyed = false,
		holderDestroyed = false,
		horizontal = nil,
		usable = 0,
		thumbLength = ScrollBar.MIN_THUMB,
		linger = nil,
	}

	local function clearDrag()
		handle.dragging = false
		for _, connection in ipairs(dragConnections) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		table.clear(dragConnections)
	end

	local function cancelLinger()
		if handle.linger then
			local linger = handle.linger
			handle.linger = nil
			pcall(task.cancel, linger)
		end
	end

	local function teardown(destroyHolder)
		if handle.destroyed then
			return
		end
		handle.destroyed = true
		if handles[scroller] == handle then
			handles[scroller] = nil
		end
		cancelLinger()
		clearDrag()
		handle.active = false
		handle.hovering = false
		handle.dismissed = false
		for _, connection in ipairs(connections) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		table.clear(connections)
		handle.Update = nil
		handle.Dismiss = nil
		handle.Restore = nil
		handle.Cleanup = nil
		if destroyHolder then
			handle.holderDestroyed = true
			pcall(function()
				holder:Destroy()
			end)
		end
	end

	local function mirror()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		local parentOk, parent = pcall(function()
			return scroller.Parent
		end)
		if not parentOk then
			teardown(true)
			return
		end
		if holder.Parent ~= parent then
			local assigned = pcall(function()
				holder.Parent = parent
			end)
			if not assigned then
				teardown(true)
				return
			end
		end
		if not parent then
			return
		end
		local ok = pcall(function()
			holder.AnchorPoint = scroller.AnchorPoint
			holder.Position = scroller.Position
			holder.Size = scroller.Size
			holder.ZIndex = math.max(scroller.ZIndex + 1, ScrollBar.Z_INDEX)
			track.ZIndex = holder.ZIndex
			thumb.ZIndex = holder.ZIndex + 1
		end)
		if not ok then
			teardown(true)
		end
	end

	local function update()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		mirror()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		if not holder.Parent then
			return
		end
		local ok, view, canvas, offset = pcall(function()
			return scroller.AbsoluteSize, scroller.AbsoluteCanvasSize, scroller.CanvasPosition
		end)
		if not ok then
			return
		end
		local horizontal = canvas.X > view.X + 1 and canvas.X - view.X > canvas.Y - view.Y
		if canvas.Y > view.Y + 1 then
			horizontal = false
		end
		local span = horizontal and view.X or view.Y
		local content = horizontal and canvas.X or canvas.Y
		offset = horizontal and offset.X or offset.Y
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
		if handle.destroyed or handle.holderDestroyed or handle.dismissed then
			return
		end
		handle.active = true
		fadeThumb(handle)
		cancelLinger()
		handle.linger = task.delay(1.1, function()
			handle.linger = nil
			if handle.destroyed or handle.holderDestroyed then
				return
			end
			handle.active = false
			fadeThumb(handle)
		end)
	end

	local function dismiss()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		handle.dismissed = true
		cancelLinger()
		clearDrag()
		handle.hovering = false
		handle.active = false
		fadeThumb(handle)
	end

	local function restore()
		if handle.destroyed or handle.holderDestroyed or not handle.dismissed then
			return
		end
		handle.dismissed = false
		handle.dragging = false
		handle.hovering = false
		handle.active = false
		update()
		fadeThumb(handle)
	end

	scroller.ScrollBarThickness = 0
	scroller.ScrollBarImageTransparency = 1

	trackConn(track.MouseEnter:Connect(function()
		if handle.destroyed or handle.holderDestroyed or handle.dismissed then
			return
		end
		handle.hovering = true
		fadeThumb(handle)
	end))
	trackConn(track.MouseLeave:Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		handle.hovering = false
		fadeThumb(handle)
	end))

	trackConn(thumb.InputBegan:Connect(function(input)
		if handle.destroyed or handle.holderDestroyed or handle.dismissed then
			return
		end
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

		clearDrag()
		handle.dragging = true
		dragConnections[#dragConnections + 1] = userInputService.InputChanged:Connect(function(move)
			if handle.destroyed or handle.holderDestroyed or handle.dismissed then
				return
			end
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
		dragConnections[#dragConnections + 1] = userInputService.InputEnded:Connect(function(endInput)
			if
				endInput.UserInputType ~= Enum.UserInputType.MouseButton1
				and endInput.UserInputType ~= Enum.UserInputType.Touch
			then
				return
			end
			clearDrag()
			handle.hovering = false
			fadeThumb(handle)
		end)
	end))

	trackConn(track.InputBegan:Connect(function(input)
		if handle.destroyed or handle.holderDestroyed or handle.dismissed then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		-- The thumb drags itself; a press elsewhere on the strip scrubs to the pointer.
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

		clearDrag()
		handle.dragging = true
		fadeThumb(handle)
		seek(input.Position)

		dragConnections[#dragConnections + 1] = userInputService.InputChanged:Connect(function(move)
			if handle.destroyed or handle.holderDestroyed or handle.dismissed then
				return
			end
			if
				move.UserInputType ~= Enum.UserInputType.MouseMovement
				and move.UserInputType ~= Enum.UserInputType.Touch
			then
				return
			end
			seek(move.Position)
		end)

		dragConnections[#dragConnections + 1] = userInputService.InputEnded:Connect(function(endInput)
			if
				endInput.UserInputType ~= Enum.UserInputType.MouseButton1
				and endInput.UserInputType ~= Enum.UserInputType.Touch
			then
				return
			end
			clearDrag()
			fadeThumb(handle)
		end)

		markActive()
	end))

	trackConn(scroller:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		update()
		markActive()
	end))
	trackConn(scroller:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		update()
	end))
	trackConn(scroller:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		update()
	end))
	trackConn(scroller:GetPropertyChangedSignal("Position"):Connect(mirror))
	trackConn(scroller:GetPropertyChangedSignal("Size"):Connect(mirror))
	trackConn(scroller:GetPropertyChangedSignal("AnchorPoint"):Connect(mirror))
	trackConn(scroller:GetPropertyChangedSignal("Visible"):Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		update()
	end))
	trackConn(scroller.AncestryChanged:Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		mirror()
	end))
	trackConn(scroller.Destroying:Connect(function()
		teardown(true)
	end))
	trackConn(holder.Destroying:Connect(function()
		handle.holderDestroyed = true
		teardown(false)
	end))

	handles[scroller] = handle
	handle.Update = update
	handle.Dismiss = dismiss
	handle.Restore = restore
	handle.Cleanup = function()
		teardown(true)
	end
	mirror()
	if not handle.destroyed then
		task.defer(function()
			if not handle.destroyed then
				update()
			end
		end)
	end
	return handle
end

function ScrollBar.SetEnabled(handle, enabled)
	if not handle or handle.destroyed or handle.holderDestroyed or type(handle.Update) ~= "function" then
		return
	end
	handle.suppressed = enabled ~= true
	handle.Update()
end

function ScrollBar.DismissAll()
	local snapshot = {}
	for _, handle in pairs(handles) do
		snapshot[#snapshot + 1] = handle
	end
	for _, handle in ipairs(snapshot) do
		if type(handle.Dismiss) == "function" then
			pcall(handle.Dismiss)
		end
	end
end

function ScrollBar.RestoreAll()
	local snapshot = {}
	for _, handle in pairs(handles) do
		snapshot[#snapshot + 1] = handle
	end
	for _, handle in ipairs(snapshot) do
		if type(handle.Restore) == "function" then
			pcall(handle.Restore)
		end
	end
end

function ScrollBar.Destroy(handle)
	if type(handle) ~= "table" or handle.destroyed then
		return
	end
	if type(handle.Cleanup) == "function" then
		handle.Cleanup()
		return
	end
	handle.destroyed = true
	if handle.Scroller and handles[handle.Scroller] == handle then
		handles[handle.Scroller] = nil
	end
	if handle.linger then
		local linger = handle.linger
		handle.linger = nil
		pcall(task.cancel, linger)
	end
	if handle.Holder then
		pcall(function()
			handle.Holder:Destroy()
		end)
	end
end

return ScrollBar
