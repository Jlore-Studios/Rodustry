// Rodustry: original file (GPL-3.0).
// The production lane's vectors from its second reading of logic and ctype. Written to
// RODUSTRY_OUT/vectors/production-logic.json for tests/core/logic/SecondReading.spec.luau:
//   "escapes"  [a string literal's contents, what LAssembler.unescape makes of it or null, else the error]
//   "colors"   [a symbol, the bits of the double that LAssembler.parseDouble reads]
//   "rates"    [a processor's instructionsPerTick, the rate setrate asks for, the rate it gets]
//   "saved"    [a world processor's maxInstructionsPerTick, its rate, the bytes it saves, the rate those load as]
//   "spawns"   [x, y, the bits of the x and y the spawn instruction gives the unit], each from a seed of its own
//   "unlocked" [the names saved as unlocked, the content's full name, whether it starts unlocked], for a mod's item
//   "broken"   [a program, the error LAssembler.read throws]
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsProductionLogic.java tools/extract/VectorsSystems.java tools/extract/VectorsView.java
package rodustry;

import arc.*;
import arc.files.*;
import arc.math.*;
import arc.util.io.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.logic.*;
import mindustry.logic.LExecutor.*;
import mindustry.mod.*;
import mindustry.type.*;
import mindustry.world.blocks.logic.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.*;

