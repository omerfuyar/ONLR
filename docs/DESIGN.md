# ONLR Technical Design

This document explains how ONLR is built: its parts, the project's files, the engine, the link between editor and game, and export. What ONLR is, and how a user works with it, is in [GUIDE.md](GUIDE.md), whose words this document uses; section 0 holds the rules that every part keeps to.

**How to read it:**

- Everything here is decided. Open questions and pending work are in [TODO.md](TODO.md).
- Code samples are only illustrations of a file or an interface.
- Samples that need a library use bump, a library for collision. It stands for any library: this document chooses none.
- Technical terms are explained in the glossary at the end.
- "OpenECS DESIGN" names [OpenECS's DESIGN.md](https://github.com/omerfuyar/OpenECS/blob/dev/docs/DESIGN.md), and "OpenECS-std DESIGN" [OpenECS-std's](https://github.com/omerfuyar/OpenECS-std/blob/dev/docs/DESIGN.md). OpenECS changes often, so this document links to them and repeats nothing of theirs. Only the editor depends on OpenECS: section 13, and what sections 1, 2.2, 12.4 and 16 say of the editor.

---


## Contents

| Section                     | Document                                                                                | Code area                                                                     |
| --------------------------- | --------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| 0. Rules                    | [0. Rules](#0-rules)                                                                    | All parts                                                                     |
| 1. Conventions              | [design/01-foundations.md](design/01-foundations.md#1-conventions)                      | `packages/onlr/`, `plugins/onlr/`                                             |
| 2. Parts                    | [design/01-foundations.md](design/01-foundations.md#2-parts)                            | `packages/`, `plugins/`, `samples/`                                           |
| 3. Projects                 | [design/01-foundations.md](design/01-foundations.md#3-projects)                         | `manifest.lua`, project folders                                               |
| 4. Data files               | [design/01-foundations.md](design/01-foundations.md#4-data-files)                       | `packages/onlr/library/data.lua`, `formats.lua`                               |
| 5. Nodes                    | [design/02-nodes-and-components.md](design/02-nodes-and-components.md#5-nodes)          | `packages/onlr/library/node.lua`, `tree.lua`                                  |
| 6. Components               | [design/02-nodes-and-components.md](design/02-nodes-and-components.md#6-components)     | `packages/onlr/library/component.lua`, `property.lua`, `graph.lua`, `blocks/`, `aseprite.lua` |
| 7. The engine's functions   | [design/03-engine-runtime.md](design/03-engine-runtime.md#7-the-engines-functions)      | `packages/onlr/library/tree.lua`, `save.lua`, `translate.lua`                 |
| 8. The loop                 | [design/03-engine-runtime.md](design/03-engine-runtime.md#8-the-loop)                   | `packages/onlr/library/loop.lua`, `life.lua`, `init.lua`                      |
| 9. Instances                | [design/03-engine-runtime.md](design/03-engine-runtime.md#9-instances)                  | `packages/onlr/library/instances.lua`                                         |
| 10. The engine's components | [design/03-engine-runtime.md](design/03-engine-runtime.md#10-the-engines-components)    | `packages/onlr/components/`                                                   |
| 11. Libraries               | [design/04-packages.md](design/04-packages.md#11-libraries)                             | `packages/`                                                                   |
| 12. The runner and the link | [design/05-runner.md](design/05-runner.md#12-the-runner-and-the-link)                   | `plugins/onlr/runner/`, `plugins/onlr/link.lua`, `runnerlink.lua`, `runners.lua` |
| 13. The editor              | [design/06-editor.md](design/06-editor.md#13-the-editor)                                | `plugins/onlr/`, `preset.lua`                                                 |
| 14. Export                  | [design/07-export-and-tests.md](design/07-export-and-tests.md#14-export)                | `plugins/onlr/export.lua`, `export_worker.lua`, `squashfs.lua`, `android.lua`, `exe.lua` |
| 15. LÖVE                    | [design/07-export-and-tests.md](design/07-export-and-tests.md#15-löve)                  | `plugins/onlr/runtimes.lua`, `.github/scripts/package.sh`                     |
| 16. Tests                   | [design/07-export-and-tests.md](design/07-export-and-tests.md#16-tests)                 | `samples/`, `shuild.c`                                                        |
| 17. Versions and releases   | [design/07-export-and-tests.md](design/07-export-and-tests.md#17-versions-and-releases) | `.github/release-notes/`, `.github/workflows/release.yml`                     |
| Glossary                    | [design/07-export-and-tests.md](design/07-export-and-tests.md#glossary)                 | —                                                                             |

---

## 0. Rules

ONLR is the visual editor LÖVE never had, without taking LÖVE away: a project stays a plain, git-friendly LÖVE folder of Lua scripts and plain Lua tables with zero lock-in. What follows are the rules every part keeps to — the engine, the editor, the packages and what users are given. A design that breaks one of them is changed, not the rule. When a better design is found, it replaces the old one cleanly without keeping compatibility baggage. The rules that a library keeps to become a package are in 11.2.

### 0.1 Principles

1. **LÖVE is unchanged.** ONLR uses LÖVE's own executables, and a game needs nothing else to run. ONLR ships no changed LÖVE.
2. **A project is a LÖVE game.** LÖVE runs the folder without the editor (3.1).
3. **LÖVE stays in reach.** A script uses LÖVE's names and may call all of LÖVE (6.3).
4. **Data, not generated code.** The editor writes data, and a fixed engine reads it. The only code in a project is the user's, the engine's and that of its libraries. A graph is data too: the engine builds its code in memory, and no file of it is written (6.8).
5. **One renderer.** LÖVE draws everything the user sees of a game, in the editor too (12.3).
6. **The engine's components are written as the user's are.** They use only what a script can use (2.1).
7. **Parts stand alone.** The engine knows no library and nothing of the editor, and a library does not know the engine. The editor knows a game by its files and by what LÖVE tells it (12.5), and has tools for the engine's own components alone, such as the Shape tool for `onlr.shape`. Neither the engine nor the editor knows a package: not by its name, and not by what only its types have, which is its name in other words. What one package can give the editor, any other can give the same way (11.2).
8. **Files are Lua tables.** Every data file of ONLR is a Lua file that returns a table, with definitions that guide a code editor (4).
9. **Few dependencies.** A library is included only when it earns its place (11.2).
10. **Easy to set up.** One archive holds everything that making and running a game needs, and nothing is installed (15.3).
11. **Do not lose what is not understood.** A field or a component that the editor does not know is kept when it writes a file (4.2).
12. **Composition, not inheritance.** A node is what its components make it, and a node file is made of nodes and of instances of other node files. No component type inherits another.
13. **One way for one job.** Every package is used the same way. One job is one component type, and its variants are a choice in it, whose inspector shows only what the chosen one uses, such as a shape's kind; different jobs are types of their own, in a folder when they are a family. Values use LÖVE's names, and the same meaning has the same name in every package, such as `origin` for the point that is at the node's place.
14. **One owner per value.** A value that two components of a node would hold is held by one, and the others read it there, such as a node's outline, which drawing, physics, shadows and collision share. So a change is made once.
15. **Modular and indexed.** Each module has one job, dependencies run one way without cycles, and every part names the section that describes it so changes stay local and maintenance stays low.

### 0.2 What stays in the user's code

All of the game's logic. A script may call any function of LÖVE (6.3).

What LÖVE or a library already does has no part of the engine for it: the user's scripts call the library, through a package's components (11.2) or as its own documentation says (11.1). Turning keys and buttons into a game's actions is baton's (11.9), and menus inside the game are SUIT's (11.13). Saving the game is data, as the rest is: `onlr.saved` says what a save keeps of its node, the engine takes the snapshot and puts it back, and the package binser keeps it in LÖVE's save folder (7.3, 11.15), as the owner chose on 2026-12-08.

### 0.3 Not in the design

- Changing LÖVE, or shipping a changed LÖVE.
- A code editor. Users write scripts in their own.
- Opening a game that was not made with ONLR as a project. Such a game has no nodes to edit.
