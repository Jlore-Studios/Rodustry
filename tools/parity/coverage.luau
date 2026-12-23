--!strict
-- Rodustry: original file (GPL-3.0).
-- What the scenarios cover: every block class with a building, and every AI type (lune run tools/parity coverage).
--
-- A scenario covers a block's class when it probes the block and Java's digest shows its record change after the first
-- sample: a block that only stands there proves nothing. It covers an AI type when a unit it drives changes that way.
-- The classes are the content dump's (data/upstream/content), where an anonymous class counts as its superclass.
local fs = require("@lune/fs")
local json = require("../json")
local digest = require("./digest")
local lib = require("./lib")

local coverage = {}

local BLOCKS = "data/upstream/content/initialized/block.json"

-- Block classes no scenario needs to cover, and why.
coverage.EXEMPT = {
	ConstructBlock = "covered as build1 to build16, by unit-builder",
	LightBlock = "only light, which the rules never read",
	LegacyCommandCenter = "removed as a save loads, and does nothing before",
	LegacyMechPad = "removed as a save loads, and does nothing before",
	LegacyUnitFactory = "removed as a save loads, and does nothing before",
	NoAI = "does nothing; target-dummy has a unit it drives",
} :: { [string]: string }

export type Digests = { [string]: { scenario: any, java: any } }
export type Report = {
	-- Each class that needs a scenario, to those that cover it.
	blocks: { [string]: { string } },
	ai: { [string]: { string } },
}

local function simpleName(class: string): string
	return string.match(class, "([%w_]+)$") :: string
end

-- Block name to class name, for every block with a building.
function coverage.classes(): { [string]: string }
	local out = {}
	for _, block in json.decode(fs.readFile(BLOCKS)).entries do
		if block.update or block.destructible then
			out[block.name] = simpleName(block["$extends"] or block["$class"])
		end
	end
	return out
end

-- The keys ("at" or "#n") of the records of `metric` that change after the first sample, to one of the records.
local function changing(java: any, metric: string): { any }
	local first: { [string]: string } = {}
	local out: { any } = {}
	local seen: { [string]: boolean } = {}
	for i, sample in java.samples do
		if i == 1 or sample[metric] == nil then
			continue
		end
		for n, record in sample[metric] do
			local key = record.at or `#{n}`
			local text = lib.show(record)
			if first[key] == nil then
				first[key] = text
			elseif first[key] ~= text and not seen[key] then
				seen[key] = true
				table.insert(out, record)
			end
		end
	end
	return out
end

local function add(to: { [string]: { string } }, key: string, name: string)
	local list = to[key]
	if list and not table.find(list, name) then
		table.insert(list, name)
	end
end

function coverage.report(digests: Digests, classes: { [string]: string }): Report
	local report: Report = { blocks = {}, ai = {} }
	for _, class in classes do
		if not coverage.EXEMPT[class] then
			report.blocks[class] = {}
		end
	end
	for _, name in digest.AI_TYPES do
		if not coverage.EXEMPT[name] then
			report.ai[name] = {}
		end
	end
	local names = {}
	for name in digests do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local d = digests[name]
		for _, record in changing(d.java, "builds") do
			if classes[record.block] and d.scenario.probe and d.scenario.probe[record.block] then
				add(report.blocks, classes[record.block], name)
			end
		end
		for _, record in changing(d.java, "unitList") do
			for part in string.gmatch(record.ai, "%w+") do
				add(report.ai, part, name)
			end
		end
	end
	return report
end

-- The classes of one of a report's lists that no scenario covers, sorted.
function coverage.missing(list: { [string]: { string } }): { string }
	local out = {}
	for class, by in list do
		if #by == 0 then
			table.insert(out, class)
		end
	end
	table.sort(out)
	return out
end

return coverage
