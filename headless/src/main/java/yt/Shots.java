package yt;

import com.mojang.blaze3d.platform.NativeImage;
import java.lang.reflect.Method;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.Properties;
import net.fabricmc.fabric.api.client.gametest.v1.FabricClientGameTest;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestSingleplayerContext;
import net.minecraft.client.Screenshot;
import net.minecraft.core.BlockPos;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.level.levelgen.Heightmap;

/** Loads the pack in the real game, walks through a few scenes and saves what it sees. */
@SuppressWarnings("UnstableApiUsage")
public class Shots implements FabricClientGameTest {
	private ClientGameTestContext ctx;
	private TestSingleplayerContext sp;
	private final Path run = Path.of("").toAbsolutePath();
	private final StringBuilder report = new StringBuilder();
	private int x0, y0, z0;

	@Override
	public void runTest(ClientGameTestContext context) {
		ctx = context;
		String only = System.getenv().getOrDefault("SCENES", "all");
		try {
			Files.createDirectories(run.resolve("out"));
			ctx.getInput().resizeWindow(1280, 720);
			ctx.runOnClient(mc -> { mc.options.hideGui = true; mc.options.renderDistance().set(7); mc.options.simulationDistance().set(5); });
			say("GL " + ctx.computeOnClient(mc -> org.lwjgl.opengl.GL11.glGetString(org.lwjgl.opengl.GL11.GL_RENDERER) + " | " + org.lwjgl.opengl.GL11.glGetString(org.lwjgl.opengl.GL11.GL_VERSION)));
			sp = ctx.worldBuilder().setUseConsistentSettings(false).adjustSettings(c -> c.setSeed("yoiyami")).create();
			try {
				scenes(only);
			} finally {
				sp.close();
			}
		} catch (Throwable t) {
			say("STOPPED " + t);
			java.io.StringWriter w = new java.io.StringWriter();
			t.printStackTrace(new java.io.PrintWriter(w));
			say(w.toString());
		}
		save();
	}

