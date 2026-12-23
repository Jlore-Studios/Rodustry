// Rodustry: original file (GPL-3.0).
// The game lane's vectors for the planets' dialog, played step by step as VectorsGameScreens' are. The sectors are the
// game's, with bases, presets and enemies that the recorder puts on them; what the dialog asks the renderer, the game's
// control and the other screens for is told. Written to RODUSTRY_OUT/vectors/planet-dialog.json for
// tests/core/ui/dialogs/PlanetDialog.spec.luau.
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsEditorDialogs.java tools/extract/VectorsGamePlanets.java
package rodustry;

import arc.*;
import arc.Graphics.*;
import arc.assets.*;
import arc.assets.loaders.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.Texture.*;
import arc.graphics.g2d.*;
import arc.graphics.g3d.*;
import arc.input.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.ScrollPane;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.content.TechTree.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.Objectives.*;
import mindustry.game.SectorInfo.*;
import mindustry.gen.*;
import mindustry.graphics.g3d.*;
import mindustry.world.blocks.LaunchAnimator;
import mindustry.io.*;
import mindustry.maps.generators.*;
import mindustry.type.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import mindustry.world.blocks.storage.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.*;
import java.util.StringJoiner;

import static rodustry.VectorsEditorDialogs.*;
import static rodustry.VectorsUiScreens.*;

public class VectorsGamePlanets{
    static final ObjectMap<String, String> BUNDLE = ObjectMap.of(
        "back", "bac", "ok", "ab", "campaign.serpulo", "a bb", "campaign.erekir", "b aa", "campaign.none", "abc abc", "campaign.difficulty", "a b c", "campaign.select", "cab", "campaign.rework.title", "bca", "campaign.rework.serpulo", "abc cab bca ".repeat(8),
        "complete", "abba", "locked", "bb", "map.multiplayer", "no map", "none.found", "aabb", "sector.abandon", "ba", "sector.changeicon", "ca", "sector.lockdown", "cab bca ".repeat(9), "sectors.enemybase", "a c", "sectors.export", "b a",
        "sectors.go", "ac", "sectors.import", "b c", "sectors.launch", "bc", "sectors.launchselect", "a b a", "sectors.nolaunchcandidate", "b b b", "sectors.production", "c c", "sectors.resources", "acb", "sectors.resume", "cc", "sectors.select", "aa",
        "sectors.stored", "cb", "sectors.underattack", "cba", "sectors.viewsubmission", "ccc", "sectors.vulnerable", "aba", "stats", "bab", "techtree", "cac", "savefail", "ccab", "sectorlist", "abca", "sectorlist.attacked", "a {0} b",
        "sectors.attempts", "caa", "sectors.threat", "bbc", "sectors.time", "abb", "sectors.wave", "baa", "unit.perminute", "b", "threat.low", "a", "threat.medium", "b", "threat.high", "c", "threat.extreme", "ab", "threat.eradication", "ac",
        "requirement.research", "b {0}", "requirement.capture", "c {0}", "requirement.core", "a {0}", "sectors.captured", "ababa", "overview", "acac");

    static class SomeNet extends mindustry.net.Net{
        static boolean on;
        SomeNet(){ super(null); }
        @Override public boolean server(){ return false; }
        @Override public boolean client(){ return on; }
        @Override public boolean active(){ return on; }
    }

    /** Which of a planet's sectors a tile's center is. */
    static String at(Planet planet, Vec3 v){
        for(Sector s : planet.sectors) if(s.tile.v == v) return s.id + " ";
        return "? ";
    }

    static String color(Color c){
        return VectorsUiStyles.bits(c.r, c.g, c.b, c.a) + " ";
    }

    /** Whether what the dialog asks the renderer for is told. */
    static boolean map;

    static void drew(String what, Object... args){
        if(!map) return;
        told.append(what).append(' ');
        for(Object o : args) told.append(o instanceof Color c ? color(c) : o instanceof Float f ? VectorsUiStyles.bits(f) + " " : o + " ");
    }

    /** A renderer with the real one's camera, which has the dialog draw what it draws, and says what that asks for. */
    static class SomePlanets extends PlanetRenderer{
        @Override public void render(PlanetParams params){
            cam.up.set(Vec3.Y);
            cam.resize(Core.graphics.getWidth(), Core.graphics.getHeight());
            params.camPos.setLength((params.planet.radius + params.planet.camRadius) * camLength + (params.zoom - 1f) * (params.planet.radius + params.planet.camRadius) * 2);
            if(params.otherCamPos != null){
                cam.position.set(params.otherCamPos).lerp(params.planet.position, params.otherCamAlpha).add(params.camPos);
            }else{
                cam.position.set(params.planet.position).add(params.camPos);
            }
            cam.lookAt(params.planet.position);
            cam.update();
            params.camUp.set(cam.up);
            params.camDir.set(cam.direction);
            if(map){
                params.renderer.renderSectors(params.planet);
                params.renderer.renderOverProjections(params.planet);
                params.renderer.renderProjections(params.planet);
            }
        }
        @Override public void drawArcLine(Planet planet, Vec3 a, Vec3 b){ drew("line", at(planet, a), at(planet, b)); }
        @Override public void drawArc(Planet planet, Vec3 a, Vec3 b, Color from, Color to, float length, float timeScale, int pointCount){
            drew("arc", at(planet, a), at(planet, b), from, to, length, timeScale, pointCount);
        }
        @Override public void drawArcLine(Planet planet, Vec3 a, Vec3 b, Color from, Color to, float length, float timeScale, int pointCount, float stroke){
            drew("arcline", at(planet, a), at(planet, b), from, to, length, timeScale, pointCount, stroke);
        }
        @Override public void drawBorders(Sector sector, Color base, float alpha){ drew("borders", sector.id, base, alpha); }
        @Override public void drawPlane(Sector sector, Runnable run){
            drew("plane", sector.id);
            run.run();
        }
        @Override public void fill(Sector sector, Color color, float offset){ drew("fill", sector.id, color, offset); }
        @Override public void drawSelection(Sector sector, float alpha){ drew("selected", sector.id, alpha); }
        @Override public void drawSelection(Sector sector, Color color, float stroke, float length){ drew("selection", sector.id, color, stroke, length); }
        @Override public void drawSpecialSelection(Sector sector, Color color, float stroke, float length){ drew("special", sector.id, color, stroke, length); }
    }

    static class SomeBatch extends VertexBatch3D{
        SomeBatch(){ super(false, false, 0); }
        @Override public void flush(int type){ drew("flush", type); }
    }

    static class SomeRenderer extends Renderer{
        @Override public void showLaunch(LaunchAnimator core){ told.append("rises "); }
    }

    /** What's launched, which waits till the case confirms it. */
    static class SomeLoadouts extends LaunchLoadoutDialog{
        static Runnable confirm;
        @Override public void show(CoreBlock core, Sector sector, Sector destination, Runnable confirm){
            told.append("loadout ").append(core.name).append(' ').append(sector.id).append(' ').append(destination.id).append(' ');
            SomeLoadouts.confirm = confirm;
        }
    }

    static class SomeControl extends Control{
        @Override public void playSector(Sector sector){ told.append("plays ").append(sector.id).append(' '); }
        @Override public void playSector(Sector origin, Sector sector){ told.append("plays ").append(origin == null ? "none" : origin.id).append(' ').append(sector.id).append(' '); }
    }

