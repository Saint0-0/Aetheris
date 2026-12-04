--[[
	Aetheris/Utils/Interaction.luau

	Tracks transient hover and press visuals per interactive root. A fade
	captures the current look of a subtree before hiding it, so an interaction
	that was mid-flight (a click flash, a held scale) would otherwise be
	captured as the resting value and restored that way. TreeFade asks this
	module to settle those states before every capture.

	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Interaction = {}

local UserInputService = game:GetService("UserInputService")

-- root -> reset closure. Weak keys alone would not break the closure/root
-- cycle, so the Destroying hook drops the entry explicitly.
local resets = setmetatable({}, { __mode = "k" })

function Interaction.Register(root, reset)
	if not root or type(reset) ~= "function" then
		return
	end
	resets[root] = reset
	root.Destroying:Connect(function()
		resets[root] = nil
	end)
end

local function resetOne(root)
	local reset = resets[root]
	if reset then
		reset()
	end
end

-- A hidden field keeps keyboard focus, so it would reapply its focus look and
-- swallow keystrokes after a restore. Blur it before the resets settle visuals.
local function releaseFocusUnder(root)
	local focused = UserInputService:GetFocusedTextBox()
	if focused and (focused == root or focused:IsDescendantOf(root)) then
		focused:ReleaseFocus()
	end
end

-- Resets every registered root at or below this subtree.
function Interaction.ResetUnder(root)
	if not root then
		return
	end
	releaseFocusUnder(root)
	resetOne(root)
	for _, descendant in ipairs(root:GetDescendants()) do
		resetOne(descendant)
	end
end

-- Debug-only snapshot for the benchmark: how many roots currently hold a
-- reset. Entries must return to baseline after their roots are destroyed.
function Interaction.GetDebugStats()
	local registered = 0
	for _ in pairs(resets) do
		registered += 1
	end
	return { Registered = registered }
end

return Interaction
