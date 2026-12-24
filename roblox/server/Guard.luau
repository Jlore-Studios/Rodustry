--!strict
-- Rodustry: original file (GPL-3.0).
-- Runs the functions that a place gives the server (init, Server.start). Each call has a thread of its own, so one that
-- yields holds up nothing, and one that errors is a warning in the server's log and stops nothing. And says what is wrong with
-- a text of the place's.
local Guard = {}

-- Calls a place's function, `what` for the log. answer hears whether it went well, and then what it returned: before
-- this returns, in the caller's own thread, unless the function yields.
function Guard.ask(what: string, run: (...any) -> ...any, answer: (ok: boolean, ...any) -> (), ...: any)
	local given: any = table.pack(...)
	local out: any = nil
	local late = false
	task.spawn(function()
		out = table.pack(xpcall(run :: any, debug.traceback :: any, table.unpack(given, 1, given.n)))
		if not out[1] then
			warn(`Rodustry: the place's {what} failed: {out[2]}`)
		end
		if late then
			answer(table.unpack(out, 1, out.n))
		end
	end)
	if out ~= nil then
		answer(table.unpack(out, 1, out.n))
	else
		late = true
	end
end

-- The same for one whose answer is of no use.
function Guard.tell(what: string, run: (...any) -> ...any, ...: any)
	Guard.ask(what, run, function() end, ...)
end

-- How many bytes a text of the place's may have: many screens full, and well within what one packet to a client takes.
Guard.MOST_TEXT = 10000

-- What is wrong with a text that the place gives for players to read, or nil.
function Guard.wrongText(text: any): string?
	if type(text) ~= "string" then
		return `it is a text, not a {type(text)}`
	elseif utf8.len(text) == nil then
		return "it isn't UTF-8"
	elseif #text > Guard.MOST_TEXT then
		return `it has {Guard.MOST_TEXT} bytes at most, not {#text}`
	end
	return nil
end

return table.freeze(Guard)
