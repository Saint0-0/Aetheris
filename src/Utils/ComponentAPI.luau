--[[
	Aetheris/Utils/ComponentAPI.luau

	Shared public surface for every component: SetName, SetVisible, GetVisible
	and a fallback Destroy. Methods carries component-unique API so each file
	declares its surface once.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ComponentAPI = {}
local UUID = require("./UUID")
local Interaction = require("./Interaction")
local Lockable = require("./Lockable")

local function resolve(me, value)
	if type(value) == "function" then
		return value(me)
	end
	return value
end

function ComponentAPI.Apply(component, opts)
	opts = opts or {}
	local root = opts.Root
	local label = opts.Label
	local name = opts.Name
	local children = opts.Children

	if name ~= nil then
		component._name = name
	end

	-- Flag keeps a saved config key stable when the label is renamed.
	if opts.Flag ~= nil and tostring(opts.Flag) ~= "" then
		component._flag = tostring(opts.Flag)
	end

	local resolvedRoot = resolve(component, root)
	if typeof(resolvedRoot) == "Instance" then
		resolvedRoot:SetAttribute(UUID.Static("IsComponentContainer"), true)
	end

	if opts.Reset and typeof(resolvedRoot) == "Instance" then
		Interaction.Register(resolvedRoot, function()
			opts.Reset(component)
		end)
	end

	local setName = function(me, newName)
		me._name = newName
		if opts.OnName then
			opts.OnName(me, newName)
		elseif label then
			label.Text = newName
		end
	end
	component.SetName = setName

	if label and not opts.OnName and name ~= nil then
		label.Text = name
	end

	local setVisible = function(me, visible)
		if children then
			for _, child in ipairs(resolve(me, children) or {}) do
				if child.SetVisible then
					child:SetVisible(visible)
				end
			end
			return
		end
		local target = resolve(me, root)
		if target then
			target.Visible = visible
		end
	end
	component.SetVisible = setVisible
	component.GetVisible = function(me)
		if children then
			local first = (resolve(me, children) or {})[1]
			return first ~= nil and first:GetVisible() or false
		end
		local target = resolve(me, root)
		return target ~= nil and target.Visible or false
	end

	local methods = opts.Methods
	if methods then
		for key, fn in pairs(methods) do
			component[key] = fn
		end
	end

	if not component.Destroy then
		component.Destroy = function(me)
			local target = resolve(me, root)
			if target and target.Parent then
				target:Destroy()
			end
		end
	end
	local destroyComponent = component.Destroy
	component.Destroy = function(me, ...)
		Lockable.Detach(me)
		return destroyComponent(me, ...)
	end

	if opts.Lock ~= false then
		Lockable.Attach(component, {
			Root = resolvedRoot,
			Style = opts.LockStyle,
			Parent = opts.Parent,
			OnLockChanged = opts.OnLockChanged,
		})
	end

	return component
end

return ComponentAPI
