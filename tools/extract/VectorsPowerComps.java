// Rodustry: original file (GPL-3.0).
// The power lane's vectors from its second reading of entities/comp. Written to RODUSTRY_OUT/vectors/comps.json for
// tests/core/entities/comp/CompVectors.spec.luau:
//   "fires"   [x, y, warmup, animation, what a fire draws there, what its lights draw]
//   "liquids" [a block, a liquid, x, y, how much of the liquid's light shows, what the light draws]
//   "names"   [a player's name or null, its color, coloredName()]
// A light's opacity ends as a byte of its color, so half of the first two are floats next to where that byte changes:
// there the rounding of each step shows. The draws are written as VectorsView.java says.
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsPowerComps.java tools/extract/VectorsView.java
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.*;

public class VectorsPowerComps{
    static final Rand rand = new Rand(1010);

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        VectorsView.withContent(() -> {
            TextureAtlas atlas = Core.atlas;
            float time = arc.util.Time.time;
            try{
                VectorsView.sprites();
                String text = "{\n\"fires\": " + fires() + ",\n\"liquids\": " + liquids() + ",\n\"names\": " + names() + "\n}\n";
                java.nio.file.Files.write(dir.resolve("comps.json"), text.getBytes(StandardCharsets.UTF_8));
            }finally{
                Core.atlas = atlas;
                arc.util.Time.time = time;
                Arrays.fill(Fire.regions, null);
            }
        });
    }

    /** A float within 3 steps of value. */
    static float near(float value){
        return Float.intBitsToFloat(Float.floatToRawIntBits(value) + rand.random(-3, 3));
    }

    static String lit() throws Exception{
        return VectorsView.drawn(VectorsView::lights);
    }

    static String fires() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        arc.util.Time.time = 37.5f;
        for(int i = 0; i < 400; i++){
            Fire fire = Fire.create();
            fire.x = rand.random(-20f, 400f);
            fire.y = rand.random(-20f, 400f);
            // The light's byte is 255 * 0.6 * warmup / 20.
            float warmup = i % 2 == 0 ? near(rand.random(1, 153) / 255f / 0.6f * 20f) : rand.random(0f, 25f), animation = rand.random(0f, 45f);
            VectorsView.field(Fire.class, "warmup").setFloat(fire, warmup);
            VectorsView.field(Fire.class, "animation").setFloat(fire, animation);
            Draw.reset();
            Draw.z(30f);
            String drawn = VectorsView.drawn(fire::draw);
            out.add("[" + VectorsView.f(fire.x) + ", " + VectorsView.f(fire.y) + ", " + VectorsView.f(warmup) + ", " + VectorsView.f(animation) + ",\n" + drawn + ", " + lit() + "]");
        }
        Draw.reset();
        return out.toString();
    }

    static String liquids() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Block[] blocks = {Blocks.liquidRouter, Blocks.liquidContainer, Blocks.liquidTank};
        for(int i = 0; i < 300; i++){
            Building b = Building.create();
            b.block = blocks[rand.random(2)];
            b.x = rand.random(-20f, 400f);
            b.y = rand.random(-20f, 400f);
            Liquid liquid = i % 4 < 2 ? Liquids.slag : Liquids.cryofluid;
            float most = liquid.lightColor.a;
            float amount = i % 2 == 0 ? near(rand.random(1, (int)(255 * most)) / 255f / most) : rand.random(0f, 1f);
            b.drawLiquidLight(liquid, amount);
            out.add("[\"" + b.block.name + "\", \"" + liquid.name + "\", " + VectorsView.f(b.x) + ", " + VectorsView.f(b.y) + ", " + VectorsView.f(amount) + ", " + lit() + "]");
        }
        return out.toString();
    }

    static String names(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        String[] names = {"frog", "", null, "[red]a[]b"};
        for(int i = 0; i < 8; i++){
            Player player = Player.create();
            player.name = names[i % 4];
            player.color.set(rand.random(1f), rand.random(1f), rand.random(1f), i < 4 ? 1f : rand.random(1f));
            out.add("[" + (player.name == null ? "null" : "\"" + player.name + "\"") + ", [" + player.color.r + ", " + player.color.g + ", " + player.color.b + ", " + player.color.a + "], \"" + player.coloredName() + "\"]");
        }
        return out.toString();
    }
}
