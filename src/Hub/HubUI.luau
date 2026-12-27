--[[
	Aetheris/Hub/HubUI.luau

	Native Plugins & Scripts Hub page: square vertical Forge-style cards,
	search, filters, sorting, pagination, plugin and UIConfig apply, personal
	library actions and consent-gated script execution. Built on HubSchema,
	HubStore, HubCatalog and HubRunner.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)

local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local HubSchema = require("./HubSchema")
local HubStore = require("./HubStore")
local HubCatalog = require("./HubCatalog")
local HubRunner = require("./HubRunner")
local IconProvider = require("../Utils/IconProvider")
local Constants = require("../Constants")
local ThemeManager = require("../Themes/ThemeManager")
local ThemeDefinitions = require("../Themes/ThemeDefinitions")
local Tween = require("../Utils/Tween")
local PopupSurface = require("../Utils/PopupSurface")
local Sound = require("../Utils/Sound")
local LayoutBatch = require("../Utils/LayoutBatch")
local ScrollBar = require("../Utils/ScrollBar")
local SettingsStore = require("../Core/Settings/SettingsStore")
local UUID = require("../Utils/UUID")
local UIChangelog = require("../Core/UIChangelog")

local HubUI = {}
HubUI.__index = HubUI

local MIN_COLUMNS = 3
local MAX_COLUMNS = 5
local MIN_CARD_WIDTH = 190
local CARD_PADDING = 12
local CARD_GAP = 10
local CARD_EXTRA_HEIGHT = 12
local CARD_BODY_BLOCK = 170
local CARD_MIN_TITLE_TOP = CARD_PADDING + 24 + 2
local CARD_IMAGE_OVERHANG = 36
-- Rebuilding cards on every width bucket flickers during a resize drag; wait for the drag to settle.
local LAYOUT_SETTLE_SECONDS = 0.12
local PRIMARY_WIDTH = 84
local PRIMARY_WIDTH_NARROW = 74
local PRIMARY_HEIGHT = 26
local POPUP_CORNER = 20
local POPUP_SHADOW_BLUR = 40
local POPUP_SHADOW_OFFSET_Y = 12
local POPUP_SHADOW_OPEN = 0.28
local POPUP_CLOSE_DELAY = 0.35
local MAX_VISIBLE_CATEGORIES = 12
local MAX_VISIBLE_TAGS = 16
local MAX_CARD_CHIPS = 4
local STATUS_LIFETIME = 4.5
local AUTO_REFRESH_INTERVAL = 600

local HOVER_INFO = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local FAST_INFO = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Small helpers ---------------------------------------------------------------

local function shallowCopy(source)
	return table.clone(source or {})
end

local function selectedTagKeys(tags)
	local keys = {}
	for key, enabled in pairs(tags or {}) do
		if enabled then
			local text = type(key) == "number" and tostring(enabled) or tostring(key)
			if text ~= "" then
				keys[#keys + 1] = string.lower(text)
			end
		end
	end
	table.sort(keys)
	return keys
end

local function limitedList(list, limit, required)
	local out = {}
	required = string.lower(tostring(required or ""))
	local requiredIndex = nil
	if required ~= "" then
		for index, item in ipairs(list or {}) do
			if string.lower(tostring(item)) == required then
				requiredIndex = index
				break
			end
		end
	end
	for index, item in ipairs(list or {}) do
		if #out < limit or index == requiredIndex then
			out[#out + 1] = item
		end
	end
	return out
end

local function destroyChildren(container)
	if not container then
		return
	end
	for _, child in ipairs(container:GetChildren()) do
		child:Destroy()
	end
end

-- Dynamic renders must keep the container's UIListLayout/UIGridLayout/UIPadding intact.
local function destroyItems(container)
	if not container then
		return
	end
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function create(className, parent, props)
	local instance = Instance.new(className)
	if props then
		for key, value in pairs(props) do
			instance[key] = value
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local function addCorner(instance, radius)
	local cornerRadius = if typeof(radius) == "UDim" then radius else UDim.new(0, radius)
	return create("UICorner", instance, { CornerRadius = cornerRadius })
end

local function addPadding(instance, top, right, bottom, left)
	return create("UIPadding", instance, {
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right),
		PaddingBottom = UDim.new(0, bottom),
		PaddingLeft = UDim.new(0, left),
	})
end

local function addList(container, props)
	local settings = props or {}
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	for key, value in pairs(settings) do
		layout[key] = value
	end
	layout.Parent = container
	return layout
end

local function addStroke(instance, theme, ramp)
	local stroke = create("UIStroke", instance, {
		Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Transparency = 0,
	})
	if ramp then
		create("UIGradient", stroke, {
			Rotation = 90,
			Transparency = NumberSequence.new(ramp),
		})
	else
		stroke.Transparency = theme.StrokeTransparency or 0.95
	end
	return stroke
end

local function addGradient(instance, topColor, bottomColor)
	return create("UIGradient", instance, {
		Rotation = 90,
		Color = ColorSequence.new(topColor, bottomColor),
	})
end

local function luminance(color)
	return color.R * 0.299 + color.G * 0.587 + color.B * 0.114
end

local function isDark(color)
	return luminance(color) < 0.5
end

local function accentInk(tint, base)
	local h, s, v = tint:ToHSV()
	if isDark(base) then
		return Color3.fromHSV(h, math.min(s, 0.72), math.max(v, 0.92))
	end
	return tint:Lerp(Color3.new(0, 0, 0), 0.4)
end

local function contrastText(color)
	if isDark(color) then
		return Color3.fromRGB(255, 255, 255)
	end
	return Color3.fromRGB(18, 18, 20)
end

local function tileFill(tint, base)
	if isDark(base) then
		return base:Lerp(tint, 0.42):Lerp(Color3.new(0, 0, 0), 0.32)
	end
	return base:Lerp(tint, 0.2)
end

local function addSheen(instance)
	return create("UIGradient", instance, {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.82, 0.82, 0.82)),
	})
end

local function popupTitleTransparency(theme)
	return math.clamp(((theme and theme.PopupTextTransparency) or 0.2) * 0.5, 0.02, 0.25)
end

local function formatRelativeTime(stamp, now)
	stamp = tonumber(stamp) or 0
	if stamp <= 0 then
		return nil
	end
	now = tonumber(now) or os.time()
	local diff = math.max(0, now - stamp)
	if diff < 60 then
		return "just now"
	end
	if diff < 3600 then
		return string.format("%dm ago", math.floor(diff / 60))
	end
	if diff < 86400 then
		return string.format("%dh ago", math.floor(diff / 3600))
	end
	if diff < 30 * 86400 then
		return string.format("%dd ago", math.floor(diff / 86400))
	end
	if diff < 365 * 86400 then
		return string.format("%dmo ago", math.max(1, math.floor(diff / (30 * 86400))))
	end
	return string.format("%dy ago", math.max(1, math.floor(diff / (365 * 86400))))
end

local function iconNameFor(def)
	local kind = "plugin"
	if def.Kind == HubSchema.KIND_SCRIPT then
		kind = "script"
	elseif def.Kind == HubSchema.KIND_UICONFIG then
		kind = "uiconfig"
	end
	if type(def.Icon) == "string" and def.Icon ~= "" then
		local icon = IconProvider.Resolve(def.Icon)
		if icon ~= nil then
			return icon.Url
		end
	end
	if kind == "script" then
		return IconProvider.Get("file-code", "code", "terminal")
	end
	if kind == "uiconfig" then
		return IconProvider.Get("file-sliders", "palette", "sliders-horizontal", "settings")
	end
	return IconProvider.Get("puzzle", "package", "blocks")
end

local function kindLabel(kind)
	if kind == HubSchema.KIND_SCRIPT then
		return "Scripts"
	end
	if kind == HubSchema.KIND_UICONFIG then
		return "UI Configs"
	end
	return "Plugins"
end

local function kindWord(def)
	if type(def) == "table" and def.Kind == HubSchema.KIND_UICONFIG then
		return "UI config"
	end
	if type(def) == "table" and def.Kind == HubSchema.KIND_SCRIPT then
		return "Script"
	end
	return "Plugin"
end

local function kindWordLower(def)
	return string.lower(kindWord(def))
end

local function trimTo(text, limit)
	text = tostring(text or "")
	if #text <= limit then
		return text
	end
	return string.sub(text, 1, math.max(1, limit - 1)) .. "..."
end

local function buildPalette(theme)
	local windowBase = theme.WindowColor or theme.ContentBackgroundColor or Color3.fromRGB(20, 20, 22)
	local dark = isDark(windowBase)
	local text = theme.TitleTextColor or theme.PrimaryTextColor or Color3.fromRGB(255, 255, 255)
	local muted = theme.SecondaryTextColor or Color3.fromRGB(170, 170, 176)
	local card = windowBase:Lerp(text, dark and 0.07 or 0.02)
	local accent = theme.AccentColor or theme.SecondaryColor or Color3.fromRGB(96, 150, 255)
	return {
		dark = dark,
		window = windowBase,
		card = card,
		text = text,
		muted = muted,
		accent = accent,
		stroke = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
		success = theme.NotificationVariableAccent or Color3.fromRGB(74, 200, 120),
		error = theme.NotificationErrorAccent or Color3.fromRGB(226, 66, 66),
		warning = theme.NotificationAlertAccent or Color3.fromRGB(245, 158, 11),
		field = card:Lerp(theme.InputBackgroundColor or windowBase, 0.5),
		shade = dark and 0.78 or 0.95,
		theme = theme,
	}
end

local function cardGradientColors(palette)
	local top = Color3.new(1, 1, 1)
	local bottom = Color3.new(palette.shade, palette.shade, palette.shade)
	return top, bottom
end

local function tintFor(palette, def)
	if def.Kind == HubSchema.KIND_SCRIPT then
		return Color3.fromRGB(56, 189, 248)
	end
	if def.Kind == HubSchema.KIND_UICONFIG then
		return Color3.fromRGB(168, 85, 247)
	end
	return palette.accent
end

-- One layout bucket per column/cell band; the grid re-renders when the key changes.
local function resolveCardLayout(gridWidth)
	local columns = math.floor((gridWidth + CARD_GAP) / (MIN_CARD_WIDTH + CARD_GAP))
	columns = math.clamp(columns, MIN_COLUMNS, MAX_COLUMNS)
	local available = gridWidth - (columns - 1) * CARD_GAP
	local cellWidth = math.max(144, math.floor(available / columns / 8) * 8)
	local innerWidth = math.max(0, cellWidth - CARD_PADDING * 2)
	local circleSize = 20
	if innerWidth >= 200 then
		circleSize = 24
	elseif innerWidth >= 180 then
		circleSize = 22
	end
	local cardHeight = math.max(cellWidth + CARD_EXTRA_HEIGHT, CARD_BODY_BLOCK + CARD_MIN_TITLE_TOP)
	local titleTop = cardHeight - CARD_BODY_BLOCK
	return {
		GridWidth = gridWidth,
		Columns = columns,
		CellWidth = cellWidth,
		CardHeight = cardHeight,
		TitleTop = titleTop,
		ImageHeight = math.min(cardHeight, titleTop + CARD_IMAGE_OVERHANG),
		InnerWidth = innerWidth,
		CircleSize = circleSize,
		CircleGap = 4,
		Key = string.format("%d|%d|%d|%d", columns, cellWidth, cardHeight, circleSize),
	}
end

