-- The package's manifest. Data only: the editor reads it, and the game never loads it.
---@type onlr.Package
return {
  format = 1,
  name = "statemachine",
  description = "Finite state machines",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.2.0",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/, changed by ONLR as library/ONLR.md says.
  library = {
    version = "1.0.0",
    commit = "96fc10ee123479cf2e5fb8ffe9cdde2fd6df0877",
    source = "https://github.com/kyleconroy/lua-state-machine",
    license = "MIT",
  },
  -- Its component types are the files of components/: components/machine.lua is statemachine.machine.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "stateChanged", arguments = "event: string, from: string, to: string", doc = "The machine entered its initial state (event and from are nil) or transitioned by an event" },
  },
}
