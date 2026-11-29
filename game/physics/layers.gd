class_name PhysicsLayers
extends RefCounted
## Single source of truth for physics layer bits (names live in project.godot, see docs/ARCHITECTURE.md).
## Layer N is bit (1 << (N-1)); these are the bit VALUES to assign to collision_layer / collision_mask.

const WORLD_STATIC := 1      ## layer 1: terrain, buildings, roads, curbs
const WORLD_DYNAMIC := 2     ## layer 2: RigidBody3D props
const PLAYER := 4            ## layer 3: drone, walker
const VEHICLE := 8           ## layer 4: cars
const NPC := 16              ## layer 5
const TRIGGER := 32          ## layer 6: Area3D checkpoints
const PROJECTILE := 64       ## layer 7
const SIGNAL_ONLY := 128     ## layer 8: blocks VTX signal rays only

const DRONE_MASK := WORLD_STATIC | WORLD_DYNAMIC | VEHICLE
const WALKER_MASK := WORLD_STATIC | WORLD_DYNAMIC | VEHICLE | NPC
const CAR_MASK := WORLD_STATIC | WORLD_DYNAMIC | PLAYER | VEHICLE | NPC
const PROP_MASK := WORLD_STATIC | WORLD_DYNAMIC | PLAYER | VEHICLE | NPC
const SIGNAL_MASK := WORLD_STATIC | SIGNAL_ONLY
## What a "ground below me" ray should hit.
const GROUND_MASK := WORLD_STATIC | WORLD_DYNAMIC
