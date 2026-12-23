// Rodustry: original file (GPL-3.0).
// The content extractor (docs/PLAN.md, M2). tools/extract/run.sh copies this into upstream Mindustry's own tests
// module and runs it there, so it starts Mindustry headless the way Mindustry's tests do. It then writes every
// content entry (items, liquids, status effects, blocks, unit types, bullets, weathers, planets, sectors, ...) to JSON
// twice: as constructed (after createBaseContent) and as initialized (after content.init()), under
// RODUSTRY_OUT/content/. The Luau port loads the
// constructed values, runs its own translation of init(), and must arrive at the initialized ones.
//
// Every object is written with its fields sorted by name. Values:
//   numbers, booleans, strings     as JSON. A float is written with Float.toString, the shortest text that reads back
//                                  to the same 32-bit value. NaN and infinities are {"$float": "NaN"} and the like.
//                                  A double is {"$double": "<Double.toString>"}, so a reader can tell it from a float.
//   enums                          {"$enum": "NAME", "$of": "<the enum's class>"}
//   content                        {"$ref": "<type>/<name>"}, or {"$ref": "<type>#<id>"} for unnamed content
//   colors                         {"$color": "rrggbbaa"}, which Color.valueOf reads back. A color with a component
//                                  that text rounds (not a whole number of 255ths) also has "rgba": [r, g, b, a].
//                                  One that a static field of Color or Pal holds, or that is a team's own, has that as
//                                  "static": "mindustry.graphics.Pal.heal". Any other that more than one field holds has
//                                  "shared", a number that is the same in every entry of the dump that has that object.
//   classes                        {"$javaclass": "<name>"}: a java.lang.Class value
//   shared instances               {"$static": "<class>.<field>"}: an object (not content, an effect, a color, an enum,
//                                  a collection or an array) that a public static field of its own class or a
//                                  superclass holds, by identity: BuildVisibility.shown, CacheLayer.normal
//   sounds and music               {"$static": "mindustry.gen.Sounds.<name>"} or mindustry.gen.Musics', and a RandomSound
//                                  {"$class": "arc.audio.RandomSound", "sounds": [...]}
//   textures, fonts, UI            {"$asset": "<class>"}: rendering state, not ported as data (a Blending is $static)
//   lambdas                        {"$lambda": "<class that declares it>"}: behavior, ported by hand. An Interp or a
//                                  part's PartProgress that upstream names also has "$fn", which function it is: the
//                                  constant's name ("slope", "warmup"), or a list of the method that made it and what
//                                  it was given: ["delay", {"$lambda": ..., "$fn": "warmup"}, 0.5]. One that upstream
//                                  doesn't name has "$held" instead, the numbers it captured, if there are any.
//   random generators              {"$rand": true}: arc.math.Rand seeds itself from the clock; its state is not data
//   effects                        {"$effect": <id>}, written in full in effect.json
//   tech tree nodes                {"$tech": <index in TechTree.all>}, written in full in techtree.json
//   lists, arrays, Seq, sets       JSON arrays; maps are {"$map": [[key, value], ...]}. Hash-ordered sets and maps are
//                                  sorted by key (content by its ref), so two runs write the same bytes.
//   other objects                  {"$class": "<class>", "$anon": true if anonymous, <fields>}. An anonymous class
//                                  also has "$extends", its superclass, and "$overrides", the methods it declares,
//                                  sorted: those are ported by hand, and an empty list means it only sets fields. An object met again within the same
//                                  entry is {"$same": "<path where it was first written>"}, unless it is an Interp, which is
//                                  as good as a value. A field a subclass shadows
//                                  is written as "<name>@<declaring class>".
//
// A top-level entry also has "$field" where a static field holds it: "Blocks.scrapWall" (FIELD_HOLDERS lists the
// classes looked in), which is how the port names it.
//
// Each entry's own fields go one per line, so a regenerated dump diffs by field. tools/extract/run.sh runs the dump
// twice and fails unless both runs match.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.graphics.*;
import arc.math.*;
import arc.struct.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.content.*;
import mindustry.content.TechTree.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.part.DrawPart.*;
import mindustry.net.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

