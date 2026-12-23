// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for the dialogs of mindustry.ui.dialogs about maps and rules, as VectorsArcDialogs' are, whose
// header has the format. Written to RODUSTRY_OUT/vectors/mapdialogs.json for tests/core/ui/dialogs/:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsArcDialogs.java tools/extract/VectorsArcMapDialogs.java
//
// Besides VectorsArcDialogs' steps, every case has these. press: a click on the last button on the screen with that text,
// go: on the nth ImageButton, field and write: a text for the nth field. Their texts are "texts", by number.
package rodustry;

import arc.*;
import arc.files.*;
import arc.graphics.*;
import arc.input.*;
import arc.math.*;
import arc.scene.event.*;
import arc.scene.ui.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.editor.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.io.*;
import mindustry.maps.*;
import mindustry.maps.Map;
import mindustry.mod.Mods.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsArcDialogs.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsArcMapDialogs{
    static final String[] TEXTS = {"back", "bac", "level.highscore", "abc {0}", "editor.import.exists", "a {0}", "editor.overwrite.confirm", "b {0}", "map.delete", "c {0}", "configure.invalid", "abc {0}",
        "mode.survival.name", "abc", "mode.survival.description", "abc cab bca abc cab bca abc cab bca abc cab bca", "mode.sandbox.name", "bca", "mode.attack.name", "Cab", "mode.pvp.name", "caB", "mode.pvp.description", "b",
        "rules.wavelimit", "Abc Cab", "rules.waves.info", "abc cab", "rules.wavelimit.info", "bca", "rules.ambientmusic.info", "a", "rules.title.waves", "Bca", "rules.title.teams", "cab"};

    static final Seq<String> texts = new Seq<>();

    /** A text's number. */
    static int t(String text){
        if(!texts.contains(text)) texts.add(text);
        return texts.indexOf(text);
    }

    static Object field(Class<?> of, Object from, String name){
        try{
            Field f = of.getDeclaredField(name);
            f.setAccessible(true);
            return f.get(from);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static void set(Class<?> of, Object to, String name, Object value){
        try{
            Field f = of.getDeclaredField(name);
            f.setAccessible(true);
            f.set(to, value);
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    static int field;

    static Play newPlay(){
        Play c = new Play();
        c.ops.put("press", v -> {
            String text = texts.get((int)v);
            for(int i = VectorsUiScreens.count - 1; i >= 0; i--){
                if(order[i] instanceof TextButton b && b.getText().toString().equals(text)){
                    b.fireClick();
                    return;
                }
            }
            told.append(text);
            nth(TextButton.class, -1);
        });
        c.ops.put("go", v -> nth(ImageButton.class, (int)v).fireClick());
        c.ops.put("field", v -> field = (int)v);
        c.ops.put("write", v -> type(field, texts.get((int)v)));
        c.ops.put("yes", v -> confirmed.run());
        c.ops.put("mobile", v -> Vars.mobile = v > 0);
        c.ops.put("desktop", v -> kind = v > 0 ? Application.ApplicationType.desktop : Application.ApplicationType.headless);
        c.ops.put("clipboard", v -> clipboard = v < 0 ? null : texts.get((int)v));
        c.ops.put("bytes", v -> {
            Seq<String> keys = new Seq<>();
            for(String key : Core.settings.keys()) keys.add(key);
            for(String key : keys.sort()) told.append(key).append('=').append(Core.settings.get(key, null) instanceof byte[] b ? hex(b) : Core.settings.get(key, null)).append(' ');
        });
        // what no size shows: the panes' bars, the fields' lengths, the labels that are cut short, and where buttons have what's in them
        c.ops.put("facts", v -> {
            for(int i = 0; i < VectorsUiScreens.count; i++){
                if(order[i] instanceof ScrollPane) told.append(field(ScrollPane.class, order[i], "fadeScrollBars")).append(' ');
                if(order[i] instanceof TextField f) told.append(f.getMaxLength()).append(' ');
                if(order[i] instanceof Label && field(Label.class, order[i], "ellipsis") != null) told.append(field(Label.class, order[i], "ellipsis")).append(' ');
                if(order[i] instanceof Button b && b.getAlign() != Align.center) told.append(b.getAlign()).append(' ');
            }
        });
        return c;
    }

    static class Asking extends Told{
        @Override public void showException(String text, Throwable e){ told.append("exception ").append(text).append(' ').append(e.getClass().getSimpleName()).append(' ').append(e.getMessage()).append(' '); }
        @Override public void showInfoFade(String text){ told.append("fade ").append(text).append(' '); }
        @Override public void showTextInput(String title, String text, String def, arc.func.Cons<String> confirmed){
            told.append("input ").append(title).append(' ').append(text).append(' ').append(def).append(' ');
            input = confirmed;
        }
        @Override public void showTextInput(String title, String text, int length, String def, boolean numbers, arc.func.Cons<String> confirmed){
            told.append("input ").append(title).append(' ').append(text).append(' ').append(length).append(' ').append(def).append(' ').append(numbers).append(' ');
            input = confirmed;
        }
    }

    static arc.func.Cons<String> input;

    static class ToldPicker extends ColorPicker{
        @Override public void show(Color color, arc.func.Cons<Color> cons){
            told.append("picks ").append(color).append(' ');
            cons.get(Color.valueOf("336699cc"));
        }
    }

    static class ToldEditorDialog extends MapEditorDialog{
        @Override public Dialog show(){ told.append("editor "); return this; }
        @Override public void beginEditMap(Fi file){
            if(file.name().equals("cab.msav")) throw new RuntimeException("no");
            told.append("edits ").append(file).append(' ');
        }
    }

    static class ToldControl extends Control{
        @Override public void playMap(Map map, Rules rules, boolean playtest){
            told.append("plays ").append(map.name()).append(' ').append(JsonIO.write(rules)).append(' ').append(playtest).append(' ');
        }
    }

    static class ToldMaps extends Maps{
        @Override public Map importMap(Fi file){
            told.append("imports ").append(file.name()).append(' ');
            Map map = new Map(file, 1, 1, StringMap.of("name", "ccc" + file.nameWithoutExtension()), true);
            map.texture = Core.atlas.find("a").texture;
            all().add(map);
            return map;
        }
        @Override public void removeMap(Map map){
            told.append("removes ").append(map.name()).append(' ');
            all().remove(map);
        }
    }

    static Map map(String file, long modified, boolean custom, int spawns, int teams, String... tags){
        Map map = new Map(new Fi("/tmp/abcMaps/" + file + ".msav"){
            @Override public long lastModified(){ return modified; }
        }, 5, 6, StringMap.of((Object[])tags), custom);
        map.spawns = spawns;
        for(int i = 0; i < teams; i++) map.teams.add(i);
        return map;
    }

    /** What MapIO.createMap reads of a map. */
    static void write(Fi file, String... tags) throws IOException{
        try(DataOutputStream out = new DataOutputStream(new java.util.zip.DeflaterOutputStream(file.write(false)))){
            out.write(SaveIO.header);
            out.writeInt(SaveIO.getVersion().version);
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            DataOutputStream meta = new DataOutputStream(bytes);
            meta.writeShort(tags.length / 2);
            for(String tag : tags) meta.writeUTF(tag);
            out.writeInt(bytes.size());
            out.write(bytes.toByteArray());
        }
    }

    static Play maps() throws Exception{
        Play c = newPlay();
        Fi root = new Fi("/tmp/abcMaps");
        if(root.exists()) throw new IllegalStateException(root + " exists");
        folder = root;
        FileChooser.FileChooserParams[] asked = {null};
        root.child("a.msav").writeBytes(new byte[]{(byte)137, 80, 78, 71, 13, 10, 26, 10, 0});
        write(root.child("b.msav"), "name", "bbb");
        write(root.child("c.msav"), "name", "CAB");
        write(root.child("d.msav"), "name", "Abc", "width", "3");
        write(root.child("e.msav"), "a", "b");
        root.child("f.msav").writeString("abc");
        // dates in the order they were written: two written in the same millisecond would be equal, and in no order (below)
        String[] written = {"a", "b", "c", "d", "e", "f"};
        for(int i = 0; i < written.length; i++) if(!root.child(written[i] + ".msav").file().setLastModified((i + 1) * 1000000L)) throw new IOException("no date for " + written[i]);
        Fi[][] files = {{root.child("a.msav")}, {root.child("b.msav"), root.child("c.msav")}, {root.child("d.msav")}, {root.child("e.msav")}, {root.child("f.msav")}};
        c.build = () -> {
            Vars.ui = blank(Asking.class);
            ToldMaps maps = new ToldMaps();
            Vars.maps = maps;
            Vars.control = blank(ToldControl.class);
            Vars.editor = blank(MapEditor.class);
            Vars.editor.tags = new StringMap();
            Vars.platform = new Platform(){
                @Override public void showFileChooser(FileChooser.FileChooserParams params){
                    told.append("asks ").append(params.open).append(' ').append(String.join(",", params.extensions)).append(' ');
                    asked[0] = params;
                }
                @Override public void viewListing(mindustry.type.Publishable map){ told.append("views ").append(((Map)map).name()).append(' '); }
            };
            Log.logger = (level, text) -> told.append(level).append(' ').append(text.split("\n")[0]).append(' ');
            for(Planet planet : Vars.content.planets()) planet.localizedName = planet.name;
            Texture page = Core.atlas.find("error").texture, other = Core.atlas.find("a").texture;
            ModMeta meta = new ModMeta();
            meta.name = "b";
            meta.displayName = "A [accent]Cc[]b";
            Map a = map("abc", 5, true, 1, 2, "name", "abc", "author", "cab [a]b", "description", "bca\nabc", "steamid", "7");
            Map b = map("cab", 3, false, 0, 1, "name", "cab", "rules", "{planet:erekir,winWave:5}");
            Map d = map("w/bca", 9, false, 2, 3, "name", "[scarlet]Bca", "author", "Ccc");
            Map e = map("aaa", 5, false, 0, 0, "name", "aaa", "rules", "{planet:sun}");
            Map f = map("cab2", 6, true, 4, 0, "name", "cabb", "description", "Cc");
            // no two that an order has as equal, for Seq.distinct leaves those in no order of its own
            a.texture = page;
            b.texture = other;
            d.workshop = true;
            d.texture = other;
            e.mod = new LoadedMod(null, null, null, null, meta);
            f.texture = page;
            Core.assets = new arc.assets.AssetManager(){
                @SuppressWarnings("unchecked")
                @Override public synchronized <T> T get(String name){
                    told.append("gets ").append(name).append(' ');
                    return (T)page;
                }
            };
            maps.all().addAll(a, b, d, e, f, b);
            Core.settings.put("hiscoreabc7", 12);
            Events.on(MapMakeEvent.class, event -> told.append("makes ").append(Vars.editor.tags).append(' '));
            dialogs = new Dialog[]{new CustomGameDialog(), new EditorMapsDialog(), new MapPlayDialog()};
            Vars.ui.custom = (CustomGameDialog)dialogs[0];
            Vars.ui.editor = blank(ToldEditorDialog.class);
            ((MapPlayDialog)dialogs[2]).playListener = () -> told.append("listens ");
        };
        c.ops.put("view", v -> {
            Object view = field(MapListDialog.class, null, "settings");
            for(Field f : view.getClass().getDeclaredFields()) told.append(field(view.getClass(), view, f.getName())).append(' ');
        });
        c.ops.put("reread", v -> {
            Object view = field(MapListDialog.class, null, "settings");
            set(MapListDialog.class, null, "settings", Core.settings.getJson("editormapviewsettings", view.getClass(), () -> null));
        });
        c.ops.put("right", v -> {
            for(var l : nth(ImageButton.class, (int)v).getListeners()) if(l instanceof ClickListener click && click.getButton() == KeyCode.mouseRight) click.clicked(null, 0, 0);
        });
        c.ops.put("long", v -> {
            for(var l : nth(ImageButton.class, (int)v).getListeners()) if(l instanceof ElementGestureListener gesture) told.append(gesture.longPress(null, 0, 0)).append(' ');
        });
        c.ops.put("steam", v -> Vars.steam = v > 0);
        c.ops.put("input", v -> input.get(texts.get((int)v)));
        c.ops.put("choose", v -> asked[0].handleChooseResult(files[(int)v]));
        c.ops.put("map", v -> ((MapPlayDialog)dialogs[2]).show(Vars.maps.all().get((int)v), true));
        c.ops.put("search", v -> ((CustomRulesDialog)field(MapPlayDialog.class, field(CustomGameDialog.class, dialogs[0], "dialog"), "dialog")).ruleSearch = "solar");
        c.ops.put("named", v -> Vars.maps.all().add(map("un0", 1, true, 0, 0, "name", "unknown0"), map("un2", 2, true, 0, 0, "name", "unknown2"), map("un3", 3, true, 0, 0, "name", "abc cab bca abc cab bca abc cab")));
        c.ops.put("made", v -> told.append(Vars.editor.tags).append(' '));
        int escape = KeyCode.escape.ordinal();
        c.steps = new Object[]{"view", 0, "show", 0, "act", 0.5, "act", 0.1, "draw", 0, "facts", 0, "view", 0,
            // what's searched for
            "field", 0, "write", t("B"), "act", 0.1, "write", t("cc"), "act", 0.1, "write", t("[a"), "act", 0.1, "write", t(""), "act", 0.1,
            // the filters: the modes, the order, the kinds and where to search
            "go", 0, "act", 0.5, "act", 0.1, "draw", 0, "facts", 0, "go", 1, "act", 0.1, "go", 3, "act", 0.1, "go", 1, "go", 3, "act", 0.1, "go", 4, "act", 0.1, "go", 5, "act", 0.1, "go", 6, "act", 0.1, "view", 0, "go", 7, "act", 0.1,
            "press", t("@custom"), "act", 0.1, "press", t("@builtin"), "act", 0.1, "press", t("@modded"), "act", 0.1, "view", 0, "press", t("@custom"), "press", t("@builtin"), "press", t("@modded"),
            "press", t("@editor.filters.author"), "field", 0, "write", t("cc"), "act", 0.1, "press", t("@editor.filters.description"), "act", 0.1, "press", t("@editor.filters.modname"), "act", 0.1, "press", t("@editor.filters.author"), "act", 0.1, "view", 0, "write", t(""),
            // the planets
            "go", 8, "act", 0.5, "act", 0.1, "draw", 0, "press", t("erekir"), "act", 0.1, "press", t("@rules.anyenv"), "act", 0.1, "view", 0, "key", escape, "act", 0.6, "act", 0.1, "act", 0.1, "right", 8, "act", 0.1, "go", 8, "act", 0.1, "press", t("serpulo"), "press", t("@rules.anyenv"), "press", t("@rules.anyenv"), "act", 0.1, "key", escape, "act", 0.6, "act", 0.1,
            "mobile", 1, "right", 8, "view", 0, "long", 8, "act", 0.1, "view", 0, "mobile", 0, "long", 8, "bytes", 0, "go", 8, "act", 0.1, "press", t("erekir"), "press", t("serpulo"), "key", escape, "act", 0.6, "key", escape, "act", 0.6, "act", 0.1, "bytes", 0, "reread", 0, "view", 0,
            // its settings kept, narrower, and with the filters open
            "go", 0, "act", 0.1, "act", 0.1, "width", 500, "act", 0.6, "act", 0.1, "act", 0.1, "go", 0, "act", 0.1, "right", 8, "key", escape, "act", 0.6, "act", 0.1, "width", 800, "act", 0.1,
            // a map: its modes, what they are, its rules and playing it
            "press", t(""), "act", 0.5, "act", 0.1, "draw", 0, "facts", 0, "press", t("bca"), "act", 0.1, "press", t("?"), "act", 0.5, "act", 0.1, "draw", 0, "press", t("@ok"), "act", 0.6, "act", 0.1, "search", 0, "press", t("@customize"), "act", 0.5, "act", 0.1, "field", 2, "write", t("7"), "key", escape, "act", 0.6, "act", 0.1,
            "width", 300, "act", 0.1, "act", 0.1, "width", 800, "act", 0.1, "press", t("caB"), "act", 0.1, "press", t("@customize"), "act", 0.1, "field", 1, "write", t("7"), "press", t("@edit"), "act", 0.1, "press", t("@settings.reset"), "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "press", t("@play"), "act", 0.6, "act", 0.1,
            // on a computer the search has the keyboard
            "desktop", 1, "show", 0, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "desktop", 0,
            // every map, one after another, and by its number
            "map", 0, "act", 0.5, "act", 0.1, "map", 1, "act", 0.1, "map", 2, "act", 0.1, "press", t("caB"), "map", 0, "act", 0.1, "map", 3, "act", 0.1, "mobile", 1, "map", 2, "act", 0.1, "draw", 0, "press", t("abc"), "press", t("@play"), "act", 0.6, "act", 0.1, "mobile", 0,
            // the editor's
            "show", 1, "act", 0.5, "act", 0.1, "draw", 0, "field", 0, "write", t("abc"), "act", 0.1, "press", t(""), "act", 0.1, "act", 0.1, "draw", 0, "facts", 0, "key", escape, "act", 0.6, "act", 0.1, "write", t(""), "act", 0.1, "press", t("@editor.newmap"), "input", t("abc"), "input", t("Abc"), "made", 0, "act", 0.6, "act", 0.1, "show", 1, "act", 0.1, "act", 0.1, "press", t("@editor.importmap"), "choose", 0, "choose", 1, "act", 0.1, "choose", 2, "yes", 0, "act", 0.1, "choose", 3, "choose", 4,
            "height", 900, "act", 0.1, "act", 0.1, "press", t(""), "act", 0.5, "act", 0.1, "draw", 0, "press", t("@editor.openin"), "act", 0.1, "press", t("bac"), "act", 0.6, "act", 0.1,
            // one's own, which can go, and one of the workshop's
            "field", 0, "write", t("ccc"), "act", 0.1, "press", t(""), "act", 0.1, "press", t("@editor.openin"), "act", 0.6, "act", 0.1, "show", 1, "act", 0.1, "write", t("ccc"), "act", 0.1, "press", t(""), "act", 0.1, "press", t("@delete"), "yes", 0, "act", 0.6, "act", 0.1, "act", 0.1,
            "height", 600, "act", 0.1, "steam", 1, "write", t("bca"), "act", 0.1, "press", t(""), "act", 0.1, "act", 0.1, "press", t("@view.workshop"), "key", escape, "act", 0.6, "act", 0.1, "steam", 0, "press", t(""), "act", 0.1, "press", t("@delete"), "key", escape, "act", 0.6, "act", 0.1,
            // a name for a map that has none
            "named", 0, "width", 700, "act", 0.1, "act", 0.1, "draw", 0, "press", t("@editor.importmap"), "choose", 3, "key", escape, "act", 0.6, "act", 0.1};
        return c;
    }

    static class Bans<T extends UnlockableContent> extends BannedContentDialog<T>{
        Bans(String title, ContentType type, arc.func.Boolf<T> pred){ super(title, type, pred); }
        @Override public void show(ObjectSet<T> set){ told.append("bans ").append(set.size).append(' '); }
    }

    static Rules rules;

    static Play rules(){
        Play c = newPlay();
        c.build = () -> {
            Vars.ui = blank(Asking.class);
            told.setLength(0);
            // a field keeps only what its font has
            for(char ch : "ghijklmnopqrstuvwxyz.-".toCharArray()) Fonts.def.getData().setGlyph(ch, Fonts.def.getData().getGlyph('b'));
            Vars.ui.picker = blank(ToldPicker.class);
            Log.logger = (level, text) -> told.append(level).append(' ').append(text.split("\n")[0]).append(' ');
            for(Planet planet : Vars.content.planets()) planet.localizedName = planet.name;
            for(Item item : Vars.content.items()){
                item.uiIcon = Core.atlas.find("item-" + item.name);
                item.localizedName = item.name;
            }
            for(Weather weather : Vars.content.<Weather>getBy(ContentType.weather)) weather.localizedName = weather.name;
            Mathf.rand.setSeed(5);
            rules = new Rules();
            rules.spawns = Seq.with(new SpawnGroup(UnitTypes.dagger));
            rules.weather.add(new Weather.WeatherEntry(Weathers.rain));
            rules.weather.add(new Weather.WeatherEntry());
            rules.weather.get(1).weather = null;
            dialogs = new Dialog[]{new CustomRulesDialog(), new CustomRulesDialog(true)};
            for(int i = 0; i < 2; i++){
                for(String name : new String[]{"bannedBlocks", "bannedUnits"}){
                    Object had = field(CustomRulesDialog.class, dialogs[i], name);
                    @SuppressWarnings("unchecked")
                    arc.func.Boolf<UnlockableContent> pred = (arc.func.Boolf<UnlockableContent>)field(BannedContentDialog.class, had, "pred");
                    ContentType type = (ContentType)field(BannedContentDialog.class, had, "type");
                    String title = ((Dialog)had).title.getText().toString();
                    told.append(title).append(' ').append(type).append(' ').append(Vars.content.<UnlockableContent>getBy(type).select(pred).size).append(' ');
                    set(CustomRulesDialog.class, dialogs[i], name, new Bans<>(title, type, pred));
                }
            }
            built = told.toString();
        };
        c.ops.put("built", v -> told.append(built, 0, built.length() - 1).append(' '));
        c.ops.put("rules", v -> ((CustomRulesDialog)dialogs[(int)v]).show(rules, () -> {
            told.append("resets ");
            Rules made = new Rules();
            made.waves = true;
            made.winWave = 7;
            return made;
        }));
        c.ops.put("json", v -> told.append(JsonIO.write(rules)).append(' '));
        // every check turned, and a number of its own in every field
        c.ops.put("turn", v -> {
            for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i] instanceof CheckBox box) box.fireClick();
        });
        c.ops.put("fill", v -> {
            int n = 0;
            for(int i = 0; i < VectorsUiScreens.count; i++){
                if(order[i] instanceof TextField f && n++ > 0){
                    f.setText((v + n) + "");
                    f.change();
                    told.append(f.isValid() ? '1' : '0');
                }
            }
            told.append(' ');
        });
        c.ops.put("fillint", v -> {
            int n = 0;
            for(int i = 0; i < VectorsUiScreens.count; i++){
                if(order[i] instanceof TextField f && n++ > 0){
                    f.setText((int)(v + n) + "");
                    f.change();
                    told.append(f.isValid() ? '1' : '0');
                }
            }
            told.append(' ');
        });
        // every field given this, and which allow it
        c.ops.put("every", v -> {
            int n = 0;
            for(int i = 0; i < VectorsUiScreens.count; i++){
                if(order[i] instanceof TextField f && n++ > 0){
                    f.setText(texts.get((int)v));
                    f.change();
                    told.append(f.isValid() ? '1' : '0');
                }
            }
            told.append(' ');
        });
        c.ops.put("light", v -> {
            for(int i = 0; i < VectorsUiScreens.count; i++) if(order[i].getClass() == Button.class) order[i].fireClick();
        });
        c.ops.put("team", v -> rules.defaultTeam = Team.baseTeams[(int)v]);
        c.ops.put("added", v -> ((CustomRulesDialog)dialogs[(int)v]).additionalSetup.add(() -> {
            CustomRulesDialog d = (CustomRulesDialog)dialogs[(int)v];
            d.category("abc");
            d.number("@abc", true, f -> told.append(f).append(' '), () -> 2.5f, () -> true);
            d.number("@cab", f -> told.append(f).append(' '), () -> 3f, () -> false);
            told.append("adds ").append(d.currentName).append(' ');
        }));
        c.ops.put("input", v -> input.get(texts.get((int)v)));
        c.ops.put("seed", v -> Mathf.rand.setSeed((int)v));
        int escape = KeyCode.escape.ordinal();
        c.steps = new Object[]{"built", 0, "rules", 0, "act", 0.5, "act", 0.1, "draw", 0, "json", 0, "turn", 0, "json", 0, "fill", 0.5, "json", 0, "act", 0.1, "fillint", 0, "json", 0, "facts", 0,
            "every", t("-1"), "every", t("0"), "every", t("0.0005"), "every", t("0.001"), "every", t("1"), "every", t("50"), "every", t("50.5"), "every", t("51"), "every", t("10000"), "every", t("10001"), "json", 0,
             "hide", 0, "act", 0.6, "act", 0.1, "rules", 1, "act", 0.1, "act", 0.1, "turn", 0, "json", 0, "hide", 1, "act", 0.6, "act", 0.1,
            // what's searched for, and the limits of each kind of field
            "rules", 0, "act", 0.1, "field", 0, "write", t("  ABC   cab "), "act", 0.1, "write", t("abc  cab"), "act", 0.1, "write", t("wavesp"), "act", 0.1, "field", 1, "write", t("0.5"), "write", t("1"), "write", t("-1"), "write", t("abc"), "write", t("1e3"), "write", t(""), "json", 0,
            "field", 0, "write", t("unitcap"), "act", 0.1, "field", 1, "write", t("-999"), "write", t("1000"), "write", t("99999999999"), "write", t("7.5"), "write", t("-7"), "json", 0,
            "field", 0, "write", t("music"), "act", 0.1, "draw", 0, "field", 1, "write", t("abc, cab"), "write", t("["), "write", t("  "), "write", t("abc, cab"), "field", 2, "write", t("bca"), "json", 0, "press", t("@rules.nomusic"), "act", 0.1, "write", t(" "), "json", 0,
            // a phone's tips
            "mobile", 1, "field", 0, "write", t("wave"), "act", 0.1, "act", 0.1, "draw", 0, "go", 0, "width", 500, "write", t("waves"), "act", 0.1, "width", 800, "mobile", 0,
            // the teams, whose rules open
            "write", t("team"), "act", 0.1, "draw", 0, "go", 1, "go", 9, "act", 0.1, "json", 0, "write", t("buildai"), "act", 0.1, "team", 1, "act", 0.1, "write", t("rts"), "act", 0.1, "press", t("[#ffd37fff]sharded[]"), "act", 0.1, "act", 0.5, "act", 0.1, "draw", 0, "fillint", 3, "json", 0,
            "every", t("-1"), "every", t("0"), "every", t("0.0005"), "every", t("0.001"), "every", t("1"), "every", t("50"), "every", t("50.5"), "every", t("51"), "every", t("10000"), "every", t("10001"), "json", 0,
            // the planets
            "write", t("planet"), "act", 0.1, "press", t("erekir"), "act", 0.1, "json", 0, "press", t("serpulo"), "act", 0.1, "json", 0, "press", t("@rules.anyenv"), "act", 0.1, "json", 0,
            // the light and the bans
            "write", t("ambientl"), "act", 0.1, "draw", 0, "light", 0, "act", 0.1, "draw", 0, "json", 0, "write", t("banned"), "act", 0.1, "press", t("@bannedblocks"), "press", t("@bannedunits"),
            // the weather
            "write", t("weather"), "act", 0.1, "press", t("@rules.weather"), "act", 0.5, "act", 0.1, "draw", 0, "field", 1, "write", t("0.5"), "write", t("-1"), "field", 2, "write", t("7.5"), "field", 3, "write", t("1"), "field", 4, "write", t("1e3"), "json", 0, "press", t("@rules.weather.always"), "act", 0.1,
            "seed", 7, "press", t("@add"), "act", 0.5, "act", 0.1, "draw", 0, "press", t("snowing"), "act", 0.6, "act", 0.1, "act", 0.1, "press", t("@add"), "act", 0.1, "press", t("fog"), "act", 0.6, "act", 0.1, "draw", 0, "act", 0.1, "facts", 0, "press", t("@add"), "act", 0.1, "press", t("rain"), "act", 0.6, "act", 0.1, "draw", 0, "act", 0.1, "width", 1400, "json", 0, "go", 1, "act", 0.1, "draw", 0, "act", 0.1, "json", 0,
            "press", t("@add"), "act", 0.1, "press", t("fog"), "act", 0.6, "act", 0.1, "draw", 0, "act", 0.1, "go", 3, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "press", t("@rules.weather"), "act", 0.1, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "width", 800,
            // the core's items
            "field", 0, "write", t("configure"), "act", 0.1, "press", t("@configure"), "act", 0.5, "act", 0.1, "draw", 0, "press", t("+"), "act", 0.1, "go", 0, "input", t("7"), "input", t("9999999"), "input", t("-1"), "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "json", 0, "press", t("@configure"), "act", 0.1, "press", t("@settings.reset"), "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "json", 0,
            // copied, pasted and back to what they were
            "press", t("@edit"), "act", 0.5, "act", 0.1, "draw", 0, "press", t("@copy.clipboard"), "act", 0.6, "act", 0.1, "json", 0, "clipboard", t("{winWave: 3, spawns: [{type: dagger}], unitCap: 5}"), "press", t("@edit"), "act", 0.1, "press", t("@load.clipboard"), "act", 0.6, "act", 0.1, "json", 0,
            "press", t("@edit"), "act", 0.1, "press", t("@copy.clipboard"), "act", 0.6, "act", 0.1, "json", 0, "clipboard", t("{winWave: 4}"), "press", t("@edit"), "act", 0.1, "press", t("@load.clipboard"), "act", 0.6, "act", 0.1, "json", 0,
            "clipboard", t("{winWave: a}"), "press", t("@edit"), "act", 0.1, "press", t("@load.clipboard"), "act", 0.6, "act", 0.1, "clipboard", t("abc"), "press", t("@edit"), "act", 0.1, "press", t("@settings.reset"), "act", 0.1, "json", 0,
            // the reset gave the rules the keyboard, so escape closes them, and the menu stays
            "key", escape, "act", 0.6, "act", 0.1, "press", t("bac"), "act", 0.6, "act", 0.1, "rules", 0, "act", 0.1,
            // a mod's own
            "added", 0, "write", t("ab"), "act", 0.1, "field", 1, "write", t("7.5"), "field", 0, "write", t("none"), "act", 0.1, "width", 300, "write", t("solar"), "act", 0.1, "act", 0.1, "key", escape, "act", 0.6, "act", 0.1};
        return c;
    }

    static String built;

    static Play loadout(){
        Play c = newPlay();
        Seq<ItemStack> stacks = Seq.with(new ItemStack(Items.lead, 950), new ItemStack(Items.copper, 30), new ItemStack(Items.sand, 0));
        c.build = () -> {
            Vars.ui = blank(Asking.class);
            for(Item item : Vars.content.items()){
                item.uiIcon = Core.atlas.find("item-" + item.name);
                item.localizedName = item.name;
            }
            dialogs = new Dialog[]{new LoadoutDialog()};
        };
        arc.func.Boolf<Item> valid = item -> item.id < 5;
        Runnable reset = () -> {
            told.append("resets ");
            stacks.clear().add(new ItemStack(Items.graphite, 70));
        }, update = () -> told.append("updates "), hide = () -> told.append("hides ");
        ItemSeq total = new ItemSeq();
        total.add(Items.copper, 500);
        total.add(Items.lead, 9000);
        total.add(Items.sand, -5);
        c.ops.put("stacks", v -> ((LoadoutDialog)dialogs[0]).show((int)v, stacks, valid, reset, update, hide));
        c.ops.put("total", v -> ((LoadoutDialog)dialogs[0]).show((int)v, total, stacks, valid, reset, update, null));
        c.ops.put("input", v -> input.get(texts.get((int)v)));
        c.ops.put("told", v -> told.append(stacks).append(' '));
        c.ops.put("plus", v -> { for(int i = 0; i < v; i++) nth(TextButton.class, 3).fireClick(); });
        c.ops.put("minus", v -> { for(int i = 0; i < v; i++) nth(TextButton.class, 2).fireClick(); });
        int escape = KeyCode.escape.ordinal(), back = KeyCode.back.ordinal();
        c.steps = new Object[]{"stacks", 7000, "act", 0.5, "act", 0.1, "draw", 0, "plus", 1, "act", 0.1, "plus", 1, "act", 0.1, "plus", 5, "act", 0.1, "plus", 3, "act", 0.1, "plus", 2, "act", 0.1, "minus", 1, "act", 0.1, "minus", 4, "act", 0.1, "minus", 9, "act", 0.1, "minus", 9, "act", 0.1, "go", 1, "input", t("7000"), "act", 0.1, "input", t("7001"), "input", t("0"), "input", t("abc"), "act", 0.1, "told", 0, "facts", 0,
            "input", t("999"), "plus", 1, "act", 0.1, "input", t("999"), "minus", 1, "act", 0.1, "input", t("1000"), "plus", 1, "act", 0.1, "input", t("1000"), "minus", 1, "act", 0.1, "input", t("1999"), "plus", 1, "act", 0.1, "input", t("1999"), "minus", 1, "act", 0.1, "input", t("2000"), "plus", 1, "act", 0.1, "input", t("2000"), "minus", 1, "act", 0.1, "input", t("4999"), "plus", 1, "act", 0.1, "input", t("4999"), "minus", 1, "act", 0.1, "input", t("5000"), "plus", 1, "act", 0.1, "input", t("5000"), "minus", 1, "act", 0.1,
            "press", t("@max"), "act", 0.1, "press", t("bac"), "act", 0.6, "act", 0.1, "told", 0, "mobile", 1, "width", 400, "total", 1000, "act", 0.1, "draw", 0, "press", t("@max"), "act", 0.1, "key", escape, "act", 0.6, "act", 0.1, "told", 0, "mobile", 0, "stacks", 50, "act", 0.1, "press", t("@settings.reset"), "act", 0.1, "act", 0.1, "key", back, "act", 0.6, "act", 0.1, "told", 0,
            "stacks", 50, "act", 0.1, "go", 1, "input", t("2"), "act", 0.1, "key", back, "act", 0.6, "act", 0.1, "told", 0};
        return c;
    }

    @Test
    public void write() throws Exception{
        texts.clear();
        VectorsArcDialogs.write("mapdialogs.json", TEXTS, cases -> {
            cases.add("\"maps\": " + play(maps()));
            cases.add("\"loadout\": " + play(loadout()));
            // last, for it gives the font more letters
            cases.add("\"rules\": " + play(rules()));
        }, out -> {
            StringJoiner all = new StringJoiner(", ", "[", "]");
            for(String text : texts) all.add(str(text));
            out.add("\"texts\": " + all);
        });
    }
}
