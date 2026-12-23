// Rodustry: original file (GPL-3.0).
// What the defense blocks draw, for the defense lane (docs/LANES.md), written to RODUSTRY_OUT/vectors/defensedraws.json.
// The cases are VectorsPayloads.java's Draws (that file says what one holds), once in each of these settings:
//   still     shields without their shader, and every detail
//   animated  shields for the shader to draw
//   faded     so far out that the second level of detail is fading
//   hidden    and once it is gone
// "dummy" is a target dummy: "plan" as a file of cases, and "builds", each [x, y, its unit's elevation (-1 for no
// unit, 2 for no tether either), its state ([time, dps, total, totalDisplay, timeDisplay, hitsDisplay, dummySize]), what
// draw drew up to its text (there are no fonts), the layer the text is on, what drawSelect drew, and what displayDPS
// (rounded and not), displayTotal and displayHits say]. Those are bits of floats, but for what was drawn or said.
// Beside them, "flashes" is how a wall's flash dies down ([before, Time.delta, after]).
// Each light is written as the sprite "probe", its size the light's radius and its opacity.
// Run it as VectorsDefense.java is run, along with it, VectorsPayloads.java and VectorsView.java.
// tests/core/world/blocks/defense/DefenseDraws.spec.luau replays it.
package rodustry;

import arc.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.world.*;
import mindustry.world.blocks.defense.*;
import mindustry.world.blocks.defense.turrets.*;
import org.junit.jupiter.api.*;

import java.util.*;

public class VectorsDefenseDraws{
    @Test
    public void write() throws Throwable{
        VectorsDefense.launch("defensedraws", VectorsDefenseDraws::draws);
    }

    /** Writes a light where it would be drawn later. */
    static class Lights extends LightRenderer{
        @Override
        public void add(float x, float y, float radius, Color color, float opacity){
            Draw.color(color);
            Draw.rect("probe", x, y, radius, opacity);
            Draw.color();
        }
    }

    /** Finds the case's buildings, in the order the world has them. */
    static class Near extends BlockIndexer{
        @Override
        public boolean eachBlock(Team team, float wx, float wy, float range, Boolf<Building> pred, Cons<Building> cons){
            for(Tile tile : Vars.world.tiles){
                if(tile.build != null && tile.build.within(wx, wy, range + tile.build.hitSize() / 2f) && pred.get(tile.build)) cons.get(tile.build);
            }
            return true;
        }

        @Override
        public boolean eachBlock(Team team, Rect rect, Boolf<Building> pred, Cons<Building> cons){
            for(Tile tile : Vars.world.tiles){
                if(tile.build != null && rect.contains(tile.build.x, tile.build.y) && pred.get(tile.build)) cons.get(tile.build);
            }
            return true;
        }
    }

    static class Someone extends Player{
        Someone(){ team = Team.crux; }
    }

    static Building made(String name, int x, int y) throws Exception{
        return VectorsPayloads.Draws.building(name, x, y, 0);
    }

    static final boolean[] none = new boolean[4];

    static String draws() throws Exception{
        Vars.indexer = new Near();
        Vars.player = new Someone();
        Renderer renderer = (Renderer)VectorsView.unsafe(Renderer.class);
        VectorsPayloads.Draws.field(Renderer.class, "lights").set(renderer, VectorsView.unsafe(Lights.class));
        Vars.renderer = renderer;

        StringJoiner out = new StringJoiner(",\n", "{\n", "}\n");
        out.add("\"still\": " + cases(true));
        renderer.animateShields = true;
        out.add("\"animated\": " + shields(VectorsPayloads.Draws.start()).end());
        renderer.animateShields = false;
        Lod.alpha2 = 0.4f;
        out.add("\"faded\": " + projectors(VectorsPayloads.Draws.start()).end());
        Lod.l2 = false;
        out.add("\"hidden\": " + projectors(VectorsPayloads.Draws.start()).end());
        Lod.l2 = true;
        Lod.alpha2 = 1f;
        out.add("\"flashes\": " + flashes());
        out.add("\"dummy\": " + dummy());
        return out.toString();
    }

    static String cases(boolean all) throws Exception{
        VectorsPayloads.Draws d = VectorsPayloads.Draws.start();
        d.region("block-border", 8, 8);
        shields(d);
        projectors(d);
        walls(d);
        others(d);
        turrets(d);
        return d.end();
    }