function HubUI.new(window, tab, opts)
	opts = opts or {}
	if not window or not tab then
		return nil, "HubUI requires a window and tab"
	end
	local theme = ThemeManager.GetTheme(window._theme or nil)
	local appVersion = opts.AppVersion or UIChangelog.Version or "1.16.0"
	local gameId = opts.GameId
	if gameId == nil then
		local ok, current = pcall(function()
			return game.PlaceId
		end)
		gameId = ok and current or 0
	end
	gameId = tostring(gameId)

	local self = setmetatable({}, HubUI)
	self.Window = window
	self.Tab = tab
	self.Title = opts.Title or "Plugins & Scripts"
	self.Description = opts.Description
		or "Install game plugins, apply UI configs and run scripts with explicit consent."
	self.GameId = gameId
	self.AppVersion = appVersion
	self._theme = theme
	self._pal = buildPalette(theme)
	self._destroyed = false
	self._building = false
	local initialLayout = resolveCardLayout(720)
	self._layout = initialLayout
	self._layoutKey = initialLayout.Key
	self._layoutToken = 0
	self._measured = false
	self._cardWidth = 720
	self._filterPopup = nil
	self._filterShadow = nil
	self._filterScroll = nil
	self._filterOutsideConn = nil
	self._filterPopupOpen = false
	self._filterCloseToken = 0
	self._filterCloseTimer = nil
	self._filterPending = nil
	self._visible = math.clamp(tonumber(opts.PageSize) or 16, 1, 96)
	self._pageSize = self._visible
	self._filters = {
		Query = "",
		Kind = "all",
		Scope = "all",
		Category = "",
		Tags = {},
		Recent = nil,
		Saved = false,
		Favorites = false,
		Installed = false,
		UpdateAvailable = false,
		Verified = false,
		Sort = "recentAdded",
	}
	self._localDefs = {}
	self._defs = {}
	self._filtered = {}
	self._catalogDefs = {}
	self._catalogIssues = {}
	self._catalogResult = nil
	self._issues = {}
	self._plugins = {}
	self._scripts = {}
	self._uiconfigs = {}
	self._pluginById = {}
	self._scriptById = {}
	self._uiconfigById = {}
	self._pluginIssues = {}
	self._scriptIssues = {}
	self._uiconfigIssues = {}
	self._runnerStates = {}
	self._errors = {}
	self._cards = {}
	self._subscribers = {}
	self._applySubscribers = {}
	self._facetCategories = {}
	self._facetTags = {}
	self._tagDisplay = {}
	self._statusToken = 0
	self._refreshSerial = 0
	self._autoRefreshTimer = nil

	self.Store = opts.Store
		or HubStore.new({
			Root = opts.Root or "aetheris",
			GameId = gameId,
			AppVersion = appVersion,
		})
	self.Catalog = opts.Catalog
		or HubCatalog.new({
			Store = self.Store,
			GameId = gameId,
			AppVersion = appVersion,
			Timeout = opts.Timeout,
		})
	local previousCatalogOnChange = self.Catalog.OnChange
	self._previousCatalogOnChange = previousCatalogOnChange
	self.Catalog.OnChange = function(result)
		if type(previousCatalogOnChange) == "function" then
			local ok, err = pcall(previousCatalogOnChange, result)
			if not ok then
				warn("[HubUI] previous catalog callback errored: " .. tostring(err))
			end
		end
		if not self._destroyed then
			self:_onCatalogResult(result)
		end
	end
	self._catalogOnChange = self.Catalog.OnChange

	self._ownsRunner = opts.Runner == nil
	self.Runner = opts.Runner or HubRunner.new({
		GameId = gameId,
		AppVersion = appVersion,
	})
	local previousRunnerOnChange = self.Runner.OnChange
	self._previousRunnerOnChange = previousRunnerOnChange
	self.Runner.OnChange = function(state, def)
		if type(previousRunnerOnChange) == "function" then
			local ok, err = pcall(previousRunnerOnChange, state, def)
			if not ok then
				warn("[HubUI] previous runner callback errored: " .. tostring(err))
			end
		end
		if not self._destroyed then
			self:_onRunnerState(state, def)
		end
	end
	self._runnerOnChange = self.Runner.OnChange

	self._root = create("Frame", tab.ContentScroller, {
		Name = UUID.Generate("HubPage"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	-- Size signals can repeat while the page lays out; read the root width in the
	-- batch measure phase before applying the card layout.
	local function queueSyncLayout()
		if self._destroyed or self._building then
			return
		end
		LayoutBatch.Enqueue(self, function()
			return self:_measureLayout()
		end, function(width)
			self:_applyLayout(width)
		end)
	end
	self._sizeConn = self._root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if not self._destroyed and not self._building then
			queueSyncLayout()
		end
	end)
	self._themeDisconnect = ThemeManager.OnThemeApplied(function(newTheme)
		if self._destroyed or not self._root or not self._root.Parent then
			return
		end
		self._theme = ThemeManager.GetTheme(newTheme)
		self._pal = buildPalette(self._theme)
		self:_buildShell()
		self:_renderAll()
		self:_syncLayout()
	end, self._root)

	self:_buildShell()
	self:_loadData()
	self:_rebuildDefs()
	for _, source in ipairs(opts.Sources or {}) do
		self.Catalog:AddSource(source)
	end
	self:_renderAll()
	self:_renderSourceStrip()
	self.Catalog:HydrateFromCache()
	if opts.AutoRefresh ~= false then
		self:Refresh()
	end
	self:_startAutoRefresh()
	task.defer(function()
		if not self._destroyed then
			self:_syncLayout()
		end
	end)
	return self
end

-- Chrome builders -------------------------------------------------------------

function HubUI:_bindButtonMotion(button, disabled)
	if disabled or not button then
		return nil
	end
	local scale = create("UIScale", button, {
		Name = UUID.Static("ButtonScale"),
		Scale = 1,
	})
	local hovered = false
	local function alive()
		return not self._destroyed and button.Parent ~= nil and scale.Parent ~= nil
	end
	button.MouseEnter:Connect(function()
		hovered = true
		if not alive() then
			return
		end
		Tween.Play(scale, "HoverIn", { Scale = 1.03 })
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		if not alive() then
			return
		end
		Tween.Play(scale, "HoverOut", { Scale = 1 })
	end)
	button.MouseButton1Down:Connect(function()
		if not alive() then
			return
		end
		Tween.Play(scale, "PressIn", { Scale = 0.96 })
	end)
	button.MouseButton1Up:Connect(function()
		if not alive() then
			return
		end
		Tween.Play(scale, "PressOut", { Scale = hovered and 1.03 or 1 })
	end)
	return scale
end

function HubUI:_makeButton(parent, opts)
	opts = opts or {}
	local palette = self._pal
	local theme = self._theme
	local height = opts.Height or 28
	local width = opts.Width or 72
	local variant = opts.Variant or "neutral"
	local disabled = opts.Disabled == true
	local modern = opts.Modern == true
	local text = opts.Text or ""
	local background
	local transparency
	local textColor
	if variant == "primary" then
		background = palette.accent
		transparency = 0.02
		textColor = contrastText(palette.accent)
	elseif variant == "light" then
		background = palette.text
		transparency = 0.04
		textColor = contrastText(palette.text)
	elseif variant == "tinted" then
		background = opts.Tint or palette.accent
		transparency = 0.02
		textColor = contrastText(background)
	elseif variant == "danger" then
		background = palette.card
		transparency = 0.02
		textColor = accentInk(palette.error, palette.card)
	elseif variant == "icon" then
		background = palette.text
		transparency = 1
		textColor = palette.muted
	else
		background = palette.card
		transparency = 0.04
		textColor = palette.text
	end
	if disabled then
		background = palette.card
		transparency = 0.2
		textColor = palette.muted
	end
	local button = create("TextButton", parent, {
		Name = UUID.Generate("HubButton"),
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = background,
		BackgroundTransparency = transparency,
		Size = UDim2.fromOffset(width, height),
		Active = not disabled,
	})
	if opts.Corner then
		addCorner(button, opts.Corner)
	else
		addCorner(button, math.floor(height / 2))
	end
	if variant ~= "icon" and variant ~= "light" and variant ~= "tinted" and not opts.NoStroke and not modern then
		local stroke = addStroke(button, theme)
		stroke.Transparency = disabled and 0.95 or (theme.StrokeTransparency or 0.9)
	end
	local label
	if opts.Icon then
		local iconSize = opts.IconSize or 14
		local hasText = text ~= ""
		local iconTransparency = opts.IconTransparency or (hasText and 0.12 or 0.05)
		if hasText and opts.Center then
			local group = create("Frame", button, {
				Name = UUID.Static("ButtonGroup"),
				BorderSizePixel = 0,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
			})
			addList(group, {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, opts.IconGap or 5),
			})
			create("ImageLabel", group, {
				Name = UUID.Static("Icon"),
				BorderSizePixel = 0,
				BackgroundTransparency = 1,
				Image = opts.Icon,
				ImageColor3 = textColor,
				ImageTransparency = disabled and 0.5 or iconTransparency,
				Size = UDim2.fromOffset(iconSize, iconSize),
				LayoutOrder = 1,
			})
			label = create("TextLabel", group, {
				Name = UUID.Static("Label"),
				BorderSizePixel = 0,
				BackgroundTransparency = 1,
				Text = text,
				TextSize = opts.TextSize or 11,
				TextColor3 = textColor,
				TextTransparency = disabled and 0.45 or 0,
				FontFace = Constants.Font(Enum.FontWeight.SemiBold),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Center,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, iconSize + 2),
				LayoutOrder = 2,
			})
		else
			create("ImageLabel", button, {
				Name = UUID.Static("Icon"),
				BorderSizePixel = 0,
				BackgroundTransparency = 1,
				Image = opts.Icon,
				ImageColor3 = textColor,
				ImageTransparency = disabled and 0.5 or iconTransparency,
				AnchorPoint = hasText and Vector2.new(0, 0.5) or Vector2.new(0.5, 0.5),
				Position = hasText and UDim2.new(0, 9, 0.5, 0) or UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(iconSize, iconSize),
			})
			if hasText then
				label = create("TextLabel", button, {
					Name = UUID.Static("Label"),
					BorderSizePixel = 0,
					BackgroundTransparency = 1,
					Text = text,
					TextSize = opts.TextSize or 11,
					TextColor3 = textColor,
					TextTransparency = disabled and 0.45 or 0,
					FontFace = Constants.Font(Enum.FontWeight.SemiBold),
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Center,
					Position = UDim2.fromOffset(9 + iconSize + 5, 0),
					Size = UDim2.new(1, -(9 + iconSize + 5 + 7), 1, 0),
				})
			end
		end
	elseif text ~= "" then
		local left = opts.Align == "Left"
		label = create("TextLabel", button, {
			Name = UUID.Static("Label"),
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Text = text,
			TextSize = opts.TextSize or 11,
			TextColor3 = textColor,
			TextTransparency = disabled and 0.45 or 0,
			FontFace = Constants.Font(opts.Weight or Enum.FontWeight.SemiBold),
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = left and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			Position = left and UDim2.fromOffset(10, 0) or UDim2.new(0, 0, 0, 0),
			Size = left and UDim2.new(1, -20, 1, 0) or UDim2.fromScale(1, 1),
		})
	end
	if variant == "icon" and not opts.Icon and text == "" then
		label = create("TextLabel", button, {
			Name = UUID.Static("Label"),
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Text = "?",
			TextSize = 11,
			TextColor3 = textColor,
			Size = UDim2.fromScale(1, 1),
		})
	end
	if not disabled then
		local hoverTransparency = variant == "icon" and 0.9 or math.max(0, transparency - 0.04)
		if modern then
			local hoverBackground = background:Lerp(palette.text, palette.dark and 0.05 or 0.03)
			local pressBackground = background:Lerp(palette.text, palette.dark and 0.11 or 0.07)
			local pressTransparency = math.max(0, hoverTransparency - 0.1)
			local hovered = false
			local pressed = false
			local function play(nextColor, nextTransparency)
				if self._destroyed or not button.Parent then
					return
				end
				Tween.Play(button, HOVER_INFO, {
					BackgroundColor3 = nextColor,
					BackgroundTransparency = nextTransparency,
				})
			end
			button.MouseEnter:Connect(function()
				hovered = true
				if not pressed then
					play(hoverBackground, hoverTransparency)
				end
			end)
			button.MouseLeave:Connect(function()
				hovered = false
				pressed = false
				play(background, transparency)
			end)
			button.MouseButton1Down:Connect(function()
				pressed = true
				play(pressBackground, pressTransparency)
			end)
			button.MouseButton1Up:Connect(function()
				pressed = false
				if hovered then
					play(hoverBackground, hoverTransparency)
				else
					play(background, transparency)
				end
			end)
		else
			self:_bindButtonMotion(button, false)
			button.MouseEnter:Connect(function()
				if self._destroyed or not button.Parent then
					return
				end
				Tween.Play(button, HOVER_INFO, { BackgroundTransparency = hoverTransparency })
			end)
			button.MouseLeave:Connect(function()
				if self._destroyed or not button.Parent then
					return
				end
				Tween.Play(button, HOVER_INFO, { BackgroundTransparency = transparency })
			end)
		end
	end
	if type(opts.OnClick) == "function" and not disabled then
		button.MouseButton1Click:Connect(function()
			if self._destroyed then
				return
			end
			local ok, err = pcall(opts.OnClick, button)
			if not ok then
				warn("[HubUI] button callback errored: " .. tostring(err))
			end
		end)
	end
	return button, label
end

function HubUI:_makeCircleButton(parent, opts)
	opts = opts or {}
	local palette = self._pal
	local disabled = opts.Disabled == true
	local size = opts.Size or 28
	local base = opts.Background or palette.card:Lerp(palette.text, palette.dark and 0.09 or 0.05)
	local restTransparency = disabled and 0.35 or opts.Transparency or 0.02
	local button = create("TextButton", parent, {
		Name = UUID.Generate("HubCircleButton"),
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = base,
		BackgroundTransparency = restTransparency,
		Size = UDim2.fromOffset(size, size),
		Active = not disabled,
	})
	addCorner(button, math.floor(size / 2))
	local icon = create("ImageLabel", button, {
		Name = UUID.Static("Icon"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Image = opts.Icon,
		ImageColor3 = opts.Tint or palette.muted,
		ImageTransparency = disabled and 0.6 or opts.IconTransparency or 0.08,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(opts.IconSize or 14, opts.IconSize or 14),
	})
	if not disabled then
		self:_bindButtonMotion(button, false)
		local hoverBase = opts.HoverBackground or base:Lerp(palette.text, palette.dark and 0.14 or 0.08)
		button.MouseEnter:Connect(function()
			if self._destroyed or not button.Parent then
				return
			end
			Tween.Play(
				button,
				FAST_INFO,
				{ BackgroundColor3 = hoverBase, BackgroundTransparency = opts.HoverTransparency or 0 }
			)
		end)
		button.MouseLeave:Connect(function()
			if self._destroyed or not button.Parent then
				return
			end
			Tween.Play(button, FAST_INFO, { BackgroundColor3 = base, BackgroundTransparency = restTransparency })
		end)
		if type(opts.OnClick) == "function" then
			button.MouseButton1Click:Connect(function()
				if self._destroyed then
					return
				end
				local ok, err = pcall(opts.OnClick, button)
				if not ok then
					warn("[HubUI] circle button callback errored: " .. tostring(err))
				end
			end)
		end
	end
	return button, icon
end

function HubUI:_makePill(parent, text, color, opts)
	opts = opts or {}
	local palette = self._pal
	local height = opts.Height or 18
	local pill = create("Frame", parent, {
		Name = UUID.Generate("Pill"),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(20, height),
	})
	addCorner(pill, math.floor(height / 2))
	local label = create("TextLabel", pill, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		TextSize = opts.TextSize or 9,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local function apply(nextText, nextColor)
		nextText = tostring(nextText or "")
		local tint = nextColor or palette.accent
		label.Text = nextText
		label.TextColor3 = accentInk(tint, palette.card)
		pill.BackgroundColor3 = palette.card:Lerp(tint, palette.dark and 0.26 or 0.16)
		pill.BackgroundTransparency = 0.02
		pill.Size = UDim2.fromOffset(math.ceil(#nextText * 5.7 + (opts.PaddingX or 7) * 2), height)
	end
	apply(text, color)
	return pill, label, apply
end

function HubUI:_makeSegmented(parent, items, initial, onSelect)
	local palette = self._pal
	local frame = create("Frame", parent, {
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundColor3 = palette.field,
		BackgroundTransparency = 0.35,
	})
	addCorner(frame, 10)
	addList(frame, {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 2),
	})
	local count = math.max(1, #items)
	local offset = (2 * (count - 1)) / count
	local activeColor = palette.card:Lerp(palette.accent, palette.dark and 0.22 or 0.14)
	local current = initial
	local entries = {}
	for index, item in ipairs(items) do
		local button = create("TextButton", frame, {
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Size = UDim2.new(1 / count, -offset, 0, 24),
			LayoutOrder = index,
			BackgroundColor3 = palette.card,
			BackgroundTransparency = 1,
		})
		addCorner(button, 8)
		local label = create("TextLabel", button, {
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Text = item.label,
			TextSize = 11,
			TextColor3 = palette.muted,
			FontFace = Constants.Font(Enum.FontWeight.SemiBold),
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.fromScale(1, 1),
		})
		entries[item.value] = { Button = button, Label = label }
		button.MouseEnter:Connect(function()
			if self._destroyed or not button.Parent or current == item.value then
				return
			end
			Tween.Play(button, FAST_INFO, { BackgroundTransparency = 0.8 })
		end)
		button.MouseLeave:Connect(function()
			if self._destroyed or not button.Parent or current == item.value then
				return
			end
			Tween.Play(button, FAST_INFO, { BackgroundTransparency = 1 })
		end)
		button.MouseButton1Click:Connect(function()
			if self._destroyed then
				return
			end
			onSelect(item.value)
		end)
	end
	local function setSelected(value)
		current = value
		for key, entry in pairs(entries) do
			local selected = key == value
			Tween.CancelProperty(entry.Button, "BackgroundTransparency")
			entry.Button.BackgroundColor3 = selected and activeColor or palette.card
			entry.Button.BackgroundTransparency = selected and 0.02 or 1
			entry.Label.TextColor3 = selected and accentInk(palette.accent, palette.card) or palette.muted
		end
	end
	setSelected(initial)
	return frame, setSelected
end

function HubUI:_makeToggleButton(parent, text, onClick)
	local palette = self._pal
	local button = create("TextButton", parent, {
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = palette.card,
		BackgroundTransparency = 0.08,
	})
	addCorner(button, 9)
	local dot = create("Frame", button, {
		Name = UUID.Static("Dot"),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(8, 8),
		BackgroundColor3 = palette.muted,
		BackgroundTransparency = 0.4,
	})
	addCorner(dot, 4)
	local label = create("TextLabel", button, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = text,
		TextSize = 11,
		TextColor3 = palette.muted,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(22, 0),
		Size = UDim2.new(1, -28, 1, 0),
	})
	local active = false
	button.MouseEnter:Connect(function()
		if self._destroyed or not button.Parent then
			return
		end
		Tween.Play(button, FAST_INFO, { BackgroundTransparency = active and 0 or 0.16 })
	end)
	button.MouseLeave:Connect(function()
		if self._destroyed or not button.Parent then
			return
		end
		Tween.Play(button, FAST_INFO, { BackgroundTransparency = active and 0.02 or 0.08 })
	end)
	button.MouseButton1Click:Connect(function()
		if self._destroyed then
			return
		end
		onClick()
	end)
	local function setActive(nextActive)
		active = nextActive
		Tween.CancelProperty(button, "BackgroundTransparency")
		button.BackgroundColor3 = active and palette.card:Lerp(palette.accent, 0.24) or palette.card
		button.BackgroundTransparency = active and 0.02 or 0.08
		dot.BackgroundColor3 = active and palette.accent or palette.muted
		dot.BackgroundTransparency = active and 0 or 0.4
		label.TextColor3 = active and accentInk(palette.accent, palette.card) or palette.muted
	end
	return button, label, setActive
end

function HubUI:_railHeading(parent, text, tint)
	return create("TextLabel", parent, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = string.upper(text),
		TextSize = 10,
		TextColor3 = tint or self._pal.muted,
		TextTransparency = 0.25,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 14),
	})
end

function HubUI:_buildShell()
	local palette = self._pal
	local theme = self._theme
	local root = self._root
	self:_closeFilterPopup(true)
	self._building = true
	destroyChildren(root)
	self._cards = {}
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Size = UDim2.fromScale(1, 0)
	root.AutomaticSize = Enum.AutomaticSize.Y
	addPadding(root, 4, 10, 14, 2)
	addList(root, {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Padding = UDim.new(0, 10),
	})

	-- Header ------------------------------------------------------------------
	local header = create("Frame", root, {
		Name = UUID.Static("HubHeader"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = 1,
	})
	create("TextLabel", header, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = self.Title or "Plugins & Scripts",
		TextSize = 18,
		TextColor3 = palette.text,
		FontFace = Constants.Font(Enum.FontWeight.Bold),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.new(1, -4, 0, 24),
	})
	create("TextLabel", header, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = self.Description or "Install game plugins, apply UI configs and run scripts with explicit consent.",
		TextSize = 11,
		TextColor3 = palette.muted,
		TextTransparency = 0.2,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(2, 24),
		Size = UDim2.new(1, -4, 0, 18),
	})

	-- Toolbar -----------------------------------------------------------------
	local toolbar = create("Frame", root, {
		Name = UUID.Static("HubToolbar"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 34),
		LayoutOrder = 2,
	})
	local search = create("Frame", toolbar, {
		Name = UUID.Static("HubSearch"),
		BorderSizePixel = 0,
		Size = UDim2.new(1, -322, 0, 34),
		BackgroundColor3 = palette.field,
		BackgroundTransparency = 0.04,
	})
	addCorner(search, 10)
	local searchStroke = addStroke(search, theme)
	searchStroke.Transparency = theme.StrokeTransparency or 0.9
	local searchIcon = create("ImageLabel", search, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Image = IconProvider.Get("search"),
		ImageColor3 = palette.muted,
		ImageTransparency = 0.25,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 11, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
	})
	local box = create("TextBox", search, {
		Name = UUID.Static("HubSearchBox"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		MultiLine = false,
		Text = self._filters.Query or "",
		PlaceholderText = "Search name, description, author, tag, version...",
		PlaceholderColor3 = palette.muted,
		TextColor3 = palette.text,
		TextSize = 12,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -64, 1, 0),
	})
	box:SetAttribute(UUID.Static("HubSearchBox"), true)
	local clearButton = self:_makeButton(search, {
		Icon = IconProvider.Get("undo", "undo-2", "x"),
		Width = 26,
		Height = 26,
		Variant = "icon",
		Modern = true,
		IconSize = 11,
		OnClick = function()
			if box and box.Parent then
				box.Text = ""
			end
			self:_onQueryChanged("")
		end,
	})
	clearButton.AnchorPoint = Vector2.new(1, 0.5)
	clearButton.Position = UDim2.new(1, -4, 0.5, 0)
	clearButton.Visible = box.Text ~= ""
	box.Focused:Connect(function()
		if self._destroyed or not searchStroke.Parent then
			return
		end
		Tween.Play(search, FAST_INFO, { BackgroundTransparency = 0 })
		Tween.Play(searchStroke, FAST_INFO, { Transparency = 0.55 })
		Tween.Play(searchIcon, FAST_INFO, { ImageTransparency = 0.08 })
	end)
	box.FocusLost:Connect(function()
		if self._destroyed or not searchStroke.Parent then
			return
		end
		Tween.Play(search, FAST_INFO, { BackgroundTransparency = 0.04 })
		Tween.Play(searchStroke, FAST_INFO, { Transparency = theme.StrokeTransparency or 0.9 })
		Tween.Play(searchIcon, FAST_INFO, { ImageTransparency = 0.25 })
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if self._building or self._destroyed then
			return
		end
		clearButton.Visible = box.Text ~= ""
		self:_onQueryChanged(box.Text)
	end)
	self._searchBox = box

	local sortButton, sortLabel = self:_makeButton(toolbar, {
		Text = "Sort: Recently added",
		Width = 146,
		Height = 28,
		Modern = true,
		OnClick = function()
			self:_cycleSort()
		end,
	})
	sortButton.Position = UDim2.new(1, -312, 0, 3)
	self._sortButton = sortButton
	self._sortLabel = sortLabel

	local refreshButton = self:_makeButton(toolbar, {
		Text = "Refresh",
		Width = 70,
		Height = 28,
		Modern = true,
		OnClick = function()
			self:Refresh()
		end,
	})
	refreshButton.Position = UDim2.new(1, -160, 0, 3)
	self._refreshButton = refreshButton

	local filterButton, filterLabel = self:_makeButton(toolbar, {
		Icon = IconProvider.Get("list-filter", "sliders-horizontal", "search"),
		Text = "Filters",
		Width = 84,
		Height = 28,
		Modern = true,
		IconSize = 13,
		OnClick = function()
			self:_toggleFilterPopup()
		end,
	})
	filterButton.Position = UDim2.new(1, -84, 0, 3)
	self._filterButton = filterButton
	self._filterLabel = filterLabel

	-- Inline status toast -----------------------------------------------------
	local statusFrame = create("Frame", root, {
		Name = UUID.Static("HubStatus"),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = palette.card,
		BackgroundTransparency = 0.06,
		Visible = false,
		LayoutOrder = 3,
	})
	addCorner(statusFrame, 8)
	addStroke(statusFrame, theme)
	addPadding(statusFrame, 0, 10, 0, 10)
	local statusLabel = create("TextLabel", statusFrame, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = "",
		TextSize = 10,
		TextColor3 = palette.text,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 1),
	})
	self._statusFrame = statusFrame
	self._statusLabel = statusLabel

	local sourceLabel = create("TextLabel", root, {
		Name = UUID.Static("HubSources"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = "",
		TextSize = 10,
		TextColor3 = palette.muted,
		TextTransparency = 0.15,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, 0, 0, 16),
		LayoutOrder = 4,
	})
	self._sourceLabel = sourceLabel

	local chipsFrame = create("Frame", root, {
		Name = UUID.Static("HubActiveFilters"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 24),
		ClipsDescendants = true,
		Visible = false,
		LayoutOrder = 5,
	})
	addList(chipsFrame, {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 6),
	})
	self._chipsFrame = chipsFrame

	-- Content -----------------------------------------------------------------
	local content = create("Frame", root, {
		Name = UUID.Static("HubContent"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 6,
	})
	addList(content, {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Padding = UDim.new(0, 8),
	})
	self._content = content

	local resultHead = create("Frame", content, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 20),
		LayoutOrder = 1,
	})
	local resultsLabel = create("TextLabel", resultHead, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = "Loading...",
		TextSize = 11,
		TextColor3 = palette.text,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -110, 1, 0),
	})
	self._resultsLabel = resultsLabel
	local pageLabel = create("TextLabel", resultHead, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = "",
		TextSize = 10,
		TextColor3 = palette.muted,
		TextTransparency = 0.2,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromScale(0.5, 1),
	})
	self._pageLabel = pageLabel

	local banner = create("Frame", content, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		LayoutOrder = 2,
	})
	addCorner(banner, 8)
	local bannerPadding = addPadding(banner, 7, 10, 7, 10)
	local bannerLabel = create("TextLabel", banner, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = "",
		TextSize = 10,
		TextColor3 = palette.text,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	self._banner = banner
	self._bannerLabel = bannerLabel
	self._bannerPadding = bannerPadding

	local grid = create("Frame", content, {
		Name = UUID.Static("HubGrid"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		LayoutOrder = 3,
	})
	local gridLayout = create("UIGridLayout", grid, {
		CellSize = UDim2.fromOffset(
			self._layout.CellWidth or 232,
			self._layout.CardHeight or resolveCardLayout(720).CardHeight
		),
		CellPadding = UDim2.fromOffset(CARD_GAP, CARD_GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	})
	self._grid = grid
	self._gridLayout = gridLayout

	local empty = create("Frame", content, {
		Name = UUID.Static("HubEmpty"),
		BorderSizePixel = 0,
		BackgroundColor3 = palette.card,
		BackgroundTransparency = 0.1,
		Size = UDim2.new(1, 0, 0, 164),
		Visible = false,
		LayoutOrder = 4,
	})
	addCorner(empty, 10)
	local emptyIcon = create("ImageLabel", empty, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Image = IconProvider.Get("package-open", "package", "search"),
		ImageColor3 = palette.muted,
		ImageTransparency = 0.35,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24),
		Size = UDim2.fromOffset(30, 30),
	})
	local emptyTitle = create("TextLabel", empty, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = "Nothing here yet",
		TextSize = 13,
		TextColor3 = palette.text,
		FontFace = Constants.Font(Enum.FontWeight.Bold),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 62),
		Size = UDim2.new(1, -24, 0, 20),
	})
	local emptyDesc = create("TextLabel", empty, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = "No catalog items match the current filters.",
		TextSize = 11,
		TextColor3 = palette.muted,
		TextTransparency = 0.15,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 86),
		Size = UDim2.new(1, -36, 0, 32),
	})
	local emptyButton = self:_makeButton(empty, {
		Text = "Clear filters",
		Width = 112,
		Height = 28,
		Modern = true,
		OnClick = function()
			self:_clearFilters()
		end,
	})
	emptyButton.AnchorPoint = Vector2.new(0.5, 0)
	emptyButton.Position = UDim2.new(0.5, 0, 0, 122)
	self._empty = empty
	self._emptyIcon = emptyIcon
	self._emptyTitle = emptyTitle
	self._emptyDesc = emptyDesc
	self._emptyButton = emptyButton

	local loadMoreFrame = create("Frame", content, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 32),
		Visible = false,
		LayoutOrder = 5,
	})
	local loadMore = self:_makeButton(loadMoreFrame, {
		Text = "Load more",
		Width = 112,
		Height = 28,
		Modern = true,
		OnClick = function()
			self:_loadMore()
		end,
	})
	loadMore.AnchorPoint = Vector2.new(0.5, 0)
	loadMore.Position = UDim2.fromScale(0.5, 0)
	self._loadMoreFrame = loadMoreFrame
	self._loadMoreButton = loadMore

	self._building = false
	self:_syncFilterControls()
