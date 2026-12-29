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
local LayoutBatch = require("./LayoutBatch")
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

local function fadeThumb(handle, force)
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
	if not force and handle.fadeTarget == target then
		return
	end
	local thumb = handle.Thumb
	if not thumb or not thumb.Parent then
		return
	end
	handle.fadeTarget = target
	pcall(Tween.Play, thumb, "Fast", { BackgroundTransparency = target })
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
			connection:Disconnect()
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
		handle.fadeTarget = nil
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		table.clear(connections)
		handle.Update = nil
		handle.Dismiss = nil
		handle.Restore = nil
		handle.Cleanup = nil
		if destroyHolder then
			handle.holderDestroyed = true
			pcall(holder.Destroy, holder)
		end
	end

	local function readParent()
		return scroller.Parent
	end

	local function readScroller()
		return scroller.AbsoluteSize, scroller.AbsoluteCanvasSize, scroller.CanvasPosition
	end

	local function applyMirror(plan)
		if holder.Parent ~= plan.parent then
			holder.Parent = plan.parent
		end
		if not plan.parent then
			return
		end
		if holder.AnchorPoint ~= plan.anchor then
			holder.AnchorPoint = plan.anchor
		end
		if holder.Position ~= plan.position then
			holder.Position = plan.position
		end
		if holder.Size ~= plan.size then
			holder.Size = plan.size
		end
		if holder.ZIndex ~= plan.zIndex then
			holder.ZIndex = plan.zIndex
			track.ZIndex = plan.zIndex
			thumb.ZIndex = plan.zIndex + 1
		end
	end

	local function measureMirror()
		if handle.destroyed or handle.holderDestroyed then
			return nil
		end
		local parentOk, parent = pcall(readParent)
		if not parentOk then
			teardown(true)
			return nil
		end
		local plan = { parent = parent }
		if parent then
			local ok = pcall(function()
				plan.anchor = scroller.AnchorPoint
				plan.position = scroller.Position
				plan.size = scroller.Size
				plan.zIndex = math.max(scroller.ZIndex + 1, ScrollBar.Z_INDEX)
			end)
			if not ok then
				teardown(true)
				return nil
			end
		end
		return plan
	end

	local function mirror()
		local plan = measureMirror()
		if plan then
			applyMirror(plan)
		end
	end

	local function setHolderVisible(visible)
		visible = visible == true
		if handle.lastVisible ~= visible then
			handle.lastVisible = visible
			holder.Visible = visible
		end
	end

	local function measure()
		local mirrorPlan = measureMirror()
		if not mirrorPlan or not mirrorPlan.parent then
			return nil
		end
		local ok, view, canvas, offset = pcall(readScroller)
		if not ok then
			return nil
		end
		local horizontal = canvas.X > view.X + 1 and canvas.X - view.X > canvas.Y - view.Y
		if canvas.Y > view.Y + 1 then
			horizontal = false
		end
		local span = horizontal and view.X or view.Y
		local content = horizontal and canvas.X or canvas.Y
		offset = horizontal and offset.X or offset.Y
		local scrollable = span > 0 and content > span + 1
		local plan = {
			mirror = mirrorPlan,
			horizontal = horizontal,
			scrollable = scrollable,
			visible = (not handle.suppressed) and scrollable and scroller.Visible,
			usable = 0,
		}
		if not scrollable then
			return plan
		end
		local usable = span - inset * 2
		if usable <= 0 then
			plan.visible = false
			return plan
		end
		local maxLength = math.max(ScrollBar.MIN_THUMB, math.floor(usable * ScrollBar.MAX_THUMB_RATIO))
		local thumbLength = math.clamp(math.floor(usable * (span / content)), ScrollBar.MIN_THUMB, maxLength)
		local travel = math.max(usable - thumbLength, 1)
		local maxScroll = math.max(content - span, 1)
		local progress = math.clamp(offset / maxScroll, 0, 1)
		plan.usable = usable
		plan.thumbLength = thumbLength
		plan.thumbOffset = math.floor(travel * progress)
		return plan
	end

	local function apply(plan)
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		applyMirror(plan.mirror)
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		setHolderVisible(plan.visible)
		if not plan.scrollable then
			handle.usable = 0
			return
		end
		local horizontal = plan.horizontal
		if horizontal ~= handle.horizontal then
			handle.horizontal = horizontal
			handle.lastThumbLength = nil
			handle.lastThumbOffset = nil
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
		if plan.usable <= 0 then
			setHolderVisible(false)
			handle.usable = 0
			return
		end
		local thumbLength = plan.thumbLength
		local thumbOffset = plan.thumbOffset

		handle.usable = plan.usable
		handle.thumbLength = thumbLength
		if handle.lastHorizontal ~= horizontal then
			handle.lastHorizontal = horizontal
			local anchor = if horizontal then Vector2.new(0, 1) else Vector2.new(side == "Left" and 0 or 1, 0)
			thumb.AnchorPoint = anchor
		end
		if horizontal then
			if handle.lastThumbLength ~= thumbLength then
				handle.lastThumbLength = thumbLength
				thumb.Size = UDim2.fromOffset(thumbLength, thickness)
			end
			if handle.lastThumbOffset ~= thumbOffset then
				handle.lastThumbOffset = thumbOffset
				thumb.Position = UDim2.new(0, thumbOffset, 1, 0)
			end
		else
			if handle.lastThumbLength ~= thumbLength then
				handle.lastThumbLength = thumbLength
				thumb.Size = UDim2.fromOffset(thickness, thumbLength)
			end
			if handle.lastThumbOffset ~= thumbOffset then
				handle.lastThumbOffset = thumbOffset
				thumb.Position = UDim2.new(side == "Left" and 0 or 1, 0, 0, thumbOffset)
			end
		end
	end

	local function scheduleUpdate()
		-- Normal queue: thumb geometry can wait out a resize drag like the rest
		-- of the layout work instead of relaying out mid-tween.
		LayoutBatch.Enqueue(handle, measure, apply)
	end

	local function markActive()
		if handle.destroyed or handle.holderDestroyed or handle.dismissed then
			return
		end
		handle.lastActiveAt = os.clock()
		handle.active = true
		fadeThumb(handle)
		if handle.linger then
			return
		end
		local function settle()
			if handle.destroyed or handle.holderDestroyed then
				handle.linger = nil
				return
			end
			local elapsed = os.clock() - (handle.lastActiveAt or 0)
			if elapsed < 1.1 then
				handle.linger = task.delay(1.1 - elapsed, settle)
				return
			end
			handle.linger = nil
			handle.active = false
			fadeThumb(handle)
		end
		handle.linger = task.delay(1.1, settle)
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
		scheduleUpdate()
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
		-- Canvas scrolling is layout-driven; measure with the rest of the frame's batch.
		scheduleUpdate()
		markActive()
	end))
	trackConn(scroller:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		scheduleUpdate()
	end))
	trackConn(scroller:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		scheduleUpdate()
	end))
	trackConn(scroller:GetPropertyChangedSignal("Position"):Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		scheduleUpdate()
	end))
	trackConn(scroller:GetPropertyChangedSignal("Size"):Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		scheduleUpdate()
	end))
	trackConn(scroller:GetPropertyChangedSignal("AnchorPoint"):Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		scheduleUpdate()
	end))
	trackConn(scroller:GetPropertyChangedSignal("Visible"):Connect(function()
		if handle.destroyed or handle.holderDestroyed then
			return
		end
		scheduleUpdate()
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
	handle.Update = scheduleUpdate
	handle.Dismiss = dismiss
	handle.Restore = restore
	handle.Cleanup = function()
		teardown(true)
	end
	mirror()
	if not handle.destroyed then
		scheduleUpdate()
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
