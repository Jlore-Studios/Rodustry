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
-- - What a campaign's owner calls a sector is set to what the filter leaves of it, and the blocks that a launch brings have
--   their texts by the same rules.
-- - Chat is Roblox's own to carry: its rules want every way that players can talk to each other in TextChatService,
--   which knows who may talk to whom. The world hears only commands ("/sync"), and not those that carry chat.
--
-- Roblox's rules let a player put up a new text for others once a minute (docs: "Text filtering", "Chat guidelines").
-- Whatever was filtered before is not a new one, and in a program neither are the words that the language gives and the
-- names that links get (Code.words): the filter sees them, but a program with no other new words isn't a new text. How
-- many such the filter is asked about is upstream's limit on what a player does with blocks.
--
-- A program that is a new text too soon after the last waits for its minute here, and is applied then (update). Only the
-- newest for each processor waits, and one a minute goes, the first that came first. It is dropped if the player or the
-- processor is gone by then, or another program was set there. A sign that comes too soon isn't taken.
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
-- How many new texts without a new word of the player's own the filter is asked about: upstream's Config.interactRateLimit
-- in each interactRateWindow seconds. The world has that limit itself, for what gets there.
Texts.ASKS, Texts.ASKS_SECONDS = 25, 6
-- For how many processors a player's programs may wait. A config can be 64 KB.
Texts.MOST_LATER = 10
-- TypeIO's: the most plans in a snapshot. The world refuses a longer list as it is.
local MOST_PLANS = 20

-- The most texts in the blocks that a launch to another sector brings.
Texts.MOST_LAUNCHED = 20