end

-- Filter popup -----------------------------------------------------------------

function HubUI:_buildFilterPopup()
	local theme = self._theme
	local palette = self._pal
	local window = self.Window
	local parent = window and (window.PopUpsFolder or window.Base)
	if not parent then
		return nil
	end
	self:_closeFilterPopup(true)

	local popupBg = (theme and theme.PopupBackgroundColor) or PopupSurface.FALLBACK_POPUP
	local popupText = (theme and (theme.PopupTextColor or theme.TitleTextColor)) or Color3.fromRGB(255, 255, 255)
	local popupNeutral = (theme and theme.PopupNeutralColor) or popupBg:Lerp(popupText, 0.12)
	local popupShadow = (theme and theme.PopupShadowColor) or Color3.fromRGB(0, 0, 0)
	local accent = (theme and (theme.AccentColor or theme.PrimaryColor)) or palette.accent
	local darkPopup = isDark(popupBg)
	local headerHeight = 58
	local footerHeight = 54

	local popup = create("CanvasGroup", parent, {
		Name = UUID.Static("HubFilterPopup"),
		BorderSizePixel = 0,
		BackgroundColor3 = popupBg,
		-- R29.5: the popup stays opaque at rest.
		BackgroundTransparency = 0,
		GroupTransparency = 1,
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.611, 0.8),
		ZIndex = 12,
	})
	create("UISizeConstraint", popup, {
		MinSize = Vector2.new(320, 0),
		MaxSize = Vector2.new(368, 480),
	})
	local sheen = create("UIGradient", popup)
	local sheenBottom = if darkPopup then 0.82 else 0.94
	sheen.Rotation = 90
	sheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(sheenBottom, sheenBottom, sheenBottom)),
	})
	local shadow = create("UIShadow", popup, {
		BlurRadius = UDim.new(0, POPUP_SHADOW_BLUR),
		Offset = UDim2.fromOffset(0, POPUP_SHADOW_OFFSET_Y),
		Transparency = 1,
		Color = popupShadow,
	})
	PopupSurface.Corner(popup, POPUP_CORNER)

	local aura = create("Frame", popup, {
		Name = UUID.Static("Aura"),
		BorderSizePixel = 0,
		BackgroundColor3 = accent,
		BackgroundTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 12,
	})
	addCorner(aura, POPUP_CORNER)
	create("UIGradient", aura, {
		Rotation = 35,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.78),
			NumberSequenceKeypoint.new(0.25, 0.94),
			NumberSequenceKeypoint.new(0.55, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})

	local content = create("Frame", popup, {
		Name = UUID.Static("Content"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 13,
	})

	local tile = create("Frame", content, {
		Name = UUID.Static("HeaderTile"),
		BorderSizePixel = 0,
		BackgroundColor3 = tileFill(accent, popupBg),
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.fromOffset(16, 10),
		ZIndex = 13,
	})
	addCorner(tile, UDim.new(1, 0))
	addSheen(tile)
	create("ImageLabel", tile, {
		Name = UUID.Static("HeaderGlyph"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Image = IconProvider.Get("list-filter", "sliders-horizontal", "search"),
		ImageColor3 = accentInk(accent, popupBg),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(14, 14),
		ZIndex = 14,
	})
	create("TextLabel", content, {
		Name = UUID.Static("Header"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = "Filters",
		TextSize = 14,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		TextColor3 = popupText,
		TextTransparency = popupTitleTransparency(theme),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(56, 8),
		Size = UDim2.new(1, -110, 0, 18),
		ZIndex = 13,
	})
	create("TextLabel", content, {
		Name = UUID.Static("Subtitle"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = "Narrow down the catalog.",
		TextSize = 11,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextColor3 = palette.muted,
		TextTransparency = (theme and theme.SecondaryTextTransparency) or 0.35,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(56, 26),
		Size = UDim2.new(1, -110, 0, 14),
		ZIndex = 13,
	})
	create("Frame", content, {
		Name = UUID.Static("HeaderDivider"),
		BorderSizePixel = 0,
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.86,
		Position = UDim2.fromOffset(16, 50),
		Size = UDim2.new(1, -32, 0, 1),
		ZIndex = 13,
	})

	local closeButton = create("ImageButton", content, {
		Name = UUID.Static("Close"),
		BorderSizePixel = 0,
		BackgroundColor3 = popupNeutral,
		BackgroundTransparency = 0.55,
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 10),
		Size = UDim2.fromOffset(30, 30),
		ZIndex = 14,
	})
	create("UICorner", closeButton, { CornerRadius = UDim.new(1, 0) })
	local closeIcon = create("ImageLabel", closeButton, {
		Name = UUID.Static("CloseIcon"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Image = IconProvider.Get("x", "circle-x"),
		ImageColor3 = popupText,
		ImageTransparency = 0.3,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(14, 14),
		ZIndex = 15,
	})
	closeButton.MouseEnter:Connect(function()
		if self._destroyed or not closeButton.Parent then
			return
		end
		Tween.Play(closeButton, FAST_INFO, { BackgroundTransparency = 0.4 })
		Tween.Play(closeIcon, FAST_INFO, { ImageTransparency = 0 })
	end)
	closeButton.MouseLeave:Connect(function()
		if self._destroyed or not closeButton.Parent then
			return
		end
		Tween.Play(closeButton, FAST_INFO, { BackgroundTransparency = 0.55 })
		Tween.Play(closeIcon, FAST_INFO, { ImageTransparency = 0.3 })
	end)
	closeButton.MouseButton1Click:Connect(function()
		if not self._destroyed then
			self:_closeFilterPopup()
		end
	end)

	local body = create("ScrollingFrame", content, {
		Name = UUID.Static("HubFilterBody"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, headerHeight),
		Size = UDim2.new(1, 0, 1, -(headerHeight + footerHeight)),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 0,
		ScrollBarImageTransparency = 1,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		ZIndex = 13,
	})
	local scrollHandle = ScrollBar.Attach(body, theme, { Side = "Right", Inset = 4 })
	local inner = create("Frame", body, {
		Name = UUID.Static("HubFilterContent"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, 4),
		Size = UDim2.new(1, -28, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 13,
	})
	addList(inner, {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Padding = UDim.new(0, 8),
	})
	local function measureCanvas()
		if not body.Parent then
			return nil
		end
		return inner.AbsoluteSize.Y + 14
	end
	local function applyCanvas(height)
		if not body.Parent then
			return
		end
		local canvasSize = UDim2.fromOffset(0, height)
		if body.CanvasSize ~= canvasSize then
			body.CanvasSize = canvasSize
		end
	end
	local function syncCanvas()
		LayoutBatch.Enqueue(inner, measureCanvas, applyCanvas)
	end
	inner:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncCanvas)
	local initialCanvas = measureCanvas()
	if initialCanvas then
		applyCanvas(initialCanvas)
	end

	self:_railHeading(inner, "Type")
	local _, setKind = self:_makeSegmented(
		inner,
		{
			{ value = "all", label = "All" },
			{ value = "plugin", label = "Plugins" },
			{ value = "script", label = "Scripts" },
			{ value = "uiconfig", label = "UI Configs" },
		},
		self._filters.Kind,
		function(value)
			self._filters.Kind = value
			self:_onFiltersChanged()
		end
	)

	self:_railHeading(inner, "Scope")
	local _, setScope = self:_makeSegmented(
		inner,
		{
			{ value = "all", label = "All" },
			{ value = "current", label = "This game" },
			{ value = "universal", label = "Universal" },
		},
		self._filters.Scope,
		function(value)
			self._filters.Scope = value
			self:_onFiltersChanged()
		end
	)

	self:_railHeading(inner, "Quick filters")
	local quickItems = {
		{
			key = "Saved",
			label = "Bookmarked",
			toggle = function()
				self._filters.Saved = not self._filters.Saved
			end,
		},
		{
			key = "Favorites",
			label = "Favorites",
			toggle = function()
				self._filters.Favorites = not self._filters.Favorites
			end,
		},
		{
			key = "Installed",
			label = "Installed",
			toggle = function()
				self._filters.Installed = not self._filters.Installed
			end,
		},
		{
			key = "UpdateAvailable",
			label = "Update available",
			toggle = function()
				self._filters.UpdateAvailable = not self._filters.UpdateAvailable
			end,
		},
		{
			key = "Verified",
			label = "Verified",
			toggle = function()
				self._filters.Verified = not self._filters.Verified
			end,
		},
		{
			key = "RecentAdded",
			label = "Recently added",
			toggle = function()
				self._filters.Recent = if self._filters.Recent == "added" then nil else "added"
			end,
		},
		{
			key = "RecentUpdated",
			label = "Recently updated",
			toggle = function()
				self._filters.Recent = if self._filters.Recent == "updated" then nil else "updated"
			end,
		},
	}
	local quickColumns = 2
	local quickCellHeight = 26
	local quickCellGap = 6
	local quickRows = math.ceil(#quickItems / quickColumns)
	local quickHeight = quickRows * quickCellHeight + math.max(0, quickRows - 1) * quickCellGap
	local quickFrame = create("Frame", inner, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, quickHeight),
		ZIndex = 13,
	})
	create("UIGridLayout", quickFrame, {
		CellSize = UDim2.new(0.5, -3, 0, quickCellHeight),
		CellPadding = UDim2.fromOffset(quickCellGap, quickCellGap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	})
	local quickButtons = {}
	for index, item in ipairs(quickItems) do
		local button, label, setActive = self:_makeToggleButton(quickFrame, item.label, function()
			item.toggle()
			self:_onFiltersChanged()
		end)
		button.LayoutOrder = index
		quickButtons[item.key] = { Button = button, Label = label, SetActive = setActive }
	end

	self:_railHeading(inner, "Categories")
	local categoriesFrame = create("Frame", inner, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		ZIndex = 13,
	})
	create("UIGridLayout", categoriesFrame, {
		CellSize = UDim2.new(0.5, -3, 0, 24),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	})

	self:_railHeading(inner, "Tags")
	local tagsFrame = create("Frame", inner, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		ZIndex = 13,
	})
	create("UIGridLayout", tagsFrame, {
		CellSize = UDim2.new(0.5, -3, 0, 24),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	})

	local footer = create("Frame", content, {
		Name = UUID.Static("HubFilterFooter"),
		BorderSizePixel = 0,
		BackgroundColor3 = popupNeutral,
		BackgroundTransparency = 0.82,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 0, 0, footerHeight),
		ZIndex = 13,
	})
	local footerCorner = create("UICorner", footer)
	footerCorner.BottomLeftRadius = UDim.new(0, POPUP_CORNER)
	footerCorner.BottomRightRadius = UDim.new(0, POPUP_CORNER)
	footerCorner.TopLeftRadius = UDim.new(0, 0)
	footerCorner.TopRightRadius = UDim.new(0, 0)
	create("Frame", footer, {
		Name = UUID.Static("FooterDivider"),
		BorderSizePixel = 0,
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.86,
		Size = UDim2.new(1, 0, 0, 1),
		ZIndex = 13,
	})
	local footerButtons = create("Frame", footer, {
		Name = UUID.Static("HubFilterFooterButtons"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, (footerHeight - 30) / 2),
		Size = UDim2.new(1, -32, 0, 30),
		ZIndex = 13,
	})
	create("UIListLayout", footerButtons, {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 7),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	local primaryFill = (theme and theme.PrimaryColor) or accent
	local function makeFooterButton(text, isPrimary, layoutOrder, onClick)
		local button = create("TextButton", footerButtons, {
			Name = UUID.Generate("HubFilterButton"),
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = text,
			TextSize = 13,
			FontFace = Constants.Font(Enum.FontWeight.SemiBold),
			TextColor3 = if isPrimary then contrastText(primaryFill) else popupText,
			TextTransparency = if isPrimary then 0 else math.clamp(popupTitleTransparency(theme) + 0.1, 0.15, 0.4),
			BackgroundColor3 = if isPrimary then primaryFill else popupNeutral,
			BackgroundTransparency = if isPrimary then 0 else 0.25,
			Size = UDim2.fromOffset(92, 30),
			LayoutOrder = layoutOrder,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 13,
		})
		addCorner(button, 15)
		if isPrimary then
			create("UIGradient", button, {
				Rotation = 90,
				Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.86, 0.86, 0.86)),
			})
		end
		local buttonShadow = create("UIShadow", button, {
			BlurRadius = UDim.new(0, isPrimary and 22 or 14),
			Offset = if isPrimary then UDim2.fromOffset(0, 3) else UDim2.fromOffset(0, 0),
			Color = if isPrimary then primaryFill else popupNeutral,
			Transparency = if isPrimary then 0.84 else 1,
		})
		button.MouseEnter:Connect(function()
			if self._destroyed or not button.Parent then
				return
			end
			if isPrimary then
				Tween.Play(buttonShadow, FAST_INFO, {
					BlurRadius = UDim.new(0, 32),
					Transparency = 0.32,
				})
			else
				local liveTheme = ThemeManager.GetTheme(self._theme)
				Tween.Play(button, FAST_INFO, {
					BackgroundTransparency = 0.10,
					TextTransparency = popupTitleTransparency(liveTheme),
				})
			end
		end)
		button.MouseLeave:Connect(function()
			if self._destroyed or not button.Parent then
				return
			end
			if isPrimary then
				Tween.Play(buttonShadow, FAST_INFO, {
					BlurRadius = UDim.new(0, 22),
					Transparency = 0.84,
				})
			else
				local liveTheme = ThemeManager.GetTheme(self._theme)
				Tween.Play(button, FAST_INFO, {
					BackgroundTransparency = 0.25,
					TextTransparency = math.clamp(popupTitleTransparency(liveTheme) + 0.1, 0.15, 0.4),
				})
			end
		end)
		button.MouseButton1Click:Connect(function()
			if self._destroyed then
				return
			end
			onClick()
		end)
		return button
	end
	makeFooterButton("Reset", false, 1, function()
		self:_clearFilters()
	end)
	makeFooterButton("Done", true, 2, function()
		self:_closeFilterPopup()
	end)

	self._filterPopup = popup
	self._filterShadow = shadow
	self._filterScroll = scrollHandle
	self._filterPopupOpen = true
	self:_connectFilterOutsideClick(popup)
	self._filterCloseToken += 1
	self._categoryList = categoriesFrame
	self._tagList = tagsFrame
	self._setKindSegment = setKind
	self._setScopeSegment = setScope
	self._quickKeys = quickItems
	self._quickButtons = quickButtons
	self:_syncFilterControls()
	self:_renderFacets()
	Sound.Play("Notification")
	PopupSurface.ChromeIn(popup)
	Tween.Play(popup, "Fast", { GroupTransparency = 0 })
	Tween.Play(shadow, "Fast", { Transparency = POPUP_SHADOW_OPEN })
	return popup
