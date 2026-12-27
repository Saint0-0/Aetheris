--[[
	Aetheris/Core/Authorization.luau

	Pure lock-source tree behind Lockable and premium marks. An item is locked
	when its own node or any ancestor node (tab, page, section) carries a lock
	source. Listeners fire when the effective lock or reason changes, which
	lets the UI sweep active interactions on lock changes. No Roblox instances,
	so Lune can test it directly.

	Client-side locks are presentation only: the client owns this table and can
	remove or change any source. Never treat them as server-authoritative.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Authorization = {}

local silentDepth = 0

local function cleanSource(source)
	local text = tostring(source or "manual")
	if text == "" then
		return "manual"
	end
	return text
end

local function cleanReason(reason)
	if type(reason) == "string" and reason ~= "" then
		return reason
	end
	return nil
end

local Node = {}
Node.__index = Node

local function ownManualReason(node)
	local entry = node._entries.manual
	return entry and entry.reason or nil
end

local function ownOtherReason(node)
	for _, source in ipairs(node._order) do
		if source ~= "manual" then
			local entry = node._entries[source]
			if entry and entry.reason then
				return entry.reason
			end
		end
	end
	return nil
end

local function chainOf(node)
	local chain = {}
	local current = node
	while current do
		chain[#chain + 1] = current
		current = current._parent
	end
	return chain
end

local function effectiveLocked(node)
	if not node then
		return false
	end
	local current = node
	while current do
		if #current._order > 0 then
			return true
		end
		current = current._parent
	end
	return false
end

local function effectiveReason(node)
	if not node then
		return nil
	end
	local chain = chainOf(node)
	-- Explicit manual reasons win; then any other active source reason.
	for _, item in ipairs(chain) do
		local reason = ownManualReason(item)
		if reason then
			return reason
		end
	end
	for _, item in ipairs(chain) do
		local reason = ownOtherReason(item)
		if reason then
			return reason
		end
	end
	return nil
end

local function effectiveSources(node)
	local sources = {}
	for _, item in ipairs(chainOf(node)) do
		for _, source in ipairs(item._order) do
			table.insert(sources, source)
		end
	end
	return sources
end

local function coveredByAncestor(node)
	local current = node and node._parent
	while current do
		if current._coversDescendants and effectiveLocked(current) then
			return true
		end
		current = current._parent
	end
	return false
end

local function descendants(root, out)
	out = out or {}
	out[#out + 1] = root
	for _, child in ipairs(root._children) do
		descendants(child, out)
	end
	return out
end

local function notifyChanged(root)
	for _, node in ipairs(descendants(root)) do
		local locked = effectiveLocked(node)
		local reason = effectiveReason(node)
		local covered = coveredByAncestor(node)
		if node._lastLocked ~= locked or node._lastReason ~= reason or node._lastCovered ~= covered then
			node._lastLocked = locked
			node._lastReason = reason
			node._lastCovered = covered
			local listeners = table.clone(node._listeners)
			for _, listener in ipairs(listeners) do
				if node._listeners[listener.id] == listener then
					pcall(listener.fn, node, locked, reason)
				end
			end
		end
	end
end

local function detach(node)
	local parent = node._parent
	if not parent then
		return
	end
	node._parent = nil
	for index, child in ipairs(parent._children) do
		if child == node then
			table.remove(parent._children, index)
			break
		end
	end
end

function Authorization.NewNode(parent)
	local node = setmetatable({
		_parent = nil,
		_children = {},
		_entries = {},
		_order = {},
		_listeners = {},
		_nextListener = 0,
		_lastLocked = false,
		_lastReason = nil,
		_lastCovered = false,
		_coversDescendants = false,
	}, Node)
	if parent then
		node:SetParent(parent)
	end
	return node
end

function Node:Parent()
	return self._parent
end

function Node:SetParent(parent)
	if parent == self then
		return self
	end
	local current = parent
	while current do
		if current == self then
			return self
		end
		current = current._parent
	end
	local beforeLocked = effectiveLocked(self)
	local beforeReason = effectiveReason(self)
	local beforeCovered = coveredByAncestor(self)
	detach(self)
	if parent then
		parent._children[#parent._children + 1] = self
		self._parent = parent
	end
	if
		effectiveLocked(self) ~= beforeLocked
		or effectiveReason(self) ~= beforeReason
		or coveredByAncestor(self) ~= beforeCovered
	then
		notifyChanged(self)
	end
	return self
end

function Node:SetSource(source, locked, reason)
	source = cleanSource(source)
	local beforeLocked = effectiveLocked(self)
	local beforeReason = effectiveReason(self)
	local beforeCovered = coveredByAncestor(self)
	if locked then
		if self._entries[source] == nil then
			self._order[#self._order + 1] = source
		end
		self._entries[source] = { reason = cleanReason(reason) }
	else
		if self._entries[source] == nil then
			return false
		end
		self._entries[source] = nil
		for index, name in ipairs(self._order) do
			if name == source then
				table.remove(self._order, index)
				break
			end
		end
	end
	local changed = effectiveLocked(self) ~= beforeLocked
		or effectiveReason(self) ~= beforeReason
		or coveredByAncestor(self) ~= beforeCovered
	if changed then
		notifyChanged(self)
	end
	return changed
end

-- Marks this node as painting one lock scrim that also covers descendants.
function Node:SetCoversDescendants(enabled)
	enabled = enabled == true
	if self._coversDescendants == enabled then
		return self
	end
	self._coversDescendants = enabled
	notifyChanged(self)
	return self
end

function Node:Covered()
	return coveredByAncestor(self)
end

function Node:Lock(reason)
	return self:SetSource("manual", true, reason)
end

function Node:Unlock()
	return self:SetSource("manual", false)
end

function Node:HasSource(source)
	return self._entries[cleanSource(source)] ~= nil
end

function Node:Sources()
	return table.clone(self._order)
end

function Node:EffectiveSources()
	return effectiveSources(self)
end

function Node:IsLocked()
	return effectiveLocked(self)
end

function Node:Reason()
	return effectiveReason(self)
end

-- Listener signature: fn(node, locked, reason). Returns a disconnect function.
function Node:AddListener(fn)
	if type(fn) ~= "function" then
		return function() end
	end
	self._nextListener += 1
	local listener = { id = self._nextListener, fn = fn }
	self._listeners[listener.id] = listener
	function listener.disconnect()
		if self._listeners[listener.id] == listener then
			self._listeners[listener.id] = nil
		end
	end
	return listener.disconnect
end

function Node:Destroy()
	detach(self)
	for _, listener in pairs(self._listeners) do
		listener.disconnect()
	end
	table.clear(self._listeners)
	local children = table.clone(self._children)
	for _, child in ipairs(children) do
		child:SetParent(nil)
	end
	table.clear(self._children)
end

function Authorization.Snapshot(node)
	return {
		locked = effectiveLocked(node),
		reason = effectiveReason(node),
		sources = effectiveSources(node),
		covered = coveredByAncestor(node),
	}
end

-- Records the current effective state as the last notified baseline without
-- firing listeners; used when a node is first attached.
function Authorization.SyncBaseline(node)
	if not node then
		return
	end
	node._lastLocked = effectiveLocked(node)
	node._lastReason = effectiveReason(node)
	node._lastCovered = coveredByAncestor(node)
end

function Authorization.IsSilent()
	return silentDepth > 0
end

function Authorization.BeginSilent()
	silentDepth += 1
end

function Authorization.EndSilent()
	if silentDepth > 0 then
		silentDepth -= 1
	end
end

-- Runs fn with user callbacks and lock rejection suppressed so config loads and
-- constructor-time setup can update state without firing callbacks.
function Authorization.Silent(fn, ...)
	silentDepth += 1
	local results = table.pack(pcall(fn, ...))
	silentDepth -= 1
	if not results[1] then
		error(results[2], 0)
	end
	return table.unpack(results, 2, results.n)
end

return Authorization