import static mindustry.Vars.*;

public class ContentDump{
    /** A guard against a structure that nests without end; reaching it fails the dump rather than truncate it. */
    static final int MAX_DEPTH = 64;

    /** The classes whose public static fields name content and effects ($field). */
    static final Class<?>[] FIELD_HOLDERS = {Items.class, Liquids.class, StatusEffects.class, Blocks.class,
        Bullets.class, UnitTypes.class, Weathers.class, Planets.class, SectorPresets.class, Fx.class,
        mindustry.ai.UnitCommand.class, mindustry.ai.UnitStance.class};

    /** Each content or effect a holder's static field refers to, by identity, and the first field that does. */
    static final IdentityHashMap<Object, String> FIELDS = new IdentityHashMap<>();

    static void findFields() throws IllegalAccessException{
        FIELDS.clear();
        for(Class<?> holder : FIELD_HOLDERS){
            for(Field f : holder.getDeclaredFields()){
                int mod = f.getModifiers();
                if(!Modifier.isStatic(mod) || !Modifier.isPublic(mod) || f.isSynthetic()) continue;
                Object v = f.get(null);
                if(v instanceof Content || v instanceof Effect) FIELDS.putIfAbsent(v, holder.getSimpleName() + "." + f.getName());
            }
        }
    }

    @Test
    public void dump() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path root = Paths.get(out);
        boolean[] done = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-dump").toFile()));
                    headless = true;
                    net = new Net(null);
                    tree = new FileTree();
                    Vars.init();
                    world = new World();
                    content.createBaseContent();
                    writeAll(root.resolve("content/constructed"));
                    add(logic = new Logic());
                    add(netServer = new NetServer());
                    content.init();
                    writeAll(root.resolve("content/initialized"));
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

    /** The static fields that hold a color, by identity. */
    static final IdentityHashMap<Color, String> COLOR_FIELDS = new IdentityHashMap<>();
    /** How many times the pass before met each other color, and the number of each that it met more than once. */
    static final IdentityHashMap<Color, Integer> COLOR_USES = new IdentityHashMap<>();
    static final IdentityHashMap<Color, Integer> COLOR_NUMBERS = new IdentityHashMap<>();
    /** Whether this pass only counts the colors' uses. */
    static boolean counting;

    static void findColors() throws Exception{
        COLOR_FIELDS.clear();
        for(Class<?> holder : new Class<?>[]{Color.class, mindustry.graphics.Pal.class}){
            for(Field f : holder.getDeclaredFields()){
                int mod = f.getModifiers();
                if(!Modifier.isStatic(mod) || !Modifier.isPublic(mod) || f.getType() != Color.class) continue;
                COLOR_FIELDS.putIfAbsent((Color)f.get(null), holder.getName() + "." + f.getName());
            }
        }
        for(mindustry.game.Team team : mindustry.game.Team.baseTeams){
            COLOR_FIELDS.putIfAbsent(team.color, "mindustry.game.Team." + team.name + ".color");
        }
    }

    static void writeAll(Path dir) throws Exception{
        COLOR_USES.clear();
        COLOR_NUMBERS.clear();
        counting = true;
        writePass(dir);
        counting = false;
        writePass(dir);
        // The recorders that use Writer write a color alone.
        COLOR_FIELDS.clear();
        COLOR_USES.clear();
    }

    static void writePass(Path dir) throws Exception{
        java.nio.file.Files.createDirectories(dir);
        findFields();
        findFunctions();
        findColors();
        Seq<Content>[] map = content.getContentMap();
        for(ContentType type : ContentType.all){
            Seq<Content> list = map[type.ordinal()];
            if(list == null || list.isEmpty()) continue;
            StringBuilder b = new StringBuilder();
            b.append("{\"type\": ").append(quote(type.name())).append(", \"entries\": [\n");
            for(int i = 0; i < list.size; i++){
                Content c = list.get(i);
                Writer w = new Writer();
                w.object(c, "", 0, true);
                b.append(w.out);
                b.append(i < list.size - 1 ? ",\n" : "\n");
            }
            b.append("]}\n");
            java.nio.file.Files.write(dir.resolve(type.name() + ".json"), b.toString().getBytes(StandardCharsets.UTF_8));
        }
        writeList(dir.resolve("effect.json"), "effect", Effect.all.list());
        writeList(dir.resolve("techtree.json"), "techtree", TechTree.all.list());
    }

