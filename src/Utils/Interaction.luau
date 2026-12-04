--[[
	Aetheris/Utils/Interaction.luau

	Tracks transient hover and press visuals per interactive root and settles
	them before a fade captures a subtree. Without that, a mid-flight flash or
	held scale would be restored as the resting look.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Interaction = {}

local UserInputService = game:GetService("UserInputService")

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

-- A hidden TextBox keeps focus and swallows input, so blur it before resetting.
local function releaseFocusUnder(root)
	local focused = UserInputService:GetFocusedTextBox()
	if focused and (focused == root or focused:IsDescendantOf(root)) then
		focused:ReleaseFocus()
	end
end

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

function Interaction.GetDebugStats()
	local registered = 0
	for _ in pairs(resets) do
		registered += 1
	end
	return { Registered = registered }
end

return Interaction
