# Poke Pets

Pokémon that live on your Omarchy bar. They wander along it behind your
widgets, nap, hop, trip over their own feet, and pick fights when they bump
into each other. Click one to poke it. Choose who's out from the tray, and
watch them arrive and leave by Poké Ball.

![Poke Pets on the Omarchy bar](preview.png)

## Requirements

- Omarchy with the Quickshell-based shell (`omarchy-shell`)
- A Nerd Font in the bar, for the tray button's icon (Omarchy ships one)

Nothing else: no network access, no sudo, no extra packages.

## Install

```bash
omarchy plugin add https://github.com/ddrilling/poke-pets.git --enable
```

When it asks for a section, pick `left` (the default). The Pokémon use the
whole width of the bar wherever this copy sits.

### Add the tray menu

The menu for choosing Pokémon is a second copy of the same widget, placed in
the tray's drawer. Omarchy has no command for putting a widget on the bar
twice, so add it to the `tray` list under `bar.layout` in
`~/.config/omarchy/shell.json`:

```json
"tray": [
  { "id": "ddrill.poke-pets" }
]
```

If the list already has entries, add this one beside them. Without the menu,
the first three Pokémon run on their own and can't be changed or switched off.

## Using it

- **Click a Pokémon** to poke it. It flinches, waking up first if it was asleep.
- **Hover over one** for a second to pet it. It stops walking and does
  something happy: a pose, a nod or a hop. Sleeping Pokémon don't notice.
- **Open the tray and click the Poké Ball button** for the menu:
  - Pick the ball they travel in: Poké Ball, Great Ball, Ultra Ball or
    Master Ball.
  - Tick up to three Pokémon. New ones drop in by ball; ones you untick are
    pulled back into theirs.
  - The switch at the top sends everyone home and stops the plugin. Switch it
    back on and they come back out.

The Pokémon live on the main screen only, and pause while the bar is hidden,
the screen is locked, or a fullscreen window covers the bar.

### What they get up to

Each Pokémon strings together short steps of a few seconds, picking the
next one at random when one ends, and never the same one three times
running:

| | |
|---|---|
| **Walk** | Sets off in a random direction: usually a walk, sometimes a slow stroll, now and then a run. Turns at the edges and sometimes for no reason. Now and then it trips, tumbles or faints. |
| **Stand** | Stands still for a bit. |
| **Look around** | Turns one way, then the other. |
| **Gesture** | Eats, sits, poses, nods, looks up or takes a deep breath, then stands a moment. |
| **Hop** | One to three small hops on the spot. |
| **Sleep** | Naps for 20 seconds to a minute, then wakes up. Rarer than the rest. |

A step needs its animation, so a Pokémon without one (Mega Gengar has no
gestures) just never picks it.

When a walking Pokémon meets another, they fight one time in three. Both
attack and get knocked back; the loser faints and gets back up, the winner
poses or hops. Then they walk off in opposite directions.

A poked Pokémon flinches. One without a flinch looks hurt instead, and one
without either hops.

**Ditto** transforms every few minutes. It wobbles, flashes white and
becomes a random Pokémon from `assets/pokemon/`, which it then moves like,
and changes back the same way after half a minute to a minute and a half.
Ditto becomes normal Pokémon and shiny Ditto becomes shiny ones.

## Pokémon

Included: Bulbasaur, Charmander, Squirtle, Mew, Ditto, Celebi and Shaymin
(Land Forme), each in its normal and shiny colours; Gengar; and shiny Mega
Gengar. Bulbasaur, Charmander and Squirtle are out until you choose
otherwise. Shinies show in the menu with a ★ after their name.

### Adding your own

Every folder at `assets/pokemon/<name>/` with an `AnimData.xml` in it is a Pokémon.
The menu lists them alphabetically by folder name, so each shiny sits right
after its normal form.