    /** What draws a shield. */
    static VectorsPayloads.Draws shields(VectorsPayloads.Draws d) throws Exception{
        for(String name : new String[]{"shield-projector", "large-shield-projector"}){
            d.regions(VectorsPayloads.block(name), "region");
            d.add(made(name, 9, 8), 9, 8, 0, 3f, none, new Object[]{"smoothRadius", 0f, "hit", 0f}, "draw", "drawSelect", "place");
            d.add(made(name, 9, 8), 9, 8, 0, 3f, none, new Object[]{"smoothRadius", 87.25f, "hit", 0.4f}, "draw");
            d.add(made(name, 9, 8), 9, 8, 0, 3f, none, new Object[]{"smoothRadius", 61.5f, "hit", 1.7f}, "draw");
            d.add(made(name, 9, 8), 9, 8, 0, 3f, none, new Object[]{"smoothRadius", 61.5f, "hit", 1f, "broken", true}, "draw");
        }

        BaseShield colored = (BaseShield)Blocks.shieldProjector;
        Color before = colored.shieldColor;
        colored.shieldColor = null;
        d.add(made("shield-projector", 9, 8), 9, 8, 0, 3f, none, new Object[]{"smoothRadius", 50f, "hit", 0.25f, "health", -1f}, "drawShield");
        colored.shieldColor = before;

        d.regions(Blocks.forceProjector, "region", "topRegion");
        for(Object[] fields : new Object[][]{
            {"broken", false, "radscl", 0f, "buildup", 0f, "warmup", 1f, "hit", 0f},
            {"broken", false, "radscl", 1f, "buildup", 210.5f, "warmup", 0.8f, "hit", 0.35f, "phaseHeat", 0.5f},
            {"broken", false, "radscl", 0.6f, "buildup", 0f, "warmup", 1f, "hit", 1.4f},
            {"broken", true, "radscl", 1f, "buildup", 600f, "warmup", 1f, "hit", 1f},
            {"broken", false, "radscl", 0.0001f, "buildup", 1f, "warmup", 0.01f, "hit", 0f}
        }){
            d.add(made("force-projector", 12, 7), 12, 7, 0, 9f, none, fields, "draw", "drawShield", "place", "drawSelect");
        }

        d.regions(Blocks.shieldedWall, "region", "glowRegion");
        for(float[] at : new float[][]{{0f, 0f, 1f}, {1f, 0f, 20f}, {0.37f, 0.8f, 133.25f}, {0.9f, 2f, 71f}}){
            d.add(made("shielded-wall", 5, 6), 5, 6, 0, at[2], none, new Object[]{"shieldRadius", at[0], "hit", at[1]}, "draw");
        }
        return d;
    }

    /** What marks the blocks it reaches, and pulses. */
    static VectorsPayloads.Draws projectors(VectorsPayloads.Draws d) throws Exception{
        d.regions(Blocks.copperWall, "region");
        d.regions(Blocks.router, "region");
        d.regions(Blocks.graphitePress, "region");
        for(String name : new String[]{"mender", "mend-projector", "overdrive-projector", "overdrive-dome"}){
            d.regions(VectorsPayloads.block(name), "region", "topRegion");
            d.near = new Building[]{made("router", 14, 10), made("copper-wall", 14, 12), made("graphite-press", 15, 14), made("router", 45, 40)};
            d.add(made(name, 12, 11), 12, 11, 0, 17.5f, none, new Object[]{"phaseHeat", 0f}, "placeNear", "drawSelect");
            d.add(made(name, 12, 11), 12, 11, 0, 230.25f, none, new Object[]{"phaseHeat", 0.8f}, "drawSelect");
            d.near = new Building[0];
            float[][] at = {{0f, 0f, 0f, 0f}, {17.5f, 1f, 0f, 1f}, {48f, 0.6f, 0.45f, 0.7f}, {51f, 0.6f, 1f, 0.7f}, {98.75f, 1f, 0.2f, 0.1f}, {1234.5f, 0.3f, 0f, 1f}};
            for(float[] v : at){
                d.add(made(name, 12, 11), 12, 11, 0, v[0], none, new Object[]{"heat", v[1], "phaseHeat", v[2], "smoothEfficiency", v[3]}, "draw", "drawCached", "drawLight");
            }
        }
        return d;
    }

