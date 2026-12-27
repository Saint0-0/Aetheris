--[[
	Aetheris/Popups/Notification.luau

	Self-destroying toasts in three flavours: Alert, Error and Variable, which also accepts actions.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("../Utils/Tween")
local LayoutBatch = require("../Utils/LayoutBatch")
local UUID = require("../Utils/UUID")
local ThemeManager = require("../Themes/ThemeManager")
local WallpaperManager = require("../Utils/WallpaperManager")
local IconProvider = require("../Utils/IconProvider")
local Sound = require("../Utils/Sound")
local Constants = require("../Constants")

local Notification = {}
Notification.__index = Notification

local MAX_ACTIONS = 2

local TOAST_WIDTH = 304
local CARD_PAD_X = 14
local ROW_TOP_INSET = 16
local TOAST_MIN_HEIGHT = 44
local TOAST_EXTRA_HEIGHT = 8
local HEADER_HEIGHT = 17
local TILE_SIZE = 40
local TILE_CORNER = 12
local TILE_GAP = 12
local TEXT_X = CARD_PAD_X + TILE_SIZE + TILE_GAP
local DISMISS_SIZE = 26
local DISMISS_GUTTER = 36
local ACTION_HEIGHT = 20
local ACTION_WIDTH = 60
local ACTION_BG_REST = 0.15
local ACTION_HOVER_STEP = 0.12
local CARD_CORNER = 20
local SHADOW_BLUR = 40
local SHADOW_OFFSET_Y = 12
local SHADOW_REST = 0.28

local OPEN_W = 140
local OPEN_H = 32
local OPEN_GROW = 0.55
local OPEN_CORNER_TIME = 0.45
local OPEN_SHELL_TIME = 0.5
local BODY_DELAY = 0.12
local BODY_FADE_TIME = 0.32

local CLOSE_W = 120
local CLOSE_H = 28
local CLOSE_RADIUS = 14
local CLOSE_BODY_TIME = 0.16
local CLOSE_GROW_TIME = 0.34
local CLOSE_SHELL_TIME = 0.28
local CLOSE_SHELL_DELAY = 0.08
local CLOSE_CORNER_TIME = 0.3
local CLOSE_DESTROY_DELAY = 0.42

local function new(className, props)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		if k == "Parent" then
			inst.Parent = v
		else
			inst[k] = v
		end
	end
	return inst
end

-- CanvasGroup transparency skips UIStroke and UIShadow, so capture them separately.
local function captureFade(root)
	local targets = {}
	local function scan(inst)
		if inst:IsA("UIStroke") or inst:IsA("UIShadow") then
			table.insert(targets, { inst, "Transparency", inst.Transparency })
		end
		for _, c in ipairs(inst:GetChildren()) do
			scan(c)
		end
	end
	scan(root)
	return targets
end

local function setAll(targets, value)
	for _, t in ipairs(targets) do
		t[1][t[2]] = value
	end
end

local function tweenAll(targets, value, duration)
	for _, t in ipairs(targets) do
		local target = value
		if target == nil then
			target = t[3]
		end
		Tween.Play(t[1], TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { [t[2]] = target })
	end
end

local function darkTint(color)
	local h, s = color:ToHSV()
	return Color3.fromHSV(h, math.min(s, 0.75), 0.24)
end

local function isDark(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) < 0.5
end

-- Vertical glass sheen: white multiply at the top, a slightly deeper bottom.
local function stampGlassGradient(gradient, base)
	local bottom = if isDark(base) then 0.82 else 0.94
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(bottom, bottom, bottom)),
	})
end

local function actionRestTransparency(theme)
	return (theme and theme.NotificationActionButtonTransparency) or ACTION_BG_REST
end

local function actionHoverTransparency(theme)
	return math.clamp(actionRestTransparency(theme) - ACTION_HOVER_STEP, 0, 1)
end

local function shadowRestTransparency(theme)
	return (theme and theme.NotificationShadowTransparency) or SHADOW_REST
end

function Notification:_measureHeight()
	local root = self.Root
	if not root or self._closing then
		return nil
	end
	return math.max(TOAST_MIN_HEIGHT, self._row.AbsoluteSize.Y + ROW_TOP_INSET + TOAST_EXTRA_HEIGHT)
