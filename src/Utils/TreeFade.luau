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
-- A custom scrollbar fades its own thumb in and out. Capturing it here would
-- freeze whatever it looked like when the window was minimized (a bar lit by a
-- scroll) and restore that lit value on the way back, so its holder is skipped.
local BAR_ATTRIBUTE = "AetherisScrollBar"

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
			if child:GetAttribute(BAR_ATTRIBUTE) == true then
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

local function readValue(inst, prop, mode)
	if mode == MODE_VIDEO then
		return VideoFade.get(inst)
	end
	return inst[prop]
end

local function capture(root, skipRoots)
	local shape = shapeFor(root, skipRoots)
	local entries = {}
	for index = 1, #shape, 4 do
		local inst, prop, mode = shape[index], shape[index + 1], shape[index + 3]
		if inst.Parent then
			local value = readValue(inst, prop, mode)
			if type(value) == "number" then
				local out = #entries
				entries[out + 1] = inst
				entries[out + 2] = prop
				entries[out + 3] = value
				entries[out + 4] = mode
				entries[out + 5] = value
			end
		end
	end
	-- Interaction.ResetUnder settles hover and press visuals to their resting
	-- look. Read the live values first so the fade starts where the eye is, and
	-- keep the settled values as the restore target: resetting before capture
	-- made those instances jump to rest and then fade from there, which read as
	-- "it vanished instead of fading".
	Interaction.ResetUnder(root)
	for index = 1, #entries, 5 do
		local inst, prop, mode = entries[index], entries[index + 1], entries[index + 3]
		local value = if mode == MODE_VALUE then inst:GetAttribute(liveAttr(prop)) else nil
		if type(value) ~= "number" then
			value = readValue(inst, prop, mode)
		end
		if type(value) == "number" then
			entries[index + 4] = value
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
	for index = 1, #entries, 5 do
		local inst, prop, base, mode, rest =
			entries[index], entries[index + 1], entries[index + 2], entries[index + 3], entries[index + 4]
		if inst.Parent then
			local target
			if hidden then
				target = mode == MODE_VEIL and 0 or 1
			else
				target = rest or base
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
			else
				local current = inst[prop]
				-- A settled hover state changed the value before the tween was
				-- built. Put the live value back first so the fade starts where
				-- the eye is instead of jumping to rest and fading from there.
				if hidden and not instant and type(base) == "number" and type(current) == "number" then
					if math.abs(current - base) > 0.001 then
						inst[prop] = base
						current = base
					end
				end
				if instant or type(current) ~= "number" or math.abs(current - target) < 0.001 then
					inst[prop] = target
				else
					local handle = Tween.Play(inst, preset or TreeFade.PRESET, { [prop] = target })
					if handle then
						table.insert(handles, handle)
					end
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
		-- Hiding a GuiObject makes Roblox fire MouseLeave on whatever the
		-- pointer sat over, so hover handlers write their rested visuals back
		-- after the fade already finished and a restore then reads like the
		-- component never faded. Re-assert the hidden targets once the shell
		-- has actually gone invisible.
		if hidden and states[root] == state then
			apply(state, true, true)
			local still = generation
			task.delay(0.05, function()
				if generations[root] == still and states[root] == state then
					apply(state, true, true)
				end
			end)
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

-- Enumerates everything TreeFade would change under a root, so a test can read
-- each instance's transparency before and after a fade instead of guessing.
function TreeFade.Targets(root, skipRoots, hidden)
	if not root then
		return {}
	end
	local state = if hidden then stateForHide(root, skipRoots) else states[root]
	if not state then
		return {}
	end
	local out = {}
	local entries = state.entries
	for index = 1, #entries, 5 do
		local inst = entries[index]
		if inst.Parent then
			out[#out + 1] = {
				Instance = inst,
				Property = entries[index + 1],
				Mode = entries[index + 3],
				Live = entries[index + 2],
				Rest = entries[index + 4],
			}
		end
	end
	return out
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
