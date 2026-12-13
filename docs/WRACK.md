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
| Wrack's own ticks | Faint white lines | Wrack's 6 ticks over its 6 seconds; ticks already passed drop off. With *Gold last tick* on, the last tick before the end is wider and gold. Once you are past it, stopping or recasting loses nothing from Wrack itself. |
| Bonus ticks | A line in the DoT's colour | One line per bonus tick: violet for Corruption, green for Siphon Life, yellow-green for Bane of Agony. Each one disappears once it has landed, so every line you see is still to come. |
| Bane of Agony stage | A small 1, 2 or 3 over a yellow-green line | Bane of Agony hits harder as it runs. The number is the stage of that bonus tick, so a 3 is worth the most. |
| Close call | A yellow line with **!** | A bonus tick within 0.1 seconds of Wrack's end, before or after. The server's timing decides whether it lands, so don't count on it. |
| +N at the end | An amber `+N` in a dark tag at the bar's end edge | N bonus ticks are due in the second after Wrack ends. They are lost unless you are channelling Wrack again by then. |
| Shaded gap | A shaded band with a number (violet unless you pick another colour) | No bonus tick lands here for at least one global cooldown (the 1.5 sec lockout after a spell). You can stop channelling, cast one other spell, and restart Wrack without losing a bonus tick. The number is how many seconds the window has left, and the band fades towards the tick that closes it. Wrack's own first global cooldown never counts as a gap. |
| Gold gap | The next gap turns gold, with the Nightfall icon above it | Shadow Bolt is instant (Nightfall / Shadow Trance). That gold gap is where to cast the free Shadow Bolt. |

**On a purple cast bar:** the gap colour is a setting (*Gap colour*, Wrack
guide section). With *Stand out on a similar bar* on (the default), a gap
whose colour is close to the bar's fill switches by itself to whichever of
cyan, white, orange or green stands out most, so violet gaps never vanish on a
violet bar. Bonus tick marks also get a thin dark edge, so a violet
Corruption mark still shows on a violet fill.
| Count | `3/7` to the right of the bar, maybe with an orange `-1` | Bonus ticks landed / bonus ticks due by Wrack's end. The orange number is how many pushback has cost this channel. |

The settings page shows all of this in its preview, a still Wrack 2.4 seconds
in. **Test Wrack** (or `/grimticks`) runs a live 6 second sample on the cast
bar with a pushback hit 3.5 seconds in, so you can watch the marks move and the
count lose a tick.

## How to use it

The marks answer one question over and over: **is the next second better spent
channelling Wrack, or on something else?** Wrack doubles how fast your three
DoTs tick, and each of those DoTs also makes Wrack itself hit harder (Soul
Siphon, 12% per DoT in the Wrack build). So Wrack is worth the most when all
three DoTs are up and bonus ticks are coming. Shadow Bolt, a DoT refresh or a
Life Tap are worth more when nothing is coming.

### 1. Before you start Wrack

- Get Bane of Agony, Corruption and Siphon Life on the mob first. With one
  DoT up, Wrack has little to speed up; with all three it has the most.
- Start Wrack on the mob that has your DoTs. Bonus ticks only happen on the
  channel's target, and Grimoire only draws them for that mob.
- Check the count the moment Wrack starts: `+7` means 7 bonus ticks are due
  in this channel. A low number (0 to 2) means a DoT is missing or about to
  run out: you are usually better off refreshing it first.
- Don't start Wrack on a mob that will die in the next few seconds, or while
  you'll have to move: the bonus ticks you see won't happen.

### 2. While you channel

- **Bright marks still ahead (left of the edge): keep channelling.** Each one
  is free damage that only happens while Wrack is running.
