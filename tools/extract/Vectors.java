// Rodustry: original file (GPL-3.0).
// Test vectors from upstream's own code (docs/PLAN.md, M3): what Arc's and Mindustry's foundations return for fixed
// inputs, written to RODUSTRY_OUT/vectors/<name>.json. The Luau specs (tests/core/...) check the port against them.
// tools/extract/run.sh runs this with the content dump.
//
// Longs are written as 16 hex digits (JSON numbers can't hold 64 bits). In rand.json, floats are written with
// Float.toString and doubles with Double.toString, each the shortest text that reads back to the same value; mathf.json
// writes their bits (Calls says how), which also hold NaN, the infinities and -0.
package rodustry;

import arc.math.*;
import arc.util.*;
import org.junit.jupiter.api.*;

import java.nio.*;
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
        java.nio.file.Files.write(dir.resolve("zlib.json"), zlib().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("mathf.json"), mathf().getBytes(StandardCharsets.UTF_8));
    }

    /**
     * Calls to one class's static methods, each with its arguments and result. A call's sig gives the type of each
     * argument and, after '>', of the result, as JVM descriptors do: F float (its bits, an unsigned int), D double
     * (its bits, 16 hex digits), I int, J long (16 hex digits), Z boolean, N a long the port takes as a number (a
     * decimal integer), A a float[] (an array of bits). fn is the port's name for the method, which differs from
     * Java's for overloads by type (the port's header lists them). A call with no arguments to a field reads it.
     */
    static final class Calls{
        final StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");

        void call(String fn, String sig, Object result, Object... args){
            String[] parts = sig.split(">", -1);
            if(parts[0].length() != args.length) throw new IllegalArgumentException(fn + ": " + sig);
            StringJoiner a = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < args.length; i++) a.add(encode(parts[0].charAt(i), args[i]));
            out.add("{\"fn\": \"" + fn + "\", \"sig\": \"" + sig + "\", \"args\": " + a + ", \"out\": "
                + encode(parts[1].charAt(0), result) + "}");
        }

        /** A method of floats to a float. */
        void f(String fn, float result, float... args){
            call(fn, "F".repeat(args.length) + ">F", result, box(args));
        }

        /** A method of floats to an int. */
        void fi(String fn, int result, float... args){
            call(fn, "F".repeat(args.length) + ">I", result, box(args));
        }

        /** A method of floats to a boolean. */
        void fz(String fn, boolean result, float... args){
            call(fn, "F".repeat(args.length) + ">Z", result, box(args));
        }

        /** A method of ints to an int. */
        void i(String fn, int result, int... args){
            Object[] boxed = new Object[args.length];
            for(int k = 0; k < args.length; k++) boxed[k] = args[k];
            call(fn, "I".repeat(args.length) + ">I", result, boxed);
        }

        static Object[] box(float[] args){
            Object[] boxed = new Object[args.length];
            for(int k = 0; k < args.length; k++) boxed[k] = args[k];
            return boxed;
        }

        static String encode(char type, Object v){
            switch(type){
                case 'F': return Long.toString(Float.floatToRawIntBits((Float)v) & 0xffffffffL);
                case 'D': return hex(Double.doubleToRawLongBits((Double)v));
                case 'I': return Integer.toString((Integer)v);
                case 'J': return hex((Long)v);
                case 'N': return Long.toString((Long)v);
                case 'Z': return Boolean.toString((Boolean)v);
                case 'A':{
                    StringJoiner j = new StringJoiner(", ", "[", "]");
                    for(float f : (float[])v) j.add(Long.toString(Float.floatToRawIntBits(f) & 0xffffffffL));
                    return j.toString();
                }
                default: throw new IllegalArgumentException("type " + type);
            }
        }
    }

    /** Floats to call things with: the edges, the angles, and a spread from Rand. */
    static float[] floats(int seed, int count, float range){
        float[] edges = {0f, -0f, 0.5f, -0.5f, 1f, -1f, 1.5f, 2.5f, -2.5f, 3f, Mathf.PI, -Mathf.PI, Mathf.halfPi, 1e-7f,
            1e-6f, 0.3f, 0.7f, 0.99999994f, 10f, 45f, 90f, 180f, 270f, 359.9f, 360f, 720f, -45f, -90f, 1000.75f,
            12345.678f, -9876.5f, 16383.5f, 16384f, 1e10f, -1e10f, Float.NaN, Float.POSITIVE_INFINITY,
            Float.NEGATIVE_INFINITY, Float.MIN_VALUE};
        float[] out = Arrays.copyOf(edges, edges.length + count);
        Rand r = new Rand(seed);
        for(int i = 0; i < count; i++) out[edges.length + i] = r.random(-range, range);
        return out;
    }

    static String mathf() throws Exception{
        Calls c = new Calls();
        float[] xs = floats(3, 60, 1000f), unit = {0f, 0.25f, 0.5f, 1f, 1.3f};
        // Pairs for the two-argument methods, and a shorter list for the three- to five-argument ones.
        float[] pair = {0f, -0f, 0.5f, -1f, 1.5f, -2.5f, Mathf.PI, 10f, 45f, Float.NaN, 7.3125f, -0.71875f};
        float[] tri = {0f, -1f, 1.5f, Mathf.PI, 10f, -2.5f, 7.25f};
        int[] ints = {0, 1, -1, 2, 3, 7, 8, 9, 15, 16, 100, 1000, 1023, 1024, 65535, 65536, 99999, 123456789,
            Integer.MAX_VALUE, Integer.MIN_VALUE, -2, -7, -8, -100, -65536, -123456789};

        for(String name : new String[]{"FLOAT_ROUNDING_ERROR", "PI", "pi", "halfPi", "PI2", "E", "sqrt2", "sqrt3",
            "radiansToDegrees", "radDeg", "degreesToRadians", "degRad"}){
            c.call(name, ">F", Mathf.class.getField(name).getFloat(null));
        }
        c.call("doubleDegRad", ">D", Mathf.doubleDegRad);
        c.call("doubleRadDeg", ">D", Mathf.doubleRadDeg);

        for(float a : xs){
            c.f("sin", Mathf.sin(a), a);
            c.f("cos", Mathf.cos(a), a);
            c.f("sinDeg", Mathf.sinDeg(a), a);
            c.f("cosDeg", Mathf.cosDeg(a), a);
            c.f("sqrt", Mathf.sqrt(a), a);
            c.f("sqr", Mathf.sqr(a), a);
            c.f("clamp", Mathf.clamp(a), a);
            c.f("maxZero", Mathf.maxZero(a), a);
            c.f("log2", Mathf.log2(a), a);
            c.f("slope", Mathf.slope(a), a);
            c.f("wrapAngleAroundZero", Mathf.wrapAngleAroundZero(a), a);
            c.fi("floor", Mathf.floor(a), a);
            c.fi("floorPositive", Mathf.floorPositive(a), a);
            c.fi("ceil", Mathf.ceil(a), a);
            c.fi("ceilPositive", Mathf.ceilPositive(a), a);
            c.fi("round", Mathf.round(a), a);
            c.fi("roundPositive", Mathf.roundPositive(a), a);
            c.fi("sign", Mathf.sign(a), a);
            c.fz("zero", Mathf.zero(a), a);
            c.call("zero", "D>Z", Mathf.zero((double)a * 0.5), (double)a * 0.5);
        }

        for(float a : pair){
            for(float b : pair){
                c.f("atan2", Mathf.atan2(a, b), a, b);
                c.f("angle", Mathf.angle(a, b), a, b);
                c.f("angleExact", Mathf.angleExact(a, b), a, b);
                c.f("pow", Mathf.pow(a, b), a, b);
                c.f("mod", Mathf.mod(a, b), a, b);
                c.f("len", Mathf.len(a, b), a, b);
                c.f("len2", Mathf.len2(a, b), a, b);
                c.f("dst", Mathf.dst(a, b), a, b);
                c.f("dst2", Mathf.dst2(a, b), a, b);
                c.f("log", Mathf.log(a, b), a, b);
                c.f("round", Mathf.round(a, b), a, b);
                c.f("curve", Mathf.curve(a, b), a, b);
                c.f("curveMargin", Mathf.curveMargin(a, b), a, b);
                c.f("map", Mathf.map(a, b, b * 3f), a, b, b * 3f);
                c.f("tan", Mathf.tan(a, b, 2f), a, b, 2f);
                c.f("sin", Mathf.sin(a, b, 1.5f), a, b, 1.5f);
                c.f("cos", Mathf.cos(a, b, 1.5f), a, b, 1.5f);
                c.f("absin", Mathf.absin(a, b, 3f), a, b, 3f);
                c.fz("equal", Mathf.equal(a, b), a, b);
                c.fz("equal", Mathf.equal(a, b, 0.75f), a, b, 0.75f);
                c.fz("zero", Mathf.zero(a, b), a, b);
                c.fz("within", Mathf.within(a, b, 4f), a, b, 4f);
                c.call("roundIntStep", "FI>I", Mathf.round(a * 100f, (int)b), a * 100f, (int)b);
            }
        }
        for(float a : tri){
            for(float b : tri){
                for(float p : unit){
                    c.f("lerp", Mathf.lerp(a, b, p), a, b, p);
                    c.f("slerp", Mathf.slerp(a * 40f, b * 40f, p), a * 40f, b * 40f, p);
                    c.f("slerpRad", Mathf.slerpRad(a, b, p), a, b, p);
                    c.f("approach", Mathf.approach(a, b, p), a, b, p);
                    c.f("clamp", Mathf.clamp(p * 4f, a, b), p * 4f, a, b);
                    c.f("curve", Mathf.curve(p, a / 20f, b / 20f), p, a / 20f, b / 20f);
                    c.f("curveMargin", Mathf.curveMargin(p, a / 20f, b / 20f), p, a / 20f, b / 20f);
                    c.f("map", Mathf.map(p, a, b, b, a * 2f), p, a, b, b, a * 2f);
                    c.f("dst", Mathf.dst(a, b, p, -p * 3f), a, b, p, -p * 3f);
                    c.f("dst2", Mathf.dst2(a, b, p, -p * 3f), a, b, p, -p * 3f);
                    c.f("dstm", Mathf.dstm(a, b, p, -p * 3f), a, b, p, -p * 3f);
                    c.f("dot", Mathf.dot(a, b, p, -p * 3f), a, b, p, -p * 3f);
                    c.fz("within", Mathf.within(a, b, p, -p * 3f, 2f), a, b, p, -p * 3f, 2f);
                    c.call("clamp", "DDD>D", Mathf.clamp((double)p * 4.1, (double)a, (double)b), (double)p * 4.1,
                        (double)a, (double)b);
                }
            }
        }

        // What reads Time: the delta, and the clock for the two-argument sin and absin.
        Time.delta = 1.5f;
        Time.time = 123.25f;
        c.call("@time", "FF>F", 0f, Time.delta, Time.time);
        for(float a : tri){
            for(float p : unit){
                c.f("lerpDelta", Mathf.lerpDelta(a, a * -2f, p), a, a * -2f, p);
                c.f("slerpDelta", Mathf.slerpDelta(a * 30f, a * -20f, p), a * 30f, a * -20f, p);
                c.f("approachDelta", Mathf.approachDelta(a, a * -2f, p), a, a * -2f, p);
            }
            c.f("sin", Mathf.sin(a, 2f), a, 2f);
            c.f("absin", Mathf.absin(a, 2f), a, 2f);
        }
        Time.delta = 1f;
        Time.time = 0f;
        c.call("@time", "FF>F", 0f, Time.delta, Time.time);

        float[][] arrays = {{1f}, {0f, 10f}, {3f, -1f, 4f, 1f, -5f, 9f}};
        for(float[] values : arrays){
            for(float t : unit) c.call("sample", "AF>F", Mathf.sample(values, t), values, t);
        }

        for(int a : ints){
            c.i("digits", Mathf.digits(a), a);
            c.i("nextPowerOfTwo", Mathf.nextPowerOfTwo(a), a);
            c.call("isPowerOfTwo", "I>Z", Mathf.isPowerOfTwo(a), a);
            c.i("log2Int", Mathf.log2(a), a);
            c.call("signBool", "Z>I", Mathf.sign(a > 0), a > 0);
            c.call("num", "Z>I", Mathf.num(a > 0), a > 0);
            long wide = (long)a * 1000003L;
            c.call("digitsLong", "J>I", Mathf.digits(wide), wide);
            for(int b : new int[]{1, 2, 3, 7, 10, -3, -10, 1000}){
                c.i("modInt", Mathf.mod(a, b), a, b);
                c.i("roundInt", Mathf.round(a, b), a, b);
                c.i("clampInt", Mathf.clamp(a, -b * 50, b * 70), a, -b * 50, b * 70);
                c.call("clampLong", "JJJ>J", Mathf.clamp(wide, (long)b * -7000000000L, (long)b * 9000000000L), wide,
                    (long)b * -7000000000L, (long)b * 9000000000L);
            }
        }
        for(int a = -3; a <= 12; a++){
            for(int b = -2; b <= 9; b++) c.i("powInt", Mathf.pow(a, b), a, b);
        }

        // Each the same for the same seed.
        long[] seeds = {0L, 1L, -1L, 7L, 42L, 1000L, 65537L, -123456L, 2147483647L, -2147483648L, 1L << 40,
            -(1L << 52) + 3};
        for(long seed : seeds){
            c.call("randomSeedInt", "NII>I", Mathf.randomSeed(seed, -5, 20), seed, -5, 20);
            c.call("randomSeedInt", "NII>I", Mathf.randomSeed(seed, 0, 16), seed, 0, 16);
            c.call("randomSeed", "NFF>F", Mathf.randomSeed(seed, 120f, 200f), seed, 120f, 200f);
            c.call("randomSeed", "N>F", Mathf.randomSeed(seed), seed);
            c.call("randomSeed", "NF>F", Mathf.randomSeed(seed, 360f), seed, 360f);
            c.call("randomSeedRange", "NF>F", Mathf.randomSeedRange(seed, 50f), seed, 50f);
        }

        // Mathf.rand, in one sequence from a seed: the port replays the calls in order.
        Mathf.rand.setSeed(42);
        c.call("@seed", "N>F", 0f, 42L);
        for(int k = 0; k < 6; k++){
            c.f("range", Mathf.range(5f), 5f);
            c.f("range", Mathf.range(2f, 6f), 2f, 6f);
            c.i("rangeInt", Mathf.range(4), 4);
            c.call("chance", "D>Z", Mathf.chance(0.3), 0.3);
            c.call("chance", "D>Z", Mathf.chance(1.5), 1.5);
            c.call("chanceDelta", "D>Z", Mathf.chanceDelta(0.4), 0.4);
            c.i("randomInt", Mathf.random(9), 9);
            c.i("randomInt", Mathf.random(-4, 12), -4, 12);
            c.call("randomLong", "J>J", Mathf.random(5000000000L), 5000000000L);
            c.call("randomLong", "JJ>J", Mathf.random(-3L, 9000000000L), -3L, 9000000000L);
            c.call("randomBoolean", ">Z", Mathf.randomBoolean());
            c.call("randomBoolean", "F>Z", Mathf.randomBoolean(0.25f), 0.25f);
            c.f("random", Mathf.random());
            c.f("random", Mathf.random(7.5f), 7.5f);
            c.f("random", Mathf.random(-3f, 11f), -3f, 11f);
            c.call("randomSign", ">I", Mathf.randomSign());
            c.f("randomTriangular", Mathf.randomTriangular());
            c.f("randomTriangular", Mathf.randomTriangular(4f), 4f);
            c.f("randomTriangular", Mathf.randomTriangular(-2f, 8f), -2f, 8f);
            c.f("randomTriangular", Mathf.randomTriangular(0f, 10f, 2f), 0f, 10f, 2f);
        }

        java.lang.reflect.Field table = Mathf.class.getDeclaredField("sinTable");
        table.setAccessible(true);
        float[] sin = (float[])table.get(null);
        ByteBuffer bytes = ByteBuffer.allocate(sin.length * 4).order(ByteOrder.LITTLE_ENDIAN);
        for(float f : sin) bytes.putFloat(f);

        return "{\"sinTable\": \"" + Base64.getEncoder().encodeToString(bytes.array()) + "\",\n\"calls\": " + c.out
            + "}\n";
    }

    /** Sample inputs, each deflated by java.util.zip at several levels, all base64. */
    static String zlib() throws Exception{
        Map<String, byte[]> samples = new LinkedHashMap<>();
        samples.put("empty", new byte[0]);
        samples.put("one", new byte[]{42});
        samples.put("text", ("Mindustry is a factory-building game with tower defense and real-time strategy elements. "
            .repeat(40)).getBytes(StandardCharsets.UTF_8));
        samples.put("zeros", new byte[70000]);
        byte[] noise = new byte[50000];
        new Rand(7).nextBytes(noise);
        samples.put("noise", noise);
        // Something shaped like a map's tiles: runs of block ids with a little noise, past the 32K window.
        byte[] tiles = new byte[120000];
        Rand r = new Rand(11);
        for(int i = 0; i < tiles.length; i++) tiles[i] = (byte)((i / 300) % 7 + (r.chance(0.05) ? r.random(40) : 0));
        samples.put("tiles", tiles);

        Base64.Encoder b64 = Base64.getEncoder();
        StringJoiner entries = new StringJoiner(",\n", "{\"samples\": [\n", "\n]}\n");
        for(var e : samples.entrySet()){
            StringJoiner levels = new StringJoiner(", ", "{", "}");
            for(int level : new int[]{0, 1, 6, 9}){
                java.util.zip.Deflater d = new java.util.zip.Deflater(level);
                d.setInput(e.getValue());
                d.finish();
                java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
                byte[] chunk = new byte[4096];
                while(!d.finished()) out.write(chunk, 0, d.deflate(chunk));
                d.end();
                levels.add("\"" + level + "\": \"" + b64.encodeToString(out.toByteArray()) + "\"");
            }
            entries.add("{\"name\": \"" + e.getKey() + "\", \"data\": \"" + b64.encodeToString(e.getValue())
                + "\", \"deflated\": " + levels + "}");
        }
        return entries.toString();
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
