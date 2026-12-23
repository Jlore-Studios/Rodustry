// Rodustry: original file (GPL-3.0).
// The game lane's vectors for the research dialog. The cases show small trees of the recorder's, played step by step as
// VectorsGameScreens' are; "trees" has where each node of the game's own two is laid out. Written to
// RODUSTRY_OUT/vectors/research-dialog.json for tests/core/ui/dialogs/ResearchDialog.spec.luau.
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsEditorDialogs.java tools/extract/VectorsGameResearch.java
package rodustry;

import arc.*;
import arc.audio.*;
import arc.func.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.content.TechTree.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.Objectives.*;
import mindustry.gen.*;
import mindustry.graphics.g3d.*;
import mindustry.type.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import org.junit.jupiter.api.*;

import java.util.StringJoiner;

import static rodustry.VectorsEditorDialogs.*;
import static rodustry.VectorsUiScreens.*;

public class VectorsGameResearch{
    static final ObjectMap<String, String> BUNDLE = ObjectMap.of(
        "techtree.select", "abc", "techtree.a", "cab b", "techtree.b", "bca", "back", "bac", "database", "ab ba", "globalitems", "aa bb", "complete", "abba", "completed", "caba", "locked", "bb",
        "research", "acb", "research.progress", "a {0} b", "requirement.research", "b {0}", "requirement.produce", "c {0}");

    static class SomeNet extends mindustry.net.Net{
        static boolean on;
        SomeNet(){ super(null); }
        @Override public boolean server(){ return false; }
        @Override public boolean client(){ return on; }
        @Override public boolean active(){ return on; }
    }

    /** The planets' dialog, which is open or not. */
    static class SomePlanets extends PlanetDialog{
        static boolean open;
        @Override public boolean isShown(){ return open; }
    }

    static class SomeDatabase extends DatabaseDialog{
        @Override public Dialog show(){
            told.append("database ");
            return this;
        }
    }

    static class SomeContent extends ContentInfoDialog{
        @Override public void show(UnlockableContent content){ told.append("shows ").append(content.name).append(' '); }
    }

    /** What PlanetDialog's setup asks for first: it isn't public, and can't be another's. */
    static class SomeMinimap extends MinimapFragment{
        @Override public void hide(){ throw new IllegalStateException("setup"); }
    }

    static int mouseX, mouseY, height = 600;
    static boolean desktop;

    static UnlockableContent[] contents;

    static ItemStack[] needs(Object... items){
        return ItemStack.with(items);
    }

