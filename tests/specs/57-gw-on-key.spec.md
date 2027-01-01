# GW-BASIC: INKEY$, KEY(N) and ON KEY(N) GOSUB

The keyboard while a program runs.  INKEY$ reads a key if one has been
pressed (GIOKYB.ASM).  KEY(N) ON traps key N, 1 to 10 the function keys
and 11 to 14 the cursor's up, left, right and down (TRPKTB): pressing it
runs the routine ON KEY(N) GOSUB names, once the statement running is done
(GOTRP).

NEWSTT's order between two statements: a trap that is due is taken, then
the keys pressed since are looked at, then the next statement runs.  The
keys each test gives are what each look finds, () for no key; a look goes
on until it finds none.

## INKEY$

### a key's character, or nothing

```x
(%gw-typed-pressing "PRINT INKEY$;\"|\";INKEY$;\"|\"" (list 97 ()))
```
---
```output
PRINT INKEY$;"|";INKEY$;"|"
a||
Ok
```

### waiting for a key

```x
(%gw-typed-pressing "10 A$=INKEY$:IF A$=\"\" THEN 10\n20 PRINT LEN(A$);ASC(A$):IF ASC(A$)<>27 THEN 10\nRUN"
  (list () 97 () () 13 8 27))
```
---
```output
10 A$=INKEY$:IF A$="" THEN 10
20 PRINT LEN(A$);ASC(A$):IF ASC(A$)<>27 THEN 10
RUN
 1  97 
 1  13 
 1  8 
 1  27 
Ok
```

### a function key's text a character a time; a zero byte and a code for a key with none

F11 has no code and is passed over.

```x
(%gw-typed-pressing "10 KEY 1,\"AB\":KEY 2,\"\"\n20 FOR I=1 TO 6:A$=INKEY$:PRINT LEN(A$);\n30 IF LEN(A$) THEN PRINT ASC(A$);ASC(RIGHT$(A$,1));\n40 PRINT:NEXT\nRUN"
  (list 'f1 'f2 'up 'home 'f11 ()))
```
---
```output
10 KEY 1,"AB":KEY 2,""
20 FOR I=1 TO 6:A$=INKEY$:PRINT LEN(A$);
30 IF LEN(A$) THEN PRINT ASC(A$);ASC(RIGHT$(A$,1));
40 PRINT:NEXT
RUN
 1  65  65 
 1  66  66 
 2  0  60 
 2  0  72 
 2  0  71 
 0 
Ok
```

## ON KEY(N) GOSUB

### the routine runs after the statement, and RETURN goes on from there

```x
(%gw-typed-pressing "10 ON KEY(1) GOSUB 100:KEY(1) ON\n20 PRINT \"A\":PRINT \"B\"\n30 END\n100 PRINT \"KEY\":RETURN\nRUN"
  (list 'f1 ()))
```
---
```output
10 ON KEY(1) GOSUB 100:KEY(1) ON
20 PRINT "A":PRINT "B"
30 END
100 PRINT "KEY":RETURN
RUN
A
KEY
B
Ok
```

### pressed again in its own routine, it runs again after RETURN

The trap is stopped while its routine runs, and RETURN lets it go on.

```x
(%gw-typed-pressing "10 ON KEY(1) GOSUB 100:KEY(1) ON\n20 PRINT \"A\":PRINT \"B\"\n30 END\n100 PRINT \"KEY\":PRINT \"DONE\":RETURN\nRUN"
  (list 'f1 () 'f1 ()))
```
---
```output
10 ON KEY(1) GOSUB 100:KEY(1) ON
20 PRINT "A":PRINT "B"
30 END
100 PRINT "KEY":PRINT "DONE":RETURN
RUN
A
KEY
DONE
KEY
DONE
B
Ok
```

### STOP keeps a key for ON, and OFF gives it back to INKEY$

The key pressed while stopped is not INKEY$'s.