    static void walls(VectorsPayloads.Draws d) throws Exception{
        for(String name : new String[]{"door", "door-large", "blast-door"}){
            d.regions(VectorsPayloads.block(name), "region", "openRegion", "fullIcon");
            for(boolean open : new boolean[]{false, true}) d.add(made(name, 6, 5), 6, 5, 0, 0f, none, new Object[]{"open", open}, "draw", "plan");
        }
        d.regions(Blocks.thruster, "region", "topRegion");
        for(int rot = 0; rot < 4; rot++) d.add(made("thruster", 8, 8), 8, 8, rot, 0f, none, new Object[0], "draw", "drawCached", "plan");
        for(String name : new String[]{"copper-wall", "phase-wall", "phase-wall-large", "plastanium-wall"}){
            d.regions(VectorsPayloads.block(name), "region");
            for(float hit : new float[]{0f, 0.0009f, 0.4f, 1f}){
                d.add(made(name, 8, 8), 8, 8, 0, 0f, none, new Object[]{"hit", hit}, "draw", "drawCached");
            }
        }
        d.regions(Blocks.shockMine, "region");
        d.region("shock-mine.teamTopRegion", 34, 37);
        VectorsPayloads.Draws.field(ShockMine.class, "teamRegion").set(Blocks.shockMine, Core.atlas.find("shock-mine.teamTopRegion"));
        d.add(made("shock-mine", 8, 8), 8, 8, 0, 0f, none, new Object[0], "draw", "drawTeam", "drawCracks");
    }

    static void others(VectorsPayloads.Draws d) throws Exception{
        d.regions(Blocks.radar, "region", "baseRegion", "glowRegion");
        d.add(made("radar", 7, 7), 7, 7, 0, 33f, none, new Object[]{"totalProgress", 0f, "lastRadius", 0f}, "draw", "drawSelect", "place");
        d.add(made("radar", 7, 7), 7, 7, 0, 47.5f, none, new Object[]{"totalProgress", 125.5f, "progress", 0.5f, "efficiency", 1f}, "draw", "drawSelect");

        d.regions(Blocks.regenProjector, "region");
        d.near = new Building[]{made("copper-wall", 14, 12), made("router", 22, 14), made("graphite-press", 16, 17)};
        d.add(made("regen-projector", 15, 13), 15, 13, 0, 12f, none, new Object[]{"targets", made("graphite-press", 16, 17)}, "placeNear", "drawSelect");
        d.near = new Building[0];

        d.regions(Blocks.shockwaveTower, "region", "heatRegion");
        for(float[] at : new float[][]{{0f, 0f, 5f}, {1f, 1f, 71.25f}, {0.3f, 0.65f, 900f}}){
            d.add(made("shockwave-tower", 10, 9), 10, 9, 0, at[2], none, new Object[]{"heat", at[0], "potentialEfficiency", at[1]}, "draw", "drawSelect", "place");
        }
    }

    static void turrets(VectorsPayloads.Draws d) throws Exception{
        d.regions(Blocks.buildTower, "region", "baseRegion", "glowRegion");
        for(float[] at : new float[][]{{90f, 0f}, {201.5f, 0.6f}}){
            d.add(made("build-tower", 10, 9), 10, 9, 0, 0f, none, new Object[]{"rotation", at[0], "warmup", at[1]}, "draw", "drawSelect", "place");
        }
        d.clear = new String[]{"glowRegion"};
        d.add(made("build-tower", 10, 9), 10, 9, 0, 0f, none, new Object[]{"rotation", 45f, "warmup", 1f}, "draw");
        d.clear = new String[0];

        d.regions(Blocks.segment, "region", "baseRegion");
        for(float rotation : new float[]{90f, -33.25f}){
            d.add(made("segment", 10, 9), 10, 9, 0, 0f, none, new Object[]{"rotation", rotation}, "draw", "drawSelect", "place");
        }

        d.regions(Blocks.parallax, "region", "baseRegion", "laser", "laserStart", "laserEnd");
        d.add(made("parallax", 10, 9), 10, 9, 0, 0f, none, new Object[]{"rotation", 12f, "any", false}, "draw", "drawSelect", "place");
        d.add(made("parallax", 10, 9), 10, 9, 0, 37f, none, new Object[]{"rotation", 200f, "any", true, "lastX", 20f, "lastY", 131.5f, "strength", 0.7f, "efficiency", 0.9f}, "draw");
        // Carried, it holds nothing.
        d.add(made("parallax", 10, 9), 10, 9, 0, 37f, none, new Object[]{"tile", true, "any", true, "lastX", 20f, "lastY", 131.5f, "strength", 0.7f, "efficiency", 0.9f}, "draw");

        for(String name : new String[]{"duo", "ripple", "hail"}){
            Turret turret = (Turret)VectorsPayloads.block(name);
            d.regions(turret, "region");
            d.add(made(name, 10, 9), 10, 9, 0, 0f, none, new Object[0], "drawSelect", "place", "placeNear");
        }
        // Seen from less far than it reaches, in fog.
        Vars.state.rules.fog = true;
        BaseTurret duo = (BaseTurret)Blocks.duo;
        float before = duo.fogRadiusMultiplier;
        duo.fogRadiusMultiplier = 0.4f;
        out(d);
        duo.fogRadiusMultiplier = before;
        Vars.state.rules.fog = false;
    }