end

function Notification:_applyHeight(height)
	local root = self.Root
	if not root or self._closing then
		return
	end
	local size = UDim2.fromOffset(TOAST_WIDTH, height)
	self._content.Size = size
	if self._openTweening then
		Tween.Play(root, TweenInfo.new(OPEN_GROW, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = size })
	else
		root.Size = size
	end
end

function Notification:_syncHeight()
	local height = self:_measureHeight()
	if height ~= nil then
		self:_applyHeight(height)
	end
end

local ACCENT_KEY = {
	Alert = "NotificationAlertAccent",
	Error = "NotificationErrorAccent",
	Variable = "NotificationVariableAccent",
}

local WASH_KEY = {
	Alert = "NotificationAlertAurora",
	Error = "NotificationErrorAurora",
	Variable = "NotificationVariableAccent",
}

local FALLBACK_ACCENT = {
	Alert = Color3.fromRGB(249, 115, 22),
	Error = Color3.fromRGB(226, 42, 42),
	Variable = Color3.fromRGB(74, 200, 120),
}

local DEFAULT_TITLE = {
	Alert = "Alert",
	Error = "Error",
	Variable = "Changes saved!",
}

local DEFAULT_ICON = {
	Alert = IconProvider.Get("triangle-alert") or "rbxassetid://125920361880643",
	Error = IconProvider.Get("shield-alert") or "rbxassetid://114995877719925",
	Variable = IconProvider.Get("bell") or "rbxassetid://97392696311902",
}
local CLOSE_ICON = IconProvider.Get("minimize-2") or "rbxassetid://116269596042539"

