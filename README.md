# LODE

The Lich Omnibus Display Environment: GemStone IV in one Lich window. Story
and command line, vitals, injuries, hands, room and compass, players and
creatures with status icons, buffs and debuffs with timers, speech, thoughts,
bonuses, treasure and the map. Every part can be moved, resized or hidden. Run
it beside your usual frontend, or as the only window.

LODE was called UberSuite while it was written.

## Installing

LODE needs Lich 5.28.0 or later. In the game:

```
;lich5-update --add-gem=elanthia-online/lode
;lode
```

Lich then keeps it up to date: a new version is installed at login. Restart
LODE to use it.

To install by hand, download `lich-lode-<version>.gem` from
[Releases](https://github.com/elanthia-online/lode/releases), then, from the
folder it is in:

```
gem install ./lich-lode-<version>.gem
lode install
```

`lode install` finds Lich by itself, or takes `--lich-dir <path>`. `lode doctor`
shows what is installed and where. `lode uninstall` takes the script out again
and leaves your settings.

Installing replaces `scripts/lode.lic` and the files in `scripts/lode/`. If you
had changed one, your copy is kept in `data/lode/replaced/`.

An install that cannot finish leaves the version you had as it was, and Lich
tries again at the next login. A Lich started with its own `--scripts` or
`--data` folder gets LODE in those folders when Lich does the installing; by
hand, `lode install` uses `scripts/` and `data/` under the Lich folder.

## Using it

- `;lode` opens the window, `;lode help` lists the commands.
- Right-click a part for its menu. CUSTOMIZE LAYOUT moves and resizes them.
- `;lode frontend install` adds LODE to the Frontends tab of the Lich launcher,
  so it can be the only window. Closing it then logs the character out.
- `*lode help` lists the commands typed in the game window: timers, story
  filters, the screen reader, inventory search and more.
- Without a mouse: Alt+K steps through every button and row by keyboard. While
  it is on, Alt and the letter shown on a module goes straight there. `*lode
  simple` shows everything as text and plain buttons in one column.
- The toolbar shows statuses and hotbars as TEXT or ART, in FULL COLOR or
  GRAYSCALE. The pictures are in `scripts/lode/pictures/`; your own doll and
  all the grayscale pictures are made from LODE's own files on first run.
- The creature pictures for BATTLE are a download of their own: GET PICTURES in
  its heading. Your own go in Lich's `data/lode/creatures/`, named as the
  creature (`cave_troll.png`).
- More pictures for hotbar buttons of your own are a download too: Get the Custom
  Hotbars pictures, in Choose Art. Your own go in Lich's
  `data/lode/custom_hotbars/`: PNGs with small letters, digits, `_` and `-` in
  the file name, 1024 pixels a side at most. `travel--old_map.png` stands under
  the heading TRAVEL.
- For BATTLE's group row, each LODE keeps its character's health in a small file
  on this computer (`data/<game>/lode_group/`) while someone else is in the room,
  and deletes it when it stops. Your other characters here read it; nothing is
  sent anywhere.
- TRACK over the map shows all your characters on this computer on it. GROUP also
  keeps a group of them together: who is left behind pauses its
  scripts, walks back to the leader, whose group opens (GROUP OPEN), and joins again, with a warning over the map
  and a sound until it has. In town it waits until both have stood still for
  30 seconds. LEAVE the group first to go off alone. It is one switch for all of them, and off at first.
  Each LODE then keeps its room in a small file here (`data/<game>/lode_track/`),
  and deletes it when it stops (one that is on the way back keeps it, to go on
  after a restart); nothing is sent anywhere.

## Disclaimer

LODE is a free, independently developed fan project for GemStone IV. It is not
affiliated with, endorsed by, sponsored by, or officially supported by
Simutronics Corporation.

GemStone® is a registered trademark of Simutronics Corporation. GemStone IV is
© 1987–2026 Simutronics Corporation. All rights reserved.

All artwork created for LODE is AI-generated under human creative direction and
inspired by the world, creatures, races, professions, spells, and combat
mechanics of GemStone IV. These illustrations are unofficial artistic
interpretations and do not represent official game artwork.

All trademarks, copyrighted materials, and intellectual property remain the
property of their respective owners.

## Working on it

`scripts/lode.lic` starts the files in `scripts/lode/`, in the order listed in
`scripts/lode/load.rb`. The specs use Lich's own WebUI code:

```
bundle install
LICH5_PATH=/path/to/lich-5 bundle exec rspec
bundle exec rubocop
bundle exec rake gem
```

To release, change `VERSION` in `scripts/lode/version.rb` and the header of
`scripts/lode.lic`, then push a tag of the same number, such as `v1.0.0`. A tag
such as `v1.1.0.beta1` makes a pre-release, which Lich does not offer to players.
