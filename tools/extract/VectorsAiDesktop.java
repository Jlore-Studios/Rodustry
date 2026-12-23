// Rodustry: original file (GPL-3.0).
// The ai lane's vectors for what DesktopInput builds: the hints at the bottom of the screen and the schematic's controls,
// and the buttons over the blocks, step by step. Written to RODUSTRY_OUT/vectors/ai-desktop.json for
// tests/core/input/DesktopInput.spec.luau, which tests/screens.luau replays them for. VectorsUiStyles makes the fonts and
// the atlas, and VectorsUiScreens takes the steps:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java tools/extract/VectorsAiDesktop.java
package rodustry;

import arc.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.gl.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsAiDesktop{
    static Case now;

    static void tell(String word){ now.told.append(word).append(";"); }

    static class Mine extends Player{
        Unit of;
        boolean gone;
        @Override public Unit unit(){ return of; }
        @Override public boolean dead(){ return gone; }
    }

    static class Desktop extends DesktopInput{ @Override protected void showSchematicSave(){ tell("save"); } }
    static class Hud extends HudFragment{
        boolean open;
        @Override public boolean shown(){ return open; }
    }
    static class Schems extends SchematicsDialog{ @Override public Dialog show(){ tell("schematics"); return this; } }
    static class Database extends DatabaseDialog{ @Override public Dialog show(){ tell("database"); return this; } }
    static class Research extends ResearchDialog{ @Override public Dialog show(){ tell("research"); return this; } }
    static class Planet extends PlanetDialog{ @Override public Dialog show(){ tell("planet"); return this; } }

    @SuppressWarnings("unchecked")
    static <T> T blank(Class<T> type){
        try{
            Field f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
            f.setAccessible(true);
            return (T)((sun.misc.Unsafe)f.get(null)).allocateInstance(type);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static Desktop input;

    static Case hints(){
        Case c = now = new Case();
        c.whole = true;
        Desktop on = input = new Desktop();
        Hud hud = blank(Hud.class);
        Vars.ui.hudfrag = hud;
        Mine player = new Mine();
        Vars.player = player;
        player.of = UnitTypes.alpha.create(Team.sharded);
        c.build = root -> on.buildUI(root);
        c.ops.put("hud", v -> hud.open = v > 0);
        c.ops.put("hints", v -> Core.settings.put("hints", v > 0));
        c.ops.put("autopause", v -> Core.settings.put("buildautopause", v > 0));
        c.ops.put("building", v -> on.isBuilding = v > 0);
        c.ops.put("planning", v -> {
            player.of.plans.clear();
            if(v > 0) player.of.plans.addLast(new BuildPlan(1, 2, 0, Blocks.router));
        });
        c.ops.put("gone", v -> player.gone = v > 0);
        c.ops.put("core", v -> player.of.spawnedByCore = v > 0);
        c.ops.put("select", v -> {
            on.selectPlans.clear();
            if(v > 0) on.selectPlans.add(new BuildPlan(1, 2, 0, Blocks.router));
        });
        c.ops.put("last", v -> {
            on.lastSchematic = v == 0 ? null : new Schematic(new Seq<>(), new StringMap(), 1, 1);
            if(v == 2) on.lastSchematic.file = new Fi("there");
        });
        c.steps = new Object[]{
            "hints", 0, "autopause", 0, "act", 0.1, "draw", 0, "hud", 1, "act", 0.1, "hints", 1, "act", 0.1, "act", 0.1, "draw", 0,
            // each line, by what the unit does
            "core", 1, "act", 0.1, "act", 0.1, "draw", 0, "building", 0, "act", 0.1, "draw", 0, "planning", 1, "act", 0.1, "draw", 0, "building", 1, "act", 0.1, "draw", 0, "core", 0, "act", 0.1, "draw", 0,
            "planning", 0, "act", 0.1, "building", 0, "act", 0.1, "autopause", 1, "act", 0.1, "core", 1, "act", 0.1, "act", 0.1, "core", 0, "act", 0.1, "gone", 1, "act", 0.1, "act", 0.1, "draw", 0, "autopause", 0, "act", 0.1,
            "gone", 0, "act", 0.1, "act", 0.1, "act", 0.1, "hud", 0, "act", 0.1, "hud", 1, "act", 0.1,
            // what is left of a hint that goes
            "select", 1, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "act", 0.1, "draw", 0, "select", 0, "act", 0.1,
            // the schematic's
            "last", 1, "act", 0.1, "select", 1, "act", 0.1, "draw", 0, "act", 0.1, "hints", 0, "act", 0.1, "draw", 0, "hover", 9, "act", 0.1, "draw", 0, "leave", 9, "click", 9, "act", 0.1, "last", 2, "act", 0.1, "draw", 0, "click", 9,
            "hints", 1, "act", 0.1, "last", 0, "act", 0.1, "draw", 0, "last", 1, "act", 0.1, "hud", 0, "act", 0.1, "draw", 0};
        return c;
    }

    static Case placement(){
        Case c = now = new Case();
        c.whole = true;
        Desktop on = new Desktop();
        c.build = root -> root.table(t -> on.buildPlacementUI(t)).size(400, 100);
        c.ops.put("campaign", v -> Vars.state.rules.sector = v > 0 ? Planets.serpulo.sectors.get(15) : null);
        // a tooltip shows by the clock, so this is what each says
        c.ops.put("tip", v -> {
            for(var listener : order[(int)v].getListeners()) if(listener instanceof Tooltip tip) for(Element e : tip.getContainer().getChildren()) if(e instanceof Label l) tell(l.getText() + "");
        });
        c.steps = new Object[]{
            "act", 0.1, "draw", 0, "campaign", 1, "act", 0.1, "draw", 0, "click", 3, "click", 5, "click", 7, "click", 9, "tip", 3, "tip", 5, "tip", 7, "tip", 9, "campaign", 0, "act", 0.1, "draw", 0};
        c.after = () -> Vars.state.rules.sector = null;
        return c;
    }

    static final String[][] TEXTS = {{"enablebuilding", "a {0} ab"}, {"pausebuilding", "b {0} b"}, {"resumebuilding", "c {0} c"}, {"cancelbuilding", "ab {0}"}, {"selectschematic", "ac {0}"}, {"respawn", "bc {0} cab"},
        {"schematic.flip", "a {0} b {1} c"}, {"schematic.add", "abc"}, {"schematics", "ab"}, {"database", "ba"}, {"research", "bc"}, {"planetmap", "cb"}};

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        boolean[] done = {false};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-desktop").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    Vars.content.init();
                    java.nio.file.Files.write(dir.resolve("ai-desktop.json"), json().getBytes(StandardCharsets.UTF_8));
                }catch(Throwable e){
                    error[0] = e;
                }
                done[0] = true;
            }
        };
        app = new arc.backend.headless.HeadlessApplication(core, e -> error[0] = e);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new RuntimeException(error[0]);
    }

    static String json() throws Exception{
        app = Core.app;
        names.clear();
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return 800; }
            @Override public int getHeight(){ return 600; }
            @Override public int getBackBufferWidth(){ return 800; }
            @Override public int getBackBufferHeight(){ return 600; }
        };
        Core.input = new MockInput();
        Core.gl = Core.gl20 = new MockGL20();
        Core.batch = new Recorder();
        Core.camera = new Camera();
        Core.bundle = I18NBundle.createEmptyBundle();
        ObjectMap<String, String> texts = new ObjectMap<>();
        StringJoiner bundle = new StringJoiner(",\n", "{\n", "\n}");
        for(String[] text : TEXTS){
            texts.put(text[0], text[1]);
            bundle.add(str(text[0]) + ": " + str(text[1]));
        }
        Core.bundle.setProperties(texts);
        Scl.setProduct(1.25f);
        Time.delta = 1.5f;
        Atlas atlas = new Atlas();
        Core.atlas = atlas;
        String small = fontFile(23, false), large = fontFile(30, true);
        Fonts.def = font(small, 0);
        Fonts.outline = font(small, 0);
        Fonts.icon = font(large, 2);
        Fonts.iconLarge = font(large, 2);
        Fonts.tech = font(large, 0);
        Fonts.logic = font(small, 0);
        Fonts.monospace = font(small, 0);
        Tex.load();
        Icon.load();
        Styles.load();
        for(Class<?> from : new Class<?>[]{Fonts.class, Tex.class, Icon.class, Styles.class})
            for(Field f : from.getFields()) if(!(f.get(null) instanceof ObjectMap)) names.put(f.get(null), from.getSimpleName() + "." + f.getName());
        Vars.ui = blank(UI.class);
        Vars.ui.schematics = blank(Schems.class);
        Vars.ui.database = blank(Database.class);
        Vars.ui.research = blank(Research.class);
        Vars.ui.planet = blank(Planet.class);

        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        out.add("\"bundle\": " + bundle).add("\"cases\": {\n\"hints\": " + play(hints()) + ",\n\"placement\": " + play(placement()) + "\n}");
        out.add("\"small\": " + str(small)).add("\"large\": " + str(large)).add("\"regions\": " + atlas.made);
        return out.toString();
    }
}