- **A shaded gap ahead: room for one other spell.** No bonus tick lands in
  that stretch. You can stop channelling, cast one other spell (Shadow Bolt,
  a DoT that's running out, Life Tap, your curse), and restart Wrack before
  the number in the band runs out, without losing a bonus tick. Nothing else
  to cast? Just keep channelling: Wrack's own ticks still hit.
- **The gap turns gold with the Nightfall icon:** you have an instant Shadow
  Bolt. Stop channelling inside the gold gap, cast it, and restart Wrack
  straight away. It costs you no bonus ticks.
- **Wrack's gold last tick:** once the edge has passed it, Wrack itself has
  nothing left to give. Only bonus marks still ahead keep it worth holding.

### 3. Near the end

- **An amber `+N` at the end edge** means N bonus ticks are due in the
  second after Wrack ends. Recast Wrack as soon as it ends (or a moment before) and you keep
  them. If you do something else instead, they're gone.
- **A yellow `!` mark** lands within 0.1 sec of the end. It's a coin flip. If
  it's the only thing left, recasting Wrack right away turns it into a sure
  tick in the new channel.
- **No marks left and no `+N`:** the channel has nothing more to give.
  Refresh DoTs, use procs or tap, then start the next Wrack.

### 4. Pushback and the count

- Getting hit moves Wrack's end in. Marks that fall off the end are lost, and
  the count shows them in orange (`5/7 -2`).
- If you're taking a lot of hits, short channels lose less: recast after the
  last bonus tick you can still reach instead of hoping to finish.
- At the end of a channel, `landed/due` equal means you got every bonus tick
  that channel offered.

### A Wrack cycle, step by step

1. Agony, Corruption and Siphon Life up on the target (curse too).
2. Start Wrack. The count shows how many bonus ticks are coming.
3. Channel through bright marks. In a shaded gap, cast one other spell if
   something needs it (gold gap: the Nightfall Shadow Bolt), then restart
   Wrack before the gap's number runs out.
4. As the end nears, look for a `+N` or a `!`: recast at once to keep them.
5. When a DoT is about to run out, refresh it in a gap or between channels,
   not by cutting off bright marks.
6. Mana low: Life Tap at the end of a channel or in a gap, not mid-marks.

Guides for Forever describe cutting a Wrack short as cheap, and say a recast
keeps the DoTs' remaining ticks. The marks show what a cut costs on top of
that: the bonus ticks you skip. See for example the
[Warcraft Tavern](https://www.warcrafttavern.com/forever/guides/affliction-warlock/)
and [ConquestCapped](https://conquestcapped.com/guides/wow-forever/wow-forever-affliction-warlock-guide/)
Affliction guides.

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
| Gap colour | `cbGapColor` | violet (`9e6bff`) |
| Stand out on a similar bar | `cbGapAuto` | on |
| Nightfall over next gap | `wrackNightfall` | on |
| Bonus tick count | `wrackCount` | on |
| Bane of Agony stages | `wrackAgonyStages` | on |

The code is in `SpellFeedback/Warlock_Hud_CastTicks.lua`. The cast bar it
draws on is `CastBar/Warlock_Hud_CastBar.lua`.

## The Wrack channel bar

Grimoire has a Wrack channel bar: a bar just for Wrack. While you channel Wrack it takes the cast bar's place, then the cast bar comes back. Set it up in Grimoire settings, Wrack. "Wrack shows on" picks the Wrack channel bar (the default) or marks on the cast bar instead. It is placed and sized with the cast bar; with Grimoire's cast bar off, move it with `/grim move` or Edit Mode. `/grimwrack` runs a sample over and over, with a pushback hit 3.5 sec in. `/grimwrack reset` puts it back in its default place.

- The fill runs from Wrack's start to now. The white playhead is now, and the white end line is where Wrack ends.
- Each bonus tick is a mark in its DoT's colour, with the DoT's icon above it. Bane of Agony's icon shows its stage. Ticks that have landed dim. Ticks close together take a second row of icons.
- A shaded window is a stretch of at least one global cooldown with no bonus tick. Stop, cast one thing and restart Wrack inside it, and you lose nothing. The window you are in gets brighter and counts down.
- With Nightfall up, the next window turns gold and the Shadow Bolt icon marks where it opens. The Nightfall sound setting plays a sound as that window opens.
- Past the end line, dimmed, the bar runs on for the lookahead (1.5 sec by default). The ticks there are due just after Wrack ends, and only count if you are channelling again by then.
- Ember shading is channel time a pushback hit took away.
- The numbers next to the bar are bonus ticks landed / due, then in ember the ticks pushback cost, and in amber the ticks due after the end.
