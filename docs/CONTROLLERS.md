# Controllers

The launcher is fully navigable with a DualSense or Xbox pad through
GameController.

- Ember focus ring, Big Picture-style
- A / Cross = select
- B / Circle = back
- L1/LB and R1/RB change sidebar sections
- Glyphs follow the connected pad type

In-game the same pad is mapped to **XInput and DInput** for Wine. A JSON
snapshot is written to `Documents/WinePrefix/cinderforge-pad.json` for a
later winebus hook. Rumble uses `GCDeviceHaptics`. DualSense touchpad click
and slide are exposed as mouse down / delta when that toggle is on.
