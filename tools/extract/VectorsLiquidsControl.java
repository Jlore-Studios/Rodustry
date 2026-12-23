// Rodustry: original file (GPL-3.0).
// The liquids lane's test vectors for the client's control (docs/LANES.md), written to
// RODUSTRY_OUT/vectors/liquids-control.json: what upstream's Control does as things happen in a game, with stand-ins that
// note what it asks of the screens, the saves, the sound, the input and the network; the camera's scale, shake and
// landings in upstream's Renderer; and what planets and sectors keep in the settings.
// tests/core/core/{Control,Renderer}.spec.luau and tests/core/type/PlanetSettings.spec.luau make the same steps.
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsLiquidsControl.java tools/extract/VectorsLiquidsSchematics.java tools/extract/VectorsLiquids.java
package rodustry;

import arc.*;
import arc.assets.*;
import arc.audio.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.style.*;
import arc.scene.ui.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.audio.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.ctype.*;
import mindustry.editor.*;
import mindustry.entities.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.Objectives.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.input.*;
import mindustry.io.*;
import mindustry.maps.*;
import mindustry.mod.*;
import mindustry.net.*;
import mindustry.type.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import mindustry.world.*;
import mindustry.world.blocks.*;
import mindustry.world.blocks.storage.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Paths;
import java.util.*;

import static rodustry.VectorsLiquidsSchematics.*;

