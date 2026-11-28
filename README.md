# IADS-Caucasus - Mk2

## The mission

This mission provides quick scenarios to practice engaging, evading and destroying air defence systems that are part of an IADS managed by Skynet.
In addition to the ready-to-fire air starts, some free ground slots are available in Krasnodar and Kutaisi.

Check your kneeboard for target coordinates and maps.

*SA-2 defended. SA-2 sites with SA-15 point defences, deployed between Maykop and Shahe.

*SA-2 undefended. SA-2 sites with no defences along the coast between Batumi and Poti.

*SA-10. Full SA-10 sites with SA-15 point defences. One at Zelen for an over ground approach, one near Gudauta for an over water approch. A trickier one at Dzhvari with a protected approach and additional C-RAM defences.

*SA-5. One SA-5 in Mozdok.

*TALD training. SA-19 and SA-15 sites on the Turkish coast to experiment with TALD timings.

*SLAM-ER training. SA-11 near Nadezhnaya.

*Tbilisi. For a challenge, the Tbilisi zone is fully defended by SAM defences (SA-2, SA-5, SA-10 and more). It is an IADS of its own, separate from the rest of the map, and its command center is in the area: destroying the command center bunker, or the diesel generator next to it that powers it, will disrupt the Tbilisi IADS (its sites go autonomous). The other scenarios are not affected.

The F10 menus "IADS Tbilissi" and "IADS Map" show or hide the Skynet status of each network and can deactivate it (every site then fights on its own); "IADS Tbilissi" can also blow up the command center.

