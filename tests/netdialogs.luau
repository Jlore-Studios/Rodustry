--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of the network's dialogs, of Http and of LegacyIO's servers: the replay of what
-- tools/extract/VectorsEntitiesDialogs.java's cases do, step by step. Its header has the format, and the words, servers and
-- pages the steps name are in the vectors. Nothing answers the dialogs until a step does.
local fs = require("@lune/fs")
local dialogs = require("./dialogs")
local json = require("../tools/json")
local keep = require("./keep")
local AdminsDialog = require("../src/core/ui/dialogs/AdminsDialog")
local Administration = require("../src/core/net/Administration")
local BansDialog = require("../src/core/ui/dialogs/BansDialog")
local Button = require("../src/core/arc/scene/ui/Button")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../src/core/java/ByteArrayOutputStream")
local Core = require("../src/core/arc/Core") :: any
local DataOutputStream = require("../src/core/java/DataOutputStream")
local Dialog = require("../src/core/arc/scene/ui/Dialog")
local Events = require("../src/core/arc/Events")
local EventType = require("../src/core/game/EventType")
local Fi = require("../src/core/arc/files/Fi")
local FileSystem = require("../src/core/java/FileSystem")
local Gamemode = require("../src/core/game/Gamemode") :: any
local Group = require("../src/core/arc/scene/Group")
local Groups = require("../src/core/gen/Groups") :: any
local Host = require("../src/core/net/Host")
local HostDialog = require("../src/core/ui/dialogs/HostDialog")
local Http = require("../src/core/arc/util/Http") :: any
local Icon = require("../src/core/gen/Icon") :: any
local Image = require("../src/core/arc/scene/ui/Image")
local ImageButton = require("../src/core/arc/scene/ui/ImageButton")
local JoinDialog = require("../src/core/ui/dialogs/JoinDialog")
local JavaEnum = require("../src/core/java/JavaEnum")
local Label = require("../src/core/arc/scene/ui/Label")
local Log = require("../src/core/arc/util/Log")
local Mathf = require("../src/core/arc/math/Mathf") :: any
local Obj = require("../src/core/java/Obj")
local Player = require("../src/core/entities/Player") :: any
local Seq = require("../src/core/arc/struct/Seq")
local Sounds = require("../src/core/gen/Sounds") :: any
local TextField = require("../src/core/arc/scene/ui/TextField")
local Throwable = require("../src/core/java/Throwable")
local Time = require("../src/core/arc/util/Time") :: any
local Tooltip = require("../src/core/arc/scene/ui/Tooltip")
local TraceDialog = require("../src/core/ui/dialogs/TraceDialog")
local Vars = require("../src/core/Vars") :: any
local Version = require("../src/core/core/Version") :: any
local players = require("./players")

local netdialogs = {}

local DIR = "/tmp/net"

local vectors: any = nil

-- The vectors with each step's tree as tests/dialogs.luau has it: the file has an element as [i, children...], where
-- elements[i + 1] is the element, or as 0 where it is the step before's.
local function load(): any
	if vectors ~= nil then
		return vectors
	end
	vectors = json.decode(fs.readFile("data/upstream/vectors/net-dialogs.json"))
	local function whole(packed: any): any
		if packed == 0 then
			return 0
		end
		local node = table.clone(vectors.elements[packed[1] + 1])
		if node.children ~= nil then
			node.children = {}
			for i = 2, #packed do
				node.children[i - 1] = whole(packed[i])
			end
		end
		return node
	end
	for _, steps in vectors.cases do
		for _, step in steps do
			step[3] = whole(step[3])
		end
	end
	return vectors
end

local function tell(what: string)
	dialogs.tell((string.gsub(string.gsub(what, DIR, ""), "\n", "/")))
end

-- A server by its name in the vectors.
local function host(name: string): any
	local h = load().hosts[name]
	return Host.new(h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8], h[9], Gamemode[h[10]], h[11], h[12], h[13])
end

local function thrown(class: string, message: string?): any
	return Throwable.new(class, message)
end

-- What the dialogs asked, and what the steps go on with.
local pings: { { address: string, valid: (any) -> (), failed: (any) -> () } } = {}
local web: { { request: any, respond: any, fail: any } } = {}
local nearby: any, searched: any, confirmed: any, denied: any, cancel: any, connected: any
local client, online = false, false
local hosting: string? = nil
local join: any, dialog: any = nil, nil