    /** The case's trees: two that a player can choose, one that's hidden till it's unlocked, and one of a single node. */
    static void trees(){
        contents = new UnlockableContent[]{Blocks.coreShard, Blocks.conveyor, Blocks.junction, Blocks.router, Blocks.mechanicalDrill, Blocks.duo, Blocks.hail, Items.scrap, Blocks.wave, UnitTypes.dagger, Blocks.coreBastion, Blocks.breach, Blocks.duct,
            Blocks.coreFoundation, Blocks.vault, Blocks.coreAcropolis};
        TechTree.roots = new Seq<>();
        for(int i = 0; i < contents.length; i++){
            contents[i].techNodes.clear();
            contents[i].localizedName = "abc cab ".repeat(i % 3 + 1) + (char)('a' + i % 3);
            contents[i].uiIcon = Core.atlas.find(contents[i].name);
            contents[i].description = i % 4 == 1 ? "abc bca cab ".repeat(8) : i % 4 == 2 ? "cab" : null;
        }
        Blocks.hail.inlineDescription = false;
        // a wide icon is fitted into its node
        contents[5].uiIcon = new TextureRegion(contents[5].uiIcon, 0, 0, 12, 5);
        contents[4].description = "a".repeat(20);
        contents[1].description = "b".repeat(21);
        TechNode a = TechTree.nodeRoot("a", contents[0], () -> {
            TechTree.node(contents[1], needs(Items.copper, 96, Items.lead, 5), () -> {
                TechTree.node(contents[2], needs(Items.copper, 12000), () -> {});
                TechTree.node(contents[3], needs(Items.titanium, 3), () -> TechTree.node(contents[4], needs(), () -> {}));
            });
            TechTree.node(contents[5], needs(Items.sand, 900, Items.lead, 3, Items.metaglass, 1234567), () -> {
                TechTree.node(contents[6], needs(Items.sand, 1), () -> {});
            });
            TechTree.node(contents[7], needs(Items.copper, 1), Seq.with(new Produce(contents[7]), new Research(contents[1])), () -> {
                TechTree.node(contents[8], needs(), () -> {});
            });
            TechTree.node(contents[9], needs(Items.titanium, 5), Seq.with(new Research(contents[2]), new Research(contents[0])), () -> {});
            TechTree.node(contents[14], needs(Items.thorium, 5), () -> {});
        });
        TechNode b = TechTree.nodeRoot("b", contents[10], true, () -> {
            TechTree.node(contents[11], needs(Items.beryllium, 7), () -> {});
            TechTree.node(contents[12], needs(Items.beryllium, 8), () -> {});
        });
        TechNode c = TechTree.nodeRoot("c abc", contents[13], () -> TechTree.node(contents[15], needs(Items.beryllium, 1), () -> {}));
        TechNode d = TechTree.nodeRoot("d", contents[15], () -> {});
        c.planet = Planets.erekir;
        c.icon = Icon.ok;
        Planets.serpulo.techTree = a;
        Planets.erekir.techTree = b;
    }

    static void press(Element e, InputEvent.InputEventType type, int pointer){
        InputEvent event = new InputEvent();
        event.type = type;
        event.pointer = pointer;
        e.fire(event);
    }

    static ImageButton node(ResearchDialog d, float content){
        for(Element e : d.view.getChildren()) if(e.userObject == null ? false : ((TechNode)e.userObject).content == contents[(int)content]) return (ImageButton)e;
        throw new IllegalArgumentException("node " + content);
    }

    /** Its nodes in the tree's order, for a set of nodes has none. */
    static void ordered(ResearchDialog d){
        d.nodes = new OrderedSet<>();
        TechNode root = d.lastNode;
        d.lastNode = null;
        d.switchTree(root);
    }

    static final int[] SECTORS = {0, 1, 5, 6, 7};

    static void sector(Planet planet, int id, boolean saved, Object... items){
        Sector s = planet.sectors.get(id);
        s.save = saved ? unmade(Saves.SaveSlot.class) : null;
        s.info = new SectorInfo();
        s.info.waves = false;
        s.info.hasCore = true;
        s.info.attack = id == 5;
        s.info.storageCapacity = 5000;
        for(int i = 0; i < items.length; i += 2) s.info.items.set((Item)items[i], (Integer)items[i + 1]);
    }

