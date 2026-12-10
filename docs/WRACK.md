# The Wrack guide

Wrack is a WoW: Forever warlock channel. While you channel it on a mob, your
own Corruption, Siphon Life and Bane of Agony on that mob tick once more
halfway between their usual ticks. Those extra hits are Wrack's **bonus
ticks**, and most of Wrack's value is in them.

The bonus ticks are easy to waste. If Wrack ends just before a bonus tick, or
pushback cuts it short, the tick never happens. If you recast Wrack too early,
you cut off the ticks you were waiting for. Grimoire's Wrack guide draws every
bonus tick on the cast bar while you channel, so you can see when to keep
channelling, when to recast and when you have time for something else.

The guide is on Grimoire's own cast bar. If you turn that bar off, the same
marks go on EllesmereUI's cast bar or the game's. Settings: Grimoire settings,
page **Cast Bar**, sections *Channel ticks* and *Wrack guide*.

## Reading the bar

Wrack is a channel, so the bar drains from right to left. A mark sits where the
bar's moving edge will be when that tick happens. Everything to the left of
the edge is still to come.

| Mark | Looks like | Meaning |
| --- | --- | --- |
| Wrack's own ticks | Faint white lines | Wrack's 6 ticks over its 6 seconds. With *Gold last tick* on, the last tick before the end is wider and gold. Once you are past it, stopping or recasting loses nothing from Wrack itself. |
| Bonus ticks | A line in the DoT's colour | One line per bonus tick: violet for Corruption, green for Siphon Life, yellow-green for Bane of Agony. Bright while still due, dim once it has landed. |
| Bane of Agony stage | A small 1, 2 or 3 over a yellow-green line | Bane of Agony hits harder as it runs. The number is the stage of that bonus tick, so a 3 is worth the most. |
| Close call | A yellow line with **!** | A bonus tick within 0.1 seconds of Wrack's end, before or after. The server's timing decides whether it lands, so don't count on it. |
| Past the end | A dark stub past the bar's end | Bonus ticks due in the second after Wrack ends. They are lost unless you are channelling Wrack again by then. |
| Gaps | A violet band with a number | A stretch of at least one global cooldown (1.5 sec) with no bonus tick. It is time for another spell without losing a bonus tick. The number is the seconds left until the tick that closes the gap, and the band fades towards that tick. Wrack's own first global cooldown never counts as a gap. |
| Nightfall | Gold gap with the Nightfall icon above it | Shadow Bolt is instant (Nightfall / Shadow Trance). Its icon sits over the next gap, which turns gold: that is where the free Shadow Bolt fits. |
| Count | `3/7` to the right of the bar, maybe with an orange `-1` | Bonus ticks landed / bonus ticks due by Wrack's end. The orange number is how many pushback has cost this channel. |

The settings page shows all of this in its preview, a still Wrack 2.4 seconds
in. **Test Wrack** (or `/grimticks`) runs a live 6 second sample on the cast
bar with a pushback hit 3.5 seconds in, so you can watch the marks move and the
count lose a tick.

## How to play it

- Keep channelling while bright bonus ticks are still to the left of the
  bar's edge.
- A yellow **!** at the end is a coin flip. A stub past the end means a quick
  recast of Wrack saves those ticks.
- Spend gaps on other casts: a Shadow Bolt, a DoT refresh, Life Tap. When the
  gap turns gold, it is the spot for the instant Nightfall Shadow Bolt.
- Pushback moves Wrack's end in. The marks shift with the shorter bar, and
  ticks the channel no longer reaches drop off. The orange count tells you
  what it cost.
- Wrack only adds bonus ticks for your DoTs that are on that mob, so get them
  up before you start channelling.

## How Grimoire knows the timing

WoW: Forever hides a mob's auras in a fight, so Grimoire can't read your DoTs
off the mob. It times each DoT from **your own cast** of it instead:

| DoT | Ticks every | Lasts |
| --- | --- | --- |
| Bane of Agony | 2 sec | 24 sec |
| Corruption | 3 sec | 18 sec (rank 1: 12 sec, rank 2: 15 sec) |
| Siphon Life | 3 sec | 30 sec |

A DoT ticks every *n* seconds from the moment your cast lands, and Wrack's
bonus tick comes halfway between two of those ticks. Casting the DoT again
starts its timing over. DoTs are kept per mob (by its GUID), so switching
targets and coming back still shows the right marks. Wrack itself has 6 ticks
over 6 seconds, and pushback takes time off its end.

### Limits

- A resisted, dispelled or immune DoT still shows marks until it would have
  run out, because Grimoire only sees your cast.
- Bane of Agony's stages assume the usual 12 ticks (4 per stage).
- Close calls use a fixed 0.1 second margin. Your latency and the server's
  tick timing can move a tick across Wrack's end either way.
- Nightfall is spotted from Shadow Bolt turning instant and from the proc
  glow, since the buff itself is hidden in a fight.
- Tick counts and timings come from Forever's spell data as known in December
  2026. A patch can change them.

## Settings

| Setting | Profile key | Default |
| --- | --- | --- |
| Channel tick marks (and its colour) | `castTicks` (`cbTickColor`) | on |
| Gold last tick (and its colour) | `castTicksGold` (`cbLastTickColor`) | on |
| Wrack bonus ticks | `wrackBonus` | on |
| Wrack gaps | `wrackGaps` | on |
| Nightfall over next gap | `wrackNightfall` | on |
| Bonus tick count | `wrackCount` | on |
| Bane of Agony stages | `wrackAgonyStages` | on |

The code is in `SpellFeedback/Warlock_Hud_CastTicks.lua`. The cast bar it
draws on is `CastBar/Warlock_Hud_CastBar.lua`.
