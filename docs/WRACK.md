# Wrack in Grimoire

Wrack is a WoW: Forever warlock channel: 6 seconds, 6 ticks. While you channel
it on a mob, your own Corruption, Siphon Life and Bane of Agony on that mob get
one extra tick halfway between each pair of their usual ticks. Those extra hits
are Wrack's **bonus ticks**, and most of Wrack's value is in them.

Grimoire shows Wrack in one of two places (Grimoire settings, page **Wrack**,
*Wrack shows on*):

- **The Wrack channel bar** (the default). A bar just for Wrack. While you
  channel Wrack it takes the cast bar's place (same spot, width and height,
  with Wrack's icon where the spell icon goes), and the cast bar comes back
  when you stop.
- **The cast bar.** No channel bar; Wrack stays on the cast bar with the bonus
  ticks, windows and count marked over it.

The Wrack page has a live preview at the top: two Wrack channel bars running a
sample Wrack, one with no interruptions and one with a pushback hit 3.5 seconds
in. It redraws with your settings as you change them. **Test Wrack** (or
`/grimwrack`) runs the sample on the real bar; click again to stop. Combat or
closing settings also stops it.

## What your combat log shows

Checked against a December 2026 combat log of 87 Wrack channels:

- Each DoT keeps its usual tick timing, counted from your cast of it.
- While Wrack runs, one extra tick lands exactly halfway between two usual
  ticks: every 1.5 sec for Corruption and Siphon Life, every 1 sec for Agony.
- When Wrack ends or you stop it, the usual timing just carries on. Stopping
  Wrack never costs a DoT's usual ticks; it only costs the halfway ticks you
  are no longer channelling for.
- Recasting Bane of Agony resets its damage to its first stage (for example
  192 a tick back to 128), so an early Agony recast throws away its strongest
  ticks.

## Reading the Wrack channel bar

| Mark | Looks like | Meaning |
| --- | --- | --- |
| Fill | Bright violet, from now to Wrack's end | The time you have left. It shrinks as you channel. (*Fill shows: Time gone* fills from the start instead.) |
| Time left strip | White strip along the bottom edge | Also the time left, plain on any fill. |
| Playhead | White line | Now. |
| End line | Thick white line | Where Wrack ends. The bar's dark back stops here. |
| Lookahead | Thin grey line past the end | The 1.5 sec just after Wrack ends (*Lookahead*). Bonus ticks due there only count if you are channelling again by then. |
| Last global cooldown | Red strip along the top edge | The last 1.5 sec of Wrack. Brighter once you are in it: there is no room left for another spell. |
| Countdown | Big number past the bar's end | Seconds left in Wrack; red in the last 1.5 sec. *Countdown on* can put it in the middle of the bar or on Wrack's icon instead. |
| Bonus tick | A line in the DoT's colour | Violet for Corruption, green for Siphon Life, yellow-green for Bane of Agony. Landed ticks dim. With *Bonus tick icons* on, each also gets its DoT's icon above, Agony's stage number and a ! for a close call (off by default). |
| Window | A block in the window colour marked FREE (with its seconds left when wide), outlined, drawn over everything else on the bar | No bonus tick lands here for at least one global cooldown. Stop, cast one other spell, restart Wrack inside it: you lose nothing. The window you are in brightens. |
| Gold window | The next window in gold, with a big Shadow Bolt icon over it | Shadow Bolt is instant (Nightfall / Shadow Trance): cast the free Shadow Bolt here. *Nightfall sound* plays a sound as it opens. |
| DoT running out | A red line where the DoT drops, and its icon, in a red frame, over the last window to recast it in | That DoT runs out before Wrack ends. Recast it in that window (or right away, when its icon sits at the playhead), then restart Wrack. |
| Pushback | Ember shading | Channel time a hit took off. |
| Count | `3/7 -1 +1` after the countdown | Bonus ticks landed / due, then in ember the ticks pushback cost, and in amber the ticks due just after the end. |

## Reading the cast bar marks

With *Wrack shows on* set to the cast bar, the same guide draws over the cast
bar (Grimoire's, or EllesmereUI's or the game's when Grimoire's is off). The
bar drains from right to left; a mark sits where the moving edge will be when
that tick happens.

| Mark | Looks like | Meaning |
| --- | --- | --- |
| Wrack's own ticks | Faint white lines | Wrack's 6 ticks. With *Gold last tick* on, the last is gold. |
| Bonus tick lines | A line in the DoT's colour | One per bonus tick still to come. |
| Bane of Agony stage | 1, 2 or 3 over a yellow-green line | The stage of that tick; 3 is worth the most. |
| Close call | Yellow line with **!** | A bonus tick within 0.1 sec of Wrack's end. Don't count on it. |
| +N at the end | Amber `+N` at the end edge | N bonus ticks due in the second after Wrack ends. |
| Window | Shaded, outlined band with a number | As on the channel bar. *Stand out on a similar bar* switches its colour when the bar's fill is close to it. |
| Gold window | Gold band with the Nightfall icon | As on the channel bar. |
| Count | `3/7 -1` right of the bar | Landed / due, and ticks lost to pushback. |

