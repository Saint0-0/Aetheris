--[[
	Aetheris/Popups/UINotification.luau

	Modal confirm/cancel dialog. Descriptions and title colors support RichText.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Tween = require("../Utils/Tween")
local Sound = require("../Utils/Sound")
local Constants = require("../Constants")
local Icons = require("../Assets/Icons")
local Locale = require("../Utils/Locale")
local UUID = require("../Utils/UUID")
local PopupSurface = require("../Utils/PopupSurface")
local UserInputService = game:GetService("UserInputService")
local UINotification = {}
UINotification.__index = UINotification

local CORNER_SHELL = 20
local CONTENT_PAD = 20
local HEADER_HEIGHT = 42
local TILE_SIZE = 40
local BUTTON_HEIGHT = 36
local BUTTON_WIDTH = 112
local SECTION_GAP = 12
local SHADOW_BLUR = 40
local SHADOW_OFFSET_Y = 12
local SHADOW_REST = 0.28
local CONFIRM_BLUR_REST = 22
local CONFIRM_BLUR_HOVER = 32
local CONFIRM_GLOW_REST = 0.84
local CONFIRM_GLOW_HOVER = 0.32
local CANCEL_BG_REST = 0.25
local CANCEL_BG_HOVER = 0.1
local FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
local FALLBACK_TEXT = Color3.fromRGB(255, 255, 255)
local FALLBACK_NEUTRAL = Color3.fromRGB(46, 46, 46)
local FALLBACK_ACCENT = Color3.fromRGB(96, 165, 250)
local FALLBACK_PRIMARY = Color3.fromRGB(13, 44, 177)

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

local function themeAccent(theme)
	return (theme and (theme.AccentColor or theme.PrimaryColor)) or FALLBACK_ACCENT
end

local function themePrimary(theme)
	return (theme and (theme.PrimaryColor or theme.AccentColor)) or FALLBACK_PRIMARY
end

local function titleTransparency(theme)
	return math.clamp(((theme and theme.PopupTextTransparency) or 0.2) * 0.5, 0.02, 0.25)
end

local function descTransparency(theme)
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

local function colorToString(color)
	-- RichText accepts hex or named colours, not rgb().
	if typeof(color) == "string" then
		return color
	elseif typeof(color) == "Color3" then
		return string.format(
			"#%02X%02X%02X",
			math.round(color.R * 255),
			math.round(color.G * 255),
			math.round(color.B * 255)
		)
	end
	return "#FFFFFF"
end

function UINotification.new(parent, Settings)
	if type(Settings) ~= "table" then
		warn("[UINotification] Settings is not a table, defaulting to empty table")
		Settings = {}
	end
	local self = setmetatable({}, UINotification)
	local theme = Settings.Theme
	local base = themeBase(theme)
	local text = themeText(theme)
	local accent = themeAccent(theme)
	local primary = themePrimary(theme)
	local neutral = (theme and theme.PopupNeutralColor) or FALLBACK_NEUTRAL
	local title = Locale.resolve(Settings.Title or "Notification")
	local description = Settings.Description or ""
	local titleColor = Settings.TitleColor or text
	local confirmText = Locale.resolve(Settings.ConfirmText or "Confirm")
	local cancelText = Locale.resolve(Settings.CancelText or "Cancel")
	local onConfirm = Settings.OnConfirm or function() end
	local onCancel = Settings.OnCancel or function() end
	self.IsOpen = false
	self._resolved = false
	self._activeTheme = theme
	self._closeToken = 0
	self._destroyed = false

	local popup = Instance.new("CanvasGroup")
	popup.Name = UUID.Generate("NotificationPopup")
	popup.BorderSizePixel = 0
	popup.GroupTransparency = 1
	popup.BackgroundColor3 = base
	popup.BackgroundTransparency = (theme and theme.PopupBackgroundTransparency) or 0.07
	PopupSurface.FitShell(popup)
	popup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	popup.Visible = false
	popup.ZIndex = 11
	popup.Parent = parent
	local shellGradient = Instance.new("UIGradient")
	stampGlassGradient(shellGradient, theme)
	shellGradient.Parent = popup
	local shadow = Instance.new("UIShadow")
	shadow.BlurRadius = UDim.new(0, SHADOW_BLUR)
	shadow.Offset = UDim2.fromOffset(0, SHADOW_OFFSET_Y)
	shadow.Transparency = 1
	shadow.Color = (theme and theme.NotificationShadowColor)
		or (theme and theme.PopupShadowColor)
		or Color3.new(0, 0, 0)
	shadow.Parent = popup
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, CORNER_SHELL)
	corner.Parent = popup

	local aura = Instance.new("Frame")
	aura.Name = UUID.Static("Aura")
	aura.BorderSizePixel = 0
	aura.BackgroundColor3 = accent
	aura.BackgroundTransparency = 0
	aura.Size = UDim2.fromScale(1, 1)
	aura.Position = UDim2.fromOffset(0, 0)
	aura.ZIndex = 12
	aura.Parent = popup
	local auraCorner = Instance.new("UICorner")
	auraCorner.CornerRadius = UDim.new(0, CORNER_SHELL)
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
	content.Name = UUID.Static("Content")
	content.BorderSizePixel = 0
	content.BackgroundTransparency = 1
	content.Position = UDim2.fromOffset(CONTENT_PAD, CONTENT_PAD)
	content.Size = UDim2.new(1, -CONTENT_PAD * 2, 0, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.ZIndex = 13
	content.Parent = popup
	local contentPadding = Instance.new("UIPadding")
	contentPadding.PaddingBottom = UDim.new(0, CONTENT_PAD)
	contentPadding.Parent = content
	local contentLayout = Instance.new("UIListLayout")
	contentLayout.FillDirection = Enum.FillDirection.Vertical
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	contentLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	contentLayout.Padding = UDim.new(0, SECTION_GAP)
	contentLayout.Parent = content

	local headerRow = Instance.new("Frame")
	headerRow.Name = UUID.Static("HeaderRow")
	headerRow.BorderSizePixel = 0
	headerRow.BackgroundTransparency = 1
	headerRow.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT)
	headerRow.LayoutOrder = 1
	headerRow.ZIndex = 14
	headerRow.Parent = content
	local headTile = Instance.new("Frame")
	headTile.Name = UUID.Static("HeaderTile")
	headTile.BorderSizePixel = 0
	headTile.AnchorPoint = Vector2.new(0, 0.5)
	headTile.Position = UDim2.fromScale(0, 0.5)
	headTile.Size = UDim2.fromOffset(TILE_SIZE, TILE_SIZE)
	headTile.ZIndex = 14
	headTile.Parent = headerRow
	local headTileCorner = Instance.new("UICorner")
	headTileCorner.CornerRadius = UDim.new(1, 0)
	headTileCorner.Parent = headTile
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
	headGlyph.Size = UDim2.fromOffset(18, 18)
	headGlyph.Image = Icons.bell or Icons.info
	headGlyph.ZIndex = 15
	headGlyph.Parent = headTile
	stampHeaderTile(headTile, headGlyph, theme)
	local header = Instance.new("TextLabel")
	header.Name = UUID.Static("Header")
	header.BorderSizePixel = 0
	header.BackgroundTransparency = 1
	header.TextSize = 16
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextYAlignment = Enum.TextYAlignment.Center
	header.TextTruncate = Enum.TextTruncate.AtEnd
	header.TextTransparency = titleTransparency(theme)
	header.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	header.RichText = true
	header.TextColor3 = text
	header.Position = UDim2.fromOffset(TILE_SIZE + 12, 0)
	header.Size = UDim2.new(1, -(TILE_SIZE + 12), 1, 0)
	header.ZIndex = 15
	header.Parent = headerRow
	header.Text = string.format('<font color="%s">%s</font>', colorToString(titleColor), title)

	local notifText = Instance.new("TextLabel")
	notifText.Name = UUID.Static("NotificationText")
	notifText.TextWrapped = true
	notifText.BorderSizePixel = 0
	notifText.TextSize = 13
	notifText.TextTransparency = descTransparency(theme)
	notifText.BackgroundTransparency = 1
	notifText.FontFace = Constants.Font(Enum.FontWeight.Medium)
	notifText.TextColor3 = text
	notifText.RichText = true
	notifText.TextXAlignment = Enum.TextXAlignment.Left
	notifText.TextYAlignment = Enum.TextYAlignment.Top
	notifText.Size = UDim2.fromScale(1, 0)
	notifText.AutomaticSize = Enum.AutomaticSize.Y
	notifText.Text = description
	notifText.LayoutOrder = 2
	notifText.ZIndex = 14
	notifText.Parent = content

	local interactions = Instance.new("Frame")
	interactions.Name = UUID.Static("Interactions")
	interactions.BorderSizePixel = 0
	interactions.BackgroundTransparency = 1
	interactions.Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT)
	interactions.LayoutOrder = 4
	interactions.ZIndex = 14
	interactions.Parent = content
	local interactionsLayout = Instance.new("UIListLayout")
	interactionsLayout.FillDirection = Enum.FillDirection.Horizontal
	interactionsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	interactionsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	interactionsLayout.Padding = UDim.new(0, 8)
	interactionsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	interactionsLayout.Parent = interactions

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
	confirmBtn.Text = confirmText
	confirmBtn.TextTruncate = Enum.TextTruncate.AtEnd
	confirmBtn.LayoutOrder = 2
	confirmBtn.ZIndex = 15
	confirmBtn.Parent = interactions
	local confirmCorner = Instance.new("UICorner")
	confirmCorner.CornerRadius = UDim.new(0, math.floor(BUTTON_HEIGHT / 2))
	confirmCorner.Parent = confirmBtn
	local confirmSheen = Instance.new("UIGradient")
	confirmSheen.Rotation = 90
	confirmSheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(0.86, 0.86, 0.86)),
	})
	confirmSheen.Parent = confirmBtn
	local confirmShadow = Instance.new("UIShadow")
	confirmShadow.BlurRadius = UDim.new(0, CONFIRM_BLUR_REST)
	confirmShadow.Offset = UDim2.fromOffset(0, 4)
	confirmShadow.Color = primary
	confirmShadow.Transparency = 1
	confirmShadow.Parent = confirmBtn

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
	cancelBtn.Text = cancelText
	cancelBtn.TextTruncate = Enum.TextTruncate.AtEnd
	cancelBtn.LayoutOrder = 1
	cancelBtn.ZIndex = 15
	cancelBtn.Parent = interactions
	local cancelCorner = Instance.new("UICorner")
	cancelCorner.CornerRadius = UDim.new(0, math.floor(BUTTON_HEIGHT / 2))
	cancelCorner.Parent = cancelBtn
	local cancelShadow = Instance.new("UIShadow")
	cancelShadow.BlurRadius = UDim.new(0, 18)
	cancelShadow.Color = neutral
	cancelShadow.Transparency = 1
	cancelShadow.Parent = cancelBtn

	self.Popup = popup
	self.Shadow = shadow
	self._popupTransparency = (theme and theme.PopupBackgroundTransparency) or 0.07
	self._shellGradient = shellGradient
	self._aura = aura
	self._headTile = headTile
	self._headGlyph = headGlyph
	self.ConfirmShadow = confirmShadow
	self.CancelShadow = cancelShadow
	self.Header = header
	self.NotifText = notifText
	self.Interactions = interactions
	self.ConfirmBtn = confirmBtn
	self.CancelBtn = cancelBtn
	self.OnConfirm = onConfirm
	self.OnCancel = onCancel
	self.Settings = Settings
	-- A caller-supplied TitleColor survives ApplyTheme.
	self._title = title
	self._customTitleColor = Settings.TitleColor ~= nil
	self._Confirm = function(_self)
		if self._resolved or self._destroyed then
			return
		end
		self._resolved = true
		self:Close()
		task.spawn(function()
			self.OnConfirm()
		end)
	end
	self._Cancel = function(_self)
		if self._resolved or self._destroyed then
			return
		end
		self._resolved = true
		self:Close()
		task.spawn(function()
			self.OnCancel()
		end)
	end
	confirmBtn.MouseButton1Click:Connect(function()
		self:_Confirm()
	end)
	cancelBtn.MouseButton1Click:Connect(function()
		self:_Cancel()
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
		Tween.Play(cancelBtn, "Fast", {
			BackgroundTransparency = CANCEL_BG_HOVER,
			TextTransparency = titleTransparency(self._activeTheme),
		})
	end)
	cancelBtn.MouseLeave:Connect(function()
		Tween.Play(cancelBtn, "Fast", {
			BackgroundTransparency = CANCEL_BG_REST,
			TextTransparency = cancelTextTransparency(self._activeTheme),
		})
	end)
	return self
