--[[
	Aetheris/Utils/Lockable.luau

	Shared Lock/Unlock/IsLocked surface for components and tabs. A locked item
	dims itself, covers pointer input with a scrim and rejects user callbacks;
	component code checks IsLocked before firing. This is a presentation
	convenience, never access control — the client owns every lock.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Authorization = require("../Core/Authorization")
local LayoutBatch = require("./LayoutBatch")
local ThemeManager = require("../Themes/ThemeManager")
local IconProvider = require("./IconProvider")
local Constants = require("../Constants")
local UUID = require("./UUID")

local Lockable = {}

local SCRIM_COLOR = Color3.fromRGB(8, 9, 12)
local SCRIM_TRANSPARENCY = 0.46
local OVERLAY_RADIUS_FALLBACK = UDim.new(0, 6)
local PILL_COLOR = Color3.fromRGB(20, 22, 28)
local PILL_TRANSPARENCY = 0.1
local PILL_HEIGHT = 22
local TEXT_COLOR = Color3.fromRGB(245, 245, 250)
local LOCK_ACCENT = Color3.fromRGB(255, 205, 110)
local OVERLAY_ZINDEX = 1000
local MAX_REASON = 28

local function shortReason(reason)
	if type(reason) ~= "string" then
		return "Locked"
	end
	reason = reason:match("^%s*(.-)%s*$") or ""
	if reason == "" then
		return "Locked"
	end
	if #reason > MAX_REASON then
		reason = reason:sub(1, MAX_REASON - 3) .. "..."
	end
	return reason
end

local function darkColor(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) < 0.5
end

-- Vertical glass sheen, same recipe as the notification shell.
local function stampGlassGradient(gradient, base)
	local bottom = if darkColor(base) then 0.82 else 0.94
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(bottom, bottom, bottom)),
	})
end

local function cornerRadiusOf(root)
	for _, child in ipairs(root:GetChildren()) do
		if child:IsA("UICorner") then
			return child.CornerRadius
		end
	end
	return OVERLAY_RADIUS_FALLBACK
end

local function newLockIcon(parent, size, center)
	local icon = Instance.new("ImageLabel")
	icon.Name = UUID.Static("LockIcon")
	icon.BorderSizePixel = 0
	icon.BackgroundTransparency = 1
	icon.Image = IconProvider.Get("lock") or ""
	icon.ImageColor3 = LOCK_ACCENT
	icon.ZIndex = OVERLAY_ZINDEX + 1
	if center then
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
	else
		icon.AnchorPoint = Vector2.new(1, 0.5)
		icon.Position = UDim2.new(1, -8, 0.5, 0)
	end
	icon.Size = UDim2.fromOffset(size, size)
	icon.Parent = parent
	return icon
end

