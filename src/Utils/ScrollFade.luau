--[[
	Aetheris/Utils/ScrollFade.luau

	Scroll edge fades for scrolling frames. `Attach` wraps a small scroller in a
	CanvasGroup; `AttachOverlay` paints a gradient band instead, for page-sized
	scrollers where a group would soften the content.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UUID = require("./UUID")
local SettingsStore = require("../Core/Settings/SettingsStore")
local ThemeManager = require("../Themes/ThemeManager")

local ScrollFade = {}

local EDGE_FADE_PX = 14

local attached = {}
local edgeFadeEnabled = nil

local function isEnabled()
	if edgeFadeEnabled == nil then
		edgeFadeEnabled = SettingsStore.Get("EdgeFadeEnabled") == true
	end
	return edgeFadeEnabled
end

local function removeEntry(entry)
	for i = #attached, 1, -1 do
		if attached[i] == entry then
			table.remove(attached, i)
			return
		end
	end
end

local function trackEntry(entry, scroll, owner)
	attached[#attached + 1] = entry
	scroll.Destroying:Connect(function()
		removeEntry(entry)
	end)
	if owner and owner ~= scroll then
		owner.Destroying:Connect(function()
			removeEntry(entry)
		end)
	end
end

function ScrollFade.SetEnabled(state)
	edgeFadeEnabled = state == true
	local live = {}
	for _, entry in ipairs(attached) do
		if entry.gradient.Parent then
			entry.sync()
			live[#live + 1] = entry
		end
	end
	attached = live
end

function ScrollFade.Attach(scroll)
	local parent = scroll.Parent
	if not parent then
		error("[ScrollFade] Attach needs a parented scroll frame", 2)
	end

	local fade = Instance.new("CanvasGroup")
	fade.Name = UUID.Static("ScrollFade")
	fade.BorderSizePixel = 0
	fade.BackgroundTransparency = 1
	fade.AnchorPoint = scroll.AnchorPoint
	fade.Position = scroll.Position
	fade.Size = scroll.Size
	fade.LayoutOrder = scroll.LayoutOrder
	fade.ZIndex = scroll.ZIndex
	fade.Parent = parent

	scroll.AnchorPoint = Vector2.new(0, 0)
	scroll.Position = UDim2.fromScale(0, 0)
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.Parent = fade

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Parent = fade

	local function sync()
		if not isEnabled() then
			gradient.Transparency = NumberSequence.new(0)
			return
		end
		local view = scroll.AbsoluteWindowSize.Y
		local content = scroll.AbsoluteCanvasSize.Y
		if view <= 0 or content <= 0 then
			return
		end
		local top = scroll.CanvasPosition.Y
		local bottom = math.max(content - view - top, 0)
		-- Bands are a pixel height, not a fraction of the whole group. The old
		-- form could spread the fade across 45% of the list, which read as a
		-- haze over the content instead of a short edge.
		local bandTop = math.clamp(math.clamp(top, 0, EDGE_FADE_PX) / view, 0, 0.45)
		local bandBottom = math.clamp(math.clamp(bottom, 0, EDGE_FADE_PX) / view, 0, 0.45)
		local keys = {}
		if top > 0.5 then
			keys[#keys + 1] = NumberSequenceKeypoint.new(0, 1)
			keys[#keys + 1] = NumberSequenceKeypoint.new(math.max(bandTop, 0.001), 0)
		else
			keys[#keys + 1] = NumberSequenceKeypoint.new(0, 0)
		end
		if bottom > 0.5 then
			keys[#keys + 1] = NumberSequenceKeypoint.new(math.max(1 - bandBottom, 0.55), 0)
			keys[#keys + 1] = NumberSequenceKeypoint.new(1, 1)
		else
			keys[#keys + 1] = NumberSequenceKeypoint.new(1, 0)
		end
		gradient.Transparency = NumberSequence.new(keys)
	end
	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(sync)
	scroll:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(sync)
	scroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(sync)
	task.defer(sync)

	trackEntry({ gradient = gradient, sync = sync }, scroll, fade)

	return fade
end

function ScrollFade.AttachOverlay(scroll, themeKey)
	local parent = scroll.Parent
	if not parent then
		error("[ScrollFade] AttachOverlay needs a parented scroll frame", 2)
	end

	local overlay = Instance.new("Frame")
	overlay.Name = UUID.Static("ScrollFadeOverlay")
	overlay.BorderSizePixel = 0
	overlay.BackgroundTransparency = 0
	overlay.AnchorPoint = scroll.AnchorPoint
	overlay.Position = scroll.Position
	overlay.Size = scroll.Size
	overlay.ZIndex = 10
	overlay.Active = false
	ThemeManager.BindColor(overlay, "BackgroundColor3", themeKey or "ContentBackgroundColor")
	ThemeManager.BindTransparency(overlay, "BackgroundTransparency", "ContentBackgroundTransparency")

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Transparency = NumberSequence.new(1)
	gradient.Parent = overlay
	overlay.Parent = parent

	local function key(time, value)
		return NumberSequenceKeypoint.new(time, value)
	end

	local function sync()
		if not isEnabled() then
			gradient.Transparency = NumberSequence.new(1)
			return
		end
		local view = scroll.AbsoluteWindowSize.Y
		local content = scroll.AbsoluteCanvasSize.Y
		if view <= 0 or content <= 0 then
			return
		end
		local top = scroll.CanvasPosition.Y
		local bottom = math.max(content - view - top, 0)
		local hasTop = top > 0.5
		local hasBottom = bottom > 0.5
		local insetTop = math.clamp(math.clamp(top, 0, EDGE_FADE_PX) / view, 0, 0.45)
		local insetBottom = math.clamp(math.clamp(bottom, 0, EDGE_FADE_PX) / view, 0, 0.45)

		local keys = {}
		if hasTop then
			keys[#keys + 1] = key(0, 0)
			keys[#keys + 1] = key(math.max(insetTop, 0.001), 1)
		else
			keys[#keys + 1] = key(0, 1)
		end
		if hasBottom then
			keys[#keys + 1] = key(math.max(1 - insetBottom, 0.55), 1)
			keys[#keys + 1] = key(1, 0)
		else
			keys[#keys + 1] = key(1, 1)
		end
		gradient.Transparency = NumberSequence.new(keys)
	end
	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(sync)
	scroll:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(sync)
	scroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(sync)
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(sync)
	task.defer(sync)

	trackEntry({ gradient = gradient, sync = sync }, scroll, overlay)

	return overlay
end

return ScrollFade
