# The text a reply is typed after

A terminal's line editor draws the line from its first column, so the
machine gives the reader the text already on that line: the prompt, and what
was printed before it with no new line.  Each `|` line is one reply's.

## The screen's cells

### INPUT's prompt

```x
(do (%gw-typed-input "10 INPUT \"NAME\";N$\nRUN" (list "BOB")) (%basic-shown-before-replies))
```
---
```output
10 INPUT "NAME";N$
RUN
NAME? BOB
Ok
|NAME? |
```

### text printed before it on the line

```x
(do (%gw-typed-input "10 PRINT \"A\";:INPUT N$\nRUN" (list "BOB")) (%basic-shown-before-replies))
```
---
```output
10 PRINT "A";:INPUT N$
RUN
A? BOB
Ok
|A? |
```

### LINE INPUT, and one with no prompt

```x
(do (%gw-typed-input "10 LINE INPUT \"L:\";A$:LINE INPUT B$\nRUN" (list "X" "Y")) (%basic-shown-before-replies))
```
---
```output
10 LINE INPUT "L:";A$:LINE INPUT B$
RUN
L:X
Y
Ok
|L:|
||
```

## A machine with no screen

### INPUT's prompt, and the one for more items

```x
(do (%basic-typed-input "10 INPUT \"NUM\";A,B\nRUN" (list "1" "2")) (%basic-shown-before-replies))
```
---
```output
10 INPUT "NUM";A,B
RUN
NUM? 1
?? 2

OK
|NUM? |
|?? |
```

### what was printed since the last new line, and no more

```x
(do (%basic-typed-input "10 PRINT \"A\":PRINT \"B\";:INPUT N$\nRUN" (list "X")) (%basic-shown-before-replies))
```
---
```output
10 PRINT "A":PRINT "B";:INPUT N$
RUN
A
B? X

OK
|B? |
```
