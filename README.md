# shadow snapshot

a platformer where the level is made of real shadows on your wall.

<table>
<tr>
<td rowspan="2"><img src="docs/main.jpg" width="370" alt="the game projected on a wall. a small pixel character runs along the shadows of toy blocks, books and a robot on a turntable."></td>
<td><img src="docs/snapshot.gif" width="396" alt="one block, frozen three times, makes a staircase"></td>
</tr>
<tr>
<td><img src="docs/title.png" width="396" alt="title card: gazi's cave, a shadow play"></td>
</tr>
</table>

put things in front of a projector. their shadows become the ground. press a button and the shadow freezes into a platform that stays after you take the object away.

*in the clip: red = a shadow, purple = a frozen one.*

## try it on your computer

no projector needed. you paint the shadows with your mouse. to use real ones, [go here](#play-it-with-real-shadows).

1. get [godot 4.7](https://godotengine.org/download) (the standard version)
2. download this repo
3. in godot, click **import** and pick `project.godot`
4. press the play button, top right
5. press **m** to go to the levels
6. press **tab**, then drag the mouse to paint a shadow
7. press **f** to freeze it, then jump on

## play it with real shadows

this is the real way to play. the projector shows the game on your wall, and your objects cast the shadows you jump on.

![side view: projector, then objects, then wall, with the webcam up high looking at the wall](docs/setup.svg)

**what you need**

- a projector
- a webcam, and something tall to hold it
- a plain white wall and a dark room
- objects: blocks, toys, mugs, your hands
- a turntable, if you want the shadows to move
- a game controller, if you have one
- [touchdesigner](https://derivative.ca/download) (the free version works)

**set up the room**

1. put the projector 5–8 ft from the wall
2. put the objects 1–2 ft in front of the projector. closer to the projector = bigger shadows.
3. put the webcam up high, near a top corner of the picture and 1–2 ft out from the wall. it should see the whole picture, with no objects in the way.
4. turn off the lights

**connect it**

1. plug in the projector as a second screen (extended, not mirrored)
2. run the game in godot. it opens full screen on the projector.
3. open `touchdesigner/shadow_snapshot.toe`
4. click `videodevin1` and pick your webcam. logitech ones get picked for you.

when it's connected, the "no camera" message in the game goes away.

**line it up**

1. press **c** in the game. four white squares show up on the wall.
2. in touchdesigner, open **dialogs > textport and dats** and run:

   ```python
   exec(open(project.folder + '/calibrate.py').read())
   ```

3. press **c** again
4. press **tab**. the red should sit right on top of the real shadows. press **tab** again to hide it.
5. save in touchdesigner

<p><img src="docs/calibrate.jpg" width="480" alt="the four white squares on the wall, seen by the webcam"></p>

**play**

- the game starts in ride mode. spin the turntable and ride the shadows.
- press **m** for the levels. hold a block in the light, press **f**, and take the block away. the platform stays.

**if something's off**

| problem | fix |
| --- | --- |
| it still says "no camera" | make sure touchdesigner is open and only one copy of the game is running |
| the red doesn't match the shadows | something moved. line it up again. |
| shadows have holes | raise `RATIO` in the `shadow_sender` node to 0.65 |
| the empty wall counts as shadow | make the room darker, or lower `RATIO` to 0.45 |

## controls

| | keyboard | controller |
| --- | --- | --- |
| move | a d / arrows | left stick / d-pad |
| jump | space | bottom button |
| freeze shadows | f | left button / r |
| get snapshots back | r | top button |
| switch mode | m | l |
| next level | n | |
| see what's solid | tab | select |
| calibrate | c | start |
| full screen | f11 | |

there are two modes:

- **ride**: the game starts here. ride the moving shadows and grab as many sunbeams as you can in 60 seconds. don't touch the rock when the cave closes. this one needs shadows to stand on, so it's best with the real setup.
- **levels**: five small puzzles with a few snapshots each, then free play.

<table>
<tr>
<td><img src="docs/ride.png" width="383" alt="ride mode, with the cave closing in"></td>
<td><img src="docs/character.png" width="383" alt="character sheet with poses and colors"></td>
</tr>
<tr>
<td align="center">ride mode, as the cave closes</td>
<td align="center">the character sheet (press <b>4</b>)</td>
</tr>
</table>

## how it works

webcam → touchdesigner → godot

touchdesigner straightens the webcam picture, shrinks it to 160 × 90, and marks the dark cells. godot turns those cells into ground.

## make it yours

**add a level.** add one to `LEVELS` at the top of `scripts/main.gd`:

```gdscript
{"name": "my level", "snaps": 2, "floor": true, "spawn": Vector2(120, 900),
	"coins": [Vector2(600, 800), Vector2(1200, 500)]},
```

`snaps` is how many snapshots you get. positions go from (0, 0) at the top left to (1920, 1080) at the bottom right.

**change other things.**

| to change | open |
| --- | --- |
| speed, jump, gravity | `scripts/player.gd` |
| the character | `PALETTE` and the `_draw` functions in `scripts/player.gd` |
| the cave and its colors | `scripts/stage.gd` |
| round length, sunbeams, the closing cave | the numbers at the top of `scripts/main.gd` |
| how dark counts as a shadow | `RATIO` in the `shadow_sender` node in touchdesigner |

one rule: keep your colors bright. the webcam sees dark colors as shadows.

**use something other than touchdesigner.** send 1,800 bytes to `127.0.0.1:9001` over udp, once per frame. that's 160 × 90 bits, top row first, 1 = shadow. `tools/mock_shadows.py` is a tiny example. run it while the game is open:

```
python3 tools/mock_shadows.py
```

## test it

```
godot --headless --path . --import
python3 tools/mock_shadows.py --seconds 20 &
godot --headless --path . --fixed-fps 60 -s tests/selftest.gd
```

## credits

made by gazi. the font is pixelify sans, under the [open font license](fonts/OFL.txt).