    static Case research(Object... steps){
        Case c = dialog();
        ResearchDialog[] d = {null};
        c.build = root -> {
            Core.settings.clear();
            mouseX = mouseY = -100;
            height = 600;
            Vars.state = new GameState();
            for(Seq<Content> all : Vars.content.getContentMap()) for(Content content : all) if(content instanceof UnlockableContent u){
                boolean on = u == Items.copper || u == Items.lead || u == Items.sand || u == Items.titanium || u == Blocks.coreShard;
                u.alwaysUnlocked = false;
                if(u.unlocked() != on) if(on) u.quietUnlock(); else u.clearUnlock();
            }
            trees();
            sector(Planets.serpulo, 0, true, Items.copper, 4096, Items.lead, 2, Items.sand, -7, Items.titanium, 3);
            sector(Planets.serpulo, 1, true, Items.copper, 2048, Items.sand, 100, Items.titanium, 3, Items.thorium, -7);
            sector(Planets.serpulo, 5, true, Items.copper, 999);
            sector(Planets.serpulo, 6, false, Items.copper, 999);
            sector(Planets.serpulo, 7, true, Items.lead, 10);
            sector(Planets.erekir, 0, true, Items.beryllium, 7);
            d[0] = new ResearchDialog();
            // what it does as it's hidden is the planets' dialog's setup, which says so here
            Seq<EventListener> listeners = d[0].getListeners();
            for(int i = listeners.size - 1; ; i--) if(listeners.get(i) instanceof VisibilityListener v){
                try{
                    v.hidden();
                    throw new AssertionError("not the planets' setup");
                }catch(IllegalStateException e){
                    if(!e.getMessage().equals("setup")) throw e;
                }
                listeners.set(i, new VisibilityListener(){
                    @Override public boolean hidden(){
                        told.append("setup ");
                        return false;
                    }
                });
                break;
            }
            ordered(d[0]);
        };
        c.ops.put("show", v -> d[0].show());
        c.ops.put("open", v -> {
            SomePlanets.open = v >= 0;
            Vars.ui.planet.state.planet = v == 1 ? Planets.erekir : v == 2 ? Planets.sun : Planets.serpulo;
        });
        c.ops.put("campaign", v -> Vars.state.rules.sector = v < 0 ? null : (v >= 100 ? Planets.erekir : Planets.serpulo).sectors.get((int)v % 100));
        // the button that asks for another tree
        c.ops.put("choose", v -> ((Button)d[0].titleTable.getChildren().first()).fireClick());
        // the first button of what's to know, which shows all there is of the content
        c.ops.put("info", v -> {
            Seq<Button> found = new Seq<>();
            d[0].view.infoTable.forEach(e -> { if(e instanceof Button button) found.add(button); });
            found.first().fireClick();
        });
        c.ops.put("pick", v -> node(d[0], v).fireClick());
        c.ops.put("over", v -> press(node(d[0], v), InputEvent.InputEventType.enter, -1));
        c.ops.put("out", v -> press(node(d[0], v), InputEvent.InputEventType.exit, -1));
        // the pointer leaves the table of what's to know
        c.ops.put("exit", v -> press(d[0].view.infoTable, InputEvent.InputEventType.exit, (int)v));
        // over nothing, the table, a corner of the tree, or a node
        c.ops.put("mouse", v -> {
            Element e = v == 1 ? d[0].view.infoTable : v >= 10 ? node(d[0], v - 10) : null;
            Vec2 at = v == 0 ? new Vec2(-100, -100) : v == 2 ? new Vec2(30, 300) : e.localToStageCoordinates(new Vec2(e.getWidth() / 2f, e.getHeight() / 2f));
            mouseX = (int)at.x;
            mouseY = (int)at.y;
        });
        c.ops.put("hit", v -> {
            // what the pointer is on: the tree, a node of it, or anything else
            Element e = Core.scene.hit(mouseX, mouseY, true);
            while(e != null && e != d[0].view && !(e.userObject instanceof TechNode)) e = e.parent;
            told.append(e == null ? "none" : e == d[0].view ? "tree" : ((TechNode)e.userObject).content.name).append(' ');
        });
        c.ops.put("slide", v -> { mouseX += (int)v; mouseY += (int)v / 2; });
        c.ops.put("down", v -> Core.scene.touchDown(mouseX, mouseY, (int)v, KeyCode.mouseLeft));
        c.ops.put("drag", v -> Core.scene.touchDragged(mouseX, mouseY, (int)v));
        c.ops.put("up", v -> Core.scene.touchUp(mouseX, mouseY, (int)v, KeyCode.mouseLeft));
        c.ops.put("poke", v -> press(d[0].view, InputEvent.InputEventType.touchDown, (int)v));
        c.ops.put("scroll", v -> {
            press(d[0].view, InputEvent.InputEventType.mouseMoved, -1);
            told.append(Core.scene.getScrollFocus() == d[0].view).append(' ').append(Core.scene.scrolled(0f, v)).append(' ');
        });
        c.ops.put("view", v -> told.append(VectorsUiStyles.bits(d[0].view.panX, d[0].view.panY, d[0].view.lastZoom, d[0].view.scaleX, d[0].bounds.x, d[0].bounds.y, d[0].bounds.width, d[0].bounds.height)).append(' ').append(d[0].view.moved).append(' '));
        c.ops.put("mobile", v -> { Vars.mobile = v > 0; d[0].view.rebuildAll(); });
        c.ops.put("desktop", v -> desktop = v > 0);
        c.ops.put("client", v -> { SomeNet.on = v > 0; d[0].view.rebuildAll(); });
        c.ops.put("researched", v -> Vars.state.rules.researched.add(contents[(int)v]));
        c.ops.put("unlock", v -> contents[(int)v].unlock());
        // bought with its parents still locked, which it unlocks too
        c.ops.put("buy", v -> arc.util.Reflect.invoke(d[0].view, "unlock", new Object[]{node(d[0], v).userObject}, TechNode.class));
        c.ops.put("reset", v -> Events.fire(new ResetEvent()));
        c.ops.put("debug", v -> ResearchDialog.debugShowRequirements = v > 0);
        c.ops.put("key", v -> told.append(Core.scene.keyDown(v > 0 ? KeyCode.j : KeyCode.k)).append(' '));
        c.ops.put("tall", v -> { height = (int)v; Core.scene.resize(width, height); });
        c.ops.put("root", v -> told.append(d[0].getPrefRoot() == null ? "none" : d[0].getPrefRoot().name).append(' ').append(d[0].lastNode.name).append(' ').append(Vars.state.getState()).append(' '));
        c.ops.put("playing", v -> Vars.state.set(GameState.State.playing));
        // a sector's copper while no one looks
        c.ops.put("copper", v -> Planets.serpulo.sectors.get(0).info.items.add(Items.copper, (int)v));
        c.ops.put("tell", v -> {
            // two sectors that have as much are taken from in no order
            for(Item item : Vars.content.items()){
                IntSeq has = new IntSeq();
                for(int id : SECTORS) has.add(Planets.serpulo.sectors.get(id).info.items.get(item));
                has.add(Planets.erekir.sectors.get(0).info.items.get(item));
                has.sort();
                if(has.first() != 0 || has.peek() != 0) told.append(item.name).append(' ').append(has).append(' ').append(d[0].items.get(item)).append(' ');
            }
            told.append(d[0].items.total).append(' ');
            for(int i = 0; i < contents.length; i++){
                told.append(contents[i].unlocked() ? '1' : '0');
                for(ItemStack stack : contents[i].techNode.finishedRequirements){
                    told.append(' ').append(stack.amount).append(' ').append(Core.settings.getInt("req-" + contents[i].name + "-" + stack.item.name)).append(' ');
                }
            }
            told.append(' ');
        });
        c.after = () -> {
            SomeNet.on = Vars.mobile = desktop = SomePlanets.open = ResearchDialog.debugShowRequirements = false;
            for(Planet planet : new Planet[]{Planets.serpulo, Planets.erekir}) for(int id : SECTORS) planet.sectors.get(id).save = null;
        };
        c.steps = steps;
        return c;
    }

