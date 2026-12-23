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
package rodustry;

import arc.graphics.*;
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

    static java.nio.file.Path dir;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);

        save("classes", classes());
        save("json", json());
        save("assets", assets());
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
            || (n.startsWith("arc.graphics.") && c != Color.class) || n.startsWith("mindustry.graphics.")
            || n.startsWith("mindustry.input.") || n.startsWith("mindustry.net.") || n.startsWith("arc.net.")
            || n.startsWith("arc.files.") || (n.startsWith("arc.struct.") && c != Seq.class) || Building.class.isAssignableFrom(c);
    }

    static String classes() throws Exception{
        TreeMap<String, Class<?>> all = new TreeMap<>();
        for(Class<?> c : packageClasses()) visit(c, all);
        for(Class<?> c : ClassMap.classes.values()) visit(c, all);
        for(Class<?> c : STATICS) visit(c, all);
        visit(Color.class, all);

        StringJoiner lines = new StringJoiner(",\n", "{\n", "\n}\n");
        for(Class<?> c : all.values()) lines.add(quote(c.getName()) + ": " + describe(c));
        return lines.toString();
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
}
