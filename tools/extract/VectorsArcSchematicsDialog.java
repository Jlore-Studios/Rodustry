// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for SchematicsDialog, its SchematicImage and its SchematicInfoDialog, as VectorsArcDialogs' are,
// whose header has the format. Written to RODUSTRY_OUT/vectors/schematicsdialog.json for tests/core/ui/dialogs/:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsArcDialogs.java tools/extract/VectorsArcMapDialogs.java tools/extract/VectorsArcSaveDialogs.java \
//     tools/extract/VectorsArcSchematicsDialog.java
//
// Besides VectorsArcSaveDialogs' steps: at, which of the like the next steps mean, from 0 or, below it, from the last, and
// tap, a click on the ImageButton with the icon of that name.
package rodustry;

import arc.*;
import arc.files.*;
import arc.graphics.*;
import arc.input.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.ctype.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.game.Schematic.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.mod.Mods.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import mindustry.world.*;
import mindustry.world.blocks.storage.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.util.*;

import static rodustry.VectorsArcDialogs.*;
import static rodustry.VectorsArcMapDialogs.*;
import static rodustry.VectorsArcSaveDialogs.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsArcSchematicsDialog{
    static final String[] TEXTS = {"back", "bac", "schematic", "abc", "schematic.info", "a {0} b {1} c {2}", "schematic.tagged", "a {0} b", "mod.item.remove", "abc {0}"};

    static CoreBlock.CoreBuild core;
    static boolean chat;
    static int mouseX, mouseY, at;

    static class Cored extends Player{
        @Override public CoreBlock.CoreBuild core(){ return core; }
    }

    static class ToldInput extends DesktopInput{
        @Override public void useSchematic(Schematic schem, boolean checkHidden){
            told.append("uses ").append(schem.name()).append(' ').append(checkHidden).append(' ');
        }
    }

    /** A schematic's picture, of a size of its own. */
    static class Picture extends Texture{
        boolean gone;
        Picture(int width, int height){
            this.width = width;
            this.height = height;
        }
        @Override public boolean isDisposed(){ return gone; }
    }

    static class ToldSchematics extends Schematics{
        final ObjectMap<Schematic, Picture> pictures = new ObjectMap<>();

        @Override public boolean hasPreview(Schematic s){ return pictures.containsKey(s); }
        @Override public Texture getPreview(Schematic s){
            told.append("previews ").append(s.name()).append(' ');
            if(!pictures.containsKey(s)) pictures.put(s, new Picture(s.width * 10, s.height * 10));
            return pictures.get(s);
        }
    }

    static ToldSchematics schematics;

    static Schematic schematic(String name, int width, int height, String labels, Object... blocks){
        Seq<Stile> tiles = new Seq<>();
        for(int i = 0; i < blocks.length; i++) tiles.add(new Stile((Block)blocks[i], i, i / 2, null, (byte)(i % 4)));
        Schematic s = new Schematic(tiles, StringMap.of("name", name), width, height);
        if(!labels.isEmpty()) s.labels.addAll(labels.split(","));
        return s;
    }

    static Schematic tagged(Schematic s, String tag, String value){
        s.tags.put(tag, value);
        return s;
    }

    /** Which of these the next step means. */
    static <T> T chosen(Seq<T> of){
        return of.get(at < 0 ? of.size + at : at);
    }

    static ImageButton icon(String name){
        Seq<ImageButton> all = new Seq<>();
        for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i] instanceof ImageButton b && b.getStyle().imageUp == Icon.icons.get(name)) all.add(b);
        return chosen(all);
    }

    static Label label(String text){
        for(int i = VectorsUiScreens.count - 1; i >= 0; i--) if(order[i] instanceof Label l && l.getText().toString().equals(text)) return l;
        throw new IllegalArgumentException(text);
    }

    static Button picture(){
        Seq<Button> all = new Seq<>();
        for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i].getClass() == Button.class) all.add((Button)order[i]);
        return chosen(all);
    }

    static void point(Element e){
        Vec2 v = e.localToStageCoordinates(new Vec2(e.getWidth() / 2f, e.getHeight() / 2f));
        mouseX = (int)v.x;
        mouseY = (int)v.y;
    }

    static void tell(Schematic s){
        StringJoiner tags = new StringJoiner(",");
        for(String key : s.tags.keys().toSeq().sort()) if(!key.equals("contentMap")) tags.add(key + "=" + s.tags.get(key));
        told.append(s.name()).append(' ').append(s.labels).append(' ').append(tags).append(' ').append(s.tiles.size).append(' ').append(s.file == null ? "-" : s.file.name()).append(' ');
    }

    static Play schematics() throws Exception{
        Play c = newGame();
        // a folder no other class uses, since several run at once
        Fi root = new Fi("/tmp/abcSchematics/schematics");
        if(root.parent().exists()) throw new IllegalStateException(root.parent() + " exists");
        folder = root.parent();
        Fi from = root.parent().child("from");
        Schematics.write(schematic("cab bca", 2, 2, "Abc,bca", Blocks.conveyor), from.child("a.msch"));
        Schematics.write(schematic("aaa", 1, 1, "", Blocks.router), from.child("b.msch"));
        Schematics.write(tagged(schematic("ccc", 1, 1, "aaa", Blocks.router), "steamid", "7"), from.child("c.msch"));
        from.child("d.msch").writeString("abc");
        Fi[][] files = {{from.child("a.msch")}, {from.child("b.msch"), from.child("d.msch"), from.child("c.msch")}, {from.child("d.msch")}, {root.parent().child("out.msch")}};
        String copied = new Schematics().writeBase64(tagged(schematic("bbb", 3, 1, "cab,bbb", Blocks.conveyor, Blocks.junction), "steamid", "8"));
        CoreBlock.CoreBuild[] cores = {((CoreBlock)Blocks.coreShard).new CoreBuild(), ((CoreBlock)Blocks.coreShard).new CoreBuild()};
        cores[0].items = new ItemModule();
        cores[1].items = new ItemModule();
        cores[0].items.set(Items.copper, 30);
        for(Item item : Vars.content.items()) cores[1].items.set(item, 4000);
        Texture[] page = {null};
        c.build = () -> {
            game();
            // a field keeps only what its font has
            for(char ch : "ABC-[".toCharArray()) Fonts.def.getData().setGlyph(ch, Fonts.def.getData().getGlyph('b'));
            core = null;
            chat = false;
            mouseX = mouseY = at = 0;
            page[0] = Core.atlas.find("a").texture;
            Core.assets = new arc.assets.AssetManager(){
                @SuppressWarnings("unchecked")
                @Override public synchronized <T> T get(String name, Class<T> type){
                    told.append("gets ").append(name).append(' ').append(type.getSimpleName()).append(' ');
                    return (T)page[0];
                }
            };
            Core.input = new MockInput(){
                @Override public boolean isShowingTextInput(){ return typing[0]; }
                @Override public boolean keyTap(KeyBind bind){ return chat && bind == Binding.chat; }
                @Override public int mouseX(){ return mouseX; }
                @Override public int mouseY(){ return mouseY; }
            };
            Vars.player = new Cored();
            Vars.control.input = blank(ToldInput.class);
            Vars.schematicDirectory = root;
            Platform had = Vars.platform;
            Vars.platform = new Platform(){
                @Override public void showFileChooser(FileChooser.FileChooserParams params){ had.showFileChooser(params); }
                @Override public void publish(Publishable pub){ told.append("publishes ").append(((Schematic)pub).name()).append(' '); }
                @Override public void viewListing(Publishable pub){ told.append("views ").append(((Schematic)pub).name()).append(' '); }
                @Override public void openWorkshop(){ told.append("workshop "); }
            };
            Vars.defaultContentIcons[0] = ContentType.liquid;
            Vars.defaultContentIcons[1] = ContentType.status;
            for(int i = 2; i < 5; i++) Vars.defaultContentIcons[i] = ContentType.error;
            for(Liquid liquid : Vars.content.liquids()) liquid.localizedName = liquid.name;
            Vars.schematics = schematics = new ToldSchematics();
            ModMeta meta = new ModMeta();
            meta.name = "b";
            meta.displayName = "A Cc";
            Schematic a = schematic("abc", 3, 2, "cab,bca", Blocks.conveyor, Blocks.conveyor, Blocks.mechanicalDrill);
            Schematic b = tagged(schematic("Cab-Bca (abc cab bca abc cab)", 2, 5, "cab", Blocks.combustionGenerator, Blocks.siliconSmelter, Blocks.laserDrill, Blocks.kiln), "description", "abc cab bca abc cab bca abc cab bca abc cab");
            Schematic d = tagged(schematic("aab", 6, 6, "aaa,cab", Blocks.steamGenerator), "steamid", "7");
            Schematic e = tagged(schematic("bca", 1, 1, "", Blocks.laserDrill), "description", "[red]ab");
            schematics.add(a);
            schematics.add(b);
            schematics.all().add(d, e);
            schematics.all().sort();
            e.mod = new LoadedMod(null, null, null, null, meta);
            Core.settings.putJson("schematic-tags", String.class, Seq.with("abc", "cab", "abc cab bca abc cab", "c"));
            dialogs = new Dialog[]{new SchematicsDialog()};
        };
        c.ops.put("choose", v -> trying(() -> asked.handleChooseResult(files[(int)v])));
        c.ops.put("import", v -> ((SchematicsDialog)dialogs[0]).importAndShow(files[(int)v][0]));
        c.ops.put("info", v -> ((SchematicsDialog)dialogs[0]).showInfo(schematics.all().get((int)v)));
        c.ops.put("written", v -> tell(readBack(files[(int)v][0])));
        c.ops.put("list", v -> {
            for(Schematic s : schematics.all()){
                tell(s);
                if(s.file != null) told.append(s.file.exists() ? readBack(s.file).labels : "gone").append(' ');
            }
            Seq<String> names = new Seq<>();
            if(root.exists()) for(Fi file : root.list()) names.add(file.name());
            told.append(names.sort()).append(' ').append(Core.settings.getJson("schematic-tags", Seq.class, String.class, Seq::new)).append(' ');
        });
        c.ops.put("dispose", v -> {
            for(Picture p : schematics.pictures.values()) p.gone = true;
            schematics.pictures.clear();
        });
        c.ops.put("empty", v -> {
            schematics.all().clear();
            Core.settings.putJson("schematic-tags", String.class, new Seq<String>());
            dialogs[0] = new SchematicsDialog();
        });
        c.ops.put("core", v -> core = v < 0 ? null : cores[(int)v]);
        c.ops.put("free", v -> Vars.state.rules.infiniteResources = v > 0);
        c.ops.put("allowed", v -> Vars.state.rules.schematicsAllowed = v > 0);
        c.ops.put("chat", v -> chat = v > 0);
        c.ops.put("at", v -> at = (int)v);
        c.ops.put("tap", v -> icon(texts.get((int)v)).fireClick());
        c.ops.put("picture", v -> picture().fireClick());
        c.ops.put("enter", v -> pointer(picture(), InputEvent.InputEventType.enter));
        c.ops.put("exit", v -> pointer(picture(), InputEvent.InputEventType.exit));
        c.ops.put("label", v -> label(texts.get((int)v)).fireClick());
        c.ops.put("onlabel", v -> point(label(texts.get((int)v))));
        c.ops.put("onicon", v -> point(icon(texts.get((int)v))));
        c.ops.put("away", v -> mouseX = mouseY = 0);
        // what no size shows: which way the panes scroll, the labels that wrap, and the dialogs that fill the screen
        c.ops.put("hidden", v -> {
            for(int i = 0; i < VectorsUiScreens.count; i++){
                if(order[i] instanceof ScrollPane) told.append(field(ScrollPane.class, order[i], "disableX")).append(',').append(field(ScrollPane.class, order[i], "disableY")).append(' ');
                if(order[i] instanceof Label) told.append((boolean)field(Label.class, order[i], "wrap") ? 'w' : '-').append(' ');
                if(order[i] instanceof Dialog) told.append(order[i].fillParent).append(' ');
            }
        });
        c.ops.put("focus", v -> Core.scene.setKeyboardFocus(v < 0 ? null : nth(TextField.class, (int)v)));
        c.ops.put("right", v -> {
            for(var l : nth(TextField.class, (int)v).getListeners()) if(l instanceof ClickListener click && click.getButton() == KeyCode.mouseRight) click.clicked(null, 0, 0);
        });
        int escape = KeyCode.escape.ordinal(), enter = KeyCode.enter.ordinal();
        int info = t("info"), upload = t("upload"), pencil = t("pencil"), trash = t("trash"), cancel = t("cancelSmall"), add = t("addSmall"), edit = t("pencilSmall"), up = t("upOpen"), down = t("downOpen"), link = t("link");
        c.steps = new Object[]{"import", 0, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "show", 0, "act", 0.5, "act", 0.1, "draw", 0, "act", 0.1, "draw", 0, "facts", 0, "hidden", 0, "list", 0, "at", 1, "enter", 0, "draw", 0, "exit", 0, "dispose", 0, "draw", 0, "draw", 0,
            // what's searched for
            "field", 0, "write", t("C-A b"), "act", 0.1, "write", t("[b"), "act", 0.1, "write", t("C-A"), "act", 0.1, "write", t("-"), "act", 0.1, "write", t("abcc"), "act", 0.1, "right", 0, "act", 0.1, "right", 0,
            // the tags it's picked by
            "press", t("cab"), "act", 0.1, "act", 0.1, "draw", 0, "press", t("bca"), "act", 0.1, "press", t("cab"), "act", 0.1, "press", t("c"), "act", 0.1, "press", t("c"), "press", t("bca"), "act", 0.1,
            "width", 500, "act", 0.1, "act", 0.1, "draw", 0, "width", 1500, "act", 0.1, "act", 0.1, "width", 250, "act", 0.1, "act", 0.1, "width", 800, "act", 0.1, "act", 0.1,
            // what one is made of, with nothing, with too little and with enough
            "at", 0, "tap", info, "act", 0.5, "act", 0.1, "draw", 0, "act", 0.1, "draw", 0, "facts", 0, "hidden", 0, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "info", 0, "act", 0.1, "act", 0.1, "draw", 0, "press", t("bac"), "act", 0.6, "act", 0.1, "act", 0.1, "info", 1, "act", 0.1, "info", 3, "act", 0.1, "info", 4, "act", 0.1,
            "info", 0, "state", PLAYING, "act", 0.1, "act", 0.1, "core", 0, "act", 0.1, "act", 0.1, "draw", 0, "free", 1, "act", 0.1, "free", 0, "core", 1, "act", 0.1, "act", 0.1, "state", MENU, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "width", 500, "info", 0, "act", 0.1, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "width", 800, "act", 0.1,
            "at", 3, "tap", trash,
            // one that's placed, one that isn't allowed, and one whose buttons are under the pointer
            "at", 0, "picture", 0, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "state", PLAYING, "onicon", upload, "picture", 0, "away", 0, "allowed", 0, "picture", 0, "allowed", 1, "at", 1, "picture", 0, "act", 0.6, "act", 0.1, "act", 0.1,
            "show", 0, "act", 0.1, "chat", 1, "act", 0.1, "focus", 0, "allowed", 0, "act", 0.1, "allowed", 1, "write", t("abcc"), "act", 0.1, "write", t("bca"), "focus", 0, "act", 0.1, "chat", 0, "act", 0.6, "act", 0.1, "act", 0.1, "state", MENU, "desktop", 1, "show", 0, "act", 0.1, "desktop", 0,
            // out of here
            "at", 0, "tap", upload, "act", 0.5, "act", 0.1, "draw", 0, "press", t("@copy.clipboard"), "act", 0.6, "act", 0.1, "act", 0.1, "tap", upload, "act", 0.1, "press", t("@export.file"), "choose", 3, "written", 3, "act", 0.6, "act", 0.1, "act", 0.1, "steam", 1, "hide", 0, "act", 0.6, "act", 0.1, "act", 0.1, "show", 0, "act", 0.1, "act", 0.1, "draw", 0, "tap", link, "at", 1, "tap", upload, "act", 0.1, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1,
            "at", 0, "tap", upload, "act", 0.1, "act", 0.1, "press", t("@workshop.share"), "key", escape, "act", 0.6, "act", 0.1, "act", 0.1,
            // into here
            "press", t("@schematic.import"), "act", 0.5, "act", 0.1, "draw", 0, "press", t("@workshop.browse"), "act", 0.6, "act", 0.1, "act", 0.1, "steam", 0, "clipboard", t(copied.substring(1)), "press", t("@schematic.import"), "act", 0.1, "act", 0.1, "clipboard", t("bXNja"), "act", 0.1, "clipboard", t(copied), "act", 0.1, "press", t("@load.clipboard"), "act", 0.6, "act", 0.1, "act", 0.1, "list", 0, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1,
            "clipboard", t("bXNjaAE="), "press", t("@schematic.import"), "act", 0.1, "press", t("@load.clipboard"), "act", 0.6, "act", 0.1, "act", 0.1, "press", t("@schematic.import"), "act", 0.1, "press", t("@import.file"), "choose", 1, "act", 0.6, "act", 0.1, "act", 0.1, "list", 0, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "press", t("@schematic.import"), "act", 0.1, "press", t("@import.file"), "choose", 2, "act", 0.6, "act", 0.1, "act", 0.1, "import", 2, "import", 0, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1,
            // its name, what it's about, and its tags
            "at", 1, "tap", pencil, "act", 0.5, "act", 0.1, "draw", 0, "hidden", 0, "field", 1, "write", t(""), "act", 0.1, "focus", 1, "key", enter, "write", t("abcab"), "act", 0.1, "field", 2, "write", t("cab bca"), "focus", 2, "key", enter, "focus", 1, "key", enter, "act", 0.6, "act", 0.1, "act", 0.1, "list", 0,
            "at", 2, "tap", pencil, "act", 0.1, "field", 1, "write", t("aa"), "press", t("@cancel"), "act", 0.6, "act", 0.1, "act", 0.1, "tap", pencil, "act", 0.1, "field", 1, "write", t("abcab"), "press", t("@ok"), "act", 0.6, "act", 0.1, "act", 0.1, "tap", pencil, "act", 0.1, "act", 0.1,
            "at", -1, "tap", cancel, "act", 0.1, "act", 0.1, "list", 0, "tap", add, "act", 0.5, "act", 0.1, "draw", 0, "hidden", 0, "width", 500, "act", 0.1, "act", 0.1, "width", 700, "act", 0.1, "act", 0.1, "width", 900, "act", 0.1, "act", 0.1, "width", 1000, "act", 0.1, "act", 0.1, "width", 1150, "act", 0.1, "act", 0.1, "width", 1300, "act", 0.1, "act", 0.1, "width", 800, "act", 0.1, "press", t("c"), "act", 0.6, "act", 0.1, "act", 0.1, "tap", add, "act", 0.1, "press", t("@schematic.texttag"), "input", t("cab"), "input", t("abab"), "act", 0.6, "act", 0.1, "act", 0.1, "list", 0,
            "tap", add, "act", 0.1, "press", t("@schematic.icontag"), "act", 0.5, "act", 0.1, "draw", 0, "hidden", 0, "tap", t("effect"), "act", 0.6, "act", 0.1, "act", 0.1, "tap", add, "act", 0.1, "act", 0.1, "press", t("@schematic.icontag"), "act", 0.1, "go", 80, "act", 0.1, "width", 500, "act", 0.1, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "width", 800, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "press", t("@cancel"), "act", 0.6, "act", 0.1, "act", 0.1, "list", 0,
            "info", 1, "act", 0.1, "act", 0.1, "tap", cancel, "act", 0.1, "act", 0.1, "press", t("@edit"), "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "press", t("@editor.export"), "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1,
            // every tag
            "press", t("cab"), "at", 0, "tap", edit, "act", 0.5, "act", 0.1, "draw", 0, "hidden", 0, "tap", up, "act", 0.1, "tap", down, "act", 0.1, "at", 2, "tap", up, "act", 0.1, "act", 0.1, "at", -1, "tap", down, "tap", up, "act", 0.1, "bytes", 0, "onlabel", t("a 1 b"), "act", 0.1, "act", 0.1, "away", 0, "act", 0.1, "act", 0.1,
            "width", 500, "act", 0.1, "act", 0.1, "width", 1500, "act", 0.1, "act", 0.1, "width", 800, "act", 0.1, "act", 0.1,
            "at", 1, "tap", up, "act", 0.1, "at", -4, "tap", pencil, "input", t("cab"), "input", t("abc"), "input", t("Bcab"), "act", 0.1, "act", 0.1, "list", 0, "at", -2, "tap", trash, "act", 0.1, "act", 0.1, "press", t("@ok"), "act", 0.6, "act", 0.1, "act", 0.1, "act", 0.1, "list", 0,
            "press", t("@schematic.texttag"), "input", t("abc"), "input", t("bbca"), "act", 0.1, "act", 0.1, "press", t("@schematic.icontag"), "act", 0.1, "at", -1, "tap", t("star"), "act", 0.6, "act", 0.1, "act", 0.1, "label", t("a 1 b"), "act", 0.6, "act", 0.1, "act", 0.1, "draw", 0,
            // gone for good
            "at", 0, "tap", trash, "yes", 0, "act", 0.1, "act", 0.1, "list", 0, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1,
            // without a schematic, and without a tag
            "empty", 0, "show", 0, "act", 0.1, "act", 0.1, "draw", 0, "field", 0, "write", t("-"), "act", 0.1, "write", t("[b"), "act", 0.1, "at", 0, "tap", edit, "act", 0.1, "act", 0.1, "draw", 0, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "import", 1, "act", 0.1, "tap", add, "act", 0.1, "act", 0.1, "draw", 0};
        return c;
    }

    static Schematic readBack(Fi file){
        try{
            return Schematics.read(file);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    @Test
    public void write() throws Exception{
        texts.clear();
        VectorsArcDialogs.write("schematicsdialog.json", TEXTS, cases -> cases.add("\"schematics\": " + play(schematics())), out -> {
            StringJoiner all = new StringJoiner(", ", "[", "]");
            for(String text : texts) all.add(str(text));
            out.add("\"texts\": " + all);
        });
    }
}
