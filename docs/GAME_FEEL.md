# WCE game feel — design rule 1 of 7

**One repeated action must feel good on its own.** Before introducing another
feature or increasing rewards, identify what players repeatedly do and improve
that action. The experience has three beats: readable anticipation, meaningful
action, and distinct resolution. Each should reflect the real game state. Test
with music and currency/reward presentation muted: can players still tell what
happened, and do they want to do it again?

For WCE, a sale is especially valuable because it changes the convention
itself. The player buys stock, arranges it, observes a customer choose it, sees
that item leave the stand and then sees the NPC use it. That's our version of
a satisfying jump. A higher payout or more menu buttons does not make the
transaction more compelling.

| Loop | Anticipation | Action | Resolution / muted test |
|---|---|---|---|
| Sell at a stand (first pass v1.1.36) | Customer approaches and browses actual stock | Stock is exchanged, buyer receives it | Display changes, customer wears/uses the item and leaves; receipt follows |
| Buy/restock (first pass v1.1.36) | Clear price/quantity and responsive press | Stock/inventory increases | Visible quantities and actual balance change; receipt settles |
| Floor pickups (future refinement) | Recognizable pickup in player path | Movement collects real item | Quick disappearance/collection motion; no screen-blocking toast |
| Cafe/food trucks | Order and clear ingredient station state | Make drink/food with tactile steps | Finished product and customer reaction, even without pay |
| Vending/claw machines (initial receipt feedback) | Choose visible product/prize | Mechanism performs selection/grab and dispense | Physical prize emerges; winning feels different from missing |
| Panels and convention events | Venue cues and audience excitement | Real physical demonstration, competition or chaos | Distinct audience reactions and environmental consequences |
| Combat and throwable items | Legible stance/windup | Contact/projectile impact | Hit response, ragdoll, or knockback; no reliance on floating numbers |
| Hotel and decorating | Preview placement | Actual placement or door action | Object settles visibly; room changes immediately |

These are design targets, not claims that all listed effects have shipped.
Keep the original economy and inputs unless separately requested. Avoid
deliberate waiting on the player, extra steps, visual clutter, and expensive
effects. Feedback should stay coherent on phone, PC and controller, and should
never report success before the server confirms it. Use actual game assets
and existing workflows. Make cosmetic effects bounded, removable and optional.

**v1.1.39:** Combat now has an aim/windup cue (including charge), actual
projectile/attack feedback, and a hitmarker only on health loss. Floor money
has a nearby motion cue, confirmed pickup motion, and its existing wallet
receipt. Test both with music muted and avoid payout or spawn-rate changes.

### Arcade commerce (v1.1.40)
The physical prize position and player-controlled carriage provide anticipation; jaw closure, lift, return and gravity delivery are the action; the receipt resolves only after chute entry and authoritative settlement. Misses resolve with clear feedback, not a hidden random fee. Vending reuses the existing button press and payment feedback plus a physical dispense. Limit active mechanisms and preserve all authored map artwork.
