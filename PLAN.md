# Plan: make the Pokémon do more

Today each Pokémon picks one of four modes once a minute
(`pickMode` in [src/PetsLayer.qml](src/PetsLayer.qml)): walk 40%, idle 30%,
sleep 15%, hop 15%. Three of those four keep it in one place, and each lasts a
full minute, so a Pokémon often stands still for several minutes.

Limits that apply throughout:

- The bar is 26 px tall at the top of the screen. Nothing can be drawn above
  it, so no speech bubbles or effects over a Pokémon's head.
- A Pokémon can only play the animations its folder has. Every new behaviour
  needs a fallback for when one is missing (Mega Gengar has only Idle, Walk,
  Hop, Sleep and Shoot).
- Never change the files in `assets/`; anything derived from them is written
  somewhere new.
- Files in `src/` reload on save; check each step on the live bar.

## 1. Short, random steps

Replace the single 60-second mode with short steps chained one after another.
When a step ends, the next one is picked at random, so a Pokémon never runs a
fixed routine.

- **Steps:** walk, stand, look around (turn one way, then the other), sit,
  eat, pose, nod, look up, hop, and sleep. Each step's animation comes from
  the Pokémon's sheets; a step whose animation is missing is never picked.
- **Random length:** each step lasts a random time between `stepMinMs` and
  `stepMaxMs` (start with 3 and 12 seconds). Sleep is the exception: 20–60 s.
- **Random choice, weighted:** the next step is a weighted pick, with walk
  most likely, so they spend more time moving than today. Sleep is picked
  rarely, because each nap lasts so much longer than other steps. The same step
  doesn't repeat more than twice in a row.
- **Random walks:** each walk goes a random distance in a random direction at
  a random speed: usually a normal walk, sometimes a slow stroll, now and then
  a short run (Walk played faster and moved faster).
- **Settings:** step lengths and weights go in the tunables block at the top
  of `PetsLayer.qml`, next to `maxPets`, and in the README's settings table.
  Editing them makes the Pokémon calmer or busier without touching the logic.

Fights, being poked, trips, tumbles and faints keep working as they do now:
they interrupt the current step, and a new step is picked when they finish.

Done when: watching the bar for two minutes, every Pokémon moves along it at
least once, none stands still for more than about 20 seconds unless asleep,
and no two runs look the same.

## 2. A poke always does something

Clicking a Pokémon plays Cringe. When it has no Cringe, play Hurt; with no
Hurt either, play Hop. Hurt isn't downloaded yet: add it to the list of
animations the fetch script gets and fetch it for every Pokémon that has it.

Done when: poking Mega Gengar visibly reacts.

## 3. Fights with a winner

Today both Pokémon attack, get knocked back and walk off. Instead, one is
picked at random to win:

- **Loser:** knocked back, then Faint (falling back to Tumble, then Cringe),
  stays down for `faintHoldMs`, then Wake.
- **Winner:** knocked back less, then celebrates: Pose or Hop (falling back
  to Idle).

Done when: two Pokémon fight and you can tell who won.

## 4. Pet them

Hover the pointer over a Pokémon and keep it there for about a second: it
stops what it's doing and plays a happy animation (Pose, Nod or Hop,
whichever it has), then carries on. It does this once per hover, so leaving
the pointer on it doesn't loop. A sleeping Pokémon doesn't react, so petting
never wakes one (a click still does).

Done when: hovering over each Pokémon makes it react, and moving the pointer
away and back makes it react again.

## 5. Ditto transforms

Now and then (every 2–5 minutes, as a tunable), Ditto transforms:

- It plays its Charge animation (its "transform" wobble), flashes white,
  and becomes a random Pokémon from `assets/pokemon/`, whether or not it's on
  the bar. It looks exactly like that Pokémon, as Transform does in the
  games, and moves like it (its walk, its animations, its height).
- Ditto picks only normal forms; shiny Ditto picks only shiny forms.
- After a random 30–90 seconds it flashes again, turns back and wobbles.
- No new sprites are needed: it borrows the other Pokémon's own sheets.

Done when: both Dittos transform into random Pokémon of the right kind and
turn back.

## Order

1, 2 and 3 first: they change the core loop, and 4 and 5 rely on it to
interrupt and resume steps cleanly. Then 4, then 5, which needs the most
experimenting.

## Set aside for now

From the brainstorm, not chosen this round: walking to a target spot,
using Twirl/Rotate/Attack and the other unused animations, reacting to the
desktop (idle, time of day, workspaces, music, battery, notifications),
temperaments, Gengar fading and Mew/Celebi teleporting, greetings, follow the
leader, nap piles, pick up and drop, feeding, random shinies, ball hops and
friendship.
