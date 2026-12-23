// Rodustry: original file (GPL-3.0).
// What Schematics draws a schematic's preview with, and which previews it keeps, written to
// RODUSTRY_OUT/vectors/liquids-previews.json (tests/core/game/SchematicPreviews.spec.luau). Run it with the classes it uses:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsLiquidsPreviews.java tools/extract/VectorsLiquidsSchematics.java tools/extract/VectorsLiquids.java tools/extract/VectorsView.java
//
// Upstream's Schematics runs on an OpenGL that does nothing but note what a FrameBuffer tells it, as VectorsRenderers' does.
// "schematics" are texts that Schematics.readBase64 reads. A step is [op, arguments, what happened, the previews there are]:
//   ["preview", s]          getPreview, in the middle of something else that is drawn, with a matrix, a color and a
//                           blending of its own, and a router after it
//   ["overwrite", s, by]    a schematic takes another's tiles
//   ["remove", s]
//   ["mobile", whether]     whether it is a phone, which keeps fewer
// What happens is, in order:
//   ["target", "width height"]         what is drawn into from here on, by its size, or "screen"
//   ["clear", abgr]
//   ["proj", x scale, y scale, x, y]   the projection of what is drawn after it, when it isn't the one before
//   ["trans", x scale, y scale, x, y]  the transform, the same way
//   ["dispose"]                        a buffer is gone
//   ["r" ...] and ["q" ...]            VectorsView's sprites and quads. The shadow buffer's texture is named by its size.
// "saved" is what savePreview writes of small ones, on an OpenGL whose pixels are pattern()'s: [s, what happened, what was read, the
// file's name, its length, its CRC-32]. What was read is [the framebuffer's "width height" or "screen", x, y, w, h] each.
// "pictures" is Renderer.takeMapScreenshot() of an empty world: [width, height, what happened, what was read, the file's name without its digits,
// its bytes].
// "screens" is ScreenUtils on such a screen: [the method, its arguments, what was read, what it gave].
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.gl.*;
import arc.math.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.Schematic.*;
import mindustry.gen.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.*;
import java.nio.charset.*;
import java.nio.file.Paths;
import java.util.*;

