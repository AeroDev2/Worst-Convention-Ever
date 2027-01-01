# Cross-platform review and release checklist

**Audit baseline:** v1.1.29 (including the invite XML hotfix), GitHub main
`8230d975c9119e032ce72c6d56991a26a93af5f1`. Source audit, December 31, 2026.
This does not certify mobile or console runtime behavior. The repository does
not contain the complete Studio place, actual art geometry, or its experience
device settings. No actual mobile/console or Studio playtest was performed.

## Objective

The convention should offer the same economy and chaos to somebody playing
with thumbs or a gamepad as to somebody using a PC. Build one game and one
server-authoritative progression system, with adaptive input and layout rather
than separate implementations. Use mobile as the smallest design constraint,
PC as a supported input mode, and console as a deliberately navigable TV UI.

## Source findings

Priority key: P0 = accessibility/release blocker; P1 = major usability problem;
P2 = optimization or polish. "Present" means implementation exists in source,
not proof it works on a real device.

| System | What is present | Remaining gap / change |
|---|---|---|
| Walking, camera, jumping, elevator, room access | Native Humanoid/Roblox controls; many world interactions use ProximityPrompt. First-person pose follows the camera and Humanoid.MoveDirection. | Retain native controls; test touch camera, controller thumbsticks, first/third person, vehicle/platform travel, rig swaps and ragdoll recovery. P0 |
| Money and progression | Commerce:collectNearby uses server-side character distance; return/invite qualification uses active play rather than key presses. | Verify both on devices; no alternate economy or special client reward. |
| Menus | WCE_Client shared panel uses Activated buttons, scrollable content, mouse release and responsive size limits. MenuControls binds authored utility and inventory icons. | No explicit gamepad selection entry, back-stack/B shortcut, or focus restoration; I/P shortcuts are keyboard only. Console must open and close every main menu without emulating a mouse. P0 |
| Topbar/HUD | MenuControls uses TopbarInset and hides utilities when narrow; InventoryUI restores utility links when the icons cannot all fit. Wallet is separate from collapsing HUD. Invite has native-dialog guard. | Hiding and restoring links in a different screen makes narrow-screen discoverability poor. Fixed HUD/guide blocks and other overlays can crowd short landscape viewports. Preserve unobstructed wallet and a reliable compact overflow menu. P0/P1 |
| Inventory | InventoryUI has adaptive columns, 3 rows/page, Activated, explicit selected-item actions and focus/hover names. Actual model previews and avatar are already present. | Drag implementation is MouseButton1/MouseMovement only; tap/selection is a partial alternative, not full touch drag. Provide tap-select/add/remove/wear/drop, confirm destructive drops; names on selection, logical focus and page scrolling. Keep optional PC drag; implement optional deliberate touch drag only after tap path works. P0/P1 |
| Hotbar | Native Tools, occupied 72-pixel square slots, selected expansion, taps, number keys, L1/R1 cycle, scrolling and native backpack fallback. | Width is viewport minus fixed reserve, not the thumbstick/jump region. Long rows and the adjacent inventory icon need narrow layouts; controller cycle should not change gear while navigating menus. Names currently rely on mouse hover; also show selected name briefly. P0/P1 |
| Stands, pickup and context | Custom stand prompt uses F/ButtonX and an Activated screen action. Pickup uses E/ButtonY and a screen button; there is already a center-screen ray fallback for non-mouse devices. | MouseEnabled and KeyboardEnabled/GamepadEnabled reflect capability, not active input. Use PreferredInput and a shared reticle/context target. Room panel hosting needs a reliably reachable contextual action too. Prevent a pickup tap from firing gear. P0 |
| Combat | Tool.Activated/Deactivated plus desktop fist hold fallback; extinguisher, ranged gear and panel demo ray targeting have a no-mouse camera-center path. | Need intentional touch attack/use control with hold/release, controller trigger path, consistent crosshair, active-input hints; stop actions on menus, native dialogs, death, ragdoll, unequip, lost input/focus. Avoid double activation from native Tool and custom bindings. P0 |
| Panel, job, claw challenges | Physical dummy/duel demos, on-screen answer/action buttons; F/J/K/L panel shortcuts. | No dedicated controller answer timing/choice bindings. Small 22px abandon button and 44px answer buttons on a fixed lower strip. Test short displays with hotbar and touch controls; show device-specific instructions and non-color-only timing signals. Jobs/claw machine should use one readily reachable action, not precision cursor navigation. P0/P1 |
| Trade, wholesale, permits and machine management | Existing shared category actions, business menu, buy/restock, scrollable lists, TextBoxes. | Add stepper/presets (1, 5, 10, max; set price) rather than requiring virtual keyboard for every quantity. Keep custom amounts/search optional. Ensure both trade confirmation steps are focusable and explicit. P1 |
| Hotel decoration, wardrobe and rig | Placement takes actual touch/mouse coordinates; arrows and Confirm/Rotate/Cancel already exist. Wardrobe/rig buttons use Activated. | Make placement arrows/confirm/cancel fully controller reachable, optionally add center-reticle targeting. Ensure no focus leak into world actions. Test first-person and camera continuity on rig swaps for all inputs. P1 |
| Settings, return rewards, invitations | Music settings, authored return calendar (automatic payout), native Roblox invitation with CanSendGameInviteAsync guard. | Horizontal seven-card calendar needs visible current progress and controller-accessible scrolling on narrow layouts. Ensure settings/volume and invite accessible without keyboard. For platform-unavailable native social/shop actions, explain unavailability rather than trapping a player. P1 |
| Loading/respawn | Early dark loading cover, retained account snapshot and retry/handshake from earlier fixes. | Verify actual network stalls, slow client startup, respawn/rejoin, reconnect and loss of input while menu open; no stuck Account Loading or duplicate HUD. P0 |