## How to use it

The marks answer one question over and over: **is the next second better
spent channelling Wrack, or on something else?**

1. **Before Wrack: all three DoTs up.** Wrack speeds up Agony, Corruption and
   Siphon Life and hits harder for each one. A low count at the start (0 to 2
   bonus ticks) means a DoT is missing or running out: refresh it first.
2. **Marks ahead: keep channelling.** Each bonus tick is free damage that only
   happens while Wrack runs.
3. **A window: room for one other spell.** Stop, cast one thing (a DoT that's
   running out, Life Tap, your curse), and restart Wrack before the window's
   number runs out. Nothing to cast? Keep channelling.
4. **A DoT running out: break Wrack for it.** Never let a DoT drop to finish
   the channel. Recast it in the window under its red-framed icon, or right away if none is
   left, then restart Wrack. The chip beside Life Tap says the same: a red
   *Break Wrack: recast Corruption*.
5. **Gold window: the free Shadow Bolt.** Cast the instant Shadow Bolt there and
   restart Wrack straight away; it costs no bonus ticks.
6. **The end: recast at once.** Bonus ticks due just after the end (`+N`, or
   past the end line) only count if you are channelling again by then.
7. **Pushback** moves the end in; ticks that fall off it are lost and show in
   the count. Taking many hits, short channels lose less.

Don't recast Bane of Agony early: each recast starts its damage over at the
first stage.

## How Grimoire knows the timing

WoW: Forever hides a mob's auras in a fight, so Grimoire times each DoT from
**your own cast** of it:

| DoT | Ticks every | Lasts |
| --- | --- | --- |
| Bane of Agony | 2 sec | 24 sec |
| Corruption | 3 sec | 18 sec (rank 1: 12 sec, rank 2: 15 sec) |
| Siphon Life | 3 sec | 30 sec |

DoTs are kept per mob (by its GUID), so switching targets and coming back
still shows the right marks.

### Limits

- A resisted, dispelled or immune DoT still shows marks until it would have
  run out, because Grimoire only sees your cast.
- Bane of Agony's stages assume the usual 12 ticks (4 per stage).
- Close calls use a fixed 0.1 second margin; latency and the server's tick
  timing can move a tick across Wrack's end.
- Nightfall is spotted from Shadow Bolt turning instant and from the proc
  glow, since the buff itself is hidden in a fight.
- Timings come from Forever's spell data and combat logs as of December 2026.
  A patch can change them.

## Settings (page Wrack)

| Setting | Profile key | Default |
| --- | --- | --- |
| Wrack shows on | `wrackWhere` (`timeline` = channel bar, `castbar`) | channel bar |
| Bonus tick count | `wrackCount` | on |
| Windows (gaps) | `wrackGaps` | on |
| Nightfall over next window | `wrackNightfall` | on |
| Bane of Agony stages | `wrackAgonyStages` | on |
| Window colour | `cbGapColor` | violet (`9e6bff`) |
| Bonus tick lines (cast bar) | `wrackBonus` | on |
| Stand out on a similar bar (cast bar) | `cbGapAuto` | on |
| Wrack's own ticks (channel bar) | `wtTicks` | on |
| Pushback | `wtPushback` | on |
| Fill shows | `wtFill` (`left`, `gone`) | time left |
| Time left strip | `wtLeftStrip` | on |
| Countdown on / Countdown size | `wtCountdownAt` (`end`, `bar`, `icon`) / `wtCountdownSize` | past the end / 22 |
| DoT running out | `wtExpiring` | on |
| Countdown | `wtCountdown` | on |
| Nightfall sound | `wtNightfallSound` | off |
| Bonus tick icons | `wtTickIcons` | off |
| Icons (above, below, none) | `wtIcons` | above |
| Right to left | `wtReverse` | off |
| Border, Icon size, Lookahead | `wtBorder`, `wtIconSize`, `wtLookahead` | on, 18, 1.5 sec |
| Width and height (only with Grimoire's cast bar off) | `wtMatchCastBar`, `wtWidth`, `wtHeight` | match the cast bar |

Channel tick marks and the gold last tick are on the Cast Bar page
(`castTicks`, `castTicksGold`).

The code: `Wrack/Warlock_Hud_WrackTimeline.lua` (the channel bar),
`SpellFeedback/Warlock_Hud_CastTicks.lua` (timing and the cast bar marks),
`CastBar/Warlock_Hud_CastBar.lua` (the cast bar). Slash commands: `/grimwrack`
(test), `/grimwrack reset` (default place), `/grimticks` (cast bar test).
