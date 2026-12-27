--[[
	Aetheris/Components/Dropdown.luau

	Button that opens a modal popup for single or multi item selection. The
	popup is PopUps/DropdownPopUp, created lazily via ShowDropdownPopup.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local IconProvider = require("../Utils/IconProvider")
local Constants = require("../Constants")
local Tween = require("../Utils/Tween")
local ThemeManager = require("../Themes/ThemeManager")
local ActiveTheme = require("../Themes/ActiveTheme")
local ComponentRow = require("./ComponentRow")
local ComponentAPI = require("../Utils/ComponentAPI")
local Lockable = require("../Utils/Lockable")
local UUID = require("../Utils/UUID")
local Dropdown = {}
Dropdown.__index = Dropdown
local _counter = 0
local ICON_IN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ICON_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CHEVRON_REST = 0.5
local CHEVRON_HOVER = 0
local CHEVRON_FLASH = 0.1
local OVERLAY_REST = 1
local OVERLAY_FLASH = 0.15
function Dropdown.new(parent, Settings, ShowPopup, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, Dropdown)
	self._theme = theme
	_counter = _counter + 1
	local name = Settings.Name or "Dropdown"
	self._id = name .. _counter
	local items = Settings.Items or {}
	local default = Settings.Default or {}
	local maxItems = Settings.MaxItemsChoosable or math.huge
	local callback = Settings.Callback or function() end
	local row, label = ComponentRow.new(parent, {
		Name = name,
		RowName = name .. "Dropdown",
		Theme = theme,
		Clickable = false,
		LabelWidth = 0.48591,
		LabelPosition = UDim2.new(0, 10, 0.5, 0),
		BackgroundColor = (theme and theme.ComponentBackgroundColor),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		CornerRadius = 6,
		ComponentContainer = true,
		BindLabelColor = false,
		BindLabelTransparency = false,
	})
	label.ZIndex = 2
	label.TextColor3 = (theme and theme.PrimaryTextColor) or Color3.fromRGB(255, 255, 255)
	label.TextTransparency = (theme and theme.PrimaryTextTransparency) or 0.45
	label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), label.TextTransparency)
	local surface = Instance.new("Frame")
	surface.Name = UUID.Static("ButtonSurface")
	surface.BorderSizePixel = 0
	surface.BackgroundColor3 = (theme and theme.ComponentBackgroundColor) or Color3.fromRGB(31, 32, 34)
	surface.BackgroundTransparency = (theme and theme.ComponentBackgroundTransparency) or 0.985
	surface:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), surface.BackgroundTransparency)
	surface.AnchorPoint = Vector2.new(0.5, 0.5)
	surface.Size = UDim2.fromScale(1, 1)
	surface.Position = UDim2.fromScale(0.5, 0.5)
	surface.Parent = row
	local surfaceCorner = Instance.new("UICorner")
	surfaceCorner.CornerRadius = UDim.new(0, 6)
	surfaceCorner.Parent = surface
	local surfaceScale = Instance.new("UIScale")
	surfaceScale.Scale = 1
	surfaceScale.Parent = surface
	local buttonColor = Instance.new("Frame")
	buttonColor.Name = UUID.Static("ButtonColor")
	buttonColor.BorderSizePixel = 0
	buttonColor.BackgroundColor3 = (theme and theme.PrimaryColor) or Color3.fromRGB(13, 44, 177)
	buttonColor.BackgroundTransparency = OVERLAY_REST
	buttonColor.AnchorPoint = Vector2.new(0.5, 0.5)
	buttonColor.Size = UDim2.fromScale(1, 1)
	buttonColor.Position = UDim2.fromScale(0.5, 0.5)
	buttonColor.Parent = surface
	local colorCorner = Instance.new("UICorner")
	colorCorner.CornerRadius = UDim.new(0, 6)
	colorCorner.Parent = buttonColor
	local interact = Instance.new("TextButton")
	interact.Name = UUID.Static("Interact")
	interact.BorderSizePixel = 0
	interact.TextSize = 14
	interact.TextColor3 = Color3.fromRGB(0, 0, 0)
	interact.BackgroundTransparency = 1
	interact.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
	interact.Size = UDim2.fromScale(1, 1)
	interact.Text = ""
	interact.ZIndex = 3
	interact.Parent = row
	local dropdownImage = Instance.new("ImageLabel")
	dropdownImage.Name = UUID.Static("DropdownImage")
	dropdownImage.BorderSizePixel = 0
	dropdownImage.BackgroundTransparency = 1
	dropdownImage.ImageTransparency = CHEVRON_REST
	dropdownImage.AnchorPoint = Vector2.new(1, 0.5)
	IconProvider.Apply(dropdownImage, "chevron-down")
	dropdownImage.ImageColor3 = (theme and theme.AccentColor)
	dropdownImage.Size = UDim2.fromOffset(14, 14)
	dropdownImage.Position = UDim2.new(1, -20, 0.5, 0)
	dropdownImage.ZIndex = 2
	dropdownImage.Parent = row
	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = UUID.Static("SelectedValues")
	valueLabel.BorderSizePixel = 0
	valueLabel.BackgroundTransparency = 1
	valueLabel.AnchorPoint = Vector2.new(1, 0.5)
	valueLabel.Size = UDim2.new(0.5, -46, 1, 0)
	valueLabel.Position = UDim2.new(1, -40, 0.5, 0)
	valueLabel.FontFace = Constants.Font(Enum.FontWeight.Medium)
	valueLabel.TextSize = 13
	valueLabel.TextWrapped = false
	valueLabel.TextTruncate = Enum.TextTruncate.AtEnd
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	valueLabel.TextColor3 = (theme and theme.SecondaryTextColor) or Color3.fromRGB(255, 255, 255)
	valueLabel.TextTransparency = (theme and theme.SecondaryTextTransparency) or 0.4
	valueLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), valueLabel.TextTransparency)
	valueLabel.ZIndex = 2
	valueLabel.Text = ""
	valueLabel.Parent = row
	local selectedItems = {}
	for _, value in ipairs(default) do
		for _, item in ipairs(items) do
			if item.value == value then
				table.insert(selectedItems, { name = item.name, value = item.value })
				break
			end
		end
	end
	local function refreshValues()
		local names = {}
		for _, item in ipairs(selectedItems) do
			names[#names + 1] = item.name
		end
		valueLabel.Text = table.concat(names, ", ")
	end
	refreshValues()
	local popupInstance = nil
	local function openPopup()
		if self:IsLocked() then
			return
		end
		if popupInstance and popupInstance.IsOpen then
			return
		end
		if not ShowPopup then
			warn("[Dropdown] ShowPopup function not provided")
			return
		end
		local defaultValues = {}
		for _, item in ipairs(selectedItems) do
			table.insert(defaultValues, item.value)
		end
		popupInstance = ShowPopup(self._id, {
			Title = name,
			Items = items,
			Default = defaultValues,
			MaxItemsChoosable = maxItems,
			Theme = ActiveTheme.theme or self._theme,
			OnConfirm = function(selected)
				if self:IsLocked() then
					popupInstance = nil
					return
				end
				selectedItems = selected
				refreshValues()
				if callback and Lockable.CanNotify(self) then
					callback(selectedItems)
				end
				popupInstance = nil
			end,
			OnCancel = function()
				popupInstance = nil
			end,
		})
		if popupInstance and not popupInstance.IsOpen then
			popupInstance:Open()
		end
	end
	local isHovered = false
	local bounceToken = 0
	local function restTransparency(t)
		return (t and t.ComponentBackgroundTransparency) or 0.985
	end
	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		row.BackgroundColor3 = t.ComponentBackgroundColor or row.BackgroundColor3
		surface.BackgroundColor3 = t.ComponentBackgroundColor or surface.BackgroundColor3
		local rest = restTransparency(t)
		Tween.CancelProperty(surface, "BackgroundTransparency")
		surface.BackgroundTransparency = rest
		surface:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), rest)
		buttonColor.BackgroundColor3 = t.PrimaryColor or buttonColor.BackgroundColor3
		Tween.CancelProperty(buttonColor, "BackgroundTransparency")
		buttonColor.BackgroundTransparency = OVERLAY_REST
		label.TextColor3 = t.PrimaryTextColor or Color3.fromRGB(255, 255, 255)
		local textTransparency = t.PrimaryTextTransparency or 0.45
		label.TextTransparency = textTransparency
		label:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), textTransparency)
		dropdownImage.ImageColor3 = t.AccentColor or dropdownImage.ImageColor3
		Tween.CancelProperty(dropdownImage, "ImageTransparency")
		dropdownImage.ImageTransparency = isHovered and CHEVRON_HOVER or CHEVRON_REST
		valueLabel.TextColor3 = t.SecondaryTextColor or Color3.fromRGB(255, 255, 255)
		local secondaryTransparency = t.SecondaryTextTransparency or 0.4
		valueLabel.TextTransparency = secondaryTransparency
		valueLabel:SetAttribute(UUID.Static("ThemeLive_TextTransparency"), secondaryTransparency)
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, row)
	local function resetInteraction()
		isHovered = false
		bounceToken += 1
		Tween.CancelAll(row)
		Tween.CancelAll(surface)
		Tween.CancelAll(surfaceScale)
		Tween.CancelAll(buttonColor)
		Tween.CancelAll(dropdownImage)
		surfaceScale.Scale = 1
		surface.BackgroundTransparency = restTransparency(theme)
		buttonColor.BackgroundTransparency = OVERLAY_REST
		dropdownImage.ImageTransparency = CHEVRON_REST
	end
	local function playClickFeedback()
		bounceToken += 1
		local token = bounceToken
		Tween.Play(surfaceScale, "PressIn", { Scale = 0.96 })
		task.delay(0.08, function()
			if bounceToken ~= token or not row.Parent then
				return
			end
			Tween.Play(surfaceScale, "PressOut", { Scale = 1 })
		end)
		Tween.CancelProperty(buttonColor, "BackgroundTransparency")
		Tween.CancelProperty(dropdownImage, "ImageTransparency")
		Tween.Play(buttonColor, "Click", { BackgroundTransparency = OVERLAY_FLASH })
		Tween.Play(dropdownImage, "Click", { ImageTransparency = CHEVRON_FLASH })
		task.delay(0.12, function()
			if bounceToken ~= token or not row.Parent then
				return
			end
			Tween.Play(buttonColor, "Release", { BackgroundTransparency = OVERLAY_REST })
			Tween.Play(dropdownImage, "Smooth", {
				ImageTransparency = isHovered and CHEVRON_HOVER or CHEVRON_REST,
			})
		end)
	end
	-- Bind only the interact button to avoid a double fire from row.InputBegan.
	interact.MouseButton1Click:Connect(function()
		if self:IsLocked() then
			return
		end
		playClickFeedback()
		openPopup()
	end)
	interact.MouseEnter:Connect(function()
		isHovered = true
		Tween.CancelProperty(dropdownImage, "ImageTransparency")
		Tween.Play(dropdownImage, ICON_IN, { ImageTransparency = CHEVRON_HOVER })
	end)
	interact.MouseLeave:Connect(function()
		isHovered = false
		Tween.CancelProperty(dropdownImage, "ImageTransparency")
		Tween.Play(dropdownImage, ICON_OUT, { ImageTransparency = CHEVRON_REST })
	end)
	self.Destroy = function()
		if popupInstance and popupInstance.IsOpen then
			pcall(function()
				popupInstance:Close()
			end)
			popupInstance = nil
		end
		if unregisterTheme then
			unregisterTheme()
			unregisterTheme = nil
		end
		bounceToken += 1
		Tween.CancelAll(row)
		Tween.CancelAll(surface)
		Tween.CancelAll(surfaceScale)
		Tween.CancelAll(buttonColor)
		Tween.CancelAll(dropdownImage)
		if row and row.Parent then
			row:Destroy()
		end
	end
	ComponentAPI.Apply(self, {
		Root = row,
		Label = label,
		Name = name,
		Flag = Settings.Flag,
		Reset = resetInteraction,
		OnLockChanged = function(_, locked)
			if locked and popupInstance then
				local popup = popupInstance
				popupInstance = nil
				if popup.IsOpen then
					pcall(function()
						popup:Close()
					end)
				end
			end
		end,
		Methods = {
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
			GetSelected = function()
				return selectedItems
			end,
			GetValues = function()
				return selectedItems
			end,
			SetValues = function(_, newItems, keepSelection)
				items = type(newItems) == "table" and newItems or {}
				local valid = {}
				if keepSelection then
					for _, sel in ipairs(selectedItems) do
						for _, item in ipairs(items) do
							if item.value == sel.value then
								table.insert(valid, { name = item.name, value = item.value })
								break
							end
						end
					end
				end
				selectedItems = valid
				refreshValues()
			end,
			SetValue = function(_, value, silent)
				local wanted = type(value) == "table" and value or { value }
				selectedItems = {}
				for _, item in ipairs(items) do
					for _, w in ipairs(wanted) do
						if item.value == w then
							table.insert(selectedItems, { name = item.name, value = item.value })
							break
						end
					end
				end
				refreshValues()
				if not silent and callback and Lockable.CanNotify(self) then
					callback(selectedItems)
				end
			end,
			OpenPopup = openPopup,
		},
	})
	return self
end
return Dropdown
