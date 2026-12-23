// Rodustry: original file (GPL-3.0). Runs inside upstream's tests module (tools/upstream-test.sh), never in the port.
//
// Writes what upstream's own classes do with a data pack's images, for tests/core/mod/DataImagePacker.spec.luau.
//
// images-packer.json: random runs on a DataImagePacker, with an atlas whose one page is a real image. [run, ...], a run is
//   {"size": Vars.maxTextureSize, "linear": , "mobile": , "steps": [[operation, its arguments, what was logged or fired,
//   the atlas then], ...]}. An image to pack is [path, width, height, seed, what its file is]. The atlas is
//   [[[a texture's text, ...], [[name, texture, x, y, width, height, offsetX, offsetY, originalWidth, originalHeight,
//   splits], ...], [name of a drawable, ...]], each sorted. A texture's text is its size, filter and the CRC-32 of the
//   pixels that OpenGL was given.
//
// images-content.json: a DataManager that makes the sprites of new content. [[step, what was logged, its images as [path,
//   width, height, CRC-32], each new content's [name, its two icons], each asset's warnings], ...].
//
// images-values.json: what ContentParser reads a client's sprites, sounds, music and schematics by name as. [[class, text,
//   whether files may be loaded, the value as text, what was logged, how many assets then wait to be loaded], ...].
//
// Of a line logged with an exception, only what comes before the exception's message is written.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.ctype.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.mod.*;
import mindustry.mod.data.*;
import mindustry.type.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.*;
import java.nio.charset.*;
import java.nio.file.Paths;
import java.util.*;
import java.util.concurrent.*;

