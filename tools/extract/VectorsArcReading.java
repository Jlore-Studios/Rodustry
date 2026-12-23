// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for what a second reading of arc/struct, arc/math, arc/util and arc/files next to the Java found
// different. Written to RODUSTRY_OUT/vectors/arcreading.json for tests/core/arc/SecondReading.spec.luau. Run it alone:
// RODUSTRY_OUT=/tmp/v sh tools/upstream-test.sh tools/extract/VectorsArcReading.java
//
// An error is "!" and its class, its message and its causes. A float is its bits.
// "texts": [text, what JsonReader makes of the string, and of a Reader of it where that differs, or null].
// "arrays": [text, each as...Array() of the array it holds]. "typed": [what made the value, each type it's then given:
// what each as...() gives]. "requires": [text, index, what require(index) gives]. "pretty": [text, columns, the text, and what goes to a Writer].
// "names": [a, b, whether JsonValue finds the child a by the name b, a.compareToIgnoreCase(b)]. "longs": [a long, asFloat's bits].
// "quotes": [text, each OutputType's quoteName and quoteValue]. "numbers": what a JsonWriter writes of each number with
// quoteLongValues off and on. "chars": Json's chars. "rand": [what was called, what it gave]. "bary": fromBarycoord into
// its own coordinates. "ubjson": [hex, what UBJsonReader makes of it]. "ubwritten": [text, hex of it as a value, a set and
// an array's item]. "utf8": [hex, what Base64Coder.decodeString and UBJsonReader make of those bytes]. "base64": [text,
// what decode gives with a CharMap, and with its table]. "calls": [what was done, what came of it], each once.
// "structs": the same, of arrays with nulls ("" is null), ranges past an array, and maps changed while they are read.
package rodustry;