    static void writeList(Path file, String type, List<?> list) throws Exception{
        StringBuilder b = new StringBuilder();
        b.append("{\"type\": ").append(quote(type)).append(", \"entries\": [\n");
        for(int i = 0; i < list.size(); i++){
            Writer w = new Writer();
            w.object(list.get(i), "", 0, true);
            b.append(w.out);
            b.append(i < list.size() - 1 ? ",\n" : "\n");
        }
        b.append("]}\n");
        java.nio.file.Files.write(file, b.toString().getBytes(StandardCharsets.UTF_8));
    }

    /** The key a hash-ordered collection is sorted by. */
    static String sortKey(Object o){
        if(o instanceof Content c) return ref(c);
        if(o instanceof Enum<?> e) return e.getDeclaringClass().getName() + "." + String.format("%08d", e.ordinal());
        if(o instanceof Number n) return String.format("%020d", n.longValue() - Long.MIN_VALUE / 2);
        return String.valueOf(o);
    }

    static void sortPairs(List<Object[]> pairs){
        pairs.sort(Comparator.comparing(p -> sortKey(p[0])));
    }

    static String lambdaName(Class<?> c){
        String n = c.getName();
        int at = n.indexOf("$$Lambda");
        return at >= 0 ? n.substring(0, at) : n;
    }

    /** The lambdas that constants of Interp and PartProgress hold, by identity, and each constant's name. */
    static final IdentityHashMap<Object, String> CONSTANTS = new IdentityHashMap<>();
    /** The methods that make a PartProgress, by the class of the lambda they return: each expression has a class of its own. */
    static final Map<Class<?>, Maker> MAKERS = new HashMap<>();

    /** A method that makes a lambda, and the field of the lambda that holds each of its arguments. */
    record Maker(String name, Field[] held){}

    static void findFunctions() throws ReflectiveOperationException{
        MAKERS.clear();
        for(Class<?> type : new Class<?>[]{Interp.class, PartProgress.class}){
            for(Field f : type.getDeclaredFields()){
                Object o = f.get(null);
                if(o != null && isLambda(o.getClass())) CONSTANTS.putIfAbsent(o, f.getName());
            }
        }
        List<Method> methods = new ArrayList<>(List.of(Class.forName("mindustry.entities.part.DrawPart$CompatFix").getDeclaredMethods()));
        methods.add(PartProgress.class.getDeclaredMethod("constant", float.class));
        for(Method m : methods){
            if(!Modifier.isStatic(m.getModifiers()) || m.isSynthetic()) continue;
            //arguments that differ from each other, to find each among what the lambda holds
            Object[] args = new Object[m.getParameterCount()];
            for(int i = 0; i < args.length; i++){
                float value = 0.125f * (i + 1);
                Class<?> type = m.getParameterTypes()[i];
                args[i] = type == float.class ? (Object)value : type == PartProgress.class ? (PartProgress)(p -> value) :
                    type == Interp.class ? (Interp)(a -> value) : (PartFunc)(a, b) -> value;
            }
            m.setAccessible(true);
            Object made = m.invoke(null, args);
            Field[] held = new Field[args.length];
            for(Field f : made.getClass().getDeclaredFields()){
                f.setAccessible(true);
                for(int i = 0; i < args.length; i++) if(args[i].equals(f.get(made))) held[i] = f;
            }
            if(Arrays.asList(held).contains(null)) throw new IllegalStateException("an argument of " + m + " isn't held by what it makes");
            if(MAKERS.put(made.getClass(), new Maker(m.getName(), held)) != null) throw new IllegalStateException(m + " makes another method's lambda");
        }
    }

