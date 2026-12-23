// Rodustry: original file (GPL-3.0).
// The saves lane's vectors for its second reading of world/, what a player sees: the config of a processor, in the table
// that the game gives it, and the stats of thermal generators whose numbers a float rounds at every step. Each case is
// one of VectorsUiScreens', whose host this uses. Written to RODUSTRY_OUT/vectors/saves-reading-ui.json for
// tests/core/world/SecondReadingUi.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java \
//     tools/extract/VectorsUiScreens.java tools/extract/VectorsSavesReadingUi.java
package rodustry;

import arc.graphics.g2d.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.world.*;
import mindustry.world.blocks.logic.*;
import mindustry.world.blocks.power.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsSavesReadingUi{
    static final String[] texts = {"unit.powersecond", "a", "unit.persecond", "b", "unit.billions", "b", "unit.millions", "m", "unit.thousands", "k"};

    static Case processor(){
        Case c = new Case();
        LogicBlock block = new LogicBlock("reading-processor");
        Building build = block.new LogicBuild(){
            @Override public void showEditDialog(){ c.told.append("edit"); }
        };
        build.block = block;
        build.team = Team.sharded;
        c.build = build::buildConfiguration;
        c.steps = new Object[]{"act", 0.1, "draw", 0, "click", 1, "act", 0.1, "draw", 0};
        return c;
    }

    static final float[][] thermals = {{0.01f, 0.01f, 7f / 60f, 3}, {0.02f, 0.01f, 7f / 60f, 5}, {1.8f, 1f, 5f / 9f / 60f, 3}, {0.3f, 0.7f, 0.1f, 2}};

    static Case stats(){
        Case c = new Case();
        c.build = root -> {
            for(int i = 0; i < thermals.length; i++){
                float[] of = thermals[i];
                ThermalGenerator block = new ThermalGenerator("reading-thermal-" + i);
                block.powerProduction = of[0];
                block.displayEfficiencyScale = of[1];
                block.outputLiquid = new LiquidStack(Liquids.water, of[2]);
                block.size = (int)of[3];
                block.setStats();
                for(Stat stat : new Stat[]{block.generationType, Stat.output}){
                    for(StatValue value : block.stats.toMap().get(stat.category).get(stat)) root.table(value::display);
                }
                root.row();
            }
        };
        c.steps = new Object[]{"act", 0.1, "draw", 0};
        return c;
    }

    @Test
    public void write() throws Exception{
        ObjectMap<String, String> bundle = new ObjectMap<>();
        for(int i = 0; i < texts.length; i += 2) bundle.put(texts[i], texts[i + 1]);
        record("saves-reading-ui", bundle, VectorsSavesReadingUi::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        // the fonts are the harness's, which have no digits: each gets a glyph as wide as no other's
        for(Font font : new Font[]{Fonts.def, Fonts.outline}) for(char ch : "0123456789.-/".toCharArray()) font.getData().setGlyph(ch, font.getData().getGlyph(ch % 2 == 0 ? 'b' : 'a'));
        Vars.state = new GameState();
        for(Liquid liquid : Vars.content.liquids()){
            liquid.uiIcon = arc.Core.atlas.find("liquid-" + liquid.name);
            liquid.localizedName = liquid.name;
        }
        StringJoiner words = new StringJoiner(", ", "{", "}");
        for(int i = 0; i < texts.length; i += 2) words.add(str(texts[i]) + ": " + str(texts[i + 1]));
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        cases.add("\"processor\": " + play(processor()));
        cases.add("\"stats\": " + play(stats()));
        out.add("\"cases\": " + cases).add("\"texts\": " + words);
    }
}
