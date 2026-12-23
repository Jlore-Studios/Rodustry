// Rodustry: original file (GPL-3.0).
// The frames that Renderer.draw() makes, written to RODUSTRY_OUT/vectors/liquids-frame.json
// (tests/core/core/RendererFrame.spec.luau). Run it with the class it uses:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsLiquidsFrame.java tools/extract/VectorsView.java
//
// Upstream's Renderer and Pixelator run on upstream's own sorting batch, and on an OpenGL that does nothing but note what
// it is told, as VectorsRenderers' does. What the renderer has others draw (blocks, fog, overlays, planets, bloom, ...)
// are stand-ins that tell when they are asked. "frames" are frames of one renderer, with all that each was given; "after"
// is how it leaves the camera, the renderer's scale and its buffers. "drawn" is, in order:
//   ["at", layer]                      what the batch was told to run at this layer, until the next of these
//   ["told", what]                     a stand-in was asked, or an event was fired
//   ["target", "width height"]         what is drawn into from here on, by its size, or "screen"
//   ["clear", abgr]
//   ["blit", "width height", shader]   a buffer with a shader, and "disabled" after it when it blends with nothing
//   ["proj", x scale, y scale, x, y]   the projection of the sprites after it, when it isn't the one before
//   ["r" ...] and ["q" ...]            VectorsView's sprites and quads; one with a shader is ["shaded", shader, it]
// "shots" are takeMapScreenshot()'s, up to where it reads the picture's pixels. "init" is what init() leaves.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.gl.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.MapObjectives.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.graphics.g3d.*;
import mindustry.input.*;
import mindustry.maps.*;
import mindustry.world.*;
import mindustry.world.blocks.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.*;
import java.nio.charset.*;
import java.nio.file.Paths;
import java.util.*;

import static rodustry.VectorsView.*;

public class VectorsLiquidsFrame{
    static final Rand rand = new Rand(1160);
    static final Seq<String> events = new Seq<>();
    static int width = 640, height = 400;

