--[[
	Aetheris/Components/ValueReadout.luau

	The numeric readout shared by Slider and Stepper: at rest the value renders
	through an odometer, and focusing swaps in a themed text field.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("../Utils/Tween")
local Odometer = require("../Utils/Odometer")
local ThemeManager = require("../Themes/ThemeManager")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")

local ValueReadout = {}
ValueReadout.__index = ValueReadout

local DEFAULT_ACCENT = Color3.fromRGB(108, 140, 255)
local GLOW_BLUR = 16
local REST_FIELD_TRANSPARENCY = 0.9
local HOVER_FILL_STEP = 0.12
local FOCUS_FILL_STEP = 0.14
local FOCUSED_FILL_TINT = 0.3
local FOCUSED_GLOW_TRANSPARENCY = 0.35

local function accentColor(t)
	return (t and t.AccentColor) or DEFAULT_ACCENT
end

local function restFieldTransparency(t)
	return (t and t.InputBackgroundTransparency) or REST_FIELD_TRANSPARENCY
end

function ValueReadout.new(parent, opts)
	opts = opts or {}
	local self = setmetatable({}, ValueReadout)
	local theme = ThemeManager.GetTheme(opts.Theme)

	local textSize = opts.TextSize or 12
	local weight = opts.Weight or Enum.FontWeight.Medium
	local cornerRadius = opts.CornerRadius or 4
	local bare = opts.Bare == true
	local alignment = opts.Alignment or Enum.HorizontalAlignment.Center
	local textAlignment = Enum.TextXAlignment.Center
	if alignment == Enum.HorizontalAlignment.Left then
		textAlignment = Enum.TextXAlignment.Left
	elseif alignment == Enum.HorizontalAlignment.Right then
		textAlignment = Enum.TextXAlignment.Right
	end

	local function restTransparency(t)
		if bare then
			return 1
		end
		return restFieldTransparency(t)
	end
	self._bare = bare

	local box = Instance.new("TextBox")
	box.Name = UUID.Generate("ValueReadout")
	box.AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0)
	box.Position = opts.Position or UDim2.fromScale(0, 0)
	box.Size = opts.Size or UDim2.fromOffset(opts.Width or 56, opts.Height or 17)
	box.LayoutOrder = opts.LayoutOrder or 0
	box.BorderSizePixel = 0
	box.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(30, 30, 34)
	box.BackgroundTransparency = restTransparency(theme)
	box.TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
	box.TextTransparency = 1
	box.TextSize = textSize
	box.TextXAlignment = textAlignment
	box.TextYAlignment = Enum.TextYAlignment.Center
	box.TextTruncate = Enum.TextTruncate.AtEnd
	box.ClearTextOnFocus = (opts.ClearTextOnFocus == nil) and true or opts.ClearTextOnFocus
	box.PlaceholderText = ""
	box.PlaceholderColor3 = Color3.fromRGB(100, 100, 100)
	box.FontFace = Constants.Font(weight)
	box:SetAttribute(UUID.Static("IsInputBackground"), true)
	box:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), restTransparency(theme))
	box:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), 1)
	box.Parent = parent
	self.Instance = box

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, cornerRadius)
	corner.Parent = box

	local reel = Instance.new("Frame")
	reel.Name = UUID.Static("Reel")
	reel.BackgroundTransparency = 1
	reel.BorderSizePixel = 0
	reel.Size = UDim2.fromScale(1, 1)
	reel.ClipsDescendants = true
	reel.ZIndex = box.ZIndex + 1
	reel.Parent = box

	local odo = Odometer.new(reel, {
		textSize = textSize,
		height = opts.OdometerHeight or (textSize + 4),
		alignment = alignment,
		weight = weight,
		duration = 0.28,
		colorKey = "SecondaryTextColor",
	})
	self.Odometer = odo

	local glow = Instance.new("UIShadow")
	glow.Name = UUID.Static("FieldGlow")
	glow.Color = accentColor(theme)
	glow.Transparency = 1
	glow.BlurRadius = UDim.new(0, GLOW_BLUR)
	glow.Spread = UDim2.fromOffset(1, 1)
	glow.Parent = box
	glow:SetAttribute(UUID.Static("ThemeLive_Transparency"), 1)

	local focused = false
	local hovered = false
	self._text = ""

	local function sync(animate)
		local rest = restTransparency(theme)
		local fieldRest = restFieldTransparency(theme)
		local baseFill = (theme and theme.InputBackgroundColor) or box.BackgroundColor3
		local targetFill = baseFill
		local targetFillTransparency = rest
		local targetGlow = 1
		if focused then
			targetFill = baseFill:Lerp(accentColor(theme), FOCUSED_FILL_TINT)
			targetFillTransparency = math.max(0, fieldRest - FOCUS_FILL_STEP)
			targetGlow = FOCUSED_GLOW_TRANSPARENCY
		elseif hovered and not bare then
			targetFillTransparency = math.max(0, fieldRest - HOVER_FILL_STEP)
		end
		local textAlpha = focused and ((theme and theme.SecondaryTextTransparency) or 0.4) or 1

		odo:setTransparency(focused and 1 or 0)
		if animate then
			Tween.Play(box, "Fast", {
				BackgroundColor3 = targetFill,
				BackgroundTransparency = targetFillTransparency,
				TextTransparency = textAlpha,
			})
			Tween.Play(glow, "Fast", { Transparency = targetGlow })
		else
			Tween.CancelProperty(box, "BackgroundColor3")
			Tween.CancelProperty(box, "BackgroundTransparency")
			Tween.CancelProperty(box, "TextTransparency")
			Tween.CancelProperty(glow, "Transparency")
			box.BackgroundColor3 = targetFill
			box.BackgroundTransparency = targetFillTransparency
			box.TextTransparency = textAlpha
			glow.Transparency = targetGlow
		end
	end

	box.Focused:Connect(function()
		focused = true
		sync(true)
	end)

	box.FocusLost:Connect(function()
		local num = tonumber(box.Text)
		if num ~= nil and self.OnCommit then
			self.OnCommit(num)
		end
		box.Text = self._text
		focused = false
		sync(true)
	end)

	box.MouseEnter:Connect(function()
		hovered = true
		if not focused then
			sync(true)
		end
	end)

	box.MouseLeave:Connect(function()
		hovered = false
		if not focused then
			sync(true)
		end
	end)

	-- A nil direction snaps; otherwise the digits roll the given way.
	self.SetValue = function(me, text, up)
		text = tostring(text)
		me._text = text
		box.Text = text
		if up == nil then
			odo:snap(text)
		else
			odo:to(text, up)
		end
	end

	self.GetText = function(me)
		return me._text
	end

	self.ResetInteraction = function()
		hovered = false
		Tween.CancelAll(box)
		Tween.CancelAll(glow)
		sync(false)
	end

	self.Destroy = function()
		Tween.CancelAllUnder(box)
		ThemeManager.UnbindInstance(box)
		ThemeManager.UnbindInstance(glow)
		ThemeManager.UnbindInstance(reel)
		for _, descendant in ipairs(reel:GetDescendants()) do
			ThemeManager.UnbindInstance(descendant)
		end
		if box.Parent then
			box:Destroy()
		end
	end

	ThemeManager.OnThemeApplied(function(liveTheme)
		theme = liveTheme or theme
		box.BackgroundColor3 = theme.InputBackgroundColor or box.BackgroundColor3
		box.TextColor3 = theme.SecondaryTextColor or box.TextColor3
		glow.Color = accentColor(theme)
		glow:SetAttribute(UUID.Static("ThemeLive_Transparency"), 1)
		box:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), restTransparency(theme))
		box:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), 1)
		sync(false)
	end, box)

	sync(false)
	return self
end

return ValueReadout
