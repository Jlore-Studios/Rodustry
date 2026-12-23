// Rodustry: original file (GPL-3.0).
// The mod lane's test vectors (docs/LANES.md), written to RODUSTRY_OUT/vectors/mod-<name>.json:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsMod.java
//
// mod-classes.json is what Java's reflection says of upstream's classes, for src/core/java/Class.luau: Arc's Json and
// Mindustry's ContentParser and DataPatcher read and write objects by it. `lune run tools/classes generate` turns it
// into src/core/java/ClassData.luau. One class a line, sorted by name:
//   "<Class.getName()>": {
//     "kind": "interface" | "enum" | "abstract" | "class",
//     "super": "<superclass>" (left out for java.lang.Object), "interfaces": [...] (left out when there are none),
//     "make": "0" if it has a no-argument constructor, "s" if one that takes a String, "0s" for both,
//     "nopatch": true if the class is @NoPatch,
//     "constants": [an enum's constants, in order],
//     "fields": [[name, type, element type or null, key type or null, flags], ...]: what Json.getFields keeps of the
//       fields the class itself declares (not static, not transient, not synthetic), in declaration order, with the
//       types Json.FieldMetadata finds. The flags: n @Nullable, p @NoPatch, d @Deprecated, f final, and for a field that
//       isn't public v private, o protected or k package-private.
//     "statics": [[name, type], ...]: its public static fields, for the classes content names them on (STATICS) }
// A type is Class.getName()'s text: "float", "[Lmindustry.type.ItemStack;".
//
// mod-json.json is Arc's Json on the sample classes below, for tests/core/arc/util/serialization/JsonFields.spec.luau:
//   "classes": each sample class as mod-classes.json describes one, "defaults": its new instance's fields, all written,
//   "cases": [[settings, type, element type or null, JSON text, results], ...], where the text is read as the type, and
//     what comes of it is written with the settings and the type known, or an error is described: "!" and each
//     throwable's toString() down its causes, joined by " <- ". The settings: f writes every field (usePrototypes off),
//     u errors on unknown fields, e writes enums by toString, t writes no classes, k writes with no known type,
//   "fields": readField, writeField and copyFields,
//   "exceptions": SerializationException's messages.
//
// mod-assets.json is the mod/data assets, their cache and Arc's PropertiesUtils, for tests/core/mod/DataAssets.spec.luau:
//   "classMap": [[name, class name], ...], ClassMap's, in order,
//   "whitespace": the chars Character.isWhitespace takes,
//   "hashes": [[text, encodeHash of its sha256], ...],
//   "load": [[text, [[key, value], ...] sorted by key, or an error's toString()], ...],
//   "store": [[comment or null, escapeUnicode, [key, value], text], ...], one pair at a time,
//   "assets": what each kind says of itself and writes to a stream (hex), and "sorted", the order they sort in.
//
// mod-patches.json is DataPatcher's work, for tests/core/mod/DataPatcher.spec.luau. Each case is applied to the base
// game, after init, and unapplied:
//   "watch": the content whose fields are read, "assets": the packs' own content and the patches, each with its warnings
//   and whether it failed (a failed assignment's text is its first line: the rest is the stack trace), "log": the
//   warnings logged, "left": the names of the patches still in the list, "added": what the patcher says it added,
//   "sizes": how many more of each type of content there are, "attributes": the attributes added,
//   "vars": the logic variables of the added content, "varsAfter": those left when unapplied, "errored": the content that
//   failed once it was made,
//   "changed": the fields of each watched content that differ from before (of a new bullet, from a new one's), "after": those that still do when unapplied.
//
// mod-editor.json is DataPatcher.fixContentArrays with the map editor open, for the same spec. Each case is a map of
//   8 by 8 tiles on content that is then replaced by "after" ([type, name, text], ...): "tiles" holds each one's floor,
//   overlay and block, and "then" what they are once it is done ("!" before a name: content that is gone, "?": not the
//   content now of that name), its building's block, and how long its items and liquids are, and what is in them.
// mod-manager.json is a DataManager through a run of steps, for tests/core/mod/DataManager.spec.luau: after each, every
// asset's path in order, the external ones, the missing ones, copper's hardness, and whether copper is patched.
package rodustry;

