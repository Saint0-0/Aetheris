--[[
	Aetheris/Components/CodeView.luau

	Syntax-highlighted code block with line numbers; Editable swaps in a
	multiline TextBox that re-highlights on blur and forwards copies to OnCopy.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)
-- setclipboard is an executor global injected at runtime.

local ThemeManager = require("../Themes/ThemeManager")
local Constants = require("../Constants")
local SyntaxHighlight = require("../Utils/SyntaxHighlight")
local ComponentAPI = require("../Utils/ComponentAPI")
local Lockable = require("../Utils/Lockable")
local Tween = require("../Utils/Tween")
local IconProvider = require("../Utils/IconProvider")
local UUID = require("../Utils/UUID")
local LayoutBatch = require("../Utils/LayoutBatch")
local ScrollBar = require("../Utils/ScrollBar")

local TextService = game:GetService("TextService")

local CodeView = {}
CodeView.__index = CodeView

local defaultHeight = 140
local minHeight = 72
local titleHeight = 24
local padding = 12
local textPadding = 5
local textSize = 13
local lineHeight = 1
local gutterWidth = 36
local codeX = gutterWidth - 4
local relayoutDelay = 0.12
local copyButtonSize = 22
local iconRestTransparency = 0.35
local iconHoverTransparency = 0.1
local iconPressTransparency = 0
local panelShadowBlur = 18
local panelShadowOffsetY = 6
local panelShadowRestTransparency = 0.45

-- A monospaced font keeps line numbers and code columns aligned.
local monoFont = Font.fromEnum(Enum.Font.Code)

local function blend(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, t)
end

local function buildPalette(theme)
	local panel = theme.InputBackgroundColor or theme.ComponentBackgroundColor or Color3.fromRGB(24, 24, 28)
	local luminance = 0.2126 * panel.R + 0.7152 * panel.G + 0.0722 * panel.B
	local dark = luminance < 0.5
	local accent = theme.AccentColor or Color3.fromRGB(120, 140, 255)
	local baseHue = select(1, Color3.toHSV(accent))
	local function hue(offset: number, sat: number, valueDark: number, valueLight: number): Color3
		return Color3.fromHSV((baseHue + offset) % 1, sat, if dark then valueDark else valueLight)
	end
	local secondary = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
	local towardPanel = if dark then 0.15 else 0.35
	return {
		keyword = hue(0.00, 0.55, 0.97, 0.45),
		constant = hue(0.08, 0.50, 0.92, 0.42),
		func = hue(0.16, 0.60, 1.00, 0.48),
		builtin = hue(0.24, 0.45, 0.92, 0.45),
		type = hue(0.34, 0.50, 0.95, 0.45),
		number = hue(0.44, 0.65, 0.97, 0.48),
		string = hue(0.58, 0.50, 0.92, 0.42),
		key = hue(0.66, 0.55, 0.97, 0.47),
		operator = blend(secondary, panel, towardPanel),
		punct = blend(secondary, panel, towardPanel + 0.2),
		comment = blend(secondary, panel, towardPanel + 0.4),
	}
end

local function normalizeLanguage(language: any?): string
	local lang = string.lower(tostring(language or "lua"))
	if lang == "luau" then
		return "lua"
	elseif lang == "js" then
		return "javascript"
	elseif lang == "py" then
		return "python"
	end
	return lang
end

local function splitLines(text: string): { string }
	return string.split(text, "\n")
end

function CodeView.new(parent, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}

	local self = setmetatable({}, CodeView)
	self._theme = theme
	self._parent = parent
	self._name = Settings.Name
	self._text = if type(Settings.Text) == "string" then Settings.Text else tostring(Settings.Text or "")
	self._language = normalizeLanguage(Settings.Language)
	self._editable = Settings.Editable == true
	self._onCopy = Settings.OnCopy
	self._height = math.max(tonumber(Settings.Height) or defaultHeight, minHeight)
	self._editing = false
	self._destroyed = false
	self._relayoutVersion = 0
	self._rows = {}
	self._conns = {}
	self._palette = buildPalette(theme)

	self:_build()
	self:_buildRows()

	local function resetInteraction()
		if self._destroyed then
			return
		end
		self._hoveringCopy = false
		Tween.CancelAll(self._copyIcon)
		Tween.CancelAll(self._copyFlash)
		self._copyIcon.ImageTransparency = iconRestTransparency
		self._copyFlash.BackgroundTransparency = 1
		IconProvider.Apply(self._copyIcon, "clipboard")
		self._copyVersion += 1
	end

	ComponentAPI.Apply(self, {
		Root = function(me)
			return me._main
		end,
		Name = Settings.Name,
		Reset = resetInteraction,
		OnName = function(me, newName)
			me._title.Text = tostring(newName or "")
			me._title.Visible = newName ~= nil and newName ~= ""
		end,
		Methods = {
			ApplyTheme = function(_, newTheme)
				self:_applyTheme(newTheme)
			end,
		},
	})

	return self
end

function CodeView:_build()
	local theme = self._theme

	local main = Instance.new("Frame")
	main.Name = UUID.Generate("CodeView")
	main.BorderSizePixel = 0
	main.BackgroundColor3 = theme.ComponentBackgroundColor or Color3.fromRGB(30, 30, 34)
	main.BackgroundTransparency = theme.ComponentBackgroundTransparency or 0
	main:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), main.BackgroundTransparency)
	main.Size = UDim2.new(1, 0, 0, self._height + titleHeight + padding * 2)
	main.Parent = self._parent
	self._main = main

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = main

	local title = Instance.new("TextLabel")
	title.Name = UUID.Static("Title")
	title.BorderSizePixel = 0
	title.BackgroundTransparency = 1
	title.Text = tostring(self._name or "")
	title.TextSize = 14
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextYAlignment = Enum.TextYAlignment.Center
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	title.TextColor3 = theme.PrimaryTextColor or Color3.fromRGB(255, 255, 255)
	title.TextTransparency = theme.PrimaryTextTransparency or 0.1
	title:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), title.TextTransparency)
	title.Position = UDim2.fromOffset(padding, 7)
	title.Size = UDim2.new(1, -(padding * 2 + copyButtonSize + 8), 0, titleHeight)
	title.Visible = self._name ~= nil and self._name ~= ""
	title.Parent = main
	self._title = title

	local copyBtn = Instance.new("ImageButton")
	copyBtn.Name = UUID.Static("CopyButton")
	copyBtn.AutoButtonColor = false
	copyBtn.BorderSizePixel = 0
	copyBtn.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(20, 20, 22)
	copyBtn.BackgroundTransparency = 0
	copyBtn.Image = ""
	copyBtn.AnchorPoint = Vector2.new(1, 0)
	copyBtn.Position = UDim2.new(1, -padding, 0, 7)
	copyBtn.Size = UDim2.fromOffset(copyButtonSize, copyButtonSize)
	copyBtn.Parent = main
	local copyCorner = Instance.new("UICorner")
	copyCorner.CornerRadius = UDim.new(0, 6)
	copyCorner.Parent = copyBtn

	local copyFlash = Instance.new("Frame")
	copyFlash.Name = UUID.Static("CopyFlash")
	copyFlash.BorderSizePixel = 0
	copyFlash.BackgroundColor3 = theme.PrimaryColor or Color3.fromRGB(120, 140, 255)
	copyFlash.BackgroundTransparency = 1
	copyFlash.Size = UDim2.fromScale(1, 1)
	copyFlash.Parent = copyBtn
	local flashCorner = Instance.new("UICorner")
	flashCorner.CornerRadius = UDim.new(0, 6)
	flashCorner.Parent = copyFlash

	local copyIcon = Instance.new("ImageLabel")
	copyIcon.Name = UUID.Static("CopyIcon")
	copyIcon.BackgroundTransparency = 1
	copyIcon.BorderSizePixel = 0
	copyIcon.Image = IconProvider.Get("clipboard") or ""
	copyIcon.ImageColor3 = theme.AccentColor or Color3.fromRGB(120, 140, 255)
	copyIcon.ImageTransparency = iconRestTransparency
	copyIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	copyIcon.Position = UDim2.fromScale(0.5, 0.5)
	copyIcon.Size = UDim2.fromOffset(13, 13)
	copyIcon.Parent = copyBtn

	self._copyBtn = copyBtn
	self._copyIcon = copyIcon
	self._copyFlash = copyFlash
	self._copyVersion = 0

	copyBtn.MouseEnter:Connect(function()
		if self._destroyed then
			return
		end
		self._hoveringCopy = true
		Tween.Play(copyIcon, "Smooth", { ImageTransparency = iconHoverTransparency })
	end)
	copyBtn.MouseLeave:Connect(function()
		if self._destroyed then
			return
		end
		self._hoveringCopy = false
		Tween.Play(copyIcon, "Smooth", { ImageTransparency = iconRestTransparency })
	end)
	copyBtn.MouseButton1Down:Connect(function()
		if self._destroyed then
			return
		end
		Tween.Play(copyIcon, "Fast", { ImageTransparency = iconPressTransparency })
	end)
	copyBtn.MouseButton1Up:Connect(function()
		if self._destroyed then
			return
		end
		Tween.Play(copyIcon, "Smooth", {
			ImageTransparency = self._hoveringCopy and iconHoverTransparency or iconRestTransparency,
		})
	end)

	table.insert(
		self._conns,
		copyBtn.MouseButton1Click:Connect(function()
			if self._destroyed or not Lockable.CanNotify(self) then
				return
			end
			Tween.CancelAll(copyFlash)
			Tween.Play(copyFlash, "Click", { BackgroundTransparency = 0.15 })
			task.delay(0.12, function()
				if not copyFlash.Parent then
					return
				end
				Tween.Play(copyFlash, "Release", { BackgroundTransparency = 1 })
			end)
			-- A version counter stops rapid clicks from leaving the check icon stuck.
			self._copyVersion += 1
			local version = self._copyVersion
			IconProvider.Apply(copyIcon, "clipboard-check")
			task.delay(0.5, function()
				if self._destroyed or version ~= self._copyVersion then
					return
				end
				IconProvider.Apply(copyIcon, "clipboard")
			end)
			-- Copy still runs without an OnCopy handler.
			local content = self:GetContent()
			if type(setclipboard) == "function" then
				pcall(setclipboard, content)
			end
			if type(self._onCopy) == "function" then
				local ok, err = pcall(self._onCopy, content, self)
				if not ok then
					warn("[Aetheris] CodeView OnCopy error: " .. tostring(err))
				end
			end
		end)
	)

	local panel = Instance.new("Frame")
	panel.Name = UUID.Static("Panel")
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -padding)
	panel.Size = UDim2.new(1, -padding * 2, 0, self._height)
	panel.BorderSizePixel = 0
	panel.ClipsDescendants = true
	panel.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(20, 20, 22)
	panel.BackgroundTransparency = 0.15
	panel.Parent = main
	self._panel = panel

	local panelCorner = Instance.new("UICorner")
	panelCorner.CornerRadius = UDim.new(0, 6)
	panelCorner.Parent = panel

	-- Mask the shadow behind the translucent panel so only the outer halo shows.
	local panelShadow = Instance.new("UIShadow")
	panelShadow.Name = UUID.Static("PanelShadow")
	panelShadow.ShowBehindParent = false
	panelShadow.BlurRadius = UDim.new(0, panelShadowBlur)
	panelShadow.Offset = UDim2.fromOffset(0, panelShadowOffsetY)
	panelShadow.Transparency = panelShadowRestTransparency
	panelShadow.Color = theme.PopupShadowColor or theme.NotificationShadowColor or Color3.fromRGB(0, 0, 0)
	panelShadow.Parent = panel
	self._panelShadow = panelShadow

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = UUID.Static("Scroll")
	scroll.Size = UDim2.new(1, -textPadding * 2, 1, -textPadding * 2)
	scroll.Position = UDim2.fromScale(0.5, 0.5)
	scroll.AnchorPoint = Vector2.new(0.5, 0.5)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = panel
	self._scroll = scroll
	ScrollBar.Attach(scroll, theme)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	self._layout = layout

	local editStack = Instance.new("Frame")
	editStack.Name = UUID.Static("EditStack")
	editStack.BackgroundTransparency = 1
	editStack.BorderSizePixel = 0
	editStack.Size = UDim2.fromScale(1, 0)
	editStack.LayoutOrder = 0
	editStack.Visible = false
	editStack.Parent = scroll
	self._editStack = editStack

	local box = Instance.new("TextBox")
	box.Name = UUID.Static("EditBox")
	box.MultiLine = true
	box.ClearTextOnFocus = false
	box.BackgroundTransparency = 1
	box.BorderSizePixel = 0
	box.FontFace = monoFont
	box.TextSize = textSize
	box.LineHeight = lineHeight
	box.TextWrapped = true
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Top
	box.RichText = false
	box.TextColor3 = theme.PrimaryTextColor or Color3.fromRGB(255, 255, 255)
	box.TextTransparency = theme.PrimaryTextTransparency or 0.1
	box:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), box.TextTransparency)
	box.Position = UDim2.fromOffset(codeX, 0)
	box.Size = UDim2.new(1, -codeX, 0, 0)
	box.Text = ""
	box.Visible = false
	box.Parent = editStack
	self._box = box

	local gutterClip = Instance.new("Frame")
	gutterClip.Name = UUID.Static("GutterClip")
	gutterClip.Position = UDim2.fromOffset(textPadding, textPadding)
	gutterClip.Size = UDim2.new(0, gutterWidth, 1, -textPadding * 2)
	gutterClip.BackgroundTransparency = 1
	gutterClip.BorderSizePixel = 0
	gutterClip.ClipsDescendants = true
	gutterClip.Visible = false
	gutterClip.Parent = panel
	self._gutterClip = gutterClip

	local gutterInner = Instance.new("Frame")
	gutterInner.Name = UUID.Static("GutterInner")
	gutterInner.BackgroundTransparency = 1
	gutterInner.BorderSizePixel = 0
	gutterInner.Size = UDim2.fromScale(1, 0)
	gutterInner.Parent = gutterClip
	self._gutterInner = gutterInner

	local gutterLayout = Instance.new("UIListLayout")
	gutterLayout.FillDirection = Enum.FillDirection.Vertical
	gutterLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	gutterLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	gutterLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gutterLayout.Parent = gutterInner

	table.insert(
		self._conns,
		box.FocusLost:Connect(function()
			self:_exitEdit(true)
		end)
	)
	table.insert(
		self._conns,
		box:GetPropertyChangedSignal("Text"):Connect(function()
			if self._editing then
				self:_scheduleRelayout()
			end
		end)
	)
	table.insert(
		self._conns,
		scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			self:_scheduleGutterPosition()
		end)
	)
	table.insert(
		self._conns,
		scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if self._editing then
				self:_scheduleRelayout()
			end
		end)
	)

	self._unregisterTheme = ThemeManager.OnThemeApplied(function(liveTheme)
		self:_applyTheme(liveTheme)
	end, main)