    static String ref(Content c){
        String type = c.getContentType().name();
        if(c instanceof MappableContent m) return type + "/" + m.name;
        return type + "#" + c.id;
    }

    static String quote(String s){
        StringBuilder b = new StringBuilder("\"");
        for(int i = 0; i < s.length(); i++){
            char ch = s.charAt(i);
            switch(ch){
                case '"' -> b.append("\\\"");
                case '\\' -> b.append("\\\\");
                case '\n' -> b.append("\\n");
                case '\r' -> b.append("\\r");
                case '\t' -> b.append("\\t");
                default -> {
                    if(ch < 0x20) b.append(String.format("\\u%04x", (int)ch));
                    else b.append(ch);
                }
            }
        }
        return b.append('"').toString();
    }

    static boolean isAsset(Class<?> c){
        String n = c.getName();
        if(c == Color.class || c == Blending.class) return false;
        return n.startsWith("arc.graphics.") || n.startsWith("arc.audio.") || n.startsWith("arc.scene.")
            || n.startsWith("arc.freetype.") || n.startsWith("arc.assets.") || n.startsWith("mindustry.graphics.g3d.");
    }

    /** Whether Color.valueOf(color.toString()) gives this component back: a whole number of 255ths, as toString truncates. */
    static boolean byteExact(float f){
        return (int)(f * 255) / 255f == f;
    }

    /** Whether v is an object the dump writes field by field: not an array, a collection or a map. */
    static boolean isPlainObject(Object v){
        return !v.getClass().isArray() && !(v instanceof Iterable<?>) && !(v instanceof Map<?, ?>)
            && !(v instanceof IntSeq) && !(v instanceof FloatSeq) && !(v instanceof IntSet) && !(v instanceof IntIntMap);
    }

    /** The objects each class's public static fields (its own and its superclasses') hold, by identity. */
    static final Map<Class<?>, IdentityHashMap<Object, String>> STATICS = new HashMap<>();

    /** The public static field of v's class or a superclass that holds v, as "Class.field", or null. */
    static String staticName(Object v){
        return STATICS.computeIfAbsent(v.getClass(), k -> {
            IdentityHashMap<Object, String> names = new IdentityHashMap<>();
            for(Class<?> s = k; s != null && s != Object.class; s = s.getSuperclass()){
                for(Field f : s.getDeclaredFields()){
                    int mod = f.getModifiers();
                    if(!Modifier.isStatic(mod) || !Modifier.isPublic(mod) || f.isSynthetic() || f.getType().isPrimitive()) continue;
                    try{
                        Object o = f.get(null);
                        if(o != null && !(o instanceof String)) names.putIfAbsent(o, s.getName() + "." + f.getName());
                    }catch(Throwable t){
                        //not readable: no name from it
                    }
                }
            }
            return names;
        }).get(v);
    }

    /** Every sound's and piece of music's field, by identity. */
    static final IdentityHashMap<Object, String> AUDIO = new IdentityHashMap<>();

    /** The field of Sounds or Musics that holds v, as "Class.field", or null. */
    static String audioName(Object v){
        if(AUDIO.isEmpty()){
            for(Class<?> holder : new Class<?>[]{mindustry.gen.Sounds.class, mindustry.gen.Musics.class}){
                for(Field f : holder.getDeclaredFields()){
                    if(!Modifier.isStatic(f.getModifiers()) || !Modifier.isPublic(f.getModifiers())) continue;
                    try{
                        AUDIO.put(f.get(null), holder.getName() + "." + f.getName());
                    }catch(IllegalAccessException e){
                        throw new IllegalStateException(e);
                    }
                }
            }
        }
        return AUDIO.get(v);
    }

    static boolean isLambda(Class<?> c){
        return c.isSynthetic() || c.getName().contains("$$Lambda") || c.isHidden();
    }

