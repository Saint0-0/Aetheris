--[[
	Aetheris/Components/Console.luau

	A monospaced block for code or log output. It holds the given height and
	scrolls internally, so a filling console never pushes the page down.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
	Based on Rayfield Gen 2 code (MPL-2.0)
	https://github.com/SiriusSoftwareLtd/rayfield-gen2
]]

local ThemeManager = require("../Themes/ThemeManager")
local ComponentAPI = require("../Utils/ComponentAPI")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")
local LayoutBatch = require("../Utils/LayoutBatch")
local ScrollBar = require("../Utils/ScrollBar")

local Console = {}
Console.__index = Console

local defaultHeight = 120
local minHeight = 48
local titleHeight = 24
local padding = 12
local textPadding = 10
local textSize = 12
local lineHeight = 1.25
local defaultMaxLines = 200
local panelShadowBlur = 18
local panelShadowOffsetY = 6
local panelShadowRestTransparency = 0.45

local monoFont = Font.fromEnum(Enum.Font.Code)

function Console.new(parent, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}

	local self = setmetatable({}, Console)
	self._theme = theme
	self._parent = parent
	self._name = Settings.Name
	self._height = math.max(tonumber(Settings.Height) or defaultHeight, minHeight)
	self._follow = Settings.Follow == true
	self._maxLines = math.max(tonumber(Settings.MaxLines) or defaultMaxLines, 1)

	self._lines = {}
	-- A ring pool keeps appends constant-cost by rewriting one label.
	self._lineLabels = {}
	self._head = 1
	self._nextOrder = 1
	self._dirty = true
	self._textTransparency = theme.PrimaryTextTransparency or 0.15
	self._richText = Settings.RichText == true

	self:_build()
	self:Set(Settings.Text or "")

	-- One live repaint for the card, title, panel and every pooled line label.
	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		local textColor = t.PrimaryTextColor or Color3.fromRGB(255, 255, 255)
		local textTransparency = t.PrimaryTextTransparency or 0.15
		self._textTransparency = textTransparency
		local main = self._main
		if main then
			main.BackgroundColor3 = t.ComponentBackgroundColor or Color3.fromRGB(30, 30, 34)
			local mainTransparency = t.ComponentBackgroundTransparency or 0
			main.BackgroundTransparency = mainTransparency
			main:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), mainTransparency)
		end
		local title = self._title
		if title then
			title.TextColor3 = textColor
			title.TextTransparency = textTransparency
			title:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
		end
		local panel = self._panel
		if panel then
			panel.BackgroundColor3 = t.InputBackgroundColor or Color3.fromRGB(20, 20, 22)
			panel.BackgroundTransparency = 0.15
		end
		local panelShadow = self._panelShadow
		if panelShadow then
			panelShadow.Color = t.PopupShadowColor or t.NotificationShadowColor or panelShadow.Color
		end
		for _, label in ipairs(self._lineLabels) do
			label.TextColor3 = textColor
			label.TextTransparency = textTransparency
			label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
		end
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, self._main)

	self.Destroy = function(me)
		if me._canvasConn then
			me._canvasConn:Disconnect()
			me._canvasConn = nil
		end
		if unregisterTheme then
			unregisterTheme()
			unregisterTheme = nil
		end
		if me._main then
			me._main:Destroy()
			me._main = nil
		end
	end

	ComponentAPI.Apply(self, {
		Root = function(me)
			return me._main
		end,
		OnName = function(me, newName)
			if me._title then
				me._title.Text = newName
				me._title.Visible = newName ~= nil and newName ~= ""
			end
		end,
		Methods = {
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
		},
	})

	return self
end

function Console:_makeLabel()
	local label = Instance.new("TextLabel")
	label.Name = UUID.Generate("ConsoleLine")
	label.Size = UDim2.fromScale(1, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.FontFace = monoFont
	label.TextSize = textSize
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextWrapped = true
	label.LineHeight = lineHeight
	label.RichText = self._richText
	label.TextColor3 = self._theme.PrimaryTextColor or Color3.fromRGB(255, 255, 255)
	label.TextTransparency = self._textTransparency
	label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), self._textTransparency)
	label.Parent = self._scroll
	return label
end