end

function HubUI:_disconnectFilterOutsideClick()
	if self._filterOutsideConn then
		pcall(function()
			self._filterOutsideConn:Disconnect()
		end)
		self._filterOutsideConn = nil
	end
end

function HubUI:_connectFilterOutsideClick(popup)
	self:_disconnectFilterOutsideClick()
	if not popup or self._destroyed then
		return
	end
	self._filterOutsideConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or self._destroyed then
			return
		end
		local inputType = input.UserInputType
		if inputType ~= Enum.UserInputType.MouseButton1 and inputType ~= Enum.UserInputType.Touch then
			return
		end
		local current = self._filterPopup
		if not current or current ~= popup or not current.Visible then
			return
		end
		local p = input.Position
		local pos = current.AbsolutePosition
		local size = current.AbsoluteSize
		local inside = p.X >= pos.X and p.X <= pos.X + size.X and p.Y >= pos.Y and p.Y <= pos.Y + size.Y
		if inside then
			return
		end
		local button = self._filterButton
		if button and button.Parent then
			local buttonPos = button.AbsolutePosition
			local buttonSize = button.AbsoluteSize
			if
				p.X >= buttonPos.X
				and p.X <= buttonPos.X + buttonSize.X
				and p.Y >= buttonPos.Y
				and p.Y <= buttonPos.Y + buttonSize.Y
			then
				return
			end
		end
		local playerGui = current:FindFirstAncestorOfClass("PlayerGui")
		if playerGui then
			for _, obj in ipairs(playerGui:GetGuiObjectsAtPosition(p.X, p.Y)) do
				if obj == current or obj:IsDescendantOf(current) then
					return
				end
			end
		end
		self:_closeFilterPopup()
	end)
end

function HubUI:_disposeFilterParts(popup, scrollHandle)
	if scrollHandle then
		ScrollBar.Destroy(scrollHandle)
	end
	if popup and popup.Parent then
		popup:Destroy()
	end
end

function HubUI:_cancelPendingFilterClose()
	if self._filterCloseTimer then
		pcall(task.cancel, self._filterCloseTimer)
		self._filterCloseTimer = nil
	end
	local pending = self._filterPending
	self._filterPending = nil
	if pending then
		self:_disposeFilterParts(pending.Popup, pending.Scroll)
	end
end

function HubUI:_openFilterPopup()
	if self._destroyed or self._filterPopup then
		return
	end
	self:_buildFilterPopup()
end

function HubUI:_closeFilterPopup(immediate)
	if immediate then
		self:_cancelPendingFilterClose()
	end
	self:_disconnectFilterOutsideClick()
	local popup = self._filterPopup
	local shadow = self._filterShadow
	local scrollHandle = self._filterScroll
	self._filterPopup = nil
	self._filterShadow = nil
	self._filterScroll = nil
	self._filterPopupOpen = false
	self._categoryList = nil
	self._tagList = nil
	self._setKindSegment = nil
	self._setScopeSegment = nil
	self._quickButtons = nil
	if not popup then
		if immediate then
			self._filterCloseToken += 1
		end
		return
	end
	self._filterCloseToken += 1
	local token = self._filterCloseToken
	if immediate or self._destroyed or not popup.Parent then
		self:_disposeFilterParts(popup, scrollHandle)
		return
	end
	PopupSurface.ChromeOut(popup)
	Tween.Play(popup, "Fast", { GroupTransparency = 1 })
	if shadow and shadow.Parent then
		Tween.Play(shadow, "Fast", { Transparency = 1 })
	end
	self._filterPending = {
		Popup = popup,
		Scroll = scrollHandle,
		Token = token,
	}
	self._filterCloseTimer = task.delay(POPUP_CLOSE_DELAY, function()
		if self._filterCloseToken ~= token then
			return
		end
		self._filterCloseTimer = nil
		if self._filterPending and self._filterPending.Token == token then
			self._filterPending = nil
		end
		self:_disposeFilterParts(popup, scrollHandle)
	end)
end

function HubUI:_toggleFilterPopup()
	if self._destroyed then
		return
	end
	if self._filterPopup then
		self:_closeFilterPopup()
	else
		self:_openFilterPopup()
	end
end

function HubUI:_measureLayout()
	if self._destroyed or not self._root or not self._content then
		return nil
	end
	local width = self._root.AbsoluteSize.X
	if width <= 1 then
		return nil
	end
	return width
end

function HubUI:_applyLayout(width)
	if self._destroyed or not self._root or not self._content then
		return
	end
	local gridWidth = math.max(120, width - 12)
	local layout = resolveCardLayout(gridWidth)
	local firstMeasure = not self._measured
	local keyChanged = layout.Key ~= self._layoutKey
	self._layout = layout
	self._layoutKey = layout.Key
	self._cardWidth = gridWidth
	self._measured = true
	if firstMeasure then
		self:_renderGrid()
	elseif keyChanged then
		self._layoutToken += 1
		local token = self._layoutToken
		task.delay(LAYOUT_SETTLE_SECONDS, function()
			if self._destroyed or token ~= self._layoutToken then
				return
			end
			self:_renderGrid()
		end)
	end
end

function HubUI:_syncLayout()
	local width = self:_measureLayout()
	if width then
		self:_applyLayout(width)
	end
end

function HubUI:_setStatus(message, tone)
	if not self._statusFrame or not self._statusLabel then
		return
	end
	self._statusToken += 1
	local token = self._statusToken
	if not message or message == "" then
		self._statusFrame.Visible = false
		return
	end
	local palette = self._pal
	local color = palette.accent
	if tone == "success" then
		color = palette.success
	elseif tone == "error" then
		color = palette.error
	elseif tone == "warning" then
		color = palette.warning
	end
	self._statusFrame.BackgroundColor3 = palette.card:Lerp(color, palette.dark and 0.2 or 0.12)
	self._statusFrame.Visible = true
	self._statusLabel.Text = tostring(message)
	self._statusLabel.TextColor3 = accentInk(color, palette.card)
	task.delay(STATUS_LIFETIME, function()
		if self._destroyed or token ~= self._statusToken or not self._statusFrame then
			return
		end
		self._statusFrame.Visible = false
	end)
end

function HubUI:_notifyError(id, message)
	message = tostring(message or "Unknown error")
	if type(id) == "string" and id ~= "" then
		self._errors[string.lower(id)] = message
		local entry = self._cards[string.lower(id)]
		if entry and entry.SetError then
			entry.SetError(message)
		end
	end
	self:_setStatus(message, "error")
end

function HubUI:_showBanner(text, tone)
	if not self._banner then
		return
	end
	if not text or text == "" then
		self._banner.Visible = false
		return
	end
	local palette = self._pal
	local color = tone == "error" and palette.error
		or tone == "warning" and palette.warning
		or tone == "success" and palette.success
		or palette.accent
	self._banner.Visible = true
	self._banner.BackgroundColor3 = palette.card:Lerp(color, palette.dark and 0.14 or 0.08)
	self._bannerLabel.Text = text
	self._bannerLabel.TextColor3 = accentInk(color, palette.card)
end

function HubUI:_onQueryChanged(text)
	text = tostring(text or "")
	if self._filters.Query == text then
		return
	end
	self._filters.Query = text
	self._visible = self._pageSize
	self:_renderChips()
	self:_renderGrid()
	self:_notifyChange()
end

function HubUI:_onFiltersChanged()
	if self._destroyed then
		return
	end
	self._visible = self._pageSize
	self:_syncFilterControls()
	self:_renderFacets()
	self:_renderChips()
	self:_renderGrid()
	self:_notifyChange()
end

function HubUI:_syncFilterControls()
	local active = self:_hasActiveFilters()
	if self._sortLabel then
		local index = 1
		for i, sorter in ipairs(HubSchema.Sorters) do
			if sorter.value == self._filters.Sort then
				index = i
				break
			end
		end
		local sorter = HubSchema.Sorters[index] or HubSchema.Sorters[1]
		self._sortLabel.Text = "Sort: " .. sorter.label
	end
	if self._filterLabel then
		self._filterLabel.Text = active and "Filters (on)" or "Filters"
		self._filterLabel.TextColor3 = active and accentInk(self._pal.accent, self._pal.card) or self._pal.text
	end
	if not self._setKindSegment then
		return
	end
	self._setKindSegment(self._filters.Kind)
	if self._setScopeSegment then
		self._setScopeSegment(self._filters.Scope)
	end
	if self._quickButtons then
		for _, item in ipairs(self._quickKeys or {}) do
			local entry = self._quickButtons[item.key]
			if entry then
				local quickActive = false
				if item.key == "Saved" then
					quickActive = self._filters.Saved == true
				elseif item.key == "Favorites" then
					quickActive = self._filters.Favorites == true
				elseif item.key == "Installed" then
					quickActive = self._filters.Installed == true
				elseif item.key == "UpdateAvailable" then
					quickActive = self._filters.UpdateAvailable == true
				elseif item.key == "Verified" then
					quickActive = self._filters.Verified == true
				elseif item.key == "RecentAdded" then
					quickActive = self._filters.Recent == "added"
				elseif item.key == "RecentUpdated" then
					quickActive = self._filters.Recent == "updated"
				end
				entry.SetActive(quickActive)
			end
		end
	end
end

