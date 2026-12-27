--[[
	Aetheris/Popups/DropdownPopUp.luau

	Searchable popup for single or multi item selection, with select-all and
	clear. Rows rebuild only when the item list changes.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("../Utils/Tween")
local IconProvider = require("../Utils/IconProvider")
local LayoutBatch = require("../Utils/LayoutBatch")
local ScrollBar = require("../Utils/ScrollBar")
local ThemeManager = require("../Themes/ThemeManager")
local ActiveTheme = require("../Themes/ActiveTheme")
local SearchFilter = require("../Core/SearchFilter")
local Notification = require("./Notification")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")
local PopupSurface = require("../Utils/PopupSurface")
local UserInputService = game:GetService("UserInputService")
local DropdownPopUp = {}
DropdownPopUp.__index = DropdownPopUp

local function itemsEqual(a, b)
	if #a ~= #b then
		return false
	end
	for i = 1, #a do
		local x, y = a[i], b[i]
		if x.name ~= y.name or x.value ~= y.value or x.icon ~= y.icon then
			return false
		end
	end
	return true
end

local CORNER_SHELL = 20
local CORNER_CARD = 10
local FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
local FALLBACK_NEUTRAL = Color3.fromRGB(46, 46, 46)
local FALLBACK_TEXT = Color3.fromRGB(255, 255, 255)
local FALLBACK_ACCENT = Color3.fromRGB(96, 165, 250)
local FALLBACK_PRIMARY = Color3.fromRGB(13, 44, 177)
local SEARCH_CLEAR_ICON = IconProvider.Get("undo", "undo-2", "x") or ""

local SIDE_PAD = 12
local HEADER_TILE = 30
local HEADER_TOP = 10
local HEADER_TITLE_X = SIDE_PAD + HEADER_TILE + 9
local SEARCH_TOP = 58
local SEARCH_HEIGHT = 30
local SEARCH_CORNER = CORNER_CARD
local SEARCH_ICON_X = 11
local SEARCH_INPUT_X = 32
local SEARCH_INPUT_RIGHT = 32
local SEARCH_CLEAR_SIZE = 26
local SEARCH_CLEAR_RIGHT = 4
local SEARCH_CLEAR_ICON_SIZE = 11
local ROUND_BUTTON = 26
local SELECT_ALL_X = 12
local CLEAR_X = 44
local ROUND_BUTTON_Y = 2
local LIST_X = 12
local LIST_Y = 100
local LIST_HEIGHT = 164
local LIST_GAP = 6
local LIST_PAD_TOP = 2
local LIST_PAD_LEFT = 12
local LIST_PAD_RIGHT = 4
local LIST_TRAILING_PAD = 8
local ROW_HEIGHT = 36
local ROW_BAR_INSET = 8
local ROW_BAR_WIDTH = 3
local ROW_BAR_HEIGHT = 0.52
local ROW_ICON_TILE = 24
local ROW_ICON_TILE_X = 12
local ROW_ICON_TILE_Y = (ROW_HEIGHT - ROW_ICON_TILE) / 2
local ROW_ICON_TILE_CORNER = 8
local ROW_ICON_SIZE = 14
local ROW_NAME_X = 46
local ROW_CHECK_SIZE = 14
local ROW_CHECK_INSET = 12
local ROW_TEXT_RIGHT_RESERVE = 30
local SUMMARY_TOP = 266
local SUMMARY_HEIGHT = 24
local FOOTER_DIVIDER_Y = 302
local FOOTER_TOP = 312
local FOOTER_HEIGHT = 30
local BUTTON_WIDTH = 92
local BUTTON_HEIGHT = 30
local BUTTON_GAP = 7
local POPUP_HEIGHT = FOOTER_TOP + FOOTER_HEIGHT + SIDE_PAD

local SHADOW_BLUR = 40
local SHADOW_OFFSET_Y = 12
local SHADOW_REST = 0.28
local CONFIRM_BLUR_REST = 22
local CONFIRM_BLUR_HOVER = 32
local CONFIRM_GLOW_REST = 0.84
local CONFIRM_GLOW_HOVER = 0.32
local CANCEL_BG_REST = 0.25
local CANCEL_BG_HOVER = 0.1
local DIVIDER_REST = 0.86
local SEARCH_BG_REST = 0.04
local SEARCH_BG_FOCUS = 0
local SEARCH_STROKE_FOCUS = 0.55
local SEARCH_STROKE_FALLBACK = 0.9
local SEARCH_ICON_REST = 0.25
local SEARCH_ICON_FOCUS = 0.08
local SEARCH_TEXT_REST = 0
local SEARCH_CLEAR_BG_REST = 1
local SEARCH_CLEAR_BG_HOVER = 0.9
local SEARCH_CLEAR_ICON_REST = 0.05
local ICON_BTN_BG_REST = 0.35
local ICON_BTN_BG_HOVER = 0.2
local ICON_BTN_BG_DIM = 0.75
local ICON_BTN_ICON_REST = 0.2
local ICON_BTN_ICON_HOVER = 0.08
local ICON_BTN_ICON_DIM = 0.65
local ROW_NEUTRAL_REST = 0.6
local ROW_NEUTRAL_HOVER = 0.42
local ROW_SELECTED_BG = 0
local ROW_NAME_SELECTED = 0.05
local ROW_NAME_UNSELECTED = 0.4
local ROW_ICON_SELECTED = 0.05
local ROW_ICON_SELECTED_HOVER = 0
local ROW_ICON_UNSELECTED = 0.55
local ROW_ICON_UNSELECTED_HOVER = 0.3
local ROW_CHECK_SELECTED = 0.05
local ROW_CHECK_HIDDEN = 1
local ROW_TILE_UNSELECTED_REST = 0.48
local ROW_TILE_UNSELECTED_HOVER = 0.32
local ROW_TILE_SELECTED_REST = 0.8
local ROW_TILE_SELECTED_HOVER = 0.68
local ROW_SHADOW_BLUR = 18
local ROW_SHADOW_REST = 0.5
local ROW_SHADOW_HOVER = 0.35

local function luminance(color)
	return color.R * 0.299 + color.G * 0.587 + color.B * 0.114
end

local function isDark(color)
	return luminance(color) < 0.5
end

local function contrastInk(color)
	if isDark(color) then
		return Color3.fromRGB(250, 250, 252)
	end
	return Color3.fromRGB(18, 18, 20)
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

local function themePrimary(theme)
	return (theme and (theme.PrimaryColor or theme.AccentColor)) or FALLBACK_PRIMARY
end

local function titleTransparency(theme)
	return math.clamp(((theme and theme.PopupTextTransparency) or 0.2) * 0.5, 0.02, 0.25)
end

local function captionTransparency(theme)
	return math.clamp(((theme and theme.PopupTextTransparency) or 0.2) + 0.25, 0.3, 0.65)
end

local function cancelTextTransparency(theme)
	return math.clamp(titleTransparency(theme) + 0.1, 0.15, 0.4)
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

local function themeMuted(theme)
	return (theme and theme.SecondaryTextColor) or Color3.fromRGB(160, 160, 166)
end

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

local function addCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
	return corner
end

local function rowIconColor(theme, selected)
	if selected then
		return (theme and theme.ActiveTabIconColor) or FALLBACK_TEXT
	end
	return (theme and theme.InactiveTabIconColor) or FALLBACK_TEXT
end

function DropdownPopUp.new(parent, Settings, cleanupCallback)
	Settings = Settings or {}
	local self = setmetatable({}, DropdownPopUp)
	local theme = ThemeManager.GetTheme(Settings.Theme)
	self._theme = theme
	self._window = Settings.Window
	local base = themeBase(theme)
	local text = themeText(theme)
	local accent = themeAccent(theme)
	local primary = themePrimary(theme)
	local neutral = themeNeutral(theme)
	local title = Settings.Title or "Select Items"
	local titleColor = Settings.TitleColor or text
	local items = Settings.Items or {}
	local default = Settings.Default or {}
	local maxItems = Settings.MaxItemsChoosable or math.huge
	local onConfirm = Settings.OnConfirm or function() end
	local onCancel = Settings.OnCancel or function() end

	local popup = Instance.new("CanvasGroup")
	popup.Name = UUID.Generate("DropdownPopup")
	popup.BorderSizePixel = 0
	popup.GroupTransparency = 1
	popup.BackgroundColor3 = base
	-- R29.5: the dropdown shell stays opaque at rest.
	popup.BackgroundTransparency = 0
	PopupSurface.FitShell(popup)
	popup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	popup.Visible = false
	popup.ZIndex = 11
	popup.Active = true
	popup.Parent = parent

	local shellGradient = Instance.new("UIGradient")
	stampGlassGradient(shellGradient, theme)
	shellGradient.Parent = popup
	local shadow = Instance.new("UIShadow")
	shadow.BlurRadius = UDim.new(0, SHADOW_BLUR)
	shadow.Offset = UDim2.fromOffset(0, SHADOW_OFFSET_Y)
	shadow.Color = (theme and (theme.PopupShadowColor or theme.NotificationShadowColor)) or Color3.fromRGB(0, 0, 0)
	shadow.Transparency = 1
	shadow.Parent = popup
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

	local content = Instance.new("Frame")
	content.Name = UUID.Static("Content")
	content.BorderSizePixel = 0
	content.BackgroundTransparency = 1
	content.Size = UDim2.new(1, 0, 0, POPUP_HEIGHT)
	content.Position = UDim2.fromOffset(0, 0)
	content.ZIndex = 13
	content.Parent = popup

	local headTile = Instance.new("Frame")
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
	local headGlyph = Instance.new("ImageLabel")
	headGlyph.Name = UUID.Static("HeaderGlyph")
	headGlyph.BorderSizePixel = 0
	headGlyph.BackgroundTransparency = 1
	headGlyph.AnchorPoint = Vector2.new(0.5, 0.5)
	headGlyph.Position = UDim2.fromScale(0.5, 0.5)
	headGlyph.Size = UDim2.fromOffset(14, 14)
	IconProvider.Apply(headGlyph, "list-filter", "search")
	headGlyph.Parent = headTile
	stampHeaderTile(headTile, headGlyph, theme)

	local header = Instance.new("TextLabel")
	header.Name = UUID.Static("Header")
	header.BorderSizePixel = 0
	header.BackgroundTransparency = 1
	header.TextSize = 14
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextYAlignment = Enum.TextYAlignment.Center
	header.TextTruncate = Enum.TextTruncate.AtEnd
	header.TextTransparency = titleTransparency(theme)
	header.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	header.TextColor3 = titleColor
	header.Size = UDim2.new(1, -(HEADER_TITLE_X + SIDE_PAD), 0, HEADER_TILE)
	header.Position = UDim2.fromOffset(HEADER_TITLE_X, HEADER_TOP)
	header.Parent = content
	header.Text = title

	local searchArea = Instance.new("Frame")
	searchArea.Name = UUID.Static("SearchArea")
	searchArea.BorderSizePixel = 0
	searchArea.BackgroundColor3 = searchFieldColor(theme)
	searchArea.BackgroundTransparency = SEARCH_BG_REST
	searchArea.Size = UDim2.new(1, -SIDE_PAD * 2, 0, SEARCH_HEIGHT)
	searchArea.Position = UDim2.fromOffset(SIDE_PAD, SEARCH_TOP)
	searchArea.ClipsDescendants = true
	searchArea.Parent = content
	addCorner(searchArea, UDim.new(0, SEARCH_CORNER))
	local searchStroke = Instance.new("UIStroke")
	searchStroke.Name = UUID.Static("SearchStroke")
	searchStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	searchStroke.Color = searchStrokeColor(theme)
	searchStroke.Thickness = 1
	searchStroke.Transparency = searchStrokeRest(theme)
	searchStroke.Parent = searchArea

	local searchBox = Instance.new("TextBox")
	searchBox.Name = UUID.Static("SearchBox")
	searchBox.BorderSizePixel = 0
	searchBox.BackgroundTransparency = 1
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.TextTruncate = Enum.TextTruncate.AtEnd
	searchBox.TextSize = 12
	searchBox.FontFace = Constants.Font(Enum.FontWeight.Medium)
	searchBox.TextColor3 = text
	searchBox.TextTransparency = SEARCH_TEXT_REST
	searchBox.PlaceholderColor3 = themeMuted(theme)
	searchBox.PlaceholderText = "Search..."
	searchBox.Size = UDim2.new(1, -(SEARCH_INPUT_X + SEARCH_INPUT_RIGHT), 1, 0)
	searchBox.Position = UDim2.fromOffset(SEARCH_INPUT_X, 0)
	searchBox.Parent = searchArea

	local searchIcon = Instance.new("ImageLabel")
	searchIcon.Name = UUID.Static("SearchImage")
	searchIcon.BorderSizePixel = 0
	searchIcon.BackgroundTransparency = 1
	searchIcon.ImageTransparency = SEARCH_ICON_REST
	searchIcon.AnchorPoint = Vector2.new(0, 0.5)
	searchIcon.Position = UDim2.new(0, SEARCH_ICON_X, 0.5, 0)
	IconProvider.Apply(searchIcon, "search")
	searchIcon.ImageColor3 = themeMuted(theme)
	searchIcon.Size = UDim2.fromOffset(14, 14)
	searchIcon.Parent = searchArea

	local searchClearBtn = Instance.new("ImageButton")
	searchClearBtn.Name = UUID.Static("SearchClear")
	searchClearBtn.BorderSizePixel = 0
	searchClearBtn.BackgroundColor3 = text
	searchClearBtn.BackgroundTransparency = SEARCH_CLEAR_BG_REST
	searchClearBtn.AutoButtonColor = false
	searchClearBtn.AnchorPoint = Vector2.new(1, 0.5)
	searchClearBtn.Position = UDim2.new(1, -SEARCH_CLEAR_RIGHT, 0.5, 0)
	searchClearBtn.Size = UDim2.fromOffset(SEARCH_CLEAR_SIZE, SEARCH_CLEAR_SIZE)
	searchClearBtn.Visible = false
	searchClearBtn.Parent = searchArea
	addCorner(searchClearBtn, UDim.new(1, 0))

	local searchClearIcon = Instance.new("ImageLabel")
	searchClearIcon.Name = UUID.Static("SearchClearIcon")
	searchClearIcon.BorderSizePixel = 0
	searchClearIcon.BackgroundTransparency = 1
	searchClearIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	searchClearIcon.Position = UDim2.fromScale(0.5, 0.5)
	searchClearIcon.Size = UDim2.fromOffset(SEARCH_CLEAR_ICON_SIZE, SEARCH_CLEAR_ICON_SIZE)
	searchClearIcon.Image = SEARCH_CLEAR_ICON
	searchClearIcon.ImageColor3 = themeMuted(theme)
	searchClearIcon.ImageTransparency = SEARCH_CLEAR_ICON_REST
	searchClearIcon.Parent = searchClearBtn

	local interactions = Instance.new("Frame")
	interactions.Name = UUID.Static("Interactions")
	interactions.BorderSizePixel = 0
	interactions.BackgroundColor3 = (theme and theme.PopupShadowColor) or Color3.fromRGB(15, 15, 16)
	interactions.BackgroundTransparency = 1
	interactions.Size = UDim2.new(1, 0, 0, FOOTER_HEIGHT)
	interactions.Position = UDim2.fromOffset(0, FOOTER_TOP)
	interactions.Parent = content

	local function newRoundButton(name, x, icon)
		local button = Instance.new("TextButton")
		button.Name = UUID.Static(name)
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.TextTransparency = 1
		button.BackgroundColor3 = neutral
		button.BackgroundTransparency = ICON_BTN_BG_REST
		button.Size = UDim2.fromOffset(ROUND_BUTTON, ROUND_BUTTON)
		button.Position = UDim2.fromOffset(x, ROUND_BUTTON_Y)
		button.Parent = interactions
		addCorner(button, UDim.new(1, 0))
		local glyph = Instance.new("ImageLabel")
		glyph.Name = UUID.Static("ButtonImage")
		glyph.BorderSizePixel = 0
		glyph.BackgroundTransparency = 1
		glyph.AnchorPoint = Vector2.new(0.5, 0.5)
		glyph.Position = UDim2.fromScale(0.5, 0.5)
		glyph.Size = UDim2.fromOffset(14, 14)
		glyph.Image = icon
		glyph.ImageColor3 = text
		glyph.ImageTransparency = ICON_BTN_ICON_REST
		glyph.Parent = button
		local buttonShadow = Instance.new("UIShadow")
		buttonShadow.BlurRadius = UDim.new(0, 14)
		buttonShadow.Color = neutral
		buttonShadow.Transparency = 1
		buttonShadow.Parent = button
		return button, glyph, buttonShadow
	end

	local selectAllBtn, selectAllIcon, selectAllShadow =
		newRoundButton("SelectAll", SELECT_ALL_X, IconProvider.Get("list-check"))
	local clearBtn, clearIcon, clearShadow = newRoundButton("ClearSelection", CLEAR_X, IconProvider.Get("eraser"))
	if maxItems ~= math.huge then
		selectAllBtn.BackgroundTransparency = ICON_BTN_BG_DIM
		selectAllIcon.ImageTransparency = ICON_BTN_ICON_DIM
	end

	local list = Instance.new("ScrollingFrame")
	list.Name = UUID.Static("DropdownList")
	list.Active = true
	list.BorderSizePixel = 0
	list.BackgroundTransparency = 1
	list.VerticalScrollBarPosition = Enum.VerticalScrollBarPosition.Left
	list.AutomaticCanvasSize = Enum.AutomaticSize.None
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.Size = UDim2.new(1, -SIDE_PAD * 2, 0, LIST_HEIGHT)
	list.Position = UDim2.fromOffset(LIST_X, LIST_Y)
	list.ClipsDescendants = true
	list.Parent = content
	ScrollBar.Attach(list, theme, { Side = "Left" })
	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, LIST_GAP)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = list
	local listPadding = Instance.new("UIPadding")
	listPadding.PaddingTop = UDim.new(0, LIST_PAD_TOP)
	listPadding.PaddingLeft = UDim.new(0, LIST_PAD_LEFT)
	listPadding.PaddingRight = UDim.new(0, LIST_PAD_RIGHT)
	listPadding.Parent = list

	-- AutomaticCanvasSize can leave stale scroll extent, so size the canvas
	-- from the layout. Batch the measure before writing the canvas size.
	local function measureListCanvas()
		if not list.Parent then
			return nil
		end
		local canvasHeight = math.ceil(listLayout.AbsoluteContentSize.Y + LIST_PAD_TOP + LIST_TRAILING_PAD)
		local maxScroll = math.max(canvasHeight - list.AbsoluteSize.Y, 0)
		local position = list.CanvasPosition
		return {
			canvasSize = UDim2.fromOffset(0, canvasHeight),
			clampY = position.Y > maxScroll,
			x = position.X,
			y = math.min(position.Y, maxScroll),
		}
	end
	local function applyListCanvas(plan)
		if not list.Parent then
			return
		end
		if list.CanvasSize ~= plan.canvasSize then
			list.CanvasSize = plan.canvasSize
		end
		if plan.clampY then
			list.CanvasPosition = Vector2.new(plan.x, plan.y)
		end
	end
	local function syncListCanvas()
		LayoutBatch.Enqueue(list, measureListCanvas, applyListCanvas)
	end
	listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(syncListCanvas)
	list:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncListCanvas)
	list.ChildAdded:Connect(syncListCanvas)
	list.ChildRemoved:Connect(syncListCanvas)
	local initialCanvas = measureListCanvas()
	if initialCanvas then
		applyListCanvas(initialCanvas)
	end

	local selectedText = Instance.new("TextLabel")
	selectedText.Name = UUID.Static("SelectedItemsText")
	selectedText.BorderSizePixel = 0
	selectedText.BackgroundTransparency = 1
	selectedText.TextSize = 12
	selectedText.FontFace = Constants.Font(Enum.FontWeight.Medium)
	selectedText.TextColor3 = text
	selectedText.TextTransparency = captionTransparency(theme)
	selectedText.TextXAlignment = Enum.TextXAlignment.Left
	selectedText.TextYAlignment = Enum.TextYAlignment.Center
	selectedText.TextTruncate = Enum.TextTruncate.AtEnd
	selectedText.RichText = true
	selectedText.Size = UDim2.new(1, -SIDE_PAD * 2, 0, SUMMARY_HEIGHT)
	selectedText.Position = UDim2.fromOffset(SIDE_PAD, SUMMARY_TOP)
	selectedText.Parent = content
	selectedText.Text = "None selected"

	local selectedDivider = Instance.new("Frame")
	selectedDivider.Name = UUID.Static("ComponentDivider")
	selectedDivider.BorderSizePixel = 0
	selectedDivider.BackgroundColor3 = accent
	selectedDivider.BackgroundTransparency = DIVIDER_REST
	selectedDivider.Size = UDim2.new(1, -SIDE_PAD * 2, 0, 1)
	selectedDivider.Position = UDim2.fromOffset(SIDE_PAD, FOOTER_DIVIDER_Y)
	selectedDivider.Parent = content

	-- UINotification recipe: a right-aligned horizontal list pins the pair to the
	-- popup's right edge at any width, leaving the round selection buttons at left.
	local footerActions = Instance.new("Frame")
	footerActions.Name = UUID.Static("FooterActions")
	footerActions.BorderSizePixel = 0
	footerActions.BackgroundTransparency = 1
	footerActions.Size = UDim2.new(1, -SIDE_PAD * 2, 0, BUTTON_HEIGHT)
	footerActions.Position = UDim2.fromOffset(SIDE_PAD, (FOOTER_HEIGHT - BUTTON_HEIGHT) / 2)
	footerActions.Parent = interactions
	local footerLayout = Instance.new("UIListLayout")
	footerLayout.FillDirection = Enum.FillDirection.Horizontal
	footerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	footerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	footerLayout.Padding = UDim.new(0, BUTTON_GAP)
	footerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	footerLayout.Parent = footerActions

	local cancelBtn = Instance.new("TextButton")
	cancelBtn.Name = UUID.Static("Cancel")
	cancelBtn.BorderSizePixel = 0
	cancelBtn.TextSize = 13
	cancelBtn.AutoButtonColor = false
	cancelBtn.TextColor3 = text
	cancelBtn.TextTransparency = cancelTextTransparency(theme)
	cancelBtn.BackgroundColor3 = neutral
	cancelBtn.BackgroundTransparency = CANCEL_BG_REST
	cancelBtn.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	cancelBtn.Size = UDim2.fromOffset(BUTTON_WIDTH, BUTTON_HEIGHT)
	cancelBtn.Text = "Cancel"
	cancelBtn.TextTruncate = Enum.TextTruncate.AtEnd
	cancelBtn.LayoutOrder = 1
	cancelBtn.Parent = footerActions
	addCorner(cancelBtn, UDim.new(0, math.floor(BUTTON_HEIGHT / 2)))
	local cancelShadow = Instance.new("UIShadow")
	cancelShadow.BlurRadius = UDim.new(0, 14)
	cancelShadow.Color = neutral
	cancelShadow.Transparency = 1
	cancelShadow.Parent = cancelBtn

	local confirmBtn = Instance.new("TextButton")
	confirmBtn.Name = UUID.Static("Confirm")
	confirmBtn.BorderSizePixel = 0
	confirmBtn.TextSize = 13
	confirmBtn.AutoButtonColor = false
	confirmBtn.TextColor3 = contrastInk(primary)
	confirmBtn.TextTransparency = 0
	confirmBtn.BackgroundColor3 = primary
	confirmBtn.BackgroundTransparency = 0
	confirmBtn.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	confirmBtn.Size = UDim2.fromOffset(BUTTON_WIDTH, BUTTON_HEIGHT)
	confirmBtn.Text = "Confirm"
	confirmBtn.TextTruncate = Enum.TextTruncate.AtEnd
	confirmBtn.LayoutOrder = 2
	confirmBtn.Parent = footerActions
	addCorner(confirmBtn, UDim.new(0, math.floor(BUTTON_HEIGHT / 2)))
	local confirmSheen = Instance.new("UIGradient")
	confirmSheen.Rotation = 90
	confirmSheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(0.86, 0.86, 0.86)),
	})
	confirmSheen.Parent = confirmBtn
	local confirmShadow = Instance.new("UIShadow")
	confirmShadow.BlurRadius = UDim.new(0, CONFIRM_BLUR_REST)
	confirmShadow.Offset = UDim2.fromOffset(0, 3)
	confirmShadow.Color = primary
	confirmShadow.Transparency = 1
	confirmShadow.Parent = confirmBtn

	self.Popup = popup
	self.Interactions = interactions
	self.Shadow = shadow
	self.Header = header
	self.HeaderTile = headTile
	self.HeaderGlyph = headGlyph
	self.ConfirmBtn = confirmBtn
	self.ConfirmShadow = confirmShadow
	self.CancelBtn = cancelBtn
	self.CancelShadow = cancelShadow
	self.List = list
	self.ListLayout = listLayout
	self.SelectedText = selectedText
	self.SearchBox = searchBox
	self.SelectAllBtn = selectAllBtn
	self.SelectAllShadow = selectAllShadow
	self.ClearBtn = clearBtn
	self.ClearShadow = clearShadow
	self.SearchIcon = searchIcon
	self._searchClearBtn = searchClearBtn
	self._searchClearIcon = searchClearIcon
	self.SelectAllIcon = selectAllIcon
	self.ClearBtnIcon = clearIcon
	self.Divider = selectedDivider
	self.Items = items
	self.MaxItems = maxItems
	self.OnConfirm = onConfirm
	self.OnCancel = onCancel
	self.Title = title
	self._shellGradient = shellGradient
	self._aura = aura
	self._searchStroke = searchStroke
	self._dividers = { selectedDivider }
	self._cleanupCallback = cleanupCallback
	self.IsOpen = false
	self._resolved = false
	self._itemObjects = {}
	self._selectedValues = {}
	self._inputConnection = nil
	self._scrollbarTimer = nil
	self._hideTimer = nil
	self._dividerFlashToken = 0

	local searchField = { Shell = searchArea, Focused = false }
	self._searchField = searchField

	local function applySearchFill(instant)
		local liveTheme = ThemeManager.GetTheme(self._theme)
		local fillColor = searchFieldColor(liveTheme)
		local fillTransparency = if searchField.Focused then SEARCH_BG_FOCUS else SEARCH_BG_REST
		if instant then
			Tween.CancelProperty(searchArea, "BackgroundColor3")
			Tween.CancelProperty(searchArea, "BackgroundTransparency")
			searchArea.BackgroundColor3 = fillColor
			searchArea.BackgroundTransparency = fillTransparency
		else
			Tween.Play(searchArea, "Click", { BackgroundTransparency = fillTransparency })
		end
	end

	local function resetDivider(me)
		me._dividerFlashToken = (me._dividerFlashToken or 0) + 1
		local divider = me.Divider
		if not divider then
			return
		end
		Tween.CancelProperty(divider, "BackgroundTransparency")
		divider.BackgroundTransparency = DIVIDER_REST
	end

	searchBox.Focused:Connect(function()
		searchField.Focused = true
		if not self.IsOpen then
			return
		end
		applySearchFill(false)
		Tween.Play(searchStroke, "Click", { Transparency = SEARCH_STROKE_FOCUS })
		Tween.Play(searchIcon, "Click", { ImageTransparency = SEARCH_ICON_FOCUS })
	end)
	searchBox.FocusLost:Connect(function()
		searchField.Focused = false
		if not self.IsOpen then
			return
		end
		local liveTheme = ThemeManager.GetTheme(self._theme)
		applySearchFill(false)
		Tween.Play(searchStroke, "Click", { Transparency = searchStrokeRest(liveTheme) })
		Tween.Play(searchIcon, "Click", { ImageTransparency = SEARCH_ICON_REST })
	end)

	-- Rows are a fill of the theme's neutral and a tint of the popup colour for selection.
	self._paintRow = function(_, obj, t)
		local neutralColor = themeNeutral(t)
		local accentColor = themeAccent(t)
		obj.baseColor = neutralColor
		obj.selectedColor = themeBase(t):Lerp(accentColor, 0.24)
		if obj.button then
			obj.button.BackgroundColor3 = if obj.selected then obj.selectedColor else obj.baseColor
		end
		if obj.iconTile then
			obj.iconTile.BackgroundColor3 = if obj.selected then accentColor else neutralColor
		end
		if obj.check then
			obj.check.ImageColor3 = accentColor
		end
	end

	self._retintItems = function(me, t)
		if not t then
			return
		end
		for _, obj in ipairs(me._itemObjects) do
			me:_paintRow(obj, t)
			if obj.nameLabel then
				obj.nameLabel.TextColor3 = themeText(t)
			end
			if obj.icon then
				obj.icon.ImageColor3 = rowIconColor(t, obj.selected)
			end
			if obj.shadow then
				obj.shadow.Color = t.ComponentShadowColor or obj.shadow.Color
			end
			if obj.selectionStatus then
				obj.selectionStatus.BackgroundColor3 = themeAccent(t)
			end
			if obj.check then
				obj.check.ImageColor3 = themeAccent(t)
			end
		end
	end

	self.ApplyTheme = function(me, newTheme)
		if not me.Popup then
			return
		end
		local t = ThemeManager.GetTheme(newTheme)
		me._theme = t
		local nextBase = themeBase(t)
		local nextText = themeText(t)
		local nextAccent = themeAccent(t)
		local nextPrimary = themePrimary(t)
		local nextNeutral = themeNeutral(t)
		me.Popup.BackgroundColor3 = nextBase
		me.Popup.BackgroundTransparency = 0
		if me.Shadow then
			me.Shadow.Color = (t and (t.PopupShadowColor or t.NotificationShadowColor)) or me.Shadow.Color
		end
		if me._shellGradient then
			stampGlassGradient(me._shellGradient, t)
		end
		if me._aura then
			me._aura.BackgroundColor3 = nextAccent
		end
		if me.HeaderTile and me.HeaderGlyph then
			stampHeaderTile(me.HeaderTile, me.HeaderGlyph, t)
		end
		me.Header.TextColor3 = t.PopupTextColor or me.Header.TextColor3
		me.Header.TextTransparency = titleTransparency(t)
		resetDivider(me)
		for _, divider in ipairs(me._dividers) do
			divider.BackgroundColor3 = nextAccent
			divider.BackgroundTransparency = DIVIDER_REST
		end
		if me._searchStroke then
			Tween.CancelProperty(me._searchStroke, "Transparency")
			me._searchStroke.Color = searchStrokeColor(t)
			if me._searchField.Focused then
				me._searchStroke.Transparency = SEARCH_STROKE_FOCUS
			else
				me._searchStroke.Transparency = searchStrokeRest(t)
			end
		end
		me.SearchIcon.ImageColor3 = themeMuted(t)
		Tween.CancelProperty(me.SearchIcon, "ImageTransparency")
		me.SearchIcon.ImageTransparency = if me._searchField.Focused then SEARCH_ICON_FOCUS else SEARCH_ICON_REST
		me.SearchBox.TextColor3 = nextText
		me.SearchBox.PlaceholderColor3 = themeMuted(t)
		me.SearchBox.TextTransparency = SEARCH_TEXT_REST
		me._searchClearBtn.BackgroundColor3 = nextText
		Tween.CancelProperty(me._searchClearBtn, "BackgroundTransparency")
		me._searchClearBtn.BackgroundTransparency = SEARCH_CLEAR_BG_REST
		me._searchClearIcon.ImageColor3 = themeMuted(t)
		Tween.CancelProperty(me._searchClearIcon, "ImageTransparency")
		me._searchClearIcon.ImageTransparency = SEARCH_CLEAR_ICON_REST
		applySearchFill(true)
		me.Interactions.BackgroundColor3 = (t and t.PopupShadowColor) or me.Interactions.BackgroundColor3
		me.Interactions.BackgroundTransparency = 1
		me.SelectedText.TextColor3 = nextText
		me.SelectedText.TextTransparency = captionTransparency(t)
		me.ConfirmBtn.TextColor3 = contrastInk(nextPrimary)
		me.ConfirmBtn.TextTransparency = 0
		me.ConfirmBtn.BackgroundColor3 = nextPrimary
		me.ConfirmBtn.BackgroundTransparency = 0
		me.ConfirmShadow.Color = nextPrimary
		me.CancelBtn.TextColor3 = nextText
		me.CancelBtn.TextTransparency = cancelTextTransparency(t)
		me.CancelBtn.BackgroundColor3 = nextNeutral
		me.CancelBtn.BackgroundTransparency = CANCEL_BG_REST
		me.CancelShadow.Color = nextNeutral
		local selectAllDim = me.MaxItems ~= math.huge
		me.SelectAllBtn.BackgroundColor3 = nextNeutral
		Tween.CancelProperty(me.SelectAllBtn, "BackgroundTransparency")
		me.SelectAllBtn.BackgroundTransparency = selectAllDim and ICON_BTN_BG_DIM or ICON_BTN_BG_REST
		me.SelectAllShadow.Color = nextNeutral
		me.SelectAllIcon.ImageColor3 = nextText
		Tween.CancelProperty(me.SelectAllIcon, "ImageTransparency")
		me.SelectAllIcon.ImageTransparency = selectAllDim and ICON_BTN_ICON_DIM or ICON_BTN_ICON_REST
		me.ClearBtn.BackgroundColor3 = nextNeutral
		Tween.CancelProperty(me.ClearBtn, "BackgroundTransparency")
		me.ClearBtn.BackgroundTransparency = ICON_BTN_BG_REST
		me.ClearShadow.Color = nextNeutral
		me.ClearBtnIcon.ImageColor3 = nextText
		Tween.CancelProperty(me.ClearBtnIcon, "ImageTransparency")
		me.ClearBtnIcon.ImageTransparency = ICON_BTN_ICON_REST
		me:_retintItems(t)
	end

	self._flashDivider = function(_self)
		local divider = self.Divider
		if not divider then
			return
		end
		Tween.CancelProperty(divider, "BackgroundTransparency")
		self._dividerFlashToken = (self._dividerFlashToken or 0) + 1
		local token = self._dividerFlashToken
		local down = Tween.Play(divider, "Fast", { BackgroundTransparency = 0 })
		if not (down and down.Tween) then
			return
		end
		down.Tween.Completed:Connect(function(state)
			if self._dividerFlashToken ~= token or state ~= Enum.PlaybackState.Completed then
				return
			end
			local up = Tween.Play(divider, "Fast", { BackgroundTransparency = DIVIDER_REST })
			if up and up.Tween then
				up.Tween.Completed:Connect(function(state2)
					if self._dividerFlashToken == token and state2 == Enum.PlaybackState.Completed then
						divider.BackgroundTransparency = DIVIDER_REST
					end
				end)
			end
		end)
	end

	self._toggleItem = function(me, itemObj)
		local isSelected = itemObj.selected
		if me.MaxItems == 1 then
			if not isSelected then
				for _, obj in ipairs(me._itemObjects) do
					if obj.selected then
						me:_setItemSelected(obj, false)
					end
				end
				me._selectedValues = {}
				me:_setItemSelected(itemObj, true)
				table.insert(me._selectedValues, itemObj.value)
			else
				me:_setItemSelected(itemObj, false)
				for i, v in ipairs(me._selectedValues) do
					if v == itemObj.value then
						table.remove(me._selectedValues, i)
						break
					end
				end
			end
		else
			if not isSelected then
				if #me._selectedValues >= me.MaxItems then
					return
				end
				me:_setItemSelected(itemObj, true)
				table.insert(me._selectedValues, itemObj.value)
			else
				me:_setItemSelected(itemObj, false)
				for i, v in ipairs(me._selectedValues) do
					if v == itemObj.value then
						table.remove(me._selectedValues, i)
						break
					end
				end
			end
		end
		me:_updateSelectedText()
	end

	self._setItemSelected = function(me, itemObj, selected, flash)
		itemObj.selected = selected
		local live = me._theme or theme
		if selected then
			if flash ~= false then
				me:_flashDivider()
			end
			itemObj.button.Name = UUID.Generate("DropdownItem")
			if itemObj.button then
				me:_paintRow(itemObj, live)
				Tween.Play(itemObj.button, "Fast", { BackgroundTransparency = ROW_SELECTED_BG })
			end
			if itemObj.iconTile then
				Tween.Play(itemObj.iconTile, "Fast", {
					BackgroundTransparency = if itemObj.hovered
						then ROW_TILE_SELECTED_HOVER
						else ROW_TILE_SELECTED_REST,
				})
			end
			if itemObj.nameLabel then
				Tween.Play(itemObj.nameLabel, "Fast", { TextTransparency = ROW_NAME_SELECTED })
			end
			if itemObj.icon then
				itemObj.icon.ImageColor3 = rowIconColor(live, true)
				Tween.Play(itemObj.icon, "Fast", {
					ImageTransparency = if itemObj.hovered then ROW_ICON_SELECTED_HOVER else ROW_ICON_SELECTED,
				})
			end
			if itemObj.check then
				Tween.Play(itemObj.check, "Fast", { ImageTransparency = ROW_CHECK_SELECTED })
			end
			if itemObj.shadow then
				Tween.Play(itemObj.shadow, "Fast", {
					Transparency = if itemObj.hovered then ROW_SHADOW_HOVER else ROW_SHADOW_REST,
				})
			end
			if itemObj.selectionStatus then
				Tween.Play(
					itemObj.selectionStatus,
					"Fast",
					{ BackgroundTransparency = 0, Size = UDim2.new(0, ROW_BAR_WIDTH, ROW_BAR_HEIGHT, 0) }
				)
			end
		else
			itemObj.button.Name = UUID.Generate("DropdownItem")
			if itemObj.button then
				me:_paintRow(itemObj, live)
				Tween.Play(itemObj.button, "Fast", {
					BackgroundTransparency = if itemObj.hovered then ROW_NEUTRAL_HOVER else ROW_NEUTRAL_REST,
				})
			end
			if itemObj.iconTile then
				Tween.Play(itemObj.iconTile, "Fast", {
					BackgroundTransparency = if itemObj.hovered
						then ROW_TILE_UNSELECTED_HOVER
						else ROW_TILE_UNSELECTED_REST,
				})
			end
			if itemObj.nameLabel then
				Tween.Play(itemObj.nameLabel, "Fast", { TextTransparency = ROW_NAME_UNSELECTED })
			end
			if itemObj.icon then
				itemObj.icon.ImageColor3 = rowIconColor(live, false)
				Tween.Play(itemObj.icon, "Fast", {
					ImageTransparency = if itemObj.hovered then ROW_ICON_UNSELECTED_HOVER else ROW_ICON_UNSELECTED,
				})
			end
			if itemObj.check then
				Tween.Play(itemObj.check, "Fast", { ImageTransparency = ROW_CHECK_HIDDEN })
			end
			if itemObj.shadow then
				Tween.Play(itemObj.shadow, "Fast", { Transparency = 1 })
			end
			if itemObj.selectionStatus then
				Tween.Play(
					itemObj.selectionStatus,
					"Fast",
					{ BackgroundTransparency = 1, Size = UDim2.fromOffset(ROW_BAR_WIDTH, 0) }
				)
			end
		end
	end

	self.SetSelection = function(me, values)
		for _, obj in ipairs(me._itemObjects) do
			if obj.selected then
				me:_setItemSelected(obj, false, false)
			end
		end
		me._selectedValues = {}
		for _, value in ipairs(values) do
			for _, obj in ipairs(me._itemObjects) do
				if obj.value == value then
					me:_setItemSelected(obj, true, false)
					table.insert(me._selectedValues, value)
					break
				end
			end
		end
		me:_updateSelectedText()
	end

	self.ClearSelection = function(me)
		for _, obj in ipairs(me._itemObjects) do
			if obj.selected then
				me:_setItemSelected(obj, false, false)
			end
		end
		me._selectedValues = {}
		me:_updateSelectedText()
	end

	self._alertSelectAllUnavailable = function(me)
		local limit = me.MaxItems
		local message = string.format(
			"Select All is unavailable because this dropdown allows at most %d selection%s.",
			limit,
			limit == 1 and "" or "s"
		)
		local window = me._window
		if window and type(window.Alert) == "function" then
			window:Alert({
				Title = "Select All unavailable",
				Description = message,
				Duration = 4,
			})
		else
			Notification.new(me.Popup, {
				Type = "Alert",
				Title = "Select All unavailable",
				Description = message,
				Duration = 4,
			}, me._theme):Show()
		end
	end

	self.SelectAll = function(me)
		if me.MaxItems ~= math.huge then
			me:_alertSelectAllUnavailable()
			return
		end
		local added = 0
		for _, obj in ipairs(me._itemObjects) do
			if not obj.selected then
				me:_setItemSelected(obj, true, false)
				table.insert(me._selectedValues, obj.value)
				added = added + 1
			end
		end
		if added > 0 and me.IsOpen then
			me:_flashDivider()
		end
		me:_updateSelectedText()
	end

	self._filterItems = function(me, query)
		local lower = string.lower(query or "")
		local accentColor = (me._theme and me._theme.AccentColor) or Color3.fromRGB(96, 165, 250)
		-- Search is plain text, so the query is never treated as a pattern.
		for _, obj in ipairs(me._itemObjects) do
			local matched = (lower == "") or (string.find(string.lower(obj.name), lower, 1, true) ~= nil)
			obj.button.Visible = matched
			if obj.nameLabel then
				local hl = matched and lower ~= "" and SearchFilter.Highlight(obj.name, lower, accentColor) or nil
				if hl then
					obj.nameLabel.RichText = true
					obj.nameLabel.Text = hl
				else
					obj.nameLabel.Text = obj.name
				end
			end
		end
		syncListCanvas()
	end

	self._updateSelectedText = function(me)
		local names = {}
		for _, obj in ipairs(me._itemObjects) do
			if obj.selected then
				table.insert(names, obj.name)
			end
		end
		if #names > 0 then
			me.SelectedText.Text = string.format("{ %s }", table.concat(names, ", "))
		else
			me.SelectedText.Text = "None selected"
		end
	end

	self._Confirm = function(me)
		if me._resolved then
			return
		end
		me._resolved = true
		local selected = {}
		for _, obj in ipairs(me._itemObjects) do
			if obj.selected then
				table.insert(selected, { name = obj.name, value = obj.value })
			end
		end
		me:Close()
		me.OnConfirm(selected)
	end

	self._Cancel = function(me)
		if me._resolved then
			return
		end
		me._resolved = true
		me:Close()
		me.OnCancel()
	end

	self._buildItems = function()
		for _, obj in ipairs(self._itemObjects) do
			obj.button:Destroy()
		end
		self._itemObjects = {}
		self._selectedValues = {}
		local liveTheme = ActiveTheme.theme or self._theme or theme
		local rowBase = themeNeutral(liveTheme)
		local rowSelected = themeBase(liveTheme):Lerp(themeAccent(liveTheme), 0.24)
		local rowText = themeText(liveTheme)
		local rowAccent = themeAccent(liveTheme)
		for _, itemData in ipairs(self.Items) do
			local name = itemData.name or "Item"
			local icon = itemData.icon or IconProvider.Get("circle") or "rbxassetid://130359823580534"
			local value = itemData.value or name
			local button = Instance.new("TextButton")
			button.Name = UUID.Generate("DropdownSearch")
			button.BorderSizePixel = 0
			button.Text = ""
			button.TextTransparency = 1
			button.AutoButtonColor = false
			button.BackgroundColor3 = rowBase
			button.BackgroundTransparency = ROW_NEUTRAL_REST
			button.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
			button.Parent = self.List
			addCorner(button, UDim.new(0, CORNER_CARD))

			local selectionStatus = Instance.new("Frame")
			selectionStatus.Name = UUID.Static("SelectionStatus")
			selectionStatus.BorderSizePixel = 0
			selectionStatus.BackgroundColor3 = rowAccent
			selectionStatus.BackgroundTransparency = 1
			selectionStatus.AnchorPoint = Vector2.new(0, 0.5)
			selectionStatus.Size = UDim2.fromOffset(ROW_BAR_WIDTH, 0)
			selectionStatus.Position = UDim2.new(0, -ROW_BAR_INSET, 0.5, 0)
			selectionStatus.Parent = button
			addCorner(selectionStatus, UDim.new(1, 0))

			local iconTile = Instance.new("Frame")
			iconTile.Name = UUID.Static("ItemIconTile")
			iconTile.BorderSizePixel = 0
			iconTile.BackgroundColor3 = rowBase
			iconTile.BackgroundTransparency = ROW_TILE_UNSELECTED_REST
			iconTile.Size = UDim2.fromOffset(ROW_ICON_TILE, ROW_ICON_TILE)
			iconTile.Position = UDim2.fromOffset(ROW_ICON_TILE_X, ROW_ICON_TILE_Y)
			iconTile.Parent = button
			addCorner(iconTile, UDim.new(0, ROW_ICON_TILE_CORNER))

			local itemImage = Instance.new("ImageLabel")
			itemImage.Name = UUID.Static("ItemImage")
			itemImage.BorderSizePixel = 0
			itemImage.BackgroundTransparency = 1
			itemImage.ImageTransparency = ROW_ICON_UNSELECTED
			itemImage.AnchorPoint = Vector2.new(0.5, 0.5)
			itemImage.Image = icon
			itemImage.ImageColor3 = rowIconColor(liveTheme, false)
			itemImage.Size = UDim2.fromOffset(ROW_ICON_SIZE, ROW_ICON_SIZE)
			itemImage.Position = UDim2.fromScale(0.5, 0.5)
			itemImage.Parent = iconTile
			local itemAspect = Instance.new("UIAspectRatioConstraint")
			itemAspect.DominantAxis = Enum.DominantAxis.Height
			itemAspect.Parent = itemImage

			local itemName = Instance.new("TextLabel")
			itemName.Name = UUID.Static("ItemName")
			itemName.BorderSizePixel = 0
			itemName.BackgroundTransparency = 1
			itemName.TextSize = 13
			itemName.TextXAlignment = Enum.TextXAlignment.Left
			itemName.TextYAlignment = Enum.TextYAlignment.Center
			itemName.TextTruncate = Enum.TextTruncate.AtEnd
			itemName.TextTransparency = ROW_NAME_UNSELECTED
			itemName.FontFace = Constants.Font(Enum.FontWeight.Medium)
			itemName.TextColor3 = rowText
			itemName.Size = UDim2.new(1, -(ROW_NAME_X + ROW_TEXT_RIGHT_RESERVE), 1, 0)
			itemName.Position = UDim2.fromOffset(ROW_NAME_X, 0)
			itemName.Text = name
			itemName.Parent = button

			local itemCheck = Instance.new("ImageLabel")
			itemCheck.Name = UUID.Static("ItemCheck")
			itemCheck.BorderSizePixel = 0
			itemCheck.BackgroundTransparency = 1
			itemCheck.AnchorPoint = Vector2.new(0.5, 0.5)
			itemCheck.Position = UDim2.new(1, -ROW_CHECK_INSET, 0.5, 0)
			itemCheck.Size = UDim2.fromOffset(ROW_CHECK_SIZE, ROW_CHECK_SIZE)
			itemCheck.Image = IconProvider.Get("check", "check-line") or ""
			itemCheck.ImageColor3 = rowAccent
			itemCheck.ImageTransparency = ROW_CHECK_HIDDEN
			itemCheck.Parent = button

			local itemShadow = Instance.new("UIShadow")
			itemShadow.Color = (liveTheme and liveTheme.ComponentShadowColor) or Color3.fromRGB(0, 0, 0)
			itemShadow.Transparency = 1
			itemShadow.BlurRadius = UDim.new(0, ROW_SHADOW_BLUR)
			itemShadow.Parent = button

			local obj = {
				button = button,
				iconTile = iconTile,
				nameLabel = itemName,
				selectionStatus = selectionStatus,
				icon = itemImage,
				check = itemCheck,
				shadow = itemShadow,
				value = value,
				name = name,
				selected = false,
				hovered = false,
				baseColor = rowBase,
				selectedColor = rowSelected,
			}
			table.insert(self._itemObjects, obj)
			button.MouseButton1Click:Connect(function()
				self:_toggleItem(obj)
			end)
			button.MouseEnter:Connect(function()
				obj.hovered = true
				local hoveredSelected = obj.selected
				Tween.Play(button, "HoverIn", {
					BackgroundTransparency = if hoveredSelected then ROW_SELECTED_BG else ROW_NEUTRAL_HOVER,
				})
				Tween.Play(iconTile, "HoverIn", {
					BackgroundTransparency = if hoveredSelected
						then ROW_TILE_SELECTED_HOVER
						else ROW_TILE_UNSELECTED_HOVER,
				})
				Tween.Play(itemImage, "HoverIn", {
					ImageTransparency = if hoveredSelected then ROW_ICON_SELECTED_HOVER else ROW_ICON_UNSELECTED_HOVER,
				})
				Tween.Play(itemShadow, "HoverIn", {
					Transparency = if hoveredSelected then ROW_SHADOW_HOVER else 1,
				})
			end)
			button.MouseLeave:Connect(function()
				obj.hovered = false
				local leftSelected = obj.selected
				Tween.Play(button, "HoverOut", {
					BackgroundTransparency = if leftSelected then ROW_SELECTED_BG else ROW_NEUTRAL_REST,
				})
				Tween.Play(iconTile, "HoverOut", {
					BackgroundTransparency = if leftSelected then ROW_TILE_SELECTED_REST else ROW_TILE_UNSELECTED_REST,
				})
				Tween.Play(itemImage, "HoverOut", {
					ImageTransparency = if leftSelected then ROW_ICON_SELECTED else ROW_ICON_UNSELECTED,
				})
				Tween.Play(itemShadow, "HoverOut", {
					Transparency = if leftSelected then ROW_SHADOW_REST else 1,
				})
			end)
		end
		syncListCanvas()
	end
	self:_buildItems()
	if #default > 0 then
		self:SetSelection(default)
	end
	self:_updateSelectedText()

	confirmBtn.MouseButton1Click:Connect(function()
		self:_Confirm()
	end)
	cancelBtn.MouseButton1Click:Connect(function()
		self:_Cancel()
	end)
	selectAllBtn.MouseButton1Click:Connect(function()
		self:SelectAll()
	end)
	clearBtn.MouseButton1Click:Connect(function()
		self:ClearSelection()
	end)
	selectAllBtn.MouseEnter:Connect(function()
		if self.MaxItems ~= math.huge then
			return
		end
		Tween.Play(selectAllBtn, "Fast", { BackgroundTransparency = ICON_BTN_BG_HOVER })
		Tween.Play(selectAllIcon, "Fast", { ImageTransparency = ICON_BTN_ICON_HOVER })
	end)
	selectAllBtn.MouseLeave:Connect(function()
		if self.MaxItems ~= math.huge then
			Tween.Play(selectAllBtn, "Fast", { BackgroundTransparency = ICON_BTN_BG_DIM })
			Tween.Play(selectAllIcon, "Fast", { ImageTransparency = ICON_BTN_ICON_DIM })
			return
		end
		Tween.Play(selectAllBtn, "Fast", { BackgroundTransparency = ICON_BTN_BG_REST })
		Tween.Play(selectAllIcon, "Fast", { ImageTransparency = ICON_BTN_ICON_REST })
	end)
	clearBtn.MouseEnter:Connect(function()
		Tween.Play(clearBtn, "Fast", { BackgroundTransparency = ICON_BTN_BG_HOVER })
		Tween.Play(clearIcon, "Fast", { ImageTransparency = ICON_BTN_ICON_HOVER })
	end)
	clearBtn.MouseLeave:Connect(function()
		Tween.Play(clearBtn, "Fast", { BackgroundTransparency = ICON_BTN_BG_REST })
		Tween.Play(clearIcon, "Fast", { ImageTransparency = ICON_BTN_ICON_REST })
	end)
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		searchClearBtn.Visible = searchBox.Text ~= ""
		self:_filterItems(searchBox.Text)
	end)
	searchClearBtn.MouseEnter:Connect(function()
		Tween.Play(searchClearBtn, "Fast", { BackgroundTransparency = SEARCH_CLEAR_BG_HOVER })
	end)
	searchClearBtn.MouseLeave:Connect(function()
		Tween.Play(searchClearBtn, "Fast", { BackgroundTransparency = SEARCH_CLEAR_BG_REST })
	end)
	searchClearBtn.MouseButton1Click:Connect(function()
		if searchBox.Text ~= "" then
			searchBox.Text = ""
		else
			self:_filterItems("")
		end
	end)
	confirmBtn.MouseEnter:Connect(function()
		Tween.Play(confirmShadow, "Fast", {
			BlurRadius = UDim.new(0, CONFIRM_BLUR_HOVER),
			Transparency = CONFIRM_GLOW_HOVER,
		})
	end)
	confirmBtn.MouseLeave:Connect(function()
		Tween.Play(confirmShadow, "Fast", {
			BlurRadius = UDim.new(0, CONFIRM_BLUR_REST),
			Transparency = CONFIRM_GLOW_REST,
		})
	end)
	cancelBtn.MouseEnter:Connect(function()
		local liveTheme = ThemeManager.GetTheme(self._theme)
		Tween.Play(cancelBtn, "Fast", {
			BackgroundTransparency = CANCEL_BG_HOVER,
			TextTransparency = titleTransparency(liveTheme),
		})
	end)
	cancelBtn.MouseLeave:Connect(function()
		local liveTheme = ThemeManager.GetTheme(self._theme)
		Tween.Play(cancelBtn, "Fast", {
			BackgroundTransparency = CANCEL_BG_REST,
			TextTransparency = cancelTextTransparency(liveTheme),
		})
	end)

	self.SetContent = function(_self, contentSettings)
		if not self.Popup then
			return
		end
		contentSettings = contentSettings or {}
		local newTitle = contentSettings.Title or "Select Items"
		local liveTheme = ThemeManager.GetTheme(contentSettings.Theme or self._theme)
		self._theme = liveTheme
		self._window = contentSettings.Window or self._window
		local newTitleColor = contentSettings.TitleColor
			or (liveTheme and liveTheme.PopupTextColor)
			or Color3.fromRGB(255, 255, 255)
		local newItems = contentSettings.Items or {}
		local newDefault = contentSettings.Default or {}
		local newMaxItems = contentSettings.MaxItemsChoosable or math.huge
		local oldItems = self.Items or {}
		self.MaxItems = newMaxItems
		self.Items = newItems
		self.OnConfirm = contentSettings.OnConfirm or function() end
		self.OnCancel = contentSettings.OnCancel or function() end
		self.Title = newTitle
		self.Header.Text = newTitle
		self.Header.TextColor3 = newTitleColor
		self.Header.TextTransparency = titleTransparency(liveTheme)
		self.SelectedText.TextTransparency = captionTransparency(liveTheme)
		if not itemsEqual(oldItems, newItems) then
			self:_buildItems()
		end
		self:_retintItems(liveTheme)
		self:SetSelection(newDefault)
		self:_updateSelectedText()
		self._resolved = false
		local selectAllDim = newMaxItems ~= math.huge
		self.SelectAllBtn.Visible = true
		Tween.CancelProperty(self.SelectAllBtn, "BackgroundTransparency")
		self.SelectAllBtn.BackgroundTransparency = selectAllDim and ICON_BTN_BG_DIM or ICON_BTN_BG_REST
		Tween.CancelProperty(self.SelectAllIcon, "ImageTransparency")
		self.SelectAllIcon.ImageTransparency = selectAllDim and ICON_BTN_ICON_DIM or ICON_BTN_ICON_REST
	end

	self.Open = function(_self)
		if not self.Popup then
			return
		end
		if self._hideTimer then
			task.cancel(self._hideTimer)
			self._hideTimer = nil
		end
		self.IsOpen = true
		self._resolved = false
		local liveTheme = ThemeManager.GetTheme(ActiveTheme.theme or self._theme or theme)
		Tween.CancelAllUnder(self.Popup)
		resetDivider(self)
		if self.SearchBox then
			self.SearchBox.Text = ""
			self.SearchBox.TextColor3 = themeText(liveTheme)
			self.SearchBox.PlaceholderColor3 = themeMuted(liveTheme)
		end
		self._searchClearBtn.Visible = false
		self._searchClearBtn.BackgroundColor3 = themeText(liveTheme)
		Tween.CancelProperty(self._searchClearBtn, "BackgroundTransparency")
		self._searchClearBtn.BackgroundTransparency = SEARCH_CLEAR_BG_REST
		self._searchClearIcon.ImageColor3 = themeMuted(liveTheme)
		Tween.CancelProperty(self._searchClearIcon, "ImageTransparency")
		self._searchClearIcon.ImageTransparency = SEARCH_CLEAR_ICON_REST
		self:_filterItems("")
		self._searchField.Focused = false
		applySearchFill(true)
		if self._searchStroke then
			self._searchStroke.Color = searchStrokeColor(liveTheme)
		end
		self.SearchIcon.ImageColor3 = themeMuted(liveTheme)
		self.SearchIcon.ImageTransparency = SEARCH_ICON_REST
		self.SearchBox.TextTransparency = SEARCH_TEXT_REST
		self.Header.TextTransparency = titleTransparency(liveTheme)
		self.SelectedText.TextColor3 = themeText(liveTheme)
		self.SelectedText.TextTransparency = captionTransparency(liveTheme)
		self.Interactions.BackgroundTransparency = 1
		self.ConfirmBtn.TextTransparency = 0
		self.ConfirmBtn.BackgroundTransparency = 0
		self.CancelBtn.TextTransparency = cancelTextTransparency(liveTheme)
		self.CancelBtn.BackgroundTransparency = CANCEL_BG_REST
		self.ClearBtn.BackgroundTransparency = ICON_BTN_BG_REST
		local selectAllDim = self.MaxItems ~= math.huge
		self.SelectAllBtn.BackgroundTransparency = selectAllDim and ICON_BTN_BG_DIM or ICON_BTN_BG_REST
		self.ClearBtnIcon.ImageTransparency = ICON_BTN_ICON_REST
		self.SelectAllIcon.ImageTransparency = selectAllDim and ICON_BTN_ICON_DIM or ICON_BTN_ICON_REST
		for _, obj in ipairs(self._itemObjects) do
			self:_paintRow(obj, liveTheme)
			obj.hovered = false
			if obj.button then
				obj.button.BackgroundTransparency = if obj.selected then ROW_SELECTED_BG else ROW_NEUTRAL_REST
			end
			if obj.iconTile then
				obj.iconTile.BackgroundTransparency = if obj.selected
					then ROW_TILE_SELECTED_REST
					else ROW_TILE_UNSELECTED_REST
			end
			if obj.nameLabel then
				obj.nameLabel.TextColor3 = themeText(liveTheme)
				obj.nameLabel.TextTransparency = if obj.selected then ROW_NAME_SELECTED else ROW_NAME_UNSELECTED
			end
			if obj.icon then
				obj.icon.ImageColor3 = rowIconColor(liveTheme, obj.selected)
				obj.icon.ImageTransparency = if obj.selected then ROW_ICON_SELECTED else ROW_ICON_UNSELECTED
			end
			if obj.check then
				obj.check.ImageColor3 = themeAccent(liveTheme)
				obj.check.ImageTransparency = if obj.selected then ROW_CHECK_SELECTED else ROW_CHECK_HIDDEN
			end
			if obj.selectionStatus then
				if obj.selected then
					obj.selectionStatus.BackgroundTransparency = 0
					obj.selectionStatus.Size = UDim2.new(0, ROW_BAR_WIDTH, ROW_BAR_HEIGHT, 0)
				else
					obj.selectionStatus.BackgroundTransparency = 1
					obj.selectionStatus.Size = UDim2.fromOffset(ROW_BAR_WIDTH, 0)
				end
			end
			if obj.shadow then
				obj.shadow.BlurRadius = UDim.new(0, ROW_SHADOW_BLUR)
				obj.shadow.Transparency = if obj.selected then ROW_SHADOW_REST else 1
			end
		end
		self.Popup.Visible = true
		self.Popup.GroupTransparency = 1
		self.Popup.BackgroundTransparency = 0
		self.Shadow.Transparency = 1
		self.ConfirmShadow.Transparency = 1
		self.ConfirmShadow.BlurRadius = UDim.new(0, CONFIRM_BLUR_REST)
		self.CancelShadow.Transparency = 1
		self.SelectAllShadow.Transparency = 1
		self.ClearShadow.Transparency = 1
		PopupSurface.ChromeIn(self.Popup)
		if self._searchStroke then
			Tween.CancelProperty(self._searchStroke, "Transparency")
			self._searchStroke.Transparency = searchStrokeRest(liveTheme)
		end
		Tween.Play(self.Popup, "Fast", { GroupTransparency = 0 })
		Tween.Play(self.Shadow, "Fast", { Transparency = SHADOW_REST })
		Tween.Play(self.ConfirmShadow, "Fast", {
			BlurRadius = UDim.new(0, CONFIRM_BLUR_REST),
			Transparency = CONFIRM_GLOW_REST,
		})
		Tween.Play(self.CancelShadow, "Fast", { Transparency = 1 })
		Tween.Play(self.SelectAllShadow, "Fast", { Transparency = 1 })
		Tween.Play(self.ClearShadow, "Fast", { Transparency = 1 })
		-- ChromeIn restores a close-time snapshot; row shadows follow the current selection.
		for _, obj in ipairs(self._itemObjects) do
			if obj.shadow then
				Tween.Play(obj.shadow, "Fast", {
					BlurRadius = UDim.new(0, ROW_SHADOW_BLUR),
					Transparency = if obj.selected then ROW_SHADOW_REST else 1,
				})
			end
		end
		self:_connectOutsideClick()
		if self.List then
			if not self._scrollConnection then
				self._scrollConnection = self.List:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
					self:_showScrollbar()
				end)
			end
		end
	end

	self.Close = function(_self)
		if not self.Popup then
			return
		end
		if not self.IsOpen then
			return
		end
		self.IsOpen = false
		resetDivider(self)
		self:_disconnectOutsideClick()
		PopupSurface.ChromeOut(self.Popup)
		if self._inputConnection then
			self._inputConnection:Disconnect()
			self._inputConnection = nil
		end
		if self._scrollbarTimer then
			task.cancel(self._scrollbarTimer)
			self._scrollbarTimer = nil
		end
		if self._hideTimer then
			task.cancel(self._hideTimer)
			self._hideTimer = nil
		end
		Tween.Play(self.Popup, "Fast", { GroupTransparency = 1 })
		Tween.Play(self.Shadow, "Fast", { Transparency = 1 })
		Tween.Play(self.ConfirmShadow, "Fast", {
			BlurRadius = UDim.new(0, CONFIRM_BLUR_REST),
			Transparency = 1,
		})
		Tween.Play(self.CancelShadow, "Fast", { Transparency = 1 })
		Tween.Play(self.SelectAllShadow, "Fast", { Transparency = 1 })
		Tween.Play(self.ClearShadow, "Fast", { Transparency = 1 })
		self._hideTimer = task.delay(0.35, function()
			if not self.IsOpen and self.Popup then
				self.Popup.Visible = false
			end
			self._hideTimer = nil
		end)
	end

	self._connectOutsideClick = function(_self)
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
				self:_Confirm()
			end
		end)
	end

	self._disconnectOutsideClick = function(me)
		if me._outsideConn then
			me._outsideConn:Disconnect()
			me._outsideConn = nil
		end
	end

	self.Hide = function(me)
		if not me.Popup then
			return
		end
		Tween.CancelAllUnder(me.Popup)
		resetDivider(me)
		me.Popup.GroupTransparency = 1
		me.Popup.Visible = false
		me.IsOpen = false
		me:_disconnectOutsideClick()
		if me._inputConnection then
			me._inputConnection:Disconnect()
			me._inputConnection = nil
		end
		if me._hideTimer then
			task.cancel(me._hideTimer)
			me._hideTimer = nil
		end
		if me._scrollbarTimer then
			task.cancel(me._scrollbarTimer)
			me._scrollbarTimer = nil
		end
	end

	-- Cross-popup dismissal commits like a click-off.
	self.Dismiss = function(me)
		me:_Confirm()
	end

	self.Destroy = function(me)
		if me._inputConnection then
			me._inputConnection:Disconnect()
			me._inputConnection = nil
		end
		if me._scrollConnection then
			me._scrollConnection:Disconnect()
			me._scrollConnection = nil
		end
		if me._hideTimer then
			task.cancel(me._hideTimer)
			me._hideTimer = nil
		end
		if me._scrollbarTimer then
			task.cancel(me._scrollbarTimer)
			me._scrollbarTimer = nil
		end
		me:_disconnectOutsideClick()
		if me.Popup then
			Tween.CancelAllUnder(me.Popup)
			me.Popup:Destroy()
			me.Popup = nil
		end
		if me._cleanupCallback then
			me._cleanupCallback()
			me._cleanupCallback = nil
		end
	end

	self._showScrollbar = function(_self)
		-- Scrollbar.Attach owns the CanvasPosition hook; kept for existing call sites.
	end

	return self
end

return DropdownPopUp
