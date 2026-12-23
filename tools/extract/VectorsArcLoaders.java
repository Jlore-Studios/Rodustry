// Rodustry: original file (GPL-3.0).
// The arc lane's vectors for what reads an image from a file: the asset loaders of fonts, pixmaps, textures and atlases,
// Font's own images, and Graphics' cursors. Written to RODUSTRY_OUT/vectors/loaders.json for
// tests/core/arc/assets/Loaders.spec.luau. Run it alone:
// RODUSTRY_OUT=/tmp/v sh tools/upstream-test.sh tools/extract/VectorsArcLoaders.java
//
// {"files": {path: hex}, "scripts": [[[op, name, type, n, what it gave, the log, the manager]]], "fonts": [[n, what it is]],
// "cursors": [[n, what the host got]]}. A path starts with "@/" where Java's folder was. An image is its size and the
// CRC-32 of its pixels. Floats are their bits.
package rodustry;

import arc.*;
import arc.assets.*;
import arc.assets.loaders.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.Texture.*;
import arc.graphics.g2d.*;
import arc.graphics.gl.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.Field;
import java.nio.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;

public class VectorsArcLoaders{
    static final java.util.Random r = new java.util.Random(103);
    static String dir;
    /** What each texture holds, by its handle. */
    static final IntMap<String> uploaded = new IntMap<>();
    static int handles, bound;
    static StringBuilder log = new StringBuilder();

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path to = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(to);
        java.nio.file.Path work = java.nio.file.Files.createTempDirectory("arcloaders");
        dir = work.toString().replace('\\', '/');