end
function UINotification:_connectOutsideClick()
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
			self:_Cancel()
		end
	end)
end
function UINotification:_disconnectOutsideClick()
	if self._outsideConn then
		self._outsideConn:Disconnect()
		self._outsideConn = nil
	end
end
-- Cross-popup dismissal is treated as a click-off, so Cancel runs.
function UINotification:Dismiss()
	self:_Cancel()
end
function UINotification:Open()
	if self.IsOpen or self._destroyed or not self.Popup then
		return
	end
	self.IsOpen = true
	self._resolved = false
	self._closeToken += 1
	Sound.Play("Notification")
	local t = self._activeTheme
	self.Header.TextTransparency = titleTransparency(t)
	self.NotifText.TextTransparency = descTransparency(t)
	self.CancelBtn.BackgroundTransparency = CANCEL_BG_REST
	self.CancelBtn.TextTransparency = cancelTextTransparency(t)
	self.ConfirmBtn.TextTransparency = 0
	self.CancelShadow.Transparency = 1
	self.Popup.Visible = true
	self.Popup.GroupTransparency = 1
	self.Shadow.Transparency = 1
	self.ConfirmShadow.Transparency = 1
	self:_connectOutsideClick()
	PopupSurface.ChromeIn(self.Popup)
	Tween.Play(self.Popup, "Fast", { GroupTransparency = 0 })
	Tween.Play(self.Shadow, "Fast", { Transparency = SHADOW_REST })
	Tween.Play(self.ConfirmShadow, "Fast", {
		BlurRadius = UDim.new(0, CONFIRM_BLUR_REST),
		Transparency = CONFIRM_GLOW_REST,
	})