public class VectorsLiquidsControl{
    static final Rand rand = new Rand(VectorsLiquids.seed + 7);

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        List<String> parts = new ArrayList<>();
        quiet();
        VectorsLiquids.headless(() -> {
            Core.settings.setJson(JsonIO.json);
            parts.add("\"planets\": " + planets());
            parts.add("\"rules\": " + rules());
            parts.add("\"threats\": " + threats());
            parts.add("\"unlocks\": " + unlocks());
            parts.add("\"renderer\": " + renderer());
            parts.add("\"lives\": " + lives());
            parts.add("\"players\": " + players());
        });
        java.nio.file.Files.write(dir.resolve("liquids-control.json"), ("{\n" + String.join(",\n", parts) + "\n}\n").getBytes(StandardCharsets.UTF_8));
    }

    /** Control makes a SoundControl, whose filters ask a sound engine that isn't here: Soloud becomes one that does nothing. */
    static void quiet() throws Exception{
        StringBuilder b = new StringBuilder("package arc.audio;\npublic class Soloud{\n");
        // Read by a loader of its own, since the class can't be defined where it is loaded.
        try(java.net.URLClassLoader loader = new java.net.URLClassLoader(new java.net.URL[]{Sound.class.getProtectionDomain().getCodeSource().getLocation()}, null)){
            for(Method m : Class.forName("arc.audio.Soloud", false, loader).getDeclaredMethods()){
                if(m.isSynthetic()) continue;
                String type = m.getReturnType().getCanonicalName();
                b.append("static ").append(type).append(' ').append(m.getName()).append('(');
                for(int i = 0; i < m.getParameterCount(); i++) b.append(i == 0 ? "" : ", ").append(m.getParameterTypes()[i].getCanonicalName()).append(" a").append(i);
                b.append("){").append(type.equals("void") ? "" : type.equals("boolean") ? "return false;" : m.getReturnType().isPrimitive() ? "return 0;" : "return null;").append("}\n");
            }
        }
        java.nio.file.Path work = java.nio.file.Files.createTempDirectory("soloud"), source = work.resolve("Soloud.java");
        java.nio.file.Files.write(source, b.append("}\n").toString().getBytes(StandardCharsets.UTF_8));
        if(javax.tools.ToolProvider.getSystemJavaCompiler().run(null, null, null, "-d", work.toString(), source.toString()) != 0) throw new IllegalStateException("Soloud's stand-in doesn't compile");
        java.lang.invoke.MethodHandles.privateLookupIn(Sound.class, java.lang.invoke.MethodHandles.lookup()).defineClass(java.nio.file.Files.readAllBytes(work.resolve("arc/audio/Soloud.class")));
        new arc.files.Fi(work.toFile()).deleteDirectory();
    }

    /**
     * createPlayer(), as [name, "locale", "color-0", mobile, in a game, the player's name, its locale, its color, what the
     * input is, the players there are, and how many processors the input has before the client is loaded and after].
     */
    static String players() throws Exception{
        Rand rand = new Rand(23);
        Locale locale = Locale.getDefault();
        Locale.setDefault(Locale.CANADA_FRENCH);
        Method method = Control.class.getDeclaredMethod("createPlayer");
        method.setAccessible(true);
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 8; i++){
            String name = "player " + i, language = i % 3 == 0 ? "default" : i % 3 == 1 ? "de" : "pt_BR";
            int color = rand.nextInt();
            Core.settings.put("name", name);
            Core.settings.put("locale", language);
            Core.settings.put("color-0", color);
            Vars.mobile = i % 2 == 1;
            Vars.state.set(i % 4 < 2 ? GameState.State.menu : GameState.State.paused);
            Groups.clear();
            Core.input.getInputProcessors().clear();
            Control made = (Control)unsafe.allocateInstance(Control.class);
            method.invoke(made);
            int before = Core.input.getInputProcessors().size;
            Events.fire(new ClientLoadEvent());
            out.add("[\"" + name + "\", \"" + language + "\", " + color + ", " + Vars.mobile + ", " + Vars.state.isGame() + ", \"" + Vars.player.name + "\", \"" + Vars.player.locale + "\", " + Vars.player.color.rgba()
                + ", \"" + made.input.getClass().getSimpleName() + "\", " + Groups.player.size() + ", " + before + ", " + Core.input.getInputProcessors().contains(made.input) + "]");
        }
        Locale.setDefault(locale);
        Vars.mobile = false;
        Groups.clear();
        return out.toString();
    }

    static int bits(float f){
        return Float.floatToIntBits(f);
    }

    static <T> T pick(T... of){
        return of[rand.random(of.length - 1)];
    }

    static Object get(Object on, Class<?> type, String name) throws Exception{
        Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        return field.get(on);
    }

    static final sun.misc.Unsafe unsafe;

    static{
        try{
            unsafe = (sun.misc.Unsafe)get(null, sun.misc.Unsafe.class, "theUnsafe");
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    /** Sets a field, a final one too. */
    static void set(Object on, Class<?> type, String name, Object value) throws Exception{
        Field field = type.getDeclaredField(name);
        if(Modifier.isFinal(field.getModifiers())){
            boolean fixed = Modifier.isStatic(field.getModifiers());
            unsafe.putObject(fixed ? unsafe.staticFieldBase(field) : on, fixed ? unsafe.staticFieldOffset(field) : unsafe.objectFieldOffset(field), value);
            return;
        }
        field.setAccessible(true);
        field.set(on, value);
    }

    /** An object whose constructor doesn't run: what a screen's or a renderer's needs isn't here. */
    static <T> T bare(Class<T> type) throws Exception{
        return type.cast(unsafe.allocateInstance(type));
    }

    static List<String> said = new ArrayList<>();

    static void say(Object... what){
        what[0] = text((String)what[0]);
        said.add(row(what));
    }

    static String said(){
        String out = said.toString();
        said.clear();
        return out;
    }

    // ---- what planets and sectors keep ----

    /** A text of JSON with each innermost map's entries in order: a map of blocks has them in the order of the blocks'
     *  identity hashes, which is another in every JVM that ran something else before. */
    static String inOrder(String json){
        return java.util.regex.Pattern.compile("\\{([^{}]*)}").matcher(json).replaceAll(m -> {
            String[] entries = m.group(1).split(",", -1);
            Arrays.sort(entries);
            return java.util.regex.Matcher.quoteReplacement("{" + String.join(",", entries) + "}");
        });
    }

    static String planets(){
        Planet[] planets = {Planets.serpulo, Planets.erekir, Planets.tantros};
        List<String> steps = new ArrayList<>();
        Planet with = Planets.tantros;
        for(int n = 0; n < 160; n++){
            Planet p = pick(planets);
            String op = pick("rules", "loadRules", "stats", "stats", "loadStats", "clearStats", "parent", "last", "last", "getLast", "start", "info", "info", "info", "loadInfo", "loadInfo", "loadInfo", "clearInfo", "junk");
            Sector s = p.sectors.isEmpty() ? null : p.sectors.get(rand.random(Math.min(2, p.sectors.size - 1)));
            String arg = "null", result = "null";
            if(s == null && op.toLowerCase().contains("info") || s == null && (op.equals("last") || op.equals("junk"))) op = "getLast";
            switch(op){
                case "rules":{
                    CampaignRules r = p.campaignRules = new CampaignRules();
                    r.difficulty = pick(Difficulty.all);
                    r.fog = rand.chance(0.5);
                    r.rtsAI = rand.chance(0.5);
                    r.clearSectorOnLose = rand.chance(0.5);
                    r.pauseDisabled = rand.chance(0.3);
                    arg = row(text(r.difficulty.name()), r.fog, r.rtsAI, r.clearSectorOnLose, r.pauseDisabled);
                    p.saveRules();
                    if(rand.chance(0.6)){
                        // What was changed since it was saved is lost as it loads.
                        r.fog = !r.fog;
                        r.hideSpawns = true;
                        result = "true";
                    }
                    break;
                }
                case "loadRules": p.loadRules(); break;
                case "stats":{
                    CampaignStats c = p.stats();
                    if(c == null) break;
                    Block b = pick(Blocks.router, Blocks.duo, Blocks.conveyor);
                    UnitType u = pick(UnitTypes.dagger, UnitTypes.flare);
                    c.buildingsBuilt.increment(b);
                    c.unitsProduced.increment(u, 0, 2);
                    c.sectorsLost++;
                    c.wavesLasted += 3;
                    arg = row(text(b.name), text(u.name));
                    if(rand.chance(0.6)){
                        p.saveStats();
                        result = "true";
                    }
                    break;
                }
                case "loadStats": p.loadStats(); break;
                case "clearStats": p.clearStats(); break;
                case "parent":{
                    p = with;
                    s = null;
                    Planet parent = pick(null, Planets.serpulo, with);
                    arg = parent == null ? "null" : text(parent.name);
                    p.statParent = parent;
                    break;
                }
                case "last": p.setLastSector(s); arg = "" + s.id; break;
                case "start": p.startSector = rand.random(0, 400); arg = "" + p.startSector; break;
                case "info":{
                    SectorInfo i = s.info;
                    Item item = Vars.content.items().random(rand);
                    int amount = rand.random(1, 900);
                    i.items.add(item, amount);
                    i.wave = rand.random(1, 60);
                    i.hasCore = rand.chance(0.7);
                    i.name = rand.chance(0.5) ? null : "a place " + n;
                    i.waveSpacing = rand.random(1f, 900f);
                    i.bestCoreType = pick(Blocks.coreShard, Blocks.coreNucleus);
                    UnlockableContent c = pick(Items.sand, Liquids.water, Blocks.water, Items.lead);
                    i.resources.add(c);
                    i.origin = rand.chance(0.5) ? null : Planets.serpulo.sectors.get(rand.random(0, 20));
                    arg = row(item.id, amount, i.wave, i.hasCore, i.name == null ? "null" : text(i.name), bits(i.waveSpacing), text(i.bestCoreType.name), text(c.getContentType().name()), text(c.name), i.origin == null ? "null" : "" + i.origin.id);
                    if(rand.chance(0.7)){
                        s.saveInfo();
                        result = "true";
                    }
                    break;
                }
                case "loadInfo": s.loadInfo(); break;
                case "clearInfo": s.clearInfo(); break;
                case "junk": Core.settings.put(p.name + "-s-" + s.id + "-info", new byte[]{1, 2, 3}); break;
            }
            Sector last = p.getLastSector();
            steps.add(row(text(op), text(p.name), s == null ? "null" : "" + s.id, arg, result, text(JsonIO.write(p.campaignRules)), p.stats() == null ? "null" : text(inOrder(JsonIO.write(p.stats()))),
                last == null ? "null" : "" + last.id, s == null ? "null" : text(JsonIO.write(s.info))));
        }
        for(Planet p : planets){
            for(int i = 0; i < Math.min(3, p.sectors.size); i++) p.sectors.get(i).clearInfo();
            p.campaignRules = new CampaignRules();
            p.applyDefaultRules(p.campaignRules);
            Core.settings.remove(p.name + "-last-sector");
        }
        with.statParent = null;
        for(Planet p : planets) if(p.stats() != null) p.clearStats();
        return rows(steps);
    }

    /** What a planet makes of a game's rules. */
    static String rules(){
        List<String> out = new ArrayList<>();
        for(int n = 0; n < 24; n++){
            Planet p = pick(Planets.serpulo, Planets.erekir, Planets.tantros);
            CampaignRules before = p.campaignRules, r = p.campaignRules = new CampaignRules();
            r.difficulty = pick(Difficulty.all);
            r.fog = rand.chance(0.5);
            r.hideSpawns = rand.chance(0.5);
            r.randomWaveAI = rand.chance(0.5);
            r.rtsAI = rand.chance(0.7);
            r.pauseDisabled = rand.chance(0.5);
            Rules rules = new Rules();
            rules.attackMode = rand.chance(0.7);
            rules.attributes.set(mindustry.world.meta.Attribute.heat, 3f);
            boolean custom = n % 4 == 0;
            // Half of the games have the other of everything a planet sets.
            boolean other = n % 8 < 4;
            if(other){
                rules.waveTeam = Team.blue;
                rules.placeRangeCheck = !rules.placeRangeCheck;
                rules.hideSpawns = !rules.hideSpawns;
                rules.derelictRepair = !rules.derelictRepair;
                rules.staticFog = !rules.staticFog;
                rules.lighting = !rules.lighting;
            }
            p.applyRules(rules, custom);
            out.add(row(text(p.name), text(r.difficulty.name()), r.fog, r.hideSpawns, r.randomWaveAI, r.rtsAI, r.pauseDisabled, rules.attackMode, custom, text(JsonIO.write(rules)), rules.env, rules.planet == p, other));
            p.campaignRules = before;
        }
        return rows(out);
    }

    /** How a sector's threat reads: on its own, and with a preset of some difficulty. */
    static String threats(){
        arc.util.I18NBundle bundle = Core.bundle;
        Core.bundle = arc.util.I18NBundle.createEmptyBundle();
        Core.bundle.setProperties(ObjectMap.of("threat.low", "a", "threat.medium", "b", "threat.high", "c", "threat.extreme", "d", "threat.eradication", "e", "threat.unreasonable", "f"));
        Sector s = Planets.serpulo.sectors.get(20);
        SectorPreset preset = s.preset, with = SectorPresets.groundZero;
        float threat = s.threat, difficulty = with.difficulty;
        Rand rand = new Rand(20);
        List<String> out = new ArrayList<>();
        float[] difficulties = {-1f, 0f, SectorDifficulty.eradication, SectorDifficulty.unreasonable, SectorDifficulty.unreasonable + 0.000001f, SectorDifficulty.unreasonable + 1f};
        for(int n = 0; n < 60; n++){
            // The steps between two threats, then anything.
            s.threat = n < 27 ? (n / 3) * 0.125f + (n % 3 - 1) * 0.0001f : rand.random(0f, 1.4f);
            float d = difficulties[n % 5 == 0 ? n / 5 % difficulties.length : 0];
            s.preset = d < 0f ? null : with;
            with.difficulty = d;
            out.add(row(bits(s.threat), bits(d), text(s.displayThreat())));
        }
        s.threat = threat;
        s.preset = preset;
        with.difficulty = difficulty;
        Core.bundle = bundle;
        return rows(out);
    }

    /** Whether something is unlocked: here, for the host, and in a campaign or out of it. */
    static String unlocks() throws Exception{
        mindustry.net.Net net = Vars.net;
        Block block = Blocks.router;
        boolean always = block.alwaysUnlocked;
        boolean[] is = {false};
        List<String> out = new ArrayList<>();
        for(int n = 0; n < 48; n++){
            // No network at all, a host or someone alone, and a client.
            int role = n % 3;
            is[0] = role == 2;
            Vars.net = role == 0 ? null : new mindustry.net.Net(null){
                @Override public boolean client(){
                    return is[0];
                }
            };
            boolean own = (n / 3 & 1) != 0, held = (n / 3 & 2) != 0, campaign = (n / 3 & 8) != 0;
            block.alwaysUnlocked = (n / 3 & 4) != 0;
            set(block, UnlockableContent.class, "unlocked", own);
            Vars.state.rules = new Rules();
            if(held) Vars.state.rules.researched.add(block);
            if(campaign) Vars.state.rules.sector = SectorPresets.groundZero.sector;
            out.add(row(role, own, held, block.alwaysUnlocked, campaign, block.unlocked(), block.unlockedHost(), block.unlockedNow(), block.unlockedNowHost()));
        }
        set(block, UnlockableContent.class, "unlocked", false);
        block.alwaysUnlocked = always;
        Vars.net = net;
        Vars.state.rules = new Rules();
        return rows(out);
    }

    // ---- the renderer ----

    static class Pic extends Renderer{
        @Override public void draw(){
            say("draw", bits(Core.camera.position.x), bits(Core.camera.position.y));
        }
    }

    static class Mini extends MinimapRenderer{
        @Override public void update(){
            say("minimap");
        }
        @Override public void updateAll(){
            say("minimap all");
        }
    }

    static class Pixels extends Pixelator{
        @Override public void drawPixelate(){
            say("pixelate");
        }
    }

    static class Lander implements LaunchAnimator{
        float time, zoom;
        @Override public void drawLaunch(){}
        @Override public void beginLaunch(boolean launching){
            say("begin", launching);
        }
        @Override public void endLaunch(){
            say("end");
        }
        @Override public void updateLaunch(){
            say("update");
        }
        @Override public float launchDuration(){
            return time;
        }
        @Override public float zoomLaunch(){
            return zoom;
        }
    }

    static class Hands extends DesktopInput{
        boolean added;
        @Override public void update(){
            say("input update");
        }
        @Override public void updateState(){
            say("input state");
        }
        @Override public void updateSelectQuadtree(){
            say("input tree");
        }
        @Override public void checkUnit(){
            say("input unit");
        }
        @Override public void add(){
            say("input add");
            processors.add(this);
        }
        @Override public void remove(){
            say("input remove");
            processors.remove(this);
        }
    }

    static class Thumbs extends MobileInput{
        @Override public void update(){
            say("input update");
        }
        @Override public void updateState(){
            say("input state");
        }
        @Override public void updateSelectQuadtree(){
            say("input tree");
        }
        @Override public void checkUnit(){
            say("input unit");
        }
        @Override public void add(){
            say("input add");
            processors.add(this);
        }
        @Override public void remove(){
            say("input remove");
            processors.remove(this);
        }
    }

    static Seq<InputProcessor> processors = new Seq<>();

    static class Config extends BlockConfigFragment{
        @Override public void hideConfig(){
            say("hide config");
        }
    }

    static class PlanConfig extends PlanConfigFragment{
        @Override public void hide(){
            say("hide plan");
        }
    }

    static class Inventory extends BlockInventoryFragment{
        @Override public void hide(){
            say("hide inventory");
        }
    }

    static Hands hands() throws Exception{
        Hands hands = bare(Hands.class);
        set(hands, InputHandler.class, "config", bare(Config.class));
        set(hands, InputHandler.class, "planConfig", bare(PlanConfig.class));
        set(hands, InputHandler.class, "inv", bare(Inventory.class));
        return hands;
    }

    static final String[] numbers = {"unitlaseropacity", "lasersopacity", "bridgeopacity", "screenshake"}, flags = {"animatedwater", "blockstatus", "effects", "hidedisplays", "drawlight", "showpings", "showotherbuildplans", "pixelate"},
        zooms = {"maxzoomingamemultiplier", "minzoomingamemultiplier"};

    static String renderer() throws Exception{
        Camera camera = Core.camera;
        Graphics graphics = Core.graphics;
        int[] screen = {800, 600};
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){
                return screen[0];
            }
            @Override public int getHeight(){
                return screen[1];
            }
            @Override public long getFrameId(){
                return 1;
            }
            @Override public void clear(Color color){
                say("clear", color.rgba());
            }
        };
        Control control = Vars.control;
        Renderer before = Vars.renderer;
        Control stub = Vars.control = bare(Control.class);
        stub.input = hands();
        Core.camera = new Camera();
        Pic pic = bare(Pic.class);
        Vars.renderer = pic;
        // The fields as they are made: the constructor asks for shaders.
        for(Object[] f : new Object[][]{{"minZoom", 1.5f}, {"maxZoom", 6f}, {"minZoomInGame", 0.5f}, {"maxZoomInGame", 6f}}) Renderer.class.getField((String)f[0]).setFloat(pic, (float)f[1]);
        for(String f : new String[]{"drawWeather", "drawDisplays", "drawLight", "showPings", "showOtherBuildPlans"}) Renderer.class.getField(f).setBoolean(pic, true);
        set(pic, Renderer.class, "targetscale", arc.scene.ui.layout.Scl.scl(4));
        set(pic, Renderer.class, "camerascale", arc.scene.ui.layout.Scl.scl(4));
        set(pic, Renderer.class, "camShakeOffset", new Vec2());
        set(pic, Renderer.class, "minimap", bare(Mini.class));
        set(pic, Renderer.class, "pixelator", bare(Pixels.class));
        set(null, Time.class, "delta", 1f);
        for(String s : numbers) Core.settings.remove(s);
        for(String s : flags) Core.settings.remove(s);
        for(String s : zooms) Core.settings.remove(s);
        List<String> steps = new ArrayList<>();
        // First each setting in turn, a shake and a scale that go on until they end, then anything.
        List<Object[]> first = new ArrayList<>();
        first.add(new Object[]{"update"});
        first.add(new Object[]{"state"});
        for(int kind = 0; kind < 3; kind++){
            for(String key : new String[][]{numbers, flags, zooms}[kind]){
                for(int k = 0; k < 2; k++){
                    first.add(new Object[]{"setting", kind, key, kind == 1 ? (Object)(k == 0) : kind == 0 ? (Object)(k == 0 ? 3 : 77) : (Object)(k == 0 ? 0.7f : 1.3f)});
                    first.add(new Object[]{"shake"});
                    first.add(new Object[]{"update"});
                }
            }
        }
        for(String op : new String[]{"set", "shake"}){
            first.add(new Object[]{op});
            for(int k = 0; k < 90; k++) first.add(new Object[]{"update"});
        }
        for(int n = 0; n < first.size() + 500; n++){
            Object[] is = n < first.size() ? first.get(n) : null;
            String op = is != null ? (String)is[0] : pick("shake", "scale", "scale", "set", "landing", "launch", "cutscene", "setting", "setting", "state", "delta", "screen", "camera", "update", "update", "update", "update", "update", "update", "update", "update"), arg = "null";
            switch(op){
                case "shake":{
                    float a = rand.random(-10f, 130f), b = rand.random(1f, 40f);
                    arg = row(bits(a), bits(b));
                    pic.shake(a, b);
                    break;
                }
                case "scale":{
                    float a = rand.random(-3f, 3f);
                    arg = "" + bits(a);
                    pic.scaleCamera(a);
                    break;
                }
                case "set":{
                    float a = rand.random(0.1f, 9f);
                    arg = "" + bits(a);
                    pic.setScale(a);
                    break;
                }
                case "landing": case "launch":{
                    Lander lander = new Lander();
                    lander.time = rand.random(1f, 12f);
                    lander.zoom = rand.random(0.5f, 9f);
                    arg = row(bits(lander.time), bits(lander.zoom));
                    if(op.equals("landing")) pic.showLanding(lander);
                    else pic.showLaunch(lander);
                    break;
                }
                case "cutscene":{
                    stub.input.logicCutscene = rand.chance(0.5);
                    stub.input.logicCutsceneZoom = rand.random(0f, 1f);
                    arg = row(stub.input.logicCutscene, bits(stub.input.logicCutsceneZoom));
                    break;
                }
                case "setting":{
                    int kind = rand.random(0, 2);
                    String key = kind == 0 ? pick(numbers) : kind == 1 ? pick(flags) : pick(zooms);
                    Object value = kind == 0 ? (Object)rand.random(0, 100) : kind == 1 ? (Object)rand.chance(0.5) : (Object)rand.random(0.5f, 2f);
                    if(key.equals("screenshake")) value = rand.random(0, 8);
                    if(is != null){
                        kind = (int)is[1];
                        key = (String)is[2];
                        value = is[3];
                    }
                    Core.settings.put(key, value);
                    arg = row(kind, text(key), kind == 2 ? bits((float)value) : value);
                    break;
                }
                case "state":{
                    State state = pick(State.playing, State.playing, State.playing, State.paused, State.menu);
                    if(is != null) state = State.playing;
                    set(Vars.state, GameState.class, "state", state);
                    arg = "" + state.ordinal();
                    break;
                }
                case "delta":{
                    Time.delta = rand.random(0.2f, 3f);
                    arg = "" + bits(Time.delta);
                    break;
                }
                case "screen":{
                    screen[0] = rand.random(200, 2000);
                    screen[1] = rand.random(200, 2000);
                    arg = row(screen[0], screen[1]);
                    break;
                }
                case "camera":{
                    Core.camera.position.set(rand.random(0f, 300f), rand.random(0f, 300f));
                    arg = row(bits(Core.camera.position.x), bits(Core.camera.position.y));
                    break;
                }
                default:{
                    int seed = rand.random(0, 100000);
                    arg = "" + seed;
                    Mathf.rand.setSeed(seed);
                    pic.update();
                }
            }
            steps.add(row(text(op), arg, said(), bits(pic.getScale()), bits(pic.getDisplayScale()), bits(pic.minScale()), bits(pic.maxScale()), bits(pic.landScale()), bits(pic.getLandTime()), pic.getLandTime() > 0 || op.equals("update") ? bits(pic.getLandTimeIn()) : 0,
                pic.isLaunching(), pic.isCutscene(), bits(pic.weatherAlpha), row(bits((float)get(pic, Renderer.class, "shakeIntensity")), bits((float)get(pic, Renderer.class, "shakeTime")), bits((float)get(pic, Renderer.class, "shakeReduction"))),
                row(bits(Core.camera.position.x), bits(Core.camera.position.y), bits(Core.camera.width), bits(Core.camera.height)),
                row(bits(Renderer.unitLaserOpacity), bits(Renderer.laserOpacity), bits(Renderer.bridgeOpacity)),
                row(pic.animateWater, pic.animateShields, pic.drawStatus, pic.enableEffects, pic.drawDisplays, pic.drawLight, pic.showPings, pic.showOtherBuildPlans, pic.pixelate), bits(Lod.alpha1), bits(Lod.alpha2)));
        }
        for(String s : numbers) Core.settings.remove(s);
        for(String s : flags) Core.settings.remove(s);
        for(String s : zooms) Core.settings.remove(s);
        Time.delta = 1f;
        set(Vars.state, GameState.class, "state", State.menu);
        Renderer.unitLaserOpacity = Renderer.laserOpacity = 0.5f;
        Core.camera = camera;
        Core.graphics = graphics;
        Vars.control = control;
        Vars.renderer = before;
        return rows(steps);
    }

    // ---- the control ----

    /** What the game answers when it is asked, as each step sets it. */
    static boolean active, server, client, hostFails, skipMods, anyMods, editorShown, restartShown, minimapShown, chatShown, pausedShown, dialog, keyboard, field, cutscene, invalidMap, playerDead, assetsFail;
    static Team assigned = Team.sharded;
    static Set<String> keys = new HashSet<>();
    static List<String> worlds = new ArrayList<>();
    static Seq<Runnable> posted = new Seq<>();
    static final Unit[] lost = {null};

    static class Me extends Player{
        @Override public void add(){
            say("player add");
        }
        @Override public void reset(){
            say("player reset");
            super.team(Vars.state.rules.defaultTeam);
            admin = false;
            x = y = 0f;
        }
        @Override public CoreBlock.CoreBuild bestCore(){
            return Vars.state.rules.defaultTeam.core();
        }
        @Override public void team(Team team){
            say("player team", team.id);
            super.team(team);
        }
        @Override public boolean dead(){
            return playerDead;
        }
        @Override public Unit unit(){
            say("player unit");
            return lost[0];
        }
    }

    static class Slots extends Saves{
        Slot now;
        @Override public void load(){
            say("saves load");
        }
        @Override public void update(){
            say("saves update");
        }
        @Override public void resetSave(){
            say("saves reset");
            now = null;
        }
        @Override public SaveSlot getCurrent(){
            return now;
        }
        @Override public void saveSector(Sector sector){
            say("saves sector", sector.id);
        }

        class Slot extends SaveSlot{
            boolean auto, broken, core;
            int spawn;
            Slot(){
                super(null);
            }
            @Override public void save(){
                say("slot save");
            }
            @Override public void load(WorldContext context){
                say("slot load");
                if(broken) throw new SaveIO.SaveException(new RuntimeException("broken"));
                Vars.state.rules = new Rules();
                VectorsLiquidsControl.build(core, spawn, 5, true);
            }
            @Override public boolean isAutosave(){
                return auto;
            }
            @Override public void setAutosave(boolean save){
                say("slot auto", save);
            }
            @Override public void delete(){
                say("slot delete");
            }
        }
    }

    static class Noise extends SoundControl{
        @Override public void update(){
            say("sound update");
        }
    }

    static class Wave extends Sound{
        @Override public int play(){
            say("sound wave");
            return 0;
        }
    }

    static class Song extends Music{
        @Override public void play(){
            say("music play");
        }
        @Override public void stop(){
            say("music stop");
        }
        @Override public void setVolume(float volume){
            say("music volume", bits(volume));
        }
    }

    static class Screens extends UI{
        @Override public void loadAnd(Runnable call){
            say("ui load");
            call.run();
        }
        @Override public void showInfo(String info){
            say("ui info", text(info));
        }
        @Override public void showErrorMessage(String text){
            say("ui error", text(text));
        }
        @Override public void showException(String text, Throwable exc){
            say("ui exception", text(text));
        }
    }

    static class Hud extends HudFragment{
        @Override public void showUnlock(UnlockableContent content){
            say("hud unlock", text(content.name));
        }
        @Override public void showToast(Drawable icon, float size, String text){
            say("hud toast", ((TextureRegionDrawable)icon).getRegion().width, bits(size), text(text));
        }
        @Override public void showPauseDisabled(){
            say("hud pause");
        }
    }

    static class Worlds extends PlanetDialog{
        @Override public void hide(){
            say("planet hide");
        }
    }

    static class Editor extends MapEditorDialog{
        @Override public boolean isShown(){
            return editorShown;
        }
        @Override public void resumeAfterPlaytest(mindustry.maps.Map map){
            say("editor resume");
        }
    }

    static class Over extends GameOverDialog{
        @Override public boolean isShown(){
            return restartShown;
        }
        @Override public void show(Team winner){
            say("restart show", winner.id);
        }
    }

    static class MiniFrag extends MinimapFragment{
        @Override public boolean shown(){
            return minimapShown;
        }
    }

    static class Chat extends ChatFragment{
        @Override public boolean shown(){
            return chatShown;
        }
        @Override public void hide(){
            say("chat hide");
        }
    }

    static class Paused extends PausedDialog{
        @Override public boolean isShown(){
            return pausedShown;
        }
        @Override public Dialog show(){
            say("paused show");
            return this;
        }
    }

    static class Complete extends CampaignCompleteDialog{
        @Override public void show(Planet planet){
            say("complete show", text(planet.name));
        }
    }

    static class Current extends Dialog{
        Runnable run;
        @Override public Element update(Runnable run){
            say("dialog update");
            run.run();
            return this;
        }
        @Override public void toFront(){
            say("dialog front");
        }
    }

    static class Stage extends Scene{
        Dialog current;
        @Override public boolean hasDialog(){
            return dialog;
        }
        @Override public boolean hasKeyboard(){
            return keyboard;
        }
        @Override public boolean hasField(){
            return field;
        }
        @Override public Dialog getDialog(){
            return current;
        }
    }

    static class Place extends Platformed{}

    static class Platformed implements Platform{
        @Override public void updateRPC(){
            say("rpc");
        }
        @Override public void hide(){
            say("platform hide");
        }
    }

    static class View extends Pic{
        @Override public void showLanding(LaunchAnimator core){
            say("landing", bits(core.launchDuration()));
        }
        @Override public boolean isCutscene(){
            return cutscene;
        }
        @Override public void takeMapScreenshot(){
            say("screenshot");
        }
        @Override public void shake(float intensity, float duration){
            say("shake", bits(intensity), bits(duration));
        }
    }

    static class Logics extends Logic{
        @Override public void reset(){
            say("logic reset");
            Vars.state.rules = new Rules();
            Vars.state.teams = new Teams();
            Groups.clear();
        }
        @Override public void play(){
            say("logic play");
        }
    }

    static class Host extends NetServer{
        @Override public Team assignTeam(Player current){
            return assigned;
        }
    }

    static class Guest extends NetClient{
        @Override public void setQuiet(){
            say("quiet");
        }
        @Override public void addRemovedEntity(int id){
            say("kill");
        }
    }

    static class Modded extends Mods{
        @Override public boolean skipModLoading(){
            return skipMods;
        }
        @Override public Seq<LoadedMod> list(){
            return anyMods ? Seq.with((LoadedMod)null) : new Seq<>();
        }
    }

    static class Earth extends World{
        @Override public void loadSector(Sector sector, WorldParams params){
            say("load sector", sector.id, params.corePositionOverride, params.seedOffset, params.saveInfo);
            VectorsLiquidsControl.build(true, params.corePositionOverride, 4, false);
        }
        @Override public void loadMap(mindustry.maps.Map map, Rules rules){
            say("load map");
            loaded = Vars.state.rules;
            VectorsLiquidsControl.build(true, 0, 3, false);
        }
        @Override public boolean isInvalidMap(){
            return invalidMap;
        }
    }

    /** The rules there were as a map was loaded. */
    static Rules loaded;

    static class Chart extends mindustry.maps.Map{
        int best;
        Chart(){
            super(new StringMap());
        }
        @Override public int getHighScore(){
            return best;
        }
        @Override public void setHighScore(int score){
            say("score", score);
            best = score;
        }
    }

    static class Again extends WorldReloader{
        @Override public void begin(){
            say("begin");
        }
        @Override public void end(){
            say("end");
        }
    }

    static class Spark extends Effect{
        String name;
        Spark(String name){
            this.name = name;
        }
        @Override public void create(float x, float y, float rotation, Color color, Object data){
            say("effect", text(name), bits(x), bits(y), bits(rotation), data instanceof Block b ? text(b.name) : "null");
        }
    }

    static final String[] parts = {"router", "conveyor", "sorter", "copper-wall", "duo", "battery", "world-switch", "titanium-wall-large", "silicon-smelter"};

    static void put(List<Object[]> configs, StringJoiner made, String name, int x, int y, int rotation, Team team, Object config){
        Vars.world.tile(x, y).setBlock(block(name), team, rotation);
        made.add(row(text(name), x, y, rotation, team.id, config(config)));
        if(config != null) configs.add(new Object[]{Vars.world.tile(x, y).build, config});
    }

    /** A world of stone, with a core or not and some buildings, among them ones that are configured. */
    static void build(boolean core, int at, int count, boolean plans){
        Vars.state.teams = new Teams();
        Groups.clear();
        Vars.world.beginMapLoad();
        Tiles tiles = Vars.world.resize(size, size);
        for(int i = 0; i < size * size; i++) tiles.seti(i, new Tile(i % size, i / size, Blocks.stone, Blocks.air, Blocks.air));
        StringJoiner made = new StringJoiner(", ", "[", "]"), planned = new StringJoiner(", ", "[", "]");
        List<Object[]> configs = new ArrayList<>();
        int cx = at > 0 ? Point2.x(at) : rand.random(6, size - 8), cy = at > 0 ? Point2.y(at) : rand.random(6, size - 8);
        if(core) put(configs, made, "core-shard", cx, cy, 0, Team.sharded, null);
        for(int i = 0; i < count; i++){
            Team team = rand.chance(0.7) ? Team.sharded : rand.chance(0.7) ? Team.derelict : Team.crux;
            int x = rand.random(2, size - 9), y = rand.random(2, size - 4), rotation = rand.random(0, 3);
            if(rand.chance(0.4)){
                // Two that are linked.
                String name = pick("bridge-conveyor", "power-node");
                if(!free(block(name), x, y) || !free(block(name), x + 3, y)) continue;
                put(configs, made, name, x, y, 0, team, Point2.pack(x + 3, y));
                put(configs, made, name, x + 3, y, 0, team, null);
            }else{
                String name = pick(parts);
                if(!free(block(name), x, y)) continue;
                put(configs, made, name, x, y, rotation, team, name.equals("sorter") ? Vars.content.items().random(rand) : null);
            }
        }
        Vars.world.endMapLoad();
        // Configured here, whoever the game is played with.
        boolean[] role = {active, server, client};
        active = server = client = false;
        for(Object[] c : configs) ((Building)c[0]).configureAny(c[1]);
        active = role[0];
        server = role[1];
        client = role[2];
        StringJoiner held = new StringJoiner(", ", "[", "]");
        if(core && rand.chance(0.5)){
            Item item = Vars.content.items().random(rand);
            Vars.world.tile(cx, cy).build.items.add(item, 5);
            held.add("" + item.id);
        }
        if(plans){
            Seq<Building> there = Groups.build.copy(new Seq<>()).select(b -> !(b instanceof CoreBlock.CoreBuild));
            for(int i = 0; i < 6; i++){
                int x = rand.random(2, size - 4), y = rand.random(2, size - 4);
                Block b = pick(Blocks.router, Blocks.duo);
                if(there.any() && one(0.6)){
                    // Of what stands there, or beside it, or of another block.
                    Building on = there.random(rand);
                    x = on.tile.x + (one(0.15) ? 1 : 0);
                    y = on.tile.y + (one(0.15) ? 1 : 0);
                    if(one(0.8)) b = on.block;
                }
                Vars.state.rules.defaultTeam.data().plans.addLast(new Teams.BlockPlan(x, y, (short)1, b, null));
                planned.add(row(x, y, text(b.name)));
            }
        }
        worlds.add(row(made, held, planned));
    }

    /** Every building there is, and the plans of the player's team. */
    static String standing(){
        StringJoiner out = new StringJoiner(", ", "[", "]"), plans = new StringJoiner(", ", "[", "]");
        for(Tile tile : Vars.world.tiles){
            Building b = tile.build;
            if(b == null || b.tile != tile) continue;
            out.add(row(text(b.block.name), tile.x, tile.y, b.rotation, b.team.id, b.block.name.equals("world-switch") ? "null" : config(b.config()), b.power == null ? -1 : b.power.links.size, b.power == null ? -1 : b.power.graph.all.size, b.proximity.size));
        }
        for(Teams.BlockPlan p : Vars.state.rules.defaultTeam.data().plans) plans.add(row(p.x, p.y, text(p.block.name)));
        return row(out, plans);
    }

    static Seq<UnlockableContent> opened(){
        return TechTree.all.map(n -> n.content);
    }

    static Sector place(){
        return pick(SectorPresets.groundZero.sector, SectorPresets.frozenForest.sector, SectorPresets.planetaryTerminal.sector, SectorPresets.onset.sector, Planets.serpulo.sectors.get(20), Planets.erekir.sectors.get(3));
    }

    static String where(Sector s){
        return s == null ? "null" : row(text(s.planet.name), s.id);
    }

    static boolean one(double chance){
        return rand.chance(chance);
    }

    /** The lives of some controls: what each asks for, and what is left, as things happen. */
    @SuppressWarnings("unchecked")
    static String lives() throws Exception{
        Application app = Core.app;
        Graphics graphics = Core.graphics;
        Input input = Core.input;
        AssetManager assets = Core.assets;
        TextureAtlas atlas = Core.atlas;
        Scene scene = Core.scene;
        Camera camera = Core.camera;
        World world = Vars.world;
        mindustry.net.Net net = Vars.net;
        Logic logic = Vars.logic;
        NetServer netServer = Vars.netServer;
        arc.util.I18NBundle bundle = Core.bundle;
        Mods mods = Vars.mods;
        Platform platform = Vars.platform;
        NetClient netClient = Vars.netClient;
        UI screens = Vars.ui;
        Player player = Vars.player;
        Control controlled = Vars.control;
        Renderer rendered = Vars.renderer;

        // The indexer's listeners are the only ones of the game's that stay: it finds a team's buildings.
        ObjectMap<Object, Seq<Cons<?>>> map = (ObjectMap<Object, Seq<Cons<?>>>)get(null, Events.class, "events"), kept = new ObjectMap<>(map);
        ObjectMap<Object, Seq<Cons<?>>> indexer = new ObjectMap<>();
        kept.each((k, v) -> {
            Seq<Cons<?>> own = new Seq<>(Cons.class);
            v.each(c -> c.getClass().getName().contains("BlockIndexer"), own::add);
            if(own.any()) indexer.put(k, own);
        });

        // Java's timer goes by the clock, on a thread of its own: here a task waits for the next step that lets time pass.
        arc.util.Timer.instance();
        Object thread = get(null, arc.util.Timer.class, "thread");
        Object timer = get(thread, thread.getClass(), "instance");
        Seq<arc.util.Timer.Task> tasks = new Seq<>();
        set(thread, thread.getClass(), "instance", new arc.util.Timer(){
            @Override public Task scheduleTask(Task task, float delay, float interval, int repeat){
                say("task", bits(delay), repeat);
                tasks.add(task);
                return task;
            }
        });

        Core.app = new MockApplication(){
            @Override public void post(Runnable run){
                posted.add(run);
            }
        };
        Core.graphics = new MockGraphics(){
            @Override public boolean setFullscreen(boolean on){
                say("fullscreen", on);
                return true;
            }
        };
        Core.input = new MockInput(){
            @Override public boolean keyTap(KeyCode key){
                return keys.contains(key == KeyCode.back ? "back" : "");
            }
            @Override public boolean keyTap(KeyBind key){
                return keys.contains(key.name);
            }
            @Override public void setCatch(KeyCode code, boolean c){
                say("catch", text(code.name()), c);
            }
            @Override public Seq<InputProcessor> getInputProcessors(){
                return processors;
            }
        };
        Core.assets = new AssetManager(){
            @Override public synchronized boolean update(){
                say("assets update");
                if(assetsFail) throw new RuntimeException("an asset");
                return true;
            }
            @Override public synchronized <T> Seq<T> getAll(Class<T> type, Seq<T> out){
                if(type == Music.class) out.add((T)new Song(), (T)new Song());
                return out;
            }
        };
        Core.bundle = arc.util.I18NBundle.createEmptyBundle();
        Core.bundle.setProperties(ObjectMap.of("available", "it is there"));
        TextureAtlas.AtlasRegion marker = bare(TextureAtlas.AtlasRegion.class);
        marker.width = 4;
        TextureAtlas pages = bare(Atlas.class);
        Core.atlas = pages;
        found = marker;
        Core.camera = new Camera();
        Stage stage = bare(Stage.class);
        set(stage, Scene.class, "root", new Group(){});
        Core.scene = stage;
        Current current = bare(Current.class);

        Vars.net = new mindustry.net.Net(null){
            @Override public boolean active(){
                return active;
            }
            @Override public boolean server(){
                return server;
            }
            @Override public boolean client(){
                return client;
            }
            @Override public void host(int port) throws java.io.IOException{
                say("host", port);
                if(hostFails) throw new java.io.IOException("taken");
            }
            @Override public void send(Object object, boolean reliable){
                say("send", text(object.getClass().getSimpleName()), reliable);
            }
            @Override public void reset(){
                say("net reset");
            }
            @Override public void dispose(){
                say("net dispose");
            }
        };
        Vars.world = new Earth();
        Vars.logic = bare(Logics.class);
        Vars.netServer = bare(Host.class);
        set(Vars.netServer, NetServer.class, "admins", netServer.admins);
        Vars.netClient = bare(Guest.class);
        Vars.mods = bare(Modded.class);
        Vars.platform = new Place();
        View view = bare(View.class);
        set(view, Renderer.class, "minimap", bare(Mini.class));
        Vars.renderer = view;
        Screens ui = bare(Screens.class);
        ui.hudfrag = bare(Hud.class);
        ui.planet = bare(Worlds.class);
        ui.editor = bare(Editor.class);
        ui.restart = bare(Over.class);
        ui.minimapfrag = bare(MiniFrag.class);
        ui.chatfrag = bare(Chat.class);
        ui.paused = bare(Paused.class);
        ui.campaignComplete = bare(Complete.class);
        Vars.ui = ui;
        Me me = new Me();
        Vars.player = me;
        lost[0] = UnitTypes.dagger.create(Team.sharded);
        Sound wave = Sounds.waveSpawn;
        Sounds.waveSpawn = new Wave();
        Effect[] effects = {Fx.coreBuildBlock, Fx.coreBuildShockwave};
        set(null, Fx.class, "coreBuildBlock", new Spark("block"));
        set(null, Fx.class, "coreBuildShockwave", new Spark("shockwave"));
        Spark place = new Spark("place");
        ObjectMap<Block, Effect> places = new ObjectMap<>();
        for(Block b : Vars.content.blocks()){
            places.put(b, b.placeEffect);
            b.placeEffect = place;
        }
        for(UnlockableContent c : opened()){
            // Icons that tell which content they are of.
            c.uiIcon = new TextureRegion();
            c.uiIcon.width = c.getContentType().ordinal() * 1000 + c.id;
        }
        Music land = ((CoreBlock)Blocks.coreShard).landMusic;
        Time.setDeltaProvider(() -> 1f);

        List<String> out = new ArrayList<>();
        for(int life = 0; life < 12; life++){
            map.clear();
            map.putAll(indexer);
            Time.clear();
            posted.clear();
            tasks.clear();
            said.clear();
            worlds.clear();
            processors.clear();
            Vars.state.rules = new Rules();
            Vars.state.gameOver = Vars.state.afterGameOver = false;
            Vars.state.map = null;
            Vars.state.playtestingMap = null;
            set(Vars.state, GameState.class, "state", State.menu);
            active = server = client = false;
            playerDead = false;
            me.x = me.y = 0f;
            me.admin = false;
            me.deathTimer = 0f;
            set(me, Player.class, "team", Team.sharded);
            Core.camera.position.set(0f, 0f);
            for(UnlockableContent c : opened()) c.clearUnlock();
            for(Sector s : new Sector[]{SectorPresets.groundZero.sector, SectorPresets.frozenForest.sector, SectorPresets.planetaryTerminal.sector, SectorPresets.onset.sector, Planets.serpulo.sectors.get(20), Planets.erekir.sectors.get(3), SectorPresets.crateredBattleground.sector, SectorPresets.biomassFacility.sector}){
                s.save = null;
                s.info = new SectorInfo();
            }
            for(String s : new String[]{"skipcoreanimation", "backgroundpause", "fullscreen", "showperformance", "musicvol", "savecreate"}) Core.settings.remove(s);

            // Control makes saves and sound of its own, whose listeners aren't Control's.
            ObjectMap<Object, Integer> own = new ObjectMap<>();
            ObjectMap<Object, Seq<Cons<?>>> indexed = new ObjectMap<>();
            map.each((k, v) -> indexed.put(k, v.copy()));
            Slots saves = new Slots();
            new SoundControl();
            map.each((k, v) -> own.put(k, v.size));
            map.clear();
            indexed.each((k, v) -> map.put(k, v.copy()));
            Control control = Vars.control = new Control();
            for(Object k : map.keys().toSeq()){
                int from = indexed.containsKey(k) ? indexed.get(k).size : 0, to = own.get(k, 0);
                if(to > from) map.get(k).removeRange(from, to - 1);
            }
            Events.on(RulesLoadEvent.class, e -> say("rules", e.rules == Vars.state.rules, e.fromSave));
            Events.on(SectorLaunchEvent.class, e -> say("launched", e.sector.id));
            control.saves = saves;
            control.sound = bare(Noise.class);
            control.input = life % 3 == 2 ? bare(Thumbs.class) : bare(Hands.class);
            ((CoreBlock)Blocks.coreShard).landMusic = life % 4 == 1 ? null : new Song();

            List<String> steps = new ArrayList<>();
            Seq<String> next = new Seq<>();
            for(int n = 0; n < 130; n++){
                String op = next.any() ? next.remove(0) : n == 0 ? "load" : n == 1 ? "world" : pick("damage", "clientLoad", "set", "set", "play", "worldLoad", "worldLoad", "saveLoad", "reset", "wave", "gameOver", "unlock", "unlock", "unlock", "capture", "capture", "hold",
                    "newGame", "newGame", "newGame", "newGame", "saveWrite", "host", "advance", "advance", "advance", "advance", "advance", "update", "update", "update", "update", "update", "update", "update", "update", "update", "map", "sector", "sector", "sector", "sector", "sector", "sector", "sector",
                    "sector", "newSector", "dispose", "pause", "pause", "resume", "resume", "init", "input", "world", "auto", "setting");
                // The game as it stands.
                active = one(0.2);
                server = active && one(0.5);
                client = active && !server;
                Rules rules = Vars.state.rules;
                rules.pvp = one(0.2);
                rules.pauseDisabled = one(0.15);
                rules.sector = one(0.3) ? null : place();
                rules.enemyCoreBuildRadius = rand.random(50f, 400f);
                Vars.state.afterGameOver = one(0.1);
                cutscene = one(0.15);
                playerDead = one(0.5);
                String set = row(active, server, rules.pvp, rules.pauseDisabled, where(rules.sector), bits(rules.enemyCoreBuildRadius), Vars.state.afterGameOver, cutscene, playerDead);
                boolean stands = false;
                String arg = "null";
                switch(op){
                    case "load": control.loadAsync(); arg = "" + bits(Draw.scl); break;
                    case "world":{
                        build(one(0.9), 0, rand.random(4, 9), false);
                        stands = true;
                        break;
                    }
                    case "damage":{
                        Building b = Groups.build.isEmpty() ? null : Groups.build.index(rand.random(Groups.build.size() - 1));
                        if(b == null) break;
                        arg = row(b.tile.x, b.tile.y, b.team.id);
                        Events.fire(new BuildDamageEvent().set(b, null));
                        break;
                    }
                    case "clientLoad":{
                        skipMods = one(0.7);
                        anyMods = one(0.7);
                        arg = row(skipMods, anyMods);
                        Events.fire(new ClientLoadEvent());
                        break;
                    }
                    case "set":{
                        State state = pick(State.playing, State.playing, State.paused, State.menu);
                        arg = "" + state.ordinal();
                        Vars.state.set(state);
                        break;
                    }
                    case "play":{
                        assigned = pick(Team.sharded, Team.crux);
                        arg = "" + assigned.id;
                        Events.fire(new PlayEvent());
                        break;
                    }
                    case "worldLoad":{
                        me.x = one(0.5) ? 0f : 33f;
                        me.y = one(0.5) ? 0f : 44f;
                        rules.editor = one(0.2);
                        editorShown = one(0.2);
                        hostFails = one(0.5);
                        arg = row(bits(me.x), bits(me.y), rules.editor, editorShown, hostFails);
                        Events.fire(new WorldLoadEvent());
                        break;
                    }
                    case "saveLoad": Events.fire(new SaveLoadEvent(false)); break;
                    case "reset": Events.fire(new ResetEvent()); break;
                    case "wave":{
                        Chart chart = new Chart();
                        chart.best = rand.random(0, 20);
                        Vars.state.map = chart;
                        Vars.state.wave = rand.random(0, 20);
                        arg = row(chart.best, Vars.state.wave);
                        Events.fire(new WaveEvent());
                        break;
                    }
                    case "gameOver":{
                        Vars.headless = one(0.2);
                        saves.now = one(0.6) ? saves.new Slot() : null;
                        Team winner = pick(Team.sharded, Team.crux);
                        // A client's call is sent, and not run here.
                        if(client) client = active = false;
                        Vars.state.wave = rand.random(0, 20);
                        arg = row(Vars.headless, saves.now != null, winner.id, active, Vars.state.wave);
                        Vars.state.stats.wavesLasted = 0;
                        Events.fire(new GameOverEvent(winner));
                        arg = row(arg, Vars.state.stats.wavesLasted, Vars.state.won);
                        Vars.headless = true;
                        saves.now = null;
                        break;
                    }
                    case "hold":{
                        Sector s = place();
                        s.save = saves.new Slot();
                        s.info.hasCore = one(0.8);
                        s.info.waves = one(0.2);
                        s.info.attack = false;
                        arg = row(where(s), s.info.hasCore, s.info.waves);
                        break;
                    }
                    case "unlock":{
                        SectorPreset won = one(0.4) ? pick(SectorPresets.groundZero, SectorPresets.crateredBattleground, SectorPresets.biomassFacility) : null;
                        if(won != null){
                            // What waits for a sector to be captured is there now.
                            won.sector.save = saves.new Slot();
                            won.sector.info.waves = won.sector.info.attack = false;
                            won.sector.info.hasCore = true;
                            won.clearUnlock();
                        }
                        UnlockableContent c = won != null ? won : one(0.6) ? pick(SectorPresets.groundZero, SectorPresets.frozenForest, SectorPresets.onset, SectorPresets.ruinousShores) : opened().random(rand);
                        arg = row(text(c.getContentType().name()), text(c.name), won != null);
                        c.unlock();
                        break;
                    }
                    case "capture":{
                        Sector s = one(0.4) ? SectorPresets.planetaryTerminal.sector : place();
                        boolean first = one(0.7);
                        arg = row(where(s), first);
                        Events.fire(new SectorCaptureEvent(s, first));
                        break;
                    }
                    case "newGame":{
                        if(one(0.8)){
                            build(one(0.95), 0, rand.random(2, 7), false);
                        }
                        boolean cached = rules.sector != null && one(0.5);
                        if(rules.sector != null){
                            rules.sector.info.importRateCache = cached ? new float[Vars.content.items().size] : null;
                            if(cached) rules.sector.info.importRateCache[0] = 5f;
                        }
                        Events.fire(Trigger.newGame);
                        arg = row(cached, cached ? bits(rules.sector.info.importRateCache[0]) : 0);
                        // A save is written, or a game hosted, while the base is still landing.
                        if(((Seq<?>)get(control, Control.class, "toBePlaced")).size > 1 && one(0.6)) next.add("advance", pick("saveWrite", "host"));
                        stands = true;
                        break;
                    }
                    case "saveWrite":{
                        for(Planet p : new Planet[]{Planets.serpulo, Planets.erekir}) Core.settings.remove(p.name + "-campaign-stats");
                        Events.fire(new SaveWriteEvent());
                        arg = row(Core.settings.has("serpulo-campaign-stats"), Core.settings.has("erekir-campaign-stats"));
                        stands = true;
                        break;
                    }
                    case "host":{
                        Events.fire(new HostEvent());
                        stands = true;
                        break;
                    }
                    case "advance":{
                        int ticks = next.any() ? rand.random(60, 260) : rand.random(1, 90);
                        arg = "" + ticks;
                        for(int i = 0; i < ticks; i++) Time.update();
                        Seq<arc.util.Timer.Task> due = tasks.copy();
                        tasks.clear();
                        due.each(arc.util.Timer.Task::run);
                        stands = true;
                        break;
                    }
                    case "update":{
                        keys.clear();
                        StringJoiner tapped = new StringJoiner(", ", "[", "]");
                        for(String key : new String[]{"fullscreen", "performance_metrics", "pause", "menu", "back", "screenshot"}){
                            if(one(0.3)){
                                keys.add(key);
                                tapped.add(text(key));
                            }
                        }
                        dialog = one(0.2);
                        keyboard = one(0.2);
                        field = one(0.2);
                        restartShown = one(0.2);
                        minimapShown = one(0.2);
                        chatShown = one(0.3);
                        pausedShown = one(0.3);
                        assetsFail = one(0.2);
                        Vars.mobile = one(0.2);
                        boolean lostPlayer = one(0.1), lostCamera = one(0.1), child = one(0.5);
                        if(lostPlayer) me.y = Float.NaN;
                        if(lostCamera) Core.camera.position.set(Float.NaN, one(0.5) ? Float.NaN : 3f);
                        stage.root.clearChildren();
                        if(child) stage.root.addChild(new Element());
                        arg = row(tapped, dialog, keyboard, field, restartShown, minimapShown, chatShown, pausedShown, assetsFail, Vars.mobile, lostPlayer, lostCamera, Float.isNaN(Core.camera.position.y), child);
                        control.update();
                        Vars.mobile = false;
                        break;
                    }
                    case "map":{
                        boolean playtest = one(0.5);
                        invalidMap = one(0.5);
                        stage.current = one(0.5) ? current : null;
                        // A new save's name has the date in it.
                        boolean create = one(0.5) && (playtest || invalidMap);
                        Core.settings.put("savecreate", create);
                        Rules with = new Rules();
                        with.sector = SectorPresets.groundZero.sector;
                        with.editor = true;
                        Chart chart = new Chart();
                        Vars.state.playtestingMap = null;
                        arg = row(playtest, invalidMap, stage.current != null, create);
                        control.playMap(chart, with, playtest);
                        arg = row(arg, Vars.state.rules == with, Vars.state.playtestingMap == chart, with.sector == null, with.editor, with.spawns == loaded.spawns);
                        stands = true;
                        break;
                    }
                    case "sector": case "newSector":{
                        Sector s = place(), origin = one(0.3) ? null : place();
                        if(op.equals("newSector")){
                            control.playNewSector(origin, s, new Again());
                            arg = row(where(origin), where(s));
                        }else{
                            Vars.state.set(one(0.5) ? State.playing : State.menu);
                            saves.now = one(0.4) ? saves.new Slot() : null;
                            boolean playing = Vars.state.isGame(), had = saves.now != null;
                            Slots.Slot slot = one(0.9) ? saves.new Slot() : null;
                            SectorInfo info = s.info;
                            // Half of the time, a base that was lost and is carried over.
                            boolean carried = one(0.5);
                            info.hasCore = !carried && one(0.5);
                            int spawn = !carried && one(0.2) ? 0 : !carried && one(0.2) ? Point2.pack(size + 5, 3) : Point2.pack(rand.random(8, size - 8), rand.random(8, size - 8));
                            info.spawnPosition = spawn;
                            boolean matches = carried || one(0.7);
                            info.lastPresetName = s.preset == null ? null : s.preset.name;
                            if(s.preset != null){
                                info.lastWidth = s.preset.generator.map.width;
                                info.lastHeight = s.preset.generator.map.height;
                            }
                            if(!matches) info.lastPresetName = "another";
                            boolean lose = !carried && one(0.2);
                            s.planet.campaignRules.clearSectorOnLose = lose;
                            boolean onLose = s.planet.clearSectorOnLose;
                            // A planet whose sectors are cleared as they are lost never carries a base over.
                            boolean keep = carried || one(0.6);
                            if(keep) s.planet.clearSectorOnLose = false;
                            Vars.clearSectors = one(0.05);
                            s.save = slot;
                            if(slot != null){
                                slot.broken = one(0.1);
                                slot.core = one(0.4);
                                slot.spawn = 0;
                            }
                            arg = row(where(origin), where(s), playing, had, slot == null ? "null" : row(slot.broken, slot.core), info.hasCore, spawn, matches, lose, keep, Vars.clearSectors);
                            Method play = Control.class.getDeclaredMethod("playSector", Sector.class, Sector.class, WorldReloader.class);
                            play.setAccessible(true);
                            try{
                                play.invoke(control, origin, s, new Again());
                            }catch(InvocationTargetException e){
                                if(!(e.getCause() instanceof RuntimeException)) throw e;
                                e.getCause().printStackTrace();
                                throw e;
                            }
                            arg = row(arg, s.save != null, s.planet.getLastSector().id);
                            s.planet.campaignRules.clearSectorOnLose = false;
                            s.planet.clearSectorOnLose = onLose;
                            Vars.clearSectors = false;
                            saves.now = null;
                        }
                        arg = row(arg, where(Vars.state.rules.sector), where(s.info.origin), where(s.info.destination), s.info.attempts, Vars.state.rules.cloudColor.rgba());
                        stands = true;
                        break;
                    }
                    case "dispose":{
                        saves.now = one(0.5) ? saves.new Slot() : null;
                        // One that is saved on its own would be saved as the game ends.
                        arg = "" + (saves.now != null);
                        control.dispose();
                        saves.now = null;
                        break;
                    }
                    case "pause": control.pause(); break;
                    case "resume": control.resume(); break;
                    case "init": control.init(); break;
                    case "input":{
                        boolean desktop = one(0.6), has = one(0.5);
                        processors.clear();
                        if(has) processors.add(control.input);
                        control.input.block = one(0.5) ? Blocks.router : null;
                        arg = row(desktop, has, control.input.block != null);
                        control.setInput(desktop ? bare(Hands.class) : bare(Thumbs.class));
                        arg = row(arg, control.input.block != null, processors.contains(control.input), processors.size);
                        break;
                    }
                    case "auto": control.checkAutoUnlocks(); break;
                    case "setting":{
                        String key = pick("skipcoreanimation", "backgroundpause", "musicvol");
                        Object value = key.equals("musicvol") ? (Object)pick(0, 1, 40, 100) : (Object)one(0.5);
                        Core.settings.put(key, value);
                        arg = row(text(key), value);
                        break;
                    }
                }
                if(posted.any()){
                    say("posted");
                    Seq<Runnable> now = posted.copy();
                    posted.clear();
                    now.each(Runnable::run);
                }
                String made = worlds.toString();
                worlds.clear();
                steps.add(row(text(op), set, arg, made, said(), row(stateOf(), bits(me.x), bits(me.y), bits(me.deathTimer), me.admin, me.team().id, bits(Core.camera.position.x), bits(Core.camera.position.y), control.isHighScore(), control.indicators.list().size,
                    ((Seq<?>)get(control, Control.class, "toBePlaced")).size, ((Seq<?>)get(control, Control.class, "toBePlacedConfigs")).size, get(control, Control.class, "wasPaused"), get(control, Control.class, "backgroundPaused"),
                    Core.settings.getBool("fullscreen"), Core.settings.getBool("showperformance"), opened().count(UnlockableContent::unlocked)), stands ? standing() : "null"));
            }
            out.add(rows(steps));
        }

        map.clear();
        map.putAll(kept);
        for(Block b : Vars.content.blocks()) b.placeEffect = places.get(b);
        set(null, Fx.class, "coreBuildBlock", effects[0]);
        set(null, Fx.class, "coreBuildShockwave", effects[1]);
        ((CoreBlock)Blocks.coreShard).landMusic = land;
        Sounds.waveSpawn = wave;
        for(UnlockableContent c : opened()) c.clearUnlock();
        Time.clear();
        set(thread, thread.getClass(), "instance", timer);
        Core.app = app;
        Core.graphics = graphics;
        Core.input = input;
        Core.assets = assets;
        Core.atlas = atlas;
        Core.scene = scene;
        Core.camera = camera;
        Core.bundle = bundle;
        Vars.world = world;
        Vars.net = net;
        Vars.logic = logic;
        Vars.netServer = netServer;
        Vars.netClient = netClient;
        Vars.control = controlled;
        Vars.renderer = rendered;
        Vars.ui = screens;
        Vars.mods = mods;
        Vars.platform = platform;
        Vars.player = player;
        Vars.state.rules = new Rules();
        set(Vars.state, GameState.class, "state", State.menu);
        Groups.clear();
        return rows(out);
    }

    static TextureAtlas.AtlasRegion found;

    static class Atlas extends TextureAtlas{
        @Override public AtlasRegion find(String name){
            say("atlas", text(name));
            return found;
        }
    }

    static int stateOf(){
        return Vars.state.getState().ordinal();
    }
}
