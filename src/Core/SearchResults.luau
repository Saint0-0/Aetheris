--[[
	Aetheris/Core/SearchResults.luau

	Pure helpers for search match summaries and cross-page status text. Kept
	free of Roblox types so Lune tests can cover aggregation and RichText escaping.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local SearchResults = {}

function SearchResults.Matches(base, query)
	if type(base) ~= "string" then
		return false
	end
	local lower = string.lower(tostring(query or ""))
	if lower == "" then
		return false
	end
	return string.find(string.lower(base), lower, 1, true) ~= nil
end

function SearchResults.AddMatch(list, section, label)
	if type(list) ~= "table" then
		return false
	end
	section = tostring(section or "")
	label = tostring(label or "")
	for _, entry in ipairs(list) do
		if entry.Section == section and entry.Label == label then
			return false
		end
	end
	list[#list + 1] = { Section = section, Label = label }
	return true
end

function SearchResults.CountMatches(list)
	if type(list) ~= "table" then
		return 0
	end
	return #list
end

function SearchResults.Others(pages, ownName)
	local out = {}
	if type(pages) ~= "table" then
		return out
	end
	for _, page in ipairs(pages) do
		if type(page) == "table" and page.Name ~= ownName then
			local matches = {}
			if type(page.Matches) == "table" then
				for _, entry in ipairs(page.Matches) do
					if type(entry) == "table" then
						matches[#matches + 1] = {
							Section = tostring(entry.Section or ""),
							Label = tostring(entry.Label or ""),
						}
					end
				end
			end
			if #matches > 0 then
				out[#out + 1] = {
					Name = tostring(page.Name or ""),
					Matches = matches,
				}
			end
		end
	end
	return out
end

function SearchResults.EscapeRich(value)
	local text = tostring(value or "")
	text = string.gsub(text, "&", "&amp;")
	text = string.gsub(text, "<", "&lt;")
	text = string.gsub(text, ">", "&gt;")
	return text
end

function SearchResults.BuildHighlight(base, query, hex)
	if type(base) ~= "string" or base == "" then
		return nil
	end
	local lower = string.lower(tostring(query or ""))
	if lower == "" then
		return nil
	end
	local baseLower = string.lower(base)
	if not string.find(baseLower, lower, 1, true) then
		return nil
	end
	hex = hex or "#60A5FA"
	local out = {}
	local pos = 1
	while true do
		local startPos, endPos = string.find(baseLower, lower, pos, true)
		if not startPos then
			out[#out + 1] = SearchResults.EscapeRich(string.sub(base, pos))
			break
		end
		out[#out + 1] = SearchResults.EscapeRich(string.sub(base, pos, startPos - 1))
		out[#out + 1] = '<font color="'
			.. hex
			.. '">'
			.. SearchResults.EscapeRich(string.sub(base, startPos, endPos))
			.. "</font>"
		pos = endPos + 1
	end
	return table.concat(out)
end

local function resultWord(count)
	if count == 1 then
		return "result"
	end
	return "results"
end

function SearchResults.Status(query, ownCount, others)
	local raw = tostring(query or "")
	if raw == "" then
		return nil
	end
	ownCount = math.max(0, math.floor(tonumber(ownCount) or 0))
	local pages = {}
	if type(others) == "table" then
		for _, item in ipairs(others) do
			if type(item) == "table" then
				local count = SearchResults.CountMatches(item.Matches)
				if count > 0 then
					pages[#pages + 1] = {
						Name = tostring(item.Name or ""),
						Count = count,
					}
				end
			end
		end
	end
	local otherCount = 0
	for _, item in ipairs(pages) do
		otherCount += item.Count
	end
	local total = ownCount + otherCount
	local quoted = 'Search "' .. raw .. '"'
	if total == 0 then
		return quoted .. " - no results"
	end
	local matchedPages = #pages + if ownCount > 0 then 1 else 0
	if matchedPages >= 2 then
		return string.format("%s - showing results from multiple pages (%d %s)", quoted, total, resultWord(total))
	end
	if ownCount > 0 then
		return string.format("%s - %d %s on this page", quoted, ownCount, resultWord(ownCount))
	end
	local other = pages[1]
	if other.Name ~= "" then
		return string.format("%s - %d %s on %s", quoted, other.Count, resultWord(other.Count), other.Name)
	end
	return string.format("%s - %d %s on another page", quoted, other.Count, resultWord(other.Count))
end

return SearchResults