### High-priority source locations

- `src/client/MenuControls.lua`: binds only I for a global inventory shortcut;
  updates topbar and dock position using safe inset/width. No gamepad menu entry.
- `src/client/WCE_Client.client.lua`: `open`, `closePanel`, `fitPanel`, modal
  visibility handler, `view.RenderChallenge`, contextual stand/pickup
  RenderStepped handler, furnishing placement, and shared button factories.
  Centralize menu focus/back navigation rather than patching each GUI separately.
- `src/client/InventoryUI.lua`: MouseMovement/MouseButton1 drag, card
  Activated/SelectionGained, selected detail, grid/page rebuild, utility fallback.
  Rebuilds can remove the selected GuiObject while a controller is using it.
- `src/client/WCE_Hotbar.client.lua`: sizeBar, choose, selection and L1/R1;
  fixed reserves and mouse tooltip; maintain the native backpack recovery.
- `src/client/WCE_Extinguisher.client.lua`, `WCE_Fists.client.lua`,
  `WCE_FirstPerson.client.lua`, `WCE_GunAim.client.lua`: shared aim and
  hold/use lifecycle; mobile and controller require explicit verification.
- `src/shared/HUDTemplate.lua`, `src/ui/*.rbxmx`: preserve author ownership,
  editable screen elements and safe areas; source-level changes should not
  delete untracked Studio art/UI or supersede the builder's wallet styling.
- `src/client/ReturnCalendar.lua`, `WCE_Invite.client.lua`: calendar and
  native-dialog handoff.

## Proposed consolidation (not implemented)

Keep the workspace and the art as visible as possible. The permanent wallet,
small in-world clock/curfew status, inventory icon next to the occupied hotbar,
and invite envelope remain. Replace the stack of always-visible navigation
buttons on small screens with one **Convention** menu. On wide desktop
screens, retaining the existing collapsible dock is reasonable until the
builder approves changing it. All entry points must call the same menu router.

Suggested Convention destinations:

- **Business** — wholesale, permits/certifications, own stand, vending and claw
  business management; retain the nearby service desk/stand as a shortcut.
- **Panels** — host, attend, certification challenges.
- **Hotel & Travel** — room status, access, decor, mirror access, destinations.
- **Social** — trade/give, friend invitations, incoming-offer notice.
- **Rewards** — return streak and attendance.
- **Help & Settings** — money tutorial, music, display/accessibility, rig choice
  (optional shortcut); Robux shop remains reachable, not a permanent large ad.