end

function CodeView:_buildRows()
	for _, row in ipairs(self._rows) do
		row:Destroy()
	end
	table.clear(self._rows)
	if self._editing then
		return
	end

	local lines = splitLines(self._text)
	local rich = splitLines(SyntaxHighlight.Render(self._text, self._language, self._palette))
	local textTransparency = self._theme.PrimaryTextTransparency or 0.1

	for index in ipairs(lines) do
		local row = Instance.new("Frame")
		row.Name = UUID.Generate("CodeRow")
		row.BackgroundTransparency = 1
		row.BorderSizePixel = 0
		row.Size = UDim2.fromScale(1, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.LayoutOrder = index
		row.Parent = self._scroll

		local num = Instance.new("TextLabel")
		num.Name = UUID.Static("LineNumber")
		num.BackgroundTransparency = 1
		num.BorderSizePixel = 0
		num.FontFace = monoFont
		num.TextSize = textSize
		num.LineHeight = lineHeight
		num.TextXAlignment = Enum.TextXAlignment.Right
		num.TextYAlignment = Enum.TextYAlignment.Top
		num.TextColor3 = self._theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
		num.TextTransparency = 0.5
		num.Text = tostring(index)
		num.Position = UDim2.fromOffset(0, 0)
		num.Size = UDim2.fromOffset(gutterWidth - 8, 0)
		num.AutomaticSize = Enum.AutomaticSize.Y
		num.Parent = row

		local code = Instance.new("TextLabel")
		code.Name = UUID.Static("CodeLine")
		code.BackgroundTransparency = 1
		code.BorderSizePixel = 0
		code.FontFace = monoFont
		code.TextSize = textSize
		code.LineHeight = lineHeight
		code.TextWrapped = true
		code.RichText = true
		code.TextXAlignment = Enum.TextXAlignment.Left
		code.TextYAlignment = Enum.TextYAlignment.Top
		code.TextColor3 = self._theme.PrimaryTextColor or Color3.fromRGB(255, 255, 255)
		code.TextTransparency = textTransparency
		code:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
		-- A single space keeps empty lines from collapsing.
		code.Text = if rich[index] ~= nil and rich[index] ~= "" then rich[index] else " "
		code.Position = UDim2.fromOffset(codeX, 0)
		code.Size = UDim2.new(1, -codeX, 0, 0)
		code.AutomaticSize = Enum.AutomaticSize.Y
		code.Parent = row

		if self._editable then
			row.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 then
					self:_enterEdit()
				end
			end)
		end

		table.insert(self._rows, row)
	end
