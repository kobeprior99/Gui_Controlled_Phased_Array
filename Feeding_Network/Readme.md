# Feeding Network

Scripts and workflows for generating corporate microstrip feeding networks for **linearly polarized (LP)** and **circularly polarized (CP)** patch antenna arrays, and for analyzing full-wave simulation results from **CEMS** `.snp` (Touchstone) files against design targets.

---

## Overview

* **LP Patch Array Feed:** Generates equal-amplitude, in-phase (or specified-phase) corporate feed networks for linear polarization arrays.
* **CP Patch Array Feed (Example: `cp_array_feeding_4003C_v2.py`):** Generates a 1-input, 4-way equal-split corporate feed with 70.7 Ω quarter-wave transformers for a sequentially rotated 2×2 CP array on **Rogers RO4003C** at **2 GHz**.
  * **Target Phases (clockwise, increasing delay):** `TL: 0°`, `TR: -90°`, `BR: -180°`, `BL: -270°`.
  * **Phase Trim (`X0_TRIM`):** Shifts the input T-junction horizontally to compensate for full-wave phase lead observed on `TR` and `BR` relative to `TL` (e.g., `X0_TRIM = -1.8 mm` adds `2 * |X0_TRIM| = 3.6 mm` of path delay, or `14.4°` at 2 GHz).
* **CEMS `.snp` Analysis:** Extracts magnitude (`|S21|` / insertion loss and amplitude balance) and unwrapped/wrapped phase differences relative to design goals from CEMS-formatted Touchstone (`.sNp`) files.

---

## Typical Workflow

### 1. Generate Feed Geometry & Check Ideal Circuit
Reads probe/coax hole locations (`CIRCLE` entities on layer `VISIBLE`) and board bounds (`LINE` entities on layer `VISIBLE`) from the array DXF, builds mitered microstrip geometry with `shapely` and `ezdxf`, validates circuit performance in `scikit-rf`, and exports layout and preview files:

* `<out_stem>.dxf` — Feed copper (`FEED_COPPER`), probe holes (`HOLES`), board outline (`BOARD_OUTLINE`), and input port (`INPUT_PORT`) in array coordinates.
* `<out_stem>_solid.dxf` & `<out_stem>_vertices.txt` — Clean solid polygon copper and vertex list (mm, array center at `(0, 0)`) for FDTD / EM meshing.
* `<out_stem>.png` — Top-view layout preview with port phase labels.

### 2. Analyze CEMS `.snp` Simulation Results
After running full-wave EM simulations and exporting CEMS-format `.snp` files:

1. Parse frequency, port definitions, and complex S-parameters from the `.snp` file.
2. Compute **magnitude metrics** at the operating band/frequency:
   * Per-port transmission magnitude (`|S_i1|` in dB).
   * Amplitude imbalance / deviation from ideal equal split or target port weights.
   * Input return loss (`|S11|` in dB).
3. Compute **phase metrics** relative to the reference port and design goal:
   * Relative phase (`∠S_i1 - ∠S_ref1`, wrapped to `[-180°, 180°]` or `(-180°, 180°]` as needed).
   * Phase error (`Δφ_err = φ_meas_rel - φ_target_rel`) across frequency to guide `X0_TRIM` or line-length adjustments.

---

## Key Design Parameters (CP 2×2 Example)

| Parameter | Description | Example Value |
| :--- | :--- | :--- |
| `F0` | Design center frequency | `2 GHz` |
| `W50`, `W70` | 50 Ω and 70.7 Ω microstrip widths | `3.35 mm`, `1.80 mm` |
| `Q50`, `Q70` | Quarter-wave (90°) line lengths | `22.40 mm`, `22.98 mm` |
| `H_SUB` | Substrate thickness (used for miter calculation) | `1.524 mm` |
| `XBAR`, `XJOG` | Vertical pair-bar `|x|` and jog `x` coordinate | `42.0 mm`, `25.0 mm` |
| `X0_TRIM` | Input-T horizontal trim offset | `-1.8 mm` |

---

## Dependencies

* `numpy`
* `ezdxf`
* `shapely`
* `matplotlib`
* `scikit-rf` (`skrf`)