    /** A field and the key it is written under: its name, or name@DeclaringClass for a field a subclass shadows. */
    record Slot(String key, Field field){}

    static List<Slot> fields(Class<?> c){
        List<Slot> all = new ArrayList<>();
        Set<String> names = new HashSet<>();
        for(Class<?> k = c; k != null && k != Object.class; k = k.getSuperclass()){
            for(Field f : k.getDeclaredFields()){
                int mod = f.getModifiers();
                if(Modifier.isStatic(mod) || Modifier.isTransient(mod) || f.isSynthetic()) continue;
                String key = names.add(f.getName()) ? f.getName() : f.getName() + "@" + k.getName();
                all.add(new Slot(key, f));
            }
        }
        all.sort(Comparator.comparing(Slot::key));
        return all;
    }

    static class Writer{
        final StringBuilder out = new StringBuilder();
        final IdentityHashMap<Object, String> seen = new IdentityHashMap<>();

        /** The numbers a lambda captured: its own, or the ones that the anonymous object it was made in did. */
        static void numbers(Object v, List<Object> held) throws IllegalAccessException{
            for(Field f : v.getClass().getDeclaredFields()){
                if(!f.isSynthetic() && !v.getClass().isHidden() || Modifier.isStatic(f.getModifiers())) continue;
                f.setAccessible(true);
                Object o = f.get(v);
                if(o instanceof Number) held.add(o);
                else if(isLambda(v.getClass()) && o != null && o.getClass().isAnonymousClass()) numbers(o, held);
            }
        }

        /** Writes which function a lambda is, if upstream names it, and if not, what a hand-written one captured. */
        void function(Object v, String path, int depth){
            String constant = CONSTANTS.get(v);
            Maker maker = MAKERS.get(v.getClass());
            if(constant != null){
                out.append(", \"$fn\": ").append(quote(constant));
            }else if(maker != null){
                int n = 0;
                out.append(", \"$fn\": [").append(quote(maker.name));
                for(Field f : maker.held){
                    out.append(", ");
                    try{
                        value(f.get(v), path + "(" + n++ + ")", depth + 1);
                    }catch(IllegalAccessException e){
                        throw new IllegalStateException(e);
                    }
                }
                out.append(']');
            }else if(v instanceof Interp || v instanceof PartProgress){
                List<Object> held = new ArrayList<>();
                try{
                    numbers(v, held);
                }catch(IllegalAccessException e){
                    throw new IllegalStateException(e);
                }
                if(!held.isEmpty()){
                    out.append(", \"$held\": [");
                    for(int i = 0; i < held.size(); i++){
                        if(i > 0) out.append(", ");
                        value(held.get(i), path, depth + 1);
                    }
                    out.append(']');
                }
            }
        }

