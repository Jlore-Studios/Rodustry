// Rodustry: original file (GPL-3.0).
// The units lane's vectors for what a unit shows of itself: UnitType.display's table, with the abilities' bars, the
// payloads and who commands it, the abilities' panels, and the count beside the items a player's unit carries. Written to
// RODUSTRY_OUT/vectors/units-screens.json for tests/core/type/UnitScreens.spec.luau (tests/screens.luau replays it).
// VectorsUiStyles makes the fonts and the atlas, and VectorsUiScreens takes the steps:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java tools/extract/VectorsUnitsScreens.java
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.mock.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.ai.types.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.abilities.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.world.*;
import mindustry.world.blocks.payloads.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsUnitsScreens{
    static boolean online;

    static class PixelRenderer extends Renderer{}

    static class LocalUnit extends UnitEntity{
        @Override public boolean isLocal(){ return true; }
    }

    static Unit unit(UnitType type){
        Unit unit = type.create(Team.sharded);
        unit.health = type.health * 0.75f;
        return unit;
    }

    /** A unit's table. extra gives the case the steps of its own. */
    static Case display(Unit unit, Cons<Case> extra, Object... steps){
        Case c = new Case();
        c.build = root -> {
            unit.type.display(unit, root);
            root.add("after");
        };
        c.ops.put("health", v -> unit.health = v * unit.maxHealth);
        c.ops.put("shield", v -> unit.shield = v);
        c.ops.put("flag", v -> unit.flag = v);
        c.ops.put("data", v -> { for(Ability a : unit.abilities) a.data = v; });
        c.ops.put("block", v -> ((Payloadc)unit).payloads().add(new BuildPayload(v < 1 ? Blocks.copperWall : v < 2 ? Blocks.router : Blocks.titaniumWallLarge, Team.sharded)));
        c.ops.put("unit", v -> ((Payloadc)unit).payloads().add(new UnitPayload(unit(v < 1 ? UnitTypes.dagger : UnitTypes.nova))));
        c.ops.put("drop", v -> ((Payloadc)unit).payloads().clear());
        c.steps = steps;
        extra.get(c);
        return c;
    }

    /** A font with digits, which VectorsUiStyles' have none of. */
    static String digits(){
        StringBuilder b = new StringBuilder("info face=\"F\" size=20 padding=0,0,0,0 spacing=1,1\ncommon lineHeight=21 base=17 scaleW=256 scaleH=256 pages=1 packed=0\npage id=0 file=\"f.png\"\nchars count=10\n");
        for(char ch = '0'; ch <= '9'; ch++)
            b.append("char id=").append((int)ch).append(" x=").append(r.nextInt(200)).append(" y=").append(r.nextInt(200)).append(" width=").append(3 + r.nextInt(30)).append(" height=").append(3 + r.nextInt(30))
                .append(" xoffset=").append(r.nextInt(5) - 2).append(" yoffset=").append(r.nextInt(6)).append(" xadvance=").append(4 + r.nextInt(9)).append(" page=0\n");
        return b.toString();
    }

    static Case logic(boolean linked, boolean accessed, float x, float y){
        Unit unit = unit(UnitTypes.flare);
        LogicAI ai = new LogicAI();
        if(linked){
            ai.controller = Blocks.microProcessor.newBuilding();
            ai.controller.tile = new Tile((int)x, (int)y);
            if(accessed) ai.controller.lastAccessed = "[#ff0000]abc cab";
        }
        unit.controller(ai);
        unit.lastCommanded = "nobody";
        return display(unit, c -> {}, "act", 0.1, "draw", 0, "flag", 5.75, "act", 0.1, "flag", -3.5, "act", 0.1, "flag", 1.5e9, "act", 0.1, "draw", 0, "flag", Float.NaN, "act", 0.1);
    }

    /** Every unit type's abilities, as the database shows them, but for a field of energy's: the tooltips of its statuses are StatValues'. */
    static Case panels(){
        Case c = new Case();
        c.build = root -> {
            for(UnitType type : Vars.content.units()){
                if(!type.abilities.contains(a -> a instanceof EnergyFieldAbility) && type.abilities.any()){
                    for(Ability a : type.abilities) a.display(root);
                    root.row();
                }
            }
        };
        c.steps = new Object[]{"act", 0.1, "draw", 0};
        return c;
    }

    /** The items a unit carries, each time it's asked with others. */
    static Case carried(){
        Case c = new Case();
        LocalUnit unit = new LocalUnit();
        unit.type = UnitTypes.mono;
        unit.team = Team.sharded;
        unit.set(30.25f, -14.5f);
        c.build = root -> {};
        c.ops.put("amount", v -> unit.stack.set(v % 2 == 0 ? Items.copper : Items.lead, (int)v));
        c.ops.put("time", v -> unit.itemTime = v);
        c.ops.put("rotation", v -> unit.rotation = v);
        c.ops.put("clock", v -> Time.time = v);
        c.ops.put("pixelate", v -> Vars.renderer.pixelate = v > 0);
        c.ops.put("items", v -> { unit.type.drawItems(unit); Draw.reset(); });
        c.steps = new Object[]{"amount", 0, "time", 1, "items", 0, "amount", 3, "items", 0, "time", 0.4, "items", 0, "time", 0.01, "items", 0, "time", 0.75, "rotation", 123.5, "clock", 7.25, "items", 0, "amount", 1450, "rotation", -31, "clock", 903.5, "items", 0, "pixelate", 1, "items", 0, "pixelate", 0, "amount", 27, "time", 1, "items", 0};
        return c;
    }

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = java.nio.file.Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        Throwable[] error = {null};
        boolean[] done = {false};
        new arc.backend.headless.HeadlessApplication(new ApplicationCore(){
            @Override public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-units-screens").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null){
                        @Override public boolean active(){ return online; }
                    };
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    Vars.content.init();
                    java.nio.file.Files.write(dir.resolve("units-screens.json"), json().getBytes(StandardCharsets.UTF_8));
                }catch(Throwable e){
                    error[0] = e;
                }
                done[0] = true;
            }
        }, e -> error[0] = e);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new RuntimeException(error[0]);
    }

    static Object unsafe(Class<?> type) throws Exception{
        Field f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        return ((sun.misc.Unsafe)f.get(null)).allocateInstance(type);
    }

    static final String[][] TEXTS = {
        {"stat.health", "abc"}, {"stat.shieldhealth", "cab"}, {"stat.payloadcapacity", "bca"}, {"units.processorcontrol", "a cab"},
        {"lastaccessed", "abc: {0}"}, {"lastcommanded", "bac: {0}"}, {"ability.forcefield", "A field"}, {"ability.forcefield.description", "abc cab bca abc cab bca abc cab bca abc cab bca abc cab bca abc cab bca abc cab bca"},
        {"ability.shieldarc", "An arc"}, {"ability.stat.shield", "[stat]{0}[lightgray] abc"}, {"ability.stat.repairspeed", "[stat]{0}/s"}, {"ability.stat.cooldown", "{0} bc"}, {"bullet.range", "{0} cb"},
        {"ability.repairfield", "Repairs"}, {"ability.armorplate", "Plates"}, {"ability.armorplate.description", "ab"}};

    static String json() throws Exception{
        app = Core.app; // whose queue VectorsUiScreens' play runs, as its own json sets it
        r = new java.util.Random(53);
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
        for(ContentType type : new ContentType[]{ContentType.item, ContentType.unit, ContentType.block}){
            for(Content content : Vars.content.getBy(type)){
                UnlockableContent u = (UnlockableContent)content;
                u.uiIcon = atlas.find(u.name + "-shown");
                u.fullIcon = atlas.find(u.name + "-full");
                u.localizedName = u.name;
            }
        }
        for(UnitType type : Vars.content.units()) type.itemCircleRegion = atlas.find("ring-item");
        Field icons = Fonts.class.getDeclaredField("stringIcons");
        icons.setAccessible(true);
        ((ObjectMap<String, String>)icons.get(null)).put("micro-processor", "bc");
        Vars.renderer = (Renderer)unsafe(PixelRenderer.class);
        Vars.state = new GameState();

        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        online = false;
        cases.add("\"plain\": " + play(display(unit(UnitTypes.dagger), c -> {}, "act", 0.1, "draw", 0, "health", 0.5, "draw", 0, "draw", 0, "health", 0, "draw", 0, "health", 1.5, "act", 0.1, "draw", 0)));
        cases.add("\"field\": " + play(display(unit(UnitTypes.quasar), c -> {}, "act", 0.1, "draw", 0, "shield", 130, "draw", 0, "draw", 0, "shield", 1000, "draw", 0, "shield", 0, "act", 0.1, "draw", 0)));
        cases.add("\"arc\": " + play(display(unit(UnitTypes.tecta), c -> {}, "act", 0.1, "draw", 0, "data", 730.5, "draw", 0, "draw", 0, "data", 0, "draw", 0)));
        cases.add("\"carrier\": " + play(display(unit(UnitTypes.quad), c -> {}, "act", 0.1, "draw", 0, "block", 0, "act", 0.1, "act", 0.1, "draw", 0, "unit", 0, "block", 1, "act", 0.1, "act", 0.1, "draw", 0, "draw", 0,
            "block", 2, "block", 0, "unit", 1, "block", 1, "act", 0.1, "act", 0.1, "draw", 0, "drop", 0, "act", 0.1, "act", 0.1, "draw", 0,
            "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "block", 0, "act", 0.1, "act", 0.1,
            "block", 0, "act", 0.1, "act", 0.1, "draw", 0,
            // as much as before, so the payloads stay as they were
            "drop", 0, "block", 1, "act", 0.1, "act", 0.1, "drop", 0, "block", 0, "act", 0.1, "act", 0.1, "draw", 0)));
        UnitTypes.quad.payloadCapacity = 0f;
        cases.add("\"empty\": " + play(display(unit(UnitTypes.quad), c -> {}, "act", 0.1, "draw", 0)));
        Unit arcs = unit(UnitTypes.tecta);
        arcs.abilities = new Ability[]{arcs.abilities[0], new ShieldArcAbility()};
        cases.add("\"arcs\": " + play(display(arcs, c -> {}, "act", 0.1, "data", 90, "draw", 0, "draw", 0)));
        cases.add("\"both\": " + play(display(unit(UnitTypes.oct), c -> {}, "act", 0.1, "draw", 0, "shield", 1200, "unit", 0, "unit", 1, "act", 0.1, "act", 0.1, "draw", 0)));
        Unit played = unit(UnitTypes.alpha);
        Player player = Player.create();
        player.name = "cab";
        player.color.set(0.5f, 0.25f, 1f, 1f);
        played.controller(player);
        played.lastCommanded = "bab";
        cases.add("\"player\": " + play(display(played, c -> {}, "act", 0.1, "draw", 0)));
        online = true;
        cases.add("\"playerOnline\": " + play(display(played, c -> {}, "act", 0.1, "draw", 0)));
        cases.add("\"uncommanded\": " + play(display(unit(UnitTypes.dagger), c -> {}, "act", 0.1)));
        for(int i = 0; i < 16; i++){
            online = (i & 1) != 0;
            Core.settings.put("mouseposition", (i & 2) != 0 && i < 8);
            Core.settings.put("position", (i & 2) != 0 && i >= 8);
            cases.add("\"logic" + i + "\": " + play(logic((i & 4) != 0 || i > 11, i != 7, i * 13, 200 - i * 7)));
        }
        online = false;
        cases.add("\"panels\": " + play(panels()));
        String digits = digits();
        Fonts.outline = font(digits, 0);
        cases.add("\"carried\": " + play(carried()));

        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        out.add("\"bundle\": " + bundle).add("\"cases\": " + cases);
        out.add("\"digits\": " + str(digits)).add("\"small\": " + str(small)).add("\"large\": " + str(large)).add("\"regions\": " + atlas.made);
        return out.toString();
    }
}
