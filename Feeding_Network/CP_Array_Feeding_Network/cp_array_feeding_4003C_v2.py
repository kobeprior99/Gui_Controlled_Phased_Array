"""Corporate feed for a 2x2 sequentially rotated CP array (RO4003C, 2 GHz) -- v2, trimmed.

v2 changes the input-T position by X0_TRIM (see below) to correct the phase error seen in
the full-wave S-parameters (TR +13 deg, BR +16 deg early vs. TL at 2 GHz).  The original
untrimmed design is cp_array_feeding_4003C.py.

Reads the four coax/probe locations (CIRCLEs on layer VISIBLE) from the array
DXF, builds a one-input equal-split feed with 70.7 ohm quarter-wave
transformers, checks it with scikit-rf, and writes DXF + PNG in the same
coordinates as the array DXF (top view).

Required phases:  TL 0, TR -90, BR -180, BL -270 (clockwise, increasing delay).
"""
import argparse, os
import numpy as np
import ezdxf
from shapely.geometry import Polygon, Point, box
from shapely.ops import unary_union
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import skrf as rf
from skrf.circuit import Circuit
from skrf.media import DefinedGammaZ0

# ---------------- design inputs (mm) ----------------
C0, F0 = 299_792_458.0, 2e9
W50, W70 = 3.35, 1.8          # line widths from ADS
Q50, Q70 = 22.4, 22.98        # 90 deg length of the 50 / 70.7 ohm lines
H_SUB = 1.524                 # ASSUMED feed-substrate height, used only for miter size
XBAR = 42.0                   # |x| of the two vertical pair bars
XJOG = 25.0                   # x where the long arm steps up
# Input-T trim (mm).  Negative = move the input T (and trunk) left: the right arm gets
# |X0_TRIM| longer and the left arm |X0_TRIM| shorter, so TR and BR gain 2*|X0_TRIM| mm of delay
# relative to TL and BL.  -1.8 mm = 3.6 mm = 14.4 deg at 2 GHz, the mean TR/BR error measured
# in the simulation.  Set to 0 to get the untrimmed ideal design back.
X0_TRIM = -1.8
OUT_STEM = "cp_array_feeding_4003C_v2"
PAD_R = W50/2                 # round line end over each coax hole
CORNERS = ("TL", "TR", "BR", "BL")
TARGET = dict(TL=0, TR=-90, BR=-180, BL=-270)


def read_array(path):
    msp = ezdxf.readfile(path).modelspace()
    holes = [(e.dxf.center.x, e.dxf.center.y, e.dxf.radius)
             for e in msp.query('CIRCLE[layer=="VISIBLE"]')]
    assert len(holes) == 4, f"expected 4 feed circles, found {len(holes)}"
    lines = [e for e in msp.query('LINE[layer=="VISIBLE"]')
             if np.hypot(e.dxf.end.x-e.dxf.start.x, e.dxf.end.y-e.dxf.start.y) > 100]
    xs = [v for e in lines for v in (e.dxf.start.x, e.dxf.end.x)]
    ys = [v for e in lines for v in (e.dxf.start.y, e.dxf.end.y)]
    board = (min(xs), min(ys), max(xs), max(ys))
    pts = np.array([(x, y) for x, y, _ in holes])
    ctr = pts.mean(axis=0)
    rel = {}
    for (x, y), (_, _, r) in zip(pts - ctr, holes):
        rel[("T" if y > 0 else "B") + ("R" if x > 0 else "L")] = np.array([x, y])
    assert set(rel) == set(CORNERS)
    for k, k2 in zip(CORNERS, CORNERS[1:] + CORNERS[:1]):      # 90 deg symmetry
        rot = np.array([rel[k][1], -rel[k][0]])
        assert np.allclose(rot, rel[k2], atol=1e-3), "probes are not 4-fold symmetric"
    return rel, ctr, holes[0][2], board, msp


