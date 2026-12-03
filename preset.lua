-- ONLR's editor, as an OpenECS tool: the plugins it needs, and where their panels go (DESIGN 13.1).
-- Run it with: OpenECS/OpenECS --preset preset.lua, and a project's folder after it to open the project.
---@type ecs.Preset
return {
  format = 3,
  name = "onlr",
  version = "0.1.0",
  app = { id = "io.github.omerfuyar.ONLR", name = "ONLR", icon = "plugins/onlr/icon.png", categories = { "Development", "IDE" } },
  depends = { onlr = "0.1", console = "0.1", files = "0.1", viewer = "0.1" },
  pluginsDir = "plugins",
  -- a project's folder, or a file in it, named on the command line opens the project (DESIGN 13.2)
  open = "onlr.openPath",
  -- the search over everything's palette, from any panel, on Unity's key for it (DESIGN 13.8), the game's functions, which the Game bar and
  -- the Game menu show, and save, which acts on the whole project; the core binds undo and redo to OpenECS-std's history (DESIGN 13.1)
  keys = {
    ["Ctrl+K"] = "onlr.palette",
    ["Ctrl+S"] = "onlr.save",
    F5 = "onlr.play", F6 = "onlr.playFile", F7 = "onlr.pause", F8 = "onlr.step", ["Shift+F5"] = "onlr.stop",
  },
  settings = {
    -- the editor starts as it was closed: the project, the panels and their locks, and the projects opened last (DESIGN 13.2)
    ["ecs.keepSession"] = true,
    -- a new console shows from Info up, where the game's prints are; OpenECS-std's console starts at Warnings
    ["console.show"] = "Info",
    -- the search's box at the right of the title bar, with its keys, which opens the palette below it (DESIGN 13.8)
    ["ecs.titleButtons"] = { { "onlr.palette", label = "Search everything", side = "right", look = "field", width = 260 } },
    -- the title bar's menus, which are the tool's menu (DESIGN 13.2, OpenECS DESIGN 6.11): what acts on the whole project, as
    -- Unity's File, Edit and a menu of the game; the settings and the panels put themselves under Tools
    ["ecs.titleMenus"] = {
      { label = "File", "onlr.newProject", "onlr.openProject", "onlr.save", { "ecs.app.quit", label = "Quit" } },
      {
        label = "Edit",
        { "history.undo", label = "Undo" }, { "history.redo", label = "Redo" },
        { "onlr.copyChosen", label = "Copy" }, { "onlr.pasteChosen", label = "Paste" },
        { "onlr.duplicateChosen", label = "Duplicate" }, { "onlr.deleteChosen", label = "Delete" },
        { "onlr.selectAll", label = "Select All" }, { "onlr.selectWithChildren", label = "Select Children" },
        { "onlr.palette", label = "Search" },
      },
      {
        label = "Game",
        { "onlr.play", setting = "onlr.playing" }, { "onlr.playFile", label = "Play This Node" }, { "onlr.pause", label = "Pause", setting = "onlr.paused" },
        "onlr.step", "onlr.stop", { "onlr.restart", label = "Restart the Node Preview" },
      },
      -- every panel of the editor: an entry gives the focus to the open one, or opens one (DESIGN 13.2)
      {
        label = "Panel",
        { "onlr.showNodeView", label = "Node View" }, { "onlr.showHierarchy", label = "Node Hierarchy" },
        { "onlr.showInspector", label = "Inspector" }, { "onlr.showTransform", label = "Transform" }, { "onlr.showGame", label = "Game" },
        { "onlr.showAction", label = "Action" }, { "onlr.showFiles", label = "Files" }, { "onlr.showConsole", label = "Console" },
        { "onlr.showViewer", label = "Viewer" }, { "onlr.showHistory", label = "History" }, { "onlr.showPreview", label = "Preview" }, { "onlr.search", label = "Search" },
        { "onlr.showProjectSettings", label = "Project Settings" }, { "onlr.showExport", label = "Export" },
      },
      { label = "Window", "ecs.layout.reopen", "ecs.layout.maximize", "ecs.layout.popOut", "ecs.layout.lock", "ecs.layout.moveToNewWorkspace", "ecs.layout.reset" },
    },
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
                  -- Transform holds more than Game, so it takes more of the row, and each fits one line at 1280 across
                  { share = 11, panels = { { type = "onlr.transform" } } },
                  { share = 9, panels = { { type = "onlr.game" } } },
                },
                { share = 1, panels = { { type = "onlr.view" } } },
              },
            },
            { share = 1, panels = { { type = "files.tree" }, { type = "console.log" } } },
          },
          {
            share = 440,
            split = "vertical",
            { share = 2, panels = { { type = "onlr.inspector" }, { type = "history.list" } } },
            { share = 1, panels = { { type = "viewer.file" } } },
            -- Action, the history's buttons and Save, under the inspector and the history, whose changes it acts on
            { size = 40, panels = { { type = "onlr.action" } } },
          },
        },
      },
    },
    -- Script: a graph panel, beside the files where the graphs are and over the console where their errors show, with Action, and at
    -- its right a node view under the Game bar, where a change of a block is played and watched (DESIGN 13.9)
    {
      name = "Script",
      windows = {
        {
          split = "horizontal",
          {
            share = 290,
            split = "vertical",
            -- the tree of folders is off, and the files start in ira-scripts/, where the graphs are; the files panel reads a state of its version (OpenECS-std DESIGN 29)
            { share = 1, panels = { { type = "files.tree", state = { treeShown = false, dir = "ira-scripts/" }, stateVersion = 2 } } },
            { size = 40, panels = { { type = "onlr.action" } } },
          },
          {
            share = 1710,
            split = "vertical",
            {
              share = 3,
              split = "horizontal",
              { share = 3, panels = { { type = "onlr.graph", state = { kind = "script" } } } },
              {
                share = 2,
                split = "vertical",
                { size = 40, panels = { { type = "onlr.game" } } },
                -- its title's dropdown chooses Follow Scene, the Scene's node file, at first, or a node file of its own, which the
                -- Game bar's Play plays alone (DESIGN 13.9)
                { share = 1, panels = { { type = "onlr.view", state = { follow = true } } } },
              },
            },
            { share = 1, panels = { { type = "console.log" } } },
          },
        },
      },
    },
    -- Shader: a graph panel, beside the files where the graphs are and over the console where their errors show, with Action (DESIGN 13.9)
    {
      name = "Shader",
      windows = {
        {
          split = "horizontal",
          {
            share = 290,
            split = "vertical",
            -- the tree of folders is off, and the files start in ira-shaders/, as in the Script workspace
            { share = 1, panels = { { type = "files.tree", state = { treeShown = false, dir = "ira-shaders/" }, stateVersion = 2 } } },
            { size = 40, panels = { { type = "onlr.action" } } },
          },
          {
            share = 1710,
            split = "vertical",
            -- the Preview panel at the graph's right, the shader on a picture (DESIGN 13.9)
            {
              share = 3,
              split = "horizontal",
              { share = 3, panels = { { type = "onlr.graph", state = { kind = "shader" } } } },
              { share = 1, panels = { { type = "onlr.preview" } } },
            },
            { share = 1, panels = { { type = "console.log" } } },
          },
        },
      },
    },
  },
}
