-- The package's manifest. Data only, which the editor reads; a game reads its matrices alone (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "smiti18n",
  description = "String localization across languages",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.2.0",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/: the files of its folder smiti18n/.
  library = {
    version = "0.9.5",
    commit = "7246ba75e36a29ff045ee2fe1073036eb24f009d",
    source = "https://github.com/Oval-Tutu/smiti18n",
    license = "MIT",
  },
  -- Its component types are the files of components/: components/language.lua is smiti18n.language.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "languageChanged", arguments = "language: string", doc = "The game's language changed" },
  },
}