def arm_geometry(pts, q70, pad=False, h=H_SUB):
    """Mitered microstrip run: 70.7 ohm for the first q70, then 50 ohm."""
    pts = [np.array(p, float) for p in pts]
    lens = [np.linalg.norm(b-a) for a, b in zip(pts, pts[1:])]
    cum = np.concatenate([[0], np.cumsum(lens)])
    width = lambda s: W70 if s < q70 - 1e-9 else W50
    parts, tris = [], []
    for i, L in enumerate(lens):
        u = (pts[i+1]-pts[i])/L
        n = np.array([-u[1], u[0]])
        cuts = [0.0, L]
        if cum[i] < q70 < cum[i]+L:
            cuts.insert(1, q70-cum[i])
        for c0, c1 in zip(cuts, cuts[1:]):
            w = width(cum[i]+(c0+c1)/2)
            p0, p1 = pts[i]+u*c0, pts[i]+u*c1
            parts.append(Polygon([p0+n*w/2, p1+n*w/2, p1-n*w/2, p0-n*w/2]))
    for i in range(1, len(pts)-1):
        v, w = pts[i], width(cum[i])
        assert abs(cum[i]-q70) > W50/2 + 0.5 or q70 == 0, "bend too close to width step"
        d1, d2 = (v-pts[i-1])/lens[i-1], (pts[i+1]-v)/lens[i]
        parts.append(box(v[0]-w/2, v[1]-w/2, v[0]+w/2, v[1]+w/2))
        M = 0.52 + 0.65*np.exp(-1.35*w/h)       # Douville-James, M = x/d
        a = 2*(1-M)*w                           # leg of the cut triangle
        outer = v + (w/2)*(d1-d2)
        tris.append(Polygon([outer, outer-d1*a, outer+d2*a]))
    g = unary_union(parts)
    if tris:
        g = g.difference(unary_union(tris))
    return g.union(Point(pts[-1]).buffer(PAD_R, 16)) if pad else g


def build_routes(rel, board_ymin_rel):
    a, b = abs(rel["TL"][0]), rel["TL"][1]
    assert a < XBAR < b
    yL = XBAR - a - Q50/2          # pair-junction height that gives 90 deg steps
    yR = -yL
    x0 = yR - Q50 + X0_TRIM        # input T position (ideal position + trim)
    JL, JR, J0 = (-XBAR, yL), (XBAR, yR), (x0, yL)
    r = dict(
        trunk=[(x0, board_ymin_rel), J0],
        A_L=[J0, JL],
        A_R=[J0, (XJOG, yL), (XJOG, yR), JR],
        TL=[JL, (-XBAR, b), (-a, b)],
        BL=[JL, (-XBAR, -a), (-b, -a)],
        TR=[JR, (XBAR, a), (b, a)],
        BR=[JR, (XBAR, -b), (a, -b)],
    )
    for k in CORNERS:
        assert np.allclose(r[k][-1], rel[k]), k
    return r


def plen(p):
    return sum(np.hypot(*(np.array(q)-np.array(p0))) for p0, q in zip(p, p[1:]))