"Show/hide map view", in the same menus, draws the network on the F10 map with [Skynet's map view](https://github.com/VEAF/Skynet-IADS/blob/develop/documentation/map-view.en.md) and keeps the drawing current as sites go live or dark, lose their coverage or are destroyed. It is drawn for every coalition, blue included.

| Shape | Element | Colour |
|---|---|---|
| square | EW radar, or a SAM site acting as EW | blue live, grey dark, black silenced by a HARM |
| triangle | SAM site (small, pointing down: point defence) | fill red live, grey dark, black silenced by a HARM, purple for a point defence defending against a HARM; outline orange when autonomous (no radar covers it) |
| rectangle | command center | green powered, orange unpowered, red destroyed |
| small square | command center power source | green, red destroyed |
| red circle | go-live range of a live SAM site | |
| solid blue line | coverage: EW radar → SAM site it covers (none to an autonomous site) | |
| dashed grey line | point defence → the site it protects (solid purple while held live against a HARM) | |
| dashed green line | command center → power source | |

A destroyed element keeps its shape, with a dashed outline, at its last known position. Each shape carries its name.

"Map view options", under the same menus, switches parts of the drawing on or off for that network: coverage lines (the heaviest part), point defence lines, range circles and labels. All are on by default. From a script: `iads:getMapViewSettings():setLayer(SkynetIADSMapView.layers.coverage, false)` (also `pointDefence`, `rangeCircles`, `labels`).

## Building the mission

Built with [VEAF Mission Creation Tools](https://github.com/VEAF/VEAF-Mission-Creation-Tools) v6 and [Skynet IADS](https://github.com/VEAF/Skynet-IADS) 3.6.1.

```powershell
.\veaf-tools-updater.exe                         # install / update the VEAF tools and scripts (published/)
python build.py                                  # IADS-Caucasus_<date>.miz, ready to hand out
python build.py --hotload                        # same, but it boots dcs-hotload on this machine
```

VEAF MCT v6 has no post-build hook, so `build.py` runs `.\veaf-tools.exe mission build` (other options, such as `--profile X`, are passed through), then this mission's post-build step on each `.miz` it wrote: `python dcs-hotload/bin/hotload-setup.py boot-path --miz <miz> --clear`, unless `--hotload`.

- `mission.yaml` — enabled modules (Skynet, QRA, map-marker toolbox), scripts, build steps.
- `src/mission/` — the mission as saved by the DCS Mission Editor. After editing a built `.miz` in the editor, extract it back with `.\veaf-tools.exe mission extract <file>.miz .`. If that `.miz` came from `python build.py --hotload`, first run `python dcs-hotload/bin/hotload-setup.py boot-path --miz <file>.miz --clear`: otherwise the extract brings this machine's `BASE_HOTLOAD_PATH` into `src/mission/`, where it would be committed (`build.py` clears it in the `.miz` it writes, but a bare `.\veaf-tools.exe mission build` would keep it).
- `src/scripts/` — `skynet-iads-vendored.lua` (Skynet IADS 3.6.1, map view included) and `mission-iads.lua` (builds the two red networks from names, logs a `MISSION IADS:` report to `dcs.log`, adds the F10 menus). The mission loads and starts Skynet itself: VEAF MCT's SKYNET module is off, so the Skynet it bundles is not in the `.miz`. Keep SKYNET and SKYNET_MONITOR off in `mission.yaml`, otherwise VMCT loads its own copy as well. To update Skynet, replace `skynet-iads-vendored.lua` with the new release's compiled script. VMCT loads every `.lua` in `src/scripts/`, so keep nothing else there.
### Red IADS naming

The IADS is built from names, so red ground units must follow this scheme (network `TBS` = Tbilisi, `MAP` = the rest of the map):

| What | Group name | Unit names |
|---|---|---|
| EW radar | `<NET>-EW <Site>` | same as the group (Skynet matches EW radars by **unit** name) |
| SAM site | `<NET>-SAM <Site>` | `<group>-01`, `-02`… |
| Point defence of a site | `<NET>-PD <Site> #<n>` | `<group>-01`… |
| Escort in the IADS (SHORAD, Dog Ear) | `<NET>-SAM <Site> #<n>` / `<NET>-EW <Site> #<n>` | as above |
| Escort outside the IADS (Igla, trucks) | `<Site> #<n>` | `<group>-01`… |
| A-50 | `<NET>-EW Awacs <Place>` | same as the group |
| Tbilisi command center / its generator | `TBS-CC Tbilissi` / `TBS-CC Tbilissi Power` | |

`<Site>` is `<system> <place>` (`SA-10 Gudauta`), or just `<place>` for an EW site. A point defence protects the site whose name follows its `PD` (`MAP-PD SA-10 Gudauta #1` protects `MAP-SAM SA-10 Gudauta`). The `MISSION IADS:` lines in `dcs.log` count each network's EW radars and SAM sites, and list every group with a unit Skynet could use but no network prefix. They do not catch a copied `TBS-EW` group whose unit kept its old name (Skynet then silently skips that radar), so after editing red units in the Mission Editor, check the EW radar counts.

### dcs-hotload

[dcs-hotload](https://github.com/MacFlorent/dcs-hotload) 3.1.0 lives in `dcs-hotload/`, outside the VEAF framework: the mission's own MISSION START trigger "dcs-hotload boot" (in `src/mission/`, written by dcs-hotload's `patch-miz`) sets `BASE_HOTLOAD_PATH` to that folder and loads `dcs-hotload.lua` from it. When the value is empty or the file cannot be loaded (any machine but this one), it writes `HOTLOAD: not booted: <why>` to `dcs.log` and does nothing else. Where the folder is there but DCS's `Scripts/MissionScripting.lua` is not unlocked, hotload itself loads and says on screen that `io`/`lfs` are missing.

The value is managed with `dcs-hotload/bin/hotload-setup.py`, which ships in the copy (dcs-hotload 3.1.0+; run this copy, not the plugin's, since `patch-miz` and `boot-path --set` point the mission at the copy they run from):

```powershell
python dcs-hotload/bin/hotload-setup.py status --dcs <DCS World folder>                  # copy, unlock, boot trigger
python dcs-hotload/bin/hotload-setup.py boot-path --miz IADS-Caucasus_<date>.miz           # show it
python dcs-hotload/bin/hotload-setup.py boot-path --miz IADS-Caucasus_<date>.miz --clear   # empty it
python dcs-hotload/bin/hotload-setup.py boot-path --miz IADS-Caucasus_<date>.miz --set     # point it back at this copy
```

If a `.miz` with the value set goes out anyway, players only get the log line. To change the trigger itself (after moving this folder, for instance), treat it like any Mission Editor edit: `python build.py --hotload`, run `hotload-setup.py patch-miz --miz <file>.miz` or `boot-path --miz <file>.miz --set`, then `.\veaf-tools.exe mission extract <file>.miz .` brings it into `src/mission/`.

#### SAM runs

The runs this mission offers can be flown by AI, to watch in game how Skynet's sites behave (no verdict: a run that does not go as expected is looked into by hand). They need a `python build.py --hotload` build. Start one from **F10 → Hotload → SAM runs**, or from the mission folder:

```powershell
python dcs-hotload/bin/hotload.py run -e "return Hotload.load('sam-runs').sa10GudautaHarm()"
python dcs-hotload/bin/hotload.py run -e "return Hotload.load('sam-runs').clear()"
```

| Run | What it does |
|---|---|
| SA10 Gudauta - HARM | an AI F/A-18C spawns where the slot "SA10 Gudauta - BA - 88C" starts, fires its 4 AGM-88C at the search radar (Big Bird) of `MAP-SAM SA-10 Gudauta` (the DCS AI never fires at its tracking radar), then turns back to its start point; it is visible (a dark SA-10 gives a HARM nothing to fire at) and does not react to threats. It gets its attack only once the radar emits (given while the radar is dark, the DCS AI never fires), so the run stays active until then. Shows the MAP network's map view, without its coverage lines, unless it was already shown |
| Clear | removes what the runs spawned, and hides the map views they showed (coverage lines back on) |

Each weapon a run's aircraft fires is logged to `dcs.log` as a `SAM RUNS:` line. The code is in `dcs-hotload/user-lib/`: `sam-runs.lua` (the runs) and `aircraft.lua` (a reusable builder for an AI aircraft on a route, with its tasks and options); each F10 entry in `dcs-hotload/user-f10/SAM runs/` is a one-line call into it. Every run re-reads them, so an edit is live without restarting the mission.
