--!strict
-- Rodustry: original file (GPL-3.0).
-- Mindustry's schematics on the public API (docs/API.md, "Schematics"): the text that players pass around, as plain data
-- and back, and as what a player asks to build. The format is upstream's own (core/game/Schematics).
local Base64Coder = require("../core/arc/util/serialization/Base64Coder")
local ByteArrayInputStream = require("../core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../core/java/ByteArrayOutputStream")
local Mathf = require("../core/arc/math/Mathf")
local Plain = require("./Plain")
local Schematic = require("../core/game/Schematic")
local Schematics = require("../core/game/Schematics")
local Seq = require("../core/arc/struct/Seq")
local StringMap = require("../core/arc/struct/StringMap")
local Zlib = require("../core/java/Zlib")

local SchematicText = {}

-- The longest side, as upstream reads one, and the most blocks, which fill it.
local MAX_SIDE = 128
local MAX_BLOCKS = MAX_SIDE * MAX_SIDE
-- A text may be a stranger's. So long it may be, and so many bytes what it holds: a stream can grow a thousandfold.
local MAX_TEXT, MAX_BYTES = 1000000, 4000000
-- Upstream numbers a schematic's kinds of block in a byte that it reads with a sign, and its tags in one without, of
-- which four are fields here (OWN).
local MAX_KINDS, MAX_TAGS = 128, 251
local MAX_LABELS = 100
local SHORT_MIN, SHORT_MAX = -32768, 32767
-- What the four letters "msch" and the version take.
local HEADER = 5

-- One block: x and y are its origin tile from the bottom left, rotation 0 to 3 from the right, counterclockwise, and
-- config what an intent's plan takes.
export type Block = { block: string, x: number, y: number, rotation: number, config: any? }

export type Text = {
	name: string?,
	description: string?,
	labels: { string },
	-- anything else a schematic says of itself
	tags: { [string]: string },
	width: number,
	height: number,
	blocks: { Block },
}

export type Plan = { x: number, y: number, block: string, rotation: number, config: any? }

-- Tags with a field of their own, and one that only says which numbers its content had.
local OWN = { name = true, description = true, labels = true, contentMap = true }

local PROBLEMS: { [string]: string } = {
	["missing header"] = "it is no schematic",
	["Unknown version"] = "it is from a newer version of the game",
	["Too large"] = `it is larger than {MAX_SIDE} x {MAX_SIDE}`,
	["Too many blocks"] = "it has too many blocks",
	["holds too much"] = "it holds too much",
}

-- Errors for a stream that holds more than MAX_BYTES, without inflating the rest. What else is wrong, reading it finds.
local function checkSize(bytes: buffer)
	if buffer.len(bytes) > HEADER then
		local _, problem = Zlib.inflatePrefix(bytes, HEADER, buffer.len(bytes) - HEADER, MAX_BYTES)
		if problem == "too large" then
			error("holds too much", 0)
		end
	end
end

local function parse(text: string): any
	local trimmed = string.match(text, "^%s*(.-)%s*$") :: string
	local bytes = Base64Coder.decode(trimmed)
	checkSize(bytes)
	return Schematics.read(ByteArrayInputStream.new(bytes))
end

-- The schematic in a text, frozen, or nil and what is wrong. As in upstream, a block that isn't in the game is left out.
function SchematicText.read(text: string): (Text?, string?)
	if type(text) ~= "string" then
		return nil, "a schematic is a text"
	elseif #text > MAX_TEXT then
		return nil, `it is longer than {MAX_TEXT} letters`
	end
	local ok, schem = (pcall :: any)(parse, text)
	if not ok then
		for part, why in PROBLEMS do
			if string.find(tostring(schem), part, 1, true) ~= nil then
				return nil, why
			end
		end
		return nil, "it is no schematic, or not all of one"
	end

	local blocks: { Block } = {}
	for _, tile in schem.tiles do
		-- Upstream keeps a block of a number that the text gives no name, as null.
		if tile.block ~= nil then
			table.insert(
				blocks,
				table.freeze({
					block = tile.block.name,
					x = tile.x,
					y = tile.y,
					rotation = Mathf.modInt(tile.rotation, 4),
					config = Plain.ofConfig(tile.config),
				})
			)
		end
	end
	local tags: { [string]: string } = {}
	for _, entry in schem.tags do
		if not OWN[entry.key] then
			tags[entry.key] = entry.value
		end
	end
	local labels: { string } = {}
	for _, label in schem.labels do
		table.insert(labels, label)
	end
	return table.freeze({
		name = schem.tags:get("name"),
		description = schem.tags:get("description"),
		labels = table.freeze(labels),
		tags = table.freeze(tags),
		width = schem.width,
		height = schem.height,
		blocks = table.freeze(blocks),
	})
