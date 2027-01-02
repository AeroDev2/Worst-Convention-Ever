# Worst-Convention-Ever
This is a game on Roblox that is connected to GitHub via Rojo

Roblox Studio + GitHub + Rojo 7.8.1. The repository contains the convention's game scripts, imported from the actual v1.1.6 place snapshot. It is deliberately **not a complete Roblox place**. Keep the original .rbxl place (and your map backups) in Studio.

## Initial connection

1. Disconnect the old RojoConnectionTest project and stop that server (Ctrl+C in its terminal).
2. Clone this repository on your host Linux system:
   ```sh
   mkdir -p ~/Projects
   cd ~/Projects
   git clone https://github.com/AeroDev2/Worst-Convention-Ever.git
   cd Worst-Convention-Ever
   ~/.local/bin/rojo serve
   ```
   GitHub authentication on your local computer is separate from the ChatGPT connection. Use your existing Git credentials, SSH, or an appropriately scoped token if Git prompts. Never share credentials in chat.
3. Open a separate **local copy of the existing convention place** in Studio, outside Play mode. Do not start with a blank baseplate: the map, templates, and other Studio-authored instances are required.
4. Connect through the Rojo plugin to 127.0.0.1, port 34872. The project name must be Worst Convention Ever, not RojoConnectionTest.
5. Review the initial proposed changes. The 69 managed scripts already exist in the supplied place. No map, asset, remote, or unrelated script should be deleted or renamed. If the preview includes unexpected deletions or duplication, reject the sync and report it. Test the copy before connecting the live place.

## Day-to-day updates

From ~/Projects/Worst-Convention-Ever, run `git pull --ff-only` before receiving an update. If Rojo is running it can watch the changed files. Disconnect/stop the test server before switching projects. Keep using Studio to build and edit the physical convention. Save and publish the place in Studio yourself after testing; Git pushes don't publish a Roblox place.

## Cross-platform development

Every applicable update must support touch, gamepad and keyboard/mouse. See [the cross-platform review, consolidation proposal, and release checklist](docs/CROSS_PLATFORM.md) and [the project development requirements](AGENTS.md). This review does not modify game behavior or certify real-device testing.

## Latest update

[v1.1.35.1 staged convention events](docs/v1.1.35.1.md) — restored startup boundary, lightweight calendar, capped manual tests, owner speech/nameplate refinement; automatic hosting paused pending Studio verification.

[v1.1.33 absurd panels and collateral damage](docs/v1.1.33.md) — four entertainment panels, real merchandise exchanges, temporary survival dimension, learned rage bait, NPC-on-NPC retaliation, and cross-platform panel controls. No Edit-mode installer required.

[v1.1.31 first-floor map and camera-local arms](docs/v1.1.31.md) — zone-derived map, editable top-bar icon, 25% quieter music at identical range, and native-animation viewmodel with shoulder clipping guard. No Edit-mode installer required.

[v1.1.30 café and cool-white UI](docs/v1.1.30.md) — six exact Creator Store models in an editable Cafe-zone workstation, simplified coffee recipes and touch/controller/PC job controls. Run the one-time Edit-mode setup.

[v1.1.29 friend invitations](docs/v1.1.29.md) — editable top-right envelope, native Roblox invite dialog, active-play qualification, persistent one-time invite rewards and offline delivery.

[v1.1.28 return rewards and signature UI](docs/v1.1.28.md) — forgiving streak calendar, shared cream/plum UI palette, larger broad-side item previews, hover names and an actual hotbar drag preview.

[v1.1.27 ceiling fixtures and compact HUD](docs/v1.1.27.md) — Edit-mode light replacement, automatic night lighting, lower music mix, authored wallet recovery, square close-up inventory and movable menu controls.

[v1.1.26 menu input hotfix](docs/v1.1.26.md) — direct menu callbacks, dedicated inventory shortcut, editable StarterGui topbar, and basic inventory recovery.

