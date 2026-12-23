// Rodustry: original file (GPL-3.0).
// The bytes of every packet of upstream's Call, written to RODUSTRY_OUT/vectors/api-packets.json. It uses
// VectorsSaves' worlds:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsApiPackets.java tools/extract/VectorsSaves.java
//
// A row for each packet id: [the class, whether a server and whether a client may be sent it, its priority, and what it
// writes as a server and as a client, in hex]. Its fields hold what sample() makes for their types, and in a second pair
// null where a field may be null. tests/net/PacketCodec.spec.luau fills the port's with the same.
package rodustry;

import arc.graphics.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.struct.Queue;
import arc.util.io.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.io.*;
import mindustry.logic.*;
import mindustry.net.*;
import mindustry.type.*;
import mindustry.ui.builder.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.ArrayList;
import java.util.List;

import static rodustry.VectorsSaves.*;

public class VectorsApiPackets{
    static boolean server;
    static Player player;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        inGame(() -> java.nio.file.Files.write(dir.resolve("api-packets.json"), packets().getBytes(StandardCharsets.UTF_8)));
    }

    /** The value of the i-th field, from 0, if it has this type. */
    static Object sample(Class<?> type, String name, int i) throws Exception{
        Unit unit = Groups.unit.index(0);
        if(type == boolean.class) return i % 2 == 1;
        if(type == byte.class) return (byte)(i * 37 - 5);
        if(type == short.class) return (short)(i * 1003 - 7);
        if(type == int.class) return i * 70001 - 9;
        if(type == long.class) return name.equals("time") ? 1700000000123L : 0x0102030485060708L * (i % 2 == 0 ? 1 : -1);
        if(type == float.class) return i * 1.7f - 0.3f;
        if(type == double.class) return i * 1.7 - 0.3;
        if(type == String.class) return name + " \u00e9 " + i;
        if(type == Player.class || type == Itemsc.class) return type == Player.class ? player : unit;
        if(type == Unit.class) return unit;
        if(type == Building.class) return Groups.build.index(0);
        if(type == Tile.class) return Vars.world.tile(3, 4);
        if(type == Block.class) return Blocks.duo;
        if(type == Team.class) return Team.crux;
        if(type == Item.class) return Items.lead;
        if(type == Liquid.class) return Liquids.slag;
        if(type == Effect.class) return Fx.hitBulletSmall;
        if(type == Color.class) return new Color(0.25f, 0.5f, 0.75f, 1f);
        if(type == arc.audio.Sound.class) return Sounds.shoot;
        if(type == int[].class) return new int[]{1, -2, 300000};
        if(type == short[].class) return new short[]{1, -2, 30000};
        if(type == byte[].class) return new byte[]{1, -2, 127, 0};
        if(type == String[][].class) return new String[][]{{"a", "b\u00e9"}, {}, {"c"}};
        if(type == ItemStack[].class) return ItemStack.with(Items.copper, 5, Items.sand, 70000);
        if(type == LiquidStack[].class) return LiquidStack.with(Liquids.water, 1.5f);
        if(type == Vec2.class) return new Vec2(1.5f, -2.25f);
        if(type == IntSeq.class) return IntSeq.with(5, -6);
        if(type == Rules.class){
            Rules rules = new Rules();
            rules.waveSpacing = 123f;
            rules.pvp = true;
            return rules;
        }
        if(type == MapObjectives.class){
            MapObjectives objectives = new MapObjectives();
            objectives.add(new MapObjectives.ItemObjective(Items.lead, 40));
            return objectives;
        }
        if(type == MapObjectives.ObjectiveMarker.class) return new MapObjectives.ShapeMarker(8f, 16f, 3f, 45f);
        if(type == LMarkerControl.class) return LMarkerControl.pos;
        if(type == Packets.KickReason.class) return Packets.KickReason.vote;
        if(type == Packets.AdminAction.class) return Packets.AdminAction.trace;
        if(type == UnitType.class) return UnitTypes.mono;
        if(type == UnitCommand.class) return UnitCommand.rebuildCommand;
        if(type == UnitStance.class) return UnitStance.holdFire;
        if(type == Units.UnitSyncContainer.class) return new Units.UnitSyncContainer(unit);
        if(type == Weather.class) return Weathers.snow;
        if(type == mindustry.entities.bullet.BulletType.class) return Vars.content.bullets().get(3);
        if(type == Content.class) return Blocks.router;
        if(type == Administration.TraceInfo.class){
            return new Administration.TraceInfo("1.2.3.4", "id", "en", true, false, 7, 8, new String[]{"1.2.3.4"}, new String[]{"a", "b"});
        }
        if(type == MenuResult.class){
            MenuResult result = new MenuResult();
            result.token = 0x0102030485060708L;
            result.result = "ok";
            result.values.put("slider", 1.5f);
            return result;
        }
        if(UiBuilder.NodeBuilder.class.isAssignableFrom(type)) return UiBuilder.label("text").id("one");
        if(type == TypeIO.ClientBuildPlans.class){
            TypeIO.ClientBuildPlans plans = new TypeIO.ClientBuildPlans();
            plans.add(new BuildPlan(4, 5, 1, Blocks.conveyor));
            return plans;
        }
        if(type == Queue.class){
            Queue<BuildPlan> plans = new Queue<>();
            plans.add(new BuildPlan(4, 5, 1, Blocks.sorter, Items.sand));
            plans.add(new BuildPlan(6, 7));
            return plans;
        }
        if(type == Object.class) return new Object[]{Items.sand, "text", 5, new Point2(1, -2), null}[i % 5];
        throw new IllegalStateException("no sample of " + type);
    }

    /** What may be null in a call. */
    static boolean nullable(Class<?> type){
        return type == String.class || type == Unit.class || type == Building.class || type == Tile.class || type == Object.class || type == Player.class;
    }

    static String written(mindustry.net.Packet packet, boolean asServer) throws Exception{
        server = asServer;
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        packet.write(new Writes(new DataOutputStream(bytes)));
        return quote(hex(bytes.toByteArray()));
    }

    static String packets() throws Exception{
        Vars.net = new Net(null){
            @Override
            public boolean server(){
                return server;
            }

            @Override
            public boolean client(){
                return !server;
            }
        };
        scene(2);
        player = Player.create();
        player.name = "someone";
        player.team(Team.sharded);
        player.add();
        List<String> rows = new ArrayList<>();
        for(int id = 0; ; id++){
            mindustry.net.Packet packet;
            try{
                packet = Net.newPacket((byte)id);
            }catch(IndexOutOfBoundsException end){
                break;
            }
            StringBuilder row = new StringBuilder("[" + quote(packet.getClass().getSimpleName()) + ", " + packet.allow(true) + ", " + packet.allow(false) + ", " + packet.getPriority());
            if(packet.getClass().getPackageName().equals("mindustry.gen")){
                for(boolean nulls : new boolean[]{false, true}){
                    int i = 0;
                    boolean any = false;
                    for(Field field : packet.getClass().getDeclaredFields()){
                        if(Modifier.isStatic(field.getModifiers()) || field.getName().equals("DATA")) continue;
                        boolean none = nulls && nullable(field.getType());
                        any |= none;
                        field.set(packet, none ? null : sample(field.getType(), field.getName(), i));
                        i++;
                    }
                    if(!nulls || any) row.append(", ").append(written(packet, true)).append(", ").append(written(packet, false));
                }
            }
            rows.add(row.append("]").toString());
        }
        return rows(rows);
    }
}
