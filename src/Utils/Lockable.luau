--[[
	Aetheris/Utils/Lockable.luau

	Shared Lock/Unlock/IsLocked surface for components and tabs. A locked item
	dims itself, covers pointer input with a scrim and rejects user callbacks;
	component code checks IsLocked before firing. This is a presentation
	convenience, never access control — the client owns every lock.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local PremiumMode = require("../Core/PremiumMode")
local IconProvider = require("./IconProvider")
local Constants = require("../Constants")
local UUID = require("./UUID")

local Lockable = {}

local SCRIM_COLOR = Color3.fromRGB(8, 9, 12)
local SCRIM_TRANSPARENCY = 0.46
local PILL_COLOR = Color3.fromRGB(20, 22, 28)
local PILL_TRANSPARENCY = 0.04
local PILL_STROKE_COLOR = Color3.fromRGB(255, 255, 255)
local PILL_STROKE_TRANSPARENCY = 0.82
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

	if style == "component" then
		local badge = Instance.new("Frame")
		badge.Name = UUID.Static("LockBadge")
		badge.BorderSizePixel = 0
		badge.BackgroundColor3 = PILL_COLOR
		badge.BackgroundTransparency = PILL_TRANSPARENCY
		badge.AnchorPoint = Vector2.new(1, 0.5)
		badge.Position = UDim2.new(1, -8, 0.5, 0)
		badge.Size = UDim2.fromOffset(0, 22)
		badge.AutomaticSize = Enum.AutomaticSize.X
		badge.Active = true
		badge.ZIndex = OVERLAY_ZINDEX + 1
		badge.Parent = overlay

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = badge
		local stroke = Instance.new("UIStroke")
		stroke.Color = PILL_STROKE_COLOR
		stroke.Transparency = PILL_STROKE_TRANSPARENCY
		stroke.Thickness = 1
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = badge
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 8)
		padding.PaddingRight = UDim.new(0, 10)
		padding.Parent = badge
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 5)
		layout.Parent = badge

		local icon = Instance.new("ImageLabel")
		icon.Name = UUID.Static("LockIcon")
		icon.BorderSizePixel = 0
		icon.BackgroundTransparency = 1
		icon.Image = IconProvider.Get("lock") or ""
		icon.ImageColor3 = LOCK_ACCENT
		icon.LayoutOrder = 1
		icon.Size = UDim2.fromOffset(12, 12)
		icon.ZIndex = OVERLAY_ZINDEX + 1
		icon.Parent = badge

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
		label.ZIndex = OVERLAY_ZINDEX + 1
		label.Parent = badge
		me._lockBadge = badge
		me._lockLabel = label
		me._lockIcon = icon
	elseif style == "tab" then
		me._lockIcon = newLockIcon(overlay, 12, false)
	else
		me._lockIcon = newLockIcon(overlay, 14, true)
	end
	return overlay
end

local function refreshLock(me)
	local locks = me._locks
	if not locks then
		return
	end
	local locked = locks:IsLocked()
	local reason = locks:Reason()
	local overlay = me._lockOverlay
	if locked then
		if not overlay then
			overlay = buildOverlay(me)
		end
		if overlay then
			overlay.Visible = true
			if me._lockLabel then
				me._lockLabel.Text = shortReason(reason)
			end
		end
	elseif overlay then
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

-- opts: Root instance (optional), Style ("component" | "tab" | "iconTab"),
-- OnLockChanged(component, locked, reason).
function Lockable.Attach(component, opts)
	if type(component) ~= "table" then
		return component
	end
	if component._locks ~= nil then
		return component
	end
	opts = opts or {}
	component._lockRoot = opts.Root
	component._lockStyle = opts.Style or "component"
	component._lockChanged = opts.OnLockChanged
	component._locks = PremiumMode.NewLocks()

	component._SetLockSource = function(me, source, locked, reason)
		local locks = me._locks
		if not locks then
			return me
		end
		if locked then
			locks:Lock(source, reason)
		else
			locks:Unlock(source)
		end
		refreshLock(me)
		return me
	end

	component.Lock = function(me, reason)
		return me:_SetLockSource("manual", true, reason)
	end

	component.Unlock = function(me)
		return me:_SetLockSource("manual", false)
	end

	component.IsLocked = function(me)
		return me._locks ~= nil and me._locks:IsLocked()
	end

	component.LockReason = function(me)
		return me._locks ~= nil and me._locks:Reason() or nil
	end

	return component
end

return Lockable