    static class SomeSaves extends Saves{
        static SaveSlot current;
        @Override public SaveSlot getCurrent(){ return current; }
    }

    static class SomeSlot extends Saves.SaveSlot{
        static boolean fails;
        SomeSlot(Saves saves, Fi file){ saves.super(file); }
        @Override public String getPlayTime(){ return meta.timePlayed + "a"; }
        @Override public void save(){
            told.append("saves ");
            if(fails) throw new IllegalStateException("abc");
        }
    }

    static class SomeCore extends CoreBlock.CoreBuild{
        SomeCore(CoreBlock block){ block.super(); }
        @Override public float launchDuration(){ return 20f; }
        @Override public void kill(){ told.append("kills "); }
    }

    static class SomeMinimap extends MinimapFragment{
        @Override public void hide(){ told.append("minimap "); }
    }

    static class SomeResearch extends ResearchDialog{
        @Override public arc.scene.ui.Dialog show(){ told.append("research "); return null; }
    }

    static class SomeRules extends CampaignRulesDialog{
        @Override public void show(Planet planet){ told.append("rules ").append(planet.name).append(' '); }
    }

    static class SomeUI extends UI{
        @Override public void showInfo(String info){ told.append("info ").append(info).append(' '); }
        @Override public void showInfoFade(String info){ told.append("fades ").append(info).append(' '); }
        @Override public void announce(String text, float duration){ told.append("announces ").append(text).append(' ').append(duration).append(' '); }
        @Override public void showConfirm(String text, Runnable confirmed){
            told.append("confirms ").append(text).append(' ');
            confirmed.run();
        }
        @Override public void showTextInput(String title, String text, int length, String def, Cons<String> confirmed){
            told.append("asks ").append(title).append(' ').append(text).append(' ').append(length).append(' ').append(def).append(' ');
            confirmed.get("cab a");
        }
        @Override public void showException(String text, Throwable e){ told.append("fails ").append(text).append(' ').append(e.getMessage()).append(' '); }
    }

    static class SomeAssets extends AssetManager{
        AssetDescriptor last;
        SomeAssets(){ super(name -> new Fi(name)); }
        @Override public AssetDescriptor load(String name, Class type, AssetLoaderParameters parameter){
            var p = (TextureLoader.TextureParameter)parameter;
            told.append("loads ").append(name).append(' ').append(p.minFilter).append(' ').append(p.magFilter).append(' ');
            return last = new AssetDescriptor(name, type, parameter);
        }
        @Override public void finishLoadingAsset(String name){
            last.loaded.get(Core.atlas.find(name.contains("serpulo") ? "sector-groundZero" : "error").texture);
        }
    }

    /** OpenGL, which does nothing. */
    static void gl(){
        InvocationHandler driver = (self, method, args) -> {
            if(method.getName().equals("glCheckFramebufferStatus")) return GL20.GL_FRAMEBUFFER_COMPLETE;
            if(method.getName().endsWith("iv") && method.getName().startsWith("glGet")) ((IntBuffer)args[args.length - 1]).put(0, 0);
            Class<?> type = method.getReturnType();
            return type == int.class ? (Object)1 : type == boolean.class ? (Object)false : type == String.class ? "" : null;
        };
        Core.gl = Core.gl20 = (GL20)Proxy.newProxyInstance(GL20.class.getClassLoader(), new Class<?>[]{GL20.class}, driver);
    }

    /** A timer whose clock only a case's steps move. */
    static class SomeTimer extends arc.util.Timer{
        static long clock;
        SomeTimer(){ stop(); }
        @Override public Task scheduleTask(Task task, float delay, float interval, int repeats){
            super.scheduleTask(task, delay, interval, repeats);
            try{
                put(task, Task.class, "executeTimeMillis", clock + (long)(delay * 1000));
            }catch(Exception e){
                throw new RuntimeException(e);
            }
            return task;
        }
        void pass(long millis){
            clock += millis;
            try{
                Method update = arc.util.Timer.class.getDeclaredMethod("update", long.class, long.class);
                update.setAccessible(true);
                update.invoke(this, clock, 0L);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        }
    }
    static SomeTimer timer;

    static void timer() throws Exception{
        arc.util.Timer.instance().stop();
        Field thread = arc.util.Timer.class.getDeclaredField("thread");
        thread.setAccessible(true);
        Object made = thread.get(null);
        timer = new SomeTimer();
        put(made, made.getClass(), "instance", timer);
    }

    static void put(Object object, Class<?> type, String name, Object value) throws Exception{
        Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        field.set(object, value);
    }

    static int mouseX, mouseY, height = 600, touches;
    static long now;
    static KeyCode held;
    static boolean shift, ctrl;

    static Planet serpulo, erekir;

    /** The sector that is this many steps from the first one, each to the neighbor of that number. */
    static Sector by(Planet planet, int... steps){
        Sector s = planet.sectors.get(planet == erekir ? 10 : 15);
        for(int step : steps) s = planet.sectors.get(s.tile.tiles[step].id);
        return s;
    }

    /** The sectors that the cases name by number. */
    static Sector[] all;

    static SectorPreset preset(SectorPreset p, Sector s, String name, boolean unlocked, TechNode node){
        p.sector = s;
        s.preset = p;
        p.planet = s.planet;
        p.localizedName = name;
        p.uiIcon = Core.atlas.find("sector-" + p.name);
        p.requireUnlock = true;
        if(unlocked) p.quietUnlock();
        p.techNode = node;
        return p;
    }

    static TechNode node(TechNode parent, UnlockableContent content, Objective... objectives){
        TechNode node = new TechNode(parent, content, new ItemStack[0]);
        node.objectives.addAll(objectives);
        return node;
    }

    static void base(Sector s, int played, boolean attacked, Object... items){
        SomeSlot slot = unmade(SomeSlot.class);
        slot.meta = unmade(SaveMeta.class);
        slot.meta.timePlayed = played;
        s.save = slot;
        s.info.waves = attacked;
        for(int i = 0; i < items.length; i += 2) s.info.items.set((Item)items[i], (Integer)items[i + 1]);
    }

    static ExportStat stat(float mean){
        ExportStat out = new ExportStat();
        out.mean = mean;
        return out;
    }

