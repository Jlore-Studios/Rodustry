// Rodustry: original file (GPL-3.0).
// The renderers' test vectors, written to RODUSTRY_OUT/vectors:
//   renderers.json      what FloorRenderer and BlockRenderer put on the screen, frame by frame, over worlds that change
//   voronoi.json        which borders Voronoi finds between points
//   fogrenderer.json    what FogRenderer puts on the screen and in its buffers
//   envrenderers.json   what EnvRenderers draw, at many times
//   particles.json      what ParticleRenderer makes of its particles
//   overlays.json       what OverlayRenderer draws, and has the player's input draw (["told", what])
//   menus.json          the worlds MenuRenderer makes up, and what it draws of them, its two kept lists as ["list", which]
//   collisions.json     what DebugCollisionRenderer draws
//   minimaps.json       MinimapRenderer's picture of worlds that change, and what it draws over it
// tests/core/graphics has a spec for each.
//
// Upstream's own renderers run, on an OpenGL that does nothing but note what it is told: Gl's calls go through an
// interface, so one that answers as a driver would (a shader compiles, a buffer has a number) is enough. A frame is what
// reaches the screen or a frame buffer, in order:
//   ["target", name]                   what is drawn into from here on: "shadows", "dark", "effect" or "screen"
//   ["clear", abgr]                    it is filled with a color
//   ["proj", x scale, y scale, x, y]   the projection of the sprites after it, when it isn't the one before
//   ["trans", x scale, y scale, x, y]  their transform, the same way
//   ["floor", chunk x, chunk y, layer] a chunk's layer of the floor
//   ["blocks", chunk x, chunk y, cache layer, z] a chunk of cached blocks
//   ["blit", texture, shader]          with a blending after it, if Gl was given another than the normal one
//   ["scissor", x, y, width, height]   what is drawn from here on is cut to it, or ["scissor"], to nothing
//   ["p", x, y, abgr, z]               one white pixel
//   ["r" ...] and ["q" ...]            VectorsView's sprites and quads; one with a shader is ["shaded", shader, it]
// A frame's "lists" say what is in the chunks it draws that it hasn't said yet, or that changed: the names of all sprites,
// by their numbers in "names", and the corners of some, read back from the meshes. The floor's are packed to 16 bits, so
// they are a hundredth of a unit off.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.gl.*;
import arc.math.*;
import arc.math.geom.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.Teams.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.input.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.*;
import java.nio.file.Paths;
import java.util.*;

import static rodustry.VectorsView.*;

public class VectorsRenderers{
    static final Rand rand = new Rand(31);
    static final Seq<String> events = new Seq<>(), minimap = new Seq<>();
    static final Seq<String> names = new Seq<>();
    static final ObjectIntMap<String> nameIds = new ObjectIntMap<>();
    static final HashMap<String, String> told = new HashMap<>();

