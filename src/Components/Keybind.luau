--[[
	Aetheris/Components/Keybind.luau

	Captures one key into a focused box and dispatches press and rebind callbacks
	through the shared KeybindDispatcher, so rows need no own InputBegan handler.
	Clicking the row or box starts capture; the box lights up while capturing.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("../Utils/Tween")
local UserInputService = game:GetService("UserInputService")
local ThemeManager = require("../Themes/ThemeManager")
local KeybindDispatcher = require("../Utils/KeybindDispatcher")
local Constants = require("../Constants")
local ComponentRow = require("./ComponentRow")
local ComponentAPI = require("../Utils/ComponentAPI")
local Lockable = require("../Utils/Lockable")
local UUID = require("../Utils/UUID")
local Keybind = {}
Keybind.__index = Keybind

local DEFAULT_ACCENT = Color3.fromRGB(108, 140, 255)
local ACTIVE_FILL_TINT = 0.3
local ACTIVE_GLOW_TRANSPARENCY = 0.35
local GLOW_BLUR = 16

local KEY_DISPLAY = {
	LeftControl = "LtCtrl",
	RightControl = "RtCtrl",
	LeftShift = "LtShift",
	RightShift = "RtShift",
	LeftAlt = "LtAlt",
	RightAlt = "RtAlt",
	Zero = "0",
	One = "1",
	Two = "2",
	Three = "3",
	Four = "4",
	Five = "5",
	Six = "6",
	Seven = "7",
	Eight = "8",
	Nine = "9",
	Backquote = "`",
	Equals = "=",
	Minus = "-",
	LeftBracket = "[",
	RightBracket = "]",
	BackSlash = "\\",
	Quote = "'",
	Comma = ",",
	Period = ".",
	Semicolon = ";",
}

local ALLOWED = {}
for _, kc in ipairs({
	Enum.KeyCode.A,
	Enum.KeyCode.B,
	Enum.KeyCode.C,
	Enum.KeyCode.D,
	Enum.KeyCode.E,
	Enum.KeyCode.F,
	Enum.KeyCode.G,
	Enum.KeyCode.H,
	Enum.KeyCode.I,
	Enum.KeyCode.J,
	Enum.KeyCode.K,
	Enum.KeyCode.L,
	Enum.KeyCode.M,
	Enum.KeyCode.N,
	Enum.KeyCode.O,
	Enum.KeyCode.P,
	Enum.KeyCode.Q,
	Enum.KeyCode.R,
	Enum.KeyCode.S,
	Enum.KeyCode.T,
	Enum.KeyCode.U,
	Enum.KeyCode.V,
	Enum.KeyCode.W,
	Enum.KeyCode.X,
	Enum.KeyCode.Y,
	Enum.KeyCode.Z,
	Enum.KeyCode.Zero,
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.Seven,
	Enum.KeyCode.Eight,
	Enum.KeyCode.Nine,
	Enum.KeyCode.LeftControl,
	Enum.KeyCode.RightControl,
	Enum.KeyCode.LeftShift,
	Enum.KeyCode.RightShift,
	Enum.KeyCode.LeftAlt,
	Enum.KeyCode.RightAlt,
	Enum.KeyCode.Backquote,
	Enum.KeyCode.Equals,
	Enum.KeyCode.Minus,
	Enum.KeyCode.LeftBracket,
	Enum.KeyCode.RightBracket,
	Enum.KeyCode.BackSlash,
	Enum.KeyCode.Quote,
	Enum.KeyCode.Comma,
	Enum.KeyCode.Period,
	Enum.KeyCode.Semicolon,
}) do
	ALLOWED[kc] = true
end

function Keybind.new(parent, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, Keybind)
	self._theme = theme
	local name = Settings.Name or "Keybind"
	local default = Settings.Default or ""
	local function restTransparency(t)
		return (t and t.InputBackgroundTransparency) or 0.14
	end
	local function accentColor(t)
		return (t and t.AccentColor) or DEFAULT_ACCENT
	end
	local function labelRestTransparency(t)
		return (t and t.PrimaryTextTransparency) or 0.45
	end
	local row, label = ComponentRow.new(parent, {
		Name = name,
		RowName = name .. "Keybind",
		Theme = theme,
		Clickable = true,
		LabelWidth = 0.48591,
		BindLabelColor = false,
		BindLabelTransparency = false,
	})
	label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), label.TextTransparency)
	local inputBox = Instance.new("TextBox")
	inputBox.Name = UUID.Static("InputBox")
	inputBox.PlaceholderColor3 = (theme and theme.SecondaryTextColor) or Color3.fromRGB(100, 100, 100)
	inputBox.BorderSizePixel = 0
	inputBox.TextWrapped = true
	inputBox.TextTransparency = (theme and theme.SecondaryTextTransparency) or 0.4
	inputBox.TextSize = 11
	inputBox.TextColor3 = (theme and theme.SecondaryTextColor) or Color3.fromRGB(255, 255, 255)
	inputBox.BackgroundColor3 = theme.InputBackgroundColor
	inputBox.BackgroundTransparency = restTransparency(theme)
	inputBox:SetAttribute(UUID.Static("IsInputBackground"), true)
	inputBox.FontFace = Constants.Font(Enum.FontWeight.Medium)
	inputBox.AnchorPoint = Vector2.new(1, 0.5)
	inputBox.ClearTextOnFocus = true
	inputBox.PlaceholderText = "[...]"
	inputBox.Size = UDim2.fromOffset(45, 29)
	inputBox.Position = UDim2.fromScale(1, 0.5)
	inputBox.BorderColor3 = Color3.fromRGB(0, 0, 0)
	inputBox.Text = ""
	inputBox.Parent = row
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = inputBox
	inputBox:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), inputBox.TextTransparency)
	inputBox:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), inputBox.BackgroundTransparency)
	local glow = Instance.new("UIShadow")
	glow.Name = UUID.Static("FieldGlow")
	glow.Color = accentColor(theme)
	glow.Transparency = 1
	glow.BlurRadius = UDim.new(0, GLOW_BLUR)
	glow.Spread = UDim2.fromOffset(1, 1)
	glow.Parent = inputBox
	glow:SetAttribute(UUID.Static("ThemeLive_Transparency"), 1)
	local currentKey = default or ""
	local previousKey = currentKey
	local isBinding = false
	local connection = nil
	local pressToken = nil
	local hovered = false
	local active = false
	local updatePressRegistration
	local function setKey(key)
		currentKey = key
		if key and key ~= "" then
			inputBox.Text = KEY_DISPLAY[key] or ((#key == 1) and string.upper(key) or key)
		else
			inputBox.Text = ""
		end
		if updatePressRegistration then
			updatePressRegistration()
		end
		if Settings.OnRebind and Lockable.CanNotify(self) then
			Settings.OnRebind(currentKey)
		end
	end
	-- Callback fires on a gameplay press; OnRebind fires when the bind changes.
	updatePressRegistration = function()
		if pressToken then
			KeybindDispatcher.Unregister(pressToken)
			pressToken = nil
		end
		if currentKey and currentKey ~= "" then
			pressToken = KeybindDispatcher.Register(currentKey, function()
				if isBinding or not Lockable.CanNotify(self) then
					return
				end
				if Settings.Callback then
					Settings.Callback(currentKey)
				end
			end)
		end
	end
	local function applyVisual(animate)
		local rest = restTransparency(theme)
		local targetFill = (theme and theme.InputBackgroundColor) or inputBox.BackgroundColor3
		local targetFillTransparency = rest
		local targetGlow = 1
		local targetLabel = labelRestTransparency(theme)
		if active then
			targetFill = targetFill:Lerp(accentColor(theme), ACTIVE_FILL_TINT)
			targetFillTransparency = math.max(0, rest - 0.14)
			targetGlow = ACTIVE_GLOW_TRANSPARENCY
			targetLabel = math.max(0, targetLabel - 0.35)
		elseif hovered then
			targetFillTransparency = math.max(0, rest - 0.12)
		end
		if animate then
			Tween.Play(inputBox, "Fast", {
				BackgroundColor3 = targetFill,
				BackgroundTransparency = targetFillTransparency,
			})
			Tween.Play(glow, "Fast", { Transparency = targetGlow })
			Tween.Play(label, "Fast", { TextTransparency = targetLabel })
		else
			Tween.CancelProperty(inputBox, "BackgroundColor3")
			Tween.CancelProperty(inputBox, "BackgroundTransparency")
			Tween.CancelProperty(glow, "Transparency")
			Tween.CancelProperty(label, "TextTransparency")
			inputBox.BackgroundColor3 = targetFill
			inputBox.BackgroundTransparency = targetFillTransparency
			glow.Transparency = targetGlow
			label.TextTransparency = targetLabel
		end
	end
	local function onHoverEnter()
		hovered = true
		applyVisual(true)
	end
	local function onHoverLeave()
		hovered = false
		applyVisual(true)
	end
	local function resetInteraction()
		hovered = false
		active = false
		Tween.CancelAll(inputBox)
		Tween.CancelAll(glow)
		Tween.CancelAll(label)
		applyVisual(false)
	end
	row.MouseEnter:Connect(onHoverEnter)
	row.MouseLeave:Connect(onHoverLeave)
	inputBox.MouseEnter:Connect(onHoverEnter)
	inputBox.MouseLeave:Connect(onHoverLeave)
	row.MouseButton1Click:Connect(function()
		if self:IsLocked() then
			return
		end
		if not inputBox:IsFocused() then
			inputBox:CaptureFocus()
		end
	end)
	inputBox.Focused:Connect(function()
		if self:IsLocked() then
			inputBox:ReleaseFocus()
			return
		end
		previousKey = currentKey
		active = true
		applyVisual(true)
		isBinding = true
		inputBox.Text = ""
		connection = UserInputService.InputBegan:Connect(function(input, _)
			-- A bind capture consumes its keys even when another handler marks the input processed.
			if not isBinding or self:IsLocked() then
				return
			end
			if input.UserInputType == Enum.UserInputType.Keyboard then
				local keyCode = input.KeyCode
				if keyCode == Enum.KeyCode.Backspace then
					setKey("")
					isBinding = false
					active = false
					if connection then
						connection:Disconnect()
						connection = nil
					end
					inputBox:ReleaseFocus()
					applyVisual(true)
				elseif ALLOWED[keyCode] then
					setKey(keyCode.Name)
					isBinding = false
					active = false
					if connection then
						connection:Disconnect()
						connection = nil
					end
					inputBox:ReleaseFocus()
					applyVisual(true)
				end
			end
		end)
	end)
	inputBox.FocusLost:Connect(function()
		if isBinding then
			isBinding = false
			if connection then
				connection:Disconnect()
				connection = nil
			end
			currentKey = previousKey
			if currentKey and currentKey ~= "" then
				inputBox.Text = string.upper(currentKey)
			else
				inputBox.Text = ""
			end
		end
		active = false
		applyVisual(true)
	end)
	setKey(default)
	applyVisual(false)

	local function disconnectAll()
		if pressToken then
			KeybindDispatcher.Unregister(pressToken)
			pressToken = nil
		end
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end
	row.Destroying:Connect(disconnectAll)

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		label.TextColor3 = t.PrimaryTextColor or label.TextColor3
		local labelTransparency = labelRestTransparency(t)
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), labelTransparency)
		inputBox.TextColor3 = t.SecondaryTextColor or inputBox.TextColor3
		local textTransparency = t.SecondaryTextTransparency or 0.4
		inputBox.TextTransparency = textTransparency
		inputBox:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
		inputBox.PlaceholderColor3 = t.SecondaryTextColor or inputBox.PlaceholderColor3
		inputBox.BackgroundColor3 = t.InputBackgroundColor or inputBox.BackgroundColor3
		local rest = restTransparency(t)
		inputBox:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), rest)
		glow.Color = accentColor(t)
		glow:SetAttribute(UUID.Static("ThemeLive_Transparency"), 1)
		applyVisual(false)
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, row)
	ComponentAPI.Apply(self, {
		Root = row,
		Label = label,
		Name = name,
		Flag = Settings.Flag,
		Reset = resetInteraction,
		OnLockChanged = function(_, locked)
			if locked and inputBox:IsFocused() then
				inputBox:ReleaseFocus()
			end
		end,
		Methods = {
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
			GetBind = function()
				return currentKey
			end,
			SetBind = function(_, key)
				setKey(key)
			end,
			Destroy = function()
				disconnectAll()
				if unregisterTheme then
					unregisterTheme()
					unregisterTheme = nil
				end
				Tween.CancelAll(inputBox)
				Tween.CancelAll(glow)
				Tween.CancelAll(label)
				if row.Parent then
					row:Destroy()
				end
			end,
		},
	})
	return self
end
return Keybind
