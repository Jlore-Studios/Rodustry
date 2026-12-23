// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for the dialogs of mindustry.ui.dialogs about a game: its saves, its menu and its end, as
// VectorsArcDialogs' are, whose header has the format. Written to RODUSTRY_OUT/vectors/savedialogs.json for
// tests/core/ui/dialogs/:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsArcDialogs.java tools/extract/VectorsArcMapDialogs.java tools/extract/VectorsArcSaveDialogs.java
//
// Besides VectorsArcMapDialogs' steps: slot, a click on the nth button without a text, which is a save's, and hold and
// release, a press on the nth ImageButton.
package rodustry;

import arc.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.math.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.ctype.*;
import mindustry.editor.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.Saves.*;
import mindustry.io.*;
import mindustry.maps.*;
import mindustry.maps.Map;
import mindustry.mod.*;
import mindustry.mod.data.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.util.*;

import static rodustry.VectorsArcDialogs.*;
import static rodustry.VectorsArcMapDialogs.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsArcSaveDialogs{
    static final String[] TEXTS = {"back", "bac", "save.map", "a {0}", "save.wave", "b {0}", "save.autosave", "c {0}", "save.playtime", "abc {0}", "on", "aa", "off", "bb", "unknown", "0", "savefail", "ccb", "mod.missing", "abc {0} cab",
        "mode.survival.name", "abc", "mode.sandbox.name", "bca", "mode.attack.name", "Cab", "mode.pvp.name", "caB", "gameover.pvp", "a {0} b", "sector.lost", "{0} abc", "stats.wave", "abc", "stats.unitsCreated", "a", "stats.enemiesDestroyed", "b c",
        "stats.built", "cab bca abc cab bca abc cab bca abc cab bca abc cab bca abc cab bca abc cab", "stats.destroyed", "Cab", "stats.deconstructed", "abc abc", "stats.playtime", "ab", "difficulty.guide", "abc cab bca abc cab bca abc cab bca"};

    static final boolean[] client = {false}, server = {false};
    static boolean tests, hidden;

    static class ToldUI extends Asking{
        @Override public void loadAnd(String text, Runnable run){
            told.append("loads ").append(text).append(' ');
            run.run();
        }
    }

    static class ToldLoading extends LoadingFragment{
        @Override public void show(String text){ told.append("loading ").append(text).append(' '); }
        @Override public void hide(){ told.append("loaded "); }
    }

    static class ToldPaused extends PausedDialog{
        @Override public void hide(){ told.append("resumes "); }
        @Override public boolean checkPlaytest(){
            told.append("checks ");
            return tests;
        }
    }

    static class ToldLogic extends Logic{
        @Override public void reset(){ told.append("resets "); }
    }

    static class ToldControl extends Control{
        boolean high;
        @Override public boolean isHighScore(){ return high; }
    }

    static class ToldPlanet extends PlanetDialog{
        @Override public Dialog show(){ told.append("planet "); return this; }
        @Override public void abandonSectorConfirm(Sector sector, Runnable run){
            told.append("abandons ").append(sector == null ? "-" : sector.id).append(' ');
            run.run();
        }
    }

    static class ToldCampaign extends CampaignRulesDialog{
        @Override public void show(Planet planet){ told.append("rules of ").append(planet.name).append(' '); }
    }

    static class ToldSettings extends SettingsMenuDialog{ @Override public Dialog show(){ told.append("settings "); return this; } }
    static class ToldHost extends HostDialog{ @Override public Dialog show(){ told.append("host "); return this; } }
    static class ToldDatabase extends DatabaseDialog{ @Override public Dialog show(){ told.append("database "); return this; } }
    static class ToldResearch extends ResearchDialog{ @Override public Dialog show(){ told.append("research "); return this; } }
    static class ToldText extends FullTextDialog{ @Override public void show(String title, String text){ told.append("text ").append(title).append(' ').append(text).append(' '); } }
    static class ToldEditor extends MapEditorDialog{
        @Override public void resumeEditing(){ told.append("edits "); }
        @Override public void resumeAfterPlaytest(Map map){ told.append("tested ").append(map.name()).append(' '); }
    }
    static class ToldClient extends NetClient{ @Override public void disconnectQuietly(){ told.append("leaves "); } }

    static class ToldSaves extends Saves{
        Texture picture;

        SaveSlot slot(int index, long stamp, long played, String map, int wave, String rules, String... tags){
            SaveSlot slot = this.new SaveSlot(new Fi("/tmp/abcSaves/" + index + ".msav")){
                @Override public void load(){
                    told.append("opens ").append(index).append(' ');
                    if(getWave() == 8) throw new SaveIO.SaveException(new RuntimeException("no"));
                    if(getWave() == 9) throw new IllegalStateException("not at all");
                }
                @Override public void save(){
                    told.append("saves ").append(index).append(' ');
                    if(getWave() == 8) throw new SaveIO.SaveException(new RuntimeException("no"));
                }
                @Override public Texture previewTexture(){ return index % 2 == 0 ? picture : null; }
                @Override public void exportFile(Fi to){ told.append("exports ").append(index).append(' ').append(to.name()).append(' '); }
                @Override public String getDate(){ return "abc " + getTimestamp(); }
                @Override public void delete(){
                    told.append("deletes ").append(index).append(' ');
                    getSaveSlots().remove(this, true);
                }
            };
            slot.meta = new SaveMeta(11, stamp, played, 146, map, wave, JsonIO.read(Rules.class, rules), StringMap.of((Object[])tags));
            getSaveSlots().add(slot);
            return slot;
        }

        @Override public SaveSlot addSave(String name){
            told.append("adds ").append(name).append(' ');
            SaveSlot slot = slot(20 + getSaveSlots().size, 9000, 0, null, 1, "{}");
            slot.setName(name);
            return slot;
        }

        @Override public SaveSlot importSave(Fi file){
            told.append("imports ").append(file.name()).append(' ');
            if(file.name().equals("b.msav")) throw new RuntimeException("no");
            return addSave(file.nameWithoutExtension());
        }

        void current(SaveSlot slot){ set(Saves.class, this, "current", slot); }
    }

    static ToldSaves saves;
    static ToldControl control;

    /** What every case has: an interface that tells, and saves. */
    static void game(){
        // what the last case left to run
        arc.util.Timer.instance().clear();
        client[0] = server[0] = tests = false;
        // what a game came to is told in numbers
        for(char ch : "0123456789".toCharArray()) Fonts.outline.getData().setGlyph(ch, Fonts.outline.getData().getGlyph('a'));
        // as UI.loadSync leaves them
        Fonts.def.getData().markupEnabled = Fonts.outline.getData().markupEnabled = true;
        Vars.net = new mindustry.net.Net(null){
            @Override public boolean active(){ return online[0]; }
            @Override public boolean client(){ return client[0]; }
            @Override public boolean server(){ return server[0]; }
            @Override public void reset(){ told.append("disconnects "); }
            @Override public void send(Object object, boolean reliable){ told.append("sends ").append(object.getClass().getSimpleName()).append(' '); }
        };
        Log.logger = (level, text) -> told.append(level).append(' ').append(text.split("\n")[0]).append(' ');
        Vars.ui = blank(ToldUI.class);
        Vars.ui.loadfrag = blank(ToldLoading.class);
        Vars.ui.paused = blank(ToldPaused.class);
        Vars.ui.planet = blank(ToldPlanet.class);
        Vars.ui.campaignRules = blank(ToldCampaign.class);
        Vars.ui.settings = blank(ToldSettings.class);
        Vars.ui.host = blank(ToldHost.class);
        Vars.ui.database = blank(ToldDatabase.class);
        Vars.ui.research = blank(ToldResearch.class);
        Vars.ui.fullText = blank(ToldText.class);
        Vars.ui.editor = blank(ToldEditor.class);
        Vars.ui.hudfrag = blank(HudFragment.class);
        Vars.logic = blank(ToldLogic.class);
        Vars.netClient = blank(ToldClient.class);
        Core.assets = null;
        Vars.maps = new ToldMaps();
        Core.assets = new arc.assets.AssetManager();
        Vars.maps.all().add(map("abc", 5, true, 1, 2, "name", "abc"));
        control = blank(ToldControl.class);
        Vars.control = control;
        control.saves = saves = new ToldSaves();
        control.high = false;
        for(Planet planet : Vars.content.planets()) planet.localizedName = planet.name;
        for(Item item : Vars.content.items()){
            item.uiIcon = Core.atlas.find("item-" + item.name);
            item.localizedName = item.name;
        }
        for(Weather weather : Vars.content.<Weather>getBy(ContentType.weather)) weather.localizedName = weather.name;
        Vars.confirmExit = true;
        Vars.disableSave = false;
        Vars.steam = false;
        Vars.mobile = false;
        Vars.platform = new Platform(){
            @Override public void showFileChooser(FileChooser.FileChooserParams params){
                told.append("asks ").append(params.open).append(' ').append(params.fileName).append(' ').append(String.join(",", params.extensions)).append(' ');
                asked = params;
            }
            @Override public void updateLobby(){ told.append("lobby "); }
            @Override public void inviteFriends(){ told.append("invites "); }
        };
    }

    static FileChooser.FileChooserParams asked;

    static void trying(Runnable run){
        try{
            run.run();
        }catch(RuntimeException e){
            told.append("thrown ").append(e.getClass().getSimpleName()).append(' ').append(e.getMessage()).append(' ');
        }
    }

    static Play newGame(){
        Play c = newPlay();
        c.ops.put("client", v -> client[0] = online[0] = v > 0);
        c.ops.put("server", v -> server[0] = online[0] = v > 0);
        c.ops.put("steam", v -> Vars.steam = v > 0);
        c.ops.put("current", v -> saves.current(v < 0 ? null : saves.getSaveSlots().get((int)v)));
        c.ops.put("over", v -> Vars.state.gameOver = v > 0);
        c.ops.put("editor", v -> Vars.state.rules.editor = v > 0);
        c.ops.put("input", v -> input.get(texts.get((int)v)));
        c.ops.put("slot", v -> trying(() -> {
            int n = (int)v;
            for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i] instanceof TextButton b && b.getText().length() == 0 && n-- == 0) b.fireClick();
        }));
        c.ops.put("hold", v -> {
            for(var l : nth(ImageButton.class, (int)v).getListeners()) if(l instanceof ClickListener click) click.touchDown(null, 0, 0, 0, KeyCode.mouseLeft);
        });
        c.ops.put("release", v -> {
            for(var l : nth(ImageButton.class, (int)v).getListeners()) if(l instanceof ClickListener click) click.cancel();
        });
        return c;
    }

    static Fi[][] files;

    static Play load() throws Exception{
        Play c = newGame();
        // a folder no other class uses, since several run at once
        Fi root = new Fi("/tmp/abcSaved/saves");
        if(root.exists()) throw new IllegalStateException(root + " exists");
        folder = root.parent();
        VectorsArcMapDialogs.write(root.child("a.msav"), "saved", "5");
        VectorsArcMapDialogs.write(root.child("b.msav"), "saved", "5");
        VectorsArcMapDialogs.write(root.child("c.msav"), "saved", "5", "rules", "{sector:serpulo-15}");
        root.child("d.msav").writeString("abc");
        files = new Fi[][]{{root.child("a.msav")}, {root.child("d.msav"), root.child("c.msav"), root.child("b.msav"), root.child("a.msav")}, {root.child("out.msav")}};
        Texture[] page = {null};
        SoundAsset sound = new SoundAsset();
        sound.setPath("bca.ogg");
        c.build = () -> {
            game();
            page[0] = Core.atlas.find("a").texture;
            Vars.state.data = new DataManager(){
                @Override public Seq<DataAsset> getMissingAssets(){ return hidden ? Seq.with(new ImageAsset("abc/cab.png", new byte[32]), sound) : new Seq<>(); }
            };
            hidden = false;
            saves.slot(1, 1000, 65000, null, 3, "{}");
            saves.slot(2, 3000, 4000000, "abc", 12, "{infiniteResources:true}", "mods", "[b,cab]").setName("[red]Cab");
            saves.slot(3, 5000, 0, null, 1, "{sector:serpulo-15}").setName("sector");
            saves.slot(4, 2000, 100, "cab", 8, "{pvp:true}", "hasExternalAssets", "true").setName("abc bca abc cab bca abc cab bca");
            saves.slot(5, 3000, 0, null, 9, "{attackMode:true}").setName("bc");
            saves.slot(6, 2500, 0, null, 0, "{}").setName("C");
            Core.settings.put("save-6-autosave", false);
            dialogs = new Dialog[]{new LoadDialog(), new SaveDialog()};
        };
        c.ops.put("choose", v -> trying(() -> asked.handleChooseResult(files[(int)v])));
        c.ops.put("picture", v -> saves.picture = v > 0 ? page[0] : null);
        c.ops.put("missing", v -> hidden = v > 0);
        c.ops.put("sector", v -> {
            Vars.state.rules.sector = SectorPresets.groundZero.sector;
            Vars.state.rules.editor = true;
        });
        c.ops.put("told", v -> told.append(Vars.state.rules.sector == null).append(' ').append(Vars.state.rules.editor).append(' '));
        int escape = KeyCode.escape.ordinal();
        c.steps = new Object[]{"show", 0, "act", 0.5, "act", 0.1, "draw", 0, "facts", 0, "timer", 0, "picture", 1, "act", 0.1, "draw", 0, "picture", 0, "act", 0.1, "kept", 0,
            // what's searched for, and the modes
            "field", 0, "write", t("B"), "act", 0.1, "write", t("cab"), "act", 0.1, "write", t("[a"), "act", 0.1, "write", t(""), "act", 0.1, "go", 0, "act", 0.1, "go", 1, "act", 0.1, "go", 0, "go", 2, "act", 0.1, "go", 3, "act", 0.1, "go", 1, "go", 2, "go", 3, "act", 0.1,
            // the sizes a row has
            "width", 1500, "act", 0.1, "act", 0.1, "draw", 0, "width", 400, "act", 0.1, "act", 0.1, "width", 940, "act", 0.1, "act", 0.1, "width", 939, "act", 0.1, "act", 0.1,
            // a save's buttons
            "go", 4, "act", 0.1, "kept", 0, "go", 4, "act", 0.1, "hold", 4, "slot", 0, "release", 4, "go", 6, "input", t("aaa"), "act", 0.1, "go", 21, "yes", 0, "act", 0.1, "go", 7, "choose", 2,
            "field", 0, "write", t("bca"), "act", 0.1, "go", 7, "current", 2, "current", 3, "go", 7, "choose", 2, "act", 0.1, "current", -1, "write", t(""), "act", 0.1,
            // files to add, of which one is no save, one is a campaign's and one can't be added
            "press", t("@save.import"), "choose", 0, "act", 0.1, "press", t("@save.import"), "choose", 1, "act", 0.1,
            // one that needs mods, one that's broken, one that throws, and one without all it needs
            "sector", 0, "slot", 3, "told", 0, "field", 0, "write", t("bca"), "act", 0.1, "slot", 0, "act", 0.6, "act", 0.1, "show", 0, "act", 0.1, "write", t("bc"), "act", 0.1, "slot", 0, "slot", 1, "act", 0.6, "act", 0.1, "show", 0, "act", 0.1, "write", t("untitled"), "write", t("a"), "act", 0.1, "missing", 1, "slot", 0, "told", 0, "act", 0.6, "act", 0.1,
            "draw", 0, "press", t("@save.assets.missing.list"), "act", 0.5, "act", 0.1, "draw", 0, "press", t("@save.assets.missing.list"), "act", 0.5, "act", 0.1, "press", t("@ok"), "act", 0.6, "act", 0.1, "missing", 0,
            "show", 0, "act", 0.1, "write", t("aaa"), "act", 0.1, "slot", 0, "yes", 0, "act", 0.6, "act", 0.1, "desktop", 1, "show", 0, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "desktop", 0,
            // to save, which it can't without a game
            "state", PLAYING, "show", 1, "act", 0.5, "act", 0.1, "draw", 0, "press", t("@save.new"), "input", t("cab"), "act", 0.1, "act", 0.1, "hold", 4, "slot", 0, "release", 4, "slot", 0, "yes", 0, "timer", 0, "act", 0.1, "timer", 0, "act", 0.6, "act", 0.1,
            "show", 1, "act", 0.1, "write", t("bca"), "act", 0.1, "slot", 0, "yes", 0, "timer", 0, "act", 0.6, "act", 0.1, "show", 1, "act", 0.1, "state", MENU, "act", 0.1, "act", 0.6, "act", 0.1, "act", 0.1};
        return c;
    }

    static Play over(){
        Play c = newGame();
        c.build = () -> {
            game();
            saves.slot(1, 1000, 65000, null, 3, "{}").setName("abc");
            Vars.player.team(Team.crux);
            for(Object type : new Object[]{WinEvent.class, LoseEvent.class}) Events.on((Class<?>)type, e -> told.append(e.getClass().getSimpleName()).append(' '));
            GameStats stats = Vars.state.stats;
            stats.wavesLasted = 14;
            stats.unitsCreated = 3;
            stats.enemyUnitsDestroyed = 1234;
            stats.buildingsBuilt = 10;
            stats.buildingsDestroyed = 0;
            stats.buildingsDeconstructed = 9;
            Vars.ui.hudfrag.shown = true;
            Time.delta = 1;
            dialogs = new Dialog[]{new GameOverDialog()};
        };
        c.ops.put("winner", v -> ((GameOverDialog)dialogs[0]).show(v < 0 ? null : Team.get((int)v)));
        c.ops.put("hud", v -> told.append(Vars.ui.hudfrag.shown).append(' ').append(Vars.state.afterGameOver).append(' '));
        c.ops.put("pvp", v -> Vars.state.rules.pvp = v > 0);
        c.ops.put("waves", v -> Vars.state.rules.waves = v > 0);
        c.ops.put("high", v -> control.high = v > 0);
        c.ops.put("tests", v -> tests = v > 0);
        c.ops.put("reset", v -> Events.fire(new ResetEvent()));
        c.ops.put("delta", v -> Time.delta = v);
        c.ops.put("sector", v -> Vars.state.rules.sector = v < 0 ? null : SectorPresets.groundZero.sector);
        c.ops.put("attempts", v -> SectorPresets.groundZero.sector.info.attempts = (int)v);
        c.ops.put("allowed", v -> Planets.serpulo.allowCampaignRules = v > 0);
        c.ops.put("hard", v -> Planets.serpulo.campaignRules.difficulty = Difficulty.values()[(int)v]);
        int escape = KeyCode.escape.ordinal(), back = KeyCode.back.ordinal();
        c.steps = new Object[]{"state", PLAYING, "winner", 3, "hud", 0, "act", 0.1, "draw", 0, "act", 0.2, "draw", 0, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "draw", 0, "delta", 20, "act", 0.1, "draw", 0, "act", 0.1, "draw", 0, "act", 0.1, "act", 0.1, "act", 1, "draw", 0,
            "press", t("@menu"), "act", 0.6, "act", 0.1, "hud", 0, "tests", 1, "waves", 1, "high", 1, "current", 0, "winner", 1, "act", 0.1, "draw", 0, "act", 0.2, "act", 0.4, "draw", 0, "act", 1, "act", 1, "act", 1, "draw", 0, "press", t("@menu"), "act", 0.6, "act", 0.1, "current", -1, "high", 0,
            "pvp", 1, "winner", 2, "act", 0.1, "act", 1, "reset", 0, "act", 0.6, "act", 0.1, "winner", -1, "act", 0.1, "reset", 0, "act", 0.6, "act", 0.1, "width", 350, "winner", 1, "act", 0.1, "act", 1, "act", 1, "draw", 0, "reset", 0, "act", 0.6, "act", 0.1, "width", 800,
            // a campaign's
            "pvp", 0, "sector", 1, "attempts", 1, "allowed", 1, "hard", Difficulty.normal.ordinal(), "winner", 1, "act", 0.1, "act", 1, "draw", 0, "press", t("@continue"), "act", 0.6, "timer", 0, "act", 0.1, "kept", 0,
            "attempts", 2, "allowed", 0, "winner", 1, "act", 0.1, "press", t("@continue"), "act", 0.6, "act", 0.1, "allowed", 1, "hard", Difficulty.hard.ordinal(), "winner", 1, "act", 0.1, "press", t("@continue"), "act", 0.6, "act", 0.1, "kept", 0,
            "hard", Difficulty.normal.ordinal(), "winner", 1, "act", 0.1, "press", t("@continue"), "act", 0.6, "act", 0.1, "timer", 0, "act", 0.5, "act", 0.1, "draw", 0, "kept", 0, "press", t("@difficulty.guide.confirm"), "act", 0.6, "act", 0.1, "winner", 1, "act", 0.1, "press", t("@continue"), "timer", 0, "act", 0.6, "act", 0.1,
            "kept", 0, "forget", 0, "mobile", 1, "winner", 1, "act", 0.1, "press", t("@continue"), "timer", 0, "act", 0.6, "act", 0.1, "draw", 0, "press", t("@hide"), "act", 0.6, "act", 0.1, "forget", 0, "winner", 1, "act", 0.1, "press", t("@continue"), "timer", 0, "act", 0.6, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1,
            "forget", 0, "winner", 1, "act", 0.1, "press", t("@continue"), "timer", 0, "act", 0.6, "act", 0.1, "key", back, "act", 0.6, "act", 0.1, "mobile", 0,
            // of someone else's
            "client", 1, "winner", 1, "act", 0.1, "act", 1, "draw", 0, "press", t("@gameover.disconnect"), "act", 0.6, "act", 0.1, "state", PLAYING, "sector", -1, "winner", 1, "act", 0.1, "client", 0, "reset", 0, "act", 0.6, "act", 0.1, "attempts", 0, "allowed", 0};
        c.ops.put("forget", v -> Core.settings.remove("difficultyguide"));
        return c;
    }

    static Play paused(){
        Play c = newGame();
        c.build = () -> {
            game();
            saves.slot(1, 1000, 65000, null, 3, "{}").setName("abc");
            saves.slot(2, 1000, 65000, null, 8, "{}").setName("cab");
            SectorPresets.groundZero.description = "abc cab";
            // the world processors' dialog has every icon
            for(ContentType type : ContentType.all) for(Content content : Vars.content.getBy(type)) if(content instanceof UnlockableContent u && u.uiIcon == null) u.uiIcon = Core.atlas.find("error");
            dialogs = new Dialog[]{new PausedDialog()};
        };
        c.ops.put("sector", v -> Vars.state.rules.sector = v < 0 ? null : v > 0 ? SectorPresets.groundZero.sector : Planets.serpulo.sectors.get(3));
        c.ops.put("allowed", v -> Vars.state.rules.allowEditRules = v > 0);
        c.ops.put("rules", v -> told.append(Vars.state.rules.winWave).append(' ').append(JsonIO.write(Vars.state.rules)).append(' '));
        c.ops.put("quits", v -> ((PausedDialog)dialogs[0]).runExitSave(v > 0));
        c.ops.put("testing", v -> Vars.state.playtestingMap = v > 0 ? Vars.maps.all().first() : null);
        c.ops.put("confirm", v -> Vars.confirmExit = v > 0);
        c.ops.put("unsaved", v -> Vars.disableSave = v > 0);
        c.ops.put("autosave", v -> saves.getSaveSlots().get(0).setAutosave(v > 0));
        int escape = KeyCode.escape.ordinal();
        c.steps = new Object[]{"state", PLAYING, "show", 0, "act", 0.5, "act", 0.1, "draw", 0, "current", 0, "act", 0.1, "autosave", 0, "act", 0.1, "autosave", 1, "press", t("@settings"), "press", t("@hostserver"), "press", t("@savegame"), "act", 0.6, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1,
            "press", t("@loadgame"), "act", 0.6, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1,
            // its rules, which change once they're closed
            "allowed", 1, "act", 0.1, "draw", 0, "go", 0, "act", 0.6, "act", 0.1, "check", 0, "act", 0.1, "draw", 0, "rules", 0, "key", escape, "act", 0.6, "act", 0.1, "rules", 0, "server", 1, "act", 0.1, "go", 0, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "rules", 0, "server", 0, "client", 1, "act", 0.1, "draw", 0, "client", 0, "act", 0.1, "press", t("bac"), "act", 0.6, "act", 0.1,
            // quitting: with a save of its own, without, and as someone else's guest
            "show", 0, "act", 0.1, "press", t("@save.quit"), "yes", 0, "act", 0.6, "act", 0.1, "confirm", 0, "show", 0, "act", 0.1, "current", 1, "press", t("@save.quit"), "act", 0.6, "act", 0.1, "current", -1, "show", 0, "act", 0.1, "act", 0.1, "press", t("@quit"), "act", 0.6, "act", 0.1, "confirm", 1,
            "current", 0, "quits", 0, "quits", 1, "over", 1, "quits", 1, "over", 0, "unsaved", 1, "quits", 1, "unsaved", 0, "autosave", 0, "quits", 1, "autosave", 1, "client", 1, "quits", 1, "editor", 1, "quits", 1, "client", 0, "quits", 1, "editor", 0, "testing", 1, "quits", 1, "testing", 0,
            // hidden once there's no game
            "show", 0, "act", 0.1, "state", MENU, "act", 0.1, "act", 0.6, "act", 0.1, "state", PLAYING,
            // the campaign, in a sector with something to do, and in one without
            "sector", 1, "show", 0, "act", 0.5, "act", 0.1, "draw", 0, "bytes", 0, "press", t("@objective"), "over", 1, "act", 0.1, "over", 0, "act", 0.1, "client", 1, "act", 0.1, "client", 0, "act", 0.1, "press", t("@abandon"), "act", 0.6, "act", 0.1, "sector", 0, "show", 0, "act", 0.1, "act", 0.1, "draw", 0, "sector", -1, "act", 0.1, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1,
            "editor", 1, "show", 0, "act", 0.1, "act", 0.1, "draw", 0, "press", t("bac"), "act", 0.6, "act", 0.1,
            "show", 0, "act", 0.1, "press", t("@editor.worldprocessors"), "act", 0.6, "act", 0.1, "draw", 0, "key", escape, "act", 0.6, "act", 0.1, "editor", 0,
            // on Steam, whose server asks friends
            "steam", 1, "show", 0, "act", 0.1, "act", 0.1, "press", t("@hostserver"), "server", 1, "act", 0.1, "act", 0.1, "draw", 0, "press", t("@invitefriends"), "check", 0, "act", 0.1, "bytes", 0, "check", 0, "bytes", 0, "key", escape, "act", 0.6, "act", 0.1, "server", 0, "client", 1, "show", 0, "act", 0.1, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "client", 0, "steam", 0,
            // a phone's
            "current", 0, "mobile", 1, "show", 0, "act", 0.1, "act", 0.1, "draw", 0, "press", t("@settings"), "press", t("@save"), "act", 0.6, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "press", t("@load"), "act", 0.6, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "online", 1, "act", 0.1, "act", 0.1, "draw", 0, "press", t("@database"), "online", 0, "act", 0.1, "press", t("@hostserver.mobile"), "press", t("@save.quit"), "yes", 0, "act", 0.6, "act", 0.1,
            "sector", 1, "show", 0, "act", 0.1, "act", 0.1, "draw", 0, "press", t("@research"), "press", t("@planetmap"), "act", 0.6, "act", 0.1, "sector", -1, "editor", 1, "show", 0, "act", 0.1, "act", 0.1, "draw", 0, "press", t("bac"), "act", 0.6, "act", 0.1, "editor", 0, "mobile", 0};
        c.ops.put("check", v -> nth(CheckBox.class, (int)v).fireClick());
        return c;
    }

    @Test
    public void write() throws Exception{
        texts.clear();
        VectorsArcDialogs.write("savedialogs.json", TEXTS, cases -> {
            cases.add("\"load\": " + play(load()));
            cases.add("\"over\": " + play(over()));
            cases.add("\"paused\": " + play(paused()));
        }, out -> {
            StringJoiner all = new StringJoiner(", ", "[", "]");
            for(String text : texts) all.add(str(text));
            out.add("\"texts\": " + all);
        });
    }
}
