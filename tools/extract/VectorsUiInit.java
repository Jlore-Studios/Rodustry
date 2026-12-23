// Rodustry: original file (GPL-3.0).
// The ui lane's vectors for UI.init: the whole interface that upstream's own init makes, with every fragment and dialog
// its own, on a computer and on a phone, in the menu and in a game. Written to RODUSTRY_OUT/vectors/uiinit.json for
// tests/core/core/UIInit.spec.luau, in the format of VectorsUiScreens.java:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsUiMenus.java tools/extract/VectorsUiFragments.java tools/extract/VectorsUiInit.java
//
// The steps are VectorsUiFragments.java's, and "do" says what the interface has (0), the units' letters (1), or changes
// the screen's size (2, 3), lets frames go by (4), opens one of the dialogs that init made (5 to 10), or takes the one that
// is open away (11), or opens the network's (12 to 16). The effects aren't drawn, since they need a renderer (VectorsSystemsDialogs.java draws them),
// and the map editor isn't opened, since it needs a map and its renderer (VectorsEditorScreen.java opens it).
package rodustry;

import arc.*;
import arc.assets.*;
import arc.func.*;
import arc.graphics.*;
import arc.math.*;
import arc.scene.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.ctype.*;
import mindustry.graphics.*;
import mindustry.graphics.g3d.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.mod.*;
import mindustry.net.*;
import mindustry.ui.fragments.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsUiFragments.*;
import static rodustry.VectorsUiMenus.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsUiInit{
    static class NoMods extends Mods{
        @Override public boolean hasContentErrors(){ return false; }
    }

    static class NoSaves extends Saves{
        @Override public Seq<SaveSlot> getSaveSlots(){ return new Seq<>(); }
        @Override public boolean isSaving(){ return false; }
    }

    /** What a computer's and a phone's input add to the screen is theirs. */
    static class Plain extends InputHandler{
        @Override public void useSchematic(Schematic schem, boolean checkHidden){}
    }

    /** How many frames of the fade go by at once. */
    static final int FRAMES = 30;

    static Case init(boolean mobile){
        Floatc act = n -> {
            switch((int)n){
                case 0 -> {
                    for(Field f : UI.class.getFields()){
                        if(Modifier.isStatic(f.getModifiers()) || !f.getType().getName().startsWith("mindustry.")) continue;
                        try{
                            tell(f.getName(), f.get(Vars.ui) == null ? "null" : f.get(Vars.ui).getClass().getSimpleName());
                        }catch(IllegalAccessException e){
                            throw new RuntimeException(e);
                        }
                    }
                }
                case 1 -> tell(UI.billions, UI.millions, UI.thousands);
                case 2, 3 -> {
                    size[0] = n == 2 ? 500 : 900;
                    size[1] = n == 2 ? 700 : 450;
                    Vars.ui.resize(size[0], size[1]);
                }
                case 4 -> { for(int i = 0; i < FRAMES; i++) Core.scene.act(0.1f); }
                case 5 -> {
                    arc.graphics.g2d.Batch batch = Core.batch;
                    Vars.ui.effects.show();
                    Core.batch = batch;
                }
                case 6 -> Vars.ui.custom.show();
                case 7 -> Vars.ui.database.show();
                case 8 -> Vars.ui.maps.show();
                case 9 -> Vars.ui.content.show(mindustry.content.Items.copper);
                case 10 -> Vars.ui.mods.show();
                case 11 -> Core.scene.getDialog().hide(null);
                case 12 -> Vars.ui.join.show();
                case 13 -> Vars.ui.host.show();
                case 14 -> Vars.ui.bans.show();
                case 15 -> Vars.ui.admins.show();
                case 16 -> Vars.ui.traces.show(Vars.player, new Administration.TraceInfo("a", "b", "c", true, false, 2, 1, new String[]{"a", "b"}, new String[]{"c"}));
                case 17 -> Vars.ui.load.show();
                case 18 -> Vars.ui.paused.show();
                case 19 -> Vars.ui.restart.show(mindustry.game.Team.sharded);
                case 20 -> Vars.ui.schematics.show();
            }
        };
        ArrayList<Object> steps = new ArrayList<>(List.of("do", 0, "do", 1, "act", 0.1, "draw", 0, "state", PLAYING, "act", 0.1, "draw", 0, "act", 0.1, "state", MENU, "act", 0.1, "do", 2, "act", 0.1, "do", 3, "act", 0.1, "state", PLAYING, "act", 0.1, "do", 2, "draw", 0, "act", 0.1));
        // the last frames of the fade, and those after it
        Collections.addAll(steps, "do", 4, "act", 0.1, "act", 0.1, "act", 0.1);
        // what init made of the dialogs, in the menu
        Collections.addAll(steps, "do", 2, "state", MENU);
        for(int i = 5; i <= 16; i++){
            if(i == 11) continue;
            Collections.addAll(steps, "do", i, "act", 0.5);
            if(i > 5) Collections.addAll(steps, "draw", 0);
            Collections.addAll(steps, "do", 11);
        }
        // and in a game
        Collections.addAll(steps, "state", PLAYING);
        for(int i = 17; i <= 20; i++) Collections.addAll(steps, "do", i, "act", 0.5, "draw", 0, "do", 11, "act", 0.5);
        Case c = scene(root -> {
            Vars.mobile = mobile;
            Version.build = 160;
            Version.revision = 8;
            Version.modifier = "abc";
            Version.type = "official";
            Events.clear();
            Core.settings.put("locale", "en");
            // nothing here asks the web
            Core.settings.put("communityservers", false);
            // their first time tells a player what they are
            Core.settings.put("joininfo", true);
            Core.settings.put("hostinfo", true);
            VectorsUiFragments.set(null, Http.class, "exec", new java.util.concurrent.AbstractExecutorService(){
                @Override public void execute(Runnable run){ tell("web"); }
                @Override public void shutdown(){}
                @Override public List<Runnable> shutdownNow(){ return List.of(); }
                @Override public boolean isShutdown(){ return false; }
                @Override public boolean isTerminated(){ return false; }
                @Override public boolean awaitTermination(long timeout, java.util.concurrent.TimeUnit unit){ return true; }
            });
            // the dialogs list content by its icon
            Vars.content.each(content -> {
                if(content instanceof UnlockableContent u && u.uiIcon == null) u.uiIcon = Core.atlas.find("icon");
            });
            try{
                Vars.mods = blank(NoMods.class);
                VectorsUiFragments.set(Vars.mods, Mods.class, "mods", new Seq<Mods.LoadedMod>());
                Vars.maps = blank(mindustry.maps.Maps.class);
                VectorsUiFragments.set(Vars.maps, mindustry.maps.Maps.class, "maps", new Seq<mindustry.maps.Map>());
                Vars.schematics = new Schematics();
                Vars.control.input = new Plain();
                Vars.logic = blank(Logic.class);
                Vars.spawner = blank(mindustry.ai.WaveSpawner.class);
                VectorsUiFragments.set(Vars.control, Control.class, "saves", blank(NoSaves.class));
                VectorsUiFragments.set(Vars.net, mindustry.net.Net.class, "provider", java.lang.reflect.Proxy.newProxyInstance(VectorsUiInit.class.getClassLoader(), new Class<?>[]{mindustry.net.Net.NetProvider.class}, (proxy, method, args) -> {
                    tell(method.getName());
                    return null;
                }));
                Vars.netServer = blank(NetServer.class);
                VectorsUiFragments.set(Vars.netServer, NetServer.class, "admins", new Administration());
                Vars.netClient = blank(NetClient.class);
                Vars.renderer = blank(Renderer.class);
                VectorsUiFragments.set(Vars.renderer, Renderer.class, "minimap", blank(MinimapRenderer.class));
                VectorsUiFragments.set(Vars.renderer, Renderer.class, "planets", blank(PlanetRenderer.class));
                // the menu's world is drawn by another atlas and then left alone, as VectorsUiFragments' is
                arc.graphics.g2d.TextureAtlas atlas = Core.atlas;
                GL20 gl = Core.gl20;
                System.load(root("upstream/arc/natives/natives-desktop/libs/libarc" + (System.getProperty("os.arch").equals("aarch64") ? "arm" : "") + "64.so").getPath());
                Core.gl = Core.gl20 = new Willing();
                Mathf.rand.setSeed(3);
                Core.atlas = new Atlas();
                for(Block b : Vars.content.blocks()) if(b instanceof mindustry.world.blocks.environment.Floor || b instanceof mindustry.world.blocks.environment.Prop){
                    b.loadIcon();
                    b.load();
                }
                Core.atlas = atlas;
                // the planets' textures
                Core.assets = new AssetManager(){
                    @Override public synchronized <T> AssetDescriptor<T> load(String file, Class<T> type, AssetLoaderParameters<T> parameter){
                        return new AssetDescriptor<>(file, type, parameter);
                    }
                    @Override public void finishLoadingAsset(String file){}
                };
                Vars.ui = new UI();
                // EffectsDialog measures every effect on a batch of its own, and leaves that if one can't be drawn, as here
                arc.graphics.g2d.Batch batch = Core.batch;
                Vars.ui.init();
                Core.batch = batch;
                Core.gl = Core.gl20 = gl;
                // the menu's own world is gone by the time a game is played
                Vars.world.tiles = new Tiles(20, 10);
                // the editor's blocks are in the HUD's own vectors
                ((Group)Core.scene.find("waves/editor")).getChildren().each(e -> { if(e instanceof Table t && !"waves".equals(t.name)) t.clearChildren(); });
                VectorsUiFragments.set(Vars.ui.menufrag, MenuFragment.class, "renderer", blank(Backdrop.class));
                VectorsUiMenus.told.setLength(0);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        }, act, steps.toArray());
        c.after = () -> {
            Vars.mobile = false;
            Events.clear();
            // the labels of the game's end turn it on, and the fonts are the next case's too
            mindustry.ui.Fonts.outline.getData().markupEnabled = false;
        };
        return c;
    }

    @Test
    void vectors() throws Exception{
        record("uiinit", ObjectMap.of("unit.billions", "b", "unit.millions", "mm", "unit.thousands", "kk"), out -> {
            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            cases.add("\"computer\": " + play(init(false)));
            cases.add("\"phone\": " + play(init(true)));
            out.add("\"cases\": " + cases);
        });
    }
}
