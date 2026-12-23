// Rodustry: original file (GPL-3.0).
// The power lane's vectors from its second reading of entities. Written to RODUSTRY_OUT/vectors/entityreading.json for
// tests/core/entities/SecondReading.spec.luau:
//   "ids"      [the last ID, the ID checkNextId gets, the last ID then]
//   "filters"  [the entity whose filter call removes one, the one it removes, the entities update(filter) updated]
//   "runs"     [whether the group is cleared, how many of the runs its entity scheduled in fixedUpdate then ran]
//   "rays"     [a radius, how many rays Damage.tileDamage casts in it, a hash of where they end]
//   "lights"   [an effect class, its fields, the container's time, what its light draws]
//   "spawners" [an EffectSpawnerPart's fields, its params, the seed, [x, y, rotation] of each effect it makes]
// A light's opacity ends as a byte of its color, so the opacities are floats next to where that byte changes: there the
// rounding of each step shows. The draws are written as VectorsView.java says.
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsPowerEntities.java tools/extract/VectorsView.java
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.entities.*;
import mindustry.entities.effect.*;
import mindustry.entities.part.*;
import mindustry.gen.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.*;

public class VectorsPowerEntities{
    static final Rand rand = new Rand(1111);

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        VectorsView.withContent(() -> {
            float time = Time.time, delta = Time.delta;
            Graphics graphics = Core.graphics;
            try{
                String text = "{\n\"ids\": " + ids() + ",\n\"filters\": " + filters() + ",\n\"runs\": " + runs() + ",\n\"rays\": " + rays()
                    + ",\n\"lights\": " + lights() + ",\n\"spawners\": " + spawners() + "\n}\n";
                java.nio.file.Files.write(dir.resolve("entityreading.json"), text.getBytes(StandardCharsets.UTF_8));
            }finally{
                Core.graphics = graphics;
                Time.time = time;
                Time.delta = delta;
                Vars.headless = true;
            }
        });
    }

    /** A float within 3 steps of value. */
    static float near(float value){
        return Float.intBitsToFloat(Float.floatToRawIntBits(value) + rand.random(-3, 3));
    }

    static String ids() throws Exception{
        StringJoiner out = new StringJoiner(", ", "[", "]");
        Field last = VectorsView.field(EntityGroup.class, "lastId");
        int before = last.getInt(null);
        int[][] cases = {{0, 0}, {5, 3}, {5, 5}, {5, 90}, {7, -4}, {7, Integer.MAX_VALUE - 1}, {7, Integer.MAX_VALUE}, {0, Integer.MIN_VALUE}};
        for(int[] c : cases){
            last.setInt(null, c[0]);
            EntityGroup.checkNextId(c[1]);
            out.add("[" + c[0] + ", " + c[1] + ", " + last.getInt(null) + "]");
        }
        last.setInt(null, before);
        return out.toString();
    }

    /** An entity that only has an ID and runs update. */
    static Entityc entity(int id, Runnable update){
        return (Entityc)Proxy.newProxyInstance(VectorsPowerEntities.class.getClassLoader(), new Class<?>[]{Entityc.class}, (self, method, args) -> {
            switch(method.getName()){
                case "id": return id;
                case "update": update.run(); return null;
                case "remove": return null;
                case "hashCode": return id;
                case "equals": return self == args[0];
                default: throw new UnsupportedOperationException(method.getName());
            }
        });
    }

    static String filters(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        int[][] cases = {{2, 2}, {5, 5}, {3, 1}, {1, 4}, {4, 0}, {2, 3}};
        for(int[] c : cases){
            EntityGroup<Entityc> group = new EntityGroup<>(Entityc.class, false, false);
            StringJoiner updated = new StringJoiner(", ", "[", "]");
            Entityc[] all = new Entityc[6];
            for(int i = 0; i < 6; i++){
                int id = i;
                all[i] = entity(i, () -> updated.add(id + ""));
                group.add(all[i]);
            }
            boolean[] done = {false};
            group.update(e -> {
                if(e == all[c[0]] && !done[0]){
                    done[0] = true;
                    group.remove(all[c[1]]);
                }
                return true;
            });
            out.add("[" + c[0] + ", " + c[1] + ", " + updated + "]");
        }
        return out.toString();
    }

    static String runs(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        long[] frame = {0};
        Core.graphics = new MockGraphics(){
            @Override
            public long getFrameId(){
                return frame[0];
            }

            @Override
            public float getDeltaTime(){
                return 1f / 60f + 0.0001f;
            }
        };
        for(boolean clear : new boolean[]{false, true}){
            EntityGroup<Entityc> group = new EntityGroup<>(Entityc.class, false, false);
            int[] count = {0};
            for(int i = 0; i < 3; i++) group.add(entity(i, () -> Time.run(4f, () -> count[0]++)));
            group.fixedUpdate(60);
            group.fixedUpdate(60);
            if(clear){
                group.clear();
            }else{
                for(Entityc e : group.copy()) group.remove(e);
            }
            for(int i = 0; i < 10; i++) group.fixedUpdate(60);
            out.add("[" + clear + ", " + count[0] + "]");
        }
        return out.toString();
    }

    static String rays(){
        StringJoiner out = new StringJoiner(", ", "[\n", "\n]");
        for(int n = 1; n <= 1200; n++){
            // The sizes explosions have, in steps of an eighth, and others.
            float radius = n <= 800 ? n / 8f : rand.random(0.1f, 100f);
            int rays = Mathf.ceil(radius * 2 * Mathf.pi);
            double spacing = Math.PI * 2.0 / rays;
            int hash = 0;
            for(int i = 0; i <= rays; i++){
                hash = hash * 31 + (int)(Math.cos(spacing * i) * radius);
                hash = hash * 31 + (int)(Math.sin(spacing * i) * radius);
            }
            out.add("[" + VectorsView.f(radius) + ", " + rays + ", " + hash + "]");
        }
        return out.toString();
    }

    static Color color(){
        return new Color(rand.random(1f), rand.random(1f), rand.random(1f), rand.random(0.2f, 1f));
    }

    static String json(Color c){
        return "[" + VectorsView.f(c.r) + ", " + VectorsView.f(c.g) + ", " + VectorsView.f(c.b) + ", " + VectorsView.f(c.a) + "]";
    }

    /** An opacity that, times by, is next to an even byte. */
    static float opacity(float by){
        return near(rand.random(1, (int)(127 * by)) * 2 / 255f / by);
    }

    static String lights() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 600; i++){
            Color color = color(), light = color();
            float time = rand.random(0f, 20f), lifetime = 25f;
            // The alpha Draw.getColorAlpha() gives back.
            Draw.color(color);
            float alpha = Draw.getColorAlpha();
            Draw.reset();
            Effect effect;
            String fields;
            if(i % 3 == 0){
                ParticleEffect p = new ParticleEffect();
                p.colorFrom = p.colorTo = color;
                p.lightColor = light;
                p.particles = 1;
                p.line = i % 2 == 0;
                p.lightOpacity = opacity(alpha);
                effect = p;
                fields = "{\"particles\": 1, \"line\": " + p.line + ", \"lightOpacity\": " + VectorsView.f(p.lightOpacity);
            }else if(i % 3 == 1){
                TriangleEffect t = new TriangleEffect();
                t.colorFrom = t.colorTo = color;
                t.lightColor = light;
                t.lightOpacityFrom = t.lightOpacityTo = opacity(alpha);
                effect = t;
                fields = "{\"lightOpacityFrom\": " + VectorsView.f(t.lightOpacityFrom) + ", \"lightOpacityTo\": " + VectorsView.f(t.lightOpacityTo);
            }else{
                WaveEffect w = new WaveEffect();
                w.colorFrom = w.colorTo = color;
                w.lightColor = light;
                w.sizeFrom = 5f;
                w.lightOpacity = opacity(1f - time / lifetime);
                effect = w;
                fields = "{\"sizeFrom\": 5, \"lightOpacity\": " + VectorsView.f(w.lightOpacity);
            }
            fields += ", \"colorFrom\": " + json(color) + ", \"colorTo\": " + json(color) + ", \"lightColor\": " + json(light) + "}";
            effect.init();
            Effect.EffectContainer e = new Effect.EffectContainer();
            e.set(i, Color.white, time, lifetime, 0f, 0f, 0f, null);
            Draw.z(110f);
            VectorsView.drawn(() -> effect.render(e));
            Draw.reset();
            out.add("[\"" + effect.getClass().getSimpleName() + "\", " + fields + ", " + VectorsView.f(time) + ",\n" + VectorsView.drawn(VectorsView::lights) + "]");
        }
        return out.toString();
    }

    static String spawners() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Core.camera.position.set(0f, 0f);
        Core.camera.width = Core.camera.height = 1000f;
        Time.delta = 1f;
        for(int i = 0; i < 200; i++){
            EffectSpawnerPart part = new EffectSpawnerPart();
            float[] v = new float[9];
            for(int k = 0; k < 9; k++) v[k] = k < 2 ? rand.random(-20f, 20f) : k < 4 ? rand.random(0f, 15f) : k == 4 ? rand.random(-180f, 180f) : k == 5 ? rand.random(-90f, 90f) : k == 6 ? rand.random(0f, 45f) : rand.random(-90f, 90f);
            part.x = v[0];
            part.y = v[1];
            part.width = v[2];
            part.height = v[3];
            part.rotation = v[4];
            part.effectRot = v[5];
            part.effectRandRot = v[6];
            part.mirror = i % 2 == 0;
            part.useProgress = false;
            part.effectChance = 1f;
            part.effectInterval = i % 3 == 0 ? 0.75f : 0f;
            DrawPart.PartParams p = new DrawPart.PartParams();
            float rotation = rand.random(0f, 360f);
            p.set(1f, 0f, 0f, 0f, 0f, 0f, v[7], v[8], rotation);
            Groups.clear();
            Vars.headless = false;
            Mathf.rand.setSeed(i);
            part.draw(p);
            Vars.headless = true;
            StringJoiner made = new StringJoiner(", ", "[", "]");
            for(EffectState s : Groups.effect) made.add("[" + VectorsView.f(s.x) + ", " + VectorsView.f(s.y) + ", " + VectorsView.f(s.rotation) + "]");
            out.add("[{\"x\": " + VectorsView.f(v[0]) + ", \"y\": " + VectorsView.f(v[1]) + ", \"width\": " + VectorsView.f(v[2]) + ", \"height\": " + VectorsView.f(v[3])
                + ", \"rotation\": " + VectorsView.f(v[4]) + ", \"effectRot\": " + VectorsView.f(v[5]) + ", \"effectRandRot\": " + VectorsView.f(v[6])
                + ", \"mirror\": " + part.mirror + ", \"effectInterval\": " + VectorsView.f(part.effectInterval) + "}, [" + VectorsView.f(v[7]) + ", " + VectorsView.f(v[8]) + ", " + VectorsView.f(rotation) + "], " + i + ", " + made + "]");
            Groups.clear();
        }
        return out.toString();
    }
}
