--[[
	Aetheris/Utils/LayoutBatch.luau

	Coalesces layout-dependent updates. Every queued measure runs before any
	apply, so a component writing its geometry cannot force a synchronous
	layout inside another component's measurement.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local LayoutBatch = {}

local queue = {}
local queued = setmetatable({}, { __mode = "k" })
local flushQueued = false

local function flush()
	flushQueued = false
	local batch = queue
	queue = {}
	local results = {}
	-- Clear every key up front so one failing callback cannot leave the rest
	-- blocked from re-enqueueing.
	for i = 1, #batch do
		queued[batch[i][1]] = nil
	end
	for i = 1, #batch do
		local ok, plan = pcall(batch[i][2])
		if ok then
			results[i] = plan
		else
			warn("[Aetheris] LayoutBatch measure failed: " .. tostring(plan))
		end
	end
	for i = 1, #batch do
		local plan = results[i]
		if plan ~= nil then
			local ok, err = pcall(batch[i][3], plan)
			if not ok then
				warn("[Aetheris] LayoutBatch apply failed: " .. tostring(err))
			end
		end
	end
end

-- key: stable table identity for deduplication; measure returns a plan or nil;
-- apply receives the plan once all measures have finished.
function LayoutBatch.Enqueue(key, measure, apply)
	if queued[key] then
		return
	end
	queued[key] = true
	queue[#queue + 1] = { key, measure, apply }
	if not flushQueued then
		flushQueued = true
		task.defer(flush)
	end
end

return LayoutBatch