    /** Where each node of a tree is, with all of it locked but what always is unlocked, or all of it unlocked. */
    static void layout(StringJoiner out, ResearchDialog d, TechNode root, boolean unlocked){
        root.each(node -> node.content.alwaysUnlocked = unlocked || node == root || node.parent == root);
        d.rebuildTree(root);
        StringJoiner at = new StringJoiner(" "), seen = new StringJoiner(" ");
        for(var n : d.nodes){
            at.add(VectorsUiStyles.bits(n.x, n.y));
            seen.add((n.visible ? "1" : "0") + (n.selectable ? "1" : "0"));
        }
        out.add("{\"nodes\": " + d.nodes.size + ", \"at\": " + VectorsUiStyles.str(at.toString()) + ", \"seen\": " + VectorsUiStyles.str(seen.toString()) + ", \"bounds\": " + VectorsUiStyles.str(VectorsUiStyles.bits(d.bounds.x, d.bounds.y, d.bounds.width, d.bounds.height)) + "}");
    }

    @Test
    public void write() throws Exception{
        record("research-dialog", BUNDLE, VectorsGameResearch::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        host();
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
            @Override public int mouseX(int pointer){ return mouseX + pointer * 0; }
            @Override public int mouseY(int pointer){ return mouseY; }
        };
        Application headless = Core.app;
        Core.app = new Application(){
            @Override public Seq<ApplicationListener> getListeners(){ return headless.getListeners(); }
            @Override public ApplicationType getType(){ return desktop ? ApplicationType.desktop : ApplicationType.headless; }
            @Override public String getClipboardText(){ return null; }
            @Override public void setClipboardText(String text){}
            @Override public void post(Runnable runnable){ headless.post(runnable); }
            @Override public void exit(){}
        };
        Vars.net = new SomeNet();
        Vars.ui = unmade(UI.class);
        Vars.ui.planet = unmade(SomePlanets.class);
        Vars.ui.planet.state = new PlanetParams();
        Vars.ui.minimapfrag = unmade(SomeMinimap.class);
        Vars.ui.database = unmade(SomeDatabase.class);
        Vars.ui.content = unmade(SomeContent.class);
        Sounds.uiUnlock = new Sound(){
            @Override public int play(){
                told.append("sound ");
                return 0;
            }
        };
        Events.on(ResearchEvent.class, e -> told.append("research ").append(e.content.name).append(' '));
        Events.on(UnlockEvent.class, e -> told.append("unlock ").append(e.content.name).append(' '));
        TechNode[] real = {Planets.serpulo.techTree, Planets.erekir.techTree};

        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        // on a client nothing can be bought, and what's unlocked comes from the server
        cases.add("\"client\": " + play(research("client", 1, "show", 0, "unlock", 11, "unlock", 12, "act", 0.1, "act", 0.5, "draw", 0, "over", 0, "act", 0.1, "mouse", 0, "out", 0, "act", 0.1, "researched", 0, "researched", 1, "unlock", 0, "unlock", 13, "act", 0.1, "draw", 0,
            "over", 0, "act", 0.1, "over", 1, "act", 0.1, "over", 2, "act", 0.1, "over", 5, "act", 0.1, "debug", 1, "over", 7, "act", 0.1, "over", 0, "act", 0.1, "debug", 0, "pick", 2, "act", 0.1, "tell", 0, "mobile", 1, "pick", 2, "act", 0.1, "mobile", 0, "over", 1, "view", 0, "researched", 7, "unlock", 7, "act", 0.1, "view", 0, "over", 1, "buy", 4, "act", 0.1, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1)));
        cases.add("\"spend\": " + play(research("campaign", 7, "show", 0, "act", 0.5, "draw", 0, "tell", 0, "view", 0, "root", 0,
            // what can be bought, what's half paid for, and what has things to be done first
            "over", 1, "act", 0.1, "draw", 0, "pick", 1, "tell", 0, "act", 0.1, "act", 0.5, "act", 0.5, "draw", 0, "over", 1, "act", 0.1, "over", 1, "over", 2, "act", 0.1, "pick", 2, "tell", 0, "act", 0.1, "act", 0.5, "act", 0.5, "pick", 2, "act", 0.1, "over", 3, "act", 0.1, "pick", 3, "tell", 0, "act", 0.1, "over", 4, "act", 0.1, "pick", 4, "tell", 0, "act", 0.1,
            "over", 5, "act", 0.1, "pick", 5, "tell", 0, "act", 0.1, "act", 1, "pick", 5, "tell", 0, "act", 0.1, "over", 7, "act", 0.1, "pick", 7, "tell", 0, "over", 9, "act", 0.1, "over", 14, "act", 0.1, "pick", 14, "act", 0.1, "tell", 0, "debug", 1, "over", 1, "act", 0.1, "over", 5, "act", 0.1, "debug", 0,
            "unlock", 5, "unlock", 7, "reset", 0, "act", 0.1, "act", 0.5, "act", 0.1, "show", 0, "act", 0.5, "draw", 0, "over", 6, "act", 0.1, "over", 8, "act", 0.1, "pick", 6, "tell", 0, "act", 0.1, "over", 6, "act", 0.1, "over", 7, "act", 0.1, "key", 0, "key", 1, "act", 0.1, "act", 0.5, "act", 0.1, "act", 0.1, "copper", 100, "show", 0, "act", 0.1, "tell", 0, "over", 7, "act", 0.1)));
        // where the pointer goes: off the node, onto what's to know and off that
        cases.add("\"pointer\": " + play(research("campaign", 7, "show", 0, "text", 0, "act", 0.5, "act", 0.1, "over", 1, "act", 0.1, "info", 0, "draw", 0, "mouse", 11, "out", 1, "act", 0.1, "mouse", 1, "out", 1, "act", 0.1, "exit", 0, "act", 0.1, "mouse", 0, "exit", -1, "act", 0.1, "mouse", 11, "exit", 0, "act", 0.1, "mouse", 0, "exit", 0, "act", 0.1, "over", 1, "desktop", 1, "act", 0.1, "exit", -1, "act", 0.1, "desktop", 0,
            "over", 1, "act", 0.1, "mouse", 2, "out", 5, "act", 0.1, "out", 1, "act", 0.1, "over", 2, "act", 0.1, "over", 1, "act", 0.1,
            // drag the tree, by its ground and by a node, which isn't a click; then a click, and a zoom with two fingers
            "mouse", 2, "hit", 0, "down", 0, "slide", 5, "drag", 0, "view", 0, "slide", 60, "drag", 0, "view", 0, "act", 0.1, "draw", 0, "slide", -100, "drag", 0, "view", 0, "up", 0, "view", 0, "act", 0.1, "scroll", 1, "view", 0, "act", 0.1, "draw", 0, "scroll", 3, "scroll", 100, "view", 0, "scroll", -2, "view", 0, "scroll", -100, "scroll", 2, "view", 0, "act", 0.1,
            "mouse", 11, "hit", 0, "down", 0, "slide", 40, "drag", 0, "view", 0, "slide", -40, "drag", 0, "up", 0, "view", 0, "tell", 0, "act", 0.1, "mouse", 11, "hit", 0, "down", 0, "up", 0, "tell", 0, "act", 0.1,
            "mouse", 2, "down", 0, "slide", 100, "down", 1, "slide", 60, "drag", 1, "view", 0, "slide", -120, "drag", 1, "view", 0, "up", 1, "view", 0, "up", 0, "view", 0, "act", 0.1, "down", 0, "slide", 100, "down", 1, "slide", 100, "drag", 1, "view", 0, "up", 1, "up", 0, "view", 0,
            // as far as it goes each way
            "mouse", 2, "down", 0, "slide", 20000, "drag", 0, "view", 0, "slide", -40000, "drag", 0, "view", 0, "slide", 200, "drag", 0, "up", 0, "act", 0.1, "draw", 0, "tall", 901, "act", 0.1, "draw", 0, "act", 0.1, "text", 0, "act", 0.5, "back", 0, "act", 0.5, "act", 0.1)));
        // a phone's: a tap shows what's to know, which has the button that buys
        cases.add("\"mobile\": " + play(research("mobile", 1, "campaign", 0, "show", 0, "text", 0, "act", 0.5, "act", 0.1, "mouse", 2, "down", 0, "slide", 100, "down", 1, "slide", -40, "drag", 1, "view", 0, "act", 0.1, "draw", 0, "slide", 40, "drag", 1, "up", 1, "up", 0, "view", 0, "act", 0.1, "pick", 1, "act", 0.1, "draw", 0, "over", 5, "out", 1, "act", 0.1, "mouse", 2, "hit", 0, "poke", -1, "act", 0.1, "down", 0, "up", 0, "act", 0.1, "pick", 1, "act", 0.1, "mouse", 11, "down", 0, "up", 0, "act", 0.1,
            "pick", 14, "act", 0.05, "view", 0, "act", 0.05, "act", 0.1, "view", 0, "text", 0, "act", 0.1, "pick", 2, "act", 0.1, "pick", 1, "act", 0.1, "text", 0, "tell", 0, "act", 0.1, "act", 1, "pick", 1, "act", 0.1, "size", 500, "act", 0.1, "act", 0.1, "draw", 0, "pick", 5, "act", 0.03, "view", 0, "act", 0.04, "view", 0, "act", 0.1, "view", 0, "text", 0, "tell", 0, "act", 0.1, "unlock", 10, "act", 0.1, "size", 500, "act", 0.1, "act", 0.1, "size", 800, "act", 0.1)));
        // which tree is shown, and which can be chosen
        cases.add("\"trees\": " + play(research("size", 500, "show", 0, "act", 0.5, "root", 0, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "size", 800, "show", 0, "act", 0.1, "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "size", 500, "show", 0, "act", 0.1, "draw", 0, "size", 800, "act", 0.5, "mouse", 2, "down", 0, "slide", 60, "drag", 0, "up", 0, "scroll", 2, "over", 1, "act", 0.1, "view", 0, "choose", 0, "act", 0.5, "draw", 0, "text", 3, "act", 0.1, "root", 0, "text", 4, "view", 0, "act", 0.1, "root", 0, "tell", 0, "draw", 0, "act", 0.5, "act", 0.1, "act", 0.1, "root", 0, "over", 15, "act", 0.1, "tell", 0, "pick", 15, "tell", 0, "act", 0.1, "choose", 0, "act", 0.5, "text", 5, "act", 0.1, "act", 0.5, "act", 0.1, "root", 0, "tell", 0, "draw", 0,
            "back", 0, "act", 0.5, "act", 0.1, "act", 0.1, "open", 1, "root", 0, "show", 0, "act", 0.5, "root", 0, "tell", 0, "draw", 0, "choose", 0, "act", 0.5, "back", 0, "act", 0.5, "act", 0.1, "open", 2, "root", 0, "back", 0, "act", 0.5, "act", 0.1, "show", 0, "act", 0.5, "root", 0, "back", 0, "act", 0.5, "act", 0.1, "open", 0, "campaign", 100, "root", 0, "show", 0, "act", 0.5, "root", 0, "back", 0, "act", 0.5, "act", 0.1,
            "open", -1, "root", 0, "show", 0, "act", 0.5, "root", 0, "campaign", -1, "root", 0, "unlock", 10, "act", 0.1, "choose", 0, "act", 0.5, "text", 3, "act", 0.5, "act", 0.1, "root", 0, "campaign", 7, "pick", 5, "tell", 0, "pick", 3, "tell", 0, "campaign", -1, "act", 0.1, "text", 2, "act", 0.1, "act", 0.5, "act", 0.1, "act", 0.1, "playing", 0, "root", 0, "show", 0, "root", 0, "act", 0.1, "back", 0, "act", 0.5, "root", 0)));
        out.add("\"cases\": " + cases);

        StringJoiner trees = new StringJoiner(",\n", "[\n", "\n]");
        Vars.state = new GameState();
        for(Seq<Content> all : Vars.content.getContentMap()) for(Content content : all) if(content instanceof UnlockableContent u){
            u.alwaysUnlocked = false;
            u.clearUnlock();
            u.uiIcon = Core.atlas.find("error");
        }
        ResearchDialog d = new ResearchDialog();
        ordered(d);
        for(TechNode root : real) for(boolean unlocked : new boolean[]{false, true}) layout(trees, d, root, unlocked);
        out.add("\"trees\": " + trees);
        StringJoiner bundle = new StringJoiner(", ", "{", "}");
        for(String key : BUNDLE.keys().toSeq().sort()) bundle.add(VectorsUiStyles.str(key) + ": " + VectorsUiStyles.str(BUNDLE.get(key)));
        out.add("\"bundle\": " + bundle);
    }
}
