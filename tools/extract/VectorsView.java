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
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.abilities.*;
import mindustry.entities.effect.*;
import mindustry.entities.part.*;
import mindustry.entities.part.DrawPart.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.defense.*;
import mindustry.world.blocks.defense.turrets.*;
import mindustry.world.blocks.heat.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.blocks.units.UnitAssembler.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.draw.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.lang.reflect.Field;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsView{
    static Rand rand = new Rand(7);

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
        // From a seed of their own, so that what follows keeps its numbers.
        Rand shared = rand;
        rand = new Rand(11);
        save(dir, "atlas", atlas());
        save(dir, "ninepatch", ninePatch());
        save(dir, "animation", animation());
        save(dir, "scissorstack", scissorStack());
        rand = shared;
        withContent(() -> {
            save(dir, "trail", trail());
            save(dir, "drawf", drawf());
            save(dir, "effects", effects());
            save(dir, "effectclasses", effectClasses());
            save(dir, "effectworld", effectWorld());
            rand = new Rand(13);
            Mathf.rand.setSeed(5);
            save(dir, "drawerdraws", drawers());
            sprites();
            save(dir, "blockregions", blockRegions());
            save(dir, "blockdraws", blockDraws());
            save(dir, "blockmethods", blockMethods());
            rand = new Rand(37);
            worldFont = fnt("", false);
            mindustry.ui.Fonts.outline = font("outline", worldFont);
            rand = new Rand(19);
            save(dir, "buildingdraws", buildingDraws());
            rand = new Rand(23);
            save(dir, "worlddraws", worldDraws());
            rand = new Rand(17);
            save(dir, "environmentdraws", environmentDraws());
            rand = new Rand(29);
            save(dir, "pixmaps", pixmaps());
            save(dir, "pngs", pngs());
            save(dir, "packers", packers());
            save(dir, "icons", contentIcons());
            save(dir, "canvases", canvases());
            rand = new Rand(31);
            save(dir, "gamefonts", fonts());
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

    /** A layer is a float to match exactly, brief or not. */
    static String full(float value){
        boolean was = brief;
        brief = false;
        String text = f(value);
        brief = was;
        return text;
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
            + ", " + f(rot) + ", " + bits(color) + ", " + bits(mix) + ", " + full(z) + ", " + blend(blending)
            + (region.u == 0f && region.v == 0f && region.u2 == 1f && region.v2 == 1f ? "" : ", " + f(region.u) + ", " + f(region.v) + ", " + f(region.u2) + ", " + f(region.v2)) + "]";
    }

    static void quads(Seq<String> out, Texture texture, float[] v, int offset, int count, float z, Blending blending){
        // A colored floor's: a quad of a cached floor's, whose corners have no mix color.
        if(count == 20){
            float[] full = new float[24];
            for(int c = 0; c < 4; c++) System.arraycopy(v, offset + c * 5, full, c * 6, 5);
            v = full;
            offset = 0;
            count = 24;
        }
        for(int i = offset; i < offset + count; i += 24){
            StringBuilder s = new StringBuilder("[\"q\", \"" + texture + "\", " + full(z) + ", " + blend(blending) + ", " + bits(v[i + 5]));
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
        /** Which of them, from 0, were drawn with a shader. */
        final Seq<Integer> shaded = new Seq<>();

        @Override
        protected void draw(Texture texture, float[] vertices, int offset, int count){
            quads(out, texture, vertices, offset, count, z, blending);
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            if(customShader != null) shaded.add(out.size);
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
                String state = "[" + f(stroke) + ", " + json('C', color) + ", " + json('C', mix) + ", " + f(alpha) + ", " + full(z) + ", " + f(xscl) + ", " + f(yscl) + "]";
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
                out.add("[\"z\", " + full(z) + "]");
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
                out.add("[\"draw\", " + full(z) + ", " + inner + "]");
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

    // The atlas and what cuts it up.

    /** What Gl was last told, by a GL20 that does nothing else. */
    static int[] scissor;
    static boolean scissorTest;

    static GL20 gl(){
        return (GL20)java.lang.reflect.Proxy.newProxyInstance(VectorsView.class.getClassLoader(), new Class[]{GL20.class}, (proxy, method, args) -> {
            switch(method.getName()){
                case "glEnable" -> { if((int)args[0] == GL20.GL_SCISSOR_TEST) scissorTest = true; }
                case "glDisable" -> { if((int)args[0] == GL20.GL_SCISSOR_TEST) scissorTest = false; }
                case "glScissor" -> scissor = new int[]{(int)args[0], (int)args[1], (int)args[2], (int)args[3]};
            }
            Class<?> type = method.getReturnType();
            return type == int.class ? (Object)0 : type == boolean.class ? (Object)false : type == float.class ? (Object)0f : null;
        });
    }

    static String ints(int[] values){
        return values == null ? "null" : Arrays.toString(values);
    }

    static final Texture.TextureFilter[] filters = Texture.TextureFilter.values();
    static final Texture.TextureWrap[] wraps = Texture.TextureWrap.values();

    /** A pack file with random pages and regions, what TextureAtlasData reads from it, and the atlas that makes. */
    static String atlas() throws Exception{
        Core.gl = Core.gl20 = gl();
        java.io.ByteArrayOutputStream bytes = new java.io.ByteArrayOutputStream();
        java.io.DataOutputStream write = new java.io.DataOutputStream(bytes);
        write.write(new byte[]{'A', 'A', 'T', 'L', 'S', 0});
        for(int p = 0; p < 4; p++){
            write.write(1);
            write.writeUTF("page" + p + ".png");
            int size = 256 << p;
            write.writeShort(size);
            write.writeShort(size / 2);
            write.write(rand.random(filters.length - 1));
            write.write(rand.random(filters.length - 1));
            write.write(rand.random(wraps.length - 1));
            write.write(rand.random(wraps.length - 1));
            int count = 6 + p;
            write.writeInt(count);
            for(int i = 0; i < count; i++){
                // Page 1 holds a second of page 0's names, and only page 2 has the error region.
                write.writeUTF(p == 2 && i == 0 ? "error" : p == 1 && i == 1 ? "r0-2" : "r" + p + "-" + i);
                int w = rand.random(1, 90), h = rand.random(1, 90);
                write.writeShort(rand.random(0, size - w));
                write.writeShort(rand.random(0, size / 2 - h));
                write.writeShort(w);
                write.writeShort(h);
                for(int part = 0; part < 3; part++){
                    boolean has = part == 2 ? (i == 4) : rand.random(1) == 0;
                    write.writeBoolean(has);
                    if(has) for(int n = 0; n < 4; n++) write.writeShort(rand.random(0, part == 0 ? 120 : 20));
                }
            }
        }
        StringBuilder hex = new StringBuilder();
        for(byte b : bytes.toByteArray()) hex.append(String.format("%02x", b));
        java.io.File file = java.io.File.createTempFile("rodustry", ".aatls");
        java.nio.file.Files.write(file.toPath(), bytes.toByteArray());

        StringJoiner atlases = new StringJoiner(",\n", "[\n", "\n]");
        StringJoiner pages = new StringJoiner(", ", "[", "]"), patches = new StringJoiner(",\n", "[\n", "\n]");
        for(boolean flip : new boolean[]{false, true}){
            TextureAtlas.TextureAtlasData data = new TextureAtlas.TextureAtlasData(new Fi(file), new Fi("images"), flip);
            for(TextureAtlas.TextureAtlasData.AtlasPage page : data.getPages()){
                if(!flip) pages.add("[\"" + page.textureFile.name() + "\", " + page.width + ", " + page.height + ", " + page.useMipMaps + ", " + page.minFilter.ordinal() + ", "
                    + page.magFilter.ordinal() + ", " + page.uWrap.ordinal() + ", " + page.vWrap.ordinal() + "]");
                page.texture = new Tex(page.textureFile.name(), page.width, page.height);
            }
            TextureAtlas atlas = new TextureAtlas(data);
            StringJoiner regions = new StringJoiner(",\n", "[\n", "\n]");
            for(TextureAtlas.AtlasRegion r : atlas.getRegions()){
                regions.add("[\"" + r.name + "\", \"" + r.texture + "\", " + region(r) + ", " + f(r.offsetX) + ", " + f(r.offsetY) + ", " + r.packedWidth + ", " + r.packedHeight + ", "
                    + r.originalWidth + ", " + r.originalHeight + ", " + ints(r.splits) + ", " + ints(r.pads) + "]");
                if(!flip && r.splits != null){
                    // createPatch takes the first region of a name, so the second r0-2 may have none.
                    String patch;
                    try{
                        patch = patch(atlas.createPatch(r.name));
                    }catch(IllegalArgumentException e){
                        patch = "null";
                    }
                    patches.add("[\"" + r.name + "\", " + patch + "]");
                }
            }
            atlases.add("{\"flip\": " + flip + ", \"found\": \"" + atlas.find("r0-2").texture + "\", \"error\": \"" + atlas.find("nothing").name + "\", \"regions\": " + regions + "}");
        }
        file.delete();
        Core.gl = Core.gl20 = null;
        return "{\"file\": \"" + hex + "\",\n\"pages\": " + pages + ",\n\"atlases\": " + atlases + ",\n\"patches\": " + patches + "}\n";
    }

    /** A nine patch's sizes. */
    static String patch(NinePatch p){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(float v : new float[]{p.getLeftWidth(), p.getRightWidth(), p.getTopHeight(), p.getBottomHeight(), p.getMiddleWidth(), p.getMiddleHeight(), p.getTotalWidth(), p.getTotalHeight(),
            p.getPadLeft(), p.getPadRight(), p.getPadTop(), p.getPadBottom()}) out.add(f(v));
        return out.toString();
    }

    /** Random cuts, colors, paddings and scales, and what each draws. */
    static String ninePatch() throws Exception{
        Core.gl = Core.gl20 = gl();
        float z = Draw.z();
        Draw.z(0f);
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 48; i++){
            Tex texture = new Tex("t", rand.random(60, 300), rand.random(60, 300));
            int min = rand.random(1), mag = rand.random(1);
            texture.setFilter(filters[min], filters[mag]);
            int w = rand.random(20, 60), h = rand.random(20, 60), x = rand.random(0, texture.width - w), y = rand.random(0, texture.height - h);
            int left = rand.random(3) == 0 ? 0 : rand.random(0, w / 2), top = rand.random(3) == 0 ? 0 : rand.random(0, h / 2);
            int right = rand.random(3) == 0 ? w - left : rand.random(0, w / 2), bottom = rand.random(3) == 0 ? h - top : rand.random(0, h / 2);
            String kind = i % 8 == 0 ? "whole" : i % 8 == 1 ? "texture" : "cut";
            TextureRegion region = new TextureRegion(texture, x, y, w, h);
            Color tint = color(), draw = color();
            NinePatch patch = kind.equals("whole") ? new NinePatch(region, tint) : kind.equals("texture") ? new NinePatch(texture, left, right, top, bottom) : new NinePatch(region, left, right, top, bottom);
            if(!kind.equals("whole")) patch.setColor(tint);
            String first = patch(patch);
            float[] pads = {rand.random(0, 9), rand.random(0, 9), rand.random(0, 9), rand.random(0, 9)};
            boolean pad = rand.random(1) == 0;
            if(pad) patch.setPadding(pads[0], pads[1], pads[2], pads[3]);
            float sx = rand.random(0.5f, 3f), sy = rand.random(0.5f, 3f);
            NinePatch copy = i % 2 == 0 ? new NinePatch(patch) : new NinePatch(patch, draw);
            patch.scale(sx, sy);
            float[] a = new float[9];
            for(int n = 0; n < 9; n++) a[n] = rand.random(-80f, 200f);
            if(i % 3 == 0) a[8] = 0f;
            if(i % 6 == 0) a[6 + i / 12 % 2] = 1f;
            if(i % 12 == 0) a[6] = a[7] = 1f;
            take();
            Draw.color(draw);
            patch.draw(a[0], a[1], a[4], a[5]);
            String plain = take();
            patch.draw(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8]);
            String turned = take();
            copy.draw(a[0], a[1], a[4], a[5]);
            String copied = take();
            Draw.color();
            StringJoiner args = new StringJoiner(", ", "[", "]");
            for(float v : a) args.add(f(v));
            out.add("{\"kind\": \"" + kind + "\", \"texture\": [" + texture.width + ", " + texture.height + ", " + min + ", " + mag + "], \"region\": [" + x + ", " + y + ", " + w + ", " + h + "], \"cut\": ["
                + left + ", " + right + ", " + top + ", " + bottom + "], \"tint\": " + json('C', tint) + ", \"draw\": " + json('C', draw) + ", \"pads\": " + (pad ? Arrays.toString(pads) : "null")
                + ", \"scale\": [" + f(sx) + ", " + f(sy) + "], \"args\": " + args + ", \"first\": " + first + ", \"then\": " + patch(patch) + ", \"copy\": " + patch(copy)
                + ",\n\"plain\": " + plain + ",\n\"turned\": " + turned + ",\n\"copied\": " + copied + "}");
        }
        Draw.z(z);
        Core.gl = Core.gl20 = null;
        return out + "\n";
    }

    /** Every play mode through a run of times, with its frames named by their index. */
    static String animation(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(Animation.PlayMode mode : Animation.PlayMode.values()){
            for(int length : new int[]{1, 2, 5}){
                Integer[] frames = new Integer[length];
                for(int i = 0; i < length; i++) frames[i] = i;
                float duration = rand.random(0.02f, 0.7f);
                Animation<Integer> animation = new Animation<>(duration, frames);
                animation.setPlayMode(mode);
                Mathf.rand.setSeed(length);
                StringJoiner steps = new StringJoiner(", ", "[", "]");
                float time = 0f;
                for(int s = 0; s < 24; s++){
                    time = s % 6 == 5 ? time : rand.random(0f, 4f);
                    int looping = rand.random(2);
                    int frame = looping == 2 ? animation.getKeyFrame(time) : animation.getKeyFrame(time, looping == 1);
                    steps.add("[" + f(time) + ", " + looping + ", " + frame + ", " + animation.isAnimationFinished(time) + "]");
                }
                float total = animation.getAnimationDuration();
                animation.setFrameDuration(duration * 1.7f);
                out.add("{\"mode\": \"" + mode + "\", \"length\": " + length + ", \"frame\": " + f(duration) + ", \"total\": " + f(total) + ", \"then\": [" + f(animation.getFrameDuration()) + ", "
                    + f(animation.getAnimationDuration()) + "], \"steps\": " + steps + "}");
            }
        }
        return out + "\n";
    }

    /** Random pushes and pops, and what is clipped after each. */
    static String scissorStack(){
        Core.gl = Core.gl20 = gl();
        Graphics before = Core.graphics;
        Core.graphics = new arc.mock.MockGraphics(){
            @Override
            public int getWidth(){
                return 640;
            }

            @Override
            public int getHeight(){
                return 360;
            }

            @Override
            public int getBackBufferWidth(){
                return 640;
            }

            @Override
            public int getBackBufferHeight(){
                return 360;
            }
        };
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        int depth = 0;
        for(int i = 0; i < 160; i++){
            int kind = depth == 0 ? rand.random(1) : rand.random(3) == 0 ? 2 : rand.random(1);
            Rect r = new Rect(rand.random(-40f, 200f), rand.random(-40f, 150f), rand.random(-60f, 300f), rand.random(-60f, 300f));
            if(i % 9 == 0) r.width = rand.random(-0.6f, 1.6f);
            if(i % 11 == 0) r.height = rand.random(-0.6f, 1.6f);
            // Sizes around the least that clips.
            if(i % 5 == 0) r.width = rand.random(-1, 2);
            if(i % 4 == 1) r.height = rand.random(-1, 2);
            String rect = json('B', r), result;
            if(kind == 2){
                result = json('B', ScissorStack.pop());
                depth--;
            }else{
                boolean pushed = kind == 0 ? ScissorStack.push(r) : ScissorStack.pushWorld(r);
                if(pushed) depth++;
                result = String.valueOf(pushed);
            }
            out.add("[" + kind + ", " + rect + ", " + result + ", " + json('B', r) + ", " + (scissorTest ? ints(scissor) : "null") + ", " + json('B', ScissorStack.getViewport()) + "]");
        }
        while(depth-- > 0) ScissorStack.pop();
        StringJoiner views = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 12; i++){
            Rect area = new Rect(rand.random(-40f, 200f), rand.random(-40f, 150f), rand.random(1f, 300f), rand.random(1f, 300f)), scissor = new Rect();
            float vx = rand.random(0f, 90f), vy = rand.random(0f, 90f), vw = rand.random(90f, 900f), vh = rand.random(90f, 900f), dx = rand.random(-9f, 9f), dy = rand.random(-9f, 9f);
            ScissorStack.calculateScissors(Core.camera, vx, vy, vw, vh, new Mat().setToTranslation(dx, dy), area, scissor);
            views.add("[" + json('B', area) + ", [" + f(vx) + ", " + f(vy) + ", " + f(vw) + ", " + f(vh) + "], [" + f(dx) + ", " + f(dy) + "], " + json('B', scissor) + "]");
        }
        Core.graphics = before;
        Core.gl = Core.gl20 = null;
        return "{\"steps\": " + out + ",\n\"views\": " + views + "}\n";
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

    /** One render, or null where Java's throws: data of another class, an icon, or a fire removed at a rotation below 0. */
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
        }catch(NullPointerException | ClassCastException | ArrayIndexOutOfBoundsException e){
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
        Icon.warning = new arc.scene.style.TextureRegionDrawable(Core.atlas.find("plain"));
        Icon.cancel = new arc.scene.style.TextureRegionDrawable(Core.atlas.find("wide"));
        // A fire's, which the first fire drawn finds.
        for(int i = 0; i < Fire.regions.length; i++) Fire.regions[i] = Core.atlas.find((String)regions[i % 6][0]);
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
        Arrays.fill(Fire.regions, null);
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

    // The drawers and the parts, and the blocks that hold them.

    static final Class<?>[] drawerClasses = {
        DrawArcSmelt.class, DrawBlockParts.class, DrawBlurSpin.class, DrawBubbles.class, DrawCells.class, DrawCircles.class,
        DrawCrucibleFlame.class, DrawCultivator.class, DrawFade.class, DrawFlame.class, DrawFrames.class, DrawGlowRegion.class,
        DrawHeatInput.class, DrawHeatOutput.class, DrawHeatRegion.class, DrawLiquidRegion.class, DrawLiquidTile.class,
        DrawMultiWeave.class, DrawParticles.class, DrawPistons.class, DrawPlasma.class, DrawPower.class, DrawPulseShape.class,
        DrawRegion.class, DrawShape.class, DrawSideRegion.class, DrawSoftParticles.class, DrawSpikes.class,
        DrawWarmupRegion.class, DrawWeave.class,
    };
    static final Class<?>[] partClasses = {FlarePart.class, HaloPart.class, HoverPart.class, RegionPart.class, ShapePart.class, EffectSpawnerPart.class};

    static final String[] progressNames = {"reload", "smoothReload", "warmup", "charge", "recoil", "heat", "life", "time"};

    static float small(String name){
        return
            name.equals("recurrence") ? rand.random(0.8f, 2f) :
            name.toLowerCase().contains("scl") || name.contains("Life") || name.equals("lifetime") || name.equals("phase") ? rand.random(0.5f, 40f) :
            name.toLowerCase().contains("alpha") || name.contains("Margin") || name.contains("pulse") || name.contains("Pulse") || name.contains("pacity") || name.contains("Intensity") || name.contains("Chance") ? rand.random(0f, 1f) :
            name.contains("Thresh") ? rand.random(0.2f, 0.8f) :
            name.equals("layer") ? (rand.chance(0.5) ? -1f : rand.random(10f, 120f)) :
            name.endsWith("LayerOffset") || name.equals("layerOffset") ? rand.random(-0.01f, 0.01f) :
            name.toLowerCase().contains("rot") ? rand.random(-180f, 180f) :
            name.endsWith("To") ? (rand.chance(0.5) ? -1f : rand.random(1f, 12f)) :
            rand.random(name.length() < 3 || name.contains("move") || name.contains("origin") || name.contains("grow") || name.contains("Offset") ? -6f : 0.2f, 12f);
    }

    /** Sets most of an object's fields at random, and writes those it set. */
    static String fields(Object object, int depth) throws Exception{
        StringJoiner out = new StringJoiner(", ", "{", "}");
        String[] skipped = {"turretHeatLayer", "iconOverride", "suffix", "name", "effectIntervalState", "weaponIndex", "recoilIndex"};
        for(Field field : object.getClass().getFields()){
            String name = field.getName();
            Class<?> t = field.getType();
            boolean region = t == TextureRegion.class || t == TextureRegion[].class;
            if(Modifier.isStatic(field.getModifiers()) || Structs.contains(skipped, name) || (!region && rand.chance(0.35))) continue;
            field.setAccessible(true);
            Object value;
            String text;
            if(t == float.class){
                value = small(name);
                text = f((float)value);
            }else if(t == int.class){
                value = name.equals("sides") ? rand.random(3, 8) : name.equals("rotOffset") ? rand.random(0, 3) : rand.random(1, 5);
                // The regions of these are made with as many as they had.
                if(name.equals("frames") || name.equals("plasmas")) continue;
                text = "" + value;
            }else if(t == boolean.class){
                value = rand.chance(0.5);
                text = "" + value;
            }else if(t == Color.class){
                value = color();
                text = json('C', value);
            }else if(t == Interp.class){
                text = interpNames[rand.random(interpNames.length - 1)];
                value = Interp.class.getField(text).get(null);
                text = "{\"interp\": \"" + text + "\"}";
            }else if(t == PartProgress.class){
                text = progressNames[rand.random(progressNames.length - 1)];
                value = PartProgress.class.getField(text).get(null);
                text = "{\"progress\": \"" + text + "\"}";
            }else if(t == Blending.class){
                value = rand.chance(0.5) ? Blending.normal : Blending.additive;
                text = "{\"blending\": " + blend((Blending)value) + "}";
            }else if(t == TextureRegion.class){
                value = found();
                text = "{\"region\": \"" + name((TextureRegion)value) + "\"}";
            }else if(t == TextureRegion[].class){
                int length = object instanceof DrawFrames d ? d.frames : object instanceof DrawPlasma d ? d.plasmas : 2;
                TextureRegion[] made = new TextureRegion[length];
                StringJoiner names = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < length; i++) names.add("\"" + name(made[i] = found()) + "\"");
                value = made;
                text = "{\"regions\": " + names + "}";
            }else if(t == Liquid.class){
                value = rand.chance(0.5) ? Liquids.water : Liquids.ozone;
                text = "{\"liquid\": \"" + value + "\"}";
            }else if(t == Effect.class){
                value = Fx.smoke;
                text = "{\"effect\": \"smoke\"}";
            }else if(t == Seq.class && depth < 2){
                Seq<Object> made = new Seq<>();
                StringJoiner list = new StringJoiner(", ", "[", "]");
                int size = rand.random(0, 2);
                for(int i = 0; i < size; i++){
                    Class<?> type = name.equals("moves") ? PartMove.class : partClasses[rand.random(partClasses.length - 2)];
                    Object held = type.getConstructor().newInstance();
                    made.add(held);
                    list.add("{\"class\": \"" + type.getSimpleName() + "\", \"fields\": " + fields(held, depth + 1) + "}");
                }
                value = made;
                text = "{\"" + (name.equals("moves") ? "moves" : "parts") + "\": " + list + "}";
            }else continue;
            field.set(object, value);
            out.add("\"" + name + "\": " + text);
        }
        return out.toString();
    }

    /** One of the regions, and now and then the one that is drawn for a missing one. */
    static TextureRegion found(){
        return Core.atlas.find((String)regions[rand.random(regions.length - 1)][0]);
    }

    static Object get(Object object, String name) throws Exception{
        for(Class<?> c = object.getClass(); c != null; c = c.getSuperclass()){
            try{
                return field(c, name).get(object);
            }catch(NoSuchFieldException ignored){}
        }
        return null;
    }

    static String floats(float[] values){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(float v : values) out.add(f(v));
        return out.toString();
    }

    /** A building of a block, not in the world, whose own state is random, and what drawing reads of it. */
    static Building building(Block block, StringBuilder out) throws Exception{
        Building b = block.newBuilding();
        b.create(block, Team.sharded);
        b.tile = new Tile(rand.random(0, 200), rand.random(0, 200));
        b.x = rand.random(-40, 40) * 4f;
        b.y = rand.random(-40, 40) * 4f;
        b.rotation = block.rotate ? rand.random(0, 3) : 0;
        b.id = rand.random(1, 100000);
        for(Class<?> c = b.getClass(); c != Building.class && c != null; c = c.getSuperclass()){
            for(Field field : c.getDeclaredFields()){
                if(field.getType() != float.class || Modifier.isStatic(field.getModifiers())) continue;
                field.setAccessible(true);
                String name = field.getName().toLowerCase();
                field.setFloat(b, name.contains("total") || name.contains("time") ? rand.random(0f, 900f) : name.contains("rotation") ? rand.random(0f, 360f) : rand.random(0.05f, 1f));
            }
            if(c.getName().startsWith("mindustry.gen")) break;
        }
        if(get(b, "sideHeat") instanceof float[] heat) for(int i = 0; i < heat.length; i++) heat[i] = rand.chance(0.4) ? 0f : rand.random(0f, 20f);
        if(get(b, "curRecoils") instanceof float[] recoil) for(int i = 0; i < recoil.length; i++) recoil[i] = rand.random(0f, 1f);
        out.append("\"x\": ").append(f(b.x)).append(", \"y\": ").append(f(b.y)).append(", \"id\": ").append(b.id);
        out.append(", \"warmup\": ").append(f(b.warmup())).append(", \"progress\": ").append(f(b.progress())).append(", \"totalProgress\": ").append(f(b.totalProgress()));
        out.append(", \"drawrot\": ").append(f(b.drawrot())).append(", \"rotdeg\": ").append(f(b.rotdeg())).append(", \"pos\": ").append(b.pos());
        Object rotation = b instanceof Turret.TurretBuild t ? t.rotation : (Object)b.rotation;
        out.append(", \"rotation\": ").append(rotation instanceof Float v ? f(v) : "" + rotation);
        if(b.power != null){
            b.power.status = rand.random(0f, 1f);
            out.append(", \"status\": ").append(f(b.power.status));
        }
        if(b.liquids != null){
            StringJoiner held = new StringJoiner(", ", "{", "}");
            for(Liquid liquid : Vars.content.liquids()){
                if(!block.consumesLiquid(liquid) && !(liquid == Liquids.water || liquid == Liquids.ozone)) continue;
                float amount = rand.random(0f, block.liquidCapacity);
                b.liquids.add(liquid, amount);
                held.add("\"" + liquid + "\": " + f(b.liquids.get(liquid)));
            }
            out.append(", \"liquids\": ").append(held).append(", \"current\": \"").append(b.liquids.current()).append("\"");
        }
        if(b instanceof HeatBlock h) out.append(", \"HeatBlock\": true, \"heatFrac\": ").append(f(h.heatFrac())).append(", \"heat\": ").append(f(h.heat()));
        if(b instanceof HeatConsumer h) out.append(", \"HeatConsumer\": true, \"sideHeat\": ").append(floats(h.sideHeat())).append(", \"heatRequirement\": ").append(f(h.heatRequirement()));
        if(b instanceof mindustry.world.blocks.production.HeatCrafter.HeatCrafterBuild h) out.append(", \"HeatCrafterBuild\": true, \"heatField\": ").append(f(h.heat));
        if(b instanceof mindustry.world.blocks.production.Pump.PumpBuild p){
            p.liquidDrop = Liquids.water;
            out.append(", \"liquidDrop\": \"water\"");
        }
        if(b instanceof Turret.TurretBuild t){
            t.recoilOffset.set(rand.random(-3f, 3f), rand.random(-3f, 3f));
            if(t instanceof ItemTurret.ItemTurretBuild i && ((ItemTurret)block).ammoTypes.size > 0){
                Seq<Item> ammo = ((ItemTurret)block).ammoTypes.keys().toSeq();
                i.handleItem(null, ammo.get(rand.random(ammo.size - 1)));
            }
            out.append(", \"recoilOffset\": ").append(json('V', t.recoilOffset)).append(", \"heatField\": ").append(f(t.heat)).append(", \"curRecoil\": ").append(f(t.curRecoil));
            out.append(", \"charge\": ").append(f(t.charge)).append(", \"ammo\": ").append(t.getAmmoContent() == null ? "null" : "\"" + t.getAmmoContent().name + "\"");
            if(t.curRecoils != null) out.append(", \"curRecoils\": ").append(floats(t.curRecoils));
        }
        return b;
    }

    static String drawn(Job job) throws Exception{
        take();
        brief = true;
        try{
            job.run();
            return take();
        }finally{
            brief = false;
        }
    }

    /** What a drawer draws of a building, its lights and its plan. The clock and the random numbers are the case's. */
    static String drawerCase(DrawBlock drawer, Block block, int seed) throws Exception{
        StringBuilder out = new StringBuilder("{");
        // First, since some buildings' progress is the clock's.
        Time.time = rand.random(0f, 2000f);
        Time.globalTime = rand.random(0f, 2000f);
        Time.delta = rand.random(0.5f, 2f);
        Building b = building(block, out);
        out.append(", \"time\": ").append(f(Time.time)).append(", \"seed\": ").append(seed);
        Mathf.rand.setSeed(seed);
        Draw.z(30f);
        out.append(",\n\"drawn\": ").append(drawn(() -> drawer.draw(b)));
        out.append(", \"z\": ").append(f(Draw.z()));
        Draw.reset();
        out.append(",\n\"lights\": ").append(drawn(() -> {
            drawer.drawLight(b);
            lights();
        }));
        BuildPlan plan = new BuildPlan(rand.random(-9, 9), rand.random(-9, 9), block.rotate ? rand.random(0, 3) : 0, block);
        out.append(",\n\"plan\": [").append(plan.x).append(", ").append(plan.y).append(", ").append(plan.rotation).append(", ").append(drawn(() -> drawer.drawPlan(block, plan, null))).append("]");
        Draw.reset();
        return out.append("}").toString();
    }

    /** Every drawer and part with random fields. */
    static String drawers() throws Exception{
        float layer = Draw.z();
        Draw.reset();
        Draw.blend();
        Lod.l1 = Lod.l2 = true;
        Core.camera.position.set(0f, 0f);
        Core.camera.width = Core.camera.height = 1000f;
        Vars.renderer.fluidFrames = new TextureRegion[2][Liquid.animationFrames];
        for(int i = 0; i < 2; i++) for(int j = 0; j < Liquid.animationFrames; j++) Vars.renderer.fluidFrames[i][j] = Core.atlas.find((String)regions[3 + i][0]);
        // A crafter that has everything a drawer reads: heat, liquids and power.
        Block block = Blocks.atmosphericConcentrator;
        block.fullIcon = Core.atlas.find("wide");
        StringJoiner drawers = new StringJoiner(",\n", "[\n", "\n]"), parts = new StringJoiner(",\n", "[\n", "\n]"), params = new StringJoiner(",\n", "[\n", "\n]");
        for(Class<?> type : drawerClasses){
            for(int i = 0; i < 6; i++){
                DrawBlock drawer = (DrawBlock)type.getConstructor().newInstance();
                Block of = type == DrawHeatOutput.class ? Blocks.electricHeater : block;
                drawers.add("{\"class\": \"" + type.getSimpleName() + "\", \"block\": \"" + of.name + "\", \"fields\": " + fields(drawer, 0) + ",\n\"case\": " + drawerCase(drawer, of, i) + "}");
            }
        }
        for(Class<?> type : partClasses){
            for(int i = 0; i < 24; i++){
                DrawPart part = (DrawPart)type.getConstructor().newInstance();
                part.turretShading = rand.chance(0.5);
                String fields = fields(part, 0);
                PartParams p = new PartParams();
                float[] values = new float[9];
                for(int k = 0; k < 9; k++) values[k] = k < 6 ? rand.random(-0.2f, 1.2f) : k < 8 ? rand.random(-90f, 90f) : rand.random(0f, 360f);
                p.set(values[0], values[1], values[2], values[3], values[4], values[5], values[6], values[7], values[8]);
                p.life = rand.random(1f);
                p.sideOverride = rand.random(-1, 1);
                p.sideMultiplier = rand.chance(0.5) ? 1 : -1;
                Time.time = rand.random(0f, 2000f);
                Time.delta = rand.random(0.5f, 2f);
                Mathf.rand.setSeed(i);
                Groups.clear();
                Vars.headless = false;
                Draw.z(30f);
                String drawn = drawn(() -> {
                    part.draw(p);
                    if(part instanceof EffectSpawnerPart) for(int k = 0; k < 12; k++) part.draw(p);
                    lights();
                });
                Vars.headless = true;
                parts.add("{\"class\": \"" + type.getSimpleName() + "\", \"turretShading\": " + part.turretShading + ", \"fields\": " + fields + ", \"params\": " + floats(values) + ", \"life\": " + f(p.life)
                    + ", \"side\": [" + p.sideOverride + ", " + p.sideMultiplier + "], \"time\": " + f(Time.time) + ", \"delta\": " + f(Time.delta) + ", \"seed\": " + i + ",\n\"drawn\": " + drawn + ", \"z\": " + f(Draw.z()) + ", \"made\": " + entities() + "}");
                Groups.clear();
                Draw.reset();
                Draw.blend();
                Draw.scl();
            }
        }
        Draw.z(layer);
        return "{\"drawers\": " + drawers + ",\n\"parts\": " + parts + "}\n";
    }

    /** Core.atlas as the sprite manifest has it (data/upstream/sprites.json, which the port's atlas is made from too). */
    static void sprites() throws Exception{
        java.io.File folder = new java.io.File("").getAbsoluteFile();
        while(!new java.io.File(folder, "data/upstream/sprites.json").exists()) folder = folder.getParentFile();
        Core.atlas = new TextureAtlas();
        for(arc.util.serialization.JsonValue s : new arc.util.serialization.JsonReader().parse(new Fi(new java.io.File(folder, "data/upstream/sprites.json")))){
            String name = s.getString(0);
            int width = s.getInt(2), height = s.getInt(3);
            arc.util.serialization.JsonValue crop = s.size > 4 ? s.get(4) : null;
            Core.atlas.addRegion(name, new Tex(name, width, height), crop == null ? 0 : crop.getInt(0), crop == null ? 0 : crop.getInt(1), crop == null ? width : crop.getInt(2), crop == null ? height : crop.getInt(3));
        }
        Core.atlas.setErrorRegion("error");
        Vars.renderer.loadFluidFrames();
    }

    static String regionValue(Object value){
        if(value instanceof TextureRegion r) return "\"" + (r == Core.atlas.find("error") ? "error" : name(r)) + "\"";
        if(value instanceof Object[] list){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            // Each team has one: those at the end that are the same are written once, with how many there are in all.
            int end = list.length;
            while(end > 1 && list[end - 1] == list[end - 2]) end--;
            if(list.length - end < 4) end = list.length;
            for(int i = 0; i < end; i++) out.add(regionValue(list[i]));
            return end == list.length ? out.toString() : "{\"list\": " + out + ", \"length\": " + list.length + "}";
        }
        return "null";
    }

    /** The regions an object's fields hold, and those of the drawers and the parts it holds. */
    static String regionsOf(Object object) throws Exception{
        TreeMap<String, String> out = new TreeMap<>();
        for(Class<?> c = object.getClass(); c != null && c != Object.class; c = c.getSuperclass()){
            for(Field field : c.getDeclaredFields()){
                // Not an anonymous class' reference to what it was made in.
                if(Modifier.isStatic(field.getModifiers()) || field.isSynthetic()) continue;
                Class<?> t = field.getType();
                while(t.isArray()) t = t.getComponentType();
                boolean region = t == TextureRegion.class;
                boolean holds = DrawBlock.class.isAssignableFrom(t) || field.getName().equals("parts") || field.getName().equals("children");
                if(!region && !holds) continue;
                field.setAccessible(true);
                Object value = field.get(object);
                String name = out.containsKey(field.getName()) ? field.getName() + "@" + c.getSimpleName() : field.getName();
                if(value == null) continue;
                if(region){
                    out.put(name, regionValue(value));
                }else{
                    StringJoiner list = new StringJoiner(", ", "[", "]");
                    if(value instanceof DrawBlock d) list.add(regionsOf(d));
                    else if(value instanceof DrawBlock[] ds) for(DrawBlock d : ds) list.add(regionsOf(d));
                    else if(value instanceof Seq<?> seq) for(Object o : seq) list.add(regionsOf(o));
                    out.put(name, "{\"holds\": " + list + "}");
                }
            }
        }
        if(object instanceof DrawTurret d && d.ammoParts.size > 0){
            TreeMap<String, String> ammo = new TreeMap<>();
            for(var entry : d.ammoParts){
                StringJoiner list = new StringJoiner(", ", "[", "]");
                for(DrawPart part : entry.value) list.add(regionsOf(part));
                ammo.put(entry.key.name, list.toString());
            }
            StringJoiner text = new StringJoiner(", ", "{", "}");
            ammo.forEach((k, v) -> text.add("\"" + k + "\": " + v));
            out.put("ammoParts", "{\"ammo\": " + text + "}");
        }
        StringJoiner text = new StringJoiner(", ", "{", "}");
        out.forEach((k, v) -> text.add("\"" + k + "\": " + v));
        return text.toString();
    }

    /** Every block's regions after loadIcon and load, its icons, and what it has outlined. */
    static String blockRegions() throws Exception{
        float layer = Draw.z();
        Draw.reset();
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(Block block : Vars.content.blocks()){
            block.loadIcon();
            block.load();
            Seq<TextureRegion> outlined = new Seq<>();
            block.getRegionsToOutline(outlined);
            out.add("{\"name\": \"" + block.name + "\", \"icons\": " + regionValue(block.getGeneratedIcons()) + ", \"outlined\": " + regionValue(outlined.toArray(TextureRegion.class))
                + ",\n\"plan\": " + plan(block) + ", \"lightClipSize\": " + f(block.lightClipSize) + ", \"emitLight\": " + block.emitLight + ",\n\"regions\": " + regionsOf(block) + "}");
        }
        Draw.z(layer);
        return out + "\n";
    }

    /** What drawPlan draws of a plan, that can and that can't be built, or null where it needs a world. */
    static String plan(Block block) throws Exception{
        BuildPlan plan = new BuildPlan(rand.random(-9, 9), rand.random(-9, 9), rand.random(0, 3), block);
        plan.animScale = rand.random(0.2f, 1f);
        float scale = Draw.scl;
        Time.globalTime = 37.5f;
        String drawn;
        try{
            Draw.z(30f);
            drawn = drawn(() -> {
                block.drawPlan(plan, new Seq<BuildPlan>(), true);
                block.drawPlan(plan, new Seq<BuildPlan>(), false, 0.5f);
            });
        }catch(NullPointerException e){
            take();
            drawn = "null";
        }
        // A drawPlan that throws leaves the scale of the plan.
        Draw.reset();
        Draw.scl = scale;
        return "[" + plan.x + ", " + plan.y + ", " + plan.rotation + ", " + f(plan.animScale) + ", " + drawn + "]";
    }

    /** The blocks with a drawer, as they are, three buildings each. */
    static String blockDraws() throws Exception{
        float layer = Draw.z();
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(Block block : Vars.content.blocks()){
            if(!(get(block, "drawer") instanceof DrawBlock drawer)) continue;
            StringJoiner cases = new StringJoiner(",\n", "[", "]");
            for(int i = 0; i < 3; i++) cases.add(drawerCase(drawer, block, i));
            out.add("{\"name\": \"" + block.name + "\", \"cases\": " + cases + "}");
        }
        Draw.z(layer);
        return out + "\n";
    }

    /** Block's own drawing methods, which a block without a building, a drawer or a class of its own has. */
    static String blockMethods() throws Exception{
        float layer = Draw.z();
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        String[] names = {"duo", "router", "container", "silicon-smelter"};
        Block block = new Block("vectors-block");
        block.fullIcon = Core.atlas.find("router");
        for(int i = 0; i < 16; i++){
            block.size = rand.random(1, 4);
            block.offset = ((block.size + 1) % 2) * Vars.tilesize / 2f;
            block.region = Core.atlas.find(names[rand.random(3)]);
            block.variants = i % 2 * 3;
            block.variantRegions = new TextureRegion[]{Core.atlas.find(names[1]), Core.atlas.find(names[2]), Core.atlas.find(names[3])};
            block.lightRadius = rand.random(5f, 80f);
            block.lightColor = color();
            block.rotate = rand.chance(0.5);
            block.rotateDraw = rand.chance(0.5);
            Tile tile = new Tile(rand.random(0, 99), rand.random(0, 99));
            tile.setBlock(block);
            tile.build = null;
            float x = rand.random(-50f, 50f), y = rand.random(-50f, 50f), alpha = rand.random(0.1f, 1f);
            int rotation = rand.random(-5, 5);
            BuildPlan plan = new BuildPlan(rand.random(-9, 9), rand.random(-9, 9), rand.random(0, 3), block);
            plan.animScale = rand.random(0.2f, 1f);
            Item item = rand.chance(0.5) ? Items.copper : Items.titanium;
            Time.globalTime = 37.5f;
            Draw.z(30f);
            StringJoiner drawn = new StringJoiner(",\n", "{", "}");
            drawn.add("\"drawBase\": " + drawn(() -> block.drawBase(tile)));
            drawn.add("\"drawBaseCached\": " + drawn(() -> block.drawBaseCached(tile)));
            drawn.add("\"drawEnvironmentLight\": " + drawn(() -> {
                block.drawEnvironmentLight(tile);
                lights();
            }));
            drawn.add("\"drawPlace\": " + drawn(() -> block.drawPlace(3, 4, rotation, true)));
            drawn.add("\"drawSideRegion\": " + drawn(() -> block.drawSideRegion(block.region, x, y, rotation)));
            drawn.add("\"drawOtherPlayerPlan\": " + drawn(() -> block.drawOtherPlayerPlan(plan, new Seq<BuildPlan>(), alpha)));
            drawn.add("\"drawPlanConfigCenter\": " + drawn(() -> {
                block.drawPlanConfigCenter(plan, item, "unloader-center");
                block.drawPlanConfigCenter(plan, Liquids.water, "unloader-center", true);
                block.drawPlanConfigCenter(plan, null, "unloader-center", true);
                block.drawPlanConfigCenter(plan, null, "unloader-center");
                block.drawPlanConfigCenter(plan, Blocks.duo, "unloader-center", true);
            }));
            Draw.reset();
            out.add("{\"size\": " + block.size + ", \"region\": \"" + name(block.region) + "\", \"variants\": " + block.variants + ", \"lightRadius\": " + f(block.lightRadius) + ", \"lightColor\": " + json('C', block.lightColor)
                + ", \"rotate\": " + block.rotate + ", \"rotateDraw\": " + block.rotateDraw + ", \"tile\": [" + tile.x + ", " + tile.y + "], \"x\": " + f(x) + ", \"y\": " + f(y) + ", \"alpha\": " + f(alpha) + ", \"rotation\": " + rotation
                + ", \"plan\": [" + plan.x + ", " + plan.y + ", " + plan.rotation + ", " + f(plan.animScale) + "], \"item\": \"" + item + "\",\n\"drawn\": " + drawn + "}");
        }
        Draw.z(layer);
        return out + "\n";
    }

    static Block pick(Seq<Block> from){
        return from.get(rand.random(from.size - 1));
    }

    /** What Building's own methods draw, over the game's blocks, and Drawf.construct. */
    static String buildingDraws() throws Exception{
        float layer = Draw.z();
        BlockRenderer blocks = (BlockRenderer)unsafe(BlockRenderer.class);
        blocks.cracks = new TextureRegion[BlockRenderer.maxCrackSize][BlockRenderer.crackRegions];
        for(int size = 1; size <= BlockRenderer.maxCrackSize; size++){
            for(int i = 0; i < BlockRenderer.crackRegions; i++) blocks.cracks[size - 1][i] = Core.atlas.find("cracks-" + size + "-" + i);
        }
        set(Vars.renderer, "blocks", blocks);
        Vars.state.rules.fog = false;
        // Its own icon again: the effects' cases gave it another.
        Items.copper.loadIcon();
        Seq<Block> all = Vars.content.blocks().select(b -> b.hasBuilding() && !(b instanceof mindustry.world.blocks.ConstructBlock));
        Item wide = new Item("vectors-wide");
        wide.fullIcon = Core.atlas.find("dagger");
        // Every size, and some with a team's region, liquids, variants or an unusual status.
        StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 90; i++){
            Block block = i < 30 ? pick(all.select(b -> b.teamRegion.found())) : i < 60 ? pick(all.select(b -> b.hasLiquids)) : pick(all);
            Building b = Building.create();
            b.block = block;
            b.tile = new Tile(rand.random(0, 99), rand.random(0, 99));
            b.x = b.tile.drawx() + rand.random(-3f, 3f);
            b.y = b.tile.drawy() + rand.random(-3f, 3f);
            b.team = rand.chance(0.7) ? Team.baseTeams[rand.random(5)] : Team.get(rand.random(6, 255));
            b.rotation = rand.random(0, 3);
            b.maxHealth = block.health;
            b.health = rand.chance(0.2) ? b.maxHealth : b.maxHealth * rand.random(-0.1f, 1f);
            b.enabled = rand.chance(0.8);
            b.efficiency = rand.random(-0.2f, 1f);
            b.visualLiquid = rand.random(1f);
            float held = 0f;
            Seq<Liquid> liquids = i % 2 == 0 ? Vars.content.liquids() : Vars.content.liquids().select(l -> l.lightColor.a > 0.001f);
            Liquid liquid = liquids.get(rand.random(liquids.size - 1));
            if(block.hasLiquids){
                b.liquids = new mindustry.world.modules.LiquidModule();
                held = rand.chance(0.3) ? rand.random(0.02f) : rand.random(rand.chance(0.5) ? 1f : 20f);
                b.liquids.add(liquid, held);
            }
            boolean cached = block.drawCached, dynamic = block.drawDynamic;
            BuildingCacheLayer cacheLayer = block.buildingCacheLayer;
            int variants = block.variants;
            TextureRegion[] variantRegions = block.variantRegions;
            block.drawCached = rand.chance(0.5);
            block.drawDynamic = rand.chance(0.7);
            block.buildingCacheLayer = BuildingCacheLayer.all[rand.random(1)];
            boolean swapped = rand.chance(0.3);
            if(swapped){
                block.variants = rand.chance(0.7) ? 3 : 0;
                block.variantRegions = new TextureRegion[]{Core.atlas.find("router"), Core.atlas.find("duo"), Core.atlas.find("container")};
            }
            Time.delta = rand.random(0.5f, 2f);
            Time.time = rand.random(0f, 2000f);
            Vars.state.tick = rand.random(0f, 2000f);
            Lod.alpha2 = rand.random(1f);
            UnlockableContent selection = i % 3 == 0 ? wide : rand.chance(0.5) ? Items.copper : Blocks.duo;
            int tilePos = b.tile.pos();
            StringJoiner drawn = new StringJoiner(",\n", "{", "}"), layers = new StringJoiner(", ", "[", "]");
            Object[][] methods = {
                {"draw", (Job)b::draw}, {"drawCached", (Job)b::drawCached}, {"payloadDraw", (Job)b::payloadDraw}, {"drawTeamTop", (Job)b::drawTeamTop},
                {"drawTeam", (Job)b::drawTeam}, {"drawCracks", (Job)b::drawCracks}, {"drawStatus", (Job)b::drawStatus}, {"drawConfigure", (Job)b::drawConfigure},
                {"drawItemSelection", (Job)() -> b.drawItemSelection(selection)},
                {"drawLight", (Job)() -> { b.drawLight(); lights(); }},
            };
            float visual = b.visualLiquid;
            for(Object[] method : methods){
                Draw.reset();
                Draw.z(30f);
                drawn.add("\"" + method[0] + "\": " + drawn((Job)method[1]));
                layers.add(full(Draw.z()));
            }
            Draw.reset();
            cases.add("{\"block\": \"" + block.name + "\", \"tile\": [" + b.tile.x + ", " + b.tile.y + "], \"x\": " + f(b.x) + ", \"y\": " + f(b.y) + ", \"team\": " + b.team.id + ", \"rotation\": " + b.rotation
                + ", \"health\": " + f(b.health) + ", \"maxHealth\": " + f(b.maxHealth) + ", \"enabled\": " + b.enabled + ", \"efficiency\": " + f(b.efficiency) + ", \"visualLiquid\": " + f(visual) + ", \"visualLiquidAfter\": " + f(b.visualLiquid)
                + ", \"liquid\": \"" + liquid.name + "\", \"held\": " + f(held) + ", \"cached\": " + block.drawCached + ", \"dynamic\": " + block.drawDynamic + ", \"cacheLayer\": \"" + block.buildingCacheLayer
                + "\", \"variants\": " + block.variants + ", \"swapped\": " + swapped + ", \"delta\": " + f(Time.delta) + ", \"tick\": " + Vars.state.tick + ", \"alpha2\": " + f(Lod.alpha2) + ", \"selection\": \"" + selection.name
                + "\", \"status\": \"" + b.status() + "\", \"layers\": " + layers + ",\n\"drawn\": " + drawn + "}");
            block.drawCached = cached;
            block.drawDynamic = dynamic;
            block.buildingCacheLayer = cacheLayer;
            block.variants = variants;
            block.variantRegions = variantRegions;
        }
        Lod.alpha2 = 1f;

        StringJoiner shadows = new StringJoiner(",\n", "[\n", "\n]");
        Block shadow = new Block("vectors-shadow");
        for(int i = 0; i < 8; i++){
            shadow.size = rand.random(1, 4);
            shadow.offset = ((shadow.size + 1) % 2) * Vars.tilesize / 2f;
            shadow.variants = i % 2 * 3;
            shadow.customShadowRegion = Core.atlas.find("router");
            shadow.variantShadowRegions = new TextureRegion[]{Core.atlas.find("router"), Core.atlas.find("duo"), Core.atlas.find("container")};
            Tile tile = new Tile(rand.random(0, 99), rand.random(0, 99));
            tile.setBlock(shadow);
            tile.build = null;
            Draw.z(30f);
            shadows.add("{\"size\": " + shadow.size + ", \"variants\": " + shadow.variants + ", \"tile\": [" + tile.x + ", " + tile.y + "], \"drawn\": " + drawn(() -> shadow.drawShadow(tile)) + "}");
        }

        Shaders.UnitBuildShader build = Shaders.build = (Shaders.UnitBuildShader)unsafe(Shaders.UnitBuildShader.class);
        build.color = new Color();
        StringJoiner constructs = new StringJoiner(",\n", "[\n", "\n]");
        Seq<Integer> shaded = ((Recorder)Core.batch).shaded;
        for(int i = 0; i < 24; i++){
            Block block = pick(all);
            Building b = Building.create();
            b.block = block;
            b.x = rand.random(-50f, 50f);
            b.y = rand.random(-50f, 50f);
            Color color = color();
            float rotation = rand.random(-90f, 360f), progress = rand.random(1f), alpha = rand.random(1f), time = rand.random(0f, 2000f), size = rand.random(4f, 40f);
            TextureRegion region = block.fullIcon;
            shaded.clear();
            Draw.z(30f);
            int form = i % 6;
            String drawn = drawn(() -> {
                switch(form){
                    case 0 -> Drawf.construct(b, block, rotation, progress, alpha, time);
                    case 1 -> Drawf.construct(b.x, b.y, region, rotation, progress, alpha, time);
                    case 2 -> Drawf.construct(b.x, b.y, region, color, rotation, progress, alpha, time);
                    case 3 -> Drawf.construct(b, region, rotation, progress, alpha, time);
                    case 4 -> Drawf.construct(b, region, color, rotation, progress, alpha, time);
                    case 5 -> Drawf.construct(b, region, color, rotation, progress, alpha, time, size);
                }
            });
            constructs.add("{\"form\": " + form + ", \"block\": \"" + block.name + "\", \"x\": " + f(b.x) + ", \"y\": " + f(b.y) + ", \"color\": " + json('C', color) + ", \"rotation\": " + f(rotation)
                + ", \"progress\": " + f(progress) + ", \"alpha\": " + f(alpha) + ", \"time\": " + f(time) + ", \"size\": " + f(size) + ", \"drawn\": " + drawn + ", \"shaded\": " + shaded
                + ", \"shader\": {\"region\": \"" + name(build.region) + "\", \"progress\": " + f(build.progress) + ", \"color\": " + json('C', build.color) + ", \"time\": " + f(build.time) + "}}");
        }
        // An item with frames, and with frames between them, over time.
        StringJoiner items = new StringJoiner(",\n", "[\n", "\n]");
        for(int[] frames : new int[][]{{0, 0}, {3, 0}, {4, 2}}){
            String name = "vectors-item" + frames[0];
            Seq<String> names = Seq.with(name);
            for(int i = 1; i <= frames[0]; i++) names.add(name + i);
            for(int i = 1; i < frames[0] * (frames[1] + 1); i++) names.add(name + "-t" + i);
            for(String region : names) Core.atlas.addRegion(region, new Tex(region, 32, 32), 0, 0, 32, 32);
            Item item = new Item(name);
            item.frames = frames[0];
            item.transitionFrames = frames[1];
            item.frameTime = rand.random(2f, 7f);
            item.loadIcon();
            StringJoiner shown = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 30; i++){
                Time.globalTime = rand.random(0f, 200f);
                Events.fire(EventType.Trigger.update);
                shown.add("[" + f(Time.globalTime) + ", \"" + item.fullIcon.texture + "\", \"" + item.uiIcon.texture + "\"]");
            }
            items.add("{\"name\": \"" + name + "\", \"frames\": " + frames[0] + ", \"transitionFrames\": " + frames[1] + ", \"frameTime\": " + f(item.frameTime) + ", \"shown\": " + shown + "}");
        }
        Draw.z(layer);
        return "{\"items\": " + items + ",\n\"buildings\": " + cases + ",\n\"shadows\": " + shadows + ",\n\"constructs\": " + constructs + "}\n";
    }

    static void region(String name, int size){
        Core.atlas.addRegion(name, new Tex(name, size, size), 0, 0, size, size);
    }

    /** Blocks for what no block of the game uses: big tiles, packed squares, colors that blend and a bush that spreads. */
    static void environmentBlocks(Seq<Block> floors, Seq<Block> walls){
        for(int i = 1; i <= 2; i++) region("vectors-tiling-tile" + i, 128);
        region("vectors-tiling-edge", 96);
        for(String name : new String[]{"vectors-tiled", "vectors-tiledwall"}){
            region(name + "1", 32);
            region(name + "2", 32);
            region(name + "-2", 64);
            region(name + "-3-0", 96);
            region(name + "-3-1", 96);
        }
        region("vectors-tiledwall", 32);
        for(int i = 0; i < 47; i++) region("vectors-smooth-" + i, 32);
        region("vectors-smooth", 32);
        region("vectors-bush", 48);
        region("vectors-bush-bot", 40);
        region("vectors-bush-center", 32);
        Floor tiling = new Floor("vectors-tiling");
        tiling.tilingVariants = 2;
        ColoredFloor smooth = new ColoredFloor("vectors-smooth");
        smooth.autotile = true;
        SeaBush bush = new SeaBush("vectors-bush");
        bush.lobesMin = 3;
        bush.lobesMax = 9;
        bush.spread = 25f;
        Vars.headless = false;
        for(Block block : new Block[]{tiling, new TiledFloor("vectors-tiled", 2, 3), smooth, new TiledWall("vectors-tiledwall", 2, 3), bush}){
            block.init();
            block.load();
            (block instanceof Floor ? floors : walls).add(block);
        }
        Vars.headless = true;
    }

    /** What the floors, the overlays, the walls and the props draw over small maps, and what a vent makes. */
    static String environmentDraws() throws Exception{
        Time.globalTime = 37.5f;
        float layer = Draw.z();
        Seq<Block> floors = new Seq<>(), overlays = new Seq<>(), walls = new Seq<>();
        for(Block block : Vars.content.blocks()){
            if(!block.getClass().getName().startsWith("mindustry.world.blocks.environment.") && !(block.getClass().getSuperclass().getName().startsWith("mindustry.world.blocks.environment."))) continue;
            if(block instanceof AirBlock) continue;
            (block instanceof OverlayFloor ? overlays : block instanceof Floor ? floors : walls).add(block);
        }
        environmentBlocks(floors, walls);
        for(Liquid liquid : Vars.content.liquids()) liquid.loadIcon();
        StringJoiner icons = new StringJoiner(", ", "{", "}");
        // While it generates, the tiles tell no one of their changes.
        set(Vars.world, "generating", true);
        for(Block block : floors) icons.add("\"" + block.name + "\": " + regionValue(block.getDisplayIcon(new Tile(0, 0, block, Blocks.air, Blocks.air))));
        int size = 8, floorAt = 0, overlayAt = 0, wallAt = 0;
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int map = 0; floorAt < floors.size || overlayAt < overlays.size || wallAt < walls.size; map++){
            Block[] used = new Block[10];
            used[0] = Blocks.air;
            for(int i = 1; i <= 4; i++) used[i] = floors.get(floorAt++ % floors.size);
            for(int i = 5; i <= 6; i++) used[i] = overlays.get(overlayAt++ % overlays.size);
            for(int i = 7; i <= 9; i++) used[i] = walls.get(wallAt++ % walls.size);
            int[][] cells = new int[size * size][];
            for(int x = 0; x < size; x += 2) for(int y = 0; y < size; y += 2){
                int floor = rand.random(1, 4), wall = rand.chance(0.6) ? rand.random(7, 9) : 0;
                for(int i = 0; i < 4; i++){
                    int color = (rand.random(0, 0xffffff) << 8) | (rand.chance(0.5) ? 0xff : rand.random(0, 2));
                    cells[(x + i % 2) * size + y + i / 2] = new int[]{rand.chance(0.25) ? rand.random(1, 4) : floor, rand.chance(0.3) ? rand.random(5, 6) : 0,
                        rand.chance(0.15) ? 0 : wall, (byte)rand.random(0, 255), (byte)rand.random(0, 255), color};
                }
            }
            // A vent is three by three.
            for(int i = 1; i <= 4; i++){
                if(!(used[i] instanceof SteamVent)) continue;
                int x = rand.random(0, size - 3), y = rand.random(0, size - 3);
                for(int k = 0; k < 9; k++){
                    cells[(x + k % 3) * size + y + k / 3][0] = i;
                    if(k == 4) cells[(x + 1) * size + y + 1][2] = 0;
                }
            }
            Vars.world.tiles = new Tiles(size, size);
            StringJoiner tiles = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < cells.length; i++){
                int[] c = cells[i];
                Tile tile = new Tile(i / size, i % size, used[c[0]], used[c[1]], used[c[2]]);
                tile.data = (byte)c[3];
                tile.overlayData = (byte)c[4];
                tile.extraData = c[5];
                Vars.world.tiles.set(i / size, i % size, tile);
                tiles.add("[" + c[0] + ", " + c[1] + ", " + c[2] + ", " + c[3] + ", " + c[4] + ", " + c[5] + "]");
            }
            Vars.world.floorChanges = Vars.world.tileChanges = map + 1;
            Time.time = rand.random(0f, 2000f);
            Time.delta = rand.random(0.5f, 2f);
            Draw.reset();
            StringJoiner drawn = new StringJoiner(",\n", "[", "]"), vents = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < cells.length; i++){
                Tile tile = Vars.world.tiles.get(i / size, i % size);
                int cache = rand.random(CacheLayer.all.length - 1);
                Draw.z(30f);
                drawn.add("[" + cache + ", " + drawn(() -> tile.floor().drawBase(tile)) + ", " + drawn(() -> tile.block().drawBase(tile)) + ", " + drawn(() -> tile.floor().drawNonLayer(tile, CacheLayer.all[cache])) + "]");
                if(!tile.floor().updateRender(tile)) continue;
                Groups.clear();
                Vars.headless = false;
                Floor.UpdateRenderState state = new Floor.UpdateRenderState(tile, tile.floor());
                for(int k = 0; k < 40; k++) tile.floor().renderUpdate(state);
                Vars.headless = true;
                vents.add("{\"tile\": " + i + ", \"data\": " + f(state.data) + ", \"made\": " + entities() + "}");
                Groups.clear();
            }
            StringJoiner names = new StringJoiner(", ", "[", "]");
            for(Block block : used) names.add("\"" + block.name + "\"");
            out.add("{\"names\": " + names + ", \"time\": " + f(Time.time) + ", \"delta\": " + f(Time.delta) + ",\n\"tiles\": " + tiles + ",\n\"drawn\": " + drawn + ",\n\"vents\": " + vents + "}");
        }
        set(Vars.world, "generating", false);
        Draw.reset();
        StringJoiner plans = new StringJoiner(",\n", "[\n", "\n]");
        for(String name : new String[]{"colored-floor", "colored-wall", "character-overlay", "rune-overlay", "remove-ore", "remove-wall"}){
            Block block = Vars.content.block(name);
            for(int i = 0; i < 4; i++){
                BuildPlan plan = new BuildPlan(rand.random(-9, 9), rand.random(-9, 9), rand.random(0, 3), block, i == 0 ? null : (Object)rand.random(-100000, 100000));
                plan.animScale = rand.random(0.2f, 1f);
                Draw.z(30f);
                plans.add("{\"name\": \"" + name + "\", \"plan\": [" + plan.x + ", " + plan.y + ", " + plan.rotation + ", " + f(plan.animScale) + ", " + plan.config + "], \"drawn\": " + drawn(() -> {
                    block.drawPlan(plan, new Seq<BuildPlan>(), true);
                    block.drawPlan(plan, new Seq<BuildPlan>(), false, 0.5f);
                }) + "}");
                Draw.reset();
            }
        }
        Draw.z(layer);
        return "{\"maps\": " + out + ",\n\"plans\": " + plans + ",\n\"icons\": " + icons + ", \"air\": " + regionValue(Blocks.air.variantRegions()) + "}\n";
    }

    /** The defense blocks but the turrets, and the power blocks: what the blocks of worldDraws are. */
    static boolean shown(Block block){
        for(Class<?> c = block.getClass(); c != Object.class; c = c.getSuperclass()){
            if(c == Block.class) return false;
            String in = c.getPackageName();
            if(c == BuildTurret.class || in.endsWith("defense.turrets")) return false;
            if(in.endsWith("blocks.defense") || in.endsWith("blocks.power")) return true;
        }
        return false;
    }

    /** Whether size by size tiles around a tile are free, for Block.offset's way of centering. */
    static boolean free(int x, int y, int size){
        int offset = (size - 1) / 2;
        for(int dx = 0; dx < size; dx++){
            for(int dy = 0; dy < size; dy++){
                Tile tile = Vars.world.tile(x + dx - offset, y + dy - offset);
                if(tile == null || tile.build != null) return false;
            }
        }
        return true;
    }

    /** Gives the fields of a building's own classes random values, and returns them. */
    static String randomFields(Building b) throws Exception{
        StringJoiner fields = new StringJoiner(", ", "{", "}");
        for(Class<?> c = b.getClass(); c != Building.class; c = c.getSuperclass()){
            for(Field field : c.getDeclaredFields()){
                if(Modifier.isStatic(field.getModifiers()) || Modifier.isFinal(field.getModifiers())) continue;
                field.setAccessible(true);
                String name = field.getName(), lower = name.toLowerCase();
                if(field.getType() == float.class){
                    float value = lower.contains("total") || lower.contains("time") ? rand.random(0f, 900f)
                        : name.equals("buildup") ? (rand.chance(0.3) ? 0f : rand.random(0f, 800f))
                        : name.equals("dummySize") ? rand.random(4f, 40f)
                        : name.equals("smoothRadius") ? rand.random(0f, 200f)
                        : name.equals("smoothTime") ? rand.random(0.2f, 4f)
                        : name.equals("flash") ? rand.random(0f, 90f)
                        : rand.chance(0.12) ? 0f : rand.random(0f, 1.1f);
                    field.setFloat(b, value);
                    fields.add("\"" + name + "\": " + full(value));
                }else if(field.getType() == boolean.class){
                    boolean value = rand.chance(name.equals("broken") ? 0.2 : 0.5);
                    field.setBoolean(b, value);
                    fields.add("\"" + name + "\": " + value);
                }else if(field.getType() == float[].class && field.get(b) instanceof float[] values){
                    for(int i = 0; i < values.length; i++) values[i] = rand.chance(0.3) ? 0f : rand.random(0f, 20f);
                    fields.add("\"" + name + "\": " + floats(values));
                }else if(name.equals("color") && field.getType() == int.class){
                    field.setInt(b, color().rgba());
                    fields.add("\"" + name + "\": " + field.getInt(b));
                }
            }
        }
        return fields.toString();
    }

    /** What the defense and power blocks draw, in worlds where the nodes have links and the projectors have targets. */
    static String worldDraws() throws Exception{
        float layer = Draw.z();
        Seq<Block> all = Vars.content.blocks().select(VectorsView::shown);
        // More to link, reach and stand in the way, whose drawing isn't these cases'.
        Seq<Block> others = Seq.with(Blocks.graphitePress, Blocks.siliconSmelter, Blocks.plastaniumWall, Blocks.container, Blocks.router, Blocks.battery, Blocks.powerNode, Blocks.beamNode, Blocks.mender);
        Seq<Block> nodes = Seq.with(Blocks.powerNode, Blocks.powerNodeLarge, Blocks.surgeTower, Blocks.beamNode, Blocks.beamTower, Blocks.beamLink, Blocks.diode);
        Seq<Block> varied = all.select(b -> !(b instanceof Wall) || b instanceof ShieldWall);
        // The ones that show something of their own as they are placed.
        Seq<Block> placers = all.select(b -> {
            try{
                return b.getClass().getMethod("drawPlace", int.class, int.class, int.class, boolean.class).getDeclaringClass() != Block.class && !(b instanceof mindustry.world.blocks.power.ThermalGenerator);
            }catch(NoSuchMethodException e){
                throw new RuntimeException(e);
            }
        });
        Seq<Block> beams = Seq.with(Blocks.beamNode, Blocks.beamNode, Blocks.beamTower);
        Seq<Block> built = Vars.content.blocks().select(b -> b.synthetic() && !(b instanceof mindustry.world.blocks.ConstructBlock) && (shown(b) || b instanceof mindustry.world.blocks.production.BeamDrill || b instanceof mindustry.world.blocks.production.WallCrafter || b instanceof mindustry.world.blocks.production.GenericCrafter));
        Player player = Player.create();
        Vars.player = player;
        Shaders.BlockBuildShader building = Shaders.blockbuild = (Shaders.BlockBuildShader)unsafe(Shaders.BlockBuildShader.class);
        ObjectMap<String, String> texts = ObjectMap.of("bar.dps", "{0} a second", "bar.damagetimetotal", "{0} in {1}", "bar.hits", "{0} hits");
        I18NBundle bundle = Core.bundle;
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.setProperties(texts);
        float opacity = Renderer.laserOpacity;
        // Its own shape again: the shield effects' cases gave it another.
        ForceProjector projector = (ForceProjector)Blocks.forceProjector;
        projector.sides = 6;
        projector.shieldRotation = 0f;
        StringJoiner worlds = new StringJoiner(",\n", "[\n", "\n]");
        int next = 0, placing = 0;
        for(int w = 0; w < 10; w++){
            Groups.clear();
            field(mindustry.world.blocks.power.PowerNode.class, "maxRange").setFloat(null, 0f);
            Tiles tiles = Vars.world.resize(36, 36);
            Vars.world.beginMapLoad();
            tiles.fill();
            for(Tile tile : tiles) tile.setFloor(Blocks.stone.asFloor());
            Vars.world.endMapLoad();
            set(player, "team", w % 5 == 4 ? Team.crux : Team.sharded);
            StringJoiner puts = new StringJoiner(", ", "[", "]"), links = new StringJoiner(", ", "[", "]");
            Seq<Building> placed = new Seq<>();
            for(int i = 0; i < 34; i++){
                Block block = i < 12 ? all.get(next++ % all.size) : i < 19 ? pick(w % 4 == 1 ? beams : nodes) : i < 24 ? pick(varied) : i < 26 ? mindustry.world.blocks.ConstructBlock.get(rand.random(1, 4)) : pick(others);
                for(int attempt = 0; attempt < 60; attempt++){
                    int x = rand.random(3, 32), y = rand.random(3, 32);
                    if(!free(x, y, block.size)) continue;
                    Team team = rand.chance(0.85) ? Team.sharded : rand.chance(0.6) ? Team.crux : Team.derelict;
                    int rotation = rand.random(0, 3);
                    Vars.world.tile(x, y).setBlock(block, team, rotation);
                    puts.add("[\"" + block.name + "\", " + x + ", " + y + ", " + team.id + ", " + rotation + "]");
                    placed.add(Vars.world.build(x, y));
                    break;
                }
            }
            for(Building b : placed){
                if(!(b.block instanceof mindustry.world.blocks.power.PowerNode node)) continue;
                Seq<Building> found = new Seq<>();
                Method potential = mindustry.world.blocks.power.PowerNode.class.getDeclaredMethod("getPotentialLinks", Tile.class, Team.class, Cons.class);
                potential.setAccessible(true);
                potential.invoke(node, b.tile, b.team, (Cons<Building>)other -> { if(rand.chance(0.7)) found.add(other); });
                // These link only by hand, however far apart they are.
                if(!node.autolink && b.power.links.isEmpty()){
                    Building other = placed.find(o -> o != b && o.block == b.block && o.power.links.isEmpty() && node.linkValid(b, o));
                    if(other != null) found.add(other);
                }
                for(Building other : found){
                    b.configureAny(other.pos());
                    links.add("[" + b.tile.x + ", " + b.tile.y + ", " + other.pos() + "]");
                }
            }
            StringJoiner ids = new StringJoiner(", ", "[", "]"), graphs = new StringJoiner(", ", "[", "]");
            int[] order = new int[placed.size];
            for(int i = 0; i < order.length; i++) order[i] = 1000 + i;
            for(int i = order.length - 1; i > 0; i--){
                int j = rand.random(0, i), was = order[i];
                order[i] = order[j];
                order[j] = was;
            }
            for(int i = 0; i < placed.size; i++){
                Building b = placed.get(i);
                b.id = order[i];
                b.wasVisible = rand.chance(0.9);
                ids.add("[" + b.id + ", " + b.wasVisible + "]");
                if(b instanceof mindustry.world.blocks.power.BeamNode.BeamNodeBuild node) node.updateDirections();
                if(b instanceof RegenProjector.RegenProjectorBuild regen) regen.updateTargets();
                float produced = b.power == null ? 0f : rand.chance(0.15) ? 0f : rand.random(1f, 10f), needed = rand.chance(0.15) ? 0f : rand.random(1f, 10f);
                if(b.power != null){
                    set(b.power.graph, "lastPowerProduced", produced);
                    set(b.power.graph, "lastPowerNeeded", needed);
                }
                graphs.add("[" + full(produced) + ", " + full(needed) + "]");
            }
            StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]");
            for(int at = 0; at < placed.size * 3; at++){
                // Each in one state, then those with something to show in two more, of which only what depends on it is kept.
                int i = at % placed.size;
                boolean again = at >= placed.size;
                Building b = placed.get(i);
                boolean construct = b instanceof mindustry.world.blocks.ConstructBlock.ConstructBuild;
                if(!construct && !shown(b.block) || again && b.block instanceof Wall && !(b.block instanceof ShieldWall)) continue;
                StringBuilder out = new StringBuilder("{\"at\": " + i + ", \"block\": \"" + b.block.name + "\"");
                out.append(", \"fields\": ").append(randomFields(b));
                b.efficiency = rand.random(0f, 1f);
                b.health = b.maxHealth * rand.random(0.1f, 1f);
                b.visualLiquid = 0f;
                out.append(", \"efficiency\": ").append(full(b.efficiency)).append(", \"health\": ").append(full(b.health));
                if(b.power != null){
                    b.power.status = rand.chance(0.2) ? 0f : rand.random(0f, 1f);
                    out.append(", \"status\": ").append(full(b.power.status));
                }
                if(b.liquids != null){
                    Liquid liquid = pick2(Liquids.water, Liquids.cryofluid, Liquids.slag);
                    b.liquids.clear();
                    b.liquids.add(liquid, rand.random(0.1f, b.block.liquidCapacity));
                    out.append(", \"liquid\": [\"").append(liquid.name).append("\", ").append(full(b.liquids.get(liquid))).append("]");
                }
                if(b instanceof mindustry.world.blocks.ConstructBlock.ConstructBuild c){
                    // Now and then one of which only some regions turn.
                    boolean turned = rand.chance(0.4);
                    c.current = rand.chance(0.05) ? Blocks.air : pick(built.select(block -> block.size == b.block.size && (!turned || block.regionRotated1 != -1 || !built.contains(o -> o.size == b.block.size && o.regionRotated1 != -1))));
                    c.previous = rand.chance(0.3) ? Blocks.air : rand.chance(0.2) ? c.current : pick(built.select(block -> block.size <= b.block.size));
                    out.append(", \"current\": \"").append(c.current.name).append("\", \"previous\": \"").append(c.previous.name).append("\"");
                }
                if(b instanceof TargetDummy.TargetDummyBuild dummy){
                    dummy.unit = ((TargetDummy)b.block).unitType.create(b.team);
                    dummy.unit.set(b.x + rand.random(-30f, 30f), b.y + rand.random(-30f, 30f));
                    dummy.unit.elevation = rand.random(0f, 1f);
                    dummy.hitsDisplay = rand.random(0, 2000);
                    if(rand.chance(0.3)) dummy.time = 0f;
                    out.append(", \"unit\": [").append(full(dummy.unit.x)).append(", ").append(full(dummy.unit.y)).append(", ").append(full(dummy.unit.elevation)).append("], \"hitsDisplay\": ").append(dummy.hitsDisplay);
                    out.append(", \"time\": ").append(full(dummy.time)).append(", \"texts\": [\"").append(dummy.displayDPS(true)).append("\", \"").append(dummy.displayDPS(false)).append("\", \"");
                    out.append(dummy.displayTotal()).append("\", \"").append(dummy.displayHits()).append("\"]");
                }
                Time.delta = rand.random(0.5f, 2f);
                Time.time = rand.random(0f, 2000f);
                Lod.alpha2 = rand.chance(0.6) ? 1f : rand.random(1f);
                Lod.l2 = rand.chance(0.85);
                Renderer.laserOpacity = rand.chance(0.12) ? 0f : rand.random(0.1f, 1f);
                Vars.renderer.animateShields = rand.chance(0.5);
                boolean paused = rand.chance(0.4);
                Vars.state.set(paused ? GameState.State.paused : GameState.State.playing);
                out.append(", \"delta\": ").append(full(Time.delta)).append(", \"now\": ").append(full(Time.time)).append(", \"alpha2\": ").append(full(Lod.alpha2)).append(", \"l2\": ").append(Lod.l2);
                out.append(", \"opacity\": ").append(full(Renderer.laserOpacity)).append(", \"animate\": ").append(Vars.renderer.animateShields).append(", \"paused\": ").append(paused);
                StringJoiner drawn = new StringJoiner(",\n", "{", "}"), layers = new StringJoiner(", ", "[", "]");
                Object[][] methods = {
                    {"draw", construct ? (Job)() -> {
                        Draw.shader(building);
                        b.draw();
                        Draw.shader();
                    } : (Job)b::draw}, {"drawCached", (Job)b::drawCached},
                    {"drawSelect", (Job)b::drawSelect}, {"drawConfigure", (Job)b::drawConfigure}, {"drawLight", (Job)b::drawLight},
                };
                for(Object[] method : methods){
                    if((construct || again) && !method[0].equals("draw") && !(again && !construct && !method[0].equals("drawCached") && !method[0].equals("drawConfigure"))) continue;
                    // draw and drawCached are the same unless a class says otherwise.
                    Draw.reset();
                    Draw.z(30f);
                    drawn.add("\"" + method[0] + "\": " + sampled((Job)method[1]));
                    layers.add(full(Draw.z()));
                }
                Draw.reset();
                StringJoiner after = new StringJoiner(", ", "{", "}");
                for(String name : new String[]{"hit", "flash", "smoothLight"}){
                    if(get(b, name) instanceof Float value) after.add("\"" + name + "\": " + full(value));
                }
                cases.add(out + ", \"layers\": " + layers + ", \"after\": " + after + ",\n\"drawn\": " + drawn + "}");
            }
            // Placing each of the blocks, and some that only look for a node, over what is there.
            StringJoiner places = new StringJoiner(",\n", "[\n", "\n]");
            Lod.alpha2 = 1f;
            Lod.l2 = true;
            for(int i = 0; i < 14; i++){
                Block block = i == 0 && w % 2 == 0 ? Blocks.thermalGenerator : i == 1 ? Blocks.beamTower : i < 4 ? pick(nodes) : i < 11 ? placers.get(placing++ % placers.size) : pick(others);
                // A map's edge, and past it, now and then.
                int x = rand.random(rand.chance(0.1) ? -3 : 2, 35), y = rand.random(2, 35), rotation = rand.random(0, 3);
                boolean valid = rand.chance(0.7);
                Time.time = rand.random(0f, 2000f);
                Renderer.laserOpacity = rand.random(0.1f, 1f);
                Draw.reset();
                Draw.z(30f);
                String drawn = sampled(() -> block.drawPlace(x, y, rotation, valid));
                places.add("{\"block\": \"" + block.name + "\", \"x\": " + x + ", \"y\": " + y + ", \"rotation\": " + rotation + ", \"valid\": " + valid + ", \"now\": " + full(Time.time)
                    + ", \"opacity\": " + full(Renderer.laserOpacity) + ", \"drawn\": " + drawn + "}");
            }
            // A node's links among plans.
            StringJoiner plans = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 0; i < 3; i++){
                Seq<BuildPlan> list = new Seq<>();
                StringJoiner told = new StringJoiner(", ", "[", "]");
                for(int j = 0; j < 9; j++){
                    Block block = rand.chance(0.6) ? pick(nodes) : pick(others);
                    BuildPlan plan = new BuildPlan(rand.random(0, 9), rand.random(0, 9), 0, block);
                    Point2[] points = new Point2[rand.random(0, 5)];
                    StringJoiner to = new StringJoiner(", ", "[", "]");
                    for(int k = 0; k < points.length; k++){
                        points[k] = new Point2(rand.random(-6, 6), rand.random(-6, 6));
                        to.add("[" + points[k].x + ", " + points[k].y + "]");
                    }
                    boolean node = block instanceof mindustry.world.blocks.power.PowerNode;
                    if(node) plan.config = points;
                    list.add(plan);
                    told.add("[\"" + block.name + "\", " + plan.x + ", " + plan.y + ", " + (node ? to : "null") + "]");
                }
                Time.time = rand.random(0f, 2000f);
                Eachable<BuildPlan> query = new mindustry.input.InputHandler.QueryEachable(null, list);
                Draw.reset();
                Draw.z(30f);
                String drawn = sampled(() -> {
                    for(BuildPlan plan : list) plan.block.drawPlanConfigTop(plan, query);
                });
                plans.add("{\"now\": " + full(Time.time) + ", \"opacity\": " + full(Renderer.laserOpacity) + ", \"plans\": " + told + ", \"drawn\": " + drawn + "}");
            }
            worlds.add("{\"team\": " + player.team().id + ", \"puts\": " + puts + ", \"links\": " + links + ", \"ids\": " + ids + ", \"graphs\": " + graphs + ",\n\"cases\": " + cases + ",\n\"places\": " + places + ",\n\"plans\": " + plans + "}");
        }
        Renderer.laserOpacity = opacity;
        Vars.renderer.animateShields = false;
        Vars.state.set(GameState.State.menu);
        Vars.player = null;
        Core.bundle = bundle;
        Lod.alpha2 = 1f;
        Lod.l2 = true;
        Time.delta = 1f;
        Draw.reset();
        Draw.z(layer);
        return "{\"worlds\": " + worlds + "}\n";
    }

    /** What a job draws, its lights last, and of a long list (a dashed circle is hundreds of lines) how many there are and every 13th. */
    static String sampled(Job job) throws Exception{
        Seq<String> out = ((Recorder)Core.batch).out;
        out.clear();
        brief = true;
        try{
            job.run();
            lights();
        }finally{
            brief = false;
        }
        int count = out.size;
        if(count <= 40) return take();
        StringJoiner some = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < count; i += 13) some.add(out.get(i));
        out.clear();
        return "{\"count\": " + count + ", \"every\": 13, \"some\": " + some + "}";
    }

    static Liquid pick2(Liquid... from){
        return from[rand.random(from.length - 1)];
    }

    // Images. The specs make the same ones (tests/images.luau), so a vector holds an image as its size and seed, and a
    // result as its size and the CRC-32 of its pixels.

    /** Noise, a quarter of it clear and a quarter opaque, from a seed. Kind 1 is in blocks of 3 pixels, clear or of one color. */
    static Pixmap image(int width, int height, int seed, int kind){
        Pixmap out = new Pixmap(width, height);
        long s = seed + 1;
        for(int y = 0; y < height; y++){
            for(int x = 0; x < width; x++){
                s = s * 16807L % 2147483647L;
                int high = (int)(s % 65536);
                s = s * 16807L % 2147483647L;
                int low = (int)(s % 65536);
                int color = high << 16 | low;
                if(kind == 1){
                    color = (x / 3 * 5 + y / 3 * 3 + seed) % 4 < 2 ? 0 : (color & 0xffffff00) | 0xff;
                }else if((low >> 8) % 4 == 0){
                    color &= 0xffffff00;
                }else if((low >> 8) % 4 == 1){
                    color |= 0xff;
                }
                out.setRaw(x, y, color);
            }
        }
        return out;
    }

    static String crc(byte[] bytes){
        java.util.zip.CRC32 crc = new java.util.zip.CRC32();
        crc.update(bytes);
        return Long.toString(crc.getValue());
    }

    static byte[] bytes(Pixmap pixmap){
        byte[] bytes = new byte[pixmap.width * pixmap.height * 4];
        for(int i = 0; i < bytes.length; i++) bytes[i] = pixmap.pixels.get(i);
        return bytes;
    }

    static String result(Pixmap pixmap){
        return pixmap.width + ", " + pixmap.height + ", " + crc(bytes(pixmap));
    }

    interface PixmapJob{
        Object run(Pixmap to, Pixmap from, int[] a);
    }

    /** One line a case: the operation, the two images' sizes, seeds and kinds, the arguments, and what comes out. */
    static void pixmapCase(StringJoiner out, String name, int[] a, PixmapJob job){
        int w = rand.random(1, 24), h = rand.random(1, 24), seed = rand.random(0, 9999), kind = rand.random(0, 1);
        int fw = rand.random(1, 24), fh = rand.random(1, 24), fseed = rand.random(0, 9999), fkind = rand.random(0, 1);
        Pixmap to = image(w, h, seed, kind), from = image(fw, fh, fseed, fkind);
        String result;
        try{
            Object made = job.run(to, from, a);
            result = made == null ? result(to) : made instanceof Pixmap p ? result(p) : "\"" + made + "\"";
        }catch(IndexOutOfBoundsException e){
            result = "\"out of bounds\"";
        }
        out.add("[\"" + name + "\", " + w + ", " + h + ", " + seed + ", " + kind + ", " + fw + ", " + fh + ", " + fseed + ", " + fkind + ", "
            + java.util.Arrays.toString(a) + ", " + result + "]");
    }

    static int[] ints(int count, int from, int to){
        int[] out = new int[count];
        for(int i = 0; i < count; i++) out[i] = rand.random(from, to);
        return out;
    }

    static final Color outlineColor = new Color(0x404049ff);

    static String pixmaps(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int n = 0; n < 40; n++){
            boolean on = rand.chance(0.5), blend = rand.chance(0.5);
            int bit = on ? 1 : 0, bit2 = blend ? 1 : 0;
            int color = rand.nextInt();
            int[] at = ints(2, -12, 24);
            pixmapCase(out, "draw", new int[0], (to, from, a) -> { to.draw(from); return null; });
            pixmapCase(out, "drawBlend", new int[]{bit}, (to, from, a) -> { to.draw(from, on); return null; });
            pixmapCase(out, "drawAt", at, (to, from, a) -> { to.draw(from, a[0], a[1]); return null; });
            pixmapCase(out, "drawAtBlend", new int[]{at[0], at[1], bit}, (to, from, a) -> { to.draw(from, a[0], a[1], on); return null; });
            int[] size = {rand.random(-8, 20), rand.random(-8, 20), rand.random(0, 30), rand.random(0, 30), bit};
            pixmapCase(out, "drawSize", java.util.Arrays.copyOf(size, 4), (to, from, a) -> { to.draw(from, a[0], a[1], a[2], a[3]); return null; });
            pixmapCase(out, "drawSizeFilter", size, (to, from, a) -> { to.draw(from, a[0], a[1], a[2], a[3], on); return null; });
            int[] part = {rand.random(-8, 20), rand.random(-8, 20), rand.random(-3, 10), rand.random(-3, 10), rand.random(0, 20), rand.random(0, 20)};
            pixmapCase(out, "drawPart", part, (to, from, a) -> { to.draw(from, a[0], a[1], a[2], a[3], a[4], a[5]); return null; });
            int[] all = {rand.random(-3, 10), rand.random(-3, 10), rand.random(0, 20), rand.random(0, 20), rand.random(-8, 20), rand.random(-8, 20), rand.random(0, 30), rand.random(0, 30), bit, bit2};
            pixmapCase(out, "drawAll", java.util.Arrays.copyOf(all, 8), (to, from, a) -> { to.draw(from, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7]); return null; });
            pixmapCase(out, "drawAllFilter", java.util.Arrays.copyOf(all, 9), (to, from, a) -> { to.draw(from, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], on); return null; });
            pixmapCase(out, "drawAllBlend", all, (to, from, a) -> { to.draw(from, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], on, blend); return null; });
            pixmapCase(out, "drawSelf", all, (to, from, a) -> { to.draw(to, a[0], a[1], a[2], a[3], a[4], a[5], a[2], a[3], on, blend); return null; });
            // A region of the image, inside it.
            int[] region = {rand.random(0, 5), rand.random(0, 5), rand.random(1, 8), rand.random(1, 8), at[0], at[1], rand.random(0, 9), rand.random(0, 9), rand.random(0, 9), rand.random(0, 9), rand.random(0, 9), rand.random(0, 9), bit};
            pixmapCase(out, "region", region, (to, from, a) -> { to.draw(new PixmapRegion(from, a[0], a[1], a[2], a[3])); return null; });
            pixmapCase(out, "regionBlend", region, (to, from, a) -> { to.draw(new PixmapRegion(from, a[0], a[1], a[2], a[3]), on); return null; });
            pixmapCase(out, "regionAt", region, (to, from, a) -> { to.draw(new PixmapRegion(from, a[0], a[1], a[2], a[3]), a[4], a[5]); return null; });
            pixmapCase(out, "regionSize", region, (to, from, a) -> { to.draw(new PixmapRegion(from, a[0], a[1], a[2], a[3]), a[4], a[5], a[6], a[7]); return null; });
            pixmapCase(out, "regionPart", region, (to, from, a) -> { to.draw(new PixmapRegion(from, a[0], a[1], a[2], a[3]), a[4], a[5], a[6], a[7], a[8], a[9]); return null; });
            pixmapCase(out, "regionAll", region, (to, from, a) -> { to.draw(new PixmapRegion(from, a[0], a[1], a[2], a[3]), a[6], a[7], a[8], a[9], a[4], a[5], a[10], a[11]); return null; });
            pixmapCase(out, "regionCrop", region, (to, from, a) -> new PixmapRegion(from, a[0], a[1], a[2], a[3]).crop());
            pixmapCase(out, "regionCropPart", region, (to, from, a) -> new PixmapRegion(from, a[0], a[1], a[2], a[3]).crop(a[6], a[7], a[8], a[9]));
            pixmapCase(out, "regionGet", region, (to, from, a) -> {
                PixmapRegion r = new PixmapRegion(from, a[0], a[1], a[2], a[3]);
                Color c = new Color();
                int got = r.get(a[6], a[7], c);
                return r.get(a[6], a[7]) + " " + r.getA(a[6], a[7]) + " " + r.getRaw(0, 0) + " " + got + " " + c.rgba();
            });
            int[] shape = {rand.random(-8, 26), rand.random(-8, 26), rand.random(-3, 20), rand.random(-3, 20), color};
            pixmapCase(out, "drawLine", new int[]{shape[0], shape[1], rand.random(-8, 26), rand.random(-8, 26), color}, (to, from, a) -> { to.drawLine(a[0], a[1], a[2], a[3], a[4]); return null; });
            pixmapCase(out, "drawRect", shape, (to, from, a) -> { to.drawRect(a[0], a[1], a[2], a[3], a[4]); return null; });
            pixmapCase(out, "fillRect", shape, (to, from, a) -> { to.fillRect(a[0], a[1], a[2], a[3], a[4]); return null; });
            int[] circle = {shape[0], shape[1], rand.random(0, 12), color};
            pixmapCase(out, "drawCircle", circle, (to, from, a) -> { to.drawCircle(a[0], a[1], a[2], a[3]); return null; });
            pixmapCase(out, "fillCircle", circle, (to, from, a) -> { to.fillCircle(a[0], a[1], a[2], a[3]); return null; });
            pixmapCase(out, "read", at, (to, from, a) -> to.get(a[0], a[1]) + " " + to.getClamp(a[0], a[1]) + " " + to.getA(a[0], a[1]) + " " + to.empty(a[0], a[1]) + " " + to.in(a[0], a[1]) + " " + to);
            pixmapCase(out, "blend", new int[]{color, rand.nextInt()}, (to, from, a) -> Pixmap.blend(a[0], a[1]) + " " + Pixmap.empty(a[0]) + " " + Pixmaps.empty(a[1]));
            if(n >= 12) continue;
            pixmapCase(out, "set", new int[]{at[0], at[1], color}, (to, from, a) -> { to.set(a[0], a[1], a[2]); to.set(a[1], a[0], new Color(a[2])); return null; });
            pixmapCase(out, "fill", new int[]{color}, (to, from, a) -> { to.fill(a[0]); return null; });
            pixmapCase(out, "replace", new int[]{color}, (to, from, a) -> { to.replace(c -> (c & 1) == 0 ? c ^ a[0] : c); return null; });
            pixmapCase(out, "crop", part, (to, from, a) -> to.crop(a[2], a[3], a[4] + 1, a[5] + 1));
            pixmapCase(out, "flipX", new int[0], (to, from, a) -> to.flipX());
            pixmapCase(out, "flipY", new int[0], (to, from, a) -> to.flipY());
            pixmapCase(out, "flip", new int[0], (to, from, a) -> { Pixmaps.flip(to); return null; });
            pixmapCase(out, "outline", new int[]{color, rand.random(0, 4)}, (to, from, a) -> to.outline(a[0], a[1]));
            pixmapCase(out, "outlineRegion", new int[]{rand.random(0, 5), rand.random(0, 3)}, (to, from, a) -> Pixmaps.outline(new PixmapRegion(to), outlineColor, a[0], a[1]));
            pixmapCase(out, "outlineOne", new int[0], (to, from, a) -> Pixmaps.outline(to, outlineColor));
            pixmapCase(out, "outlinePart", new int[]{n % 4}, (to, from, a) -> Pixmaps.outline(new PixmapRegion(to, to.width / 3, to.height / 4, to.width - to.width / 3, to.height - to.height / 4), outlineColor, a[0], 1));
            // One with a hole in it, whose edges are full: a hole at the edge of a row is beside the next row's start.
            pixmapCase(out, "outlineHole", new int[]{n % 5, n % 3, 1 + n % 4, 1 + n % 5}, (to, from, a) -> {
                to.each((x, y) -> to.setRaw(x, y, x >= to.width - a[0] - a[2] && x < to.width - a[0] && y > a[1] && y <= a[1] + a[3] && y < to.height - 1 ? 0 : 0xff00ffff));
                return Pixmaps.outline(to, outlineColor);
            });
            pixmapCase(out, "median", new int[]{rand.random(1, 3), rand.random(0, 10)}, (to, from, a) -> Pixmaps.median(to, a[0], a[1] / 10.0));
            pixmapCase(out, "scale", new int[]{rand.random(1, 30), rand.random(1, 30), bit}, (to, from, a) -> Pixmaps.scale(to, a[0], a[1], on));
            pixmapCase(out, "scaleBy", new int[]{rand.random(1, 30)}, (to, from, a) -> Pixmaps.scale(to, a[0] / 10f));
            pixmapCase(out, "scaleByTwo", new int[]{rand.random(1, 30), rand.random(1, 30)}, (to, from, a) -> Pixmaps.scale(to, a[0] / 10f, a[1] / 10f));
            pixmapCase(out, "zoom", new int[]{rand.random(1, 4)}, (to, from, a) -> Pixmaps.zoom(to, a[0]));
            pixmapCase(out, "resize", new int[]{rand.random(1, 30), rand.random(1, 30)}, (to, from, a) -> Pixmaps.resize(to, a[0], a[1]));
            pixmapCase(out, "resizeColor", new int[]{rand.random(1, 30), rand.random(1, 30), color}, (to, from, a) -> Pixmaps.resize(to, a[0], a[1], a[2]));
            pixmapCase(out, "cropPart", part, (to, from, a) -> Pixmaps.crop(to, a[2], a[3], a[4] + 1, a[5] + 1));
            pixmapCase(out, "rotate", new int[]{rand.random(-720, 720)}, (to, from, a) -> Pixmaps.rotate(to, a[0] / 2f));
            pixmapCase(out, "huePixmap", new int[]{rand.random(1, 30), rand.random(1, 6)}, (to, from, a) -> Pixmaps.huePixmap(a[0], a[1]));
            pixmapCase(out, "bleed", new int[0], (to, from, a) -> Pixmaps.bleed(to));
            pixmapCase(out, "bleedTimes", new int[]{rand.random(0, 5)}, (to, from, a) -> Pixmaps.bleed(to, a[0]));
            pixmapCase(out, "antialias", new int[0], (to, from, a) -> { Pixmaps.antialias(to); return null; });
            pixmapCase(out, "mix", new int[]{rand.random(0, 10)}, (to, from, a) -> Pixmaps.blend(new PixmapRegion(to), new PixmapRegion(image(to.width, to.height, 77, 0)), a[0] / 10f));
        }
        return out + "\n";
    }

    // PNGs, in hex: those upstream writes, and one of each kind upstream reads, each row with a filter of its own.

    static String hex(byte[] bytes){
        StringBuilder out = new StringBuilder();
        for(byte b : bytes) out.append(Character.forDigit(b >> 4 & 15, 16)).append(Character.forDigit(b & 15, 16));
        return out.toString();
    }

    static void chunk(java.io.DataOutputStream out, String type, byte[] data) throws Exception{
        java.io.ByteArrayOutputStream body = new java.io.ByteArrayOutputStream();
        body.write(type.getBytes(StandardCharsets.US_ASCII));
        body.write(data);
        out.writeInt(data.length);
        out.write(body.toByteArray());
        out.writeInt((int)Long.parseLong(crc(body.toByteArray())));
    }

    /** A PNG of noise. color is PNG's color type: 2 for RGB, 3 for a palette, 6 for RGBA. */
    static byte[] png(int width, int height, int color, int depth, int alphas, int filter, boolean split) throws Exception{
        java.io.ByteArrayOutputStream bytes = new java.io.ByteArrayOutputStream();
        java.io.DataOutputStream out = new java.io.DataOutputStream(bytes);
        out.write(new byte[]{(byte)137, 80, 78, 71, 13, 10, 26, 10});
        java.io.ByteArrayOutputStream head = new java.io.ByteArrayOutputStream();
        java.io.DataOutputStream header = new java.io.DataOutputStream(head);
        header.writeInt(width);
        header.writeInt(height);
        header.write(new byte[]{(byte)depth, (byte)color, 0, 0, 0});
        chunk(out, "IHDR", head.toByteArray());
        chunk(out, "tEXt", "Comment\0nothing".getBytes(StandardCharsets.US_ASCII));
        int colors = 1 << depth;
        if(color == 3){
            byte[] palette = new byte[colors * 3], clear = new byte[alphas];
            for(int i = 0; i < palette.length; i++) palette[i] = (byte)rand.random(0, 255);
            for(int i = 0; i < alphas; i++) clear[i] = (byte)rand.random(0, 255);
            chunk(out, "PLTE", palette);
            if(alphas > 0) chunk(out, "tRNS", clear);
        }
        int channels = color == 2 ? 3 : color == 6 ? 4 : 1;
        int line = (width * channels * depth + 7) / 8;
        java.io.ByteArrayOutputStream rows = new java.io.ByteArrayOutputStream();
        for(int y = 0; y < height; y++){
            rows.write(filter < 0 ? y % 5 : filter);
            for(int x = 0; x < line; x++) rows.write(rand.random(0, 255));
        }
        java.io.ByteArrayOutputStream packed = new java.io.ByteArrayOutputStream();
        try(java.util.zip.DeflaterOutputStream deflater = new java.util.zip.DeflaterOutputStream(packed)){
            deflater.write(rows.toByteArray());
        }
        byte[] data = packed.toByteArray();
        int half = split ? data.length / 2 : data.length;
        chunk(out, "IDAT", java.util.Arrays.copyOf(data, half));
        if(split) chunk(out, "IDAT", java.util.Arrays.copyOfRange(data, half, data.length));
        chunk(out, "IEND", new byte[0]);
        return bytes.toByteArray();
    }

    static String pngs() throws Exception{
        StringJoiner written = new StringJoiner(",\n", "[\n", "]");
        for(int n = 0; n < 8; n++){
            int w = rand.random(1, 20), h = rand.random(1, 20), seed = rand.random(0, 9999), kind = n % 2;
            byte[] png = PixmapIO.writePngBytes(image(w, h, seed, kind));
            // What it holds, since how small deflate makes it is up to the library.
            java.io.DataInputStream in = new java.io.DataInputStream(new java.io.ByteArrayInputStream(png));
            byte[] signature = new byte[8];
            in.readFully(signature);
            StringJoiner chunks = new StringJoiner(", ", "[", "]");
            while(in.available() > 0){
                byte[] type = new byte[4], data = new byte[in.readInt()];
                in.readFully(type);
                in.readFully(data);
                in.readInt();
                String name = new String(type, StandardCharsets.US_ASCII);
                if(name.equals("IDAT")) data = new java.util.zip.InflaterInputStream(new java.io.ByteArrayInputStream(data)).readAllBytes();
                chunks.add("[\"" + name + "\", " + data.length + ", " + crc(data) + "]");
            }
            written.add("[" + w + ", " + h + ", " + seed + ", " + kind + ", \"" + hex(signature) + "\", " + chunks + "]");
        }
        StringJoiner read = new StringJoiner(",\n", "[\n", "]");
        int[][] kinds = {{2, 8, 0}, {6, 8, 0}, {3, 8, 0}, {3, 8, 200}, {3, 8, 256}, {3, 4, 0}, {3, 4, 9}, {3, 4, 16}};
        for(int[] kind : kinds){
            for(int n = -1; n < 6; n++){
                byte[] png = png(rand.random(1, 17), n < 0 ? 12 : rand.random(1, 6), kind[0], kind[1], kind[2], n, rand.chance(0.5));
                String result;
                try{
                    result = result(PixmapIO.readPNG(png));
                }catch(Exception e){
                    result = "\"error\"";
                }
                read.add("[\"" + hex(png) + "\", " + result + "]");
            }
        }
        for(int[] kind : new int[][]{{2, 16, 0}, {6, 16, 0}, {3, 2, 0}, {0, 8, 0}}){
            byte[] png = png(3, 3, kind[0], kind[1], kind[2], 0, false);
            String result;
            try{
                result = result(PixmapIO.readPNG(png));
            }catch(Exception e){
                result = "\"error\"";
            }
            read.add("[\"" + hex(png) + "\", " + result + "]");
        }
        // One with a chunk of a single byte before its data, as an sRGB chunk is.
        byte[] plain = png(3, 3, 6, 8, 0, 0, false);
        java.io.ByteArrayOutputStream srgb = new java.io.ByteArrayOutputStream();
        srgb.write(plain, 0, 33);
        srgb.write(new byte[]{0, 0, 0, 1, 's', 'R', 'G', 'B', 0, (byte)0xae, (byte)0xce, 0x1c, (byte)0xe9});
        srgb.write(plain, 33, plain.length - 33);
        read.add("[\"" + hex(srgb.toByteArray()) + "\", " + result(PixmapIO.readPNG(srgb.toByteArray())) + "]");
        return "{\"written\": " + written + ",\n\"read\": " + read + "}\n";
    }

    static String numbers(int[] list){
        return list == null ? "null" : java.util.Arrays.toString(list);
    }

    static String packed(PixmapPacker packer){
        StringJoiner pages = new StringJoiner(", ", "[", "]");
        for(PixmapPacker.Page page : packer.getPages()){
            StringJoiner rects = new StringJoiner(", ", "[", "]");
            for(ObjectMap.Entry<String, PixmapPacker.PixmapPackerRect> e : page.getRects()){
                PixmapPacker.PixmapPackerRect r = e.value;
                rects.add("[\"" + e.key + "\", " + (int)r.x + ", " + (int)r.y + ", " + (int)r.width + ", " + (int)r.height + ", " + numbers(r.splits) + ", " + numbers(r.pads) + "]");
            }
            pages.add("{\"image\": [" + result(page.getPixmap()) + "], \"rects\": " + rects + "}");
        }
        return pages.toString();
    }

    /** An image with a border of a pixel that says how it splits and what it pads. */
    static Pixmap ninePatch(int width, int height, int seed, int[] marks){
        Pixmap out = image(width, height, seed, 0);
        for(int x = 0; x < width; x++){
            out.setRaw(x, 0, x >= marks[0] && x < marks[1] ? 0x000000ff : 0);
            out.setRaw(x, height - 1, x >= marks[2] && x < marks[3] ? 0x000000ff : 0);
        }
        for(int y = 0; y < height; y++){
            out.setRaw(0, y, y >= marks[4] && y < marks[5] ? 0x000000ff : 0);
            out.setRaw(width - 1, y, y >= marks[6] && y < marks[7] ? 0x000000ff : 0);
        }
        return out;
    }

    static String packers(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int n = 0; n < 16; n++){
            boolean skyline = n % 2 == 1, border = n / 2 % 2 == 1;
            int padding = border ? rand.random(1, 3) : rand.random(0, 2), size = n < 8 ? 64 : 100;
            PixmapPacker packer = new PixmapPacker(size, size + 10, padding, border, skyline ? new PixmapPacker.SkylineStrategy() : new PixmapPacker.GuillotineStrategy());
            StringJoiner steps = new StringJoiner(", ", "[", "]");
            Seq<PixmapRegion> sorted = new Seq<>();
            for(int i = 0; i < 40; i++){
                int kind = rand.random(0, 9);
                int w = rand.random(3, i % 9 == 0 ? 50 : 20), h = rand.random(3, i % 7 == 0 ? 50 : 20), seed = rand.random(0, 9999);
                // Some names come twice, with the size they had or another.
                String name = "r" + rand.random(0, 25);
                if(kind == 0){
                    Rect old = packer.getRect(name);
                    if(old != null){
                        w = (int)old.width;
                        h = (int)old.height;
                    }
                }
                if(kind == 1){
                    packer.pack(name, w, h);
                    steps.add("[1, \"" + name + "\", " + w + ", " + h + "]");
                }else if(kind == 2){
                    int[] marks = rand.chance(0.2) ? new int[8] : new int[]{rand.random(1, w / 2), rand.random(w / 2, w - 1), rand.random(1, w / 2), rand.random(w / 2, w - 1), rand.random(1, h / 2), rand.random(h / 2, h - 1), rand.random(1, h / 2), rand.random(h / 2, h - 1)};
                    if(rand.chance(0.2)) marks[2] = marks[3] = 0;
                    if(rand.chance(0.2)) marks[6] = marks[7] = 0;
                    String error = "null";
                    try{
                        packer.pack(name + ".9", ninePatch(w, h, seed, marks));
                    }catch(RuntimeException e){
                        error = "\"" + e.getMessage() + "\"";
                    }
                    steps.add("[2, \"" + name + ".9\", " + w + ", " + h + ", " + seed + ", " + numbers(marks) + ", " + error + "]");
                }else if(kind == 3){
                    packer.pack(name, new PixmapRegion(image(w + 4, h + 4, seed, 1), 1, 2, w, h), new int[]{1, 2, 3, 4}, new int[]{5, 6, 7, 8});
                    steps.add("[3, \"" + name + "\", " + w + ", " + h + ", " + seed + "]");
                }else if(kind == 4){
                    packer.pack(image(w, h, seed, 1));
                    steps.add("[4, null, " + w + ", " + h + ", " + seed + "]");
                }else{
                    packer.pack(name, image(w, h, seed, 1));
                    steps.add("[5, \"" + name + "\", " + w + ", " + h + ", " + seed + "]");
                }
                sorted.add(new PixmapRegion(packer.getPages().first().image, 0, 0, w, h));
            }
            packer.sort(sorted);
            StringJoiner order = new StringJoiner(", ", "[", "]");
            for(PixmapRegion r : sorted) order.add(r.width + ", " + r.height);
            StringJoiner found = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 26; i++){
                PixmapRegion r = packer.getRegion("r" + i);
                found.add(packer.getPageIndex("r" + i) + (r == null ? ", null" : ", [" + r.x + ", " + r.y + ", " + r.width + ", " + r.height + "]"));
            }
            out.add("{\"skyline\": " + skyline + ", \"border\": " + border + ", \"padding\": " + padding + ", \"size\": " + size + ",\n\"steps\": " + steps
                + ",\n\"pages\": " + packed(packer) + ",\n\"order\": " + order + ",\n\"found\": " + found + "}");
        }
        return out + "\n";
    }

    /** A seed for a sprite's pixels, from its name. */
    static int seed(String name){
        int seed = 0;
        for(int i = 0; i < name.length(); i++) seed = (seed * 31 + name.charAt(i)) % 9973;
        return seed;
    }

    /** What createIcons gives the packer, for all the content, with sprites of the real sizes full of blocks of noise. */
    static String contentIcons() throws Exception{
        sprites();
        ObjectMap<String, Pixmap> images = new ObjectMap<>();
        for(TextureAtlas.AtlasRegion region : Core.atlas.getRegions()){
            Texture texture = region.texture;
            region.pixmapRegion = new PixmapRegion(images.get(texture.toString(), () -> image(texture.width, texture.height, seed(texture.toString()), 1)), region.getX(), region.getY(), region.width, region.height);
        }
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        ContentType[] types = {ContentType.item, ContentType.liquid, ContentType.status, ContentType.sector, ContentType.block, ContentType.unit};
        // All of them first: a shallow liquid takes its icons from other floors' regions.
        for(ContentType type : types){
            for(Content c : Vars.content.getBy(type)){
                // The icons it made of an earlier atlas's regions.
                if(c instanceof Block block) block.resetGeneratedIcons();
                ((UnlockableContent)c).loadIcon();
                c.load();
            }
        }
        // An item with frames, which find an ore's three sprites.
        Item animated = new Item("ore-copper");
        animated.frames = 3;
        animated.transitionFrames = 2;
        for(ContentType type : types){
            for(Content c : Vars.content.getBy(type)){
                UnlockableContent content = (UnlockableContent)c;
                if(content.name.startsWith("vectors-")) continue;
                StringJoiner added = new StringJoiner(", ", "[", "]");
                ObjectSet<String> names = new ObjectSet<>();
                MultiPacker packer = new MultiPacker(false){
                    @Override
                    public boolean has(String name){
                        return names.contains(name);
                    }

                    @Override
                    public void add(PageType page, String name, PixmapRegion region, int[] splits, int[] pads){
                        names.add(name);
                        added.add("[\"" + page + "\", \"" + name + "\", " + result(region.crop()) + "]");
                    }
                };
                content.createIcons(packer);
                String more = "";
                if(content instanceof Block block){
                    more = ", " + block.mapColor.rgba();
                    if(block.teamRegion != null && block.teamRegion.found()){
                        StringJoiner teams = new StringJoiner(", ", "[", "]");
                        for(int i = 0; i < 8; i++) teams.add(regionValue(block.teamRegions[i]));
                        more += ", " + teams;
                    }
                }
                out.add("[\"" + type + "\", \"" + content.name + "\", " + added + more + "]");
            }
        }
        return out + "\n";
    }

    /** A canvas's texture, by what it shows: the CRC-32 of its pixels. */
    static final class Shown extends Texture{
        String shows = "";

        @Override
        public void draw(Pixmap pixmap){
            width = pixmap.width;
            height = pixmap.height;
            shows = crc(bytes(pixmap));
        }

        @Override
        public boolean isDisposed(){
            return false;
        }

        @Override
        public String toString(){
            return shows;
        }
    }

    static String canvases() throws Exception{
        float layer = Draw.z();
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int w = 0; w < 6; w++){
            Groups.clear();
            Tiles tiles = Vars.world.resize(20, 20);
            Vars.world.beginMapLoad();
            tiles.fill();
            for(Tile tile : tiles) tile.setFloor(Blocks.stone.asFloor());
            Vars.world.endMapLoad();
            Block block = w % 2 == 0 ? Blocks.canvas : Blocks.largeCanvas;
            mindustry.world.blocks.logic.CanvasBlock canvas = (mindustry.world.blocks.logic.CanvasBlock)block;
            StringJoiner puts = new StringJoiner(", ", "[", "]");
            Seq<BuildPlan> list = new Seq<>();
            for(int i = 0; i < 60; i++){
                // On a grid, so that many are side by side, and some a tile off it.
                int x = 3 + rand.random(0, 4) * block.size + (rand.chance(0.1) ? 1 : 0), y = 3 + rand.random(0, 4) * block.size;
                if(x > 17 || y > 17 || !free(x, y, block.size)) continue;
                Vars.world.tile(x, y).setBlock(block, Team.sharded, 0);
                mindustry.world.blocks.logic.CanvasBlock.CanvasBuild b = (mindustry.world.blocks.logic.CanvasBlock.CanvasBuild)Vars.world.build(x, y);
                byte[] data = new byte[b.data.length];
                for(int n = 0; n < data.length; n++) data[n] = (byte)rand.random(0, 255);
                b.configureAny(data);
                set(b, "texture", new Shown());
                set(b, "invalidated", true);
                puts.add("[" + x + ", " + y + ", \"" + hex(data) + "\", \"" + hex(b.packPixmap(canvas.makePixmap(data, new Pixmap(canvas.canvasSize, canvas.canvasSize)))) + "\"]");
                BuildPlan plan = new BuildPlan(x, y, 0, block, rand.chance(0.1) ? null : data);
                plan.worldContext = rand.chance(0.15);
                list.add(plan);
            }
            Draw.reset();
            Draw.z(30f);
            boolean displays = Vars.renderer.drawDisplays = w < 4;
            // A server makes no textures.
            Vars.headless = false;
            String buildings = drawn(() -> {
                for(BuildPlan plan : list) Vars.world.build(plan.x, plan.y).draw();
            });
            field(mindustry.world.blocks.logic.CanvasBlock.class, "previewTexture").set(canvas, new Shown());
            Eachable<BuildPlan> query = new mindustry.input.InputHandler.QueryEachable(null, list);
            StringJoiner plans = new StringJoiner(", ", "[", "]");
            for(BuildPlan plan : list) plans.add("[" + (plan.config != null) + ", " + plan.worldContext + "]");
            String planned = drawn(() -> {
                for(BuildPlan plan : list) block.drawPlanRegion(plan, query);
            });
            Vars.headless = true;
            out.add("{\"block\": \"" + block.name + "\", \"displays\": " + displays + ", \"puts\": " + puts + ",\n\"buildings\": " + buildings + ",\n\"plans\": " + plans + ",\n\"planned\": " + planned + "}");
        }
        Draw.reset();
        Draw.z(layer);
        return out + "\n";
    }

    // Fonts. The files are BMFont texts made here, since the vectors can't hold upstream's own fonts.

    static String quote(String s){
        StringBuilder out = new StringBuilder("\"");
        for(char c : s.toCharArray()) out.append(c < 32 || c > 126 || c == '"' || c == '\\' ? String.format("\\u%04x", (int)c) : String.valueOf(c));
        return out.append('"').toString();
    }

    /** The file of the font the buildings' texts are in, before fonts() makes others. */
    static String worldFont;

    /** A font file with the ASCII characters, and most of codes. */
    static String fnt(String codes, boolean missing){
        StringBuilder out = new StringBuilder("info face=\"x\" size=18 padding=1,1,1,1 spacing=1,1\n");
        out.append("common lineHeight=").append(rand.random(16, 24)).append(" base=").append(rand.random(12, 16)).append(" scaleW=512 scaleH=512 pages=1 packed=0\npage id=0 file=\"x.png\"\nchars count=1\n");
        StringBuilder all = new StringBuilder(missing ? "\0" : "");
        for(char c = 32; c < 127; c++) all.append(c);
        for(char c : codes.toCharArray()) if(rand.chance(0.9)) all.append(c);
        for(char c : all.toString().toCharArray()){
            out.append("char id=").append((int)c).append(" x=").append(rand.random(0, 480)).append(" y=").append(rand.random(0, 480)).append(" width=").append(c == ' ' ? 0 : rand.random(2, 24))
                .append(" height=").append(c == ' ' ? 0 : rand.random(3, 24)).append(" xoffset=").append(rand.random(-2, 2)).append(" yoffset=").append(rand.random(0, 8)).append(" xadvance=").append(rand.random(3, 20)).append(" page=0\n");
        }
        out.append("kernings count=40\n");
        for(int i = 0; i < 40; i++) out.append("kerning first=").append(rand.random(33, 126)).append(" second=").append(rand.random(33, 126)).append(" amount=").append(rand.random(-3, 3)).append("\n");
        return out.toString();
    }

    static Font font(String name, String text){
        Fi file = new Fi(new java.io.File(name + ".fnt")){
            @Override
            public java.io.InputStream read(){
                return new java.io.ByteArrayInputStream(text.getBytes(StandardCharsets.UTF_8));
            }
        };
        return new Font(new Font.FontData(file, false), new TextureRegion(new Tex(name, 512, 512)), true);
    }

    static String glyph(Font.Glyph g){
        return "[" + g.id + ", " + g.srcX + ", " + g.srcY + ", " + g.width + ", " + g.height + ", " + g.xoffset + ", " + g.yoffset + ", " + g.xadvance + ", " + g.fixedWidth + ", " + g.page
            + ", " + f(g.u) + ", " + f(g.v) + ", " + f(g.u2) + ", " + f(g.v2) + "]";
    }

    static String region2(TextureRegion region){
        return "[\"" + region.texture + "\", " + f(region.u) + ", " + f(region.v) + ", " + f(region.u2) + ", " + f(region.v2) + ", " + region.width + ", " + region.height + "]";
    }

    /** The names a map of Fonts' has, and each one's value. */
    static String unicodes() throws Exception{
        TreeMap<String, String> out = new TreeMap<>();
        ObjectMap<String, String> strings = (ObjectMap<String, String>)field(mindustry.ui.Fonts.class, "stringIcons").get(null);
        for(String name : strings.keys()) out.put(name, "[" + mindustry.ui.Fonts.getUnicode(name) + ", " + (strings.get(name) == null ? "null" : quote(strings.get(name))) + "]");
        StringJoiner text = new StringJoiner(", ", "{", "}");
        out.forEach((name, value) -> text.add("\"" + name + "\": " + value));
        StringJoiner teams = new StringJoiner(", ", "[", "]");
        for(Team team : Team.baseTeams) teams.add(quote(team.emoji));
        return "{\"names\": " + text + ", \"teams\": " + teams + "}";
    }

    static void clearIcons() throws Exception{
        ((ObjectIntMap<?>)field(mindustry.ui.Fonts.class, "unicodeIcons").get(null)).clear();
        ((IntMap<?>)field(mindustry.ui.Fonts.class, "unicodeToName").get(null)).clear();
        ((ObjectMap<?, ?>)field(mindustry.ui.Fonts.class, "stringIcons").get(null)).clear();
        ((ObjectMap<?, ?>)field(mindustry.ui.Fonts.class, "largeIcons").get(null)).clear();
    }

    /** What each font is loaded with: its name, its file, and its parameter as the loader leaves it for FreeType, twice. */
    static String fontLoads() throws Exception{
        arc.assets.AssetManager before = Core.assets;
        Locale locale = Locale.getDefault();
        // The packer asks for the largest texture.
        GL20 gl = Core.gl;
        Core.gl = (GL20)Proxy.newProxyInstance(GL20.class.getClassLoader(), new Class<?>[]{GL20.class}, (proxy, method, args) -> method.getReturnType() == int.class ? 0 : method.getReturnType() == boolean.class ? false : null);
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        for(float scale : new float[]{1f, 1.5f, 2.25f}){
            arc.assets.loaders.AssetLoader[] loader = {null};
            Seq<Object[]> loads = new Seq<>();
            Core.assets = new arc.assets.AssetManager(){
                @Override
                public <T, P extends arc.assets.AssetLoaderParameters<T>> void setLoader(Class<T> type, String suffix, arc.assets.loaders.AssetLoader<T, P> made){
                    if(type == Font.class) loader[0] = made;
                }

                @Override
                public <T> arc.assets.AssetDescriptor<T> load(String fileName, Class<T> type, arc.assets.AssetLoaderParameters<T> parameter){
                    loads.add(new Object[]{fileName, parameter});
                    return new arc.assets.AssetDescriptor<>(fileName, type, parameter);
                }
            };
            Locale.setDefault(scale == 1f ? Locale.ENGLISH : Locale.JAPANESE);
            Scl.setProduct(scale);
            mindustry.ui.Fonts.loadDefaultFont();
            mindustry.ui.Fonts.loadFonts();
            mindustry.ui.Fonts.loadExtraFonts();
            StringJoiner all = new StringJoiner(",\n", "[", "]");
            for(Object[] load : loads){
                var parameter = (arc.freetype.FreetypeFontLoader.FreeTypeFontLoaderParameter)load[1];
                var p = parameter.fontParameters;
                StringJoiner passes = new StringJoiner(", ");
                for(int pass = 0; pass < 2; pass++){
                    try{
                        ((arc.freetype.FreetypeFontLoader)loader[0]).loadSync(null, (String)load[0], null, parameter);
                        throw new IllegalStateException("there is no manager");
                    }catch(NullPointerException expected){
                    }
                    passes.add("[" + p.size + ", " + p.incremental + ", " + f(p.borderWidth) + ", " + bits(p.borderColor.toFloatBits()) + ", " + p.shadowOffsetX + ", " + p.shadowOffsetY + ", " + bits(p.shadowColor.toFloatBits()) + ", " + p.spaceX + ", " + p.spaceY
                        + ", " + p.fallback.size + ", \"" + p.magFilter + "\", \"" + p.minFilter + "\"]");
                }
                all.add("[\"" + load[0] + "\", \"" + parameter.fontFileName + "\", " + quote(p.characters) + ", " + passes + "]");
            }
            out.add("{\"scale\": " + f(scale) + ", \"japanese\": " + (scale != 1f) + ", \"loads\": " + all + "}");
        }
        Scl.setProduct(1f);
        Core.assets = before;
        Core.gl = gl;
        Locale.setDefault(locale);
        return out.toString();
    }

    static final String[] texts = {"Hello, world!", "two\nlines, and\n\na gap", "", " ", "[accent]Marked[] up [red]red[[", "?", "one more: 12.5%\n", "\uF15C icon \uE802"};

    static final int[] aligns = {Align.center, Align.left, Align.right, Align.top, Align.bottom, Align.topLeft, Align.topRight, Align.bottomLeft, Align.bottomRight};

    /** A unit of the player's, wherever the player is. */
    static final class Mine extends UnitEntity{
        @Override
        public boolean isLocal(){
            return true;
        }
    }

    static String fonts() throws Exception{
        String icons = Iconc.all;
        String[] names = {"def", "outline", "icon", "iconLarge", "logic"};
        StringJoiner files = new StringJoiner(", ", "{", "}");
        for(String name : names){
            String text = fnt(name.equals("logic") ? "" : icons, name.equals("outline"));
            files.add("\"" + name + "\": " + quote(text));
            field(mindustry.ui.Fonts.class, name).set(null, font(name, text));
        }

        // The interface's sprites share the logo's page, as the packer puts them.
        sprites();
        java.io.File folder = new java.io.File("").getAbsoluteFile();
        while(!new java.io.File(folder, "data/upstream/sprites.json").exists()) folder = folder.getParentFile();
        Tex page = new Tex("ui", 64, 64);
        Core.atlas.addRegion("logo", page, 0, 0, 64, 64);
        for(arc.util.serialization.JsonValue s : new arc.util.serialization.JsonReader().parse(new Fi(new java.io.File(folder, "data/upstream/sprites.json")))){
            if(s.getString(1).startsWith("ui/")) Core.atlas.find(s.getString(0)).texture = page;
        }
        clearIcons();
        mindustry.ui.Fonts.loadContentIconsHeadless();
        String headless = unicodes();
        clearIcons();
        mindustry.ui.Fonts.loadContentIcons();
        String client = unicodes();
        StringJoiner glyphs = new StringJoiner(", ", "[", "]"), named = new StringJoiner(", ", "[", "]");
        TreeMap<Integer, String> registered = new TreeMap<>();
        IntMap<String> regionNames = (IntMap<String>)field(mindustry.ui.Fonts.class, "unicodeToName").get(null);
        for(IntMap.Entry<String> entry : regionNames) registered.put(entry.key, entry.value);
        registered.forEach((code, name) -> {
            if(mindustry.ui.Fonts.outline.getData().getGlyph((char)(int)code) != mindustry.ui.Fonts.def.getData().getGlyph((char)(int)code)) throw new IllegalStateException(name);
            glyphs.add(glyph(mindustry.ui.Fonts.def.getData().getGlyph((char)(int)code)));
            named.add("\"" + name + "\"");
        });
        StringJoiner lookups = new StringJoiner(", ", "[", "]");
        for(int code : new int[]{Iconc.cancel, Iconc.warning, 63743, 63742, 7}){
            String name = mindustry.ui.Fonts.unicodeToName(code);
            lookups.add("[" + code + ", " + (name == null ? "null" : "\"" + name + "\"") + "]");
        }
        StringJoiner emoji = new StringJoiner(", ", "{", "}");
        for(ContentType type : ContentType.all){
            for(Content c : Vars.content.getBy(type)){
                if(c instanceof UnlockableContent u && !u.name.startsWith("vectors-") && u.hasEmoji()) emoji.add("\"" + type + " " + u.name + "\": [" + u.emojiChar() + ", " + quote(u.emoji()) + "]");
            }
        }
        StringJoiner formatted = new StringJoiner(", ", "[", "]");
        for(String text : new String[]{"plain", ":copper:", "a :copper: b :warning: c", ":nothing: :duo:", "10:20:30", ":copper", "copper:", "::", ":copper::lead:"}) formatted.add("[" + quote(text) + ", " + quote(UI.formatIcons(text)) + "]");
        StringJoiner times = new StringJoiner(", ", "[", "]");
        for(float ticks : new float[]{0f, 59f, 60f, 599.9f, 600f, 3599f, 3600f, 3661f * 60f, 35999f * 60f, 36000f * 60f, 599f * 60f, -30f}) times.add("[" + f(ticks) + ", \"" + UI.formatTime(ticks) + "\"]");

        // Icons as drawables, and the large ones.
        Icon.load();
        StringJoiner drawables = new StringJoiner(",\n", "[", "]"), large = new StringJoiner(", ", "[", "]");
        for(String name : Iconc.codes.keys().toSeq().sort()){
            for(String full : new String[]{name, name + "Small"}){
                arc.scene.style.TextureRegionDrawable icon = Icon.icons.get(full);
                float x = rand.random(-50f, 50f), y = rand.random(-50f, 50f), w = rand.random(1f, 60f), h = rand.random(1f, 60f);
                if(rand.chance(0.15)) drawables.add("[\"" + full + "\", " + region2(icon.getRegion()) + ", " + f(icon.getMinWidth()) + ", " + f(icon.getMinHeight()) + ", " + f(icon.imageSize()) + ", [" + f(x) + ", " + f(y) + ", " + f(w) + ", " + f(h) + "], "
                    + drawn(() -> icon.draw(x, y, w, h)) + ", " + drawn(() -> icon.draw(x, y, 3f, 4f, w, h, 1.5f, -0.75f, 30f)) + "]");
            }
            large.add("[\"" + name + "\", " + region2(mindustry.ui.Fonts.getLargeIcon(name)) + "]");
        }
        large.add("[\"duo\", " + region2(mindustry.ui.Fonts.getLargeIcon("duo")) + "]");
        Draw.reset();
        Draw.z(0f);

        // Texts in the world.
        StringJoiner written = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 200; i++){
            String text = texts[rand.random(texts.length - 1)];
            float scale = rand.chance(0.5) ? 1f : 1.5f;
            Scl.setProduct(scale);
            mindustry.ui.Fonts.outline.setUseIntegerPositions(rand.chance(0.5));
            boolean pixelate = Vars.renderer.pixelate = rand.chance(0.2);
            float x = rand.random(-100f, 100f), y = rand.random(-100f, 100f), size = rand.random(0.3f, 3f), rotation = rand.chance(0.3) ? 0f : rand.random(-180f, 180f), layer = rand.random(1f, 150f);
            Color color = color();
            int align = aligns[rand.random(aligns.length - 1)], line = aligns[rand.random(aligns.length - 1)], flags = rand.random(0, 31), tx = rand.random(-5, 5), ty = rand.random(-5, 5);
            Block block = Vars.content.blocks().get(rand.random(0, Vars.content.blocks().size - 1));
            while(block.name.startsWith("vectors-")) block = Blocks.duo;
            Block placed = block;
            boolean bool = rand.chance(0.5);
            float camera = Vars.renderer.camerascale = rand.random(1f, 12f);
            float[] width = {0f};
            int kind = i % 8;
            float factor = rand.random(0.5f, 2f);
            Draw.reset();
            Draw.z(5f);
            String out = drawn(() -> {
                switch(kind){
                    case 0 -> Drawf.text(text, x, y, color);
                    case 1 -> Drawf.text(text, x, y, color, size, align);
                    case 2 -> Drawf.text(text, x, y, rotation, color, size, align);
                    case 3 -> width[0] = placed.drawPlaceText(text, tx, ty, bool);
                    case 4 -> width[0] = placed.drawPlaceText(text, tx, ty, color, bool);
                    case 5 -> WorldLabel.drawAt(text, x, y, layer, flags, size, align, line);
                    case 6 -> {
                        MapObjectives.TextMarker marker = new MapObjectives.TextMarker(text, x, y, size, (byte)flags);
                        marker.textAlign = align;
                        marker.lineAlign = line;
                        marker.draw(factor);
                    }
                    case 7 -> {
                        MapObjectives.ShapeTextMarker marker = new MapObjectives.ShapeTextMarker(text, x, y, 6f, rotation, 9f, align);
                        marker.fontSize = size;
                        marker.flags = (byte)flags;
                        marker.lineAlign = line;
                        marker.color = color;
                        marker.draw(factor);
                    }
                }
            });
            written.add("{\"kind\": " + kind + ", \"text\": " + quote(text) + ", \"scl\": " + f(scale) + ", \"integer\": " + mindustry.ui.Fonts.outline.usesIntegerPositions() + ", \"pixelate\": " + pixelate + ", \"numbers\": [" + f(x) + ", " + f(y) + ", " + f(size) + ", " + f(rotation) + ", " + f(layer) + ", " + f(camera) + ", " + f(factor)
                + "], \"color\": " + json('C', color) + ", \"ints\": [" + align + ", " + line + ", " + flags + ", " + tx + ", " + ty + "], \"block\": \"" + placed.name + "\", \"bool\": " + bool + ", \"width\": " + f(width[0]) + ", \"after\": " + f(Draw.z()) + ",\n\"drawn\": " + out + "}");
        }
        Scl.setProduct(1f);
        mindustry.ui.Fonts.outline.setUseIntegerPositions(true);
        Vars.renderer.pixelate = false;

        // How many items a player's unit carries.
        StringJoiner stacks = new StringJoiner(",\n", "[", "]");
        Time.time = 37.5f;
        for(int i = 0; i < 8; i++){
            Mine unit = new Mine();
            unit.setType(i % 2 == 0 ? UnitTypes.dagger : UnitTypes.mega);
            unit.team = Team.sharded;
            unit.set(rand.random(-40f, 40f), rand.random(-40f, 40f));
            unit.rotation = rand.random(0f, 360f);
            unit.stack.set(Items.copper, rand.random(1, 300));
            unit.itemTime = rand.random(0.02f, 1f);
            Mine mine = unit;
            Items.copper.fullIcon = Core.atlas.find("plain");
            mine.type.itemCircleRegion = Core.atlas.find("ring-item");
            Draw.reset();
            Draw.z(5f);
            stacks.add("{\"type\": \"" + mine.type.name + "\", \"at\": [" + f(mine.x) + ", " + f(mine.y) + ", " + f(mine.rotation) + ", " + f(mine.itemTime) + "], \"amount\": " + mine.stack.amount + ",\n\"drawn\": " + drawn(() -> mine.type.drawItems(mine)) + "}");
        }

        // Why a core can't be placed, and when a factory's units start.
        I18NBundle bundle = Core.bundle;
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.setProperties(ObjectMap.of("bar.corefloor", "Needs a [accent]floor", "bar.corereq", "On a core", "bar.noresources", "Too few\nitems", "rules.unitfactoryactivation.objective", "Units in [accent]{0}[]!"));
        StringJoiner reasons = new StringJoiner(",\n", "[", "]");
        Tiles tiles = Vars.world.resize(20, 20);
        Vars.world.beginMapLoad();
        tiles.fill();
        for(Tile tile : tiles) tile.setFloor(Blocks.stone.asFloor());
        Vars.world.endMapLoad();
        Player player = Vars.player;
        Vars.player = Player.create();
        Vars.player.team(Team.sharded);
        Tile held = new Tile(4, 6);
        held.setBlock(Blocks.coreShard, Team.sharded, 0);
        var core = (mindustry.world.blocks.storage.CoreBlock.CoreBuild)held.build;
        for(int i = 0; i < 24; i++){
            Block block = i % 4 == 0 ? Blocks.coreShard : i % 4 == 1 ? Blocks.coreFoundation : Blocks.coreNucleus;
            boolean has = rand.chance(0.7), infinite = Vars.state.rules.infiniteResources = rand.chance(0.2), valid = rand.chance(0.5);
            int amount = rand.chance(0.5) ? 0 : 100000, x = rand.random(-1, 8), y = rand.random(2, 9);
            float cost = Vars.state.rules.buildCostMultiplier = rand.chance(0.2) ? 0f : 1f;
            core.items.clear();
            for(Item item : Vars.content.items()) core.items.set(item, amount);
            Vars.state.teams.unregisterCore(core);
            if(has) Vars.state.teams.registerCore(core);
            Draw.reset();
            Draw.z(5f);
            reasons.add("{\"block\": \"" + block.name + "\", \"at\": [" + x + ", " + y + "], \"core\": " + has + ", \"amount\": " + amount + ", \"infinite\": " + infinite + ", \"cost\": " + f(cost) + ", \"valid\": " + valid + ",\n\"drawn\": " + drawn(() -> block.drawPlace(x, y, 0, valid)) + "}");
        }
        Vars.state.teams.unregisterCore(core);
        Vars.state.rules.infiniteResources = false;
        Vars.state.rules.buildCostMultiplier = 1f;
        StringJoiner factories = new StringJoiner(",\n", "[", "]");
        for(int i = 0; i < 8; i++){
            Block block = i % 2 == 0 ? Blocks.groundFactory : Blocks.additiveReconstructor;
            Building factory = new Building(){
                @Override
                public mindustry.world.meta.BlockStatus status(){
                    return mindustry.world.meta.BlockStatus.inactiveUnitFactory;
                }
            };
            factory.block = block;
            factory.team = Team.sharded;
            factory.tile = new Tile(rand.random(0, 9), rand.random(0, 9));
            float wait = Vars.state.rules.unitFactoryActivationDelay = rand.random(0f, 90000f);
            double tick = Vars.state.tick = rand.random(0, 90000);
            Draw.reset();
            Draw.z(5f);
            factories.add("{\"block\": \"" + block.name + "\", \"at\": [" + factory.tile.x + ", " + factory.tile.y + "], \"wait\": " + f(wait) + ", \"tick\": " + tick + ",\n\"drawn\": " + drawn(factory::drawSelect) + "}");
        }
        Vars.state.rules.unitFactoryActivationDelay = 0f;
        Vars.state.tick = 0;
        Vars.player = player;
        Core.bundle = bundle;

        // The warnings and the disabled mark, which are icons.
        UnitType quiet = new UnitType("vectors-quiet"){
            @Override
            public void draw(Unit unit){
            }
        };
        StringJoiner marks = new StringJoiner(",\n", "[", "]");
        for(int i = 0; i < 6; i++){
            Mine unit = new Mine();
            unit.type = quiet;
            unit.set(rand.random(-40f, 40f), rand.random(-40f, 40f));
            UnitPayload payload = new UnitPayload(unit);
            var deconstructor = (mindustry.world.blocks.payloads.PayloadDeconstructor.PayloadDeconstructorBuild)Blocks.deconstructor.newBuilding();
            deconstructor.block = Blocks.deconstructor;
            deconstructor.team = Team.sharded;
            deconstructor.tile = new Tile(5, 5);
            deconstructor.set(rand.random(-40f, 40f), rand.random(-40f, 40f));
            Time.delta = rand.random(0.5f, 2f);
            deconstructor.overlayTime = i == 0 ? 0f : i == 1 ? 0.01f : rand.random(0.05f, 1f);
            Field overlay = field(UnitPayload.class, "overlayTime");
            overlay.set(payload, deconstructor.overlayTime);
            String start = f(deconstructor.overlayTime);
            Draw.reset();
            Draw.z(5f);
            String drawn = drawn(() -> {
                payload.draw();
                deconstructor.draw();
                deconstructor.drawDisabled();
            });
            marks.add("{\"unit\": [" + f(unit.x) + ", " + f(unit.y) + "], \"building\": [" + f(deconstructor.x) + ", " + f(deconstructor.y) + "], \"delta\": " + f(Time.delta) + ", \"time\": " + start + ", \"after\": [" + f((float)overlay.get(payload)) + ", " + f(deconstructor.overlayTime) + "], \"layer\": " + f(Draw.z()) + ",\n\"drawn\": " + drawn + "}");
        }

        // Labels as things of the world: where they draw, how far they show, and when they end.
        StringJoiner labels = new StringJoiner(",\n", "[", "]");
        for(int i = 0; i < 40; i++){
            int[] ends = {0, 0};
            class Label extends WorldLabel{
                @Override
                public void hide(){
                    ends[0]++;
                }
            }
            Label label = new Label();
            boolean fresh = i == 0;
            if(!fresh){
                label.text = i == 1 ? null : texts[rand.random(texts.length - 1)];
                label.fontSize = rand.random(0.5f, 2f);
                label.z = rand.random(1f, 100f);
                label.flags = (byte)rand.random(15);
                label.duration = i % 4 == 0 ? -1f : i == 5 ? 0f : rand.random(0f, 0.1f);
            }
            label.set(rand.random(-40f, 40f), rand.random(-40f, 40f));
            if(i % 3 == 0) label.expired = () -> ends[1]++;
            Bullet parent = null;
            if(i % 3 == 1){
                parent = Bullet.create();
                parent.set(rand.random(-40f, 40f), rand.random(-40f, 40f));
                label.parent = parent;
            }
            String start = (label.text == null ? "null" : quote(label.text)) + ", [" + f(label.x) + ", " + f(label.y) + ", " + f(label.fontSize) + ", " + f(label.z) + ", " + f(label.duration) + "], " + label.flags + ", " + (parent == null ? "null" : "[" + f(parent.x) + ", " + f(parent.y) + "]") + ", " + (label.expired != null);
            Draw.reset();
            Draw.z(5f);
            String drawn = drawn(label::draw);
            Time.delta = rand.random(0.5f, 3f);
            StringJoiner updates = new StringJoiner(", ", "[", "]");
            for(int n = 0; n < 4; n++){
                label.update();
                updates.add("[" + f(label.duration) + ", " + ends[0] + ", " + ends[1] + "]");
            }
            labels.add("{\"label\": [" + start + "], \"clip\": " + f(label.clipSize()) + ", \"delta\": " + f(Time.delta) + ", \"updates\": " + updates + ",\n\"drawn\": " + drawn + "}");
        }

        // What a processor prints on a display.
        StringJoiner prints = new StringJoiner(",\n", "[", "]");
        Vars.headless = false;
        for(int i = 0; i < 60; i++){
            mindustry.logic.LExecutor exec = new mindustry.logic.LExecutor();
            int before = rand.chance(0.2) ? 1020 : 0;
            for(int n = 0; n < before; n++) exec.graphicsBuffer.add(0L);
            String text = rand.chance(0.1) ? "\n\n" : texts[rand.random(texts.length - 1)] + (rand.chance(0.3) ? "\u00e9\nabc" : "");
            exec.textBuffer.append(text);
            mindustry.logic.LVar x = new mindustry.logic.LVar("x"), y = new mindustry.logic.LVar("y"), a = new mindustry.logic.LVar("a");
            x.setnum(rand.random(-600, 600));
            y.setnum(rand.random(-600, 600));
            a.setnum(aligns[rand.random(aligns.length - 1)]);
            new mindustry.logic.LExecutor.DrawI(mindustry.world.blocks.logic.LogicDisplay.commandPrint, x, y, a, a, a, a).run(exec);
            StringJoiner commands = new StringJoiner(", ", "[", "]");
            for(int n = before; n < exec.graphicsBuffer.size; n++) commands.add("\"" + String.format("%016x", exec.graphicsBuffer.get(n)) + "\"");
            prints.add("[" + before + ", " + quote(text) + ", " + x.numi() + ", " + y.numi() + ", " + a.numi() + ", " + commands + ", " + exec.textBuffer.length() + "]");
        }
        Vars.headless = true;
        return "{\"world\": " + quote(worldFont) + ",\n\"files\": " + files + ",\n\"loads\": " + fontLoads() + ",\n\"headless\": " + headless + ",\n\"client\": " + client + ",\n\"glyphs\": " + glyphs + ",\n\"named\": " + named + ",\n\"lookups\": " + lookups + ",\n\"emoji\": " + emoji
            + ",\n\"formatted\": " + formatted + ",\n\"times\": " + times + ",\n\"drawables\": " + drawables + ",\n\"large\": " + large + ",\n\"texts\": " + written + ",\n\"stacks\": " + stacks + ",\n\"reasons\": " + reasons + ",\n\"factories\": " + factories + ",\n\"marks\": " + marks + ",\n\"labels\": " + labels + ",\n\"prints\": " + prints + "}\n";
    }
}