	private void scenes(String only) throws Exception {
		for (String c : new String[] {"gamerule doDaylightCycle false", "gamerule doWeatherCycle false", "gamerule doMobSpawning false", "gamerule sendCommandFeedback false", "gamerule randomTickSpeed 0", "gamerule doFireTick false", "gamemode spectator @a", "weather clear", "time set 1500"}) cmd(c);
		int[] p = sp.getServer().computeOnServer(s -> {
			ServerLevel l = s.overworld();
			BlockPos b = l.getSharedSpawnPos();
			l.getChunk(b.getX() >> 4, b.getZ() >> 4);
			return new int[] {b.getX(), l.getHeight(Heightmap.Types.MOTION_BLOCKING_NO_LEAVES, b.getX(), b.getZ()), b.getZ()};
		});
		x0 = p[0]; y0 = Math.max(p[1], 63); z0 = p[2];
		say("spawn " + x0 + " " + y0 + " " + z0);
		look(x0 - 14, y0 + 9, z0 - 18, x0, y0 + 2, z0);
		chunks();
		build();
		look(x0 - 8, y0 + 4.2, z0 - 11, x0 + 1, y0 + 2, z0);
		shot("01_day_medium", "MEDIUM", Map.of(), 40);
		shot("02_day_low", "LOW", Map.of(), 25);

		time(14200);
		shot("03_night_medium", "MEDIUM", Map.of(), 40);
		look(x0 + 7, y0 + 1.7, z0 - 12, x0 - 6, y0 + 1.5, z0 - 2);
		shot("04_fireflies", "MEDIUM", Map.of("SEASONS", "3", "FIREFLIES", "1.0"), 40);

		// lamps: once with every block listed, once with a pack that has never heard of them
		set(0, 3, 0, "air");
		set(-1, 0, 1, "sea_lantern"); set(1, 0, 2, "torch");
		look(x0 + 1.9, y0 + 1.9, z0 - 1.9, x0 - 2, y0 + 0.9, z0 + 2.2);
		shot("05_lamp_listed", "MEDIUM", Map.of(), 35);
		shot("06_lamp_unlisted", "YoiyamiModTest.zip", "MEDIUM", Map.of(), 35);
		set(-1, 0, 1, "redstone_lamp[lit=true]");
		shot("07_lamp2_unlisted", "YoiyamiModTest.zip", null, Map.of(), 30);
		set(-1, 0, 1, "air"); set(1, 0, 2, "air"); set(0, 3, 0, "lantern[hanging=true]");

		// rain on the windows
		time(12700); rain(1.0f);
		look(x0 - 1.0, y0 + 1.75, z0 - 1.6, x0 - 1.6, y0 + 1.35, z0 - 6);
		shot("08_rain_inside", "HIGH", Map.of(), 45);
		look(x0 - 1.2, y0 + 1.8, z0 - 5.0, x0 - 1.0, y0 + 1.6, z0);
		shot("09_rain_outside", null, Map.of(), 30);
		rain(0.0f);

		// seasons, looking over the lawn into the forest
		time(2500);
		look(x0 + 9, y0 + 7, z0 + 9, x0 - 14, y0 + 2.5, z0 - 16);
		shot("10_autumn", "MEDIUM", Map.of("SEASONS", "4"), 35);
		shot("11_winter", "MEDIUM", Map.of("SEASONS", "5"), 35);

		time(18000);
		look(x0 + 1, y0 + 2.2, z0 + 11, x0 - 3, y0 + 9, z0 - 12);
		shot("12_aurora", "MEDIUM", Map.of("AURORA", "2"), 45);

		// footprints: a cold place, a snow cover, and somebody who walked through it
		time(1300);
		cmd("fillbiome " + (x0 - 14) + " " + (y0 - 4) + " " + (z0 - 14) + " " + (x0 + 14) + " " + (y0 + 12) + " " + (z0 + 14) + " minecraft:snowy_plains");
		cmd("fill " + (x0 - 13) + " " + y0 + " " + (z0 - 13) + " " + (x0 + 13) + " " + y0 + " " + (z0 + 13) + " minecraft:snow replace minecraft:air");
		fill(-2, 0, -2, 2, 0, 2, "air");
		look(x0 - 9.5, y0 + 2.6, z0 - 11.5, x0 - 4, y0 + 0.1, z0 - 6.5);
		shot("13_snow_before", "MEDIUM", Map.of(), 25);
		for (int i = 0; i < 9; i++) cmd(String.format(java.util.Locale.ROOT, "summon minecraft:villager %.2f %.3f %.2f {NoAI:1b,Silent:1b,Rotation:[%df,0f]}", x0 - 9.0 + i * 0.85, y0 + 0.125, z0 - 9.2 + i * 0.55, -57));
		ctx.waitTicks(8);
		shot("14_snow_walkers", null, Map.of(), 4);
		cmd("tp @e[type=minecraft:villager] ~ ~-60 ~"); cmd("kill @e[type=minecraft:villager]");
		ctx.waitTicks(25);
		shot("15_snow_prints", null, Map.of(), 12);

		// other dimensions
		for (String d : new String[] {"the_nether", "the_end"}) {
			int[] q = open(d);
			cmd("execute in minecraft:" + d + " run tp @a " + q[0] + " " + q[1] + " " + q[2] + " 45 8");
			chunks();
			shot(d.equals("the_nether") ? "16_nether" : "17_end", "HIGH", Map.of(), 30);
		}
	}
	/** Somewhere with room to look around. */
	private int[] open(String d) {
		if (d.equals("the_end")) return new int[] {30, 74, 30};
		return sp.getServer().computeOnServer(s -> {
			ServerLevel l = s.getLevel(net.minecraft.world.level.Level.NETHER);
			for (int x = 8; x < 200; x += 12) for (int z = 8; z < 60; z += 12) for (int y = 38; y < 90; y += 6) {
				boolean ok = true;
				for (int i = -10; i <= 2 && ok; i += 2) for (int k = -2; k <= 10 && ok; k += 2) for (int j = 0; j < 6 && ok; j += 2) ok = l.getBlockState(new BlockPos(x + i, y + j, z + k)).isAir();
				if (ok) return new int[] {x, y, z};
			}
			return new int[] {8, 60, 8};
		});
	}
	private void time(int t) { cmd("time set " + t); ctx.waitTicks(2); }
	private void rain(float r) {
		cmd(r > 0 ? "weather rain 100000" : "weather clear 100000");
		ctx.waitTicks(2);
		sp.getServer().runOnServer(s -> s.overworld().setRainLevel(r));
		ctx.runOnClient(mc -> mc.level.setRainLevel(r));
		ctx.waitTicks(2);
	}

	/** A small house with windows and lamps, on a lawn. */
	private void build() {
		fill(-13, -4, -13, 13, -2, 13, "dirt");
		fill(-13, -1, -13, 13, -1, 13, "grass_block");
		fill(-13, 0, -13, 13, 38, 13, "air");
		fill(-3, -1, -3, 3, -1, 3, "oak_planks");
		fill(-3, 0, -3, 3, 3, 3, "spruce_planks");
		fill(-3, 0, -3, 3, 0, 3, "cobblestone");
		fill(-2, 0, -2, 2, 3, 2, "air");
		fill(-4, 4, -4, 4, 4, 4, "dark_oak_planks");
		fill(-3, 5, -3, 3, 5, 3, "dark_oak_planks");
		fill(-2, 1, -3, -1, 2, -3, "glass");
		fill(1, 1, -3, 2, 2, -3, "orange_stained_glass");
		fill(-3, 1, -1, -3, 2, 1, "glass_pane[north=true,south=true]");
		fill(3, 0, 0, 3, 1, 0, "air");
		set(0, 3, 0, "lantern[hanging=true]");
		set(-2, 0, 2, "crafting_table");
		set(-6, 0, -6, "torch");
		set(6, 0, -7, "soul_torch");
		set(5, 0, 2, "copper_block"); set(6, 0, 2, "gold_block"); set(7, 0, 2, "iron_block");
	}