local net: any = {
	active = function()
		return online
	end,
	client = function()
		return client
	end,
	reset = function()
		tell("net.reset")
	end,
	connect = function(_, ip: string, port: number, success: () -> ())
		tell(`connect {ip} {port}`)
		connected = success
	end,
	host = function(_, port: number)
		tell(`host {port}`)
		if hosting ~= nil then
			error(thrown("java.io.IOException", if hosting == "null" then nil else hosting), 0)
		end
	end,
	discoverServers = function(_, cons: (any) -> (), done: () -> ())
		tell("discover")
		nearby, searched = cons, done
	end,
	pingHost = function(_, address: string, port: number, valid: (any) -> (), failed: (any) -> ())
		tell(`ping {address} {port}`)
		table.insert(pings, { address = `{address} {port}`, valid = valid, failed = failed })
	end,
}

local ui: any = {
	showInfo = function(_, info: string)
		tell("info " .. info)
	end,
	showInfoFade = function(_, info: string)
		tell("fade " .. info)
	end,
	showConfirm = function(_, title: string, text: string, yes: () -> ())
		tell(`confirm {title} {text}`)
		confirmed = yes
	end,
	showCustomConfirm = function(_, title: string, text: string, yes: string, no: string, run: any, otherwise: any)
		tell(`ask {title} {text} {yes} {no}`)
		confirmed, denied = run, otherwise
	end,
	showException = function(_, text: string, e: any)
		tell(`exception {text} {e:getMessage() or "null"}`)
	end,
	loadfrag = {
		show = function(_, text: string)
			tell("loading " .. text)
		end,
		hide = function()
			tell("loaded")
		end,
		setButton = function(_, listener: () -> ())
			tell("cancellable")
			cancel = listener
		end,
	},
	listfrag = {
		rebuild = function()
			tell("list.rebuild")
		end,
	},
	editor = {
		hide = function()
			tell("editor.hide")
		end,
	},
}

-- Steps ---------------------------------------------------------------------------------------------------------------

local function each(e: any, cons: (any) -> ())
	cons(e)
	if Obj.instanceOf(e, Group) then
		for _, child in e:getChildren() do
			each(child, cons)
		end
	end
end

local function top(): any
	local all = Core.scene.root:getChildren()
	for i = all.size - 1, 0, -1 do
		if Obj.instanceOf(all:get(i), Dialog) then
			return all:get(i)
		end
	end
	return nil
end

-- Whether it's a button with this icon, Icon.x, or with a text that has this, or "any" button.
local function isButton(button: any, what: string): boolean
	if not Obj.instanceOf(button, Button) then
		return false
	end
	local icon = string.match(what, "^Icon%.(.*)$")
	if icon ~= nil and not Obj.instanceOf(button, ImageButton) then
		return false
	end
	local has = what == "any"
	each(button, function(e)
		if icon == nil and Obj.instanceOf(e, Label) then
			has = has or string.find(Obj.toString(e:getText()), what, 1, true) ~= nil
		elseif icon ~= nil and Obj.instanceOf(e, Image) then
			has = has or e:getDrawable() == Icon[icon]
		end
	end)
	return has
end

local function find(what: string): any
	local name, k = string.match(what, "^(.*)#(%d+)$")
	local found = {}
	each(top(), function(e)
		if isButton(e, name or what) then
			table.insert(found, e)
		end
	end)
	return found[(tonumber(k) or 0) + 1] or error(`only {#found} of {what}`)
end

local function pinged(address: string): any
	for i, ping in pings do
		if ping.address == address then
			return table.remove(pings, i)
		end
	end
	error("no ping of " .. address)
end