end
function UINotification:Close()
	if not self.IsOpen or self._destroyed then
		return
	end
	self.IsOpen = false
	self._closeToken += 1
	local token = self._closeToken
	PopupSurface.ChromeOut(self.Popup)
	Tween.Play(self.Popup, "Fast", { GroupTransparency = 1 })
	Tween.Play(self.Shadow, "Fast", { Transparency = 1 })
	Tween.Play(self.ConfirmShadow, "Fast", {
		BlurRadius = UDim.new(0, CONFIRM_BLUR_REST),
		Transparency = 1,
	})
	Tween.Play(self.CancelShadow, "Fast", { Transparency = 1 })
	self:_disconnectOutsideClick()
	task.delay(0.35, function()
		if self._destroyed or token ~= self._closeToken or self.IsOpen or not self.Popup then
			return
		end
		self.Popup.Visible = false
	end)
end
function UINotification:SetContent(Settings)
	if type(Settings) ~= "table" then
		warn("[UINotification:SetContent] Settings is not a table, defaulting to empty table")
		Settings = {}
	end
	local theme = self._activeTheme
	local title = Locale.resolve(Settings.Title or "Notification")
	local description = Settings.Description or ""
	local titleColor = Settings.TitleColor or themeText(theme)
	local confirmText = Locale.resolve(Settings.ConfirmText or "Confirm")
	local cancelText = Locale.resolve(Settings.CancelText or "Cancel")
	self.OnConfirm = Settings.OnConfirm or function() end
	self.OnCancel = Settings.OnCancel or function() end
	self._title = title
	self._customTitleColor = Settings.TitleColor ~= nil
	self.Header.Text = string.format('<font color="%s">%s</font>', colorToString(titleColor), title)
	self.NotifText.Text = description
	self.ConfirmBtn.Text = confirmText
	self.CancelBtn.Text = cancelText
	self._resolved = false
