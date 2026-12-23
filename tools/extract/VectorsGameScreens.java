// Rodustry: original file (GPL-3.0).
// The game lane's vectors for the campaign's dialogs: each case makes a dialog and takes steps with it, and after each step
// the scene's whole tree is written down, with what it draws. Written to RODUSTRY_OUT/vectors/campaign-dialogs.json for
// tests/core/ui/dialogs/CampaignDialogs.spec.luau. It needs three more recorders: VectorsUiStyles makes the fonts and the
// atlas, VectorsUiScreens writes the tree, and VectorsEditorDialogs has the steps every dialog's case takes.
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsEditorDialogs.java tools/extract/VectorsGameScreens.java
package rodustry;

import arc.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.scene.ui.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.io.*;
import mindustry.maps.generators.*;
import mindustry.type.*;
import mindustry.ui.dialogs.*;
import mindustry.world.*;
import mindustry.world.blocks.storage.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsEditorDialogs.*;
import static rodustry.VectorsUiScreens.*;

public class VectorsGameScreens{
    static final ObjectMap<String, String> BUNDLE = ObjectMap.of(
        "configure", "abc", "back", "bac", "max", "cab", "settings.reset", "bca", "configure.invalid", "abc {0} cab", "ok", "ab", "cancel", "ba",
        "campaign.difficulty", "a b c", "rules.fog", "abab", "rules.fog.info", "abc abc", "rules.hidespawns", "cab bca ".repeat(9), "rules.invasions", "cc", "rules.pauseDisabled", "bb a", "rules.pauseDisabled.info", "c",
        "difficulty.casual", "aa", "difficulty.easy", "bb", "difficulty.normal", "cc", "difficulty.hard", "ab", "difficulty.eradication", "bc", "difficulty.nomodifiers", "abc cab",
        "difficulty.enemyHealthMultiplier", "a {0}", "difficulty.enemySpawnMultiplier", "b {0}", "difficulty.waveTimeMultiplier", "c {0}",
        "campaign.complete", "abc {0} cab", "campaign.playtime", "ba {0}", "menu", "bab", "continue", "cac", "database-category.sector", "aabb",
        "resources.max", "cba", "resources", "acb", "launch.text", "abba", "launch.from", "b {0} c", "launch.capacity", "a {0} b", "sector.missingresources", "abc abc abc");

    /** What the pause menu does when it's asked to leave. */
    static class SomePaused extends PausedDialog{
        @Override public void runExitSave(){ told.append("exits "); }
    }

    /** A server's net, or one that's off, which says what it's given to send. */
    static class SomeNet extends mindustry.net.Net{
        static boolean on;
        SomeNet(){ super(null); }
        @Override public boolean server(){ return on; }
        @Override public boolean client(){ return false; }
        @Override public boolean active(){ return on; }
        @Override public void send(Object object, boolean reliable){
            told.append("sends ").append(((SetRulesCallPacket)object).rules == Vars.state.rules).append(' ').append(reliable).append(' ');
        }
    }

