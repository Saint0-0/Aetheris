--[[
	Aetheris/Popups/DataTablePopUp.luau

	Modal data table used by Components/DataTable. The inline component is a
	compact field card; this popup carries the searchable, sortable rows and
	the optional per-row actions. Rows are virtualised into a small view pool,
	so a large table only ever builds the rows around the viewport.

	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Tween = require("../Utils/Tween")
local Icons = require("../Assets/Icons")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")

local UserInputService = game:GetService("UserInputService")

local DataTablePopUp = {}
DataTablePopUp.__index = DataTablePopUp

local CORNER_SHELL = 12
local CORNER_CARD = 8
local FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
local FALLBACK_ROW = Color3.fromRGB(46, 46, 46)
local FALLBACK_TEXT = Color3.fromRGB(255, 255, 255)

-- Close button hover, matching the changelog's icon timing.
local ICON_IN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ICON_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CLOSE_ICON = Icons["circle-x"] or "rbxassetid://76821953846248"

-- Authored at this geometry, then scaled to fit the window by computeFit.
local POPUP_WIDTH = 520
local POPUP_HEIGHT = 432
local SIDE_PAD = 16
local BASE_SCALE = 1.15
local SEARCH_WIDTH = 176
local CLOSE_SIZE = 28
local CLOSE_GAP = 8
-- The search field sits left of the close button in the header.
local SEARCH_INSET = SIDE_PAD + CLOSE_SIZE + CLOSE_GAP
local HEADER_INSET = SEARCH_INSET + SEARCH_WIDTH + 8
local HEADER_TOP = 62
local HEADER_H = 24
local BODY_TOP = HEADER_TOP + HEADER_H + 6
local BODY_BOTTOM = 16
local ROW_H = 34
local ROW_GAP = 2
local ACTION_GAP = 6
local DEFAULT_ACTION_W = 56
local ACTION_MIN_W = 44
local ACTION_MAX_W = 80
local DEFAULT_MAX_ACTIONS = 4
local HARD_MAX_ACTIONS = 8
local DEFAULT_MIN_COLUMN_W = 86
local MIN_COLUMN_W = 60
local MAX_COLUMN_W = 240
local CELL_GAP = 6
local OVERSCAN = 3
local SEARCH_DEBOUNCE = 0.12
local QUERY_CACHE_LIMIT = 8

-- Right-aligned action strip: N buttons, their gaps and the row padding.
local function actionInset(count, actionWidth)
	if count <= 0 then
		return 16
	end
	return 14 + count * actionWidth + (count - 1) * ACTION_GAP
end

-- Warn once per table when actions are dropped, never silently truncate.
local warnedActionTables = {}

local function warnDroppedActions(name, total, max)
	local key = tostring(name or "Data Table")
	if warnedActionTables[key] then
		return
	end
	warnedActionTables[key] = true
	warn(
		string.format(
			"[Aetheris] DataTable '%s' has %d actions but MaxActions is %d; dropping %d.",
			key,
			total,
			max,
			total - max
		)
	)
end

-- Actions is the multi-button form; Action stays as a one-item shorthand.
local function compileActions(content, maxActions, name)
	maxActions = math.clamp(tonumber(maxActions) or DEFAULT_MAX_ACTIONS, 1, HARD_MAX_ACTIONS)
	local list = {}
	local total = 0
	if type(content.Actions) == "table" then
		for _, entry in ipairs(content.Actions) do
			if type(entry) == "table" then
				total += 1
				if #list < maxActions then
					list[#list + 1] = entry
				end
			end
		end
	elseif type(content.Action) == "table" then
		total = 1
		list[1] = content.Action
	end
	if total > maxActions then
		warnDroppedActions(name or content.Title, total, maxActions)
	end
	return list
end

local function clamp(value, min, max)
	return math.max(min, math.min(max, value))
end

local function isDark(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) < 0.5
end

-- UIGradient.Color multiplies, so the ramp is a grey multiplier pair.
local function stampShellGradient(gradient, t)
	local base = (t and t.PopupBackgroundColor) or FALLBACK_POPUP
	local top = if isDark(base) then 0.9 else 0.96
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(top, top, top)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
end

local function accentText(color, onDark)
	if onDark then
		local h, s, v = color:ToHSV()
		return Color3.fromHSV(h, math.min(s, 0.75), math.max(v, 0.92))
	end
	return color:Lerp(Color3.new(0, 0, 0), 0.3)
end

local function tileFill(tint, base)
	if isDark(base) then
		return base:Lerp(tint, 0.4):Lerp(Color3.new(0, 0, 0), 0.35)
	end
	return base:Lerp(tint, 0.3)
end

local function stampHeaderTile(tile, glyph, t)
	local tint = (t and t.AccentColor) or Color3.fromRGB(96, 165, 250)
	local base = (t and t.PopupBackgroundColor) or FALLBACK_POPUP
	tile.BackgroundColor3 = tileFill(tint, base)
	glyph.ImageColor3 = accentText(tint, isDark(base))
end

local function addCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
	return corner
end

local function textAlignment(align)
	if align == "center" then
		return Enum.TextXAlignment.Center
	elseif align == "right" then
		return Enum.TextXAlignment.Right
	end
	return Enum.TextXAlignment.Left
end

local function formatValue(column, value)
	if value == nil then
		return column.EmptyText or "\u{2014}"
	end
	local formatter = column.Format
	if type(formatter) == "function" then
		local ok, text = pcall(formatter, value)
		return ok and tostring(text) or tostring(value)
	end
	if formatter == "percent" then
		local n = tonumber(value) or 0
		if math.abs(n) <= 1 then
			n *= 100
		end
		return string.format("%d%%", math.floor(n + 0.5))
	elseif formatter == "studs" then
		return string.format("%d studs", math.floor((tonumber(value) or 0) + 0.5))
	elseif formatter == "time" then
		local seconds = math.max(0, math.floor((tonumber(value) or 0) + 0.5))
		return string.format("%d:%02d", seconds // 60, seconds % 60)
	elseif formatter == "number" then
		local n = tonumber(value)
		if not n then
			return tostring(value)
		end
		local rounded = math.floor(n + 0.5)
		local text = tostring(math.abs(rounded))
		text = text:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
		if rounded < 0 then
			return "-" .. text
		end
		return text
	end
	return tostring(value)
end

local function resolveColor(column, value, row, fallback)
	local color = column.Color
	if type(color) == "function" then
		local ok, resolved = pcall(color, value, row)
		if ok and typeof(resolved) == "Color3" then
			return resolved
		end
	elseif typeof(color) == "Color3" then
		return color
	elseif type(color) == "string" then
		local ok, resolved = pcall(Color3.fromHex, color)
		if ok then
			return resolved
		end
	end
	return fallback
end

-- Builds the search text and caches display strings and resolved colours for rebinds.
local function rowSearchText(columns, row, display, colors, colorFallback)
	local parts = {}
	for index, column in ipairs(columns) do
		local value = row[column.Key]
		local text = formatValue(column, value)
		parts[index] = string.lower(text)
		if display then
			display[column.Key] = text
		end
		if colors and column.Color ~= nil then
			colors[column.Key] = resolveColor(column, value, row, colorFallback)
		end
	end
	return table.concat(parts, "\0")
end

local function columnsSignature(columns)
	local parts = {}
	for index, column in ipairs(columns) do
		parts[index] = table.concat({
			tostring(column.Key),
			tostring(column.Label),
			tostring(column.Weight),
			tostring(column.Align),
			tostring(column.Format),
			tostring(column.Color),
			tostring(column.EmptyText),
		}, "|")
	end
	return table.concat(parts, ";")
end

local function actionsSignature(actions)
	local parts = {}
	for index, entry in ipairs(actions) do
		parts[index] = tostring(entry.Label) .. "|" .. tostring(entry.Callback)
	end
	return table.concat(parts, ";")
end

-- Absolute column geometry inside the horizontally scrollable content.
local function computeLayouts(columns, viewportWidth, actionCount, actionWidth, minColumnWidth)
	local inset = actionInset(actionCount, actionWidth)
	local available = math.max(viewportWidth - inset, 0)
	local totalWeight = 0
	for _, column in ipairs(columns) do
		totalWeight += column.Weight
	end
	local widths = {}
	local sum = 0
	for index, column in ipairs(columns) do
		local fraction = if totalWeight > 0 then column.Weight / totalWeight else 0
		local width = math.max(minColumnWidth, available * fraction)
		widths[index] = width
		sum += width
	end
	local contentWidth = math.max(viewportWidth, sum + inset)
	local cells = {}
	local x = 0
	for index, column in ipairs(columns) do
		cells[index] = { Column = column, X = x, Width = widths[index] }
		x += widths[index]
	end
	return {
		Cells = cells,
		ContentWidth = contentWidth,
		Inset = inset,
	}
end

local function unbindTree(root)
	for _, descendant in ipairs(root:GetDescendants()) do
		ThemeManager.UnbindInstance(descendant)
	end
	ThemeManager.UnbindInstance(root)
end

function DataTablePopUp.new(parent, Settings, _cleanupCallback)
	Settings = Settings or {}
	local theme = ThemeManager.GetTheme(Settings.Theme)
	local self = setmetatable({}, DataTablePopUp)
	self._theme = theme
	self._parent = parent
	self._window = Settings.Window
	self._query = ""
	self._needle = ""
	self._columns = {}
	self._rows = {}
	self._rowById = {}
	self._visibleRows = {}
	-- Lowercased display text per row, rebuilt only when content changes.
	self._searchIndex = {}
	-- Cached cell text and colours, reused when a pooled row rebinds.
	self._displayIndex = {}
	self._colorIndex = {}
	self._searchIndexDirty = true
	-- Recent query results are memoized until the row set or its text changes.
	self._queryCache = {}
	self._queryCacheCount = 0
	-- The id map is rebuilt only when the row set changes.
	self._rowMapDirty = true
	self._contentVersion = nil
	self._subtitleText = nil
	self._actions = {}
	self._selectedId = nil
	self._selectedColor = nil
	self._maxActions = DEFAULT_MAX_ACTIONS
	self._actionWidth = DEFAULT_ACTION_W
	self._minColumnWidth = DEFAULT_MIN_COLUMN_W
	self._rowHeight = ROW_H
	self._rowGap = ROW_GAP
	self._rowColorTransparency = 0.82
	self._striped = true
	self._showHeader = true
	self._emptyText = "No rows yet"
	self._layouts = computeLayouts({}, POPUP_WIDTH - SIDE_PAD * 2, 0, DEFAULT_ACTION_W, DEFAULT_MIN_COLUMN_W)
	-- Views are keyed by viewport slot; _activeViews mirrors live rows by id.
	self._activeViews = {}
	self._viewsByIndex = {}
	self._viewByFrame = {}
	self._pool = {}
	self._structureKey = nil
	self._structureDirty = true
	self._contentDirty = true
	self._debugRowsCreated = 0
	self._debugRowRebinds = 0
	self._debugColumnBarsBuilt = 0

	local popup = Instance.new("CanvasGroup")
	popup.Name = UUID.Generate("DataTablePopup")
	popup.BorderSizePixel = 0
	popup.GroupTransparency = 1
	popup.BackgroundColor3 = (theme and theme.PopupBackgroundColor) or FALLBACK_POPUP
	popup.BackgroundTransparency = (theme and theme.PopupBackgroundTransparency) or 0.07
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.Size = UDim2.fromOffset(POPUP_WIDTH, POPUP_HEIGHT)
	popup.Position = UDim2.fromScale(0.5, 0.5)
	popup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	popup.Visible = false
	popup.Active = true
	popup.ZIndex = 12
	popup.Parent = parent
	self.Popup = popup

	ThemeManager.BindColor(popup, "BackgroundColor3", "PopupBackgroundColor")
	ThemeManager.BindTransparency(popup, "BackgroundTransparency", "PopupBackgroundTransparency")

	local shellGradient = Instance.new("UIGradient")
	stampShellGradient(shellGradient, theme)
	shellGradient.Parent = popup
	self._shellGradient = shellGradient

	local shadow = Instance.new("UIShadow")
	shadow.Color = (theme and theme.PopupShadowColor)
	shadow.BlurRadius = UDim.new(0, 20)
	shadow.Transparency = 1
	shadow.Parent = popup
	self._shadow = shadow

	addCorner(popup, UDim.new(0, CORNER_SHELL))
	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = popup
	self._scale = scale

	local headTile = Instance.new("Frame")
	headTile.Name = UUID.Static("HeaderTile")
	headTile.BorderSizePixel = 0
	headTile.Size = UDim2.fromOffset(30, 30)
	headTile.Position = UDim2.fromOffset(SIDE_PAD, 14)
	headTile.Parent = popup
	addCorner(headTile, UDim.new(0, 10))
	local headGlyph = Instance.new("ImageLabel")
	headGlyph.Name = UUID.Static("HeaderGlyph")
	headGlyph.BorderSizePixel = 0
	headGlyph.BackgroundTransparency = 1
	headGlyph.AnchorPoint = Vector2.new(0.5, 0.5)
	headGlyph.Position = UDim2.fromScale(0.5, 0.5)
	headGlyph.Size = UDim2.fromOffset(16, 16)
	headGlyph.Image = Icons["table"] or Icons["table-2"]
	headGlyph.Parent = headTile
	stampHeaderTile(headTile, headGlyph, theme)
	self._headTile = headTile
	self._headGlyph = headGlyph

	local header = Instance.new("TextLabel")
	header.Name = UUID.Static("Header")
	header.BorderSizePixel = 0
	header.TextSize = 14
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextYAlignment = Enum.TextYAlignment.Center
	header.TextTruncate = Enum.TextTruncate.AtEnd
	header.BackgroundTransparency = 1
	header.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	header.TextColor3 = (theme and theme.PopupTextColor) or FALLBACK_TEXT
	header.Size = UDim2.new(1, -(56 + HEADER_INSET), 0, 18)
	header.Position = UDim2.fromOffset(56, 10)
	header.Parent = popup
	header.Text = "Data"
	ThemeManager.BindColor(header, "TextColor3", "PopupTextColor")
	self.Header = header

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = UUID.Static("Subtitle")
	subtitle.BorderSizePixel = 0
	subtitle.BackgroundTransparency = 1
	subtitle.TextSize = 10
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextYAlignment = Enum.TextYAlignment.Center
	subtitle.TextTruncate = Enum.TextTruncate.AtEnd
	subtitle.FontFace = Constants.Font(Enum.FontWeight.Medium)
	subtitle.TextColor3 = (theme and theme.SecondaryTextColor) or Color3.fromRGB(200, 200, 200)
	subtitle.TextTransparency = 0.35
	subtitle.Size = UDim2.new(1, -(56 + HEADER_INSET), 0, 14)
	subtitle.Position = UDim2.fromOffset(56, 28)
	subtitle.Parent = popup
	ThemeManager.BindColor(subtitle, "TextColor3", "SecondaryTextColor")
	ThemeManager.BindTransparency(subtitle, "TextTransparency", "SecondaryTextTransparency")
	self._subtitle = subtitle

	-- Search field, pinned to the right of the header.
	local searchBox = Instance.new("Frame")
	searchBox.Name = UUID.Static("SearchBox")
	searchBox.BorderSizePixel = 0
	searchBox.BackgroundColor3 = (theme and theme.PopupNeutralColor) or FALLBACK_ROW
	searchBox.BackgroundTransparency = 0.55
	searchBox.AnchorPoint = Vector2.new(1, 0)
	searchBox.Position = UDim2.new(1, -SEARCH_INSET, 0, 16)
	searchBox.Size = UDim2.fromOffset(SEARCH_WIDTH, 28)
	searchBox.Parent = popup
	addCorner(searchBox, UDim.new(0, 8))
	ThemeManager.BindColor(searchBox, "BackgroundColor3", "PopupNeutralColor")

	local searchIcon = Instance.new("ImageLabel")
	searchIcon.Name = UUID.Static("SearchIcon")
	searchIcon.BorderSizePixel = 0
	searchIcon.BackgroundTransparency = 1
	searchIcon.AnchorPoint = Vector2.new(0, 0.5)
	searchIcon.Position = UDim2.new(0, 9, 0.5, 0)
	searchIcon.Size = UDim2.fromOffset(12, 12)
	searchIcon.Image = Icons["search"]
	searchIcon.ImageColor3 = (theme and theme.TertiaryColor) or Color3.fromRGB(150, 150, 150)
	searchIcon.Parent = searchBox
	ThemeManager.BindColor(searchIcon, "ImageColor3", "TertiaryColor")

	local searchField = Instance.new("TextBox")
	searchField.Name = UUID.Static("SearchField")
	searchField.BorderSizePixel = 0
	searchField.BackgroundTransparency = 1
	searchField.ClearTextOnFocus = false
	searchField.Text = ""
	searchField.PlaceholderText = "Search rows"
	searchField.PlaceholderColor3 = (theme and theme.TertiaryColor) or Color3.fromRGB(150, 150, 150)
	searchField.TextColor3 = (theme and theme.PopupTextColor) or FALLBACK_TEXT
	searchField.TextSize = 11
	searchField.TextXAlignment = Enum.TextXAlignment.Left
	searchField.FontFace = Constants.Font(Enum.FontWeight.Medium)
	searchField.Position = UDim2.fromOffset(25, 0)
	searchField.Size = UDim2.new(1, -33, 1, 0)
	searchField.Parent = searchBox
	ThemeManager.BindColor(searchField, "TextColor3", "PopupTextColor")
	ThemeManager.BindColor(searchField, "PlaceholderColor3", "TertiaryColor")
	self._searchField = searchField

	-- Close button mirrors the changelog's: a soft white circle with no stroke.
	local closeBtn = Instance.new("ImageButton")
	closeBtn.Name = UUID.Static("Close")
	closeBtn.BorderSizePixel = 0
	closeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	closeBtn.BackgroundTransparency = 0.92
	closeBtn.AutoButtonColor = false
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -SIDE_PAD, 0, 16)
	closeBtn.Size = UDim2.fromOffset(CLOSE_SIZE, CLOSE_SIZE)
	closeBtn.Parent = popup
	addCorner(closeBtn, UDim.new(1, 0))

	local closeIcon = Instance.new("ImageLabel")
	closeIcon.Name = UUID.Static("CloseIcon")
	closeIcon.BorderSizePixel = 0
	closeIcon.BackgroundTransparency = 1
	closeIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	closeIcon.Position = UDim2.fromScale(0.5, 0.5)
	closeIcon.Size = UDim2.fromOffset(16, 16)
	closeIcon.Image = CLOSE_ICON
	closeIcon.ImageColor3 = (theme and theme.PopupTextColor) or FALLBACK_TEXT
	closeIcon.ImageTransparency = 0.35
	closeIcon.Parent = closeBtn
	ThemeManager.BindColor(closeIcon, "ImageColor3", "PopupTextColor")

	closeBtn.MouseEnter:Connect(function()
		Tween.Play(closeBtn, ICON_IN, { BackgroundTransparency = 0.86 })
		Tween.Play(closeIcon, ICON_IN, { ImageTransparency = 0 })
	end)
	closeBtn.MouseLeave:Connect(function()
		Tween.Play(closeBtn, ICON_OUT, { BackgroundTransparency = 0.92 })
		Tween.Play(closeIcon, ICON_OUT, { ImageTransparency = 0.35 })
	end)
	closeBtn.MouseButton1Click:Connect(function()
		self:Close()
	end)

	-- Column header bar; a horizontal scroller synced to the body.
	local columnBar = Instance.new("ScrollingFrame")
	columnBar.Name = UUID.Static("ColumnBar")
	columnBar.BorderSizePixel = 0
	columnBar.BackgroundColor3 = (theme and theme.PopupNeutralColor) or FALLBACK_ROW
	columnBar.BackgroundTransparency = 0.7
	columnBar.Position = UDim2.fromOffset(SIDE_PAD, HEADER_TOP)
	columnBar.Size = UDim2.new(1, -SIDE_PAD * 2, 0, HEADER_H)
	columnBar.CanvasSize = UDim2.fromOffset(POPUP_WIDTH - SIDE_PAD * 2, HEADER_H)
	columnBar.ScrollingDirection = Enum.ScrollingDirection.X
	columnBar.ScrollBarThickness = 0
	columnBar.Active = false
	columnBar.Parent = popup
	addCorner(columnBar, UDim.new(0, 7))
	ThemeManager.BindColor(columnBar, "BackgroundColor3", "PopupNeutralColor")
	self._columnBar = columnBar
	self._headerViews = {}

	local bodyHeight = POPUP_HEIGHT - BODY_TOP - BODY_BOTTOM
	local body = Instance.new("ScrollingFrame")
	body.Name = UUID.Static("Body")
	body.BorderSizePixel = 0
	body.BackgroundTransparency = 1
	body.Active = true
	body.CanvasSize = UDim2.fromOffset(POPUP_WIDTH - SIDE_PAD * 2, 0)
	body.AutomaticCanvasSize = Enum.AutomaticSize.None
	body.ScrollingDirection = Enum.ScrollingDirection.XY
	-- Thin library scrollbar: hidden at rest, revealed while scrolling.
	body.ScrollBarThickness = 1
	body.ScrollBarImageTransparency = 1
	body.ScrollBarImageColor3 = (theme and theme.TertiaryColor) or Color3.fromRGB(150, 150, 150)
	body.Position = UDim2.fromOffset(SIDE_PAD, BODY_TOP)
	body.Size = UDim2.new(1, -SIDE_PAD * 2, 0, bodyHeight)
	body.Parent = popup
	ThemeManager.BindColor(body, "ScrollBarImageColor3", "TertiaryColor")
	self._body = body
	self._bodyHeight = bodyHeight

	-- Rows live in a clipped sibling overlay, not inside the ScrollingFrame.
	-- CanvasPosition updates are deferred, so direct children can show blank
	-- gaps during a fast scroll; offsetting a static canvas avoids that.
	local overlay = Instance.new("Frame")
	overlay.Name = UUID.Static("BodyOverlay")
	overlay.BorderSizePixel = 0
	overlay.BackgroundTransparency = 1
	overlay.Active = false
	overlay.ClipsDescendants = true
	overlay.Position = body.Position
	-- Leave the thin scrollbar uncovered on the right edge.
	overlay.Size = UDim2.new(
		body.Size.X.Scale,
		body.Size.X.Offset - body.ScrollBarThickness,
		body.Size.Y.Scale,
		body.Size.Y.Offset
	)
	overlay.ZIndex = 2
	overlay.Parent = popup
	self._bodyOverlay = overlay

	local bodyCanvas = Instance.new("Frame")
	bodyCanvas.Name = UUID.Static("BodyCanvas")
	bodyCanvas.BorderSizePixel = 0
	bodyCanvas.BackgroundTransparency = 1
	bodyCanvas.Active = false
	bodyCanvas.Position = UDim2.fromOffset(0, 0)
	bodyCanvas.Size = UDim2.fromOffset(body.AbsoluteSize.X, 0)
	bodyCanvas.Parent = overlay
	self._bodyCanvas = bodyCanvas

	local function syncBodyCanvas()
		local position = body.CanvasPosition
		local offset = UDim2.fromOffset(-position.X, -position.Y)
		if bodyCanvas.Position ~= offset then
			bodyCanvas.Position = offset
		end
	end
	self._syncBodyCanvas = syncBodyCanvas

	self._scrollConn = body:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if self._syncingScroll then
			return
		end
		local position = body.CanvasPosition
		self._syncingScroll = true
		columnBar.CanvasPosition = Vector2.new(position.X, 0)
		self._syncingScroll = false
		syncBodyCanvas()
		Tween.Play(body, "Fast", { ScrollBarImageTransparency = 0.5 })
		if self._scrollbarTimer then
			task.cancel(self._scrollbarTimer)
		end
		self._scrollbarTimer = task.delay(1.5, function()
			Tween.Play(body, "Fast", { ScrollBarImageTransparency = 1 })
			self._scrollbarTimer = nil
		end)
		self:_updateVisibleRows(false)
	end)

	-- Rows no longer have a full-width hit button, so the empty body keeps
	-- wheel/touch scrolling and a short tap maps back to the row slot.
	local tapStart = nil
	body.InputBegan:Connect(function(input)
		local inputType = input.UserInputType
		if inputType ~= Enum.UserInputType.MouseButton1 and inputType ~= Enum.UserInputType.Touch then
			return
		end
		tapStart = { Position = input.Position, Clock = os.clock(), Type = inputType }
	end)
	body.InputEnded:Connect(function(input)
		local start = tapStart
		if not start or input.UserInputType ~= start.Type then
			return
		end
		tapStart = nil
		if not self.OnRowClick then
			return
		end
		local delta = input.Position - start.Position
		if math.abs(delta.X) > 8 or math.abs(delta.Y) > 8 or os.clock() - start.Clock > 0.45 then
			return
		end
		local localX = input.Position.X - body.AbsolutePosition.X
		local localY = input.Position.Y - body.AbsolutePosition.Y
		if localX < 0 or localY < 0 or localX > body.AbsoluteSize.X - 4 or localY > body.AbsoluteSize.Y then
			return
		end
		local contentY = localY + body.CanvasPosition.Y
		local index = math.floor(contentY / (self._rowHeight + self._rowGap)) + 1
		local offset = contentY - (index - 1) * (self._rowHeight + self._rowGap)
		if offset > self._rowHeight then
			return
		end
		local row = self._visibleRows[index]
		if row and row._id ~= nil then
			self.OnRowClick(row._id, row)
		end
	end)

	local emptyLabel = Instance.new("TextLabel")
	emptyLabel.Name = UUID.Static("Empty")
	emptyLabel.BorderSizePixel = 0
	emptyLabel.BackgroundTransparency = 1
	emptyLabel.Text = "No rows yet"
	emptyLabel.TextSize = 12
	emptyLabel.FontFace = Constants.Font(Enum.FontWeight.Medium)
	emptyLabel.TextColor3 = (theme and theme.SecondaryTextColor) or Color3.fromRGB(200, 200, 200)
	emptyLabel.TextTransparency = 0.4
	emptyLabel.Position = UDim2.fromOffset(SIDE_PAD, BODY_TOP + bodyHeight / 2 - 10)
	emptyLabel.Size = UDim2.new(1, -SIDE_PAD * 2, 0, 20)
	emptyLabel.Visible = false
	emptyLabel.Parent = popup
	ThemeManager.BindColor(emptyLabel, "TextColor3", "SecondaryTextColor")
	ThemeManager.BindTransparency(emptyLabel, "TextTransparency", "SecondaryTextTransparency")
	self._emptyLabel = emptyLabel

	-- Derived values follow theme switches without rebuilding the popup.
	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme)
		self._theme = t
		stampShellGradient(shellGradient, t)
		stampHeaderTile(headTile, headGlyph, t)
		shadow.Color = t.PopupShadowColor or shadow.Color
		self:_paintAllActive()
	end
	self.ApplyTheme = function(_me, newTheme)
		applyTheme(newTheme)
	end
	ThemeManager.OnThemeApplied(applyTheme, popup)

	local function clearChildren(container)
		for _, child in ipairs(container:GetChildren()) do
			if child:IsA("GuiObject") then
				unbindTree(child)
				child:Destroy()
			end
		end
	end

	local function filteredRows()
		if self._query == "" then
			return self._rows
		end
		local cached = self._queryCache[self._query]
		if cached ~= nil then
			return cached
		end
		local needle = self._needle
		local index = self._searchIndex
		local matches = {}
		for _, row in ipairs(self._rows) do
			local text = index[row._id]
			if text and string.find(text, needle, 1, true) then
				matches[#matches + 1] = row
			end
		end
		if self._queryCacheCount >= QUERY_CACHE_LIMIT then
			table.clear(self._queryCache)
			self._queryCacheCount = 0
		end
		self._queryCache[self._query] = matches
		self._queryCacheCount += 1
		return matches
	end

	local function updateSubtitle(visibleCount)
		local total = #self._rows
		local rowsText = total == 1 and "1 row" or tostring(total) .. " rows"
		local columns = #self._columns
		local columnsText = columns == 1 and "1 column" or tostring(columns) .. " columns"
		local text
		if visibleCount ~= nil and visibleCount ~= total then
			text = string.format("%d of %d rows \u{00B7} %s", visibleCount, total, columnsText)
		else
			text = rowsText .. " \u{00B7} " .. columnsText
		end
		if text ~= self._subtitleText then
			self._subtitleText = text
			self._subtitle.Text = text
		end
	end
	self._updateSubtitle = updateSubtitle

	local function resetActionState(state)
		-- Skip the reset when the button never left its resting state.
		if not state.Dirty then
			return
		end
		state.Dirty = false
		state.Hovered = false
		state.Epoch = (state.Epoch or 0) + 1
		-- A recycled row may still have a click or hover tween in flight; cancel
		-- both before snapping the resting shade or it re-sticks.
		Tween.CancelAll(state.Scale)
		Tween.CancelAll(state.Button)
		if state.Scale.Scale ~= 1 then
			state.Scale.Scale = 1
		end
		if state.Button.Parent and state.Button.BackgroundTransparency ~= state.Base then
			state.Button.BackgroundTransparency = state.Base
		end
	end

	local function animateAction(button, entry)
		local buttonScale = Instance.new("UIScale")
		buttonScale.Scale = 1
		buttonScale.Parent = button
		local state = {
			Button = button,
			Scale = buttonScale,
			Base = 0.8,
			Hovered = false,
			Epoch = 0,
			Dirty = false,
		}
		local function restore()
			Tween.Play(buttonScale, "HoverOut", { Scale = 1 })
			Tween.Play(button, "Fast", { BackgroundTransparency = state.Base })
		end
		button.MouseEnter:Connect(function()
			state.Hovered = true
			state.Dirty = true
			Tween.Play(buttonScale, "HoverIn", { Scale = 1.03 })
			Tween.Play(button, "Fast", { BackgroundTransparency = 0.68 })
		end)
		button.MouseLeave:Connect(function()
			state.Hovered = false
			state.Dirty = true
			restore()
		end)
		button.MouseButton1Down:Connect(function()
			state.Dirty = true
			Tween.Play(buttonScale, "PressIn", { Scale = 0.95 })
			Tween.Play(button, "Fast", { BackgroundTransparency = 0.55 })
		end)
		button.MouseButton1Up:Connect(function()
			state.Dirty = true
			Tween.Play(buttonScale, "PressOut", { Scale = state.Hovered and 1.03 or 1 })
			Tween.Play(button, "Fast", { BackgroundTransparency = state.Hovered and 0.68 or state.Base })
		end)
		button.MouseButton1Click:Connect(function()
			state.Dirty = true
			-- Click flash: in fast, back to the resting/hover shade.
			Tween.Play(button, "Click", { BackgroundTransparency = 0.45 })
			local epoch = state.Epoch
			task.delay(0.12, function()
				if not button.Parent or state.Epoch ~= epoch then
					return
				end
				Tween.Play(button, "Release", {
					BackgroundTransparency = state.Hovered and 0.68 or state.Base,
				})
			end)
			-- The live view owns the row id, so a rebind never needs an attribute write.
			local view = self._viewByFrame[button.Parent]
			local id = view and view.Id or nil
			local row = id ~= nil and self._rowById[id] or nil
			if type(entry.Callback) == "function" then
				entry.Callback(id, row)
			elseif self.OnAction then
				self.OnAction(id, row)
			end
		end)
		return state
	end

	local function createRowView()
		local rowHeight = self._rowHeight
		local contentWidth = self._layouts.ContentWidth
		local frame = Instance.new("Frame")
		frame.Name = UUID.Generate("DataTablePopupRow")
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = (self._theme and self._theme.PopupNeutralColor) or FALLBACK_ROW
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.fromOffset(contentWidth, rowHeight)
		frame.Position = UDim2.fromOffset(0, 0)
		frame.Visible = false
		frame.Parent = bodyCanvas
		addCorner(frame, UDim.new(0, CORNER_CARD))

		local cells = Instance.new("Frame")
		cells.Name = UUID.Static("RowCells")
		cells.BorderSizePixel = 0
		cells.BackgroundTransparency = 1
		cells.Position = UDim2.fromOffset(8, 0)
		cells.Size = UDim2.new(1, -self._layouts.Inset, 1, 0)
		cells.Parent = frame

		local cellViews = {}
		for _, layout in ipairs(self._layouts.Cells) do
			local column = layout.Column
			local cell = Instance.new("TextLabel")
			cell.Name = UUID.Generate("DataTablePopupCell")
			cell.BackgroundTransparency = 1
			cell.BorderSizePixel = 0
			cell.FontFace = Constants.Font(Enum.FontWeight.Medium)
			cell.Text = ""
			cell.TextSize = 12
			cell.TextTruncate = Enum.TextTruncate.AtEnd
			cell.TextXAlignment = textAlignment(column.Align)
			cell.TextColor3 = (self._theme and self._theme.PopupTextColor) or FALLBACK_TEXT
			cell.TextTransparency = 0.15
			cell.Position = UDim2.fromOffset(layout.X, 0)
			cell.Size = UDim2.fromOffset(math.max(layout.Width - CELL_GAP, 10), rowHeight)
			cell.Parent = cells
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft = UDim.new(0, 3)
			pad.PaddingRight = UDim.new(0, 3)
			pad.Parent = cell
			if column.Color == nil then
				ThemeManager.BindColor(cell, "TextColor3", "PopupTextColor")
			end
			cellViews[#cellViews + 1] = { Label = cell, Column = column, Width = layout.Width }
		end

		local actionStates = {}
		local actionCount = #self._actions
		for actionIndex, entry in ipairs(self._actions) do
			local button = Instance.new("TextButton")
			button.Name = UUID.Generate("DataTablePopupAction")
			button.BorderSizePixel = 0
			button.AutoButtonColor = false
			button.AnchorPoint = Vector2.new(1, 0.5)
			button.Position =
				UDim2.new(1, -(6 + (actionCount - actionIndex) * (self._actionWidth + ACTION_GAP)), 0.5, 0)
			button.Size = UDim2.fromOffset(self._actionWidth, rowHeight - 10)
			button.BackgroundColor3 = (self._theme and self._theme.AccentColor) or Color3.fromRGB(96, 165, 250)
			button.BackgroundTransparency = 0.8
			button.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
			button.Text = entry.Label or "Action"
			button.TextSize = 11
			button.TextColor3 = (self._theme and self._theme.PopupTextColor) or FALLBACK_TEXT
			button.TextTransparency = 0.05
			button.TextTruncate = Enum.TextTruncate.AtEnd
			button.Parent = frame
			addCorner(button, UDim.new(0, 7))
			ThemeManager.BindColor(button, "BackgroundColor3", "AccentColor")
			ThemeManager.BindColor(button, "TextColor3", "PopupTextColor")
			actionStates[#actionStates + 1] = animateAction(button, entry)
		end

		frame.MouseEnter:Connect(function()
			local view = self._viewByFrame[frame]
			if not view then
				return
			end
			local row = self._rowById[view.Id]
			local selected = view.Id ~= nil and self._selectedId == view.Id
			if selected or (row and typeof(row._color) == "Color3") then
				return
			end
			view.Hovered = true
			self:_paintRow(view)
		end)
		frame.MouseLeave:Connect(function()
			local view = self._viewByFrame[frame]
			if not view or not view.Hovered then
				return
			end
			view.Hovered = false
			self:_paintRow(view)
		end)

		self._debugRowsCreated += 1
		return {
			Frame = frame,
			Cells = cellViews,
			ActionStates = actionStates,
			Hovered = false,
			Id = nil,
			Index = 0,
			Striped = false,
			BoundBackground = false,
		}
	end

	local function destroyView(view)
		if view and view.Frame then
			unbindTree(view.Frame)
			view.Frame:Destroy()
			self._viewByFrame[view.Frame] = nil
		end
	end
	self._destroyView = destroyView
	self._createRowView = createRowView
	self._resetActionState = resetActionState
	self._clearChildren = clearChildren
	self._filteredRows = filteredRows

	-- Search updates are debounced; visibility flips on pooled row frames, so a
	-- keystroke never destroys or rebuilds the table.
	searchField:GetPropertyChangedSignal("Text"):Connect(function()
		if self._suppressSearch then
			return
		end
		if self._searchTimer then
			task.cancel(self._searchTimer)
		end
		local text = searchField.Text
		self._searchTimer = task.delay(SEARCH_DEBOUNCE, function()
			self._searchTimer = nil
			self:_setQuery(text)
		end)
	end)

	return self
end

-- Paints one row from its live state instead of a captured resting value, so
-- hover/selection/theme changes can never leave a stale shade behind.
function DataTablePopUp:_paintRow(view)
	if not view or not view.Frame then
		return
	end
	local frame = view.Frame
	local row = view.Id ~= nil and self._rowById[view.Id] or nil
	local selected = view.Id ~= nil and self._selectedId == view.Id
	local color = row and row._color
	local theme = self._theme

	if selected then
		if view.BoundBackground then
			ThemeManager.Unbind(frame, "BackgroundColor3")
			view.BoundBackground = false
		end
		local selectedColor = self._selectedColor or (theme and theme.AccentColor) or Color3.fromRGB(96, 165, 250)
		if frame.BackgroundColor3 ~= selectedColor then
			frame.BackgroundColor3 = selectedColor
		end
		if frame.BackgroundTransparency ~= self._rowColorTransparency then
			frame.BackgroundTransparency = self._rowColorTransparency
		end
	elseif typeof(color) == "Color3" then
		if view.BoundBackground then
			ThemeManager.Unbind(frame, "BackgroundColor3")
			view.BoundBackground = false
		end
		if frame.BackgroundColor3 ~= color then
			frame.BackgroundColor3 = color
		end
		if frame.BackgroundTransparency ~= self._rowColorTransparency then
			frame.BackgroundTransparency = self._rowColorTransparency
		end
	else
		if not view.BoundBackground then
			ThemeManager.BindColor(frame, "BackgroundColor3", "PopupNeutralColor")
			view.BoundBackground = true
		end
		if theme and theme.PopupNeutralColor and frame.BackgroundColor3 ~= theme.PopupNeutralColor then
			frame.BackgroundColor3 = theme.PopupNeutralColor
		end
		local transparency = if view.Hovered then 0.86 elseif view.Striped then 0.93 else 1
		if frame.BackgroundTransparency ~= transparency then
			frame.BackgroundTransparency = transparency
		end
	end
end

function DataTablePopUp:_paintAllActive()
	for _, view in pairs(self._activeViews) do
		self:_paintRow(view)
	end
end

function DataTablePopUp:_bindView(view, row, index)
	local previousId = view.Id
	if previousId ~= nil and previousId ~= row._id then
		self._activeViews[previousId] = nil
	end
	view.Id = row._id
	self._activeViews[row._id] = view
	view.Index = index
	local striped = self._striped and index % 2 == 0
	if view.Striped ~= striped then
		view.Striped = striped
	end
	view.Hovered = false
	if not view.Frame.Visible then
		view.Frame.Visible = true
	end
	local position = UDim2.fromOffset(0, (index - 1) * (self._rowHeight + self._rowGap))
	if view.Frame.Position ~= position then
		view.Frame.Position = position
	end

	local fallbackText = (self._theme and self._theme.PopupTextColor) or FALLBACK_TEXT
	local display = self._displayIndex[row._id]
	local colors = self._colorIndex[row._id]
	for _, cellView in ipairs(view.Cells) do
		local column = cellView.Column
		local value = row[column.Key]
		local text = display and display[column.Key] or formatValue(column, value)
		if cellView.Label.Text ~= text then
			cellView.Label.Text = text
		end
		if column.Color ~= nil then
			local color = (colors and colors[column.Key]) or resolveColor(column, value, row, fallbackText)
			if cellView.Label.TextColor3 ~= color then
				cellView.Label.TextColor3 = color
			end
		end
	end
	if previousId ~= row._id then
		-- Only a new row resets its buttons; a moved view keeps its state.
		for _, state in ipairs(view.ActionStates) do
			self._resetActionState(state)
		end
	end
	self:_paintRow(view)
	self._debugRowRebinds += 1
end

function DataTablePopUp:_recycleView(view)
	if not view then
		return
	end
	if view.Id ~= nil then
		self._activeViews[view.Id] = nil
	end
	view.Id = nil
	view.Index = 0
	view.Hovered = false
	if view.Frame then
		view.Frame.Visible = false
	end
	for _, state in ipairs(view.ActionStates) do
		self._resetActionState(state)
	end
	self._pool[#self._pool + 1] = view
end

function DataTablePopUp:_updateVisibleRows(force)
	local rows = self._visibleRows
	local step = self._rowHeight + self._rowGap
	local viewport = self._bodyHeight
	if not self._body or viewport <= 0 then
		return
	end
	self:_syncBodyCanvas()
	local y = self._body.CanvasPosition.Y
	local first = math.max(1, math.floor(y / step) + 1 - OVERSCAN)
	local last = math.min(#rows, math.ceil((y + viewport) / step) + OVERSCAN)

	-- Views belong to viewport slots, so filter swaps rewrite content in place.
	local views = self._viewsByIndex
	local reusable = {}
	for index, view in pairs(views) do
		if index < first or index > last then
			views[index] = nil
			reusable[#reusable + 1] = view
		end
	end

	for index = first, last do
		local row = rows[index]
		local view = views[index]
		if not view then
			view = table.remove(reusable)
			if not view then
				view = table.remove(self._pool)
			end
			if not view then
				view = self:_createRowView()
				self._viewByFrame[view.Frame] = view
			end
			views[index] = view
		end
		if force or view.Id ~= row._id or view.Index ~= index then
			self:_bindView(view, row, index)
		elseif not view.Frame.Visible then
			view.Frame.Visible = true
		end
	end

	for _, view in ipairs(reusable) do
		self:_recycleView(view)
	end
end

function DataTablePopUp:_refreshRows(force)
	if self._rowMapDirty then
		self._rowMapDirty = false
		local byId = {}
		for index, row in ipairs(self._rows) do
			if row._id == nil then
				row._id = "row_" .. tostring(index)
			end
			byId[row._id] = row
		end
		self._rowById = byId
	end
	if self._searchIndexDirty then
		self._searchIndexDirty = false
		local index = {}
		local displayIndex = {}
		local colorIndex = {}
		local fallbackText = (self._theme and self._theme.PopupTextColor) or FALLBACK_TEXT
		for _, row in ipairs(self._rows) do
			local display = {}
			local colors = {}
			index[row._id] = rowSearchText(self._columns, row, display, colors, fallbackText)
			displayIndex[row._id] = display
			colorIndex[row._id] = colors
		end
		self._searchIndex = index
		self._displayIndex = displayIndex
		self._colorIndex = colorIndex
		table.clear(self._queryCache)
		self._queryCacheCount = 0
	end
	self._visibleRows = self._filteredRows()
	local count = #self._visibleRows
	local total = if count > 0 then count * self._rowHeight + (count - 1) * self._rowGap else 0
	local contentWidth = self._layouts.ContentWidth
	local bodySize = UDim2.fromOffset(contentWidth, math.max(total, 1))
	if self._body.CanvasSize ~= bodySize then
		self._body.CanvasSize = bodySize
	end
	local canvasSize = UDim2.fromOffset(contentWidth, math.max(total, 1))
	if self._bodyCanvas.Size ~= canvasSize then
		self._bodyCanvas.Size = canvasSize
	end
	local columnSize = UDim2.fromOffset(contentWidth, HEADER_H)
	if self._columnBar.CanvasSize ~= columnSize then
		self._columnBar.CanvasSize = columnSize
	end
	local emptyText = if self._query ~= "" then "No matches" else self._emptyText
	if self._emptyLabel.Text ~= emptyText then
		self._emptyLabel.Text = emptyText
	end
	if self._emptyLabel.Visible ~= (count == 0) then
		self._emptyLabel.Visible = count == 0
	end
	self._updateSubtitle(count)
	self:_updateVisibleRows(force == true)
end

function DataTablePopUp:_rebuildColumnBar()
	self._debugColumnBarsBuilt += 1
	self._headerViews = {}
	self._clearChildren(self._columnBar)
	local cellsInset = self._layouts.Inset
	local cells = Instance.new("Frame")
	cells.Name = UUID.Static("ColumnCells")
	cells.BorderSizePixel = 0
	cells.BackgroundTransparency = 1
	cells.Position = UDim2.fromOffset(8, 0)
	cells.Size = UDim2.fromOffset(math.max(self._layouts.ContentWidth - cellsInset, 10), HEADER_H)
	cells.Parent = self._columnBar

	for _, layout in ipairs(self._layouts.Cells) do
		local column = layout.Column
		local button = Instance.new("TextButton")
		button.Name = UUID.Generate("DataTableSortHeader")
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.BackgroundTransparency = 1
		button.Text = ""
		button.Position = UDim2.fromOffset(layout.X, 0)
		button.Size = UDim2.fromOffset(math.max(layout.Width - 4, 10), HEADER_H)
		button.Parent = cells

		local label = Instance.new("TextLabel")
		label.Name = UUID.Static("Label")
		label.BorderSizePixel = 0
		label.BackgroundTransparency = 1
		label.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
		label.Text = string.upper(tostring(column.Label))
		label.TextSize = 10
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.TextXAlignment = textAlignment(column.Align)
		label.TextColor3 = (self._theme and self._theme.SecondaryTextColor) or Color3.fromRGB(200, 200, 200)
		label.TextTransparency = 0.3
		label.Size = UDim2.new(1, -14, 1, 0)
		label.Parent = button
		ThemeManager.BindColor(label, "TextColor3", "SecondaryTextColor")
		ThemeManager.BindTransparency(label, "TextTransparency", "SecondaryTextTransparency")

		local arrow = Instance.new("ImageLabel")
		arrow.Name = UUID.Static("SortArrow")
		arrow.BorderSizePixel = 0
		arrow.BackgroundTransparency = 1
		arrow.AnchorPoint = Vector2.new(1, 0.5)
		arrow.Position = UDim2.new(1, -2, 0.5, 0)
		arrow.Size = UDim2.fromOffset(10, 10)
		arrow.Image = Icons["arrow-up"]
		arrow.ImageColor3 = (self._theme and self._theme.AccentColor) or Color3.fromRGB(96, 165, 250)
		arrow.Visible = false
		arrow.Parent = button
		ThemeManager.BindColor(arrow, "ImageColor3", "AccentColor")

		button.MouseEnter:Connect(function()
			Tween.Play(button, "Fast", { BackgroundTransparency = 0.9 })
		end)
		button.MouseLeave:Connect(function()
			Tween.Play(button, "Fast", { BackgroundTransparency = 1 })
		end)
		button.MouseButton1Click:Connect(function()
			if self.OnSort then
				self.OnSort(column.Key)
			end
		end)

		self._headerViews[column.Key] = { Button = button, Arrow = arrow }
	end
	self:_updateSortIndicators()
end

function DataTablePopUp:_updateSortIndicators()
	for key, view in pairs(self._headerViews) do
		local active = key == self._sortBy
		view.Arrow.Visible = active
		if active then
			view.Arrow.Image = if self._sortDescending then Icons["arrow-down"] else Icons["arrow-up"]
		end
	end
end

function DataTablePopUp:_ensureBuilt()
	local refreshed = false
	if self._structureDirty then
		self._structureDirty = false
		for _, view in pairs(self._viewsByIndex) do
			self:_destroyView(view)
		end
		table.clear(self._activeViews)
		table.clear(self._viewsByIndex)
		for _, view in ipairs(self._pool) do
			self:_destroyView(view)
		end
		table.clear(self._pool)
		self:_rebuildColumnBar()
		self._contentDirty = true
	end
	if self._contentDirty then
		self._contentDirty = false
		self:_refreshRows(true)
		refreshed = true
	end
	return refreshed
end

-- Applies a query without touching the search field.
function DataTablePopUp:ApplySearchQuery(text)
	local query = text or ""
	if query == self._query then
		return
	end
	self._query = query
	self._needle = string.lower(query)
	if self.IsOpen then
		local body = self._body
		if body and body.CanvasPosition.Y ~= 0 then
			body.CanvasPosition = Vector2.new(body.CanvasPosition.X, 0)
		end
		self:_refreshRows(false)
	end
end

function DataTablePopUp:_setQuery(text)
	self:ApplySearchQuery(text)
end

-- Programmatic query that also keeps the visible search box in sync.
function DataTablePopUp:SetSearchQuery(text)
	local query = text or ""
	if self._searchTimer then
		task.cancel(self._searchTimer)
		self._searchTimer = nil
	end
	if self._searchField and self._searchField.Text ~= query then
		self._suppressSearch = true
		self._searchField.Text = query
		self._suppressSearch = false
	end
	self:ApplySearchQuery(query)
end

function DataTablePopUp:UpdateRow(id, patch, contentVersion)
	local row = self._rowById[id]
	if not row or type(patch) ~= "table" then
		return false
	end
	for key, value in pairs(patch) do
		if key ~= "id" and key ~= "Id" and key ~= "_id" and key ~= "_seq" then
			row[key] = value
		end
	end
	-- Refresh this row's cached text and colours; a full rebuild is only needed on content changes.
	if self._searchIndex[id] ~= nil then
		local display = {}
		local colors = {}
		local fallbackText = (self._theme and self._theme.PopupTextColor) or FALLBACK_TEXT
		self._searchIndex[id] = rowSearchText(self._columns, row, display, colors, fallbackText)
		self._displayIndex[id] = display
		self._colorIndex[id] = colors
	else
		self._searchIndexDirty = true
	end
	-- The row's display text changed, so memoized matches may be stale.
	table.clear(self._queryCache)
	self._queryCacheCount = 0
	if contentVersion ~= nil then
		self._contentVersion = contentVersion
	end
	if self.IsOpen then
		if self._query ~= "" then
			local view = self._activeViews[id]
			local previousIndex = view and view.Index or nil
			self:_refreshRows(false)
			-- A row can keep its filtered index, so repaint that live frame explicitly.
			if view and self._activeViews[id] == view and view.Index == previousIndex then
				self:_bindView(view, row, view.Index)
			end
		else
			local view = self._activeViews[id]
			if view then
				self:_bindView(view, row, view.Index)
			end
		end
	end
	return true
end

function DataTablePopUp:SetRowColor(id, color)
	local row = self._rowById[id]
	if not row then
		return false
	end
	if color == nil then
		row._color = nil
	elseif typeof(color) == "Color3" then
		row._color = color
	else
		return false
	end
	local view = self._activeViews[id]
	if view then
		self:_paintRow(view)
	end
	return true
end

function DataTablePopUp:SetSelected(id)
	if id ~= nil and not self._rowById[id] then
		return false
	end
	local previous = self._selectedId
	self._selectedId = id
	if previous ~= nil then
		local view = self._activeViews[previous]
		if view then
			self:_paintRow(view)
		end
	end
	if id ~= nil then
		local view = self._activeViews[id]
		if view then
			self:_paintRow(view)
		end
	end
	return true
end

function DataTablePopUp:SetSort(key, descending)
	self._sortBy = key
	if descending ~= nil then
		self._sortDescending = descending == true
	end
	self:_updateSortIndicators()
	if self.IsOpen then
		self._body.CanvasPosition = Vector2.new(self._body.CanvasPosition.X, 0)
		self:_refreshRows(false)
	end
end

function DataTablePopUp:GetDebugStats()
	local active = 0
	for _ in pairs(self._activeViews) do
		active += 1
	end
	return {
		RowsCreated = self._debugRowsCreated,
		RowRebinds = self._debugRowRebinds,
		ColumnBarsBuilt = self._debugColumnBarsBuilt,
		PoolSize = #self._pool,
		ActiveRows = active,
		RowCount = #self._rows,
		VisibleRows = #self._visibleRows,
	}
end

function DataTablePopUp:ResetDebugStats()
	self._debugRowsCreated = 0
	self._debugRowRebinds = 0
	self._debugColumnBarsBuilt = 0
end

function DataTablePopUp:SetContent(content)
	content = content or {}
	local me = self
	local rows = content.Rows or {}
	local columns = content.Columns or {}
	-- A content version skips the search rebuild; otherwise fall back to row identity.
	local version = content.ContentVersion
	if version ~= nil then
		if version ~= me._contentVersion then
			me._contentVersion = version
			me._searchIndexDirty = true
			me._rowMapDirty = true
		end
	else
		local previous = me._rows
		local sameRows = #previous == #rows
		if sameRows then
			for index = 1, #rows do
				if rows[index] ~= previous[index] then
					sameRows = false
					break
				end
			end
		end
		if not sameRows then
			me._searchIndexDirty = true
			me._rowMapDirty = true
		end
		if columns ~= me._columns then
			me._searchIndexDirty = true
		end
	end
	me._title = content.Title or "Data"
	me._columns = columns
	me._rows = rows
	me._sortBy = content.SortBy
	me._sortDescending = content.SortDescending == true
	me:_updateSortIndicators()
	me._maxActions = clamp(tonumber(content.MaxActions) or DEFAULT_MAX_ACTIONS, 1, HARD_MAX_ACTIONS)
	me._actions = compileActions(content, me._maxActions, me._title)
	me._actionWidth = clamp(tonumber(content.ActionWidth) or DEFAULT_ACTION_W, ACTION_MIN_W, ACTION_MAX_W)
	me._minColumnWidth = clamp(tonumber(content.MinColumnWidth) or DEFAULT_MIN_COLUMN_W, MIN_COLUMN_W, MAX_COLUMN_W)
	me._selectedId = content.SelectedId
	me._selectedColor = typeof(content.SelectedColor) == "Color3" and content.SelectedColor or nil
	me._emptyText = content.EmptyText or "No rows yet"
	me._rowColorTransparency = content.RowColorTransparency or 0.82
	me._striped = content.Striped ~= false
	me._rowHeight = clamp(tonumber(content.RowHeight) or ROW_H, 20, 60)
	me._rowGap = clamp(tonumber(content.RowGap) or ROW_GAP, 0, 16)
	me._showHeader = content.ShowHeader ~= false
	me.Header.Text = me._title
	me._columnBar.Visible = me._showHeader
	me._layouts =
		computeLayouts(me._columns, POPUP_WIDTH - SIDE_PAD * 2, #me._actions, me._actionWidth, me._minColumnWidth)

	local structureKey = table.concat({
		columnsSignature(me._columns),
		actionsSignature(me._actions),
		tostring(me._actionWidth),
		tostring(me._minColumnWidth),
		tostring(me._rowHeight),
		tostring(me._rowGap),
		tostring(me._maxActions),
	}, "||")
	if structureKey ~= me._structureKey then
		me._structureKey = structureKey
		me._structureDirty = true
	end

	-- The card grows with the row count up to the caller's MaxRows, then the
	-- body scrolls. The window height caps it too, so a long table never
	-- shrinks the whole popup to unreadable text.
	local step = me._rowHeight + me._rowGap
	local chrome = BODY_TOP + BODY_BOTTOM
	local areaHeight = self._parent and self._parent.AbsoluteSize.Y or 0
	local authoredBudget = if areaHeight > 0 then (areaHeight - 40) / BASE_SCALE else POPUP_HEIGHT
	local fitRows = math.max(1, math.floor((authoredBudget - chrome + me._rowGap) / step))
	local maxRows = tonumber(content.MaxRows) or 10
	local visibleRows = clamp(math.min(#me._rows, maxRows), 1, fitRows)
	local cardBodyHeight = visibleRows * me._rowHeight + math.max(0, visibleRows - 1) * me._rowGap
	local height = chrome + cardBodyHeight
	if me.Popup.Size.Y.Offset ~= height then
		me.Popup.Size = UDim2.fromOffset(POPUP_WIDTH, height)
	end
	if me._bodyHeight ~= cardBodyHeight then
		me._body.Size = UDim2.new(1, -SIDE_PAD * 2, 0, cardBodyHeight)
		me._bodyOverlay.Size = UDim2.new(1, -SIDE_PAD * 2 - me._body.ScrollBarThickness, 0, cardBodyHeight)
		me._bodyHeight = cardBodyHeight
		me._emptyLabel.Position = UDim2.fromOffset(SIDE_PAD, BODY_TOP + cardBodyHeight / 2 - 10)
	end

	if me.IsOpen then
		-- A content refresh already force-binds and paints, so only refresh a no-op build.
		if not me:_ensureBuilt() then
			me:_refreshRows(true)
		end
	else
		me._contentDirty = true
		me._updateSubtitle(nil)
		me._emptyLabel.Text = if me._query ~= "" then "No matches" else me._emptyText
		me._emptyLabel.Visible = #me._rows == 0
	end
end

function DataTablePopUp:_connectOutsideClick()
	if self._outsideConn then
		return
	end
	self._outsideConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		local inputType = input.UserInputType
		if inputType ~= Enum.UserInputType.MouseButton1 and inputType ~= Enum.UserInputType.Touch then
			return
		end
		if not self.IsOpen or not self.Popup or not self.Popup.Visible then
			return
		end
		local p = input.Position
		local pos = self.Popup.AbsolutePosition
		local size = self.Popup.AbsoluteSize
		local inside = p.X >= pos.X and p.X <= pos.X + size.X and p.Y >= pos.Y and p.Y <= pos.Y + size.Y
		if not inside then
			local playerGui = self.Popup:FindFirstAncestorOfClass("PlayerGui")
			if playerGui then
				for _, obj in ipairs(playerGui:GetGuiObjectsAtPosition(p.X, p.Y)) do
					if obj == self.Popup or obj:IsDescendantOf(self.Popup) then
						inside = true
						break
					end
				end
			end
		end
		if not inside then
			self:Close()
		end
	end)
end

function DataTablePopUp:_disconnectOutsideClick()
	if self._outsideConn then
		self._outsideConn:Disconnect()
		self._outsideConn = nil
	end
end

function DataTablePopUp:Open()
	local me = self
	if not me.Popup then
		return
	end
	if me._window and me._window._claimPopup then
		me._window:_claimPopup(me)
	end
	if me._hideTimer then
		task.cancel(me._hideTimer)
		me._hideTimer = nil
	end
	me.IsOpen = true
	-- Each open starts from an unfiltered list and the top-left corner.
	if me._searchTimer then
		task.cancel(me._searchTimer)
		me._searchTimer = nil
	end
	if me._query ~= "" then
		me._query = ""
		me._needle = ""
		me._suppressSearch = true
		me._searchField.Text = ""
		me._suppressSearch = false
	end
	me:_ensureBuilt()
	me._body.CanvasPosition = Vector2.new(0, 0)
	me._columnBar.CanvasPosition = Vector2.new(0, 0)

	local area = me._parent and me._parent.AbsoluteSize or Vector2.new(0, 0)
	local fit = BASE_SCALE
	if area.X > 0 and area.Y > 0 then
		local cardHeight = me.Popup.Size.Y.Offset
		fit = clamp(
			math.min((area.X - 24) / (POPUP_WIDTH * BASE_SCALE), (area.Y - 24) / (cardHeight * BASE_SCALE)),
			0.35,
			1
		) * BASE_SCALE
	end
	-- The scale is applied while the popup is still hidden. Animating it
	-- re-rasterises the labels, which reads as text snapping to a new size.
	me._scale.Scale = fit
	me.Popup.Visible = true
	me.Popup.GroupTransparency = 1
	me:_updateVisibleRows(true)
	Tween.Play(me.Popup, "Fast", { GroupTransparency = 0 })
	Tween.Play(me._shadow, "Fast", { Transparency = 0.5 })
	me:_connectOutsideClick()
end

function DataTablePopUp:Close()
	local me = self
	if not me.Popup or not me.IsOpen then
		return
	end
	me.IsOpen = false
	if me._searchTimer then
		task.cancel(me._searchTimer)
		me._searchTimer = nil
	end
	if me._window and me._window._activePopUp == me then
		me._window._activePopUp = nil
	end
	me:_disconnectOutsideClick()
	if me._searchField then
		me._searchField:ReleaseFocus()
	end
	if me._hideTimer then
		task.cancel(me._hideTimer)
	end
	Tween.Play(me.Popup, "Fast", { GroupTransparency = 1 })
	Tween.Play(me._shadow, "Fast", { Transparency = 1 })
	me._hideTimer = task.delay(0.35, function()
		if not me.IsOpen and me.Popup then
			me.Popup.Visible = false
		end
		me._hideTimer = nil
	end)
end

function DataTablePopUp:Hide()
	self:Close()
end

function DataTablePopUp:Dismiss()
	self:Close()
end

function DataTablePopUp:Destroy()
	local me = self
	me:_disconnectOutsideClick()
	if me._scrollConn then
		me._scrollConn:Disconnect()
		me._scrollConn = nil
	end
	if me._scrollbarTimer then
		task.cancel(me._scrollbarTimer)
		me._scrollbarTimer = nil
	end
	if me._hideTimer then
		task.cancel(me._hideTimer)
		me._hideTimer = nil
	end
	if me._searchTimer then
		task.cancel(me._searchTimer)
		me._searchTimer = nil
	end
	for _, view in pairs(me._viewsByIndex) do
		me:_destroyView(view)
	end
	table.clear(me._activeViews)
	table.clear(me._viewsByIndex)
	for _, view in ipairs(me._pool) do
		me:_destroyView(view)
	end
	table.clear(me._pool)
	if me.Popup then
		unbindTree(me.Popup)
		me.Popup:Destroy()
		me.Popup = nil
	end
end

return DataTablePopUp
