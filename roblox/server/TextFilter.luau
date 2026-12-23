--!strict
-- Rodustry: original file (GPL-3.0).
-- Every text a player wrote and another will see goes through here: chat, message blocks, what processors print, the
-- names of maps and schematics. Roblox requires it. The hook does the filtering, and defaults to Roblox's own; a host
-- can set another.
--
-- A text that can't be filtered isn't shown: its readers get HIDDEN instead. The writer's own copy is filtered too, so
-- that they see what the others do. A text that becomes part of the world, which is one for all its players, is filtered
-- for everyone at once (forAll). What the filter refuses there never gets into the world.
local TextService = game:GetService("TextService")

local TextFilter = {}
TextFilter.__index = TextFilter

-- What stands in for a text that couldn't be filtered.
TextFilter.HIDDEN = "[ text hidden ]"

-- Filters a text for one reader, or for everyone if there is none. It may yield, and may error.
export type Hook = (text: string, authorId: number, readerId: number?) -> string

-- Texts by a player are filtered once for all their readers, so Roblox's filter is asked once and its result kept for
-- the readers of the same text that follow.
local function robloxHook(): Hook
	local lastText: string?, lastAuthor: number?, lastResult: any = nil, nil, nil
	return function(text: string, authorId: number, readerId: number?): string
		local result = lastResult
		if result == nil or lastText ~= text or lastAuthor ~= authorId then
			result = TextService:FilterStringAsync(text, authorId, Enum.TextFilterContext.PublicChat)
			lastText, lastAuthor, lastResult = text, authorId, result
		end
		if readerId == nil then
			return result:GetNonChatStringForBroadcastAsync()
		end
		return result:GetNonChatStringForUserAsync(readerId)
	end
end

export type TextFilter = typeof(setmetatable({} :: { hook: Hook }, TextFilter))

function TextFilter.new(hook: Hook?): TextFilter
	return setmetatable({ hook = hook or robloxHook() }, TextFilter)
end

-- What a reader may see of a text. Yields.
function TextFilter.forReader(self: TextFilter, text: string, authorId: number, readerId: number): string
	-- Nothing to filter.
	if string.match(text, "^%s*$") ~= nil then
		return text
	end
	local ok, filtered = pcall(self.hook, text, authorId, readerId)
	if not ok or type(filtered) ~= "string" then
		return TextFilter.HIDDEN
	end
	return filtered
end

-- What everyone may see of a text, or nil if it can't be filtered now. Yields.
function TextFilter.forAll(self: TextFilter, text: string, authorId: number): string?
	if string.match(text, "^%s*$") ~= nil then
		return text
	end
	local ok, filtered = pcall(self.hook, text, authorId)
	return if ok and type(filtered) == "string" then filtered else nil
end

return TextFilter