    static Case loadout(){
        Case c = dialog("0", "4000", "4001", "17", "", "99999999999");
        LoadoutDialog[] d = {null};
        Seq<ItemStack> stacks = new Seq<>();
        c.build = root -> d[0] = new LoadoutDialog();
        c.ops.put("stacks", v -> {
            stacks.clear();
            // the amounts that a step's size changes at
            if(v == 2) stacks.addAll(new ItemStack(Items.copper, 1000), new ItemStack(Items.lead, 2000), new ItemStack(Items.metaglass, 5000), new ItemStack(Items.sand, 1));
            if(v == 1) stacks.addAll(new ItemStack(Items.metaglass, 1950), new ItemStack(Items.copper, 950), new ItemStack(Items.lead, 0), new ItemStack(Items.titanium, 150));
        });
        // titanium is given though it isn't valid, and graphite is hidden
        c.ops.put("total", v -> {
            ItemSeq total = v == 0 ? null : new ItemSeq(ItemStack.list(Items.copper, 9000, Items.lead, 170));
            if(total != null) total.remove(Items.metaglass, 5);
            d[0].show(4000, total, stacks, i -> i.id < 5, () -> { told.append("resets "); stacks.clear(); stacks.add(new ItemStack(Items.sand, 40)); }, () -> told.append("updates "), () -> told.append("hides "));
        });
        c.ops.put("plain", v -> d[0].show((int)v, stacks, i -> i.id < 2, () -> told.append("resets "), () -> told.append("updates "), null));
        c.ops.put("again", v -> d[0].show());
        c.ops.put("tell", v -> { for(ItemStack s : stacks) told.append(s.item.name).append(' ').append(s.amount).append(' '); });
        c.ops.put("key", v -> {
            told.append(Core.scene.keyDown(v > 0 ? KeyCode.escape : KeyCode.a)).append(' ');
        });
        c.ops.put("mobile", v -> Vars.mobile = v > 0);
        c.ops.put("char", v -> told.append(Core.scene.keyTyped((char)v)).append(' '));
        Seq<Object> steps = Seq.with("stacks", 1, "total", 0, "act", 0.5, "draw", 0);
        // copper up past the end and down; then lead, metaglass and titanium
        for(int i = 0; i < 9; i++) steps.addAll("press", 1);
        steps.addAll("act", 0.1);
        for(int i = 0; i < 12; i++) steps.addAll("press", 0);
        steps.addAll("act", 0.1, "press", 4, "press", 7, "press", 10, "press", 9, "press", 9, "act", 0.1, "draw", 0, "tell", 0);
        // the amount typed: right, too many, none, and too long. What's wrong is told in a dialog of its own, which goes too
        for(int t = 0; t < 6; t++){
            steps.addAll("press", 2, "act", 0.5, "type", t, "act", 0.1);
            if(t == 1) steps.addAll("draw", 0);
            steps.addAll("text", 14, "act", 0.1, "act", 0.5, "act", 0.1);
            if(t == 2 || t == 4 || t == 5) steps.addAll("back", 0, "act", 0.1, "act", 0.5, "act", 0.1);
        }
        steps.addAll("draw", 0, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1, "tell", 0,
            // all there is, and none of what's owed
            "stacks", 1, "total", 1, "act", 0.5, "press", 1, "press", 16, "act", 0.1, "draw", 0, "press", 17, "act", 0.1, "draw", 0, "press", 13, "act", 0.1, "key", 0, "act", 0.5, "key", 1, "act", 0.5, "act", 0.1, "tell", 0,
            "stacks", 1, "plain", 777, "act", 0.5, "tell", 0, "size", 500, "again", 0, "act", 0.1, "mobile", 1, "again", 0, "act", 0.1, "draw", 0, "size", 800, "again", 0, "act", 0.1, "mobile", 0, "text", 9, "act", 0.1, "tell", 0, "text", 10, "act", 0.1, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1, "tell", 0,
            "stacks", 1, "plain", 50, "act", 0.5, "text", 8, "act", 0.1, "act", 0.5, "act", 0.1, "tell", 0, "stacks", 0, "plain", 50, "act", 0.5, "press", 1, "press", 1, "press", 3, "act", 0.1, "back", 0, "act", 0.5, "act", 0.1, "tell", 0,
            "stacks", 2, "plain", 9000, "act", 0.5);
        for(int i = 0; i < 3; i++) steps.addAll("press", i * 3 + 1, "act", 0.1, "press", i * 3, "act", 0.1, "press", i * 3, "act", 0.1);
        // only digits can be typed
        steps.addAll("press", 5, "act", 0.5, "char", (int)'a', "char", (int)'7', "act", 0.1, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1, "tell", 0);
        c.steps = steps.toArray(Object.class);
        return c;
    }

    static void tell(CampaignRules rules){
        told.append(rules.difficulty).append(' ').append(rules.fog).append(' ').append(rules.hideSpawns).append(' ').append(rules.sectorInvasion).append(' ').append(rules.randomWaveAI).append(' ')
            .append(rules.rtsAI).append(' ').append(rules.clearSectorOnLose).append(' ').append(rules.pauseDisabled).append(' ');
    }

