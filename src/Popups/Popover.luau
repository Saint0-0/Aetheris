--[[
	Aetheris/Popups/Popover.luau

	A small, non-modal menu anchored to a point, a GuiObject or a world
	position. It closes on an outside click or Escape and follows a moving
	anchor only while it is open.

	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Tween = require("../Utils/Tween")
local Icons = require("../Assets/Icons")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")
local Sound = require("../Utils/Sound")

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local Popover = {}
Popover.__index = Popover

local CORNER_SHELL = 10
local SIDE_PAD = 8
local HEADER_H = 30
local ITEM_H = 34
local ITEM_H_DESC = 46
local ITEM_GAP = 2
local DEFAULT_WIDTH = 240
local MIN_WIDTH = 180
local MAX_WIDTH = 420
local EDGE_PAD = 8
local FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
local FALLBACK_TEXT = Color3.fromRGB(255, 255, 255)
local FALLBACK_SECONDARY = Color3.fromRGB(200, 200, 200)
local FALLBACK_ACCENT = Color3.fromRGB(96, 165, 250)
local FALLBACK_NEUTRAL = Color3.fromRGB(46, 46, 46)

local function clamp(value, min, max)
	return math.max(min, math.min(max, value))
end

local function isDark(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) < 0.5
end

local function stampShellGradient(gradient, theme)
	local base = (theme and theme.PopupBackgroundColor) or FALLBACK_POPUP
	local top = if isDark(base) then 0.9 else 0.96
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(top, top, top)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
end

local function addCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
	return corner
end

local function itemHeight(item)
	return if item.Description ~= nil and tostring(item.Description) ~= "" then ITEM_H_DESC else ITEM_H
end

-- The popup lives in a full-screen layer; this converts any supported anchor
-- into layer-relative pixels. World points need the inset adjustment because
-- WorldToViewportPoint is viewport-relative while a non-inset ScreenGui starts
-- below the top bar.
local function resolveAnchor(self)
	local anchor = self._anchor
	if typeof(anchor) == "Vector2" then
		return anchor, true
	end
	if typeof(anchor) == "Instance" and anchor:IsA("GuiObject") then
		if not anchor.Parent then
			return nil, false
		end
		local origin = self._layer.AbsolutePosition
		return anchor.AbsolutePosition - origin, true
	end
	if type(anchor) == "function" then
		local ok, value = pcall(anchor)
		if ok and typeof(value) == "Vector2" then
			return value, true
		end
		return nil, false
	end
	if type(anchor) == "table" then
		local world = anchor.WorldPosition
		if typeof(world) ~= "Vector3" then
			return nil, false
		end
		local camera = Workspace.CurrentCamera
		if not camera then
			return nil, false
		end
		local screen, onScreen = camera:WorldToViewportPoint(world)
		if not onScreen then
			return nil, false
		end
		local point = Vector2.new(screen.X, screen.Y)
		if self._ignoreGuiInset then
			point += GuiService:GetGuiInset()
		end
		return point, true
	end
	return nil, false
end

local function unbindTree(root)
	for _, descendant in ipairs(root:GetDescendants()) do
		ThemeManager.UnbindInstance(descendant)
	end
	ThemeManager.UnbindInstance(root)
end

function Popover.new(parent, Settings, cleanupCallback)
	Settings = Settings or {}
	local theme = ThemeManager.GetTheme(Settings.Theme)
	local self = setmetatable({}, Popover)
	self._parent = parent
	self._layer = parent
	self._window = Settings.Window
	self._anchor = Settings.Anchor
	self._offset = Settings.Offset or Vector2.new(EDGE_PAD, EDGE_PAD)
	self._onClose = Settings.OnClose
	self._cleanup = cleanupCallback
	self._items = Settings.Items or {}
	self._closed = false
	self._notify = true
	self._destroyed = false

	local screenGui = parent:FindFirstAncestorOfClass("ScreenGui")
	self._ignoreGuiInset = screenGui ~= nil and screenGui.IgnoreGuiInset == true

	-- The popover layer sits outside the window's UIScale, so mirror the window
	-- scale explicitly. Otherwise the card and its text render at 100% while the
	-- rest of the UI follows the UI Scale setting.
	local windowScale = 1
	local scaleObject = self._window and self._window.MainFrameScale
	if not scaleObject and self._window and self._window.MainFrame then
		scaleObject = self._window.MainFrame:FindFirstChildOfClass("UIScale")
	end
	if scaleObject then
		windowScale = scaleObject.Scale
	end
	self._uiScale = windowScale
	self._windowScaleObject = scaleObject

	local viewport = parent.AbsoluteSize
	local width = clamp(tonumber(Settings.Width) or DEFAULT_WIDTH, MIN_WIDTH, MAX_WIDTH)
	if viewport.X > 0 then
		width = math.min(width, math.max(60, viewport.X / windowScale - EDGE_PAD * 2))
	end
	self._width = width

	local titleText = Settings.Title
	local hasTitle = type(titleText) == "string" and titleText ~= ""
	local contentHeight = 0
	for index, item in ipairs(self._items) do
		contentHeight += itemHeight(item)
		if index > 1 then
			contentHeight += ITEM_GAP
		end
	end
	if hasTitle then
		contentHeight += HEADER_H
	end
	local maxBody = math.max(
		60,
		(if viewport.Y > 0 then viewport.Y else 640) / windowScale - HEADER_H - SIDE_PAD * 2 - EDGE_PAD * 2
	)
	local bodyHeight = math.min(contentHeight, maxBody)
	local height = bodyHeight + SIDE_PAD * 2
	if hasTitle then
		height += HEADER_H
	end
	self._height = height
	self._bodyHeight = bodyHeight

	local popup = Instance.new("CanvasGroup")
	popup.Name = UUID.Generate("Popover")
	popup.BorderSizePixel = 0
	popup.GroupTransparency = 1
	popup.BackgroundColor3 = (theme and theme.PopupBackgroundColor) or FALLBACK_POPUP
	popup.BackgroundTransparency = (theme and theme.PopupBackgroundTransparency) or 0.07
	popup.Size = UDim2.fromOffset(width, height)
	popup.Position = UDim2.fromOffset(-1000, -1000)
	popup.Visible = false
	popup.Active = true
	popup.ZIndex = 1
	popup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	popup.Parent = parent
	self.Popup = popup

	ThemeManager.BindColor(popup, "BackgroundColor3", "PopupBackgroundColor")
	ThemeManager.BindTransparency(popup, "BackgroundTransparency", "PopupBackgroundTransparency")

	local shellGradient = Instance.new("UIGradient")
	stampShellGradient(shellGradient, theme)
	shellGradient.Parent = popup
	self._shellGradient = shellGradient

	local shadow = Instance.new("UIShadow")
	shadow.Color = (theme and theme.PopupShadowColor) or Color3.new(0, 0, 0)
	shadow.BlurRadius = UDim.new(0, 18)
	shadow.Transparency = 1
	shadow.Parent = popup
	self._shadow = shadow

	addCorner(popup, UDim.new(0, CORNER_SHELL))

	local stroke = Instance.new("UIStroke")
	stroke.Color = (theme and theme.StrokeColor) or FALLBACK_NEUTRAL
	-- GroupTransparency does not cover UIStroke, so the rim gets its own fade
	-- instead of popping out from under the card.
	stroke.Transparency = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = popup
	self._stroke = stroke
	self._strokeBase = (theme and theme.StrokeTransparency) or 0.9
	ThemeManager.BindColor(stroke, "Color", "StrokeColor")

	local scale = Instance.new("UIScale")
	scale.Scale = windowScale
	scale.Parent = popup
	self._scale = scale

	local title
	if hasTitle then
		title = Instance.new("TextLabel")
		title.Name = UUID.Static("PopoverTitle")
		title.BorderSizePixel = 0
		title.BackgroundTransparency = 1
		title.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
		title.Text = titleText
		title.TextSize = 11
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.TextColor3 = (theme and theme.SecondaryTextColor) or FALLBACK_SECONDARY
		title.TextTransparency = 0.25
		title.Position = UDim2.fromOffset(12, SIDE_PAD + 2)
		title.Size = UDim2.new(1, -24, 0, HEADER_H - 8)
		title.Parent = popup
		ThemeManager.BindColor(title, "TextColor3", "SecondaryTextColor")
		ThemeManager.BindTransparency(title, "TextTransparency", "SecondaryTextTransparency")
		self.Title = title
	end

	local body = Instance.new("ScrollingFrame")
	body.Name = UUID.Static("PopoverBody")
	body.BorderSizePixel = 0
	body.BackgroundTransparency = 1
	body.Active = true
	body.CanvasSize = UDim2.fromOffset(0, 0)
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.ScrollingDirection = Enum.ScrollingDirection.Y
	body.ScrollBarThickness = 2
	body.ScrollBarImageTransparency = 0.55
	body.ScrollBarImageColor3 = (theme and theme.TertiaryColor) or FALLBACK_SECONDARY
	body.Position = UDim2.fromOffset(0, SIDE_PAD + (if hasTitle then HEADER_H else 0))
	body.Size = UDim2.new(1, 0, 0, bodyHeight)
	body.Parent = popup
	ThemeManager.BindColor(body, "ScrollBarImageColor3", "TertiaryColor")
	self._body = body

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, ITEM_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = body

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, SIDE_PAD)
	padding.PaddingRight = UDim.new(0, SIDE_PAD)
	padding.Parent = body

	local itemViews = {}
	for index, item in ipairs(self._items) do
		local row = Instance.new("TextButton")
		row.Name = UUID.Generate("PopoverItem")
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Text = ""
		row.BackgroundColor3 = (theme and theme.PopupNeutralColor) or FALLBACK_NEUTRAL
		row.BackgroundTransparency = 1
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, itemHeight(item))
		row.Parent = body
		addCorner(row, UDim.new(0, 7))
		ThemeManager.BindColor(row, "BackgroundColor3", "PopupNeutralColor")

		local icon
		local textX = 10
		if item.Icon ~= nil and Icons[item.Icon] ~= nil then
			icon = Instance.new("ImageLabel")
			icon.Name = UUID.Static("Icon")
			icon.BorderSizePixel = 0
			icon.BackgroundTransparency = 1
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, 9, 0.5, 0)
			icon.Size = UDim2.fromOffset(14, 14)
			icon.Image = Icons[item.Icon]
			icon.ImageColor3 = (theme and theme.AccentColor) or FALLBACK_ACCENT
			icon.Parent = row
			ThemeManager.BindColor(icon, "ImageColor3", "AccentColor")
			textX = 31
		end

		local label = Instance.new("TextLabel")
		label.Name = UUID.Static("Label")
		label.BorderSizePixel = 0
		label.BackgroundTransparency = 1
		label.FontFace = Constants.Font(Enum.FontWeight.Medium)
		label.Text = tostring(item.Label or "")
		label.TextSize = 12
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = if item.Description ~= nil then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.TextColor3 = (theme and theme.PopupTextColor) or FALLBACK_TEXT
		label.TextTransparency = 0.05
		label.Position = UDim2.fromOffset(textX, if item.Description ~= nil then 7 else 0)
		label.Size = UDim2.new(1, -(textX + 10), 0, if item.Description ~= nil then 16 else 34)
		label.Parent = row
		ThemeManager.BindColor(label, "TextColor3", "PopupTextColor")

		local description
		if item.Description ~= nil and tostring(item.Description) ~= "" then
			description = Instance.new("TextLabel")
			description.Name = UUID.Static("Description")
			description.BorderSizePixel = 0
			description.BackgroundTransparency = 1
			description.FontFace = Constants.Font(Enum.FontWeight.Regular)
			description.Text = tostring(item.Description)
			description.TextSize = 10
			description.TextXAlignment = Enum.TextXAlignment.Left
			description.TextTruncate = Enum.TextTruncate.AtEnd
			description.TextColor3 = (theme and theme.SecondaryTextColor) or FALLBACK_SECONDARY
			description.TextTransparency = 0.35
			description.Position = UDim2.fromOffset(textX, 24)
			description.Size = UDim2.new(1, -(textX + 10), 0, 14)
			description.Parent = row
			ThemeManager.BindColor(description, "TextColor3", "SecondaryTextColor")
			ThemeManager.BindTransparency(description, "TextTransparency", "SecondaryTextTransparency")
		end

		if item.Disabled then
			row.Active = false
			row.Selectable = false
			if icon then
				icon.ImageTransparency = 0.55
			end
			label.TextTransparency = 0.55
			if description then
				description.TextTransparency = 0.7
			end
		else
			row.MouseEnter:Connect(function()
				if self._closed then
					return
				end
				Tween.Play(row, "Fast", { BackgroundTransparency = 0.9 })
			end)
			row.MouseLeave:Connect(function()
				if self._closed then
					return
				end
				Tween.Play(row, "Fast", { BackgroundTransparency = 1 })
			end)
			row.MouseButton1Down:Connect(function()
				if self._closed then
					return
				end
				Tween.Play(row, "Fast", { BackgroundTransparency = 0.84 })
			end)
			row.MouseButton1Up:Connect(function()
				if self._closed then
					return
				end
				Tween.Play(row, "Fast", { BackgroundTransparency = 0.9 })
			end)
			row.MouseButton1Click:Connect(function()
				if self._closed then
					return
				end
				self:Close()
				if type(item.Callback) == "function" then
					task.spawn(item.Callback, item, index)
				end
			end)
		end

		itemViews[index] = row
	end
	self._itemViews = itemViews

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme)
		stampShellGradient(shellGradient, t)
		shadow.Color = (t and t.PopupShadowColor) or shadow.Color
		-- Explicit item backgrounds are bound; only the shell-derived values
		-- need a restamp here.
		popup.BackgroundColor3 = (t and t.PopupBackgroundColor) or popup.BackgroundColor3
		-- Keep the open rim at the new resting transparency without snapping.
		self._strokeBase = (t and t.StrokeTransparency) or self._strokeBase
		if self.IsOpen and not self._closed and self._stroke then
			Tween.Play(self._stroke, "Fast", { Transparency = self._strokeBase })
		end
	end
	ThemeManager.OnThemeApplied(applyTheme, popup)

	-- Close on an outside click or Escape. The hit test uses the live popup
	-- rectangle so the window beneath never receives a ghost click.
	self._inputConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or self._closed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			self:Close()
			return
		end
		local inputType = input.UserInputType
		if inputType ~= Enum.UserInputType.MouseButton1 and inputType ~= Enum.UserInputType.Touch then
			return
		end
		local position = input.Position
		local absolute = popup.AbsolutePosition
		local size = popup.AbsoluteSize
		local inside = position.X >= absolute.X
			and position.X <= absolute.X + size.X
			and position.Y >= absolute.Y
			and position.Y <= absolute.Y + size.Y
		if not inside then
			self:Close()
		end
	end)

	-- The window hiding or minimizing must take the popover with it.
	if self._window then
		local mainFrame = self._window.MainFrame
		if mainFrame then
			self._windowVisibleConn = mainFrame:GetPropertyChangedSignal("Visible"):Connect(function()
				if not mainFrame.Visible and not self._closed then
					self:Hide()
				end
			end)
		end
	end

	-- The UI Scale setting can change while a popover is open; keep the card
	-- matched to the window instead of leaving it at the old size.
	if scaleObject then
		self._windowScaleConn = scaleObject:GetPropertyChangedSignal("Scale"):Connect(function()
			if self._closed then
				return
			end
			self._uiScale = scaleObject.Scale
			self._scale.Scale = self._uiScale
			self:_place()
		end)
	end

	return self
