--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/builder/UiHotReload.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: reload catches what Luau raises, as a Throwable.

-- Shows a file of a menu's source, and shows it again each time the file changes.
local Align = require("../../arc/util/Align")
local BaseDialog = require("../dialogs/BaseDialog")
local FileChooser = require("../FileChooser")
local JavaString = require("../../java/JavaString")
local Strings = require("../../arc/util/Strings")
local Throwable = require("../../java/Throwable")
local Time = require("../../arc/util/Time")
local UiDslParser = require("./UiDslParser")
local UiTreeBuilder = require("./UiTreeBuilder")
local Vars = require("../../Vars") :: any

local UiHotReload = {}

-- The line of the source that an exception's message names, with the message, or nil.
local function describe(file: any, message: string): string?
	local at = string.find(message, "line ", 1, true)
	if at == nil then
		return nil
	end
	local actualLine = Strings.parseInt(string.sub(message, at + 5))
	if actualLine <= 0 then
		return nil
	end
	-- Java's split leaves out the empty ones at the end.
	local lines = string.split(file:readString(), "\n")
	while #lines > 1 and lines[#lines] == "" do
		table.remove(lines)
	end
	if actualLine >= #lines then
		return nil
	end
	return `[red]Error:[] {message}\n\nLine: [red]{JavaString.trim(lines[actualLine])}`
end

function UiHotReload.reload(file: any, dialog: any)
	local cont = dialog.cont
	local ok, thrown = pcall(function()
		cont:clear()
		cont:background(nil)
		UiTreeBuilder.build(cont, UiDslParser.parse(file:readString()), function(result: any)
			Vars.ui:showInfo(result:toString())
		end)
	end)
	if ok then
		return
	end

	local e = Throwable.of(thrown)
	cont:clearChildren()
	local message = e:getMessage()
	if message ~= nil then
		local fine, text = pcall(describe, file, message)
		if fine and text ~= nil then
			cont:add(text)
		end
	end
	if cont:getChildren():isEmpty() then
		cont:add("[red]Error reading file![] \n" .. Strings.getStackTrace(e)):center():labelAlign(Align.center)
	end
end

function UiHotReload.show()
	FileChooser.open({ "msui" }):submit(function(file: any)
		local lastUpdate, debounceTime = file:lastModified(), 0
		local modified = false

		local dialog = BaseDialog.new("Mindustry DSL Preview")
		dialog:update(function()
			if lastUpdate ~= file:lastModified() then
				lastUpdate = file:lastModified()
				modified = true
				debounceTime = Time.millis()
			end

			if modified and Time.timeSinceMillis(debounceTime) > 100 then
				modified = false
				UiHotReload.reload(file, dialog)
			end
		end)
		UiHotReload.reload(file, dialog)
		dialog:addCloseButton()
		dialog:show()
	end)
end

return table.freeze(UiHotReload)
