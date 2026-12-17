"""Standard frame (thickness 1.0). Only its leg unit is built so far: the pelvis under every frame that has no
leg unit of its own (Standard, Valkyrion, Pre-Cog). Build it with build_leg_unit("standard", out_dir)."""
from .pelvis import pelvis_unit

# The cockpit tub's footwell is the lowest point of the body above it (4.217 m).
PELVIS_TOP = 4.20

RECIPE = {"id": "standard", "thickness": 1.0, "leg_unit": pelvis_unit(1.0, PELVIS_TOP)}
