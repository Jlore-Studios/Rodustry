// Rodustry: original file (GPL-3.0).
// The maps lane's vectors for what the map filters do beyond the tiles of filters.json (docs/LANES.md): the scripts a
// LogicFilter runs over a world, the line a MirrorFilter draws over the editor's preview, and the blocks that the
// options offer on a client. Written to RODUSTRY_OUT/vectors/filterdraws.json, for
// tests/core/maps/filters/FilterDraws.spec.luau. What is drawn is written as VectorsView does, which has the atlas.
package rodustry;

import arc.*;
import arc.func.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.scene.style.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.game.*;
import mindustry.maps.filters.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.*;

public class VectorsMapsFilters{
    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);
        VectorsView.withContent(() -> {
            String text = "{\"logic\": " + logic() + ",\n\"mirror\": " + mirror() + ",\n\"predicates\": " + predicates() + "}\n";
            Files.write(dir.resolve("filterdraws.json"), text.getBytes(StandardCharsets.UTF_8));
        });
    }

    /** A LogicFilter, whose limit is this much lower, on a stone world of this size. */
    static String logic(String code, boolean loop, int limit, int w, int h){
        Vars.state.rules = new Rules();
        Vars.world.setGenerating(true);
        Tiles tiles = Vars.world.resize(w, h);
        for(int i = 0; i < w * h; i++) tiles.seti(i, new Tile(i % w, i / w, Blocks.stone, Blocks.air, Blocks.air));
        LogicFilter filter = new LogicFilter();
        filter.code = code;
        filter.loop = loop;
        LogicFilter.maxInstructionsExecution = limit;
        filter.apply(tiles, new GenerateFilter.GenerateInput());
        VectorsMaps.Palette p = new VectorsMaps.Palette();
        String after = VectorsMaps.layers(p, tiles);
        Vars.world.setGenerating(false);
        return "{\"code\": " + (code == null ? "null" : VectorsMaps.quote(code.replace("\n", "|"))) + ", \"loop\": " + loop + ", \"limit\": " + limit
            + ", \"w\": " + w + ", \"h\": " + h + ", \"palette\": " + p.json() + ", " + after + "}";
    }

    static String logic(){
        int limit = LogicFilter.maxInstructionsExecution;
        // every tile, as the map's size says: ore on a diagonal, sand on the rest, walls along the last column
        String fill = String.join("\n",
            "set y 0", "set x 0",
            "op equal diagonal x y", "jump 6 notEqual diagonal true",
            "setblock ore @ore-copper x y @derelict 0", "jump 7 always 0 0",
            "setblock floor @sand-floor x y @derelict 0",
            "op sub last @mapw 1", "jump 10 notEqual x last",
            "setblock block @stone-wall x y @derelict 0",
            "op add x x 1", "jump 2 lessThan x @mapw",
            "op add y y 1", "jump 1 lessThan y @maph");
        // one tile a run: a program that isn't looped ends after its last instruction
        String step = String.join("\n", "setblock floor @ice n 0 @derelict 0", "op add n n 1");
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        out.add(logic(null, false, limit, 4, 3));
        out.add(logic("", true, limit, 4, 3));
        out.add(logic("not an instruction", false, limit, 4, 3));
        out.add(logic(fill, false, limit, 9, 6));
        out.add(logic(fill, false, limit, 5, 8));
        out.add(logic(fill, false, 60, 9, 6));
        out.add(logic(step, false, limit, 9, 2));
        out.add(logic(step, true, 7, 9, 2));
        out.add(logic(step, true, 8, 9, 2));
        out.add(logic(step + "\nstop", true, 400, 9, 2));
        LogicFilter.maxInstructionsExecution = limit;
        return out.toString();
    }

    static TextureRegionDrawable drawable(int w, int h){
        TextureRegionDrawable drawable = new TextureRegionDrawable(Core.atlas.find("white"));
        drawable.setMinWidth(w);
        drawable.setMinHeight(h);
        return drawable;
    }

    static String mirror() throws Exception{
        Rand rand = new Rand(91);
        Field axisX = MirrorFilter.class.getDeclaredField("axisX"), axisY = MirrorFilter.class.getDeclaredField("axisY"),
            angle = MirrorFilter.class.getDeclaredField("angle");
        for(Field f : new Field[]{axisX, axisY, angle}) f.setAccessible(true);
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 40; i++){
            float scl = i % 3 == 0 ? 1f : rand.random(0.5f, 2.5f);
            int w = rand.random(20, 500), h = i % 5 == 0 ? w : rand.random(20, 500);
            float x = rand.range(300f), y = rand.range(300f), width = rand.random(50f, 700f), height = rand.random(50f, 700f);
            if(i == 7) width = 0f;
            if(i == 8) height = 0f;
            MirrorFilter filter = new MirrorFilter();
            if(i > 0){
                angle.setInt(filter, rand.random(0, 24) * 15);
                axisX.setFloat(filter, rand.random(-0.2f, 1.2f));
                axisY.setFloat(filter, rand.random(-0.2f, 1.2f));
            }
            Scl.setProduct(scl);
            Image image = new Image(i == 9 ? null : drawable(w, h));
            image.setBounds(x, y, width, height);
            Rect rect = new Rect(1f, 2f, 3f, 4f);
            MirrorFilter.getDrawRect(image, rect);
            Draw.color(1f, 0.5f, 0.25f, 0.5f);
            filter.draw(image);
            out.add("{\"scl\": " + VectorsMaps.bits(scl) + ", \"w\": " + w + ", \"h\": " + h + ", \"none\": " + (i == 9) + ", \"image\": [" + VectorsMaps.bits(x) + ", "
                + VectorsMaps.bits(y) + ", " + VectorsMaps.bits(width) + ", " + VectorsMaps.bits(height) + "], \"angle\": " + angle.getInt(filter)
                + ", \"axisX\": " + VectorsMaps.bits(axisX.getFloat(filter)) + ", \"axisY\": " + VectorsMaps.bits(axisY.getFloat(filter)) + ", \"rect\": ["
                + VectorsMaps.bits(rect.x) + ", " + VectorsMaps.bits(rect.y) + ", " + VectorsMaps.bits(rect.width) + ", " + VectorsMaps.bits(rect.height)
                + "], \"drawn\": " + VectorsView.take() + "}");
        }
        Scl.setProduct(1f);
        Draw.reset();
        return out.toString();
    }

    /** The blocks each option's filter takes on a client whose atlas has the icons of two blocks in three. */
    @SuppressWarnings("unchecked")
    static String predicates() throws Exception{
        for(Block b : Vars.content.blocks()) b.fullIcon = b.id % 3 == 0 ? Core.atlas.find("nothing-has-this-name") : Core.atlas.find("white");
        Vars.headless = false;
        StringJoiner out = new StringJoiner(",\n", "{", "}");
        for(Field field : FilterOption.class.getFields()){
            if(!Modifier.isStatic(field.getModifiers())) continue;
            StringJoiner names = new StringJoiner(", ", "[", "]");
            for(Block b : Vars.content.blocks()){
                if(((Boolf<Block>)field.get(null)).get(b)) names.add(VectorsMaps.quote(b.name));
            }
            out.add(VectorsMaps.quote(field.getName()) + ": " + names);
        }
        Vars.headless = true;
        return out.toString();
    }
}