[v1.1.25 visual inventory and room speakers](docs/v1.1.25.md) — shared item previews, avatar and contextual actions, occupied slots, drag/drop with real-stock validation, topbar settings, independent room music, and a direct Edit-mode two-speaker installer.

[v1.1.24 first-frame cover and sync verification](docs/v1.1.24.md) — lightweight earliest dark loading cover and explicit source/runtime version checks. Includes v1.1.23 account and speaker repairs. Verify Studio has received the actual update before testing.

[v1.1.23 account HUD and speaker hotfix](docs/v1.1.23.md) — early retained account snapshots, one persistent runtime HUD, diagnostic startup stages, and version-checked five-speaker Edit installation. Restart Studio after syncing.

[v1.1.22 room acoustics and startup](docs/v1.1.22.md) — Zones-aware extended range and bass leakage, two movable speakers, song identification, retryable account handshake and a dark milestone-based loading screen.

[v1.1.17 asset repair and musket presentation](docs/v1.1.17.md) — cumulative Edit-mode asset repair, verified stock alternatives, dedicated musket holding/recoil/reload slots, inactive exact Vantage import for owner-only audit.

[v1.1.16 personal equipment and world fixes](docs/v1.1.16.md) — separate stock and free personal-use library; consumable stock remains finite, fixed wallet, Ming_qiang gun, floods disabled, native R6 practice dummy.

[v1.1.15 catalog and practical panels](docs/v1.1.15.md) — functional categories and panel demonstrations.

[v1.1.14 NPC grip hotfix](docs/v1.1.14.md) — restore native R6 tool attachment orientation for ordinary NPCs; use stock toolnone carry on R6/R15 without modifying the knight's working equip path. Studio saving requires API access.

[v1.1.13 first-person and playtest update](docs/v1.1.13.md) — camera-driven head/hip look, first-person punch visibility, camera continuity across rig swaps, actual-model hotbar and isolated automatic Studio saves.

[v1.1.12 hotfix](docs/v1.1.12.md) — dead NPC health bars, the knight's original Tool grip, direct stand relocation and exact magic/visor asset setup diagnostics. Run the Edit-mode import if the five templates are missing.

[v1.1.11 equipment and magic update](docs/v1.1.11.md) — native leaderboard avatar, player-only names, NPC carry poses and physical loot, moving laser bolts, shared event NPC combat, exact staff visor and four magical staffs. Run the one-time Edit-mode import after sync.

[v1.1.10 combat update](docs/v1.1.10.md) — staff ignore fights, injured attendees retaliate with fists or acquired weapons, and hold-to-punch uses character-facing hit detection. No new Edit-mode setup.

[v1.1.9 setup and test instructions](docs/v1.1.9.md) — left-hand collapsible HUD, tutorial wording, and movement-compatible unarmed combat.

[v1.1.8 setup and test instructions](docs/v1.1.8.md) — aim-and-spray extinguisher, editable collapsible StarterGui, walk-in hotel doors, fast travel, moving rig changes and the exact Laser Weapons pack. Run the Edit-mode setup after sync.

[v1.1.7.1 elevator startup hotfix](docs/v1.1.7.1.md) — safe platform isolation, explicit elevator and leaderboard readiness, existing vs newly generated event marker counts.

[v1.1.7 setup and test instructions](docs/v1.1.7.md) — five-story physical elevator, throwable fish physics, native R6 preference, landing ragdolls and the exact Creator Store time board. Run the one-time Studio setup command after sync.

## Managed Studio paths

| Repository path | Studio path |
|---|---|
| src/server/ | ServerScriptService/WCE |
| src/shared/ | ReplicatedStorage/WCE |
| src/client/ | StarterPlayer/StarterPlayerScripts |
| src/first/ | ReplicatedFirst (initial loading screen) |
| src/ui/WCE_Topbar.rbxmx | StarterGui/WCE_Topbar (editable topbar) |
| src/ui/WCE_InventoryDock.rbxmx | StarterGui/WCE_InventoryDock (editable inventory icon) |