    static Case rules(){
        Case c = dialog();
        Planet[] planets = {Planets.serpulo, Planets.erekir};
        CampaignRulesDialog[] d = {null};
        c.build = root -> d[0] = new CampaignRulesDialog();
        c.ops.put("show", v -> d[0].show(planets[(int)v]));
        c.ops.put("hidden", v -> { d[0].show(); d[0].hide(); });
        c.ops.put("tall", v -> Core.scene.resize(width, (int)v));
        c.ops.put("invasion", v -> Planets.erekir.allowSectorInvasion = v > 0);
        c.ops.put("rts", v -> Planets.erekir.showRtsAIRule = v > 0);
        c.ops.put("server", v -> SomeNet.on = v > 0);
        c.ops.put("game", v -> {
            Vars.state = new GameState();
            Vars.state.rules.attackMode = true;
            // a planet's sector, a custom game on the planet, or no game
            if(v < 2) Vars.state.rules.sector = planets[(int)v].sectors.get(0);
            if(v == 2) Vars.state.rules.planet = Planets.serpulo;
            if(v != 3) Vars.state.set(State.playing);
        });
        c.ops.put("tell", v -> {
            tell(planets[(int)v].campaignRules);
            var rules = Vars.state.rules;
            var team = rules.teams.get(rules.waveTeam);
            told.append(rules.fog).append(' ').append(rules.staticFog).append(' ').append(rules.hideSpawns).append(' ').append(rules.randomWaveAI).append(' ').append(rules.pauseDisabled).append(' ')
                .append(team.rtsAi).append(' ').append(VectorsUiStyles.bits(rules.objectiveTimerMultiplier, team.blockHealthMultiplier, team.unitCostMultiplier)).append(' ');
            // what's kept for the next start
            CampaignRules had = planets[(int)v].campaignRules;
            planets[(int)v].campaignRules = new CampaignRules();
            planets[(int)v].loadRules();
            tell(planets[(int)v].campaignRules);
            planets[(int)v].campaignRules = had;
        });
        c.after = () -> {
            Planets.erekir.allowSectorInvasion = Planets.erekir.showRtsAIRule = SomeNet.on = false;
            for(Planet planet : planets) planet.campaignRules = new CampaignRules();
        };
        c.steps = new Object[]{"hidden", 0, "act", 0.5, "act", 0.1, "game", 0, "server", 1, "show", 0, "act", 0.5, "draw", 0, "press", 4, "act", 0.1, "press", 5, "press", 7, "press", 10, "act", 0.1, "draw", 0, "tell", 0, "size", 500, "act", 0.1, "draw", 0, "press", 0, "act", 0.1, "size", 800, "act", 0.1,
            "press", 12, "act", 0.5, "act", 0.1, "tell", 0, "size", 700, "size", 800, "act", 0.1,
            "show", 1, "act", 0.5, "draw", 0, "press", 5, "press", 6, "press", 8, "act", 0.1, "back", 0, "act", 0.5, "act", 0.1, "act", 0.5, "tell", 1,
            "invasion", 1, "rts", 1, "game", 1, "show", 1, "act", 0.5, "press", 3, "press", 5, "press", 7, "press", 9, "press", 10, "act", 0.1, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1, "tell", 1,
            "invasion", 0, "rts", 0, "show", 1, "act", 0.1, "press", 3, "back", 0, "act", 0.5, "act", 0.1, "tell", 1,
            // on the planet in no campaign, and on none
            "game", 2, "show", 0, "act", 0.5, "press", 2, "press", 8, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "game", 3, "show", 0, "act", 0.5, "press", 9, "press", 11, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0,
            "game", 0, "server", 0, "show", 0, "act", 0.5, "press", 1, "tall", 1500, "act", 0.1, "draw", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0};
        return c;
    }