function Notification.new(container, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, Notification)
	self._theme = theme

	local ntype = Settings.Type or "Alert"
	local title = Settings.Title or DEFAULT_TITLE[ntype] or "Notification"
	local description = Settings.Description or ""
	self.Duration = Settings.Duration or 5
	self._hovered = false
	self._openTweening = false
	self._bodyShown = false

	local accent = theme[ACCENT_KEY[ntype]] or FALLBACK_ACCENT[ntype] or FALLBACK_ACCENT.Alert
	local iconColor = Settings.IconColor or accent
	local washColor = Settings.GradientColor or theme[WASH_KEY[ntype]] or accent

	-- Height is set by syncHeight rather than AutomaticSize, which the wash would inflate.
	local root = new("CanvasGroup", {
		Name = UUID.Generate("Toast"),
		ZIndex = 999,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		BackgroundColor3 = theme.NotificationBackgroundColor or Color3.fromRGB(16, 16, 17),
		BackgroundTransparency = theme.NotificationBackgroundTransparency or 0.1,
		Size = UDim2.fromOffset(TOAST_WIDTH, TOAST_MIN_HEIGHT),
		BorderColor3 = Color3.fromRGB(41, 41, 41),
		LayoutOrder = 2,
		Parent = container,
	})
	self.Root = root

	local rootCorner = new("UICorner", { Parent = root, CornerRadius = UDim.new(0, CARD_CORNER) })
	self._corners = { rootCorner }

	local shellGradient = new("UIGradient", { Parent = root })
	stampGlassGradient(shellGradient, root.BackgroundColor3)
	self._shellGradient = shellGradient

	local shadow = new("UIShadow", {
		Parent = root,
		Color = theme.NotificationShadowColor or theme.PopupShadowColor or Color3.new(0, 0, 0),
		Transparency = shadowRestTransparency(theme),
		BlurRadius = UDim.new(0, SHADOW_BLUR),
		Offset = UDim2.fromOffset(0, SHADOW_OFFSET_Y),
	})
	shadow:SetAttribute(UUID.Static("PageFadeBase"), shadow.Transparency)
	self._shadow = shadow

	local auraCorner = new("UICorner", { Parent = nil, CornerRadius = UDim.new(0, CARD_CORNER) })
	table.insert(self._corners, auraCorner)
	local aura = new("Frame", {
		Name = UUID.Static("Aura"),
		BorderSizePixel = 0,
		BackgroundColor3 = washColor,
		BackgroundTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 0),
		ZIndex = 1,
		Parent = root,
	})
	auraCorner.Parent = aura
	new("UIGradient", {
		Parent = aura,
		Rotation = 35,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.78),
			NumberSequenceKeypoint.new(0.25, 0.94),
			NumberSequenceKeypoint.new(0.55, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	self._aura = aura

	if Settings.ShowBackground then
		local backgroundImage = Settings.BackgroundImage
		if type(backgroundImage) ~= "string" or backgroundImage == "" then
			backgroundImage = nil
		end
		local bg = new("ImageLabel", {
			Name = UUID.Static("Background"),
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			ImageTransparency = 0.5,
			Image = backgroundImage or "",
			ImageColor3 = Color3.fromRGB(255, 255, 255),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromScale(0.5, 0.5),
			ZIndex = 0,
			Parent = root,
		})
		if backgroundImage == nil then
			WallpaperManager.ApplyThumb(bg, theme, "Base")
		end
		local bgCorner = new("UICorner", { Parent = bg, CornerRadius = UDim.new(0, CARD_CORNER) })
		table.insert(self._corners, bgCorner)
		self._background = bg
		self._backgroundOverride = backgroundImage
		new("UIGradient", {
			Parent = bg,
			Rotation = 180,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0.000, 0),
				NumberSequenceKeypoint.new(0.134, 0.3),
				NumberSequenceKeypoint.new(0.242, 0.53125),
				NumberSequenceKeypoint.new(0.371, 0.69375),
				NumberSequenceKeypoint.new(0.484, 0.80625),
				NumberSequenceKeypoint.new(0.590, 0.91875),
				NumberSequenceKeypoint.new(0.681, 0.975),
				NumberSequenceKeypoint.new(1.000, 1),
			}),
		})
	end

	self._shellFade = captureFade(root)

	local content = new("CanvasGroup", {
		Name = UUID.Static("Content"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(TOAST_WIDTH, TOAST_MIN_HEIGHT),
		ZIndex = 2,
		Parent = root,
	})
	self._content = content

	local row = new("Frame", {
		Name = UUID.Static("Row"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(CARD_PAD_X + DISMISS_GUTTER), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(CARD_PAD_X, ROW_TOP_INSET),
		ZIndex = 2,
		Parent = content,
	})
	new("UIListLayout", {
		Parent = row,
		Padding = UDim.new(0, TILE_GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
	})
	new("UIPadding", { Parent = row, PaddingBottom = UDim.new(0, ROW_TOP_INSET) })

	local tile = new("Frame", {
		Name = UUID.Static("Tile"),
		BorderSizePixel = 0,
		BackgroundColor3 = darkTint(iconColor),
		Size = UDim2.fromOffset(TILE_SIZE, TILE_SIZE),
		LayoutOrder = 1,
		ZIndex = 2,
		Parent = row,
	})
	new("UICorner", { Parent = tile, CornerRadius = UDim.new(0, TILE_CORNER) })
	new("UIGradient", {
		Parent = tile,
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.new(0.82, 0.82, 0.82)),
		}),
	})

	local glyphIcon = Settings.Icon
	if type(glyphIcon) ~= "string" or glyphIcon == "" then
		glyphIcon = DEFAULT_ICON[ntype] or DEFAULT_ICON.Alert
	end
	local glyph = new("ImageLabel", {
		Name = UUID.Static("Glyph"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(20, 20),
		ScaleType = Enum.ScaleType.Fit,
		ImageColor3 = iconColor,
		Image = glyphIcon,
		ZIndex = 3,
		Parent = tile,
	})

	local col = new("Frame", {
		Name = UUID.Static("Column"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(TILE_SIZE + TILE_GAP), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		ZIndex = 2,
		Parent = row,
	})
	new("UIListLayout", {
		Parent = col,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	local header = new("TextLabel", {
		Name = UUID.Static("Header"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTransparency = theme.NotificationHeaderTransparency or 0.3,
		TextColor3 = theme.NotificationHeaderColor or Color3.fromRGB(255, 255, 255),
		FontFace = Constants.Font(Enum.FontWeight.Bold),
		Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
		LayoutOrder = 1,
		ZIndex = 2,
		Text = title,
		Parent = col,
	})
	local desc = new("TextLabel", {
		Name = UUID.Static("Description"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		TextWrapped = true,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextTransparency = theme.NotificationTextTransparency or 0.5,
		TextColor3 = theme.NotificationTextColor or Color3.fromRGB(255, 255, 255),
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		ZIndex = 2,
		Text = description,
		Parent = col,
	})

	local actions = Settings.Actions or {}
	self._actions = {}
	if #actions > 0 then
		local holder = new("Frame", {
			Name = UUID.Static("InterractionHolder"),
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, ACTION_HEIGHT),
			LayoutOrder = 4,
			ZIndex = 3,
			Parent = col,
		})
		new("UIListLayout", {
			Parent = holder,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = Enum.FillDirection.Horizontal,
		})
		new("UIPadding", { Parent = holder, PaddingTop = UDim.new(0, 5) })
		local baseBg = theme.NotificationActionButtonColor or Color3.fromRGB(81, 81, 81)
		local restTransparency = actionRestTransparency(theme)
		for i = 1, math.min(#actions, MAX_ACTIONS) do
			local action = actions[i]
			local btn = new("TextButton", {
				Name = UUID.Generate("ToastAction"),
				BorderSizePixel = 0,
				AutoButtonColor = false,
				TextSize = 12,
				TextColor3 = theme.NotificationActionButtonTextColor or Color3.fromRGB(255, 255, 255),
				BackgroundColor3 = baseBg,
				BackgroundTransparency = restTransparency,
				FontFace = Constants.Font(Enum.FontWeight.Medium),
				Size = UDim2.fromOffset(ACTION_WIDTH, ACTION_HEIGHT),
				Text = action.Text or "Click",
				LayoutOrder = i,
				ZIndex = 4,
				Parent = holder,
			})
			btn:SetAttribute(UUID.Static("ToastBaseBackground"), baseBg)
			btn:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), restTransparency)
			btn:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), 0)
			new("UICorner", { Parent = btn, CornerRadius = UDim.new(0, 4) })

			local btnScale = new("UIScale", { Parent = btn, Scale = 1 })

			local btnShadow = new("UIShadow", {
				Color = accent,
				Transparency = 1,
				BlurRadius = UDim.new(0, 12),
				Parent = btn,
			})

			local btnFlash = new("Frame", {
				Name = UUID.Static("ToastActionFlash"),
				BorderSizePixel = 0,
				BackgroundColor3 = theme.PrimaryColor or accent,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 5,
				Parent = btn,
			})
			new("UICorner", { Parent = btnFlash, CornerRadius = UDim.new(0, 4) })

			local entry = {
				button = btn,
				scale = btnScale,
				shadow = btnShadow,
				flash = btnFlash,
				hovered = false,
				bounceToken = 0,
			}
			btn.MouseEnter:Connect(function()
				entry.hovered = true
				btn:SetAttribute(UUID.Static("ToastHovered"), true)
				local live = self._theme or theme
				Tween.CancelProperty(btn, "BackgroundTransparency")
				Tween.Play(btn, "Smooth", {
					BackgroundTransparency = actionHoverTransparency(live),
				})
			end)
			btn.MouseLeave:Connect(function()
				entry.hovered = false
				btn:SetAttribute(UUID.Static("ToastHovered"), false)
				local live = self._theme or theme
				Tween.CancelProperty(btn, "BackgroundTransparency")
				Tween.Play(btn, "Smooth", {
					BackgroundTransparency = actionRestTransparency(live),
				})
			end)
			btn.MouseButton1Click:Connect(function()
				if self._closing or self._destroyed then
					return
				end
				entry.bounceToken += 1
				local token = entry.bounceToken
				Tween.Play(btnScale, "PressIn", { Scale = 0.96 })
				task.delay(0.08, function()
					if entry.bounceToken ~= token or not btn.Parent then
						return
					end
					Tween.Play(btnScale, "PressOut", { Scale = 1 })
				end)
				Tween.CancelProperty(btnFlash, "BackgroundTransparency")
				Tween.Play(btnFlash, "Click", { BackgroundTransparency = 0.15 })
				task.delay(0.12, function()
					if not btnFlash.Parent then
						return
					end
					Tween.Play(btnFlash, "Release", { BackgroundTransparency = 1 })
				end)
				if action.Callback then
					action.Callback(self)
				end
				task.delay(0.15, function()
					if self._destroyed or self._closing then
						return
					end
					self:Close()
				end)
			end)

			table.insert(self._actions, entry)
		end
	end

	local dismiss = new("ImageButton", {
		Name = UUID.Static("DismissButton"),
		BorderSizePixel = 0,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Image = "",
		Size = UDim2.fromOffset(DISMISS_SIZE, DISMISS_SIZE),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		ZIndex = 4,
		Parent = content,
	})
	new("UICorner", { Parent = dismiss, CornerRadius = UDim.new(1, 0) })
	local dismissIcon = new("ImageLabel", {
		Name = UUID.Static("DismissGlyph"),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Image = CLOSE_ICON,
		ImageColor3 = theme.NotificationDismissColor or Color3.fromRGB(255, 255, 255),
		ImageTransparency = 0.5,
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 5,
		Parent = dismiss,
	})

	local function dismissTween(prop, dur)
		Tween.Play(dismiss, TweenInfo.new(dur or 0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), prop)
	end
	dismiss.MouseEnter:Connect(function()
		dismissTween({ BackgroundTransparency = 0.84 })
		Tween.Play(dismissIcon, "Fast", { ImageTransparency = 0 })
	end)
	dismiss.MouseLeave:Connect(function()
		dismissTween({ BackgroundTransparency = 1 })
		Tween.Play(dismissIcon, "Fast", { ImageTransparency = 0.5 })
	end)
	dismiss.MouseButton1Down:Connect(function()
		dismissTween({ Size = UDim2.fromOffset(DISMISS_SIZE - 2, DISMISS_SIZE - 2) }, 0.08)
	end)
	dismiss.MouseButton1Up:Connect(function()
		dismissTween({ Size = UDim2.fromOffset(DISMISS_SIZE, DISMISS_SIZE) }, 0.08)
	end)
	dismiss.MouseButton1Click:Connect(function()
		self:Close()
	end)

	local track = new("Frame", {
		Name = UUID.Static("ProgressTrack"),
		BorderSizePixel = 0,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.9,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, TEXT_X, 1, -10),
		Size = UDim2.new(1, -(TEXT_X + CARD_PAD_X), 0, 4),
		ZIndex = 3,
		Parent = content,
	})
	new("UICorner", { Parent = track, CornerRadius = UDim.new(1, 0) })
	local fill = new("Frame", {
		Name = UUID.Static("ProgressFill"),
		BorderSizePixel = 0,
		BackgroundColor3 = accent,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = track,
	})
	new("UICorner", { Parent = fill, CornerRadius = UDim.new(1, 0) })
	local fillGradient = new("UIGradient", {
		Color = ColorSequence.new(accent, theme.PrimaryColor or accent),
		Rotation = 20,
		Parent = fill,
	})
	self._fill = fill
	self._fillGradient = fillGradient

	self._contentFade = captureFade(content)

	self._shown = false
	self._closing = false
	self._destroyed = false

	self._type = ntype
	self._accent = accent
	self._iconOverride = Settings.IconColor
	self._washOverride = Settings.GradientColor
	self._header = header
	self._icon = glyph
	self._tile = tile
	self._desc = desc
	self._dismiss = dismissIcon
	self._dismissButton = dismiss
	self._row = row

	-- Hovering anywhere on the card pauses the countdown.
	root.MouseEnter:Connect(function()
		self._hovered = true
	end)
	root.MouseLeave:Connect(function()
		self._hovered = false
	end)

	self:_syncHeight()
	-- Row height is layout-driven; read it in the measure phase before writing the shell.
	row:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if not root.Parent then
			return
		end
		LayoutBatch.Enqueue(self, function()
			if not root.Parent then
				return nil
			end
			return self:_measureHeight()
		end, function(height)
			if root.Parent then
				self:_applyHeight(height)
			end
		end)
	end)

	return self
