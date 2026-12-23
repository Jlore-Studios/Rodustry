// Rodustry: original file (GPL-3.0).
// The planets' drawing vectors: planetdraws.json, what upstream's PlanetRenderer gives OpenGL as it draws the planets,
// for tests/core/graphics/g3d/PlanetRenderer.spec.luau.
//
// Upstream's own renderer runs, on an OpenGL that does nothing but note what it is told, as VectorsRenderers' does. A
// scene is what it is asked to draw ("params", "actions") and what comes of it ("events"), in order:
//   ["event", trigger]     a Trigger fired
//   ["clear", mask]
//   ["bloom", threshold, passes, blending]   the scene's glow is put on the screen
//   {"shader", "mode", "count", "vertices", "indices", "uniforms", "state", "texture"}   a mesh is drawn
// "rules" are what the planets' ruleSetters make, and "meshes", "modMeshes", "queries" and "cameras" the rest's answers.
// "batches" are what VertexBatch3D and PlaneBatch3D draw of what they are given ("ops"), by themselves.
// "fresh" are new planets' own fields, which a mod's planet starts from: for tests/core/type/Planet.spec.luau.
// vertices and indices are [how many numbers, a digest of all, the first few]: the bits of floats, which the mesh's
// attributes say how to read. uniforms are all that the shader has by then. Floats are their bits, as unsigned ints.
package rodustry;

import arc.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.g3d.*;
import arc.graphics.gl.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.EventType.*;
import mindustry.graphics.*;
import mindustry.graphics.g3d.*;
import mindustry.type.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.*;
import java.nio.charset.*;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.*;