    static void sectors(){
        for(SectorPreset p : Vars.content.sectors()){
            p.sector = p.planet.sectors.first();
            p.alwaysUnlocked = p.requireUnlock = p.showHidden = p.overrideLaunchDefaults = p.allowLaunchLoadout = p.allowLaunchSchematics = p.addStartingItems = false;
            p.generator = new FileMapGenerator(new mindustry.maps.Map(StringMap.of("rules", "{loadout:[{item:copper,amount:100}]}")), p);
            p.captureWave = 0;
            p.description = null;
            p.techNode = null;
            p.techNodes.clear();
            p.shieldSectors.clear();
        }
        for(Planet planet : new Planet[]{serpulo, erekir}) for(Sector s : planet.sectors){
            s.preset = null;
            s.save = null;
            s.shieldTarget = null;
            s.info = new SectorInfo();
            s.generateEnemyBase = planet == serpulo && s.id % 23 == 4;
            s.threat = s.id % 7 / 6f;
        }
        Sector first = by(serpulo), attacked = by(serpulo, 0), enemy = by(serpulo, 1), locked = by(serpulo, 2), open = by(serpulo, 3), hidden = by(serpulo, 4),
            shielded = by(serpulo, 0, 3), numbered = by(serpulo, 3, 3), far = serpulo.sectors.get(200), theirs = by(erekir), other = by(erekir, 0), lone = by(serpulo, 4, 4);
        all = new Sector[]{first, attacked, enemy, locked, open, hidden, shielded, numbered, far, theirs, other, lone};
        for(int i = 0; i < all.length; i++) for(int j = 0; j < i; j++) if(all[i] == all[j]) throw new IllegalStateException(i + " is " + j);

        TechNode root = node(null, Items.copper);
        SectorPreset p = preset(SectorPresets.groundZero, first, "abc", true, null);
        p.alwaysUnlocked = p.addStartingItems = true;
        p.description = "abc bca cab ".repeat(8);
        p.captureWave = 15;
        base(first, 5000, false, Items.copper, 4000, Items.lead, 12345, Items.sand, 1, Items.coal, 70, Items.titanium, 900);
        first.info.resources.addAll(Items.copper, Items.lead, Liquids.water);
        first.info.attempts = 3;
        first.info.destination = attacked;
        first.info.production.put(Items.copper, stat(2.5f));
        first.info.production.put(Items.lead, stat(0.02f));
        first.info.production.put(Items.sand, stat(100f));
        first.info.production.put(Items.coal, stat(0.5f));
        first.info.production.put(Items.titanium, stat(7f));
        first.info.export.put(Items.copper, stat(1.5f));
        first.info.bestCoreType = Blocks.coreFoundation;

        base(attacked, 90000, true, Items.copper, 10);
        attacked.info.wave = 12;
        attacked.info.icon = "star";
        attacked.info.destination = first;
        attacked.info.export.put(Items.lead, stat(3f));
        first.info.imports.put(Items.lead, stat(3f));
        attacked.info.production.put(Items.lead, stat(0.001f));

        enemy.generateEnemyBase = true;
        locked.info.contentIcon = Items.lead;
        preset(SectorPresets.frozenForest, locked, "bca cab", false, node(root, SectorPresets.frozenForest, new Research(Items.copper), new Research(Items.thorium), new Research(Items.plastanium)));
        p = preset(SectorPresets.frontier, open, "cab", true, node(root, SectorPresets.frontier));
        p.overrideLaunchDefaults = true;
        p.allowLaunchSchematics = true;
        p.captureWave = 10;
        p = preset(SectorPresets.ruinousShores, hidden, "bb", false, null);
        p.requireUnlock = false;
        p.showHidden = true;
        p.captureWave = 30;
        p = preset(SectorPresets.windsweptIslands, shielded, "cc a", true, node(root, SectorPresets.windsweptIslands));
        p.shieldSectors.add(enemy);
        enemy.shieldTarget = shielded;
        base(far, 100, false);
        far.info.name = "aca";
        far.info.contentIcon = Blocks.duo;
        // one whose parent is a sector that has no base
        preset(SectorPresets.biomassFacility, lone, "ab ab", false, node(SectorPresets.frontier.techNode, SectorPresets.biomassFacility, new SectorComplete(SectorPresets.frontier)));

        preset(SectorPresets.onset, theirs, "acab", true, null).captureWave = 5;
    }