import arc.graphics.*;
import arc.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.part.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.mod.*;
import mindustry.mod.data.*;
import mindustry.world.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsMod{
    /** The packages whose classes are written; the classes their fields and superclasses name are too. */
    static final String[] PACKAGES = {"mindustry.ai", "mindustry.ctype", "mindustry.entities", "mindustry.game",
        "mindustry.logic", "mindustry.maps", "mindustry.mod", "mindustry.net", "mindustry.type", "mindustry.world"};

    /** The classes content names a public static field of (ContentParser.field), and Env, whose bits it names. */
    static final Class<?>[] STATICS = {Fx.class, Bullets.class, UnitSorts.class, Interp.class, Blending.class,
        CacheLayer.class, BuildVisibility.class, Loadouts.class, DrawPart.PartProgress.class, Env.class,
        Sounds.class, Musics.class};

    /** Other classes ContentParser names, outside PACKAGES. */
    static final Class<?>[] NAMED = {Blocks.class, Planets.class, TechTree.class, mindustry.io.JsonIO.class, Shaders.class,
        mindustry.graphics.g3d.ShaderSphereMesh.class, mindustry.graphics.g3d.NoiseMesh.class, mindustry.graphics.g3d.SunMesh.class,
        mindustry.graphics.g3d.HexSkyMesh.class, mindustry.graphics.g3d.MultiMesh.class, mindustry.graphics.g3d.MatMesh.class,
        UnitEntity.class, MechUnit.class, LegsUnit.class, UnitWaterMove.class, PayloadUnit.class, TimedKillUnit.class, TankUnit.class,
        ElevationMoveUnit.class, BuildingTetherPayloadUnit.class, CrawlUnit.class};

    static java.nio.file.Path dir;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);

        game();
        save("classes", classes());
        save("json", json());
        save("assets", assets());
        save("locales", locales());
    }

    static void save(String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve("mod-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static String quote(String s){
        if(s == null) return "null";
        StringBuilder b = new StringBuilder("\"");
        for(int i = 0; i < s.length(); i++){
            char ch = s.charAt(i);
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static String list(Collection<String> items){
        return "[" + String.join(", ", items) + "]";
    }

    // Classes ------------------------------------------------------------------------------------------------------

    /** Every named class of PACKAGES in Mindustry's own jar or class folder, without running static initializers. */
    static List<Class<?>> packageClasses() throws Exception{
        java.net.URI source = Vars.class.getProtectionDomain().getCodeSource().getLocation().toURI();
        java.nio.file.Path path = Paths.get(source);
        List<String> names = new ArrayList<>();
        FileSystem zip = java.nio.file.Files.isDirectory(path) ? null : FileSystems.newFileSystem(path);
        java.nio.file.Path root = zip == null ? path : zip.getPath("/");
        try(var walk = java.nio.file.Files.walk(root)){
            walk.forEach(p -> {
                String s = root.relativize(p).toString().replace('\\', '/');
                if(s.endsWith(".class")) names.add(s.substring(0, s.length() - 6).replace('/', '.'));
            });
        }
        if(zip != null) zip.close();
        List<Class<?>> result = new ArrayList<>();
        for(String name : names){
            for(String pack : PACKAGES){
                if(name.startsWith(pack + ".")){
                    Class<?> c = Class.forName(name, false, VectorsMod.class.getClassLoader());
                    //the events are never read from JSON
                    if(c.getEnclosingClass() == EventType.class) break;
                    if(!c.isAnonymousClass() && !c.isLocalClass() && !c.isSynthetic()) result.add(c);
                    break;
                }
            }
        }
        return result;
    }

    static boolean written(Class<?> c){
        String n = c.getName();
        return n.startsWith("mindustry.") || n.startsWith("arc.");
    }

    static void visit(Class<?> c, TreeMap<String, Class<?>> all){
        while(c != null && c.isArray()) c = c.getComponentType();
        if(c == null || !written(c) || all.containsKey(c.getName())) return;
        all.put(c.getName(), c);
        visit(c.getSuperclass(), all);
        for(Class<?> i : c.getInterfaces()) visit(i, all);
        if(opaque(c)) return;
        for(Field f : c.getDeclaredFields()){
            if(!kept(f)) continue;
            Json.FieldMetadata meta = new Json.FieldMetadata(f);
            visit(f.getType(), all);
            visit(meta.elementType, all);
            visit(meta.keyType, all);
        }
    }

    /** What Json.getFields keeps. */
    static boolean kept(Field f){
        return !Modifier.isTransient(f.getModifiers()) && !Modifier.isStatic(f.getModifiers()) && !f.isSynthetic();
    }

    /** A class no content or save reads or writes by its fields: its fields are left out ("opaque": true). */
    static boolean opaque(Class<?> c){
        String n = c.getName();
        return n.startsWith("mindustry.gen.") || n.startsWith("mindustry.ui.") || n.startsWith("arc.scene.")
            || n.startsWith("mindustry.editor.") || n.startsWith("arc.audio.") || n.startsWith("arc.assets.")
            || (n.startsWith("arc.graphics.") && c != Color.class) || (n.startsWith("mindustry.graphics.") && c != mindustry.graphics.g3d.PlanetParams.class)
            || n.startsWith("mindustry.input.") || (n.startsWith("mindustry.net.") && c != mindustry.net.Administration.PlayerInfo.class) || n.startsWith("arc.net.")
            || n.startsWith("arc.files.") || Building.class.isAssignableFrom(c);
    }

    static TreeMap<String, Class<?>> allClasses() throws Exception{
        TreeMap<String, Class<?>> all = new TreeMap<>();
        for(Class<?> c : packageClasses()) visit(c, all);
        for(Class<?> c : ClassMap.classes.values()) visit(c, all);
        for(Class<?> c : STATICS) visit(c, all);
        for(Class<?> c : NAMED) visit(c, all);
        visit(Color.class, all);
        return all;
    }

    static String classes() throws Exception{
        TreeMap<String, Class<?>> all = allClasses();

        StringJoiner lines = new StringJoiner(",\n", "{\n", "\n}\n");
        for(Class<?> c : all.values()) lines.add(quote(c.getName()) + ": " + describe(c));
        return lines.toString();
    }

    // Null fields --------------------------------------------------------------------------------------------------

    /** The packages whose classes content is made of. */
    static final String[] MADE = {"mindustry.ai", "mindustry.entities", "mindustry.game", "mindustry.mod", "mindustry.type", "mindustry.world"};

    /** The fields that aren't @Nullable and that a new instance has null, by class. */
    static final Map<Class<?>, String> NULLS = new HashMap<>();

    /** A class's constructor of no arguments, or else of a name, or null. Java lists a class's constructors in no set order. */
    static Constructor<?> maker(Class<?> c){
        Constructor<?> named = null;
        for(Constructor<?> k : c.getDeclaredConstructors()){
            if(k.getParameterCount() == 0) return k;
            if(k.getParameterCount() == 1 && k.getParameterTypes()[0] == String.class) named = k;
        }
        return named;
    }

    /** A new instance of a class by its constructor of no arguments or of a name. Null if it has neither, or it throws: then no pack can make one. */
    static Object made(Class<?> c){
        if(c.isInterface() || c.isEnum() || Modifier.isAbstract(c.getModifiers()) || opaque(c) || Throwable.class.isAssignableFrom(c)) return null;
        Constructor<?> k = maker(c);
        if(k == null) return null;
        try{
            k.setAccessible(true);
            return k.getParameterCount() == 1 ? k.newInstance("made") : k.newInstance();
        }catch(ReflectiveOperationException t){
            System.out.println("VectorsMod: can't make " + c.getName() + ": " + t.getCause());
            return null;
        }
    }

    /** Finds NULLS, each instance made with a copy of the base content, then writes mod-parser.json: in a headless game with the base content made. */
    static void game() throws Throwable{
        boolean[] done = {false};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new arc.files.Fi(java.nio.file.Files.createTempDirectory("rodustry-mod").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new mindustry.core.FileTree();
                    Vars.init();
                    Vars.world = new mindustry.core.World();
                    Vars.content.createBaseContent();
                    mindustry.core.ContentLoader base = Vars.content;
                    for(Class<?> c : allClasses().values()){
                        if(Arrays.stream(MADE).noneMatch(p -> c.getName().startsWith(p + "."))) continue;
                        Vars.content = base.copy();
                        Object made = made(c);
                        if(made != null) findNulls(made);
                    }
                    Vars.content = base;
                    I18NBundle bundle = Core.bundle;
                    Core.bundle = I18NBundle.createEmptyBundle();
                    Attribute[] attributes = Attribute.all;
                    ObjectMap<String, Attribute> attributeMap = Attribute.map.copy();
                    save("parser", packs());
                    save("progress", progress());
                    // The packs changed the base game.
                    Attribute.all = attributes;
                    Attribute.map = attributeMap;
                    Core.bundle = I18NBundle.createEmptyBundle();
                    TechTree.all.clear();
                    TechTree.roots.clear();
                    Vars.content = new mindustry.core.ContentLoader();
                    Vars.content.createBaseContent();
                    Vars.content.init();
                    Vars.state.rules.planet = Planets.serpulo;
                    save("patches", patches());
                    save("editor", editor());
                    save("manager", manager());
                    Core.bundle = bundle;
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
    }

    static void findNulls(Object made) throws Exception{
        List<String> nulls = new ArrayList<>();
        for(Json.FieldMetadata meta : new Json().getFields(made.getClass()).values().toSeq()){
            Field f = meta.field;
            if(f.getType().isPrimitive() || f.isAnnotationPresent(Nullable.class) || f.get(made) != null) continue;
            Class<?> element = f.getType();
            while(element.isArray()) element = element.getComponentType();
            //the parser lets a region be null
            if(element != arc.graphics.g2d.TextureRegion.class) nulls.add(quote(f.getName()));
        }
        if(!nulls.isEmpty()) NULLS.put(made.getClass(), list(nulls));
    }

    static String describe(Class<?> c){
        List<String> parts = new ArrayList<>();
        int mod = c.getModifiers();
        parts.add("\"kind\": " + quote(c.isInterface() ? "interface" : c.isEnum() ? "enum" : Modifier.isAbstract(mod) ? "abstract" : "class"));
        if(c.getSuperclass() != null && c.getSuperclass() != Object.class) parts.add("\"super\": " + quote(c.getSuperclass().getName()));
        if(c.getInterfaces().length > 0){
            List<String> names = new ArrayList<>();
            for(Class<?> i : c.getInterfaces()) names.add(quote(i.getName()));
            parts.add("\"interfaces\": " + list(names));
        }
        String make = "";
        for(Constructor<?> k : c.getDeclaredConstructors()){
            if(k.getParameterCount() == 0) make = "0" + make;
            else if(k.getParameterCount() == 1 && k.getParameterTypes()[0] == String.class) make += "s";
        }
        if(!make.isEmpty()) parts.add("\"make\": " + quote(make));
        if(c.isAnnotationPresent(NoPatch.class)) parts.add("\"nopatch\": true");
        if(c.isEnum()){
            List<String> names = new ArrayList<>();
            for(Field f : c.getDeclaredFields()) if(f.isEnumConstant()) names.add(quote(f.getName()));
            parts.add("\"constants\": " + list(names));
        }
        if(NULLS.containsKey(c)) parts.add("\"nulls\": " + NULLS.get(c));
        if(opaque(c)){
            parts.add("\"opaque\": true");
        }else{
            List<String> fields = new ArrayList<>();
            for(Field f : c.getDeclaredFields()){
                if(!kept(f)) continue;
                Json.FieldMetadata meta = new Json.FieldMetadata(f);
                String flags = "";
                if(f.isAnnotationPresent(Nullable.class)) flags += "n";
                if(f.isAnnotationPresent(NoPatch.class)) flags += "p";
                if(f.isAnnotationPresent(Deprecated.class)) flags += "d";
                int fm = f.getModifiers();
                if(Modifier.isFinal(fm)) flags += "f";
                if(!Modifier.isPublic(fm)) flags += Modifier.isPrivate(fm) ? "v" : Modifier.isProtected(fm) ? "o" : "k";
                fields.add("[" + quote(f.getName()) + ", " + quote(f.getType().getName()) + ", "
                    + (meta.elementType == null ? "null" : quote(meta.elementType.getName())) + ", "
                    + (meta.keyType == null ? "null" : quote(meta.keyType.getName())) + ", " + quote(flags) + "]");
            }
            if(!fields.isEmpty()) parts.add("\"fields\": " + list(fields));
        }
        if(Arrays.asList(STATICS).contains(c)){
            List<String> statics = new ArrayList<>();
            for(Field f : c.getFields()){
                if(Modifier.isStatic(f.getModifiers())) statics.add("[" + quote(f.getName()) + ", " + quote(f.getType().getName()) + "]");
            }
            parts.add("\"statics\": " + list(statics));
        }
        return "{" + String.join(", ", parts) + "}";
    }

    // The content parser --------------------------------------------------------------------------------------------

    /** A case's name, its options ("p": no patching, "c": no class resolution, then the other content to look at), then its files: a type, a name and a text each. They run in order, with a new parser and a copy of the base content. */
    static final String[][] PACKS = {
        {"item", "", "item", "tin", "{color: 'aabbcc', flammability: 0.25, hardness: 3, buildable: false, name: 'Tin', description: 'A metal.', cost: 1.5}",
            "item", "rust", "# a comment\ncolor: ff00007f\nexplosiveness: 1\n"},
        {"unquoted", "", "status", "lines", "{\n  speedMultiplier: 0.5\n  effect: none\n  opposites: [\n    wet\n    freezing\n  ]\n}",
            "liquid", "one-line", "{effect: wet, coolant: false}", "block", "one-wall", "{type: Wall, health: 7}", "block", "bracket", "{type: Wall, requirements: [tin/2]}"},
        {"item warnings", "", "item", "odd", "{color: 112233, nope: 1, 'heal ingScaling': 2, 'healing Scaling': 0.5}",
            "item", "short", "{color: 12}"},
        {"item number", "", "item", "bad", "{flammability: 'abc'}", "item", "worse", "{hardness: {a: 1}}"},
        {"item null", "", "item", "colorless", "{color: null}"},
        {"item twice", "", "item", "same", "{cost: 2}", "item", "same", "{cost: 3}"},
        {"item patch", "", "item", "copper", "{hardness: 5, name: 'Kopper', description: 'Changed.'}"},
        {"item no patch", "p", "item", "copper", "{hardness: 6}", "item", "copper", "{hardness: 7}"},
        {"broken", "", "item", "broken", "{color: ", "item", "array", "[1, 2]", "item", "text", "'just text'"},
        {"no parser", "", "effect_UNUSED", "x", "{}", "bullet", "y", "{damage: 2}"},
        {"liquid", "", "liquid", "sludge", "{color: 'aa8800', viscosity: 0.8, temperature: 0.7, effect: 'wet', coolant: false}",
            "liquid", "cells", "{type: 'CellLiquid', color: '00ff00', colorFrom: '112233', spreadTarget: 'water', maxSpread: 0.5}",
            "liquid", "lost", "{effect: 'nothing'}"},
        {"status", "", "status", "sticky", "{speedMultiplier: 0.5, color: 'ffffff', opposites: ['wet'], affinities: ['burning', 'shocked'], transitionDamage: 14, effect: 'burning', permanent: true}",
            "status", "burning", "{damage: 0.5}"},
        {"weather", "", "weather", "mist", "{type: 'ParticleWeather', attrs: {water: 0.25, brandNew: 2}, status: 'wet', statusDuration: 60, duration: 100, useWindVector: true, color: '001122'}",
            "weather", "untyped", "{duration: 5}", "weather", "hail", "{type: 'Nonsense', duration: 5}",
            "weather", "attrs", "{type: 'ParticleWeather', attrs: 3}"},
        {"wall", "", "item", "tin", "{}", "block", "tin-wall", "{type: 'Wall', health: 800, size: 2, requirements: ['tin/10', {item: 'lead', amount: 5}], category: 'defense'}",
            "block", "hidden-wall", "{type: 'wall', buildVisibility: 'sandboxOnly', insulated: true, requirements: ['tin/2']}",
            "block", "full", "{type: 'mindustry.world.blocks.defense.Wall', health: 7}",
            "block", "plain", "{health: 9}", "block", "missing", "{type: 'Bogus', health: 9}"},
        {"no class resolution", "c", "block", "named", "{type: 'mindustry.world.blocks.defense.Wall', health: 7}",
            "block", "inner", "{type: 'Wall', drawer: {class: 'mindustry.world.draw.DrawRegion'}, bogus: {class: 'mindustry.type.Item'}}"},
        {"bad blocks", "", "block", "huge", "{type: 'Wall', size: 17}",
            "block", "short-stack", "{type: 'Wall', requirements: ['tin/']}", "block", "no-item", "{type: 'Wall', requirements: ['nothing/3']}",
            "block", "no-visibility", "{type: 'Wall', buildVisibility: 'nowhere'}", "block", "no-category", "{type: 'Wall', category: 'nowhere'}",
            "block", "abstract", "{type: 'ConsumeLiquidBase'}"},
        {"crafter", "", "block", "press", "{type: 'GenericCrafter', craftTime: 30, consumes: {item: 'coal', items: ['copper/2', 'lead/3'], power: 1.5, liquid: 'water/0.1'}, outputItem: 'graphite/2', craftEffect: 'pulverizeMedium', drawer: [{type: 'DrawDefault'}, 'DrawRegion', {type: 'DrawRegion', suffix: '-top'}], requirements: ['copper/75']}",
            "block", "press-2", "{type: 'GenericCrafter', consumes: {items: {items: ['copper/1'], booster: true, optional: true}, itemsBoost: ['lead/1'], liquids: ['water/0.5', {liquid: 'oil', amount: 0.25}], liquidsBoost: {liquids: ['cryofluid/1']}, coolant: {amount: 0.2}, power: {usage: 2, buffered: false}}, outputLiquid: 'slag/0.3'}",
            "block", "press-3", "{type: 'GenericCrafter', consumes: {items: 'copper/4', itemFlammable: {minFlammability: 0.4}, itemExplosive: {}, itemRadioactive: {}, itemCharged: {}, liquidFlammable: {}, itemExplode: {}, powerBuffered: 500}}"},
        {"consumes", "", "block", "consume-what", "{type: 'GenericCrafter', consumes: {nothing: 1}}",
            "block", "consume-none", "{type: 'GenericCrafter', consumes: {item: 'nothing'}}",
            "block", "consume-liquid", "{type: 'GenericCrafter', consumes: {liquid: {amount: 3}}}",
            "block", "graphite-press", "{consumes: {remove: 'items', item: 'sand'}}",
            "block", "silicon-smelter", "{consumes: {remove: ['power', 'bogus']}, craftTime: 20}",
            "block", "kiln", "{consumes: {remove: 'all'}}"},
        {"patched blocks", "", "block", "copper-wall", "{health: 10, name: 'Soft wall'}", "block", "lead-wall", "{type: 'Wall', health: 10}",
            "block", "titanium-wall", "{type: 'Wall', health: 10}"},
        {"turrets", "", "block", "gun", "{type: 'ItemTurret', range: 120, shootSound: 'shoot', unitSort: 'strongest', ammoTypes: {copper: {damage: 9, speed: 3, lifetime: 40, fragBullets: 2, fragBullet: {type: 'Bullet', damage: 2}, status: 'burning'}, graphite: {type: 'LaserBulletType', length: 50, colors: ['ff0000', '00ff00']}}, shoot: {type: 'ShootSpread', shots: 3, spread: 5}, drawer: {type: 'DrawTurret', parts: [{type: 'RegionPart', suffix: '-barrel', progress: 'warmup', moveY: -2, blending: 'additive'}]}}",
            "block", "beam", "{type: 'PowerTurret', shootType: {type: 'LightningBulletType', damage: 5, collidesAir: false}, shoot: {shots: 2}}",
            "block", "no-bullet", "{type: 'PowerTurret', range: 10}", "block", "null-bullet", "{type: 'PowerTurret', shootType: null}",
            "block", "many", "{type: 'PowerTurret', shootType: [{damage: 1}, {type: 'RailBulletType', length: 10}]}",
            "block", "named", "{type: 'PowerTurret', shootType: 'placeholder'}", "block", "misnamed", "{type: 'PowerTurret', shootType: 'nowhere'}"},
        {"status inline", "", "block", "sticker", "{type: 'PowerTurret', shootType: {damage: 1, status: {name: 'glued', speedMultiplier: 0.1}}}"},
        {"progress", "", "block", "ops", "{type: 'PowerTurret', shootType: {damage: 1}, drawer: {type: 'DrawTurret', parts: [{progress: 0.5}, {progress: {type: 'reload', op: 'inv'}}, {progress: {type: 'warmup', ops: [{op: 'delay', amount: 0.2}, {op: 'curve', interp: 'pow2In'}, {op: 'mul', other: 'heat'}, {op: 'add', amount: 0.1}]}, under: true}, {type: 'ShapePart', progress: {type: 'heat', op: 'sin', scl: 3, mag: 2}, sides: 4, color: 'aabbcc'}, {type: 'RegionPart', moves: [{progress: 'recoil', x: 1, y: 2}], children: [{type: 'FlarePart'}]}]}}",
            "block", "op-none", "{type: 'PowerTurret', shootType: {damage: 1}, drawer: {type: 'DrawTurret', parts: [{progress: {type: 'reload', op: 'nothing'}}]}}",
            "block", "op-untyped", "{type: 'PowerTurret', shootType: {damage: 1}, drawer: {type: 'DrawTurret', parts: [{progress: {op: 'inv'}}]}}",
            "block", "op-chain", "{type: 'PowerTurret', shootType: {damage: 1}, drawer: {type: 'DrawTurret', parts: [{progress: {type: 'reload', ops: 'inv'}}]}}",
            "block", "op-missing", "{type: 'PowerTurret', shootType: {damage: 1}, drawer: {type: 'DrawTurret', parts: [{progress: {type: 'reload', ops: [{amount: 1}]}}]}}",
            "block", "op-name", "{type: 'PowerTurret', shootType: {damage: 1}, drawer: {type: 'DrawTurret', parts: [{progress: 'nothing'}]}}"},
        {"environment", "", "block", "spacey", "{type: 'Wall', envEnabled: ['terrestrial', 'space'], envRequired: 4}", "block", "nowhere", "{type: 'Wall', envEnabled: ['nowhere']}",
            "block", "numbered", "{type: 'Wall', envEnabled: [1]}",
            "block", "pool", "{type: 'Floor', cacheLayer: 'water', attributes: {heat: 0.5}, isLiquid: true, liquidDrop: 'water', status: 'wet', blendGroup: 'stone'}",
            "block", "vent-press", "{type: 'AttributeCrafter', attribute: 'steam', baseEfficiency: 0.5}", "block", "odd-press", "{type: 'AttributeCrafter', attribute: 'freshAttribute'}"},
        {"maps", "", "item", "tin", "{}", "block", "duo", "{ammoTypes: {add: true, scrap: {damage: 3}}}", "block", "hail", "{ammoTypes: {scrap: {damage: 3}}}",
            "block", "cheap", "{type: 'Wall', researchCostMultipliers: {copper: 0.5, tin: 2}, databaseTabs: ['serpulo']}",
            "block", "untabbed", "{type: 'Wall', databaseTabs: ['nothing']}",
            "block", "tabbed", "{type: 'Wall', databaseTabs: ['serpulo', 'copper', 'duo']}"},
        {"driver", "", "block", "thrower", "{type: 'MassDriver', range: 100, bullet: {damage: 7}}"},
        {"assembler", "", "block", "maker", "{type: 'UnitAssembler', plans: [{unit: 'dagger', time: 60, requirements: ['flare/2', 'copper-wall/4', 'nothing/1']}]}",
            "block", "maker-2", "{type: 'UnitFactory', plans: [{unit: 'dagger', time: 60, requirements: ['silicon/2']}, {time: 5}]}"},
        {"unit", " block/air-factory block/additive-reconstructor", "unit", "moth", "{type: 'flying', health: 300, speed: 2.5, weapons: [{name: 'sting', reload: 10, x: 4, bullet: {damage: 5}}, {type: 'RepairBeamWeapon', bullet: {damage: 1}}], abilities: [{type: 'ForceFieldAbility', radius: 40, regen: 1, max: 100, cooldown: 60}], requirements: {block: 'air-factory', time: 300, requirements: ['silicon/10']}, defaultCommand: 'rebuild', immunities: ['burning'], outlineColor: '010203'}",
            "unit", "walker", "{type: 'mech', hitSize: 12, requirements: {block: 'additive-reconstructor', previous: 'moth'}, treadRects: [[1, 2, 3, 4]], targetFlags: ['generator', null], stances: ['stop']}",
            "unit", "plain", "{health: 5}"},
        {"units", "", "unit", "bad-type", "{type: 'swimming'}", "unit", "number-type", "{type: 3}",
            "unit", "bad-block", "{requirements: {block: 'copper-wall'}}", "unit", "bad-ability", "{abilities: [{type: 'Nonsense'}]}", "unit", "no-ability", "{abilities: [{radius: 2}]}",
            "unit", "bad-weapon", "{weapons: [{name: 'x', bullet: null}]}", "unit", "bad-command", "{defaultCommand: 3}", "unit", "no-command", "{defaultCommand: 'nothing'}",
            "unit", "templated", "{template: 'UnitType', health: 6}"},
        {"templates", "", "unit", "rocket", "{template: 'MissileUnitType', health: 6}", "unit", "plane", "{template: 'MissileUnitType', type: 'flying'}",
            "unit", "tank", "{template: 'TankUnitType', type: 'tank'}", "unit", "tankless", "{template: 'TankUnitType'}", "unit", "erekir", "{template: 'ErekirUnitType', type: 'mech'}",
            "unit", "neoplasm", "{template: 'NeoplasmUnitType'}", "unit", "wrong", "{template: 'Nonsense'}", "unit", "wrong-type", "{template: 'MissileUnitType', type: 3}"},
        {"nothing there", "", "block", "slash", "{type: 'Wall', requirements: ['/']}", "block", "slash-liquid", "{type: 'GenericCrafter', consumes: {liquid: '/'}}",
            "block", "slash-payload", "{type: 'UnitAssembler', plans: [{unit: 'dagger', time: 60, requirements: ['/']}]}",
            "block", "no-other", "{type: 'PowerTurret', shootType: {damage: 1}, drawer: {type: 'DrawTurret', parts: [{progress: {type: 'reload', op: 'add'}}]}}",
            "block", "no-amount", "{type: 'PowerTurret', shootType: {damage: 1}, drawer: {type: 'DrawTurret', parts: [{progress: {type: 'reload', op: 'delay'}}]}}"},
        {"unit patch", "", "unit", "dagger", "{health: 1, weapons: {add: [{name: 'extra', bullet: {damage: 5}}]}}", "unit", "flare", "{immunities: {add: ['burning']}, weapons: []}"},
        {"unit waves", "", "unit", "surfer", "{type: 'naval', waves: [{end: 10, unitScaling: 2, max: 5}, {begin: 12, effect: 'boss'}]}"},
        {"controllers", "", "unit", "brained", "{type: 'legs', controller: 'GroundAI'}", "unit", "minded", "{type: 'legs', aiController: 'SuicideAI', defaultController: 'BuilderAI'}",
            "unit", "mindless", "{type: 'legs', controller: 'NothingAI'}"},
        {"no effect", "", "block", "no-spark", "{type: 'Wall', destroyEffect: 'nothing'}"},
        {"effects", "", "block", "sparks", "{type: 'Wall', destroyEffect: {particles: 5, lifetime: 20, colorFrom: 'ff0000'}, breakEffect: ['none', {type: 'WaveEffect', sizeTo: 9}]}"},
        {"team", "", "team", "ours", "{team: 'sharded', alwaysUnlocked: true}", "team", "numbered", "{team: 9}", "team", "none", "{}", "team", "wrong", "{team: 'nobody'}",
            "team", "wrong-number", "{team: 256}", "team", "wrong-kind", "{team: true}"},
        {"sector", "", "sector", "spot", "{planet: 'serpulo', sector: 50, captureWave: 10, difficulty: 3}"},
        {"sectors", "", "sector", "nowhere", "{captureWave: 3}", "sector", "worded", "{sector: 'abc'}",
            "sector", "lost", "{sector: 51, planet: 'nothing'}", "sector", "groundZero", "{captureWave: 4}"},
        {"planet", "", "planet", "rock", "{parent: 'sun', radius: 2, orbitRadius: 30, accessible: false, atmosphereColor: '112233', mesh: {type: 'NoiseMesh'}, rules: {}}",
            "planet", "bad-mesh", "{mesh: 3}", "planet", "bad-rules", "{rules: 3}"},
        {"generator", "", "planet", "asteroid", "{parent: 'sun', radius: 2, generator: {}}"},
        {"research", "", "item", "tin", "{research: {parent: 'copper', requirements: ['lead/5']}}", "item", "rust", "{research: {parent: 'tin', objectives: [{type: 'Research', content: 'lead'}, 'copper']}}",
            "block", "copper-wall", "{research: {root: true, name: 'walls', requiresUnlock: true}}", "block", "lead-wall", "{research: 'nothing'}", "block", "tin-wall", "{research: {planet: 'serpulo'}}",
            "block", "walled", "{type: 'Wall', requirements: ['tin/10', 'lead/5'], research: 'copper-wall'}"},
        {"no research", "p", "block", "kept", "{type: 'Wall', research: 'copper-wall'}"},
    };

    /**
     * What ContentDump.Writer writes, but an effect that isn't one of Fx's is written whole, without its id, which depends
     * on what ran before, and every map is written by its keys' names, whatever its order.
     */
    static class PackWriter extends ContentDump.Writer{
        @Override
        void value(Object v, String path, int depth){
            if(v instanceof Effect && !ContentDump.FIELDS.containsKey(v)){
                PackWriter inner = new PackWriter();
                inner.object(v, path, depth, false);
                out.append(inner.out.toString().replaceAll("\"id\": -?\\d+, ", ""));
            }else if(v instanceof OrderedMap<?, ?> m){
                // Undoing a patch refills a map from a plain copy, so its order is that of its keys' identity hashes.
                seen.put(v, path);
                List<Object[]> pairs = new ArrayList<>();
                for(ObjectMap.Entry<?, ?> e : m) pairs.add(new Object[]{e.key, e.value});
                ContentDump.sortPairs(pairs);
                map(pairs, path, depth);
            }else{
                super.value(v, path, depth);
            }
        }
    }

    static final Set<String> SKIPPED = new HashSet<>(Arrays.asList("minfo", "techNode", "techNodes", "id"));

    static TreeMap<String, String> held(Object object) throws Exception{
        TreeMap<String, String> result = new TreeMap<>();
        for(ContentDump.Slot slot : ContentDump.fields(object.getClass())){
            if(SKIPPED.contains(slot.key())) continue;
            slot.field().setAccessible(true);
            PackWriter w = new PackWriter();
            w.value(slot.field().get(object), "", 1);
            result.put(slot.key(), w.out.toString());
        }
        return result;
    }

    /** What a content's constructor alone sets, for a content of the same class and name. Made in a loader of its own. */
    static TreeMap<String, String> fresh(Content c) throws Exception{
        mindustry.core.ContentLoader old = Vars.content;
        Vars.content = new mindustry.core.ContentLoader();
        try{
            String name = c instanceof MappableContent m ? m.name : null;
            Object made;
            if(c instanceof mindustry.type.Planet) made = new mindustry.type.Planet(name, null, 1f, 0);
            else if(c instanceof mindustry.type.TeamEntry) made = new mindustry.type.TeamEntry(name, null);
            else if(c instanceof mindustry.type.SectorPreset) made = new mindustry.type.SectorPreset(name, null);
            else{
                Constructor<?> k;
                try{
                    k = c.getClass().getDeclaredConstructor(String.class);
                    k.setAccessible(true);
                    made = k.newInstance(name);
                }catch(NoSuchMethodException e){
                    k = c.getClass().getDeclaredConstructor();
                    k.setAccessible(true);
                    made = k.newInstance();
                }
            }
            return held(made);
        }finally{
            Vars.content = old;
        }
    }

    /** Object.toString's identity hash is a different one each run. */
    static String unhashed(String text){
        return text == null ? null : text.replaceAll("@[0-9a-f]+\\b", "@");
    }

    static String chain(Throwable t){
        List<String> all = new ArrayList<>();
        for(; t != null; t = t.getCause()) all.add(quote(unhashed(t.getClass().getName() + ": " + t.getMessage())));
        return list(all);
    }

    static String tech(UnlockableContent c){
        TechTree.TechNode node = TechTree.all.find(n -> n.content == c);
        if(node == null) return "null";
        List<String> costs = new ArrayList<>(), objectives = new ArrayList<>();
        for(var stack : node.requirements) costs.add(quote(stack.item.name + "/" + stack.amount));
        for(var o : node.objectives) objectives.add(quote(o.getClass().getName()));
        return "{\"parent\": " + quote(node.parent == null ? null : node.parent.content.name) + ", \"child\": " + (node.parent != null && node.parent.children.contains(node))
            + ", \"name\": " + quote(node.name) + ", \"planet\": " + quote(node.planet == null ? null : node.planet.name) + ", \"requiresUnlock\": " + node.requiresUnlock
            + ", \"root\": " + TechTree.roots.contains(node) + ", \"requirements\": " + list(costs) + ", \"objectives\": " + list(objectives) + "}";
    }

    /** The classes of the unit a type's constructor makes, of its controller for one, and of its AI. */
    static String makes(mindustry.type.UnitType type){
        mindustry.gen.Unit unit = type.constructor.get();
        return list(Arrays.asList(quote(unit.getClass().getName()), quote(type.controller.get(unit).getClass().getName()), quote(type.aiController.get().getClass().getName())));
    }

    static String packs() throws Exception{
        ContentDump.findFields();
        List<String> log = new ArrayList<>(), heard = new ArrayList<>();
        Log.LogHandler logger = Log.logger;
        boolean colors = Log.useColors;
        Log.useColors = false;
        Log.logger = (level, text) -> {
            if(level == Log.LogLevel.warn) log.add(quote(text));
        };
        Mods.ModMeta meta = new Mods.ModMeta();
        meta.name = "pack";
        Mods.LoadedMod mod = new Mods.LoadedMod(null, null, null, null, meta);

        List<String> cases = new ArrayList<>();
        mindustry.core.ContentLoader base = Vars.content;
        for(String[] pack : PACKS){
            Vars.content = base.copy();
            ContentParser parser = new ContentParser();
            Reflect.<Seq<ContentParser.ParseListener>>get(ContentParser.class, parser, "listeners").add((type, data, result) -> heard.add(quote(type == null ? "null" : type.getName())));
            Reflect.set(ContentParser.class, parser, "allowPatching", !pack[1].startsWith("p"));
            Reflect.set(ContentParser.class, parser, "allowClassResolution", !pack[1].startsWith("c"));
            log.clear();
            heard.clear();
            int[] sizes = new int[ContentType.all.length];
            for(ContentType type : ContentType.all) sizes[type.ordinal()] = Vars.content.getBy(type).size;
            LinkedHashMap<Content, TreeMap<String, String>> before = new LinkedHashMap<>();
            for(String ref : pack[1].split(" ")){
                if(!ref.contains("/")) continue;
                String[] at = ref.split("/");
                Content held = Vars.content.getByName(ContentType.valueOf(at[0]), at[1]);
                before.put(held, held(held));
            }
            int waves = Vars.waves.get().size;
            List<String> files = new ArrayList<>();
            for(int i = 2; i < pack.length; i += 3){
                ContentType type = ContentType.valueOf(pack[i]);
                Content held = Vars.content.getByName(type, pack[i + 1]);
                if(held == null) held = Vars.content.getByName(type, "pack-" + pack[i + 1]);
                if(held != null && !before.containsKey(held)) before.put(held, held(held));
                Content last = Vars.content.getLastAdded();
                String thrown = "null", made = "null";
                arc.files.Fi file = new arc.files.Fi(pack[i + 1] + ".hjson");
                try{
                    Content c = parser.parse(mod, pack[i + 1], pack[i + 2], file, type);
                    made = quote(ContentDump.ref(c));
                }catch(Throwable t){
                    thrown = chain(t);
                    Content now = Vars.content.getLastAdded();
                    parser.markError(last != now && now != null ? now : new mindustry.type.ErrorContent(), mod, file, t);
                }
                files.add("{\"type\": " + quote(pack[i]) + ", \"name\": " + quote(pack[i + 1]) + ", \"text\": " + quote(pack[i + 2]) + ", \"made\": " + made + ", \"thrown\": " + thrown + "}");
            }
            parser.finishParsing();

            for(ContentType type : ContentType.all){
                Seq<Content> all = Vars.content.getBy(type);
                for(int i = sizes[type.ordinal()]; i < all.size; i++) if(!before.containsKey(all.get(i))) before.put(all.get(i), fresh(all.get(i)));
            }
            List<String> results = new ArrayList<>();
            for(var entry : before.entrySet()){
                Content c = entry.getKey();
                List<String> fields = new ArrayList<>();
                for(var e : held(c).entrySet()) if(!e.getValue().equals(entry.getValue().get(e.getKey()))) fields.add(quote(e.getKey()) + ": " + e.getValue());
                results.add("{\"ref\": " + quote(ContentDump.ref(c)) + ", \"id\": " + c.id + ", \"class\": " + quote(c.getClass().getName()) + ", \"mod\": " + (c.minfo.mod != null) + ", \"file\": " + quote(c.minfo.sourceFile == null ? null : c.minfo.sourceFile.name())
                    + ", \"error\": " + quote(unhashed(c.minfo.error)) + ", \"thrown\": " + chain(c.minfo.baseError) + ", \"tech\": " + (c instanceof UnlockableContent u ? tech(u) : "null") + (c instanceof mindustry.type.UnitType u ? ", \"makes\": " + makes(u) : "") + ", \"fields\": {" + String.join(", ", fields) + "}}");
            }
            List<String> groups = new ArrayList<>();
            for(int i = waves; i < Vars.waves.get().size; i++){
                PackWriter w = new PackWriter();
                w.value(Vars.waves.get().get(i), "", 1);
                groups.add(w.out.toString());
            }
            cases.add("{\"name\": " + quote(pack[0]) + ", \"options\": " + quote(pack[1]) + ",\n  \"files\": [" + String.join(",\n    ", files) + "],\n  \"log\": " + list(log)
                + ",\n  \"heard\": " + list(heard) + ",\n  \"waves\": " + list(groups) + ",\n  \"results\": [" + String.join(",\n    ", results) + "]}");
        }
        Vars.content = base;
        Log.logger = logger;
        Log.useColors = colors;
        return "[\n" + String.join(",\n", cases) + "\n]\n";
    }

    // Data patches -------------------------------------------------------------------------------------------------

    /** A case's name, the content to look at, then its assets: "patch" and a text, or a content type, a name and a text. */
    static final String[][] PATCHES = {
        {"numbers", "item/copper block/duo unit/dagger", "patch", "item.copper: {hardness: 5, color: ff0000, flammability: 0.25, buildable: false}\nitem.copper.cost: 2.5\nblock.duo.health: 999\nunit.dagger: {speed: 3, hitSize: 11.5}\nunit.dagger.health: 77"},
        {"null items", "block/duo unit/dagger unit/flare", "patch", "block.duo.requirements.0: null", "patch", "block.duo.requirements.+: null", "patch", "block.duo.requirements.0: null\nblock.duo.requirements.0: lead/4\nblock.duo.requirements.+: graphite/2\nblock.duo.requirements.1: null\nblock.duo.requirements.2.amount: 5",
            "patch", "unit.dagger.targetFlags.0: generator\nunit.dagger.targetFlags.+: null\nunit.dagger.targetFlags.+: turret\nunit.dagger.targetFlags.3: null", "patch", "unit.flare.targetFlags.0: null\nunit.flare.targetFlags.+: [null, 'core', null]\nunit.flare.targetFlags.9: null", "patch", "unit.flare.targetFlags: [null, 'core', null]\nunit.flare.targetFlags.2: turret\nunit.flare.targetFlags.+: null\nunit.flare.targetFlags.4: core", "patch", "block.duo.requirements.0: null\nblock.duo.requirements.0.amount: 5"},
        {"twice", "item/copper", "patch", "item.copper.hardness: 5\nitem.copper.hardness: 6", "patch", "item.copper.hardness: 7"},
        {"names", "block/duo", "patch", "{name: 'First', 'block.duo.health': 10}", "patch", "{name: 3, block: {duo: {health: 11}}}", "patch", "{name: null}"},
        {"wrong values", "block/duo item/copper", "patch", "block.duo.health: abc\nblock.duo.reload: [1]\nblock.duo.health: {a: 1}\nitem.copper.color: zzz\nitem.copper.hardness: null\nblock.duo.solid: 3"},
        {"enums", "block/duo", "patch", "block.duo.category: power\nblock.duo.buildVisibility: hidden", "patch", "block.duo.category: nonsense", "patch", "block.duo.group: walls\nblock.duo.priority: core"},
        {"unknown", "block/duo", "patch", "frog.copper.hardness: 3\nblock.nothing.health: 3\nblock.nothing: {health: 3}\nblock.duo.nonsense: 3\nblock.duo.nonsense.more: 3\nblock.duo.shoot.nonsense: 1"},
        {"paths", "block/duo", "patch", "{'block.duo.': 3}", "patch", "{'.': 3}", "patch", "{'..': {a: 1}}", "patch", "{'block..health': 3}", "patch", "{'': 3, 'block': 4, 'block.duo': 5}", "patch", "{'.block': 3}", "patch", "{block: {'': 1, duo: {'': 2}}}"},
        {"not objects", "", "patch", "[1, 2]", "patch", "5", "patch", "", "patch", "text", "patch", "{", "patch", "null"},
        {"closed", "block/duo", "patch", "block.duo.size: 3\nblock.duo.name: other\nblock.duo.id: 4\nblock.duo.minfo: null\nblock.duo.minfo.mod: null\nunit.dagger.weapons.0.nonsense: 1"},
        {"nulls", "block/duo item/copper block/grass", "patch", "block.duo.researchCost: null\nblock.duo.description: null\nblock.duo.shoot: null\nblock.duo.requirements: null\nblock.duo.requirements.0: {item: null}\nblock.grass.itemDrop: null"},
        {"weapons", "unit/dagger unit/flare", "patch", "unit.dagger.weapons.+: {name: 'extra', x: 3, reload: 9, bullet: {damage: 4}}\nunit.dagger.weapons.0.reload: 99\nunit.dagger.weapons.0.bullet: {speed: 8, damage: 1}\nunit.flare.weapons.+: [{name: 'one'}, {name: 'two', mirror: false}]"},
        {"indices", "unit/dagger block/duo", "patch", "unit.dagger.weapons.7.reload: 1\nunit.dagger.weapons.2.reload: 1\nunit.dagger.weapons.2: {reload: 1}\nblock.duo.requirements.1.amount: 1\nblock.duo.requirements.1: lead/3\nunit.dagger.weapons.x.reload: 1\nunit.dagger.weapons.7: {reload: 1}\nunit.dagger.weapons.x: {reload: 1}\nblock.duo.requirements.4: lead/3\nblock.duo.requirements.q: lead/3\nblock.duo.requirements.q.amount: 3\nblock.duo.requirements.-1.amount: 3\nunit.dagger.weapons.-1: null"},
        {"arrays", "block/duo block/router block/scatter", "patch", "block.duo.requirements.+: lead/5\nblock.router.requirements.+: [lead/6, titanium/7]\nblock.scatter.requirements.0: titanium/2\nblock.scatter.requirements.1.amount: 44"},
        {"array objects", "block/duo block/router", "patch", "block.duo.requirements: {0: lead/3}\nblock.router.requirements: {0: {amount: 9}, '+': titanium/2}\nblock.router.requirements: {nothing: titanium/2}"},
        {"replaced", "block/duo unit/dagger", "patch", "block.duo.requirements: [titanium/1]\nunit.dagger.weapons: []\nunit.dagger.targetFlags: [generator]"},
        {"merged", "block/duo block/hail", "patch", "block.duo.shoot: {shots: 3}\nblock.hail.shoot: {type: 'ShootSpread', shots: 4, spread: 2}"},
        {"new types", "unit/dagger unit/mace", "patch", "unit.dagger.weapons.0.bullet: {type: 'LaserBulletType', length: 100}\nunit.mace.weapons.0: {type: 'RepairBeamWeapon', name: 'beam'}\nunit.mace.abilities.+: {type: 'ForceFieldAbility', radius: 40, regen: 1, max: 100, cooldown: 60}"},
        {"bad types", "unit/dagger", "patch", "unit.dagger.weapons.0.bullet: {type: 'Nonsense', length: 100}\nunit.dagger.abilities.+: {type: 'Nonsense'}\nunit.dagger.abilities.+: 5\nunit.dagger.weapons.+: null"},
        {"sets", "unit/dagger unit/mace unit/fortress", "patch", "unit.dagger.immunities.+: slow\nunit.mace.immunities.+: [slow, burning, nothing]\nunit.fortress.immunities: [wet]\nunit.fortress.immunities.slow: true"},
        {"maps", "block/duo block/fuse", "patch", "block.duo.ammoTypes.copper.damage: 50\nblock.duo.ammoTypes.graphite: '-'\nblock.duo.ammoTypes.titanium: {type: 'BasicBulletType', damage: 3}\nblock.fuse.ammoTypes: {titanium: '-', thorium: {damage: 9}}"},
        {"map keys", "block/duo", "patch", "block.duo.ammoTypes.nothing: '-'", "patch", "block.duo.ammoTypes.nothing.damage: 3", "patch", "block.duo.ammoTypes.scrap.damage: 3\nblock.duo.ammoTypes.scrap: '-'", "patch", "block.duo.ammoTypes.graphite: null\nblock.duo.ammoTypes.graphite: 5"},
        {"float maps", "block/mechanical-drill", "patch", "block.mechanical-drill.drillMultipliers: {titanium: 2, copper: 3}\nblock.mechanical-drill.drillMultipliers.lead: 4\nblock.mechanical-drill.drillMultipliers.copper: '-'\nblock.mechanical-drill.drillMultipliers.sand: abc\nblock.mechanical-drill.drillMultipliers.coal: null", "patch", "block.mechanical-drill.drillMultipliers.nothing: 3", "patch", "block.mechanical-drill.drillMultipliers.copper.more: 3"},
        {"attributes", "block/grass block/stone block/sand-floor", "patch", "block.grass.attributes: {oil: 2, frogs: 10}\nblock.stone.attributes.heat: 0.5\nblock.stone.attributes.water: abc\nblock.sand-floor.attributes.nothing-yet: 1\nblock.sand-floor.attributes.oil: 0"},
        {"consumes", "block/conveyor block/silicon-smelter block/graphite-press block/router", "patch", "block.conveyor.consumes: {power: 1}\nblock.silicon-smelter.consumes: {remove: 'items', item: 'copper'}\nblock.graphite-press.consumes: {remove: 'all', items: {items: ['lead/3'], booster: true}, liquid: 'water/0.5'}\nblock.router.consumes: {nonsense: 3}"},
        {"consumes, badly", "block/conveyor block/silicon-smelter", "patch", "block.conveyor.consumes: {power: abc}\nblock.silicon-smelter.consumes: {remove: 'nothing'}\nblock.silicon-smelter.consumes: 5\nblock.silicon-smelter.consumes.power: 5"},
        {"content fields", "block/grass block/sand-floor item/copper", "patch", "block.sand-floor.itemDrop: copper\nblock.grass.itemDrop: {hardness: 3}\nblock.sand-floor.itemDrop.hardness: 9"},
        {"content by path", "block/sand-floor item/sand item/copper", "patch", "block.sand-floor.itemDrop.hardness: 9\nblock.sand-floor.itemDrop: {cost: 4}\nblock.sand-floor.itemDrop: nothing"},
        {"controllers", "", "patch", "unit.flare.controller: 'Nonsense'\nunit.flare.aiController: 'Nonsense'", "patch", "unit.dagger.type: 'nonsense'"},
        {"through nothing", "block/duo block/grass", "patch", "block.grass.itemDrop.hardness: 3", "patch", "block.duo.researchCost.0.amount: 3", "patch", "block.duo.health.more: 3\nblock.duo.localizedName.more: 3", "patch", "block.grass.itemDrop.a.b: 3"},
        {"crafter", "block/graphite-press block/kiln", "patch", "block.graphite-press: {craftTime: 5, outputItem: 'copper/3', outputItems: ['lead/1', 'copper/2']}\nblock.kiln.outputItem: {amount: 7}"},
        {"status", "status/burning status/wet", "patch", "status.burning: {damage: 3, speedMultiplier: 0.5, color: '00ff00'}\nstatus.wet.healthMultiplier: 2"},
        {"shared colors", "weather/sandstorm weather/fog block/duo block/hail block/mender status/shocked block/shock-mine status/wet", "patch",
            "weather.sandstorm.color.r: 0.25\nweather.fog.noiseColor: {g: 0.5}\nblock.duo.heatColor.r: 0.5\nblock.mender.phaseColor.a: 0\nblock.shock-mine.lightningColor.b: 0.125\nstatus.wet.color: ff0000\nstatus.wet.color.b: 1"},
        {"liquid", "liquid/water", "patch", "liquid.water: {temperature: 0.9, viscosity: 0.1, color: 'aabbcc'}"},
        {"no planet", "item/copper", "patch", "{name: 'kept', 'item.copper.cost': 9}", "patch", "{requiredPlanets: ['nothing'], 'item.copper.hardness': 3}", "patch", "{requiredPlanets: 'erekir', 'item.copper.hardness': 4}", "patch", "{requiredPlanets: ['serpulo', 'erekir'], 'item.copper.hardness': 5}"},
        {"an item", "item/dp-tin item/copper", "item", "tin", "{name: 'Tin', hardness: 3, color: 'aabbcc', cost: 1.5}", "patch", "item.dp-tin.hardness: 8\nitem.copper.hardness: 2"},
        {"a block", "block/dp-tin-wall item/dp-tin block/duo", "block", "tin-wall", "{type: 'Wall', health: 300, requirements: ['tin/6', 'lead/2'], size: 2}", "item", "tin", "{hardness: 3}", "patch", "block.dp-tin-wall.health: 5\nblock.duo.requirements.+: dp-tin/3\nblock.duo.requirements.+: tin/3"},
        {"content", "liquid/dp-goo status/dp-gooey block/dp-goo-maker", "liquid", "goo", "{viscosity: 0.8, effect: 'gooey'}", "status", "gooey", "{speedMultiplier: 0.3}", "block", "goo-maker", "{type: 'GenericCrafter', craftTime: 30, consumes: {items: ['copper/1'], power: 0.5}, outputLiquid: 'goo/0.2', requirements: ['copper/10']}"},
        {"bad content", "", "item", "worse", "{color: {", "block", "typeless", "{health: 3}", "block", "untrue", "{type: 'Nonsense'}", "unit", "gone", "{type: 'nonsense'}", "sector", "place", "{}", "item", "odd", "{nonsense: 3}", "item", "fine", "{hardness: 1}"},
        {"content that fails once it is made", "item/dp-half block/dp-half-wall", "item", "half", "{hardness: [1, 2]}", "block", "half-wall", "{type: 'Wall', size: {a: 1}, requirements: ['copper/3']}", "status", "whole", "{damage: 1}", "patch", "item.dp-half.hardness: 3"},
        {"power taken", "block/silicon-smelter block/duo", "patch", "block.silicon-smelter.consumes: {remove: 'power'}\nblock.duo.consumes: {power: 2}"},
        {"content twice", "item/dp-tin", "item", "tin", "{hardness: 1}", "item", "tin", "{hardness: 2}"},
        {"content that needs bad content", "block/dp-user", "block", "user", "{type: 'Wall', requirements: ['bad/3', 'copper/1']}", "item", "bad", "{color: [}"},
        {"nulls in arrays", "unit/dagger unit/flare unit/horizon unit/zenith", "patch", "unit.dagger.targetFlags.+: shield\nunit.dagger.targetFlags.0: null\nunit.flare.targetFlags.0: null\nunit.horizon.targetFlags.+: null\nunit.horizon.targetFlags.+: [core, null, drill]\nunit.zenith.targetFlags: [null, turret, null]\nunit.zenith.targetFlags.2: core\nunit.zenith.targetFlags.3: core"},
        {"null and nothing else", "unit/dagger unit/flare", "patch", "unit.dagger.targetFlags.0: generator\nunit.dagger.targetFlags.1: generator\nunit.flare.targetFlags: [null]\nunit.flare.targetFlags.+: []\nunit.flare.targetFlags.0.name: 3", "patch", "unit.dagger.targetFlags.+: null\nunit.flare.targetFlags: []\nunit.flare.targetFlags.+: null"},
        {"null numbers", "block/canvas", "patch", "block.canvas.palette.1: null", "patch", "block.canvas.palette.+: null", "patch", "block.canvas.palette: [1, null]", "patch", "block.canvas.palette.+: [2, null]"},
        {"null stacks", "block/duo block/router block/scatter", "patch", "block.duo.requirements.0: null", "patch", "block.router.requirements.+: null", "patch", "block.scatter.requirements: [null]", "patch", "block.scatter.requirements.0.amount: 3"},
    };

    /** A patch that was never read keeps the random name it was made with. */
    static String unnamed(String name){
        return name.replaceAll("^patch-[0-9a-f-]{36}$", "patch-?");
    }

    static List<String> plain(Seq<String> warnings){
        List<String> all = new ArrayList<>();
        for(String text : warnings) all.add(plain(text));
        return all;
    }

    static String plain(String text){
        String line = unhashed(text);
        if(line.startsWith("Failed to assign") || line.startsWith("[ContentPatcher] Failed to assign")) line = line.split("\n")[0];
        // A map by content is in the order of the content's identity hashes.
        java.util.regex.Matcher maps = java.util.regex.Pattern.compile("\\{([\\w-]+=(bullet#\\d+|[\\d.]+)(, )?)+}").matcher(line);
        return quote(maps.replaceAll(m -> {
            String[] entries = m.group().substring(1, m.group().length() - 1).split(", ");
            Arrays.sort(entries);
            return "{" + String.join(", ", entries) + "}";
        }));
    }

    /** The logic variables named for the content. */
    static List<String> vars(Seq<Content> all){
        List<String> found = new ArrayList<>();
        for(Content c : all){
            if(!(c instanceof MappableContent m)) continue;
            for(String name : new String[]{"@" + m.name, "@status-" + m.name}) if(Vars.logicVars.get(name) != null) found.add(quote(name));
        }
        return found;
    }

    static String changes(LinkedHashMap<Content, TreeMap<String, String>> before) throws Exception{
        List<String> all = new ArrayList<>();
        for(var entry : before.entrySet()){
            List<String> fields = new ArrayList<>();
            for(var e : held(entry.getKey()).entrySet()) if(!e.getValue().equals(entry.getValue().get(e.getKey()))) fields.add(quote(e.getKey()) + ": " + e.getValue());
            if(!fields.isEmpty()) all.add(quote(ContentDump.ref(entry.getKey())) + ": {" + String.join(", ", fields) + "}");
        }
        return "{" + String.join(",\n    ", all) + "}";
    }

    static String patches() throws Exception{
        Log.LogHandler logger = Log.logger;
        boolean colors = Log.useColors;
        List<String> log = new ArrayList<>(), cases = new ArrayList<>();
        Log.useColors = false;
        Log.logger = (level, text) -> {
            if(level == Log.LogLevel.warn) log.add(plain(text));
        };
        for(String[] one : PATCHES){
            log.clear();
            LinkedHashMap<Content, TreeMap<String, String>> before = new LinkedHashMap<>();
            List<String> watch = new ArrayList<>(), assets = new ArrayList<>();
            for(String ref : one[1].split(" ")){
                if(ref.isEmpty()) continue;
                watch.add(quote(ref));
                String[] at = ref.split("/");
                Content held = Vars.content.getByName(ContentType.valueOf(at[0]), at[1]);
                if(held != null) before.put(held, held(held));
            }
            Seq<PatchAsset> patches = new Seq<>(), all = new Seq<>();
            Seq<ContentAsset> content = new Seq<>(), allContent = new Seq<>();
            for(int i = 2; i < one.length; ){
                if(one[i].equals("patch")){
                    patches.add(new PatchAsset(one[i + 1]));
                    i += 2;
                }else{
                    content.add(new ContentAsset(one[i + 1] + ".json", ContentType.valueOf(one[i]), one[i + 2]));
                    i += 3;
                }
            }
            all.addAll(patches);
            allContent.addAll(content);
            int[] sizes = new int[ContentType.all.length];
            for(ContentType type : ContentType.all) sizes[type.ordinal()] = Vars.content.getBy(type).size;
            int attributes = Attribute.all.length;

            DataPatcher patcher = new DataPatcher();
            patcher.apply(patches, content);

            for(ContentAsset a : allContent) assets.add("{\"type\": " + quote(a.type.name()) + ", \"name\": " + quote(a.name) + ", \"text\": " + quote(a.data) + ", \"warnings\": " + list(plain(a.warnings)) + ", \"error\": " + a.errored + ", \"made\": " + quote(a.content == null ? null : ContentDump.ref(a.content)) + "}");
            for(PatchAsset a : all) assets.add("{\"type\": \"patch\", \"text\": " + quote(a.patch) + ", \"warnings\": " + list(plain(a.warnings)) + ", \"error\": " + a.error + ", \"name\": " + quote(unnamed(a.name)) + "}");
            List<String> left = new ArrayList<>(), added = new ArrayList<>(), grown = new ArrayList<>(), names = new ArrayList<>();
            for(PatchAsset a : patches) left.add(quote(unnamed(a.name)));
            for(Content c : patcher.getAddedContent()) added.add(quote(ContentDump.ref(c)));
            for(ContentType type : ContentType.all) if(Vars.content.getBy(type).size != sizes[type.ordinal()]) grown.add(quote(type.name()) + ": " + (Vars.content.getBy(type).size - sizes[type.ordinal()]));
            for(int i = attributes; i < Attribute.all.length; i++) names.add(quote(Attribute.all[i].name));
            LinkedHashMap<Content, TreeMap<String, String>> watched = new LinkedHashMap<>(before);
            for(String ref : one[1].split(" ")){
                String[] at = ref.split("/");
                Content made = at.length < 2 ? null : Vars.content.getByName(ContentType.valueOf(at[0]), at[1]);
                if(made != null && !before.containsKey(made)) watched.put(made, fresh(made));
            }
            Seq<Content> bullets = Vars.content.getBy(ContentType.bullet);
            for(int i = sizes[ContentType.bullet.ordinal()]; i < bullets.size; i++) watched.put(bullets.get(i), fresh(bullets.get(i)));
            String changed = changes(watched);
            Seq<Content> made = patcher.getAddedContent().copy();
            List<String> vars = vars(made), errored = new ArrayList<>();
            for(Content c : DataPatcher.dpMod.erroredContent) errored.add(quote(ContentDump.ref(c)));
            Collections.sort(errored);
            patcher.unapply();
            cases.add("{\"name\": " + quote(one[0]) + ", \"watch\": " + list(watch) + ",\n  \"assets\": [" + String.join(",\n    ", assets) + "],\n  \"log\": " + list(log) + ",\n  \"left\": " + list(left)
                + ", \"added\": " + list(added) + ", \"sizes\": {" + String.join(", ", grown) + "}, \"attributes\": " + list(names) + ", \"vars\": " + list(vars) + ", \"varsAfter\": " + list(vars(made)) + ", \"errored\": " + list(errored) + ",\n  \"changed\": " + changed + ",\n  \"after\": " + changes(before) + "}");
        }
        Log.logger = logger;
        Log.useColors = colors;
        return "[\n" + String.join(",\n", cases) + "\n]\n";
    }

    static final String[][] EDITED = {
        {"item", "tin", "{hardness: 3}"}, {"item", "zinc", "{hardness: 2}"}, {"liquid", "goo", "{viscosity: 0.8}"}, {"liquid", "slime", "{viscosity: 0.2}"},
        {"block", "sand", "{type: 'Floor', variants: 0}"}, {"block", "moss", "{type: 'Floor', variants: 0}"},
        {"block", "seed", "{type: 'OverlayFloor'}"}, {"block", "rune", "{type: 'OverlayFloor'}"},
        {"block", "plate", "{type: 'Wall', requirements: ['tin/6']}"}, {"block", "big", "{type: 'Wall', size: 2, requirements: ['tin/6']}"}, {"block", "stone", "{type: 'StaticWall'}"},
        {"block", "box", "{type: 'StorageBlock', itemCapacity: 40, requirements: ['copper/6']}"}, {"block", "vat", "{type: 'LiquidRouter', liquidCapacity: 40, requirements: ['copper/6']}"},
    };

    /** The content after, by case: what isn't in EDITED's order is what changes. */
    static final Object[][] EDITS = {
        {"the same", EDITED},
        {"more", new String[][]{EDITED[0], EDITED[1], {"item", "iron", "{}"}, {"item", "gold", "{}"}, EDITED[2], EDITED[3], {"liquid", "mud", "{}"}, EDITED[12], EDITED[11], EDITED[10], EDITED[9], EDITED[8], EDITED[7], EDITED[6], EDITED[5], EDITED[4]}},
        {"fewer", new String[][]{EDITED[0], EDITED[4], EDITED[6], EDITED[8], EDITED[11]}},
        {"other classes", new String[][]{EDITED[0], EDITED[3], {"block", "sand", "{type: 'ShallowLiquid', variants: 0}"}, EDITED[5], {"block", "seed", "{type: 'OreBlock'}"}, EDITED[7],
            {"block", "plate", "{type: 'StorageBlock', requirements: ['tin/6']}"}, EDITED[9], {"block", "stone", "{type: 'Prop'}"}, {"block", "box", "{type: 'Wall', requirements: ['tin/6']}"}, EDITED[12]}},
        {"another size", new String[][]{EDITED[4], EDITED[6], {"block", "big", "{type: 'Wall', size: 3, requirements: ['copper/6']}"}, {"block", "plate", "{type: 'Wall', size: 2, requirements: ['copper/6']}"}}},
        {"none", new String[][]{}},
    };

    static Seq<ContentAsset> assetsOf(String[][] all){
        Seq<ContentAsset> out = new Seq<>();
        for(String[] one : all) out.add(new ContentAsset(one[1] + ".json", ContentType.valueOf(one[0]), one[2]));
        return out;
    }

    static String marked(Block block){
        return (block.removed ? "!" : Vars.content.block(block.name) != block ? "?" : "") + block.name;
    }

    static Object privately(Class<?> type, Object from, String name) throws Exception{
        Field f = type.getDeclaredField(name);
        f.setAccessible(true);
        return f.get(from);
    }

    static String editor() throws Exception{
        String[] floors = {"dp-sand", "stone", "dp-moss", "grass", "dp-sand"}, overlays = {"air", "dp-seed", "dp-rune", "ore-copper"},
            blocks = {"air", "dp-plate", "dp-box", "dp-stone", "copper-wall", "dp-vat", "container"};
        Field unsafeField = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafeField.setAccessible(true);
        sun.misc.Unsafe unsafe = (sun.misc.Unsafe)unsafeField.get(null);
        List<String> cases = new ArrayList<>();
        for(Object[] one : EDITS) for(boolean shown : new boolean[]{true, false}){
            if(!shown && one != EDITS[2]) continue;
            DataPatcher patcher = new DataPatcher(), next = new DataPatcher();
            patcher.apply(new Seq<>(), assetsOf(EDITED));
            Vars.world.setGenerating(true);
            Vars.world.resize(8, 8);
            for(int i = 0; i < 64; i++) Vars.world.tiles.seti(i, new Tile(i % 8, i / 8, Vars.content.block(floors[i % 5]), Vars.content.block(overlays[i % 4]), Blocks.air));
            Vars.world.tile(6, 6).setBlock(Vars.content.block("dp-big"), Team.derelict);
            for(int i = 0; i < 64; i++){
                Tile tile = Vars.world.tiles.geti(i);
                if(tile.block() == Blocks.air) tile.setBlock(Vars.content.block(blocks[i % 7]), Team.derelict);
                if(tile.build != null && tile.build.items != null) for(mindustry.type.Item item : Vars.content.items()) tile.build.items.add(item, item.id + 1);
                if(tile.build != null && tile.build.liquids != null) for(mindustry.type.Liquid liquid : Vars.content.liquids()) tile.build.liquids.add(liquid, liquid.id + 0.5f);
            }
            List<String> tiles = new ArrayList<>(), then = new ArrayList<>(), after = new ArrayList<>();
            for(Tile tile : Vars.world.tiles) tiles.add("[" + quote(tile.floor().name) + ", " + quote(tile.overlay().name) + ", " + quote(tile.block().name) + "]");
            Blocks.sorter.lastConfig = Vars.content.item("dp-tin");
            Blocks.unloader.lastConfig = Items.lead;
            patcher.unapply();
            next.apply(new Seq<>(), assetsOf((String[][])one[1]));

            Field needs = DataPatcher.class.getDeclaredField("needsArrayFix");
            needs.setAccessible(true);
            needs.set(null, true);
            mindustry.core.UI ui = (mindustry.core.UI)unsafe.allocateInstance(mindustry.core.UI.class);
            ui.editor = (mindustry.editor.MapEditorDialog)unsafe.allocateInstance(mindustry.editor.MapEditorDialog.class);
            if(shown){
                Field scene = arc.scene.Element.class.getDeclaredField("stage");
                scene.setAccessible(true);
                scene.set(ui.editor, unsafe.allocateInstance(arc.scene.Scene.class));
            }
            // A renderer that has no chunks yet to draw anew.
            Vars.renderer = (mindustry.core.Renderer)unsafe.allocateInstance(mindustry.core.Renderer.class);
            Field drawn = mindustry.core.Renderer.class.getDeclaredField("blocks");
            drawn.setAccessible(true);
            drawn.set(Vars.renderer, unsafe.allocateInstance(BlockRenderer.class));
            Vars.ui = ui;
            Vars.headless = false;
            DataPatcher.fixContentArrays();
            Vars.headless = true;
            Vars.ui = null;
            Vars.renderer = null;

            for(Tile tile : Vars.world.tiles){
                Building b = tile.build;
                String items = "null", liquids = "null";
                if(b != null && b.items != null) items = Arrays.toString((int[])privately(mindustry.world.modules.ItemModule.class, b.items, "items"));
                if(b != null && b.liquids != null) liquids = Arrays.toString((float[])privately(mindustry.world.modules.LiquidModule.class, b.liquids, "liquids"));
                then.add("[" + quote(marked(tile.floor())) + ", " + quote(marked(tile.overlay())) + ", " + quote(marked(tile.block())) + ", " + (b == null ? "null" : quote(marked(b.block))) + ", " + items + ", " + liquids + "]");
            }
            for(String[] a : (String[][])one[1]) after.add("[" + quote(a[0]) + ", " + quote(a[1]) + ", " + quote(a[2]) + "]");
            cases.add("{\"name\": " + quote((String)one[0]) + ", \"shown\": " + shown + ",\n  \"after\": [" + String.join(", ", after) + "],\n  \"tiles\": [" + String.join(", ", tiles) + "],\n  \"then\": [" + String.join(",\n    ", then)
                + "],\n  \"last\": [" + (Blocks.sorter.lastConfig != null) + ", " + (Blocks.unloader.lastConfig != null) + "], \"filters\": [" + Blocks.sorter.itemFilter.length + ", " + Blocks.sorter.liquidFilter.length + "], \"needs\": " + needs.get(null) + "}");
            Blocks.sorter.lastConfig = Blocks.unloader.lastConfig = null;
            next.unapply();
            Vars.world.setGenerating(false);
        }
        List<String> before = new ArrayList<>();
        for(String[] a : EDITED) before.add("[" + quote(a[0]) + ", " + quote(a[1]) + ", " + quote(a[2]) + "]");
        return "{\"before\": [" + String.join(",\n  ", before) + "],\n\"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    static void step(List<String> steps, String name, DataManager data){
        steps.add("{\"step\": " + quote(name) + ", \"all\": " + paths(data.getAllAssets()) + ", \"external\": " + paths(data.getAllExternalAssets()) + ", \"missing\": " + paths(data.getMissingAssets())
            + ", \"hasExternal\": " + data.hasExternalAssets() + ", \"hardness\": " + Items.copper.hardness + ", \"patched\": " + data.isPatched(Items.copper)
            + ", \"path\": " + data.hasAssetPath(DataAssetType.image, "a/one.png") + ", \"name\": " + data.hasAssetName(DataAssetType.image, "one") + ", \"either\": " + data.hasAssetNameOrPath(DataAssetType.image, "two", "a/one.png") + "}");
    }

    static String paths(Seq<DataAsset> assets){
        List<String> all = new ArrayList<>();
        for(DataAsset asset : assets) all.add(quote(asset.path.replaceAll("^patch-[0-9a-f-]{36}", "patch-?")));
        return list(all);
    }

    static ImageAsset image(String path, boolean cached){
        ImageAsset image = new ImageAsset();
        image.setPath(path);
        if(cached) image.updateData(path.getBytes(StandardCharsets.UTF_8));
        else image.setHash(new byte[32]);
        return image;
    }

    static String manager() throws Exception{
        List<String> steps = new ArrayList<>();
        DataManager data = new DataManager();
        step(steps, "new", data);
        BundleAsset bundle = new BundleAsset();
        bundle.setPath("bundle_fr.properties");
        bundle.updateData("a = b".getBytes(StandardCharsets.UTF_8));
        SoundAsset sound = new SoundAsset();
        sound.setPath("beep.ogg");
        sound.updateData(new byte[]{1});
        data.load(Seq.with(bundle, new PatchAsset("item.copper.hardness: 9"), sound, image("a/one.png", true), image("generated/x/two.png", false), new ContentAsset("tin.json", ContentType.item, "{hardness: 3}")));
        step(steps, "load", data);
        data.reloadPatches(Seq.with(new PatchAsset("item.copper.hardness: 4"), new PatchAsset("item.dp-tin.hardness: 4")));
        step(steps, "reloadPatches", data);
        data.reloadContent(true);
        step(steps, "reloadContent", data);
        data.clearGeneratedImages();
        step(steps, "clearGeneratedImages", data);
        data.reloadAudio();
        step(steps, "reloadAudio", data);
        data.load(new Seq<>());
        step(steps, "load nothing", data);
        data.load(Seq.with(new PatchAsset("item.copper.hardness: 2")));
        step(steps, "load again", data);
        data.unload();
        step(steps, "unload", data);
        return "[" + String.join(",\n", steps) + "]\n";
    }

    // Json ---------------------------------------------------------------------------------------------------------

    public enum Kind{
        one, two{ @Override public String toString(){ return "deux"; } }, three
    }

    public static class Sample implements AllowSerialization{
        public static int ignoredStatic = 4;
        public transient int ignoredTransient = 5;
        public int i = 3;
        public float f = 1.5f;
        public double d = 2.25;
        public long l = 5;
        public short sh = 6;
        public byte by = 7;
        public boolean b = true;
        public Integer boxed = 8;
        public Float boxedNull;
        public String s = "hi", none;
        public Kind kind = Kind.one, noKind;
        public int[] ints = {1, 2};
        public float[] floats = {0.1f, 2f};
        public String[] strings = {"a", "b"};
        public Sample[] children = {};
        public float[][] grid = {{1f}, {2f, 3f}};
        public Seq<String> names = Seq.with("x");
        public Seq<Sample> samples = new Seq<>();
        public ObjectMap<String, Integer> map = ObjectMap.of("a", 1);
        public ObjectMap<Kind, Float> kinds = new ObjectMap<>();
        public ObjectSet<String> set = new ObjectSet<>();
        public IntSeq intSeq = new IntSeq();
        public IntSet intSet = new IntSet();
        public IntMap<String> intMap = new IntMap<>();
        public ObjectIntMap<String> counts = new ObjectIntMap<>();
        public ObjectFloatMap<Kind> weights = new ObjectFloatMap<>();
        public arc.struct.Queue<String> queue = new arc.struct.Queue<>();
        public Object any;
        public Sample nested;
        public Box box;
        public final int fixed;
        protected int guarded = 9;
        private int hidden = 10;
        @Deprecated public int old = 11;

        public Sample(){
            fixed = 12;
        }

        void hidden(int to){
            hidden = to;
        }
    }

    public static class SubSample extends Sample{
        public int extra = 1;
        public String more = "more";
    }

    /** No no-argument constructor. */
    public static class Closed implements AllowSerialization{
        public int x;

        public Closed(int x){
            this.x = x;
        }
    }

    /** A constructor that fails. */
    public static class Broken implements AllowSerialization{
        public Broken(){
            throw new IllegalStateException("broken");
        }
    }

    public static class Box implements Json.JsonSerializable{
        public int held;

        @Override
        public void write(Json json){
            json.writeValue("held", held);
        }

        @Override
        public void read(Json json, JsonValue data){
            held = data.isNumber() ? data.asInt() : json.readValue("held", int.class, data);
        }
    }

    static final Class<?>[] SAMPLES = {Kind.class, Sample.class, SubSample.class, Closed.class, Broken.class, Box.class};

    static final Object[][] JSON_CASES = {
        //the defaults, and each primitive
        {"", Sample.class, null, "{}"},
        {"f", Sample.class, null, "{}"},
        {"", Sample.class, null, "{i: 4, f: 2.5, d: 0.1, l: 9007199254740991, sh: 300, by: 12, b: false, boxed: 1, boxedNull: 0.5, s: yes, none: \"\"}"},
        {"", Sample.class, null, "{i: 3, f: 1.5, d: 2.25, l: 5, s: hi, ints: [1, 2], strings: [a, b], names: [x], map: {a: 1}, grid: [[1], [2, 3]]}"},
        {"", Sample.class, null, "{i: 4.9, l: 2.5, sh: 70000, by: 300, f: 3}"},
        {"", Sample.class, null, "{i: \"12\", f: \"1.5f\", d: \"2\", l: \"77\", sh: \"3\", by: \"4\", b: \"TRUE\", boxed: \"5\"}"},
        {"", Sample.class, null, "{f: \"2.5f,\", d: \"1e3\", s: 12, none: true}"},
        {"", Sample.class, null, "{b: nope, s: 1.50}"},
        {"", Sample.class, null, "{s: null, boxed: null, ints: null, names: null, kind: null}"},
        {"", Sample.class, null, "{i: null}"},
        {"", Sample.class, null, "{b: null}"},
        {"", Sample.class, null, "{i: abc}"},
        {"", Sample.class, null, "{i: true}"},
        {"", Sample.class, null, "{b: 1}"},
        {"", Sample.class, null, "{i: \"2147483648\"}"},
        {"", Sample.class, null, "{f: abc}"},
        {"", Sample.class, null, "{i: [1]}"},
        {"", Sample.class, null, "{i: {}}"},
        {"", Sample.class, null, "{s: [1]}"},
        {"", Sample.class, null, "{s: {}}"},
        {"", Sample.class, null, "{s: {value: inner}, boxed: {value: 6}}"},
        {"", Sample.class, null, "{fixed: 13, guarded: 14, hidden: 15, old: 16}"},
        {"", Sample.class, null, "{\"no kind\": two, noKind: three}"},
        //enums
        {"", Sample.class, null, "{kind: two, noKind: one}"},
        {"e", Sample.class, null, "{kind: deux, noKind: one}"},
        {"", Sample.class, null, "{kind: deux}"},
        {"", Sample.class, null, "{kind: 4}"},
        {"", Kind.class, null, "two"},
        {"k", Kind.class, null, "two"},
        {"kt", Kind.class, null, "two"},
        {"", Kind.class, null, "{value: three}"},
        //arrays and structs
        {"", Sample.class, null, "{ints: [3, \"4\", 5.5], floats: [], strings: [c, 1, true], grid: [[], [0.25]]}"},
        {"", Sample.class, null, "{strings: [a, null, b]}"},
        {"", Sample.class, null, "{ints: [1, null]}"},
        {"", Sample.class, null, "{ints: 4}"},
        {"", Sample.class, null, "{ints: {}}"},
        {"", Sample.class, null, "{names: 4}"},
        {"", Sample.class, null, "{names: abc}"},
        {"", Sample.class, null, "{names: [a, 1, null], samples: [{i: 1}, {nested: {i: 2}}], children: [{s: q}, null]}"},
        {"", Sample.class, null, "{names: {items: [a]}}"},
        {"", Sample.class, null, "{map: {b: 2, c: \"3\"}, kinds: {two: 1.5}, set: [p, q], intSeq: [1, 2], intMap: {4: four, -1: minus}}"},
        {"", Sample.class, null, "{map: [1]}"},
        {"", Sample.class, null, "{kinds: {four: 1}}"},
        {"", Sample.class, null, "{intMap: {x: y}}"},
        {"", Sample.class, null, "{set: {values: [p]}, intSet: {values: [3, 1, 0]}, counts: {a: 1, b: 2}, weights: {one: 0.5}, queue: [z, w]}"},
        {"", Sample.class, null, "{intSet: [1]}"},
        {"", Sample.class, null, "{map: {b: x}}"},
        {"", Seq.class, String.class, "[a, 1, true]"},
        {"k", Seq.class, String.class, "[a, 1, true]"},
        {"", Seq.class, null, "[a, true, null, [b]]"},
        {"", Seq.class, int.class, "[1, 2.5, \"3\"]"},
        {"", Seq.class, Sample.class, "[{i: 1}, {class: \"rodustry.VectorsMod$SubSample\", extra: 5}]"},
        {"", Seq.class, null, "[{class: \"rodustry.VectorsMod$Sample\", i: 5}, {class: \"rodustry.VectorsMod$Box\", held: 5}]"},
        {"", ObjectMap.class, Sample.class, "{a: {i: 1}, b: {class: \"rodustry.VectorsMod$SubSample\"}}"},
        {"k", ObjectMap.class, String.class, "{a: b}"},
        {"", ObjectSet.class, String.class, "[a, b, a]"},
        {"k", ObjectSet.class, String.class, "{values: [a]}"},
        {"k", IntSet.class, null, "{values: [1]}"},
        {"", IntSeq.class, null, "[1, 2]"},
        {"", IntMap.class, Sample.class, "{1: {i: 1}}"},
        {"", ArrayMap.class, String.class, "{b: 1, a: 2}"},
        {"", arc.struct.Queue.class, String.class, "[a, b]"},
        {"", int[].class, null, "[1, 2]"},
        {"", String[].class, null, "[a]"},
        {"", Sample[].class, null, "[{i: 1}, {class: \"rodustry.VectorsMod$SubSample\"}]"},
        {"", float[][].class, null, "[[1.5], []]"},
        //classes
        {"", Sample.class, null, "{class: \"rodustry.VectorsMod$SubSample\", i: 1, extra: 2, more: null}"},
        {"k", Sample.class, null, "{class: \"rodustry.VectorsMod$SubSample\", i: 1, extra: 2}"},
        {"f", SubSample.class, null, "{i: 1, extra: 2}"},
        {"", Sample.class, null, "{class: \"tagged\", i: 1}"},
        {"", Sample.class, null, "{class: \"nothing.Here\"}"},
        {"", Sample.class, null, "{class: \"java.util.ArrayList\"}"},
        {"", Sample.class, null, "{any: {class: \"java.lang.String\", value: x}, nested: {class: \"rodustry.VectorsMod$SubSample\"}}"},
        {"", Sample.class, null, "{any: x}"},
        {"", Sample.class, null, "{any: true}"},
        {"", Sample.class, null, "{any: [a, b]}"},
        {"", Sample.class, null, "{any: {class: \"rodustry.VectorsMod$Sample\"}}"},
        {"", Sample.class, null, "{box: {held: 4}, nested: {box: 5}}"},
        {"", Closed.class, null, "{x: 1}"},
        {"", Broken.class, null, "{}"},
        //errors and unknown fields
        {"", Sample.class, null, "{unknown: 1, i: 2}"},
        {"u", Sample.class, null, "{unknown: 1}"},
        {"u", Sample.class, null, "{nested: {samples: [{}, {unknown: 1}]}}"},
        {"u", Sample.class, null, "{class: \"rodustry.VectorsMod$SubSample\", nope: 1}"},
        {"", Sample.class, null, "{nested: {children: [{}, {i: abc}]}}"},
        {"", Sample.class, null, "{map: {b: 1, c: {d: 1}}}"},
        {"", int.class, null, "abc"},
        {"", int[].class, null, "abc"},
        {"", Sample.class, null, "abc"},
        {"", Sample.class, null, "5"},
        {"", Sample.class, null, "[1]"},
        {"", String.class, null, "[1]"},
        {"", boolean.class, null, "yes"},
        {"", CharSequence.class, null, "yes"},
    };

    static String error(Throwable t){
        StringBuilder b = new StringBuilder("!");
        while(t != null){
            if(!(t instanceof InvocationTargetException)) b.append(b.length() > 1 ? " <- " : "").append(t);
            t = t.getCause();
        }
        return b.toString();
    }

    static Json settings(String flags){
        Json json = new Json();
        json.addClassTag("tagged", SubSample.class);
        json.setUsePrototypes(!flags.contains("f"));
        json.setIgnoreUnknownFields(!flags.contains("u"));
        json.setEnumNames(!flags.contains("e"));
        if(flags.contains("t")) json.setTypeName(null);
        return json;
    }

    static String json() throws Exception{
        List<String> classes = new ArrayList<>(), defaults = new ArrayList<>(), cases = new ArrayList<>();
        for(Class<?> c : SAMPLES) classes.add(quote(c.getName()) + ": " + describe(c));
        for(Class<?> c : new Class<?>[]{Sample.class, SubSample.class}){
            defaults.add(quote(c.getName()) + ": " + quote(settings("f").toJson(c.getConstructor().newInstance(), c)));
        }
        for(Object[] c : JSON_CASES){
            String flags = (String)c[0], text = (String)c[3], result;
            Class<?> type = (Class<?>)c[1], element = (Class<?>)c[2];
            Json json = settings(flags);
            try{
                Object value = json.readValue(type, (Class)element, new JsonReader().parse(text));
                result = json.toJson(value, flags.contains("k") ? null : type, element);
            }catch(Exception e){
                result = error(e);
            }
            cases.add("[" + quote(flags) + ", " + quote(type.getName()) + ", " + (element == null ? "null" : quote(element.getName()))
                + ",\n   " + quote(text) + ",\n   " + quote(result) + "]");
        }

        List<String> fields = new ArrayList<>();
        JsonValue data = new JsonReader().parse("{i: 21, other: 22, names: [a, 1], bad: x}");
        Sample made = new Sample();
        Json json = settings("");
        fields.add(run("readField i", () -> { json.readField(made, "i", data); return "" + made.i; }));
        fields.add(run("readField i other", () -> { json.readField(made, "i", "other", data); return "" + made.i; }));
        fields.add(run("readField names", () -> { json.readField(made, "names", data); return made.names.toString(); }));
        fields.add(run("readField missing", () -> { json.readField(made, "missing", data); return ""; }));
        fields.add(run("readField i bad", () -> { json.readField(made, "i", "bad", data); return ""; }));
        fields.add(run("readField d", () -> { json.readField(made, "d", data); return "" + made.d; }));
        fields.add(run("writeField", () -> {
            java.io.StringWriter out = new java.io.StringWriter();
            json.setWriter(new JsonWriter(out));
            json.writeObjectStart();
            json.writeField(made, "i");
            json.writeField(made, "s", "text");
            json.writeObjectEnd();
            return out.toString();
        }));
        fields.add(run("writeField missing", () -> { json.writeField(made, "missing"); return ""; }));
        fields.add(run("copyFields", () -> {
            SubSample from = new SubSample(), to = new SubSample();
            from.i = 40; from.extra = 41; from.hidden(42);
            json.copyFields(from, to);
            return json.toJson(to, SubSample.class);
        }));

        List<String> exceptions = new ArrayList<>();
        SerializationException cause = new SerializationException(new java.io.IOException("gone"));
        exceptions.add(quote(cause.getMessage()));
        exceptions.add(quote(cause.toString()));
        cause.addTrace("here");
        cause.addTrace("there");
        exceptions.add(quote(cause.getMessage()));
        exceptions.add(quote(cause.toString()));
        SerializationException bare = new SerializationException();
        exceptions.add(quote(bare.toString()));
        bare.addTrace("here");
        exceptions.add(quote(bare.toString()));

        return "{\n\"classes\": {\n" + String.join(",\n", classes) + "\n},\n\"defaults\": {\n" + String.join(",\n", defaults)
            + "\n},\n\"cases\": [\n" + String.join(",\n", cases) + "\n],\n\"fields\": {\n" + String.join(",\n", fields)
            + "\n},\n\"exceptions\": [\n" + String.join(",\n", exceptions) + "\n]\n}\n";
    }

    interface Step{ String get() throws Exception; }

    static String run(String name, Step step){
        String result;
        try{
            result = step.get();
        }catch(Exception e){
            result = error(e);
        }
        return quote(name) + ": " + quote(result);
    }

    // Assets -------------------------------------------------------------------------------------------------------

    static final String[] TEXTS = {"", "a", "hello", "\u00e9\u20ac\ud83d\ude00", "x\ud800y", "0123456789".repeat(20)};

    static final String[] PROPERTIES = {
        "", "a", "a=b", "a = b ", "a : b=c", "a b c", "  a  b", "=b", ":", "a=", "a", "#c\na=b", "!c\r\na=b\r\nc=d", " #c=1",
        "a\\ b=c", "a\\=b=c", "a=\\ b", "a=b\\\n   c", "a=b\\\r\n   c", "a=b\\\r   c", "a=\\t\\n\\r\\f\\b\\q\\\\", "a=\\u0041\\u00e9x",
        "a=\\ud83d\\ude00", "a=\\u004", "a=\\u00zz", "a=\\u0041\nb=c", "a=b\\", "a\\", "a=1\na=2", "\n\n a=b\n\n", "a=\u00e9\u20ac\ud83d\ude00",
        "a\tb", "a\u3000b", "a\u00a0b=c", "a=b#c!d", "a#b=c", "a \\\n b", "a=\\\n\\\n b", "\\#a=b", "a b=c", "a  =  b", "\\u0041=b\\u", "a=b\fc", "\r", "#",
        "a \\=b", "key\\:x:y", "a=b\\\n#c\nd=e", "\\\na=b", "\u001ca=b"
    };

    static final String[][] PAIRS = {
        {null, "", "a", "b"}, {"note", "", "a b", " c d"}, {"two\nlines", "", "a=b:c#d!e", "=:#!"},
        {"\r\nx\r#y\n!z\u20ac\n", "", "\t\n\r\f\\", "\t\n\r\f\\"}, {"\u00e9\ud83d\ude00", "", "\u00e9\u20ac", "\ud83d\ude00\u007f\u0001"},
        {"\u20ac", "u", "\u00e9\u20ac", "\ud83d\ude00\u007f\u0001~ x"}, {"", "u", "", ""}
    };

    static String hex(byte[] bytes){
        StringBuilder b = new StringBuilder();
        for(byte v : bytes) b.append(String.format("%02x", v));
        return b.toString();
    }

    static String describe(DataAsset asset) throws Exception{
        java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
        asset.write(new java.io.DataOutputStream(out));
        DataAsset back = asset.getType().create();
        back.setPath(asset.path);
        back.read(new java.io.DataInputStream(new java.io.ByteArrayInputStream(out.toByteArray())));
        java.io.ByteArrayOutputStream again = new java.io.ByteArrayOutputStream();
        back.write(new java.io.DataOutputStream(again));
        if(!Arrays.equals(out.toByteArray(), again.toByteArray())) throw new IllegalStateException("not a round trip: " + asset);
        return list(List.of(quote(asset.getClass().getSimpleName()), quote(asset.path), quote(asset.name), quote(asset.getFullPath()),
            quote(asset.toString()), quote(asset.stringHash), "" + asset.isCached(), "" + asset.isAlwaysEmbedded(), quote(hex(out.toByteArray()))));
    }

    static String assets() throws Exception{
        java.nio.file.Path temp = java.nio.file.Files.createTempDirectory("rodustry");
        Vars.assetCacheDirectory = new arc.files.Fi(temp.toFile());
        Vars.assetCache = new DataAssetCache();

        List<String> map = new ArrayList<>(), white = new ArrayList<>(), hashes = new ArrayList<>(), load = new ArrayList<>(), store = new ArrayList<>();
        //ClassMap is an ObjectMap, whose order the port's shares
        for(var e : ClassMap.classes.entries()) map.add(list(List.of(quote(e.key), quote(e.value.getName()))));
        for(int c = 0; c < 0x10000; c++) if(Character.isWhitespace((char)c)) white.add("" + c);
        for(String t : TEXTS) hashes.add(list(List.of(quote(t), quote(DataAssetCache.encodeHash(Strings.sha256(t))))));
        for(String t : PROPERTIES){
            String result;
            try{
                ObjectMap<String, String> into = new ObjectMap<>();
                arc.util.io.PropertiesUtils.load(into, new java.io.StringReader(t));
                List<String> pairs = new ArrayList<>();
                for(String key : into.keys().toSeq().sort()) pairs.add(list(List.of(quote(key), quote(into.get(key)))));
                result = list(pairs);
            }catch(Exception e){
                result = quote(e.toString());
            }
            load.add(list(List.of(quote(t), result)));
        }
        for(String[] c : PAIRS){
            java.io.StringWriter out = new java.io.StringWriter();
            arc.util.io.PropertiesUtils.store(ObjectMap.of(c[2], c[3]), out, c[0], c[1].equals("u"));
            store.add(list(List.of(quote(c[0]), "" + c[1].equals("u"), list(List.of(quote(c[2]), quote(c[3]))), quote(out.toString()))));
        }

        Seq<DataAsset> all = new Seq<>();
        PatchAsset patch = new PatchAsset("{a: 1}");
        patch.setPath("b\\patch.one.json");
        PatchAsset parsed = new PatchAsset("x");
        parsed.setPath("a.json");
        parsed.json = new JsonReader().parse("{b: {c: 1, d: [1, 2]}, e: text}");
        ContentAsset block = new ContentAsset("dir/wall.json", ContentType.block, "health: \u00e9");
        ContentAsset item = new ContentAsset("zinc.hjson", ContentType.item, "{}");
        BundleAsset bundle = new BundleAsset();
        bundle.setPath("bundle_fr.properties");
        bundle.updateData("a=b\nc=d".getBytes(StandardCharsets.UTF_8));
        ImageAsset image = new ImageAsset();
        image.setPath("generated/x/wall.png");
        image.updateData(new byte[]{1, 2, -3});
        ImageAsset missing = new ImageAsset("other.png", Strings.sha256("nothing"));
        SoundAsset sound = new SoundAsset();
        sound.setPath("noext");
        sound.updateData(new byte[]{1, 2, -3});
        MusicAsset music = new MusicAsset();
        music.setPath("a/b/c.ogg");
        music.updateData(new byte[300]);
        all.add(music, sound, image, bundle);
        all.add(item, block, patch, parsed);
        List<String> described = new ArrayList<>();
        for(DataAsset a : all) described.add(describe(a));
        List<String> sorted = new ArrayList<>();
        all.add(missing);
        all.sort();
        for(DataAsset a : all) sorted.add(quote(a.path));
        bundle.tryLoadCache();

        return "{\n\"classMap\": [\n" + String.join(",\n", map) + "\n],\n\"whitespace\": " + list(white) + ",\n\"hashes\": [\n"
            + String.join(",\n", hashes) + "\n],\n\"load\": [\n" + String.join(",\n", load) + "\n],\n\"store\": [\n" + String.join(",\n", store)
            + "\n],\n\"assets\": [\n" + String.join(",\n", described) + "\n],\n\"sorted\": " + list(sorted)
            + ",\n\"hashData\": " + list(List.of(quote(block.hashData()), quote(item.hashData())))
            + ",\n\"bundle\": " + quote(bundle.cachedBundle.toString())
            + ",\n\"missing\": " + list(List.of("" + missing.isCached(), quote(missing.stringHash), quote(run("x", () -> { missing.getCacheFileNoNull(); return ""; }))))
            + ",\n\"paths\": " + list(List.of("" + DataAsset.validPath("a/b.png"), "" + DataAsset.validPath("a/../b"), "" + DataAsset.validPath("a\\.\\b"), "" + DataAsset.validPath("a..b/")))
            + "\n}\n";
    }

    /** One of each PartProgress operation. */
    static final String[] PROGRESS = {
        "0.25", "warmup", "{type: 'warmup'}", "{type: 'reload', op: 'inv'}", "{type: 'reload', operation: 'slope'}", "{type: 'heat', op: 'clamp'}", "{type: 'reload', op: 'delay', amount: 0.2}",
        "{type: 'smoothReload', op: 'sustain', offset: 0.1, grow: 0.3, sustain: 0.2}", "{type: 'smoothReload', op: 'sustain', sustain: 0.2}", "{type: 'charge', op: 'shorten', amount: 0.4}",
        "{type: 'recoil', op: 'compress', start: 0.2, end: 0.9}", "{type: 'life', op: 'add', amount: -0.3}", "{type: 'life', op: 'add', other: 'recoil'}", "{type: 'warmup', op: 'blend', other: 'heat', amount: 0.3}",
        "{type: 'warmup', op: 'mul', amount: 3}", "{type: 'warmup', op: 'mul', other: {type: 'heat', op: 'inv'}}", "{type: 'reload', op: 'min', other: 0.4}", "{type: 'reload', op: 'sin', scl: 3, mag: 2}",
        "{type: 'reload', op: 'sin', offset: 4, scl: 3, mag: 2}", "{type: 'reload', op: 'absin', scl: 3, mag: 2}", "{type: 'heat', op: 'mod', amount: 0.2}", "{type: 'heat', op: 'loop', time: 0.4}",
        "{type: 'reload', op: 'curve', interp: 'pow3Out'}", "{type: 'reload', op: 'curve', offset: 0.1, duration: 0.6}",
        "{type: 'reload', operations: [{op: 'inv'}, {operation: 'mul', amount: 2}, {op: 'clamp'}, {op: 'curve', interp: 'smooth'}]}", "{type: 'reload', ops: []}", "{type: 'heat', op: 'compress', start: 1}"
    };

    static String progress(){
        Json json = new ContentParser().getJson();
        List<String> all = new ArrayList<>();
        for(String text : PROGRESS){
            String result;
            try{
                DrawPart.PartProgress p = json.fromJson(DrawPart.PartProgress.class, Jval.read(text).toString(Jval.Jformat.plain));
                List<String> values = new ArrayList<>();
                for(int i = 0; i < 8; i++){
                    DrawPart.params.set(i / 7f, 1f - i / 9f, i / 8f, 0.1f + i / 10f, 0.9f - i / 8f, i * i / 49f, 0f, 0f, 0f);
                    DrawPart.params.life = i / 6f;
                    values.add(quote(Float.toString(p.get(DrawPart.params))));
                }
                result = list(values);
            }catch(RuntimeException e){
                result = quote(unhashed(e.toString()));
            }
            all.add(list(List.of(quote(text), result)));
        }
        return "[\n" + String.join(",\n", all) + "\n]\n";
    }

    // Locales ------------------------------------------------------------------------------------------------------

    static final String LOCALES = "{fr: {a: 'un @', b: '@ et @', 'only fr': x}, en: {a: 'one @', c: '@@', d: none}, de: {}, xx: {a: 3, e: null}}";
    static final String[] KEYS = {"a", "b", "c", "d", "e", "only fr", "game", "nothing"};

    static final String[][] BUNDLES = {
        {"bundle.properties", "a=new a\nd=new d"}, {"bundle_fr.properties", "b=nouveau"}, {"bundle_fr.properties", "b=plus nouveau\ne=\u00e9"},
        {"bundle_de.properties", "a=neu"}, {"bundle_fr.properties", "f=1\ng=\\u00zz"}
    };

    static String pairs(ObjectMap<String, String> map){
        List<String> pairs = new ArrayList<>();
        for(String key : map.keys().toSeq().sort()) pairs.add(list(List.of(quote(key), quote(map.get(key)))));
        return list(pairs);
    }

    static String chainOf(I18NBundle bundle){
        List<String> all = new ArrayList<>();
        for(; bundle != null; bundle = bundle.getParent()) all.add(list(List.of(quote(bundle.getLocale().toString()), pairs(bundle.getProperties()))));
        return list(all);
    }

    static String locales() throws Exception{
        Settings settings = Core.settings;
        I18NBundle bundle = Core.bundle;
        Locale locale = Locale.getDefault();
        Core.settings = new Settings();
        Locale.setDefault(new Locale("fr"));

        //MapLocales
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.getProperties().put("game", "the game's");
        mindustry.type.MapLocales map = new Json().fromJson(mindustry.type.MapLocales.class, Jval.read(LOCALES).toString(Jval.Jformat.plain));
        mindustry.type.MapLocales copy = map.copy();
        copy.get("en").put("a", "changed");
        copy.remove("fr");
        List<String> reads = new ArrayList<>();
        for(String to : new String[]{"fr", "en", "de", "xx", "none", "default"}){
            Core.settings.put("locale", to);
            for(String key : KEYS){
                reads.add(list(List.of(quote(to), quote(key), quote(mindustry.type.MapLocales.currentLocale()), "" + map.containsProperty(key), quote(map.getProperty(key)),
                    run("0", () -> map.getFormatted(key)).substring(5), run("1", () -> map.getFormatted(key, "x@", 2)).substring(5))));
            }
        }

        //DataBundleLoader
        java.nio.file.Path temp = java.nio.file.Files.createTempDirectory("rodustry");
        java.nio.file.Files.writeString(temp.resolve("bundle.properties"), "a=root a\nb=root b");
        java.nio.file.Files.writeString(temp.resolve("bundle_fr.properties"), "a=fr a");
        Vars.assetCacheDirectory = new arc.files.Fi(temp.resolve("cache").toFile());
        Vars.assetCache = new DataAssetCache();
        Core.bundle = I18NBundle.createBundle(new arc.files.Fi(temp.resolve("bundle").toFile()), new Locale("fr"));
        Seq<BundleAsset> assets = new Seq<>();
        for(String[] b : BUNDLES){
            BundleAsset asset = new BundleAsset();
            asset.setPath(b[0]);
            asset.updateData(b[1].getBytes(StandardCharsets.UTF_8));
            assets.add(asset);
        }
        BundleAsset missing = new BundleAsset();
        missing.setPath("bundle.properties");
        missing.setHash(Strings.sha256("nothing"));
        assets.add(missing);
        Log.LogHandler logger = Log.logger;
        List<String> log = new ArrayList<>();
        Log.logger = (level, text) -> log.add(quote(Log.removeColors(text).split("\n")[0]));
        DataBundleLoader loader = new DataBundleLoader();
        loader.load(new Seq<>());
        String before = chainOf(Core.bundle);
        loader.load(assets);
        String after = chainOf(Core.bundle);
        loader.unload();
        String unloaded = chainOf(Core.bundle);
        Log.logger = logger;

        //DataAssetType.localized
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.getProperties().put("asset.image", "Image");
        List<String> kinds = new ArrayList<>(), types = new ArrayList<>();
        for(DataAssetType type : DataAssetType.all) kinds.add(quote(type.localized()));
        for(ContentType type : ContentType.all) types.add(quote(type.contentClass == null ? null : type.contentClass.getName()));

        Core.settings = settings;
        Core.bundle = bundle;
        Locale.setDefault(locale);
        return "{\n\"text\": " + quote(LOCALES) + ",\n\"json\": " + quote(new Json().toJson(map)) + ",\n\"copy\": " + quote(new Json().toJson(copy))
            + ",\n\"reads\": [\n" + String.join(",\n", reads) + "\n],\n\"before\": " + before + ",\n\"after\": " + after + ",\n\"unloaded\": " + unloaded
            + ",\n\"log\": " + list(log) + ",\n\"localized\": " + list(kinds) + ",\n\"contentClasses\": " + list(types) + "\n}\n";
    }
}
