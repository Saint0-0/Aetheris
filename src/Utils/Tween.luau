--[[
	Aetheris/Utils/Tween.luau

	Central tween registry and spin manager. Play replaces conflicting tweens per
	instance and property, and spins are infinite sweeps gated by visibility.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local TweenService = game:GetService("TweenService")

local TweenUtil = {}

TweenUtil.Presets = {
	Fast = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Smooth = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
	Burst = TweenInfo.new(0.6, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
	SpinIdle = TweenInfo.new(8, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false, 0),
	SpinStat = TweenInfo.new(12, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false, 0),
	SpinBurst = TweenInfo.new(1.2, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false, 0),
	Click = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	ClickQuint = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
	Release = TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	ClickRelease = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	HoverIn = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	HoverOut = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Hover = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Lift = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	PressIn = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	PressOut = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	OnOff = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
	PageSwap = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
	FadeOut = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	Minimize = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	MinimizeSnappy = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	WindowToggle = TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	WindowToggleSnappy = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	WindowFade = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Enter = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Exit = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
}

local activeTweens = setmetatable({}, { __mode = "k" })

local spinHandles

local function propertyKey(properties)
	local firstKey = next(properties)
	if firstKey ~= nil and next(properties, firstKey) == nil then
		return tostring(firstKey)
	end
	local keys = {}
	for k in pairs(properties) do
		table.insert(keys, tostring(k))
	end
	table.sort(keys)
	return table.concat(keys, ",")
end

local function removeHandle(instance, key, handle)
	local bucket = activeTweens[instance]
	if bucket and bucket[key] == handle then
		bucket[key] = nil
		if next(bucket) == nil then
			activeTweens[instance] = nil
		end
	end
	-- Drop the Completed connection with the handle so cancelled or repeated
	-- tweens do not leave closures attached to the Tween instance.
	if handle.Completed then
		handle.Completed:Disconnect()
		handle.Completed = nil
	end
	local spin = spinHandles and spinHandles[instance]
	if spin and spin.handle == handle then
		spin.handle = nil
	end
end

local function bucketHandles(bucket)
	local list = {}
	for _, handle in pairs(bucket) do
		list[#list + 1] = handle
	end
	return list
end

function TweenUtil.Play(instance, tweenInfoOrPresetName, properties, replace, tag)
	if replace == nil then
		replace = true
	end

	local tweenInfo = tweenInfoOrPresetName
	if type(tweenInfoOrPresetName) == "string" then
		tweenInfo = TweenUtil.Presets[tweenInfoOrPresetName]
		assert(tweenInfo, "Unknown tween preset: " .. tweenInfoOrPresetName)
	end

	local key = propertyKey(properties)
	local props = {}
	for prop in pairs(properties) do
		props[tostring(prop)] = true
	end

	local bucket = activeTweens[instance]
	if bucket and replace then
		-- Cancel anything that writes one of the requested properties, even under a different key.
		local conflicts = {}
		for _, handle in pairs(bucket) do
			for prop in pairs(props) do
				if handle.Props[prop] then
					conflicts[#conflicts + 1] = handle
					break
				end
			end
		end
		for _, handle in ipairs(conflicts) do
			handle.Tween:Cancel()
			removeHandle(instance, handle.Key, handle)
		end
	end

	local tween = TweenService:Create(instance, tweenInfo, properties)
	local handle = {
		Tween = tween,
		Instance = instance,
		Key = key,
		Props = props,
		Tag = tag,
		Paused = false,
	}
	handle.Completed = tween.Completed:Connect(function()
		removeHandle(instance, key, handle)
	end)

	bucket = activeTweens[instance] or {}
	activeTweens[instance] = bucket
	bucket[key] = handle
	tween:Play()
	return handle
end

function TweenUtil.Pause(handle)
	if handle and handle.Tween then
		handle.Tween:Pause()
		handle.Paused = true
	end
end

function TweenUtil.Resume(handle)
	if handle and handle.Tween then
		handle.Tween:Play()
		handle.Paused = false
	end
end

function TweenUtil.Cancel(handle)
	if not handle or not handle.Tween then
		return
	end
	handle.Tween:Cancel()
	removeHandle(handle.Instance, handle.Key, handle)
end

function TweenUtil.CancelAll(instance)
	local bucket = activeTweens[instance]
	if not bucket then
		return
	end
	local handles = bucketHandles(bucket)
	for _, handle in ipairs(handles) do
		handle.Tween:Cancel()
		removeHandle(instance, handle.Key, handle)
	end
end

function TweenUtil.CancelProperty(instance, propertyName)
	local bucket = activeTweens[instance]
	if not bucket then
		return
	end
	local name = tostring(propertyName)
	local handles = {}
	for _, handle in pairs(bucket) do
		if handle.Props[name] then
			handles[#handles + 1] = handle
		end
	end
	for _, handle in ipairs(handles) do
		handle.Tween:Cancel()
		removeHandle(instance, handle.Key, handle)
	end
end

function TweenUtil.CancelTaggedProperty(instance, propertyName, tag)
	local bucket = activeTweens[instance]
	if not bucket then
		return
	end
	local name = tostring(propertyName)
	local handles = {}
	for _, handle in pairs(bucket) do
		if handle.Tag == tag and handle.Props[name] then
			handles[#handles + 1] = handle
		end
	end
	for _, handle in ipairs(handles) do
		handle.Tween:Cancel()
		removeHandle(instance, handle.Key, handle)
	end
end

function TweenUtil.CancelAllUnder(root)
	if not root then
		return
	end
	local snapshot = {}
	for instance in pairs(activeTweens) do
		if instance == root or instance:IsDescendantOf(root) then
			table.insert(snapshot, instance)
		end
	end
	for _, instance in ipairs(snapshot) do
		local bucket = activeTweens[instance]
		if bucket then
			local handles = bucketHandles(bucket)
			for _, handle in ipairs(handles) do
				if not handle.isSpin then
					handle.Tween:Cancel()
					removeHandle(instance, handle.Key, handle)
				end
			end
			bucket = activeTweens[instance]
			if bucket and next(bucket) == nil then
				activeTweens[instance] = nil
			end
		end
	end
end

function TweenUtil.CancelTaggedUnder(root, tag)
	if not root then
		return
	end
	local pending = {}
	for instance, bucket in pairs(activeTweens) do
		if instance == root or instance:IsDescendantOf(root) then
			for _, handle in pairs(bucket) do
				if handle.Tag == tag and not handle.isSpin then
					pending[#pending + 1] = handle
				end
			end
		end
	end
	for _, handle in ipairs(pending) do
		handle.Tween:Cancel()
		removeHandle(handle.Instance, handle.Key, handle)
	end
end

function TweenUtil.Group(list)
	local handles = {}
	for _, entry in ipairs(list) do
		table.insert(handles, TweenUtil.Play(entry[1], entry[2], entry[3], entry[4]))
	end
	return handles
end

function TweenUtil.CancelGroup(handles)
	for _, handle in ipairs(handles) do
		TweenUtil.Cancel(handle)
	end
end

function TweenUtil.PauseGroup(handles)
	for _, handle in ipairs(handles) do
		TweenUtil.Pause(handle)
	end
end

function TweenUtil.ResumeGroup(handles)
	for _, handle in ipairs(handles) do
		TweenUtil.Resume(handle)
	end
end

spinHandles = setmetatable({}, { __mode = "k" })

TweenUtil.SpinsEnabled = true

local function launchSpinSegment(instance, data)
	for prop in pairs(data.properties) do
		pcall(function()
			instance[prop] = 0
		end)
	end
	local handle = TweenUtil.Play(instance, data.preset or "SpinIdle", data.properties)
	if handle then
		handle.isSpin = true
	end
	data.handle = handle
end

function TweenUtil.StartSpin(instance, propertyTable, presetName)
	TweenUtil.StopSpin(instance)

	local data = {
		handle = nil,
		properties = propertyTable,
		preset = presetName,
		paused = false,
		wanted = true,
	}
	spinHandles[instance] = data

	if not TweenUtil.SpinsEnabled then
		TweenUtil.GateSpinOnVisibility(instance)
		return nil
	end

	launchSpinSegment(instance, data)
	local handle = data.handle
	TweenUtil.GateSpinOnVisibility(instance)
	return handle
end

function TweenUtil.StopSpin(instance)
	TweenUtil.UngateSpin(instance)
	local data = spinHandles[instance]
	if data then
		if data.handle then
			TweenUtil.Cancel(data.handle)
		end
		spinHandles[instance] = nil
	end
end

function TweenUtil.StopSpinsUnder(root)
	if not root then
		return
	end
	local snapshot = {}
	for instance in pairs(spinHandles) do
		if instance == root or instance:IsDescendantOf(root) then
			table.insert(snapshot, instance)
		end
	end
	for _, instance in ipairs(snapshot) do
		TweenUtil.StopSpin(instance)
	end
end

function TweenUtil.PauseSpin(instance)
	local data = spinHandles[instance]
	if not data then
		return
	end
	data.paused = true
	if data.handle then
		TweenUtil.Pause(data.handle)
	end
end

function TweenUtil.ResumeSpin(instance)
	local data = spinHandles[instance]
	if not data then
		return false
	end
	data.paused = false
	if not TweenUtil.SpinsEnabled then
		return true
	end
	if data.handle and data.handle.Tween and data.handle.Tween.PlaybackState ~= Enum.PlaybackState.Cancelled then
		TweenUtil.Resume(data.handle)
	else
		launchSpinSegment(instance, data)
	end
	return true
end

local spinGates = setmetatable({}, { __mode = "k" })

local function spinOnScreen(instance)
	local node = instance
	while node and node ~= game do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		elseif node:IsA("LayerCollector") then
			return node.Enabled
		end
		node = node.Parent
	end
	return true
end

function TweenUtil.GateSpinOnVisibility(instance)
	if spinGates[instance] then
		return
	end
	local state = { connections = {}, ancestry = nil, destroying = nil }
	spinGates[instance] = state

	local function sync()
		local data = spinHandles[instance]
		if not data then
			return
		end
		if data.wanted and spinOnScreen(instance) then
			TweenUtil.ResumeSpin(instance)
		else
			TweenUtil.PauseSpin(instance)
		end
	end

	local function unbind()
		for _, connection in ipairs(state.connections) do
			connection:Disconnect()
		end
		table.clear(state.connections)
	end

	local function bind()
		unbind()
		local node = instance
		while node and node ~= game do
			if node:IsA("GuiObject") then
				table.insert(state.connections, node:GetPropertyChangedSignal("Visible"):Connect(sync))
			elseif node:IsA("LayerCollector") then
				table.insert(state.connections, node:GetPropertyChangedSignal("Enabled"):Connect(sync))
				break
			end
			node = node.Parent
		end
	end

	bind()
	state.ancestry = instance.AncestryChanged:Connect(bind)
	state.destroying = instance.Destroying:Connect(function()
		TweenUtil.StopSpin(instance)
	end)
	sync()
end

function TweenUtil.SetSpinWanted(instance, wanted)
	local data = spinHandles[instance]
	if not data then
		return false
	end
	data.wanted = wanted
	if wanted then
		if spinOnScreen(instance) then
			TweenUtil.ResumeSpin(instance)
		end
	else
		TweenUtil.PauseSpin(instance)
	end
	return true
end

function TweenUtil.UngateSpin(instance)
	local state = spinGates[instance]
	if not state then
		return
	end
	for _, connection in ipairs(state.connections) do
		connection:Disconnect()
	end
	table.clear(state.connections)
	if state.ancestry then
		state.ancestry:Disconnect()
		state.ancestry = nil
	end
	if state.destroying then
		state.destroying:Disconnect()
		state.destroying = nil
	end
	spinGates[instance] = nil
end

function TweenUtil.RestartSpins()
	local snapshot = {}
	for instance, data in pairs(spinHandles) do
		table.insert(snapshot, { instance = instance, data = data })
	end
	for _, entry in ipairs(snapshot) do
		local instance = entry.instance
		local data = entry.data
		if instance and instance.Parent and data.properties then
			if data.paused then
				data.handle = nil
			else
				TweenUtil.StartSpin(instance, data.properties, data.preset)
			end
		end
	end
end

function TweenUtil.SetSpinsEnabled(enabled)
	TweenUtil.SpinsEnabled = enabled
	if enabled then
		TweenUtil.RestartSpins()
		return
	end
	local snapshot = {}
	for instance, data in pairs(spinHandles) do
		table.insert(snapshot, { instance = instance, data = data })
	end
	for _, entry in ipairs(snapshot) do
		local instance = entry.instance
		local data = entry.data
		if data.handle then
			TweenUtil.Cancel(data.handle)
			data.handle = nil
		end
		if instance and instance.Parent then
			for prop in pairs(data.properties) do
				pcall(function()
					instance[prop] = 0
				end)
			end
		end
	end
end

return TweenUtil
