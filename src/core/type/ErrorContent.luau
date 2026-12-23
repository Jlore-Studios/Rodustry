--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/ErrorContent.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Represents a blank type of content that has an error. Replaces anything that failed to parse.
local Content = require("../ctype/Content")
local ContentType = require("../ctype/ContentType")

local ErrorContent = setmetatable({}, Content)
ErrorContent.__index = ErrorContent

export type ErrorContent = any

function ErrorContent.new(): ErrorContent
	local self = setmetatable({}, ErrorContent) :: any
	Content.construct(self)
	return self
end

function ErrorContent.getContentType(_self: ErrorContent): ContentType.ContentType
	return ContentType.error
end

return ErrorContent
