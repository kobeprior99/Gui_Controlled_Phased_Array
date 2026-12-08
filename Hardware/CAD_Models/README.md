# CAD Models

This folder contains all SolidWorks files associated with the project. Some models have variable geometry driven by `Design_Variables.txt`.

## Opening the models

1. Install SolidWorks (a license is required).
2. Clone the whole repository and keep the folder structure intact, so file references resolve.
3. Open a part (`.SLDPRT`) or assembly (`.SLDASM`).

## Design variables

Models that use `Design_Variables.txt` link to it through SolidWorks equations.

To change a dimension:

1. Edit the value in `Design_Variables.txt` and save. Keep the variable names unchanged.
2. Open the model and click **Rebuild** (`Ctrl+Q` rebuilds all features).
3. Check the feature tree for errors, then save the updated parts and assemblies.

If a model does not update or reports a missing file:

1. Go to **Tools → Equations**.
2. Check the linked file path. If it is broken, link to the `Design_Variables.txt` in your copy of the repository.
3. Make sure the option to automatically rebuild or update from the linked file is enabled, then rebuild.

## Committing changes

Commit `Design_Variables.txt` together with any rebuilt models so they stay in sync. Do not commit SolidWorks temporary files (names starting with `~$`).