public class VectorsLiquidsPreviews{
    static final Rand rand = new Rand(VectorsLiquids.seed + 9);
    static final Seq<String> events = new Seq<>();

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        System.load(root("upstream/arc/natives/natives-desktop/libs/libarc" + (System.getProperty("os.arch").equals("aarch64") ? "arm" : "") + "64.so").getPath());
        VectorsView.setup();
        GL20 before = Core.gl, before20 = Core.gl20;
        Graphics graphics = Core.graphics;
        try{
            VectorsView.withContent(() -> {
                VectorsView.sprites();
                Core.batch = new Noted();
                Core.graphics = new MockGraphics();
                gl();
                java.nio.file.Files.write(dir.resolve("liquids-previews.json"), previews().getBytes(StandardCharsets.UTF_8));
            });
        }finally{
            Core.gl = before;
            Core.gl20 = before20;
            Core.graphics = graphics;
        }
    }

    static java.io.File root(String path){
        java.io.File folder = new java.io.File("").getAbsoluteFile();
        while(!new java.io.File(folder, path).exists()) folder = folder.getParentFile();
        return new java.io.File(folder, path);
    }

    static int ids, bound, clearColor;
    static String target = "screen";
    static final Seq<String> reads = new Seq<>();
    static byte[] uploaded;

    /** Byte c of the pixel at (x, y), whatever is drawn there. */
    static byte pattern(int x, int y, int c){
        return (byte)switch(c){
            case 0 -> x * 7 + y * 3;
            case 1 -> y * 11;
            case 2 -> x ^ y;
            default -> 255 - (x & 15);
        };
    }

    static void read(int x, int y, int w, int h, ByteBuffer to){
        reads.add("[\"" + target + "\", " + x + ", " + y + ", " + w + ", " + h + "]");
        int at = to.position();
        for(int j = 0; j < h; j++) for(int i = 0; i < w; i++) for(int c = 0; c < 4; c++) to.put(at++, pattern(x + i, y + j, c));
    }

    static String read(){
        String out = "[" + reads.toString(", ") + "]";
        reads.clear();
        return out;
    }

    static void gl(){
        InvocationHandler driver = (self, method, args) -> {
            String name = method.getName();
            switch(name){
                case "glCheckFramebufferStatus" -> { return GL20.GL_FRAMEBUFFER_COMPLETE; }
                case "glBindFramebuffer" -> bound = (int)args[1];
                // What a FrameBuffer does as it begins, and as it ends, and never else.
                case "glViewport" -> {
                    target = bound == 0 ? "screen" : args[2] + " " + args[3];
                    events.add("[\"target\", \"" + target + "\"]");
                }
                case "glReadPixels" -> read((int)args[0], (int)args[1], (int)args[2], (int)args[3], (ByteBuffer)args[6]);
                case "glTexImage2D" -> {
                    if(args[8] instanceof ByteBuffer from){
                        uploaded = new byte[from.remaining()];
                        from.duplicate().get(uploaded);
                    }
                }
                case "glClearColor" -> clearColor = Float.floatToRawIntBits(new Color((float)args[0], (float)args[1], (float)args[2], (float)args[3]).toFloatBits());
                case "glClear" -> events.add("[\"clear\", " + Integer.toUnsignedString(clearColor) + "]");
                case "glDeleteFramebuffer" -> events.add("[\"dispose\"]");
            }
            Class<?> type = method.getReturnType();
            if(type == int.class) return name.startsWith("glGen") || name.startsWith("glCreate") ? ++ids : 0;
            if(type == boolean.class) return false;
            if(type == String.class) return "";
            return null;
        };
        Core.gl = Core.gl20 = (GL20)Proxy.newProxyInstance(GL20.class.getClassLoader(), new Class<?>[]{GL20.class}, driver);
    }

    /** A batch that notes what it draws, and with which matrices. */
    static final class Noted extends Batch{
        final float[] projection = new float[4], transform = new float[4];

        void matrix(String name, Mat from, float[] noted){
            float[] m = from.val, now = {m[Mat.M00], m[Mat.M11], m[Mat.M02], m[Mat.M12]};
            if(Arrays.equals(now, noted)) return;
            System.arraycopy(now, 0, noted, 0, 4);
            events.add("[\"" + name + "\", " + VectorsView.f(now[0]) + ", " + VectorsView.f(now[1]) + ", " + VectorsView.f(now[2]) + ", " + VectorsView.f(now[3]) + "]");
        }

        void matrices(){
            matrix("proj", projectionMatrix, projection);
            matrix("trans", transformMatrix, transform);
        }

        @Override
        protected void draw(Texture texture, float[] vertices, int offset, int count){
            matrices();
            VectorsView.quads(events, texture, vertices, offset, count, z, blending);
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            matrices();
            TextureRegion own = region;
            if(!(region.texture instanceof VectorsView.Tex)){
                own = new TextureRegion(new VectorsView.Tex(region.texture.width + " " + region.texture.height, region.texture.width, region.texture.height));
                own.set(region.u, region.v, region.u2, region.v2);
            }
            events.add(VectorsView.sprite(own, x, y, originX, originY, width, height, rotation, colorPacked, mixColorPacked, z, blending));
        }

        @Override
        protected void flush(){
        }
    }

    static String happened(){
        String out = "[" + events.toString(", ") + "]";
        events.clear();
        return out;
    }

    static String previews() throws Exception{
        Application app = Core.app;
        Vars.headless = false;
        Seq<Runnable> posted = new Seq<>();
        Core.app = new MockApplication(){
            @Override public void post(Runnable run){
                posted.add(run);
            }
        };
        // With a player, a plan in the world has its team's color.
        Vars.player = Player.create();
        Vars.emptyTile = new Tile(Short.MAX_VALUE - 20, Short.MAX_VALUE - 20);
        Vars.schematicDirectory = new arc.files.Fi(java.nio.file.Files.createTempDirectory("rodustry-previews").toFile());
        Vars.platform = new mindustry.core.Platform(){};
        Vars.mods = (mindustry.mod.Mods)VectorsView.unsafe(NoMods.class);
        Schematics made = Vars.schematics = new Schematics();
        made.load();
        // The shadows' buffer is made as the application comes to it.
        posted.each(Runnable::run);
        for(String name : VectorsLiquidsSchematics.pool) ready(VectorsLiquidsSchematics.block(name));
        ready(Blocks.coreShard);
        ready(Blocks.coreFoundation);
        events.clear();

        List<String> texts = new ArrayList<>(), steps = new ArrayList<>();
        Seq<Schematic> all = new Seq<>();
        for(int n = 0; n < 48; n++){
            String text = made.writeBase64(VectorsLiquidsSchematics.some(n));
            texts.add("\"" + text + "\"");
            all.add(Schematics.readBase64(text));
            all.peek().file = Vars.schematicDirectory.child(n + ".msch");
        }
        // Each has one, then what comes of having many.
        for(int n = 0; n < 48; n++) steps.add(preview(made, all, n));
        for(int n = 0; n < 60; n++){
            int s = rand.random(all.size - 1), by = rand.random(all.size - 1);
            switch(rand.random(5)){
                case 0 -> {
                    made.overwrite(all.get(s), all.get(by));
                    steps.add(VectorsLiquidsSchematics.row("\"overwrite\"", s, by, happened(), kept(made, all)));
                }
                case 1 -> {
                    made.remove(all.get(s));
                    steps.add(VectorsLiquidsSchematics.row("\"remove\"", s, 0, happened(), kept(made, all)));
                }
                case 2 -> {
                    Vars.mobile = rand.chance(0.5);
                    // Long enough ago to look again.
                    VectorsView.set(made, "lastClearTime", 0L);
                    steps.add(VectorsLiquidsSchematics.row("\"mobile\"", Vars.mobile, 0, happened(), kept(made, all)));
                }
                default -> steps.add(preview(made, all, s));
            }
        }
        Vars.mobile = false;
        List<String> saved = new ArrayList<>();
        for(int s = 0; saved.size() < 6; s++){
            // As it was read: the steps have changed the others.
            Schematic schematic = Schematics.readBase64(texts.get(s).substring(1, texts.get(s).length() - 1));
            if(schematic.width > 8 || schematic.height > 8) continue;
            int n = saved.size();
            // One with a preview, and one without.
            if(n % 2 == 0) made.getPreview(schematic);
            events.clear();
            arc.files.Fi file = Vars.schematicDirectory.child("saved.png");
            if(n < 4) made.savePreview(schematic, file);
            else file = schematic.createSteamPreview("" + s);
            saved.add(VectorsLiquidsSchematics.row(s, happened(), read(), "\"" + file.name() + "\"", file.length(), crc(file)));
        }
        List<String> screens = screens(), pictures = new ArrayList<>();
        for(int[] size : new int[][]{{1, 1}, {3, 2}, {2, 5}}) pictures.add(picture(size[0], size[1], posted));
        Vars.headless = true;
        Core.app = app;
        return "{\n\"schematics\": " + VectorsLiquidsSchematics.rows(texts) + ",\n\"steps\": " + VectorsLiquidsSchematics.rows(steps)
            + ",\n\"saved\": " + VectorsLiquidsSchematics.rows(saved) + ",\n\"screens\": " + VectorsLiquidsSchematics.rows(screens) + ",\n\"pictures\": " + VectorsLiquidsSchematics.rows(pictures) + "\n}\n";
    }

    static long crc(arc.files.Fi file){
        java.util.zip.CRC32 crc = new java.util.zip.CRC32();
        crc.update(file.readBytes());
        return crc.getValue();
    }

    static class Blank extends Renderer{
        @Override public void draw(){
            events.add("[\"draw\"]");
        }
    }

    static class Told extends UI{
        @Override public void showInfoFade(String info){
            events.add("[\"told\", \"" + info.replace(Vars.screenshotDirectory.toString(), "").replaceAll("[0-9]+", "") + "\"]");
        }
    }

    /** Renderer.takeMapScreenshot() of a world that size, with nothing in it. */
    static String picture(int width, int height, Seq<Runnable> posted) throws Exception{
        Renderer renderer = (Renderer)VectorsView.unsafe(Blank.class);
        World world = Vars.world;
        UI ui = Vars.ui;
        Camera camera = Core.camera;
        I18NBundle bundle = Core.bundle;
        java.util.concurrent.ExecutorService executor = Vars.mainExecutor;
        Vars.world = new World();
        Vars.world.tiles = new Tiles(width, height);
        Vars.ui = (UI)VectorsView.unsafe(Told.class);
        Core.camera = new Camera();
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.getProperties().put("screenshot", "saved to {0}");
        Vars.screenshotDirectory = new arc.files.Fi(java.nio.file.Files.createTempDirectory("rodustry-pictures").toFile());
        Vars.mainExecutor = new java.util.concurrent.AbstractExecutorService(){
            @Override public void execute(Runnable run){ run.run(); }
            @Override public void shutdown(){}
            @Override public List<Runnable> shutdownNow(){ return new ArrayList<>(); }
            @Override public boolean isShutdown(){ return false; }
            @Override public boolean isTerminated(){ return false; }
            @Override public boolean awaitTermination(long time, java.util.concurrent.TimeUnit unit){ return true; }
        };
        posted.clear();
        events.clear();
        reads.clear();
        renderer.takeMapScreenshot();
        posted.each(Runnable::run);
        posted.clear();
        arc.files.Fi file = Vars.screenshotDirectory.list()[0];
        String out = VectorsLiquidsSchematics.row(width, height, happened(), read(), "\"" + file.name().replaceAll("[0-9]+", "") + "\"", hex(file.readBytes()));
        Vars.world = world;
        Vars.ui = ui;
        Core.camera = camera;
        Core.bundle = bundle;
        Vars.mainExecutor = executor;
        return out;
    }

    static String hex(byte[] bytes){
        return "\"" + HexFormat.of().formatHex(bytes) + "\"";
    }

    static String hex(Pixmap pixmap){
        byte[] bytes = new byte[pixmap.width * pixmap.height * 4];
        pixmap.pixels.duplicate().position(0).get(bytes);
        return "[" + pixmap.width + ", " + pixmap.height + ", " + hex(bytes) + "]";
    }

    static String hex(TextureRegion region){
        return "[" + VectorsView.f(region.u) + ", " + VectorsView.f(region.v) + ", " + VectorsView.f(region.u2) + ", " + VectorsView.f(region.v2) + ", "
            + region.width + ", " + region.height + ", " + region.texture.width + ", " + region.texture.height + ", " + hex(uploaded) + "]";
    }

    static List<String> screens(){
        Graphics before = Core.graphics;
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return 4; }
            @Override public int getHeight(){ return 2; }
            @Override public int getBackBufferWidth(){ return 5; }
            @Override public int getBackBufferHeight(){ return 3; }
        };
        List<String> out = new ArrayList<>();
        arc.files.Fi file = Vars.schematicDirectory.child("screen.png");
        for(boolean flip : new boolean[]{false, true}){
            screen(out, "getFrameBufferPixels", flip, hex(ScreenUtils.getFrameBufferPixels(flip)));
            screen(out, "getFrameBufferPixels", "1, 2, 3, 4, " + flip, hex(ScreenUtils.getFrameBufferPixels(1, 2, 3, 4, flip)));
            screen(out, "getFrameBufferPixmap", "2, 0, 4, 3, " + flip, hex(ScreenUtils.getFrameBufferPixmap(2, 0, 4, 3, flip)));
        }
        screen(out, "getFrameBufferPixmap", "0, 1, 2, 5", hex(ScreenUtils.getFrameBufferPixmap(0, 1, 2, 5)));
        screen(out, "getFrameBufferTexture", "", hex(ScreenUtils.getFrameBufferTexture()));
        screen(out, "getFrameBufferTexture", "3, 1, 4, 8", hex(ScreenUtils.getFrameBufferTexture(3, 1, 4, 8)));
        ScreenUtils.saveScreenshot(file);
        screen(out, "saveScreenshot", "", hex(file.readBytes()));
        ScreenUtils.saveScreenshot(file, 3, 2, 6, 5);
        screen(out, "saveScreenshot", "3, 2, 6, 5", hex(file.readBytes()));
        Core.graphics = before;
        return out;
    }

    static void screen(List<String> out, String method, Object arguments, String gave){
        out.add(VectorsLiquidsSchematics.row("\"" + method + "\"", "[" + arguments + "]", read(), gave));
    }

    static void ready(Block block){
        block.loadIcon();
        block.load();
    }

    static String preview(Schematics made, Seq<Schematic> all, int s){
        Draw.proj(s + 1, 2, 300, 200 + s);
        Draw.trans(new Mat().setToTranslation(3 + s, 4).scale(2, 0.5f));
        Draw.blend(Blending.additive);
        Draw.color(0.5f, 0.25f, 1f, 0.75f);
        Draw.mixcol(Color.scarlet, 0.5f);
        Vars.emptyTile.x = 7;
        Vars.emptyTile.y = 9;
        boolean had = made.hasPreview(all.get(s));
        Texture texture = made.getPreview(all.get(s));
        if(!had && (Vars.emptyTile.x != 0 || Vars.emptyTile.y != 0)) throw new IllegalStateException("the tile isn't put back");
        Draw.rect(Core.atlas.find("router"), 1, 2);
        Draw.reset();
        Draw.blend();
        if(texture == null) throw new IllegalStateException("no preview of " + s);
        return VectorsLiquidsSchematics.row("\"preview\"", s, 0, happened(), kept(made, all));
    }

    /** The schematics that have a preview. */
    static String kept(Schematics made, Seq<Schematic> all){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < all.size; i++) if(made.hasPreview(all.get(i))) out.add("" + i);
        return out.toString();
    }

    static class NoMods extends mindustry.mod.Mods{
        @Override public void listFiles(String directory, arc.func.Cons2<LoadedMod, arc.files.Fi> cons){}
    }
}
