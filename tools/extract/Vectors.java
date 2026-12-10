// Rodustry: original file (GPL-3.0).
// Test vectors from upstream's own code (docs/PLAN.md, M3): what Arc's and Mindustry's foundations return for fixed
// inputs, written to RODUSTRY_OUT/vectors/<name>.json. The Luau specs (tests/core/...) check the port against them.
// tools/extract/run.sh runs this with the content dump.
//
// Longs are written as 16 hex digits (JSON numbers can't hold 64 bits). Floats are written with Float.toString and
// doubles with Double.toString, each the shortest text that reads back to the same value.
package rodustry;

import arc.math.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class Vectors{
    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        java.nio.file.Files.write(dir.resolve("rand.json"), rand().getBytes(StandardCharsets.UTF_8));
    }

    static String hex(long v){
        return "\"" + String.format("%016x", v) + "\"";
    }

    static String floats(float[] v){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(float f : v) j.add(Float.toString(f));
        return j.toString();
    }

    static String rand(){
        long[] seeds = {0L, 1L, -1L, 42L, 123456789L, -987654321L, Long.MAX_VALUE, Long.MIN_VALUE, 0x0123456789abcdefL,
            9007199254740991L, -9007199254740991L};
        int[] bounds = {1, 2, 3, 7, 10, 100, 1000, 65536, 1 << 30, Integer.MAX_VALUE};
        StringJoiner entries = new StringJoiner(",\n", "{\"seeds\": [\n", "\n]}\n");
        for(long seed : seeds){
            StringBuilder b = new StringBuilder();
            Rand r = new Rand(seed);
            b.append("{\"seed\": ").append(hex(seed));
            b.append(", \"state\": [").append(hex(r.seed0)).append(", ").append(hex(r.seed1)).append("]");

            StringJoiner longs = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 16; i++) longs.add(hex(r.nextLong()));
            b.append(", \"nextLong\": ").append(longs);

            r = new Rand(seed);
            StringJoiner ints = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 8; i++) ints.add(Integer.toString(r.nextInt()));
            b.append(", \"nextInt\": ").append(ints);

            r = new Rand(seed);
            StringJoiner bounded = new StringJoiner(", ", "[", "]");
            for(int bound : bounds){
                StringJoiner values = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < 6; i++) values.add(Integer.toString(r.nextInt(bound)));
                bounded.add("[" + bound + ", " + values + "]");
            }
            b.append(", \"nextIntBounded\": ").append(bounded);

            r = new Rand(seed);
            float[] fl = new float[8];
            for(int i = 0; i < fl.length; i++) fl[i] = r.nextFloat();
            b.append(", \"nextFloat\": ").append(floats(fl));

            r = new Rand(seed);
            StringJoiner doubles = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 8; i++) doubles.add(Double.toString(r.nextDouble()));
            b.append(", \"nextDouble\": ").append(doubles);

            r = new Rand(seed);
            StringJoiner bools = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 8; i++) bools.add(Boolean.toString(r.nextBoolean()));
            b.append(", \"nextBoolean\": ").append(bools);

            // The helpers, in one sequence, so each starts where the last left off.
            r = new Rand(seed);
            b.append(", \"helpers\": {");
            b.append("\"range\": ").append(floats(new float[]{r.range(5f), r.range(0.3f), r.range(1000f)}));
            b.append(", \"random\": ").append(floats(new float[]{r.random(5f), r.random(0.3f), r.random(1000f)}));
            b.append(", \"randomMinMax\": ").append(floats(new float[]{r.random(-2f, 7.5f), r.random(10f, 10.5f), r.random(0f, 1f)}));
            b.append(", \"randomInt\": [").append(r.random(9)).append(", ").append(r.random(0)).append(", ").append(r.random(1000)).append("]");
            b.append(", \"randomIntMinMax\": [").append(r.random(-5, 5)).append(", ").append(r.random(3, 3)).append(", ").append(r.random(10, 2)).append("]");
            b.append(", \"rangeInt\": [").append(r.range(4)).append(", ").append(r.range(0)).append(", ").append(r.range(100)).append("]");
            b.append(", \"chance\": [").append(r.chance(0.5)).append(", ").append(r.chance(0.01)).append(", ").append(r.chance(0.99)).append("]");
            byte[] bytes = new byte[13];
            r.nextBytes(bytes);
            StringJoiner bs = new StringJoiner(", ", "[", "]");
            for(byte v : bytes) bs.add(Integer.toString(v & 0xff));
            b.append(", \"nextBytes13\": ").append(bs);
            b.append(", \"after\": [").append(hex(r.seed0)).append(", ").append(hex(r.seed1)).append("]");
            b.append("}}");
            entries.add(b.toString());
        }
        return entries.toString();
    }
}
