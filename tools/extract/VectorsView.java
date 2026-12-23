// Rodustry: original file (GPL-3.0).
// The view lane's test vectors (docs/LANES.md): what upstream's drawing code draws, written to
// RODUSTRY_OUT/vectors/<name>.json. The Luau specs hold src/view and the drawing code of src/core to them.
//
// Nothing is rendered. Core.batch is a Recorder, a Batch that writes down every call that reaches it, and Core.atlas
// holds regions of textures that have a size and no image. A draw is written as an array:
//   ["r", region, x, y, originX, originY, width, height, rotation, color, mixcolor, z, blending]
//   ["q", texture, z, blending, mixcolor, x1, y1, color1, u1, v1, ... x4, y4, color4, u4, v4]
// Floats are the shortest text that reads back to the same float, NaN and the infinities are strings, and colors are
// their packed ABGR bits, as an unsigned int.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsView{
    static final Rand rand = new Rand(7);

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        setup();
        save(dir, "g2d", g2d());
        save(dir, "drawlist", drawList());
        save(dir, "textureregion", textureRegion());
        save(dir, "camera", camera());
    }

    static void save(java.nio.file.Path dir, String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve(name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    /** A texture with a size and no image. */
    static final class Tex extends Texture{
        final String name;

        Tex(String name, int width, int height){
            this.name = name;
            this.width = width;
            this.height = height;
        }

        @Override
        public boolean isDisposed(){
            return false;
        }

        @Override
        public String toString(){
            return name;
        }
    }

    /** The regions the vectors draw: name, width and height. Each is a texture of its own, as the sprite manifest's are. */
    static final Object[][] regions = {
        {"error", 32, 32}, {"white", 1, 1}, {"circle", 201, 201}, {"plain", 32, 32}, {"wide", 64, 16}, {"half", 48, 40},
    };

    static void setup(){
        Core.batch = new Recorder();
        Core.camera = new Camera();
        Core.camera.position.set(13f, -7f);
        Core.camera.resize(320f, 180f);
        Core.atlas = new TextureAtlas();
        for(Object[] r : regions){
            Core.atlas.addRegion((String)r[0], new Tex((String)r[0], (int)r[1], (int)r[2]), 0, 0, (int)r[1], (int)r[2]);
        }
        Core.atlas.find("half").scale = 0.5f;
        Core.atlas.setErrorRegion("error");
    }

    // Writing.

    static String f(float value){
        if(Float.isNaN(value) || Float.isInfinite(value)) return "\"" + value + "\"";
        return Float.toString(value);
    }

    static String bits(float packed){
        return Integer.toUnsignedString(Float.floatToRawIntBits(packed));
    }

    static String blend(Blending b){
        return b == Blending.normal ? "\"normal\"" : b == Blending.additive ? "\"additive\"" : b == Blending.disabled ? "\"disabled\"" : "\"other\"";
    }

    static String name(TextureRegion region){
        return region instanceof TextureAtlas.AtlasRegion a ? a.name : region.texture == null ? "null" : region.texture.toString();
    }

    static String sprite(TextureRegion region, float x, float y, float ox, float oy, float w, float h, float rot, float color, float mix, float z, Blending blending){
        return "[\"r\", \"" + name(region) + "\", " + f(x) + ", " + f(y) + ", " + f(ox) + ", " + f(oy) + ", " + f(w) + ", " + f(h)
            + ", " + f(rot) + ", " + bits(color) + ", " + bits(mix) + ", " + f(z) + ", " + blend(blending) + "]";
    }

    static void quads(Seq<String> out, Texture texture, float[] v, int offset, int count, float z, Blending blending){
        for(int i = offset; i < offset + count; i += 24){
            StringBuilder s = new StringBuilder("[\"q\", \"" + texture + "\", " + f(z) + ", " + blend(blending) + ", " + bits(v[i + 5]));
            for(int c = i; c < i + 24; c += 6){
                s.append(", ").append(f(v[c])).append(", ").append(f(v[c + 1])).append(", ").append(bits(v[c + 2]))
                    .append(", ").append(f(v[c + 3])).append(", ").append(f(v[c + 4]));
            }
            out.add(s.append("]").toString());
        }
    }

    /** A batch that writes down what it is told to draw. */
    static final class Recorder extends Batch{
        final Seq<String> out = new Seq<>();

        @Override
        protected void draw(Texture texture, float[] vertices, int offset, int count){
            quads(out, texture, vertices, offset, count, z, blending);
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            out.add(sprite(region, x, y, originX, originY, width, height, rotation, colorPacked, mixColorPacked, z, blending));
        }

        @Override
        protected void flush(){
        }
    }

    /** What was drawn since the last take, as a JSON array. */
    static String take(){
        Seq<String> out = ((Recorder)Core.batch).out;
        String text = "[" + out.toString(", ") + "]";
        out.clear();
        return text;
    }

    // Random arguments, by letter. Each gives Java's type, its value and its JSON.

    static Object[] arg(char c){
        switch(c){
            case 'X': return new Object[]{float.class, rand.random(-100f, 100f)};
            case 'R': return new Object[]{float.class, rand.random(1f, 60f)}; // a radius or a size
            case 'A': return new Object[]{float.class, rand.chance(0.15) ? 0f : rand.random(-400f, 400f)}; // degrees
            case 'U': return new Object[]{float.class, rand.chance(0.1) ? 1f : rand.random(0f, 1f)};
            case 'O': return new Object[]{float.class, rand.random(-0.5f, 1.5f)}; // past both ends of 0 to 1
            case 'P': return new Object[]{float.class, color().toFloatBits(), 'P'};
            case 'I': return new Object[]{int.class, color().rgba()};
            case 'S': return new Object[]{int.class, rand.random(3, 14)};
            case 'N': return new Object[]{int.class, rand.random(1, 12)};
            case 'Z': return new Object[]{boolean.class, rand.chance(0.5)};
            case 'C': return new Object[]{Color.class, color()};
            case 'T': return new Object[]{TextureRegion.class, Core.atlas.find((String)regions[rand.random(regions.length - 1)][0])};
            case 'G': return new Object[]{String.class, regions[rand.random(regions.length - 1)][0]};
            case 'V': return new Object[]{Position.class, new Vec2(rand.random(-100f, 100f), rand.random(-100f, 100f))};
            case 'B': return new Object[]{Rect.class, new Rect(rand.random(-50f, 50f), rand.random(-50f, 50f), rand.random(1f, 60f), rand.random(1f, 60f))};
            case 'K': return new Object[]{Circle.class, new Circle(rand.random(-50f, 50f), rand.random(-50f, 50f), rand.random(1f, 60f))};
            case 'W':{ // Vec2[]
                Vec2[] all = new Vec2[rand.random(2, 6)];
                for(int i = 0; i < all.length; i++) all[i] = new Vec2(rand.random(-9f, 9f), rand.random(-9f, 9f));
                return new Object[]{Vec2[].class, all};
            }
            case 'Q':{ // FloatSeq of points
                FloatSeq seq = new FloatSeq();
                int points = rand.random(1, 8);
                float x = 0, y = 0;
                for(int i = 0; i < points; i++){
                    // Straight on now and then, for the straight joins.
                    if(i > 1 && rand.chance(0.2)){
                        float dx = seq.get(seq.size - 2) - seq.get(seq.size - 4), dy = seq.get(seq.size - 1) - seq.get(seq.size - 3);
                        x += dx;
                        y += dy;
                    }else{
                        x += rand.random(-30f, 30f);
                        y += rand.random(-30f, 30f);
                    }
                    seq.add(x, y);
                }
                return new Object[]{FloatSeq.class, seq};
            }
            case 'L': return new Object[]{Blending.class, new Blending[]{Blending.normal, Blending.additive, Blending.disabled}[rand.random(2)]};
        }
        throw new IllegalArgumentException("" + c);
    }

    static Color color(){
        return new Color(rand.random(1f), rand.random(1f), rand.random(1f), rand.chance(0.5) ? 1f : rand.random(1f));
    }

    static String json(char c, Object value){
        if(c == 'P') return bits((float)value);
        if(value instanceof Float v) return f(v);
        if(value instanceof Color v) return "[" + f(v.r) + ", " + f(v.g) + ", " + f(v.b) + ", " + f(v.a) + "]";
        if(value instanceof TextureRegion v) return "\"" + name(v) + "\"";
        if(value instanceof String v) return "\"" + v + "\"";
        if(value instanceof Vec2 v) return "[" + f(v.x) + ", " + f(v.y) + "]";
        if(value instanceof Rect v) return "[" + f(v.x) + ", " + f(v.y) + ", " + f(v.width) + ", " + f(v.height) + "]";
        if(value instanceof Circle v) return "[" + f(v.x) + ", " + f(v.y) + ", " + f(v.radius) + "]";
        if(value instanceof Blending v) return blend(v);
        if(value instanceof FloatSeq v){
            StringJoiner s = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < v.size; i++) s.add(f(v.get(i)));
            return s.toString();
        }
        if(value instanceof Vec2[] v){
            StringJoiner s = new StringJoiner(", ", "[", "]");
            for(Vec2 p : v) s.add(json('V', p));
            return s.toString();
        }
        return String.valueOf(value);
    }

    /** Drawing calls: the state each starts from, its arguments, what it drew, and the state it left. */
    static final class Cases{
        final StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");

        /** Calls owner's static javaName(types of sig) times times. fn is the port's name for it. */
        void call(Class<?> owner, String javaName, String fn, String sig, int times) throws Exception{
            for(int t = 0; t < times; t++){
                char[] letters = sig.toCharArray();
                Class<?>[] types = new Class<?>[letters.length];
                Object[] args = new Object[letters.length];
                StringJoiner a = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < letters.length; i++){
                    Object[] made = arg(letters[i]);
                    types[i] = (Class<?>)made[0];
                    args[i] = made[1];
                    a.add(json(letters[i], args[i]));
                }
                Draw.reset();
                Draw.blend();
                float stroke = rand.random(0.5f, 6f), z = rand.random(-5f, 150f), xscl = rand.chance(0.5) ? 1f : rand.random(-2f, 2f), yscl = rand.chance(0.5) ? 1f : rand.random(-2f, 2f);
                Color color = color(), mix = color();
                float alpha = rand.chance(0.5) ? 0f : rand.random(1f);
                Lines.stroke(stroke);
                Draw.color(color);
                Draw.mixcol(mix, alpha);
                Draw.z(z);
                Draw.scl(xscl, yscl);
                String state = "[" + f(stroke) + ", " + json('C', color) + ", " + json('C', mix) + ", " + f(alpha) + ", " + f(z) + ", " + f(xscl) + ", " + f(yscl) + "]";
                Method method = owner.getMethod(javaName, types);
                Object result = method.invoke(null, args);
                String returned = method.getReturnType() == void.class ? "" : ", \"returned\": " + json('F', result);
                out.add("{\"on\": \"" + owner.getSimpleName() + "\", \"fn\": \"" + fn + "\", \"sig\": \"" + sig + "\", \"state\": " + state
                    + ", \"args\": " + a + ", \"drawn\": " + take() + returned + ", \"after\": [" + f(Lines.getStroke()) + ", " + bits(Draw.getColorPacked())
                    + ", " + bits(Draw.getMixColorPacked()) + ", " + f(Draw.z()) + ", " + f(Draw.xscl) + ", " + f(Draw.yscl) + ", " + blend(Draw.getBlend()) + "]}");
            }
        }

        void call(Class<?> owner, String fn, String sig, int times) throws Exception{
            call(owner, fn, fn, sig, times);
        }
    }

    static String g2d() throws Exception{
        Cases c = new Cases();
        Class<?> d = Draw.class, fill = Fill.class, l = Lines.class;

        c.call(d, "color", "", 1);
        c.call(d, "color", "C", 6);
        c.call(d, "color", "CO", 6);
        c.call(d, "color", "color", "P", 4);
        c.call(d, "color", "colorInt", "I", 4);
        c.call(d, "color", "CCO", 6);
        c.call(d, "color", "CCCO", 10);
        c.call(d, "color", "UUU", 4);
        c.call(d, "color", "UUUO", 6);
        c.call(d, "colorl", "U", 4);
        c.call(d, "colorl", "UO", 4);
        c.call(d, "colorMul", "CO", 6);
        c.call(d, "mixcol", "", 1);
        c.call(d, "mixcol", "CO", 6);
        c.call(d, "mixcol", "CCO", 6);
        c.call(d, "mixcol", "P", 3);
        c.call(d, "tint", "C", 6);
        c.call(d, "tint", "CCO", 6);
        c.call(d, "alpha", "O", 12);
        c.call(d, "getColorAlpha", "", 6);
        c.call(d, "getColor", "", 4);
        c.call(d, "getMixColor", "", 4);
        c.call(d, "blend", "L", 5);
        c.call(d, "blend", "", 1);
        c.call(d, "z", "X", 3);
        c.call(d, "z", "", 2);
        c.call(d, "scl", "U", 2);
        c.call(d, "scl", "UU", 2);
        c.call(d, "scl", "", 2);
        c.call(d, "reset", "", 2);
        c.call(d, "rect", "", 2);
        c.call(d, "rect", "TXX", 6);
        c.call(d, "rect", "GXX", 3);
        c.call(d, "rect", "TXXA", 8);
        c.call(d, "rect", "GXXA", 3);
        c.call(d, "rect", "TXXRR", 4);
        c.call(d, "rect", "GXXRR", 3);
        c.call(d, "rect", "TXXRRA", 6);
        c.call(d, "rect", "GXXRRA", 3);
        c.call(d, "rect", "TXXRRXXA", 6);
        c.call(d, "rect", "GXXRRXXA", 3);
        c.call(d, "rect", "TVA", 4);
        c.call(d, "rect", "TVRR", 3);
        c.call(d, "rect", "TVRRA", 3);
        c.call(d, "quad", "TXXPXXPXXPXXP", 4);

        c.call(fill, "quad", "XXXXXXXX", 3);
        c.call(fill, "quad", "XXPXXPXXPXXP", 3);
        c.call(fill, "quad", "TXXXXXXXX", 3);
        c.call(fill, "quad", "TXXPXXPXXPXXP", 3);
        c.call(fill, "tri", "XXXXXX", 3);
        c.call(fill, "dropShadowRect", "XXRRRU", 4);
        c.call(fill, "dropShadow", "XXRRRU", 4);
        c.call(fill, "light", "XXSRCC", 4);
        c.call(fill, "light", "XXSRACC", 4);
        c.call(fill, "lightInner", "XXSRRACC", 4);
        c.call(fill, "poly", "XXSR", 14);
        c.call(fill, "poly", "XXSRA", 24);
        c.call(fill, "poly", "Q", 8);
        c.call(fill, "arc", "XXRU", 3);
        c.call(fill, "arc", "XXRUA", 3);
        c.call(fill, "arc", "XXRUAS", 6);
        c.call(fill, "circle", "XXR", 3);
        c.call(fill, "circle", "K", 2);
        c.call(fill, "rect", "B", 2);
        c.call(fill, "rect", "XXRR", 2);
        c.call(fill, "rect", "XXRRA", 3);
        c.call(fill, "crect", "XXRR", 2);
        c.call(fill, "rects", "XXRRX", 2);
        c.call(fill, "square", "XXR", 2);
        c.call(fill, "square", "XXRA", 3);

        c.call(l, "circleVertices", "R", 6);
        c.call(l, "lineAngle", "XXAR", 3);
        c.call(l, "lineAngle", "XXARZ", 4);
        c.call(l, "lineAngle", "XXARX", 3);
        c.call(l, "lineAngleCenter", "XXAR", 3);
        c.call(l, "lineAngleCenter", "XXARZ", 4);
        c.call(l, "line", "XXXX", 4);
        c.call(l, "line", "XXCXXC", 3);
        c.call(l, "line", "XXXXZ", 4);
        c.call(l, "line", "TXXXXZ", 4);
        c.call(l, "line", "TXXCXXCZ", 4);
        c.call(l, "line", "TXXPXXPZ", 4);
        c.call(l, "polyline", "QZ", 40);
        c.call(l, "dashLine", "XXXXN", 5);
        c.call(l, "circle", "XXR", 4);
        c.call(l, "ellipse", "XXRUUA", 3);
        c.call(l, "ellipse", "ellipseInt", "SXXRRA", 3);
        c.call(l, "dashCircle", "XXR", 6);
        c.call(l, "spikes", "XXRRNA", 3);
        c.call(l, "spikes", "XXRRN", 2);
        c.call(l, "quad", "XXXXXXXX", 4);
        c.call(l, "poly", "XXSRAA", 4);
        c.call(l, "poly", "XXSRA", 4);
        c.call(l, "poly", "XXSR", 4);
        c.call(l, "poly", "WXXR", 4);
        c.call(l, "curve", "XXXXXXXXN", 5);
        c.call(l, "arc", "XXRU", 2);
        c.call(l, "arc", "XXRUA", 2);
        c.call(l, "arc", "XXRUAS", 5);
        c.call(l, "square", "XXR", 2);
        c.call(l, "square", "XXRA", 3);
        c.call(l, "rect", "XXRR", 2);
        c.call(l, "rect", "XXRRX", 2);
        c.call(l, "rect", "XXRRXX", 2);
        c.call(l, "rect", "B", 2);
        c.call(l, "stroke", "R", 2);
        c.call(l, "stroke", "RC", 2);
        c.call(l, "getStroke", "", 2);
        Lines.useLegacyLine = true;
        c.call(l, "line", "legacyLine", "TXXPXXPZ", 6);
        Lines.useLegacyLine = false;
        Lines.setCirclePrecision(0.9f);
        c.call(l, "circleVertices", "preciseCircleVertices", "R", 4);
        Lines.setCirclePrecision(0.4f);
        return "{\"cases\": " + c.out + ",\n\"polylines\": " + polylines() + ",\n\"rectv\": " + rectv() + "}\n";
    }

    /** beginLine, linePoint and endLine with each way to end, flat ends included. */
    static String polylines(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 40; i++){
            boolean wrap = i % 2 == 0, flat = i % 4 >= 2;
            FloatSeq seq = (FloatSeq)arg('Q')[1];
            Draw.reset();
            Lines.stroke(3f);
            Lines.beginLine();
            for(int p = 0; p < seq.size; p += 2) Lines.linePoint(seq.get(p), seq.get(p + 1));
            Lines.endLine(wrap, flat);
            out.add("{\"points\": " + json('Q', seq) + ", \"wrap\": " + wrap + ", \"flat\": " + flat + ", \"drawn\": " + take() + "}");
        }
        return out.toString();
    }

    /** Draw.rectv, with a tweaker that moves each corner by a tenth of its place. */
    static String rectv(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 9; i++){
            float x = rand.random(-50f, 50f), y = rand.random(-50f, 50f), w = rand.random(5f, 50f), h = rand.random(5f, 50f);
            float ox = rand.random(-5f, 5f), oy = rand.random(-5f, 5f), rot = rand.random(-300f, 300f);
            TextureRegion region = Core.atlas.find("wide");
            Draw.reset();
            arc.func.Cons<Vec2> tweak = v -> v.set(v.x * 1.1f, v.y * 0.9f);
            if(i % 3 == 0) Draw.rectv(region, x, y, w, h, tweak);
            else if(i % 3 == 1) Draw.rectv(region, x, y, w, h, rot, tweak);
            else Draw.rectv(region, x, y, w, h, ox, oy, rot, tweak);
            out.add("{\"form\": " + i % 3 + ", \"args\": [" + f(x) + ", " + f(y) + ", " + f(w) + ", " + f(h) + ", " + f(ox) + ", " + f(oy) + ", " + f(rot) + "], \"drawn\": " + take() + "}");
        }
        return out.toString();
    }

    /** Upstream's own SpriteBatch, whose drawSuper, the step that reaches the mesh, writes down the vertices instead. */
    static final class Sorted extends SpriteBatch{
        final Seq<String> out = new Seq<>();
        final float[] corners = new float[24];

        Sorted(){
            super(0);
        }

        // Which layer a vertex came from is gone by now, so z is written as 0.
        @Override
        protected void drawSuper(Texture texture, float[] vertices, int offset, int count){
            quads(out, texture, vertices, offset, count, 0f, blending);
        }

        @Override
        protected void drawSuper(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            constructVertices(corners, 0, region, x, y, originX, originY, width, height, rotation);
            quads(out, region.texture, corners, 0, 24, 0f, blending);
        }
    }

    /** Scripts of draws, on random layers, with runnables among them, and the vertices they come out as. */
    static String drawList(){
        Batch before = Core.batch;
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 12; i++){
            Sorted batch = new Sorted();
            Core.batch = batch;
            Draw.reset();
            boolean sort = i % 4 != 3;
            Draw.sort(sort);
            String script = script(rand.random(10, 90), 0);
            Draw.flush();
            if(sort) Draw.sort(false);
            out.add("{\"sort\": " + sort + ", \"script\": " + script + ",\n\"drawn\": [" + batch.out.toString(", ") + "],\n\"after\": ["
                + bits(Draw.getColorPacked()) + ", " + bits(Draw.getMixColorPacked()) + ", " + blend(Draw.getBlend()) + "]}");
        }
        Core.batch = before;
        return out + "\n";
    }

    static String script(int length, int depth){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < length; i++){
            float roll = rand.random(1f);
            if(roll < 0.25f){
                float z = rand.random(-20, 40) / 2f;
                Draw.z(z);
                out.add("[\"z\", " + f(z) + "]");
            }else if(roll < 0.4f){
                Color c = color();
                Draw.color(c);
                out.add("[\"color\", " + json('C', c) + "]");
            }else if(roll < 0.45f){
                Color c = color();
                Draw.mixcol(c, c.a);
                out.add("[\"mixcol\", " + json('C', c) + "]");
            }else if(roll < 0.5f){
                Blending b = (Blending)arg('L')[1];
                Draw.blend(b);
                out.add("[\"blend\", " + blend(b) + "]");
            }else if(roll < 0.8f){
                TextureRegion r = (TextureRegion)arg('T')[1];
                float x = rand.random(-50f, 50f), y = rand.random(-50f, 50f), w = rand.random(-30f, 30f), h = rand.random(1f, 30f), rot = (float)arg('A')[1];
                Draw.rect(r, x, y, w, h, rot);
                out.add("[\"rect\", \"" + name(r) + "\", " + f(x) + ", " + f(y) + ", " + f(w) + ", " + f(h) + ", " + f(rot) + "]");
            }else if(roll < 0.9f || depth > 0){
                float x = rand.random(-50f, 50f), y = rand.random(-50f, 50f), x2 = rand.random(-50f, 50f), y2 = rand.random(-50f, 50f);
                Lines.line(x, y, x2, y2);
                out.add("[\"line\", " + f(x) + ", " + f(y) + ", " + f(x2) + ", " + f(y2) + "]");
            }else if(roll < 0.92f){
                Draw.flush();
                out.add("[\"flush\"]");
            }else{
                // What a runnable holds is made when it runs, so its script is made ahead by a throwaway run.
                float z = rand.random(-20, 40) / 2f;
                Batch real = Core.batch;
                float strokeBefore = Lines.getStroke(), zBefore = Draw.z();
                long seed0 = rand.seed0, seed1 = rand.seed1;
                Core.batch = new Recorder();
                int count = rand.random(1, 6);
                String inner = script(count, depth + 1);
                Core.batch = real;
                Lines.stroke(strokeBefore);
                Draw.z(z);
                Draw.draw(z, () -> {
                    long keep0 = rand.seed0, keep1 = rand.seed1;
                    rand.setState(seed0, seed1);
                    script(rand.random(1, 6), depth + 1);
                    rand.setState(keep0, keep1);
                });
                out.add("[\"draw\", " + f(z) + ", " + inner + "]");
            }
        }
        return out.toString();
    }

    static String region(TextureRegion r){
        return "[" + f(r.u) + ", " + f(r.v) + ", " + f(r.u2) + ", " + f(r.v2) + ", " + r.width + ", " + r.height + ", " + f(r.scale) + "]";
    }

    /** Random setters on random regions, and each one's state after. */
    static String textureRegion(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 60; i++){
            int tw = rand.random(1, 300), th = rand.random(1, 300);
            Tex texture = new Tex("t", tw, th);
            int x = rand.random(0, tw - 1), y = rand.random(0, th - 1), w = rand.random(1, tw - x), h = rand.random(1, th - y);
            if(i % 5 == 0) w = -w;
            if(i % 7 == 0) h = -h;
            TextureAtlas.AtlasRegion r = new TextureAtlas.AtlasRegion(texture, x, y, w, h);
            r.offsetX = rand.random(0, 5);
            r.offsetY = rand.random(0, 5);
            r.rotate = i % 11 == 0;
            StringJoiner steps = new StringJoiner(", ", "[", "]");
            String start = region(r) + ", \"offset\": [" + f(r.offsetX) + ", " + f(r.offsetY) + "]";
            for(int s = 0; s < 6; s++){
                int kind = rand.random(0, 13);
                float a = rand.random(0f, 1f), b = rand.random(0f, 1f), c = rand.random(0f, 1f), d = rand.random(0f, 1f);
                int ia = rand.random(0, tw), ib = rand.random(0, th);
                String step;
                switch(kind){
                    case 0 -> { r.setU(a); step = "\"setU\", " + f(a); }
                    case 1 -> { r.setV(a); step = "\"setV\", " + f(a); }
                    case 2 -> { r.setU2(a); step = "\"setU2\", " + f(a); }
                    case 3 -> { r.setV2(a); step = "\"setV2\", " + f(a); }
                    case 4 -> { r.setX(ia); step = "\"setX\", " + ia; }
                    case 5 -> { r.setY(ib); step = "\"setY\", " + ib; }
                    case 6 -> { r.setWidth(ia); step = "\"setWidth\", " + ia; }
                    case 7 -> { r.setHeight(ib); step = "\"setHeight\", " + ib; }
                    case 8 -> { r.setWidth(a * 40f); step = "\"setWidth\", " + f(a * 40f); }
                    case 9 -> { r.setHeight(b * 40f); step = "\"setHeight\", " + f(b * 40f); }
                    case 10 -> { r.flip(a < 0.5f, b < 0.5f); step = "\"flip\", " + (a < 0.5f) + ", " + (b < 0.5f); }
                    case 11 -> { r.scroll(a - 0.5f, b - 0.5f); step = "\"scroll\", " + f(a - 0.5f) + ", " + f(b - 0.5f); }
                    case 12 -> { r.set(a, b, c, d); step = "\"set\", " + f(a) + ", " + f(b) + ", " + f(c) + ", " + f(d); }
                    default -> { r.set(ia, ib, ib + 1, ia + 1); step = "\"setInt\", " + ia + ", " + ib + ", " + (ib + 1) + ", " + (ia + 1); }
                }
                steps.add("[" + step + ", " + region(r) + ", " + r.getX() + ", " + r.getY() + ", " + f(r.offsetX) + ", " + f(r.offsetY) + ", " + f(r.ratio()) + "]");
            }
            TextureRegion[][] tiles = new TextureRegion(texture).split(7, 9);
            StringJoiner split = new StringJoiner(", ", "[", "]");
            for(TextureRegion[] column : tiles) for(TextureRegion tile : column) split.add(region(tile));
            TextureRegion inner = new TextureRegion(new TextureRegion(texture, x, y, Math.abs(w), Math.abs(h)), 1, 2, 3, 4);
            out.add("{\"texture\": [" + tw + ", " + th + "], \"region\": [" + x + ", " + y + ", " + w + ", " + h + "], \"rotate\": " + r.rotate + ", \"start\": " + start + ", \"steps\": " + steps + ", \"split\": "
                + (tw * th < 5000 ? split.toString() : "null") + ", \"inner\": " + region(inner) + "}");
        }
        return out + "\n";
    }

    static String camera(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 20; i++){
            Camera cam = new Camera();
            float px = rand.random(-500f, 500f), py = rand.random(-500f, 500f), w = rand.random(10f, 900f), h = rand.random(10f, 900f);
            cam.position.set(px, py);
            cam.resize(w, h);
            float x = rand.random(-300f, 300f), y = rand.random(-300f, 300f);
            float vx = rand.random(0f, 50f), vy = rand.random(0f, 50f), vw = rand.random(100f, 1920f), vh = rand.random(100f, 1080f);
            Vec2 un = cam.unproject(new Vec2(x, y), vx, vy, vw, vh), pr = cam.project(new Vec2(x, y), vx, vy, vw, vh);
            Rect bounds = cam.bounds(new Rect());
            StringJoiner mat = new StringJoiner(", ", "[", "]"), inv = new StringJoiner(", ", "[", "]");
            for(float v : cam.mat.val) mat.add(f(v));
            for(float v : cam.inv.val) inv.add(f(v));
            out.add("{\"camera\": [" + f(px) + ", " + f(py) + ", " + f(w) + ", " + f(h) + "], \"point\": [" + f(x) + ", " + f(y) + "], \"viewport\": ["
                + f(vx) + ", " + f(vy) + ", " + f(vw) + ", " + f(vh) + "], \"unproject\": " + json('V', un) + ", \"project\": " + json('V', pr)
                + ", \"bounds\": " + json('B', bounds) + ", \"mat\": " + mat + ", \"inv\": " + inv + "}");
        }
        return out + "\n";
    }
}
