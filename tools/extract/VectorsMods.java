// Rodustry: original file (GPL-3.0). Runs inside upstream's tests module (tools/upstream-test.sh), never in the port.
//
// Writes what upstream's own Mods does with folders and zips of data mods, for tests/core/mod/Mods.spec.luau. Mods run no
// code here (Vars.skipModCode), as they never do in the port.
//
// mods-runs.json: random runs, [run, ...]. A run is {"client": whether there is one, "failed": Vars.failedToLaunch,
//   "settings": [[key, true or false], ...], "files": [[path, text or null, base64 or null], ...] in the data directory,
//   "steps": [[operation, its arguments, what was logged, fired or shown, what it returned, the mods then], ...]}. The
//   mods are texts, as state() makes them, but for what is the same as after the step before: that is null.
//
// mods-colors.json: ContentLoader.loadColors with an image of made-up colors, as [[a pixel, the block of that id, its map
//   color, whether its sprite is square, whether it has a color, the block of its map color], ...]. The pixels that have
//   no block are at the end, with null for the rest.
//
// mods-sprites.json: Mods.loadAsync, which makes an atlas of the game's and the mods' sprites, on a client with an atlas
//   of made-up pages. [{"linear": the setting or null, "files": as in a run, "steps": [[operation, what was logged or fired, what it threw], ...], "pages":
//   [the texts of the atlas' textures, sorted], "regions": [[name, texture, x, y, width, height, splits, pads, scale], ...]
//   by name, "icons": [[the mods' content, its two icons], ...], "error": what getPixmap throws then}, ...]. A texture's
//   text is as in images-packer.json.
//
// A path in the data directory is written without it. Of a line logged with an exception, only what comes before the
// exception's message is written.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.graphics.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.game.EventType.*;
import mindustry.mod.*;
import mindustry.mod.Mods.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Paths;
import java.util.*;
import java.util.zip.*;

