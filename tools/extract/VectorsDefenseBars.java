// Rodustry: original file (GPL-3.0).
// The defense lane's vectors for what the turrets, the projectors and the target dummy show of themselves: their bars,
// and the dummy's settings. Each case is one of VectorsUiScreens', whose host this uses. Written to
// RODUSTRY_OUT/vectors/defense-bars.json for tests/core/world/blocks/defense/DefenseBars.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java \
//     tools/extract/VectorsUiScreens.java tools/extract/VectorsDefenseBars.java
package rodustry;

import arc.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.world.*;
import mindustry.world.blocks.defense.*;
import mindustry.world.blocks.defense.turrets.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsDefenseBars{
    static final String[] texts = {
        "bar.activationtimer", "cab {0}", "bar.activated", "abc", "bar.heatpercent", "a {0} b {1}", "stat.ammo", "bac",
        "bar.boost", "b {0} c", "stat.shieldhealth", "ccab", "bar.dps", "a {0}", "rules.enemyteam", "abba", "stat.flying", "bab",
        "stat.armor", "cc", "stat.resettime", "acca", "unit.seconds", "ba", "stat.hitsize", "aab", "unit.blocks", "caa",
        "bar.regenerationrate", "a {0} c", "ability.stat.cooldown", "cab {0}", "unit.persecond", "bb"};

    static Building made(Block block){
        Building build = block.newBuilding();
        build.block = block;
        build.team = Team.sharded;
        return build;
    }

    /** One bar of a block, by its name. */
    static Table bar(Block block, String name, Building build) throws Exception{
        var field = Block.class.getDeclaredField("barMap");
        field.setAccessible(true);
        block.setBars();
        Func<Building, Bar> bar = ((OrderedMap<String, Func<Building, Bar>>)field.get(block)).get(name);
        Table table = new Table();
        table.add(bar.get(build)).size(200f, 18f);
        return table;
    }

    static Case turrets() throws Exception{
        Case c = new Case();
        ItemTurret items = new ItemTurret("bars-items");
        items.activationTime = 400f;
        items.maxAmmo = 37;
        items.heatRequirement = 7f;
        items.maxHeatEfficiency = 1.7f;
        ItemTurret.ItemTurretBuild build = (ItemTurret.ItemTurretBuild)made(items);
        PayloadAmmoTurret payloads = new PayloadAmmoTurret("bars-payloads");
        payloads.maxAmmo = 23;
        PayloadAmmoTurret.PayloadTurretBuild other = (PayloadAmmoTurret.PayloadTurretBuild)made(payloads);
        payloads.setBars();
        payloads.removeBar("health");
        payloads.removeBar("items");
        payloads.addBar("other", b -> new Bar("abc", Color.sky, () -> 0.5f));
        c.build = root -> {
            try{
                for(String name : new String[]{"activationtimer", "heat", "ammo"}) root.add(bar(items, name, build)).pad(4f).row();
            }catch(Exception e){
                throw new RuntimeException(e);
            }
            root.table(bars -> {
                bars.defaults().height(18f);
                other.displayBars(bars);
                bars.add("ab");
            }).width(300f);
        };
        c.ops.put("activation", v -> build.activationTimer = v);
        c.ops.put("heat", v -> build.heatReq = v);
        c.ops.put("ammo", v -> build.totalAmmo = (int)v);
        c.ops.put("payload", v -> other.totalAmmo = (int)v);
        c.steps = new Object[]{"act", 0.1, "draw", 0, "activation", 399.7, "heat", 3.3, "ammo", 11, "payload", 5, "act", 0.1, "draw", 0, "draw", 0,
            "activation", 60, "heat", 11.4, "ammo", 37, "payload", 23, "act", 0.1, "draw", 0, "activation", 60.5, "heat", 100, "ammo", 3, "payload", 1, "act", 0.1, "draw", 0,
            "activation", 0.2, "heat", 7, "act", 0.1, "draw", 0, "activation", 0, "heat", 0, "ammo", 0, "payload", 0, "act", 0.1, "draw", 0, "draw", 0};
        return c;
    }

    static Case projectors() throws Exception{
        Case c = new Case();
        ForceProjector force = new ForceProjector("bars-force");
        force.shieldHealth = 610f;
        ForceProjector.ForceBuild shield = (ForceProjector.ForceBuild)made(force);
        OverdriveProjector over = new OverdriveProjector("bars-over"), plain = new OverdriveProjector("bars-plain");
        over.speedBoost = 1.7f;
        plain.speedBoost = 2.3f;
        plain.hasBoost = false;
        OverdriveProjector.OverdriveBuild[] fast = {(OverdriveProjector.OverdriveBuild)made(over), (OverdriveProjector.OverdriveBuild)made(plain)};
        c.build = root -> {
            try{
                root.add(bar(force, "shield", shield)).pad(4f).row();
                root.add(bar(over, "boost", fast[0])).pad(4f).row();
                root.add(bar(plain, "boost", fast[1])).pad(4f).row();
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        };
        c.ops.put("buildup", v -> shield.buildup = v);
        c.ops.put("broken", v -> shield.broken = v > 0);
        c.ops.put("phase", v -> shield.phaseHeat = fast[0].phaseHeat = fast[1].phaseHeat = v);
        c.ops.put("efficiency", v -> { for(var f : fast) f.efficiency = v; });
        c.steps = new Object[]{"broken", 0, "act", 0.1, "draw", 0, "buildup", 123.4, "efficiency", 1, "act", 0.1, "draw", 0, "phase", 0.37, "act", 0.1, "draw", 0, "draw", 0,
            "buildup", 700, "phase", 1, "act", 0.1, "draw", 0, "broken", 1, "efficiency", 0, "act", 0.1, "draw", 0, "draw", 0, "broken", 0, "buildup", 0, "efficiency", 0.6, "act", 0.1, "draw", 0};
        return c;
    }

    /** What cools the force projector, the last of its boosters. */
    static Case coolants(){
        Case c = new Case();
        for(Liquid liquid : Vars.content.liquids()){
            liquid.uiIcon = Core.atlas.find("liquid-" + liquid.name);
            liquid.localizedName = liquid.name;
        }
        Block force = Blocks.forceProjector;
        force.init();
        force.setStats();
        c.build = root -> {
            ForceProjector projector = (ForceProjector)force;
            float consumption = projector.coolantConsumption, normal = projector.cooldownNormal;
            // more digits than a text shows, and elements before and after the table
            projector.coolantConsumption = 0.12345f;
            projector.cooldownNormal = 1.23457f;
            root.add("abc");
            root.add("cab");
            force.stats.toMap().get(StatCat.optional).get(Stat.booster).peek().display(root);
            root.add("cc");
            projector.coolantConsumption = consumption;
            projector.cooldownNormal = normal;
        };
        c.steps = new Object[]{"act", 0.1, "draw", 0};
        return c;
    }

    static Case dummy() throws Exception{
        Case c = new Case();
        TargetDummy block = new TargetDummy("bars-dummy");
        TargetDummy.TargetDummyBuild build = new TargetDummyProbe(block, c.told).made();
        TextField[] fields = new TextField[3];
        c.build = root -> {
            try{
                root.add(bar(block, "dps", build)).pad(4f).row();
            }catch(Exception e){
                throw new RuntimeException(e);
            }
            root.table(build::buildConfiguration);
        };
        c.ops.put("hits", v -> { build.time = v; build.total = v * 17.3f; });
        c.ops.put("reset", v -> build.reset = v);
        String[] typed = {"", "0", "12", "99999", "100000", "1.5", "0.05", "0.1", "30", "30.01", "abc", "-3", "1e3", "."};
        for(int i = 0; i < 3; i++){
            int at = i;
            c.ops.put("type" + i, v -> {
                Seq<TextField> found = new Seq<>();
                Core.scene.root.forEach(e -> { if(e instanceof TextField f) found.add(f); });
                TextField f = found.get(at);
                f.setProgrammaticChangeEvents(true);
                f.setText(typed[(int)v]);
                c.told.append(f.isValid()).append(' ');
            });
        }
        Seq<Object> steps = Seq.with("act", 0.1, "draw", 0, "hits", 77, "reset", 13, "act", 0.1, "draw", 0, "hits", 0, "reset", 60, "act", 0.1, "draw", 0, "check", 0, "check", 1, "check", 0, "act", 0.1, "draw", 0);
        c.ops.put("check", v -> {
            Seq<CheckBox> found = new Seq<>();
            Core.scene.root.forEach(e -> { if(e instanceof CheckBox b) found.add(b); });
            found.get((int)v).fireClick();
        });
        for(int i = 0; i < 3; i++) for(int j = 0; j < typed.length; j++) steps.addAll("type" + i, j);
        steps.addAll("act", 0.1, "draw", 0);
        c.steps = steps.toArray(Object.class);
        return c;
    }

    /** A dummy whose building tells what it's configured with. */
    static class TargetDummyProbe{
        final TargetDummy block;
        final StringBuilder told;
        TargetDummyProbe(TargetDummy block, StringBuilder told){
            this.block = block;
            this.told = told;
        }
        TargetDummy.TargetDummyBuild made(){
            TargetDummy.TargetDummyBuild build = block.new TargetDummyBuild(){
                @Override public void configure(Object value){ told.append(Arrays.toString((int[])value)).append(' '); }
            };
            build.block = block;
            build.team = Team.sharded;
            build.unitTeam = Team.crux;
            build.unitArmor = 7.9f;
            build.resetTime = 143f;
            build.dummySize = 13f;
            return build;
        }
    }

    @Test
    public void write() throws Exception{
        ObjectMap<String, String> bundle = new ObjectMap<>();
        for(int i = 0; i < texts.length; i += 2) bundle.put(texts[i], texts[i + 1]);
        record("defense-bars", bundle, VectorsDefenseBars::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        // the fonts are the harness's, which have no digits: a field drops what its font can't show
        for(Font font : new Font[]{Fonts.def, Fonts.outline}) for(char ch : "0123456789.-e".toCharArray()) font.getData().setGlyph(ch, font.getData().getGlyph(ch % 2 == 0 ? 'b' : 'a'));
        Vars.state = new GameState();
        StringJoiner words = new StringJoiner(", ", "{", "}");
        for(int i = 0; i < texts.length; i += 2) words.add(str(texts[i]) + ": " + str(texts[i + 1]));
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        cases.add("\"turrets\": " + play(turrets()));
        cases.add("\"projectors\": " + play(projectors()));
        cases.add("\"coolants\": " + play(coolants()));
        cases.add("\"dummy\": " + play(dummy()));
        out.add("\"cases\": " + cases).add("\"texts\": " + words);
    }
}
