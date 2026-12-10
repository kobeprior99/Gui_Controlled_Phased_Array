import numpy as np
import ezdxf
from shapely.geometry import box, Polygon, LineString
from shapely.ops import unary_union, polygonize
from shapely import affinity, set_precision

PATCH_DXF = "patch2_GHz_4003C.dxf"
c, f0, er, h_sub = 299_792_458.0, 2e9, 3.55, 1.524   # RO4003C, 60 mil

def microstrip(w):                       # Hammerstad, w/h >= 1
    u = w/h_sub
    ee = (er+1)/2 + (er-1)/2/np.sqrt(1 + 12/u)
    z = 120*np.pi/(np.sqrt(ee)*(u + 1.393 + 0.667*np.log(u + 1.444)))
    return z, ee

# 70.7 ohm width by bisection
lo, hi = h_sub, 4.0
for _ in range(60):
    mid = (lo+hi)/2
    lo, hi = (mid, hi) if microstrip(mid)[0] > 50*np.sqrt(2) else (lo, mid)
w70, w50 = mid, 3.35                     # 50 ohm width from the patch DXF
qw = c/f0/np.sqrt(microstrip(w70)[1])/4*1e3

# ---- Patch from DXF ----
lines = [LineString([(e.dxf.start.x, e.dxf.start.y), (e.dxf.end.x, e.dxf.end.y)])
         for e in ezdxf.readfile(PATCH_DXF).modelspace().query("LINE")]
lines = [set_precision(l, 1e-6) for l in lines]
(patch,) = polygonize(unary_union(lines))
x0, ymin, x1, ytop = patch.bounds
ybot = min(y for x, y in patch.exterior.coords if abs(x) > 4)   # radiating edge
W, L, yc = x1-x0, ytop-ybot, (ytop+ybot)/2

# ---- H-tree ----
d = c/f0/2*1e3
h, v = d/2, 8.0
y_up, y_lo = h - L/2, -h - L/2           # fed edge of each row
y_top, y_bot = y_up - v, y_lo - v
y_pin = (y_top + y_bot)/2
M = (52 + 65*np.exp(-1.35*w50/h_sub))/100
a = 2*M*w50                              # miter cut along each outer edge

def rect(x0, y0, x1, y1):
    return box(min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1))

copper = []
for y, s in ((y_top, 1), (y_bot, -1)):
    mid = y_pin + s*qw
    copper += [rect(-w70/2, y_pin, w70/2, mid),
               rect(-w50/2, mid, w50/2, y + s*w70/2)]
for m in (1, -1):
    for y, yb in ((y_top, y_up), (y_bot, y_lo)):
        xo, yo = m*(h + w50/2), y - w50/2
        bend = unary_union([rect(m*qw, yo, xo, y + w50/2),
                            rect(m*(h - w50/2), yo, xo, yb)])
        cut = Polygon([(xo, yo), (xo - m*a, yo), (xo, yo + a)])
        copper += [rect(0, y - w70/2, m*qw, y + w70/2), bend.difference(cut),
                   affinity.translate(patch, m*h, yb + L/2 - yc)]

copper = unary_union([set_precision(g, 1e-6) for g in copper]).simplify(1e-5)
assert copper.geom_type == "Polygon" and not copper.interiors

# ---- DXF ----
doc = ezdxf.new("R2010", units=4)
doc.layers.add("TOP_COPPER")
doc.modelspace().add_lwpolyline(list(copper.exterior.coords)[:-1], close=True,
                                dxfattribs={"layer": "TOP_COPPER"})
doc.saveas("array_4003C.dxf")

# ---- SVG, true scale ----
x0, y0, x1, y1 = copper.buffer(5).bounds
path = "M" + " L".join(f"{x:.3f},{-y:.3f}" for x, y in copper.exterior.coords) + "Z"
open("array_4003C.svg", "w").write(
    f'<svg xmlns="http://www.w3.org/2000/svg" width="{x1-x0:.3f}mm" '
    f'height="{y1-y0:.3f}mm" viewBox="{x0:.3f} {-y1:.3f} {x1-x0:.3f} {y1-y0:.3f}">'
    f'<path fill="#b5651d" d="{path}"/></svg>')

print(f"patch W={W:.2f} L={L:.2f}  50ohm: w={w50} Z={microstrip(w50)[0]:.1f} ee={microstrip(w50)[1]:.3f}")
print(f"70.7ohm: w={w70:.3f} ee={microstrip(w70)[1]:.3f} qw={qw:.2f}")
print(f"spacing={d:.2f} pin=(0,{y_pin:.2f}) miter a={a:.2f}")
print(f"edge gaps: x={d-W:.2f} y={d-L:.2f}; patch ee={microstrip(W)[1]:.3f}")
