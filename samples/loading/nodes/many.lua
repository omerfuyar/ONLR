-- A large root of 1500 nodes, so loadAhead builds its detached nodes across several frames (DESIGN 7.5).
local children = {}
for i = 1, 1500 do
  children[i] = {
    id = ("m%04d"):format(i),
    name = "Item",
    posX = i,
    components = {
      onlr = {
        sprite = {
          image = "images/two.png",
        },
      },
    },
  }
end

---@type onlr.NodeFile
return {
  format = 1,
  id = "m4ny00",
  name = "Many",
  components = {
    watch = {
      target = "m1500",
      label = "hello",
    },
  },
  children = children,
}
