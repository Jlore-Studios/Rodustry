// Rodustry: original file (GPL-3.0).
// The ui lane's test vectors (docs/LANES.md): what upstream's ui, input and editor code gives for fixed inputs, written
// to RODUSTRY_OUT/vectors/<name>.json as tools/extract/Vectors.java does, and replayed by the specs under tests/core.
// Run it with: RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUi.java
//
// A float is written as its bits, an unsigned int. A byte[] is a string of hex digits.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import mindustry.ui.builder.*;
import mindustry.ui.builder.UiBuilder.*;
import mindustry.ui.layout.*;
import mindustry.ui.layout.BranchTreeLayout.*;
import mindustry.ui.layout.TreeLayout.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import java.util.Random;
import java.util.StringJoiner;

public class VectorsUi{
    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        java.nio.file.Files.write(dir.resolve("whitespace.json"), whitespace().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("uienums.json"), enums().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("treelayout.json"), treeLayout().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("uibuilder.json"), uiBuilder().getBytes(StandardCharsets.UTF_8));
        inGame(() -> {
            java.nio.file.Files.write(dir.resolve("wavegraph.json"), waveGraph().getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("placement.json"), placement().getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("editor.json"), editor().getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("mapview.json"), mapView().getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("scene.json"), sceneTree().getBytes(StandardCharsets.UTF_8));
        });
    }

    interface Task{
        void run() throws Throwable;
    }

    /** Runs a task in a headless game with its content loaded, as upstream's server boots. */
    static void inGame(Task task) throws Throwable{
        boolean[] done = {false};
        Throwable[] error = {null};
        arc.ApplicationCore core = new arc.ApplicationCore(){
            @Override
            public void setup(){
                try{
                    arc.Core.settings.setDataDirectory(new arc.files.Fi(java.nio.file.Files.createTempDirectory("rodustry-ui").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();
                    task.run();
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
    }

    static String bits(float f){
        return Long.toString(Float.floatToRawIntBits(f) & 0xffffffffL);
    }

    static String string(String s){
        if(s == null) return "null";
        StringBuilder b = new StringBuilder("\"");
        for(int i = 0; i < s.length(); i++){
            char ch = s.charAt(i);
            boolean paired = Character.isHighSurrogate(ch) && i + 1 < s.length() && Character.isLowSurrogate(s.charAt(i + 1))
                || Character.isLowSurrogate(ch) && i > 0 && Character.isHighSurrogate(s.charAt(i - 1));
            if(ch == '"' || ch == '\\') b.append('\\');
            if(ch < 0x20 || Character.isSurrogate(ch) && !paired) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static String hex(byte[] bytes){
        StringBuilder b = new StringBuilder();
        for(byte x : bytes) b.append(String.format("%02x", x & 0xff));
        return b.toString();
    }

    static StringJoiner list(){
        return new StringJoiner(", ", "[", "]");
    }

    static StringJoiner lines(){
        return new StringJoiner(",\n", "[\n", "\n]");
    }

    // Character.isWhitespace

    static String whitespace(){
        StringJoiner j = list();
        for(int c = 0; c <= 0xffff; c++) if(Character.isWhitespace((char)c)) j.add(c + "");
        return j + "\n";
    }

    // The lane's enums without behavior: their constants' names in order, by the port's module under src/core.

    static String enums(){
        StringJoiner j = lines();
        j.add("\"input/PlaceMode\": " + names(mindustry.input.PlaceMode.values()));
        return "{" + j.toString().substring(1, j.toString().length() - 1) + "}\n";
    }

    static String names(Enum<?>[] values){
        StringJoiner j = list();
        for(Enum<?> value : values) j.add(string(value.name()));
        return j.toString();
    }

    // ui/layout

    static class Node extends TreeNode<Node>{
    }

    /**
     * Trees by their nodes' parents (-1 for the root, node 0) and sizes, each laid out by RowTreeLayout,
     * RadialTreeLayout and BranchTreeLayout with each option. "nulls" says a leaf's children are null, not empty, which
     * only BranchTreeLayout takes. "twice" lays the first tree out before the second, with one BranchTreeLayout.
     */
    static String treeLayout(){
        Random rand = new Random(4321);
        StringJoiner cases = lines();
        for(int t = 0; t < 30; t++){
            int count = t < 8 ? t + 1 : 2 + rand.nextInt(t < 27 ? 24 : 70);
            // How far back a node's parent can be: a small reach makes deep trees, a large one wide ones.
            int reach = 1 + rand.nextInt(t % 3 == 0 ? 3 : count);
            int[] parents = new int[count];
            float[] widths = new float[count], heights = new float[count];
            boolean even = t % 4 == 0;
            for(int i = 0; i < count; i++){
                parents[i] = i == 0 ? -1 : Math.max(0, i - 1 - rand.nextInt(reach));
                widths[i] = even ? 40f : 5f + rand.nextFloat() * 90f;
                heights[i] = even ? 40f : 5f + rand.nextFloat() * 60f;
            }
            boolean nulls = t % 5 == 4;
            StringJoiner p = list(), w = list(), h = list(), layouts = lines();
            for(int i = 0; i < count; i++){
                p.add(parents[i] + "");
                w.add(bits(widths[i]));
                h.add(bits(heights[i]));
            }
            if(!nulls){
                layouts.add(laid("row", "", new RowTreeLayout(), nodes(parents, widths, heights, false)));
                layouts.add(laid("radial", "", new RadialTreeLayout(), nodes(parents, widths, heights, false)));
            }
            for(TreeLocation location : TreeLocation.values()){
                for(TreeAlignment alignment : TreeAlignment.values()){
                    BranchTreeLayout layout = new BranchTreeLayout();
                    layout.rootLocation = location;
                    layout.alignment = alignment;
                    if(t % 2 == 1){
                        layout.gapBetweenLevels = rand.nextFloat() * 70f;
                        layout.gapBetweenNodes = rand.nextFloat() * 30f;
                    }
                    String options = ", \"location\": \"" + location.name() + "\", \"alignment\": \"" + alignment.name()
                        + "\", \"levels\": " + bits(layout.gapBetweenLevels) + ", \"nodes\": " + bits(layout.gapBetweenNodes);
                    String first = laid("branch", options, layout, nodes(parents, widths, heights, nulls));
                    layouts.add(first);
                    if(location == TreeLocation.left && alignment == TreeAlignment.center){
                        // The same layout again on a tree of half the size: its levels and bounds only grow.
                        float[] w2 = widths.clone(), h2 = heights.clone();
                        for(int i = 0; i < count; i++){
                            w2[i] /= 2f;
                            h2[i] /= 2f;
                        }
                        layouts.add(laid("branchAgain", options, layout, nodes(parents, w2, h2, nulls)));
                    }
                }
            }
            cases.add("{\"parents\": " + p + ", \"widths\": " + w + ", \"heights\": " + h + ", \"nulls\": " + nulls
                + ", \"layouts\": " + layouts + "}");
        }
        // Forests of uneven subtrees: the root's children in turn, each with a random tree of its own depth under it, so
        // that contours of different depths meet and shift. Half of the time a child has a forest of chains under it, each
        // deeper than the last or shallower, so that both contours run on through threads, whose offsets the next child
        // meets.
        for(int t = 0; t < 100; t++){
            IntSeq parents = IntSeq.with(-1);
            int subtrees = 3 + rand.nextInt(3);
            for(int s = 0; s < subtrees; s++){
                int from = parents.size;
                parents.add(0);
                if(t % 2 == 0){
                    int chains = 2 + rand.nextInt(4);
                    boolean deeper = rand.nextBoolean();
                    for(int c = 0; c < chains; c++){
                        int depth = (deeper ? c : chains - 1 - c) * 2 + 1 + rand.nextInt(2);
                        for(int k = 0; k < depth; k++) parents.add(k == 0 ? from : parents.size - 1);
                    }
                }else{
                    int size = rand.nextInt(14), reach = 1 + rand.nextInt(5);
                    for(int k = 0; k < size; k++) parents.add(Math.max(from, parents.size - 1 - rand.nextInt(reach)));
                }
            }
            int count = parents.size;
            float[] widths = new float[count], heights = new float[count];
            StringJoiner p = list(), w = list(), h = list(), layouts = lines();
            int[] depths = new int[count];
            for(int i = 0; i < count; i++){
                // Under chains, deeper nodes are wider, so they are the ones that meet.
                if(i > 0) depths[i] = depths[parents.get(i)] + 1;
                widths[i] = 5f + rand.nextFloat() * (t % 2 == 0 ? depths[i] * 70f : 90f);
                heights[i] = 5f + rand.nextFloat() * 60f;
                p.add(parents.get(i) + "");
                w.add(bits(widths[i]));
                h.add(bits(heights[i]));
            }
            BranchTreeLayout layout = new BranchTreeLayout();
            layout.rootLocation = TreeLocation.values()[t % 4];
            layout.alignment = TreeAlignment.values()[t % 3];
            layout.gapBetweenLevels = rand.nextFloat() * 70f;
            layout.gapBetweenNodes = rand.nextFloat() * 3f;
            layouts.add(laid("branch", ", \"location\": \"" + layout.rootLocation.name() + "\", \"alignment\": \"" + layout.alignment.name()
                + "\", \"levels\": " + bits(layout.gapBetweenLevels) + ", \"nodes\": " + bits(layout.gapBetweenNodes), layout,
                nodes(parents.toArray(), widths, heights, false)));
            cases.add("{\"parents\": " + p + ", \"widths\": " + w + ", \"heights\": " + h + ", \"nulls\": false, \"layouts\": " + layouts + "}");
        }

        for(Object[] found : FOUND){
            int[] parents = (int[])found[0];
            float[] widths = (float[])found[1], heights = new float[parents.length];
            Arrays.fill(heights, 10f);
            StringJoiner p = list(), w = list(), h = list();
            for(int i = 0; i < parents.length; i++){
                p.add(parents[i] + "");
                w.add(bits(widths[i]));
                h.add(bits(heights[i]));
            }
            BranchTreeLayout layout = new BranchTreeLayout();
            layout.gapBetweenNodes = 1f;
            cases.add("{\"parents\": " + p + ", \"widths\": " + w + ", \"heights\": " + h + ", \"nulls\": false, \"layouts\": [" + laid("branch",
                ", \"location\": \"top\", \"alignment\": \"awayFromRoot\", \"levels\": " + bits(10f) + ", \"nodes\": " + bits(1f), layout, nodes(parents, widths, heights, false)) + "]}");
        }

        // The defaults: a new layout's options and a new node's public fields.
        BranchTreeLayout layout = new BranchTreeLayout();
        Rect r = layout.getBounds();
        RadialTreeLayout radial = new RadialTreeLayout();
        Node node = new Node();
        StringJoiner locations = list(), alignments = list();
        for(TreeLocation l : TreeLocation.values()) locations.add(string(l.name()));
        for(TreeAlignment a : TreeAlignment.values()) alignments.add(string(a.name()));
        String defaults = "{\"locations\": " + locations + ", \"alignments\": " + alignments + ", \"location\": " + string(layout.rootLocation.name())
            + ", \"alignment\": " + string(layout.alignment.name()) + ", \"levels\": " + bits(layout.gapBetweenLevels) + ", \"nodes\": " + bits(layout.gapBetweenNodes)
            + ", \"bounds\": [" + bits(r.x) + ", " + bits(r.y) + ", " + bits(r.width) + ", " + bits(r.height) + "], \"radial\": [" + bits(radial.startRadius)
            + ", " + bits(radial.delta) + "], \"node\": {\"width\": " + node.width + ", \"height\": " + node.height + ", \"x\": " + node.x + ", \"y\": " + node.y
            + ", \"mode\": " + node.mode + ", \"prelim\": " + node.prelim + ", \"change\": " + node.change + ", \"shift\": " + node.shift + ", \"cachedWidth\": "
            + node.cachedWidth + ", \"number\": " + node.number + ", \"leaves\": " + node.leaves + "}}";
        return "{\"defaults\": " + defaults + ",\n\"cases\": " + cases + "}\n";
    }

    /**
     * Trees that tell one rounding or sign in BranchTreeLayout from another, found by comparing the port with a changed
     * copy of it over random trees: random ones rarely do. Each is its nodes' parents and widths, and is laid out with a
     * gap of 1 between nodes.
     */
    static final Object[][] FOUND = {
        // moveSubtree's share
        {new int[]{-1, 0, 1, 0, 0, 0, 2, 5, 7, 8, 8, 7, 8, 10, 5}, new float[]{1f, 23f, 59f, 78f, 32f, 88f, 182f, 112f, 71f, 314f, 205f, 173f, 253f, 195f, 4f}},
        // sOPlus's shift
        {new int[]{-1, 0, 0, 2, 3, 3, 2, 3, 6, 6, 5, 10, 10, 10, 11, 12, 12, 16, 17, 16, 19, 16, 18, 19, 21, 19, 23, 22, 23, 27, 24, 27, 30, 28, 32, 30, 32, 31, 37, 37, 38, 37, 40, 38, 39, 39, 41, 46, 47, 46, 44, 46, 47, 50, 48, 50, 53, 53, 57, 55, 54, 59, 60, 60, 59, 64, 60}, new float[]{1f, 8.09003639f, 59.6193695f, 165.809311f, 177.420609f, 28.6855507f, 141.65477f, 63.2795105f, 279.416687f, 27.2721767f, 260.464294f, 362.928406f, 97.1780853f, 472.336273f, 405.991821f, 494.575226f, 523.819824f, 552.324158f, 370.258118f, 187.820923f, 775.066406f, 431.398102f, 77.9821472f, 560.311462f, 60.7504501f, 343.739624f, 419.594025f, 289.111664f, 366.564453f, 207.280563f, 447.131042f, 94.3830719f, 37.5695419f, 549.77478f, 782.992126f, 864.462646f, 724.930542f, 710.336304f, 192.761002f, 830.674377f, 551.929138f, 258.639923f, 189.666046f, 372.905609f, 1061.17175f, 130.142944f, 479.090576f, 654.811707f, 847.356567f, 109.117043f, 638.241272f, 1141.776f, 994.008789f, 924.624451f, 837.754822f, 1586.71631f, 180.486404f, 1142.0929f, 1500.4574f, 360.641388f, 1437.8291f, 387.717896f, 1870.05603f, 645.807495f, 643.411804f, 735.591248f, 1181.09338f}},
        // sIPlus's sum
        {new int[]{-1, 0, 1, 0, 2, 2, 3, 3, 5, 8, 7, 4, 8, 10, 13, 14}, new float[]{1f, 66.695694f, 13.9714518f, 37.7855072f, 40.6097527f, 184.003113f, 189.683426f, 51.492054f, 78.1770859f, 332.82077f, 134.509857f, 11.9070263f, 498.262909f, 117.269981f, 89.8635788f, 44.7157097f}},
        // sOMinus's sum
        {new int[]{-1, 0, 0, 0, 2, 0, 2, 5, 5, 7, 4, 7, 11, 8, 10, 13, 15, 16, 15, 14, 17, 16, 20, 20, 23, 19, 23, 26, 25, 25, 24, 30, 26, 27, 33, 32, 33, 33, 36, 34}, new float[]{1f, 65f, 99f, 97f, 183f, 77f, 4f, 40f, 53f, 276f, 297f, 20f, 386f, 137f, 154f, 310f, 113f, 90f, 205f, 167f, 415f, 482f, 356f, 710f, 643f, 298f, 292f, 295f, 186f, 470f, 592f, 654f, 486f, 339f, 738f, 42f, 1106f, 1083f, 1146f, 35f}},
        // the left thread's mode
        {new int[]{-1, 0, 0, 1, 0, 4, 2, 3, 4, 4, 7, 8, 10, 9, 10, 10, 15, 13, 16, 18, 19, 17, 18, 22, 19, 22, 22}, new float[]{1f, 83f, 12f, 53f, 3f, 166f, 81f, 143f, 113f, 130f, 268f, 82f, 76f, 191f, 350f, 394f, 389f, 186f, 593f, 523f, 758f, 138f, 780f, 586f, 806f, 270f, 657f}},
        // executeShifts' shift
        {new int[]{-1, 0, 0, 0, 0, 0, 5, 1, 7, 7, 5, 9, 9, 8, 10, 13, 14, 12, 12, 18, 17, 17, 16, 19, 18, 20, 23, 24, 26, 28, 29, 29, 31, 29, 33, 33, 31, 32}, new float[]{1f, 58.1828918f, 66.933876f, 59.4663696f, 43.3482132f, 64.2698135f, 187.152603f, 92.1539612f, 238.228577f, 12.2866716f, 140.82431f, 10.8539715f, 144.512939f, 285.149109f, 46.4472275f, 169.983459f, 89.5150375f, 211.878662f, 255.696777f, 591.425964f, 492.567871f, 433.887939f, 220.171021f, 660.873718f, 354.996063f, 181.747452f, 76.70121f, 227.025238f, 123.416908f, 359.246155f, 453.809998f, 417.621002f, 745.145081f, 1007.77588f, 96.301239f, 523.53949f, 29.227705f, 190.012955f}},
        // executeShifts' step
        {new int[]{-1, 0, 1, 0, 0, 0, 5, 3, 4, 5, 7, 10, 6, 12, 9, 11, 13, 13, 12, 16, 19, 19, 16, 17, 19, 21, 25}, new float[]{1f, 16.7059116f, 75.0718002f, 28.701849f, 21.3659325f, 83.4176865f, 152.335464f, 166.113312f, 79.7430344f, 26.1469116f, 239.456268f, 89.9955368f, 22.3917351f, 288.088776f, 68.2658539f, 334.20929f, 214.858658f, 101.764122f, 343.641418f, 237.641953f, 656.207458f, 327.295654f, 327.728821f, 209.106155f, 655.69043f, 182.390167f, 747.760681f}},
    };

    static Node[] nodes(int[] parents, float[] widths, float[] heights, boolean nulls){
        Node[] nodes = new Node[parents.length];
        for(int i = 0; i < nodes.length; i++){
            nodes[i] = new Node();
            nodes[i].width = widths[i];
            nodes[i].height = heights[i];
        }
        for(int i = 0; i < nodes.length; i++){
            Seq<Node> children = new Seq<>();
            for(int k = 0; k < nodes.length; k++) if(parents[k] == i) children.add(nodes[k]);
            nodes[i].children = nulls && children.isEmpty() ? null : children.toArray(Node.class);
            nodes[i].parent = parents[i] == -1 ? null : nodes[parents[i]];
        }
        return nodes;
    }

    static String laid(String name, String options, TreeLayout layout, Node[] nodes){
        layout.layout(nodes[0]);
        StringJoiner xs = list(), ys = list();
        for(Node node : nodes){
            xs.add(bits(node.x));
            ys.add(bits(node.y));
        }
        String bounds = "";
        if(layout instanceof BranchTreeLayout branch){
            Rect r = branch.getBounds();
            StringJoiner sizes = list();
            for(int i = 0; i < branch.getLevelCount(); i++) sizes.add(bits(branch.getSizeOfLevel(i)));
            bounds = ", \"bounds\": [" + bits(r.x) + ", " + bits(r.y) + ", " + bits(r.width) + ", " + bits(r.height)
                + "], \"sizes\": " + sizes;
        }
        if(layout instanceof RadialTreeLayout){
            StringJoiner numbers = list(), leaves = list();
            for(Node node : nodes){
                numbers.add(node.number + "");
                leaves.add(node.leaves + "");
            }
            bounds = ", \"numbers\": " + numbers + ", \"leaves\": " + leaves;
        }
        return "{\"layout\": \"" + name + "\"" + options + ", \"x\": " + xs + ", \"y\": " + ys + bounds + "}";
    }

    // ui/builder

    static byte[] bytes(NodeBuilder<?> node){
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        node.write(new Writes(new DataOutputStream(out)));
        return out.toByteArray();
    }

    /** What parsing a source gives: its text, written back, and its bytes, or the error's class and message. */
    static String parsed(String source){
        String in = "{\"source\": " + string(source);
        TableBuilder root;
        try{
            root = UiDslParser.parse(source);
        }catch(RuntimeException e){
            return in + ", \"error\": " + string(e.getClass().getSimpleName()) + ", \"message\": " + string(e.getMessage()) + "}";
        }
        return in + ", \"text\": " + string(root.toString()) + ", \"bytes\": \"" + hex(bytes(root)) + "\"}";
    }

    static final String[] SOURCES = {
        "", " \n\t ", "row", "row row\nrow", "space", "label: hello", "label: \"hello world\"",
        "label: \"two\\nlines \\\"quoted\\\" back\\\\slash \\t\"", "image: \"cat\"", "image: cat { size: 32 }",
        "table { width: 100 height: 50.5 growX: true row label: \"a\" { wrap: true } }",
        "table{background:button margin:4 pane{style:noBarPane label:x{color:ff0000aa}}}",
        "// a comment\nlabel: x // another\nrow // end", "button: \"@ok\" {\n  icon: ok\n  clicked: yes\n  disabled: false\n}",
        "width: 1e3 height: -0 size: 0.1 pad: 1.5e-3 margin: 16777217 padTop: 3000000000 padLeft: 1e30 padRight: NaN",
        "width: Infinity height: -Infinity size: 1f pad: 0x10 padTop: .5 padBottom: 5. margin: +3",
        "text: \"true\" text: true text: \"false\" text: false text: \"12\" text: 12 text: \"\"", "text: //x\n", "text: \"//x\" text: \"//\" text: \"/x\"",
        "text: a\\b text: a]b text: \"a\\\\b\"",
        "text: a//b", "text: \"a:b\" hint: \"{\" hint: \"}\" hint: a\"b", "label: \"unterminated", "label: \"ends in \\",
        "label: \"ends in \\\"", "label:", "label: }", "label: {", "}", "{", "table {", "table { label: a", "table { row } }",
        "nonsense", "all", "valueOf", "width", "width { }", "width {", "text { label: x }", "\"quoted\"", ": x", "table: x { label: y }",
        "row: 5", "row { }", "label\u2003:\u3000wide", "label: a\u00a0b", "label: \u00e9\u4e2d\ud83d\ude00", "\ud83d\ude00", "label: x\n\n\n\ud83d\ude00: 3",
        "label: \"\u2028\"", "label: \u2007x", "label: \u205fx", "label: \u001cx", "table { }}", "label: a { b }", "slider { min: 0 max: 10 step: 0.5 defaultValue: 3 }",
        "buttonTable { clicked: go margin: 3 label: a image: b }", "stack { image: a label: b }", "defaults { pad: 4 size: 40 } button: a",
        "check: on { checked: true group: g }", "field: abc { hint: \"type here\" maxLength: 20 enter: done }", "imageButton { icon: x style: clearNonei }",
        "label: \"\\", "/ /", "/", "pane row row /", "//\nrow", "///\nrow", "width: \"5\" wrap: \"true\"", "label: \"a\" b", "label: \"a\"b: c", "label : \"a\"", "label :\"a\" row", "table{table{table{table{space}}}}",
        "width: 9223372036854775807 height: -9223372036854775808 size: 9223372036854775806000", "colspan: 2147483648 pad: 123456.789",
        "label:\"a\rb\tc\"", "label: 'single'", "color: ffffffff color: 00000000 color: 11111111 color: 1e5"
    };

    static final String[] TOKENS = {
        "table", "pane", "stack", "label", "image", "button", "imageButton", "field", "check", "slider", "space", "defaults",
        "buttonTable", "row", "row", "text", "wrap", "region", "width", "pad", "color", "grow", "{", "{", "{", "}", "}", "}", ":", ":", ":", ":",
        "\"a b\"", "\"x\\ny\"", "\"\"", "true", "false", "12", "0.25", "-7", "1e9", "hello", "@key", "\n", "\n", "// c\n", "\"", "\u2003", "bogus"
    };

    /** The calls of one method of a builder, by reflection: the arguments, then the node's text and bytes after. */
    static String called(String factory, NodeBuilder<?> node, Method method, Object[] args) throws Exception{
        StringJoiner a = list();
        for(Object arg : args){
            if(arg instanceof String s) a.add(string(s));
            else if(arg instanceof Float f) a.add("{\"float\": " + bits(f) + "}");
            else if(arg instanceof Color c) a.add("{\"color\": [" + bits(c.r) + ", " + bits(c.g) + ", " + bits(c.b) + ", " + bits(c.a) + "]}");
            else if(arg instanceof Scaling s) a.add("{\"enum\": " + string(s.name()) + ", \"ordinal\": " + s.ordinal() + "}");
            else if(arg instanceof NodeBuilder<?> n) a.add("{\"node\": \"" + hex(bytes(n)) + "\"}");
            else a.add(arg.toString());
        }
        Object result = method.invoke(node, args);
        if(result != node) throw new IllegalStateException(method + " doesn't return its node");
        return "{\"factory\": \"" + factory + "\", \"method\": \"" + method.getName() + "\", \"args\": " + a + ", \"text\": "
            + string(node.toString()) + ", \"bytes\": \"" + hex(bytes(node)) + "\"}";
    }

    static Object[][] arguments(Class<?>[] types){
        if(types.length == 0) return new Object[][]{{}};
        Class<?> type = types[0];
        if(type == String.class) return new Object[][]{{"some text"}, {"ok"}, {""}, {"12"}, {"a\nb\u4e2d"}, {"true"}, {"false"}, {"//x"}, {"/x"}, {"a\\b"}, {"a]b"}};
        if(type == float.class) return new Object[][]{{0f}, {-0f}, {1f}, {0.1f}, {-12.5f}, {1e10f}, {Float.MAX_VALUE}, {Float.NaN}, {(float)Long.MAX_VALUE}, {(float)Long.MIN_VALUE}};
        if(type == int.class) return new Object[][]{{0}, {3}, {16777217}, {-5}};
        if(type == boolean.class) return new Object[][]{{true}, {false}};
        if(type == Color.class) return new Object[][]{{new Color(1f, 0.5f, 0.25f, 0.75f)}, {new Color(0f, 0f, 0f, 0f)}};
        if(type == Scaling.class) return new Object[][]{{Scaling.fit}, {Scaling.stretch}};
        if(type == NodeBuilder.class) return new Object[][]{{UiBuilder.label("inner").wrap()}, {UiBuilder.space()}};
        throw new IllegalStateException("no arguments for " + type);
    }

    static String uiBuilder() throws Exception{
        StringJoiner parses = lines();
        for(String source : SOURCES) parses.add(parsed(source));
        Random rand = new Random(99);
        for(int i = 0; i < 900; i++){
            StringBuilder source = new StringBuilder();
            int count = 1 + rand.nextInt(i % 3 == 0 ? 4 : 9);
            for(int k = 0; k < count; k++) source.append(k == 0 ? "" : " ").append(TOKENS[rand.nextInt(TOKENS.length)]);
            parses.add(parsed(source.toString()));
        }

        String[] factories = {"table", "stack", "pane", "image", "check", "space", "defaults", "buttonTable", "label", "button", "imageButton", "field", "slider"};
        StringJoiner calls = lines();
        for(String factory : factories){
            Class<?> type = make(factory).getClass();
            Method[] methods = type.getMethods();
            Arrays.sort(methods, Comparator.comparing(Method::getName).thenComparing(m -> Arrays.toString(m.getParameterTypes())));
            for(Method m : methods){
                if(m.isBridge() || Modifier.isStatic(m.getModifiers()) || !NodeBuilder.class.isAssignableFrom(m.getReturnType())) continue;
                m.setAccessible(true);
                for(Object[] args : arguments(m.getParameterTypes())) calls.add(called(factory, make(factory), m, args));
            }
        }

        StringJoiner makes = lines();
        NodeBuilder<?>[] made = {UiBuilder.image("cat"), UiBuilder.check("box"), UiBuilder.slider(0.1f, 7f, 1f / 3f), UiBuilder.parse("label: a row")};
        for(NodeBuilder<?> node : made) makes.add("\"" + hex(bytes(node)) + "\"");

        StringJoiner keys = list();
        for(UiKey key : UiKey.values()) keys.add("\"" + key.name() + "\"");

        // Bytes NodeBuilder.read refuses, by the error's class.
        StringJoiner reads = lines();
        String[] bad = {"", "00", "0000", "0d0000", "3d0000", "ff0000", "000001000e05", "00000100ff00", "000001000e", "0000010000030d0000", "000001000e0400", "0800010000030a0000"};
        for(String text : bad){
            byte[] in = new byte[text.length() / 2];
            for(int i = 0; i < in.length; i++) in[i] = (byte)Integer.parseInt(text.substring(2 * i, 2 * i + 2), 16);
            String result;
            try{
                result = ", \"text\": " + string(NodeBuilder.read(new Reads(new DataInputStream(new ByteArrayInputStream(in)))).toString());
            }catch(RuntimeException e){
                result = ", \"error\": " + string(e.getClass().getSimpleName());
            }
            reads.add("{\"bytes\": \"" + text + "\"" + result + "}");
        }

        StringJoiner results = lines();
        String[] ids = {"name", "count", "on", "empty", "\u4e2d", "missing"};
        for(int i = 0; i < 24; i++){
            MenuResult result = i % 4 == 0 ? new MenuResult() : new MenuResult(i % 4 == 1 ? "ok" : "cancel");
            result.token = i == 0 ? 0 : rand.nextLong();
            StringJoiner puts = list();
            for(int k = 0; k < i % 7; k++){
                String id = k < 5 ? ids[rand.nextInt(5)] : "id" + rand.nextInt(100);
                Object value = switch(rand.nextInt(3)){
                    case 0 -> "text" + rand.nextInt(10);
                    case 1 -> rand.nextInt(3) == 0 ? (Object)(float)rand.nextInt(20) : (Object)(rand.nextFloat() * 100f);
                    default -> rand.nextBoolean();
                };
                result.values.put(id, value);
                puts.add("[" + string(id) + ", " + (value instanceof String s ? string(s) : value instanceof Float f ? "{\"float\": " + bits(f) + "}" : value.toString()) + "]");
            }
            StringJoiner gets = list();
            for(String id : ids){
                gets.add("[" + string(result.getString(id)) + ", " + string(result.getString(id, "def")) + ", " + bits(result.getFloat(id)) + ", "
                    + bits(result.getFloat(id, 5.5f)) + ", " + result.getBool(id) + ", " + result.getBool(id, true) + "]");
            }
            results.add("{\"result\": " + string(result.result) + ", \"token\": \"" + String.format("%016x", result.token) + "\", \"puts\": " + puts
                + ", \"cancelled\": " + result.wasCancelled() + ", \"ok\": " + result.is("ok") + ", \"null\": " + result.is(null)
                + ", \"gets\": " + gets + ", \"text\": " + string(result.toString()) + "}");
        }
        StringJoiner names = list();
        for(String id : ids) names.add(string(id));

        // Entry.toString, of each type of value.
        Field entries = NodeBuilder.class.getDeclaredField("entries");
        entries.setAccessible(true);
        StringJoiner texts = list();
        for(Object entry : (Seq<?>)entries.get(UiBuilder.parse("width: 5 height: 0.5 grow: true id: name row label: x"))) texts.add(string(entry.toString()));

        return "{\"keys\": " + keys + ",\n\"parses\": " + parses + ",\n\"calls\": " + calls + ",\n\"makes\": " + makes + ",\n\"reads\": " + reads
            + ",\n\"entries\": " + texts + ",\n\"limits\": [" + MenuResult.maxResultLen + ", " + MenuResult.maxValueLen + ", " + MenuResult.maxTotalStringLen + ", "
            + MenuResult.maxTotalValues + "],\n\"ids\": " + names + ",\n\"results\": " + results + "}\n";
    }

    static NodeBuilder<?> make(String factory){
        return switch(factory){
            case "table" -> UiBuilder.table();
            case "stack" -> UiBuilder.stack();
            case "pane" -> UiBuilder.pane();
            case "image" -> UiBuilder.image();
            case "check" -> UiBuilder.check();
            case "space" -> UiBuilder.space();
            case "defaults" -> UiBuilder.defaults();
            case "buttonTable" -> UiBuilder.buttonTable();
            case "label" -> UiBuilder.label("made");
            case "button" -> UiBuilder.button("made");
            case "imageButton" -> UiBuilder.imageButton("made");
            case "field" -> UiBuilder.field("made");
            case "slider" -> UiBuilder.slider(0f, 1f, 0.1f);
            default -> throw new IllegalStateException(factory);
        };
    }

    static String points(Seq<Point2> points){
        StringJoiner j = new StringJoiner(",", "[", "]");
        for(Point2 p : points) j.add(p.x + "," + p.y);
        return j.toString();
    }

    @SuppressWarnings("unchecked")
    static <T> T allocate(Class<T> type) throws Exception{
        Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        return (T)((sun.misc.Unsafe)field.get(null)).allocateInstance(type);
    }

    /** Placement: its lines and areas for random corners, then its path finding, node spacing and bridges in worlds. */
    static String placement() throws Exception{
        Random rand = new Random(47);
        StringJoiner lines = lines();
        for(int i = 0; i < 60; i++){
            int span = i < 20 ? 3 : 24;
            int x = rand.nextInt(20) - 5, y = rand.nextInt(20) - 5, x2 = x + rand.nextInt(2 * span + 1) - span, y2 = y + rand.nextInt(2 * span + 1) - span;
            int size = 1 + rand.nextInt(4), rotation = rand.nextInt(4), max = rand.nextInt(3) == 0 ? 0 : 1 + rand.nextInt(span);
            boolean snap = rand.nextInt(3) == 0;
            float scaling = new float[]{1f, 0.7f, 1.35f}[i % 3];
            Block block = new Block[]{Blocks.router, Blocks.copperWallLarge, Blocks.airFactory, Blocks.coreFoundation}[i % 4];
            StringJoiner j = new StringJoiner(", ", "{", "}");
            j.add("\"in\": [" + x + ", " + y + ", " + x2 + ", " + y2 + ", " + size + ", " + rotation + ", " + max + ", " + snap + ", " + bits(scaling) + ", " + string(block.name) + "]");
            j.add("\"line\": " + points(Placement.normalizeLine(x, y, x2, y2)));
            j.add("\"steps\": " + points(Placement.pathfindLine(false, x, y, x2, y2)));
            j.add("\"rectangle\": " + points(Placement.normalizeRectangle(x, y, x2, y2, size)));
            var area = Placement.normalizeArea(x, y, x2, y2, rotation, snap, max);
            j.add("\"area\": [" + area.x + ", " + area.y + ", " + area.x2 + ", " + area.y2 + ", " + area.rotation + "]");
            var draw = Placement.normalizeDrawArea(block, x, y, x2, y2, snap, max, scaling);
            j.add("\"draw\": [" + bits(draw.x) + ", " + bits(draw.y) + ", " + bits(draw.x2) + ", " + bits(draw.y2) + "]");
            lines.add(j.toString());
        }

        Vars.player = Player.create();
        Vars.player.team(Team.sharded);
        Vars.control = allocate(Control.class);
        Vars.control.input = allocate(DesktopInput.class);

        StringJoiner worlds = lines();
        for(int i = 0; i < 16; i++) worlds.add(placementWorld(rand, i));
        return "{\"lines\": " + lines + ",\n\"worlds\": " + worlds + "}\n";
    }

    static String placementWorld(Random rand, int index){
        int w = 18 + index, h = 14;
        // How many tiles in ten hold something: from open ground to a maze.
        int density = index % 6;
        Vars.state.rules = new Rules();
        // The sun's rules let every planet's blocks be built.
        mindustry.type.Planet planet = index % 2 == 1 ? Planets.sun : index % 6 == 4 ? Planets.erekir : Planets.serpulo;
        Vars.state.rules.planet = planet;
        Vars.world = new World();
        Vars.world.resize(w, h);
        Vars.world.tiles.fill();
        for(Tile tile : Vars.world.tiles) tile.setFloor(Blocks.stone.asFloor());

        Block[] blocks = {Blocks.stoneWall, Blocks.copperWall, Blocks.boulder, Blocks.conveyor, Blocks.titaniumConveyor, Blocks.junction, Blocks.duct, Blocks.conduit, Blocks.router, Blocks.plastaniumConveyor};
        StringJoiner tiles = list();
        for(Tile tile : Vars.world.tiles){
            if(rand.nextInt(10) < density){
                int pick = rand.nextInt(20);
                if(pick < 3){
                    tile.setFloor((pick == 0 ? Blocks.water : Blocks.deepwater).asFloor());
                }else{
                    // Mostly belts, some of them other teams'.
                    Block block = pick < 13 ? blocks[pick - 3] : Blocks.conveyor;
                    int team = rand.nextInt(8);
                    tile.setBlock(block, team == 0 ? Team.derelict : team == 1 ? Team.crux : Team.sharded, rand.nextInt(4));
                }
            }
        }
        // A belt to follow, with a turn, and a loop.
        for(int x = 2; x < 9; x++) Vars.world.tile(x, 3).setBlock(Blocks.conveyor, Team.sharded, x == 8 ? 1 : 0);
        for(int y = 4; y < 7; y++) Vars.world.tile(8, y).setBlock(Blocks.titaniumConveyor, Team.sharded, 1);
        int[][] loop = {{12, 9, 0}, {13, 9, 1}, {13, 10, 2}, {12, 10, 3}};
        for(int[] l : loop) Vars.world.tile(l[0], l[1]).setBlock(Blocks.conveyor, Team.sharded, l[2]);

        for(Tile tile : Vars.world.tiles){
            if(tile.floor() == Blocks.stone && tile.block() == Blocks.air) continue;
            Building next = tile.build instanceof mindustry.world.blocks.distribution.ChainedBuilding chain ? chain.next() : null;
            tiles.add("[" + tile.x + "," + tile.y + "," + string(tile.floor().name) + "," + string(tile.block().name) + "," + tile.team().id + "," + (tile.build == null ? 0 : tile.build.rotation)
                + "," + (tile.build instanceof mindustry.world.blocks.distribution.ChainedBuilding) + (next == null ? "" : "," + next.tile.x + "," + next.tile.y) + "]");
        }

        StringJoiner paths = lines();
        for(int i = 0; i < 12; i++){
            int x = rand.nextInt(w), y = rand.nextInt(h), x2 = rand.nextInt(w + 1), y2 = rand.nextInt(h);
            boolean setting = i != 0;
            Block block = new Block[]{Blocks.conveyor, null, Blocks.itemBridge, Blocks.duct}[i % 4];
            arc.Core.settings.put("conveyorpathfinding", setting);
            Vars.control.input.block = block;
            paths.add("[" + x + "," + y + "," + x2 + "," + y2 + "," + setting + "," + (block == null ? "null" : string(block.name)) + "," + points(Placement.pathfindLine(true, x, y, x2, y2)) + "]");
        }

        StringJoiner upgrades = lines();
        int[][] ends = {{2, 3, 8, 6}, {2, 3, 8, 5}, {4, 3, 6, 3}, {5, 3, 8, 9}, {12, 9, 0, 0}, {13, 10, 12, 9}, {1, 1, 4, 5}, {2, 3, 2, 3}};
        Vars.control.input.block = Blocks.titaniumConveyor;
        for(int[] e : ends) upgrades.add("[" + e[0] + "," + e[1] + "," + e[2] + "," + e[3] + "," + points(Placement.upgradeLine(e[0], e[1], e[2], e[3])) + "]");

        StringJoiner nodes = lines();
        Block[] nodeBlocks = {Blocks.itemBridge, Blocks.phaseConveyor, Blocks.illuminator, Blocks.ductBridge, Blocks.bridgeConduit};
        for(int i = 0; i < 10; i++){
            int x = rand.nextInt(w), y = rand.nextInt(h), x2 = rand.nextInt(w), y2 = rand.nextInt(h);
            Block block = nodeBlocks[i % nodeBlocks.length];
            Seq<Point2> path = new Seq<>();
            for(Point2 p : i % 3 == 2 ? Placement.pathfindLine(false, x, y, x2, y2) : Placement.normalizeLine(x, y, x2, y2)) path.add(p.cpy());
            String before = points(path);
            block.changePlacementPath(path, i % 4);
            nodes.add("[" + string(block.name) + "," + (i % 4) + "," + before + "," + points(path) + "]");
        }

        StringJoiner bridges = lines();
        Block[] belts = {Blocks.conveyor, Blocks.duct, Blocks.conduit, Blocks.titaniumConveyor, Blocks.armoredDuct};
        for(int i = 0; i < 20; i++){
            boolean across = i % 2 == 0;
            int x = across ? rand.nextInt(4) : rand.nextInt(w), y = across ? rand.nextInt(h) : rand.nextInt(4);
            int x2 = across ? w - 1 - rand.nextInt(4) : x, y2 = across ? y : h - 1 - rand.nextInt(4);
            if(i % 3 == 0){ int t = x; x = x2; x2 = t; t = y; y = y2; y2 = t; }
            if(i == 7) x2 = x + 1;
            Block block = belts[i % belts.length];
            int rotation = i == 11 ? 1 : Placement.normalizeArea(x, y, x2, y2, 0, false, 0).rotation;
            Seq<BuildPlan> plans = new Seq<>();
            for(Point2 p : Placement.pathfindLine(false, x, y, x2, y2)) plans.add(new BuildPlan(p.x, p.y, rotation, block));
            String in = x + "," + y + "," + x2 + "," + y2 + "," + rotation;
            block.handlePlacementLine(plans);
            StringJoiner out = new StringJoiner(",", "[", "]");
            for(BuildPlan p : plans){
                out.add("[" + p.x + "," + p.y + "," + p.rotation + "," + string(p.block.name) + (p.config instanceof Point2 c ? "," + c.x + "," + c.y : "") + "]");
            }
            bridges.add("[" + string(block.name) + "," + in + "," + out + "]");
        }
        return "{\"w\": " + w + ", \"h\": " + h + ", \"planet\": " + string(planet.name) + ", \"tiles\": " + tiles + ",\n\"paths\": " + paths + ",\n\"upgrades\": " + upgrades + ",\n\"nodes\": " + nodes
            + ",\n\"bridges\": " + bridges + "}";
    }

    /** A shape and its color. */
    record Shape(int color, String text){
    }

    /** A batch that notes a dot for a circle, a box for another region and the box around a quad. */
    static final class Shapes extends arc.graphics.g2d.Batch{
        final List<List<Shape>> out = List.of(new ArrayList<>(), new ArrayList<>(), new ArrayList<>());

        void box(int kind, float x, float y, float w, float h, float color){
            out.get(kind).add(new Shape(Float.floatToRawIntBits(color), "[" + bits(color) + "," + x + "," + y + "," + w + "," + h + "]"));
        }

        /**
         * The graph draws its lines in the order of a hash table keyed by identity after a unit is toggled, which differs
         * from run to run. Each line has a color of its own, so the dots, and the quads that join them, go by color here.
         * What a line draws keeps its order, and so do the quads after the lines'.
         */
        void sortLines(){
            List<Shape> dots = out.get(0);
            long colors = dots.stream().map(Shape::color).distinct().count();
            Comparator<Shape> byColor = Comparator.comparing(Shape::color);
            dots.sort(byColor);
            out.get(2).subList(0, (int)(dots.size() - colors)).sort(byColor);
        }

        String text(int kind){
            StringJoiner joined = list();
            for(Shape shape : out.get(kind)) joined.add(shape.text);
            return joined.toString();
        }

        @Override
        protected void draw(Texture texture, float[] v, int offset, int count){
            for(int i = offset; i < offset + count; i += 24){
                float x = Math.min(Math.min(v[i], v[i + 6]), Math.min(v[i + 12], v[i + 18])), y = Math.min(Math.min(v[i + 1], v[i + 7]), Math.min(v[i + 13], v[i + 19]));
                float x2 = Math.max(Math.max(v[i], v[i + 6]), Math.max(v[i + 12], v[i + 18])), y2 = Math.max(Math.max(v[i + 1], v[i + 7]), Math.max(v[i + 13], v[i + 19]));
                box(2, x, y, x2 - x, y2 - y, v[i + 2]);
            }
        }

        @Override
        protected void draw(arc.graphics.g2d.TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            box(region == Core.atlas.find("circle") ? 0 : 1, x, y, width, height, colorPacked);
        }

        @Override
        protected void flush(){
        }
    }

    static class Sheet extends Texture{
        Sheet(){
            width = height = 201;
        }

        @Override
        public boolean isDisposed(){
            return false;
        }
    }

    /**
     * WaveGraph, built and drawn as upstream does, with an empty font: what it draws after each step of a random script of
     * scrolls, pans, pinches, mode changes and unit toggles.
     */
    static String waveGraph() throws Exception{
        Core.atlas = new arc.graphics.g2d.TextureAtlas();
        for(String name : new String[]{"white", "circle", "error"}) Core.atlas.addRegion(name, new Sheet(), 0, 0, 201, 201);
        Core.atlas.setErrorRegion("error");
        Shapes[] shapes = {null};
        int[] mouse = {0, 0};
        Core.input = new arc.mock.MockInput(){
            @Override
            public int mouseX(){
                return mouse[0];
            }

            @Override
            public int mouseY(){
                return mouse[1];
            }
        };
        var data = new arc.graphics.g2d.Font.FontData();
        data.capHeight = 13f;
        var font = new arc.graphics.g2d.Font(data, new arc.graphics.g2d.TextureRegion(new Sheet()), false);
        mindustry.ui.Fonts.outline = mindustry.ui.Fonts.def = font;
        var button = new arc.scene.ui.TextButton.TextButtonStyle();
        button.font = font;
        mindustry.ui.Styles.fullTogglet = mindustry.ui.Styles.flatt = button;
        Core.scene = allocate(arc.scene.Scene.class);
        Field defaults = arc.scene.Scene.class.getDeclaredField("styleDefaults");
        defaults.setAccessible(true);
        defaults.set(Core.scene, new ObjectMap<>());
        Core.scene.addStyle(arc.scene.ui.TextButton.TextButtonStyle.class, button);
        Core.scene.addStyle(arc.scene.ui.Button.ButtonStyle.class, button);
        Core.scene.addStyle(arc.scene.ui.Label.LabelStyle.class, new arc.scene.ui.Label.LabelStyle(font, Color.white));
        Core.scene.addStyle(arc.scene.ui.ScrollPane.ScrollPaneStyle.class, new arc.scene.ui.ScrollPane.ScrollPaneStyle());

        for(var type : Vars.content.units()) type.uiIcon = Core.atlas.white();

        Random rand = new Random(61);
        StringJoiner steps = list();
        for(float value : new float[]{0f, 1f, 1.5f, 2f, 3f, 4.9f, 5f, 7f, 9.99f, 10f, 11f, 20f, 49f, 50f, 99f, 100f, 101f, 499f, 1000f, 123456f}){
            Method next = mindustry.editor.WaveGraph.class.getDeclaredMethod("nextStep", float.class);
            next.setAccessible(true);
            steps.add("[" + bits(value) + ", " + next.invoke(allocate(mindustry.editor.WaveGraph.class), value) + "]");
        }

        mindustry.type.UnitType[] types = {UnitTypes.dagger, UnitTypes.flare, UnitTypes.mace, UnitTypes.zenith, UnitTypes.crawler, UnitTypes.fortress};
        StringJoiner graphs = lines();
        for(int g = 0; g < 4; g++){
            float scale = g == 3 ? 1.5f : 1f;
            Field scl = arc.scene.ui.layout.Scl.class.getDeclaredField("scl");
            scl.setAccessible(true);
            scl.set(null, scale);
            var graph = new mindustry.editor.WaveGraph(){
                @Override
                public boolean clipBegin(float x, float y, float width, float height){
                    return true;
                }

                @Override
                public void clipEnd(){
                }
            };
            // What each group sends in waves -2 to 399.
            StringJoiner groups = list();
            for(int i = 0; i < g * 3; i++){
                SpawnGroup group = new SpawnGroup(types[rand.nextInt(types.length)]);
                group.begin = rand.nextInt(30);
                group.end = group.begin + 5 + rand.nextInt(60);
                group.unitScaling = 1 + rand.nextInt(4);
                group.unitAmount = 1 + rand.nextInt(3);
                group.spacing = 1 + rand.nextInt(3);
                group.max = 10 + rand.nextInt(60);
                graph.groups.add(group);
                StringJoiner spawned = new StringJoiner(",", "[", "]");
                for(int w = -2; w < 400; w++) spawned.add("" + group.getSpawned(w));
                groups.add("[" + string(group.type.name) + ", " + spawned + "]");
            }

            StringJoiner frames = lines();
            var modes = (arc.scene.ui.layout.Table)graph.getChildren().get(2);
            var colors = (arc.scene.ui.layout.Table)graph.getChildren().get(1);
            var area = graph.getChildren().first();
            float width = 640f, height = 300f + g * 20f;
            for(int i = 0; i < 40; i++){
                String did = "null";
                int choice = i == 0 ? -1 : rand.nextInt(9);
                float a = rand.nextInt(2000) / 10f - 100f, b = 40 + rand.nextInt(200), c = 40 + rand.nextInt(200);
                if(choice == 0){
                    int amount = rand.nextInt(9) - 4;
                    for(var l : graph.getListeners()) if(l instanceof arc.scene.event.InputListener in) in.scrolled(null, 0, 0, 0, amount);
                    did = "[\"scroll\", " + amount + "]";
                }else if(choice == 1 || choice == 2){
                    for(var l : graph.getListeners()) if(l instanceof arc.scene.event.ElementGestureListener in) in.pan(null, 0, 0, a, 0);
                    did = "[\"pan\", " + bits(a) + "]";
                }else if(choice == 3){
                    for(var l : graph.getListeners()) if(l instanceof arc.scene.event.ElementGestureListener in) in.zoom(null, b, c);
                    did = "[\"zoom\", " + bits(b) + ", " + bits(c) + "]";
                }else if(choice == 4){
                    for(var l : graph.getListeners()) if(l instanceof arc.scene.event.ElementGestureListener in) in.touchUp(null, 0, 0, 0, arc.input.KeyCode.mouseLeft);
                    did = "[\"end\"]";
                }else if(choice == 5){
                    int mode = rand.nextInt(3);
                    modes.getChildren().get(mode).fireClick();
                    did = "[\"mode\", " + mode + "]";
                }else if(choice == 6){
                    colors.getChildren().first().fireClick();
                    did = "[\"all\"]";
                }else if(choice == 7){
                    var list = (arc.scene.Group)((arc.scene.ui.ScrollPane)colors.getChildren().get(1)).getWidget();
                    if(list.getChildren().size > 0){
                        int at = rand.nextInt(list.getChildren().size);
                        list.getChildren().get(at).fireClick();
                        did = "[\"toggle\", " + at + "]";
                    }
                }
                mouse[0] = rand.nextInt((int)width + 80) - 40;
                mouse[1] = rand.nextInt((int)height + 80) - 40;
                Core.batch = shapes[0] = new Shapes();
                area.setBounds(0f, 0f, width, height);
                area.draw();
                shapes[0].sortLines();
                // The frame's state, then its dots, boxes and lines.
                StringJoiner fields = new StringJoiner(",", "[", "]");
                for(String name : new String[]{"from", "to", "max", "maxTotal", "maxHealth", "pan", "zoom"}){
                    Field field = mindustry.editor.WaveGraph.class.getDeclaredField(name);
                    field.setAccessible(true);
                    Object value = field.get(graph);
                    fields.add(value instanceof Float f ? bits(f) : value.toString());
                }
                frames.add("{\"did\": " + did + ", \"mouse\": [" + mouse[0] + ", " + mouse[1] + "], \"fields\": " + fields + ", \"dots\": " + shapes[0].text(0)
                    + ", \"boxes\": " + shapes[0].text(1) + ", \"lines\": " + shapes[0].text(2) + "}");
            }
            graphs.add("{\"scale\": " + bits(scale) + ", \"width\": " + width + ", \"height\": " + height + ", \"groups\": " + groups + ",\n\"frames\": " + frames + "}");
        }

        StringJoiner tints = list();
        Method color = mindustry.editor.WaveGraph.class.getDeclaredMethod("color", mindustry.type.UnitType.class);
        color.setAccessible(true);
        var plain = allocate(mindustry.editor.WaveGraph.class);
        for(var type : Vars.content.units()) tints.add("[" + string(type.name) + ", " + ((arc.graphics.Color)color.invoke(plain, type)).rgba() + "]");
        Core.batch = null;
        return "{\"steps\": " + steps + ",\n\"colors\": " + tints + ",\n\"graphs\": " + graphs + "}\n";
    }

    // editor: MapEditor, its tools, tiles and operations

    static void setFinal(Object object, Class<?> type, String name, Object value) throws Exception{
        Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        var unsafe = (sun.misc.Unsafe)field.get(null);
        unsafe.putObject(object, unsafe.objectFieldOffset(type.getDeclaredField(name)), value);
    }

    /** What the editor told the renderer since the last step, a call a line. */
    static StringBuilder told = new StringBuilder();

    static void tell(String name, int... values){
        told.append(name);
        for(int value : values) told.append(' ').append(value);
        told.append('\n');
    }

    /**
     * What was told, with each run of buildings to draw anew sorted: updateProximity goes over a building's neighbors in
     * the order of a hash set, which the port doesn't keep (Tile.luau's header).
     */
    static String toldInOrder(){
        String[] lines = told.toString().split("\n");
        for(int i = 0; i < lines.length; i++){
            int end = i;
            while(end < lines.length && lines[end].startsWith("building")) end++;
            Arrays.sort(lines, i, end);
            i = Math.max(i, end - 1);
        }
        return told.length() == 0 ? "" : String.join("\n", lines) + "\n";
    }

    /** The vertices of the last chunk the editor's renderer made. */
    static float[] vertices;

    static class FloorNotes extends mindustry.graphics.FloorRenderer{
        @Override public float[] getVertexBuffer(){ return vertices = new float[1 << 16]; }
        @Override public void recacheTile(Tile tile){ recacheTile(tile.x, tile.y); }
        @Override public void recacheTile(int x, int y){ tell("floor", x, y); }
        @Override public void reload(boolean ignoreWalls){ tell("reloadFloor", ignoreWalls ? 1 : 0); }
    }

    static class BlockNotes extends mindustry.graphics.BlockRenderer{
        @Override public void invalidateTile(Tile tile){ tell("invalidate", tile.x, tile.y); }
        @Override public void addFloorIndex(Tile tile){ tell("addFloor", tile.x, tile.y); }
        @Override public void removeFloorIndex(Tile tile){ tell("removeFloor", tile.x, tile.y); }
        @Override public void recacheWall(Tile tile){ tell("wall", tile.x, tile.y); }
        @Override public void recacheBuilding(mindustry.graphics.BuildingCacheLayer layer, Tile tile){ tell("building", layer.ordinal(), tile.x, tile.y); }
        @Override public void updateShadowTile(Tile tile){ tell("shadow", tile.x, tile.y); }
        @Override public void updateShadows(boolean buildings, boolean terrain){ tell("shadows", buildings ? 1 : 0, terrain ? 1 : 0); }
        @Override public void reload(){ tell("reload"); }
    }

    static class MinimapNotes extends mindustry.graphics.MinimapRenderer{
        @Override public void update(Tile tile){ tell("minimap", tile.x, tile.y); }
    }

    static class SoundNotes extends mindustry.audio.SoundControl{
        @Override public void addAmbientSource(mindustry.audio.AmbientSource source){}
    }

    /**
     * A world whose tiles EditorRenderer.recacheChunk doesn't see, unless seen is set: it would make meshes, which need
     * native buffers.
     */
    static class EditorWorld extends World{
        boolean seen;

        @Override public Tile tile(int x, int y){
            if(seen) return super.tile(x, y);
            boolean chunk = StackWalker.getInstance().walk(frames -> frames.skip(1).findFirst().get().getMethodName().equals("recacheChunk"));
            return chunk ? null : super.tile(x, y);
        }
    }

    /** A tile as text: its blocks, data and building, with a node's links. */
    static String tileText(Tile tile){
        StringBuilder b = new StringBuilder();
        b.append(tile.x).append(' ').append(tile.y).append(' ').append(tile.floor().name).append(' ').append(tile.overlay().name).append(' ').append(tile.block().name);
        b.append(' ').append(tile.data).append(' ').append(tile.floorData).append(' ').append(tile.overlayData).append(' ').append(tile.extraData);
        if(tile.build != null){
            b.append(' ').append(tile.build.tile.x).append(' ').append(tile.build.tile.y).append(' ').append(tile.build.rotation).append(' ').append(tile.build.team.id);
            b.append(' ').append((int)tile.build.x).append(' ').append((int)tile.build.y).append(' ').append(tile.build.enabled ? 1 : 0).append(tile.build.wasVisible ? 1 : 0);
            if(tile.isCenter() && tile.build.config() instanceof Point2 p) b.append(' ').append(p.x).append(',').append(p.y);
            if(tile.isCenter() && tile.build.config() instanceof Point2[] ps) for(Point2 p : ps) b.append(' ').append(p.x).append(',').append(p.y);
        }
        return b.toString();
    }

    /**
     * The sprites of a chunk: the x and y of the first corner, from (0, 0) in quarter units, how it is turned in degrees,
     * its width in units and its color's bits. The native buffer that a chunk's mesh needs is missing here, but the
     * vertices are written before it is asked for.
     */
    static String chunkSprites(mindustry.editor.MapEditor editor, int cx, int cy) throws Exception{
        var world = (EditorWorld)Vars.world;
        world.seen = true;
        Method recache = mindustry.editor.EditorRenderer.class.getDeclaredMethod("recacheChunk", int.class, int.class);
        recache.setAccessible(true);
        try{
            recache.invoke(editor.renderer, cx, cy);
        }catch(InvocationTargetException e){
            if(!(e.getCause() instanceof LinkageError)) throw e;
        }
        world.seen = false;
        StringJoiner sprites = list();
        float pad = Vars.tilesize * 10f, w = editor.width() * Vars.tilesize + pad * 2, h = editor.height() * Vars.tilesize + pad * 2;
        for(int i = 0; vertices[i] != 0f || vertices[i + 1] != 0f; i += 12){
            float[] at = new float[4];
            for(int v = 0; v < 4; v++){
                // The first corner, then the last: along the sprite's width.
                int packed = Float.floatToRawIntBits(vertices[i + (v < 2 ? 0 : 9)]);
                int part = v % 2 == 0 ? packed & 0xffff : packed >>> 16;
                at[v] = part / 65535f * (v % 2 == 0 ? w : h) - pad;
            }
            int turned = Math.round(arc.math.Mathf.angle(at[2] - at[0], at[3] - at[1])) % 360;
            sprites.add("[" + Math.round(at[0] * 4) + ", " + Math.round(at[1] * 4) + ", " + turned + ", " + Math.round(arc.math.Mathf.dst(at[0], at[1], at[2], at[3])) + ", "
                + bits(vertices[i + 1]) + "]");
        }
        return sprites.toString();
    }

    static final String[] editorBlocks = {
        "stone", "grass", "sand-floor", "deep-water", "shallow-water", "tar", "ice", "colored-floor",
        "ore-copper", "ore-lead", "spawn", "pebbles", "ore-wall-tungsten", "remove-ore", "remove-wall",
        "stone-wall", "dune-wall", "cliff", "colored-wall", "boulder", "air",
        "pulverizer", "heat-source", "diode", "battery", "power-node", "power-node-large", "graphite-press", "kiln", "electric-heater", "thorium-reactor", "impact-reactor"
    };

    /**
     * Random strokes of each tool on new maps, with undoing, redoing, resizing and the rest between them. After a step,
     * the hashes of the map (every tile's text) and of what the renderer was told, and the editor's own state.
     */
    static String editor() throws Exception{
        var floor = allocate(FloorNotes.class);
        var blocks = allocate(BlockNotes.class);
        setFinal(blocks, mindustry.graphics.BlockRenderer.class, "floor", floor);
        var renderer = allocate(Renderer.class);
        setFinal(renderer, Renderer.class, "blocks", blocks);
        setFinal(renderer, Renderer.class, "minimap", allocate(MinimapNotes.class));
        Vars.renderer = renderer;
        Vars.control = allocate(Control.class);
        Vars.control.sound = allocate(SoundNotes.class);
        Core.atlas = new arc.graphics.g2d.TextureAtlas();
        for(String name : new String[]{"error", "block-border"}) Core.atlas.addRegion(name, new Sheet(), 0, 0, 32, 32);
        Core.atlas.setErrorRegion("error");
        for(var block : Vars.content.blocks()) block.fullIcon = Core.atlas.addRegion("icon-" + block.name, new Sheet(), 0, 0, block.size * 32, block.size * 32);
        Groups.clear();
        Vars.headless = false;
        Vars.state.set(GameState.State.menu);

        String dump = System.getenv("RODUSTRY_EDITOR_DUMP");
        StringBuilder full = new StringBuilder();
        Random rand = new Random(4096);

        StringJoiner packed = lines();
        for(int i = 0; i < 40; i++){
            int x = rand.nextInt(16384), y = rand.nextInt(16384), type = rand.nextInt(7), value = i % 2 == 0 ? rand.nextInt() : rand.nextInt(600) - 300;
            long op = mindustry.gen.TileOp.get(x, y, (byte)type, value);
            byte data = (byte)rand.nextInt(), floorData = (byte)rand.nextInt(), overlayData = (byte)rand.nextInt();
            packed.add("[" + x + ", " + y + ", " + type + ", " + value + ", " + (op >>> 32) + ", " + (op & 0xffffffffL) + ", "
                + data + ", " + floorData + ", " + overlayData + ", " + mindustry.gen.TileOpData.get(data, floorData, overlayData) + "]");
        }

        StringJoiner maps = lines();
        for(int m = 0; m < 9; m++){
            int width = m == 8 ? 125 : 9 + rand.nextInt(9), height = m == 8 ? 64 : 9 + rand.nextInt(9);
            arc.math.Mathf.rand.setSeed(m);
            Vars.world = new EditorWorld();
            for(String name : new String[]{"colored-floor", "colored-wall"}) Vars.content.block(name).lastConfig = -1;
            for(var tool : mindustry.editor.EditorTool.all) tool.mode = -1;
            var editor = Vars.editor = new mindustry.editor.MapEditor();
            told.setLength(0);
            editor.beginEdit(width, height);
            Field chunks = mindustry.editor.EditorRenderer.class.getDeclaredField("recacheChunks");
            chunks.setAccessible(true);
            StringJoiner steps = lines();
            for(int i = 0; i < (m == 8 ? 16 : 120); i++){
                String did;
                int choice = i < 8 ? 9 : rand.nextInt(30);
                // Two nodes, linked, in a map that is then resized; and walls with data, which a resize clears.
                boolean node = m < 4 && (i == 8 || i == 9);
                if(m < 4 && i == 10) choice = 7;
                boolean resize = m < 4 && i == 12;
                if(m < 4 && i == 11){
                    StringJoiner walls = list();
                    for(int y = 1; y < 7; y++){
                        // The corners too.
                        Tile tile = y == 1 ? Vars.world.tile(0, 0) : y == 2 ? Vars.world.tile(editor.width() - 1, editor.height() - 1) : Vars.world.tile(5, y);
                        tile.setBlock(Vars.content.block("stone-wall"));
                        tile.data = (byte)(1 + rand.nextInt(4));
                        walls.add("[" + tile.x + ", " + tile.y + ", " + tile.data + "]");
                    }
                    did = "[\"dark\", " + walls + "]";
                }else if(node){
                    editor.drawBlock = Vars.content.block("power-node");
                    editor.drawTeam = Team.sharded;
                    editor.rotation = 0;
                    editor.brushSize = 1f;
                    var tool = mindustry.editor.EditorTool.pencil;
                    tool.mode = -1;
                    int x = i == 8 ? 4 : 7, y = i == 8 ? 4 : 5;
                    did = "[\"tool\", \"pencil\", -1, \"power-node\", " + editor.drawTeam.id + ", 0, " + bits(1f) + ", " + x + ", " + y + ", 0, 0, true]";
                    tool.touched(x, y);
                    tool.touchedLine(x, y, 0, 0);
                    editor.flushOp();
                }else if(choice == 0 || choice == 1){
                    editor.undo();
                    did = "[\"undo\"]";
                }else if(choice == 2){
                    editor.redo();
                    did = "[\"redo\"]";
                }else if(resize || choice == 3 && rand.nextInt(3) == 0){
                    int w = editor.width() + rand.nextInt(7) - 3, h = editor.height() + rand.nextInt(7) - 3, sx = rand.nextInt(5) - 2, sy = rand.nextInt(5) - 2;
                    if(resize && m == 0){
                        w = editor.width();
                        h = editor.height();
                        sx = sy = 0;
                    }
                    editor.resize(w, h, sx, sy);
                    did = "[\"resize\", " + w + ", " + h + ", " + sx + ", " + sy + "]";
                }else if(choice == 4 && rand.nextInt(3) == 0){
                    editor.updateRenderer();
                    did = "[\"updateRenderer\"]";
                }else if(choice == 5 && rand.nextInt(3) == 0){
                    editor.addCliffs();
                    did = "[\"addCliffs\"]";
                }else if(choice == 6){
                    editor.showBuildings = rand.nextBoolean();
                    editor.showTerrain = rand.nextBoolean();
                    did = "[\"show\", " + editor.showBuildings + ", " + editor.showTerrain + "]";
                }else if(choice == 7){
                    // Links two of the nodes, or two of the large ones.
                    Seq<Building> found = new Seq<>();
                    String name = m < 4 && i == 10 || rand.nextBoolean() ? "power-node" : "power-node-large";
                    for(Tile tile : Vars.world.tiles) if(tile.build != null && tile.isCenter() && tile.block().name.equals(name)) found.add(tile.build);
                    did = "[\"none\"]";
                    if(found.size > 1){
                        int from = rand.nextInt(found.size);
                        Building a = found.get(from), b = found.get(i == 10 ? (from + 1) % found.size : rand.nextInt(found.size));
                        did = "[\"link\", " + a.tile.x + ", " + a.tile.y + ", " + b.tile.x + ", " + b.tile.y + "]";
                        a.configureAny(b.pos());
                    }
                }else if(choice == 8){
                    editor.drawBlock.lastConfig = null;
                    int config = rand.nextInt();
                    var block = Vars.content.block(rand.nextBoolean() ? "colored-floor" : "colored-wall");
                    block.lastConfig = config;
                    did = "[\"config\", " + string(block.name) + ", " + config + "]";
                }else{
                    var tool = mindustry.editor.EditorTool.all[rand.nextInt(4) == 0 ? 3 : 1 + rand.nextInt(6)];
                    tool.mode = rand.nextInt(tool.altModes.length + 1) - 1;
                    if(tool != mindustry.editor.EditorTool.pick && rand.nextInt(4) != 0) editor.drawBlock = Vars.content.block(editorBlocks[rand.nextInt(editorBlocks.length)]);
                    editor.drawTeam = Team.baseTeams[rand.nextInt(3)];
                    editor.rotation = rand.nextInt(4);
                    editor.brushSize = mindustry.editor.MapEditor.brushSizes[rand.nextInt(m == 8 ? 9 : 5)];
                    int x = rand.nextInt(editor.width() + 2) - 1, y = rand.nextInt(editor.height() + 2) - 1, x2 = rand.nextInt(editor.width()), y2 = rand.nextInt(editor.height());
                    if(m == 8){
                        // Around where its chunks meet.
                        x = 50 + rand.nextInt(20);
                        y = 52 + rand.nextInt(12);
                        editor.brushSize = mindustry.editor.MapEditor.brushSizes[5 + rand.nextInt(4)];
                        if(i % 2 == 0) editor.drawBlock = Vars.content.block(i % 4 == 0 ? "boulder" : "battery");
                    }
                    did = "[\"tool\", " + string(tool.name()) + ", " + tool.mode + ", " + string(editor.drawBlock.name) + ", " + editor.drawTeam.id + ", " + editor.rotation + ", "
                        + bits(editor.brushSize) + ", " + x + ", " + y + ", " + x2 + ", " + y2 + "]";
                    tool.touched(x, y);
                    tool.touchedLine(x, y, x2, y2);
                    if(rand.nextInt(5) != 0){
                        editor.flushOp();
                        did = did.substring(0, did.length() - 1) + ", true]";
                    }
                }
                StringBuilder map = new StringBuilder();
                for(Tile tile : Vars.world.tiles) map.append(tileText(tile)).append('\n');
                var ids = ((IntSet)chunks.get(editor.renderer)).iterator().toArray().toArray();
                Arrays.sort(ids);
                String config = editor.drawBlock.lastConfig instanceof Integer c ? c + "" : "null";
                steps.add("{\"did\": " + did + ", \"map\": " + map.toString().hashCode() + ", \"told\": " + toldInOrder().hashCode() + ", \"chunks\": " + Arrays.toString(ids)
                    + ", \"state\": [" + editor.ops() + ", " + editor.canUndo() + ", " + editor.canRedo() + ", " + string(editor.drawBlock.name) + ", " + config + ", "
                    + Vars.world.tileChanges + ", " + Vars.world.floorChanges + ", " + Groups.build.size() + "]}");
                if(dump != null) full.append("== ").append(m).append(' ').append(i).append(' ').append(did).append('\n').append(map).append("--\n").append(toldInOrder());
                told.setLength(0);
            }
            StringJoiner sprites = lines();
            for(int cx = 0; cx * 60 < editor.width(); cx++) for(int cy = 0; cy * 60 < editor.height(); cy++) sprites.add("[" + cx + ", " + cy + ", " + chunkSprites(editor, cx, cy) + "]");
            maps.add("{\"sprites\": " + sprites + ",\n\"width\": " + width + ", \"height\": " + height + ", \"steps\": " + steps + "}");
            Vars.world.clearBuildings();
            Groups.clear();
        }
        if(dump != null) java.nio.file.Files.write(Paths.get(dump), full.toString().getBytes(StandardCharsets.UTF_8));
        Vars.headless = true;
        return "{\"ops\": " + packed + ",\n\"maps\": " + maps + "}\n";
    }

    // mapView: MapView, with GridImage; Scl and Binding

    /** What was drawn since it was last cleared, as tests/drawn.luau reads it: VectorsView.java says how. */
    static class Drawn extends arc.graphics.g2d.Batch{
        final StringJoiner[] out = {lines()};

        @Override
        protected void draw(Texture texture, float[] v, int offset, int count){
            for(int i = offset; i < offset + count; i += 24){
                StringBuilder s = new StringBuilder("[\"q\", \"white\", " + z + ", \"" + (blending == Blending.normal ? "normal" : "other") + "\", " + bits(v[i + 5]));
                for(int c = i; c < i + 24; c += 6){
                    s.append(", ").append(v[c]).append(", ").append(v[c + 1]).append(", ").append(bits(v[c + 2])).append(", ").append(v[c + 3]).append(", ").append(v[c + 4]);
                }
                out[0].add(s.append("]"));
            }
        }

        @Override
        protected void draw(arc.graphics.g2d.TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            out[0].add("[\"r\", \"white\", " + x + ", " + y + ", " + originX + ", " + originY + ", " + width + ", " + height + ", " + rotation + ", "
                + bits(colorPacked) + ", " + bits(mixColorPacked) + ", " + z + ", \"" + (blending == Blending.normal ? "normal" : "other") + "\", " + region.u + ", " + region.v + ", " + region.u2 + ", " + region.v2 + "]");
        }

        @Override
        protected void flush(){
        }

        String take(){
            String text = out[0].toString();
            out[0] = lines();
            return text;
        }
    }

    /** A texture of one pixel. */
    static class Dot extends Sheet{
        Dot(){
            width = height = 1;
        }
    }

    static class DialogNotes extends mindustry.editor.MapEditorDialog{
        static int resets;
        static boolean shown;

        @Override public void resetSaved(){ resets++; }
        @Override public boolean isShown(){ return shown; }
    }

    static class ConsoleNotes extends mindustry.ui.fragments.ConsoleFragment{
        static boolean shown;

        @Override public boolean shown(){ return shown; }
    }

    static Object field(Object object, Class<?> type, String name) throws Exception{
        Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        return field.get(object);
    }

    static String mapView() throws Exception{
        Field scl = arc.scene.ui.layout.Scl.class.getDeclaredField("scl");
        scl.setAccessible(true);
        Random rand = new Random(77);

        StringJoiner scales = lines();
        var app = Core.app;
        var graphics = Core.graphics;
        for(int i = 0; i < 40; i++){
            var type = i % 4 == 0 ? Application.ApplicationType.desktop : i % 4 == 1 ? Application.ApplicationType.android : i % 4 == 2 ? Application.ApplicationType.iOS : Application.ApplicationType.web;
            float density = rand.nextInt(80) / 16f, addition = rand.nextInt(9) / 4f - 1f, product = rand.nextInt(3) == 0 ? 1f : rand.nextInt(20) / 7f, amount = rand.nextInt(400) / 8f;
            Core.app = new arc.mock.MockApplication(){
                @Override public ApplicationType getType(){ return type; }
            };
            Core.graphics = new arc.mock.MockGraphics(){
                @Override public float getDensity(){ return density; }
            };
            arc.scene.ui.layout.Scl.setAddition(addition);
            arc.scene.ui.layout.Scl.setProduct(product);
            scales.add("[" + string(type.name()) + ", " + bits(density) + ", " + bits(addition) + ", " + bits(product) + ", " + bits(amount) + ", " + bits(arc.scene.ui.layout.Scl.scl(amount)) + ", " + bits(arc.scene.ui.layout.Scl.scl()) + "]");
        }
        Core.app = app;
        Core.graphics = graphics;
        arc.scene.ui.layout.Scl.setAddition(0f);
        arc.scene.ui.layout.Scl.setProduct(1f);

        mindustry.input.Binding.init();
        StringJoiner bindings = lines();
        for(var bind : arc.input.KeyBind.all){
            var axis = bind.defaultValue instanceof arc.input.KeyBind.Axis a ? a : null;
            var code = bind.defaultValue instanceof arc.input.KeyCode k ? k : axis.key;
            bindings.add("[" + string(bind.name) + ", " + string(bind.category) + ", " + (axis != null) + ", " + (code == null ? "null" : string(code.name()))
                + ", " + (axis == null || axis.min == null ? "null" : string(axis.min.name())) + ", " + (axis == null || axis.max == null ? "null" : string(axis.max.name())) + "]");
        }

        StringJoiner tools = lines();
        for(var tool : mindustry.editor.EditorTool.all){
            StringJoiner modes = list();
            for(String mode : tool.altModes) modes.add(string(mode));
            tools.add("[" + string(tool.name()) + ", " + string(tool.key.name()) + ", " + modes + ", " + field(tool, mindustry.editor.EditorTool.class, "edit") + ", " + field(tool, mindustry.editor.EditorTool.class, "draggable") + "]");
        }
        StringJoiner brushes = list();
        for(float size : mindustry.editor.MapEditor.brushSizes) brushes.add(bits(size));

        Vars.headless = false;
        var batch = Core.batch;
        var input = Core.input;
        var gl = Core.gl;
        Core.gl = new arc.mock.MockGL20(); // for ScissorStack
        var drawn = new Drawn();
        Core.batch = drawn;
        Core.atlas.addRegion("white", new Dot(), 0, 0, 1, 1);
        Vars.ui = allocate(UI.class);
        Vars.ui.editor = allocate(DialogNotes.class);
        Vars.ui.consolefrag = allocate(ConsoleNotes.class);
        Class<?> scene = arc.scene.Scene.class;
        Field keyboard = scene.getDeclaredField("keyboardFocus"), scroll = scene.getDeclaredField("scrollFocus"), over = scene.getDeclaredField("mouseOverElement");
        for(Field f : new Field[]{keyboard, scroll, over}) f.setAccessible(true);
        var other = new arc.scene.Element();
        var inside = new arc.scene.Element();
        inside.parent = Vars.ui.editor;
        var text = allocate(arc.scene.ui.TextField.class);
        arc.scene.Element[] focuses = {null, other, inside, text};
        String[] names = {"none", "other", "inside", "field"};
        var codes = new arc.input.KeyCode[]{arc.input.KeyCode.w, arc.input.KeyCode.a, arc.input.KeyCode.s, arc.input.KeyCode.d, arc.input.KeyCode.controlLeft, arc.input.KeyCode.shiftLeft, arc.input.KeyCode.altLeft};
        var buttons = new arc.input.KeyCode[]{arc.input.KeyCode.mouseLeft, arc.input.KeyCode.mouseLeft, arc.input.KeyCode.mouseLeft, arc.input.KeyCode.mouseRight, arc.input.KeyCode.mouseMiddle, arc.input.KeyCode.mouseBack};
        String[] viewBlocks = {"stone", "battery", "graphite-press", "ore-copper", "diode", "thorium-reactor", "sand-floor", "spawn", "stone-wall"};

        StringJoiner views = lines();
        for(int m = 0; m < 8; m++){
            Core.input = new arc.mock.MockInput();
            Vars.mobile = m == 5 || m == 6;
            scl.set(null, m % 3 == 2 ? 1.5f : 1f);
            arc.math.Mathf.rand.setSeed(m);
            Vars.world = new EditorWorld();
            for(var tool : mindustry.editor.EditorTool.all) tool.mode = -1;
            var editor = Vars.editor = new mindustry.editor.MapEditor();
            StringJoiner[] maps = {lines()};
            editor.renderer = new mindustry.editor.EditorRenderer(){
                @Override public void draw(float x, float y, float width, float height){ maps[0].add("[" + bits(x) + ", " + bits(y) + ", " + bits(width) + ", " + bits(height) + "]"); }
            };
            int width = 12 + rand.nextInt(20), height = 12 + rand.nextInt(20);
            editor.beginEdit(width, height);
            DialogNotes.resets = 0;
            DialogNotes.shown = true;
            ConsoleNotes.shown = false;
            Core.scene.marginLeft = m;
            Core.scene.marginBottom = m * 2;
            for(Field f : new Field[]{keyboard, scroll, over}) f.set(Core.scene, null);

            var view = new mindustry.editor.MapView();
            Class<?> type = mindustry.editor.MapView.class;
            var listener = (arc.scene.event.InputListener)view.getListeners().first();
            Field draw = type.getDeclaredField("drawing"), last = type.getDeclaredField("lastTool");
            for(Field f : new Field[]{draw, last}) f.setAccessible(true);
            float w = 200 + rand.nextInt(500), h = 200 + rand.nextInt(500), x0 = rand.nextInt(60), y0 = rand.nextInt(60);
            if(m == 7) w = h = 0.5f;
            view.setBounds(x0, y0, w, h);
            Method project = type.getDeclaredMethod("project", float.class, float.class), unproject = type.getDeclaredMethod("unproject", int.class, int.class);
            for(Method method : new Method[]{project, unproject}) method.setAccessible(true);

            StringJoiner steps = lines();
            for(int i = 0; i < (m == 7 ? 20 : 170); i++){
                float x = rand.nextInt((int)(w * 8) + 1) / 8f, y = rand.nextInt((int)(h * 8) + 1) / 8f;
                boolean drawing = (boolean)draw.get(view);
                int choice = rand.nextInt(drawing ? 14 : 24);
                String did;
                if(drawing && choice < 6){
                    listener.touchDragged(null, x, y, 0);
                    did = "[\"drag\", " + bits(x) + ", " + bits(y) + "]";
                }else if(drawing && choice < 10){
                    var button = buttons[rand.nextInt(buttons.length)];
                    listener.touchUp(null, x, y, 0, button);
                    did = "[\"up\", " + bits(x) + ", " + bits(y) + ", " + string(button.name()) + "]";
                }else if(choice < 2){
                    listener.mouseMoved(null, x, y);
                    did = "[\"move\", " + bits(x) + ", " + bits(y) + "]";
                }else if(choice < 10){
                    int pointer = rand.nextInt(8) == 0 ? 1 : 0;
                    var button = buttons[rand.nextInt(buttons.length)];
                    boolean result = listener.touchDown(null, x, y, pointer, button);
                    did = "[\"down\", " + bits(x) + ", " + bits(y) + ", " + pointer + ", " + string(button.name()) + ", " + result + "]";
                }else if(choice == 10){
                    float a = rand.nextInt(400) - 200, b = rand.nextInt(400) - 200;
                    view.pan(x, y, a, b);
                    did = "[\"pan\", " + bits(a) + ", " + bits(b) + "]";
                }else if(choice == 11){
                    float a = rand.nextInt(4000), b = rand.nextInt(4000);
                    view.zoom(a, b);
                    did = "[\"zoom\", " + bits(a) + ", " + bits(b) + "]";
                }else if(choice < 14){
                    // Some keys, a scroll, then a frame.
                    StringJoiner keys = list();
                    for(var code : codes){
                        boolean down = Core.input.keyDown(code);
                        if(rand.nextInt(4) != 0) continue;
                        if(down) Core.input.getKeyboard().keyUp(code); else Core.input.getKeyboard().keyDown(code);
                        keys.add("[" + string(code.name()) + ", " + !down + "]");
                    }
                    float amount = rand.nextInt(3) == 0 ? rand.nextInt(9) - 4 : 0;
                    if(amount != 0) Core.input.getKeyboard().scrolled(0, amount);
                    Time.delta = 0.5f + rand.nextInt(8) / 4f;
                    view.act(Time.delta);
                    did = "[\"act\", " + keys + ", " + bits(amount) + ", " + bits(Time.delta) + "]";
                    Core.input.getKeyboard().postUpdate();
                }else if(choice < 17){
                    int focus = rand.nextInt(focuses.length);
                    boolean scrolls = rand.nextInt(3) != 0, hovers = rand.nextInt(3) != 0;
                    DialogNotes.shown = rand.nextInt(5) != 0;
                    ConsoleNotes.shown = rand.nextInt(5) == 0;
                    keyboard.set(Core.scene, focuses[focus]);
                    scroll.set(Core.scene, scrolls ? view : other);
                    over.set(Core.scene, hovers ? view : other);
                    did = "[\"focus\", " + string(names[focus]) + ", " + scrolls + ", " + hovers + ", " + DialogNotes.shown + ", " + ConsoleNotes.shown + "]";
                }else if(choice == 17 && rand.nextInt(4) == 0){
                    view.center();
                    did = "[\"center\"]";
                }else if(choice == 18){
                    view.setGrid(!view.isGrid());
                    did = "[\"grid\"]";
                }else{
                    var tool = mindustry.editor.EditorTool.all[rand.nextInt(7)];
                    tool.mode = rand.nextInt(tool.altModes.length + 1) - 1;
                    // Straight lines, often enough for a drag of one.
                    if(rand.nextInt(4) == 0){
                        tool = mindustry.editor.EditorTool.line;
                        tool.mode = 1;
                    }
                    view.setTool(tool);
                    editor.drawBlock = Vars.content.block(viewBlocks[rand.nextInt(viewBlocks.length)]);
                    editor.brushSize = mindustry.editor.MapEditor.brushSizes[rand.nextInt(6)];
                    did = "[\"tool\", " + string(tool.name()) + ", " + tool.mode + ", " + string(editor.drawBlock.name) + ", " + bits(editor.brushSize) + "]";
                }
                StringBuilder map = new StringBuilder();
                for(Tile tile : Vars.world.tiles) map.append(tileText(tile)).append('\n');
                var p = (Point2)project.invoke(view, x, y);
                int px = p.x, py = p.y;
                var v = new Vec2((Vec2)unproject.invoke(view, px, py));
                String picture = "null";
                if(i % 14 == 13){
                    view.draw();
                    picture = "{\"maps\": " + maps[0] + ", \"drawn\": " + drawn.take() + "}";
                    maps[0] = lines();
                }
                var lastTool = (mindustry.editor.EditorTool)last.get(view);
                StringJoiner numbers = list();
                for(String name : new String[]{"offsetx", "offsety", "zoom", "mousex", "mousey"}) numbers.add(bits((float)field(view, type, name)));
                for(String name : new String[]{"lastx", "lasty", "startx", "starty"}) numbers.add("" + field(view, type, name));
                steps.add("{\"did\": " + did + ", \"at\": [" + bits(x) + ", " + bits(y) + ", " + px + ", " + py + ", " + bits(v.x) + ", " + bits(v.y) + "], \"map\": " + map.toString().hashCode()
                    + ", \"numbers\": " + numbers + ", \"state\": [" + string(view.getTool().name()) + ", " + (lastTool == null ? "null" : string(lastTool.name())) + ", " + draw.get(view) + ", "
                    + string(editor.drawBlock.name) + ", " + editor.canUndo() + ", " + DialogNotes.resets + "], \"picture\": " + picture + "}");
            }
            views.add("{\"width\": " + width + ", \"height\": " + height + ", \"bounds\": [" + bits(x0) + ", " + bits(y0) + ", " + bits(w) + ", " + bits(h) + "], \"mobile\": " + Vars.mobile
                + ", \"scale\": " + bits((float)scl.get(null)) + ", \"margins\": [" + m + ", " + m * 2 + "], \"steps\": " + steps + "}");
            Vars.world.clearBuildings();
            Groups.clear();
        }
        Vars.mobile = false;
        Vars.headless = true;
        Core.batch = batch;
        Core.input = input;
        Core.gl = gl;
        scl.set(null, 1f);
        return "{\"scales\": " + scales + ",\n\"bindings\": " + bindings + ",\n\"tools\": " + tools + ",\n\"brushes\": " + brushes + ",\n\"views\": " + views + "}\n";
    }

    // arc.scene: Scene, Element, Group, the listeners, the actions, the viewports and the drawables.

    static final String[] sceneKeys = {"mouseLeft", "mouseRight", "a", "enter"};
    static final String[] interps = {null, "linear", "smooth", "smooth2", "pow2", "pow3In", "pow3Out", "slope"};
    static final int[] aligns = {Align.center, Align.left, Align.right, Align.top, Align.bottom, Align.topLeft, Align.topRight, Align.bottomLeft, Align.bottomRight};

    static float floatField(Object object, Class<?> type, String name) throws Exception{
        return ((Number)field(object, type, name)).floatValue();
    }

    /** Drawn, with a region's corners left out when it is a whole texture, as tests/drawn.luau writes them. */
    static class SceneDrawn extends Drawn{
        @Override
        protected void draw(arc.graphics.g2d.TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            boolean whole = region.u == 0 && region.v == 0 && region.u2 == 1 && region.v2 == 1;
            out[0].add("[\"r\", \"white\", " + x + ", " + y + ", " + originX + ", " + originY + ", " + width + ", " + height + ", " + rotation + ", "
                + bits(colorPacked) + ", " + bits(mixColorPacked) + ", " + z + ", \"" + (blending == Blending.normal ? "normal" : "other") + "\""
                + (whole ? "" : ", " + region.u + ", " + region.v + ", " + region.u2 + ", " + region.v2) + "]");
        }
    }

    static class SceneGraphics extends arc.mock.MockGraphics{
        int width, height, requests;
        String cursor = "none";

        @Override public int getWidth(){ return width; }
        @Override public int getHeight(){ return height; }
        @Override public int getBackBufferWidth(){ return width; }
        @Override public int getBackBufferHeight(){ return height; }
        @Override public void requestRendering(){ requests++; }
        @Override public void setSystemCursor(arc.Graphics.Cursor.SystemCursor cursor){ this.cursor = cursor.name(); }
    }

    /** One scene, given random steps. Each is written with what it returned, what was told on the way and what changed. */
    static class SceneRun{
        final Random rand;
        final int index;
        final arc.scene.Scene scene;
        final SceneGraphics graphics = new SceneGraphics();
        final SceneDrawn drawn = new SceneDrawn();
        final List<arc.scene.Element> elements = new ArrayList<>();
        final List<String> kinds = new ArrayList<>(), last = new ArrayList<>();
        final List<arc.scene.event.EventListener> listeners = new ArrayList<>();
        final StringJoiner steps = lines();
        StringJoiner told = list();
        String lastScene = "";
        int counter;
        boolean cancels;
        /** Whether the tree mostly stays as it is, for the input to find. */
        final boolean calm;

        SceneRun(int index) throws Exception{
            this.index = index;
            calm = index >= 4;
            rand = new Random(4000 + index);
            // An event keeps what reset() leaves, so each run starts with new ones.
            Field pools = arc.util.pooling.Pools.class.getDeclaredField("typePools");
            pools.setAccessible(true);
            ((ObjectMap<?, ?>)pools.get(null)).clear();
            graphics.width = 300 + index * 20;
            graphics.height = 240 + index * 10;
            Core.graphics = graphics;
            Core.input = new arc.mock.MockInput();
            Core.app = new arc.mock.MockApplication(){
                @Override public ApplicationType getType(){ return index % 4 == 3 ? ApplicationType.android : index % 4 == 2 ? ApplicationType.web : ApplicationType.desktop; }
            };
            Core.batch = drawn;
            Core.scene = scene = new arc.scene.Scene();
            if(index % 3 == 1){
                scene.marginLeft = 8;
                scene.marginRight = 3;
                scene.marginTop = 5;
                scene.marginBottom = 11;
            }
            elements.add(scene.root);
            kinds.add("root");
            for(int i = 1; i < 15; i++){
                String kind = i < 5 ? "group" : i == 5 ? "clipper" : i % 2 == 0 ? "toggle" : "box";
                int id = i;
                kinds.add(kind);
                elements.add(kind.equals("group") ? new arc.scene.Group(){
                    @Override public void layout(){ tell("layout", id); }
                    @Override public void childrenChanged(){ tell("childrenChanged", id); }
                } : kind.equals("clipper") ? new Clipper(id) : kind.equals("toggle") ? new Toggle(id) : new Box(id));
            }
            for(int i = 0; i < elements.size(); i++) last.add("");
        }

        int id(Object element){
            for(int i = 0; i < elements.size(); i++) if(elements.get(i) == element) return i;
            return -1;
        }

        void tell(Object... parts){
            StringJoiner s = list();
            for(Object part : parts) s.add(json(part));
            told.add(s.toString());
        }

        /** A value: an element is ["e", its index], a float ["f", its bits], a point ["v", x, y], a key ["k", name]. */
        String json(Object value){
            if(value == null) return "null";
            if(value instanceof Float f) return "[\"f\", " + bits(f) + "]";
            if(value instanceof arc.scene.Element e) return "[\"e\", " + id(e) + "]";
            if(value instanceof Vec2 v) return "[\"v\", " + bits(v.x) + ", " + bits(v.y) + "]";
            if(value instanceof arc.input.KeyCode k) return "[\"k\", " + string(k.name()) + "]";
            if(value instanceof Enum<?> e) return string(e.name());
            if(value instanceof String s) return string(s);
            if(value instanceof Character c) return (int)c + "";
            if(value instanceof Raw r) return r.text;
            if(value instanceof Integer || value instanceof Boolean) return value.toString();
            throw new IllegalArgumentException(value.getClass() + "");
        }

        record Raw(String text){}

        class Box extends arc.scene.Element{
            final int id;

            Box(int id){ this.id = id; }

            @Override public void layout(){ SceneRun.this.tell("layout", id); }
            @Override public float getPrefWidth(){ return 10 + id; }
            @Override public float getPrefHeight(){ return 20 - id; }
            @Override public void rotationChanged(){ SceneRun.this.tell("rotationChanged", id); }

            @Override
            public void draw(){
                super.draw();
                arc.math.Mat t = arc.graphics.g2d.Draw.trans();
                SceneRun.this.tell("draw", id, x, y, width, height, parentAlpha, t.val[0], t.val[1], t.val[3], t.val[4], t.val[6], t.val[7]);
            }
        }

        class Toggle extends Box implements arc.scene.utils.Disableable{
            boolean disabled;

            Toggle(int id){ super(id); }

            @Override public boolean isDisabled(){ return disabled; }
            @Override public void setDisabled(boolean disabled){ this.disabled = disabled; }
        }

        class Clipper extends arc.scene.Group{
            final int id;

            Clipper(int id){ this.id = id; }

            @Override
            public void draw(){
                boolean clipped = clipBegin();
                SceneRun.this.tell("clip", id, clipped);
                if(!clipped) return;
                Rect r = arc.graphics.g2d.ScissorStack.peek();
                SceneRun.this.tell("scissor", r.x, r.y, r.width, r.height);
                super.draw();
                clipEnd();
            }
        }

        // The listeners.

        Object[] of(int id, String name, arc.scene.event.InputEvent e, Object... more){
            List<Object> parts = new ArrayList<>(List.of(name, id));
            for(Object part : more) parts.add(part);
            for(Object part : new Object[]{e.type, e.targetActor, e.listenerActor, e.relatedActor, e.stageX, e.stageY, e.pointer, e.keyCode, e.scrollAmountX, e.scrollAmountY, e.character, e.capture, e.handled, e.isTouchFocusCancel()}) parts.add(part);
            return parts.toArray();
        }

        class Note extends arc.scene.event.InputListener{
            final int id, answers;
            final String trick, on;

            Note(int id, int answers, String trick, String on){
                this.id = id;
                this.answers = answers;
                this.trick = trick;
                this.on = on;
            }

            boolean told(int bit, String name, arc.scene.event.InputEvent e, Object... more){
                SceneRun.this.tell(of(id, name, e, more));
                if(on.equals(e.type.name())){
                    switch(trick){
                        case "stop" -> e.stop();
                        case "cancel" -> e.cancel();
                        case "handle" -> e.handle();
                        case "remove" -> e.targetActor.remove();
                        case "focus" -> e.listenerActor.requestKeyboard();
                        case "scroll" -> e.listenerActor.requestScroll();
                        case "cancelTouch" -> scene.cancelTouchFocus();
                        case "drop" -> e.listenerActor.removeListener(this);
                        case "except" -> scene.cancelTouchFocusExcept(this, e.listenerActor);
                    }
                }
                return (answers & 1 << bit) != 0;
            }

            @Override public boolean touchDown(arc.scene.event.InputEvent e, float x, float y, int pointer, arc.input.KeyCode button){ return told(0, "touchDown", e, x, y, pointer, button); }
            @Override public void touchUp(arc.scene.event.InputEvent e, float x, float y, int pointer, arc.input.KeyCode button){ told(0, "touchUp", e, x, y, pointer, button); }
            @Override public void touchDragged(arc.scene.event.InputEvent e, float x, float y, int pointer){ told(0, "touchDragged", e, x, y, pointer); }
            @Override public boolean mouseMoved(arc.scene.event.InputEvent e, float x, float y){ return told(1, "mouseMoved", e, x, y); }
            @Override public void enter(arc.scene.event.InputEvent e, float x, float y, int pointer, arc.scene.Element from){ told(0, "enter", e, x, y, pointer, from); }
            @Override public void exit(arc.scene.event.InputEvent e, float x, float y, int pointer, arc.scene.Element to){ told(0, "exit", e, x, y, pointer, to); }
            @Override public boolean scrolled(arc.scene.event.InputEvent e, float x, float y, float amountX, float amountY){ return told(2, "scrolled", e, x, y, amountX, amountY); }
            @Override public boolean keyDown(arc.scene.event.InputEvent e, arc.input.KeyCode key){ return told(3, "keyDown", e, key); }
            @Override public boolean keyUp(arc.scene.event.InputEvent e, arc.input.KeyCode key){ return told(4, "keyUp", e, key); }
            @Override public boolean keyTyped(arc.scene.event.InputEvent e, char character){ return told(5, "keyTyped", e, character); }
        }

        class Gesture extends arc.scene.event.ElementGestureListener{
            final int id;

            Gesture(int id, float square){
                super(square, 1e6f, 1e6f, 0f);
                this.id = id;
            }

            @Override public void touchDown(arc.scene.event.InputEvent e, float x, float y, int pointer, arc.input.KeyCode button){ SceneRun.this.tell(of(id, "touchDown", e, x, y, pointer, button, getTouchDownTarget())); }
            @Override public void touchUp(arc.scene.event.InputEvent e, float x, float y, int pointer, arc.input.KeyCode button){ SceneRun.this.tell(of(id, "touchUp", e, x, y, pointer, button)); }
            @Override public void tap(arc.scene.event.InputEvent e, float x, float y, int count, arc.input.KeyCode button){ SceneRun.this.tell(of(id, "tap", e, x, y, count, button)); }
            @Override public void pan(arc.scene.event.InputEvent e, float x, float y, float dx, float dy){ SceneRun.this.tell(of(id, "pan", e, x, y, dx, dy)); }
            @Override public void fling(arc.scene.event.InputEvent e, float x, float y, arc.input.KeyCode button){ SceneRun.this.tell(of(id, "fling", e, x, y, button)); }
            @Override public void zoom(arc.scene.event.InputEvent e, float from, float to){ SceneRun.this.tell(of(id, "zoom", e, from, to)); }
            @Override public void pinch(arc.scene.event.InputEvent e, Vec2 a, Vec2 b, Vec2 c, Vec2 d){ SceneRun.this.tell(of(id, "pinch", e, a, b, c, d)); }
        }

        /** What a click listener's own numbers are. */
        void tellClick(int id, arc.scene.event.ClickListener l){
            tell("click", id, l.isPressed(), l.isOver(), l.getTapCount(), l.inTapSquare(), l.getTouchDownX(), l.getTouchDownY(), l.getPressedPointer(), l.getPressedButton());
        }

        String addListener() throws Exception{
            int id = listeners.size(), target = rand.nextInt(elements.size());
            boolean capture = rand.nextInt(5) == 0;
            int choice = rand.nextInt(13);
            String text;
            arc.scene.event.EventListener listener;
            if(choice < 5){
                String[] tricks = {"none", "stop", "cancel", "handle", "remove", "focus", "scroll", "cancelTouch", "drop", "except"};
                String[] types = {"touchDown", "touchUp", "touchDragged", "mouseMoved", "enter", "exit", "scrolled", "keyDown", "keyUp", "keyTyped"};
                String trick = tricks[rand.nextInt(tricks.length)], on = types[rand.nextInt(types.length)];
                // Upstream adds the touch focus to the element's scene, so what leaves it then would throw.
                if(trick.equals("remove") && on.equals("touchDown")) trick = "none";
                int answers = rand.nextInt(64) | (rand.nextInt(3) != 0 ? 1 : 0);
                listener = new Note(id, answers, trick, on);
                text = "\"note\", " + answers + ", " + string(trick) + ", " + string(on);
            }else if(choice < 8){
                String[] types = {"plain", "hand", "ibeam"};
                String type = types[rand.nextInt(3)];
                boolean enabled = rand.nextInt(4) != 0, check = rand.nextBoolean();
                String key = rand.nextInt(4) == 0 ? null : sceneKeys[rand.nextInt(2)];
                float interval = rand.nextInt(4) == 0 ? 0 : 1e8f, square = rand.nextInt(30);
                boolean stop = rand.nextInt(4) == 0;
                arc.scene.event.ClickListener click;
                if(type.equals("hand")){
                    click = new arc.scene.event.HandCursorListener(() -> enabled, check){
                        @Override public void clicked(arc.scene.event.InputEvent e, float x, float y){ SceneRun.this.tell("clicked", id, x, y); }
                    };
                }else if(type.equals("ibeam")){
                    click = new arc.scene.event.IbeamCursorListener(){
                        @Override public void clicked(arc.scene.event.InputEvent e, float x, float y){ SceneRun.this.tell("clicked", id, x, y); }
                    };
                }else{
                    click = new arc.scene.event.ClickListener(){
                        @Override public void clicked(arc.scene.event.InputEvent e, float x, float y){ SceneRun.this.tell("clicked", id, x, y); }
                    };
                }
                click.setButton(key == null ? null : arc.input.KeyCode.valueOf(key));
                click.setTapCountInterval(interval);
                click.setTapSquareSize(square);
                Field stops = arc.scene.event.ClickListener.class.getDeclaredField("stop");
                stops.setAccessible(true);
                stops.set(click, stop);
                listener = click;
                text = "\"click\", " + string(type) + ", " + enabled + ", " + check + ", " + string(key) + ", " + (interval == 0 ? 0 : 1) + ", " + (int)square + ", " + stop;
            }else if(choice < 10){
                int square = 1 + rand.nextInt(30);
                listener = new Gesture(id, square);
                text = "\"gesture\", " + square;
            }else if(choice == 10){
                // At most one cancels gaining the focus: two would hand it to and fro for ever, upstream too.
                String refuses = !cancels && rand.nextBoolean() ? "gain" : "none";
                if(refuses.equals("gain")) cancels = true;
                listener = new arc.scene.event.FocusListener(){
                    @Override public void keyboardFocusChanged(FocusEvent e, arc.scene.Element element, boolean focused){ note("keyboard", e, element, focused); }
                    @Override public void scrollFocusChanged(FocusEvent e, arc.scene.Element element, boolean focused){ note("scroll", e, element, focused); }

                    void note(String kind, FocusEvent e, arc.scene.Element element, boolean focused){
                        SceneRun.this.tell("focus", id, kind, element, focused, e.type, e.relatedActor, e.listenerActor);
                        if(focused && refuses.equals("gain")) e.cancel();
                    }
                };
                text = "\"focus\", " + string(refuses);
            }else if(choice == 11){
                listener = new arc.scene.event.ChangeListener(){
                    @Override public void changed(ChangeEvent e, arc.scene.Element actor){ SceneRun.this.tell("changed", id, actor, e.listenerActor); }
                };
                text = "\"change\"";
            }else{
                boolean answer = rand.nextBoolean(), resize = rand.nextBoolean();
                if(resize){
                    listener = new arc.scene.event.ResizeListener(){
                        @Override public void resized(){ SceneRun.this.tell("resized", id); }
                    };
                    text = "\"resize\"";
                }else{
                    listener = new arc.scene.event.VisibilityListener(){
                        @Override public boolean shown(){ SceneRun.this.tell("shown", id); return answer; }
                        @Override public boolean hidden(){ SceneRun.this.tell("hidden", id); return answer; }
                    };
                    text = "\"visibility\", " + answer;
                }
            }
            listeners.add(listener);
            boolean added = capture ? elements.get(target).addCaptureListener(listener) : elements.get(target).addListener(listener);
            return "[\"listen\", " + target + ", " + capture + ", " + text + "], " + added;
        }

        /** The listeners an element's own methods make. */
        String easy(){
            int id = listeners.size(), target = rand.nextInt(elements.size());
            arc.scene.Element e = elements.get(target);
            String[] names = {"dragged", "scrolled", "clicked", "clickedKey", "clickedTweak", "tapped", "hovered", "exited", "released", "changed", "keyDown", "keyDownKey"};
            String name = names[rand.nextInt(names.length)];
            switch(name){
                case "dragged" -> e.dragged((x, y) -> tell("easy", id, x, y));
                case "scrolled" -> e.scrolled(x -> tell("easy", id, x));
                case "clicked" -> e.clicked(() -> tell("easy", id));
                case "clickedKey" -> e.clicked(arc.input.KeyCode.mouseRight, () -> tell("easy", id));
                case "clickedTweak" -> e.clicked(l -> l.setTapSquareSize(3), l -> tell("easy", id, l.getTapSquareSize()));
                case "tapped" -> e.tapped(() -> tell("easy", id));
                case "hovered" -> e.hovered(() -> tell("easy", id));
                case "exited" -> e.exited(() -> tell("easy", id));
                case "released" -> e.released(() -> tell("easy", id));
                case "changed" -> e.changed(() -> tell("easy", id));
                case "keyDown" -> e.keyDown(k -> tell("easy", id, k));
                case "keyDownKey" -> e.keyDown(arc.input.KeyCode.a, () -> tell("easy", id));
            }
            // Not by the clock.
            if(e.getListeners().peek() instanceof arc.scene.event.ClickListener click) click.setTapCountInterval(1e8f);
            listeners.add(e.getListeners().peek());
            return "[\"easy\", " + target + ", " + string(name) + "], null";
        }

        // Calls by name.

        final String[] elementCalls = {
            "setPosition XX", "setPosition XXA", "moveBy XX", "setWidth S", "setHeight S", "setSize SS", "setSize S", "sizeBy XX", "sizeBy X", "setBounds PPSS", "setBounds PPSS", "setBounds PPSS",
            "setOrigin XX", "setOrigin A", "setOrigin A", "setScale CC", "setScale C", "scaleBy UU", "scaleBy U", "setRotation D", "setRotationOrigin DA", "rotateBy D", "setColor UUUU", "setTranslation XX",
            "toFront ", "toBack ", "getZIndex ", "setZIndex N", "getX A", "getY A", "getTop ", "getRight ", "getWidth ", "getHeight ", "getRotation ", "requestKeyboard ", "requestScroll ", "hasKeyboard ", "hasScroll ", "hasMouse ",
            "isDescendantOf E", "isAscendantOf E", "hasParent ", "isTouchable ", "screenToLocalCoordinates V", "stageToLocalCoordinates V", "localToStageCoordinates V", "localToParentCoordinates V",
            "localToAscendantCoordinates EV", "parentToLocalCoordinates V", "invalidate ", "invalidateHierarchy ", "validate ", "needsLayout ", "pack ", "setFillParent Z", "setLayoutEnabled Z", "keepInStage ", "keepInStage ",
            "getMinWidth ", "getMinHeight ", "getPrefWidth ", "getMaxWidth ", "getMaxHeight ", "hasActions ", "clearActions ", "fireClick ", "change ", "toString ", "remove ", "clearListeners ", "setBounds PPSS",
        };
        final String[] groupCalls = {
            "addChild G", "addChild G", "addChild G", "addChild G", "addChildAt NG", "addChildBefore HG", "addChildAfter HG", "removeChild E", "removeChild EZ", "removeChild H", "swapActorInt=swapActor NN", "swapActor EE", "swapActor HH", "hasChildren ",
            "setTransform Z", "isTransform ", "localToDescendantCoordinates KV", "find T", "findVisible T", "toString ", "clearChildren ", "clear ",
        };
        final String[] sceneCalls = {
            "act ", "act U", "cancelTouchFocus ", "cancelTouchFocus E", "unfocus E", "unfocusAll ", "setKeyboardFocus E", "setKeyboardFocus E", "setKeyboardFocus O", "setScrollFocus E", "setScrollFocus O", "getKeyboardFocus ", "getScrollFocus ", "hit XXZ", "hit XXZ", "hit PPZ",
            "screenToStageCoordinates V", "stageToScreenCoordinates V", "hasMouse ", "hasMouse PP", "hasKeyboard ", "hasScroll ", "getHoverElement ", "find T", "findVisible T", "getWidth ", "getHeight ", "resize WW", "hasField ", "hasDialog ",
            "setActionsRequestRendering Z", "getActionsRequestRendering ",
        };

        Object[] arg(char letter, arc.scene.Element on){
            switch(letter){
                case 'X': return new Object[]{float.class, rand.nextInt(4) == 0 ? 0f : rand.nextFloat() * 200 - 100};
                case 'P': return new Object[]{float.class, rand.nextInt(600) / 4f};
                case 'S': return new Object[]{float.class, rand.nextInt(480) / 4f + 20};
                case 'C': return new Object[]{float.class, rand.nextInt(3) == 0 ? 1f : 0.5f + rand.nextFloat() * 1.5f};
                case 'U': return new Object[]{float.class, rand.nextFloat() / 2};
                case 'D': return new Object[]{float.class, rand.nextInt(3) == 0 ? 0f : rand.nextInt(3) == 0 ? rand.nextInt(4) * 90f : rand.nextFloat() * 720 - 360};
                case 'A': return new Object[]{int.class, aligns[rand.nextInt(aligns.length)]};
                case 'N': return new Object[]{int.class, rand.nextInt(6)};
                case 'W': return new Object[]{int.class, 150 + rand.nextInt(300)};
                case 'Z': return new Object[]{boolean.class, rand.nextBoolean()};
                case 'T': return new Object[]{String.class, "n" + rand.nextInt(5)};
                case 'V': return new Object[]{Vec2.class, new Vec2(rand.nextFloat() * 400 - 50, rand.nextFloat() * 400 - 50)};
                case 'O': return new Object[]{arc.scene.Element.class, null};
                case 'E': return new Object[]{arc.scene.Element.class, elements.get(rand.nextInt(elements.size()))};
                // One that can be put in the group.
                case 'G':{
                    arc.scene.Element e = elements.get(1 + rand.nextInt(elements.size() - 1));
                    return e.isAscendantOf(on) ? null : new Object[]{arc.scene.Element.class, e};
                }
                // A child of the group, and a descendant.
                case 'H':{
                    var children = ((arc.scene.Group)on).getChildren();
                    return children.isEmpty() ? null : new Object[]{arc.scene.Element.class, children.get(rand.nextInt(children.size))};
                }
                case 'K':{
                    arc.scene.Element e = elements.get(1 + rand.nextInt(elements.size() - 1));
                    return e == on || !e.isDescendantOf(on) ? null : new Object[]{arc.scene.Element.class, e};
                }
            }
            throw new IllegalArgumentException(letter + "");
        }

        /** Null when there are no arguments for it now. */
        String call(String where, Object target, String call) throws Exception{
            String signature = call.substring(call.indexOf(' ') + 1), name = call.substring(0, call.indexOf(' '));
            String java = name.contains("=") ? name.substring(name.indexOf('=') + 1) : name;
            if(name.contains("=")) name = name.substring(0, name.indexOf('='));
            Class<?>[] types = new Class<?>[signature.length()];
            Object[] args = new Object[types.length];
            StringJoiner text = list();
            text.add("\"call\"").add(where).add(string(name));
            for(int i = 0; i < types.length; i++){
                Object[] arg = arg(signature.charAt(i), target instanceof arc.scene.Element e ? e : null);
                if(arg == null) return null;
                types[i] = (Class<?>)arg[0];
                args[i] = arg[1];
                text.add(json(arg[1]));
            }
            // An element and the one before it, the other way round: it can't go before one that leaves with it.
            if(name.startsWith("addChild") && args.length == 2 && args[0] == args[1]) return null;
            Class<?> type = target instanceof arc.scene.Scene ? arc.scene.Scene.class : target instanceof arc.scene.Group ? arc.scene.Group.class : arc.scene.Element.class;
            Object result;
            try{
                result = type.getMethod(java, types).invoke(target, args);
            }catch(InvocationTargetException e){
                throw new RuntimeException("scene " + index + ": " + text, e.getCause());
            }
            // The elements here are subclasses, which the port has no classes for.
            if(java.equals("toString")) result = ((String)result).replaceAll("VectorsUi\\$SceneRun\\$(Toggle|Box)", "Element").replaceAll("VectorsUi\\$SceneRun\\$(\\d+|Clipper)|Scene\\$\\d+", "Group");
            return text + ", " + json(result);
        }

        // Actions.

        String action(arc.scene.Action[] out, int depth){
            StringJoiner text = list();
            int choice = rand.nextInt(depth > 2 ? 22 : 34);
            float duration = rand.nextInt(4) == 0 ? 0f : rand.nextInt(20) / 16f;
            String way = interps[rand.nextInt(interps.length)];
            arc.math.Interp interp = null;
            try{
                if(way != null) interp = (arc.math.Interp)arc.math.Interp.class.getField(way).get(null);
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
            float a = rand.nextFloat() * 120 - 40, b = rand.nextFloat() * 120 - 40;
            int align = aligns[rand.nextInt(aligns.length)], other = rand.nextInt(elements.size());
            String end = ", " + json(duration) + ", [\"i\", " + string(way) + "]", ab = json(a) + ", " + json(b);
            arc.scene.Action made;
            switch(choice){
                case 0 -> { made = arc.scene.actions.Actions.moveTo(a, b, duration, interp); text.add("\"moveTo\", " + ab + end); }
                case 1 -> { made = arc.scene.actions.Actions.moveToAligned(a, b, align, duration, interp); text.add("\"moveToAligned\", " + ab + ", " + align + end); }
                case 2 -> { made = arc.scene.actions.Actions.moveBy(a, b, duration, interp); text.add("\"moveBy\", " + ab + end); }
                case 3 -> { made = arc.scene.actions.Actions.translateTo(a, b); text.add("\"translateTo\", " + ab); }
                case 4 -> { made = arc.scene.actions.Actions.translateBy(a, b, duration, interp); text.add("\"translateBy\", " + ab + end); }
                case 5 -> { made = arc.scene.actions.Actions.sizeTo(a + 60, b + 60, duration, interp); text.add("\"sizeTo\", " + json(a + 60) + ", " + json(b + 60) + end); }
                case 6 -> { made = arc.scene.actions.Actions.sizeBy(a, b, duration, interp); text.add("\"sizeBy\", " + ab + end); }
                case 7 -> { made = arc.scene.actions.Actions.scaleTo(a / 80 + 1, b / 80 + 1, duration, interp); text.add("\"scaleTo\", " + json(a / 80 + 1) + ", " + json(b / 80 + 1) + end); }
                case 8 -> { made = arc.scene.actions.Actions.scaleBy(a / 300, b / 300, duration, interp); text.add("\"scaleBy\", " + json(a / 300) + ", " + json(b / 300) + end); }
                case 9 -> {
                    var rotate = arc.scene.actions.Actions.rotateTo(a * 3, duration, interp);
                    boolean shortest = rand.nextBoolean();
                    rotate.setUseShortestDirection(shortest);
                    made = rotate;
                    text.add("\"rotateTo\", " + json(a * 3) + end + ", " + shortest);
                }
                case 10 -> { made = arc.scene.actions.Actions.rotateBy(a, duration, interp); text.add("\"rotateBy\", " + json(a) + end); }
                case 11 -> {
                    Color color = new Color(rand.nextFloat(), rand.nextFloat(), rand.nextFloat(), rand.nextFloat());
                    var act = arc.scene.actions.Actions.color(color, duration, interp);
                    boolean reverse = rand.nextBoolean();
                    act.setReverse(reverse);
                    made = act;
                    text.add("\"color\", [\"c\", " + bits(color.r) + ", " + bits(color.g) + ", " + bits(color.b) + ", " + bits(color.a) + "]" + end + ", " + reverse);
                }
                case 12 -> { made = arc.scene.actions.Actions.alpha(a / 120 + 0.4f, duration, interp); text.add("\"alpha\", " + json(a / 120 + 0.4f) + end); }
                case 13 -> { made = arc.scene.actions.Actions.fadeOut(duration, interp); text.add("\"fadeOut\"" + end); }
                case 14 -> { made = arc.scene.actions.Actions.fadeIn(duration, interp); text.add("\"fadeIn\"" + end); }
                case 15 -> { boolean on = rand.nextInt(3) != 0; made = on ? arc.scene.actions.Actions.show() : arc.scene.actions.Actions.hide(); text.add(on ? "\"show\"" : "\"hide\""); }
                case 16 -> {
                    var touch = arc.scene.event.Touchable.values()[rand.nextInt(3)];
                    made = arc.scene.actions.Actions.touchable(touch);
                    text.add("\"touchable\", [\"t\", " + string(touch.name()) + "]");
                }
                case 17 -> {
                    boolean named = rand.nextBoolean();
                    if(rand.nextInt(3) != 0){
                        made = arc.scene.actions.Actions.originCenter();
                        text.add("\"originCenter\"");
                    }else{
                        made = named ? arc.scene.actions.Actions.remove(elements.get(other)) : arc.scene.actions.Actions.remove();
                        text.add("\"remove\"" + (named ? ", " + json(elements.get(other)) : ""));
                    }
                }
                case 18 -> { made = arc.scene.actions.Actions.delay(duration); text.add("\"delay\", " + json(duration)); }
                case 19 -> { int n = counter++; made = arc.scene.actions.Actions.run(() -> tell("run", n)); text.add("\"run\", [\"r\", " + n + "]"); }
                case 20 -> { boolean on = rand.nextBoolean(); made = arc.scene.actions.Actions.layout(on); text.add("\"layout\", " + on); }
                case 21 -> {
                    if(listeners.isEmpty()){
                        made = arc.scene.actions.Actions.show();
                        text.add("\"show\"");
                    }else{
                        int l = rand.nextInt(listeners.size());
                        boolean capture = rand.nextInt(4) == 0, add = rand.nextBoolean(), named = rand.nextBoolean();
                        var it = listeners.get(l);
                        made = add ? named ? arc.scene.actions.Actions.addListener(it, capture, elements.get(other)) : arc.scene.actions.Actions.addListener(it, capture)
                            : named ? arc.scene.actions.Actions.removeListener(it, capture, elements.get(other)) : arc.scene.actions.Actions.removeListener(it, capture);
                        text.add((add ? "\"addListener\"" : "\"removeListener\"") + ", [\"l\", " + l + "], " + capture + (named ? ", " + json(elements.get(other)) : ""));
                    }
                }
                default -> {
                    int count = choice < 24 ? 1 : choice < 31 ? 2 + rand.nextInt(4) : 1;
                    arc.scene.Action[] inner = new arc.scene.Action[count], one = new arc.scene.Action[1];
                    StringJoiner parts = new StringJoiner(", ");
                    for(int i = 0; i < count; i++){
                        parts.add("[\"a\", " + action(one, depth + 1) + "]");
                        inner[i] = one[0];
                    }
                    if(choice == 22){
                        made = arc.scene.actions.Actions.delay(duration, inner[0]);
                        text.add("\"delay\", " + json(duration) + ", " + parts);
                    }else if(choice == 23){
                        float scale = rand.nextFloat() * 3;
                        made = arc.scene.actions.Actions.timeScale(scale, inner[0]);
                        text.add("\"timeScale\", " + json(scale) + ", " + parts);
                    }else if(choice < 31){
                        boolean sequence = choice < 28;
                        made = sequence ? arc.scene.actions.Actions.sequence(inner) : arc.scene.actions.Actions.parallel(inner);
                        text.add((sequence ? "\"sequence\", " : "\"parallel\", ") + parts);
                    }else if(choice == 31){
                        int times = rand.nextInt(5) - 1;
                        made = times < 0 ? arc.scene.actions.Actions.forever(inner[0]) : arc.scene.actions.Actions.repeat(times, inner[0]);
                        text.add(times < 0 ? "\"forever\", " + parts : "\"repeatInt\", " + times + ", " + parts);
                    }else if(choice == 32){
                        made = arc.scene.actions.Actions.after(inner[0]);
                        text.add("\"after\", " + parts);
                    }else{
                        boolean named = rand.nextBoolean();
                        made = named ? arc.scene.actions.Actions.addAction(inner[0], elements.get(other)) : arc.scene.actions.Actions.addAction(inner[0]);
                        text.add("\"addAction\", " + parts + (named ? ", " + json(elements.get(other)) : ""));
                    }
                }
            }
            out[0] = made;
            return text.toString();
        }

        // Fields.

        String set(){
            int target = rand.nextInt(elements.size());
            arc.scene.Element e = elements.get(target);
            String name, value;
            switch(rand.nextInt(11)){
                case 0, 1 -> { e.visible = rand.nextInt(calm ? 9 : 3) != 0; name = "visible"; value = e.visible + ""; }
                case 2, 3 -> { e.touchable = calm && rand.nextInt(3) != 0 ? arc.scene.event.Touchable.enabled : arc.scene.event.Touchable.values()[rand.nextInt(3)]; name = "touchable"; value = string(e.touchable.name()); }
                case 4 -> { e.cullable = rand.nextBoolean(); name = "cullable"; value = e.cullable + ""; }
                case 5 -> { e.name = rand.nextInt(5) == 0 ? null : "n" + rand.nextInt(5); name = "name"; value = string(e.name); }
                case 6 -> {
                    name = "culling";
                    value = "null";
                    if(!(e instanceof arc.scene.Group g)) break;
                    if(rand.nextInt(3) == 0){
                        g.setCullingArea(null);
                    }else{
                        Rect r = new Rect(rand.nextInt(100), rand.nextInt(100), 20 + rand.nextInt(150), 20 + rand.nextInt(150));
                        g.setCullingArea(r);
                        value = "[" + (int)r.x + ", " + (int)r.y + ", " + (int)r.width + ", " + (int)r.height + "]";
                    }
                }
                case 7 -> {
                    name = "disabled";
                    value = "null";
                    if(e instanceof Toggle t) value = (t.disabled = rand.nextBoolean()) + "";
                }
                // Functions: one that moves it, and ones that take turns.
                case 8 -> {
                    boolean on = rand.nextInt(3) != 0;
                    e.update(on ? () -> e.moveBy(0.25f, -0.5f) : null);
                    name = "update";
                    value = on + "";
                }
                case 9 -> {
                    boolean on = rand.nextInt(3) != 0;
                    e.visible(on ? () -> counter++ % 4 != 0 : null);
                    name = "visibility";
                    value = on + "";
                }
                default -> {
                    boolean on = rand.nextInt(3) != 0;
                    e.touchable(on ? () -> counter++ % 5 != 0 ? arc.scene.event.Touchable.enabled : arc.scene.event.Touchable.childrenOnly : null);
                    name = "touchability";
                    value = on + "";
                }
            }
            return "[\"set\", " + target + ", " + string(name) + ", " + value + "], null";
        }

        // Input.

        String input(){
            int x = rand.nextInt(graphics.width + 20) - 10, y = rand.nextInt(graphics.height + 20) - 10, pointer = rand.nextInt(4) == 0 ? 1 : 0;
            if(rand.nextInt(3) == 0){
                x = scene.getWidth() > 0 ? (int)(lastX + rand.nextInt(21) - 10) : x;
                y = (int)(lastY + rand.nextInt(21) - 10);
            }
            // Mostly on an element, where there is one.
            arc.scene.Element aim = elements.get(1 + rand.nextInt(elements.size() - 1));
            if(calm && rand.nextInt(4) != 0 && aim.getScene() != null){
                Vec2 at = scene.stageToScreenCoordinates(aim.localToStageCoordinates(new Vec2(aim.getWidth() * rand.nextFloat(), aim.getHeight() * rand.nextFloat())));
                if(at.x > 0 && at.y > 0 && at.x < graphics.width && at.y < graphics.height){
                    x = (int)at.x;
                    y = (int)(graphics.height - at.y);
                }
            }
            lastX = x;
            lastY = y;
            var button = arc.input.KeyCode.valueOf(sceneKeys[rand.nextInt(4) == 0 ? 1 : 0]);
            var key = arc.input.KeyCode.valueOf(sceneKeys[2 + rand.nextInt(2)]);
            String at = x + ", " + y;
            switch(rand.nextInt(14)){
                case 0, 1, 2, 3 -> { return "[\"input\", \"touchDown\", " + at + ", " + pointer + ", " + json(button) + "], " + scene.touchDown(x, y, pointer, button); }
                case 4, 5, 6 -> { return "[\"input\", \"touchDragged\", " + at + ", " + pointer + "], " + scene.touchDragged(x, y, pointer); }
                case 7, 8 -> { return "[\"input\", \"touchUp\", " + at + ", " + pointer + ", " + json(button) + "], " + scene.touchUp(x, y, pointer, button); }
                case 9, 10 -> {
                    return "[\"input\", \"mouseMoved\", " + at + "], " + scene.mouseMoved(x, y);
                }
                case 11 -> {
                    float a = rand.nextInt(5) - 2, b = rand.nextInt(5) - 2;
                    return "[\"input\", \"scrolled\", " + json(a) + ", " + json(b) + "], " + scene.scrolled(a, b);
                }
                case 12 -> {
                    boolean down = rand.nextBoolean();
                    return "[\"input\", " + (down ? "\"keyDown\", " : "\"keyUp\", ") + json(key) + "], " + (down ? scene.keyDown(key) : scene.keyUp(key));
                }
                default -> {
                    char c = (char)(97 + rand.nextInt(26));
                    return "[\"input\", \"keyTyped\", " + (int)c + "], " + scene.keyTyped(c);
                }
            }
        }

        int lastX, lastY;

        // The state.

        String state(int i) throws Exception{
            arc.scene.Element e = elements.get(i);
            Class<?> type = arc.scene.Element.class;
            StringJoiner s = list();
            for(float f : new float[]{e.x, e.y, i == 0 ? floatField(e, type, "width") : e.getWidth(), i == 0 ? floatField(e, type, "height") : e.getHeight(), e.originX, e.originY, e.scaleX, e.scaleY, e.rotation,
                e.translation.x, e.translation.y, e.color.r, e.color.g, e.color.b, e.color.a, floatField(e, type, "parentAlpha")}) s.add(bits(f));
            s.add(e.visible + "").add(string(e.touchable.name())).add(e.needsLayout() + "").add((e.getScene() != null) + "").add((e.parent == null ? -1 : id(e.parent)) + "");
            s.add(e.getActions().size + "").add(e.getListeners().size + "").add(e.getCaptureListeners().size + "");
            StringJoiner children = list();
            if(e instanceof arc.scene.Group g) for(var child : g.getChildren()) children.add(id(child) + "");
            return s.add(children.toString()).toString();
        }

        String sceneState() throws Exception{
            Object over = field(scene, arc.scene.Scene.class, "mouseOverElement"), focuses = field(scene, arc.scene.Scene.class, "touchFocuses");
            return "[" + json(scene.getKeyboardFocus()) + ", " + json(scene.getScrollFocus()) + ", " + json(over) + ", " + ((Seq<?>)focuses).size + ", " + graphics.requests + ", " + string(graphics.cursor) + "]";
        }

        String run(int count) throws Exception{
            StringJoiner setup = list();
            for(String kind : kinds) setup.add(string(kind));
            for(int i = 0; i < count; i++){
                told = list();
                String did = null;
                int choice = i < 60 ? (i % 2 == 0 ? 0 : 20) : rand.nextInt(100);
                // The calm ones start with some listeners, and then mostly take input.
                if(calm && i >= 28) choice = i < 60 ? (i % 4 == 0 ? 20 : 82) : choice < 8 ? 0 : choice < 14 ? 34 : choice < 68 ? 42 : choice < 80 ? 66 : choice < 83 ? 78 : choice < 90 ? 82 : choice < 94 ? 88 : choice;
                while(did == null){
                    if(choice < 20){
                        // The first few steps place each element, and fill the tree.
                        int on = i < 28 ? 1 + i / 2 : rand.nextInt(elements.size());
                        did = call(on + "", elements.get(on), i < 28 ? "setBounds PPSS" : elementCalls[rand.nextInt(calm ? elementCalls.length - 3 : elementCalls.length)]);
                    }else if(choice < 34){
                        int on = rand.nextInt(6);
                        did = call(on + "", elements.get(on), i < 60 ? "addChild G" : groupCalls[rand.nextInt(rand.nextInt(4) == 0 ? groupCalls.length : groupCalls.length - 2)]);
                    }else if(choice < 42){
                        did = call("\"scene\"", scene, sceneCalls[rand.nextInt(sceneCalls.length)]);
                    }else if(choice < 66){
                        did = input();
                    }else if(choice < 78){
                        float delta = rand.nextInt(8) / 16f;
                        scene.act(delta);
                        did = "[\"act\", " + bits(delta) + "], null";
                    }else if(choice < 82){
                        scene.draw();
                        did = "[\"draw\"], null";
                    }else if(choice < 88){
                        did = rand.nextInt(3) == 0 ? easy() : addListener();
                    }else if(choice < 93){
                        int on = rand.nextInt(elements.size());
                        arc.scene.Action[] made = {null};
                        String text = action(made, 0);
                        elements.get(on).addAction(made[0]);
                        did = "[\"action\", " + on + ", " + text + "], " + string(made[0].toString());
                    }else if(choice < 98){
                        did = set();
                    }else if(choice == 98){
                        int on = rand.nextInt(elements.size());
                        String[] events = {"show", "hide", "resize"};
                        String event = events[rand.nextInt(3)];
                        boolean cancelled = elements.get(on).fire(event.equals("resize") ? new arc.scene.event.SceneResizeEvent() : new arc.scene.event.VisibilityEvent(event.equals("hide")));
                        did = "[\"fire\", " + on + ", " + string(event) + "], " + cancelled;
                    }else{
                        int on = rand.nextInt(elements.size());
                        var actions = elements.get(on).getActions();
                        if(actions.size > 0) elements.get(on).removeAction(actions.first());
                        did = "[\"removeFirst\", " + on + "], null";
                    }
                }
                for(int l = 0; l < listeners.size(); l++) if(listeners.get(l) instanceof arc.scene.event.ClickListener c && c.isPressed()) tellClick(l, c);
                StringJoiner changed = list();
                for(int e = 0; e < elements.size(); e++){
                    String state = state(e);
                    if(!state.equals(last.get(e))) changed.add("[" + e + ", " + state + "]");
                    last.set(e, state);
                }
                String now = sceneState();
                steps.add("[" + did + ", " + told + ", " + changed + (now.equals(lastScene) ? "" : ", " + now) + "]");
                lastScene = now;
            }
            return "{\"width\": " + graphics.width + ", \"height\": " + graphics.height + ", \"type\": " + string(Core.app.getType().name()) + ", \"margins\": [" + (int)scene.marginLeft + ", " + (int)scene.marginRight + ", " + (int)scene.marginTop + ", " + (int)scene.marginBottom
                + "], \"kinds\": " + setup + ", \"steps\": " + steps + "}";
        }
    }

    static String viewports(Random rand) throws Exception{
        StringJoiner out = lines();
        for(int i = 0; i < 60; i++){
            var graphics = new SceneGraphics();
            graphics.width = 100 + rand.nextInt(1500);
            graphics.height = 100 + rand.nextInt(900);
            Core.graphics = graphics;
            var view = new arc.util.viewport.ScreenViewport();
            float units = rand.nextBoolean() ? 1f : 0.25f + rand.nextFloat() * 2;
            view.setUnitsPerPixel(units);
            boolean center = rand.nextInt(3) != 0;
            view.update(graphics.width, graphics.height, center);
            float cx = rand.nextFloat() * 300 - 150, cy = rand.nextFloat() * 300 - 150;
            if(!center){
                view.getCamera().position.set(cx, cy);
                view.apply();
            }
            int[] bounds = {rand.nextInt(50), rand.nextInt(50), 50 + rand.nextInt(500), 50 + rand.nextInt(500)};
            boolean bounded = rand.nextInt(3) == 0;
            if(bounded) view.setScreenBounds(bounds[0], bounds[1], bounds[2], bounds[3]);
            arc.math.Mat m = new arc.math.Mat();
            float[] t = {rand.nextInt(100) - 50, rand.nextInt(100) - 50, 0.5f + rand.nextFloat(), 0.5f + rand.nextFloat()};
            m.translate(t[0], t[1]).scale(t[2], t[3]);
            float x = rand.nextFloat() * 800 - 100, y = rand.nextFloat() * 800 - 100;
            Vec2 a = view.unproject(new Vec2(x, y)), b = view.project(new Vec2(x, y)), c = view.toScreenCoordinates(new Vec2(x, y), m);
            float[] area = {rand.nextInt(200) - 100, rand.nextInt(200) - 100, rand.nextInt(400), rand.nextInt(400)};
            Rect scissor = new Rect();
            view.calculateScissors(m, new Rect(area[0], area[1], area[2], area[3]), scissor);
            StringJoiner floats = list(), results = list(), args = list();
            for(float f : new float[]{units, cx, cy, t[0], t[1], t[2], t[3], x, y, area[0], area[1], area[2], area[3]}) args.add(bits(f));
            for(float f : new float[]{a.x, a.y, b.x, b.y, c.x, c.y, scissor.x, scissor.y, scissor.width, scissor.height, view.getWorldWidth(), view.getWorldHeight(), view.getUnitsPerPixel(), view.getCamera().width, view.getCamera().height, view.getCamera().position.x, view.getCamera().position.y}) results.add(bits(f));
            for(int n : new int[]{view.getScreenX(), view.getScreenY(), view.getScreenWidth(), view.getScreenHeight(), view.getLeftGutterWidth(), view.getRightGutterX(), view.getRightGutterWidth(), view.getBottomGutterHeight(), view.getTopGutterY(), view.getTopGutterHeight()}) floats.add(n + "");
            out.add("[" + graphics.width + ", " + graphics.height + ", " + center + ", " + (bounded ? Arrays.toString(bounds) : "null") + ", " + args + ", " + results + ", " + floats + "]");
        }
        return out.toString();
    }

    static String sizes(arc.scene.style.Drawable d){
        StringJoiner s = list();
        for(float f : new float[]{d.getLeftWidth(), d.getRightWidth(), d.getTopHeight(), d.getBottomHeight(), d.getMinWidth(), d.getMinHeight()}) s.add(bits(f));
        return s.toString();
    }

    static String drawables(Random rand) throws Exception{
        Field scl = arc.scene.ui.layout.Scl.class.getDeclaredField("scl");
        scl.setAccessible(true);
        var texture = new Sheet();
        texture.width = 40;
        texture.height = 30;
        StringJoiner out = lines();
        for(int i = 0; i < 160; i++){
            float scale = i % 3 == 0 ? 1.5f : i % 3 == 1 ? 1f : 0.75f, own = 0.5f + rand.nextInt(4) / 2f;
            scl.set(null, scale);
            var batch = new SceneDrawn();
            Core.batch = batch;
            int[] cut = {rand.nextInt(20), rand.nextInt(15), 5 + rand.nextInt(20), 5 + rand.nextInt(15)};
            int[] nine = {rand.nextInt(5), rand.nextInt(5), rand.nextInt(5), rand.nextInt(5)}, pads = {rand.nextInt(9) - 1, rand.nextInt(9) - 1, rand.nextInt(9) - 1, rand.nextInt(9) - 1};
            int[] sizes = new int[6];
            for(int k = 0; k < 6; k++) sizes[k] = rand.nextInt(4) == 0 ? -1 : rand.nextInt(30);
            Color color = new Color(rand.nextFloat(), rand.nextFloat(), rand.nextFloat(), rand.nextFloat()), tint = new Color(rand.nextFloat(), rand.nextFloat(), rand.nextFloat(), rand.nextFloat());
            var region = new arc.graphics.g2d.TextureRegion(texture, cut[0], cut[1], cut[2], cut[3]);
            var patch = new arc.graphics.g2d.NinePatch(region, nine[0], nine[1], nine[2], nine[3]);
            patch.setPadding(pads[0], pads[1], pads[2], pads[3]);
            String[] kinds = {"base", "region", "scaledRegion", "nine", "scaledNine", "multipliedNine"}, tweaks = {"none", "copy", "tint", "tint4", "set", "baseCopy"};
            String kind = kinds[rand.nextInt(6)], tweak = tweaks[rand.nextInt(6)];
            if(kind.equals("base") && !tweak.equals("copy")) tweak = "none";
            arc.scene.style.BaseDrawable d = switch(kind){
                case "base" -> new arc.scene.style.BaseDrawable();
                case "region" -> new arc.scene.style.TextureRegionDrawable(region);
                case "scaledRegion" -> new arc.scene.style.TextureRegionDrawable(region, own);
                case "nine" -> new arc.scene.style.NinePatchDrawable(patch);
                case "scaledNine" -> new arc.scene.style.ScaledNinePatchDrawable(patch);
                default -> new arc.scene.style.ScaledNinePatchDrawable(patch, own);
            };
            String before = sizes(d);
            String unnamed = d.toString();
            if(i % 2 == 0) d.setName("d" + i);
            if(sizes[0] >= 0) d.setLeftWidth(sizes[0]);
            if(sizes[1] >= 0) d.setRightWidth(sizes[1]);
            if(sizes[2] >= 0) d.setTopHeight(sizes[2]);
            if(sizes[3] >= 0) d.setBottomHeight(sizes[3]);
            if(sizes[4] >= 0) d.setMinWidth(sizes[4]);
            if(sizes[5] >= 0) d.setMinHeight(sizes[5]);
            switch(tweak){
                case "copy" -> d = d instanceof arc.scene.style.ScaledNinePatchDrawable s ? new arc.scene.style.ScaledNinePatchDrawable(s) : d instanceof arc.scene.style.NinePatchDrawable n ? new arc.scene.style.NinePatchDrawable(n) : d instanceof arc.scene.style.TextureRegionDrawable t ? new arc.scene.style.TextureRegionDrawable(t) : new arc.scene.style.BaseDrawable(d);
                case "baseCopy" -> d = new arc.scene.style.BaseDrawable(d);
                case "tint", "tint4" -> d = (arc.scene.style.BaseDrawable)(d instanceof arc.scene.style.NinePatchDrawable n ? n.tint(tint) : tweak.equals("tint") ? ((arc.scene.style.TextureRegionDrawable)d).tint(tint) : ((arc.scene.style.TextureRegionDrawable)d).tint(tint.r, tint.g, tint.b, tint.a));
                case "set" -> {
                    if(d instanceof arc.scene.style.NinePatchDrawable n) n.setPatch(new arc.graphics.g2d.NinePatch(patch, tint));
                    else ((arc.scene.style.TextureRegionDrawable)d).set(new arc.graphics.g2d.TextureRegion(texture, 0, 0, 7, 9));
                }
            }
            float[] at = new float[9];
            for(int k = 0; k < 9; k++) at[k] = k < 2 ? rand.nextInt(200) / 2f : k < 4 ? rand.nextInt(20) : k < 6 ? 30 + rand.nextInt(200) / 2f : k < 8 ? 0.5f + rand.nextInt(6) / 4f : rand.nextInt(8) * 45;
            arc.graphics.g2d.Draw.color(color);
            d.draw(at[0], at[1], at[4], at[5]);
            boolean transforms = d instanceof arc.scene.style.TransformDrawable;
            if(transforms) ((arc.scene.style.TransformDrawable)d).draw(at[0], at[1], at[2], at[3], at[4], at[5], at[6], at[7], at[8]);
            StringJoiner place = list(), colors = list();
            for(float f : at) place.add(bits(f));
            for(Color c : new Color[]{color, tint}) for(float f : new float[]{c.r, c.g, c.b, c.a}) colors.add(bits(f));
            out.add("{\"kind\": " + string(kind) + ", \"tweak\": " + string(tweak) + ", \"scale\": " + bits(scale) + ", \"own\": " + bits(own) + ", \"cut\": " + Arrays.toString(cut) + ", \"nine\": " + Arrays.toString(nine) + ", \"pads\": " + Arrays.toString(pads)
                + ", \"sizes\": " + Arrays.toString(sizes) + ", \"colors\": " + colors + ", \"at\": " + place + ", \"before\": " + before + ", \"after\": " + sizes(d) + ", \"unnamed\": " + string(unnamed) + ", \"name\": " + string(d.toString())
                + ", \"imageSize\": " + bits(d.imageSize()) + ", \"transforms\": " + transforms + ", \"drawn\": " + batch.take() + "}");
        }
        scl.set(null, 1f);
        return out.toString();
    }

    static String sceneTree() throws Exception{
        var app = Core.app;
        var graphics = Core.graphics;
        var input = Core.input;
        var batch = Core.batch;
        var scene = Core.scene;
        var gl = Core.gl;
        Core.gl = Core.gl20 = new arc.mock.MockGL20();
        StringJoiner runs = lines();
        for(int m = 0; m < 14; m++) runs.add(new SceneRun(m).run(m < 4 ? 300 : 420));
        Random rand = new Random(77);
        String out = "{\"runs\": " + runs + ",\n\"viewports\": " + viewports(rand) + ",\n\"drawables\": " + drawables(rand) + "}\n";
        Core.app = app;
        Core.graphics = graphics;
        Core.input = input;
        Core.batch = batch;
        Core.scene = scene;
        Core.gl = gl;
        return out;
    }
}