public class VectorsImages{
    static Rand rand = new Rand(41);
    static java.nio.file.Path dir;
    static List<String> happened = new ArrayList<>();
    static List<Runnable> posted = new ArrayList<>();

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        game();
    }

    static void save(String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve("images-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static void game() throws Throwable{
        boolean[] done = {false};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-images").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new mindustry.core.FileTree();
                    Vars.init();
                    Vars.world = new mindustry.core.World();
                    Core.bundle = I18NBundle.createEmptyBundle();
                    Vars.content.createBaseContent();
                    Vars.content.init();
                    // One thread, so that images are packed in their order.
                    Vars.mainExecutor = Threads.executor("One", 1);
                    Application app = Core.app;
                    Core.app = (Application)Proxy.newProxyInstance(VectorsImages.class.getClassLoader(), new Class<?>[]{Application.class}, (proxy, method, args) -> {
                        if(method.getName().equals("post")){
                            posted.add((Runnable)args[0]);
                            return null;
                        }
                        return method.invoke(app, args);
                    });
                    Core.gl = Core.gl20 = gl();
                    Log.level = Log.LogLevel.debug;
                    Log.useColors = false;
                    Log.logger = (level, text) -> happened.add(level.name() + ": " + plain(text));
                    Events.on(TextureStreamEvent.class, e -> happened.add("streamed " + e.name));
                    save("packer", packer());
                    save("content", content());
                    save("values", values());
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

    static String plain(String text){
        text = text.split("\n")[0].replaceAll("Time to pack: .*ms", "Time to pack: ?ms");
        int at = text.indexOf("Exception");
        return at == -1 ? text : text.substring(0, at + 9);
    }

    // What OpenGL has ---------------------------------------------------------------------------------------------------

    static int lastHandle, bound;
    static HashMap<Integer, Pixmap> held = new HashMap<>();

    static GL20 gl(){
        return (GL20)Proxy.newProxyInstance(VectorsImages.class.getClassLoader(), new Class<?>[]{GL20.class}, (proxy, method, a) -> {
            switch(method.getName()){
                case "glGenTexture" -> { return ++lastHandle; }
                case "glBindTexture" -> bound = (int)a[1];
                case "glTexImage2D" -> {
                    Pixmap image = new Pixmap((int)a[3], (int)a[4]);
                    copy(image, 0, 0, image.width, image.height, (ByteBuffer)a[8]);
                    held.put(bound, image);
                }
                case "glTexSubImage2D" -> copy(held.get(bound), (int)a[2], (int)a[3], (int)a[4], (int)a[5], (ByteBuffer)a[8]);
            }
            Class<?> type = method.getReturnType();
            return type == int.class ? (Object)0 : type == boolean.class ? (Object)false : type == float.class ? (Object)0f : null;
        });
    }

    static void copy(Pixmap to, int left, int top, int width, int height, ByteBuffer from){
        if(from == null || to == null) return;
        for(int y = 0; y < height; y++){
            for(int x = 0; x < width * 4; x++) to.pixels.put(((top + y) * to.width + left) * 4 + x, from.get(y * width * 4 + x));
        }
    }

    // Images --------------------------------------------------------------------------------------------------------

    /** VectorsView's image of kind 1: blocks of 3 pixels, clear or opaque, of noise from a seed. */
    static Pixmap image(int width, int height, int seed){
        Pixmap out = new Pixmap(width, height);
        long s = seed + 1;
        for(int y = 0; y < height; y++){
            for(int x = 0; x < width; x++){
                s = s * 16807L % 2147483647L;
                int high = (int)(s % 65536);
                s = s * 16807L % 2147483647L;
                int low = (int)(s % 65536);
                out.setRaw(x, y, (x / 3 * 5 + y / 3 * 3 + seed) % 4 < 2 ? 0 : ((high << 16 | low) & 0xffffff00) | 0xff);
            }
        }
        return out;
    }

    static String crc(Pixmap pixmap){
        byte[] bytes = new byte[pixmap.width * pixmap.height * 4];
        for(int i = 0; i < bytes.length; i++) bytes[i] = pixmap.pixels.get(i);
        java.util.zip.CRC32 crc = new java.util.zip.CRC32();
        crc.update(bytes);
        return Long.toString(crc.getValue());
    }

    /** What an image's file is: a PNG, one cut short, one that says it has no width, or no PNG. */
    static byte[] file(int width, int height, int seed, String kind) throws Exception{
        byte[] png = PixmapIO.writePngBytes(image(width, height, seed));
        return switch(kind){
            case "short" -> Arrays.copyOf(png, 30);
            case "tiny" -> Arrays.copyOf(png, 11);
            case "flat" -> {
                for(int i = 16; i < 20; i++) png[i] = 0;
                yield png;
            }
            case "text" -> "not an image, but a text".getBytes(StandardCharsets.UTF_8);
            default -> png;
        };
    }

    static ImageAsset asset(String path, int width, int height, int seed, String kind) throws Exception{
        ImageAsset asset = new ImageAsset();
        asset.setPath(path);
        if(kind.equals("missing")) asset.setHash(new byte[32]);
        else asset.updateData(file(width, height, seed, kind));
        return asset;
    }

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"") + "\"";
    }

    static String quoted(Iterable<String> all){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(String s : all) out.add(quote(s));
        return out.toString();
    }

    static String text(Texture texture){
        if(texture instanceof Tex) return texture.toString();
        if(texture.isDisposed()) return "disposed";
        Pixmap image = held.get(texture.getTextureObjectHandle());
        return texture.width + "x" + texture.height + " " + texture.getMinFilter() + " " + crc(image);
    }

    static String regions(boolean all){
        TreeMap<String, String> regions = new TreeMap<>();
        for(var e : Core.atlas.getRegionMap()){
            TextureAtlas.AtlasRegion r = e.value;
            if(!all && !e.key.startsWith("dp-")) continue;
            regions.put(e.key, "[" + quote(e.key) + ", " + quote(text(r.texture)) + ", " + r.getX() + ", " + r.getY() + ", " + r.width + ", " + r.height + ", " + r.offsetX + ", " + r.offsetY
                + ", " + r.originalWidth + ", " + r.originalHeight + ", " + (r.splits == null ? "null" : Arrays.toString(r.splits)) + "]");
        }
        return "[" + String.join(", ", regions.values()) + "]";
    }

    static String atlas(){
        List<String> textures = new ArrayList<>(), drawables = new ArrayList<>();
        for(Texture t : Core.atlas.getTextures()) textures.add(text(t));
        for(String name : Core.atlas.getDrawables().keys()) drawables.add(name);
        Collections.sort(textures);
        Collections.sort(drawables);
        return "[" + quoted(textures) + ", " + regions(true) + ", " + quoted(drawables) + "]";
    }

    static String packer() throws Exception{
        StringJoiner runs = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int run = 0; run < 12; run++){
            Core.atlas = new TextureAtlas();
            Texture page = new Texture(image(200, 160, run));
            Core.atlas.addRegion("error", page, 0, 0, 8, 8);
            Core.atlas.setErrorRegion("error");
            Core.atlas.addRegion("data-patch-reserved-env", page, 40, 30, 90 + run * 5, 100);
            Vars.maxTextureSize = run % 4 == 3 ? 128 : 2048;
            Vars.mobile = run % 2 == 1;
            boolean linear = run % 3 != 0;
            Core.settings.put("linear", linear);
            DataImagePacker packer = new DataImagePacker();
            Field field = DataImagePacker.class.getDeclaredField("textureExecutor");
            field.setAccessible(true);
            ExecutorService executor = (ExecutorService)field.get(packer);
            StringJoiner steps = new StringJoiner(",\n", "[\n", "\n]");
            for(int step = 0; step < 24; step++){
                String name = new String[]{"pack", "pack", "unload", "add", "add", "add", "remove", "post", "post", "drawable"}[rand.random(9)];
                String args = "null";
                happened.clear();
                switch(name){
                    case "pack" -> {
                        Seq<ImageAsset> images = new Seq<>();
                        StringJoiner list = new StringJoiner(", ", "[", "]");
                        // Now and then more of an environment than its page holds.
                        boolean crowded = rand.chance(0.25);
                        int count = crowded ? 14 : rand.chance(0.1) ? 0 : rand.random(1, 14);
                        for(int i = 0; i < count; i++){
                            String path = new String[]{"", "", "units/", "blocks/environment/", "generated/item_x/", "generated/item_x/"}[crowded ? 3 : rand.random(5)]
                                + (rand.chance(0.1) ? "y-dp-" : "") + "i" + rand.random(15) + (rand.chance(crowded ? 0.3 : 0.08) ? ".9" : "") + ".png";
                            String kind = rand.chance(0.8) ? "png" : new String[]{"short", "tiny", "flat", "text", "missing"}[rand.random(4)];
                            int big = rand.chance(0.05) ? 140 : 44, w = rand.random(1, big), h = rand.random(1, big), seed = rand.random(999);
                            images.add(asset(path, w, h, seed, kind));
                            list.add("[" + quote(path) + ", " + w + ", " + h + ", " + seed + ", " + quote(kind) + "]");
                        }
                        args = list.toString();
                        packer.pack(images);
                    }
                    case "unload" -> packer.unload();
                    case "add" -> {
                        String image = "s" + rand.random(3), kind = rand.chance(0.85) ? "png" : "text";
                        int w = rand.chance(0.2) ? rand.random(2000, 2001) : rand.random(1, 30), h = w < 2000 && rand.chance(0.2) ? rand.random(2000, 2001) : rand.random(1, 30), seed = rand.random(999);
                        args = "[" + quote(image) + ", " + w + ", " + h + ", " + seed + ", " + quote(kind) + "]";
                        packer.addTexture(image, file(w, h, seed, kind));
                    }
                    case "remove" -> {
                        String image = "s" + rand.random(3);
                        args = quote(image);
                        packer.removeTextureQueued(image);
                    }
                    case "post" -> {
                        List<Runnable> all = new ArrayList<>(posted);
                        posted.clear();
                        for(Runnable r : all) r.run();
                    }
                    case "drawable" -> {
                        String region = rand.random(1) == 0 ? "net-s" + rand.random(3) : "dp-i" + rand.random(15);
                        args = quote(region);
                        Core.atlas.drawable(region);
                    }
                }
                // what it left to its thread
                executor.submit(() -> {}).get();
                steps.add("[" + quote(name) + ", " + args + ", " + quoted(happened) + ", " + atlas() + "]");
            }
            posted.clear();
            runs.add("{\"size\": " + Vars.maxTextureSize + ", \"linear\": " + linear + ", \"mobile\": " + Vars.mobile + ", \"steps\": " + steps + "}");
        }
        Vars.maxTextureSize = 2048;
        Vars.mobile = false;
        Core.settings.put("linear", true);
        return runs.toString();
    }

    // Content -------------------------------------------------------------------------------------------------------

    /** The game's sprites, without images. */
    static final class Tex extends Texture{
        final String name;

        Tex(String name, int width, int height){
            this.name = name;
            this.width = width;
            this.height = height;
        }

        @Override
        public boolean isDisposed(){
            return false;
        }

        @Override
        public String toString(){
            return name;
        }
    }

    static void sprites(){
        java.io.File folder = new java.io.File("").getAbsoluteFile();
        while(!new java.io.File(folder, "data/upstream/sprites.json").exists()) folder = folder.getParentFile();
        Core.atlas = new TextureAtlas();
        for(JsonValue s : new JsonReader().parse(new Fi(new java.io.File(folder, "data/upstream/sprites.json")))){
            JsonValue crop = s.size > 4 ? s.get(4) : null;
            int width = s.getInt(2), height = s.getInt(3);
            Core.atlas.addRegion(s.getString(0), new Tex(s.getString(0), width, height), crop == null ? 0 : crop.getInt(0), crop == null ? 0 : crop.getInt(1), crop == null ? width : crop.getInt(2), crop == null ? height : crop.getInt(3));
        }
        Core.atlas.setErrorRegion("error");
    }

    static ContentAsset made(String path, ContentType type, String data){
        return new ContentAsset(path, type, data);
    }

    static Seq<DataAsset> pack(boolean later){
        Seq<DataAsset> all = Seq.with(
            made("tin.json", ContentType.item, "hardness: " + (later ? 4 : 3) + "\nframes: 3\ntransitionFrames: 2"),
            made("plain.json", ContentType.item, "hardness: 1"),
            made("goo.json", ContentType.liquid, "color: ff0000"),
            made("dizzy.json", ContentType.status, "color: 00ff00\nspeedMultiplier: 0.5"),
            made("bigwall.json", ContentType.block, "type: Wall\nsize: 2\nrequirements: {copper: 3}"),
            made("gun.json", ContentType.block, "type: ItemTurret\nsize: 2\nhealth: 100\nammo: {copper: {type: BasicBulletType, damage: 9}}"),
            made("moss.json", ContentType.block, "type: Floor\nvariants: 2"),
            made("seam.json", ContentType.block, "type: OreBlock\nvariants: 2\nitemDrop: copper"),
            made("wide.json", ContentType.item, "frames: 1\ntransitionFrames: 1"),
            made("snap.json", ContentType.item, "frames: 1\ntransitionFrames: 1"),
            made("bad.json", ContentType.item, "{hardness: [}"),
            made("bug.json", ContentType.unit, "type: legs\nlegCount: 4\nweapons: [\n{\nname: dp-buggun\nmirror: true\nbullet: {damage: 1}\n}\n]"),
            made("ship.json", ContentType.unit, "type: flying\nweapons: [\n{\nname: dp-shipgun\ntop: false\nmirror: false\nbullet: {damage: 1}\n}\n]")
        );
        if(later) all.remove(1);
        return all;
    }

    static String[][] sprites = {
        {"tin.png", "32", "32"}, {"tin1.png", "32", "32"}, {"tin2.png", "32", "32"}, {"tin3.png", "32", "32"}, {"goo.png", "32", "32"}, {"dizzy.png", "24", "24"},
        {"blocks/bigwall.png", "64", "64"}, {"blocks/bigwall-team.png", "64", "64"}, {"blocks/gun.png", "64", "64"}, {"blocks/block-2.png", "64", "64"}, {"blocks/environment/moss1.png", "32", "32"},
        {"blocks/environment/moss2.png", "32", "32"}, {"blocks/environment/moss-edge.png", "96", "96"}, {"blocks/environment/seam1.png", "32", "32"}, {"blocks/environment/seam2.png", "32", "32"},
        {"wide1.png", "2001", "3"}, {"snap1.png", "4", "4"}, {"snap.png", "8", "8"}, {"units/bug.png", "48", "50"}, {"units/bug-cell.png", "48", "50"}, {"units/bug-leg.png", "30", "12"}, {"units/bug-base.png", "20", "20"},
        {"units/bug-foot.png", "10", "10"}, {"units/buggun.png", "20", "24"}, {"units/ship.png", "40", "40"}, {"units/shipgun.png", "16", "20"}, {"units/ship-cell.png", "40", "40"},
        {"broken.png", "4", "4"},
    };

    static Seq<DataAsset> drawn() throws Exception{
        Seq<DataAsset> out = new Seq<>();
        for(int i = 0; i < sprites.length; i++) out.add(asset(sprites[i][0], Integer.parseInt(sprites[i][1]), Integer.parseInt(sprites[i][2]), i * 7, (sprites[i][0].equals("broken.png") || sprites[i][0].equals("snap1.png")) ? "text" : "png"));
        return out;
    }

    static void contentStep(StringJoiner out, String name, DataManager data){
        StringJoiner images = new StringJoiner(", ", "[", "]"), made = new StringJoiner(", ", "[", "]"), warnings = new StringJoiner(", ", "[", "]");
        for(ImageAsset image : data.getImages()){
            String pixels = "\"\"";
            try{
                Pixmap pixmap = new Pixmap(image.getCacheFile());
                pixels = quote(pixmap.width + "x" + pixmap.height + " " + crc(pixmap));
            }catch(Exception ignored){}
            images.add("[" + quote(image.path) + ", " + pixels + "]");
        }
        for(ContentType type : ContentAsset.loadableContent){
            for(Content c : Vars.content.getBy(type)){
                if(!(c instanceof UnlockableContent u) || !u.name.startsWith("dp-")) continue;
                made.add("[" + quote(u.name) + ", " + icon(u.fullIcon) + ", " + icon(u.uiIcon) + ", " + (u instanceof Block b ? Integer.toString(b.mapColor.rgba()) : "null") + "]");
            }
        }
        for(ContentAsset asset : data.getContent()) warnings.add(quoted(asset.warnings.map(w -> plain(w))));
        out.add("[" + quote(name) + ", " + quoted(happened) + ",\n" + images + ",\n" + made + ",\n" + warnings + ",\n" + regions(false) + "]");
        happened.clear();
    }

    static String icon(TextureRegion region){
        return region instanceof TextureAtlas.AtlasRegion a ? quote(a.name) : "null";
    }

    static String content() throws Exception{
        happened.clear();
        sprites();
        Vars.headless = false;
        // so that the pages are small
        Vars.maxTextureSize = 512;
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]\n");
        DataManager data = new DataManager();
        data.load(drawn().addAll(pack(false)));
        contentStep(out, "load", data);
        data.regenerateContentSprites(false);
        contentStep(out, "generate", data);
        data.regenerateContentSprites(false);
        contentStep(out, "generate", data);
        data.regenerateContentSprites(true);
        contentStep(out, "force", data);
        Seq<DataAsset> next = new Seq<>();
        next.addAll(data.getImages()).addAll(pack(true));
        data.load(next);
        contentStep(out, "change", data);
        data.regenerateContentSprites(false);
        contentStep(out, "generate", data);
        data.reloadImages(data.getImages().copy().removeAll(i -> !i.isGenerated()));
        contentStep(out, "generated only", data);
        next = new Seq<>();
        next.addAll(data.getImages());
        data.load(next);
        data.regenerateContentSprites(false);
        contentStep(out, "no content", data);
        data.regenerateContentSprites(true);
        contentStep(out, "force", data);
        data.unload();
        contentStep(out, "unload", data);
        Vars.headless = true;
        // Without the turret: a server has no regions, so its icons throw, where the port's find that they aren't there.
        data.load(drawn().addAll(pack(false).removeAll(a -> a.path.equals("gun.json"))));
        data.regenerateContentSprites(true);
        contentStep(out, "headless", data);
        List<String> files = new ArrayList<>();
        for(Fi file : Vars.dataDirectory.child("assets/sprites/generated").list()) files.add(file.name());
        Collections.sort(files);
        out.add(quoted(files));
        data.unload();
        return out.toString();
    }

    // Values --------------------------------------------------------------------------------------------------------

    static String described(Object value){
        if(value == null) return "null";
        if(value instanceof TextureAtlas.AtlasRegion r) return r.name + " " + r.scale;
        if(value instanceof mindustry.game.Schematic s) return s.name() + " " + s.width + "x" + s.height + " " + s.tiles.size + " " + (s.file == null ? "" : s.file.name());
        if(value == Sounds.none) return "none";
        if(value == Sounds.shoot) return "shoot";
        return value.getClass().getSimpleName();
    }

    static String values() throws Exception{
        Vars.headless = false;
        happened.clear();
        Texture page = new Texture(image(32, 32, 1));
        TextureAtlas.AtlasRegion drawn = new TextureAtlas.AtlasRegion(page, 0, 0, 32, 32);
        drawn.name = "drawn";
        Icon.icons.put("some", new arc.scene.style.TextureRegionDrawable(drawn));
        String text = mindustry.content.Loadouts.basicShard.tiles.size > 0 ? new mindustry.game.Schematics().writeBase64(mindustry.content.Loadouts.basicShard) : "";
        for(String name : new String[]{"schematics/one.msch", "sounds/beep.ogg", "music/tune.mp3"}){
            Fi file = Vars.dataDirectory.child(name);
            if(name.endsWith("msch")) mindustry.game.Schematics.write(new mindustry.game.Schematic(mindustry.content.Loadouts.basicShard.tiles, new StringMap(), 3, 3), file);
            else file.writeString("sound");
            Vars.tree.addFile(name, file);
        }
        Object[][] all = {
            {TextureRegion.class, "icon-some"}, {TextureRegion.class, "icon-other"}, {TextureRegion.class, "router"}, {TextureRegion.class, "nothing"},
            {mindustry.game.Schematic.class, "basicShard"}, {mindustry.game.Schematic.class, text}, {mindustry.game.Schematic.class, "one"}, {mindustry.game.Schematic.class, "two"},
            {arc.audio.Sound.class, "shoot"}, {arc.audio.Sound.class, "beep"}, {arc.audio.Sound.class, "beep"}, {arc.audio.Sound.class, "gone"},
            {arc.audio.Music.class, "tune"}, {arc.audio.Music.class, "gone"},
        };
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]\n");
        for(boolean loads : new boolean[]{true, false}){
            Core.assets = new arc.assets.AssetManager(Vars.tree);
            ContentParser parser = new ContentParser();
            Field field = ContentParser.class.getDeclaredField("allowAssetLoading");
            field.setAccessible(true);
            field.set(parser, loads);
            for(Object[] one : all){
                happened.clear();
                String value;
                try{
                    value = described(parser.getJson().readValue((Class<?>)one[0], new JsonValue((String)one[1])));
                }catch(Exception e){
                    value = e.getClass().getName();
                }
                out.add("[" + quote(((Class<?>)one[0]).getName()) + ", " + quote((String)one[1]) + ", " + loads + ", " + quote(value) + ", " + quoted(happened) + ", " + Core.assets.getQueuedAssets() + "]");
            }
        }
        return out.toString();
    }
}