public class VectorsProductionLogic{
    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        VectorsSystems.boot(() -> {
            String text = "{\n\"escapes\": " + escapes() + ",\n\"colors\": " + colors() + ",\n\"rates\": " + rates()
                + ",\n\"saved\": " + saved()
                + ",\n\"spawns\": " + spawns() + ",\n\"unlocked\": " + unlocked() + ",\n\"broken\": " + broken() + "\n}\n";
            java.nio.file.Files.write(dir.resolve("production-logic.json"), text.getBytes(StandardCharsets.UTF_8));
            return "";
        });
    }

    static StringJoiner rows(){
        return new StringJoiner(",\n", "[\n", "\n]");
    }

    static String bits(float value){
        return String.format("\"%08x\"", Float.floatToIntBits(value));
    }

    static String escapes() throws Exception{
        Method unescape = LAssembler.class.getDeclaredMethod("unescape", String.class);
        unescape.setAccessible(true);
        StringJoiner out = rows();
        for(String s : new String[]{"plain", "a\\nb", "\\\"\\\\", "\\u0041", "x\\u00e9y", "\\ud83d\\ude00", "a\\u+12fb", "\\u-001", "\\u\u0660\u0661\u0662\u0663",
            "\\uzzzz", "x\\u12g4y", "\\u 123", "\\u+-12", "\\u\u00e9\u00e9\u00e9\u00e9z", "\\u12", "\\q", "end\\", "\\\\u0041"}){
            String got = "null", error = "null";
            try{
                got = VectorsSystems.quote((String)unescape.invoke(null, s));
            }catch(InvocationTargetException e){
                error = VectorsSystems.quote(e.getCause().toString());
            }
            out.add("[" + VectorsSystems.quote(s) + ", " + got + ", " + error + "]");
        }
        return out.toString();
    }

    static String colors() throws Exception{
        Method parse = LAssembler.class.getDeclaredMethod("parseDouble", String.class);
        parse.setAccessible(true);
        StringJoiner out = rows();
        for(String s : new String[]{"%ff0080", "%ff008040", "%FfAa01", "%zz0080", "%\u00e90000f", "%0\u00e90102", "%\u20ac\u20ac0102", "%\u0661\u06620102", "%+1-102", "%\u00e9000", "%ff00804",
            "%\ud83d\ude000102", "%0102\u00e90", "%0102030\u00e9"}){
            out.add("[" + VectorsSystems.quote(s) + ", \"" + VectorsSystems.bits((double)parse.invoke(new LAssembler(), s)) + "\"]");
        }
        return out.toString();
    }

    static String rates(){
        StringJoiner out = rows();
        LogicBlock block = (LogicBlock)Blocks.microProcessor;
        int before = block.instructionsPerTick;
        for(int most : new int[]{2, 1, 0, -3}){
            for(int amount : new int[]{-5, 0, 1, 2, 9}){
                block.instructionsPerTick = most;
                LExecutor exec = new LExecutor();
                exec.build = (LogicBlock.LogicBuild)block.newBuilding();
                exec.build.block = block;
                new SetRateI(VectorsSystems.num(amount)).run(exec);
                out.add("[" + most + ", " + amount + ", " + exec.build.ipt + "]");
            }
        }
        block.instructionsPerTick = before;
        return out.toString();
    }

    static String saved(){
        StringJoiner out = rows();
        LogicBlock block = (LogicBlock)Blocks.worldProcessor;
        int before = block.maxInstructionsPerTick;
        for(int most : new int[]{40, 1, 0, -3}){
            for(int rate : new int[]{0, 1, 8, 1000}){
                block.maxInstructionsPerTick = most;
                LogicBlock.LogicBuild build = (LogicBlock.LogicBuild)block.newBuilding(), read = (LogicBlock.LogicBuild)block.newBuilding();
                build.block = read.block = block;
                build.ipt = rate;
                java.io.ByteArrayOutputStream bytes = new java.io.ByteArrayOutputStream();
                build.write(new Writes(new java.io.DataOutputStream(bytes)));
                read.read(new Reads(new java.io.DataInputStream(new java.io.ByteArrayInputStream(bytes.toByteArray()))), build.version());
                out.add("[" + most + ", " + rate + ", \"" + VectorsSystems.hex(bytes.toByteArray()) + "\", " + read.ipt + "]");
            }
        }
        block.maxInstructionsPerTick = before;
        return out.toString();
    }

    static String spawns(){
        StringJoiner out = rows();
        Vars.state.rules.disableUnitCap = true;
        float[] places = {0f, 0f, 0.001f, -0.002f, 0.01f, 3f, 100.25f, -7f};
        for(int i = 0; i < 200; i++){
            float x = places[i % places.length], y = places[(i / 2) % places.length];
            Mathf.rand.setSeed(i);
            LVar result = new LVar("result");
            new SpawnUnitI(VectorsSystems.obj(UnitTypes.dagger), VectorsSystems.num(x), VectorsSystems.num(y), VectorsSystems.num(90), VectorsSystems.obj(Team.sharded), result, VectorsSystems.num(0)).run(null);
            Unit unit = (Unit)result.objval;
            out.add("[" + VectorsSystems.quote(VectorsSystems.bits(x)) + ", " + VectorsSystems.quote(VectorsSystems.bits(y)) + ", " + bits(unit.x) + ", " + bits(unit.y) + "]");
        }
        Groups.clear();
        return out.toString();
    }

    static String unlocked(){
        StringJoiner out = rows();
        Mods.ModMeta meta = new Mods.ModMeta();
        meta.name = "Second Reading";
        String[][] saved = {{}, {"thing1"}, {"second-reading-thing2"}, {"thing3", "second-reading-thing3"}};
        for(int i = 0; i < saved.length; i++){
            StringJoiner names = new StringJoiner(", ", "[", "]");
            for(String name : saved[i]){
                Core.settings.put(name + "-unlocked", true);
                names.add(VectorsSystems.quote(name));
            }
            Vars.content.setCurrentMod(new Mods.LoadedMod(new Fi("reading"), new Fi("reading"), null, null, meta));
            Item item = new Item("thing" + i);
            Vars.content.setCurrentMod(null);
            out.add("[" + names + ", " + VectorsSystems.quote(item.name) + ", " + item.unlocked() + "]");
        }
        return out.toString();
    }

    static String broken(){
        StringJoiner out = rows();
        for(String s : new String[]{"print \"open", "print \"open\nend", "set x \"a\"b", "print \"\\u12g4\"", "a:\na:\nend"}){
            try{
                LAssembler.read(s, false);
                throw new IllegalStateException(s + " is read");
            }catch(RuntimeException e){
                out.add("[" + VectorsSystems.quote(s) + ", " + VectorsSystems.quote(e.toString()) + "]");
            }
        }
        return out.toString();
    }
}
