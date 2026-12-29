# ONLR Not Love Runtime

ONLR is an editor and an engine layer for 2D games that run on [LÖVE 11.5](https://love2d.org) built with [OpenECS](https://github.com/omerfuyar/OpenECS). Its engine is a Lua library that gives a LÖVE game nodes and components. Its editor is where you arrange them, run the game and export it. It also ships useful, already existing Lua libraries built for LÖVE.

Libraries used in ONLR named packages. Like onlr (engine itself), bump (for box collision), moonshine (for post processing) etc. You can add any package by yourself as well if it doesn't ship with ONLR.

LÖVE stays unchanged as the runtime for every exported game. You can export `.love` files that any LÖVE 11.5 runs, or ship LÖVE together with your game as a standalone native build for Linux, Windows or Android.

## Documents

- [docs/GUIDE.md](docs/GUIDE.md): how to make a game with ONLR.
- [docs/DESIGN.md](docs/DESIGN.md) + [docs/design/](docs/design/): what ONLR is and how it is built.
- [docs/TODO.md](docs/TODO.md): open questions and pending work.
- [AGENTS.md](AGENTS.md): instructions for AI agents working in this repository.

## Starting up

Download the archive for your platform from the [releases](https://github.com/omerfuyar/ONLR/releases), unpack it anywhere, and run `ONLR` (`ONLR.cmd` on Windows) script. Archive holds the editor (OpenECS) and the included packages. The editor has several download hints (like LÖVE 11.5 or Android export dependencies) wherever you need them. A release's archive holds this file and `GUIDE.md` (from [docs/GUIDE.md](docs/GUIDE.md)) as well.

`ONLR --install` adds ONLR to your system's list of programs; `ONLR --uninstall` removes it.

See `ONLR gallery` for an example project that shows what ONLR does. Presented as rooms, one for each feature.

See [docs/GUIDE.md](docs/GUIDE.md) to learn how to use ONLR.

## Development

### Dependencies

See [development](https://github.com/omerfuyar/OpenECS#development) section of OpenECS and build it.

### Cloning

In the same folder where OpenECS is:

``` shell
git clone --recurse-submodules https://github.com/omerfuyar/ONLR
cd ONLR/
```

or

``` shell
git clone https://github.com/omerfuyar/ONLR
cd ONLR/
git submodule update --init --recursive
```

### Running

[Shuild](https://github.com/omerfuyar/shuild) helps using the program. Compile the build script and rest will be handled by it on every platform:

``` shell
gcc shuild.c -o shuild.exe -O3
./shuild.exe -h
```

``` text
❯ ./shuild.exe -h
Puts the engine and the packages into every sample so they are usable with LOVE: love samples/gallery

Usage: ./shuild.exe [FLAG...]

Flags:
  -e, --editor [PROJECT...]  Then start the editor, on a project's folder if one is named: a full path, or one from this folder.
  -i, --install              Add the editor to the system's launcher.
  -u, --uninstall            Remove it from the system's launcher.
  -t, --test [SAMPLE...]     Then run the tests of the samples named, such as gallery, or all samples. Prints pass or FAIL for each.
  -j, --jobs N               How many tests run at once, up to 64; 0 runs as many as the computer has processors. (default 0)
  -o, --openecs FOLDER       The folder of OpenECS's build: a full path, or one from this folder. (default 'OpenECS/')
  -l, --love PROGRAM         LÖVE 11.5's executable command or path, or LOVE env var. (default 'love')
  -c, --compiler CC          The compiler that compiles this file again when it changes. (default 'gcc' on Linux, 'clang' on Windows)
  -h, --help                 Show this help message.
```

So to run the gallery sample from the OpenECS build we have:

```shell
./shuild.exe -e samples/gallery/ -o ../OpenECS/build/Release/bin/ # -l /path/to/love
```

To start ONLR from your system's launcher, install it:

```shell
./shuild.exe -i
```

Run it again whenever you move the repository since the launcher's entry names it by its full path.

To uninstall:

``` shell
./shuild.exe -u
```

### Testing

The samples under `samples/` are the tests. Sample games run with LÖVE 11.5, and the editor tests (`samples/editor/`) run with OpenECS.

Run all tests, or specific samples:

``` shell
./shuild.exe -t
./shuild.exe -t gallery coinrun
```

If OpenECS is built next to this repo instead of inside `OpenECS/`, pass `-o` so the editor tests run too (without OpenECS, editor tests are skipped):

``` shell
./shuild.exe -t -o ../OpenECS/build/Debug/bin/
```

Sample tests use the LÖVE executable passed to `-l`, else the `LOVE` environment variable, else `love`. On Linux, sample tests run offscreen (`SDL_VIDEODRIVER=offscreen`, which requires EGL). To use the LÖVE runtime downloaded by the editor:

``` shell
export LOVE=~/.local/share/OpenECS/tools/io.github.omerfuyar.ONLR/data/runtimes/11.5/linux-x86_64/love/AppRun
```

On Windows:

``` shell
set LOVE=%APPDATA%\OpenECS\tools\io.github.omerfuyar.ONLR\data\runtimes\11.5\windows-x86_64\love\love.exe
```

### Checks

GitHub CI checks every pull request across:

- **Linux:** builds OpenECS in Debug, runs sample and editor tests (`./shuild.exe -t`) offscreen.
- **Windows:** builds OpenECS in Release, runs sample and editor tests (`./shuild.exe -t`) with `lovec.exe`; only the test of the Android export is Linux's alone.
- **Lua:** checks Lua files with [LuaLS](https://luals.github.io) against `dependencies/love2d/library` and generated OpenECS definitions (`.luarc.json`).

To run the Lua check locally once OpenECS is placed in `OpenECS/`:

``` shell
./OpenECS/OpenECS --definitions OpenECS/include
lua-language-server --check=. --checklevel=Warning
```
