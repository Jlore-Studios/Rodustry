// Rodustry: original file (GPL-3.0).
// The world lane's vectors for its second reading of graphics/: what a float's rounding decides in it. In Drawf, for each
// kind of dashed line, how many dashes it has and how long they are together; for limitLine, whether there is a line; for spinSprite, squareShadow and
// shadow, the packed color of what they draw. Half of each kind's cases are ones where the same sums in doubles give
// another result, and the rest are random. In FloorRenderer, the first and last chunk that a camera shows, by the line
// upstream has for it (they are locals there), for places where doubles give another. Written to RODUSTRY_OUT/vectors/world-reading.json for
// tests/core/graphics/SecondReadingDrawf.spec.luau and SecondReadingFloor.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsWorldReading.java
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import mindustry.graphics.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.util.*;

public class VectorsWorldReading{
    static final int each = 24, tries = 2_000_000;
    static final Rand rand = new Rand(1223);

    /** Counts the draws, adds up how long the lines are, and keeps the last one's color. */
    static final class Counter extends Batch{
        int draws;
        float length;
        float color;

        @Override
        protected void draw(Texture texture, float[] vertices, int offset, int count){
            draws += count / 24;
            // from the line's second corner to its third, which are NaN for a line between two places that are the same
            float len = Mathf.dst(vertices[offset + 6], vertices[offset + 7], vertices[offset + 12], vertices[offset + 13]);
            if(!Float.isNaN(len)) length += len;
            color = vertices[offset + 2];
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            draws++;
            color = colorPacked;
        }

        @Override
        protected void flush(){
        }
    }

    /** A texture with a size and no image. */
    static final class Tex extends Texture{
        Tex(){
            width = height = 32;
        }

        @Override
        public boolean isDisposed(){
            return false;
        }
    }

    interface Kind{
        /** Draws with these arguments. */
        void draw(float[] a);
    }

    interface Doubles{
        /** What decides, in doubles: the upstream expression with no rounding between its steps. */
        long get(float[] a);
    }

    interface Floats{
        /** The same as upstream works it out. */
        long get(float[] a);
    }

    static Counter counter;

    /** A place with all of a float's digits, which random(min, max) doesn't give near 0. */
    static float place(){
        return rand.random(400f) * (rand.chance(0.5) ? 1 : -1);
    }

    static float[] line(){
        return new float[]{place(), place(), place(), place()};
    }

    static float[] square(){
        return new float[]{place(), place(), rand.random(1, 40) * 8f};
    }

    static long dashes(double x, double y, double x2, double y2){
        return (int)(Math.max(Math.abs(x - x2), Math.abs(y - y2)) / 8 * 2);
    }

    static long dashesf(float x, float y, float x2, float y2){
        return (int)(Math.max(Math.abs(x - x2), Math.abs(y - y2)) / 8 * 2);
    }

    static long color(double alpha){
        return (int)((float)(Mathf.clamp((float)alpha) * 255));
    }

    /** What Draw.getColorAlpha() gives after Draw.alpha(alpha): a color's byte has lost some of it. */
    static float opacity(float alpha){
        Draw.color();
        Draw.alpha(alpha);
        return Draw.getColorAlpha();
    }