    static Case planets(String[] typed, Object... steps){
        Case c = dialog(typed);
        PlanetDialog[] d = {null};
        c.build = root -> {
            Core.settings.clear();
            mouseX = mouseY = -100;
            height = 600;
            touches = 0;
            now = 1000000000L;
            Vars.state = new GameState();
            Vars.universe = new Universe();
            Vars.player = Player.create();
            Vars.player.team(Team.sharded);
            Time.clear();
            timer.clear();
            Time.delta = 1.5f;
            Time.time = 20f;
            Time.globalTime = 30f;
            for(Seq<Content> kind : Vars.content.getContentMap()) for(Content content : kind) if(content instanceof UnlockableContent u){
                u.alwaysUnlocked = false;
                u.clearUnlock();
            }
            for(Item item : new Item[]{Items.copper, Items.lead, Items.sand}) item.quietUnlock();
            Blocks.duo.quietUnlock();
            UnitTypes.dagger.quietUnlock();
            sectors();
            for(Planet planet : Vars.content.planets()) planet.campaignRules = new CampaignRules();
            d[0] = new PlanetDialog();
            Vars.ui.planet = d[0];
            try{
                Camera3D cam = new Camera3D();
                cam.fov = 60f;
                cam.far = 150f;
                put(Vars.renderer.planets, PlanetRenderer.class, "cam", cam);
                put(d[0], PlanetDialog.class, "loadouts", unmade(SomeLoadouts.class));
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        };
        c.ops.put("show", v -> told.append(d[0].show() == d[0]).append(' '));
        c.ops.put("setup", v -> Reflect.invoke(PlanetDialog.class, d[0], "setup", new Object[]{}));
        c.ops.put("select", v -> d[0].showSelect(all[(int)v], s -> told.append("chosen ").append(s.id).append(' ')));
        // to the planets that are asked for, or a sector's planet's own
        c.ops.put("launchto", v -> d[0].showPlanetLaunch(all[(int)v % 100], v < 100 ? null : v < 200 ? Seq.with(erekir) : Seq.with(erekir, serpulo), s -> told.append("sent ").append(s.id).append(' ')));
        c.ops.put("overview", v -> d[0].showOverview());
        c.ops.put("sector", v -> d[0].selectSector(v < 0 ? null : all[(int)v]));
        c.ops.put("view", v -> d[0].viewPlanet(v % 10 == 1 ? erekir : v % 10 == 2 ? Planets.sun : serpulo, v >= 10));
        c.ops.put("look", v -> d[0].lookAt(all[(int)v]));
        c.ops.put("campaign", v -> Core.settings.put("campaignselect", v > 0));
        c.ops.put("remaps", v -> Vars.hadSerpuloRemaps = v > 0);
        c.ops.put("client", v -> SomeNet.on = v > 0);
        c.ops.put("mobile", v -> Vars.mobile = v > 0);
        c.ops.put("map", v -> map = v > 0);
        c.ops.put("debug", v -> PlanetDialog.debugSelect = v > 0);
        c.ops.put("numbers", v -> PlanetDialog.debugShowNumbers = v > 0);
        // what the dialog saves goes to a folder of the case's own: the game's is upstream's checkout
        c.ops.put("edit", v -> {
            PlanetDialog.debugSectorAttackEdit = v > 0;
            if(!(Core.files instanceof OwnFiles)) Core.files = new OwnFiles(Core.files);
        });
        c.ops.put("links", v -> Vars.showSectorSubmissions = v > 0);
        c.ops.put("launching", v -> d[0].launching = v > 0);
        c.ops.put("submitted", v -> { d[0].selected = serpulo.sectors.get((int)v); d[0].selected.generateEnemyBase = true; d[0].selectSector(d[0].selected); });
        c.ops.put("invasion", v -> serpulo.campaignRules.sectorInvasion = v > 0);
        c.ops.put("tall", v -> { height = (int)v; Core.scene.resize(width, height); Events.fire(new ResizeEvent()); });
        c.ops.put("shown", v -> all[(int)v].info.shown = true);
        c.ops.put("best", v -> all[0].info.bestCoreType = v > 0 ? Blocks.duo : Blocks.coreFoundation);
        c.ops.put("schematics", v -> SectorPresets.frontier.allowLaunchSchematics = v > 0);
        c.ops.put("based", v -> { if(v < 0) for(Planet planet : new Planet[]{serpulo, erekir}) for(Sector s : planet.sectors) s.save = null; else base(all[(int)v], 7, false); });
        c.ops.put("unlock", v -> { if(v < 0) for(Item item : Vars.content.items()) item.quietUnlock(); else all[(int)v].preset.quietUnlock(); });
        // the game that is played: a sector's, or a custom one
        c.ops.put("game", v -> {
            Vars.state = new GameState();
            Vars.state.rules.sector = v < 0 ? null : all[(int)v % 100];
            Vars.state.rules.waves = v >= 100;
            Vars.state.set(v == -2 ? GameState.State.menu : GameState.State.playing);
        });
        c.ops.put("over", v -> Vars.state.gameOver = v > 0);
        c.ops.put("core", v -> { if(v > 0) {
            SomeCore core = unmade(SomeCore.class);
            core.storageCapacity = 6000;
            core.items = new mindustry.world.modules.ItemModule();
            core.items.set(Items.copper, 5000);
            Vars.state.teams.get(Team.sharded).cores.add(core);
        } });
        c.ops.put("skip", v -> Core.settings.put("skipcoreanimation", v > 0));
        c.ops.put("saving", v -> { SomeSaves.current = v < 0 ? null : unmade(SomeSlot.class); SomeSlot.fails = v > 0; });
        c.ops.put("confirm", v -> SomeLoadouts.confirm.run());
        c.ops.put("resources", v -> { ItemSeq seq = new ItemSeq(); seq.add(Items.copper, (int)v); Vars.universe.updateLaunchResources(seq); });
        c.ops.put("later", v -> timer.pass((long)v));
        // how many ticks a frame is
        c.ops.put("delta", v -> Time.delta = v);
        c.ops.put("clock", v -> { Vars.universe.setSeconds(v); });
        // where a sector is on the screen, or a corner of it
        c.ops.put("mouse", v -> {
            Vec3 at = v < 0 ? new Vec3(-v, 100, 0) : all[(int)v].planet.project(all[(int)v], d[0].planets.cam, new Vec3());
            mouseX = (int)at.x;
            mouseY = (int)at.y;
        });
        // turns the camera so that a planet is behind this one's edge
        c.ops.put("toward", v -> {
            Vec3 other = (v == 1 ? erekir : v == 2 ? serpulo : Planets.sun).position;
            d[0].state.camPos.set(d[0].state.planet.position).sub(other).rotate(Vec3.Y, 20f);
        });
        // over a planet itself
        c.ops.put("planet", v -> {
            Vec3 at = d[0].planets.cam.project(new Vec3().set((v == 1 ? erekir : v == 2 ? Planets.sun : serpulo).position));
            mouseX = (int)at.x;
            mouseY = (int)at.y;
        });
        c.ops.put("slide", v -> { mouseX += (int)v; mouseY += (int)v / 2; });
        c.ops.put("down", v -> { touches++; Core.scene.touchDown(mouseX, mouseY, (int)v % 10, v >= 10 ? KeyCode.mouseRight : KeyCode.mouseLeft); });
        c.ops.put("drag", v -> Core.scene.touchDragged(mouseX, mouseY, (int)v));
        c.ops.put("up", v -> { touches--; Core.scene.touchUp(mouseX, mouseY, (int)v % 10, v >= 10 ? KeyCode.mouseRight : KeyCode.mouseLeft); });
        // the next tap on the map is a first one, and those after it follow at once: Java's detector goes by the real clock
        c.ops.put("wait", v -> {
            for(EventListener l : ((Element)Reflect.get(PlanetDialog.class, d[0], "mainView")).getListeners()) if(l instanceof ElementGestureListener g) try{
                put(g.getGestureDetector(), arc.input.GestureDetector.class, "lastTapButton", null);
                g.getGestureDetector().setTapCountInterval(1000000f);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("scroll", v -> told.append(Core.scene.getScrollFocus() == d[0]).append(' ').append(Core.scene.scrolled(0f, v)).append(' '));
        c.ops.put("key", v -> {
            KeyCode key = v == 0 ? KeyCode.escape : v == 1 ? mindustry.input.Binding.planetMap.value.key : KeyCode.z;
            told.append(Core.scene.keyDown(key)).append(' ');
        });
        c.ops.put("held", v -> { shift = v == 1; ctrl = v == 2; held = v == 2 ? KeyCode.s : v == 3 ? KeyCode.rightBracket : v == 4 ? KeyCode.leftBracket : null; });
        c.ops.put("tell", v -> {
            var state = d[0].state;
            told.append(d[0].mode).append(' ').append(d[0].selected == null ? "none" : d[0].selected.id).append(' ').append(d[0].hovered == null ? "none" : d[0].hovered.id).append(' ')
                .append(d[0].launchSector == null ? "none" : d[0].launchSector.id).append(' ').append(state.planet.name).append(' ')
                .append(VectorsUiStyles.bits(d[0].zoom, state.zoom, state.uiAlpha, state.camPos.x, state.camPos.y, state.camPos.z, state.otherCamAlpha, d[0].presetShow)).append(' ').append(state.otherCamPos == null).append(' ')
                .append(d[0].showed).append(' ').append(d[0].sectorsShown).append(' ').append(d[0].searchText).append(" [ ");
            for(Sector s : d[0].newPresets) told.append(s == null ? "none" : s.id).append(' ');
            told.append("] ").append(Core.settings.getString("lastplanet", "-")).append(' ').append(Core.settings.getBool("campaignselect")).append(' ').append(Vars.state.getState()).append(' ')
                .append(VectorsUiStyles.bits(Vars.universe.secondsf())).append(' ');
            for(Sector s : all) told.append(s.info.name).append(' ').append(s.info.icon).append(' ').append(s.info.contentIcon).append(' ').append(s.info.items.total).append(' ').append(s.info.hasCore).append(' ').append(s.info.shown).append(' ')
                .append(s.info.production.size).append(' ').append(s.generateEnemyBase).append(' ').append(s.preset).append(' ').append(Core.settings.has(s.planet.name + "-s-" + s.id + "-info")).append(' ');
        });
        // a dialog made anew, when this planet was the last one looked at, or one that isn't there
        c.ops.put("remake", v -> {
            Core.settings.put("lastplanet", v == 1 ? "erekir" : v == 2 ? "abc" : "serpulo");
            Vars.ui.planet = d[0] = new PlanetDialog();
        });
        c.ops.put("lock", v -> all[(int)v].preset.clearUnlock());
        c.ops.put("unlocked", v -> { for(Sector s : all) if(s.preset != null) told.append(s.preset.name).append(' ').append(s.preset.unlocked()).append(' '); });
        // the first sector is shielded by the second
        c.ops.put("shield", v -> all[(int)v / 100].shieldTarget = all[(int)v % 100]);
        c.ops.put("removed", v -> erekir.removed = v > 0);
        // a second star, with a planet of its own
        c.ops.put("star", v -> erekir.solarSystem = v > 0 ? erekir : Planets.sun);
        // what the second tap on a sector does, whatever its button says, and what is left to take along
        c.ops.put("play", v -> { Reflect.invoke(PlanetDialog.class, d[0], "playSelected", new Object[]{}); told.append(Vars.universe.getLaunchResources().total).append(' '); });
        c.ops.put("played", v -> all[1].save.meta.timePlayed = (int)v);
        // the mouse goes over the list of the bases, or off it, with the wheel nobody's yet
        c.ops.put("list", v -> {
            Core.scene.setScrollFocus(null);
            Element[] pane = {null};
            Core.scene.root.forEach(e -> { if(e instanceof ScrollPane) pane[0] = e; });
            Vec2 at = pane[0].localToStageCoordinates(new Vec2(pane[0].getWidth() / 2f, pane[0].getHeight() / 2f));
            Core.scene.mouseMoved(v > 0 ? 300 : (int)at.x, v > 0 ? 100 : (int)at.y);
        });
        // turns the camera so that a planet is straight behind this one
        c.ops.put("behind", v -> {
            Vec3 other = (v == 1 ? erekir : v == 2 ? serpulo : Planets.sun).position;
            d[0].state.camPos.set(d[0].state.planet.position).sub(other).setLength(4f);
        });
        c.ops.put("saved", v -> {
            Fi file = Core.files.local("planets/" + serpulo.name + ".json");
            told.append(file.exists() ? file.readString() : "none").append(' ');
        });
        c.after = () -> {
            if(Core.files instanceof OwnFiles own){
                own.folder.deleteDirectory();
                Core.files = own.real;
            }
            SomeNet.on = Vars.mobile = map = shift = ctrl = Vars.hadSerpuloRemaps = Vars.showSectorSubmissions = false;
            PlanetDialog.debugSelect = PlanetDialog.debugShowNumbers = PlanetDialog.debugSectorAttackEdit = false;
            erekir.removed = false;
            erekir.solarSystem = Planets.sun;
            held = null;
            width = 800;
            SomeSaves.current = null;
        };
        c.steps = steps;
        return c;
    }

    /** The game's files, but for the local ones, which are in a temporary folder. */
    static class OwnFiles implements Files{
        final Files real;
        final Fi folder = Fi.tempDirectory("rodustry-planets");

        OwnFiles(Files real){
            this.real = real;
        }

        @Override public Fi get(String path, FileType type){
            return type == FileType.local ? folder.child(path) : real.get(path, type);
        }
        @Override public String getExternalStoragePath(){ return real.getExternalStoragePath(); }
        @Override public boolean isExternalStorageAvailable(){ return real.isExternalStorageAvailable(); }
        @Override public String getLocalStoragePath(){ return folder.absolutePath() + "/"; }
        @Override public boolean isLocalStorageAvailable(){ return true; }
    }

    @Test
    public void write() throws Exception{
        record("planet-dialog", BUNDLE, VectorsGamePlanets::cases);
    }

    static final String[] NONE = {};

    static OrderedMap<String, Prov<Case>> all(){
        OrderedMap<String, Prov<Case>> out = new OrderedMap<>();
        // which campaign to play first, and a save whose sectors moved
        out.put("campaigns", () -> planets(NONE, "based", -1, "show", 0, "act", 0.1, "act", 0.5, "draw", 0, "press", 4, "act", 0.1, "press", 3, "act", 0.1, "draw", 0, "press", 5, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1,
            "remaps", 1, "show", 0, "act", 0.5, "act", 0.5, "draw", 0, "tell", 0, "press", 3, "act", 0.5, "act", 0.1, "act", 0.1, "show", 0, "act", 0.5, "tell", 0));
        out.put("erekir", () -> planets(NONE, "based", -1, "mobile", 1, "show", 0, "act", 0.5, "press", 4, "act", 0.1, "press", 5, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0));
        // each kind of sector
        out.put("look", () -> planets(NONE, "campaign", 1, "game", -2, "show", 0, "act", 0.1, "act", 0.5, "map", 1, "draw", 0, "map", 0, "tell", 0, "sector", 0, "act", 0.1, "sector", 1, "act", 0.1, "sector", 2, "act", 0.1, "sector", 3, "act", 0.1, "sector", 4, "act", 0.1, "sector", 5, "act", 0.1,
            "sector", 6, "act", 0.1, "sector", 7, "act", 0.1, "sector", 8, "act", 0.1, "sector", 11, "act", 0.1, "draw", 0, "tell", 0, "sector", -1, "act", 0.1, "tell", 0));
        // what's told of a base, and leaving it
        out.put("stats", () -> planets(new String[]{"ac", "ABC", "zz", ""}, "campaign", 1, "based", 4, "shown", 6, "show", 0, "act", 0.5, "sector", 0, "act", 0.1, "press", 2, "act", 0.5, "draw", 0, "press", 13, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "sector", 1, "press", 3, "act", 0.5, "draw", 0, "press", 12, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "game", 8, "core", 1, "sector", 8, "press", 3, "act", 0.5, "draw", 0, "press", 13, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "later", 115, "act", 0.1, "later", 1, "act", 0.1, "tell", 0));
        // the list of the bases
        out.put("list", () -> planets(new String[]{"ac", "ABC", "zz", ""}, "campaign", 1, "based", 4, "shown", 6, "show", 0, "act", 0.5, "text", 4, "act", 0.5, "draw", 0, "type", 0, "act", 0.1, "type", 1, "act", 0.1, "type", 2, "act", 0.1, "draw", 0, "type", 3, "act", 0.1, "press", 6, "act", 0.1, "tell", 0, "press", 11, "act", 0.1, "tell", 0, "text", 6, "act", 0.5));
        // a sector's icon and name
        out.put("icons", () -> planets(NONE, "campaign", 1, "game", -1, "show", 0, "act", 0.5, "sector", 8, "act", 0.1, "press", 1, "act", 0.1, "press", 2, "act", 0.5, "draw", 0, "press", 16, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0,
            "press", 2, "act", 0.5, "draw", 0, "press", 45, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "size", 500, "press", 2, "act", 0.5, "draw", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "size", 900, "press", 2, "act", 0.5, "draw", 0, "size", 700, "act", 0.1, "draw", 0, "press", 12, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0,
            "press", 2, "act", 0.5, "draw", 0, "press", 48, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "press", 2, "act", 0.5, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0));
        // launching, from the sector that is played, or another, or none
        out.put("launch", () -> planets(NONE, "campaign", 1, "game", 0, "core", 1, "saving", 0, "resources", 50, "show", 0, "act", 0.5, "sector", 0, "press", 3, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "show", 0, "act", 0.5, "sector", 1, "press", 4, "act", 0.5, "act", 0.1, "act", 0.1,
            "show", 0, "act", 0.5, "sector", 4, "press", 2, "act", 0.1, "tell", 0, "confirm", 0, "tell", 0, "act", 0.5, "later", 82, "act", 0.1, "later", 1, "act", 0.1, "later", 199, "act", 0.1, "later", 1, "act", 0.1, "tell", 0,
            "skip", 1, "saving", 1, "show", 0, "act", 0.5, "sector", 4, "press", 2, "confirm", 0, "later", 132, "act", 0.1, "later", 1, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0,
            "skip", 0, "saving", -1, "best", 1, "over", 1, "show", 0, "act", 0.5, "sector", 4, "press", 2, "over", 0, "game", 1, "core", 1, "confirm", 0, "later", 83, "act", 0.1, "later", 149, "act", 0.1, "later", 1, "act", 0.1, "later", 200, "act", 0.1, "tell", 0,
            "schematics", 0, "show", 0, "act", 0.5, "sector", 4, "press", 2, "game", -1, "confirm", 0, "later", 133, "act", 0.5, "tell", 0));
        // launching without a base, or where that can't be
        out.put("free", () -> planets(NONE, "campaign", 1, "based", -1, "show", 0, "act", 0.5, "sector", 0, "draw", 0, "press", 2, "act", 0.5, "tell", 0, "based", 0, "show", 0, "act", 0.5, "sector", 0, "act", 0.1, "sector", 4, "act", 0.1, "draw", 0, "press", 2, "sector", 3, "act", 0.1, "debug", 1, "sector", 3, "act", 0.1, "draw", 0,
            "sector", 7, "act", 0.1, "draw", 0, "press", 3, "tell", 0, "sector", 8, "act", 0.1, "unlock", 3, "sector", 3, "act", 0.1, "draw", 0));
        // picking a sector for something
        out.put("select", () -> planets(NONE, "campaign", 1, "select", 0, "act", 0.5, "map", 1, "draw", 0, "map", 0, "tell", 0, "sector", 1, "act", 0.1, "draw", 0, "press", 4, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "select", 9, "act", 0.5, "sector", 4, "act", 0.1, "draw", 0, "tell", 0));
        // from one planet to another
        out.put("planets", () -> planets(NONE, "campaign", 1, "launchto", 100, "act", 0.1, "map", 1, "draw", 0, "tell", 0, "act", 0.5, "tell", 0, "act", 3, "act", 3, "draw", 0, "tell", 0, "sector", 10, "act", 0.1, "map", 0, "draw", 0, "press", 3, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0,
            "launchto", 200, "act", 0.5, "draw", 0, "tell", 0, "view", 11, "act", 0.5, "draw", 0, "sector", 10, "act", 0.1, "draw", 0, "tell", 0, "launchto", 0, "act", 0.5, "tell", 0));
        // looking at another
        out.put("views", () -> planets(NONE, "campaign", 1, "based", 9, "show", 0, "act", 0.5, "draw", 0, "view", 0, "view", 1, "act", 0.5, "draw", 0, "tell", 0, "view", 0, "view", 11, "act", 0.1, "tell", 0, "debug", 1, "view", 2, "act", 0.1, "tell", 0, "show", 0, "act", 0.1, "draw", 0, "press", 1, "press", 4, "tell", 0, "overview", 0, "act", 0.1, "draw", 0));
        // the pointer over the map: over a sector, picking it, and playing it with a second tap
        out.put("pointer", () -> planets(NONE, "campaign", 1, "game", 1, "show", 0, "act", 0.5, "look", 0, "act", 0.1, "draw", 0, "mouse", 0, "act", 0.1, "act", 0.1, "down", 0, "up", 0, "act", 0.1, "tell", 0, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "tell", 0, "map", 1, "look", 0, "act", 0.1, "draw", 0, "mouse", 0, "act", 0.1, "act", 0.1, "tell", 0,
            "wait", 2, "down", 0, "up", 0, "act", 0.1, "draw", 0, "tell", 0, "down", 0, "up", 0, "tell", 0, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0,
            "show", 0, "act", 0.1, "look", 3, "act", 0.1, "draw", 0, "mouse", 3, "act", 0.1, "act", 0.1, "draw", 0, "tell", 0, "wait", 2, "down", 0, "up", 0, "act", 0.1, "tell", 0, "look", 7, "act", 0.1, "draw", 0, "mouse", 7, "act", 0.1, "act", 0.1, "draw", 0, "wait", 2, "down", 0, "up", 0, "act", 0.1, "tell", 0, "debug", 1, "wait", 2, "down", 0, "up", 0, "act", 0.1, "draw", 0, "tell", 0, "down", 0, "up", 0, "act", 0.1, "tell", 0,
            "look", 6, "act", 0.1, "draw", 0, "mouse", 6, "act", 0.1, "act", 0.1, "wait", 2, "down", 10, "up", 10, "act", 0.1, "tell", 0, "wait", 2, "down", 0, "up", 0, "act", 0.1, "tell", 0, "key", 0, "tell", 0, "key", 2, "look", 2, "act", 0.1, "draw", 0, "mouse", 2, "act", 0.1, "act", 0.1, "draw", 0, "look", 1, "act", 0.1, "draw", 0, "mouse", 1, "act", 0.1, "act", 0.1, "draw", 0, "tell", 0));
        // one that can't be played, tapped twice, and what a picker's and a launch's pointer is over
        out.put("over", () -> planets(NONE, "campaign", 1, "show", 0, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "map", 1, "look", 5, "act", 0.1, "draw", 0, "mouse", 5, "act", 0.1, "act", 0.1, "draw", 0, "wait", 2, "down", 0, "up", 0, "act", 0.1, "draw", 0, "tell", 0, "sector", 3, "look", 3, "act", 0.1, "draw", 0, "mouse", 3, "act", 0.1, "act", 0.1, "wait", 0, "down", 0, "up", 0, "down", 0, "up", 0, "act", 0.1, "tell", 0,
            "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "select", 0, "act", 0.1, "look", 4, "act", 0.1, "draw", 0, "mouse", 4, "act", 0.1, "act", 0.1, "draw", 0, "look", 1, "act", 0.1, "draw", 0, "mouse", 1, "act", 0.1, "act", 0.1, "draw", 0, "wait", 2, "down", 0, "up", 0, "act", 0.1, "tell", 0, "launchto", 300, "act", 0.1, "view", 0, "act", 0.1, "act", 0.1, "draw", 0, "look", 0, "act", 0.1, "draw", 0, "mouse", 0, "act", 0.1, "act", 0.1, "draw", 0, "look", 3, "act", 0.1, "draw", 0, "mouse", 3, "act", 0.1, "act", 0.1, "draw", 0, "wait", 2, "down", 0, "up", 0, "act", 0.1, "tell", 0));
        // dragging the planet, and zooming with the wheel or two fingers
        out.put("drag", () -> planets(NONE, "campaign", 1, "show", 0, "act", 0.5, "key", 1, "tell", 0, "delta", 200, "act", 0.1, "delta", 1.5, "look", 0, "act", 0.1, "draw", 0, "act", 0.1, "mouse", -300, "down", 0, "slide", 40, "drag", 0, "tell", 0, "slide", -90, "drag", 0, "up", 0, "act", 0.1, "tell", 0,
            "down", 0, "slide", 700, "drag", 0, "slide", 700, "drag", 0, "slide", 700, "drag", 0, "up", 0, "act", 0.1, "tell", 0, "scroll", 1, "act", 0.1, "tell", 0, "scroll", 20, "act", 0.1, "act", 0.5, "act", 0.5, "act", 0.5, "map", 1, "draw", 0, "tell", 0, "scroll", -50, "act", 0.1, "tell", 0,
            "mouse", -300, "down", 0, "slide", 100, "down", 1, "slide", 60, "drag", 1, "tell", 0, "slide", -60, "drag", 1, "tell", 0, "up", 1, "up", 0, "act", 0.1, "tell", 0, "down", 0, "down", 1, "slide", 30, "drag", 1, "tell", 0, "up", 1, "up", 0, "key", 1, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0));
        // a tap on another planet, seen from this one
        out.put("tap", () -> planets(NONE, "campaign", 1, "based", 9, "show", 0, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "scroll", 50, "act", 0.5, "act", 0.5, "act", 0.5, "toward", 1, "draw", 0, "planet", 1, "wait", 2, "down", 0, "up", 0, "act", 0.1, "tell", 0, "act", 0.1, "draw", 0, "planet", 1, "wait", 2, "down", 0, "up", 0, "act", 0.1, "tell", 0, "toward", 2, "draw", 0, "planet", 2, "wait", 2, "down", 0, "up", 0, "act", 0.1, "tell", 0));
        // new sectors, shown one by one, and what stops that
        out.put("news", () -> planets(NONE, "campaign", 1, "game", 0, "show", 0, "tell", 0, "act", 0.1, "tell", 0, "delta", 18, "act", 0.1, "tell", 0, "delta", 1.5, "act", 0.1, "tell", 0, "delta", 122.5, "act", 0.1, "tell", 0, "delta", 1.5, "act", 0.1, "tell", 0, "mouse", -300, "down", 0, "slide", 50, "drag", 0, "up", 0, "tell", 0,
            "delta", 25, "act", 0.1, "tell", 0, "key", 0, "tell", 0, "mouse", -300, "down", 0, "slide", 50, "drag", 0, "up", 0, "tell", 0, "delta", 1.5, "act", 0.1, "tell", 0, "show", 0, "tell", 0, "launchto", 100, "act", 0.1, "act", 0.1, "tell", 0));
        // invasions, a sector's links, and the numbers of the sectors
        out.put("invaded", () -> planets(NONE, "campaign", 1, "invasion", 1, "links", 1, "show", 0, "act", 0.5, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "map", 1, "sector", 0, "act", 0.1, "draw", 0, "tell", 0, "sector", 1, "act", 0.1, "draw", 0, "sector", 8, "act", 0.1, "submitted", 86, "act", 0.1, "tell", 0));
        out.put("edit", () -> planets(NONE, "campaign", 1, "edit", 1, "numbers", 1, "show", 0, "act", 0.1, "map", 1, "draw", 0, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "clock", 100, "held", 3, "act", 0.1, "tell", 0, "held", 4, "act", 0.1, "act", 0.1, "tell", 0, "held", 0, "look", 7, "act", 0.1, "draw", 0, "mouse", 7, "act", 0.1, "act", 0.1, "tell", 0,
            "held", 1, "wait", 2, "down", 10, "up", 10, "tell", 0, "act", 0.1, "draw", 0, "wait", 2, "down", 10, "up", 10, "tell", 0, "held", 0, "wait", 2, "down", 0, "up", 0, "act", 0.1, "tell", 0, "held", 2, "act", 0.1, "saved", 0, "held", 0, "wait", 2, "down", 10, "up", 10, "act", 0.5, "draw", 0));
        out.put("tall", () -> planets(NONE, "campaign", 1, "mobile", 1, "show", 0, "act", 0.5, "tall", 1000, "act", 0.1, "draw", 0, "tell", 0, "mobile", 0, "act", 0.1, "draw", 0, "sector", 1, "act", 0.1, "tall", 600, "act", 0.1, "draw", 0));
        // opened again, after another use has left its marks, and from another planet's sector
        out.put("again", () -> planets(NONE, "campaign", 1, "game", 0, "show", 0, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "scroll", 5, "act", 0.5, "launching", 1, "sector", 4, "tell", 0, "game", 9, "show", 0, "tell", 0, "act", 0.1, "draw", 0, "tell", 0,
            "view", 2, "game", -1, "show", 0, "tell", 0, "act", 0.1, "launching", 1, "scroll", 5, "act", 0.5, "sector", 4, "lock", 9, "unlocked", 0, "launchto", 100, "tell", 0, "unlocked", 0, "act", 0.1, "draw", 0, "launching", 1, "scroll", 5, "act", 0.5, "tell", 0, "select", 1, "tell", 0, "act", 0.1, "draw", 0, "tell", 0,
            "launching", 1, "scroll", 5, "act", 0.5, "setup", 0, "tell", 0, "remake", 1, "tell", 0, "remake", 2, "tell", 0, "show", 0, "act", 0.1, "tell", 0));
        // the camera's flight to another planet, to its end
        out.put("flight", () -> planets(NONE, "campaign", 1, "launchto", 100, "act", 0.1, "map", 1, "draw", 0, "tell", 0, "delta", 200, "act", 0.1, "tell", 0, "draw", 0, "delta", 1.5, "act", 0.1, "tell", 0, "launchto", 200, "delta", 200, "act", 0.1, "view", 0, "view", 11, "act", 0.1, "tell", 0, "debug", 1, "view", 12, "act", 0.1, "tell", 0, "draw", 0));
        // two fingers before any one was lifted, and dragging past the poles
        out.put("pinch", () -> planets(NONE, "campaign", 1, "show", 0, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "act", 0.1, "tell", 0, "mouse", -300, "down", 0, "slide", 100, "down", 1, "slide", 60, "drag", 1, "tell", 0, "up", 1, "up", 0, "act", 0.1,
            "down", 0, "slide", 300, "drag", 0, "tell", 0, "slide", 900, "drag", 0, "tell", 0, "slide", 900, "drag", 0, "tell", 0, "slide", -900, "drag", 0, "slide", -1900, "drag", 0, "tell", 0, "slide", -1900, "drag", 0, "tell", 0, "up", 0));
        // what the map draws between sectors: shields nobody can reach, or whose sector is won, and launches
        out.put("arcs", () -> planets(NONE, "campaign", 1, "game", -1, "show", 0, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "map", 1, "draw", 0, "based", 2, "draw", 0, "based", -1, "draw", 0, "based", 6, "draw", 0, "based", -1, "based", 0, "shield", 204, "draw", 0, "shield", 411, "draw", 0, "shield", 1104, "draw", 0,
            "lock", 0, "lock", 4, "draw", 0, "game", 4, "show", 0, "key", 0, "act", 0.1, "sector", 4, "act", 0.1, "draw", 0, "based", -1, "game", 4, "show", 0, "sector", 4, "act", 0.1, "draw", 0, "game", 101, "based", 1, "show", 0, "sector", 11, "act", 0.1, "draw", 0, "sector", 7, "act", 0.1, "draw", 0));
        // a planet the game no longer has, and one behind another
        out.put("gone", () -> planets(NONE, "campaign", 1, "based", 9, "show", 0, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "draw", 0, "removed", 1, "show", 0, "act", 0.1, "draw", 0, "debug", 1, "show", 0, "act", 0.1, "draw", 0, "removed", 0, "show", 0, "act", 0.1, "draw", 0, "view", 1, "delta", 200, "act", 0.1, "delta", 1.5,
            "behind", 2, "draw", 0, "planet", 1, "wait", 2, "down", 0, "up", 0, "act", 0.1, "tell", 0));
        // no base is asked about once there is one; a base that is attacked comes first, however long the others were played
        out.put("asked", () -> planets(new String[]{"ac"}, "game", -1, "show", 0, "act", 0.1, "act", 0.5, "draw", 0, "tell", 0, "campaign", 1, "played", 3, "show", 0, "act", 0.1, "text", 3, "act", 0.5, "draw", 0, "type", 0, "act", 0.1, "tell", 0, "setup", 0, "tell", 0, "act", 0.1, "press", 2, "tell", 0,
            "sector", 1, "act", 0.1, "press", 2, "act", 0.5, "press", 12, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0));
        // leaving a base that nothing was written of yet
        out.put("left", () -> planets(NONE, "campaign", 1, "game", -1, "show", 0, "act", 0.1, "act", 0.5, "sector", 8, "tell", 0, "press", 3, "act", 0.5, "press", 13, "act", 0.5, "tell", 0));
        // playing what can't be, and a launch from nowhere
        out.put("played", () -> planets(NONE, "campaign", 1, "game", -1, "show", 0, "act", 0.1, "act", 0.5, "resources", 50, "sector", -1, "play", 0, "tell", 0, "sector", 3, "play", 0, "tell", 0, "lock", 9, "sector", 9, "play", 0, "tell", 0, "based", 3, "sector", 3, "play", 0, "tell", 0, "based", -1, "show", 0, "sector", 4, "play", 0, "act", 0.1, "tell", 0,
            "show", 0, "resources", 50, "sector", 5, "play", 0, "act", 0.1, "tell", 0));
        // from planet to planet with a sector picked, zoomed out, and one that has no sectors
        out.put("roam", () -> planets(NONE, "campaign", 1, "star", 1, "based", 9, "show", 0, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "draw", 0, "sector", 0, "act", 0.1, "scroll", 50, "act", 0.1, "map", 1, "look", 7, "draw", 0, "mouse", 7, "act", 0.1, "draw", 0, "act", 0.1, "draw", 0, "view", 1, "tell", 0, "act", 0.1, "draw", 0, "tell", 0, "lock", 9, "draw", 0,
            "delta", 200, "act", 0.1, "tell", 0, "draw", 0, "launchto", 200, "act", 0.1, "delta", 1.5, "view", 0, "view", 11, "act", 0.1, "act", 0.1, "tell", 0, "debug", 1, "view", 2, "sector", 0, "act", 0.1, "tell", 0, "show", 0, "act", 0.1, "draw", 0));
        // what players have made of an enemy's sector
        out.put("links", () -> planets(NONE, "campaign", 1, "links", 1, "game", -1, "show", 0, "act", 0.1, "act", 0.5, "submitted", 76, "act", 0.1, "tell", 0, "draw", 0, "debug", 1, "submitted", 76, "act", 0.1, "draw", 0, "press", 3, "submitted", 47, "act", 0.1, "press", 3, "submitted", 225, "act", 0.1, "submitted", 5, "act", 0.1, "draw", 0));
        // another sector is given a preset, which its own loses
        out.put("presets", () -> planets(NONE, "campaign", 1, "edit", 1, "show", 0, "key", 0, "delta", 200, "act", 0.1, "delta", 1.5, "map", 1, "look", 7, "act", 0.1, "draw", 0, "mouse", 7, "act", 0.1, "act", 0.1, "wait", 2, "down", 10, "up", 10, "act", 0.5, "press", 12, "act", 0.5, "act", 0.1, "act", 0.1, "tell", 0, "draw", 0));
        // the wheel over the list of the bases, and the button that goes back
        out.put("asides", () -> planets(NONE, "campaign", 1, "show", 0, "key", 0, "delta", 200, "act", 0.1, "act", 0.5, "delta", 1.5, "scroll", 1, "press", 4, "act", 0.5, "act", 0.5, "act", 0.1, "list", 0, "act", 0.1, "act", 0.1, "scroll", 1, "list", 1, "act", 0.1, "act", 0.1, "scroll", 1, "text", 0, "act", 0.5, "act", 0.1, "act", 0.1, "act", 0.5, "tell", 0));
        out.put("client", () -> planets(NONE, "client", 1, "show", 0, "act", 0.1, "tell", 0));
        return out;
    }

    static void cases(StringJoiner out) throws Exception{
        host();
        gl();
        timer();
        serpulo = Planets.serpulo;
        erekir = Planets.erekir;
        // the real one's queue, and a player's browser
        Core.app = new arc.mock.MockApplication(){
            @Override public void post(Runnable run){ app.post(run); }
            @Override public boolean openURI(String uri){
                told.append("opens ").append(uri).append(' ');
                return true;
            }
        };
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return width; }
            @Override public int getHeight(){ return height; }
            @Override public int getBackBufferWidth(){ return width; }
            @Override public int getBackBufferHeight(){ return height; }
            @Override public float getDeltaTime(){ return 0.25f; }
        };
        Core.input = new MockInput(){
            @Override public int mouseX(){ return mouseX; }
            @Override public int mouseY(){ return mouseY; }
            @Override public int mouseX(int pointer){ return mouseX; }
            @Override public int mouseY(int pointer){ return mouseY; }
            @Override public int getTouches(){ return touches; }
            @Override public boolean isTouched(int pointer){ return pointer < touches; }
            @Override public long getCurrentEventTime(){ return now; }
            @Override public boolean shift(){ return shift; }
            @Override public boolean ctrl(){ return ctrl; }
            @Override public boolean keyDown(KeyCode key){ return key == held; }
            @Override public boolean keyTap(KeyCode key){ return key == held; }
        };
        Core.assets = new SomeAssets();
        Core.settings.setJson(JsonIO.json);
        Vars.net = new SomeNet();
        Vars.renderer = unmade(SomeRenderer.class);
        SomePlanets renderer = unmade(SomePlanets.class);
        put(renderer, PlanetRenderer.class, "batch", unmade(SomeBatch.class));
        Vars.renderer.planets = renderer;
        Vars.control = unmade(SomeControl.class);
        Vars.control.saves = unmade(SomeSaves.class);
        Vars.ui = unmade(SomeUI.class);
        Vars.ui.minimapfrag = unmade(SomeMinimap.class);
        Vars.ui.research = unmade(SomeResearch.class);
        Vars.ui.campaignRules = unmade(SomeRules.class);
        for(Planet planet : Vars.content.planets()){
            planet.localizedName = "ab " + planet.id;
            planet.position.set(planet.id * 10, planet.id % 3, planet.id * 4);
        }
        for(ContentType type : Vars.defaultContentIcons) for(Content content : Vars.content.getBy(type)) if(content instanceof UnlockableContent u && u.uiIcon == null) u.uiIcon = Core.atlas.find("error");
        Events.on(SectorLaunchLoadoutEvent.class, e -> told.append("launched ").append(e.sector.id).append(' ').append(e.from.id).append(' ').append(e.loadout.tiles.size).append(' '));

        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        for(ObjectMap.Entry<String, Prov<Case>> entry : all().entries()) cases.add(VectorsUiStyles.str(entry.key) + ": " + play(entry.value.get()));
        out.add("\"cases\": " + cases);
        StringJoiner bundle = new StringJoiner(", ", "{", "}");
        for(String key : BUNDLE.keys().toSeq().sort()) bundle.add(VectorsUiStyles.str(key) + ": " + VectorsUiStyles.str(BUNDLE.get(key)));
        out.add("\"bundle\": " + bundle);
    }
}