end

function Popover:_place()
	if self._closed or not self.Popup then
		return
	end
	if self._window and self._window._minimized then
		self:Hide()
		return
	end
	local anchor, ok = resolveAnchor(self)
	if not ok or not anchor then
		self:Hide()
		return
	end
	local viewport = self._layer.AbsoluteSize
	local scale = self._uiScale or 1
	local width = self._width * scale
	local height = self._height * scale
	local offsetX = self._offset.X * scale
	local offsetY = self._offset.Y * scale
	local x = anchor.X + offsetX
	local y = anchor.Y + offsetY
	if x + width > viewport.X - EDGE_PAD then
		x = anchor.X - width - offsetX
	end
	if y + height > viewport.Y - EDGE_PAD then
		y = anchor.Y - height - offsetY
	end
	x = clamp(x, EDGE_PAD, math.max(EDGE_PAD, viewport.X - width - EDGE_PAD))
	y = clamp(y, EDGE_PAD, math.max(EDGE_PAD, viewport.Y - height - EDGE_PAD))
	local nextX = math.floor(x + 0.5)
	local nextY = math.floor(y + 0.5)
	-- Position in scale space. The popover's UIScale multiplies offset
	-- positions too, so fromOffset would render the card at x * scale.
	local scaleX = if viewport.X > 0 then nextX / viewport.X else 0
	local scaleY = if viewport.Y > 0 then nextY / viewport.Y else 0
	if scaleX ~= self._lastScaleX or scaleY ~= self._lastScaleY then
		self._lastScaleX = scaleX
		self._lastScaleY = scaleY
		self.Popup.Position = UDim2.fromScale(scaleX, scaleY)
	end
