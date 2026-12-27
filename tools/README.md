# Original WLD game values

The runtime reads data/wld_original_data.json. To regenerate it from the original
WLD archive, use the extraction script:

    git clone --branch python https://github.com/IvanMartynenko/unpackWLD.git ../unpackWLD
    python3 tools/populate_wld_original_data.py "Clou2 - Kopie.wld" --unpackwld-dir ../unpackWLD

The generator uses the parser in that MIT-licensed project; no parser source is copied
into this repository. The generated JSON contains the WLD OBJS entries for character,
tool, and vehicle records.

The game applies the unit conversions already used by the project:
- Character body weight: CUSTOM.values[1], used directly.
- Tool weight: original WLD weight multiplied by 100.
- Vehicle capacity: original WLD transp_space multiplied by 100.

Those conversions put the original values on the same gameplay scale (kg) as the
existing inventory and vehicle capacity checks. Missing original weights are treated
as unknown, never as hand-authored fallback values.
