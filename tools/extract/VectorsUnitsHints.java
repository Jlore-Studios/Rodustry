// Rodustry: original file (GPL-3.0).
// The units lane's vectors for mindustry.ui.fragments.HintsFragment: a game whose parts change one at a time, and after
// each change which hints are valid, shown and complete, what the fragment shows and which hints it has left. Written to
// RODUSTRY_OUT/vectors/units-hints.json for tests/core/ui/fragments/HintsFragment.spec.luau, whose ops are these. The
// steps are VectorsUiScreens', the shorter trees VectorsUnitsFragments':
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java tools/extract/VectorsUnitsScreens.java tools/extract/VectorsUnitsFragments.java tools/extract/VectorsUnitsHints.java
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.input.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.ui.*;
import arc.struct.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.ai.types.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.EventType.*;
import mindustry.game.*;
import mindustry.game.Teams.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.type.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import mindustry.ui.fragments.HintsFragment.*;
import mindustry.world.*;
import mindustry.world.blocks.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.blocks.storage.CoreBlock.*;
import mindustry.world.meta.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;
import static rodustry.VectorsUnitsFragments.*;

public class VectorsUnitsHints{
    static boolean active, connected, cutscene, planetShown, contentShown, zone;
    static int axis, tap, release, down, played, flags;

    // stand-ins, made without their constructors
    static class Drawn extends Renderer{ @Override public boolean isCutscene(){ return cutscene; } }
    static class Planet2 extends PlanetDialog{ @Override public boolean isShown(){ return planetShown; } }
    static class Content2 extends ContentInfoDialog{ @Override public boolean isShown(){ return contentShown; } }
    static class Saves2 extends Saves{ @Override public long getTotalPlaytime(){ return played; } }
    static class Input2 extends DesktopInput{ }

    /** Keys that are down, tapped or released: the number of one of a list of bindings, from 1. */
    static class Keys extends MockInput{
        static boolean nth(int n, KeyBind key, KeyBind... of){ return n > 0 && n <= of.length && of[n - 1] == key; }
        @Override public float axis(KeyCode key){ return axis == 3 && key == KeyCode.scroll ? 1f : 0f; }
        @Override public float axis(KeyBind key){ return nth(axis, key, Binding.moveX, Binding.moveY) ? -1f : 0f; }
        @Override public boolean keyTap(KeyBind key){ return nth(tap, key, Binding.pause, Binding.pick); }
        @Override public boolean keyRelease(KeyBind key){ return nth(release, key, Binding.schematicSelect, Binding.diagonalPlacement); }
        @Override public boolean keyDown(KeyBind key){ return nth(down, key, Binding.boost, Binding.rebuildSelect); }
        @Override public int mouseX(){ return 20; }
        @Override public int mouseY(){ return 30; }
    }

    static Unit unit(UnitType type){
        Unit unit = type.create(Team.sharded);
        unit.spawnedByCore = true;
        unit.add();
        return unit;
    }

    static Sector plain(Planet planet, int skip){
        for(Sector s : planet.sectors) if(s.preset == null && skip-- == 0) return s;
        throw new IllegalStateException();
    }