    static Renderer renderer;
    static BlockRenderer blocks;
    static FloorRenderer floor;
    static int fogX;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        // Arc's own library, from its checkout: a mesh's vertices are in memory it hands out.
        System.load(root("upstream/arc/natives/natives-desktop/libs/libarc" + (System.getProperty("os.arch").equals("aarch64") ? "arm" : "") + "64.so").getPath());
        VectorsView.setup();
        GL20 before = Core.gl, before20 = Core.gl20;
        try{
            withContent(() -> {
                Core.batch = new Noted();
                gl();
                save(dir, "renderers", renderers());
                save(dir, "voronoi", voronoi());
                save(dir, "fogrenderer", fogRenderer());
                Graphics graphics = Core.graphics;
                Core.graphics = new arc.mock.MockGraphics(){
                    @Override public int getWidth(){ return 640; }
                    @Override public int getHeight(){ return 400; }
                };
                save(dir, "envrenderers", envRenderers());
                save(dir, "particles", particles());
                save(dir, "overlays", overlays());
                save(dir, "menus", menus());
                save(dir, "collisions", collisions());
                save(dir, "minimaps", minimaps());
                save(dir, "pathoverlay", pathOverlay());
                Core.graphics = graphics;
            });
        }finally{
            Core.gl = before;
            Core.gl20 = before20;
        }
    }

    /** A file of the repository's, by its path from the root. */
    static java.io.File root(String path){
        java.io.File folder = new java.io.File("").getAbsoluteFile();
        while(!new java.io.File(folder, path).exists()) folder = folder.getParentFile();
        return new java.io.File(folder, path);
    }

    /** The borders between points: any, on a grid (so that many are equally far), on a line, and two in one place. */
    static String voronoi(){
        Rand rand = new Rand(8);
        StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int i = 0; i < 90; i++){
            int kind = i % 6, count = i < 12 ? i / 6 + 1 : rand.random(2, i < 80 ? 14 : 90);
            float width = rand.random(80f, 900f), height = rand.random(80f, 900f), step = rand.random(1, 4) * 8f;
            Vec2[] points = new Vec2[count];
            StringJoiner at = new StringJoiner(", ", "[", "]");
            for(int p = 0; p < count; p++){
                float x = rand.random(0f, width), y = rand.random(0f, height);
                points[p] = switch(kind){
                    case 1 -> new Vec2(Mathf.round(x, step), Mathf.round(y, step));
                    case 2 -> new Vec2(p * step, 40f);
                    case 3 -> new Vec2(40f, Mathf.round(y, step));
                    case 4 -> new Vec2(width / 2f + (p % 3) * 0.4f, height / 2f + (p / 3) * 0.4f);
                    default -> new Vec2(x, y);
                };
                at.add(full(points[p].x)).add(full(points[p].y));
            }
            // Its corners the wrong way round, once in a while, and at times less than all of the points.
            float left = kind == 5 ? width * 0.25f : 0f, low = kind == 5 ? height * 0.4f : 0f;
            float[] box = i % 7 == 3 ? new float[]{width, left, height, low} : new float[]{left, width, low, height};
            StringJoiner edges = new StringJoiner(", ", "[", "]");
            for(Voronoi.GraphEdge e : Voronoi.generate(points, box[0], box[1], box[2], box[3])){
                edges.add(full(e.x1)).add(full(e.y1)).add(full(e.x2)).add(full(e.y2)).add("" + e.site1).add("" + e.site2);
            }
            cases.add("{\"points\": " + at + ", \"box\": [" + full(box[0]) + ", " + full(box[1]) + ", " + full(box[2]) + ", " + full(box[3]) + "], \"edges\": " + edges + "}");
        }
        return cases.toString();
    }

    // OpenGL, as far as it is asked.

    static int ids, unit, boundFrame, boundArray, program, clearColor, blendTo = GL20.GL_ONE_MINUS_SRC_ALPHA;
    static boolean scissor;
    static float uniform;
    /** How many points were drawn last. */
    static int dots;
    /** The frame buffers of what is drawn now, by name. */
    static final ObjectMap<String, FrameBuffer> buffers = new ObjectMap<>();
    static final IntMap<Integer> boundTextures = new IntMap<>();

    static void gl(){
        InvocationHandler driver = (self, method, args) -> {
            String name = method.getName();
            switch(name){
                case "glGetShaderiv", "glGetProgramiv" -> {
                    int what = (int)args[1];
                    ((IntBuffer)args[2]).put(0, what == GL20.GL_ACTIVE_UNIFORMS || what == GL20.GL_ACTIVE_ATTRIBUTES ? 0 : 1);
                }
                case "glCheckFramebufferStatus" -> { return GL20.GL_FRAMEBUFFER_COMPLETE; }
                case "glBindFramebuffer" -> boundFrame = (int)args[1];
                // What a FrameBuffer does as it begins, and as it ends, and never else.
                case "glViewport" -> events.add("[\"target\", \"" + target() + "\"]");
                case "glClearColor" -> clearColor = Float.floatToRawIntBits(new Color((float)args[0], (float)args[1], (float)args[2], (float)args[3]).toFloatBits());
                case "glClear" -> events.add("[\"clear\", " + Integer.toUnsignedString(clearColor) + "]");
                case "glBindBuffer" -> { if((int)args[0] == GL20.GL_ARRAY_BUFFER) boundArray = (int)args[1]; }
                case "glActiveTexture" -> unit = (int)args[0] - GL20.GL_TEXTURE0;
                // A Tex has no target, and Gl keeps no count of it.
                case "glBindTexture" -> { if((int)args[0] == GL20.GL_TEXTURE_2D) boundTextures.put(unit, (int)args[1]); }
                case "glUseProgram" -> program = (int)args[0];
                case "glUniform1f" -> uniform = (float)args[1];
                case "glBlendFuncSeparate" -> blendTo = (int)args[1];
                case "glEnable" -> { if((int)args[0] == GL20.GL_SCISSOR_TEST) scissor = true; }
                case "glDisable" -> {
                    if((int)args[0] == GL20.GL_SCISSOR_TEST){
                        scissor = false;
                        events.add("[\"scissor\"]");
                    }
                }
                case "glScissor" -> {
                    if(!scissor) throw new IllegalStateException("a scissor that does nothing");
                    events.add("[\"scissor\", " + args[0] + ", " + args[1] + ", " + args[2] + ", " + args[3] + "]");
                }
                case "glDrawElements" -> drew((int)args[1], args[3] instanceof Integer at ? at : 0);
                case "glDrawArrays" -> {
                    if((int)args[0] == GL20.GL_POINTS) dots = (int)args[2];
                    else drew((int)args[2], (int)args[1]);
                }
            }
            Class<?> type = method.getReturnType();
            if(type == int.class) return name.startsWith("glGen") || name.startsWith("glCreate") ? ++ids : 0;
            if(type == boolean.class) return false;
            if(type == String.class) return "";
            return null;
        };
        Core.gl = Core.gl20 = (GL20)Proxy.newProxyInstance(GL20.class.getClassLoader(), new Class<?>[]{GL20.class}, driver);
    }

    static Object read(Object object, Class<?> type, String name){
        try{
            return field(type, name).get(object);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static int frame(FrameBuffer buffer){
        return (int)read(buffer, GLFrameBuffer.class, "framebufferHandle");
    }

    static FrameBuffer buffer(String name){
        return name.equals("effect") ? renderer.effectBuffer : (FrameBuffer)read(blocks, BlockRenderer.class, name);
    }

    static ObjectMap<String, FrameBuffer> targets(){
        ObjectMap<String, FrameBuffer> all = buffers.copy();
        for(String name : new String[]{"shadows", "dark", "effect"}) all.put(name, buffer(name));
        return all;
    }

    static String target(){
        if(boundFrame == 0) return "screen";
        // One whose buffer is still in the making.
        if(opening) return "menu";
        for(var entry : targets()) if(frame(entry.value) == boundFrame) return entry.key;
        throw new IllegalStateException("an unknown frame buffer");
    }

    static int vertices(Mesh mesh){
        return (int)read(mesh.vertices, VertexBufferObject.class, "bufferHandle");
    }

    static String shaderName(Shader shader){
        try{
            for(Field f : Shaders.class.getDeclaredFields()) if(f.getType() != Mesh.class && f.get(null) == shader) return f.getName();
        }catch(Exception e){
            throw new RuntimeException(e);
        }
        throw new IllegalStateException("an unknown shader");
    }

    /** A mesh was drawn: whose, by the buffer its vertices are in. */
    static void drew(int count, int offset){
        if(drewMenu(offset)) return;
        Mesh[][][] cache = (Mesh[][][])read(floor, FloorRenderer.class, "cache");
        for(int x = 0; x < cache.length; x++) for(int y = 0; y < cache[0].length; y++) for(int i = 0; i < cache[x][y].length; i++){
            if(cache[x][y][i] == null || vertices(cache[x][y][i]) != boundArray) continue;
            events.add("[\"floor\", " + x + ", " + y + ", " + i + "]");
            list("floor " + x + " " + y + " " + i, cache[x][y][i]);
            return;
        }
        Seq<SpriteCache>[] caches = (Seq<SpriteCache>[])read(blocks, BlockRenderer.class, "caches");
        Object[][] chunks = (Object[][])read(blocks, BlockRenderer.class, "cacheChunks");
        for(int layer = 0; layer < caches.length; layer++) for(int c = 0; c < caches[layer].size; c++){
            SpriteCache sprites = caches[layer].get(c);
            if(vertices((Mesh)read(sprites, SpriteCache.class, "mesh")) != boundArray) continue;
            for(int x = 0; x < chunks.length; x++) for(int y = 0; y < chunks[0].length; y++){
                if(chunks[x][y] == null) continue;
                Class<?> type = chunks[x][y].getClass();
                if(((SpriteCache[])read(chunks[x][y], type, "caches"))[layer] != sprites) continue;
                Object made = ((Seq<?>)read(sprites, SpriteCache.class, "caches")).get(((int[])read(chunks[x][y], type, "cacheIds"))[layer]);
                // A cache is drawn in as many calls as it has runs of a texture: its first says it all. offset is in bytes.
                int first = (int)read(made, made.getClass(), "offset") / 20 * 6 * 2;
                if(first != offset) continue;
                events.add("[\"blocks\", " + x + ", " + y + ", " + layer + ", " + full(((Noted)Core.batch).layer()) + "]");
                list("blocks " + x + " " + y + " " + layer, sprites, made);
                return;
            }
            return;
        }
        String shader = programName();
        // One with no texture of its own: what is bound is whatever came last.
        String texture = shader.equals("caustics") ? "none" : textureName(boundTextures.get(0));
        events.add("[\"blit\", \"" + texture + "\", \"" + shader + "\"" + (blendTo == GL20.GL_ONE ? ", \"additive\"" : "") + "]");
    }

    static String textureName(int handle){
        for(var entry : targets()) if(entry.value.getTexture().getTextureObjectHandle() == handle) return entry.key;
        throw new IllegalStateException("an unknown texture");
    }

    static String programName(){
        try{
            for(Field f : Shaders.class.getDeclaredFields()){
                if(f.get(null) instanceof Shader shader && (int)read(shader, Shader.class, "program") == program) return f.getName();
            }
        }catch(Exception e){
            throw new RuntimeException(e);
        }
        throw new IllegalStateException("an unknown program");
    }

    // What is in a chunk.

    static final Seq<String> lists = new Seq<>();

    static int nameId(String name){
        if(!nameIds.containsKey(name)){
            nameIds.put(name, names.size);
            names.add(name);
        }
        return nameIds.get(name);
    }

    static String round(double value, int places){
        return new java.math.BigDecimal(value).setScale(places, java.math.RoundingMode.HALF_EVEN).stripTrailingZeros().toPlainString();
    }

    /** Quads of four corners of x, y, color, u and v each, with the texture of each. */
    static void tell(String key, Seq<Texture> textures, FloatSeq all){
        StringJoiner which = new StringJoiner(", ", "[", "]"), some = new StringJoiner(", ", "[", "]");
        int count = textures.size, every = Math.max(count / 24, 1);
        for(int i = 0; i < count; i++){
            float[] q = Arrays.copyOfRange(all.items, i * 20, i * 20 + 20);
            String name = textures.get(i).toString();
            if(textures.get(i) == page){
                // The middle of a sprite says which one of the page it is.
                Slot slot = slot((q[3] + q[13]) / 2f, (q[4] + q[14]) / 2f);
                name = slot.name;
                for(int c = 0; c < 4; c++){
                    q[c * 5 + 3] = (q[c * 5 + 3] * pageSize - slot.x) / slot.width;
                    q[c * 5 + 4] = (q[c * 5 + 4] * pageSize - slot.y) / slot.height;
                }
            }
            which.add("" + nameId(name));
            if(i % every != 0) continue;
            for(int c = 0; c < 20; c += 5){
                some.add(round(q[c], 3)).add(round(q[c + 1], 3)).add(bits(q[c + 2])).add(round(q[c + 3], 3)).add(round(q[c + 4], 3));
            }
        }
        String text = "\"every\": " + every + ", \"names\": " + which + ", \"some\": " + some + "}";
        if(text.equals(told.put(key, text))) return;
        lists.add("{\"list\": \"" + key + "\", " + text);
    }

    static float unpack(float packed, boolean high, float size){
        int bits = Float.floatToRawIntBits(packed), half = high ? bits >>> 16 : bits & 0xffff;
        return (half + 0.5f) / 65535f * size;
    }

    static void list(String key, Mesh mesh){
        FloatBuffer from = mesh.getVerticesBuffer();
        float width = Vars.world.unitWidth() + 128f, height = Vars.world.unitHeight() + 128f;
        FloatSeq all = new FloatSeq();
        Seq<Texture> textures = new Seq<>();
        for(int i = 0; i < mesh.getMaxVertices(); i++){
            float at = from.get(i * 3), uv = from.get(i * 3 + 2);
            all.add(unpack(at, false, width) - 64f, unpack(at, true, height) - 64f, from.get(i * 3 + 1));
            all.add(unpack(uv, false, 1f), unpack(uv, true, 1f));
            if(i % 4 == 0) textures.add(page);
        }
        tell(key, textures, all);
    }

    static boolean indexed(SpriteCache sprites){
        return ((Mesh)read(sprites, SpriteCache.class, "mesh")).getNumIndices() > 0;
    }

    static void list(String key, SpriteCache sprites, Object made){
        FloatBuffer from = ((Mesh)read(sprites, SpriteCache.class, "mesh")).getVerticesBuffer();
        Class<?> type = made.getClass();
        int at = (int)read(made, type, "offset");
        FloatSeq all = new FloatSeq();
        Seq<Texture> textures = new Seq<>();
        for(int t = 0; t < (int)read(made, type, "textureCount"); t++){
            int quads = ((int[])read(made, type, "counts"))[t] / 6;
            for(int i = 0; i < quads; i++){
                textures.add(((Texture[])read(made, type, "textures"))[t]);
                for(int c = 0; c < 20; c++) all.add(from.get(at++));
                // Without indices, a quad is two triangles: its corners 0, 1, 2, 2, 3, 0.
                if(!indexed(sprites)){
                    float[] last = all.items;
                    int start = all.size - 20;
                    for(int c = 0; c < 5; c++) last[start + 15 + c] = from.get(at++);
                    at += 5;
                }
            }
        }
        tell(key, textures, all);
    }

    // The sprites: those of the environment on a page of their own, as the packer puts them, which the floor's renderer
    // asks for, and each of the rest a texture of its own.

    static final int pageSize = 8192;
    static final VectorsView.Tex page = new VectorsView.Tex("environment", pageSize, pageSize);

    record Slot(String name, int x, int y, int width, int height){}

    static final Seq<Slot> slots = new Seq<>();

    static Slot slot(float u, float v){
        float x = u * pageSize, y = v * pageSize;
        for(Slot s : slots) if(x >= s.x && x < s.x + s.width && y >= s.y && y < s.y + s.height) return s;
        throw new IllegalStateException("no sprite at " + x + " " + y);
    }

    static void atlas(){
        Core.atlas = new TextureAtlas();
        int x = 0, y = 0, tallest = 0;
        for(arc.util.serialization.JsonValue s : new arc.util.serialization.JsonReader().parse(new Fi(root("data/upstream/sprites.json")))){
            String name = s.getString(0);
            int width = s.getInt(2), height = s.getInt(3);
            arc.util.serialization.JsonValue crop = s.size > 4 ? s.get(4) : null;
            int left = crop == null ? 0 : crop.getInt(0), top = crop == null ? 0 : crop.getInt(1);
            boolean environment = s.getString(1).startsWith("blocks/environment/");
            Texture texture = environment ? page : new VectorsView.Tex(name, width, height);
            if(environment){
                if(x + width > pageSize){
                    x = 0;
                    y += tallest;
                    tallest = 0;
                }
                slots.add(new Slot(name, x, y, width, height));
                left += x;
                top += y;
                x += width;
                tallest = Math.max(tallest, height);
            }
            Core.atlas.addRegion(name, texture, left, top, crop == null ? width : crop.getInt(2), crop == null ? height : crop.getInt(3));
        }
        if(y + tallest > pageSize) throw new IllegalStateException("the page is full");
        Core.atlas.setErrorRegion("error");
        renderer.loadFluidFrames();
    }

    /** Core.batch: a sprite is written as VectorsView writes it, its region of the page as one of its own texture. */
    static final class Noted extends Batch{
        final float[] noted = new float[4], moved = {1f, 1f, 0f, 0f};

        float layer(){
            return z;
        }

        void transform(){
            float[] m = transformMatrix.val, now = {m[Mat.M00], m[Mat.M11], m[Mat.M02], m[Mat.M12]};
            if(Arrays.equals(now, moved)) return;
            System.arraycopy(now, 0, moved, 0, 4);
            events.add("[\"trans\", " + VectorsView.f(now[0]) + ", " + VectorsView.f(now[1]) + ", " + VectorsView.f(now[2]) + ", " + VectorsView.f(now[3]) + "]");
        }

        void projection(){
            float[] m = projectionMatrix.val, now = {m[Mat.M00], m[Mat.M11], m[Mat.M02], m[Mat.M12]};
            if(Arrays.equals(now, noted)) return;
            System.arraycopy(now, 0, noted, 0, 4);
            events.add("[\"proj\", " + VectorsView.f(now[0]) + ", " + VectorsView.f(now[1]) + ", " + VectorsView.f(now[2]) + ", " + VectorsView.f(now[3]) + "]");
        }

        void add(String text){
            projection();
            transform();
            events.add(customShader == null ? text : "[\"shaded\", \"" + shaderName(customShader) + "\", " + text + "]");
        }

        @Override
        protected void draw(Texture texture, float[] vertices, int offset, int count){
            Seq<String> out = new Seq<>();
            quads(out, texture, vertices, offset, count, z, blending);
            for(String text : out) add(text);
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            TextureRegion own = region;
            if(region.texture == page){
                Slot s = slot((region.u + region.u2) / 2f, (region.v + region.v2) / 2f);
                own = new TextureRegion(new VectorsView.Tex(s.name, s.width, s.height));
                own.set((region.u * pageSize - s.x) / s.width, (region.v * pageSize - s.y) / s.height, (region.u2 * pageSize - s.x) / s.width, (region.v2 * pageSize - s.y) / s.height);
            }else if(!(region.texture instanceof VectorsView.Tex)){
                own = new TextureRegion(new VectorsView.Tex(textureName(region.texture.getTextureObjectHandle()), region.texture.width, region.texture.height));
                own.set(region.u, region.v, region.u2, region.v2);
            }
            // A pixel of the shadows or the darkness, of which there are many.
            if(width == 1f && height == 1f && rotation == 0f && originX == 0f && originY == 0f && mixColorPacked == 0f && blending == Blending.normal && region == Core.atlas.white()){
                add("[\"p\", " + VectorsView.f(x) + ", " + VectorsView.f(y) + ", " + bits(colorPacked) + ", " + full(z) + "]");
                return;
            }
            add(sprite(own, x, y, originX, originY, width, height, rotation, colorPacked, mixColorPacked, z, blending));
        }

        @Override
        protected void flush(){
        }
    }

    /** What the block renderer tells the map in the corner. */
    public static class Mini extends MinimapRenderer{
        @Override
        public void updateAll(){
            minimap.add("[\"all\"]");
        }

        @Override
        public void update(Tile tile){
            minimap.add("[\"tile\", " + tile.x + ", " + tile.y + "]");
        }

        @Override
        public void updatePixel(Tile tile){
            minimap.add("[\"pixel\", " + tile.x + ", " + tile.y + "]");
        }
    }

    static Object fogData() throws Exception{
        Constructor<?> make = Class.forName("mindustry.game.FogControl$FogData").getDeclaredConstructor();
        make.setAccessible(true);
        return make.newInstance();
    }

    /** Whoever looks, and isn't the computer, sees what is at fogX or to the right of it. */
    static void fog(int width, int height) throws Exception{
        field(FogControl.class, "ww").setInt(null, width);
        field(FogControl.class, "wh").setInt(null, height);
        Object data = fogData();
        Class<?> type = data.getClass();
        Bits seen = (Bits)read(data, type, "read");
        for(int x = fogX; x < width; x++) for(int y = 0; y < height; y++) seen.set(x + y * width);
        Object all = java.lang.reflect.Array.newInstance(type, 256);
        for(int i = 0; i < 256; i++) java.lang.reflect.Array.set(all, i, data);
        set(Vars.fogControl, "fog", all);
    }

    public static class Input extends DesktopInput{
        /** What they do: nothing, place, break, select to rebuild, or that while they write. */
        static int doing;

        @Override
        public boolean isPlacing(){
            return doing == 1;
        }

        @Override
        public boolean isBreaking(){
            return doing == 2;
        }

        @Override
        public boolean isRebuildSelecting(){
            return doing >= 3;
        }
    }

    public static class Keyboard extends arc.scene.Scene{
        @Override
        public boolean hasKeyboard(){
            return Input.doing == 4;
        }
    }

    // The worlds.

    static final String[][] floors = {
        {"stone", "grass", "sand-floor", "deep-water", "shallow-water", "molten-slag", "metal-floor"},
        {"hotrock", "basalt", "tar", "space", "ice", "pooled-cryofluid", "magmarock"},
        {"sand-floor", "deep-tainted-water", "stone", "arkycite-floor", "mud", "salt", "darksand-water"},
        {"grass", "stone", "dirt", "sand-water", "hotrock", "stone-vent", "metal-floor-2"},
        {"stone", "salt", "sand-floor", "dirt"},
    };
    static final String[] overlays = {"ore-copper", "ore-lead", "ore-scrap", "pebbles", "spawn"};
    static final String[] walls = {"stone-wall", "dune-wall", "boulder", "white-tree", "spore-cluster", "shrubs", "sand-boulder", "arkyic-boulder", "cliff"};
    // None that hums: there is no sound control to tell.
    static final String[] buildings = {"router", "copper-wall", "copper-wall-large", "titanium-wall", "power-node", "battery", "illuminator", "mender", "solar-panel", "thorium-wall-large", "diode", "solar-panel-large"};

    static Block block(String name){
        Block block = Vars.content.block(name);
        if(block == null) throw new IllegalArgumentException(name);
        return block;
    }

    /** Blocks that are cached in ways that the ones which draw here aren't, and an ore that shines. */
    static void adjust(){
        Block wall = block("copper-wall"), large = block("copper-wall-large"), titanium = block("titanium-wall"), ore = block("ore-scrap");
        wall.drawCached = large.drawCached = titanium.drawCached = true;
        wall.drawDynamic = large.drawDynamic = false;
        titanium.buildingCacheLayer = BuildingCacheLayer.under;
        ore.emitLight = true;
        ore.lightRadius = 24f;
        ore.lightColor = new Color(0.5f, 0.25f, 1f, 0.5f);
        ore.lightClipSize = 48f;
        // Drawn both ways.
        block("battery").drawCached = true;
        // A stone and a floor that shine, the floor only where the overlay lets it.
        for(String name : new String[]{"arkyic-boulder", "salt"}){
            Block block = block(name);
            block.emitLight = true;
            block.lightRadius = 30f;
            block.lightColor = new Color(1f, 0.75f, 0.25f, 0.5f);
            block.lightClipSize = 60f;
        }
        // One that shines whatever the overlay, and an ore that hides its floor's light.
        Floor dirt = block("dirt").asFloor();
        dirt.emitLight = dirt.forceDrawLight = true;
        dirt.lightRadius = 20f;
        dirt.lightColor = new Color(0.25f, 1f, 0.5f, 0.5f);
        dirt.lightClipSize = 40f;
        block("ore-lead").obstructsLight = true;
        block("sand-floor").obstructsLight = true;
        block("pebbles").obstructsLight = false;
        block("salt").obstructsLight = false;
        block("conveyor").visualRotationOffset = 15f;
        // A floor whose sprite isn't on the environment's page.
        block("metal-floor-2").variantRegions[0] = Core.atlas.find("router");
    }

    static String take(Seq<String> from){
        String text = "[" + from.toString(",\n") + "]";
        from.clear();
        return text;
    }

    static String put(int x, int y, Block block, Team team, int rotation){
        Vars.world.tile(x, y).setBlock(block, team, rotation);
        return "[\"block\", " + x + ", " + y + ", \"" + block.name + "\", " + team.id + ", " + rotation + "]";
    }

    static Team team(){
        return rand.chance(0.7) ? Team.sharded : rand.chance(0.7) ? Team.crux : Team.derelict;
    }

    static int id;

    static String floorAt(int x, int y, String name){
        Vars.world.tile(x, y).setFloor(block(name).asFloor());
        return "[\"floor\", " + x + ", " + y + ", \"" + name + "\"]";
    }

    static String overlayAt(int x, int y, String name){
        Vars.world.tile(x, y).setOverlay(block(name));
        return "[\"overlay\", " + x + ", " + y + ", \"" + name + "\"]";
    }

    static String shadowAt(int x, int y, boolean buildings, boolean terrain){
        blocks.updateShadowTile(Vars.world.tile(x, y));
        blocks.processShadows(buildings, terrain);
        return "[\"shadow\", " + x + ", " + y + ", " + buildings + ", " + terrain + "]";
    }

    static String building(int x, int y, Block block, Team team){
        String text = put(x, y, block, team, 0);
        Vars.world.build(x, y).id = ++id;
        return text;
    }

    static String fogAt(boolean on, int x, int width, int height) throws Exception{
        fogX = x;
        Vars.state.rules.fog = on;
        fog(width, height);
        return "[\"fog\", " + on + ", " + x + "]";
    }

    static String shadows(boolean buildings, boolean terrain){
        blocks.updateShadows(buildings, terrain);
        return "[\"shadows\", " + buildings + ", " + terrain + "]";
    }

    static String shadowOf(Building build){
        blocks.updateShadow(build);
        return "[\"building\", " + build.tile.x + ", " + build.tile.y + "]";
    }

    static String newGame(boolean limited){
        Vars.state.rules.limitMapArea = limited;
        Events.fire(Trigger.newGame);
        return "[\"newgame\", " + limited + "]";
    }

    static String reload(boolean all, boolean bare){
        if(all) blocks.reload();
        else floor.reload(bare);
        return "[\"reload\", " + all + ", " + bare + "]";
    }

    /** What the last world goes through first: the cases that chance would take long to find. */
    static void script(int f, int width, int height, StringJoiner edits) throws Exception{
        switch(f){
            // Floors on layers of their own just past a chunk's edges, one that only a wall stands on, one out of sight of
            // all but the last frame here, and a light that shines whatever is on it. A cliff, by the hole to come.
            case 1 -> edits.add(floorAt(30, 10, "tar")).add(floorAt(4, 30, "mud")).add(floorAt(29, 6, "space")).add(floorAt(20, 18, "arkycite-floor"))
                .add(floorAt(40, 12, "deep-water")).add(floorAt(16, 4, "dirt")).add(overlayAt(16, 4, "ore-lead")).add(put(28, 27, block("cliff"), Team.derelict, 0));
            // A hole in deep rock: the walls of the next chunk come to light.
            case 2 -> edits.add(put(27, 28, Blocks.air, Team.derelict, 0));
            // Buildings that aren't seen as they are made, one of them partly off the map. A light in place of a light, and
            // buildings that come and go on one, and on one whose floor hides it. A tile finds its overlay's light when its
            // block changes.
            case 3 -> {
                for(int i = 0; i < 2; i++) for(int x = 14; x <= 18; x += 4){
                    if(i == 0) edits.add(floorAt(x, 3, x == 14 ? "stone" : "sand-floor")).add(overlayAt(x, 3, "ore-scrap"));
                    edits.add(building(x, 3, block("router"), Team.sharded)).add(put(x, 3, Blocks.air, Team.derelict, 0));
                }
                edits.add(fogAt(true, 32, width, height)).add(building(10, 8, block("battery"), Team.crux)).add(building(3, 33, block("copper-wall"), Team.crux))
                    .add(building(0, 5, block("solar-panel-large"), Team.crux)).add(put(12, 3, block("arkyic-boulder"), Team.derelict, 0)).add(put(12, 3, block("arkyic-boulder"), Team.derelict, 0));
            }
            case 4 -> edits.add(shadows(false, false)).add(shadowOf(Vars.world.build(0, 5))).add(shadowAt(20, 25, false, true)).add(shadowAt(20, 25, true, false));
            // All is seen, and the frame after draws the chunk that has them now.
            case 5 -> edits.add(fogAt(true, 0, width, height));
            // What was seen is remembered, and its cracks.
            case 7 -> {
                edits.add(fogAt(true, 40, width, height));
                Building hurt = Vars.world.build(3, 33);
                hurt.health = hurt.maxHealth / 3f;
                edits.add("[\"hurt\", 3, 33, " + full(hurt.health) + "]");
            }
            // One that was seen, but not since the world was loaded.
            case 8 -> {
                Vars.world.build(10, 8).wasVisible = false;
                edits.add("[\"forget\", 10, 8]").add(reload(true, false));
            }
            // A reload with changes to the darkness still to come.
            case 9 -> edits.add(put(12, 5, block("stone-wall"), Team.derelict, 0)).add(reload(true, false));
        }
    }

    /** A change to the world, or to what is looked at. */
    static String edit(int width, int height, String[] own) throws Exception{
        int x = rand.random(2, width - 3), y = rand.random(2, height - 3);
        // Where chunks meet, half the time.
        if(width > 34 && rand.chance(0.5)) x = rand.random(28, 31);
        if(height > 34 && rand.chance(0.5)) y = rand.random(28, 31);
        Tile tile = Vars.world.tile(x, y);
        Rules rules = Vars.state.rules;
        switch(rand.random(0, 17)){
            case 0, 1 -> {
                Block to = block(own[rand.random(own.length - 1)]);
                return floorAt(x, y, to.name);
            }
            case 2 -> {
                Block to = block(overlays[rand.random(overlays.length - 1)]);
                return overlayAt(x, y, to.name);
            }
            case 3 -> { return put(x, y, block(walls[rand.random(walls.length - 1)]), Team.derelict, 0); }
            case 4 -> { return put(x, y, Blocks.air, Team.derelict, 0); }
            case 5, 6, 7 -> {
                String text = put(x, y, block(buildings[rand.random(buildings.length - 1)]), team(), rand.random(0, 3));
                tile.build.id = ++id;
                return text;
            }
            case 8 -> {
                Building hurt = near(x, y);
                hurt.health = hurt.maxHealth * rand.random(0.05f, 0.95f);
                return "[\"hurt\", " + hurt.tile.x + ", " + hurt.tile.y + ", " + full(hurt.health) + "]";
            }
            case 9 -> {
                int from = rand.random(0, width);
                return fogAt(rand.chance(0.6), from, width, height);
            }
            case 10 -> {
                Team team = rand.chance(0.5) ? Team.sharded : Team.crux;
                set(Vars.player, "team", team);
                return "[\"team\", " + team.id + "]";
            }
            case 11 -> {
                boolean buildings = rand.chance(0.5), terrain = rand.chance(0.5);
                if(rand.chance(0.5)) return shadows(buildings, terrain);
                return shadowAt(x, y, buildings, terrain);
            }
            case 12 -> {
                return newGame(rules.limitMapArea);
            }
            // What stands gives way, to nothing or to something else.
            case 13, 14 -> {
                Tile old = near(x, y).tile;
                Block to = rand.chance(0.4) ? Blocks.air : block(buildings[rand.random(buildings.length - 1)]);
                String text = put(old.x, old.y, to, to == Blocks.air ? Team.derelict : team(), rand.random(0, 3));
                if(old.build != null) old.build.id = ++id;
                return text;
            }
            case 15 -> {
                return shadowOf(near(x, y));
            }
            case 16 -> {
                boolean all = rand.chance(0.5), bare = rand.chance(0.5);
                return reload(all, bare);
            }
            // A tree at the edge of what the camera sees, or just past it.
            default -> {
                float ts = 8f;
                boolean across = rand.chance(0.5), low = rand.chance(0.5);
                float at = across ? Core.camera.position.x : Core.camera.position.y, wide = across ? Core.camera.width : Core.camera.height;
                int place = (int)(at / ts) + ((int)(wide / ts / 2f) + rand.random(1, 5)) * (low ? -1 : 1);
                if(across) x = place;
                else y = place;
                if(x < 0 || y < 0 || x >= width || y >= height) return newGame(rules.limitMapArea);
                return put(x, y, block("white-tree"), Team.derelict, 0);
            }
        }
    }

    static Building near(int x, int y){
        for(int r = 0; r < 64; r++) for(int dx = -r; dx <= r; dx++) for(int dy = -r; dy <= r; dy++){
            Building found = Vars.world.build(x + dx, y + dy);
            if(found != null) return found;
        }
        throw new IllegalStateException("no buildings");
    }

    static String renderers() throws Exception{
        Core.assets = new AssetManager(Vars.tree);
        Shaders.init();
        // Its texture is loaded by now, in a game.
        set2(Shaders.space, Shaders.SpaceShader.class, "texture", new VectorsView.Tex("space", 64, 64));
        renderer = Vars.renderer;
        // The content's layers were made before there were shaders.
        for(Field f : CacheLayer.class.getDeclaredFields()){
            if(Modifier.isStatic(f.getModifiers()) && f.get(null) instanceof CacheLayer.ShaderLayer layer) layer.shader = (Shader)Shaders.class.getField(f.getName()).get(null);
        }
        atlas();
        // As the launcher does.
        Draw.scl = 1f / Core.atlas.find("scale_marker").width;
        set(renderer, "effectBuffer", new FrameBuffer());
        set(renderer, "minimap", unsafe(Mini.class));
        Vars.fogControl = (FogControl)unsafe(FogControl.class);
        Vars.control = (Control)unsafe(Control.class);
        Vars.control.input = (InputHandler)unsafe(Input.class);
        Player player = Player.create();
        Vars.player = player;
        Core.scene = (arc.scene.Scene)unsafe(Keyboard.class);
        blocks = new BlockRenderer();
        // Else the first layer cached is grown, and which that is follows the layers' addresses in memory.
        FloorRenderer.growSprites = false;
        floor = blocks.floor;
        set(renderer, "blocks", blocks);
        blocks.cracks = new TextureRegion[BlockRenderer.maxCrackSize][BlockRenderer.crackRegions];
        for(int size = 1; size <= BlockRenderer.maxCrackSize; size++) for(int i = 0; i < BlockRenderer.crackRegions; i++){
            blocks.cracks[size - 1][i] = Core.atlas.find("cracks-" + size + "-" + i);
        }
        for(Block block : Vars.content.blocks()){
            block.loadIcon();
            block.load();
        }
        adjust();
        renderer.drawStatus = true;
        Vars.state.rules.lighting = true;

        int[][] sizes = {{45, 38}, {30, 30}, {64, 20}, {33, 61}, {64, 38}};
        StringJoiner filters = new StringJoiner(", ", "[", "]");
        StringJoiner worlds = new StringJoiner(",\n", "[\n", "\n]");
        for(int w = 0; w < sizes.length; w++){
            int width = sizes[w][0], height = sizes[w][1];
            Groups.clear();
            told.clear();
            Rules rules = Vars.state.rules;
            rules.fog = w == 1;
            rules.staticFog = false;
            fogX = 14;
            fog(width, height);
            rules.limitMapArea = w == 2;
            rules.limitX = 6;
            rules.limitY = 3;
            rules.limitWidth = 40;
            rules.limitHeight = 14;
            set(player, "team", Team.sharded);
            Vars.world.resize(width, height);
            Vars.world.beginMapLoad();
            Vars.world.tiles.fill();
            int[] seeds = new int[12 * 3];
            for(int i = 0; i < 12; i++){
                seeds[i * 3] = rand.random(0, width);
                seeds[i * 3 + 1] = rand.random(0, height);
                seeds[i * 3 + 2] = i % floors[w].length;
            }
            // Each tile: the floor of the nearest seed, an overlay and a wall, by their places in the lists, or -1.
            StringJoiner cells = new StringJoiner(", ", "[", "]");
            for(int x = 0; x < width; x++) for(int y = 0; y < height; y++){
                int best = 0;
                float nearest = Float.MAX_VALUE;
                for(int i = 0; i < 12; i++){
                    float dst = Mathf.dst2(x, y, seeds[i * 3], seeds[i * 3 + 1]);
                    if(dst < nearest){
                        nearest = dst;
                        best = seeds[i * 3 + 2];
                    }
                }
                // The last is only here and there, under no shape of the map.
                if(rand.chance(0.02)) best = floors[w].length - 1;
                boolean rock = w == 4 ? x >= 8 && y >= 18 : Mathf.dst2(x, y, width / 3f, height / 2f) < 130f;
                int overlay = rand.chance(0.12) ? rand.random(overlays.length - 1) : -1, wall = rock ? rand.chance(w == 4 ? 0.99 : 0.96) ? (x > width / 3 ? 0 : 1) : w == 4 ? walls.length - 1 : -1 : rand.chance(0.05) ? rand.random(2, walls.length - 1) : -1;
                Tile tile = Vars.world.tile(x, y);
                tile.setFloor(block(floors[w][best]).asFloor());
                if(overlay != -1 && tile.floor().supportsOverlay) tile.setOverlay(block(overlays[overlay]));
                if(wall != -1) tile.setBlock(block(walls[wall]));
                cells.add("" + (best + 10 * (overlay + 1) + 100 * (wall + 1)));
            }
            StringJoiner puts = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < (w == 4 ? 80 : 30); i++){
                int x = rand.random(2, width - 3), y = rand.random(2, height - 3);
                if(!free(x, y, 2) || Vars.world.tile(x, y).block() != Blocks.air) continue;
                puts.add(put(x, y, block(buildings[i % buildings.length]), team(), rand.random(0, 3)));
                Vars.world.build(x, y).id = ++id;
            }
            events.clear();
            minimap.clear();
            lists.clear();
            Time.delta = 1f;
            Arrays.fill(((Noted)Core.batch).noted, 0f);
            Draw.reset();
            Draw.z(0f);
            Vars.world.endMapLoad();
            StringBuilder out = new StringBuilder("{\"width\": " + width + ", \"height\": " + height + ", \"fog\": " + rules.fog + ", \"limit\": " + rules.limitMapArea
                + ",\n\"floors\": " + json(floors[w]) + ", \"cells\": " + cells + ",\n\"puts\": " + puts + ",\n\"loaded\": " + take(events) + ",\n\"frames\": [\n");
            for(String name : new String[]{"shadows", "dark"}) filters.add("\"" + buffer(name).getTexture().getMinFilter() + "\"").add("\"" + buffer(name).getTexture().getMagFilter() + "\"");
            Vars.headless = false;
            for(int f = 0; f < (w == 4 ? 24 : 20); f++){
                StringJoiner edits = new StringJoiner(", ", "[", "]"), linked = new StringJoiner(", ", "[", "]");
                Draw.reset();
                Draw.z(0f);
                boolean scripted = w == 4 && f <= 10;
                if(scripted) script(f, width, height, edits);
                else if(f > 0) for(int i = rand.random(0, 5); i > 0; i--) edits.add(edit(width, height, floors[w]));
                // The end of the limits, which is only then one.
                if(w == 2 && f >= 8 && f <= 9) edits.add(newGame(f == 8));
                // A link from a node to a building near it.
                if(f % 4 == 1){
                    Seq<Building> all = new Seq<>();
                    for(Tile tile : Vars.world.tiles) if(tile.build != null && tile.isCenter()) all.add(tile.build);
                    for(Building node : all){
                        if(!(node.block instanceof mindustry.world.blocks.power.PowerNode type)) continue;
                        for(Building other : all){
                            if(other == node || !type.overlaps(node.tile, other.tile) || other.power == null || other.team != node.team || node.power.links.contains(other.pos())) continue;
                            node.configureAny(other.pos());
                            linked.add("[" + node.tile.x + ", " + node.tile.y + ", " + other.pos() + "]");
                        }
                    }
                }
                // The camera stays, goes elsewhere, or moves in one way alone.
                float cx = rand.random(0f, width * 8f), cy = rand.random(0f, height * 8f), cw = rand.random(80f, 420f), ch = rand.random(80f, 300f);
                switch(f == 0 ? 0 : rand.random(0, 9)){
                    case 0, 1, 2 -> {
                        Core.camera.position.set(cx, cy);
                        Core.camera.resize(cw, ch);
                    }
                    case 3 -> Core.camera.position.x = cx;
                    case 4 -> Core.camera.position.y = cy;
                    case 5 -> Core.camera.width = cw;
                    case 6 -> Core.camera.height = ch;
                }
                if(scripted){
                    Core.camera.position.set(f == 10 ? 100f : 256f, 152f);
                    Core.camera.resize(f == 10 ? 100f : 520f, 310f);
                }
                Core.camera.update();
                Time.delta = rand.random(0.5f, 2f);
                Time.time = rand.random(0f, 2000f);
                Time.globalTime = rand.random(0f, 2000f);
                renderer.animateWater = rand.chance(0.6) || scripted;
                renderer.drawLight = rand.chance(0.8);
                renderer.effectBuffer.resize(rand.random(100, 200), 90);
                boolean paused = rand.chance(0.3);
                Vars.state.set(paused ? GameState.State.paused : GameState.State.playing);
                Input.doing = rand.random(0, 4);
                boolean process = !rand.chance(0.2), bare = rand.chance(0.15), late = rand.chance(0.5);
                Vars.state.rules.lighting = !rand.chance(0.2) || scripted;
                renderer.drawStatus = !rand.chance(0.2);
                Lod.l2 = !rand.chance(0.2);
                Core.settings.put("destroyedblocks", f % 2 == 1);
                if(f == 2) for(int i = 0; i < 5; i++){
                    Block block = block(i == 4 ? "conveyor" : buildings[i * 2]);
                    int x = rand.random(2, width - 3), y = rand.random(2, height - 3), rotation = rand.random(0, 3);
                    Team.sharded.data().plans.addLast(new BlockPlan(x, y, (short)rotation, block, null));
                    edits.add("[\"plan\", " + x + ", " + y + ", \"" + block.name + "\", " + rotation + "]");
                }
                int under = rand.chance(0.4) ? rand.random(1, 3) : 0;
                out.append(f == 0 ? "" : ",\n").append("{\"edits\": ").append(edits).append(", \"links\": ").append(linked);
                out.append(", \"camera\": [").append(full(Core.camera.position.x)).append(", ").append(full(Core.camera.position.y)).append(", ").append(full(Core.camera.width)).append(", ").append(full(Core.camera.height)).append("]");
                out.append(", \"delta\": ").append(full(Time.delta)).append(", \"now\": ").append(full(Time.time)).append(", \"globalNow\": ").append(full(Time.globalTime));
                out.append(", \"water\": ").append(renderer.animateWater).append(", \"light\": ").append(renderer.drawLight).append(", \"paused\": ").append(paused).append(", \"doing\": ").append(Input.doing);
                out.append(", \"process\": ").append(process).append(", \"bare\": ").append(bare).append(", \"late\": ").append(late);
                out.append(", \"lighting\": ").append(Vars.state.rules.lighting).append(", \"status\": ").append(renderer.drawStatus).append(", \"near\": ").append(Lod.l2);
                out.append(", \"effect\": ").append(renderer.effectBuffer.getWidth()).append(", \"under\": ").append(under);

                Mathf.rand.setSeed(f);
                Draw.reset();
                Draw.z(0f);
                Draw.proj(Core.camera);
                for(int i = 0; i < under; i++){
                    float x = Core.camera.position.x + i * 20f;
                    floor.drawUnderwater(() -> Draw.rect("router", x, Core.camera.position.y));
                }
                blocks.checkChanges();
                floor.drawFloor(process, bare);
                blocks.processBlocks();
                floor.beginDraw();
                floor.drawLayer(CacheLayer.walls, late);
                blocks.drawDarkness();
                blocks.drawShadows();
                blocks.drawBlocks();
                events.add("[\"lights\"]");
                noteLights();

                StringJoiner vents = new StringJoiner(", ", "[", "]");
                Seq<Floor.UpdateRenderState> states = (Seq<Floor.UpdateRenderState>)read(blocks, BlockRenderer.class, "updateFloors");
                for(var state : states) vents.add("[" + state.tile.x + ", " + state.tile.y + ", " + full(state.data) + "]");
                // Every tile's data, which is how dark a wall is, summed.
                int data = 0;
                for(Tile tile : Vars.world.tiles) data += (tile.data & 0xff) * (tile.pos() % 97 + 1);
                out.append(", \"data\": ").append(data);
                out.append(",\n\"minimap\": ").append(take(minimap)).append(", \"vents\": ").append(vents);
                out.append(",\n\"drawn\": ").append(take(events)).append(",\n\"lists\": ").append(take(lists)).append("}");
                Groups.effect.clear();
            }
            Vars.headless = true;
            Team.sharded.data().plans.clear();
            worlds.add(out + "]}");
        }
        Vars.state.set(GameState.State.menu);
        Vars.state.rules.fog = Vars.state.rules.limitMapArea = false;
        Lod.l2 = true;
        Core.scene = null;
        Vars.player = null;
        Vars.fogControl = null;
        Vars.control = null;
        Core.settings.put("destroyedblocks", false);
        Time.delta = 1f;
        Blending under = (Blending)read(floor, FloorRenderer.class, "underwaterBlend");
        String blend = "[" + under.src + ", " + under.dst + ", " + under.srcAlpha + ", " + under.dstAlpha + "]";
        return "{\"blend\": " + blend + ", \"filters\": " + filters + ", \"names\": " + json(names.toArray(String.class)) + ",\n\"walls\": " + json(walls) + ", \"overlays\": " + json(overlays) + ",\n\"worlds\": " + worlds + "}\n";
    }

    /** The lights added, drawn plainly, as VectorsView.lights does. */
    static void noteLights() throws Exception{
        Seq<Runnable> all = (Seq<Runnable>)read(lights, LightRenderer.class, "lights");
        float color = Draw.getColorPacked();
        for(Runnable run : all) run.run();
        Seq<?> circles = (Seq<?>)read(lights, LightRenderer.class, "circles");
        int count = (int)read(lights, LightRenderer.class, "circleIndex");
        for(int i = 0; i < count; i++){
            Object c = circles.get(i);
            Draw.color((float)read(c, c.getClass(), "color"));
            float radius = (float)read(c, c.getClass(), "radius");
            Draw.rect(Core.atlas.find("circle-shadow"), (float)read(c, c.getClass(), "x"), (float)read(c, c.getClass(), "y"), radius * 2f, radius * 2f);
        }
        Draw.color(color);
        all.clear();
        set(lights, "circleIndex", 0);
    }

    static void set2(Object object, Class<?> type, String name, Object value) throws Exception{
        field(type, name).set(object, value);
    }

    static String json(String[] list){
        return "[\"" + String.join("\", \"", list) + "\"]";
    }

    // FogRenderer.

    /** Which tiles were discovered, by a rule both sides know: derelict has none. */
    static void discovered(int width, int height, int seed) throws Exception{
        fog(width, height);
        Object all = read(Vars.fogControl, FogControl.class, "fog");
        for(Team team : new Team[]{Team.sharded, Team.crux}){
            // fog() gives every team the same one.
            Object data = fogData();
            Bits bits = (Bits)read(data, data.getClass(), "staticData");
            for(int i = 0; i < width * height; i++) if((i * 7 + seed + team.id * 3) % 11 < 3) bits.set(i);
            java.lang.reflect.Array.set(all, team.id, data);
        }
        java.lang.reflect.Array.set(all, Team.derelict.id, null);
    }

    static String fogRenderer() throws Exception{
        Rand rand = new Rand(77);
        Vars.fogControl = (FogControl)unsafe(FogControl.class);
        Vars.player = Player.create();
        FogRenderer fog = new FogRenderer();
        buffers.put("static", (FrameBuffer)read(fog, FogRenderer.class, "staticFog"));
        buffers.put("dynamic", (FrameBuffer)read(fog, FogRenderer.class, "dynamicFog"));
        Rules rules = Vars.state.rules;
        String[] names = {"radar", "duo", "core-shard", "router", "ripple", "copper-wall", "lancer"};
        UnitType[] types = {UnitTypes.dagger, UnitTypes.flare, UnitTypes.fortress};
        int[][] sizes = {{30, 24}, {30, 24}, {17, 40}, {50, 21}};
        StringJoiner worlds = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int w = 0; w < sizes.length; w++){
            int width = sizes[w][0], height = sizes[w][1];
            Groups.clear();
            // Without them the unmoved world before this one would not be left.
            rules.fog = false;
            Vars.world.resize(width, height);
            Vars.world.beginMapLoad();
            Vars.world.tiles.fill();
            for(Tile tile : Vars.world.tiles) tile.setFloor(block("stone").asFloor());
            for(var data : Vars.state.teams.getActive()) data.units.clear();
            Vars.world.endMapLoad();
            StringJoiner puts = new StringJoiner(", ", "[", "]"), units = new StringJoiner(", ", "[", "]"), frames = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 0; i < 14; i++){
                int x = rand.random(3, width - 4), y = rand.random(3, height - 4);
                if(!free(x, y, 3) || Vars.world.tile(x, y).block() != Blocks.air) continue;
                puts.add(put(x, y, block(names[i % names.length]), i % 3 == 2 ? Team.crux : Team.sharded, 0));
            }
            for(int i = 0; i < 7; i++){
                UnitType type = types[i % types.length];
                Unit unit = type.create(i % 3 == 1 ? Team.crux : Team.sharded);
                unit.set(rand.random(0f, width * 8f), rand.random(0f, height * 8f));
                unit.team.data().units.add(unit);
                units.add("[\"" + type.name + "\", " + unit.team.id + ", " + full(unit.x) + ", " + full(unit.y) + "]");
            }
            rules.staticFog = w != 1;
            Arrays.fill(((Noted)Core.batch).noted, 0f);
            for(int f = 0; f < 10; f++){
                // The world before this one was as large, and none has seen anything new.
                Team team = f == 6 ? Team.derelict : f == 3 || f == 4 ? Team.crux : Team.sharded;
                set(Vars.player, "team", team);
                discovered(width, height, f);
                if(f == 5) rules.staticFog = !rules.staticFog;
                if(f == 7) rules.staticFog = w != 1;
                float alpha = f == 0 ? Float.NaN : f % 2 == 0 ? 0.25f : 0.75f;
                rules.dynamicColor.set(0.1f, 0.2f, 0.3f, 1f).a = alpha;
                rules.staticColor.set(0.3f, 0f, 0.1f, 0.5f);
                Core.camera.position.set(rand.random(0f, width * 8f), rand.random(0f, height * 8f));
                Core.camera.resize(rand.random(60f, 300f), rand.random(60f, 200f));
                Core.camera.update();
                StringJoiner told = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < (f % 3 == 2 || f == 9 && w % 2 == 0 ? 0 : 4); i++){
                    // Some at a building of an even size, some at the edge or off it.
                    Building at = i < 2 ? Groups.build.find(b -> b.block.size == 2) : null;
                    int x = at != null ? at.tile.x + i : rand.random(0, width + 2), y = at != null ? at.tile.y : rand.random(0, height + 2), radius = rand.random(1, 30);
                    fog.handleEvent(FogEvent.get(x, y, radius, team.id));
                    told.add("" + x).add("" + y).add("" + radius);
                }
                // Another size without another world.
                if(f == 9) Vars.world.tiles = new Tiles(width + 3, height + 2);
                events.clear();
                Draw.reset();
                Draw.z(0f);
                Draw.color(0.5f, 0.25f, 1f, 0.5f);
                Draw.proj(Core.camera);
                fog.drawFog();
                frames.add("{\"team\": " + team.id + ", \"static\": " + rules.staticFog + ", \"alpha\": " + (Float.isNaN(alpha) ? "\"NaN\"" : full(alpha)) + ", \"camera\": [" + full(Core.camera.position.x) + ", " + full(Core.camera.position.y) + ", "
                    + full(Core.camera.width) + ", " + full(Core.camera.height) + "], \"events\": " + told + ",\n\"filters\": [\"" + fog.getStaticTexture().getMagFilter() + "\", \"" + fog.getDynamicTexture().getMagFilter() + "\"], \"drawn\": " + take(events) + "}");
            }
            worlds.add("{\"width\": " + width + ", \"height\": " + height + ", \"puts\": " + puts + ", \"units\": " + units + ",\n\"frames\": " + frames + "}");
        }
        for(var data : Vars.state.teams.getActive()) data.units.clear();
        Groups.clear();
        buffers.clear();
        rules.staticFog = false;
        Vars.player = null;
        Vars.fogControl = null;
        return worlds.toString();
    }

    // EnvRenderers.

    /** Assets that are there once they are asked for. */
    public static class Assets extends AssetManager{
        final Seq<String> asked = new Seq<>();
        final ObjectMap<String, Texture> textures = new ObjectMap<>();
        final Seq<Runnable> loaded = new Seq<>();

        Assets(){
            super(Vars.tree);
        }

        @Override
        public synchronized <T> AssetDescriptor<T> load(String name, Class<T> type, AssetLoaderParameters<T> parameters){
            var p = (arc.assets.loaders.TextureLoader.TextureParameter)(Object)parameters;
            asked.add("[\"" + name + "\"" + (p == null ? "" : ", \"" + p.minFilter + "\", \"" + p.magFilter + "\", \"" + p.wrapU + "\", \"" + p.wrapV + "\", " + p.genMipMaps) + "]");
            int size = name.equals("sprites/rays.png") ? 512 : 128;
            Texture texture = new VectorsView.Tex(name, size, size);
            textures.put(name, texture);
            AssetDescriptor<T> descriptor = new AssetDescriptor<>(name, type, parameters);
            loaded.add(() -> descriptor.loaded.get((T)texture));
            return descriptor;
        }

        @Override
        public synchronized <T> AssetDescriptor<T> load(String name, Class<T> type){
            return load(name, type, null);
        }

        @Override
        public synchronized <T> T get(String name, Class<T> type){
            return (T)textures.get(name);
        }
    }

    static String envRenderers() throws Exception{
        Rand rand = new Rand(78);
        Assets assets = new Assets();
        AssetManager before = Core.assets;
        Core.assets = assets;
        set(renderer, "envRenderers", new Seq<>());
        // What drifting particles ask: how much of the world the screen can show.
        renderer.minZoomInGame = 0.5f;
        Vars.control = (Control)unsafe(Control.class);
        Vars.control.input = (InputHandler)unsafe(Input.class);
        EnvRenderers.init();
        StringJoiner filters = new StringJoiner(", ", "[", "]"), frames = new StringJoiner(",\n", "[\n", "\n]"), masks = new StringJoiner(", ", "[", "]");
        for(Runnable run : assets.loaded) run.run();
        for(String name : new String[]{"sprites/rays.png", "sprites/distortAlpha.png"}) filters.add("\"" + assets.textures.get(name).getMagFilter() + "\"");
        for(var env : renderer.envRenderers) masks.add("" + env.env);
        for(int f = 0; f < 16; f++){
            int width = rand.random(30, 200), height = rand.random(30, 200);
            Vars.world.tiles = new Tiles(width, height);
            Time.time = f == 0 ? 0f : rand.random(0f, f < 10 ? 5000f : 900000f);
            Vars.state.rules.fog = f % 2 == 1;
            Core.camera.position.set(rand.random(0f, width * 8f), rand.random(-200f, height * 8f));
            Core.camera.resize(rand.random(100f, 700f), rand.random(100f, 500f));
            Core.camera.update();
            StringJoiner drawn = new StringJoiner(",\n", "[", "]");
            for(var env : renderer.envRenderers){
                events.clear();
                Arrays.fill(((Noted)Core.batch).noted, 0f);
                Draw.reset();
                Draw.blend();
                Draw.z(0f);
                Draw.proj(Core.camera);
                env.renderer.run();
                // How it leaves the batch.
                Fill.rect(10f, 20f, 30f, 40f);
                drawn.add(take(events));
            }
            frames.add("{\"width\": " + width + ", \"height\": " + height + ", \"time\": " + full(Time.time) + ", \"fog\": " + Vars.state.rules.fog + ", \"camera\": [" + full(Core.camera.position.x) + ", " + full(Core.camera.position.y) + ", "
                + full(Core.camera.width) + ", " + full(Core.camera.height) + "], \"drawn\": " + drawn + "}");
        }
        Core.assets = before;
        String minScale = full(renderer.minScale());
        Vars.control = null;
        return "{\"minScale\": " + minScale + ", \"asked\": [" + assets.asked.toString(", ") + "], \"filters\": " + filters + ", \"masks\": " + masks + ", \"frames\": " + frames + "}\n";
    }

    // ParticleRenderer.

    static String particles() throws Exception{
        StringJoiner runs = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int run = 0; run < 3; run++){
            // The last has more particles than fit in a frame, and then more than fit at all.
            Rand rand = new Rand(90 + run);
            ParticleRenderer particles = new ParticleRenderer();
            StringJoiner frames = new StringJoiner(",\n", "[\n", "\n]");
            for(int f = 0; f < (run == 2 ? 9 : 40); f++){
                Core.camera.position.set(rand.random(0f, 400f), rand.random(0f, 400f));
                Core.camera.resize(rand.random(100f, 300f), rand.random(100f, 300f));
                Core.camera.update();
                Time.delta = run == 1 ? rand.random(0f, 30f) : 1f;
                Vars.state.set(f % 9 == 7 ? GameState.State.paused : GameState.State.playing);
                for(int i = 0; i < (run == 2 ? 26000 : f % 5); i++){
                    float x = Core.camera.position.x + rand.range(run == 2 ? 100f : 240f), y = Core.camera.position.y + rand.range(run == 2 ? 100f : 240f);
                    particles.add(x, y, run == 0 ? rand.random(1, 40) : rand.random(1f, run == 2 ? 200f : 40f), rand.range(3f), rand.range(3f), rand.random(0f, 20f), rand.random(0f, 20f), Tmp.c1.rgba8888(rand.nextInt()).toFloatBits());
                }
                dots = -1;
                particles.updateAndRender();
                java.util.concurrent.Future<?> task = (java.util.concurrent.Future<?>)read(particles, ParticleRenderer.class, "asyncTask");
                if(task != null) task.get();
                FloatBuffer from = ((Mesh)read(particles, ParticleRenderer.class, "mesh")).getVerticesBuffer();
                StringJoiner some = new StringJoiner(", ", "[", "]");
                int size = dots * 4, sum = 0;
                for(int i = 0; i < size; i++) sum = sum * 31 + Float.floatToRawIntBits(from.get(i));
                for(int i = 0; i < Math.min(size, 24); i++) some.add(bits(from.get(i)));
                frames.add("[" + particles.count() + ", " + dots + ", " + Integer.toUnsignedString(sum) + ", " + full(uniform) + ", " + some + "]");
            }
            runs.add(frames.toString());
        }
        return runs.toString();
    }

    // OverlayRenderer.

    /** The player's hands, and what is under the mouse, which says where it is in the world: all as a frame wants it. */
    public static class Hands extends InputHandler{
        static Unit unit;
        static Building building;
        static boolean placing, schematic, dropping, canDrop, canDeposit;
        static float mouseX, mouseY;

        static void told(String what){
            events.add("[\"told\", \"" + what + "\"]");
        }

        @Override public void useSchematic(Schematic schem, boolean checkHidden){}
        @Override public Unit selectedUnit(){ return unit; }
        @Override public Building selectedControlBuild(){ return building; }
        @Override public boolean isPlacing(){ return placing; }
        @Override public boolean isUsingSchematic(){ return schematic; }
        @Override public boolean isDroppingItem(){ return dropping; }
        @Override public boolean canDropItem(){ return canDrop; }
        @Override public boolean canDepositItem(Building build){ return canDeposit; }
        @Override public float getMouseX(){ return mouseX; }
        @Override public float getMouseY(){ return mouseY; }
        @Override public void drawOtherBuildPlans(){ told("drawOtherBuildPlans"); }
        @Override public void drawBuildPlans(){ told("drawBuildPlans"); }
        @Override public void drawBottom(){ told("drawBottom"); }
        @Override public void drawTop(){ told("drawTop"); }
        @Override public void drawUnitSelection(){ told("drawUnitSelection"); }
        @Override public void drawOverSelect(){ told("drawOverSelect"); }
        @Override public void drawArrow(Block block, int x, int y, int rotation, boolean valid){ told("drawArrow " + block.name + " " + x + " " + y + " " + rotation + " " + valid); }
    }

    public static class Config extends mindustry.ui.fragments.BlockConfigFragment{
        static Building at;
        @Override public boolean isShown(){ return at != null; }
        @Override public Building getSelected(){ return at; }
    }

    public static class Hover extends mindustry.ui.fragments.PlacementFragment{
        static mindustry.ui.Displayable over;
        @Override public mindustry.ui.Displayable hover(){ return over; }
    }

    public static class Mouse extends arc.scene.Scene{
        static boolean over;
        @Override public boolean hasMouse(){ return over; }
    }

    /** A container that says what it would write, or draw with an icon, since there are no fonts. */
    public static class Told extends mindustry.world.blocks.storage.StorageBlock{
        public Told(String name){
            super(name);
            size = 2;
            health = 200;
            itemCapacity = 300;
            configurable = true;
        }

        @Override
        public float drawPlaceText(String text, int x, int y, boolean valid){
            Hands.told("drawPlaceText " + text + " " + x + " " + y + " " + valid);
            return 0f;
        }

        public class ToldBuild extends StorageBuild{
            @Override public void drawDisabled(){ Hands.told("drawDisabled"); }
        }
    }

    static String at(Building build){
        return build == null ? "[]" : "[" + build.tile.x + ", " + build.tile.y + "]";
    }

    static String overlays() throws Exception{
        Rand rand = new Rand(79);
        arc.Input input = Core.input;
        boolean[] keys = {false, false};
        Core.input = new arc.mock.MockInput(){
            @Override public boolean keyDown(arc.input.KeyBind key){ return key == Binding.control ? keys[0] : key == Binding.rotatePlaced && keys[1]; }
            @Override public Vec2 mouseWorld(float x, float y){ return new Vec2(x, y); }
        };
        Core.scene = (arc.scene.Scene)unsafe(Mouse.class);
        Vars.control = (Control)unsafe(Control.class);
        Hands hands = (Hands)unsafe(Hands.class);
        set2(hands, InputHandler.class, "config", unsafe(Config.class));
        Vars.control.input = hands;
        Vars.ui = (UI)unsafe(UI.class);
        Vars.ui.hudfrag = (mindustry.ui.fragments.HudFragment)unsafe(mindustry.ui.fragments.HudFragment.class);
        Vars.ui.hudfrag.blockfrag = (Hover)unsafe(Hover.class);
        Told told = new Told("told");
        told.init();
        Rules rules = Vars.state.rules;
        rules.fog = rules.staticFog = false;
        rules.spawns = Seq.with(new SpawnGroup(UnitTypes.dagger));
        OverlayRenderer overlay = new OverlayRenderer();
        Seq<Tile> spawns = (Seq<Tile>)read(Vars.spawner, mindustry.ai.WaveSpawner.class, "spawns");
        Team[] teams = {Team.sharded, Team.crux, Team.malis, Team.derelict};
        String[] names = {"told", "told", "duo", "conveyor", "copper-wall", "told", "micro-processor", "world-processor"};
        String[] types = {"alpha", "dagger", "flare", "fortress", "dagger", "nova", "flare", "mono"};
        for(String name : new String[]{"duo", "conveyor"}) block(name).fullIcon = Core.atlas.find(name);
        Items.copper.fullIcon = Core.atlas.find("item-copper");
        Items.lead.fullIcon = Core.atlas.find("item-lead");
        StringJoiner worlds = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int w = 0; w < 3; w++){
            int width = 40 + w * 10, height = 50 - w * 8;
            Groups.clear();
            rules.fog = false;
            Vars.player = Player.create();
            Vars.state.teams = new Teams();
            Vars.world.resize(width, height);
            Vars.world.beginMapLoad();
            Vars.world.tiles.fill();
            for(Tile tile : Vars.world.tiles) tile.setFloor(block("stone").asFloor());
            Vars.world.endMapLoad();
            StringJoiner puts = new StringJoiner(", ", "[", "]"), units = new StringJoiner(", ", "[", "]"), others = new StringJoiner(", ", "[", "]"), from = new StringJoiner(", ", "[", "]"), frames = new StringJoiner(",\n", "[\n", "\n]");
            Seq<Building> builds = new Seq<>();
            for(int i = 0; i < 34; i++){
                boolean core = i < 6;
                int x = rand.random(3, width - 4), y = rand.random(3, height - 4);
                if(!free(x, y, 3)) continue;
                Block block = core ? block("core-shard") : names[i % 8].equals("told") ? told : block(names[i % 8]);
                Team team = core ? teams[i % (w == 0 ? 2 : 3)] : i % 8 >= 6 ? Team.crux : i % 5 == 4 ? teams[rand.random(1, 3)] : Team.sharded;
                puts.add(put(x, y, block, team, rand.random(0, 3)));
                builds.add(Vars.world.build(x, y));
            }
            spawns.clear();
            for(int i = 0; i < 3; i++){
                Tile tile = Vars.world.tile(rand.random(0, width - 1), rand.random(0, height - 1));
                spawns.add(tile);
                from.add("[" + tile.x + ", " + tile.y + "]");
            }
            Player player = Vars.player;
            Groups.player.add(player);
            Seq<Player> all = Seq.with(player);
            for(int i = 0; i < 4; i++){
                Player other = Player.create();
                set(other, "team", i == 3 ? Team.crux : Team.sharded);
                other.x = rand.random(0f, width * 8f);
                other.y = rand.random(0f, height * 8f);
                Groups.player.add(other);
                all.add(other);
                others.add("[" + other.team().id + ", " + full(other.x) + ", " + full(other.y) + "]");
            }
            Seq<Unit> made = new Seq<>();
            Seq<Building> logic = builds.select(b -> b instanceof mindustry.world.blocks.logic.LogicBlock.LogicBuild);
            for(int i = 0; i < types.length * 2; i++){
                Unit unit = Vars.content.unit(types[i % types.length]).create(i == 0 || i % 3 == 1 ? Team.sharded : teams[rand.random(1, 3)]);
                unit.set(rand.random(0f, width * 8f), rand.random(0f, height * 8f));
                unit.add();
                // What a processor controls, some of them close to it.
                Building by = i % 4 == 3 && logic.any() ? logic.get(i / 4 % logic.size) : null;
                if(by != null){
                    mindustry.ai.types.LogicAI ai = new mindustry.ai.types.LogicAI();
                    if(i != 7) ai.controller = by;
                    unit.controller(ai);
                    if(i % 8 == 3) unit.set(by.x + 3f, by.y - 2f);
                }
                made.add(unit);
                units.add("[\"" + unit.type.name + "\", " + unit.team.id + ", " + full(unit.x) + ", " + full(unit.y) + ", " + (by == null ? "[]" : i == 7 ? "[-1, -1]" : at(by)) + "]");
            }
            // What the player is: a builder in two of the worlds.
            Unit own = made.get(w == 1 ? 1 : 0);
            set(player, "unit", own);
            own.controller(player);
            for(Team team : teams) rules.teams.get(team).protectCores = false;
            Arrays.fill(((Noted)Core.batch).noted, 0f);
            for(int f = 0; f < 36; f++){
                StringBuilder out = new StringBuilder("{");
                boolean dead = f % 11 == 5;
                set(player, "unit", dead ? null : own);
                Team team = f % 9 == 8 ? Team.crux : f % 13 == 12 ? Team.malis : Team.sharded;
                set(player, "team", team);
                player.x = rand.random(0f, width * 8f);
                player.y = rand.random(0f, height * 8f);
                Time.time = rand.random(0f, 20000f);
                Time.delta = rand.random(0.5f, 6f);
                Core.camera.position.set(rand.chance(0.7) ? player.x : rand.random(0f, width * 8f), rand.chance(0.7) ? player.y : rand.random(0f, height * 8f));
                Core.camera.resize(rand.random(80f, 400f), rand.random(80f, 300f));
                Core.camera.update();
                out.append("\"dead\": ").append(dead).append(", \"team\": ").append(team.id).append(", \"at\": [").append(full(player.x)).append(", ").append(full(player.y)).append("]");
                out.append(", \"time\": ").append(full(Time.time)).append(", \"delta\": ").append(full(Time.delta));
                out.append(", \"camera\": [").append(full(Core.camera.position.x)).append(", ").append(full(Core.camera.position.y)).append(", ").append(full(Core.camera.width)).append(", ").append(full(Core.camera.height)).append("]");

                boolean[] flags = new boolean[20];
                for(int i = 0; i < flags.length; i++) flags[i] = rand.chance(i == 0 || i == 2 || i >= 16 ? 0.75 : i == 6 || i == 7 ? 0.25 : 0.5);
                Vars.ui.hudfrag.shown = flags[0];
                Core.settings.put("playerindicators", flags[1]);
                Core.settings.put("indicators", flags[2]);
                rules.fog = false;
                rules.possessionAllowed = f % 10 != 9;
                keys[0] = f / 4 % 2 == 0;
                keys[1] = flags[3];
                Hands.placing = f / 5 % 2 == 1 && flags[4];
                Hands.schematic = f / 5 % 2 == 1 && flags[5];
                Mouse.over = flags[6];
                hands.block = flags[7] ? told : null;
                rules.editor = flags[8];
                rules.waves = flags[9];
                Hands.dropping = flags[11];
                renderer.showOtherBuildPlans = flags[12];
                rules.polygonCoreProtection = flags[13];
                Hands.canDrop = flags[16];
                Hands.canDeposit = flags[17];
                out.append(", \"flags\": ").append(Arrays.toString(flags));
                out.append(", \"fog\": ").append(f % 7 == 6).append(", \"possession\": ").append(rules.possessionAllowed).append(", \"control\": ").append(keys[0]);
                out.append(", \"placing\": ").append(Hands.placing).append(", \"schematic\": ").append(Hands.schematic);
                rules.dropZoneRadius = rand.random(8f, 24f);
                rules.enemyCoreBuildRadius = rand.random(6f, 24f);
                out.append(", \"zone\": ").append(full(rules.dropZoneRadius)).append(", \"radius\": ").append(full(rules.enemyCoreBuildRadius));
                StringJoiner protects = new StringJoiner(", ", "[", "]");
                for(Team t : teams){
                    rules.teams.get(t).protectCores = f > 2 && (f > 20 || rand.chance(0.6));
                    protects.add("" + rules.teams.get(t).protectCores);
                }
                out.append(", \"protects\": ").append(protects);

                // Another core, or word of one, at times.
                boolean changed = f % 6 == 3 && f > 3;
                String core = "[]";
                if(f == 15 || f == 27){
                    for(int i = 0; i < 40; i++){
                        int x = rand.random(3, width - 4), y = rand.random(3, height - 4);
                        if(!free(x, y, 3)) continue;
                        core = put(x, y, block("core-shard"), teams[f == 15 ? 3 : rand.random(0, 2)], 0);
                        break;
                    }
                }
                if(changed) Events.fire(new CoreChangeEvent((mindustry.world.blocks.storage.CoreBlock.CoreBuild)Vars.state.teams.active.first().cores.first()));
                out.append(", \"changed\": ").append(changed).append(", \"core\": ").append(core);

                // A processor goes, and what it controlled stays.
                String gone = "[]";
                if(f == 20 && logic.any()){
                    Building build = logic.first();
                    gone = at(build);
                    builds.remove(build);
                    build.tile.setBlock(Blocks.air);
                }
                out.append(", \"gone\": ").append(gone);

                // A unit, one the player has, a building, or what a turret is to be controlled as.
                int select = f % 5 == 4 ? 4 : rand.random(0, 4);
                Hands.unit = null;
                Hands.building = null;
                String selected = "[]";
                if(select == 1 || select == 2){
                    int index = select == 2 && w == 0 ? 0 : rand.random(0, made.size - 1);
                    Hands.unit = made.get(index);
                    selected = "[\"unit\", " + index + "]";
                }else if(select == 3){
                    Hands.building = builds.random(rand);
                    selected = "[\"build\", " + Hands.building.tile.x + ", " + Hands.building.tile.y + "]";
                }else if(select == 4){
                    Building turret = builds.find(b -> b.block == Blocks.duo);
                    if(turret != null){
                        Hands.unit = ((mindustry.world.blocks.ControlBlock)turret).unit();
                        selected = "[\"block\", " + turret.tile.x + ", " + turret.tile.y + "]";
                    }
                }
                out.append(", \"select\": ").append(selected);
                Config.at = rand.chance(0.3) ? builds.select(b -> b.block == told).random(rand) : null;
                out.append(", \"config\": ").append(at(Config.at));

                Building on = rand.chance(0.85) ? builds.random(rand) : null;
                // Some that the player can drop into.
                if(f % 4 == 1) on = builds.find(b -> b.block == told && b.team == team);
                if(f % 4 == 3) on = builds.find(b -> b.block == Blocks.conveyor && b.team == team);
                Hands.mouseX = on == null ? rand.random(-9f, width * 8f) : on.x + rand.range(3f);
                Hands.mouseY = on == null ? rand.random(-9f, height * 8f) : on.y + rand.range(3f);
                // What a turret or a processor draws of its own isn't this renderer's.
                Building under = Vars.world.buildWorld(Hands.mouseX, Hands.mouseY);
                if(under != null && (under.block == Blocks.duo || under instanceof mindustry.world.blocks.logic.LogicBlock.LogicBuild)){
                    under = null;
                    Hands.mouseX = Hands.mouseY = -50f;
                }
                // Only a container can say that it takes nothing.
                rules.onlyDepositCore = (flags[10] || f % 4 == 1) && (under == null || under.block == told);
                out.append(", \"onlyCore\": ").append(rules.onlyDepositCore);
                // Nor can another that it is disabled.
                for(Building b : builds) b.enabled = b.block != told || flags[14];
                if(f % 3 == 1) told.drawDisabled = flags[15];
                own.stack.item = flags[18] ? Items.copper : Items.lead;
                own.stack.amount = f % 5;
                if(f % 4 == 1) player.x = Hands.mouseX + rand.range(350f);
                if(f % 4 == 1) player.y = Hands.mouseY + rand.range(350f);
                out.append(", \"mouse\": [").append(full(Hands.mouseX)).append(", ").append(full(Hands.mouseY)).append("], \"drawDisabled\": ").append(told.drawDisabled).append(", \"amount\": ").append(own.stack.amount);
                out.append(", \"then\": [").append(full(player.x)).append(", ").append(full(player.y)).append("]");
                int over = rand.random(-2, made.size - 1);
                if(f % 3 == 0) over = 3 + 4 * rand.random(0, 3);
                Hover.over = over == -2 ? null : over == -1 ? builds.first() : made.get(over);
                out.append(", \"over\": ").append(over);

                rules.fog = f % 7 == 6;
                events.clear();
                Draw.reset();
                Draw.z(0f);
                Draw.proj(Core.camera);
                overlay.drawBottom();
                overlay.drawTop();
                // How it leaves the batch.
                Fill.rect(10f, 20f, 30f, 40f);
                Lines.line(0f, 0f, 9f, 9f);
                out.append(", \"drawn\": ").append(take(events));
                StringJoiner mixes = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < 6; i++){
                    if(i < 2) Draw.mixcol();
                    else Draw.mixcol(Tmp.c4.set(rand.random(1f), rand.random(1f), rand.random(1f)), i < 4 ? 0.5f : 1f);
                    String mix = bits(Draw.getMixColorPacked());
                    Unit of = i % 2 == 0 && Hands.unit != null ? Hands.unit : made.get(i);
                    overlay.checkApplySelection(of);
                    mixes.add("[" + (of instanceof BlockUnitc ? -1 : made.indexOf(of)) + ", " + mix + ", " + bits(Draw.getMixColorPacked()) + "]");
                }
                Draw.reset();
                frames.add(out + ", \"mixes\": " + mixes + "}");
            }
            worlds.add("{\"width\": " + width + ", \"height\": " + height + ", \"own\": " + (w == 1 ? 1 : 0) + ", \"puts\": " + puts + ", \"units\": " + units + ", \"players\": " + others + ", \"spawns\": " + from + ",\n\"frames\": " + frames + "}");
        }
        Groups.clear();
        Core.input = input;
        Core.scene = null;
        Vars.control = null;
        Vars.player = null;
        Vars.ui = null;
        Time.delta = 1f;
        return worlds.toString();
    }

    // MenuRenderer.

    /** The menu that is drawn, if one is, and the key of what its lists hold. */
    static MenuRenderer menu;
    static String menuKey;
    static boolean opening;

    /** Whether what is bound is one of the menu's two lists, as drew() asks. */
    static boolean drewMenu(int offset){
        if(menu == null) return false;
        SpriteCache sprites = ((CacheBatch)read(menu, MenuRenderer.class, "batch")).cache;
        if(vertices((Mesh)read(sprites, SpriteCache.class, "mesh")) != boundArray) return false;
        Seq<?> made = (Seq<?>)read(sprites, SpriteCache.class, "caches");
        for(int i = 0; i < made.size; i++){
            // In as many calls as it has runs of a texture: its first says it all. offset is in vertices.
            if((int)read(made.get(i), made.get(i).getClass(), "offset") / 5 != offset) continue;
            events.add("[\"list\", " + i + "]");
            list(menuKey + " " + i, sprites, made.get(i));
        }
        return true;
    }

    static String menus() throws Exception{
        Rand rand = new Rand(80);
        names.clear();
        nameIds.clear();
        lists.clear();
        StringJoiner runs = new StringJoiner(",\n", "[\n", "\n]");
        Rand before = Mathf.rand;
        Vars.player = Player.create();
        for(int run = 0; run < 10; run++){
            Vars.mobile = run % 4 == 3;
            // Ones that have heat, tendrils and tech among them.
            int seed = 40 + run * 7;
            Mathf.rand = new Rand(seed);
            events.clear();
            Draw.reset();
            Draw.blend();
            Draw.z(0f);
            menu = null;
            Arrays.fill(((Noted)Core.batch).noted, 0f);
            opening = true;
            MenuRenderer made = new MenuRenderer();
            opening = false;
            // How it leaves the batch.
            Fill.rect(10f, 20f, 30f, 40f);
            long next = Mathf.rand.nextInt();
            buffers.put("menu", (FrameBuffer)read(made, MenuRenderer.class, "shadows"));
            menu = made;
            menuKey = "menu " + run;
            // Its pixels are the walls, in the tiles' order: that is checked here, and their count written.
            int pixels = 0;
            Seq<String> solid = new Seq<>();
            for(Tile tile : Vars.world.tiles){
                if(tile.block() != Blocks.air) solid.add("[\"p\", " + VectorsView.f(tile.x) + ", " + VectorsView.f(tile.y) + ", " + bits(Color.black.toFloatBits()) + ", 0.0]");
            }
            StringJoiner opened = new StringJoiner(", ", "[", "]");
            for(String event : events){
                if(event.startsWith("[\"p\"")){
                    if(!event.equals(solid.get(pixels++))) throw new IllegalStateException(event + " " + solid.get(pixels - 1));
                }
                else opened.add(event);
            }
            if(pixels != solid.size) throw new IllegalStateException(pixels + " pixels");
            Tiles tiles = Vars.world.tiles;
            StringJoiner floors = new StringJoiner(", ", "[", "]"), walls = new StringJoiner(", ", "[", "]"), ores = new StringJoiner(", ", "[", "]");
            // Runs of one name, by count.
            for(int kind = 0; kind < 3; kind++){
                StringJoiner to = kind == 0 ? floors : kind == 1 ? walls : ores;
                String last = null;
                int count = 0;
                for(Tile tile : tiles){
                    String name = (kind == 0 ? tile.floor() : kind == 1 ? tile.block() : tile.overlay()).name;
                    if(last != null && !name.equals(last)){
                        to.add("" + nameId(last)).add("" + count);
                        count = 0;
                    }
                    last = name;
                    count++;
                }
                to.add("" + nameId(last)).add("" + count);
            }
            UnitType type = (UnitType)read(made, MenuRenderer.class, "flyerType");
            type.loadIcon();
            type.load();
            type.sample.id = 5;
            // From here on nothing may ask it for a number.
            StringJoiner frames = new StringJoiner(",\n", "[\n", "\n]");
            for(int f = 0; f < 4; f++){
                Time.delta = f == 0 ? 1f : rand.random(0f, 3000f);
                Time.time = rand.random(0f, 5000f);
                Time.globalTime = Time.time;
                int width = rand.random(200, f == 2 ? 6000 : 1500), height = rand.random(200, 1500);
                Core.graphics = new arc.mock.MockGraphics(){
                    @Override public int getWidth(){ return width; }
                    @Override public int getHeight(){ return height; }
                };
                Arrays.fill(((Noted)Core.batch).noted, 0f);
                events.clear();
                Draw.reset();
                Draw.z(0f);
                Draw.color(1f, 0.5f, 0f, 0.5f);
                Draw.proj().setOrtho(0f, 0f, 100f, 50f);
                made.render();
                Fill.rect(10f, 20f, 30f, 40f);
                frames.add("{\"delta\": " + full(Time.delta) + ", \"time\": " + full(Time.time) + ", \"width\": " + width + ", \"height\": " + height + ", \"drawn\": " + take(events) + "}");
            }
            runs.add("{\"seed\": " + seed + ", \"mobile\": " + Vars.mobile + ", \"next\": " + next + ", \"width\": " + tiles.width + ", \"height\": " + tiles.height + ", \"flyer\": \"" + type.name + "\", \"flyers\": " + read(made, MenuRenderer.class, "flyers")
                + ",\n\"opened\": " + opened + ", \"pixels\": " + pixels + ",\n\"floors\": " + floors + ",\n\"walls\": " + walls + ",\n\"ores\": " + ores + ",\n\"lists\": " + take(lists) + ",\n\"frames\": " + frames + "}");
        }
        menu = null;
        Vars.mobile = false;
        Vars.player = null;
        Mathf.rand = before;
        Time.delta = 1f;
        buffers.clear();
        return "{\"names\": " + json(names.toArray(String.class)) + ",\n\"runs\": " + runs + "}\n";
    }

    // DebugCollisionRenderer.

    /** Tiles to avoid that follow a rule, or none yet. */
    static class Avoid extends mindustry.async.AvoidanceProcess{
        static boolean none;

        @Override
        public int[] getAvoidance(){
            int[] all = new int[Vars.world.width() * Vars.world.height()];
            for(int i = 0; i < all.length; i++) all[i] = i % 7 == 0 ? i + 1 : i % 11 == 0 ? Integer.MIN_VALUE : 0;
            return none ? null : all;
        }
    }

    static String collisions() throws Exception{
        Rand rand = new Rand(81);
        StringJoiner worlds = new StringJoiner(",\n", "[\n", "\n]\n");
        String[] types = {"dagger", "flare", "fortress", "crawler", "mono", "atrax"};
        Vars.player = Player.create();
        Vars.avoidance = new Avoid();
        // As a game has them: a type that is loaded is seen from as far as its sprite reaches.
        for(String name : types) Vars.content.unit(name).load();
        for(int w = 0; w < 2; w++){
            int width = 30 + w * 9, height = 33 - w * 12;
            Groups.clear();
            Vars.world.resize(width, height);
            Vars.world.beginMapLoad();
            Vars.world.tiles.fill();
            for(Tile tile : Vars.world.tiles) tile.setFloor(block("stone").asFloor());
            Vars.world.endMapLoad();
            StringJoiner puts = new StringJoiner(", ", "[", "]"), units = new StringJoiner(", ", "[", "]"), frames = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 0; i < 60; i++){
                int x = rand.random(0, width - 1), y = rand.random(0, height - 1);
                if(Vars.world.tile(x, y).block() != Blocks.air) continue;
                puts.add(put(x, y, block(i % 3 == 0 ? "stone-wall" : i % 3 == 1 ? "copper-wall" : "conveyor"), i % 2 == 0 ? Team.sharded : Team.crux, 0));
            }
            for(int i = 0; i < 12; i++){
                UnitType type = Vars.content.unit(types[i % types.length]);
                Unit unit = type.create(i % 2 == 0 ? Team.sharded : Team.crux);
                unit.set(rand.random(0f, width * 8f), rand.random(0f, height * 8f));
                unit.elevation = i % 5 == 4 ? 1f : type.flying ? 1f : 0f;
                unit.add();
                units.add("[\"" + type.name + "\", " + unit.team.id + ", " + full(unit.x) + ", " + full(unit.y) + ", " + full(unit.elevation) + "]");
            }
            // Something that is drawn and collides with nothing.
            Puddle puddle = Puddle.create();
            puddle.tile = Vars.world.tile(9, 9);
            puddle.liquid = Liquids.water;
            puddle.set(76f, 76f);
            puddle.add();
            for(int f = 0; f < 8; f++){
                Core.camera.position.set(rand.random(-20f, width * 8f), rand.random(-20f, height * 8f));
                Core.camera.resize(rand.random(f == 7 ? 600f : 30f, f == 7 ? 900f : 200f), rand.random(f == 7 ? 600f : 30f, f == 7 ? 900f : 200f));
                Core.camera.update();
                Vars.debugDrawAvoidance = f % 3 == 1;
                Avoid.none = f == 4;
                Arrays.fill(((Noted)Core.batch).noted, 0f);
                events.clear();
                Draw.reset();
                Draw.z(0f);
                Draw.proj(Core.camera);
                DebugCollisionRenderer.draw();
                Fill.rect(10f, 20f, 30f, 40f);
                frames.add("{\"camera\": [" + full(Core.camera.position.x) + ", " + full(Core.camera.position.y) + ", " + full(Core.camera.width) + ", " + full(Core.camera.height) + "], \"avoidance\": " + Vars.debugDrawAvoidance + ", \"none\": " + Avoid.none + ", \"drawn\": " + take(events) + "}");
            }
            worlds.add("{\"width\": " + width + ", \"height\": " + height + ", \"puts\": " + puts + ", \"units\": " + units + ",\n\"frames\": " + frames + "}");
        }
        Groups.clear();
        Vars.debugDrawAvoidance = false;
        Vars.avoidance = null;
        Vars.player = null;
        return worlds.toString();
    }

    // ControlPathfinder's debug overlay.

    /** Clusters and fields of made up contents: what draws them asks no more of them. */
    static String pathOverlay() throws Exception{
        Rand rand = new Rand(83);
        Class<?> type = mindustry.ai.ControlPathfinder.class, clusterType = null, fieldType = null;
        for(Class<?> inner : type.getDeclaredClasses()){
            if(inner.getSimpleName().equals("Cluster")) clusterType = inner;
            if(inner.getSimpleName().equals("FieldCache")) fieldType = inner;
        }
        Font outline = mindustry.ui.Fonts.outline;
        // VectorsView's world font.
        Rand shared = VectorsView.rand;
        VectorsView.rand = new Rand(37);
        mindustry.ui.Fonts.outline = VectorsView.font("outline", VectorsView.fnt("", false));
        VectorsView.rand = shared;
        Vars.player = Player.create();
        arc.Input input = Core.input;
        float[] mouse = new float[2];
        Core.input = new arc.mock.MockInput(){
            @Override public float mouseWorldX(){ return mouse[0]; }
            @Override public float mouseWorldY(){ return mouse[1]; }
        };
        int width = 40, height = 30;
        Groups.clear();
        Vars.world.resize(width, height);
        Vars.world.beginMapLoad();
        Vars.world.tiles.fill();
        for(Tile tile : Vars.world.tiles) tile.setFloor(block("stone").asFloor());
        Vars.world.endMapLoad();
        mindustry.ai.Pathfinder pathfinder = Vars.pathfinder;
        mindustry.ai.ControlPathfinder controlPath = Vars.controlPath;
        Vars.pathfinder = (mindustry.ai.Pathfinder)unsafe(mindustry.ai.Pathfinder.class);
        int wwidth = (int)read(null, mindustry.ai.Pathfinder.class, "wwidth");
        VectorsView.field(mindustry.ai.Pathfinder.class, "wwidth").setInt(null, width);
        int[] packed = new int[width * height];
        for(int i = 0; i < packed.length; i++) packed[i] = rand.nextInt() & ~0xff00 | rand.random(1, 3) << 8; // of three teams
        set2(Vars.pathfinder, mindustry.ai.Pathfinder.class, "tiles", packed);

        // The listener it adds the first time one is made.
        ObjectMap<Object, Seq<Cons<?>>> listeners = (ObjectMap<Object, Seq<Cons<?>>>)read(null, Events.class, "events");
        ObjectMap<Object, Seq<Cons<?>>> had = new ObjectMap<>();
        for(var entry : listeners) had.put(entry.key, entry.value.copy());
        boolean initialized = (boolean)read(null, type, "initialized");
        set2(null, type, "initialized", false);
        mindustry.ai.ControlPathfinder.showDebug = true;
        Vars.controlPath = new mindustry.ai.ControlPathfinder();
        mindustry.ai.ControlPathfinder.showDebug = false;
        set2(null, type, "initialized", initialized);
        Cons<?> draws = listeners.get(Trigger.draw).peek();
        listeners.clear();
        listeners.putAll(had);

        Object[][][] all = (Object[][][])read(Vars.controlPath, type, "clusters");
        Seq<Object> fieldList = (Seq<Object>)read(Vars.controlPath, type, "fieldList");
        StringJoiner frames = new StringJoiner(",\n", "[\n", "\n]");
        for(int f = 0; f < 8; f++){
            // None, one with nothing in it, and some with holes.
            StringJoiner clusters = new StringJoiner(", ", "[", "]");
            Object[][] costs = f == 0 ? null : (Object[][])Array.newInstance(clusterType, 4, 0);
            if(f != 0) costs[0] = null;
            if(f > 1){
                costs[0] = (Object[])Array.newInstance(clusterType, 12);
                for(int i = 0; i < 12; i++){
                    if(rand.chance(0.75)) continue;
                    Object cluster = unsafe(clusterType);
                    IntSeq[] portals = new IntSeq[4];
                    LongSeq[][] connections = new LongSeq[4][];
                    StringJoiner sides = new StringJoiner(", ", "[", "]");
                    int[] counts = new int[4];
                    for(int d = 0; d < 4; d++){
                        if(rand.chance(0.25)) continue;
                        portals[d] = new IntSeq();
                        counts[d] = rand.random(1, 3);
                        for(int j = 0; j < counts[d]; j++) portals[d].add(Point2.pack(rand.random(0, 11), rand.random(0, 11)));
                    }
                    for(int d = 0; d < 4; d++){
                        if(portals[d] == null){
                            sides.add("null");
                            continue;
                        }
                        StringJoiner side = new StringJoiner(", ", "[", "]"), own = new StringJoiner(", ", "[", "]");
                        for(int j = 0; j < counts[d]; j++) side.add("" + portals[d].items[j]);
                        if(rand.chance(0.8)){
                            connections[d] = new LongSeq[counts[d]];
                            for(int j = 0; j < counts[d]; j++){
                                if(rand.chance(0.3)){
                                    own.add("null");
                                    continue;
                                }
                                connections[d][j] = new LongSeq();
                                StringJoiner cons = new StringJoiner(", ", "[", "]");
                                for(int k = rand.random(0, 3); k > 0; k--){
                                    int to = rand.random(3);
                                    if(portals[to] == null) continue;
                                    int portal = rand.random(counts[to] - 1);
                                    float cost = rand.random(1f, 40f);
                                    connections[d][j].add(to | (long)portal << 8 | (Float.floatToIntBits(cost) & 0xFFFFFFFFL) << 16);
                                    cons.add("[" + to + ", " + portal + ", " + full(cost) + "]");
                                }
                                own.add(cons.toString());
                            }
                        }
                        sides.add("[" + side + ", " + (connections[d] == null ? "null" : own.toString()) + "]");
                    }
                    set2(cluster, clusterType, "portals", portals);
                    set2(cluster, clusterType, "portalConnections", connections);
                    costs[0][i] = cluster;
                    clusters.add("[" + i + ", " + sides + "]");
                }
            }
            Team team = f % 3 == 2 ? Team.crux : Team.sharded;
            for(int i = 0; i < 256; i++) all[i] = null;
            all[team.id] = (Object[][])costs;
            // The clusters of another team aren't shown.
            set(Vars.player, "team", f == 7 ? Team.malis : team);

            fieldList.clear();
            // In a cluster, past the world's edge in one, and off the map: what is there has no cost to ask for.
            int mx = f == 5 ? 45 : rand.random(0, width - 1), my = f == 5 ? 29 : f == 6 ? -1 : rand.random(0, height - 1);
            mouse[0] = mx * 8f + rand.random(-3f, 3f);
            mouse[1] = my * 8f + rand.random(-3f, 3f);
            int under = mx / 12 + my / 12 * 4;
            StringJoiner fields = new StringJoiner(",\n", "[", "]");
            for(int i = 0; i < (f == 1 ? 0 : 2); i++){
                Object cache = unsafe(fieldType);
                IntMap<int[]> weights = new IntMap<>();
                StringJoiner parts = new StringJoiner(", ", "[", "]");
                for(int j = 0; j < 2 - i; j++){
                    int key = j == 0 && f != 3 ? under : rand.random(11);
                    if(f == 3 && key == under) key = (under + 1) % 12;
                    if(weights.containsKey(key)) continue;
                    int[] values = new int[144];
                    StringJoiner text = new StringJoiner(", ", "[", "]");
                    for(int k = 0; k < 144; k++){
                        values[k] = f == 4 && i == 0 ? -100 - rand.random(60) : rand.chance(0.2) ? 0 : rand.random(1, rand.chance(0.1) ? 9000 : 130);
                        text.add("" + values[k]);
                    }
                    weights.put(key, values);
                    parts.add("[" + key + ", " + text + "]");
                }
                int costId = rand.random(3);
                set2(cache, fieldType, "cost", mindustry.ai.ControlPathfinder.costTypes.get(costId));
                set2(cache, fieldType, "fields", weights);
                fieldList.add(cache);
                fields.add("[" + costId + ", " + parts + "]");
            }
            Arrays.fill(((Noted)Core.batch).noted, 0f);
            events.clear();
            Draw.reset();
            Draw.z(3f);
            Core.camera.position.set(160f, 120f);
            Core.camera.resize(320f, 240f);
            Core.camera.update();
            Draw.proj(Core.camera);
            ((Cons<Object>)draws).get(Trigger.draw);
            // How it leaves the batch.
            Fill.rect(10f, 20f, 30f, 40f);
            Lines.line(1f, 2f, 3f, 4f);
            frames.add("{\"made\": " + (f != 0) + ", \"holds\": " + (f > 1) + ", \"clusters\": " + clusters + ", \"of\": " + team.id + ", \"team\": " + Vars.player.team().id + ", \"mouse\": [" + full(mouse[0]) + ", " + full(mouse[1]) + "],\n\"fields\": " + fields + ",\n\"drawn\": " + take(events) + "}");
        }
        Vars.pathfinder = pathfinder;
        Vars.controlPath = controlPath;
        VectorsView.field(mindustry.ai.Pathfinder.class, "wwidth").setInt(null, wwidth);
        mindustry.ui.Fonts.outline = outline;
        Core.input = input;
        Vars.player = null;
        return "{\"width\": " + width + ", \"height\": " + height + ", \"packed\": " + Arrays.toString(packed) + ",\n\"frames\": " + frames + "}\n";
    }

    // MinimapRenderer.

    public static class Editor extends mindustry.editor.MapEditorDialog{
        static boolean shown;

        @Override
        public boolean isShown(){
            return shown;
        }
    }

    public static class Online extends mindustry.net.Net{
        static boolean on;

        Online(){
            super(null);
        }

        @Override
        public boolean active(){
            return on;
        }
    }

    /** The picture: pairs of where and what, of the pixels that aren't what they were. */
    static String painted(Pixmap pixmap, int[] was){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < was.length; i++){
            int now = pixmap.getRaw(i % pixmap.width, i / pixmap.width);
            if(now != was[i]) out.add(i + ", " + Integer.toUnsignedString(now));
            was[i] = now;
        }
        return out.toString();
    }

    static String minimaps() throws Exception{
        Rand rand = new Rand(82);
        String[] grounds = {"stone", "deep-water", "shallow-water", "sand-floor", "tar", "grass", "colored-floor", "space", "ice"};
        String[] ores = {"air", "ore-copper", "ore-titanium", "pebbles", "spawn", "ore-wall-beryllium"};
        String[] stones = {"air", "stone-wall", "dune-wall", "boulder", "cliff", "colored-wall", "spore-pine"};
        String[] names = {"copper-wall", "sorter", "illuminator", "duct-router", "thorium-wall-large", "conveyor", "core-shard", "battery"};
        String[] types = {"dagger", "flare", "fortress", "crawler", "mono"};
        Team[] teams = {Team.sharded, Team.crux, Team.malis};
        Rules rules = Vars.state.rules;
        GameState.State state = Vars.state.getState();
        rules.fog = rules.staticFog = false;
        Vars.player = Player.create();
        Vars.fogControl = (FogControl)unsafe(FogControl.class);
        Vars.ui = (UI)unsafe(UI.class);
        Vars.ui.editor = (Editor)unsafe(Editor.class);
        Vars.control = (Control)unsafe(Control.class);
        mindustry.net.Net net = Vars.net;
        Vars.net = (Online)unsafe(Online.class);
        Font outline = mindustry.ui.Fonts.outline;
        // VectorsView's world font.
        Rand shared = VectorsView.rand;
        VectorsView.rand = new Rand(37);
        mindustry.ui.Fonts.outline = VectorsView.font("outline", VectorsView.fnt("", false));
        VectorsView.rand = shared;
        Icon.units = new arc.scene.style.TextureRegionDrawable(Core.atlas.find("router"));
        FogRenderer fog = new FogRenderer();
        FogRenderer hadFog = renderer.fog;
        set(renderer, "fog", fog);
        buffers.put("static", (FrameBuffer)read(fog, FogRenderer.class, "staticFog"));
        buffers.put("dynamic", (FrameBuffer)read(fog, FogRenderer.class, "dynamicFog"));
        Seq<Tile> spawns = (Seq<Tile>)read(Vars.spawner, mindustry.ai.WaveSpawner.class, "spawns");
        for(String name : types){
            UnitType type = Vars.content.unit(name);
            type.uiIcon = Core.atlas.find(name);
        }
        Vars.content.unit("crawler").drawMinimap = false;
        Vars.state.set(GameState.State.playing);
        // Without a core a unit is one too many, and dies.
        rules.unitCap = 50;
        MinimapRenderer map = new MinimapRenderer();
        StringJoiner worlds = new StringJoiner(",\n", "[\n", "\n]");
        for(int w = 0; w < 3; w++){
            int width = w == 0 ? 60 : w == 1 ? 36 : 90, height = w == 0 ? 45 : w == 1 ? 70 : 38;
            Groups.clear();
            rules.fog = rules.staticFog = false;
            rules.borderDarkness = w != 1;
            rules.objectives.clear();
            Vars.state.markers.clear();
            Vars.state.teams = new Teams();
            set(Vars.player, "team", Team.sharded);
            Vars.world.resize(width, height);
            Vars.world.beginMapLoad();
            Vars.world.tiles.fill();
            StringJoiner cells = new StringJoiner(", ", "[", "]");
            for(Tile tile : Vars.world.tiles){
                int ground = arc.util.noise.Simplex.noise2d(w, 2, 0.5, 1 / 9.0, tile.x, tile.y) > 0.6 ? 1 + rand.random(1) : rand.chance(0.6) ? 0 : rand.random(grounds.length - 1);
                int ore = rand.chance(0.8) ? 0 : rand.random(ores.length - 1);
                int wall = arc.util.noise.Simplex.noise2d(w + 5, 2, 0.5, 1 / 14.0, tile.x, tile.y) > 0.55 ? (rand.chance(0.9) ? 1 : 5) : rand.chance(0.9) ? 0 : rand.random(stones.length - 1);
                int color = rand.nextInt();
                tile.setFloor(block(grounds[ground]).asFloor());
                tile.setOverlay(block(ores[ore]));
                tile.setBlock(block(stones[wall]));
                boolean colored = ground == 6 || wall == 5;
                if(colored) tile.extraData = color;
                cells.add("" + (ground + ore * 10 + wall * 100));
                if(colored) cells.add("" + color);
            }
            int[] was = new int[width * height];
            Vars.world.endMapLoad();
            Events.fire(new WorldLoadEvent());
            String loaded = painted(map.getPixmap(), was);

            StringJoiner units = new StringJoiner(", ", "[", "]"), players = new StringJoiner(",\n", "[", "]"), marks = new StringJoiner(", ", "[", "]"), from = new StringJoiner(", ", "[", "]"), frames = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 0; i < 14; i++){
                Unit unit = Vars.content.unit(types[i % types.length]).create(teams[i % 3]);
                unit.set(rand.random(0f, width * 8f), rand.random(0f, height * 8f));
                unit.rotation = rand.random(360f);
                unit.add();
                units.add("[\"" + unit.type.name + "\", " + unit.team.id + ", " + full(unit.x) + ", " + full(unit.y) + ", " + full(unit.rotation) + "]");
            }
            for(int i = 0; i < 4; i++){
                Player other = Player.create();
                other.name = i == 2 ? "Router [scarlet]chain" : "player " + i;
                other.color.set(rand.random(1f), rand.random(1f), rand.random(1f), 1f);
                other.x = rand.random(0f, width * 8f);
                other.y = rand.random(0f, height * 8f);
                other.pingTime = i == 0 ? 0f : 0.5f;
                other.pingX = rand.random(0f, width * 8f);
                other.pingY = rand.random(0f, height * 8f);
                other.pingText = i == 3 ? "look here" : null;
                // The last is dead.
                if(i != 1) set(other, "unit", Groups.unit.index(i));
                Groups.player.add(other);
                players.add("[\"" + other.name + "\", " + full(other.color.r) + ", " + full(other.color.g) + ", " + full(other.color.b) + ", " + full(other.x) + ", " + full(other.y) + ", " + full(other.pingTime) + ", " + full(other.pingX) + ", " + full(other.pingY) + ", "
                    + (i == 3 ? "\"" + other.pingText + "\"" : "\"\"") + ", " + other.dead() + "]");
            }
            spawns.clear();
            for(int i = 0; i < 3; i++){
                Tile tile = Vars.world.tile(rand.random(0, width - 1), rand.random(0, height - 1));
                spawns.add(tile);
                from.add("[" + tile.x + ", " + tile.y + "]");
            }
            // One an objective has and shows, one it has and hides, one of the world's own.
            var goal = new MapObjectives.FlagObjective("flag", "text");
            goal.markers = new MapObjectives.ObjectiveMarker[2];
            for(int i = 0; i < 3; i++){
                var marker = new MapObjectives.ShapeMarker(rand.random(0f, width * 8f), rand.random(0f, height * 8f));
                marker.minimap = i == 1 ? -1 : 0;
                if(i < 2) goal.markers[i] = marker;
                else Vars.state.markers.mapMarkers.add(marker);
                marks.add(full(marker.pos.x)).add(full(marker.pos.y));
            }
            rules.objectives.add(goal);
            // One that waits for that one, so it shows nothing yet.
            var later = new MapObjectives.FlagObjective("later", "text");
            var hidden = new MapObjectives.ShapeMarker(50f, 60f);
            hidden.minimap = 0;
            later.markers = new MapObjectives.ObjectiveMarker[]{hidden};
            later.parent(goal);
            rules.objectives.add(later);
            AttackIndicators indicators = Vars.control.indicators = new AttackIndicators();

            for(int f = 0; f < 14; f++){
                boolean full = f % 2 == 1;
                Time.setDeltaProvider(() -> 1f);
                rules.fog = f % 5 == 3 || f % 5 == 4;
                rules.staticFog = f % 5 == 4;
                fogX = rand.random(0, width);
                fog(width, height);
                Editor.shown = f == 6;
                // Things change.
                StringJoiner ops = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < 8; i++){
                    int x = rand.random(2, width - 4), y = rand.random(2, height - 4), kind = rand.random(9);
                    Tile tile = Vars.world.tile(x, y);
                    if(kind <= 3){
                        Block block = block(names[rand.random(names.length - 1)]);
                        if(!free(x, y, 3)) continue;
                        Team team = teams[rand.random(1)];
                        ops.add(put(x, y, block, team, 0));
                        if(tile.build instanceof mindustry.world.blocks.distribution.Sorter.SorterBuild sorter && rand.chance(0.6)) sorter.sortItem = Items.titanium;
                        if(tile.build instanceof mindustry.world.blocks.distribution.DuctRouter.DuctRouterBuild router && rand.chance(0.6)) router.sortItem = Items.titanium;
                        boolean sorts = tile.build instanceof mindustry.world.blocks.distribution.Sorter.SorterBuild a && a.sortItem != null || tile.build instanceof mindustry.world.blocks.distribution.DuctRouter.DuctRouterBuild b && b.sortItem != null;
                        if(sorts) ops.add("[\"sort\", " + x + ", " + y + "]");
                    }else if(kind == 4 || kind == 5){
                        String name = kind == 4 ? "stone-wall" : "air";
                        if(tile.build != null && kind == 4) continue;
                        tile.setBlock(block(name));
                        ops.add("[\"wall\", " + x + ", " + y + ", \"" + name + "\"]");
                    }else if(kind == 6){
                        String name = grounds[rand.random(5)];
                        tile.setFloor(block(name).asFloor());
                        ops.add("[\"floor\", " + x + ", " + y + ", \"" + name + "\"]");
                    }else{
                        Building build = Groups.build.size() == 0 ? null : Groups.build.index(rand.random(Groups.build.size() - 1));
                        if(build == null) continue;
                        if(kind == 7){
                            build.changeTeam(Team.malis);
                            ops.add("[\"team\", " + build.tile.x + ", " + build.tile.y + "]");
                        }else{
                            build.wasVisible = !build.wasVisible;
                            map.update(build.tile);
                            ops.add("[\"seen\", " + build.tile.x + ", " + build.tile.y + "]");
                        }
                    }
                }
                Time.update();
                Time.delta = f % 3 == 0 ? 0.75f : 2.5f;
                map.update();
                String pixels = painted(map.getPixmap(), was);

                StringJoiner hits = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < 3; i++){
                    // One of an even size: walls, which don't update, are in no group.
                    Tile wide = null;
                    for(Tile tile : Vars.world.tiles) if(i == 0 && tile.build != null && tile.isCenter() && tile.block().size == 2) wide = tile;
                    Building at = wide == null ? null : wide.build;
                    int x = at != null ? at.tile.x : rand.random(0, width - 1), y = at != null ? at.tile.y : rand.random(0, height - 1);
                    indicators.add(x, y);
                    hits.add("" + x).add("" + y);
                }
                Time.delta = rand.random(5f, 70f);
                indicators.update();
                hits.add(full(Time.delta));

                set(Vars.player, "team", teams[f % 3]);
                Online.on = f % 4 != 1;
                renderer.showPings = f % 8 != 7;
                Vars.mobile = f == 9;
                rules.waves = f != 5;
                rules.hideSpawns = f == 3;
                rules.dropZoneRadius = rand.random(20f, 200f);
                rules.spawns = f == 11 ? new Seq<>() : Seq.with(new SpawnGroup(UnitTypes.dagger));
                float alpha = f % 5 == 4 ? Float.NaN : f % 10 == 3 ? 0.25f : 0.75f;
                rules.dynamicColor.set(0.1f, 0.2f, 0.3f, 1f).a = alpha;
                Scl.setProduct(f % 4 == 2 ? 1.5f : 1f);
                Time.time = rand.random(0f, 5000f);
                Time.globalTime = rand.random(0f, 5000f);
                float zoom = f % 3 == 0 ? rand.range(3f) : rand.random(0f, 4f);
                if(f % 3 == 0) map.zoomBy(zoom);
                else map.setZoom(zoom);
                Core.camera.position.set(rand.random(-20f, width * 8f), rand.random(-20f, height * 8f));
                Core.camera.resize(rand.random(60f, 300f), rand.random(60f, 200f));
                Core.camera.update();
                float dx = rand.random(-50f, 50f), dy = rand.random(-50f, 50f), dw = rand.random(80f, 600f), dh = rand.random(80f, 600f);
                Arrays.fill(((Noted)Core.batch).noted, 0f);
                events.clear();
                Draw.reset();
                Draw.z(0f);
                Draw.proj(Core.camera);
                Draw.trans(new Mat().translate(3f, 4f));
                map.drawEntities(dx, dy, dw, dh, full);
                // How it leaves the batch.
                Fill.rect(10f, 20f, 30f, 40f);
                String drawn = take(events);
                Draw.trans(new Mat());
                TextureRegion region = map.getRegion();
                frames.add("{\"fog\": " + rules.fog + ", \"static\": " + rules.staticFog + ", \"fogX\": " + fogX + ", \"editor\": " + Editor.shown + ", \"ops\": " + ops + ", \"pixels\": " + pixels + ", \"hits\": " + hits
                    + ",\n\"team\": " + Vars.player.team().id + ", \"online\": " + Online.on + ", \"pings\": " + renderer.showPings + ", \"mobile\": " + Vars.mobile + ", \"waves\": " + rules.waves + ", \"spawns\": " + rules.spawns.size + ", \"hidden\": " + rules.hideSpawns + ", \"radius\": " + full(rules.dropZoneRadius) + ", \"alpha\": " + (Float.isNaN(alpha) ? "\"NaN\"" : full(alpha))
                    + ", \"scl\": " + full(Scl.scl()) + ", \"time\": " + full(Time.time) + ", \"globalTime\": " + full(Time.globalTime) + ", \"by\": " + full(zoom) + ", \"zoom\": " + full(map.getZoom()) + ", \"camera\": [" + full(Core.camera.position.x) + ", " + full(Core.camera.position.y) + ", " + full(Core.camera.width) + ", " + full(Core.camera.height)
                    + "], \"at\": [" + full(dx) + ", " + full(dy) + ", " + full(dw) + ", " + full(dh) + "], \"region\": [" + full(region.u) + ", " + full(region.v) + ", " + full(region.u2) + ", " + full(region.v2) + "], \"filters\": [\"" + fog.getStaticTexture().getMagFilter() + "\", \"" + fog.getDynamicTexture().getMagFilter() + "\"],\n\"drawn\": " + drawn + "}");
            }
            worlds.add("{\"width\": " + width + ", \"height\": " + height + ", \"border\": " + rules.borderDarkness + ",\n\"cells\": " + cells + ",\n\"loaded\": " + loaded + ",\n\"units\": " + units + ",\n\"players\": " + players + ",\n\"marks\": " + marks + ", \"spawns\": " + from + ",\n\"frames\": " + frames + "}");
        }
        Vars.content.unit("crawler").drawMinimap = true;
        rules.unitCap = 0;
        Vars.state.set(state);
        Scl.setProduct(1f);
        Groups.clear();
        rules.fog = rules.staticFog = false;
        rules.objectives.clear();
        Vars.state.markers.clear();
        set(renderer, "fog", hadFog);
        mindustry.ui.Fonts.outline = outline;
        buffers.clear();
        Vars.mobile = false;
        Vars.net = net;
        Vars.control = null;
        Vars.player = null;
        Vars.ui = null;
        Vars.fogControl = null;
        Time.setDeltaProvider(() -> 1f);
        return "{\"grounds\": " + json(grounds) + ", \"ores\": " + json(ores) + ", \"stones\": " + json(stones) + ",\n\"worlds\": " + worlds + "}\n";
    }
}
