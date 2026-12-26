--[[
	Aetheris/Themes/ThemeManager.luau

	Resolves and applies themes, crossfading colors and restarting spins. Live
	colors are mirrored as attributes so handlers never read stale data.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeDefinitions = require("./ThemeDefinitions")
local Tween = require("../Utils/Tween")
local ActiveTheme = require("./ActiveTheme")
local PageFade = require("../Utils/PageFade")
local UUID = require("../Utils/UUID")

local ThemeManager = {}

ThemeManager.ColorFadeTime = 0.6

ThemeManager.DefaultTheme = "Basalt"

ThemeManager._components = setmetatable({}, { __mode = "k" })

function ThemeManager.Register(root, component)
	if not (root and component) then
		return
	end
	local hadEntry = ThemeManager._components[root] ~= nil
	ThemeManager._components[root] = component
	if not hadEntry and typeof(root) == "Instance" then
		root.Destroying:Connect(function()
			ThemeManager._components[root] = nil
		end)
	end
end

function ThemeManager.Unregister(root)
	if root then
		ThemeManager._components[root] = nil
	end
end

local overrideCount = 0
local overrideProps = setmetatable({}, { __mode = "k" })

function ThemeManager.SetColorOverride(instance, property, color)
	if not instance or not property then
		return
	end
	local attr = UUID.Static("ThemeOverride_" .. property)
	local had = instance:GetAttribute(attr) ~= nil
	if color then
		instance:SetAttribute(attr, color)
		instance[property] = color
		local props = overrideProps[instance]
		if not props then
			props = {}
			overrideProps[instance] = props
		end
		props[property] = true
		if not had then
			overrideCount += 1
		end
	else
		instance:SetAttribute(attr, nil)
		local props = overrideProps[instance]
		if props then
			props[property] = nil
			if next(props) == nil then
				overrideProps[instance] = nil
			end
		end
		if had then
			overrideCount -= 1
		end
	end
end

ThemeManager.THEME_KEYS = {
	"WindowColor",
	"WindowTransparency",
	"WindowControlColor",
	"ContentBackgroundColor",
	"ContentBackgroundTransparency",
	"MainframeShadowColor",
	"SidebarColor",
	"SidebarTransparency",
	"ComponentBackgroundColor",
	"ComponentBackgroundTransparency",
	"InputBackgroundColor",
	"InputBackgroundTransparency",
	"ComponentShadowColor",
	"StrokeColor",
	"StrokeTransparency",
	"PrimaryColor",
	"SecondaryColor",
	"TertiaryColor",
	"Undercolor",
	"AccentColor",
	"ContrastColor",
	"PrimaryTextColor",
	"PrimaryTextTransparency",
	"SecondaryTextColor",
	"SecondaryTextTransparency",
	"TitleTextColor",
	"InactiveTabTextColor",
	"InactiveTabIconColor",
	"ActiveTabTextColor",
	"ActiveTabIconColor",
	"ActiveTabTextTransparency",
	"InactiveTabTextTransparency",
	"ActiveTabIconTransparency",
	"InactiveTabIconTransparency",
	"ActiveTabButtonColor",
	"ActiveTabButtonTransparency",
	"InactiveTabButtonColor",
	"InactiveTabButtonTransparency",
	"SectionBackgroundColor",
	"SectionBackgroundTransparency",
	"SectionStrokeColor",
	"SectionStrokeTransparency",
	"SectionDividerColor",
	"SectionDividerTransparency",
	"SearchBarBackgroundColor",
	"SearchBarBackgroundTransparency",
	"PopupBackgroundColor",
	"PopupBackgroundTransparency",
	"PopupNeutralColor",
	"PopupShadowColor",
	"PopupTextColor",
	"PopupTextTransparency",
	"NotificationBackgroundColor",
	"NotificationBackgroundTransparency",
	"NotificationShadowColor",
	"NotificationStrokeColor",
	"NotificationStrokeTransparency",
	"NotificationHeaderColor",
	"NotificationHeaderTransparency",
	"NotificationTextColor",
	"NotificationTextTransparency",
	"NotificationDividerColor",
	"NotificationDividerTransparency",
	"NotificationDismissColor",
	"NotificationActionButtonColor",
	"NotificationActionButtonTextColor",
	"NotificationAlertAccent",
	"NotificationErrorAccent",
	"NotificationVariableAccent",
	"NotificationAlertAurora",
	"NotificationErrorAurora",
}

local THEME_KEY_SET = {}
for _, k in ipairs(ThemeManager.THEME_KEYS) do
	THEME_KEY_SET[k] = true
end

ThemeManager.strict = false

local bindings = {}
local bindingIndex = setmetatable({}, { __mode = "k" })
local droppedCount = 0
local COMPACT_THRESHOLD = 256

local function dropEntry(entry)
	if not entry or entry.dropped then
		return
	end
	entry.dropped = true
	entry.instance = nil
	droppedCount += 1
end

local function compactBindings()
	local w = 1
	for i = 1, #bindings do
		local e = bindings[i]
		if not e.dropped and e.instance then
			bindings[w] = e
			w = w + 1
		end
	end
	for i = w, #bindings do
		bindings[i] = nil
	end
	droppedCount = 0
end

local tweenInfoCache = {}
local function TweenInfoCache(duration)
	local info = tweenInfoCache[duration]
	if not info then
		info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		tweenInfoCache[duration] = info
	end
	return info
end

local function applyEntry(entry, theme, animate)
	local inst = entry.instance
	if not inst or entry.dropped or entry.disabled then
		return
	end
	if inst:GetAttribute(entry.overrideAttr) ~= nil then
		return
	end
	local value
	if entry.literal ~= nil then
		value = entry.literal
	else
		value = theme[entry.themeKey]
	end
	if value == nil then
		return
	end
	if entry.opts.transform then
		value = entry.opts.transform(value)
	end
	if entry.opts.live or entry.kind == "color" or entry.kind == "number" then
		inst:SetAttribute(entry.liveAttr, value)
	end
	if animate and not entry.opts.instant and (entry.kind == "color" or entry.kind == "number") then
		-- A stale theme tween would keep pulling the property back; cancel it before comparing.
		Tween.CancelTaggedProperty(inst, entry.property, "Theme")
		if inst[entry.property] == value then
			return
		end
		local info = entry.tweenInfo or TweenInfoCache(entry.opts.duration or ThemeManager.ColorFadeTime)
		Tween.Play(inst, info, { [entry.property] = value }, true, "Theme")
	else
		Tween.CancelProperty(inst, entry.property)
		if inst[entry.property] == value then
			return
		end
		inst[entry.property] = value
	end
end

local function noopHandle()
	local function noop() end
	return {
		SetKey = noop,
		SetState = noop,
		SetEnabled = noop,
		Destroy = noop,
	}
end

local function makeHandle(entry)
	local handle = {}
	function handle:SetKey(key, instant)
		if ThemeManager.strict and not THEME_KEY_SET[key] then
			error("[ThemeManager] SetKey: unknown theme key '" .. tostring(key) .. "'", 2)
		end
		entry.themeKey = key
		entry.stateName = nil
		local theme = ActiveTheme.theme
		if theme then
			applyEntry(entry, theme, instant ~= true)
		end
	end
	function handle:SetState(name, instant)
		local map = entry.stateMap
		if not map then
			return
		end
		local spec = map[name]
		if spec == nil then
			error("[ThemeManager] SetState: no state '" .. tostring(name) .. "' on this binding", 2)
		end
		if type(spec) == "table" then
			entry.literal = spec.value
			entry.themeKey = nil
		else
			if ThemeManager.strict and not THEME_KEY_SET[spec] then
				error("[ThemeManager] SetState: unknown theme key '" .. tostring(spec) .. "'", 2)
			end
			entry.literal = nil
			entry.themeKey = spec
		end
		entry.stateName = name
		local theme = ActiveTheme.theme
		if theme then
			applyEntry(entry, theme, instant ~= true)
		end
	end
	function handle:SetEnabled(on)
		entry.disabled = not on
		if on then
			local theme = ActiveTheme.theme
			if theme then
				applyEntry(entry, theme, false)
			end
		elseif entry.instance then
			entry.instance:SetAttribute(entry.liveAttr, nil)
		end
	end
	function handle:Destroy()
		local inst = entry.instance
		if inst then
			local byProp = bindingIndex[inst]
			if byProp and byProp[entry.property] == entry then
				byProp[entry.property] = nil
			end
		end
		dropEntry(entry)
	end
	return handle
end

local function bind(instance, property, themeKey, kind, opts)
	opts = opts or {}

	if instance == nil then
		return noopHandle()
	end
	local canRead, initialValue = pcall(function()
		return instance[property]
	end)
	if not canRead then
		warn("[ThemeManager] Bind: invalid property '" .. tostring(property) .. "' on " .. tostring(instance))
		return noopHandle()
	end
	if kind == "color" and typeof(initialValue) ~= "Color3" then
		warn(
			"[ThemeManager] Bind: property '"
				.. tostring(property)
				.. "' on "
				.. tostring(instance)
				.. " is not a Color3"
		)
		return noopHandle()
	end
	if kind == "number" and type(initialValue) ~= "number" then
		warn(
			"[ThemeManager] Bind: property '"
				.. tostring(property)
				.. "' on "
				.. tostring(instance)
				.. " is not a number"
		)
		return noopHandle()
	end

	if droppedCount >= COMPACT_THRESHOLD then
		compactBindings()
	end

	local stateMap = nil
	local initialStateName = nil
	local initialKey = themeKey
	local initialLiteral = nil
	if type(themeKey) == "table" then
		stateMap = themeKey
		initialStateName = opts.state or next(stateMap)
		if initialStateName == nil then
			error("[ThemeManager] Bind: empty state map for property '" .. tostring(property) .. "'", 3)
		end
		initialKey = stateMap[initialStateName]
		if initialKey == nil then
			error("[ThemeManager] Bind: state '" .. tostring(initialStateName) .. "' not in state map", 3)
		end
		if type(initialKey) == "table" then
			initialLiteral = initialKey.value
			initialKey = nil
		end
		if ThemeManager.strict then
			for stateName, k in pairs(stateMap) do
				if type(k) ~= "table" and not THEME_KEY_SET[k] then
					error(
						"[ThemeManager] Bind: unknown theme key '"
							.. tostring(k)
							.. "' for state '"
							.. tostring(stateName)
							.. "'",
						3
					)
				end
			end
		end
	elseif ThemeManager.strict and not THEME_KEY_SET[initialKey] then
		error("[ThemeManager] Bind: unknown theme key '" .. tostring(initialKey) .. "'", 3)
	end

	local byProp = bindingIndex[instance]
	if not byProp then
		byProp = {}
		bindingIndex[instance] = byProp
		instance.Destroying:Connect(function()
			local props = bindingIndex[instance]
			if props then
				for _, e in pairs(props) do
					dropEntry(e)
				end
				bindingIndex[instance] = nil
			end
		end)
	end
	local old = byProp[property]
	if old then
		dropEntry(old)
	end
	local entry = {
		instance = instance,
		property = property,
		themeKey = initialKey,
		literal = initialLiteral,
		stateMap = stateMap,
		stateName = initialStateName,
		kind = kind,
		opts = opts,
		overrideAttr = UUID.Static("ThemeOverride_" .. property),
		liveAttr = UUID.Static("ThemeLive_" .. property),
		tweenInfo = (kind == "color" or kind == "number") and TweenInfoCache(
			opts.duration or ThemeManager.ColorFadeTime
		) or nil,
	}
	byProp[property] = entry
	bindings[#bindings + 1] = entry
	local theme = ActiveTheme.theme
	if theme then
		applyEntry(entry, theme, false)
	end
	return makeHandle(entry)
end

function ThemeManager.BindColor(instance, property, themeKey, opts)
	return bind(instance, property, themeKey, "color", opts)
end

function ThemeManager.BindTransparency(instance, property, themeKey, opts)
	return bind(instance, property, themeKey, "number", opts)
end

function ThemeManager.Bind(instance, property, themeKey, opts)
	if instance == nil then
		return noopHandle()
	end
	local canRead, propertyType = pcall(function()
		return typeof(instance[property])
	end)
	if not canRead then
		warn("[ThemeManager] Bind: invalid property '" .. tostring(property) .. "' on " .. tostring(instance))
		return noopHandle()
	end
	local kind = "value"
	if propertyType == "Color3" then
		kind = "color"
	elseif propertyType == "number" then
		kind = "number"
	end
	return bind(instance, property, themeKey, kind, opts)
end

function ThemeManager.Unbind(instance, property)
	local byProp = bindingIndex[instance]
	if byProp and byProp[property] then
		local entry = byProp[property]
		dropEntry(entry)
		instance:SetAttribute(entry.liveAttr, nil)
		byProp[property] = nil
	end
end

function ThemeManager.UnbindInstance(instance)
	local props = bindingIndex[instance]
	if props then
		for _, entry in pairs(props) do
			dropEntry(entry)
			instance:SetAttribute(entry.liveAttr, nil)
		end
		table.clear(props)
	end
end

function ThemeManager.GetDebugStats()
	local live = 0
	for index = 1, #bindings do
		local entry = bindings[index]
		if not entry.dropped and entry.instance then
			live += 1
		end
	end
	return {
		Bindings = #bindings,
		Live = live,
		Dropped = droppedCount,
		Threshold = COMPACT_THRESHOLD,
	}
end

function ThemeManager.GetCurrent()
	return ActiveTheme.theme or ThemeManager.GetTheme(ThemeManager.DefaultTheme)
end

function ThemeManager.Get(themeKey)
	return ThemeManager.GetCurrent()[themeKey]
end

local themeAppliedCallbacks = {}

function ThemeManager.OnThemeApplied(fn, ownerInstance)
	local entry = { fn = fn, owner = ownerInstance, active = true }
	themeAppliedCallbacks[#themeAppliedCallbacks + 1] = entry
	local function remove()
		if not entry.active then
			return
		end
		entry.active = false
		if entry.destroyingConn then
			entry.destroyingConn:Disconnect()
			entry.destroyingConn = nil
		end
		for i, e in ipairs(themeAppliedCallbacks) do
			if e == entry then
				table.remove(themeAppliedCallbacks, i)
				break
			end
		end
	end
	entry.remove = remove
	if ownerInstance and typeof(ownerInstance) == "Instance" then
		entry.destroyingConn = ownerInstance.Destroying:Connect(remove)
	end
	return remove
end

local COLOR_PROPS = { "BackgroundColor3", "TextColor3", "ImageColor3" }
local COLOR_PROP_ATTRS = {}
for _, p in ipairs(COLOR_PROPS) do
	COLOR_PROP_ATTRS[p] = UUID.Static("ThemeOverride_" .. p)
end
local STROKE_OVERRIDE_ATTR = UUID.Static("ThemeOverride_Color")

local function overrideAttrFor(property)
	if property == "Color" then
		return STROKE_OVERRIDE_ATTR
	end
	return COLOR_PROP_ATTRS[property] or UUID.Static("ThemeOverride_" .. property)
end

local themeMemo = {}

function ThemeManager.GetTheme(themeInput)
	if themeInput == "Default" then
		themeInput = ThemeManager.DefaultTheme
	end
	local key
	if type(themeInput) == "string" then
		key = themeInput
	elseif themeInput == nil then
		key = ThemeManager.DefaultTheme
	end

	if key then
		local cached = themeMemo[key]
		if cached then
			return cached
		end
	end

	local themeTable
	if type(themeInput) == "string" then
		themeTable = ThemeDefinitions[themeInput]
		if not themeTable then
			warn("[ThemeManager] Theme '" .. tostring(themeInput) .. "' not found, using Base")
			themeTable = ThemeDefinitions.Base
		end
	elseif type(themeInput) == "table" then
		themeTable = themeInput
	else
		themeTable = ThemeDefinitions.Base
	end
	if type(themeTable) ~= "table" then
		warn("[ThemeManager] Theme '" .. tostring(themeInput) .. "' is not a theme table, using Base")
		themeTable = ThemeDefinitions.Base
	end

	local theme = {}
	for k, v in pairs(ThemeDefinitions.Base) do
		local value = themeTable[k]
		if value ~= nil then
			theme[k] = value
		else
			theme[k] = v
		end
	end
	for k, v in pairs(themeTable) do
		if k ~= "Name" and theme[k] == nil then
			theme[k] = v
		end
	end
	theme.Name = themeTable.Name or key or "Base"
	if theme.ContrastColor == nil then
		theme.ContrastColor = ThemeDefinitions.DeriveContrastColor(theme.AccentColor or theme.PrimaryColor)
	end

	if key then
		themeMemo[key] = theme
	end
	return theme
end

function ThemeManager.RegisterTheme(name, themeTable)
	ThemeDefinitions[name] = themeTable
	themeMemo[name] = nil
end

function ThemeManager.UnregisterTheme(name)
	ThemeDefinitions[name] = nil
	themeMemo[name] = nil
end

function ThemeManager.SyncTheme(target, theme)
	if not target then
		return
	end
	target._theme = theme
	if target.Tabs then
		for _, tab in ipairs(target.Tabs) do
			tab._theme = theme
		end
	end
end

local function isHidden(inst)
	local node = inst
	while node and node ~= game do
		if node:GetAttribute(UUID.Static("FadeHidden")) == true then
			return true
		end
		if node:IsA("CanvasGroup") then
			if (node.GroupTransparency or 0) >= 1 then
				return true
			end
		elseif node:IsA("GuiObject") and not node.Visible then
			return true
		end
		node = node.Parent
	end
	return false
end

function ThemeManager.ApplyTheme(window, themeInput)
	local theme = ThemeManager.GetTheme(themeInput)

	ActiveTheme.theme = theme
	ActiveTheme.name = (type(themeInput) == "string") and themeInput or nil

	-- Cancel only theme-tagged fades; hover and page tweens keep running.
	Tween.CancelTaggedUnder(window.Base, "Theme")

	window._theme = theme

	ThemeManager.SyncTheme(window.TabGroup, theme)
	ThemeManager.SyncTheme(window.SettingsTabGroup, theme)

	if window.ApplyTheme then
		pcall(function()
			window:ApplyTheme(theme)
		end)
	end

	for root, comp in pairs(ThemeManager._components) do
		if root and root.Parent and root:IsDescendantOf(window.Base) then
			if comp.ApplyTheme then
				pcall(function()
					comp:ApplyTheme(theme)
				end)
			end
		end
	end

	if overrideCount > 0 then
		for inst, props in pairs(overrideProps) do
			if inst.Parent then
				for p in pairs(props) do
					local v = inst:GetAttribute(overrideAttrFor(p))
					if typeof(v) == "Color3" then
						pcall(function()
							inst[p] = v
						end)
					end
				end
			end
		end
	end

	if droppedCount >= COMPACT_THRESHOLD then
		compactBindings()
	end
	local scopeRoot = window.Base
	local hiddenCache = {}
	local function shouldAnimate(inst, entry)
		if entry.opts.instant or (entry.kind ~= "color" and entry.kind ~= "number") then
			return false
		end
		local cached = hiddenCache[inst]
		if cached == nil then
			cached = isHidden(inst)
			hiddenCache[inst] = cached
		end
		return not cached
	end
	for _, entry in ipairs(bindings) do
		local inst = entry.instance
		if inst and (entry.scopeRoot == scopeRoot or inst == scopeRoot or inst:IsDescendantOf(scopeRoot)) then
			entry.scopeRoot = scopeRoot
			local ok, err = pcall(function()
				applyEntry(entry, theme, shouldAnimate(inst, entry))
			end)
			if not ok then
				warn("[ThemeManager] theme bind failed for " .. tostring(inst) .. ": " .. tostring(err))
			end
		end
	end

	if PageFade.InvalidateDecorationBases then
		PageFade.InvalidateDecorationBases()
	end
	-- A theme writes transparency instantly while a root is hidden, so re-hide it.
	if PageFade.ReassertHidden then
		PageFade.ReassertHidden()
	end

	for i = #themeAppliedCallbacks, 1, -1 do
		local entry = themeAppliedCallbacks[i]
		if not entry.active then
			table.remove(themeAppliedCallbacks, i)
		elseif entry.owner and (not entry.owner.Parent or not entry.owner:IsDescendantOf(game)) then
			entry.remove()
		end
	end
	local callbacks = {}
	for i = 1, #themeAppliedCallbacks do
		callbacks[i] = themeAppliedCallbacks[i]
	end
	for i = 1, #callbacks do
		local entry = callbacks[i]
		if entry.active then
			local ok, err = pcall(entry.fn, theme)
			if not ok then
				warn("[ThemeManager] OnThemeApplied callback failed: " .. tostring(err))
			end
		end
	end
end

function ThemeManager.UpdateTheme(window, newTheme)
	ThemeManager.ApplyTheme(window, newTheme)
end

return ThemeManager
