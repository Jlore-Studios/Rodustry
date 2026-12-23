// Rodustry: original file (GPL-3.0).
// The systems lane's vectors for the dialogs of logic and content: ContentInfoDialog, DatabaseDialog, EffectsDialog and
// CanvasEditDialog, each driven step by step in a scene, and what logic's blocks do with fonts and the interface ("blocks"). Written to RODUSTRY_OUT/vectors/logicdialogs.json for their specs in
// tests/core/ui/dialogs/ (tests/logicdialogs.luau replays it). VectorsArcDialogs plays the cases, VectorsUiScreens writes the
// tree, and VectorsUiStyles makes the fonts and the atlas:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsArcDialogs.java tools/extract/VectorsSystemsDialogs.java
//
// A step is VectorsArcDialogs', but its tree is [i, children...], where elements[i] is the element without its children, or 0
// where it is the step before's. Every case has the steps of ops() too. What a region or vertices are drawn with, when the
// transform isn't the last one's, is told as "at" and the transform's six numbers.
//
// sizes has what EffectsDialog finds each of Fx's effects to take, [name, bits], in the order of Fx's fields. files are the
// images that the canvas's cases import, in hex, and bundle the texts.
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.effect.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.logic.*;
import mindustry.logic.LogicFx.*;
import mindustry.mod.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.FileChooser.*;
import mindustry.ui.dialogs.*;
import mindustry.world.*;
import mindustry.world.blocks.logic.*;
import mindustry.world.blocks.logic.CanvasBlock.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.util.*;