end

function CodeView:_enterEdit()
	if not self._editable or self._editing or self._destroyed then
		return
	end
	self._editing = true
	for _, row in ipairs(self._rows) do
		row.Visible = false
	end
	self._editStack.Visible = true
	self._gutterClip.Visible = true
	self._box.Text = self._text
	self._box.Visible = true
	self:_relayout()
	self:_scheduleRelayout()
	task.defer(function()
		if not self._destroyed then
			self._box:CaptureFocus()
		end
	end)
end

function CodeView:_exitEdit(commit: boolean)
	if not self._editing then
		return
	end
	self._editing = false
	if commit then
		self._text = self._box.Text
	end
	self._box.Visible = false
	self._editStack.Visible = false
	self._gutterClip.Visible = false
	self:_buildRows()
end

function CodeView:_scheduleRelayout()
	self._relayoutVersion += 1
	local version = self._relayoutVersion
	task.delay(relayoutDelay, function()
		if not self._destroyed and version == self._relayoutVersion then
			self:_relayout()
		end
	end)
end

function CodeView:_relayout()
	if not self._editing then
		return
	end
	local width = self._scroll.AbsoluteSize.X - codeX
	if width <= 0 then
		return
	end

	local lines = splitLines(self._box.Text)
	local total = 0
	local heights = {}
	for index, line in ipairs(lines) do
		local probe = if line == "" then " " else line
		local params = Instance.new("GetTextBoundsParams")
		params.Text = probe
		params.Font = monoFont
		params.Size = textSize
		params.Width = width
		local ok, bounds = pcall(function()
			return TextService:GetTextBoundsAsync(params)
		end)
		local rowHeight = math.max((ok and bounds.Y) or textSize, textSize)
		heights[index] = rowHeight
		total += rowHeight
	end

	self._editStack.Size = UDim2.new(1, 0, 0, total)
	self._box.Size = UDim2.new(1, -codeX, 0, total)
	self._gutterInner.Size = UDim2.new(1, 0, 0, total)

	for _, child in ipairs(self._gutterInner:GetChildren()) do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	for index, rowHeight in ipairs(heights) do
		local num = Instance.new("TextLabel")
		num.Name = UUID.Generate("GutterLine")
		num.BackgroundTransparency = 1
		num.BorderSizePixel = 0
		num.FontFace = monoFont
		num.TextSize = textSize
		num.LineHeight = lineHeight
		num.TextXAlignment = Enum.TextXAlignment.Right
		num.TextYAlignment = Enum.TextYAlignment.Top
		num.TextColor3 = self._theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
		num.TextTransparency = 0.5
		num.Text = tostring(index)
		num.Size = UDim2.new(1, -8, 0, rowHeight)
		num.LayoutOrder = index
		num.Parent = self._gutterInner
	end
	self:_syncGutterPosition()
