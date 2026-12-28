# Original WLD game values

The WLD extraction script writes `data/wld_original_data.json` and updates the
existing data resources directly:

- `data/tools/*.tres` (`ToolData`)
- `data/characters/*.tres` (`CharacterData`)
- `data/vehicles/*.tres` (`VehicleData`)

The game reads the values from those resources at runtime. It does not need to
look up the original WLD JSON when loading characters or vehicles.

Regenerate the data from the original WLD archive:

```bash
git clone --branch python https://github.com/IvanMartynenko/unpackWLD.git ../unpackWLD
python3 tools/populate_wld_original_data.py "Clou2 - Kopie.wld" --unpackwld-dir ../unpackWLD
```

The script replaces `data/wld_original_data.json`, regenerates the six configured
`ToolData` resources, and refreshes matching `CharacterData` and `VehicleData`
resources. WLD object indices vary between WLD files, so resource matching uses
source names/IDs rather than assuming that a model filename suffix is the WLD
object index. Resources with no matching WLD record are left unchanged.

Unit conversions used by the game:
- Character skills: `CUSTOM.values[2..4]` multiplied by 100.
- Character body weight: `CUSTOM.values[1]`, used directly in kg.
- Character carrying capacity: `CUSTOM.values[5]`, used directly in kg.
- Tool weight: original WLD weight multiplied by 100.
- Vehicle capacity: original WLD `transp_space` multiplied by 100.

Vehicle gameplay speed remains the value authored in its `VehicleData` resource;
the original WLD max speed, acceleration, value, and handling are retained as
metadata for reference.

The generator uses the parser in that MIT-licensed project; no parser source is
copied into this repository.
