--!strict
-- Rodustry: original file (GPL-3.0).
-- Every screen of the interface as the client's Roblox objects show it, beside upstream's own scene as its sprite batch draws it: as it opens
-- and closes, halfway, once it stands, and after things changed behind it (window.luau says what is compared).
--
--   lune run tools/sight/interface game phone      the lists of behind.luau, the sizes of window.luau and tests/roblox/screens.luau
--   SCALE=150 ...                                  the interface's scale, in percent
--   PART=2/4 ...                                   the second of four parts of the list
--   ONLY="the chat" ...                            the screens whose name has this
--   PICTURES=1 ...                                 a picture of each look, and not only of those that differ, in build/sight
--
-- What differs as the client has it, and no more once it has drawn all its panes anew, is told as "late". It ends with 1 if anything stays.
local fs = require("@lune/fs")
local process = require("@lune/process")

local Window = require("./window")
local behind = require("./behind")
local items = require("./items")
local paint = require("./paint")

local Vars = require("../../src/core/Vars") :: any

local FOLDER = "build/sight"
local MOST = tonumber(process.env.MOST) or 3
local ONLY, PICTURES = process.env.ONLY, process.env.PICTURES ~= nil
-- As faces.luau has it.
local LATE = 30

local which, size = process.args[1] or "game", process.args[2] or "window"
local part, of = string.match(process.env.PART or "1/1", "(%d+)/(%d+)")
local scale = tonumber(process.env.SCALE)
local looks, faults, lates = 0, 0, 0
local unknown: { [string]: number } = {}

fs.writeDir(FOLDER)

local function picture(name: string, look: Window.Look)
	local file = string.gsub(`{which}-{size}-{name}`, "[^%w]+", "-")
	fs.writeFile(
		`{FOLDER}/{file}.png`,
		paint.png(items.paint(look.shown, look.width, look.height), items.paint(look.wanted, look.width, look.height))
	)
end

local clock = os.clock()
Window.playing(size, function(it, look)
	-- By what differs and where: a fault of what is always there is told once.
	local told: { [string]: number } = {}
	local function check(name: string, seen: Window.Look, acts: boolean)
		looks += 1
		for what, count in seen.unknown do
			unknown[what] = math.max(unknown[what] or 0, count)
		end
		if PICTURES then
			picture(name, seen)
		end
		-- A dialog of upstream's that fades as one buffer has no picture here.
		if #seen.patches == 0 or seen.unknown["no picture of framebuffer"] ~= nil then
			return
		end
		local again = look.forced(acts)
		if #again.patches == 0 then
			lates += 1
			print(`{which} {size}, {name}: late, {#seen.patches} patches`)
			print(items.text(seen.patches, 1))
			return
		end
		faults += 1
		local new = {}
		for _, patch in again.patches do
			local key =
				`{patch.left // 64} {patch.top // 64} {string.match(patch.shown[1] or "", "^.- at")} {string.match(
					patch.wanted[1] or "",
					"^.- at"
				)}`
			if told[key] == nil then
				table.insert(new, patch)
			end
			told[key] = (told[key] or 0) + 1
		end
		if #new > 0 then
			print(`{which} {size}, {name}: {#again.patches} patches differ, {#new} of them not seen before`)
			print(items.text(new, MOST))
			picture(name, again)
		end
	end

	local list = behind.LISTS[which](it)
	if Vars.state:isGame() then
		Vars.state.rules.waveTimer = false
	else
		Vars.ui.menufrag.renderer.flyers = 0
	end
	-- While a screen opens or closes: twice before it stands.
	local settle, halfway = it.settle, nil :: string?
	it.settle = function()
		local name = halfway
		if name ~= nil then
			halfway = nil
			it.shown.frame(3)
			check(`{name}, halfway`, look.now(), false)
			it.shown.frame(4)
			check(`{name}, further`, look.now(), false)
		end
		settle()
	end
	local function stand(name: string)
		local logic = Vars.logic
		logic.update = function() end
		it.shown.frame(LATE)
		check(name, look.anew(), true)
		logic.update = nil
	end
	for i, screen in list do
		if
			i % tonumber(of) :: number ~= (tonumber(part) :: number) % tonumber(of) :: number
			or (ONLY ~= nil and string.find(screen.name, ONLY, 1, true) == nil)
		then
			continue
		end
		local ok, thrown = xpcall(function()
			halfway = `{screen.name}, opening`
			screen.open(it)
			it.settle()
			halfway = nil
			stand(screen.name)
			for round = 1, 2 do
				behind.stir(i * 2 + round)
				it.shown.frame(2)
				check(`{screen.name}, as it changes {round}`, look.now(), false)
				stand(`{screen.name}, changed {round}`)
			end
			settle()
			halfway = `{screen.name}, closing`
			behind.leave(it, screen)
			halfway = nil
			stand(`after {screen.name}`)
		end, debug.traceback)
		if not ok then
			halfway = nil
			faults += 1
			print(`{which} {size}, {screen.name}: ERROR {string.sub(tostring(thrown), 1, 700)}`)
			pcall(behind.leave, it, screen)
		end
	end
end, { scale = scale })()
for what, count in unknown do
	print(`{which} {size}: not looked at: {what}, up to {count} times`)
end
print(
	`{which} {size}: {looks} looks, {faults} with something that differs, {lates} with something that was only late, {math.round(
		os.clock() - clock
	)} s`
)
process.exit(if faults > 0 then 1 else 0)