local function buildBadge(me, overlay, centered)
	local badge = Instance.new("Frame")
	badge.Name = UUID.Static("LockBadge")
	badge.BorderSizePixel = 0
	badge.BackgroundTransparency = 1
	if centered then
		badge.AnchorPoint = Vector2.new(0.5, 0.5)
		badge.Position = UDim2.fromScale(0.5, 0.5)
	else
		badge.AnchorPoint = Vector2.new(1, 0.5)
		badge.Position = UDim2.new(1, -8, 0.5, 0)
	end
	badge.Size = UDim2.fromOffset(0, PILL_HEIGHT)
	badge.Active = true
	badge.ZIndex = OVERLAY_ZINDEX + 1
	badge.Parent = overlay

	local shell = Instance.new("Frame")
	shell.Name = UUID.Static("LockBadgeShell")
	shell.BorderSizePixel = 0
	shell.Size = UDim2.fromScale(1, 1)
	shell.Position = UDim2.fromScale(0, 0)
	shell.ZIndex = OVERLAY_ZINDEX + 1
	shell.Parent = badge
	local shellCorner = Instance.new("UICorner")
	shellCorner.CornerRadius = UDim.new(1, 0)
	shellCorner.Parent = shell
	local shellGradient = Instance.new("UIGradient")
	shellGradient.Parent = shell

	local aura = Instance.new("Frame")
	aura.Name = UUID.Static("LockBadgeAura")
	aura.BorderSizePixel = 0
	aura.BackgroundColor3 = LOCK_ACCENT
	aura.BackgroundTransparency = 0
	aura.Size = UDim2.fromScale(1, 1)
	aura.Position = UDim2.fromScale(0, 0)
	aura.ZIndex = OVERLAY_ZINDEX + 2
	aura.Parent = badge
	local auraCorner = Instance.new("UICorner")
	auraCorner.CornerRadius = UDim.new(1, 0)
	auraCorner.Parent = aura
	local auraGradient = Instance.new("UIGradient")
	auraGradient.Rotation = 35
	auraGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.78),
		NumberSequenceKeypoint.new(0.25, 0.94),
		NumberSequenceKeypoint.new(0.55, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	auraGradient.Parent = aura

	local content = Instance.new("Frame")
	content.Name = UUID.Static("LockBadgeContent")
	content.BorderSizePixel = 0
	content.BackgroundTransparency = 1
	content.Size = UDim2.fromScale(0, 1)
	content.AutomaticSize = Enum.AutomaticSize.X
	content.ZIndex = OVERLAY_ZINDEX + 3
	content.Parent = badge

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = content
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 5)
	layout.Parent = content

	local icon = Instance.new("ImageLabel")
	icon.Name = UUID.Static("LockIcon")
	icon.BorderSizePixel = 0
	icon.BackgroundTransparency = 1
	icon.Image = IconProvider.Get("lock") or ""
	icon.ImageColor3 = LOCK_ACCENT
	icon.LayoutOrder = 1
	icon.Size = UDim2.fromOffset(12, 12)
	icon.ZIndex = OVERLAY_ZINDEX + 3
	icon.Parent = content

	local label = Instance.new("TextLabel")
	label.Name = UUID.Static("LockLabel")
	label.BorderSizePixel = 0
	label.BackgroundTransparency = 1
	label.Text = "Locked"
	label.FontFace = Constants.Font(Enum.FontWeight.Medium)
	label.TextSize = 11
	label.TextColor3 = TEXT_COLOR
	label.TextTransparency = 0.05
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.LayoutOrder = 2
	label.Size = UDim2.fromScale(0, 1)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.ZIndex = OVERLAY_ZINDEX + 3
	label.Parent = content

	local function applyTheme(t)
		t = t or ThemeManager.GetCurrent()
		local base = (t and (t.NotificationBackgroundColor or t.PopupBackgroundColor)) or PILL_COLOR
		shell.BackgroundColor3 = base
		shell.BackgroundTransparency = (t and t.NotificationBackgroundTransparency) or PILL_TRANSPARENCY
		stampGlassGradient(shellGradient, base)
	end
	applyTheme(ThemeManager.GetCurrent())
	ThemeManager.OnThemeApplied(function()
		applyTheme(ThemeManager.GetCurrent())
	end, badge)

	-- The wash is a full-size sibling, so AutomaticSize stays on the content
	-- frame and the outer badge tracks its measured width directly. The width
	-- comes from layout, so batch the read before writing the badge size.
	local lastWidth = 0
	local function measureWidth()
		if not badge.Parent then
			return nil
		end
		local width = math.ceil(content.AbsoluteSize.X)
		if width <= 0 or width == lastWidth then
			return nil
		end
		return width
	end
	local function applyWidth(width)
		if not badge.Parent or width == lastWidth then
			return
		end
		lastWidth = width
		badge.Size = UDim2.fromOffset(width, PILL_HEIGHT)
	end
	local function syncWidth()
		LayoutBatch.Enqueue(me, measureWidth, applyWidth)
	end
	content:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncWidth)

	me._lockBadge = badge
	me._lockLabel = label
	me._lockIcon = icon
	me._syncLockBadgeWidth = syncWidth
end

local function buildOverlay(me)
	local root = me._lockRoot
	if typeof(root) ~= "Instance" then
		return nil
	end
	local style = me._lockStyle or "component"

	local overlay = Instance.new("TextButton")
	overlay.Name = UUID.Static("LockOverlay")
	overlay.Text = ""
	overlay.AutoButtonColor = false
	overlay.BorderSizePixel = 0
	overlay.BackgroundColor3 = SCRIM_COLOR
	overlay.BackgroundTransparency = SCRIM_TRANSPARENCY
	overlay.Active = true
	overlay.Visible = false
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.Position = UDim2.fromScale(0, 0)
	overlay.ZIndex = OVERLAY_ZINDEX
	overlay.Parent = root
	me._lockOverlay = overlay

	local overlayCorner = Instance.new("UICorner")
	overlayCorner.CornerRadius = cornerRadiusOf(root)
	overlayCorner.Parent = overlay

	if style == "component" then
		buildBadge(me, overlay, false)
	elseif style == "section" then
		buildBadge(me, overlay, true)
	elseif style == "tab" then
		me._lockIcon = newLockIcon(overlay, 12, false)
	else
		me._lockIcon = newLockIcon(overlay, 14, true)
	end
	return overlay
