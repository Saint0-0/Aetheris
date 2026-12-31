--[[
	Aetheris/Core/KeyScreenLayout.luau

	Pure layout and asset helpers for the loading/key card: background
	resolution, card scaling, wallpaper fit rectangles and the full-bleed
	backdrop/centred art-mark specs. Roblox-free so Lune can test it.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local KeyScreenLayout = {}

KeyScreenLayout.CARD_WIDTH = 780
KeyScreenLayout.KEY_HEIGHT = 400

local CARD_WIDTH = KeyScreenLayout.CARD_WIDTH
local KEY_HEIGHT = KeyScreenLayout.KEY_HEIGHT

local function isPositive(value)
	return type(value) == "number" and value == value and value > 0 and value ~= math.huge
end

function KeyScreenLayout.NormalizeAsset(value)
	local kind = type(value)
	if kind == "number" then
		if not isPositive(value) then
			return nil
		end
		return "rbxassetid://" .. tostring(math.floor(value))
	end
	if kind ~= "string" then
		return nil
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	if trimmed == "" then
		return nil
	end
	if string.match(trimmed, "^%d+$") then
		return "rbxassetid://" .. trimmed
	end
	return trimmed
end

function KeyScreenLayout.ResolveBackground(options, keyConfig)
	if type(options) == "table" and options.Background ~= nil then
		return KeyScreenLayout.NormalizeAsset(options.Background)
	end
	if type(keyConfig) == "table" then
		return KeyScreenLayout.NormalizeAsset(keyConfig.Background)
	end
	return nil
end

function KeyScreenLayout.cardScaleFor(size, uiScale)
	local x = size and size.X or 1200
	local y = size and size.Y or 800
	local compact = x < 1000
	local widthShare = compact and 0.92 or 0.62
	local heightShare = compact and 0.8 or 0.78
	local raw = math.min(x * widthShare / CARD_WIDTH, y * heightShare / KEY_HEIGHT)
	local base = math.min(raw, 1.28)
	local fit = math.min((x - 32) / CARD_WIDTH, (y - 32) / KEY_HEIGHT)
	return math.clamp(base * (uiScale or 1), 0.55, math.max(0.55, fit))
end

function KeyScreenLayout.FitRect(boundsW, boundsH, imageW, imageH)
	if not (isPositive(boundsW) and isPositive(boundsH) and isPositive(imageW) and isPositive(imageH)) then
		return { X = 0, Y = 0, Width = 0, Height = 0, Scale = 0 }
	end
	local scale = math.min(boundsW / imageW, boundsH / imageH)
	local width = imageW * scale
	local height = imageH * scale
	return {
		X = (boundsW - width) / 2,
		Y = (boundsH - height) / 2,
		Width = width,
		Height = height,
		Scale = scale,
	}
end

KeyScreenLayout.BackdropSpec = {
	AnchorPoint = { X = 0, Y = 0 },
	Position = { XScale = 0, YScale = 0, XOffset = 0, YOffset = 0 },
	Size = { XScale = 1, YScale = 1, XOffset = 0, YOffset = 0 },
	ScaleType = "Crop",
}

KeyScreenLayout.ArtMarkSpec = {
	AnchorPoint = { X = 0.5, Y = 0.5 },
	Position = { XScale = 0.5, YScale = 0.5, XOffset = 0, YOffset = 0 },
	SizeScale = 0.72,
	ScaleType = "Fit",
}

return KeyScreenLayout
