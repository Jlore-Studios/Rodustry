// Rodustry: original file (GPL-3.0).
// The view lane's test vectors for what its second reading of arc.scene and arc.graphics found (docs/lanes/view.md, 14),
// written to RODUSTRY_OUT/vectors/reading.json for tests/core/arc/Reading.spec.luau:
//
// {font: a font's file, areas: [[height, steps]], pngs: [[the file, what is read]], widths: [[scale, a text's width]],
// layouts: [[text, start, end, width or error]], frames: [[an action's numbers, each frame's]], fills: [[x, width]],
// others: {name: answer}}. Floats are their bits. A step of an area is [op, argument, state], and a state [cursorLine,
// firstLineShowing, linesShowing, getCursorY(), what was drawn].
package rodustry;

import arc.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.g2d.Font.*;
import arc.graphics.g2d.TextureAtlas.*;
import arc.input.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.actions.*;
import arc.scene.event.*;
import arc.scene.style.*;
import arc.scene.ui.*;
import arc.scene.ui.TextField.*;
import arc.scene.ui.layout.*;
import arc.scene.utils.*;
import arc.util.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.nio.file.Paths;
import java.util.*;
import java.util.zip.*;

public class VectorsViewReading{
    static StringJoiner log = new StringJoiner(";");

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);

        Application app = Core.app;
        Graphics graphics = Core.graphics;
        Input input = Core.input;
        Scene scene = Core.scene;
        Batch batch = Core.batch;
        TextureAtlas atlas = Core.atlas;
        GL20 gl = Core.gl, gl20 = Core.gl20;
        Core.app = new MockApplication();
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return 800; }
            @Override public int getHeight(){ return 600; }
            @Override public int getBackBufferWidth(){ return 800; }
            @Override public int getBackBufferHeight(){ return 600; }
        };
        Core.input = new MockInput();
        Core.batch = new Batch(){
            @Override protected void draw(Texture texture, float[] vertices, int offset, int count){}
            @Override protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){}
            @Override protected void flush(){}
        };
        Core.gl = Core.gl20 = new MockGL20();
        Core.atlas = TextureAtlas.blankAtlas();
        arc.util.Timer.instance().stop();
        try{
            String text = "{\"font\": " + str(fontText()) + ",\n\"areas\": " + areas() + ",\n\"pngs\": " + pngs() + ",\n\"widths\": " + widths()
                + ",\n\"layouts\": " + layouts() + ",\n\"frames\": " + frames() + ",\n\"fills\": " + fills() + ",\n\"others\": " + others() + "}\n";
            java.nio.file.Files.write(dir.resolve("reading.json"), text.getBytes(StandardCharsets.UTF_8));
        }finally{
            arc.util.Timer.instance().start();
            Core.app = app;
            Core.graphics = graphics;
            Core.input = input;
            Core.scene = scene;
            Core.batch = batch;
            Core.atlas = atlas;
            Core.gl = gl;
            Core.gl20 = gl20;
        }
    }

    static String str(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char c : s.toCharArray()) b.append(c == '"' || c == '\\' ? "\\" + c : c < ' ' ? String.format("\\u%04x", (int)c) : "" + c);
        return b.append('"').toString();
    }

    static String bits(float... values){
        StringJoiner out = new StringJoiner(" ");
        for(float v : values) out.add(Integer.toUnsignedString(Float.floatToIntBits(v)));
        return out.toString();
    }

    interface Job{ String run() throws Exception; }

    /** What a job answers, or the exception that ends it. */
    static String answer(Job job){
        try{
            return job.run();
        }catch(Exception e){
            return e.getClass().getSimpleName() + (e instanceof NullPointerException ? "" : ": " + e.getMessage());
        }
    }

    static final String letters = " abcdefghijxyz0123456789()\u2022";

    static String fontText(){
        StringBuilder b = new StringBuilder("info face=\"Font\" size=20 padding=0,0,0,0 spacing=1,1\ncommon lineHeight=24 base=20 scaleW=256 scaleH=256 pages=1 packed=0\npage id=0 file=\"font.png\"\nchars count=" + letters.length() + "\n");
        for(char c : letters.toCharArray()){
            int size = c == ' ' ? 0 : 5;
            b.append("char id=").append((int)c).append(" x=0 y=0 width=").append(size).append(" height=").append(size * 2).append(" xoffset=1 yoffset=2 xadvance=7 page=0\n");
        }
        return b.append("kernings count=0\n").toString();
    }

    static final class Tex extends Texture{
        Tex(int width, int height){
            this.width = width;
            this.height = height;
        }
        boolean gone;
        @Override public boolean isDisposed(){ return gone; }
        @Override public void dispose(){ gone = true; }
        @Override public void setFilter(TextureFilter a, TextureFilter b){}
        @Override public void setWrap(TextureWrap a, TextureWrap b){}
    }

    /** A font that says which part of a text it draws, and where. */
    static class Told extends Font{
        Told(FontData data){
            super(data, new TextureRegion(new Tex(256, 256)), true);
        }

        @Override
        public GlyphLayout draw(CharSequence str, float x, float y, int start, int end, float targetWidth, int halign, boolean wrap){
            log.add("text " + str.subSequence(start, end) + " " + bits(x, y));
            return super.draw(str, x, y, start, end, targetWidth, halign, wrap);
        }
    }

    static Font font(){
        return new Told(new FontData(new Fi(new File("fonts/font.fnt")){
            @Override public InputStream read(){ return new ByteArrayInputStream(fontText().getBytes(StandardCharsets.UTF_8)); }
        }, false));
    }

    static Drawable told(String name){
        return new BaseDrawable(){
            @Override public void draw(float x, float y, float width, float height){ log.add(name + " " + bits(x, y, width, height)); }
        };
    }

    // An area that shows no line. Each time it looks for its cursor's, Java counts through two billion lines, a second's work.

    static final Object[][] plays = {
        // typed into, moved in, made taller than its first line and its last
        {20f, "type", "a", "type", "b", "draw", "", "type", "\n", "draw", "", "type", "c", "draw", "", "key", "up", "draw", "", "key", "down", "draw", ""},
        // appended to; of a height below nothing's
        {10f, "append", "aa\nbb", "draw", "", "select", "0 4", "draw", ""},
        {-5f, "append", "aa\nbb\ncc", "draw", "", "select", "1 7", "draw", ""},
        // short once its text is there: up from the first line, down from another
        {60f, "append", "a\nb\nc\nd\ne", "draw", "", "height", "20", "type", "x", "draw", "", "touch", "2 5", "draw", ""},
        {60f, "append", "a\nb\nc\nd\ne", "draw", "", "height", "-30", "key", "up", "draw", "", "key", "up", "draw", ""},
        {60f, "append", "a\nb\nc\nd\ne", "draw", "", "height", "-30", "select", "0 0", "type", "x", "draw", "", "key", "down", "draw", ""},
        // tall again
        {20f, "append", "aa\nbb", "draw", "", "height", "130", "type", "c", "draw", ""},
        {20f, "append", "aa\nbb\ncc\ndd", "draw", "", "height", "60", "type", "c", "draw", ""},
        // one that shows lines
        {60f, "append", "a\nb\nc\nd\ne", "draw", "", "key", "up", "key", "up", "key", "up", "draw", "", "key", "down", "key", "down", "draw", ""},
    };

    static String areas(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(Object[] play : plays){
            Scene scene = Core.scene = new Scene();
            TextFieldStyle style = new TextFieldStyle();
            style.font = font();
            style.fontColor = Color.white;
            style.cursor = told("cursor");
            style.selection = told("selection");
            TextArea area = new TextArea("", style);
            scene.add(area);
            area.setBounds(10, 20, 200, (Float)play[0]);
            scene.setKeyboardFocus(area);
            StringJoiner steps = new StringJoiner(",\n  ", "[", "]");
            for(int i = 1; i < play.length; i += 2){
                String op = (String)play[i], with = (String)play[i + 1];
                log = new StringJoiner(";");
                String failed = answer(() -> {
                    switch(op){
                        case "type" -> scene.keyTyped(with.charAt(0));
                        case "append" -> area.appendText(with);
                        case "height" -> area.setHeight(Float.parseFloat(with));
                        case "key" -> {
                            scene.keyDown(with.equals("up") ? KeyCode.up : KeyCode.down);
                            scene.keyUp(with.equals("up") ? KeyCode.up : KeyCode.down);
                        }
                        case "select" -> area.setSelection(Integer.parseInt(with.split(" ")[0]), Integer.parseInt(with.split(" ")[1]));
                        case "touch" -> {
                            InputEvent event = new InputEvent();
                            area.getDefaultInputListener().touchDown(event, Float.parseFloat(with.split(" ")[0]), Float.parseFloat(with.split(" ")[1]), 0, KeyCode.mouseLeft);
                        }
                        case "draw" -> area.draw();
                    }
                    return "";
                });
                // only that it fails: the text is of Java's arrays
                failed = failed.isEmpty() ? "" : "fails";
                steps.add("[" + str(op) + ", " + str(with) + ", [" + area.getCursorLine() + ", " + area.getFirstLineShowing() + ", " + area.getLinesShowing() + ", " + str(bits(area.getCursorY())) + ", " + str(log.toString()) + ", " + str(failed) + "]]");
                if(!failed.isEmpty()) break;
            }
            out.add("[" + play[0] + ", " + steps + "]");
        }
        return out.toString();
    }

    // PNGs with more in them than their image

    static byte[] png(int width, int height, int depth, int type, byte[] data) throws IOException{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        DataOutputStream to = new DataOutputStream(bytes);
        to.writeLong(0x89504e470d0a1a0aL);
        to.writeInt(13);
        to.writeInt(0x49484452);
        to.writeInt(width);
        to.writeInt(height);
        to.write(new byte[]{(byte)depth, (byte)type, 0, 0, 0});
        to.writeInt(0);
        if(type == 3){
            to.writeInt(9);
            to.writeInt(0x504c5445);
            to.write(new byte[]{1, 2, 3, 4, 5, 6, 7, 8, 9});
            to.writeInt(0);
        }
        to.writeInt(data.length);
        to.writeInt(0x49444154);
        to.write(data);
        to.writeInt(0);
        to.writeInt(0);
        to.writeInt(0x49454e44);
        return bytes.toByteArray();
    }

    static byte[] join(byte[]... parts){
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        for(byte[] part : parts) out.writeBytes(part);
        return out.toByteArray();
    }

    static byte[] deflated(byte[] data){
        Deflater deflater = new Deflater(9);
        deflater.setInput(data);
        deflater.finish();
        byte[] out = new byte[data.length + 100];
        return Arrays.copyOf(out, deflater.deflate(out));
    }

    /** The last byte wrong. */
    static byte[] damaged(byte[] data){
        byte[] out = data.clone();
        out[out.length - 1] ^= 1;
        return out;
    }

    /** A block that isn't the last, of the bytes as they are. */
    static byte[] stored(byte... data){
        return join(new byte[]{0, (byte)data.length, (byte)(data.length >> 8), (byte)~data.length, (byte)(~data.length >> 8)}, data);
    }

    static String pngs() throws Exception{
        byte[] row = {0, 0x11, 0x22, 0x33, (byte)0xff}, start = {0x78, 1}, bad = {7}, odd = {0, 1, 0x20, 0, 0x12, 0};
        byte[][] files = {
            // a checksum that is wrong right after the last row, and further on
            png(1, 1, 8, 6, damaged(deflated(row))), png(1, 1, 8, 6, damaged(deflated(join(row, new byte[1])))), png(1, 1, 8, 6, damaged(deflated(join(row, new byte[300000])))),
            // no block's type, the same
            png(1, 1, 8, 6, join(start, stored(row), bad)), png(1, 1, 8, 6, join(start, stored(row), stored((byte)0), bad)), png(1, 1, 8, 6, join(start, stored(join(row, new byte[1])), bad)),
            png(1, 1, 8, 6, join(start, stored(Arrays.copyOf(row, 3)), bad)),
            // two pixels to a byte and an odd width: a byte less is read than a row has
            png(3, 2, 4, 3, deflated(odd)), png(3, 2, 4, 3, damaged(deflated(odd))),
        };
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(byte[] file : files){
            String read = answer(() -> {
                Pixmap pixmap = PixmapIO.readPNG(file);
                StringJoiner pixels = new StringJoiner(" ", pixmap.width + " " + pixmap.height + " ", "");
                for(int y = 0; y < pixmap.height; y++) for(int x = 0; x < pixmap.width; x++) pixels.add(Integer.toUnsignedString(pixmap.get(x, y)));
                return pixels.toString();
            });
            out.add("[" + str(HexFormat.of().formatHex(file)) + ", " + str(read) + "]");
        }
        return out.toString();
    }

    // Floats that come as a double's nearest

    static String widths(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(float by : new float[]{3f, 1.7f, 0.3f, 6f, 1.1f}){
            Font font = font();
            font.getData().setScale(1 / by);
            GlyphLayout layout = new GlyphLayout(font, "100x100 (10000)");
            out.add("[" + bits(by) + ", " + str(bits(font.getData().scaleX, font.getData().scaleY, layout.width, layout.height)) + "]");
        }
        return out.toString();
    }

    static String layouts(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        Object[][] cases = {{"abc", 0, 3}, {"abc", 0, 5}, {"abc", 2, 4}, {"abcdefghij", 0, 12}, {"abc", 1, 2}, {"", 0, 1}};
        for(Object[] c : cases){
            GlyphLayout layout = new GlyphLayout();
            out.add("[" + str((String)c[0]) + ", " + c[1] + ", " + c[2] + ", " + str(answer(() -> {
                layout.setText(font(), (String)c[0], (Integer)c[1], (Integer)c[2], Color.white, 0f, Align.left, false, null);
                return bits(layout.width);
            })) + "]");
        }
        return out.toString();
    }

    static String frames(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        float[][] cases = {{0.7f, 0.7f, 0.2f, 1f, 1 / 144f}, {0.7f, 0.3f, 0.7f, 0.9f, 0.7f}, {1.1f, 0.9f, 0.35f, 0.35f, 0.35f}, {0.1f, 0.2f, 0.9f, 0.6f, 0.1f}, {0.6f, 1.3f, 0.06f, 0.1f, 0.03f}};
        for(float[] c : cases){
            Element e = new Element();
            e.setScale(c[1]);
            StringJoiner all = new StringJoiner(", ", "[", "]");
            all.add(str(bits(e.scaleX, e.scaleY)));
            e.color.a = 0f;
            e.actions(Actions.parallel(Actions.scaleTo(c[0], c[1], c[2]), Actions.alpha(c[3], c[2])), Actions.delay(c[2]), Actions.scaleBy(c[0], c[1], c[2]));
            for(int i = 0; i < 200 && e.hasActions(); i++){
                e.act(c[4]);
                all.add(str(bits(e.scaleX, e.scaleY, e.color.a)));
            }
            out.add("[" + str(bits(c)) + ", " + all + "]");
        }
        return out.toString();
    }

    static String fills(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(float by : new float[]{0.7f, 0.3f, 0.9f}){
            Table table = new Table();
            Element e = new Element();
            table.setRound(false);
            table.add(e).expand().fill(by, by);
            table.setSize(9f, 9f);
            table.layout();
            out.add("[" + bits(by) + ", " + str(bits(e.x, e.y, e.getWidth(), e.getHeight())) + "]");
        }
        return out.toString();
    }

    static String others(){
        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}");
        LinkedHashMap<String, Job> jobs = new LinkedHashMap<>();
        jobs.put("null text", () -> bits(new GlyphLayout(font(), null).width));
        jobs.put("null cache text", () -> bits(font().newFontCache().addText((CharSequence)null, 0, 0).width));
        jobs.put("glyph -5", () -> {
            FontData data = font().getData();
            Glyph glyph = new Glyph();
            data.setGlyph(-5, glyph);
            return "" + (data.getGlyph((char)507) == glyph);
        });
        jobs.put("glyph -512", () -> {
            font().getData().setGlyph(-512, new Glyph());
            return "";
        });
        Group group = new Group(){};
        group.addChild(new Element());
        jobs.put("find null", () -> "" + group.find((String)null));
        jobs.put("findVisible null", () -> "" + group.findVisible(null));
        jobs.put("find null in none", () -> "" + new Group(){}.find((String)null));
        jobs.put("over null", () -> "" + new ClickListener().isOver(null, 1, 1));
        jobs.put("touch 20", () -> "" + new Scene().touchDown(10, 10, 20, KeyCode.mouseLeft));
        jobs.put("touch -1", () -> "" + new Scene().touchDown(10, 10, -1, KeyCode.mouseLeft));
        jobs.put("drag 20", () -> "" + new Scene().touchDragged(10, 10, 20));
        jobs.put("lift 20", () -> "" + new Scene().touchUp(10, 10, 20, KeyCode.mouseLeft));
        jobs.put("touch 19", () -> "" + new Scene().touchDown(10, 10, 19, KeyCode.mouseLeft));
        jobs.put("write inside", () -> {
            PixmapIO.writePng(new Fi("x.png", Files.FileType.internal), new Pixmap(1, 1));
            return "";
        });
        jobs.put("fields", () -> Disableable.class.isAssignableFrom(TextField.class) + " " + Disableable.class.isAssignableFrom(TextArea.class));
        jobs.put("blank", () -> {
            AtlasRegion white = TextureAtlas.blankAtlas().white();
            return white.texture.getUWrap() + " " + white.texture.getVWrap() + " " + TextureAtlas.blankAtlas().getPixmap(white).get(0, 0);
        });
        jobs.put("atlas disposed", () -> "" + new TextureAtlas().isDisposed());
        jobs.put("removed", () -> {
            TextureAtlas atlas = new TextureAtlas();
            for(String name : new String[]{"a", "b", "c"}) atlas.addRegion(name, new Tex(4, 4), 0, 0, 4, 4);
            StringJoiner left = new StringJoiner(" ");
            Iterator<AtlasRegion> regions = atlas.getRegionMap().values().iterator();
            regions.next();
            regions.remove();
            for(String name : new String[]{"a", "b", "c"}) left.add("" + atlas.has(name));
            Iterator<?> entries = atlas.getRegionMap().entries().iterator();
            entries.next();
            entries.remove();
            for(String name : new String[]{"a", "b", "c"}) left.add("" + atlas.has(name));
            Iterator<String> keys = atlas.getRegionMap().keys().iterator();
            keys.next();
            keys.remove();
            for(String name : new String[]{"a", "b", "c"}) left.add("" + atlas.has(name));
            return left.toString();
        });
        for(Map.Entry<String, Job> job : jobs.entrySet()) out.add(str(job.getKey()) + ": " + str(answer(job.getValue())));
        return out.toString();
    }
}