end

function Notification:ApplyTheme(themeInput)
	if not self.Root or self._destroyed then
		return
	end
	local theme = ThemeManager.GetTheme(themeInput)
	self._theme = theme

	if self._openTweening and not self._closing then
		self._openTweening = false
		self.Root.GroupTransparency = 0
		for _, t in ipairs(self._shellFade) do
			t[1][t[2]] = t[3]
		end
		for _, corner in ipairs(self._corners) do
			corner.CornerRadius = UDim.new(0, CARD_CORNER)
		end
		if self._bodyShown then
			self._content.GroupTransparency = 0
			for _, t in ipairs(self._contentFade) do
				t[1][t[2]] = t[3]
			end
		end
		self:_syncHeight()
	end

	local accent = theme[ACCENT_KEY[self._type]] or FALLBACK_ACCENT[self._type] or self._accent
	self._accent = accent
	local iconColor = self._iconOverride or accent
	local washColor = self._washOverride or theme[WASH_KEY[self._type]] or accent

	local rootColor = theme.NotificationBackgroundColor or self.Root.BackgroundColor3
	self.Root.BackgroundColor3 = rootColor
	self.Root.BackgroundTransparency = theme.NotificationBackgroundTransparency or self.Root.BackgroundTransparency
	if self._shellGradient then
		stampGlassGradient(self._shellGradient, rootColor)
	end

	self._shadow.Color = theme.NotificationShadowColor or theme.PopupShadowColor or Color3.new(0, 0, 0)
	local shadowRest = shadowRestTransparency(theme)
	for _, t in ipairs(self._shellFade) do
		if t[1] == self._shadow then
			t[3] = shadowRest
		end
	end
	if not self._openTweening and not self._closing then
		self._shadow.Transparency = shadowRest
	end
	if self._aura then
		self._aura.BackgroundColor3 = washColor
	end

	if self._background then
		if self._backgroundOverride ~= nil then
			self._background.Image = self._backgroundOverride
		else
			WallpaperManager.ApplyThumb(self._background, theme, "Base")
		end
		self._background.Visible = (self._backgroundOverride ~= nil) or theme.WallpaperEnabled ~= false
	end

	if self._header then
		if theme.NotificationHeaderColor then
			self._header.TextColor3 = theme.NotificationHeaderColor
		end
		if theme.NotificationHeaderTransparency then
			self._header.TextTransparency = theme.NotificationHeaderTransparency
		end
	end

	if self._tile then
		self._tile.BackgroundColor3 = darkTint(iconColor)
	end
	if self._icon then
		self._icon.ImageColor3 = iconColor
	end
	if self._fill then
		self._fill.BackgroundColor3 = accent
	end
	if self._fillGradient then
		self._fillGradient.Color = ColorSequence.new(accent, theme.PrimaryColor or accent)
	end

	if self._desc then
		if theme.NotificationTextColor then
			self._desc.TextColor3 = theme.NotificationTextColor
		end
		if theme.NotificationTextTransparency then
			self._desc.TextTransparency = theme.NotificationTextTransparency
		end
	end

	local baseBg = theme.NotificationActionButtonColor or Color3.fromRGB(81, 81, 81)
	local buttonText = theme.NotificationActionButtonTextColor or Color3.fromRGB(255, 255, 255)
	local buttonFlash = theme.PrimaryColor or accent
	local restTransparency = actionRestTransparency(theme)
	local hoverTransparency = actionHoverTransparency(theme)
	for _, entry in ipairs(self._actions) do
		local button = entry.button
		entry.bounceToken += 1
		button:SetAttribute(UUID.Static("ToastBaseBackground"), baseBg)
		button:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), restTransparency)
		button:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), 0)
		button.BackgroundColor3 = baseBg
		Tween.CancelProperty(button, "BackgroundTransparency")
		button.BackgroundTransparency = entry.hovered and hoverTransparency or restTransparency
		button.TextColor3 = buttonText
		button.TextTransparency = 0
		Tween.CancelAll(entry.scale)
		entry.scale.Scale = 1
		Tween.CancelProperty(entry.flash, "BackgroundTransparency")
		entry.flash.BackgroundColor3 = buttonFlash
		entry.flash.BackgroundTransparency = 1
		if entry.shadow then
			entry.shadow.Color = accent
		end
	end

	if self._dismiss then
		self._dismiss.ImageColor3 = theme.NotificationDismissColor or self._dismiss.ImageColor3
	end
