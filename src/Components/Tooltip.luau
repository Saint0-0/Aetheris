--[[
	Aetheris/Components/Tooltip.luau

	Floating tooltip created once and reused; :ShowAt positions it, :SetTheme
	recolours it and :Hide dismisses it. Borderless surface with a floating panel
	shadow; one live theme repaint keeps it in sync.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("../Utils/Tween")
local ThemeManager = require("../Themes/ThemeManager")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")

local Tooltip = {}
Tooltip.__index = Tooltip

local FADE = 0.15
local PANEL_SHADOW_BLUR = 18
local PANEL_SHADOW_OFFSET_Y = 6
local PANEL_SHADOW_REST = 0.45

local function surfaceTransparency(theme)
	return theme.PopupBackgroundTransparency ~= nil and math.max(theme.PopupBackgroundTransparency, 0.05) or 0.05
end

local function textTransparency(theme)
	return theme.PopupTextTransparency or 0
end

function Tooltip.new(container, theme)
	theme = ThemeManager.GetTheme(theme)
	local self = setmetatable({}, Tooltip)

	local root = Instance.new("CanvasGroup")
	root.Name = UUID.Generate("Tooltip")
	root.BorderSizePixel = 0
	root.GroupTransparency = 1
	root.BackgroundColor3 = theme.PopupBackgroundColor or Color3.fromRGB(15, 15, 16)
	root.BackgroundTransparency = 1
	root:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), surfaceTransparency(theme))
	root.AutomaticSize = Enum.AutomaticSize.XY
	root.Size = UDim2.fromScale(0, 0)
	root.ZIndex = 2000
	root.Visible = false
	root.Parent = container
	self.Root = root

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = root

	-- Mask the shadow behind the translucent panel so only the outer halo shows.
	local shadow = Instance.new("UIShadow")
	shadow.Name = UUID.Static("PanelShadow")
	shadow.ShowBehindParent = false
	shadow.BlurRadius = UDim.new(0, PANEL_SHADOW_BLUR)
	shadow.Offset = UDim2.fromOffset(0, PANEL_SHADOW_OFFSET_Y)
	shadow.Color = theme.PopupShadowColor or theme.NotificationShadowColor or Color3.fromRGB(0, 0, 0)
	shadow.Transparency = 1
	shadow.Parent = root
	self._shadow = shadow

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.PaddingLeft = UDim.new(0, 9)
	padding.PaddingRight = UDim.new(0, 9)
	padding.Parent = root

	local label = Instance.new("TextLabel")
	label.Name = UUID.Static("Label")
	label.BorderSizePixel = 0
	label.BackgroundTransparency = 1
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.Size = UDim2.fromScale(0, 0)
	label.FontFace = Constants.Font(Enum.FontWeight.Medium)
	label.TextSize = 12
	label.TextColor3 = theme.PopupTextColor or Color3.fromRGB(255, 255, 255)
	label.TextTransparency = 1
	label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency(theme))
	label.Text = ""
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = root
	self.Label = label

	self._shown = false
	self._theme = theme
	self._surface = surfaceTransparency(theme)

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		local surface = surfaceTransparency(t)
		self._surface = surface
		root.BackgroundColor3 = t.PopupBackgroundColor or root.BackgroundColor3
		root:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), surface)
		label.TextColor3 = t.PopupTextColor or label.TextColor3
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency(t))
		shadow.Color = t.PopupShadowColor or t.NotificationShadowColor or shadow.Color
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, root)
	self._applyTheme = applyTheme
	self._unregisterTheme = unregisterTheme

	return self
end

function Tooltip:SetTheme(theme)
	if self._applyTheme then
		self._applyTheme(theme)
	end
end

function Tooltip:Destroy()
	if self._unregisterTheme then
		self._unregisterTheme()
		self._unregisterTheme = nil
	end
	if self.Root and self.Root.Parent then
		self.Root:Destroy()
	end
	self._shown = false
end

-- Side is Left, Right, Top or Bottom relative to the anchor.
function Tooltip:ShowAt(anchor, text, side, gap)
	if not anchor or not anchor.Parent then
		return
	end
	gap = gap or 8
	side = side or "Left"
	self.Label.Text = text or ""

	local ap = anchor.AbsolutePosition
	local asz = anchor.AbsoluteSize
	local cx = ap.X + asz.X / 2
	local cy = ap.Y + asz.Y / 2

	local pos = UDim2.fromOffset(cx, cy)
	local anchorPt = Vector2.new(0.5, 0.5)
	if side == "Left" then
		pos = UDim2.fromOffset(ap.X - gap, cy)
		anchorPt = Vector2.new(1, 0.5)
	elseif side == "Right" then
		pos = UDim2.fromOffset(ap.X + asz.X + gap, cy)
		anchorPt = Vector2.new(0, 0.5)
	elseif side == "Top" then
		pos = UDim2.fromOffset(cx, ap.Y - gap)
		anchorPt = Vector2.new(0.5, 1)
	elseif side == "Bottom" then
		pos = UDim2.fromOffset(cx, ap.Y + asz.Y + gap)
		anchorPt = Vector2.new(0.5, 0)
	end

	self.Root.AnchorPoint = anchorPt
	self.Root.Position = pos
	self.Root.Visible = true
	self.Root.GroupTransparency = 1
	self._shown = true
	local info = TweenInfo.new(FADE)
	Tween.Play(self.Root, info, { BackgroundTransparency = self._surface or 0.05, GroupTransparency = 0 })
	Tween.Play(self.Label, info, { TextTransparency = self._theme and (self._theme.PopupTextTransparency or 0) or 0 })
	if self._shadow then
		Tween.Play(self._shadow, info, { Transparency = PANEL_SHADOW_REST })
	end
end

function Tooltip:Hide()
	if not self._shown then
		return
	end
	self._shown = false
	local info = TweenInfo.new(FADE)
	Tween.Play(self.Root, info, { BackgroundTransparency = 1, GroupTransparency = 1 })
	Tween.Play(self.Label, info, { TextTransparency = 1 })
	if self._shadow then
		Tween.Play(self._shadow, info, { Transparency = 1 })
	end
	task.delay(FADE, function()
		if not self._shown and self.Root and self.Root.Parent then
			self.Root.Visible = false
		end
	end)
end

return Tooltip