    /** The turret in fog, which the spec tells by its place. */
    static void out(VectorsPayloads.Draws d) throws Exception{
        d.add(made("duo", 33, 9), 33, 9, 0, 0f, none, new Object[0], "place", "drawSelect");
    }

    static String flashes() throws Exception{
        StringJoiner out = new StringJoiner(", ", "[", "]");
        var hit = VectorsPayloads.Draws.field(Wall.WallBuild.class, "hit");
        for(float[] at : new float[][]{{1f, 1f}, {0.6f, 3.7f}, {0.05f, 2f}, {0.0005f, 1f}, {0.3f, 0.1f}}){
            Building b = made("phase-wall", 8, 8);
            hit.set(b, at[0]);
            Time.delta = at[1];
            b.draw();
            out.add("[" + VectorsPayloads.bits(at[0]) + ", " + VectorsPayloads.bits(at[1]) + ", " + VectorsPayloads.bits((float)hit.get(b)) + "]");
        }
        Time.delta = 1f;
        return out.toString();
    }

    static String dummy() throws Exception{
        TargetDummy block = (TargetDummy)Blocks.targetDummy;
        VectorsPayloads.Draws d = VectorsPayloads.Draws.start();
        d.regions(block, "region", "tether", "tetherEnd", "fullIcon");
        d.regions(block.unitType, "fullIcon");
        d.add(made("target-dummy", 11, 4), 11, 4, 0, 0f, none, new Object[0], "plan");

        I18NBundle bundle = Core.bundle;
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.getProperties().put("bar.dps", "{0} a second");
        Core.bundle.getProperties().put("bar.damagetimetotal", "{0} in {1}");
        Core.bundle.getProperties().put("bar.hits", "{0} hits");
        TextureRegion tether = block.tether;
        StringJoiner builds = new StringJoiner(",\n", "[\n", "\n]");
        float[][] states = {{0f, 0f, 0f, 0f, 0f, 0f, 12f}, {1f, 0f, 55.5f, 33.4f, 0.756f, 3f, 20f}, {90.5f, 12.5f, 1234.56f, 1200.5f, 1.5f, 17f, 30f}, {7f, 0.4f, 9f, 8.49f, 0.1f, 1f, 1f}};
        for(float[] state : states){
            for(float elevation : new float[]{-1f, 0f, 0.5f, 0.75f, 2f}){
                TargetDummy.TargetDummyBuild b = (TargetDummy.TargetDummyBuild)made("target-dummy", 11, 4);
                b.team = elevation == 0f ? Team.crux : Team.sharded;
                b.time = state[0];
                b.dps = state[1];
                b.total = state[2];
                b.totalDisplay = state[3];
                b.timeDisplay = state[4];
                b.hitsDisplay = (int)state[5];
                b.dummySize = state[6];
                if(elevation >= 0f){
                    b.unit = UnitTypes.flare.constructor.get();
                    b.unit.type = UnitTypes.flare;
                    b.unit.elevation = elevation;
                    b.unit.set(130f, 71.5f);
                }
                block.tether = elevation == 2f ? Core.atlas.find("none") : tether;
                Draw.reset();
                Draw.scl();
                Draw.z(Layer.block);
                VectorsPayloads.take();
                try{
                    b.draw();
                    throw new IllegalStateException("text with no fonts");
                }catch(NullPointerException e){
                    if(!e.getStackTrace()[0].getMethodName().equals("text")) throw e;
                }
                String drawn = VectorsPayloads.take();
                float layer = Draw.z();
                Draw.reset();
                b.drawSelect();
                builds.add("[" + VectorsPayloads.bits(b.x) + ", " + VectorsPayloads.bits(b.y) + ", " + VectorsPayloads.bits(elevation) + ", " + bitsOf(state) + ", " + drawn + ", " + VectorsPayloads.bits(layer) + ", " + VectorsPayloads.take()
                    + ", " + VectorsPayloads.quote(b.displayDPS(true)) + ", " + VectorsPayloads.quote(b.displayDPS(false)) + ", " + VectorsPayloads.quote(b.displayTotal()) + ", " + VectorsPayloads.quote(b.displayHits()) + "]");
            }
        }
        block.tether = tether;
        Core.bundle = bundle;
        return "{\"plan\": " + d.end() + ", \"builds\": " + builds + "}";
    }

    static String bitsOf(float[] all){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(float f : all) out.add(VectorsPayloads.bits(f));
        return out.toString();
    }
}