    static Case complete(){
        Case c = dialog();
        CampaignCompleteDialog[] d = {null};
        c.build = root -> d[0] = new CampaignCompleteDialog();
        c.ops.put("saves", v -> {
            long[] played = {123456789L, 98765L, 4000000123L, 59999L};
            for(int i = 0; i < 4; i++){
                Saves.SaveSlot slot = unmade(Saves.SaveSlot.class);
                slot.meta = unmade(SaveMeta.class);
                slot.meta.timePlayed = played[i];
                Planets.erekir.sectors.get(i * 3).save = i < v ? slot : null;
            }
        });
        c.ops.put("show", v -> d[0].show(v > 0 ? Planets.erekir : Planets.serpulo));
        c.ops.put("state", v -> Vars.state.set(State.values()[(int)v]));
        c.ops.put("tell", v -> told.append(Vars.state.getState()).append(' '));
        c.after = () -> { for(int i = 0; i < 4; i++) Planets.erekir.sectors.get(i * 3).save = null; };
        c.steps = new Object[]{"state", State.playing.ordinal(), "show", 0, "tell", 0, "act", 0.1, "draw", 0, "act", 0.5, "draw", 0, "act", 1, "act", 2, "draw", 0, "act", 3, "act", 0.1, "draw", 0, "text", 1, "tell", 0, "act", 0.5, "act", 0.1,
            "saves", 4, "show", 1, "act", 0.1, "act", 7, "draw", 0, "text", 0, "tell", 0, "act", 0.5, "act", 0.1, "saves", 1, "show", 1, "act", 0.1, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1, "tell", 0};
        return c;
    }

    static Case sectors(){
        Case c = dialog("", "aB", "12", "MX", "zz", "GROUNDZ", "MX 6", "sector-", ".");
        SectorSelectDialog[] d = {null};
        Seq<Runnable> after = new Seq<>();
        for(SectorPreset s : Vars.content.sectors()){
            String had = s.localizedName;
            TextureRegion icon = s.uiIcon;
            after.add(() -> { s.localizedName = had; s.uiIcon = icon; });
            s.localizedName = (s.id % 3 == 0 ? "aBc " : "Mx ") + s.id;
            s.uiIcon = Core.atlas.find("sector-" + s.name);
        }
        c.build = root -> d[0] = new SectorSelectDialog();
        c.ops.put("plain", v -> d[0].show());
        c.ops.put("show", v -> d[0].show(v > 0 ? Planets.erekir : Planets.serpulo, s -> told.append(s.name).append(' ')));
        c.ops.put("focus", v -> told.append(Core.scene.getKeyboardFocus() instanceof TextField).append(' '));
        c.ops.put("enter", v -> told.append(Core.scene.keyDown(KeyCode.enter)).append(' '));
        c.after = () -> after.each(Runnable::run);
        c.steps = new Object[]{"show", 1, "focus", 0, "act", 0.5, "focus", 0, "draw", 0, "type", 1, "act", 0.1, "press", 1, "act", 0.1, "act", 0.5, "act", 0.1, "show", 0, "act", 0.5, "draw", 0, "type", 2, "act", 0.1, "type", 3, "act", 0.1, "type", 4, "act", 0.1, "enter", 0, "act", 0.1, "type", 5, "act", 0.1, "draw", 0, "enter", 0, "act", 0.5, "act", 0.1,
            "show", 0, "act", 0.1, "type", 7, "act", 0.1, "enter", 0, "type", 6, "enter", 0, "act", 0.1, "act", 0.5, "act", 0.1, "show", 0, "type", 8, "act", 0.1, "type", 3, "enter", 0, "act", 0.1, "act", 0.5, "act", 0.1, "show", 1, "enter", 0, "act", 0.5, "act", 0.1, "plain", 0, "act", 0.5, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1};
        return c;
    }

    static SectorPreset preset(boolean loadout, String description, String rules){
        SectorPreset out = unmade(SectorPreset.class);
        out.localizedName = "abc";
        out.requireUnlock = out.overrideLaunchDefaults = true;
        out.allowLaunchLoadout = loadout;
        out.description = description;
        out.generator = new FileMapGenerator(new mindustry.maps.Map(StringMap.of("rules", rules)), out);
        return out;
    }

