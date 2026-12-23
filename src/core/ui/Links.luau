--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/Links.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Upstream's links. A host decides which it may show: Roblox lets a game show few.
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Icon = require("../gen/Icon")
local Pal = require("../graphics/Pal")
local Strings = require("../arc/util/Strings")

local Links = {}

local LinkEntry = {}
LinkEntry.__index = LinkEntry
Links.LinkEntry = LinkEntry

function LinkEntry.new(name: string, link: string, icon: any, color: any): any
	local bundle = Core.bundle :: any
	return setmetatable({
		name = name,
		color = color,
		description = bundle:get("link." .. name .. ".description", ""),
		link = link,
		icon = icon,
		title = bundle:get("link." .. name .. ".title", Strings.capitalize((string.gsub(name, "-", " ")))),
	}, LinkEntry)
end
Class.define(LinkEntry, { name = "mindustry.ui.Links$LinkEntry", kind = "class", opaque = true })

Links.links = nil :: { any }?

local function createLinks(): { any }
	return {
		LinkEntry.new("discord", "https://discord.gg/mindustry", Icon.discord, Color.valueOf("7289da")),
		LinkEntry.new("changelog", "https://github.com/Anuken/Mindustry/releases", Icon.list, Pal.accent:cpy()),
		LinkEntry.new("trello", "https://trello.com/b/aE2tcUwF", Icon.trello, Color.valueOf("026aa7")),
		LinkEntry.new("wiki", "https://mindustrygame.github.io/wiki/", Icon.book, Color.valueOf("0f142f")),
		LinkEntry.new(
			"suggestions",
			"https://github.com/Anuken/Mindustry-Suggestions/issues/new/choose/",
			Icon.add,
			Color.valueOf("ebebeb")
		),
		LinkEntry.new("reddit", "https://www.reddit.com/r/Mindustry/", Icon.redditAlien, Color.valueOf("ee593b")),
		LinkEntry.new("itch.io", "https://anuke.itch.io/mindustry", Icon.itchio, Color.valueOf("fa5c5c")),
		LinkEntry.new(
			"google-play",
			"https://play.google.com/store/apps/details?id=io.anuke.mindustry",
			Icon.googleplay,
			Color.valueOf("689f38")
		),
		LinkEntry.new(
			"f-droid",
			"https://f-droid.org/packages/io.anuke.mindustry/",
			Icon.android,
			Color.valueOf("026aa7")
		),
		LinkEntry.new("github", "https://github.com/Anuken/Mindustry/", Icon.github, Color.valueOf("24292e")),
		LinkEntry.new(
			"dev-builds",
			"https://github.com/Anuken/MindustryBuilds",
			Icon.githubSquare,
			Color.valueOf("fafbfc")
		),
		LinkEntry.new(
			"bug",
			"https://github.com/Anuken/Mindustry/issues/new?assignees=&labels=bug&projects=&template=bug_report.yml",
			Icon.wrench,
			Color.valueOf("cbd97f")
		),
	}
end

function Links.getLinks(): { any }
	if Links.links == nil then
		Links.links = createLinks()
	end

	return Links.links :: { any }
end

return Links
