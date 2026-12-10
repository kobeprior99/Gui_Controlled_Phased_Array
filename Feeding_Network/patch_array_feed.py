import numpy as np
import skrf as rf
from skrf.circuit import Circuit
from skrf.media import DefinedGammaZ0
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Circle

c, f0, Z0 = 299_792_458.0, 2e9, 50
eps_eff = 3.3                      # ASSUMED: FR-4, er=4.4, h=1.6 mm
d = c/f0/2*1e3                     # 74.9 mm spacing, both directions
lam_g = c/f0/np.sqrt(eps_eff)*1e3
qw = lam_g/4
S, w50, w70 = 35.4, 3.1, 1.6       # square patch side, line widths (mm)
inset, gap = 13.0, 1.0             # first-pass inset feed
y_pin = -50.0                      # pin position; any value from 0 to -70

h, v = d/2, 8.0                    # half spacing; bar drop below each row
y_up, y_lo = h - S/2, -h - S/2     # bottom (fed) edge of each row
y_top, y_bot = y_up - v, y_lo - v  # horizontal combiner bars
y_pin = (y_top + y_bot)/2          # midpoint keeps both rows in phase

branch = h + v                     # row junction to patch edge
stem = (y_top - y_bot)/2           # pin to row junction
assert min(branch, stem) >= qw

# ---- Circuit model ----
freq = rf.Frequency(1.5, 2.5, 501, unit="GHz")
gamma = 1j*2*np.pi*freq.f*np.sqrt(eps_eff)/c
line50 = DefinedGammaZ0(freq, z0_port=Z0, z0=Z0, gamma=gamma)
line70 = DefinedGammaZ0(freq, z0_port=Z0, z0=Z0*np.sqrt(2), gamma=gamma)

def load(name, R=50, Q=30):        # placeholder patch: replace with .s1p
    x = freq.f/f0
    Z = R/(1 + 1j*Q*(x - 1/x))
    s = ((Z-Z0)/(Z+Z0)).reshape(-1, 1, 1)
    return rf.Network(frequency=freq, s=s, z0=Z0, name=name)

def arm(name, total):
    net = line70.line(qw/1e3, unit="m") ** line50.line((total-qw)/1e3, unit="m")
    net.name = name
    return net

def split(name, load_a, load_b, total):
    p = Circuit.Port(freq, name+"_in", z0=Z0)
    a, b = arm(name+"_a", total), arm(name+"_b", total)
    net = Circuit([[(p, 0), (a, 0), (b, 0)],
                   [(a, 1), (load_a, 0)],
                   [(b, 1), (load_b, 0)]]).network
    net.name = name
    return net

top = split("top", load("p1"), load("p2"), branch)
bot = split("bot", load("p3"), load("p4"), branch)
array = split("array", top, bot, stem)
i0 = np.argmin(abs(freq.f - f0))
print(f"S11 at 2 GHz: {array.s_db[i0,0,0]:.1f} dB")
print(f"stem {stem:.1f} mm, branch {branch:.1f} mm, pin y {y_pin:.1f} mm")

# ---- Layout drawing ----
fig, ax = plt.subplots(figsize=(8, 9))

def box(x, y, w, ht, color, z=2):
    ax.add_patch(Rectangle((x, y), w, ht, color=color, lw=0, zorder=z))

def run(p0, p1):                   # 70.7 ohm for first qw, then 50 ohm
    p0, p1 = np.array(p0, float), np.array(p1, float)
    mid = p0 + (p1-p0)*min(qw/np.linalg.norm(p1-p0), 1)
    for a, b, w, col in ((p0, mid, w70, "firebrick"), (mid, p1, w50, "peru")):
        x0, x1 = sorted([a[0], b[0]])
        y0, y1 = sorted([a[1], b[1]])
        box(x0-w/2, y0-w/2, x1-x0+w, y1-y0+w, col)

for y in (y_top, y_bot):
    run((0, y_pin), (0, y))                    # central stem
for m in (1, -1):
    for y, yb in ((y_top, y_up), (y_bot, y_lo)):
        run((0, y), (m*h, y))                  # horizontal bar
        box(m*h-w50/2, y-w50/2, w50, yb-y+w50/2, "peru")
        box(m*h-S/2, yb, S, S, "goldenrod", 3)
        box(m*h-w50/2-gap, yb, w50+2*gap, inset, "white", 4)
        box(m*h-w50/2, yb-0.5, w50, inset+0.5, "peru", 5)

ax.add_patch(Circle((0, y_pin), 2.2, color="black", zorder=6))
ax.text(4, y_pin, "pin\n(50 Ω coax)", va="center", fontsize=8)
top = h + S/2
ax.annotate("", (-h, top+7), (h, top+7), arrowprops=dict(arrowstyle="<->"))
ax.text(0, top+10, f"{d:.1f} mm", ha="center")
ax.annotate("", (h+S/2+7, -h), (h+S/2+7, h), arrowprops=dict(arrowstyle="<->"))
ax.text(h+S/2+10, 0, f"{d:.1f} mm", rotation=90, va="center")
ax.set_xlim(-72, 75)
ax.set_ylim(y_bot-10, top+18)
ax.set_aspect("equal")
ax.set_xlabel("mm"); ax.set_ylabel("mm")
fig.savefig("layout_2x2.png", dpi=180, bbox_inches="tight")