-- The longest text a processor prints (LExecutor's maxTextBuffer), in bytes, and how many printed texts a player may ask
-- for: a burst of so many, and a tenth of it each second.
Texts.MOST_PRINTED, Texts.PRINTS = 400 * 3, 40
Texts.REMOTE = "RodustryPrinted"

-- Commands that carry what a player says to others.
Texts.CHAT = { t = true, a = true }

-- Why a text isn't taken: "chat" is Roblox's to carry, "code" has words the filter changes or is too long, "filter"
-- couldn't be asked, "soon" is less than a minute after the last, and "often" more than ASKS.
export type Refusal = string

export type Intent = { type: string, [string]: any }

type Read = {
	-- What the filter has to see, if anything.
	text: string?,
	-- What of it is in the player's own words, if anything.
	own: string?,
	code: boolean,
	-- Why the config can't be taken: "soon" if it may be later.
	why: Refusal?,
}

-- Where a tileConfig goes: the building there now, or nil if the player can't set it. `waits` hears that a program for it
-- waits for its minute.
export type Place = { build: () -> any?, waits: () -> () }

type Apply = (intent: Intent, waited: boolean) -> ()

type Later = {
	player: Player,
	writer: Writer,
	build: any,
	place: Place,
	intent: Intent,
	apply: Apply,
	-- Whether its minute is over, and it only waits for what the player did before.
	due: boolean,
}

type Writer = {
	id: number,
	-- What the filter made of each text, how many there are, and their bytes. And the player's own words that were in
	-- them, which are no longer than the texts.
	filtered: { [string]: string },
	owned: { [string]: boolean },
	kept: number,
	filteredBytes: number,
	-- What was read of each config of bytes, how many there are, and their bytes.
	configs: { [string]: Read },
	read: number,
	configBytes: number,
	waiting: { () -> () },
	-- The threads that do what waits, and that have texts of their plans filtered.
	runner: thread?,
	planner: thread?,
	-- Whether they are still here.
	here: boolean,
}

export type Texts = typeof(setmetatable(
	{} :: {
		filter: TextFilter.TextFilter,
		clock: () -> number,
		news: any,
		asks: any,
		inflated: any,
		-- The programs that wait, as they came.
		later: { Later },
		writers: { [Player]: Writer },
		-- Who last set a processor's code: whose text a printed one is taken for.
		coder: number?,
		-- Hears what wasn't taken, and why, and whether it had waited for its minute.
		refused: (player: Player, why: Refusal, intent: Intent, waited: boolean) -> (),
		-- Yields until the game can be touched.
		settle: () -> (),
	},
	Texts
))

function Texts.new(
	filter: TextFilter.TextFilter,
	clock: () -> number,
	refused: (player: Player, why: Refusal, intent: Intent, waited: boolean) -> (),
	settle: (() -> ())?
): Texts
	return setmetatable({
		filter = filter,
		clock = clock,
		news = RateLimit.new(1, 1 / Texts.SECONDS),
		asks = RateLimit.new(Texts.ASKS, Texts.ASKS / Texts.ASKS_SECONDS),
		inflated = RateLimit.new(Texts.INFLATED, Texts.INFLATED / 4),
		later = {},
		writers = {},
		coder = nil :: number?,
		refused = refused,
		settle = settle or function() end,
	}, Texts)
end

local function writerOf(self: Texts, player: Player): Writer
	local writer = self.writers[player]
	if writer == nil then
		writer = {
			id = player.UserId,
			filtered = {},
			owned = {},
			kept = 0,
			filteredBytes = 0,
			configs = {},
			read = 0,
			configBytes = 0,
			waiting = {},
			runner = nil,
			planner = nil,
			here = true,
		}
		self.writers[player] = writer
	end
	return writer
end

-- Drops the programs that wait: one writer's, those for one building, or both if both are given.
local function drop(self: Texts, writer: Writer?, build: any?)
	for i = #self.later, 1, -1 do
		local one = self.later[i]
		if (writer == nil or one.writer == writer) and (build == nil or one.build == build) then
			table.remove(self.later, i)
		end
	end
end

-- Drops what waits of a player who left the world.
function Texts.leave(self: Texts, player: Player)
	local writer = self.writers[player]
	if writer ~= nil then
		drop(self, writer, nil)
	end
end

-- Forgets a player who left the place.
function Texts.forget(self: Texts, player: Player)
	self:leave(player)
	local writer = self.writers[player]
	if writer ~= nil then
		writer.here = false
		self.writers[player] = nil
	end
	-- Not when they last wrote: they could come back at once.
end

-- Has the filter see the texts of these, together one new one. Returns why it can't, or nil. May yield. The next new one
-- is for the program that waits, which says that it is `due`.
local function see(self: Texts, writer: Writer, reads: { Read }, due: boolean): Refusal?
	local new: { Read }, texts: { [string]: boolean } = {}, {}
	local theirs = false
	for _, read in reads do
		local text = read.text :: string
		if writer.filtered[text] == nil and not texts[text] then
			texts[text] = true
			table.insert(new, read)
			theirs = theirs or (read.own ~= nil and not writer.owned[read.own])
		end
	end
	if #new == 0 then
		return nil
	elseif theirs then
		if not due then
			for _, one in self.later do
				if one.writer == writer then
					return "soon"
				end
			end
		end
		if not self.news:take(writer.id, 1, self.clock()) then
			return "soon"
		end
	elseif not self.asks:take(writer.id, #new, self.clock()) then
		return "often"
	end
	if writer.kept + #new > Texts.MOST_KEPT or writer.filteredBytes > Texts.KEPT_BYTES then
		writer.filtered, writer.owned, writer.kept, writer.filteredBytes = {}, {}, 0, 0
	end
	for _, read in new do
		local text = read.text :: string
		local filtered = self.filter:forAll(text, writer.id)
		-- What follows touches the game, and another world may be on its way by now.
		self.settle()
		if filtered == nil then
			return "filter"
		end
		if writer.filtered[text] == nil then
			writer.kept += 1
			writer.filteredBytes += #text + #filtered
		end
		writer.filtered[text] = filtered
		if read.own ~= nil then
			writer.owned[read.own] = true
		end
	end
	return nil
end

local function blank(text: string): boolean
	return string.find(text, "%S") == nil
end

local function readConfig(self: Texts, writer: Writer, config: any): Read
	if type(config) == "string" then
		local text = if blank(config) then nil else config
		return { text = text, own = text, code = false }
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
	local code, large, size, links = Code.of(config.bytes)
	self.inflated:drain(writer.id, size, now)
	local words, own = "", ""
	if code ~= nil then
		words, own = Code.words(code, links)
	end
	local read: Read = {
		text = if words == "" then nil else words,
		own = if own == "" then nil else own,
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
local function cleanMenu(self: Texts, writer: Writer, intent: Intent, due: boolean): (Intent, Refusal?)
	local results = intent.results
	local values = if type(results) == "table" then results.values else nil
	if type(values) ~= "table" then
		return intent
	end
	local reads: { Read } = {}
	for _, one in values do
		if type(one) == "table" and type(one.value) == "string" and not blank(one.value) then
			table.insert(reads, { text = one.value, own = one.value, code = false })
		end
	end
	local why = if #reads == 0 then nil else see(self, writer, reads, due)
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

-- A launch, with what is written in the blocks that it brings filtered. Without it, if it can't be: the launch still goes.
-- May yield.
local function cleanLaunch(self: Texts, writer: Writer, intent: Intent, due: boolean): (Intent, Refusal?)
	local blocks = if type(intent.loadout) == "table" then intent.loadout.blocks else nil
	if type(blocks) ~= "table" then
		return intent, nil
	end
	local reads: { Read }, of: { [any]: Read }, texts: { [string]: boolean } = {}, {}, {}
	local why: Refusal? = nil
	for _, block in blocks do
		if type(block) == "table" and block.config ~= nil then
			local read = readConfig(self, writer, block.config)
			of[block] = read
			why = why or read.why
			if read.why ~= nil or read.text == nil or texts[read.text] then
				continue
			elseif #reads == Texts.MOST_LAUNCHED then
				why = why or "often"
			else
				texts[read.text] = true
				table.insert(reads, read)
			end
		end
	end
	why = (if #reads == 0 then nil else see(self, writer, reads, due)) or why
	local kept: { any } = {}
	for i, block in blocks do
		local read = of[block]
		local text = if read == nil then nil else read.text
		local filtered = if text == nil then nil else writer.filtered[text]
		kept[i] = block
		if read == nil or (read.why == nil and text == nil) then
			continue
		elseif read.why == nil and read.code and filtered == text then
			self.coder = writer.id
			continue
		elseif read.why == nil and read.code and filtered ~= nil then
			why = why or "code"
		end
		local shown: any = table.clone(block)
		shown.config = if read.why == nil and not read.code then filtered else nil
		kept[i] = shown
	end
	local out, loadout = table.clone(intent), table.clone(intent.loadout)
	loadout.blocks, out.loadout = kept, loadout
	return out, why
end

-- One intent that isn't a snapshot, with its text filtered; or why not. Then whether it sets a block to bytes, as a
-- processor to its program, and whether that may wait for its minute. May yield.
local function clean(self: Texts, writer: Writer, intent: Intent, due: boolean): (Intent?, Refusal?, boolean, boolean)
	local field: string
	if intent.type == "menuBuilderChoose" then
		local menu, why = cleanMenu(self, writer, intent, due)
		return menu, why, false, false
	elseif intent.type == "playSector" then
		local launch, why = cleanLaunch(self, writer, intent, due)
		return launch, why, false, false
	elseif intent.type == "sendChatMessage" then
		-- NetClient.sendChatMessage takes the newlines out before it looks for a command.
		local message = if type(intent.message) == "string" then string.gsub(intent.message, "\n", "") else ""
		local command = string.match(message, "^/(%S*)")
		if command == nil or Texts.CHAT[command] then
			return nil, "chat", false, false
		end
		field = "message"
	elseif intent.type == "tileConfig" then
		field = "value"
	elseif intent.type == "renameSector" then
		field = "name"
	elseif intent.type == "pingLocation" or intent.type == "textInputResult" then
		field = "text"
	else
		return intent, nil, false, false
	end

	local read = readConfig(self, writer, intent[field])
	local text = read.text
	if read.why ~= nil then
		return nil, read.why, read.code, false
	elseif text == nil then
		return intent, nil, read.code, false
	elseif field == "message" and string.match(text, "^/%S*%s*[%dyYnN]?%s*$") ~= nil then
		-- "/help 2" and "/vote y" say nothing in the player's own words. An unknown command is told to nobody else.
		return intent, nil, false, false
	end
	local why = see(self, writer, { read }, due)
	local out = table.clone(intent)
	if why ~= nil then
		-- A ping goes out without its text, and a question isn't answered.
		out.text = nil
		return if field == "text" then out else nil, why, read.code, read.code and why == "soon"
	end
	local filtered = writer.filtered[text]
	if read.code and filtered ~= text then
		return nil, "code", true, false
	elseif read.code then
		self.coder = writer.id
		return intent, nil, true, false
	end
	out[field] = filtered
	return out, nil, false, false
end

-- A snapshot without the plans whose texts the filter hasn't seen or won't have, and those of them it has yet to see.
local function plansOf(self: Texts, writer: Writer, intent: Intent): (Intent, { Read })
	local plans, unseen: { Read } = {}, {}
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
			table.insert(unseen, read)
		end
	end
	local out = table.clone(intent)
	out.plans = plans
	return out, unseen
end

-- Whether a thread is still at it. Roblox stops one for good that goes on too long, and nothing runs at its end.
local function at(thread: thread?): boolean
	return thread ~= nil and coroutine.status(thread) ~= "dead"
end

-- Runs what a player does once what they did before is through. May yield. Returns whether it will: too much may wait.
local function enqueue(writer: Writer, run: () -> ()): boolean
	if #writer.waiting >= Texts.MOST_WAITING then
		return false
	end
	table.insert(writer.waiting, run)
	if at(writer.runner) then
		return true
	end
	writer.runner = coroutine.running()
	while #writer.waiting > 0 do
		local ok, problem = pcall(table.remove(writer.waiting, 1) :: any)
		if not ok then
			warn(`Rodustry: an intent failed: {problem}`)
		end
	end
	writer.runner = nil
	return true
end

-- Has a program wait for its minute, in the place of the one that waits for the same building. Returns whether it does.
local function postpone(self: Texts, new: Later): boolean
	local count = 0
	for i, one in self.later do
		if one.writer == new.writer then
			if one.build == new.build then
				self.later[i] = new
				return true
			end
			count += 1
		end
	end
	if count >= Texts.MOST_LATER then
		return false
	end
	table.insert(self.later, new)
	return true
end

-- Passes a player's intent on to `apply`, once the filter has seen its texts. May yield. Without a place, a program that
-- comes too soon doesn't wait.
function Texts.pass(self: Texts, player: Player, intent: Intent, apply: Apply, place: Place?)
	local writer = writerOf(self, player)
	if intent.type == "clientSnapshot" then
		if type(intent.plans) ~= "table" or #intent.plans == 0 or #intent.plans > MOST_PLANS then
			apply(intent, false)
			return
		end
		local seen, unseen = plansOf(self, writer, intent)
		apply(seen, false)
		if #unseen > 0 and not at(writer.planner) then
			writer.planner = coroutine.running()
			-- Whatever it says: the next snapshot has them again.
			see(self, writer, unseen, false)
			writer.planner = nil
		end
		return
	end

	local build = if place ~= nil and intent.type == "tileConfig" then place.build() else nil
	enqueue(writer, function()
		local out, why, program, may = clean(self, writer, intent, false)
		if not writer.here then
			return
		end
		if program and build ~= nil then
			if may then
				local later: Later = {
					player = player,
					writer = writer,
					build = build,
					place = place :: Place,
					intent = intent,
					apply = apply,
					due = false,
				}
				if postpone(self, later) then
					(place :: Place).waits()
					return
				end
			end
			-- What is set now is newer than what waits, whoever's that is. What isn't taken is newer than their own.
			drop(self, if out ~= nil then nil else writer, build)
		end
		if out ~= nil then
			apply(out, false)
		end
		if why ~= nil then
			self.refused(player, why, intent, false)
		end
	end)
end

-- Applies a program whose minute is over, or says why not. May yield.
local function finish(self: Texts, one: Later)
	one.due = false
	if table.find(self.later, one) == nil then
		return
	elseif one.place.build() ~= one.build then
		drop(self, one.writer, one.build)
		return
	end
	local out, why, _, may = clean(self, one.writer, one.intent, true)
	-- While the filter had it, they may have left, or someone set another program.
	if may or table.find(self.later, one) == nil then
		return
	end
	drop(self, nil, one.build)
	if one.place.build() ~= one.build then
		return
	elseif out ~= nil then
		one.apply(out, true)
	elseif why ~= nil then
		self.refused(one.player, why, one.intent, true)
	end
end

-- Has the programs that waited for their minute go on: to call often.
function Texts.update(self: Texts)
	if #self.later == 0 then
		return
	end
	local now = self.clock()
	local first: { [Writer]: boolean } = {}
	for _, one in table.clone(self.later) do
		if first[one.writer] then
			continue
		end
		first[one.writer] = true
		if not one.due and self.news:has(one.writer.id, 1, now) then
			one.due = true
			task.spawn(function()
				if not enqueue(one.writer, function()
					finish(self, one)
				end) then
					one.due = false
				end
			end)
		end
	end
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