import arc.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import arc.util.Timer;
import arc.util.io.*;
import arc.util.pooling.*;
import arc.util.serialization.*;
import arc.util.serialization.JsonValue.*;
import arc.util.serialization.JsonWriter.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsArcReading{
    static final java.util.Random r = new java.util.Random(191);

    interface Get{
        Object get() throws Exception;
    }

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path to = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(to);
        StringJoiner all = new StringJoiner(",\n", "{", "}\n");
        all.add("\"texts\": " + texts());
        all.add("\"arrays\": " + arrays());
        all.add("\"typed\": " + typed());
        all.add("\"requires\": " + requires());
        all.add("\"pretty\": " + pretty());
        all.add("\"names\": " + names());
        all.add("\"longs\": " + longs());
        all.add("\"quotes\": " + quotes());
        all.add("\"numbers\": " + numbers());
        all.add("\"chars\": " + chars());
        all.add("\"rand\": " + rand());
        all.add("\"bary\": " + bary());
        all.add("\"ubjson\": " + ubjson());
        all.add("\"ubwritten\": " + ubwritten());
        all.add("\"utf8\": " + utf8());
        all.add("\"base64\": " + base64());
        all.add("\"calls\": " + calls());
        all.add("\"structs\": " + structs());
        java.nio.file.Files.write(to.resolve("arcreading.json"), all.toString().getBytes(StandardCharsets.UTF_8));
    }

    static String str(String s){
        if(s == null) return "null";
        StringBuilder b = new StringBuilder("\"");
        for(char ch : s.toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static String row(Object... parts){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(Object o : parts) j.add(o instanceof String s ? str(s) : "" + o);
        return j.toString();
    }

    static StringJoiner rows(){
        return new StringJoiner(",\n", "[\n", "\n]");
    }

    static String attempt(Get get){
        try{
            return "" + get.get();
        }catch(Throwable t){
            StringBuilder b = new StringBuilder("!");
            for(int i = 0; t != null && i < 3; i++, t = t.getCause()){
                if(i > 0) b.append(" < ");
                b.append(t.getClass().getSimpleName()).append(": ").append(t.getMessage());
            }
            return b.toString();
        }
    }

    static String bits(float f){
        return String.format("%08x", Float.floatToRawIntBits(f));
    }

    static String tree(JsonValue v){
        if(v == null) return "none";
        StringBuilder b = new StringBuilder();
        if(v.name != null) b.append(v.name).append('=');
        b.append(v.type()).append('(');
        if(v.isValue()) b.append(v.asString());
        else for(JsonValue child : v) b.append(tree(child)).append(';');
        return b.append(')').toString();
    }

    static String texts(){
        List<String> all = new ArrayList<>(Arrays.asList("", "}", "]", "{a: }", "{a:}", "{a:  ,b:1}", "[1, ,2]", "[1,\n]", "[ ,]", "{a:\n}", "\"abc\\", "[1,\"x\\", "{\"a\\", "{\"a\\\"", "{a:\"b\\", "\"\\", "\"abc", "[\"abc",
            "/* abc", "{/* abc", "[1 /* a *", "/*/", "/", "[/", "[1/", "[1//", "// x", "[1]/*", "{a\u2007:1}", "[1\u2007]", "[1\u205f]", "[1\u00a0]", "[1\u202f]", "[1\u3000,2]", "{a:x\u205f}", "\\u12", "\"\\u12\"", "\"\\u12g4\"", "\"\\u0000\"", "\"\\u+123\"", "\"\\u-123\"", "\"\\q\"", "[\"\\\"]", "a\\", "[a\\]", "{\"a\":1}}", "[1]]", "[1] 2", "1 2", "{a:1 b:2}", "{:1}", "{a:-}", "{a:1e}", "{a:9223372036854775808}", "{a:1-2}", "{a:+5}", ":", ",", "{,}", "\ud83d", "[\"\ud83d\"]"));
        // an error far into a text, and with much after it
        for(int n : new int[]{31, 32, 33, 63, 64, 65, 200}) all.addAll(Arrays.asList("[" + "a\n".repeat(n / 2) + "}" + "b".repeat(n), " ".repeat(n) + "1".repeat(n) + "\n,2", "[" + "1,".repeat(n) + "}" + "\u00e9".repeat(n)));
        // a Reader's array: 1024 chars, twice as many once they are full
        for(int n : new int[]{1022, 1023, 1024, 1025, 2047, 2048}) all.add("\"" + "x".repeat(n - 2) + "\\");
        String chars = "{}[]:,,\"\"/*\\ \n\tab1.e-t\u2007\u205f\u00e9";
        while(all.size() < 4000){
            StringBuilder b = new StringBuilder(r.nextInt(3) == 0 ? "" : r.nextBoolean() ? "{" : "[");
            if(b.toString().equals("{") && r.nextBoolean()) b.append("a:");
            int n = r.nextInt(9);
            for(int i = 0; i < n; i++) b.append(chars.charAt(r.nextInt(chars.length())));
            if(r.nextInt(3) == 0) b.append(r.nextBoolean() ? "}" : "]");
            all.add(b.toString());
        }
        StringJoiner out = rows();
        for(String text : all){
            String s = attempt(() -> tree(new JsonReader().parse(text)));
            String read = attempt(() -> tree(new JsonReader().parse(new StringReader(text))));
            out.add(row(text, s, read.equals(s) ? null : read));
        }
        return out.toString();
    }

    static String joined(int n, java.util.function.IntFunction<String> get){
        StringJoiner j = new StringJoiner(",");
        for(int i = 0; i < n; i++) j.add(get.apply(i));
        return j.toString();
    }

    static String arrays(){
        String[] parts = {"1", "0", "007", "+5", "1.50", "0.0", "-0.0", "300", "-129", "70000", "1e3", "1e40", "9007199791611905", "4294967297", "true", "false", "null", "\"x\"", "\"\"", "\"12\"", "\"1.5\"", "\"TRUE\"", "\"true\"", "\"200\"", "\"40000\"", "[1]", "{a:1}", "\"\u00e9\"", "1.0"};
        StringJoiner out = rows();
        for(int n = 0; n < 400; n++){
            StringJoiner t = new StringJoiner(",", "[", "]");
            int count = n < parts.length ? 1 : r.nextInt(5);
            for(int i = 0; i < count; i++) t.add(parts[n < parts.length ? n : r.nextInt(parts.length)]);
            String text = t.toString();
            JsonValue v = new JsonReader().parse(text);
            out.add(row(text,
                attempt(() -> { String[] a = v.asStringArray(); return joined(a.length, i -> a[i]); }),
                attempt(() -> { float[] a = v.asFloatArray(); return joined(a.length, i -> bits(a[i])); }),
                attempt(() -> { double[] a = v.asDoubleArray(); return joined(a.length, i -> "" + a[i]); }),
                attempt(() -> { long[] a = v.asLongArray(); return joined(a.length, i -> "" + a[i]); }),
                attempt(() -> { int[] a = v.asIntArray(); return joined(a.length, i -> "" + a[i]); }),
                attempt(() -> { boolean[] a = v.asBooleanArray(); return joined(a.length, i -> "" + a[i]); }),
                attempt(() -> { byte[] a = v.asByteArray(); return joined(a.length, i -> "" + a[i]); }),
                attempt(() -> { short[] a = v.asShortArray(); return joined(a.length, i -> "" + a[i]); }),
                attempt(() -> { char[] a = v.asCharArray(); return joined(a.length, i -> "" + (int)a[i]); })));
        }
        return out.toString();
    }

    static void make(JsonValue v, int how){
        switch(how){
            case 0: v.set("12"); break;
            case 1: v.set(2.5, "2.50"); break;
            case 2: v.set(-7.25, null); break;
            case 3: v.set(9L, "009"); break;
            case 4: v.set(-3L, null); break;
            case 5: v.set(true); break;
            case 6: v.set(false); break;
            case 7: v.set((String)null); break;
        }
    }

    static String typed(){
        StringJoiner out = rows();
        // made by one, set by another (8: by none), and then said to be of each type
        for(int first = 0; first < 9; first++) for(int second = 0; second < 9; second++){
            JsonValue v = new JsonValue(ValueType.object);
            make(v, first);
            make(v, second);
            StringJoiner types = new StringJoiner(", ", "[", "]");
            for(ValueType type : ValueType.values()){
                v.setType(type);
                // a string that is null: Java's NullPointerException, whose message is the machine's
                boolean none = type == ValueType.stringValue && first != 0 && second != 0 && (first == 7 || first == 8 || first == 2 || first == 4 || first > 4) && !(second == 1 || second == 3);
                StringJoiner got = new StringJoiner("|");
                got.add(attempt(v::asString));
                if(!none && !(type == ValueType.stringValue && v.asString() == null)) got.add(attempt(() -> bits(v.asFloat()))).add(attempt(v::asDouble)).add(attempt(v::asLong)).add(attempt(v::asInt)).add(attempt(v::asBoolean)).add(attempt(v::asByte)).add(attempt(v::asShort)).add(attempt(() -> (int)v.asChar()));
                got.add(attempt(() -> v.toJson(OutputType.json)));
                types.add(str(got.toString()));
            }
            out.add("[" + first + ", " + second + ", " + types + "]");
        }
        return out.toString();
    }

    static String requires(){
        StringJoiner out = rows();
        for(String text : new String[]{"[]", "[1]", "[1,2]", "{a:1,b:2,c:3}"}) for(int i = -1; i < 6; i++){
            int index = i;
            JsonValue v = new JsonReader().parse(text);
            out.add(row(text, i, attempt(() -> tree(v.require(index)))));
        }
        return out.toString();
    }

    static String pretty() throws IOException{
        String[] parts = {"\u00e9\u00e9\u00e9\u00e9", "\ud83d\ude00\ud83d\ude00", "abcd", "12", "1.5", "\u4e2d\u6587", "]x", "x]", "true"};
        String[] bare = {"true", "false", "null", "12", "1.5"};
        StringJoiner out = rows();
        for(int n = 0; n < 200; n++){
            StringJoiner t = new StringJoiner(",", "{", "}");
            int count = 1 + r.nextInt(4);
            for(int i = 0; i < count; i++) t.add("\"" + parts[r.nextInt(parts.length)] + "\":" + (r.nextInt(4) == 0 ? "[\"" + parts[r.nextInt(parts.length)] + "\",\"" + parts[r.nextInt(parts.length)] + "\"]" : r.nextInt(3) == 0 ? bare[r.nextInt(bare.length)] : "\"" + parts[r.nextInt(parts.length)] + "\""));
            int columns = r.nextInt(50);
            String text = t.toString();
            OutputType type = OutputType.values()[n % 3];
            StringWriter written = new StringWriter();
            new JsonReader().parse(text).prettyPrint(type, written);
            out.add(row(text, columns, new JsonReader().parse(text).prettyPrint(type, columns), written.toString()));
        }
        return out.toString();
    }

    static String names(){
        String[] parts = {"a", "A", "a\ud801\udc00", "A\ud801\udc28z", "\ud801\udc28A", "\ud835\udc00", "\ud83a\udd00", "\ud83a\udd22", "\ud801a", "\ud800b", "\ud7ffb", "\udc00b", "\uffffb", "\uffff", "\uffff\udc00", "\ud800\udc00", "\udbff\udfff", "\udc00\udc00", "\ud7ff\udc00", "\ud801\ue000", "\ue000", "\ue000a", "\u00ff", "\u0100", "\u0178", "\u00e9", "\u00c9", "\u0131", "i", "I", "\u0130", "\u017f", "s", "S", "\u212a", "k", "\ud801\udc00", "\ud801\udc28", "\ud801\udc01", "\ud801", "\udc00", "\u03c3", "\u03c2", "\u03a3", "\u00df", "\u1e9e", "\ud83d\ude00", ""};
        StringJoiner out = rows();
        for(String a : parts) for(String b : parts){
            JsonValue v = new JsonValue(ValueType.object);
            v.addChild(a, new JsonValue("x"));
            out.add(row(a, b, v.has(b), a.compareToIgnoreCase(b)));
        }
        return out.toString();
    }

    static String longs(){
        StringJoiner out = rows();
        List<Long> all = new ArrayList<>(Arrays.asList(0L, 1L, -1L, 16777217L, 16777219L, 9007199791611905L, -9007199791611905L, 9007199791611904L, 9007199791611903L, Long.MAX_VALUE, Long.MIN_VALUE));
        while(all.size() < 300){
            // halfway between two floats, and beside it
            int shift = 1 + r.nextInt(39);
            long half = ((1L << 23 | r.nextInt(1 << 23)) << 1 | 1) << shift - 1;
            all.add((r.nextBoolean() ? 1 : -1) * (half + r.nextInt(3) - 1));
        }
        for(long x : all) out.add(row("" + x, bits(new JsonValue(x).asFloat())));
        return out.toString();
    }

    static String quotes(){
        StringJoiner out = rows();
        List<String> all = new ArrayList<>(Arrays.asList("", "]", "]a", "[a", "{a", "}a", "a]", "a}", "/", "/a", "a/", "a//b", "a/*", "a:", ":a", "$a", "a$1", "1a", "true", "null", "false", "True", " a", "a ", "\"a", "a\"b", "a\\b", "a\nb", "\u00e9", "\u2028", "\u0085"));
        String chars = "{}[]:,\"/*\\ \n\r\tab1$_.\u00e9\u2028";
        while(all.size() < 1500){
            StringBuilder b = new StringBuilder();
            int n = r.nextInt(5);
            for(int i = 0; i < n; i++) b.append(chars.charAt(r.nextInt(chars.length())));
            all.add(b.toString());
        }
        for(String s : all){
            Object[] parts = new Object[7];
            parts[0] = s;
            for(OutputType type : OutputType.values()){
                parts[1 + 2 * type.ordinal()] = type.quoteName(s);
                parts[2 + 2 * type.ordinal()] = type.quoteValue(s);
            }
            out.add(row(parts));
        }
        return out.toString();
    }

    static String numbers() throws IOException{
        StringJoiner out = rows();
        for(OutputType type : OutputType.values()) for(boolean quote : new boolean[]{false, true}){
            double[] doubles = {0, -0.0, 1, 1.5, 0.1, -2.25, 1e21, 1e-7, 9.2e18, Double.NaN, Double.POSITIVE_INFINITY, 4294967296.0, 9223372036854775808.0, -9223372036854775808.0};
            StringJoiner line = new StringJoiner(", ", "[", "]").add(str(type + " " + quote));
            for(double d : doubles) for(int kind = 0; kind < 4; kind++){
                StringWriter w = new StringWriter();
                Json json = new Json(type);
                json.setQuoteLongValues(quote);
                Object value = kind == 0 ? (Object)d : kind == 1 ? (Object)(float)d : kind == 2 ? (Object)(long)d : (Object)(int)d;
                Class known = kind == 0 ? double.class : kind == 1 ? float.class : kind == 2 ? long.class : int.class;
                JsonWriter writer = new JsonWriter(w);
                writer.setOutputType(type);
                writer.setQuoteLongValues(quote);
                writer.value(value);
                String viaJson = json.toJson(value, known);
                if(!viaJson.equals(w.toString())) throw new IllegalStateException(viaJson + " " + w);
                line.add(str(viaJson));
            }
            out.add(line.toString());
        }
        return out.toString();
    }

    static String chars(){
        StringJoiner out = rows();
        for(OutputType type : OutputType.values()) for(char ch : new char[]{'a', '1', ' ', '"', ']', '\n', '\u00e9', '\ud83d'}){
            Json json = new Json(type);
            out.add(row("write", type.ordinal(), (int)ch, json.toJson(ch, char.class), json.toJson(ch, Character.class)));
        }
        for(String text : new String[]{"\"\"", "\"a\"", "\"ab\"", "12", "1.5", "true", "null", "[a]", "\"\ud83d\ude00\""}){
            out.add(row("read", 0, text, attempt(() -> { Character c = (Character)(Object)new Json().fromJson(char.class, text); return c == null ? "null" : "" + (int)(char)c; }), attempt(() -> { Character c = new Json().fromJson(Character.class, text); return c == null ? "null" : "" + (int)(char)c; })));
        }
        return out.toString();
    }

    static String rand(){
        StringJoiner out = rows();
        int[] ints = {0, 1, -1, -2, 5, 100, 1 << 30, (1 << 30) - 1, -(1 << 30), Integer.MAX_VALUE, Integer.MAX_VALUE - 1, Integer.MIN_VALUE, Integer.MIN_VALUE + 1};
        for(int a : ints){
            out.add(row("random", a, 0, attempt(() -> new Rand(7).random(a))));
            out.add(row("range", a, 0, attempt(() -> new Rand(7).range(a))));
            for(int b : ints) out.add(row("between", a, b, attempt(() -> new Rand(9).random(a, b))));
        }
        return out.toString();
    }

    static String bary(){
        StringJoiner out = rows();
        for(int n = 0; n < 50; n++){
            float[] f = new float[8];
            for(int i = 0; i < 8; i++) f[i] = i < 2 ? r.nextFloat() : r.nextFloat() * 100 - 50;
            Vec2 at = new Vec2(f[0], f[1]);
            // the coordinates are where the point goes: y reads the x just written
            Geometry.fromBarycoord(at, new Vec2(f[2], f[3]), new Vec2(f[4], f[5]), new Vec2(f[6], f[7]), at);
            StringBuilder in = new StringBuilder();
            for(float x : f) in.append(bits(x));
            out.add(row(in.toString(), bits(at.x), bits(at.y)));
        }
        return out.toString();
    }

    static byte[] bytes(String hex){
        byte[] out = new byte[hex.length() / 2];
        for(int i = 0; i < out.length; i++) out[i] = (byte)Integer.parseInt(hex.substring(2 * i, 2 * i + 2), 16);
        return out;
    }

    static String hex(byte[] bytes){
        StringBuilder b = new StringBuilder();
        for(byte x : bytes) b.append(String.format("%02x", x));
        return b.toString();
    }

    static String ubjson(){
        StringJoiner out = rows();
        for(String hex : new String[]{
            "69fb", "6905", "49fffb", "490005", "6cfffffffb", "6c00000005", "4cfffffffffffffffb", "5b69fb5d", "5b69fb49fffb5d", "7b690161" + "69fb7d", // negative numbers, alone and in an array and an object
            "5300000003616263", "530000000361626364656667", "530000", "53", "53ffffffff61", "5380000000", // a size without a marker
            "5b236cffffffff5a5a", "5b234cffffffffffffffff5a5a", "5b234c00000000000000025a5a", "5b236c000000025a5a5d", "7b236cffffffff", "536cffffffff616263", "534cffffffffffffffff616263", "534c0000000000000003616263", "536980" + "61".repeat(128), "5349ffff61", // sizes
            "4169ffffffff01", "415affffffff", "4169000000020102", "416980000000", "416900000000", "6169ff" + "01".repeat(255), "61690301fdff", "42ff", "55ff", "43ffff", "64c0200000", "44c004000000000000"
        }) out.add(row(hex, attempt(() -> tree(new UBJsonReader().parse(new DataInputStream(new ByteArrayInputStream(bytes(hex))))))));
        return out.toString();
    }

    static String ubwritten() throws IOException{
        StringJoiner out = rows();
        for(String s : new String[]{"", "a", "\u00e9", "\ud83d\ude00", "\ud800", "a\udc00b", "\udc00\ud800", "\ud83d", "a".repeat(127), "\ud800".repeat(127), "\u00e9".repeat(64)}){
            ByteArrayOutputStream a = new ByteArrayOutputStream(), b = new ByteArrayOutputStream(), c = new ByteArrayOutputStream();
            new UBJsonWriter(a).value(s);
            new UBJsonWriter(b).object().set(s, 1).pop();
            new UBJsonWriter(c).value(new String[]{s, "x"});
            out.add(row(s, hex(a.toByteArray()), hex(b.toByteArray()), hex(c.toByteArray())));
        }
        return out.toString();
    }

    static String utf8() throws IOException{
        StringJoiner out = rows();
        List<String> all = new ArrayList<>(Arrays.asList("e28241", "e08080", "f0808080", "eda080", "edbfbf", "f48fbfbf", "f4908080", "f09f98", "f09f9841", "c0af", "e2", "e282", "ff", "80", "f8888080", "efbfbd", "00", "efbbbf61"));
        int[] some = {0x41, 0x80, 0xbf, 0xa0, 0x9f, 0x90, 0x8f, 0xc0, 0xc2, 0xdf, 0xe0, 0xe2, 0xed, 0xef, 0xf0, 0xf1, 0xf4, 0xf5, 0xff, 0};
        while(all.size() < 600){
            byte[] b = new byte[1 + r.nextInt(7)];
            for(int i = 0; i < b.length; i++) b[i] = (byte)some[r.nextInt(some.length)];
            all.add(hex(b));
        }
        for(String hex : all){
            String a = Base64Coder.decodeString(new String(Base64Coder.encode(bytes(hex))));
            String b = new UBJsonReader().parse(new DataInputStream(new ByteArrayInputStream(bytes(String.format("73%02x", hex.length() / 2) + hex)))).asString();
            if(!a.equals(b)) throw new IllegalStateException(hex);
            out.add(row(hex, a));
        }
        return out.toString();
    }

    static String base64(){
        StringJoiner out = rows();
        for(String s : new String[]{"QUJD", "QUI=", "QQ==", "+/+/", "", "=", "====", "Q", "QUJDQ", "\u00e9abc", "\u00e9ab", "\u00e9a", "Q\u00e9==", "Q\ud83d\ude00J", "Q\ud83dJD", "QU*D", " QUJ", "A===", "QU=D", "QUJ\u0100"}){
            out.add(row(s, attempt(() -> hex(Base64Coder.decode(s))), attempt(() -> hex(Base64Coder.decode(s.toCharArray(), Base64Coder.regularMap.getDecodingMap()))), attempt(() -> hex(Base64Coder.decodeLines(" " + s + "\n")))));
        }
        return out.toString();
    }

    static String log;

    static String[] nulls(String... keys){
        for(int i = 0; i < keys.length; i++) if(keys[i].isEmpty()) keys[i] = null;
        return keys;
    }

    static String structs(){
        StringJoiner out = rows();
        for(int how = 0; how < 4; how++){
            int k = how;
            LongMap<String> map = new LongMap<>();
            for(int i = 0; i < 21; i++) map.put(i, "v" + i);
            if(how < 2) for(int i = 6; i < 21; i++) map.remove(i);
            StringJoiner seen = new StringJoiner(" ");
            map.eachValue(v -> {
                seen.add(v);
                if(v.equals("v0")){
                    if(k == 0) map.shrink(0);
                    else if(k == 3) map.put(100, "new");
                    else map.clear(1);
                }
            });
            out.add(row("eachValue", how, seen.toString()));
        }
        String[][] arrays = {{}, {""}, {"k1", "", "", "k4", ""}, {"", "a"}, {"a", "", "b", ""}, {"a", "", "", "", "", "", "", "b"}, {"k4", "", "", "k1", ""}, {"a", "1", "b", ""}, {"a", ""}, {"b", "a", "b"}};
        for(String[] keys : arrays){
            String text = String.join(",", keys);
            String[] a = nulls(keys.clone());
            StringMap map = new StringMap();
            String put = attempt(() -> { map.putAll((Object[])a); return map; });
            String[] sorted = a.clone();
            arc.struct.Sort.instance().sort(sorted, Comparator.nullsLast(Comparator.<String>naturalOrder()));
            ObjectSet<String> added = new ObjectSet<>();
            String add = added.addAll(a) + " " + added;
            out.add(row("arrays", keys.length, text, "" + ObjectSet.with(a), "" + OrderedSet.with(a), add, put, Arrays.toString(sorted)));
        }
        int[][] ranges = {{0, 3}, {-1, 1}, {-1, 2}, {1, 1}, {2, 0}, {2, 1}, {0, 2}, {5, -1}};
        for(int[] range : ranges){
            ObjectSet<String> a = new ObjectSet<>(), b = new ObjectSet<>();
            String x = attempt(() -> a.addAll(new String[]{"a", "b"}, range[0], range[1]));
            String y = attempt(() -> { b.addAll(Seq.with("a", "b"), range[0], range[1]); return "ok"; });
            out.add(row("ranges", range[0], range[1], x + " " + a, y + " " + b));
        }
        StringMap bools = new StringMap();
        bools.put("k", null);
        bools.put("t", "true");
        for(String key : new String[]{"k", "t", "none"}) out.add(row("getBool", key, attempt(() -> bools.getBool(key)).startsWith("!NullPointerException") ? "null" : "" + bools.getBool(key)));
        // a table's size, by the memory it takes: only as many as fit
        for(int capacity : new int[]{0, 1, 2, 51, 52, 1 << 20, 26843545}) out.add(row("tableSize", capacity, tableSize(capacity)));
        for(int capacity : new int[]{26843546, 26843547, 26843548, 53687091, 53687094, 107374182, 214748364, 429496729, 858993459}) out.add(row("tableSize", capacity, tableSize(capacity)));
        return out.toString();
    }

    static String tableSize(int capacity){
        return attempt(() -> {
            java.lang.reflect.Method m = ObjectSet.class.getDeclaredMethod("tableSize", int.class, float.class);
            m.setAccessible(true);
            try{
                return m.invoke(null, capacity, 0.8f);
            }catch(java.lang.reflect.InvocationTargetException e){
                throw (Exception)e.getCause();
            }
        });
    }

    static String calls() throws Exception{
        StringJoiner out = rows();
        // a pooled object whose reset() adds to the list being freed, or empties it
        for(int how = 0; how < 2; how++){
            int k = how;
            Seq<Object> list = new Seq<>();
            Pool<Object> pool = new Pool<>(){
                @Override
                protected Object newObject(){
                    return new Object();
                }

                @Override
                protected void reset(Object o){
                    if(k == 1) list.clear();
                    else if(list.size < 4) list.add(new Object());
                }
            };
            list.add(new Object(), new Object());
            out.add(row("freeAll" + how, attempt(() -> { pool.freeAll(list); return pool.getFree() + " " + pool.peak + " " + list.size; })));
        }
        JsonValue made = new JsonValue(ValueType.array);
        made.addChild(new JsonValue("1"));
        out.add(row("addChild", made.size + " " + attempt(() -> made.asIntArray().length)));
        // a task that sets other runs while they run
        Seq<Time.DelayRun> before = Time.getRuns();
        float delta = Time.delta;
        double time = Time.getInternalTime();
        Seq<Time.DelayRun> first = new Seq<>(), second = new Seq<>();
        log = "";
        Time.setRuns(first);
        Time.delta = 1f;
        Time.run(1f, () -> { log += "a"; Time.setRuns(second); Time.run(3f, () -> log += "c"); });
        Time.run(1f, () -> log += "b");
        for(int i = 0; i < 4; i++){
            Time.update();
            log += "," + first.size + second.size;
        }
        out.add(row("setRuns", log));
        Time.setRuns(before);
        Time.delta = delta;
        Time.setInternalTime(time);
        // the timer's millis
        Application app = Core.app;
        Core.app = new MockApplication(){
            @Override
            public void post(Runnable run){
            }
        };
        Timer timer = new Timer();
        timer.stop();
        for(float seconds : new float[]{0f, 1.5f, -2f, Float.NaN, Float.POSITIVE_INFINITY, Float.NEGATIVE_INFINITY, 1e30f}){
            Timer.Task task = new Timer.Task(){
                @Override
                public void run(){
                }
            };
            long from = System.nanoTime() / 1000000;
            timer.scheduleTask(task, seconds);
            long at = task.getExecuteTimeMillis();
            // whether it's due at once, as far as the clock's own steps allow telling
            out.add(row("due " + seconds, "" + (at <= from + 1000)));
        }
        timer.clear();
        Core.app = app;
        Log.LogHandler logger = Log.logger;
        Log.LogLevel level = Log.level;
        log = "";
        Log.logger = (l, text) -> log += l + ":" + text + "|";
        Log.level = Log.LogLevel.debug;
        Log.infoList("a", null);
        Log.infoList("a", null, "b");
        Log.infoList(null, null);
        Log.infoList();
        Log.logger = logger;
        Log.level = level;
        out.add(row("infoList", log));
        out.add(row("join", attempt(() -> Strings.join(", ")) + "|" + attempt(() -> Strings.join("")) + "|" + attempt(() -> Strings.join("\ud83d\ude00", new Seq<String>()))));
        out.add(row("properties", attempt(() -> {
            PropertiesUtils.load(new ObjectMap<>(), new Reader(){
                @Override
                public int read(char[] buf, int off, int len) throws IOException{
                    throw new IOException("disk gone");
                }

                @Override
                public void close(){
                }
            });
            return "ok";
        })));
        Core.app = new MockApplication(){
            @Override
            public void post(Runnable run){
                run.run();
            }
        };
        out.add(row("throwAppException", attempt(() -> { Threads.throwAppException(new IOException("disk gone")); return "ok"; }) + "|" + attempt(() -> { Threads.throwAppException(new IllegalStateException("bad")); return "ok"; }) + "|" + attempt(() -> { Threads.throwAppException(new StackOverflowError("deep")); return "ok"; })));
        Core.app = app;
        return out.toString();
    }
}
