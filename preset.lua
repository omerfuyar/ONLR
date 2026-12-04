-- ONLR's editor, as an OpenECS tool: the plugins it needs, and where their panels go (DESIGN 13.1).
-- Run it with: OpenECS/OpenECS --preset preset.lua, and a project's folder after it to open the project.
---@type ecs.Preset
return {
  format = 3,
  name = "onlr",
  version = "0.2.0",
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
    -- the window opens at 1920 by 1080, the screen that the layout is made for, as the owner chose on 2026-12-04; on a smaller
    -- screen the bars over the node view wrap (DESIGN 13.1)
    ["ecs.windowWidth"] = 1920,
    ["ecs.windowHeight"] = 1080,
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
        { "onlr.showOverlays", label = "Overlays" },
        { "onlr.showAction", label = "Action" }, { "onlr.showFiles", label = "Files" }, { "onlr.showConsole", label = "Console" },
        { "onlr.showViewer", label = "Viewer" }, { "onlr.showHistory", label = "History" }, { "onlr.showPreview", label = "Preview" }, { "onlr.search", label = "Search" },
        { "onlr.showProjectSettings", label = "Project Settings" }, { "onlr.showExport", label = "Export" },
      },
      { label = "Window", "ecs.layout.reopen", "ecs.layout.maximize", "ecs.layout.popOut", "ecs.layout.lock", "ecs.layout.moveToNewWorkspace", "ecs.layout.reset",
        "ecs.app.addToLauncher", "ecs.app.removeFromLauncher" },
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
            { share = 1, panels = { { type = "files.tree" }, { type = "console.log" } } },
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
              panels = { { type = "files.tree", state = { treeShown = false, dir = "ira-scripts/", locked = true }, stateVersion = 2 }, { type = "console.log" } },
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
              panels = { { type = "files.tree", state = { treeShown = false, dir = "ira-shaders/", locked = true }, stateVersion = 2 }, { type = "console.log" } },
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
  },
}