end

function Notification:_runTimer()
	task.spawn(function()
		local left = self.Duration
		while left > 0 and not self._closing and not self._destroyed do
			local dt = task.wait()
			if self._destroyed or self._closing then
				break
			end
			if not self._hovered then
				left = left - dt
			end
			if self._fill and self._fill.Parent then
				self._fill.Size = UDim2.fromScale(math.clamp(left / self.Duration, 0, 1), 1)
			end
		end
		if not self._closing and not self._destroyed and self.Root and self.Root.Parent then
			self:Close()
		end
	end)
end

function Notification:Show()
	if self._shown then
		return self
	end
	self._shown = true
	Sound.Play("Notification")

	local root = self.Root
	if not root then
		return self
	end

	self._openTweening = true
	local full = root.Size
	root.Size = UDim2.fromOffset(math.min(full.X.Offset, OPEN_W), OPEN_H)
	for _, corner in ipairs(self._corners) do
		corner.CornerRadius = UDim.new(0, 0)
	end
	root.GroupTransparency = 1
	setAll(self._shellFade, 1)
	self._content.GroupTransparency = 1
	setAll(self._contentFade, 1)

	Tween.Play(root, TweenInfo.new(OPEN_GROW, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = full })
	for _, corner in ipairs(self._corners) do
		Tween.Play(
			corner,
			TweenInfo.new(OPEN_CORNER_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ CornerRadius = UDim.new(0, CARD_CORNER) }
		)
	end
	Tween.Play(
		root,
		TweenInfo.new(OPEN_SHELL_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ GroupTransparency = 0 }
	)
	tweenAll(self._shellFade, nil, OPEN_SHELL_TIME)

	task.delay(BODY_DELAY, function()
		if self._destroyed or not self._content or self._closing then
			return
		end
		self._bodyShown = true
		Tween.Play(
			self._content,
			TweenInfo.new(BODY_FADE_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ GroupTransparency = 0 }
		)
		tweenAll(self._contentFade, nil, BODY_FADE_TIME)
	end)

	task.delay(OPEN_GROW, function()
		if self._destroyed or self._closing or not self.Root then
			return
		end
		self._openTweening = false
		self:_syncHeight()
	end)

	self:_runTimer()
	return self
