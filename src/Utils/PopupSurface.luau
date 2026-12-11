--[[
	Aetheris/Utils/PopupSurface.luau

	One definition of a popup shell: the white multiply wash that gives a panel
	depth. Popups carry no rim, so the wash, the surface colour and the corner
	radius are all the chrome there is.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("./Tween")

local PopupSurface = {}

-- CanvasGroup transparency does not reach UIStroke or UIShadow, so popups fade those by hand.
local chromeSnapshots = setmetatable({}, { __mode = "k" })

PopupSurface.FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
PopupSurface.CORNER_SHELL = 12

local function luminance(color)
	return color.R * 0.299 + color.G * 0.587 + color.B * 0.114
end

-- A white multiply gradient: the popup's own colour supplies the hue, so it works on any theme.
function PopupSurface.StampWash(gradient, theme)
	local base = (theme and theme.PopupBackgroundColor) or PopupSurface.FALLBACK_POPUP
	local top = if luminance(base) < 0.5 then 0.9 else 0.96
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(top, top, top)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
end

function PopupSurface.Corner(container, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or PopupSurface.CORNER_SHELL)
	corner.Parent = container
	return corner
end

function PopupSurface.ChromeOut(root, style)
	if not root then
		return
	end
	local snapshot = {}
	for _, item in ipairs(root:GetDescendants()) do
		if item:IsA("UIStroke") or item:IsA("UIShadow") then
			local transparency = item.Transparency
			if transparency < 1 then
				snapshot[#snapshot + 1] = { object = item, transparency = transparency }
			end
		end
	end
	chromeSnapshots[root] = snapshot
	for _, entry in ipairs(snapshot) do
		Tween.Play(entry.object, style or "Fast", { Transparency = 1 })
	end
end

function PopupSurface.ChromeIn(root, style)
	if not root then
		return
	end
	local snapshot = chromeSnapshots[root]
	if not snapshot then
		return
	end
	chromeSnapshots[root] = nil
	for _, entry in ipairs(snapshot) do
		if entry.object.Parent then
			Tween.Play(entry.object, style or "Fast", { Transparency = entry.transparency })
		end
	end
end

return PopupSurface
