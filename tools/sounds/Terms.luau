--!strict
-- Rodustry: original file (GPL-3.0).
-- data/sounds/terms.json: whose each of upstream's sounds and tracks is, and whether a place may use it. LICENSES.md says
-- how it was found out. An entry:
--
--   file      as SoundPack names it: "music/menu", "sounds/block/click"
--   use       "yes", "no" (its terms forbid it) or "unknown", which is a no until someone finds out
--   author    whose it is, by the source. None if nothing says so
--   license   under which terms
--   source    what says so
--   sha256    of the file that a yes is about, since another version of it can hold someone else's work
--
-- A pack takes a file of upstream's through allowed(), and nothing else.
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local json = require("../json")

local Terms = {}

export type Term = {
	file: string,
	use: "yes" | "no" | "unknown",
	author: string?,
	license: string?,
	source: string?,
	sha256: string?,
}

Terms.PATH = "data/sounds/terms.json"

function Terms.read(): { Term }
	return json.decode(fs.readFile(Terms.PATH))
end

-- What is wrong with an entry, or nil.
function Terms.problem(term: Term): string?
	if term.use ~= "yes" and term.use ~= "no" and term.use ~= "unknown" then
		return `{term.file}: use is {tostring(term.use)}`
	end
	local needs: { string } = if term.use == "yes"
		then { "author", "license", "source", "sha256" }
		elseif term.use == "no" then { "license", "source" }
		else {}
	for _, field in needs do
		local value = (term :: any)[field]
		if type(value) ~= "string" or string.match(value, "%S") == nil then
			return `{term.file}: a {term.use} without its {field}`
		end
	end
	if term.use == "yes" and string.match(term.sha256 :: string, "^%x+$") == nil then
		return `{term.file}: sha256 is no hash`
	end
	return nil
end

-- Whether a pack may take this file of upstream's: its entry is a sound yes, and is about these very bytes. Otherwise why not.
function Terms.allowed(terms: { Term }, file: string, bytes: string): (boolean, string?)
	for _, term in terms do
		if term.file == file then
			local problem = Terms.problem(term)
			if problem ~= nil then
				return false, problem
			elseif term.use ~= "yes" then
				return false, `{file}: its terms are {if term.use == "no" then "a no" else "unknown"}`
			elseif serde.hash("sha256", bytes) ~= term.sha256 then
				return false, `{file}: not the file that {Terms.PATH} is about`
			end
			return true, nil
		end
	end
	return false, `{file}: not in {Terms.PATH}`
end

return Terms
