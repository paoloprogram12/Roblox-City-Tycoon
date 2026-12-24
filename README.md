# Roblox City Tycoon

A Roblox city tycoon and destruction sandbox. Clear your land, build by hand, knock old buildings
down, and work your way up from a hammer to a bulldozer.

The game lives in two places, and you need access to both:

| What | Where |
| --- | --- |
| Code, plots, buildings and starting tools | This GitHub repo |
| Spawn, lighting, mesh libraries and the rest of the world | The shared game in Roblox Studio |

[Rojo](https://rojo.space) copies the files from this repo into Studio every time you save.

## Setup

You only do this once.

### 1. Get access

Send Paolo your Roblox username and your GitHub username. Then:

- **Roblox:** accept his friend request. You may also have to pass Roblox's age check before Studio
  lets you into a shared game.
- **GitHub:** accept the invite to this repo.

### 2. Install the basics

- [Roblox Studio](https://create.roblox.com)
- [VS Code](https://code.visualstudio.com), with the **Luau Language Server** extension if you want
  autocomplete
- [Git](https://git-scm.com)

### 3. Download the repo

```bash
git clone https://github.com/paoloprogram12/Roblox-City-Tycoon.git
cd Roblox-City-Tycoon
```

### 4. Install Rojo

Rokit installs the exact Rojo version this project uses. Install Rokit first.

Mac:

```bash
curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
```

Windows (PowerShell):

```powershell
Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
```

Close the terminal and open a new one in the project folder. Then run:

```bash
rokit install
rojo plugin install
```

Restart Studio if it was open.

## Every time you work

1. Get the latest code:

   ```bash
   git switch main
   git pull
   ```

2. Make a branch for what you're working on:

   ```bash
   git switch -c my-feature
   ```

3. Open the game: go to the [Creator Dashboard](https://create.roblox.com/dashboard/creations), find
   **Roblox City Tycoon Game** under **Shared With Me**, and click **Edit in Studio**.
4. Check that nobody else is connected with Rojo (see the rules below).
5. Start Rojo in the project folder and leave it running:

   ```bash
   rojo serve
   ```

6. In Studio, open the **Rojo** plugin from the Plugins tab and click **Connect**.
7. Edit the files in VS Code. They show up in Studio when you save. Press **Play** to test.
8. When it works, save it to GitHub and open a pull request:

   ```bash
   git add .
   git commit -m "What you changed"
   git push -u origin my-feature
   ```

9. Disconnect Rojo when you're done.

## Rules so we don't erase each other's work

- **Edit scripts in VS Code, never in Studio.** Rojo overwrites script changes made in Studio.
- **The same goes for `Plots`, `Baseplate`, `Buildings` and the starting tools.** They come from this
  repo too.
- **Only one person connects Rojo to the shared game at a time.** Connecting replaces the code in the
  game with the code on your computer. Say so in chat before you connect.
- **Pull before you connect.** Otherwise you put old code back into the game.
- **Don't delete anything in `ServerStorage`.** The game uses those models to load the building meshes,
  and they aren't in this repo.

## Controls

| Key | What it does |
| --- | --- |
| `1` to `5` | Pick a tool |
| `B` | Toolbox: your tools and materials |
| `F` | Build menu |
| `E` | Take or place a piece |
| Click | Swing, or place what you're carrying |
| `Shift` | Hold to sprint |
| `V` | Cycle the camera: third person, shift lock, first person |
| `R` / `Q` | Rotate / cancel while choosing where to build |
| Z / X | Narrower / wider road, while painting roads |

With a tool or a plank in your hands, you can only hit or place what the dot is on.

**Free materials for testing:** step on the button in the middle of the spawn. Every step gives you 25
of each. It only exists in Studio, so players never see it.

**Saving:** every player's city is saved every 90 seconds and when they leave. Studio has its own saves,
so testing never touches a real player's. For those to stay after you press Stop, turn on
**Game Settings > Security > Enable Studio Access to API Services** once.

On the sidewalk in front of your plot are two pads for developers:

- **DEV: RESET SAVE** (step on it twice) erases your save and starts you over.
- **DEV: SAVE + RELOAD** does what leaving and coming back does.

In the real game only the game's owner and the ids in `DEVELOPERS` (`Cities.server.luau`) get them.

## Where things are

| Folder | What's in it |
| --- | --- |
| `src/client` | What each player sees and does: menus, camera, aiming, effects |
| `src/server` | The rules: placing, building, demolishing, gathering, money |
| `src/shared` | Settings both sides use, like tool stats and building costs |
| `src/buildings` | The shack models, piece by piece |
| `src/starterpack` | The tools you start with |
| `src/workspace` | The plots of land |
| `blender` | The 3D models and the scripts that make them |
| `tests` | Automatic checks |

Good files to start with:

- `src/shared/BuildingCatalog.luau`: buildings, costs and income
- `src/shared/ToolCatalog.luau`: tools, prices and power
- `src/shared/RoadCatalog.luau`: the kinds of road and the steps to build them
- `src/server/Cities.server.luau`: giving out plots, saving and loading
- `src/server/CitySmash.server.luau`: smashing the city's towers, and putting them back up
- `src/server/CityParts.luau`: the towers' doors and stairs, and the bits they break into
- `src/shared/CityBuildings`: the tower models, one file each
- `src/client/Mountains.luau`: the mountains and tunnels round the map
- `src/server/RoadSite.luau`: the tape, cones and signs round a road in progress
- `src/shared/Reach.luau`: how close you have to stand to do things
- `src/server/Construction.luau`: how building works
- `src/server/Demolition.server.luau`: how demolishing works

The `FramedShackLevel` and `ShackLevel` files in `src/buildings` are written by scripts in `blender`, so
don't edit them by hand.

## Tests

Optional. You need Python 3:

```bash
python3 -m pip install lupa
python3 -m unittest discover tests
```

Run these after changing the shacks or `src/shared/Structure.luau`.

## If something goes wrong

- **`rojo` or `rokit` isn't found:** close the terminal and open a new one.
- **Rojo won't connect:** make sure `rojo serve` is still running, and that the plugin and the terminal
  show the same Rojo version. Running `rojo plugin install` again updates the plugin.
- **Your changes don't show up:** check that the Rojo plugin says it's connected and that you saved the
  file. If you're already playing, stop and press Play again.
- **The game isn't under Shared With Me:** ask Paolo to check that you have **Edit** access under
  **Collaborate** in Studio.
