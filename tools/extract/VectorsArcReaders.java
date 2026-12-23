// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for how Arc's JSON is read from and written to readers, writers, streams and files, and for
// Double.parseDouble and Float.parseFloat. Written to RODUSTRY_OUT/vectors/jsonio.json for
// tests/core/arc/util/serialization/Readers.spec.luau. Run it alone:
// RODUSTRY_OUT=/tmp/v sh tools/upstream-test.sh tools/extract/VectorsArcReaders.java
//
// {"numbers": [[text, double, float]], "reads": [[hex, limit, from, what each way of reading gives, and whether that closed it]],
// "writes": [[ops, type, how, what it gave and wrote]]}. A double is its bits, a float too, and an error its class, its
// message and its causes. A path starts with "@/" where Java's folder was.
package rodustry;

import arc.files.*;
import arc.util.serialization.*;
import arc.util.serialization.JsonWriter.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsArcReaders{
    static final java.util.Random r = new java.util.Random(131);
    static String dir;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path to = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(to);
        java.nio.file.Path work = java.nio.file.Files.createTempDirectory("arcreaders");
        dir = work.toString().replace('\\', '/');
        try{
            java.nio.file.Files.write(to.resolve("jsonio.json"), ("{\"numbers\": " + numbers() + ",\n\"reads\": " + reads() + ",\n\"writes\": " + writes() + "}\n").getBytes(StandardCharsets.UTF_8));
        }finally{
            new Fi(work.toFile()).deleteDirectory();
        }
    }

    static String str(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char ch : s.toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    /** An error, with up to two causes. */
    static String error(Throwable t){
        StringBuilder b = new StringBuilder("!");
        for(int i = 0; t != null && i < 3; i++, t = t.getCause()){
            if(i > 0) b.append(" < ");
            b.append(t.getClass().getSimpleName()).append(": ").append(t.getMessage());
        }
        return b.toString().replace(dir, "@");
    }

    interface Get{
        Object get() throws Exception;
    }

    static String attempt(Get get){
        try{
            return "" + get.get();
        }catch(Throwable t){
            return error(t);
        }
    }

    // numbers

    static String digits(int max){
        StringBuilder b = new StringBuilder();
        int n = 1 + r.nextInt(max);
        for(int i = 0; i < n; i++) b.append(r.nextInt(4) == 0 ? '0' : (char)('0' + r.nextInt(10)));
        return b.toString();
    }

    static String number(){
        switch(r.nextInt(12)){
            case 0: return "" + Float.intBitsToFloat(r.nextInt());
            case 1: return "" + Double.longBitsToDouble(r.nextLong());
            case 2: case 3: { // halfway between two floats, or beside it
                float f = Math.abs(Float.intBitsToFloat(r.nextInt() & 0x7fffffff));
                if(Float.isNaN(f) || Float.isInfinite(f)) f = Float.MAX_VALUE;
                java.math.BigDecimal half = new java.math.BigDecimal(f).add(new java.math.BigDecimal(Math.ulp(f)).divide(new java.math.BigDecimal(2)));
                if(half.precision() > 80) return half.round(new java.math.MathContext(20 + r.nextInt(30))).toString();
                int side = r.nextInt(3);
                return side == 0 ? half.toString() : side == 1 ? half.toPlainString() + (half.scale() > 0 ? "0000000000000000000000001" : ".0000000000000000000000001") : half.subtract(java.math.BigDecimal.ONE.movePointLeft(half.scale() + 20)).toString();
            }
            case 4: { // the same of doubles
                double d = Math.abs(Double.longBitsToDouble(((long)(1023 - 60 + r.nextInt(120)) << 52) | (r.nextLong() >>> 12)));
                return new java.math.BigDecimal(d).add(new java.math.BigDecimal(Math.ulp(d)).divide(new java.math.BigDecimal(2))).toString() + (r.nextBoolean() ? "" : "e0");
            }
            case 5: return (r.nextBoolean() ? "0x" : "0X") + Integer.toHexString(r.nextInt(1 << r.nextInt(30) + 1)) + (r.nextBoolean() ? "." + Long.toHexString(r.nextLong() >>> r.nextInt(64)) : r.nextInt(4) == 0 ? "." : "") + (r.nextInt(8) == 0 ? "" : (r.nextBoolean() ? "p" : "P") + (r.nextBoolean() ? "-" : "") + r.nextInt(r.nextBoolean() ? 20 : 1200));
            case 6: { // text like a number's
                String chars = "0019..eE+-fdFDxXpNaI \t_";
                StringBuilder b = new StringBuilder();
                int n = r.nextInt(8);
                for(int i = 0; i < n; i++) b.append(chars.charAt(r.nextInt(chars.length())));
                return b.toString();
            }
            case 7: return digits(6) + "e" + (r.nextBoolean() ? "-" : "") + digits(r.nextInt(5) == 0 ? 12 : 3);
            case 8: return digits(60) + "." + digits(60) + (r.nextBoolean() ? "E-" + r.nextInt(60) : "");
            default: return digits(8) + (r.nextBoolean() ? "." + digits(10) : "") + (r.nextInt(3) == 0 ? "e" + (r.nextInt(80) - 40) : "");
        }
    }

    static String numbers(){
        List<String> all = new ArrayList<>(Arrays.asList("", " ", ".", "+", "-", "-0", "+0.0", "0x", "0x.p1", "0x1p", "0x1.p3", "0x.8p1", "0x1p99999999999", "0x1p-99999999999", "0x0p99999999999", "NaN", "-NaN", "+NaN", "NaNf", "nan", "Infinity", "-Infinity", "+Infinity", "Infinityd", "inf", "1f", "1F", "1d", "1D", "1ff", "1e", "1e+", "1e5f", "1.e5", ".5", "5.", "1..2", "1.2.3", ".", "..", "1_000", "\u0661", "1\u0661", "\u00a01", "\u00001\u0000", "0e99999999999", "1e99999999999", "1e-99999999999", "0.0000000001e2147483650", "1e2147483647", "1e-2147483648",
            "3.4028235e38", "3.4028235677973366e38", "3.4028235677973367e38", "3.40282356779733661637539395458142568447e38", "3.5e38", "1.4e-45", "7.0064923216240854e-46", "7.0064923216240853546186479164495806564013097093825788587853e-46", "7.1e-46", "1.17549435e-38", "4.9e-324", "2.4703282292062327e-324", "2.4703282292062328e-324", "1.7976931348623157e308", "1.7976931348623158e308", "1.7976931348623159e308", "2.2250738585072012e-308", "2.2250738585072011e-308", "27338924255001.173828125d", "4.39266418106854e-03", "9.31154192582574e+16", "16777217", "16777219", "9007199254740993", "9007199254740992.99999999999999999999", "0x1.ffffffp127", "0x1.fffffeffffffp127", "0x1.000001p0", "0x1.00000100000001p0", "0x1.0000000000000800p0", "0x1.00000000000008001p0", "0x1p-149", "0x1p-150", "0x1.8p-150", "0x1p-1074", "0x1p-1075", "0x1.00001p-1075", "0x1.fffffffffffffp1023", "0x1.fffffffffffff8p1023", "0x1.fffffffffffffp-1023",
            "0x1.4p-1073", "0x1.400000000000001p-1073", "0x1.4p-148", "0x1.4000001p-148", "0x1.fffffep-127", "0x1.ffffffp-127",
            "0." + "0".repeat(500) + "1e505", "0." + "0".repeat(500) + "12e800", "0." + "0".repeat(500) + "1e825", "0." + "0".repeat(500) + "1e-5", "1" + "0".repeat(400) + "e-400", "1" + "0".repeat(400) + "e-725"));
        while(all.size() < 4000){
            String s = number();
            int k = r.nextInt(12);
            if(k < 2) s = (k == 0 ? "-" : "+") + s;
            if(k == 2) s += "fFdD".charAt(r.nextInt(4));
            if(k == 3) s = " \t" + s + "\n ";
            all.add(s);
        }
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(String s : all) out.add("[" + str(s) + ", " + str(attempt(() -> Long.toHexString(Double.doubleToLongBits(Double.parseDouble(s))))) + ", " + str(attempt(() -> Integer.toHexString(Float.floatToIntBits(Float.parseFloat(s))))) + "]");
        return out.toString();
    }

    // reads

    /** A reader that gives a few chars at a time, and an IOException after limit of them. */
    static class Slow extends Reader{
        final String text;
        final int limit;
        int at;
        boolean closed;

        Slow(String text, int limit){
            this.text = text;
            this.limit = limit;
        }

        @Override
        public int read(char[] c, int off, int len) throws IOException{
            if(limit >= 0 && at >= limit) throw new IOException("broken");
            if(len == 0) return 0;
            if(at >= text.length()) return -1;
            int n = Math.min(Math.min(7, len), text.length() - at);
            text.getChars(at, at + n, c, off);
            at += n;
            return n;
        }

        @Override
        public void close(){
            closed = true;
        }
    }

    static class Bytes extends ByteArrayInputStream{
        final int limit;
        boolean closed;

        Bytes(byte[] b, int limit){
            super(b);
            this.limit = limit;
        }

        void check() throws IOException{
            if(limit >= 0 && pos >= limit) throw new EOFException(limit % 2 == 0 ? null : "cut");
        }

        @Override
        public int read(){
            try{
                check();
            }catch(IOException e){
                sneak(e);
            }
            return super.read();
        }

        @Override
        public int read(byte[] b, int off, int len){
            try{
                check();
            }catch(IOException e){
                sneak(e);
            }
            return super.read(b, off, limit >= 0 ? Math.min(len, limit - pos) : len);
        }

        @SuppressWarnings("unchecked")
        static <T extends Throwable> void sneak(Throwable t) throws T{
            throw (T)t;
        }

        @Override
        public void close(){
            closed = true;
        }
    }

    /** What a Thing is read as and written by. */
    static class Thing{
        int[] ops = {};
    }

    static Json json(OutputType type){
        Json json = new Json(type);
        json.setSerializer(Thing.class, new Json.Serializer<Thing>(){
            @Override
            public void write(Json json, Thing thing, Class known){
                for(int op : thing.ops) op(json, op);
            }

            @Override
            public Thing read(Json json, JsonValue data, Class type){
                if(data.isString()) throw new IllegalArgumentException("a string");
                last = data.toJson(OutputType.json);
                return null;
            }
        });
        return json;
    }

    static String last;

    static String thing(Get get){
        last = "";
        return attempt(() -> {
            get.get();
            return last;
        });
    }

    static String value(JsonValue v){
        return v == null ? "none" : v.toJson(OutputType.json) + "|" + v.toString();
    }

    static String text(int depth){
        switch(r.nextInt(depth > 3 ? 7 : 10)){
            case 0: return "" + (r.nextInt(2000) - 1000);
            case 1: return r.nextInt(100) + "." + r.nextInt(1000) + (r.nextInt(3) == 0 ? "e" + r.nextInt(12) : "");
            case 2: return r.nextBoolean() ? "true" : "null";
            case 3: return "\"" + new String[]{"a", "\u00e9\u20ac", "\ud83d\ude00", "x\\ny", "\\u00e9", "a b", ""}[r.nextInt(7)] + "\"";
            case 4: return new String[]{"word", "b\u00e9", "0x1p3", "1f", "-", "1e999"}[r.nextInt(6)];
            case 5: return "\"" + "long".repeat(r.nextInt(3) == 0 ? 400 : 3) + "\"";
            case 6: return "// c\n" + r.nextInt(9);
            case 7: case 8: {
                StringJoiner j = new StringJoiner(", ", "[", "]");
                for(int i = r.nextInt(5); i > 0; i--) j.add(text(depth + 1));
                return j.toString();
            }
            default: {
                StringJoiner j = new StringJoiner(r.nextBoolean() ? "," : ",\n", "{", "}");
                for(int i = r.nextInt(5); i > 0; i--) j.add((r.nextBoolean() ? "k" + i : "\"k" + i + "\"") + ": " + text(depth + 1));
                return j.toString();
            }
        }
    }

    static byte[] ubjson(JsonValue v) throws IOException{
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        new UBJsonWriter(out).value(v);
        return out.toByteArray();
    }

    /** Whether a string of the UBJSON says it's longer than any here is. */
    static boolean claimsTooMuch(byte[] bytes){
        boolean[] found = {false};
        try{
            new UBJsonReader(){
                @Override
                protected String readString(DataInputStream din, long size) throws IOException{
                    if(size > 100000){
                        found[0] = true;
                        throw new IOException();
                    }
                    return super.readString(din, size);
                }
            }.parse(new ByteArrayInputStream(bytes));
        }catch(Exception ignored){
        }
        return found[0];
    }

    static String hex(byte[] bytes){
        StringBuilder b = new StringBuilder();
        for(byte x : bytes) b.append(String.format("%02x", x));
        return b.toString();
    }

    static String reads() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int n = 0; n < 500; n++){
            int from = n % 5; // 0 a Reader, 1 a stream, 2 a file, 3 UBJSON from a stream, 4 from a file
            String text = r.nextInt(12) == 0 ? "" : text(0);
            byte[] bytes = text.getBytes(StandardCharsets.UTF_8);
            if(from > 2){
                JsonValue v;
                try{
                    v = new JsonReader().parse(text);
                }catch(Exception e){
                    v = new JsonValue(5);
                }
                bytes = v == null ? new byte[0] : ubjson(v);
            }
            if(r.nextInt(5) == 0 && bytes.length > 0){
                // damage
                if(r.nextBoolean()) bytes = Arrays.copyOf(bytes, r.nextInt(bytes.length));
                else bytes[r.nextInt(bytes.length)] = (byte)(r.nextBoolean() ? r.nextInt(256) : "}]\"{[:,Z"
                    .charAt(r.nextInt(8)));
            }
            // Whether Java can hold a string that says it's this long depends on its heap.
            if(from > 2 && claimsTooMuch(bytes)) bytes = new byte[]{'Z'};
            int limit = r.nextInt(6) == 0 ? r.nextInt(bytes.length + 2) : -1;
            byte[] data = bytes;
            String chars = new String(bytes, StandardCharsets.UTF_8);
            Json json = json(OutputType.json);
            Fi file = new Fi(dir + "/f" + n + ".json");
            boolean missing = limit >= 0 && (from == 2 || from == 4);
            if((from == 2 || from == 4) && !missing) file.writeBytes(data, false);
            List<String> got = new ArrayList<>();
            if(from == 0){
                Slow[] s = {new Slow(chars, limit), new Slow(chars, limit), new Slow(chars, limit)};
                got.add(attempt(() -> value(new JsonReader().parse(s[0]))));
                got.add("" + s[0].closed);
                got.add(thing(() -> json.fromJson(Thing.class, s[1])));
                got.add("" + s[1].closed);
                got.add(attempt(() -> Jval.read(s[2])));
                got.add("" + s[2].closed);
                got.add(thing(() -> json.fromJson(Thing.class, chars)));
                got.add(thing(() -> json.fromJson(Thing.class, Thing.class, ("[" + chars + "]").toCharArray(), 1, chars.length())));
            }else if(from == 1){
                Bytes[] s = {new Bytes(data, limit), new Bytes(data, limit)};
                got.add(attempt(() -> value(new JsonReader().parse(s[0]))));
                got.add("" + s[0].closed);
                got.add(thing(() -> json.fromJson(Thing.class, null, s[1])));
                got.add("" + s[1].closed);
            }else if(from == 2){
                got.add(attempt(() -> value(new JsonReader().parse(file))));
                got.add(thing(() -> json.fromJson(Thing.class, file)));
                got.add(thing(() -> json.fromJson(Thing.class, null, file)));
            }else if(from == 3){
                Bytes[] s = {new Bytes(data, limit), new Bytes(data, limit), new Bytes(data, limit)};
                got.add(attempt(() -> value(new UBJsonReader().parse(s[0]))));
                got.add("" + s[0].closed);
                got.add(attempt(() -> value(new UBJsonReader().parse(new DataInputStream(s[1])))));
                got.add("" + s[1].closed);
                got.add(attempt(() -> value(new UBJsonReader().parseWihoutClosing(new DataInputStream(s[2])))));
                got.add("" + s[2].closed);
            }else{
                got.add(attempt(() -> value(new UBJsonReader().parse(file))));
            }
            StringJoiner g = new StringJoiner(", ", "[", "]");
            for(String s : got) g.add(str(s));
            out.add("[" + str(hex(data)) + ", " + limit + ", " + from + ", " + g + "]");
        }
        return out.toString();
    }

    // writes

    /** What a writer is told, and an IOException at the write after limit chars. */
    static class Log extends Writer{
        final StringBuilder log = new StringBuilder();
        int limit = -1, count;

        @Override
        public void write(char[] c, int off, int len) throws IOException{
            if(limit >= 0 && count >= limit) throw new IOException("full");
            count += len;
            log.append(c, off, len);
        }

        @Override
        public void flush(){
            log.append("<flush>");
        }

        @Override
        public void close(){
            log.append("<close>");
        }
    }

    static void op(Json json, int op){
        switch(op){
            case 0: json.writeObjectStart(); break;
            case 1: json.writeObjectStart("o"); break;
            case 2: json.writeArrayStart(); break;
            case 3: json.writeArrayStart("a"); break;
            case 4: json.writeObjectEnd(); break;
            case 5: json.writeArrayEnd(); break;
            case 6: json.writeValue("n", 7, int.class); break;
            case 7: json.writeValue((Object)"some \u00e9 \"text\"", String.class); break;
            case 8: throw new IllegalArgumentException("stop");
            default:
                try{
                    JsonWriter w = (JsonWriter)json.getWriter();
                    if(op == 9) w.write(" raw ");
                    else if(op == 10) w.flush();
                    else w.name("named");
                }catch(IOException e){
                    throw new RuntimeException(e);
                }
        }
    }

    static String writes() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int n = 0; n < 600; n++){
            Thing thing = new Thing();
            int count = r.nextInt(9);
            // mostly what makes sense: open, then values, then maybe close
            List<Integer> ops = new ArrayList<>();
            Deque<Integer> open = new ArrayDeque<>();
            for(int i = 0; i < count; i++){
                int op;
                if(r.nextInt(12) == 0) op = r.nextInt(12);
                else if(open.isEmpty()) op = ops.isEmpty() ? r.nextInt(2) * 2 : r.nextInt(3) == 0 ? 9 : 10;
                else if(open.peek() == 0) op = new int[]{1, 3, 4, 6, 6}[r.nextInt(5)];
                else op = new int[]{0, 2, 5, 7, 7}[r.nextInt(5)];
                if(op < 4) open.push(op < 2 ? 0 : 1);
                else if(op < 6 && !open.isEmpty()) open.pop();
                ops.add(op);
            }
            thing.ops = ops.stream().mapToInt(x -> x).toArray();
            OutputType type = OutputType.values()[r.nextInt(3)];
            int how = n % 6;
            int limit = how != 0 && how < 3 && r.nextInt(5) == 0 ? r.nextInt(12) : -1;
            Json json = json(type);
            Log log = new Log();
            log.limit = limit;
            Fi file = new Fi(dir + (limit == -1 && r.nextInt(6) == 0 ? "/w" + (n - 6) + ".json/x" : "/w" + n + ".json"));
            String path = file.path().replace(dir, "@");
            String got, wrote;
            if(how == 0){
                got = attempt(() -> json.toJson(thing));
                wrote = "";
            }else if(how == 1){
                got = attempt(() -> { json.toJson(thing, log); return "ok"; });
                wrote = log.log.toString();
            }else if(how == 2){
                got = attempt(() -> { json.toJson(thing, Thing.class, log); return "ok"; });
                wrote = log.log.toString();
            }else if(how == 5){
                ByteArrayOutputStream bytes = new ByteArrayOutputStream();
                got = attempt(() -> { json.toUBJson(thing, Thing.class, bytes); return "ok"; });
                wrote = hex(bytes.toByteArray());
            }else{
                got = attempt(() -> { if(how == 3) json.toJson(thing, file); else json.toJson(thing, Thing.class, null, file); return "ok"; });
                wrote = file.exists() && !file.isDirectory() ? file.readString("UTF-8") : "none";
            }
            StringJoiner o = new StringJoiner(", ", "[", "]");
            for(int x : thing.ops) o.add("" + x);
            out.add("[" + o + ", " + type.ordinal() + ", " + how + ", " + limit + ", " + str(path) + ", " + str(got) + ", " + str(wrote) + ", " + (json.getWriter() == null) + "]");
        }
        // Jval and JsonValue, to a writer
        for(int n = 0; n < 60; n++){
            String text = text(0);
            Log a = new Log(), b = new Log();
            int k = n;
            String jval = attempt(() -> { Jval v = Jval.read(text); if(k % 5 == 4) v.writeTo(a); else v.writeTo(a, Jval.Jformat.values()[k % 5]); return "ok"; });
            String value = attempt(() -> { new JsonReader().parse(text).prettyPrint(OutputType.values()[k % 3], b); return "ok"; });
            out.add("[" + str(text) + ", " + n + ", 6, " + str(jval) + ", " + str(a.log.toString()) + ", " + str(value) + ", " + str(b.log.toString()) + "]");
        }
        return out.toString();
    }
}