end

function Popover:Open()
	if self._closed or not self.Popup then
		return self
	end
	if self._stepConn then
		self._stepConn:Disconnect()
		self._stepConn = nil
	end
	self.IsOpen = true
	self.Popup.Visible = true
	Sound.Play("Notification")
	self:_place()
	-- A static screen point never moves, so it needs no per-frame placement.
	-- GUI, world and function anchors can move with scrolling, resizing or the
	-- camera and are sampled while the popover is open.
	if typeof(self._anchor) ~= "Vector2" then
		self._stepConn = RunService.RenderStepped:Connect(function()
			self:_place()
		end)
	end
	Tween.Play(self.Popup, "Fast", { GroupTransparency = 0 })
	Tween.Play(self._shadow, "Fast", { Transparency = 0.55 })
	if self._stroke then
		self._stroke.Transparency = 1
		Tween.Play(self._stroke, "Fast", { Transparency = self._strokeBase })
	end
	return self
end

function Popover:Close()
	if self._closed then
		return
	end
	self._closed = true
	self.IsOpen = false
	if self._stepConn then
		self._stepConn:Disconnect()
		self._stepConn = nil
	end
	if self._inputConn then
		self._inputConn:Disconnect()
		self._inputConn = nil
	end
	if self._windowVisibleConn then
		self._windowVisibleConn:Disconnect()
		self._windowVisibleConn = nil
	end
	if self._windowScaleConn then
		self._windowScaleConn:Disconnect()
		self._windowScaleConn = nil
	end
	if self._destroyTimer then
		task.cancel(self._destroyTimer)
		self._destroyTimer = nil
	end
	if self._notify and type(self._onClose) == "function" then
		task.spawn(self._onClose)
	end
	if self.Popup then
		Tween.Play(self.Popup, "Fast", { GroupTransparency = 1 })
		Tween.Play(self._shadow, "Fast", { Transparency = 1 })
		if self._stroke then
			Tween.Play(self._stroke, "Fast", { Transparency = 1 })
		end
		self._destroyTimer = task.delay(0.2, function()
			self._destroyTimer = nil
			self:Destroy()
		end)
	end
end

-- Window:HidePopups must not fire caller callbacks.
function Popover:Hide()
	self._notify = false
	self:Close()
end

function Popover:Dismiss()
	self:Close()
end

function Popover:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._closed = true
	if self._stepConn then
		self._stepConn:Disconnect()
		self._stepConn = nil
	end
	if self._inputConn then
		self._inputConn:Disconnect()
		self._inputConn = nil
	end
	if self._windowVisibleConn then
		self._windowVisibleConn:Disconnect()
		self._windowVisibleConn = nil
	end
	if self._windowScaleConn then
		self._windowScaleConn:Disconnect()
		self._windowScaleConn = nil
	end
	if self._destroyTimer then
		task.cancel(self._destroyTimer)
		self._destroyTimer = nil
	end
	if self._cleanup then
		local cleanup = self._cleanup
		self._cleanup = nil
		task.spawn(cleanup)
	end
	if self.Popup then
		unbindTree(self.Popup)
		self.Popup:Destroy()
		self.Popup = nil
	end
	self._itemViews = nil
end

return Popover
