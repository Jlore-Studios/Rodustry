--!strict
-- Rodustry: original file (GPL-3.0).
-- Between what a player's client sends and the world: every text that the player wrote and others would see passes the
-- text filter first, and what it takes out never gets into the world. So the packets that the world makes, its saves and
-- its events hold filtered text only.
--
-- - What a message block says is set to what the filter leaves of it. So is what is written at a ping, what answers a
--   question of the server's, and what is typed into a menu that the server built.
-- - A processor's code is taken only if the filter leaves its words alone (Code.words): changed, it wouldn't run.
-- - A plan with such a text stays out of the player's plans until the filter has seen it. Their client sends its plans
--   again and again, so it comes in then.
-- - Chat is Roblox's own to carry: its rules want every way that players can talk to each other in TextChatService,
--   which knows who may talk to whom. The world hears only commands ("/sync"), and not those that carry chat.
--
-- Roblox's rules let a player put up a new text for others once a minute (docs: "Text filtering", "Chat guidelines").
-- Whatever was filtered before is not a new one.
--
-- What a processor prints is put together as it runs, on each player's own machine, so no check of its code can be sure
-- of it. A client shows a printed text only as the server returns it (serve, and client/Printed).
--
-- The filter yields. A player's intents after one that waits for it wait too, so that they stay in order, but for their
-- movement (clientSnapshot), which goes on.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Code = require("./Code")
local TextFilter = require("./TextFilter")
local RateLimit = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("RateLimit")) :: any

local Texts = {}
Texts.__index = Texts

-- Seconds between two new texts by one player.
Texts.SECONDS = 60
-- The most intents that wait for one player's text. A client sends a few a second.
Texts.MOST_WAITING = 300
-- How many of a player's filtered texts are kept, and how many of the configs whose code was read; and of either, how
-- many bytes. A config can be 64 KB, and the words in it 100 KB.
Texts.MOST_KEPT, Texts.KEPT_BYTES = 200, 500000
-- How much of their processors' configs a player may have inflated: so many bytes at once, and a quarter as many each
-- second. A config of a few hundred bytes can be one of 300,000.
Texts.INFLATED = 2000000
-- TypeIO's: the most plans in a snapshot. The world refuses a longer list as it is.
local MOST_PLANS = 20