    static Renderer renderer;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        // Arc's own library, from its checkout: a mesh's vertices are in memory it hands out.
        java.io.File root = new java.io.File("").getAbsoluteFile();
        while(!new java.io.File(root, "upstream/arc").exists()) root = root.getParentFile();
        System.load(new java.io.File(root, "upstream/arc/natives/natives-desktop/libs/libarc" + (System.getProperty("os.arch").equals("aarch64") ? "arm" : "") + "64.so").getPath());
        VectorsView.setup();
        GL20 before = Core.gl, before20 = Core.gl20;
        Graphics graphics = Core.graphics;
        try{
            withContent(() -> {
                Core.graphics = new MockGraphics(){
                    @Override public int getWidth(){ return width; }
                    @Override public int getHeight(){ return height; }
                };
                gl();
                Core.batch = new Sorted();
                java.nio.file.Files.write(dir.resolve("liquids-frame.json"), all().getBytes(StandardCharsets.UTF_8));
            });
        }finally{
            Core.gl = before;
            Core.gl20 = before20;
            Core.graphics = graphics;
        }
    }

    // What is noted.

    static void told(String what){
        events.add("[\"told\", \"" + what + "\"]");
    }

    static Runnable tells(String what){
        return () -> told(what);
    }

    /** A sprite with the color there is, and then another color: what is drawn next has it, unless it is reset. */
    static void mark(int n){
        Draw.rect("plain", n, 2);
        Draw.color(n / 32f, 0.5f, 0.25f, 1f);
    }

    static String take(){
        String out = "[" + events.toString(", ") + "]";
        events.clear();
        return out;
    }

    static int ids, bound, clearColor, program;
    static boolean blending = true;
    static int boundTexture;
    static final IntMap<String> sizes = new IntMap<>();

    static void gl(){
        InvocationHandler driver = (self, method, args) -> {
            String name = method.getName();
            switch(name){
                case "glGetShaderiv", "glGetProgramiv" -> {
                    int what = (int)args[1];
                    ((IntBuffer)args[2]).put(0, what == GL20.GL_ACTIVE_UNIFORMS || what == GL20.GL_ACTIVE_ATTRIBUTES ? 0 : 1);
                }
                case "glCheckFramebufferStatus" -> { return GL20.GL_FRAMEBUFFER_COMPLETE; }
                case "glBindFramebuffer" -> bound = (int)args[1];
                // What a FrameBuffer does as it begins, and as it ends, and never else.
                case "glViewport" -> events.add(bound == 0 ? "[\"target\", \"screen\"]" : "[\"target\", \"" + args[2] + " " + args[3] + "\"]");
                case "glClearColor" -> clearColor = Float.floatToRawIntBits(new Color((float)args[0], (float)args[1], (float)args[2], (float)args[3]).toFloatBits());
                case "glClear" -> events.add("[\"clear\", " + Integer.toUnsignedString(clearColor) + "]");
                case "glBindTexture" -> boundTexture = (int)args[1];
                case "glTexImage2D" -> sizes.put(boundTexture, args[3] + " " + args[4]);
                case "glUseProgram" -> program = (int)args[0];
                case "glEnable" -> { if((int)args[0] == GL20.GL_BLEND) blending = true; }
                case "glDisable" -> { if((int)args[0] == GL20.GL_BLEND) blending = false; }
                case "glDrawElements", "glDrawArrays" -> events.add("[\"blit\", \"" + sizes.get(boundTexture) + "\", \"" + programName() + "\"" + (blending ? "" : ", \"disabled\"") + "]");
            }
            Class<?> type = method.getReturnType();
            if(type == int.class) return name.startsWith("glGen") || name.startsWith("glCreate") ? ++ids : 0;
            if(type == boolean.class) return false;
            if(type == String.class) return "";
            return null;
        };
        Core.gl = Core.gl20 = (GL20)Proxy.newProxyInstance(GL20.class.getClassLoader(), new Class<?>[]{GL20.class}, driver);
    }

    static String shader(java.util.function.Predicate<Shader> is){
        try{
            for(Field f : Shaders.class.getDeclaredFields()) if(f.get(null) instanceof Shader s && is.test(s)) return f.getName().toLowerCase();
        }catch(Exception e){
            throw new RuntimeException(e);
        }
        throw new IllegalStateException("an unknown shader");
    }

    static String programName(){
        return shader(s -> {
            try{
                return (int)field(Shader.class, "program").get(s) == program;
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
    }

    /** Upstream's batch, which sorts, and notes what it comes to draw. */
    static final class Sorted extends SpriteBatch{
        final float[] noted = new float[4];

        Sorted(){
            super(0);
        }

        void add(String text){
            float[] m = projectionMatrix.val, now = {m[Mat.M00], m[Mat.M11], m[Mat.M02], m[Mat.M12]};
            if(!Arrays.equals(now, noted)){
                System.arraycopy(now, 0, noted, 0, 4);
                events.add("[\"proj\", " + f(now[0]) + ", " + f(now[1]) + ", " + f(now[2]) + ", " + f(now[3]) + "]");
            }
            events.add(customShader == null ? text : "[\"shaded\", \"" + shader(s -> s == customShader) + "\", " + text + "]");
        }

        /** Now, or when its turn comes. */
        void later(String text){
            if(sort && !flushing) super.draw(() -> add(text));
            else add(text);
        }

        @Override
        protected void draw(Runnable request){
            if(!sort || flushing){
                request.run();
                return;
            }
            float at = z;
            super.draw(() -> {
                events.add("[\"at\", " + full(at) + "]");
                request.run();
            });
        }

        @Override
        protected void draw(Texture texture, float[] vertices, int offset, int count){
            Seq<String> out = new Seq<>();
            quads(out, texture, vertices, offset, count, z, blending);
            for(String text : out) later(text);
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            TextureRegion own = region;
            if(!(region.texture instanceof VectorsView.Tex)){
                own = new TextureRegion(new VectorsView.Tex(region.texture.width + " " + region.texture.height, region.texture.width, region.texture.height));
                own.set(region.u, region.v, region.u2, region.v2);
            }
            later(sprite(own, x, y, originX, originY, width, height, rotation, colorPacked, mixColorPacked, z, blending));
        }
    }

    // The stand-ins.

    static class Ground extends FloorRenderer{
        @Override public void drawFloor(){ told("floor.drawFloor"); }
        @Override public void beginDraw(){ told("floor.beginDraw"); }
        @Override public void drawLayer(CacheLayer layer){ told("floor.drawLayer " + (layer == CacheLayer.walls)); }
    }

    static class Boxes extends BlockRenderer{
        @Override public void checkChanges(){ told("blocks.checkChanges"); }
        @Override public void processBlocks(){ told("blocks.processBlocks"); mark(1); }
        @Override public void drawShadows(){ told("blocks.drawShadows"); }
        @Override public void drawDarkness(){ told("blocks.drawDarkness"); }
        @Override public void drawBlocks(){ told("blocks.drawBlocks"); mark(2); }
    }

    static class Over extends OverlayRenderer{
        @Override public void drawBottom(){ told("overlays.drawBottom"); }
        @Override public void drawTop(){ told("overlays.drawTop"); }
    }

    /** FogRenderer and FogControl are final: drawing fog asks the player's team first, and stops where nothing was discovered. */
    static class Viewer extends Player{
        @Override public Team team(){
            told("fog.drawFog");
            return Team.sharded;
        }
    }

    static class Lamps extends LightRenderer{
        static Runnable added;
        @Override public void add(Runnable run){ told("lights.add"); added = run; }
        @Override public void draw(){ told("lights.draw"); added.run(); mark(3); }
    }

    static class Globe extends PlanetRenderer{
        @Override public void render(PlanetParams p){ told("planets.render " + p.viewW + " " + p.viewH + " " + p.alwaysDrawAtmosphere + " " + p.drawUi); }
    }

    static class Glow extends Bloom{
        @Override public void resize(int width, int height){ told("bloom.resize " + width + " " + height); }
        @Override public void setBloomIntensity(float intensity){ told("bloom.setBloomIntensity " + full(intensity)); }
        @Override public void capture(){ told("bloom.capture " + blurPasses); }
        @Override public void render(){ told("bloom.render"); }
    }

    static class Hands extends InputHandler{
        @Override public void useSchematic(Schematic schem, boolean checkHidden){}
        @Override public void drawCommanded(){ told("input.drawCommanded"); mark(4); }
    }

    static class Lander implements LaunchAnimator{
        @Override public void drawLaunch(){ told("launch.drawLaunch"); }
        @Override public void drawLaunchGlobalZ(){ told("launch.drawLaunchGlobalZ"); mark(5); }
        @Override public void beginLaunch(boolean launching){}
        @Override public void endLaunch(){}
        @Override public void updateLaunch(){}
        @Override public float launchDuration(){ return 100f; }
        @Override public float zoomLaunch(){ return 1f; }
    }

    static class Marker extends ObjectiveMarker{
        final int id;
        Marker(int id){ this.id = id; }
        @Override public void draw(float scale){ told("marker " + id + " " + full(scale)); mark(6 + id); }
        @Override public void drawLight(float scale){ told("light " + id + " " + full(scale)); mark(6 + id); }
    }

    static class Goal extends MapObjective{
        @Override public boolean update(){ return false; }
    }

    static class Thing extends EffectState{
        int id;
        float clip;
        @Override public float clipSize(){ return clip; }
        @Override public void draw(){ told("entity " + id); mark(20 + id); }
    }

    static class Screens extends UI{
        @Override public void showInfo(String text){ told("ui.showInfo " + text); }
        @Override public void showException(String text, Throwable e){ told("ui.showException " + text); }
        @Override public void showErrorMessage(String text){ told("ui.showErrorMessage " + text); }
    }

    /** Files by name: one called "none" isn't there. */
    static class Shelf extends AssetManager{
        final ObjectMap<String, Texture> textures = new ObjectMap<>();
        final Seq<AssetDescriptor<?>> asked = new Seq<>();

        Shelf(){
            super(name -> new Fi(name){
                @Override public boolean exists(){ return !name.startsWith("none"); }
            });
        }

        @Override public synchronized boolean isLoaded(String name, Class type){
            return textures.containsKey(name);
        }

        @Override public synchronized <T> AssetDescriptor<T> load(String name, Class<T> type, AssetLoaderParameters<T> parameters){
            var p = (arc.assets.loaders.TextureLoader.TextureParameter)(Object)parameters;
            told("assets.load " + name + (p == null ? "" : " " + p.wrapU + " " + p.wrapV + " " + p.minFilter + " " + p.magFilter));
            AssetDescriptor<T> asked = new AssetDescriptor<>(name, type, parameters);
            this.asked.add(asked);
            return asked;
        }

        @Override public synchronized <T> AssetDescriptor<T> load(String name, Class<T> type){
            return load(name, type, null);
        }

        @Override public void finishLoadingAsset(AssetDescriptor asset){
            told("assets.finishLoadingAsset " + asset.fileName);
            textures.put(asset.fileName, new VectorsView.Tex(asset.fileName, 300, 200));
        }

        @Override public synchronized <T> T get(String name, Class<T> type){
            return (T)textures.get(name);
        }
    }

    // The frames.

    static StringJoiner object;

    static void put(String name, Object value){
        object.add("\"" + name + "\": " + (value instanceof String s && !s.startsWith("[") ? "\"" + s + "\"" : value instanceof Float v ? full(v) : "" + value));
    }

    static boolean flip(String name, double chance){
        boolean value = rand.chance(chance);
        put(name, value);
        return value;
    }

    static float some(String name, float from, float to){
        float value = rand.random(from, to);
        put(name, value);
        return value;
    }

    static String all() throws Exception{
        // Walls to see the hitboxes of.
        Vars.world.resize(5, 5);
        Vars.world.beginMapLoad();
        Vars.world.tiles.fill();
        Vars.world.endMapLoad();
        for(int i = 0; i < 25; i += 3) Vars.world.tile(i % 5, i / 5).setBlock(Blocks.stoneWall);
        Groups.clear();

        Vars.headless = false;
        Vars.control = (Control)unsafe(Control.class);
        Vars.control.input = (InputHandler)unsafe(Hands.class);
        Vars.ui = (UI)unsafe(Screens.class);
        Vars.player = new Viewer();
        Core.assets = new Shelf();
        renderer = Vars.renderer = new Renderer();
        BlockRenderer blocks = (BlockRenderer)unsafe(Boxes.class);
        field(BlockRenderer.class, "floor").set(blocks, unsafe(Ground.class));
        set(renderer, "blocks", blocks);
        set(renderer, "overlays", unsafe(Over.class));
        Vars.fogControl = (FogControl)unsafe(FogControl.class);
        set(renderer, "lights", unsafe(Lamps.class));
        renderer.planets = (PlanetRenderer)unsafe(Globe.class);
        field(MapPreviewLoader.class, "check").set(null, tells("checkPreviews"));
        for(Trigger trigger : new Trigger[]{Trigger.preDraw, Trigger.draw, Trigger.drawOver, Trigger.postDraw}) Events.run(trigger, tells("event " + trigger));
        renderer.addCustomBackground("mine", () -> { told("custom"); mark(30); });

        StringJoiner frames = new StringJoiner(",\n", "[\n", "\n]"), shots = new StringJoiner(",\n", "[\n", "\n]");
        for(int f = 0; f < 60; f++) frames.add(frame(f));
        // World's size, a phone, and whether its memory is asked for.
        Object[][] worlds = {{5, false, true}, {701, false, true}, {702, false, true}, {515, true, true}, {516, true, true}, {516, true, false}};
        for(Object[] world : worlds) shots.add(shot((int)world[0], (boolean)world[1], (boolean)world[2]));
        String init = init();
        Vars.headless = true;
        return "{\"frames\": " + frames + ",\n\"shots\": " + shots + ",\n\"init\": " + init + "}\n";
    }

    static final float[] layers = {Layer.min, Layer.background, Layer.floor, Layer.block - 1f, Layer.block, Layer.blockBuilding, Layer.turret, Layer.power, Layer.bullet, Layer.effect, Layer.shields, Layer.buildBeam, Layer.overlayUI, Layer.fogOfWar, Layer.space, Layer.light, Layer.darkness, Layer.plans, Layer.end, Layer.max};

    static String frame(int f) throws Exception{
        object = new StringJoiner(", ", "{", "}");
        Rules rules = Vars.state.rules;
        if(f > 0 && rand.chance(0.2)){
            width = rand.random(300, 900);
            height = rand.random(300, 900);
        }
        put("width", width);
        put("height", height);
        Camera camera = Core.camera;
        camera.position.set(some("x", -20f, 60f), some("y", -20f, 60f));
        camera.width = some("w", 80f, 400f);
        camera.height = some("h", 80f, 400f);
        int lost = rand.random(12);
        put("lost", lost);
        if(lost == 0) camera.position.x = Float.NaN;
        if(lost == 1) camera.position.y = Float.NaN;
        Vars.player.set(some("playerX", 0f, 60f), some("playerY", 0f, 60f));
        renderer.animateWater = flip("water", 0.5);
        renderer.animateShields = flip("shields", 0.5);
        renderer.drawLight = flip("drawLight", 0.7);
        rules.lighting = flip("lighting", 0.7);
        Vars.enableDarkness = flip("darkness", 0.7);
        rules.fog = flip("fog", 0.5);
        renderer.pixelate = flip("pixelate", 0.35);
        renderer.targetscale = some("target", 0.6f, 6f);
        renderer.camerascale = some("scale", 0.6f, 6f);
        renderer.bloom = flip("bloom", 0.6) ? (Bloom)unsafe(Glow.class) : null;
        Core.settings.clear();
        if(flip("set", 0.6)){
            int intensity = rand.random(0, 16), blur = rand.random(1, 8);
            put("intensity", intensity);
            put("blur", blur);
            Core.settings.put("bloomintensity", intensity);
            Core.settings.put("bloomblur", blur);
        }
        Core.settings.put("drawhitboxes", flip("hitboxes", 0.3));

        // None, one that lands, or one that is done.
        int launch = rand.random(2);
        put("launch", launch);
        set(renderer, "launchAnimator", launch == 0 ? null : new Lander());
        renderer.landTime = launch == 1 ? 50f : 0f;

        // What only some worlds have, and sprites on many layers.
        rules.env = rand.random(3);
        put("env", rules.env);
        renderer.envRenderers.clear();
        StringJoiner at = new StringJoiner(", ", "[", "]");
        float[] probes = new float[8];
        for(int i = 0; i < probes.length; i++){
            probes[i] = layers[rand.random(layers.length - 1)] + (rand.chance(0.5) ? 0f : rand.random(-1.2f, 1.2f));
            at.add(full(probes[i]));
        }
        put("probes", at);
        for(int mask = 0; mask < 4; mask++){
            int of = mask;
            renderer.addEnvRenderer(mask, () -> {
                told("env " + of);
                if(of == 0) for(int i = 0; i < probes.length; i++){
                    Draw.z(probes[i]);
                    mark(10 + i);
                }
            });
        }

        // Markers: [world, light, autoscale] each.
        rules.objectives.all.clear();
        StringJoiner goals = new StringJoiner(", ", "[", "]");
        int id = 0;
        for(int i = 0; i < 3; i++){
            Goal goal = new Goal();
            boolean done = rand.chance(0.3);
            if(done) goal.done();
            goal.markers = new ObjectiveMarker[2];
            StringJoiner markers = new StringJoiner(", ", "[", "]");
            for(int m = 0; m < 2; m++) goal.markers[m] = marker(id++, markers);
            rules.objectives.all.add(goal);
            goals.add("[" + done + ", " + markers + "]");
        }
        put("goals", goals);
        StringJoiner world = new StringJoiner(", ", "[", "]"), light = new StringJoiner(", ", "[", "]");
        Vars.state.markers.worldMarkers.clear();
        Vars.state.markers.lightMarkers.clear();
        for(int i = 0; i < 2; i++) Vars.state.markers.worldMarkers.add(marker(id++, world));
        for(int i = 0; i < 2; i++) Vars.state.markers.lightMarkers.add(marker(id++, light));
        put("worldMarkers", world);
        put("lightMarkers", light);

        Groups.draw.clear();
        StringJoiner things = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < 4; i++){
            Thing thing = new Thing();
            thing.id = i;
            thing.clip = rand.random(5f, 60f);
            thing.set(rand.random(-200f, 260f), rand.random(-200f, 260f));
            Groups.draw.add(thing);
            things.add("[" + full(thing.x) + ", " + full(thing.y) + ", " + full(thing.clip) + "]");
        }
        put("things", things);

        // What is behind it all.
        String[] pictures = {null, "none.png", "sky.jpg", "a.png", "b.png"};
        rules.backgroundTexture = pictures[rand.random(pictures.length - 1)];
        if(rules.backgroundTexture != null) put("picture", rules.backgroundTexture);
        rules.backgroundScl = some("scl", 0.2f, 3f);
        rules.backgroundSpeed = rand.chance(0.3) ? 0f : rand.random(50f, 30000f);
        put("speed", rules.backgroundSpeed);
        rules.backgroundOffsetX = some("offsetX", -1f, 1f);
        rules.backgroundOffsetY = some("offsetY", -1f, 1f);
        int planet = rand.random(2);
        put("planet", planet);
        rules.planetBackground = planet == 0 ? null : new PlanetParams();
        if(planet != 0) rules.planetBackground.drawSkybox = planet == 1;
        int custom = rand.random(2);
        put("custom", custom);
        rules.customBackgroundCallback = custom == 0 ? null : custom == 1 ? "mine" : "missing";

        begin();
        if(renderer.pixelate) renderer.pixelator.drawPixelate();
        else renderer.draw();
        // Nothing of the frame is left over: this is drawn at once.
        mark(31);
        put("drawn", take());
        put("after", after());
        return object.toString();
    }

    static Marker marker(int id, StringJoiner note){
        Marker marker = new Marker(id);
        marker.world = rand.chance(0.6) ? 1 : -1;
        marker.light = rand.chance(0.6) ? 1 : -1;
        marker.autoscale = rand.chance(0.5);
        note.add("[" + marker.world + ", " + marker.light + ", " + marker.autoscale + "]");
        return marker;
    }

    static void begin(){
        Gl.enable(Gl.blend);
        Arrays.fill(((Sorted)Core.batch).noted, 0f);
        Draw.reset();
        Draw.blend();
        Draw.z(0f);
        events.clear();
    }

    static String after(){
        Camera camera = Core.camera;
        return "[" + full(camera.position.x) + ", " + full(camera.position.y) + ", " + full(camera.width) + ", " + full(camera.height) + ", " + full(renderer.targetscale)
            + ", " + renderer.effectBuffer.getWidth() + ", " + renderer.effectBuffer.getHeight() + ", " + (renderer.backgroundBuffer == null) + "]";
    }

    static String shot(int size, boolean mobile, boolean checked) throws Exception{
        object = new StringJoiner(", ", "{", "}");
        put("size", size);
        put("mobile", mobile);
        put("checked", checked);
        Vars.mobile = mobile;
        Vars.checkScreenshotMemory = checked;
        Tiles tiles = Vars.world.tiles;
        Vars.world.tiles = new Tiles(size, size);
        Core.camera.position.set(10f, 20f);
        Core.camera.width = 300f;
        Core.camera.height = 200f;
        Core.settings.clear();
        renderer.landTime = 0f;
        // Upstream's Pixelator would end a buffer here that it never began.
        renderer.pixelate = false;
        begin();
        // With nothing to write the file, it fails there, after all that it draws.
        Vars.mainExecutor = null;
        renderer.takeMapScreenshot();
        put("drawn", take());
        put("after", after());
        put("left", "[" + renderer.drawWeather + ", " + Vars.disableUI + ", " + Lod.disable + "]");
        Vars.world.tiles = tiles;
        Vars.mobile = false;
        Vars.checkScreenshotMemory = true;
        return object.toString();
    }

    static String names(TextureRegion[] regions){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(TextureRegion region : regions) out.add("\"" + name(region) + "\"");
        return out.toString();
    }

    static String init() throws Exception{
        object = new StringJoiner(", ", "{", "}");
        VectorsView.sprites();
        Shelf shelf = new Shelf();
        Core.assets = shelf;
        Core.settings.clear();
        renderer = Vars.renderer = new Renderer();
        events.clear();
        renderer.init();
        put("told", take());
        // Bloom that is asked for again, turned off, can't be made, and can.
        StringJoiner blooms = new StringJoiner(", ", "[", "]");
        Bloom first = renderer.bloom;
        blooms.add("" + (first != null));
        renderer.toggleBloom(true);
        blooms.add("" + (renderer.bloom == first));
        renderer.toggleBloom(false);
        blooms.add("" + (renderer.bloom == null));
        Files files = Core.files;
        Core.files = null;
        events.clear();
        renderer.toggleBloom(true);
        blooms.add("" + (renderer.bloom == null && !Core.settings.getBool("bloom", true)));
        put("failed", take());
        Core.files = files;
        renderer.toggleBloom(true);
        blooms.add("" + (renderer.bloom != null));
        put("blooms", blooms);
        put("bubbles", names(renderer.bubbles));
        put("splashes", names(renderer.splashes));
        put("fluid", "[" + names(renderer.fluidFrames[0]) + ", " + names(renderer.fluidFrames[1]) + "]");
        StringJoiner masks = new StringJoiner(", ", "[", "]");
        for(var env : renderer.envRenderers) masks.add("" + env.env);
        put("masks", masks);
        Texture clouds = new Texture(){
            TextureWrap[] wraps = new TextureWrap[2];
            @Override public void setWrap(TextureWrap u, TextureWrap v){ told("wrap " + u + " " + v); }
            @Override public void setFilter(TextureFilter min, TextureFilter mag){ told("filter " + min + " " + mag); }
        };
        for(var asked : shelf.asked) if(asked.fileName.equals("sprites/clouds.png")) ((AssetDescriptor<Texture>)asked).loaded.get(clouds);
        put("clouds", take());
        // A world drops the picture behind the last one.
        Vars.world.tiles = new Tiles(0, 0);
        FrameBuffer behind = renderer.backgroundBuffer = new FrameBuffer(8, 8);
        Events.fire(new WorldLoadEvent());
        put("dropped", renderer.backgroundBuffer == null && behind.getTexture().isDisposed());
        TextureRegion[][] frames = renderer.fluidFrames;
        put("kept", renderer.getFluidFrames() == frames);
        Events.fire(new ClientLoadEvent());
        put("again", renderer.fluidFrames != frames);
        renderer.fluidFrames = null;
        put("made", renderer.getFluidFrames().length);
        renderer.fluidFrames[0][0] = new TextureRegion(behind.getTexture());
        put("disposed", names(renderer.getFluidFrames()[0]).equals(names(frames[0])));
        return object.toString();
    }
}