end

function CodeView:_syncGutterPosition()
	self._gutterInner.Position = UDim2.fromOffset(0, -math.floor(self._scroll.CanvasPosition.Y))
end

function CodeView:_scheduleGutterPosition()
	LayoutBatch.Enqueue(self, function()
		if self._destroyed or not self._scroll or not self._gutterInner or not self._gutterInner.Parent then
			return nil
		end
		return math.floor(self._scroll.CanvasPosition.Y)
	end, function(y)
		if self._destroyed or not self._gutterInner or not self._gutterInner.Parent then
			return
		end
		local nextPos = UDim2.fromOffset(0, -y)
		if self._gutterInner.Position ~= nextPos then
			self._gutterInner.Position = nextPos
		end
	end)
end

function CodeView:_applyTheme(liveTheme)
	if self._destroyed then
		return
	end
	local theme = ThemeManager.GetTheme(liveTheme)
	self._theme = theme
	self._palette = buildPalette(theme)

	self._main.BackgroundColor3 = theme.ComponentBackgroundColor or self._main.BackgroundColor3
	local componentTransparency = theme.ComponentBackgroundTransparency or 0
	self._main.BackgroundTransparency = componentTransparency
	self._main:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), componentTransparency)

	local textTransparency = theme.PrimaryTextTransparency or 0.1
	self._title.TextColor3 = theme.PrimaryTextColor or self._title.TextColor3
	self._title.TextTransparency = textTransparency
	self._title:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)

	self._copyBtn.BackgroundColor3 = theme.InputBackgroundColor or self._copyBtn.BackgroundColor3
	Tween.CancelAll(self._copyFlash)
	self._copyFlash.BackgroundColor3 = theme.PrimaryColor or self._copyFlash.BackgroundColor3
	self._copyFlash.BackgroundTransparency = 1
	Tween.CancelAll(self._copyIcon)
	self._copyIcon.ImageColor3 = theme.AccentColor or self._copyIcon.ImageColor3
	self._copyIcon.ImageTransparency = if self._hoveringCopy then iconHoverTransparency else iconRestTransparency

	self._panel.BackgroundColor3 = theme.InputBackgroundColor or self._panel.BackgroundColor3
	self._panel.BackgroundTransparency = 0.15
	self._panelShadow.Color = theme.PopupShadowColor or theme.NotificationShadowColor or self._panelShadow.Color
	self._box.TextColor3 = theme.PrimaryTextColor or self._box.TextColor3
	self._box.TextTransparency = textTransparency
	self._box:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)

	if self._editing then
		for _, child in ipairs(self._gutterInner:GetChildren()) do
			if child:IsA("TextLabel") then
				child.TextColor3 = theme.SecondaryTextColor or child.TextColor3
			end
		end
		self:_scheduleRelayout()
	else
		self:_rerenderRows()
	end
