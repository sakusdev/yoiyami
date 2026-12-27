# Yoiyami Shaders (宵闇)

[日本語](README.md) | English

A realistic, low-saturation shader pack for Minecraft Java Edition (1.21.x, Iris). *Yoiyami* is the dusk just after nightfall.

![Morning light on a lakeside cabin](images/yoiyami-1-morning.jpg)

| Day | Sunset | Moonrise |
| --- | --- | --- |
| ![Day](images/yoiyami-2-day.jpg) | ![Sunset](images/yoiyami-3-sunset.jpg) | ![Moonrise](images/yoiyami-4-moonrise.jpg) |

These pictures were rendered in the development environment. They are not in-game screenshots. They use the Photo profile and the companion resource pack Yoiyami Textures.

## Features

- **Light that stops at walls**: light from a window falls outside in the shape of the window, and does not leak around walls and corners (within about 60 blocks of the player).
- **Truly dark nights and caves**: days are bright, nights depend on your lamps. You can change how dark they get.
- **Light and reflections from outside the picture**: bounce light from a wall behind you and reflections of buildings you cannot see are computed too (High and above).
- **Sky and weather**: volumetric clouds, sunrise and sunset, the Milky Way, lightning, settling snow, and a rainbow after rain.
- **Seasons and nature**: leaves and grass that turn with the seasons, aurora in cold regions, fireflies on summer nights, footprints in the snow.
- **Rainy windows**: drops run down the glass and show the view upside down (High and above).
- **Water**: ripples around everything that moves in it, and small waves on the shore.
- **Nether and End**: cooled crust on lava, heat haze and embers, and a black hole in the End.
- **Photography**: depth of field, long exposure, composition guides, and ready-made looks.
- **Lamps from other mods**: glowing blocks that no list knows become light sources, coloured by their texture.

## Installation

1. Install [Iris](https://www.irisshaders.dev/) and Sodium. Servers do not need anything.
2. On this page, choose **Code**, then **Download ZIP**.
3. Put the zip in `.minecraft/shaderpacks` without unpacking it.
4. Select it under Video Settings, Shader Packs.

## Performance

Switch the **profile** at the top of the shader pack settings.

| Profile | For |
| --- | --- |
| Low | When speed matters most |
| Everyday (default) | Normal play |
| High / Ultra | GPUs with room to spare |
| Photo | Screenshots only. Hold the camera still for a second or two first |

## Compatibility

- Minecraft Java Edition 1.21.x with Iris. OptiFine is not supported.
- Supports labPBR resource packs. Without one, materials are derived from the vanilla textures.
- Supports Distant Horizons. Distant terrain does not receive shadows.
- On macOS, block light falls back to a simpler method.

The settings menu is available in English and Japanese. Further notes and the changelog are in [README.txt](README.txt) (Japanese).

## Terms

© 2026 sakusdev

The full terms are in [LICENSE.txt](LICENSE.txt). An English translation follows the Japanese text. If there is any discrepancy between the two, the Japanese version prevails.

| You may | You may not |
| --- | --- |
| Use and modify it for yourself | Reupload it elsewhere (including versions with only settings or names changed) |
| Use it in videos and streams, and earn money from them | Sell it |
| Include it in free modpacks | Claim that you made it |

You may distribute modified versions if you:

- publish the files you changed under the same terms
- give it a different name, without "宵闇" or "Yoiyami"
- keep LICENSE.txt and the copyright notice, and state that you made changes
- make it available free of charge

You may use the pictures in the images folder to introduce or review the shader pack, and crop or caption them. Please add a credit or a link to this page. They may not be used for anything else, such as promoting a modified version.