The explicit mapping is in default.project.json. New scripts must be added to that map. Unmapped children are protected using $ignoreUnknownInstances on the mapped nodes; Workspace, ServerStorage, unrelated scripts, and existing assets are not mapped. The three generic Hello World scripts from the Rojo test template are not managed by this repo. They can be cleaned up separately if confirmed unwanted. The old WCE backup folders are also not managed.

Treat these source files as authoritative once the migration is verified. Avoid editing mapped scripts directly in Studio without carrying the change back to GitHub. This matters for Studio setup tools that generate or modify HatKitCatalog and WeaponKitCatalog: preserve their changes in the repository before the next forward sync. The actual asset models and map markers remain editable in Studio.

## Baseline

- Game version: v1.1.6 (unchanged in migration).
- 69 game scripts (66 ModuleScripts, 1 enabled Script, 2 enabled LocalScripts), exactly extracted from WorstConventionEver.rbxl.
- docs/import-baseline.json records paths, classes, source byte counts and SHA-256 hashes from the initial import.
- Verified scope, unique mappings, source bytes and 162 literal sibling/shared require edges. All 69 passed a Lua-compatible syntax proxy (not a Luau compiler).
- No Roblox Studio runtime test was performed by the migration tool. Keep map backups and test the local place before publishing.

[v1.1.15 merchandise and practical certifications](docs/v1.1.15.md) — preferred/free replacement imports, instant usable inventory, new category permits and physical demonstrations.

[v1.1.18 spills, magic and aiming](docs/v1.1.18.md) — persistent physical spill pickups, collision-triggered meteors, healing grove, wind knockback, live aiming and audience reactions.

[v1.1.19 regional music and ranged gear](docs/v1.1.19.md) — movable spatial speakers, room crossfades and bass leakage, 425-stud ranged weapons, and separate wearable/gear lists.

[v1.1.20 user-selected playlist](docs/v1.1.20.md) — one song at one speaker per server, eight user-supplied track slots, movable Edit-mode props, existing room acoustics. Supersedes the v1.1.19 music setup.

[v1.1.21 Creator Store soundtrack](docs/v1.1.21.md) — eight licensed APM tracks preconfigured by ID, no audio upload, preserves earlier playlist entries and physical speaker locations.

[v1.1.32 map and first-person hotfix](docs/v1.1.32.md) — shared menu close and cleanup, and physics-isolated first-person rendering.

[v1.1.34 venue owner and panel audience reserve](docs/v1.1.34.md) — arrival-based seat filling, a separate suited special NPC, harmless fist bumps, temporary weapon inspections, projectile sidesteps, local dialogue and automatic respawn.

[v1.1.36 transaction game feel](docs/v1.1.36.md) — readable NPC browsing, actual stock handoff, responsive checkout and wallet receipts; [game-feel design rule](docs/GAME_FEEL.md).

[v1.1.37 customer reactions and merchandise](docs/v1.1.37.md) — brief NPC handoffs and speech, upright real-size staff displays, laser demand improvements and calendar guard.

[v1.1.38 dealer category hotfix](docs/v1.1.38.md) — distinguish occupied slots from unavailable assets, safely replace categories, and offer affordable stock orders.

[v1.1.39 combat and floor cash feel](docs/v1.1.39.md) — confirmed hit feedback, charged spells, falling icicles, weaker/less precise NPCs, responsive floor pickups and moved-map folder recovery.

- [v1.1.40 — Arcade commerce and physical claw setup](docs/v1.1.40.md)

- [v1.1.41 — Existing hotel-lobby cabinets and clear installation spaces](docs/v1.1.41.md)

- [v1.1.41.1 — Cabinet organization, pending native vending integration](docs/v1.1.41.1.md)

- [v1.1.42 — Restored original physical vending machine](docs/v1.1.42.md)

- [v1.1.43 — Owner vending checkout, walking NPC customers and restock all](docs/v1.1.43.md)