function HubUI:_onCatalogResult(result)
	if self._destroyed or type(result) ~= "table" then
		return
	end
	self._catalogResult = result
	self._catalogDefs = result.defs or {}
	self._catalogIssues = result.issues or {}
	self:_rebuildDefs()
	self:_renderAll()
	local status = result.status
	if status == "error" then
		self:_setStatus("Catalog refresh failed - see source details", "error")
	elseif status == "partial" then
		self:_setStatus("Catalog updated with some source errors", "warning")
	elseif status == "cancelled" then
		self:_setStatus("Catalog refresh cancelled", "warning")
	elseif status == "empty" then
		self._statusFrame.Visible = false
	else
		self:_setStatus(string.format("Catalog refreshed - %d items", #self._defs), "success")
	end
	self:_notifyChange()
end

function HubUI:_sendChange()
	local snapshot = self:GetState()
	local subscribers = table.clone(self._subscribers)
	for _, callback in ipairs(subscribers) do
		local ok, err = pcall(callback, self, snapshot)
		if not ok then
			warn("[HubUI] OnChange callback errored: " .. tostring(err))
		end
	end
end

function HubUI:_notifyChange()
	self:_sendChange()
end

function HubUI:GetState()
	local library = self.Store:GetLibrary()
	local installed = table.clone(self._pluginById or {})
	local installedUI = table.clone(self._uiconfigById or {})
	local filters = shallowCopy(self._filters)
	filters.Tags = shallowCopy(self._filters.Tags or {})
	return {
		Defs = self._defs,
		Filtered = self._filtered or self._defs,
		Issues = self._issues,
		Filters = filters,
		Library = library,
		InstalledPlugins = self._plugins or {},
		InstalledPluginsById = installed,
		InstalledUIConfigs = self._uiconfigs or {},
		InstalledUIConfigsById = installedUI,
		Scripts = self._scripts or {},
		CatalogStatus = self._catalogResult and self._catalogResult.status or self.Catalog:GetStatus(),
		CatalogResult = self._catalogResult,
		Sources = self.Catalog:GetSourceStates(),
		GameId = self.GameId,
		AppVersion = self.AppVersion,
		Visible = self._visible,
	}
end

function HubUI:_loadData()
	local pluginOk, plugins, pluginIssues = pcall(self.Store.ListPlugins, self.Store, self.GameId)
	if pluginOk then
		self._plugins = type(plugins) == "table" and plugins or {}
		self._pluginIssues = type(pluginIssues) == "table" and pluginIssues or {}
	else
		self._plugins = {}
		self._pluginIssues = {
			{ code = "load-plugins", message = tostring(plugins or "Could not load plugins") },
		}
	end
	local scriptOk, scripts, scriptIssues = pcall(self.Store.ListScripts, self.Store)
	if scriptOk then
		self._scripts = type(scripts) == "table" and scripts or {}
		self._scriptIssues = type(scriptIssues) == "table" and scriptIssues or {}
	else
		self._scripts = {}
		self._scriptIssues = {
			{ code = "load-scripts", message = tostring(scripts or "Could not load scripts") },
		}
	end
	local uiOk, uiconfigs, uiIssues = pcall(self.Store.ListUIConfigs, self.Store, self.GameId)
	if uiOk then
		self._uiconfigs = type(uiconfigs) == "table" and uiconfigs or {}
		self._uiconfigIssues = type(uiIssues) == "table" and uiIssues or {}
	else
		self._uiconfigs = {}
		self._uiconfigIssues = {
			{ code = "load-uiconfigs", message = tostring(uiconfigs or "Could not load UI configs") },
		}
	end
	self._pluginById = {}
	for _, record in ipairs(self._plugins) do
		if type(record) == "table" and type(record.Id) == "string" then
			self._pluginById[string.lower(record.Id)] = record
		end
	end
	self._scriptById = {}
	for _, record in ipairs(self._scripts) do
		if type(record) == "table" and type(record.Id) == "string" then
			self._scriptById[string.lower(record.Id)] = record
		end
	end
	self._uiconfigById = {}
	for _, record in ipairs(self._uiconfigs) do
		if type(record) == "table" and type(record.Id) == "string" then
			self._uiconfigById[string.lower(record.Id)] = record
		end
	end
end

function HubUI:_rebuildDefs()
	local defs = {}
	local positions = {}
	for _, def in ipairs(self._catalogDefs or {}) do
		if type(def) == "table" and type(def.Id) == "string" then
			local key = string.lower(def.Id)
			if positions[key] == nil then
				positions[key] = #defs + 1
				defs[#defs + 1] = def
			end
		end
	end
	for _, def in ipairs(self._localDefs or {}) do
		if type(def) == "table" and type(def.Id) == "string" then
			local key = string.lower(def.Id)
			local position = positions[key]
			if position then
				defs[position] = def
			else
				positions[key] = #defs + 1
				defs[#defs + 1] = def
			end
		end
	end
	self._defs = defs

	local issues = {}
	for _, issue in ipairs(self._catalogIssues or {}) do
		if type(issue) == "table" then
			issues[#issues + 1] = issue
		end
	end
	local seenStoreIssues = {}
	local function appendStoreIssues(list, sourceName)
		for _, issue in ipairs(list or {}) do
			if type(issue) == "table" then
				local key = tostring(issue.code or "")
					.. "|"
					.. tostring(issue.file or "")
					.. "|"
					.. tostring(issue.message or "")
				if not seenStoreIssues[key] then
					seenStoreIssues[key] = true
					local copy = table.clone(issue)
					copy.Source = copy.Source or copy.source or sourceName
					issues[#issues + 1] = copy
				end
			end
		end
	end
	appendStoreIssues(self._pluginIssues, "plugins")
	appendStoreIssues(self._scriptIssues, "scripts")
	appendStoreIssues(self._uiconfigIssues, "uiconfigs")
	self._issues = issues
end

-- Chrome renders -------------------------------------------------------------

function HubUI:_renderSourceStrip()
	if not self._sourceLabel then
		return
	end
	local states = self.Catalog:GetSourceStates() or {}
	local total = #states
	if total == 0 then
		self._sourceLabel.Text = "No catalog sources. Add one with page:AddSource({...}) then press Refresh."
		self._sourceLabel.TextColor3 = self._pal.muted
		return
	end
	local readyCount, loadingCount, errorCount, cachedCount = 0, 0, 0, 0
	for _, info in ipairs(states) do
		if info.Loading or info.Status == "loading" then
			loadingCount += 1
		end
		if info.Error ~= nil or info.Status == "error" or info.Status == "timeout" then
			errorCount += 1
		end
		if info.FromCache then
			cachedCount += 1
		end
		if info.Status == "ready" then
			readyCount += 1
		end
	end
	local parts = {
		string.format("%d source%s", total, total == 1 and "" or "s"),
		string.format("%d available", #(self._defs or {})),
	}
	if loadingCount > 0 then
		parts[#parts + 1] = "refreshing " .. tostring(loadingCount)
	else
		parts[#parts + 1] = tostring(readyCount) .. " ready"
	end
	if cachedCount > 0 then
		parts[#parts + 1] = tostring(cachedCount) .. " cached"
	end
	if errorCount > 0 then
		parts[#parts + 1] = tostring(errorCount) .. " issue" .. (errorCount == 1 and "" or "s")
	end
	self._sourceLabel.Text = table.concat(parts, " | ")
	self._sourceLabel.TextColor3 = errorCount > 0 and self._pal.error or self._pal.muted
end

function HubUI:_renderBanner()
	local sources = self.Catalog:GetSources() or {}
	local states = self.Catalog:GetSourceStates() or {}
	local result = self._catalogResult or self.Catalog:GetLastResult()
	local loading = self.Catalog:IsLoading()
	if #sources == 0 then
		if #(self._defs or {}) == 0 then
			self:_showBanner(
				"No catalog sources yet. Register items with page:Plugin() / page:Script() / page:UIConfig(), or add a JSON, manifest, GitHub, inline or custom source with page:AddSource(), then press Refresh.",
				"info"
			)
		else
			self:_showBanner(nil)
		end
		return
	end
	if loading then
		self:_showBanner("Refreshing catalog sources...", "info")
		return
	end
	local firstError = nil
	for _, info in ipairs(states) do
		if info.Error ~= nil then
			firstError = tostring(info.Error)
			break
		end
	end
	if firstError then
		local tone = result and result.usedCache and "warning" or "error"
		self:_showBanner("Some catalog sources failed: " .. firstError, tone)
		return
	end
	if result and result.usedCache then
		self:_showBanner("Showing cached catalog data. Press Refresh to fetch fresh sources.", "warning")
		return
	end
	if result and result.hasErrors then
		self:_showBanner("Catalog finished with source errors.", "warning")
		return
	end
	if #(self._issues or {}) > 0 then
		local first = self._issues[1]
		local message = type(first) == "table" and (first.message or first.code) or tostring(first)
		self:_showBanner(
			string.format(
				"%d catalog issue%s: %s",
				#self._issues,
				#self._issues == 1 and "" or "s",
				trimTo(tostring(message), 140)
			),
			"warning"
		)
		return
	end
	self:_showBanner(nil)
end

function HubUI:_makeFacetButton(parent, text, count, active, onClick)
	local palette = self._pal
	local isActive = active == true
	local activeColor = palette.card:Lerp(palette.accent, palette.dark and 0.24 or 0.14)
	local restTransparency = isActive and 0.02 or 0.35
	local button = create("TextButton", parent, {
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundColor3 = isActive and activeColor or palette.card,
		BackgroundTransparency = restTransparency,
	})
	addCorner(button, 9)
	local hasCount = type(count) == "number" and count > 0
	create("TextLabel", button, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = tostring(text),
		TextSize = 10,
		TextColor3 = isActive and accentInk(palette.accent, palette.card) or palette.muted,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, hasCount and -36 or -16, 1, 0),
	})
	if hasCount then
		create("TextLabel", button, {
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Text = tostring(count),
			TextSize = 9,
			TextColor3 = isActive and accentInk(palette.accent, palette.card) or palette.muted,
			TextTransparency = 0.25,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(26, 16),
		})
	end
	button.MouseEnter:Connect(function()
		if self._destroyed or not button.Parent then
			return
		end
		Tween.Play(button, FAST_INFO, { BackgroundTransparency = isActive and 0 or 0.12 })
	end)
	button.MouseLeave:Connect(function()
		if self._destroyed or not button.Parent then
			return
		end
		Tween.Play(button, FAST_INFO, { BackgroundTransparency = restTransparency })
	end)
	button.MouseButton1Click:Connect(function()
		if self._destroyed or not button.Parent then
			return
		end
		local ok, err = pcall(onClick)
		if not ok then
			warn("[HubUI] facet callback errored: " .. tostring(err))
		end
	end)
	return button
end

function HubUI:_renderFacets()
	if self._destroyed then
		return
	end
	local categories, tags = HubSchema.CollectFacets(self._defs or {})
	local categoryCounts, tagCounts = {}, {}
	self._tagDisplay = {}
	for _, def in ipairs(self._defs or {}) do
		local category = string.lower(def.Category or "")
		if category ~= "" then
			categoryCounts[category] = (categoryCounts[category] or 0) + 1
		end
		for _, tag in ipairs(def.Tags or {}) do
			local lower = string.lower(tag)
			self._tagDisplay[lower] = self._tagDisplay[lower] or tag
			tagCounts[lower] = (tagCounts[lower] or 0) + 1
		end
	end
	local selectedCategory = self._filters.Category or ""
	if selectedCategory ~= "" then
		local exists = false
		for _, category in ipairs(categories) do
			if string.lower(category) == string.lower(selectedCategory) then
				exists = true
				break
			end
		end
		if not exists then
			categories[#categories + 1] = selectedCategory
		end
	end
	local selectedTagList = selectedTagKeys(self._filters.Tags)
	for _, lower in ipairs(selectedTagList) do
		if not self._tagDisplay[lower] then
			self._tagDisplay[lower] = lower
		end
		local exists = false
		for _, tag in ipairs(tags) do
			if string.lower(tag) == lower then
				exists = true
				break
			end
		end
		if not exists then
			tags[#tags + 1] = self._tagDisplay[lower]
		end
	end
	self._facetCategories = categories
	self._facetTags = tags

	local categoryList = self._categoryList
	local tagList = self._tagList
	if not categoryList or not tagList then
		return
	end
	destroyItems(categoryList)
	destroyItems(tagList)

	local function applyGridHeight(frame, cells)
		local rows = math.max(1, math.ceil(cells / 2))
		frame.Size = UDim2.new(1, 0, 0, rows * 24 + (rows - 1) * 6)
	end
	local function makeEmpty(frame)
		local label = create("TextLabel", frame, {
			Name = UUID.Static("FacetEmpty"),
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Text = "None",
			TextSize = 10,
			TextColor3 = self._pal.muted,
			TextTransparency = 0.35,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			LayoutOrder = 1,
		})
		return label
	end

	local visibleCategories = limitedList(categories, MAX_VISIBLE_CATEGORIES, string.lower(selectedCategory))
	local categoryCells = 0
	if #visibleCategories == 0 then
		makeEmpty(categoryList)
		categoryCells = 1
	else
		for index, category in ipairs(visibleCategories) do
			local lower = string.lower(category)
			local active = string.lower(selectedCategory) == lower
			local button = self:_makeFacetButton(categoryList, category, categoryCounts[lower], active, function()
				self._filters.Category = active and "" or category
				self:_onFiltersChanged()
			end)
			button.LayoutOrder = index
			categoryCells = index
		end
		local hidden = #categories - #visibleCategories
		if hidden > 0 then
			categoryCells += 1
			create("TextLabel", categoryList, {
				BorderSizePixel = 0,
				BackgroundTransparency = 1,
				Text = string.format("+%d more", hidden),
				TextSize = 9,
				TextColor3 = self._pal.muted,
				TextTransparency = 0.35,
				FontFace = Constants.Font(Enum.FontWeight.Medium),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Center,
				LayoutOrder = categoryCells,
			})
		end
	end
	applyGridHeight(categoryList, categoryCells)

	local visibleTags = limitedList(tags, MAX_VISIBLE_TAGS, "")
	local tagCells = 0
	if #visibleTags == 0 then
		makeEmpty(tagList)
		tagCells = 1
	else
		local selectedSet = {}
		for _, lower in ipairs(selectedTagList) do
			selectedSet[lower] = true
		end
		for index, tag in ipairs(visibleTags) do
			local lower = string.lower(tag)
			local active = selectedSet[lower] == true
			local button = self:_makeFacetButton(tagList, "#" .. tag, tagCounts[lower], active, function()
				if self._filters.Tags[lower] then
					self._filters.Tags[lower] = nil
				else
					self._filters.Tags[lower] = true
				end
				self:_onFiltersChanged()
			end)
			button.LayoutOrder = index
			tagCells = index
		end
		local hidden = #tags - #visibleTags
		if hidden > 0 then
			tagCells += 1
			create("TextLabel", tagList, {
				BorderSizePixel = 0,
				BackgroundTransparency = 1,
				Text = string.format("+%d more", hidden),
				TextSize = 9,
				TextColor3 = self._pal.muted,
				TextTransparency = 0.35,
				FontFace = Constants.Font(Enum.FontWeight.Medium),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Center,
				LayoutOrder = tagCells,
			})
		end
	end
	applyGridHeight(tagList, tagCells)
end

function HubUI:_hasActiveFilters()
	local filters = self._filters
	if (filters.Query or "") ~= "" then
		return true
	end
	if (filters.Kind or "all") ~= "all" or (filters.Scope or "all") ~= "all" then
		return true
	end
	if (filters.Category or "") ~= "" then
		return true
	end
	if next(filters.Tags or {}) ~= nil then
		return true
	end
	if filters.Recent ~= nil or filters.Saved or filters.Bookmarked or filters.Favorites then
		return true
	end
	if filters.Installed or filters.UpdateAvailable or filters.Verified then
		return true
	end
	return (filters.Sort or "recentAdded") ~= "recentAdded"
end

function HubUI:_renderChips()
	if not self._chipsFrame then
		return
	end
	destroyItems(self._chipsFrame)
	local palette = self._pal
	local filters = self._filters
	local chipCount = 0

	local function addChip(label, tone, remove)
		chipCount += 1
		local pill = self:_makePill(self._chipsFrame, label .. "  x", tone or palette.accent, {
			Height = 20,
			TextSize = 9,
		})
		pill.LayoutOrder = chipCount
		local overlay = create("TextButton", pill, {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Size = UDim2.fromScale(1, 1),
		})
		overlay.MouseButton1Click:Connect(function()
			if self._destroyed then
				return
			end
			remove()
		end)
	end

	local function resetQuery()
		self._filters.Query = ""
		if self._searchBox then
			self._building = true
			self._searchBox.Text = ""
			self._building = false
		end
		self._visible = self._pageSize
		self:_onFiltersChanged()
	end

	if (filters.Query or "") ~= "" then
		addChip("Search: " .. trimTo(filters.Query, 24), palette.accent, resetQuery)
	end
	if (filters.Kind or "all") ~= "all" then
		local label = "Type: " .. kindLabel(filters.Kind)
		addChip(label, palette.accent, function()
			filters.Kind = "all"
			self:_onFiltersChanged()
		end)
	end
	if (filters.Scope or "all") ~= "all" then
		local label = filters.Scope == "current" and "Scope: This game" or "Scope: Universal"
		addChip(label, palette.accent, function()
			filters.Scope = "all"
			self:_onFiltersChanged()
		end)
	end
	if (filters.Category or "") ~= "" then
		addChip("Category: " .. filters.Category, palette.accent, function()
			filters.Category = ""
			self:_onFiltersChanged()
		end)
	end
	for _, lower in ipairs(selectedTagKeys(filters.Tags)) do
		local display = self._tagDisplay[lower] or lower
		addChip("#" .. display, palette.accent, function()
			filters.Tags[lower] = nil
			self:_onFiltersChanged()
		end)
	end
	if filters.Recent ~= nil then
		local label = filters.Recent == "added" and "Recently added" or "Recently updated"
		addChip(label, palette.accent, function()
			filters.Recent = nil
			self:_onFiltersChanged()
		end)
	end
	if filters.Saved or filters.Bookmarked then
		addChip("Bookmarked", palette.accent, function()
			filters.Saved = false
			filters.Bookmarked = nil
			self:_onFiltersChanged()
		end)
	end
	if filters.Favorites then
		addChip("Favorites only", palette.accent, function()
			filters.Favorites = false
			self:_onFiltersChanged()
		end)
	end
	if filters.Installed then
		addChip("Installed only", palette.accent, function()
			filters.Installed = false
			self:_onFiltersChanged()
		end)
	end
	if filters.UpdateAvailable then
		addChip("Update available", palette.accent, function()
			filters.UpdateAvailable = false
			self:_onFiltersChanged()
		end)
	end
	if filters.Verified then
		addChip("Verified only", palette.accent, function()
			filters.Verified = false
			self:_onFiltersChanged()
		end)
	end
	if (filters.Sort or "recentAdded") ~= "recentAdded" then
		local label = filters.Sort
		for _, sorter in ipairs(HubSchema.Sorters) do
			if sorter.value == filters.Sort then
				label = sorter.label
				break
			end
		end
		addChip("Sort: " .. tostring(label), palette.accent, function()
			filters.Sort = "recentAdded"
			self:_onFiltersChanged()
		end)
	end
	if chipCount > 0 then
		addChip("Clear all", palette.warning, function()
			self:_clearFilters()
		end)
	end
	self._chipsFrame.Visible = chipCount > 0
end

function HubUI:_clearFilters()
	self._filters.Query = ""
	self._filters.Kind = "all"
	self._filters.Scope = "all"
	self._filters.Category = ""
	self._filters.Tags = {}
	self._filters.Recent = nil
	self._filters.Saved = false
	self._filters.Bookmarked = nil
	self._filters.Favorites = false
	self._filters.Installed = false
	self._filters.UpdateAvailable = false
	self._filters.Verified = false
	self._filters.Sort = "recentAdded"
	if self._searchBox then
		self._building = true
		self._searchBox.Text = ""
		self._building = false
	end
	self._visible = self._pageSize
	self:_onFiltersChanged()
end

function HubUI:_cycleSort()
	local sorters = HubSchema.Sorters
	local currentIndex = 1
	for index, sorter in ipairs(sorters) do
		if sorter.value == self._filters.Sort then
			currentIndex = index
			break
		end
	end
	local nextIndex = (currentIndex % #sorters) + 1
	self._filters.Sort = sorters[nextIndex].value
	self:_onFiltersChanged()
end

function HubUI:_loadMore()
	if self._destroyed then
		return
	end
	local total = #(self._filtered or {})
	if total == 0 or self._visible >= total then
		return
	end
	self._visible = math.min(total, self._visible + self._pageSize)
	self:_renderGrid()
	self:_notifyChange()
end

-- Cards ----------------------------------------------------------------------

function HubUI:_copyCardId(def)
	if self._destroyed then
		return
	end
	local id = tostring(def.Id or "")
	if id == "" then
		return
	end
	local copied = false
	if type(setclipboard) == "function" then
		copied = pcall(setclipboard, id)
	end
	if copied then
		self:_setStatus("Copied ID: " .. id, "success")
	else
		self:_setStatus("Item ID: " .. id, "info")
	end
end

function HubUI:_renderCard(def, order)
	local palette = self._pal
	local id = string.lower(def.Id)
	local ctx = { GameId = self.GameId, AppVersion = self.AppVersion }
	local library = self.Store:GetLibrary()
	local pluginRecord = if def.Kind == HubSchema.KIND_PLUGIN then self._pluginById[id] else nil
	local uiconfigRecord = if def.Kind == HubSchema.KIND_UICONFIG then self._uiconfigById[id] else nil
	local installedRecord = pluginRecord or uiconfigRecord
	local compatible, compatReason = HubSchema.IsCompatible(installedRecord and installedRecord.Def or def, ctx)
	local defCompatible = HubSchema.IsCompatible(def, ctx)
	local item = HubSchema.FindLibraryItem(def, library)
	local accent = palette.accent
	local verifiedColor = Color3.fromRGB(59, 130, 246)
	local padding = CARD_PADDING
	local running = self.Runner:IsRunning(def.Id)
	local layout = self._layout or resolveCardLayout(720)
	local cellWidth = layout.CellWidth or 232
	local cardHeight = layout.CardHeight
		or math.max(cellWidth + CARD_EXTRA_HEIGHT, CARD_BODY_BLOCK + CARD_MIN_TITLE_TOP)
	local titleTop = layout.TitleTop or math.max(CARD_MIN_TITLE_TOP, cardHeight - CARD_BODY_BLOCK)
	local imageHeight = layout.ImageHeight or math.min(cardHeight, titleTop + CARD_IMAGE_OVERHANG)
	local innerWidth = math.max(120, layout.InnerWidth or (cellWidth - padding * 2))

	local card = create("Frame", self._grid, {
		Name = UUID.Generate("HubCard"),
		BorderSizePixel = 0,
		BackgroundColor3 = palette.card,
		BackgroundTransparency = 0.02,
		Size = UDim2.fromOffset(cellWidth, cardHeight),
		LayoutOrder = order,
	})
	addCorner(card, 16)
	local gradientTop, gradientBottom = cardGradientColors(palette)
	addGradient(card, gradientTop, gradientBottom)

	local lift = create("Frame", card, {
		Name = UUID.Static("CardLift"),
		BorderSizePixel = 0,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
		Active = false,
	})
	addCorner(lift, 16)
	local content = create("Frame", card, {
		Name = UUID.Static("CardContent"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
	})
	card.MouseEnter:Connect(function()
		if self._destroyed or not lift.Parent then
			return
		end
		Tween.Play(lift, HOVER_INFO, { BackgroundTransparency = 0.93 })
	end)
	card.MouseLeave:Connect(function()
		if self._destroyed or not lift.Parent then
			return
		end
		Tween.Play(lift, HOVER_INFO, { BackgroundTransparency = 1 })
	end)

	local tint = tintFor(palette, def)

	-- Full-bleed top image that fades into the card background -----------------
	local imageHolder = create("Frame", content, {
		Name = UUID.Static("CardImage"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, imageHeight),
		ClipsDescendants = true,
		ZIndex = 1,
	})
	addCorner(imageHolder, 16)
	local image = create("ImageLabel", imageHolder, {
		Name = UUID.Static("CardImageLabel"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Image = def.Image or HubSchema.DefaultImageForGame(def.GameIds or {}),
		ScaleType = Enum.ScaleType.Crop,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	})
	create("UIGradient", image, {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.04),
			NumberSequenceKeypoint.new(0.55, 0.38),
			NumberSequenceKeypoint.new(0.8, 0.85),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	addCorner(image, 16)

	local body = create("Frame", content, {
		Name = UUID.Static("CardBody"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(padding, titleTop),
		Size = UDim2.fromOffset(innerWidth, math.max(0, cardHeight - titleTop)),
		ZIndex = 2,
	})

	-- Copy and verified controls sit over the top-right of the image, sharing center y = padding + 12.
	local copyButton = self:_makeCircleButton(content, {
		Icon = IconProvider.Get("link", "copy"),
		Size = 24,
		IconSize = 12,
		Background = palette.window,
		Transparency = 0.12,
		HoverBackground = palette.window:Lerp(palette.text, palette.dark and 0.16 or 0.12),
		HoverTransparency = 0.02,
		Tint = contrastText(palette.window),
		IconTransparency = 0.05,
		OnClick = function()
			self:_copyCardId(def)
		end,
	})
	copyButton.AnchorPoint = Vector2.new(1, 0)
	copyButton.Position = UDim2.new(1, -padding, 0, padding)
	copyButton.ZIndex = 3
	if def.Verified then
		create("ImageLabel", content, {
			Name = UUID.Static("CardVerified"),
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Image = IconProvider.Get("badge-check"),
			ImageColor3 = verifiedColor,
			ImageTransparency = 0.02,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -(padding + 24 + 6), 0, padding + 12),
			Size = UDim2.fromOffset(14, 14),
			ZIndex = 3,
		})
	end

	-- Title spans the full card width over the faded image ----------------------
	local titleButton = create("TextButton", body, {
		Name = UUID.Static("CardTitle"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = def.Name,
		TextSize = 13,
		TextColor3 = palette.text,
		FontFace = Constants.Font(Enum.FontWeight.Bold),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 24),
		ZIndex = 2,
	})
	titleButton.MouseButton1Click:Connect(function()
		if self._destroyed then
			return
		end
		self:_showItemDetails(def)
	end)

	-- Author -------------------------------------------------------------------
	local authorRow = create("Frame", body, {
		Name = UUID.Static("CardAuthor"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 27),
		Size = UDim2.new(1, 0, 0, 16),
		ClipsDescendants = true,
		ZIndex = 2,
	})
	addList(authorRow, {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 5),
	})
	local avatar = create("Frame", authorRow, {
		Name = UUID.Static("CardAvatar"),
		BorderSizePixel = 0,
		BackgroundColor3 = tint,
		BackgroundTransparency = 0.08,
		Size = UDim2.fromOffset(16, 16),
		LayoutOrder = 1,
	})
	addCorner(avatar, 8)
	create("ImageLabel", avatar, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Image = iconNameFor(def),
		ImageColor3 = contrastText(tint),
		ImageTransparency = 0.02,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(10, 10),
	})
	local authorName = if type(def.Author) == "string" and def.Author ~= "" then def.Author else "Unknown"
	create("TextLabel", authorRow, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = authorName,
		TextSize = 10,
		TextColor3 = palette.text,
		TextTransparency = 0.08,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 2,
	})
	if def.Verified then
		create("ImageLabel", authorRow, {
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Image = IconProvider.Get("badge-check"),
			ImageColor3 = verifiedColor,
			ImageTransparency = 0.02,
			Size = UDim2.fromOffset(11, 11),
			LayoutOrder = 3,
		})
	end
	if type(def.AuthorSubtitle) == "string" and def.AuthorSubtitle ~= "" then
		create("TextLabel", authorRow, {
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Text = def.AuthorSubtitle,
			TextSize = 9,
			TextColor3 = palette.muted,
			TextTransparency = 0.25,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 4,
		})
	end

	-- Meta ---------------------------------------------------------------------
	local gameIds = def.GameIds or {}
	local universal = def.Universal == true or #gameIds == 0
	local scopeLabel = universal and "Universal" or ("Game " .. table.concat(gameIds, ", "))
	local updatedLabel = formatRelativeTime(def.UpdatedAt)
	local metaText = updatedLabel and (scopeLabel .. ", updated " .. updatedLabel) or scopeLabel
	create("TextLabel", body, {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = metaText,
		TextSize = 9,
		TextColor3 = palette.muted,
		TextTransparency = 0.25,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(0, 45),
		Size = UDim2.new(1, 0, 0, 12),
		ZIndex = 2,
	})

	-- Chips --------------------------------------------------------------------
	local chips = create("Frame", body, {
		Name = UUID.Static("CardTags"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 60),
		Size = UDim2.new(1, 0, 0, 16),
		ClipsDescendants = true,
		ZIndex = 2,
	})
	local chipCandidates = {}
	if running then
		chipCandidates[#chipCandidates + 1] = { text = "Running", color = palette.success }
	end
	if installedRecord then
		local installedVersion = installedRecord.Version or "0.0.0"
		if HubSchema.CompareVersions(def.Version, installedVersion) > 0 then
			chipCandidates[#chipCandidates + 1] = { text = "Update available", color = palette.warning }
		elseif not running then
			chipCandidates[#chipCandidates + 1] = { text = "Installed", color = palette.success }
		end
	end
	if def.DuplicateName then
		chipCandidates[#chipCandidates + 1] = { text = "Duplicate name", color = palette.warning }
	end
	if not defCompatible then
		chipCandidates[#chipCandidates + 1] = { text = "Incompatible", color = palette.error }
	end
	if def.Verified then
		chipCandidates[#chipCandidates + 1] = { text = "Verified", color = verifiedColor }
	end
	for _, tag in ipairs(def.Tags or {}) do
		chipCandidates[#chipCandidates + 1] = { text = "#" .. tostring(tag), color = palette.muted }
	end
	local chipCursor = 0
	local chipLimit = math.max(60, innerWidth)
	local chipCount = 0
	for _, candidate in ipairs(chipCandidates) do
		if chipCount >= MAX_CARD_CHIPS then
			break
		end
		local width = math.ceil(#candidate.text * 5.7 + 12)
		if chipCursor + width > chipLimit then
			break
		end
		local pill = self:_makePill(chips, candidate.text, candidate.color, {
			Height = 16,
			TextSize = 8,
			PaddingX = 6,
		})
		pill.Position = UDim2.fromOffset(chipCursor, 0)
		chipCursor += width + 4
		chipCount += 1
	end

	-- Description --------------------------------------------------------------
	local descriptionText = def.Description
	if type(descriptionText) ~= "string" or descriptionText == "" then
		descriptionText = "No description provided."
	end
	local descriptionLimit = math.clamp(math.floor(innerWidth / 5.4) * 3, 72, 240)
	create("TextLabel", body, {
		Name = UUID.Static("CardDescription"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = trimTo(descriptionText, descriptionLimit),
		TextSize = 10,
		TextColor3 = palette.muted,
		TextTransparency = 0.12,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(0, 80),
		Size = UDim2.new(1, 0, 0, 36),
		ZIndex = 2,
	})

	local errorLabel = create("TextLabel", body, {
		Name = UUID.Static("CardError"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Text = "",
		TextSize = 9,
		TextColor3 = accentInk(palette.error, palette.card),
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(0, 118),
		Size = UDim2.new(1, 0, 0, 12),
		Visible = false,
		ZIndex = 2,
	})
	local function setError(message)
		if message ~= nil and tostring(message) ~= "" then
			errorLabel.Text = tostring(message)
			errorLabel.Visible = true
		else
			errorLabel.Text = ""
			errorLabel.Visible = false
		end
	end
	local initialError = self._errors and self._errors[id]
	if initialError then
		setError(initialError)
	end

	-- Actions ------------------------------------------------------------------
	local actions = create("Frame", body, {
		Name = UUID.Static("CardActions"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 134),
		Size = UDim2.new(1, 0, 0, PRIMARY_HEIGHT),
		ZIndex = 2,
	})
	local primaryWidth = if innerWidth < 200 then PRIMARY_WIDTH_NARROW else PRIMARY_WIDTH
	local primaryVariant = if def.Kind == HubSchema.KIND_PLUGIN then "light" else "tinted"
	local function makePrimary(text, icon, disabled, onClick)
		local button = self:_makeButton(actions, {
			Text = text,
			Height = PRIMARY_HEIGHT,
			Width = primaryWidth,
			TextSize = 10,
			Variant = primaryVariant,
			Tint = tint,
			Corner = math.floor(PRIMARY_HEIGHT / 2),
			Icon = icon,
			IconSize = 11,
			IconTransparency = 0.02,
			Disabled = disabled,
			OnClick = onClick,
		})
		return button
	end
	local applyIcon = IconProvider.Get("file-sliders", "palette", "sliders-horizontal", "settings")

	if def.Kind == HubSchema.KIND_PLUGIN then
		if pluginRecord == nil then
			makePrimary("Install", IconProvider.Get("download"), not defCompatible, function()
				self:_installPlugin(def)
			end)
		else
			local newer = HubSchema.CompareVersions(def.Version, pluginRecord.Version or "0.0.0") > 0
			if newer then
				makePrimary("Update", IconProvider.Get("refresh-cw", "download"), not defCompatible, function()
					self:_installPlugin(def)
				end)
			else
				makePrimary("Load", IconProvider.Get("cloud-upload", "folder-open", "play"), false, function()
					self:_applySavedPluginConfig(def)
				end)
			end
		end
	elseif def.Kind == HubSchema.KIND_UICONFIG then
		local newer = uiconfigRecord ~= nil
			and HubSchema.CompareVersions(def.Version, uiconfigRecord.Version or "0.0.0") > 0
		if uiconfigRecord == nil or newer then
			makePrimary("Apply", applyIcon, not defCompatible, function()
				self:_installPlugin(def)
			end)
		else
			makePrimary("Apply", applyIcon, false, function()
				self:_applySavedPluginConfig(def)
			end)
		end
	else
		if running then
			makePrimary("Stop", IconProvider.Get("circle-stop", "square"), false, function()
				self:_stopScript(def)
			end)
		else
			makePrimary("Run", IconProvider.Get("play"), not defCompatible, function()
				self:_requestRunScript(def)
			end)
		end
	end

	local saved = item and item.Saved == true
	local favorite = item and item.Favorite == true
	local circleSpecs = {}
	local function addCircle(name, spec)
		spec.Name = name
		circleSpecs[#circleSpecs + 1] = spec
	end

	addCircle("favorite", {
		Icon = IconProvider.Get("heart"),
		Tint = favorite and Color3.fromRGB(244, 114, 182) or palette.muted,
		IconTransparency = favorite and 0.02 or 0.25,
		OnClick = function()
			self:_toggleFavorite(def)
		end,
	})

	addCircle("bookmark", {
		Icon = saved and IconProvider.Get("bookmark-check", "bookmark") or IconProvider.Get("bookmark"),
		Tint = saved and accent or palette.muted,
		IconTransparency = saved and 0.02 or 0.25,
		OnClick = function()
			self:_toggleSaved(def)
		end,
	})

	if installedRecord ~= nil then
		addCircle("trash", {
			Icon = IconProvider.Get("trash", "trash-2"),
			Tint = accentInk(palette.error, palette.card),
			IconTransparency = 0.05,
			HoverBackground = palette.card:Lerp(palette.error, palette.dark and 0.3 or 0.2),
			OnClick = function()
				self:_removePlugin(def)
			end,
		})
	else
		addCircle("info", {
			Icon = IconProvider.Get("info", "badge-info", "search"),
			Tint = palette.muted,
			IconTransparency = 0.15,
			OnClick = function()
				self:_showItemDetails(def)
			end,
		})
	end

	local circleSize = layout.CircleSize or 20
	local circleGap = layout.CircleGap or 4
	local activeCircles = table.clone(circleSpecs)
	local function fitsCircles()
		local count = #activeCircles
		if count == 0 then
			return true
		end
		local needed = primaryWidth + 4 + count * circleSize + (count - 1) * circleGap
		return needed <= innerWidth
	end
	for _, dropName in ipairs({ "favorite", "bookmark", "info", "trash" }) do
		if fitsCircles() then
			break
		end
		for index = #activeCircles, 1, -1 do
			if activeCircles[index].Name == dropName then
				table.remove(activeCircles, index)
				break
			end
		end
	end
	local circleIconSize = if circleSize >= 24 then 14 elseif circleSize >= 22 then 12 else 11
	for index, spec in ipairs(activeCircles) do
		local circle = self:_makeCircleButton(actions, {
			Icon = spec.Icon,
			Size = circleSize,
			IconSize = circleIconSize,
			Tint = spec.Tint,
			IconTransparency = spec.IconTransparency,
			HoverBackground = spec.HoverBackground,
			Disabled = spec.Disabled == true,
			OnClick = spec.OnClick,
		})
		if circle then
			circle.AnchorPoint = Vector2.new(1, 0)
			circle.Position =
				UDim2.new(1, -(index - 1) * (circleSize + circleGap), 0, math.floor((PRIMARY_HEIGHT - circleSize) / 2))
		end
	end

	local entry = {
		Root = card,
		Def = def,
		SetError = setError,
		Compatible = compatible,
		CompatibilityReason = compatReason,
	}
	self._cards[id] = entry
	return entry
end

function HubUI:_renderGrid()
	if self._destroyed or not self._grid then
		return
	end
	self._layoutToken += 1
	destroyItems(self._grid)
	local layout = self._layout or resolveCardLayout(self._cardWidth or 720)
	local cellWidth = layout.CellWidth or 232
	local cardHeight = layout.CardHeight
		or math.max(cellWidth + CARD_EXTRA_HEIGHT, CARD_BODY_BLOCK + CARD_MIN_TITLE_TOP)
	local columns = math.max(1, layout.Columns or MIN_COLUMNS)
	if self._gridLayout then
		self._gridLayout.CellSize = UDim2.fromOffset(cellWidth, cardHeight)
		self._gridLayout.CellPadding = UDim2.fromOffset(CARD_GAP, CARD_GAP)
	end
	local library = self.Store:GetLibrary()
	local state = shallowCopy(self._filters)
	state.Tags = shallowCopy(self._filters.Tags or {})
	state.Now = os.time()
	local ctx = { GameId = self.GameId, AppVersion = self.AppVersion, Now = state.Now }
	local filtered = HubSchema.FilterSort(self._defs or {}, state, ctx, library)
	self._filtered = filtered
	local total = #filtered
	if self._visible < self._pageSize then
		self._visible = self._pageSize
	end
	local limit = math.min(self._visible, total)
	local gridHeight = 0
	if limit > 0 then
		local rows = math.ceil(limit / columns)
		gridHeight = rows * cardHeight + (rows - 1) * CARD_GAP
	end
	self._grid.Size = UDim2.new(1, 0, 0, gridHeight)
	self._cards = {}
	for index = 1, limit do
		self:_renderCard(filtered[index], index)
	end

	local loading = self.Catalog:IsLoading()
	local hasFilters = self:_hasActiveFilters()
	self._grid.Visible = limit > 0
	self._empty.Visible = limit == 0
	if limit == 0 then
		local emptyTitle = "Nothing here yet"
		local emptyDesc = "No catalog items match the current filters."
		local showButton = false
		local icon = IconProvider.Get("search")
		local sources = self.Catalog:GetSources() or {}
		if #(self._defs or {}) == 0 and #sources == 0 then
			emptyTitle = "No catalog items yet"
			emptyDesc =
				"Register a plugin, script or UI config with page:Plugin() / page:Script() / page:UIConfig(), or add a source with page:AddSource()."
			icon = IconProvider.Get("package-open", "package", "search")
		elseif loading and #(self._defs or {}) == 0 then
			emptyTitle = "Loading catalog..."
			emptyDesc = "Fetching catalog sources..."
			icon = IconProvider.Get("loader-circle", "search")
		elseif hasFilters then
			emptyTitle = "No matches"
			emptyDesc = "No items match the current search and filters."
			showButton = true
			icon = IconProvider.Get("search")
		else
			local firstError = nil
			for _, info in ipairs(self.Catalog:GetSourceStates() or {}) do
				if info.Error ~= nil then
					firstError = tostring(info.Error)
					break
				end
			end
			if firstError then
				emptyTitle = "Catalog unavailable"
				emptyDesc = "All catalog sources failed: " .. trimTo(firstError, 120)
				icon = IconProvider.Get("circle-alert", "triangle-alert", "search")
			else
				emptyTitle = "Catalog is empty"
				emptyDesc = "No catalog or registered items are available."
				icon = IconProvider.Get("package-open", "package", "search")
			end
		end
		if self._emptyTitle then
			self._emptyTitle.Text = emptyTitle
		end
		if self._emptyDesc then
			self._emptyDesc.Text = emptyDesc
		end
		if self._emptyIcon then
			self._emptyIcon.Image = icon
		end
		if self._emptyButton then
			self._emptyButton.Visible = showButton
		end
	end
	if self._resultsLabel then
		if loading and total == 0 then
			self._resultsLabel.Text = "Loading..."
		elseif total == 0 then
			self._resultsLabel.Text = "No results"
		else
			local suffix = loading and " | refreshing" or ""
			self._resultsLabel.Text = string.format("%d result%s", total, total == 1 and "" or "s") .. suffix
		end
	end
	if self._pageLabel then
		if limit > 0 then
			self._pageLabel.Text = string.format("Showing 1-%d of %d", limit, total)
		else
			self._pageLabel.Text = ""
		end
	end
	local hasMore = limit < total
	if self._loadMoreFrame then
		self._loadMoreFrame.Visible = hasMore
	end
	if self._loadMoreButton and hasMore then
		local label = self._loadMoreButton:FindFirstChild(UUID.Static("Label"))
		if label then
			label.Text = string.format("Load more (%d left)", total - limit)
		end
	end
end

function HubUI:_renderAll()
	if self._destroyed then
		return
	end
	self:_renderSourceStrip()
	self:_renderFacets()
	self:_renderChips()
	self:_renderBanner()
	self:_syncFilterControls()
	self:_renderGrid()
end

-- Library and install actions ------------------------------------------------

function HubUI:_toggleSaved(def)
	if self._destroyed then
		return
	end
	local library = self.Store:GetLibrary()
	local item = HubSchema.FindLibraryItem(def, library)
	local target = not (item and item.Saved == true)
	local ok, err = self.Store:SetSaved(def.Id, target, def)
	if not ok then
		self:_notifyError(def.Id, "Could not update library bookmark: " .. tostring(err or "unknown"))
		self:_notifyChange()
		return
	end
	self:_renderAll()
	self:_setStatus((target and "Bookmarked " or "Removed bookmark for ") .. def.Name, "success")
	self:_notifyChange()
end

function HubUI:_toggleFavorite(def)
	if self._destroyed then
		return
	end
	local ok, err, nextState = self.Store:ToggleFavorite(def.Id, def)
	if not ok then
		self:_notifyError(def.Id, "Could not update favorite: " .. tostring(err or "unknown"))
		self:_notifyChange()
		return
	end
	self:_renderAll()
	self:_setStatus((nextState and "Favorited " or "Unfavorited ") .. def.Name, "success")
	self:_notifyChange()
end

function HubUI:_findPluginRecord(def)
	local id = string.lower(tostring(type(def) == "table" and def.Id or ""))
	if id == "" then
		return nil
	end
	local record = self._pluginById and self._pluginById[id] or nil
	if record then
		return record
	end
	record = self._uiconfigById and self._uiconfigById[id] or nil
	if record then
		return record
	end
	local ok, loaded = pcall(self.Store.LoadPlugin, self.Store, self.GameId, def.Id)
	if ok and type(loaded) == "table" then
		return loaded
	end
	return nil
end

function HubUI:_resolvePluginConfig(def, record)
	if type(record) == "table" and type(record.Config) == "table" then
		return record.Config
	end
	if type(def) == "table" and type(def.Config) == "table" then
		return def.Config
	end
	return {}
end

-- Applies the subset of Aetheris UI settings a plugin config can carry. Every
-- option maps to the same Window/SettingsStore calls as the UI Settings page.
function HubUI:_applyPluginUISettings(ui)
	if type(ui) ~= "table" then
		return 0, 0
	end
	local window = self.Window
	local applied = 0
	local skipped = 0
	local function safeCall(label, fn)
		local ok, err = pcall(fn)
		if not ok then
			warn("[HubUI] UI setting '" .. tostring(label) .. "' failed: " .. tostring(err))
			return false
		end
		return true
	end

	if type(ui.Theme) == "string" then
		local wanted = ui.Theme
		if wanted == "Default" then
			wanted = ThemeManager.DefaultTheme or "Basalt"
		end
		if ThemeDefinitions[wanted] ~= nil then
			if window and type(window.SetTheme) == "function" then
				if safeCall("Theme", function()
					window:SetTheme(wanted)
				end) then
					applied += 1
				end
			else
				SettingsStore.Set("Theme", wanted)
				applied += 1
			end
		else
			skipped += 1
		end
	end

	if type(ui.UIScale) == "number" then
		local scale = ui.UIScale
		SettingsStore.Set("UIScale", scale)
		if window then
			if window.MainFrameScale then
				window.MainFrameScale.Scale = scale
			end
			local frame = window.MainFrame
			if frame then
				local scaleObj = frame:FindFirstChild(UUID.Static("WindowScale"))
				if scaleObj and scaleObj:IsA("UIScale") then
					scaleObj.Scale = scale
				end
			end
		end
		applied += 1
	end

	if type(ui.Font) == "string" then
		local wanted = string.lower(ui.Font)
		local match = nil
		for _, choice in ipairs(Constants.FontChoices or {}) do
			if string.lower(choice.Value) == wanted or string.lower(choice.Name) == wanted then
				match = choice.Value
				break
			end
		end
		if match then
			if window and type(window.SetFont) == "function" then
				if safeCall("Font", function()
					window:SetFont(match)
				end) then
					applied += 1
				end
			else
				Constants.SetFontAsset(match)
				SettingsStore.Set("Font", match)
				applied += 1
			end
		else
			skipped += 1
		end
	end

	if type(ui.MaskDisplayName) == "boolean" then
		SettingsStore.Set("MaskDisplayName", ui.MaskDisplayName)
		if window and type(window.SetMaskEnabled) == "function" then
			if safeCall("MaskDisplayName", function()
				window:SetMaskEnabled(ui.MaskDisplayName, true)
			end) then
				applied += 1
			end
		else
			applied += 1
		end
	end

	if type(ui.CompactMode) == "string" then
		SettingsStore.Set("CompactMode", ui.CompactMode)
		if window and type(window._ResolveCompact) == "function" then
			if safeCall("CompactMode", function()
				window._ResolveCompact()
			end) then
				applied += 1
			end
		else
			applied += 1
		end
	end

	if type(ui.SpinsEnabled) == "boolean" then
		if safeCall("SpinsEnabled", function()
			Tween.SetSpinsEnabled(ui.SpinsEnabled)
		end) then
			SettingsStore.Set("SpinsEnabled", ui.SpinsEnabled)
			applied += 1
		end
	end

	if type(ui.ConfirmClose) == "boolean" then
		SettingsStore.Set("ConfirmClose", ui.ConfirmClose)
		applied += 1
	end

	if type(ui.MinimizeKey) == "string" and ui.MinimizeKey ~= "" then
		local key = if #ui.MinimizeKey == 1 then string.upper(ui.MinimizeKey) else ui.MinimizeKey
		if window then
			window._minimizeKey = key
		end
		SettingsStore.Set("MinimizeKey", key)
		applied += 1
	end

	if type(ui.AuroraEnabled) == "boolean" then
		SettingsStore.Set("AuroraEnabled", ui.AuroraEnabled)
		if window and window.Aurora then
			if safeCall("AuroraEnabled", function()
				window.Aurora:SetEnabled(ui.AuroraEnabled)
			end) then
				applied += 1
			end
		else
			applied += 1
		end
	end

	if type(ui.AuroraTransparency) == "number" then
		SettingsStore.Set("AuroraTransparency", ui.AuroraTransparency)
		if window and window.Aurora then
			if
				safeCall("AuroraTransparency", function()
					window.Aurora:SetTransparency(ui.AuroraTransparency)
				end)
			then
				applied += 1
			end
		else
			applied += 1
		end
	end

	if type(ui.WindowWallpaperEnabled) == "boolean" then
		if window and type(window.SetWindowWallpaper) == "function" then
			if
				safeCall("WindowWallpaperEnabled", function()
					window:SetWindowWallpaper(ui.WindowWallpaperEnabled)
				end)
			then
				applied += 1
			end
		else
			SettingsStore.Set("WindowWallpaperEnabled", ui.WindowWallpaperEnabled)
			applied += 1
		end
	end

	if type(ui.ContentWallpaperEnabled) == "boolean" then
		if window and type(window.SetContentWallpaper) == "function" then
			if
				safeCall("ContentWallpaperEnabled", function()
					window:SetContentWallpaper(ui.ContentWallpaperEnabled)
				end)
			then
				applied += 1
			end
		else
			SettingsStore.Set("ContentWallpaperEnabled", ui.ContentWallpaperEnabled)
			applied += 1
		end
	end

	if type(ui.WallpaperTransparency) == "number" then
		if window and type(window.SetWallpaperTransparency) == "function" then
			if
				safeCall("WallpaperTransparency", function()
					window:SetWallpaperTransparency(ui.WallpaperTransparency)
				end)
			then
				applied += 1
			end
		else
			SettingsStore.Set("WallpaperTransparency", ui.WallpaperTransparency)
			applied += 1
		end
	end

	if type(ui.Volume) == "number" then
		if safeCall("Volume", function()
			Sound.SetVolume(ui.Volume)
		end) then
			SettingsStore.Set("Volume", ui.Volume)
			applied += 1
		end
	end

	if type(ui.PillPosition) == "string" then
		if window and type(window.SetPillPosition) == "function" then
			if safeCall("PillPosition", function()
				window:SetPillPosition(ui.PillPosition)
			end) then
				applied += 1
			end
		else
			SettingsStore.Set("PillPosition", ui.PillPosition)
			applied += 1
		end
	end

	if type(ui.AutoSaveConfigs) == "boolean" then
		SettingsStore.Set("AutoSaveConfigs", ui.AutoSaveConfigs)
		applied += 1
	end

	if type(ui.AutoLoadConfig) == "boolean" then
		SettingsStore.Set("AutoLoadConfig", ui.AutoLoadConfig)
		applied += 1
	end

	if type(ui.AutoRefreshPlugins) == "boolean" then
		SettingsStore.Set("AutoRefreshPlugins", ui.AutoRefreshPlugins)
		applied += 1
	end

	if applied > 0 then
		SettingsStore.Flush()
	end
	return applied, skipped
end

local function isConfigManagerSettingKey(key)
	if type(key) ~= "string" then
		return false
	end
	if key == "UI" or key == "UISettings" or key == "Ui" or key == "Spots" then
		return false
	end
	return key == "_theme" or string.find(key, ".", 1, true) ~= nil
end

-- Applies ConfigManager-shaped keys (dotted control names and _theme) carried
-- by a plugin or UIConfig through the window's ConfigManager, so registered
-- settings controls update and run their callbacks.
function HubUI:_applyConfigManagerSettings(settings)
	if type(settings) ~= "table" then
		return 0, 0
	end
	local payload = {}
	local total = 0
	for key, value in pairs(settings) do
		if isConfigManagerSettingKey(key) then
			payload[key] = value
			total += 1
		end
	end
	if total == 0 then
		return 0, 0
	end
	local window = self.Window
	local manager = type(window) == "table" and window.ConfigManager or nil
	if not manager or type(manager.Apply) ~= "function" then
		return 0, total
	end
	local encodedOk, encoded = pcall(function()
		return HttpService:JSONEncode(payload)
	end)
	if not encodedOk then
		warn("[HubUI] Could not encode ConfigManager settings: " .. tostring(encoded))
		return 0, total
	end
	local recognized = 0
	if payload._theme ~= nil then
		recognized += 1
	end
	if type(manager._entries) == "table" then
		for _, entry in ipairs(manager._entries) do
			if type(entry) == "table" then
				local matched = entry.key ~= nil and payload[entry.key] ~= nil
				if not matched and entry.legacyKey ~= nil then
					matched = payload[entry.legacyKey] ~= nil
				end
				if matched then
					recognized += 1
				end
			end
		end
	end
	local ok, applied = pcall(manager.Apply, manager, encoded)
	if not ok or applied ~= true then
		warn("[HubUI] ConfigManager apply failed: " .. tostring(applied))
		return 0, total
	end
	return recognized, total - recognized
end

function HubUI:_applyPluginWithFeedback(def, config, prefix)
	local ok, settingsOrErr, info = self:ApplyPlugin(def, config)
	local name = tostring(type(def) == "table" and (def.Name or def.Id) or "plugin")
	local isUIConfig = type(def) == "table" and def.Kind == HubSchema.KIND_UICONFIG
	local label = prefix or (isUIConfig and "Applied UI config" or "Applied settings for")
	if not ok then
		local message = tostring(settingsOrErr or "unknown error")
		local line = label .. " " .. name .. " with errors: " .. trimTo(message, 90)
		self:_setStatus(line, "warning")
		warn("[HubUI] " .. line)
		return false, message
	end
	local settings = settingsOrErr
	local appliedUI = type(info) == "table" and tonumber(info.UISettingsApplied) or 0
	local appliedConfig = type(info) == "table" and tonumber(info.ConfigManagerApplied) or 0
	local details = {}
	if appliedUI and appliedUI > 0 then
		details[#details + 1] = string.format("%d UI setting%s", appliedUI, appliedUI == 1 and "" or "s")
	end
	if appliedConfig and appliedConfig > 0 then
		details[#details + 1] = string.format("%d config setting%s", appliedConfig, appliedConfig == 1 and "" or "s")
	end
	if type(settings) == "table" and settings.Spots ~= nil then
		details[#details + 1] = "game spots"
	end
	local suffix = if #details > 0 then " (" .. table.concat(details, ", ") .. ")" else ""
	self:_setStatus(label .. " " .. name .. suffix, "success")
	return true, settings
end

function HubUI:_applySavedPluginConfig(def)
	if self._destroyed then
		return false
	end
	local record = self:_findPluginRecord(def)
	if not record then
		self:_setStatus(kindWord(def) .. " is not installed: " .. tostring(def.Name or def.Id), "warning")
		return false
	end
	local config = self:_resolvePluginConfig(def, record)
	return self:_applyPluginWithFeedback(def, config, "Applied saved config for")
end

function HubUI:_showItemDetails(def)
	if self._destroyed then
		return
	end
	local detailKind = if def.Kind == HubSchema.KIND_SCRIPT
		then "Script"
		elseif def.Kind == HubSchema.KIND_UICONFIG then "UIConfig"
		else "Plugin"
	local parts = { detailKind .. " " .. tostring(def.Version or "0.0.0") }
	if type(def.Author) == "string" and def.Author ~= "" then
		parts[#parts + 1] = "by " .. def.Author
	end
	if type(def.Category) == "string" and def.Category ~= "" then
		parts[#parts + 1] = def.Category
	end
	local gameIds = def.GameIds or {}
	if #gameIds > 0 then
		parts[#parts + 1] = "Game " .. table.concat(gameIds, ", ")
	else
		parts[#parts + 1] = "Universal"
	end
	parts[#parts + 1] = "ID: " .. tostring(def.Id or "")
	local summary = table.concat(parts, " | ")
	local description = if type(def.Description) == "string" and def.Description ~= ""
		then trimTo(def.Description, 280)
		else ""
	local window = self.Window
	if window and type(window.Toast) == "function" then
		local shown = pcall(function()
			window:Toast({
				Title = def.Name,
				Description = if description ~= "" then description .. "\n" .. summary else summary,
				Duration = 6,
				ShowBackground = true,
			})
		end)
		if shown then
			self:_setStatus(summary, "info")
			return
		end
	end
	self:_setStatus(summary, "info")
end

function HubUI:_installPlugin(def)
	if self._destroyed then
		return nil
	end
	local record, codeOrPath, reason = self.Store:InstallPlugin(def, self.GameId)
	if not record then
		self:_notifyError(
			def.Id,
			string.format(
				"%s install failed (%s): %s",
				kindWord(def),
				tostring(codeOrPath),
				tostring(reason or "unknown")
			)
		)
		self:_notifyChange()
		return nil
	end
	self._errors[string.lower(def.Id)] = nil
	local markOk, markErr = self.Store:MarkUsed(def.Id, def)
	if not markOk then
		warn("[HubUI] Could not record recent " .. kindWordLower(def) .. " use: " .. tostring(markErr))
	end
	self:_loadData()
	self:_renderAll()
	local installed = record.Def or def
	if installed.Kind == HubSchema.KIND_UICONFIG then
		self:_applyPluginWithFeedback(installed, record.Config, "Installed " .. kindWordLower(installed))
	else
		local name = tostring(installed.Name or installed.Id or "plugin")
		self:_setStatus("Installed " .. kindWordLower(installed) .. " " .. name .. " (saved, not applied)", "success")
	end
	self:_notifyChange()
	return record, codeOrPath
end

function HubUI:_removePlugin(def)
	if self._destroyed then
		return false
	end
	local ok, code, reason = self.Store:RemovePlugin(self.GameId, def.Id)
	if not ok then
		self:_notifyError(
			def.Id,
			string.format(
				"Removing %s failed (%s): %s",
				kindWordLower(def),
				tostring(code),
				tostring(reason or "unknown")
			)
		)
		self:_notifyChange()
		return false
	end
	self._errors[string.lower(def.Id)] = nil
	self:_loadData()
	self:_renderAll()
	self:_setStatus("Removed " .. kindWordLower(def) .. " " .. def.Name, "success")
	self:_notifyChange()
	return true
end

function HubUI:_resolveScriptCode(def)
	if type(def.Code) == "string" and def.Code ~= "" then
		return def.Code
	end
	if type(def.CodeUrl) ~= "string" or def.CodeUrl == "" then
		return nil, "Script has no Code or CodeUrl"
	end
	local body, err = self.Catalog:FetchText(def.CodeUrl)
	if type(body) ~= "string" or body == "" then
		return nil, "Download failed: " .. tostring(err or "empty response")
	end
	return body
end

function HubUI:_startScript(scriptDef, code)
	if self._destroyed then
		return false
	end
	if type(code) ~= "string" or code == "" then
		self:_notifyError(scriptDef.Id, "Script code is missing; script was not run")
		self:_notifyChange()
		return false
	end
	local id = string.lower(scriptDef.Id)
	self._errors[id] = nil
	local markOk, markErr = self.Store:MarkUsed(scriptDef.Id, scriptDef)
	if not markOk then
		warn("[HubUI] Could not record recent script use: " .. tostring(markErr))
	end
	local ok, stateOrCode, reason = self.Runner:Run(scriptDef, {
		Code = code,
		GameId = self.GameId,
		AppVersion = self.AppVersion,
	})
	if not ok then
		local runState = self.Runner:GetState(scriptDef.Id)
		local message
		if type(runState) == "table" and runState.Status == "error" and runState.Message then
			self._runnerStates[id] = runState
			message = string.format(
				"%s failed during %s: %s",
				tostring(scriptDef.Name or scriptDef.Id),
				tostring(runState.Phase or "run"),
				tostring(runState.Message)
			)
		else
			message = string.format("Run failed (%s): %s", tostring(stateOrCode), tostring(reason or "unknown"))
		end
		self:_notifyError(scriptDef.Id, message)
		if self._grid then
			self:_renderGrid()
		end
		self:_notifyChange()
		return false
	end
	if type(stateOrCode) == "table" then
		self._runnerStates[id] = stateOrCode
	end
	return true
end

function HubUI:_grantAndRun(scriptDef, code)
	if self._destroyed then
		return
	end
	local granted, keyOrErr = self.Runner:GrantConsent(scriptDef, { Code = code })
	if not granted then
		self:_notifyError(scriptDef.Id, "Could not record consent: " .. tostring(keyOrErr or "unknown"))
		self:_notifyChange()
		return
	end
	self:_startScript(scriptDef, code)
end

function HubUI:_requestRunScript(def)
	if self._destroyed then
		return
	end
	local compatible, reason = HubSchema.IsCompatible(def, {
		GameId = self.GameId,
		AppVersion = self.AppVersion,
	})
	if not compatible then
		self:_notifyError(def.Id, "Script is not compatible: " .. tostring(reason or "incompatible"))
		self:_notifyChange()
		return
	end
	local code, fetchErr = self:_resolveScriptCode(def)
	if not code then
		self:_notifyError(def.Id, "Script could not be loaded: " .. tostring(fetchErr or "Download failed"))
		self:_notifyChange()
		return
	end
	self._errors[string.lower(def.Id)] = nil
	if self.Runner:HasConsent(def, { Code = code }) then
		self:_startScript(def, code)
		return
	end
	local authorPart = ""
	if def.Author and def.Author ~= "" then
		authorPart = " by " .. def.Author
	end
	local description = string.format(
		'Run "%s" v%s%s? Scripts execute with the same permissions as this UI. Only run code you trust.',
		tostring(def.Name),
		tostring(def.Version),
		authorPart
	)
	local window = self.Window
	if type(window) == "table" and type(window.UINotification) == "function" then
		window:UINotification({
			Title = "Run script?",
			Description = description,
			ConfirmText = "Run script",
			CancelText = "Cancel",
			OnConfirm = function()
				if self._destroyed then
					return
				end
				self:_grantAndRun(def, code)
			end,
			OnCancel = function()
				if self._destroyed then
					return
				end
				self:_setStatus("Run cancelled", "warning")
			end,
		})
	else
		self:_notifyError(def.Id, "Consent dialog unavailable; script was not run")
		self:_notifyChange()
	end
end

function HubUI:_stopScript(def)
	if self._destroyed then
		return
	end
	local stopped, code = self.Runner:Stop(def.Id)
	if not stopped then
		self:_setStatus("Script is not running (" .. tostring(code or "not-running") .. ")", "warning")
	end
end

function HubUI:_onRunnerState(state, def)
	if self._destroyed or type(state) ~= "table" then
		return
	end
	local id = state.Id
	if type(id) ~= "string" and type(def) == "table" then
		id = def.Id
	end
	if type(id) ~= "string" or id == "" then
		return
	end
	local lower = string.lower(id)
	self._runnerStates[lower] = state
	if state.Status == "error" then
		local message = tostring(state.Message or "Script error")
		self._errors[lower] = message
		local entry = self._cards[lower]
		if entry and entry.SetError then
			entry.SetError(message)
		end
		self:_setStatus(
			string.format(
				"%s failed during %s: %s",
				tostring(state.Name or lower),
				tostring(state.Phase or "run"),
				message
			),
			"error"
		)
	elseif state.Status == "running" then
		self._errors[lower] = nil
		self:_setStatus(string.format("Running %s...", tostring(state.Name or lower)), "success")
	elseif state.Status == "stopped" then
		self:_setStatus(string.format("Stopped %s", tostring(state.Name or lower)), "warning")
	elseif state.Status == "completed" then
		self._errors[lower] = nil
		self:_setStatus(string.format("Finished %s", tostring(state.Name or lower)), "success")
	end
	if self._grid then
		self:_renderGrid()
	end
	self:_notifyChange()
end

-- Public controller API ------------------------------------------------------

function HubUI:_addLocalDef(def, defaultKind, expectedKind)
	if self._destroyed then
		return nil, "destroyed"
	end
	local norm, err = HubSchema.NormalizeDef(def, defaultKind)
	if not norm then
		self:_setStatus("Invalid definition: " .. tostring(err), "error")
		return nil, err
	end
	if expectedKind and norm.Kind ~= expectedKind then
		local message = "Expected a " .. expectedKind .. " definition"
		self:_setStatus("Invalid definition: " .. message, "error")
		return nil, message
	end
	local now = os.time()
	if norm.AddedAt == 0 then
		norm.AddedAt = now
	end
	if norm.UpdatedAt == 0 then
		norm.UpdatedAt = norm.AddedAt
	end
	local lower = string.lower(norm.Id)
	local replaced = false
	for index, existing in ipairs(self._localDefs) do
		if string.lower(existing.Id) == lower then
			self._localDefs[index] = norm
			replaced = true
			break
		end
	end
	if not replaced then
		self._localDefs[#self._localDefs + 1] = norm
	end
	self:_rebuildDefs()
	self:_renderAll()
	self:_setStatus(string.format("Registered %s %s", norm.Kind, norm.Name), "success")
	self:_notifyChange()
	return norm
end

function HubUI:Plugin(def)
	if self._destroyed then
		return nil, "destroyed"
	end
	return self:_addLocalDef(def, HubSchema.KIND_PLUGIN, HubSchema.KIND_PLUGIN)
end

function HubUI:Script(def)
	if self._destroyed then
		return nil, "destroyed"
	end
	return self:_addLocalDef(def, HubSchema.KIND_SCRIPT, HubSchema.KIND_SCRIPT)
end

function HubUI:UIConfig(def)
	if self._destroyed then
		return nil, "destroyed"
	end
	return self:_addLocalDef(def, HubSchema.KIND_UICONFIG, HubSchema.KIND_UICONFIG)
end

function HubUI:AddItem(def)
	if self._destroyed then
		return nil, "destroyed"
	end
	return self:_addLocalDef(def, nil, nil)
end

function HubUI:AddSource(def)
	if self._destroyed then
		return nil, "destroyed"
	end
	local source, err = self.Catalog:AddSource(def)
	if not source then
		self:_setStatus("Could not add source: " .. tostring(err or "invalid source"), "error")
		self:_renderSourceStrip()
		self:_renderBanner()
		self:_notifyChange()
		return nil, err
	end
	self:_renderSourceStrip()
	self:_renderBanner()
	self:_setStatus("Source added. Press Refresh to fetch it.", "success")
	self:_notifyChange()
	return source
end

function HubUI:RemoveSource(id)
	if self._destroyed then
		return false
	end
	local removed = self.Catalog:RemoveSource(id)
	if not removed then
		self:_setStatus("Source not found", "warning")
		return false
	end
	self:_setStatus("Source removed - refreshing catalog...", "warning")
	self:Refresh()
	return true
end

-- Periodic catalog refresh: one cancellable timer per live page. The
-- "Auto Refresh Plugins Every 10 Minutes" UI Settings toggle is read on every
-- tick, so turning it off stops future fetches and turning it back on resumes
-- them without rebuilding the page.
function HubUI:_startAutoRefresh()
	if self._destroyed then
		return
	end
	if self._autoRefreshTimer then
		pcall(task.cancel, self._autoRefreshTimer)
		self._autoRefreshTimer = nil
	end
	self._autoRefreshTimer = task.delay(AUTO_REFRESH_INTERVAL, function()
		self._autoRefreshTimer = nil
		if self._destroyed then
			return
		end
		if SettingsStore.Get("AutoRefreshPlugins") ~= false then
			self:Refresh()
		end
		self:_startAutoRefresh()
	end)
end

function HubUI:Refresh(callback)
	if self._destroyed then
		return nil
	end
	self._refreshSerial += 1
	local serial = self._refreshSerial
	self:_setStatus("Refreshing catalog...", "success")
	local token = self.Catalog:Refresh({ Force = true }, function(result)
		if self._destroyed or serial ~= self._refreshSerial then
			return
		end
		if type(callback) == "function" then
			local ok, err = pcall(callback, result)
			if not ok then
				warn("[HubUI] Refresh callback errored: " .. tostring(err))
			end
		end
	end)
	self:_renderSourceStrip()
	self:_renderBanner()
	if self._grid then
		self:_renderGrid()
	end
	self:_notifyChange()
	return token
end

function HubUI:GetInstalledPlugins()
	self:_loadData()
	return self._plugins
end

function HubUI:GetInstalledUIConfigs()
	self:_loadData()
	return self._uiconfigs
end

function HubUI:GetScripts()
	self:_loadData()
	return self._scripts
end

function HubUI:GetLibrary()
	return self.Store:GetLibrary()
end

function HubUI:GetRunner()
	return self.Runner
end

function HubUI:GetStore()
	return self.Store
end

function HubUI:GetCatalog()
	return self.Catalog
end

function HubUI:OnChange(fn)
	if type(fn) ~= "function" or self._destroyed then
		return nil
	end
	self._subscribers[#self._subscribers + 1] = fn
	return function()
		if self._destroyed then
			return
		end
		for index, callback in ipairs(self._subscribers) do
			if callback == fn then
				table.remove(self._subscribers, index)
				break
			end
		end
	end
end

-- Applies a plugin config: built-in Aetheris UI keys first, then every
-- OnApplyPlugin subscriber (game integrations, e.g. Exulus spots).
function HubUI:ApplyPlugin(def, config)
	if self._destroyed then
		return false, "Hub page is destroyed"
	end
	if type(def) ~= "table" then
		return false, "Plugin definition is required"
	end
	local norm, normErr = HubSchema.NormalizeDef(def, HubSchema.KIND_PLUGIN)
	if not norm then
		return false, normErr or "Invalid plugin definition"
	end
	if norm.Kind ~= HubSchema.KIND_PLUGIN and norm.Kind ~= HubSchema.KIND_UICONFIG then
		return false, "ApplyPlugin expects a plugin or UIConfig definition"
	end
	local rawConfig = config
	if rawConfig == nil then
		local record = self:_findPluginRecord(norm)
		rawConfig = self:_resolvePluginConfig(norm, record)
	end
	if type(rawConfig) ~= "table" then
		return false, "Plugin config must be a table"
	end
	local isUIConfig = norm.Kind == HubSchema.KIND_UICONFIG
	local settings
	if isUIConfig then
		local normalized, configErr = HubSchema.NormalizeUIConfigConfig(rawConfig)
		if not normalized then
			return false, configErr or "UIConfig Config has no valid UI settings"
		end
		settings = normalized
	else
		settings = HubSchema.NormalizePluginSettings(rawConfig)
	end
	local errors = {}
	local appliedUI, skippedUI = 0, 0
	local uiOk, uiApplied, uiSkipped = pcall(self._applyPluginUISettings, self, settings.UI)
	if uiOk then
		appliedUI = tonumber(uiApplied) or 0
		skippedUI = tonumber(uiSkipped) or 0
	else
		errors[#errors + 1] = "UI settings: " .. tostring(uiApplied)
		warn("[HubUI] UI settings apply errored: " .. tostring(uiApplied))
	end
	local subscriberCount = 0
	if not isUIConfig then
		for _, fn in ipairs(self._applySubscribers or {}) do
			subscriberCount += 1
			local ok, err = pcall(fn, norm, settings, self)
			if not ok then
				errors[#errors + 1] = tostring(err)
				warn("[HubUI] apply subscriber errored: " .. tostring(err))
			end
		end
	end
	local bridgeApplied, bridgeSkipped = 0, 0
	if isUIConfig or subscriberCount == 0 then
		local ok, appliedOrErr, skipped = pcall(self._applyConfigManagerSettings, self, settings)
		if ok then
			bridgeApplied = tonumber(appliedOrErr) or 0
			bridgeSkipped = tonumber(skipped) or 0
		else
			errors[#errors + 1] = "ConfigManager settings: " .. tostring(appliedOrErr)
			warn("[HubUI] ConfigManager settings apply errored: " .. tostring(appliedOrErr))
		end
	end
	local info = {
		UISettingsApplied = appliedUI,
		UISettingsSkipped = skippedUI,
		ConfigManagerApplied = bridgeApplied,
		ConfigManagerSkipped = bridgeSkipped,
		Subscribers = subscriberCount,
	}
	if #errors > 0 then
		return false, table.concat(errors, "; "), settings, info
	end
	return true, settings, info
end

function HubUI:OnApplyPlugin(fn)
	if type(fn) ~= "function" or self._destroyed then
		return nil
	end
	self._applySubscribers[#self._applySubscribers + 1] = fn
	return function()
		if self._destroyed then
			return
		end
		for index, callback in ipairs(self._applySubscribers) do
			if callback == fn then
				table.remove(self._applySubscribers, index)
				break
			end
		end
	end
end

function HubUI:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._statusToken += 1
	self._refreshSerial += 1
	if self._autoRefreshTimer then
		pcall(task.cancel, self._autoRefreshTimer)
		self._autoRefreshTimer = nil
	end
	if self._themeDisconnect then
		pcall(self._themeDisconnect)
		self._themeDisconnect = nil
	end
	if self._sizeConn then
		pcall(function()
			self._sizeConn:Disconnect()
		end)
		self._sizeConn = nil
	end
	if self.Catalog then
		if self.Catalog.OnChange == self._catalogOnChange then
			self.Catalog.OnChange = self._previousCatalogOnChange
		end
		if type(self.Catalog.Cancel) == "function" then
			pcall(self.Catalog.Cancel, self.Catalog)
		end
	end
	if self.Runner then
		if self.Runner.OnChange == self._runnerOnChange then
			self.Runner.OnChange = self._previousRunnerOnChange
		end
		if self._ownsRunner then
			if type(self.Runner.Destroy) == "function" then
				pcall(self.Runner.Destroy, self.Runner)
			end
		elseif type(self.Runner.StopAll) == "function" then
			pcall(self.Runner.StopAll, self.Runner)
		end
	end
	table.clear(self._subscribers)
	table.clear(self._applySubscribers)
	table.clear(self._localDefs or {})
	table.clear(self._defs or {})
	table.clear(self._filtered or {})
	table.clear(self._catalogDefs or {})
	table.clear(self._issues or {})
	self._catalogResult = nil
	self._cards = {}
	self._errors = {}
	self._runnerStates = {}
	self._pluginById = {}
	self._scriptById = {}
	self._uiconfigById = {}
	self._tagDisplay = {}
	self:_disconnectFilterOutsideClick()
	self:_closeFilterPopup(true)
	self._filterPending = nil
	if self._root then
		self._root:Destroy()
		self._root = nil
	end
	self._grid = nil
	self._gridLayout = nil
	self._empty = nil
	self._emptyIcon = nil
	self._emptyTitle = nil
	self._emptyDesc = nil
	self._emptyButton = nil
	self._chipsFrame = nil
	self._categoryList = nil
	self._tagList = nil
	self._facetCategories = {}
	self._facetTags = {}
	self._quickButtons = nil
	self._quickKeys = nil
	self._resultsLabel = nil
	self._pageLabel = nil
	self._sourceLabel = nil
	self._statusFrame = nil
	self._statusLabel = nil
	self._banner = nil
	self._bannerLabel = nil
	self._bannerPadding = nil
	self._searchBox = nil
	self._sortButton = nil
	self._sortLabel = nil
	self._refreshButton = nil
	self._filterButton = nil
	self._filterLabel = nil
	self._loadMoreFrame = nil
	self._loadMoreButton = nil
	self._content = nil
	self._body = nil
	self._setKindSegment = nil
	self._setScopeSegment = nil
end

return HubUI
