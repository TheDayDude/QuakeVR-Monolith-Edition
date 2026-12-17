# Quake: Monolith VR

VR adaptation of Quake, specifically built with the Monolith progs in mind.

## Spiker push reload

Push a spare Spiker magazine against the seated one to knock it out. The old magazine drops with its remaining ammo. Keep holding the replacement, dip it below the slot and lift it into place. You can also move clear and come back in.

This gesture is exclusive to the Spiker. It uses Solid Magazines (`vr_reload_mag_collide`) and Held Things Collide (`vr_held_collide`). The existing eject controls still work.

## Finger tracking

Monolith animates each finger independently when the OpenXR runtime supplies hand joints alongside a valid controller pose. Missing fingers use the usual trigger, grip and thumb sensors. Tracking affects animation only. Existing controls and grip constraints still apply.

Tracking is enabled by default. Use `vr_finger_tracking 0` in the console to disable it or `vr_finger_tracking 1` to turn it back on. With tracking enabled, `vr_dumpview` reports a mask for each hand. A value of 31 means all five fingers have data, and 0 means none do. The bits are thumb (1), index (2), middle (4), ring (8) and little finger (16).
