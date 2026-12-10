--!strict
-- Rodustry: original file (GPL-3.0).
-- Assertions for the specs. Each errors with a message that says what was expected, so a failing test reads on
-- its own in CI's log.

local assert = {}

local function show(value: any): string
	if type(value) == "string" then
		return string.format("%q", value)
	elseif type(value) == "table" then
		local parts = {}
		local keys = {}
		for key in value do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		for _, key in keys do
			table.insert(parts, `{tostring(key)}={show(value[key])}`)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return tostring(value)
end

local function deepEqual(a: any, b: any): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for key, value in a do
		if not deepEqual(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- Values are equal, comparing tables by content.
function assert.equal(actual: any, expected: any, label: string?)
	if not deepEqual(actual, expected) then
		error(`{label or "values differ"}: expected {show(expected)}, got {show(actual)}`, 2)
	end
end

-- Numbers are within tolerance of each other.
function assert.near(actual: number, expected: number, tolerance: number, label: string?)
	if math.abs(actual - expected) > tolerance then
		error(`{label or "numbers differ"}: expected {expected} ± {tolerance}, got {actual}`, 2)
	end
end

function assert.truthy(value: any, label: string?)
	if not value then
		error(`{label or "expected a truthy value"}: got {show(value)}`, 2)
	end
end

-- The function errors, and its message contains `contains` when given.
function assert.errors(fn: () -> (), contains: string?, label: string?)
	local ok, err = pcall(fn)
	if ok then
		error(`{label or "expected an error"}: none was raised`, 2)
	end
	if contains and not string.find(tostring(err), contains, 1, true) then
		error(`{label or "error message"}: expected it to contain {show(contains)}, got {show(tostring(err))}`, 2)
	end
end

-- An empty list, or a failure naming each item in it.
function assert.none(items: { string }, label: string)
	if #items > 0 then
		error(`{label}:\n      ` .. table.concat(items, "\n      "), 2)
	end
end

return assert
