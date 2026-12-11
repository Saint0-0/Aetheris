--[[
	Aetheris/Utils/PopupSurface.luau

	One definition of a popup shell: the white multiply wash that gives a panel
	depth, and the 1 px rim that stops it melting into the wallpaper. Every popup
	used to carry its own copy of the wash; they now share this.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local UUID = require("./UUID")
local Tween = require("./Tween")

local PopupSurface = {}

-- CanvasGroup transparency does not reach UIStroke or UIShadow, so a closing
-- popup leaves its rims and glows floating until Visible flips to false. Every
-- popup calls ChromeOut before its group fade and ChromeIn after its open
-- tween; the snapshot is what the shell looked like at close time.
local chromeSnapshots = setmetatable({}, { __mode = "k" })

PopupSurface.FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
PopupSurface.CORNER_SHELL = 12
PopupSurface.RIM_TRANSPARENCY = 0.85

local function luminance(color)
	return color.R * 0.299 + color.G * 0.587 + color.B * 0.114
end

-- A white multiply gradient: darker at the top, pure white at the bottom. The
-- popup's own BackgroundColor3 supplies the hue, so this works on any theme.
function PopupSurface.StampWash(gradient, theme)
	local base = (theme and theme.PopupBackgroundColor) or PopupSurface.FALLBACK_POPUP
	local top = if luminance(base) < 0.5 then 0.9 else 0.96
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(top, top, top)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
end

-- A hairline edge on the panel. PopupTextColor is near-white on dark themes and
-- near-black on light ones, which is the right direction in both cases; the
-- theme binding keeps it right when the user switches themes.
function PopupSurface.Rim(container, theme, opts)
	opts = opts or {}
	local stroke = Instance.new("UIStroke")
	stroke.Name = UUID.Static("PopupRim")
	stroke.Thickness = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Transparency = opts.Transparency or PopupSurface.RIM_TRANSPARENCY
	stroke.Color = (theme and theme.PopupTextColor) or Color3.fromRGB(255, 255, 255)
	stroke:SetAttribute(UUID.Static("PageFadeBase"), stroke.Transparency)
	stroke.Parent = container
	ThemeManager.BindColor(stroke, "Color", "PopupTextColor")
	return stroke
end

function PopupSurface.Corner(container, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or PopupSurface.CORNER_SHELL)
	corner.Parent = container
	return corner
end

-- Records every visible stroke and shadow on the shell, then fades them out in
-- step with the group fade that follows.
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

-- Puts the strokes and shadows back the way they looked before the close, so
-- the open tween starts from a complete shell instead of fading in rimless.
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
