--[[
	Aetheris/Components/TextInput.luau

	Text field that hugs its content: the shown string is measured once and
	cached, then the width tweens within limits. Supports Numeric input and
	ClearOnFocus. Clicking the row or field focuses it; the field lights up
	while focused.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
	Based on Rayfield Gen 2 code (MPL-2.0)
	https://github.com/SiriusSoftwareLtd/rayfield-gen2
]]

local TextService = game:GetService("TextService")

local Tween = require("../Utils/Tween")
local LayoutBatch = require("../Utils/LayoutBatch")
local ThemeManager = require("../Themes/ThemeManager")
local Constants = require("../Constants")
local ComponentRow = require("./ComponentRow")
local ComponentAPI = require("../Utils/ComponentAPI")
local Lockable = require("../Utils/Lockable")
local UUID = require("../Utils/UUID")

local TextInput = {}
TextInput.__index = TextInput

local FIELD_HEIGHT = 29
local FIELD_MIN_W = 40
local FIELD_MAX_W = 220
local TEXT_SIZE = 11
local PAD_X = 15
local LABEL_GAP = 20

local RESIZE_INFO = TweenInfo.new(0.4, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local SETTLE_INFO = TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local REST_TEXT_TRANSPARENCY = 0.6
local REST_FIELD_TRANSPARENCY = 0.9
local DEFAULT_ACCENT = Color3.fromRGB(108, 140, 255)
local GLOW_BLUR = 20
local FOCUSED_FILL_TINT = 0.3
local FOCUSED_GLOW_TRANSPARENCY = 0.35
local FLASH_GLOW_TRANSPARENCY = 0.55

-- The field accepts "5^3" as well as plain numbers.
local function parseExp(text)
	local a, b = text:match("^([%d%.%-]+)%^([%d%.%-]+)$")
	if a and b then
		local na, nb = tonumber(a), tonumber(b)
		if na and nb then
			return na ^ nb
		end
	end
	return tonumber(text)
end

local widthCache = {}
local function measure(font, size, text)
	text = tostring(text)
	if text == "" then
		return 0
	end
	local key = tostring(font.Family) .. "|" .. tostring(size) .. "|" .. text
	local hit = widthCache[key]
	if hit then
		return hit
	end
	local params = Instance.new("GetTextBoundsParams")
	params.Text = text
	params.Font = font
	params.Size = size
	params.Width = math.huge
	local ok, bounds = pcall(function()
		return TextService:GetTextBoundsAsync(params)
	end)
	local w = (ok and bounds and bounds.X) or (#text * size * 0.55)
	w = math.ceil(w)
	widthCache[key] = w
	return w
end

function TextInput.new(parent, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, TextInput)
	self._theme = theme

	local name = Settings.Name or "Text Input"
	local placeholder = Settings.Placeholder or "[...]"
	local default = Settings.Default or ""
	local numeric = Settings.Numeric == true
	local clearOnFocus = Settings.ClearOnFocus == true

	local function accentColor(t)
		return (t and t.AccentColor) or DEFAULT_ACCENT
	end
	local function restFieldTransparency(t)
		return (t and t.InputBackgroundTransparency) or REST_FIELD_TRANSPARENCY
	end
	local function restLabelTransparency(t)
		return (t and t.PrimaryTextTransparency) or 0.45
	end

	local row, label = ComponentRow.new(parent, {
		Name = name,
		RowName = name .. "TextInput",
		Theme = theme,
		Clickable = true,
		LabelAutoSize = true,
		LabelWidth = 0.48591,
		BindLabelColor = false,
		BindLabelTransparency = false,
	})
	label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), label.TextTransparency)

	local font = Constants.Font(Enum.FontWeight.Medium)

	local field = Instance.new("TextBox")
	field.Name = UUID.Static("Field")
	field.AnchorPoint = Vector2.new(1, 0.5)
	field.Position = UDim2.fromScale(1, 0.5)
	field.Size = UDim2.fromOffset(FIELD_MIN_W, FIELD_HEIGHT)
	field.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
	field.BackgroundTransparency = restFieldTransparency(theme)
	field.BorderSizePixel = 0
	field.TextSize = TEXT_SIZE
	field.TextXAlignment = Enum.TextXAlignment.Center
	field.TextYAlignment = Enum.TextYAlignment.Center
	field.TextTruncate = Enum.TextTruncate.AtEnd
	field.TextWrapped = false
	field.TextColor3 = theme.PrimaryTextColor or Color3.fromRGB(240, 240, 240)
	field.PlaceholderColor3 = theme.SecondaryTextColor or Color3.fromRGB(170, 170, 170)
	field.PlaceholderText = placeholder
	field.TextTransparency = REST_TEXT_TRANSPARENCY
	field.ClearTextOnFocus = false
	field.FontFace = font
	field.Text = default
	field:SetAttribute(UUID.Static("IsInputBackground"), true)
	field:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), REST_TEXT_TRANSPARENCY)
	field:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), restFieldTransparency(theme))
	field.Parent = row

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = field

	local glow = Instance.new("UIShadow")
	glow.Name = UUID.Static("FieldGlow")
	glow.Color = accentColor(theme)
	glow.Transparency = 1
	glow.BlurRadius = UDim.new(0, GLOW_BLUR)
	glow.Spread = UDim2.fromOffset(1, 1)
	glow.Parent = field
	glow:SetAttribute(UUID.Static("ThemeLive_Transparency"), 1)

	local constraint = Instance.new("UISizeConstraint")
	constraint.MinSize = Vector2.new(FIELD_MIN_W, FIELD_HEIGHT)
	constraint.MaxSize = Vector2.new(FIELD_MAX_W, FIELD_HEIGHT)
	constraint.Parent = field

	local hovered = false
	local focused = false
	local lastWidth = nil
	local flashToken = 0
	local resizeAnimate = false
	local scheduleResize

	local function applyVisual(animate)
		local rest = restFieldTransparency(theme)
		local baseFill = (theme and theme.InputBackgroundColor) or field.BackgroundColor3
		local accent = accentColor(theme)
		local labelRest = restLabelTransparency(theme)
		local targetFill = baseFill
		local targetFillTransparency = rest
		local targetGlow = 1
		local targetLabel = labelRest
		local targetText = REST_TEXT_TRANSPARENCY
		if focused then
			targetFill = baseFill:Lerp(accent, FOCUSED_FILL_TINT)
			targetFillTransparency = math.max(0, rest - 0.14)
			targetGlow = FOCUSED_GLOW_TRANSPARENCY
			targetLabel = math.max(0, labelRest - 0.35)
			targetText = 0
		elseif hovered then
			targetFillTransparency = math.max(0, rest - 0.12)
		end
		if animate then
			Tween.Play(field, "Fast", {
				BackgroundColor3 = targetFill,
				BackgroundTransparency = targetFillTransparency,
				TextTransparency = targetText,
			})
			Tween.Play(glow, "Fast", { Transparency = targetGlow })
			Tween.Play(label, "Fast", { TextTransparency = targetLabel })
		else
			Tween.CancelProperty(field, "BackgroundColor3")
			Tween.CancelProperty(field, "BackgroundTransparency")
			Tween.CancelProperty(field, "TextTransparency")
			Tween.CancelProperty(glow, "Transparency")
			Tween.CancelProperty(label, "TextTransparency")
			field.BackgroundColor3 = targetFill
			field.BackgroundTransparency = targetFillTransparency
			field.TextTransparency = targetText
			glow.Transparency = targetGlow
			label.TextTransparency = targetLabel
		end
	end

	local function flash()
		local accent = accentColor(theme)
		flashToken += 1
		local token = flashToken
		glow.Color = accent
		Tween.Play(glow, "Fast", { Transparency = FLASH_GLOW_TRANSPARENCY })
		task.delay(0.28, function()
			if token ~= flashToken then
				return
			end
			if not field.Parent then
				return
			end
			Tween.Play(glow, SETTLE_INFO, { Transparency = focused and FOCUSED_GLOW_TRANSPARENCY or 1 })
		end)
	end

	field:GetPropertyChangedSignal("Text"):Connect(function()
		if numeric then
			local cleaned = (field.Text:gsub("[^%d%.%-eE%^]", ""))
			if cleaned ~= field.Text then
				field.Text = cleaned
				return
			end
		end
		scheduleResize(true)
	end)

	field.Focused:Connect(function()
		focused = true
		applyVisual(true)
	end)

	field.FocusLost:Connect(function()
		focused = false
		applyVisual(true)

		if self:IsLocked() then
			field.Text = default
			return
		end

		if clearOnFocus and field.Text == "" and default ~= "" then
			field.Text = default
			return
		end

		local text = field.Text
		if numeric then
			local n = parseExp(text)
			if not n or n ~= n or n == math.huge or n == -math.huge then
				if field.Text ~= default then
					field.Text = default
				end
				return
			end
			text = tostring(n)
		end

		default = text
		if field.Text ~= text then
			field.Text = text
		end

		if Settings.Callback and Lockable.CanNotify(self) then
			Settings.Callback(text)
		end
	end)

	field.MouseEnter:Connect(function()
		hovered = true
		applyVisual(true)
	end)
	field.MouseLeave:Connect(function()
		hovered = false
		applyVisual(true)
	end)

	row.MouseButton1Click:Connect(function()
		if self:IsLocked() then
			return
		end
		if not field:IsFocused() then
			field:CaptureFocus()
		end
	end)

	local function resetInteraction()
		hovered = false
		focused = false
		flashToken += 1
		applyVisual(false)
	end

	-- Width depends on the row and label layout, so defer it into the shared
	-- two-phase batch instead of reading geometry inside a layout callback.
	local function measureSize()
		local animate = resizeAnimate
		resizeAnimate = false
		local shown = (field.Text ~= "" and field.Text) or placeholder
		local maxW = FIELD_MAX_W
		local rowW = row.AbsoluteSize.X
		if rowW > 0 then
			local cap = rowW - label.AbsoluteSize.X - LABEL_GAP
			maxW = math.max(FIELD_MIN_W, math.min(FIELD_MAX_W, cap))
		end
		local w = math.clamp(measure(font, TEXT_SIZE, shown) + PAD_X * 2, FIELD_MIN_W, maxW)
		if w == lastWidth then
			return nil
		end
		return { width = w, animate = animate }
	end
	local function applySize(plan)
		local w = plan.width
		if lastWidth ~= w then
			lastWidth = w
			local size = UDim2.fromOffset(w, FIELD_HEIGHT)
			if plan.animate then
				Tween.Play(field, RESIZE_INFO, { Size = size })
			else
				field.Size = size
			end
		end
	end
	scheduleResize = function(animate)
		if animate then
			resizeAnimate = true
		end
		LayoutBatch.Enqueue(self, measureSize, applySize)
	end
	row:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		scheduleResize(false)
	end)
	label:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		scheduleResize(false)
	end)

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		label.TextColor3 = t.PrimaryTextColor or label.TextColor3
		local labelTransparency = restLabelTransparency(t)
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), labelTransparency)
		field.TextColor3 = t.PrimaryTextColor or field.TextColor3
		field.PlaceholderColor3 = t.SecondaryTextColor or field.PlaceholderColor3
		field.BackgroundColor3 = t.InputBackgroundColor or field.BackgroundColor3
		field:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), REST_TEXT_TRANSPARENCY)
		field:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), restFieldTransparency(t))
		glow.Color = accentColor(t)
		glow:SetAttribute(UUID.Static("ThemeLive_Transparency"), 1)
		applyVisual(false)
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, row)

	scheduleResize(false)
	applyVisual(false)
	task.defer(function()
		if row.Parent then
			scheduleResize(false)
		end
	end)

	ComponentAPI.Apply(self, {
		Root = row,
		Label = label,
		Name = name,
		Flag = Settings.Flag,
		Reset = resetInteraction,
		OnName = function(_, newName)
			label.Text = newName
			scheduleResize(false)
		end,
		OnLockChanged = function(_, locked)
			if locked and field:IsFocused() then
				field:ReleaseFocus()
			end
		end,
		Methods = {
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
			GetText = function()
				return field.Text
			end,
			SetText = function(_, newText, silent)
				newText = tostring(newText or "")
				default = newText
				field.Text = newText
				if not silent then
					flash()
				end
			end,
			SetPlaceholder = function(_, newPlaceholder)
				placeholder = newPlaceholder
				field.PlaceholderText = newPlaceholder
				scheduleResize(true)
			end,
			Flash = flash,
			Destroy = function(_self)
				flashToken += 1
				Tween.CancelAll(field)
				Tween.CancelAll(glow)
				Tween.CancelAll(label)
				if unregisterTheme then
					unregisterTheme()
					unregisterTheme = nil
				end
				if row and row.Parent then
					row:Destroy()
				end
			end,
		},
	})
	return self
end

return TextInput