    /** Every other item is unlocked, and beryllium is no use where the others are. What it returns puts that back. */
    static Runnable unlocks(){
        Seq<Runnable> after = new Seq<>();
        for(Item item : Vars.content.items()){
            boolean was = item.alwaysUnlocked;
            after.add(() -> item.alwaysUnlocked = was);
            item.alwaysUnlocked = item.id % 2 == 0;
        }
        // beryllium is no use where the others are
        ObjectSet<Planet> shown = Items.beryllium.shownPlanets.copy();
        Items.beryllium.shownPlanets.clear();
        Items.beryllium.shownPlanets.add(Planets.erekir);
        after.add(() -> {
            Items.beryllium.shownPlanets.clear();
            Items.beryllium.shownPlanets.addAll(shown);
        });
        return () -> after.each(Runnable::run);
    }

    static Case launch() throws Exception{
        Case c = dialog("150", "99999");
        LaunchLoadoutDialog[] d = {null};
        Sector[] from = {Planets.serpulo.sectors.get(20), Planets.erekir.sectors.get(7)};
        Sector to = Planets.serpulo.sectors.get(21), far = Planets.erekir.sectors.get(8);
        SectorPreset had = to.preset;
        SectorPreset[] presets = {preset(true, "abc cab bca ".repeat(12), "{}"), preset(false, null, "{loadout:[{item:copper,amount:200},{item:beryllium,amount:5},{item:lead,amount:70}]}"), preset(false, "cab", "{loadout:[]}"), preset(true, null, "{}")};
        CoreBlock[] cores = {(CoreBlock)Blocks.coreShard, (CoreBlock)Blocks.coreNucleus, (CoreBlock)Blocks.coreBastion};
        Field loadouts = Schematics.class.getDeclaredField("loadouts");
        loadouts.setAccessible(true);
        Schematics schematics = Vars.schematics;
        Universe universe = Vars.universe;
        Runnable after = unlocks();
        c.build = root -> {
            Core.settings.clear();
            Vars.universe = new Universe();
            Vars.schematics = new Schematics();
            d[0] = new LaunchLoadoutDialog();
        };
        c.ops.put("loadouts", v -> {
            try{
                var map = (ObjectMap<CoreBlock, Seq<Schematic>>)loadouts.get(Vars.schematics);
                map.put(cores[0], Seq.with(Loadouts.basicShard));
                map.put(cores[2], Seq.with(Loadouts.basicBastion));
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        // hundreds: whose core, tens: from where, ones: to where
        c.ops.put("show", v -> {
            int at = (int)v % 10;
            if(at < 4) to.preset = presets[at];
            d[0].show(cores[(int)v / 100], from[(int)v / 10 % 10], at < 4 ? to : far, () -> told.append("launches "));
        });
        c.ops.put("has", v -> {
            for(Sector s : from){
                s.info.items.clear();
                for(Item item : Vars.content.items()) if(v > 0 && item.id < 6) s.info.items.add(item, (int)v * (item.id * 7 % 5 + 1));
            }
        });
        c.ops.put("launch", v -> { for(Item item : Vars.content.items()) if(item.id < 4 || item == Items.beryllium){
            ItemSeq seq = Vars.universe.getLaunchResources();
            seq.set(item, (int)v);
            Vars.universe.updateLaunchResources(seq);
        } });
        c.ops.put("debug", v -> PlanetDialog.debugSelect = v > 0);
        c.ops.put("mobile", v -> Vars.mobile = v > 0);
        c.ops.put("tell", v -> {
            for(ItemStack s : Vars.universe.getLaunchResources()) told.append(s.item.name).append(' ').append(s.amount).append(' ');
            told.append(Core.settings.getBool("maxresources", true)).append(' ');
            for(CoreBlock core : cores) told.append(Core.settings.getString("lastloadout-" + core.name, "-")).append(' ');
        });
        c.after = () -> {
            after.run();
            Vars.schematics = schematics;
            Vars.universe = universe;
            to.preset = had;
            for(Sector s : from) s.info.items.clear();
        };
        c.steps = new Object[]{"loadouts", 0, "has", 0, "show", 0, "act", 0.5, "draw", 0, "tell", 0, "text", 3, "act", 0.1, "tell", 0, "text", 1, "act", 0.1, "tell", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.5,
            // enough of all but one, then of all; with as much as fits, then as much as a player picks
            "has", 700, "show", 3, "act", 0.5, "draw", 0, "tell", 0, "text", 1, "act", 0.1, "launch", 300, "text", 1, "text", 1, "act", 0.1, "draw", 0, "has", 3000, "show", 0, "act", 0.5, "draw", 0, "tell", 0, "text", 1, "act", 0.1, "tell", 0, "text", 2, "act", 0.5, "draw", 0, "press", 4, "press", 4, "press", 5, "act", 0.1, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1, "tell", 0,
            // all put back, then one of them picked
            "text", 2, "act", 0.1, "press", 42, "act", 0.1, "press", 1, "press", 4, "act", 0.1, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1, "tell", 0,
            "show", 0, "act", 0.1, "launch", 90000, "show", 0, "act", 0.5, "tell", 0, "text", 3, "act", 0.5, "act", 0.1, "tell", 0,
            // what the sector gives, on the planet and not
            "show", 1, "act", 0.5, "draw", 0, "tell", 0, "text", 1, "act", 0.5, "act", 0.1, "show", 2, "act", 0.5, "draw", 0, "tell", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.5, "show", 101, "act", 0.5, "draw", 0, "text", 1, "tell", 0, "act", 0.5, "act", 0.1,
            "launch", 10, "show", 211, "act", 0.5, "draw", 0, "tell", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.5, "launch", 10, "show", 214, "act", 0.5, "draw", 0, "tell", 0, "text", 1, "act", 0.5, "act", 0.1, "tell", 0, "launch", 10, "show", 213, "act", 0.5, "tell", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.5,
            // as much of an item as the core costs, and one
            "show", 3, "text", 1, "launch", 1000, "show", 3, "act", 0.1, "launch", 1, "show", 3, "act", 0.1, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1,
            // more than fits; then what's left over once the core is paid for, all of it; and the button back
            "launch", 90000, "show", 3, "act", 0.1, "tell", 0, "has", 1500, "launch", 0, "show", 3, "act", 0.1, "text", 2, "act", 0.5, "draw", 0, "press", 1, "press", 4, "press", 7, "press", 10, "act", 0.1, "draw", 0, "back", 0, "act", 0.1, "act", 0.5, "act", 0.1, "tell", 0, "text", 0, "act", 0.1, "act", 0.5, "act", 0.1,
            // a tall phone's buttons, on two rows
            "has", 0, "debug", 1, "mobile", 1, "show", 0, "act", 0.1, "draw", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.5, "size", 500, "show", 0, "act", 0.1, "draw", 0, "debug", 0, "mobile", 0, "show", 0, "act", 0.1, "size", 800};
        return c;
    }

    /** A schematic's picture, of a size of its own. */
    static class Picture extends arc.graphics.Texture{
        Picture(int width, int height){
            this.width = width;
            this.height = height;
        }
        @Override public boolean isDisposed(){ return false; }
    }

    static class SomeSchematics extends Schematics{
        final ObjectMap<Schematic, Picture> pictures = new ObjectMap<>();

        @Override public boolean hasPreview(Schematic s){ return pictures.containsKey(s); }
        @Override public arc.graphics.Texture getPreview(Schematic s){
            told.append("previews ").append(s.name()).append(' ');
            if(!pictures.containsKey(s)) pictures.put(s, new Picture(s.width * 10, s.height * 10));
            return pictures.get(s);
        }
    }

    /** One a player saved, of these blocks. */
    static Schematic saved(String name, int width, int height, Block... blocks){
        Seq<Schematic.Stile> tiles = new Seq<>();
        for(int i = 0; i < blocks.length; i++) tiles.add(new Schematic.Stile(blocks[i], i, i / 2, null, (byte)(i % 4)));
        Schematic s = new Schematic(tiles, StringMap.of("name", name), width, height);
        s.file = new arc.files.Fi(name + ".msch");
        return s;
    }

    /** Launching with a schematic that the player picks. */
    static Case picks() throws Exception{
        Case c = dialog("150");
        LaunchLoadoutDialog[] d = {null};
        Sector[] from = {Planets.serpulo.sectors.get(20), Planets.erekir.sectors.get(7)};
        Sector to = Planets.serpulo.sectors.get(21);
        SectorPreset had = to.preset;
        // with what a player takes along, or with what the sector gives
        SectorPreset[] presets = {preset(true, "abc", "{}"), preset(false, "abc", "{loadout:[{item:copper,amount:200}]}")};
        for(SectorPreset p : presets) p.allowLaunchSchematics = true;
        CoreBlock[] cores = {(CoreBlock)Blocks.coreShard, (CoreBlock)Blocks.coreFoundation, (CoreBlock)Blocks.coreNucleus, (CoreBlock)Blocks.coreBastion};
        Schematics schematics = Vars.schematics;
        Universe universe = Vars.universe;
        arc.assets.AssetManager assets = Core.assets;
        arc.graphics.Texture page = Core.atlas.find("a").texture;
        int required = Blocks.sorter.envRequired;
        Runnable after = unlocks();
        Block[][] on = {{cores[0], cores[1], cores[2], Blocks.conveyor, Blocks.mechanicalDrill, Blocks.duo, Blocks.router, Blocks.junction, Blocks.siliconSmelter}, {cores[3], Blocks.duct}};
        ObjectMap<Block, ObjectSet<Planet>> shown = new ObjectMap<>();
        for(Block[] blocks : on) for(Block block : blocks) shown.put(block, block.shownPlanets);
        c.build = root -> {
            Core.settings.clear();
            Core.assets = new arc.assets.AssetManager(){
                @SuppressWarnings("unchecked")
                @Override public synchronized <T> T get(String name, Class<T> type){
                    told.append("gets ").append(name).append(' ').append(type.getSimpleName()).append(' ');
                    return (T)page;
                }
            };
            Vars.universe = new Universe();
            Vars.schematics = new SomeSchematics();
            for(int i = 0; i < 2; i++) for(Block block : on[i]) block.shownPlanets = ObjectSet.with(i == 0 ? Planets.serpulo : Planets.erekir);
            // no planet of these is in space
            Blocks.sorter.envRequired = mindustry.world.meta.Env.space;
            // blocks hash by identity, so the order of the game's own map is any
            OrderedMap<CoreBlock, Seq<Schematic>> loadouts = new OrderedMap<>();
            loadouts.put(cores[0], Seq.with(saved("aa", 3, 3, cores[0]), saved("ab", 5, 4, cores[0], Blocks.conveyor, Blocks.mechanicalDrill), saved("ac", 4, 4, cores[0], Blocks.sorter),
                saved("ba", 4, 4, cores[0], Blocks.duct), saved("bb", 9, 3, cores[0], Blocks.duo, Blocks.duo, Blocks.router), saved("bc", 3, 9, cores[0], Blocks.junction)));
            loadouts.put(cores[1], Seq.with(saved("ca", 4, 4, cores[1]), saved("cb", 6, 6, cores[1], Blocks.siliconSmelter)));
            loadouts.put(cores[2], Seq.with(saved("cc", 5, 5, cores[2])));
            loadouts.put(cores[3], Seq.with(saved("abc", 4, 4, cores[3]), saved("bca", 6, 4, cores[3], Blocks.duct, Blocks.duct)));
            try{
                Field field = Schematics.class.getDeclaredField("loadouts");
                field.setAccessible(true);
                field.set(Vars.schematics, loadouts);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
            d[0] = new LaunchLoadoutDialog();
        };
        // hundreds: whose core, tens: from where, ones: to where
        c.ops.put("show", v -> {
            to.preset = presets[(int)v % 10];
            d[0].show(cores[(int)v / 100], from[(int)v / 10 % 10], to, () -> told.append("launches "));
        });
        c.ops.put("has", v -> {
            for(Sector s : from){
                s.info.items.clear();
                for(Item item : Vars.content.items()) if(item.id < 10 || item == Items.beryllium) s.info.items.add(item, (int)v);
            }
        });
        // one of the pictures
        c.ops.put("pick", v -> {
            int n = (int)v;
            for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i].getClass() == Button.class && n-- == 0){
                ((Button)order[i]).fireClick();
                return;
            }
            throw new IllegalArgumentException("picture " + v);
        });
        c.ops.put("tell", v -> {
            for(ItemStack s : Vars.universe.getLaunchResources()) told.append(s.item.name).append(' ').append(s.amount).append(' ');
            for(CoreBlock core : cores) told.append(Core.settings.getString("lastloadout-" + core.name, "-")).append(' ');
        });
        c.after = () -> {
            after.run();
            Blocks.sorter.envRequired = required;
            for(var entry : shown) entry.key.shownPlanets = entry.value;
            Core.assets = assets;
            Vars.schematics = schematics;
            Vars.universe = universe;
            to.preset = had;
            for(Sector s : from) s.info.items.clear();
        };
        c.steps = new Object[]{"has", 5000, "show", 0, "act", 0.1, "draw", 0, "act", 0.1, "draw", 0, "act", 0.5, "draw", 0, "tell", 0, "pick", 1, "act", 0.1, "draw", 0, "tell", 0, "pick", 2, "act", 0.1, "tell", 0, "pick", 2, "act", 0.1, "text", 3, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0,
            // the one from before is picked again, and one that the sector can't pay for
            "show", 0, "act", 0.5, "draw", 0, "has", 100, "show", 0, "act", 0.1, "pick", 0, "act", 0.1, "draw", 0, "pick", 3, "act", 0.1, "tell", 0, "text", 1, "text", 3, "act", 0.1, "tell", 0, "text", 1, "act", 0.1, "tell", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1,
            // a bigger core has the smaller ones' too, in as many columns as fit
            "has", 9000, "show", 100, "act", 0.5, "draw", 0, "pick", 5, "act", 0.1, "tell", 0, "text", 3, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "size", 500, "show", 201, "act", 0.1, "act", 0.1, "draw", 0, "tell", 0, "pick", 4, "act", 0.1, "tell", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "size", 200, "show", 0, "act", 0.1, "size", 800,
            // the other planet's
            "show", 310, "act", 0.1, "act", 0.1, "draw", 0, "pick", 1, "act", 0.1, "draw", 0, "tell", 0, "text", 3, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0,
            // all there is of each item but what the core and its schematic cost
            "has", 1500, "show", 0, "act", 0.1, "text", 1, "act", 0.1, "text", 2, "act", 0.5, "draw", 0, "text", 35, "act", 0.1, "draw", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0};
        return c;
    }

    @Test
    public void write() throws Exception{
        record("campaign-dialogs", BUNDLE, VectorsGameScreens::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        host();
        Groups.init();
        Vars.net = new SomeNet();
        Vars.ui = unmade(UI.class);
        Vars.ui.paused = unmade(SomePaused.class);
        for(Planet planet : Vars.content.planets()) planet.localizedName = planet.name;
        Items.graphite.hidden = true;
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        cases.add("\"loadout\": " + play(loadout()));
        Items.graphite.hidden = false;
        cases.add("\"rules\": " + play(rules()));
        Vars.state = new GameState();
        cases.add("\"complete\": " + play(complete()));
        cases.add("\"sectors\": " + play(sectors()));
        Vars.state = new GameState();
        cases.add("\"launch\": " + play(launch()));
        cases.add("\"picks\": " + play(picks()));
        out.add("\"cases\": " + cases);
        StringJoiner bundle = new StringJoiner(", ", "{", "}");
        for(String key : BUNDLE.keys().toSeq().sort()) bundle.add(VectorsUiStyles.str(key) + ": " + VectorsUiStyles.str(BUNDLE.get(key)));
        out.add("\"bundle\": " + bundle);
    }
}
