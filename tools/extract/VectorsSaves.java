// Rodustry: original file (GPL-3.0).
// The saves lane's test vectors (docs/LANES.md): what upstream's save, map and schematic code writes and reads for fixed
// inputs, written to RODUSTRY_OUT/vectors/save-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsSaves.java
//
// Bytes are hex, or their length and SHA-256 when there are many. A float is its bits, a long 16 hex digits.
package rodustry;

import arc.math.*;
import arc.struct.*;
import arc.util.io.*;
import mindustry.io.*;
import mindustry.io.versions.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;
import java.util.zip.*;

public class VectorsSaves{
    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        save(dir, "deflate", deflate());
        save(dir, "chunks", chunks());
    }

    static void save(java.nio.file.Path dir, String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve("save-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static String hex(byte[] b){
        StringBuilder s = new StringBuilder(b.length * 2);
        for(byte x : b) s.append(String.format("%02x", x & 0xff));
        return s.toString();
    }

    static String quote(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char c : s.toCharArray()){
            if(c == '"' || c == '\\') b.append('\\').append(c);
            else if(c < 32 || c > 126) b.append(String.format("\\u%04x", (int)c));
            else b.append(c);
        }
        return b.append('"').toString();
    }

    static String rows(List<String> rows){
        return "[\n" + String.join(",\n", rows) + "\n]\n";
    }

    // ---- deflate

    /**
     * Java's Deflater at every level, for data the spec makes again from its recipe (tests/core/java/Zlib.spec.luau's
     * `recipe`), so that only the size and SHA-256 of what Java wrote are kept. The recipes reach what the samples in
     * zlib.json don't: several blocks, matches across the 32K the window drops, code lengths cut to their limits.
     */
    static String deflate() throws Exception{
        List<String> rows = new ArrayList<>();
        Object[][] recipes = {
            {"skew", 60000, 2}, {"skew", 200000, 4}, {"words", 150000, 40}, {"words", 300000, 900}, {"far", 180000, 32000},
            {"far", 180000, 32506}, {"far", 180000, 32507}, {"far", 140000, 32768}, {"far", 60000, 4096},
            {"far", 60000, 4097}, {"runs", 250000, 700}, {"runs", 100000, 3}, {"fib", 30000, 20}, {"fib", 90000, 24},
            {"mixed", 220000, 50}, {"skew", 16383, 3}, {"skew", 16384, 3}, {"noise", 16383, 0}, {"noise", 16384, 0},
            {"noise", 100000, 0}, {"skew", 2, 2}, {"skew", 3, 2}, {"skew", 4, 2}, {"skew", 262, 2}, {"skew", 700, 60},
        };
        for(int i = 0; i < recipes.length; i++){
            String kind = (String)recipes[i][0];
            int length = (int)recipes[i][1], param = (int)recipes[i][2];
            byte[] data = recipe(kind, length, param, 1000 + i);
            StringJoiner levels = new StringJoiner(", ", "[", "]");
            for(int level = 1; level <= 9; level++){
                Deflater d = new Deflater(level);
                d.setInput(data);
                d.finish();
                ByteArrayOutputStream out = new ByteArrayOutputStream();
                byte[] chunk = new byte[4096];
                while(!d.finished()) out.write(chunk, 0, d.deflate(chunk));
                d.end();
                levels.add("[" + out.size() + ", \"" + hex(Streams.sha256(out.toByteArray())) + "\"]");
            }
            rows.add("{\"kind\": \"" + kind + "\", \"length\": " + length + ", \"param\": " + param + ", \"seed\": " + (1000 + i)
                + ", \"sha256\": \"" + hex(Streams.sha256(data)) + "\", \"levels\": " + levels + "}");
        }
        return rows(rows);
    }

    static byte[] recipe(String kind, int length, int param, long seed){
        Rand r = new Rand(seed);
        byte[] b = new byte[length];
        int i = 0;
        switch(kind){
            case "noise" -> {
                while(i < length) b[i++] = (byte)r.nextInt(256);
            }
            //small numbers far more often than large ones
            case "skew" -> {
                while(i < length){
                    int v = 0;
                    while(v < 255 && r.nextInt(param) != 0) v++;
                    b[i++] = (byte)v;
                }
            }
            //words from a dictionary of param
            case "words" -> {
                byte[][] words = new byte[param][];
                for(int w = 0; w < param; w++){
                    words[w] = new byte[2 + r.nextInt(12)];
                    for(int k = 0; k < words[w].length; k++) words[w][k] = (byte)(97 + r.nextInt(26));
                }
                while(i < length){
                    byte[] word = words[r.nextInt(1 + r.nextInt(param))];
                    for(int k = 0; k < word.length && i < length; k++) b[i++] = word[k];
                    if(i < length) b[i++] = 32;
                }
            }
            //noise, with copies of what is param back
            case "far" -> {
                while(i < length){
                    int n = 3 + r.nextInt(40);
                    boolean copy = i >= param && r.nextInt(3) != 0;
                    for(int k = 0; k < n && i < length; k++, i++) b[i] = copy ? b[i - param] : (byte)r.nextInt(256);
                }
            }
            //runs of one byte, to param long
            case "runs" -> {
                while(i < length){
                    int n = 1 + r.nextInt(param);
                    byte v = (byte)r.nextInt(12);
                    for(int k = 0; k < n && i < length; k++) b[i++] = v;
                }
            }
            //param symbols, each about 1.6 times as frequent as the last: the deepest trees
            case "fib" -> {
                while(i < length){
                    int v = 0;
                    while(v < param - 1 && r.nextInt(1000) >= 382) v++;
                    b[i++] = (byte)(v * 7);
                }
            }
            //stretches of each of noise, runs and skewed bytes
            case "mixed" -> {
                while(i < length){
                    int n = 1000 + r.nextInt(30000), what = r.nextInt(3);
                    byte v = (byte)r.nextInt(256);
                    for(int k = 0; k < n && i < length; k++){
                        if(what == 1 && r.nextInt(param) == 0) v = (byte)r.nextInt(256);
                        b[i++] = what == 0 ? (byte)r.nextInt(256) : what == 1 ? v : (byte)(r.nextInt(16) * r.nextInt(16));
                    }
                }
            }
            default -> throw new IllegalArgumentException(kind);
        }
        return b;
    }

    // ---- chunks

    interface Body{
        void run(SaveVersion ver, DataOutputStream out) throws IOException;
    }

    interface ReadBody{
        Object run(SaveVersion ver, DataInputStream in, CounterInputStream counter) throws IOException;
    }

    /** An exception and its causes, each its simple class name and message. */
    static String errors(Throwable t){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(; t != null; t = t.getCause()) j.add(quote(t.getClass().getSimpleName() + (t.getMessage() == null ? "" : ": " + t.getMessage())));
        return j.toString();
    }

    static List<String> chunkRows = new ArrayList<>();

    static byte[] written(String name, Body body){
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        String error = "null";
        try{
            body.run(new Save13(), new DataOutputStream(bytes));
        }catch(Throwable t){
            error = errors(t);
        }
        chunkRows.add("{\"name\": " + quote(name) + ", \"hex\": \"" + hex(bytes.toByteArray()) + "\", \"error\": " + error + "}");
        return bytes.toByteArray();
    }

    static void read(String name, byte[] bytes, ReadBody body){
        CounterInputStream counter = new CounterInputStream(new ByteArrayInputStream(bytes));
        String error = "null", got = "null";
        try{
            Object result = body.run(new Save13(), new DataInputStream(counter), counter);
            got = quote(String.valueOf(result));
        }catch(Throwable t){
            error = errors(t);
        }
        chunkRows.add("{\"name\": " + quote(name) + ", \"input\": \"" + hex(bytes) + "\", \"got\": " + got + ", \"count\": " + counter.count
            + ", \"error\": " + error + "}");
    }

    /** SaveFileReader's regions, chunks and string maps. tests/core/io/SaveFileReader.spec.luau has each by its name. */
    static String chunks() throws Exception{
        byte[] region = written("region", (v, out) -> v.writeRegion("meta", out, o -> {
            o.writeInt(77);
            o.writeUTF("hello");
        }));
        byte[] nested = written("nested", (v, out) -> {
            v.writeRegion("a", out, o -> {
                o.writeByte(1);
                v.writeChunk(o, w -> w.str("inner"));
                v.writeChunk(o, w -> w.f(1.5f));
                o.writeByte(2);
            });
            v.writeChunk(out, w -> w.b(9));
        });
        written("three deep", (v, out) -> v.writeChunk(out, a -> {
            a.i(1);
            v.writeChunk(a.output, b -> {
                b.i(2);
                v.writeChunk(b.output, c -> c.i(3));
                b.i(4);
            });
            a.i(5);
        }));
        written("write fails", (v, out) -> v.writeRegion("map", out, o -> {
            o.writeInt(1);
            throw new IOException("no tile");
        }));
        written("write fails nested", (v, out) -> v.writeRegion("map", out, o -> v.writeRegion("in", o, p -> {
            throw new IllegalStateException();
        })));
        written("after a failure", (v, out) -> v.writeChunk(out, w -> w.i(6)));

        StringMap map = new StringMap();
        String[] keys = {"name", "author", "rules", "width", "height", "wave", "description", "steamid", "build", "saved", "", "k\u00e9y"};
        for(int i = 0; i < keys.length; i++) map.put(keys[i], i % 4 == 3 ? "" : "value " + i);
        byte[] strings = written("string map", (v, out) -> v.writeStringMap(out, map));
        written("empty map", (v, out) -> v.writeStringMap(out, new StringMap()));

        read("region", region, (v, in, c) -> {
            String[] s = {""};
            v.readRegion("meta", in, c, i -> s[0] = i.readInt() + i.readUTF());
            return s[0];
        });
        read("region read short", region, (v, in, c) -> {
            v.readRegion("meta", in, c, i -> i.readInt());
            return null;
        });
        read("region cut", Arrays.copyOf(region, region.length - 3), (v, in, c) -> {
            v.readRegion("meta", in, c, i -> {
                i.readInt();
                i.readUTF();
            });
            return null;
        });
        read("no region", new byte[0], (v, in, c) -> {
            v.readRegion("content", in, c, i -> {});
            return null;
        });
        read("nested", nested, (v, in, c) -> {
            StringBuilder s = new StringBuilder();
            v.readRegion("a", in, c, i -> {
                s.append(i.readByte());
                s.append(v.readChunkReads(i, (r, len) -> s.append(r.str()).append(len)));
                v.skipChunk(i);
                s.append(i.readByte());
            });
            s.append(v.readChunk(in, (i, len) -> s.append(i.readByte()).append(len)));
            return s;
        });
        byte[] two = written("two regions", (v, out) -> {
            out.writeByte(3);
            v.writeRegion("a", out, o -> o.writeShort(4));
            v.writeRegion("b", out, o -> o.writeLong(5));
        });
        read("two regions", two, (v, in, c) -> {
            StringBuilder s = new StringBuilder();
            s.append(in.readByte());
            v.readRegion("a", in, c, i -> s.append(i.readShort()));
            v.readRegion("b", in, c, i -> s.append(i.readInt()).append(i.readInt()));
            return s;
        });
        read("skip too far", new byte[]{0, 0, 0, 9, 1, 2, 3}, (v, in, c) -> {
            v.skipChunk(in);
            return null;
        });
        read("short chunks", new byte[]{0, 2, 5, 6, 0, 3, 7, 8, 9, (byte)0xff, (byte)0xff, 1}, (v, in, c) -> {
            StringBuilder s = new StringBuilder();
            s.append(v.readLegacyShortChunk(in, (r, len) -> s.append(r.b()).append(r.b()).append(len)));
            v.skipLegacyShortChunk(in);
            s.append(c.count);
            v.skipLegacyShortChunk(in);
            return s;
        });
        read("string map", strings, (v, in, c) -> v.readStringMap(in));
        read("string map cut", Arrays.copyOf(strings, 20), (v, in, c) -> v.readStringMap(in));
        return rows(chunkRows);
    }
}
