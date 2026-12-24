--!strict
-- Rodustry: original file (GPL-3.0).
-- NOT TO BE MERGED, as roblox/client/render/Trials: each switch takes away what it says, in a world that is running, and what it took is
-- back after it.
local assert = require("../assert")
local busyworld = require("./busyworld")
local host = require("./host")
local keep = require("../keep")
local meshes = require("./meshes")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")
local Core = require("../../src/core/arc/Core") :: any
local Vars = require("../../src/core/Vars") :: any

local WIDTH, HEIGHT = 1280, 720

type Frame = (names: string, times: number?, at: number?) -> Counted
type Counted =
	{ decals: number, bare: number, plain: number, guis: number, parked: number, floor: number, text: string }

-- How many there are of each kind, and a line for each part that isn't far below.
local function counted(folder: any): Counted
	local all: Counted = { decals = 0, bare = 0, plain = 0, guis = 0, parked = 0, floor = 0, text = "" }
	local lines = {}
	local sprites = folder:FindFirstChild("Sprites")
	-- Its walls are in a folder of their own.
	for _, floor in folder:GetChildren() do
		all.floor += if floor.Name == "Floor" then #floor:GetChildren() else 0
	end
	for _, part in if sprites ~= nil then sprites:GetChildren() else {} do
		if part.CFrame.Y < -5000 then
			all.parked += 1
			continue
		end
		local decal = part:FindFirstChildWhichIsA("Decal")
		if part:FindFirstChildOfClass("SurfaceGui") ~= nil then
			all.guis += 1
		elseif decal ~= nil then
			all.decals += 1
		elseif part.Transparency == 1 then
			all.bare += 1
		else
			all.plain += 1
		end
		local color = if decal ~= nil then `{decal.Color3} {decal.Transparency}` else `{part.Color} {part.Transparency}`
		-- A turn that comes back can have 0 for -0.
		table.insert(lines, (string.gsub(`{part.CFrame} {part.Size} {color}`, "%-0%f[, ]", "0")))
	end
	table.sort(lines)
	all.text = table.concat(lines, "\n")
	return all
end

-- A running world, and what makes its next picture with these switches on.
local function running(run: (frame: Frame, world: any, trials: any, view: any) -> ())
	local world = host.new()
	world.services.AssetService = meshes.service(world.contents)
	world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	local folder, assets = roblox.Instance.new("Folder"), Assets.new()
	assets.assets = setmetatable({}, {
		__index = function(_self: any, name: any): any
			return { image = `rbxassetid://{name}`, width = 32, height = 32 }
		end,
	}) :: any
	local busy = busyworld.new(4, WIDTH, HEIGHT)
	local ok, why = pcall(function()
		local view = world.load("roblox/client/render/WorldView").new(assets, folder)
		local trials = world.load("roblox/client/render/Trials")
		run(function(names: string, times: number?, at: number?): Counted
			-- Where units fight, but for a look at the base.
			local x = at or 480
			trials.set(names)
			for _ = 1, times or 1 do
				busyworld.step(busy)
				busyworld.frame(busy, x, 200, 4)
				assert.truthy(view:show(busy.list, WIDTH) ~= nil, "the camera has where to look")
				busy.list:begin()
			end
			return counted(folder)
		end, world, trials, view)
	end)
	busy.close()
	if not ok then
		error(why, 0)
	end
end