Inventory remains a separate play-time tool: Equipment, Wardrobe, Stock.
Permit overview can be a direct link into Business rather than a second
independent workflow. Item detail should expose only contextually relevant
actions. Trades and Robux purchases retain explicit confirm/cancel. Do not
remove any existing feature as part of consolidation.

### Responsive presentation

- Compact landscape phones: keep native joystick and jump zones clear; use
  3–5 visible occupied hotbar slots initially (scroll to more without losing
  access); adjust based on actual safe space, not device type alone. Make use
  action/reticle and closest eligible interaction clear. Short gameplay
  messages should not cover combat, camera drag, tutorial or panel controls.
- Tablet/desktop: use available room for grid/character preview, not empty slots
  or repeated buttons. Allow mouse drag and click shortcuts.
- Console: large, legible focused tiles, explicit current selection, comfortable
  TV safe margins, D-pad/left-stick navigation, confirm and back; modal lists
  scroll into view and restore focus after render. Keep right stick for camera
  when playing; suppress conflicting gameplay actions when a menu has focus.
- Use safe-area insets including notches/platform controls; main layouts use
  relative dimensions plus sensible min/max. Initial **project design targets**:
  44–52 logical UI pixels for phone hit regions, 14–16px minimum primary labels
  at compact reference size, generous TV text and a visible focus ring. Test on
  actual displays rather than assuming these numbers guarantee accessibility.
- Provide text/shape feedback as well as color, audio and hover. Keep cool white
  (230,230,255), plum-black (30,0,30), current accent colors, and square item
  previews. Respect reduced motion and effect settings where practical.

## Proposed shared input model

Use one action router (ContextActionService or Roblox Input Action System),
current UserInputService.PreferredInput, and shared action handlers. Route
existing server remote requests and retain server validation. Native Roblox
controls are a baseline, not controls to replace wholesale.

| Action | PC | Touch | Gamepad (candidate; check conflicts) |
|---|---|---|---|
| Walk / look / jump | Roblox defaults | Roblox defaults | Roblox defaults |
| Open main game menu | Click/menu shortcut | Convention icon | D-pad up |
| Inventory | I / dock icon | Dock icon | D-pad down |
| Select/equip item | Click / 1–0 | Tap tile/slot + explicit action | Focus + confirm; L1/R1 cycle outside a menu |
| Use equipped item | Primary/hold | Dedicated thumb-friendly Use button, hold where needed | R2, hold where needed |
| Interact nearby | F or native prompt | Context button / native prompt | X / native prompt |
| Pick up highlighted item | E or click | Pick up contextual action | Y |
| Menu navigation | Click/scroll | Tap/swipe | D-pad/left stick; A confirm, B back |
| Panel choice / timing | Existing shortcuts + buttons | Large visible choice/timing buttons | Direction selection + confirm or context-specific timing button |

Bindings are a proposal, including D-pad candidates; confirm Roblox native
bindings and PlayStation equivalents before shipping. No required chat command,
mouse cursor, hover, drag, or physical keyboard. No single action may accidentally
activate another (e.g. menu confirm also fires a laser). Existing keyboard
shortcuts and physical prompts should keep functioning. Use touch and gamepad
permissions only for presentation, never to authorize server actions.

## Performance: keep the chaos, control its rendering cost

Source has caps and pacing (e.g. 18 generated solo crowd NPCs, 40 physical
drops, 8 player corpses; dynamic item preview part cap 64; inventory can render
up to 24 cards/page). These do not prove mobile performance: total models,
triangles, draw calls, textures, particle rates, client-side IK and ragdolls
are more important than the number of catalogue items alone.

1. Establish a baseline on a modest phone. Record FPS, memory and join time
   in an empty hall, populated dealers den, active events and open inventory.
   Aim for sustained 30 FPS or better on that baseline (a target, not a claim).
   Repeat with several players, full stock, fire and weapon effects.
