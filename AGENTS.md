# Worst Convention Ever — development requirements

## Cross-platform release contract

Mobile and gamepad/console support are requirements for every gameplay, UI,
input or content update, not an optional later PC port. Preserve keyboard/mouse
support too. Apply the audit and verification matrix in
[docs/CROSS_PLATFORM.md](docs/CROSS_PLATFORM.md).

- Every normal player action must be reachable using touch alone and a standard
  gamepad alone, without a keyboard, mouse cursor, hover, drag, or chat command.
  Give each new action an input-neutral path through the same server-validated
  operation; device-specific shortcuts must remain optional.
- Use the player's current preferred input (including changes during a session),
  not device capability flags alone, for prompts and aiming. Preserve Roblox's
  standard movement, camera, jump, core menus, and native platform UI.
- Author persistent UI in StarterGui (mapped .rbxmx or existing Edit-mode
  template); keep dynamic contents and bindings in scripts. Preserve builder
  edits, the permanently visible wallet, occupied square item slots, and the
  WCE cool white (230,230,255) / plum-black (30,0,30) theme. Never reset existing
  authored visual choices merely to support another device.
- Size/position UI against actual safe-area and available viewport dimensions.
  Avoid Roblox core controls, thumbstick, jump and other touch actions, notches,
  and TV edges. Use readable text, generous tap targets, focus indication, and
  concise contextual controls; do not hide access just to fit a small screen.
- Gamepad menus need entry, deterministic selection, focus restoration after
  re-render/scroll, confirm and back/cancel. Clear or restore focus on close,
  death, input change and native-dialog handoff. Prevent UI actions from also
  firing weapons or interrupting unrelated movement. Do not rely on the native
  virtual cursor for a core task.
- Preserve equivalent economy, progression, interaction range, cooldowns,
  validation and safety across inputs. Never trust an input mode claimed by
  the client to grant money, stock, damage or a longer interaction range.
- Consider client workload from NPCs, imported meshes, particles, lights,
  viewport previews, physics and sound. Profile before cutting gameplay.
  Cosmetic quality settings must not change the economy or gameplay outcomes.
- For every applicable update, report the touch, gamepad and keyboard/mouse
  paths; run available automated/source checks; list required Studio emulator
  and real-device checks. Distinguish verified behavior from untested behavior.
  Do not describe a release as device-tested until it actually was tested.

Do not make unrelated mass GUI rewrites, overwrite the physical Studio map, or
alter the player's authored UI merely because it appears in this audit. The
document's proposed navigation consolidation/control map is a design proposal
until implemented and tested. Retain the existing Rojo ownership boundaries.

## Economy direction

Do not add logistics complexity to the dealers den by default. Keep existing
features working; if later user feedback calls for simplification, review
stocking/listing/permit friction first instead of removing gameplay arbitrarily.

## Game feel

Follow [docs/GAME_FEEL.md](docs/GAME_FEEL.md): audit frequent actions first.
Build readable anticipation, action and resolution around actual state changes.
Test whether the action remains compelling without sound or reward feedback.
Do not inflate rewards or add logistics to substitute for satisfying actions.
Keep presentation opt-out, local and bounded; no additional startup workload
or unnecessary input delays. Extend the design rules as the user provides them.

## Builder-supplied functional assets

When the builder supplies an already working model or interaction, inspect the
real asset hierarchy and original Script/LocalScript/ModuleScript source before
changing how it works. Extend its existing physical controls, animation,
mechanism and delivery/collection behavior instead of replacing them with a
generic WCE GUI, placeholder geometry or substitute mechanism. Preserve a
recoverable copy. Connect payment, ownership and inventory on the authoritative
server, with equivalent touch/controller access. Only replace a working
mechanism at the builder's explicit request. If the actual source/art is not
available, request the export rather than guessing part names or rewriting
unknown scripts. Do not enable unreviewed imported scripts as purchase handlers.
