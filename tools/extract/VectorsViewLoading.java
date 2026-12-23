// Rodustry: original file (GPL-3.0).
// The view lane's test vectors for the loading screen (docs/LANES.md): what LoadRenderer.draw() draws, written to
// RODUSTRY_OUT/vectors/loadrenderer.json for tests/core/graphics/LoadRenderer.spec.luau.
//
// A case has the screen, the assets, the frame times and what else the screen shows, and what one frame of it did from
// its clear to where its effects begin, in the order that OpenGL gets it: draws wait for a flush. A draw is written as
// VectorsView does, and the steps between draws are
//   ["proj", m00, m11, m02, m12]     before a draw with another projection than the last one's
//   ["viewport", x, y, width, height], ["clear", mask], ["stencil", "begin", "contents" or "end"]
//   ["mesh", primitive, count, [u_proj's 16 numbers], [the vertices' first 40 numbers' bits], a hash of them all]
// Of a long frame only some of the draws are written, evenly, and all of the panel of bars'. Each has its number, and
// `count` is how many steps there are.
//
// What differs from machine to machine is set: the cores, the user's name, the memory in use and the frame's time.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.gl.*;
import arc.math.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.mod.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.lang.reflect.Field;
import java.nio.*;
import java.nio.file.Paths;
import java.util.*;

import static rodustry.VectorsView.*;

