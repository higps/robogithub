These plugins uses the following includes:

https://github.com/nosoop/SM-TFOnTakeDamage/blob/master/scripting/include/tf_ontakedamage.inc

https://forums.alliedmods.net/showthread.php?t=185016

https://github.com/nosoop/SM-TFCustAttr

https://github.com/peace-maker/DHooks2

Particle: https://github.com/GIider/Upgrademod/blob/master/third_party/sourcemod/scripting/include/particle.inc

tfobjects.inc

Vphysics: https://builds.limetech.io/?project=vphysics

smlib: https://github.com/bcserv/smlib

Toss buildings: https://github.com/DosMike/TF2-TossBuildings

Ivory Library for attribute: https://github.com/Ivory42/ilib

tf2items: https://github.com/asherkin/TF2Items

SM Memory: https://github.com/Scags/SM-Memory

SoureScramble: https://github.com/nosoop/SMExt-SourceScramble

Ilib https://github.com/Ivory42/ilib/tree/main

Robot plugins do not use SM-Logger or write its per-plugin logs. Existing
SM-Logger log files are not removed. SourceMod's own error logging is unchanged.

### Beginner robot tips

Beginner tips are shown only when selected in the robot selection menu.
Copy `translations/berobot_robot_tips.phrases.txt` to the server's
`addons/sourcemod/translations/` directory. Edit the phrases there and reload
them with `sm_reload_translations` or a map change. Each translated title and
tips text must fit within 192 UTF-8 bytes for the text MOTD.

The same file contains the `!commands` list. Its text uses a separate
InfoPanel string-table entry and must fit within 4095 UTF-8 bytes; keep it
plain text and update it when adding commands from other plugins. After a
translation reload or language change, open the list again when prompted so
the updated entry can reach the client.

### Production plugin inventory

Set `PLUGIN_ROOT` and `OUTPUT_FILENAME` at the top of `inventory_smx.py`, then
run `python inventory_smx.py`. To override those defaults, run
`python inventory_smx.py "<production plugins folder>" -o prod_smx_manifest.json`.
Scan the production plugins directory or a local copy. The manifest is a
sorted JSON array of root-relative `.smx` paths such as
`bmod/mannedmachines/mm_handlers/berobot_tracker.smx`. Paths keep their original
filename and casing and use `/` separators so the manifest is portable.
The inventory includes all subfolders (including `disabled`, if present) and
does not compile or deploy anything. Choose a new output filename for each scan;
the script will not overwrite an existing file.

To rebuild only what production runs, set the paths at the top of
`compile_from_manifest.py` and run `python compile_from_manifest.py`. Each
manifest entry is matched by filename (case-insensitive) to a `.sp` in the repo
root or `attributes/`, compiled, and written to the same relative path under the
output folder. Entries without a source here are listed as skipped.
