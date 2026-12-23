# GW-BASIC: BEEP and SOUND

GW-BASIC sends each note to the OEM's DONOTE, which is not in the
source: a frequency in hertz and a duration in 22nds of a clock tick.
Here the machine keeps the notes it sends, which are shown a line each:
the voice, 0 for the foreground, the frequency and the duration.  A
machine with no sound of its own sends the terminal a bell for BEEP.
BEEP is 800 hertz for 100 (BEEPS).  SOUND F,D takes F as an integer, at
least 37 and taken as 16 bits without a sign, Overflow outside -32768
to 32767, and D in clock ticks, made 22 a tick and rounded, 65535 at
most; a D of 65536 or more is an Illegal function call, and a D of 0
stops the sound and empties the queue (SOUNDS, SNDRST).  CLEAR, and so
RUN and a line entered, empties it too (SNDINI).

## the notes

### BEEP, and SOUND's ticks made 22 a tick

```x
(do (%gw-typed "BEEP\nSOUND 440,18.2\nSOUND 1000,1\nSOUND -1,2\nSOUND 37,0.5\nSOUND 100,-1")
    (%gw-notes-shown)
    ())
```
---
```output
BEEP
<BEL>Ok
SOUND 440,18.2
Ok
SOUND 1000,1
Ok
SOUND -1,2
Ok
SOUND 37,0.5
Ok
SOUND 100,-1
Ok
0 800 100
0 440 400
0 1000 22
0 65535 44
0 37 11
0 100 65514
```

### a duration past 65535 ticks made 65535

```x
(do (%gw-typed "SOUND 500,3000\nSOUND 600,65535")
    (%gw-notes-shown)
    ())
```
---
```output
SOUND 500,3000
Ok
SOUND 600,65535
Ok
0 500 65535
0 600 65535
```

### a duration of 0 empties the queue, and so does a line entered

```x
(do (%gw-typed "SOUND 500,1\nSOUND 500,0\nSOUND 600,1")
    (%gw-notes-shown)
    (%gw-typed "SOUND 800,1\n10 SOUND 700,1\nRUN")
    (%gw-notes-shown)
    ())
```
---
```output
SOUND 500,1
Ok
SOUND 500,0
Ok
SOUND 600,1
Ok
0 600 22
SOUND 800,1
Ok
10 SOUND 700,1
RUN
Ok
0 700 22
```

## errors

### out of range, missing and extra parameters

```x
(do (%gw-typed "SOUND 36,1\nSOUND 40000,1\nSOUND 100,65536\nSOUND 100\nSOUND 100,1,2\nSOUND \"A\",1\nBEEP 1")
    ())
```
---
```output
SOUND 36,1
Illegal function call
Ok
SOUND 40000,1
Overflow
Ok
SOUND 100,65536
Illegal function call
Ok
SOUND 100
Syntax error
Ok
SOUND 100,1,2
Syntax error
Ok
SOUND "A",1
Type mismatch
Ok
BEEP 1
Syntax error
Ok
```
