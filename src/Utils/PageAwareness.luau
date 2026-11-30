--[[
	Aetheris/Utils/PageAwareness.luau

	Tracks which page is currently visible so components can react when their
	page is shown or hidden. A singleton registry for a single window.

	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local SettingsStore = require("../Core/Settings/SettingsStore")

local PageAwareness = {}

local attachedWindow = nil
local entries = {}
local nextToken = 0

-- Reads window fields directly so it works during construction.
local function currentActivePage()
	local win = attachedWindow
	if not win then
		return nil
	end
	if win._minimized then
		return nil
	end
	if win.SettingsPages and win.SettingsPages.Visible then
		local stab = win.SettingsTabGroup and win.SettingsTabGroup.ActiveTab
		return stab and stab.Page or nil
	end
	local tab = win.TabGroup and win.TabGroup.ActiveTab
	return tab and tab.ContentScroller or nil
end

local function isActiveIn(root, page)
	if not root or not root.Parent or not page then
		return false
	end
	return root == page or root:IsDescendantOf(page)
end

local function isActiveRoot(root)
	return isActiveIn(root, currentActivePage())
end

-- OnActive always restores; OnInactive is gated by a settings key. OnSleep and
-- OnWake are performance hooks and are never gated, so loops always stop.
local function fire(entry, active, instant)
	if active then
		if entry.OnWake then
			pcall(entry.OnWake)
		end
		if entry.OnActive then
			pcall(entry.OnActive)
		end
	else
		if entry.OnSleep then
			pcall(entry.OnSleep, instant)
		end
		if entry.OnInactive then
			local allowed = true
			if entry.Gate then
				allowed = SettingsStore.Get(entry.Gate) ~= false
			end
			if allowed then
				pcall(entry.OnInactive, instant)
			end
		end
	end
end

function PageAwareness.Attach(win)
	attachedWindow = win
end

function PageAwareness.Detach()
	attachedWindow = nil
	for token in pairs(entries) do
		PageAwareness.Unregister(token)
	end
	table.clear(entries)
	nextToken = 0
end

function PageAwareness.Refresh()
	if not attachedWindow then
		return
	end
	-- One page lookup per pass: the old loop asked the window once per entry.
	local page = currentActivePage()
	-- Snapshot first: a handler may register or unregister as a side effect.
	local snapshot = {}
	for _, entry in pairs(entries) do
		table.insert(snapshot, entry)
	end
	for _, entry in ipairs(snapshot) do
		if entries[entry.token] then
			local now = isActiveIn(entry.root, page)
			if now ~= entry.active then
				entry.active = now
				fire(entry, now)
			end
		end
	end
end

-- Tab switches queue awareness so the page fade starts before the handler
-- tweens run; bursts of clicks collapse into one pass.
local refreshQueued = false
function PageAwareness.QueueRefresh()
	if refreshQueued then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		PageAwareness.Refresh()
	end)
end

-- Primes the entry so the first reveal has distance to cover; returns a token.
function PageAwareness.Register(root, handlers)
	if not root then
		return nil
	end
	handlers = handlers or {}
	nextToken += 1
	local token = nextToken
	local entry = {
		token = token,
		root = root,
		OnActive = handlers.OnActive,
		OnInactive = handlers.OnInactive,
		OnSleep = handlers.OnSleep,
		OnWake = handlers.OnWake,
		Gate = handlers.Gate,
		active = isActiveRoot(root),
	}
	entries[token] = entry
	if root.Destroying then
		local conn
		conn = root.Destroying:Connect(function()
			PageAwareness.Unregister(token)
			if conn then
				conn:Disconnect()
			end
		end)
		entry._conn = conn
	end
	if entry.OnInactive or entry.OnSleep then
		fire(entry, false, true)
	end
	if entry.active then
		-- Deferred restore so the pair reads as a tween-in.
		task.defer(function()
			local live = entries[token]
			if live and live.active then
				fire(live, true)
			end
		end)
	end
	return token
end

-- Re-applies gated handlers for off-page entries after a gate change.
function PageAwareness.ReapplyGates()
	local snapshot = {}
	for _, entry in pairs(entries) do
		if entry.Gate and not entry.active then
			table.insert(snapshot, entry)
		end
	end
	for _, entry in ipairs(snapshot) do
		if entries[entry.token] then
			if SettingsStore.Get(entry.Gate) ~= false then
				pcall(entry.OnInactive)
			else
				pcall(entry.OnActive)
			end
		end
	end
end

function PageAwareness.Unregister(token)
	local entry = entries[token]
	if not entry then
		return
	end
	entries[token] = nil
	if entry._conn then
		entry._conn:Disconnect()
		entry._conn = nil
	end
end

function PageAwareness.IsActive(root)
	return isActiveRoot(root)
end

return PageAwareness