    static void kind(StringJoiner out, String name, boolean colors, arc.func.Prov<float[]> args, Kind kind, Doubles doubles, Floats floats){
        StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]");
        int differ = 0, random = 0;
        for(int i = 0; i < tries && (differ < each || random < each); i++){
            float[] a = args.get();
            boolean other = doubles.get(a) != floats.get(a);
            if(other ? differ >= each : random >= each) continue;
            if(other) differ++; else random++;

            Draw.reset();
            counter.draws = 0;
            counter.length = 0f;
            kind.draw(a);
            StringJoiner c = new StringJoiner(", ", "[", "]");
            for(float v : a) c.add(Float.toString(v));
            if(colors){
                c.add(Integer.toUnsignedString(Float.floatToRawIntBits(counter.color)));
            }else{
                c.add(counter.draws + "").add(Float.toString(counter.length));
            }
            cases.add(c.toString());
        }
        out.add("\"" + name + "\": " + cases);
    }

    /** Cameras: position and size along one axis, and FloorRenderer.drawLayer's minx and maxx of a map with 8 chunks. */
    static String floorRange(){
        StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]");
        float pad = 4f;
        int chunkunits = 240, length = 8, min = 0, max = 0;
        for(int i = 0; i < tries * 4 && min + max < 2 * each; i++){
            float width = rand.random(300f, 900f), edge = rand.random(1, 6) * chunkunits;
            boolean low = rand.chance(0.5);
            // a camera whose edge is about a chunk's
            float x = low ? edge + pad + width / 2f : edge - pad - width / 2f;
            for(int steps = rand.random(-2, 2); steps != 0; steps -= Integer.signum(steps)) x = steps > 0 ? Math.nextUp(x) : Math.nextDown(x);

            int minx = Math.max((int)((x - width/2f - pad) / chunkunits), 0),
                maxx = Math.min(Mathf.ceil((x + width/2f + pad) / chunkunits), length);
            double left = ((double)x - width/2.0 - pad) / chunkunits, right = ((double)x + width/2.0 + pad) / chunkunits;
            if(minx != Math.max((int)left, 0) && min < each) min++;
            else if(maxx != Math.min((int)Math.ceil(right), length) && max < each) max++;
            else continue;
            cases.add("[" + x + ", " + width + ", " + minx + ", " + maxx + "]");
        }
        return cases.toString();
    }

    @Test
    public void write() throws Exception{
        String to = System.getenv("RODUSTRY_OUT");
        if(to == null) return;
        Core.batch = counter = new Counter();
        Core.atlas = new TextureAtlas();
        for(String name : new String[]{"error", "white", "circle-shadow", "square-shadow"}){
            Core.atlas.addRegion(name, new Tex(), 0, 0, 32, 32);
        }
        Core.atlas.setErrorRegion("error");
        TextureRegion region = Core.atlas.find("white");
        Color color = Color.white;

        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        kind(out, "dashLine", false, VectorsWorldReading::line, a -> Drawf.dashLine(color, a[0], a[1], a[2], a[3]),
            a -> dashes(a[0], a[1], a[2], a[3]), a -> dashesf(a[0], a[1], a[2], a[3]));
        kind(out, "dashLineBasic", false, VectorsWorldReading::line, a -> Drawf.dashLineBasic(a[0], a[1], a[2], a[3]),
            a -> dashes(a[0], a[1], a[2], a[3]), a -> dashesf(a[0], a[1], a[2], a[3]));
        kind(out, "dashLineDst", false, VectorsWorldReading::line, a -> Drawf.dashLineDst(color, a[0], a[1], a[2], a[3]),
            a -> (int)(Mathf.dst(a[0], a[1], a[2], a[3]) / 8.0 * 1.6), a -> (int)(Mathf.dst(a[0], a[1], a[2], a[3]) / 8 * 1.6f));
        // a side of a square, whose ends are sums too
        Doubles side = a -> {
            double x = a[0] - a[2] / 2.0;
            return dashes(x, 0, x + a[2], 0);
        };
        Floats sidef = a -> {
            float x = a[0] - a[2] / 2f;
            return dashesf(x, 0, x + a[2], 0);
        };
        kind(out, "dashSquare", false, VectorsWorldReading::square, a -> Drawf.dashSquare(color, a[0], a[1], a[2]), side, sidef);
        kind(out, "dashSquareBasic", false, VectorsWorldReading::square, a -> Drawf.dashSquareBasic(a[0], a[1], a[2]), side, sidef);
        // x, y, how far along x the other end is, and the two lengths
        kind(out, "limitLine", false, () -> {
            float len1 = rand.random(1f, 60f), len2 = rand.random(1f, 60f);
            return new float[]{0f, 0f, len1 + len2 + rand.random(-1, 1) * Math.ulp(len1 + len2), len1, len2};
        }, a -> Drawf.limitLine(new Vec2(a[0], a[1]), new Vec2(a[2], a[1]), a[3], a[4], color),
            a -> a[2] * a[2] < (float)(((double)a[3] + a[4]) * ((double)a[3] + a[4])) ? 1 : 0,
            a -> a[2] * a[2] < (a[3] + a[4]) * (a[3] + a[4]) ? 1 : 0);
        // an angle, and the opacity it is drawn at
        kind(out, "spinSprite", true, () -> new float[]{rand.random(0f, 360f), rand.random(1, 127) * 2 / 255f}, a -> {
            Draw.alpha(a[1]);
            Drawf.spinSprite(region, 0f, 0f, a[0]);
            // the last sprite's: the opacity is put back after it
        }, a -> color(Mathf.mod(a[0], 90f) / 90.0 * opacity(a[1])), a -> color(Mathf.mod(a[0], 90f) / 90f * opacity(a[1])));
        kind(out, "squareShadow", true, () -> new float[]{rand.random(0f, 1f)}, a -> Drawf.squareShadow(0f, 0f, 8f, a[0]),
            a -> color(0.4 * a[0]), a -> color(0.4f * a[0]));
        kind(out, "shadow", true, () -> new float[]{rand.random(0f, 1f)}, a -> Drawf.shadow(0f, 0f, 8f, a[0]),
            a -> color(0.4 * a[0]), a -> color(0.4f * a[0]));

        out.add("\"floorRange\": " + floorRange());

        java.nio.file.Path dir = java.nio.file.Path.of(to, "vectors");
        java.nio.file.Files.createDirectories(dir);
        java.nio.file.Files.write(dir.resolve("world-reading.json"), out.toString().getBytes(StandardCharsets.UTF_8));
    }
}