        GL20 gl = Core.gl, gl20 = Core.gl20;
        arc.Files files = Core.files;
        Core.gl = Core.gl20 = new MockGL20(){
            @Override public int glGenTexture(){ return ++handles; }
            @Override public void glBindTexture(int target, int texture){ bound = texture; }
            @Override public void glTexImage2D(int target, int level, int internalformat, int width, int height, int border, int format, int type, Buffer pixels){
                uploaded.put(bound, width + "x" + height + " " + crc((ByteBuffer)pixels, width * height * 4));
            }
        };
        Core.files = new MockFiles(){
            @Override public Fi get(String fileName, FileType type){ return at(fileName); }
        };
        try{
            String made = files();
            java.nio.file.Files.write(to.resolve("loaders.json"), ("{\"files\": " + made + ",\n\"scripts\": " + scripts() + ",\n\"fonts\": " + fonts() + ",\n\"cursors\": " + cursors() + "}\n").getBytes(StandardCharsets.UTF_8));
        }finally{
            Core.gl = gl;
            Core.gl20 = gl20;
            Core.files = files;
            new Fi(work.toFile()).deleteDirectory();
        }
    }

    static Fi at(String name){
        return new Fi(name.startsWith(dir) ? name : dir + "/" + name);
    }

    static String plain(String text){
        return text.replace(dir, "@");
    }

    static String str(String s){
        if(s == null) return "null";
        StringBuilder b = new StringBuilder("\"");
        for(char ch : plain(s).toCharArray()){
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

    static String crc(ByteBuffer pixels, int length){
        java.util.zip.CRC32 crc = new java.util.zip.CRC32();
        for(int i = 0; i < length; i++) crc.update(pixels.get(i));
        return Long.toString(crc.getValue());
    }

    static String image(Pixmap p){
        return p.width + "x" + p.height + " " + crc(p.pixels, p.width * p.height * 4);
    }

    static Pixmap pixmap(int width, int height, boolean solid){
        Pixmap p = new Pixmap(width, height);
        for(int y = 0; y < height; y++) for(int x = 0; x < width; x++) p.setRaw(x, y, solid && r.nextInt(3) == 0 ? 0 : solid ? r.nextInt() | 0xff : r.nextInt());
        return p;
    }

    static String font(int letters, String... images){
        StringBuilder b = new StringBuilder("info face=\"F\" padding=1,1,1,1 spacing=1\ncommon lineHeight=9 base=7 scaleW=16 scaleH=16 pages=" + images.length + "\n");
        for(int i = 0; i < images.length; i++) b.append("page id=").append(i).append(" file=\"").append(images[i]).append("\"\n");
        for(int i = 0; i < letters; i++) b.append("char id=").append(97 + i).append(" x=").append(i * 2).append(" y=").append(i).append(" width=3 height=4 xoffset=0 yoffset=1 xadvance=4 page=").append(i % images.length).append(" chnl=0\n");
        return b.toString();
    }

    static final String[] images = {"a.png", "b.png", "fonts/one.png", "fonts/two.png", "page.png", "page2.png"};

    static byte[] atlas(String[] pages, String[] names) throws IOException{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        Writes w = new Writes(new DataOutputStream(bytes));
        for(char ch : "AATLS".toCharArray()) w.b(ch);
        w.b(0);
        for(int p = 0; p < pages.length; p++){
            w.b(4); // what checkEOF reads
            w.str(pages[p]);
            w.s(16);
            w.s(16);
            w.b(r.nextInt(7));
            w.b(r.nextInt(2));
            w.b(r.nextInt(3));
            w.b(r.nextInt(3));
            int n = p == 0 ? names.length : 1;
            w.i(n);
            for(int i = 0; i < n; i++){
                w.str(p == 0 ? names[i] : "other" + p);
                w.s(i);
                w.s(1);
                w.s(8);
                w.s(9);
                boolean offsets = r.nextInt(2) == 0;
                w.bool(offsets);
                if(offsets) for(int v : new int[]{1, 2, 12, 14}) w.s(v);
                w.bool(false);
                w.bool(false);
            }
        }
        return bytes.toByteArray();
    }

    static String files() throws Exception{
        for(String name : images){
            Pixmap p = pixmap(16, 16, false);
            at(name).parent().mkdirs();
            at(name).writePng(p);
        }
        int[][] cursors = {{3, 3}, {5, 4}, {4, 4}, {1, 2}};
        at("cursors").mkdirs();
        for(int i = 0; i < cursors.length; i++) at("cursors/c" + i + ".png").writePng(pixmap(cursors[i][0], cursors[i][1], true));
        at("bad.png").writeBytes(new byte[]{1, 2, 3, 4, 5, 6, 7, 8, 9, 10}, false);
        at("fonts/f.fnt").writeString(font(4, "one.png"), false);
        at("fonts/g.fnt").writeString(font(5, "one.png", "two.png"), false);
        at("fonts/h.fnt").writeString(font(3, "gone.png"), false);
        at("fonts/i.fnt").writeString("nothing", false);
        at("fonts/j.fnt").writeString(font(3, "../bad.png"), false);
        at("s.aatls").writeBytes(atlas(new String[]{"page.png", "page2.png"}, new String[]{"error", "one", "two"}), false);
        at("t.aatls").writeBytes(atlas(new String[]{"page.png"}, new String[]{"two"}), false);
        at("u.aatls").writeBytes(atlas(new String[]{"gone.png"}, new String[]{"one"}), false);
        at("v.aatls").writeBytes(new byte[]{65, 65, 0, 0}, false);
        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}");
        List<String> all = new ArrayList<>(List.of(images));
        for(int i = 0; i < cursors.length; i++) all.add("cursors/c" + i + ".png");
        all.addAll(List.of("bad.png", "fonts/f.fnt", "fonts/g.fnt", "fonts/h.fnt", "fonts/i.fnt", "fonts/j.fnt", "s.aatls", "t.aatls", "u.aatls", "v.aatls"));
        for(String name : all){
            StringBuilder hex = new StringBuilder();
            for(byte b : at(name).readBytes()) hex.append(String.format("%02x", b));
            out.add("\"" + name + "\": \"" + hex + "\"");
        }
        return out.toString();
    }

    static final Class<?>[] types = {Pixmap.class, Texture.class, TextureAtlas.class, arc.graphics.g2d.Font.class};
    static final String[][] names = {{"a.png", "b.png", "page.png", "gone.png", "bad.png"}, {"a.png", "b.png", "fonts/one.png", "page.png", "gone.png", "bad.png"}, {"s.aatls", "t.aatls", "u.aatls", "v.aatls", "gone.aatls"}, {"fonts/f.fnt", "fonts/g.fnt", "fonts/f.fnt", "fonts/g.fnt", "fonts/h.fnt", "fonts/i.fnt", "fonts/j.fnt", "fonts/gone.fnt"}};

    static String texture(Texture t){
        return t.width + "x" + t.height + " [" + uploaded.get(t.getTextureObjectHandle(), "gone") + "] " + t.getMinFilter() + " " + t.getMagFilter() + " " + t.getUWrap() + " " + t.getVWrap() + " " + (t.getTextureObjectHandle() == 0);
    }

    static String region(TextureRegion t){
        return bits(t.u, t.v, t.u2, t.v2) + " " + t.width + "x" + t.height + " of " + texture(t.texture);
    }

    static String tell(Object asset){
        if(asset == null) return "null";
        if(asset instanceof Pixmap) return ((Pixmap)asset).isDisposed() ? "disposed" : image((Pixmap)asset);
        if(asset instanceof Texture) return texture((Texture)asset);
        StringBuilder b = new StringBuilder();
        if(asset instanceof TextureAtlas){
            TextureAtlas atlas = (TextureAtlas)asset;
            b.append(atlas.getTextures().size).append(" textures");
            for(TextureAtlas.AtlasRegion a : atlas.getRegions()){
                b.append("; ").append(a.name).append(" ").append(region(a)).append(" ").append(bits(a.offsetX, a.offsetY)).append(" ").append(a.originalWidth).append("x").append(a.originalHeight);
                // u.aatls' image is gone, and a disposed atlas' pages were read again
                b.append(" ").append(image(a.pixmapRegion == null ? atlas.getPixmap(a).crop() : a.pixmapRegion.crop()));
            }
            return b.toString();
        }
        arc.graphics.g2d.Font font = (arc.graphics.g2d.Font)asset;
        b.append(font.isFlipped()).append(" ").append(font.usesIntegerPositions()).append(" ").append(font.ownsTexture()).append(" ").append(font.getData().getImagePaths().length);
        for(TextureRegion t : font.getRegions()) b.append("; ").append(region(t));
        for(char ch = 'a'; ch < 'f'; ch++){
            arc.graphics.g2d.Font.Glyph g = font.getData().getGlyph(ch);
            if(g != null) b.append("; ").append(g.id).append(" ").append(g.page).append(" ").append(bits(g.u, g.v, g.u2, g.v2));
        }
        return b.toString();
    }

    /** Java's order is by hash, and so by the folder's name. */
    static String sorted(String lines){
        String[] all = plain(lines).split("\n");
        Arrays.sort(all);
        return String.join("\n", all);
    }

    static String causes(Throwable t, int levels){
        StringBuilder b = new StringBuilder();
        int depth = 0;
        for(Throwable at = t; at != null; at = at.getCause()){
            // what is below is Java's own, or lost in a Luau error's one string
            if(!(at instanceof ArcRuntimeException) || ++depth > levels) break;
            if(b.length() > 0) b.append(" < ");
            b.append(at.getMessage());
        }
        return b.toString();
    }

    @SuppressWarnings({"unchecked", "rawtypes"})
    static AssetLoaderParameters params(int type, int n, Object spare){
        AssetLoaderParameters.LoadedCallback told = (m, name, c) -> log.append("callback ").append(name).append(" ").append(c.getSimpleName()).append(";");
        TextureFilter[] filters = TextureFilter.values();
        TextureWrap[] wraps = TextureWrap.values();
        if(n % 2 == 0) return null;
        AssetLoaderParameters p;
        if(type == 0){
            p = new PixmapLoader.PixmapParameter();
        }else if(type == 1){
            TextureLoader.TextureParameter t = new TextureLoader.TextureParameter();
            if(n % 3 != 0){
                t.genMipMaps = true;
                t.minFilter = filters[n % 7];
                t.magFilter = filters[n % 2];
                t.wrapU = wraps[n % 3];
                t.wrapV = wraps[n / 3 % 3];
            }
            if(n % 5 == 0) t.texture = (Texture)spare;
            if(n % 7 == 0) t.textureData = new PixmapTextureData(new Pixmap(at("b.png")), false, false);
            p = t;
        }else if(type == 2){
            p = n % 3 == 0 ? new TextureAtlasLoader.TextureAtlasParameter(told) : n % 5 == 0 ? new TextureAtlasLoader.TextureAtlasParameter() : new TextureAtlasLoader.TextureAtlasParameter(true);
        }else{
            FontLoader.FontParameter f = new FontLoader.FontParameter();
            f.flip = n % 3 == 0;
            f.genMipMaps = n % 5 == 0;
            f.minFilter = filters[n % 7];
            f.magFilter = filters[n / 7 % 2];
            if(n % 4 == 1) f.atlasName = n % 8 == 1 ? "s.aatls" : "t.aatls";
            if(n % 11 == 0) f.fontData = new arc.graphics.g2d.Font.FontData(at("fonts/g.fnt"), false);
            p = f;
        }
        if(p.loadedCallback == null && n % 4 == 3) p.loadedCallback = told;
        return p;
    }

    @SuppressWarnings({"unchecked", "rawtypes"})
    static String scripts() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Field executor = AssetManager.class.getDeclaredField("executor");
        executor.setAccessible(true);
        for(int i = 0; i < 60; i++){
            AssetManager m = i % 2 == 0 ? new AssetManager(VectorsArcLoaders::at) : new AssetManager();
            ((ExecutorService)executor.get(m)).shutdown();
            // the port's executors run a task where it's submitted
            executor.set(m, new AbstractExecutorService(){
                @Override public void execute(Runnable run){ run.run(); }
                @Override public void shutdown(){}
                @Override public List<Runnable> shutdownNow(){ return new ArrayList<>(); }
                @Override public boolean isShutdown(){ return true; }
                @Override public boolean isTerminated(){ return true; }
                @Override public boolean awaitTermination(long time, TimeUnit unit){ return true; }
            });
            if(i % 3 != 0) m.setErrorListener((desc, e) -> log.append("error ").append(desc.fileName).append(" ").append(causes(e, 1)).append(";"));
            Texture spare = new Texture(new Pixmap(at("a.png")));
            StringJoiner ops = new StringJoiner(",\n", "[", "]");
            for(int j = 0; j < 40; j++){
                int type = r.nextInt(4), n = r.nextInt(64), pick = r.nextInt(20);
                // scripts of what works, and scripts of anything
                String name = names[type][r.nextInt(i % 4 < 2 ? 2 : names[type].length)];
                String op = pick < 6 ? "load" : pick < 10 ? "update" : pick < 13 ? "finish" : pick < 17 ? "get" : pick < 19 ? "unload" : "path";
                if(j == 39) op = "dispose";
                if(op.equals("get") && r.nextInt(6) != 0){
                    // one that is there, if any is
                    List<String> there = new ArrayList<>();
                    for(int k = 0; k < 4; k++) for(String s : names[k]) if(m.isLoaded(s, (Class)types[k])) there.add(k + s);
                    if(there.size() > 0){
                        String chosen = there.get(r.nextInt(there.size()));
                        type = chosen.charAt(0) - '0';
                        name = chosen.substring(1);
                    }
                }
                log = new StringBuilder();
                String got = "";
                try{
                    switch(op){
                        case "load": m.load(name, (Class)types[type], params(type, n, spare)); break;
                        case "update": got = m.update() + ""; break;
                        case "finish": m.finishLoading(); break;
                        case "get": got = tell(m.get(name, (Class)types[type])); break;
                        // a dependency's own name is its whole path
                        case "path": got = tell(m.get(dir + "/" + names[1][r.nextInt(1) + n % 4], (Class)Texture.class)); break;
                        case "unload": m.unload(name); break;
                        case "dispose": m.dispose(); break;
                    }
                }catch(ArcRuntimeException e){
                    got = "ArcRuntimeException: " + causes(e, 2);
                }catch(NullPointerException | ClassCastException | IllegalArgumentException e){
                    got = "failed";
                }
                ops.add("[" + str(op) + ", " + str(name) + ", " + type + ", " + n + ", " + str(got) + ", " + str(log.toString()) + ", " + str(m.getLoadedAssets() + " " + m.getQueuedAssets() + " " + bits(m.getProgress()) + " " + sorted(m.getDiagnostics()) + " " + texture(spare)) + "]");
            }
            out.add(ops.toString());
        }
        return out.toString();
    }

    static String fonts(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(int n = 0; n < 16; n++){
            Fi file = at(new String[]{"fonts/f.fnt", "fonts/g.fnt", "fonts/f.fnt", "fonts/h.fnt"}[n % 4]);
            String got;
            try{
                arc.graphics.g2d.Font f;
                switch(n / 4){
                    case 0: f = new arc.graphics.g2d.Font(file); break;
                    case 1: f = new arc.graphics.g2d.Font(file, n % 4 < 2); break;
                    case 2: f = new arc.graphics.g2d.Font(file, at("a.png"), n % 4 == 2, n % 4 == 0); break;
                    default: f = new arc.graphics.g2d.Font(file, at("a.png"), true); break;
                }
                got = tell(f);
                f.dispose();
                got += " / " + f.isDisposed() + " " + tell(f.getRegion().texture);
            }catch(ArcRuntimeException e){
                got = "ArcRuntimeException: " + causes(e, 2);
            }catch(IndexOutOfBoundsException e){
                got = "failed";
            }
            out.add("[" + n + ", " + str(got) + "]");
        }
        // no file of its own: its images are internal files
        arc.graphics.g2d.Font.FontData data = new arc.graphics.g2d.Font.FontData(at("fonts/g.fnt"), false);
        data.fontFile = null;
        out.add("[16, " + str(tell(new arc.graphics.g2d.Font(data, (TextureRegion)null, false))) + "]");
        return out.toString();
    }

    static final Color[] colors = {Color.black, Color.red, new Color(0.2f, 0.4f, 0.6f, 0.5f)};

    static String cursors(){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        String[] got = {""};
        Graphics graphics = new MockGraphics(){
            @Override public Cursor newCursor(Pixmap pixmap, int x, int y){
                got[0] += image(pixmap) + " " + x + " " + y;
                return () -> {};
            }
        };
        boolean android = OS.isAndroid, ios = OS.isIos;
        for(int n = 0; n < 60; n++){
            got[0] = "";
            String name = "c" + n % 4;
            int scale = 1 + n / 4 % 3, thick = n / 12 % 4;
            OS.isAndroid = n % 5 == 4 && n % 2 == 0;
            OS.isIos = n % 5 == 4 && n % 2 == 1;
            if(n < 15) graphics.newCursor(name);
            else if(n < 30) graphics.newCursor(name, scale);
            else if(n < 45) graphics.newCursor(name, scale, colors[n % 3], thick);
            else{
                Pixmap p = new Pixmap(at("cursors/" + name + ".png"));
                graphics.newCursor(p, scale, colors[n % 3], thick);
            }
            out.add("[" + n + ", " + str(got[0]) + "]");
        }
        OS.isAndroid = android;
        OS.isIos = ios;
        return out.toString();
    }
}