    static Case hints(int seed) throws Exception{
        Case c = fragment();
        java.util.Random rand = new java.util.Random(seed);
        active = connected = cutscene = planetShown = contentShown = zone = false;
        axis = tap = release = down = flags = 0;
        played = 9000;
        Vars.mobile = false;
        GameState state = Vars.state = new GameState();
        state.set(GameState.State.playing);
        for(DefaultHint hint : DefaultHint.values()){
            field(DefaultHint.class, hint, "cached", false);
            field(DefaultHint.class, hint, "finished", false);
            field(DefaultHint.class, hint, "text", null);
            Core.settings.remove(hint.name() + "-hint-done");
        }
        Core.settings.remove("hints");
        Core.settings.remove("swapdiagonal");
        Block[] locks = {Blocks.wave, Blocks.salvo, Blocks.coreFoundation};
        for(Block block : locks) field(mindustry.ctype.UnlockableContent.class, block, "unlocked", false);

        Unit[] units = {unit(UnitTypes.alpha), unit(UnitTypes.nova), unit(UnitTypes.mega)};
        Player player = Vars.player = Player.create();
        player.team(Team.sharded);
        player.unit(units[0]);

        Vars.renderer = blank(Drawn.class);
        Vars.control = blank(Control.class);
        Vars.control.saves = blank(Saves2.class);
        Vars.control.input = blank(Input2.class);
        Vars.control.input.selectedUnits = new Seq<>();
        Vars.ui = blank(UI.class);
        Vars.ui.planet = blank(Planet2.class);
        Vars.ui.content = blank(Content2.class);
        Vars.ui.hudfrag = blank(HudFragment.class);
        Vars.ui.hudfrag.shown = true;
        Building[] moused = {null};
        Vars.world = new World(){
            @Override public Building buildWorld(float x, float y){ tell("buildWorld", x, y); return moused[0]; }
        };
        Vars.indexer = new BlockIndexer(){
            @Override public Seq<Building> getFlagged(Team team, BlockFlag type){
                Seq<Building> seq = new Seq<>();
                if(team == Team.sharded && type == BlockFlag.extinguisher) for(int i = 0; i < flags; i++) seq.add((Building)null);
                return seq;
            }
            @Override public boolean isBlockPresent(Block block){ return zone && block == Blocks.coreZone; }
        };

        Sector[] sectors = {null, SectorPresets.groundZero.sector, SectorPresets.onset.sector, SectorPresets.fungalPass.sector, SectorPresets.frozenForest.sector, SectorPresets.tarFields.sector,
            plain(Planets.serpulo, 0), plain(Planets.serpulo, 1), plain(Planets.erekir, 0)};
        for(int i = 1; i < sectors.length; i++){
            sectors[i].save = null;
            sectors[i].info = new SectorInfo();
        }
        sectors[6].threat = 0.49f;
        sectors[7].threat = 0.5f;
        TeamData data = Team.sharded.data();
        Building[] cores = {Blocks.coreShard.newBuilding().create(Blocks.coreShard, Team.sharded), Blocks.coreFoundation.newBuilding().create(Blocks.coreFoundation, Team.sharded)};
        for(Building core : cores) ((CoreBuild)core).storageCapacity = 5000;

        HintsFragment f = Vars.ui.hints = new HintsFragment();
        Group[] root = {null};
        c.build = to -> f.build(root[0] = to);
        c.ops.put("sector", v -> state.rules.sector = sectors[(int)v]);
        c.ops.put("save", v -> {
            Sector sector = sectors[(int)v / 8];
            sector.save = (int)v % 2 == 1 ? blank(Saves.SaveSlot.class) : null;
            sector.info.waves = ((int)v & 2) != 0;
            sector.info.attack = ((int)v & 4) != 0;
        });
        c.ops.put("env", v -> state.rules.env = v > 0 ? Env.scorching | Env.terrestrial : Env.terrestrial);
        c.ops.put("waves", v -> state.rules.waves = v > 0);
        c.ops.put("attack", v -> state.rules.attackMode = v > 0);
        c.ops.put("team", v -> state.rules.defaultTeam = v > 0 ? Team.blue : Team.sharded);
        c.ops.put("state", v -> state.set(GameState.State.values()[(int)v]));
        c.ops.put("over", v -> state.gameOver = v > 0);
        c.ops.put("enemies", v -> state.enemies = (int)v);
        c.ops.put("wave", v -> state.wave = (int)v);
        c.ops.put("destroyed", v -> { if(v < 0) state.stats.destroyedBlockCount.clear(); else state.stats.destroyedBlockCount.increment(new Block[]{Blocks.coreShard, Blocks.coreFoundation, Blocks.coreNucleus, Blocks.wave}[(int)v]); });
        c.ops.put("unit", v -> player.unit(units[(int)v]));
        c.ops.put("dead", v -> player.unit().dead = v > 0);
        c.ops.put("item", v -> { if(v > 0) player.unit().stack.set(Items.copper, (int)v); else player.unit().clearItem(); });
        c.ops.put("core", v -> player.unit().spawnedByCore = v > 0);
        c.ops.put("payload", v -> { Seq<Payload> has = ((Payloadc)units[2]).payloads(); has.clear(); if(v > 0) has.add(new BuildPayload(Blocks.router, Team.sharded)); });
        c.ops.put("shoot", v -> player.shooting = v > 0);
        c.ops.put("active", v -> active = v > 0);
        c.ops.put("client", v -> connected = v > 0);
        c.ops.put("axis", v -> axis = (int)v);
        c.ops.put("tap", v -> tap = (int)v);
        c.ops.put("release", v -> release = (int)v);
        c.ops.put("down", v -> down = (int)v);
        c.ops.put("has", v -> {
            Seq<Building> of = data.getBuildings(new Block[]{Blocks.conveyor, Blocks.tankFabricator, Blocks.groundFactory}[(int)v / 10]);
            of.clear();
            for(int i = 0; i < (int)v % 10; i++) of.add((Building)null);
        });
        c.ops.put("units", v -> { data.units.clear(); for(int i = 0; i < v; i++) data.units.add(units[0]); });
        c.ops.put("plans", v -> { data.plans.clear(); for(int i = 0; i < v; i++) data.plans.add(new BlockPlan(i, 0, (short)0, Blocks.router, null)); });
        c.ops.put("cores", v -> { data.cores.clear(); if(((int)v & 1) != 0) data.cores.add((CoreBuild)cores[0]); if(((int)v & 2) != 0) data.cores.add((CoreBuild)cores[1]); });
        c.ops.put("items", v -> { for(Building core : cores) for(Item item : Vars.content.items()) core.items.set(item, (int)v); });
        c.ops.put("commanding", v -> Vars.control.input.commandMode = v > 0);
        c.ops.put("selected", v -> {
            Seq<Unit> to = Vars.control.input.selectedUnits;
            to.clear();
            if(v == 0) return;
            Unit unit = UnitTypes.dagger.create(Team.sharded);
            CommandAI ai = new CommandAI();
            unit.controller(v == 3 ? new GroundAI() : ai);
            if(v == 2) ai.targetPos = new Vec2(1f, 2f);
            to.add(unit);
        });
        c.ops.put("block", v -> Vars.control.input.block = new Block[]{null, Blocks.titaniumConveyor, Blocks.graphitePress, Blocks.router}[(int)v]);
        c.ops.put("swap", v -> Core.settings.put("swapdiagonal", v > 0));
        c.ops.put("mobile", v -> Vars.mobile = v > 0);
        c.ops.put("planet", v -> planetShown = v > 0);
        c.ops.put("content", v -> contentShown = v > 0);
        c.ops.put("hud", v -> Vars.ui.hudfrag.shown = v > 0);
        c.ops.put("logic", v -> Vars.control.input.logicHideHud = v > 0);
        c.ops.put("setting", v -> Core.settings.put("hints", v > 0));
        c.ops.put("boss", v -> {
            state.teams.bosses.clear();
            if(v == 0) return;
            Unit boss = UnitTypes.dagger.create(Team.crux);
            boss.armor = v == 3 ? 3.9f : 4f;
            boss.elevation = v == 2 ? 1f : 0f;
            state.teams.bosses.add(boss);
        });
        c.ops.put("unlock", v -> {
            try{
                field(mindustry.ctype.UnlockableContent.class, locks[(int)v / 2], "unlocked", (int)v % 2 == 1);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("cannot", v -> Events.fire(Trigger.cannotUpgrade));
        c.ops.put("fire", v -> Events.fire(Trigger.fireCreate));
        c.ops.put("built", v -> {
            Tile tile = new Tile(0, 0);
            Block block = new Block[]{Blocks.router, Blocks.ductRouter, Blocks.coreFoundation, Blocks.copperWall}[(int)v / 4];
            try{
                field(Tile.class, tile, "block", block);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
            Events.fire(new BlockBuildEndEvent(tile, ((int)v & 2) != 0 ? player.unit() : null, Team.sharded, ((int)v & 1) != 0, null));
        });
        c.ops.put("factory", v -> Events.fire(new BuildingCommandEvent(player, v > 0 ? Blocks.groundFactory.newBuilding() : Blocks.router.newBuilding(), new Vec2())));
        c.ops.put("begin", v -> {
            Tile tile = new Tile(0, 0);
            Building old = Blocks.router.newBuilding();
            old.team = (int)v % 4 == 3 ? Team.sharded : Team.derelict;
            if((int)v % 4 == 0) tile.build = old;
            else{
                ConstructBlock.ConstructBuild build = (ConstructBlock.ConstructBuild)ConstructBlock.get(1).newBuilding();
                build.prevBuild = (int)v % 4 == 1 ? null : Seq.with(old);
                tile.build = build;
            }
            Events.fire(new BlockBuildBeginEvent(tile, Team.sharded, v >= 4 ? null : player.unit(), false));
        });
        c.ops.put("mouse", v -> {
            moused[0] = null;
            if(v == 0) return;
            moused[0] = Blocks.router.newBuilding();
            moused[0].team = v > 1 ? Team.derelict : Team.sharded;
        });
        c.ops.put("cutscene", v -> cutscene = v > 0);
        c.ops.put("played", v -> played = (int)v);
        c.ops.put("flags", v -> flags = (int)v);
        c.ops.put("zone", v -> zone = v > 0);
        c.ops.put("reset", v -> Events.fire(new ResetEvent()));
        c.ops.put("skip", v -> {
            Element button = root[0].find(e -> e instanceof TextButton);
            if(button != null) button.fireClick();
        });
        c.ops.put("again", v -> {
            // as a hint comes back that its own complete() had done with
            if(!f.hints.contains(DefaultHint.values()[(int)v])) f.hints.add(DefaultHint.values()[(int)v]);
        });
        c.ops.put("forget", v -> { for(DefaultHint hint : DefaultHint.values()) Core.settings.remove(hint.name() + "-hint-done"); });
        c.ops.put("texts", v -> { for(DefaultHint hint : DefaultHint.values()) tell(hint.text()); });
        Object[] steps = seed == 0 ? written() : random(rand);
        // after each, what every hint says, as a hexadecimal digit: 1 if it's valid, 2 shown, 4 complete, 8 finished
        Seq<Object> all = new Seq<>();
        for(int i = 0; i < steps.length; i += 2){
            all.add(steps[i], steps[i + 1]);
            // drawing lays out
            if(steps[i].equals("act")) all.add("draw", 0);
            all.add("tell", 0);
        }
        c.steps = all.toArray(Object.class);
        c.ops.put("tell", v -> {
            StringBuilder said = new StringBuilder();
            for(DefaultHint hint : DefaultHint.values()){
                boolean finished = Core.settings.getBool(hint.name() + "-hint-done", false);
                said.append(Integer.toHexString((hint.valid() ? 1 : 0) + (hint.show() ? 2 : 0) + (hint.complete() ? 4 : 0) + (finished ? 8 : 0)));
            }
            try{
                tell(said, f.shown(), field(HintsFragment.class, f, "current"), f.hints.toString("+"));
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        return c;
    }

    /** Each hint from the first to the last: what shows it, and what completes it. */
    static Object[] written(){
        return new Object[]{"texts", 0, "act", 0.1, "act", 0.5, "act", 0.5, "axis", 1, "act", 0.1, "act", 0.3, "act", 0.4, "axis", 3, "act", 0.1, "act", 1, "axis", 0,
            "sector", 1, "has", 5, "has", 6, "act", 0.1, "built", 3, "act", 0.1, "act", 1, "enemies", 1, "act", 0.1, "shoot", 1, "act", 0.1, "act", 1, "item", 5, "act", 0.1, "dead", 1, "act", 0.1, "dead", 0, "act", 0.1, "item", 0, "act", 0.1, "act", 0.1,
            "wave", 1, "wave", 2, "act", 0.1, "active", 1, "active", 0, "act", 0.1, "tap", 1, "act", 0.1, "tap", 0, "act", 1, "units", 2, "units", 3, "act", 0.1, "core", 0, "act", 0.1, "act", 1, "units", 4, "act", 0.1,
            "selected", 1, "commanding", 1, "selected", 3, "selected", 2, "commanding", 0, "commanding", 1, "act", 0.1, "act", 1, "units", 0, "core", 1, "waves", 0, "act", 0.1, "attack", 1, "attack", 0, "over", 1, "save", 9, "save", 11, "save", 13, "save", 8, "over", 0, "client", 1, "client", 0, "act", 0.1, "planet", 1, "act", 0.1, "planet", 0, "act", 1,
            "built", 0, "built", 6, "act", 0.1, "reset", 0, "act", 0.1, "act", 0.3, "built", 2, "act", 0.1, "release", 1, "tap", 2, "release", 0, "act", 0.1, "tap", 0, "act", 1, "block", 3, "block", 1, "act", 0.1, "release", 2, "act", 0.1, "release", 0, "act", 1, "swap", 1, "block", 0,
            "unit", 1, "act", 0.1, "down", 2, "down", 1, "act", 0.1, "down", 0, "act", 1, "unit", 0, "block", 2, "act", 0.1, "content", 1, "act", 0.1, "act", 1, "block", 0, "content", 0,
            "sector", 0, "act", 0.1, "mouse", 1, "act", 0.1, "mouse", 2, "act", 0.1, "act", 0.1, "sector", 1, "sector", 0, "begin", 0, "begin", 1, "begin", 3, "begin", 6, "begin", 2, "act", 0.1, "act", 1,
            "unit", 2, "act", 0.1, "env", 1, "env", 0, "act", 0.1, "payload", 1, "act", 0.1, "act", 0.1, "payload", 0, "act", 0.1, "act", 1, "unit", 0, "fire", 0, "act", 0.1, "sector", 4, "waves", 1, "unlock", 1, "act", 0.1, "flags", 1, "act", 0.1, "act", 1, "flags", 0, "sector", 0,
            "plans", 9, "plans", 10, "act", 0.1, "down", 2, "act", 0.1, "act", 1, "plans", 0, "down", 0, "boss", 1, "unlock", 3, "boss", 3, "boss", 2, "boss", 1, "act", 0.1, "env", 1, "env", 0, "act", 0.1, "boss", 0, "act", 0.1, "act", 1,
            "cannot", 0, "act", 0.1, "act", 0.1, "skip", 0, "act", 0.1, "act", 1, "has", 11, "act", 0.1, "sector", 2, "sector", 0, "has", 10, "has", 21, "act", 0.1, "factory", 0, "factory", 1, "act", 0.1, "act", 1,
            "sector", 5, "waves", 1, "unlock", 5, "cores", 2, "cores", 1, "items", 3999, "items", 4000, "act", 0.1, "built", 8, "built", 9, "built", 10, "act", 0.1, "act", 1, "zone", 1, "act", 0.1, "attack", 1, "destroyed", 3, "destroyed", 0, "destroyed", -1, "destroyed", 1, "destroyed", -1, "destroyed", 2, "act", 0.1, "cores", 3, "act", 0.1, "act", 1, "zone", 0, "cores", 0,
            "sector", 6, "act", 0.1, "sector", 4, "act", 0.1, "act", 1, "sector", 7, "act", 0.1, "save", 41, "save", 43, "save", 45, "save", 40, "act", 0.1, "sector", 8, "sector", 7, "sector", 3, "act", 0.1, "act", 1,
            "cores", 1, "items", 4989, "items", 4990, "act", 0.1, "setting", 0, "act", 0.1, "setting", 1, "hud", 0, "act", 0.1, "hud", 1, "logic", 1, "act", 0.1, "logic", 0, "act", 0.1, "reset", 0, "act", 0.1, "team", 1, "act", 0.1, "team", 0, "skip", 0, "act", 1,
            "forget", 0, "again", 4, "again", 7, "again", 20, "cannot", 0, "act", 0.1, "act", 0.3, "skip", 0, "act", 0.3, "act", 1, "again", 0, "cutscene", 1, "act", 0.1, "axis", 1, "act", 0.1, "axis", 0, "again", 1, "act", 0.1, "cutscene", 0, "state", 2, "act", 0.1, "state", 0, "played", 8000, "act", 0.1, "played", 8001, "act", 0.1, "act", 0.1, "mobile", 1, "texts", 0, "again", 8, "core", 0, "act", 0.1, "skip", 0, "act", 0.1, "act", 0.1, "core", 1, "act", 0.1, "act", 1, "block", 1, "act", 0.1, "swap", 0, "act", 0.1};
    }

    static Object[] random(java.util.Random rand){
        // each op with its values: half of the steps are frames
        Object[][] ops = {{"sector", 0, 1, 2, 3, 4, 5, 6, 7, 8}, {"save", 8, 9, 16, 17, 19, 24, 25, 40, 41, 43, 45}, {"env", 0, 0, 1}, {"waves", 0, 1}, {"attack", 0, 1}, {"team", 0, 0, 0, 1}, {"state", 0, 1, 1, 2}, {"over", 0, 0, 1}, {"enemies", 0, 1, 3}, {"wave", 1, 2, 3},
            {"destroyed", -1, 0, 1, 2, 3}, {"unit", 0, 1, 2}, {"dead", 0, 0, 1}, {"item", 0, 1, 20}, {"core", 0, 1}, {"payload", 0, 1}, {"shoot", 0, 1}, {"active", 0, 0, 1}, {"client", 0, 0, 1}, {"axis", 0, 0, 1, 2, 3}, {"tap", 0, 0, 1, 2}, {"release", 0, 0, 1, 2}, {"down", 0, 0, 1, 2},
            {"has", 0, 5, 6, 7, 10, 11, 20, 21}, {"units", 0, 2, 3, 4}, {"plans", 0, 9, 10, 11}, {"cores", 0, 1, 2, 3}, {"items", 0, 3999, 4000, 4989, 4990, 5000}, {"commanding", 0, 1}, {"selected", 0, 1, 2, 3}, {"block", 0, 1, 2, 3}, {"swap", 0, 1}, {"mobile", 0, 1}, {"planet", 0, 1}, {"content", 0, 1},
            {"hud", 0, 1, 1}, {"logic", 0, 0, 1}, {"setting", 0, 1, 1}, {"boss", 0, 1, 2, 3}, {"unlock", 0, 1, 2, 3, 4, 5}, {"cannot", 0}, {"fire", 0}, {"built", 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 14}, {"factory", 0, 1}, {"begin", 0, 1, 2, 3, 4, 5, 6, 7}, {"mouse", 0, 1, 2}, {"cutscene", 0, 0, 1},
            {"played", 8000, 8001, 9000}, {"flags", 0, 1}, {"zone", 0, 1}, {"reset", 0}, {"skip", 0}, {"again", 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26}, {"texts", 0}, {"forget", 0}};
        Object[] steps = new Object[2 * 200];
        for(int i = 0; i < steps.length; i += 2){
            Object[] op = ops[rand.nextInt(ops.length)];
            boolean act = rand.nextInt(3) == 0;
            steps[i] = act ? "act" : op[0];
            steps[i + 1] = act ? 0.05f + rand.nextInt(4) * 0.2f : op[1 + rand.nextInt(op.length - 1)];
        }
        return steps;
    }

    @Test
    public void write() throws Exception{
        ObjectMap<String, String> texts = new ObjectMap<>();
        for(DefaultHint hint : DefaultHint.values()){
            texts.put("hint." + hint.name(), (hint.ordinal() % 3 == 0 ? "abc tap :play: xM Tap\nFE tap" : hint.ordinal() % 3 == 1 ? "abc [accent]cab[] :no: abc cab abc cab abc cab abc cab abc cab abc cab abc" : "Tap") + " " + hint.name());
            if(hint.ordinal() % 4 == 0) texts.put("hint." + hint.name() + ".mobile", "tap :menu: abc Tap");
        }
        texts.put("hint.skip", "abc");
        record("units-hints", texts, out -> {
            Vars.logic = new Logic();
            // the hints alone listen, as in the spec: Logic's own listeners take plans away as blocks are built
            Events.clear();
            Vars.content.init();
            Core.input = new Keys();
            Core.camera = new Camera();
            Core.camera.position.set(80.5f, 60.25f);
            Core.camera.resize(200f, 150f);
            Core.camera.update();
            Vars.net = new mindustry.net.Net(null){
                @Override public boolean active(){ return active; }
                @Override public boolean client(){ return connected; }
                @Override public boolean server(){ return false; }
                @Override public void send(Object packet, boolean reliable){ }
            };
            StringJoiner bundle = new StringJoiner(",\n", "{\n", "\n}");
            for(String key : texts.keys().toSeq().sort()) bundle.add(str(key) + ": " + str(texts.get(key)));
            out.add("\"bundle\": " + bundle);
            for(int i = 0; i < 5; i++) out.add("\"hints" + i + "\": " + shorter(play(hints(i))));
        });
    }
}
