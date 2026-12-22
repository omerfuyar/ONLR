---@type onlr.Graph
return {
  format = 1,
  properties = {
    { name = "numbers", kind = "list", item = "number" },
    { name = "at", kind = "integer", default = 1 },
    { name = "got", kind = "number", default = 0 },
  },
  blocks = {
    { id = "g3tn00", type = "property.get", x = 0, y = 100, values = { name = "numbers" } },
    { id = "g3tat0", type = "property.get", x = 0, y = 200, values = { name = "at" } },
    { id = "it3m00", type = "table.item", x = 200, y = 100, inputs = { index = "g3tat0.value", table = "g3tn00.value" } },
    { id = "l0ad00", type = "event.load", x = 0, y = 0, flow = { out = "s3tg00" } },
    { id = "s3tg00", type = "property.set", x = 400, y = 0, values = { name = "got" }, inputs = { value = "it3m00.item" } },
  },
}
