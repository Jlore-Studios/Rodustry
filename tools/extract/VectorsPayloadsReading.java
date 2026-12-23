// Rodustry: original file (GPL-3.0).
// What the payloads lane's second reading of the defense blocks asked upstream (docs/lanes/payloads.md), written to
// RODUSTRY_OUT/vectors/payloads-reading.json for tests/core/world/blocks/defense/Reading.spec.luau. VectorsUiStyles makes
// the fonts and the atlas, and VectorsUiScreens takes the steps:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java tools/extract/VectorsPayloadsReading.java
//
// "cases" are what the ammo consumers of two turrets show of themselves: a duo, while one of its items is hidden, and a
// PayloadAmmoTurret fed two blocks and a unit. Their steps: "ammo" feeds the turret the item, the block or (from 1000 on)
// the unit with that id, "held" puts that item in its inventory, and "spent" takes its ammo away. Each tells the
// consumer's efficiency. "others" are the efficiencies of both consumers for a building of another turret that holds the
// same, and "autoTarget" is whether a build tower looks for targets by itself.
package rodustry;

import arc.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.ctype.*;
import mindustry.entities.bullet.*;
import mindustry.game.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.defense.*;
import mindustry.world.blocks.defense.turrets.*;
import mindustry.world.consumers.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.util.*;

import static rodustry.VectorsUiScreens.*;

public class VectorsPayloadsReading{
    static Consume filter(Block block, Class<?> type){
        for(Consume c : block.consumers) if(type.isInstance(c)) return c;
        throw new IllegalStateException(block.name);
    }

    static Case shown(Consume consumer, mindustry.gen.Building build, arc.func.Floatc feed, Runnable spent, Object... steps){
        Case c = new Case();
        c.build = root -> {
            consumer.build(build, root);
            root.add("after");
        };
        c.ops.put("ammo", v -> { feed.get(v); c.told.append(consumer.efficiency(build)); });
        c.ops.put("held", v -> { build.items.set(Vars.content.item((int)v), 5); c.told.append(consumer.efficiency(build)); });
        c.ops.put("spent", v -> { spent.run(); c.told.append(consumer.efficiency(build)); });
        c.steps = steps;
        return c;
    }

    @Test
    public void write() throws Exception{
        record("payloads-reading", new ObjectMap<>(), out -> {
            Vars.state = new mindustry.core.GameState();
            for(Block block : Vars.content.blocks()) icon(block);
            for(UnitType type : Vars.content.units()) icon(type);

            ItemTurret duo = (ItemTurret)Blocks.duo;
            duo.init();
            ItemTurret.ItemTurretBuild fed = duo.new ItemTurretBuild();
            fed.block = duo;
            fed.team = Team.sharded;
            fed.items = new ItemModule();
            Consume items = filter(duo, ConsumeItemFilter.class);

            PayloadAmmoTurret loader = new PayloadAmmoTurret("reading-loader");
            loader.ammo(Blocks.router, new BulletType(), Blocks.duo, new BulletType(), UnitTypes.dagger, new BulletType());
            loader.init();
            PayloadAmmoTurret.PayloadTurretBuild loaded = loader.new PayloadTurretBuild();
            loaded.block = loader;
            loaded.team = Team.sharded;
            loaded.items = new ItemModule();
            Consume payloads = filter(loader, ConsumePayloadFilter.class);

            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            Items.graphite.hidden = true;
            cases.add("\"items\": " + play(shown(items, fed, v -> fed.handleItem(null, Vars.content.item((int)v)), () -> { fed.ammo.clear(); fed.totalAmmo = 0; },
                "act", 0.1, "draw", 0, "act", 1, "act", 1, "held", Items.silicon.id, "act", 0.1, "ammo", Items.copper.id, "act", 0.1, "draw", 0, "ammo", Items.graphite.id, "act", 0.1, "draw", 0,
                "ammo", Items.copper.id, "act", 0.1, "spent", 0, "act", 0.1, "draw", 0)));
            Items.graphite.hidden = false;
            cases.add("\"payloads\": " + play(shown(payloads, loaded, v -> loaded.payloads.add(v < 1000 ? Vars.content.block((int)v) : Vars.content.unit((int)v - 1000)), () -> loaded.payloads.clear(),
                "act", 0.1, "draw", 0, "act", 1, "act", 1, "act", 1, "ammo", Blocks.duo.id, "act", 0.1, "draw", 0, "spent", 0, "ammo", 1000 + UnitTypes.dagger.id, "act", 0.1, "draw", 0, "spent", 0, "act", 0.1)));
            out.add("\"cases\": " + cases);

            fed.handleItem(null, Items.copper);
            loaded.payloads.add(Blocks.router);
            out.add("\"others\": [" + items.efficiency(loaded) + ", " + payloads.efficiency(fed) + "]");

            BuildTurret tower = (BuildTurret)Blocks.buildTower;
            tower.unitType = UnitTypes.block;
            out.add("\"autoTarget\": " + tower.new BuildTurretBuild().shouldAutoTarget());
        });
    }

    static void icon(UnlockableContent content){
        content.uiIcon = Core.atlas.find("made-" + content.name);
        content.localizedName = content.name;
    }
}