public class VectorsMods{
    static Rand rand = new Rand(83);
    static java.nio.file.Path dir;
    static List<String> happened = new ArrayList<>();
    static List<Runnable> posted = new ArrayList<>();
    static String base;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        game();
    }

    static void save(String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve("mods-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static void game() throws Throwable{
        boolean[] done = {false};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    base = java.nio.file.Files.createTempDirectory("rodustry-mods").toFile().getAbsolutePath();
                    Core.settings.setDataDirectory(new Fi(base));
                    Core.settings.setAutosave(false);
                    Vars.headless = true;
                    Vars.skipModCode = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Core.bundle = I18NBundle.createEmptyBundle();
                    Vars.content.createBaseContent();
                    Vars.content.init();
                    Version.build = 160;
                    Version.revision = 8;
                    Application app = Core.app;
                    Core.app = (Application)Proxy.newProxyInstance(VectorsMods.class.getClassLoader(), new Class<?>[]{Application.class}, (proxy, method, args) -> {
                        if(method.getName().equals("post")){
                            posted.add((Runnable)args[0]);
                            return null;
                        }
                        if(method.getName().equals("exit")){
                            happened.add("exit");
                            return null;
                        }
                        return method.invoke(app, args);
                    });
                    Core.gl = Core.gl20 = VectorsImages.gl();
                    Vars.ui = screens();
                    Log.level = Log.LogLevel.debug;
                    Log.useColors = false;
                    Events.on(AtlasPackEvent.class, e -> happened.add("AtlasPackEvent"));
                    Log.logger = (level, text) -> happened.add(level.name() + ": " + plain(text));
                    Events.on(FileTreeInitEvent.class, e -> happened.add("FileTreeInitEvent"));
                    Events.on(ModContentLoadEvent.class, e -> happened.add("ModContentLoadEvent"));
                    Events.run(Trigger.importMod, () -> happened.add("importMod"));
                    save("colors", colors());
                    save("sprites", allSprites());
                    save("runs", runs());
                    Core.app = app;
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(5);
        if(error[0] != null) throw error[0];
    }

    static class Screens extends UI{
        @Override public void showErrorMessage(String text){ happened.add("showErrorMessage " + text); }
        @Override public void showInfoOnHidden(String info, Runnable listener){
            happened.add("showInfoOnHidden " + info);
            listener.run();
        }
    }

    static Screens screens() throws Exception{
        Field unsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafe.setAccessible(true);
        return (Screens)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(Screens.class);
    }

    static String plain(String text){
        text = text.replace(base + "/", "").split("\n")[0].replaceAll("[0-9]+ms", "?ms");
        int at = text.indexOf("Exception");
        return at == -1 ? text : text.substring(0, at + 9);
    }

    static String quote(String s){
        if(s == null) return "null";
        StringBuilder b = new StringBuilder("\"");
        for(int i = 0; i < s.length(); i++){
            char ch = s.charAt(i);
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static String quoted(Iterable<String> all){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(String s : all) out.add(quote(s));
        return out.toString();
    }

    // Colors --------------------------------------------------------------------------------------------------------

    static String colors() throws Exception{
        Pixmap image = new Pixmap(Vars.content.blocks().size + 3, 1);
        for(int i = 0; i < image.width; i++){
            int color = rand.random(0xffffff) << 8;
            image.setRaw(i, 0, rand.chance(0.15) ? 0 : rand.chance(0.1) ? 255 : color | new int[]{255, 255, 127, 128, 0, 40}[rand.random(5)]);
        }
        Fi file = Vars.dataDirectory.child("block_colors.png");
        file.writeBytes(PixmapIO.writePngBytes(image));
        Files files = Core.files;
        Core.files = (Files)Proxy.newProxyInstance(VectorsMods.class.getClassLoader(), new Class<?>[]{Files.class}, (proxy, method, args) ->
            method.getName().equals("internal") && args[0].equals("sprites/block_colors.png") ? file : method.invoke(files, args));
        Vars.content.loadColors();
        Core.files = files;
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int i = 0; i < image.width; i++){
            mindustry.world.Block b = i < Vars.content.blocks().size ? Vars.content.block(i) : null;
            out.add("[" + (image.getRaw(i, 0) & 0xffffffffL) + (b == null ? ", null, null, null, null, null]" : ", " + quote(b.name) + ", " + (b.mapColor.rgba() & 0xffffffffL) + ", " + b.squareSprite + ", " + b.hasColor + ", "
                + quote(mindustry.world.ColorMapper.get(b.mapColor.rgba()).name) + "]"));
        }
        return out.toString();
    }

    // Sprites -------------------------------------------------------------------------------------------------------

    /** The atlas' own regions, on pages of 128 pixels: name, page, x, y, width, height. */
    static final Object[][] REGIONS = {
        {"white", 0, 0, 0, 3, 3}, {"error", 0, 4, 0, 32, 32}, {"router", 0, 40, 0, 32, 32}, {"block-1", 0, 0, 40, 32, 32}, {"block-2", 0, 40, 40, 64, 64}, {"button", 0, 80, 0, 24, 20},
        {"stone1", 1, 0, 0, 32, 32}, {"edge", 1, 40, 0, 96, 96}, {"whiteui", 2, 0, 0, 3, 3}, {"panel", 2, 10, 10, 30, 30}, {"rubble-1-0", 3, 0, 0, 40, 40}, {"scorch", 3, 50, 0, 64, 64},
    };

    static byte[] png(int width, int height, int seed) throws Exception{
        return PixmapIO.writePngBytes(VectorsImages.image(width, height, seed));
    }

    static void sprite(String path, int width, int height, int seed) throws Exception{
        write(path, png(width, height, seed), null);
    }

    static void spriteFiles(int run) throws Exception{
        String a = "mods/tints/", b = "mods/walls/";
        write(a + "mod.json", "name: tints\nminGameVersion: \"160\"\nversion: \"1\"" + (run == 1 ? "\ntexturescale: 0.5" : "") + (run == 2 ? "\npregenerated: true" : ""));
        write(a + "content/items/tin.json", "hardness: 3\nframes: 3\ntransitionFrames: 2");
        write(a + "content/liquids/goo.json", "color: ff0000");
        write(a + "content/statuses/dizzy.json", "color: 00ff00\nspeedMultiplier: 0.5");
        if(run == 3) return;
        sprite(a + "sprites/tin.png", 32, 32, 1);
        for(int i = 1; i < 4; i++) sprite(a + "sprites/items/tin" + i + ".png", 32, 32, i + 1);
        sprite(a + "sprites/goo.png", 32, 32, 6);
        sprite(a + "sprites/dizzy.png", 24, 24, 7);
        sprite(a + "sprites/ui/status-tints-odd-full.png", 20, 20, 8);
        sprite(a + "sprites/ui/pane.9.png", 14, 12, 9);
        write(a + "sprites/broken.png", "no image");
        sprite(a + "sprites/.png", 4, 4, 10);
        sprite(a + "sprites-override/router.png", 32, 32, 11);
        sprite(a + "sprites-override/blocks/environment/stone1.png", 32, 32, 12);
        sprite(a + "sprites-override/ui/panel.9.png", 20, 20, 13);
        sprite(a + "sprites-override/rubble/scorch.png", 60, 60, 14);
        sprite(a + "sprites-override/nothing.png", 5, 5, 15);
        write(b + "mod.json", "name: walls\nminGameVersion: \"160\"\nversion: \"1\"\ndependencies: [tints]" + (run == 2 ? "\ntexturescale: 0.25" : ""));
        write(b + "content/blocks/bigwall.json", "type: Wall\nsize: 2\nrequirements: [\"copper/3\"]");
        write(b + "content/blocks/moss.json", "type: Floor\nvariants: 2");
        write(b + "content/blocks/seam.json", "type: OreBlock\nvariants: 2\nitemDrop: copper");
        write(b + "content/units/bug.json", "type: legs\nlegCount: 4\nweapons: [\n{\nname: buggun\nmirror: true\nbullet: {damage: 1}\n}\n]");
        sprite(b + "sprites/blocks/bigwall.png", 64, 64, 20);
        sprite(b + "sprites/blocks/bigwall-team.png", 64, 64, 21);
        for(int i = 1; i < 3; i++) sprite(b + "sprites/blocks/environment/moss" + i + ".png", 32, 32, 21 + i);
        sprite(b + "sprites/blocks/environment/moss-edge.png", 96, 96, 24);
        for(int i = 1; i < 3; i++) sprite(b + "sprites/blocks/environment/seam" + i + ".png", 32, 32, 24 + i);
        sprite(b + "sprites/units/bug.png", 48, 50, 27);
        sprite(b + "sprites/units/bug-cell.png", 48, 50, 28);
        sprite(b + "sprites/units/bug-leg.png", 30, 12, 29);
        sprite(b + "sprites/units/bug-base.png", 20, 20, 30);
        sprite(b + "sprites/units/bug-foot.png", 10, 10, 31);
        sprite(b + "sprites/units/buggun.png", 20, 24, 32);
        sprite(b + "sprites/wide.png", 300, 4, 33);
        sprite(b + "sprites/rubble/dust.png", 30, 30, 34);
    }

    static String icon(arc.graphics.g2d.TextureRegion region){
        return region instanceof arc.graphics.g2d.TextureAtlas.AtlasRegion r ? quote(r.name) : "null";
    }

    static String allSprites() throws Exception{
        // One thread, so that images are read in their order.
        Vars.mainExecutor = Threads.executor("One", 1);
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int run = 0; run < 4; run++) out.add(sprites(run));
        return out.toString();
    }

    static String sprites(int run) throws Exception{
        Vars.dataDirectory.emptyDirectory();
        Vars.modDirectory = new Sorted(new File(base, "mods"));
        Vars.modDirectory.mkdirs();
        Core.settings.clear();
        // unset, it's true
        if(run != 2) Core.settings.put("linear", run == 0);
        Vars.tree = new FileTree();
        Vars.content = new mindustry.core.ContentLoader();
        Vars.content.createBaseContent();
        // It has the last run's variables.
        Vars.logicVars = null;
        // so that the pages are small
        Vars.maxTextureSize = 256;
        written = new StringJoiner(",\n", "[\n", "\n]");
        spriteFiles(run);
        Vars.headless = false;
        arc.graphics.g2d.TextureAtlas atlas = Core.atlas = new arc.graphics.g2d.TextureAtlas();
        Texture[] pages = new Texture[4];
        for(int i = 0; i < 4; i++) pages[i] = new Texture(VectorsImages.image(136, 128, 40 + i));
        for(Object[] r : REGIONS) atlas.addRegion((String)r[0], pages[(int)r[1]], (int)r[2], (int)r[3], (int)r[4], (int)r[5]);
        atlas.find("button").splits = new int[]{3, 4, 5, 6};
        atlas.find("button").pads = new int[]{1, 2, 3, 4};
        atlas.setErrorRegion("error");
        Application app = Core.app;
        Core.app = (Application)Proxy.newProxyInstance(VectorsMods.class.getClassLoader(), new Class<?>[]{Application.class}, (proxy, method, args) -> {
            if(method.getName().equals("post")){
                ((Runnable)args[0]).run();
                return null;
            }
            return method.invoke(app, args);
        });
        mods = new Mods();
        Vars.mods = mods;
        StringJoiner steps = new StringJoiner(",\n", "[\n", "\n]");
        for(String step : new String[]{"load", "loadContent", "init", "loadAsync"}){
            happened.clear();
            String thrown = null;
            try{
                switch(step){
                    case "load" -> mods.load();
                    case "loadContent" -> mods.loadContent();
                    case "init" -> Vars.content.init();
                    case "loadAsync" -> mods.loadAsync();
                }
            }catch(Exception e){
                // In run 1: the scale of a nine-patch is set by its file's name, "pane.9", which no region has.
                thrown = e.toString();
            }
            steps.add("[" + quote(step) + ", " + quoted(happened) + ", " + quote(thrown) + "]");
        }
        List<String> textures = new ArrayList<>();
        for(Texture t : Core.atlas.getTextures()) textures.add(VectorsImages.text(t));
        Collections.sort(textures);
        TreeMap<String, String> regions = new TreeMap<>();
        for(var e : Core.atlas.getRegionMap()){
            var r = e.value;
            regions.put(e.key, "[" + quote(e.key) + ", " + quote(VectorsImages.text(r.texture)) + ", " + r.getX() + ", " + r.getY() + ", " + r.width + ", " + r.height + ", " + Arrays.toString(r.splits) + ", " + Arrays.toString(r.pads) + ", " + r.scale + "]");
        }
        List<String> icons = new ArrayList<>();
        for(Seq<Content> all : Vars.content.getContentMap()) for(Content c : all){
            if(c instanceof UnlockableContent u && c.minfo.mod != null) icons.add("[" + quote(u.name) + ", " + icon(u.fullIcon) + ", " + icon(u.uiIcon) + "]");
        }
        String error = "null";
        try{
            Core.atlas.getPixmap("white");
        }catch(RuntimeException e){
            error = quote(e.toString());
        }
        String result = "{\"linear\": " + (run == 2 ? "null" : run == 0) + ", \"files\": " + written + ",\n\"steps\": " + steps + ",\n\"pages\": " + quoted(textures) + ",\n\"regions\": [" + String.join(",\n", regions.values()) + "],\n\"icons\": " + icons + ",\n\"error\": " + error + "}";
        Core.app = app;
        Vars.headless = true;
        Vars.maxTextureSize = 2048;
        return result;
    }

    // Files ---------------------------------------------------------------------------------------------------------

    /** A file whose folders list what is in them by name, as the port's files do. A disk has an order of its own. */
    static class Sorted extends Fi{
        Sorted(File file){
            super(file);
        }

        @Override
        public Fi child(String name){
            return new Sorted(new File(file, name));
        }

        @Override
        public Fi[] list(){
            Fi[] all = super.list();
            Arrays.sort(all, Comparator.comparing(Fi::name));
            return all;
        }
    }

    static String pick(String... all){
        return all[rand.random(all.length - 1)];
    }

    static final String[] NAMES = {"alpha", "Beta Mod", "[red]Gamma[]", "delta", "Eps", "zeta", "ui-lib", "patch-editor", "\u00c4ther \u041c\u041e\u0414"};
    static final String[] INTERNAL = {"alpha", "alpha", "beta-mod", "gamma", "delta", "eps", "zeta", "ui-lib", "missing"};

    static String some(int most){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        int count = rand.chance(0.35) ? 0 : rand.random(1, most);
        for(int i = 0; i < count; i++) out.add(pick(INTERNAL));
        return out.toString();
    }

    static String meta(String name){
        if(rand.chance(0.03)) return "{name: [";
        if(rand.chance(0.03)) return "author: nobody";
        StringBuilder b = new StringBuilder("name: \"" + name + "\"\n");
        if(rand.chance(0.8)) b.append("version: \"").append(pick("1.0", "2.1.0", "1.10.1", "[green]3[]", "1.0\\nand a story")).append("\"\n");
        if(rand.chance(0.85)) b.append("minGameVersion: \"").append(pick("136", "140.1", "146", "154", "159.3", "160.8", "160.9", "7", "200", "", "v8")).append("\"\n");
        if(rand.chance(0.3)) b.append("displayName: \"").append(pick("[accent]Shown", "Shown Name")).append("\"\n");
        if(rand.chance(0.3)) b.append("author: \"[blue]Some[]one\"\n");
        if(rand.chance(0.5)) b.append("description: \"").append(pick("Short [red]one[].", "A description that is much longer than the forty characters it may have.", "exactly forty characters, I do count, ok")).append("\"\n");
        if(rand.chance(0.3)) b.append("subtitle: \"").append(pick("Sub[red]title\\nin two", "A subtitle that is also longer than forty characters are")).append("\"\n");
        if(rand.chance(0.2)) b.append("repo: \"some/repo\"\n");
        if(rand.chance(0.1)) b.append("main: \"some.Main\"\n");
        if(rand.chance(0.1)) b.append("java: true\n");
        if(rand.chance(0.1)) b.append("hidden: true\n");
        if(rand.chance(0.1)) b.append("legacyCompatible: true\n");
        if(rand.chance(0.1)) b.append("texturescale: 0.1\n");
        if(rand.chance(0.1)) b.append("pregenerated: true\n");
        if(rand.chance(0.1)) b.append("somethingElse: 5\n");
        if(rand.chance(0.65)) b.append("dependencies: ").append(some(3)).append("\n");
        if(rand.chance(0.4)) b.append("softDependencies: ").append(some(2)).append("\n");
        if(rand.chance(0.3)) b.append("contentOrder: [").append(pick("zinc", "tin, zinc", "goo, nothing, tin")).append("]\n");
        return b.toString();
    }

    /** What is in a mod, by path. */
    static Map<String, String> mod(String name){
        Map<String, String> out = new LinkedHashMap<>();
        String inside = Strings.stripColors(name).toLowerCase(Locale.ROOT).replace(" ", "-");
        String metaFile = pick("mod.json", "mod.hjson", "plugin.json", "plugin.hjson");
        if(!rand.chance(0.04)) out.put(metaFile, meta(name));
        if(rand.chance(0.06)) out.put("mod.json", meta(pick(NAMES)));
        String[] items = {"hardness: 2", "hardness: 3\ncost: 1.5", "{hardness: [", "nothingSuch: 3", "type: Nope", "color: ff00ff\ndescription: \"Hello\""};
        for(String path : new String[]{"items/tin.json", "items/zinc.hjson", "item/lead.json", "items/deep/er.json", "liquids/goo.json", "status/dizzy.json", "statuses/dazed.hjson", "items/notes.txt"}){
            if(rand.chance(0.3)) out.put("content/" + path, pick(items));
        }
        if(rand.chance(0.4)) out.put("patches/" + pick("a.json", "b.hjson"), "item." + inside + "-tin.hardness: " + rand.random(5, 9));
        if(rand.chance(0.2)) out.put("patches/c.json", pick("item." + inside + "-tin: {hardness: [", "item.none.hardness: 3", "item." + inside + "-zinc.cost: 4"));
        if(rand.chance(0.4)) out.put("bundles/bundle.properties", "from = " + inside + "\n" + inside + ".text = Hello\n");
        if(rand.chance(0.3)) out.put("bundles/bundle_fr.properties", "from = " + inside + "\nin.french = oui");
        if(rand.chance(0.1)) out.put("bundles/bundle_de.properties", "from = de");
        if(rand.chance(0.1)) out.put("bundles/other.properties", "from = other");
        if(rand.chance(0.3)) out.put("sounds/" + pick("beep.ogg", "boop.mp3"), "sound");
        if(rand.chance(0.3)) out.put("schematics/" + pick("one.msch", "sub/two.msch"), "schematic");
        if(rand.chance(0.2)) out.put("sprites/thing.png", "sprite");
        if(rand.chance(0.2)) out.put(pick("icon.png", "preview.png"), "ICON");
        if(rand.chance(0.2)) out.put("README.md", "text");
        return out;
    }

    static byte[] icon(Map<String, String> files) throws Exception{
        return arc.graphics.PixmapIO.writePngBytes(VectorsImages.image(3 + files.size(), 5, files.size()));
    }

    static byte[] zip(Map<String, String> files, String folder) throws Exception{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        try(ZipOutputStream out = new ZipOutputStream(bytes)){
            out.setLevel(Deflater.NO_COMPRESSION);
            java.time.LocalDateTime time = java.time.LocalDateTime.of(2000, 1, 1, 0, 0);
            if(!folder.isEmpty() && rand.chance(0.5)){
                ZipEntry entry = new ZipEntry(folder);
                entry.setTimeLocal(time);
                out.putNextEntry(entry);
                out.closeEntry();
            }
            for(var one : files.entrySet()){
                ZipEntry entry = new ZipEntry(folder + one.getKey());
                entry.setTimeLocal(time);
                out.putNextEntry(entry);
                out.write(one.getValue().equals("ICON") ? icon(files) : one.getValue().getBytes(StandardCharsets.UTF_8));
                out.closeEntry();
            }
        }
        return bytes.toByteArray();
    }

    static StringJoiner written;

    static void write(String path, byte[] bytes, String text){
        Vars.dataDirectory.child(path).writeBytes(bytes);
        written.add("[" + quote(path) + ", " + (text != null ? quote(text) + ", null" : "null, " + quote(Base64.getEncoder().encodeToString(bytes))) + "]");
    }

    static void write(String path, String text){
        write(path, text.getBytes(StandardCharsets.UTF_8), text);
    }

    static void modFile(String at, String name, boolean zipped) throws Exception{
        Map<String, String> files = mod(name);
        if(zipped){
            write(at, rand.chance(0.04) ? "no zip".getBytes(StandardCharsets.UTF_8) : zip(files, rand.chance(0.4) ? "Repo-master/" : ""), null);
        }else{
            if(rand.chance(0.3)) at += "/inner";
            for(var one : files.entrySet()){
                if(one.getValue().equals("ICON")) write(at + "/" + one.getKey(), icon(files), null);
                else write(at + "/" + one.getKey(), one.getValue());
            }
        }
    }

    // Runs ----------------------------------------------------------------------------------------------------------

    static Mods mods;

    @SuppressWarnings("unchecked")
    static <T> T field(Object of, Class<?> type, String name) throws Exception{
        Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        return (T)field.get(of);
    }

    static String names(Seq<LoadedMod> all){
        return all.map(m -> m == null ? "null" : m.name).toString();
    }

    static List<String> sorted(Iterable<String> all){
        List<String> out = new ArrayList<>();
        for(String s : all) out.add(s);
        Collections.sort(out);
        return out;
    }

    /** The mods, the settings about them, the files and texts they add, and the content that is theirs. */
    static List<String> state() throws Exception{
        List<String> out = new ArrayList<>();
        for(LoadedMod m : mods.list()){
            out.add(String.join(" | ", m.toString().replace(base + "/", ""), m.state.name(), names(m.dependencies), names(m.softDependencies), m.missingDependencies.toString(), m.missingSoftDependencies.toString(),
                "java " + m.isJava() + " enabled " + m.enabled() + " " + m.shouldBeEnabled() + " failed " + m.failed() + " unmet " + m.hasUnmetDependencies() + " errors " + m.hasContentErrors() + " supported " + m.isSupported()
                + " blacklisted " + m.isBlacklisted() + " outdated " + m.isOutdated() + " major " + m.getMinMajor(),
                m.getRepo() + " " + m.getSteamID() + " " + m.hasSteamID() + " " + m.steamTitle() + " " + m.steamDescription() + " " + m.steamTag(), m.meta.toString(), m.meta.shortDescription(),
                m.meta.internalName + " " + Arrays.toString(m.meta.contentOrder) + " " + m.meta.legacyCompatible, m.iconTexture == null ? "" : m.iconTexture.width + "x" + m.iconTexture.height));
        }
        out.add("ordered " + names(mods.orderedMods()) + " " + mods.getModStrings() + " reload " + mods.requiresReload() + " errors " + mods.hasContentErrors() + " skip " + mods.skipModLoading());
        List<String> settings = new ArrayList<>();
        for(String key : Core.settings.keys()) settings.add(key + "=" + Core.settings.get(key, null));
        out.add("settings " + sorted(settings));
        ObjectMap<String, Fi> files = field(Vars.tree, FileTree.class, "files");
        List<String> tree = new ArrayList<>();
        for(var e : files) tree.add(e.key + "=" + e.value.path().replace(base + "/", ""));
        out.add("files " + sorted(tree));
        for(I18NBundle b = Core.bundle; b != null; b = b.getParent()){
            List<String> texts = new ArrayList<>();
            for(var e : b.getProperties()) texts.add(e.key + "=" + e.value);
            out.add("texts " + b.getLocale() + " " + sorted(texts));
        }
        for(ContentType type : ContentType.all){
            for(Content c : Vars.content.getBy(type)){
                out.add("content " + type + " " + (c instanceof MappableContent m ? m.name : "") + " " + c.id + " " + (c.minfo.mod == null ? null : c.minfo.mod.name) + " " + (c.minfo.sourceFile == null ? null : c.minfo.sourceFile.path().replace(base + "/", ""))
                    + " " + c.hasErrored() + (c instanceof mindustry.type.Item i ? " " + i.hardness + " " + i.cost : ""));
            }
        }
        return out;
    }

    static List<String> before;

    /** The state, with null for each line that is as it was in the same place. */
    static String changed() throws Exception{
        List<String> now = state();
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < now.size(); i++) out.add(i < before.size() && before.get(i).equals(now.get(i)) ? "null" : quote(now.get(i)));
        before = now;
        return out.toString();
    }

    static String runs() throws Exception{
        StringJoiner runs = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int run = 0; run < 48; run++) runs.add(run(run));
        return runs.toString();
    }

    static String run(int run) throws Exception{
        Vars.dataDirectory.emptyDirectory();
        Vars.modDirectory = new Sorted(new File(base, "mods"));
        Vars.modDirectory.mkdirs();
        Core.settings.clear();
        Vars.headless = run % 2 == 0;
        Vars.failedToLaunch = rand.chance(0.15);
        Vars.tree = new FileTree();
        Vars.content = new mindustry.core.ContentLoader();
        posted.clear();
        written = new StringJoiner(",\n", "[\n", "\n]");
        write("texts/bundle.properties", "from = game\nmine = yes");
        write("texts/bundle_fr.properties", "from = jeu");
        Core.bundle = I18NBundle.createBundle(Vars.dataDirectory.child("texts/bundle"), rand.chance(0.5) ? Locale.FRENCH : Locale.ROOT);

        int count = rand.random(1, 9);
        for(int i = 0; i < count; i++){
            boolean zipped = rand.chance(0.5);
            modFile("mods/" + (char)('a' + rand.random(25)) + i + (zipped ? pick(".zip", ".zip", ".jar", ".rar") : ""), pick(NAMES), zipped);
        }
        for(int i = 0; i < 4; i++) modFile("imports/some file" + i + ".zip", pick(NAMES), true);
        // not mods
        if(rand.chance(0.3)) write("mods/notes.txt", "text");
        if(rand.chance(0.3)) write("mods/some/config.json", "{}");
        StringJoiner settings = new StringJoiner(", ", "[", "]");
        for(String name : new String[]{"mod-alpha-enabled", "mod-beta-mod-enabled", "mod-gamma-enabled", "mod-eps-enabled", "mod-delta-enabled", "modcrashdisable", "mod-zeta-failed"}){
            if(rand.chance(0.15)){
                boolean value = rand.chance(0.2);
                Core.settings.put(name, value);
                settings.add("[" + quote(name) + ", " + value + "]");
            }
        }
        String files = written.toString();

        mods = new Mods();
        Vars.mods = mods;
        before = new ArrayList<>();
        StringJoiner steps = new StringJoiner(",\n", "[\n", "\n]");
        for(int step = 0; step < 16; step++){
            String name = step == 0 ? "load" : step == 1 ? "loadSync" : step == 2 ? "loadContent" : step == 3 ? "loadModPatches"
                : pick("enable", "enable", "enable", "import", "import", "remove", "incompatible", "listFiles", "post", "reload", "repo", "publish", "get", "load");
            if(name.equals("load") && step > 0 && !rand.chance(0.3)) name = "enable";
            String args = "null", result = "null";
            happened.clear();
            LoadedMod some = mods.list().isEmpty() ? null : mods.list().get(rand.random(mods.list().size - 1));
            if(some == null && (name.equals("enable") || name.equals("remove") || name.equals("repo") || name.equals("publish"))) name = "post";
            try{
                switch(name){
                    case "load" -> mods.load();
                    case "loadSync" -> mods.loadSync();
                    case "loadContent" -> Vars.content.createModContent();
                    case "loadModPatches" -> mods.loadModPatches();
                    case "enable" -> {
                        boolean on = rand.chance(0.5);
                        args = "[" + quote(some.name) + ", " + on + "]";
                        mods.setEnabled(some, on);
                    }
                    case "import" -> {
                        String file = "imports/some file" + rand.random(3) + ".zip";
                        boolean force = rand.chance(0.7);
                        args = "[" + quote(file) + ", " + force + "]";
                        result = quote(mods.importMod(new Sorted(new File(base, file)), force).name);
                    }
                    case "remove" -> {
                        args = quote(some.name);
                        mods.removeMod(some);
                    }
                    case "incompatible" -> {
                        Seq<String> theirs = Seq.with(pick("alpha:1.0", "other:2"), "third:1");
                        for(String s : mods.getModStrings()) if(rand.chance(0.6)) theirs.add(s);
                        args = quoted(theirs);
                        Seq<String> missing = mods.getIncompatibility(theirs);
                        result = quote(missing + " " + theirs);
                    }
                    case "listFiles" -> {
                        String folder = pick("content", "sounds", "schematics", "bundles");
                        args = quote(folder);
                        List<String> found = new ArrayList<>();
                        mods.listFiles(folder, (mod, file) -> found.add(mod.name + " " + file.path().replace(base + "/", "")));
                        result = quoted(found);
                    }
                    case "post" -> {
                        List<Runnable> all = new ArrayList<>(posted);
                        posted.clear();
                        for(Runnable r : all) r.run();
                    }
                    case "reload" -> {
                        // Mods whose dependencies are missing get a dialog (mods-dialogs.json).
                        Seq<LoadedMod> imports = field(mods, Mods.class, "newImports");
                        if(imports.contains(m -> m.meta.softDependencies.any() || m.meta.dependencies.contains(d -> mods.locateMod(d) == null))) name = "post2";
                        else mods.reload();
                    }
                    case "repo" -> {
                        args = quote(some.name);
                        some.setRepo("their/" + some.name);
                        some.addSteamID("77");
                        if(some.name.length() > 4) some.removeSteamID();
                    }
                    case "publish" -> {
                        args = quote(some.name);
                        result = quote(some.prePublish() + " " + some.extraTags().size + " " + some.createSteamFolder("1").equals(some.file) + " " + some.createSteamPreview("1").name());
                    }
                    case "get" -> {
                        String wanted = pick(INTERNAL);
                        args = quote(wanted);
                        result = quote((mods.getMod(wanted) != null) + " " + (mods.locateMod(wanted) != null) + " " + (mods.getMods() == mods.list()));
                    }
                }
            }catch(Exception e){
                String message = e.toString().replace(base + "/", "");
                int at = message.indexOf("Exception");
                result = quote("!" + (e instanceof IOException && message.contains("ModLoadException") ? message : message.substring(0, at == -1 ? message.length() : at + 9)));
            }
            steps.add("[" + quote(name) + ", " + args + ", " + quoted(happened) + ", " + result + ", " + changed() + "]");
        }
        return "{\"client\": " + !Vars.headless + ", \"failed\": " + Vars.failedToLaunch + ", \"french\": " + !Core.bundle.getLocale().toString().isEmpty() + ", \"settings\": " + settings + ", \"files\": " + files + ",\n\"steps\": " + steps + "}";
    }
}