def check_circuit(r):
    freq = rf.Frequency(1.8, 2.2, 401, unit="GHz")
    def med(q, z):
        ee = (C0/F0/(4*q*1e-3))**2
        g = 1j*2*np.pi*freq.f*np.sqrt(ee)/C0
        return DefinedGammaZ0(freq, z0_port=50, z0=z, gamma=g)
    m50, m70 = med(Q50, 50), med(Q70, 50*np.sqrt(2))
    def arm(name, p):
        n = m70.line(Q70*1e-3, unit="m") ** m50.line((plen(p)-Q70)*1e-3, unit="m")
        n.name = name
        return n
    trunk = m50.line(plen(r["trunk"])*1e-3, unit="m"); trunk.name = "trunk"
    A = {k: arm(k, r[k]) for k in ("A_L", "A_R", *CORNERS)}
    pin = Circuit.Port(freq, "pin", z0=50)
    outs = {k: Circuit.Port(freq, "o"+k, z0=50) for k in CORNERS}
    conn = [[(pin, 0), (trunk, 0)],
            [(trunk, 1), (A["A_L"], 0), (A["A_R"], 0)],
            [(A["A_L"], 1), (A["TL"], 0), (A["BL"], 0)],
            [(A["A_R"], 1), (A["TR"], 0), (A["BR"], 0)]]
    conn += [[(A[k], 1), (outs[k], 0)] for k in CORNERS]
    circ = Circuit(conn)
    net = circ.network
    names = [str(n) for n in (net.port_names or [])]
    order = {k: names.index("o"+k) for k in CORNERS} if names else \
            dict(zip(("pin",)+CORNERS, range(5)))
    ipin = names.index("pin") if names else 0
    print("port order:", names or "(unnamed, assumed creation order)")
    print(f"{'GHz':>5} " + " ".join(f"{k:>14}" for k in CORNERS) + "   S11 dB")
    for f in (1.9e9, 2.0e9, 2.1e9):
        i = np.argmin(abs(freq.f-f))
        s = {k: net.s[i, order[k], ipin] for k in CORNERS}
        cells = []
        for k in CORNERS:
            ph = np.degrees(np.angle(s[k]/s["TL"]))
            err = (ph - TARGET[k] + 180) % 360 - 180
            cells.append(f"{20*np.log10(abs(s[k])):6.2f}dB {err:+5.1f}")
        print(f"{f/1e9:5.2f} " + " ".join(f"{c:>14}" for c in cells),
              f"  {20*np.log10(abs(net.s[i, ipin, ipin])+1e-12):.1f}")
    print("(each cell: |S21| and phase error vs target, deg)")
    if X0_TRIM:
        print(f"note: this ideal model has no junction/bend effects, so TR/BR read about "
              f"{-2*X0_TRIM/Q50*90:.1f} deg late by design; the trim cancels the early phase "
              f"seen in the full-wave simulation.")


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser()
    ap.add_argument("array_dxf", nargs="?",
                    default="/mnt/user-data/uploads/2x2_cp_array.dxf")
    ap.add_argument("--out", default=here)
    args = ap.parse_args()

    rel, ctr, hole_r, board, msp = read_array(args.array_dxf)
    r = build_routes(rel, board[1]-ctr[1])
    geo = {k: arm_geometry(p, 0 if k == "trunk" else Q70, pad=k in CORNERS) for k, p in r.items()}
    copper = unary_union(list(geo.values()))
    assert copper.geom_type == "Polygon" and not copper.interiors, "feed not one clean piece"
    bbox = box(board[0]-ctr[0], board[1]-ctr[1], board[2]-ctr[0], board[3]-ctr[1])
    assert bbox.buffer(1e-6).contains(copper), "copper leaves the board"

    # electrical lengths from the pin, relative to TL
    lt = plen(r["trunk"])
    L = {"TL": plen(r["A_L"])+plen(r["TL"]), "BL": plen(r["A_L"])+plen(r["BL"]),
         "TR": plen(r["A_R"])+plen(r["TR"]), "BR": plen(r["A_R"])+plen(r["BR"])}
    print("path length minus TL (mm):", {k: round(L[k]-L["TL"], 2) for k in CORNERS})
    trim = -2*X0_TRIM                       # extra delay on TR and BR vs TL/BL (mm)
    print(f"quarter wave = {Q50} mm; ideal offsets +{Q50}/+{2*Q50}/-{Q50}, "
          f"plus {trim:.2f} mm deliberately added to TR and BR")
    for k, v in L.items():
        d = (v - L["TL"]) - TARGET[k]/-90*Q50 - (trim if k in ("TR", "BR") else 0.0)
        assert abs((d+2*Q50) % (4*Q50) - 2*Q50) < 1e-6, k

    # spacing between branches that are not electrically adjacent
    nodes = dict(trunk={"0"}, A_L={"0", "L"}, A_R={"0", "R"},
                 TL={"L"}, BL={"L"}, TR={"R"}, BR={"R"})
    names = list(r)
    gaps = [(geo[x].distance(geo[y]), x, y) for i, x in enumerate(names)
            for y in names[i+1:] if not nodes[x] & nodes[y]]
    g = min(gaps)
    print(f"closest unrelated traces: {g[0]:.2f} mm ({g[1]} / {g[2]})")
    print(f"input port: x = {ctr[0]+r['trunk'][0][0]:.3f}, y = {board[1]:.3f} (bottom edge)")
    check_circuit(r)

    # ---------------- DXF (same coordinates as the array DXF) ----------------
    off = lambda xy: (xy[0]+ctr[0], xy[1]+ctr[1])
    doc = ezdxf.new("R2010", units=4)
    for name in ("FEED_COPPER", "HOLES", "BOARD_OUTLINE", "INPUT_PORT"):
        doc.layers.add(name)
    m = doc.modelspace()
    m.add_lwpolyline([off(p) for p in list(copper.exterior.coords)[:-1]],
                     close=True, dxfattribs={"layer": "FEED_COPPER"})
    for k in CORNERS:
        m.add_circle(off(rel[k]), hole_r, dxfattribs={"layer": "HOLES"})
    x0b, y0b, x1b, y1b = board
    m.add_lwpolyline([(x0b, y0b), (x1b, y0b), (x1b, y1b), (x0b, y1b)], close=True,
                     dxfattribs={"layer": "BOARD_OUTLINE"})
    px = ctr[0] + r["trunk"][0][0]
    m.add_line((px-W50/2, y0b), (px+W50/2, y0b), dxfattribs={"layer": "INPUT_PORT"})
    doc.saveas(os.path.join(args.out, OUT_STEM + ".dxf"))

    # ---------------- solid copper for FDTD (no pads/holes, flat line ends) ----------------
    solid = unary_union([arm_geometry(p, 0 if k == "trunk" else Q70) for k, p in r.items()])
    solid = Polygon(solid.exterior).simplify(1e-6)       # drop collinear points
    solid = solid if solid.exterior.is_ccw else Polygon(list(solid.exterior.coords)[::-1])
    v = list(solid.exterior.coords)[:-1]
    sdoc = ezdxf.new("R2010", units=4)
    sdoc.layers.add("FEED_COPPER")
    sdoc.modelspace().add_lwpolyline([off(p) for p in v], close=True,
                                     dxfattribs={"layer": "FEED_COPPER"})
    sdoc.saveas(os.path.join(args.out, OUT_STEM + "_solid.dxf"))
    with open(os.path.join(args.out, OUT_STEM + "_vertices.txt"), "w") as f:
        f.write(f"1\n{len(v)}\n")
        for x, y in v:                                    # mm, array center = (0, 0)
            f.write(f"{x:.6e} {y:.6e} \n")
    print(f"solid polygon: {len(v)} vertices, area {solid.area:.1f} mm^2")

    # ---------------- preview ----------------
    fig, ax = plt.subplots(figsize=(9, 9))
    for e in msp.query('LINE[layer=="VISIBLE"]'):
        ax.plot([e.dxf.start.x-ctr[0], e.dxf.end.x-ctr[0]],
                [e.dxf.start.y-ctr[1], e.dxf.end.y-ctr[1]], color="0.7", lw=.8)
    ax.fill(*copper.exterior.xy, color="saddlebrown")
    for k in CORNERS:
        ax.add_patch(plt.Circle(rel[k], hole_r, color="white", zorder=5))
        dx = -1 if k[1] == "L" else 1
        ax.annotate(f"{k} {TARGET[k]} deg", rel[k], (rel[k][0]+dx*14, rel[k][1]+(7 if k[0] == "T" else -7)),
                    ha="center", fontsize=9, arrowprops=dict(arrowstyle="-", color="0.4"))
    ax.annotate("INPUT (edge)", (r["trunk"][0][0], bbox.bounds[1]),
                (r["trunk"][0][0]+14, bbox.bounds[1]+10), fontsize=9,
                arrowprops=dict(arrowstyle="->"))
    ax.set_aspect("equal"); ax.set_xlabel("mm (array center = 0)")
    fig.savefig(os.path.join(args.out, OUT_STEM + ".png"), dpi=170, bbox_inches="tight")


if __name__ == "__main__":
    main()
