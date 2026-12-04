--[[
	Aetheris/Utils/TreeFade.luau

	Fades a whole UI subtree without a CanvasGroup, tweening each instance's own
	opacity so wide windows and tall pages never hit the 1024px group texture.
	State is captured when a root hides and restored when it shows, so a page can
	sit invisible for a while without losing its per-component values.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("./Tween")
local UUID = require("./UUID")
local VideoFade = require("./VideoFade")
local Interaction = require("./Interaction")

local TreeFade = {}

local roots = setmetatable({}, { __mode = "k" })

local states = setmetatable({}, { __mode = "k" })

local generations = setmetatable({}, { __mode = "k" })

local shapes = setmetatable({}, { __mode = "k" })

local watched = setmetatable({}, { __mode = "k" })

local function watchRoot(root)
	if watched[root] then
		return
	end
	watched[root] = true
	root.Destroying:Connect(function()
		roots[root] = nil
		states[root] = nil
		generations[root] = nil
		shapes[root] = nil
		watched[root] = nil
	end)
end

local HIDDEN_ATTRIBUTE = UUID.Static("FadeHidden")
local VEIL_ATTRIBUTE = UUID.Static("IsFadeVeil")

local liveAttrCache = {}
local function liveAttr(prop)
	local attr = liveAttrCache[prop]
	if not attr then
		attr = UUID.Static("ThemeLive_" .. prop)
		liveAttrCache[prop] = attr
	end
	return attr
end

local MODE_VALUE = 0
local MODE_VIDEO = 1
local MODE_VEIL = 2

function TreeFade.MarkRoot(root)
	if root then
		watchRoot(root)
		roots[root] = true
	end
end

function TreeFade.IsRoot(root)
	return roots[root] == true
end

local function captureProperty(entries, inst, prop, mode, base, shapeOnly)
	if shapeOnly then
		local index = #entries
		entries[index + 1] = inst
		entries[index + 2] = prop
		entries[index + 3] = 0
		entries[index + 4] = mode or MODE_VALUE
		return
	end
	local value = base
	if value == nil then
		value = inst[prop]
	end
	if type(value) == "number" then
		local index = #entries
		entries[index + 1] = inst
		entries[index + 2] = prop
		entries[index + 3] = value
		entries[index + 4] = mode or MODE_VALUE
	end
end

local function captureInstance(entries, inst, shapeOnly)
	if inst:IsA("GuiObject") and inst:GetAttribute(VEIL_ATTRIBUTE) == true then
		captureProperty(entries, inst, "BackgroundTransparency", MODE_VEIL, nil, shapeOnly)
		return
	end
	if inst:IsA("UIGradient") and inst:GetAttribute(VideoFade.ATTRIBUTE) == true then
		captureProperty(
			entries,
			inst,
			"Transparency",
			MODE_VIDEO,
			if shapeOnly then nil else VideoFade.get(inst),
			shapeOnly
		)
		return
	end
	if inst:IsA("UIStroke") or inst:IsA("UIShadow") then
		captureProperty(entries, inst, "Transparency", MODE_VALUE, nil, shapeOnly)
		return
	end
	if inst:IsA("CanvasGroup") then
		captureProperty(entries, inst, "GroupTransparency", MODE_VALUE, nil, shapeOnly)
		return
	end
	if inst:IsA("GuiObject") then
		captureProperty(entries, inst, "BackgroundTransparency", MODE_VALUE, nil, shapeOnly)
	end
	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		captureProperty(entries, inst, "TextTransparency", MODE_VALUE, nil, shapeOnly)
		captureProperty(entries, inst, "TextStrokeTransparency", MODE_VALUE, nil, shapeOnly)
	end
	if inst:IsA("ImageLabel") or inst:IsA("ImageButton") or inst:IsA("ViewportFrame") then
		captureProperty(entries, inst, "ImageTransparency", MODE_VALUE, nil, shapeOnly)
	end
	if inst:IsA("ScrollingFrame") then
		captureProperty(entries, inst, "ScrollBarImageTransparency", MODE_VALUE, nil, shapeOnly)
	end
end

local function shapeFor(root, skipRoots)
	local cached = shapes[root]
	if cached and cached.skipRoots == skipRoots and not cached.dirty then
		return cached.list
	end
	local list = {}
	local function visit(inst)
		captureInstance(list, inst, true)
	end
	visit(root)
	local stack = { root }
	while #stack > 0 do
		local current = table.remove(stack)
		if current:IsA("CanvasGroup") then
			for _, child in ipairs(current:GetChildren()) do
				if child:IsA("UIStroke") or child:IsA("UIShadow") then
					visit(child)
				end
			end
			continue
		end
		for _, child in ipairs(current:GetChildren()) do
			if skipRoots and roots[child] then
				continue
			end
			visit(child)
			stack[#stack + 1] = child
		end
	end
	if not cached then
		cached = { list = list, dirty = false, skipRoots = skipRoots }
		shapes[root] = cached
		root.DescendantAdded:Connect(function()
			cached.dirty = true
		end)
		root.DescendantRemoving:Connect(function()
			cached.dirty = true
		end)
	else
		cached.list = list
		cached.dirty = false
		cached.skipRoots = skipRoots
	end
	return list
end

local function capture(root, skipRoots)
	Interaction.ResetUnder(root)
	local shape = shapeFor(root, skipRoots)
	local entries = {}
	for index = 1, #shape, 4 do
		local inst, prop, mode = shape[index], shape[index + 1], shape[index + 3]
		if inst.Parent then
			local value
			if mode == MODE_VIDEO then
				value = VideoFade.get(inst)
			else
				value = inst[prop]
			end
			if type(value) == "number" then
				local out = #entries
				entries[out + 1] = inst
				entries[out + 2] = prop
				entries[out + 3] = value
				entries[out + 4] = mode
			end
		end
	end
	return { entries = entries }
end

local function durationOf(preset)
	local info = preset
	if type(info) == "string" then
		info = Tween.Presets[info]
	end
	if info and info.Time then
		return info.Time
	end
	return 0.3
end

local function apply(state, hidden, instant, preset)
	local handles = {}
	local entries = state.entries
	for index = 1, #entries, 4 do
		local inst, prop, base, mode = entries[index], entries[index + 1], entries[index + 2], entries[index + 3]
		if inst.Parent then
			local target
			if hidden then
				target = mode == MODE_VEIL and 0 or 1
			else
				target = base
				if mode == MODE_VALUE then
					-- A theme change while hidden updates ThemeLive_, so show reads the current value.
					local live = inst:GetAttribute(liveAttr(prop))
					if type(live) == "number" then
						target = live
					end
				end
			end
			Tween.CancelProperty(inst, prop)
			if mode == MODE_VIDEO then
				VideoFade.cancel(inst)
				if instant or math.abs(VideoFade.get(inst) - target) < 0.001 then
					inst.Transparency = NumberSequence.new(target)
				else
					local handle = VideoFade.fade(inst, target, durationOf(preset or TreeFade.PRESET), "InOut")
					if handle then
						table.insert(handles, handle)
					end
				end
			elseif instant or math.abs(inst[prop] - target) < 0.001 then
				inst[prop] = target
			else
				local handle = Tween.Play(inst, preset or TreeFade.PRESET, { [prop] = target })
				if handle then
					table.insert(handles, handle)
				end
			end
		end
	end
	return handles
end

local function after(handles, onComplete, duration)
	if not onComplete then
		return
	end
	local fired = false
	local function fire()
		if fired then
			return
		end
		fired = true
		onComplete()
	end
	if #handles == 0 then
		fire()
		return
	end
	local last = handles[#handles]
	last.Tween.Completed:Connect(function(playback)
		if playback == Enum.PlaybackState.Completed then
			fire()
		end
	end)
	task.delay(duration + 0.12, fire)
end

TreeFade.PRESET = "Fast"

local function stateForHide(root, skipRoots)
	local existing = states[root]
	if existing then
		return existing
	end
	local state = capture(root, skipRoots)
	states[root] = state
	return state
end

function TreeFade.Set(root, hidden, instant, preset, onComplete, skipRoots)
	if not root then
		if onComplete then
			onComplete()
		end
		return
	end
	watchRoot(root)
	local state
	if hidden then
		state = stateForHide(root, skipRoots)
	else
		state = states[root]
	end
	root:SetAttribute(HIDDEN_ATTRIBUTE, hidden == true)
	if not state then
		if onComplete then
			onComplete()
		end
		return
	end
	local generation = (generations[root] or 0) + 1
	generations[root] = generation
	local handles = apply(state, hidden, instant, preset)
	after(handles, function()
		if generations[root] ~= generation then
			return
		end
		if not hidden and states[root] == state then
			states[root] = nil
		end
		if onComplete then
			onComplete()
		end
	end, durationOf(preset))
end

function TreeFade.Snap(root, hidden, skipRoots)
	if not root then
		return
	end
	watchRoot(root)
	local state
	if hidden then
		state = stateForHide(root, skipRoots)
	else
		state = states[root]
		if not state then
			generations[root] = (generations[root] or 0) + 1
			root:SetAttribute(HIDDEN_ATTRIBUTE, false)
			return
		end
	end
	generations[root] = (generations[root] or 0) + 1
	root:SetAttribute(HIDDEN_ATTRIBUTE, hidden == true)
	apply(state, hidden, true)
	if not hidden and states[root] == state then
		states[root] = nil
	end
end

function TreeFade.IsHidden(inst)
	local node = inst
	while node and node ~= game do
		if node:GetAttribute(HIDDEN_ATTRIBUTE) == true then
			return true
		end
		node = node.Parent
	end
	return false
end

return TreeFade
