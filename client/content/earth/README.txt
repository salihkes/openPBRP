EARTH MAP
=========

earth.tscn is the whole map. Open it in Godot: the Earth appears, streamed from
the baked tiles on this machine. Everything you place is saved in that one scene.
Enable the "Planet Designer" plugin (Project > Project Settings > Plugins) for the
Planet dock.

Units: 1 unit = 1 metre. The Earth's radius is 637.494 m and its centre is the
origin. North pole = +Y, Greenwich = +Z, 90 degrees east = +X.

Adding a building
-----------------
1. Author the building as an ordinary FLAT scene (.tscn or an imported .glb),
   +Y up, its origin on the ground at its middle. Keep it in this folder or in
   another content pack. No scripts inside: packs are data only.
2. Drag the scene onto the "Placements" node of earth.tscn.
3. Move it with the normal gizmo. While you drag it stays on the ground and
   upright. Rotate it round its own Y axis to turn it. Use uniform scale.
   Or select it and type a latitude and longitude in the Planet dock, then
   "Move there".
4. Save. The scene file stores only the instance, its transform and its settings.
   Bent meshes, terrain, water and collision are never written to disk.

Settings (node metadata on the placed instance; Inspector > Metadata)
---------------------------------------------------------------------
curve         bool   true bends the building round the planet. Default false.
                     The dock's "Bend selection" box sets it. Use it for anything
                     wider than about 5 m; a small prop can stay flat.
pad           float  radius in metres of the ground flattened under it.
                     Absent = half its footprint plus 5 m. 0 = no pad.
pad_falloff   float  width of the slope round the pad. Absent = 0.8 x pad.
collision     bool or "trimesh" / "convex" / "none". Default true (trimesh),
                     built from the bent mesh itself, on physics layer 1. A scene
                     that brings its own CollisionShape3D nodes keeps those: mesh
                     and convex shapes are bent, boxes, spheres, capsules and
                     cylinders are moved onto the curve or rebuilt as bent meshes.
affect_water  bool   false (default) leaves seabed and lakebed alone and fades
                     the pad out at the shore. true lets the pad fill water in.
foundation    bool   on a MeshInstance3D inside the building. A PlaneMesh floor
                     gets walls down into the ground by default; set false to
                     turn that off, or true on any other floor mesh to get them.

A curved building's pad follows the sphere; a flat building's pad is a plane.
"Curvature preview" in the dock switches the bent view off and on. It changes
only what you see while editing. In the game, lights, markers, sprites and rigid
collision shapes inside a curved building are also carried onto the curve; the
editor leaves those where you authored them.

Edit a building's own scene file to change the building; do not edit its
children in place inside earth.tscn while the bent preview is on.

Other things in the scene
-------------------------
Spawn        Marker3D where new players arrive. Move it, then press "Seat
             selection". It faces along its -Z axis.
Earth        radius, relief (metres of height for 9000 m of real elevation) and
             detail (how far fine ground reaches) are in the Inspector and dock.

Trying the map without a server
-------------------------------
Run res://tests/planet/preview.tscn: a free camera over this scene.

Rebuilding the tiles
--------------------
tiles.json and water.json list the baked Earth; the tiles themselves are in
server/assets/blobs and are downloaded by players only when they come near.
Bake again with:

    .venv/bin/python tools/bake/earth_tiles.py

The source atlas is in tools/bake/sources/earth: heightmap.png, surface.png,
colormap.jpg, water_level.png and ATTRIBUTION.txt (4096 x 2048, equirectangular).
Name another folder after the command to bake from a different atlas. The bake
resamples the atlas onto six cube faces, gives each lake a shallow bed and a bank
so its outline is clean, and keeps closed basins below sea level dry. globe.jpg is
the same colour map scaled down for the map screen. See ATTRIBUTION.txt for the
data sources.

Ground textures
---------------
ground/colours.png and ground/bumps.png hold the grass, gravel, rock and beach sand
the ground shows up close: 512 px layers side by side, imported as texture arrays
and stored lossy. These two images are what ships. Their sources are not in this
repository: they are the generated materials in game/materials of the owner's
Planet8_1 project (ATTRIBUTION.txt says what each one is made from). With that
folder at hand, bake them again with:

    .venv/bin/python tools/bake/ground_textures.py <Planet8_1>/game/materials

Keep their .import files: they say how many layers each holds, set the lossy
quality and switch mipmaps on.
