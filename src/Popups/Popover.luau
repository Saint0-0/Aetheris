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
local IconProvider = require("../Utils/IconProvider")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")
local PopupSurface = require("../Utils/PopupSurface")
local Sound = require("../Utils/Sound")
local ScrollBar = require("../Utils/ScrollBar")

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local Popover = {}
Popover.__index = Popover

local CORNER_SHELL = 20
local CORNER_ROW = 10
local CORNER_TILE = 8
local SIDE_PAD = 12
local HEADER_TILE = 30
local HEADER_TOP = 10
local HEADER_H = 50
local HEADER_TITLE_X = SIDE_PAD + HEADER_TILE + 9
local ITEM_H = 36
local ITEM_H_DESC = 50
local ITEM_GAP = 6
local ITEM_TILE = 24
local ITEM_TILE_X = 12
local ITEM_ICON_SIZE = 14
local ITEM_TEXT_X = 46
local ITEM_TEXT_X_PLAIN = 12
local ITEM_TEXT_RIGHT = 12
local DEFAULT_WIDTH = 240
local MIN_WIDTH = 180
local MAX_WIDTH = 420
local EDGE_PAD = 8
local SHADOW_BLUR = 40
local SHADOW_OFFSET_Y = 12
local SHADOW_REST = 0.28
local ROW_NEUTRAL_REST = 0.6
local ROW_NEUTRAL_HOVER = 0.42
local ROW_NEUTRAL_PRESS = 0.32
local ROW_NEUTRAL_DISABLED = 0.74
local ROW_TILE_REST = 0.48
local ROW_TILE_HOVER = 0.32
local ROW_TILE_DISABLED = 0.7
local ROW_ICON_REST = 0.15
local ROW_ICON_HOVER = 0
local ROW_ICON_DISABLED = 0.55
local ROW_LABEL_REST = 0.05
local ROW_LABEL_DISABLED = 0.55
local ROW_DESC_DISABLED = 0.7
local FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
local FALLBACK_TEXT = Color3.fromRGB(255, 255, 255)
local FALLBACK_SECONDARY = Color3.fromRGB(200, 200, 200)
local FALLBACK_ACCENT = Color3.fromRGB(96, 165, 250)
local FALLBACK_NEUTRAL = Color3.fromRGB(46, 46, 46)

local function clamp(value, min, max)
	return math.max(min, math.min(max, value))
end

local function luminance(color)
	return color.R * 0.299 + color.G * 0.587 + color.B * 0.114
end

local function isDark(color)
	return luminance(color) < 0.5
end

local function accentText(color, onDark)
	if onDark then
		local h, s, v = color:ToHSV()
		return Color3.fromHSV(h, math.min(s, 0.72), math.max(v, 0.95))
	end
	return color:Lerp(Color3.new(0, 0, 0), 0.25)
end

local function tileFill(tint, base)
	if isDark(base) then
		return base:Lerp(tint, 0.42):Lerp(Color3.new(0, 0, 0), 0.32)
	end
	return base:Lerp(tint, 0.2)
end

local function themeBase(theme)
	return (theme and theme.PopupBackgroundColor) or FALLBACK_POPUP
end

local function themeText(theme)
	return (theme and (theme.PopupTextColor or theme.TitleTextColor)) or FALLBACK_TEXT
end

local function themeNeutral(theme)
	return (theme and theme.PopupNeutralColor) or FALLBACK_NEUTRAL
end

local function themeAccent(theme)
	return (theme and (theme.AccentColor or theme.PrimaryColor)) or FALLBACK_ACCENT
end

local function titleTransparency(theme)
	return math.clamp(((theme and theme.PopupTextTransparency) or 0.2) * 0.5, 0.02, 0.25)
end

local function descriptionTransparency(theme)
	return (theme and theme.SecondaryTextTransparency) or 0.35
end

-- A vertical glass sheen: white multiply at the top, a slightly deeper bottom.
local function stampGlassGradient(gradient, theme)
	local base = themeBase(theme)
	local bottom = if isDark(base) then 0.82 else 0.94
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(bottom, bottom, bottom)),
	})