end

local function refreshLock(me)
	local node = me._authNode
	if not node then
		return
	end
	local locked = node:IsLocked()
	local reason = node:Reason()
	local overlay = me._lockOverlay
	-- A locked section already paints one scrim over the whole card; child
	-- components still block input and callbacks but skip their own badge.
	if locked and not node:Covered() then
		local root = me._lockRoot
		if root and root.Parent then
			if overlay and overlay.Parent ~= root then
				overlay = nil
				me._lockOverlay = nil
			end
			if not overlay then
				overlay = buildOverlay(me)
			end
			if overlay then
				overlay.Visible = true
				if me._lockLabel then
					me._lockLabel.Text = shortReason(reason)
				end
				if me._syncLockBadgeWidth then
					me._syncLockBadgeWidth()
				end
			end
		end
	elseif overlay and overlay.Parent then
		overlay.Visible = false
	end
	local hook = me._lockChanged
	if type(hook) == "function" then
		local ok, err = pcall(hook, me, locked, reason)
		if not ok then
			warn("[Aetheris] lock change hook errored: " .. tostring(err))
		end
	end
end

local function parentNodeOf(value)
	if type(value) == "table" then
		if type(value.SetParent) == "function" and type(value.IsLocked) == "function" then
			return value
		end
		return value._authNode
	end
	return nil
end

-- opts: Root instance (optional), Style ("component" | "section" | "tab" | "iconTab"),
-- Parent lock node or item with a lock node, OnLockChanged(component, locked, reason),
-- CoversDescendants paints one scrim over child components and skips theirs.
function Lockable.Attach(component, opts)
	if type(component) ~= "table" then
		return component
	end
	if component._authNode ~= nil then
		return component
	end
	opts = opts or {}
	component._lockRoot = opts.Root
	component._lockStyle = opts.Style or "component"
	component._lockChanged = opts.OnLockChanged
	component._authNode = Authorization.NewNode(parentNodeOf(opts.Parent))
	component._authNode:SetCoversDescendants(opts.CoversDescendants == true)
	component._unsubscribeLock = component._authNode:AddListener(function()
		if component._authNode then
			refreshLock(component)
		end
	end)
	if typeof(opts.Root) == "Instance" then
		component._lockRootDestroy = opts.Root.Destroying:Connect(function()
			Lockable.Detach(component)
		end)
	end
	Authorization.SyncBaseline(component._authNode)
	if component._authNode:IsLocked() then
		refreshLock(component)
	end

	component._SetLockSource = function(me, source, locked, reason)
		local node = me._authNode
		if not node then
			return me
		end
		node:SetSource(source, locked, reason)
		return me
	end

	component.Lock = function(me, reason)
		return me:_SetLockSource("manual", true, reason)
	end

	component.Unlock = function(me)
		return me:_SetLockSource("manual", false)
	end

	component.IsLocked = function(me)
		return me._authNode ~= nil and me._authNode:IsLocked()
	end

	component.LockReason = function(me)
		local node = me._authNode
		return node and node:Reason() or nil
	end

	return component
end

-- Re-parents an item's lock node so a locked section, tab or page locks it too.
function Lockable.SetParent(component, parent)
	local node = component and component._authNode
	if not node or component._lockDestroyed then
		return component
	end
	node:SetParent(parentNodeOf(parent))
	return component
end

function Lockable.Detach(component)
	if type(component) ~= "table" then
		return
	end
	component._lockDestroyed = true
	if component._lockRootDestroy then
		component._lockRootDestroy:Disconnect()
		component._lockRootDestroy = nil
	end
	if component._unsubscribeLock then
		component._unsubscribeLock()
		component._unsubscribeLock = nil
	end
	if component._authNode then
		component._authNode:Destroy()
		component._authNode = nil
	end
end

-- True when user callbacks should run: never while locked, destroyed or inside
-- an Authorization.Silent block.
function Lockable.CanNotify(component)
	if type(component) ~= "table" or component._lockDestroyed then
		return false
	end
	if Authorization.IsSilent() then
		return false
	end
	local node = component._authNode
	return node == nil or not node:IsLocked()
end

function Lockable.IsSilent()
	return Authorization.IsSilent()
end

return Lockable
