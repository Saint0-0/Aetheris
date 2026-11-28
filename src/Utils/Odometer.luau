--[[
	Aetheris/Utils/Odometer.luau

	Renders a numeric string as per-digit reels that roll into place. Non-digits
	stay static, cells are pooled, and the string reconciles from the right.

	Based on Rayfield Gen 2 code (MPL-2.0)
	https://github.com/SiriusSoftwareLtd/rayfield-gen2

	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Constants = require("../Constants")
local Tween = require("./Tween")
local ThemeManager = require("../Themes/ThemeManager")
local UUID = require("./UUID")

local TextService = game:GetService("TextService")

local Odometer = {}
Odometer.__index = Odometer

-- Two labels per reel: the resting digit and the one rolling into view. A
-- single strip tween carries both, so a value change costs one tween instead
-- of a twenty-label strip.
local STRIP_LENGTH = 2

-- Extra cell width so ClipsDescendants never shaves a glyph's edge off.
local CELL_PAD = 2

-- Digit advances are cached per font and size; measurement yields.
local metricsCache = {}
local function digitMetrics(font, size)
	local key = tostring(font.Family)
		.. "|"
		.. tostring(font.Weight)
		.. "|"
		.. tostring(font.Style)
		.. "|"
		.. tostring(size)
	local cached = metricsCache[key]
	if cached then
		return cached
	end

	local advance, maxWidth = {}, 0
	for d = 0, 9 do
		local params = Instance.new("GetTextBoundsParams")
		params.Text = tostring(d)
		params.Font = font
		params.Size = size
		params.Width = math.huge
		local ok, bounds = pcall(function()
			return TextService:GetTextBoundsAsync(params)
		end)
		local w = math.ceil((ok and bounds or Vector2.new(size * 0.6, size)).X)
		advance[d] = w
		if w > maxWidth then
			maxWidth = w
		end
	end
	cached = { advance = advance, maxWidth = maxWidth }
	metricsCache[key] = cached
	return cached
end

-- The text colour seeds the glyphs before any theme binding applies.
function Odometer.new(parent, opts)
	opts = opts or {}
	local self = setmetatable({
		parent = parent,
		textSize = opts.textSize or 16,
		transparency = opts.transparency or 0,
		duration = opts.duration or 0.55,
		weight = opts.weight or Enum.FontWeight.SemiBold,
		textColor = opts.textColor,
		colorKey = opts.colorKey or "PrimaryTextColor",
		slots = {}, -- [indexFromRight] = { reel = reelData?, static = label? }
		length = 0,
		_lastText = nil,
	}, Odometer)

	self.font = Constants.Font(self.weight)
	self.height = opts.height or math.ceil(self.textSize)

	local metrics = digitMetrics(self.font, self.textSize)
	self.advance = metrics.advance
	self.maxWidth = metrics.maxWidth

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.HorizontalAlignment = opts.alignment or Enum.HorizontalAlignment.Left
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 0)
	layout.Parent = parent
	self.layout = layout

	-- A theme switch cancels the roll tween, so each reel settles on its target.
	ThemeManager.OnThemeApplied(function()
		self:_settle()
	end, parent)

	return self
end

function Odometer:_settle()
	for _, slot in pairs(self.slots) do
		if slot.reel then
			self:_reelSnap(slot.reel, slot.reel.target)
		end
	end
end

function Odometer:_reel(index)
	local slot = self.slots[index]
	if slot.reel then
		return slot.reel
	end

	local zIndex = self.parent.ZIndex + 1

	local cell = Instance.new("CanvasGroup")
	cell.Name = UUID.Generate("OdometerCell")
	cell.Size = UDim2.fromOffset(self.maxWidth + CELL_PAD, self.height)
	cell.BackgroundTransparency = 1
	cell.BorderSizePixel = 0
	cell.ClipsDescendants = true
	cell.ZIndex = zIndex
	cell.Parent = self.parent

	local strip = Instance.new("Frame")
	strip.Size = UDim2.fromOffset(self.maxWidth, self.height * 2)
	strip.AnchorPoint = Vector2.new(0.5, 0)
	strip.Position = UDim2.fromScale(0.5, 0)
	strip.BackgroundTransparency = 1
	strip.BorderSizePixel = 0
	strip.ZIndex = zIndex
	strip.Parent = cell

	local labels = {}
	for i = 0, STRIP_LENGTH - 1 do
		local lbl = Instance.new("TextLabel")
		lbl.Text = "0"
		lbl.Position = UDim2.fromOffset(0, i * self.height)
		lbl.Size = UDim2.fromOffset(self.maxWidth, self.height)
		lbl.BackgroundTransparency = 1
		lbl.BorderSizePixel = 0
		lbl.TextSize = self.textSize
		lbl.FontFace = self.font
		lbl.TextXAlignment = Enum.TextXAlignment.Center
		lbl.TextYAlignment = Enum.TextYAlignment.Center
		lbl.TextTransparency = self.transparency
		lbl.ZIndex = zIndex
		lbl.Parent = strip
		if self.textColor then
			-- An explicit colour is state, not a theme key; leave it unbound.
			lbl.TextColor3 = self.textColor
		else
			ThemeManager.BindColor(lbl, "TextColor3", self.colorKey)
		end
		labels[i] = lbl
	end

	local reel = {
		cell = cell,
		strip = strip,
		current = labels[0],
		incoming = labels[1],
		digit = 0,
		target = 0,
	}
	slot.reel = reel
	return reel
end

-- Statics hug their own glyph width so separators and suffixes space naturally.
function Odometer:_static(index)
	local slot = self.slots[index]
	if slot.static then
		return slot.static
	end

	local label = Instance.new("TextLabel")
	label.Name = UUID.Generate("OdometerLabel")
	label.Size = UDim2.fromOffset(0, self.height)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.TextSize = self.textSize
	label.FontFace = self.font
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextTransparency = self.transparency
	label.ZIndex = self.parent.ZIndex + 1
	label.Parent = self.parent
	if self.textColor then
		label.TextColor3 = self.textColor
	else
		ThemeManager.BindColor(label, "TextColor3", self.colorKey)
	end

	slot.static = label
	return label
end

function Odometer:_reelSnap(reel, digit)
	Tween.CancelAll(reel.strip)
	Tween.CancelAll(reel.cell)
	reel.cell.Size = UDim2.fromOffset(self.advance[digit] + CELL_PAD, self.height)
	reel.strip.Position = UDim2.fromScale(0.5, 0)
	reel.current.Text = tostring(digit)
	reel.current.Position = UDim2.fromOffset(0, 0)
	reel.incoming.Visible = false
	reel.digit = digit
	reel.target = digit
end

function Odometer:_reelRoll(reel, digit, up)
	-- Finish any in-flight roll so the next starts from a resting digit.
	if reel.target ~= reel.digit or reel.strip.Position ~= UDim2.fromScale(0.5, 0) then
		self:_reelSnap(reel, reel.target)
	end

	local a = reel.digit
	if a == digit then
		return
	end

	reel.current.Text = tostring(a)
	reel.current.Position = UDim2.fromOffset(0, if up then 0 else self.height)
	reel.incoming.Text = tostring(digit)
	reel.incoming.Position = UDim2.fromOffset(0, if up then self.height else 0)
	reel.incoming.Visible = true
	reel.strip.Position = UDim2.new(0.5, 0, 0, if up then 0 else -self.height)
	reel.target = digit

	local info = TweenInfo.new(self.duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	Tween.Play(reel.strip, info, { Position = UDim2.new(0.5, 0, 0, if up then -self.height else 0) })
	Tween.Play(reel.cell, info, { Size = UDim2.fromOffset(self.advance[digit] + CELL_PAD, self.height) })
	reel.digit = digit
end

-- A cell coming back from hidden snaps rather than rolling from a stale digit.
function Odometer:_putDigit(index, digit, up, animate)
	local reel = self:_reel(index)
	local wasHidden = not reel.cell.Visible
	reel.cell.Visible = true
	reel.cell.LayoutOrder = -index
	if self.slots[index].static then
		self.slots[index].static.Visible = false
	end
	if animate and not wasHidden then
		self:_reelRoll(reel, digit, up)
	else
		self:_reelSnap(reel, digit)
	end
end

function Odometer:_putStatic(index, char)
	local label = self:_static(index)
	if not label.Visible then
		label.TextTransparency = self.transparency
	end
	label.Text = char
	label.Visible = true
	label.LayoutOrder = -index
	if self.slots[index].reel then
		self.slots[index].reel.cell.Visible = false
	end
end

function Odometer:_hide(index)
	local slot = self.slots[index]
	if not slot then
		return
	end
	if slot.reel then
		slot.reel.cell.Visible = false
	end
	if slot.static then
		slot.static.Visible = false
	end
end

function Odometer:_render(text, animate, up)
	text = tostring(text)

	if text == self._lastText then
		return
	end
	self._lastText = text

	-- Whole UTF-8 characters, not bytes, so unit suffixes survive.
	local chars = {}
	for _, code in utf8.codes(text) do
		table.insert(chars, utf8.char(code))
	end

	local n = #chars
	for i = 0, math.max(n, self.length) - 1 do
		self.slots[i] = self.slots[i] or {}
		if i < n then
			local char = chars[n - i] -- reconcile from the right
			if char:match("%d") then
				self:_putDigit(i, tonumber(char), up, animate)
			else
				self:_putStatic(i, char)
			end
		else
			self:_hide(i)
		end
	end
	self.length = n
end

function Odometer:to(text, up)
	self:_render(text, true, up)
end

function Odometer:snap(text)
	self:_render(text, false, true)
end

function Odometer:setTransparency(target)
	self.transparency = target
	for _, slot in pairs(self.slots) do
		if slot.static then
			slot.static.TextTransparency = target
		end
		if slot.reel then
			slot.reel.current.TextTransparency = target
			slot.reel.incoming.TextTransparency = target
		end
	end
end

return Odometer