end

local function stampHeaderTile(tile, glyph, t)
	local tint = themeAccent(t)
	local base = themeBase(t)
	tile.BackgroundColor3 = tileFill(tint, base)
	glyph.ImageColor3 = accentText(tint, isDark(base))
end

local function addCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
	return corner
end

local function hasDescription(item)
	return item.Description ~= nil and tostring(item.Description) ~= ""
end

local function itemHeight(item)
	return if hasDescription(item) then ITEM_H_DESC else ITEM_H
end

-- World points need the inset because a non-inset ScreenGui starts below the top bar.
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
	self._theme = theme

	local screenGui = parent:FindFirstAncestorOfClass("ScreenGui")
	self._ignoreGuiInset = screenGui ~= nil and screenGui.IgnoreGuiInset == true

	-- The popover layer sits outside the window's UIScale, so mirror its scale.
	local windowScale = 1
	local scaleObject = self._window and self._window.MainFrameScale
	if not scaleObject and self._window and self._window.MainFrame then
		scaleObject = self._window.MainFrame:FindFirstChildOfClass("UIScale")
	end
	if scaleObject then
		windowScale = scaleObject.Scale
	end
	self._uiScale = windowScale

	local viewport = parent.AbsoluteSize
	local width = clamp(tonumber(Settings.Width) or DEFAULT_WIDTH, MIN_WIDTH, MAX_WIDTH)
	if viewport.X > 0 then
		width = math.min(width, math.max(60, viewport.X / windowScale - EDGE_PAD * 2))
	end
	self._width = width

	local titleText = Settings.Title
	local hasTitle = type(titleText) == "string" and titleText ~= ""
	local bodyTop = if hasTitle then HEADER_H else SIDE_PAD
	local contentHeight = 0
	for index, item in ipairs(self._items) do
		contentHeight += itemHeight(item)
		if index > 1 then
			contentHeight += ITEM_GAP
		end
	end
	local maxBody =
		math.max(60, (if viewport.Y > 0 then viewport.Y else 640) / windowScale - bodyTop - SIDE_PAD - EDGE_PAD * 2)
	local bodyHeight = math.min(contentHeight, maxBody)
	local height = bodyTop + bodyHeight + SIDE_PAD
	self._height = height
	self._bodyHeight = bodyHeight

	local base = themeBase(theme)
	local text = themeText(theme)
	local accent = themeAccent(theme)

	local popup = Instance.new("CanvasGroup")
	popup.Name = UUID.Generate("Popover")
	popup.BorderSizePixel = 0
	popup.GroupTransparency = 1
	popup.BackgroundColor3 = base
	-- R29.5: the card stays opaque at rest.
	popup.BackgroundTransparency = 0
	popup.Size = UDim2.fromOffset(width, height)
	popup.Position = UDim2.fromOffset(-1000, -1000)
	popup.Visible = false
	popup.Active = true
	popup.ZIndex = 1
	popup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	popup.Parent = parent
	self.Popup = popup

	local shellGradient = Instance.new("UIGradient")
	stampGlassGradient(shellGradient, theme)
	shellGradient.Parent = popup
	self._shellGradient = shellGradient

	local shadow = Instance.new("UIShadow")
	shadow.BlurRadius = UDim.new(0, SHADOW_BLUR)
	shadow.Offset = UDim2.fromOffset(0, SHADOW_OFFSET_Y)
	shadow.Color = (theme and (theme.PopupShadowColor or theme.NotificationShadowColor)) or Color3.new(0, 0, 0)
	shadow.Transparency = 1
	shadow.Parent = popup
	self._shadow = shadow

	addCorner(popup, UDim.new(0, CORNER_SHELL))

	local aura = Instance.new("Frame")
	aura.Name = UUID.Static("Aura")
	aura.BorderSizePixel = 0
	aura.BackgroundColor3 = accent
	aura.BackgroundTransparency = 0
	aura.Size = UDim2.fromScale(1, 1)
	aura.Position = UDim2.fromOffset(0, 0)
	aura.ZIndex = 12
	aura.Parent = popup
	addCorner(aura, UDim.new(0, CORNER_SHELL))
	local auraGradient = Instance.new("UIGradient")
	auraGradient.Rotation = 35
	auraGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.78),
		NumberSequenceKeypoint.new(0.25, 0.94),
		NumberSequenceKeypoint.new(0.55, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	auraGradient.Parent = aura
	self._aura = aura

	local content = Instance.new("Frame")
	content.Name = UUID.Static("Content")
	content.BorderSizePixel = 0
	content.BackgroundTransparency = 1
	content.Size = UDim2.fromScale(1, 1)
	content.Position = UDim2.fromOffset(0, 0)
	content.ZIndex = 13
	content.Parent = popup

	local title
	local headTile
	local headGlyph
	if hasTitle then
		headTile = Instance.new("Frame")
		headTile.Name = UUID.Static("HeaderTile")
		headTile.BorderSizePixel = 0
		headTile.Size = UDim2.fromOffset(HEADER_TILE, HEADER_TILE)
		headTile.Position = UDim2.fromOffset(SIDE_PAD, HEADER_TOP)
		headTile.Parent = content
		addCorner(headTile, UDim.new(1, 0))
		local tileSheen = Instance.new("UIGradient")
		tileSheen.Rotation = 90
		tileSheen.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.new(0.82, 0.82, 0.82)),
		})
		tileSheen.Parent = headTile
		headGlyph = Instance.new("ImageLabel")
		headGlyph.Name = UUID.Static("HeaderGlyph")
		headGlyph.BorderSizePixel = 0
		headGlyph.BackgroundTransparency = 1
		headGlyph.AnchorPoint = Vector2.new(0.5, 0.5)
		headGlyph.Position = UDim2.fromScale(0.5, 0.5)
		headGlyph.Size = UDim2.fromOffset(14, 14)
		headGlyph.Image = IconProvider.Get("ellipsis", "menu") or ""
		headGlyph.Parent = headTile
		stampHeaderTile(headTile, headGlyph, theme)

		title = Instance.new("TextLabel")
		title.Name = UUID.Static("PopoverTitle")
		title.BorderSizePixel = 0
		title.BackgroundTransparency = 1
		title.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
		title.Text = titleText
		title.TextSize = 14
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextYAlignment = Enum.TextYAlignment.Center
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.TextColor3 = text
		title.TextTransparency = titleTransparency(theme)
		title.Position = UDim2.fromOffset(HEADER_TITLE_X, HEADER_TOP)
		title.Size = UDim2.new(1, -(HEADER_TITLE_X + SIDE_PAD), 0, HEADER_TILE)
		title.Parent = content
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
	body.Position = UDim2.fromOffset(0, bodyTop)
	body.Size = UDim2.new(1, 0, 0, bodyHeight)
	body.Parent = content
	ScrollBar.Attach(body, theme)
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
	local rowViews = {}
	for index, item in ipairs(self._items) do
		local withDescription = hasDescription(item)
		local disabled = item.Disabled == true
		local row = Instance.new("TextButton")
		row.Name = UUID.Generate("PopoverItem")
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Text = ""
		row.BackgroundColor3 = themeNeutral(theme)
		row.BackgroundTransparency = if disabled then ROW_NEUTRAL_DISABLED else ROW_NEUTRAL_REST
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, itemHeight(item))
		row.Parent = body
		addCorner(row, UDim.new(0, CORNER_ROW))

		local tile
		local icon
		local textX = ITEM_TEXT_X_PLAIN
		if item.Icon ~= nil and IconProvider.Resolve(item.Icon) ~= nil then
			textX = ITEM_TEXT_X
			tile = Instance.new("Frame")
			tile.Name = UUID.Static("IconTile")
			tile.BorderSizePixel = 0
			tile.BackgroundColor3 = themeNeutral(theme)
			tile.BackgroundTransparency = if disabled then ROW_TILE_DISABLED else ROW_TILE_REST
			tile.AnchorPoint = Vector2.new(0, 0.5)
			tile.Position = UDim2.new(0, ITEM_TILE_X, 0.5, 0)
			tile.Size = UDim2.fromOffset(ITEM_TILE, ITEM_TILE)
			tile.Parent = row
			addCorner(tile, UDim.new(0, CORNER_TILE))

			icon = Instance.new("ImageLabel")
			icon.Name = UUID.Static("Icon")
			icon.BorderSizePixel = 0
			icon.BackgroundTransparency = 1
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.fromScale(0.5, 0.5)
			icon.Size = UDim2.fromOffset(ITEM_ICON_SIZE, ITEM_ICON_SIZE)
			IconProvider.Apply(icon, item.Icon)
			icon.ImageColor3 = accent
			icon.ImageTransparency = if disabled then ROW_ICON_DISABLED else ROW_ICON_REST
			icon.Parent = tile
		end

		local label = Instance.new("TextLabel")
		label.Name = UUID.Static("Label")
		label.BorderSizePixel = 0
		label.BackgroundTransparency = 1
		label.FontFace = Constants.Font(Enum.FontWeight.Medium)
		label.Text = tostring(item.Label or "")
		label.TextSize = 13
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = if withDescription then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.TextColor3 = text
		label.TextTransparency = if disabled then ROW_LABEL_DISABLED else ROW_LABEL_REST
		label.Position = UDim2.fromOffset(textX, if withDescription then 8 else 0)
		label.Size = UDim2.new(1, -(textX + ITEM_TEXT_RIGHT), 0, if withDescription then 18 else ITEM_H)
		label.Parent = row

		local description
		if withDescription then
			description = Instance.new("TextLabel")
			description.Name = UUID.Static("Description")
			description.BorderSizePixel = 0
			description.BackgroundTransparency = 1
			description.FontFace = Constants.Font(Enum.FontWeight.Regular)
			description.Text = tostring(item.Description)
			description.TextSize = 11
			description.TextXAlignment = Enum.TextXAlignment.Left
			description.TextTruncate = Enum.TextTruncate.AtEnd
			description.TextColor3 = (theme and theme.SecondaryTextColor) or FALLBACK_SECONDARY
			description.TextTransparency = if disabled then ROW_DESC_DISABLED else descriptionTransparency(theme)
			description.Position = UDim2.fromOffset(textX, 28)
			description.Size = UDim2.new(1, -(textX + ITEM_TEXT_RIGHT), 0, 14)
			description.Parent = row
		end

		local state = {
			row = row,
			tile = tile,
			icon = icon,
			label = label,
			description = description,
			disabled = disabled,
			hovered = false,
		}
		rowViews[index] = state

		if disabled then
			row.Active = false
			row.Selectable = false
		else
			row.MouseEnter:Connect(function()
				if self._closed then
					return
				end
				state.hovered = true
				Tween.Play(row, "Fast", { BackgroundTransparency = ROW_NEUTRAL_HOVER })
				if tile then
					Tween.Play(tile, "Fast", { BackgroundTransparency = ROW_TILE_HOVER })
				end
				if icon then
					Tween.Play(icon, "Fast", { ImageTransparency = ROW_ICON_HOVER })
				end
			end)
			row.MouseLeave:Connect(function()
				if self._closed then
					return
				end
				state.hovered = false
				Tween.Play(row, "Fast", { BackgroundTransparency = ROW_NEUTRAL_REST })
				if tile then
					Tween.Play(tile, "Fast", { BackgroundTransparency = ROW_TILE_REST })
				end
				if icon then
					Tween.Play(icon, "Fast", { ImageTransparency = ROW_ICON_REST })
				end
			end)
			row.MouseButton1Down:Connect(function()
				if self._closed then
					return
				end
				Tween.Play(row, "Fast", { BackgroundTransparency = ROW_NEUTRAL_PRESS })
			end)
			row.MouseButton1Up:Connect(function()
				if self._closed then
					return
				end
				Tween.Play(row, "Fast", { BackgroundTransparency = ROW_NEUTRAL_HOVER })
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
	self._rows = rowViews

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme)
		self._theme = t
		stampGlassGradient(shellGradient, t)
		shadow.Color = (t and (t.PopupShadowColor or t.NotificationShadowColor)) or shadow.Color
		popup.BackgroundColor3 = themeBase(t)
		popup.BackgroundTransparency = 0
		aura.BackgroundColor3 = themeAccent(t)
		if headTile and headGlyph then
			stampHeaderTile(headTile, headGlyph, t)
		end
		if title then
			title.TextColor3 = themeText(t)
			title.TextTransparency = titleTransparency(t)
		end
		for _, state in ipairs(rowViews) do
			local row = state.row
			Tween.CancelProperty(row, "BackgroundTransparency")
			row.BackgroundColor3 = themeNeutral(t)
			row.BackgroundTransparency = if state.disabled then ROW_NEUTRAL_DISABLED else ROW_NEUTRAL_REST
			state.hovered = false
			if state.tile then
				Tween.CancelProperty(state.tile, "BackgroundTransparency")
				state.tile.BackgroundColor3 = themeNeutral(t)
				state.tile.BackgroundTransparency = if state.disabled then ROW_TILE_DISABLED else ROW_TILE_REST
			end
			if state.icon then
				Tween.CancelProperty(state.icon, "ImageTransparency")
				state.icon.ImageColor3 = themeAccent(t)
				state.icon.ImageTransparency = if state.disabled then ROW_ICON_DISABLED else ROW_ICON_REST
			end
			if state.label then
				state.label.TextColor3 = themeText(t)
				state.label.TextTransparency = if state.disabled then ROW_LABEL_DISABLED else ROW_LABEL_REST
			end
			if state.description then
				state.description.TextColor3 = (t and t.SecondaryTextColor) or FALLBACK_SECONDARY
				state.description.TextTransparency = if state.disabled
					then ROW_DESC_DISABLED
					else descriptionTransparency(t)
			end
		end
	end
	ThemeManager.OnThemeApplied(applyTheme, popup)

	self.ApplyTheme = function(_me, newTheme)
		if not self.Popup then
			return
		end
		applyTheme(newTheme)
	end

	local scale = Instance.new("UIScale")
	scale.Scale = windowScale
	scale.Parent = popup
	self._scale = scale

	-- Hit-test the live popup rect so the window beneath never receives a ghost click.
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

	if self._window then
		local mainFrame = self._window.MainFrame
		if mainFrame then
			self._windowVisibleConn = mainFrame:GetPropertyChangedSignal("Visible"):Connect(function()
				if not mainFrame.Visible and not self._closed and not self._window._minimized then
					self:Hide()
				end
			end)
		end
	end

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
	self.Popup.GroupTransparency = 1
	self._shadow.Transparency = 1
	Tween.CancelAllUnder(self.Popup)
	Sound.Play("Notification")
	PopupSurface.ChromeIn(self.Popup)
	self:_place()
	if typeof(self._anchor) ~= "Vector2" then
		self._stepConn = RunService.RenderStepped:Connect(function()
			self:_place()
		end)
	end
	Tween.Play(self.Popup, "Fast", { GroupTransparency = 0 })
	Tween.Play(self._shadow, "Fast", { Transparency = SHADOW_REST })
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
		PopupSurface.ChromeOut(self.Popup)
		Tween.Play(self.Popup, "Fast", { GroupTransparency = 1 })
		Tween.Play(self._shadow, "Fast", { Transparency = 1 })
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
		Tween.CancelAllUnder(self.Popup)
		unbindTree(self.Popup)
		self.Popup:Destroy()
		self.Popup = nil
	end
	self._itemViews = nil
	self._rows = nil
end

return Popover
