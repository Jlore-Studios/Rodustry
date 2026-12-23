// Rodustry: original file (GPL-3.0).
// The test vectors of Arc's 3D math (extensions/g3d): Mat3D, Quat, Ray, Frustum, Intersector3D, Icosphere, written to
// RODUSTRY_OUT/vectors/g3d.json for tests/core/arc/math/geom/G3d.spec.luau. Run it alone:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsMapsG3d.java
//
// Reflection finds every public method and constructor, overloads apart, and calls each with seeded arguments. A call
// is the receiver and the arguments as they were, the result, which argument the result is (Java returns this, or an
// out parameter, by reference), and the arguments that the call changed. A value is a type's letter and its numbers,
// floats as their bits.
package rodustry;

import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsMapsG3d{
    static final Rand rand = new Rand();
    static final StringJoiner calls = new StringJoiner(",\n", "[\n", "\n]");
    /** The float[]s' lengths and the like, which the call's method decides. */
    static String key;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);

        for(Class<?> c : new Class<?>[]{Quat.class, Mat3D.class, Ray.class, Frustum.class, Intersector3D.class}) all(c);
        StringJoiner spheres = new StringJoiner(",\n", "[\n", "\n]");
        for(int level = 0; level < 3; level++){
            MeshResult m = Icosphere.create(level);
            spheres.add("[" + floats(m.vertices.toArray()) + ", " + Arrays.toString(m.indices.toArray()) + "]");
        }
        MeshResult empty = new MeshResult();
        if(empty.vertices.size != 0 || empty.indices.size != 0) throw new IllegalStateException();
        StringJoiner constants = new StringJoiner(", ", "{", "}");
        for(Field f : Mat3D.class.getFields()){
            if(Modifier.isStatic(f.getModifiers())) constants.add("\"" + f.getName() + "\": " + f.getInt(null));
        }
        Files.write(dir.resolve("g3d.json"), ("{\"calls\": " + calls + ",\n\"spheres\": " + spheres + ",\n\"constants\": "
            + constants + "}\n").getBytes(StandardCharsets.UTF_8));
    }

    /** How many calls of each method: more where few of the arguments meet. */
    static int count(Class<?> c, Method m){
        if(m.getName().contains("RayBounds")) return 300;
        if(m.getName().equals("isIdentity")) return 90;
        if(c == Frustum.class) return m.getName().equals("update") ? 60 : 150;
        if(c == Intersector3D.class) return 60;
        if(c == Quat.class) return m.getParameterCount() == 0 ? 25 : 30;
        return m.getName().startsWith("setToRotation") || m.getName().startsWith("rotate") ? 14 : 9;
    }

    static void all(Class<?> c) throws Exception{
        Constructor<?>[] news = c == Intersector3D.class ? new Constructor<?>[0] : c.getConstructors(); // only statics
        Arrays.sort(news, Comparator.comparing(Constructor::toString));
        for(Constructor<?> n : news){
            rand.setSeed(n.toString().hashCode());
            for(int i = 0; i < (n.getParameterCount() == 0 ? 1 : 5); i++){
                key = c.getSimpleName() + ".new";
                Object[] args = arguments(n.getParameterTypes(), i);
                String[] before = encodeAll(args);
                Object result = n.newInstance(args);
                calls.add("[\"" + c.getSimpleName() + "\", \"new\", [" + String.join(", ", before) + "], " + encode(result) + ", -1, []]");
            }
        }
        Method[] methods = c.getDeclaredMethods();
        Arrays.sort(methods, Comparator.comparing(Method::toString));
        for(Method m : methods){
            if(!Modifier.isPublic(m.getModifiers()) || m.isSynthetic()) continue;
            boolean isStatic = Modifier.isStatic(m.getModifiers());
            rand.setSeed(m.toString().hashCode());
            Class<?>[] types = m.getParameterTypes();
            if(!isStatic){
                Class<?>[] with = new Class<?>[types.length + 1];
                with[0] = c;
                System.arraycopy(types, 0, with, 1, types.length);
                types = with;
            }
            for(int i = 0; i < count(c, m); i++){
                key = c.getSimpleName() + "." + m.getName();
                Object[] args = arguments(types, i);
                if(i % 3 == 0) aim(args, i / 3);
                if(m.getName().equals("equals")) args[1] = i == 0 ? args[0] : i % 7 == 1 ? value(c, 1, i) : i % 7 == 2 ? new Vec3() : i % 7 == 6 && c == Ray.class ? null : nearly(args[0], i % 7);
                String[] before = encodeAll(args);
                Object result = null;
                String out;
                try{
                    result = isStatic ? m.invoke(null, args) : m.invoke(args[0], Arrays.copyOfRange(args, 1, args.length));
                    out = m.getReturnType() == void.class ? "[\"void\"]" : encode(result);
                }catch(InvocationTargetException e){
                    out = "[\"error\"]";
                }
                int same = -1;
                for(int k = 0; k < args.length; k++) if(result != null && !(result instanceof Number) && !(result instanceof Boolean) && result == args[k]) same = k;
                String[] after = encodeAll(args);
                StringJoiner changed = new StringJoiner(", ", "[", "]");
                for(int k = 0; k < args.length; k++) if(!after[k].equals(before[k])) changed.add("[" + k + ", " + after[k] + "]");
                calls.add("[\"" + c.getSimpleName() + "\", \"" + m.getName() + "\", [" + String.join(", ", before) + "], "
                    + (same >= 0 ? "[\"same\"]" : out) + ", " + same + ", " + changed + "]");
            }
        }
    }

    // ---- arguments

    static Object[] arguments(Class<?>[] types, int n){
        Object[] args = new Object[types.length];
        for(int i = 0; i < types.length; i++) args[i] = value(types[i], i, n);
        // arrays that go together
        if(key.equals("Mat3D.avg") || key.equals("Quat.slerp")){
            if(types.length == 3 && types[2] == float[].class) args[2] = weights(Array.getLength(args[1]));
        }else if(key.equals("Mat3D.prj") && types.length == 5){
            args[2] = n % 3;
            args[3] = 1 + n % 3;
            args[4] = 3 + n % 2;
        }else if(key.equals("Intersector3D.intersectRayTriangles") && types.length == 5){
            int size = 3 + n % 3;
            float[] vertices = new float[size * 9];
            for(int i = 0; i < vertices.length; i++) vertices[i] = rand.range(4f);
            short[] indices = new short[3 * (1 + n % 4)];
            for(int i = 0; i < indices.length; i++) indices[i] = (short)rand.random(8);
            args[1] = vertices;
            args[2] = indices;
            args[3] = size;
            if(n % 4 == 0) args[4] = null;
        }else if(key.equals("Intersector3D.splitTriangle")){
            int attributes = 3 + n % 3;
            float[] triangle = new float[attributes * 3];
            for(int i = 0; i < triangle.length; i++) triangle[i] = n % 4 == 1 ? rand.random(-1, 1) : rand.range(3f);
            args[0] = triangle;
            args[1] = n % 4 == 1 ? new Plane(new Vec3(0f, 1f, 0f), rand.random(-1, 1)) : new Plane(new Vec3(rand.range(1f), rand.range(1f), rand.range(1f)), rand.range(1.5f));
            args[2] = new Intersector3D.SplitTriangle(attributes);
        }
        return args;
    }

    /**
     * Makes a call's answer hang on one corner or one side: a box or a sphere that only just reaches into the frustum past
     * the middle of one of its planes, and a ray at a point of one of a box's sides, from outside it.
     */
    static void aim(Object[] args, int n){
        if(key.startsWith("Frustum.contains") && args.length > 2 || key.equals("Frustum.containsBounds")){
            Frustum f = (Frustum)args[0];
            int[][] corners = {{0, 1, 2, 3}, {4, 5, 6, 7}, {0, 3, 4, 7}, {1, 2, 5, 6}, {2, 3, 6, 7}, {0, 1, 4, 5}};
            if(key.equals("Frustum.containsPoint")) return;
            int side = n % 6;
            Vec3 at = new Vec3(), normal = f.planes[side].normal;
            for(int corner : corners[side]) at.add(new Vec3(f.planePoints[corner]).scl(0.25f));
            // Just inside, or just outside.
            at.add(new Vec3(normal).scl(n % 5 == 3 ? -0.01f : 0.01f));
            if(key.contains("Sphere")){
                float radius = rand.random(1f, 3f);
                Vec3 center = at.sub(new Vec3(normal).scl(radius));
                if(args[1] instanceof Vec3) args[1] = center;
                else{
                    args[1] = center.x;
                    args[2] = center.y;
                    args[3] = center.z;
                }
                args[args.length - 1] = radius;
                return;
            }
            Vec3 half = new Vec3(rand.random(0.5f, 2f), rand.random(0.5f, 2f), rand.random(0.5f, 2f));
            Vec3 center = new Vec3(at.x - half.x * Math.signum(normal.x), at.y - half.y * Math.signum(normal.y), at.z - half.z * Math.signum(normal.z));
            if(args.length == 2) args[1] = new BoundingBox(new Vec3(center).sub(half), new Vec3(center).add(half));
            else if(args.length == 3){
                args[1] = center;
                args[2] = half.scl(2f);
            }else{
                float[] all = {center.x, center.y, center.z, half.x, half.y, half.z};
                for(int i = 0; i < 6; i++) args[i + 1] = all[i];
            }
        }else if(key.equals("Quat.isIdentity")){
            // one part away from an identity's, and by more or less than the tolerance
            float[] q = {0f, 0f, 0f, 1f};
            if(n % 5 < 4) q[n % 5] += args.length == 1 ? (n % 2 == 0 ? 0.1f : 0.0000001f) : 0.2f;
            args[0] = new Quat(q[0], q[1], q[2], q[3]);
            if(args.length > 1) args[1] = n % 2 == 0 ? 0.1f : 0.3f;
        }else if(key.startsWith("Intersector3D.intersectRayBounds")){
            Vec3 half = new Vec3(rand.random(0.5f, 2f), rand.random(0.5f, 2f), rand.random(0.5f, 2f)), center = new Vec3(rand.range(3f), rand.range(3f), rand.range(3f));
            int axis = n % 3;
            float way = n % 6 < 3 ? 1f : -1f;
            float[] on = {rand.range(1f), rand.range(1f), rand.range(1f)}, from = {rand.range(2f), rand.range(2f), rand.range(2f)};
            on[axis] = way;
            from[axis] = way * rand.random(2f, 4f);
            Vec3 target = new Vec3(on[0], on[1], on[2]).scl(half.x, half.y, half.z).add(center);
            Vec3 origin = new Vec3(from[0], from[1], from[2]).scl(half.x, half.y, half.z).add(center);
            args[0] = new Ray(origin, target.sub(origin));
            if(args[1] instanceof BoundingBox) args[1] = new BoundingBox(new Vec3(center).sub(half), new Vec3(center).add(half));
            else{
                args[1] = center;
                args[2] = half.scl(2f);
            }
        }
    }

    static float[] weights(int n){
        float[] w = new float[n];
        Arrays.fill(w, 1f / n);
        for(int i = 0; i + 1 < n; i += 2){
            float d = rand.random(0.5f / n);
            w[i] += d;
            w[i + 1] -= d;
        }
        return w;
    }

    /** Positions near the origin, a few whole or on an axis. */
    static Vec3 vec(float range){
        int kind = rand.random(9);
        if(kind == 0) return new Vec3(rand.random(-1, 1), rand.random(-1, 1), rand.random(-1, 1));
        if(kind == 1) return new Vec3(0f, 1f, 0f);
        return new Vec3(rand.range(range), rand.range(range), rand.range(range));
    }

    static Quat quat(){
        int kind = rand.random(9);
        if(kind == 0) return new Quat();
        if(kind == 1) return new Quat(rand.range(2f), rand.range(2f), rand.range(2f), rand.range(2f));
        // near a gimbal's poles
        if(kind == 2) return new Quat().setEulerAngles(rand.range(180f), rand.chance(0.5) ? 90f : -90f, rand.range(180f));
        if(kind == 3) return new Quat(0f, 0f, 0f, rand.chance(0.5) ? 0f : 1.5f);
        // past acos's range by a rounding
        if(kind == 4) return new Quat(rand.range(0.01f), 0f, 0f, rand.chance(0.5) ? 1.00001f : -1.00001f);
        return new Quat(new Vec3(rand.range(1f), rand.range(1f), rand.range(1f)).nor(), rand.range(360f));
    }

    static Mat3D mat(int n){
        switch(n % 7){
            case 0: return new Mat3D(new Vec3(rand.range(5f), rand.range(5f), rand.range(5f)), quat().nor(), new Vec3(rand.random(0.5f, 2f), rand.random(0.5f, 2f), rand.random(0.5f, 2f)));
            case 1: return new Mat3D().setToProjection(0.5f, 40f, 60f, 1.5f).mul(new Mat3D().setToLookAt(new Vec3(rand.range(5f), rand.range(5f), rand.range(5f)), new Vec3(), new Vec3(0f, 1f, 0f)));
            case 2: return new Mat3D();
            case 3: return new Mat3D(new Quat(new Vec3(rand.range(1f), rand.range(1f), rand.range(1f)), rand.range(360f)));
            case 4: return new Mat3D().setToOrtho(-3f, 4f, -2f, 5f, 0.1f, 20f);
            case 5: return new Mat3D().setToTranslationAndScaling(vec(5f), n % 2 == 0 ? new Vec3(1f, rand.random(2f), 0f) : new Vec3(1f, 1f, rand.random(2f)));
            default:
                float[] values = new float[16];
                for(int i = 0; i < 16; i++) values[i] = rand.range(3f);
                return new Mat3D(values);
        }
    }

    static Object value(Class<?> type, int index, int n){
        if(whole(n)){
            if(type == float.class) return (float)rand.random(index > 3 || key.contains("Sphere") && index == (key.startsWith("Frustum") ? 4 : 2) ? 0 : -3, 3);
            if(type == Vec3.class && !(key.startsWith("Intersector3D") && !key.contains("Fast") && index == lastIndex())){
                Vec3 v = wholeVec();
                // dimensions
                return index == 2 ? v.set(Math.abs(v.x), Math.abs(v.y), Math.abs(v.z)) : v;
            }
            if(type == Plane.class) return new Plane(rand.chance(0.5) ? new Vec3(0f, rand.chance(0.5) ? 1f : -1f, 0f) : new Vec3(1f, 0f, 0f), rand.random(-2, 2));
            // new Ray's direction is normalized, but for zero
            if(type == Ray.class) return new Ray(wholeVec(), rand.chance(0.5) ? new Vec3(0f, 0f, rand.random(-1, 1)).add(rand.random(-1, 1), 0f, 0f) : wholeVec());
            if(type == BoundingBox.class) return new BoundingBox(wholeVec(), wholeVec());
            if(type == Frustum.class){
                Frustum f = new Frustum();
                f.update(new Mat3D().setToOrtho(-2f, 2f, -1f, 1f, 1f, 3f).inv());
                return f;
            }
        }
        boolean meets = key.startsWith("Intersector3D") || key.startsWith("Frustum");
        if(type == float.class){
            if(key.startsWith("Frustum.contains")) return index > 3 || (index == 2 && key.contains("Sphere")) ? rand.random(4f) : rand.range(9f);
            if(key.equals("Intersector3D.intersectRaySphere")) return rand.random(4f);
            if(key.equals("Quat.slerp") || key.equals("Mat3D.lerp") || key.equals("Mat3D.avg")) return n == 0 ? 0f : n == 1 ? 1f : rand.random(1f);
            if(key.equals("Quat.isIdentity")) return rand.random(0.5f);
            int kind = rand.random(11);
            return kind == 0 || n == 3 ? 0f : kind == 1 ? 1f : kind < 5 ? rand.range(360f) : rand.range(3f);
        }
        if(type == int.class) return rand.random(5);
        if(type == boolean.class) return rand.chance(0.5);
        if(type == Vec3.class){
            // an out parameter that may be null
            if(key.startsWith("Intersector3D") && !key.contains("Fast") && index == lastIndex() && n % 4 == 0) return null;
            return vec(meets ? 4f : 5f);
        }
        if(type == Quat.class) return quat();
        if(type == Mat3D.class) return mat(rand.random(6) + (index == 0 ? n : 0));
        if(type == Plane.class) return new Plane(new Vec3(rand.range(1f), rand.range(1f), rand.random(1f)), n % 9 == 0 ? 0f : rand.range(3f));
        if(type == Ray.class){
            Vec3 from = vec(6f);
            // mostly toward the middle, and some along an axis
            Vec3 to = n % 5 == 0 ? new Vec3(n % 2, (n / 2) % 2, 1f) : new Vec3(rand.range(2f), rand.range(2f), rand.range(2f)).sub(from);
            return new Ray(from, to);
        }
        if(type == Frustum.class){
            Frustum f = new Frustum();
            if(key.equals("Frustum.update")) return f;
            f.update(new Mat3D().setToProjection(1f, 12f, 70f, 1.3f).mul(new Mat3D().setToLookAt(new Vec3(rand.range(4f), rand.range(4f), n % 4 == 0 ? 6f : -6f), vec(1f), new Vec3(0f, 1f, 0f))).inv());
            return f;
        }
        if(type == BoundingBox.class){
            Vec3 a = vec(4f);
            return new BoundingBox(a, a.cpy().add(rand.range(4f), rand.range(4f), rand.range(4f)));
        }
        if(type == Mat.class){
            Mat m = new Mat();
            for(int i = 0; i < 9; i++) m.val[i] = rand.range(2f);
            return n % 3 == 0 ? new Mat().setToRotation(rand.range(360f)) : m;
        }
        if(type == Affine2.class) return new Affine2().setToTrnRotScl(rand.range(5f), rand.range(5f), rand.range(180f), rand.random(0.5f, 2f), rand.random(0.5f, 2f));
        if(type == float[].class){
            if(key.equals("Intersector3D.intersectRayTriangles")){
                float[] v = new float[9 * (1 + n % 4)];
                for(int i = 0; i < v.length; i++) v[i] = rand.range(4f);
                return v;
            }
            if((key.equals("Mat3D.mulVec") || key.equals("Mat3D.prj") || key.equals("Mat3D.rot")) && index == 1){
                float[] v = new float[key.equals("Mat3D.prj") ? 14 : 3];
                for(int i = 0; i < v.length; i++) v[i] = rand.range(4f);
                return v;
            }
            if(key.equals("Mat3D.extract4x3Matrix")) return new float[12];
            return mat(rand.random(6) + n).val.clone();
        }
        if(type == Quat[].class){
            Quat[] q = new Quat[1 + n % 4];
            for(int i = 0; i < q.length; i++) q[i] = quat().nor();
            return q;
        }
        if(type == Mat3D[].class){
            Mat3D[] m = new Mat3D[1 + n % 3];
            for(int i = 0; i < m.length; i++) m[i] = mat(rand.random(1) * 3);
            return m;
        }
        if(type == Seq.class){
            Seq<Vec3> s = new Seq<>();
            for(int i = 0; i < 3 * (1 + n % 4); i++) s.add(new Vec3(rand.range(4f), rand.range(4f), rand.range(4f)));
            return s;
        }
        if(type == Object.class || type == short[].class || type == Intersector3D.SplitTriangle.class) return null; // the caller's
        throw new IllegalStateException(key + ": " + type);
    }

    /** Where Intersector3D's functions take their out parameter. */
    static int lastIndex(){
        switch(key.substring(key.indexOf('.') + 1)){
            case "intersectRayPlane": case "intersectRayBounds": return 2;
            case "intersectLinePlane": return 7;
            case "intersectRaySphere": case "intersectSegmentPlane": return 3;
            case "intersectRayTriangle": return 4;
            case "intersectRayTriangles": return 2;
            default: return -1;
        }
    }

    /** A copy that differs in one field, or for 3 in none. */
    static Object nearly(Object o, int field){
        if(o instanceof Ray r){
            Ray copy = r.cpy();
            if(field == 4) copy.origin.y += 1f;
            if(field == 5) copy.direction.z += 1f;
            return copy;
        }
        Quat q = ((Quat)o).cpy();
        if(field == 0) q.x += 1f;
        if(field == 4) q.y += 1f;
        if(field == 5) q.z += 1f;
        if(field == 6) q.w += 1f;
        return q;
    }

    /** Whether the call's geometry is of small whole numbers, which lie on planes, edges and axes. */
    static boolean whole(int n){
        return (key.startsWith("Intersector3D") || key.startsWith("Frustum.contains")) && n % 2 == 1;
    }

    static Vec3 wholeVec(){
        return new Vec3(rand.random(-2, 2), rand.random(-2, 2), rand.random(-2, 2));
    }

    // ---- values

    static String bits(float f){
        return Long.toString(Float.floatToIntBits(f) & 0xffffffffL);
    }

    static String floats(float... values){
        StringJoiner j = new StringJoiner(", ", "[", "]");
        for(float f : values) j.add(bits(f));
        return j.toString();
    }

    static String[] encodeAll(Object[] args) throws Exception{
        String[] out = new String[args.length];
        for(int i = 0; i < args.length; i++) out[i] = encode(args[i]);
        return out;
    }

    static float[] of(Vec3 v){
        return new float[]{v.x, v.y, v.z};
    }

    static String list(String type, Object[] values) throws Exception{
        return "[\"" + type + "\", [" + String.join(", ", encodeAll(values)) + "]]";
    }

    static String encode(Object v) throws Exception{
        if(v == null) return "[\"nil\"]";
        if(v instanceof Float f) return "[\"F\", " + bits(f) + "]";
        if(v instanceof Integer || v instanceof Boolean) return "[\"V\", " + v + "]";
        if(v instanceof String s) return "[\"V\", \"" + s.replace("\n", "\\n") + "\"]";
        if(v instanceof Vec3 a) return "[\"Vec3\", " + floats(of(a)) + "]";
        if(v instanceof Quat q) return "[\"Quat\", " + floats(q.x, q.y, q.z, q.w) + "]";
        if(v instanceof Mat3D m) return "[\"Mat3D\", " + floats(m.val) + "]";
        if(v instanceof Mat m) return "[\"Mat\", " + floats(m.val) + "]";
        if(v instanceof Affine2 a) return "[\"Affine2\", " + floats(a.m00, a.m01, a.m02, a.m10, a.m11, a.m12) + "]";
        if(v instanceof Plane p) return "[\"Plane\", " + floats(p.normal.x, p.normal.y, p.normal.z, p.d) + "]";
        if(v instanceof Ray r) return "[\"Ray\", " + floats(r.origin.x, r.origin.y, r.origin.z, r.direction.x, r.direction.y, r.direction.z) + "]";
        if(v instanceof BoundingBox b) return "[\"Box\", " + floats(b.min.x, b.min.y, b.min.z, b.max.x, b.max.y, b.max.z) + "]";
        if(v instanceof float[] a) return "[\"floats\", " + floats(a) + "]";
        if(v instanceof short[] a) return "[\"shorts\", " + Arrays.toString(a) + "]";
        if(v instanceof Quat[] a) return list("list", a);
        if(v instanceof Mat3D[] a) return list("list", a);
        if(v instanceof Seq<?> s) return list("Seq", s.toArray(Object.class));
        if(v instanceof Frustum f){
            StringJoiner j = new StringJoiner(", ", "[\"Frustum\", [", "]]");
            for(Plane p : f.planes) j.add(encode(p));
            // only update uses the corners
            if(!key.contains("contains")) for(Vec3 p : f.planePoints) j.add(encode(p));
            return j.toString();
        }
        if(v instanceof Intersector3D.SplitTriangle){
            StringJoiner j = new StringJoiner(", ", "[\"SplitTriangle\", {", "}]");
            for(Field f : Intersector3D.SplitTriangle.class.getDeclaredFields()){
                f.setAccessible(true);
                j.add("\"" + f.getName() + "\": " + encode(f.get(v)));
            }
            return j.toString();
        }
        throw new IllegalStateException(v.getClass().getName());
    }
}
