# ONLR Not Love Runtime

ONLR is an editor and an engine layer for 2D games that run on [LÖVE 11.5](https://love2d.org) built with [OpenECS](https://github.com/omerfuyar/OpenECS). Its engine is a Lua library that gives a LÖVE game nodes and components. Its editor is where you arrange them, run the game and export it. It also ships useful, already existing Lua libraries built for LÖVE.

Libraries used in ONLR named packages. Like onlr (engine itself), bump (for box collision), moonshine (for post processing) etc. You can add any package by yourself if it doesn't ship with ONLR.

LÖVE stays unchanged as the runtime for every exported game built with ONLR. You can export `.love` files that any LÖVE runs, or ship LÖVE together with that file as single native executable.

## Documents

- [GUIDE.md](GUIDE.md): what ONLR is, and how to make a game with it, step by step.
- [DESIGN.md](https://github.com/omerfuyar/ONLR/blob/dev/DESIGN.md): its rules, and how it is built.
- [TODO.md](https://github.com/omerfuyar/ONLR/blob/dev/TODO.md): what is open.

## Starting up

Download the archive for your platform from the [releases](https://github.com/omerfuyar/ONLR/releases), unpack it anywhere, and run `ONLR` (`ONLR.cmd` on Windows) script. It holds the editor (OpenECS) and the included packages; the editor downloads LÖVE 11.5 when you first click its button in the Game bar. A release's archive holds this file and [GUIDE.md](GUIDE.md) as they are at that release.

`ONLR --install` adds ONLR to your system's list of programs; `ONLR --uninstall` removes it.

See `ONLR gallery` for an example project that shows what ONLR does. Presented as different scenes.

See [GUIDE.md](GUIDE.md) to learn how to use ONLR.

## Development

### Dependencies

See [development](https://github.com/omerfuyar/OpenECS#development) section of OpenECS and build it.

The editor downloads LÖVE 11.5 itself: the first time, its Game bar holds one button, **Download LÖVE 11.5** (DESIGN 15.2). Nothing needs installing.

The samples' tests run games with the LÖVE that the variable `LOVE` names, or else with `love`. Point it at the one that the editor downloaded:

``` shell
export LOVE=~/.local/share/OpenECS/tools/io.github.omerfuyar.ONLR/data/runtimes/11.5/linux-x86_64/love/AppRun
```

On Windows:

``` shell
set LOVE=%APPDATA%\OpenECS\tools\io.github.omerfuyar.ONLR\data\runtimes\11.5\windows-x86_64\love\love.exe
```

### Cloning

In the same folder where OpenECS is:

``` shell
git clone --recurse-submodules https://github.com/omerfuyar/ONLR
cd ONLR/
```

or

``` shell
git clone https://github.com/omerfuyar/ONLR
git submodule update --init --recursive
cd ONLR/
```

### Running

[Shuild](https://github.com/omerfuyar/shuild) helps using the program. Compile the build script and rest will be handled by it on every platform:

``` shell
gcc shuild.c -o shuild.exe -O3
./shuild.exe -h
```

``` text
Usage: ./shuild [FLAG...]

Flags:
  -e, --editor [PROJECT...]  Then start the editor, on a project's folder if one is named
  -i, --install              Add the editor to the system's launcher, with this repository's OpenECS and preset
  -u, --uninstall            Remove it from the system's launcher
  -t, --test [SAMPLE...]     Then run the tests of the samples named, such as coinrun, or of every sample.
                             Prints pass or FAIL for each
  -o, --openecs FOLDER       The folder of OpenECS's release, from this folder: OpenECS/ (the default)
  -l, --love PROGRAM         LÖVE 11.5's executable: what the variable LOVE names, or love (the default)
  -c, --compiler CC          The compiler that compiles this file again when it changes: gcc (the default), or clang
  -h, --help                 Show this help

Puts the engine and the packages into every sample, as a project holds them, so LÖVE runs a sample: love samples/coinrun
```

So to run the gallery sample from the OpenECS build we have:

```shell
./shuild.exe -e samples/gallery/ -o ../OpenECS/build/Release/bin/ # -l /path/to/love/love
```

To start ONLR from the system's launcher, as any program, add it once; run it again after moving the repository, since the launcher's entry names it by its full path:

```shell
./shuild.exe -i
```