return keep({ Core, Vars }, {
	["what stands goes by its kind while the picture is held, and is back after it"] = function()
		running(function(frame, _world, trials, view)
			-- A unit's body, which this world's list doesn't ask for.
			view.backend:move({ view.backend:createGroup() }, { 480, 200, 1, 0 }, 1)
			-- Some wait: what one picture had and the next one hasn't.
			frame("", 2, 200)
			frame("", 3)
			local still = frame("still")
			assert.truthy(still.decals > 20 and still.plain > 0 and still.floor > 0, "there is much to see")
			assert.truthy(still.parked > 20 and still.guis > 0, "units, and parts that wait")
			assert.equal(frame("still", 5).text, still.text, "nothing of it changes, while the game goes on")
			local function same(all: Counted, but: { [string]: number }, what: string)
				for _, kind in { "decals", "bare", "plain", "guis", "parked", "floor" } do
					assert.equal((all :: any)[kind], but[kind] or (still :: any)[kind], `{what}: {kind}`)
				end
			end
			trials.MORE = 50
			same(frame("still more"), { parked = still.parked + 50 }, "more")
			same(frame("still parked"), { parked = 0 }, "parked")
			same(frame("still sprites"), { decals = 0, bare = 0, plain = 0 }, "sprites")
			same(frame("still decals"), { decals = 0, bare = still.bare + still.decals }, "decals")
			same(frame("still guis"), { guis = 0 }, "guis")
			same(frame("still floor"), { floor = 0 }, "floor")
			same(frame("still world"), { decals = 0, bare = 0, plain = 0, guis = 0, parked = 0, floor = 0 }, "world")
			local again = frame("still")
			same(again, {}, "back")
			assert.equal(again.text, still.text, "the picture is what it was")
			assert.truthy(frame("").text ~= still.text, "and the game's goes on")
		end)
	end,
	["so many change in each frame of the held picture, and are what they were after it"] = function()
		running(function(frame, world, trials, view)
			view.backend:move({ view.backend:createGroup() }, { 480, 200, 1, 0 }, 1)
			frame("", 3)
			local still = frame("still")
			local moved: { number } = {}
			local move = world.workspace.BulkMoveTo
			world.workspace.BulkMoveTo = function(self: any, parts: { any }, ...: any)
				table.insert(moved, #parts)
				move(self, parts, ...)
			end
			-- How many lines of the picture a frame changes, some of which may lie on each other.
			local function changed(names: string): number
				local before = {}
				for line in string.gmatch(frame(names).text, "[^\n]+") do
					before[line] = (before[line] or 0) + 1
				end
				table.clear(moved)
				trials.step()
				local n = 0
				for line in string.gmatch(counted(view.backend.folder.Parent).text, "[^\n]+") do
					if (before[line] or 0) > 0 then
						before[line] -= 1
					else
						n += 1
					end
				end
				return n
			end
			assert.equal(changed("still"), 0, "nothing by itself")
			assert.equal(changed("still move 10"), 10, "ten")
			assert.equal(#moved, 1, "by one call")
			assert.equal(changed("still move 20 calls"), 20, "twenty")
			assert.equal(#moved, 7, "by seven")
			assert.equal(changed("still move all"), still.decals + still.plain + still.bare, "all of them")
			assert.equal(changed("still size 10"), 10, "sizes")
			assert.equal(changed("still color 10"), 10, "colors")
			assert.equal(changed("still body 5"), 1, "the one body there is")
			trials.step()
			trials.step()
			assert.equal(frame("still").text, still.text, "and back")
			trials.step()
			assert.equal(counted(view.backend.folder.Parent).text, still.text, "nothing goes on")
		end)
	end,
	["the interface and the screen's effects are off, and on again"] = function()
		running(function(frame, world)
			local gui, effect = roblox.Instance.new("ScreenGui"), roblox.Instance.new("ColorCorrectionEffect")
			local off = roblox.Instance.new("ScreenGui")
			off.Enabled = false
			local playerGui = {
				GetDescendants = function(): { any }
					return { gui, off }
				end,
			}
			world.services.Players = {
				LocalPlayer = {
					WaitForChild = function(): any
						return playerGui
					end,
				},
			}
			effect.Parent = world.services.Lighting
			frame("still interface")
			assert.equal(gui.Enabled, false, "the interface is off")
			assert.equal(effect.Enabled, true, "the effects are not")
			frame("still grading")
			assert.equal(gui.Enabled, true, "it is on again")
			assert.equal(off.Enabled, false, "and what was off stays so")
			assert.equal(effect.Enabled, false, "the effects are off")
			frame("")
			assert.equal(effect.Enabled, true, "and on again")
		end)
	end,
	["what isn't told stays as it was, and the sprites are made anew after it"] = function()
		running(function(frame, world, trials, view)
			frame("", 2, 200)
			frame("", 3)
			local backend = view.backend
			local look = { kind = "rect", u = 0, v = 0, u2 = 1, v2 = 1 }
			local sprite, group = backend:create(look), backend:createGroup()
			local calls = 0
			local move = world.workspace.BulkMoveTo
			world.workspace.BulkMoveTo = function(...: any)
				calls += 1
				move(...)
			end
			-- What changed, of all that is asked for.
			local function told(switch: string?): string
				trials.on = if switch ~= nil then { [switch] = true } else {}
				local part = sprite.part
				local size, color, canvas, before = part.Size, part.Color, group.width, calls
				backend:setSize(sprite, size.X * 40 + 8, 8)
				backend:setColor(sprite, 1 - color.R, 0, 0, 1)
				backend:sizeGroup(group, canvas + 8, 8, 1)
				backend:setInGroup(group, 1, look, 0, 0, 0, 8, 8, false, false)
				backend:colorInGroup(group, 1, 255, 1)
				backend:move({ sprite }, { 0, 0, 1, 0 }, 1)
				return table.concat({
					if part.Size ~= size then "sizes" else "-",
					if part.Color ~= color then "colors" else "-",
					if group.width ~= canvas then "labels" else "-",
					if calls > before then "moves" else "-",
				}, " ")
			end
			assert.equal(told(nil), "sizes colors labels moves", "all of it")
			assert.equal(told("sizes"), "- colors labels moves", "sizes")
			assert.equal(told("colors"), "sizes - labels moves", "colors")
			assert.equal(told("labels"), "sizes colors - moves", "labels")
			assert.equal(told("moves"), "sizes colors labels -", "moves")
			trials.on = {}
			backend:destroy(sprite)
			backend:destroy(group)
			assert.truthy(counted(view.backend.folder.Parent).parked > 0, "some wait")
			frame("colors")
			local after = frame("")
			assert.equal(after.parked, 0, "the sprites were made anew")
			assert.truthy(after.decals > 20, "all of them")
		end)
	end,
	["a run goes through all of them, and says what each took"] = function()
		local world = host.new()
		local now, steps = 0, {} :: { [string]: number }
		world.os = {
			clock = function(): number
				now += 0.001
				return now
			end,
		}
		local folder = roblox.Instance.new("Folder")
		local sprites, floor = roblox.Instance.new("Folder"), roblox.Instance.new("Folder")
		sprites.Parent, floor.Parent = folder, folder
		local playerGui = {
			GetDescendants = function(): { any }
				return {}
			end,
		}
		world.services.Players = {
			LocalPlayer = {
				WaitForChild = function(): any
					return playerGui
				end,
			},
		}
		local trials: any = nil
		world.services.RunService = {
			PreRender = {
				Connect = function() end,
				Wait = function()
					trials.apply(sprites, { floor })
					-- A frame without the world is shorter.
					now += if sprites.Parent == nil then 0.1 else 0.2
				end,
			},
		}
		world.services.Stats = setmetatable({}, {
			__index = function(_self: any, name: any): number
				steps[name] = (steps[name] or 0) + 1
				return if name == "RenderCPUFrameTime" then 0.018 else 4000
			end,
		})
		host.attributed(world.workspace)
		trials = world.load("roblox/client/render/Trials")
		trials.MORE = 3
		trials.follow()
		world.workspace:SetAttribute("RodustryTrial", "run")
		local text = world.workspace:GetAttribute("RodustryTrials")
		local rows = 0
		for line in string.gmatch(text, "[^\n]+") do
			if string.find(line, "| 18.00 |", 1, true) ~= nil then
				rows += 1
			end
		end
		assert.equal(rows, #trials.STANDS + #trials.TOLD, "a row for each")
		local function ms(way: string): number
			return tonumber(string.match(text, `| {way} | [%d.]+ | ([%d.]+) |`)) :: number
		end
		assert.truthy(ms("still world") < ms("still") * 0.6, "and its own frames")
		assert.equal(sprites.Parent, folder, "the world is back")
		assert.equal(#sprites:GetChildren(), 0, "and what was added is gone")
	end,
})
