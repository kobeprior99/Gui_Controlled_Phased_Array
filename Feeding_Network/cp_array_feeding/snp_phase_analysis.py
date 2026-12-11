#!/usr/bin/env python3
"""Relative phase between the output ports of a 5-port Touchstone (.snp/.s5p) file.

Port 1 = input, 2 = top left (TL), 3 = top right (TR), 4 = bottom right (BR),
5 = bottom left (BL).  Target (clockwise, LHCP sequential rotation):
TL 0, TR -90, BR -180, BL -270 degrees.

Usage:
    python snp_phase_analysis.py simulation_results.snp
    python snp_phase_analysis.py simulation_results.snp --f0 2e9 --band 5 --show
Needs only numpy and matplotlib.
"""
import argparse, os, re
import numpy as np
import matplotlib
import matplotlib.pyplot as plt

NAMES = {2: "TL", 3: "TR", 4: "BR", 5: "BL"}
TARGET = {2: 0.0, 3: -90.0, 4: -180.0, 5: -270.0}      # degrees
UNIT = {"HZ": 1.0, "KHZ": 1e3, "MHZ": 1e6, "GHZ": 1e9}


def read_touchstone(path, nports=None):
    """Return freq (Hz) and S with shape (nf, N, N), index S[f, row, col]."""
    unit, fmt, z0, nums = 1e9, "MA", 50.0, []
    with open(path) as f:
        for line in f:
            line = line.split("!")[0].strip()
            if not line:
                continue
            if line.startswith("#"):
                t = line[1:].upper().split()
                unit = UNIT[t[0]] if t and t[0] in UNIT else unit
                fmt = next((x for x in t if x in ("RI", "MA", "DB")), fmt)
                if "R" in t:
                    z0 = float(t[t.index("R") + 1])
                continue
            nums += [float(x) for x in re.split(r"\s+", line)]
    nums = np.array(nums)
    if nports is None:
        m = re.search(r"\.s(\d+)p$", path.lower())
        cands = [int(m.group(1))] if m else range(1, 33)
        for n in cands:
            k = 1 + 2*n*n
            if len(nums) % k == 0:
                f = nums[::k]
                if len(f) > 1 and np.all(np.diff(f) > 0):
                    nports = n
                    break
    if nports is None:
        raise SystemExit("could not work out the port count; pass --ports N")
    k = 1 + 2*nports*nports
    d = nums.reshape(-1, k)
    freq, a, b = d[:, 0]*unit, d[:, 1::2], d[:, 2::2]
    if fmt == "RI":
        s = a + 1j*b
    elif fmt == "MA":
        s = a*np.exp(1j*np.deg2rad(b))
    else:
        s = 10**(a/20)*np.exp(1j*np.deg2rad(b))
    s = s.reshape(-1, nports, nports)                  # row-major (N >= 3)
    if nports == 2:                                    # Touchstone quirk: S11 S21 S12 S22
        s = s.transpose(0, 2, 1)
    return freq, s, z0


def wrap_neg(deg):
    """Wrap to (-360, 0] so results compare directly with 0, -90, -180, -270."""
    r = -((-np.asarray(deg)) % 360.0)
    return np.where(r < -360.0 + 1e-6, 0.0, r)      # +1e-14 noise must not wrap to -360


