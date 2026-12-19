--[[
	Aetheris/Components/Status.luau

	A status readout with a header label and up to MAX_ENTRIES entry lines. Each
	entry is a { key, text, color } triplet whose color is a named string or a
	Color3. Borderless panel with a floating shadow; one live theme repaint
	keeps the panel, shadow, heading and entry text in sync.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local ComponentAPI = require("../Utils/ComponentAPI")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")

local Status = {}
Status.__index = Status
Status.MAX_ENTRIES = 8

local PANEL_SHADOW_BLUR = 18
local PANEL_SHADOW_OFFSET_Y = 6
local PANEL_SHADOW_REST = 0.45
local DEFAULT_COLORS = {
	green = Color3.fromRGB(0, 255, 0),
	orange = Color3.fromRGB(255, 165, 0),
	red = Color3.fromRGB(255, 0, 0),
}
-- Roblox RichText takes hex or named colours, not rgb().
local function colorToString(color)
	if typeof(color) == "string" then
		local lower = string.lower(color)
		if DEFAULT_COLORS[lower] then
			local c = DEFAULT_COLORS[lower]
			return string.format("#%02X%02X%02X", math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255))
		else
			return color
		end
	elseif typeof(color) == "Color3" then
		return string.format(
			"#%02X%02X%02X",
			math.round(color.R * 255),
			math.round(color.G * 255),
			math.round(color.B * 255)
		)
	else
		return "#FFFFFF"
	end
end

local function copyEntries(source)
	local copy = {}
	for i = 1, math.min(#source, Status.MAX_ENTRIES) do
		local entry = source[i]
		if type(entry) == "table" then
			copy[i] = { entry[1], entry[2], entry[3] }
		end
	end
	return copy
end

function Status.new(parent, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, Status)
	self._theme = theme
	local name = Settings.Name or "Status"
	local entries = copyEntries(Settings.Entries or {})
	local frame = Instance.new("Frame")
	frame.Name = UUID.Static("Status")
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = (theme and theme.ComponentBackgroundColor) or Color3.fromRGB(255, 255, 255)
	local frameTransparency = (theme and theme.ComponentBackgroundTransparency) or 0.985
	frame.BackgroundTransparency = frameTransparency
	frame:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), frameTransparency)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Size = UDim2.fromScale(1, 0)
	frame.Position = UDim2.fromScale(0, 0)
	frame.BorderColor3 = Color3.fromRGB(0, 0, 0)
	frame:SetAttribute(UUID.Static("IsComponentContainer"), true)
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame

	-- Mask the shadow behind the translucent panel so only the outer halo shows.
	local panelShadow = Instance.new("UIShadow")
	panelShadow.Name = UUID.Static("PanelShadow")
	panelShadow.ShowBehindParent = false
	panelShadow.BlurRadius = UDim.new(0, PANEL_SHADOW_BLUR)
	panelShadow.Offset = UDim2.fromOffset(0, PANEL_SHADOW_OFFSET_Y)
	panelShadow.Transparency = PANEL_SHADOW_REST
	panelShadow.Color = (theme and (theme.PopupShadowColor or theme.NotificationShadowColor)) or Color3.fromRGB(0, 0, 0)
	panelShadow.Parent = frame

	local label = Instance.new("TextLabel")
	label.Name = UUID.Static("ElementName")
	label.TextWrapped = true
	label.BorderSizePixel = 0
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	local titleTransparency = (theme and theme.PrimaryTextTransparency) or 0.3
	label.TextTransparency = titleTransparency
	label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), titleTransparency)
	label.BackgroundColor3 = Color3.fromRGB(55, 55, 55)
	label.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	label.TextColor3 = (theme and theme.PrimaryTextColor) or Color3.fromRGB(255, 255, 255)
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(0.90908, 0, 0, 20)
	label.Position = UDim2.fromOffset(11, 18)
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.BorderColor3 = Color3.fromRGB(0, 0, 0)
	label.Text = name
	label.Parent = frame
	local holder = Instance.new("Frame")
	holder.Name = UUID.Static("StatusTextHolder")
	holder.BorderSizePixel = 0
	holder.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	holder.BackgroundTransparency = 1
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.Size = UDim2.fromScale(0.90756, 0)
	holder.Position = UDim2.fromOffset(11, 38)
	holder.BorderColor3 = Color3.fromRGB(0, 0, 0)
	holder.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = holder
	local padding = Instance.new("UIPadding")
	padding.PaddingBottom = UDim.new(0, 15)
	padding.Parent = holder
	local function applyEntryText(textLabel, entry)
		local key = entry[1]
		if key and key ~= "" then
			textLabel.Text = string.format(
				'<font weight="SemiBold">%s: </font><font color="%s">%s</font>',
				key,
				colorToString(entry[3]),
				entry[2] or ""
			)
		else
			textLabel.Text = string.format('<font color="%s">%s</font>', colorToString(entry[3]), entry[2] or "")
		end
	end

	local function makeLabel(parentHolder, entry)
		local textLabel = Instance.new("TextLabel")
		textLabel.Name = UUID.Generate("StatusEntry")
		textLabel.TextWrapped = true
		textLabel.TextTruncate = Enum.TextTruncate.AtEnd
		textLabel.BorderSizePixel = 0
		textLabel.TextSize = 13
		textLabel.TextXAlignment = Enum.TextXAlignment.Left
		local entryTransparency = (theme and theme.SecondaryTextTransparency) or 0.45
		textLabel.TextTransparency = entryTransparency
		textLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), entryTransparency)
		textLabel.BackgroundColor3 = Color3.fromRGB(55, 55, 55)
		textLabel.FontFace = Constants.Font(Enum.FontWeight.Medium)
		textLabel.TextColor3 = (theme and theme.SecondaryTextColor) or Color3.fromRGB(200, 200, 200)
		textLabel.BackgroundTransparency = 1
		textLabel.RichText = true
		textLabel.Size = UDim2.new(1, 0, 0, 20)
		textLabel.BorderColor3 = Color3.fromRGB(0, 0, 0)
		textLabel.Position = UDim2.fromOffset(11, 0)
		textLabel.Parent = parentHolder
		applyEntryText(textLabel, entry)
		return textLabel
	end

	local statusLabels = {}
	local entryByKey = {}

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		frame.BackgroundColor3 = t.ComponentBackgroundColor or frame.BackgroundColor3
		local background = t.ComponentBackgroundTransparency or 0.985
		frame.BackgroundTransparency = background
		frame:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), background)
		panelShadow.Color = t.PopupShadowColor or t.NotificationShadowColor or panelShadow.Color
		label.TextColor3 = t.PrimaryTextColor or label.TextColor3
		local headingAlpha = t.PrimaryTextTransparency or 0.3
		label.TextTransparency = headingAlpha
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), headingAlpha)
		local entryColor = t.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
		local entryAlpha = t.SecondaryTextTransparency or 0.45
		for _, textLabel in ipairs(statusLabels) do
			textLabel.TextColor3 = entryColor
			textLabel.TextTransparency = entryAlpha
			textLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), entryAlpha)
		end
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, frame)

	for _, entry in ipairs(entries) do
		local textLabel = makeLabel(holder, entry)
		table.insert(statusLabels, textLabel)
		local key = tostring(entry[1] or "")
		if key ~= "" then
			entryByKey[key] = { label = textLabel, entry = entry }
		end
	end
	self.Frame = frame
	self.Label = label
	self.Holder = holder
	self.StatusLabels = statusLabels
	self.Entries = entries
	self._panelShadow = panelShadow
	ComponentAPI.Apply(self, {
		Root = function(me)
			return me.Frame
		end,
		Label = label,
		Name = name,
		Methods = {
			SetEntries = function(me, newEntries)
				for _, lbl in ipairs(statusLabels) do
					lbl:Destroy()
				end
				statusLabels = {}
				entryByKey = {}
				local copy = copyEntries(newEntries or {})
				me.Entries = copy
				for _, entry in ipairs(copy) do
					local textLabel = makeLabel(me.Holder, entry)
					table.insert(statusLabels, textLabel)
					local key = tostring(entry[1] or "")
					if key ~= "" then
						entryByKey[key] = { label = textLabel, entry = entry }
					end
				end
				me.StatusLabels = statusLabels
				return me
			end,
			SetEntry = function(me, key, text, color)
				key = tostring(key)
				local record = entryByKey[key]
				if record then
					record.entry[2] = text
					if color ~= nil then
						record.entry[3] = color
					end
					applyEntryText(record.label, record.entry)
					return record.label
				end
				if #me.Entries >= Status.MAX_ENTRIES then
					return nil
				end
				local entry = { key, text or "", color }
				table.insert(me.Entries, entry)
				local textLabel = makeLabel(me.Holder, entry)
				table.insert(statusLabels, textLabel)
				entryByKey[key] = { label = textLabel, entry = entry }
				me.StatusLabels = statusLabels
				return textLabel
			end,
			AddEntry = function(me, key, text, color)
				key = tostring(key or "")
				if #me.Entries >= Status.MAX_ENTRIES then
					return nil
				end
				local entry = { key, text or "", color }
				table.insert(me.Entries, entry)
				local textLabel = makeLabel(me.Holder, entry)
				table.insert(statusLabels, textLabel)
				if key ~= "" then
					entryByKey[key] = { label = textLabel, entry = entry }
				end
				me.StatusLabels = statusLabels
				return textLabel
			end,
			GetEntry = function(_, key)
				local record = entryByKey[tostring(key)]
				return record and record.entry[2] or nil
			end,
			GetEntries = function(me)
				return copyEntries(me.Entries)
			end,
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
			Destroy = function(me)
				if unregisterTheme then
					unregisterTheme()
					unregisterTheme = nil
				end
				if me.Frame then
					me.Frame:Destroy()
					me.Frame = nil
				end
				statusLabels = {}
				entryByKey = {}
			end,
		},
	})
	return self
end
return Status
