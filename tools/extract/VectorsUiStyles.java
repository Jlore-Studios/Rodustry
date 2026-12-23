// Rodustry: original file (GPL-3.0).
// The ui lane's vectors for mindustry.ui's Styles and Fonts, and the generated Icon, Iconc and Tex.loadStyles: what each
// style is made of, what each icon draws, and what the content's icons become. Written to
// RODUSTRY_OUT/vectors/styles.json for tests/core/ui/Styles.spec.luau. Run it alone:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java
//
// The atlas and the fonts are made up. The file has their regions, [name, page, x, y, width, height, splits], and the
// fonts' text. Floats are written as their bits.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.g2d.TextureAtlas.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.style.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.ui.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsUiStyles{
    static java.util.Random r = new java.util.Random(51);
    static StringJoiner log = new StringJoiner(";");

    static class Tex2 extends Texture{
        final int page;
        Tex2(int page){
            this.page = page;
            width = 1024;
            height = 512;
        }
        @Override public boolean isDisposed(){ return false; }
    }
    static final Tex2[] pages = {new Tex2(0), new Tex2(1), new Tex2(2)};

    static class Blank extends Batch{
        @Override protected void draw(Texture texture, float[] vertices, int offset, int count){ log.add("vertices " + ((Tex2)texture).page + " " + bits(Arrays.copyOfRange(vertices, offset, offset + count))); }
        @Override protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            log.add("region " + ((Tex2)region.texture).page + " " + bits(region.u, region.v, region.u2, region.v2) + " " + bits(x, y, originX, originY, width, height, rotation) + " " + bits(Draw.getColor().r, Draw.getColor().g, Draw.getColor().b, Draw.getColor().a));
        }
        @Override protected void flush(){}
    }

    /**
     * Makes each region as it's first looked for, of its name alone: upstream's build writes Tex in the order that the disk
     * lists the sprites, so the order they're looked for isn't the same everywhere.
     */
    static class Atlas extends TextureAtlas{
        private final TreeMap<String, String> byName = new TreeMap<>();
        final ObjectSet<String> seen = new ObjectSet<>();
        /** The regions as JSON, once they're all made. */
        final Object made = new Object(){
            @Override public String toString(){ return "[\n" + String.join(",\n", byName.values()) + "\n]"; }
        };
        /** What this atlas doesn't have. It makes a region for any other name. */
        final ObjectSet<String> absent = new ObjectSet<>();
        Atlas(){
            find("error");
            error = super.find("error");
        }
        void make(String name){
            if(absent.contains(name) || !seen.add(name)) return;
            java.util.Random r = new java.util.Random(name.hashCode() * 31L + 51);
            // some of the content's icons aren't there, and some are on another page
            boolean icon = name.endsWith("-ui") || name.endsWith("-icon-medium");
            if(icon && r.nextInt(9) == 0) return;
            int page = name.equals("error") || icon && r.nextInt(5) == 0 ? 1 : 0;
            int x = r.nextInt(900), y = r.nextInt(400), w = 8 + r.nextInt(60), h = 8 + r.nextInt(60);
            AtlasRegion region = addRegion(name, new TextureRegion(pages[page], x, y, w, h));
            String splits = "null";
            if(name.equals("flat-down-base") || !icon && !name.equals("whiteui") && !name.equals("error") && !name.equals("logo") && r.nextInt(3) == 0){
                region.splits = new int[]{r.nextInt(4), r.nextInt(4), r.nextInt(4), r.nextInt(4)};
                splits = Arrays.toString(region.splits);
            }
            byName.put(name, "[" + str(name) + ", " + page + ", " + x + ", " + y + ", " + w + ", " + h + ", " + splits + "]");
        }
        @Override public boolean has(String name){
            make(name);
            return !absent.contains(name) && super.has(name);
        }
        @Override public AtlasRegion find(String name){
            make(name);
            return absent.contains(name) ? error : super.find(name);
        }
    }

    static String str(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char ch : s.toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static String bits(float... values){
        StringJoiner s = new StringJoiner(" ");
        for(float f : values) s.add(Integer.toUnsignedString(Float.floatToIntBits(f)));
        return s.toString();
    }

    static String fontFile(int size, boolean all){
        StringBuilder b = new StringBuilder("info face=\"F\" size=20 padding=0,0,0,0 spacing=1,1\ncommon lineHeight=" + size + " base=" + (size - 4) + " scaleW=256 scaleH=256 pages=1 packed=0\npage id=0 file=\"f.png\"\nchars count=9\n");
        for(char ch : (" abcxMFE" + Iconc.all).toCharArray()){
            // the small icons lack some, which show an F
            if(!all && ch > 200 && r.nextInt(10) == 0) continue;
            b.append("char id=").append((int)ch).append(" x=").append(r.nextInt(200)).append(" y=").append(r.nextInt(200)).append(" width=").append(3 + r.nextInt(30)).append(" height=").append(3 + r.nextInt(30))
                .append(" xoffset=").append(r.nextInt(5) - 2).append(" yoffset=").append(r.nextInt(6)).append(" xadvance=").append(4 + r.nextInt(9)).append(" page=0\n");
        }
        return b.toString();
    }

    static Font font(String text, int page){
        return new Font(new Font.FontData(new Fi(new File("fonts/f.fnt")){
            @Override public InputStream read(){ return new ByteArrayInputStream(text.getBytes(StandardCharsets.UTF_8)); }
        }, false), new TextureRegion(pages[page], 16, 32, 256, 256), true);
    }

    static final IdentityHashMap<Object, String> names = new IdentityHashMap<>();

    /** What a thing is called, or what it's made of. */
    static String value(Object v){
        if(v == null) return "-";
        if(names.containsKey(v)) return names.get(v);
        if(v instanceof Color) return "k" + bits(((Color)v).r, ((Color)v).g, ((Color)v).b, ((Color)v).a);
        if(v instanceof Float) return "f" + bits((Float)v);
        return "?";
    }

    static String drawable(Drawable d) throws Exception{
        Field tint = TextureRegionDrawable.class.getDeclaredField("tint");
        tint.setAccessible(true);
        String s = d.getClass().getSimpleName().isEmpty() ? d.getClass().getSuperclass().getSimpleName() : d.getClass().getSimpleName();
        s += " " + bits(d.getLeftWidth(), d.getRightWidth(), d.getTopHeight(), d.getBottomHeight(), d.getMinWidth(), d.getMinHeight());
        if(d instanceof TextureRegionDrawable) s += " " + value(tint.get(d)) + " " + bits(d.imageSize());
        log = new StringJoiner(";");
        Draw.color(1f, 0.5f, 0.25f, 0.75f);
        d.draw(10.5f, 20.25f, 100f, 60.5f);
        ((TransformDrawable)d).draw(10.5f, 20.25f, 50f, 30f, 100f, 60.5f, 0.75f, 1.25f, 30f);
        return s + ";" + log;
    }

    static List<Field> fields(Class<?> type){
        List<Field> all = new ArrayList<>();
        for(Class<?> c = type; c != Object.class; c = c.getSuperclass()) for(Field f : c.getDeclaredFields()) if(!Modifier.isStatic(f.getModifiers()) && !f.isSynthetic()) all.add(f);
        return all;
    }

    static String unicode(String name){
        return Fonts.getUnicode(name) + " " + Fonts.getUnicodeStr(name).length() + " " + Fonts.hasUnicodeStr(name);
    }

    static String teams(){
        StringJoiner s = new StringJoiner(", ", "[", "]");
        for(Team team : Team.baseTeams) s.add(str(team.emoji));
        return s.toString();
    }

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        Batch batch = Core.batch;
        TextureAtlas before = Core.atlas;
        Scene scene = Core.scene;
        Application app = Core.app;
        Graphics graphics = Core.graphics;
        AssetManager assets = Core.assets;
        arc.Files files = Core.files;
        GL20 gl = Core.gl, gl20 = Core.gl20;
        Core.batch = new Blank();
        Core.app = new MockApplication();
        Core.files = new MockFiles();
        Core.graphics = new MockGraphics(){
            @Override public int getBackBufferWidth(){ return 800; }
            @Override public int getBackBufferHeight(){ return 600; }
        };
        Core.gl = Core.gl20 = new MockGL20();
        try{
            java.nio.file.Files.write(dir.resolve("styles.json"), json().getBytes(StandardCharsets.UTF_8));
        }finally{
            Core.batch = batch;
            Core.atlas = before;
            Core.scene = scene;
            Core.app = app;
            Core.graphics = graphics;
            Core.assets = assets;
            Core.files = files;
            Core.gl = gl;
            Core.gl20 = gl20;
            Scl.setProduct(1f);
        }
    }

    static String json() throws Exception{
        r = new java.util.Random(51);
        names.clear();
        Scl.setProduct(1.25f);
        Atlas atlas = new Atlas();
        Core.atlas = atlas;
        Core.scene = new Scene();
        String small = fontFile(23, false), large = fontFile(30, true);
        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        out.add("\"small\": " + str(small)).add("\"large\": " + str(large));

        StringJoiner constants = new StringJoiner(",\n", "{\n", "\n}");
        for(Field f : Iconc.class.getFields()) if(f.getType() == char.class) constants.add(str(f.getName()) + ": " + (int)f.getChar(null));
        out.add("\"constants\": " + constants).add("\"all\": " + str(Iconc.all));
        StringJoiner codes = new StringJoiner(",\n", "{\n", "\n}");
        for(IntMap.Entry<String> e : Iconc.codeToName) codes.add(str(e.value) + ": [" + e.key + ", " + Iconc.codes.get(e.value) + "]");
        out.add("\"codes\": " + codes);

        // what is asked of FreeType
        StringJoiner asked = new StringJoiner(", ", "[", "]");
        Core.assets = new AssetManager(){
            @Override public synchronized <T> AssetDescriptor<T> load(String name, Class<T> type, AssetLoaderParameters<T> parameter){
                try{
                    Object p = parameter.getClass().getField("fontParameters").get(parameter);
                    StringJoiner s = new StringJoiner(", ", "[", "]");
                    s.add(str(name)).add(str((String)parameter.getClass().getField("fontFileName").get(parameter)));
                    s.add(p.getClass().getField("size").get(p) + "").add(p.getClass().getField("incremental").get(p) + "");
                    s.add(str((String)p.getClass().getField("characters").get(p)));
                    s.add(str(bits(p.getClass().getField("borderWidth").getFloat(p)))).add(p.getClass().getField("shadowOffsetY").get(p) + "");
                    s.add(str(value(p.getClass().getField("borderColor").get(p)))).add(str(value(p.getClass().getField("shadowColor").get(p))));
                    asked.add(s.toString());
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                return new AssetDescriptor<>(name, type, parameter);
            }
        };
        Fonts.loadFonts();
        out.add("\"asked\": " + asked);

        Fonts.def = font(small, 0);
        Fonts.outline = font(small, 0);
        Fonts.icon = font(large, 2);
        Fonts.iconLarge = font(large, 2);
        Fonts.tech = font(large, 0);
        Fonts.logic = font(small, 0);
        Fonts.monospace = font(small, 0);
        for(Field f : Fonts.class.getFields()) if(f.getType() == Font.class) names.put(f.get(null), "Fonts." + f.getName());

        Tex.load();
        for(Field f : Tex.class.getFields()) names.put(f.get(null), "Tex." + f.getName());
        Icon.load();
        StringJoiner icons = new StringJoiner(",\n", "{\n", "\n}");
        for(Field f : Icon.class.getFields()){
            if(f.getType() != TextureRegionDrawable.class) continue;
            names.put(f.get(null), "Icon." + f.getName());
            icons.add(str(f.getName()) + ": [" + str(drawable((Drawable)f.get(null))) + ", " + (Icon.icons.get(f.getName()) == f.get(null)) + "]");
        }
        out.add("\"icons\": " + icons).add("\"count\": " + Icon.icons.size);

        Styles.load();
        StringJoiner drawables = new StringJoiner(",\n", "{\n", "\n}"), styles = new StringJoiner(",\n", "{\n", "\n}");
        for(Field f : Styles.class.getFields()){
            if(f.getType() != Drawable.class) continue;
            names.put(f.get(null), "Styles." + f.getName());
            drawables.add(str(f.getName()) + ": " + str(drawable((Drawable)f.get(null))));
        }
        for(Field f : Styles.class.getFields()){
            if(f.getType() == Drawable.class) continue;
            names.put(f.get(null), "Styles." + f.getName());
            StringJoiner has = new StringJoiner(", ", "{", "}");
            for(Field g : fields(f.getType())){
                g.setAccessible(true);
                has.add(str(g.getName()) + ": " + str(value(g.get(f.get(null)))));
            }
            styles.add(str(f.getName()) + ": [" + str(f.getType().getSimpleName()) + ", " + has + "]");
        }
        out.add("\"drawables\": " + drawables).add("\"styles\": " + styles);

        Tex.loadStyles();
        StringJoiner defaults = new StringJoiner(", ", "{", "}");
        for(Field f : Styles.class.getFields()) if(f.getType() != Drawable.class && !defaults.toString().contains("\"" + f.getType().getSimpleName() + "\"") && Core.scene.hasStyle(f.getType()))
            defaults.add(str(f.getType().getSimpleName()) + ": " + str(value(Core.scene.getStyle(f.getType()))));
        out.add("\"defaults\": " + defaults);

        // the content's icons, headless and not. The names before are none's.
        String[] some = {"router", "copper", "alpha", "alphaaaa", "alphachan", "spawn", "sharded", "none", "power"};
        StringJoiner given = new StringJoiner(",\n", "[\n", "\n]");
        StringJoiner line = new StringJoiner(", ", "[", "]");
        for(String s : some) line.add(str(unicode(s)));
        given.add(line.toString());
        Fonts.loadContentIconsHeadless();
        line = new StringJoiner(", ", "[", "]");
        for(String s : some) line.add(str(unicode(s)));
        given.add(line.toString()).add(teams());
        for(String name : new String[]{"unicodeIcons", "stringIcons"}){
            Field f = Fonts.class.getDeclaredField(name);
            f.setAccessible(true);
            Object map = f.get(null);
            map.getClass().getMethod("clear").invoke(map);
        }
        Fonts.loadContentIcons();
        line = new StringJoiner(", ", "[", "]");
        for(String s : some) line.add(str(unicode(s)));
        given.add(line.toString()).add(teams());
        out.add("\"content\": " + given);
        StringJoiner format = new StringJoiner(",\n", "[\n", "\n]");
        for(String f : new String[]{"none", ":power:", "a :router: b :copper: c", ":nothing: x", "x:play", "::power::", ":alphachan:!", "a:power:b:router:c:"}) format.add("[" + str(f) + ", " + str(mindustry.core.UI.formatIcons(f)) + "]");
        out.add("\"format\": " + format);
        StringJoiner glyphs = new StringJoiner(",\n", "[\n", "\n]");
        for(int c = 62900; c < 63900; c++){
            Font.Glyph g = Fonts.def.getData().getGlyph((char)c), o = Fonts.outline.getData().getGlyph((char)c);
            if(g == null || !g.fixedWidth) continue;
            glyphs.add("[" + c + ", " + str(g.id + " " + g.srcX + " " + g.srcY + " " + g.width + " " + g.height + " " + g.xoffset + " " + g.yoffset + " " + g.xadvance + " " + g.page + " " + (g == o) + " " + bits(g.u, g.v, g.u2, g.v2)) + ", " + str(Fonts.unicodeToName(c)) + "]");
        }
        out.add("\"glyphs\": " + glyphs);
        out.add("\"unicodeToName\": [" + str(Fonts.unicodeToName(Iconc.power) + "") + ", " + str(Fonts.unicodeToName(5) + "") + "]");
        StringJoiner largeIcons = new StringJoiner(",\n", "{\n", "\n}");
        for(String s : new String[]{"power", "play", "chartBar", "nothing-ui", "router", "logo"}){
            TextureRegion region = Fonts.getLargeIcon(s);
            largeIcons.add(str(s) + ": " + str(((Tex2)region.texture).page + " " + bits(region.u, region.v, region.u2, region.v2) + " " + region.width + " " + region.height + " " + (region == Fonts.getLargeIcon(s))));
        }
        out.add("\"largeIcons\": " + largeIcons);
        out.add("\"regions\": " + atlas.made);
        return out.toString();
    }
}
