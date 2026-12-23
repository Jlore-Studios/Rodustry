// Rodustry: original file (GPL-3.0).
// The view lane's test vectors (docs/LANES.md): what upstream's drawing code draws, written to
// RODUSTRY_OUT/vectors/<name>.json. The Luau specs hold src/view and the drawing code of src/core to them.
//
// Nothing is rendered. Core.batch is a Recorder, a Batch that writes down every call that reaches it, and Core.atlas
// holds regions of textures that have a size and no image. A draw is written as an array:
//   ["r", region, x, y, originX, originY, width, height, rotation, color, mixcolor, z, blending]
//        and then u, v, u2, v2, unless the region is all of its texture: 0, 0, 1, 1
//   ["q", texture, z, blending, mixcolor, x1, y1, color1, u1, v1, ... x4, y4, color4, u4, v4]
// Floats are the shortest text that reads back to the same float, NaN and the infinities are strings, and colors are
// their packed ABGR bits, as an unsigned int.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.entities.abilities.*;
import mindustry.entities.effect.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.defense.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.blocks.units.UnitAssembler.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.lang.reflect.Field;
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
        save(dir, "inversekinematics", inverseKinematics());
        withContent(() -> {
            save(dir, "trail", trail());
            save(dir, "drawf", drawf());
            save(dir, "effects", effects());
            save(dir, "effectclasses", effectClasses());
            save(dir, "effectworld", effectWorld());
        });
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

    /** Whether to write four decimals, for the draws of the many effects, which are places to compare within a tolerance. */
    static boolean brief = false;

    static String f(float value){
        if(Float.isNaN(value) || Float.isInfinite(value)) return "\"" + value + "\"";
        if(brief) return new java.math.BigDecimal(value).setScale(4, java.math.RoundingMode.HALF_EVEN).stripTrailingZeros().toPlainString();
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
            + ", " + f(rot) + ", " + bits(color) + ", " + bits(mix) + ", " + f(z) + ", " + blend(blending)
            + (region.u == 0f && region.v == 0f && region.u2 == 1f && region.v2 == 1f ? "" : ", " + f(region.u) + ", " + f(region.v) + ", " + f(region.u2) + ", " + f(region.v2)) + "]";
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
            case 'D': return new Object[]{Block.class, rand.chance(0.5) ? Blocks.duo : Blocks.ripple};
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
        if(value instanceof Block v) return "[" + v.size + ", " + f(v.offset) + "]";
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
                lights();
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

    // Effects and what they draw with.

    /** Both ways to solve, some too far to reach. */
    static String inverseKinematics(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 60; i++){
            float a = rand.random(1f, 30f), b = rand.random(1f, 30f);
            Vec2 end = new Vec2(rand.random(-40f, 40f), rand.random(-40f, 40f)), result = new Vec2(), attractor = new Vec2(rand.random(-40f, 40f), rand.random(-40f, 40f));
            boolean side = i % 4 < 2;
            boolean solved = i % 2 == 0 ? InverseKinematics.solve(a, b, end, side, result) : InverseKinematics.solve(a, b, end, attractor, result);
            out.add("{\"a\": " + f(a) + ", \"b\": " + f(b) + ", \"end\": " + json('V', end) + ", \"side\": " + (i % 2 == 0 ? "" + side : json('V', attractor))
                + ", \"solved\": " + solved + ", \"result\": " + json('V', result) + "}");
        }
        return out + "\n";
    }

    /** Trails that move, shorten and draw, by a script of steps. */
    static String trail(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        float before = Time.delta;
        for(int i = 0; i < 16; i++){
            int length = rand.random(1, 9);
            Trail trail = new Trail(length);
            StringJoiner steps = new StringJoiner(",\n", "[", "]");
            float x = rand.random(-50f, 50f), y = rand.random(-50f, 50f);
            for(int s = 0; s < 14; s++){
                Time.delta = rand.random(0.2f, i % 2 == 0 ? 1.4f : 3.5f);
                float roll = rand.random(1f);
                String step;
                if(roll < 0.55f){
                    x += rand.random(-9f, 9f);
                    y += rand.random(-9f, 9f);
                    float w = rand.chance(0.1) ? 0f : rand.random(0.1f, 2f);
                    if(rand.chance(0.5)){
                        trail.update(x, y, w);
                        step = "\"update\", " + f(x) + ", " + f(y) + ", " + f(w);
                    }else{
                        trail.update(x, y);
                        step = "\"update\", " + f(x) + ", " + f(y);
                    }
                }else if(roll < 0.65f){
                    trail.shorten();
                    step = "\"shorten\"";
                }else if(roll < 0.7f){
                    trail = trail.copy();
                    step = "\"copy\"";
                }else if(roll < 0.72f){
                    trail.clear();
                    step = "\"clear\"";
                }else{
                    Color c = color();
                    float w = rand.random(0.5f, 4f);
                    Draw.z(0f);
                    trail.drawCap(c, w);
                    trail.draw(c, w);
                    step = "\"draw\", " + json('C', c) + ", " + f(w);
                }
                steps.add("{\"delta\": " + f(Time.delta) + ", \"step\": [" + step + "], \"size\": " + trail.size() + ", \"width\": " + f(trail.width()) + ", \"drawn\": " + take() + "}");
            }
            out.add("{\"length\": " + length + ", \"steps\": " + steps + "}");
        }
        Time.delta = before;
        return out + "\n";
    }

    interface Job{ void run() throws Exception; }

    /** Runs a job with the game's content made, headless as Mindustry's tests are, and then a renderer that only holds what drawing reads. */
    static void withContent(Job job) throws Exception{
        boolean[] done = {false};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-view").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    Vars.content.init();
                    VectorsView.setup();
                    renderer();
                    job.run();
                }catch(Throwable t){
                    t.printStackTrace();
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new RuntimeException(error[0]);
    }

    static Object unsafe(Class<?> type) throws Exception{
        Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        return ((sun.misc.Unsafe)field.get(null)).allocateInstance(type);
    }

    static Field field(Class<?> type, String name) throws Exception{
        Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        return field;
    }

    static void set(Object object, String name, Object value) throws Exception{
        // A final field too: these objects are made without their constructors.
        Field field = field(object.getClass(), name);
        field.set(object, value);
    }

    static LightRenderer lights;

    static void renderer() throws Exception{
        Renderer r = (Renderer)unsafe(Renderer.class);
        lights = (LightRenderer)unsafe(LightRenderer.class);
        set(lights, "vertices", new float[24]);
        set(lights, "lights", new Seq<Runnable>());
        Class<?> circle = Class.forName("mindustry.graphics.LightRenderer$CircleLight");
        set(lights, "circles", new Seq<>(circle));
        set(r, "lights", lights);
        r.drawLight = true;
        r.enableEffects = true;
        r.bubbles = new TextureRegion[16];
        for(int i = 0; i < 16; i++) r.bubbles[i] = Core.atlas.find((String)regions[i % 6][0]);
        Vars.renderer = r;
        Vars.state.rules.lighting = true;
        Vars.state.rules.ambientLight = new Color(0f, 0f, 0f, 0.5f);
        for(Object[] region : lightRegions){
            Core.atlas.addRegion((String)region[0], new Tex((String)region[0], (int)region[1], (int)region[2]), 0, 0, (int)region[1], (int)region[2]);
        }
    }

    /** What the content's drawing finds by name. */
    static final Object[][] lightRegions = {
        {"circle-shadow", 128, 128}, {"circle-end", 100, 199}, {"circle-mid", 1, 199}, {"hcircle", 100, 199}, {"square-shadow", 96, 96}, {"block-select", 16, 16}, {"casing", 8, 16},
    };

    /** Draws the lights added since the last call, as LightRenderer.draw does between its buffer's begin and end. */
    static void lights() throws Exception{
        if(lights == null) return;
        Seq<Runnable> added = (Seq<Runnable>)field(LightRenderer.class, "lights").get(lights);
        Seq<?> circles = (Seq<?>)field(LightRenderer.class, "circles").get(lights);
        Field index = field(LightRenderer.class, "circleIndex");
        if(added.isEmpty() && index.getInt(lights) == 0) return;
        float color = Draw.getColorPacked();
        Class<?> circle = Class.forName("mindustry.graphics.LightRenderer$CircleLight");
        for(Runnable run : added) run.run();
        for(int i = 0; i < index.getInt(lights); i++){
            Object c = circles.get(i);
            Draw.color(field(circle, "color").getFloat(c));
            float radius = field(circle, "radius").getFloat(c);
            Draw.rect(Core.atlas.find("circle-shadow"), field(circle, "x").getFloat(c), field(circle, "y").getFloat(c), radius * 2, radius * 2);
        }
        Draw.color(color);
        added.clear();
        index.setInt(lights, 0);
    }

    static String drawf() throws Exception{
        Cases c = new Cases();
        Class<?> d = Drawf.class;
        Time.time = 37.5f;
        c.call(d, "text", "", 2);
        c.call(d, "flame", "XXSARRU", 6);
        c.call(d, "flameFront", "XXSARR", 6);
        Vars.renderer.animateShields = true;
        c.call(d, "buildBeam", "XXXXR", 12);
        Vars.renderer.animateShields = false;
        c.call(d, "buildBeam", "buildBeamLines", "XXXXR", 6);
        c.call(d, "additive", "TCXX", 2);
        c.call(d, "additive", "TCXXA", 2);
        c.call(d, "additive", "TCXXAX", 2);
        c.call(d, "additive", "TCUXXAX", 2);
        c.call(d, "additive", "TCUXXRRX", 2);
        c.call(d, "additive", "TCUXXAXXX", 2);
        c.call(d, "limitLine", "VVRR", 3);
        c.call(d, "limitLine", "VVRRC", 5);
        c.call(d, "dashLineDst", "CXXXX", 3);
        c.call(d, "dashLine", "CXXXX", 3);
        c.call(d, "dashLine", "CXXXXN", 3);
        c.call(d, "line", "CXXXX", 3);
        c.call(d, "dashLineBasic", "XXXX", 3);
        c.call(d, "dashSquare", "CXXR", 2);
        c.call(d, "dashRect", "CB", 2);
        c.call(d, "dashRect", "CXXRR", 2);
        c.call(d, "dashSquareBasic", "XXR", 2);
        c.call(d, "dashRectBasic", "XXRR", 2);
        c.call(d, "target", "XXRC", 2);
        c.call(d, "target", "XXRUC", 3);
        c.call(d, "light", "XXRCU", 3);
        c.call(d, "light", "VRCU", 2);
        c.call(d, "light", "XXTCU", 3);
        c.call(d, "light", "XXTACU", 3);
        c.call(d, "light", "XXXX", 3);
        c.call(d, "light", "XXXXRCU", 4);
        c.call(d, "selected", "NNDC", 4);
        c.call(d, "shadow", "XXR", 2);
        c.call(d, "squareShadow", "XXRU", 3);
        c.call(d, "shadow", "XXRU", 3);
        c.call(d, "shadow", "TXXA", 3);
        c.call(d, "shadow", "TXX", 2);
        c.call(d, "shadow", "TXXRRA", 3);
        c.call(d, "liquid", "TXXOCA", 6);
        c.call(d, "liquid", "TXXOC", 6);
        c.call(d, "dashCircle", "XXRC", 2);
        c.call(d, "circles", "XXR", 2);
        c.call(d, "circles", "XXRC", 2);
        c.call(d, "select", "XXRC", 2);
        c.call(d, "square", "XXRAC", 3);
        c.call(d, "square", "XXRACC", 3);
        c.call(d, "square", "XXRACCR", 3);
        c.call(d, "square", "XXRA", 2);
        c.call(d, "square", "XXRC", 2);
        c.call(d, "square", "XXR", 2);
        c.call(d, "cross", "XXRC", 3);
        c.call(d, "poly", "XXSRAC", 3);
        c.call(d, "fillPoly", "XXSRAC", 3);
        c.call(d, "fillPoly", "XXSRACCR", 3);
        c.call(d, "arrow", "XXXXRR", 2);
        c.call(d, "arrow", "XXXXRRC", 3);
        c.call(d, "laser", "TTXXXX", 3);
        c.call(d, "laser", "TTTXXXX", 3);
        c.call(d, "laser", "TTXXXXU", 3);
        c.call(d, "laser", "TTTXXXXU", 3);
        c.call(d, "laser", "TTTXXXXUZ", 4);
        Lod.alpha1 = 0.4f;
        Lod.alpha2 = 0f;
        c.call(d, "laser", "laserFar", "TTTXXXXUZZ", 9);
        Lod.alpha1 = Lod.alpha2 = 1f;
        c.call(d, "tri", "XXRRA", 8);
        c.call(d, "spinSprite", "TXXA", 6);
        return "{\"cases\": " + c.out + "}\n";
    }

    /** A payload that draws a plain square where it is. */
    static Payload payload(){
        float[] at = new float[3];
        return (Payload)Proxy.newProxyInstance(VectorsView.class.getClassLoader(), new Class<?>[]{Payload.class}, (proxy, method, args) -> {
            if(method.getName().equals("set")){
                for(int i = 0; i < 3; i++) at[i] = (float)args[i];
            }else if(method.getName().equals("draw")){
                Draw.rect("plain", at[0], at[1], at[2]);
            }
            return null;
        });
    }

    static final String[] kinds = {"none", "position", "block", "trail", "unitType", "unit", "blockUnit", "list", "yeet", "region", "item", "float", "projector", "shield", "leg", "line", "lines", "rect", "driver"};

    /** The data an effect is given, by kind: a fresh one each time. tests/core/content/Fx.spec.luau makes the same. */
    static Object data(String kind) throws Exception{
        switch(kind){
            case "none": return null;
            case "position": return new Vec2(41f, -17f);
            case "block": return Blocks.ripple;
            case "trail":{
                Trail trail = new Trail(6);
                Time.delta = 1.25f;
                for(int i = 0; i < 9; i++) trail.update(i * 3f, i * i * 0.5f, 1f + i * 0.1f);
                return trail;
            }
            case "unitType": return UnitTypes.dagger;
            case "unit":
            case "blockUnit":{
                Unit unit = kind.equals("unit") ? UnitTypes.dagger.create(Team.sharded) : UnitTypes.block.create(Team.sharded);
                if(kind.equals("blockUnit")){
                    Building build = Blocks.ripple.newBuilding();
                    build.block = Blocks.ripple;
                    ((BlockUnitc)unit).tile(build);
                }
                unit.set(-6f, 9f);
                unit.rotation = 72f;
                unit.hitSize = 13f;
                ShieldArcAbility ab = new ShieldArcAbility();
                ab.radius = 31f;
                ab.width = 5f;
                ab.angle = 85f;
                ab.angleOffset = 12f;
                ab.x = 2f;
                ab.y = -3f;
                unit.abilities = new Ability[]{ab};
                return unit;
            }
            case "list": return Seq.with(new Vec2(1f, 2f), new Vec2(9f, -4f), new Vec2(20f, 11f));
            case "yeet": return new YeetData(new Vec2(33f, 21f), Blocks.ripple);
            case "region": return Core.atlas.find("wide");
            case "item": return Items.copper;
            case "float": return 33f;
            case "projector":{
                ForceProjector f = (ForceProjector)Blocks.forceProjector;
                f.sides = 5;
                f.shieldRotation = 21f;
                return f;
            }
            case "shield":{
                ForceFieldAbility a = new ForceFieldAbility(1f, 1f, 1f, 1f);
                a.sides = 8;
                a.rotation = 17f;
                return a;
            }
            case "leg": return new LegDestroyData(new Vec2(3f, 4f), new Vec2(15f, -9f), Core.atlas.find("wide"));
            case "line": return new Vec2[]{new Vec2(1f, 2f), new Vec2(9f, -4f)};
            case "lines": return new Vec2[]{new Vec2(1f, 2f), new Vec2(9f, -4f), new Vec2(20f, 11f)};
            case "rect": return new Rect(3f, 4f, 20f, 11f);
            case "driver": return new PayloadMassDriver.PayloadMassDriverData(3f, 4f, 60f, -22f, payload());
        }
        throw new IllegalArgumentException(kind);
    }

    static final float[][] moments = {{0.05f, 2f}, {0.4f, 21.5f}, {0.85f, -140f}};

    /** One render, or null where Java's throws: an effect whose data is of another class, or an icon. */
    static String render(Effect effect, String kind, int moment) throws Exception{
        float life = effect.lifetime * moments[moment][0], rotation = moments[moment][1];
        int id = effect.id * 3 + moment;
        Color color = new Color(0.25f + 0.25f * moment, 0.75f, 0.3f, 1f - 0.2f * moment);
        Object data = data(kind);
        Time.delta = 1.25f;
        Time.time = 37.5f;
        take();
        float lifetime;
        brief = true;
        try{
            lifetime = effect.render(id, color, life, effect.lifetime, rotation, 3f, 5f, data);
        }catch(NullPointerException | ClassCastException e){
            take();
            return null;
        }finally{
            brief = false;
        }
        String drawn = take();
        brief = true;
        lights();
        String lit = take();
        brief = false;
        return "\"id\": " + id + ", \"color\": " + json('C', color) + ", \"life\": " + f(life) + ", \"rotation\": " + f(rotation) + ", \"lifetime\": " + f(lifetime)
            + ",\n\"drawn\": " + drawn + ",\n\"lights\": " + lit;
    }

    /** Every content effect at three moments: with no data, and with each kind of data that changes what it draws. */
    static String effects() throws Exception{
        Time.time = 37.5f;
        Blocks.ripple.fullIcon = Core.atlas.find("plain");
        Blocks.duo.fullIcon = Core.atlas.find("wide");
        UnitTypes.dagger.fullIcon = Core.atlas.find("half");
        UnitTypes.block.fullIcon = Core.atlas.find("wide");
        Items.copper.fullIcon = Core.atlas.find("half");
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(Effect effect : Effect.all.copy()){
            StringJoiner cases = new StringJoiner(",\n", "[", "]");
            String[] plain = new String[moments.length];
            for(String kind : kinds){
                for(int m = 0; m < moments.length; m++){
                    String text = render(effect, kind, m);
                    if(kind.equals("none")) plain[m] = text;
                    else if(text == null || text.equals(plain[m])) continue;
                    cases.add("{\"data\": \"" + kind + "\", " + (text == null ? "\"throws\": true" : text) + "}");
                }
            }
            out.add("{\"id\": " + effect.id + ", \"cases\": " + cases + ",\n\"created\": " + created(effect) + "}");
        }
        return out + "\n";
    }

    /** What an effect's create adds to the world, at once and after its delay. */
    static String created(Effect effect) throws Exception{
        Groups.clear();
        Time.clear();
        Vars.headless = false;
        Vec2 parent = new Vec2(1f, 1f);
        effect.at(10f, 20f, 30f, new Color(0.5f, 0.25f, 0.75f, 1f), parent);
        String first = entities();
        Time.delta = 1000f;
        Time.update();
        Vars.headless = true;
        String then = entities();
        Groups.clear();
        return "[" + first + ", " + then + "]";
    }

    static String entities(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(EffectState s : Groups.effect){
            out.add("[" + s.effect.id + ", " + f(s.x) + ", " + f(s.y) + ", " + f(s.rotation) + ", " + bits(s.color.toFloatBits()) + ", " + f(s.lifetime) + ", " + f(s.effect.clip) + "]");
        }
        return out.toString();
    }

    /** Shakes as the renderer has them, and the dust the ground gives, over a 20 by 20 map of grass and sand in columns. */
    static String effectWorld() throws Exception{
        StringJoiner shakes = new StringJoiner(",\n", "[\n", "\n]"), dust = new StringJoiner(",\n", "[\n", "\n]");
        Vars.headless = false;
        for(int i = 0; i < 24; i++){
            Vars.renderer.shakeIntensity = Vars.renderer.shakeTime = 0f;
            float intensity = rand.random(0.5f, 8f), duration = rand.random(1f, 90f);
            Vec2 at = i < 4 ? new Vec2(13f + i * 0.4f, -7f) : new Vec2(rand.random(-400f, 400f), rand.random(-400f, 400f));
            Effect.shake(intensity, duration, at);
            shakes.add("[" + f(intensity) + ", " + f(duration) + ", " + f(at.x) + ", " + f(at.y) + ", " + f(Vars.renderer.shakeIntensity) + ", " + f(Vars.renderer.shakeTime) + "]");
        }
        // While it generates, the tiles tell no one of their changes.
        set(Vars.world, "generating", true);
        Vars.world.tiles = new Tiles(20, 20);
        for(int x = 0; x < 20; x++) for(int y = 0; y < 20; y++) Vars.world.tiles.set(x, y, new Tile(x, y, x % 2 == 0 ? Blocks.grass : Blocks.sand, Blocks.air, Blocks.air));
        set(Vars.world, "generating", false);
        Core.camera.position.set(80f, 80f);
        for(int i = 0; i < 18; i++){
            Groups.clear();
            Time.clear();
            Mathf.rand.setSeed(i);
            float x = rand.random(-20f, 180f), y = rand.random(-20f, 180f), a = rand.random(5f, 60f), density = i % 2 == 0 ? 1f : rand.random(0.3f, 2f);
            if(i % 3 == 0) Effect.floorDust(x, y, a);
            else if(i % 3 == 1) Effect.floorDustAngle(Fx.crawlDust, x, y, a);
            else Effect.shockwaveDust(x, y, a, density);
            Time.delta = 1000f;
            Time.update();
            dust.add("{\"args\": [" + f(x) + ", " + f(y) + ", " + f(a) + ", " + f(density) + "], \"made\": " + entities() + "}");
        }
        Groups.clear();
        Vars.headless = true;
        return "{\"shakes\": " + shakes + ",\n\"dust\": " + dust + "}\n";
    }

    static final String[] interpNames = {"linear", "reverse", "slope", "pow2In", "pow3Out", "smooth", "sineIn", "exp5Out"};

    /** The effect classes, with random fields: each instance's fields, and three renders. */
    static String effectClasses() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Class<?>[] types = {ParticleEffect.class, WaveEffect.class, TriangleEffect.class, ExplosionEffect.class, NoiseEffect.class};
        String[] skipped = {"id", "clip", "startDelay", "followParent", "rotWithParent", "layerDuration", "layer", "noisePath"};
        for(Class<?> type : types){
            for(int i = 0; i < 14; i++){
                Effect effect = (Effect)type.getConstructor().newInstance();
                StringJoiner fields = new StringJoiner(", ", "{", "}");
                for(Field field : type.getFields()){
                    String name = field.getName();
                    // Some are left as they were made.
                    if(Modifier.isStatic(field.getModifiers()) || Structs.contains(skipped, name) || rand.chance(0.3)) continue;
                    Class<?> t = field.getType();
                    String text;
                    if(t == float.class){
                        float value = name.contains("pacity") ? rand.random(0f, 1f) : name.endsWith("ChangeStart") ? rand.random(-3f, 30f) : name.equals("lifetime") ? rand.random(10f, 60f) : name.equals("noiseScl") ? rand.random(100f, 900f) : rand.random(name.contains("offset") || name.contains("wind") || name.contains("Mul") ? -5f : 0.1f, 12f);
                        field.setFloat(effect, value);
                        text = f(value);
                    }else if(t == int.class){
                        int value = rand.random(-1, 9);
                        field.setInt(effect, value);
                        text = "" + value;
                    }else if(t == boolean.class){
                        boolean value = rand.chance(0.5);
                        field.setBoolean(effect, value);
                        text = "" + value;
                    }else if(t == Color.class){
                        Color value = color();
                        field.set(effect, value);
                        text = json('C', value);
                    }else if(t == Interp.class){
                        String value = interpNames[rand.random(interpNames.length - 1)];
                        field.set(effect, Interp.class.getField(value).get(null));
                        text = "\"" + value + "\"";
                    }else if(t == String.class){
                        String value = (String)regions[rand.random(regions.length - 1)][0];
                        field.set(effect, value);
                        text = "\"" + value + "\"";
                    }else continue;
                    fields.add("\"" + name + "\": " + text);
                }
                if(effect instanceof NoiseEffect n) n.tex = new Tex("noise", 256, 256);
                effect.init();
                StringJoiner cases = new StringJoiner(",\n", "[", "]");
                for(int m = 0; m < moments.length; m++) cases.add("{" + render(effect, "none", m) + "}");
                out.add("{\"class\": \"" + type.getSimpleName() + "\", \"id\": " + effect.id + ", \"fields\": " + fields + ", \"clip\": " + f(effect.clip) + ", \"cases\": " + cases + "}");
            }
        }
        // A sequence, whose lifetime and clip come from its effects, and which draws one of them at a time.
        SeqEffect seq = new SeqEffect(Fx.explosion, Fx.pointHit, Fx.smeltsmoke);
        seq.init();
        StringJoiner cases = new StringJoiner(",\n", "[", "]");
        for(int m = 0; m < moments.length; m++) cases.add("{" + render(seq, "none", m) + "}");
        out.add("{\"class\": \"SeqEffect\", \"id\": " + seq.id + ", \"fields\": {}, \"clip\": " + f(seq.clip) + ", \"cases\": " + cases + "}");
        return out + "\n";
    }
}