2. Inspect the actual place's Workspace.StreamingEnabled. Evaluate streaming in
   a copy first: room/zone/music discovery, booth markers, drops, elevator,
   fast-travel targets, prompts, event paths, player respawns and missing models.
   Do not enable blindly or allow persistent exceptions for all map content.
3. Keep real merchandise previews, but cache/lazily instantiate only visible
   cards/avatars, avoid duplicate clones and unnecessary rebuilds, and budget
   preview geometry. Measure this in particular when the inventory opens.
4. Favor reused textures, lower-poly art, bounded particle effects, shared
   animation assets and selective shadows on small props. Keep ceiling lights
   visually appropriate while limiting expensive overlapping lights. Profile
   remote aiming/pose updates, nearby NPC animations/IK, debris/ragdolls and
   regional sound occlusion; use distance/time budgets where measurements
   justify them.
5. Offer device-independent quality settings (effects, motion/shake, music,
   optional simplified preview rendering). Cosmetic quality must never change
   player prices, item availability, damage, collision, NPC purchases or rewards.

## Release checklist (every applicable update)

Use Studio Device Simulator and Controller Emulator for behavior/layout; verify
on actual published private-test clients because emulation is not a GPU/memory
benchmark. Check small phone landscape (e.g. 640×360, 844×390 logical reference
viewports), taller notched phone, tablet (1024×768), mouse/keyboard and TV/controller
(1920×1080 with safe margins). If portrait remains supported, test it too; do
not force orientation without the builder's decision. Switch inputs mid-run.
Simulate latency and slow loading in Studio where supported.

| Journey | Touch | Gamepad | PC |
|---|---|---|---|
| Join/rejoin, account loads, HUD usable, movement/camera | Required | Required | Required |
| Skip or complete tutorial and walk over money | Required | Required | Required |
| Open/close menu and bag, select/wear/use/drop gear, recover after respawn | Required | Required | Required |
| Claim/move stand, list category, restock, see NPC sale, receive money | Required | Required | Required |
| Apply permit, host/complete/fail practical and timed panel | Required | Required | Required |
| Use melee, ranged, throwable and extinguisher; hold/release; no attack from GUI | Required | Required | Required |
| Hotel desk/door, travel, elevator, rig, decor | Required | Required | Required |
| Coffee/food jobs, vending/claw purchase and management | Required | Required | Required |
| Trade/confirm/cancel, rewards, settings, invite/native dialogs | Required | Required | Required |
| Test short/asymmetric safe insets, labels, scrolling, focused element after refresh | Required | Required | Required |
| Stress populated den, chaos, ragdolls/drops, inventory; profile frame times/memory | Actual device | Actual device | Actual device |

For each release, state which journeys were affected, which static test or
runtime checks were performed, actual results, and what remains pending.
A passing offline test is not a device test. Block public device rollout if
core journeys are inaccessible; keep using the private test place until fixed.

## Suggested implementation order

1. Shared preferred-input/action and focus manager; reliably open, navigate,
   confirm and close menus. Introduce mobile-safe contextual controls and fix
   combat/aim cancellation paths. Add explicit regression tests for input
   alternatives, focus lifecycle and server guard paths.
2. Compact HUD/navigation, responsive hotbar and mobile-accessible inventory
   (tap path first, optional drag second), preserving the same visual theme.
3. Panel/job/claw controls and pricing/trade/decor flows. Audit native dialogs
   and complete a first three-minute playthrough with each input method.
4. Physical map and actual-device profiling pass, optional effects presets;
   test streaming only in a safe copy. Enable supported device types in the
   Creator Dashboard only after end-to-end verification.

## Roblox reference documentation

- [PreferredInput](https://create.roblox.com/docs/reference/engine/classes/UserInputService/PreferredInput)
- [Gamepad input](https://create.roblox.com/docs/input/gamepad)
- [GuiObject selection](https://create.roblox.com/docs/reference/engine/classes/GuiObject)
- [Studio testing modes](https://create.roblox.com/docs/studio/testing-modes)
- [Design for performance](https://create.roblox.com/docs/performance-optimization/design)
- [Instance streaming](https://create.roblox.com/docs/workspace/streaming)
