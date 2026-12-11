#!/usr/bin/env python3
"""Power split (magnitude) between the output ports of a 5-port Touchstone (.snp/.s5p) file.

Port 1 = input, 2 = top left (TL), 3 = top right (TR), 4 = bottom right (BR),
5 = bottom left (BL).  An ideal equal 4-way split puts -6.02 dB in each output.

Usage:
    python snp_magnitude_analysis.py simulation_results.snp
    python snp_magnitude_analysis.py simulation_results.snp --f0 2e9 --band 5 --show
Needs only numpy and matplotlib.
"""
import argparse, os, re
import numpy as np
import matplotlib
import matplotlib.pyplot as plt

NAMES = {2: "TL", 3: "TR", 4: "BR", 5: "BL"}
IDEAL_DB = -10*np.log10(4)               # -6.02 dB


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


def db(x):
    return 20*np.log10(np.maximum(abs(x), 1e-12))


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

    mag = {k: db(S[:, k-1, 0]) for k in NAMES}                       # |S(k,1)| in dB
    pw = {k: abs(S[:, k-1, 0])**2 for k in NAMES}                    # power ratios
    s11 = db(S[:, 0, 0])
    p_out = sum(pw.values())
    p_in = 1 - abs(S[:, 0, 0])**2                                    # power accepted at port 1
    spread = np.max([mag[k] for k in NAMES], axis=0) - np.min([mag[k] for k in NAMES], axis=0)

    i0 = np.argmin(abs(freq - args.f0))
    lo, hi = args.f0*(1 - args.band/100), args.f0*(1 + args.band/100)
    inb = (freq >= lo) & (freq <= hi)
    mean_db = np.mean([mag[k][i0] for k in NAMES])
    print(f"\nAt {freq[i0]/1e9:.4f} GHz   (ideal each output = {IDEAL_DB:.2f} dB)")
    print(f"{'port':<10}{'|S|(dB)':>9}{'vs ideal':>10}{'vs mean':>9}{'% of Pin':>10}")
    for k in NAMES:
        share = 100*pw[k][i0]/max(p_in[i0], 1e-12)
        print(f"{k} ({NAMES[k]})".ljust(10) + f"{mag[k][i0]:9.2f}{mag[k][i0]-IDEAL_DB:10.2f}"
              f"{mag[k][i0]-mean_db:9.2f}{share:10.1f}")
    print(f"S11 = {s11[i0]:.1f} dB")
    print(f"max imbalance between outputs: {spread[i0]:.2f} dB")
    print(f"power delivered to the 4 outputs: {100*p_out[i0]:.1f}% of incident, "
          f"{100*p_out[i0]/max(p_in[i0],1e-12):.1f}% of accepted")
    print(f"loss (accepted but not delivered): {100*(p_in[i0]-p_out[i0]):.1f}% of incident "
          f"({-10*np.log10(max(p_out[i0]/max(p_in[i0],1e-12),1e-12)):.2f} dB)")

    print(f"\nPairwise magnitude difference at f0 (column minus row, dB)")
    print("        " + "".join(f"{NAMES[c]:>8}" for c in NAMES))
    for r in NAMES:
        print(f"{NAMES[r]:<8}" + "".join(f"{mag[c][i0]-mag[r][i0]:8.2f}" for c in NAMES))

    if inb.any():
        print(f"\nOver {lo/1e9:.3f}-{hi/1e9:.3f} GHz (+/-{args.band:g}%)")
        for k in NAMES:
            m = mag[k][inb]
            print(f"  {NAMES[k]}: {m.min():.2f} to {m.max():.2f} dB")
        print(f"  worst imbalance {spread[inb].max():.2f} dB, worst S11 {s11[inb].max():.1f} dB, "
              f"min delivered/accepted {100*np.min(p_out[inb]/np.maximum(p_in[inb],1e-12)):.1f}%")

    fg = freq/1e9
    fig, ax = plt.subplots(1, 3, figsize=(17, 4.8))
    for k in NAMES:
        ax[0].plot(fg, mag[k], label=f"port {k} ({NAMES[k]})")
    ax[0].axhline(IDEAL_DB, color="k", ls="--", lw=.8, label="ideal -6.02 dB")
    ax[0].set_ylabel("|S(k,1)| (dB)"); ax[0].set_title("Transmission to each output")
    ax[1].plot(fg, spread, color="C3")
    ax[1].set_ylabel("max - min across outputs (dB)"); ax[1].set_title("Amplitude imbalance")
    ax[2].plot(fg, s11, color="C4", label="S11")
    ax[2].plot(fg, 10*np.log10(np.maximum(p_out, 1e-12)), color="C2", label="total to outputs")
    ax[2].set_ylabel("dB"); ax[2].set_title("Match and total transmitted power")
    for a in ax:
        a.axvline(args.f0/1e9, color="k", lw=.6)
        a.axvspan(lo/1e9, hi/1e9, color="0.93", zorder=0)
        a.set_xlabel("Frequency (GHz)"); a.grid(alpha=.3)
    ax[0].legend(); ax[2].legend()
    fig.tight_layout()
    out = args.out or os.path.splitext(args.snp)[0] + "_magnitude.png"
    fig.savefig(out, dpi=150)
    print(f"\nsaved {out}")
    if args.show:
        plt.show()


if __name__ == "__main__":
    main()
