--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Java enums. A translated enum is a frozen table of its constants, each a frozen { name, ordinal } with upstream's
-- name and 0-based ordinal, written out in upstream's order so it diffs against the Java:
--
--   local State = table.freeze({
--   	paused = JavaEnum.value("paused", 0),
--   	playing = JavaEnum.value("playing", 1),
--   })
--
-- Constants compare by identity, like Java's. JavaEnum.values gives them in ordinal order, as Java's values() does;
-- never iterate the enum table itself, whose order pairs() doesn't fix. (Not "Enum": that is Roblox's global, which
-- the purity scan bans from the pure layers.)

local JavaEnum = {}

export type Value = { name: string, ordinal: number }

function JavaEnum.value(name: string, ordinal: number): Value
	return table.freeze({ name = name, ordinal = ordinal })
end

-- The constants of an enum, by ordinal. Errors unless the ordinals are 0 to n - 1, each once.
function JavaEnum.values(enum: { [string]: Value }): { Value }
	local count = 0
	local out: { Value } = {}
	for _, value in enum do
		count += 1
		if out[value.ordinal + 1] ~= nil then
			error(`enum has two constants with ordinal {value.ordinal}`, 2)
		end
		out[value.ordinal + 1] = value
	end
	for i = 1, count do
		if out[i] == nil then
			error(`enum has no constant with ordinal {i - 1}`, 2)
		end
	end
	return out
end

return table.freeze(JavaEnum)
