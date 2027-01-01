# AGENTS.md

Instructions for AI agents, such as Claude Code and Antigravity, working in this repository. Read this file fully before doing anything.

This is the only file written for agents. Everything else is written for humans. This file does not repeat project information; it tells you where to find it.

ONLR's editor is an OpenECS tool, and this repository is worked on as OpenECS is. OpenECS's [AGENTS.md](https://github.com/omerfuyar/OpenECS/blob/dev/AGENTS.md) applies here in full: how to work with the owner, the boundaries, git, working beside other agents and writing documents. Read it first: in a checkout beside this one, it is `../OpenECS/AGENTS.md`. This file names only what is different here.

## Where things are

| File                             | What it holds                                                                                                                                                                                                                                                                                                                                                                                                                      |
| -------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [README.md](README.md)           | Short introduction.                                                                                                                                                                                                                                                                                                                                                                                                                |
| [docs/DESIGN.md](docs/DESIGN.md) | ONLR's rules (section 0), section map, and chapters in `docs/design/`: the project's files, the engine, the runner and the link, the editor, export.                                                                                                                                                                                                                                                                               |
| [docs/GUIDE.md](docs/GUIDE.md)   | The user's guide: what ONLR is, its scope and glossary, and how to make a game with it, step by step.                                                                                                                                                                                                                                                                                                                              |
| [docs/TODO.md](docs/TODO.md)     | Open questions and pending tasks.                                                                                                                                                                                                                                                                                                                                                                                                  |
| `packages/`                      | The engine, in `packages/onlr/`, which every project holds as its `packages/onlr/` (`docs/DESIGN.md`, section 8.3), and the packages that ONLR ships, such as `packages/bump/` (`docs/DESIGN.md`, section 11.2).                                                                                                                                                                                                                   |
| `plugins/`                       | The editor's plugin, `onlr`, with a file for each part and the runner's files in `onlr/runner/` (`docs/DESIGN.md`, sections 12.1 and 13.1). The panels that know nothing of ONLR, `files`, `viewer` and `console`, are OpenECS-std's.                                                                                                                                                                                              |
| `preset.lua`                     | The editor's preset: the plugins it needs, and where their panels go.                                                                                                                                                                                                                                                                                                                                                              |
| `samples/`                       | Small projects, which are the tests, `gallery/`, the demonstration of every feature, and `check.lua`, the tests' helper (`docs/DESIGN.md`, section 16).                                                                                                                                                                                                                                                                            |
| `shuild.c`                       | The build script: it puts the engine into the samples, runs the tests and starts the editor (`docs/DESIGN.md`, section 16).                                                                                                                                                                                                                                                                                                        |
| `dependencies/`                  | Submodules: shuild and shu, which `shuild.c` builds with, and love2d, LÖVE's definitions from LuaCATS (`docs/DESIGN.md`, section 4.3).                                                                                                                                                                                                                                                                                             |
| `.clang-format`                  | How clang-format formats `shuild.c`, as OpenECS's does.                                                                                                                                                                                                                                                                                                                                                                            |
| `.gitattributes`                | Text files keep `\n` on every system, and the libraries' files stay as their authors wrote them.                                                                                                                                                                                                                                                                                                                                    |
| `.github/`                       | Checks, the release workflow, rulesets, the releases' descriptions in `release-notes/`, and the scripts that agents and CI run: `check.sh`, `test.sh` and `package.sh`, which makes ONLR's archive (`docs/DESIGN.md`, section 15.3), and `strings.lua`, which gathers the text that users see into `build/strings.md` for the owner to read before a release (section 17). `scripts/assets/` makes the samples' images and sounds. |
| `.agents/`                       | `skills/`, the procedures for verifying, measuring, reviewing and changing OpenECS; `hooks/`, the hook for Claude Code's cloud sessions and the one that keeps Antigravity out of `dependencies/`; `hooks.json`, which runs it; and `notes.md`, why the tools are set up as they are.                                                                                                                                              |
| `.claude/`                       | Claude Code's settings, and `skills`, a link to `.agents/skills/`.                                                                                                                                                                                                                                                                                                                                                                 |
| `.luarc.json`                    | How the Lua language server checks the repository's Lua files.                                                                                                                                                                                                                                                                                                                                                                     |
| `LICENSE.md`                     | The license, 0BSD.                                                                                                                                                                                                                                                                                                                                                                                                                 |

Before you propose or change anything, read `docs/DESIGN.md`'s section 0 and its Contents, and `docs/GUIDE.md`'s section 1.1, then every chapter in `docs/design/` the task touches.

## Current stage

The plan is done, and the implementation has started. Build it in small milestones, and keep `docs/DESIGN.md` and `docs/design/` in step with the code: when the code shows a better way, or a gap, write the decision into the design docs in the same piece of work, and tell the owner. Add each new part of the repository to the table above.

## Differences

### The project

- LÖVE is never changed, and ONLR ships no changed LÖVE (DESIGN 0.1). Do not propose a design that needs one.
- Think from the editor's side too. A node file is read, written and tracked by the editor, not by a person: choose its format for that.
- Composition over inheritance, everywhere: in the engine, in the editor and in what users are given (DESIGN 0.1).
- Never be afraid of removing code and breaking things. ONLR has no users yet: delete a concept, a format or a whole design when a better one is found, and keep nothing for compatibility. Give versions little thought.
- The engine and the editor know no package, neither by its name nor by what only its types have, and the editor has tools for the engine's own components alone (DESIGN 0.1, rule 7, and 11.2). Ask of each mark, check, panel and text that you plan: could another package, of anyone's, do the same with no change in the engine or the editor? When a package seems to need a tool or a panel of its own, stop, and ask the owner first whether its system belongs in the engine.
- Before you build a panel, sort what it draws and takes into what knows ONLR and what does not, and add the second to the standard plugin that it belongs to, in the same piece of work (DESIGN 13.1). Not every panel becomes a standard plugin.
- OpenECS changes often. Know what it and its standard plugins can do, and read them again before you rely on them: [DESIGN.md](https://github.com/omerfuyar/OpenECS/blob/dev/docs/DESIGN.md), [GUIDE.md](https://github.com/omerfuyar/OpenECS/blob/dev/docs/GUIDE.md) and [OpenECS-std's DESIGN.md](https://github.com/omerfuyar/OpenECS-std/blob/dev/docs/DESIGN.md). Do not bind ONLR's design to it: only `docs/design/06-editor.md` (section 13) depends on OpenECS, and it links to OpenECS's documents and repeats nothing of theirs.
- OpenECS, OpenECS-std and OpenECS-examples are the owner's too. When a fix or a feature belongs in one of them, make it there instead of working around it in ONLR:
  - Work in `../OpenECS`, with its `std/` and `examples/`, on a branch of that repository named as OpenECS's file says. OpenECS's AGENTS.md and its skills apply there: pull-requests, interface-change for a change to the plugin interface, submodule-bump for moving `std/` and `examples/`, and a feature that works from C and from Lua alike.
  - A change to the core or a standard plugin gets a test in OpenECS-examples, in the same piece of work.
  - Land it in the order of OpenECS's pull-requests skill, with ONLR's branch of the same name, whose checks build OpenECS's branch; ONLR's pull request merges last. Build OpenECS from that branch and lay out `OpenECS/` from it (Checks) before ONLR relies on it.
  - Write nothing of ONLR's into OpenECS's documents.
  - Ask first when the change is a matter of taste for other tools, such as a new look or a default; note it in TODO.md, Tasks, until the owner answers.
- When you work from TODO.md, do first the items of OpenECS and OpenECS-std that ONLR waits on, then ONLR's own.
- Do not make a whole game to try ONLR: games are made by people, who judge the tool by them. A sample or a gallery room for a feature is an agent's work.
- Before you change a panel, look at a panel that already does the same thing and match it (DESIGN 13.1); after a fix, search for the same pattern elsewhere and fix it there too.
- The user of ONLR knows LÖVE, or learns it. Keep LÖVE's names and ways, so what they know stays true. They never see OpenECS's internals.
- Before recommending a library for the engine, check LÖVE first, as OpenECS's file says of SDL. Dependencies stay few (DESIGN 0.1, 11.2).
- The packages wrap third-party libraries, and must work together as one. Before changing a package, read DESIGN 11.2 and 11.3, which say what every package does and how a library is adapted, and study the library and LÖVE until the best way is clear. Adapt a library through its public functions and the ways it offers to be extended, else ONLR's marked copy; never a workaround, such as replacing one of LÖVE's functions, reading a library's undocumented fields, or a value hardcoded for one case. A change that breaks a rule fixes the package, not the rule.

### Working with the owner

- Ask whenever instructions clash, in the same batch as the other questions.
- The owner is new to LÖVE and to engine design. Explain what a decision means for a game's author, not only what it is.
- Weigh every choice by three things, for the game's author: consistency, so one thing works as its neighbours do; simplicity, so it is easy to understand; and practicality, so it is easy to use.
- Plan a new feature with the owner interactively, in place of OpenECS's one batch of questions at the end: before designing, ask a few questions at a time, until the owner's wish is clear. For each, explain what each answer means for someone making a game, with a short example, and show the options as the user would see them: a sketch of the inspector or the panel, or a sample file, not only code.
- Say plainly when you disagree with the owner, or when something is unclear. Do not guess.
- Think of feedback generically: when the owner gives a specific example, search the entire repository for the same pattern and apply or record it consistently everywhere.

### Writing user-facing text

- Write short, natural, easy-to-understand English in tooltips, descriptions, notices, placeholders, and doc comments. Avoid bloated or AI-sounding prose.
- Do not leak internal implementation names, LÖVE function details, or out-of-context information about sibling properties or callbacks.
- Check user-facing text with `.github/scripts/strings.lua`.

### Checks

- The samples are the tests (DESIGN 16). Run the tests of what a change touches before each push, and all of them before a pull request.
- A significant feature that a game shows also goes into `samples/gallery`, in the same piece of work (DESIGN 16).
- Every change of behaviour, however small, changes the documents that describe it in the same commit: `docs/DESIGN.md` and `docs/design/` for what the code does and its limits, `docs/GUIDE.md` for what a user sees or does, `docs/TODO.md` for what it settles or leaves open, and OpenECS's and OpenECS-std's documents for a change there. Before each commit, search the documents for the feature's names and read what they say against the code. The documents and the behaviour are kept in step always, never later. The references are how you find every place: each comment in the code names the section that describes it, such as `DESIGN 12.6`, and each section names the others it leans on. So before each commit, search the code and the documents for the names and the section numbers of what you changed, and update every place that describes it. Code that a change adds names its section the same way.
- A change that a user sees, such as a panel, a key or a component, goes into GUIDE.md in the same piece of work, as DESIGN does. Check the guide's steps by doing them, in the editor or in a game, with screenshots, as the verify skill says.
- Run an experiment only when a decision depends on its result, and never the same one twice.
- The owner runs experiments on their own computer when asked. Give exact steps: the files, the commands, and what to report back.
- Before each commit, run `.github/scripts/check.sh`: it checks the Lua files with the Lua language server when it is installed.
- People build and test with shuild: `./shuild --test`. `test.sh` runs the same, and prints only problems.
- Before each push, run `.github/scripts/test.sh` for the samples that the change touches, such as `.github/scripts/test.sh coinrun`, and with no names before a pull request. It needs LÖVE 11.5 as `love`, or where `LOVE` names it, and EGL. The editor's tests need OpenECS too, built in Debug and laid out as a release in `OpenECS/`, with its `include/`, as the checks lay it out; without it they are skipped, and the Lua check does not know the `ecs` module.
- The scripts print only problems. Read the logs in `build/tests/` only when a test fails.
- Look at what you changed, in the editor or in a game, offscreen, before you report it as done: a test that passes does not show that a change can be seen or used. The verify skill says how.
- A change to a package that draws is looked at in the gallery's rooms that use it, and in the room Together, beside the same rooms on `dev`: a sample alone does not have the gallery's `onlr.screen`.
- ONLR runs on OpenECS's `dev`: lay out `OpenECS/` from `../OpenECS/build/Debug/bin` after building it, and use what `dev` holds. Nothing waits for an OpenECS release.
- Check documents by reading them: links, section numbers and cross-references.

### Git

- Name your branch as OpenECS's file says, such as `docs/plan`, also when a session's own instructions name a generated branch. The owner wants proper names in pull requests.
- There are two long-lived branches. `dev` is the default, where work is merged. `main` holds what is stable.
- Merge your own work into `dev`, as the owner allowed. Open the pull request from `dev` into `main` when the owner asks; the owner merges it.
- Releases follow OpenECS's: a tag on `main`, a draft release that a workflow makes, and a description in `.github/release-notes/`, written as OpenECS's are. DESIGN 17 says how. Each release holds one release of OpenECS; tag only when the owner asks, and leave publishing the draft to the owner.
