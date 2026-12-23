-- A root that onlr.tree.loadAhead loads: files of each kind, one in an instance's base, and one that a preload names.
---@type onlr.NodeFile
return {
  format = 1,
  id = "f4r000",
  name = "Far",
  components = {
    files = {
      pictures = {
        "images/one.png",
        "images/two.png",
      },
      shader = "plain.glsl",
      song = "sounds/song.wav",
      sound = "sounds/blip.wav",
    },
  },
  children = {
    {
      id = "sp4rk1",
      instance = {
        base = "nodes/spark.lua",
      },
    },
  },
}
