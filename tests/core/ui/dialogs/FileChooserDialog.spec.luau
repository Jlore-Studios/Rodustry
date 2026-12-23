--!strict
-- Rodustry: original file (GPL-3.0).
-- FileChooserDialog against upstream's: the "files" case of tools/extract/VectorsArcDialogs.java.
local dialogs = require("../../../dialogs")
local Core = require("../../../../src/core/arc/Core")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileChooser = require("../../../../src/core/ui/FileChooser")
local FileChooserDialog = require("../../../../src/core/ui/dialogs/FileChooserDialog")
local FileSystem = require("../../../../src/core/java/FileSystem")
local ImageButton = require("../../../../src/core/arc/scene/ui/ImageButton")
local MockFiles = require("../../../../src/core/arc/mock/MockFiles")
local TextButton = require("../../../../src/core/arc/scene/ui/TextButton")

-- What one of the game's own choosers is asked.
local function chooser(open: boolean, extensions: { string }): any
	local params = FileChooser.FileChooserParams.new():open(open):extensions(extensions):title("abc")
	params.handler = function(file: any)
		dialogs.tell("chooses " .. file:toString())
	end
	return params
end

return {
	["it goes through folders, and opens and saves files"] = function()
		local system = FileSystem.current
		FileSystem.current = FileSystem.memory()
		local root = Fi.new("/tmp/abcFM")
		for _, name in
			{
				"b/cab.x",
				"b/M/a.x",
				"b/M/.a",
				"b/b.x",
				"b/B2.x",
				"b/C.x",
				"b/a b.x",
				"b/[c].x",
				"b/bc.c",
				"b/.b.x",
				"b/cab abc cab abc cab abc cab abc cab abc cab abc cab abc cab abc.x",
				"b/x/F/c.x",
				"a/a.x",
				"M/c.c",
			}
		do
			root:child(name):writeString("a")
		end
		local texts = { "", "a.x", "  ", " c", "a b.x", "M", "none" }
		local ok, e = pcall(dialogs.play, "files", function()
			local files: any = MockFiles.new()
			function files.getExternalStoragePath(_: any): string
				return "/tmp/abcFM/b"
			end
			local core = Core :: any
			core.files = files
			local function filter(file: any): boolean
				return file:extEquals("x")
			end
			local function chosen(what: string): (any) -> ()
				return function(file)
					dialogs.tell(`{what} {file:toString()}`)
				end
			end
			dialogs.all = {
				FileChooserDialog.new("abc", filter, true, chosen("opens")),
				FileChooserDialog.new("cab", filter, false, chosen("saves")),
				FileChooserDialog.new("cab", filter, false),
				FileChooser.createFallbackFileChooser(chooser(false, { "c", "x" })),
			}
		end, {
			name = function(v)
				dialogs.type(0, texts[v + 1])
			end,
			file = function(v)
				dialogs.nth(TextButton, v):fireClick()
			end,
			go = function(v)
				dialogs.nth(ImageButton, v):fireClick()
			end,
			ask = function()
				FileChooser.showFallbackFileChooser(chooser(true, { "x", "c" }))
			end,
			last = function()
				dialogs.tell(FileChooserDialog.getLastDirectory():toString())
			end,
			["else"] = function()
				FileChooserDialog.setLastDirectory(root:child("a"))
			end,
			gone = function()
				FileChooserDialog.setLastDirectory(root:child("none"))
			end,
			done = function() end,
		})
		FileSystem.current = system
		FileChooserDialog.homeDirectory, FileChooserDialog.lastDirectory = nil, nil
		if not ok then
			error(e, 0)
		end
	end,
}
