# Prototype v44

`QSL_Fleet_Prototype_v44.html` is the built prototype. Open it in Chrome or Edge;
data stays in that browser (localStorage, one key per company).

`fleet_template.html` is the source with a `__DATA__` placeholder. `build_v44.py`
injects the sample dataset into it. The script still has the original author's
absolute paths (`/home/claude/...`) and reads the dataset from a v8 build that
is not in this repo, so change the paths before running it.

Sign-ins (dummy): office/office, fleet/fleet123, accounts/accounts123, md/md123,
hr/hr123. Drivers: pick a name, PIN 1234.
