# Phased Array PCB

This folder contains the hardware files for the board:

- **Altium PCB project**: the editable design source
- **Gerber files**: fabrication outputs for the PCB manufacturer
- **Bill of materials (BOM)**: the parts needed for assembly

## Opening the design

1. Install Altium Designer (a license is required).
2. Go to **File → Open Project** and select the `.PrjPcb` file.
3. Open the schematic (`.SchDoc`) and layout (`.PcbDoc`) from the Projects panel.

## Layer stackup

Four copper layers, about 1.59 mm total including solder mask and surface finish.

| Layer | Name | Type | Material | Thickness (mm) | Dk | Df |
|---|---|---|---|---|---|---|
| | Top Overlay | Overlay | | | | |
| | Top Solder | Solder mask | Solder resist | 0.01016 | 3.5 | |
| | Top Surface Finish | Surface finish | Nickel, gold | 0.004 | | |
| 1 | TOP | Signal | CF-004, 1 oz | 0.035 | | |
| | Dielectric 2 | Prepreg | PP-022 | 0.196 | 4.74 | 0.02 |
| 2 | GND | Plane | Copper, 1 oz | 0.035 | | |
| | Dielectric 1 | Core | FR-4 | 1.03 | 4.6 | 0.016 |
| 3 | VCC | Plane | Copper, 1 oz | 0.035 | | |
| | Dielectric 3 | Prepreg | PP-022 | 0.196 | 4.74 | 0.02 |
| 4 | Bottom | Signal | CF-004, 1 oz | 0.035 | | |
| | Bottom Surface Finish | Surface finish | Nickel, gold | 0.004 | | |
| | Bottom Solder | Solder mask | Solder resist | 0.01016 | 3.5 | |
| | Bottom Overlay | Overlay | | | | |

## Ordering boards

1. Zip the Gerber files together with the drill files.
2. Upload the zip to your PCB manufacturer.
3. Set the layer count, board thickness, material, copper weight and surface finish to match the design. See the layer stackup above (Altium: Layer Stack Manager). For RF boards, do not accept a substitute material without reviewing its effect on performance.
4. Compare the manufacturer's preview with the Altium layout before ordering.

## Ordering parts and assembly

1. Use the BOM to order parts, matching manufacturer part numbers and footprints.
2. Check stock before ordering. Review any substitute against its datasheet.
3. For assembly by the manufacturer, upload the BOM and a pick-and-place (centroid) file. If there is no centroid file here, export one with **File → Assembly Outputs → Generates pick and place files**.

## After changing the design

1. Run the Design Rule Check and resolve any errors.
2. Regenerate the Gerber files, drill files, BOM and pick-and-place file.
3. Commit the outputs together with the source changes so they stay in sync.
