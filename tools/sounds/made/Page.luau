--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- The page to listen to (build/sounds/index.html): the scenes, then each family with its sounds, what each is for, and a
-- picture of it. It works from the folder, without a server or anything from the net.
--
-- A browser leaves a gap where an audio file comes round. So a loop is a script beside the page as well, with its samples in
-- it, and plays through Web Audio, which leaves none.
local Family = require("./Family")
local Scenes = require("./Scenes")
local Sounds = require("./Sounds")

local Page = {}

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

-- A file as a script that hands it to the page.
function Page.script(name: string, file: buffer): string
	local size = buffer.len(file)
	local out = buffer.create((size + 2) // 3 * 4)
	local at = 0
	for i = 0, size - 1, 3 do
		local a = buffer.readu8(file, i)
		local b = if i + 1 < size then buffer.readu8(file, i + 1) else 0
		local c = if i + 2 < size then buffer.readu8(file, i + 2) else 0
		local all = a * 65536 + b * 256 + c
		buffer.writeu8(out, at, string.byte(ALPHABET, all // 262144 + 1))
		buffer.writeu8(out, at + 1, string.byte(ALPHABET, all // 4096 % 64 + 1))
		buffer.writeu8(out, at + 2, if i + 1 < size then string.byte(ALPHABET, all // 64 % 64 + 1) else 61)
		buffer.writeu8(out, at + 3, if i + 2 < size then string.byte(ALPHABET, all % 64 + 1) else 61)
		at += 4
	end
	return `loaded("{name}","{buffer.tostring(out)}");\n`
end

local function safe(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

local HEAD = [[<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width">
<title>Rodustry's sounds</title>
<style>
:root { color-scheme: dark; }
body { margin: 0 auto; max-width: 1240px; padding: 24px 20px 80px; background: #15161b; color: #d9d9e0; font: 15px/1.45 system-ui, sans-serif; }
h1 { font-size: 26px; margin: 0 0 6px; } h2 { font-size: 19px; margin: 38px 0 4px; }
p { margin: 4px 0; max-width: 78ch; color: #a9aab6; }
nav { position: sticky; top: 0; z-index: 1; background: #15161bf2; padding: 10px 0; display: flex; flex-wrap: wrap; gap: 4px 14px; align-items: center; border-bottom: 1px solid #33343f; }
nav a { color: #9fc4ee; text-decoration: none; font-size: 14px; } nav label { margin-left: auto; font-size: 14px; }
.sounds { display: grid; grid-template-columns: repeat(auto-fill, minmax(330px, 1fr)); gap: 14px; margin-top: 12px; }
.sound { background: #1e2027; border-radius: 6px; overflow: hidden; display: flex; flex-direction: column; }
.sound img { width: 100%; height: 176px; display: block; background: #000; }
.sound div { padding: 8px 12px 11px; }
button { font: inherit; font-weight: 600; color: #15161b; background: #ffd37f; border: 0; border-radius: 4px; padding: 5px 14px; min-width: 210px; text-align: left; cursor: pointer; }
button:hover { background: #ffe2a8; } button.on { background: #86dc9a; }
button:focus-visible { outline: 2px solid #9fc4ee; outline-offset: 2px; }
.facts { font-size: 13px; color: #8b8d9b; margin: 6px 0 2px; } .use { font-size: 14px; color: #c5c6d0; }
.doubt { font-size: 14px; color: #ffb27d; }
audio { width: 100%; max-width: 620px; margin-top: 8px; }
</style>
<h1>Rodustry's sounds</h1>
<p>All made by a program (tools/sounds/made), which nobody could hear while it was written. Tell what is wrong by a sound's name.</p>
]]

local TAIL = [[
<script>
var context, playing = {}, waiting = {}, samples = {};
function asInGame() { return document.getElementById("game").checked; }
function level(b) { return asInGame() ? Math.min(+b.dataset.volume, 1) : 1; }
function stop(name) { var p = playing[name]; if (p) { p.end(); p.button.classList.remove("on"); delete playing[name]; } }
function loaded(name, text) {
  var raw = atob(text), bytes = new Uint8Array(raw.length);
  for (var i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
  var view = new DataView(bytes.buffer), n = (bytes.length - 44) / 2;
  var made = context.createBuffer(1, n, 44100), data = made.getChannelData(0);
  for (var j = 0; j < n; j++) data[j] = view.getInt16(44 + 2 * j, true) / 32768;
  samples[name] = made;
  if (waiting[name]) { round(name, waiting[name]); delete waiting[name]; }
}
function round(name, button) {
  var source = context.createBufferSource(), size = context.createGain();
  source.buffer = samples[name]; source.loop = true; size.gain.value = level(button);
  source.connect(size); size.connect(context.destination); source.start();
  button.classList.add("on");
  playing[name] = { button: button, end: function () { source.stop(); } };
}
document.addEventListener("click", function (e) {
  var b = e.target.closest("button[data-name]"); if (!b) return;
  var name = b.dataset.name;
  if (b.dataset.loop) {
    if (playing[name]) return stop(name);
    context = context || new AudioContext();
    if (samples[name]) return round(name, b);
    waiting[name] = b;
    var s = document.createElement("script"); s.src = "loops/" + name + ".js"; document.body.append(s);
    return;
  }
  var audio = new Audio("made/" + name + ".wav"); audio.volume = level(b); audio.play();
  b.classList.add("on"); audio.onended = function () { b.classList.remove("on"); };
});
</script>
</html>
]]

local function card(made: Sounds.Made): string
	local entry: Family.Entry = made.entry
	local facts = {
		string.format("%.2f s%s", made.seconds, if made.loop then ", goes round" else ""),
		string.format("file %.0f LUFS", made.target),
		string.format("played at %g", entry.volume),
	}
	return `<div class="sound" id="{made.name}"><img src="pictures/{made.name}.png" alt="" loading="lazy"><div>`
		.. `<button data-name="{made.name}" data-volume="{entry.volume}"{if made.loop then ' data-loop="1"' else ""}>{made.name}</button>`
		.. `<p class="facts">{table.concat(facts, " · ")}</p><p class="use">{safe(entry.use)}</p>`
		.. (if entry.doubt ~= nil then `<p class="doubt">Listen first: {safe(entry.doubt)}</p>` else "")
		.. "</div></div>\n"
end

-- The page. `missing` is what each scene lacks, by the scene's file.
function Page.html(missing: { [string]: { string } }): string
	local out = { HEAD, '<nav><a href="#scenes">Scenes</a><a href="#first">Listen first</a>' }
	for _, part in Sounds.FAMILIES do
		table.insert(out, `<a href="#{part.file}">{safe(part.family.title)}</a>`)
	end
	table.insert(out, '<label><input type="checkbox" id="game"> as loud as in the game</label></nav>\n')
	table.insert(out, '<h2 id="scenes">Three moments, mixed as the game does</h2>\n')
	for _, scene in Scenes.list do
		table.insert(out, `<h3>{safe(scene.title)}</h3><p>{safe(scene.about)}</p>`)
		if #missing[scene.file] > 0 then
			table.insert(out, `<p>Not made yet, and left out: {table.concat(missing[scene.file], ", ")}.</p>`)
		end
		table.insert(out, `<audio controls preload="none" src="scenes/{scene.file}.wav"></audio>\n`)
	end
	table.insert(out, '<h2 id="first">Listen to these first</h2><p>The ones that their maker trusts least.</p><ul>\n')
	for _, name in Sounds.names do
		local made = Sounds.byName[name]
		if made.entry.doubt ~= nil then
			table.insert(out, `<li><a href="#{name}" style="color:#9fc4ee">{name}</a>: {safe(made.entry.doubt)}</li>\n`)
		end
	end
	table.insert(out, "</ul>\n")
	for _, part in Sounds.FAMILIES do
		local family = part.family
		table.insert(
			out,
			`<h2 id="{part.file}">{safe(family.title)}</h2><p>About {family.loudness} LUFS as the game plays them.</p><div class="sounds">\n`
		)
		for _, name in Sounds.names do
			if Sounds.byName[name].file == part.file then
				table.insert(out, card(Sounds.byName[name]))
			end
		end
		table.insert(out, "</div>\n")
	end
	table.insert(out, TAIL)
	return table.concat(out)
end

return Page