	// ── helpers ──
	private void cmd(String c) { sp.getServer().runCommand(c); }
	private void fill(int a, int b, int c, int d, int e, int f, String s) { cmd("fill " + (x0 + a) + " " + (y0 + b) + " " + (z0 + c) + " " + (x0 + d) + " " + (y0 + e) + " " + (z0 + f) + " minecraft:" + s); }
	private void set(int a, int b, int c, String s) { cmd("setblock " + (x0 + a) + " " + (y0 + b) + " " + (z0 + c) + " minecraft:" + s); }
	private void look(double x, double y, double z, double tx, double ty, double tz) {
		double dx = tx - x, dy = ty - y, dz = tz - z;
		double yaw = Math.toDegrees(Math.atan2(-dx, dz)), pitch = -Math.toDegrees(Math.atan2(dy, Math.hypot(dx, dz)));
		cmd(String.format(java.util.Locale.ROOT, "tp @a %.3f %.3f %.3f %.2f %.2f", x, y - 1.62, z, yaw, pitch));
		ctx.waitTicks(3);
	}
	private void chunks() {
		// a slow client only asks for a chunk now and then: answer for it
		try {
			for (int i = 0; i < 45; i++) {
				sp.getServer().runOnServer(s -> s.getPlayerList().getPlayers().forEach(q -> q.connection.chunkSender.onChunkBatchReceivedByClient(64f)));
				ctx.waitTicks(2);
			}
			say("chunks loaded: " + ctx.computeOnClient(mc -> mc.level.getChunkSource().getLoadedChunksCount()));
		} catch (Throwable t) { say("chunks: " + t); }
	}
	private void say(String s) { System.out.println("[yoiyami] " + s); report.append(s).append('\n'); save(); }
	private void save() { try { Files.writeString(run.resolve("out/report.txt"), report.toString()); } catch (Exception e) { e.printStackTrace(); } }

	private static Object iris(String m) throws Exception { Method f = Class.forName("net.irisshaders.iris.Iris").getMethod(m); return f.invoke(null); }

	private void shot(String name, String profile, Map<String, String> extra, int ticks) { shot(name, "Yoiyami.zip", profile, extra, ticks); }
	private void shot(String name, String pack, String profile, Map<String, String> extra, int ticks) {
		try {
			long t0 = System.currentTimeMillis();
			if (profile != null) {
				Map<String, String> o = new LinkedHashMap<>();
				Properties q = new Properties();
				try (var r = Files.newBufferedReader(run.resolve("profiles/" + profile + ".properties"))) { q.load(r); }
				for (String k : q.stringPropertyNames()) o.put(k, q.getProperty(k));
				o.putAll(extra);
				StringBuilder b = new StringBuilder();
				o.forEach((k, v) -> b.append(k).append('=').append(v).append('\n'));
				Files.writeString(run.resolve("shaderpacks/" + pack + ".txt"), b.toString());
				Files.writeString(run.resolve("config/iris.properties"), "enableShaders=true\nshaderPack=" + pack + "\ndisableUpdateMessage=true\nmaxShadowRenderDistance=32\n");
				ctx.runOnClient(mc -> iris("reload"));
			}
			long t1 = System.currentTimeMillis();
			ctx.waitTicks(ticks);
			long t2 = System.currentTimeMillis();
			String state = ctx.computeOnClient(mc -> {
				Object pm = iris("getPipelineManager");
				Object pl = pm.getClass().getMethod("getPipelineNullable").invoke(pm);
				Optional<?> err = (Optional<?>) iris("getStoredError");
				NativeImage im = Screenshot.takeScreenshot(mc.getMainRenderTarget());
				im.writeToFile(run.resolve("out/" + name + ".png"));
				im.close();
				int gl = org.lwjgl.opengl.GL11.glGetError();
				return (pl == null ? "none" : pl.getClass().getSimpleName()) + " pack=" + iris("getCurrentPackName") + " error=" + err.map(Object::toString).orElse("no") + " gl=" + gl;
			});
			say(name + ": " + state + " | load " + (t1 - t0) / 1000 + " s, " + (t2 - t1) / Math.max(ticks, 1) + " ms per tick");
		} catch (Throwable t) {
			say(name + " FAILED: " + t);
		}
	}
}