        void value(Object v, String path, int depth){
            if(v == null){ out.append("null"); return; }
            Class<?> c = v.getClass();
            if(v instanceof Boolean || v instanceof Integer || v instanceof Long || v instanceof Short || v instanceof Byte){
                out.append(v);
            }else if(v instanceof Float f){
                if(f.isNaN() || f.isInfinite()) out.append("{\"$float\": ").append(quote(f.toString())).append('}');
                else out.append(Float.toString(f));
            }else if(v instanceof Double d){
                out.append("{\"$double\": ").append(quote(d.toString())).append('}');
            }else if(v instanceof Character ch){
                out.append(quote(String.valueOf(ch)));
            }else if(v instanceof String s){
                out.append(quote(s));
            }else if(v instanceof Class<?> k){
                out.append("{\"$javaclass\": ").append(quote(k.getName())).append('}');
            }else if(v instanceof Enum<?> e){
                out.append("{\"$enum\": ").append(quote(e.name())).append(", \"$of\": ")
                    .append(quote(e.getDeclaringClass().getName())).append('}');
            }else if(v instanceof Content ct && depth > 0){
                out.append("{\"$ref\": ").append(quote(ref(ct))).append('}');
            }else if(v instanceof Color col){
                out.append("{\"$color\": ").append(quote(col.toString()));
                if(!byteExact(col.r) || !byteExact(col.g) || !byteExact(col.b) || !byteExact(col.a)){
                    out.append(", \"rgba\": [").append(Float.toString(col.r)).append(", ").append(Float.toString(col.g))
                        .append(", ").append(Float.toString(col.b)).append(", ").append(Float.toString(col.a)).append(']');
                }
                String field = COLOR_FIELDS.get(col);
                if(field != null){
                    out.append(", \"static\": ").append(quote(field));
                }else if(counting){
                    COLOR_USES.merge(col, 1, Integer::sum);
                }else if(COLOR_USES.getOrDefault(col, 0) > 1){
                    out.append(", \"shared\": ").append(COLOR_NUMBERS.computeIfAbsent(col, k -> COLOR_NUMBERS.size()));
                }
                out.append('}');
            }else if(v instanceof arc.audio.RandomSound s){
                out.append("{\"$class\": \"arc.audio.RandomSound\", \"sounds\": ");
                value(s.sounds, path + ".sounds", depth + 1);
                out.append('}');
            }else if(audioName(v) != null){
                out.append("{\"$static\": ").append(quote(audioName(v))).append('}');
            }else if(isAsset(c)){
                out.append("{\"$asset\": ").append(quote(c.getName())).append('}');
            }else if(isLambda(c)){
                out.append("{\"$lambda\": ").append(quote(lambdaName(c)));
                function(v, path, depth);
                out.append('}');
            }else if(v instanceof arc.math.Rand){
                out.append("{\"$rand\": true}");
            }else if(v instanceof Effect e && depth > 0){
                out.append("{\"$effect\": ").append(e.id).append('}');
            }else if(v instanceof TechNode n && depth > 0){
                int index = TechTree.all.indexOf(n, true);
                if(index < 0) throw new IllegalStateException("tech node outside TechTree.all at " + path);
                out.append("{\"$tech\": ").append(index).append('}');
            }else if(depth > 0 && isPlainObject(v) && staticName(v) != null){
                out.append("{\"$static\": ").append(quote(staticName(v))).append('}');
            }else if(depth >= MAX_DEPTH){
                throw new IllegalStateException("nested past " + MAX_DEPTH + " levels at " + path + " (" + c.getName() + ")");
            }else if(seen.containsKey(v) && !(v instanceof Interp)){
                out.append("{\"$same\": ").append(quote(seen.get(v))).append('}');
            }else if(c.isArray()){
                seen.put(v, path);
                out.append('[');
                int n = Array.getLength(v);
                for(int i = 0; i < n; i++){
                    if(i > 0) out.append(", ");
                    value(Array.get(v, i), path + "[" + i + "]", depth + 1);
                }
                out.append(']');
            }else if(v instanceof Seq<?> s){
                seen.put(v, path);
                list(s.list(), path, depth);
            }else if(v instanceof IntSeq s){
                out.append(Arrays.toString(s.toArray()));
            }else if(v instanceof FloatSeq s){
                value(s.toArray(), path, depth);
            }else if(v instanceof ObjectSet<?> s){
                seen.put(v, path);
                List<Object> items = new ArrayList<>();
                for(Object o : s) items.add(o);
                if(!(v instanceof OrderedSet)) items.sort(Comparator.comparing(ContentDump::sortKey));
                list(items, path, depth);
            }else if(v instanceof ObjectMap<?, ?> m){
                seen.put(v, path);
                List<Object[]> pairs = new ArrayList<>();
                for(ObjectMap.Entry<?, ?> e : m) pairs.add(new Object[]{e.key, e.value});
                if(!(v instanceof OrderedMap)) sortPairs(pairs);
                map(pairs, path, depth);
            }else if(v instanceof ObjectFloatMap<?> m){
                seen.put(v, path);
                List<Object[]> pairs = new ArrayList<>();
                for(ObjectFloatMap.Entry<?> e : m) pairs.add(new Object[]{e.key, e.value});
                sortPairs(pairs);
                map(pairs, path, depth);
            }else if(v instanceof ObjectIntMap<?> m){
                seen.put(v, path);
                List<Object[]> pairs = new ArrayList<>();
                for(ObjectIntMap.Entry<?> e : m) pairs.add(new Object[]{e.key, e.value});
                sortPairs(pairs);
                map(pairs, path, depth);
            }else if(v instanceof IntIntMap m){
                seen.put(v, path);
                List<Object[]> pairs = new ArrayList<>();
                for(IntIntMap.Entry e : m) pairs.add(new Object[]{e.key, e.value});
                sortPairs(pairs);
                map(pairs, path, depth);
            }else if(v instanceof IntSet s){
                int[] items = s.iterator().toArray().toArray();
                Arrays.sort(items);
                out.append(Arrays.toString(items));
            }else if(v instanceof arc.struct.Queue<?> q){
                seen.put(v, path);
                List<Object> items = new ArrayList<>();
                for(Object o : q) items.add(o);
                list(items, path, depth);
            }else if(v instanceof Collection<?> col){
                seen.put(v, path);
                list(new ArrayList<>(col), path, depth);
            }else if(v instanceof Map<?, ?> m){
                seen.put(v, path);
                List<Object[]> pairs = new ArrayList<>();
                for(Map.Entry<?, ?> e : m.entrySet()) pairs.add(new Object[]{e.getKey(), e.getValue()});
                if(!(v instanceof LinkedHashMap) && !(v instanceof SortedMap)) sortPairs(pairs);
                map(pairs, path, depth);
            }else{
                object(v, path, depth, false);
            }
        }