end

local TEXT = { name = true, description = true, labels = true, tags = true, width = true, height = true, blocks = true }
local BLOCK = { block = true, x = true, y = true, rotation = true, config = true }

local function between(what: string, value: any, min: number, max: number): number
	local number = Plain.int(what, value)
	if number < min or number > max then
		Plain.refuse(`{what} is {min} to {max}`)
	end
	return number
end

local function block(what: string, value: any): any
	local fields = Plain.table_(what, value, BLOCK)
	return Schematic.Stile.new(
		Plain.block(`{what}.block`, fields.block),
		between(`{what}.x`, fields.x, SHORT_MIN, SHORT_MAX),
		between(`{what}.y`, fields.y, SHORT_MIN, SHORT_MAX),
		Plain.config(`{what}.config`, fields.config),
		between(`{what}.rotation`, fields.rotation or 0, 0, 3)
	)
end

local function tagsOf(value: any): any
	local tags = StringMap.new()
	if type(value) ~= "table" then
		return Plain.refuse("tags is a table")
	end
	local names: { string } = {}
	for name in value do
		if OWN[Plain.text("a tag's name", name)] then
			Plain.refuse(`the tag "{name}" isn't one to give`)
		end
		table.insert(names, name)
	end
	if #names > MAX_TAGS then
		Plain.refuse(`tags are up to {MAX_TAGS}`)
	end
	table.sort(names)
	for _, name in names do
		tags:put(name, Plain.text(`the tag "{name}"`, value[name]))
	end
	return tags
end

-- The game's schematic of a plain one, or a refusal (Plain.refuse).
function SchematicText.schematic(value: any): any
	local fields = Plain.table_("the schematic", value, TEXT)
	local tags = tagsOf(fields.tags or {})
	for _, name in { "name", "description" } do
		if fields[name] ~= nil then
			tags:put(name, Plain.text(name, fields[name]))
		end
	end
	local tiles, kinds, seen = Seq.new(), 0, {} :: { [any]: boolean }
	for _, tile in Plain.list("blocks", fields.blocks, MAX_BLOCKS, block) do
		if not seen[tile.block] then
			seen[tile.block] = true
			kinds += 1
		end
		tiles:add(tile)
	end
	if kinds > MAX_KINDS then
		Plain.refuse(`blocks are of up to {MAX_KINDS} kinds`)
	end
	local width, height = between("width", fields.width, 0, MAX_SIDE), between("height", fields.height, 0, MAX_SIDE)
	local schem = Schematic.new(tiles, tags, width, height)
	schem.labels:addAll(Plain.list("labels", fields.labels or {}, MAX_LABELS, Plain.text))
	return schem
end
local schematicOf = SchematicText.schematic

-- The text of a schematic, or nil and what is wrong with it.
function SchematicText.write(schematic: Text): (string?, string?)
	local ok, result = (pcall :: any)(function(): string
		local out = ByteArrayOutputStream.new()
		Schematics.write(schematicOf(schematic), out)
		return Base64Coder.encode(out:toByteArray())
	end)
	if ok then
		return result
	end
	local why = Plain.refused(result)
	if why == nil and string.find(tostring(result), "UTFDataFormatException", 1, true) ~= nil then
		why = "a text in it is too long"
	end
	if why == nil then
		error(result, 0)
	end
	return nil, why
end

-- What to build for a schematic with its middle at a tile, turned `rotation` times by a quarter counterclockwise: the
-- plans of a clientSnapshot, in the order upstream's client builds them. What can't be built in this game is left out.
function SchematicText.plans(schematic: Text, x: number, y: number, rotation: number): { Plan }
	local plans: { Plan } = {}
	for _, plan in (Schematics :: any):toPlans(Schematics.rotate(schematicOf(schematic), rotation), x, y) do
		table.insert(
			plans,
			table.freeze({
				x = plan.x,
				y = plan.y,
				block = plan.block.name,
				rotation = Mathf.modInt(plan.rotation, 4),
				config = Plain.ofConfig(plan.config),
			})
		)
	end
	return table.freeze(plans)
end

return table.freeze(SchematicText)
