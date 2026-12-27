--[[
	Aetheris/Utils/LayoutBatch.luau

	Coalesces layout-dependent updates. Every queued measure runs before any
	apply, so a component writing its geometry cannot force a synchronous
	layout inside another component's measurement. A hold pauses normal work
	(such as a live resize drag) while urgent entries keep running.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local LayoutBatch = {}

local queue = {}
local urgentQueue = {}
local queued = setmetatable({}, { __mode = "k" })
local flushQueued = false
local urgentQueued = false
local holds = {}
local holdCount = 0

local function run(batch)
	-- Clear every key up front so one failing callback cannot leave the rest
	-- blocked from re-enqueueing.
	for i = 1, #batch do
		queued[batch[i][1]] = nil
	end
	local results = {}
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

local function flush()
	flushQueued = false
	if holdCount > 0 then
		return
	end
	local batch = queue
	queue = {}
	run(batch)
end

local function flushUrgent()
	urgentQueued = false
	local batch = urgentQueue
	urgentQueue = {}
	run(batch)
end

local function schedule()
	if flushQueued or holdCount > 0 or #queue == 0 then
		return
	end
	flushQueued = true
	task.defer(flush)
end

-- key: stable table identity for deduplication; measure returns a plan or nil;
-- apply receives the plan once all measures have finished. An urgent entry
-- ignores holds.
function LayoutBatch.Enqueue(key, measure, apply, urgent)
	if queued[key] then
		return
	end
	queued[key] = true
	if urgent then
		urgentQueue[#urgentQueue + 1] = { key, measure, apply }
		if not urgentQueued then
			urgentQueued = true
			task.defer(flushUrgent)
		end
		return
	end
	queue[#queue + 1] = { key, measure, apply }
	schedule()
end

function LayoutBatch.Hold(owner)
	if owner == nil or holds[owner] then
		return
	end
	holds[owner] = true
	holdCount += 1
end

function LayoutBatch.Release(owner)
	if owner == nil or not holds[owner] then
		return
	end
	holds[owner] = nil
	holdCount -= 1
	if holdCount == 0 then
		schedule()
	end
end

return LayoutBatch