-- The longest text a processor prints (LExecutor's maxTextBuffer), in bytes, and how many printed texts a player may ask
-- for: a burst of so many, and a tenth of it each second.
Texts.MOST_PRINTED, Texts.PRINTS = 400 * 3, 40
Texts.REMOTE = "RodustryPrinted"

-- Commands that carry what a player says to others.
Texts.CHAT = { t = true, a = true }

-- Why a text isn't taken: "chat" is Roblox's to carry, "code" has words the filter changes or is too long, "filter"
-- couldn't be asked, and "soon" is less than a minute after the last.
export type Refusal = string

export type Intent = { type: string, [string]: any }

type Read = {
	-- What the filter has to see, if anything.
	text: string?,
	code: boolean,
	-- Why the config can't be taken: "soon" if it may be later.
	why: Refusal?,
}

type Writer = {
	id: number,
	-- What the filter made of each text, how many there are, and their bytes.
	filtered: { [string]: string },
	kept: number,
	filteredBytes: number,
	-- What was read of each config of bytes, how many there are, and their bytes.
	configs: { [string]: Read },
	read: number,
	configBytes: number,
	waiting: { () -> () },
	busy: boolean,
	-- Whether texts of their plans are being filtered.
	planning: boolean,
	-- Whether they are still here.
	here: boolean,
}

export type Texts = typeof(setmetatable(
	{} :: {
		filter: TextFilter.TextFilter,
		clock: () -> number,
		news: any,
		inflated: any,
		writers: { [Player]: Writer },
		-- Who last set a processor's code: whose text a printed one is taken for.
		coder: number?,
		-- Hears what wasn't taken, and why.
		refused: (player: Player, why: Refusal, intent: Intent) -> (),
	},
	Texts
))

function Texts.new(
	filter: TextFilter.TextFilter,
	clock: () -> number,
	refused: (player: Player, why: Refusal, intent: Intent) -> ()
): Texts
	return setmetatable({
		filter = filter,
		clock = clock,
		news = RateLimit.new(1, 1 / Texts.SECONDS),
		inflated = RateLimit.new(Texts.INFLATED, Texts.INFLATED / 4),
		writers = {},
		coder = nil :: number?,
		refused = refused,
	}, Texts)
end

local function writerOf(self: Texts, player: Player): Writer
	local writer = self.writers[player]
	if writer == nil then
		writer = {
			id = player.UserId,
			filtered = {},
			kept = 0,
			filteredBytes = 0,
			configs = {},
			read = 0,
			configBytes = 0,
			waiting = {},
			busy = false,
			planning = false,
			here = true,
		}
		self.writers[player] = writer
	end
	return writer
end

-- Forgets a player who left the place.
function Texts.forget(self: Texts, player: Player)
	local writer = self.writers[player]
	if writer ~= nil then
		writer.here = false
		self.writers[player] = nil
	end
	-- Not when they last wrote: they could come back at once.
end

-- Has the filter see these texts, together one new one. Returns why it can't, or nil. May yield.
local function see(self: Texts, writer: Writer, texts: { string }): Refusal?
	local new: { string } = {}
	for _, text in texts do
		if writer.filtered[text] == nil and table.find(new, text) == nil then
			table.insert(new, text)
		end
	end
	if #new == 0 then
		return nil
	elseif not self.news:take(writer.id, 1, self.clock()) then
		return "soon"
	end
	if writer.kept + #new > Texts.MOST_KEPT or writer.filteredBytes > Texts.KEPT_BYTES then
		writer.filtered, writer.kept, writer.filteredBytes = {}, 0, 0
	end
	for _, text in new do
		local filtered = self.filter:forAll(text, writer.id)
		if filtered == nil then
			return "filter"
		end
		if writer.filtered[text] == nil then
			writer.kept += 1
			writer.filteredBytes += #text + #filtered
		end
		writer.filtered[text] = filtered
	end
	return nil
end

local function blank(text: string): boolean
	return string.find(text, "%S") == nil
end

local function readConfig(self: Texts, writer: Writer, config: any): Read
	if type(config) == "string" then
		return { text = if blank(config) then nil else config, code = false }
	elseif type(config) ~= "table" or type(config.bytes) ~= "buffer" then
		return { code = false }
	end
	local key = buffer.tostring(config.bytes)
	local known = writer.configs[key]
	if known ~= nil then
		return known
	end
	local now = self.clock()
	if not self.inflated:take(writer.id, 1, now) then
		return { code = true, why = "soon" }
	end
	local code, large, size = Code.of(config.bytes)
	self.inflated:drain(writer.id, size, now)
	local words = if code == nil then "" else Code.words(code)
	local read: Read = {
		text = if words == "" then nil else words,
		code = true,
		why = if large then "code" else nil,
	}
	if writer.read >= Texts.MOST_KEPT or writer.configBytes > Texts.KEPT_BYTES then
		writer.configs, writer.read, writer.configBytes = {}, 0, 0
	end
	writer.configs[key] = read
	writer.read += 1
	writer.configBytes += #key + #words
	return read
end

-- What a player chose in a menu, with what they typed there filtered. Without it, if it can't be: the choice still counts.
-- The ids and the result are the menu's own words, for the server to know them by. May yield.
local function cleanMenu(self: Texts, writer: Writer, intent: Intent): (Intent, Refusal?)
	local results = intent.results
	local values = if type(results) == "table" then results.values else nil
	if type(values) ~= "table" then
		return intent
	end
	local texts = {}
	for _, one in values do
		if type(one) == "table" and type(one.value) == "string" and not blank(one.value) then
			table.insert(texts, one.value)
		end
	end
	local why = if #texts == 0 then nil else see(self, writer, texts)
	local kept = {}
	for _, one in values do
		if type(one) ~= "table" or type(one.value) ~= "string" or blank(one.value) then
			table.insert(kept, one)
		elseif writer.filtered[one.value] ~= nil then
			table.insert(kept, { id = one.id, value = writer.filtered[one.value] })
		end
	end
	local out, cleaned = table.clone(intent), table.clone(results)
	cleaned.values, out.results = kept, cleaned
	return out, why
end

-- One intent that isn't a snapshot, with its text filtered; or why not. May yield.
local function clean(self: Texts, writer: Writer, intent: Intent): (Intent?, Refusal?)
	local field: string
	if intent.type == "menuBuilderChoose" then
		return cleanMenu(self, writer, intent)
	elseif intent.type == "sendChatMessage" then
		-- NetClient.sendChatMessage takes the newlines out before it looks for a command.
		local message = if type(intent.message) == "string" then string.gsub(intent.message, "\n", "") else ""
		local command = string.match(message, "^/(%S*)")
		if command == nil or Texts.CHAT[command] then
			return nil, "chat"
		end
		field = "message"
	elseif intent.type == "tileConfig" then
		field = "value"
	elseif intent.type == "pingLocation" or intent.type == "textInputResult" then
		field = "text"
	else
		return intent
	end

	local read = readConfig(self, writer, intent[field])
	local text = read.text
	if read.why ~= nil then
		return nil, read.why
	elseif text == nil then
		return intent
	elseif field == "message" and string.match(text, "^/%S*%s*[%dyYnN]?%s*$") ~= nil then
		-- "/help 2" and "/vote y" say nothing in the player's own words. An unknown command is told to nobody else.
		return intent
	end
	local why = see(self, writer, { text })
	local out = table.clone(intent)
	if why ~= nil then
		-- A ping goes out without its text, and a question isn't answered.
		out.text = nil
		return if field == "text" then out else nil, why
	end
	local filtered = writer.filtered[text]
	if read.code and filtered ~= text then
		return nil, "code"
	elseif read.code then
		self.coder = writer.id
		return intent
	end
	out[field] = filtered
	return out
end

-- A snapshot without the plans whose texts the filter hasn't seen or won't have, and those texts it has yet to see.
local function plansOf(self: Texts, writer: Writer, intent: Intent): (Intent, { string })
	local plans, unseen: { string } = {}, {}
	for _, plan in intent.plans do
		local read: Read = if type(plan) == "table"
			then readConfig(self, writer, plan.config)
			else { code = false } :: Read
		local text = read.text
		local filtered = if text == nil then nil else writer.filtered[text]
		if read.why == "code" or (read.code and filtered ~= nil and filtered ~= text) then
			-- The block still, as the player would have it before they wrote the code.
			local bare: any = table.clone(plan)
			bare.config = nil
			table.insert(plans, bare)
		elseif read.why == "soon" then
			continue
		elseif text == nil or (read.code and filtered ~= nil) then
			if text ~= nil then
				self.coder = writer.id
			end
			table.insert(plans, plan)
		elseif filtered ~= nil then
			local shown: any = table.clone(plan)
			shown.config = filtered
			table.insert(plans, shown)
		else
			table.insert(unseen, text)
		end
	end
	local out = table.clone(intent)
	out.plans = plans
	return out, unseen
end

-- Passes a player's intent on to `apply`, once the filter has seen its texts. May yield.
function Texts.pass(self: Texts, player: Player, intent: Intent, apply: (intent: Intent) -> ())
	local writer = writerOf(self, player)
	if intent.type == "clientSnapshot" then
		if type(intent.plans) ~= "table" or #intent.plans == 0 or #intent.plans > MOST_PLANS then
			apply(intent)
			return
		end
		local seen, unseen = plansOf(self, writer, intent)
		apply(seen)
		if #unseen > 0 and not writer.planning then
			writer.planning = true
			-- Whatever it says: the next snapshot has them again.
			see(self, writer, unseen)
			writer.planning = false
		end
		return
	end

	if #writer.waiting >= Texts.MOST_WAITING then
		return
	end
	table.insert(writer.waiting, function()
		local out, why = clean(self, writer, intent)
		if not writer.here then
			return
		end
		if out ~= nil then
			apply(out)
		end
		if why ~= nil then
			self.refused(player, why, intent)
		end
	end)
	if writer.busy then
		return
	end
	writer.busy = true
	while #writer.waiting > 0 do
		local ok, problem = pcall(table.remove(writer.waiting, 1) :: any)
		if not ok then
			warn(`Rodustry: an intent failed: {problem}`)
		end
	end
	writer.busy = false
end

-- Answers the clients that ask what they may show of a printed text: that, or nil if they may ask again later.
function Texts.serve(self: Texts)
	local asks = RateLimit.new(Texts.PRINTS, Texts.PRINTS / 10)
	local remote = Instance.new("RemoteFunction")
	remote.Name = Texts.REMOTE
	remote.OnServerInvoke = function(player: Player, text: unknown): string?
		if type(text) ~= "string" or #text > Texts.MOST_PRINTED or not asks:take(player.UserId, 1, self.clock()) then
			return nil
		end
		local shown = self.filter:forReader(text, self.coder or player.UserId, player.UserId)
		return if shown == TextFilter.HIDDEN then nil else shown
	end
	remote.Parent = ReplicatedStorage
end

return Texts