public class VectorsViewLoading{
    static final Rand rand = new Rand(41);

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        java.io.File folder = new java.io.File("").getAbsoluteFile();
        while(!new java.io.File(folder, "upstream/arc").exists()) folder = folder.getParentFile();
        // Arc's own library, from its checkout: a mesh's vertices are in memory it hands out.
        System.load(new java.io.File(folder, "upstream/arc/natives/natives-desktop/libs/libarc" + (System.getProperty("os.arch").equals("aarch64") ? "arm" : "") + "64.so").getPath());
        VectorsView.setup();
        withContent(() -> save(dir, "loadrenderer", all()));
    }

    // OpenGL, as far as it is asked.

    static final Seq<String> events = new Seq<>();
    static boolean noting;
    static int ids;
    static String projection, buffered;

    static void step(String text){
        if(noting) events.add(text);
    }

    static GL20 gl(){
        return (GL20)Proxy.newProxyInstance(GL20.class.getClassLoader(), new Class<?>[]{GL20.class}, (self, method, args) -> {
            String name = method.getName();
            switch(name){
                case "glGetShaderiv", "glGetProgramiv" -> {
                    int what = (int)args[1];
                    ((IntBuffer)args[2]).put(0, what == GL20.GL_ACTIVE_UNIFORMS || what == GL20.GL_ACTIVE_ATTRIBUTES ? 0 : 1);
                }
                case "glCheckFramebufferStatus" -> { return GL20.GL_FRAMEBUFFER_COMPLETE; }
                // The effects end their buffer, and what they do from there on is a host's.
                case "glBindFramebuffer" -> noting = false;
                case "glClear" -> {
                    if((int)args[0] == GL20.GL_STENCIL_BUFFER_BIT) step("[\"clear\", " + args[0] + "]");
                    else noting = true;
                }
                case "glViewport" -> step("[\"viewport\", " + args[0] + ", " + args[1] + ", " + args[2] + ", " + args[3] + "]");
                case "glStencilFunc" -> step("[\"stencil\", \"" + ((int)args[0] == GL20.GL_ALWAYS ? "begin" : "contents") + "\"]");
                case "glDisable" -> { if((int)args[0] == GL20.GL_STENCIL_TEST) step("[\"stencil\", \"end\"]"); }
                case "glUniformMatrix4fv" -> {
                    StringJoiner all = new StringJoiner(", ", "[", "]");
                    for(int i = 0; i < 16; i++) all.add(f(((float[])args[3])[(int)args[4] + i]));
                    projection = all.toString();
                }
                case "glBufferData" -> {
                    if((int)args[0] == GL20.GL_ARRAY_BUFFER){
                        ByteBuffer data = ((ByteBuffer)args[2]).duplicate().order(ByteOrder.nativeOrder());
                        data.clear();
                        StringJoiner first = new StringJoiner(", ", "[", "]");
                        int hash = 7, count = (int)args[1] / 4;
                        for(int i = 0; i < count; i++){
                            int bits = data.getInt(i * 4);
                            if(i < 40) first.add(Integer.toUnsignedString(bits));
                            hash = hash * 31 + bits;
                        }
                        buffered = first + ", " + Integer.toUnsignedString(hash);
                    }
                }
                case "glDrawArrays" -> step("[\"mesh\", " + args[0] + ", " + args[2] + ", " + projection + ", " + buffered + "]");
            }
            Class<?> type = method.getReturnType();
            if(type == int.class) return name.startsWith("glGen") || name.startsWith("glCreate") ? ++ids : 0;
            if(type == boolean.class) return false;
            if(type == String.class) return "";
            return null;
        });
    }

    /** Draws wait for a flush, as a SpriteBatch's do. */
    static final class Waiting extends Batch{
        final Seq<String> waiting = new Seq<>();
        String noted = "";

        @Override
        protected void draw(Texture texture, float[] vertices, int offset, int count){
            quads(waiting, texture, vertices, offset, count, z, blending);
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            waiting.add(sprite(region, x, y, originX, originY, width, height, rotation, colorPacked, mixColorPacked, z, blending));
        }

        @Override
        protected void flush(){
            if(waiting.isEmpty()) return;
            float[] m = projectionMatrix.val;
            String now = "[\"proj\", " + f(m[Mat.M00]) + ", " + f(m[Mat.M11]) + ", " + f(m[Mat.M02]) + ", " + f(m[Mat.M12]) + "]";
            if(!now.equals(noted)) step(noted = now);
            for(String text : waiting) step(text);
            waiting.clear();
        }
    }

    /** Assets that are there, or on their way, as the case says. */
    static final class Assets extends AssetManager{
        float progress;
        String loading;

        Assets(){
            super(name -> null, false);
        }

        <T> void put(String name, Class<T> type, T asset){
            addAsset(name, type, asset);
        }

        @Override
        public float getProgress(){
            return progress;
        }

        @Override
        public AssetDescriptor getCurrentLoading(){
            return loading == null ? null : new AssetDescriptor<>(loading, Texture.class);
        }
    }

    static void constant(Class<?> type, String name, Object value) throws Exception{
        Field found = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        found.setAccessible(true);
        sun.misc.Unsafe unsafe = (sun.misc.Unsafe)found.get(null);
        Field field = type.getDeclaredField(name);
        Object base = unsafe.staticFieldBase(field);
        long offset = unsafe.staticFieldOffset(field);
        if(value instanceof Integer i) unsafe.putInt(base, offset, i);
        else unsafe.putObject(base, offset, value);
    }

    /** Names of files, and the type each is loaded as. */
    static final Object[][] files = {
        {"sprites/sprites.aatls", TextureAtlas.class}, {"sounds/wind.ogg", arc.audio.Sound.class}, {"music/menu.ogg", arc.audio.Music.class}, {"sprites/space.png", Texture.class},
        {"maps/veins.msav", Pixmap.class}, {"mods/some/preview.png", Texture.class}, {"Modern", arc.audio.Sound.class}, {"home/loader/x/loader.png", Texture.class}, {"cubemaps/stars/", Texture.class},
        {"previews/a.png", Pixmap.class}, {"outline", Font.class}, {"plain", arc.audio.Sound.class},
    };

    static final String[] loadings = {null, "scripts/base.js", "ContentLoader", "mods", "maps/x.msav", "x.msav", "sounds/a.ogg", "music/b.mp3", "sprites/c.PNG", "fonts/tech"};

    static final int[][] screens = {
        {1280, 720}, {1920, 1080}, {720, 1280}, {400, 400}, {800, 300}, {640, 480}, {300, 520}, {97, 61}, {1000, 516}, {1500, 1501}, {2400, 900}, {333, 777},
    };

    static String all() throws Exception{
        constant(OS.class, "cores", 6);
        constant(OS.class, "username", "loader");
        GL20 before = Core.gl, before20 = Core.gl20;
        Graphics graphics = Core.graphics;
        Application app = Core.app;
        Settings settings = Core.settings;
        AssetManager assets = Core.assets;
        Batch batch = Core.batch;
        Control control = Vars.control;
        Mods mods = Vars.mods;
        int build = Version.build, revision = Version.revision;
        String modifier = Version.modifier;
        StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]");
        String fontFile = fnt("", false);
        try{
            Core.gl = Core.gl20 = gl();
            Shaders.mesh = new Shaders.MeshShader();
            for(int i = 0; i < 48; i++) cases.add(frame(i, fontFile));
        }finally{
            Core.gl = before;
            Core.gl20 = before20;
            Core.graphics = graphics;
            Core.app = app;
            Core.settings = settings;
            Core.assets = assets;
            Core.batch = batch;
            Vars.control = control;
            Vars.mods = mods;
            Version.build = build;
            Version.revision = revision;
            Version.modifier = modifier;
            Scl.setProduct(1f);
        }
        return "{\"font\": " + quote(fontFile) + ", \"cases\": " + cases + "}\n";
    }

    static String frame(int i, String fontFile) throws Exception{
        int[] screen = i < screens.length ? screens[i] : new int[]{rand.random(60, 2000), rand.random(60, 1400)};
        float scale = i % 3 == 0 ? 1f : new float[]{0.5f, 1.1f, 1.5f, 2f}[rand.random(3)];
        float progress = i % 8 == 5 ? 1f : i % 8 == 6 ? 0f : rand.random(1f);
        long heap = rand.random(10, 300) * 1024L * 1024L;
        Core.graphics = new arc.mock.MockGraphics(){
            @Override public int getWidth(){ return screen[0]; }
            @Override public int getHeight(){ return screen[1]; }
        };
        Core.app = new arc.mock.MockApplication(){
            @Override public long getJavaHeap(){ return heap; }
        };
        int keys = i % 4 == 0 ? 0 : i % 4 == 1 ? 20 : rand.random(1, 60);
        Core.settings = new Settings(){
            @Override public int keySize(){ return keys; }
        };
        Scl.setProduct(scale);
        Assets assets = new Assets();
        assets.progress = progress;
        assets.loading = loadings[i % loadings.length];
        StringJoiner names = new StringJoiner(", ", "[", "]");
        for(Object[] file : files){
            if(!rand.chance(0.6)) continue;
            names.add("\"" + file[0] + "\"");
            assets.put((String)file[0], (Class)file[1], unsafe((Class<?>)file[1]));
        }
        boolean tech = i % 12 != 7;
        if(tech) assets.put("tech", Font.class, font("tech", fontFile));
        Core.assets = assets;
        int saves = i % 5 == 0 ? -1 : i % 5 == 2 ? 30 : rand.random(0, 40), modCount = i % 5 == 1 ? -1 : rand.random(0, 3);
        Vars.control = null;
        Vars.mods = null;
        if(saves >= 0){
            Vars.control = (Control)unsafe(Control.class);
            Saves made = new Saves(){
                @Override public Seq<SaveSlot> getSaveSlots(){
                    Seq<SaveSlot> all = new Seq<>();
                    all.size = 0;
                    for(int n = 0; n < saves; n++) all.add((SaveSlot)null);
                    return all;
                }
            };
            Field field = field(Control.class, "saves");
            field.set(Vars.control, made);
        }
        if(modCount >= 0){
            Vars.mods = (Mods)unsafe(Mods.class);
            Seq<Mods.LoadedMod> list = new Seq<>();
            for(int n = 0; n < modCount; n++) list.add((Mods.LoadedMod)null);
            field(Mods.class, "mods").set(Vars.mods, list);
        }
        Version.build = new int[]{-1, 0, 104, 146, 110}[rand.random(4)];
        Version.revision = rand.random(0, 1) * 3;
        Version.modifier = rand.chance(0.5) ? "release" : "alpha";

        Waiting batch = new Waiting();
        Core.batch = batch;
        LoadRenderer loader = new LoadRenderer();
        // Whole seconds, beside which what this machine takes is nothing.
        WindowedMean times = (WindowedMean)field(LoadRenderer.class, "renderTimes").get(loader);
        int before = i % 6 == 2 ? rand.random(0, 18) : rand.random(19, 30);
        StringJoiner spans = new StringJoiner(", ", "[", "]");
        for(int n = 0; n < before; n++){
            int span = rand.random(1000, 5000);
            spans.add("" + span);
            times.add((float)span);
        }
        int span = rand.random(1000, 5000);
        field(LoadRenderer.class, "lastFrameTime").setLong(loader, System.currentTimeMillis() - span * 1000L);
        events.clear();
        loader.draw();
        if(noting) throw new IllegalStateException("the effects didn't begin");
        if(!batch.waiting.isEmpty()) throw new IllegalStateException("draws are left");

        int every = Math.max(1, events.size / 260);
        // Not a number that falls in with a row of anything.
        if(every > 1) every = every * 2 + 1;
        StringJoiner steps = new StringJoiner(",\n", "[", "]");
        int panel = 0;
        for(int n = 0; n < events.size; n++){
            String text = events.get(n);
            if(text.equals("[\"stencil\", \"begin\"]")) panel++;
            if(n % every == 0 || panel == 2 || !(text.startsWith("[\"r\"") || text.startsWith("[\"q\""))) steps.add("[" + n + ", " + text + "]");
        }
        return "{\"screen\": [" + screen[0] + ", " + screen[1] + "], \"scale\": " + f(scale) + ", \"progress\": " + f(progress) + ", \"heap\": " + heap + ", \"keys\": " + keys
            + ", \"assets\": " + names + ", \"tech\": " + tech + ", \"loading\": " + (assets.loading == null ? "null" : "\"" + assets.loading + "\"") + ", \"saves\": " + saves + ", \"mods\": " + modCount
            + ", \"version\": [" + Version.build + ", " + Version.revision + ", \"" + Version.modifier + "\"], \"times\": " + spans + ", \"span\": " + span
            + ", \"text\": " + quote(field(LoadRenderer.class, "assetText").get(loader).toString()) + ", \"count\": " + events.size + ", \"steps\": " + steps + "}";
    }
}