end

function Notification:Close()
	if self._closing then
		return
	end
	self._closing = true
	local root = self.Root
	if not root then
		return
	end

	Tween.Play(
		self._content,
		TweenInfo.new(CLOSE_BODY_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ GroupTransparency = 1 }
	)
	tweenAll(self._contentFade, 1, CLOSE_BODY_TIME)
	Tween.Play(
		root,
		TweenInfo.new(CLOSE_GROW_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
		{ Size = UDim2.fromOffset(CLOSE_W, CLOSE_H) }
	)
	for _, corner in ipairs(self._corners) do
		Tween.Play(
			corner,
			TweenInfo.new(CLOSE_CORNER_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
			{ CornerRadius = UDim.new(0, CLOSE_RADIUS) }
		)
	end
	Tween.Play(
		root,
		TweenInfo.new(CLOSE_SHELL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, CLOSE_SHELL_DELAY),
		{ GroupTransparency = 1 }
	)
	tweenAll(self._shellFade, 1, CLOSE_SHELL_TIME)
	task.delay(CLOSE_DESTROY_DELAY, function()
		if self._destroyed then
			return
		end
		local closingRoot = self.Root
		self.Root = nil
		if closingRoot then
			closingRoot:Destroy()
		end
	end)
end

function Notification:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._closing = true
	for _, entry in ipairs(self._actions or {}) do
		entry.bounceToken += 1
		if entry.scale then
			Tween.CancelAll(entry.scale)
			entry.scale.Scale = 1
		end
		if entry.flash then
			Tween.CancelProperty(entry.flash, "BackgroundTransparency")
			entry.flash.BackgroundTransparency = 1
		end
		if entry.button then
			Tween.CancelProperty(entry.button, "BackgroundTransparency")
		end
	end
	local root = self.Root
	self.Root = nil
	if root then
		Tween.CancelAll(root)
		Tween.CancelAllUnder(root)
		root:Destroy()
	end
end

return Notification
