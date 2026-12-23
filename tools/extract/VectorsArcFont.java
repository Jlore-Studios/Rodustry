// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for arc.graphics.g2d's Font, GlyphLayout and FontCache: font files made at random, some broken,
// and scripts of random calls on each font. Written to RODUSTRY_OUT/vectors/fonts.json for
// tests/core/arc/graphics/g2d/Font.spec.luau. Run it alone:
// RODUSTRY_OUT=/tmp/v sh tools/upstream-test.sh tools/extract/VectorsArcFont.java
//
// {"classes": [...], "empty": an empty FontData, "broken": [[text, flip, message]], "fonts": [[text, flip, data, integer, regions, glyphs, steps]]}. A region is
// [texture width, height, x, y, width, height] and, for an atlas', [offsetX, offsetY, packed and original sizes]. A step is
// [op, text, floats as bits, ints, what it gave]. Floats are their bits.
package rodustry;

import arc.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.g2d.Font.*;
import arc.graphics.g2d.GlyphLayout.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import arc.util.pooling.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.Field;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsArcFont{
    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);

        Batch batch = Core.batch;
        GL20 gl = Core.gl, gl20 = Core.gl20;
        Core.gl = Core.gl20 = new MockGL20();
        Core.batch = new Recorder();
        try{
            java.nio.file.Files.write(dir.resolve("fonts.json"), ("{\"classes\": " + classes() + ",\n\"empty\": " + str(data(new FontData())) + ",\n\"broken\": " + broken() + ",\n\"fonts\": " + fonts() + "}\n").getBytes(StandardCharsets.UTF_8));
        }finally{
            Core.batch = batch;
            Core.gl = gl;
            Core.gl20 = gl20;
        }
    }

    static final class Tex extends Texture{
        final int id;
        Tex(int id, int width, int height){
            this.id = id;
            this.width = width;
            this.height = height;
        }
        @Override public boolean isDisposed(){ return false; }
    }

    static StringJoiner log = new StringJoiner(";");

    static class Recorder extends Batch{
        @Override protected void draw(Texture texture, float[] v, int offset, int count){ log.add("q" + ((Tex)texture).id + " " + count + " " + hash(v, offset, count)); }
        @Override protected void draw(TextureRegion t, float x, float y, float originX, float originY, float width, float height, float rotation){}
        @Override protected void flush(){}
    }

    static final java.util.Random r = new java.util.Random(92);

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

    static String list(float... values){
        return "[" + String.join(", ", bits(values).split(" ")) + "]";
    }

    static int hash(float[] v, int offset, int count){
        int h = 1;
        for(int i = offset; i < offset + count; i++) h = 31 * h + Float.floatToIntBits(v[i]);
        return h;
    }

    static final String alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,-[]#!\u00e9\u65e5\uf15c\ud83d\ude00";

    /** A font file. pages is how many images it says it has. */
    static String fnt(int pages){
        String end = r.nextInt(6) == 0 ? "\r\n" : "\n";
        StringBuilder b = new StringBuilder();
        b.append("info face=\"Some Font\" size=").append(r.nextInt(40)).append(" bold=0 padding=").append(r.nextInt(4)).append(',').append(r.nextInt(4)).append(',').append(r.nextInt(4)).append(',').append(r.nextInt(4)).append(" spacing=1,1").append(end);
        b.append("common lineHeight=").append(12 + r.nextInt(30)).append(" base=").append(8 + r.nextInt(20)).append(" scaleW=256 scaleH=256");
        if(pages > 1 || r.nextInt(3) != 0) b.append(" pages=").append(pages).append(" packed=0");
        b.append(end);
        for(int i = 0; i < pages; i++){
            String quote = r.nextInt(4) == 0 ? "" : "\"";
            b.append("page ").append(r.nextInt(5) == 0 ? "" : "id=" + i + " ").append("file=").append(quote).append(r.nextInt(4) == 0 ? "sub\\" : "").append("font_").append(i).append(".png").append(quote).append(end);
        }
        b.append("chars count=80").append(end);
        // fewer letters at times, so the sizes that look for some find others
        int odds = r.nextInt(5), kept = 0;
        List<Integer> ids = new ArrayList<>();
        for(char ch : (odds == 4 ? "0123456789.,-[]#!qtfgjk\u00e9" : alphabet).toCharArray()) if(odds == 0 ? r.nextInt(6) == 0 : odds != 1 || r.nextInt(4) != 0) ids.add((int)ch);
        if(ids.isEmpty()) ids.add((int)'q');
        if(r.nextInt(4) != 0) ids.add(32);
        if(r.nextInt(4) == 0) ids.add(r.nextInt(2) == 0 ? 0 : -1);
        if(r.nextInt(4) == 0) ids.add(70000);
        if(r.nextInt(4) == 0) ids.add(10);
        if(r.nextInt(3) == 0) ids.add(65535);
        for(int id : ids){
            boolean blank = id == 32 ? r.nextInt(3) != 0 : kept++ > 0 && r.nextInt(12) == 0;
            b.append("char id=").append(id).append("   x=").append(r.nextInt(200)).append("  y=").append(r.nextInt(200)).append(" width=").append(blank ? 0 : 3 + r.nextInt(20)).append(" height=").append(blank ? 0 : 3 + r.nextInt(24))
                .append(" xoffset=").append(r.nextInt(7) - 3).append(" yoffset=").append(r.nextInt(12) - 2).append(" xadvance=").append(3 + r.nextInt(20));
            if(pages > 1 || r.nextInt(8) != 0) b.append(" page=").append(r.nextInt(pages)).append(" chnl=0");
            else if(r.nextInt(2) == 0) b.append(" page=none");
            b.append(end);
        }
        if(r.nextInt(5) != 0){
            b.append("kernings count=60").append(end);
            for(int i = 0; i < 90; i++) b.append("kerning first=").append(r.nextInt(30) == 0 ? 70000 : ids.get(r.nextInt(ids.size()))).append(" second=").append(r.nextInt(30) == 0 ? -4 : (int)alphabet.charAt(r.nextInt(alphabet.length()))).append(" amount=").append(r.nextInt(20) == 0 ? 150 : r.nextInt(9) - 5).append(end);
            if(r.nextInt(3) == 0) b.append("other").append(end).append("kerning first=97 second=97 amount=99").append(end);
        }
        return b.toString();
    }

    static Fi file(String text){
        return new Fi(new File("fonts/f.fnt")){
            @Override public InputStream read(){ return new ByteArrayInputStream(text.getBytes(StandardCharsets.UTF_8)); }
        };
    }

    static String data(FontData d){
        StringJoiner s = new StringJoiner(" ");
        s.add(bits(d.padTop, d.padRight, d.padBottom, d.padLeft, d.lineHeight, d.capHeight, d.ascent, d.descent, d.down, d.blankLineScale, d.scaleX, d.scaleY, d.cursorX, d.spaceXadvance, d.xHeight));
        s.add(d.flipped + "").add(d.markupEnabled + "").add(d.missingGlyph == null ? "none" : d.missingGlyph.id + "").add(d.imagePaths == null ? "none" : String.join(",", d.imagePaths));
        return s.toString();
    }

    static String glyph(Glyph g){
        int kerned = 1;
        for(char ch : alphabet.toCharArray()) kerned = 31 * kerned + g.getKerning(ch);
        return g.id + " " + g.srcX + " " + g.srcY + " " + g.width + " " + g.height + " " + g.xoffset + " " + g.yoffset + " " + g.xadvance + " " + g.page + " " + g.fixedWidth + " " + kerned + " " + bits(g.u, g.v, g.u2, g.v2);
    }

    static String glyphs(FontData d){
        StringJoiner s = new StringJoiner(", ", "[", "]");
        for(Glyph[] page : d.glyphs) if(page != null) for(Glyph g : page) if(g != null) s.add(str(glyph(g)));
        if(d.missingGlyph != null) s.add(str(glyph(d.missingGlyph)));
        return s.toString();
    }

    /** What the port describes to Class.luau: [name, kind, what it extends, what it implements, whether new() takes nothing]. */
    static String classes(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(Class<?> c : new Class<?>[]{arc.graphics.g2d.Font.class, FontCache.class, GlyphLayout.class}){
            boolean make = false;
            for(java.lang.reflect.Constructor<?> made : c.getDeclaredConstructors()) make |= made.getParameterCount() == 0;
            StringJoiner interfaces = new StringJoiner(", ", "[", "]");
            for(Class<?> i : c.getInterfaces()) interfaces.add(str(i.getName()));
            out.add("[" + str(c.getName()) + ", \"class\", " + (c.getSuperclass() == Object.class ? "null" : str(c.getSuperclass().getName())) + ", " + interfaces + ", " + make + "]");
        }
        return out.toString();
    }

    static String broken(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 104; i++){
            String text = fnt(1 + r.nextInt(2)).replace("\r", "");
            List<String> lines = new ArrayList<>(List.of(text.split("\n")));
            int last = lines.size() - 1;
            int ch = 0;
            while(!lines.get(ch).startsWith("char ")) ch++;
            switch(i % 26){
                case 0: lines.clear(); break;
                case 1: lines.set(0, lines.get(0).replace("padding=", "pad=")); break;
                case 2: lines.set(0, lines.get(0).replaceAll("padding=\\S+", "padding=1,2,3")); break;
                case 3: lines.set(0, lines.get(0).replaceAll("padding=\\S+", "padding=1,x,3,4")); break;
                case 4: lines.set(0, "info"); break;
                case 5: lines.set(0, "info padding=1,2,3,4"); break;
                case 6: lines = lines.subList(0, 1); break;
                case 7: lines.set(1, "common lineHeight=3"); break;
                case 8: lines.set(1, lines.get(1).replace("lineHeight", "height")); break;
                case 9: lines.set(1, lines.get(1).replace("base", "bass")); break;
                case 10: lines.set(1, "common lineHeight=20 base=1.5 a b"); break;
                case 11: lines.set(1, "common lineHeight=20 base=15 a b pages=many"); break;
                case 12: lines.set(1, "common lineHeight=20 base=15 a b pages=4"); lines = lines.subList(0, 4); break;
                case 13: lines.set(2, "page id=1 file=\"a.png\""); break;
                case 14: lines.set(2, "page id=99999999999 file=\"a.png\""); break;
                case 15: lines.set(2, "page id=0"); break;
                case 16: lines.set(2, "page id=0 file=\"\""); break;
                case 17: lines.set(2, "page id=0 file=a.png file=\"\" id=x"); break;
                case 18: lines.set(ch, "char id=97 x=1 y=2 width=3"); break;
                case 19: lines.set(ch, lines.get(ch).replaceAll("xadvance=\\d+", "xadvance=1.5")); break;
                case 20: lines.set(last, "kerning first=97"); lines.add(ch + 1, "kernings count=1"); lines.add(ch + 2, "kerning first=97 second=x amount=1"); break;
                case 21: lines = lines.subList(0, ch); break;
                case 22: for(int k = ch; k <= last; k++) lines.set(k, lines.get(k).replaceAll("(width|height)=\\d+", "$1=0")); break;
                case 23: lines.set(1, "common lineHeight=20 base=15 a b pages=-3"); break;
                case 25: lines.set(1, "common lineHeight=20 base=15"); break;
                case 24: lines.set(0, "info padding=1,2,3,4,5 a"); break;
            }
            String broken = String.join("\n", lines);
            boolean flip = r.nextInt(3) == 0;
            String got;
            try{
                FontData d = new FontData(file(broken), flip);
                got = data(d) + " " + glyphs(d);
            }catch(ArcRuntimeException e){
                got = "ArcRuntimeException: " + e.getMessage();
            }
            out.add("[" + str(broken) + ", " + flip + ", " + str(got) + "]");
        }
        return out.toString();
    }

    static final String[] tags = {"[", "[", "[[", "[]", "[red]", "[accent]", "[sky]", "[nothing]", "[#ff8040]", "[#f]", "[#ff804080]", "[#ff80408]", "[#]", "[#xyz]", "[#12", "]", "[]", "[#ABCDEF]", "[royal", "[white]", "[[red]", "[[]", "[[#ff0000]"};

    static String text(){
        StringBuilder b = new StringBuilder();
        int words = r.nextInt(12) == 0 ? 0 : 1 + r.nextInt(9);
        for(int i = 0; i < words; i++){
            if(r.nextInt(5) == 0) b.append(tags[r.nextInt(tags.length)]);
            int n = r.nextInt(8);
            for(int k = 0; k < n; k++) b.append(r.nextInt(40) == 0 ? '~' : alphabet.charAt(r.nextInt(r.nextInt(5) == 0 ? alphabet.length() : 26)));
            switch(r.nextInt(12)){ case 0: b.append('\n'); break; case 1: b.append("\n\n"); break; case 2: b.append("   "); break; case 3: b.append('\t'); break; case 4: break; case 5: b.append('-'); break; default: b.append(' '); }
        }
        return b.toString();
    }

    static final String[] ops = {"set3", "set6", "set6", "set6", "set6", "set6", "set6", "set9", "set9", "set9", "set9", "ignore", "resetLayout", "scale1", "scale2", "scaleBy", "lineHeight", "markup", "markup", "breaks", "missing", "fixed", "blank", "info",
        "add3", "add6", "add8", "add9", "text3", "text6", "text8", "text9", "addLayout", "textLayout", "translate", "translate", "position", "rotate", "tint", "tint", "retint", "slide", "alphas", "colorsFloat", "colorsColor", "colors4", "colorsRange", "colorsRange", "colorsRangeFloat",
        "cacheColor", "cacheColor4", "clear", "draw", "drawAlpha", "drawRange", "drawRange", "integer", "font3", "font4", "font6", "font7", "font8", "font9", "fontLayout", "fontColor", "fontColor4", "page", "newCache", "indexOf", "fontInteger"};
    static final int[] haligns = {Align.left, Align.left, Align.center, Align.right, Align.topRight, Align.bottomLeft, Align.center | Align.left};
    static final String[] truncates = {null, "", ".", "...", "abc", "\n"};

    static String layout(GlyphLayout l){
        StringBuilder s = new StringBuilder(bits(l.width, l.height)).append(' ').append(l.ignoreMarkup);
        for(GlyphRun run : l.runs){
            s.append(" / ").append(bits(run.x, run.y, run.width)).append(' ').append(run.color).append(' ').append(run.glyphs.size).append(' ').append(run.xAdvances.size);
            int ids = 1;
            for(Glyph g : run.glyphs) ids = 31 * ids + g.id;
            s.append(' ').append(ids).append(' ').append(hash(run.xAdvances.items, 0, run.xAdvances.size));
        }
        return s.append(" = ").append(l).toString();
    }

    static String cache(FontCache c, int pages) throws Exception{
        StringBuilder s = new StringBuilder(bits(c.getX(), c.getY())).append(' ').append(c.getColor()).append(' ').append(c.usesIntegerPositions()).append(' ').append(c.getLayouts().size);
        Field f = FontCache.class.getDeclaredField("idx");
        f.setAccessible(true);
        int n = ((int[])f.get(c)).length;
        for(int i = 0; i < n; i++){
            float[] v = c.getVertices(i);
            s.append(" / ").append(c.getVertexCount(i)).append(' ').append(v == null ? "none" : v.length + " " + hash(v, 0, v.length));
        }
        return s.toString();
    }

    static String fonts() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Field typePools = Pools.class.getDeclaredField("typePools");
        typePools.setAccessible(true);
        for(int i = 0; i < 60; i++){
            ((ObjectMap<?, ?>)typePools.get(null)).clear();
            int pages = i % 3 == 0 ? 2 + r.nextInt(2) : 1;
            String source = fnt(pages);
            boolean flip = r.nextInt(4) == 0, integer = r.nextInt(2) == 0;
            FontData data = new FontData(file(source), flip);
            String loaded = data(data);
            Seq<TextureRegion> regions = new Seq<>();
            StringJoiner told = new StringJoiner(", ", "[", "]");
            int[] sizes = {64, 128, 200, 256, 300, 512};
            for(int p = 0; p < pages; p++){
                int w = sizes[r.nextInt(6)], h = sizes[r.nextInt(6)];
                int[] at = {w, h, r.nextInt(20), r.nextInt(20), 40 + r.nextInt(200), 40 + r.nextInt(200)};
                String more = "";
                if(r.nextInt(2) == 0){
                    TextureAtlas.AtlasRegion region = new TextureAtlas.AtlasRegion(new Tex(p, w, h), at[2], at[3], at[4], at[5]);
                    region.offsetX = r.nextInt(3) * (r.nextInt(2) == 0 ? 7 : 6.5f);
                    region.offsetY = r.nextInt(6);
                    region.packedWidth = at[4];
                    region.packedHeight = at[5];
                    region.originalWidth = at[4] + r.nextInt(20);
                    region.originalHeight = at[5] + r.nextInt(30);
                    regions.add(region);
                    more = ", " + bits(region.offsetX) + ", " + bits(region.offsetY) + ", " + region.packedWidth + ", " + region.packedHeight + ", " + region.originalWidth + ", " + region.originalHeight;
                }else{
                    regions.add(new TextureRegion(new Tex(p, w, h), at[2], at[3], at[4], at[5]));
                }
                String s = Arrays.toString(at);
                told.add(s.substring(0, s.length() - 1) + more + "]");
            }
            arc.graphics.g2d.Font font = pages == 1 && i % 2 == 0 ? new arc.graphics.g2d.Font(data, regions.first(), integer) : new arc.graphics.g2d.Font(data, regions, integer);
            String glyphs = glyphs(data);
            out.add("[" + str(source) + ", " + flip + ", " + str(loaded) + ", " + integer + ", " + told + ", " + glyphs + ",\n" + steps(font, i % 4 != 0) + "]");
        }
        return out.toString();
    }

    static String steps(arc.graphics.g2d.Font font, boolean markup) throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        FontData data = font.getData();
        data.markupEnabled = markup;
        FontCache[] caches = {font.getCache(), new FontCache(font, true)};
        GlyphLayout layout = new GlyphLayout();
        for(int step = 0; step < 70; step++){
            String op = ops[r.nextInt(ops.length)], text = text();
            float[] a = {r.nextFloat() * 300 - 100, r.nextFloat() * 300 - 100, r.nextInt(8) == 0 ? 0 : r.nextFloat() * 250, r.nextFloat(), r.nextFloat(), r.nextFloat(), r.nextFloat()};
            int[] n = {r.nextInt(9), r.nextInt(haligns.length), r.nextInt(truncates.length), 0, 0, r.nextInt(2)};
            n[3] = r.nextInt(3) == 0 ? 0 : r.nextInt(text.length() + 1);
            n[4] = r.nextInt(3) == 0 ? text.length() : n[3] + r.nextInt(text.length() - n[3] + 1);
            boolean x = n[0] < 5;
            FontCache c = caches[n[5]];
            if(op.contains("Range")){
                int count = 0;
                Field f = FontCache.class.getDeclaredField("idx");
                f.setAccessible(true);
                for(int k : (int[])f.get(c)) count += k / 24;
                n[3] = r.nextInt(count + 1);
                n[4] = n[3] + r.nextInt(count - n[3] + 1);
            }
            int halign = haligns[n[1]], start = n[3], end = n[4];
            String cut = truncates[n[2]];
            Color color = new Color(a[3], a[4], a[5], a[6]);
            log = new StringJoiner(";");
            String result = "", failed = "";
            GlyphLayout made = null;
            try{
                switch(op){
                    case "set3": layout.setText(font, text); break;
                    case "set6": layout.setText(font, text, color, a[2], halign, n[0] < 7); break;
                    case "set9": layout.setText(font, text, start, end, color, a[2], halign, x, cut); break;
                    case "ignore": layout.ignoreMarkup = x; break;
                    case "resetLayout": layout.reset(); break;
                    case "scale1": data.setScale(0.5f + a[3]); break;
                    case "scale2": data.setScale(0.5f + a[3], 0.5f + a[4]); break;
                    case "scaleBy": data.scale(a[3] / 4f); break;
                    case "lineHeight": data.setLineHeight(10f + a[3] * 20f); break;
                    case "markup": data.markupEnabled = n[0] < 7; break;
                    case "breaks": data.breakChars = x ? new char[]{'-', ','} : null; break;
                    case "missing": data.missingGlyph = x ? data.getFirstGlyph() : null; break;
                    case "fixed": if(n[0] < 3) font.setFixedWidthGlyphs("0123456789" + text); break;
                    case "blank": data.blankLineScale = a[3]; break;
                    case "info": result = bits(font.getScaleX(), font.getScaleY(), font.getLineHeight(), font.getSpaceXadvance(), font.getXHeight(), font.getCapHeight(), font.getAscent(), font.getDescent()) + " " + font.isFlipped() + " " + font.usesIntegerPositions() + " " + font.ownsTexture() + " " + font.isDisposed() + " " + font + " " + data.hasGlyph('q') + " " + data.hasGlyph('~') + " " + font.getColor(); break;
                    case "add3": made = c.addText(text, a[0], a[1]); break;
                    case "add6": made = c.addText(text, a[0], a[1], a[2], halign, x); break;
                    case "add8": made = c.addText(text, a[0], a[1], start, end, a[2], halign, x); break;
                    case "add9": made = c.addText(text, a[0], a[1], start, end, a[2], halign, x, cut); break;
                    case "text3": made = c.setText(text, a[0], a[1]); break;
                    case "text6": made = c.setText(text, a[0], a[1], a[2], halign, x); break;
                    case "text8": made = c.setText(text, a[0], a[1], start, end, a[2], halign, x); break;
                    case "text9": made = c.setText(text, a[0], a[1], start, end, a[2], halign, x, cut); break;
                    case "addLayout": c.addText(layout, a[0], a[1]); break;
                    case "textLayout": c.setText(layout, a[0], a[1]); break;
                    case "translate": c.translate(a[0], a[1]); break;
                    case "position": c.setPosition(a[0], a[1]); break;
                    case "rotate": c.setRotation(a[2], a[0], a[1]); break;
                    case "tint": c.tint(x ? color : Color.white); break;
                    case "retint": c.tint(color); c.setColors(Color.white); c.tint(color); break;
                    case "slide": if(x) c.translate(0f, a[1]); else c.translate(a[0], 0f); break;
                    case "alphas": c.setAlphas(a[3]); break;
                    case "colorsFloat": c.setColors(color.toFloatBits()); break;
                    case "colorsColor": c.setColors(color); break;
                    case "colors4": c.setColors(a[3], a[4], a[5], a[6]); break;
                    case "colorsRange": c.setColors(color, start, end); break;
                    case "colorsRangeFloat": c.setColors(color.toFloatBits(), start, end); break;
                    case "cacheColor": c.setColor(color); break;
                    case "cacheColor4": c.setColor(a[3], a[4], a[5], a[6]); break;
                    case "clear": c.clear(); break;
                    case "draw": c.draw(); break;
                    case "drawAlpha": c.draw(x ? a[3] : 1f); break;
                    case "drawRange": if(c.getVertices(0) != null) c.draw(start, end); break;
                    case "integer": c.setUseIntegerPositions(x); break;
                    case "font3": made = font.draw(text, a[0], a[1]); break;
                    case "font4": made = font.draw(text, a[0], a[1], halign); break;
                    case "font6": made = font.draw(text, a[0], a[1], a[2], halign, x); break;
                    case "font7": made = font.draw(text, a[0], a[1], color, 0.5f + a[3], x, halign); break;
                    case "font8": made = font.draw(text, a[0], a[1], start, end, a[2], halign, x); break;
                    case "font9": made = font.draw(text, a[0], a[1], start, end, a[2], halign, x, cut); break;
                    case "fontLayout": font.draw(layout, a[0], a[1]); break;
                    case "fontColor": font.setColor(color); break;
                    case "fontColor4": font.setColor(a[3], a[4], a[5], a[6]); break;
                    case "fontInteger": font.setUseIntegerPositions(x); break;
                    // a page more than the caches were made for
                    case "page": if(font.getRegions().size < 4 && n[0] == 0) font.getRegions().add(new TextureRegion(new Tex(font.getRegions().size, 64, 64))); break;
                    case "newCache": caches[1] = x ? new FontCache(font) : new FontCache(font, n[0] == 7); break;
                    case "indexOf":{
                        java.lang.reflect.Method m = arc.graphics.g2d.Font.class.getDeclaredMethod("indexOf", CharSequence.class, char.class, int.class);
                        m.setAccessible(true);
                        result = m.invoke(null, text, 'e', start) + "";
                        break;
                    }
                }
            }catch(IllegalStateException | IndexOutOfBoundsException | NullPointerException | NegativeArraySizeException e){
                failed = "failed";
            }
            if(made != null) result = layout(made);
            else if(op.startsWith("set") || op.equals("ignore") || op.equals("resetLayout")) result = layout(layout);
            result += "|" + failed + "|" + log + "|" + cache(caches[0], 0) + "|" + cache(caches[1], 0) + "|" + Pools.get(GlyphRun.class, GlyphRun::new).getFree() + " " + Pools.get(GlyphLayout.class, GlyphLayout::new).getFree() + " " + Pools.get(Color.class, Color::new).getFree();
            if(op.contains("cale") || op.equals("fixed") || op.equals("lineHeight") || op.equals("font7")) result += "|" + data(data) + " " + (op.equals("fixed") ? glyphs(data).hashCode() : 0);
            out.add("[" + str(op) + ", " + str(text) + ", " + list(a) + ", " + Arrays.toString(n) + ", " + str(result) + "]");
        }
        return out.toString();
    }
}
