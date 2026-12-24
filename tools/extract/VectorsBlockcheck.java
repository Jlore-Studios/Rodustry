// Rodustry: original file (GPL-3.0).
// The blockcheck lane's test vectors (docs/lanes/blockcheck.md): what every block reads of a save, at every revision up to
// its own, written to RODUSTRY_OUT/vectors/blockreads.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsBlockcheck.java
//
// Nobody writes the old revisions any more, so the bytes are made up, and the same on both sides
// (tests/core/world/blocks/BlockReads.spec.luau): what counts is that both read as many of them, or both refuse them, and hold
// the same afterwards, which is what the building then writes.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.util.io.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.net.Net;
import mindustry.world.*;
import mindustry.world.blocks.logic.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

import static mindustry.Vars.*;

public class VectorsBlockcheck{
    /** How many bytes there are to read, and how many times each revision reads others. */
    static final int length = 400, tries = 6;

    /** Mostly nothing and small numbers, as a save has. */
    static byte[] made(long seed){
        byte[] out = new byte[length];
        for(int i = 0; i < length; i++){
            seed = seed * 16807 % 2147483647;
            long kind = seed % 100, rest = seed / 100;
            out[i] = (byte)(kind < 55 ? 0 : kind < 85 ? rest % 5 : kind < 90 ? 255 : rest % 256);
        }
        return out;
    }

    static String reads(){
        StringJoiner blocks = new StringJoiner(",\n", "[\n", "\n]\n");
        for(Block block : content.blocks()){
            // a processor makes room for as many bytes as it is told there are
            if(!block.hasBuilding() || block instanceof LogicBlock) continue;
            int version = block.newBuilding().create(block, Team.sharded).version();
            StringJoiner rows = new StringJoiner(", ", "[", "]");
            for(int revision = 0; revision <= version; revision++){
                for(int n = 0; n < tries; n++){
                    Building build = block.newBuilding().create(block, Team.sharded);
                    ByteArrayInputStream input = new ByteArrayInputStream(made(block.id * 1000L + revision * 10L + n + 1));
                    try{
                        build.read(new Reads(new DataInputStream(input)), (byte)revision);
                        ByteArrayOutputStream output = new ByteArrayOutputStream();
                        build.write(new Writes(new DataOutputStream(output)));
                        rows.add("[" + input.available() + ", \"" + HexFormat.of().formatHex(output.toByteArray()) + "\"]");
                    }catch(Throwable t){
                        rows.add("null");
                    }
                }
            }
            blocks.add("[\"" + block.name + "\", " + version + ", " + rows + "]");
        }
        return blocks.toString();
    }

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        launch();
        java.nio.file.Files.write(dir.resolve("blockreads.json"), reads().getBytes(StandardCharsets.UTF_8));
    }

    /** Starts Mindustry headless, as ParityRun does, then stops its loop so this thread goes on. */
    static void launch() throws Throwable{
        boolean[] begins = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-vectors").toFile()));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                headless = true;
                net = new Net(null);
                tree = new FileTree();
                Vars.init();
                world = new World();
                content.createBaseContent();
                add(logic = new Logic());
                add(netServer = new NetServer());
                content.init();
            }

            @Override
            public void init(){
                super.init();
                begins[0] = true;
                Thread.currentThread().interrupt();
            }
        };

        new HeadlessApplication(core, t -> {
            if(!begins[0]) error[0] = t;
        });

        while(!begins[0]){
            if(error[0] != null) throw error[0];
            Thread.sleep(10);
        }
        Thread.sleep(100);
    }
}
