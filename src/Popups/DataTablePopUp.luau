--[[
	Aetheris/Popups/DataTablePopUp.luau

	Modal data table used by Components/DataTable: searchable, sortable rows
	and optional per-row actions. Rows are virtualised into a view pool.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local LayoutBatch = require("../Utils/LayoutBatch")
local Tween = require("../Utils/Tween")
local IconProvider = require("../Utils/IconProvider")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")
local PopupSurface = require("../Utils/PopupSurface")
local ScrollBar = require("../Utils/ScrollBar")

local UserInputService = game:GetService("UserInputService")

local DataTablePopUp = {}
DataTablePopUp.__index = DataTablePopUp

local CORNER_SHELL = 20
local CORNER_CARD = 10
local FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
local FALLBACK_ROW = Color3.fromRGB(46, 46, 46)
local FALLBACK_TEXT = Color3.fromRGB(255, 255, 255)
local FALLBACK_SECONDARY = Color3.fromRGB(200, 200, 200)
local FALLBACK_ACCENT = Color3.fromRGB(96, 165, 250)

-- The custom scrollbar overlays the right edge; rows stop short of it.
local SCROLL_GUTTER = ScrollBar.THICKNESS + 4

local ICON_IN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ICON_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local HOVER_INFO = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local CLOSE_ICON = IconProvider.Get("x", "circle-x") or "rbxassetid://110786993356448"
local CLEAR_ICON = IconProvider.Get("undo", "undo-2") or CLOSE_ICON

local POPUP_WIDTH = 520
local POPUP_WIDTH_BONUS = 90
local POPUP_MIN_WIDTH = 410
local POPUP_MAX_WIDTH = 458
local POPUP_HEIGHT = 432
local SIDE_PAD = 16
local HEADER_TILE = 30
local HEADER_TILE_TOP = 10
local HEADER_TITLE_X = SIDE_PAD + HEADER_TILE + 10
local TITLE_TOP = 8
local SUBTITLE_TOP = 26
local DIVIDER_Y = 48
local SEARCH_HEIGHT = 30
local SEARCH_WIDTH = 176
local SEARCH_MIN_W = 120
local SEARCH_GAP = 8
local TITLE_MIN_W = 80
local SEARCH_ICON_X = 11
local SEARCH_INPUT_X = 32
local SEARCH_INPUT_RIGHT = 32
local CLEAR_SIZE = 26
local CLEAR_RIGHT = 4
local CLEAR_ICON_SIZE = 11
local CLOSE_SIZE = 30
local CLOSE_GAP = 8
local SEARCH_INSET = SIDE_PAD + CLOSE_SIZE + CLOSE_GAP
local MAX_POPUP_HEIGHT = 480
local HEADER_TOP = 56
local HEADER_H = 26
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

local SHADOW_BLUR = 40
local SHADOW_OFFSET_Y = 12
local SHADOW_REST = 0.28
local SEARCH_BG_REST = 0.04
local SEARCH_BG_FOCUS = 0
local SEARCH_STROKE_FOCUS = 0.55
local SEARCH_STROKE_FALLBACK = 0.9
local SEARCH_ICON_REST = 0.25
local SEARCH_ICON_FOCUS = 0.08
local SEARCH_TEXT_REST = 0
local CLEAR_BG_REST = 1
local CLEAR_BG_HOVER = 0.9
local CLEAR_ICON_REST = 0.05
local CLOSE_BG_REST = 0.55
local CLOSE_BG_HOVER = 0.4
local CLOSE_ICON_REST = 0.3
local CLOSE_ICON_HOVER = 0
local DIVIDER_REST = 0.86
local COLUMN_BAR_REST = 0.62
local SORT_HOVER = 0.55
local CELL_TEXT_REST = 0.08
local ROW_NEUTRAL_REST = 0.72
local ROW_NEUTRAL_STRIPED = 0.84
local ROW_NEUTRAL_HOVER = 0.5
local SCROLL_HINT_SIZE = 22
local SCROLL_HINT_INSET = 6
local SCROLL_HINT_ICON_SIZE = 12
local SCROLL_HINT_BG_REST = 0.08
local SCROLL_HINT_ICON_REST = 0.08

local function actionInset(count, actionWidth)
	if count <= 0 then
		return 16
	end
	return 14 + count * actionWidth + (count - 1) * ACTION_GAP
end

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

-- Title and search share the header row; across the 410..458 px popup width the
-- search field holds its 176 px maximum and the title takes the remaining 116..164 px.
local function headerWidths(width)
	local available = math.max(width - HEADER_TITLE_X - SEARCH_INSET - SEARCH_GAP, 0)
	local searchWidth = clamp(available - TITLE_MIN_W, SEARCH_MIN_W, SEARCH_WIDTH)
	local titleWidth = math.max(available - searchWidth, 0)
	return titleWidth, searchWidth
end

local function isDark(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) < 0.5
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

local function actionFill(tint, base, hovered, pressed)
	if isDark(base) then
		if pressed then
			return base:Lerp(tint, 0.72):Lerp(Color3.new(0, 0, 0), 0.16)
		elseif hovered then
			return base:Lerp(tint, 0.56):Lerp(Color3.new(0, 0, 0), 0.22)
		end
		return base:Lerp(tint, 0.42):Lerp(Color3.new(0, 0, 0), 0.32)
	end
	if pressed then
		return base:Lerp(tint, 0.42)
	elseif hovered then
		return base:Lerp(tint, 0.3)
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
	return (theme and theme.PopupNeutralColor) or FALLBACK_ROW
end

local function themeAccent(theme)
	return (theme and (theme.AccentColor or theme.PrimaryColor)) or FALLBACK_ACCENT
end

local function themeSecondary(theme)
	return (theme and theme.SecondaryTextColor) or FALLBACK_SECONDARY
end

local function titleTransparency(theme)
	return math.clamp(((theme and theme.PopupTextTransparency) or 0.2) * 0.5, 0.02, 0.25)
end

local function descriptionTransparency(theme)
	return (theme and theme.SecondaryTextTransparency) or 0.35
end

-- Hub/Plugins-tab search bar recipe: card fill shifted toward the input colour.
local function searchFieldColor(theme)
	local base = themeBase(theme)
	local card = base:Lerp(themeText(theme), if isDark(base) then 0.07 else 0.02)
	return card:Lerp((theme and theme.InputBackgroundColor) or base, 0.5)
end

local function searchStrokeColor(theme)
	return (theme and theme.StrokeColor) or Color3.fromRGB(255, 255, 255)
end

local function searchStrokeRest(theme)
	return (theme and theme.StrokeTransparency) or SEARCH_STROKE_FALLBACK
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

local function rowSearchText(columns, row, display, colors)
	local parts = {}
	for index, column in ipairs(columns) do
		local value = row[column.Key]
		local text = formatValue(column, value)
		parts[index] = string.lower(text)
		if display then
			display[column.Key] = text
		end
		if colors and column.Color ~= nil then
			local resolved = resolveColor(column, value, row, nil)
			if resolved ~= nil then
				colors[column.Key] = resolved
			end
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
	self._searchFocused = false
	self._columns = {}
	self._rows = {}
	self._rowById = {}
	self._visibleRows = {}
	self._searchIndex = {}
	self._displayIndex = {}
	self._colorIndex = {}
	self._searchIndexDirty = true
	self._queryCache = {}
	self._queryCacheCount = 0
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
	self._popupWidth = POPUP_WIDTH
	self._layouts = computeLayouts({}, POPUP_WIDTH - SIDE_PAD * 2, 0, DEFAULT_ACTION_W, DEFAULT_MIN_COLUMN_W)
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
	popup.BackgroundColor3 = themeBase(theme)
	-- R29.5: the card stays opaque at rest.
	popup.BackgroundTransparency = 0
	-- DataTable reads wider than the shared shell: same 61.1% scale plus 90 px.
	local popupConstraint = PopupSurface.FitShell(popup)
	-- The row canvas sits deep inside the clipping body; AutomaticSize counts
	-- clipped descendants and would inflate the shell, so SetContent sizes it.
	popup.AutomaticSize = Enum.AutomaticSize.None
	popup.Size = UDim2.new(0.611, POPUP_WIDTH_BONUS, 0, POPUP_HEIGHT)
	popupConstraint.MinSize = Vector2.new(POPUP_MIN_WIDTH, 0)
	popupConstraint.MaxSize = Vector2.new(POPUP_MAX_WIDTH, MAX_POPUP_HEIGHT)
	popup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	popup.Visible = false
	popup.Active = true
	popup.ZIndex = 12
	popup.Parent = parent
	self.Popup = popup

	local shellGradient = Instance.new("UIGradient")
	stampGlassGradient(shellGradient, theme)
	shellGradient.Parent = popup
	self._shellGradient = shellGradient

	local shadow = Instance.new("UIShadow")
	shadow.Color = (theme and (theme.PopupShadowColor or theme.NotificationShadowColor)) or Color3.new(0, 0, 0)
	shadow.BlurRadius = UDim.new(0, SHADOW_BLUR)
	shadow.Offset = UDim2.fromOffset(0, SHADOW_OFFSET_Y)
	shadow.Transparency = 1
	shadow.Parent = popup
	self._shadow = shadow

	addCorner(popup, UDim.new(0, CORNER_SHELL))

	local aura = Instance.new("Frame")
	aura.Name = UUID.Static("Aura")
	aura.BorderSizePixel = 0
	aura.BackgroundColor3 = themeAccent(theme)
	aura.BackgroundTransparency = 0
	-- Offset height matches Content; SetContent syncs it to the visible row area.
	aura.Size = UDim2.new(1, 0, 0, POPUP_HEIGHT)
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
	content.Size = UDim2.new(1, 0, 0, POPUP_HEIGHT)
	content.Position = UDim2.fromOffset(0, 0)
	content.ZIndex = 13
	content.Parent = popup
	self._content = content

	local _, searchWidth = headerWidths(POPUP_WIDTH)
	local headTile = Instance.new("Frame")
	headTile.Name = UUID.Static("HeaderTile")
	headTile.BorderSizePixel = 0
	headTile.Size = UDim2.fromOffset(HEADER_TILE, HEADER_TILE)
	headTile.Position = UDim2.fromOffset(SIDE_PAD, HEADER_TILE_TOP)
	headTile.Parent = content
	addCorner(headTile, UDim.new(1, 0))
	local tileSheen = Instance.new("UIGradient")
	tileSheen.Rotation = 90
	tileSheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(0.82, 0.82, 0.82)),
	})
	tileSheen.Parent = headTile
	local headGlyph = Instance.new("ImageLabel")
	headGlyph.Name = UUID.Static("HeaderGlyph")
	headGlyph.BorderSizePixel = 0
	headGlyph.BackgroundTransparency = 1
	headGlyph.AnchorPoint = Vector2.new(0.5, 0.5)
	headGlyph.Position = UDim2.fromScale(0.5, 0.5)
	headGlyph.Size = UDim2.fromOffset(14, 14)
	IconProvider.Apply(headGlyph, "table", "table-2")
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
	header.TextColor3 = themeText(theme)
	header.TextTransparency = titleTransparency(theme)
	header.Size = UDim2.new(1, -(HEADER_TITLE_X + SEARCH_INSET + searchWidth + SEARCH_GAP), 0, 18)
	header.Position = UDim2.fromOffset(HEADER_TITLE_X, TITLE_TOP)
	header.Parent = content
	header.Text = "Data"
	self.Header = header

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = UUID.Static("Subtitle")
	subtitle.BorderSizePixel = 0
	subtitle.BackgroundTransparency = 1
	subtitle.TextSize = 11
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextYAlignment = Enum.TextYAlignment.Center
	subtitle.TextTruncate = Enum.TextTruncate.AtEnd
	subtitle.FontFace = Constants.Font(Enum.FontWeight.Medium)
	subtitle.TextColor3 = themeSecondary(theme)
	subtitle.TextTransparency = descriptionTransparency(theme)
	subtitle.Size = UDim2.new(1, -(HEADER_TITLE_X + SEARCH_INSET + searchWidth + SEARCH_GAP), 0, 14)
	subtitle.Position = UDim2.fromOffset(HEADER_TITLE_X, SUBTITLE_TOP)
	subtitle.Parent = content
	self._subtitle = subtitle

	local searchBox = Instance.new("Frame")
	searchBox.Name = UUID.Static("SearchBox")
	searchBox.BorderSizePixel = 0
	searchBox.BackgroundColor3 = searchFieldColor(theme)
	searchBox.BackgroundTransparency = SEARCH_BG_REST
	searchBox.AnchorPoint = Vector2.new(1, 0)
	searchBox.Position = UDim2.new(1, -SEARCH_INSET, 0, HEADER_TILE_TOP)
	searchBox.Size = UDim2.fromOffset(searchWidth, SEARCH_HEIGHT)
	searchBox.Parent = content
	addCorner(searchBox, UDim.new(0, CORNER_CARD))
	self._searchBox = searchBox

	local searchStroke = Instance.new("UIStroke")
	searchStroke.Name = UUID.Static("SearchStroke")
	searchStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	searchStroke.Color = searchStrokeColor(theme)
	searchStroke.Thickness = 1
	searchStroke.Transparency = searchStrokeRest(theme)
	searchStroke.Parent = searchBox
	self._searchStroke = searchStroke

	local searchIcon = Instance.new("ImageLabel")
	searchIcon.Name = UUID.Static("SearchIcon")
	searchIcon.BorderSizePixel = 0
	searchIcon.BackgroundTransparency = 1
	searchIcon.AnchorPoint = Vector2.new(0, 0.5)
	searchIcon.Position = UDim2.new(0, SEARCH_ICON_X, 0.5, 0)
	searchIcon.Size = UDim2.fromOffset(14, 14)
	IconProvider.Apply(searchIcon, "search")
	searchIcon.ImageColor3 = themeSecondary(theme)
	searchIcon.ImageTransparency = SEARCH_ICON_REST
	searchIcon.Parent = searchBox

	local searchField = Instance.new("TextBox")
	searchField.Name = UUID.Static("SearchField")
	searchField.BorderSizePixel = 0
	searchField.BackgroundTransparency = 1
	searchField.ClearTextOnFocus = false
	searchField.Text = ""
	searchField.PlaceholderText = "Search rows"
	searchField.PlaceholderColor3 = themeSecondary(theme)
	searchField.TextColor3 = themeText(theme)
	searchField.TextTransparency = SEARCH_TEXT_REST
	searchField.TextSize = 12
	searchField.TextXAlignment = Enum.TextXAlignment.Left
	searchField.TextTruncate = Enum.TextTruncate.AtEnd
	searchField.FontFace = Constants.Font(Enum.FontWeight.Medium)
	searchField.Position = UDim2.fromOffset(SEARCH_INPUT_X, 0)
	searchField.Size = UDim2.new(1, -(SEARCH_INPUT_X + SEARCH_INPUT_RIGHT), 1, 0)
	searchField.Parent = searchBox
	self._searchField = searchField

	local clearBtn = Instance.new("ImageButton")
	clearBtn.Name = UUID.Static("SearchClear")
	clearBtn.BorderSizePixel = 0
	clearBtn.BackgroundColor3 = themeText(theme)
	clearBtn.BackgroundTransparency = CLEAR_BG_REST
	clearBtn.AutoButtonColor = false
	clearBtn.AnchorPoint = Vector2.new(1, 0.5)
	clearBtn.Position = UDim2.new(1, -CLEAR_RIGHT, 0.5, 0)
	clearBtn.Size = UDim2.fromOffset(CLEAR_SIZE, CLEAR_SIZE)
	clearBtn.Visible = false
	clearBtn.Parent = searchBox
	addCorner(clearBtn, UDim.new(1, 0))
	self._clearBtn = clearBtn

	local clearIcon = Instance.new("ImageLabel")
	clearIcon.Name = UUID.Static("SearchClearIcon")
	clearIcon.BorderSizePixel = 0
	clearIcon.BackgroundTransparency = 1
	clearIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	clearIcon.Position = UDim2.fromScale(0.5, 0.5)
	clearIcon.Size = UDim2.fromOffset(CLEAR_ICON_SIZE, CLEAR_ICON_SIZE)
	clearIcon.Image = CLEAR_ICON
	clearIcon.ImageColor3 = themeSecondary(theme)
	clearIcon.ImageTransparency = CLEAR_ICON_REST
	clearIcon.Parent = clearBtn

	searchField.Focused:Connect(function()
		self._searchFocused = true
		if not self.IsOpen then
			return
		end
		Tween.Play(searchBox, "Click", { BackgroundTransparency = SEARCH_BG_FOCUS })
		Tween.Play(searchStroke, "Click", { Transparency = SEARCH_STROKE_FOCUS })
		Tween.Play(searchIcon, "Click", { ImageTransparency = SEARCH_ICON_FOCUS })
	end)
	searchField.FocusLost:Connect(function()
		self._searchFocused = false
		if not self.IsOpen then
			return
		end
		local liveTheme = ThemeManager.GetTheme(self._theme) or self._theme
		Tween.Play(searchBox, "Click", { BackgroundTransparency = SEARCH_BG_REST })
		Tween.Play(searchStroke, "Click", { Transparency = searchStrokeRest(liveTheme) })
		Tween.Play(searchIcon, "Click", { ImageTransparency = SEARCH_ICON_REST })
	end)
	clearBtn.MouseEnter:Connect(function()
		Tween.Play(clearBtn, HOVER_INFO, { BackgroundTransparency = CLEAR_BG_HOVER })
	end)
	clearBtn.MouseLeave:Connect(function()
		Tween.Play(clearBtn, HOVER_INFO, { BackgroundTransparency = CLEAR_BG_REST })
	end)
	clearBtn.MouseButton1Click:Connect(function()
		self:SetSearchQuery("")
	end)

	local closeBtn = Instance.new("ImageButton")
	closeBtn.Name = UUID.Static("Close")
	closeBtn.BorderSizePixel = 0
	closeBtn.BackgroundColor3 = themeNeutral(theme)
	closeBtn.BackgroundTransparency = CLOSE_BG_REST
	closeBtn.AutoButtonColor = false
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -SIDE_PAD, 0, HEADER_TILE_TOP)
	closeBtn.Size = UDim2.fromOffset(CLOSE_SIZE, CLOSE_SIZE)
	closeBtn.Parent = content
	addCorner(closeBtn, UDim.new(1, 0))

	local closeIcon = Instance.new("ImageLabel")
	closeIcon.Name = UUID.Static("CloseIcon")
	closeIcon.BorderSizePixel = 0
	closeIcon.BackgroundTransparency = 1
	closeIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	closeIcon.Position = UDim2.fromScale(0.5, 0.5)
	closeIcon.Size = UDim2.fromOffset(14, 14)
	closeIcon.Image = CLOSE_ICON
	closeIcon.ImageColor3 = themeText(theme)
	closeIcon.ImageTransparency = CLOSE_ICON_REST
	closeIcon.Parent = closeBtn
	self._closeIcon = closeIcon

	closeBtn.MouseEnter:Connect(function()
		Tween.Play(closeBtn, ICON_IN, { BackgroundTransparency = CLOSE_BG_HOVER })
		Tween.Play(closeIcon, ICON_IN, { ImageTransparency = CLOSE_ICON_HOVER })
	end)
	closeBtn.MouseLeave:Connect(function()
		Tween.Play(closeBtn, ICON_OUT, { BackgroundTransparency = CLOSE_BG_REST })
		Tween.Play(closeIcon, ICON_OUT, { ImageTransparency = CLOSE_ICON_REST })
	end)
	closeBtn.MouseButton1Click:Connect(function()
		self:Close()
	end)

	local divider = Instance.new("Frame")
	divider.Name = UUID.Static("Divider")
	divider.BorderSizePixel = 0
	divider.BackgroundColor3 = themeAccent(theme)
	divider.BackgroundTransparency = DIVIDER_REST
	divider.Position = UDim2.fromOffset(SIDE_PAD, DIVIDER_Y)
	divider.Size = UDim2.new(1, -SIDE_PAD * 2, 0, 1)
	divider.Parent = content

	local columnBar = Instance.new("ScrollingFrame")
	columnBar.Name = UUID.Static("ColumnBar")
	columnBar.BorderSizePixel = 0
	columnBar.BackgroundColor3 = themeNeutral(theme)
	columnBar.BackgroundTransparency = COLUMN_BAR_REST
	columnBar.Position = UDim2.fromOffset(SIDE_PAD, HEADER_TOP)
	columnBar.Size = UDim2.new(1, -SIDE_PAD * 2, 0, HEADER_H)
	columnBar.CanvasSize = UDim2.fromOffset(POPUP_WIDTH - SIDE_PAD * 2, HEADER_H)
	columnBar.ScrollingDirection = Enum.ScrollingDirection.X
	-- Header strip tracks the body's horizontal offset; no bar of its own.
	columnBar.ScrollBarThickness = 0
	columnBar.Active = false
	columnBar.Parent = content
	addCorner(columnBar, UDim.new(0, CORNER_CARD))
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
	body.Position = UDim2.fromOffset(SIDE_PAD, BODY_TOP)
	body.Size = UDim2.new(1, -SIDE_PAD * 2, 0, bodyHeight)
	body.Parent = content
	ScrollBar.Attach(body, theme)
	self._body = body
	self._bodyHeight = bodyHeight

	-- Rows sit in a clipped sibling overlay because CanvasPosition updates are deferred.
	local overlay = Instance.new("Frame")
	overlay.Name = UUID.Static("BodyOverlay")
	overlay.BorderSizePixel = 0
	overlay.BackgroundTransparency = 1
	overlay.Active = false
	overlay.ClipsDescendants = true
	overlay.Position = body.Position
	overlay.Size =
		UDim2.new(body.Size.X.Scale, body.Size.X.Offset - SCROLL_GUTTER, body.Size.Y.Scale, body.Size.Y.Offset)
	overlay.ZIndex = 2
	overlay.Parent = content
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

	local function makeScrollHint(name, icon, anchorPoint, position)
		local hint = Instance.new("Frame")
		hint.Name = UUID.Static(name)
		hint.BorderSizePixel = 0
		hint.Active = false
		hint.BackgroundColor3 = themeNeutral(theme)
		hint.BackgroundTransparency = SCROLL_HINT_BG_REST
		hint.AnchorPoint = anchorPoint
		hint.Position = position
		hint.Size = UDim2.fromOffset(SCROLL_HINT_SIZE, SCROLL_HINT_SIZE)
		hint.ZIndex = 5
		hint.Visible = false
		hint.Parent = overlay
		addCorner(hint, UDim.new(1, 0))
		local glyph = Instance.new("ImageLabel")
		glyph.Name = UUID.Static(name .. "Icon")
		glyph.BorderSizePixel = 0
		glyph.BackgroundTransparency = 1
		glyph.AnchorPoint = Vector2.new(0.5, 0.5)
		glyph.Position = UDim2.fromScale(0.5, 0.5)
		glyph.Size = UDim2.fromOffset(SCROLL_HINT_ICON_SIZE, SCROLL_HINT_ICON_SIZE)
		glyph.Image = icon
		glyph.ImageColor3 = themeText(theme)
		glyph.ImageTransparency = SCROLL_HINT_ICON_REST
		glyph.ZIndex = 6
		glyph.Parent = hint
		return hint, glyph
	end
	local scrollHintLeft, scrollHintLeftIcon = makeScrollHint(
		"ScrollHintLeft",
		IconProvider.Get("chevron-left"),
		Vector2.new(0, 0.5),
		UDim2.new(0, SCROLL_HINT_INSET, 0.5, 0)
	)
	local scrollHintRight, scrollHintRightIcon = makeScrollHint(
		"ScrollHintRight",
		IconProvider.Get("chevron-right"),
		Vector2.new(1, 0.5),
		UDim2.new(1, -SCROLL_HINT_INSET, 0.5, 0)
	)
	self._scrollHintLeft = scrollHintLeft
	self._scrollHintRight = scrollHintRight

	local function syncBodyCanvas()
		local position = body.CanvasPosition
		local offset = UDim2.fromOffset(-position.X, -position.Y)
		if bodyCanvas.Position ~= offset then
			bodyCanvas.Position = offset
		end
	end
	self._syncBodyCanvas = syncBodyCanvas

	self._scrollConn = body:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if self._destroyed or self._syncingScroll then
			return
		end
		LayoutBatch.Enqueue(self, function()
			if self._destroyed or self._syncingScroll or not body.Parent then
				return nil
			end
			return { position = body.CanvasPosition, viewportX = body.AbsoluteSize.X }
		end, function(plan)
			if self._destroyed or self._syncingScroll then
				return
			end
			local position = plan.position
			self._syncingScroll = true
			columnBar.CanvasPosition = Vector2.new(position.X, 0)
			self._syncingScroll = false
			syncBodyCanvas()
			self:_updateVisibleRows(false)
			self:_updateScrollHints(plan.viewportX)
		end)
	end)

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
	emptyLabel.TextColor3 = themeSecondary(theme)
	emptyLabel.TextTransparency = descriptionTransparency(theme)
	emptyLabel.Position = UDim2.fromOffset(SIDE_PAD, BODY_TOP + bodyHeight / 2 - 10)
	emptyLabel.Size = UDim2.new(1, -SIDE_PAD * 2, 0, 20)
	emptyLabel.Visible = false
	emptyLabel.Parent = content
	self._emptyLabel = emptyLabel

	local function applyPopupWidth(width)
		if width <= 0 or width == self._popupWidth then
			return
		end
		self._popupWidth = width
		local _, nextSearch = headerWidths(width)
		searchBox.Size = UDim2.fromOffset(nextSearch, SEARCH_HEIGHT)
		local headerReserve = HEADER_TITLE_X + SEARCH_INSET + nextSearch + SEARCH_GAP
		header.Size = UDim2.new(1, -headerReserve, 0, 18)
		subtitle.Size = UDim2.new(1, -headerReserve, 0, 14)
		local inner = math.max(width - SIDE_PAD * 2, 1)
		self._layouts = computeLayouts(self._columns, inner, #self._actions, self._actionWidth, self._minColumnWidth)
		self._columnBar.CanvasSize = UDim2.fromOffset(inner, HEADER_H)
		self._body.CanvasSize = UDim2.fromOffset(inner, 1)
		self._structureKey = nil
		self._structureDirty = true
		if self.IsOpen then
			self:_ensureBuilt()
		end
		self:_updateScrollHints()
	end
	-- Width signals can repeat while the popup is laid out; batch the read and
	-- apply the derived sizes once after every measure has finished.
	local function schedulePopupWidth()
		LayoutBatch.Enqueue(self, function()
			if self._destroyed or not popup.Parent then
				return nil
			end
			local width = popup.AbsoluteSize.X
			if width <= 0 or width == self._popupWidth then
				return nil
			end
			return width
		end, function(width)
			if not self._destroyed then
				applyPopupWidth(width)
			end
		end)
	end
	self._widthConn = popup:GetPropertyChangedSignal("AbsoluteSize"):Connect(schedulePopupWidth)
	applyPopupWidth(popup.AbsoluteSize.X)

	local resetActionState
	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or self._theme
		if not t then
			return
		end
		self._theme = t
		local base = themeBase(t)
		local text = themeText(t)
		local accent = themeAccent(t)
		local neutral = themeNeutral(t)
		popup.BackgroundColor3 = base
		popup.BackgroundTransparency = 0
		stampGlassGradient(shellGradient, t)
		shadow.Color = (t and (t.PopupShadowColor or t.NotificationShadowColor)) or shadow.Color
		aura.BackgroundColor3 = accent
		stampHeaderTile(headTile, headGlyph, t)
		header.TextColor3 = text
		header.TextTransparency = titleTransparency(t)
		subtitle.TextColor3 = themeSecondary(t)
		subtitle.TextTransparency = descriptionTransparency(t)
		Tween.CancelProperty(searchBox, "BackgroundTransparency")
		searchBox.BackgroundColor3 = searchFieldColor(t)
		searchBox.BackgroundTransparency = if self._searchFocused then SEARCH_BG_FOCUS else SEARCH_BG_REST
		Tween.CancelProperty(searchStroke, "Transparency")
		searchStroke.Color = searchStrokeColor(t)
		searchStroke.Transparency = if self._searchFocused then SEARCH_STROKE_FOCUS else searchStrokeRest(t)
		Tween.CancelProperty(searchIcon, "ImageTransparency")
		searchIcon.ImageColor3 = themeSecondary(t)
		searchIcon.ImageTransparency = if self._searchFocused then SEARCH_ICON_FOCUS else SEARCH_ICON_REST
		searchField.TextColor3 = text
		searchField.TextTransparency = SEARCH_TEXT_REST
		searchField.PlaceholderColor3 = themeSecondary(t)
		Tween.CancelProperty(clearBtn, "BackgroundTransparency")
		clearBtn.BackgroundColor3 = text
		clearBtn.BackgroundTransparency = CLEAR_BG_REST
		clearIcon.ImageColor3 = themeSecondary(t)
		clearIcon.ImageTransparency = CLEAR_ICON_REST
		Tween.CancelProperty(closeBtn, "BackgroundTransparency")
		Tween.CancelProperty(closeIcon, "ImageTransparency")
		closeBtn.BackgroundColor3 = neutral
		closeBtn.BackgroundTransparency = CLOSE_BG_REST
		closeIcon.ImageColor3 = text
		closeIcon.ImageTransparency = CLOSE_ICON_REST
		divider.BackgroundColor3 = accent
		divider.BackgroundTransparency = DIVIDER_REST
		columnBar.BackgroundColor3 = neutral
		columnBar.BackgroundTransparency = COLUMN_BAR_REST
		emptyLabel.TextColor3 = themeSecondary(t)
		emptyLabel.TextTransparency = descriptionTransparency(t)
		scrollHintLeft.BackgroundColor3 = neutral
		scrollHintLeftIcon.ImageColor3 = text
		scrollHintRight.BackgroundColor3 = neutral
		scrollHintRightIcon.ImageColor3 = text
		for _, view in pairs(self._headerViews) do
			if view.Button and view.Button.Parent then
				Tween.CancelProperty(view.Button, "BackgroundTransparency")
				view.Button.BackgroundColor3 = neutral
				view.Button.BackgroundTransparency = 1
			end
			if view.Label and view.Label.Parent then
				view.Label.TextColor3 = themeSecondary(t)
				view.Label.TextTransparency = descriptionTransparency(t)
			end
			if view.Arrow and view.Arrow.Parent then
				view.Arrow.ImageColor3 = accent
			end
		end
		for _, view in pairs(self._viewByFrame) do
			for _, state in ipairs(view.ActionStates) do
				resetActionState(state, t)
			end
		end
		self:_paintAllActive()
	end
	self.ApplyTheme = function(_me, newTheme)
		if not self.Popup then
			return
		end
		applyTheme(newTheme)
	end
	self._applyTheme = applyTheme
	ThemeManager.OnThemeApplied(applyTheme, popup)

	local function clearChildren(container)
		for _, child in ipairs(container:GetChildren()) do
			if child:IsA("GuiObject") then
				Tween.CancelAllUnder(child)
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

	resetActionState = function(state, t)
		state.Dirty = false
		state.Hovered = false
		state.Pressed = false
		state.Epoch = (state.Epoch or 0) + 1
		local button = state.Button
		if not button then
			return
		end
		Tween.CancelAll(button)
		if not button.Parent then
			return
		end
		local active = t or self._theme
		local accent = themeAccent(active)
		local base = themeBase(active)
		button.BackgroundColor3 = actionFill(accent, base, false, false)
		button.BackgroundTransparency = 0
		button.TextColor3 = accentText(accent, isDark(base))
	end

	local function actionTint(hovered, pressed)
		local active = self._theme
		local accent = themeAccent(active)
		local base = themeBase(active)
		return actionFill(accent, base, hovered, pressed)
	end

	local function animateAction(button, entry)
		local state = {
			Button = button,
			Hovered = false,
			Pressed = false,
			Epoch = 0,
			Dirty = false,
		}
		button.MouseEnter:Connect(function()
			state.Hovered = true
			state.Dirty = true
			Tween.Play(button, "Fast", { BackgroundColor3 = actionTint(true, false) })
		end)
		button.MouseLeave:Connect(function()
			state.Hovered = false
			state.Pressed = false
			state.Dirty = true
			Tween.Play(button, "Fast", { BackgroundColor3 = actionTint(false, false) })
		end)
		button.MouseButton1Down:Connect(function()
			state.Pressed = true
			state.Dirty = true
			Tween.Play(button, "Fast", { BackgroundColor3 = actionTint(state.Hovered, true) })
		end)
		button.MouseButton1Up:Connect(function()
			state.Pressed = false
			state.Dirty = true
			Tween.Play(button, "Fast", { BackgroundColor3 = actionTint(state.Hovered, false) })
		end)
		button.MouseButton1Click:Connect(function()
			state.Dirty = true
			Tween.Play(button, "Click", { BackgroundColor3 = actionTint(state.Hovered, true) })
			local epoch = state.Epoch
			task.delay(0.12, function()
				if not button.Parent or state.Epoch ~= epoch then
					return
				end
				Tween.Play(button, "Release", { BackgroundColor3 = actionTint(state.Hovered, false) })
			end)
			local view = self._viewByFrame[button.Parent]
			local id = view and view.Id or nil
			local row = id ~= nil and self._rowById[id] or nil
			if type(entry.Callback) == "function" then
				entry.Callback(id, row)
			elseif self.OnAction then
				self.OnAction(id, row)
			end
		end)
		resetActionState(state)
		return state
	end

	local function createRowView()
		local rowHeight = self._rowHeight
		local contentWidth = self._layouts.ContentWidth
		local frame = Instance.new("Frame")
		frame.Name = UUID.Generate("DataTablePopupRow")
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = themeNeutral(self._theme)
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
			cell.TextColor3 = themeText(self._theme)
			cell.TextTransparency = CELL_TEXT_REST
			cell.Position = UDim2.fromOffset(layout.X, 0)
			cell.Size = UDim2.fromOffset(math.max(layout.Width - CELL_GAP, 10), rowHeight)
			cell.Parent = cells
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft = UDim.new(0, 3)
			pad.PaddingRight = UDim.new(0, 3)
			pad.Parent = cell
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
			local accent = themeAccent(self._theme)
			local base = themeBase(self._theme)
			button.BackgroundColor3 = actionFill(accent, base, false, false)
			button.BackgroundTransparency = 0
			button.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
			button.Text = entry.Label or "Action"
			button.TextSize = 11
			button.TextColor3 = accentText(accent, isDark(base))
			button.TextTransparency = 0
			button.TextTruncate = Enum.TextTruncate.AtEnd
			button.Parent = frame
			addCorner(button, UDim.new(1, 0))
			local actionSheen = Instance.new("UIGradient")
			actionSheen.Rotation = 90
			actionSheen.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(1, Color3.new(0.86, 0.86, 0.86)),
			})
			actionSheen.Parent = button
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
		}
	end

	local function destroyView(view)
		if view and view.Frame then
			Tween.CancelAllUnder(view.Frame)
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

	-- Search is debounced and flips pooled row visibility, so typing never rebuilds the table.
	searchField:GetPropertyChangedSignal("Text"):Connect(function()
		clearBtn.Visible = searchField.Text ~= ""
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
		local selectedColor = self._selectedColor or themeAccent(theme)
		if frame.BackgroundColor3 ~= selectedColor then
			frame.BackgroundColor3 = selectedColor
		end
		if frame.BackgroundTransparency ~= self._rowColorTransparency then
			frame.BackgroundTransparency = self._rowColorTransparency
		end
	elseif typeof(color) == "Color3" then
		if frame.BackgroundColor3 ~= color then
			frame.BackgroundColor3 = color
		end
		if frame.BackgroundTransparency ~= self._rowColorTransparency then
			frame.BackgroundTransparency = self._rowColorTransparency
		end
	else
		local neutral = themeNeutral(theme)
		if frame.BackgroundColor3 ~= neutral then
			frame.BackgroundColor3 = neutral
		end
		local transparency = if view.Hovered
			then ROW_NEUTRAL_HOVER
			elseif view.Striped then ROW_NEUTRAL_STRIPED
			else ROW_NEUTRAL_REST
		if frame.BackgroundTransparency ~= transparency then
			frame.BackgroundTransparency = transparency
		end
	end

	local fallback = themeText(theme)
	local colors = view.Id ~= nil and self._colorIndex[view.Id] or nil
	for _, cellView in ipairs(view.Cells) do
		local column = cellView.Column
		local label = cellView.Label
		if column.Color == nil then
			if label.TextColor3 ~= fallback then
				label.TextColor3 = fallback
			end
		elseif row ~= nil then
			local value = row[column.Key]
			local cellColor = (colors and colors[column.Key]) or resolveColor(column, value, row, fallback)
			if label.TextColor3 ~= cellColor then
				label.TextColor3 = cellColor
			end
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

	local display = self._displayIndex[row._id]
	for _, cellView in ipairs(view.Cells) do
		local column = cellView.Column
		local value = row[column.Key]
		local text = display and display[column.Key] or formatValue(column, value)
		if cellView.Label.Text ~= text then
			cellView.Label.Text = text
		end
	end
	if previousId ~= row._id then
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
		for _, row in ipairs(self._rows) do
			local display = {}
			local colors = {}
			index[row._id] = rowSearchText(self._columns, row, display, colors)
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
	self:_updateScrollHints()
end

function DataTablePopUp:_updateScrollHints(viewportOverride)
	local left = self._scrollHintLeft
	local right = self._scrollHintRight
	if not left or not right or not self._body then
		return
	end
	if not self.IsOpen then
		if left.Visible then
			left.Visible = false
		end
		if right.Visible then
			right.Visible = false
		end
		return
	end
	local viewport = viewportOverride or self._body.AbsoluteSize.X
	if viewport <= 0 then
		viewport = (self._popupWidth or POPUP_WIDTH) - SIDE_PAD * 2
	end
	local contentWidth = self._layouts and self._layouts.ContentWidth or 0
	local maxScroll = math.max(contentWidth - viewport, 0)
	local x = self._body.CanvasPosition.X
	local showLeft = maxScroll > 0.5 and x > 0.5
	local showRight = maxScroll > 0.5 and x < maxScroll - 0.5
	if left.Visible ~= showLeft then
		left.Visible = showLeft
	end
	if right.Visible ~= showRight then
		right.Visible = showRight
	end
end

function DataTablePopUp:_rebuildColumnBar()
	self._debugColumnBarsBuilt += 1
	self._headerViews = {}
	self._clearChildren(self._columnBar)
	local theme = self._theme
	local neutral = themeNeutral(theme)
	local secondary = themeSecondary(theme)
	local accent = themeAccent(theme)
	local labelTransparency = descriptionTransparency(theme)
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
		button.BackgroundColor3 = neutral
		button.BackgroundTransparency = 1
		button.Text = ""
		button.Position = UDim2.fromOffset(layout.X, 0)
		button.Size = UDim2.fromOffset(math.max(layout.Width - 4, 10), HEADER_H)
		button.Parent = cells
		addCorner(button, UDim.new(0, 8))

		local label = Instance.new("TextLabel")
		label.Name = UUID.Static("Label")
		label.BorderSizePixel = 0
		label.BackgroundTransparency = 1
		label.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
		label.Text = string.upper(tostring(column.Label))
		label.TextSize = 10
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.TextXAlignment = textAlignment(column.Align)
		label.TextColor3 = secondary
		label.TextTransparency = labelTransparency
		label.Size = UDim2.new(1, -14, 1, 0)
		label.Parent = button

		local arrow = Instance.new("ImageLabel")
		arrow.Name = UUID.Static("SortArrow")
		arrow.BorderSizePixel = 0
		arrow.BackgroundTransparency = 1
		arrow.AnchorPoint = Vector2.new(1, 0.5)
		arrow.Position = UDim2.new(1, -2, 0.5, 0)
		arrow.Size = UDim2.fromOffset(10, 10)
		IconProvider.Apply(arrow, "arrow-up")
		arrow.ImageColor3 = accent
		arrow.Visible = false
		arrow.Parent = button

		button.MouseEnter:Connect(function()
			Tween.Play(button, "Fast", { BackgroundTransparency = SORT_HOVER })
		end)
		button.MouseLeave:Connect(function()
			Tween.Play(button, "Fast", { BackgroundTransparency = 1 })
		end)
		button.MouseButton1Click:Connect(function()
			if self.OnSort then
				self.OnSort(column.Key)
			end
		end)

		self._headerViews[column.Key] = { Button = button, Arrow = arrow, Label = label }
	end
	self:_updateSortIndicators()
end

function DataTablePopUp:_updateSortIndicators()
	for key, view in pairs(self._headerViews) do
		local active = key == self._sortBy
		view.Arrow.Visible = active
		if active then
			IconProvider.Apply(view.Arrow, if self._sortDescending then "arrow-down" else "arrow-up")
		end
	end
end

function DataTablePopUp:_ensureBuilt()
	local refreshed = false
	if self._structureDirty then
		self._structureDirty = false
		for _, view in pairs(self._viewsByIndex) do
			self._destroyView(view)
		end
		table.clear(self._activeViews)
		table.clear(self._viewsByIndex)
		for _, view in ipairs(self._pool) do
			self._destroyView(view)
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
	if self._searchIndex[id] ~= nil then
		local display = {}
		local colors = {}
		self._searchIndex[id] = rowSearchText(self._columns, row, display, colors)
		self._displayIndex[id] = display
		self._colorIndex[id] = colors
	else
		self._searchIndexDirty = true
	end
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
	me._layouts = computeLayouts(
		me._columns,
		math.max(me._popupWidth - SIDE_PAD * 2, 1),
		#me._actions,
		me._actionWidth,
		me._minColumnWidth
	)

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

	-- The card grows to MaxRows, then the body scrolls; the window height caps it too.
	local step = me._rowHeight + me._rowGap
	local chrome = BODY_TOP + BODY_BOTTOM
	local areaHeight = self._parent and self._parent.AbsoluteSize.Y or 0
	local authoredBudget = math.min(if areaHeight > 0 then areaHeight - 40 else POPUP_HEIGHT, MAX_POPUP_HEIGHT)
	local fitRows = math.max(1, math.floor((authoredBudget - chrome + me._rowGap) / step))
	local maxRows = tonumber(content.MaxRows) or 10
	local visibleRows = clamp(math.min(#me._rows, maxRows), 1, fitRows)
	local cardBodyHeight = visibleRows * me._rowHeight + math.max(0, visibleRows - 1) * me._rowGap
	local height = math.min(chrome + cardBodyHeight, MAX_POPUP_HEIGHT)
	if me._content.Size.Y.Offset ~= height then
		local size = UDim2.new(1, 0, 0, height)
		me._content.Size = size
		me._aura.Size = size
	end
	if me.Popup.Size.Y.Offset ~= height then
		me.Popup.Size = UDim2.new(0.611, POPUP_WIDTH_BONUS, 0, height)
	end
	if me._bodyHeight ~= cardBodyHeight then
		me._body.Size = UDim2.new(1, -SIDE_PAD * 2, 0, cardBodyHeight)
		me._bodyOverlay.Size = UDim2.new(1, -SIDE_PAD * 2 - SCROLL_GUTTER, 0, cardBodyHeight)
		me._bodyHeight = cardBodyHeight
		me._emptyLabel.Position = UDim2.fromOffset(SIDE_PAD, BODY_TOP + cardBodyHeight / 2 - 10)
	end

	if me.IsOpen then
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
	if me._searchTimer then
		task.cancel(me._searchTimer)
		me._searchTimer = nil
	end
	if me._query ~= "" or (me._searchField and me._searchField.Text ~= "") then
		me._query = ""
		me._needle = ""
		me._suppressSearch = true
		me._searchField.Text = ""
		me._suppressSearch = false
	end
	if me._clearBtn then
		me._clearBtn.Visible = false
	end
	me._searchFocused = false
	me:_ensureBuilt()
	me._body.CanvasPosition = Vector2.new(0, 0)
	me._columnBar.CanvasPosition = Vector2.new(0, 0)
	Tween.CancelAllUnder(me.Popup)
	if me._applyTheme then
		me._applyTheme(me._theme)
	end
	me.Popup.Visible = true
	me.Popup.GroupTransparency = 1
	me._shadow.Transparency = 1
	me:_updateVisibleRows(true)
	me:_updateScrollHints()
	PopupSurface.ChromeIn(me.Popup)
	Tween.Play(me.Popup, "Fast", { GroupTransparency = 0 })
	Tween.Play(me._shadow, "Fast", { Transparency = SHADOW_REST })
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
	me._searchFocused = false
	if me._searchField then
		me._searchField:ReleaseFocus()
	end
	if me._hideTimer then
		task.cancel(me._hideTimer)
	end
	PopupSurface.ChromeOut(me.Popup)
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
	me._destroyed = true
	me:_disconnectOutsideClick()
	if me._widthConn then
		me._widthConn:Disconnect()
		me._widthConn = nil
	end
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
		me._destroyView(view)
	end
	table.clear(me._activeViews)
	table.clear(me._viewsByIndex)
	for _, view in ipairs(me._pool) do
		me._destroyView(view)
	end
	table.clear(me._pool)
	if me.Popup then
		Tween.CancelAllUnder(me.Popup)
		unbindTree(me.Popup)
		me.Popup:Destroy()
		me.Popup = nil
	end
end

return DataTablePopUp
