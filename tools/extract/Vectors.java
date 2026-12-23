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
import arc.func.*;
import arc.math.geom.*;
import arc.math.geom.Intersector.MinimumTranslationVector;
import arc.struct.*;
import arc.struct.Queue; // not java.util.Queue
import arc.util.*;
import arc.util.pooling.*;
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
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        java.nio.file.Files.write(dir.resolve("rand.json"), rand().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("zlib.json"), zlib().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("io.json"), io().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("mathf.json"), mathf().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("num.json"), num().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("integer.json"), integer().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("util.json"), util().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("vec2.json"), vec2().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("angles.json"), angles().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("seq.json"), seq().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("sort.json"), sort().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("select.json"), select().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("intseq.json"), intSeq().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("floatseq.json"), floatSeq().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("longseq.json"), longSeq().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("shortseq.json"), shortSeq().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("byteseq.json"), byteSeq().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("boolseq.json"), boolSeq().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("longmap.json"), longMap().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("intqueue.json"), intQueue().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("longqueue.json"), longQueue().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("pqueue.json"), pQueue().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("binaryheap.json"), binaryHeap().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("snapshotseq.json"), snapshotSeq().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("delayedremovalseq.json"), delayedRemovalSeq().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("arraymap.json"), arrayMap().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("point2.json"), point2().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("rect.json"), rect().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("circle.json"), circle().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("interp.json"), interp().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("geometry.json"), geometry().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("noise.json"), noise().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("jval.json"), jval().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("jvalvalues.json"), jvalValues().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("doubletostring.json"), doubleToString().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("scaled.json"), scaled().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("windowedmean.json"), windowedMean().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("bresenham2.json"), bresenham2().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("mat.json"), mat().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("vec3.json"), vec3().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("affine2.json"), affine2().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("polygon.json"), polygon().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("intersector.json"), intersector().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("quadtree.json"), quadTree().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("bezier.json"), bezier().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("objectset.json"), objectSet().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("objectmap.json"), objectMap().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("objectintmap.json"), objectIntMap().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("objectfloatmap.json"), objectFloatMap().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("orderedset.json"), orderedSet().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("orderedmap.json"), orderedMap().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("intset.json"), intSet().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("intmap.json"), intMap().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("intintmap.json"), intIntMap().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("intfloatmap.json"), intFloatMap().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("bits.json"), bits().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("queue.json"), queue().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("character.json"), character().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("strings.json"), strings().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("color.json"), color().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("plane.json"), plane().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("planetgrid.json"), planetGrid().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("tilebitmask.json"), tileBitmask().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("edges.json"), edges().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("buffers.json"), buffers().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("stats.json"), stats().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("drawers.json"), drawers().getBytes(StandardCharsets.UTF_8));
        // Last: loading Team reseeds Mathf.rand from an unseeded Rand.
        java.nio.file.Files.write(dir.resolve("team.json"), team().getBytes(StandardCharsets.UTF_8));
        // After team(): boots the whole game headless, which nothing after Build's vectors may see.
        java.nio.file.Files.write(dir.resolve("build.json"), build().getBytes(StandardCharsets.UTF_8));
    }

    /**
     * Calls to one class's static methods, each with its arguments and result. A call's sig gives the type of each
     * argument and, after '>', of the result, as JVM descriptors do: F float (its bits, an unsigned int), D double
     * (its bits, 16 hex digits), I int, J long (16 hex digits), Z boolean, N a long the port takes as a number (a
     * decimal integer), A a float[] (an array of bits), S a string, V a Vec2 and P any other Position (each as
     * [x, y] in bits), M a Mat (its val in bits), R a new Rand(seed) (the seed, a decimal integer), Q a Point2
     * ([x, y], ints), B a Rect ([x, y, width, height] in bits), C a Circle ([x, y, radius] in bits), W a Vec2[] (an
     * array of V), K an int[], E a double from Math.pow (as D; noise() says why), T a Vec3 ([x, y, z] in bits), X
     * an Affine2 ([m00, m01, m02, m10, m11, m12] in bits), G a Polygon (its private fields, polygonJson()), U a
     * Vec3[] (an array of T) and Y a Plane ([normal.x, normal.y, normal.z, d] in bits). A V may be null. fn is the
     * port's name for the method, which differs from Java's for overloads by type (the port's header lists them). A call with no arguments to a field reads it. An instance method's receiver is its first
     * argument, as it was before the call, and a method that returns its receiver returns it as the call left it.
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

        interface Attempt{
            Object get();
        }

        /**
         * A call that may throw: its result if it returns, and if it throws, "error" with the exception's class in place
         * of "out", which the replay holds the port to erroring on too.
         */
        void attempt(String fn, String sig, Attempt f, Object... args){
            Object result;
            try{
                result = f.get();
            }catch(RuntimeException e){
                String[] parts = sig.split(">", -1);
                StringJoiner a = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < args.length; i++) a.add(encode(parts[0].charAt(i), args[i]));
                out.add("{\"fn\": \"" + fn + "\", \"sig\": \"" + sig + "\", \"args\": " + a + ", \"error\": \""
                    + e.getClass().getSimpleName() + "\"}");
                return;
            }
            call(fn, sig, result, args);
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

        interface VecOp{
            Object apply(Vec2 v);
        }

        /** A Vec2 method: the receiver is recorded as it was before op ran on it. */
        void vec(String fn, String sig, Vec2 receiver, VecOp op, Object... rest){
            Vec2 before = receiver.cpy();
            Object result = op.apply(receiver);
            Object[] args = new Object[rest.length + 1];
            args[0] = before;
            System.arraycopy(rest, 0, args, 1, rest.length);
            call(fn, sig, result, args);
        }

        interface PointOp{
            Object apply(Point2 p);
        }
        /** A Point2 method: the receiver is recorded as it was before op ran on it. */
        void pt(String fn, String sig, Point2 receiver, PointOp op, Object... rest){
            Point2 before = receiver.cpy();
            Object result = op.apply(receiver);
            Object[] args = new Object[rest.length + 1];
            args[0] = before;
            System.arraycopy(rest, 0, args, 1, rest.length);
            call(fn, sig, result, args);
        }

        interface Op<T>{
            Object apply(T t);
        }

        /** A method of any class: the receiver is recorded as before, a copy made before op ran on receiver. */
        <T> void on(String fn, String sig, T before, T receiver, Op<T> op, Object... rest){
            Object result = op.apply(receiver);
            Object[] args = new Object[rest.length + 1];
            args[0] = before;
            System.arraycopy(rest, 0, args, 1, rest.length);
            call(fn, sig, result, args);
        }

        static Object[] box(float[] args){
            Object[] boxed = new Object[args.length];
            for(int k = 0; k < args.length; k++) boxed[k] = args[k];
            return boxed;
        }

        static String bits(float f){
            return Long.toString(Float.floatToRawIntBits(f) & 0xffffffffL);
        }

        static String encode(char type, Object v){
            switch(type){
                case 'V': return v == null ? "null" : "[" + bits(((Vec2)v).x) + ", " + bits(((Vec2)v).y) + "]";
                case 'Q': return "[" + ((Point2)v).x + ", " + ((Point2)v).y + "]";
                case 'T': return "[" + bits(((Vec3)v).x) + ", " + bits(((Vec3)v).y) + ", " + bits(((Vec3)v).z) + "]";
                case 'Y':{
                    Plane p = (Plane)v;
                    return "[" + bits(p.normal.x) + ", " + bits(p.normal.y) + ", " + bits(p.normal.z) + ", " + bits(p.d) + "]";
                }
                case 'G': return polygonJson((Polygon)v);
                case 'X':{
                    Affine2 a = (Affine2)v;
                    return "[" + bits(a.m00) + ", " + bits(a.m01) + ", " + bits(a.m02) + ", " + bits(a.m10) + ", "
                        + bits(a.m11) + ", " + bits(a.m12) + "]";
                }
                case 'B':{
                    Rect r = (Rect)v;
                    return "[" + bits(r.x) + ", " + bits(r.y) + ", " + bits(r.width) + ", " + bits(r.height) + "]";
                }
                case 'C': return "[" + bits(((Circle)v).x) + ", " + bits(((Circle)v).y) + ", " + bits(((Circle)v).radius) + "]";
                case 'W':{
                    StringJoiner j = new StringJoiner(", ", "[", "]");
                    for(Vec2 p : (Vec2[])v) j.add(encode('V', p));
                    return j.toString();
                }
                case 'U':{
                    StringJoiner j = new StringJoiner(", ", "[", "]");
                    for(Vec3 p : (Vec3[])v) j.add(encode('T', p));
                    return j.toString();
                }
                case 'P': return "[" + bits(((Position)v).getX()) + ", " + bits(((Position)v).getY()) + "]";
                case 'M':{
                    StringJoiner j = new StringJoiner(", ", "[", "]");
                    for(float f : ((Mat)v).val) j.add(bits(f));
                    return j.toString();
                }
                case 'R': return Long.toString((Long)v);
                case 'S':{
                    StringBuilder b = new StringBuilder("\"");
                    for(char ch : ((String)v).toCharArray()){
                        if(ch == '"' || ch == '\\') b.append('\\');
                        if(ch < 0x20) b.append(String.format("\\u%04x", (int)ch));
                        else b.append(ch);
                    }
                    return b.append('"').toString();
                }
                case 'F': return Long.toString(Float.floatToRawIntBits((Float)v) & 0xffffffffL);
                case 'D': case 'E': return hex(Double.doubleToRawLongBits((Double)v));
                case 'I': return Integer.toString((Integer)v);
                case 'J': return hex((Long)v);
                case 'N': return Long.toString((Long)v);
                case 'Z': return Boolean.toString((Boolean)v);
                case 'A':{
                    StringJoiner j = new StringJoiner(", ", "[", "]");
                    for(float f : (float[])v) j.add(Long.toString(Float.floatToRawIntBits(f) & 0xffffffffL));
                    return j.toString();
                }
                case 'K': return Arrays.toString((int[])v);
                default: throw new IllegalArgumentException("type " + type);
            }
        }
    }

    /** A Position that isn't a Vec2, as entities and tiles are. */
    static Position pos(float x, float y){
        return new Position(){
            @Override
            public float getX(){
                return x;
            }

            @Override
            public float getY(){
                return y;
            }
        };
    }

    static String vec2(){
        Calls c = new Calls(), m = new Calls(), p = new Calls();
        Rand r = new Rand(23);
        List<Vec2> vs = new ArrayList<>(Arrays.asList(new Vec2(0f, 0f), new Vec2(1f, 0f), new Vec2(0f, 1f),
            new Vec2(3f, 4f), new Vec2(-2.5f, 7.25f), new Vec2(1e-3f, -1e-3f), new Vec2(1000.75f, -12345.678f),
            new Vec2(0.6f, 0.8f), new Vec2(Float.NaN, 1f), new Vec2(-0f, 5f)));
        for(int i = 0; i < 2; i++) vs.add(new Vec2(r.random(-100f, 100f), r.random(-100f, 100f)));
        // A shorter list for the second vector of each pair.
        List<Vec2> others = Arrays.asList(vs.get(0), vs.get(1), vs.get(3), vs.get(4), vs.get(8), vs.get(10));
        float[] fs = {0f, 1f, -1f, 0.5f, 90f, -45f, 1e-6f, 1000f, 0.37f};
        Mat mat = new Mat(new float[]{0.5f, -1.25f, 0f, 2f, 0.75f, 0f, 10f, -3.5f, 1f});

        Time.delta = 1.5f;
        c.call("@time", "FF>F", 0f, Time.delta, Time.time);
        for(Vec2 a : vs){
            c.vec("snap", "V>V", a.cpy(), Vec2::snap);
            c.vec("cpy", "V>V", a.cpy(), Vec2::cpy);
            c.vec("len", "V>F", a.cpy(), Vec2::len);
            c.vec("len2", "V>F", a.cpy(), Vec2::len2);
            c.vec("nor", "V>V", a.cpy(), Vec2::nor);
            c.vec("inv", "V>V", a.cpy(), Vec2::inv);
            c.vec("toString", "V>S", a.cpy(), Vec2::toString);
            c.vec("fromString", "VS>V", new Vec2(), v -> v.fromString(a.toString()), a.toString());
            c.vec("tryFromString", "VS>V", a.cpy(), v -> v.tryFromString(a.toString()), a.toString());
            c.vec("tryFromString", "VS>V", a.cpy(), v -> v.tryFromString("(1,2"), "(1,2");
            c.vec("tryFromString", "VS>V", a.cpy(), v -> v.tryFromString("(x,2)"), "(x,2)");
            c.vec("mul", "VM>V", a.cpy(), v -> v.mul(mat), mat);
            c.vec("angle", "V>F", a.cpy(), Vec2::angle);
            c.vec("angleRad", "V>F", a.cpy(), Vec2::angleRad);
            c.vec("hashCode", "V>I", a.cpy(), Vec2::hashCode);
            c.vec("isNaN", "V>Z", a.cpy(), Vec2::isNaN);
            c.vec("isInfinite", "V>Z", a.cpy(), Vec2::isInfinite);
            c.vec("isUnit", "V>Z", a.cpy(), Vec2::isUnit);
            c.vec("isZero", "V>Z", a.cpy(), Vec2::isZero);
            c.vec("setZero", "V>V", a.cpy(), Vec2::setZero);
            c.vec("getX", "V>F", a.cpy(), Vec2::getX);
            c.vec("getY", "V>F", a.cpy(), Vec2::getY);
            c.vec("unaryMinus", "V>V", a.cpy(), Vec2::unaryMinus);
            for(int dir : new int[]{1, 0, -1}) c.vec("rotate90", "VI>V", a.cpy(), v -> v.rotate90(dir), dir);
            for(float f : fs){
                c.vec("trns", "VFF>V", a.cpy(), v -> v.trns(f, a.x), f, a.x);
                c.vec("trns", "VFFF>V", a.cpy(), v -> v.trns(f, a.y, a.x), f, a.y, a.x);
                c.vec("trnsExact", "VFF>V", a.cpy(), v -> v.trnsExact(f, a.y), f, a.y);
                c.vec("set", "VFF>V", a.cpy(), v -> v.set(f, -f), f, -f);
                c.vec("sub", "VFF>V", a.cpy(), v -> v.sub(f, f * 2f), f, f * 2f);
                c.vec("add", "VFF>V", a.cpy(), v -> v.add(f, f * 2f), f, f * 2f);
                c.vec("dot", "VFF>F", a.cpy(), v -> v.dot(f, f * 2f), f, f * 2f);
                c.vec("scl", "VF>V", a.cpy(), v -> v.scl(f), f);
                c.vec("scl", "VFF>V", a.cpy(), v -> v.scl(f, -f), f, -f);
                c.vec("dst", "VFF>F", a.cpy(), v -> v.dst(f, -f), f, -f);
                c.vec("dst2", "VFF>F", a.cpy(), v -> v.dst2(f, -f), f, -f);
                c.vec("clampLength", "VFF>V", a.cpy(), v -> v.clampLength(f, f * 3f), f, f * 3f);
                c.vec("limit", "VF>V", a.cpy(), v -> v.limit(f), f);
                c.vec("limit2", "VF>V", a.cpy(), v -> v.limit2(f), f);
                c.vec("clamp", "VFF>V", a.cpy(), v -> v.clamp(f, f * 3f), f, f * 3f);
                c.vec("clamp", "VFFFF>V", a.cpy(), v -> v.clamp(-f, -f * 2f, f, f * 2f), -f, -f * 2f, f, f * 2f);
                c.vec("setLength", "VF>V", a.cpy(), v -> v.setLength(f), f);
                c.vec("setLength2", "VF>V", a.cpy(), v -> v.setLength2(f), f);
                c.vec("crs", "VFF>F", a.cpy(), v -> v.crs(f, f * 2f), f, f * 2f);
                c.vec("setAngle", "VF>V", a.cpy(), v -> v.setAngle(f), f);
                c.vec("setAngleRad", "VF>V", a.cpy(), v -> v.setAngleRad(f), f);
                c.vec("rotateTo", "VFF>V", a.cpy(), v -> v.rotateTo(f, 10f), f, 10f);
                c.vec("rotate", "VF>V", a.cpy(), v -> v.rotate(f), f);
                c.vec("rotateRad", "VF>V", a.cpy(), v -> v.rotateRad(f), f);
                c.vec("rotateRadExact", "VF>V", a.cpy(), v -> v.rotateRadExact(f), f);
                c.vec("lerpDelta", "VFFF>V", a.cpy(), v -> v.lerpDelta(f, -f, 0.25f), f, -f, 0.25f);
                c.vec("lerp", "VFFF>V", a.cpy(), v -> v.lerp(f, -f, 0.25f), f, -f, 0.25f);
                c.vec("epsilonEquals", "VFFF>Z", a.cpy(), v -> v.epsilonEquals(f, f, 0.5f), f, f, 0.5f);
                c.vec("epsilonEquals", "VFF>Z", a.cpy(), v -> v.epsilonEquals(f, f), f, f);
                c.vec("isUnit", "VF>Z", a.cpy(), v -> v.isUnit(f), f);
                c.vec("isZero", "VF>Z", a.cpy(), v -> v.isZero(f), f);
                c.vec("angleTo", "VFF>F", a.cpy(), v -> v.angleTo(f, -f), f, -f);
                c.vec("within", "VFFF>Z", a.cpy(), v -> v.within(f, -f, 3f), f, -f, 3f);
            }
            for(Vec2 b : others){
                Position q = pos(b.y, b.x);
                c.vec("div", "VV>V", a.cpy(), v -> v.div(b), b);
                c.vec("set", "VV>V", a.cpy(), v -> v.set(b), b);
                c.vec("set", "VP>V", a.cpy(), v -> v.set(q), q);
                c.vec("sub", "VV>V", a.cpy(), v -> v.sub(b), b);
                c.vec("sub", "VP>V", a.cpy(), v -> v.sub(q), q);
                c.vec("add", "VV>V", a.cpy(), v -> v.add(b), b);
                c.vec("add", "VP>V", a.cpy(), v -> v.add(q), q);
                c.vec("add", "VVF>V", a.cpy(), v -> v.add(b, 0.5f), b, 0.5f);
                c.vec("dot", "VV>F", a.cpy(), v -> v.dot(b), b);
                c.vec("scl", "VV>V", a.cpy(), v -> v.scl(b), b);
                c.vec("mulAdd", "VVF>V", a.cpy(), v -> v.mulAdd(b, 1.5f), b, 1.5f);
                c.vec("mulAdd", "VVV>V", a.cpy(), v -> v.mulAdd(b, a), b, a);
                c.vec("dst", "VV>F", a.cpy(), v -> v.dst(b), b);
                c.vec("dst", "VP>F", a.cpy(), v -> v.dst(q), q);
                c.vec("dst2", "VV>F", a.cpy(), v -> v.dst2(b), b);
                c.vec("dst2", "VP>F", a.cpy(), v -> v.dst2(q), q);
                c.vec("crs", "VV>F", a.cpy(), v -> v.crs(b), b);
                c.vec("angle", "VV>F", a.cpy(), v -> v.angle(b), b);
                c.vec("angleRad", "VV>F", a.cpy(), v -> v.angleRad(b), b);
                c.vec("rotateAround", "VVF>V", a.cpy(), v -> v.rotateAround(b, 30f), b, 30f);
                c.vec("rotateAroundRad", "VVF>V", a.cpy(), v -> v.rotateAroundRad(b, 0.5f), b, 0.5f);
                c.vec("approachDelta", "VVF>V", a.cpy(), v -> v.approachDelta(b, 2f), b, 2f);
                c.vec("approach", "VVF>V", a.cpy(), v -> v.approach(b, 3f), b, 3f);
                c.vec("lerpPast", "VVF>V", a.cpy(), v -> v.lerpPast(b, 1.25f), b, 1.25f);
                c.vec("lerpDelta", "VPF>V", a.cpy(), v -> v.lerpDelta(q, 0.25f), q, 0.25f);
                c.vec("lerp", "VPF>V", a.cpy(), v -> v.lerp(q, 0.25f), q, 0.25f);
                c.vec("lerp", "VVF>V", a.cpy(), v -> v.lerp(b, 0.75f), b, 0.75f);
                c.vec("equals", "VV>Z", a.cpy(), v -> v.equals(b), b);
                c.vec("epsilonEquals", "VVF>Z", a.cpy(), v -> v.epsilonEquals(b, 50f), b, 50f);
                c.vec("epsilonEquals", "VV>Z", a.cpy(), v -> v.epsilonEquals(b), b);
                c.vec("isOnLine", "VV>Z", a.cpy(), v -> v.isOnLine(b), b);
                c.vec("isOnLine", "VVF>Z", a.cpy(), v -> v.isOnLine(b, 1f), b, 1f);
                c.vec("isCollinear", "VV>Z", a.cpy(), v -> v.isCollinear(b), b);
                c.vec("isCollinear", "VVF>Z", a.cpy(), v -> v.isCollinear(b, 1f), b, 1f);
                c.vec("isCollinearOpposite", "VV>Z", a.cpy(), v -> v.isCollinearOpposite(b), b);
                c.vec("isCollinearOpposite", "VVF>Z", a.cpy(), v -> v.isCollinearOpposite(b, 1f), b, 1f);
                c.vec("isPerpendicular", "VV>Z", a.cpy(), v -> v.isPerpendicular(b), b);
                c.vec("isPerpendicular", "VVF>Z", a.cpy(), v -> v.isPerpendicular(b, 1f), b, 1f);
                c.vec("hasSameDirection", "VV>Z", a.cpy(), v -> v.hasSameDirection(b), b);
                c.vec("hasOppositeDirection", "VV>Z", a.cpy(), v -> v.hasOppositeDirection(b), b);
                c.vec("angleTo", "VP>F", a.cpy(), v -> v.angleTo(q), q);
                c.vec("within", "VPF>Z", a.cpy(), v -> v.within(q, 40f), q, 40f);
                c.vec("plus", "VV>V", a.cpy(), v -> v.plus(b), b);
                c.vec("minus", "VV>V", a.cpy(), v -> v.minus(b), b);
                c.vec("times", "VV>V", a.cpy(), v -> v.times(b), b);

                Position pa = pos(a.x, a.y);
                p.call("dst", "PP>F", pa.dst(q), pa, q);
                p.call("dst2", "PP>F", pa.dst2(q), pa, q);
                p.call("dst", "PFF>F", pa.dst(b.x, 2f), pa, b.x, 2f);
                p.call("dst2", "PFF>F", pa.dst2(b.x, 2f), pa, b.x, 2f);
                p.call("within", "PPF>Z", pa.within(q, 40f), pa, q, 40f);
                p.call("within", "PFFF>Z", pa.within(b.x, 2f, 40f), pa, b.x, 2f, 40f);
                p.call("angleTo", "PP>F", pa.angleTo(q), pa, q);
                p.call("angleTo", "PFF>F", pa.angleTo(b.x, 2f), pa, b.x, 2f);

                for(float f : new float[]{0f, 5f, 50f}){
                    Vec2 vel = new Vec2(b.y * 0.1f, -b.x * 0.1f);
                    m.call("arrive", "FFFFVFFFF>V", Mathf.arrive(a.x, a.y, b.x, b.y, vel, 20f, f, 4f, 2f), a.x, a.y,
                        b.x, b.y, vel, 20f, f, 4f, 2f);
                    m.call("arrivePosition", "PPVFFFF>V", Mathf.arrive(pa, q, vel, f, 1f, 4f, 2f), pa, q, vel, f, 1f,
                        4f, 2f);
                }
            }
        }
        Time.delta = 1f;
        c.call("@time", "FF>F", 0f, Time.delta, Time.time);

        // What draws from Mathf.rand, in one sequence, and from a Rand of its own.
        Mathf.rand.setSeed(99);
        c.call("@seed", "N>F", 0f, 99L);
        for(Vec2 a : vs){
            c.vec("rnd", "VF>V", a.cpy(), v -> v.rnd(3f), 3f);
            c.vec("setToRandomDirection", "V>V", a.cpy(), Vec2::setToRandomDirection);
            long seed = (long)(a.x * 1000);
            c.vec("setToRandomDirection", "VR>V", a.cpy(), v -> v.setToRandomDirection(new Rand(seed)), seed);
        }

        return "{\"calls\": " + c.out + ",\n\"position\": " + p.out + ",\n\"mathf\": " + m.out + "}\n";
    }

    static String angles(){
        Calls c = new Calls();
        // Round angles for the edges, and random ones, whose differences a float can't always hold.
        Rand r = new Rand(29);
        float[] as = {0f, -0f, 1f, -1f, 45f, 90f, 135f, 180f, 225f, 270f, 315f, 359.5f, 360f, 361f, -90f, -359f, 720f,
            1000.75f, 0.5f, Float.NaN, r.random(-720f, 720f), r.random(-720f, 720f), r.random(0f, 1f), r.random(300f)};
        float[] bs = {0f, -0f, 1f, 90f, 180f, 270f, 359.5f, 361f, -90f, Float.NaN, r.random(-720f, 720f),
            r.random(360f)};
        float[] speeds = {0f, 0.37f, 5f, 200f};
        for(float a : as){
            c.f("angle", Angles.angle(a, a * 0.5f - 3f), a, a * 0.5f - 3f);
            for(float b : bs){
                c.f("forwardDistance", Angles.forwardDistance(a, b), a, b);
                c.f("backwardDistance", Angles.backwardDistance(a, b), a, b);
                c.f("angleDist", Angles.angleDist(a, b), a, b);
                c.f("angle", Angles.angle(a, b, b * 0.5f, a - 2f), a, b, b * 0.5f, a - 2f);
                c.f("angleRad", Angles.angleRad(a, b, b * 0.5f, a - 2f), a, b, b * 0.5f, a - 2f);
                c.f("trnsx", Angles.trnsx(a, b), a, b);
                c.f("trnsy", Angles.trnsy(a, b), a, b);
                c.f("trnsx", Angles.trnsx(a, b, 3f), a, b, 3f);
                c.f("trnsy", Angles.trnsy(a, b, 3f), a, b, 3f);
                for(float s : speeds){
                    c.fz("within", Angles.within(a, b, s), a, b, s);
                    c.fz("near", Angles.near(a, b, s), a, b, s);
                    c.f("clampRange", Angles.clampRange(a, b, s), a, b, s);
                    c.f("moveToward", Angles.moveToward(a, b, s), a, b, s);
                }
            }
        }

        // What hands its points to a consumer: each call's points in order, as floats.
        for(int points : new int[]{1, 3, 8}){
            for(float length : new float[]{1f, 7.5f}){
                c.call("circleVectors", "IF>A", collect(cons -> Angles.circleVectors(points, length, cons)), points,
                    length);
                c.call("circleVectors", "IFF>A", collect(cons -> Angles.circleVectors(points, length, 22.5f, cons)),
                    points, length, 22.5f);
            }
        }
        for(long seed : new long[]{0L, 5L, -77L, 123456789L}){
            c.call("randVectors", "NIF>A", collect(cons -> Angles.randVectors(seed, 6, 4f, cons)), seed, 6, 4f);
            c.call("randLenVectors", "NIF>A", collect(cons -> Angles.randLenVectors(seed, 6, 4f, cons)), seed, 6, 4f);
            c.call("randLenVectors", "NIFF>A", collect(cons -> Angles.randLenVectors(seed, 6, 1f, 4f, cons)), seed, 6,
                1f, 4f);
            c.call("randLenVectors", "NIFFF>A", collect(cons -> Angles.randLenVectors(seed, 6, 4f, 90f, 30f, cons)),
                seed, 6, 4f, 90f, 30f);
            c.call("randLenVectors", "NIFFFF>A",
                collect(cons -> Angles.randLenVectors(seed, 6, 4f, 90f, 30f, 2f, cons)), seed, 6, 4f, 90f, 30f, 2f);
            c.call("randLenVectorsParticle", "NFIF>A", collect4(cons -> Angles.randLenVectors(seed, 0.4f, 5, 8f, cons)),
                seed, 0.4f, 5, 8f);
            c.call("randLenVectorsParticle", "NFIFFF>A",
                collect4(cons -> Angles.randLenVectors(seed, 0.4f, 5, 8f, 45f, 10f, cons)), seed, 0.4f, 5, 8f, 45f, 10f);
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    static float[] collect(arc.func.Cons<arc.func.Floatc2> run){
        List<Float> out = new ArrayList<>();
        run.get((x, y) -> {
            out.add(x);
            out.add(y);
        });
        return unbox(out);
    }

    static float[] collect4(arc.func.Cons<Angles.ParticleConsumer> run){
        List<Float> out = new ArrayList<>();
        run.get((x, y, fin, fout) -> {
            out.add(x);
            out.add(y);
            out.add(fin);
            out.add(fout);
        });
        return unbox(out);
    }

    static float[] unbox(List<Float> values){
        float[] out = new float[values.size()];
        for(int i = 0; i < out.length; i++) out[i] = values.get(i);
        return out;
    }

    /** Java's own views of floats: Float.toString and Float.floatToIntBits, each by the float's raw bits. */
    /**
     * Seq scripts: random operations on a Seq<Integer>, ordered and unordered, each step with its op, its arguments,
     * its result, and the items and the capacity (items.length) after it. Elements are 0 to 9, so equal ones are common, or null, written -1 (a JSON
     * null would leave a hole in the port's array). An op that throws has the result "error". Mathf.rand is seeded
     * with the script's number at its start, for shuffle and random. The ops' names are the port's: an op named for a
     * predicate (removeBoolfEq) builds it from its last argument, as the spec says.
     */
    static String seq(){
        Rand pick = new Rand(11);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 30; script++){
            boolean ordered = script % 2 == 0;
            Seq<Integer> s = new Seq<>(ordered, 4, Integer.class);
            Mathf.rand.setSeed(script);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int size = s.size;
                Integer v = element(pick), w = element(pick);
                int i = pick.random(-1, size), j = pick.random(-1, size);
                int choice = pick.random(0, size > 20 ? 50 : 40);
                if(choice > 40) choice = 6 + (choice - 41) % 4; // a long Seq removes more
                String op;
                List<Object> args = new ArrayList<>();
                Object result;
                try{
                    switch(choice){
                        case 0: op = "add"; args.add(v); s.add(v); result = null; break;
                        case 1: op = "add2"; args.add(v); args.add(w); s.add(v, w); result = null; break;
                        case 2: {
                            op = "add4";
                            Integer x = element(pick), y = element(pick);
                            args.add(v); args.add(w); args.add(x); args.add(y);
                            s.add(v, w, x, y);
                            result = null;
                            break;
                        }
                        case 3: {
                            op = "addAllArray";
                            Integer[] array = elements(pick, pick.random(0, 4));
                            args.addAll(Arrays.asList(array));
                            s.addAll(array);
                            result = null;
                            break;
                        }
                        case 4: {
                            op = "addAllRange";
                            Integer[] array = elements(pick, 5);
                            int start = pick.random(0, 5), count = pick.random(0, 5 - start);
                            args.add(start); args.add(count); args.addAll(Arrays.asList(array));
                            s.addAll(array, start, count);
                            result = null;
                            break;
                        }
                        case 5: {
                            op = "addAllSeq";
                            Integer[] array = elements(pick, pick.random(0, 3));
                            args.addAll(Arrays.asList(array));
                            s.addAll(new Seq<>(array));
                            result = null;
                            break;
                        }
                        case 6: op = "removeInt"; args.add(i); result = s.remove((int)i); break;
                        case 7: op = "remove"; args.add(v); result = s.remove((Integer)v); break;
                        case 8: op = "removeIdentity"; args.add(v); result = s.remove(v, true); break;
                        case 9: {
                            op = "removeRange";
                            int end = pick.random(i, size);
                            args.add(i); args.add(end);
                            s.removeRange(i, end);
                            result = null;
                            break;
                        }
                        case 10: {
                            op = "removeAllSeq";
                            Integer[] array = nonNull(pick, pick.random(0, 3));
                            args.addAll(Arrays.asList(array));
                            result = s.removeAll(new Seq<>(array));
                            break;
                        }
                        case 11: {
                            op = "removeAllSeqIdentity";
                            Integer[] array = elements(pick, pick.random(0, 3));
                            args.addAll(Arrays.asList(array));
                            result = s.removeAll(new Seq<>(array), true);
                            break;
                        }
                        case 12: op = "insert"; args.add(i + 1); args.add(v); s.insert(i + 1, v); result = null; break;
                        case 13: op = "swap"; args.add(i); args.add(j); s.swap(i, j); result = null; break;
                        case 14: op = "set"; args.add(i); args.add(v); s.set(i, v); result = null; break;
                        case 15: op = "replace"; args.add(v); args.add(w); result = s.replace(v, w); break;
                        case 16: op = "indexOf"; args.add(v); result = s.indexOf(v); break;
                        case 17: op = "lastIndexOf"; args.add(v); result = s.lastIndexOf(v, false); break;
                        case 18: op = "contains"; args.add(v); result = s.contains(v); break;
                        case 19: op = "pop"; result = s.pop(); break;
                        case 20: op = "peek"; result = s.peek(); break;
                        case 21: op = "first"; result = s.first(); break;
                        case 22: op = "truncate"; args.add(i); s.truncate(i); result = null; break;
                        case 23: op = "setSize"; args.add(j + 2); s.setSize(j + 2); result = null; break;
                        case 24: op = "reverse"; s.reverse(); result = null; break;
                        case 25: op = "shuffle"; s.shuffle(); result = null; break;
                        case 26: op = "random"; result = s.random(); break;
                        case 27: op = "randomExclude"; args.add(v); result = s.random(v); break;
                        case 28: op = "get"; args.add(i); result = s.get(i); break;
                        case 29: {
                            // An unordered Seq hashes by identity, which differs from run to run: write only that.
                            op = "hashCode";
                            result = ordered ? (Object)s.hashCode() : s.hashCode() == System.identityHashCode(s) ? "identity" : "other";
                            break;
                        }
                        case 30: op = "toString"; result = s.toString() + "|" + s.toString("; "); break;
                        case 31: op = "addUnique"; args.add(v); result = s.addUnique(v); break;
                        case 32: op = "removeBoolfEq"; args.add(v); result = s.remove((Boolf<Integer>)x -> Objects.equals(x, v)); break;
                        case 33: op = "removeAllLess"; args.add(v); s.removeAll(x -> x != null && v != null && x < v); result = null; break;
                        case 34: op = "countLess"; args.add(v); result = s.count(x -> x != null && v != null && x < v); break;
                        case 35: op = "indexOfBoolfEq"; args.add(v); result = s.indexOf((Boolf<Integer>)x -> Objects.equals(x, v)); break;
                        case 36: op = "sum"; result = s.sum(x -> x == null ? 100 : x); break;
                        case 37: op = "minFloatf"; result = s.min((Floatf<Integer>)x -> x == null ? 4.5f : x); break;
                        case 38: op = "maxFloatf"; result = s.max((Floatf<Integer>)x -> x == null ? 4.5f : x); break;
                        case 39: op = "min"; result = s.min((Comparator<Integer>)(a, b) -> Integer.compare(a == null ? 5 : a, b == null ? 5 : b)); break;
                        default: {
                            op = "equalsCopy";
                            Seq<Integer> copy = new Seq<>(s);
                            if(v != null && copy.size > 0) copy.set(0, v);
                            args.add(v);
                            result = s.equals(copy) + "|" + copy.equals(s) + "|" + s.equals(s);
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    op = opName(choice);
                    result = "error";
                }
                StringJoiner items = new StringJoiner(", ", "[", "]");
                for(int k = 0; k < s.size; k++) items.add(json(s.items[k]));
                StringJoiner argText = new StringJoiner(", ", "[", "]");
                for(Object a : args) argText.add(json(a));
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argText + ", \"result\": " + json(result) + ", \"items\": " + items + ", \"capacity\": " + s.items.length + "}");
            }
            scripts.add("{\"ordered\": " + ordered + ", \"seed\": " + script + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    // The op names in seq(), for a step that threw before it named its op.
    static String opName(int choice){
        String[] names = {"add", "add2", "add4", "addAllArray", "addAllRange", "addAllSeq", "removeInt", "remove",
            "removeIdentity", "removeRange", "removeAllSeq", "removeAllSeqIdentity", "insert", "swap", "set", "replace",
            "indexOf", "lastIndexOf", "contains", "pop", "peek", "first", "truncate", "setSize", "reverse", "shuffle",
            "random", "randomExclude", "get", "hashCode", "toString", "addUnique", "removeBoolfEq", "removeAllLess",
            "countLess", "indexOfBoolfEq", "sum", "minFloatf", "maxFloatf", "min"};
        return choice < names.length ? names[choice] : "equalsCopy";
    }

    static Integer element(Rand pick){
        return pick.chance(0.08) ? null : pick.random(0, 9);
    }

    static Integer[] elements(Rand pick, int n){
        Integer[] out = new Integer[n];
        for(int k = 0; k < n; k++) out[k] = element(pick);
        return out;
    }

    static Integer[] nonNull(Rand pick, int n){
        Integer[] out = new Integer[n];
        for(int k = 0; k < n; k++) out[k] = pick.random(0, 9);
        return out;
    }

    // A seq() value: an element (null is -1), an int, a boolean or a string.
    static String json(Object o){
        if(o == null) return "-1";
        if(o instanceof String) return "\"" + o + "\"";
        return o.toString();
    }

    /**
     * Sorts that Arc's Sort ran, in order, on one Sort: its TimSort keeps minGallop from one sort to the next. Each case
     * sorts the ids 0 to n-1 by keys from a pattern (sortKeys, which the spec rebuilds with the same Rand), through a
     * Comparator or through Comparable items, over the whole array or a range. It writes how many comparisons it made,
     * a hash of them (h = 31 * h + 4096 * a + b over each compare(a, b), as ints), a hash of the order it left
     * (h = 31 * h + id), and whether it threw. The "nan" pattern's comparison is inconsistent, as a float comparator's
     * is with NaN: a key divisible by 3 equals every other key, which can make TimSort throw.
     */
    static String sort(){
        Sort sort = new Sort();
        int[] sizes = {0, 1, 2, 3, 7, 31, 32, 33, 63, 64, 65, 100, 250, 513, 1000, 2500};
        String[] patterns = {"random", "few", "ascending", "descending", "noisy", "sawtooth", "pipe", "equal", "runs",
            "halves", "ladder", "nan"};
        StringJoiner out = new StringJoiner(",\n", "{\"sorts\": [\n", "\n]}\n");
        int seed = 0;
        for(String pattern : patterns){
            for(int n : sizes){
                for(int kind = 0; kind < 2; kind++){
                    seed++;
                    int[] keys = sortKeys(pattern, n, new Rand(seed));
                    boolean nan = pattern.equals("nan");
                    int lo = 0, hi = n;
                    if(seed % 5 == 0 && n > 4){
                        lo = 2;
                        hi = n - 1;
                    }
                    sortCalls = 0;
                    sortHash = 0;
                    boolean error = false;
                    int orderHash = 0;
                    try{
                        if(kind == 0){
                            Integer[] a = new Integer[n];
                            for(int i = 0; i < n; i++) a[i] = i;
                            try{
                                sort.sort(a, (x, y) -> sortCompare(x, y, keys, nan), lo, hi);
                            }finally{
                                for(Integer id : a) orderHash = 31 * orderHash + id;
                            }
                        }else{
                            SortItem[] a = new SortItem[n];
                            for(int i = 0; i < n; i++) a[i] = new SortItem(i, keys, nan);
                            try{
                                sort.sort(a, lo, hi);
                            }finally{
                                for(SortItem item : a) orderHash = 31 * orderHash + item.id;
                            }
                        }
                    }catch(IllegalArgumentException e){
                        error = true;
                    }
                    out.add("{\"pattern\": \"" + pattern + "\", \"n\": " + n + ", \"seed\": " + seed + ", \"comparable\": "
                        + (kind == 1) + ", \"lo\": " + lo + ", \"hi\": " + hi + ", \"calls\": " + sortCalls
                        + ", \"callHash\": " + sortHash + ", \"orderHash\": " + orderHash + ", \"error\": " + error + "}");
                }
            }
        }
        return out.toString();
    }

    /**
     * Selections that Arc's Seq.selectRankedIndex made, each on a new Seq of the ids 0 to n-1 by keys from sortKeys,
     * for the lowest, the highest, the median and a random rank: the index it returned, its comparisons (hashed as
     * sort() hashes them) and the order it left the Seq in, which quickselect partly sorts (h = 31 * h + id).
     */
    static String select(){
        StringJoiner out = new StringJoiner(",\n", "{\"selects\": [\n", "\n]}\n");
        String[] patterns = {"random", "few", "ascending", "descending", "equal", "pipe"};
        int[] sizes = {1, 2, 3, 5, 10, 33, 100, 400};
        int seed = 1000;
        for(String pattern : patterns){
            for(int n : sizes){
                seed++;
                Rand r = new Rand(seed);
                int[] keys = sortKeys(pattern, n, r);
                int[] ranks = {1, n, (n + 1) / 2, 1 + r.random(n - 1)};
                for(int k : ranks){
                    Seq<Integer> s = new Seq<>();
                    for(int i = 0; i < n; i++) s.add(i);
                    sortCalls = 0;
                    sortHash = 0;
                    int index = s.selectRankedIndex((x, y) -> sortCompare(x, y, keys, false), k);
                    int orderHash = 0;
                    for(int i = 0; i < n; i++) orderHash = 31 * orderHash + s.get(i);
                    out.add("{\"pattern\": \"" + pattern + "\", \"n\": " + n + ", \"seed\": " + seed + ", \"k\": " + k
                        + ", \"index\": " + index + ", \"calls\": " + sortCalls + ", \"callHash\": " + sortHash
                        + ", \"orderHash\": " + orderHash + "}");
                }
            }
        }
        return out.toString();
    }

    /**
     * IntSeq scripts, as seq() writes Seq's: random operations, ordered and unordered, each step with its op, its
     * arguments, its result (null for none, "error" if it threw), and the whole backing array and its length after it,
     * so what Java leaves past size counts too. Mathf.rand is seeded with the script's number, and shuffleRand's Rand
     * with the step's. pop and peek run only on a non-empty IntSeq: on an empty one Java's pop takes one from size as
     * it throws.
     */
    static String intSeq(){
        Rand pick = new Rand(13);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        int[] factors = {-3, 2, 46341, 100000};
        for(int script = 0; script < 24; script++){
            boolean ordered = script % 2 == 0;
            IntSeq s = new IntSeq(ordered, 4);
            Mathf.rand.setSeed(script);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int size = s.size;
                int v = pick.random(0, 9), w = pick.random(0, 9);
                int i = pick.random(-1, size), j = pick.random(-1, size);
                int choice = pick.random(0, size > 20 ? 48 : 40);
                if(choice > 40) choice = 16 + (choice - 41) % 4;
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: op = "add"; args.add(v); s.add(v); break;
                        case 1: op = "add2"; args.add(v); args.add(w); s.add(v, w); break;
                        case 2: op = "add3"; args.add(v); args.add(w); args.add(7); s.add(v, w, 7); break;
                        case 3: op = "add4"; args.add(v); args.add(w); args.add(7); args.add(8); s.add(v, w, 7, 8); break;
                        case 4: {
                            op = "addAllArray";
                            int[] array = new int[pick.random(0, 4)];
                            for(int k = 0; k < array.length; k++) array[k] = pick.random(0, 9);
                            for(int x : array) args.add(x);
                            s.addAll(array);
                            break;
                        }
                        case 5: {
                            op = "addAllRange";
                            int[] array = {4, 5, 6, 7, 8};
                            int offset = pick.random(0, 5), length = pick.random(0, 5 - offset);
                            args.add(offset); args.add(length);
                            s.addAll(array, offset, length);
                            break;
                        }
                        case 6: {
                            op = "addAllSeq";
                            IntSeq other = IntSeq.with(v, w);
                            args.add(v); args.add(w);
                            s.addAll(other);
                            break;
                        }
                        case 7: op = "get"; args.add(i); result = s.get(i); break;
                        case 8: op = "set"; args.add(i); args.add(v); s.set(i, v); break;
                        case 9: op = "incr"; args.add(i); args.add(v); s.incr(i, v); break;
                        case 10: {
                            op = "mul";
                            int factor = factors[pick.random(0, 3)];
                            args.add(i); args.add(factor);
                            s.mul(i, factor);
                            break;
                        }
                        case 11: op = "insert"; args.add(i + 1); args.add(v); s.insert(i + 1, v); break;
                        case 12: op = "swap"; args.add(i); args.add(j); s.swap(i, j); break;
                        case 13: op = "contains"; args.add(v); result = s.contains(v); break;
                        case 14: op = "indexOf"; args.add(v); result = s.indexOf(v); break;
                        case 15: op = "lastIndexOf"; args.add(v); result = s.lastIndexOf(v); break;
                        case 16: op = "removeValue"; args.add(v); result = s.removeValue(v); break;
                        case 17: op = "removeIndex"; args.add(i); result = s.removeIndex(i); break;
                        case 18: {
                            op = "removeRange";
                            int end = pick.random(i, size);
                            args.add(i); args.add(end);
                            s.removeRange(i, end);
                            break;
                        }
                        case 19: op = "removeAll"; args.add(v); args.add(w); result = s.removeAll(IntSeq.with(v, w)); break;
                        case 20: op = "pop"; if(size > 0) result = s.pop(); break;
                        case 21: op = "peek"; if(size > 0) result = s.peek(); break;
                        case 22: op = "first"; result = s.first(); break;
                        case 23: op = "clear"; s.clear(); break;
                        case 24: op = "shrink"; s.shrink(); break;
                        case 25: op = "ensureCapacity"; args.add(j); s.ensureCapacity(j); break;
                        case 26: op = "setSize"; args.add(j + 3); s.setSize(j + 3); break;
                        case 27: op = "sort"; s.sort(); break;
                        case 28: op = "reverse"; s.reverse(); break;
                        case 29: op = "shuffle"; s.shuffle(); break;
                        case 30: op = "shuffleRand"; args.add(step); s.shuffle(new Rand(step)); break;
                        case 31: op = "truncate"; args.add(i + 1); s.truncate(i + 1); break;
                        case 32: op = "random"; result = s.random(); break;
                        case 33: op = "hashCode"; result = ordered ? (Object)s.hashCode() : "identity"; break;
                        case 34: op = "toString"; result = s.toString() + "|" + s.toString("; "); break;
                        case 35: op = "sum"; result = s.sum(); break;
                        case 36: op = "count"; args.add(v); result = s.count(v); break;
                        case 37: op = "mode"; result = s.mode(); break;
                        case 38: op = "addUnique"; args.add(v); result = s.addUnique(v); break;
                        case 39: {
                            op = "chunked";
                            int chunk = pick.random(1, 4);
                            args.add(chunk);
                            StringBuilder out = new StringBuilder();
                            s.chunked(chunk, slice -> out.append(Arrays.toString(slice)));
                            result = out.toString();
                            break;
                        }
                        default: {
                            op = "equalsCopy";
                            IntSeq copy = new IntSeq(s);
                            if(copy.size > 0) copy.set(0, v);
                            args.add(v);
                            result = s.equals(copy) + "|" + copy.equals(s) + "|" + s.equals(s);
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner items = new StringJoiner(", ", "[", "]");
                for(int x : s.items) items.add(Integer.toString(x));
                StringJoiner argText = new StringJoiner(", ", "[", "]");
                for(Object a : args) argText.add(a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argText + ", \"result\": " + primJson(result) + ", \"size\": "
                    + s.size + ", \"items\": " + items + "}");
            }
            scripts.add("{\"ordered\": " + ordered + ", \"seed\": " + script + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * LongSeq scripts, as intSeq() writes IntSeq's, with every long written as 16 hex digits: the long arguments, a
     * long result and the backing array. Values come from a list with 0, both ends of the range, longs past 32 bits
     * and longs whose halves cancel in hashCode, so incr, mul, sort and hashCode carry and wrap as Java's do.
     * lastIndexOf takes a char, as Java's lastIndexOf(char) does: its argument is the char's number.
     */
    static String longSeq(){
        Rand pick = new Rand(67);
        long[] values = {0L, 1L, -1L, 7L, 65L, 0x100000000L, 0xffffffffL, -0x100000000L, Long.MIN_VALUE, Long.MAX_VALUE,
            0x123456789abcdef0L, 0x0000000500000005L, -5L};
        long[] factors = {-3L, 2L, 0x100000001L, Long.MIN_VALUE, 0xfedcba9876543210L};
        char[] chars = {0, 1, 7, 65, 0xffff};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            boolean ordered = script % 2 == 0;
            LongSeq s = new LongSeq(ordered, 4);
            Mathf.rand.setSeed(script);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int size = s.size;
                long v = values[pick.random(0, values.length - 1)], w = values[pick.random(0, values.length - 1)];
                int i = pick.random(-1, size), j = pick.random(-1, size);
                int choice = pick.random(0, size > 20 ? 44 : 36);
                if(choice > 36) choice = 16 + (choice - 37) % 4;
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: op = "add"; args.add(v); s.add(v); break;
                        case 1: op = "add2"; args.add(v); args.add(w); s.add(v, w); break;
                        case 2: op = "add3"; args.add(v); args.add(w); args.add(7L); s.add(v, w, 7L); break;
                        case 3: op = "add4"; args.add(v); args.add(w); args.add(7L); args.add(-1L); s.add(v, w, 7L, -1L); break;
                        case 4: {
                            op = "addAllArray";
                            long[] array = new long[pick.random(0, 4)];
                            for(int k = 0; k < array.length; k++) array[k] = values[pick.random(0, values.length - 1)];
                            for(long x : array) args.add(x);
                            s.addAll(array);
                            break;
                        }
                        case 5: {
                            op = "addAllRange";
                            long[] array = {4L, 5L, Long.MIN_VALUE, 0x100000000L, -8L};
                            int offset = pick.random(0, 5), length = pick.random(0, 5 - offset);
                            args.add(offset); args.add(length);
                            s.addAll(array, offset, length);
                            break;
                        }
                        case 6: op = "addAllSeq"; args.add(v); args.add(w); s.addAll(LongSeq.with(v, w)); break;
                        case 7: op = "get"; args.add(i); result = s.get(i); break;
                        case 8: op = "set"; args.add(i); args.add(v); s.set(i, v); break;
                        case 9: op = "incr"; args.add(i); args.add(v); s.incr(i, v); break;
                        case 10: {
                            op = "mul";
                            long factor = factors[pick.random(0, factors.length - 1)];
                            args.add(i); args.add(factor);
                            s.mul(i, factor);
                            break;
                        }
                        case 11: op = "insert"; args.add(i + 1); args.add(v); s.insert(i + 1, v); break;
                        case 12: op = "swap"; args.add(i); args.add(j); s.swap(i, j); break;
                        case 13: op = "contains"; args.add(v); result = s.contains(v); break;
                        case 14: op = "indexOf"; args.add(v); result = s.indexOf(v); break;
                        case 15: {
                            op = "lastIndexOf";
                            char c = chars[pick.random(0, chars.length - 1)];
                            args.add((int)c);
                            result = s.lastIndexOf(c);
                            break;
                        }
                        case 16: op = "removeValue"; args.add(v); result = s.removeValue(v); break;
                        case 17: op = "removeIndex"; args.add(i); result = s.removeIndex(i); break;
                        case 18: {
                            op = "removeRange";
                            int end = pick.random(i, size);
                            args.add(i); args.add(end);
                            s.removeRange(i, end);
                            break;
                        }
                        case 19: op = "removeAll"; args.add(v); args.add(w); result = s.removeAll(LongSeq.with(v, w)); break;
                        case 20: op = "pop"; if(size > 0) result = s.pop(); break;
                        case 21: op = "peek"; if(size > 0) result = s.peek(); break;
                        case 22: op = "first"; result = s.first(); break;
                        case 23: op = "clear"; s.clear(); break;
                        case 24: op = "shrink"; s.shrink(); break;
                        case 25: op = "ensureCapacity"; args.add(j); s.ensureCapacity(j); break;
                        case 26: op = "setSize"; args.add(j + 3); s.setSize(j + 3); break;
                        case 27: op = "sort"; s.sort(); break;
                        case 28: op = "reverse"; s.reverse(); break;
                        case 29: op = "shuffle"; s.shuffle(); break;
                        case 30: op = "truncate"; args.add(i + 1); s.truncate(i + 1); break;
                        case 31: op = "random"; result = s.random(); break;
                        case 32: op = "hashCode"; result = ordered ? (Object)s.hashCode() : "identity"; break;
                        case 33: op = "toString"; result = s.toString() + "|" + s.toString("; "); break;
                        case 34: {
                            op = "addAllSeqRange";
                            LongSeq other = LongSeq.with(v, w, 3L);
                            int offset = pick.random(0, 3), length = pick.random(0, 4 - offset);
                            args.add(v); args.add(w); args.add(offset); args.add(length);
                            s.addAll(other, offset, length);
                            break;
                        }
                        case 35: {
                            op = "toArray";
                            StringJoiner out = new StringJoiner(",");
                            for(long x : s.toArray()) out.add(String.format("%016x", x));
                            result = out.toString();
                            break;
                        }
                        default: {
                            op = "equalsCopy";
                            LongSeq copy = new LongSeq(s);
                            if(copy.size > 0) copy.set(0, v);
                            args.add(v);
                            result = s.equals(copy) + "|" + copy.equals(s) + "|" + s.equals(s);
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner items = new StringJoiner(", ", "[", "]");
                for(long x : s.items) items.add(hex(x));
                StringJoiner argText = new StringJoiner(", ", "[", "]");
                for(Object a : args) argText.add(a instanceof Long ? hex((Long)a) : a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argText + ", \"result\": "
                    + (result instanceof Long ? hex((Long)result) : primJson(result)) + ", \"size\": " + s.size
                    + ", \"items\": " + items + "}");
            }
            scripts.add("{\"ordered\": " + ordered + ", \"seed\": " + script + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * ShortSeq scripts, as intSeq() writes IntSeq's. Values come from a list with both ends of the short range, so
     * incr and mul wrap as Java's compound assignment does, and addInt (Java's add(int)) casts ints past it.
     * lastIndexOf takes a char, as Java's lastIndexOf(char) does: its argument is the char's number.
     */
    static String shortSeq(){
        Rand pick = new Rand(71);
        short[] values = {0, 1, -1, 7, 65, 300, -300, Short.MAX_VALUE, Short.MIN_VALUE, 12345};
        short[] factors = {-3, 2, 300, Short.MIN_VALUE};
        int[] ints = {5, 70000, -32769, 65535, 32768, -1};
        char[] chars = {0, 1, 7, 65, 0x7fff, 0x8000, 0xffff};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            boolean ordered = script % 2 == 0;
            ShortSeq s = new ShortSeq(ordered, 4);
            Mathf.rand.setSeed(script);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int size = s.size;
                short v = values[pick.random(0, values.length - 1)], w = values[pick.random(0, values.length - 1)];
                int i = pick.random(-1, size), j = pick.random(-1, size);
                int choice = pick.random(0, size > 20 ? 45 : 37);
                if(choice > 37) choice = 16 + (choice - 38) % 4;
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: op = "add"; args.add(v); s.add(v); break;
                        case 1: op = "add2"; args.add(v); args.add(w); s.add(v, w); break;
                        case 2: op = "add3"; args.add(v); args.add(w); args.add(7); s.add(v, w, (short)7); break;
                        case 3: op = "add4"; args.add(v); args.add(w); args.add(7); args.add(-1); s.add(v, w, (short)7, (short)-1); break;
                        case 4: {
                            op = "addAllArray";
                            short[] array = new short[pick.random(0, 4)];
                            for(int k = 0; k < array.length; k++) array[k] = values[pick.random(0, values.length - 1)];
                            for(short x : array) args.add(x);
                            s.addAll(array);
                            break;
                        }
                        case 5: {
                            op = "addAllRange";
                            short[] array = {4, 5, Short.MIN_VALUE, 300, -8};
                            int offset = pick.random(0, 5), length = pick.random(0, 5 - offset);
                            args.add(offset); args.add(length);
                            s.addAll(array, offset, length);
                            break;
                        }
                        case 6: op = "addAllSeq"; args.add(v); args.add(w); s.addAll(ShortSeq.with(v, w)); break;
                        case 7: op = "get"; args.add(i); result = s.get(i); break;
                        case 8: op = "set"; args.add(i); args.add(v); s.set(i, v); break;
                        case 9: op = "incr"; args.add(i); args.add(v); s.incr(i, v); break;
                        case 10: {
                            op = "mul";
                            short factor = factors[pick.random(0, factors.length - 1)];
                            args.add(i); args.add(factor);
                            s.mul(i, factor);
                            break;
                        }
                        case 11: op = "insert"; args.add(i + 1); args.add(v); s.insert(i + 1, v); break;
                        case 12: op = "swap"; args.add(i); args.add(j); s.swap(i, j); break;
                        case 13: op = "contains"; args.add(v); result = s.contains(v); break;
                        case 14: op = "indexOf"; args.add(v); result = s.indexOf(v); break;
                        case 15: {
                            op = "lastIndexOf";
                            char c = chars[pick.random(0, chars.length - 1)];
                            args.add((int)c);
                            result = s.lastIndexOf(c);
                            break;
                        }
                        case 16: op = "removeValue"; args.add(v); result = s.removeValue(v); break;
                        case 17: op = "removeIndex"; args.add(i); result = s.removeIndex(i); break;
                        case 18: {
                            op = "removeRange";
                            int end = pick.random(i, size);
                            args.add(i); args.add(end);
                            s.removeRange(i, end);
                            break;
                        }
                        case 19: op = "removeAll"; args.add(v); args.add(w); result = s.removeAll(ShortSeq.with(v, w)); break;
                        case 20: op = "pop"; if(size > 0) result = s.pop(); break;
                        case 21: op = "peek"; if(size > 0) result = s.peek(); break;
                        case 22: op = "first"; result = s.first(); break;
                        case 23: op = "clear"; s.clear(); break;
                        case 24: op = "shrink"; s.shrink(); break;
                        case 25: op = "ensureCapacity"; args.add(j); s.ensureCapacity(j); break;
                        case 26: op = "setSize"; args.add(j + 3); s.setSize(j + 3); break;
                        case 27: op = "sort"; s.sort(); break;
                        case 28: op = "reverse"; s.reverse(); break;
                        case 29: op = "shuffle"; s.shuffle(); break;
                        case 30: op = "truncate"; args.add(i + 1); s.truncate(i + 1); break;
                        case 31: op = "random"; result = s.random(); break;
                        case 32: op = "hashCode"; result = ordered ? (Object)s.hashCode() : "identity"; break;
                        case 33: op = "toString"; result = s.toString() + "|" + s.toString("; "); break;
                        case 34: {
                            op = "addAllSeqRange";
                            ShortSeq other = ShortSeq.with(v, w, (short)3);
                            int offset = pick.random(0, 3), length = pick.random(0, 4 - offset);
                            args.add(v); args.add(w); args.add(offset); args.add(length);
                            s.addAll(other, offset, length);
                            break;
                        }
                        case 35: op = "toArray"; result = Arrays.toString(s.toArray()); break;
                        case 36: op = "addInt"; { int x = ints[pick.random(0, ints.length - 1)]; args.add(x); s.add(x); } break;
                        default: {
                            op = "equalsCopy";
                            ShortSeq copy = new ShortSeq(s);
                            if(copy.size > 0) copy.set(0, v);
                            args.add(v);
                            result = s.equals(copy) + "|" + copy.equals(s) + "|" + s.equals(s);
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner items = new StringJoiner(", ", "[", "]");
                for(short x : s.items) items.add(Integer.toString(x));
                StringJoiner argText = new StringJoiner(", ", "[", "]");
                for(Object a : args) argText.add(a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argText + ", \"result\": " + primJson(result) + ", \"size\": "
                    + s.size + ", \"items\": " + items + "}");
            }
            scripts.add("{\"ordered\": " + ordered + ", \"seed\": " + script + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * ByteSeq scripts, as shortSeq() writes ShortSeq's, with values at both ends of the byte range. ByteSeq
     * has no add(int), so its case 36 is isEmpty, and its lastIndexOf takes a byte.
     */
    static String byteSeq(){
        Rand pick = new Rand(73);
        byte[] values = {0, 1, -1, 7, 65, 100, -100, Byte.MAX_VALUE, Byte.MIN_VALUE, 99};
        byte[] factors = {-3, 2, 100, Byte.MIN_VALUE};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            boolean ordered = script % 2 == 0;
            ByteSeq s = new ByteSeq(ordered, 4);
            Mathf.rand.setSeed(script);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int size = s.size;
                byte v = values[pick.random(0, values.length - 1)], w = values[pick.random(0, values.length - 1)];
                int i = pick.random(-1, size), j = pick.random(-1, size);
                int choice = pick.random(0, size > 20 ? 45 : 37);
                if(choice > 37) choice = 16 + (choice - 38) % 4;
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: op = "add"; args.add(v); s.add(v); break;
                        case 1: op = "add2"; args.add(v); args.add(w); s.add(v, w); break;
                        case 2: op = "add3"; args.add(v); args.add(w); args.add(7); s.add(v, w, (byte)7); break;
                        case 3: op = "add4"; args.add(v); args.add(w); args.add(7); args.add(-1); s.add(v, w, (byte)7, (byte)-1); break;
                        case 4: {
                            op = "addAllArray";
                            byte[] array = new byte[pick.random(0, 4)];
                            for(int k = 0; k < array.length; k++) array[k] = values[pick.random(0, values.length - 1)];
                            for(byte x : array) args.add(x);
                            s.addAll(array);
                            break;
                        }
                        case 5: {
                            op = "addAllRange";
                            byte[] array = {4, 5, Byte.MIN_VALUE, 100, -8};
                            int offset = pick.random(0, 5), length = pick.random(0, 5 - offset);
                            args.add(offset); args.add(length);
                            s.addAll(array, offset, length);
                            break;
                        }
                        case 6: op = "addAllSeq"; args.add(v); args.add(w); s.addAll(ByteSeq.with(v, w)); break;
                        case 7: op = "get"; args.add(i); result = s.get(i); break;
                        case 8: op = "set"; args.add(i); args.add(v); s.set(i, v); break;
                        case 9: op = "incr"; args.add(i); args.add(v); s.incr(i, v); break;
                        case 10: {
                            op = "mul";
                            byte factor = factors[pick.random(0, factors.length - 1)];
                            args.add(i); args.add(factor);
                            s.mul(i, factor);
                            break;
                        }
                        case 11: op = "insert"; args.add(i + 1); args.add(v); s.insert(i + 1, v); break;
                        case 12: op = "swap"; args.add(i); args.add(j); s.swap(i, j); break;
                        case 13: op = "contains"; args.add(v); result = s.contains(v); break;
                        case 14: op = "indexOf"; args.add(v); result = s.indexOf(v); break;
                        case 15: op = "lastIndexOf"; args.add(v); result = s.lastIndexOf(v); break;
                        case 16: op = "removeValue"; args.add(v); result = s.removeValue(v); break;
                        case 17: op = "removeIndex"; args.add(i); result = s.removeIndex(i); break;
                        case 18: {
                            op = "removeRange";
                            int end = pick.random(i, size);
                            args.add(i); args.add(end);
                            s.removeRange(i, end);
                            break;
                        }
                        case 19: op = "removeAll"; args.add(v); args.add(w); result = s.removeAll(ByteSeq.with(v, w)); break;
                        case 20: op = "pop"; if(size > 0) result = s.pop(); break;
                        case 21: op = "peek"; if(size > 0) result = s.peek(); break;
                        case 22: op = "first"; result = s.first(); break;
                        case 23: op = "clear"; s.clear(); break;
                        case 24: op = "shrink"; s.shrink(); break;
                        case 25: op = "ensureCapacity"; args.add(j); s.ensureCapacity(j); break;
                        case 26: op = "setSize"; args.add(j + 3); s.setSize(j + 3); break;
                        case 27: op = "sort"; s.sort(); break;
                        case 28: op = "reverse"; s.reverse(); break;
                        case 29: op = "shuffle"; s.shuffle(); break;
                        case 30: op = "truncate"; args.add(i + 1); s.truncate(i + 1); break;
                        case 31: op = "random"; result = s.random(); break;
                        case 32: op = "hashCode"; result = ordered ? (Object)s.hashCode() : "identity"; break;
                        case 33: op = "toString"; result = s.toString() + "|" + s.toString("; "); break;
                        case 34: {
                            op = "addAllSeqRange";
                            ByteSeq other = ByteSeq.with(v, w, (byte)3);
                            int offset = pick.random(0, 3), length = pick.random(0, 4 - offset);
                            args.add(v); args.add(w); args.add(offset); args.add(length);
                            s.addAll(other, offset, length);
                            break;
                        }
                        case 35: op = "toArray"; result = Arrays.toString(s.toArray()); break;
                        case 36: op = "isEmpty"; result = s.isEmpty(); break;
                        default: {
                            op = "equalsCopy";
                            ByteSeq copy = new ByteSeq(s);
                            if(copy.size > 0) copy.set(0, v);
                            args.add(v);
                            result = s.equals(copy) + "|" + copy.equals(s) + "|" + s.equals(s);
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner items = new StringJoiner(", ", "[", "]");
                for(byte x : s.items) items.add(Integer.toString(x));
                StringJoiner argText = new StringJoiner(", ", "[", "]");
                for(Object a : args) argText.add(a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argText + ", \"result\": " + primJson(result) + ", \"size\": "
                    + s.size + ", \"items\": " + items + "}");
            }
            scripts.add("{\"ordered\": " + ordered + ", \"seed\": " + script + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * BoolSeq scripts, as intSeq() writes IntSeq's, without the ops BoolSeq lacks (incr, mul, contains, indexOf,
     * lastIndexOf, removeValue, sort).
     */
    static String boolSeq(){
        Rand pick = new Rand(79);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            boolean ordered = script % 2 == 0;
            BoolSeq s = new BoolSeq(ordered, 4);
            Mathf.rand.setSeed(script);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int size = s.size;
                boolean v = pick.chance(0.5), w = pick.chance(0.5);
                int i = pick.random(-1, size), j = pick.random(-1, size);
                int choice = pick.random(0, size > 20 ? 37 : 29);
                if(choice > 29) choice = 10 + (choice - 30) % 4;
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: op = "add"; args.add(v); s.add(v); break;
                        case 1: op = "add2"; args.add(v); args.add(w); s.add(v, w); break;
                        case 2: op = "add3"; args.add(v); args.add(w); args.add(true); s.add(v, w, true); break;
                        case 3: op = "add4"; args.add(v); args.add(w); args.add(true); args.add(false); s.add(v, w, true, false); break;
                        case 4: {
                            op = "addAllArray";
                            boolean[] array = new boolean[pick.random(0, 4)];
                            for(int k = 0; k < array.length; k++) array[k] = pick.chance(0.5);
                            for(boolean x : array) args.add(x);
                            s.addAll(array);
                            break;
                        }
                        case 5: {
                            op = "addAllRange";
                            boolean[] array = {true, false, false, true, true};
                            int offset = pick.random(0, 5), length = pick.random(0, 5 - offset);
                            args.add(offset); args.add(length);
                            s.addAll(array, offset, length);
                            break;
                        }
                        case 6: op = "addAllSeq"; args.add(v); args.add(w); s.addAll(BoolSeq.with(v, w)); break;
                        case 7: op = "get"; args.add(i); result = s.get(i); break;
                        case 8: op = "set"; args.add(i); args.add(v); s.set(i, v); break;
                        case 9: op = "insert"; args.add(i + 1); args.add(v); s.insert(i + 1, v); break;
                        case 10: op = "swap"; args.add(i); args.add(j); s.swap(i, j); break;
                        case 11: op = "removeIndex"; args.add(i); result = s.removeIndex(i); break;
                        case 12: {
                            op = "removeRange";
                            int end = pick.random(i, size);
                            args.add(i); args.add(end);
                            s.removeRange(i, end);
                            break;
                        }
                        case 13: op = "removeAll"; args.add(v); args.add(w); result = s.removeAll(BoolSeq.with(v, w)); break;
                        case 14: op = "pop"; if(size > 0) result = s.pop(); break;
                        case 15: op = "peek"; if(size > 0) result = s.peek(); break;
                        case 16: op = "first"; result = s.first(); break;
                        case 17: op = "clear"; s.clear(); break;
                        case 18: op = "shrink"; s.shrink(); break;
                        case 19: op = "ensureCapacity"; args.add(j); s.ensureCapacity(j); break;
                        case 20: op = "setSize"; args.add(j + 3); s.setSize(j + 3); break;
                        case 21: op = "reverse"; s.reverse(); break;
                        case 22: op = "shuffle"; s.shuffle(); break;
                        case 23: op = "truncate"; args.add(i + 1); s.truncate(i + 1); break;
                        case 24: op = "random"; result = s.random(); break;
                        case 25: op = "hashCode"; result = ordered ? (Object)s.hashCode() : "identity"; break;
                        case 26: op = "toString"; result = s.toString() + "|" + s.toString("; "); break;
                        case 27: {
                            op = "addAllSeqRange";
                            BoolSeq other = BoolSeq.with(v, w, true);
                            int offset = pick.random(0, 3), length = pick.random(0, 4 - offset);
                            args.add(v); args.add(w); args.add(offset); args.add(length);
                            s.addAll(other, offset, length);
                            break;
                        }
                        case 28: op = "toArray"; result = Arrays.toString(s.toArray()); break;
                        default: {
                            op = "equalsCopy";
                            BoolSeq copy = new BoolSeq(s);
                            if(copy.size > 0) copy.set(0, v);
                            args.add(v);
                            result = s.equals(copy) + "|" + copy.equals(s) + "|" + s.equals(s);
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner items = new StringJoiner(", ", "[", "]");
                for(boolean x : s.items) items.add(Boolean.toString(x));
                StringJoiner argText = new StringJoiner(", ", "[", "]");
                for(Object a : args) argText.add(a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argText + ", \"result\": " + primJson(result) + ", \"size\": "
                    + s.size + ", \"items\": " + items + "}");
            }
            scripts.add("{\"ordered\": " + ordered + ", \"seed\": " + script + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * FloatSeq scripts, as intSeq() writes IntSeq's, with every float written as its bits (an unsigned int): the
     * arguments, a float result and the backing array. Values come from a list with -0, NaN, the infinities and
     * floats that round, so sum, incr and mul round as Java's do.
     */
    static String floatSeq(){
        Rand pick = new Rand(17);
        float[] values = {0f, -0f, 1f, -1f, 0.1f, 2.5f, 1e-3f, 3.3e38f, Float.NaN, 7f, 16777216f, Float.NEGATIVE_INFINITY};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            boolean ordered = script % 2 == 0;
            FloatSeq s = new FloatSeq(ordered, 4);
            Mathf.rand.setSeed(script);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int size = s.size;
                float v = values[pick.random(0, values.length - 1)], w = values[pick.random(0, values.length - 1)];
                int i = pick.random(-1, size), j = pick.random(-1, size);
                int choice = pick.random(0, size > 20 ? 42 : 34);
                if(choice > 34) choice = 16 + (choice - 35) % 4;
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: op = "add"; args.add(v); s.add(v); break;
                        case 1: op = "add2"; args.add(v); args.add(w); s.add(v, w); break;
                        case 2: op = "add3"; args.add(v); args.add(w); args.add(0.1f); s.add(v, w, 0.1f); break;
                        case 3: op = "add4"; args.add(v); args.add(w); args.add(0.1f); args.add(2.5f); s.add(v, w, 0.1f, 2.5f); break;
                        case 4: {
                            op = "addAllArray";
                            float[] array = new float[pick.random(0, 4)];
                            for(int k = 0; k < array.length; k++) array[k] = values[pick.random(0, values.length - 1)];
                            for(float x : array) args.add(x);
                            s.addAll(array);
                            break;
                        }
                        case 5: {
                            op = "addAllRange";
                            float[] array = {4f, 5.5f, 6f, -7f, 8.25f};
                            int offset = pick.random(0, 5), length = pick.random(0, 5 - offset);
                            args.add(offset); args.add(length);
                            s.addAll(array, offset, length);
                            break;
                        }
                        case 6: op = "addAllSeq"; args.add(v); args.add(w); s.addAll(FloatSeq.with(v, w)); break;
                        case 7: op = "get"; args.add(i); result = s.get(i); break;
                        case 8: op = "set"; args.add(i); args.add(v); s.set(i, v); break;
                        case 9: op = "incr"; args.add(i); args.add(v); s.incr(i, v); break;
                        case 10: op = "mul"; args.add(i); args.add(v); s.mul(i, v); break;
                        case 11: op = "insert"; args.add(i + 1); args.add(v); s.insert(i + 1, v); break;
                        case 12: op = "swap"; args.add(i); args.add(j); s.swap(i, j); break;
                        case 13: op = "contains"; args.add(v); result = s.contains(v); break;
                        case 14: op = "indexOf"; args.add(v); result = s.indexOf(v); break;
                        case 15: op = "lastIndexOf"; args.add(v); result = s.lastIndexOf(v); break;
                        case 16: op = "removeValue"; args.add(v); result = s.removeValue(v); break;
                        case 17: op = "removeIndex"; args.add(i); result = s.removeIndex(i); break;
                        case 18: {
                            op = "removeRange";
                            int end = pick.random(i, size);
                            args.add(i); args.add(end);
                            s.removeRange(i, end);
                            break;
                        }
                        case 19: op = "removeAll"; args.add(v); args.add(w); result = s.removeAll(FloatSeq.with(v, w)); break;
                        case 20: op = "pop"; if(size > 0) result = s.pop(); break;
                        case 21: op = "peek"; if(size > 0) result = s.peek(); break;
                        case 22: op = "first"; result = s.first(); break;
                        case 23: op = "clear"; s.clear(); break;
                        case 24: op = "setSize"; args.add(j + 3); s.setSize(j + 3); break;
                        case 25: op = "sort"; s.sort(); break;
                        case 26: op = "reverse"; s.reverse(); break;
                        case 27: op = "shuffle"; s.shuffle(); break;
                        case 28: op = "truncate"; args.add(i + 1); s.truncate(i + 1); break;
                        case 29: op = "random"; result = s.random(); break;
                        case 30: op = "hashCode"; result = ordered ? (Object)s.hashCode() : "identity"; break;
                        case 31: op = "toString"; result = s.toString() + "|" + s.toString("; "); break;
                        case 32: op = "sum"; result = s.sum(); break;
                        case 33: {
                            op = "toVec2Array";
                            StringBuilder out = new StringBuilder();
                            for(Vec2 p : s.toVec2Array()) out.append(p).append(';');
                            result = out.toString();
                            break;
                        }
                        default: {
                            op = "equalsCopy";
                            FloatSeq copy = new FloatSeq(s);
                            if(copy.size > 0) copy.set(0, v);
                            args.add(v);
                            result = s.equals(copy) + "|" + copy.equals(s) + "|" + s.equals(s) + "|" + s.equals(copy, 1f)
                                + "|" + copy.equals(s, 0.5f);
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner items = new StringJoiner(", ", "[", "]");
                for(float x : s.items) items.add(Long.toString(Float.floatToRawIntBits(x) & 0xffffffffL));
                StringJoiner argText = new StringJoiner(", ", "[", "]");
                for(Object a : args) argText.add(a instanceof Float ? Long.toString(Float.floatToRawIntBits((Float)a) & 0xffffffffL) : a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argText + ", \"result\": " + primJson(result) + ", \"size\": "
                    + s.size + ", \"items\": " + items + "}");
            }
            scripts.add("{\"ordered\": " + ordered + ", \"seed\": " + script + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    // An intSeq() or floatSeq() result: null, a string, a boolean, an int, or a float as its bits.
    static String primJson(Object o){
        if(o == null) return "null";
        if(o instanceof String) return "\"" + o + "\"";
        if(o instanceof Float) return Long.toString(Float.floatToRawIntBits((Float)o) & 0xffffffffL);
        return o.toString();
    }

    // Keys for objectSet() and objectMap(): ints, strings whose hashes collide ("Aa" and "BB", and their pairs) or
    // are Integer.MIN_VALUE ("polygenelubricants"), and floats that aren't whole.
    static final Object[] hashKeys;
    static{
        List<Object> keys = new ArrayList<>();
        for(int i = -16; i <= 16; i++) keys.add(i);
        keys.addAll(Arrays.asList("a", "b", "c", "Aa", "BB", "AaAa", "BBBB", "AaBB", "polygenelubricants", ""));
        keys.addAll(Arrays.asList(0.5f, -2.25f, 1e-3f));
        hashKeys = keys.toArray();
    }

    static Object hashKey(Rand pick){
        return hashKeys[pick.random(0, hashKeys.length - 1)];
    }

    // A key or value as objectset.json and objectmap.json write it: "i:5", "s:Aa", "f:" and a float's bits, or "n" for
    // null.
    static String hashJson(Object o){
        if(o == null) return "\"n\"";
        if(o instanceof Integer) return "\"i:" + o + "\"";
        if(o instanceof Float) return "\"f:" + Float.floatToRawIntBits((Float)o) + "\"";
        return "\"s:" + o + "\"";
    }

    // A result: null, a boolean, an int, a string, or a key or value (Rodustry's spec tells them apart by op).
    static String resultJson(Object o, boolean element){
        if(element || o == null) return hashJson(o);
        if(o instanceof String) return "\"" + o + "\"";
        return o.toString();
    }

    static String tableJson(Object[] table){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(Object o : table) out.add(hashJson(o));
        return out.toString();
    }

    static Object[] field(Object owner, String name){
        try{
            java.lang.reflect.Field f = owner.getClass().getDeclaredField(name);
            f.setAccessible(true);
            return (Object[])f.get(owner);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static int intField(Object owner, Class<?> type, String name){
        try{
            java.lang.reflect.Field f = type.getDeclaredField(name);
            f.setAccessible(true);
            return f.getInt(owner);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static final int[] hashCapacities = {0, 1, 4, 13, 51};
    static final float[] hashLoads = {0.8f, 0.5f, 0.9f};

    /**
     * ObjectSet scripts: random operations on sets made with different capacities and load factors, each step with its
     * op, its arguments, its result ("error" if it threw), the size and threshold, and the whole key table after it,
     * so the order a set's keys sit in, which is the order it iterates in, is Java's.
     */
    static String objectSet(){
        Rand pick = new Rand(19);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            ObjectSet<Object> s = new ObjectSet<>(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                Object k = hashKey(pick), l = hashKey(pick);
                int n = pick.random(-1, 40);
                int choice = pick.random(0, 30);
                if(choice > 20 && s.size < 30) choice = choice % 3; // mostly add, until it holds a few
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                boolean element = false;
                try{
                    switch(choice){
                        case 0: case 1: op = "add"; args.add(k); result = s.add(k); break;
                        case 2: op = "addAllArray"; args.add(k); args.add(l); result = s.addAll(k, l); break;
                        case 3: op = "addAllSeq"; args.add(k); args.add(l); s.addAll(Seq.with(k, l)); break;
                        case 4: op = "addAllSet"; args.add(k); args.add(l); s.addAll(ObjectSet.with(k, l)); break;
                        case 5: case 6: op = "remove"; args.add(k); result = s.remove(k); break;
                        case 7: op = "removeAllArray"; args.add(k); args.add(l); s.removeAll(new Object[]{k, l}); break;
                        case 8: op = "contains"; args.add(k); result = s.contains(k); break;
                        case 9: op = "get"; args.add(k); result = s.get(k); element = true; break;
                        case 10: op = "first"; result = s.first(); element = true; break;
                        case 11: op = "clear"; s.clear(); break;
                        case 12: op = "clearMax"; args.add(n); s.clear(n); break;
                        case 13: op = "shrink"; args.add(n); s.shrink(n); break;
                        case 14: op = "ensureCapacity"; args.add(n); s.ensureCapacity(n); break;
                        case 15: op = "hashCode"; result = s.hashCode(); break;
                        case 16: op = "toString"; result = s.toString() + "|" + s.toString("; "); break;
                        case 17: {
                            op = "equalsCopy";
                            ObjectSet<Object> copy = s.copy();
                            boolean added = copy.add(k);
                            args.add(k);
                            result = s.equals(copy) + "|" + copy.equals(s) + "|" + added + "|" + new ObjectSet<>(s).equals(s);
                            break;
                        }
                        case 18: {
                            op = "iterRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectSet.ObjectSetIterator<Object> it = s.iterator();
                            int count = 0;
                            while(it.hasNext()){
                                Object key = it.next();
                                out.append(key).append(';');
                                if(count++ % 2 == 0) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 19: {
                            op = "select";
                            ObjectSet<Object> picked = s.select(key -> key instanceof Integer);
                            result = picked.toString() + "|" + s.toSeq();
                            break;
                        }
                        default: {
                            op = "find";
                            result = s.find(key -> key instanceof String);
                            element = true;
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                    element = false;
                }
                StringJoiner argText = new StringJoiner(", ", "[", "]");
                for(Object a : args) argText.add(a instanceof Integer && (op.equals("clearMax") || op.equals("shrink") || op.equals("ensureCapacity")) ? a.toString() : hashJson(a));
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argText + ", \"result\": " + resultJson(result, element)
                    + ", \"size\": " + s.size + ", \"threshold\": " + intField(s, ObjectSet.class, "threshold")
                    + ", \"keys\": " + tableJson(field(s, "keyTable")) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * ObjectMap scripts, as objectSet() writes ObjectSet's, with the value table too. Values are small ints, or null.
     */
    static String objectMap(){
        Rand pick = new Rand(23);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            ObjectMap<Object, Object> m = new ObjectMap<>(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                Object k = hashKey(pick), l = hashKey(pick);
                Integer v = pick.random(0, 9), w = pick.random(0, 9);
                Object vn = pick.random(0, 5) == 0 ? null : v;
                int n = pick.random(-1, 40);
                int choice = pick.random(0, 34);
                if(choice > 24 && m.size < 30) choice = choice % 3;
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                boolean element = false;
                try{
                    switch(choice){
                        case 0: case 1: op = "put"; args.add(k); args.add(vn); result = m.put(k, vn); element = true; break;
                        case 2: op = "putMissing"; args.add(k); args.add(vn); result = m.putMissing(k, vn); element = true; break;
                        case 3: op = "putAllArray"; args.add(k); args.add(v); args.add(l); args.add(w); m.putAll(k, v, l, w); break;
                        case 4: {
                            op = "putAllMap";
                            args.add(k); args.add(v); args.add(l); args.add(w);
                            m.putAll(ObjectMap.of(k, v, l, w));
                            break;
                        }
                        case 5: op = "get"; args.add(k); result = m.get(k); element = true; break;
                        case 6: {
                            op = "getDefault";
                            Object key = pick.random(0, 4) == 0 ? null : k;
                            args.add(key); args.add(w);
                            result = m.get(key, w);
                            element = true;
                            break;
                        }
                        case 7: op = "getProv"; args.add(k); result = m.get(k, () -> 7); element = true; break;
                        case 8: case 9: op = "remove"; args.add(k); result = m.remove(k); element = true; break;
                        case 10: op = "containsKey"; args.add(k); result = m.containsKey(k); break;
                        case 11: op = "containsValue"; args.add(vn); result = m.containsValue(vn, false) + "|" + m.containsValue(vn, true); break;
                        case 12: op = "findKey"; args.add(vn); result = m.findKey(vn, false); element = true; break;
                        case 13: op = "clear"; m.clear(); break;
                        case 14: op = "clearMax"; args.add(n); m.clear(n); break;
                        case 15: op = "shrink"; args.add(n); m.shrink(n); break;
                        case 16: op = "ensureCapacity"; args.add(n); m.ensureCapacity(n); break;
                        case 17: op = "hashCode"; result = m.hashCode(); break;
                        case 18: op = "toString"; result = m.toString() + "|" + m.toString("; ") + "|" + m.toString("/", true); break;
                        case 19: {
                            op = "equalsCopy";
                            ObjectMap<Object, Object> copy = m.copy();
                            Object old = copy.put(k, vn);
                            args.add(k); args.add(vn);
                            result = m.equals(copy) + "|" + copy.equals(m) + "|" + hashJson(old).replace("\"", "") + "|" + new ObjectMap<>(m).equals(m);
                            break;
                        }
                        case 20: {
                            op = "entriesRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectMap.Entries<Object, Object> it = m.entries();
                            int count = 0;
                            while(it.hasNext()){
                                ObjectMap.Entry<Object, Object> e = it.next();
                                out.append(e).append(';');
                                if(count++ % 2 == 1) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 21: op = "keysValues"; result = m.keys().toSeq() + "|" + m.values().toSeq(); break;
                        case 22: {
                            op = "each";
                            StringBuilder out = new StringBuilder();
                            m.each((key, value) -> out.append(key).append(':').append(value).append(';'));
                            result = out.toString();
                            break;
                        }
                        case 23: {
                            op = "valuesRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectMap.Values<Object> it = m.values();
                            while(it.hasNext()){
                                Object value = it.next();
                                out.append(value).append(';');
                                if(value == null || (Integer)value < 4) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        default: {
                            op = "keysRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectMap.Keys<Object> it = m.keys();
                            while(it.hasNext()){
                                Object key = it.next();
                                out.append(key).append(';');
                                if(key instanceof String) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                    element = false;
                }
                StringJoiner argText = new StringJoiner(", ", "[", "]");
                for(Object a : args) argText.add(a instanceof Integer && (op.equals("clearMax") || op.equals("shrink") || op.equals("ensureCapacity")) ? a.toString() : hashJson(a));
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argText + ", \"result\": " + resultJson(result, element)
                    + ", \"size\": " + m.size + ", \"threshold\": " + intField(m, ObjectMap.class, "threshold")
                    + ", \"keys\": " + tableJson(field(m, "keyTable")) + ", \"values\": " + tableJson(field(m, "valueTable")) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    // A Seq's items, from 0 to size, as hashJson writes each.
    static String seqItems(Seq<?> seq){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < seq.size; i++) out.add(hashJson(seq.items[i]));
        return out.toString();
    }

    // An op's arguments: a Long is an index or a capacity, written as a number; anything else is a key or a value.
    static String argsJson(List<Object> args){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(Object a : args) out.add(a instanceof Long ? a.toString() : hashJson(a));
        return out.toString();
    }

    /**
     * OrderedSet scripts, as objectSet() writes ObjectSet's, with the order too: the items Seq's items and its capacity
     * (the backing array's length) after each op. Java picks addAll's overload by its argument's static type, so
     * "addAllSet" passes an ObjectSet and "addAllOrderedSet" an OrderedSet. An add at an index past the items' end
     * puts the key in the table and then throws, leaving the set's size past the items', so an index is rarely out
     * of range.
     */
    static String orderedSet(){
        Rand pick = new Rand(31);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            OrderedSet<Object> s = new OrderedSet<>(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                Object k = hashKey(pick), l = hashKey(pick);
                int n = pick.random(-1, 40);
                int index = pick.random(0, 15) == 0 ? (pick.random(0, 1) == 0 ? -1 : s.size + 1) : pick.random(0, s.size); // mostly in range
                int choice = pick.random(0, 35);
                if(choice > 25 && s.size < 30) choice = choice % 3; // mostly add, until it holds a few
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                boolean element = false;
                try{
                    switch(choice){
                        case 0: case 1: op = "add"; args.add(k); result = s.add(k); break;
                        case 2: op = "addIndex"; args.add(k); args.add((long)index); result = s.add(k, index); break;
                        case 3: op = "addAllArray"; args.add(k); args.add(l); result = s.addAll(k, l); break;
                        case 4: op = "addAllSeq"; args.add(k); args.add(l); s.addAll(Seq.with(k, l)); break;
                        case 5: {
                            op = "addAllSet";
                            args.add(k); args.add(l);
                            ObjectSet<Object> other = ObjectSet.with(k, l);
                            s.addAll(other);
                            break;
                        }
                        case 6: op = "addAllOrderedSet"; args.add(k); args.add(l); s.addAll(OrderedSet.with(k, l)); break;
                        case 7: case 8: op = "remove"; args.add(k); result = s.remove(k); break;
                        case 9: op = "removeIndex"; args.add((long)index); result = s.removeIndex(index); element = true; break;
                        case 10: op = "alter"; args.add(k); args.add(l); result = s.alter(k, l); break;
                        case 11: op = "alterIndex"; args.add((long)index); args.add(l); result = s.alterIndex(index, l); break;
                        case 12: op = "removeAllArray"; args.add(k); args.add(l); s.removeAll(new Object[]{k, l}); break;
                        case 13: op = "contains"; args.add(k); result = s.contains(k); break;
                        case 14: op = "get"; args.add(k); result = s.get(k); element = true; break;
                        case 15: op = "first"; result = s.first(); element = true; break;
                        case 16: op = "clear"; s.clear(); break;
                        case 17: op = "clearMax"; args.add((long)n); s.clear(n); break;
                        case 18: op = "shrink"; args.add((long)n); s.shrink(n); break;
                        case 19: op = "ensureCapacity"; args.add((long)n); s.ensureCapacity(n); break;
                        case 20: op = "hashCode"; result = s.hashCode(); break;
                        case 21: op = "toString"; result = s.toString() + "|" + s.toString("; "); break;
                        case 22: {
                            op = "equalsCopy";
                            OrderedSet<Object> copy = new OrderedSet<>(s);
                            boolean added = copy.add(k);
                            args.add(k);
                            result = s.equals(copy) + "|" + copy.equals(s) + "|" + added + "|" + s.copy().equals(s) + "|"
                                + s.copy().equals(copy) + "|" + copy.orderedItems() + "|" + s.copy();
                            break;
                        }
                        case 23: {
                            op = "iterRemove";
                            StringBuilder out = new StringBuilder();
                            OrderedSet.OrderedSetIterator<Object> it = s.iterator();
                            int count = 0;
                            while(it.hasNext()){
                                Object key = it.next();
                                out.append(key).append(';');
                                if(count++ % 2 == 0) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 24: {
                            op = "select";
                            ObjectSet<Object> picked = s.select(key -> key instanceof Integer);
                            result = picked.toString() + "|" + s.toSeq();
                            break;
                        }
                        case 25: {
                            op = "iterToSeq";
                            OrderedSet.OrderedSetIterator<Object> it = s.iterator();
                            if(it.hasNext()) it.next();
                            result = it.toSeq().toString();
                            break;
                        }
                        default: {
                            op = "find";
                            result = s.find(key -> key instanceof String);
                            element = true;
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                    element = false;
                }
                Seq<Object> items = s.orderedItems();
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argsJson(args) + ", \"result\": " + resultJson(result, element)
                    + ", \"size\": " + s.size + ", \"threshold\": " + intField(s, ObjectSet.class, "threshold")
                    + ", \"keys\": " + tableJson((Object[])fieldOf(s, ObjectSet.class, "keyTable"))
                    + ", \"items\": " + seqItems(items) + ", \"capacity\": " + items.items.length + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * OrderedMap scripts, as objectMap() writes ObjectMap's, with the order too: the keys Seq's items and its capacity
     * after each op. Java picks putAll's overload by its argument's static type: "putAllMap" passes an ObjectMap,
     * "putAllOrderedMap" an OrderedMap, and merge and set, which pass on an ObjectMap, take ObjectMap's.
     */
    static String orderedMap(){
        Rand pick = new Rand(37);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            OrderedMap<Object, Object> m = new OrderedMap<>(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                Object k = hashKey(pick), l = hashKey(pick);
                Integer v = pick.random(0, 9), w = pick.random(0, 9);
                Object vn = pick.random(0, 5) == 0 ? null : v;
                int n = pick.random(-1, 40);
                int index = pick.random(0, 15) == 0 ? (pick.random(0, 1) == 0 ? -1 : m.size + 1) : pick.random(0, m.size); // mostly in range
                int choice = pick.random(0, 40);
                if(choice > 30 && m.size < 30) choice = choice % 3;
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                boolean element = false;
                try{
                    switch(choice){
                        case 0: case 1: op = "put"; args.add(k); args.add(vn); result = m.put(k, vn); element = true; break;
                        case 2: op = "putMissing"; args.add(k); args.add(vn); result = m.putMissing(k, vn); element = true; break;
                        case 3: op = "putAllArray"; args.add(k); args.add(v); args.add(l); args.add(w); m.putAll(k, v, l, w); break;
                        case 4: {
                            op = "putAllMap";
                            args.add(k); args.add(v); args.add(l); args.add(w);
                            ObjectMap<Object, Object> other = ObjectMap.of(k, v, l, w);
                            m.putAll(other);
                            break;
                        }
                        case 5: {
                            op = "putAllOrderedMap";
                            args.add(k); args.add(v); args.add(l); args.add(w);
                            m.putAll(OrderedMap.of(k, v, l, w));
                            break;
                        }
                        case 6: op = "get"; args.add(k); result = m.get(k); element = true; break;
                        case 7: {
                            op = "getDefault";
                            Object key = pick.random(0, 4) == 0 ? null : k;
                            args.add(key); args.add(w);
                            result = m.get(key, w);
                            element = true;
                            break;
                        }
                        case 8: op = "getProv"; args.add(k); result = m.get(k, () -> 7); element = true; break;
                        case 9: case 10: op = "remove"; args.add(k); result = m.remove(k); element = true; break;
                        case 11: op = "removeIndex"; args.add((long)index); result = m.removeIndex(index); element = true; break;
                        case 12: op = "alter"; args.add(k); args.add(l); result = m.alter(k, l); break;
                        case 13: op = "alterIndex"; args.add((long)index); args.add(l); result = m.alterIndex(index, l); break;
                        case 14: op = "containsKey"; args.add(k); result = m.containsKey(k); break;
                        case 15: op = "containsValue"; args.add(vn); result = m.containsValue(vn, false) + "|" + m.containsValue(vn, true); break;
                        case 16: op = "findKey"; args.add(vn); result = m.findKey(vn, false); element = true; break;
                        case 17: op = "clear"; m.clear(); break;
                        case 18: op = "clearMax"; args.add((long)n); m.clear(n); break;
                        case 19: op = "shrink"; args.add((long)n); m.shrink(n); break;
                        case 20: op = "ensureCapacity"; args.add((long)n); m.ensureCapacity(n); break;
                        case 21: op = "hashCode"; result = m.hashCode(); break;
                        case 22: op = "toString"; result = m.toString() + "|" + m.toString("; ") + "|" + m.toString("/", true); break;
                        case 23: {
                            op = "equalsCopy";
                            OrderedMap<Object, Object> copy = new OrderedMap<>(m);
                            Object old = copy.put(k, vn);
                            args.add(k); args.add(vn);
                            result = m.equals(copy) + "|" + copy.equals(m) + "|" + hashJson(old).replace("\"", "") + "|"
                                + m.copy().equals(m) + "|" + copy.orderedKeys() + "|" + m.copy();
                            break;
                        }
                        case 24: {
                            op = "entriesRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectMap.Entries<Object, Object> it = m.entries();
                            int count = 0;
                            while(it.hasNext()){
                                ObjectMap.Entry<Object, Object> e = it.next();
                                out.append(e).append(';');
                                if(count++ % 2 == 1) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 25: op = "keysValues"; result = m.keys().toSeq() + "|" + m.values().toSeq(); break;
                        case 26: {
                            op = "each";
                            StringBuilder out = new StringBuilder();
                            m.each((key, value) -> out.append(key).append(':').append(value).append(';'));
                            result = out.toString();
                            break;
                        }
                        case 27: {
                            op = "valuesRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectMap.Values<Object> it = m.values();
                            while(it.hasNext()){
                                Object value = it.next();
                                out.append(value).append(';');
                                if(value == null || (Integer)value < 4) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 28: {
                            op = "keysRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectMap.Keys<Object> it = m.keys();
                            while(it.hasNext()){
                                Object key = it.next();
                                out.append(key).append(';');
                                if(key instanceof String) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 29: {
                            op = "partialToSeq";
                            ObjectMap.Keys<Object> keys = m.keys();
                            if(keys.hasNext()) keys.next();
                            ObjectMap.Values<Object> values = m.values();
                            if(values.hasNext()) values.next();
                            result = keys.toSeq() + "|" + values.toSeq();
                            break;
                        }
                        case 30: {
                            op = "merge";
                            args.add(k); args.add(v); args.add(l); args.add(w);
                            m.merge(OrderedMap.of(k, v, l, w));
                            break;
                        }
                        default: {
                            op = "set";
                            args.add(k); args.add(v); args.add(l); args.add(w);
                            m.set(OrderedMap.of(k, v, l, w));
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                    element = false;
                }
                Seq<Object> order = m.orderedKeys();
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argsJson(args) + ", \"result\": " + resultJson(result, element)
                    + ", \"size\": " + m.size + ", \"threshold\": " + intField(m, ObjectMap.class, "threshold")
                    + ", \"keys\": " + tableJson((Object[])fieldOf(m, ObjectMap.class, "keyTable"))
                    + ", \"values\": " + tableJson((Object[])fieldOf(m, ObjectMap.class, "valueTable"))
                    + ", \"order\": " + seqItems(order) + ", \"capacity\": " + order.items.length + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    // Keys for intSet() and intMap(): 0, which these keep outside the table, small ints, the extremes, and a few that
    // place far apart.
    static final int[] intKeys;
    static{
        List<Integer> keys = new ArrayList<>();
        for(int i = -12; i <= 12; i++) keys.add(i);
        keys.addAll(Arrays.asList(Integer.MIN_VALUE, Integer.MAX_VALUE, 65536, -65536, 1 << 20, 123456789, -987654321, 0, 0));
        intKeys = new int[keys.size()];
        for(int i = 0; i < intKeys.length; i++) intKeys[i] = keys.get(i);
    }

    static int intKey(Rand pick){
        return intKeys[pick.random(0, intKeys.length - 1)];
    }

    static String intTableJson(int[] table){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int i : table) out.add(Integer.toString(i));
        return out.toString();
    }

    // A result of intSet() or intMap(): an int, a boolean or a string as JSON writes them; a map's value as hashJson.
    static String intResultJson(Object o, boolean value){
        if(value) return hashJson(o);
        if(o instanceof String) return "\"" + o + "\"";
        return String.valueOf(o);
    }

    /**
     * IntSet scripts: random operations on sets made with different capacities and load factors, each step with its
     * op, its arguments (ints), its result ("error" if it threw), the size, the threshold, whether the set holds 0,
     * and the whole key table after it.
     */
    static String intSet(){
        Rand pick = new Rand(41);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            IntSet s = new IntSet(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int k = intKey(pick), l = intKey(pick);
                int n = pick.random(-1, 40);
                int choice = pick.random(0, 30);
                if(choice > 19 && s.size < 24) choice = choice % 3; // mostly add, until it holds a few
                String op = "";
                List<Integer> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: case 1: op = "add"; args.add(k); result = s.add(k); break;
                        case 2: op = "addAllArray"; args.add(k); args.add(l); s.addAll(k, l); break;
                        case 3: op = "addAllSeq"; args.add(k); args.add(l); s.addAll(IntSeq.with(k, l)); break;
                        case 4: op = "addAllSeqRange"; args.add(k); args.add(l); s.addAll(IntSeq.with(k, l, k), 1, 2); break;
                        case 5: op = "addAllSet"; args.add(k); args.add(l); s.addAll(IntSet.with(k, l)); break;
                        case 6: case 7: op = "remove"; args.add(k); result = s.remove(k); break;
                        case 8: op = "contains"; args.add(k); result = s.contains(k); break;
                        case 9: op = "first"; result = s.first(); break;
                        case 10: op = "clear"; s.clear(); break;
                        case 11: op = "clearMax"; args.add(n); s.clear(n); break;
                        case 12: op = "shrink"; args.add(n); s.shrink(n); break;
                        case 13: op = "ensureCapacity"; args.add(n); s.ensureCapacity(n); break;
                        case 14: op = "hashCode"; result = s.hashCode(); break;
                        case 15: op = "toString"; result = s.toString(); break;
                        case 16: {
                            op = "equalsCopy";
                            IntSet copy = new IntSet(s);
                            boolean added = copy.add(k);
                            args.add(k);
                            result = s.equals(copy) + "|" + copy.equals(s) + "|" + added + "|" + new IntSet(s).equals(s) + "|" + copy;
                            break;
                        }
                        case 17: {
                            op = "iterRemove";
                            StringBuilder out = new StringBuilder();
                            IntSet.IntSetIterator it = s.iterator();
                            int count = 0;
                            while(it.hasNext){
                                int key = it.next();
                                out.append(key).append(';');
                                if(count++ % 2 == 0) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 18: {
                            op = "toArray";
                            IntSet.IntSetIterator it = s.iterator();
                            if(it.hasNext) it.next();
                            result = it.toArray().toString();
                            break;
                        }
                        default: {
                            op = "each";
                            StringBuilder out = new StringBuilder();
                            s.each(key -> out.append(key).append(';'));
                            result = out.toString();
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                steps.add("{\"op\": \"" + op + "\", \"args\": " + args + ", \"result\": " + intResultJson(result, false)
                    + ", \"size\": " + s.size + ", \"threshold\": " + intField(s, IntSet.class, "threshold")
                    + ", \"hasZeroValue\": " + fieldOf(s, IntSet.class, "hasZeroValue")
                    + ", \"keys\": " + intTableJson((int[])fieldOf(s, IntSet.class, "keyTable")) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * IntMap scripts, as intSet() writes IntSet's, with the value table and the key 0's value too. Values are small
     * ints, or null, written as hashJson writes them.
     */
    static String intMap(){
        Rand pick = new Rand(43);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            IntMap<Object> m = new IntMap<>(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int k = intKey(pick), l = intKey(pick);
                Integer v = pick.random(0, 9), w = pick.random(0, 9);
                Object vn = pick.random(0, 5) == 0 ? null : v;
                int n = pick.random(-1, 40);
                int choice = pick.random(0, 34);
                if(choice > 23 && m.size < 24) choice = choice % 3;
                String op = "";
                List<String> args = new ArrayList<>();
                Object result = null;
                boolean value = false;
                try{
                    switch(choice){
                        case 0: case 1: op = "put"; args.add("" + k); args.add(hashJson(vn)); result = m.put(k, vn); value = true; break;
                        case 2: op = "putMissing"; args.add("" + k); args.add(hashJson(vn)); result = m.putMissing(k, vn); value = true; break;
                        case 3: {
                            op = "putAll";
                            args.add("" + k); args.add(hashJson(v)); args.add("" + l); args.add(hashJson(w));
                            m.putAll(IntMap.of(k, v, l, w));
                            break;
                        }
                        case 4: op = "get"; args.add("" + k); result = m.get(k); value = true; break;
                        case 5: op = "getDefault"; args.add("" + k); args.add(hashJson(w)); result = m.get(k, (Object)w); value = true; break;
                        case 6: op = "getProv"; args.add("" + k); result = m.get(k, () -> 7); value = true; break;
                        case 7: case 8: op = "remove"; args.add("" + k); result = m.remove(k); value = true; break;
                        case 9: op = "containsKey"; args.add("" + k); result = m.containsKey(k); break;
                        case 10: op = "containsValue"; args.add(hashJson(vn)); result = m.containsValue(vn, false) + "|" + m.containsValue(vn, true); break;
                        case 11: op = "findKey"; args.add(hashJson(vn)); result = m.findKey(vn, false, -99) + "|" + m.findKey(vn, true, -99); break;
                        case 12: op = "clear"; m.clear(); break;
                        case 13: op = "clearMax"; args.add("" + n); m.clear(n); break;
                        case 14: op = "shrink"; args.add("" + n); m.shrink(n); break;
                        case 15: op = "ensureCapacity"; args.add("" + n); m.ensureCapacity(n); break;
                        case 16: op = "hashCode"; result = m.hashCode(); break;
                        case 17: op = "toString"; result = m.toString(); break;
                        case 18: {
                            op = "equalsCopy";
                            IntMap<Object> copy = new IntMap<>(m);
                            Object old = copy.put(k, vn);
                            args.add("" + k); args.add(hashJson(vn));
                            result = m.equals(copy) + "|" + copy.equals(m) + "|" + hashJson(old).replace("\"", "") + "|"
                                + new IntMap<>(m).equals(m) + "|" + m.equalsIdentity(new IntMap<>(m)) + "|" + m.equalsIdentity(copy) + "|" + copy;
                            break;
                        }
                        case 19: {
                            op = "entriesRemove";
                            StringBuilder out = new StringBuilder();
                            IntMap.Entries<Object> it = m.entries();
                            int count = 0;
                            while(it.hasNext()){
                                IntMap.Entry<Object> e = it.next();
                                out.append(e).append(';');
                                if(count++ % 2 == 1) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 20: op = "keysValues"; result = m.keys().toSeq() + "|" + m.values().toArray(); break;
                        case 21: {
                            op = "valuesRemove";
                            StringBuilder out = new StringBuilder();
                            IntMap.Values<Object> it = m.values();
                            while(it.hasNext()){
                                Object val = it.next();
                                out.append(val).append(';');
                                if(val == null || (Integer)val < 4) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 22: {
                            op = "keysRemove";
                            StringBuilder out = new StringBuilder();
                            IntMap.Keys it = m.keys();
                            while(it.hasNext){
                                int key = it.next();
                                out.append(key).append(';');
                                if(key % 2 == 0) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        default: {
                            op = "forEach";
                            StringBuilder out = new StringBuilder();
                            for(IntMap.Entry<Object> e : m) out.append(e.key).append(':').append(e.value).append(';');
                            result = out.toString();
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                    value = false;
                }
                steps.add("{\"op\": \"" + op + "\", \"args\": " + args + ", \"result\": " + intResultJson(result, value)
                    + ", \"size\": " + m.size + ", \"threshold\": " + intField(m, IntMap.class, "threshold")
                    + ", \"hasZeroValue\": " + fieldOf(m, IntMap.class, "hasZeroValue")
                    + ", \"zeroValue\": " + hashJson(fieldOf(m, IntMap.class, "zeroValue"))
                    + ", \"keys\": " + intTableJson((int[])fieldOf(m, IntMap.class, "keyTable"))
                    + ", \"values\": " + tableJson((Object[])fieldOf(m, IntMap.class, "valueTable")) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    // Keys for longMap(): 0, keys whose halves are equal (so key ^ key >>> 32 has a low half of 0), keys that share a
    // low half or a high half, the extremes, and enough small ones to grow a map through several resizes.
    static final long[] longKeys;
    static{
        List<Long> keys = new ArrayList<>();
        for(long i = -4; i <= 20; i++) keys.add(i);
        keys.addAll(Arrays.asList(0x100000000L, 0x100000001L, 0x500000005L, 0x2a0000002aL, -0x100000000L, 0xffffffffL,
            Long.MIN_VALUE, Long.MAX_VALUE, 0x123456789abcdefL, 1L << 40, 0x7fffffff00000000L, 0x80000000L));
        longKeys = new long[keys.size()];
        for(int i = 0; i < longKeys.length; i++) longKeys[i] = keys.get(i);
    }

    static long longKey(Rand pick){
        return longKeys[pick.random(0, longKeys.length - 1)];
    }

    static String longTableJson(long[] table){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(long x : table) out.add(hex(x));
        return out.toString();
    }

    /**
     * LongMap scripts, as intMap() writes IntMap's, every long as 16 hex digits: the keys in the arguments, findKey's
     * results and the key table. LongMap has no of(...) or get(long, Prov): putAll takes a map built with put, and
     * case 6 is eachValue.
     */
    static String longMap(){
        Rand pick = new Rand(83);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            LongMap<Object> m = new LongMap<>(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                long k = longKey(pick), l = longKey(pick);
                Integer v = pick.random(0, 9), w = pick.random(0, 9);
                Object vn = pick.random(0, 5) == 0 ? null : v;
                int n = pick.random(-1, 40);
                int choice = pick.random(0, 34);
                if(choice > 23 && m.size < 24) choice = choice % 3;
                String op = "";
                List<String> args = new ArrayList<>();
                Object result = null;
                boolean value = false;
                try{
                    switch(choice){
                        case 0: case 1: op = "put"; args.add(hex(k)); args.add(hashJson(vn)); result = m.put(k, vn); value = true; break;
                        case 2: op = "putMissing"; args.add(hex(k)); args.add(hashJson(vn)); result = m.putMissing(k, vn); value = true; break;
                        case 3: {
                            op = "putAll";
                            args.add(hex(k)); args.add(hashJson(v)); args.add(hex(l)); args.add(hashJson(w));
                            LongMap<Object> other = new LongMap<>();
                            other.put(k, v);
                            other.put(l, w);
                            m.putAll(other);
                            break;
                        }
                        case 4: op = "get"; args.add(hex(k)); result = m.get(k); value = true; break;
                        case 5: op = "getDefault"; args.add(hex(k)); args.add(hashJson(w)); result = m.get(k, (Object)w); value = true; break;
                        case 6: {
                            op = "eachValue";
                            StringBuilder out = new StringBuilder();
                            m.eachValue(x -> out.append(x).append(';'));
                            result = out.toString();
                            break;
                        }
                        case 7: case 8: op = "remove"; args.add(hex(k)); result = m.remove(k); value = true; break;
                        case 9: op = "containsKey"; args.add(hex(k)); result = m.containsKey(k); break;
                        case 10: op = "containsValue"; args.add(hashJson(vn)); result = m.containsValue(vn, false) + "|" + m.containsValue(vn, true); break;
                        case 11: op = "findKey"; args.add(hashJson(vn)); result = String.format("%016x|%016x", m.findKey(vn, false, -99), m.findKey(vn, true, -99)); break;
                        case 12: op = "clear"; m.clear(); break;
                        case 13: op = "clearMax"; args.add("" + n); m.clear(n); break;
                        case 14: op = "shrink"; args.add("" + n); m.shrink(n); break;
                        case 15: op = "ensureCapacity"; args.add("" + n); m.ensureCapacity(n); break;
                        case 16: op = "hashCode"; result = m.hashCode(); break;
                        case 17: op = "toString"; result = m.toString(); break;
                        case 18: {
                            op = "equalsCopy";
                            LongMap<Object> copy = new LongMap<>(m);
                            Object old = copy.put(k, vn);
                            args.add(hex(k)); args.add(hashJson(vn));
                            result = m.equals(copy) + "|" + copy.equals(m) + "|" + hashJson(old).replace("\"", "") + "|"
                                + new LongMap<>(m).equals(m) + "|" + m.equalsIdentity(new LongMap<>(m)) + "|" + m.equalsIdentity(copy) + "|" + copy;
                            break;
                        }
                        case 19: {
                            op = "entriesRemove";
                            StringBuilder out = new StringBuilder();
                            LongMap.Entries<Object> it = m.entries();
                            int count = 0;
                            while(it.hasNext()){
                                LongMap.Entry<Object> e = it.next();
                                out.append(e).append(';');
                                if(count++ % 2 == 1) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 20: op = "keysValues"; result = m.keys().toSeq() + "|" + m.values().toSeq(); break;
                        case 21: {
                            op = "valuesRemove";
                            StringBuilder out = new StringBuilder();
                            LongMap.Values<Object> it = m.values();
                            while(it.hasNext()){
                                Object val = it.next();
                                out.append(val).append(';');
                                if(val == null || (Integer)val < 4) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 22: {
                            op = "keysRemove";
                            StringBuilder out = new StringBuilder();
                            LongMap.Keys it = m.keys();
                            while(it.hasNext){
                                long key = it.next();
                                out.append(key).append(';');
                                if(key % 2 == 0) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        default: {
                            op = "forEach";
                            StringBuilder out = new StringBuilder();
                            for(LongMap.Entry<Object> e : m) out.append(e.key).append(':').append(e.value).append(';');
                            result = out.toString();
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                    value = false;
                }
                steps.add("{\"op\": \"" + op + "\", \"args\": " + args + ", \"result\": " + intResultJson(result, value)
                    + ", \"size\": " + m.size + ", \"threshold\": " + intField(m, LongMap.class, "threshold")
                    + ", \"hasZeroValue\": " + fieldOf(m, LongMap.class, "hasZeroValue")
                    + ", \"zeroValue\": " + hashJson(fieldOf(m, LongMap.class, "zeroValue"))
                    + ", \"keys\": " + longTableJson((long[])fieldOf(m, LongMap.class, "keyTable"))
                    + ", \"values\": " + tableJson((Object[])fieldOf(m, LongMap.class, "valueTable")) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * IntIntMap scripts, as intMap() writes IntMap's, with int values that wrap when incremented. The value table is
     * written whole: Java leaves a removed key's value in its slot, and clear() leaves them all.
     */
    static String intIntMap(){
        Rand pick = new Rand(47);
        int[] values = {0, 1, 2, 3, -5, 7, 100, Integer.MAX_VALUE, Integer.MIN_VALUE};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            IntIntMap m = new IntIntMap(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int k = intKey(pick), l = intKey(pick);
                int v = values[pick.random(0, values.length - 1)], w = values[pick.random(0, values.length - 1)];
                int n = pick.random(-1, 40);
                int choice = pick.random(0, 36);
                if(choice > 26 && m.size < 24) choice = choice % 3;
                String op = "";
                List<Integer> args = new ArrayList<>();
                String result = "null";
                try{
                    switch(choice){
                        case 0: op = "put"; args.add(k); args.add(v); m.put(k, v); break;
                        case 1: op = "put3"; args.add(k); args.add(v); args.add(w); result = "" + m.put(k, v, w); break;
                        case 2: op = "putMissing"; args.add(k); args.add(v); result = "" + m.putMissing(k, v); break;
                        case 3: op = "putMissing3"; args.add(k); args.add(v); args.add(w); result = "" + m.putMissing(k, v, w); break;
                        case 4: op = "putAll"; args.add(k); args.add(v); args.add(l); args.add(w); m.putAll(IntIntMap.of(k, v, l, w)); break;
                        case 5: op = "get"; args.add(k); result = "" + m.get(k); break;
                        case 6: op = "getDefault"; args.add(k); args.add(w); result = "" + m.get(k, w); break;
                        case 7: op = "increment1"; args.add(k); result = "" + m.increment(k); break;
                        case 8: op = "increment2"; args.add(k); args.add(v); result = "" + m.increment(k, v); break;
                        case 9: op = "increment3"; args.add(k); args.add(v); args.add(w); result = "" + m.increment(k, v, w); break;
                        case 10: case 11: op = "remove"; args.add(k); result = "" + m.remove(k); break;
                        case 12: op = "removeDefault"; args.add(k); args.add(w); result = "" + m.remove(k, w); break;
                        case 13: op = "containsKey"; args.add(k); result = "" + m.containsKey(k); break;
                        case 14: op = "containsValue"; args.add(v); result = "" + m.containsValue(v); break;
                        case 15: op = "findKey"; args.add(v); result = "" + m.findKey(v, -99); break;
                        case 16: op = "clear"; m.clear(); break;
                        case 17: op = "clearMax"; args.add(n); m.clear(n); break;
                        case 18: op = "shrink"; args.add(n); m.shrink(n); break;
                        case 19: op = "ensureCapacity"; args.add(n); m.ensureCapacity(n); break;
                        case 20: op = "hashCode"; result = "" + m.hashCode(); break;
                        case 21: op = "toString"; result = "\"" + m + "\""; break;
                        case 22: {
                            op = "equalsCopy";
                            IntIntMap copy = new IntIntMap(m);
                            copy.put(k, v);
                            args.add(k); args.add(v);
                            result = "\"" + m.equals(copy) + "|" + copy.equals(m) + "|" + new IntIntMap(m).equals(m) + "|" + copy + "\"";
                            break;
                        }
                        case 23: {
                            op = "entriesRemove";
                            StringBuilder out = new StringBuilder();
                            IntIntMap.Entries it = m.entries();
                            int count = 0;
                            while(it.hasNext()){
                                IntIntMap.Entry e = it.next();
                                out.append(e).append(';');
                                if(count++ % 2 == 1) it.remove();
                            }
                            result = "\"" + out + "\"";
                            break;
                        }
                        case 24: op = "keysValues"; result = "\"" + m.keys().toArray() + "|" + m.values().toArray() + "\""; break;
                        case 25: {
                            op = "valuesRemove";
                            StringBuilder out = new StringBuilder();
                            IntIntMap.Values it = m.values();
                            while(it.hasNext()){
                                int value = it.next();
                                out.append(value).append(';');
                                if(value < 3) it.remove();
                            }
                            result = "\"" + out + "\"";
                            break;
                        }
                        default: {
                            op = "forEach";
                            StringBuilder out = new StringBuilder();
                            for(IntIntMap.Entry e : m) out.append(e.key).append(':').append(e.value).append(';');
                            result = "\"" + out + "\"";
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "\"error\"";
                }
                steps.add("{\"op\": \"" + op + "\", \"args\": " + args + ", \"result\": " + result
                    + ", \"size\": " + m.size + ", \"threshold\": " + intField(m, IntIntMap.class, "threshold")
                    + ", \"hasZeroValue\": " + fieldOf(m, IntIntMap.class, "hasZeroValue")
                    + ", \"zeroValue\": " + fieldOf(m, IntIntMap.class, "zeroValue")
                    + ", \"keys\": " + intTableJson((int[])fieldOf(m, IntIntMap.class, "keyTable"))
                    + ", \"values\": " + intTableJson((int[])fieldOf(m, IntIntMap.class, "valueTable")) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * IntFloatMap scripts, as intIntMap() writes IntIntMap's, every float (an argument, a result, a value) as its bits,
     * a signed int. Values include -0 and floats that round when incremented; no NaN.
     */
    static String intFloatMap(){
        Rand pick = new Rand(53);
        float[] values = {0f, -0f, 1f, 1.5f, 0.1f, -2.25f, 16777216f, 3e38f, Float.POSITIVE_INFINITY};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            IntFloatMap m = new IntFloatMap(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int k = intKey(pick), l = intKey(pick);
                float v = values[pick.random(0, values.length - 1)], w = values[pick.random(0, values.length - 1)];
                int n = pick.random(-1, 40);
                int choice = pick.random(0, 38);
                if(choice > 28 && m.size < 24) choice = choice % 3;
                String op = "";
                List<String> args = new ArrayList<>();
                String result = "null";
                try{
                    switch(choice){
                        case 0: op = "put"; args.add("" + k); args.add(floatJson(v)); m.put(k, v); break;
                        case 1: op = "put3"; args.add("" + k); args.add(floatJson(v)); args.add(floatJson(w)); result = floatJson(m.put(k, v, w)); break;
                        case 2: op = "putMissing"; args.add("" + k); args.add(floatJson(v)); m.putMissing(k, v); break;
                        case 3: op = "putMissing3"; args.add("" + k); args.add(floatJson(v)); args.add(floatJson(w)); result = floatJson(m.putMissing(k, v, w)); break;
                        case 4: {
                            op = "putAll";
                            args.add("" + k); args.add(floatJson(v)); args.add("" + l); args.add(floatJson(w));
                            IntFloatMap other = new IntFloatMap();
                            other.put(k, v);
                            other.put(l, w);
                            m.putAll(other);
                            break;
                        }
                        case 5: op = "get"; args.add("" + k); result = floatJson(m.get(k)); break;
                        case 6: op = "getDefault"; args.add("" + k); args.add(floatJson(w)); result = floatJson(m.get(k, w)); break;
                        case 7: op = "increment1"; args.add("" + k); result = floatJson(m.increment(k)); break;
                        case 8: op = "increment2"; args.add("" + k); args.add(floatJson(v)); result = floatJson(m.increment(k, v)); break;
                        case 9: op = "increment3"; args.add("" + k); args.add(floatJson(v)); args.add(floatJson(w)); result = floatJson(m.increment(k, v, w)); break;
                        case 10: case 11: op = "remove"; args.add("" + k); args.add(floatJson(w)); result = floatJson(m.remove(k, w)); break;
                        case 12: op = "containsKey"; args.add("" + k); result = "" + m.containsKey(k); break;
                        case 13: op = "containsValue"; args.add(floatJson(v)); result = "" + m.containsValue(v); break;
                        case 14: op = "containsValueEpsilon"; args.add(floatJson(v)); result = "" + m.containsValue(v, 0.5f); break;
                        case 15: op = "findKey"; args.add(floatJson(v)); result = "" + m.findKey(v, -99); break;
                        case 16: op = "findKeyEpsilon"; args.add(floatJson(v)); result = "" + m.findKey(v, 0.5f, -99); break;
                        case 17: op = "clear"; m.clear(); break;
                        case 18: op = "clearMax"; args.add("" + n); m.clear(n); break;
                        case 19: op = "shrink"; args.add("" + n); m.shrink(n); break;
                        case 20: op = "ensureCapacity"; args.add("" + n); m.ensureCapacity(n); break;
                        case 21: op = "hashCode"; result = "" + m.hashCode(); break;
                        case 22: op = "toString"; result = "\"" + m + "\""; break;
                        case 23: {
                            op = "equalsCopy";
                            IntFloatMap copy = new IntFloatMap(m);
                            copy.put(k, v);
                            args.add("" + k); args.add(floatJson(v));
                            result = "\"" + m.equals(copy) + "|" + copy.equals(m) + "|" + new IntFloatMap(m).equals(m) + "|" + copy + "\"";
                            break;
                        }
                        case 24: {
                            op = "entriesRemove";
                            StringBuilder out = new StringBuilder();
                            IntFloatMap.Entries it = m.entries();
                            int count = 0;
                            while(it.hasNext()){
                                IntFloatMap.Entry e = it.next();
                                out.append(e).append(';');
                                if(count++ % 2 == 1) it.remove();
                            }
                            result = "\"" + out + "\"";
                            break;
                        }
                        case 25: op = "keysValues"; result = "\"" + m.keys().toArray() + "|" + m.values().toArray() + "\""; break;
                        case 26: {
                            op = "valuesRemove";
                            StringBuilder out = new StringBuilder();
                            IntFloatMap.Values it = m.values();
                            while(it.hasNext()){
                                float value = it.next();
                                out.append(value).append(';');
                                if(value < 1.5f) it.remove();
                            }
                            result = "\"" + out + "\"";
                            break;
                        }
                        default: {
                            op = "forEach";
                            StringBuilder out = new StringBuilder();
                            for(IntFloatMap.Entry e : m) out.append(e.key).append(':').append(e.value).append(';');
                            result = "\"" + out + "\"";
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "\"error\"";
                }
                StringJoiner valueText = new StringJoiner(", ", "[", "]");
                for(float x : (float[])fieldOf(m, IntFloatMap.class, "valueTable")) valueText.add(floatJson(x));
                steps.add("{\"op\": \"" + op + "\", \"args\": [" + String.join(", ", args) + "], \"result\": " + result
                    + ", \"size\": " + m.size + ", \"threshold\": " + intField(m, IntFloatMap.class, "threshold")
                    + ", \"hasZeroValue\": " + fieldOf(m, IntFloatMap.class, "hasZeroValue")
                    + ", \"zeroValue\": " + floatJson((Float)fieldOf(m, IntFloatMap.class, "zeroValue"))
                    + ", \"keys\": " + intTableJson((int[])fieldOf(m, IntFloatMap.class, "keyTable"))
                    + ", \"values\": " + valueText + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    // A Bits's words, each a long as 16 hex digits.
    static String bitsJson(Bits b){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(long word : (long[])fieldOf(b, Bits.class, "bits")) out.add("\"" + String.format("%016x", word) + "\"");
        return out.toString();
    }

    // An index for bits(): mostly under 300, the edges of a word often, now and then far out or negative.
    static int bitIndex(Rand pick, boolean negative){
        int roll = pick.random(0, 19);
        if(roll < 4) return Math.max(0, 64 * pick.random(0, 4) + pick.random(-1, 0));
        if(roll == 4) return pick.random(300, 700);
        if(roll == 5 && negative) return pick.random(-70, -1);
        return pick.random(0, 299);
    }

    /**
     * Bits scripts: random operations on two Bits, a and b, made with different sizes, each step with its op, the one
     * it ran on (0 for a, 1 for b), its arguments (ints), its result ("error" if it threw) and both word arrays after
     * it. Indices that would grow an array by millions of words (a negative one, set's to of 0) aren't used where they
     * would.
     */
    static String bits(){
        Rand pick = new Rand(59);
        int[] sizes = {-1, 0, 1, 64, 65, 200};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int sizeA = sizes[script % sizes.length], sizeB = sizes[(script / sizes.length) % sizes.length];
            Bits[] both = {sizeA < 0 ? new Bits() : new Bits(sizeA), sizeB < 0 ? new Bits() : new Bits(sizeB)};
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int target = pick.random(0, 1);
                Bits s = both[target], o = both[1 - target];
                int k = bitIndex(pick, false), any = bitIndex(pick, true);
                int choice = pick.random(0, 29);
                String op = "";
                List<Integer> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: case 1: case 2: op = "set"; args.add(k); s.set(k); break;
                        case 3: {
                            op = "setRange";
                            int from = bitIndex(pick, false), to = bitIndex(pick, false);
                            if(to == 0) to = from;
                            args.add(from); args.add(to);
                            s.set(from, to);
                            break;
                        }
                        case 4: op = "setBool"; args.add(k); args.add(k % 2); s.set(k, k % 2 == 1); break;
                        case 5: op = "clear"; args.add(any); s.clear(any); break;
                        case 6: op = "clearAll"; s.clear(); break;
                        case 7: case 8: op = "get"; args.add(any); result = s.get(any); break;
                        case 9: op = "getAndClear"; args.add(any); result = s.getAndClear(any); break;
                        case 10: op = "getAndSet"; args.add(k); result = s.getAndSet(k); break;
                        case 11: op = "flip"; args.add(k); s.flip(k); break;
                        case 12: op = "numBits"; result = s.numBits(); break;
                        case 13: op = "length"; result = s.length(); break;
                        case 14: op = "isEmpty"; result = s.isEmpty(); break;
                        case 15: op = "nextSetBit"; args.add(any); result = s.nextSetBit(any); break;
                        case 16: op = "nextClearBit"; args.add(any); result = s.nextClearBit(any); break;
                        case 17: op = "and"; s.and(o); break;
                        case 18: op = "andNot"; s.andNot(o); break;
                        case 19: op = "or"; s.or(o); break;
                        case 20: op = "xor"; s.xor(o); break;
                        case 21: op = "intersects"; result = s.intersects(o); break;
                        case 22: op = "containsAll"; result = s.containsAll(o); break;
                        case 23: case 24: op = "hashCode"; result = s.hashCode(); break;
                        case 25: op = "equals"; result = s.equals(o) + "|" + o.equals(s) + "|" + s.equals(s) + "|" + s.equals(null); break;
                        case 26: op = "setBits"; s.set(o); break;
                        case 27: op = "andSelf"; s.and(s); s.or(s); result = s.intersects(s) + "|" + s.containsAll(s); break;
                        case 28: op = "xorSelf"; s.xor(s); break;
                        default: {
                            op = "new";
                            int n = pick.random(-1, 300);
                            args.add(n);
                            both[target] = n < 0 ? new Bits() : new Bits(n);
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                steps.add("{\"op\": \"" + op + "\", \"target\": " + target + ", \"args\": " + args + ", \"result\": "
                    + intResultJson(result, false) + ", \"a\": " + bitsJson(both[0]) + ", \"b\": " + bitsJson(both[1]) + "}");
            }
            scripts.add("{\"sizeA\": " + sizeA + ", \"sizeB\": " + sizeB + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    // A Queue's backing array, null where a slot is empty.
    static String queueValuesJson(Queue<Integer> q){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        // Through reflection: the array is an Object[], and q.values would cast it to Integer[].
        for(Object v : (Object[])fieldOf(q, Queue.class, "values")) out.add(v == null ? "\"null\"" : v.toString());
        return out.toString();
    }

    /**
     * Queue scripts: random operations on queues of small Integers (and now and then null), made with different
     * capacities, each step with its op, its arguments (ints, the string "null" for a null item), its result ("error"
     * if it threw), the size, head, tail and the whole backing array after it ("null" in an empty slot: the port's
     * JSON reader turns a null in an array into a hole). Items stay within Integer's cache (-128 to 127), so
     * Java's identity compares them as the port's rawequal does. Java's toString never returns once shrink() has left
     * tail at values.length (it loops until it runs out of memory): the script writes "error" there without calling it.
     */
    static String queue(){
        Rand pick = new Rand(61);
        int[] capacities = {-1, 0, 1, 2, 5, 8};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = capacities[script % capacities.length];
            Queue<Integer> q = capacity < 0 ? new Queue<>() : new Queue<>(capacity);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                Integer v = pick.random(0, 15) == 0 ? null : pick.random(-5, 40);
                int k = pick.random(-5, 40);
                int i = pick.random(-1, q.size);
                int choice = pick.random(0, 31);
                if(q.size < 6 && pick.random(0, 2) == 0) choice = pick.random(0, 2); // mostly add, until it holds a few
                if(choice == 16 && q.size == 0 && pick.random(0, 3) != 0) choice = 0; // shrinking an empty queue wedges it
                Object[] array = (Object[])fieldOf(q, Queue.class, "values");
                if(array.length == 0 && pick.random(0, 2) == 0) choice = 28; // and then most adds throw: start again
                String op = "";
                List<Integer> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: op = "addLast"; args.add(v); q.addLast(v); break;
                        case 1: op = "addFirst"; args.add(v); q.addFirst(v); break;
                        case 2: op = "add"; args.add(v); q.add(v); break;
                        case 3: op = "removeFirst"; result = q.removeFirst(); break;
                        case 4: op = "removeLast"; result = q.removeLast(); break;
                        case 5: op = "first"; result = q.first(); break;
                        case 6: op = "last"; result = q.last(); break;
                        case 7: op = "get"; args.add(i); result = q.get(i); break;
                        case 8: op = "removeIndex"; args.add(i); result = q.removeIndex(i); break;
                        case 9: op = "indexOf"; args.add(v); args.add(k % 2); result = q.indexOf(v, k % 2 == 1); break;
                        case 10: op = "contains"; args.add(v); result = q.contains(v); break;
                        case 11: op = "containsEquals"; args.add(v); result = q.contains(v, false); break;
                        case 12: op = "remove"; args.add(v); result = q.remove(v); break;
                        case 13: op = "removeIdentity"; args.add(v); result = q.remove(v, true); break;
                        case 14: op = "indexOfBoolf"; args.add(k); result = q.indexOf(x -> x != null && x > k); break;
                        case 15: op = "removeBoolf"; args.add(k); result = q.remove(x -> x != null && x > k); break;
                        case 16: {
                            op = "shrink";
                            Object[] shrunk = ((Queue<?>)q).shrink();
                            result = shrunk.length;
                            break;
                        }
                        case 17: op = "ensureCapacity"; args.add(k); q.ensureCapacity(k); break;
                        case 18: op = "clear"; q.clear(); break;
                        case 19: {
                            op = "toString";
                            int tail = (int)fieldOf(q, Queue.class, "tail");
                            if(q.size > 0 && (tail < 0 || tail >= ((Object[])fieldOf(q, Queue.class, "values")).length)) throw new RuntimeException("never returns");
                            result = q.toString();
                            break;
                        }
                        case 20: op = "hashCode"; result = q.hashCode(); break;
                        case 21: {
                            op = "equalsCopy";
                            Queue<Integer> copy = new Queue<>(pick.random(1, 9));
                            for(int j = 0; j < q.size; j++) copy.addFirst(q.get(q.size - 1 - j));
                            args.add(k);
                            boolean before = q.equals(copy) && copy.equals(q) && q.hashCode() == copy.hashCode();
                            copy.addLast(k);
                            result = before + "|" + q.equals(copy) + "|" + copy.equals(q) + "|" + q.equals(null) + "|" + q.equals(q);
                            break;
                        }
                        case 22: {
                            op = "each";
                            StringBuilder out = new StringBuilder();
                            q.each(x -> out.append(x).append(';'));
                            result = out.toString();
                            break;
                        }
                        case 23: op = "find"; args.add(k); result = q.find(x -> x != null && x > k); break;
                        case 24: {
                            op = "iterRemove";
                            StringBuilder out = new StringBuilder();
                            Iterator<Integer> it = q.iterator();
                            int count = 0;
                            while(it.hasNext()){
                                out.append(it.next()).append(';');
                                if(count++ % 2 == 0) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case 25: {
                            op = "iterators";
                            Iterator<Integer> a = q.iterator(), b = q.iterator(), c = q.iterator();
                            while(a.hasNext()) a.next();
                            Iterator<Integer> d = q.iterator();
                            result = (a != b) + "|" + (c != a && c != b) + "|" + (d == a);
                            break;
                        }
                        case 26: {
                            op = "toArray";
                            StringJoiner out = new StringJoiner(";");
                            for(Integer x : q.toArray(Integer.class)) out.add(String.valueOf(x));
                            result = out.toString();
                            break;
                        }
                        case 27: op = "isEmpty"; result = q.isEmpty(); break;
                        case 28: op = "new"; args.add(k); q = k < 0 ? new Queue<>() : new Queue<>(k % 4); break;
                        default: op = "addLast"; args.add(v); q.addLast(v); break;
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner argsJson = new StringJoiner(", ", "[", "]");
                for(Integer a : args) argsJson.add(a == null ? "\"null\"" : a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argsJson + ", \"result\": " + intResultJson(result, false)
                    + ", \"size\": " + q.size + ", \"head\": " + fieldOf(q, Queue.class, "head") + ", \"tail\": "
                    + fieldOf(q, Queue.class, "tail") + ", \"values\": " + queueValuesJson(q) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * IntQueue scripts, as queue() writes Queue's: random operations on queues made with different capacities, each
     * step with its op, its arguments, its result ("error" if it threw), the size, head, tail and the whole backing
     * array after it. Values include both ends of the int range. As in queue(), toString isn't called once shrink()
     * has left tail at values.length, where Java's never returns.
     */
    static String intQueue(){
        Rand pick = new Rand(89);
        int[] capacities = {-1, 0, 1, 2, 5, 8};
        int[] extremes = {Integer.MIN_VALUE, Integer.MAX_VALUE, -1, 0};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = capacities[script % capacities.length];
            IntQueue q = capacity < 0 ? new IntQueue() : new IntQueue(capacity);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int v = pick.random(0, 9) == 0 ? extremes[pick.random(0, 3)] : pick.random(-5, 40);
                int k = pick.random(-5, 40);
                int i = pick.random(-1, q.size);
                int choice = pick.random(0, 19);
                if(q.size < 6 && pick.random(0, 2) == 0) choice = pick.random(0, 1); // mostly add, until it holds a few
                if(choice == 13 && q.size == 0 && pick.random(0, 3) != 0) choice = 0; // shrinking an empty queue wedges it
                if(q.values.length == 0 && pick.random(0, 2) == 0) choice = 18; // and then most adds throw: start again
                String op = "";
                List<Integer> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: op = "addLast"; args.add(v); q.addLast(v); break;
                        case 1: op = "addFirst"; args.add(v); q.addFirst(v); break;
                        case 2: op = "removeFirst"; result = q.removeFirst(); break;
                        case 3: op = "removeLast"; result = q.removeLast(); break;
                        case 4: op = "first"; result = q.first(); break;
                        case 5: op = "last"; result = q.last(); break;
                        case 6: op = "get"; args.add(i); result = q.get(i); break;
                        case 7: op = "set"; args.add(i); args.add(v); q.set(i, v); break;
                        case 8: op = "removeIndex"; args.add(i); result = q.removeIndex(i); break;
                        case 9: op = "indexOf"; args.add(v); result = q.indexOf(v); break;
                        case 10: op = "removeValue"; args.add(v); result = q.removeValue(v); break;
                        case 11: op = "ensureCapacity"; args.add(k); q.ensureCapacity(k); break;
                        case 12: op = "clear"; q.clear(); break;
                        case 13: op = "shrink"; result = q.shrink().length; break;
                        case 14: {
                            op = "toString";
                            int tail = intField(q, IntQueue.class, "tail");
                            if(q.size > 0 && (tail < 0 || tail >= q.values.length)) throw new RuntimeException("never returns");
                            result = q.toString();
                            break;
                        }
                        case 15: op = "isEmpty"; result = q.isEmpty(); break;
                        case 16: op = "indexOfAt"; args.add(i); result = q.size > 0 && i >= 0 && i < q.size ? q.indexOf(q.get(i)) : -1; break;
                        case 18: op = "new"; args.add(k); q = k < 0 ? new IntQueue() : new IntQueue(k % 4); break;
                        default: op = "addLast"; args.add(v); q.addLast(v); break;
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner argsJson = new StringJoiner(", ", "[", "]");
                for(Integer a : args) argsJson.add(a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argsJson + ", \"result\": " + intResultJson(result, false)
                    + ", \"size\": " + q.size + ", \"head\": " + intField(q, IntQueue.class, "head") + ", \"tail\": "
                    + intField(q, IntQueue.class, "tail") + ", \"values\": " + intTableJson(q.values) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * LongQueue scripts, as intQueue() writes IntQueue's, every long as 16 hex digits: the long arguments and results
     * and the backing array. LongQueue also has a constructor from an array, toArray, and an identity flag on indexOf
     * and removeValue that changes nothing for longs.
     */
    static String longQueue(){
        Rand pick = new Rand(97);
        int[] capacities = {-1, 0, 1, 2, 5, 8};
        long[] extremes = {Long.MIN_VALUE, Long.MAX_VALUE, -1L, 0L, 0x100000000L, 0xffffffffL};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = capacities[script % capacities.length];
            LongQueue q = capacity < 0 ? new LongQueue() : new LongQueue(capacity);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                long v = pick.random(0, 9) == 0 ? extremes[pick.random(0, extremes.length - 1)] : pick.random(-5, 40);
                int k = pick.random(-5, 40);
                int i = pick.random(-1, q.size);
                int choice = pick.random(0, 21);
                if(q.size < 6 && pick.random(0, 2) == 0) choice = pick.random(0, 1); // mostly add, until it holds a few
                if(choice == 13 && q.size == 0 && pick.random(0, 3) != 0) choice = 0; // shrinking an empty queue wedges it
                if(q.values.length == 0 && pick.random(0, 2) == 0) choice = 18; // and then most adds throw: start again
                String op = "";
                List<Object> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 0: op = "addLast"; args.add(v); q.addLast(v); break;
                        case 1: op = "addFirst"; args.add(v); q.addFirst(v); break;
                        case 2: op = "removeFirst"; result = q.removeFirst(); break;
                        case 3: op = "removeLast"; result = q.removeLast(); break;
                        case 4: op = "first"; result = q.first(); break;
                        case 5: op = "last"; result = q.last(); break;
                        case 6: op = "get"; args.add(i); result = q.get(i); break;
                        case 7: op = "set"; args.add(i); args.add(v); q.set(i, v); break;
                        case 8: op = "removeIndex"; args.add(i); result = q.removeIndex(i); break;
                        case 9: op = "indexOf"; args.add(v); args.add(k % 2); result = q.indexOf(v, k % 2 == 1); break;
                        case 10: op = "removeValue"; args.add(v); args.add(k % 2); result = q.removeValue(v, k % 2 == 1); break;
                        case 11: op = "ensureCapacity"; args.add(k); q.ensureCapacity(k); break;
                        case 12: op = "clear"; q.clear(); break;
                        case 13: op = "shrink"; result = q.shrink().length; break;
                        case 14: {
                            op = "toString";
                            int tail = intField(q, LongQueue.class, "tail");
                            if(q.size > 0 && (tail < 0 || tail >= q.values.length)) throw new RuntimeException("never returns");
                            result = q.toString();
                            break;
                        }
                        case 15: op = "isEmpty"; result = q.isEmpty(); break;
                        case 16: op = "indexOfAt"; args.add(i); result = q.size > 0 && i >= 0 && i < q.size ? q.indexOf(q.get(i), false) : -1; break;
                        case 17: {
                            op = "toArray";
                            StringJoiner out = new StringJoiner(";");
                            for(long x : q.toArray()) out.add(String.format("%016x", x));
                            result = out.toString();
                            break;
                        }
                        case 19: {
                            op = "newArray";
                            long[] array = new long[pick.random(0, 20)];
                            for(int j = 0; j < array.length; j++) array[j] = j * 0x100000001L - 3;
                            args.add(array.length);
                            q = new LongQueue(array);
                            break;
                        }
                        case 18: op = "new"; args.add(k); q = k < 0 ? new LongQueue() : new LongQueue(k % 4); break;
                        default: op = "addLast"; args.add(v); q.addLast(v); break;
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner argsJson = new StringJoiner(", ", "[", "]");
                for(Object a : args) argsJson.add(a instanceof Long ? hex((Long)a) : a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argsJson + ", \"result\": "
                    + (result instanceof Long ? hex((Long)result) : intResultJson(result, false))
                    + ", \"size\": " + q.size + ", \"head\": " + intField(q, LongQueue.class, "head") + ", \"tail\": "
                    + intField(q, LongQueue.class, "tail") + ", \"values\": " + longTableJson(q.values) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    // The comparators pQueue() makes its queues with: 0 none (natural order), 1 all equal (as Astar's), 2 reversed,
    // 3 by |x| % 4.
    static Comparator<Integer> pQueueComparator(int id){
        switch(id){
            case 1: return (a, b) -> 0;
            case 2: return (a, b) -> b - a;
            case 3: return (a, b) -> Integer.compare(Math.abs(a) % 4, Math.abs(b) % 4);
            default: return null;
        }
    }

    /**
     * PQueue scripts: random operations on priority queues of small Integers, made with different capacities and
     * comparators (pQueueComparator), each step with its op, its arguments, its result ("error" if it threw), the size,
     * the array's length and the whole array after it ("null" in an empty slot), which shows where siftUp and siftDown
     * put each element, ties included. The queues of 40 and 64 only grow and poll, to pass both of growToSize's ratios.
     */
    static String pQueue(){
        Rand pick = new Rand(101);
        int[] capacities = {-1, 0, 1, 3, 40, 64};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = capacities[script % capacities.length];
            int comparator = capacity < 0 ? 0 : (script / capacities.length) % 4;
            PQueue<Integer> q = capacity < 0 ? new PQueue<>() : new PQueue<>(capacity, pQueueComparator(comparator));
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 100; step++){
                Integer v = pick.random(0, 20) == 0 ? null : pick.random(-9, 30);
                int i = pick.random(-1, q.size + 1);
                int choice = pick.random(0, 9);
                if(q.size < 4 && pick.random(0, 1) == 0) choice = 0;
                if(capacity >= 40 && (pick.random(0, 3) != 0 || choice == 6 || choice == 7)) choice = 0; // never cleared
                String op = "";
                List<Integer> args = new ArrayList<>();
                Object result = null;
                try{
                    switch(choice){
                        case 1: op = "poll"; result = q.poll(); break;
                        case 2: op = "peek"; result = q.peek(); break;
                        case 3: op = "get"; args.add(i); result = q.get(i); break;
                        case 4: op = "size"; result = q.size(); break;
                        case 5: op = "empty"; result = q.empty(); break;
                        case 6: op = "clear"; q.clear(); break;
                        case 7: {
                            op = "new";
                            int k = pick.random(-1, 5), c = pick.random(0, 3);
                            args.add(k);
                            args.add(c);
                            q = new PQueue<>(k, pQueueComparator(c));
                            break;
                        }
                        default: op = "add"; args.add(v); result = q.add(v); break;
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner argsJson = new StringJoiner(", ", "[", "]");
                for(Integer a : args) argsJson.add(a == null ? "\"null\"" : a.toString());
                StringJoiner queueJson = new StringJoiner(", ", "[", "]");
                for(Object x : q.queue) queueJson.add(x == null ? "\"null\"" : x.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argsJson + ", \"result\": " + intResultJson(result, false)
                    + ", \"size\": " + q.size + ", \"capacity\": " + q.queue.length + ", \"queue\": " + queueJson + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"comparator\": " + comparator + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    // binaryHeap()'s node values: repeats, both signs of zero, the extremes, infinities and NaN.
    static final float[] heapValues = {0f, -0f, 1f, 1f, 1.5f, 2f, -3f, 0.1f, 7.25f, -2.5f, 100f, Float.NaN, Float.MIN_VALUE,
        Float.MAX_VALUE, Float.POSITIVE_INFINITY, Float.NEGATIVE_INFINITY};

    static int heapPlace(BinaryHeap.Node[] pool, Object node){
        if(node == null) return -1;
        for(int j = 0; j < pool.length; j++) if(pool[j] == node) return j;
        throw new IllegalStateException("not a pool node");
    }

    /**
     * BinaryHeap scripts: random operations on min and max heaps over a pool of 10 nodes, each step with its op, its
     * arguments (a node by its place in the pool, -1 for null; a value as its float bits), its result (a node's place,
     * a value's bits, "error" if it threw), the size, the array's length, the array after it (pool places, -1 in an
     * empty slot) and each pool node's value bits and index. The values (heapValues) take down() to the missing right
     * child that Java dereferences, and NaN past every comparison.
     */
    static String binaryHeap(){
        Rand pick = new Rand(103);
        int[] capacities = {-1, 0, 1, 2, 5, 16};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = capacities[script % capacities.length];
            boolean max = capacity >= 0 && script % 4 >= 2;
            final boolean startMax = max; // new() changes max as the script runs
            BinaryHeap<BinaryHeap.Node> h = capacity < 0 ? new BinaryHeap<>() : new BinaryHeap<>(capacity, max);
            BinaryHeap.Node[] pool = new BinaryHeap.Node[10];
            StringJoiner poolJson = new StringJoiner(", ", "[", "]");
            for(int j = 0; j < pool.length; j++){
                pool[j] = new BinaryHeap.Node(heapValues[pick.random(0, heapValues.length - 1)]);
                poolJson.add(floatJson(pool[j].getValue()));
            }
            StringJoiner steps = new StringJoiner(",\n");
            boolean failed = false;
            for(int step = 0; step < 80; step++){
                int p = pick.random(0, 12) == 0 ? -1 : pick.random(0, 9);
                BinaryHeap.Node node = p < 0 ? null : pool[p];
                float value = heapValues[pick.random(0, heapValues.length - 1)];
                int k = pick.random(-1, 6);
                int choice = pick.random(0, 15);
                if(h.size < 4 && pick.random(0, 1) == 0) choice = pick.random(0, 1);
                if(failed && pick.random(0, 2) == 0) choice = 12;
                String op = "";
                List<String> args = new ArrayList<>();
                String result = "null";
                failed = false;
                try{
                    switch(choice){
                        case 1: op = "addValue"; args.add("" + p); args.add(floatJson(value)); result = "" + heapPlace(pool, h.add(node, value)); break;
                        case 2: op = "peek"; result = "" + heapPlace(pool, h.peek()); break;
                        case 3: op = "pop"; result = "" + heapPlace(pool, h.pop()); break;
                        case 4: op = "remove"; args.add("" + p); result = "" + heapPlace(pool, h.remove(node)); break;
                        case 5: op = "contains"; args.add("" + p); args.add("" + (k & 1)); result = "" + h.contains(node, (k & 1) == 1); break;
                        case 6: op = "setValue"; args.add("" + p); args.add(floatJson(value)); h.setValue(node, value); break;
                        case 7: op = "clear"; h.clear(); break;
                        case 8: op = "isEmpty"; result = "" + h.isEmpty(); break;
                        case 9: op = "hashCode"; result = "" + h.hashCode(); break;
                        case 10: op = "toString"; result = "\"" + h.toString() + "\""; break;
                        case 11: {
                            op = "equalsCopy";
                            args.add("" + k);
                            BinaryHeap.Node[] nodes = (BinaryHeap.Node[])fieldOf(h, BinaryHeap.class, "nodes");
                            BinaryHeap<BinaryHeap.Node> copy = new BinaryHeap<>(k, max);
                            for(int j = 0; j < h.size; j++) copy.add(new BinaryHeap.Node(nodes[j].getValue()));
                            String before = h.equals(copy) + "|" + copy.equals(h) + "|" + (h.hashCode() == copy.hashCode());
                            copy.add(new BinaryHeap.Node(1f));
                            result = "\"" + before + "|" + h.equals(copy) + "|" + h.equals(null) + "|" + h.equals(h) + "\"";
                            break;
                        }
                        case 12: {
                            op = "new";
                            max = (p & 1) == 1;
                            args.add("" + k);
                            args.add("" + (p & 1));
                            h = new BinaryHeap<>(k, max);
                            break;
                        }
                        default: op = "add"; args.add("" + p); result = "" + heapPlace(pool, h.add(node)); break;
                    }
                }catch(RuntimeException e){
                    result = "\"error\"";
                    failed = true;
                }
                StringJoiner nodesJson = new StringJoiner(", ", "[", "]");
                for(Object x : (Object[])fieldOf(h, BinaryHeap.class, "nodes")) nodesJson.add("" + heapPlace(pool, x));
                StringJoiner stateJson = new StringJoiner(", ", "[", "]");
                for(BinaryHeap.Node x : pool) stateJson.add("[" + floatJson(x.getValue()) + ", " + fieldOf(x, BinaryHeap.Node.class, "index") + "]");
                steps.add("{\"op\": \"" + op + "\", \"args\": [" + String.join(", ", args) + "], \"result\": " + result
                    + ", \"size\": " + h.size + ", \"nodes\": " + nodesJson + ", \"pool\": " + stateJson + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"max\": " + startMax + ", \"pool\": " + poolJson + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    // A whole Object[] as JSON: "null" in an empty slot.
    static String objectArrayJson(Object[] array){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(Object x : array) out.add(x == null ? "\"null\"" : x.toString());
        return out.toString();
    }

    /**
     * SnapshotSeq scripts: random operations on SnapshotSeqs of small Integers, ordered and not, each step with its op,
     * its arguments, its result ("error" if it threw), the size, the whole items array, how many snapshots are open,
     * whether the snapshot is the items array, the recycled array's length (-1 for none) and the last four arrays
     * begin() returned, as they stand: what a reader of each would see. Mathf.rand is seeded with the script's number at
     * its start, for shuffle.
     */
    @SuppressWarnings({"unchecked", "rawtypes"})
    static String snapshotSeq(){
        Rand pick = new Rand(107);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            boolean ordered = script % 2 == 0;
            SnapshotSeq<Integer> s = new SnapshotSeq<>(ordered, 4);
            Mathf.rand.setSeed(script);
            List<Object[]> taken = new ArrayList<>();
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int size = s.size;
                Integer v = pick.random(-3, 20), w = pick.random(-3, 20);
                int i = pick.random(-1, size), j = pick.random(-1, size);
                int choice = pick.random(0, 27);
                if(size < 3 && pick.random(0, 1) == 0) choice = 0;
                String op;
                List<Integer> args = new ArrayList<>();
                Object result = null;
                switch(choice){
                    case 1: case 25: op = "begin"; break;
                    case 2: case 26: op = "end_"; break;
                    case 3: op = "set"; args.add(i); args.add(v); break;
                    case 4: op = "insert"; args.add(i); args.add(v); break;
                    case 5: op = "swap"; args.add(i); args.add(j); break;
                    case 6: op = "remove"; args.add(v); break;
                    case 7: op = "removeInt"; args.add(i); break;
                    case 8: op = "removeRange"; args.add(Math.min(i, j)); args.add(Math.max(i, j)); break;
                    case 9: op = "removeAllSeq"; args.add(v); args.add(w); break;
                    case 10: op = "removeAllPred"; args.add(v); break;
                    case 11: op = "pop"; break;
                    case 12: op = "popConstructor"; break;
                    case 13: op = "clear"; break;
                    case 14: op = "sort"; break;
                    case 15: op = "sortComparator"; break;
                    case 16: op = "sortFloatf"; break;
                    case 17: op = "reverse"; break;
                    case 18: op = "shuffle"; break;
                    case 19: op = "truncate"; args.add(i); break;
                    case 20: op = "setSize"; args.add(i + 1); break;
                    case 21: op = "setSeq"; args.add(v); args.add(w); break;
                    case 22: op = "addAll"; args.add(v); args.add(w); break;
                    case 23: op = "shrink"; break;
                    case 24: op = "ensureCapacity"; args.add(i + 2); break;
                    default: op = "add"; args.add(v); break;
                }
                try{
                    switch(op){
                        case "begin": taken.add(((SnapshotSeq)s).begin()); break;
                        case "end_": s.end(); break;
                        case "set": s.set(i, v); break;
                        case "insert": s.insert(i, v); break;
                        case "swap": s.swap(i, j); break;
                        case "remove": result = s.remove(v); break;
                        case "removeInt": result = s.remove(i); break;
                        case "removeRange": s.removeRange(Math.min(i, j), Math.max(i, j)); break;
                        case "removeAllSeq": result = s.removeAll(Seq.with(v, w), false); break;
                        case "removeAllPred": s.removeAll(x -> x > v); break;
                        case "pop": result = s.pop(); break;
                        case "popConstructor": result = s.pop(() -> 99); break;
                        case "clear": s.clear(); break;
                        case "sort": s.sort(); break;
                        case "sortComparator": s.sort((a, b) -> b - a); break;
                        case "sortFloatf": s.sort(x -> -x); break;
                        case "reverse": s.reverse(); break;
                        case "shuffle": s.shuffle(); break;
                        case "truncate": s.truncate(i); break;
                        case "setSize": ((SnapshotSeq)s).setSize(i + 1); break;
                        case "setSeq": s.set(Seq.with(v, w)); break;
                        case "addAll": s.addAll(v, w); break;
                        case "shrink": ((SnapshotSeq)s).shrink(); break;
                        case "ensureCapacity": ((SnapshotSeq)s).ensureCapacity(i + 2); break;
                        default: s.add(v); break;
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                Object[] items = (Object[])fieldOf(s, Seq.class, "items");
                Object[] recycled = (Object[])fieldOf(s, SnapshotSeq.class, "recycled");
                StringJoiner takenJson = new StringJoiner(", ", "[", "]");
                for(int k = Math.max(0, taken.size() - 4); k < taken.size(); k++) takenJson.add(objectArrayJson(taken.get(k)));
                StringJoiner argsJson = new StringJoiner(", ", "[", "]");
                for(Integer a : args) argsJson.add(a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argsJson + ", \"result\": " + intResultJson(result, false)
                    + ", \"size\": " + s.size + ", \"items\": " + objectArrayJson(items) + ", \"snapshots\": "
                    + fieldOf(s, SnapshotSeq.class, "snapshots") + ", \"snapshotIsItems\": "
                    + (fieldOf(s, SnapshotSeq.class, "snapshot") == items) + ", \"recycled\": "
                    + (recycled == null ? -1 : recycled.length) + ", \"taken\": " + takenJson + "}");
            }
            scripts.add("{\"ordered\": " + ordered + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * DelayedRemovalSeq scripts: random operations on DelayedRemovalSeqs of small Integers, ordered and not, with
     * begin() and end() nested, each step with its op, its arguments, its result ("error" if it threw), the size, the
     * whole items array, how deep the iteration is, the noted indices and the clear mark. removeAll(pred) runs only
     * outside begin() and end(), where it ends. Mathf.rand is seeded with the script's number at its start, for shuffle.
     */
    @SuppressWarnings({"unchecked", "rawtypes"})
    static String delayedRemovalSeq(){
        Rand pick = new Rand(109);
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            boolean ordered = script % 2 == 0;
            DelayedRemovalSeq<Integer> s = new DelayedRemovalSeq<>(ordered, 4);
            Mathf.rand.setSeed(script);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int size = s.size;
                Integer v = pick.random(-3, 20), w = pick.random(-3, 20);
                int i = pick.random(-1, size), j = pick.random(-1, size);
                int choice = pick.random(0, 25);
                if(size < 3 && pick.random(0, 1) == 0) choice = 0;
                int iterating = (int)fieldOf(s, DelayedRemovalSeq.class, "iterating");
                if(choice == 10 && iterating > 0) choice = 0; // removeAll(pred) never ends between begin and end
                String op;
                List<Integer> args = new ArrayList<>();
                Object result = null;
                switch(choice){
                    case 1: case 23: op = "begin"; break;
                    case 2: case 24: op = "end_"; break;
                    case 3: op = "set"; args.add(i); args.add(v); break;
                    case 4: op = "insert"; args.add(i); args.add(v); break;
                    case 5: op = "swap"; args.add(i); args.add(j); break;
                    case 6: op = "remove"; args.add(v); break;
                    case 7: case 25: op = "removeInt"; args.add(i); break;
                    case 8: op = "removeRange"; args.add(Math.min(i, j)); args.add(Math.max(i, j)); break;
                    case 9: op = "removeAllSeq"; args.add(v); args.add(w); break;
                    case 10: op = "removeAllPred"; args.add(v); break;
                    case 11: op = "pop"; break;
                    case 12: op = "popConstructor"; break;
                    case 13: op = "clear"; break;
                    case 14: op = "sort"; break;
                    case 15: op = "sortComparator"; break;
                    case 16: op = "reverse"; break;
                    case 17: op = "shuffle"; break;
                    case 18: op = "truncate"; args.add(i); break;
                    case 19: op = "setSize"; args.add(i + 1); break;
                    case 20: op = "setSeq"; args.add(v); args.add(w); break;
                    case 21: op = "addAll"; args.add(v); args.add(w); break;
                    case 22: op = "indexOf"; args.add(v); break;
                    default: op = "add"; args.add(v); break;
                }
                try{
                    switch(op){
                        case "begin": s.begin(); break;
                        case "end_": s.end(); break;
                        case "set": s.set(i, v); break;
                        case "insert": s.insert(i, v); break;
                        case "swap": s.swap(i, j); break;
                        case "remove": result = s.remove(v); break;
                        case "removeInt": result = s.remove(i); break;
                        case "removeRange": s.removeRange(Math.min(i, j), Math.max(i, j)); break;
                        case "removeAllSeq": result = s.removeAll(Seq.with(v, w), false); break;
                        case "removeAllPred": s.removeAll(x -> x > v); break;
                        case "pop": result = s.pop(); break;
                        case "popConstructor": result = s.pop(() -> 99); break;
                        case "clear": s.clear(); break;
                        case "sort": s.sort(); break;
                        case "sortComparator": s.sort((a, b) -> b - a); break;
                        case "reverse": s.reverse(); break;
                        case "shuffle": s.shuffle(); break;
                        case "truncate": s.truncate(i); break;
                        case "setSize": ((DelayedRemovalSeq)s).setSize(i + 1); break;
                        case "setSeq": s.set(Seq.with(v, w)); break;
                        case "addAll": s.addAll(v, w); break;
                        case "indexOf": result = s.indexOf(v); break;
                        default: s.add(v); break;
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                IntSeq noted = (IntSeq)fieldOf(s, DelayedRemovalSeq.class, "remove");
                StringJoiner notedJson = new StringJoiner(", ", "[", "]");
                for(int k = 0; k < noted.size; k++) notedJson.add("" + noted.get(k));
                StringJoiner argsJson = new StringJoiner(", ", "[", "]");
                for(Integer a : args) argsJson.add(a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argsJson + ", \"result\": " + intResultJson(result, false)
                    + ", \"size\": " + s.size + ", \"items\": " + objectArrayJson((Object[])fieldOf(s, Seq.class, "items"))
                    + ", \"iterating\": " + fieldOf(s, DelayedRemovalSeq.class, "iterating") + ", \"remove\": " + notedJson
                    + ", \"clear\": " + fieldOf(s, DelayedRemovalSeq.class, "clear") + "}");
            }
            scripts.add("{\"ordered\": " + ordered + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * ArrayMap scripts: random operations on ordered and unordered maps of small Integers (now and then null, as key
     * or value), made with different capacities, each step with its op, its arguments ("null" for null), its result
     * ("error" if it threw), the size, the capacity and both whole arrays after it. Indices run from -1 past size, so
     * Java's array and arraycopy exceptions show. Mathf.rand is seeded with the script's number at its start, for
     * shuffle.
     */
    @SuppressWarnings({"unchecked", "rawtypes"})
    static String arrayMap(){
        Rand pick = new Rand(113);
        int[] capacities = {-1, 0, 1, 3, 8};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = capacities[script % capacities.length];
            boolean ordered = script % 3 != 0;
            ArrayMap<Integer, Integer> m = capacity < 0 ? new ArrayMap<>() : new ArrayMap<>(ordered, capacity);
            boolean startOrdered = m.ordered;
            Mathf.rand.setSeed(script);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                int size = m.size;
                Integer k = pick.random(0, 12) == 0 ? null : pick.random(0, 9);
                Integer v = pick.random(0, 12) == 0 ? null : pick.random(-5, 30);
                int i = pick.random(-1, size + 1), n = pick.random(-1, 4);
                int choice = pick.random(0, 33);
                if(size < 4 && pick.random(0, 1) == 0) choice = 0;
                String op;
                List<Integer> args = new ArrayList<>();
                Object result = null;
                switch(choice){
                    case 1: op = "putAt"; args.add(k); args.add(v); args.add(i); break;
                    case 2: op = "get"; args.add(k); break;
                    case 3: op = "getKey"; args.add(v); args.add(n & 1); break;
                    case 4: op = "getKeyAt"; args.add(i); break;
                    case 5: op = "getValueAt"; args.add(i); break;
                    case 6: op = "firstKey"; break;
                    case 7: op = "firstValue"; break;
                    case 8: op = "setKey"; args.add(i); args.add(k); break;
                    case 9: op = "setValue"; args.add(i); args.add(v); break;
                    case 10: op = "insert"; args.add(i); args.add(k); args.add(v); break;
                    case 11: op = "containsKey"; args.add(k); break;
                    case 12: op = "containsValue"; args.add(v); args.add(n & 1); break;
                    case 13: op = "indexOfKey"; args.add(k); break;
                    case 14: op = "indexOfValue"; args.add(v); args.add(n & 1); break;
                    case 15: op = "removeKey"; args.add(k); break;
                    case 16: op = "removeValue"; args.add(v); args.add(n & 1); break;
                    case 17: op = "removeIndex"; args.add(i); break;
                    case 18: op = "peekKey"; break;
                    case 19: op = "peekValue"; break;
                    case 20: op = "clear"; break;
                    case 21: op = "clearMax"; args.add(n * 3); break;
                    case 22: op = "shrink"; break;
                    case 23: op = "ensureCapacity"; args.add(n); break;
                    case 24: op = "reverse"; break;
                    case 25: op = "shuffle"; break;
                    case 26: op = "truncate"; args.add(i - 1); break;
                    case 27: op = "hashCode"; break;
                    case 28: op = "toString"; break;
                    case 29: op = "equalsCopy"; args.add(k); args.add(v); break;
                    case 30: op = "putAllCopy"; args.add(n + 1); args.add(n); break;
                    case 31: op = "entries"; args.add(n & 1); break;
                    case 32: op = "toArrays"; args.add(n + 1); break;
                    case 33: op = "nested"; break;
                    default: op = "put"; args.add(k); args.add(v); break;
                }
                try{
                    switch(op){
                        case "putAt": result = m.put(k, v, i); break;
                        case "get": result = m.get(k); break;
                        case "getKey": result = m.getKey(v, (n & 1) == 1); break;
                        case "getKeyAt": result = m.getKeyAt(i); break;
                        case "getValueAt": result = m.getValueAt(i); break;
                        case "firstKey": result = m.firstKey(); break;
                        case "firstValue": result = m.firstValue(); break;
                        case "setKey": m.setKey(i, k); break;
                        case "setValue": m.setValue(i, v); break;
                        case "insert": m.insert(i, k, v); break;
                        case "containsKey": result = m.containsKey(k); break;
                        case "containsValue": result = m.containsValue(v, (n & 1) == 1); break;
                        case "indexOfKey": result = m.indexOfKey(k); break;
                        case "indexOfValue": result = m.indexOfValue(v, (n & 1) == 1); break;
                        case "removeKey": result = m.removeKey(k); break;
                        case "removeValue": result = m.removeValue(v, (n & 1) == 1); break;
                        case "removeIndex": m.removeIndex(i); break;
                        case "peekKey": result = m.peekKey(); break;
                        case "peekValue": result = m.peekValue(); break;
                        case "clear": m.clear(); break;
                        case "clearMax": m.clear(n * 3); break;
                        case "shrink": m.shrink(); break;
                        case "ensureCapacity": m.ensureCapacity(n); break;
                        case "reverse": m.reverse(); break;
                        case "shuffle": m.shuffle(); break;
                        case "truncate": m.truncate(i - 1); break;
                        case "hashCode": result = m.hashCode(); break;
                        case "toString": result = m.toString(); break;
                        case "equalsCopy": {
                            ArrayMap<Integer, Integer> copy = new ArrayMap<>(m), reversed = new ArrayMap<>(!m.ordered, 2);
                            // Raw arrays: the map's are Object[], and m.keys[j] would cast them to Integer[].
                            Object[] mk = (Object[])fieldOf(m, ArrayMap.class, "keys"), mv = (Object[])fieldOf(m, ArrayMap.class, "values");
                            for(int j = m.size - 1; j >= 0; j--) ((ArrayMap)reversed).put(mk[j], mv[j]);
                            String before = m.equals(copy) + "|" + copy.equals(m) + "|" + (m.hashCode() == copy.hashCode()) + "|" + m.equals(reversed);
                            copy.put(k, v);
                            result = before + "|" + m.equals(copy) + "|" + copy.equals(m) + "|" + m.equals(null) + "|" + m.equals(m);
                            break;
                        }
                        case "putAllCopy": {
                            ArrayMap<Integer, Integer> copy = new ArrayMap<>(m);
                            m.putAll(copy, n + 1, n);
                            break;
                        }
                        case "entries": {
                            StringBuilder out = new StringBuilder();
                            Iterator<ObjectMap.Entry<Integer, Integer>> it = m.entries();
                            int count = 0;
                            while(it.hasNext()){
                                ObjectMap.Entry<Integer, Integer> e = it.next();
                                out.append(e.key).append('=').append(e.value).append(';');
                                if((n & 1) == 1 && count++ % 2 == 0) it.remove();
                            }
                            result = out.toString();
                            break;
                        }
                        case "toArrays": {
                            ArrayMap.Keys<Integer> keys = m.keys();
                            ArrayMap.Values<Integer> values = m.values();
                            for(int j = 0; j < n + 1 && keys.hasNext(); j++){ keys.next(); values.next(); }
                            result = keys.toArray() + "|" + values.toArray(Seq.with(99));
                            break;
                        }
                        case "nested": {
                            ArrayMap.Keys<Integer> a = m.keys();
                            m.keys();
                            result = "" + a.hasNext();
                            break;
                        }
                        default: result = m.put(k, v); break;
                    }
                }catch(RuntimeException e){
                    result = "error";
                }
                StringJoiner argsJson = new StringJoiner(", ", "[", "]");
                for(Integer a : args) argsJson.add(a == null ? "\"null\"" : a.toString());
                steps.add("{\"op\": \"" + op + "\", \"args\": " + argsJson + ", \"result\": " + intResultJson(result, false)
                    + ", \"size\": " + m.size + ", \"keys\": " + objectArrayJson((Object[])fieldOf(m, ArrayMap.class, "keys"))
                    + ", \"values\": " + objectArrayJson((Object[])fieldOf(m, ArrayMap.class, "values")) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"ordered\": " + startOrdered + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * Point2's calls: the statics that pack and unpack a position into an int, and each instance method on points
     * whose ints reach both ends of the int range (so add, sub and the distances wrap) and of the short range (so pack
     * truncates). A Point2 is Q, [x, y].
     */
    static String point2(){
        Calls c = new Calls();
        int[] ints = {0, 1, -1, 7, -300, 32767, 32768, -32769, 65535, 100000, 46341, Integer.MAX_VALUE, Integer.MIN_VALUE};
        List<Point2> ps = new ArrayList<>();
        for(int i = 0; i < ints.length; i++) ps.add(new Point2(ints[i], ints[(i * 5 + 3) % ints.length]));
        List<Point2> others = Arrays.asList(ps.get(0), ps.get(3), ps.get(4), ps.get(9), ps.get(11), ps.get(12));
        for(int a : ints){
            c.call("unpack", "I>Q", Point2.unpack(a), a);
            c.call("x", "I>I", (int)Point2.x(a), a);
            c.call("y", "I>I", (int)Point2.y(a), a);
            for(int b : ints){
                c.call("pack", "II>I", Point2.pack(a, b), a, b);
                c.call("equals", "IIII>Z", Point2.equals(a, b, a, b), a, b, a, b);
                c.call("equals", "IIII>Z", Point2.equals(a, b, b, a), a, b, b, a);
            }
        }
        for(Point2 p : ps){
            c.pt("pack", "Q>I", p.cpy(), Point2::pack);
            c.pt("cpy", "Q>Q", p.cpy(), Point2::cpy);
            c.pt("hashCode", "Q>I", p.cpy(), Point2::hashCode);
            c.pt("toString", "Q>S", p.cpy(), Point2::toString);
            for(int steps = -5; steps <= 5; steps++){
                final int n = steps;
                c.pt("rotate", "QI>Q", p.cpy(), q -> q.rotate(n), n);
            }
            for(Point2 o : others){
                c.pt("set", "QQ>Q", p.cpy(), q -> q.set(o), o);
                c.pt("dst2", "QQ>F", p.cpy(), q -> q.dst2(o), o);
                c.pt("dst", "QQ>F", p.cpy(), q -> q.dst(o), o);
                c.pt("add", "QQ>Q", p.cpy(), q -> q.add(o), o);
                c.pt("sub", "QQ>Q", p.cpy(), q -> q.sub(o), o);
                c.pt("equals", "QQ>Z", p.cpy(), q -> q.equals(o), o);
                c.pt("set", "QII>Q", p.cpy(), q -> q.set(o.x, o.y), o.x, o.y);
                c.pt("dst2", "QII>F", p.cpy(), q -> q.dst2(o.x, o.y), o.x, o.y);
                c.pt("dst", "QII>F", p.cpy(), q -> q.dst(o.x, o.y), o.x, o.y);
                c.pt("add", "QII>Q", p.cpy(), q -> q.add(o.x, o.y), o.x, o.y);
                c.pt("sub", "QII>Q", p.cpy(), q -> q.sub(o.x, o.y), o.x, o.y);
                c.pt("equals", "QII>Z", p.cpy(), q -> q.equals(o.x, o.y), o.x, o.y);
            }
            c.pt("equals", "QQ>Z", p.cpy(), q -> q.equals(q.cpy()), p.cpy());
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    /**
     * Rect's methods over hand-picked rectangles (Arc's tests', unit squares, negative and zero sizes), rectangles of
     * awkward floats (-0, the float limits, infinity, NaN) and random ones on a quarter grid, so edges meet exactly.
     * Each is the receiver of every method, and of the two-argument ones with a shorter list of rectangles, points and
     * circles. fromString runs on each rectangle's toString and on malformed strings: out is the rectangle it read, as
     * B, or null where Java throws.
     */
    static String rect(){
        Calls c = new Calls();
        float[] fs = {0f, -0f, 1f, -1f, 0.5f, 2.5f, -3.75f, 0.1f, 1e-3f, 100f, 3e7f, 1e30f, -1e30f, Float.MIN_VALUE,
            Float.MAX_VALUE, Float.POSITIVE_INFINITY, Float.NaN};
        int n = fs.length;
        List<Rect> rs = new ArrayList<>(Arrays.asList(new Rect(0, 0, 1, 1), new Rect(1, 0, 2, 1), new Rect(0, 0, 10, 10),
            new Rect(2, 2, 3, 3), new Rect(-5, -5, 10, 10), new Rect(0.5f, 0.5f, 0.25f, 0.25f),
            new Rect(5f, -4.1f, 0.03f, -0.02f), new Rect(), new Rect(0, 0, 4, 2), new Rect(1, 1, 2, 4),
            new Rect(3, 3, 0, 5), new Rect(-1, -2, -3, -4), new Rect(0.1f, 0.2f, 0.3f, 0.7f), new Rect(1, 1, 2, 9),
            new Rect(1, 1, 9, 2), new Rect(Float.NaN, 0, 1, 1), new Rect(0.1f, 0.1f, 0.7f, 0.7f),
            new Rect(Float.MIN_VALUE, Float.MIN_VALUE, Float.MIN_VALUE, Float.MIN_VALUE),
            new Rect(Float.intBitsToFloat(0xffc00000), 1, 2, 3)));
        int hand = rs.size();
        for(int i = 0; i < 11; i++) rs.add(new Rect(fs[i], fs[(i * 3 + 1) % n], fs[(i * 5 + 2) % n], fs[(i * 7 + 3) % n]));
        Random r = new Random(31);
        for(int i = 0; i < 12; i++){
            rs.add(new Rect((r.nextInt(81) - 40) / 4f, (r.nextInt(81) - 40) / 4f, (r.nextInt(73) - 8) / 4f, (r.nextInt(73) - 8) / 4f));
        }
        // Arc's two, a box round others' edges, the awkward floats, NaN, -0, and two random ones.
        List<Rect> others = Arrays.asList(rs.get(0), rs.get(1), rs.get(2), rs.get(5), rs.get(11), rs.get(12), rs.get(13),
            rs.get(14), rs.get(15), rs.get(16), rs.get(hand + 1), rs.get(hand + 6), rs.get(hand + 15), rs.get(hand + 19));
        List<Vec2> points = Arrays.asList(new Vec2(0, 0), new Vec2(1, 1), new Vec2(0.5f, 0.5f), new Vec2(10, 10),
            new Vec2(2, 5), new Vec2(-5, -4.1f), new Vec2(Float.NaN, 0), new Vec2(1e30f, -0f));
        List<Circle> circles = Arrays.asList(new Circle(0, 0, 1), new Circle(0.5f, 0.5f, 0.5f), new Circle(5, 5, 5),
            new Circle(2, 2, 0), new Circle(1, 1, 1.5f), new Circle(-0f, 0, 0.25f), new Circle(3, 3, 1), new Circle(Float.NaN, 0, 1),
            new Circle(0.6f, 0.6f, 0.2f));
        float[] amounts = {0f, 1f, -1f, 2.5f, 1e-3f, Float.MIN_VALUE};
        StringJoiner from = new StringJoiner(",\n", "[\n", "\n]");
        for(Rect a : rs){
            c.on("toString", "B>S", new Rect(a), new Rect(a), Rect::toString);
            c.on("hashCode", "B>I", new Rect(a), new Rect(a), Rect::hashCode);
            c.on("area", "B>F", new Rect(a), new Rect(a), Rect::area);
            c.on("perimeter", "B>F", new Rect(a), new Rect(a), Rect::perimeter);
            c.on("normalize", "B>B", new Rect(a), new Rect(a), Rect::normalize);
            c.on("getAspectRatio", "B>F", new Rect(a), new Rect(a), Rect::getAspectRatio);
            c.on("getX", "B>F", new Rect(a), new Rect(a), Rect::getX);
            c.on("getY", "B>F", new Rect(a), new Rect(a), Rect::getY);
            c.on("getWidth", "B>F", new Rect(a), new Rect(a), Rect::getWidth);
            c.on("getHeight", "B>F", new Rect(a), new Rect(a), Rect::getHeight);
            Vec2 junk = new Vec2(7f, -7f);
            c.on("getPosition", "BV>V", new Rect(a), new Rect(a), q -> q.getPosition(junk.cpy()), junk.cpy());
            c.on("getSize", "BV>V", new Rect(a), new Rect(a), q -> q.getSize(junk.cpy()), junk.cpy());
            c.on("getCenter", "BV>V", new Rect(a), new Rect(a), q -> q.getCenter(junk.cpy()), junk.cpy());
            c.on("equals", "BB>Z", new Rect(a), new Rect(a), q -> q.equals(new Rect(a)), new Rect(a));
            for(float f : amounts){
                c.on("setCentered", "BFFF>B", new Rect(a), new Rect(a), q -> q.setCentered(a.y, f, a.width), a.y, f, a.width);
                c.on("setCentered", "BFFFF>B", new Rect(a), new Rect(a), q -> q.setCentered(f, a.x, a.height, f), f, a.x, a.height, f);
                c.on("setX", "BF>B", new Rect(a), new Rect(a), q -> q.setX(f), f);
                c.on("setY", "BF>B", new Rect(a), new Rect(a), q -> q.setY(f), f);
                c.on("setWidth", "BF>B", new Rect(a), new Rect(a), q -> q.setWidth(f), f);
                c.on("setHeight", "BF>B", new Rect(a), new Rect(a), q -> q.setHeight(f), f);
                c.on("setSize", "BF>B", new Rect(a), new Rect(a), q -> q.setSize(f), f);
                c.on("setSize", "BFF>B", new Rect(a), new Rect(a), q -> q.setSize(f, a.x), f, a.x);
                c.on("grow", "BF>B", new Rect(a), new Rect(a), q -> q.grow(f), f);
                c.on("grow", "BFF>B", new Rect(a), new Rect(a), q -> q.grow(a.y, f), a.y, f);
                c.on("move", "BFF>B", new Rect(a), new Rect(a), q -> q.move(f, a.width), f, a.width);
                c.on("set", "BFFFF>B", new Rect(a), new Rect(a), q -> q.set(f, a.height, a.x, f), f, a.height, a.x, f);
            }
            for(Rect o : others){
                c.on("set", "BB>B", new Rect(a), new Rect(a), q -> q.set(o), new Rect(o));
                c.on("contains", "BB>Z", new Rect(a), new Rect(a), q -> q.contains(o), new Rect(o));
                c.on("overlaps", "BB>Z", new Rect(a), new Rect(a), q -> q.overlaps(o), new Rect(o));
                c.on("overlaps", "BFFFF>Z", new Rect(a), new Rect(a), q -> q.overlaps(o.x, o.y, o.width, o.height), o.x, o.y, o.width, o.height);
                c.on("merge", "BB>B", new Rect(a), new Rect(a), q -> q.merge(o), new Rect(o));
                c.on("fitOutside", "BB>B", new Rect(a), new Rect(a), q -> q.fitOutside(o), new Rect(o));
                c.on("fitInside", "BB>B", new Rect(a), new Rect(a), q -> q.fitInside(o), new Rect(o));
                c.on("equals", "BB>Z", new Rect(a), new Rect(a), q -> q.equals(o), new Rect(o));
                c.call("contains", "FFFFFFFF>Z", Rect.contains(a.x, a.y, a.width, a.height, o.x, o.y, o.width, o.height),
                    a.x, a.y, a.width, a.height, o.x, o.y, o.width, o.height);
            }
            for(Vec2 p : points){
                c.on("contains", "BFF>Z", new Rect(a), new Rect(a), q -> q.contains(p.x, p.y), p.x, p.y);
                c.on("contains", "BV>Z", new Rect(a), new Rect(a), q -> q.contains(p), p.cpy());
                c.call("contains", "FFFFFF>Z", Rect.contains(a.x, a.y, a.width, a.height, p.x, p.y), a.x, a.y, a.width, a.height, p.x, p.y);
                c.on("merge", "BFF>B", new Rect(a), new Rect(a), q -> q.merge(p.x, p.y), p.x, p.y);
                c.on("merge", "BV>B", new Rect(a), new Rect(a), q -> q.merge(p), p.cpy());
                c.on("setPosition", "BFF>B", new Rect(a), new Rect(a), q -> q.setPosition(p.x, p.y), p.x, p.y);
                c.on("setPosition", "BV>B", new Rect(a), new Rect(a), q -> q.setPosition(p), p.cpy());
                c.on("setCenter", "BFF>B", new Rect(a), new Rect(a), q -> q.setCenter(p.x, p.y), p.x, p.y);
                c.on("setCenter", "BV>B", new Rect(a), new Rect(a), q -> q.setCenter(p), p.cpy());
            }
            for(Circle o : circles){
                c.on("contains", "BC>Z", new Rect(a), new Rect(a), q -> q.contains(o), new Circle(o));
            }
            c.on("merge", "BFF>B", new Rect(a), new Rect(a), q -> q.merge(a.x, a.y), a.x, a.y);
            c.on("merge", "BV>B", new Rect(a), new Rect(a), q -> q.merge(new Vec2(a.x, a.y)), new Vec2(a.x, a.y));
            for(int k : new int[]{0, 1, 3, points.size()}){
                Vec2[] vs = points.subList(0, k).toArray(new Vec2[0]);
                c.on("merge", "BW>B", new Rect(a), new Rect(a), q -> q.merge(vs), (Object)vs);
            }
            from.add("{\"in\": " + Calls.encode('S', a.toString()) + ", \"out\": " + Calls.encode('B', new Rect().fromString(a.toString())) + "}");
        }
        String[] malformed = {"", "[", "]", "[]", "[1,2,3]", "[1,2,3,4", "1,2,3,4]", "(1,2,3,4)", "[1,2,3,4,5]", "[a,2,3,4]",
            "[,1,2,3]", "[1,,2,3]", "[1,2,3,]", "[1,2,3,4] ", " [1,2,3,4]", "[ 1, 2 ,3 ,4 ]", "[1f,2d,3F,4D]", "[NaN,-Infinity,Infinity,-0]",
            "[1e40,1e-50,-1e40,3.4028235E38]", "[+1,-2,+3.5,-.5]", "[1.,.5,1e3,1E-3]", "[1e,2,3,4]", "[0x10,2,3,4]", "[1..2,2,3,4]",
            "[1,2,3,4]]", "[[1,2,3,4]", "[1 2,3,4,5]", "[1,2,3,45", "[1,2,3,4)", ",1,2,3,4]"};
        for(String v : malformed){
            String out;
            try{
                out = Calls.encode('B', new Rect().fromString(v));
            }catch(ArcRuntimeException e){
                out = "null";
            }
            from.add("{\"in\": " + Calls.encode('S', v) + ", \"out\": " + out + "}");
        }
        return "{\"calls\": " + c.out + ",\n\"fromString\": " + from + "}\n";
    }

    /**
     * Interp: every named Interp (its interface's fields, found by reflection, in declaration order) over a values in
     * and around 0 to 1, NaN among them, and each class over a range of its constructor's arguments: fn is the class's
     * name, and its arguments are the constructor's, then a. Bounce[], BounceIn[] and BounceOut[] are the classes'
     * (widths, heights) constructors. apply is the default apply(start, end, a) of the named Interp its S names.
     */
    static String interp() throws Exception{
        Calls c = new Calls();
        List<Float> as = new ArrayList<>(Arrays.asList(-0.5f, -0.1f, -0f, 0f, 1e-3f, 0.05f, 0.1f, 0.2f, 0.25f, 0.3f,
            1f / 3f, 0.4f, 0.49f, 0.5f, 0.51f, 0.6f, 0.7f, 0.75f, 0.8f, 0.9f, 0.99f, 0.995f, 1f, 1.1f, 1.5f, 2f, Float.NaN,
            // where sine's a * PI rounding to a float first changes Mathf.cos's table index
            (float)(246582 / 2000000.0), (float)(248291 / 2000000.0), (float)(276123 / 2000000.0)));
        Random r = new Random(53);
        for(int i = 0; i < 30; i++) as.add(r.nextFloat());
        List<String> names = new ArrayList<>();
        for(java.lang.reflect.Field f : Interp.class.getFields()){
            Interp in = (Interp)f.get(null);
            names.add(f.getName());
            for(float a : as) c.call(f.getName(), "F>F", in.apply(a), a);
        }
        for(float p : new float[]{0.5f, 1.5f, 2f, 3f, 2.5f, -1f, 0f, 7f}){
            for(float a : as){
                c.call("Pow", "FF>F", new Interp.Pow(p).apply(a), p, a);
                c.call("PowIn", "FF>F", new Interp.PowIn(p).apply(a), p, a);
                c.call("PowOut", "FF>F", new Interp.PowOut(p).apply(a), p, a);
            }
        }
        float[][] exps = {{2f, 10f}, {2f, 5f}, {3f, 4f}, {1.5f, 2.5f}, {10f, 0.5f}, {0.5f, 3f}};
        for(float[] e : exps){
            for(float a : as){
                c.call("Exp", "FFF>F", new Interp.Exp(e[0], e[1]).apply(a), e[0], e[1], a);
                c.call("ExpIn", "FFF>F", new Interp.ExpIn(e[0], e[1]).apply(a), e[0], e[1], a);
                c.call("ExpOut", "FFF>F", new Interp.ExpOut(e[0], e[1]).apply(a), e[0], e[1], a);
            }
        }
        float[][] elastics = {{2f, 10f, 7f, 1f}, {2f, 10f, 6f, 1f}, {3f, 5f, 4f, 1.5f}, {1.5f, 2f, 1f, 0.5f}, {2f, 8f, 3f, 2f}};
        for(float[] e : elastics){
            int b = (int)e[2];
            for(float a : as){
                c.call("Elastic", "FFIFF>F", new Interp.Elastic(e[0], e[1], b, e[3]).apply(a), e[0], e[1], b, e[3], a);
                c.call("ElasticIn", "FFIFF>F", new Interp.ElasticIn(e[0], e[1], b, e[3]).apply(a), e[0], e[1], b, e[3], a);
                c.call("ElasticOut", "FFIFF>F", new Interp.ElasticOut(e[0], e[1], b, e[3]).apply(a), e[0], e[1], b, e[3], a);
            }
        }
        for(int b = 2; b <= 5; b++){
            for(float a : as){
                c.call("Bounce", "IF>F", new Interp.Bounce(b).apply(a), b, a);
                c.call("BounceIn", "IF>F", new Interp.BounceIn(b).apply(a), b, a);
                c.call("BounceOut", "IF>F", new Interp.BounceOut(b).apply(a), b, a);
            }
        }
        // {0.9}, {0.3}: 4 / width rounds to a float before it multiplies the height, and that shows.
        float[][][] tables = {{{0.5f, 0.3f, 0.2f}, {1f, 0.3f, 0.1f}}, {{0.8f, 0.2f}, {1f, 0.2f}}, {{1.2f}, {1f}}, {{0.9f}, {0.3f}}};
        for(float[][] t : tables){
            for(float a : as){
                c.call("Bounce[]", "AAF>F", new Interp.Bounce(t[0], t[1]).apply(a), t[0], t[1], a);
                c.call("BounceIn[]", "AAF>F", new Interp.BounceIn(t[0], t[1]).apply(a), t[0], t[1], a);
                c.call("BounceOut[]", "AAF>F", new Interp.BounceOut(t[0], t[1]).apply(a), t[0], t[1], a);
            }
        }
        for(float s : new float[]{0f, 0.5f, 1f, 1.5f, 2f, -1f, 0.3f, 1e-8f, 123.456f, 0.7f, 0.95f}){
            for(float a : as){
                c.call("Swing", "FF>F", new Interp.Swing(s).apply(a), s, a);
                c.call("SwingIn", "FF>F", new Interp.SwingIn(s).apply(a), s, a);
                c.call("SwingOut", "FF>F", new Interp.SwingOut(s).apply(a), s, a);
            }
        }
        float[][] ranges = {{0f, 1f}, {-3.5f, 12.25f}, {10f, 0.1f}};
        for(String name : names){
            Interp in = (Interp)Interp.class.getField(name).get(null);
            for(float[] e : ranges){
                for(int i = 0; i < as.size(); i += 4){
                    float a = as.get(i);
                    c.call("apply", "SFFF>F", in.apply(e[0], e[1], a), name, e[0], e[1], a);
                }
            }
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    /** The index of o in list by identity, or -1: which element findClosest and findFurthest returned. */
    static int indexIn(Object[] list, Object o){
        for(int i = 0; i < list.length; i++) if(list[i] == o) return i;
        return -1;
    }

    /**
     * Geometry's static methods over hand-picked and random arguments. A method that takes a callback (circle,
     * raycast, iterateLine, the polygon iterators) also has a call whose result is everything the callback was given,
     * in order: fn names it (circle's own result is its points, raycastPoints and iterateLinePoints are the others').
     * findClosest and findFurthest give the index of the element they found (-1 for none): findClosestSeq and
     * findFurthestSeq pass the list as a Seq, and the If forms take a predicate, x > 0. pixelCircleSquare's checker
     * is solid for 0 <= x, y < index * 2 - 1, pixelCircleDiamond's for |x| + |y| < index,
     * pixelCircleCorner's for (-1, -1) alone, and ensureCCW's result is the array it reordered. The calls share
     * Geometry's temporaries in order, and the first sets the one overlap reads.
     */
    static String geometry(){
        Calls c = new Calls();
        Rect r0 = new Rect(0, 0, 2, 2), r1 = new Rect(1, 0, 2, 2);
        c.call("overlap", "BBZ>V", Geometry.overlap(r0, r1, true), new Rect(r0), new Rect(r1), true);

        for(int i : new int[]{-9, -5, -4, -1, 0, 1, 3, 4, 7, 8, 13, Integer.MAX_VALUE, Integer.MIN_VALUE}){
            c.call("d4", "I>Q", Geometry.d4(i), i);
            c.call("d4x", "I>I", Geometry.d4x(i), i);
            c.call("d4y", "I>I", Geometry.d4y(i), i);
            c.call("d8", "I>Q", Geometry.d8(i), i);
            c.call("d8edge", "I>Q", Geometry.d8edge(i), i);
        }

        for(int[] a : new int[][]{{0, 0, 0}, {0, 0, 1}, {3, -2, 2}, {5, 5, 3}, {-4, 7, 4}, {0, 0, -1}}){
            IntSeq got = new IntSeq();
            Geometry.circle(a[0], a[1], a[2], (x, y) -> got.add(x, y));
            c.call("circle", "III>K", got.toArray(), a[0], a[1], a[2]);
        }
        for(int[] a : new int[][]{{0, 0, 5, 5, 2}, {4, 4, 5, 5, 3}, {2, 3, 4, 6, 1}, {10, 10, 5, 5, 2}, {-1, -1, 3, 3, 2}, {2, 2, 3, 3, 0}}){
            IntSeq got = new IntSeq();
            Geometry.circle(a[0], a[1], a[2], a[3], a[4], (x, y) -> got.add(x, y));
            c.call("circle", "IIIII>K", got.toArray(), a[0], a[1], a[2], a[3], a[4]);
        }

        Vec2 same = new Vec2(1, 1);
        Vec2[] pts = {new Vec2(0, 0), new Vec2(3, 4), new Vec2(-3, 4), same, new Vec2(Float.NaN, 0), new Vec2(1, 1),
            new Vec2(10, -10), new Vec2(-0f, 0), new Vec2(0.5f, 0.5f)};
        float[][] queries = {{0, 0}, {1, 1}, {2, 3}, {-5, 5}, {100, 100}, {Float.NaN, Float.NaN}, {0.5f, 0.5f}, {-0.1f, 0.2f}};
        for(int k : new int[]{0, 1, 4, 5, pts.length}){
            Vec2[] list = Arrays.copyOf(pts, k);
            Seq<Vec2> seq = new Seq<>(list);
            for(float[] q : queries){
                float x = q[0], y = q[1];
                c.call("findClosest", "FFW>I", indexIn(list, Geometry.findClosest(x, y, list)), x, y, (Object)list);
                c.call("findFurthest", "FFW>I", indexIn(list, Geometry.findFurthest(x, y, seq)), x, y, (Object)list);
                c.call("findClosestSeq", "FFW>I", indexIn(list, Geometry.findClosest(x, y, seq)), x, y, (Object)list);
                c.call("findClosestIf", "FFW>I", indexIn(list, Geometry.findClosest(x, y, seq, v -> v.x > 0)), x, y, (Object)list);
                c.call("findFurthestIf", "FFW>I", indexIn(list, Geometry.findFurthest(x, y, seq, v -> v.x > 0)), x, y, (Object)list);
            }
        }

        for(float index : new float[]{0f, 0.5f, 1f, 1.5f, 1.75f, 2f, 2.5f, 3f, 3.5f, 4f, 5f, 6.5f, 8f, 10f, -0.75f, -1.25f}){
            c.attempt("pixelCircle", "F>W", () -> Geometry.pixelCircle(index), index);
            c.attempt("pixelCircleSquare", "F>W", () -> Geometry.pixelCircle(index, (i, x, y) -> x >= 0 && y >= 0 && x < i * 2 - 1 && y < i * 2 - 1), index);
            c.attempt("pixelCircleDiamond", "F>W", () -> Geometry.pixelCircle(index, (i, x, y) -> Math.abs(x) + Math.abs(y) < i), index);
            c.attempt("pixelCircleCorner", "F>W", () -> Geometry.pixelCircle(index, (i, x, y) -> x == -1 && y == -1), index);
        }

        for(int amount : new int[]{-1, 0, 1, 3, 4, 5, 6, 7, 9, 11, 12, 13, 17, 23, 31, 100}){
            for(float size : new float[]{1f, 2.5f, 0.1f, 100f}){
                c.attempt("regPoly", "IF>A", () -> Geometry.regPoly(amount, size), amount, size);
            }
        }

        float[][] lines = {{0, 0, 0, 10, 0, 1}, {0, 0, 0, 3, 4, 0.7f}, {5, -2, 1, 7, -3, 0.25f}, {0, 1, 1, 1, 1, 1},
            {0, 0, 0, 1, 1, 2}, {0, -5.5f, 3.25f, 12.1f, -7.7f, 1.3f}, {0, 0, 0, 1, 0, 0.1f}, {0, 0, 0, 3, 0, -1}};
        for(float[] l : lines){
            FloatSeq got = new FloatSeq();
            float offset = Geometry.iterateLine(l[0], l[1], l[2], l[3], l[4], l[5], got::add);
            c.call("iterateLine", "FFFFFF>F", offset, l[0], l[1], l[2], l[3], l[4], l[5]);
            c.call("iterateLinePoints", "FFFFFF>A", got.toArray(), l[0], l[1], l[2], l[3], l[4], l[5]);
        }

        Random r = new Random(61);
        float[] random = new float[12];
        for(int i = 0; i < random.length; i++) random[i] = r.nextFloat() * 100f - 50f;
        float[][] polygons = {{0, 0, 1, 0, 1, 1, 0, 1}, {0, 0, 0, 1, 1, 1, 1, 0}, {0, 0, 4, 0, 0, 3}, Geometry.regPoly(5, 2f),
            Geometry.regPoly(7, 1.5f), {0, 0, 4, 0, 4, 4, 2, 1, 0, 4}, {0, 0, 1, 1, 2, 2}, random,
            {0.1f, 0.2f, 0.7f, 0.3f, 0.9f, 0.8f, 0.3f, 0.95f, -0.1f, 0.6f}, {5, 5}, {}};
        for(float[] p : polygons){
            FloatSeq got = new FloatSeq();
            if(p.length >= 2) Geometry.iteratePolySegments(p, (x, y, x2, y2) -> got.add(x, y, x2, y2));
            c.call("iteratePolySegments", "A>A", got.toArray(), p.clone());
            FloatSeq path = new FloatSeq();
            Geometry.iteratePolygon((x, y) -> path.add(x, y), p);
            c.call("iteratePolygon", "A>A", path.toArray(), p.clone());
            int n = p.length;
            int[][] ranges = {{0, n}, {2, n - 2}, {0, n - 2}, {2, n - 4}, {0, 4}, {0, n + 2}, {0, n - 1}, {2, n - 3}};
            for(int[] range : ranges){
                int o = range[0], k = range[1];
                if(k < 0) continue;
                c.attempt("polygonCentroid", "AIIV>V", () -> Geometry.polygonCentroid(p.clone(), o, k, new Vec2(7, 7)), p.clone(), o, k, new Vec2(7, 7));
                c.attempt("polygonArea", "AII>F", () -> Geometry.polygonArea(p.clone(), o, k), p.clone(), o, k);
                c.attempt("isClockwise", "AII>Z", () -> Geometry.isClockwise(p.clone(), o, k), p.clone(), o, k);
                c.attempt("ensureCCW", "AII>A", () -> {
                    float[] q = p.clone();
                    Geometry.ensureCCW(q, o, k);
                    return q;
                }, p.clone(), o, k);
            }
            c.attempt("ensureCCW", "A>A", () -> {
                float[] q = p.clone();
                Geometry.ensureCCW(q);
                return q;
            }, p.clone());
        }

        int[][] rays = {{0, 0, 5, 3, 99, 99}, {0, 0, 5, 3, 2, 1}, {3, 3, 3, 3, 99, 99}, {-2, 4, 6, -1, 99, 99}, {0, 0, 0, -7, 0, -4},
            {10, 0, -10, 5, 99, 99}, {0, 0, 1, 7, 99, 99}, {0, 0, 2, 4, 99, 99}, {0, 0, 3, 6, 99, 99}, {5, 5, 1, -3, 99, 99}};
        for(int[] a : rays){
            IntSeq got = new IntSeq();
            boolean hit = Geometry.raycast(a[0], a[1], a[2], a[3], (x, y) -> {
                got.add(x, y);
                return x == a[4] && y == a[5];
            });
            c.call("raycast", "IIIIII>Z", hit, a[0], a[1], a[2], a[3], a[4], a[5]);
            c.call("raycastPoints", "IIIIII>K", got.toArray(), a[0], a[1], a[2], a[3], a[4], a[5]);
        }

        Rect[] rects = {new Rect(0, 0, 10, 10), new Rect(2, 2, 3, 3), new Rect(-5, -5, 2, 8), new Rect(0, 0, 0, 0),
            new Rect(1, 1, 4, 0), new Rect(0.1f, 0.3f, 0.7f, 0.9f), new Rect(1, 0, 2, 2)};
        // {-5, 5, 0, 5} ends on the first box's edge, and {-5, 0, 15, 0} runs along its bottom. {0.4, 1.22487271, 0.4, 0.3}
        // enters (0.1, 0.3, 0.7, 0.9) from above where the top edge's sum must round before the subtraction.
        List<float[]> segments = new ArrayList<>(Arrays.asList(new float[]{-5, 5, 15, 5}, new float[]{5, -5, 5, 15},
            new float[]{0, 0, 10, 10}, new float[]{5, 5, 6, 6}, new float[]{20, 20, 30, 30}, new float[]{12, 5, -3, 5},
            new float[]{5, 5, 5, 5}, new float[]{-1, -1, -1, 20}, new float[]{0, 10, 10, 0}, new float[]{0.2f, -1, 0.6f, 2},
            new float[]{-5, 5, 0, 5}, new float[]{-5, 0, 15, 0}, new float[]{0.4f, 1.22487271f, 0.4f, 0.3f}));
        for(int i = 0; i < 10; i++) segments.add(new float[]{r.nextFloat() * 30f - 10f, r.nextFloat() * 30f - 10f, r.nextFloat() * 30f - 10f, r.nextFloat() * 30f - 10f});
        for(Rect rect : rects){
            for(float[] s : segments){
                c.call("raycastRect", "FFFFB>V", Geometry.raycastRect(s[0], s[1], s[2], s[3], rect), s[0], s[1], s[2], s[3], new Rect(rect));
                float cx = rect.x + rect.width / 2, cy = rect.y + rect.height / 2;
                float hx = rect.height / 2f, hy = rect.width / 2f;
                c.call("raycastRect", "FFFFFFFF>V", Geometry.raycastRect(s[0], s[1], s[2], s[3], cx, cy, hx, hy), s[0], s[1], s[2], s[3], cx, cy, hx, hy);
            }
            boolean flag = false;
            for(Rect o : rects){
                c.call("overlap", "BBZ>V", Geometry.overlap(rect, o, flag), new Rect(rect), new Rect(o), flag);
                flag = !flag;
            }
        }

        Vec2[][] triangles = {{new Vec2(0, 0), new Vec2(4, 0), new Vec2(0, 4)}, {new Vec2(1, 1), new Vec2(5, 2), new Vec2(2, 6)},
            {new Vec2(0, 0), new Vec2(1, 1), new Vec2(2, 2)}, {new Vec2(0.1f, 0.2f), new Vec2(-3.3f, 0.7f), new Vec2(1.9f, -2.6f)}};
        Vec2[] ps = {new Vec2(1, 1), new Vec2(0, 0), new Vec2(4, 0), new Vec2(3, 3), new Vec2(-1, 2), new Vec2(0.5f, 0.25f), new Vec2(0.3f, 0.3f)};
        for(Vec2[] t : triangles){
            for(Vec2 p : ps){
                Vec2 bary = Geometry.toBarycoord(p, t[0], t[1], t[2], new Vec2(7, -7));
                c.call("toBarycoord", "VVVVV>V", bary, p, t[0], t[1], t[2], new Vec2(7, -7));
                c.call("barycoordInsideTriangle", "V>Z", Geometry.barycoordInsideTriangle(bary), bary);
                c.call("fromBarycoord", "VVVVV>V", Geometry.fromBarycoord(bary, t[0], t[1], t[2], new Vec2(7, -7)), bary, t[0], t[1], t[2], new Vec2(7, -7));
                c.call("fromBarycoord", "VFFF>F", Geometry.fromBarycoord(bary, p.x, t[1].y, -3.5f), bary, p.x, t[1].y, -3.5f);
                c.call("fromBarycoord", "VVVVV>V", Geometry.fromBarycoord(p, t[0], t[1], t[2], new Vec2(7, -7)), p, t[0], t[1], t[2], new Vec2(7, -7));
            }
        }

        float[][] quads = {{1, -3, 2}, {1, 2, 1}, {1, 0, 1}, {0, 1, 1}, {2, -1, -1}, {-1, 3, 4}, {1, -5, 6}, {0.5f, 0.1f, -0.3f},
            {1e-3f, 2, 1}, {1, 1, -6}, {0, 0, 0}, {1, -2, 1}, {Float.NaN, 1, 1}, {1, -2, 0}, {1, 2, 0}};
        for(float[] q : quads) c.f("lowestPositiveRoot", Geometry.lowestPositiveRoot(q[0], q[1], q[2]), q[0], q[1], q[2]);

        List<float[]> tris = new ArrayList<>(Arrays.asList(new float[]{0, 0, 4, 0, 0, 4}, new float[]{1, 1, 5, 2, 2, 6},
            new float[]{0, 0, 1, 1, 2, 2}, new float[]{0, 0, 0, 1, 0, 2}, new float[]{1, 1, 1, 1, 1, 1}, new float[]{0, 0, 1, 1e-7f, 2, 0},
            new float[]{0, 0, 4, 0, 2, 3}, new float[]{0, 0, 2, 3, 4, 3}, new float[]{0.1f, 0.2f, -3.3f, 0.7f, 1.9f, -2.6f},
            new float[]{-1, 0, 1, 0, 0, 1.7320508f}, new float[]{0, 0, 1e-4f, 0, 0, 1e-4f},
            // a determinant of exactly FLOAT_ROUNDING_ERROR, and y2 - y1 under it as a double but not as a float
            new float[]{0, 0, 1, 0, 0, 1e-6f}, new float[]{0, 1e-6f, 1, 1e-20f, 0.5f, 3},
            // the third point nearest the origin
            new float[]{5, 5, 6, 0, 0.5f, 0.5f}));
        for(int i = 0; i < 12; i++){
            float[] t = new float[6];
            for(int j = 0; j < 6; j++) t[j] = i < 6 ? (r.nextInt(41) - 20) / 4f : r.nextFloat() * 100f - 50f;
            tris.add(t);
        }
        for(float[] t : tris){
            c.fz("colinear", Geometry.colinear(t[0], t[1], t[2], t[3], t[4], t[5]), t);
            c.f("triangleCircumradius", Geometry.triangleCircumradius(t[0], t[1], t[2], t[3], t[4], t[5]), t);
            c.f("triangleQuality", Geometry.triangleQuality(t[0], t[1], t[2], t[3], t[4], t[5]), t);
            c.f("triangleArea", Geometry.triangleArea(t[0], t[1], t[2], t[3], t[4], t[5]), t);
            c.call("triangleCentroid", "FFFFFFV>V", Geometry.triangleCentroid(t[0], t[1], t[2], t[3], t[4], t[5], new Vec2(7, 7)),
                t[0], t[1], t[2], t[3], t[4], t[5], new Vec2(7, 7));
            c.attempt("triangleCircumcenter", "FFFFFFV>V", () -> Geometry.triangleCircumcenter(t[0], t[1], t[2], t[3], t[4], t[5], new Vec2(7, 7)),
                t[0], t[1], t[2], t[3], t[4], t[5], new Vec2(7, 7));
        }
        for(int i = 0; i + 1 < tris.size(); i++){
            float[] a = tris.get(i), b = tris.get(i + 1);
            c.call("quadrilateralCentroid", "FFFFFFFFV>V", Geometry.quadrilateralCentroid(a[0], a[1], a[2], a[3], b[0], b[1], b[4], b[5], new Vec2(7, 7)),
                a[0], a[1], a[2], a[3], b[0], b[1], b[4], b[5], new Vec2(7, 7));
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    /** A static method of arc.util.noise that only its package can call, opened by reflection. */
    static java.lang.reflect.Method hidden(Class<?> type, String name, Class<?>... params) throws Exception{
        java.lang.reflect.Method m = type.getDeclaredMethod(name, params);
        m.setAccessible(true);
        return m;
    }

    /**
     * Arc's noise, and the java.util.Random Noise seeds its tables from. Four lists: random (each seed's draws: "@seed"
     * makes a new Random from the long it gives, then nextDouble and nextLong draw), noise (Noise, its tables seeded
     * with 100 as Java's start, then reseeded by "@seed" and put back), simplex and ridged. The package-private
     * helpers (Noise's rawNoise of three, Simplex's perm, fastfloor and dot, Ridged's range, gradient noise, lerp and
     * curves) are called by reflection under their own names. E is a double Math.pow made: written as D is, but Java
     * lets Math.pow differ from the exact power's nearest double by an ulp, and HotSpot's x86 intrinsic does where C's
     * pow doesn't, so the spec holds the port to an ulp of it.
     */
    static String noise() throws Exception{
        Random r = new Random(61);

        Calls random = new Calls();
        List<Long> seeds = new ArrayList<>(Arrays.asList(0L, 1L, -1L, 100L, 42L, 0x5DEECE66DL, -0x5DEECE66DL,
            Long.MIN_VALUE, Long.MAX_VALUE, 0xffffffffffffL, 1L << 48, 123456789012345L));
        for(int i = 0; i < 4; i++) seeds.add(r.nextLong());
        for(long seed : seeds){
            Random j = new Random(seed);
            random.call("@seed", "J>F", 0f, seed);
            for(int i = 0; i < 12; i++){
                if(i % 3 == 2) random.call("nextLong", ">J", j.nextLong());
                else random.call("nextDouble", ">D", j.nextDouble());
            }
        }

        List<Double> ds = new ArrayList<>(Arrays.asList(0.0, -0.0, 0.5, 1.0, -1.0, 1.5, -1.5, 3.7, -3.7, 0.999999,
            100.25, -100.25, 255.9, 256.0, 257.3, -256.5, -257.5, -0.25, 1e6 + 0.3, -1e6 - 0.7, 1073741823.5, 1073741824.0,
            1073741824.5, -1073741824.0, -1073741824.5, 3e9 + 0.5, -3e9 - 0.5, 1e10 + 0.125, 1e17, -1e17, Double.NaN,
            Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY));
        for(int i = 0; i < 24; i++) ds.add(r.nextDouble() * (i < 12 ? 20.0 : 2000.0) - (i < 12 ? 10.0 : 1000.0));
        List<double[]> points = new ArrayList<>();
        for(int i = 0; i < ds.size(); i++) points.add(new double[]{ds.get(i), ds.get((i * 7 + 3) % ds.size()),
            ds.get((i * 13 + 5) % ds.size()), ds.get((i * 5 + 11) % ds.size())});
        // Two coordinates equal, where the simplex functions choose between two corners on a tie.
        double[][] ties = {{0.3, 0.3, 0.9, -0.2}, {1.25, 1.25, 0.5, 2}, {-2.7, 0.4, -2.7, 1.1}, {0.6, 0.2, 0.2, 0.6},
            {2.7, 2.7, 2.7, 2.7}, {-1.3, 0.4, 0.8, 0.8}, {0.45, -0.1, 0.45, 0.45}, {5.1, 3.3, 3.3, -4}, {0.7, 0.1, 0.4, 0.4},
            {0.2, 0.55, 0.55, 0.9}, {-0.4, -0.4, 0.35, 0.35}, {0.15, 0.8, 0.15, 0.6}};
        points.addAll(Arrays.asList(ties));
        for(int i = 0; i < 60; i++){
            double scale = i < 30 ? 8.0 : 300.0;
            points.add(new double[]{r.nextDouble() * scale * 2 - scale, r.nextDouble() * scale * 2 - scale,
                r.nextDouble() * scale * 2 - scale, r.nextDouble() * scale * 2 - scale});
        }
        List<Float> fs = new ArrayList<>();
        for(double[] p : points) fs.add((float)p[0]);

        Calls noise = new Calls();
        java.lang.reflect.Method raw3 = hidden(arc.util.noise.Noise.class, "rawNoise", double.class, double.class, double.class);
        boolean first = true;
        for(int seed : new int[]{100, 7, -3, 100}){
            if(!first){
                arc.util.noise.Noise.setSeed(seed);
                noise.call("@seed", "I>F", 0f, seed);
            }
            first = false;
            for(double[] p : points){
                noise.call("rawNoise", "D>D", arc.util.noise.Noise.rawNoise(p[0]), p[0]);
                noise.call("rawNoise", "DD>D", arc.util.noise.Noise.rawNoise(p[0], p[1]), p[0], p[1]);
                noise.call("rawNoise", "DDD>D", raw3.invoke(null, p[0], p[1], p[2]), p[0], p[1], p[2]);
            }
            float[][] scales = {{11f, 7f}, {0.3f, 2.5f}, {40f, -3f}};
            for(int i = 0; i < fs.size(); i++){
                // Java's starting tables get every point, the others a quarter of them.
                if(seed != 100 && i % 4 != 0) continue;
                float x = fs.get(i), y = fs.get((i * 7 + 3) % fs.size()), z = fs.get((i * 11 + 1) % fs.size());
                for(float[] s : scales){
                    noise.call("snoise", "FFFF>F", arc.util.noise.Noise.snoise(x, y, s[0], s[1]), x, y, s[0], s[1]);
                    noise.call("snoise", "FFFFF>E", arc.util.noise.Noise.snoise(x, y, s[0], s[1], 2f), x, y, s[0], s[1], 2f);
                    noise.call("snoise", "FFFFF>E", arc.util.noise.Noise.snoise(x, y, s[0], s[1], 1.7f), x, y, s[0], s[1], 1.7f);
                    noise.call("snoise3", "FFFFF>F", arc.util.noise.Noise.snoise3(x, y, z, s[0], s[1]), x, y, z, s[0], s[1]);
                    noise.call("nnoise", "FFFF>F", arc.util.noise.Noise.nnoise(x, y, s[0], s[1]), x, y, s[0], s[1]);
                    noise.call("noise", "FFFF>F", arc.util.noise.Noise.noise(x, y, s[0], s[1]), x, y, s[0], s[1]);
                    noise.call("noise", "FFFFF>F", arc.util.noise.Noise.noise(x, y, s[0], s[1], 3f), x, y, s[0], s[1], 3f);
                    noise.call("fnoise", "FFFF>F", arc.util.noise.Noise.fnoise(x, y, s[0], s[1]), x, y, s[0], s[1]);
                }
            }
        }

        Calls simplex = new Calls();
        java.lang.reflect.Method perm = hidden(arc.util.noise.Simplex.class, "perm", int.class, int.class);
        java.lang.reflect.Method fastfloor = hidden(arc.util.noise.Simplex.class, "fastfloor", double.class);
        java.lang.reflect.Method dot2 = hidden(arc.util.noise.Simplex.class, "dot", int[].class, double.class, double.class);
        java.lang.reflect.Method dot3 = hidden(arc.util.noise.Simplex.class, "dot", int[].class, double.class, double.class, double.class);
        java.lang.reflect.Method dot4 = hidden(arc.util.noise.Simplex.class, "dot", int[].class, double.class, double.class, double.class, double.class);
        int[] simplexSeeds = {0, 1, -1, 7, 12345, Integer.MAX_VALUE, Integer.MIN_VALUE, r.nextInt(), r.nextInt()};
        for(int seed : simplexSeeds){
            for(int x : new int[]{0, 1, -1, 255, 256, -256, 1000, Integer.MAX_VALUE, Integer.MIN_VALUE, r.nextInt()}){
                simplex.call("perm", "II>I", perm.invoke(null, seed, x), seed, x);
            }
        }
        for(double d : ds) simplex.call("fastfloor", "D>I", fastfloor.invoke(null, d), d);
        int[][] gs = {{1, -1, 0, 1}, {-1, 0, 1, -1}, {0, 1, -1, 0}};
        for(double[] p : points.subList(0, 20)){
            for(int[] g : gs){
                simplex.call("dot", "KDD>D", dot2.invoke(null, g, p[0], p[1]), g, p[0], p[1]);
                simplex.call("dot", "KDDD>D", dot3.invoke(null, g, p[0], p[1], p[2]), g, p[0], p[1], p[2]);
                simplex.call("dot", "KDDDD>D", dot4.invoke(null, g, p[0], p[1], p[2], p[3]), g, p[0], p[1], p[2], p[3]);
            }
        }
        for(int s = 0; s < simplexSeeds.length; s++){
            int seed = simplexSeeds[s];
            for(int i = 0; i < points.size(); i++){
                if((i + s) % 3 != 0 && s > 2) continue;
                double[] p = points.get(i);
                simplex.call("raw2d", "IDD>D", arc.util.noise.Simplex.raw2d(seed, p[0], p[1]), seed, p[0], p[1]);
                simplex.call("raw3d", "IDDD>D", arc.util.noise.Simplex.raw3d(seed, p[0], p[1], p[2]), seed, p[0], p[1], p[2]);
            }
        }
        for(double[] p : points) simplex.call("raw4d", "DDDD>D", arc.util.noise.Simplex.raw4d(p[0], p[1], p[2], p[3]), p[0], p[1], p[2], p[3]);
        double[][] octaves = {{1, 0.5, 1.0 / 20.0}, {3, 0.5, 0.01}, {3.5, 0.7, 1.0}, {5, 0.3, 0.123456}, {0, 0.5, 1}, {8, 1, 0.0025},
            {2, 0, 0.5}, {-1, 0.5, 1}, {4, 0.6, (double)(1f / 75f)}};
        for(int i = 0; i < points.size(); i += 2){
            double[] p = points.get(i);
            int seed = simplexSeeds[i % simplexSeeds.length];
            for(double[] o : octaves){
                simplex.call("noise2d", "IDDDDD>F", arc.util.noise.Simplex.noise2d(seed, o[0], o[1], o[2], p[0], p[1]), seed, o[0], o[1], o[2], p[0], p[1]);
                simplex.call("noise3d", "IDDDDDD>F", arc.util.noise.Simplex.noise3d(seed, o[0], o[1], o[2], p[0], p[1], p[2]), seed, o[0], o[1], o[2], p[0], p[1], p[2]);
                simplex.call("noise4d", "DDDDDDD>F", arc.util.noise.Simplex.noise4d(o[0], o[1], o[2], p[0], p[1], p[2], p[3]), o[0], o[1], o[2], p[0], p[1], p[2], p[3]);
            }
        }
        double[][] tiles = {{0, 0, 10, 10, 1}, {5, -3, 64, 32, 4}, {-2.5, 7, 100, 100, 0.5}, {0.1, 0.2, 3, 7, 13}};
        for(int i = 0; i < points.size(); i += 3){
            double[] p = points.get(i);
            for(double[] t : tiles){
                simplex.call("rawTiled", "DDDDDDD>D", arc.util.noise.Simplex.rawTiled(p[0], p[1], t[0], t[1], t[2], t[3], t[4]), p[0], p[1], t[0], t[1], t[2], t[3], t[4]);
            }
        }

        Calls ridged = new Calls();
        Class<?> rc = arc.util.noise.Ridged.class;
        java.lang.reflect.Method range = hidden(rc, "range", double.class);
        java.lang.reflect.Method grad2 = hidden(rc, "gradientNoise", double.class, double.class, int.class, int.class, int.class);
        java.lang.reflect.Method grad3 = hidden(rc, "gradientNoise3D", double.class, double.class, double.class, int.class, int.class, int.class, int.class);
        java.lang.reflect.Method lerp = hidden(rc, "lerp", double.class, double.class, double.class);
        java.lang.reflect.Method scurve3 = hidden(rc, "scurve3", double.class);
        java.lang.reflect.Method scurve5 = hidden(rc, "scurve5", double.class);
        for(double d : ds){
            ridged.call("range", "D>D", range.invoke(null, d), d);
            ridged.call("scurve3", "D>D", scurve3.invoke(null, d), d);
            ridged.call("scurve5", "D>D", scurve5.invoke(null, d), d);
        }
        int[] ints = {0, 1, -1, 7, 100000, -100000, 1 << 30, Integer.MAX_VALUE, Integer.MIN_VALUE, r.nextInt(), r.nextInt()};
        for(int i = 0; i < 40; i++){
            double[] p = points.get(i);
            int a = ints[i % ints.length], b = ints[(i * 3 + 1) % ints.length], s = ints[(i * 5 + 2) % ints.length];
            ridged.call("gradientNoise", "DDIII>D", grad2.invoke(null, p[0], p[1], a, b, s), p[0], p[1], a, b, s);
            ridged.call("gradientNoise3D", "DDDIIII>D", grad3.invoke(null, p[0], p[1], p[2], a, b, b ^ a, s), p[0], p[1], p[2], a, b, b ^ a, s);
            ridged.call("lerp", "DDD>D", lerp.invoke(null, p[0], p[1], p[2]), p[0], p[1], p[2]);
        }
        int[] ridgedSeeds = {0, 1, 12345, Integer.MAX_VALUE, -5, r.nextInt()};
        for(int i = 0; i < points.size(); i++){
            double[] p = points.get(i);
            int seed = ridgedSeeds[i % ridgedSeeds.length];
            double f = new double[]{1.0 / 40.0, 0.01, 1.0, 0.3}[i % 4];
            float ff = new float[]{1f / 40f, 0.01f, 1f, 0.3f}[i % 4];
            int oct = new int[]{1, 2, 3, 5, 0, 8}[i % 6];
            ridged.call("noise2d", "IDDD>F", arc.util.noise.Ridged.noise2d(seed, p[0], p[1], f), seed, p[0], p[1], f);
            ridged.call("noise2d", "IDDID>F", arc.util.noise.Ridged.noise2d(seed, p[0], p[1], oct, f), seed, p[0], p[1], oct, f);
            ridged.call("noise2d", "IDDIDD>F", arc.util.noise.Ridged.noise2d(seed, p[0], p[1], oct, 0.7, f), seed, p[0], p[1], oct, 0.7, f);
            ridged.call("noise3d", "IDDDF>F", arc.util.noise.Ridged.noise3d(seed, p[0], p[1], p[2], ff), seed, p[0], p[1], p[2], ff);
            ridged.call("noise3d", "IDDDIF>F", arc.util.noise.Ridged.noise3d(seed, p[0], p[1], p[2], oct, ff), seed, p[0], p[1], p[2], oct, ff);
        }

        return "{\"random\": " + random.out + ",\n\"noise\": " + noise.out + ",\n\"simplex\": " + simplex.out
            + ",\n\"ridged\": " + ridged.out + "}\n";
    }

    /**
     * Scaled's default methods on a Scaled whose fin() is the first argument: fout with and without a margin,
     * foutInterp and finInterp with an Interp named by its field (S), and the pow and slope ones.
     */
    static String scaled() throws Exception{
        Calls c = new Calls();
        List<Float> fins = new ArrayList<>(Arrays.asList(-0.5f, -0f, 0f, 1e-3f, 0.1f, 0.25f, 0.3f, 1f / 3f, 0.5f, 0.6f, 0.7f,
            0.75f, 0.8f, 0.9f, 0.95f, 0.99f, 1f, 1.25f, 2f, Float.NaN, Float.POSITIVE_INFINITY));
        Random r = new Random(67);
        for(int i = 0; i < 20; i++) fins.add(r.nextFloat());
        float[] margins = {0.1f, 0.2f, 0.25f, 0.3f, 0.5f, 1f, 0f, -0.1f, 0.05f, 2f / 3f};
        for(float f : fins){
            Scaled s = () -> f;
            c.call("fout", "F>F", s.fout(), f);
            for(float m : margins) c.call("fout", "FF>F", s.fout(m), f, m);
            for(String name : new String[]{"linear", "pow2", "smooth", "bounceOut", "swingIn"}){
                Interp in = (Interp)Interp.class.getField(name).get(null);
                c.call("foutInterp", "FS>F", s.fout(in), f, name);
                c.call("finInterp", "FS>F", s.fin(in), f, name);
            }
            c.call("finpow", "F>F", s.finpow(), f);
            c.call("foutpow", "F>F", s.foutpow(), f);
            c.call("finpowdown", "F>F", s.finpowdown(), f);
            c.call("foutpowdown", "F>F", s.foutpowdown(), f);
            c.call("fslope", "F>F", s.fslope(), f);
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    /** The bits of a float[] as a JSON array. */
    static String floatBitsJson(float[] values){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(float v : values) j.add(Long.toString(Float.floatToRawIntBits(v) & 0xffffffffL));
        return j.toString();
    }

    /**
     * Scripts of random operations on a WindowedMean of each window size, each step with its op, its arguments (a
     * float's bits or an int), its result (a float's bits, an int, a boolean, a float[]'s bits, null for none, or
     * "error" where Java threw) and the fields after it: values (bits), addedValues, lastValue, mean (bits) and dirty.
     * A script of window -1 only shows the constructor throwing, and the last script is fixed: lowest and highest
     * over NaN and both zeros.
     */
    static String windowedMean() throws Exception{
        Rand pick = new Rand(71);
        float[] extremes = {Float.NaN, Float.POSITIVE_INFINITY, Float.NEGATIVE_INFINITY, -0f, Float.MAX_VALUE, -Float.MAX_VALUE,
            Float.MIN_NORMAL, Float.MIN_VALUE, 1e-30f, 0.1f};
        int[] windows = {1, 2, 3, 5, 8, 0, 4};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        String negative;
        try{
            new WindowedMean(-1);
            negative = "null";
        }catch(RuntimeException e){
            negative = "\"error\"";
        }
        scripts.add("{\"window\": -1, \"steps\": [], \"new\": " + negative + "}");
        java.lang.reflect.Field meanField = WindowedMean.class.getDeclaredField("mean");
        java.lang.reflect.Field valuesField = WindowedMean.class.getDeclaredField("values");
        java.lang.reflect.Field dirtyField = WindowedMean.class.getDeclaredField("dirty");
        meanField.setAccessible(true);
        valuesField.setAccessible(true);
        dirtyField.setAccessible(true);
        // NaN and the zeros, where Java's Math.min and Math.max differ from Luau's math.min and math.max.
        float[][] fixed = {{0, Float.NaN}, {0, 1f}, {6, 0}, {7, 0}, {0, 0f}, {0, -0f}, {6, 0}, {7, 0}, {0, -0f}, {0, 0f}, {6, 0}};
        for(int script = 0; script < 15; script++){
            int window = script == 14 ? 2 : windows[script % windows.length];
            WindowedMean w = new WindowedMean(window);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < (script == 14 ? fixed.length : 70); step++){
                int choice;
                float v;
                int i;
                if(script == 14){
                    choice = (int)fixed[step][0];
                    v = fixed[step][1];
                    i = 0;
                }else{
                    boolean wild = script >= 7 && pick.random(0, 5) == 0;
                    v = wild ? extremes[pick.random(0, extremes.length - 1)] : (pick.random(0, 3) == 0 ? pick.random(-5, 5) : pick.random(-10f, 10f));
                    i = pick.random(-3, window + 3);
                    choice = pick.random(0, 19);
                    if(choice > 15 || (step < 12 && pick.random(0, 1) == 0)) choice = 0;
                }
                String op = "";
                String args = "[]";
                String result = "null";
                try{
                    switch(choice){
                        case 0: op = "add"; args = "[" + Calls.bits(v) + "]"; w.add(v); break;
                        case 1: op = "mean"; result = Calls.bits(w.mean()); break;
                        case 2: op = "rawMean"; result = Calls.bits(w.rawMean()); break;
                        case 3: op = "oldest"; result = Calls.bits(w.oldest()); break;
                        case 4: op = "latest"; result = Calls.bits(w.latest()); break;
                        case 5: op = "standardDeviation"; result = Calls.bits(w.standardDeviation()); break;
                        case 6: op = "lowest"; result = Calls.bits(w.lowest()); break;
                        case 7: op = "highest"; result = Calls.bits(w.highest()); break;
                        case 8: op = "getCount"; result = Integer.toString(w.getCount()); break;
                        case 9: op = "getWindowSize"; result = Integer.toString(w.getWindowSize()); break;
                        case 10: op = "getWindowValues"; result = floatBitsJson(w.getWindowValues()); break;
                        case 11: op = "get"; args = "[" + i + "]"; result = Calls.bits(w.get(i)); break;
                        case 12: op = "hasEnoughData"; result = Boolean.toString(w.hasEnoughData()); break;
                        case 13: op = "reset"; w.reset(); break;
                        case 14: op = "clear"; w.clear(); break;
                        default: op = "fill"; args = "[" + Calls.bits(v) + "]"; w.fill(v); break;
                    }
                }catch(RuntimeException e){
                    result = "\"error\"";
                }
                steps.add("{\"op\": \"" + op + "\", \"args\": " + args + ", \"result\": " + result + ", \"values\": "
                    + floatBitsJson((float[])valuesField.get(w)) + ", \"addedValues\": " + intField(w, WindowedMean.class, "addedValues")
                    + ", \"lastValue\": " + intField(w, WindowedMean.class, "lastValue") + ", \"mean\": " + Calls.bits(meanField.getFloat(w))
                    + ", \"dirty\": " + dirtyField.getBoolean(w) + "}");
            }
            scripts.add("{\"window\": " + window + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /** A Seq of Point2 as an int[] of x and y in turn. */
    static int[] flat(Seq<Point2> points){
        int[] out = new int[points.size * 2];
        for(int i = 0; i < points.size; i++){
            out[i * 2] = points.get(i).x;
            out[i * 2 + 1] = points.get(i).y;
        }
        return out;
    }

    /**
     * Bresenham2's lines between hand-picked and random endpoints, each point as x and y in turn: lineConsumer is the
     * static line (what its consumer was given), line and linePoints an instance's line of four ints and of two
     * Point2, lineNoDiagonal itself, and lineOnto the line of six arguments onto an output that already holds (7, 7).
     */
    static String bresenham2(){
        Calls c = new Calls();
        Bresenham2 bres = new Bresenham2();
        List<int[]> lines = new ArrayList<>(Arrays.asList(new int[]{0, 0, 0, 0}, new int[]{0, 0, 5, 0},
            new int[]{0, 0, 0, 5}, new int[]{0, 0, 5, 5}, new int[]{0, 0, -5, 3}, new int[]{3, -2, -4, -9},
            new int[]{0, 0, 7, 2}, new int[]{0, 0, 2, 7}, new int[]{1, 1, -6, 2}, new int[]{-3, 4, 9, -1},
            new int[]{Integer.MAX_VALUE - 2, 0, Integer.MAX_VALUE, 3}, new int[]{Integer.MIN_VALUE + 3, 5, Integer.MIN_VALUE, 1},
            new int[]{Integer.MAX_VALUE, Integer.MAX_VALUE, Integer.MAX_VALUE - 4, Integer.MAX_VALUE - 1}));
        Random r = new Random(73);
        for(int i = 0; i < 40; i++) lines.add(new int[]{r.nextInt(41) - 20, r.nextInt(41) - 20, r.nextInt(41) - 20, r.nextInt(41) - 20});
        for(int[] l : lines){
            Seq<Point2> got = new Seq<>();
            Bresenham2.line(l[0], l[1], l[2], l[3], (x, y) -> got.add(new Point2(x, y)));
            c.call("lineConsumer", "IIII>K", flat(got), l[0], l[1], l[2], l[3]);
            c.call("line", "IIII>K", flat(bres.line(l[0], l[1], l[2], l[3])), l[0], l[1], l[2], l[3]);
            c.call("linePoints", "QQ>K", flat(bres.line(new Point2(l[0], l[1]), new Point2(l[2], l[3]))), new Point2(l[0], l[1]), new Point2(l[2], l[3]));
            Seq<Point2> output = Seq.with(new Point2(7, 7));
            c.call("lineOnto", "IIII>K", flat(bres.line(l[0], l[1], l[2], l[3], Pools.get(Point2.class, Point2::new), output)), l[0], l[1], l[2], l[3]);
            c.call("lineNoDiagonal", "IIII>K", flat(bres.lineNoDiagonal(l[0], l[1], l[2], l[3], Pools.get(Point2.class, Point2::new), new Seq<>())), l[0], l[1], l[2], l[3]);
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    /** A Mat method: the receiver is recorded as it was before op ran on a copy of it. */
    static void onMat(Calls c, String fn, String sig, Mat m, Calls.Op<Mat> op, Object... rest){
        c.on(fn, sig, new Mat(m), new Mat(m), op, rest);
    }

    /**
     * Mat: every method on a set of matrices (the identity, a rotation with a translation, two singular ones, one with
     * NaN, an infinity and a negative zero, and random ones), with floats, Vec2s, Vec3s, an Affine2 and other Mats.
     */
    static String mat(){
        Calls c = new Calls();
        Rand r = new Rand(31);
        List<Mat> ms = new ArrayList<>(Arrays.asList(new Mat(),
            new Mat(new float[]{0.5f, -1.25f, 0f, 2f, 0.75f, 0f, 10f, -3.5f, 1f}),
            new Mat().setToRotation(30f).trn(5f, -2f),
            new Mat(new float[]{1f, 2f, 3f, 4f, 5f, 6f, 7f, 8f, 9f}),
            new Mat(new float[]{2f, 0f, 0f, 0f, 0f, 0f, 0f, 0f, 1f}),
            new Mat(new float[]{Float.NaN, 0f, -0f, 1f, Float.POSITIVE_INFINITY, 0f, -0f, 0f, 1f})));
        for(int i = 0; i < 4; i++){
            float[] v = new float[9];
            for(int k = 0; k < 9; k++) v[k] = r.random(-10f, 10f);
            ms.add(new Mat(v));
        }
        List<Mat> others = Arrays.asList(ms.get(0), ms.get(1), ms.get(2), ms.get(5), ms.get(6));
        float[] fs = {0f, 1f, -1f, 0.5f, 30f, 90f, -45f, 1e-6f, 1000f, 0.37f, -0f};
        float[] few = {0f, -1f, 0.5f, 30f, 1000f, -0f};
        List<Vec2> v2s = Arrays.asList(new Vec2(2f, 3f), new Vec2(-0.5f, 0.25f), new Vec2(0f, 0f));
        List<Vec3> v3s = Arrays.asList(new Vec3(0f, 0f, 1f), new Vec3(1f, 0f, 0f), new Vec3(0.6f, 0f, 0.8f),
            new Vec3(1f, 2f, 3f).nor(), new Vec3(2f, -1f, 0.5f));
        Affine2 affine = new Affine2().setToTrnRotScl(3f, -4f, 33f, 1.5f, 0.75f);

        c.call("M00", ">I", Mat.M00);
        c.call("M01", ">I", Mat.M01);
        c.call("M02", ">I", Mat.M02);
        c.call("M10", ">I", Mat.M10);
        c.call("M11", ">I", Mat.M11);
        c.call("M12", ">I", Mat.M12);
        c.call("M20", ">I", Mat.M20);
        c.call("M21", ">I", Mat.M21);
        c.call("M22", ">I", Mat.M22);
        c.call("new", ">M", new Mat());
        c.attempt("new", "A>M", () -> new Mat(new float[8]), (Object)new float[8]);
        for(Mat m : ms){
            float[] vals = m.val.clone();
            c.call("new", "A>M", new Mat(vals), (Object)vals);
            c.call("new", "M>M", new Mat(m), m);
            onMat(c, "idt", "M>M", m, Mat::idt);
            onMat(c, "toString", "M>S", m, Mat::toString);
            onMat(c, "det", "M>F", m, Mat::det);
            Mat inverse = new Mat(m);
            c.attempt("inv", "M>M", inverse::inv, new Mat(m));
            onMat(c, "getValues", "M>A", m, Mat::getValues);
            onMat(c, "getTranslation", "MV>V", m, x -> x.getTranslation(new Vec2(7f, 7f)), new Vec2(7f, 7f));
            onMat(c, "getScale", "MV>V", m, x -> x.getScale(new Vec2(7f, 7f)), new Vec2(7f, 7f));
            onMat(c, "getRotation", "M>F", m, Mat::getRotation);
            onMat(c, "getRotationRad", "M>F", m, Mat::getRotationRad);
            onMat(c, "transpose", "M>M", m, Mat::transpose);
            onMat(c, "set", "MX>M", m, x -> x.set(affine), affine);
            float[] longer = {9f, 8f, 7f, 6f, 5f, 4f, 3f, 2f, 1f, 0f};
            onMat(c, "set", "MA>M", m, x -> x.set(longer), (Object)longer);
            float[] shorter = {9f, 8f, 7f};
            c.attempt("set", "MA>M", () -> new Mat(m).set(shorter), new Mat(m), shorter);
            for(float f : few){
                onMat(c, "rotate", "MF>M", m, x -> x.rotate(f), f);
                onMat(c, "rotateRad", "MF>M", m, x -> x.rotateRad(f), f);
                onMat(c, "scl", "MF>M", m, x -> x.scl(f), f);
                onMat(c, "trn", "MFF>M", m, x -> x.trn(f, -f), f, -f);
                onMat(c, "translate", "MFF>M", m, x -> x.translate(f, 2f), f, 2f);
                onMat(c, "scale", "MFF>M", m, x -> x.scale(f, 0.5f), f, 0.5f);
            }
            for(Vec2 v : v2s){
                onMat(c, "trn", "MV>M", m, x -> x.trn(v), v);
                onMat(c, "translate", "MV>M", m, x -> x.translate(v), v);
                onMat(c, "scale", "MV>M", m, x -> x.scale(v), v);
                onMat(c, "scl", "MV>M", m, x -> x.scl(v), v);
            }
            for(Vec3 v : v3s){
                onMat(c, "trn", "MT>M", m, x -> x.trn(v), v);
                onMat(c, "scl", "MT>M", m, x -> x.scl(v), v);
            }
            for(Mat o : others){
                onMat(c, "mul", "MM>M", m, x -> x.mul(o), o);
                onMat(c, "mulLeft", "MM>M", m, x -> x.mulLeft(o), o);
                onMat(c, "set", "MM>M", m, x -> x.set(o), o);
            }
        }
        // The setters read the matrix only for what they leave, so one random receiver serves.
        Mat one = ms.get(6);
        for(float f : fs){
            onMat(c, "setToRotation", "MF>M", one, x -> x.setToRotation(f), f);
            onMat(c, "setToRotationRad", "MF>M", one, x -> x.setToRotationRad(f), f);
            onMat(c, "setToTranslation", "MFF>M", one, x -> x.setToTranslation(f, -f), f, -f);
            onMat(c, "setToScaling", "MFF>M", one, x -> x.setToScaling(f, 2f), f, 2f);
            onMat(c, "setOrtho", "MFFFF>M", one, x -> x.setOrtho(f, -f, 800f, f + 3f), f, -f, 800f, f + 3f);
            for(Vec3 v : v3s){
                onMat(c, "setToRotation", "MTF>M", one, x -> x.setToRotation(v, f), v, f);
                float cos = Mathf.cosDeg(f), sin = Mathf.sinDeg(f);
                onMat(c, "setToRotation", "MTFF>M", one, x -> x.setToRotation(v, cos, sin), v, cos, sin);
            }
        }
        for(Vec2 v : v2s){
            onMat(c, "setToTranslation", "MV>M", one, x -> x.setToTranslation(v), v);
            onMat(c, "setToScaling", "MV>M", one, x -> x.setToScaling(v), v);
        }
        // Random projections and rotations, whose float steps round where round numbers don't, and random matrices'
        // determinants and inverses.
        for(int i = 0; i < 16; i++){
            float x = r.random(-1000f, 1000f), y = r.random(-1000f, 1000f), w = r.random(1f, 2000f), h = r.random(1f, 2000f);
            onMat(c, "setOrtho", "MFFFF>M", one, m -> m.setOrtho(x, y, w, h), x, y, w, h);
            Vec3 axis = new Vec3(r.random(-1f, 1f), r.random(-1f, 1f), r.random(-1f, 1f)).nor();
            float degrees = r.random(-360f, 360f), cos = r.random(-1f, 1f), sin = r.random(-1f, 1f);
            onMat(c, "setToRotation", "MTF>M", one, m -> m.setToRotation(axis, degrees), axis, degrees);
            onMat(c, "setToRotation", "MTFF>M", one, m -> m.setToRotation(axis, cos, sin), axis, cos, sin);
        }
        for(int i = 0; i < 40; i++){
            float[] v = new float[9];
            for(int k = 0; k < 9; k++) v[k] = r.random(-10f, 10f);
            Mat m = new Mat(v);
            onMat(c, "det", "M>F", m, Mat::det);
            Mat inverse = new Mat(m);
            c.attempt("inv", "M>M", inverse::inv, new Mat(m));
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    static final String[] POLYGON_FLOATS = {"x", "y", "originX", "originY", "rotation", "scaleX", "scaleY"};

    static Object polygonField(Polygon p, String name){
        try{
            java.lang.reflect.Field f = Polygon.class.getDeclaredField(name);
            f.setAccessible(true);
            return f.get(p);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static void setPolygonField(Polygon p, String name, Object value){
        try{
            java.lang.reflect.Field f = Polygon.class.getDeclaredField(name);
            f.setAccessible(true);
            f.set(p, value);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    /**
     * A Polygon's private fields: {"local": its vertices, "world": its transformed vertices or null, then x, y,
     * originX, originY, rotation, scaleX and scaleY in bits, and dirty}. Its bounds are a cache every
     * getBoundingRectangle() overwrites, so they are left out.
     */
    static String polygonJson(Polygon p){
        float[] world = (float[])polygonField(p, "worldVertices");
        StringBuilder b = new StringBuilder("{\"local\": " + floatBitsJson((float[])polygonField(p, "localVertices"))
            + ", \"world\": " + (world == null ? "null" : floatBitsJson(world)));
        for(String name : POLYGON_FLOATS) b.append(", \"" + name + "\": " + Calls.bits((Float)polygonField(p, name)));
        return b.append(", \"dirty\": " + polygonField(p, "dirty") + "}").toString();
    }

    /** A copy of a Polygon, its arrays cloned. */
    static Polygon copyPolygon(Polygon p){
        Polygon copy = new Polygon();
        setPolygonField(copy, "localVertices", ((float[])polygonField(p, "localVertices")).clone());
        float[] world = (float[])polygonField(p, "worldVertices");
        setPolygonField(copy, "worldVertices", world == null ? null : world.clone());
        for(String name : POLYGON_FLOATS) setPolygonField(copy, name, polygonField(p, name));
        setPolygonField(copy, "dirty", polygonField(p, "dirty"));
        return copy;
    }

    /** A Polygon method: the receiver is recorded as it was before op ran on a copy of it. */
    static void onPolygon(Calls c, String fn, String sig, Polygon p, Calls.Op<Polygon> op, Object... rest){
        c.on(fn, sig, copyPolygon(p), copyPolygon(p), op, rest);
    }

    /**
     * Polygon: every method on a set of polygons (a triangle, a square, a concave one, a random one, each plain,
     * transformed and with its transformed vertices cached or dirty, an empty one and one with an odd count), with
     * floats, points inside, outside, on vertices and on edges, and float[]s. A void method's result is the polygon it
     * changed.
     */
    static String polygon(){
        Calls c = new Calls();
        Rand r = new Rand(43);
        List<float[]> shapes = new ArrayList<>(Arrays.asList(new float[]{0f, 0f, 4f, 0f, 0f, 3f},
            new float[]{0f, 0f, 1f, 0f, 1f, 1f, 0f, 1f}, new float[]{0f, 0f, 4f, 0f, 4f, 4f, 2f, 1f, 0f, 4f}));
        float[] random = new float[12];
        for(int i = 0; i < random.length; i++) random[i] = r.random(-10f, 10f);
        shapes.add(random);
        List<Polygon> ps = new ArrayList<>();
        for(float[] shape : shapes){
            ps.add(new Polygon(shape.clone()));
            Polygon moved = new Polygon(shape.clone());
            moved.setOrigin(0.5f, -0.25f);
            moved.setPosition(3.37f, -2f);
            moved.setRotation(33f);
            moved.setScale(1.5f, 0.75f);
            ps.add(moved);
            Polygon cached = new Polygon(shape.clone());
            cached.setPosition(-1f, 0.37f);
            cached.setRotation(-90f);
            cached.getTransformedVertices();
            ps.add(cached);
            Polygon scaled = new Polygon(shape.clone());
            scaled.scale(0.37f);
            ps.add(scaled);
        }
        // Dirty states whose transforms round: a scale on y alone, a negative rotation, inexact origins and positions,
        // and a scale with no rotation. Then a cache longer than the vertices set since, and a 0 and -0 on y.
        Polygon yOnly = new Polygon(random.clone());
        yOnly.setScale(1f, 0.37f);
        yOnly.setPosition(0.1f, 0.3f);
        ps.add(yOnly);
        Polygon negative = new Polygon(random.clone());
        negative.setRotation(-33.3f);
        negative.setPosition(0.1f, 0.3f);
        negative.setOrigin(0.37f, 0.1f);
        ps.add(negative);
        Polygon unrotated = new Polygon(random.clone());
        unrotated.setScale(0.37f, 1.37f);
        unrotated.setPosition(0.1f, 0.3f);
        unrotated.setOrigin(0.3f, 0.1f);
        ps.add(unrotated);
        Polygon shrunk = new Polygon(shapes.get(2).clone());
        shrunk.getTransformedVertices();
        shrunk.setVertices(shapes.get(1).clone());
        ps.add(shrunk);
        ps.add(new Polygon(new float[]{0f, 0f, 1f, 0f, 2f, -0f}));
        Polygon empty = new Polygon();
        Polygon odd = new Polygon(new float[]{0f, 0f, 4f, 0f, 0f, 3f, 1f});
        float[] fs = {0f, 1f, -1f, 0.37f, 90f, -45f, 1000f, -0f};

        c.call("new", ">G", new Polygon());
        c.attempt("new", "A>G", () -> new Polygon(new float[5]), (Object)new float[5]);
        for(float[] shape : shapes) c.call("new", "A>G", new Polygon(shape.clone()), (Object)shape.clone());
        onPolygon(c, "getTransformedVertices", "G>A", empty, Polygon::getTransformedVertices);
        onPolygon(c, "area", "G>F", empty, Polygon::area);
        onPolygon(c, "contains", "GFF>Z", empty, x -> x.contains(0f, 0f), 0f, 0f);
        c.attempt("getBoundingRectangle", "G>B", () -> copyPolygon(empty).getBoundingRectangle(), copyPolygon(empty));
        c.attempt("getTransformedVertices", "G>A", () -> copyPolygon(odd).getTransformedVertices(), copyPolygon(odd));
        float[] five = {1f, 2f, 3f, 4f, 5f};
        c.attempt("setVertices", "GA>G", () -> {
            Polygon x = copyPolygon(ps.get(0));
            x.setVertices(five);
            return x;
        }, copyPolygon(ps.get(0)), five);

        for(Polygon p : ps){
            onPolygon(c, "getVertices", "G>A", p, Polygon::getVertices);
            onPolygon(c, "getTransformedVertices", "G>A", p, Polygon::getTransformedVertices);
            onPolygon(c, "area", "G>F", p, Polygon::area);
            onPolygon(c, "getBoundingRectangle", "G>B", p, Polygon::getBoundingRectangle);
            onPolygon(c, "getX", "G>F", p, Polygon::getX);
            onPolygon(c, "getY", "G>F", p, Polygon::getY);
            onPolygon(c, "getOriginX", "G>F", p, Polygon::getOriginX);
            onPolygon(c, "getOriginY", "G>F", p, Polygon::getOriginY);
            onPolygon(c, "getRotation", "G>F", p, Polygon::getRotation);
            onPolygon(c, "getScaleX", "G>F", p, Polygon::getScaleX);
            onPolygon(c, "getScaleY", "G>F", p, Polygon::getScaleY);
            onPolygon(c, "dirty", "G>G", p, x -> {
                x.dirty();
                return x;
            });
            float[] other = {1f, 1f, 2f, 1f, 2f, 2f, 1f, 2f};
            onPolygon(c, "setVertices", "GA>G", p, x -> {
                x.setVertices(other);
                return x;
            }, (Object)other);
            for(float f : fs){
                onPolygon(c, "setOrigin", "GFF>G", p, x -> {
                    x.setOrigin(f, 0.1f);
                    return x;
                }, f, 0.1f);
                onPolygon(c, "setPosition", "GFF>G", p, x -> {
                    x.setPosition(0.37f, f);
                    return x;
                }, 0.37f, f);
                onPolygon(c, "translate", "GFF>G", p, x -> {
                    x.translate(f, 0.1f);
                    return x;
                }, f, 0.1f);
                onPolygon(c, "rotate", "GF>G", p, x -> {
                    x.rotate(f);
                    return x;
                }, f);
                onPolygon(c, "setRotation", "GF>G", p, x -> {
                    x.setRotation(f);
                    return x;
                }, f);
                onPolygon(c, "setScale", "GFF>G", p, x -> {
                    x.setScale(f, 0.37f);
                    return x;
                }, f, 0.37f);
                onPolygon(c, "scale", "GF>G", p, x -> {
                    x.scale(f);
                    return x;
                }, f);
            }
            // Points: each vertex, each edge's midpoint, and random points in and around the bounds.
            float[] v = copyPolygon(p).getTransformedVertices();
            Rect bounds = copyPolygon(p).getBoundingRectangle();
            List<Vec2> points = new ArrayList<>();
            for(int i = 0; i < v.length; i += 2){
                points.add(new Vec2(v[i], v[i + 1]));
                points.add(new Vec2((v[i] + v[(i + 2) % v.length]) / 2f, (v[i + 1] + v[(i + 3) % v.length]) / 2f));
            }
            for(int i = 0; i < 16; i++){
                points.add(new Vec2(bounds.x + r.random(-0.25f, 1.25f) * bounds.width, bounds.y + r.random(-0.25f, 1.25f) * bounds.height));
            }
            for(Vec2 point : points){
                onPolygon(c, "contains", "GFF>Z", p, x -> x.contains(point.x, point.y), point.x, point.y);
            }
            onPolygon(c, "contains", "GV>Z", p, x -> x.contains(points.get(points.size() - 1)), points.get(points.size() - 1));
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    static float[] mtvOf(Intersector.MinimumTranslationVector m){
        return new float[]{m.normal.x, m.normal.y, m.depth};
    }

    /**
     * Intersector: every static, with random points and degenerate ones (parallel and collinear lines, zero-length
     * segments, ends that touch), triangles, polygons (float[]s, a Seq of Vec2 and Polygons, both windings), rectangles
     * and circles. Where Java fills in an argument, a call under a name of the spec's records what it filled:
     * "intersectLinesPoint" and "intersectSegmentsPoint" the intersection (from (7, 7)), "nearestSegmentPoint" returns
     * its own, "intersectSegmentCircleDisplaceVector" the displacement (from (7, 7)), "intersectRectanglesRect" the
     * intersection Rect (from (7, 7, 7, 7)), "overlapConvexPolygonsMtv" the mtv's [normal.x, normal.y, depth] and
     * "intersectPolygonsOverlap" the overlap Polygon. The plain names pass null for those. Every argument is recorded
     * as it was before the call. det and detd are package-private, called by reflection.
     */
    static String intersector() throws Exception{
        Calls c = new Calls();
        Rand r = new Rand(47);
        java.lang.reflect.Method det = hidden(Intersector.class, "det", float.class, float.class, float.class, float.class);
        java.lang.reflect.Method detd = hidden(Intersector.class, "detd", double.class, double.class, double.class, double.class);

        // Four points at a time: the first two a line or segment, the last two another, or a point and a radius.
        List<Vec2[]> quads = new ArrayList<>(Arrays.asList(
            new Vec2[]{new Vec2(0f, 0f), new Vec2(4f, 4f), new Vec2(0f, 4f), new Vec2(4f, 0f)},
            new Vec2[]{new Vec2(0f, 0f), new Vec2(4f, 0f), new Vec2(0f, 1f), new Vec2(4f, 1f)},
            new Vec2[]{new Vec2(0f, 0f), new Vec2(4f, 0f), new Vec2(2f, 0f), new Vec2(6f, 0f)},
            new Vec2[]{new Vec2(0f, 0f), new Vec2(4f, 0f), new Vec2(4f, 0f), new Vec2(4f, 3f)},
            new Vec2[]{new Vec2(0f, 0f), new Vec2(4f, 0f), new Vec2(2f, -1f), new Vec2(2f, 0f)},
            new Vec2[]{new Vec2(1f, 1f), new Vec2(1f, 1f), new Vec2(0f, 0f), new Vec2(3f, 3f)},
            new Vec2[]{new Vec2(0f, 0f), new Vec2(1f, 2f), new Vec2(3f, -1f), new Vec2(-2f, 5f)},
            new Vec2[]{new Vec2(-0f, 0f), new Vec2(0f, -0f), new Vec2(0.1f, 0.3f), new Vec2(0.37f, -0.2f)},
            new Vec2[]{new Vec2(Float.NaN, 0f), new Vec2(1f, 1f), new Vec2(0f, 1f), new Vec2(1f, 0f)},
            new Vec2[]{new Vec2(2f, 0f), new Vec2(2f, 4f), new Vec2(0f, 0f), new Vec2(4f, 0f)},
            new Vec2[]{new Vec2(-0f, -0f), new Vec2(1f, 0f), new Vec2(0f, 1f), new Vec2(1f, 1f)}));
        for(int i = 0; i < 60; i++){
            quads.add(new Vec2[]{new Vec2(r.random(-10f, 10f), r.random(-10f, 10f)), new Vec2(r.random(-10f, 10f), r.random(-10f, 10f)),
                new Vec2(r.random(-10f, 10f), r.random(-10f, 10f)), new Vec2(r.random(-10f, 10f), r.random(-10f, 10f))});
        }
        // The third point at an end of the first segment, where nearestSegmentPoint's t is 0 or 1 exactly.
        for(int i = 0; i < 8; i++){
            Vec2 a = new Vec2(r.random(-10f, 10f), r.random(-10f, 10f)), b = new Vec2(r.random(-10f, 10f), r.random(-10f, 10f));
            quads.add(new Vec2[]{new Vec2(a), new Vec2(b), new Vec2(a), new Vec2(r.random(-10f, 10f), r.random(-10f, 10f))});
            quads.add(new Vec2[]{new Vec2(a), new Vec2(b), new Vec2(b), new Vec2(r.random(-10f, 10f), r.random(-10f, 10f))});
        }
        for(Vec2[] q : quads){
            Vec2 a = q[0], b = q[1], p = q[2], d = q[3];
            float[] f = {a.x, a.y, b.x, b.y, p.x, p.y, d.x, d.y};
            c.call("intersectLines", "VVVV>Z", Intersector.intersectLines(a, b, p, d, null), a, b, p, d);
            c.call("intersectLines", "FFFFFFFF>Z", Intersector.intersectLines(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], null),
                f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7]);
            Vec2 at = new Vec2(7f, 7f);
            Intersector.intersectLines(a, b, p, d, at);
            c.call("intersectLinesPoint", "VVVV>V", at, a, b, p, d);
            at = new Vec2(7f, 7f);
            Intersector.intersectLines(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], at);
            c.call("intersectLinesPoint", "FFFFFFFF>V", at, f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7]);
            c.call("intersectSegments", "VVVV>Z", Intersector.intersectSegments(a, b, p, d, null), a, b, p, d);
            c.call("intersectSegments", "FFFFFFFF>Z", Intersector.intersectSegments(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], null),
                f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7]);
            at = new Vec2(7f, 7f);
            Intersector.intersectSegments(a, b, p, d, at);
            c.call("intersectSegmentsPoint", "VVVV>V", at, a, b, p, d);
            at = new Vec2(7f, 7f);
            Intersector.intersectSegments(f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], at);
            c.call("intersectSegmentsPoint", "FFFFFFFF>V", at, f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7]);
            c.call("intersectRayRay", "VVVV>F", Intersector.intersectRayRay(a, b, p, d), a, b, p, d);
            c.call("pointLineSide", "VVV>I", Intersector.pointLineSide(a, b, p), a, b, p);
            c.call("pointLineSide", "FFFFFF>I", Intersector.pointLineSide(f[0], f[1], f[2], f[3], f[4], f[5]), f[0], f[1], f[2], f[3], f[4], f[5]);
            c.call("distanceLinePoint", "VVV>F", Intersector.distanceLinePoint(a, b, p), a, b, p);
            c.call("distanceLinePoint", "FFFFFF>F", Intersector.distanceLinePoint(f[0], f[1], f[2], f[3], f[4], f[5]), f[0], f[1], f[2], f[3], f[4], f[5]);
            c.call("distanceSegmentPoint", "VVV>F", Intersector.distanceSegmentPoint(a, b, p), a, b, p);
            c.call("distanceSegmentPoint", "FFFFFF>F", Intersector.distanceSegmentPoint(f[0], f[1], f[2], f[3], f[4], f[5]), f[0], f[1], f[2], f[3], f[4], f[5]);
            c.call("nearestSegmentPoint", "VVVV>V", Intersector.nearestSegmentPoint(a, b, p, new Vec2(7f, 7f)), a, b, p, new Vec2(7f, 7f));
            c.call("nearestSegmentPoint", "FFFFFFV>V", Intersector.nearestSegmentPoint(f[0], f[1], f[2], f[3], f[4], f[5], new Vec2(7f, 7f)),
                f[0], f[1], f[2], f[3], f[4], f[5], new Vec2(7f, 7f));
            float radius = Math.abs(d.x) + 0.37f;
            c.call("intersectSegmentCircle", "VVVF>Z", Intersector.intersectSegmentCircle(a, b, p, radius * radius), a, b, p, radius * radius);
            c.call("intersectSegmentCircleDisplace", "VVVFV>F", Intersector.intersectSegmentCircleDisplace(a, b, p, radius, new Vec2(7f, 7f)),
                a, b, p, radius, new Vec2(7f, 7f));
            Vec2 displacement = new Vec2(7f, 7f);
            Intersector.intersectSegmentCircleDisplace(a, b, p, radius, displacement);
            c.call("intersectSegmentCircleDisplaceVector", "VVVF>V", displacement, a, b, p, radius);
            c.call("isInTriangle", "VVVV>Z", Intersector.isInTriangle(d, a, b, p), d, a, b, p);
            c.call("isInTriangle", "FFFFFFFF>Z", Intersector.isInTriangle(f[6], f[7], f[0], f[1], f[2], f[3], f[4], f[5]),
                f[6], f[7], f[0], f[1], f[2], f[3], f[4], f[5]);
            Vec3 point = new Vec3(d.x, d.y, 0f), t1 = new Vec3(a.x, a.y, 0f), t2 = new Vec3(b.x, b.y, 0f), t3 = new Vec3(p.x, p.y, 0f);
            c.call("isInTriangle", "TTTT>Z", Intersector.isInTriangle(point, t1, t2, t3), point, t1, t2, t3);
            Vec3 lifted = new Vec3(d.x, d.y, r.random(-1f, 1f));
            c.call("isInTriangle", "TTTT>Z", Intersector.isInTriangle(lifted, t3, t1, t2), lifted, t3, t1, t2);
            float size = Math.abs(b.x) + 0.5f;
            c.call("isInsideHexagon", "FFFFF>Z", Intersector.isInsideHexagon(a.x, a.y, size, d.x, d.y), a.x, a.y, size, d.x, d.y);
            int sides = 3 + Math.abs((int)(b.y * 7)) % 6;
            c.call("isInRegularPolygon", "IFFFFFF>Z", Intersector.isInRegularPolygon(sides, a.x, a.y, size, p.x * 36f, d.x, d.y),
                sides, a.x, a.y, size, p.x * 36f, d.x, d.y);
            float w = Math.abs(d.x) + 0.1f, h = Math.abs(d.y) + 0.3f;
            c.call("intersectSegmentRectangleFast", "FFFFFFFF>Z", Intersector.intersectSegmentRectangleFast(a.x, a.y, b.x, b.y, p.x, p.y, w, h),
                a.x, a.y, b.x, b.y, p.x, p.y, w, h);
            c.call("intersectSegmentRectangle", "FFFFFFFF>Z", Intersector.intersectSegmentRectangle(a.x, a.y, b.x, b.y, p.x, p.y, w, h),
                a.x, a.y, b.x, b.y, p.x, p.y, w, h);
            Rect rect = new Rect(p.x, p.y, w, h);
            c.call("intersectSegmentRectangle", "FFFFB>Z", Intersector.intersectSegmentRectangle(a.x, a.y, b.x, b.y, rect), a.x, a.y, b.x, b.y, rect);
            c.call("intersectSegmentRectangle", "VVB>Z", Intersector.intersectSegmentRectangle(a, b, rect), a, b, rect);
            c.call("overlapsRect", "FFFFFFFF>Z", Intersector.overlapsRect(a.x, a.y, w, h, b.x, b.y, h, w), a.x, a.y, w, h, b.x, b.y, h, w);
            c.call("det", "FFFF>F", det.invoke(null, a.x, a.y, b.x, b.y), a.x, a.y, b.x, b.y);
            c.call("detd", "DDDD>D", detd.invoke(null, (double)a.x / 3, (double)a.y, (double)b.x, (double)b.y / 7),
                (double)a.x / 3, (double)a.y, (double)b.x, (double)b.y / 7);
            Rect other = new Rect(b.x, b.y, h, w);
            Circle circle = new Circle(a.x, a.y, w), circle2 = new Circle(d.x, d.y, h);
            c.call("overlaps", "BB>Z", Intersector.overlaps(rect, other), rect, other);
            c.call("overlaps", "CC>Z", Intersector.overlaps(circle, circle2), circle, circle2);
            c.call("overlaps", "CB>Z", Intersector.overlaps(circle, rect), circle, rect);
            c.call("overlaps", "CB>Z", Intersector.overlaps(circle2, other), circle2, other);
            c.call("intersectRectangles", "BBB>Z", Intersector.intersectRectangles(rect, other, new Rect(7f, 7f, 7f, 7f)), rect, other,
                new Rect(7f, 7f, 7f, 7f));
            Rect overlap = new Rect(7f, 7f, 7f, 7f);
            Intersector.intersectRectangles(rect, other, overlap);
            c.call("intersectRectanglesRect", "BB>B", overlap, rect, other);
        }

        intersectorBounds(c, r, quads);

        // Polygons: both windings of a triangle and a square, a regular hexagon, a concave one and random convex ones
        // (jittered regular polygons), as float[]s and as Polygons, plain and moved.
        List<float[]> shapes = new ArrayList<>(Arrays.asList(new float[]{0f, 0f, 0f, 3f, 4f, 0f}, new float[]{0f, 0f, 4f, 0f, 0f, 3f},
            new float[]{0f, 0f, 0f, 2f, 2f, 2f, 2f, 0f}, new float[]{0f, 0f, 2f, 0f, 2f, 2f, 0f, 2f},
            new float[]{1f, 0f, 3f, 0f, 4f, 1.7320508f, 3f, 3.4641016f, 1f, 3.4641016f, 0f, 1.7320508f},
            new float[]{0f, 0f, 0f, 4f, 2f, 1f, 4f, 4f, 4f, 0f}));
        for(int i = 0; i < 6; i++){
            int n = 3 + i % 4;
            float cx = r.random(-2f, 4f), cy = r.random(-2f, 4f), radius = r.random(1f, 4f);
            float[] v = new float[n * 2];
            for(int k = 0; k < n; k++){
                float angle = -(k * 360f / n + r.random(-10f, 10f));
                v[k * 2] = cx + Mathf.cosDeg(angle) * radius;
                v[k * 2 + 1] = cy + Mathf.sinDeg(angle) * radius;
            }
            shapes.add(v);
        }
        List<Polygon> polys = new ArrayList<>();
        for(float[] shape : shapes){
            polys.add(new Polygon(shape.clone()));
            Polygon moved = new Polygon(shape.clone());
            moved.setPosition(0.37f, -0.5f);
            moved.setRotation(20f);
            polys.add(moved);
        }
        List<Vec2> probes = new ArrayList<>(Arrays.asList(new Vec2(1f, 1f), new Vec2(0f, 0f), new Vec2(2f, 0f), new Vec2(-1f, -1f),
            new Vec2(1f, 0.5f), new Vec2(3.9f, 0.1f)));
        for(int i = 0; i < 10; i++) probes.add(new Vec2(r.random(-3f, 6f), r.random(-3f, 6f)));

        for(float[] shape : shapes){
            // Points on each edge (a vertex, the midpoint and a third of the way), and their float neighbours in x.
            Vec2[] corners = new Vec2[shape.length / 2];
            for(int k = 0; k < corners.length; k++) corners[k] = new Vec2(shape[k * 2], shape[k * 2 + 1]);
            Seq<Vec2> cornerSeq = new Seq<>(corners);
            for(int k = 0; k < shape.length; k += 2){
                float x1 = shape[k], y1 = shape[k + 1], x2 = shape[(k + 2) % shape.length], y2 = shape[(k + 3) % shape.length];
                float[][] on = {{x1, y1}, {(x1 + x2) / 2f, (y1 + y2) / 2f}, {x1 + (x2 - x1) * 0.3f, y1 + (y2 - y1) * 0.3f}};
                for(float[] pt : on){
                    for(float x : near(pt[0])){
                        c.call("isInPolygon", "AIIFF>Z", Intersector.isInPolygon(shape, 0, shape.length, x, pt[1]), shape, 0, shape.length, x, pt[1]);
                        Vec2 q = new Vec2(x, pt[1]);
                        c.call("isInPolygon", "WV>Z", Intersector.isInPolygon(cornerSeq, q), corners, q);
                    }
                }
            }
            for(Vec2 q : probes){
                c.call("isInPolygon", "AIIFF>Z", Intersector.isInPolygon(shape, 0, shape.length, q.x, q.y), shape, 0, shape.length, q.x, q.y);
            }
            float[] padded = new float[shape.length + 4];
            padded[0] = 99f;
            padded[1] = -99f;
            System.arraycopy(shape, 0, padded, 2, shape.length);
            c.call("isInPolygon", "AIIFF>Z", Intersector.isInPolygon(padded, 2, shape.length, 1f, 1f), padded, 2, shape.length, 1f, 1f);
            Vec2[] vertices = new Vec2[shape.length / 2];
            for(int k = 0; k < vertices.length; k++) vertices[k] = new Vec2(shape[k * 2], shape[k * 2 + 1]);
            Seq<Vec2> seq = new Seq<>(vertices);
            for(Vec2 q : probes){
                c.call("isInPolygon", "WV>Z", Intersector.isInPolygon(seq, q), vertices, q);
            }
            for(float[] clip : shapes){
                c.call("intersectPolygons", "AA>Z", Intersector.intersectPolygons(shape.clone(), clip.clone()), shape, clip);
                MinimumTranslationVector mtv = new MinimumTranslationVector();
                c.call("overlapConvexPolygons", "AA>Z", Intersector.overlapConvexPolygons(shape.clone(), clip.clone(), null), shape, clip);
                Intersector.overlapConvexPolygons(shape.clone(), clip.clone(), mtv);
                c.call("overlapConvexPolygonsMtv", "AA>A", mtvOf(mtv), shape, clip);
            }
            c.call("overlapConvexPolygons", "AIIAII>Z", Intersector.overlapConvexPolygons(padded, 2, shape.length, shapes.get(3), 0, 8, null),
                padded, 2, shape.length, shapes.get(3), 0, 8);
            MinimumTranslationVector mtv = new MinimumTranslationVector();
            Intersector.overlapConvexPolygons(shapes.get(3), 0, 8, padded, 2, shape.length, mtv);
            c.call("overlapConvexPolygonsMtv", "AIIAII>A", mtvOf(mtv), shapes.get(3), 0, 8, padded, 2, shape.length);
            mtv = new MinimumTranslationVector();
            Intersector.overlapConvexPolygons(padded, 2, shape.length, shapes.get(3), 0, 8, mtv);
            c.call("overlapConvexPolygonsMtv", "AIIAII>A", mtvOf(mtv), padded, 2, shape.length, shapes.get(3), 0, 8);
        }
        c.call("intersectPolygons", "AA>Z", Intersector.intersectPolygons(new float[0], shapes.get(0).clone()), new float[0], shapes.get(0));
        c.call("intersectPolygons", "AA>Z", Intersector.intersectPolygons(shapes.get(0).clone(), new float[0]), shapes.get(0), new float[0]);
        c.attempt("isInPolygon", "WV>Z", () -> Intersector.isInPolygon(new Seq<>(), new Vec2()), new Vec2[0], new Vec2());

        Polygon square = new Polygon(new float[]{0f, 0f, 1f, 0f, 1f, 1f, 0f, 1f});
        Polygon triangle = new Polygon(new float[]{5f, 5f, 6f, 5f, 5f, 6f});
        // Every polygon against a sample of the others: both windings of the triangle and the square, the concave one,
        // and moved and random ones.
        List<Polygon> against = Arrays.asList(polys.get(0), polys.get(2), polys.get(5), polys.get(6), polys.get(10), polys.get(15),
            polys.get(19));
        for(Polygon p1 : polys){
            for(Polygon p2 : against){
                c.call("intersectPolygons", "GG>Z", Intersector.intersectPolygons(copyPolygon(p1), copyPolygon(p2), null), p1, p2);
                for(Polygon into : new Polygon[]{square, triangle}){
                    c.call("intersectPolygons", "GGG>Z", Intersector.intersectPolygons(copyPolygon(p1), copyPolygon(p2), copyPolygon(into)),
                        p1, p2, into);
                    Polygon overlap = copyPolygon(into);
                    Intersector.intersectPolygons(copyPolygon(p1), copyPolygon(p2), overlap);
                    c.call("intersectPolygonsOverlap", "GGG>G", overlap, p1, p2, into);
                }
                c.call("overlapConvexPolygons", "GG>Z", Intersector.overlapConvexPolygons(copyPolygon(p1), copyPolygon(p2)), p1, p2);
                MinimumTranslationVector mtv = new MinimumTranslationVector();
                Intersector.overlapConvexPolygons(copyPolygon(p1), copyPolygon(p2), mtv);
                c.call("overlapConvexPolygonsMtv", "GG>A", mtvOf(mtv), p1, p2);
            }
            for(Vec2[] q : quads.subList(0, 20)){
                c.call("intersectLinePolygon", "VVG>Z", Intersector.intersectLinePolygon(q[0], q[1], copyPolygon(p1)), q[0], q[1], p1);
                c.call("intersectSegmentPolygon", "VVG>Z", Intersector.intersectSegmentPolygon(q[0], q[1], copyPolygon(p1)), q[0], q[1], p1);
            }
        }
        c.call("intersectPolygons", "GG>Z", Intersector.intersectPolygons(new Polygon(), copyPolygon(square), null), new Polygon(), square);
        c.attempt("intersectLinePolygon", "VVG>Z", () -> Intersector.intersectLinePolygon(new Vec2(), new Vec2(1f, 1f), new Polygon()),
            new Vec2(), new Vec2(1f, 1f), new Polygon());
        c.attempt("intersectSegmentPolygon", "VVG>Z", () -> Intersector.intersectSegmentPolygon(new Vec2(), new Vec2(1f, 1f), new Polygon()),
            new Vec2(), new Vec2(1f, 1f), new Polygon());
        return "{\"calls\": " + c.out + "}\n";
    }

    /** A float and its neighbours: the float below it, it, and the float above it. */
    static float[] near(float v){
        return new float[]{Math.nextDown(v), v, Math.nextUp(v)};
    }

    /**
     * Intersector at its boundaries, where a strict comparison or a rounding step decides: points on a triangle's
     * edges and a hexagon's or a regular polygon's sides with their float neighbours, a circle exactly at a segment's
     * squared distance (read back from Intersector's own tmp2) and exactly at its displacement distance, a circle
     * touching a rectangle's corner, touching rectangles, -0 rectangles, and segments that end on a rectangle's side.
     */
    static void intersectorBounds(Calls c, Rand r, List<Vec2[]> quads) throws Exception{
        java.lang.reflect.Field tmp2 = Intersector.class.getDeclaredField("tmp2");
        tmp2.setAccessible(true);
        for(Vec2[] q : quads){
            Vec2 a = q[0], b = q[1], p = q[2];
            Intersector.intersectSegmentCircle(a, b, p, 0f);
            Vec3 nearest = (Vec3)tmp2.get(null);
            float x = p.x - nearest.x, y = p.y - nearest.y, dist2 = x * x + y * y;
            for(float sq : new float[]{dist2, Math.nextDown(dist2)}){
                c.call("intersectSegmentCircle", "VVVF>Z", Intersector.intersectSegmentCircle(a, b, p, sq), a, b, p, sq);
            }
            float d = Intersector.intersectSegmentCircleDisplace(a, b, p, Float.POSITIVE_INFINITY, new Vec2());
            if(d != Float.POSITIVE_INFINITY){
                for(float radius : new float[]{d, Math.nextUp(d)}){
                    c.call("intersectSegmentCircleDisplace", "VVVFV>F", Intersector.intersectSegmentCircleDisplace(a, b, p, radius, new Vec2(7f, 7f)),
                        a, b, p, radius, new Vec2(7f, 7f));
                }
            }
        }

        // Segments whose end is the circle's center with the projection u exactly the length l, where Java takes the
        // end itself and start + direction * u would miss it: a circle of radius 0 there touches the segment.
        int found = 0;
        for(int i = 0; i < 100000 && found < 6; i++){
            Vec2 a = new Vec2(r.random(-10f, 10f), r.random(-10f, 10f)), b = new Vec2(r.random(-10f, 10f), r.random(-10f, 10f));
            Vec3 dir = new Vec3(b.x - a.x, b.y - a.y, 0f);
            float l = dir.len();
            dir.nor();
            float u = new Vec3(b.x - a.x, b.y - a.y, 0f).dot(dir);
            if(u == l && (dir.x * u + a.x != b.x || dir.y * u + a.y != b.y)){
                found++;
                c.call("intersectSegmentCircle", "VVVF>Z", Intersector.intersectSegmentCircle(a, b, b, 0f), a, b, b, 0f);
            }
        }
        if(found < 6) throw new IllegalStateException("only " + found + " segments with u == l");

        for(int i = 0; i < 12; i++){
            Vec2 a = new Vec2(r.random(-10f, 10f), r.random(-10f, 10f)), b = new Vec2(r.random(-10f, 10f), r.random(-10f, 10f)),
                p = new Vec2(r.random(-10f, 10f), r.random(-10f, 10f));
            Vec2[][] edges = {{a, b}, {b, p}, {p, a}};
            for(Vec2[] edge : edges){
                for(float t : new float[]{0f, 0.5f, r.random(1f)}){
                    Vec2 on = new Vec2(edge[0]).lerp(edge[1], t);
                    for(float x : near(on.x)){
                        Vec2 at = new Vec2(x, on.y);
                        c.call("isInTriangle", "VVVV>Z", Intersector.isInTriangle(at, a, b, p), at, a, b, p);
                        c.call("isInTriangle", "FFFFFFFF>Z", Intersector.isInTriangle(x, on.y, a.x, a.y, b.x, b.y, p.x, p.y),
                            x, on.y, a.x, a.y, b.x, b.y, p.x, p.y);
                    }
                }
            }
        }

        float side = 0.25f * Mathf.sqrt3;
        for(float size : new float[]{1f, 0.7f, 3f}){
            float cx = r.random(-5f, 5f), cy = r.random(-5f, 5f);
            for(int k = 0; k <= 6; k++){
                float dy = side * k / 6f, dx = 0.5f - 0.25f * dy / side;
                float[][] on = {{cx + size * dx, cy + size * dy}, {cx - size * dx, cy - size * dy}, {cx + size * 0.25f * k / 6f, cy + size * side}};
                for(float[] pt : on){
                    for(float x : near(pt[0])){
                        for(float y : near(pt[1])){
                            c.call("isInsideHexagon", "FFFFF>Z", Intersector.isInsideHexagon(cx, cy, size, x, y), cx, cy, size, x, y);
                        }
                    }
                }
            }
        }

        for(int sides = 3; sides <= 8; sides++){
            float cx = r.random(-5f, 5f), cy = r.random(-5f, 5f), radius = r.random(1f, 4f), rotation = r.random(360f);
            for(int i = 0; i < sides; i++){
                Vec2 v = new Vec2().trns(i * 360f / sides + rotation, radius), w = new Vec2().trns((i + 1) * 360f / sides + rotation, radius);
                float vx = cx + v.x, vy = cy + v.y, wx = cx + w.x, wy = cy + w.y;
                float[][] on = {{vx, vy}, {(vx + wx) / 2f, (vy + wy) / 2f}};
                for(float[] pt : on){
                    for(float x : near(pt[0])){
                        c.call("isInRegularPolygon", "IFFFFFF>Z", Intersector.isInRegularPolygon(sides, cx, cy, radius, rotation, x, pt[1]),
                            sides, cx, cy, radius, rotation, x, pt[1]);
                    }
                }
            }
        }

        Rect unit = new Rect(1f, -1f, 2f, 2f);
        c.call("overlaps", "CB>Z", Intersector.overlaps(new Circle(0f, 0f, 1f), unit), new Circle(0f, 0f, 1f), unit);
        c.call("overlaps", "CB>Z", Intersector.overlaps(new Circle(4f, 0f, 1f), unit), new Circle(4f, 0f, 1f), unit);
        for(int i = 0; i < 20; i++){
            Rect rect = new Rect(r.random(-5f, 5f), r.random(-5f, 5f), r.random(0.1f, 3f), r.random(0.1f, 3f));
            float cx = rect.x - r.random(0.01f, 2f), cy = rect.y - r.random(0.01f, 2f);
            float dx = rect.x - cx, dy = rect.y - cy;
            float radius = (float)Math.sqrt(dx * dx + dy * dy);
            for(float rad : near(radius)){
                Circle circle = new Circle(cx, cy, rad);
                c.call("overlaps", "CB>Z", Intersector.overlaps(circle, rect), circle, rect);
            }
        }

        float[][] touching = {{0f, 0f, 1f, 1f, 1f, 0f, 1f, 1f}, {1f, 0f, 1f, 1f, 0f, 0f, 1f, 1f}, {0f, 0f, 1f, 1f, 0f, 1f, 1f, 1f},
            {0f, 1f, 1f, 1f, 0f, 0f, 1f, 1f}};
        for(float[] t : touching){
            c.call("overlapsRect", "FFFFFFFF>Z", Intersector.overlapsRect(t[0], t[1], t[2], t[3], t[4], t[5], t[6], t[7]),
                t[0], t[1], t[2], t[3], t[4], t[5], t[6], t[7]);
        }
        Rect negative = new Rect(-0f, -0f, 2f, 2f), positive = new Rect(0f, 0f, 1f, 1f);
        for(Rect[] pair : new Rect[][]{{negative, positive}, {positive, negative}}){
            c.call("intersectRectangles", "BBB>Z", Intersector.intersectRectangles(pair[0], pair[1], new Rect(7f, 7f, 7f, 7f)), pair[0], pair[1],
                new Rect(7f, 7f, 7f, 7f));
            Rect overlap = new Rect(7f, 7f, 7f, 7f);
            Intersector.intersectRectangles(pair[0], pair[1], overlap);
            c.call("intersectRectanglesRect", "BB>B", overlap, pair[0], pair[1]);
        }

        List<float[]> segments = new ArrayList<>(Arrays.asList(new float[]{2f, 1f, 3f, 1f, 0f, 0f, 2f, 2f},
            new float[]{-1f, 1f, 0f, 1f, 0f, 0f, 2f, 2f}, new float[]{1f, 3f, 1f, 2f, 0f, 0f, 2f, 2f}, new float[]{1f, -1f, 1f, 0f, 0f, 0f, 2f, 2f}));
        for(int i = 0; i < 16; i++){
            float rx = r.random(-5f, 5f), ry = r.random(-5f, 5f), rw = r.random(0.1f, 3f), rh = r.random(0.1f, 3f);
            float ex = i % 2 == 0 ? rx : rx + rw, ey = ry + rh * r.random(1f);
            segments.add(new float[]{rx + r.random(-6f, 6f), ry + r.random(-6f, 6f), ex, ey, rx, ry, rw, rh});
        }
        for(float[] s : segments){
            c.call("intersectSegmentRectangleFast", "FFFFFFFF>Z", Intersector.intersectSegmentRectangleFast(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7]),
                s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7]);
            c.call("intersectSegmentRectangle", "FFFFFFFF>Z", Intersector.intersectSegmentRectangle(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7]),
                s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7]);
        }
    }

    static Vec2[] copies(Vec2[] points){
        Vec2[] out = new Vec2[points.length];
        for(int i = 0; i < points.length; i++) out[i] = new Vec2(points[i]);
        return out;
    }

    static Vec3[] copies(Vec3[] points){
        Vec3[] out = new Vec3[points.length];
        for(int i = 0; i < points.length; i++) out[i] = new Vec3(points[i]);
        return out;
    }

    /**
     * Bezier: the static curves and derivatives with Vec2s and Vec3s, and a curve of 2, 3 or 4 random points, made from
     * its points (W or U), for valueAt, derivativeAt, approximate, locate and approxLength, at t in and out of 0..1 and at
     * NaN. new with 1 or 5 points throws. Each out vector starts at 7s, as does each tmp; "linearTmp" and the like
     * record the tmp a static left behind.
     */
    static String bezier(){
        Calls c = new Calls();
        Rand r = new Rand(59);
        float[] ts = {0f, 1f, 0.5f, 0.25f, -0.5f, 1.5f, Float.NaN, 0.37f, 0.9f};
        for(int round = 0; round < 12; round++){
            Vec2[] p = new Vec2[4];
            Vec3[] q = new Vec3[4];
            for(int i = 0; i < 4; i++){
                p[i] = new Vec2(r.random(-10f, 10f), r.random(-10f, 10f));
                q[i] = new Vec3(r.random(-10f, 10f), r.random(-10f, 10f), r.random(-10f, 10f));
            }
            if(round == 0){
                p[3].set(p[0]);
                q[3].set(q[0]);
            }
            float[] rounds = round < 2 ? ts : new float[]{r.random(-0.2f, 1.2f), r.random(1f), r.random(1f)};
            for(float t : rounds){
                Vec2 tmp = new Vec2(7f, 7f);
                c.call("linear", "VFVVV>V", Bezier.linear(new Vec2(7f, 7f), t, p[0], p[1], tmp), new Vec2(7f, 7f), t, p[0], p[1], new Vec2(7f, 7f));
                c.call("linearTmp", "FVV>V", tmp, t, p[0], p[1]);
                c.call("linearDerivative", "VFVVV>V", Bezier.linearDerivative(new Vec2(7f, 7f), t, p[0], p[1], new Vec2(7f, 7f)),
                    new Vec2(7f, 7f), t, p[0], p[1], new Vec2(7f, 7f));
                tmp = new Vec2(7f, 7f);
                c.call("quadratic", "VFVVVV>V", Bezier.quadratic(new Vec2(7f, 7f), t, p[0], p[1], p[2], tmp), new Vec2(7f, 7f), t, p[0], p[1], p[2],
                    new Vec2(7f, 7f));
                c.call("quadraticTmp", "FVVV>V", tmp, t, p[0], p[1], p[2]);
                tmp = new Vec2(7f, 7f);
                c.call("quadraticDerivative", "VFVVVV>V", Bezier.quadraticDerivative(new Vec2(7f, 7f), t, p[0], p[1], p[2], tmp), new Vec2(7f, 7f), t,
                    p[0], p[1], p[2], new Vec2(7f, 7f));
                c.call("quadraticDerivativeTmp", "FVVV>V", tmp, t, p[0], p[1], p[2]);
                tmp = new Vec2(7f, 7f);
                c.call("cubic", "VFVVVVV>V", Bezier.cubic(new Vec2(7f, 7f), t, p[0], p[1], p[2], p[3], tmp), new Vec2(7f, 7f), t, p[0], p[1], p[2], p[3],
                    new Vec2(7f, 7f));
                c.call("cubicTmp", "FVVVV>V", tmp, t, p[0], p[1], p[2], p[3]);
                tmp = new Vec2(7f, 7f);
                c.call("cubicDerivative", "VFVVVVV>V", Bezier.cubicDerivative(new Vec2(7f, 7f), t, p[0], p[1], p[2], p[3], tmp), new Vec2(7f, 7f), t,
                    p[0], p[1], p[2], p[3], new Vec2(7f, 7f));
                c.call("cubicDerivativeTmp", "FVVVV>V", tmp, t, p[0], p[1], p[2], p[3]);
                c.call("cubic", "TFTTTTT>T", Bezier.cubic(new Vec3(7f, 7f, 7f), t, q[0], q[1], q[2], q[3], new Vec3(7f, 7f, 7f)), new Vec3(7f, 7f, 7f),
                    t, q[0], q[1], q[2], q[3], new Vec3(7f, 7f, 7f));
                c.call("quadraticDerivative", "TFTTTT>T", Bezier.quadraticDerivative(new Vec3(7f, 7f, 7f), t, q[0], q[1], q[2], new Vec3(7f, 7f, 7f)),
                    new Vec3(7f, 7f, 7f), t, q[0], q[1], q[2], new Vec3(7f, 7f, 7f));
                for(int n = 2; n <= 4; n++){
                    Vec2[] points = Arrays.copyOf(p, n);
                    Vec3[] points3 = Arrays.copyOf(q, n);
                    c.call("valueAt", "WVF>V", new Bezier<>(copies(points)).valueAt(new Vec2(7f, 7f), t), points, new Vec2(7f, 7f), t);
                    c.call("derivativeAt", "WVF>V", new Bezier<>(copies(points)).derivativeAt(new Vec2(7f, 7f), t), points, new Vec2(7f, 7f), t);
                    c.call("valueAt", "UTF>T", new Bezier<>(copies(points3)).valueAt(new Vec3(7f, 7f, 7f), t), points3, new Vec3(7f, 7f, 7f), t);
                    c.call("derivativeAt", "UTF>T", new Bezier<>(copies(points3)).derivativeAt(new Vec3(7f, 7f, 7f), t), points3, new Vec3(7f, 7f, 7f), t);
                }
            }
            for(int n = 2; n <= 4; n++){
                Vec2[] points = Arrays.copyOf(p, n);
                Vec3[] points3 = Arrays.copyOf(q, n);
                Vec2 v = new Vec2(r.random(-10f, 10f), r.random(-10f, 10f));
                Vec3 v3 = new Vec3(r.random(-10f, 10f), r.random(-10f, 10f), r.random(-10f, 10f));
                for(Vec2 at : new Vec2[]{v, new Vec2(p[0]), new Vec2(p[n - 1])}){
                    c.call("approximate", "WV>F", new Bezier<>(copies(points)).approximate(at), points, at);
                    c.call("locate", "WV>F", new Bezier<>(copies(points)).locate(at), points, at);
                }
                c.call("approximate", "UT>F", new Bezier<>(copies(points3)).approximate(v3), points3, v3);
                for(int samples : new int[]{0, 1, 2, 3, 10, 37}){
                    c.call("approxLength", "WI>F", new Bezier<>(copies(points)).approxLength(samples), points, samples);
                    c.call("approxLength", "UI>F", new Bezier<>(copies(points3)).approxLength(samples), points3, samples);
                }
            }
        }
        Vec2[] one = {new Vec2(1f, 2f)}, five = {new Vec2(), new Vec2(), new Vec2(), new Vec2(), new Vec2()};
        c.attempt("new", "W>Z", () -> new Bezier<>(one) != null, (Object)one);
        c.attempt("new", "W>Z", () -> new Bezier<>(five) != null, (Object)five);
        c.attempt("new", "W>Z", () -> new Bezier<>(Arrays.copyOf(five, 4)) != null, (Object)Arrays.copyOf(five, 4));
        return "{\"calls\": " + c.out + "}\n";
    }

    /** A QuadTree object: its hitbox is the box it holds, which a step can move. */
    static final class Box implements QuadTree.QuadTreeObject{
        final int id;
        float x, y, w, h;

        Box(int id, float[] box){
            this.id = id;
            set(box);
        }

        void set(float[] box){
            x = box[0];
            y = box[1];
            w = box[2];
            h = box[3];
        }

        @Override
        public void hitbox(Rect out){
            out.set(x, y, w, h);
        }
    }

    static String floatBits(float... values){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(float f : values) j.add(Calls.bits(f));
        return j.toString();
    }

    /**
     * A box in or around bounds: a point, a small box, a large one, one with an edge on a midline of the tree's nodes
     * (xs and ys, as the tree computes them), or, outside an IntQuadTree, one with a negative width or height. An
     * IntQuadTree splits without a floor, so its points are boxes of 0.5 to 1: six of one point would split it until its
     * nodes had no width.
     */
    static float[] quadBox(Rand r, Rect b, boolean ints, float[] xs, float[] ys){
        float x = b.x + r.random(-0.1f, 1.1f) * b.width, y = b.y + r.random(-0.1f, 1.1f) * b.height;
        int kind = r.random(11);
        if(kind < 3){
            float size = ints ? r.random(0.5f, 1f) : 0f;
            return new float[]{x, y, size, size};
        }
        if(kind < 6) return new float[]{x, y, r.random(b.width / 8f), r.random(b.height / 8f)};
        if(kind < 8) return new float[]{x, y, r.random(b.width / 4f, b.width * 0.6f), r.random(b.height / 4f, b.height * 0.6f)};
        if(kind < 10 || ints){
            float w = r.random(0.1f, b.width / 8f), h = r.random(0.1f, b.height / 8f);
            if(r.chance(0.5)){
                float line = xs[r.random(xs.length - 1)];
                x = r.chance(0.5) ? line : line - w;
            }else{
                float line = ys[r.random(ys.length - 1)];
                y = r.chance(0.5) ? line : line - h;
            }
            return new float[]{x, y, w, h};
        }
        return r.chance(0.5) ? new float[]{x, y, -r.random(b.width / 8f), r.random(b.height / 8f)}
            : new float[]{x, y, r.random(b.width / 8f), -r.random(b.height / 8f)};
    }

    /** The midlines of a tree's nodes down to depth, each computed as getFittingChild and split compute them. */
    static void midlines(Rect b, int depth, Set<Float> xs, Set<Float> ys){
        if(depth == 0) return;
        xs.add(b.x + (b.width / 2));
        ys.add(b.y + (b.height / 2));
        float subW = b.width / 2, subH = b.height / 2;
        midlines(new Rect(b.x, b.y, subW, subH), depth - 1, xs, ys);
        midlines(new Rect(b.x + subW, b.y, subW, subH), depth - 1, xs, ys);
        midlines(new Rect(b.x, b.y + subH, subW, subH), depth - 1, xs, ys);
        midlines(new Rect(b.x + subW, b.y + subH, subW, subH), depth - 1, xs, ys);
    }

    static float[] unbox(Set<Float> values){
        float[] out = new float[values.size()];
        int i = 0;
        for(float v : values) out[i++] = v;
        return out;
    }

    /** A tree's shape: L (leaf) or N, totalObjects, its objects' ids in order, then its children if it has made them. */
    static String shape(QuadTree<Box> t){
        StringBuilder s = new StringBuilder(t.leaf ? "L" : "N").append(t.totalObjects).append('[');
        for(int i = 0; i < t.objects.size; i++) s.append(i > 0 ? "," : "").append(t.objects.get(i).id);
        s.append(']');
        if(t.botLeft != null) s.append('(').append(shape(t.botLeft)).append(shape(t.botRight)).append(shape(t.topLeft)).append(shape(t.topRight)).append(')');
        return s.toString();
    }

    static String shape(IntQuadTree t){
        StringBuilder s = new StringBuilder(t.leaf ? "L" : "N").append(t.totalObjects).append('[');
        for(int i = 0; i < t.objects.size; i++) s.append(i > 0 ? "," : "").append(t.objects.get(i));
        s.append(']');
        if(t.botLeft != null) s.append('(').append(shape(t.botLeft)).append(shape(t.botRight)).append(shape(t.topLeft)).append(shape(t.topRight)).append(')');
        return s.toString();
    }

    /** Every node's bounds, as the bits of x, y, width and height, children after their parent. */
    static String boundsOf(Rect b, Object botLeft, Object botRight, Object topLeft, Object topRight){
        StringBuilder s = new StringBuilder("<").append(Calls.bits(b.x)).append(' ').append(Calls.bits(b.y)).append(' ')
            .append(Calls.bits(b.width)).append(' ').append(Calls.bits(b.height));
        if(botLeft != null){
            for(Object child : new Object[]{botLeft, botRight, topLeft, topRight}){
                if(child instanceof IntQuadTree){
                    IntQuadTree c = (IntQuadTree)child;
                    s.append(boundsOf(c.bounds, c.botLeft, c.botRight, c.topLeft, c.topRight));
                }else{
                    @SuppressWarnings("unchecked") QuadTree<Box> c = (QuadTree<Box>)child;
                    s.append(boundsOf(c.bounds, c.botLeft, c.botRight, c.topLeft, c.topRight));
                }
            }
        }
        return s.append('>').toString();
    }

    /**
     * QuadTree and IntQuadTree: scripts of random steps on a tree of 40 boxes, in three bounds (a power of two, an odd
     * one, and one too narrow for QuadTree to split). A step inserts, removes, moves a box (its hitbox changes, the tree
     * doesn't know), fills the tree from a list, clears it, or queries it. Each step that can change the tree records its
     * shape after; each query records what it found, in the order it found it. Then every box is removed, in a random order,
     * so the tree unsplits, and at the end every node's bounds are recorded.
     */
    static String quadTree() throws Exception{
        Rand r = new Rand(53);
        StringJoiner scenarios = new StringJoiner(",\n", "[", "]");
        Rect[] boundsList = {new Rect(0f, 0f, 128f, 128f), new Rect(-37.5f, 12.25f, 210.3f, 77.7f), new Rect(0f, 0f, 10f, 80f),
            new Rect(0f, 0f, 80f, 40f)};
        for(Rect b : boundsList){
            for(boolean ints : new boolean[]{false, true}){
                scenarios.add(quadScenario(r, b, ints));
            }
        }
        return "{\"scenarios\": " + scenarios + ", \"calls\": " + fittingChild() + "}\n";
    }

    /** A box's x and width (or y and height) on, just off and across a midline, and well to either side. */
    static List<float[]> across(float mid, float start, float size){
        List<float[]> out = new ArrayList<>();
        for(float w : new float[]{0.37f, 0f, -0.37f}){
            for(float x : new float[]{mid, Math.nextDown(mid), Math.nextUp(mid), mid - w, start + size * 0.1f, start + size * 0.9f}){
                out.add(new float[]{x, w});
            }
        }
        return out;
    }

    /**
     * getFittingChild (protected, called by reflection): which child a box fits, as 0 to 3 (botLeft, botRight, topLeft,
     * topRight) or -1, for boxes on, just off and across a node's midlines, in nodes whose midpoints round and nodes
     * whose midpoints don't. IntQuadTree's is the same code; its spec replays these too.
     */
    static String fittingChild() throws Exception{
        Calls c = new Calls();
        java.lang.reflect.Method fitting = hidden(QuadTree.class, "getFittingChild", Rect.class);
        Rect odd = new Rect(-37.5f, 12.25f, 210.3f, 77.7f);
        Rect deep = new Rect(odd.x + odd.width / 2, odd.y + odd.height / 2, odd.width / 2, odd.height / 2);
        deep = new Rect(deep.x + deep.width / 2, deep.y, deep.width / 2, deep.height / 2);
        for(Rect b : new Rect[]{new Rect(0f, 0f, 128f, 128f), odd, deep, new Rect(0.1f, 0.3f, 10.3f, 7.7f)}){
            QuadTree<Box> tree = new QuadTree<>(new Rect(b));
            tree.botLeft = new QuadTree<>(new Rect());
            tree.botRight = new QuadTree<>(new Rect());
            tree.topLeft = new QuadTree<>(new Rect());
            tree.topRight = new QuadTree<>(new Rect());
            float vertical = b.x + (b.width / 2), horizontal = b.y + (b.height / 2);
            for(float[] xw : across(vertical, b.x, b.width)){
                for(float[] yh : across(horizontal, b.y, b.height)){
                    Rect box = new Rect(xw[0], yh[0], xw[1], yh[1]);
                    Object child = fitting.invoke(tree, box);
                    int index = child == tree.botLeft ? 0 : child == tree.botRight ? 1 : child == tree.topLeft ? 2 : child == tree.topRight ? 3 : -1;
                    c.call("getFittingChild", "BB>I", index, b, box);
                }
            }
        }
        return c.out.toString();
    }

    /**
     * The fixed steps every script starts with. Boxes 0 to 2 in the bottom left quarter and 3 to 5 in the bottom right
     * split the tree; box 6 in the bottom right sticks out below the tree and box 7 in the top left out to its left,
     * and queries outside the tree that only they overlap (stopping at them) find nothing once the tree has split, as a
     * child's own bounds are checked first.
     * Removing 7, 6, 5 and 4 unsplits it, the bottom left's objects first. Then boxes 8 to 14, tiny and close together
     * in the bottom left corner, split it as deep as it goes. The scripts' own boxes are replaced: their first values
     * are these.
     */
    static void quadWarmup(Rect b, Box[] objs, List<String> boxes, QuadTree<Box> tree, IntQuadTree itree, boolean ints, StringJoiner steps){
        float[][] fixed = new float[15][];
        for(int i = 0; i < 3; i++) fixed[i] = new float[]{b.x + b.width * (0.1f + i * 0.1f), b.y + b.height * 0.1f, 0.5f, 0.5f};
        for(int i = 0; i < 3; i++) fixed[3 + i] = new float[]{b.x + b.width * (0.6f + i * 0.1f), b.y + b.height * 0.2f, 0.5f, 0.5f};
        fixed[6] = new float[]{b.x + b.width * 0.75f, b.y - b.height * 0.1f, 0.5f, b.height * 0.15f};
        fixed[7] = new float[]{b.x - b.width * 0.1f, b.y + b.height * 0.75f, b.width * 0.15f, 0.5f};
        for(int i = 0; i < 7; i++) fixed[8 + i] = new float[]{b.x + b.width * (0.02f + i * 0.01f), b.y + b.height * (0.07f - i * 0.008f), 0.05f, 0.05f};
        for(int i = 0; i < fixed.length; i++){
            objs[i].set(fixed[i]);
            boxes.set(i, floatBits(fixed[i]));
        }
        for(int id = 0; id < 8; id++){
            if(ints) itree.insert(id); else tree.insert(objs[id]);
            steps.add("{\"op\": \"insert\", \"id\": " + id + ", \"shape\": \"" + (ints ? shape(itree) : shape(tree)) + "\"}");
        }
        float[][] outside = {{b.x + b.width * 0.7f, b.y - b.height * 0.3f, b.width * 0.2f, b.height * 0.25f},
            {b.x - b.width * 0.3f, b.y + b.height * 0.7f, b.width * 0.25f, b.height * 0.2f}};
        for(int k = 0; k < outside.length; k++){
            float[] q = outside[k];
            int stop = 6 + k;
            boolean any = ints ? itree.any(q[0], q[1], q[2], q[3]) : tree.any(q[0], q[1], q[2], q[3]);
            steps.add("{\"op\": \"any\", \"rect\": " + floatBits(q) + ", \"found\": [], \"result\": " + any + "}");
            StringJoiner found = new StringJoiner(", ", "[", "]");
            if(ints) itree.intersect(q[0], q[1], q[2], q[3], (Intc)i -> found.add(Integer.toString(i)));
            else tree.intersect(q[0], q[1], q[2], q[3], (Cons<Box>)o -> found.add(Integer.toString(o.id)));
            steps.add("{\"op\": \"intersect\", \"rect\": " + floatBits(q) + ", \"found\": " + found + "}");
            if(!ints){
                StringJoiner visited = new StringJoiner(", ", "[", "]");
                boolean result = tree.intersect(q[0], q[1], q[2], q[3], (Boolf<Box>)o -> {
                    visited.add(Integer.toString(o.id));
                    return o.id == stop;
                });
                steps.add("{\"op\": \"intersectBoolf\", \"rect\": " + floatBits(q) + ", \"found\": " + visited + ", \"stop\": " + stop + ", \"result\": " + result + "}");
                StringJoiner looked = new StringJoiner(", ", "[", "]");
                Box first = tree.find(q[0], q[1], q[2], q[3], o -> {
                    looked.add(Integer.toString(o.id));
                    return o.id == stop;
                });
                steps.add("{\"op\": \"find\", \"rect\": " + floatBits(q) + ", \"found\": " + looked + ", \"stop\": " + stop + ", \"result\": " + (first == null ? -1 : first.id) + "}");
            }
        }
        for(int id = 7; id >= 4; id--){
            boolean out = ints ? itree.remove(id) : tree.remove(objs[id]);
            steps.add("{\"op\": \"remove\", \"id\": " + id + ", \"out\": " + out + ", \"shape\": \"" + (ints ? shape(itree) : shape(tree)) + "\"}");
        }
        for(int id = 8; id < 15; id++){
            if(ints) itree.insert(id); else tree.insert(objs[id]);
            steps.add("{\"op\": \"insert\", \"id\": " + id + ", \"shape\": \"" + (ints ? shape(itree) : shape(tree)) + "\"}");
        }
    }

    /** Most of the time, one of the boxes a query would find, so find and intersectBoolf stop early; else any id. */
    static int stopAmong(Rand r, QuadTree<Box> tree, float x, float y, float w, float h, int id){
        Seq<Box> found = new Seq<>();
        tree.intersect(x, y, w, h, found);
        return found.isEmpty() || r.chance(0.2) ? id : found.get(r.random(found.size - 1)).id;
    }

    static String quadScenario(Rand r, Rect b, boolean ints){
        int n = 40;
        Set<Float> lineXs = new LinkedHashSet<>(), lineYs = new LinkedHashSet<>();
        midlines(b, 5, lineXs, lineYs);
        float[] xs = unbox(lineXs), ys = unbox(lineYs);
        List<String> boxes = new ArrayList<>();
        Box[] objs = new Box[n];
        for(int i = 0; i < n; i++){
            float[] box = quadBox(r, b, ints, xs, ys);
            boxes.add(floatBits(box));
            objs[i] = new Box(i, box);
        }
        QuadTree<Box> tree = new QuadTree<>(new Rect(b));
        IntQuadTree itree = new IntQuadTree(new Rect(b), (id, out) -> objs[id].hitbox(out));
        StringJoiner steps = new StringJoiner(",\n", "[", "]");
        quadWarmup(b, objs, boxes, tree, itree, ints, steps);
        for(int step = 0; step < 250; step++){
            int op = r.random(99);
            int id = r.random(n - 1);
            String json;
            if(op < 35){
                if(ints) itree.insert(id); else tree.insert(objs[id]);
                json = "{\"op\": \"insert\", \"id\": " + id;
            }else if(op < 52){
                boolean out = ints ? itree.remove(id) : tree.remove(objs[id]);
                json = "{\"op\": \"remove\", \"id\": " + id + ", \"out\": " + out;
            }else if(op < 60){
                float[] box = quadBox(r, b, ints, xs, ys);
                objs[id].set(box);
                steps.add("{\"op\": \"move\", \"id\": " + id + ", \"box\": " + floatBits(box) + "}");
                continue;
            }else if(op < 62 && !ints){
                Seq<Box> list = new Seq<>();
                StringJoiner ids = new StringJoiner(", ", "[", "]");
                for(int k = r.random(n); k > 0; k--){
                    int pick = r.random(n - 1);
                    list.add(objs[pick]);
                    ids.add(Integer.toString(pick));
                }
                tree.fill(list);
                json = "{\"op\": \"fill\", \"ids\": " + ids;
            }else if(op < 63){
                if(ints) itree.clear(); else tree.clear();
                json = "{\"op\": \"clear\"";
            }else{
                float qx = b.x + r.random(-0.2f, 1.2f) * b.width, qy = b.y + r.random(-0.2f, 1.2f) * b.height;
                float qw = r.random(b.width / 2f), qh = r.random(b.height / 2f);
                String rect = floatBits(qx, qy, qw, qh);
                StringJoiner found = new StringJoiner(", ", "[", "]");
                int kind = r.random(ints ? 5 : 7);
                String name;
                String extra = "";
                if(kind == 0){
                    name = "intersect";
                    if(ints) itree.intersect(qx, qy, qw, qh, (Intc)i -> found.add(Integer.toString(i)));
                    else tree.intersect(qx, qy, qw, qh, (Cons<Box>)o -> found.add(Integer.toString(o.id)));
                }else if(kind == 1){
                    name = "intersectRect";
                    if(ints) itree.intersect(new Rect(qx, qy, qw, qh), (Intc)i -> found.add(Integer.toString(i)));
                    else tree.intersect(new Rect(qx, qy, qw, qh), (Cons<Box>)o -> found.add(Integer.toString(o.id)));
                }else if(kind == 2 || kind == 3){
                    name = kind == 2 ? "intersectSeq" : "intersectRectSeq";
                    if(ints){
                        IntSeq out = new IntSeq();
                        if(kind == 2) itree.intersect(qx, qy, qw, qh, out); else itree.intersect(new Rect(qx, qy, qw, qh), out);
                        for(int i = 0; i < out.size; i++) found.add(Integer.toString(out.get(i)));
                    }else{
                        Seq<Box> out = new Seq<>();
                        if(kind == 2) tree.intersect(qx, qy, qw, qh, out); else tree.intersect(new Rect(qx, qy, qw, qh), out);
                        for(Box o : out) found.add(Integer.toString(o.id));
                    }
                }else if(kind == 4){
                    name = "any";
                    extra = ", \"result\": " + (ints ? itree.any(qx, qy, qw, qh) : tree.any(qx, qy, qw, qh));
                }else if(kind == 5){
                    name = "getObjects";
                    if(ints){
                        IntSeq out = new IntSeq();
                        itree.getObjects(out);
                        for(int i = 0; i < out.size; i++) found.add(Integer.toString(out.get(i)));
                    }else{
                        Seq<Box> out = new Seq<>();
                        tree.getObjects(out);
                        for(Box o : out) found.add(Integer.toString(o.id));
                    }
                }else if(kind == 6){
                    name = "intersectBoolf";
                    int stop = stopAmong(r, tree, qx, qy, qw, qh, id);
                    boolean result = tree.intersect(qx, qy, qw, qh, (Boolf<Box>)o -> {
                        found.add(Integer.toString(o.id));
                        return o.id == stop;
                    });
                    extra = ", \"stop\": " + stop + ", \"result\": " + result;
                }else{
                    name = "find";
                    int stop = stopAmong(r, tree, qx, qy, qw, qh, id);
                    Box result = tree.find(qx, qy, qw, qh, o -> {
                        found.add(Integer.toString(o.id));
                        return o.id == stop;
                    });
                    extra = ", \"stop\": " + stop + ", \"result\": " + (result == null ? -1 : result.id);
                }
                steps.add("{\"op\": \"" + name + "\", \"rect\": " + rect + ", \"found\": " + found + extra + "}");
                continue;
            }
            steps.add(json + ", \"shape\": \"" + (ints ? shape(itree) : shape(tree)) + "\"}");
        }
        // Then remove every box, in a random order, so a split tree shrinks back and unsplits.
        int[] order = new int[n];
        for(int i = 0; i < n; i++) order[i] = i;
        for(int i = n - 1; i > 0; i--){
            int j = r.random(i), t = order[i];
            order[i] = order[j];
            order[j] = t;
        }
        for(int id : order){
            boolean out = ints ? itree.remove(id) : tree.remove(objs[id]);
            steps.add("{\"op\": \"remove\", \"id\": " + id + ", \"out\": " + out + ", \"shape\": \"" + (ints ? shape(itree) : shape(tree)) + "\"}");
        }
        String bounds = ints ? boundsOf(itree.bounds, itree.botLeft, itree.botRight, itree.topLeft, itree.topRight)
            : boundsOf(tree.bounds, tree.botLeft, tree.botRight, tree.topLeft, tree.topRight);
        return "{\"ints\": " + ints + ", \"bounds\": " + floatBits(b.x, b.y, b.width, b.height) + ", \"boxes\": [" + String.join(", ", boxes) + "]"
            + ", \"steps\": " + steps + ", \"nodes\": \"" + bounds + "\"}";
    }

    /** An Affine2 method: the receiver is recorded as it was before op ran on a copy of it. */
    static void onAffine(Calls c, String fn, String sig, Affine2 a, Calls.Op<Affine2> op, Object... rest){
        c.on(fn, sig, new Affine2(a), new Affine2(a), op, rest);
    }

    static Affine2 affine(float m00, float m01, float m02, float m10, float m11, float m12){
        Affine2 a = new Affine2();
        a.m00 = m00;
        a.m01 = m01;
        a.m02 = m02;
        a.m10 = m10;
        a.m11 = m11;
        a.m12 = m12;
        return a;
    }

    /**
     * Affine2: every method on a set of matrices (the identity, a translation, a rotation with a translation and a
     * scale, a shear, a singular one, one with NaN, an infinity and a negative zero, and random ones), with floats,
     * Vec2s, a Mat and other affine matrices. applyTo returns nothing, so its record's result is the point it changed;
     * "setToProductLeft" and "setToProductRight" are setToProduct with the receiver as l or as r, and "mulSelf" and
     * "preMulSelf" a matrix by itself.
     */
    static String affine2(){
        Calls c = new Calls();
        Rand r = new Rand(41);
        List<Affine2> as = new ArrayList<>(Arrays.asList(new Affine2(), new Affine2().setToTranslation(5f, -2f),
            new Affine2().setToTrnRotScl(3f, -4f, 33f, 1.5f, 0.75f), new Affine2().setToShearing(0.5f, -0.25f),
            affine(1f, 2f, 3f, 2f, 4f, -1f), affine(Float.NaN, 0f, -0f, 1f, Float.POSITIVE_INFINITY, -0f),
            affine(1f, 0f, 7f, 0f, 1f, 0f), affine(1f, 0f, 0f, 0f, 1f, 0.5f), affine(1f, 0f, 0f, 0.5f, 1f, 0f)));
        for(int i = 0; i < 6; i++){
            as.add(affine(r.random(-10f, 10f), r.random(-10f, 10f), r.random(-10f, 10f), r.random(-10f, 10f),
                r.random(-10f, 10f), r.random(-10f, 10f)));
        }
        List<Affine2> others = Arrays.asList(as.get(0), as.get(2), as.get(3), as.get(8), as.get(9));
        float[] fs = {0f, 1f, -1f, 0.5f, 30f, 90f, -45f, 1e-6f, 1000f, 0.37f, -0f};
        float[] few = {0f, -1f, 0.37f, 30f, 1000f, -0f};
        List<Vec2> v2s = Arrays.asList(new Vec2(2f, 3f), new Vec2(-0.5f, 0.37f), new Vec2(0f, 0f));
        Mat mat = new Mat(new float[]{0.5f, -1.25f, 0f, 2f, 0.75f, 0f, 10f, -3.5f, 1f});

        c.call("new", ">X", new Affine2());
        for(Affine2 a : as){
            c.call("new", "X>X", new Affine2(a), a);
            onAffine(c, "idt", "X>X", a, Affine2::idt);
            onAffine(c, "det", "X>F", a, Affine2::det);
            Affine2 inverse = new Affine2(a);
            c.attempt("inv", "X>X", inverse::inv, new Affine2(a));
            onAffine(c, "isTranslation", "X>Z", a, Affine2::isTranslation);
            onAffine(c, "isIdt", "X>Z", a, Affine2::isIdt);
            onAffine(c, "toString", "X>S", a, Affine2::toString);
            onAffine(c, "getTranslation", "XV>V", a, x -> x.getTranslation(new Vec2(7f, 7f)), new Vec2(7f, 7f));
            onAffine(c, "set", "XM>X", a, x -> x.set(mat), mat);
            onAffine(c, "mulSelf", "X>X", a, x -> x.mul(x));
            onAffine(c, "preMulSelf", "X>X", a, x -> x.preMul(x));
            for(Vec2 v : v2s){
                onAffine(c, "applyTo", "XV>V", a, x -> {
                    Vec2 p = new Vec2(v);
                    x.applyTo(p);
                    return p;
                }, v);
                onAffine(c, "translate", "XV>X", a, x -> x.translate(v), v);
                onAffine(c, "preTranslate", "XV>X", a, x -> x.preTranslate(v), v);
                onAffine(c, "scale", "XV>X", a, x -> x.scale(v), v);
                onAffine(c, "preScale", "XV>X", a, x -> x.preScale(v), v);
                onAffine(c, "shear", "XV>X", a, x -> x.shear(v), v);
                onAffine(c, "preShear", "XV>X", a, x -> x.preShear(v), v);
            }
            for(float f : few){
                onAffine(c, "rotate", "XF>X", a, x -> x.rotate(f), f);
                onAffine(c, "rotateRad", "XF>X", a, x -> x.rotateRad(f), f);
                onAffine(c, "preRotate", "XF>X", a, x -> x.preRotate(f), f);
                onAffine(c, "preRotateRad", "XF>X", a, x -> x.preRotateRad(f), f);
                onAffine(c, "translate", "XFF>X", a, x -> x.translate(f, 0.37f), f, 0.37f);
                onAffine(c, "preTranslate", "XFF>X", a, x -> x.preTranslate(f, 0.37f), f, 0.37f);
                onAffine(c, "scale", "XFF>X", a, x -> x.scale(f, 0.37f), f, 0.37f);
                onAffine(c, "preScale", "XFF>X", a, x -> x.preScale(0.37f, f), 0.37f, f);
                onAffine(c, "shear", "XFF>X", a, x -> x.shear(f, 0.37f), f, 0.37f);
                onAffine(c, "preShear", "XFF>X", a, x -> x.preShear(0.37f, f), 0.37f, f);
            }
            for(Affine2 o : others){
                onAffine(c, "set", "XX>X", a, x -> x.set(o), o);
                onAffine(c, "mul", "XX>X", a, x -> x.mul(o), o);
                onAffine(c, "preMul", "XX>X", a, x -> x.preMul(o), o);
                onAffine(c, "setToProduct", "XXX>X", new Affine2(), x -> x.setToProduct(a, o), a, o);
                onAffine(c, "setToProductLeft", "XX>X", a, x -> x.setToProduct(x, o), o);
                onAffine(c, "setToProductRight", "XX>X", a, x -> x.setToProduct(o, x), o);
            }
        }
        // The setters read the matrix only for what they leave, so one random receiver serves.
        Affine2 one = as.get(8);
        for(float f : fs){
            onAffine(c, "setToTranslation", "XFF>X", one, x -> x.setToTranslation(f, -f), f, -f);
            onAffine(c, "setToScaling", "XFF>X", one, x -> x.setToScaling(f, 2f), f, 2f);
            onAffine(c, "setToRotation", "XF>X", one, x -> x.setToRotation(f), f);
            onAffine(c, "setToRotationRad", "XF>X", one, x -> x.setToRotationRad(f), f);
            onAffine(c, "setToRotation", "XFF>X", one, x -> x.setToRotation(f, 0.37f), f, 0.37f);
            onAffine(c, "setToShearing", "XFF>X", one, x -> x.setToShearing(f, -f), f, -f);
            onAffine(c, "setToTrnRotScl", "XFFFFF>X", one, x -> x.setToTrnRotScl(1.5f, -2f, f, 0.37f, 3f), 1.5f, -2f, f, 0.37f, 3f);
            onAffine(c, "setToTrnRotRadScl", "XFFFFF>X", one, x -> x.setToTrnRotRadScl(1.5f, -2f, f, 0.37f, 3f), 1.5f, -2f, f, 0.37f, 3f);
            onAffine(c, "setToTrnScl", "XFFFF>X", one, x -> x.setToTrnScl(f, -2f, 0.37f, f), f, -2f, 0.37f, f);
            Vec2 trn = new Vec2(f, -2f), scl = new Vec2(0.37f, 3f);
            onAffine(c, "setToTrnRotScl", "XVFV>X", one, x -> x.setToTrnRotScl(trn, f, scl), trn, f, scl);
            onAffine(c, "setToTrnRotRadScl", "XVFV>X", one, x -> x.setToTrnRotRadScl(trn, f, scl), trn, f, scl);
            onAffine(c, "setToTrnScl", "XVV>X", one, x -> x.setToTrnScl(trn, scl), trn, scl);
        }
        for(Vec2 v : v2s){
            onAffine(c, "setToTranslation", "XV>X", one, x -> x.setToTranslation(v), v);
            onAffine(c, "setToScaling", "XV>X", one, x -> x.setToScaling(v), v);
            onAffine(c, "setToShearing", "XV>X", one, x -> x.setToShearing(v), v);
        }
        // Random rotations and products, whose float steps round where round numbers don't.
        for(int i = 0; i < 30; i++){
            float degrees = r.random(-720f, 720f), radians = r.random(-10f, 10f);
            Affine2 a = affine(r.random(-10f, 10f), r.random(-10f, 10f), r.random(-10f, 10f), r.random(-10f, 10f),
                r.random(-10f, 10f), r.random(-10f, 10f));
            onAffine(c, "rotate", "XF>X", a, x -> x.rotate(degrees), degrees);
            onAffine(c, "preRotateRad", "XF>X", a, x -> x.preRotateRad(radians), radians);
            onAffine(c, "setToTrnRotScl", "XFFFFF>X", one, x -> x.setToTrnRotScl(a.m00, a.m01, degrees, a.m02, a.m10),
                a.m00, a.m01, degrees, a.m02, a.m10);
            Affine2 inverse = new Affine2(a);
            c.attempt("inv", "X>X", inverse::inv, new Affine2(a));
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    /** A Vec3 method: the receiver is recorded as it was before op ran on a copy of it. */
    static void onVec3(Calls c, String fn, String sig, Vec3 a, Calls.Op<Vec3> op, Object... rest){
        c.on(fn, sig, a.cpy(), a.cpy(), op, rest);
    }

    /**
     * Vec3: every method and static on a set of vectors (the axes, unit vectors, ones with NaN and negative zeros, a
     * large one and random ones), with floats, other Vec3s, a Vec2, a Mat and float[]s. setToRandomDirection draws from
     * Mathf.rand, seeded by "@seed", and from a Rand of its own.
     */
    static String vec3(){
        Calls c = new Calls();
        Rand r = new Rand(37);
        List<Vec3> vs = new ArrayList<>(Arrays.asList(new Vec3(), new Vec3(1f, 0f, 0f), new Vec3(0f, 1f, 0f),
            new Vec3(0f, 0f, 1f), new Vec3(3f, 4f, 12f), new Vec3(-2.5f, 7.25f, 0.125f),
            new Vec3(1e-3f, -1e-3f, 1e-3f), new Vec3(1000.75f, -12345.678f, 0.1f), new Vec3(0.6f, 0.8f, 0f),
            new Vec3(Float.NaN, 1f, 2f), new Vec3(-0f, 5f, -0f), new Vec3(0.57735026f, 0.57735026f, 0.57735026f),
            new Vec3(-0.6f, -0.8f, 1e-5f)));
        for(int i = 0; i < 2; i++) vs.add(new Vec3(r.random(-100f, 100f), r.random(-100f, 100f), r.random(-100f, 100f)));
        List<Vec3> others = Arrays.asList(vs.get(0), vs.get(1), vs.get(4), vs.get(5), vs.get(8), vs.get(9),
            vs.get(11), vs.get(12), vs.get(13));
        float[] fs = {0f, 1f, -1f, 0.5f, 90f, -45f, 1e-6f, 1000f, 0.37f, -0f};
        Mat mat = new Mat(new float[]{0.5f, -1.25f, 0f, 2f, 0.75f, 0f, 10f, -3.5f, 1f});
        float[] m43 = {0.5f, -1.25f, 0f, 2f, 0.75f, 0f, 10f, -3.5f, 1f, 4f, -2f, 0.25f};

        c.call("X", ">T", Vec3.X);
        c.call("Y", ">T", Vec3.Y);
        c.call("Z", ">T", Vec3.Z);
        c.call("Zero", ">T", Vec3.Zero);
        c.call("new", ">T", new Vec3());
        c.attempt("new", "A>T", () -> new Vec3(new float[2]), (Object)new float[2]);
        for(String bad : new String[]{"(1,2)", "(1,2,x)", "1,2,3", "(1,2,3", "(,1,2)"}){
            c.attempt("fromString", "TS>T", () -> new Vec3().fromString(bad), new Vec3(), bad);
        }
        for(Vec3 a : vs){
            c.call("new", "FFF>T", new Vec3(a.x, a.y, a.z), a.x, a.y, a.z);
            c.call("new", "T>T", new Vec3(a), a);
            float[] arr = {a.x, a.y, a.z, 9f};
            c.call("new", "A>T", new Vec3(arr), (Object)arr);
            Vec2 flat = new Vec2(a.x, a.y);
            c.call("new", "VF>T", new Vec3(flat, a.z), flat, a.z);
            c.call("len", "FFF>F", Vec3.len(a.x, a.y, a.z), a.x, a.y, a.z);
            c.call("len2", "FFF>F", Vec3.len2(a.x, a.y, a.z), a.x, a.y, a.z);

            onVec3(c, "len", "T>F", a, Vec3::len);
            onVec3(c, "len2", "T>F", a, Vec3::len2);
            onVec3(c, "cpy", "T>T", a, Vec3::cpy);
            onVec3(c, "nor", "T>T", a, Vec3::nor);
            onVec3(c, "unaryMinus", "T>T", a, Vec3::unaryMinus);
            onVec3(c, "toString", "T>S", a, Vec3::toString);
            String text = a.toString();
            onVec3(c, "fromString", "TS>T", new Vec3(), v -> v.fromString(text), text);
            onVec3(c, "hashCode", "T>I", a, Vec3::hashCode);
            onVec3(c, "isUnit", "T>Z", a, Vec3::isUnit);
            onVec3(c, "isZero", "T>Z", a, Vec3::isZero);
            onVec3(c, "setZero", "T>T", a, Vec3::setZero);
            onVec3(c, "set", "TFFF>T", a, v -> v.set(1.5f, -2f, 0.25f), 1.5f, -2f, 0.25f);
            onVec3(c, "set", "TT>T", new Vec3(9f, 9f, 9f), v -> v.set(a), a);
            onVec3(c, "set", "TA>T", new Vec3(9f, 9f, 9f), v -> v.set(arr), (Object)arr);
            onVec3(c, "set", "TAI>T", new Vec3(9f, 9f, 9f), v -> v.set(arr, 1), arr, 1);
            for(int offset : new int[]{2, 5, -1}){
                c.attempt("set", "TAI>T", () -> new Vec3(9f, 9f, 9f).set(arr, offset), new Vec3(9f, 9f, 9f), arr, offset);
            }
            onVec3(c, "set", "TVF>T", new Vec3(9f, 9f, 9f), v -> v.set(flat, a.z), flat, a.z);
            onVec3(c, "mul", "TM>T", a, v -> v.mul(mat), mat);
            onVec3(c, "traMul", "TM>T", a, v -> v.traMul(mat), mat);
            onVec3(c, "mul4x3", "TA>T", a, v -> v.mul4x3(m43), (Object)m43);
            for(float f : fs){
                onVec3(c, "add", "TF>T", a, v -> v.add(f), f);
                onVec3(c, "sub", "TF>T", a, v -> v.sub(f), f);
                onVec3(c, "scl", "TF>T", a, v -> v.scl(f), f);
                onVec3(c, "isUnit", "TF>Z", a, v -> v.isUnit(f), f);
                onVec3(c, "isZero", "TF>Z", a, v -> v.isZero(f), f);
                onVec3(c, "limit", "TF>T", a, v -> v.limit(f), f);
                onVec3(c, "limit2", "TF>T", a, v -> v.limit2(f), f);
                onVec3(c, "setLength", "TF>T", a, v -> v.setLength(f), f);
                onVec3(c, "setLength2", "TF>T", a, v -> v.setLength2(f), f);
                onVec3(c, "clamp", "TFF>T", a, v -> v.clamp(f, 50f), f, 50f);
                onVec3(c, "clamp", "TFF>T", a, v -> v.clamp(0.5f, f), 0.5f, f);
                onVec3(c, "setFromSpherical", "TFF>T", a, v -> v.setFromSpherical(f, 0.5f * f), f, 0.5f * f);
                onVec3(c, "add", "TFFF>T", a, v -> v.add(f, -f, 2f), f, -f, 2f);
                onVec3(c, "sub", "TFFF>T", a, v -> v.sub(f, -f, 2f), f, -f, 2f);
                onVec3(c, "scl", "TFFF>T", a, v -> v.scl(f, -f, 2f), f, -f, 2f);
                onVec3(c, "crs", "TFFF>T", a, v -> v.crs(f, -f, 2f), f, -f, 2f);
                onVec3(c, "dot", "TFFF>F", a, v -> v.dot(f, -f, 2f), f, -f, 2f);
                onVec3(c, "dst", "TFFF>F", a, v -> v.dst(f, -f, 2f), f, -f, 2f);
                onVec3(c, "dst2", "TFFF>F", a, v -> v.dst2(f, -f, 2f), f, -f, 2f);
                onVec3(c, "epsilonEquals", "TFFF>Z", a, v -> v.epsilonEquals(f, a.y, a.z), f, a.y, a.z);
                onVec3(c, "epsilonEquals", "TFFFF>Z", a, v -> v.epsilonEquals(a.x, f, a.z, 0.5f), a.x, f, a.z, 0.5f);
                onVec3(c, "epsilonEquals", "TFFFF>Z", a, v -> v.epsilonEquals(a.x, a.y, f, f), a.x, a.y, f, f);
            }
            for(Vec3 b : others){
                c.call("dst", "FFFFFF>F", Vec3.dst(a.x, a.y, a.z, b.x, b.y, b.z), a.x, a.y, a.z, b.x, b.y, b.z);
                c.call("dst2", "FFFFFF>F", Vec3.dst2(a.x, a.y, a.z, b.x, b.y, b.z), a.x, a.y, a.z, b.x, b.y, b.z);
                c.call("dot", "FFFFFF>F", Vec3.dot(a.x, a.y, a.z, b.x, b.y, b.z), a.x, a.y, a.z, b.x, b.y, b.z);
                onVec3(c, "add", "TT>T", a, v -> v.add(b), b);
                onVec3(c, "sub", "TT>T", a, v -> v.sub(b), b);
                onVec3(c, "scl", "TT>T", a, v -> v.scl(b), b);
                onVec3(c, "div", "TT>T", a, v -> v.div(b), b);
                onVec3(c, "add", "TTF>T", a, v -> v.add(b, 0.37f), b, 0.37f);
                onVec3(c, "sub", "TTF>T", a, v -> v.sub(b, 0.37f), b, 0.37f);
                onVec3(c, "mulAdd", "TTF>T", a, v -> v.mulAdd(b, 0.5f), b, 0.5f);
                onVec3(c, "mulAdd", "TTT>T", a, v -> v.mulAdd(b, a), b, a);
                onVec3(c, "plus", "TT>T", a, v -> v.plus(b), b);
                onVec3(c, "minus", "TT>T", a, v -> v.minus(b), b);
                onVec3(c, "times", "TT>T", a, v -> v.times(b), b);
                onVec3(c, "cpy", "TT>T", a, v -> v.cpy(new Vec3(b)), b);
                onVec3(c, "idt", "TT>Z", a, v -> v.idt(b), b);
                onVec3(c, "equals", "TT>Z", a, v -> v.equals(b), b);
                onVec3(c, "dst", "TT>F", a, v -> v.dst(b), b);
                onVec3(c, "dst2", "TT>F", a, v -> v.dst2(b), b);
                onVec3(c, "within", "TTF>Z", a, v -> v.within(b, 5f), b, 5f);
                onVec3(c, "dot", "TT>F", a, v -> v.dot(b), b);
                onVec3(c, "angleRad", "TT>F", a, v -> v.angleRad(b), b);
                onVec3(c, "angle", "TT>F", a, v -> v.angle(b), b);
                onVec3(c, "crs", "TT>T", a, v -> v.crs(b), b);
                onVec3(c, "rotate", "TTF>T", a, v -> v.rotate(b, 30f), b, 30f);
                onVec3(c, "isOnLine", "TT>Z", a, v -> v.isOnLine(b), b);
                onVec3(c, "isOnLine", "TTF>Z", a, v -> v.isOnLine(b, 0.01f), b, 0.01f);
                onVec3(c, "isOnLine", "TTF>Z", a, v -> v.isOnLine(b, 0f), b, 0f);
                onVec3(c, "isCollinear", "TT>Z", a, v -> v.isCollinear(b), b);
                onVec3(c, "isCollinear", "TTF>Z", a, v -> v.isCollinear(b, 0.01f), b, 0.01f);
                onVec3(c, "isCollinearOpposite", "TT>Z", a, v -> v.isCollinearOpposite(b), b);
                onVec3(c, "isCollinearOpposite", "TTF>Z", a, v -> v.isCollinearOpposite(b, 0.01f), b, 0.01f);
                onVec3(c, "isPerpendicular", "TT>Z", a, v -> v.isPerpendicular(b), b);
                onVec3(c, "isPerpendicular", "TTF>Z", a, v -> v.isPerpendicular(b, 0.01f), b, 0.01f);
                onVec3(c, "hasSameDirection", "TT>Z", a, v -> v.hasSameDirection(b), b);
                onVec3(c, "hasOppositeDirection", "TT>Z", a, v -> v.hasOppositeDirection(b), b);
                onVec3(c, "lerp", "TTF>T", a, v -> v.lerp(b, 0.25f), b, 0.25f);
                onVec3(c, "slerp", "TTF>T", a, v -> v.slerp(b, 0.25f), b, 0.25f);
                onVec3(c, "slerp", "TTF>T", a, v -> v.slerp(b, 0.75f), b, 0.75f);
                onVec3(c, "epsilonEquals", "TT>Z", a, v -> v.epsilonEquals(b), b);
                onVec3(c, "epsilonEquals", "TTF>Z", a, v -> v.epsilonEquals(b, 1f), b, 1f);
            }
        }

        // slerp between random unit vectors, across its branches: nearly opposite vectors (a dot in [-0.9995, -0.999)),
        // and targets so short that what's left of them is under its 0.0001 or just over it.
        List<Vec3[]> pairs = new ArrayList<>(Arrays.asList(new Vec3[]{new Vec3(1f, 0f, 0f), new Vec3(0f, 0.02f, 0f)},
            new Vec3[]{new Vec3(1f, 0f, 0f), new Vec3(0f, 0.005f, 0f)},
            new Vec3[]{new Vec3(1f, 0f, 0f), new Vec3(-0.9993f, 0.0374f, 0f)},
            new Vec3[]{new Vec3(0f, 1f, 0f), new Vec3(0.03f, -0.9992f, 0.01f)}));
        for(int i = 0; i < 24; i++){
            pairs.add(new Vec3[]{new Vec3(r.random(-1f, 1f), r.random(-1f, 1f), r.random(-1f, 1f)).nor(),
                new Vec3(r.random(-1f, 1f), r.random(-1f, 1f), r.random(-1f, 1f)).nor()});
        }
        for(Vec3[] pair : pairs){
            for(float alpha : new float[]{0.25f, 0.75f}){
                onVec3(c, "slerp", "TTF>T", pair[0], v -> v.slerp(pair[1], alpha), pair[1], alpha);
            }
        }

        // What draws from Mathf.rand, in one sequence, and from a Rand of its own.
        Mathf.rand.setSeed(99);
        c.call("@seed", "N>F", 0f, 99L);
        for(Vec3 a : vs){
            onVec3(c, "setToRandomDirection", "T>T", a, Vec3::setToRandomDirection);
            long seed = (long)(a.x * 1000);
            onVec3(c, "setToRandomDirection", "TR>T", a, v -> v.setToRandomDirection(new Rand(seed)), seed);
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    /**
     * Circle's methods over hand-picked circles (Arc's tests', zero and negative radii, -0, NaN, infinity) and random
     * ones on a quarter grid, each the receiver of every method, with a shorter list of circles and points for the
     * two-argument ones. set(center, edge) measures the radius as the constructor of the same arguments does.
     */
    /**
     * Java's data streams under Arc's Reads and Writes (io.json), for src/core/java's streams and arc/util/io:
     * - "writes": scripts of calls to a Writes over a DataOutputStream over a ReusableByteOutStream of a given capacity
     *   (-1: the default), each call with the stream's size(), the byte count and the capacity (getBytes().length)
     *   after it, or the error it threw; and the bytes written, as hex, or their SHA-256 (with their length) when they
     *   are many.
     * - "reads": scripts of calls to a Reads over a DataInputStream over a CounterInputStream over a
     *   ReusableByteInStream (setBytes(bytes), or setBytes(bytes, off, len) when "off" is given), each call with its
     *   result or error, the counter's count, and the stream's available() and position() after it. "zlib" scripts
     *   read through an InflaterInputStream instead, over a ByteArrayInputStream of the zlib stream "hex", whose
     *   uncompressed bytes are "raw" (Java's DeflaterOutputStream, or Arc's FastDeflaterOutputStream when "fast").
     * - "sha256": Streams.sha256 of byte arrays; "progress": Streams.copyProgress's reports.
     * Bytes are hex. A string is written with every char outside printable ASCII as a \\u escape, so lone surrogates
     * survive; null is a missing field. A float is its bits, a double and a long 16 hex digits. An error is the
     * exception's simple class name and message, and where Reads or Writes wrapped an IOException in a
     * RuntimeException, the IOException's, which the port raises itself. A NullPointerException's message is left out
     * (it names Java's variables).
     */
    static String io() throws Exception{
        Rand rand = new Rand(1729);
        StringJoiner writes = new StringJoiner(",\n", "[\n", "\n]");
        StringJoiner reads = new StringJoiner(",\n", "[\n", "\n]");

        int[] ints = {0, 1, -1, 2, 127, 128, 255, 256, -128, -129, 32767, 32768, -32768, -32769, 65535, 65536, 0x12345678,
            0x80000000, 0x7fffffff, 0xdeadbeef, -0x01000000};
        long[] longs = {0L, 1L, -1L, Long.MAX_VALUE, Long.MIN_VALUE, 0xffffffffL, 0x100000000L, 0x7fffffffL, 0x80000000L,
            -0x80000000L, 0x0123456789abcdefL, 0xfedcba9876543210L, 9007199254740993L};
        float[] floats = {0f, -0f, 1f, -1.5f, Float.NaN, Float.intBitsToFloat(0x7f800123), Float.intBitsToFloat(0xffc00001),
            Float.intBitsToFloat(0x7fffffff), Float.POSITIVE_INFINITY, Float.NEGATIVE_INFINITY, Float.MIN_VALUE,
            Float.MIN_NORMAL, Float.MAX_VALUE, -Float.MAX_VALUE, 3.14159f, 1e-40f, 123456.79f};
        double[] doubles = {0d, -0d, 1d, -2.5d, Double.NaN, Double.longBitsToDouble(0x7ff0000000000123L),
            Double.longBitsToDouble(0xfff8000000000001L), Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY,
            Double.MIN_VALUE, Double.MIN_NORMAL, Double.MAX_VALUE, Math.PI, 0.1d, 1e300d, -1e-310d};
        String[] strings = {"", "a", "hello, world", "\0", "a\0b", "é", "ß", "€", "\u007f", "\u0080",
            "߿", "ࠀ", "￿", "😀", "\ud800", "\udc00", "\udc00\ud800", "x\ud800y", "􏿿",
            "café € 😀 中文", "\ud83d", "a😀\ud83d", "\u0001\u001f ~\""};
        for(int i = 0; i < 6; i++){
            int n = rand.random(1, 12);
            StringBuilder b = new StringBuilder();
            for(int k = 0; k < n; k++) b.append((char)ioUnit(rand));
            strings = Arrays.copyOf(strings, strings.length + 1);
            strings[strings.length - 1] = b.toString();
        }
        for(int i = 0; i < 4; i++) ints = ioGrow(ints, rand.nextInt());
        for(int i = 0; i < 4; i++){
            longs = Arrays.copyOf(longs, longs.length + 1);
            longs[longs.length - 1] = rand.nextLong();
        }
        for(int i = 0; i < 4; i++){
            floats = Arrays.copyOf(floats, floats.length + 1);
            floats[floats.length - 1] = Float.intBitsToFloat(rand.nextInt());
            doubles = Arrays.copyOf(doubles, doubles.length + 1);
            doubles[doubles.length - 1] = Double.longBitsToDouble(rand.nextLong());
        }
        byte[] someBytes = {1, -2, 3, -128, 127, 0, 42, -1};

        List<IoWriter> small = new ArrayList<>();
        // Each kind of value in a script of its own, through Writes and through DataOutputStream.
        IoWriter w = new IoWriter(-1);
        for(int v : ints) w.i(v);
        small.add(w);
        w = new IoWriter(-1);
        for(int v : ints) w.s(v);
        for(int v : ints) w.writeShort(v);
        for(int v : ints) w.writeChar(v);
        small.add(w);
        w = new IoWriter(-1);
        for(int v : ints) w.b(v);
        for(int v : ints) w.writeByte(v);
        for(int v : ints) w.write(v);
        small.add(w);
        w = new IoWriter(-1);
        for(long v : longs) w.l(v);
        for(long v : longs) w.writeLong(v);
        small.add(w);
        w = new IoWriter(-1);
        for(float v : floats) w.f(v);
        for(float v : floats) w.writeFloat(v);
        small.add(w);
        w = new IoWriter(-1);
        for(double v : doubles) w.d(v);
        for(double v : doubles) w.writeDouble(v);
        small.add(w);
        w = new IoWriter(-1);
        w.bool(true);
        w.bool(false);
        w.writeBoolean(true);
        w.writeBoolean(false);
        small.add(w);
        w = new IoWriter(-1);
        for(String s : strings) w.str(s);
        w.str(null);
        small.add(w);
        w = new IoWriter(-1);
        for(String s : strings) w.writeUTF(s);
        w.writeUTF(null);
        small.add(w);
        w = new IoWriter(-1);
        for(String s : strings) w.writeBytes(s);
        for(String s : strings) w.writeChars(s);
        small.add(w);
        // Byte arrays, in range and out of it.
        w = new IoWriter(-1);
        w.bArray(someBytes);
        w.bArray(new byte[0]);
        w.writeArray(someBytes);
        for(int[] r : new int[][]{{0, 8}, {2, 3}, {8, 0}, {0, 0}, {7, 1}, {-1, 2}, {2, -1}, {5, 4}, {9, 0}, {0, 9}}){
            w.bRange(someBytes, r[0], r[1]);
            w.writeRange(someBytes, r[0], r[1]);
        }
        small.add(w);
        // Capacities from 0, growing by doubling or to what a write needs, and reset.
        for(int cap : new int[]{0, 1, 7, 64}){
            w = new IoWriter(cap);
            w.b(1);
            w.i(2);
            w.bArray(new byte[cap + 5]);
            w.l(-3L);
            w.reset();
            w.s(4);
            w.bArray(new byte[3 * cap + 40]);
            w.str("€€");
            small.add(w);
        }
        // Random scripts of every call.
        for(int script = 0; script < 24; script++){
            w = new IoWriter(rand.chance(0.5) ? -1 : rand.random(0, 40));
            int count = rand.random(1, 30);
            for(int k = 0; k < count; k++) ioRandomWrite(w, rand, ints, longs, floats, doubles, strings, someBytes);
            small.add(w);
        }
        for(IoWriter s : small) writes.add(s.done());

        // writeUTF's limit, 65535 bytes, from every side, and its message.
        String[] big = {ioRepeat("a", 65535), ioRepeat("a", 65536), ioRepeat("€", 21845), ioRepeat("€", 21846),
            ioRepeat("é", 32767) + "a", ioRepeat("é", 32768), ioRepeat("\0", 32767) + "z",
            "😀😀😀\ud83d" + ioRepeat("€", 21845) + "\ude00ééééx\ud800",
            ioRepeat("b", 70000)};
        for(String s : big){
            w = new IoWriter(-1);
            w.str(s);
            w.writeUTF(s);
            w.i(7);
            writes.add(w.done());
        }

        // Chars at the edges of UTF-8's and UTF-16's forms, and lengths whose high byte isn't 0, written every way and
        // read back. (No draws: the scripts after it stay as they were.)
        String[] edges = {"\u1000\u3000\uf000\u0fff\u07ff\u0800\u0080",
            "\ud800\udc00\ud801\udc00\ud8bf\udfff\ud8c0\udc00\udbc0\udc00\udbff\udfff",
            ioRepeat("a", 255), ioRepeat("a", 256), ioRepeat("a", 257), ioRepeat("a", 512), ioRepeat("\u00e9", 256) + "a"};
        for(String s : edges){
            w = new IoWriter(-1);
            w.str(s);
            w.writeUTF(s);
            w.writeChars(s);
            w.writeBytes(s);
            writes.add(w.done());
            IoReader edgeReads = new IoReader(w.out.toByteArray(), -1, 0);
            for(String op : w.mirror) edgeReads.mirror(op);
            reads.add(edgeReads.done());
        }

        // What was written, read back by the matching reads, then past the end.
        for(IoWriter s : small){
            byte[] bytes = s.out.toByteArray();
            IoReader r = new IoReader(bytes, -1, 0);
            for(String op : s.mirror) r.mirror(op);
            r.i();
            r.checkEOF();
            r.readUTF();
            reads.add(r.done());
        }

        // Random reads of random bytes, and of what the random scripts wrote.
        for(int script = 0; script < 40; script++){
            byte[] bytes;
            if(script % 2 == 0){
                bytes = new byte[rand.random(0, 48)];
                for(int k = 0; k < bytes.length; k++) bytes[k] = (byte)rand.nextInt();
            }else{
                bytes = small.get(rand.random(0, small.size() - 1)).out.toByteArray();
            }
            IoReader r = script % 5 == 1 && bytes.length > 0
                ? new IoReader(bytes, rand.random(0, bytes.length), rand.random(-2, bytes.length + 4))
                : new IoReader(bytes, -1, 0);
            int count = rand.random(1, 30);
            for(int k = 0; k < count; k++) ioRandomRead(r, rand);
            reads.add(r.done());
        }

        // Modified UTF-8, well and badly formed: a length, then pieces of characters.
        int[][] pieces = {{0x41}, {0x00}, {0x7f}, {0xc3, 0xa9}, {0xc0, 0x80}, {0xc1, 0x81}, {0xdf, 0xbf}, {0xe2, 0x82, 0xac},
            {0xe0, 0x80, 0x80}, {0xed, 0xa0, 0xbd}, {0xed, 0xb8, 0x80}, {0xef, 0xbf, 0xbf}, {0x80}, {0xbf}, {0xc3},
            {0xe2, 0x82}, {0xc3, 0x41}, {0xe2, 0x41, 0xac}, {0xe2, 0x82, 0x41}, {0xf0, 0x9f, 0x98, 0x80}, {0xf8}, {0xff},
            {0xc3, 0xc3}, {0xe2, 0xe2, 0xe2}};
        for(int k = 0; k < 160; k++){
            java.io.ByteArrayOutputStream body = new java.io.ByteArrayOutputStream();
            int n = rand.random(0, 6);
            for(int p = 0; p < n; p++){
                for(int b : pieces[rand.random(0, pieces.length - 1)]) body.write(b);
            }
            byte[] text = body.toByteArray();
            int len = text.length + (rand.chance(0.25) ? rand.random(-2, 2) : 0);
            if(len < 0) len = 0;
            byte[] bytes = new byte[2 + text.length];
            bytes[0] = (byte)(len >>> 8);
            bytes[1] = (byte)len;
            System.arraycopy(text, 0, bytes, 2, text.length);
            IoReader r = new IoReader(bytes, -1, 0);
            switch(k % 3){
                case 0: r.readUTF(); break;
                case 1: r.str(); break;
                default: r.strMax(rand.random(-1, len + 1));
            }
            r.read();
            reads.add(r.done());
        }
        // Each piece between letters, and after one with the length a byte short, by each reader: no draws.
        for(int[] piece : pieces){
            for(int shortBy = 0; shortBy < 2; shortBy++){
                java.io.ByteArrayOutputStream body = new java.io.ByteArrayOutputStream();
                body.write(0x41);
                for(int b : piece) body.write(b);
                if(shortBy == 0){
                    body.write(0x42);
                    body.write(0x43);
                }
                byte[] text = body.toByteArray();
                int len = text.length - shortBy;
                byte[] bytes = new byte[2 + text.length];
                bytes[0] = (byte)(len >>> 8);
                bytes[1] = (byte)len;
                System.arraycopy(text, 0, bytes, 2, text.length);
                for(int mode = 0; mode < 3; mode++){
                    IoReader r = new IoReader(bytes, -1, 0);
                    switch(mode){
                        case 0: r.readUTF(); break;
                        case 1: r.str(); break;
                        default: r.strMax(len);
                    }
                    r.read();
                    reads.add(r.done());
                }
            }
        }

        // Every read cut short: the end of the input part-way through the value.
        String[] cut = {"readShort", "readUnsignedShort", "readChar", "readInt", "readLong", "readFloat", "readDouble",
            "readUTF", "l", "i", "s", "us", "f", "d", "str", "readFully", "bLen", "bool", "ub"};
        byte[] full = {0, 5, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47};
        for(String op : cut){
            for(int n = 0; n < 9; n++){
                IoReader r = new IoReader(Arrays.copyOf(full, n), -1, 0);
                r.mirror(op);
                r.read();
                reads.add(r.done());
            }
        }

        // Java's zlib streams, read through an InflaterInputStream: whole, cut short and corrupt.
        StringJoiner zlib = new StringJoiner(",\n", "[\n", "\n]");
        for(int k = 0; k < small.size(); k += 3){
            IoWriter s = small.get(k);
            byte[] raw = s.out.toByteArray();
            boolean fast = k % 2 == 0;
            java.io.ByteArrayOutputStream z = new java.io.ByteArrayOutputStream();
            java.io.OutputStream def = fast ? new arc.util.io.FastDeflaterOutputStream(z) : new java.util.zip.DeflaterOutputStream(z);
            if(fast){
                for(byte b : raw) def.write(b);
            }else{
                def.write(raw);
            }
            def.close();
            byte[] deflated = z.toByteArray();
            IoReader r = new IoReader(new java.util.zip.InflaterInputStream(new java.io.ByteArrayInputStream(deflated)));
            for(String op : s.mirror) r.mirror(op);
            r.i();
            r.checkEOF();
            zlib.add("{\"hex\": \"" + ioHex(deflated) + "\", \"raw\": \"" + ioHex(raw) + "\", \"fast\": " + fast + ", \"ops\": "
                + r.ops + "}");
            if(deflated.length > 8){
                byte[] shortened = Arrays.copyOf(deflated, deflated.length / 2);
                r = new IoReader(new java.util.zip.InflaterInputStream(new java.io.ByteArrayInputStream(shortened)));
                r.readFully(raw.length);
                zlib.add("{\"hex\": \"" + ioHex(shortened) + "\", \"ops\": " + r.ops + "}");
                byte[] corrupt = deflated.clone();
                corrupt[1] ^= 0x01;
                r = new IoReader(new java.util.zip.InflaterInputStream(new java.io.ByteArrayInputStream(corrupt)));
                r.i();
                zlib.add("{\"hex\": \"" + ioHex(corrupt) + "\", \"ops\": " + r.ops + "}");
            }
        }
        IoReader empty = new IoReader(new java.util.zip.InflaterInputStream(new java.io.ByteArrayInputStream(new byte[0])));
        empty.read();
        zlib.add("{\"hex\": \"\", \"ops\": " + empty.ops + "}");

        // SHA-256 at the edges of its 64-byte blocks, and of more.
        StringJoiner sha = new StringJoiner(",\n", "[\n", "\n]");
        java.security.MessageDigest digest = java.security.MessageDigest.getInstance("SHA-256");
        for(int n : new int[]{0, 1, 3, 31, 54, 55, 56, 57, 63, 64, 65, 100, 119, 120, 127, 128, 129, 1000, 4097}){
            byte[] bytes = new byte[n];
            for(int k = 0; k < n; k++) bytes[k] = (byte)(n < 200 ? k * 31 + 7 : rand.nextInt());
            sha.add("{\"hex\": \"" + ioHex(bytes) + "\", \"digest\": \"" + ioHex(arc.util.io.Streams.sha256(bytes)) + "\"}");
            if(!Arrays.equals(digest.digest(bytes), arc.util.io.Streams.sha256(bytes))) throw new IllegalStateException("sha256");
        }

        // copyProgress: each report, as float bits, for inputs read in pieces of bufferSize.
        StringJoiner progress = new StringJoiner(",\n", "[\n", "\n]");
        for(int[] c : new int[][]{{0, 4, 10}, {10, 4, 10}, {10, 3, 7}, {1000, 64, 999}, {77, 10, 0}, {9, 100, 9}}){
            StringJoiner got = new StringJoiner(", ", "[", "]");
            arc.util.io.Streams.copyProgress(new java.io.ByteArrayInputStream(new byte[c[0]]), new java.io.ByteArrayOutputStream(), c[2], c[1],
                p -> got.add(Long.toString(Float.floatToRawIntBits(p) & 0xffffffffL)));
            progress.add("{\"length\": " + c[0] + ", \"bufferSize\": " + c[1] + ", \"totalLength\": " + c[2] + ", \"progress\": " + got + "}");
        }

        return "{\"writes\": " + writes + ",\n\"reads\": " + reads + ",\n\"zlib\": " + zlib + ",\n\"sha256\": " + sha
            + ",\n\"progress\": " + progress + "}\n";
    }

    /** A random char for a string: mostly ASCII, some of each UTF-8 length, NUL and surrogates. */
    static int ioUnit(Rand rand){
        switch(rand.random(0, 7)){
            case 0: return 0;
            case 1: return rand.random(0x80, 0x7ff);
            case 2: return rand.random(0x800, 0xffff);
            case 3: return rand.random(0xd800, 0xdfff);
            default: return rand.random(0x20, 0x7e);
        }
    }

    static int[] ioGrow(int[] a, int v){
        int[] b = Arrays.copyOf(a, a.length + 1);
        b[a.length] = v;
        return b;
    }

    static String ioRepeat(String s, int n){
        StringBuilder b = new StringBuilder(s.length() * n);
        for(int i = 0; i < n; i++) b.append(s);
        return b.toString();
    }

    static final char[] IO_HEX = "0123456789abcdef".toCharArray();

    static String ioHex(byte[] b){
        char[] out = new char[b.length * 2];
        for(int i = 0; i < b.length; i++){
            out[2 * i] = IO_HEX[(b[i] >> 4) & 15];
            out[2 * i + 1] = IO_HEX[b[i] & 15];
        }
        return new String(out);
    }

    static String ioStr(String s){
        if(s == null) return "null";
        StringBuilder b = new StringBuilder("\"");
        for(int i = 0; i < s.length(); i++){
            char c = s.charAt(i);
            if(c == '"' || c == '\\') b.append('\\').append(c);
            else if(c < 0x20 || c >= 0x7f) b.append(String.format("\\u%04x", (int)c));
            else b.append(c);
        }
        return b.append('"').toString();
    }

    static String ioErr(Throwable e){
        if(e.getCause() != null && e.getMessage() != null && e.getMessage().equals(e.getCause().toString())) return ioErr(e.getCause());
        if(e instanceof NullPointerException) return "NullPointerException";
        return e.getClass().getSimpleName() + (e.getMessage() == null ? "" : ": " + e.getMessage());
    }

    static String ioFloat(float f){
        return Long.toString(Float.floatToRawIntBits(f) & 0xffffffffL);
    }

    /** A string argument: "s", or for a long one "parts", its runs of one char as [char, count]; nothing for null. */
    static String ioString(String s){
        if(s == null) return "";
        if(s.length() <= 200) return ", \"s\": " + ioStr(s);
        StringJoiner parts = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < s.length();){
            int j = i;
            while(j < s.length() && s.charAt(j) == s.charAt(i)) j++;
            parts.add("[" + ioStr(s.substring(i, i + 1)) + ", " + (j - i) + "]");
            i = j;
        }
        return ", \"parts\": " + parts;
    }

    interface IoBody{
        void run() throws Exception;
    }

    interface IoResult{
        String run() throws Exception;
    }

    /** A write script: Writes over a DataOutputStream over a ReusableByteOutStream, each call recorded. */
    static final class IoWriter{
        final int capacity;
        final arc.util.io.ReusableByteOutStream out;
        final java.io.DataOutputStream dos;
        final arc.util.io.Writes w;
        final StringJoiner ops = new StringJoiner(",\n ", "[", "]");
        /** The reads that read back what each call wrote (nothing for one that threw). */
        final List<String> mirror = new ArrayList<>();

        IoWriter(int capacity){
            this.capacity = capacity;
            out = capacity < 0 ? new arc.util.io.ReusableByteOutStream() : new arc.util.io.ReusableByteOutStream(capacity);
            dos = new java.io.DataOutputStream(out);
            w = new arc.util.io.Writes(dos);
        }

        void op(String json, String read, IoBody body){
            String error = null;
            try{
                body.run();
                if(read != null) mirror.add(read);
            }catch(Exception e){
                error = ioErr(e);
            }
            ops.add("{\"op\": " + json + ", \"size\": " + dos.size() + ", \"count\": " + out.size() + ", \"cap\": "
                + out.getBytes().length + (error == null ? "" : ", \"error\": " + ioStr(error)) + "}");
        }

        void i(int v){ op("\"i\", \"i\": " + v, "i", () -> w.i(v)); }
        void s(int v){ op("\"s\", \"i\": " + v, "s", () -> w.s(v)); }
        void b(int v){ op("\"b\", \"i\": " + v, "b", () -> w.b(v)); }
        void l(long v){ op("\"l\", \"j\": " + hex(v), "l", () -> w.l(v)); }
        void f(float v){ op("\"f\", \"f\": " + ioFloat(v), "f", () -> w.f(v)); }
        void d(double v){ op("\"d\", \"d\": " + hex(Double.doubleToRawLongBits(v)), "d", () -> w.d(v)); }
        void bool(boolean v){ op("\"bool\", \"z\": " + v, "bool", () -> w.bool(v)); }
        void str(String v){ op("\"str\"" + ioString(v), "str", () -> w.str(v)); }
        void bArray(byte[] v){ op("\"bArray\", \"hex\": \"" + ioHex(v) + "\"", "bLen " + v.length, () -> w.b(v)); }
        void bRange(byte[] v, int off, int len){
            op("\"bRange\", \"hex\": \"" + ioHex(v) + "\", \"off\": " + off + ", \"len\": " + len, "bLen " + len, () -> w.b(v, off, len));
        }
        void write(int v){ op("\"write\", \"i\": " + v, "readByte", () -> dos.write(v)); }
        void writeArray(byte[] v){ op("\"writeArray\", \"hex\": \"" + ioHex(v) + "\"", "readFully " + v.length, () -> dos.write(v)); }
        void writeRange(byte[] v, int off, int len){
            op("\"writeRange\", \"hex\": \"" + ioHex(v) + "\", \"off\": " + off + ", \"len\": " + len, "readFully " + len,
                () -> dos.write(v, off, len));
        }
        void writeBoolean(boolean v){ op("\"writeBoolean\", \"z\": " + v, "readBoolean", () -> dos.writeBoolean(v)); }
        void writeByte(int v){ op("\"writeByte\", \"i\": " + v, "readUnsignedByte", () -> dos.writeByte(v)); }
        void writeShort(int v){ op("\"writeShort\", \"i\": " + v, "readUnsignedShort", () -> dos.writeShort(v)); }
        void writeChar(int v){ op("\"writeChar\", \"i\": " + v, "readChar", () -> dos.writeChar(v)); }
        void writeInt(int v){ op("\"writeInt\", \"i\": " + v, "readInt", () -> dos.writeInt(v)); }
        void writeLong(long v){ op("\"writeLong\", \"j\": " + hex(v), "readLong", () -> dos.writeLong(v)); }
        void writeFloat(float v){ op("\"writeFloat\", \"f\": " + ioFloat(v), "readFloat", () -> dos.writeFloat(v)); }
        void writeDouble(double v){
            op("\"writeDouble\", \"d\": " + hex(Double.doubleToRawLongBits(v)), "readDouble", () -> dos.writeDouble(v));
        }
        void writeBytes(String v){ op("\"writeBytes\"" + ioString(v), "readFully " + v.length(), () -> dos.writeBytes(v)); }
        void writeChars(String v){ op("\"writeChars\"" + ioString(v), "readFully " + 2 * v.length(), () -> dos.writeChars(v)); }
        void writeUTF(String v){ op("\"writeUTF\"" + ioString(v), "readUTF", () -> dos.writeUTF(v)); }
        void flush(){ op("\"flush\"", null, () -> dos.flush()); }
        void reset(){
            op("\"reset\"", null, () -> out.reset());
            mirror.clear();
        }

        String done(){
            byte[] bytes = out.toByteArray();
            String result;
            if(bytes.length <= 4096){
                result = "\"hex\": \"" + ioHex(bytes) + "\"";
            }else{
                try{
                    result = "\"length\": " + bytes.length + ", \"sha256\": \""
                        + ioHex(java.security.MessageDigest.getInstance("SHA-256").digest(bytes)) + "\"";
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
            }
            return "{\"capacity\": " + capacity + ", \"ops\": " + ops + ", " + result + "}";
        }
    }

    static void ioRandomWrite(IoWriter w, Rand rand, int[] ints, long[] longs, float[] floats, double[] doubles,
        String[] strings, byte[] bytes){
        int i = ints[rand.random(0, ints.length - 1)];
        switch(rand.random(0, 23)){
            case 0: w.i(i); break;
            case 1: w.s(i); break;
            case 2: w.b(i); break;
            case 3: w.l(longs[rand.random(0, longs.length - 1)]); break;
            case 4: w.f(floats[rand.random(0, floats.length - 1)]); break;
            case 5: w.d(doubles[rand.random(0, doubles.length - 1)]); break;
            case 6: w.bool(rand.chance(0.5)); break;
            case 7: w.str(strings[rand.random(0, strings.length - 1)]); break;
            case 8: w.bArray(Arrays.copyOf(bytes, rand.random(0, bytes.length))); break;
            case 9: w.bRange(bytes, rand.random(-1, 9), rand.random(-1, 9)); break;
            case 10: w.write(i); break;
            case 11: w.writeArray(Arrays.copyOf(bytes, rand.random(0, bytes.length))); break;
            case 12: w.writeRange(bytes, rand.random(-1, 9), rand.random(-1, 9)); break;
            case 13: w.writeBoolean(rand.chance(0.5)); break;
            case 14: w.writeByte(i); break;
            case 15: w.writeShort(i); break;
            case 16: w.writeChar(i); break;
            case 17: w.writeInt(i); break;
            case 18: w.writeLong(longs[rand.random(0, longs.length - 1)]); break;
            case 19: w.writeFloat(floats[rand.random(0, floats.length - 1)]); break;
            case 20: w.writeDouble(doubles[rand.random(0, doubles.length - 1)]); break;
            case 21: w.writeBytes(strings[rand.random(0, strings.length - 1)]); break;
            case 22: w.writeChars(strings[rand.random(0, strings.length - 1)]); break;
            default: w.writeUTF(strings[rand.random(0, strings.length - 1)]); w.flush();
        }
    }

    /** A read script: Reads over a DataInputStream over a CounterInputStream over a stream, each call recorded. */
    static final class IoReader{
        final arc.util.io.ReusableByteInStream in;
        final arc.util.io.CounterInputStream counter;
        final java.io.DataInputStream dis;
        final arc.util.io.Reads r;
        final StringJoiner ops = new StringJoiner(",\n ", "[", "]");
        final String head;

        IoReader(byte[] bytes, int off, int len){
            in = new arc.util.io.ReusableByteInStream();
            if(off < 0) in.setBytes(bytes);
            else in.setBytes(bytes, off, len);
            head = "{\"hex\": \"" + ioHex(bytes) + "\"" + (off < 0 ? "" : ", \"off\": " + off + ", \"len\": " + len);
            counter = new arc.util.io.CounterInputStream(in);
            dis = new java.io.DataInputStream(counter);
            r = new arc.util.io.Reads(dis);
        }

        IoReader(java.io.InputStream stream){
            in = null;
            head = null;
            counter = new arc.util.io.CounterInputStream(stream);
            dis = new java.io.DataInputStream(counter);
            r = new arc.util.io.Reads(dis);
        }

        void op(String json, IoResult body){
            String out = null, error = null;
            try{
                out = body.run();
            }catch(Exception e){
                error = ioErr(e);
            }
            ops.add("{\"op\": " + json + (out == null ? "" : ", \"out\": " + out) + ", \"count\": " + counter.count
                + (in == null ? "" : ", \"left\": " + in.available() + ", \"pos\": " + in.position())
                + (error == null ? "" : ", \"error\": " + ioStr(error)) + "}");
        }

        static String bytes(byte[] b){
            return "\"" + ioHex(b) + "\"";
        }

        void checkEOF(){ op("\"checkEOF\"", () -> Integer.toString(r.checkEOF())); }
        void l(){ op("\"l\"", () -> hex(r.l())); }
        void i(){ op("\"i\"", () -> Integer.toString(r.i())); }
        void s(){ op("\"s\"", () -> Integer.toString(r.s())); }
        void us(){ op("\"us\"", () -> Integer.toString(r.us())); }
        void b(){ op("\"b\"", () -> Integer.toString(r.b())); }
        void bLen(int n){ op("\"bLen\", \"n\": " + n, () -> bytes(r.b(n))); }
        void bArr(int n){ op("\"bArr\", \"n\": " + n, () -> bytes(r.b(new byte[n]))); }
        void bRange(int n, int off, int len){
            op("\"bRange\", \"n\": " + n + ", \"off\": " + off + ", \"len\": " + len, () -> bytes(r.b(new byte[n], off, len)));
        }
        void ub(){ op("\"ub\"", () -> Integer.toString(r.ub())); }
        void bool(){ op("\"bool\"", () -> Boolean.toString(r.bool())); }
        void f(){ op("\"f\"", () -> ioFloat(r.f())); }
        void d(){ op("\"d\"", () -> hex(Double.doubleToRawLongBits(r.d()))); }
        void str(){ op("\"str\"", () -> ioStr(r.str())); }
        void strMax(int max){ op("\"strMax\", \"n\": " + max, () -> ioStr(r.str(max))); }
        void skip(int n){ op("\"skip\", \"n\": " + n, () -> { r.skip(n); return null; }); }
        void read(){ op("\"read\"", () -> Integer.toString(dis.read())); }
        void readArr(int n){
            op("\"readArr\", \"n\": " + n, () -> {
                byte[] b = new byte[n];
                int got = dis.read(b);
                return "[" + got + ", " + bytes(b) + "]";
            });
        }
        void readRange(int n, int off, int len){
            op("\"readRange\", \"n\": " + n + ", \"off\": " + off + ", \"len\": " + len, () -> {
                byte[] b = new byte[n];
                int got = dis.read(b, off, len);
                return "[" + got + ", " + bytes(b) + "]";
            });
        }
        void readFully(int n){
            op("\"readFully\", \"n\": " + n, () -> {
                byte[] b = new byte[n];
                dis.readFully(b);
                return bytes(b);
            });
        }
        void readFullyRange(int n, int off, int len){
            op("\"readFullyRange\", \"n\": " + n + ", \"off\": " + off + ", \"len\": " + len, () -> {
                byte[] b = new byte[n];
                dis.readFully(b, off, len);
                return bytes(b);
            });
        }
        void skipBytes(int n){ op("\"skipBytes\", \"n\": " + n, () -> Integer.toString(dis.skipBytes(n))); }
        void skipStream(int n){ op("\"skipStream\", \"n\": " + n, () -> Long.toString(dis.skip(n))); }
        void readBoolean(){ op("\"readBoolean\"", () -> Boolean.toString(dis.readBoolean())); }
        void readByte(){ op("\"readByte\"", () -> Integer.toString(dis.readByte())); }
        void readUnsignedByte(){ op("\"readUnsignedByte\"", () -> Integer.toString(dis.readUnsignedByte())); }
        void readShort(){ op("\"readShort\"", () -> Integer.toString(dis.readShort())); }
        void readUnsignedShort(){ op("\"readUnsignedShort\"", () -> Integer.toString(dis.readUnsignedShort())); }
        void readChar(){ op("\"readChar\"", () -> Integer.toString(dis.readChar())); }
        void readInt(){ op("\"readInt\"", () -> Integer.toString(dis.readInt())); }
        void readLong(){ op("\"readLong\"", () -> hex(dis.readLong())); }
        void readFloat(){ op("\"readFloat\"", () -> ioFloat(dis.readFloat())); }
        void readDouble(){ op("\"readDouble\"", () -> hex(Double.doubleToRawLongBits(dis.readDouble()))); }
        void readUTF(){ op("\"readUTF\"", () -> ioStr(dis.readUTF())); }
        void available(){ op("\"available\"", () -> Integer.toString(dis.available())); }
        void mark(){ op("\"mark\"", () -> { dis.mark(100); return null; }); }
        void reset(){ op("\"reset\"", () -> { dis.reset(); return null; }); }

        /** The read a write script's call names ("bLen 8" takes its argument). */
        void mirror(String op){
            String[] parts = op.split(" ");
            int n = parts.length > 1 ? Integer.parseInt(parts[1]) : 5;
            switch(parts[0]){
                case "i": i(); break;
                case "s": s(); break;
                case "b": b(); break;
                case "l": l(); break;
                case "f": f(); break;
                case "d": d(); break;
                case "bool": bool(); break;
                case "str": str(); break;
                case "us": us(); break;
                case "ub": ub(); break;
                case "bLen": bLen(n); break;
                case "readByte": readByte(); break;
                case "readFully": readFully(n); break;
                case "readBoolean": readBoolean(); break;
                case "readUnsignedByte": readUnsignedByte(); break;
                case "readShort": readShort(); break;
                case "readUnsignedShort": readUnsignedShort(); break;
                case "readChar": readChar(); break;
                case "readInt": readInt(); break;
                case "readLong": readLong(); break;
                case "readFloat": readFloat(); break;
                case "readDouble": readDouble(); break;
                case "readUTF": readUTF(); break;
                default: throw new IllegalArgumentException(op);
            }
        }

        String done(){
            return head + ", \"ops\": " + ops + "}";
        }
    }

    static void ioRandomRead(IoReader r, Rand rand){
        int n = rand.random(0, 6);
        switch(rand.random(0, 36)){
            case 0: r.checkEOF(); break;
            case 1: r.l(); break;
            case 2: r.i(); break;
            case 3: r.s(); break;
            case 4: r.us(); break;
            case 5: r.b(); break;
            case 6: r.bLen(rand.random(-1, 6)); break;
            case 7: r.bArr(n); break;
            case 8: r.bRange(n, rand.random(-1, 7), rand.random(-1, 7)); break;
            case 9: r.ub(); break;
            case 10: r.bool(); break;
            case 11: r.f(); break;
            case 12: r.d(); break;
            case 13: r.str(); break;
            case 14: r.strMax(rand.random(-1, 8)); break;
            case 15: r.skip(rand.random(-2, 8)); break;
            case 16: r.read(); break;
            case 17: r.readArr(n); break;
            case 18: r.readRange(n, rand.random(-1, 7), rand.random(-1, 7)); break;
            case 19: r.readFully(n); break;
            case 20: r.readFullyRange(n, rand.random(-1, 7), rand.random(-1, 7)); break;
            case 21: r.skipBytes(rand.random(-2, 8)); break;
            case 22: r.skipStream(rand.random(-2, 8)); break;
            case 23: r.readBoolean(); break;
            case 24: r.readByte(); break;
            case 25: r.readUnsignedByte(); break;
            case 26: r.readShort(); break;
            case 27: r.readUnsignedShort(); break;
            case 28: r.readChar(); break;
            case 29: r.readInt(); break;
            case 30: r.readLong(); break;
            case 31: r.readFloat(); break;
            case 32: r.readDouble(); break;
            case 33: r.readUTF(); break;
            case 34: r.available(); break;
            case 35: r.mark(); break;
            default: r.reset();
        }
    }

    static String circle(){
        Calls c = new Calls();
        List<Circle> cs = new ArrayList<>(Arrays.asList(new Circle(0, 0, 1), new Circle(0, 0, 1), new Circle(2, 0, 1),
            new Circle(0, 0, 2), new Circle(), new Circle(0.5f, 0.5f, 0.5f), new Circle(-3, 4, 5), new Circle(1, 1, -1),
            new Circle(-0f, 0f, 0.25f), new Circle(Float.NaN, 0, 1), new Circle(0, 0, Float.POSITIVE_INFINITY),
            new Circle(1e30f, -1e30f, 1e20f), new Circle(0.1f, 0.2f, 0.3f), new Circle(0, 0.1f, 0.2f),
            new Circle(1.1f, 2.2f, 1.1f)));
        Random r = new Random(41);
        for(int i = 0; i < 10; i++) cs.add(new Circle((r.nextInt(41) - 20) / 4f, (r.nextInt(41) - 20) / 4f, (r.nextInt(33) - 4) / 4f));
        List<Circle> others = Arrays.asList(cs.get(0), cs.get(2), cs.get(3), cs.get(5), cs.get(6), cs.get(8), cs.get(13), cs.get(17));
        List<Vec2> points = Arrays.asList(new Vec2(0, 0), new Vec2(0, 1), new Vec2(0, 2), new Vec2(0.5f, -0.5f),
            new Vec2(3, 4), new Vec2(-1.25f, 2.75f), new Vec2(Float.NaN, 0), new Vec2(1e30f, -0f), new Vec2(0, 0.3f));
        float[] radii = {0f, 1f, -1f, 2.5f, 1e-3f};
        for(Circle a : cs){
            c.on("toString", "C>S", new Circle(a), new Circle(a), Circle::toString);
            c.on("hashCode", "C>I", new Circle(a), new Circle(a), Circle::hashCode);
            c.on("circumference", "C>F", new Circle(a), new Circle(a), Circle::circumference);
            c.on("area", "C>F", new Circle(a), new Circle(a), Circle::area);
            c.on("equals", "CC>Z", new Circle(a), new Circle(a), q -> q.equals(new Circle(a)), new Circle(a));
            for(Circle o : others){
                c.on("set", "CC>C", new Circle(a), new Circle(a), q -> q.set(o), new Circle(o));
                c.on("contains", "CC>Z", new Circle(a), new Circle(a), q -> q.contains(o), new Circle(o));
                c.on("overlaps", "CC>Z", new Circle(a), new Circle(a), q -> q.overlaps(o), new Circle(o));
                c.on("equals", "CC>Z", new Circle(a), new Circle(a), q -> q.equals(o), new Circle(o));
            }
            for(int i = 0; i < points.size(); i++){
                Vec2 p = points.get(i), e = points.get((i + 3) % points.size());
                float f = radii[i % radii.length];
                c.on("contains", "CFF>Z", new Circle(a), new Circle(a), q -> q.contains(p.x, p.y), p.x, p.y);
                c.on("contains", "CV>Z", new Circle(a), new Circle(a), q -> q.contains(p), p.cpy());
                c.on("setPosition", "CFF>C", new Circle(a), new Circle(a), q -> q.setPosition(p.x, p.y), p.x, p.y);
                c.on("setPosition", "CV>C", new Circle(a), new Circle(a), q -> q.setPosition(p), p.cpy());
                c.on("set", "CFFF>C", new Circle(a), new Circle(a), q -> q.set(p.x, p.y, f), p.x, p.y, f);
                c.on("set", "CVF>C", new Circle(a), new Circle(a), q -> q.set(p, f), p.cpy(), f);
                c.on("set", "CVV>C", new Circle(a), new Circle(a), q -> q.set(p, e), p.cpy(), e.cpy());
            }
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    /**
     * Calls as Calls records them, with types more: Y a Color ([r, g, b, a] in bits, or null), O a Color[] (an array of
     * Y), L a byte[] (its signed values), H a Throwable (throwableJson), a a String[] (an array of strings), q an
     * Iterable of strings (as a), and g the Object[] of a format call (formatArgJson). An S argument may be null,
     * written {"null": true} (a JSON null would leave a hole in the arguments); a null result is null. color() and
     * strings() record through it.
     */
    static final class TypedCalls{
        final StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");

        void call(String fn, String sig, Object result, Object... args){
            String[] parts = sig.split(">", -1);
            if(parts[0].length() != args.length) throw new IllegalArgumentException(fn + ": " + sig);
            out.add("{\"fn\": \"" + fn + "\", \"sig\": \"" + sig + "\", \"args\": " + args(parts[0], args) + ", \"out\": "
                + encode(parts[1].charAt(0), result) + "}");
        }

        void attempt(String fn, String sig, Calls.Attempt f, Object... args){
            Object result;
            try{
                result = f.get();
            }catch(RuntimeException e){
                out.add("{\"fn\": \"" + fn + "\", \"sig\": \"" + sig + "\", \"args\": " + args(sig.split(">", -1)[0], args)
                    + ", \"error\": \"" + e.getClass().getSimpleName() + "\"}");
                return;
            }
            call(fn, sig, result, args);
        }

        /** An instance method: before is the receiver as it was (a copy), and op runs on receiver. */
        <T> void on(String fn, String sig, T before, T receiver, Calls.Op<T> op, Object... rest){
            Object[] args = new Object[rest.length + 1];
            args[0] = before;
            System.arraycopy(rest, 0, args, 1, rest.length);
            attempt(fn, sig, () -> op.apply(receiver), args);
        }

        static String args(String types, Object[] args){
            StringJoiner a = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < args.length; i++){
                a.add(types.charAt(i) == 'S' && args[i] == null ? "{\"null\": true}" : encode(types.charAt(i), args[i]));
            }
            return a.toString();
        }

        static String encode(char type, Object v){
            switch(type){
                case 'Y':{
                    if(v == null) return "null";
                    arc.graphics.Color c = (arc.graphics.Color)v;
                    return "[" + Calls.bits(c.r) + ", " + Calls.bits(c.g) + ", " + Calls.bits(c.b) + ", " + Calls.bits(c.a) + "]";
                }
                case 'O':{
                    StringJoiner j = new StringJoiner(", ", "[", "]");
                    for(arc.graphics.Color c : (arc.graphics.Color[])v) j.add(encode('Y', c));
                    return j.toString();
                }
                case 'L': return v == null ? "null" : Arrays.toString((byte[])v);
                case 'H': return throwableJson((Throwable)v);
                case 'a':{
                    StringJoiner j = new StringJoiner(", ", "[", "]");
                    for(String s : (String[])v) j.add(encode('S', s));
                    return j.toString();
                }
                case 'q':{
                    StringJoiner j = new StringJoiner(", ", "[", "]");
                    for(Object s : (Iterable<?>)v) j.add(encode('S', (String)s));
                    return j.toString();
                }
                case 'g':{
                    StringJoiner j = new StringJoiner(", ", "[", "]");
                    for(Object o : (Object[])v) j.add(formatArgJson(o));
                    return j.toString();
                }
                case 'S': return v == null ? "null" : jsonString((String)v);
                default: return Calls.encode(type, v);
            }
        }

        /** Calls.encode's string, but a surrogate that isn't half of a pair is a \\u escape, so the file stays UTF-8. */
        static String jsonString(String s){
            StringBuilder b = new StringBuilder("\"");
            for(int i = 0; i < s.length(); i++){
                char ch = s.charAt(i);
                boolean paired = Character.isHighSurrogate(ch) && i + 1 < s.length() && Character.isLowSurrogate(s.charAt(i + 1))
                    || Character.isLowSurrogate(ch) && i > 0 && Character.isHighSurrogate(s.charAt(i - 1));
                if(ch == '"' || ch == '\\') b.append('\\');
                if(ch < 0x20 || Character.isSurrogate(ch) && !paired) b.append(String.format("\\u%04x", (int)ch));
                else b.append(ch);
            }
            return b.append('"').toString();
        }

        /** Java's Deflater's bytes for in, as Strings.deflate writes them for a string's. */
        static byte[] deflateBytes(byte[] in){
            java.util.zip.Deflater deflater = new java.util.zip.Deflater();
            deflater.setInput(in);
            deflater.finish();
            java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
            byte[] buffer = new byte[1024];
            while(!deflater.finished()) out.write(buffer, 0, deflater.deflate(buffer));
            deflater.end();
            return out.toByteArray();
        }
    }

    /**
     * A Throwable as {"class": its class's name, "message": getMessage() or null, "trace": [[class, method, file or null,
     * line], ...], "cause": the cause's or null}.
     */
    static String throwableJson(Throwable e){
        if(e == null) return "null";
        StringJoiner trace = new StringJoiner(", ", "[", "]");
        for(StackTraceElement s : e.getStackTrace()){
            trace.add("[" + Calls.encode('S', s.getClassName()) + ", " + Calls.encode('S', s.getMethodName()) + ", "
                + (s.getFileName() == null ? "null" : Calls.encode('S', s.getFileName())) + ", " + s.getLineNumber() + "]");
        }
        return "{\"class\": " + Calls.encode('S', e.getClass().getName()) + ", \"message\": "
            + (e.getMessage() == null ? "null" : Calls.encode('S', e.getMessage())) + ", \"trace\": " + trace + ", \"cause\": "
            + throwableJson(e.getCause()) + "}";
    }

    /** One argument of a format call: a string, an int, a boolean, or {"null"}, {"float"}, {"ints"}, {"array"}, {"color"}. */
    static String formatArgJson(Object o){
        if(o == null) return "{\"null\": true}";
        if(o instanceof String s) return Calls.encode('S', s);
        if(o instanceof Integer || o instanceof Boolean) return o.toString();
        if(o instanceof Float f) return "{\"float\": " + Calls.bits(f) + "}";
        if(o instanceof int[] a) return "{\"ints\": " + Arrays.toString(a) + "}";
        if(o instanceof arc.graphics.Color c) return "{\"color\": " + TypedCalls.encode('Y', c) + "}";
        if(o instanceof Object[] a){
            StringJoiner j = new StringJoiner(", ", "[", "]");
            for(Object e : a) j.add(formatArgJson(e));
            return "{\"array\": " + j + "}";
        }
        throw new IllegalArgumentException("format argument " + o);
    }

    /** A Throwable for the error helpers' vectors, of a nested class. */
    static class NestedProblemException extends RuntimeException{
        NestedProblemException(String message, Throwable cause){
            super(message, cause);
        }
    }

    /** A Color with the given components, unclamped, as Java's fields can hold them. */
    static arc.graphics.Color rawColor(float r, float g, float b, float a){
        arc.graphics.Color c = new arc.graphics.Color();
        c.r = r;
        c.g = g;
        c.b = b;
        c.a = a;
        return c;
    }

    /**
     * Arc's Color: its statics, each method on the named colors, random ones, and ones Java's fields can hold but the
     * constructors clamp away (out of range, -0, NaN, the infinities, the edges of each 0-255 step), with floats and
     * ints at and around their edges. "calls" are Color's; "colors" are Colors' in order (its keys, lookups, a put, a
     * reset), as one script against the shared map.
     */
    /**
     * Pal's colors, by field, and every Team's id, name, color, palette, palettei, hasPalette and ignoreUnitCap. Team's
     * static block draws the 249 placeholder teams' colors from Mathf.rand, seeded 8.
     */
    static Plane copyPlane(Plane p){
        Plane q = new Plane();
        q.normal.set(p.normal);
        q.d = p.d;
        return q;
    }

    static String plane(){
        Calls c = new Calls();
        List<Vec3> points = Arrays.asList(new Vec3(), new Vec3(1f, 0f, 0f), new Vec3(0f, 1f, 0f), new Vec3(0f, 0f, 1f),
            new Vec3(3f, 4f, 12f), new Vec3(-2.5f, 7.25f, 0.125f), new Vec3(0.6f, 0.8f, 0f), new Vec3(1e-3f, -1e-3f, 1e-3f),
            new Vec3(Float.NaN, 1f, 2f), new Vec3(-0f, 5f, -0f), new Vec3(1000.75f, -12345.678f, 0.1f));
        List<Plane> planes = new ArrayList<>();
        planes.add(new Plane());
        planes.add(new Plane(new Vec3(0f, 1f, 0f), 0f));
        planes.add(new Plane(new Vec3(1f, 2f, 3f), -1.5f));
        planes.add(new Plane(new Vec3(0f, 0f, 0f), 2f));
        planes.add(new Plane(new Vec3(0.6f, 0.8f, 0f), new Vec3(3f, 4f, 12f)));
        planes.add(new Plane(new Vec3(1f, 0f, 0f), new Vec3(0f, 1f, 0f), new Vec3(0f, 0f, 1f)));
        planes.add(new Plane(new Vec3(1f, 1f, 1f), new Vec3(2f, 1f, 1f), new Vec3(1f, 2f, 1f)));
        Plane raw = new Plane();
        raw.set(2f, 0f, 0f, -4f); // not normalized: set(nx, ny, nz, d) keeps it as given
        planes.add(raw);
        float[] fs = {0f, 1f, -1f, 0.5f, -0f, 90f, 1e-6f, Float.NaN};

        c.call("new", ">Y", new Plane());
        for(Vec3 n : points){
            for(float f : fs){
                c.call("new", "TF>Y", new Plane(n, f), n.cpy(), f);
            }
            for(Vec3 p : points){
                c.call("new", "TT>Y", new Plane(n, p), n.cpy(), p.cpy());
            }
        }
        for(int i = 0; i < points.size(); i++){
            Vec3 a = points.get(i), b = points.get((i + 3) % points.size()), d = points.get((i + 7) % points.size());
            c.call("new", "TTT>Y", new Plane(a, b, d), a.cpy(), b.cpy(), d.cpy());
        }
        for(Plane a : planes){
            c.on("toString", "Y>S", copyPlane(a), copyPlane(a), Plane::toString);
            c.on("getNormal", "Y>T", copyPlane(a), copyPlane(a), Plane::getNormal);
            c.on("getD", "Y>F", copyPlane(a), copyPlane(a), Plane::getD);
            for(Plane o : planes){
                c.on("set", "YY>Y", copyPlane(a), copyPlane(a), q -> {
                    q.set(o);
                    return q;
                }, copyPlane(o));
            }
            for(Vec3 p : points){
                c.on("distance", "YT>F", copyPlane(a), copyPlane(a), q -> q.distance(p), p.cpy());
                c.on("testPoint", "YT>S", copyPlane(a), copyPlane(a), q -> q.testPoint(p).name(), p.cpy());
                c.on("testPoint", "YFFF>S", copyPlane(a), copyPlane(a), q -> q.testPoint(p.x, p.y, p.z).name(), p.x, p.y, p.z);
                c.on("isFrontFacing", "YT>Z", copyPlane(a), copyPlane(a), q -> q.isFrontFacing(p), p.cpy());
                c.on("project", "YT>T", copyPlane(a), copyPlane(a), q -> q.project(p.cpy()), p.cpy());
                c.on("set", "YTT>Y", copyPlane(a), copyPlane(a), q -> {
                    q.set(p, a.normal);
                    return q;
                }, p.cpy(), a.normal.cpy());
            }
            for(int i = 0; i < points.size(); i++){
                Vec3 p1 = points.get(i), p2 = points.get((i + 3) % points.size()), p3 = points.get((i + 7) % points.size());
                c.on("set", "YTTT>Y", copyPlane(a), copyPlane(a), q -> {
                    q.set(p1, p2, p3);
                    return q;
                }, p1.cpy(), p2.cpy(), p3.cpy());
            }
            for(float f : fs){
                c.on("set", "YFFFF>Y", copyPlane(a), copyPlane(a), q -> {
                    q.set(f, a.normal.y, a.normal.z, f);
                    return q;
                }, f, a.normal.y, a.normal.z, f);
                c.on("set", "YFFFFFF>Y", copyPlane(a), copyPlane(a), q -> {
                    q.set(f, a.d, f, a.normal.x, f, a.normal.z);
                    return q;
                }, f, a.d, f, a.normal.x, f, a.normal.z);
            }
        }
        return "{\"calls\": " + c.out + "}\n";
    }

    static String planetGridIds(Object[] items){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(Object item : items){
            if(item == null) j.add("-1");
            else if(item instanceof mindustry.graphics.g3d.PlanetGrid.Ptile t) j.add(Integer.toString(t.id));
            else if(item instanceof mindustry.graphics.g3d.PlanetGrid.Corner cn) j.add(Integer.toString(cn.id));
            else if(item instanceof mindustry.graphics.g3d.PlanetGrid.Edge e) j.add(Integer.toString(e.id));
            else throw new IllegalArgumentException("item " + item);
        }
        return j.toString();
    }

    static String planetGrid(){
        StringJoiner grids = new StringJoiner(",\n", "[\n", "\n]");
        for(int size = 0; size <= 3; size++){
            mindustry.graphics.g3d.PlanetGrid g = mindustry.graphics.g3d.PlanetGrid.create(size);
            StringJoiner tiles = new StringJoiner(",\n", "[\n", "\n]");
            for(var t : g.tiles){
                tiles.add("{\"v\": " + Calls.encode('T', t.v) + ", \"tiles\": " + planetGridIds(t.tiles)
                    + ", \"corners\": " + planetGridIds(t.corners) + ", \"edges\": " + planetGridIds(t.edges)
                    + ", \"text\": " + Calls.encode('S', t.toString()) + "}");
            }
            StringJoiner corners = new StringJoiner(",\n", "[\n", "\n]");
            for(var cn : g.corners){
                corners.add("{\"v\": " + Calls.encode('T', cn.v) + ", \"tiles\": " + planetGridIds(cn.tiles)
                    + ", \"corners\": " + planetGridIds(cn.corners) + ", \"edges\": " + planetGridIds(cn.edges) + "}");
            }
            StringJoiner edges = new StringJoiner(",\n", "[\n", "\n]");
            for(var e : g.edges){
                edges.add("{\"tiles\": " + planetGridIds(e.tiles) + ", \"corners\": " + planetGridIds(e.corners) + "}");
            }
            grids.add("{\"size\": " + size + ", \"tiles\": " + tiles + ", \"corners\": " + corners + ", \"edges\": " + edges + "}");
        }
        var empty = mindustry.graphics.g3d.PlanetGrid.Ptile.empty;
        return "{\"grids\": " + grids + ",\n\"empty\": {\"id\": " + empty.id + ", \"edgeCount\": " + empty.edgeCount
            + ", \"v\": " + Calls.encode('T', empty.v) + ", \"text\": " + Calls.encode('S', empty.toString()) + "}}\n";
    }

    static String tileBitmask(){
        StringJoiner values = new StringJoiner(", ", "[", "]");
        for(int v : mindustry.world.blocks.TileBitmask.values) values.add(Integer.toString(v));
        return "{\"values\": " + values + "}\n";
    }

    static String point2s(Point2[] pts){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(Point2 p : pts) j.add("[" + p.x + ", " + p.y + "]");
        return j.toString();
    }

    static String vec2Bits(Vec2[] vs){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(Vec2 v : vs) j.add("[" + ioFloat(v.x) + ", " + ioFloat(v.y) + "]");
        return j.toString();
    }

    static String edges(){
        StringJoiner sizes = new StringJoiner(",\n", "[", "]");
        for(int size = 1; size <= 16; size++){
            sizes.add("{\"size\": " + size + ", \"edges\": " + point2s(mindustry.world.Edges.getEdges(size))
                + ", \"inside\": " + point2s(mindustry.world.Edges.getInsideEdges(size)) + "}");
        }
        StringJoiner sizeErrors = new StringJoiner(", ", "[", "]");
        for(int size : new int[]{-2, -1, 0, 17, 100}){
            for(int inside = 0; inside <= 1; inside++){
                String error;
                try{
                    if(inside == 0) mindustry.world.Edges.getEdges(size);
                    else mindustry.world.Edges.getInsideEdges(size);
                    error = "none";
                }catch(RuntimeException e){
                    error = e.getClass().getSimpleName() + ": " + e.getMessage();
                }
                sizeErrors.add("{\"size\": " + size + ", \"inside\": " + (inside == 1) + ", \"error\": "
                    + Calls.encode('S', error) + "}");
            }
        }
        StringJoiner polygons = new StringJoiner(",\n", "[", "]");
        for(float radius : new float[]{1f, 1.25f, 1.5f, 1.9f, 2f, 2.5f, 3f, 4.75f, 6f, 9.5f, 11.9f, 12f}){
            polygons.add("{\"radius\": " + ioFloat(radius) + ", \"points\": "
                + vec2Bits(mindustry.world.Edges.getPixelPolygon(radius)) + "}");
        }
        StringJoiner polygonErrors = new StringJoiner(", ", "[", "]");
        for(float radius : new float[]{-1f, 0f, 0.5f, 0.9999f, 12.0001f, 13f}){
            String error;
            try{
                mindustry.world.Edges.getPixelPolygon(radius);
                error = "none";
            }catch(RuntimeException e){
                error = e.getClass().getSimpleName() + ": " + e.getMessage();
            }
            polygonErrors.add("{\"radius\": " + ioFloat(radius) + ", \"error\": " + Calls.encode('S', error) + "}");
        }
        return "{\"sizes\": " + sizes + ",\n\"sizeErrors\": " + sizeErrors + ",\n\"polygons\": " + polygons
            + ",\n\"polygonErrors\": " + polygonErrors + "}\n";
    }

    static void setFieldAny(Object owner, String name, Object value) throws Exception{
        for(Class<?> c = owner.getClass(); c != null; c = c.getSuperclass()){
            try{
                var f = c.getDeclaredField(name);
                f.setAccessible(true);
                f.set(owner, value);
                return;
            }catch(NoSuchFieldException ignored){
            }
        }
        throw new NoSuchFieldException(name);
    }

    static Object getFieldAny(Object owner, String name) throws Exception{
        for(Class<?> c = owner.getClass(); c != null; c = c.getSuperclass()){
            try{
                var f = c.getDeclaredField(name);
                f.setAccessible(true);
                return f.get(owner);
            }catch(NoSuchFieldException ignored){
            }
        }
        throw new NoSuchFieldException(name);
    }

    static String longArrayHex(long[] vs){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(long v : vs) j.add(hex(v));
        return j.toString();
    }

    static String byteHex(byte[] vs){
        StringBuilder b = new StringBuilder("\"");
        for(byte v : vs) b.append(String.format("%02x", v));
        return b.append('"').toString();
    }

    static byte[] writeWrites(java.util.function.Consumer<arc.util.io.Writes> body) throws Exception{
        var bytes = new java.io.ByteArrayOutputStream();
        var w = arc.util.io.Writes.get(new java.io.DataOutputStream(bytes));
        body.accept(w);
        w.close();
        return bytes.toByteArray();
    }

    static String buffers() throws Exception{
        short[] shortVals = {0, 1, -1, 32767, -32768, 12345, -23456};
        float[] timeVals = {0f, -0f, 1f, -1.5f, 123456.75f, -98765.25f, Float.MAX_VALUE, 1.4e-45f,
            Float.POSITIVE_INFINITY, Float.NEGATIVE_INFINITY, Float.NaN, Float.intBitsToFloat(0x7fc00001)};
        StringJoiner tiGet = new StringJoiner(", ", "[", "]"), biGet = new StringJoiner(", ", "[", "]"),
            blGet = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < shortVals.length; i++){
            for(int j = 0; j < timeVals.length; j++){
                short data = shortVals[i], item = shortVals[(i + j) % shortVals.length];
                float t = timeVals[j];
                tiGet.add("{\"data\": " + data + ", \"item\": " + item + ", \"time\": " + ioFloat(t) + ", \"value\": "
                    + hex(mindustry.gen.TimeItem.get(data, item, t)) + "}");
                if(i == j % shortVals.length){
                    biGet.add("{\"item\": " + item + ", \"time\": " + ioFloat(t) + ", \"value\": "
                        + hex(mindustry.gen.BufferItem.get(item, t)) + "}");
                    blGet.add("{\"item\": " + (byte)item + ", \"time\": " + ioFloat(t) + ", \"value\": "
                        + hex(mindustry.gen.BufferItemLegacy.get((byte)item, t)) + "}");
                }
            }
        }
        Rand pick = new Rand(7);
        StringJoiner tiDec = new StringJoiner(", ", "[", "]"), biDec = new StringJoiner(", ", "[", "]"),
            blDec = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < 24; i++){
            long v = pick.nextLong();
            tiDec.add("{\"value\": " + hex(v) + ", \"data\": " + mindustry.gen.TimeItem.data(v) + ", \"item\": "
                + mindustry.gen.TimeItem.item(v) + ", \"time\": " + ioFloat(mindustry.gen.TimeItem.time(v)) + "}");
            biDec.add("{\"value\": " + hex(v) + ", \"item\": " + mindustry.gen.BufferItem.item(v) + ", \"time\": "
                + ioFloat(mindustry.gen.BufferItem.time(v)) + "}");
            blDec.add("{\"value\": " + hex(v) + ", \"item\": " + mindustry.gen.BufferItemLegacy.item(v) + ", \"time\": "
                + ioFloat(mindustry.gen.BufferItemLegacy.time(v)) + "}");
        }
        String structs = "\"timeItem\": {\"get\": " + tiGet + ", \"decode\": " + tiDec + "}, \"bufferItem\": {\"get\": "
            + biGet + ", \"decode\": " + biDec + "}, \"bufferItemLegacy\": {\"get\": " + blGet + ", \"decode\": " + blDec + "}";

        var oldContent = mindustry.Vars.content;
        float oldTime = arc.util.Time.time;
        String itemBufferJson, directionalJson, colorMapperJson;
        try{
            mindustry.Vars.content = new mindustry.core.ContentLoader();
            mindustry.type.Item[] items = {new mindustry.type.Item("vec-alpha"), new mindustry.type.Item("vec-beta"),
                new mindustry.type.Item("vec-gamma")};
            itemBufferJson = itemBufferScripts(items);
            directionalJson = directionalScripts(items);
            colorMapperJson = colorMapperCases();
        }finally{
            mindustry.Vars.content = oldContent;
            arc.util.Time.time = oldTime;
        }
        return "{" + structs + ",\n\"itemBuffer\": " + itemBufferJson + ",\n\"directionalItemBuffer\": "
            + directionalJson + ",\n\"colorMapper\": " + colorMapperJson + "}\n";
    }

    static String itemSnap(mindustry.world.ItemBuffer b) throws Exception{
        return "\"index\": " + intField(b, mindustry.world.ItemBuffer.class, "index") + ", \"buffer\": "
            + longArrayHex((long[])getFieldAny(b, "buffer"));
    }

    static String itemBufferScripts(mindustry.type.Item[] items) throws Exception{
        StringJoiner scripts = new StringJoiner(",\n", "[", "]");
        // {capacity, then steps encoded by hand below}
        for(int script = 0; script < 3; script++){
            int capacity = script == 0 ? 3 : script == 1 ? 1 : 0;
            var b = new mindustry.world.ItemBuffer(capacity);
            StringJoiner steps = new StringJoiner(",\n");
            if(script == 0){
                recordItemSteps(steps, b, items);
            }else if(script == 1){
                arc.util.Time.time = 2f;
                steps.add("{\"op\": \"time\", \"time\": " + ioFloat(2f) + ", " + itemSnap(b) + "}");
                String err = "null";
                try{ b.accept(items[0]); }catch(RuntimeException e){ err = "\"" + e.getClass().getSimpleName() + "\""; }
                steps.add("{\"op\": \"acceptDefault\", \"item\": 0, \"error\": " + err + ", " + itemSnap(b) + "}");
                err = "null";
                try{ b.accept(items[1], (short)7); }catch(RuntimeException e){ err = "\"" + e.getClass().getSimpleName() + "\""; }
                steps.add("{\"op\": \"accept\", \"item\": 1, \"data\": 7, \"error\": " + err + ", " + itemSnap(b) + "}");
                byte[] written = writeWrites(w -> b.write(w));
                steps.add("{\"op\": \"write\", \"bytes\": " + byteHex(written) + ", " + itemSnap(b) + "}");
                for(int into : new int[]{1, 3, 0}){
                    var back = new mindustry.world.ItemBuffer(into);
                    back.read(arc.util.io.Reads.get(new java.io.DataInputStream(new java.io.ByteArrayInputStream(written))));
                    steps.add("{\"op\": \"readInto\", \"capacity\": " + into + ", " + itemSnap(back) + "}");
                }
            }else{
                String err = "null";
                try{ b.accept(items[2], (short)-3); }catch(RuntimeException e){ err = "\"" + e.getClass().getSimpleName() + "\""; }
                steps.add("{\"op\": \"accept\", \"item\": 2, \"data\": -3, \"error\": " + err + ", " + itemSnap(b) + "}");
                err = "null";
                try{ b.remove(); }catch(RuntimeException e){ err = "\"" + e.getClass().getSimpleName() + "\""; }
                steps.add("{\"op\": \"remove\", \"error\": " + err + ", " + itemSnap(b) + "}");
                byte[] written = writeWrites(w -> b.write(w));
                steps.add("{\"op\": \"write\", \"bytes\": " + byteHex(written) + ", " + itemSnap(b) + "}");
                var back = new mindustry.world.ItemBuffer(0);
                back.read(arc.util.io.Reads.get(new java.io.DataInputStream(new java.io.ByteArrayInputStream(written))));
                steps.add("{\"op\": \"readInto\", \"capacity\": 0, " + itemSnap(back) + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    static void recordItemSteps(StringJoiner steps, mindustry.world.ItemBuffer b, mindustry.type.Item[] items) throws Exception{
        steps.add("{\"op\": \"accepts\", \"result\": " + b.accepts() + ", " + itemSnap(b) + "}");
        arc.util.Time.time = 0f;
        var polled = b.poll(1f);
        steps.add("{\"op\": \"poll\", \"time\": " + ioFloat(0f) + ", \"speed\": " + ioFloat(1f) + ", \"result\": "
            + (polled == null ? "null" : Integer.toString(polled.id)) + ", " + itemSnap(b) + "}");
        String err = "null";
        try{ b.remove(); }catch(RuntimeException e){ err = "\"" + e.getClass().getSimpleName() + "\""; }
        steps.add("{\"op\": \"remove\", \"error\": " + err + ", " + itemSnap(b) + "}");
        arc.util.Time.time = 10f;
        steps.add("{\"op\": \"time\", \"time\": " + ioFloat(10f) + ", " + itemSnap(b) + "}");
        b.accept(items[0], (short)5);
        steps.add("{\"op\": \"accept\", \"item\": 0, \"data\": 5, \"error\": null, " + itemSnap(b) + "}");
        b.accept(items[1]);
        steps.add("{\"op\": \"acceptDefault\", \"item\": 1, \"error\": null, " + itemSnap(b) + "}");
        arc.util.Time.time = 20.5f;
        steps.add("{\"op\": \"time\", \"time\": " + ioFloat(20.5f) + ", " + itemSnap(b) + "}");
        b.accept(items[2], (short)-32768);
        steps.add("{\"op\": \"accept\", \"item\": 2, \"data\": -32768, \"error\": null, " + itemSnap(b) + "}");
        steps.add("{\"op\": \"accepts\", \"result\": " + b.accepts() + ", " + itemSnap(b) + "}");
        float[][] polls = {{10f, 1f}, {11f, 1f}, {5f, 1f}, {11f, 0f}, {10f, -1f}};
        for(float[] p : polls){
            arc.util.Time.time = p[0];
            var got = b.poll(p[1]);
            steps.add("{\"op\": \"poll\", \"time\": " + ioFloat(p[0]) + ", \"speed\": " + ioFloat(p[1]) + ", \"result\": "
                + (got == null ? "null" : Integer.toString(got.id)) + ", " + itemSnap(b) + "}");
        }
        b.remove();
        steps.add("{\"op\": \"remove\", \"error\": null, " + itemSnap(b) + "}");
        arc.util.Time.time = 21.5f;
        var got2 = b.poll(1f);
        steps.add("{\"op\": \"poll\", \"time\": " + ioFloat(21.5f) + ", \"speed\": " + ioFloat(1f) + ", \"result\": "
            + (got2 == null ? "null" : Integer.toString(got2.id)) + ", " + itemSnap(b) + "}");
        byte[] written = writeWrites(w -> b.write(w));
        steps.add("{\"op\": \"write\", \"bytes\": " + byteHex(written) + ", " + itemSnap(b) + "}");
        for(int into : new int[]{3, 2, 5}){
            var back = new mindustry.world.ItemBuffer(into);
            back.read(arc.util.io.Reads.get(new java.io.DataInputStream(new java.io.ByteArrayInputStream(written))));
            steps.add("{\"op\": \"readInto\", \"capacity\": " + into + ", " + itemSnap(back) + "}");
        }
    }

    static String dirSnap(mindustry.world.DirectionalItemBuffer b){
        StringJoiner idx = new StringJoiner(", ", "[", "]");
        for(int v : b.indexes) idx.add(Integer.toString(v));
        StringJoiner bufs = new StringJoiner(", ", "[", "]");
        for(long[] arr : b.buffers) bufs.add(longArrayHex(arr));
        return "\"indexes\": " + idx + ", \"buffers\": " + bufs;
    }

    static String directionalScripts(mindustry.type.Item[] items) throws Exception{
        var b = new mindustry.world.DirectionalItemBuffer(2);
        StringJoiner steps = new StringJoiner(",\n");
        arc.util.Time.time = 3f;
        steps.add("{\"op\": \"time\", \"time\": " + ioFloat(3f) + ", " + dirSnap(b) + "}");
        b.accept(0, items[0]);
        steps.add("{\"op\": \"accept\", \"buffer\": 0, \"item\": 0, \"error\": null, " + dirSnap(b) + "}");
        arc.util.Time.time = 4f;
        steps.add("{\"op\": \"time\", \"time\": " + ioFloat(4f) + ", " + dirSnap(b) + "}");
        b.accept(0, items[1]);
        steps.add("{\"op\": \"accept\", \"buffer\": 0, \"item\": 1, \"error\": null, " + dirSnap(b) + "}");
        b.accept(0, items[2]);
        steps.add("{\"op\": \"accept\", \"buffer\": 0, \"item\": 2, \"error\": null, " + dirSnap(b) + "}");
        steps.add("{\"op\": \"accepts\", \"buffer\": 0, \"result\": " + b.accepts(0) + ", " + dirSnap(b) + "}");
        steps.add("{\"op\": \"accepts\", \"buffer\": 1, \"result\": " + b.accepts(1) + ", " + dirSnap(b) + "}");
        String err = "null";
        boolean acc4 = false;
        try{ acc4 = b.accepts(4); }catch(RuntimeException e){ err = "\"" + e.getClass().getSimpleName() + "\""; }
        steps.add("{\"op\": \"accepts\", \"buffer\": 4, \"result\": " + acc4 + ", \"error\": " + err + ", " + dirSnap(b) + "}");
        arc.util.Time.time = -2f;
        steps.add("{\"op\": \"time\", \"time\": " + ioFloat(-2f) + ", " + dirSnap(b) + "}");
        b.accept(3, items[2]);
        steps.add("{\"op\": \"accept\", \"buffer\": 3, \"item\": 2, \"error\": null, " + dirSnap(b) + "}");
        float[][] polls = {{3f, 0.5f}, {3.5f, 0.5f}, {3f, 0f}};
        for(float[] p : polls){
            arc.util.Time.time = p[0];
            var got = b.poll(0, p[1]);
            steps.add("{\"op\": \"poll\", \"buffer\": 0, \"time\": " + ioFloat(p[0]) + ", \"speed\": " + ioFloat(p[1])
                + ", \"result\": " + (got == null ? "null" : Integer.toString(got.id)) + ", " + dirSnap(b) + "}");
        }
        b.remove(0);
        steps.add("{\"op\": \"remove\", \"buffer\": 0, \"error\": null, " + dirSnap(b) + "}");
        arc.util.Time.time = 0f;
        var got3 = b.poll(0, 1f);
        steps.add("{\"op\": \"poll\", \"buffer\": 0, \"time\": " + ioFloat(0f) + ", \"speed\": " + ioFloat(1f)
            + ", \"result\": " + (got3 == null ? "null" : Integer.toString(got3.id)) + ", " + dirSnap(b) + "}");
        var gotEmpty = b.poll(1, 1f);
        steps.add("{\"op\": \"poll\", \"buffer\": 1, \"time\": " + ioFloat(0f) + ", \"speed\": " + ioFloat(1f)
            + ", \"result\": " + (gotEmpty == null ? "null" : Integer.toString(gotEmpty.id)) + ", " + dirSnap(b) + "}");
        err = "null";
        try{ b.remove(1); }catch(RuntimeException e){ err = "\"" + e.getClass().getSimpleName() + "\""; }
        steps.add("{\"op\": \"remove\", \"buffer\": 1, \"error\": " + err + ", " + dirSnap(b) + "}");
        byte[] written = writeWrites(w -> b.write(w));
        steps.add("{\"op\": \"write\", \"bytes\": " + byteHex(written) + ", " + dirSnap(b) + "}");
        for(int into : new int[]{2, 3, 1}){
            var back = new mindustry.world.DirectionalItemBuffer(into);
            back.read(arc.util.io.Reads.get(new java.io.DataInputStream(new java.io.ByteArrayInputStream(written))));
            steps.add("{\"op\": \"readInto\", \"capacity\": " + into + ", " + dirSnap(back) + "}");
        }
        // Legacy bytes: indexes/lengths as bytes, values in the old 1-byte-item format.
        byte[] legacy = writeWrites(w -> {
            int[][] idxLen = {{2, 2}, {0, 0}, {1, 1}, {5, 1}};
            long[][] vals = {{mindustry.gen.BufferItemLegacy.get((byte)1, 7.5f),
                mindustry.gen.BufferItemLegacy.get((byte)-2, -3f)}, {},
                {mindustry.gen.BufferItemLegacy.get((byte)127, 0f)},
                {mindustry.gen.BufferItemLegacy.get((byte)-128, Float.MAX_VALUE)}};
            for(int i = 0; i < 4; i++){
                w.b(idxLen[i][0]);
                w.b(idxLen[i][1]);
                for(long v : vals[i]) w.l(v);
            }
        });
        steps.add("{\"op\": \"legacyBytes\", \"bytes\": " + byteHex(legacy) + ", " + dirSnap(b) + "}");
        for(boolean leg : new boolean[]{true, false}){
            var back = new mindustry.world.DirectionalItemBuffer(2);
            back.read(arc.util.io.Reads.get(new java.io.DataInputStream(new java.io.ByteArrayInputStream(legacy))), leg);
            steps.add("{\"op\": \"readLegacy\", \"legacy\": " + leg + ", " + dirSnap(back) + "}");
        }
        return "{\"capacity\": 2, \"steps\": [\n" + steps + "\n]}";
    }

    static String colorMapperCases() throws Exception{
        var unsafeField = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafeField.setAccessible(true);
        var unsafe = (sun.misc.Unsafe)unsafeField.get(null);
        String[] names = {"vec-air", "vec-red", "vec-black", "vec-red2"};
        float[][] colors = {{0f, 0f, 0f, 0f}, {1f, 0f, 0f, 1f}, {0f, 0f, 0f, 1f}, {1f, 0f, 0f, 1f}};
        mindustry.world.Block[] blocks = new mindustry.world.Block[4];
        for(int i = 0; i < 4; i++){
            blocks[i] = (mindustry.world.Block)unsafe.allocateInstance(mindustry.world.Block.class);
            setFieldAny(blocks[i], "name", names[i]);
            setFieldAny(blocks[i], "mapColor", new arc.graphics.Color(colors[i][0], colors[i][1], colors[i][2], colors[i][3]));
            setFieldAny(blocks[i], "id", (short)i);
        }
        var contentMap = (arc.struct.Seq[])getFieldAny(mindustry.Vars.content, "contentMap");
        for(var block : blocks) contentMap[mindustry.ctype.ContentType.block.ordinal()].add(block);
        var airField = mindustry.content.Blocks.class.getDeclaredField("air");
        airField.setAccessible(true);
        Object oldAir = airField.get(null);
        StringJoiner cases = new StringJoiner(", ", "[", "]");
        try{
            airField.set(null, blocks[0]);
            mindustry.world.ColorMapper.load();
            int[] queries = {blocks[0].mapColor.rgba(), blocks[1].mapColor.rgba(), blocks[2].mapColor.rgba(),
                blocks[3].mapColor.rgba(), arc.graphics.Color.rgba8888(0f, 0f, 0f, 1f),
                arc.graphics.Color.rgba8888(0.25f, 0.5f, 0.75f, 1f), 0, -1};
            for(int q : queries){
                var got = mindustry.world.ColorMapper.get(q);
                cases.add("{\"color\": " + q + ", \"block\": " + (got == null ? "null" : Calls.encode('S', got.name)) + "}");
            }
        }finally{
            airField.set(null, oldAir);
        }
        return "{\"names\": [\"vec-air\", \"vec-red\", \"vec-black\", \"vec-red2\"], \"cases\": " + cases + "}";
    }

    static String stats() throws Exception{
        StringJoiner cats = new StringJoiner(",", "[", "]");
        for(mindustry.world.meta.StatCat c : mindustry.world.meta.StatCat.all)
            cats.add("{\"name\":" + Calls.encode('S', c.name) + ",\"id\":" + c.id + "}");
        StringJoiner stats = new StringJoiner(",", "[", "]");
        for(mindustry.world.meta.Stat s : mindustry.world.meta.Stat.all)
            stats.add("{\"name\":" + Calls.encode('S', s.name) + ",\"id\":" + s.id
                + ",\"cat\":" + Calls.encode('S', s.category.name) + "}");
        mindustry.world.meta.StatUnit[] units = {
            mindustry.world.meta.StatUnit.blocks, mindustry.world.meta.StatUnit.blocksSquared,
            mindustry.world.meta.StatUnit.worldUnits, mindustry.world.meta.StatUnit.tilesSecond,
            mindustry.world.meta.StatUnit.powerSecond, mindustry.world.meta.StatUnit.liquidSecond,
            mindustry.world.meta.StatUnit.itemsSecond, mindustry.world.meta.StatUnit.liquidUnits,
            mindustry.world.meta.StatUnit.powerUnits, mindustry.world.meta.StatUnit.powerEquilibrium,
            mindustry.world.meta.StatUnit.heatUnits, mindustry.world.meta.StatUnit.degrees,
            mindustry.world.meta.StatUnit.seconds, mindustry.world.meta.StatUnit.minutes,
            mindustry.world.meta.StatUnit.shots, mindustry.world.meta.StatUnit.perSecond,
            mindustry.world.meta.StatUnit.perMinute, mindustry.world.meta.StatUnit.perShot,
            mindustry.world.meta.StatUnit.perLeg, mindustry.world.meta.StatUnit.perSide,
            mindustry.world.meta.StatUnit.timesSpeed, mindustry.world.meta.StatUnit.multiplier,
            mindustry.world.meta.StatUnit.percent, mindustry.world.meta.StatUnit.shieldHealth,
            mindustry.world.meta.StatUnit.none, mindustry.world.meta.StatUnit.items,
            mindustry.world.meta.StatUnit.instant};
        String[] unitFields = {"blocks", "blocksSquared", "worldUnits", "tilesSecond", "powerSecond",
            "liquidSecond", "itemsSecond", "liquidUnits", "powerUnits", "powerEquilibrium", "heatUnits",
            "degrees", "seconds", "minutes", "shots", "perSecond", "perMinute", "perShot", "perLeg",
            "perSide", "timesSpeed", "multiplier", "percent", "shieldHealth", "none", "items", "instant"};
        StringJoiner unitList = new StringJoiner(",", "[", "]");
        for(int i = 0; i < units.length; i++){
            String icon = "null";
            if(units[i].icon != null){
                StringJoiner cps = new StringJoiner(",", "[", "]");
                for(int j = 0; j < units[i].icon.length(); j++) cps.add(Integer.toString(units[i].icon.charAt(j)));
                icon = cps.toString();
            }
            unitList.add("{\"field\":" + Calls.encode('S', unitFields[i]) + ",\"name\":"
                + Calls.encode('S', units[i].name) + ",\"space\":" + units[i].space + ",\"icon\":" + icon + "}");
        }
        StringJoiner statuses = new StringJoiner(",", "[", "]");
        for(mindustry.world.meta.BlockStatus b : mindustry.world.meta.BlockStatus.values())
            statuses.add("{\"name\":" + Calls.encode('S', b.name()) + ",\"ordinal\":" + b.ordinal()
                + ",\"color\":" + Calls.encode('S', b.color.toString()) + "}");
        float[] fixIns = {0f, -0f, 1f, -1f, 0.5f, 1.2345f, 12.3456f, 100f, 999.999f, 1000f, 0.001f, 1e-5f,
            123456f, Float.NaN, Float.POSITIVE_INFINITY, Float.NEGATIVE_INFINITY, -2.5f, 3.14159f};
        StringJoiner fixes = new StringJoiner(",", "[", "]");
        for(float f : fixIns)
            fixes.add("{\"bits\":" + Float.floatToIntBits(f) + ",\"text\":"
                + Calls.encode('S', mindustry.world.meta.StatValues.fixValue(f)) + "}");
        // A Stats script: after each op, dirty (by reflection) and, after toMap, the map's shape in order.
        var dirtyField = mindustry.world.meta.Stats.class.getDeclaredField("dirty");
        dirtyField.setAccessible(true);
        mindustry.world.meta.Stats st = new mindustry.world.meta.Stats();
        StringJoiner script = new StringJoiner(",", "[", "]");
        java.util.function.Supplier<String> shape = () -> {
            StringJoiner out = new StringJoiner(";");
            for(var e : st.toMap().entries())
                for(var v : e.value.entries()) out.add(e.key.name + ">" + v.key.name + ":" + v.value.size);
            return out.toString();
        };
        script.add("{\"op\":\"fresh\",\"dirty\":" + dirtyField.getBoolean(st) + ",\"shape\":" + Calls.encode('S', shape.get()) + "}");
        st.add(mindustry.world.meta.Stat.health, 100f);
        st.add(mindustry.world.meta.Stat.powerUse, 2.5f, mindustry.world.meta.StatUnit.powerSecond);
        st.add(mindustry.world.meta.Stat.armor, 3f, mindustry.world.meta.StatUnit.none);
        st.add(mindustry.world.meta.Stat.health, true);
        script.add("{\"op\":\"adds\",\"dirty\":" + dirtyField.getBoolean(st) + "}");
        script.add("{\"op\":\"toMap\",\"dirty\":" + dirtyField.getBoolean(st) + ",\"shape\":" + Calls.encode('S', shape.get()) + "}");
        st.addPercent(mindustry.world.meta.Stat.speed, 0.456f);
        st.remove(mindustry.world.meta.Stat.range);
        script.add("{\"op\":\"percentRemoveMissing\",\"dirty\":" + dirtyField.getBoolean(st) + ",\"shape\":" + Calls.encode('S', shape.get()) + "}");
        st.remove(mindustry.world.meta.Stat.health);
        st.replace(mindustry.world.meta.Stat.armor, mindustry.world.meta.StatValues.bool(false));
        st.add(mindustry.world.meta.Stat.size, "@x@", 3, 3);
        script.add("{\"op\":\"removeReplace\",\"shape\":" + Calls.encode('S', shape.get()) + "}");
        int catCount = mindustry.world.meta.StatCat.all.size, statCount = mindustry.world.meta.Stat.all.size;
        mindustry.world.meta.StatCat zeta = new mindustry.world.meta.StatCat("zeta");
        mindustry.world.meta.Stat custom = new mindustry.world.meta.Stat("custom", zeta);
        script.add("{\"op\":\"custom\",\"catId\":" + zeta.id + ",\"catCount\":" + catCount
            + ",\"statId\":" + custom.id + ",\"statCount\":" + statCount
            + ",\"cmp\":" + mindustry.world.meta.Stat.armor.compareTo(mindustry.world.meta.Stat.health) + "}");
        // Each consumer's display() on a fresh Stats, held by the map's shape. The stacks' items and liquids stay
        // null (no content is loaded here): display only captures them into StatValues closures.
        StringJoiner displays = new StringJoiner(",", "[", "]");
        var itemStacks = new mindustry.type.ItemStack[]{new mindustry.type.ItemStack(null, 2),
            new mindustry.type.ItemStack(null, 1)};
        displays.add(displayCase("items", new mindustry.world.consumers.ConsumeItems(itemStacks), -1f));
        displays.add(displayCase("itemsPeriod", new mindustry.world.consumers.ConsumeItems(itemStacks), 120f));
        displays.add(displayCase("itemsBoost",
            (mindustry.world.consumers.ConsumeItems)new mindustry.world.consumers.ConsumeItems(itemStacks).boost(), -1f));
        displays.add(displayCase("liquid", new mindustry.world.consumers.ConsumeLiquid(null, 0.25f), -1f));
        displays.add(displayCase("liquidBoost",
            (mindustry.world.consumers.ConsumeLiquid)new mindustry.world.consumers.ConsumeLiquid(null, 0.25f).boost(), -1f));
        var liquidStacks = new mindustry.type.LiquidStack[]{new mindustry.type.LiquidStack(null, 0.5f),
            new mindustry.type.LiquidStack(null, 0.25f)};
        displays.add(displayCase("liquids", new mindustry.world.consumers.ConsumeLiquids(liquidStacks), -1f));
        displays.add(displayCase("liquidsBoost",
            (mindustry.world.consumers.ConsumeLiquids)new mindustry.world.consumers.ConsumeLiquids(liquidStacks).boost(), -1f));
        displays.add(displayCase("powerBuffered", new mindustry.world.consumers.ConsumePower(0f, 100f, true), -1f));
        displays.add(displayCase("powerUsage", new mindustry.world.consumers.ConsumePower(2f, 0f, false), -1f));
        displays.add(displayCase("powerZero", new mindustry.world.consumers.ConsumePower(0f, 0f, false), -1f));
        displays.add(displayCase("powerNegative", new mindustry.world.consumers.ConsumePower(-1f, 0f, false), -1f));
        displays.add(displayCase("powerDynamicHidden",
            new mindustry.world.consumers.ConsumePowerDynamic(b -> 1f), -1f));
        displays.add(displayCase("powerDynamicShown",
            new mindustry.world.consumers.ConsumePowerDynamic(2f, b -> 1f), -1f));
        displays.add(displayCase("powerDynamicNegZero",
            new mindustry.world.consumers.ConsumePowerDynamic(-0f, b -> 1f), -1f));
        displays.add(displayCase("powerDynamicNegative",
            new mindustry.world.consumers.ConsumePowerDynamic(-3f, b -> 1f), -1f));
        displays.add(displayCase("itemFilter", new mindustry.world.consumers.ConsumeItemFilter(i -> true), -1f));
        displays.add(displayCase("itemFilterBoost",
            (mindustry.world.consumers.ConsumeItemFilter)new mindustry.world.consumers.ConsumeItemFilter(i -> true).boost(), -1f));
        displays.add(displayCase("itemEfficiency",
            new mindustry.world.consumers.ConsumeItemEfficiency(i -> true), -1f));
        displays.add(displayCase("liquidFilter",
            new mindustry.world.consumers.ConsumeLiquidFilter(l -> true, 0.5f), -1f));
        displays.add(displayCase("liquidFlammable",
            new mindustry.world.consumers.ConsumeLiquidFlammable(0.5f, 0.25f), -1f));
        displays.add(displayCase("payloads0", new mindustry.world.consumers.ConsumePayloads(new Seq<>()), -1f));
        var payloadStacks = Seq.with(new mindustry.type.PayloadStack(null, 1), new mindustry.type.PayloadStack(null, 2),
            new mindustry.type.PayloadStack(null, 1));
        displays.add(displayCase("payloads3", new mindustry.world.consumers.ConsumePayloads(payloadStacks), -1f));
        // ConsumePayloadFilter's constructor reads Vars.content; allocate one and set what display reads.
        var unsafeField = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafeField.setAccessible(true);
        var unsafe = (sun.misc.Unsafe)unsafeField.get(null);
        var payloadFilter = (mindustry.world.consumers.ConsumePayloadFilter)unsafe.allocateInstance(
            mindustry.world.consumers.ConsumePayloadFilter.class);
        var fittingField = mindustry.world.consumers.ConsumePayloadFilter.class.getDeclaredField("fitting");
        fittingField.setAccessible(true);
        fittingField.set(payloadFilter, new mindustry.ctype.UnlockableContent[2]);
        displays.add(displayCase("payloadFilter", payloadFilter, -1f));
        payloadFilter.booster = true;
        displays.add(displayCase("payloadFilterBoost", payloadFilter, -1f));
        // Three displays onto one Stats: the entries accumulate in add order.
        var combined = new mindustry.world.meta.Stats();
        new mindustry.world.consumers.ConsumeItems(itemStacks).display(combined);
        new mindustry.world.consumers.ConsumePower(2f, 0f, false).display(combined);
        new mindustry.world.consumers.ConsumeItems(itemStacks).display(combined);
        StringJoiner combinedShape = new StringJoiner(";");
        for(var e : combined.toMap().entries())
            for(var v : e.value.entries()) combinedShape.add(e.key.name + ">" + v.key.name + ":" + v.value.size);
        displays.add("{\"name\":\"combined\",\"shape\":" + Calls.encode('S', combinedShape.toString()) + "}");
        // Each distribution block's setStats (and LiquidJunction's), held by the map's shape. A block's
        // constructor registers content, so allocate one and set what Block.setStats and the override read:
        // size 2, no requirements or consumers, items held (capacity 10) and liquids held (capacity 20), so
        // Block's own capacity stats land first and a removal shows. Not synthetic, no instant transfer.
        StringJoiner blockstats = new StringJoiner(",", "[", "]");
        var conveyor = (mindustry.world.blocks.distribution.Conveyor)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.Conveyor.class);
        conveyor.displayedSpeed = 11f;
        blockstats.add(blockStatCase("conveyor", conveyor));
        var duct = (mindustry.world.blocks.distribution.Duct)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.Duct.class);
        duct.speed = 5f;
        blockstats.add(blockStatCase("duct", duct));
        var ductJunction = (mindustry.world.blocks.distribution.DuctJunction)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.DuctJunction.class);
        blockstats.add(blockStatCase("ductJunction", ductJunction));
        var ductRouter = (mindustry.world.blocks.distribution.DuctRouter)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.DuctRouter.class);
        ductRouter.speed = 5f;
        blockstats.add(blockStatCase("ductRouter", ductRouter));
        var overflowDuct = (mindustry.world.blocks.distribution.OverflowDuct)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.OverflowDuct.class);
        overflowDuct.speed = 5f;
        blockstats.add(blockStatCase("overflowDuct", overflowDuct));
        var junction = (mindustry.world.blocks.distribution.Junction)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.Junction.class);
        junction.displayedSpeed = 13f;
        junction.capacity = 6;
        blockstats.add(blockStatCase("junction", junction));
        var itemBridge = (mindustry.world.blocks.distribution.ItemBridge)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.ItemBridge.class);
        itemBridge.transportTime = 2f;
        blockstats.add(blockStatCase("itemBridge", itemBridge));
        var itemBridgeStill = (mindustry.world.blocks.distribution.ItemBridge)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.ItemBridge.class);
        itemBridgeStill.transportTime = 0f;
        blockstats.add(blockStatCase("itemBridgeStill", itemBridgeStill));
        var bufferedItemBridge = (mindustry.world.blocks.distribution.BufferedItemBridge)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.BufferedItemBridge.class);
        bufferedItemBridge.transportTime = 2f;
        bufferedItemBridge.displayedSpeed = 11f;
        blockstats.add(blockStatCase("bufferedItemBridge", bufferedItemBridge));
        var ductBridge = (mindustry.world.blocks.distribution.DuctBridge)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.DuctBridge.class);
        ductBridge.speed = 5f;
        blockstats.add(blockStatCase("ductBridge", ductBridge));
        var directionalUnloader = (mindustry.world.blocks.distribution.DirectionalUnloader)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.DirectionalUnloader.class);
        directionalUnloader.speed = 1f;
        blockstats.add(blockStatCase("directionalUnloader", directionalUnloader));
        var stackConveyor = (mindustry.world.blocks.distribution.StackConveyor)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.StackConveyor.class);
        stackConveyor.speed = 0.5f;
        blockstats.add(blockStatCase("stackConveyor", stackConveyor));
        var massDriver = (mindustry.world.blocks.distribution.MassDriver)unsafe.allocateInstance(
            mindustry.world.blocks.distribution.MassDriver.class);
        massDriver.range = 440f;
        massDriver.reload = 100f;
        blockstats.add(blockStatCase("massDriver", massDriver));
        var liquidJunction = (mindustry.world.blocks.liquid.LiquidJunction)unsafe.allocateInstance(
            mindustry.world.blocks.liquid.LiquidJunction.class);
        blockstats.add(blockStatCase("liquidJunction", liquidJunction));
        // The production and heat blocks' setStats, the same way. No consumers, so no booster line (its
        // bundle text is read only beside a boosting liquid consumer). Stacks' items and liquids stay null.
        var genericCrafter = (mindustry.world.blocks.production.GenericCrafter)unsafe.allocateInstance(
            mindustry.world.blocks.production.GenericCrafter.class);
        genericCrafter.craftTime = 80f;
        genericCrafter.outputItems = itemStacks;
        genericCrafter.outputLiquids = liquidStacks;
        blockstats.add(blockStatCase("genericCrafter", genericCrafter));
        var genericCrafterBare = (mindustry.world.blocks.production.GenericCrafter)unsafe.allocateInstance(
            mindustry.world.blocks.production.GenericCrafter.class);
        genericCrafterBare.craftTime = 80f;
        blockstats.add(blockStatCase("genericCrafterBare", genericCrafterBare));
        var attributeCrafter = (mindustry.world.blocks.production.AttributeCrafter)unsafe.allocateInstance(
            mindustry.world.blocks.production.AttributeCrafter.class);
        attributeCrafter.craftTime = 80f;
        attributeCrafter.outputItems = itemStacks;
        attributeCrafter.attribute = mindustry.world.meta.Attribute.heat;
        attributeCrafter.baseEfficiency = 1f;
        attributeCrafter.boostScale = 1f;
        attributeCrafter.outputScale = 0.5f;
        attributeCrafter.displayEfficiency = true;
        blockstats.add(blockStatCase("attributeCrafter", attributeCrafter));
        var attributeCrafterFlat = (mindustry.world.blocks.production.AttributeCrafter)unsafe.allocateInstance(
            mindustry.world.blocks.production.AttributeCrafter.class);
        attributeCrafterFlat.craftTime = 80f;
        attributeCrafterFlat.attribute = mindustry.world.meta.Attribute.heat;
        attributeCrafterFlat.boostScale = 1f;
        attributeCrafterFlat.displayEfficiency = true;
        blockstats.add(blockStatCase("attributeCrafterFlat", attributeCrafterFlat));
        var heatCrafter = (mindustry.world.blocks.production.HeatCrafter)unsafe.allocateInstance(
            mindustry.world.blocks.production.HeatCrafter.class);
        heatCrafter.craftTime = 80f;
        heatCrafter.heatRequirement = 10f;
        heatCrafter.maxEfficiency = 4f;
        blockstats.add(blockStatCase("heatCrafter", heatCrafter));
        var heatProducer = (mindustry.world.blocks.heat.HeatProducer)unsafe.allocateInstance(
            mindustry.world.blocks.heat.HeatProducer.class);
        heatProducer.craftTime = 80f;
        heatProducer.heatOutput = 10f;
        blockstats.add(blockStatCase("heatProducer", heatProducer));
        var separator = (mindustry.world.blocks.production.Separator)unsafe.allocateInstance(
            mindustry.world.blocks.production.Separator.class);
        separator.craftTime = 15f;
        separator.results = itemStacks;
        blockstats.add(blockStatCase("separator", separator));
        var pump = (mindustry.world.blocks.production.Pump)unsafe.allocateInstance(
            mindustry.world.blocks.production.Pump.class);
        pump.pumpAmount = 0.2f;
        blockstats.add(blockStatCase("pump", pump));
        var solidPump = (mindustry.world.blocks.production.SolidPump)unsafe.allocateInstance(
            mindustry.world.blocks.production.SolidPump.class);
        solidPump.pumpAmount = 0.2f;
        solidPump.attribute = mindustry.world.meta.Attribute.heat;
        solidPump.baseEfficiency = 1f;
        blockstats.add(blockStatCase("solidPump", solidPump));
        var solidPumpNoAttr = (mindustry.world.blocks.production.SolidPump)unsafe.allocateInstance(
            mindustry.world.blocks.production.SolidPump.class);
        solidPumpNoAttr.pumpAmount = 0.2f;
        solidPumpNoAttr.baseEfficiency = 1f;
        blockstats.add(blockStatCase("solidPumpNoAttr", solidPumpNoAttr));
        var fracker = (mindustry.world.blocks.production.Fracker)unsafe.allocateInstance(
            mindustry.world.blocks.production.Fracker.class);
        fracker.pumpAmount = 0.2f;
        fracker.baseEfficiency = 1f;
        fracker.itemUseTime = 100f;
        blockstats.add(blockStatCase("fracker", fracker));
        var drill = (mindustry.world.blocks.production.Drill)unsafe.allocateInstance(
            mindustry.world.blocks.production.Drill.class);
        drill.drillTime = 300f;
        drill.hardnessDrillMultiplier = 50f;
        drill.drillMultipliers = new arc.struct.ObjectFloatMap<>();
        drill.liquidBoostIntensity = 1.6f;
        blockstats.add(blockStatCase("drill", drill));
        var burstDrill = (mindustry.world.blocks.production.BurstDrill)unsafe.allocateInstance(
            mindustry.world.blocks.production.BurstDrill.class);
        burstDrill.drillTime = 300f;
        burstDrill.drillMultipliers = new arc.struct.ObjectFloatMap<>();
        burstDrill.liquidBoostIntensity = 1.6f;
        blockstats.add(blockStatCase("burstDrill", burstDrill));
        var beamDrill = (mindustry.world.blocks.production.BeamDrill)unsafe.allocateInstance(
            mindustry.world.blocks.production.BeamDrill.class);
        beamDrill.drillTime = 200f;
        beamDrill.drillMultipliers = new arc.struct.ObjectFloatMap<>();
        beamDrill.optionalBoostIntensity = 2.5f;
        blockstats.add(blockStatCase("beamDrill", beamDrill));
        var wallCrafter = (mindustry.world.blocks.production.WallCrafter)unsafe.allocateInstance(
            mindustry.world.blocks.production.WallCrafter.class);
        wallCrafter.drillTime = 150f;
        wallCrafter.attribute = mindustry.world.meta.Attribute.sand;
        wallCrafter.output = (mindustry.type.Item)unsafe.allocateInstance(mindustry.type.Item.class);
        wallCrafter.liquidBoostIntensity = 1.6f;
        blockstats.add(blockStatCase("wallCrafter", wallCrafter));
        // The power blocks' setStats, the same way. generationType is null in an allocated generator, so
        // every generator case sets it back to the constructor's Stat.basePowerGeneration. Vars.ui stays
        // null (headless), so NuclearReactor's Erekir heat line stays out.
        var powerGenerator = (mindustry.world.blocks.power.PowerGenerator)unsafe.allocateInstance(
            mindustry.world.blocks.power.PowerGenerator.class);
        powerGenerator.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        powerGenerator.powerProduction = 5f;
        blockstats.add(blockStatCase("powerGenerator", powerGenerator));
        var consumeGenerator = (mindustry.world.blocks.power.ConsumeGenerator)unsafe.allocateInstance(
            mindustry.world.blocks.power.ConsumeGenerator.class);
        consumeGenerator.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        consumeGenerator.powerProduction = 5f;
        consumeGenerator.itemDuration = 120f;
        consumeGenerator.outputLiquid = new mindustry.type.LiquidStack(null, 0.1f);
        blockstats.add(blockStatCase("consumeGenerator", consumeGenerator));
        var consumeGeneratorBare = (mindustry.world.blocks.power.ConsumeGenerator)unsafe.allocateInstance(
            mindustry.world.blocks.power.ConsumeGenerator.class);
        consumeGeneratorBare.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        consumeGeneratorBare.itemDuration = 120f;
        blockstats.add(blockStatCase("consumeGeneratorBare", consumeGeneratorBare));
        var heaterGenerator = (mindustry.world.blocks.power.HeaterGenerator)unsafe.allocateInstance(
            mindustry.world.blocks.power.HeaterGenerator.class);
        heaterGenerator.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        heaterGenerator.itemDuration = 120f;
        heaterGenerator.heatOutput = 10f;
        blockstats.add(blockStatCase("heaterGenerator", heaterGenerator));
        var solarGenerator = (mindustry.world.blocks.power.SolarGenerator)unsafe.allocateInstance(
            mindustry.world.blocks.power.SolarGenerator.class);
        solarGenerator.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        solarGenerator.powerProduction = 1f;
        blockstats.add(blockStatCase("solarGenerator", solarGenerator));
        var thermalGenerator = (mindustry.world.blocks.power.ThermalGenerator)unsafe.allocateInstance(
            mindustry.world.blocks.power.ThermalGenerator.class);
        thermalGenerator.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        thermalGenerator.powerProduction = 9f;
        thermalGenerator.attribute = mindustry.world.meta.Attribute.heat;
        thermalGenerator.displayEfficiencyScale = 2f;
        thermalGenerator.displayEfficiency = true;
        thermalGenerator.outputLiquid = new mindustry.type.LiquidStack(null, 0.1f);
        blockstats.add(blockStatCase("thermalGenerator", thermalGenerator));
        var thermalGeneratorBare = (mindustry.world.blocks.power.ThermalGenerator)unsafe.allocateInstance(
            mindustry.world.blocks.power.ThermalGenerator.class);
        thermalGeneratorBare.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        thermalGeneratorBare.attribute = mindustry.world.meta.Attribute.heat;
        thermalGeneratorBare.displayEfficiencyScale = 1f;
        thermalGeneratorBare.displayEfficiency = true;
        blockstats.add(blockStatCase("thermalGeneratorBare", thermalGeneratorBare));
        var nuclearReactor = (mindustry.world.blocks.power.NuclearReactor)unsafe.allocateInstance(
            mindustry.world.blocks.power.NuclearReactor.class);
        nuclearReactor.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        nuclearReactor.itemDuration = 120f;
        nuclearReactor.heating = 0.01f;
        nuclearReactor.heatConsumeRate = 10f;
        nuclearReactor.heatOutput = 8f;
        blockstats.add(blockStatCase("nuclearReactor", nuclearReactor));
        var impactReactor = (mindustry.world.blocks.power.ImpactReactor)unsafe.allocateInstance(
            mindustry.world.blocks.power.ImpactReactor.class);
        impactReactor.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        impactReactor.itemDuration = 60f;
        impactReactor.warmupSpeed = 0.001f;
        impactReactor.powerProduction = 65f;
        impactReactor.consPower = new mindustry.world.consumers.ConsumePower(2f, 0f, false);
        blockstats.add(blockStatCase("impactReactor", impactReactor));
        var impactReactorBare = (mindustry.world.blocks.power.ImpactReactor)unsafe.allocateInstance(
            mindustry.world.blocks.power.ImpactReactor.class);
        impactReactorBare.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        impactReactorBare.itemDuration = 60f;
        impactReactorBare.warmupSpeed = 0.001f;
        blockstats.add(blockStatCase("impactReactorBare", impactReactorBare));
        var variableReactor = (mindustry.world.blocks.power.VariableReactor)unsafe.allocateInstance(
            mindustry.world.blocks.power.VariableReactor.class);
        variableReactor.generationType = mindustry.world.meta.Stat.basePowerGeneration;
        variableReactor.maxHeat = 100f;
        blockstats.add(blockStatCase("variableReactor", variableReactor));
        var powerNode = (mindustry.world.blocks.power.PowerNode)unsafe.allocateInstance(
            mindustry.world.blocks.power.PowerNode.class);
        powerNode.laserRange = 6f;
        powerNode.maxNodes = 3;
        blockstats.add(blockStatCase("powerNode", powerNode));
        var beamNode = (mindustry.world.blocks.power.BeamNode)unsafe.allocateInstance(
            mindustry.world.blocks.power.BeamNode.class);
        beamNode.range = 5;
        blockstats.add(blockStatCase("beamNode", beamNode));
        // The defense blocks' and turrets' setStats, the same way. No consumers, so no projector booster
        // line (its bundle text is read only beside an item consumer); ForceProjector's itemConsumer stays
        // null, and TractorBeam's status stays null beside StatusEffects.none, itself null unloaded. A
        // Turret reads its shoot pattern, so every Turret case gets one; the fed turrets' ammo maps stay
        // empty, so ContinuousLiquidTurret mirrors its liquid use onto no bullets.
        var wall = (mindustry.world.blocks.defense.Wall)unsafe.allocateInstance(
            mindustry.world.blocks.defense.Wall.class);
        wall.chanceDeflect = 0.1f;
        wall.lightningChance = 0.05f;
        wall.lightningDamage = 20f;
        blockstats.add(blockStatCase("wall", wall));
        var wallBare = (mindustry.world.blocks.defense.Wall)unsafe.allocateInstance(
            mindustry.world.blocks.defense.Wall.class);
        blockstats.add(blockStatCase("wallBare", wallBare));
        var shieldWall = (mindustry.world.blocks.defense.ShieldWall)unsafe.allocateInstance(
            mindustry.world.blocks.defense.ShieldWall.class);
        shieldWall.shieldHealth = 900f;
        blockstats.add(blockStatCase("shieldWall", shieldWall));
        var shockMine = (mindustry.world.blocks.defense.ShockMine)unsafe.allocateInstance(
            mindustry.world.blocks.defense.ShockMine.class);
        shockMine.damage = 13f;
        shockMine.tendrils = 6;
        blockstats.add(blockStatCase("shockMine", shockMine));
        var shockwaveTower = (mindustry.world.blocks.defense.ShockwaveTower)unsafe.allocateInstance(
            mindustry.world.blocks.defense.ShockwaveTower.class);
        shockwaveTower.bulletDamage = 160f;
        shockwaveTower.range = 110f;
        shockwaveTower.reload = 90f;
        blockstats.add(blockStatCase("shockwaveTower", shockwaveTower));
        var mendProjector = (mindustry.world.blocks.defense.MendProjector)unsafe.allocateInstance(
            mindustry.world.blocks.defense.MendProjector.class);
        mendProjector.useTime = 400f;
        mendProjector.healPercent = 12f;
        mendProjector.reload = 250f;
        mendProjector.range = 60f;
        blockstats.add(blockStatCase("mendProjector", mendProjector));
        var overdriveProjector = (mindustry.world.blocks.defense.OverdriveProjector)unsafe.allocateInstance(
            mindustry.world.blocks.defense.OverdriveProjector.class);
        overdriveProjector.useTime = 400f;
        overdriveProjector.speedBoost = 1.5f;
        overdriveProjector.range = 80f;
        blockstats.add(blockStatCase("overdriveProjector", overdriveProjector));
        var regenProjector = (mindustry.world.blocks.defense.RegenProjector)unsafe.allocateInstance(
            mindustry.world.blocks.defense.RegenProjector.class);
        regenProjector.optionalUseTime = 480f;
        regenProjector.healPercent = 0.2f;
        regenProjector.range = 14;
        blockstats.add(blockStatCase("regenProjector", regenProjector));
        var forceProjector = (mindustry.world.blocks.defense.ForceProjector)unsafe.allocateInstance(
            mindustry.world.blocks.defense.ForceProjector.class);
        forceProjector.shieldHealth = 700f;
        forceProjector.radius = 101.7f;
        forceProjector.cooldownNormal = 1.75f;
        forceProjector.cooldownBrokenBase = 0.35f;
        blockstats.add(blockStatCase("forceProjector", forceProjector));
        var buildTurret = (mindustry.world.blocks.defense.BuildTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.BuildTurret.class);
        buildTurret.range = 80f;
        buildTurret.buildSpeed = 1f;
        blockstats.add(blockStatCase("buildTurret", buildTurret));
        var baseTurret = (mindustry.world.blocks.defense.turrets.BaseTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.BaseTurret.class);
        baseTurret.range = 80f;
        baseTurret.activationTime = 90f;
        blockstats.add(blockStatCase("baseTurret", baseTurret));
        var reloadTurret = (mindustry.world.blocks.defense.turrets.ReloadTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.ReloadTurret.class);
        reloadTurret.coolant = new mindustry.world.consumers.ConsumeCoolant(0.5f);
        reloadTurret.reload = 10f;
        reloadTurret.coolantMultiplier = 5f;
        blockstats.add(blockStatCase("reloadTurret", reloadTurret));
        var reloadTurretBare = (mindustry.world.blocks.defense.turrets.ReloadTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.ReloadTurret.class);
        blockstats.add(blockStatCase("reloadTurretBare", reloadTurretBare));
        var pattern = new mindustry.entities.pattern.ShootPattern();
        pattern.shots = 3;
        pattern.firstShotDelay = 5f;
        var turret = (mindustry.world.blocks.defense.turrets.Turret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.Turret.class);
        turret.shoot = pattern;
        turret.reload = 30f;
        turret.inaccuracy = 2f;
        turret.targetAir = true;
        turret.targetGround = true;
        turret.ammoPerShot = 2;
        turret.heatRequirement = 10f;
        turret.maxHeatEfficiency = 3f;
        blockstats.add(blockStatCase("turret", turret));
        var turretBare = (mindustry.world.blocks.defense.turrets.Turret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.Turret.class);
        turretBare.shoot = pattern;
        turretBare.reload = 30f;
        turretBare.ammoPerShot = 1;
        blockstats.add(blockStatCase("turretBare", turretBare));
        var turretHeat = (mindustry.world.blocks.defense.turrets.Turret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.Turret.class);
        turretHeat.shoot = pattern;
        turretHeat.reload = 30f;
        turretHeat.ammoPerShot = 1;
        turretHeat.heatRequirement = 10f;
        blockstats.add(blockStatCase("turretHeat", turretHeat));
        var itemTurret = (mindustry.world.blocks.defense.turrets.ItemTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.ItemTurret.class);
        itemTurret.shoot = pattern;
        itemTurret.ammoPerShot = 1;
        itemTurret.maxAmmo = 30;
        itemTurret.ammoTypes = new arc.struct.OrderedMap<>();
        blockstats.add(blockStatCase("itemTurret", itemTurret));
        var liquidTurret = (mindustry.world.blocks.defense.turrets.LiquidTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.LiquidTurret.class);
        liquidTurret.shoot = pattern;
        liquidTurret.ammoPerShot = 1;
        liquidTurret.ammoTypes = new arc.struct.ObjectMap<>();
        blockstats.add(blockStatCase("liquidTurret", liquidTurret));
        var powerTurret = (mindustry.world.blocks.defense.turrets.PowerTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.PowerTurret.class);
        powerTurret.shoot = pattern;
        powerTurret.ammoPerShot = 1;
        blockstats.add(blockStatCase("powerTurret", powerTurret));
        var continuousTurret = (mindustry.world.blocks.defense.turrets.ContinuousTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.ContinuousTurret.class);
        continuousTurret.shoot = pattern;
        continuousTurret.ammoPerShot = 1;
        blockstats.add(blockStatCase("continuousTurret", continuousTurret));
        var continuousLiquidTurret = (mindustry.world.blocks.defense.turrets.ContinuousLiquidTurret)
            unsafe.allocateInstance(mindustry.world.blocks.defense.turrets.ContinuousLiquidTurret.class);
        continuousLiquidTurret.shoot = pattern;
        continuousLiquidTurret.ammoPerShot = 1;
        continuousLiquidTurret.liquidConsumed = 1f / 60f;
        continuousLiquidTurret.ammoTypes = new arc.struct.ObjectMap<>();
        blockstats.add(blockStatCase("continuousLiquidTurret", continuousLiquidTurret));
        var laserTurret = (mindustry.world.blocks.defense.turrets.LaserTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.LaserTurret.class);
        laserTurret.shoot = pattern;
        laserTurret.ammoPerShot = 1;
        laserTurret.coolant = new mindustry.world.consumers.ConsumeCoolant(0.5f);
        laserTurret.coolantMultiplier = 1f;
        blockstats.add(blockStatCase("laserTurret", laserTurret));
        var laserTurretBare = (mindustry.world.blocks.defense.turrets.LaserTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.LaserTurret.class);
        laserTurretBare.shoot = pattern;
        laserTurretBare.ammoPerShot = 1;
        blockstats.add(blockStatCase("laserTurretBare", laserTurretBare));
        var payloadAmmoTurret = (mindustry.world.blocks.defense.turrets.PayloadAmmoTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.PayloadAmmoTurret.class);
        payloadAmmoTurret.shoot = pattern;
        payloadAmmoTurret.ammoPerShot = 1;
        payloadAmmoTurret.ammoTypes = new arc.struct.ObjectMap<>();
        blockstats.add(blockStatCase("payloadAmmoTurret", payloadAmmoTurret));
        var pointDefenseTurret = (mindustry.world.blocks.defense.turrets.PointDefenseTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.PointDefenseTurret.class);
        pointDefenseTurret.reload = 30f;
        pointDefenseTurret.bulletDamage = 10f;
        blockstats.add(blockStatCase("pointDefenseTurret", pointDefenseTurret));
        var tractorBeamTurret = (mindustry.world.blocks.defense.turrets.TractorBeamTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.TractorBeamTurret.class);
        tractorBeamTurret.targetAir = true;
        tractorBeamTurret.damage = 0.5f;
        blockstats.add(blockStatCase("tractorBeamTurret", tractorBeamTurret));
        var tractorBeamBare = (mindustry.world.blocks.defense.turrets.TractorBeamTurret)unsafe.allocateInstance(
            mindustry.world.blocks.defense.turrets.TractorBeamTurret.class);
        blockstats.add(blockStatCase("tractorBeamBare", tractorBeamBare));
        // The unit blocks' setStats, the same way. The plans and upgrades the output values iterate are
        // read only inside those values' displays, so they stay null in an allocated block; a repair
        // turret that accepts coolant reads Core.bundle's "bar.strength" text in setStats itself, so
        // only the uncooled case is here (the cooled one is held by hand in the spec).
        var unitFactory = (mindustry.world.blocks.units.UnitFactory)unsafe.allocateInstance(
            mindustry.world.blocks.units.UnitFactory.class);
        blockstats.add(blockStatCase("unitFactory", unitFactory));
        var reconstructor = (mindustry.world.blocks.units.Reconstructor)unsafe.allocateInstance(
            mindustry.world.blocks.units.Reconstructor.class);
        reconstructor.constructTime = 600f;
        blockstats.add(blockStatCase("reconstructor", reconstructor));
        var repairTower = (mindustry.world.blocks.units.RepairTower)unsafe.allocateInstance(
            mindustry.world.blocks.units.RepairTower.class);
        repairTower.range = 80f;
        repairTower.healAmount = 1f;
        blockstats.add(blockStatCase("repairTower", repairTower));
        var repairTurret = (mindustry.world.blocks.units.RepairTurret)unsafe.allocateInstance(
            mindustry.world.blocks.units.RepairTurret.class);
        repairTurret.repairRadius = 112f;
        repairTurret.repairSpeed = 0.3f;
        blockstats.add(blockStatCase("repairTurret", repairTurret));
        var unitAssembler = (mindustry.world.blocks.units.UnitAssembler)unsafe.allocateInstance(
            mindustry.world.blocks.units.UnitAssembler.class);
        blockstats.add(blockStatCase("unitAssembler", unitAssembler));
        var unitAssemblerModule = (mindustry.world.blocks.units.UnitAssemblerModule)unsafe.allocateInstance(
            mindustry.world.blocks.units.UnitAssemblerModule.class);
        unitAssemblerModule.tier = 2;
        blockstats.add(blockStatCase("unitAssemblerModule", unitAssemblerModule));
        // The payload, campaign, logic and sandbox blocks' setStats and the Unloader's, the same way.
        // A powered PowerVoid keeps its power consumer (blockStatCase's varargs), so Block's powerUse
        // entry lands first and the void's removal of it shows; a privileged LogicBlock adds neither
        // of its lines.
        var blockConstructor = (mindustry.world.blocks.payloads.Constructor)unsafe.allocateInstance(
            mindustry.world.blocks.payloads.Constructor.class);
        blockConstructor.minBlockSize = 1;
        blockConstructor.maxBlockSize = 2;
        blockConstructor.buildSpeed = 0.4f;
        blockstats.add(blockStatCase("blockConstructor", blockConstructor));
        var payloadConveyor = (mindustry.world.blocks.payloads.PayloadConveyor)unsafe.allocateInstance(
            mindustry.world.blocks.payloads.PayloadConveyor.class);
        payloadConveyor.payloadLimit = 3f;
        blockstats.add(blockStatCase("payloadConveyor", payloadConveyor));
        var payloadMassDriver = (mindustry.world.blocks.payloads.PayloadMassDriver)unsafe.allocateInstance(
            mindustry.world.blocks.payloads.PayloadMassDriver.class);
        payloadMassDriver.maxPayloadSize = 3f;
        payloadMassDriver.chargeTime = 100f;
        payloadMassDriver.reload = 30f;
        payloadMassDriver.range = 100f;
        blockstats.add(blockStatCase("payloadMassDriver", payloadMassDriver));
        var launchPad = (mindustry.world.blocks.campaign.LaunchPad)unsafe.allocateInstance(
            mindustry.world.blocks.campaign.LaunchPad.class);
        launchPad.launchTime = 60f;
        blockstats.add(blockStatCase("launchPad", launchPad));
        var landingPad = (mindustry.world.blocks.campaign.LandingPad)unsafe.allocateInstance(
            mindustry.world.blocks.campaign.LandingPad.class);
        landingPad.cooldownTime = 150f;
        landingPad.arrivalDuration = 150f;
        blockstats.add(blockStatCase("landingPad", landingPad));
        var logicBlock = (mindustry.world.blocks.logic.LogicBlock)unsafe.allocateInstance(
            mindustry.world.blocks.logic.LogicBlock.class);
        logicBlock.range = 80f;
        logicBlock.instructionsPerTick = 8;
        blockstats.add(blockStatCase("logicBlock", logicBlock));
        var logicBlockPrivileged = (mindustry.world.blocks.logic.LogicBlock)unsafe.allocateInstance(
            mindustry.world.blocks.logic.LogicBlock.class);
        logicBlockPrivileged.range = 80f;
        logicBlockPrivileged.instructionsPerTick = 8;
        logicBlockPrivileged.privileged = true;
        blockstats.add(blockStatCase("logicBlockPrivileged", logicBlockPrivileged));
        var memoryBlock = (mindustry.world.blocks.logic.MemoryBlock)unsafe.allocateInstance(
            mindustry.world.blocks.logic.MemoryBlock.class);
        memoryBlock.memoryCapacity = 32;
        blockstats.add(blockStatCase("memoryBlock", memoryBlock));
        var logicDisplay = (mindustry.world.blocks.logic.LogicDisplay)unsafe.allocateInstance(
            mindustry.world.blocks.logic.LogicDisplay.class);
        logicDisplay.displaySize = 64;
        blockstats.add(blockStatCase("logicDisplay", logicDisplay));
        var itemSource = (mindustry.world.blocks.sandbox.ItemSource)unsafe.allocateInstance(
            mindustry.world.blocks.sandbox.ItemSource.class);
        itemSource.itemsPerSecond = 100;
        blockstats.add(blockStatCase("itemSource", itemSource));
        var powerVoid = (mindustry.world.blocks.sandbox.PowerVoid)unsafe.allocateInstance(
            mindustry.world.blocks.sandbox.PowerVoid.class);
        blockstats.add(blockStatCase("powerVoid", powerVoid));
        var powerVoidPowered = (mindustry.world.blocks.sandbox.PowerVoid)unsafe.allocateInstance(
            mindustry.world.blocks.sandbox.PowerVoid.class);
        blockstats.add(blockStatCase("powerVoidPowered", powerVoidPowered,
            new mindustry.world.consumers.ConsumePower(2f, 0f, false)));
        var unloader = (mindustry.world.blocks.storage.Unloader)unsafe.allocateInstance(
            mindustry.world.blocks.storage.Unloader.class);
        unloader.speed = 1f;
        blockstats.add(blockStatCase("unloader", unloader));
        // Each content type's own setStats (Item, Liquid, StatusEffect, UnitType), held by the map's
        // shape. Allocated without constructors (which register content), with what setStats reads
        // set. Vars.content is an empty loader, so StatusEffect's reactive lookup and UnitType's
        // requirement scan read real (empty) content; handleContent registers the allocated effects
        // the lookup must find. The lines that format through Core.bundle (a reaction found, an
        // affinity list with transition damage) are no case here: they are held by hand, as the
        // tractor turret's status line is.
        mindustry.Vars.content = new mindustry.core.ContentLoader();
        StringJoiner contentstats = new StringJoiner(",", "[", "]");
        var statItem = (mindustry.type.Item)unsafe.allocateInstance(mindustry.type.Item.class);
        statItem.explosiveness = 0.5f;
        statItem.flammability = 0.25f;
        statItem.radioactivity = 1f;
        statItem.charge = 0.75f;
        contentstats.add(contentStatCase("item", statItem));
        var statLiquid = (mindustry.type.Liquid)unsafe.allocateInstance(mindustry.type.Liquid.class);
        statLiquid.explosiveness = 0.5f;
        statLiquid.flammability = 0.25f;
        statLiquid.temperature = 0.75f;
        statLiquid.heatCapacity = 0.4f;
        statLiquid.viscosity = 0.6f;
        contentstats.add(contentStatCase("liquid", statLiquid));
        contentstats.add(contentStatCase("statusBare", allocatedStatus(unsafe, "bare")));
        var statusMult = allocatedStatus(unsafe, "mult");
        statusMult.damageMultiplier = 1.5f;
        statusMult.speedMultiplier = 0.5f;
        statusMult.buildSpeedMultiplier = 2f;
        statusMult.dragMultiplier = 9f;
        contentstats.add(contentStatCase("statusMult", statusMult));
        var statusDamage = allocatedStatus(unsafe, "damage");
        statusDamage.damage = 0.5f;
        contentstats.add(contentStatCase("statusDamage", statusDamage));
        var statusHealing = allocatedStatus(unsafe, "healing");
        statusHealing.damage = -0.25f;
        contentstats.add(contentStatCase("statusHealing", statusHealing));
        var statusInterval = allocatedStatus(unsafe, "interval");
        statusInterval.intervalDamageTime = 30f;
        statusInterval.intervalDamage = 4f;
        contentstats.add(contentStatCase("statusInterval", statusInterval));
        var statusIntervalNoDamage = allocatedStatus(unsafe, "intervalnodamage");
        statusIntervalNoDamage.intervalDamageTime = 30f;
        contentstats.add(contentStatCase("statusIntervalNoDamage", statusIntervalNoDamage));
        var statusIntervalNoTime = allocatedStatus(unsafe, "intervalnotime");
        statusIntervalNoTime.intervalDamage = 4f;
        contentstats.add(contentStatCase("statusIntervalNoTime", statusIntervalNoTime));
        var statusOpposites = allocatedStatus(unsafe, "opposites");
        statusOpposites.opposites.add(allocatedStatus(unsafe, "oppone"));
        statusOpposites.opposites.add(allocatedStatus(unsafe, "opptwo"));
        contentstats.add(contentStatCase("statusOpposites", statusOpposites));
        var statusAffinities = allocatedStatus(unsafe, "affinities");
        statusAffinities.affinities.add(allocatedStatus(unsafe, "affone"));
        statusAffinities.affinities.add(allocatedStatus(unsafe, "afftwo"));
        contentstats.add(contentStatCase("statusAffinities", statusAffinities));
        var statusReactiveNone = allocatedStatus(unsafe, "reactivenone");
        statusReactiveNone.reactive = true;
        statusReactiveNone.affinities.add(allocatedStatus(unsafe, "affthree"));
        contentstats.add(contentStatCase("statusReactiveNone", statusReactiveNone));
        var statusReactiveMiss = allocatedStatus(unsafe, "reactivemiss");
        statusReactiveMiss.reactive = true;
        statusReactiveMiss.affinities.add(allocatedStatus(unsafe, "afffour"));
        var statusReactor = allocatedStatus(unsafe, "reactor");
        statusReactor.affinities.add(statusReactiveMiss);
        mindustry.Vars.content.handleContent(statusReactor);
        contentstats.add(contentStatCase("statusReactiveMiss", statusReactiveMiss));
        // A UnitType's sample (the Payloadc line) needs an example unit, which the port's init
        // skips until M9; the full case's sample is a plain unit, so that line's closed side shows.
        // Its firstRequirements is set back by reflection, as the generators' generationType is.
        var firstReqsField = mindustry.type.UnitType.class.getDeclaredField("firstRequirements");
        firstReqsField.setAccessible(true);
        var unitBare = (mindustry.type.UnitType)unsafe.allocateInstance(mindustry.type.UnitType.class);
        unitBare.health = 100f;
        unitBare.armor = 2f;
        unitBare.speed = 1f;
        unitBare.hitSize = 8f;
        unitBare.itemCapacity = 10;
        unitBare.maxRange = 80f;
        unitBare.flying = true;
        var bareAbility = (mindustry.entities.abilities.RegenAbility)unsafe.allocateInstance(
            mindustry.entities.abilities.RegenAbility.class);
        unitBare.abilities = Seq.with(bareAbility);
        unitBare.weapons = new Seq<>();
        unitBare.immunities = new arc.struct.ObjectSet<>();
        contentstats.add(contentStatCase("unitTypeBare", unitBare));
        var unitFull = (mindustry.type.UnitType)unsafe.allocateInstance(mindustry.type.UnitType.class);
        unitFull.health = 200f;
        unitFull.armor = 3f;
        unitFull.speed = 0.5f;
        unitFull.hitSize = 16f;
        unitFull.itemCapacity = 20;
        unitFull.maxRange = 120f;
        unitFull.crushDamage = 2f;
        unitFull.legSplashDamage = 3f;
        unitFull.legSplashRange = 10f;
        unitFull.targetAir = true;
        var fullAbility = (mindustry.entities.abilities.RegenAbility)unsafe.allocateInstance(
            mindustry.entities.abilities.RegenAbility.class);
        fullAbility.display = true;
        unitFull.abilities = Seq.with(fullAbility);
        unitFull.canBoost = true;
        unitFull.boostMultiplier = 2f;
        unitFull.mineTier = 2;
        unitFull.mineSpeed = 1.5f;
        unitFull.buildSpeed = 1.25f;
        unitFull.sample = (mindustry.gen.Unit)unsafe.allocateInstance(mindustry.gen.UnitEntity.class);
        unitFull.payloadCapacity = 64f;
        firstReqsField.set(unitFull, new mindustry.type.ItemStack[]{new mindustry.type.ItemStack(null, 3)});
        unitFull.weapons = Seq.with((mindustry.type.Weapon)unsafe.allocateInstance(mindustry.type.Weapon.class));
        unitFull.immunities = arc.struct.ObjectSet.with(allocatedStatus(unsafe, "immuneone"),
            allocatedStatus(unsafe, "immunetwo"));
        contentstats.add(contentStatCase("unitTypeFull", unitFull));
        var unitGround = (mindustry.type.UnitType)unsafe.allocateInstance(mindustry.type.UnitType.class);
        unitGround.health = 150f;
        unitGround.hitSize = 12f;
        unitGround.maxRange = 40f;
        unitGround.legSplashDamage = 3f;
        unitGround.abilities = new Seq<>();
        unitGround.mineTier = 1;
        unitGround.weapons = new Seq<>();
        unitGround.immunities = new arc.struct.ObjectSet<>();
        contentstats.add(contentStatCase("unitTypeGround", unitGround));
        return "{\"cats\":" + cats + ",\"stats\":" + stats + ",\"units\":" + unitList
            + ",\"statuses\":" + statuses + ",\"fixes\":" + fixes + ",\"script\":" + script
            + ",\"displays\":" + displays + ",\"blockstats\":" + blockstats
            + ",\"contentstats\":" + contentstats + "}\n";
    }

    static mindustry.type.StatusEffect allocatedStatus(sun.misc.Unsafe unsafe, String name) throws Exception{
        var effect = (mindustry.type.StatusEffect)unsafe.allocateInstance(mindustry.type.StatusEffect.class);
        var nameField = mindustry.ctype.MappableContent.class.getDeclaredField("name");
        nameField.setAccessible(true);
        nameField.set(effect, name);
        effect.localizedName = name;
        effect.damageMultiplier = 1f;
        effect.healthMultiplier = 1f;
        effect.speedMultiplier = 1f;
        effect.reloadMultiplier = 1f;
        effect.buildSpeedMultiplier = 1f;
        effect.affinities = new arc.struct.ObjectSet<>();
        effect.opposites = new arc.struct.ObjectSet<>();
        return effect;
    }

    static String contentStatCase(String name, mindustry.ctype.UnlockableContent content){
        content.stats = new mindustry.world.meta.Stats();
        content.setStats();
        StringJoiner out = new StringJoiner(";");
        for(var e : content.stats.toMap().entries())
            for(var v : e.value.entries()) out.add(e.key.name + ">" + v.key.name + ":" + v.value.size);
        return "{\"name\":" + Calls.encode('S', name) + ",\"shape\":" + Calls.encode('S', out.toString()) + "}";
    }

    static String blockStatCase(String name, mindustry.world.Block block,
            mindustry.world.consumers.Consume... consumers) throws Exception{
        block.stats = new mindustry.world.meta.Stats();
        block.requirements = new mindustry.type.ItemStack[]{};
        block.consumers = consumers;
        // findConsumer reads the protected builder while consumers is empty.
        var builderField = mindustry.world.Block.class.getDeclaredField("consumeBuilder");
        builderField.setAccessible(true);
        builderField.set(block, new Seq<>());
        block.size = 2;
        block.hasItems = true;
        block.itemCapacity = 10;
        block.hasLiquids = true;
        block.liquidCapacity = 20f;
        block.setStats();
        StringJoiner out = new StringJoiner(";");
        for(var e : block.stats.toMap().entries())
            for(var v : e.value.entries()) out.add(e.key.name + ">" + v.key.name + ":" + v.value.size);
        return "{\"name\":" + Calls.encode('S', name) + ",\"shape\":" + Calls.encode('S', out.toString()) + "}";
    }

    static String displayCase(String name, mindustry.world.consumers.Consume cons, float timePeriod){
        var st = new mindustry.world.meta.Stats();
        st.timePeriod = timePeriod;
        cons.display(st);
        StringJoiner out = new StringJoiner(";");
        for(var e : st.toMap().entries())
            for(var v : e.value.entries()) out.add(e.key.name + ">" + v.key.name + ":" + v.value.size);
        return "{\"name\":" + Calls.encode('S', name) + ",\"shape\":" + Calls.encode('S', out.toString()) + "}";
    }

    // The draw classes' data: each case's instance fields after its constructor, floats by their bits, a
    // Color by its text, a Blending by its four ints, an Interp by its class and its power's bits. Drawing
    // itself needs a renderer and is not recorded; this holds the port's constructors to Java's.
    static String drawerField(Object value) throws Exception{
        if(value == null) return "null";
        if(value instanceof Float f) return "{\"f\":" + Float.floatToIntBits(f) + "}";
        if(value instanceof Integer i) return "{\"i\":" + i + "}";
        if(value instanceof Boolean b) return "{\"z\":" + b + "}";
        if(value instanceof String s) return "{\"s\":" + Calls.encode('S', s) + "}";
        if(value instanceof arc.graphics.Color c) return "{\"c\":" + Calls.encode('S', c.toString()) + "}";
        if(value instanceof arc.graphics.Blending bl)
            return "{\"b\":[" + bl.src + "," + bl.dst + "," + bl.srcAlpha + "," + bl.dstAlpha + "]}";
        if(value instanceof Interp interp){
            Object power = null;
            for(var type = value.getClass(); type != null && power == null; type = type.getSuperclass()){
                try{
                    var powerField = type.getDeclaredField("power");
                    powerField.setAccessible(true);
                    power = Float.floatToIntBits(powerField.getFloat(value));
                }catch(NoSuchFieldException notHere){
                    // keep looking up the chain
                }
            }
            if(power != null)
                return "{\"p\":[" + Calls.encode('S', value.getClass().getSimpleName()) + "," + power + "]}";
            // A lambda Interp (Interp.slope and kin) has no stable class name: its samples instead.
            StringJoiner bits = new StringJoiner(",", "[", "]");
            for(float a : new float[]{0f, 0.25f, 0.5f, 0.75f, 1f})
                bits.add(Integer.toString(Float.floatToIntBits(interp.apply(a))));
            return "{\"e\":" + bits + "}";
        }
        if(value instanceof mindustry.entities.part.DrawPart.PartProgress pp){
            // A progress by its samples: three probes (warmup, reload, smoothReload, heat, recoil,
            // charge, life) with a different value in every field, so each named progress and each
            // combinator answers distinctly. Floats by their bits.
            float[][] probes = {
                {0.11f, 0.22f, 0.33f, 0.44f, 0.55f, 0.66f, 0.77f},
                {0.77f, 0.66f, 0.55f, 0.33f, 0.22f, 0.11f, 0.44f},
                {1f, 0.5f, 0.25f, 0f, 0.75f, 0.125f, 0.875f}};
            StringJoiner bits = new StringJoiner(",", "[", "]");
            for(float[] probe : probes){
                var p = new mindustry.entities.part.DrawPart.PartParams();
                p.warmup = probe[0];
                p.reload = probe[1];
                p.smoothReload = probe[2];
                p.heat = probe[3];
                p.recoil = probe[4];
                p.charge = probe[5];
                p.life = probe[6];
                bits.add(Integer.toString(Float.floatToIntBits(pp.get(p))));
            }
            return "{\"g\":" + bits + "}";
        }
        if(value instanceof arc.struct.Seq<?> seq){
            StringJoiner items = new StringJoiner(",", "[", "]");
            for(Object item : seq)
                items.add(item == null ? "null" : Calls.encode('S', item.getClass().getSimpleName()));
            return "{\"q\":" + items + "}";
        }
        if(value instanceof Object[] array){
            StringJoiner items = new StringJoiner(",", "[", "]");
            for(Object item : array)
                items.add(item == null ? "null" : Calls.encode('S', item.getClass().getSimpleName()));
            return "{\"a\":" + items + "}";
        }
        return "{\"o\":" + Calls.encode('S', value.getClass().getSimpleName()) + "}";
    }

    static String drawerCase(String name, Object drawer) throws Exception{
        java.util.TreeMap<String, String> fields = new java.util.TreeMap<>();
        for(var type = drawer.getClass(); type != null; type = type.getSuperclass()){
            for(var field : type.getDeclaredFields()){
                if(java.lang.reflect.Modifier.isStatic(field.getModifiers())) continue;
                field.setAccessible(true);
                Object held = field.get(drawer);
                // Fx isn't loaded in this harness, so an Effect a constructor took from it is still
                // null here where the port's Fx loads on require: record the type, and the spec
                // pins the exact effect by hand.
                fields.putIfAbsent(field.getName(), held == null && field.getType() == mindustry.entities.Effect.class
                    ? "{\"o\":" + Calls.encode('S', "Effect") + "}" : drawerField(held));
            }
        }
        StringJoiner out = new StringJoiner(",", "{", "}");
        for(var entry : fields.entrySet())
            out.add("\"" + entry.getKey() + "\":" + entry.getValue());
        String className = drawer.getClass().getSimpleName();
        if(className.isEmpty()) className = drawer.getClass().getSuperclass().getSimpleName();
        return "{\"name\":" + Calls.encode('S', name) + ",\"class\":"
            + Calls.encode('S', className) + ",\"fields\":" + out + "}";
    }

    static String drawers() throws Exception{
        StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]");
        cases.add(drawerCase("block", new mindustry.world.draw.DrawBlock()));
        cases.add(drawerCase("default", new mindustry.world.draw.DrawDefault()));
        cases.add(drawerCase("multi0", new mindustry.world.draw.DrawMulti()));
        cases.add(drawerCase("multi2", new mindustry.world.draw.DrawMulti(
            new mindustry.world.draw.DrawDefault(), new mindustry.world.draw.DrawRegion("-top"))));
        cases.add(drawerCase("region0", new mindustry.world.draw.DrawRegion()));
        cases.add(drawerCase("region1", new mindustry.world.draw.DrawRegion("-x")));
        cases.add(drawerCase("region2", new mindustry.world.draw.DrawRegion("-x", 2.5f)));
        cases.add(drawerCase("region3", new mindustry.world.draw.DrawRegion("-x", 2.5f, true)));
        cases.add(drawerCase("power0", new mindustry.world.draw.DrawPower()));
        cases.add(drawerCase("power1", new mindustry.world.draw.DrawPower("-p")));
        cases.add(drawerCase("flame0", new mindustry.world.draw.DrawFlame()));
        cases.add(drawerCase("flame1", new mindustry.world.draw.DrawFlame(arc.graphics.Color.valueOf("112233"))));
        cases.add(drawerCase("plasma", new mindustry.world.draw.DrawPlasma()));
        cases.add(drawerCase("fade", new mindustry.world.draw.DrawFade()));
        cases.add(drawerCase("weave", new mindustry.world.draw.DrawWeave()));
        cases.add(drawerCase("warmup", new mindustry.world.draw.DrawWarmupRegion()));
        cases.add(drawerCase("blur0", new mindustry.world.draw.DrawBlurSpin()));
        cases.add(drawerCase("blur1", new mindustry.world.draw.DrawBlurSpin("-s", 3f)));
        cases.add(drawerCase("liquidRegion0", new mindustry.world.draw.DrawLiquidRegion()));
        cases.add(drawerCase("liquidRegion1", new mindustry.world.draw.DrawLiquidRegion(null)));
        cases.add(drawerCase("liquidTile0", new mindustry.world.draw.DrawLiquidTile()));
        cases.add(drawerCase("liquidTile1", new mindustry.world.draw.DrawLiquidTile(null)));
        cases.add(drawerCase("liquidTile2", new mindustry.world.draw.DrawLiquidTile(null, 2f)));
        cases.add(drawerCase("liquidOutputs", new mindustry.world.draw.DrawLiquidOutputs()));
        cases.add(drawerCase("pumpLiquid", new mindustry.world.draw.DrawPumpLiquid()));
        cases.add(drawerCase("heatInput0", new mindustry.world.draw.DrawHeatInput()));
        cases.add(drawerCase("heatInput1", new mindustry.world.draw.DrawHeatInput("-h")));
        cases.add(drawerCase("heatOutput0", new mindustry.world.draw.DrawHeatOutput()));
        cases.add(drawerCase("heatOutput1", new mindustry.world.draw.DrawHeatOutput(2, false)));
        cases.add(drawerCase("heatRegion0", new mindustry.world.draw.DrawHeatRegion()));
        cases.add(drawerCase("heatRegion1", new mindustry.world.draw.DrawHeatRegion(5f)));
        cases.add(drawerCase("heatRegion2", new mindustry.world.draw.DrawHeatRegion("-g2")));
        cases.add(drawerCase("arcSmelt", new mindustry.world.draw.DrawArcSmelt()));
        cases.add(drawerCase("crucible", new mindustry.world.draw.DrawCrucibleFlame()));
        cases.add(drawerCase("cultivator", new mindustry.world.draw.DrawCultivator()));
        var blockParts = new mindustry.world.draw.DrawBlockParts();
        blockParts.parts.add(new mindustry.entities.part.RegionPart("-b"));
        blockParts.parts.add(new mindustry.entities.part.ShapePart());
        cases.add(drawerCase("blockParts0", new mindustry.world.draw.DrawBlockParts()));
        cases.add(drawerCase("blockParts2", blockParts));
        var turretDrawer = new mindustry.world.draw.DrawTurret("pre-");
        turretDrawer.parts.add(new mindustry.entities.part.RegionPart("-barrel"));
        cases.add(drawerCase("turret0", new mindustry.world.draw.DrawTurret()));
        cases.add(drawerCase("turret1", turretDrawer));
        cases.add(drawerCase("bubbles0", new mindustry.world.draw.DrawBubbles()));
        cases.add(drawerCase("bubbles1", new mindustry.world.draw.DrawBubbles(arc.graphics.Color.valueOf("112233"))));
        cases.add(drawerCase("cells", new mindustry.world.draw.DrawCells()));
        cases.add(drawerCase("circles0", new mindustry.world.draw.DrawCircles()));
        cases.add(drawerCase("circles1", new mindustry.world.draw.DrawCircles(arc.graphics.Color.valueOf("445566"))));
        cases.add(drawerCase("frames", new mindustry.world.draw.DrawFrames()));
        cases.add(drawerCase("glow0", new mindustry.world.draw.DrawGlowRegion()));
        cases.add(drawerCase("glowLayer", new mindustry.world.draw.DrawGlowRegion(5f)));
        cases.add(drawerCase("glowRotate", new mindustry.world.draw.DrawGlowRegion(true)));
        cases.add(drawerCase("glowSuffix", new mindustry.world.draw.DrawGlowRegion("-g")));
        cases.add(drawerCase("multiWeave", new mindustry.world.draw.DrawMultiWeave()));
        cases.add(drawerCase("particles", new mindustry.world.draw.DrawParticles()));
        cases.add(drawerCase("pistons", new mindustry.world.draw.DrawPistons()));
        cases.add(drawerCase("pulse0", new mindustry.world.draw.DrawPulseShape()));
        cases.add(drawerCase("pulse1", new mindustry.world.draw.DrawPulseShape(false)));
        cases.add(drawerCase("shape", new mindustry.world.draw.DrawShape()));
        cases.add(drawerCase("sideRegion", new mindustry.world.draw.DrawSideRegion()));
        cases.add(drawerCase("softParticles", new mindustry.world.draw.DrawSoftParticles()));
        cases.add(drawerCase("spikes0", new mindustry.world.draw.DrawSpikes()));
        cases.add(drawerCase("spikes1", new mindustry.world.draw.DrawSpikes(arc.graphics.Color.valueOf("778899"))));
        cases.add(drawerCase("regionPart0", new mindustry.entities.part.RegionPart()));
        cases.add(drawerCase("regionPart1", new mindustry.entities.part.RegionPart("-x")));
        cases.add(drawerCase("regionPart2", new mindustry.entities.part.RegionPart("-x",
            arc.graphics.Blending.additive, arc.graphics.Color.valueOf("aabbcc"))));
        cases.add(drawerCase("shapePart", new mindustry.entities.part.ShapePart()));
        cases.add(drawerCase("haloPart", new mindustry.entities.part.HaloPart()));
        cases.add(drawerCase("flarePart", new mindustry.entities.part.FlarePart()));
        cases.add(drawerCase("hoverPart", new mindustry.entities.part.HoverPart()));
        cases.add(drawerCase("spawnerPart", new mindustry.entities.part.EffectSpawnerPart()));
        var paramsSet = new mindustry.entities.part.DrawPart.PartParams();
        paramsSet.set(0.11f, 0.22f, 0.33f, 0.44f, 0.55f, 0.66f, 7f, -8f, 90f);
        paramsSet.setRecoil(0.99f);
        cases.add(drawerCase("params0", new mindustry.entities.part.DrawPart.PartParams()));
        cases.add(drawerCase("paramsSet", paramsSet));
        cases.add(drawerCase("move0", new mindustry.entities.part.DrawPart.PartMove()));
        cases.add(drawerCase("moveRot", new mindustry.entities.part.DrawPart.PartMove(
            mindustry.entities.part.DrawPart.PartProgress.heat, 1f, 2f, 3f)));
        cases.add(drawerCase("moveFull", new mindustry.entities.part.DrawPart.PartMove(
            mindustry.entities.part.DrawPart.PartProgress.reload, 1f, 2f, 3f, 4f, 5f)));
        // The PartProgress combinators, two deep at a time in a part's three progress fields (sin and
        // absin read Time.time, so the spec holds those by hand against Mathf).
        var mixA = new mindustry.entities.part.RegionPart();
        mixA.progress = mindustry.entities.part.DrawPart.PartProgress.warmup.inv().add(0.25f);
        mixA.growProgress = mindustry.entities.part.DrawPart.PartProgress.heat.slope().mul(2f);
        mixA.heatProgress = mindustry.entities.part.DrawPart.PartProgress.reload.curve(0.25f, 0.5f).clamp();
        cases.add(drawerCase("progressMixA", mixA));
        var mixB = new mindustry.entities.part.RegionPart();
        mixB.progress = mindustry.entities.part.DrawPart.PartProgress.charge.delay(0.2f)
            .add(mindustry.entities.part.DrawPart.PartProgress.life);
        mixB.growProgress = mindustry.entities.part.DrawPart.PartProgress.recoil.shorten(0.25f)
            .min(mindustry.entities.part.DrawPart.PartProgress.warmup);
        mixB.heatProgress = mindustry.entities.part.DrawPart.PartProgress.life.sustain(0.1f, 0.3f, 0.4f).mod(0.6f);
        cases.add(drawerCase("progressMixB", mixB));
        var mixC = new mindustry.entities.part.RegionPart();
        mixC.progress = mindustry.entities.part.DrawPart.PartProgress.warmup.compress(0.2f, 0.8f)
            .blend(mindustry.entities.part.DrawPart.PartProgress.heat, 0.3f);
        mixC.growProgress = mindustry.entities.part.DrawPart.PartProgress.reload.loop(0.7f)
            .mul(mindustry.entities.part.DrawPart.PartProgress.charge);
        mixC.heatProgress = mindustry.entities.part.DrawPart.PartProgress.constant(0.42f).curve(Interp.pow3In);
        cases.add(drawerCase("progressMixC", mixC));
        var mixD = new mindustry.entities.part.RegionPart();
        mixD.progress = mindustry.entities.part.DrawPart.PartProgress.warmup
            .apply(mindustry.entities.part.DrawPart.PartProgress.heat, (a, b) -> a * 2f - b);
        cases.add(drawerCase("progressMixD", mixD));
        cases.add(drawerCase("blendingNormal", arc.graphics.Blending.normal));
        cases.add(drawerCase("blendingAdditive", arc.graphics.Blending.additive));
        cases.add(drawerCase("blendingDisabled", arc.graphics.Blending.disabled));
        cases.add(drawerCase("blending2", new arc.graphics.Blending(3, 4)));
        cases.add(drawerCase("blending4", new arc.graphics.Blending(3, 4, 5, 6)));
        return cases.toString();
    }

    static String team() throws Exception{
        StringJoiner pal = new StringJoiner(",\n", "[\n", "\n]");
        for(java.lang.reflect.Field f : mindustry.graphics.Pal.class.getFields()){
            pal.add("{\"name\": " + Calls.encode('S', f.getName()) + ", \"color\": "
                + TypedCalls.encode('Y', f.get(null)) + "}");
        }
        StringJoiner teams = new StringJoiner(",\n", "[\n", "\n]");
        for(mindustry.game.Team t : mindustry.game.Team.all){
            StringJoiner palette = new StringJoiner(", ", "[", "]"), palettei = new StringJoiner(", ", "[", "]");
            for(arc.graphics.Color c : t.palette) palette.add(TypedCalls.encode('Y', c));
            for(int v : t.palettei) palettei.add(Integer.toString(v));
            teams.add("{\"id\": " + t.id + ", \"name\": " + Calls.encode('S', t.name) + ", \"color\": "
                + TypedCalls.encode('Y', t.color) + ", \"palette\": " + palette + ", \"palettei\": " + palettei
                + ", \"hasPalette\": " + t.hasPalette + ", \"ignoreUnitCap\": " + t.ignoreUnitCap + "}");
        }
        StringJoiner base = new StringJoiner(", ", "[", "]");
        for(mindustry.game.Team t : mindustry.game.Team.baseTeams) base.add(t == null ? "null" : Integer.toString(t.id));
        return "{\"pal\": " + pal + ",\n\"teams\": " + teams + ",\n\"baseTeams\": " + base + "}\n";
    }

    static String color(){
        TypedCalls c = new TypedCalls(), m = new TypedCalls();
        Rand r = new Rand(41);
        arc.graphics.Color[] statics = {arc.graphics.Color.white, arc.graphics.Color.lightGray, arc.graphics.Color.gray,
            arc.graphics.Color.darkGray, arc.graphics.Color.black, arc.graphics.Color.clear, arc.graphics.Color.blue,
            arc.graphics.Color.navy, arc.graphics.Color.royal, arc.graphics.Color.slate, arc.graphics.Color.sky,
            arc.graphics.Color.cyan, arc.graphics.Color.teal, arc.graphics.Color.green, arc.graphics.Color.acid,
            arc.graphics.Color.lime, arc.graphics.Color.forest, arc.graphics.Color.olive, arc.graphics.Color.yellow,
            arc.graphics.Color.gold, arc.graphics.Color.goldenrod, arc.graphics.Color.orange, arc.graphics.Color.brown,
            arc.graphics.Color.tan, arc.graphics.Color.brick, arc.graphics.Color.red, arc.graphics.Color.scarlet,
            arc.graphics.Color.crimson, arc.graphics.Color.coral, arc.graphics.Color.salmon, arc.graphics.Color.pink,
            arc.graphics.Color.magenta, arc.graphics.Color.purple, arc.graphics.Color.violet, arc.graphics.Color.maroon};
        String[] names = {"white", "lightGray", "gray", "darkGray", "black", "clear", "blue", "navy", "royal", "slate",
            "sky", "cyan", "teal", "green", "acid", "lime", "forest", "olive", "yellow", "gold", "goldenrod", "orange",
            "brown", "tan", "brick", "red", "scarlet", "crimson", "coral", "salmon", "pink", "magenta", "purple", "violet",
            "maroon"};
        for(int i = 0; i < statics.length; i++) c.call(names[i], ">Y", statics[i]);
        c.call("whiteFloatBits", ">F", arc.graphics.Color.whiteFloatBits);
        c.call("clearFloatBits", ">F", arc.graphics.Color.clearFloatBits);
        c.call("blackFloatBits", ">F", arc.graphics.Color.blackFloatBits);
        c.call("whiteRgba", ">I", arc.graphics.Color.whiteRgba);
        c.call("clearRgba", ">I", arc.graphics.Color.clearRgba);
        c.call("blackRgba", ">I", arc.graphics.Color.blackRgba);

        float nan = Float.NaN, inf = Float.POSITIVE_INFINITY;
        List<Float> fs = new ArrayList<>(Arrays.asList(0f, -0f, 1f, 0.5f, -1f, 2f, 0.25f, 1f / 255f, 254.5f / 255f,
            0.999f, 1e-30f, nan, inf, -inf, 360f, 359.5f, 720f, -30f, 100f, 50f, 0.1f, 75.3f, Float.MIN_VALUE,
            Math.nextDown(1f), 127.5f / 255f, 60f, 300f));
        for(int i = 0; i < 12; i++) fs.add(r.random(-2f, 2f));
        for(int i = 0; i < 6; i++) fs.add(r.random(0f, 400f));
        List<Integer> is = new ArrayList<>(Arrays.asList(0, 1, -1, 255, 256, -256, Integer.MAX_VALUE, Integer.MIN_VALUE,
            0x12345678, 0xff00ff80, 0x80000000 | 0x7f, 0x01000000, 0xfeffffff, 0x7f800000, 0xff7fffff, 0x00ff0000));
        for(int i = 0; i < 12; i++) is.add(r.nextInt());
        int[] channels = {0, 1, 127, 128, 254, 255, 256, -1, 300, 77};

        List<arc.graphics.Color> colors = new ArrayList<>();
        for(int i = 0; i < statics.length; i += 3) colors.add(new arc.graphics.Color(statics[i]));
        colors.add(rawColor(0.5f, 0.25f, 0.75f, 1f));
        colors.add(rawColor(1f, 1f, 1f, 0.5f));
        colors.add(rawColor(1.5f, -0.5f, 2f, -1f));
        colors.add(rawColor(-0f, 0f, -0f, 1f));
        colors.add(rawColor(nan, 0.5f, 0.5f, 1f));
        colors.add(rawColor(0.5f, nan, 0.2f, nan));
        colors.add(rawColor(inf, -inf, 0.3f, 1f));
        colors.add(rawColor(1e-30f, 1e-8f, 0.999999f, 1f));
        colors.add(rawColor(254.5f / 255f, 0.5f / 255f, 127.5f / 255f, 1f));
        colors.add(rawColor(Float.MIN_VALUE, Math.nextDown(1f), 0.1f, 0.9f));
        colors.add(rawColor(0.3f, 0.3f, 0.3f, 0.3f));
        colors.add(rawColor(0.5f, 0.5f, 0.2f, 1f));
        colors.add(rawColor(0.2f, 0.5f, 0.5f, 1f));
        colors.add(rawColor(0.5f, 0.2f, 0.5f, 1f));
        colors.add(rawColor(0f, 0f, 0f, 0f));
        for(int i = 0; i < 18; i++) colors.add(rawColor(r.random(0f, 1f), r.random(0f, 1f), r.random(0f, 1f), r.random(0f, 1f)));
        for(int i = 0; i < 6; i++) colors.add(rawColor(r.random(-0.5f, 1.5f), r.random(-0.5f, 1.5f), r.random(-0.5f, 1.5f), r.random(-0.5f, 1.5f)));
        for(int i = 0; i < 6; i++) colors.add(new arc.graphics.Color(r.nextInt()));

        // The statics of numbers.
        for(int i = 0; i < 90; i++){
            float a = fs.get(r.random(0, fs.size() - 1)), b = fs.get(r.random(0, fs.size() - 1));
            float d = fs.get(r.random(0, fs.size() - 1)), e = fs.get(r.random(0, fs.size() - 1));
            if(i % 3 == 0){ a = r.random(0f, 1f); b = r.random(0f, 1f); d = r.random(0f, 1f); e = r.random(0f, 1f); }
            c.call("toFloatBits", "FFFF>F", arc.graphics.Color.toFloatBits(a, b, d, e), a, b, d, e);
            c.call("toDoubleBits", "FFFF>D", arc.graphics.Color.toDoubleBits(a, b, d, e), a, b, d, e);
            c.call("rgb565", "FFF>I", arc.graphics.Color.rgb565(a, b, d), a, b, d);
            c.call("rgba4444", "FFFF>I", arc.graphics.Color.rgba4444(a, b, d, e), a, b, d, e);
            c.call("rgb888", "FFF>I", arc.graphics.Color.rgb888(a, b, d), a, b, d);
            c.call("rgba8888", "FFFF>I", arc.graphics.Color.rgba8888(a, b, d, e), a, b, d, e);
            c.call("argb8888", "FFFF>I", arc.graphics.Color.argb8888(a, b, d, e), a, b, d, e);
            c.call("luminanceAlpha", "FF>I", arc.graphics.Color.luminanceAlpha(a, b), a, b);
            int ca = channels[r.random(0, channels.length - 1)], cb = channels[r.random(0, channels.length - 1)];
            int cc = channels[r.random(0, channels.length - 1)], cd = channels[r.random(0, channels.length - 1)];
            c.call("toFloatBitsInt", "IIII>F", arc.graphics.Color.toFloatBits(ca, cb, cc, cd), ca, cb, cc, cd);
            c.call("toDoubleBitsInt", "IIII>D", arc.graphics.Color.toDoubleBits(ca, cb, cc, cd), ca, cb, cc, cd);
            c.call("abgr", "IIII>I", arc.graphics.Color.abgr(ca, cb, cc, cd), ca, cb, cc, cd);
            c.call("packRgba", "IIII>I", arc.graphics.Color.packRgba(ca, cb, cc, cd), ca, cb, cc, cd);
            c.call("rgb", "III>Y", arc.graphics.Color.rgb(ca, cb, cc), ca, cb, cc);
            int ia = is.get(r.random(0, is.size() - 1)), ib = is.get(r.random(0, is.size() - 1));
            c.call("muliInt", "II>I", arc.graphics.Color.muli(ia, ib), ia, ib);
            c.call("muli", "IF>I", arc.graphics.Color.muli(ia, a * 2f), ia, a * 2f);
        }
        for(float f : fs){
            c.call("alpha", "F>I", arc.graphics.Color.alpha(f), f);
            c.call("grays", "F>Y", arc.graphics.Color.grays(f), f);
            c.call("floatToIntColor", "F>I", arc.graphics.Color.floatToIntColor(f), f);
        }
        for(int i = 0; i < 30; i++){
            float f = Float.intBitsToFloat(r.nextInt());
            c.call("floatToIntColor", "F>I", arc.graphics.Color.floatToIntColor(f), f);
        }
        for(int v : is){
            c.call("intToFloatColor", "I>F", arc.graphics.Color.intToFloatColor(v), v);
            c.call("floatToIntColor", "F>I", arc.graphics.Color.floatToIntColor(arc.graphics.Color.intToFloatColor(v)), arc.graphics.Color.intToFloatColor(v));
            c.call("ri", "I>I", arc.graphics.Color.ri(v), v);
            c.call("gi", "I>I", arc.graphics.Color.gi(v), v);
            c.call("bi", "I>I", arc.graphics.Color.bi(v), v);
            c.call("ai", "I>I", arc.graphics.Color.ai(v), v);
            c.call("new", "I>Y", new arc.graphics.Color(v), v);
        }
        float[] hues = {-10f, 0f, 30f, 59.99f, 60f, 119f, 180f, 240f, 300f, 359f, 360f, 361f, nan, -0f};
        float[] percents = {-5f, 0f, 25f, 50f, 99.9f, 100f, 101f, nan};
        for(int i = 0; i < 60; i++){
            float h = i % 2 == 0 ? hues[r.random(0, hues.length - 1)] : r.random(0f, 360f);
            float s = i % 3 == 0 ? percents[r.random(0, percents.length - 1)] : r.random(0f, 100f);
            float v = i % 5 == 0 ? percents[r.random(0, percents.length - 1)] : r.random(0f, 100f);
            float al = fs.get(r.random(0, fs.size() - 1));
            c.call("HSVtoRGB", "FFF>Y", arc.graphics.Color.HSVtoRGB(h, s, v), h, s, v);
            c.call("HSVtoRGB", "FFFF>Y", arc.graphics.Color.HSVtoRGB(h, s, v, al), h, s, v, al);
            arc.graphics.Color target = colors.get(r.random(0, colors.size() - 1));
            c.call("HSVtoRGB", "FFFY>Y", arc.graphics.Color.HSVtoRGB(h, s, v, new arc.graphics.Color(target)), h, s, v, target);
            float rr = r.random(-0.2f, 1.2f), gg = r.random(-0.2f, 1.2f), bb = i % 4 == 0 ? rr : r.random(-0.2f, 1.2f);
            c.call("RGBtoHSV", "FFF>K", arc.graphics.Color.RGBtoHSV(rr, gg, bb), rr, gg, bb);
        }
        c.call("new", ">Y", new arc.graphics.Color());
        for(int i = 0; i < 20; i++){
            float a = fs.get(r.random(0, fs.size() - 1)), b = fs.get(r.random(0, fs.size() - 1)), d = fs.get(r.random(0, fs.size() - 1));
            float e = fs.get(r.random(0, fs.size() - 1));
            c.call("new", "FFFF>Y", new arc.graphics.Color(a, b, d, e), a, b, d, e);
            c.call("new", "FFF>Y", new arc.graphics.Color(a, b, d), a, b, d);
        }
        String[] hexes = {"ffffff", "#ff8000", "ff800080", "#FF800080", "0a0b0c", "000000ff", "ffffffff", "1234567",
            "123456789", "gg0000", "١٢ffff", "ＡＢcdef", "##ffffff", "#123456", "fFfFfF7f", "abcdef0"};
        for(String h : hexes){
            c.attempt("valueOf", "S>Y", () -> arc.graphics.Color.valueOf(h), h);
            arc.graphics.Color target = colors.get(r.random(0, colors.size() - 1));
            c.attempt("valueOf", "YS>Y", () -> arc.graphics.Color.valueOf(new arc.graphics.Color(target), h), target, h);
        }
        for(String h : new String[]{"#12", "", "#", "12345", "#fffff"}){
            c.attempt("valueOf", "S>Y", () -> arc.graphics.Color.valueOf(h), h);
        }

        // Each method on each color, the receiver a fresh copy.
        String[] prefixes = {"", "ab", "é", "1234567890"};
        for(int k = 0; k < colors.size(); k++){
            arc.graphics.Color col = colors.get(k);
            c.on("rgb565", "Y>I", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.rgb565());
            c.on("rgba4444", "Y>I", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.rgba4444());
            c.on("rgb888", "Y>I", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.rgb888());
            c.on("rgba8888", "Y>I", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.rgba8888());
            c.on("argb8888", "Y>I", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.argb8888());
            c.on("abgr", "Y>I", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.abgr());
            c.on("rgba", "Y>I", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.rgba());
            c.on("toFloatBits", "Y>F", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.toFloatBits());
            c.on("toDoubleBits", "Y>D", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.toDoubleBits());
            c.on("hashCode", "Y>I", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.hashCode());
            c.on("toString", "Y>S", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.toString());
            String prefix = prefixes[k % prefixes.length];
            c.on("toString", "YS>S", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> {
                StringBuilder b = new StringBuilder(prefix);
                x.toString(b);
                return b.toString();
            }, prefix);
            c.on("sum", "Y>F", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.sum());
            c.on("hue", "Y>F", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.hue());
            c.on("saturation", "Y>F", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.saturation());
            c.on("value", "Y>F", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.value());
            c.on("cpy", "Y>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.cpy());
            c.on("inv", "Y>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.inv());
            c.on("premultiplyAlpha", "Y>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.premultiplyAlpha());
            c.on("clamp", "Y>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.clamp());
            c.on("toHsv", "YA>A", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.toHsv(new float[3]), (Object)new float[3]);
            c.call("RGBtoHSV", "Y>K", arc.graphics.Color.RGBtoHSV(new arc.graphics.Color(col)), col);
            c.call("new", "Y>Y", new arc.graphics.Color(col), col);
            c.on("equals", "YY>Z", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.equals(new arc.graphics.Color(col)), col);
            c.on("diff", "YY>F", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.diff(new arc.graphics.Color(col)), col);

            for(int n = 0; n < 3; n++){
                float f = fs.get(r.random(0, fs.size() - 1));
                c.on("mul", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.mul(f), f);
                c.on("mula", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.mula(f), f);
                c.on("mulA", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.mulA(f), f);
                c.on("hue", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.hue(f), f);
                c.on("saturation", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.saturation(f), f);
                c.on("value", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.value(f), f);
                c.on("shiftHue", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.shiftHue(f), f);
                c.on("shiftSaturation", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.shiftSaturation(f), f);
                c.on("shiftValue", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.shiftValue(f), f);
            }
            float f = fs.get(r.random(0, fs.size() - 1));
            c.on("rFloat", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.r(f), f);
            c.on("gFloat", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.g(f), f);
            c.on("bFloat", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.b(f), f);
            c.on("aFloat", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.a(f), f);
            float bitsFloat = k % 2 == 0 ? Float.intBitsToFloat(r.nextInt()) : arc.graphics.Color.toFloatBits(r.random(0f, 1f), r.random(0f, 1f), r.random(0f, 1f), r.random(0f, 1f));
            c.on("abgr8888", "YF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.abgr8888(bitsFloat), bitsFloat);
            double bitsDouble = k % 2 == 0 ? Double.longBitsToDouble(r.nextLong()) : arc.graphics.Color.toDoubleBits(r.random(0f, 1f), r.random(0f, 1f), r.random(0f, 1f), r.random(0f, 1f));
            c.on("fromDouble", "YD>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.fromDouble(bitsDouble), bitsDouble);

            float h = k % 2 == 0 ? hues[r.random(0, hues.length - 1)] : r.random(-400f, 800f);
            float s = r.random(-0.2f, 1.2f), v = k % 3 == 0 ? fs.get(r.random(0, fs.size() - 1)) : r.random(0f, 1f);
            c.on("fromHsv", "YFFF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.fromHsv(h, s, v), h, s, v);
            c.on("fromHsv", "YA>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.fromHsv(new float[]{v, h, s}), (Object)new float[]{v, h, s});

            float a1 = fs.get(r.random(0, fs.size() - 1)), a2 = r.random(-1f, 2f), a3 = r.random(0f, 1f), a4 = fs.get(r.random(0, fs.size() - 1));
            float t = k % 4 == 0 ? fs.get(r.random(0, fs.size() - 1)) : r.random(0f, 1f);
            c.on("set", "YFFFF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.set(a1, a2, a3, a4), a1, a2, a3, a4);
            c.on("set", "YFFF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.set(a1, a2, a3), a1, a2, a3);
            c.on("add", "YFFFF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.add(a1, a2, a3, a4), a1, a2, a3, a4);
            c.on("add", "YFFF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.add(a2, a3, a1), a2, a3, a1);
            c.on("sub", "YFFFF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.sub(a1, a2, a3, a4), a1, a2, a3, a4);
            c.on("sub", "YFFF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.sub(a3, a1, a2), a3, a1, a2);
            c.on("mul", "YFFFF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.mul(a1, a2, a3, a4), a1, a2, a3, a4);
            c.on("lerp", "YFFFFF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.lerp(a1, a2, a3, a4, t), a1, a2, a3, a4, t);
            Vec3 vec = new Vec3(a2, a3, a1);
            c.on("set", "YT>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.set(vec), vec);

            int value = is.get(r.random(0, is.size() - 1));
            c.on("rgb565", "YI>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.rgb565(value), value);
            c.on("rgba4444", "YI>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.rgba4444(value), value);
            c.on("rgb888", "YI>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.rgb888(value), value);
            c.on("rgba8888", "YI>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.rgba8888(value), value);
            c.on("argb8888", "YI>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.argb8888(value), value);
            c.on("setInt", "YI>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.set(value), value);

            for(int n = 0; n < 2; n++){
                arc.graphics.Color o = colors.get(r.random(0, colors.size() - 1));
                float by = n == 0 ? r.random(0f, 1f) : fs.get(r.random(0, fs.size() - 1));
                c.on("mul", "YY>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.mul(new arc.graphics.Color(o)), o);
                c.on("add", "YY>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.add(new arc.graphics.Color(o)), o);
                c.on("sub", "YY>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.sub(new arc.graphics.Color(o)), o);
                c.on("set", "YY>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.set(new arc.graphics.Color(o)), o);
                c.on("lerp", "YYF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.lerp(new arc.graphics.Color(o), by), o, by);
                c.on("diff", "YY>F", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.diff(new arc.graphics.Color(o)), o);
                c.on("dst", "YY>F", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.dst(new arc.graphics.Color(o)), o);
                c.on("equals", "YY>Z", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.equals(new arc.graphics.Color(o)), o);
                c.on("write", "YY>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.write(new arc.graphics.Color(o)), o);
            }
            int count = 1 + k % 4;
            arc.graphics.Color[] list = new arc.graphics.Color[count];
            for(int n = 0; n < count; n++) list[n] = new arc.graphics.Color(colors.get(r.random(0, colors.size() - 1)));
            float[] along = {0f, 0.3f, 0.5f, 0.999f, 1f, 1.5f, -0.5f, nan, r.random(0f, 1f)};
            float sAlong = along[k % along.length];
            c.on("lerp", "YOF>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.lerp(list, sAlong), (Object)list, sAlong);
        }
        // rand and randHue draw from Mathf.rand.
        Mathf.rand.setSeed(7);
        c.call("@seed", "N>F", 0f, 7L);
        for(int k = 0; k < 6; k++){
            arc.graphics.Color col = colors.get(k * 5);
            c.on("rand", "Y>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.rand());
            c.on("randHue", "Y>Y", new arc.graphics.Color(col), new arc.graphics.Color(col), x -> x.randHue());
        }

        // Colors, as one script: the map's keys in order, every lookup, then a put and a reset.
        arc.graphics.Colors.reset();
        m.call("keys", ">S", arc.graphics.Colors.getColors().orderedKeys().toString(","));
        for(String key : arc.graphics.Colors.getColors().orderedKeys()) m.call("get", "S>Y", arc.graphics.Colors.get(key), key);
        for(String key : new String[]{"nope", "Red", "", "light_gray", "LIGHTGRAY"}) m.call("get", "S>Y", arc.graphics.Colors.get(key), key);
        arc.graphics.Color custom = arc.graphics.Color.valueOf("123456");
        m.call("put", "SY>Y", arc.graphics.Colors.put("custom", custom), "custom", custom);
        m.call("get", "S>Y", arc.graphics.Colors.get("custom"), "custom");
        m.call("put", "SY>Y", arc.graphics.Colors.put("custom", arc.graphics.Color.violet), "custom", arc.graphics.Color.violet);
        m.call("put", "SY>Y", arc.graphics.Colors.put("red", arc.graphics.Color.sky), "red", arc.graphics.Color.sky);
        m.call("keys", ">S", arc.graphics.Colors.getColors().orderedKeys().toString(","));
        arc.graphics.Colors.reset();
        m.call("reset", ">Y", null);
        m.call("get", "S>Y", arc.graphics.Colors.get("custom"), "custom");
        m.call("get", "S>Y", arc.graphics.Colors.get("red"), "red");
        m.call("keys", ">S", arc.graphics.Colors.getColors().orderedKeys().toString(","));
        return "{\"calls\": " + c.out + ",\n\"colors\": " + m.out + "}\n";
    }

    /**
     * The rest of Strings, through TypedCalls: each helper on hand-picked text (Unicode, the edges of each rule) and on
     * random text, the throwable helpers on Throwables with stack traces set by hand (StackTraceElement's four-argument
     * constructor, so no module or class loader shows), and undeflate on what Java's deflate wrote. Truncations never
     * split a surrogate pair here: a lone surrogate can't be written as UTF-8, so the spec checks those by hand.
     */
    static String stringHelpers(){
        TypedCalls t = new TypedCalls();
        Rand r = new Rand(71);
        t.call("utf8", ">S", Strings.utf8.name());
        t.call("ascii", ">S", Strings.ascii.name());

        List<String> texts = new ArrayList<>(Arrays.asList("", "a", "abc", "The quick brown fox jumps over the lazy dog",
            "\u00e9t\u00e9", "\u65e5\u672c", "\ud83d\ude00", "x".repeat(55), "x".repeat(56), "x".repeat(63), "x".repeat(64),
            "x".repeat(65), "y".repeat(119), "y".repeat(120), "z".repeat(1000)));
        for(String s : texts){
            byte[] h = Strings.sha256(s);
            t.call("sha256", "S>L", h, s);
            t.call("bytesToHex", "L>S", Strings.bytesToHex(h), h);
            t.call("undeflate", "L>S", Strings.undeflate(Strings.deflate(s)), Strings.deflate(s));
        }
        // Surrogates that aren't half of a pair: getBytes writes each as '?'.
        for(String s : new String[]{"\ud800", "a\udc00b", "\udc00\ud800", "\ud83d\ude00\ud83d", "x\udfff"}){
            t.call("sha256", "S>L", Strings.sha256(s), s);
            byte[] z = Strings.deflate(s);
            t.call("undeflate", "L>S", Strings.undeflate(z), z);
            t.call("encode", "S>S", Strings.encode(s), s);
        }
        // Bytes that aren't UTF-8, deflated: new String(bytes, utf8) writes U+FFFD for each malformed sequence.
        int[][] malformed = {{0x80}, {0xbf, 0x41}, {0xc0, 0x80}, {0xc1, 0xbf}, {0xc2}, {0xc2, 0x41}, {0xdf, 0xbf},
            {0xe0, 0x80, 0x80}, {0xe0, 0x9f, 0xbf}, {0xe0, 0xa0}, {0xe0, 0xa0, 0x41}, {0xe0, 0xa0, 0x80}, {0xe2, 0x82},
            {0xe2, 0x82, 0xac}, {0xe2, 0x41, 0xac}, {0xed, 0xa0, 0x80}, {0xed, 0x9f, 0xbf}, {0xed, 0xbf, 0xbf},
            {0xed, 0xa0}, {0xef, 0xbf, 0xbf}, {0xf0, 0x8f, 0xbf, 0xbf}, {0xf0, 0x90, 0x80, 0x80}, {0xf0, 0x90, 0x80},
            {0xf0, 0x90}, {0xf0}, {0xf0, 0x8f}, {0xf0, 0x8f, 0x80}, {0xf4, 0x8f, 0xbf, 0xbf}, {0xf4, 0x90, 0x80, 0x80},
            {0xf4, 0x90}, {0xf4, 0x90, 0x80}, {0xf5, 0x80, 0x80, 0x80}, {0xf5}, {0xf8, 0x88, 0x80, 0x80, 0x80}, {0xfe},
            {0xff, 0x41}, {0xf0, 0x9f, 0x98}, {0xf0, 0x9f, 0x98, 0x41}, {0xf0, 0x9f, 0x41, 0x41}, {0xf0, 0x41},
            {0xf1, 0x80, 0x41}, {0xe1, 0x41, 0x80}, {0xe1, 0x80}, {0xe1, 0x80, 0x41}, {0xc2, 0xa9, 0xe2, 0x82, 0xac},
            {0x41, 0xe2, 0x82}, {0xf0, 0x9f, 0x98, 0x80, 0x80}};
        List<byte[]> raw = new ArrayList<>();
        for(int[] m : malformed){
            byte[] b = new byte[m.length];
            for(int i = 0; i < m.length; i++) b[i] = (byte)m[i];
            raw.add(b);
        }
        int[] bytePool = {0x41, 0x80, 0x8f, 0x90, 0x9f, 0xa0, 0xbf, 0xc0, 0xc1, 0xc2, 0xdf, 0xe0, 0xe1, 0xed, 0xee, 0xef,
            0xf0, 0xf1, 0xf3, 0xf4, 0xf5, 0xf8, 0xff};
        for(int i = 0; i < 1200; i++){
            byte[] b = new byte[r.random(1, 7)];
            for(int k = 0; k < b.length; k++){
                b[k] = (byte)(r.chance(0.8) ? bytePool[r.random(0, bytePool.length - 1)] : r.random(0, 255));
            }
            raw.add(b);
        }
        for(byte[] b : raw){
            byte[] z = TypedCalls.deflateBytes(b);
            t.call("undeflate", "L>S", Strings.undeflate(z), z);
        }
        byte[] every = new byte[256];
        for(int i = 0; i < 256; i++) every[i] = (byte)i;
        t.call("bytesToHex", "L>S", Strings.bytesToHex(every), every);
        t.call("bytesToHex", "L>S", Strings.bytesToHex(new byte[0]), new byte[0]);

        List<Long> sizes = new ArrayList<>(Arrays.asList(0L, 1L, -1L, 999L, -999L, 1000L, -1000L, 1049L, 1050L, 1051L,
            -1050L, 1149L, 1150L, 1151L, 1250L, 2550L, 999949L, 999950L, -999950L, -999949L, 999999L, 1000000L, 1500000L,
            999_949_999L, 999_950_000L, 1L << 40, Long.MAX_VALUE, Long.MIN_VALUE, Long.MIN_VALUE + 1, -1234567L,
            1_000_000_000_000_000_000L, 3599999L, 3600000L, 59999L, 60000L, 86399999L, 360000000000L));
        for(int i = 0; i < 60; i++) sizes.add(r.nextLong() >> r.random(0, 63));
        for(int i = 0; i < 60; i++) sizes.add((long)r.random(-2000000, 2000000));
        for(long n : sizes){
            t.call("formatByteCount", "J>S", Strings.formatByteCount(n), n);
            t.call("formatMillis", "J>S", Strings.formatMillis(n), n);
        }

        for(String p : new String[]{"", "a", "a.txt", "dir/a.txt", "dir.d/a", "dir.d/a.b.c", ".hidden", "a.", "/", "/a/b/",
            "a/b/.c", "C:\\dir\\file.txt", "\u00e9/\u00e8.\u00e7", "a..b", "x/y.z/w", "maps/\ud83d\ude00.msav"}){
            t.call("getFileExtension", "S>S", Strings.getFileExtension(p), p);
            t.call("getFileName", "S>S", Strings.getFileName(p), p);
            t.call("getFileNameWithoutExtension", "S>S", Strings.getFileNameWithoutExtension(p), p);
        }

        String[][] matchPairs = {{"", "x"}, {"a", "ABC"}, {"Bc", "abc"}, {"x", "abc"}, {"abc", "ab"}, {"\u00c9", "caf\u00e9"},
            {"i\u0307", "\u0130stanbul"}, {"\u0130", "i\u0307x"}, {"\ud801\udc28", "\ud801\udc00\ud801\udc01"},
            {"\u00df", "STRASSE"}, {"\u01c5", "\u01c4"}, {"\u212a", "k"}, {"\u0399", "\u03b9"}, {"ab", ""}, {null, "a"},
            {"a", null}, {null, null}, {"", null}, {"\u2c6f", "\u0250"},
            {"\ud801", "\ud801\udc00"}, {"\udc28", "\ud801\udc00"}, {"\udc00", "\ud801\udc28"}};
        for(String[] p : matchPairs) t.call("matches", "SS>Z", Strings.matches(p[0], p[1]), p[0], p[1]);

        String[][] countPairs = {{"aaaa", "aa"}, {"abcabc", "bc"}, {"", "a"}, {"\u00e9\u00e9", "\u00e9"}, {"abc", "abcd"},
            {"a.b.c", "."}, {"\ud83d\ude00\ud83d\ude00", "\ud83d\ude00"},
            {"\ud83d\ude00\ud83d", "\ud83d"}, {"x\udc00", "\udc00"}};
        for(String[] p : countPairs) t.call("count", "SS>I", Strings.count(p[0], p[1]), p[0], p[1]);
        Object[][] charCounts = {{"hello", (int)'l'}, {"h\u00e9ll\u00e9", 0xe9}, {"\ud83d\ude00", 0xd83d}, {"abc", (int)'z'},
            {"", (int)'a'}, {"a\u0000b\u0000", 0},
            {"\ud83d\ude00\ud83d", 0xd83d}};
        for(Object[] p : charCounts){
            int ch = (Integer)p[1];
            t.call("count", "SI>I", Strings.count((String)p[0], (char)ch), p[0], ch);
        }

        Object[][] truncations = {{"hello", 3}, {"hello", 5}, {"hello", 10}, {"hello", 0}, {"\u00e9t\u00e9", 2},
            {"\ud83d\ude00x", 2}, {"", 0}, {"abc", -1},
            {"\ud83d\ude00x", 1}, {"a\ud83d\ude00", 2}, {"\ud83d\ude00", 0}};
        for(Object[] p : truncations){
            String s = (String)p[0];
            int n = (Integer)p[1];
            t.attempt("truncate", "SI>S", () -> Strings.truncate(s, n), s, n);
            t.attempt("truncate", "SIS>S", () -> Strings.truncate(s, n, "..."), s, n, "...");
        }

        List<String> markup = new ArrayList<>(Arrays.asList("", "plain", "[red]hi[]", "[[escaped", "[#ff0000]x",
            "[#12]", "[#1]", "[#123456789]", "[#12345678]", "[unknown]x", "[", "a[", "[RED]", "[]", "[ red]", "[#ggg]",
            "[#ffffff", "[[[red]]]", "[light_gray]", "[lightgray]x[]", "[#]", "]", "[#ABCDEF]a[#abcdef]b", "[\u00e9]",
            "\u00e9[red]\u00e8", "[clear][black]", "[accent]", "[scarlet][[x]"));
        String alphabet = "[]#abcdefABCDEF0123456789 redREDwhite_x\u00e9";
        for(int i = 0; i < 80; i++){
            int len = r.random(0, 16);
            StringBuilder b = new StringBuilder();
            for(int j = 0; j < len; j++) b.append(alphabet.charAt(r.random(0, alphabet.length() - 1)));
            markup.add(b.toString());
        }
        for(String s : markup) t.call("stripColors", "S>S", Strings.stripColors(s), s);
        for(String s : new String[]{"", "abc", "\ue000", "a\ue001b", "\uf8ff\uf900\ue7ff", "\ud83d\ude00",
            "\u00e9\ue123\u00e8", "\ud7ff\ue000x", "\udfff\ue000", "\ud83d"}){
            t.call("stripGlyphs", "S>S", Strings.stripGlyphs(s), s);
        }

        for(String s : new String[]{"test", "test.txt", "test/test", "CON", "CON.a/test", ".", "..", "..txt", "con",
            "Con.txt", "COM1", "COM10", "LPT9.x", "lpt0", "AUX.", "NUL.\n", "CON\n", "PRN.a\u2028b", "PRN.a\u0085b",
            "PRN.a\rb", "ab/cd", "a\0b", "'", "!", "a:b*c?d|e<f>g\"h\\i", "...", "\u00e9t\u00e9", "CONX", "xCON", "COM",
            "LPT\u0661", "con.msch", "nul.a.b", "", "CON.\ud83d",
            "Aux.\ud83d\ude00", "CON.\u2029", "CON.\u0085x", "lPt5.TXT"}){
            t.call("sanitizeFilename", "S>S", Strings.sanitizeFilename(s), s);
            t.call("isSafeFilename", "S>Z", Strings.isSafeFilename(s), s);
        }

        for(String s : new String[]{"", "abc", "a b", "a+b&c=d", "~!@#$%^&*()_-.", "\u00e9", "\u65e5\u672c", "\ud83d\ude00",
            "\n\t", "AZaz09", "\u007f\u0080"}){
            t.call("encode", "S>S", Strings.encode(s), s);
        }

        Object[][] formats = {{"no args"}, {"@", "x"}, {"@ and @", "a", 1}, {"@@@", "a"}, {"x@y", null}, {"@", true},
            {"@ @", 1.5f, -0.25f}, {"@", new int[]{1, 2}}, {"@", new Object[]{"a", new int[]{3}, null}}, {"no @ here"},
            {"@", arc.graphics.Color.red}, {"@ @ @", "only one"}, {"\u00e9@\u00e8", "\u00e7"}, {"@@", 5, 6, 7},
            {"[@]", -2147483648}, {"@", new Object[0]}};
        for(Object[] f : formats){
            String text = (String)f[0];
            Object[] args = Arrays.copyOfRange(f, 1, f.length);
            t.call("format", "Sg>S", Strings.format(text, args), text, args);
        }

        String[][] joins = {{",", "a", "b", "c"}, {"", "a", "b"}, {", ", "x"}, {"--"}, {""}, {"\u00e9", "a", "b"}};
        for(String[] j : joins){
            String[] strings = Arrays.copyOfRange(j, 1, j.length);
            t.attempt("join", "Sa>S", () -> Strings.join(j[0], strings), j[0], strings);
            Seq<String> seq = Seq.with(strings);
            t.attempt("join", "Sq>S", () -> Strings.join(j[0], seq), j[0], seq);
        }

        List<String[]> pairs = new ArrayList<>(Arrays.asList(new String[][]{{"", ""}, {"", "abc"}, {"kitten", "sitting"},
            {"flaw", "lawn"}, {"Copper", "copper"}, {"cop", "copper"}, {"pper", "copper"}, {"silicon", "COPPER"},
            {"\u00e9t\u00e9", "ete"}, {"\u0130", "i\u0307"}, {"\ud801\udc00", "\ud801\udc28"}, {"abc", "xbcx"},
            {"\ud83d\ude00", "\ud83d"}, {"\ud801\udc00", "\udc00"}, {"\udc28", "\ud801\udc00x"}}));
        String letters = "abcAB \u00e9\u00c9";
        for(int i = 0; i < 40; i++){
            String[] p = new String[2];
            for(int k = 0; k < 2; k++){
                StringBuilder b = new StringBuilder();
                int len = r.random(0, 8);
                for(int j = 0; j < len; j++) b.append(letters.charAt(r.random(0, letters.length() - 1)));
                p[k] = b.toString();
            }
            pairs.add(p);
        }
        for(String[] p : pairs){
            t.call("levenshtein", "SS>I", Strings.levenshtein(p[0], p[1]), p[0], p[1]);
            t.call("biasedLevenshtein", "SS>F", Strings.biasedLevenshtein(p[0], p[1]), p[0], p[1]);
        }

        Object[][] animations = {{0f, 3, 1f, "."}, {5.5f, 4, 1f, "."}, {100f, 4, 10f, "ab"}, {-7f, 3, 1f, "x"},
            {1e10f, 7, 1f, "."}, {-1e10f, 3, 1f, "y"}, {Float.NaN, 3, 1f, "."}, {5f, 0, 1f, "."}, {5f, -3, 1f, "z"},
            {Float.MAX_VALUE, 5, 1f, "q"}, {7f, 3, 0f, "."}, {13.7f, 5, 1.3f, "\u00e9"}, {9f, 10, 1f, ""}};
        for(Object[] a : animations){
            float time = (Float)a[0], scale = (Float)a[2];
            int length = (Integer)a[1];
            String replacement = (String)a[3];
            t.attempt("animated", "FIFS>S", () -> Strings.animated(time, length, scale, replacement), time, length, scale, replacement);
        }

        List<String> cases = new ArrayList<>(Arrays.asList("hello-world", "hello_world_again", "-lead", "trail-", "a--b",
            "HelloWorld", "helloWorld", "HTTPServer", "already camel", "Camel Case String", "", "x", "X", "\u00e9-\u00e9t\u00e9",
            "stra\u00dfe-\u00df", "\u01c6-\u01c5-\u01c4", "\u0391\u03b2\u0393-\u03b4", "\u03a3\u03c3-\u03c2", "\ufb03-a",
            "i-\u0131-\u0130", "\ud801\udc28-\ud801\udc00", "\u24d0-\u24d1\u24b6", "\u2160-\u2170", "_x_y", "a_-b",
            "snake_Case-Kebab", " lead space", "\u0149-n", "\u1e9e\u00df", "\u0345-\u03b9", "\ud801-\udc28",
            "\ud801_\udc28x", "\ud801\udc00Ab"));
        String caseLetters = "aAbB-_ \u00e9\u00c9\u00df\u01c5\u03a3\u03c3\u0130\u0131\u24d0\u24b6";
        for(int i = 0; i < 40; i++){
            StringBuilder b = new StringBuilder();
            int len = r.random(0, 10);
            for(int j = 0; j < len; j++) b.append(caseLetters.charAt(r.random(0, caseLetters.length() - 1)));
            cases.add(b.toString());
        }
        for(String s : cases){
            t.call("kebabToCamel", "S>S", Strings.kebabToCamel(s), s);
            t.call("camelToKebab", "S>S", Strings.camelToKebab(s), s);
            t.call("capitalize", "S>S", Strings.capitalize(s), s);
            t.call("insertSpaces", "S>S", Strings.insertSpaces(s), s);
            t.call("camelize", "S>S", Strings.camelize(s), s);
        }

        for(String s : new String[]{"red", "RED", "Red", "ff0000", "#ff000080", "#ff00", "zzzzzz", "12345g",
            "\u0661\u0662\u0663\u0664\u0665\u0666", "", "#", "clear", "lightgray", "light_gray", "LIGHT_GRAY", "#\uff21\uff22\uff23\uff24\uff25\uff26",
            "ff00ff8", "##ff00ff", "0000007f"}){
            t.call("parseColor", "S>Y", Strings.parseColor(s), s);
            arc.graphics.Color fallback = rawColor(0.1f, 0.2f, 0.3f, 0.4f);
            t.call("parseColor", "SY>Y", Strings.parseColor(s, fallback), s, fallback);
            arc.graphics.Color into = rawColor(0.5f, 0.5f, 0.5f, 0.5f);
            t.call("parseColorOrNull", "YS>Y", Strings.parseColorOrNull(new arc.graphics.Color(into), s), into, s);
        }
        t.attempt("parseColor", "S>Y", () -> Strings.parseColor(null), (Object)null);
        t.call("parseColorOrNull", "YS>Y", Strings.parseColorOrNull(new arc.graphics.Color(), null), new arc.graphics.Color(), null);

        List<Float> fixedValues = new ArrayList<>(Arrays.asList(1.327f, 1.3005f, 0.0001f, 2.435f, 2.99f, 2.99999f, 0f, -0f,
            -1.5f, -0.3f, 0.5f, 1e-9f, 123456.78f, 16777216f, 1e10f, 3e9f, -3e9f, Float.NaN, Float.POSITIVE_INFINITY,
            Float.NEGATIVE_INFINITY, 0.005f, 0.015f, 0.125f, 99.995f, -0.0001f, 1f / 3f, 2f / 3f, 1e-5f, 7f));
        for(int i = 0; i < 60; i++) fixedValues.add(i % 2 == 0 ? r.random(-1000f, 1000f) : r.random(0f, 1f));
        for(int i = 0; i < 20; i++) fixedValues.add(r.random(-100, 100) / 8f);
        for(float v : fixedValues){
            for(int p = 0; p <= 4; p++){
                int places = p;
                t.attempt("autoFixed", "FI>S", () -> Strings.autoFixed(v, places), v, places);
                t.attempt("fixed", "FI>S", () -> Strings.fixed(v, places), v, places);
            }
            int places = r.random(-1, 9);
            t.attempt("fixed", "FI>S", () -> Strings.fixed(v, places), v, places);
            t.attempt("autoFixed", "FI>S", () -> Strings.autoFixed(v, places), v, places);
            t.attempt("fixedBuilder", "FI>S", () -> Strings.fixedBuilder(v, places).toString(), v, places);
        }

        String[][] replaces = {{"a.b.c", ".", "\\."}, {"aaa", "a", "aa"}, {"abcabc", "bc", ""}, {"x", "y", "z"},
            {"\u00e9.\u00e9", "\u00e9", "e"}, {"aXbXc", "X", "XX"}, {"", "a", "b"}, {"abab", "ab", "abab"}};
        for(String[] p : replaces){
            t.call("replace", "SSS>S", Strings.replace(new StringBuilder(p[0]), p[1], p[2]).toString(), p[0], p[1], p[2]);
        }
        Object[][] charReplaces = {{"a\\b", (int)'\\', "\\\\"}, {"line\nnext\n", (int)'\n', "\\n"}, {"\u00e9t\u00e9", 0xe9, "e"},
            {"tab\there", (int)'\t', ""}, {"xx", (int)'x', "xx"}, {"", (int)'a', "b"}, {"\u65e5\u672c\u65e5", 0x65e5, "\ud83d\ude00"}};
        for(Object[] p : charReplaces){
            int ch = (Integer)p[1];
            t.call("replace", "SIS>S", Strings.replace(new StringBuilder((String)p[0]), (char)ch, (String)p[2]).toString(), p[0], ch, p[2]);
        }

        String[] versions = {"v1", "2.0", "alpha 2.0.0 release", "1.2.3.4", "1.2.3.4.5", "1..2", "", "abc", " 3 ", "v146",
            "1.2b", "1.2-b3", "\u0661.\u0662", "99999999999.1", "2147483647", "2147483648", "1.", ".1", "v7.0.0-beta",
            "build 146.1", "\t\n5\u0000", "0.0.0.0", null};
        for(String v : versions) t.call("sanitizeVersion", "S>K", Strings.sanitizeVersion(v), v);
        for(int i = 0; i < versions.length; i++){
            for(int k = 0; k < 4; k++){
                String a = versions[i], b = versions[(i + 1 + k * 5) % versions.length];
                t.call("checkNewerSemver", "SS>Z", Strings.checkNewerSemver(a, b), a, b);
            }
        }
        String[][] semvers = {{"1.0.1", "1.0.0"}, {"1.0.0", "1.0.1"}, {"2", "1.9.9.9"}, {"1.2", "1.2.0"}, {"v8", "v8"},
            {"x", "y"}, {"x", "x"}, {"146", "145.1"}, {"1.10", "1.9"}};
        for(String[] p : semvers) t.call("checkNewerSemver", "SS>Z", Strings.checkNewerSemver(p[0], p[1]), p[0], p[1]);

        // The throwable helpers.
        StackTraceElement[] trace = {
            new StackTraceElement("arc.util.Foo", "run", "Foo.java", 12),
            new StackTraceElement("jdk.internal.reflect.NativeMethodAccessorImpl", "invoke0", null, -2),
            new StackTraceElement("java.lang.reflect.Method", "invoke", "Method.java", 580),
            new StackTraceElement("mindustry.core.Logic", "update", "Logic.java", -1),
            new StackTraceElement("Main", "main", null, 3),
            new StackTraceElement("Main", "main", "Main.java", 3)
        };
        StackTraceElement[] inner = {
            new StackTraceElement("arc.util.Bar", "call", "Bar.java", 40),
            trace[2], trace[3], trace[4], trace[5]
        };
        List<Throwable> throwables = new ArrayList<>();
        RuntimeException plain = new RuntimeException("plain");
        plain.setStackTrace(Arrays.copyOfRange(trace, 0, 3));
        throwables.add(plain);
        IllegalStateException bare = new IllegalStateException();
        bare.setStackTrace(trace);
        throwables.add(bare);
        IllegalArgumentException cause = new IllegalArgumentException("inner");
        cause.setStackTrace(inner);
        RuntimeException outer = new RuntimeException("outer", cause);
        outer.setStackTrace(trace);
        throwables.add(outer);
        java.io.UncheckedIOException io = new java.io.UncheckedIOException(new java.io.IOException("io"));
        io.setStackTrace(new StackTraceElement[0]);
        io.getCause().setStackTrace(trace);
        throwables.add(io);
        RuntimeException wrapped = new RuntimeException(io);
        wrapped.setStackTrace(inner);
        throwables.add(wrapped);
        NullPointerException npe = new NullPointerException();
        npe.setStackTrace(new StackTraceElement[]{trace[0]});
        RuntimeException middle = new RuntimeException((String)null, npe);
        middle.setStackTrace(new StackTraceElement[]{trace[5]});
        NestedProblemException nested = new NestedProblemException("nested", middle);
        nested.setStackTrace(trace);
        throwables.add(nested);
        arc.util.ArcRuntimeException arcError = new arc.util.ArcRuntimeException("arc ExceptionException");
        arcError.setStackTrace(trace);
        throwables.add(arcError);
        RuntimeException anonymous = new RuntimeException("anonymous"){};
        anonymous.setStackTrace(new StackTraceElement[0]);
        throwables.add(anonymous);
        OutOfMemoryError oom = new OutOfMemoryError("Java heap space");
        oom.setStackTrace(trace);
        throwables.add(oom);
        IllegalStateException same = new IllegalStateException("same", plain);
        same.setStackTrace(Arrays.copyOfRange(trace, 0, 3));
        throwables.add(same);
        RuntimeException empty = new RuntimeException("");
        empty.setStackTrace(new StackTraceElement[0]);
        throwables.add(empty);
        for(Throwable e : throwables){
            t.call("getSimpleMessage", "H>S", Strings.getSimpleMessage(e), e);
            t.call("getSimpleMessages", "H>S", Strings.getSimpleMessages(e), e);
            t.call("getFinalMessage", "H>S", Strings.getFinalMessage(e), e);
            t.call("getFinalCause", "H>S", Strings.getFinalCause(e).toString(), e);
            t.call("getCauses", "H>S", Strings.getCauses(e).toString("|"), e);
            t.call("getStackTrace", "H>S", Strings.getStackTrace(e), e);
            t.call("neatError", "H>S", Strings.neatError(e), e);
            t.call("neatError", "HZ>S", Strings.neatError(e, false), e, false);
            t.call("neatError", "HZ>S", Strings.neatError(e, true), e, true);
        }
        // Causes that loop: printStackTrace marks the one it has seen.
        RuntimeException first = new RuntimeException("first");
        IllegalStateException second = new IllegalStateException("second");
        first.setStackTrace(new StackTraceElement[]{trace[0], trace[5]});
        second.setStackTrace(new StackTraceElement[]{trace[3], trace[5]});
        first.initCause(second);
        second.initCause(first);
        t.call("getStackTraceCircular", ">S", Strings.getStackTrace(first));
        return t.out.toString();
    }

    /**
     * Java's case tables, over every code point: lower and upper as runs [first, last, delta, step] (each code point
     * first, first + step, ... up to last maps to itself plus delta, and those between map to themselves), and isUpper
     * as runs [first, last, step] of the code points Character.isUpperCase holds for. Java decodes the runs again and
     * checks them against Character's own answers for every code point, and that isDigit(c) is digit(c, 10) >= 0 for
     * every char, which is how the port reads isDigit.
     */
    static String caseTables(){
        java.util.function.IntUnaryOperator[] maps = {Character::toLowerCase, Character::toUpperCase};
        String[] mapped = new String[2];
        for(int k = 0; k < 2; k++){
            List<int[]> runs = new ArrayList<>();
            int[] cur = null;
            for(int c = 0; c <= Character.MAX_CODE_POINT; c++){
                int d = maps[k].applyAsInt(c) - c;
                if(d == 0) continue;
                if(cur != null && d == cur[2] && (cur[3] == 0 ? c - cur[1] <= 2 : c - cur[1] == cur[3])){
                    if(cur[3] == 0) cur[3] = c - cur[1];
                    cur[1] = c;
                    continue;
                }
                cur = new int[]{c, c, d, 0};
                runs.add(cur);
            }
            int[] want = new int[Character.MAX_CODE_POINT + 1];
            for(int c = 0; c <= Character.MAX_CODE_POINT; c++) want[c] = c;
            StringJoiner j = new StringJoiner(",\n", "[\n", "\n]");
            for(int[] run : runs){
                if(run[3] == 0) run[3] = 1;
                for(int c = run[0]; c <= run[1]; c += run[3]) want[c] = c + run[2];
                j.add("[" + run[0] + ", " + run[1] + ", " + run[2] + ", " + run[3] + "]");
            }
            for(int c = 0; c <= Character.MAX_CODE_POINT; c++){
                if(want[c] != maps[k].applyAsInt(c)) throw new IllegalStateException("case run " + k + " at " + c);
            }
            mapped[k] = j.toString();
        }
        List<int[]> upper = new ArrayList<>();
        int[] cur = null;
        for(int c = 0; c <= Character.MAX_CODE_POINT; c++){
            if(!Character.isUpperCase(c)) continue;
            if(cur != null && (cur[2] == 0 ? c - cur[1] <= 2 : c - cur[1] == cur[2])){
                if(cur[2] == 0) cur[2] = c - cur[1];
                cur[1] = c;
                continue;
            }
            cur = new int[]{c, c, 0};
            upper.add(cur);
        }
        boolean[] isUpper = new boolean[Character.MAX_CODE_POINT + 1];
        StringJoiner j = new StringJoiner(",\n", "[\n", "\n]");
        for(int[] run : upper){
            if(run[2] == 0) run[2] = 1;
            for(int c = run[0]; c <= run[1]; c += run[2]) isUpper[c] = true;
            j.add("[" + run[0] + ", " + run[1] + ", " + run[2] + "]");
        }
        for(int c = 0; c <= Character.MAX_CODE_POINT; c++){
            if(isUpper[c] != Character.isUpperCase(c)) throw new IllegalStateException("isUpperCase run at " + c);
        }
        for(int c = 0; c <= 0xffff; c++){
            if(Character.isDigit((char)c) != Character.digit((char)c, 10) >= 0) throw new IllegalStateException("isDigit at " + c);
            if(Character.toLowerCase((char)c) != Character.toLowerCase(c) || Character.toUpperCase((char)c) != Character.toUpperCase(c)
                || Character.isUpperCase((char)c) != Character.isUpperCase(c)){
                throw new IllegalStateException("char and code point case differ at " + c);
            }
        }
        return "{\"lower\": " + mapped[0] + ",\n\"upper\": " + mapped[1] + ",\n\"isUpper\": " + j + "}";
    }

    /**
     * Character.digit over the chars (0 to 0xffff), as runs [first char, last char, digit value of the first char], each
     * char in a run worth one more than the char before, from digit(c, 36). Java checks, for every char and every radix
     * from -1 to 40, that digit(c, radix) is that value when it is under the radix and the radix is 2 to 36, and -1
     * otherwise: the rule the port's Character.digit applies to the runs.
     */
    static String character(){
        StringJoiner runs = new StringJoiner(",\n", "{\"runs\": [\n", "\n]}\n");
        int start = -1, first = 0, prev = -2;
        for(int c = 0; c <= 0x10000; c++){
            int v = c <= 0xffff ? Character.digit((char)c, 36) : -1;
            boolean continues = start >= 0 && v >= 0 && v == prev + 1;
            if(start >= 0 && !continues){
                runs.add("[" + start + ", " + (c - 1) + ", " + first + "]");
                start = -1;
            }
            if(v >= 0 && start < 0){
                start = c;
                first = v;
            }
            prev = v;
        }
        for(int c = 0; c <= 0xffff; c++){
            int v = Character.digit((char)c, 36);
            for(int radix = -1; radix <= 40; radix++){
                int want = v >= 0 && v < radix && radix >= 2 && radix <= 36 ? v : -1;
                if(Character.digit((char)c, radix) != want){
                    throw new IllegalStateException("Character.digit(" + c + ", " + radix + ") breaks the rule");
                }
            }
        }
        return runs.toString();
    }

    /**
     * Strings' parsers on hand-picked strings (signs, the int and long limits, Unicode digits, every shape of float the
     * double parser handles or refuses), random strings of digits, signs, dots, exponents and suffixes, and Java's own
     * longs, floats and doubles as text. Each string goes through every overload, with a random radix and range for
     * the ones that take them. parseLong's radix is never 0 here: Java divides by it before the loop, and the spec
     * checks that it throws.
     */
    static String strings(){
        Calls calls = new Calls();
        List<String> inputs = new ArrayList<>(Arrays.asList(
            "", "0", "-0", "+0", "+", "-", "1", "-1", "+1", "42", "007", " 5", "5 ", "1_000", "12a", "a12",
            "2147483647", "2147483648", "-2147483648", "-2147483649", "4294967296", "99999999999",
            "9223372036854775807", "9223372036854775808", "-9223372036854775808", "-9223372036854775809",
            "18446744073709551616", "ff", "FF", "-ff", "zz", "ZZ", "z", "0x10", "1010", "777", "8",
            "\u0661\u0662\u0663", "\uff11\uff12", "\uff26\uff46", "\u0966", "\u00b2", "\u2167", "\ud835\udfce",
            "0.5", ".5", "5.", ".", "-.5", "+.5", "-5.", "1.2.3", "1e5", "1E5", "1e-5", "1e+5", "1e", "e5", "1e5e5",
            "1.5e3", "1.e3", ".e3", "-1.5e-3", "1.5f", "1.5F", "2f", "1e5f", "1.5d", "1,5", "--1", "+-1", "-+1", "1.-5",
            "1.5e3.5", "0.1", "0.2", "0.3", "3.14159265358979", "3.4028235e38", "3.4028236e38", "1e38", "1e39",
            "1.4e-45", "1e-45", "1e-46", "7e-46", "4.9e-324", "1e-400", "1.7976931348623157e308", "1e308", "1e309",
            "123456789012345678901234567890", "0.123456789012345678901234567890", "99999999999999999999.99999",
            "9223372036854775807.5", "9223372036854775808.5", "12345678901234567.89", "1e9223372036854775807",
            "1e-9223372036854775808", "1e9223372036854775808", "NaN", "Infinity", "-Infinity", "0.000001",
            "100.0", "1.0E10", "16777217", "16777217.0", "0.30000000000000004", "2.5", "-2.5", "1e0", "00.00",
            "922337203685477580.7", "92233720368547758.07", "1.000000000000000000001", "5e-1", "0.5e1", "-0.0"
        ));
        Rand r = new Rand(67);
        String alphabet = "0123456789012345678901234567890.-+eEfF x\u0661\uff10";
        for(int i = 0; i < 150; i++){
            int len = r.random(0, 14);
            StringBuilder b = new StringBuilder();
            for(int j = 0; j < len; j++) b.append(alphabet.charAt(r.random(0, alphabet.length() - 1)));
            inputs.add(b.toString());
        }
        for(int i = 0; i < 60; i++) inputs.add(Long.toString(r.nextLong() >> r.random(0, 63)));
        for(int i = 0; i < 60; i++) inputs.add(Float.toString(Float.intBitsToFloat(r.nextInt())));
        for(int i = 0; i < 60; i++) inputs.add(Double.toString(r.nextDouble() * Math.pow(10, r.random(-30, 30))));
        int[] radixes = {-1, 0, 1, 2, 8, 10, 16, 36, 37};
        int[] longRadixes = {-1, 1, 2, 8, 10, 16, 36, 37};
        for(String s : inputs){
            int n = s.length();
            calls.call("parseInt", "S>I", Strings.parseInt(s), s);
            calls.call("parseInt", "SI>I", Strings.parseInt(s, 77), s, 77);
            calls.call("canParseInt", "S>Z", Strings.canParseInt(s), s);
            calls.call("canParsePositiveInt", "S>Z", Strings.canParsePositiveInt(s), s);
            calls.call("parseLong", "SJ>J", Strings.parseLong(s, 77L), s, 77L);
            calls.call("parseDouble", "SD>D", Strings.parseDouble(s, -7.5), s, -7.5);
            calls.call("parseFloat", "S>F", Strings.parseFloat(s), s);
            calls.call("parseFloat", "SF>F", Strings.parseFloat(s, -7.5f), s, -7.5f);
            calls.call("canParseFloat", "S>Z", Strings.canParseFloat(s), s);
            calls.call("canParsePositiveFloat", "S>Z", Strings.canParsePositiveFloat(s), s);
            int radix = radixes[r.random(0, radixes.length - 1)];
            int longRadix = longRadixes[r.random(0, longRadixes.length - 1)];
            calls.call("parseInt", "SII>I", Strings.parseInt(s, radix, 77), s, radix, 77);
            calls.call("parseLong", "SIJ>J", Strings.parseLong(s, longRadix, 77L), s, longRadix, 77L);
            // A range inside the string, or an empty one (end before start), which returns the default before it reads.
            int start = r.random(0, n), end = r.random(start - 2, n);
            calls.call("parseInt", "SIIII>I", Strings.parseInt(s, radix, 77, start, end), s, radix, 77, start, end);
            calls.call("parseLong", "SIIIJ>J", Strings.parseLong(s, longRadix, start, end, 77L), s, longRadix, start, end, 77L);
        }
        return "{\"calls\": " + calls.out + ",\n\"helpers\": " + stringHelpers() + ",\n\"case\": " + caseTables() + "}\n";
    }

    static Object fieldOf(Object owner, Class<?> type, String name){
        try{
            java.lang.reflect.Field f = type.getDeclaredField(name);
            f.setAccessible(true);
            return f.get(owner);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    // A float as objectfloatmap.json writes it: its bits, a signed int.
    static String floatJson(float f){
        return Integer.toString(Float.floatToRawIntBits(f));
    }

    /**
     * ObjectIntMap scripts, as objectMap() writes ObjectMap's: the key table and the int value table after each op,
     * values past a removed key's slot included. Increments reach past Integer.MAX_VALUE, so they wrap.
     */
    static String objectIntMap(){
        Rand pick = new Rand(29);
        int[] values = {0, 1, 2, 3, -5, 7, 100, Integer.MAX_VALUE, Integer.MIN_VALUE};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            ObjectIntMap<Object> m = new ObjectIntMap<>(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                Object k = hashKey(pick), l = hashKey(pick);
                int v = values[pick.random(0, values.length - 1)], w = values[pick.random(0, values.length - 1)];
                int n = pick.random(-1, 40);
                int choice = pick.random(0, 36);
                if(choice > 26 && m.size < 30) choice = choice % 3;
                String op = "";
                List<String> args = new ArrayList<>();
                String result = "null";
                try{
                    switch(choice){
                        case 0: op = "put"; args.add(hashJson(k)); args.add("" + v); m.put(k, v); break;
                        case 1: op = "put3"; args.add(hashJson(k)); args.add("" + v); args.add("" + w); result = "" + m.put(k, v, w); break;
                        case 2: op = "putMissing"; args.add(hashJson(k)); args.add("" + v); m.putMissing(k, v); break;
                        case 3: op = "putMissing3"; args.add(hashJson(k)); args.add("" + v); args.add("" + w); result = "" + m.putMissing(k, v, w); break;
                        case 4: op = "putAllArray"; args.add(hashJson(k)); args.add("" + v); args.add(hashJson(l)); args.add("" + w); m.putAll(k, v, l, w); break;
                        case 5: {
                            op = "putAllMap";
                            args.add(hashJson(k)); args.add("" + v); args.add(hashJson(l)); args.add("" + w);
                            ObjectIntMap<Object> other = new ObjectIntMap<>();
                            other.put(k, v);
                            other.put(l, w);
                            m.putAll(other);
                            break;
                        }
                        case 6: op = "get"; args.add(hashJson(k)); result = "" + m.get(k); break;
                        case 7: {
                            op = "getDefault";
                            Object key = pick.random(0, 4) == 0 ? null : k;
                            args.add(hashJson(key)); args.add("" + w);
                            result = "" + m.get(key, w);
                            break;
                        }
                        case 8: op = "increment1"; args.add(hashJson(k)); result = "" + m.increment(k); break;
                        case 9: op = "increment2"; args.add(hashJson(k)); args.add("" + v); result = "" + m.increment(k, v); break;
                        case 10: op = "increment3"; args.add(hashJson(k)); args.add("" + v); args.add("" + w); result = "" + m.increment(k, v, w); break;
                        case 11: case 12: op = "remove"; args.add(hashJson(k)); result = "" + m.remove(k); break;
                        case 13: op = "removeDefault"; args.add(hashJson(k)); args.add("" + w); result = "" + m.remove(k, w); break;
                        case 14: op = "containsKey"; args.add(hashJson(k)); result = "" + m.containsKey(k); break;
                        case 15: op = "containsValue"; args.add("" + v); result = "" + m.containsValue(v); break;
                        case 16: op = "findKey"; args.add("" + v); result = hashJson(m.findKey(v)); break;
                        case 17: op = "clear"; m.clear(); break;
                        case 18: op = "clearMax"; args.add("" + n); m.clear(n); break;
                        case 19: op = "shrink"; args.add("" + n); m.shrink(n); break;
                        case 20: op = "ensureCapacity"; args.add("" + n); m.ensureCapacity(n); break;
                        case 21: op = "hashCode"; result = "" + m.hashCode(); break;
                        case 22: op = "toString"; result = "\"" + m + "|" + m.toString("; ") + "\""; break;
                        case 23: {
                            op = "equalsCopy";
                            ObjectIntMap<Object> copy = m.copy();
                            copy.put(k, v);
                            args.add(hashJson(k)); args.add("" + v);
                            result = "\"" + m.equals(copy) + "|" + copy.equals(m) + "|" + new ObjectIntMap<>(m).equals(m) + "\"";
                            break;
                        }
                        case 24: {
                            op = "entriesRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectIntMap.Entries<Object> it = m.entries();
                            int count = 0;
                            while(it.hasNext()){
                                ObjectIntMap.Entry<Object> e = it.next();
                                out.append(e).append(';');
                                if(count++ % 2 == 1) it.remove();
                            }
                            result = "\"" + out + "\"";
                            break;
                        }
                        case 25: op = "keysValues"; result = "\"" + m.keys().toSeq() + "|" + m.values().toSeq() + "|" + m.entries().toArray() + "\""; break;
                        default: {
                            op = "valuesRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectIntMap.Values it = m.values();
                            while(it.hasNext()){
                                int value = it.next();
                                out.append(value).append(';');
                                if(value < 3) it.remove();
                            }
                            result = "\"" + out + "\"";
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "\"error\"";
                }
                StringJoiner valueText = new StringJoiner(", ", "[", "]");
                for(int x : (int[])fieldOf(m, ObjectIntMap.class, "valueTable")) valueText.add("" + x);
                steps.add("{\"op\": \"" + op + "\", \"args\": [" + String.join(", ", args) + "], \"result\": " + result
                    + ", \"size\": " + m.size + ", \"threshold\": " + intField(m, ObjectIntMap.class, "threshold")
                    + ", \"keys\": " + tableJson(field(m, "keyTable")) + ", \"values\": " + valueText + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    /**
     * ObjectFloatMap scripts, as objectIntMap() writes ObjectIntMap's, every float as its bits. Values include -0 and
     * floats that round when incremented; no NaN, whose payload Rodustry doesn't promise to keep.
     */
    static String objectFloatMap(){
        Rand pick = new Rand(31);
        float[] values = {0f, -0f, 1f, 1.5f, 0.1f, -2.25f, 16777216f, 3e38f, Float.POSITIVE_INFINITY};
        StringJoiner scripts = new StringJoiner(",\n", "{\"scripts\": [\n", "\n]}\n");
        for(int script = 0; script < 24; script++){
            int capacity = hashCapacities[script % hashCapacities.length];
            float load = hashLoads[script % hashLoads.length];
            ObjectFloatMap<Object> m = new ObjectFloatMap<>(capacity, load);
            StringJoiner steps = new StringJoiner(",\n");
            for(int step = 0; step < 80; step++){
                Object k = hashKey(pick), l = hashKey(pick);
                float v = values[pick.random(0, values.length - 1)], w = values[pick.random(0, values.length - 1)];
                int n = pick.random(-1, 40);
                int choice = pick.random(0, 34);
                if(choice > 24 && m.size < 30) choice = choice % 3;
                String op = "";
                List<String> args = new ArrayList<>();
                String result = "null";
                try{
                    switch(choice){
                        case 0: op = "put"; args.add(hashJson(k)); args.add(floatJson(v)); m.put(k, v); break;
                        case 1: op = "put3"; args.add(hashJson(k)); args.add(floatJson(v)); args.add(floatJson(w)); result = floatJson(m.put(k, v, w)); break;
                        case 2: op = "putMissing"; args.add(hashJson(k)); args.add(floatJson(v)); m.putMissing(k, v); break;
                        case 3: op = "putMissing3"; args.add(hashJson(k)); args.add(floatJson(v)); args.add(floatJson(w)); result = floatJson(m.putMissing(k, v, w)); break;
                        case 4: op = "putAllArray"; args.add(hashJson(k)); args.add(floatJson(v)); args.add(hashJson(l)); args.add(floatJson(w)); m.putAll(k, v, l, w); break;
                        case 5: {
                            op = "putAllMap";
                            args.add(hashJson(k)); args.add(floatJson(v)); args.add(hashJson(l)); args.add(floatJson(w));
                            ObjectFloatMap<Object> other = new ObjectFloatMap<>();
                            other.put(k, v);
                            other.put(l, w);
                            m.putAll(other);
                            break;
                        }
                        case 6: {
                            op = "getDefault";
                            Object key = pick.random(0, 4) == 0 ? null : k;
                            args.add(hashJson(key)); args.add(floatJson(w));
                            result = floatJson(m.get(key, w));
                            break;
                        }
                        case 7: case 8: op = "increment"; args.add(hashJson(k)); args.add(floatJson(v)); args.add(floatJson(w)); result = floatJson(m.increment(k, v, w)); break;
                        case 9: case 10: op = "remove"; args.add(hashJson(k)); args.add(floatJson(w)); result = floatJson(m.remove(k, w)); break;
                        case 11: op = "containsKey"; args.add(hashJson(k)); result = "" + m.containsKey(k); break;
                        case 12: op = "containsValue"; args.add(floatJson(v)); result = "\"" + m.containsValue(v) + "|" + m.containsValue(v, 1f) + "\""; break;
                        case 13: op = "findKey"; args.add(floatJson(v)); result = "\"" + hashJson(m.findKey(v)).replace("\"", "") + "|" + hashJson(m.findKey(v, 0.5f)).replace("\"", "") + "\""; break;
                        case 14: op = "clear"; m.clear(); break;
                        case 15: op = "clearMax"; args.add("" + n); m.clear(n); break;
                        case 16: op = "shrink"; args.add("" + n); m.shrink(n); break;
                        case 17: op = "ensureCapacity"; args.add("" + n); m.ensureCapacity(n); break;
                        case 18: op = "hashCode"; result = "" + m.hashCode(); break;
                        case 19: op = "toString"; result = "\"" + m + "|" + m.toString("; ") + "\""; break;
                        case 20: {
                            op = "equalsCopy";
                            ObjectFloatMap<Object> copy = m.copy();
                            copy.put(k, v);
                            args.add(hashJson(k)); args.add(floatJson(v));
                            result = "\"" + m.equals(copy) + "|" + copy.equals(m) + "|" + new ObjectFloatMap<>(m).equals(m) + "\"";
                            break;
                        }
                        case 21: {
                            op = "entriesRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectFloatMap.Entries<Object> it = m.entries();
                            int count = 0;
                            while(it.hasNext()){
                                ObjectFloatMap.Entry<Object> e = it.next();
                                out.append(e).append(';');
                                if(count++ % 2 == 1) it.remove();
                            }
                            result = "\"" + out + "\"";
                            break;
                        }
                        case 22: {
                            op = "keysValues";
                            StringBuilder each = new StringBuilder();
                            m.each(e -> each.append(e).append(';'));
                            result = "\"" + m.keys().toSeq() + "|" + m.values().toSeq() + "|" + each + "\"";
                            break;
                        }
                        default: {
                            op = "valuesRemove";
                            StringBuilder out = new StringBuilder();
                            ObjectFloatMap.Values it = m.values();
                            while(it.hasNext()){
                                float value = it.next();
                                out.append(value).append(';');
                                if(value < 1f) it.remove();
                            }
                            result = "\"" + out + "\"";
                            break;
                        }
                    }
                }catch(RuntimeException e){
                    result = "\"error\"";
                }
                StringJoiner valueText = new StringJoiner(", ", "[", "]");
                for(float x : (float[])fieldOf(m, ObjectFloatMap.class, "valueTable")) valueText.add(floatJson(x));
                steps.add("{\"op\": \"" + op + "\", \"args\": [" + String.join(", ", args) + "], \"result\": " + result
                    + ", \"size\": " + m.size + ", \"threshold\": " + intField(m, ObjectFloatMap.class, "threshold")
                    + ", \"keys\": " + tableJson(field(m, "keyTable")) + ", \"values\": " + valueText + "}");
            }
            scripts.add("{\"capacity\": " + capacity + ", \"loadFactor\": " + Float.floatToRawIntBits(load) + ", \"steps\": [\n" + steps + "\n]}");
        }
        return scripts.toString();
    }

    static int sortCalls, sortHash;

    static int[] sortKeys(String pattern, int n, Rand r){
        int[] keys = new int[n];
        for(int i = 0; i < n; i++){
            switch(pattern){
                case "random": keys[i] = r.random(0, 1000000); break;
                case "few": keys[i] = r.random(0, 4); break;
                case "ascending": keys[i] = i; break;
                case "descending": keys[i] = n - i; break;
                case "noisy": keys[i] = i + r.random(0, 10); break;
                case "sawtooth": keys[i] = i % 37; break;
                case "pipe": keys[i] = Math.min(i, n - i); break;
                case "equal": keys[i] = 7; break;
                case "runs": keys[i] = (i / 50) * 50 + (49 - i % 50); break;
                case "halves": keys[i] = i < n / 2 ? 2 * i : 2 * (i - n / 2) + 1; break;
                case "ladder": { // natural runs of 300, 200 and 100: one run's length is the next two's
                    int p = i % 600;
                    keys[i] = p < 300 ? p : p < 500 ? p - 300 : p - 500;
                    break;
                }
                case "nan": keys[i] = r.random(0, 9); break;
                default: throw new IllegalArgumentException(pattern);
            }
        }
        return keys;
    }

    static int sortCompare(int a, int b, int[] keys, boolean nan){
        sortCalls++;
        sortHash = 31 * sortHash + 4096 * a + b;
        int ka = keys[a], kb = keys[b];
        if(nan && (ka % 3 == 0 || kb % 3 == 0)) return 0;
        return Integer.compare(ka, kb);
    }

    static final class SortItem implements Comparable<SortItem>{
        final int id;
        final int[] keys;
        final boolean nan;

        SortItem(int id, int[] keys, boolean nan){
            this.id = id;
            this.keys = keys;
            this.nan = nan;
        }

        @Override
        public int compareTo(SortItem o){
            return sortCompare(id, o.id, keys, nan);
        }
    }

    /**
     * Double.toString, as Java 19 and later write it (shortest round-trip digits), and Float.toString at the floats
     * where that is hardest: every power of two (the doubles below are twice as close as those above) and its
     * neighbours, the thresholds of plain notation, random bits, random scaled values and short decimals. Each entry
     * is [bits, text]: a double's bits as 16 hex digits, a float's as an unsigned int.
     */
    static String doubleToString(){
        List<Double> ds = new ArrayList<>(Arrays.asList(0.0, -0.0, 1.0, -1.0, 0.1, 0.2, 0.3, 1.0 / 3.0, 2.0 / 3.0,
            100.0, 1e7, 1e-3, 0.001, 9999999.0, 9999999.999999998, 1e21, 1e22, 1e23, 1e-5, 123456.789, 1e100, 1e300,
            Double.MAX_VALUE, Double.MIN_VALUE, Double.MIN_NORMAL, Double.NaN, Double.POSITIVE_INFINITY,
            Double.NEGATIVE_INFINITY, 4.9e-324, 2.2250738585072009e-308, 9007199254740993.0, 9.223372036854776E18,
            Math.PI, Math.E, 1e-300, 5e-324, 1.7976931348623157e308, 2e-3, 2.5e-4, 0.5, 0.25, 0.125, 1.5, 12.5));
        ds.add(Math.nextDown(1e-3));
        ds.add(Math.nextUp(1e-3));
        ds.add(Math.nextDown(1e7));
        ds.add(Math.nextUp(1e7));
        for(int k = -1074; k <= 1023; k++){
            double p = Math.scalb(1.0, k);
            ds.add(p);
            if(k % 5 == 0){
                ds.add(Math.nextUp(p));
                ds.add(Math.nextDown(p));
                ds.add(-p);
            }
        }
        Random r = new Random(71);
        for(int i = 0; i < 1500; i++) ds.add(Double.longBitsToDouble(r.nextLong()));
        for(int i = 0; i < 1500; i++) ds.add((r.nextDouble() - 0.5) * Math.pow(10, r.nextInt(44) - 22));
        for(int i = 0; i < 600; i++) ds.add(Double.parseDouble((r.nextInt(20000) - 10000) + "e" + (r.nextInt(100) - 50)));
        StringJoiner doubles = new StringJoiner(",\n", "[\n", "\n]");
        for(double d : ds) doubles.add("[" + hex(Double.doubleToRawLongBits(d)) + ", \"" + Double.toString(d) + "\"]");

        List<Float> fs = new ArrayList<>();
        for(int k = -149; k <= 127; k++){
            float p = Math.scalb(1f, k);
            fs.add(p);
            fs.add(Math.nextUp(p));
            fs.add(Math.nextDown(p));
        }
        for(int i = 0; i < 300; i++) fs.add(Float.intBitsToFloat(r.nextInt()));
        StringJoiner floats = new StringJoiner(",\n", "[\n", "\n]");
        for(float f : fs) floats.add("[" + (Float.floatToRawIntBits(f) & 0xffffffffL) + ", \"" + Float.toString(f) + "\"]");
        return "{\"doubles\": " + doubles + ",\n\"floats\": " + floats + "}\n";
    }

    /** A Java string as JSON, each char outside printable ASCII a \\u escape of its UTF-16 unit (lone surrogates too). */
    static String jvalStr(String s){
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

    static java.lang.reflect.Field jvalValueField;

    static Object jvalValue(arc.util.serialization.Jval v) throws Exception{
        if(jvalValueField == null){
            jvalValueField = arc.util.serialization.Jval.class.getDeclaredField("value");
            jvalValueField.setAccessible(true);
        }
        return jvalValueField.get(v);
    }

    /**
     * A Jval as a tree: ["nil", shared], ["bool", b, shared] (shared: it is Jval's NULL, TRUE or FALSE), ["str", s],
     * ["int", i], ["long", hex], ["float", bits], ["double", hex], ["obj", capacity, [[key, tree], ...]] and
     * ["arr", capacity, [tree, ...]]: a number's box and bits, and the length of an object's or array's backing arrays.
     */
    static String jvalTree(arc.util.serialization.Jval v) throws Exception{
        if(v == null) return "null";
        Object o = jvalValue(v);
        if(o == null) return "[\"nil\", " + (v == arc.util.serialization.Jval.NULL) + "]";
        if(o instanceof Boolean) return "[\"bool\", " + o + ", " + (v == arc.util.serialization.Jval.TRUE || v == arc.util.serialization.Jval.FALSE) + "]";
        if(o instanceof String) return "[\"str\", " + jvalStr((String)o) + "]";
        if(o instanceof Integer) return "[\"int\", " + o + "]";
        if(o instanceof Long) return "[\"long\", " + hex((Long)o) + "]";
        if(o instanceof Float) return "[\"float\", " + (Float.floatToRawIntBits((Float)o) & 0xffffffffL) + "]";
        if(o instanceof Double) return "[\"double\", " + hex(Double.doubleToRawLongBits((Double)o)) + "]";
        if(o instanceof arc.util.serialization.Jval.JsonMap){
            @SuppressWarnings("rawtypes") ArrayMap m = (ArrayMap)o;
            Object[] keys = m.keys, values = m.values;
            StringJoiner j = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < m.size; i++) j.add("[" + jvalStr((String)keys[i]) + ", " + jvalTree((arc.util.serialization.Jval)values[i]) + "]");
            return "[\"obj\", " + keys.length + ", " + j + "]";
        }
        if(o instanceof arc.util.serialization.Jval.JsonArray){
            @SuppressWarnings("rawtypes") Seq a = (Seq)o;
            Object[] items = a.items;
            StringJoiner j = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < a.size; i++) j.add(jvalTree((arc.util.serialization.Jval)items[i]));
            return "[\"arr\", " + items.length + ", " + j + "]";
        }
        throw new IllegalStateException("value " + o.getClass());
    }

    interface JvalGet{
        String get() throws Exception;
    }

    /** What f returns, or {"error": class, "message": message} for what it throws. */
    static String jvalTry(JvalGet f) throws Exception{
        try{
            return f.get();
        }catch(RuntimeException e){
            return "{\"error\": " + jvalStr(e.getClass().getSimpleName()) + ", \"message\": " + jvalStr(e.getMessage()) + "}";
        }
    }

    interface JvalSource{
        arc.util.serialization.Jval get() throws Exception;
    }

    /**
     * A read's result, as fields: its "tree" and "out" (toString() and toString in each Jformat), or its "error" and
     * "message", with a JsonParseException's offset, line and column as "pos".
     */
    static String jvalRead(JvalSource read) throws Exception{
        arc.util.serialization.Jval v;
        try{
            v = read.get();
        }catch(RuntimeException e){
            String s = "\"error\": " + jvalStr(e.getClass().getSimpleName()) + ", \"message\": " + jvalStr(e.getMessage());
            if(e instanceof arc.util.serialization.Jval.JsonParseException){
                arc.util.serialization.Jval.JsonParseException p = (arc.util.serialization.Jval.JsonParseException)e;
                s += ", \"pos\": [" + p.offset + ", " + p.line + ", " + p.column + "]";
            }
            return s;
        }
        StringJoiner out = new StringJoiner(", ", "[", "]");
        out.add(jvalTry(() -> jvalStr(v.toString())));
        for(arc.util.serialization.Jval.Jformat f : arc.util.serialization.Jval.Jformat.values()) out.add(jvalTry(() -> jvalStr(v.toString(f))));
        return "\"tree\": " + jvalTree(v) + ", \"out\": " + out;
    }

    static final String[] JVAL_STRINGS = {"", " ", "  ", "a", "abc", "a b", " a", "a ", "\t", "\n", "a\nb", "a\n", "\na",
        "a\r\nb", "\r", "a\tb", "true", "false", "null", "true,", "true ", "true #c", "true //c", "true /*", "true /",
        "true]", "true}", "trueish", "nullx", "false x", "1", "-1", "1.5", "1e5", "-", "-0", "0", "01", "1.", ".5", "1 ",
        "1,", "1 ,", "1 #", "1 //", "1 /*", "1 /", "1 /x", "1x", "1]", "1}", "#x", "//x", "/*x", "/x", "{", "}", "[",
        "]", ",", ":", "a:b", "a,b", "a]b", "a[b", "a{b", "\"", "'", "\"q\"", "'q'", "say \"hi\"", "back\\slash", "'''",
        "a'''b", "''", "a''", "\f", "\b", "a\fb", "a\bb", "\u000b", "a\u000bb", "\u00e9", "caf\u00e9", "\u65e5\u672c",
        "\ud83d\ude00", "\ud83d", "\ude00", "x\ud83d", "\u2028", "\u0000", "\u007f", "a/b", "a//b", "a/*b", "   \n  ",
        "x\n\ny", "x\n  y\n", " lead\nx", "tab\tin", "q\"\nx", "'''\nx", "x\r\ny", "\\n", "{}", "[]", "1.0", "1e400",
        "Infinity", "NaN", "0x10", "1_000", "x\n'''", "\"x\ny", "a\n\n", "\n\n", " x\ny ", "x\n\ty"};

    static final String[] JVAL_TOKENS = {"{", "}", "[", "]", ":", ",", " ", "  ", "\n", "\r\n", "\r", "\t", "#c\n", "# c",
        "//c\n", "//", "/*c*/", "/*", "*/", "/", "*", "\"", "'", "'''", "\\", "\\n", "\\t", "\\u00e9", "\\u12", "\\ud83d",
        "\\ude00", "\\x", "\\\"", "\\'", "\\/", "\\#", "\\\\", "\\b", "\\f", "\\r", "a", "key", "b c", "true", "false",
        "null", "tru", "nul", "-", "0", "1", "12", "007", ".", "5", "e", "E", "+", "1e5", "1E+5", "2e-3", "-0", "0.5",
        "-1.5e3", "9223372036854775807", "9223372036854775808", "-9223372036854775809", "1e400", "\u00e9",
        "\ud83d\ude00", "\ud83d", "\u65e5", "\u0000", "\b", "\f", "\u000b", "x y", "a:b", "'a'", "\"a\"", "\n  ", "''"};

    static String jvalRandomString(Random r){
        if(r.nextInt(3) > 0) return JVAL_STRINGS[r.nextInt(JVAL_STRINGS.length)];
        StringBuilder b = new StringBuilder();
        int n = r.nextInt(6);
        for(int i = 0; i < n; i++) b.append(JVAL_TOKENS[r.nextInt(JVAL_TOKENS.length)]);
        return b.toString();
    }

    static float jvalRandomFloat(Random r){
        switch(r.nextInt(4)){
            case 0: return Float.intBitsToFloat(r.nextInt());
            case 1: return r.nextInt(2000) - 1000;
            case 2: return (r.nextFloat() - 0.5f) * (float)Math.pow(10, r.nextInt(30) - 15);
            default: return new float[]{0f, -0f, 0.5f, 1e10f, 1e-5f, Float.NaN, Float.POSITIVE_INFINITY, 1e7f, 1e-3f}[r.nextInt(9)];
        }
    }

    static double jvalRandomDouble(Random r){
        switch(r.nextInt(4)){
            case 0: return Double.longBitsToDouble(r.nextLong());
            case 1: return r.nextInt(2000) - 1000;
            case 2: return (r.nextDouble() - 0.5) * Math.pow(10, r.nextInt(50) - 25);
            default: return new double[]{0.0, -0.0, 0.5, 1e21, 1e-7, Double.NaN, Double.NEGATIVE_INFINITY, 1e7, 1e-3}[r.nextInt(9)];
        }
    }

    static long jvalRandomLong(Random r){
        switch(r.nextInt(3)){
            case 0: return r.nextLong();
            case 1: return r.nextInt(2000) - 1000;
            default: return new long[]{0L, Long.MAX_VALUE, Long.MIN_VALUE, 1L << 53, (1L << 53) + 1, 1L << 31, -(1L << 31) - 1}[r.nextInt(7)];
        }
    }

    static arc.util.serialization.Jval jvalRandomTree(Random r, int depth){
        int k = r.nextInt(depth <= 0 ? 8 : 11);
        switch(k){
            case 0: return arc.util.serialization.Jval.NULL;
            case 1: return arc.util.serialization.Jval.valueOf(r.nextBoolean());
            case 2: case 3: return arc.util.serialization.Jval.valueOf(jvalRandomString(r));
            case 4: return arc.util.serialization.Jval.valueOf(r.nextInt(3) == 0 ? r.nextInt() : r.nextInt(200) - 100);
            case 5: return arc.util.serialization.Jval.valueOf(jvalRandomLong(r));
            case 6: return arc.util.serialization.Jval.valueOf(jvalRandomFloat(r));
            case 7: return arc.util.serialization.Jval.valueOf(jvalRandomDouble(r));
            case 8: case 9:{
                arc.util.serialization.Jval o = arc.util.serialization.Jval.newObject();
                int n = r.nextInt(5);
                for(int i = 0; i < n; i++) o.add(jvalRandomString(r), jvalRandomTree(r, depth - 1));
                return o;
            }
            default:{
                arc.util.serialization.Jval a = arc.util.serialization.Jval.newArray();
                int n = r.nextInt(5);
                for(int i = 0; i < n; i++) a.add(jvalRandomTree(r, depth - 1));
                return a;
            }
        }
    }

    /**
     * Jval (arc.util.serialization), Arc's Hjson reader and JSON and Hjson writer, as data/upstream/vectors/jval.json:
     * - reads: Jval.read on hand-picked text (Arc's JvalTest's among it: comments, quoteless and multiline strings,
     *   escapes, keys, numbers at every edge, the errors and where they point), random soups of tokens, and what
     *   Jval wrote of random trees in every format, read back. Each has its result as jvalRead writes it.
     * - bytes: Jval.read(byte[]) on UTF-8 with malformed bytes put in, with the chars Java's decoder made of them.
     * - helpers: the package-private Hparser.tryParseNumber(String), Hwriter.escapeName and its tests, and
     *   Jwriter.escapeString, on strings; and the chars each char test is true for.
     * - jsonReader: the text Arc's JvalTest.parseLongRules reads, and what JsonReader (not ported) writes of it.
     * And as jvalvalues.json (jvalValues):
     * - values: each conversion (asInt and the rest), test and toString of numbers in every box, strings Java's parsers
     *   take or refuse, booleans, null, objects and arrays: {"v": tree, "r": {name: result}}.
     * - equals: Jval.equals over values pairwise, a row of 0s and 1s for each.
     * - scripts: edits of an object and an array (add, put, remove, get and the typed getters), each op's result and
     *   the tree after it. args are typed: ["s", string], ["j", tree], ["f", float bits], ["i", int], ["l", hex long],
     *   ["d", hex double], ["b", boolean]. A script that starts from Jval.read has its text.
     */
    static String jval() throws Exception{
        StringBuilder json = new StringBuilder("{\"charset\": " + jvalStr(java.nio.charset.Charset.defaultCharset().name()));

        // Sanity: the parser's Character.toLowerCase(c) == 'e' is c == 'e' or 'E', and Boolean.parseBoolean's
        // equalsIgnoreCase("true") takes only ASCII letters, which the port relies on.
        for(int c = 0; c <= 0xffff; c++){
            if((Character.toLowerCase((char)c) == 'e') != (c == 'e' || c == 'E')) throw new IllegalStateException("toLowerCase " + c);
            String one = String.valueOf((char)c);
            for(int at = 0; at < 4; at++){
                String s = "true".substring(0, at) + one + "true".substring(at + 1);
                boolean ascii = Character.toLowerCase((char)c) == "true".charAt(at) && c < 128;
                if(Boolean.parseBoolean(s) != ascii) throw new IllegalStateException("parseBoolean " + c);
            }
        }

        List<String> inputs = new ArrayList<>(Arrays.asList(
            // Arc's JvalTest
            "{a: 1e-4, b: 1e92}", "{\nkey: [result, result2]\n}", "[\nO, T,\n]", "it: it,",
            "name: Molten Silver\ndescription: Imagine silver, but not solid at all.\ntemperature: 0.9,//comment\nviscosity: 0.8\neffect: melting\ncolor: a4a2bd\nempty: \"\"",
            "name: always,",
            "\n\n  // Live demo.\n  # comments are useful\n  \"rate\": 1000\n\n  // maybe\n  /* or old */\n\n  key: \"value\"\n  text: comma, no quotes!\n  commas:\n  {\n    one: 1//comment\n    two: 2\n  }\n  trailing:\n  {\n    one: 1,//comment\n    two: 2,\n  }\n  haiku:\n    '''\n    aba1111\n    ddd\n    eee\n    '''\n  favNumbers: [ 1, 2, 3, 6, 42 ]\n\n  ",
            "\"key with spaces\": spaced key\n\"key.with.dots\": dotted key\n\"123numericKey\": value\nunquoted_key: regular value",
            "// Header comment\n# Hash comment\n/* Block comment */\nitem: value // inline JS comment\nitem2: value2 # inline Hash comment\narray: [\n  /* block in array */ 1,\n  2 // inline in array\n]",
            "boolTrue: true\nboolFalse: false\nnullVal: null\nstringTrue: \"true\"\nstringNumber: \"12345\"\nnegativeNum: -987.654\nzeroNum: 0",
            "emptyObj: {}\nemptyArr: []\ncommentObj: {\n  // empty\n}\ncommentArr: [\n  # empty\n]",
            "smiley: \"\\u263A\"\ncombined: \"caf\\u00e9\"\nemoji: \"\\ud83d\\ude00\"\n",
            "sci1: 1.5e10\nsci2: 2E-5\nsci3: 1e+3\nmaxLong: 9223372036854775807\nminLong: -9223372036854775808\noverflow: 99999999999999999999\ntiny: 0.0000001\n",
            "leadingZero: 0123\njustDot: .5\ntrailingDot: 5.\nplusSign: +5\nnotANumber: 5-5\nversionString: 1.2.3\nnegZero: -0\nonlyMinus: -\n",
            "truthy: trueish\nfalsey: falsely\nnully: nullable\nexactTrue: true\nexactFalse: false\nexactNull: null\n",
            "escaped: \"line1\\nline2\\ttabbed\"\nbackslash: \"C:\\\\Users\\\\test\"\nquotes: \"It said \\\"hi\\\"\"\n",
            "note: '''single line note'''\n",
            "items: [\n  bare word,\n  \"quoted string\",\n  42,\n  true,\n  null\n]\n",
            "outer: {\n  inner: {\n    deep: value\n  }\n  list: [1, 2, [3, 4]]\n}\n",
            "emptyObj: {}\nemptyArr: []\nemptyString: \"\"\n",
            "\"\": emptyKeyName\n_underscore_key: value1\nkey-with-dashes: value2\nkey123: value3\ncaf\u00e9: value4\n\u65e5\u672c\u8a9e: japanese value\n",
            "a: 1,\nb: two,\nnoNewlineAtEnd: last value without newline",
            "spaced:   value   with   spaces   \nsingle: word\n",
            "{fog:true,planet:sun}",
            // structure
            "", " ", "\n", "#", "//", "/*", "/* x", "/**/", "/* */ a: 1", "{}", "[]", "{", "[", "}", "]", ",", ":", "a",
            "a:", "a: ", "a:1", "a:1,", "a:1,,", "a::1", ":1", " :1", "a b:1", "a :1", "a\t:1", "a\n:1", "\"a\":1",
            "'a':1", "'a' :1", "a\"b:1", "a{:1", "a,:1", "a]:1", "a\u0001:1", "{a:1}", "{a:1,}", "{a:1 b:2}",
            "{a:1\nb:2}", "{,}", "[,]", "[1,]", "[1,,2]", "[1 2]", "[1\n2]", "[a b]", "[a,b]", "[\"a\",b]", "[[]]",
            "[[], x, y]", "[[1],x,y]", "a: [], b: hello, world", "a: [1], b: hello, world", "[{}]", "[{a:1}]", "[true]",
            "[true false]", "[true,false]", "[true\nfalse]", "true", "false", "null", "1", "-1", "1.5", "\"s\"", "'s'",
            "abc", "1 2", "true x", "{} x", "[] x", "{}{}", "\"a\" \"b\"", "a: b\nc: d", "a: [1,2]\nb: 3",
            "a: {b: {c: {}}}", "a: 'x' y", "a: \"x\" y", "a: \"x\"#c", "a: \"x\"//c", "a: \"x\"/*c*/", "a: 1 #c",
            "a: x#c", "a: x //c", "a: http://x", "a: x/y", "a: x/*y", "a: x/*y*/z", "a: {b: 1}c: 2", "a: {b: 1} c: 2",
            "a:1\nb", "a:1\n\nb c: 2", "{\n  a: 1\n  b\n}", "[\n1,\n2", "{a:1", "{a:1,", "{\n", "[\n", "{a", "{a:",
            "{\"a", "{'a':", "a:{", "a:[", "a: [1,", "a: {b:1,", "a:\n", "a:\n\nb:1", "a: # c\nb: 1", "a: // c\n 1",
            "a: /* c */ 1", "a: /* c", "a: /* c *", "a: /* c */", "/* c */", "a: 1 /* c", "\ufeffa: 1", "a: 1\r\nb: 2\r\n",
            "a:1\rb:2", "a: x\r", "a: 'x'\r\n", "  a  :  1  ", "\ta:\t1\t", "{ } ", " [ ] ", "[ ,1]", "[1 , 2 ,]",
            "{a:[1,{b:[2,{c:3}]}]}", "{a:1,b:'2',c:3.5,a:x,d:true,e:null,f:[1],g:{h:1}}", "{\"a\":{\"b\":[1,2,{\"c\":null}]},\"d\":true}",
            // strings and escapes
            "a: \"\\u00e9\"", "a: \"\\u00E9\"", "a: \"\\u00g9\"", "a: \"\\u00\"", "a: \"\\u", "a: \"\\q\"", "a: \"\\", "a: \"\\u12",
            "a: \"x", "a: 'x", "\"x", "'x", "\"\\n", "\"ab", "'ab'", "a: '\\''", "a: \"\\'\"", "a: '\"'", "a: \"\\/\\#\"",
            "a: \"\\b\\f\\n\\r\\t\"", "a: \"\\ud83d\"", "a: \"\\ude00\\ud83d\"", "a: \"\\ud83d\\ude00x\"", "a: \"x\\ud83d\"",
            "a: \"\\\"\"", "a: \"a\\\\\"", "a: \"\\\\\\\\\"", "a: \"x\\ny\\tz\"", "\"a\\nb\": 1", "'a\\'b': 1",
            "a: \"line\nbreak\"", "a: 'multi\nline'", "\"\": 1", "'': 1", "a: \"\"", "a: ''", "a: '' ", "a: ''\n",
            "a: ' '", "a: \"\" x", "a: '' x",
            // multiline strings
            "a: '''x'''", "a: '''\nx\n'''", "a: '''\n  x\n    y\n  z\n  '''", "  a: '''\n    x\n    '''", "a: ''' x '''",
            "a: '''x", "a: ''''''", "a: '''''x''''", "a: '''\r\nx\r\n'''", "[''']", "['''x''']", "[\n  '''\n  a\n  '''\n]",
            "a:\n  '''\n  one\n\n  three\n  '''", "a: '''\n\tx\n'''", "a: '''   \n   x\n   '''", "a: '''\nx''''",
            "a: '''\nx'''y", "a: '''\n'''", "a: '''x\n'''", "a: '''\n\n'''", "'''x'''", "'''\nx\n'''", "''''''",
            "a: '''\n  x\n'''", "    b: '''\n  x\n      y\n    '''", "a: '''\n  a\n  ''b'\n  '''", "a: '''x''' y",
            "a: ''x", "a: '''\\n'''", "a: '''\u00e9\n\u00e9'''",
            // numbers
            "a: 0", "a: -0", "a: 00", "a: 0.0", "a: -0.0", "a: 1e5", "a: 1E5", "a: 1e+5", "a: 1e-5", "a: 1e", "a: 1e+",
            "a: 1.", "a: .1", "a: 1.e5", "a: 1.5e", "a: 9223372036854775807", "a: 9223372036854775808",
            "a: -9223372036854775808", "a: -9223372036854775809", "a: 1e308", "a: 1e309", "a: -1e309",
            "a: 2.2250738585072011e-308", "a: 4.9e-324", "a: 2e-324", "a: 3e-324", "a: 1e-400", "a: 0.1",
            "a: 123456789012345678901234567890", "a: 1 x", "a: 1 ,", "a: 1,x", "a: 1 , x", "[1,x]", "[1 ,x]",
            "a: 1 # c", "a: 1 // c", "a: 1 /* c */", "a: 1/2", "a: 1 /2", "a: -", "a: --1", "a: +1", "a: 1-",
            "a: 1.2.3", "a: 0x10", "a: Infinity", "a: NaN", "a: 1e5\n", "[-]", "[1e]", "[1e5]", "[1E5,2]",
            "[0.1,0.2]", "[1.0]", "[100]", "[1.5e300]", "[-1.0E-10]", "[1e21]", "[1e-7]", "[0.001]", "[1e7]",
            "[9999999]", "[12345678]", "a: 1\t", "a: 1\t,", "a: 1 \t ", "a: 0.000001", "a: 1000000.0",
            "a: 99999999999999999999.5", "a: -0e0", "a: 0e-0", "a: 5e-1", "1e5", "-5", "0", "-0", "-0.0", "1.0",
            "9223372036854775808", "1e999", "[01]", "[-01]", "[0.]", "[-.5]", "[1e1.5]", "[1_0]",
            // keywords
            "a: true", "a: true,", "a: true x", "a: true ,x", "a: true\t,x", "a: trueish", "a: null", "a: nulls",
            "a: false #c", "a: false//c", "a: false/*c", "a: true/x", "[true,false,null]", "[true x]", "[null ,1]",
            "a: t", "a: f", "a: n", "a: tru", "a: True", "a: NULL", "a: true\n", "[ true ]", "[ true , false ]",
            // other chars
            "\u00e9: 1", "a: \u00e9", "\u65e5\u672c\u8a9e: x", "a: \"\ud83d\ude00\"", "a: \ud83d\ude00", "\ud83d: 1",
            "a: \ud83d", "a: '''\n  \u00e9\n  '''", ", \u00e9", "{\u00e9}", "\u00e9 \u00e9: 1", "a: \u00e9\n\u00e9",
            "[\ud83d\ude00, \ud83d]", "\ud83d\ude00\ud83d\ude00: '\ud83d\ude00'", "a\u00a0b: 1", "a: x\u00a0",
            "a: \u0000", "a\u0000: 1", "a: x\u0001", "\u0001", "{\u0001}", "a: \u2028x", "a: x\u0085y"
        ));

        StringJoiner reads = new StringJoiner(",\n", "[\n", "\n]");
        java.util.function.Consumer<String> addRead = in -> {
            try{
                reads.add("{\"in\": " + jvalStr(in) + ", " + jvalRead(() -> arc.util.serialization.Jval.read(in)) + "}");
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        };
        for(String in : inputs) addRead.accept(in);
        // Objects that outgrow their first arrays.
        for(int n : new int[]{16, 17, 28, 29, 49, 50}){
            StringBuilder b = new StringBuilder("{");
            for(int k = 0; k < n; k++) b.append("k").append(k).append(":").append(k).append(k % 2 == 0 ? "," : "\n");
            addRead.accept(b.append("}").toString());
        }

        Random r = new Random(5331);
        for(int i = 0; i < 700; i++){
            StringBuilder b = new StringBuilder();
            int n = 1 + r.nextInt(14);
            for(int k = 0; k < n; k++) b.append(JVAL_TOKENS[r.nextInt(JVAL_TOKENS.length)]);
            addRead.accept(b.toString());
        }
        // Random "key: value" lines, closer to what mods write.
        String[] keys = {"a", "b", "type", "x y", "\"q\"", "'s'", "\u00e9", "k1", "", "#", "-"};
        for(int i = 0; i < 200; i++){
            StringBuilder b = new StringBuilder();
            int n = 1 + r.nextInt(5);
            for(int k = 0; k < n; k++){
                b.append(keys[r.nextInt(keys.length)]).append(r.nextBoolean() ? ": " : ":");
                b.append(r.nextInt(3) == 0 ? JVAL_TOKENS[r.nextInt(JVAL_TOKENS.length)] : jvalRandomString(r));
                b.append(new String[]{"\n", ",", ", ", "\r\n", " # c\n", "\n\n", " "}[r.nextInt(7)]);
            }
            addRead.accept(b.toString());
        }
        // What Jval writes of random trees, read back.
        for(int i = 0; i < 160; i++){
            arc.util.serialization.Jval tree = jvalRandomTree(r, 3);
            addRead.accept(tree.toString());
            for(arc.util.serialization.Jval.Jformat f : arc.util.serialization.Jval.Jformat.values()) addRead.accept(tree.toString(f));
        }
        json.append(",\n\"reads\": ").append(reads);

        // Bytes, UTF-8 with malformed sequences put in.
        int[] odd = {0x80, 0x8f, 0x90, 0x9f, 0xa0, 0xbf, 0xc0, 0xc1, 0xc2, 0xdf, 0xe0, 0xe1, 0xed, 0xee, 0xef, 0xf0, 0xf1,
            0xf3, 0xf4, 0xf5, 0xf7, 0xf8, 0xfe, 0xff};
        StringJoiner bytes = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 400; i++){
            byte[] data;
            if(i % 4 == 0){
                data = new byte[1 + r.nextInt(8)];
                for(int k = 0; k < data.length; k++) data[k] = (byte)(r.nextInt(4) == 0 ? r.nextInt(256) : odd[r.nextInt(odd.length)]);
            }else{
                String base = i % 4 == 1 ? "a: x" : inputs.get(r.nextInt(inputs.size()));
                byte[] utf = base.getBytes(StandardCharsets.UTF_8);
                List<Byte> list = new ArrayList<>();
                for(byte x : utf) list.add(x);
                int edits = 1 + r.nextInt(3);
                for(int k = 0; k < edits; k++){
                    int at = r.nextInt(list.size() + 1);
                    switch(r.nextInt(3)){
                        case 0: list.add(at, (byte)odd[r.nextInt(odd.length)]); break;
                        case 1:{
                            // A valid lead byte with too few or bad continuations.
                            int lead = new int[]{0xc3, 0xe2, 0xed, 0xf0, 0xf4}[r.nextInt(5)];
                            list.add(at, (byte)lead);
                            int conts = r.nextInt(4);
                            for(int c = 0; c < conts; c++) list.add(at + 1 + c, (byte)(0x80 + r.nextInt(64)));
                            break;
                        }
                        default: if(at < list.size()) list.subList(at, list.size()).clear();
                    }
                }
                data = new byte[list.size()];
                for(int k = 0; k < data.length; k++) data[k] = list.get(k);
            }
            java.io.Reader reader = new java.io.InputStreamReader(new java.io.ByteArrayInputStream(data));
            StringBuilder chars = new StringBuilder();
            char[] buf = new char[64];
            int got;
            while((got = reader.read(buf)) != -1) chars.append(buf, 0, got);
            StringJoiner list = new StringJoiner(", ", "[", "]");
            for(byte x : data) list.add(Integer.toString(x & 0xff));
            byte[] fin = data;
            bytes.add("{\"bytes\": " + list + ", \"chars\": " + jvalStr(chars.toString()) + ", "
                + jvalRead(() -> arc.util.serialization.Jval.read(fin)) + "}");
        }
        // Each lead byte against second bytes at the edges of what it takes, then continuations or not, cut short or not.
        for(int lead : new int[]{0xc1, 0xc2, 0xdf, 0xe0, 0xe1, 0xed, 0xee, 0xef, 0xf0, 0xf1, 0xf4, 0xf5, 0xf7, 0xf8}){
            for(int second : new int[]{0x7f, 0x80, 0x8f, 0x90, 0x9f, 0xa0, 0xbf, 0xc0}){
                for(int tail = 0; tail < 3; tail++){
                    byte[] data = tail == 0 ? new byte[]{'"', (byte)lead, (byte)second, '"'}
                        : new byte[]{'"', (byte)lead, (byte)second, (byte)(tail == 1 ? 0x80 : 0xbf), (byte)0xbf, '"'};
                    java.io.Reader reader = new java.io.InputStreamReader(new java.io.ByteArrayInputStream(data));
                    StringBuilder chars = new StringBuilder();
                    char[] buf = new char[64];
                    int got;
                    while((got = reader.read(buf)) != -1) chars.append(buf, 0, got);
                    StringJoiner list = new StringJoiner(", ", "[", "]");
                    for(byte x : data) list.add(Integer.toString(x & 0xff));
                    bytes.add("{\"bytes\": " + list + ", \"chars\": " + jvalStr(chars.toString()) + ", "
                        + jvalRead(() -> arc.util.serialization.Jval.read(data)) + "}");
                }
            }
        }
        json.append(",\n\"bytes\": ").append(bytes);

        // The package-private helpers.
        Class<?> hparser = Class.forName("arc.util.serialization.Jval$Hparser");
        Class<?> hwriter = Class.forName("arc.util.serialization.Jval$Hwriter");
        Class<?> jwriter = Class.forName("arc.util.serialization.Jval$Jwriter");
        java.lang.reflect.Method tryParse = hidden(hparser, "tryParseNumber", String.class);
        java.lang.reflect.Method escapeName = hidden(hwriter, "escapeName", String.class);
        java.lang.reflect.Method needsEscapeName = hidden(hwriter, "needsEscapeName", String.class);
        java.lang.reflect.Method startsWithKeyword = hidden(hwriter, "startsWithKeyword", String.class);
        java.lang.reflect.Method containsQuoteChar = hidden(hwriter, "containsQuoteChar", String.class);
        java.lang.reflect.Method escapeString = hidden(jwriter, "escapeString", String.class);
        List<String> helperStrings = new ArrayList<>(Arrays.asList(JVAL_STRINGS));
        helperStrings.addAll(jvalTexts());
        helperStrings.addAll(Arrays.asList("1 ,", "1\t}", "1 ]", "1 #", "1 /", "1 //x", "1 /*", "1\n", "1 x", "-1e5 ,",
            "0 ,x", "1e5]", "1.5 }", "1/", "1/x", "1//", "1 #x", "true\t", "true  ,", "true/", "true/x", "null //",
            "false/*", "falsex", "nul", "tru", "truex", "true\n,", "true\t]", "x/y", "x//y", "/", "//", "/*", "a/", "a:"));
        for(int i = 0; i < 300; i++) helperStrings.add(jvalRandomString(r));
        StringJoiner helpers = new StringJoiner(",\n", "[\n", "\n]");
        for(String s : helperStrings){
            helpers.add("[" + jvalStr(s) + ", " + jvalTry(() -> jvalTree((arc.util.serialization.Jval)tryParse.invoke(null, s))) + ", "
                + jvalStr((String)escapeName.invoke(null, s)) + ", " + needsEscapeName.invoke(null, s) + ", "
                + startsWithKeyword.invoke(null, s) + ", " + containsQuoteChar.invoke(null, s) + ", "
                + jvalStr((String)escapeString.invoke(null, s)) + "]");
        }
        json.append(",\n\"helpers\": ").append(helpers);

        // The chars each char test is true for.
        java.lang.reflect.Method isWhiteSpace = hidden(hparser, "isWhiteSpace", int.class);
        java.lang.reflect.Method isPunctuator = hidden(hwriter, "isPunctuatorChar", int.class);
        java.lang.reflect.Method needsQuotes = hidden(hwriter, "needsQuotes", char.class);
        java.lang.reflect.Method needsEscape = hidden(hwriter, "needsEscape", char.class);
        java.lang.reflect.Method needsEscapeML = hidden(hwriter, "needsEscapeML", char.class);
        StringJoiner chars = new StringJoiner(",\n", "{\n", "\n}");
        for(java.lang.reflect.Method m : new java.lang.reflect.Method[]{isWhiteSpace, isPunctuator, needsQuotes, needsEscape, needsEscapeML}){
            StringJoiner yes = new StringJoiner(", ", "[", "]");
            for(int c = -1; c <= 0xffff; c++){
                if(c < 0 && m.getParameterTypes()[0] == char.class) continue;
                Object arg = m.getParameterTypes()[0] == char.class ? (Object)(char)c : (Object)c;
                if((Boolean)m.invoke(null, arg)) yes.add(Integer.toString(c));
            }
            chars.add(jvalStr(m.getName()) + ": " + yes);
        }
        json.append(",\n\"chars\": ").append(chars);

        // Arc's JvalTest compares one output with JsonReader's, which isn't ported: its text, as Java wrote it.
        String rules = "{teams:{0:{protectCores:false,checkPlacement:false},1:{},2:{infiniteResources:true},3:{infiniteResources:true},4:{},5:{},6:{},7:{},8:{},9:{},10:{},11:{},12:{},13:{},14:{},15:{},16:{},17:{},18:{},19:{},20:{},21:{},22:{},23:{},24:{},25:{},26:{},27:{},28:{},29:{},30:{},31:{},32:{},33:{},34:{},35:{},36:{},37:{},38:{},39:{},40:{},41:{},42:{},43:{},44:{},45:{},46:{},47:{},48:{},49:{},50:{},51:{},52:{},53:{},54:{},55:{},56:{},57:{},58:{},59:{},60:{},61:{},62:{},63:{},64:{},65:{},66:{},67:{},68:{},69:{},70:{},71:{},72:{},73:{},74:{},75:{},76:{},77:{},78:{},79:{},80:{},81:{},82:{},83:{},84:{},85:{},86:{},87:{},88:{},89:{},90:{},91:{},92:{},93:{},94:{},95:{},96:{},97:{},98:{},99:{},100:{},101:{},102:{},103:{},104:{},105:{},106:{},107:{},108:{},109:{},110:{},111:{},112:{},113:{},114:{},115:{},116:{},117:{},118:{},119:{},120:{},121:{},122:{},123:{},124:{},125:{},126:{},127:{},128:{},129:{},130:{},131:{},132:{},133:{},134:{},135:{},136:{},137:{},138:{},139:{},140:{},141:{},142:{},143:{},144:{},145:{},146:{},147:{},148:{},149:{},150:{},151:{},152:{},153:{},154:{},155:{},156:{},157:{},158:{},159:{},160:{},161:{},162:{},163:{},164:{},165:{},166:{},167:{},168:{},169:{},170:{},171:{},172:{},173:{},174:{},175:{},176:{},177:{},178:{},179:{},180:{},181:{},182:{},183:{},184:{},185:{},186:{},187:{},188:{},189:{},190:{},191:{},192:{},193:{},194:{},195:{},196:{},197:{},198:{},199:{},200:{},201:{},202:{},203:{},204:{},205:{},206:{},207:{},208:{},209:{},210:{},211:{},212:{},213:{},214:{},215:{},216:{},217:{},218:{},219:{},220:{},221:{},222:{},223:{},224:{},225:{},226:{},227:{},228:{},229:{},230:{},231:{},232:{},233:{},234:{},235:{},236:{},237:{},238:{},239:{},240:{},241:{},242:{},243:{},244:{},245:{},246:{},247:{},248:{},249:{},250:{},251:{},252:{},253:{},254:{},255:{}},waveSending:false,airUseSpawns:true,wavesSpawnAtCores:false,attackMode:true,reactorExplosions:false,fire:false,logicUnitBuild:false,enemyCoreBuildRadius:80,onlyDepositCore:true,coreDestroyClear:true,hideBannedBlocks:true,dropZoneRadius:64,waveSpacing:18000,initialWaveSpacing:36000,attributes:{},spawns:[{type:arkyid,spacing:4,max:1000,scaling:0.5,shields:1000,shieldScaling:500,amount:2,effect:none,team:3},{type:locus,max:350,scaling:0.2857143,shields:150,shieldScaling:250,amount:20,effect:none,team:3},{type:precept,max:120,scaling:0.5,shields:300,shieldScaling:400,amount:10,effect:none,team:3},{type:vanquish,max:60,scaling:1.25,amount:5,effect:none,team:3},{type:conquer,begin:5,end:19,max:60,scaling:0.8,shields:3000,shieldScaling:800,amount:4,effect:none,team:3},{type:quell,begin:5,max:80,scaling:0.33333334,shields:300,shieldScaling:200,amount:2,effect:overdrive,team:3},{type:conquer,begin:14,max:60,scaling:0.6666667,shields:6000,shieldScaling:1000,amount:10,effect:shielded,team:3},{type:disrupt,begin:17,spacing:3,scaling:1.4285715,shields:1000,shieldScaling:300,amount:6,effect:overclock,team:3},{type:reign,begin:39,end:40,max:1,effect:boss,team:3}],loadout:[{item:graphite,amount:300},{item:silicon,amount:300},{item:beryllium,amount:1000},{item:tungsten,amount:160}],bannedBlocks:{values:[diode,pulverizer,inverted-sorter,mechanical-drill,overflow-gate,pulse-conduit,titanium-wall-large,junction,payload-conveyor,spore-press,meltdown,ripple,core-foundation,overdrive-dome,overdrive-projector,mass-driver,scrap-wall-large,plastanium-wall,repair-point,surge-smelter,multi-press,switch,solar-panel-large,message,hail,tile-logic-display,illuminator,kiln,unloader,liquid-container,thorium-reactor,battery,mechanical-pump,scrap-wall-huge,router,tsunami,underflow-gate,ground-factory,additive-reconstructor,hyper-processor,air-factory,graphite-press,plastanium-wall-large,door,logic-processor,cryofluid-mixer,repair-turret,scrap-wall-gigantic,swarmer,surge-tower,memory-cell,scorch,armored-conveyor,phase-wall-large,bridge-conveyor,blast-drill,blast-mixer,parallax,conduit,impulse-pump,phase-wall,phase-weaver,payload-router,titanium-wall,mend-projector,separator,rotary-pump,logic-display,salvo,titanium-conveyor,advanced-launch-pad,launch-pad,blast-door,segment,battery-large,steam-generator,shock-mine,large-logic-display,thruster,pneumatic-drill,core-shard,liquid-junction,rtg-generator,force-projector,scrap-wall,tetrative-reconstructor,plastanium-compressor,fuse,multiplicative-reconstructor,vault,thorium-wall,naval-factory,plastanium-conveyor,exponential-reconstructor,impact-reactor,copper-wall,scatter,differential-generator,laser-drill,copper-wall-large,memory-bank,cultivator,landing-pad,spectre,thermal-generator,liquid-router,core-nucleus,arc,pyratite-mixer,power-node-large,container,phase-conveyor,oil-extractor,coal-centrifuge,silicon-crucible,wave,distributor,duo,cyclone,combustion-generator,melter,sorter,disassembler,conveyor,surge-wall,plated-conduit,phase-conduit,interplanetary-accelerator,surge-wall-large,mender,bridge-conduit,power-node,solar-panel,micro-processor,water-extractor,liquid-tank,silicon-smelter,thorium-wall-large]},objectives:[],fog:true,lighting:true,ambientLight:6200005b,waveTeam:3,planet:sun}";
        json.append(",\n\"jsonReader\": [" + jvalStr(rules) + ", "
            + jvalStr(new arc.util.serialization.JsonReader().parse(rules).toJson(arc.util.serialization.JsonWriter.OutputType.minimal)) + "]");
        return json.append("}\n").toString();
    }

    /** The strings jvalValues reads as values and jval tests the helpers on: Java's parsers' edges, and decimals near float midpoints. */
    static List<String> jvalTexts(){
        Random r = new Random(5339);
        List<String> texts = new ArrayList<>(Arrays.asList("0", "-0", "+0", "1", "-1", "+1", "+", "-", "", "  ", "127",
            "128", "-128", "-129", "255", "32767", "32768", "-32768", "-32769", "2147483647", "2147483648", "-2147483648",
            "-2147483649", "9223372036854775807", "9223372036854775808", "-9223372036854775808", "-9223372036854775809",
            "007", "1_0", "12a", " 5", "5 ", "\t5\n", "\u0663", "\u0661\u0662", "\uff11\uff12", "\ud835\udfce", "-\u0661",
            "0.5", ".5", "5.", "-.5", "+.5", ".", "1e5", "1E5", "1e-5", "1e+5", "1e", "1e+", "e5", "1.5f", "1.5F", "1.5d",
            "1.5D", "1.5x", "1.5ff", "1f", "NaN", "-NaN", "+NaN", "nan", "Infinity", "-Infinity", "+Infinity",
            "infinity", "Inf", "NaNx", "Infinityx", "0x1p3", "0x1.8p1", "-0x1p-3", "0X1P3", "0x.8p1", "0x1.p1", "0x1p",
            "0x1", "0xp1", "0x.p1", "0x1p3f", "0x1p3d", "0x1fp1", "0x1.fffffffffffffp1023", "0x1p1024", "0x1p-1074",
            "0x1p-1075", "0x1.8p-1075", "0x0.0000000000001p-1022", "0x1p-149", "0x1p-150", "0x1.8p-150", "0x1p-151",
            "0x1.000001p0", "0x1.0000008p0", "0x1.0000018p0", "0x1.00000080000001p0", "0x1.00000000000008p0",
            "0x1.00000000000018p0", "0x1.000000000000081p0", "0x1.fffffffp127", "0x1.ffffffp127", "0x1.fffffe8p127",
            "0x0p0", "-0x0p0", "0x0.0p99", "0x1p99999999999", "0x1p-99999999999", "-0x1p99999999999", "0x00000001p0",
            "0x1p2147483647", "0x1p2147483648", "0x1.7ffffffffffff8p-1074", "0x1.80000000000008p-1074",
            "0x1.7fffff8p-149", "0x1.8000008p-149", "0x1.7ffffffffffff8p-1060", "0x1.7fffff8p-140", "0x1p+3", " 0x1p3 ", "0x1g", "+0x10p0", "0x8p-1077", "1.2.3", "1..2",
            "--1", "1e1e1", "3.4028235e38", "3.4028236e38", "3.4028235677973366e38", "3.4028235677973362e38",
            "3.40282356779733661637539395458142568448e38", "3.40282356779733661637539395458142568447e38",
            "3.40282356779733661637539395458142568449e38", "1.4e-45", "7e-46", "7.006492321624085e-46",
            "7.0064923216240853546186479164495807e-46", "7.0064923216240853546186479164495806e-46",
            "7.0064923216240853546186479164495807e-46", "1e-46", "4.9e-324", "2.4703282292062327e-324",
            "2.4703282292062328e-324", "1e-400", "1e400", "1.7976931348623157e308", "1.7976931348623159e308", "0.1", "0.2",
            "0.30000000000000004", "123456789012345678901234567890", "1e99999999999", "1e-99999999999",
            "0e99999999999", "0.000000000000000000000000000000001e40", "100000000000000000000000e-30",
            "1.00000017881393432617187499", "1.000000178813934326171875", "1.00000017881393432617187501",
            "000000000000000000000000000000001", "0.0000000000000000000000000000000000000000000000000000000000001e60",
            "1" + "0".repeat(400) + "e-400", "0." + "0".repeat(400) + "1e400", "1e2147483647", "1e2147483648",
            "1e-2147483648", "true", "TRUE", "True", "tRuE", "false", "yes", "t", "truee", " true", "true ", "\u00e9"));
        // Decimals within a hair of a float's midpoint, which a double reads as the midpoint itself.
        for(int i = 0; i < 30; i++){
            float f = i < 10 ? Float.intBitsToFloat(1 + r.nextInt(0x800000)) : i < 15 ? Math.nextDown(Float.MAX_VALUE) : jvalRandomFloat(r);
            if(Float.isNaN(f) || Float.isInfinite(f)) continue;
            f = Math.abs(f);
            double mid = ((double)f + (double)Math.nextUp(f)) / 2;
            java.math.BigDecimal exact = new java.math.BigDecimal(mid);
            java.math.BigDecimal hair = java.math.BigDecimal.ONE.movePointLeft(exact.scale() + 3);
            texts.add(exact.toString());
            texts.add(exact.add(hair).toString());
            texts.add(exact.subtract(hair).toString());
            texts.add("-" + exact.add(hair).toPlainString());
        }
        return texts;
    }

    /** Jval's values, equals and scripts, as data/upstream/vectors/jvalvalues.json: see jval. */
    static String jvalValues() throws Exception{
        StringBuilder json = new StringBuilder("{");
        Random r = new Random(5347);
        // Values, and every conversion of each.
        List<arc.util.serialization.Jval> values = new ArrayList<>();
        java.lang.reflect.Constructor<arc.util.serialization.Jval> make = arc.util.serialization.Jval.class.getDeclaredConstructor(Object.class);
        make.setAccessible(true);
        // For Jval.equals: the same numbers in every box, both zeros, NaNs, equal and unequal containers.
        values.addAll(Arrays.asList(arc.util.serialization.Jval.valueOf(1), arc.util.serialization.Jval.valueOf(1L),
            arc.util.serialization.Jval.valueOf(1f), arc.util.serialization.Jval.valueOf(1.0), arc.util.serialization.Jval.valueOf("1"),
            arc.util.serialization.Jval.TRUE, make.newInstance(true), arc.util.serialization.Jval.FALSE, arc.util.serialization.Jval.NULL,
            make.newInstance((Object)null), arc.util.serialization.Jval.valueOf(0f), arc.util.serialization.Jval.valueOf(-0f),
            arc.util.serialization.Jval.valueOf(0.0), arc.util.serialization.Jval.valueOf(-0.0), arc.util.serialization.Jval.valueOf(Float.NaN),
            arc.util.serialization.Jval.valueOf(Float.intBitsToFloat(0x7fc00001)), arc.util.serialization.Jval.valueOf(Double.NaN),
            arc.util.serialization.Jval.read("{a:1}"), arc.util.serialization.Jval.read("{a:1}"), arc.util.serialization.Jval.read("{a:1.0}"),
            arc.util.serialization.Jval.read("{a:1,b:2}"), arc.util.serialization.Jval.read("{b:2,a:1}"), arc.util.serialization.Jval.read("{a:1,a:2}"),
            arc.util.serialization.Jval.read("{a:2,a:1}"), arc.util.serialization.Jval.read("{a:1,b:1}"), arc.util.serialization.Jval.read("{a:null}"),
            arc.util.serialization.Jval.read("{b:null}"), arc.util.serialization.Jval.read("[1,2]"), arc.util.serialization.Jval.read("[1,2]"),
            arc.util.serialization.Jval.read("[2,1]"), arc.util.serialization.Jval.read("[1,2,3]"), arc.util.serialization.Jval.read("[[1],{a:x}]"),
            arc.util.serialization.Jval.read("[[1],{a:x}]"), arc.util.serialization.Jval.read("[]"), arc.util.serialization.Jval.read("{}"),
            arc.util.serialization.Jval.newArray(), arc.util.serialization.Jval.newObject(), arc.util.serialization.Jval.valueOf(""),
            arc.util.serialization.Jval.valueOf("a"), arc.util.serialization.Jval.valueOf("a"), arc.util.serialization.Jval.valueOf(2L),
            arc.util.serialization.Jval.valueOf(Long.MAX_VALUE), arc.util.serialization.Jval.valueOf(Long.MAX_VALUE), arc.util.serialization.Jval.valueOf(2),
            arc.util.serialization.Jval.valueOf(2.5f), arc.util.serialization.Jval.valueOf(2.5), arc.util.serialization.Jval.valueOf("true")));
        int equalsCount = values.size();
        int[] ints = {0, 1, -1, 127, 128, -128, -129, 255, 256, 32767, 32768, -32768, -32769, 65535, 65536,
            Integer.MAX_VALUE, Integer.MIN_VALUE, 16777217, -16777217, 1000000};
        for(int v : ints) values.add(arc.util.serialization.Jval.valueOf(v));
        for(int i = 0; i < 20; i++) values.add(arc.util.serialization.Jval.valueOf(r.nextInt()));
        List<Long> longs = new ArrayList<>(Arrays.asList(0L, 1L, -1L, 127L, 128L, 255L, 256L, 32768L, 65535L,
            (1L << 31) - 1, 1L << 31, -(1L << 31), -(1L << 31) - 1, 1L << 32, (1L << 32) + 5, 1L << 53, (1L << 53) + 1,
            -(1L << 53) - 1, Long.MAX_VALUE, Long.MIN_VALUE, (1L << 24) + 1, 0x80000000ffL, -0x80000000ffL));
        for(int k = 25; k < 63; k += 3){
            long base = 1L << k, half = 1L << (k - 24);
            longs.add(base + half);
            longs.add(base + half + 1);
            longs.add(base + 3 * half);
            longs.add(base + half - 1);
            longs.add(-(base + half));
            longs.add(-(base + 3 * half) - 1);
        }
        for(int i = 0; i < 20; i++) longs.add(r.nextLong());
        for(long v : longs) values.add(arc.util.serialization.Jval.valueOf(v));
        float[] floats = {0f, -0f, 1f, -1f, 0.5f, 1.5f, -1.5f, 0.1f, 1e10f, -1e10f, 1e-5f, 3e9f, -3e9f, 127.9f, -128.9f,
            128f, -129f, 32767.5f, 32768f, 65536.7f, 2.5e9f, 1e20f, -1e20f, 9.2e18f, 9.3e18f, -9.3e18f, Float.MAX_VALUE,
            Float.MIN_VALUE, Float.MIN_NORMAL, Float.NaN, Float.POSITIVE_INFINITY, Float.NEGATIVE_INFINITY, 16777217f,
            1e7f, 1e-3f, 9.999999e-4f, 100f, 1234567.9f, 0.3f};
        for(float v : floats) values.add(arc.util.serialization.Jval.valueOf(v));
        for(int i = 0; i < 20; i++) values.add(arc.util.serialization.Jval.valueOf(jvalRandomFloat(r)));
        double[] doubles = {0.0, -0.0, 1.0, -1.0, 0.1, 1e10, 1e100, 1e300, -1e300, 1e-300, 4.9e-324, Double.MAX_VALUE,
            Double.MIN_NORMAL, Double.NaN, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY, 3e9, -3e9, 0x1p63,
            -0x1p63, 9.3e18, 0x1p31, -0x1p31 - 0.5, 127.9, -128.9, 1e7, 1e-3, Math.nextDown(1e-3), 123456.789, 1e21,
            1e22, 1e23, 0x1p-1022, 3.4028235677973366e38, 3.4028235677973362e38, 1.401298464324817e-45, 7.006492321624085e-46,
            0x1.000001p0, 0x1.0000010000001p0, 32767.9, -32768.9, 2147483647.5, 100.0, 1e-7};
        for(double v : doubles) values.add(arc.util.serialization.Jval.valueOf(v));
        for(int i = 0; i < 20; i++) values.add(arc.util.serialization.Jval.valueOf(jvalRandomDouble(r)));
        List<String> texts = jvalTexts();
        for(String t : texts) values.add(arc.util.serialization.Jval.valueOf(t));
        values.addAll(Arrays.asList(arc.util.serialization.Jval.read("{a:1,b:[1,2,{c:d}],\"e f\":\"g\\nh\"}"),
            arc.util.serialization.Jval.read("[1, x, '''\n  a\n  b\n  ''', \"q\\\"\"]"), arc.util.serialization.Jval.read("[[],[[]],{}]"),
            make.newInstance(false)));

        String[] names = {"getType", "isObject", "isArray", "isNumber", "isString", "isBoolean", "isTrue", "isFalse",
            "isNull", "asByte", "asShort", "asInt", "asLong", "asFloat", "asDouble", "asString", "asBool", "toString",
            "plain", "minimal", "formatted", "hjson", "asObject", "asArray"};
        StringJoiner valueList = new StringJoiner(",\n", "[\n", "\n]");
        for(arc.util.serialization.Jval v : values){
            StringJoiner res = new StringJoiner(", ", "{", "}");
            for(String name : names){
                String result = jvalTry(() -> {
                    switch(name){
                        case "getType": return jvalStr(v.getType().name());
                        case "isObject": return "" + v.isObject();
                        case "isArray": return "" + v.isArray();
                        case "isNumber": return "" + v.isNumber();
                        case "isString": return "" + v.isString();
                        case "isBoolean": return "" + v.isBoolean();
                        case "isTrue": return "" + v.isTrue();
                        case "isFalse": return "" + v.isFalse();
                        case "isNull": return "" + v.isNull();
                        case "asByte": return "" + v.asByte();
                        case "asShort": return "" + v.asShort();
                        case "asInt": return "" + v.asInt();
                        case "asLong": return hex(v.asLong());
                        case "asFloat": return "" + (Float.floatToRawIntBits(v.asFloat()) & 0xffffffffL);
                        case "asDouble": return hex(Double.doubleToRawLongBits(v.asDouble()));
                        case "asString": return jvalStr(v.asString());
                        case "asBool": return "" + v.asBool();
                        case "toString": return jvalStr(v.toString());
                        case "plain": return jvalStr(v.toString(arc.util.serialization.Jval.Jformat.plain));
                        case "minimal": return jvalStr(v.toString(arc.util.serialization.Jval.Jformat.minimal));
                        case "formatted": return jvalStr(v.toString(arc.util.serialization.Jval.Jformat.formatted));
                        case "hjson": return jvalStr(v.toString(arc.util.serialization.Jval.Jformat.hjson));
                        case "asObject": return "" + v.asObject().size;
                        default: return "" + v.asArray().size;
                    }
                });
                res.add(jvalStr(name) + ": " + result);
            }
            valueList.add("{\"v\": " + jvalTree(v) + ", \"r\": " + res + "}");
        }
        json.append("\"values\": ").append(valueList);

        StringJoiner equals = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < equalsCount; i++){
            StringBuilder row = new StringBuilder();
            for(int j = 0; j < equalsCount; j++) row.append(values.get(i).equals(values.get(j)) ? '1' : '0');
            row.append(values.get(i).equals(null) ? '1' : '0');
            row.append(values.get(i).equals("1") ? '1' : '0');
            equals.add("\"" + row + "\"");
        }
        json.append(",\n\"equals\": ").append(equals);

        // Scripts of edits.
        String[] opNames = {"a", "b", "c", "", "a b", "\u00e9", "\ud83d\ude00", "x", "\"q\"", "1"};
        String scriptText = "{a:1,b:'2',c:3.5,a:x\nd:true,e:null,f:[1],g:{h:1},i:9223372036854775807,j:yes\n}";
        StringJoiner scripts = new StringJoiner(",\n", "[\n", "\n]");
        for(int s = 0; s < 48; s++){
            boolean array = s % 3 == 2;
            arc.util.serialization.Jval target = array ? arc.util.serialization.Jval.newArray()
                : s % 6 == 1 ? arc.util.serialization.Jval.read(scriptText)
                : arc.util.serialization.Jval.newObject();
            StringJoiner ops = new StringJoiner(",\n", "[\n", "\n]");
            for(int step = 0; step < 30; step++){
                String name = r.nextInt(25) == 0 ? null : opNames[r.nextInt(opNames.length)];
                arc.util.serialization.Jval value = r.nextInt(20) == 0 ? null : jvalRandomTree(r, 1);
                String text = r.nextInt(10) == 0 ? null : jvalRandomString(r);
                float f = jvalRandomFloat(r);
                int iv = r.nextInt(5) == 0 ? r.nextInt() : r.nextInt(100);
                long lv = jvalRandomLong(r);
                double dv = jvalRandomDouble(r);
                boolean bv = r.nextBoolean();
                String fs = "[\"f\", " + (Float.floatToRawIntBits(f) & 0xffffffffL) + "]", is = "[\"i\", " + iv + "]";
                String ls = "[\"l\", " + hex(lv) + "]", dvs = "[\"d\", " + hex(Double.doubleToRawLongBits(dv)) + "]";
                String ns = "[\"s\", " + jvalStr(name) + "]", ts = "[\"s\", " + jvalStr(text) + "]";
                String js = "[\"j\", " + jvalTree(value) + "]", bs = "[\"b\", " + bv + "]";
                int pick = r.nextInt(array ? 12 : 26);
                if(array && pick >= 8) pick = 8 + r.nextInt(18);
                String op, args;
                JvalGet run;
                arc.util.serialization.Jval t = target;
                switch(pick){
                    // add((Jval)null) puts a Java null in the array, which the port's add(nil), add((String)null), can't.
                    case 0: op = "add"; args = value == null ? "[\"j\", " + jvalTree(arc.util.serialization.Jval.NULL) + "]" : js;
                        run = () -> t.add(value == null ? arc.util.serialization.Jval.NULL : value) == t ? "\"self\"" : "\"other\""; break;
                    case 1: op = "add"; args = ts; run = () -> t.add(text) == t ? "\"self\"" : "\"other\""; break;
                    case 2: op = "add"; args = fs; run = () -> t.add((Number)f) == t ? "\"self\"" : "\"other\""; break;
                    case 3: op = "add"; args = bs; run = () -> t.add(bv) == t ? "\"self\"" : "\"other\""; break;
                    case 4: op = "addInt"; args = is; run = () -> t.add((Number)iv) == t ? "\"self\"" : "\"other\""; break;
                    case 5: op = "addLong"; args = ls; run = () -> t.add((Number)lv) == t ? "\"self\"" : "\"other\""; break;
                    case 6: op = "addDouble"; args = dvs; run = () -> t.add((Number)dv) == t ? "\"self\"" : "\"other\""; break;
                    case 7: op = "get"; args = ns; run = () -> jvalTree(t.get(name)); break;
                    case 8: op = "add"; args = ns + ", " + js; run = () -> { t.add(name, value); return "null"; }; break;
                    case 9: op = "add"; args = ns + ", " + ts; run = () -> { t.add(name, text); return "null"; }; break;
                    case 10: op = "put"; args = ns + ", " + js; run = () -> t.put(name, value) == t ? "\"self\"" : "\"other\""; break;
                    case 11: op = "put"; args = ns + ", " + ts; run = () -> t.put(name, text) == t ? "\"self\"" : "\"other\""; break;
                    case 12: op = "put"; args = ns + ", " + fs; run = () -> t.put(name, (Number)f) == t ? "\"self\"" : "\"other\""; break;
                    case 13: op = "put"; args = ns + ", " + bs; run = () -> t.put(name, bv) == t ? "\"self\"" : "\"other\""; break;
                    case 14: op = "putInt"; args = ns + ", " + is; run = () -> t.put(name, (Number)iv) == t ? "\"self\"" : "\"other\""; break;
                    case 15: op = "putLong"; args = ns + ", " + ls; run = () -> t.put(name, (Number)lv) == t ? "\"self\"" : "\"other\""; break;
                    case 16: op = "putDouble"; args = ns + ", " + dvs; run = () -> t.put(name, (Number)dv) == t ? "\"self\"" : "\"other\""; break;
                    case 17: op = "remove"; args = ns; run = () -> jvalTree(t.remove(name)); break;
                    case 18: op = "has"; args = ns; run = () -> "" + t.has(name); break;
                    case 19: op = "getInt"; args = ns + ", " + is; run = () -> "" + t.getInt(name, iv); break;
                    case 20: op = "getLong"; args = ns + ", " + ls; run = () -> hex(t.getLong(name, lv)); break;
                    case 21: op = "getFloat"; args = ns + ", " + fs; run = () -> "" + (Float.floatToRawIntBits(t.getFloat(name, f)) & 0xffffffffL); break;
                    case 22: op = "getDouble"; args = ns + ", " + dvs; run = () -> hex(Double.doubleToRawLongBits(t.getDouble(name, dv))); break;
                    case 23: op = "getBool"; args = ns + ", " + bs; run = () -> "" + t.getBool(name, bv); break;
                    case 24: op = "getString"; args = ns; run = () -> jvalStr(t.getString(name)); break;
                    default: op = "getString"; args = ns + ", " + ts; run = () -> jvalStr(t.getString(name, text)); break;
                }
                String out = jvalTry(run);
                ops.add("{\"op\": \"" + op + "\", \"args\": [" + args + "], \"out\": " + out + ", \"after\": " + jvalTree(target) + "}");
            }
            scripts.add("{\"start\": " + (s % 6 == 1 ? "\"read\", \"text\": " + jvalStr(scriptText) : array ? "\"array\"" : "\"object\"") + ", \"ops\": " + ops + "}");
        }
        json.append(",\n\"scripts\": ").append(scripts);
        return json.append("}\n").toString();
    }

    static String num(){
        List<Float> values = new ArrayList<>();
        for(float f : floats(9, 0, 0f)) values.add(f);
        for(float f : new float[]{1e7f, 9999999f, 1e-3f, 9.999999e-4f, 0.1f, 0.2f, 0.3f, 100f, 1234567f, 1.0E-4f,
            Float.MAX_VALUE, -Float.MAX_VALUE, Float.MIN_NORMAL, 2f / 3f, 1f / 3f, 16777216f, 16777215f, 3.4e38f,
            1.17549435E-38f, 1.4E-45f, 123456.79f, 0.007f, 2.5e-5f}) values.add(f);
        Rand r = new Rand(17);
        for(int i = 0; i < 300; i++) values.add(r.random(-1f, 1f) * (float)Math.pow(10, r.random(-12, 12)));
        for(int i = 0; i < 100; i++) values.add(Float.intBitsToFloat(r.nextInt()));
        values.add(Float.intBitsToFloat(0xffc00001));

        StringJoiner entries = new StringJoiner(",\n", "{\"floats\": [\n", "\n]}\n");
        for(float f : values){
            entries.add("[" + (Float.floatToRawIntBits(f) & 0xffffffffL) + ", \"" + Float.toString(f) + "\", "
                + Float.floatToIntBits(f) + "]");
        }
        return entries.toString();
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

    /**
     * Java's int operators and the Integer statics upstream calls (src/core/java/Integer.luau), and
     * Long.numberOfLeadingZeros: edge ints, shift counts past 31 and below 0, and parseInt's valid and invalid strings,
     * Unicode digits and a digit past U+FFFF among them.
     */
    static String integer(){
        Calls c = new Calls(), l = new Calls();
        Rand r = new Rand(23);
        List<Integer> ints = new ArrayList<>(Arrays.asList(0, 1, -1, 2, -2, 7, 31, 32, 33, -31, -32, -33, 255, 256,
            65535, 65536, 0x55555555, 0xaaaaaaaa, 123456789, -987654321, Integer.MAX_VALUE, Integer.MIN_VALUE,
            Integer.MAX_VALUE - 1, Integer.MIN_VALUE + 1));
        int edges = ints.size();
        for(int i = 0; i < 24; i++) ints.add(r.nextInt());
        for(int i = 0; i < 8; i++) ints.add(r.nextInt() >> r.random(0, 31));
        int[] counts = {0, 1, 7, 15, 16, 31, 32, 33, 63, 64, 100, -1, -31, -32, -33, Integer.MIN_VALUE};
        for(int a : ints){
            c.call("bnot", "I>I", ~a, a);
            c.call("numberOfLeadingZeros", "I>I", Integer.numberOfLeadingZeros(a), a);
            c.call("toHexString", "I>S", Integer.toHexString(a), a);
            c.call("toString", "I>S", Integer.toString(a), a);
            for(int radix : new int[]{2, 8, 16, 36, 7, 1, 37, 0, -16}){
                c.call("toString", "II>S", Integer.toString(a, radix), a, radix);
            }
            for(int radix : new int[]{10, 2, 8, 16, 36, 7}){
                String text = Integer.toString(a, radix);
                c.attempt("parseInt", "SI>I", () -> Integer.parseInt(text, radix), text, radix);
            }
            for(int n : counts){
                c.call("shl", "II>I", a << n, a, n);
                c.call("shr", "II>I", a >> n, a, n);
                c.call("ushr", "II>I", a >>> n, a, n);
            }
        }
        for(int i = 0; i < ints.size(); i++){
            int a = ints.get(i);
            for(int j = 0; j < ints.size(); j += (i < edges ? 1 : 5)){
                int b = ints.get(j);
                c.call("band", "II>I", a & b, a, b);
                c.call("bor", "II>I", a | b, a, b);
                c.call("bxor", "II>I", a ^ b, a, b);
                c.call("compare", "II>I", Integer.compare(a, b), a, b);
            }
        }
        String[] texts = {"0", "-0", "+0", "123", "-123", "+5", "007", "2147483647", "-2147483648", "2147483648",
            "-2147483649", "4294967295", "99999999999", "00000000000000000001", "-00000000002147483648", "", "+", "-",
            "--1", "+-1", "abc", "12a", " 12", "12 ", "0x10", "1_000", "1.0", "1e3", "\u0663\u0664",
            "\uff11\uff12", "-\u0665", "\ud835\udfce", "\u00b2", "\u2167", "ff", "FF", "zz", "Kona", "1010", "2",
            "7fffffff", "80000000", "-80000000", "ffffffff", "-7FFFFFFF", "\u0661\u0660"};
        for(String text : texts){
            c.attempt("parseInt", "S>I", () -> Integer.parseInt(text), text);
            c.attempt("valueOf", "S>I", () -> Integer.valueOf(text), text);
            for(int radix : new int[]{2, 16, 27, 36, 1, 37}){
                c.attempt("parseInt", "SI>I", () -> Integer.parseInt(text, radix), text, radix);
            }
        }
        c.call("MIN_VALUE", ">I", Integer.MIN_VALUE);
        c.call("MAX_VALUE", ">I", Integer.MAX_VALUE);
        c.call("SIZE", ">I", Integer.SIZE);

        List<Long> longs = new ArrayList<>(Arrays.asList(0L, 1L, -1L, 1L << 31, 1L << 32, (1L << 32) - 1,
            1L << 62, Long.MIN_VALUE, Long.MAX_VALUE, 0xffffffffL, 0x100000000L, 0x80000000L));
        for(int i = 0; i < 40; i++) longs.add(r.nextLong() >>> r.random(0, 63));
        for(long v : longs) l.call("numberOfLeadingZeros", "J>I", Long.numberOfLeadingZeros(v), v);
        return "{\"integer\": " + c.out + ",\n\"long\": " + l.out + "}\n";
    }

    static int[] ints(byte[] a){
        int[] out = new int[a.length];
        for(int i = 0; i < a.length; i++) out[i] = a[i];
        return out;
    }

    static int[] ints(short[] a){
        int[] out = new int[a.length];
        for(int i = 0; i < a.length; i++) out[i] = a[i];
        return out;
    }

    /**
     * Small arc.util classes: Pack's every method over bytes, shorts, edge ints and longs (bytes outside 0 to 15 for
     * byteByte too); Align's flags over 0 to 31; and Interval scripts, "@new" making one of some capacity and "@time"
     * setting Time.time (backwards too), between gets, checks, resets (recorded as getTime after), clears and getTimes.
     */
    static String util(){
        Calls pk = new Calls(), al = new Calls(), iv = new Calls();
        Rand r = new Rand(29);
        for(float x : floats(31, 12, 2f)){
            for(float y : new float[]{0f, -0f, 0.5f, 1f, 1.5f, -1f, 0.25f, 0.99999994f, 1e-5f, Float.NaN, 0.33333334f}){
                pk.call("packUv", "FF>F", Pack.packUv(x, y), x, y);
            }
        }
        // Where x * 65535 lands just under or over an int, rounding it to a float first can carry it across. The
        // other coordinate is 0.25 and y stays under 32640, since a high half from 0x7f80 up makes the float a NaN,
        // which matches any NaN.
        for(int k = 0; k < 120; k++){
            float x = (float)r.random(0, 65535) / 65535f, y = (float)r.random(0, 32639) / 65535f;
            for(int d = -1; d <= 1; d++){
                float vx = d < 0 ? Math.nextDown(x) : d > 0 ? Math.nextUp(x) : x;
                float vy = d < 0 ? Math.nextDown(y) : d > 0 ? Math.nextUp(y) : y;
                pk.call("packUv", "FF>F", Pack.packUv(vx, 0.25f), vx, 0.25f);
                pk.call("packUv", "FF>F", Pack.packUv(0.25f, vy), 0.25f, vy);
            }
        }
        for(int b = -128; b < 128; b++){
            byte v = (byte)b;
            pk.call("u", "I>I", Pack.u(v), b);
            pk.call("leftByte", "I>I", (int)Pack.leftByte(v), b);
            pk.call("rightByte", "I>I", (int)Pack.rightByte(v), b);
        }
        short[] shorts = {0, 1, -1, 255, 256, -256, 0x7fff, (short)0x8000, (short)0x8001, 0x1234, (short)0xfedc, 15, -129};
        for(short a : shorts){
            pk.call("uShort", "I>I", Pack.u(a), (int)a);
            pk.call("leftByteShort", "I>I", (int)Pack.leftByte(a), (int)a);
            pk.call("rightByteShort", "I>I", (int)Pack.rightByte(a), (int)a);
            for(short b : shorts) pk.call("shortInt", "II>I", Pack.shortInt(a, b), (int)a, (int)b);
        }
        byte[] bytes = {0, 1, 2, 7, 15, 16, -1, -16, 127, -128, 0x55, -0x56};
        for(byte a : bytes){
            for(byte b : bytes){
                pk.call("byteByte", "II>I", (int)Pack.byteByte(a, b), (int)a, (int)b);
                pk.call("shortByte", "II>I", (int)Pack.shortByte(a, b), (int)a, (int)b);
            }
        }
        List<Integer> ints = new ArrayList<>(Arrays.asList(0, 1, -1, 0xffff, 0x10000, 0x7fff8000, 0x12345678, 0x89abcdef,
            Integer.MAX_VALUE, Integer.MIN_VALUE, -65536, 32768));
        for(int i = 0; i < 12; i++) ints.add(r.nextInt());
        for(int a : ints){
            pk.call("uInt", "I>J", Pack.u(a), a);
            pk.call("leftShort", "I>I", (int)Pack.leftShort(a), a);
            pk.call("rightShort", "I>I", (int)Pack.rightShort(a), a);
            pk.call("bytes", "I>K", ints(Pack.bytes(a, new byte[4])), a);
            for(int b : ints){
                pk.call("longInt", "II>J", Pack.longInt(a, b), a, b);
                pk.call("bitmask", "IIZ>I", Pack.bitmask(a, b, true), a, b, true);
                pk.call("bitmask", "IIZ>I", Pack.bitmask(a, b, false), a, b, false);
            }
        }
        List<Long> longs = new ArrayList<>(Arrays.asList(0L, 1L, -1L, Long.MIN_VALUE, Long.MAX_VALUE, 0xffffffffL,
            0x100000000L, 0x0123456789abcdefL, 0xfedcba9876543210L, 0x80008000_80008000L));
        for(int i = 0; i < 12; i++) longs.add(r.nextLong());
        for(long v : longs){
            pk.call("leftInt", "J>I", Pack.leftInt(v), v);
            pk.call("rightInt", "J>I", Pack.rightInt(v), v);
            short[] parts = Pack.shorts(v, new short[4]);
            pk.call("shorts", "J>K", ints(parts), v);
            pk.call("longShorts", "K>J", Pack.longShorts(parts), (Object)ints(parts));
        }
        for(int k = 0; k < 40; k++){
            short[] parts = {(short)r.nextInt(), (short)r.nextInt(), (short)r.nextInt(), (short)r.nextInt()};
            pk.call("longShorts", "K>J", Pack.longShorts(parts), (Object)ints(parts));
            byte[] four = {(byte)r.nextInt(), (byte)r.nextInt(), (byte)r.nextInt(), (byte)r.nextInt()};
            pk.call("intBytes", "IIII>I", Pack.intBytes(four[0], four[1], four[2], four[3]), (int)four[0], (int)four[1],
                (int)four[2], (int)four[3]);
            pk.call("intBytes", "K>I", Pack.intBytes(four), (Object)ints(four));
        }
        pk.call("byteValue", "Z>I", (int)Pack.byteValue(true), true);
        pk.call("byteValue", "Z>I", (int)Pack.byteValue(false), false);

        for(String name : new String[]{"center", "top", "bottom", "left", "right", "topLeft", "topRight", "bottomLeft",
            "bottomRight"}){
            try{
                al.call(name, ">I", Align.class.getField(name).getInt(null));
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
        }
        for(int a = 0; a < 32; a++){
            al.call("isLeft", "I>Z", Align.isLeft(a), a);
            al.call("isRight", "I>Z", Align.isRight(a), a);
            al.call("isTop", "I>Z", Align.isTop(a), a);
            al.call("isBottom", "I>Z", Align.isBottom(a), a);
            al.call("isCenterVertical", "I>Z", Align.isCenterVertical(a), a);
            al.call("isCenterHorizontal", "I>Z", Align.isCenterHorizontal(a), a);
            al.call("toString", "I>S", Align.toString(a), a);
        }

        float saved = Time.time;
        float[] times = {0f, 0.1f, 1f, 2.5f, 7f, 59.9f, 60f, 100.3f, 1e6f, 16777216f, -3f, 33.333332f};
        for(int s = 0; s < 6; s++){
            int capacity = 1 + r.random(0, 4);
            Interval in = new Interval(capacity);
            iv.call("@new", "I>Z", true, capacity);
            float now = 0f;
            Time.time = now;
            iv.call("@time", "F>Z", true, now);
            for(int step = 0; step < 120; step++){
                int op = r.random(0, 9);
                int id = r.random(0, capacity);
                float t = r.chance(0.3) ? times[r.random(0, times.length - 1)] : r.random(0f, 40f);
                if(op <= 2){
                    // Now and then a jump to a time far from the timers', where a difference isn't a float.
                    now = r.chance(0.1) ? now - r.random(0f, 30f) : r.chance(0.1) ? times[r.random(0, times.length - 1)]
                        + r.random(0f, 1f) : now + r.random(0f, 25f);
                    Time.time = now;
                    iv.call("@time", "F>Z", true, now);
                }else if(op == 3 && id < capacity && r.chance(0.5)){
                    // A time at the float difference, or an ulp either side: the difference is rounded to a float.
                    float gap = Time.time - in.getTimes()[id];
                    float[] near = {Math.nextDown(gap), gap, Math.nextUp(gap)};
                    float edge = near[r.random(0, 2)];
                    iv.call("check", "IF>Z", in.check(id, edge), id, edge);
                }else if(op == 3){
                    iv.attempt("get", "IF>Z", () -> in.get(id, t), id, t);
                }else if(op == 4){
                    iv.call("get", "F>Z", in.get(t), t);
                }else if(op == 5){
                    iv.attempt("check", "IF>Z", () -> in.check(id, t), id, t);
                }else if(op == 6){
                    iv.attempt("reset", "IF>F", () -> {
                        in.reset(id, t);
                        return in.getTime(id);
                    }, id, t);
                }else if(op == 7){
                    iv.attempt("getTime", "I>F", () -> in.getTime(id), id);
                }else if(op == 8){
                    in.clear();
                    iv.call("clear", ">A", in.getTimes());
                }else{
                    iv.call("getTimes", ">A", in.getTimes().clone());
                }
            }
        }
        // A timer that went off at a small time, checked at far times: the difference isn't a float, and rounding
        // it to one can carry it up to the time checked for.
        for(float last : new float[]{0.1f, 0.3f, 1f / 3f, 7.77f}){
            Interval in = new Interval(1);
            Time.time = last;
            iv.call("@new", "I>Z", true, 1);
            iv.call("@time", "F>Z", true, last);
            iv.call("get", "IF>Z", in.get(0, 0f), 0, 0f);
            for(int k = 0; k < 12; k++){
                float far = (float)r.random(1000f, 2e7f);
                Time.time = far;
                iv.call("@time", "F>Z", true, far);
                float gap = far - last;
                for(float edge : new float[]{Math.nextDown(gap), gap, Math.nextUp(gap)}){
                    iv.call("check", "IF>Z", in.check(0, edge), 0, edge);
                }
                iv.call("getTime", "I>F", in.getTime(0), 0);
            }
        }
        Time.time = saved;
        return "{\"pack\": " + pk.out + ",\n\"align\": " + al.out + ",\n\"interval\": " + iv.out + "}\n";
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

    // Build's placement and breaking checks and World's getDarkness, over real content in a headless game
    // (ContentDump's boot). Each case's setup is written out with its queries and Java's answers, and the port
    // rebuilds the same world from it: w/h tiles of one floor, with tile overrides (floor, overlay, wall, the
    // data byte, a building's team and rotation, noBuild to drop the building a wall tile would get), Rules
    // fields by name (planet a Planets holder name or null), banned blocks, per-team block counts, cores at
    // tile positions, an allocated sector for getDarkness' circle term (its planet has no generator, so
    // getSize() is 1 on both sides), and block limits. Fog, the place-range check and unit overlap stay out:
    // they read fogControl, the indexer and Units, which the port errors on by name; its hand spec holds those.
    static final class BTile{
        int x, y, data, buildTeam = -1, buildRot;
        String floor, overlay, wall;
        boolean noBuild;
        BTile(int x, int y){ this.x = x; this.y = y; }
        BTile floor(String f){ floor = f; return this; }
        BTile overlay(String o){ overlay = o; return this; }
        BTile wall(String w){ wall = w; return this; }
        BTile data(int d){ data = d; return this; }
        BTile build(int team, int rot){ buildTeam = team; buildRot = rot; return this; }
        BTile noBuild(){ noBuild = true; return this; }
    }

    static final class BQuery{
        String fn, block;
        int team = 1, x, y, rot;
        boolean vis = true, core = true;
        BQuery(String fn, int x, int y){ this.fn = fn; this.x = x; this.y = y; }
        BQuery block(String b){ block = b; return this; }
        BQuery team(int t){ team = t; return this; }
        BQuery rot(int r){ rot = r; return this; }
        BQuery vis(boolean v){ vis = v; return this; }
        BQuery core(boolean c){ core = c; return this; }
    }

    static final class BCase{
        String name, floor = "stone", planet = "serpulo";
        int w = 9, h = 9;
        java.util.List<BTile> tiles = new java.util.ArrayList<>();
        java.util.Map<String, Object> rules = new java.util.LinkedHashMap<>();
        java.util.List<String> ban = new java.util.ArrayList<>();
        java.util.List<int[]> cores = new java.util.ArrayList<>(); // team, tile x, tile y
        java.util.List<Object[]> counts = new java.util.ArrayList<>(); // team, block name, count
        java.util.Map<String, Integer> limits = new java.util.LinkedHashMap<>();
        Float sectorRot;
        int sectorCorners;
        boolean sectorPreset;
        java.util.List<BQuery> queries = new java.util.ArrayList<>();
        BCase(String name){ this.name = name; }
        BCase size(int w, int h){ this.w = w; this.h = h; return this; }
        BCase floor(String f){ floor = f; return this; }
        BCase tile(BTile t){ tiles.add(t); return this; }
        BCase rule(String k, Object v){ rules.put(k, v); return this; }
        BCase query(BQuery q){ queries.add(q); return this; }
        BQuery place(String block, int x, int y){
            BQuery q = new BQuery("validPlaceIgnoreUnits", x, y).block(block);
            queries.add(q);
            return q;
        }
        BCase dark(int x, int y){ queries.add(new BQuery("getDarkness", x, y)); return this; }
    }

    static String build() throws Exception{
        String[] result = {null};
        Throwable[] error = {null};
        boolean[] done = {false};
        arc.ApplicationCore core = new arc.ApplicationCore(){
            @Override
            public void setup(){
                try{
                    arc.Core.settings.setDataDirectory(new arc.files.Fi(
                        java.nio.file.Files.createTempDirectory("rodustry-vectors").toFile()));
                    mindustry.Vars.headless = true;
                    mindustry.Vars.net = new mindustry.net.Net(null);
                    mindustry.Vars.tree = new mindustry.core.FileTree();
                    mindustry.Vars.init();
                    mindustry.Vars.world = new mindustry.core.World();
                    mindustry.Vars.content.createBaseContent();
                    add(mindustry.Vars.logic = new mindustry.core.Logic());
                    add(mindustry.Vars.netServer = new mindustry.core.NetServer());
                    mindustry.Vars.content.init();
                    result[0] = buildCases();
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new Exception(error[0]);
        return result[0];
    }

    static mindustry.world.Block blockNamed(String name){
        return (mindustry.world.Block)mindustry.Vars.content.getByName(mindustry.ctype.ContentType.block, name);
    }

    static String buildCases() throws Exception{
        var unsafeField = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafeField.setAccessible(true);
        var unsafe = (sun.misc.Unsafe)unsafeField.get(null);
        java.util.List<BCase> cases = new java.util.ArrayList<>();

        BCase open = new BCase("open");
        open.tile(new BTile(5, 4).floor("salt"))
            .tile(new BTile(6, 4).overlay("ore-copper"))
            .tile(new BTile(3, 4).floor("space"))
            .tile(new BTile(6, 6).wall("stone-wall").data(3));
        open.place("copper-wall", 4, 4);
        open.place("conveyor", 4, 4);
        open.query(new BQuery("validPlace", 4, 4).block("conveyor"));
        open.query(new BQuery("checkNoUnitOverlap", 4, 4).block("conveyor"));
        open.place("copper-wall", 0, 4);
        open.place("copper-wall", 1, 4);
        open.place("copper-wall-large", 1, 1);
        open.place("copper-wall-large", 2, 2);
        open.place("copper-wall", 20, 20);
        open.place("copper-wall", -1, 4);
        open.place("router", 4, 4).vis(false);
        open.place("stone", 4, 4).vis(false);
        open.place("stone", 5, 4).vis(false);
        open.place("ore-copper", 4, 4).vis(false);
        open.place("ore-copper", 6, 4).vis(false);
        open.place("copper-wall", 3, 4);
        open.query(new BQuery("validBreak", 4, 4));
        open.query(new BQuery("contactsGround", 4, 4).block("copper-wall"));
        open.query(new BQuery("contactsShallows", 4, 4).block("copper-wall"));
        open.dark(0, 0).dark(1, 1).dark(2, 2).dark(4, 4).dark(8, 8).dark(-1, 0).dark(0, -2).dark(6, 6);
        cases.add(open);

        BCase deep = new BCase("deep").floor("deep-water");
        deep.tile(new BTile(5, 4).floor("shallow-water")).tile(new BTile(4, 5).floor("stone"));
        deep.place("copper-wall", 4, 4);
        deep.place("mechanical-pump", 4, 4);
        deep.place("mechanical-pump", 3, 3);
        deep.query(new BQuery("contactsShallows", 4, 4).block("copper-wall"));
        deep.query(new BQuery("contactsShallows", 3, 3).block("copper-wall"));
        deep.query(new BQuery("contactsGround", 4, 4).block("copper-wall"));
        deep.query(new BQuery("contactsGround", 3, 3).block("copper-wall"));
        deep.query(new BQuery("contactsGround", 3, 3).block("copper-wall-large"));
        deep.query(new BQuery("contactsShallows", 3, 3).block("copper-wall-large"));
        cases.add(deep);

        BCase walls = new BCase("walls");
        walls.tile(new BTile(4, 4).wall("copper-wall").build(1, 0))
            .tile(new BTile(5, 4).wall("conveyor").build(1, 0))
            .tile(new BTile(6, 4).wall("conveyor").build(0, 0))
            .tile(new BTile(4, 5).wall("copper-wall").noBuild());
        walls.query(new BQuery("validBreak", 4, 4));
        walls.query(new BQuery("validBreak", 4, 4).team(2));
        walls.query(new BQuery("validBreak", 5, 4));
        walls.query(new BQuery("validBreak", 4, 5));
        walls.query(new BQuery("validBreak", 4, 5).team(2));
        walls.place("conveyor", 5, 4);
        walls.place("conveyor", 5, 4).rot(1);
        walls.place("router", 4, 4);
        walls.place("copper-wall-large", 4, 4);
        walls.place("conveyor", 6, 4);
        walls.place("copper-wall", 4, 5);
        cases.add(walls);

        BCase erekir = new BCase("erekir planet");
        erekir.planet = "erekir";
        erekir.place("router", 4, 4);
        erekir.place("duct", 4, 4);
        cases.add(erekir);

        BCase noPlanet = new BCase("no planet");
        noPlanet.planet = null;
        noPlanet.place("router", 4, 4);
        cases.add(noPlanet);

        BCase editor = new BCase("editor").rule("editor", true);
        editor.tile(new BTile(5, 4).floor("salt"));
        editor.place("stone", 4, 4);
        editor.place("stone", 5, 4);
        editor.place("copper-wall", 0, 4);
        cases.add(editor);

        BCase banned = new BCase("banned");
        banned.ban.add("router");
        banned.place("router", 4, 4);
        banned.place("router", 4, 4).team(2);
        cases.add(banned);

        BCase waveBan = new BCase("wave team ban").rule("waves", true);
        waveBan.ban.add("router");
        waveBan.place("router", 4, 4);
        waveBan.place("router", 4, 4).team(2);
        cases.add(waveBan);

        BCase limits = new BCase("limits");
        limits.limits.put("router", 1);
        limits.counts.add(new Object[]{1, "router", 1});
        limits.place("router", 4, 4);
        limits.place("router", 4, 4).team(2);
        cases.add(limits);

        BCase cores = new BCase("core radius").size(30, 30);
        cores.cores.add(new int[]{2, 15, 15});
        cores.place("copper-wall", 20, 15);
        cores.place("copper-wall", 20, 15).team(2);
        cores.place("copper-wall", 20, 15).core(false);
        cores.place("copper-wall", 20, 15).team(0).vis(false);
        cases.add(cores);

        BCase polygon = new BCase("polygon cores").size(30, 30).rule("polygonCoreProtection", true);
        polygon.cores.add(new int[]{1, 3, 3});
        polygon.cores.add(new int[]{2, 26, 26});
        polygon.place("copper-wall", 5, 5);
        polygon.place("copper-wall", 24, 24);
        cases.add(polygon);

        BCase sector = new BCase("sector darkness").size(30, 30);
        sector.sectorRot = 25.5f;
        sector.sectorCorners = 5;
        sector.dark(15, 15).dark(0, 0).dark(29, 29).dark(40, 15).dark(100, 100).dark(-20, 15).dark(15, -30);
        // Placements on the darkness boundary: the circle term is exactly 3 at (15, 10) (the center check)
        // and inside the 2x2 at (20, 16) whose center is 2 (the size-2 loop check), and 1 at (15, 15).
        // checkVisible is off, since the allocated sector's planet is no content planet: environmentBuildable
        // would refuse every block before darkness is read. Air alwaysReplace lets the payload clause pass.
        sector.place("copper-wall", 15, 10).vis(false);
        sector.place("copper-wall-large", 20, 16).vis(false);
        sector.place("copper-wall", 15, 15).vis(false);
        cases.add(sector);

        BCase preset = new BCase("preset darkness").size(30, 30);
        preset.sectorRot = 25.5f;
        preset.sectorCorners = 5;
        preset.sectorPreset = true;
        preset.dark(15, 15).dark(100, 100).dark(-20, 15);
        cases.add(preset);

        BCase limitArea = new BCase("limit area darkness").size(20, 20)
            .rule("limitMapArea", true).rule("limitX", 5).rule("limitY", 5).rule("limitWidth", 10)
            .rule("limitHeight", 10);
        limitArea.dark(5, 10).dark(6, 10).dark(7, 10).dark(0, 0).dark(14, 14).dark(19, 19);
        cases.add(limitArea);

        StringJoiner out = new StringJoiner(",\n", "{\"cases\": [\n", "\n]}\n");
        for(BCase c : cases) out.add(buildCase(unsafe, c));
        return out.toString();
    }

    static String buildCase(sun.misc.Unsafe unsafe, BCase c) throws Exception{
        mindustry.Vars.state = new mindustry.core.GameState();
        var state = mindustry.Vars.state;
        for(var e : c.rules.entrySet()) setFieldAny(state.rules, e.getKey(), e.getValue());
        if(c.planet == null){
            setFieldAny(state.rules, "planet", null);
        }else{
            var pf = mindustry.content.Planets.class.getDeclaredField(c.planet);
            pf.setAccessible(true);
            setFieldAny(state.rules, "planet", pf.get(null));
        }
        for(String banned : c.ban) state.rules.bannedBlocks.add(blockNamed(banned));
        for(var e : c.limits.entrySet()) state.rules.blockLimits.put(blockNamed(e.getKey()), e.getValue());

        var world = new mindustry.core.World();
        mindustry.Vars.world = world;
        world.resize(c.w, c.h);
        world.setGenerating(true);
        var air = blockNamed("air");
        for(int x = 0; x < c.w; x++){
            for(int y = 0; y < c.h; y++){
                BTile found = null;
                for(BTile t : c.tiles) if(t.x == x && t.y == y) found = t;
                var floor = found != null && found.floor != null ? blockNamed(found.floor) : blockNamed(c.floor);
                var overlay = found != null && found.overlay != null ? blockNamed(found.overlay) : air;
                var wall = found != null && found.wall != null ? blockNamed(found.wall) : air;
                var tile = new mindustry.world.Tile(x, y, floor.id, overlay.id, wall.id);
                if(found != null){
                    tile.data = (byte)found.data;
                    if(found.noBuild) setFieldAny(tile, "build", null);
                    else if(found.buildTeam >= 0 && tile.build != null){
                        setFieldAny(tile.build, "team", mindustry.game.Team.get(found.buildTeam));
                        setFieldAny(tile.build, "rotation", (byte)found.buildRot);
                    }
                }
                world.tiles.set(x, y, tile);
            }
        }
        world.setGenerating(false);

        for(int[] coreAt : c.cores){
            var core = (mindustry.world.blocks.storage.CoreBlock.CoreBuild)unsafe.allocateInstance(
                mindustry.world.blocks.storage.CoreBlock.CoreBuild.class);
            setFieldAny(core, "team", mindustry.game.Team.get(coreAt[0]));
            setFieldAny(core, "x", (float)(coreAt[1] * mindustry.Vars.tilesize));
            setFieldAny(core, "y", (float)(coreAt[2] * mindustry.Vars.tilesize));
            state.teams.registerCore(core);
        }
        for(Object[] count : c.counts){
            var data = state.teams.get(mindustry.game.Team.get((Integer)count[0]));
            var seq = data.getBuildings(blockNamed((String)count[1]));
            var dummy = (mindustry.gen.Building)unsafe.allocateInstance(mindustry.gen.Building.class);
            for(int i = 0; i < (Integer)count[2]; i++) seq.add(dummy);
        }
        if(c.sectorRot != null){
            var sector = (mindustry.type.Sector)unsafe.allocateInstance(mindustry.type.Sector.class);
            var rect = (mindustry.type.Sector.SectorRect)unsafe.allocateInstance(
                mindustry.type.Sector.SectorRect.class);
            setFieldAny(rect, "rotation", c.sectorRot);
            var ptile = (mindustry.graphics.g3d.PlanetGrid.Ptile)unsafe.allocateInstance(
                mindustry.graphics.g3d.PlanetGrid.Ptile.class);
            setFieldAny(ptile, "corners", new mindustry.graphics.g3d.PlanetGrid.Corner[c.sectorCorners]);
            var planet = (mindustry.type.Planet)unsafe.allocateInstance(mindustry.type.Planet.class);
            setFieldAny(sector, "rect", rect);
            setFieldAny(sector, "tile", ptile);
            setFieldAny(sector, "planet", planet);
            if(c.sectorPreset){
                setFieldAny(sector, "preset", unsafe.allocateInstance(mindustry.type.SectorPreset.class));
            }
            setFieldAny(state.rules, "sector", sector);
        }

        StringJoiner queries = new StringJoiner(", ", "[", "]");
        for(BQuery q : c.queries){
            StringBuilder b = new StringBuilder("{\"fn\": " + Calls.encode('S', q.fn)
                + ", \"x\": " + q.x + ", \"y\": " + q.y);
            var team = mindustry.game.Team.get(q.team);
            var block = q.block == null ? null : blockNamed(q.block);
            switch(q.fn){
                case "validPlaceIgnoreUnits" -> {
                    b.append(", \"block\": ").append(Calls.encode('S', q.block)).append(", \"team\": ").append(q.team)
                        .append(", \"rot\": ").append(q.rot).append(", \"vis\": ").append(q.vis)
                        .append(", \"core\": ").append(q.core)
                        .append(", \"z\": ").append(mindustry.world.Build.validPlaceIgnoreUnits(block, team, q.x, q.y, q.rot, q.vis, q.core));
                }
                case "validPlace" -> {
                    b.append(", \"block\": ").append(Calls.encode('S', q.block)).append(", \"team\": ").append(q.team)
                        .append(", \"rot\": ").append(q.rot).append(", \"vis\": ").append(q.vis)
                        .append(", \"core\": ").append(q.core)
                        .append(", \"z\": ").append(mindustry.world.Build.validPlace(block, team, q.x, q.y, q.rot, q.vis, q.core));
                }
                case "checkNoUnitOverlap" -> {
                    b.append(", \"block\": ").append(Calls.encode('S', q.block))
                        .append(", \"z\": ").append(mindustry.world.Build.checkNoUnitOverlap(block, q.x, q.y));
                }
                case "validBreak" -> {
                    b.append(", \"team\": ").append(q.team)
                        .append(", \"z\": ").append(mindustry.world.Build.validBreak(team, q.x, q.y));
                }
                case "contactsGround" -> {
                    b.append(", \"block\": ").append(Calls.encode('S', q.block))
                        .append(", \"z\": ").append(mindustry.world.Build.contactsGround(q.x, q.y, block));
                }
                case "contactsShallows" -> {
                    b.append(", \"block\": ").append(Calls.encode('S', q.block))
                        .append(", \"z\": ").append(mindustry.world.Build.contactsShallows(q.x, q.y, block));
                }
                case "getDarkness" -> {
                    b.append(", \"f\": ").append(ioFloat(world.getDarkness(q.x, q.y)));
                }
                default -> throw new IllegalStateException(q.fn);
            }
            queries.add(b.append("}").toString());
        }

        StringJoiner tiles = new StringJoiner(", ", "[", "]");
        for(BTile t : c.tiles){
            StringBuilder b = new StringBuilder("{\"x\": " + t.x + ", \"y\": " + t.y);
            if(t.floor != null) b.append(", \"floor\": ").append(Calls.encode('S', t.floor));
            if(t.overlay != null) b.append(", \"overlay\": ").append(Calls.encode('S', t.overlay));
            if(t.wall != null) b.append(", \"wall\": ").append(Calls.encode('S', t.wall));
            if(t.data != 0) b.append(", \"data\": ").append(t.data);
            if(t.noBuild) b.append(", \"noBuild\": true");
            if(t.buildTeam >= 0) b.append(", \"buildTeam\": ").append(t.buildTeam).append(", \"buildRot\": ").append(t.buildRot);
            tiles.add(b.append("}").toString());
        }
        StringJoiner rules = new StringJoiner(", ", "{", "}");
        for(var e : c.rules.entrySet()){
            rules.add(Calls.encode('S', e.getKey()) + ": " + e.getValue());
        }
        StringJoiner ban = new StringJoiner(", ", "[", "]");
        for(String s : c.ban) ban.add(Calls.encode('S', s));
        StringJoiner cores = new StringJoiner(", ", "[", "]");
        for(int[] coreAt : c.cores) cores.add("[" + coreAt[0] + ", " + coreAt[1] + ", " + coreAt[2] + "]");
        StringJoiner counts = new StringJoiner(", ", "[", "]");
        for(Object[] count : c.counts){
            counts.add("[" + count[0] + ", " + Calls.encode('S', (String)count[1]) + ", " + count[2] + "]");
        }
        StringJoiner limits = new StringJoiner(", ", "{", "}");
        for(var e : c.limits.entrySet()) limits.add(Calls.encode('S', e.getKey()) + ": " + e.getValue());

        StringBuilder b = new StringBuilder("{\"name\": " + Calls.encode('S', c.name)
            + ", \"w\": " + c.w + ", \"h\": " + c.h + ", \"floor\": " + Calls.encode('S', c.floor)
            + ", \"planet\": " + (c.planet == null ? "null" : Calls.encode('S', c.planet))
            + ", \"tiles\": " + tiles + ", \"rules\": " + rules + ", \"ban\": " + ban
            + ", \"cores\": " + cores + ", \"counts\": " + counts + ", \"limits\": " + limits);
        if(c.sectorRot != null){
            b.append(", \"sector\": {\"rot\": ").append(ioFloat(c.sectorRot))
                .append(", \"corners\": ").append(c.sectorCorners)
                .append(", \"preset\": ").append(c.sectorPreset).append("}");
        }
        return b.append(", \"queries\": ").append(queries).append("}").toString();
    }
}