```x
(%gw-typed-pressing "10 ON KEY(11) GOSUB 100:KEY(11) ON:KEY(11) STOP\n20 PRINT \"STOPPED\":PRINT INKEY$;\"|\":KEY(11) ON:PRINT \"ON\"\n30 KEY(11) OFF:PRINT LEN(INKEY$):END\n100 PRINT \"UP\":RETURN\nRUN"
  (list () 'up () () () () () () () () () 'up))
```
---
```output
10 ON KEY(11) GOSUB 100:KEY(11) ON:KEY(11) STOP
20 PRINT "STOPPED":PRINT INKEY$;"|":KEY(11) ON:PRINT "ON"
30 KEY(11) OFF:PRINT LEN(INKEY$):END
100 PRINT "UP":RETURN
RUN
STOPPED
|
UP
ON
 2 
Ok
```

### the keys not trapped wait for INKEY$, in order

```x
(%gw-typed-pressing "10 KEY(1) ON:PRINT \"X\":A$=INKEY$+INKEY$:PRINT A$\nRUN" (list 97 98 ()))
```
---
```output
10 KEY(1) ON:PRINT "X":A$=INKEY$+INKEY$:PRINT A$
RUN
X
ab
Ok
```

### KEY(0) is every key; a key with no routine, or GOSUB 0, is only taken

```x
(%gw-typed-pressing "10 ON KEY(1) GOSUB 100:ON KEY(1) GOSUB 0:ON KEY(14) GOSUB 100:KEY(0) ON\n20 PRINT \"A\":PRINT INKEY$;\"B\"\n30 END\n100 PRINT \"DOWN\":RETURN\nRUN"
  (list 'f1 'f2 'down ()))
```
---
```output
10 ON KEY(1) GOSUB 100:ON KEY(1) GOSUB 0:ON KEY(14) GOSUB 100:KEY(0) ON
20 PRINT "A":PRINT INKEY$;"B"
30 END
100 PRINT "DOWN":RETURN
RUN
A
DOWN
B
Ok
```

### an error's routine is not left for a key

```x
(%gw-typed-pressing "10 ON ERROR GOTO 200:ON KEY(1) GOSUB 100:KEY(1) ON\n20 ERROR 5\n30 PRINT \"C\":END\n100 PRINT \"KEY\":RETURN\n200 PRINT \"ERR\":RESUME NEXT\nRUN"
  (list () 'f1 ()))
```
---
```output
10 ON ERROR GOTO 200:ON KEY(1) GOSUB 100:KEY(1) ON
20 ERROR 5
30 PRINT "C":END
100 PRINT "KEY":RETURN
200 PRINT "ERR":RESUME NEXT
RUN
ERR
KEY
C
Ok
```

## RETURN N

### from a key's routine and from a GOSUB, and RENUM's

```x
(%gw-typed-pressing "10 ON KEY(1) GOSUB 100:KEY(1) ON\n20 PRINT \"A\":PRINT \"B\":END\n50 PRINT \"C\":GOSUB 110\n60 PRINT \"D\"\n70 END\n100 RETURN 50\n110 RETURN 70\nRUN\nRENUM\nLIST 60-"
  (list 'f1 ()))
```
---
```output
10 ON KEY(1) GOSUB 100:KEY(1) ON
20 PRINT "A":PRINT "B":END
50 PRINT "C":GOSUB 110
60 PRINT "D"
70 END
100 RETURN 50
110 RETURN 70
RUN
A
C
Ok
RENUM
Ok
LIST 60-
60 RETURN 30
70 RETURN 50
Ok
```

### the 6502's takes no line

```x
(%basic-typed "10 GOSUB 30\n20 END\n30 RETURN 20\nRUN")
```
---
```output
10 GOSUB 30
20 END
30 RETURN 20
RUN

?SN ERROR IN  30
OK
```

## errors

### no such key, no such line, two lines, and parts missing

```x
(%gw-typed "KEY(15) ON\nON KEY(0) GOSUB 10\nON KEY(15) GOSUB 10\nON KEY(1) GOSUB 10\nON KEY(1) GOSUB 0,0\nON KEY(1) GOTO 10\nKEY(1)\nKEY(")
```
---
```output
KEY(15) ON
Illegal function call
Ok
ON KEY(0) GOSUB 10
Illegal function call
Ok
ON KEY(15) GOSUB 10
Illegal function call
Ok
ON KEY(1) GOSUB 10
Undefined line number
Ok
ON KEY(1) GOSUB 0,0
Syntax error
Ok
ON KEY(1) GOTO 10
Syntax error
Ok
KEY(1)
Syntax error
Ok
KEY(
Missing operand
Ok
```
