# ONLR's copy of tick

These are the files of rxi's [tick](https://github.com/rxi/tick), at the version that the package's manifest names, with its
licence. They are changed so that stopping is safe while the library updates, and so that the package's component uses only
the library's own functions (DESIGN.md, sections 11.2 and 11.8). ONLR maintains them.

Each change is marked with a comment that starts with `ONLR:`. To take a newer version, copy its `tick.lua` here and make
the same changes:

1. `update` walks the list from its end, and `remove` took an item out by moving the last one into its place. So an item
   that stopped another in its function, during the walk, made the walk update one twice, skip one, or reach past the
   list's end and fail. While `update` walks, `remove` only marks the item, `_stopped`, and takes it out of the table by
   its object; the walk passes over marked items, and after it takes them out of the list, keeping the others' order.
   `update` takes out the event that fires, by the event and not by its index, in the same way, and calls a recurring
   event again only while it is not stopped.
2. The group gets `stop()`, which stops every event, as each item's own `stop` does, and `count`, the items that are not
   stopped.

To offer upstream. Then run the `tweens` sample's test.
