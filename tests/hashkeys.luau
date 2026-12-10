--!strict
-- Rodustry: original file (GPL-3.0).
-- The keys and values in data/upstream/vectors/objectset.json and objectmap.json (tools/extract/Vectors.java's
-- hashJson): "i:5" is the Integer 5, "s:Aa" the String "Aa", "f:" and an int a Float by its bits (signed, as
-- Float.floatToRawIntBits gives them), and "n" null.

local hashkeys = {}

local scratch = buffer.create(4)

-- A float from its bits, an int.
function hashkeys.fromBits(bits: number): number
	buffer.writeu32(scratch, 0, bits % 4294967296)
	return buffer.readf32(scratch, 0)
end

function hashkeys.decode(text: string): any
	if text == "n" then
		return nil
	end
	local kind, rest = string.sub(text, 1, 1), string.sub(text, 3)
	if kind == "i" then
		return tonumber(rest)
	elseif kind == "f" then
		return hashkeys.fromBits(tonumber(rest) :: number)
	end
	return rest
end

function hashkeys.encode(x: any): string
	if x == nil then
		return "n"
	elseif type(x) == "number" then
		if x == math.floor(x) then
			return `i:{string.format("%d", x)}`
		end
		buffer.writef32(scratch, 0, x)
		return `f:{buffer.readi32(scratch, 0)}`
	end
	return `s:{x}`
end

-- The slots of a Luau array of n slots, nil as "n", joined as the vectors' arrays read.
function hashkeys.table(t: { any }, n: number): string
	local parts = table.create(n)
	for i = 1, n do
		parts[i] = hashkeys.encode(t[i])
	end
	return table.concat(parts, ", ")
end

return hashkeys
