--[[
	Aetheris/Utils/TreeFade.luau

	Fades a whole UI subtree without a CanvasGroup. CanvasGroups rasterise their
	content into a texture capped at 1024px, so wide windows and tall pages came
	out soft; this walks the tree and tweens each instance's own opacity
	properties instead, leaving colours, layout and hit areas untouched.

	State is captured when a root hides and restored when it shows, so a page
	can sit invisible for a while without losing its per-component values.

	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("./Tween")
local UUID = require("./UUID")
local VideoFade = require("./VideoFade")
local Interaction = require("./Interaction")

local TreeFade = {}

-- Roots owned by another fade (page layers inside the window shell). A parent
-- fade can skip them so the two states never fight.
local roots = setmetatable({}, { __mode = "k" })

-- root -> { entries = flat instance/property/base triples }
local states = setmetatable({}, { __mode = "k" })

-- Every Set on a root bumps its generation; callbacks from superseded fades
-- (a fast tab double-click, a theme switch) then decline to run.
local generations = setmetatable({}, { __mode = "k" })

-- The tree shape only changes when descendants are added or removed, so a
-- page switch reuses the instance/property list and just reads live values.
local shapes = setmetatable({}, { __mode = "k" })

-- Weak keys do not break a value -> key cycle: a captured state references the
-- root it belongs to, so a closed window would stay alive. Drop it explicitly.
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

-- Bound properties mirror their resting theme value in a ThemeLive_ attribute.
-- A fade captures the value before hiding, so a theme switch while the root is
-- hidden would leave a stale base; showing must restore the live theme value.
local liveAttrCache = {}
local function liveAttr(prop)
	local attr = liveAttrCache[prop]
	if not attr then
		attr = UUID.Static("ThemeLive_" .. prop)
		liveAttrCache[prop] = attr
	end
	return attr
end

-- Fade modes per entry.
-- VALUE: a numeric opacity property that fades to 1 when hidden.
-- VIDEO: a tagged UIGradient whose NumberSequence carries video opacity.
-- VEIL: an opt-in cover whose transparency fades to 0 (opaque) when hidden,
-- for media in group-less trees that opted into <IsFadeVeil>.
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

-- Flat 4-tuples (instance, property, base, mode) keep a full-window capture
-- cheap: one array instead of thousands of small entry tables per switch.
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
	-- Opt-in cover for group-less viewports: invert it, opaque when hidden and
	-- invisible when shown. A bare ViewportFrame fades its own ImageTransparency.
	if inst:IsA("GuiObject") and inst:GetAttribute(VEIL_ATTRIBUTE) == true then
		captureProperty(entries, inst, "BackgroundTransparency", MODE_VEIL, nil, shapeOnly)
		return
	end
	-- VideoFrame.Transparency does not affect rendered video; its tagged
	-- UIGradient is the group-less fade.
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
	-- UIStroke and UIShadow sit outside the CanvasGroup composite, so capture
	-- them directly or they stay visible while the group fades out.
	if inst:IsA("UIStroke") or inst:IsA("UIShadow") then
		captureProperty(entries, inst, "Transparency", MODE_VALUE, nil, shapeOnly)
		return
	end
	-- CanvasGroups composite their children, so fading the group is enough.
	if inst:IsA("CanvasGroup") then
		captureProperty(entries, inst, "GroupTransparency", MODE_VALUE, nil, shapeOnly)
		return
	end
	if inst:IsA("GuiObject") then
		captureProperty(entries, inst, "BackgroundTransparency", MODE_VALUE, nil, shapeOnly)
	end
	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		-- TextTransparency covers placeholder text too, so an empty input or an
		-- unbound keybind fades with its TextBox.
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
		-- A CanvasGroup composites its children, so fading the group is enough.
		-- UIStroke and UIShadow sit outside that composite, so direct ones are
		-- captured separately or they stay visible while the group fades out.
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
	-- Settle hover/press visuals first: this snapshot becomes the resting look
	-- restored on show, so a mid-flash opacity or held scale must not survive.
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
				-- A themed property may have changed while this root was hidden;
				-- show the current theme value, not the value captured at hide.
				if mode == MODE_VALUE then
					local live = inst:GetAttribute(liveAttr(prop))
					if type(live) == "number" then
						target = live
					end
				end
			end
			Tween.CancelProperty(inst, prop)
			if mode == MODE_VIDEO then
				-- A NumberSequence cannot be tweened, so the gradient is lerped
				-- per frame by VideoFade instead.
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
	-- Every handle shares the fade duration, so watching the last one avoids a
	-- connection per property on large pages; the delay still covers cancels.
	local last = handles[#handles]
	last.Tween.Completed:Connect(function(playback)
		if playback == Enum.PlaybackState.Completed then
			fire()
		end
	end)
	-- A cancelled tween never reports Completed, so a fallback keeps a
	-- superseded fade from stranding the caller. Generation guards discard it
	-- when a newer fade on the same root has taken over.
	task.delay(duration + 0.12, fire)
end

TreeFade.PRESET = "Fast"

-- A hide during an in-flight show would read half-faded values and overwrite
-- the real base, so reuse the state captured before that show. The state only
-- exists while a root is hidden or mid-show; a completed show clears it.
local function stateForHide(root, skipRoots)
	local existing = states[root]
	if existing then
		return existing
	end
	local state = capture(root, skipRoots)
	states[root] = state
	return state
end

-- hidden=true captures the current look and fades out; hidden=false restores
-- the look captured on the last hide.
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
	-- A shown root no longer needs its captured base; keeping it would make a
	-- later hide restore this old snapshot instead of the live look.
	if not hidden and states[root] == state then
		states[root] = nil
	end
end

-- True when this instance or an ancestor was left faded out.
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