function Console:_build()
	local theme = self._theme
	local top = if self._name then titleHeight else 0

	local main = Instance.new("Frame")
	main.Name = UUID.Generate("Console")
	main.BorderSizePixel = 0
	main.BackgroundColor3 = theme.ComponentBackgroundColor or Color3.fromRGB(30, 30, 34)
	main.BackgroundTransparency = theme.ComponentBackgroundTransparency or 0
	main:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), main.BackgroundTransparency)
	main.Size = UDim2.new(1, 0, 0, self._height + top + padding * 2)
	main.Parent = self._parent
	self._main = main

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = main

	if self._name then
		local title = Instance.new("TextLabel")
		title.Name = UUID.Static("Title")
		title.BorderSizePixel = 0
		title.BackgroundTransparency = 1
		title.Text = self._name
		title.TextSize = 14
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
		local titleTransparency = theme.PrimaryTextTransparency or 0.15
		title.TextColor3 = theme.PrimaryTextColor or Color3.fromRGB(255, 255, 255)
		title.TextTransparency = titleTransparency
		title:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), titleTransparency)
		title.Position = UDim2.fromOffset(padding, 8)
		title.Size = UDim2.new(1, -padding * 2, 0, titleHeight - 8)
		title.Parent = main
		self._title = title
	end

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

	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.FillDirection = Enum.FillDirection.Vertical
	scrollLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	scrollLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scrollLayout.Parent = scroll
	self._scrollLayout = scrollLayout

	self:_watchCanvas()
end

local function rowText(line)
	return if line == "" then " " else line
end

-- Roblox clamps past-the-end canvas positions, so no viewport maths is needed.
function Console:_measurePin()
	local scroll = self._scroll
	if not scroll or not scroll.Parent then
		return nil
	end
	return Vector2.new(0, scroll.AbsoluteCanvasSize.Y)
end

function Console:_applyPin(target)
	local scroll = self._scroll
	if not scroll or not scroll.Parent then
		return
	end
	if scroll.CanvasPosition ~= target then
		scroll.CanvasPosition = target
	end
end

function Console:_pin()
	local target = self:_measurePin()
	if target then
		self:_applyPin(target)
	end
end

function Console:_schedulePin()
	LayoutBatch.Enqueue(self, function()
		return self:_measurePin()
	end, function(target)
		self:_applyPin(target)
	end)
end

function Console:_followBottom()
	if not self._follow then
		return
	end
	self:_schedulePin()
end

-- The canvas settles after rows change; measure in the batch before writing the position.
function Console:_watchCanvas()
	self._canvasConn = self._scrollLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		if self._follow then
			self:_schedulePin()
		end
	end)
end

function Console:Get()
	if self._dirty then
		self._text = table.concat(self._lines, "\n")
		self._dirty = false
	end
	return self._text or ""
end

function Console:_flush()
	self._dirty = true

	for index, line in ipairs(self._lines) do
		local label = self._lineLabels[index]
		if not label then
			label = self:_makeLabel()
			self._lineLabels[index] = label
		end
		label.LayoutOrder = index
		label.Text = rowText(line)
		label.Visible = true
	end

	for index = #self._lines + 1, #self._lineLabels do
		self._lineLabels[index].Visible = false
	end

	self._head = 1
	self._nextOrder = #self._lines + 1
	self:_followBottom()
end

function Console:_trim()
	local excess = #self._lines - self._maxLines
	if excess <= 0 then
		return
	end
	table.move(self._lines, excess + 1, #self._lines, 1)
	for index = #self._lines, #self._lines - excess + 1, -1 do
		self._lines[index] = nil
	end
end

function Console:_setLines(text)
	text = if type(text) == "string" then text else tostring(text)

	table.clear(self._lines)
	if text ~= "" then
		for line in string.gmatch(text .. "\n", "([^\n]*)\n") do
			table.insert(self._lines, line)
		end
	end
	self:_trim()
	self:_flush()
end

function Console:_pushLine(line)
	self._dirty = true

	if #self._lines < self._maxLines then
		table.insert(self._lines, line)
		local index = #self._lines
		local label = self._lineLabels[index]
		if not label then
			label = self:_makeLabel()
			self._lineLabels[index] = label
		end
		label.LayoutOrder = self._nextOrder
		label.Text = rowText(line)
		label.Visible = true
		self._nextOrder += 1
		return
	end

	table.move(self._lines, 2, #self._lines, 1)
	self._lines[#self._lines] = line

	local label = self._lineLabels[self._head]
	label.LayoutOrder = self._nextOrder
	label.Text = rowText(line)
	label.Visible = true

	self._nextOrder += 1
	self._head = (self._head % #self._lineLabels) + 1
end

function Console:Set(text)
	self:_setLines(text)
end

function Console:Append(line)
	line = if type(line) == "string" then line else tostring(line)
	for part in string.gmatch(line .. "\n", "([^\n]*)\n") do
		self:_pushLine(part)
	end
	self:_followBottom()
end

function Console:Clear()
	table.clear(self._lines)
	self:_flush()
end

function Console:SetHeight(height)
	self._height = math.max(tonumber(height) or defaultHeight, minHeight)
	local top = if self._name then titleHeight else 0
	self._panel.Size = UDim2.new(1, -padding * 2, 0, self._height)
	self._main.Size = UDim2.new(1, 0, 0, self._height + top + padding * 2)
end

return Console
