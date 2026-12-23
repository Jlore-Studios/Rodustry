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

    static int ids, bound, clearColor;

    static void gl(){
        InvocationHandler driver = (self, method, args) -> {
            String name = method.getName();
            switch(name){
                case "glCheckFramebufferStatus" -> { return GL20.GL_FRAMEBUFFER_COMPLETE; }
                case "glBindFramebuffer" -> bound = (int)args[1];
                // What a FrameBuffer does as it begins, and as it ends, and never else.
                case "glViewport" -> events.add(bound == 0 ? "[\"target\", \"screen\"]" : "[\"target\", \"" + args[2] + " " + args[3] + "\"]");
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
        Vars.headless = true;
        Core.app = app;
        return "{\n\"schematics\": " + VectorsLiquidsSchematics.rows(texts) + ",\n\"steps\": " + VectorsLiquidsSchematics.rows(steps) + "\n}\n";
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