def err_wrap(deg):
    return (np.asarray(deg) + 180.0) % 360.0 - 180.0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("snp")
    ap.add_argument("--f0", type=float, default=2e9, help="center frequency in Hz (default 2e9)")
    ap.add_argument("--band", type=float, default=5.0, help="+/- percent band around f0 (default 5)")
    ap.add_argument("--ports", type=int, default=None, help="number of ports (auto-detected)")
    ap.add_argument("--out", default=None, help="PNG name (default: next to the .snp file)")
    ap.add_argument("--show", action="store_true", help="open the plot window")
    args = ap.parse_args()
    if not args.show:
        matplotlib.use("Agg")

    freq, S, z0 = read_touchstone(args.snp, args.ports)
    assert S.shape[1] == 5, f"expected 5 ports, file has {S.shape[1]}"
    print(f"{os.path.basename(args.snp)}: {len(freq)} points, "
          f"{freq[0]/1e9:.3f}-{freq[-1]/1e9:.3f} GHz, Z0 = {z0:g} ohm")

    # phase of S(k,1) relative to the top-left port (port 2)
    ref = S[:, 1, 0]
    rel = {k: wrap_neg(np.degrees(np.angle(S[:, k-1, 0]/ref))) for k in NAMES}
    err = {k: err_wrap(rel[k] - TARGET[k]) for k in NAMES}

    i0 = np.argmin(abs(freq - args.f0))
    lo, hi = args.f0*(1 - args.band/100), args.f0*(1 + args.band/100)
    inb = (freq >= lo) & (freq <= hi)
    print(f"\nPhase relative to port 2 (TL) at {freq[i0]/1e9:.4f} GHz")
    print(f"{'port':<10}{'phase':>10}{'target':>10}{'error':>10}")
    for k in NAMES:
        print(f"{k} ({NAMES[k]})".ljust(10) + f"{rel[k][i0]:10.1f}{TARGET[k]:10.1f}{err[k][i0]:10.1f}")

    ph = {k: np.degrees(np.angle(S[i0, k-1, 0])) for k in NAMES}
    print("\nPhase difference matrix at f0 (column port minus row port, deg, wrapped to +/-180)")
    print("        " + "".join(f"{NAMES[c]:>8}" for c in NAMES))
    for r in NAMES:
        print(f"{NAMES[r]:<8}" + "".join(f"{err_wrap(ph[c]-ph[r]):8.1f}" for c in NAMES))
    print("Ideal clockwise steps: TL->TR, TR->BR, BR->BL, BL->TL are each -90.")
    steps = [(2, 3), (3, 4), (4, 5), (5, 2)]
    print("Actual steps at f0: " + ", ".join(
        f"{NAMES[a]}->{NAMES[b]} {err_wrap(ph[b]-ph[a]):.1f}" for a, b in steps))

    if inb.any():
        print(f"\nPhase error over {lo/1e9:.3f}-{hi/1e9:.3f} GHz (+/-{args.band:g}%)")
        for k in NAMES:
            e = err[k][inb]
            print(f"  {NAMES[k]}: worst {e[np.argmax(abs(e))]:+.1f} deg, rms {np.sqrt(np.mean(e**2)):.1f} deg")
        allerr = np.vstack([err[k][inb] for k in NAMES])
        print(f"  all ports: worst |error| {abs(allerr).max():.1f} deg")

    fg = freq/1e9
    fig, ax = plt.subplots(1, 2, figsize=(13, 5))
    for k in NAMES:
        ax[0].plot(fg, rel[k], label=f"port {k} ({NAMES[k]})")
        ax[0].axhline(TARGET[k], color="0.8", ls="--", lw=.8)
        ax[1].plot(fg, err[k], label=NAMES[k])
    for a in ax:
        a.axvline(args.f0/1e9, color="k", lw=.6)
        a.axvspan(lo/1e9, hi/1e9, color="0.93", zorder=0)
        a.set_xlabel("Frequency (GHz)"); a.grid(alpha=.3); a.legend()
    ax[0].set_ylabel("Phase relative to port 2 (deg)"); ax[0].set_title("Relative phase (dashed = target)")
    ax[0].set_yticks([-360, -270, -180, -90, 0])
    ax[1].set_ylabel("Error vs target (deg)"); ax[1].set_title("Phase error")
    fig.tight_layout()
    out = args.out or os.path.splitext(args.snp)[0] + "_phase.png"
    fig.savefig(out, dpi=150)
    print(f"\nsaved {out}")
    if args.show:
        plt.show()


if __name__ == "__main__":
    main()
