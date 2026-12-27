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
		shot("01_spawn_medium", "MEDIUM", Map.of(), 40);
		build();
		look(x0 - 8, y0 + 4.2, z0 - 11, x0 + 1, y0 + 2, z0);
		shot("02_cabin_medium", null, Map.of(), 60);
		shot("03_cabin_high", "HIGH", Map.of(), 40);
	}

	/** A small house with windows and lamps, on a lawn. */
	private void build() {
		fill(-13, -4, -13, 13, -2, 13, "dirt");
		fill(-13, -1, -13, 13, -1, 13, "grass_block");
		fill(-13, 0, -13, 13, 9, 13, "air");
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
		try { ctx.waitTicks(20); int n = sp.getClientWorld().waitForChunksRender(2400); say("chunks ready after " + n + " ticks"); } catch (Throwable t) { say("chunks: " + t); }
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
				return (pl == null ? "none" : pl.getClass().getSimpleName()) + " pack=" + iris("getCurrentPackName") + " error=" + err.map(Object::toString).orElse("no");
			});
			say(name + ": " + state + " | load " + (t1 - t0) / 1000 + " s, " + (t2 - t1) / Math.max(ticks, 1) + " ms per tick");
		} catch (Throwable t) {
			say(name + " FAILED: " + t);
		}
	}
}