end
function UINotification:SetTitle(title, color)
	self._title = title
	if color ~= nil then
		self._customTitleColor = true
	end
	local titleColor = color or themeText(self._activeTheme) or self.Header.TextColor3
	self.Header.Text = string.format('<font color="%s">%s</font>', colorToString(titleColor), title)
end
function UINotification:SetDescription(desc)
	self.NotifText.Text = desc
end
function UINotification:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._closeToken += 1
	self._resolved = true
	self:_disconnectOutsideClick()
	local popup = self.Popup
	self.Popup = nil
	if popup then
		Tween.CancelAllUnder(popup)
		popup:Destroy()
	end
end
function UINotification:Hide()
	if self._destroyed then
		return
	end
	self._closeToken += 1
	self.IsOpen = false
	self:_disconnectOutsideClick()
	if self.Popup then
		self.Popup.Visible = false
	end
end

function UINotification:ApplyTheme(themeInput)
	local t = ThemeManager.GetTheme(themeInput)
	if not t or not self.Popup then
		return
	end
	self._activeTheme = t
	local base = themeBase(t)
	local text = themeText(t)
	local accent = themeAccent(t)
	local primary = themePrimary(t)
	local neutral = t.PopupNeutralColor or FALLBACK_NEUTRAL
	self.Popup.BackgroundColor3 = base
	self._popupTransparency = t.PopupBackgroundTransparency or 0.07
	self.Popup.BackgroundTransparency = self._popupTransparency
	self.Shadow.Color = t.NotificationShadowColor or t.PopupShadowColor or self.Shadow.Color
	if self._shellGradient then
		stampGlassGradient(self._shellGradient, t)
	end
	if self._aura then
		self._aura.BackgroundColor3 = accent
	end
	if self._headTile and self._headGlyph then
		stampHeaderTile(self._headTile, self._headGlyph, t)
	end
	self.Header.TextColor3 = text
	self.Header.TextTransparency = titleTransparency(t)
	if not self._customTitleColor then
		self.Header.Text =
			string.format('<font color="%s">%s</font>', colorToString(text), self._title or "Notification")
	end
	self.NotifText.TextColor3 = text
	self.NotifText.TextTransparency = descTransparency(t)
	self.Interactions.BackgroundTransparency = 1
	self.ConfirmBtn.BackgroundColor3 = primary
	self.ConfirmBtn.TextColor3 = contrastInk(primary)
	self.ConfirmBtn.TextTransparency = 0
	self.ConfirmShadow.Color = primary
	self.CancelBtn.BackgroundColor3 = neutral
	self.CancelBtn.TextColor3 = text
	self.CancelBtn.BackgroundTransparency = CANCEL_BG_REST
	self.CancelBtn.TextTransparency = cancelTextTransparency(t)
	self.CancelShadow.Color = neutral
end

return UINotification
