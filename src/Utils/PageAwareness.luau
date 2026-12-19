--[[
	Aetheris/Utils/PageAwareness.luau

	Tracks which page is currently visible so components can react when their
	page is shown or hidden. A singleton registry for a single window.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local PageAwareness = {}

local attachedWindow = nil
local entries = {}
local nextToken = 0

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

-- OnActive restores; OnSleep and OnWake never gate, so loops always stop.
local function fire(entry, active, instant)
	if active then
		if entry.OnWake then
			pcall(entry.OnWake)
		end
		if entry.OnActive then
			pcall(entry.OnActive, instant)
		end
	else
		if entry.OnSleep then
			pcall(entry.OnSleep, instant)
		end
		if entry.OnInactive then
			pcall(entry.OnInactive, instant)
		end
	end
end

function PageAwareness.Attach(win)
	attachedWindow = win
end

function PageAwareness.Detach()
	attachedWindow = nil
	local snapshot = {}
	for _, entry in pairs(entries) do
		snapshot[#snapshot + 1] = entry.token
	end
	for _, token in ipairs(snapshot) do
		PageAwareness.Unregister(token)
	end
	table.clear(entries)
	nextToken = 0
end

function PageAwareness.Refresh(instant)
	if not attachedWindow then
		return
	end
	instant = instant == true
	local page = currentActivePage()
	local snapshot = {}
	for _, entry in pairs(entries) do
		snapshot[#snapshot + 1] = entry
	end
	for _, entry in ipairs(snapshot) do
		if entries[entry.token] then
			local now = isActiveIn(entry.root, page)
			if now ~= entry.active then
				entry.active = now
				fire(entry, now, instant)
			end
		end
	end
end

-- Flips only entries inside one incoming or outgoing page scope.
function PageAwareness.SetActiveIn(scope, active, instant)
	if not scope then
		return
	end
	active = active == true
	instant = instant == true
	local snapshot = {}
	for _, entry in pairs(entries) do
		if entry.root == scope or entry.root:IsDescendantOf(scope) then
			snapshot[#snapshot + 1] = entry
		end
	end
	for _, entry in ipairs(snapshot) do
		if entries[entry.token] and entry.active ~= active then
			entry.active = active
			fire(entry, active, instant)
		end
	end
end

local refreshQueued = false
local queuedInstant = false
function PageAwareness.QueueRefresh(instant)
	queuedInstant = queuedInstant or instant == true
	if refreshQueued then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		local runInstant = queuedInstant
		queuedInstant = false
		PageAwareness.Refresh(runInstant)
	end)
end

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
	if entry.active then
		fire(entry, true, true)
	elseif entry.OnInactive or entry.OnSleep then
		fire(entry, false, true)
	end
	return token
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
