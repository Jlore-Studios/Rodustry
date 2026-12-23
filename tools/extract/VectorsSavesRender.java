// Rodustry: original file (GPL-3.0).
// What the map editor's renderer draws, written to RODUSTRY_OUT/vectors/save-editorrenderer.json, for
// tests/core/editor/EditorRenderer.spec.luau: two maps that change under it, frame by frame, on VectorsRenderers' OpenGL,
// which only notes what it is told (its header says how a step reads). A frame has
//   "edits": what is done to the map before it (edit() says how each reads)
//   "id": the frame's number, "show": [the floor, the terrain, the buildings], "at": draw's x, y, width and height
//   "drawn": the steps, with ["editor", chunk x, chunk y] for a chunk of the editor's own
//   "views": for each chunk drawn, the floor's or the editor's, the projection it is seen through: x scale, y scale, x, y
//   "lists": what is in the chunks, as VectorsRenderers tells it
//   "after": what draw leaves: the camera, its size, the transform's x and y, the projection, and whether water moves
package rodustry;

import arc.*;
import arc.assets.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.gl.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.editor.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.*;
import java.nio.file.Paths;
import java.util.*;

import static rodustry.VectorsRenderers.*;
import static rodustry.VectorsView.*;

public class VectorsSavesRender{
    static final java.util.Random random = new java.util.Random(47);
    static final String[] floorNames = {"stone", "grass", "sand-floor", "deep-water", "shallow-water", "tar", "ice", "metal-floor"};
    static final String[] builds = {"router", "copper-wall-large", "titanium-wall", "power-node", "battery", "conveyor", "solar-panel-large", "duo", "bridge-conveyor", "plastanium-conveyor"};
    static final Seq<String> views = new Seq<>();
    static final float[] matrix = new float[16];
    static long frameId;
    static int[] cut;
    static EditorRenderer drawing;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        System.load(root("upstream/arc/natives/natives-desktop/libs/libarc" + (System.getProperty("os.arch").equals("aarch64") ? "arm" : "") + "64.so").getPath());
        VectorsView.setup();
        GL20 before = Core.gl, before20 = Core.gl20;
        try{
            withContent(() -> {
                Core.batch = new Noted();
                VectorsRenderers.gl();
                noted();
                save(dir, "save-editorrenderer", editors());
            });
        }finally{
            Core.gl = before;
            Core.gl20 = before20;
        }
    }

    /** VectorsRenderers' OpenGL, and what it doesn't know: the editor's chunks, what they are seen through, and a scissor that comes back. */
    static void noted(){
        GL20 known = Core.gl20;
        Core.gl = Core.gl20 = (GL20)Proxy.newProxyInstance(GL20.class.getClassLoader(), new Class<?>[]{GL20.class}, (self, method, args) -> {
            switch(method.getName()){
                case "glUniformMatrix4fv" -> {
                    if(args[3] instanceof float[] from) System.arraycopy(from, (int)args[4], matrix, 0, 16);
                    else for(int i = 0; i < 16; i++) matrix[i] = ((FloatBuffer)args[3]).get(i);
                }
                case "glScissor" -> cut = new int[]{(int)args[0], (int)args[1], (int)args[2], (int)args[3]};
                case "glEnable" -> {
                    if((int)args[0] == GL20.GL_SCISSOR_TEST && cut != null) events.add("[\"scissor\", " + cut[0] + ", " + cut[1] + ", " + cut[2] + ", " + cut[3] + "]");
                }
                case "glDrawElements" -> { if(drew((int)args[3])) return null; }
            }
            try{
                int had = events.size;
                Object result = method.invoke(known, args);
                if(method.getName().equals("glDrawElements") && events.size > had && events.peek().startsWith("[\"floor\"")){
                    float[] m = Core.camera.mat.val;
                    views.add("[" + full(m[Mat.M00]) + ", " + full(m[Mat.M11]) + ", " + full(m[Mat.M02]) + ", " + full(m[Mat.M12]) + "]");
                }
                return result;
            }catch(InvocationTargetException e){
                throw e.getCause();
            }
        });
    }

    /** Whether it is one of the editor's chunks that is drawn, which its first call tells of. */
    static boolean drew(int offset){
        EditorSpriteCache[][] chunks = (EditorSpriteCache[][])read(drawing, EditorRenderer.class, "chunks");
        if(chunks == null) return false;
        for(int x = 0; x < chunks.length; x++) for(int y = 0; y < chunks[0].length; y++){
            if(chunks[x][y] == null) continue;
            Mesh mesh = (Mesh)read(chunks[x][y], EditorSpriteCache.class, "mesh");
            if(vertices(mesh) != boundArray) continue;
            if(offset != 0) return true;
            events.add("[\"editor\", " + x + ", " + y + "]");
            // the matrix takes a packed place to the screen
            double width = Vars.world.width() * 8f + 160f, height = Vars.world.height() * 8f + 160f;
            double sx = matrix[0] / width, sy = matrix[5] / height;
            views.add("[" + full((float)sx) + ", " + full((float)sy) + ", " + full((float)(matrix[12] + 80 * sx)) + ", " + full((float)(matrix[13] + 80 * sy)) + "]");
            FloatBuffer from = mesh.getVerticesBuffer();
            Seq<Texture> which = (Seq<Texture>)read(chunks[x][y], EditorSpriteCache.class, "textures"), textures = new Seq<>();
            IntSeq counts = (IntSeq)read(chunks[x][y], EditorSpriteCache.class, "counts");
            FloatSeq all = new FloatSeq();
            int at = 0;
            for(int t = 0; t < which.size; t++) for(int i = 0; i < counts.get(t) / 6; i++){
                textures.add(which.get(t));
                for(int c = 0; c < 4; c++, at += 3){
                    float place = from.get(at), uv = from.get(at + 2);
                    all.add(unpack(place, false, (float)width) - 80f, unpack(place, true, (float)height) - 80f, from.get(at + 1));
                    all.add(unpack(uv, false, 1f), unpack(uv, true, 1f));
                }
            }
            VectorsRenderers.tell("editor " + x + " " + y, textures, all);
            return true;
        }
        return false;
    }

    static String order(String method) throws Exception{
        Method m = EditorRenderer.class.getDeclaredMethod(method);
        m.setAccessible(true);
        m.invoke(drawing);
        return "[\"" + method + "\"]";
    }

    /** A change to the map, written as it is made. */
    static String edit(int width, int height) throws Exception{
        int x = 2 + random.nextInt(width - 4), y = 2 + random.nextInt(height - 4);
        // Where the editor's chunks meet.
        if(random.nextInt(4) == 0){
            if(width > 62) x = 58 + random.nextInt(3);
            if(height > 62) y = 58 + random.nextInt(3);
        }
        switch(random.nextInt(10)){
            case 0, 1 -> { return floorAt(x, y, floorNames[random.nextInt(floorNames.length)]); }
            case 2 -> { return overlayAt(x, y, overlays[random.nextInt(overlays.length)]); }
            case 3 -> { return put(x, y, block(walls[random.nextInt(walls.length)]), Team.derelict, 0); }
            case 4 -> { return put(x, y, Blocks.air, Team.derelict, 0); }
            default -> { return put(x, y, block(builds[random.nextInt(builds.length)]), Team.all[1 + random.nextInt(4)], random.nextInt(4)); }
        }
    }

    static String editors() throws Exception{
        Core.assets = new AssetManager(Vars.tree);
        Shaders.init();
        VectorsRenderers.renderer = Vars.renderer;
        for(Field f : CacheLayer.class.getDeclaredFields()){
            if(Modifier.isStatic(f.getModifiers()) && f.get(null) instanceof CacheLayer.ShaderLayer layer) layer.shader = (Shader)Shaders.class.getField(f.getName()).get(null);
        }
        VectorsRenderers.atlas();
        Draw.scl = 1f / Core.atlas.find("scale_marker").width;
        VectorsView.set(Vars.renderer, "effectBuffer", new FrameBuffer());
        VectorsView.set(Vars.renderer, "minimap", unsafe(Mini.class));
        Vars.control = (Control)unsafe(Control.class);
        Vars.player = Player.create();
        VectorsView.set(Vars.player, "team", Team.sharded);
        blocks = new BlockRenderer();
        FloorRenderer.growSprites = false;
        floor = blocks.floor;
        VectorsView.set(Vars.renderer, "blocks", blocks);
        for(Block block : Vars.content.blocks()){
            block.loadIcon();
            block.load();
        }
        Core.graphics = new arc.mock.MockGraphics(){
            @Override public int getWidth(){ return 640; }
            @Override public int getHeight(){ return 400; }
            @Override public int getBackBufferWidth(){ return 640; }
            @Override public int getBackBufferHeight(){ return 400; }
            @Override public long getFrameId(){ return frameId; }
        };
        Core.camera = new Camera();
        Vars.headless = false;
        Vars.state.set(GameState.State.menu);
        int[][] sizes = {{64, 38}, {20, 61}};
        StringJoiner maps = new StringJoiner(",\n", "[\n", "\n]\n");
        for(int[] size : sizes){
            int width = size[0], height = size[1];
            Groups.clear();
            told.clear();
            // nothing of the last map's: neither the matrices nor which were noted
            Draw.trans(new Mat());
            Arrays.fill(((Noted)Core.batch).noted, 0f);
            System.arraycopy(new float[]{1f, 1f, 0f, 0f}, 0, ((Noted)Core.batch).moved, 0, 4);
            Draw.reset();
            Draw.z(0f);
            MapEditor editor = Vars.editor = new MapEditor();
            drawing = editor.renderer;
            editor.beginEdit(width, height);
            events.clear();
            lists.clear();
            StringJoiner frames = new StringJoiner(",\n", "[\n", "\n]");
            for(int f = 0; f < 18; f++){
                StringJoiner edits = new StringJoiner(", ", "[", "]");
                for(int i = f == 0 ? 60 : f == 3 ? 0 : random.nextInt(6); i > 0; i--) edits.add(edit(width, height));
                boolean change = f > 5 && random.nextInt(2) == 0;
                if(change){
                    switch(random.nextInt(3)){
                        case 0 -> editor.showFloor = !editor.showFloor;
                        case 1 -> editor.showTerrain = !editor.showTerrain;
                        default -> editor.showBuildings = !editor.showBuildings;
                    }
                }
                // What the frames below need to be shown, before anything is cached for it.
                if(f == 14 || f == 15) editor.showTerrain = false;
                if(f == 15) editor.showFloor = true;
                if(f == 17){
                    editor.showFloor = false;
                    editor.showTerrain = editor.showBuildings = true;
                }
                if(change) edits.add(order(random.nextInt(3) == 0 ? "recache" : random.nextBoolean() ? "recacheTerrain" : "recacheShadows"));
                // Terrain that is hidden, as walls are put in it and the floor they shut in changes.
                if(f == 14){
                    edits.add(order("recacheTerrain"));
                    for(int x = 4; x <= 10; x++) for(int y = 4; y <= 10; y++) edits.add(put(x, y, block("stone-wall"), Team.derelict, 0));
                }
                if(f == 15){
                    edits.add(floorAt(7, 7, "tar")).add(put(12, 7, block("dune-wall"), Team.derelict, 0)).add(order("recacheTerrain"));
                }
                // Walls and a floor that change while the floor is hidden, which the walls' layer finds.
                if(f == 17){
                    edits.add(put(5, 3, block("stone-wall"), Team.derelict, 0)).add(floorAt(12, 9, "grass")).add(put(14, 14, block("router"), Team.sharded, 0));
                }
                frameId = f + f / 5;
                float x = random.nextInt(300) / 4f, y = random.nextInt(300) / 4f, w = 100 + random.nextInt(900) / 2f, h = 100 + random.nextInt(900) / 2f;
                Vars.renderer.animateWater = f % 3 != 0;
                Core.camera.position.set(f * 7f, 5f);
                Core.camera.resize(320f, 200f);
                Draw.proj(0, 0, 640, 400);
                Draw.trans(new Mat().setToTranslation(f, 3f));
                cut = null;
                events.clear();
                views.clear();
                // the interface draws it cut to where it is
                ScissorStack.push(new Rect(5, 6, 300 + f, 200));
                drawing.draw(x, y, w, h);
                ScissorStack.pop();
                Draw.flush();
                float[] trans = Draw.trans().val, proj = Draw.proj().val;
                Vec2 at = Core.camera.position;
                frames.add("{\"edits\": " + edits + ", \"id\": " + frameId + ", \"show\": [" + editor.showFloor + ", " + editor.showTerrain + ", " + editor.showBuildings + "], \"at\": [" + full(x) + ", " + full(y) + ", " + full(w) + ", " + full(h) + "]"
                    + ",\n\"drawn\": " + take(events) + ",\n\"views\": " + take(views) + ",\n\"lists\": " + take(lists)
                    + ",\n\"after\": [" + full(at.x) + ", " + full(at.y) + ", " + full(Core.camera.width) + ", " + full(Core.camera.height) + ", " + full(trans[Mat.M02]) + ", " + full(trans[Mat.M12]) + ", " + full(proj[Mat.M00]) + ", " + full(proj[Mat.M12]) + ", " + Vars.renderer.animateWater + "]}");
            }
            maps.add("{\"width\": " + width + ", \"height\": " + height + ", \"frames\": " + frames + "}");
        }
        String all = "{\n\"maps\": " + maps + ",\n\"names\": " + json(names.toArray(String.class)) + "\n}\n";
        Vars.headless = true;
        return all;
    }
}