public class VectorsMapsDraw{
    static final Rand rand = new Rand(77);
    static int mouseX, mouseY;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);
        // Arc's own library, from its checkout: a mesh's vertices are in memory it hands out.
        System.load(root("upstream/arc/natives/natives-desktop/libs/libarc" + (System.getProperty("os.arch").equals("aarch64") ? "arm" : "") + "64.so").getPath());
        Throwable[] error = {null};
        boolean[] done = {false};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                GL20 before = Core.gl, before20 = Core.gl20;
                try{
                    Core.settings.setDataDirectory(new Fi(Files.createTempDirectory("rodustry-draw").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    Vars.content.init();
                    Files.write(dir.resolve("planetdraws.json"), all().getBytes(StandardCharsets.UTF_8));
                }catch(Throwable t){
                    error[0] = t;
                }
                Core.gl = before;
                Core.gl20 = before20;
                done[0] = true;
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new Exception(error[0]);
    }

    static java.io.File root(String path){
        java.io.File folder = new java.io.File("").getAbsoluteFile();
        while(!new java.io.File(folder, path).exists()) folder = folder.getParentFile();
        return new java.io.File(folder, path);
    }

    // OpenGL, as far as it is asked.

    static int ids, program, boundArray, boundElements, boundFrame;
    static String boundTexture;
    static final Seq<String> events = new Seq<>();
    static final IntMap<String> buffers = new IntMap<>();
    static final IntMap<Integer> counts = new IntMap<>();
    /** A program's uniforms, by name. A location is a name's place in names. */
    static final IntMap<TreeMap<String, String>> uniforms = new IntMap<>();
    static final Seq<String> names = new Seq<>();
    static final IntMap<String> programs = new IntMap<>();
    static final TreeMap<String, String> state = new TreeMap<>();
    static final IntMap<String> caps = IntMap.of(GL20.GL_DEPTH_TEST, "depthTest", GL20.GL_CULL_FACE, "cullFace", GL20.GL_BLEND, "blend");
    static boolean noting;

    static void uniform(int location, String value){
        if(!uniforms.containsKey(program)) uniforms.put(program, new TreeMap<>());
        uniforms.get(program).put(names.get(location), value);
    }

    static void gl(){
        InvocationHandler driver = (self, method, args) -> {
            String name = method.getName();
            switch(name){
                case "glGetShaderiv", "glGetProgramiv" -> {
                    int what = (int)args[1];
                    ((IntBuffer)args[2]).put(0, what == GL20.GL_ACTIVE_UNIFORMS || what == GL20.GL_ACTIVE_ATTRIBUTES ? 0 : 1);
                }
                case "glCheckFramebufferStatus" -> { return GL20.GL_FRAMEBUFFER_COMPLETE; }
                case "glGetUniformLocation" -> {
                    if(!names.contains((String)args[1])) names.add((String)args[1]);
                    return names.indexOf((String)args[1]);
                }
                case "glUseProgram" -> program = (int)args[0];
                case "glBindFramebuffer" -> boundFrame = (int)args[1];
                case "glEnable" -> { if(caps.containsKey((int)args[0])) state.put(caps.get((int)args[0]), "true"); }
                case "glDisable" -> { if(caps.containsKey((int)args[0])) state.put(caps.get((int)args[0]), "false"); }
                case "glDepthMask" -> state.put("depthMask", "" + args[0]);
                case "glCullFace" -> state.put("culled", "" + args[0]);
                case "glBlendFuncSeparate" -> state.put("factors", Arrays.toString(args));
                case "glBlendFunc" -> state.put("factors", Arrays.toString(new Object[]{args[0], args[1], args[0], args[1]}));
                case "glClear" -> { if(noting && boundFrame == 0) events.add("[\"clear\", " + args[0] + "]"); }
                case "glBindTexture" -> { if((int)args[0] == GL20.GL_TEXTURE_CUBE_MAP) boundTexture = "cubemaps/stars/"; }
                case "glUniform1i" -> uniform((int)args[0], "" + args[1]);
                case "glUniform1f" -> uniform((int)args[0], bits((float)args[1]));
                case "glUniform2f", "glUniform3f", "glUniform4f" -> {
                    StringJoiner j = new StringJoiner(", ", "[", "]");
                    for(int i = 1; i < args.length; i++) j.add(bits((float)args[i]));
                    uniform((int)args[0], j.toString());
                }
                case "glUniformMatrix4fv" -> uniform((int)args[0], bits((float[])args[3], (int)args[4], 16));
                case "glBindBuffer" -> {
                    if((int)args[0] == GL20.GL_ARRAY_BUFFER) boundArray = (int)args[1];
                    else boundElements = (int)args[1];
                }
                case "glBufferData" -> {
                    boolean array = (int)args[0] == GL20.GL_ARRAY_BUFFER;
                    int size = (int)args[1];
                    ByteBuffer data = ((ByteBuffer)args[2]).duplicate().order(ByteOrder.nativeOrder());
                    data.clear();
                    buffers.put(array ? boundArray : boundElements, digest(data, size, array));
                }
                case "glDrawElements" -> drew((int)args[0], (int)args[1], true);
                case "glDrawArrays" -> drew((int)args[0], (int)args[2], false);
            }
            Class<?> type = method.getReturnType();
            if(type == int.class) return name.startsWith("glGen") || name.startsWith("glCreate") ? ++ids : 0;
            if(type == boolean.class) return false;
            if(type == String.class) return "";
            return null;
        };
        Core.gl = Core.gl20 = (GL20)Proxy.newProxyInstance(GL20.class.getClassLoader(), new Class<?>[]{GL20.class}, driver);
    }

    static String bits(float f){
        return Long.toString(Float.floatToRawIntBits(f) & 0xffffffffL);
    }

    static String bits(float[] f, int from, int count){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(int i = from; i < from + count; i++) j.add(bits(f[i]));
        return j.toString();
    }

    static String bits(Vec3 v){
        return "[" + bits(v.x) + ", " + bits(v.y) + ", " + bits(v.z) + "]";
    }

    static String digest(ByteBuffer data, int size, boolean ints){
        int hash = 7, count = size / (ints ? 4 : 2);
        StringJoiner first = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < count; i++){
            int word = ints ? data.getInt(i * 4) : data.getShort(i * 2) & 0xffff;
            hash = hash * 31 + word;
            if(i < 16) first.add(Integer.toUnsignedString(word));
        }
        return "[" + count + ", " + Integer.toUnsignedString(hash) + ", " + first + "]";
    }

    static void drew(int mode, int count, boolean indexed){
        if(!noting || !programs.containsKey(program)) return;
        String shader = programs.get(program);
        StringJoiner u = new StringJoiner(", ", "{", "}"), s = new StringJoiner(", ", "{", "}");
        uniforms.get(program).forEach((k, v) -> u.add("\"" + k + "\": " + v));
        state.forEach((k, v) -> s.add("\"" + k + "\": " + v));
        s.add("\"bloom\": " + (boundFrame != 0));
        events.add("{\"shader\": \"" + shader + "\", \"mode\": " + mode + ", \"count\": " + count + ", \"vertices\": " + buffers.get(boundArray)
            + (indexed ? ", \"indices\": " + buffers.get(boundElements) : "") + ", \"uniforms\": " + u + ", \"state\": " + s
            + (uniforms.get(program).containsKey("u_sampler0") || shader.equals("cubemap") ? ", \"texture\": " + (boundTexture == null ? "null" : "\"" + boundTexture + "\"") : "") + "}");
    }

    static void name(Shader shader, String name) throws Exception{
        Field f = Shader.class.getDeclaredField("program");
        f.setAccessible(true);
        programs.put(f.getInt(shader), name);
    }

    static Object read(Object object, Class<?> type, String name) throws Exception{
        Field f = type.getDeclaredField(name);
        f.setAccessible(true);
        return f.get(object);
    }

    static Object unsafe(Class<?> type) throws Exception{
        Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        return ((sun.misc.Unsafe)field.get(null)).allocateInstance(type);
    }

    static final class Tex extends Texture{
        final String name;

        Tex(String name){
            this.name = name;
            width = height = 32;
        }

        @Override
        public void bind(){
            boundTexture = name;
        }

        @Override
        public boolean isDisposed(){
            return false;
        }
    }

    /** What the 2D code draws into: nothing comes of it. */
    static final class Nothing extends Batch{
        @Override
        protected void draw(Texture texture, float[] vertices, int offset, int count){
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
        }

        @Override
        protected void flush(){
        }
    }

    static Seq<Planet> planets;
    static PlanetRenderer renderer;

    static String all() throws Exception{
        Core.graphics = new arc.mock.MockGraphics(){
            @Override
            public int getWidth(){
                return 1280;
            }

            @Override
            public int getHeight(){
                return 720;
            }
        };
        Core.input = new arc.mock.MockInput(){
            @Override
            public int mouseX(){
                return mouseX;
            }

            @Override
            public int mouseY(){
                return mouseY;
            }
        };
        gl();
        Core.batch = new Nothing();
        Core.atlas = new TextureAtlas();
        for(String region : new String[]{"white", "error", "plain"}) Core.atlas.addRegion(region, new Tex(region), 0, 0, 32, 32);
        Core.atlas.setErrorRegion("error");
        // The surface is colored by the blocks, whose colors a client reads from an image.
        for(Block block : Vars.content.blocks()){
            block.mapColor.set((block.id * 37 % 256) / 255f, (block.id * 91 % 256) / 255f, (block.id * 53 % 256) / 255f, 1f - (block.id % 4) * 0.125f);
        }
        planets = Vars.content.planets();

        for(Field f : new Field[]{field("planet"), field("clouds"), field("planetGrid"), field("atmosphere")}){
            Constructor<?> make = f.getType().getDeclaredConstructor();
            make.setAccessible(true);
            f.set(null, make.newInstance());
        }
        Shaders.unlit = new Shaders.LoadShader("planet", "unlit");
        Shaders.unlitWhite = new Shaders.LoadShader("planet", "unlitwhite");
        name(Shaders.planet, "planet");
        name(Shaders.clouds, "clouds");
        name(Shaders.planetGrid, "planetgrid");
        name(Shaders.atmosphere, "atmosphere");
        name(Shaders.unlit, "unlit");
        name(Shaders.unlitWhite, "unlitwhite");

        renderer = new PlanetRenderer();
        name((Shader)read(renderer.batch, VertexBatch3D.class, "shader"), "vertexbatch");
        name((Shader)read(read(renderer.projector, PlaneBatch3D.class, "batch"), VertexBatch3D.class, "shader"), "vertexbatch");
        name((Shader)read(renderer.skybox, CubemapMesh.class, "shader"), "cubemap");
        Vars.renderer = (Renderer)unsafe(Renderer.class);
        Vars.renderer.planets = renderer;

        Vars.headless = false;
        for(Planet planet : planets) planet.load();
        Events.run(Trigger.universeDrawBegin, () -> events.add("[\"event\", \"universeDrawBegin\"]"));
        Events.run(Trigger.universeDraw, () -> events.add("[\"event\", \"universeDraw\"]"));
        // The bloom is what comes before this one.
        Events.run(Trigger.universeDrawEnd, () -> {
            events.add("[\"bloom\", " + bits(threshold()) + ", " + renderer.bloom.blurPasses + ", " + renderer.bloom.blending + "]");
            events.add("[\"event\", \"universeDrawEnd\"]");
        });

        Blending.normal.apply();
        // Before the scenes: drawing a selection scales its sector's corners up and down again, which moves them a little.
        String meshes = meshes(), modMeshes = modMeshes(), queries = queries(), cameras = cameras();
        StringJoiner scenes = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 40; i++) scenes.add(scene(i));
        return "{\"rules\": " + rules() + ",\n\"scenes\": " + scenes + ",\n\"meshes\": " + meshes + ",\n\"modMeshes\": " + modMeshes + ",\n\"queries\": " + queries + ",\n\"cameras\": " + cameras
            + ",\n\"batches\": " + batches() + ",\n\"planes\": " + planes()
            + ",\n\"fresh\": " + fresh() + "}\n";
    }

    static float threshold(){
        try{
            return (float)read(renderer.bloom, Bloom.class, "threshold");
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static Field field(String name) throws Exception{
        return Shaders.class.getField(name);
    }

    static float turn(){
        return rand.random(-1f, 1f);
    }

    static Vec3 vec(float size){
        return new Vec3(turn() * size, turn() * size, turn() * size);
    }

    static void place(float seconds, float globalTime){
        Vars.universe.setSeconds(seconds);
        Time.globalTime = globalTime;
        for(Planet planet : planets) planet.getWorldPosition(planet.position);
    }

    static Color color(){
        return new Color(rand.random(1f), rand.random(1f), rand.random(1f), rand.random(1f));
    }

    static String bits(Color c){
        return "[" + bits(c.r) + ", " + bits(c.g) + ", " + bits(c.b) + ", " + bits(c.a) + "]";
    }

    /** One of the renderer's methods with arguments of its own, and those as JSON. */
    static Runnable action(Planet planet, StringJoiner told, int kind){
        int id = rand.random(0, planet.sectors.size - 1), other = rand.random(0, planet.sectors.size - 1);
        Sector sector = planet.sectors.get(id);
        Vec3 a = sector.tile.v, b = planet.sectors.get(other).tile.v;
        Color from = color(), to = color();
        float x = rand.random(0.01f, 0.9f), y = rand.random(0.001f, 0.05f), z = rand.random(-0.01f, 0.05f);
        int points = rand.random(2, 20);
        told.add("[" + kind + ", " + id + ", " + other + ", " + bits(from) + ", " + bits(to) + ", " + bits(x) + ", " + bits(y) + ", " + bits(z) + ", " + points + "]");
        return () -> {
            switch(kind){
                case 0 -> renderer.drawBorders(sector, from, x);
                case 1 -> renderer.fill(sector, from, z);
                case 2 -> renderer.drawSelection(sector, x);
                case 3 -> renderer.drawSelection(sector, from, y, z);
                case 4 -> renderer.drawSpecialSelection(sector, from, y, z);
                case 5 -> { flush(); renderer.drawArc(planet, a, b); }
                case 6 -> { flush(); renderer.drawArc(planet, a, b, from, to, x); }
                case 7 -> { flush(); renderer.drawArc(planet, a, b, from, to, x, y * 1000f, points); }
                case 8 -> { flush(); renderer.drawArcLine(planet, a, b); }
                case 9 -> { flush(); renderer.drawArcLine(planet, a, b, from, to, x, y * 1000f, points, z); }
                case 10 -> renderer.drawPlane(sector, () -> {
                    Draw.color(from);
                    Draw.rect("plain", x * 10f, z * 100f, 20f, 30f, x * 360f);
                    Draw.rect("error", z * 10f, x * 100f, 12f, 8f);
                    Draw.color(to);
                    Fill.quad(0f, 0f, 10f * x, 1f, 9f, 10f, -3f, 8f * x);
                    // More than the projector holds in one mesh.
                    if(points > 15) for(int i = 0; i < 150; i++) Draw.rect("plain", i, x, 1f, 1f, i);
                    Draw.reset();
                });
            }
        };
    }

    static void flush(){
        renderer.batch.flush(Gl.triangles);
    }

    static String scene(int i){
        events.clear();
        // Which calls change nothing isn't of interest: each scene starts from what Arc's Gl takes for granted. The
        // blending's factors stay.
        Gl.reset();
        for(String cap : caps.values()) state.put(cap, "false");
        state.put("depthMask", "true");
        float seconds = rand.random(0f, 100000f), global = rand.random(0f, 10000f);
        place(seconds, global);
        mouseX = rand.random(0, 1280);
        mouseY = rand.random(0, 720);
        if(i % 3 == 0){
            mouseX = 640 + mouseX % 60;
            mouseY = 360 + mouseY % 60;
        }

        PlanetParams p = new PlanetParams();
        // Every other one with sectors.
        p.planet = i % 2 == 0 ? planets.select(Planet::hasGrid).get(i / 2 % 3) : planets.get(i % planets.size);
        // Straight up and down, where the camera's own up won't do.
        p.camPos = i == 20 ? new Vec3(0f, 3f, 0f) : i == 21 ? new Vec3(0f, -3f, 0f) : vec(5f);
        if(i % 4 == 1){
            p.otherCamPos = vec(20f);
            p.otherCamAlpha = rand.random(1f);
        }
        p.zoom = rand.random(0.5f, 2f);
        p.uiAlpha = new float[]{1f, 0.5f, 0.01f, 0.995f, 0f}[i % 5];
        p.drawUi = i % 4 != 3;
        p.drawSkybox = i % 6 != 5;
        if(i % 8 == 4){
            p.viewW = rand.random(100, 900);
            p.viewH = rand.random(100, 900);
        }
        p.alwaysDrawAtmosphere = i % 7 == 3;
        boolean setting = i % 5 != 2;
        Core.settings.put("atmosphere", setting);

        StringJoiner sectors = new StringJoiner(", ", "[", "]"), over = new StringJoiner(", ", "[", "]"), projections = new StringJoiner(", ", "[", "]");
        Seq<Runnable> first = new Seq<>(), second = new Seq<>(), third = new Seq<>();
        boolean acts = i % 2 == 0;
        String told = "\"camPos\": " + bits(p.camPos) + ", \"zoom\": " + bits(p.zoom);
        if(acts){
            if(p.planet.hasGrid()){
                for(int k = 0; k < 11; k++) first.add(action(p.planet, sectors, k));
                // A batch that fills up.
                if(i == 38) for(int k = 0; k < 600; k++) first.add(action(p.planet, sectors, 0));
                for(int k = 0; k < 4; k++) second.add(action(p.planet, over, rand.random(0, 9)));
                for(int k = 0; k < 3; k++) third.add(action(p.planet, projections, 10));
            }
            p.renderer = new PlanetRenderer.PlanetInterfaceRenderer(){
                @Override
                public void renderSectors(Planet planet){
                    events.add("[\"sectors\", \"" + planet.name + "\"]");
                    first.each(Runnable::run);
                    flush();
                }

                @Override
                public void renderOverProjections(Planet planet){
                    events.add("[\"over\", \"" + planet.name + "\"]");
                    second.each(Runnable::run);
                    flush();
                }

                @Override
                public void renderProjections(Planet planet){
                    events.add("[\"projections\", \"" + planet.name + "\"]");
                    third.each(Runnable::run);
                }
            };
        }
        noting = true;
        renderer.render(p);
        noting = false;
        return "{\"planet\": \"" + p.planet.name + "\", \"seconds\": " + bits(seconds) + ", \"globalTime\": " + bits(global) + ", \"mouse\": [" + mouseX + ", " + mouseY + "], " + told
            + (p.otherCamPos == null ? "" : ", \"otherCamPos\": " + bits(p.otherCamPos) + ", \"otherCamAlpha\": " + bits(p.otherCamAlpha))
            + ", \"uiAlpha\": " + bits(p.uiAlpha) + ", \"drawUi\": " + p.drawUi + ", \"drawSkybox\": " + p.drawSkybox + ", \"view\": [" + p.viewW + ", " + p.viewH
            + "], \"alwaysDrawAtmosphere\": " + p.alwaysDrawAtmosphere + ", \"atmosphere\": " + setting + ", \"acts\": " + acts
            + ", \"sectors\": " + sectors + ", \"over\": " + over + ", \"projections\": " + projections
            + ",\n\"after\": [" + bits(p.camPos) + ", " + bits(p.camUp) + ", " + bits(p.camDir) + "],\n\"events\": [" + events.toString(",\n") + "]}";
    }

    /** What each planet's ruleSetter makes of new rules, and of rules whose every boolean is the other way around. */
    static String rules() throws Exception{
        StringJoiner j = new StringJoiner(",\n", "{\n", "\n}");
        for(Planet planet : planets){
            StringJoiner made = new StringJoiner(",\n", "[", "]");
            for(int flip = 0; flip < 2; flip++){
                mindustry.game.Rules rules = new mindustry.game.Rules();
                Seq<Field> fields = Seq.with(mindustry.game.Rules.class.getFields()).select(f -> f.getType() == boolean.class && !Modifier.isStatic(f.getModifiers()));
                if(flip == 1) for(Field f : fields) f.setBoolean(rules, !f.getBoolean(rules));
                planet.ruleSetter.get(rules);
                StringJoiner r = new StringJoiner(", ", "{", "}");
                r.add("\"waveTeam\": " + rules.waveTeam.id + ", \"defaultTeam\": " + rules.defaultTeam.id);
                for(Field f : fields) r.add("\"" + f.getName() + "\": " + f.getBoolean(rules));
                made.add(r.toString());
            }
            j.add("\"" + planet.name + "\": " + made);
        }
        return j.toString();
    }

    static String mesh(Mesh mesh){
        FloatBuffer vertices = mesh.getVerticesBuffer().duplicate();
        ShortBuffer indices = mesh.getIndicesBuffer().duplicate();
        ByteBuffer all = ByteBuffer.allocate(vertices.limit() * 4).order(ByteOrder.nativeOrder());
        for(int i = 0; i < vertices.limit(); i++) all.putInt(i * 4, Float.floatToRawIntBits(vertices.get(i)));
        StringJoiner attributes = new StringJoiner(", ", "[", "]");
        for(VertexAttribute a : mesh.attributes) attributes.add("[\"" + a.alias + "\", " + a.components + ", " + a.type + ", " + a.normalized + ", " + a.size + "]");
        int count = mesh.getNumIndices();
        ByteBuffer shorts = ByteBuffer.allocate(count * 2).order(ByteOrder.nativeOrder());
        for(int i = 0; i < count; i++) shorts.putShort(i * 2, indices.get(i));
        return "{\"vertices\": " + digest(all, vertices.limit() * 4, true) + ", \"indices\": " + digest(shorts, count * 2, false) + ", \"attributes\": " + attributes
            + ", \"sizes\": [" + mesh.vertexSize + ", " + mesh.getNumVertices() + ", " + mesh.getMaxVertices() + ", " + mesh.getMaxIndices() + "]}";
    }

    /** A surface with all that a HexMesher can have: the spec has the same. */
    static class Bumps implements HexMesher{
        final boolean emissive;

        Bumps(boolean emissive){
            this.emissive = emissive;
        }

        @Override
        public float getHeight(Vec3 v){
            return v.x * v.y + v.z;
        }

        @Override
        public void getColor(Vec3 v, Color out){
            // Leaves some of what was there.
            if(v.x > 0f) out.set(Math.abs(v.x), Math.abs(v.y), Math.abs(v.z), 0.5f);
        }

        @Override
        public void getEmissiveColor(Vec3 v, Color out){
            if(v.y > 0f) out.set(Math.abs(v.z), 0.25f, Math.abs(v.x), Math.abs(v.y));
        }

        @Override
        public boolean isEmissive(){
            return emissive;
        }

        @Override
        public boolean skip(Vec3 v){
            return v.z > 0.5f;
        }
    }

    static String meshes(){
        StringJoiner j = new StringJoiner(",\n", "{\n", "\n}");
        for(int d = 0; d < 4; d++) j.add("\"sphere " + d + "\": " + mesh(MeshBuilder.buildIcosphere(d, 1.3f)));
        for(int d = 0; d < 4; d++) j.add("\"grid " + d + "\": " + mesh(MeshBuilder.buildPlanetGrid(PlanetGrid.create(d), new Color(0.2f, 0.4f, 0.6f, 0.8f), 1.7f)));
        for(int d = 0; d < 3; d++) j.add("\"color " + d + "\": " + mesh(MeshBuilder.buildHex(new Color(0.2f, 0.4f, 0.6f, 0.8f), d, 1.7f)));
        for(int d = 0; d < 4; d++) j.add("\"bumps " + d + "\": " + mesh(MeshBuilder.buildHex(new Bumps(false), d, 1.7f, 0.3f)));
        for(int d = 0; d < 4; d++) j.add("\"glow " + d + "\": " + mesh(MeshBuilder.buildHex(new Bumps(true), d, 0.7f, 0.3f)));
        // Too many corners for 16-bit indices.
        j.add("\"bumps 7\": " + mesh(MeshBuilder.buildHex(new Bumps(false), 7, 1.7f, 0.3f)));
        j.add("\"glow 7\": " + mesh(MeshBuilder.buildHex(new Bumps(true), 7, 1.7f, 0.3f)));
        j.add("\"noise\": " + mesh((Mesh)readMesh(new NoiseMesh(Planets.gier, 5, 2, new Color(0.2f, 0.4f, 0.6f, 0.8f), 0.4f, 3, 0.5f, 0.45f, 3f))));
        return j.toString();
    }

    /** Planets' meshes as a mod's files give them. */
    static final String[] modMeshes = {
        "{}",
        "{type: NoiseMesh, seed: 3, divisions: 2, radius: 0.7, octaves: 2, persistence: 0.6, scale: 2, mag: 0.8, color1: ff8040, color2: 204060, colorOct: 2, colorPersistence: 0.4, colorScale: 3, colorThreshold: 0.45}",
        "{type: noiseMesh, divisions: 1, color: 80ff20}",
        "{type: SunMesh, divisions: 2, octaves: 3, persistence: 0.3, scl: 1.7, pow: 1.2, mag: 1.5, colorScale: 0.9, colors: [ff0000, 00ff00, 0000ff]}",
        "{type: SunMesh, colors: [ff0000, 00ff00]}",
        "{type: HexSkyMesh, seed: 4, speed: 0.6, radius: 0.2, divisions: 2, color: 40ff8080, octaves: 2, persistence: 0.4, scale: 0.9, thresh: 0.6}",
        "{type: HexSkyMesh}",
        "{type: MultiMesh, meshes: [{divisions: 0}, {type: HexSkyMesh, divisions: 1}]}",
        "[{divisions: 0, color: ff0000}, {divisions: 1, seed: 2}]",
        "{type: MatMesh, mesh: {divisions: 0}, mat: {x: 1, y: 2.5, z: -3}}",
        "{type: MatMesh, mesh: {divisions: 0}, mat: [0.5, 1.5, 2]}",
        "{type: MatMesh, mesh: {divisions: 0}}",
        "{type: MatMesh, mesh: {divisions: 0}, mat: {}}",
        // The vectors of these are read from the matrix's own object.
        "{type: MatMesh, mesh: {divisions: 0}, mat: {translate: true, x: 2, y: 3}}",
        "{type: MatMesh, mesh: {divisions: 0}, mat: {scl: true, x: 2, z: 3}}",
        "{type: MatMesh, mesh: {divisions: 0}, mat: {trans: 1, rot: 1, y: 1, degrees: 40}}",
        "{type: MatMesh, mesh: {divisions: 0}, mat: {rotate: 1, x: 1, y: 1}}",
        "{type: MatMesh, mesh: {divisions: 0}, mat: {turn: 1}}",
        "{type: MatMesh, mesh: {divisions: 0}, mat: [1, 2]}",
        "{type: CubeMesh}",
    };

    static String modMeshes() throws Exception{
        Method parse = mindustry.mod.ContentParser.class.getDeclaredMethod("parseMesh", Planet.class, arc.util.serialization.JsonValue.class);
        parse.setAccessible(true);
        StringJoiner j = new StringJoiner(",\n", "[\n", "\n]");
        for(String text : modMeshes){
            String made;
            try{
                made = describe((GenericMesh)parse.invoke(new mindustry.mod.ContentParser(), Planets.gier, new arc.util.serialization.JsonReader().parse(text)));
            }catch(InvocationTargetException e){
                made = "{\"error\": \"" + arc.util.Strings.getFinalCause(e).getMessage().replace("\"", "\\\"") + "\"}";
            }
            j.add("[\"" + text + "\", " + made + "]");
        }
        return j.toString();
    }

    static String describe(GenericMesh mesh) throws Exception{
        if(mesh instanceof MatMesh) return "{\"mat\": " + bits(((Mat3D)read(mesh, MatMesh.class, "mat")).val, 0, 16) + ", \"of\": " + describe((GenericMesh)read(mesh, MatMesh.class, "mesh")) + "}";
        if(mesh instanceof MultiMesh){
            StringJoiner j = new StringJoiner(", ", "{\"all\": [", "]}");
            for(GenericMesh m : (GenericMesh[])read(mesh, MultiMesh.class, "meshes")) j.add(describe(m));
            return j.toString();
        }
        Shader shader = (Shader)read(mesh, PlanetMesh.class, "shader");
        String name = shader == Shaders.planet ? "planet" : shader == Shaders.clouds ? "clouds" : shader == Shaders.unlit ? "unlit" : "?";
        return "{\"shader\": \"" + name + "\"" + (mesh instanceof HexSkyMesh sky ? ", \"speed\": " + bits(sky.speed) : "") + ", \"mesh\": " + mesh((Mesh)readMesh((PlanetMesh)mesh)) + "}";
    }

    static Object readMesh(PlanetMesh mesh){
        try{
            return read(mesh, PlanetMesh.class, "mesh");
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    /** What the planets answer about rays and sectors. */
    static String queries(){
        StringJoiner j = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 120; i++){
            float seconds = rand.random(0f, 100000f);
            place(seconds, 0f);
            Planet planet = planets.get(new int[]{1, 4, 5}[i % 3] % planets.size);
            if(!planet.hasGrid()) planet = Planets.serpulo;
            Vec3 origin = vec(4f).add(planet.position), direction = new Vec3(planet.position).add(vec(1.2f)).sub(origin).nor();
            Ray ray = new Ray(origin, direction);
            // It normalizes what it is given.
            direction = ray.direction;
            float radius = rand.random(0.5f, 1.5f);
            Vec3 hit = planet.intersect(ray, radius);
            String at = hit == null ? "null" : bits(hit);
            Sector near = planet.getSector(ray), far = planet.getSector(ray, radius);
            Sector sector = planet.sectors.random(rand);
            Camera3D cam = camera();
            Mat3D mat = new Mat3D();
            planet.setPlane(sector, renderer.projector);
            String plane = "";
            try{
                for(String name : new String[]{"origin", "up", "right"}) plane += ", " + bits((Vec3)read(renderer.projector, PlaneBatch3D.class, name));
            }catch(Exception e){
                throw new RuntimeException(e);
            }
            j.add("{\"planet\": \"" + planet.name + "\", \"seconds\": " + bits(seconds) + ", \"origin\": " + bits(origin) + ", \"direction\": " + bits(direction) + ", \"radius\": " + bits(radius)
                + ", \"hit\": " + at + ", \"near\": " + (near == null ? -1 : near.id) + ", \"far\": " + (far == null ? -1 : far.id) + ", \"sector\": " + sector.id
                + ", \"camera\": " + told + ", \"lookAt\": " + bits(planet.lookAt(sector, new Vec3())) + ", \"project\": " + bits(planet.project(sector, cam, new Vec3()))
                + ", \"transform\": " + bits(planet.getTransform(mat).val, 0, 16) + ", \"plane\": [" + plane.substring(2) + "]}");
        }
        return j.toString();
    }

    static String told;

    /** A camera, and in told what it was made from. */
    static Camera3D camera(){
        Camera3D cam = new Camera3D();
        cam.fov = rand.random(20f, 100f);
        cam.near = rand.random(0.1f, 2f);
        cam.far = rand.random(50f, 200f);
        cam.perspective = !rand.chance(0.25);
        cam.position.set(vec(10f));
        int width = rand.random(100, 2000), height = rand.random(100, 2000);
        cam.resize(width, height);
        // Where it looks, at times along its up, or where it is.
        Vec3 target = switch(rand.random(0, 6)){
            case 0 -> new Vec3(cam.position).add(0f, 2f, 0f);
            case 1 -> new Vec3(cam.position).sub(0f, 2f, 0f);
            case 2 -> new Vec3(cam.position);
            default -> vec(3f);
        };
        cam.lookAt(target);
        cam.update();
        told = "[" + bits(cam.fov) + ", " + bits(cam.near) + ", " + bits(cam.far) + ", " + cam.perspective + ", " + bits(cam.position) + ", " + width + ", " + height + ", " + bits(target) + "]";
        return cam;
    }

    static String cameras(){
        StringJoiner j = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 80; i++){
            Camera3D cam = camera();
            Vec3 point = vec(8f), screen = new Vec3(rand.random(1280f), rand.random(720f), rand.random(1f));
            float[] view = {rand.random(100f), rand.random(100f), rand.random(200f, 900f), rand.random(200f, 900f)};
            mouseX = rand.random(0, 1280);
            mouseY = rand.random(0, 720);
            j.add("{\"camera\": " + told + ", \"point\": " + bits(point) + ", \"screen\": " + bits(screen) + ", \"view\": " + bits(view, 0, 4) + ", \"mouse\": [" + mouseX + ", " + mouseY + "]"
                + ", \"direction\": " + bits(cam.direction) + ", \"up\": " + bits(cam.up)
                + ", \"projection\": " + bits(cam.projection.val, 0, 16) + ", \"lens\": " + bits(cam.view.val, 0, 16)
                + ", \"combined\": " + bits(cam.combined.val, 0, 16) + ", \"inverse\": " + bits(cam.invProjectionView.val, 0, 16)
                + ", \"project\": [" + bits(cam.project(new Vec3(point))) + ", " + bits(cam.project(new Vec3(point), view[0], view[1], view[2], view[3])) + "]"
                + ", \"unproject\": [" + bits(cam.unproject(new Vec3(screen))) + ", " + bits(cam.unproject(new Vec3(screen), view[0], view[1], view[2], view[3])) + "]"
                + ", \"rays\": [" + ray(cam.getMouseRay()) + ", " + ray(cam.getPickRay(screen.x, screen.y)) + ", " + ray(cam.getPickRay(screen.x, screen.y, view[0], view[1], view[2], view[3])) + "]"
                + ", \"inside\": [" + cam.frustum.containsPoint(point) + ", " + cam.frustum.containsSphere(point, 1.5f) + "]}");
        }
        return j.toString();
    }

    static String ray(Ray ray){
        return bits(ray.origin) + ", " + bits(ray.direction);
    }

    /** A number that none of the methods round. */
    static float coordinate(){
        return rand.random(-10f, 10f);
    }

    static void clean(){
        events.clear();
        Gl.reset();
        for(String cap : caps.values()) state.put(cap, "false");
        state.put("depthMask", "true");
        state.remove("culled");
        boundTexture = null;
    }

    /** One thing done to a batch: ["method", ...numbers]. */
    static String op(VertexBatch3D batch, int kind, int size){
        Vec3 a = vec(5f), b = vec(5f), c = vec(5f), d = vec(5f);
        Color color = color();
        float x = coordinate(), y = coordinate(), z = coordinate();
        switch(kind){
            case 0 -> { batch.color(color); return "[\"color\", " + bits(color) + "]"; }
            case 1 -> { batch.color(color.r, color.g, color.b, color.a); return "[\"rgba\", " + bits(color) + "]"; }
            case 2 -> { batch.color(x); return "[\"bits\", " + bits(x) + "]"; }
            case 3 -> { batch.texCoord(x, y); return "[\"texCoord\", " + bits(new float[]{x, y}, 0, 2) + "]"; }
            case 4 -> { batch.normal(a); return "[\"normal\", " + bits(a) + "]"; }
            case 5 -> { batch.normal(x, y, z); return "[\"normals\", " + bits(new float[]{x, y, z}, 0, 3) + "]"; }
            case 6 -> { batch.vertex(a); return "[\"vertex\", " + bits(a) + "]"; }
            case 7 -> { batch.vertex(a, color); return "[\"colored\", " + bits(a) + ", " + bits(color) + "]"; }
            case 8 -> { batch.vertex(x, y, z); return "[\"xyz\", " + bits(new float[]{x, y, z}, 0, 3) + "]"; }
            case 9 -> { batch.vertex(x, y, z, a.x); return "[\"xyzBits\", " + bits(new float[]{x, y, z, a.x}, 0, 4) + "]"; }
            case 10 -> {
                float[] floats = new float[size];
                for(int i = 0; i < size; i++) floats[i] = coordinate();
                batch.vertex(floats);
                return "[\"floats\", " + bits(floats, 0, size) + "]";
            }
            case 11 -> { batch.tri(a, b, c, color); return "[\"tri\", " + bits(a) + ", " + bits(b) + ", " + bits(c) + ", " + bits(color) + "]"; }
            case 12 -> { batch.tri2(a, b, c, color); return "[\"tri2\", " + bits(a) + ", " + bits(b) + ", " + bits(c) + ", " + bits(color) + "]"; }
            case 13 -> {
                batch.tri(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, color);
                return "[\"triangle\", " + bits(a) + ", " + bits(b) + ", " + bits(c) + ", " + bits(color) + "]";
            }
            case 14 -> { batch.quad(a, b, c, d, color); return "[\"quad\", " + bits(a) + ", " + bits(b) + ", " + bits(c) + ", " + bits(d) + ", " + bits(color) + "]"; }
            default -> { batch.flush(Gl.lines); return "[\"flush\"]"; }
        }
    }

    /** A batch of every kind of vertex, and all its methods in a random order. */
    static String batches() throws Exception{
        StringJoiner all = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 12; i++){
            boolean normals = i % 2 == 1, colors = i / 2 % 2 == 0;
            int coords = i / 4;
            VertexBatch3D batch = new VertexBatch3D(200 + i, normals, colors, coords);
            name((Shader)read(batch, VertexBatch3D.class, "shader"), "vertexbatch");
            Mat3D proj = new Mat3D().setToLookAt(vec(1f), Vec3.Y);
            batch.proj(proj);
            clean();
            noting = true;
            int size = 3 + (normals ? 3 : 0) + (colors ? 1 : 0) + coords * 2, set = 0;
            StringJoiner ops = new StringJoiner(", ", "[", "]"), counts = new StringJoiner(", ", "[", "]");
            for(int k = 0; k < 60; k++){
                int kind = rand.random(0, 15);
                // No more texture coordinates than the vertex has: the next would run into the next vertex.
                if(kind == 3 && set++ >= coords) kind = 6;
                if(kind != 3 && kind > 5) set = 0;
                ops.add(op(batch, kind, size));
                counts.add("" + batch.getNumVertices());
            }
            ops.add(op(batch, 15, size));
            noting = false;
            all.add("{\"max\": " + batch.getMaxVertices() + ", \"normals\": " + normals + ", \"colors\": " + colors + ", \"coords\": " + coords + ", \"proj\": " + bits(proj.val, 0, 16)
                + ",\n\"ops\": " + ops + ",\n\"counts\": " + counts + ",\n\"events\": [" + events.toString(",\n") + "]}");
        }
        return all.toString();
    }

    static Method batchMethod(String name, Class<?>... types) throws Exception{
        Method m = Batch.class.getDeclaredMethod(name, types);
        m.setAccessible(true);
        return m;
    }

    /** Sprites on a plane, both as a region and as the corners' numbers, of two textures and past what a mesh holds. */
    static String planes() throws Exception{
        Method region = batchMethod("draw", TextureRegion.class, float.class, float.class, float.class, float.class, float.class, float.class, float.class);
        Method corners = batchMethod("draw", Texture.class, float[].class, int.class, int.class);
        Method flush = batchMethod("flush"), tint = batchMethod("setPackedColor", float.class);
        StringJoiner all = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 6; i++){
            int max = 150 + i * 40;
            PlaneBatch3D batch = new PlaneBatch3D(max);
            name((Shader)read(read(batch, PlaneBatch3D.class, "batch"), VertexBatch3D.class, "shader"), "vertexbatch");
            Mat3D proj = new Mat3D().setToLookAt(vec(1f), Vec3.Y);
            Vec3 origin = vec(3f), up = vec(2f), right = vec(2f);
            float scaling = rand.random(0.1f, 3f);
            batch.proj(proj);
            batch.setPlane(origin, up, right);
            // The first is as it comes.
            if(i > 0) batch.setScaling(scaling);
            clean();
            noting = true;
            StringJoiner ops = new StringJoiner(", ", "[", "]");
            for(int k = 0; k < 24; k++){
                String texture = rand.chance(0.3) ? "error" : "plain";
                switch(rand.random(0, 5)){
                    case 0 -> {
                        Color c = color();
                        tint.invoke(batch, c.toFloatBits());
                        ops.add("[\"color\", " + bits(c) + "]");
                    }
                    case 1 -> {
                        flush.invoke(batch);
                        ops.add("[\"flush\"]");
                    }
                    case 2, 3 -> {
                        float[] f = new float[7];
                        for(int n = 0; n < 7; n++) f[n] = coordinate();
                        f[6] *= 40f;
                        region.invoke(batch, Core.atlas.find(texture), f[0], f[1], f[2], f[3], f[4], f[5], f[6]);
                        ops.add("[\"region\", \"" + texture + "\", " + bits(f, 0, 7) + "]");
                    }
                    default -> {
                        int offset = rand.random(0, 5), sprites = rand.random(1, 4);
                        float[] f = new float[offset + sprites * 24 + 3];
                        for(int n = 0; n < f.length; n++) f[n] = coordinate();
                        corners.invoke(batch, Core.atlas.find(texture).texture, f, offset, sprites * 24);
                        ops.add("[\"corners\", \"" + texture + "\", " + offset + ", " + sprites * 24 + ", " + bits(f, 0, f.length) + "]");
                    }
                }
            }
            flush.invoke(batch);
            ops.add("[\"flush\"]");
            noting = false;
            all.add("{\"max\": " + max + ", \"proj\": " + bits(proj.val, 0, 16) + ", \"plane\": [" + bits(origin) + ", " + bits(up) + ", " + bits(right) + "]"
                + (i > 0 ? ", \"scaling\": " + bits(scaling) : "") + ",\n\"ops\": " + ops + ",\n\"events\": [" + events.toString(",\n") + "]}");
        }
        return all.toString();
    }

    /** The fields that Planet itself declares, of new ones. orbitOffset is by the id, which is as many as there were. */
    static String fresh() throws Exception{
        Planet lone = new Planet("fresh-lone", null, 1.3f);
        Planet child = new Planet("fresh-child", lone, 0.7f, 2), second = new Planet("fresh-second", lone, 0.45f, 1);
        StringJoiner all = new StringJoiner(",\n", "{", "}");
        for(Planet planet : new Planet[]{lone, child, second}){
            StringJoiner j = new StringJoiner(", ", "{", "}");
            for(Field f : Planet.class.getDeclaredFields()){
                if(Modifier.isStatic(f.getModifiers()) || !Modifier.isPublic(f.getModifiers()) || f.getName().equals("orbitOffset")) continue;
                Object value = f.get(planet);
                String told = value instanceof Float x ? "{\"float\": " + bits(x) + "}" : value instanceof Color c ? "{\"color\": " + bits(c) + "}"
                    : value instanceof Boolean || value instanceof Integer ? "" + value : value instanceof String ? "\"" + value + "\""
                    : value instanceof Planet other ? "{\"planet\": \"" + other.name + "\"}" : value instanceof Seq<?> seq ? "{\"size\": " + seq.size + "}" : null;
                if(told != null) j.add("\"" + f.getName() + "\": " + told);
            }
            all.add("\"" + planet.name + "\": " + j);
        }
        return all.toString();
    }
}