import static rodustry.VectorsArcDialogs.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsSystemsDialogs{
    static final String[] BUNDLE = {"empty", "bac", "editmessage", "cab bca", "ok", "MM", "bar.displaytoolarge", "abc {0} cab {1}", "back", "bac", "open", "abc", "save", "cab", "info.title", "abM", "database", "Mab", "all", "aaa", "players.search", "bcab", "none.found", "xxx", "database.patched", "abc cab",
        "category.purpose", "Ea", "category.general", "Ma", "stat.health", "cab", "stat.health.info", "abc bca", "stat.hardness", "bab", "unlock.incampaign", "abc abc", "content.createdby", "by {0}", "viewfields", "cba",
        "mod.display", "a mod: {0}", "import", "ab", "export", "ba", "team.crux.log", "abc cab bca", "name.token.warn", "caMb", "copied", "bb"};

    static final LinkedHashMap<String, Integer> elements = new LinkedHashMap<>();
    static final TreeMap<String, byte[]> files = new TreeMap<>();
    static final Seq<Object> patched = new Seq<>();
    static final Affine2 last = new Affine2();
    static boolean held, few;
    static int mouseX, mouseY;
    static FileChooserParams asked;
    static ContentLoader loader;
    static UI ui;

    static void tell(Object what){
        told.append(what).append(' ');
    }

    @SuppressWarnings("unchecked")
    static <T> T bare(Class<T> type) throws Exception{
        Field f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        return (T)((sun.misc.Unsafe)f.get(null)).allocateInstance(type);
    }

    static class FakeUI extends UI{
        @Override public void loadAnd(Runnable call){ tell("load"); call.run(); }
        @Override public void showInfoFade(String info){ tell("fade " + info); }
        @Override public void showException(Throwable t){ tell("exception"); }
        @Override public void showException(String text, Throwable t){ tell("exception " + text); }
    }

    /** The game's data, of which some content is said to be patched. */
    static class Data extends DataManager{
        @Override public boolean isPatched(Object content){ return patched.contains(content); }
    }

    /** The content, of which the database is shown a few. */
    static class Few extends ContentLoader{
        @Override public Seq<Content>[] getContentMap(){
            if(!few) return super.getContentMap();
            Seq<Content>[] out = new Seq[super.getContentMap().length];
            for(int i = 0; i < out.length; i++) out[i] = super.getContentMap()[i].select(c -> c.id % 38 == 0 || c.id % 38 == 7 || c == Blocks.duo);
            return out;
        }
    }

    /** Tells the transform when it isn't what it was. */
    static void moved(){
        Affine2 now = new Affine2().set(Draw.trans());
        if(now.m00 == last.m00 && now.m01 == last.m01 && now.m02 == last.m02 && now.m10 == last.m10 && now.m11 == last.m11 && now.m12 == last.m12) return;
        last.set(now);
        tell("at " + bits(now.m00, now.m01, now.m02, now.m10, now.m11, now.m12));
    }

    static class Moving extends Recorder{
        @Override protected void draw(Texture texture, float[] v, int offset, int count){
            moved();
            super.draw(texture, v, offset, count);
            if(count == 24 && v[offset + 2] != v[offset + 14]) told.append(bits(v[offset + 14])).append(' ');
        }
        @Override protected void draw(TextureRegion t, float x, float y, float originX, float originY, float width, float height, float rotation){
            moved();
            super.draw(t, x, y, originX, originY, width, height, rotation);
        }
    }

    static void each(Cons<UnlockableContent> cons){
        for(Seq<Content> contents : loader.getContentMap()) for(Content c : contents) if(c instanceof UnlockableContent u) cons.get(u);
    }

    /** What every case starts from. */
    static Play play(Runnable build, Object... steps){
        Play c = new Play();
        c.build = () -> {
            patched.clear();
            held = false;
            few = true;
            mouseX = mouseY = 0;
            asked = null;
            last.idt();
            Vars.ui = ui;
            Vars.ui.content = new ContentInfoDialog();
            Vars.player = null;
            Vars.mobile = false;
            Vars.state.data = new Data();
            Time.globalTime = 0f;
            build.run();
        };
        ops(c);
        c.steps = steps;
        return c;
    }

    static void ops(Play c){
        c.ops.put("text", v -> nth(TextButton.class, (int)v).fireClick());
        c.ops.put("image", v -> nth(ImageButton.class, (int)v).fireClick());
        c.ops.put("icon", v -> nth(Image.class, (int)v).fireClick());
        c.ops.put("over", v -> pointer(nth(Image.class, (int)v), arc.scene.event.InputEvent.InputEventType.enter));
        c.ops.put("held", v -> held = v > 0);
        c.ops.put("console", v -> Core.settings.put("console", v > 0));
        c.ops.put("mobile", v -> Vars.mobile = v > 0);
        c.ops.put("time", v -> Time.globalTime = v);
        c.ops.put("acts", v -> { for(int i = 0; i < v; i++) Core.scene.act(0.02f); });
        c.ops.put("mouse", v -> { mouseX = (int)v / 1000; mouseY = (int)v % 1000; });
    }

    // The information -------------------------------------------------------------------------------------------------

    /** A team's entry: upstream has the class, but none of them yet. It joins a loader that is thrown away. */
    static TeamEntry entry(){
        ContentLoader content = Vars.content;
        Vars.content = new ContentLoader();
        TeamEntry entry = new TeamEntry(Team.crux);
        Vars.content = content;
        entry.uiIcon = entry.fullIcon = Core.atlas.find("team-crux");
        entry.localizedName = entry.name;
        // a description of what has no stats
        entry.description = "cab";
        return entry;
    }

    static Play info(){
        UnlockableContent[] shown = {Items.copper, Blocks.duo, UnitTypes.dagger, Liquids.water, StatusEffects.burning, entry(), Blocks.graphitePress, Items.lead, Weathers.rain, SectorPresets.groundZero, Blocks.router, Items.sporePod};
        Play c = play(() -> {
            dialogs = new Dialog[]{Vars.ui.content};
            Items.copper.description = "abc :water: cab bca abc cab bca abc cab bca abc cab bca abc cab bca abc cab bca";
            Items.copper.details = "a :slag: b";
            Items.copper.hideDetails = false;
            Items.lead.description = "cab";
            Items.lead.details = "bca";
            Items.lead.hideDetails = false;
            Items.lead.credit = "abc";
            Items.sporePod.description = "bab";
            Items.sporePod.details = "x";
            Items.sporePod.alwaysUnlocked = true;
            Mods.ModMeta meta = new Mods.ModMeta();
            meta.name = "abc";
            meta.displayName = "cab";
            Items.lead.minfo.mod = new Mods.LoadedMod(null, null, null, null, meta);
            Blocks.router.description = "xx";
            StatusEffects.burning.details = "ab";
            patched.addAll(Items.copper, Blocks.duo);
        }, "info", 0, "act", 0.5, "draw", 0, "info", 7, "act", 0.1, "draw", 0, "key", KeyCode.f1.ordinal(), "act", 0.6, "act", 0.1,
            "state", PLAYING, "info", 0, "act", 0.5, "act", 0.1, "info", 1, "act", 0.1, "info", 2, "act", 0.1, "info", 3, "act", 0.1, "info", 4, "act", 0.1, "info", 5, "act", 0.1,
            "key", KeyCode.a.ordinal(), "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1, "console", 1, "info", 6, "act", 0.5, "text", 1, "info", 11, "act", 0.1, "text", 1, "info", 8, "act", 0.1, "text", 1, "info", 9, "act", 0.1, "text", 1, "info", 10, "act", 0.1, "text", 1, "draw", 0,
            "info", 5, "act", 0.1, "text", 1, "text", 0, "act", 0.6, "act", 0.1, "show", 0, "act", 0.1);
        c.ops.put("info", v -> ((ContentInfoDialog)dialogs[0]).show(shown[(int)v]));
        return c;
    }

    // The database ----------------------------------------------------------------------------------------------------

    static Object get(Object from, String name){
        try{
            Field f = from.getClass().getDeclaredField(name);
            f.setAccessible(true);
            return f.get(from);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static Play database(){
        String[] texts = {"", "ce", "E", "xx", "Ea", "de"};
        Play c = play(() -> {
            // enough tabs for a second row, some of them no planets, and none with a planet's id: Java orders those by a set's
            for(int i = 8; i < 17; i++) Items.copper.databaseTabs.add(Vars.content.items().get(i));
            Items.copper.databaseTabs.add(Planets.tantros);
            Blocks.berylliumWall.hideDatabase = true;
            // in the menu neither shows, nor counts for the order
            patched.add(Blocks.duo);
            Vars.state.rules.bannedBlocks.add(Blocks.duo);
            for(Block b : Vars.content.blocks()) if(b.id % 38 == 0) Vars.state.rules.bannedBlocks.add(b);
            Blocks.coalCentrifuge.allDatabaseTabs = true;
            Blocks.duo.localizedName = "abE";
            dialogs = new Dialog[]{new DatabaseDialog(), Vars.ui.content};
        }, "show", 0, "act", 0.5, "act", 0.1, "draw", 0, "type", 1, "act", 0.1, "type", 2, "act", 0.1, "type", 3, "act", 0.1, "type", 0, "act", 0.1,
            // a planet's, another's, an item's, and all
            "image", 1, "act", 0.1, "image", 2, "act", 0.1, "image", 6, "act", 0.1, "draw", 0, "image", 0, "act", 0.1, "over", 16, "onto", 1, "timer", 0, "acts", 3, "off", 1, "acts", 20,
            "width", 300, "act", 0.1, "draw", 0, "width", 60, "act", 0.1, "width", 368, "act", 0.1, "width", 2000, "act", 0.1, "width", 800, "hide", 0, "act", 0.6, "act", 0.1,
            // in a game what's locked is shown, and what is banned comes last
            "rules", 1, "state", PLAYING, "show", 0, "act", 0.5, "act", 0.1, "draw", 0, "image", 0, "act", 0.1, "draw", 0, "console", 1, "type", 4, "act", 0.1, "type", 5, "act", 0.1, "type", 0, "act", 0.1, "find", 0, "act", 0.5, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1,
            "held", 1, "find", 0, "find", 1, "act", 0.5, "hide", 1, "act", 0.6, "act", 0.1, "held", 0, "mobile", 1, "type", 0, "act", 0.1, "onto", 1, "acts", 3, "off", 1, "acts", 20, "find", 1, "act", 0.1, "hide", 1, "act", 0.6, "mobile", 0, "hide", 0, "act", 0.6, "act", 0.1,
            // the campaign's planet
            "rules", 2, "show", 0, "act", 0.5, "act", 0.1, "hide", 0, "act", 0.6, "act", 0.1, "rules", 3, "show", 0, "act", 0.5, "hide", 0, "act", 0.6, "act", 0.1,
            "rules", 4, "show", 0, "act", 0.5, "hide", 0, "act", 0.6, "act", 0.1, "rules", 0, "state", MENU, "whole", 0, "list", 0);
        c.ops.put("type", v -> type(0, texts[(int)v]));
        c.ops.put("rules", v -> {
            Vars.state.rules = new Rules();
            if(v == 1){
                Vars.state.rules.planet = Planets.serpulo;
                Vars.state.rules.bannedBlocks.add(Blocks.duo);
                Vars.state.rules.bannedUnits.add(UnitTypes.dagger);
                patched.addAll(Blocks.duo, Items.copper);
            }else if(v == 2){
                Vars.state.rules.sector = SectorPresets.groundZero.sector;
            }else if(v == 3){
                Vars.state.rules.sector = Planets.erekir.sectors.first();
            }else if(v == 4){
                Vars.state.rules.planet = Planets.gier;
            }
        });
        // the picture of an item with a letter of its own, or a block without
        UnlockableContent[] some = {Liquids.water, Blocks.duo};
        Func<Float, Image> picture = v -> {
            for(int i = 0; i < VectorsUiScreens.count; i++){
                if(order[i] instanceof Image image && image.getDrawable() instanceof arc.scene.style.TextureRegionDrawable d && image.parent instanceof arc.scene.ui.layout.Stack && d.getRegion() == some[v.intValue()].uiIcon) return image;
            }
            throw new IllegalStateException(some[v.intValue()].name);
        };
        c.ops.put("find", v -> picture.get(v).fireClick());
        c.ops.put("onto", v -> pointer(picture.get(v), arc.scene.event.InputEvent.InputEventType.enter));
        c.ops.put("off", v -> pointer(picture.get(v), arc.scene.event.InputEvent.InputEventType.exit));
        c.ops.put("whole", v -> few = false);
        c.ops.put("list", v -> {
            dialogs[0] = new DatabaseDialog();
            for(String name : new String[]{"checkTabList", "sortContents"}){
                try{
                    Method m = DatabaseDialog.class.getDeclaredMethod(name);
                    m.setAccessible(true);
                    m.invoke(dialogs[0]);
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
            }
            for(UnlockableContent tab : (Seq<UnlockableContent>)get(dialogs[0], "allTabs")) tell(tab.name);
            for(var cat : (OrderedMap<String, OrderedMap<String, Seq<UnlockableContent>>>)get(dialogs[0], "sortedContents")){
                for(var tag : cat.value) tell(cat.key + "/" + tag.key + ": " + tag.value.toString(",", u -> u.name + "=" + u.databaseTabs.toSeq().sort().toString("+", t -> t.name) + (u.allDatabaseTabs ? "*" : "") + (u.hideDatabase ? "-" : "") + (u.isHidden() ? "!" : "")));
            }
        });
        return c;
    }

    // The effects -----------------------------------------------------------------------------------------------------

    /** What the effects ask of the renderer, which a headless game has none of. */
    static Renderer renderer() throws Exception{
        Renderer renderer = bare(Renderer.class);
        renderer.bubbles = new TextureRegion[16];
        Field lights = Renderer.class.getDeclaredField("lights");
        lights.setAccessible(true);
        lights.set(renderer, new mindustry.graphics.LightRenderer());
        for(int i = 0; i < 16; i++) renderer.bubbles[i] = Core.atlas.find("bubble-" + i);
        return renderer;
    }

    static Play effects(){
        Play c = play(() -> {
            // one that init() readies
            ParticleEffect particles = new ParticleEffect();
            particles.length = 21f;
            particles.sizeFrom = 3f;
            particles.sizeTo = 5f;
            Seq<EffectEntry> some = Seq.with(new EffectEntry(Fx.none).name("none"), new EffectEntry(Fx.blockCrash).name("a").data(Block.class), new EffectEntry(Fx.rotateBlock).name("b").data(Block.class),
                new EffectEntry(new Effect(20f, e -> {
                    e.lifetime = 7f;
                    Draw.color(e.color);
                    Fill.square(e.x + e.time, e.y, 5f + e.id, 30f);
                })).name("warn"), new EffectEntry(Fx.explosion).name("c").bounds(33f), new EffectEntry(new Effect(20f, e -> Fill.crect(3f, -9f, 4f, 2f))).name("cab"), new EffectEntry(particles).name("bb"));
            dialogs = new Dialog[]{new EffectsDialog(), new EffectsDialog(some)};
        }, "show", 0, "act", 0.5, "time", 33.25, "draw", 0, "act", 0.1, "acts", 5, "draw", 0, "enter", 2, "cell", 2, "draw", 0, "width", 1200, "act", 0.1, "draw", 0, "width", 200, "act", 0.1, "draw", 0, "width", 800, "hide", 0, "act", 0.6, "act", 0.1,
            "pick", 0, "act", 0.5, "enter", 1, "time", 400, "draw", 0, "leaves", 1, "cell", 1, "act", 0.6, "act", 0.1, "sizes", 0,
            "pick", 1, "act", 0.5, "acts", 3, "draw", 0, "acts", 3, "draw", 0, "acts", 6, "draw", 0, "acts", 20, "draw", 0, "enter", 2, "draw", 0, "sizes", 1, "cell", 2, "act", 0.6, "act", 0.1, "show", 1, "act", 0.1, "enter", 2, "draw", 0, "cell", 2, "act", 0.1,
            "batch", 0, "throws", 0, "batch", 0, "show", 0, "act", 0.1, "batch", 0);
        c.ops.put("pick", v -> ((EffectsDialog)dialogs[(int)v]).show(entry -> tell(entry.name)));
        Func<Float, Element> cell = v -> nth(arc.scene.ui.layout.Stack.class, v.intValue() + 1);
        c.ops.put("cell", v -> cell.get(v).fireClick());
        c.ops.put("enter", v -> pointer(cell.get(v), arc.scene.event.InputEvent.InputEventType.enter));
        c.ops.put("leaves", v -> pointer(cell.get(v), arc.scene.event.InputEvent.InputEventType.exit));
        c.ops.put("sizes", v -> { for(EffectEntry entry : (Iterable<EffectEntry>)get(dialogs[(int)v], "entries")) tell(entry.name + " " + bits(entry.bounds)); });
        // what throws leaves the batch that measured it
        c.ops.put("throws", v -> dialogs = new Dialog[]{new EffectsDialog(Seq.with(new EffectEntry(new Effect(20f, e -> {
            Fill.square(3f, 4f, 5f);
            throw new IllegalStateException("abc");
        })).name("abc")))});
        Batch batch = Core.batch;
        c.ops.put("batch", v -> {
            tell(Core.batch == batch);
            Core.batch = batch;
        });
        return c;
    }

    static String sizes(){
        Batch batch = Core.batch;
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(EffectEntry entry : (Iterable<EffectEntry>)get(EffectsDialog.withAllEffects(), "entries")) out.add("[" + str(entry.name) + ", " + str(bits(entry.bounds)) + "]");
        Core.batch = batch;
        return out.toString();
    }

    // The canvas ------------------------------------------------------------------------------------------------------

    static byte[] png(int width, int height, int[] colors){
        Pixmap pix = new Pixmap(width, height);
        for(int y = 0; y < height; y++) for(int x = 0; x < width; x++){
            // the palette's own colors, any others, and some that aren't whole
            int color = r.nextInt(3) == 0 ? colors[r.nextInt(colors.length)] : r.nextInt();
            if(r.nextInt(3) > 0) color |= 0xff;
            pix.set(x, y, color);
        }
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        try{
            var writer = new PixmapIO.PngWriter();
            writer.setFlipY(false);
            writer.write(bytes, pix);
        }catch(IOException e){
            throw new RuntimeException(e);
        }
        return bytes.toByteArray();
    }

    static Fi file(String name){
        return new Fi(name){
            @Override public InputStream read(){ return new ByteArrayInputStream(files.get(name)); }
            @Override public OutputStream write(boolean append){
                if(name.startsWith("no")) throw new ArcRuntimeException("no");
                return new ByteArrayOutputStream(){
                    @Override public void close(){
                        Pixmap pix = new Pixmap(toByteArray());
                        StringBuilder b = new StringBuilder();
                        for(int i = 0; i < pix.width * pix.height; i++) b.append(Integer.toHexString(pix.get(i % pix.width, i / pix.width))).append(',');
                        tell("writes " + pix.width + "x" + pix.height + " " + b);
                    }
                };
            }
        };
    }

    static String hex(byte[] bytes){
        StringBuilder b = new StringBuilder();
        for(byte x : bytes) b.append(String.format("%02x", x));
        return b.toString();
    }

    static String[] images(String prefix){
        return new String[]{prefix + "big", prefix + "tall", prefix + "small", prefix + "same", prefix + "flat", "bad"};
    }

    static Play canvas(CanvasBlock block, String prefix, boolean mobile, Object... steps){
        CanvasBuild[] build = {null};
        String[] images = images(prefix);
        Seq<Cons<ConfigEvent>> heard = new Seq<>();
        Runnable open = () -> dialogs = new Dialog[]{new CanvasEditDialog(build[0])};
        Play c = play(() -> {
            Vars.mobile = mobile;
            Vars.world = new World();
            Tile tile = new Tile(5, 5);
            CanvasBuild b = (CanvasBuild)block.newBuilding();
            b.create(block, Team.sharded);
            b.tile = tile;
            b.x = b.y = 40f;
            tile.build = b;
            for(int i = 0; i < block.canvasSize * block.canvasSize; i++) b.setPixel(i, i * i / 7 % block.palette.length);
            build[0] = b;
            if(heard.isEmpty()){
                heard.add(e -> { if(e.tile == build[0]) tell("config " + e.player + " " + hex((byte[])e.value)); });
                Events.on(ConfigEvent.class, heard.first());
            }
            open.run();
        }, steps);
        Prov<Element> area = () -> ((Table)dialogs[0].cont.getChildren().first()).getChildren().first();
        // a pixel's middle, by its x times 100 and its y, both from the area's bottom left
        Func<Float, Vec2> at = v -> {
            Element e = area.get();
            float size = block.canvasSize;
            return Core.scene.stageToScreenCoordinates(e.localToStageCoordinates(new Vec2(((int)(v / 100) + 0.5f) * e.getWidth() / size, (v % 100 + 0.5f) * e.getHeight() / size)));
        };
        c.ops.put("press", v -> { Vec2 p = at.get(v); tell(Core.scene.touchDown((int)p.x, (int)p.y, 0, KeyCode.mouseLeft)); });
        c.ops.put("middle", v -> { Vec2 p = at.get(v); tell(Core.scene.touchDown((int)p.x, (int)p.y, 0, KeyCode.mouseMiddle)); Core.scene.touchUp((int)p.x, (int)p.y, 0, KeyCode.mouseMiddle); });
        c.ops.put("grab", v -> { Vec2 p = at.get(v); tell(Core.scene.touchDown((int)p.x, (int)p.y, 0, KeyCode.mouseMiddle)); });
        c.ops.put("drop", v -> { Vec2 p = at.get(v); tell(Core.scene.touchUp((int)p.x, (int)p.y, 0, KeyCode.mouseMiddle)); });
        c.ops.put("right", v -> { Vec2 p = at.get(v); tell(Core.scene.touchDown((int)p.x, (int)p.y, 0, KeyCode.mouseRight)); });
        c.ops.put("free", v -> { Vec2 p = at.get(v); tell(Core.scene.touchUp((int)p.x, (int)p.y, 0, KeyCode.mouseRight)); });
        c.ops.put("drag", v -> { Vec2 p = at.get(v); tell(Core.scene.touchDragged((int)p.x, (int)p.y, 0)); });
        c.ops.put("release", v -> { Vec2 p = at.get(v); tell(Core.scene.touchUp((int)p.x, (int)p.y, 0, KeyCode.mouseLeft)); });
        c.ops.put("point", v -> { Vec2 p = at.get(v); mouseX = (int)p.x; mouseY = (int)p.y; });
        c.ops.put("pixels", v -> {
            Pixmap pix = (Pixmap)get(dialogs[0], "pix");
            StringBuilder s = new StringBuilder();
            for(int i = 0; i < pix.width * pix.height; i++) {
                int color = 0;
                while(block.palette[color] != pix.get(i % pix.width, i / pix.width)) color++;
                s.append((char)('a' + color));
            }
            tell(s + " " + get(dialogs[0], "curColor") + " " + get(dialogs[0], "modified"));
        });
        c.ops.put("gone", v -> build[0].tile.build = v > 0 ? null : build[0]);
        c.ops.put("choose", v -> asked.handleChooseResult(file(images[(int)v])));
        c.ops.put("write", v -> asked.handleChooseResult(file(v > 0 ? "none" : "yes")));
        c.ops.put("open", v -> open.run());
        return c;
    }

    static final Object[] SMALL = {"show", 0, "act", 0.5, "act", 0.1, "draw", 0, "pixels", 0, "image", 3, "act", 0.1, "press", 303, "drag", 808, "drag", 802, "act", 0.1, "release", 802, "pixels", 0, "point", 505, "draw", 0, "point", 11, "draw", 0, "point", 1111, "draw", 0, "mouse", 0, "draw", 0, "point", 1505, "draw", 0, "point", 513, "draw", 0, "mouse", 0,
        "acts", 90, "pixels", 0, "image", 0, "draw", 0, "image", 5, "act", 0.1, "press", 1100, "drag", 1500, "drag", 8, "release", 8, "pixels", 0, "middle", 303, "pixels", 0, "right", 404, "drag", 409, "release", 409, "drag", 606, "free", 606, "drag", 902, "pixels", 0,
        // a fill, one of its own color, and none outside
        "image", 9, "image", 6, "act", 0.1, "press", 700, "pixels", 0, "press", 700, "pixels", 0, "drag", 909, "release", 909, "middle", 5, "press", 1111, "pixels", 0, "image", 9, "press", 0, "release", 0, "pixels", 0,
        // neither a fill nor a color picked is drawn on with
        "image", 9, "image", 2, "press", 505, "image", 9, "drag", 909, "release", 909, "pixels", 0, "grab", 303, "drag", 900, "pixels", 0, "drop", 900,
        "acts", 90, "text", 1, "choose", 0, "pixels", 0, "draw", 0, "text", 1, "choose", 1, "pixels", 0, "text", 1, "choose", 2, "pixels", 0, "text", 1, "choose", 3, "pixels", 0, "text", 1, "choose", 4, "pixels", 0, "text", 1, "choose", 5, "pixels", 0,
        "text", 2, "write", 0, "write", 1, "acts", 40, "text", 0, "act", 0.6, "act", 0.1,
        // closed by a resize, and as the canvas goes, which keeps nothing
        "open", 0, "show", 0, "act", 0.5, "press", 202, "release", 202, "width", 700, "act", 0.6, "act", 0.1, "act", 0.1, "act", 0.1, "width", 800, "act", 0.1, "open", 0, "show", 0, "act", 0.5, "act", 0.1, "image", 4, "press", 505, "drag", 911, "release", 911, "pixels", 0, "gone", 1, "act", 0.1, "act", 0.6, "act", 0.1, "gone", 0, "open", 0, "show", 0, "act", 0.5, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1};
    static final Object[] LARGE = {"show", 0, "act", 0.5, "act", 0.1, "draw", 0,
        // a fill at a row's end, with its color at the start of the next rows, which it doesn't reach
        "image", 2, "press", 2306, "release", 2306, "press", 2308, "release", 2308, "press", 7, "release", 7, "press", 8, "release", 8, "press", 9, "release", 9, "image", 3, "image", 17, "press", 2306, "release", 2306, "pixels", 0, "image", 17, "image", 7,
        "press", 303, "drag", 2120, "release", 2120, "pixels", 0, "point", 1207, "draw", 0, "text", 1, "choose", 0, "text", 1, "choose", 1, "pixels", 0, "text", 1, "choose", 2, "pixels", 0, "text", 0, "act", 0.6, "act", 0.1};
    static final Object[] MOBILE = {"show", 0, "act", 0.5, "act", 0.1, "point", 505, "draw", 0, "press", 303, "release", 303, "pixels", 0, "text", 0, "act", 0.6, "act", 0.1, "height", 300, "open", 0, "show", 0, "act", 0.1, "draw", 0, "hide", 0, "act", 0.6, "act", 0.1, "width", 400, "height", 900, "open", 0, "show", 0, "act", 0.1, "hide", 0, "act", 0.6, "act", 0.1};

    // The whole -------------------------------------------------------------------------------------------------------

    // The blocks ------------------------------------------------------------------------------------------------------

    static final String[] TEXTS = {"", "abc", "a\nb", "ab :water: c", "cab\rbca", "abc cab bca abc cab bca abc cab", "\n".repeat(23), "a".repeat(399), " cab ", "abc cab bca ".repeat(9)};
    static final int MESSAGE = 0, WORLD_MESSAGE = 1, WORLD_PROCESSOR = 2, PROCESSOR = 3, CANVAS = 4, DISPLAY = 5, TILES = 6;
    static Input.TextInput wanted;

    /** A display's buffer, without a Gl. */
    static class Buffer extends arc.graphics.gl.FrameBuffer{
        @Override public void begin(){ tell("begin"); }
        @Override public void end(){ tell("end"); }
        @Override public int getWidth(){ return 80; }
        @Override public int getHeight(){ return 60; }
    }

    static mindustry.gen.Building building(Block block, int n, mindustry.gen.Building b){
        b.create(block, Team.sharded);
        b.tile = new Tile(5 + n * 7, 9 + n);
        b.tile.build = b;
        b.x = b.tile.worldx() + block.offset;
        b.y = b.tile.worldy() + block.offset;
        return b;
    }

    /** What logic's blocks do with fonts and the interface: texts, tags, icons, printed characters and edit buttons. */
    static Play blocks(){
        mindustry.gen.Building[] bs = new mindustry.gen.Building[7];
        Seq<Cons<ConfigEvent>> heard = new Seq<>();
        Play c = play(() -> {
            dialogs = new Dialog[0];
            wanted = null;
            Vars.world = new World();
            Vars.player = mindustry.gen.Player.create();
            Vars.player.team(Team.crux);
            Vars.state.rules = new Rules();
            try{
                Vars.renderer = bare(Renderer.class);
                ((ObjectMap<?, ?>)hidden(Fonts.class, "largeIcons")).clear();
                bs[MESSAGE] = building(Blocks.message, 0, ((MessageBlock)Blocks.message).new MessageBuild(){ @Override public void deselect(){ tell("deselects"); } });
                bs[WORLD_MESSAGE] = building(Blocks.worldMessage, 1, ((MessageBlock)Blocks.worldMessage).new MessageBuild(){ @Override public void deselect(){ tell("deselects"); } });
                for(int i = 2; i < bs.length; i++){
                    Block block = new Block[]{null, null, Blocks.worldProcessor, Blocks.microProcessor, Blocks.canvas, Blocks.logicDisplay, Blocks.tileLogicDisplay}[i];
                    bs[i] = building(block, i, block.newBuilding());
                }
                ((LogicDisplay.LogicDisplayBuild)bs[DISPLAY]).buffer = bare(Buffer.class);
            }catch(Exception e){
                throw new RuntimeException(e);
            }
            if(heard.isEmpty()){
                heard.add(e -> { if(e.tile == bs[MESSAGE] || e.tile == bs[WORLD_MESSAGE]) tell("config " + str((String)e.value) + " " + str(((MessageBlock.MessageBuild)e.tile).message.toString())); });
                Events.on(ConfigEvent.class, heard.first());
            }
            Core.camera.position.set(100f, 60f);
            Core.camera.resize(320f, 180f);
            Core.camera.update();
            Core.scene.marginLeft = 3f;
            Core.scene.marginBottom = 5f;
        },
            // a message: empty, short, on lines, with an icon, too wide
            "select", 0, "select", 0, "said", 1, "select", 0, "said", 2, "select", 0, "said", 3, "select", 0, "said", 5, "select", 0, "said", 9, "select", 0, "pixelate", 1, "select", 0, "pixelate", 0,
            // a world processor's tag, and none in one that isn't, or when it's pixelated
            "select", 2, "editor", 1, "select", 2, "tag", 1, "select", 2, "tag", 5, "select", 2, "tag", 9, "select", 2, "tag", 0, "select", 2, "tag", 1, "pixelate", 1, "select", 2, "icon", 1, "select", 2, "pixelate", 0, "select", 2, "select", 3,
            // an icon: a letter's own, a content's as the default letter, then the atlas' with the letter gone, and none
            "tag", 0, "icon", 2, "select", 2, "select", 3, "icon", 1, "select", 2, "lack", 0, "icon", 3, "select", 2, "icon", 4, "select", 2, "icon", 0, "select", 2, "editor", 0, "tag", 1, "select", 2,
            // characters
            "print", (int)'a', "print", (int)'M', "print", (int)'E', "print", (int)'q', "print", -5, "print", (int)'x',
            // the message's button and its dialog
            "said", 4, "config", 0, "act", 0.1, "draw", 0, "image", 0, "act", 0.5, "act", 0.1, "draw", 0, "typed", (int)'a', "typed", (int)'b', "act", 0.1, "text", 0, "act", 0.6, "act", 0.1, "act", 0.1,
            "image", 0, "act", 0.5, "act", 0.1, "text", 0, "act", 0.6, "act", 0.1, "act", 0.1,
            "said", 6, "image", 0, "act", 0.5, "typed", (int)'\n', "typed", (int)'\n', "typed", (int)'c', "act", 0.1, "text", 0, "act", 0.6, "act", 0.1, "act", 0.1,
            "said", 7, "image", 0, "act", 0.5, "typed", (int)'a', "typed", (int)'a', "act", 0.1, "text", 0, "act", 0.6, "act", 0.1, "act", 0.1,
            "said", 1, "image", 0, "act", 0.5, "act", 0.1, "write", 8, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1, "act", 0.1, "image", 0, "act", 0.5, "gone", 1, "act", 0.1, "act", 0.6, "act", 0.1, "act", 0.1, "gone", 0,
            // on a phone
            "mobile", 1, "said", 2, "image", 0, "answer", 2, "answer", 5, "answer", 0, "mobile", 0, "clear", 0,
            // a world message, which only an editor may change
            "config", 1, "act", 0.1, "image", 0, "act", 0.5, "act", 0.1, "write", 1, "text", 0, "act", 0.6, "act", 0.1, "act", 0.1, "editor", 1, "image", 0, "act", 0.5, "act", 0.1, "write", 1, "text", 0, "act", 0.6, "act", 0.1, "act", 0.1, "clear", 0,
            "config", 4, "act", 0.1, "image", 0, "act", 0.5, "act", 0.1, "draw", 0, "key", KeyCode.escape.ordinal(), "act", 0.6, "act", 0.1, "act", 0.1, "clear", 0,
            // a display of tiles that's too wide, or too tall
            "label", 0, "act", 0.1, "clear", 0, "label", 1, "act", 0.1, "draw", 0, "clear", 0, "label", 2, "act", 0.1, "clear", 0, "label", 3, "act", 0.1, "clear", 0);
        MessageBlock.MessageBuild[] message = {null};
        int[] icons = {0, 0xf000 + Liquids.water.id, Iconc.pencil, 0xf000 + Liquids.slag.id, 0xf000 + Liquids.oil.id};
        c.ops.put("said", v -> ((MessageBlock.MessageBuild)bs[MESSAGE]).handleString(TEXTS[(int)v]));
        c.ops.put("select", v -> { Draw.color(0.25f, 0.5f, 0.75f, 1f); bs[(int)v].drawSelect(); tell(bits(Draw.getColor().toFloatBits(), Fonts.outline.getScaleX()) + " " + Fonts.outline.usesIntegerPositions()); Draw.reset(); });
        c.ops.put("pixelate", v -> Vars.renderer.pixelate = v > 0);
        c.ops.put("editor", v -> Vars.state.rules.editor = v > 0);
        c.ops.put("tag", v -> { for(int i = WORLD_PROCESSOR; i <= PROCESSOR; i++) ((LogicBlock.LogicBuild)bs[i]).tag = v == 0 ? "" : TEXTS[(int)v]; });
        c.ops.put("icon", v -> { for(int i = WORLD_PROCESSOR; i <= PROCESSOR; i++) ((LogicBlock.LogicBuild)bs[i]).iconTag = (char)icons[(int)v]; });
        c.ops.put("lack", v -> Fonts.iconLarge.getData().setGlyph(0xf8d4, null));
        c.ops.put("print", v -> {
            LogicDisplay.LogicDisplayBuild display = (LogicDisplay.LogicDisplayBuild)bs[DISPLAY];
            int ch = (int)v;
            display.commands.addLast(DisplayCmd.get(LogicDisplay.commandPrint, 11, 512 | 7, Math.abs(ch) | (ch < 0 ? 512 : 0), 0, 0, 0));
            display.processCommands();
        });
        c.ops.put("config", v -> {
            Table table = new Table();
            bs[(int)v].buildConfiguration(table);
            Core.scene.add(table);
            table.pack();
            bs[(int)v].updateTableAlign(table);
        });
        c.ops.put("clear", v -> Core.scene.root.clearChildren());
        c.ops.put("typed", v -> { Core.scene.setKeyboardFocus(nth(TextArea.class, 0)); Core.scene.keyTyped((char)v); tell(str(nth(TextArea.class, 0).getText())); });
        c.ops.put("write", v -> type(0, TEXTS[(int)v]));
        c.ops.put("gone", v -> bs[MESSAGE].tile.build = v > 0 ? null : bs[MESSAGE]);
        c.ops.put("answer", v -> wanted.accepted.get(TEXTS[(int)v]));
        c.ops.put("label", v -> {
            TileableLogicDisplay.TileableLogicDisplayBuild tiles = (TileableLogicDisplay.TileableLogicDisplayBuild)bs[TILES];
            int max = ((TileableLogicDisplay)tiles.block).maxDisplayDimensions;
            tiles.tilesWidth = v == 1 || v == 3 ? max + 1 : max;
            tiles.tilesHeight = v >= 2 ? max + 1 : max;
            Table table = new Table();
            tiles.display(table);
            table.pack();
            Core.scene.add(table);
        });
        return c;
    }

    static Object hidden(Class<?> from, String name) throws Exception{
        Field f = from.getDeclaredField(name);
        f.setAccessible(true);
        return f.get(null);
    }

    static String pack(JsonValue tree){
        if(tree.isNumber()) return "0";
        StringJoiner own = new StringJoiner(", ", "{", "}"), out = new StringJoiner(", ", "[", "]");
        for(JsonValue x = tree.child; x != null; x = x.next) own.add(str(x.name) + ": " + (x.name.equals("children") ? "[]" : json(x)));
        out.add("" + elements.computeIfAbsent(own.toString(), k -> elements.size()));
        if(tree.has("children")) for(JsonValue x = tree.get("children").child; x != null; x = x.next) out.add(pack(x));
        return out.toString();
    }

    static String json(JsonValue value){
        if(value.isNull()) return "null";
        if(value.isBoolean()) return "" + value.asBoolean();
        if(value.isArray()){
            StringJoiner all = new StringJoiner(", ", "[", "]");
            for(JsonValue x = value.child; x != null; x = x.next) all.add(json(x));
            return all.toString();
        }
        if(!value.isObject()) return str(value.asString());
        StringJoiner out = new StringJoiner(", ", "{", "}");
        // a tooltip's tree is one element's
        for(JsonValue field = value.child; field != null; field = field.next) out.add(str(field.name) + ": " + json(field));
        return out.toString();
    }

    static String packed(Play c) throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        JsonValue steps = new JsonReader().parse(VectorsArcDialogs.play(c));
        for(JsonValue step = steps.child; step != null; step = step.next){
            StringJoiner line = new StringJoiner(", ", "[", "]");
            int i = 0;
            for(JsonValue x = step.child; x != null; x = x.next) line.add(i++ != 2 ? str(x.asString()) : pack(x));
            out.add(line.toString());
        }
        return out.toString();
    }

    static String json() throws Exception{
        r = new java.util.Random(97);
        names.clear();
        Core.app = new MockApplication(){
            @Override public void post(Runnable run){ posted.add(run); }
            @Override public boolean openURI(String uri){ tell("opens " + uri); return true; }
            @Override public void setClipboardText(String text){ tell("copies " + text); }
        };
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return width; }
            @Override public int getHeight(){ return height; }
            @Override public int getBackBufferWidth(){ return width; }
            @Override public int getBackBufferHeight(){ return height; }
            @Override public void setSystemCursor(Cursor.SystemCursor cursor){ tell("cursor " + cursor); }
        };
        Core.input = new MockInput(){
            @Override public boolean keyDown(KeyCode key){ return held; }
            @Override public int mouseX(){ return mouseX; }
            @Override public int mouseY(){ return mouseY; }
            @Override public void getTextInput(TextInput input){
                wanted = input;
                tell("asks " + str(input.text) + " " + input.multiline + " " + input.maxLength);
            }
        };
        Core.gl = Core.gl20 = new MockGL20();
        Core.batch = new Moving();
        Core.camera = new Camera();
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.setProperties(ObjectMap.of((Object[])BUNDLE));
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
        // as VectorsArcDialogs has them
        for(char ch : "0123456789def".toCharArray()) Fonts.def.getData().setGlyph(ch, Fonts.def.getData().getGlyph('a'));
        Tex.load();
        Icon.load();
        Styles.load();
        for(Class<?> from : new Class<?>[]{Fonts.class, Tex.class, Icon.class, Styles.class})
            for(Field f : from.getFields()) if(!(f.get(null) instanceof ObjectMap)) names.put(f.get(null), from.getSimpleName() + "." + f.getName());
        loader = Vars.content;
        for(Liquid liquid : loader.liquids()) Fonts.registerIcon(liquid.name, liquid.name, 0xf000 + liquid.id, atlas.find("liquid-" + liquid.name));
        Field unlocked = UnlockableContent.class.getDeclaredField("unlocked");
        unlocked.setAccessible(true);
        each(u -> {
            u.uiIcon = u.fullIcon = atlas.find(u.getContentType().name() + "-" + u.name);
            u.localizedName = u.name;
            u.description = u.details = u.credit = null;
            try{
                unlocked.setBoolean(u, u.id % 38 == 7);
            }catch(IllegalAccessException e){
                throw new RuntimeException(e);
            }
            u.alwaysUnlocked = false;
        });
        Few some = bare(Few.class);
        for(Field f : ContentLoader.class.getDeclaredFields()) if(!Modifier.isStatic(f.getModifiers())){
            f.setAccessible(true);
            f.set(some, f.get(loader));
        }
        Vars.content = some;
        ui = bare(FakeUI.class);
        Vars.platform = new Platform(){
            @Override public void showFileChooser(FileChooserParams params){
                tell("chooser " + params.open + " " + params.title + " " + params.fileName + " " + String.join(",", params.extensions));
                asked = params;
            }
        };
        Sounds.uiBack = new arc.audio.Sound(){
            @Override public int play(){ tell("uiBack"); return -1; }
        };
        Log.logger = (level, text) -> tell(level + " " + text.split("\n")[0]);
        CanvasBlock canvas = (CanvasBlock)Blocks.canvas, largeCanvas = (CanvasBlock)Blocks.largeCanvas;
        for(CanvasBlock block : new CanvasBlock[]{canvas, largeCanvas}){
            int n = block.canvasSize;
            String[] images = images(block.name + "-");
            int[][] sizes = {{n * 2 + 7, n + 3}, {n - 2, n + 9}, {5, 8}, {n, n}, {n, 3}};
            for(int i = 0; i < sizes.length; i++) files.put(images[i], png(sizes[i][0], sizes[i][1], block.palette));
        }
        files.put("bad", "not a picture".getBytes(StandardCharsets.UTF_8));

        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}"), out = new StringJoiner(",\n", "{\n", "\n}\n");
        cases.add("\"info\": " + packed(info()));
        cases.add("\"database\": " + packed(database()));
        Vars.renderer = renderer();
        cases.add("\"effects\": " + packed(effects()));
        out.add("\"sizes\": " + sizes());
        Vars.renderer = null;
        cases.add("\"canvas\": " + packed(canvas(canvas, "canvas-", false, SMALL)));
        cases.add("\"large\": " + packed(canvas(largeCanvas, "large-canvas-", false, LARGE)));
        cases.add("\"mobile\": " + packed(canvas(canvas, "canvas-", true, MOBILE)));
        atlas.absent.add("oil");
        cases.add("\"blocks\": " + packed(blocks()));
        Vars.renderer = null;
        out.add("\"cases\": " + cases);
        out.add("\"texts\": [" + Arrays.stream(TEXTS).map(VectorsUiStyles::str).collect(java.util.stream.Collectors.joining(", ")) + "]");
        out.add("\"elements\": [\n" + String.join(",\n", elements.keySet()) + "\n]");
        StringJoiner hexes = new StringJoiner(",\n", "{\n", "\n}"), bundle = new StringJoiner(", ", "{", "}");
        files.forEach((name, bytes) -> hexes.add(str(name) + ": " + str(hex(bytes))));
        for(int i = 0; i < BUNDLE.length; i += 2) bundle.add(str(BUNDLE[i]) + ": " + str(BUNDLE[i + 1]));
        out.add("\"files\": " + hexes).add("\"bundle\": " + bundle);
        out.add("\"small\": " + str(small)).add("\"large\": " + str(large)).add("\"regions\": " + atlas.made);
        return out.toString();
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
                Application app = Core.app;
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-logic-dialogs").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null){
                        @Override public boolean active(){ return online[0]; }
                    };
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();
                    java.nio.file.Files.write(dir.resolve("logicdialogs.json"), json().getBytes(StandardCharsets.UTF_8));
                }catch(Throwable e){
                    error[0] = e;
                }finally{
                    Core.app = app;
                }
                done[0] = true;
            }
        }, e -> error[0] = e);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new RuntimeException(error[0]);
    }
}
