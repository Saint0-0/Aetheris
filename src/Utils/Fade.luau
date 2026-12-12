--[[
	Aetheris/Utils/Fade.luau

	The one fade engine. A single traversal captures every opacity in a subtree,
	one Heartbeat timeline animates all of them together, and the captured values
	restore on show. CanvasGroups are atomic; video fades through an attached
	UIGradient. State is per root, never per instance.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Tween = require("./Tween")
local UUID = require("./UUID")
local Interaction = require("./Interaction")

local Fade = {}

Fade.PRESET = "Fast"
Fade.TIME = 0.2

local HIDDEN_ATTRIBUTE = UUID.Static("FadeHidden")
local VEIL_ATTRIBUTE = UUID.Static("IsFadeVeil")
local BAR_ATTRIBUTE = "AetherisScrollBar"
local VIDEO_ATTRIBUTE = UUID.Static("IsVideoFade")
local DECORATION_BASE = UUID.Static("PageFadeBase")

-- A neutral scrollbar fades its own thumb, so the tree must not capture it.
local MODE_VALUE = 0
local MODE_SEQUENCE = 1
local MODE_VEIL = 2
Fade.Mode = { Value = MODE_VALUE, Sequence = MODE_SEQUENCE, Veil = MODE_VEIL }

local roots = setmetatable({}, { __mode = "k" })
local watched = setmetatable({}, { __mode = "k" })
local shapes = setmetatable({}, { __mode = "k" })
local states = setmetatable({}, { __mode = "k" })
local generations = setmetatable({}, { __mode = "k" })

local active = {}
local activeByRoot = setmetatable({}, { __mode = "k" })
local driver = nil
local EPSILON = 0.001

local liveAttrCache = {}
local function liveAttr(prop)
	local attr = liveAttrCache[prop]
	if not attr then
		attr = UUID.Static("ThemeLive_" .. prop)
		liveAttrCache[prop] = attr
	end
	return attr
end

local function watchRoot(root)
	if watched[root] then
		return
	end
	watched[root] = true
	root.Destroying:Connect(function()
		local record = activeByRoot[root]
		if record then
			record.cancelled = true
		end
		roots[root] = nil
		states[root] = nil
		generations[root] = nil
		shapes[root] = nil
		watched[root] = nil
		activeByRoot[root] = nil
	end)
end

function Fade.MarkRoot(root)
	if root then
		watchRoot(root)
		roots[root] = true
	end
end

function Fade.IsRoot(root)
	return roots[root] == true
end

local function bump(root)
	local generation = (generations[root] or 0) + 1
	generations[root] = generation
	return generation
end

-- Sequences ------------------------------------------------------------------

local function sequenceValues(seq)
	local low, high = 1, 0
	local keypoints = seq.Keypoints
	for _, keypoint in ipairs(keypoints) do
		low = math.min(low, keypoint.Value)
		high = math.max(high, keypoint.Value)
	end
	return low, high, #keypoints
end

-- A gradient only needs its own entry when its alpha pattern actually renders.
local function gradientFades(grad)
	local seq = grad.Transparency
	if typeof(seq) ~= "NumberSequence" then
		return false
	end
	local low, high = sequenceValues(seq)
	return low < 1 - EPSILON and high > EPSILON
end

local function hiddenSequence(seq)
	local keypoints = seq.Keypoints
	local count = #keypoints
	local out = table.create(count)
	for index, keypoint in ipairs(keypoints) do
		out[index] = NumberSequenceKeypoint.new(keypoint.Time, 1, if count > 1 then keypoint.Envelope else 0)
	end
	return NumberSequence.new(out)
end

local function sequenceAt(seq, progress)
	if progress <= EPSILON then
		return seq
	end
	if progress >= 1 - EPSILON then
		return hiddenSequence(seq)
	end
	local keypoints = seq.Keypoints
	local count = #keypoints
	local out = table.create(count)
	for index, keypoint in ipairs(keypoints) do
		local value = keypoint.Value + (1 - keypoint.Value) * progress
		out[index] = NumberSequenceKeypoint.new(keypoint.Time, value, if count > 1 then keypoint.Envelope else 0)
	end
	return NumberSequence.new(out)
end

-- Two gradients with the same keypoint times mix point by point, so a restore
-- keeps the alpha pattern instead of flattening it.
local function mixSequence(from, to, progress)
	if progress <= EPSILON then
		return from
	end
	if progress >= 1 - EPSILON then
		return to
	end
	local fromPoints = from.Keypoints
	local toPoints = to.Keypoints
	local count = math.min(#fromPoints, #toPoints)
	local out = table.create(count)
	for index = 1, count do
		local a = fromPoints[index]
		local b = toPoints[index]
		local value = a.Value + (b.Value - a.Value) * progress
		out[index] = NumberSequenceKeypoint.new(a.Time, value, if count > 1 then a.Envelope else 0)
	end
	return NumberSequence.new(out)
end

-- Video ----------------------------------------------------------------------

function Fade.AttachVideo(videoFrame)
	if not videoFrame then
		return nil
	end
	for _, child in ipairs(videoFrame:GetChildren()) do
		if child:IsA("UIGradient") and child:GetAttribute(VIDEO_ATTRIBUTE) == true then
			return child
		end
	end
	local grad = Instance.new("UIGradient")
	grad.Name = UUID.Static("FadeGradient")
	grad:SetAttribute(VIDEO_ATTRIBUTE, true)
	grad.Transparency = NumberSequence.new(0)
	grad.Parent = videoFrame
	return grad
end

-- Traversal ------------------------------------------------------------------

local function push(list, inst, prop, mode)
	list[#list + 1] = inst
	list[#list + 1] = prop
	list[#list + 1] = mode
end

local function classify(list, inst)
	if inst:IsA("UIGradient") then
		if inst:GetAttribute(VIDEO_ATTRIBUTE) == true or gradientFades(inst) then
			push(list, inst, "Transparency", MODE_SEQUENCE)
		end
		return
	end
	if inst:IsA("UIStroke") or inst:IsA("UIShadow") then
		push(list, inst, "Transparency", MODE_VALUE)
		return
	end
	if inst:IsA("CanvasGroup") then
		push(list, inst, "GroupTransparency", MODE_VALUE)
		return
	end
	if not inst:IsA("GuiObject") then
		return
	end
	if inst:GetAttribute(VEIL_ATTRIBUTE) == true then
		push(list, inst, "BackgroundTransparency", MODE_VEIL)
		return
	end
	push(list, inst, "BackgroundTransparency", MODE_VALUE)
	if inst:IsA("VideoFrame") then
		-- The attached gradient is a child, so the traversal reaches it below.
		Fade.AttachVideo(inst)
	elseif inst:IsA("TextBox") then
		push(list, inst, "TextTransparency", MODE_VALUE)
		push(list, inst, "TextStrokeTransparency", MODE_VALUE)
		push(list, inst, "PlaceholderTransparency", MODE_VALUE)
	elseif inst:IsA("TextLabel") or inst:IsA("TextButton") then
		push(list, inst, "TextTransparency", MODE_VALUE)
		push(list, inst, "TextStrokeTransparency", MODE_VALUE)
	elseif inst:IsA("ImageLabel") or inst:IsA("ImageButton") or inst:IsA("ViewportFrame") then
		push(list, inst, "ImageTransparency", MODE_VALUE)
	elseif inst:IsA("ScrollingFrame") then
		push(list, inst, "ScrollBarImageTransparency", MODE_VALUE)
	end
end

-- Anything painted directly on a CanvasGroup renders outside the group texture.
local function classifyGroupChrome(list, group)
	for _, child in ipairs(group:GetChildren()) do
		if child:IsA("UIStroke") or child:IsA("UIShadow") or child:IsA("UIGradient") then
			classify(list, child)
		end
	end
end

local function buildShape(root, skipRoots)
	local list = {}
	local function visit(inst)
		if inst ~= root then
			if skipRoots and roots[inst] then
				return
			end
			if inst:GetAttribute(BAR_ATTRIBUTE) == true then
				return
			end
		end
		classify(list, inst)
		if inst:IsA("CanvasGroup") then
			classifyGroupChrome(list, inst)
			return
		end
		for _, child in ipairs(inst:GetChildren()) do
			visit(child)
		end
	end
	visit(root)
	return list
end

local function shapeFor(root, skipRoots)
	local cached = shapes[root]
	if cached and cached.skipRoots == skipRoots and not cached.dirty then
		return cached.list
	end
	local list = buildShape(root, skipRoots)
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

-- Capture and apply ----------------------------------------------------------

local function capture(root, skipRoots)
	local shape = shapeFor(root, skipRoots)
	local entries = {}
	for index = 1, #shape, 3 do
		local inst = shape[index]
		local prop = shape[index + 1]
		local mode = shape[index + 2]
		if inst.Parent then
			local live = inst[prop]
			if mode == MODE_SEQUENCE then
				if typeof(live) ~= "NumberSequence" then
					live = nil
				end
			elseif type(live) ~= "number" then
				live = nil
			end
			entries[#entries + 1] = { inst = inst, prop = prop, mode = mode, live = live }
		end
	end
	-- Reset hover and press looks first, so the captured rest is the settled one.
	Interaction.ResetUnder(root)
	for _, entry in ipairs(entries) do
		local rest = entry.inst[entry.prop]
		if entry.mode == MODE_SEQUENCE then
			if typeof(rest) ~= "NumberSequence" then
				rest = nil
			end
		elseif type(rest) ~= "number" then
			rest = nil
		end
		entry.rest = rest
		entry.live = entry.live or rest
		entry.hidden = if entry.mode == MODE_SEQUENCE
			then hiddenSequence(rest)
			elseif entry.mode == MODE_VEIL then 0
			else 1
		entry.liveAttr = if entry.mode == MODE_SEQUENCE then nil else liveAttr(entry.prop)
	end
	local kept = {}
	for _, entry in ipairs(entries) do
		if entry.rest ~= nil then
			kept[#kept + 1] = entry
		end
	end
	return { entries = kept, progress = 0, hidden = false }
end

local function refreshRest(state)
	for _, entry in ipairs(state.entries) do
		if entry.liveAttr and entry.inst.Parent then
			local live = entry.inst:GetAttribute(entry.liveAttr)
			if type(live) == "number" then
				entry.rest = live
			end
		end
	end
end

local function valueAt(entry, progress)
	return entry.rest + (entry.hidden - entry.rest) * progress
end

local function applyState(state, progress, force)
	local changed = force or state.lastProgress ~= progress
	state.lastProgress = progress
	state.progress = progress
	for _, entry in ipairs(state.entries) do
		local inst = entry.inst
		if inst.Parent then
			if entry.mode == MODE_SEQUENCE then
				if changed then
					inst[entry.prop] = sequenceAt(entry.rest, progress)
				end
			else
				local target = valueAt(entry, progress)
				local current = inst[entry.prop]
				if type(current) ~= "number" or math.abs(current - target) > 0.0005 then
					inst[entry.prop] = target
				end
			end
		end
	end
end

-- A record starts from the values on screen, so a hovered control or a reversed
-- fade continues from where it was instead of snapping to its reset value.
local function applyRecord(record, eased)
	local state = record.state
	local origins = record.origins
	local hiding = record.to >= 0.5
	for index, entry in ipairs(state.entries) do
		local inst = entry.inst
		if inst.Parent then
			local target = if hiding then entry.hidden else entry.rest
			local from = origins[index]
			if from == nil then
				from = target
			end
			if entry.mode == MODE_SEQUENCE then
				inst[entry.prop] = mixSequence(from, target, eased)
			else
				local value = from + (target - from) * eased
				local current = inst[entry.prop]
				if type(current) ~= "number" or math.abs(current - value) > 0.0005 then
					inst[entry.prop] = value
				end
			end
		end
	end
	state.progress = record.from + (record.to - record.from) * eased
end

-- Timeline -------------------------------------------------------------------

local function resolvePreset(preset)
	local info = preset or Fade.PRESET
	if type(info) == "string" then
		info = Tween.Presets[info] or Tween.Presets[Fade.PRESET]
	end
	return info or Tween.Presets[Fade.PRESET]
end

local finishRecord

local function stepTimeline()
	local now = os.clock()
	for index = #active, 1, -1 do
		local record = active[index]
		if record.cancelled then
			table.remove(active, index)
		else
			local raw = if record.duration <= 0 then 1 else math.clamp((now - record.startedAt) / record.duration, 0, 1)
			local eased = TweenService:GetValue(raw, record.style, record.direction)
			applyRecord(record, eased)
			if raw >= 1 then
				table.remove(active, index)
				if not record.cancelled then
					finishRecord(record)
				end
			end
		end
	end
	if #active == 0 and driver then
		driver:Disconnect()
		driver = nil
	end
end

local function ensureDriver()
	if not driver then
		driver = RunService.Heartbeat:Connect(stepTimeline)
	end
end

local function cancelRecord(root)
	local record = activeByRoot[root]
	if record then
		record.cancelled = true
		activeByRoot[root] = nil
	end
end

-- Hover and theme tweens write the same properties, so the timeline takes them.
local function cancelConflicts(state)
	for _, entry in ipairs(state.entries) do
		if entry.inst.Parent then
			Tween.CancelProperty(entry.inst, entry.prop)
		end
	end
end

function finishRecord(record)
	local root = record.root
	local state = record.state
	activeByRoot[root] = nil
	state.progress = record.to
	applyState(state, record.to, true)
	if record.to <= 0 then
		if states[root] == state then
			states[root] = nil
		end
	else
		state.hidden = true
		local generation = record.generation
		task.delay(0.05, function()
			if generations[root] == generation and states[root] == state and state.hidden then
				applyState(state, 1, true)
			end
		end)
	end
	if record.onComplete and generations[root] == record.generation then
		record.onComplete()
	end
end

local function start(root, state, target, instant, preset, onComplete)
	local generation = bump(root)
	cancelRecord(root)
	cancelConflicts(state)
	root:SetAttribute(HIDDEN_ATTRIBUTE, target >= 0.5)
	state.hidden = target >= 0.5
	if instant then
		state.progress = target
		applyState(state, target, true)
		if target <= 0 then
			if states[root] == state then
				states[root] = nil
			end
		else
			local generationAtSnap = generation
			task.delay(0.05, function()
				if generations[root] == generationAtSnap and states[root] == state and state.hidden then
					applyState(state, 1, true)
				end
			end)
		end
		if onComplete then
			onComplete()
		end
		return
	end
	local info = resolvePreset(preset)
	local from = state.progress or (if target >= 0.5 then 0 else 1)
	local distance = math.abs(target - from)
	-- A fresh hide fades from the look that was on screen; anything else fades
	-- from the value that is actually applied right now.
	local origins = table.create(#state.entries)
	local useLive = target >= 0.5 and from <= EPSILON
	for index, entry in ipairs(state.entries) do
		local value = if useLive and entry.live ~= nil then entry.live else entry.inst[entry.prop]
		if entry.mode == MODE_SEQUENCE then
			if typeof(value) ~= "NumberSequence" then
				value = if target >= 0.5 then entry.hidden else entry.rest
			end
		elseif type(value) ~= "number" then
			value = if target >= 0.5 then entry.hidden else entry.rest
		end
		origins[index] = value
	end
	local record = {
		root = root,
		state = state,
		from = from,
		to = target,
		origins = origins,
		startedAt = os.clock(),
		duration = (info.Time or Fade.TIME) * distance,
		style = info.EasingStyle,
		direction = info.EasingDirection,
		generation = generation,
		onComplete = onComplete,
	}
	active[#active + 1] = record
	activeByRoot[root] = record
	ensureDriver()
end

-- Public API ----------------------------------------------------------------

function Fade.Set(root, hidden, instant, preset, onComplete, skipRoots)
	if not root then
		if onComplete then
			onComplete()
		end
		return
	end
	watchRoot(root)
	local state
	if hidden then
		state = states[root]
		if not state or state.skipRoots ~= skipRoots then
			state = capture(root, skipRoots)
			state.skipRoots = skipRoots
			states[root] = state
		end
	else
		state = states[root]
		if not state then
			bump(root)
			cancelRecord(root)
			root:SetAttribute(HIDDEN_ATTRIBUTE, false)
			if onComplete then
				onComplete()
			end
			return
		end
		refreshRest(state)
	end
	start(root, state, if hidden then 1 else 0, instant, preset, onComplete)
end

function Fade.Snap(root, hidden, skipRoots)
	if not root then
		return
	end
	watchRoot(root)
	local state
	if hidden then
		state = states[root]
		if not state or state.skipRoots ~= skipRoots then
			state = capture(root, skipRoots)
			state.skipRoots = skipRoots
			states[root] = state
		end
	else
		state = states[root]
		if not state then
			bump(root)
			cancelRecord(root)
			root:SetAttribute(HIDDEN_ATTRIBUTE, false)
			return
		end
		refreshRest(state)
	end
	bump(root)
	cancelRecord(root)
	cancelConflicts(state)
	local target = if hidden then 1 else 0
	root:SetAttribute(HIDDEN_ATTRIBUTE, hidden == true)
	state.hidden = hidden == true
	state.progress = target
	applyState(state, target, true)
	if not hidden and states[root] == state then
		states[root] = nil
	end
end

-- The example suite and third-party callers read each captured value directly.
function Fade.Targets(root, skipRoots, hidden)
	if not root then
		return {}
	end
	local state
	if hidden then
		state = states[root]
		if not state then
			state = capture(root, skipRoots)
			state.skipRoots = skipRoots
			states[root] = state
		end
	else
		state = states[root]
	end
	if not state then
		return {}
	end
	local out = {}
	for _, entry in ipairs(state.entries) do
		if entry.inst.Parent then
			out[#out + 1] = {
				Instance = entry.inst,
				Property = entry.prop,
				Mode = entry.mode,
				Live = entry.live or entry.rest,
				Rest = entry.rest,
			}
		end
	end
	return out
end

function Fade.IsHidden(inst)
	local node = inst
	while node and node ~= game do
		if node:GetAttribute(HIDDEN_ATTRIBUTE) == true then
			return true
		end
		node = node.Parent
	end
	return false
end

-- The coverage audit: everything that paints opacity in the tree must already
-- be in the captured shape. A miss is a fade that would leave something behind.
function Fade.Unmanaged(root, skipRoots)
	if not root then
		return {}
	end
	local covered = {}
	local shape = shapeFor(root, skipRoots)
	for index = 1, #shape, 3 do
		local inst = shape[index]
		local prop = shape[index + 1]
		local bucket = covered[inst]
		if not bucket then
			bucket = {}
			covered[inst] = bucket
		end
		bucket[prop] = true
	end
	local out = {}
	local function miss(inst, reason)
		out[#out + 1] = { Instance = inst, Reason = reason }
	end
	local function check(inst)
		local bucket = covered[inst]
		if inst:IsA("UIGradient") then
			if
				(inst:GetAttribute(VIDEO_ATTRIBUTE) == true or gradientFades(inst))
				and not (bucket and bucket.Transparency)
			then
				miss(inst, "gradient transparency")
			end
			return
		end
		if inst:IsA("UIStroke") or inst:IsA("UIShadow") then
			if not (bucket and bucket.Transparency) then
				miss(inst, "stroke or shadow transparency")
			end
			return
		end
		if inst:IsA("CanvasGroup") then
			if not (bucket and bucket.GroupTransparency) then
				miss(inst, "group transparency")
			end
			for _, child in ipairs(inst:GetChildren()) do
				if child:IsA("UIStroke") or child:IsA("UIShadow") or child:IsA("UIGradient") then
					check(child)
				end
			end
			return
		end
		if not inst:IsA("GuiObject") then
			return
		end
		if not (bucket and bucket.BackgroundTransparency) then
			miss(inst, "background transparency")
		end
		if inst:IsA("VideoFrame") then
			local grad
			for _, child in ipairs(inst:GetChildren()) do
				if child:IsA("UIGradient") and child:GetAttribute(VIDEO_ATTRIBUTE) == true then
					grad = child
					break
				end
			end
			if not grad then
				miss(inst, "video fade gradient")
			elseif not (covered[grad] and covered[grad].Transparency) then
				miss(grad, "video fade gradient")
			end
		elseif inst:IsA("TextBox") then
			if not (bucket and bucket.TextTransparency) then
				miss(inst, "text transparency")
			end
			if not (bucket and bucket.PlaceholderTransparency) then
				miss(inst, "placeholder transparency")
			end
		elseif inst:IsA("TextLabel") or inst:IsA("TextButton") then
			if not (bucket and bucket.TextTransparency) then
				miss(inst, "text transparency")
			end
		elseif inst:IsA("ImageLabel") or inst:IsA("ImageButton") or inst:IsA("ViewportFrame") then
			if not (bucket and bucket.ImageTransparency) then
				miss(inst, "image transparency")
			end
		elseif inst:IsA("ScrollingFrame") then
			if not (bucket and bucket.ScrollBarImageTransparency) then
				miss(inst, "scrollbar transparency")
			end
		end
	end
	local function visit(inst)
		check(inst)
		if inst:IsA("CanvasGroup") then
			return
		end
		for _, child in ipairs(inst:GetChildren()) do
			if skipRoots and roots[child] then
				continue
			end
			if child:GetAttribute(BAR_ATTRIBUTE) == true then
				continue
			end
			visit(child)
		end
	end
	visit(root)
	return out
end

-- Theme changes write hidden properties instantly, so the hidden look is put back.
function Fade.ReassertHidden()
	for root, state in pairs(states) do
		if state.hidden and root.Parent then
			applyState(state, state.progress, true)
		end
	end
end

-- Group chrome ---------------------------------------------------------------

-- UIStroke and UIShadow render outside a CanvasGroup texture, so a group tween
-- cannot carry them. Used by popups and the minimize pill, which fade by hand.
local decorationCache = setmetatable({}, { __mode = "k" })

local function getDecorations(group)
	local entry = decorationCache[group]
	if not entry then
		entry = { list = {}, dirty = true }
		decorationCache[group] = entry
		group.DescendantAdded:Connect(function()
			entry.dirty = true
		end)
		group.DescendantRemoving:Connect(function()
			entry.dirty = true
		end)
	end
	if entry.dirty then
		table.clear(entry.list)
		for _, d in ipairs(group:GetDescendants()) do
			if d:IsA("UIStroke") or d:IsA("UIShadow") then
				entry.list[#entry.list + 1] = d
			end
		end
		entry.dirty = false
	end
	return entry.list
end

function Fade.Decorations(group, hidden, instant, preset)
	if not group then
		return
	end
	for _, d in ipairs(getDecorations(group)) do
		local base = d:GetAttribute(liveAttr("Transparency"))
		if base == nil then
			base = d:GetAttribute(DECORATION_BASE)
		end
		if base == nil then
			if d.Transparency < 1 then
				base = d.Transparency
				d:SetAttribute(DECORATION_BASE, base)
			end
		end
		local target = if hidden then 1 else (base or d.Transparency)
		if instant then
			Tween.CancelProperty(d, "Transparency")
			d.Transparency = target
		else
			Tween.Play(d, preset or Fade.PRESET, { Transparency = target })
		end
	end
end

function Fade.InvalidateDecorations()
	for _, entry in pairs(decorationCache) do
		entry.dirty = true
	end
end

function Fade.ActiveCount()
	return #active
end

return Fade