1. Find the Pokémon on [PMD SpriteCollab](https://sprites.pmdcollab.org/) and
   download its sprites.
2. Put `AnimData.xml` and the `*-Anim.png` sheets in a new folder, such as
   `assets/pokemon/pikachu/`.
3. Open the menu. It looks for new Pokémon every time it opens.

### Shiny forms

SpriteCollab has shiny sprites for most Pokémon, but its site only offers the
normal ones for download. The shinies are in its
[GitHub repository](https://github.com/PMDCollab/SpriteCollab), under
`sprite/<dex number>/0000/0001/`. For example, Pikachu's shiny walk is
`sprite/0025/0000/0001/Walk-Anim.png`. Put them in a folder named after the
Pokémon with `-shiny` on the end, such as `assets/pokemon/pikachu-shiny/`. A
shiny uses the same `feetOverride` as its normal form.

A Pokémon needs at least `Idle` and `Walk`. Any of the other animations it
uses (`Hop`, `Sleep`, `Wake`, `Cringe`, `Hurt`, `Trip`, `Tumble`, `Faint`,
`Shoot`, `TumbleBack`, `Eat`, `Sit`, `Pose`, `Nod`, `LookUp`, `DeepBreath`,
and `Charge` for Ditto) are skipped when missing.

Pokémon that float, like Mew, sit higher in their frames. If a new one hovers
above the bar or sinks into it, add it to `feetOverride` in
[src/PetsLayer.qml](src/PetsLayer.qml) with how many pixels below the centre
of its frame its feet are. The default is 7.

## Settings

The menu saves its choices in `~/.local/state/poke-pets/`:

| File | |
|---|---|
| `selection.json` | The Pokémon and ball you chose. |
| `off` | Present while the switch is off. |

Delete the folder to go back to the defaults.

To change how they behave, edit the `tunables` at the top of
[src/PetsLayer.qml](src/PetsLayer.qml):

| Setting | Default | |
|---|---|---|
| `maxPets` | `3` | How many Pokémon can be out at once. |
| `defaultPets` | Bulbasaur, Charmander, Squirtle | Who's out before you've chosen in the menu. |
| `fightChance` | `1 / 3` | How often a meeting turns into a fight. |
| `maxHopRise` | `2` | How high a hop rises, in pixels. |
| `cringeHoldMs` | `667` | How long a poked Pokémon flinches. |
| `faintHoldMs` | `2000` | How long a fainted Pokémon stays down. |
| `stepMinMs`, `stepMaxMs` | `3000`, `12000` | How long a step lasts. Raise both for calmer Pokémon, lower them for busier ones. |
| `sleepMinMs`, `sleepMaxMs` | `20000`, `60000` | How long a nap lasts. |
| `stepWeights` | walk 8, stand 2, look 2, gesture 3, hop 1, sleep 0.25 | How likely each step is to come next. Raise `walk` and they wander more. |
| `mishapChance` | `0.15` | How often a walk includes a trip, tumble or faint. |
| `petHoverMs` | `1000` | How long to hover over a Pokémon to pet it. |
| `dittoEveryMinMs`, `dittoEveryMaxMs` | `120000`, `300000` | How long Ditto waits between transforms. |
| `dittoFormMinMs`, `dittoFormMaxMs` | `30000`, `90000` | How long Ditto stays transformed. |
| `debug` | `false` | Log each Pokémon's steps, fights, pets and transforms to the shell's log. |

Saving a file in `src/` reloads it within a second; no shell restart needed.

## How it works

Poke Pets goes on the bar twice. [PokePetsWidget.qml](PokePetsWidget.qml) is
the entry point for both copies: the copy in the tray drawer builds the menu
([src/TrayButton.qml](src/TrayButton.qml)), and any other copy builds the
Pokémon ([src/PetsLayer.qml](src/PetsLayer.qml)).

To draw behind the widgets, the Pokémon layer finds the bar's background and
attaches itself there. They show above the bar's background but beneath every
widget, and only get clicks where no widget covers them. This relies on how
Omarchy builds its bar, not on a plugin API. If an Omarchy update changes
that, the Pokémon stop appearing and the shell logs
`[poke-pets] could not find the bar's gesture area`.

The entry point reads the files in `src/` as text and builds them itself,
which is why they reload on save. Changes to `PokePetsWidget.qml` still need
`omarchy restart shell`. Errors in `src/` show in the shell's log, prefixed
`[poke-pets]`.

## Update

```bash
omarchy plugin update ddrill.poke-pets
```

## Remove

```bash
omarchy plugin remove ddrill.poke-pets
rm -rf ~/.local/state/poke-pets
```

Then take its entry out of the `tray` list in `~/.config/omarchy/shell.json`.

## Credits

- **Pokémon sprites:** [PMD SpriteCollab](https://sprites.pmdcollab.org/) and
  its contributors. See each Pokémon's page there for its artists and terms.
  SpriteCollab's shiny Ditto has only Idle, Walk, Hop, Sleep and Charge; its
  other sheets here are the normal Ditto's, recoloured with the same palette.
  Mega Gengar has only Idle, Walk, Hop, Sleep, Shoot and Hurt, so it doesn't
  trip, faint, eat or sit.
- **Balls:** from
  "[All Pokeball Sprites for throw animation](https://www.deviantart.com/anarlaurendil/art/All-Pokeball-Sprites-for-throw-animation-815730891)"
  by Anarlaurendil, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).
  The full sheet is kept in `assets/pokeballs/`, and each ball is one column
  cut from it. See [assets/pokeballs/CREDITS.txt](assets/pokeballs/CREDITS.txt).

Pokémon is a trademark of Nintendo, Creatures and Game Freak. Poke Pets is a
fan project, not affiliated with or endorsed by them.
