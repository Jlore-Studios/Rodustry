// Rodustry: original file (GPL-3.0).
// What upstream's weapons, abilities, unit types and weather draw for fixed inputs, written to
// RODUSTRY_OUT/vectors/units-draws.json, whole units in units-bodies.json, and what is drawn
// with a shader of its own, in units-shaders.json. units-icons.json has the images that each type's createIcons packs,
// from sprites of their real sizes with made-up pixels (tests/images.luau has the same). Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUnitsDraw.java
//
// Core.batch writes down every call that reaches it, in the form tests/drawn.luau reads. The atlas holds no images: a
// region is made the first time something asks for its name, or is refused for good, by a seeded Rand; the file lists
// those that were made. The renderer's lights are drawn as sprites, so they are in the lists too.
//
// A value the spec sets is {"f": bits}, {"i": int}, {"b": boolean}, {"s": text}, {"c": [r, g, b, a] as bits} (a Color)
// or {"r": a region's name}.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.entities.abilities.*;
import mindustry.entities.part.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.mod.Mods;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.type.weapons.*;
import mindustry.type.weather.*;
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.blocks.payloads.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsUnitsDraw{
    static final int seed = 20261224;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        boolean[] done = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-units-draw").toFile()));
                    Vars.headless = true;
                    Vars.net = new Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();

                    view();
                    String abilities = abilities(), weapons = weapons(), types = types(), weather = weather(), edges = edges();
                    java.nio.file.Files.write(dir.resolve("units-draws.json"), ("{\"abilities\": [\n" + abilities + "\n],\n\"weapons\": [\n" + weapons
                        + "\n],\n\"types\": [\n" + types + "\n],\n\"floors\": " + floors + ",\n\"weather\": [\n" + weather + "\n],\n\"edges\": " + edges + ",\n\"regions\": [\n"
                        + String.join(",\n", atlas.made) + "\n]}\n").getBytes(StandardCharsets.UTF_8));
                    String bodies = bodies();
                    java.nio.file.Files.write(dir.resolve("units-bodies.json"), (bodies + ",\n\"regions\": [\n" + String.join(",\n", atlas.made)
                        + "\n]}\n").getBytes(StandardCharsets.UTF_8));
                    String shaders = shaders();
                    java.nio.file.Files.write(dir.resolve("units-shaders.json"), ("{\"cases\": [\n" + shaders + "\n],\n\"regions\": [\n"
                        + String.join(",\n", atlas.made) + "\n]}\n").getBytes(StandardCharsets.UTF_8));
                    java.nio.file.Files.write(dir.resolve("units-icons.json"), ("[\n" + icons() + "\n]\n").getBytes(StandardCharsets.UTF_8));
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
    }

    // The view: a batch, an atlas, a renderer.

    static final class Tex extends Texture{
        final String name;

        Tex(String name, int width, int height){
            this.name = name;
            this.width = width;
            this.height = height;
        }

        @Override public boolean isDisposed(){ return false; }
        @Override public String toString(){ return name; }
    }

    static final class Atlas extends TextureAtlas{
        final Rand rand = new Rand(seed);
        final Set<String> asked = new HashSet<>();
        final List<String> made = new ArrayList<>();
        /** Whether a region that isn't there may be refused: a content's own regions, which draw checks for. */
        boolean refuse = false;

        void ask(String name){
            if(!asked.add(name)) return;
            if(refuse && !name.startsWith("anthicus-blade") && rand.chance(name.contains("-heat") || name.contains("-cell") || name.contains("-outline") ? 0.4 : 0.1)) return;
            // Not square, so that a width can't pass for a height.
            int w = rand.random(5, 40), h = w + rand.random(1, 9);
            addRegion(name, new Tex(name, w, h), 0, 0, w, h);
            made.add("[" + quote(name) + ", " + w + ", " + h + "]");
        }

        @Override public AtlasRegion find(String name){ ask(name); return super.find(name); }
        @Override public TextureRegion find(String name, String def){ ask(name); return super.find(name, def); }
        @Override public TextureRegion find(String name, TextureRegion def){ ask(name); return super.find(name, def); }
    }

    static final class Recorder extends Batch{
        final Seq<String> out = new Seq<>();
        /** What the shader of a draw is told, by the draw's index: [index, name, region, progress, time, color?]. */
        final Seq<String> shades = new Seq<>();

        void shade(){
            if(customShader == null) return;
            if(customShader == Shaders.armor){
                shades.add("[" + out.size + ", \"unitarmor\", " + quote(Shaders.armor.region.toString()) + ", " + bits(Shaders.armor.progress) + ", " + bits(Shaders.armor.time) + "]");
            }else if(customShader == Shaders.build){
                shades.add("[" + out.size + ", \"unitbuild\", " + quote(Shaders.build.region.toString()) + ", " + bits(Shaders.build.progress) + ", " + bits(Shaders.build.time)
                    + ", " + value(Shaders.build.color) + "]");
            }else{
                throw new IllegalStateException("a shader no case has");
            }
        }

        @Override
        protected void draw(Texture texture, float[] v, int offset, int count){
            for(int i = offset; i < offset + count; i += 24){
                StringBuilder s = new StringBuilder("[\"q\", \"" + texture + "\", " + z + ", " + blend(blending) + ", " + packed(v[i + 5]));
                for(int c = i; c < i + 24; c += 6){
                    s.append(", ").append(f(v[c])).append(", ").append(f(v[c + 1])).append(", ").append(packed(v[c + 2]))
                        .append(", ").append(f(v[c + 3])).append(", ").append(f(v[c + 4]));
                }
                shade();
                out.add(s.append("]").toString());
            }
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float ox, float oy, float w, float h, float rot){
            String name = region instanceof TextureAtlas.AtlasRegion a ? a.name : region.texture.toString();
            shade();
            out.add("[\"r\", " + quote(name) + ", " + f(x) + ", " + f(y) + ", " + f(ox) + ", " + f(oy) + ", " + f(w) + ", " + f(h)
                + ", " + f(rot) + ", " + packed(colorPacked) + ", " + packed(mixColorPacked) + ", " + z + ", " + blend(blending)
                + (region.u == 0f && region.v == 0f && region.u2 == 1f && region.v2 == 1f ? "" : ", " + region.u + ", " + region.v + ", " + region.u2 + ", " + region.v2) + "]");
        }

        @Override
        protected void flush(){
        }
    }

    static Atlas atlas;
    static ProbeRenderer renderer;
    static float minScale = 2f;
    static int width = 640, height = 360;

    static class ProbeRenderer extends Renderer{
        @Override public float minScale(){ return minScale; }
    }

    /** Draws a light at once, where upstream's keeps it for the light buffer. */
    static class ProbeLights extends LightRenderer{
        void sprite(TextureRegion region, float x, float y, float w, float h, float rotation, Color color, float opacity){
            float was = Draw.getColorPacked();
            Draw.color(color, opacity);
            Draw.rect(region, x, y, w, h, rotation);
            Draw.color(was);
        }

        @Override public void add(float x, float y, float radius, Color color, float opacity){
            sprite(Core.atlas.find("light"), x, y, radius, radius, 0f, color, opacity);
        }
        @Override public void add(float x, float y, TextureRegion region, float rotation, Color color, float opacity){
            sprite(region, x, y, 7f, 9f, rotation, color, opacity);
        }
        @Override public void line(float x, float y, float x2, float y2, float stroke, Color tint, float alpha){
            sprite(Core.atlas.find("light"), x, y, x2, y2, stroke, tint, alpha);
        }
    }

    static <T> T unsafe(Class<T> type) throws Exception{
        Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        return type.cast(((sun.misc.Unsafe)field.get(null)).allocateInstance(type));
    }

    static void view() throws Exception{
        Core.batch = new Recorder();
        Core.camera = new Camera();
        Core.atlas = atlas = new Atlas();
        atlas.find("error");
        atlas.setErrorRegion("error");
        renderer = unsafe(ProbeRenderer.class);
        field(Renderer.class, "lights").set(renderer, unsafe(ProbeLights.class));
        Vars.renderer = renderer;
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return width; }
            @Override public int getHeight(){ return height; }
        };
        Core.settings.put("showweather", true);
        Draw.reset();
    }

    // Writing.

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"") + "\"";
    }

    /** Places, to four decimals: the spec compares them within a tolerance. */
    static String f(float value){
        if(Float.isNaN(value) || Float.isInfinite(value)) return "\"" + value + "\"";
        return new java.math.BigDecimal(value).setScale(4, java.math.RoundingMode.HALF_EVEN).stripTrailingZeros().toPlainString();
    }

    static int bits(float value){
        return Float.floatToRawIntBits(value);
    }

    static String packed(float color){
        return Integer.toUnsignedString(Float.floatToRawIntBits(color));
    }

    static String blend(Blending b){
        return b == Blending.normal ? "\"normal\"" : b == Blending.additive ? "\"additive\"" : "\"other\"";
    }

    static String value(Object v){
        if(v == null) return "null";
        if(v instanceof Float f) return "{\"f\": " + bits(f) + "}";
        if(v instanceof Integer i) return "{\"i\": " + i + "}";
        if(v instanceof Boolean b) return "{\"b\": " + b + "}";
        if(v instanceof String s) return "{\"s\": " + quote(s) + "}";
        if(v instanceof Color c) return "{\"c\": [" + bits(c.r) + "," + bits(c.g) + "," + bits(c.b) + "," + bits(c.a) + "]}";
        if(v instanceof TextureAtlas.AtlasRegion r) return "{\"r\": " + quote(r.name) + "}";
        throw new IllegalArgumentException("value " + v);
    }

    static Field field(Class<?> type, String name) throws Exception{
        for(Class<?> c = type; c != null; c = c.getSuperclass()){
            for(Field f : c.getDeclaredFields()){
                if(f.getName().equals(name)){
                    f.setAccessible(true);
                    return f;
                }
            }
        }
        throw new IllegalArgumentException("no field " + name + " in " + type);
    }

    static final String HOLE = "\u0000";

    /** An object of the file: the fields set on something, each as it was last set. */
    static final class Note{
        final StringJoiner text = new StringJoiner(", ", "{", "}");
        final Map<String, String> fields = new LinkedHashMap<>();

        void set(Object on, String name, Object v) throws Exception{
            field(on.getClass(), name).set(on, v);
            if(fields.isEmpty()) text.add(HOLE);
            fields.put(name, quote(name) + ": " + value(v));
        }

        @Override public String toString(){ return text.toString().replace(HOLE, String.join(", ", fields.values())); }
    }

    /** What was drawn since the last take. Each case leaves its layer, color and scales for the probe to show. */
    static String take(){
        Draw.rect("probe", 1f, 2f);
        Lines.line(3f, 4f, 5f, 6f);
        Seq<String> out = ((Recorder)Core.batch).out;
        String text = "[" + out.toString(", ") + "]";
        out.clear();
        Draw.reset();
        Draw.z(0f);
        Draw.scl();
        return text;
    }

    static Color color(Rand rand){
        return new Color(rand.random(1f), rand.random(1f), rand.random(1f), rand.random(3) == 0 ? rand.random(1f) : 1f);
    }

    // Units.

    static class DrawUnit extends UnitEntity{
        boolean mines, builds, local, can;

        @Override public boolean mining(){ return mines; }
        @Override public boolean activelyBuilding(){ return builds; }
        @Override public boolean isLocal(){ return local; }
        @Override public boolean canShoot(){ return can; }
        @Override public void drawBuildingBeam(float px, float py){
            Draw.z(77f);
            Draw.rect("beam", px, py);
        }
    }


    static DrawUnit unit(Rand rand, UnitType type, Note n) throws Exception{
        DrawUnit u = new DrawUnit();
        u.type = type;
        u.team = Team.baseTeams[rand.random(1, 3)];
        n.text.add("\"type\": " + quote(type.name)).add("\"team\": " + u.team.id);
        n.set(u, "x", rand.random(-300f, 300f));
        n.set(u, "y", rand.random(-300f, 300f));
        n.set(u, "rotation", rand.random(-30f, 400f));
        n.set(u, "id", rand.random(1, 100000));
        n.set(u, "shield", rand.random(3) == 0 ? 0f : rand.random(1f, 90f));
        n.set(u, "maxHealth", rand.random(50f, 900f));
        n.set(u, "health", u.maxHealth * rand.random(-0.1f, 1.2f));
        n.set(u, "hitTime", rand.random(1) == 0 ? 0f : rand.random(1f));
        n.set(u, "healTime", rand.random(1) == 0 ? 0f : rand.random(1.5f));
        n.set(u, "drownTime", rand.random(2) == 0 ? rand.random(1f) : 0f);
        if(rand.random(3) != 0){
            Block[] drowned = {Blocks.water, Blocks.tar, Blocks.deepwater};
            u.lastDrownFloor = (Floor)drowned[rand.random(2)];
            n.text.add("\"lastDrownFloor\": " + quote(u.lastDrownFloor.name));
        }
        n.set(u, "mines", rand.random(3) != 0);
        n.set(u, "builds", rand.random(3) != 0);
        n.set(u, "local", rand.random(1) == 0);
        n.set(u, "can", rand.random(4) != 0);
        u.vel.set(rand.range(2f), rand.range(2f));
        n.text.add("\"vel\": [" + bits(u.vel.x) + "," + bits(u.vel.y) + "]");
        Tile tile = new Tile(rand.random(-20, 20), rand.random(-20, 20));
        u.mineTile = tile;
        n.text.add("\"mineTile\": [" + tile.x + "," + tile.y + "]");
        return u;
    }

    /** The clock and Mathf.rand of a case, and the color that a type's applyColor may be left with. */
    static String start(Rand rand, int count){
        Time.time = rand.random(3) == 0 ? rand.random(100000f, 400000f) : rand.random(3000f);
        Mathf.rand.setSeed(seed + count);
        renderer.animateShields = rand.random(1) == 0;
        Tmp.c1.set(0.25f, 0.5f, 0.75f, 1f);
        float z = rand.random(1f, 150f);
        Draw.z(z);
        return "\"seed\": " + (seed + count) + ", \"time\": " + bits(Time.time) + ", \"animate\": " + renderer.animateShields + ", \"z\": " + bits(z);
    }

    // Abilities.

    static class Suppression extends SuppressionFieldAbility{
        int hash;
        @Override public int hashCode(){ return hash; }
    }

    static final String[] kinds = {"ForceField", "ShieldArc", "EnergyField", "SuppressionField", "MoveLightning", "ArmorPlate"};

    static String abilities() throws Exception{
        List<String> cases = new ArrayList<>();
        Rand rand = new Rand(seed + 1);
        for(String kind : kinds){
            for(int i = 0; i < 14; i++){
                Note n = new Note();
                Ability a;
                if(kind.equals("ForceField")){
                    a = new ForceFieldAbility(60f, 0.1f, 200f, 300f);
                    n.set(a, "radius", rand.random(20f, 90f));
                    n.set(a, "sides", rand.random(3, 9));
                    n.set(a, "rotation", rand.random(360f));
                    n.set(a, "radiusScale", rand.random(1f));
                    n.set(a, "alpha", rand.random(1.4f));
                }else if(kind.equals("ShieldArc")){
                    a = new ShieldArcAbility();
                    n.set(a, "radius", rand.random(20f, 70f));
                    n.set(a, "angle", rand.random(30f, 340f));
                    n.set(a, "angleOffset", rand.range(90f));
                    n.set(a, "x", rand.range(20f));
                    n.set(a, "y", rand.range(20f));
                    n.set(a, "width", rand.random(3f, 16f));
                    n.set(a, "widthScale", rand.random(4) == 0 ? rand.random(0.002f) : rand.random(1f));
                    n.set(a, "alpha", rand.random(1.4f));
                    n.set(a, "drawArc", rand.random(3) != 0);
                    n.set(a, "offsetRegion", rand.random(1) == 0);
                    if(rand.random(1) == 0) n.set(a, "color", color(rand));
                    if(rand.random(1) == 0) n.set(a, "region", "arc-shield");
                }else if(kind.equals("EnergyField")){
                    a = new EnergyFieldAbility(1f, 1f, 1f);
                    n.set(a, "x", rand.range(20f));
                    n.set(a, "y", rand.range(20f));
                    n.set(a, "range", rand.random(40f, 160f));
                    n.set(a, "layer", rand.random(20f, 130f));
                    n.set(a, "blinkScl", rand.random(5f, 40f));
                    n.set(a, "blinkSize", rand.random(0.05f, 0.6f));
                    n.set(a, "effectRadius", rand.random(2f, 9f));
                    n.set(a, "sectorRad", rand.random(0.05f, 0.3f));
                    n.set(a, "rotateSpeed", rand.range(2f));
                    n.set(a, "sectors", rand.random(1, 7));
                    n.set(a, "color", color(rand));
                    n.set(a, "curStroke", rand.random(3) == 0 ? 0f : rand.random(1f));
                }else if(kind.equals("SuppressionField")){
                    a = new Suppression();
                    n.set(a, "hash", rand.nextInt());
                    n.set(a, "x", rand.range(40f));
                    n.set(a, "y", rand.range(40f));
                    n.set(a, "layer", rand.random(20f, 130f));
                    n.set(a, "orbRadius", rand.random(2f, 9f));
                    n.set(a, "orbMidScl", rand.random(0.1f, 0.8f));
                    n.set(a, "orbSinScl", rand.random(3f, 20f));
                    n.set(a, "orbSinMag", rand.random(3f));
                    n.set(a, "color", color(rand));
                    n.set(a, "particleColor", color(rand));
                    n.set(a, "particles", rand.random(1, 20));
                    n.set(a, "particleSize", rand.random(1f, 8f));
                    n.set(a, "particleLen", rand.random(1f, 18f));
                    n.set(a, "rotateScl", rand.random(1f, 9f));
                    n.set(a, "particleLife", rand.random(20f, 200f));
                }else if(kind.equals("MoveLightning")){
                    a = new MoveLightningAbility(1f, 1, 1f, 1f, 1f, 1f, color(rand));
                    n.set(a, "color", color(rand));
                    n.set(a, "minSpeed", rand.random(1f));
                    n.set(a, "maxSpeed", rand.random(1.2f, 4f));
                    n.set(a, "heatRegion", rand.random(4) == 0 ? "error" : "lightning-heat");
                }else{
                    a = new ArmorPlateAbility();
                    n.set(a, "drawShine", false);
                    n.set(a, "drawPlate", rand.random(5) != 0);
                    n.set(a, "z", rand.random(1) == 0 ? -1f : rand.random(1f, 150f));
                    n.set(a, "warmup", rand.random(4) == 0 ? rand.random(0.002f) : rand.random(1f));
                    n.set(a, "plateSuffix", rand.random(1) == 0 ? "-armor" : "-plate");
                }
                cases.add(ability(rand, kind, a, n, i % 2 == 0 ? UnitTypes.quasar : UnitTypes.scepter, cases.size(), -1f));
            }
        }
        return String.join(",\n", cases);
    }

    static String ability(Rand rand, String kind, Ability a, Note n, UnitType type, int count, float shield) throws Exception{
        Note un = new Note();
        DrawUnit u = unit(rand, type, un);
        if(shield >= 0f) un.set(u, "shield", shield);
        type.region = Core.atlas.find(type.name);
        type.shieldColor = rand.random(1) == 0 ? null : color(rand);
        un.text.add("\"shieldColor\": " + value(type.shieldColor));
        String head = start(rand, count);
        atlas.refuse = true;
        a.draw(u);
        atlas.refuse = false;
        type.shieldColor = null;
        return "{\"kind\": " + quote(kind) + ", " + head + ", \"ability\": " + n + ", \"unit\": " + un + ", \"draws\": " + take() + "}";
    }

    // Weapons.

    static String weapons() throws Exception{
        List<String> cases = new ArrayList<>();
        Rand rand = new Rand(seed + 2);
        for(UnitType type : Vars.content.units()){
            type.mineLaserRegion = Core.atlas.find("minelaser");
            type.mineLaserEndRegion = Core.atlas.find("minelaser-end");
            for(int index = 0; index < type.weapons.size; index++){
                // As its unit type made it, then with fields of its own.
                for(int own = 0; own < 2; own++){
                    Weapon w = type.weapons.get(index).copy();
                    atlas.refuse = true;
                    w.load();
                    atlas.refuse = false;
                    Note wn = new Note();
                    if(own == 1){
                        wn.set(w, "x", rand.range(20f));
                        wn.set(w, "y", rand.range(20f));
                        wn.set(w, "shootX", rand.range(6f));
                        wn.set(w, "shootY", rand.range(6f));
                        wn.set(w, "rotate", rand.random(1) == 0);
                        wn.set(w, "baseRotation", rand.range(90f));
                        wn.set(w, "top", rand.random(1) == 0);
                        wn.set(w, "flipSprite", rand.random(1) == 0);
                        wn.set(w, "shadow", rand.random(1) == 0 ? -1f : rand.random(30f));
                        wn.set(w, "layerOffset", rand.range(2f));
                        wn.set(w, "recoil", rand.random(6f));
                        wn.set(w, "recoilPow", rand.random(0.5f, 3f));
                        wn.set(w, "heatColor", color(rand));
                        wn.set(w, "controllable", rand.random(1) == 0);
                    }
                    WeaponMount m = w.mountType.get(w);
                    Note mn = new Note();
                    mn.set(m, "rotation", rand.range(180f));
                    mn.set(m, "recoil", rand.random(1f));
                    mn.set(m, "reload", rand.random(w.reload));
                    mn.set(m, "smoothReload", rand.random(1f));
                    mn.set(m, "heat", rand.random(2) == 0 ? 0f : rand.random(1f));
                    mn.set(m, "warmup", rand.random(1f));
                    mn.set(m, "charge", rand.random(1f));
                    if(w.recoils > 0 && rand.random(3) != 0){
                        m.recoils = new float[w.recoils];
                        StringJoiner all = new StringJoiner(",", "[", "]");
                        for(int i = 0; i < w.recoils; i++) all.add("" + bits(m.recoils[i] = rand.random(1f)));
                        mn.text.add("\"recoils\": " + all);
                    }
                    Note un = new Note();
                    DrawUnit u = unit(rand, type, un);
                    if(m instanceof RepairBeamWeapon.HealBeamMount h){
                        mn.set(h, "strength", rand.random(4) == 0 ? 0f : rand.random(1f));
                        h.lastEnd.set(rand.range(300f), rand.range(300f));
                        mn.text.add("\"lastEnd\": [" + bits(h.lastEnd.x) + "," + bits(h.lastEnd.y) + "]");
                        if(rand.random(2) != 0){
                            DrawUnit target = new DrawUnit();
                            target.set(rand.range(300f), rand.range(300f));
                            target.hitSize = rand.random(4f, 40f);
                            target.rotation = rand.random(360f);
                            target.id = rand.random(1, 1000);
                            m.target = target;
                            mn.text.add("\"target\": [" + bits(target.x) + "," + bits(target.y) + "," + bits(target.hitSize) + "," + bits(target.rotation) + "," + target.id + "]");
                        }
                    }
                    String head = start(rand, 1000 + cases.size());
                    // The scale it is given is part of what it draws with.
                    if(own == 1 && rand.random(3) == 0) Draw.xscl = 1.5f;
                    float xscl = Draw.xscl;
                    w.draw(u, m);
                    String draws = take();
                    w.drawOutline(u, m);
                    cases.add("{\"unit\": " + un + ", \"index\": " + index + ", " + head + ", \"xscl\": " + bits(xscl) + ", \"weapon\": " + wn
                        + ", \"mount\": " + mn + ", \"draws\": " + draws + ", \"outline\": " + take() + "}");
                }
            }
        }
        return String.join(",\n", cases);
    }

    // What unit types draw for a weapon, and their mining beam.

    static String types() throws Exception{
        List<String> cases = new ArrayList<>();
        Rand rand = new Rand(seed + 3);
        UnitType[] types = {UnitTypes.dagger, UnitTypes.mono, UnitTypes.oct, UnitTypes.elude};
        for(int i = 0; i < 48; i++){
            UnitType type = types[i % types.length];
            Note tn = new Note(), un = new Note();
            boolean flash = type.healFlash, beam = type.drawMineBeam;
            float offset = type.mineBeamOffset;
            tn.set(type, "healFlash", rand.random(1) == 0);
            tn.set(type, "drawMineBeam", rand.random(4) != 0);
            tn.set(type, "mineBeamOffset", rand.range(12f));
            DrawUnit u = unit(rand, type, un);
            String head = start(rand, 2000 + i);
            float opacity = rand.random(1f);
            Renderer.unitLaserOpacity = opacity;
            type.applyColor(u);
            StringJoiner draws = new StringJoiner(", ", "[", "]");
            draws.add(take());
            Draw.color(0.5f, 0.6f, 0.7f, 0.8f);
            type.applyOutlineColor(u);
            draws.add(take());
            Draw.color(type.cellColor(u));
            draws.add(take());
            type.drawMining(u);
            draws.add(take());
            type.healFlash = flash;
            type.drawMineBeam = beam;
            type.mineBeamOffset = offset;
            cases.add("{" + head + ", \"opacity\": " + bits(opacity) + ", \"type\": " + tn + ", \"unit\": " + un + ", \"draws\": " + draws + "}");
        }
        Renderer.unitLaserOpacity = 1f;
        return String.join(",\n", cases);
    }

    // Weather.

    static final int WORLD = 60;
    /** The names of ground, then the index in it of each tile's floor, row by row. */
    static String floors;

    static String weather() throws Exception{
        Block[] ground = {Blocks.water, Blocks.sand, Blocks.deepwater, Blocks.tar, Blocks.stone, Blocks.slag, Blocks.space, Blocks.grass};
        Rand rand = new Rand(seed + 4);
        Vars.world.resize(WORLD, WORLD);
        Vars.world.tiles.fill();
        StringBuilder map = new StringBuilder();
        for(int y = 0; y < WORLD; y++){
            for(int x = 0; x < WORLD; x++){
                int k = rand.random(1) == 0 ? rand.random(1) : rand.random(ground.length - 1);
                field(Tile.class, "floor").set(Vars.world.tile(x, y), ground[k]);
                map.append(k);
            }
        }
        StringJoiner names = new StringJoiner(", ", "[", "]");
        for(Block b : ground) names.add(quote(b.name));
        floors = "{\"names\": " + names + ", \"map\": " + quote(map.toString()) + "}";

        List<String> cases = new ArrayList<>();
        Weather[] all = {Weathers.rain, Weathers.snow, Weathers.sandstorm, Weathers.sporestorm, Weathers.fog, Weathers.suspendParticles, null, null, null};
        for(int i = 0; i < 45; i++){
            Weather w = all[i % all.length];
            Note wn = new Note();
            if(w == null && i % all.length == 6){
                RainWeather r = new RainWeather("rodustry-rain-" + i);
                w = r;
                wn.set(r, "xspeed", rand.range(6f));
                wn.set(r, "yspeed", rand.range(9f));
                wn.set(r, "density", rand.random(300f, 3000f));
                wn.set(r, "stroke", rand.random(0.3f, 3f));
                wn.set(r, "sizeMin", rand.random(2f, 8f));
                wn.set(r, "sizeMax", rand.random(9f, 60f));
                wn.set(r, "splashTimeScale", rand.random(5f, 60f));
                wn.set(r, "color", color(rand));
                wn.text.add("\"rain\": true");
            }else if(w == null){
                ParticleWeather p = new ParticleWeather("rodustry-dust-" + i);
                w = p;
                wn.set(p, "particleRegion", "dust");
                wn.set(p, "color", color(rand));
                wn.set(p, "noiseColor", color(rand));
                wn.set(p, "xspeed", rand.range(6f));
                wn.set(p, "yspeed", rand.range(6f));
                wn.set(p, "density", rand.random(500f, 3000f));
                wn.set(p, "sizeMin", rand.random(2f, 8f));
                wn.set(p, "sizeMax", rand.random(9f, 60f));
                wn.set(p, "minAlpha", rand.random(0.5f));
                wn.set(p, "maxAlpha", rand.random(0.5f, 1f));
                wn.set(p, "baseSpeed", rand.random(9f));
                wn.set(p, "sinSclMin", rand.random(5f, 30f));
                wn.set(p, "sinSclMax", rand.random(31f, 90f));
                wn.set(p, "sinMagMin", rand.random(3f));
                wn.set(p, "sinMagMax", rand.random(4f, 20f));
                wn.set(p, "useWindVector", rand.random(1) == 0);
                wn.set(p, "randomParticleRotation", rand.random(1) == 0);
                wn.set(p, "drawParticles", rand.random(4) != 0);
                wn.set(p, "drawNoise", rand.random(1) == 0);
                wn.set(p, "noiseLayers", rand.random(1, 4));
                wn.set(p, "noiseScale", rand.random(300f, 3000f));
                wn.set(p, "noiseLayerSpeedM", rand.random(0.5f, 1.6f));
                wn.set(p, "noiseLayerAlphaM", rand.random(0.5f, 1f));
                wn.set(p, "noiseLayerSclM", rand.random(0.5f, 1.2f));
                wn.set(p, "noiseLayerColorM", rand.random(0.5f, 1f));
                wn.set(p, "opacityMultiplier", rand.random(0.3f, 1f));
            }
            // Loading asks for the noise of a client's assets, which there are none of: it is given below.
            w.load();
            if(w instanceof ParticleWeather p && p.drawNoise) p.noise = new Tex("noise", 256, 256);

            cases.add(weather(rand, w, wn, 3000 + i, false));
        }
        return String.join(",\n", cases);
    }

    static String weather(Rand rand, Weather w, Note wn, int count, boolean shows) throws Exception{
        Note sn = new Note();
        WeatherState state = WeatherState.create();
        state.weather(w);
        sn.set(state, "intensity", rand.random(3) == 0 ? 1f : rand.random(0.2f, 1.2f));
        sn.set(state, "opacity", rand.random(1f));
        state.windVector.set(rand.range(1f), rand.range(1f));
        sn.text.add("\"wind\": [" + bits(state.windVector.x) + "," + bits(state.windVector.y) + "]");

        String head = start(rand, count);
        minScale = rand.random(1.5f, 4f);
        width = rand.random(400, 900);
        height = rand.random(300, 700);
        Core.camera.position.set(rand.random(-40f, 520f), rand.random(-40f, 520f));
        Core.camera.resize(rand.random(60f, 240f), rand.random(60f, 200f));
        renderer.weatherAlpha = shows ? rand.random(0.2f, 1f) : rand.random(8) == 0 ? rand.random(0.0002f) : rand.random(1f);
        renderer.drawWeather = shows || rand.random(12) != 0;
        boolean shown = shows || rand.random(12) != 0;
        Core.settings.put("showweather", shown);
        state.draw();
        return "{" + head + ", \"name\": " + quote(w.name) + ", \"weather\": " + wn + ", \"state\": " + sn
            + ", \"view\": [" + bits(minScale) + "," + width + "," + height + "," + bits(Core.camera.position.x) + "," + bits(Core.camera.position.y)
            + "," + bits(Core.camera.width) + "," + bits(Core.camera.height) + "], \"alpha\": " + bits(renderer.weatherAlpha)
            + ", \"drawWeather\": " + renderer.drawWeather + ", \"show\": " + shown + ", \"draws\": " + take() + "}";
    }

    // What the cases above leave out, kept apart so that they stay as they are.

    /** Draws where it is told to, and leaves colors behind. */
    static class DirtyPart extends DrawPart{
        final boolean colors;

        DirtyPart(int recoilIndex, boolean under, boolean colors){
            this.recoilIndex = recoilIndex;
            this.under = under;
            this.colors = colors;
            turretShading = true;
        }

        @Override public void draw(PartParams p){
            Draw.rect("beam", p.x, p.y, turretShading ? 3f : 5f, 7f, p.recoil * 100f);
            Draw.rect("light", p.x, p.y);
            if(colors){
                Draw.color(0.2f, 0.4f, 0.6f, 0.8f);
                Draw.mixcol(Color.red, 0.5f);
            }
        }
    }

    static String edges() throws Exception{
        Rand rand = new Rand(seed + 5);
        List<String> abilities = new ArrayList<>(), weapons = new ArrayList<>(), types = new ArrayList<>(), weathers = new ArrayList<>();

        for(int i = 0; i < 20; i++){
            Note n = new Note();
            Ability a;
            String kind = i < 12 ? "MoveLightning" : i < 16 ? "ForceField" : "ArmorPlate";
            if(i < 12){
                a = new MoveLightningAbility(1f, 1, 1f, 1f, 1f, 1f, color(rand));
                n.set(a, "color", color(rand));
                n.set(a, "minSpeed", i == 0 ? 90f : rand.random(0.5f));
                n.set(a, "maxSpeed", i == 0 ? 91f : rand.random(2f, 6f));
                n.set(a, "heatRegion", "lightning-glow");
            }else if(i < 16){
                a = new ForceFieldAbility(60f, 0.1f, 200f, 300f);
                n.set(a, "radius", rand.random(20f, 90f));
                n.set(a, "sides", rand.random(3, 9));
                n.set(a, "rotation", rand.random(360f));
                n.set(a, "radiusScale", rand.random(0.2f, 1f));
                n.set(a, "alpha", rand.random(1.4f));
            }else{
                a = new ArmorPlateAbility();
                n.set(a, "drawShine", false);
                n.set(a, "z", rand.random(0.1f, 0.9f));
                n.set(a, "warmup", rand.random(0.1f, 1f));
            }
            abilities.add(ability(rand, kind, a, n, UnitTypes.quasar, 5000 + i, i < 16 && i >= 12 ? rand.random(0.1f, 0.9f) : -1f));
        }

        // Weapons no unit type has as they are here: ones that build, mine and turn, and one whose parts tell what they are given.
        UnitType type = UnitTypes.dagger;
        for(int i = 0; i < 48; i++){
            String kind = i % 3 == 0 ? "Mine" : i % 3 == 1 ? "Build" : "Parts";
            Weapon w = kind.equals("Mine") ? new MineWeapon("rodustry-tool") : kind.equals("Build") ? new BuildWeapon("rodustry-tool") : new Weapon("rodustry-tool");
            Note wn = new Note(), mn = new Note(), un = new Note();
            wn.set(w, "x", rand.range(20f));
            wn.set(w, "y", rand.range(20f));
            wn.set(w, "shootX", rand.range(6f));
            wn.set(w, "shootY", rand.range(6f));
            wn.set(w, "rotate", rand.random(3) != 0);
            wn.set(w, "baseRotation", rand.range(90f));
            wn.set(w, "recoil", rand.random(6f));
            wn.set(w, "reload", rand.random(5f, 50f));
            wn.set(w, "flipSprite", rand.random(1) == 0);
            wn.set(w, "top", rand.random(1) == 0);
            StringJoiner parts = new StringJoiner(",", "[", "]");
            if(kind.equals("Parts")){
                wn.set(w, "recoils", 3);
                for(int k = rand.random(1, 6); k > 0; k--){
                    DirtyPart part = new DirtyPart(rand.random(-1, 2), rand.random(1) == 0, rand.random(1) == 0);
                    w.parts.add(part);
                    parts.add("[" + part.recoilIndex + "," + part.under + "," + part.colors + "]");
                }
            }
            w.load();
            WeaponMount m = w.mountType.get(w);
            mn.set(m, "rotation", rand.range(180f));
            mn.set(m, "recoil", rand.random(1f));
            m.recoils = null;
            if(kind.equals("Parts") && rand.random(3) != 0){
                m.recoils = new float[3];
                StringJoiner all = new StringJoiner(",", "[", "]");
                for(int k = 0; k < 3; k++) all.add("" + bits(m.recoils[k] = rand.random(1f)));
                mn.text.add("\"recoils\": " + all);
            }
            DrawUnit u = unit(rand, type, un);
            String head = start(rand, 6000 + i);
            Draw.xscl = i % 2 == 0 ? 1.5f : 1f;
            float xscl = Draw.xscl;
            w.draw(u, m);
            String draws = take();
            w.drawOutline(u, m);
            weapons.add("{\"kind\": " + quote(kind) + ", \"parts\": " + parts + ", \"unit\": " + un + ", " + head + ", \"xscl\": " + bits(xscl)
                + ", \"weapon\": " + wn + ", \"mount\": " + mn + ", \"draws\": " + draws + ", \"outline\": " + take() + "}");
        }

        // A floor's map color is its image's, which a server doesn't load: here each has one.
        StringJoiner maps = new StringJoiner(", ", "{", "}");
        Map<Block, Color> was = new LinkedHashMap<>();
        for(Block b : new Block[]{Blocks.water, Blocks.deepwater, Blocks.tar, Blocks.slag}){
            was.put(b, b.mapColor.cpy());
            b.mapColor.set(rand.random(0.1f, 0.6f), rand.random(0.1f, 0.6f), rand.random(0.1f, 0.9f), 1f);
            maps.add(quote(b.name) + ": " + value(b.mapColor));
        }

        for(int i = 0; i < 16; i++){
            Note un = new Note();
            DrawUnit u = unit(rand, type, un);
            String head = start(rand, 7000 + i);
            Draw.color(0.5f, 0.6f, 0.7f, 0.8f);
            type.applyColor(u);
            String draws = take();
            Draw.color(0.5f, 0.6f, 0.7f, 0.8f);
            type.applyOutlineColor(u);
            types.add("{" + head + ", \"unit\": " + un + ", \"draws\": [" + draws + ", " + take() + "]}");
        }

        Weather probe = new Weather("rodustry-probe"){
            void dirty(String region){
                Draw.rect(region, 1f, 2f);
                Draw.color(0.2f, 0.4f, 0.6f, 0.8f);
                Lines.stroke(3f);
            }
            @Override public void drawOver(WeatherState state){ dirty("beam"); }
            @Override public void drawUnder(WeatherState state){ dirty("light"); }
        };
        for(int i = 0; i < 16; i++){
            boolean rain = i >= 4;
            Weather w = probe;
            Note wn = new Note();
            if(rain){
                RainWeather r = new RainWeather("rodustry-splash-" + i);
                w = r;
                wn.set(r, "density", 500f);
                wn.set(r, "splashTimeScale", rand.random(5f, 60f));
                wn.set(r, "color", color(rand));
                wn.text.add("\"rain\": true");
                r.load();
            }else{
                wn.set(w, "opacityMultiplier", rand.random(0.3f, 1f));
                wn.text.add("\"probe\": true");
            }
            weathers.add(weather(rand, w, wn, 8000 + i, true));
        }
        was.forEach((b, c) -> b.mapColor.set(c));

        return "{\"mapColors\": " + maps + ",\n\"abilities\": [\n" + String.join(",\n", abilities) + "\n],\n\"weapons\": [\n" + String.join(",\n", weapons)
            + "\n],\n\"types\": [\n" + String.join(",\n", types) + "\n],\n\"weather\": [\n" + String.join(",\n", weathers) + "\n]}";
    }

    // Whole units: every type's load, and what its own class of unit is drawn as.

    static class ProbePayload implements Payload{
        float x, y, rotation;

        @Override public void set(float x, float y, float rotation){
            this.x = x;
            this.y = y;
            this.rotation = rotation;
        }
        @Override public void draw(){ Draw.rect("beam", x, y, 9f, 11f, rotation); }
        @Override public void drawShadow(float alpha){}
        @Override public float x(){ return x; }
        @Override public float y(){ return y; }
        @Override public float rotation(){ return rotation; }
        @Override public float size(){ return 8f; }
        @Override public boolean contentEquals(Payload other){ return other == this; }
        @Override public float buildTime(){ return 1f; }
        @Override public ItemStack[] requirements(){ return ItemStack.empty; }
        @Override public void write(arc.util.io.Writes write){}
        @Override public TextureRegion icon(){ return null; }
        @Override public mindustry.ctype.UnlockableContent content(){ return null; }
    }

    /** Draws where its unit is, and leaves colors behind. */
    static class ProbeAbility extends Ability{
        @Override public void draw(Unit unit){
            Draw.rect("beam", unit.x, unit.y);
            Draw.color(0.2f, 0.4f, 0.6f, 0.8f);
            Draw.mixcol(Color.red, 0.5f);
        }
    }

    static String name(TextureRegion region){
        return region instanceof TextureAtlas.AtlasRegion a ? quote(a.name) : "null";
    }

    static String names(TextureRegion[] regions){
        StringJoiner all = new StringJoiner(",", "[", "]");
        if(regions != null) for(TextureRegion region : regions) all.add(name(region));
        return all.toString();
    }

    static String loaded(UnitType t){
        StringJoiner treads = new StringJoiner(",", "[", "]");
        if(t.treadRegions != null) for(TextureRegion[] frames : t.treadRegions) treads.add(names(frames));
        Seq<TextureRegion> outlines = new Seq<>();
        t.getRegionsToOutline(outlines);
        TextureRegion[] one = {t.region, t.previewRegion, t.legRegion, t.jointRegion, t.baseJointRegion, t.footRegion, t.treadRegion, t.itemCircleRegion,
            t.legBaseRegion, t.baseRegion, t.cellRegion, t.mineLaserRegion, t.mineLaserEndRegion, t.softShadowRegion, t.outlineRegion, t.shadowRegion};
        return "{\"regions\": " + names(one) + ", \"wrecks\": " + names(t.wreckRegions) + ", \"segments\": " + names(t.segmentRegions) + ", \"segmentOutlines\": "
            + names(t.segmentOutlineRegions) + ", \"segmentCells\": " + names(t.segmentCellRegions) + ", \"treads\": " + treads + ", \"outlines\": "
            + names(outlines.toArray(TextureRegion.class)) + ", \"clipSize\": " + bits(t.clipSize) + "}";
    }

    static String bodies() throws Exception{
        Rand rand = new Rand(seed + 6);
        // A type without an icon of its own asks for the region of no name, which the weapons of no name were given.
        ((ObjectMap<String, ?>)field(TextureAtlas.class, "regionmap").get(atlas)).remove("");
        atlas.made.removeIf(region -> region.startsWith("[\"\","));
        StringJoiner maps = new StringJoiner(", ", "{", "}");
        for(Block b : new Block[]{Blocks.water, Blocks.deepwater, Blocks.tar, Blocks.slag, Blocks.sand, Blocks.stone, Blocks.grass, Blocks.space}){
            b.mapColor.set(rand.random(0.1f, 0.6f), rand.random(0.1f, 0.6f), rand.random(0.1f, 0.9f), 1f);
            maps.add(quote(b.name) + ": " + value(b.mapColor));
        }
        Item[] items = {Items.copper, Items.lead, Items.titanium};
        StringJoiner icons = new StringJoiner(", ", "[", "]");
        for(Item item : items){
            item.fullIcon = Core.atlas.find("item-" + item.name);
            icons.add(quote(item.name));
        }
        Vars.player = Player.create();
        Time.delta = 1f;
        // As Renderer sets it from the atlas, for sprites of four pixels to a unit.
        Draw.scl = 0.25f;

        List<String> types = new ArrayList<>(), cases = new ArrayList<>();
        for(UnitType type : Vars.content.units()){
            atlas.refuse = true;
            type.loadIcon();
            type.load();
            atlas.refuse = false;
            types.add("{\"type\": " + quote(type.name) + ", \"loaded\": " + loaded(type) + "}");

            for(int own = 0; own < 5; own++){
                // As the type is, then with fields of its own.
                Note tn = new Note();
                Map<String, Object> was = new LinkedHashMap<>();
                if(own >= 2){
                    Object[] fields = {
                        "drawBody", rand.random(3) != 0, "drawCell", rand.random(3) != 0, "drawItems", rand.random(3) != 0, "drawShields", rand.random(3) != 0,
                        "drawSoftShadow", rand.random(3) != 0, "useEngineElevation", rand.random(1) == 0, "naval", rand.random(3) == 0, "flying", rand.random(1) == 0,
                        "healFlash", rand.random(1) == 0, "legBaseUnder", rand.random(1) == 0, "segmentLayerOrder", rand.random(1) == 0,
                        "engineLayer", rand.random(1) == 0 ? -1f : rand.random(1) == 0 ? 0.5f : rand.random(1f, 100f), "engineSize", rand.random(1f, 6f), "trailLength", rand.random(1) == 0 ? 0 : rand.random(1) * 5 + 1,
                        "trailScl", rand.random(0.5f, 2f), "lightRadius", rand.random(1) == 0 ? -1f : rand.random(1) == 0 ? 0.75f : rand.random(10f, 90f), "lightOpacity", rand.random(1f),
                        "lightColor", color(rand), "shadowElevation", rand.random(1) == 0 ? -1f : rand.random(1f), "shadowElevationScl", rand.random(0.5f, 2f),
                        "softShadowScl", rand.random(0.5f, 2f), "itemOffsetY", rand.random(9f), "mechSideSway", rand.random(2f), "mechFrontSway", rand.random(2f),
                        "mechStride", rand.random(2f, 20f), "mechLegColor", color(rand), "legExtension", rand.range(9f), "legBaseOffset", rand.random(9f),
                        "groundLayer", rand.random(20f, 90f), "flyingLayer", rand.random(91f, 140f), "hitSize", rand.random(4f, 60f),
                        "segmentMag", rand.random(4f), "segmentScl", rand.random(1f, 9f), "segmentPhase", rand.random(9f), "engineColorInner", color(rand)};
                    for(int i = 0; i < fields.length; i += 2){
                        Object old = field(type.getClass(), (String)fields[i]).get(type);
                        was.put((String)fields[i], old instanceof Color c ? c.cpy() : old);
                        tn.set(type, (String)fields[i], fields[i + 1]);
                    }
                    for(String nullable : new String[]{"engineColor", "trailColor", "shieldColor"}){
                        was.put(nullable, field(type.getClass(), nullable).get(type));
                        tn.set(type, nullable, rand.random(1) == 0 ? null : color(rand));
                    }
                }
                cases.add("{" + body(rand, type, tn, items, cases.size()) + "}");
                for(var entry : was.entrySet()) field(type.getClass(), entry.getKey()).set(type, entry.getValue());
            }
        }
        return "{\"mapColors\": " + maps + ",\n\"floors\": " + floors + ",\n\"items\": " + icons + ",\n\"types\": [\n" + String.join(",\n", types)
            + "\n],\n\"cases\": [\n" + String.join(",\n", cases) + "\n]";
    }

    static String body(Rand rand, UnitType type, Note tn, Item[] items, int count) throws Exception{
        Note un = new Note();
        Unit u = type.create(Team.baseTeams[rand.random(1, 3)]);
        un.text.add("\"team\": " + u.team.id);
        un.set(u, "added", rand.random(3) != 0);
        un.set(u, "x", rand.random(-20f, WORLD * 8f + 20f));
        un.set(u, "y", rand.random(-20f, WORLD * 8f + 20f));
        un.set(u, "rotation", rand.random(-30f, 400f));
        un.set(u, "elevation", rand.random(2) == 0 ? 0f : rand.random(2) == 0 ? 1f : rand.random(1f));
        un.set(u, "dead", rand.random(5) == 0);
        un.set(u, "health", u.maxHealth * rand.random(-0.1f, 1.2f));
        un.set(u, "hitTime", rand.random(1) == 0 ? 0f : rand.random(1f));
        un.set(u, "healTime", rand.random(1) == 0 ? 0f : rand.random(1.5f));
        un.set(u, "drownTime", rand.random(2) == 0 ? rand.random(1f) : 0f);
        un.set(u, "shieldAlpha", rand.random(1) == 0 ? 0f : rand.random(1f));
        un.set(u, "shadowAlpha", rand.random(2) == 0 ? -1f : rand.random(1f));
        un.set(u, "itemTime", rand.random(2) == 0 ? rand.random(0.02f) : rand.random(1f));
        if(rand.random(1) == 0){
            Block[] drowned = {Blocks.water, Blocks.tar, Blocks.deepwater};
            u.lastDrownFloor = (Floor)drowned[rand.random(2)];
            un.text.add("\"lastDrownFloor\": " + quote(u.lastDrownFloor.name));
        }
        Item item = items[rand.random(items.length - 1)];
        u.stack.set(item, rand.random(3));
        un.text.add("\"stack\": [" + quote(item.name) + "," + u.stack.amount + "]");
        if(rand.random(2) == 0){
            u.mineTile = Vars.world.tile(rand.random(WORLD - 1), rand.random(WORLD - 1));
            un.text.add("\"mineTile\": [" + u.mineTile.x + "," + u.mineTile.y + "]");
        }
        if(u instanceof Mechc){
            un.set(u, "baseRotation", rand.random(360f));
            un.set(u, "walkTime", rand.random(200f));
        }
        if(u instanceof Tankc) un.set(u, "treadTime", rand.random(200f));
        if(u instanceof Crawlc){
            un.set(u, "segmentRot", rand.random(360f));
            un.set(u, "crawlTime", rand.random(200f));
        }
        if(u instanceof TimedKillc){
            un.set(u, "time", rand.random(50f));
            un.set(u, "lifetime", rand.random(51f, 100f));
        }
        if(u instanceof Legsc l){
            un.set(u, "baseRotation", rand.random(360f));
            Leg[] legs = new Leg[type.legCount];
            StringJoiner all = new StringJoiner(",", "[", "]");
            for(int i = 0; i < legs.length; i++){
                Leg leg = legs[i] = new Leg();
                leg.joint.set(u.x + rand.range(20f), u.y + rand.range(20f));
                leg.base.set(u.x + rand.range(40f), u.y + rand.range(40f));
                leg.moving = rand.random(1) == 0;
                leg.stage = rand.random(1f);
                all.add("[" + bits(leg.joint.x) + "," + bits(leg.joint.y) + "," + bits(leg.base.x) + "," + bits(leg.base.y) + "," + leg.moving + "," + bits(leg.stage) + "]");
            }
            l.legs(legs);
            un.text.add("\"legs\": " + all);
        }
        if(u instanceof Payloadc p && rand.random(2) != 0){
            p.payloads().add(new ProbePayload());
            un.text.add("\"payload\": true");
        }
        if(rand.random(2) != 0){
            u.trail = new Trail(6);
            StringJoiner all = new StringJoiner(",", "[", "]");
            for(int i = rand.random(2, 7); i > 0; i--){
                float x = u.x + rand.range(20f), y = u.y + rand.range(20f), w = rand.random(1f);
                u.trail.update(x, y, w);
                all.add("[" + bits(x) + "," + bits(y) + "," + bits(w) + "]");
            }
            un.text.add("\"trail\": " + all);
        }
        // A part whose weapon has no mount is drawn as one at rest.
        if(!type.parts.isEmpty() && rand.random(2) == 0) u.mounts = new WeaponMount[0];
        StringJoiner mounts = new StringJoiner(",", "[", "]");
        for(WeaponMount m : u.mounts){
            Note mn = new Note();
            mn.set(m, "rotation", rand.range(180f));
            mn.set(m, "recoil", rand.random(1f));
            mn.set(m, "reload", rand.random(m.weapon.reload));
            mn.set(m, "smoothReload", rand.random(1f));
            mn.set(m, "heat", rand.random(2) == 0 ? 0f : rand.random(1f));
            mn.set(m, "warmup", rand.random(1f));
            mn.set(m, "charge", rand.random(1f));
            mounts.add(mn.toString());
        }
        un.text.add("\"mounts\": " + mounts);
        u.abilities = new Ability[]{new ProbeAbility(), new ProbeAbility()};

        Vars.state.rules.unitLight = rand.random(3) != 0;
        boolean light = Vars.state.rules.unitLight;
        String head = start(rand, 9000 + count);
        Draw.xscl = rand.random(3) == 0 ? 1.5f : 1f;
        float xscl = Draw.xscl;
        type.draw(u);
        String draws = take();
        type.drawSoftShadow(u, 0.5f);
        type.drawSoftShadow(u.x + 1f, u.y + 2f, u.rotation + 3f, 0.25f);
        return "\"type\": " + quote(type.name) + ", " + head + ", \"xscl\": " + bits(xscl) + ", \"light\": " + light + ", \"fields\": " + tn + ", \"unit\": " + un
            + ", \"after\": [" + bits(u.shadowAlpha) + "," + bits(u.x) + "," + bits(u.y) + "], \"draws\": " + draws + ", \"shadows\": " + take();
    }

    // What a shader draws: an armor plate's shine, and a unit that another is making.

    /** A shader without a program, which a headless game can't compile. */
    static Object unmade(Class<?> type) throws Exception{
        Field unsafe = Class.forName("sun.misc.Unsafe").getDeclaredField("theUnsafe");
        unsafe.setAccessible(true);
        return unsafe.get(null).getClass().getMethod("allocateInstance", Class.class).invoke(unsafe.get(null), type);
    }

    static String shaders() throws Exception{
        Shaders.armor = (Shaders.UnitArmorShader)unmade(Shaders.UnitArmorShader.class);
        Shaders.build = (Shaders.UnitBuildShader)unmade(Shaders.UnitBuildShader.class);
        Shaders.build.color = new Color();
        Draw.scl = 0.25f;
        Rand rand = new Rand(seed + 7);
        List<String> cases = new ArrayList<>();
        Seq<String> shades = ((Recorder)Core.batch).shades;
        for(int i = 0; i < 60; i++){
            Note n = new Note();
            Ability a;
            UnitType made = i % 4 == 1 ? UnitTypes.dagger : UnitTypes.flare;
            boolean capped = false;
            if(i % 2 == 0){
                ArmorPlateAbility plate = new ArmorPlateAbility();
                a = plate;
                n.set(a, "drawShine", rand.random(7) != 0);
                n.set(a, "drawPlate", rand.random(2) != 0);
                n.set(a, "z", rand.random(1) == 0 ? -1f : rand.random(0.2f, 150f));
                n.set(a, "warmup", rand.random(5) == 0 ? rand.random(0.002f) : rand.random(1f));
                n.set(a, "shineSpeed", rand.random(0.1f, 4f));
                if(rand.random(1) == 0) n.set(a, "color", color(rand));
                n.set(a, "plateSuffix", rand.random(1) == 0 ? "-armor" : "-plate");
                n.set(a, "shineSuffix", rand.random(1) == 0 ? "-shine" : "-gleam");
            }else{
                a = new UnitSpawnAbility(made, 1f, 0f, 0f);
                n.set(a, "spawnTime", rand.random(20f, 900f));
                n.set(a, "spawnX", rand.range(30f));
                n.set(a, "spawnY", rand.range(30f));
                n.set(a, "timer", rand.random(900f));
                capped = rand.random(4) == 0;
                made.useUnitCap = capped;
                made.fullIcon = Core.atlas.find(made.name + "-full");
            }
            shades.clear();
            String text = ability(rand, i % 2 == 0 ? "ArmorPlate" : "UnitSpawn", a, n, i % 4 < 2 ? UnitTypes.quasar : UnitTypes.scepter, 12000 + i, -1f);
            cases.add(text.substring(0, text.length() - 1) + ", \"made\": " + quote(made.name) + ", \"capped\": " + capped + ", \"shades\": [" + shades.toString(", ") + "]}");
            made.useUnitCap = true;
        }
        return String.join(",\n", cases);
    }

    // The images a type packs.

    /** VectorsView's: blocks of noise, clear or opaque. */
    static Pixmap image(int width, int height, String name){
        int seed = 0;
        for(int i = 0; i < name.length(); i++) seed = (seed * 31 + name.charAt(i)) % 9973;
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

    static String result(Pixmap pixmap){
        java.util.zip.CRC32 crc = new java.util.zip.CRC32();
        for(int i = 0; i < pixmap.width * pixmap.height * 4; i++) crc.update(pixmap.pixels.get(i));
        return pixmap.width + ", " + pixmap.height + ", " + crc.getValue();
    }

    /** The game's sprites. bare is without the outlines and leg bases it has already. */
    static final class Sprites extends TextureAtlas{
        boolean bare;

        @Override public boolean has(String name){
            return !(bare && (name.endsWith("-outline") || name.endsWith("-leg-base"))) && super.has(name);
        }
    }

    static String icons() throws Exception{
        java.io.File folder = new java.io.File("").getAbsoluteFile();
        while(!new java.io.File(folder, "data/upstream/sprites.json").exists()) folder = folder.getParentFile();
        Sprites sprites = new Sprites();
        Core.atlas = sprites;
        for(arc.util.serialization.JsonValue s : new arc.util.serialization.JsonReader().parse(new Fi(new java.io.File(folder, "data/upstream/sprites.json")))){
            String name = s.getString(0);
            int width = s.getInt(2), height = s.getInt(3);
            arc.util.serialization.JsonValue crop = s.size > 4 ? s.get(4) : null;
            sprites.addRegion(name, new Tex(name, width, height), crop == null ? 0 : crop.getInt(0), crop == null ? 0 : crop.getInt(1), crop == null ? width : crop.getInt(2), crop == null ? height : crop.getInt(3));
        }
        sprites.setErrorRegion("error");
        ObjectMap<String, Pixmap> images = new ObjectMap<>();
        for(TextureAtlas.AtlasRegion region : sprites.getRegions()){
            Texture t = region.texture;
            region.pixmapRegion = new PixmapRegion(images.get(t.toString(), () -> image(t.width, t.height, t.toString())), region.getX(), region.getY(), region.width, region.height);
        }

        Rand rand = new Rand(seed + 8);
        List<String> cases = new ArrayList<>();
        for(UnitType type : Vars.content.units()){
            type.loadIcon();
            type.load();
            // As it is, then with fields of its own.
            for(int own = 0; own < 3; own++){
                Note n = new Note();
                StringJoiner tops = new StringJoiner(", ", "[", "]");
                String mod = null;
                sprites.bare = own == 1;
                if(own > 0){
                    n.set(type, "outlines", rand.random(5) != 0);
                    n.set(type, "alwaysCreateOutline", rand.random(1) == 0);
                    n.set(type, "outlineColor", color(rand));
                    n.set(type, "outlineRadius", rand.random(1, 4));
                    n.set(type, "treadFrames", rand.random(1, 6));
                    n.set(type, "treadPullOffset", rand.random(-60, 60));
                    n.set(type, "segments", type.segmentRegions == null ? 0 : rand.random(0, type.segmentRegions.length));
                    for(Weapon w : type.weapons){
                        w.top = rand.random(1) == 0;
                        tops.add(w.top + "");
                    }
                    if(rand.random(2) == 0){
                        mod = type.weapons.any() && rand.random(3) != 0 ? type.weapons.random(rand).name : "zz";
                        mod = mod.substring(0, Math.min(mod.length(), 5));
                        Mods.LoadedMod loaded = (Mods.LoadedMod)unmade(Mods.LoadedMod.class);
                        field(Mods.LoadedMod.class, "name").set(loaded, mod);
                        type.minfo.mod = loaded;
                    }
                }
                StringJoiner added = new StringJoiner(", ", "[", "]");
                Set<String> names = new HashSet<>();
                MultiPacker packer = new MultiPacker(false){
                    @Override public boolean has(String name){ return names.contains(name); }

                    @Override public void add(PageType page, String name, PixmapRegion region, int[] splits, int[] pads){
                        names.add(name);
                        added.add("[\"" + page + "\", " + quote(name) + ", " + result(region.crop()) + "]");
                    }
                };
                type.createIcons(packer);
                type.minfo.mod = null;
                cases.add("{\"type\": " + quote(type.name) + ", \"bare\": " + sprites.bare + ", \"fields\": " + n + ", \"tops\": " + tops
                    + ", \"mod\": " + (mod == null ? "null" : quote(mod)) + ", \"icons\": " + added + "}");
            }
        }
        return String.join(",\n", cases);
    }
}