        void list(List<?> items, String path, int depth){
            out.append('[');
            for(int i = 0; i < items.size(); i++){
                if(i > 0) out.append(", ");
                value(items.get(i), path + "[" + i + "]", depth + 1);
            }
            out.append(']');
        }

        void map(List<Object[]> pairs, String path, int depth){
            out.append("{\"$map\": [");
            for(int i = 0; i < pairs.size(); i++){
                if(i > 0) out.append(", ");
                out.append('[');
                value(pairs.get(i)[0], path + "{" + i + "}", depth + 1);
                out.append(", ");
                value(pairs.get(i)[1], path + "{" + i + "}", depth + 1);
                out.append(']');
            }
            out.append("]}");
        }

        void object(Object v, String path, int depth, boolean top){
            seen.put(v, path.isEmpty() ? "." : path);
            Class<?> c = v.getClass();
            String sep = top ? ",\n  " : ", ";
            out.append(top ? "{\n  " : "{").append("\"$class\": ").append(quote(c.getName()));
            if(c.isAnonymousClass()){
                out.append(sep).append("\"$anon\": true");
                out.append(sep).append("\"$extends\": ").append(quote(c.getSuperclass().getName()));
                TreeSet<String> methods = new TreeSet<>();
                for(Method m : c.getDeclaredMethods()){
                    if(!m.isSynthetic() && !m.isBridge()) methods.add(m.getName());
                }
                StringJoiner j = new StringJoiner(", ", "[", "]");
                for(String m : methods) j.add(quote(m));
                out.append(sep).append("\"$overrides\": ").append(j);
            }
            if(top && v instanceof Content ct){
                out.append(sep).append("\"$ref\": ").append(quote(ref(ct)));
            }
            if(top && FIELDS.containsKey(v)){
                out.append(sep).append("\"$field\": ").append(quote(FIELDS.get(v)));
            }
            if(top && v instanceof TechNode n){
                out.append(sep).append("\"$tech\": ").append(TechTree.all.indexOf(n, true));
            }
            for(Slot slot : fields(c)){
                Object fv;
                try{
                    slot.field().setAccessible(true);
                    fv = slot.field().get(v);
                }catch(Throwable t){
                    continue;
                }
                out.append(sep).append(quote(slot.key())).append(": ");
                value(fv, path + "." + slot.key(), depth + 1);
            }
            out.append(top ? "\n}" : "}");
        }
    }
}