end

function CodeView:_rerenderRows()
	if #self._rows == 0 then
		self:_buildRows()
		return
	end
	local rich = splitLines(SyntaxHighlight.Render(self._text, self._language, self._palette))
	local textTransparency = self._theme.PrimaryTextTransparency or 0.1
	for index, row in ipairs(self._rows) do
		local num = row:FindFirstChild(UUID.Static("LineNumber"))
		if num then
			num.TextColor3 = self._theme.SecondaryTextColor or num.TextColor3
		end
		local code = row:FindFirstChild(UUID.Static("CodeLine"))
		if not code then
			self:_buildRows()
			return
		end
		code.TextColor3 = self._theme.PrimaryTextColor or code.TextColor3
		code.TextTransparency = textTransparency
		code:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
		local line = rich[index]
		code.Text = if line ~= nil and line ~= "" then line else " "
	end
end

function CodeView:SetText(text)
	self._text = if type(text) == "string" then text else tostring(text or "")
	if self._editing then
		self._box.Text = self._text
		self:_scheduleRelayout()
	else
		self:_buildRows()
	end
	return self
end

function CodeView:GetContent(): string
	if self._editing then
		return self._box.Text
	end
	return self._text
end

function CodeView:SetLanguage(language)
	self._language = normalizeLanguage(language)
	if not self._editing then
		self:_buildRows()
	end
	return self
end

function CodeView:SetOnCopy(callback)
	self._onCopy = callback
	return self
end

function CodeView:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	for _, conn in ipairs(self._conns) do
		conn:Disconnect()
	end
	table.clear(self._conns)
	if self._copyBtn then
		Tween.CancelAll(self._copyBtn)
		Tween.CancelAll(self._copyIcon)
		Tween.CancelAll(self._copyFlash)
	end
	if self._unregisterTheme then
		self._unregisterTheme()
		self._unregisterTheme = nil
	end
	if self._main then
		self._main:Destroy()
		self._main = nil
	end
end

return CodeView
