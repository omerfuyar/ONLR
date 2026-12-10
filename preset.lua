-- ONLR's editor, as an OpenECS tool: the plugins it needs, and where their panels go (DESIGN 13.1).
-- Run it with: OpenECS/OpenECS --preset preset.lua, and a project's folder after it to open the project.
---@type ecs.Preset
return {
  format = 5,
  name = "onlr",
  version = "0.2.0",
  app = { id = "io.github.omerfuyar.ONLR", name = "ONLR", icon = "plugins/onlr/icon.png", categories = { "Development", "IDE" } },
  depends = { onlr = "0.1", console = "0.1", files = "0.1", viewer = "0.1", git = "0.1" },
  pluginsDir = "plugins",
  -- a project's folder, or a file in it, named on the command line opens the project (DESIGN 13.2)
  open = "onlr.openPath",
  -- the title bar's menus, in their order: the plugin onlr fills File, Edit and Game, OpenECS-std's history adds Undo and Redo to
  -- Edit, and the core gives Panel and Window (DESIGN 13.2, OpenECS DESIGN 6.11)
  menus = { "File", "Edit", "Game", "Panel", "Window" },
  settings = {
    -- the window opens at 1920 by 1080, the screen that the layout is made for, as the owner chose on 2026-12-04; on a smaller
    -- screen the bars over the node view wrap (DESIGN 13.1)
    ["ecs.windowWidth"] = 1920,
    ["ecs.windowHeight"] = 1080,
    -- the editor starts as it was closed: the project, the panels and their locks, and the projects opened last (DESIGN 13.2)
    ["ecs.keepSession"] = true,
    -- a new console shows from Info up, where the game's prints are; OpenECS-std's console starts at Warnings
    ["console.show"] = "Info",
  },
  -- a workspace for each kind of editing, as Blender's are: a file opens in the workspace of its kind, and a future tool, as a tile
  -- map's, adds its own when it comes, so the menu holds only what can be used and leaves room for the user's (DESIGN 13.1)
  workspaces = {
    {
      name = "Scene",
      windows = {
        {
          split = "horizontal",
          {
            share = 1560,
            split = "vertical",
            {
              share = 2,
              split = "horizontal",
              -- the columns are shares, in the proportions that the owner drew for a window of 2000 across: 290, 1270 and 440, so a
              -- narrower window gives the side columns less too, and the bars over the node view keep room (DESIGN 13.1)
              { share = 290, panels = { { type = "onlr.hierarchy" } } },
              {
                share = 1270,
                split = "vertical",
                -- Transform and Game are bars over the node view, where Transform's tools act and the game plays (DESIGN 13.1)
                {
                  size = 40,
                  split = "horizontal",
                  -- Game holds more than Transform, with its window's dropdown, Turn and Touch, so it takes more of the row, and each
                  -- fits one line at 1920 across; Overlays, at the Game bar's right, as the owner chose on 2026-12-04, is as wide as its
                  -- six icons (DESIGN 13.3)
                  { share = 9, panels = { { type = "onlr.transform" } } },
                  { share = 11, panels = { { type = "onlr.game" } } },
                  { size = 236, panels = { { type = "onlr.overlays" } } },
                },
                { share = 1, panels = { { type = "onlr.view" } } },
              },
            },
            { share = 1, panels = { { type = "files.tree" }, { type = "console.log" }, { type = "git.view" } } },
          },
          {
            share = 440,
            split = "vertical",
            -- Action, the history's buttons and Save, on top of the inspector and the history, whose changes it acts on, as in the
            -- Script and Shader workspaces
            { size = 40, panels = { { type = "onlr.action" } } },
            { share = 2, panels = { { type = "onlr.inspector" }, { type = "history.list" } } },
            { share = 1, panels = { { type = "viewer.file" } } },
          },
        },
      },
    },
    -- Script: the graph panel at the left, over the files where the graphs are and the console where their errors show; at its
    -- right, as the owner drew it on 2026-12-03, Action, the inspector of the chosen nodes, and a node view over its Game bar, where a
    -- change of a block is played and watched (DESIGN 13.9); that column is 600 of 2000, wider than the Scene's, so the Game bar holds
    -- its buttons, its Window, Turn and Touch on one line at 1920 across, as the owner chose on 2026-12-04
    {
      name = "Script",
      windows = {
        {
          split = "horizontal",
          {
            share = 1400,
            split = "vertical",
            { share = 3, panels = { { type = "onlr.graph", state = { kind = "script" } } } },
            -- the tree of folders is off, and the files show ira-scripts/, where the graphs are, locked there, as the owner chose on
            -- 2026-12-05, so opening another file does not move them; the files panel reads a state of its version (OpenECS-std DESIGN 29)
            {
              share = 1,
              panels = { { type = "files.tree", state = { treeShown = false, dir = "ira-scripts/", locked = true }, stateVersion = 2 }, { type = "console.log" }, { type = "git.view" } },
            },
          },
          {
            share = 600,
            split = "vertical",
            { size = 40, panels = { { type = "onlr.action" } } },
            { share = 1, panels = { { type = "onlr.inspector" } } },
            -- its title's dropdown chooses the node file that it shows, of those that use the graph (DESIGN 13.9), and the Game bar
            -- under it plays that one alone
            { share = 1, panels = { { type = "onlr.view", state = { follow = true } } } },
            { size = 40, panels = { { type = "onlr.game" } } },
          },
        },
      },
    },
    -- Shader: as Script, with the Preview panel, the shader on a picture, in place of the node view and its Game bar (DESIGN 13.9)
    {
      name = "Shader",
      windows = {
        {
          split = "horizontal",
          {
            share = 1560,
            split = "vertical",
            { share = 3, panels = { { type = "onlr.graph", state = { kind = "shader" } } } },
            -- the tree of folders is off, and the files show ira-shaders/, locked there, as in the Script workspace
            {
              share = 1,
              panels = { { type = "files.tree", state = { treeShown = false, dir = "ira-shaders/", locked = true }, stateVersion = 2 }, { type = "console.log" }, { type = "git.view" } },
            },
          },
          {
            share = 440,
            split = "vertical",
            { size = 40, panels = { { type = "onlr.action" } } },
            { share = 1, panels = { { type = "onlr.inspector" } } },
            { share = 1, panels = { { type = "onlr.preview" } } },
          },
        },
      },
    },
    -- Tile, as the owner drew it on 2026-12-10: the node hierarchy at the left; the Tiles bar and the Game bar over the node view, where
    -- the tile tools paint the chosen grid; the files, at tilesets/ and locked there as the Script workspace's are at ira-scripts/, the
    -- console and Git under both; at the right, Action, the inspector, the palette and the Tileset bar under it (DESIGN 13.10)
    {
      name = "Tile",
      windows = {
        {
          split = "horizontal",
          {
            share = 1360,
            split = "vertical",
            {
              share = 3,
              split = "horizontal",
              { share = 320, panels = { { type = "onlr.hierarchy" } } },
              {
                share = 1040,
                split = "vertical",
                {
                  size = 40,
                  split = "horizontal",
                  { share = 1, panels = { { type = "onlr.tiletools" } } },
                  { share = 1, panels = { { type = "onlr.game" } } },
                },
                -- its title's dropdown chooses the node file that it shows, of those that hold a grid (DESIGN 13.10)
                { share = 1, panels = { { type = "onlr.view", state = { follow = true, kind = "tile" } } } },
              },
            },
            {
              share = 1,
              panels = { { type = "files.tree", state = { dir = "tilesets/", locked = true }, stateVersion = 2 }, { type = "console.log" }, { type = "git.view" } },
            },
          },
          {
            share = 560,
            split = "vertical",
            { size = 40, panels = { { type = "onlr.action" } } },
            { share = 9, panels = { { type = "onlr.inspector" }, { type = "onlr.inspector", state = { kind = "tile" } } } },
            { share = 5, panels = { { type = "onlr.palette" } } },
            { size = 40, panels = { { type = "onlr.tilesets" } } },
          },
        },
      },
    },
  },
}
