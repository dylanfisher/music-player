# 0635. Each part claims the lead by one measure, and the bass may have it

- **Date:** 2026-12-26
- **Status:** accepted, unseen live

## Context

The owner, on the bass: "i want to make sure it doesn't overwhelm or take over leading where it shouldn't.
director should be smart - is this a bass riff, or appropriate time for bass to lead, etc" (plan entry 36).
Four places each picked a lead by rules of their own, and the bass was a candidate in none.

## Decision

**A claim** (`PartClaims`) is the same product for the voice, a line, the piano, a synth, the bass and the
drums, bar by bar: presence, times motion, times how new that is. Motion is turns a second, a turn being an
event unlike the part's last, read from the bars' figures and the drum hits (ADR 0632). A held note takes none,
nor one struck with a drum, so nothing has to ask whether this is a riff. A whole octave is no turn, since the
tracker slips by one. A drum after another drum counts half: it is one of three where a note is one of twelve.
New means more unlike the bars 1, 2, 4 and 8 back than the part's bars usually are, as no two are heard alike.

**The lead** is the highest claim where a section starts. It holds until the section ends or its claim is under
0.7 of the highest, for at least 4 bars, and a bass gives way to a voice or a line as soon as they are level.
All of it is worked out when the plan is laid, so a seek finds the same leads and a frame only looks them up.

**The bass's lead** (`BassLead`, Bass Lead, default 1). It is an answer of the budget: its notes are held back
like the rest where another leads, and whole where it does, with the others giving way by as much as it
claims. The kick keeps `DrumPresence.budgetShare`. It takes the shape and the place through `LeadVoice`, by
the section's pick alone, and never the hue. Its key is read an octave up, as a bass part is written, since its
lowest notes are off `LiveFeatures.noteKeys`. With no pitch to read it moves its lumps and its wobble only.

| Track | Bass leads | Changes, shortest | Before |
|---|---|---|---|
| Michael Jackson, "Billie Jean" | 15%: 0:15 to 0:29, then where the voice rests | 11, 4 s | never |
| Ed Rush, "Chubrub" | 23%: 0:27, 0:49 and 1:14 | 7, 6 s | never |
| PCB, "Delay Offset" | 22%, in stretches of 12 to 40 s | 23, 2 s | never |
| Harry Hunt, "C U Soon", solo piano | 0% | 9, 2 s | never |

With no bass or drums layer, as below macOS 27, it leads 6, 23, 19 and 0%. At Bass Lead 0 a run is the old one
to the bit.

**The other parts** (`PartLeads`, Part Leads, default 1) lead the budget and the lead voice by the same claims.
A voice leads by its own pitch, not the mix's melody, and over loud drums; a synth's motif may have the hue; the
sweep and the surge count whole where their part leads and the map bears them out; an instrument coming in wanes
as anything new does. What the owner asked for the drums stays: their floor, the lead for one coming in, and the
light of their flash where they are the most present thing. In "Billie Jean" the voice then has the hue half
of the time, where nothing had it for 71%, and the hue's lead changes 32 times instead of 50.

## Alternatives considered

- **The bass's layer over the others' for a lead** — rejected: it would lead most of "Billie Jean".
- **A share of all the motion there is** — rejected: the drums strike most often in nearly every bar.
- **The low band's rises as the bass's rhythm** — rejected: under a Reese it moves by a few hundredths, and
  most rises are the kick's.

## Consequences

- With no map the bass never leads, and the old rules, kept for that and for the levers at 0, choose the rest.
- A Reese, whose movement is in its tone and not its notes, claims less than it is heard to.
- The bass's notes are smaller than before under another part's lead in a quiet part.
