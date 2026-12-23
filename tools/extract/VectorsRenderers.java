// Rodustry: original file (GPL-3.0).
// The renderers' test vectors: what upstream's FloorRenderer and BlockRenderer put on the screen, frame by frame, over
// small worlds that change, written to RODUSTRY_OUT/vectors/renderers.json (tests/core/graphics/Renderers.spec.luau).
//
// Upstream's own renderers run, on an OpenGL that does nothing but note what it is told: Gl's calls go through an
// interface, so one that answers as a driver would (a shader compiles, a buffer has a number) is enough. A frame is what
// reaches the screen or a frame buffer, in order:
//   ["target", name]                   what is drawn into from here on: "shadows", "dark", "effect" or "screen"
//   ["clear", abgr]                    it is filled with a color
//   ["proj", x scale, y scale, x, y]   the projection of the sprites after it, when it isn't the one before
//   ["floor", chunk x, chunk y, layer] a chunk's layer of the floor
//   ["blocks", chunk x, chunk y, cache layer, z] a chunk of cached blocks
//   ["blit", texture, shader]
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
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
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

    // OpenGL, as far as it is asked.

    static int ids, unit, boundFrame, boundArray, program, clearColor;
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
                case "glDrawElements" -> drew((int)args[1], args[3] instanceof Integer at ? at : 0);
                case "glDrawArrays" -> drew((int)args[2], (int)args[1]);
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

    static String target(){
        if(boundFrame == 0) return "screen";
        for(String name : new String[]{"shadows", "dark", "effect"}) if(frame(buffer(name)) == boundFrame) return name;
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
        events.add("[\"blit\", \"" + textureName(boundTextures.get(0)) + "\", \"" + programName() + "\"]");
    }

    static String textureName(int handle){
        for(String name : new String[]{"shadows", "dark", "effect"}) if(buffer(name).getTexture().getTextureObjectHandle() == handle) return name;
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

    static void list(String key, SpriteCache sprites, Object made){
        FloatBuffer from = ((Mesh)read(sprites, SpriteCache.class, "mesh")).getVerticesBuffer();
        Class<?> type = made.getClass();
        int at = (int)read(made, type, "offset");
        FloatSeq all = new FloatSeq();
        Seq<Texture> textures = new Seq<>();
        for(int t = 0; t < (int)read(made, type, "textureCount"); t++){
            int quads = ((int[])read(made, type, "counts"))[t] / 6;
            for(int i = 0; i < quads; i++) textures.add(((Texture[])read(made, type, "textures"))[t]);
            for(int i = 0; i < quads * 20; i++) all.add(from.get(at++));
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
        final float[] noted = new float[4];

        float layer(){
            return z;
        }

        void projection(){
            float[] m = projectionMatrix.val, now = {m[Mat.M00], m[Mat.M11], m[Mat.M02], m[Mat.M12]};
            if(Arrays.equals(now, noted)) return;
            System.arraycopy(now, 0, noted, 0, 4);
            events.add("[\"proj\", " + VectorsView.f(now[0]) + ", " + VectorsView.f(now[1]) + ", " + VectorsView.f(now[2]) + ", " + VectorsView.f(now[3]) + "]");
        }

        void add(String text){
            projection();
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

    /** Whoever looks, and isn't the computer, sees what is at fogX or to the right of it. */
    static void fog(int width, int height) throws Exception{
        field(FogControl.class, "ww").setInt(null, width);
        field(FogControl.class, "wh").setInt(null, height);
        Class<?> type = Class.forName("mindustry.game.FogControl$FogData");
        Constructor<?> make = type.getDeclaredConstructor();
        make.setAccessible(true);
        Object data = make.newInstance();
        Bits seen = (Bits)read(data, type, "read");
        for(int x = fogX; x < width; x++) for(int y = 0; y < height; y++) seen.set(x + y * width);
        Object all = java.lang.reflect.Array.newInstance(type, 256);
        for(int i = 0; i < 256; i++) java.lang.reflect.Array.set(all, i, data);
        set(Vars.fogControl, "fog", all);
    }

    public static class Input extends DesktopInput{
        static boolean placing;

        @Override
        public boolean isPlacing(){
            return placing;
        }

        @Override
        public boolean isBreaking(){
            return false;
        }

        @Override
        public boolean isRebuildSelecting(){
            return false;
        }
    }

    // The worlds.

    static final String[][] floors = {
        {"stone", "grass", "sand-floor", "deep-water", "shallow-water", "molten-slag", "metal-floor"},
        {"hotrock", "basalt", "tar", "space", "ice", "pooled-cryofluid", "magmarock"},
        {"sand-floor", "deep-tainted-water", "stone", "arkycite-floor", "mud", "salt", "darksand-water"},
        {"grass", "stone", "dirt", "sand-water", "hotrock", "stone-vent", "metal-floor-2"},
    };
    static final String[] overlays = {"ore-copper", "ore-lead", "ore-scrap", "pebbles", "spawn"};
    static final String[] walls = {"stone-wall", "dune-wall", "boulder", "white-tree", "spore-cluster", "shrubs", "sand-boulder"};
    static final String[] buildings = {"router", "copper-wall", "copper-wall-large", "titanium-wall", "power-node", "battery", "illuminator", "mender", "solar-panel", "thorium-wall-large"};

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

    /** A change to the world, or to what is looked at. */
    static String edit(int width, int height, String[] own) throws Exception{
        int x = rand.random(2, width - 3), y = rand.random(2, height - 3);
        Tile tile = Vars.world.tile(x, y);
        Rules rules = Vars.state.rules;
        switch(rand.random(0, 12)){
            case 0, 1 -> {
                Block to = block(own[rand.random(own.length - 2)]);
                tile.setFloor(to.asFloor());
                return "[\"floor\", " + x + ", " + y + ", \"" + to.name + "\"]";
            }
            case 2 -> {
                Block to = block(overlays[rand.random(overlays.length - 1)]);
                tile.setOverlay(to);
                return "[\"overlay\", " + x + ", " + y + ", \"" + to.name + "\"]";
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
                if(hurt == null) return "[\"none\"]";
                hurt.health = hurt.maxHealth * rand.random(0.05f, 0.95f);
                return "[\"hurt\", " + hurt.tile.x + ", " + hurt.tile.y + ", " + full(hurt.health) + "]";
            }
            case 9 -> {
                fogX = rand.random(0, width);
                rules.fog = rand.chance(0.6);
                fog(width, height);
                return "[\"fog\", " + rules.fog + ", " + fogX + "]";
            }
            case 10 -> {
                Team team = rand.chance(0.5) ? Team.sharded : Team.crux;
                set(Vars.player, "team", team);
                return "[\"team\", " + team.id + "]";
            }
            case 11 -> {
                boolean buildings = rand.chance(0.5), terrain = rand.chance(0.5);
                if(rand.chance(0.5)){
                    blocks.updateShadows(buildings, terrain);
                    return "[\"shadows\", " + buildings + ", " + terrain + "]";
                }
                blocks.updateShadowTile(tile);
                blocks.processShadows(buildings, terrain);
                return "[\"shadow\", " + x + ", " + y + ", " + buildings + ", " + terrain + "]";
            }
            default -> {
                rules.limitMapArea = false;
                Events.fire(Trigger.newGame);
                return "[\"newgame\"]";
            }
        }
    }

    static Building near(int x, int y){
        for(int r = 0; r < 12; r++) for(int dx = -r; dx <= r; dx++) for(int dy = -r; dy <= r; dy++){
            Building found = Vars.world.build(x + dx, y + dy);
            if(found != null) return found;
        }
        return null;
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

        int[][] sizes = {{45, 38}, {30, 30}, {64, 20}, {33, 61}};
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
                boolean rock = Mathf.dst2(x, y, width / 3f, height / 2f) < 130f;
                int overlay = rand.chance(0.12) ? rand.random(overlays.length - 1) : -1, wall = rock ? rand.chance(0.96) ? (x > width / 3 ? 0 : 1) : -1 : rand.chance(0.05) ? rand.random(2, walls.length - 1) : -1;
                Tile tile = Vars.world.tile(x, y);
                tile.setFloor(block(floors[w][best]).asFloor());
                if(overlay != -1 && tile.floor().supportsOverlay) tile.setOverlay(block(overlays[overlay]));
                if(wall != -1) tile.setBlock(block(walls[wall]));
                cells.add("" + (best + 10 * (overlay + 1) + 100 * (wall + 1)));
            }
            StringJoiner puts = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 30; i++){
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
            Vars.headless = false;
            for(int f = 0; f < 14; f++){
                StringJoiner edits = new StringJoiner(", ", "[", "]"), linked = new StringJoiner(", ", "[", "]");
                Draw.reset();
                Draw.z(0f);
                if(f > 0) for(int i = rand.random(0, 5); i > 0; i--) edits.add(edit(width, height, floors[w]));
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
                if(rand.chance(0.6) || f == 0){
                    Core.camera.position.set(rand.random(0f, width * 8f), rand.random(0f, height * 8f));
                    Core.camera.resize(rand.random(80f, 420f), rand.random(80f, 300f));
                }
                Core.camera.update();
                Time.delta = rand.random(0.5f, 2f);
                Time.time = rand.random(0f, 2000f);
                Time.globalTime = rand.random(0f, 2000f);
                renderer.animateWater = rand.chance(0.6);
                renderer.drawLight = rand.chance(0.8);
                renderer.effectBuffer.resize(rand.random(100, 200), 90);
                boolean paused = rand.chance(0.3);
                Vars.state.set(paused ? GameState.State.paused : GameState.State.playing);
                Input.placing = rand.chance(0.6);
                Core.settings.put("destroyedblocks", f % 2 == 1);
                if(f == 2) for(int i = 0; i < 5; i++){
                    Block block = block(buildings[i * 2]);
                    int x = rand.random(2, width - 3), y = rand.random(2, height - 3), rotation = rand.random(0, 3);
                    Team.sharded.data().plans.addLast(new BlockPlan(x, y, (short)rotation, block, null));
                    edits.add("[\"plan\", " + x + ", " + y + ", \"" + block.name + "\", " + rotation + "]");
                }
                int under = rand.chance(0.4) ? rand.random(1, 3) : 0;
                out.append(f == 0 ? "" : ",\n").append("{\"edits\": ").append(edits).append(", \"links\": ").append(linked);
                out.append(", \"camera\": [").append(full(Core.camera.position.x)).append(", ").append(full(Core.camera.position.y)).append(", ").append(full(Core.camera.width)).append(", ").append(full(Core.camera.height)).append("]");
                out.append(", \"delta\": ").append(full(Time.delta)).append(", \"now\": ").append(full(Time.time)).append(", \"globalNow\": ").append(full(Time.globalTime));
                out.append(", \"water\": ").append(renderer.animateWater).append(", \"light\": ").append(renderer.drawLight).append(", \"paused\": ").append(paused).append(", \"placing\": ").append(Input.placing);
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
                floor.drawFloor();
                blocks.processBlocks();
                floor.beginDraw();
                floor.drawLayer(CacheLayer.walls);
                blocks.drawDarkness();
                blocks.drawShadows();
                blocks.drawBlocks();
                events.add("[\"lights\"]");
                noteLights();

                StringJoiner vents = new StringJoiner(", ", "[", "]");
                Seq<Floor.UpdateRenderState> states = (Seq<Floor.UpdateRenderState>)read(blocks, BlockRenderer.class, "updateFloors");
                for(var state : states) vents.add("[" + state.tile.x + ", " + state.tile.y + ", " + full(state.data) + "]");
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
        Vars.player = null;
        Vars.fogControl = null;
        Vars.control = null;
        Core.settings.put("destroyedblocks", false);
        Time.delta = 1f;
        return "{\"names\": " + json(names.toArray(String.class)) + ",\n\"walls\": " + json(walls) + ", \"overlays\": " + json(overlays) + ",\n\"worlds\": " + worlds + "}\n";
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
}
