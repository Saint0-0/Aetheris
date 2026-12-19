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

function PopupSurface.Corner(container, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or PopupSurface.CORNER_SHELL)
	corner.Parent = container
	return corner
end

-- Shared responsive shell (Round 71, parity with UINotification): the popup is centered,
-- its width is 61.1% of the popup layer, its height fits its content, and the constraint
-- keeps it between 320 and 368 px wide and at most 480 px tall. Content owns the height.
function PopupSurface.FitShell(popup)
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.Position = UDim2.fromScale(0.5, 0.5)
	popup.AutomaticSize = Enum.AutomaticSize.Y
	popup.Size = UDim2.fromScale(0.611, 0)
	local constraint = Instance.new("UISizeConstraint")
	constraint.MinSize = Vector2.new(320, 0)
	constraint.MaxSize = Vector2.new(368, 480)
	constraint.Parent = popup
	return constraint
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
