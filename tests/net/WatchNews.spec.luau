--!strict
-- Rodustry: original file (GPL-3.0).
-- What clients are told of who watches, as texts and back.
local WatchNews = require("../../src/net/WatchNews")
local assert = require("../assert")

return {
	["what one who watches is told comes out as it went in"] = function()
		for _, me in
			{
				{ follows = 0, team = 1, steps = true, canPlay = true, everything = false },
				{ follows = -7, team = 255, steps = false, canPlay = true, everything = false },
				{ follows = nil, team = 0, steps = false, canPlay = false, everything = true },
				{ follows = nil, team = 0, steps = false, canPlay = false, everything = false },
			} :: { WatchNews.Me }
		do
			assert.equal({ WatchNews.read(WatchNews.writeMe(me)) }, { me })
		end
	end,

	["the list has every name, whatever is in it"] = function()
		local all: { WatchNews.Watcher } = {
			{ name = "[red]Ana[]", follows = 12 },
			{ name = "", follows = nil },
			{ name = "é 1\t2\n3", follows = -2 },
		}
		local _, read = WatchNews.read(WatchNews.writeAll(all))
		all[3].name = "é 1 2 3"
		assert.equal(read, all)
		assert.equal({ WatchNews.read(WatchNews.writeAll({})) }, { nil, {} } :: { any })
	end,

	["a list is no longer than a packet can be"] = function()
		local all = table.create(5000, { name = string.rep("x", 40), follows = 1000 })
		local text = WatchNews.writeAll(all)
		assert.truthy(#text <= 30000)
		local _, read = WatchNews.read(text)
		assert.truthy(read ~= nil and #read > 600)
	end,

	["what is neither says nothing"] = function()
		for _, text in { "", "ME", "ME\t1", "ALLES", "x\nALL", "ME\t1\tx\t" } do
			assert.equal({ WatchNews.read(text) }, {})
		end
	end,
}