local function legacy(what: string): buffer
	local bytes = ByteArrayOutputStream.new()
	local out = DataOutputStream.new(bytes)
	local all = if what == "" then {} else string.split(what, ",")
	out:writeInt(#all)
	if #all > 0 then
		out:writeUTF("io.anuke.mindustry.ui.dialogs.JoinDialog$Server")
	end
	for _, one in all do
		if one == "cut" then
			break
		end
		local at = string.split(one, " ")
		out:writeUTF(at[1])
		out:writeInt(tonumber(at[2]) :: number)
	end
	return bytes:toByteArray()
end

local function trace(n: string): any
	return if n == "0"
		then Administration.TraceInfo.new(
			"1.2.3.4",
			"uuid==",
			"en_US",
			true,
			false,
			12,
			3,
			{ "1.2.3.4", "5.6.7.8" },
			{ "abc", "[red]cab", "a name that goes on and on and on and on and on" }
		)
		else Administration.TraceInfo.new("::1", "", "", false, true, 0, 0, {}, {})
end

-- What the web answers a request.
local function answer(sent: any, v: string)
	local request = sent.request
	local method = request.methodField.name
	-- the headers it goes with, as the JDK's connection lists them
	local asked = string.gsub(Obj.toString(request.headers), "=(%w+)", "=[%1]")
	tell(`{method} {request.urlField} {asked} {request.timeoutField} {request.timeoutField} {request.followRedirects}`)
	local words = string.split(v, " ")
	if words[1] == "fail" then
		sent.fail(thrown("java.io.IOException", string.sub(v, 6)))
	else
		local body = buffer.fromstring(load().pages[words[2]])
		local headers = { { "x-kind", "first" }, { "x-kind", "again" }, { "X-Kind", "last" } }
		if words[2] ~= "bare" then
			table.insert(headers, 1, { "Content-Length", tostring(buffer.len(body)) })
		end
		sent.respond(tonumber(words[1]), body, headers)
	end
	-- a transport's own, as the recorder's connection has it
	if method == "POST" then
		local stream = request.contentStream
		tell("sent " .. (request.contentField or if stream then buffer.tostring(stream:readAllBytes()) else ""))
	end
end

local ops: { [string]: (string) -> () } = {
	press = function(v)
		find(v):fireClick()
	end,
	settle = function()
		for _ = 1, 5 do
			Core.scene:act(0.5)
		end
	end,
	write = function(v)
		dialogs.type(tonumber(string.sub(v, 1, 1)), string.sub(v, 3))
	end,
	focus = function(v)
		Core.scene:setKeyboardFocus(if v == "" then nil else dialogs.nth(TextField, tonumber(v) :: number))
	end,
	near = function(v)
		nearby(host(v))
	end,
	nearby = function()
		searched()
	end,
	pong = function(v)
		local at = string.split(v, "=")
		pinged(at[1]).valid(host(at[2]))
	end,
	lost = function(v)
		pinged(v).failed(thrown("java.io.IOException", "lost"))
	end,
	waiting = function()
		for _, ping in pings do
			tell(ping.address)
		end
		tell(tostring(#web))
	end,
	forget = function()
		table.clear(pings)
		table.clear(web)
	end,
	reply = function(v)
		answer(table.remove(web, 1), v)
	end,
	yes = function()
		confirmed()
	end,
	no = function()
		denied()
	end,
	cancel = function()
		cancel()
	end,
	connected = function()
		client = true
		connected()
		client = false
	end,
	refused = function()
		connected()
	end,
	hosting = function(v)
		hosting = if v == "" then nil else v
	end,
	clock = function(v)
		Time.setInternalTime(tonumber(v))
	end,
	set = function(v)
		local at = string.split(v, "=")
		Core.settings:put(at[1], if at[2] == "true" then true elseif at[2] == "false" then false else at[2])
	end,
	called = function(v)
		Vars.player.name = v
	end,
	player = function()
		tell(`{Vars.player.name} {Vars.player.color:toString()} {Vars.player.admin}`)
	end,
	mobile = function(v)
		Vars.mobile = v == "true"
	end,
	version = function(v)
		local at = string.split(v, " ")
		Version.build, Version.type = tonumber(at[1]), at[2]
	end,
	servers = function()
		for _, s in join.servers do
			tell(`{s:displayIP()}|{s.ip}|{s.port}`)
		end
		if Core.settings:has("servers") then
			for _, byte in { string.byte(buffer.tostring(Core.settings:getBytes("servers")), 1, -1) } do
				dialogs.tellOn(string.format("%02x", byte))
			end
		end
	end,
	make = function()
		join = JoinDialog.new()
		dialog = join
	end,
	opened = function()
		dialog:show()
	end,
	reconnect = function()
		join:reconnect()
	end,
	fetch = function()
		JoinDialog.fetchServers()
	end,
	fetched = function()
		tell(`{Vars.fetchedServers} {Vars.loadedServerCache}`)
		for _, list in { Vars.defaultServers, Vars.cachedServers } do
			for _, g in list do
				local addresses = table.concat(g.addresses, ",")
				tell(`{g.name}:{addresses}:{g.prioritized}:{g:hidden()}:{g:favorite()}`)
			end
		end
		tell(tostring(Vars.serverCacheFile:exists()))
	end,
	cache = function(v)
		Vars.serverCacheFile:writeString(load().pages[v])
	end,
	blocked = function()
		Vars.serverCacheFile:child("x"):writeString("x")
	end,
	unblocked = function()
		Vars.serverCacheFile:deleteDirectory()
	end,
	be = function(v)
		Vars.forceBeServers = v == "true"
	end,
	legacy = function(v)
		Core.settings:put("server-list", legacy(v))
	end,
	admins = function()
		for _, info in Vars.netServer.admins:getAdmins() do
			tell(info.id)
		end
		Groups.player:each(function(p)
			tell(`{p.name} {p.admin}`)
		end)
	end,
	bans = function()
		for _, info in Vars.netServer.admins:getBanned() do
			tell(info.id)
		end
		for _, ip in Vars.netServer.admins:getBannedIPs() do
			tell(ip)
		end
	end,
	trace = function(v)
		dialog:show(Vars.player, trace(v))
	end,
	tips = function()
		each(Core.scene.root, function(e)
			for _, l in e:getListeners() do
				if Obj.instanceOf(l, Tooltip) then
					each(l:getContainer(), function(x)
						x:act(0)
						if Obj.instanceOf(x, Label) then
							tell("tip:" .. Obj.toString(x:getText()))
						end
					end)
				end
			end
		end)
	end,
	seed = function(v)
		Mathf.rand:setSeed(tonumber(v))
	end,
	http = function(v)
		local at = string.split(v, " ")
		local content = if at[3] == "null" then nil else at[3]
		local request: any
		if at[1] == "POST" then
			request = Http.post(at[2], content)
		elseif at[1] == "STREAM" then
			request = Http.request(Http.HttpMethod.POST, at[2])
				:contentFrom(ByteArrayInputStream.new(buffer.fromstring(content :: string)))
		else
			request = Http.get(at[2]):content(content)
		end
		request:header("a", "b"):timeout(1234):redirects(at[4] == "true")
		local mode = at[5]
		request:error(function(e: any)
			tell("failed " .. e:toString())
			if getmetatable(e) == Http.HttpStatusException then
				local status = e.response:getStatus().name
				tell(`{e.status.name} {e.status.code} {status} {e.response:getResultAsString()}`)
			end
			if mode == "twice" and e:getMessage() ~= "again" or mode == "always" then
				error(thrown("java.lang.IllegalStateException", "again"), 0)
			end
		end)
		request:submit(function(response: any)
			local status = response:getStatus()
			local kind, none = response:getHeader("x-kind"), response:getHeader("none") or "null"
			tell(`answered {status.name} {status.code} {response:getContentLength()} {kind} {none}`)
			if mode == "text" then
				tell(response:getResultAsString())
			elseif mode == "bytes" then
				tell(tostring(buffer.len(response:getResult())))
			elseif mode == "headers" then
				local headers = response:getHeaders()
				local names = headers:keys():toSeq()
				names:sort()
				for _, header in names do
					tell(`{header}={Obj.toString(headers:get(header))}`)
				end
			else
				error(thrown("java.lang.IllegalStateException", "thrown"), 0)
			end
		end)
	end,
	httplog = function(v)
		Http.get(v, function()
			tell("answered")
		end)
	end,
	httpboth = function(v)
		Http.get(v, function()
			tell("answered")
		end, function(e: any)
			tell("failed " .. e:getMessage())
		end)
	end,
	httppost = function(v)
		Http.post(v, function()
			tell("posted")
		end)
	end,
	httpblock = function(v)
		local push = Http.transport
		function Http.transport(request: any, respond: any, fail: any)
			answer({ request = request, respond = respond, fail = fail }, v)
		end
		local ok, e: any = pcall(function()
			Http.get("http://a.b")
				:error(function(failure: any)
					tell("failed " .. failure:toString())
					local message = if failure:getMessage() ~= "thrown" then "thrown" else "out"
					error(thrown("java.lang.IllegalStateException", message), 0)
				end)
				:block(function()
					tell("answered")
					if string.find(v, "bare$") then
						error(thrown("java.lang.IllegalStateException", "thrown"), 0)
					end
				end)
		end)
		Http.transport = push
		tell(if ok then "done" else "lost " .. e:getMessage())
	end,
	httpcodes = function()
		for _, s in JavaEnum.values(Http.HttpStatus) do
			tell(`{s.name} {s.ordinal} {s.code} {Http.byCode(s.code).name}`)
		end
		for _, m in JavaEnum.values(Http.HttpMethod) do
			tell(m.name)
		end
		tell(Http.byCode(599).name)
	end,
	httpnone = function()
		local _, e: any = pcall(Http.get, nil)
		tell(e:getMessage())
		Http.get("http://a")
			:url(nil)
			:error(function(x: any)
				tell(x:toString())
			end)
			:block(function() end)
	end,
}

-- Cases ---------------------------------------------------------------------------------------------------------------

local function people()
	local admins = Administration.new()
	Vars.netServer.admins = admins
	for i, name in { "abc", "[red]cab", "a name that goes on and on and on and on", "bca", "me" } do
		local n = i - 1
		local id, admin = `id{n}`, n % 2 == 0
		admins:updatePlayerJoined(id, `10.0.0.{n}`, name)
		if admin then
			admins:adminPlayer(id, `usid{n}`)
		end
		local p = Player.create()
		p.name = name
		p.admin = admin
		if n < 4 then
			p.con = players.connection(`10.0.0.{n}`, {})
			p.con.uuid = id
		else
			Vars.player = p
		end
		Groups.player:add(p)
	end
	admins:banPlayerID("id1")
	admins:banPlayerID("id2")
	admins:banPlayerIP("10.0.0.3")
end

local MAKES: { [string]: () -> () } = {
	trace = function()
		dialog = TraceDialog.new()
	end,
	admins = function()
		people()
		dialog = AdminsDialog.new()
	end,
	bans = function()
		people()
		dialog = BansDialog.new()
	end,
	host = function()
		dialog = HostDialog.new()
	end,
}

local function play(name: string)
	table.clear(pings)
	table.clear(web)
	nearby, searched, confirmed, denied, cancel, connected = nil, nil, nil, nil, nil, nil
	client, online, hosting, join, dialog = false, false, nil, nil, nil
	local from = load()
	local steps: { [string]: (number) -> () } = {
		online = function(v)
			online = v > 0
		end,
	}
	for step, op in ops do
		steps[step] = function(v)
			local ok, e = pcall(op, from.words[v + 1])
			if not ok then
				-- What upstream throws there, and no other: an address whose port is missing, and a server that answers before
				-- its group was drawn, whose table isn't there yet.
				local missing = string.find(tostring(e), "ArrayIndexOutOfBoundsException", 1, true)
				local undrawn = step == "pong" and string.find(tostring(e), "attempt to index nil with 'left'", 1, true)
				if not missing and not undrawn then
					error(e, 0)
				end
				tell("threw")
			end
		end
	end
	dialogs.play(name, function()
		Vars.ui, Vars.net = ui, net
		Vars.player = Player.create()
		Vars.player.name = ""
		Vars.player.color:set(Vars.playerColors[6])
		Vars.mobile = false
		Vars.netServer = {}
		Vars.netClient = {
			disconnectQuietly = function()
				tell("client.disconnect")
			end,
			beginConnecting = function()
				tell("client.connecting")
			end,
		}
		Vars.logic = {
			reset = function()
				tell("logic.reset")
			end,
		}
		Vars.defaultServers, Vars.cachedServers = Seq.new(), Seq.new()
		Vars.fetchedServers, Vars.loadedServerCache, Vars.forceBeServers = false, false, false
		Vars.serverCacheFile = Fi.new(DIR):child("server_list.json")
		Version.build, Version.type = 146, "official"
		Time.setInternalTime(0)
		Core.settings:defaults({ "ip", "localhost", "name", "", "color-0", 5 } :: { any })
		Log.logger = function(level: any, text: string)
			tell(`{level.name} {string.split(text, "\n")[1]}`)
		end
		Events.on(EventType.HostEvent, function()
			tell("hosted")
		end)
		Events.on(EventType.ClientPreConnectEvent, function(e: any)
			tell("joins " .. e.host.name)
		end)
		function Http.transport(request: any, respond: any, fail: any)
			table.insert(web, { request = request, respond = respond, fail = fail })
		end
		if MAKES[name] ~= nil then
			MAKES[name]()
		end
	end, steps, from)
end

-- A test that plays a case of the vectors, and puts back what it set.
function netdialogs.case(name: string): () -> ()
	return keep({ Core, Vars, Version, Http, Sounds, Log }, {
		it = function()
			local system, time = FileSystem.current, Time.getInternalTime()
			local seed = Mathf.rand
			FileSystem.current = FileSystem.memory()
			Mathf.rand = (require :: any)("../src/core/arc/math/Rand").new()
			Groups.clear()
			local ok, e = pcall(play, name)
			Groups.clear()
			Mathf.rand = seed
			FileSystem.current = system
			Time.setInternalTime(time)
			if not ok then
				error(e, 0)
			end
		end,
	}).it
end

return netdialogs
