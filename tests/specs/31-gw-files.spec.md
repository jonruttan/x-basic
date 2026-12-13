# GW-BASIC: sequential files

OPEN, CLOSE, PRINT #, WRITE #, INPUT #, LINE INPUT # and EOF, as the 8086
source runs them (GIO86.ASM, GIODSK.ASM, DSKCOM.ASM).  A file has no line
width (DSKGWD's 255), so a comma pads to the next zone and never begins a
line; each new line is a carriage return and a line feed (CRDO), and CLOSE
writes a Control-Z after the text (DSKCLS).  A read ends at a Control-Z or
the file's end.  INPUT # reads an item as INPDOR does: a number to a comma
or a blank, a string to a comma or between quotes, a line to a carriage
return, the line feed after one taken with it.  A file not open is Bad
file mode, as ERRFNO maps it.  The files are in the temporary directory,
named for the suite's process.

## writing

### PRINT # writes lines ending CR LF, a comma pads to the zone, CLOSE adds a Control-Z

```x
(do (%gw-files-remove! (list "T1"))
    (%gw-typed "10 OPEN \"O\",#1,\"T1\"\n20 PRINT #1,\"AB\";12;-3\n30 PRINT #1,\"X\",\"Y\"\n40 CLOSE #1\nRUN")
    (basic-term-out (%gw-file-shown "T1"))
    (%gw-files-remove! (list "T1"))
    ())
```
---
```output
10 OPEN "O",#1,"T1"
20 PRINT #1,"AB";12;-3
30 PRINT #1,"X","Y"
40 CLOSE #1
RUN
Ok
AB 12 -3 <CR><LF>
X             Y<CR><LF>
<^Z>
```

### OPEN FOR OUTPUT, then FOR APPEND writes from the Control-Z

```x
(do (%gw-files-remove! (list "T4"))
    (%gw-typed "10 OPEN \"T4\" FOR OUTPUT AS #1\n20 WRITE #1,\"A\",1\n30 CLOSE\n40 OPEN \"T4\" FOR APPEND AS 2\n50 PRINT #2,\"B\"\n60 CLOSE 2\n70 OPEN \"T4\" FOR INPUT AS #1\n80 INPUT #1,X$,N,Y$\n90 PRINT X$;N;Y$;EOF(1)\nRUN")
    (basic-term-out (%gw-file-shown "T4"))
    (%gw-files-remove! (list "T4"))
    ())
```
---
```output
10 OPEN "T4" FOR OUTPUT AS #1
20 WRITE #1,"A",1
30 CLOSE
40 OPEN "T4" FOR APPEND AS 2
50 PRINT #2,"B"
60 CLOSE 2
70 OPEN "T4" FOR INPUT AS #1
80 INPUT #1,X$,N,Y$
90 PRINT X$;N;Y$;EOF(1)
RUN
A 1 B-1 
Ok
"A",1<CR><LF>
B<CR><LF>
<^Z>
```

## reading

### INPUT # reads numbers to a blank or comma, strings in quotes or to a comma

`1 2` is two numbers; `"A,B"` keeps its comma, and the blanks after the
quote and the comma are passed over; `C D` loses the blanks at its end.

```x
(do (%gw-files-remove! (list "T2"))
    (%gw-file-write! "T2" "1 2,\"A,B\"  ,  C D  \r\nX\r\n")
    (%gw-typed "10 OPEN \"I\",#1,\"T2\"\n20 INPUT #1,A,B,S$,T$,U$\n30 PRINT A;B;\"[\";S$;\"][\";T$;\"][\";U$;\"]\"\nRUN")
    (%gw-files-remove! (list "T2"))
    ())
```
---
```output
10 OPEN "I",#1,"T2"
20 INPUT #1,A,B,S$,T$,U$
30 PRINT A;B;"[";S$;"][";T$;"][";U$;"]"
RUN
 1  2 [A,B][C D][X]
Ok
```

### LINE INPUT # reads to the carriage return, a lone line feed kept, until EOF

The Control-Z ends the file: what follows it is never read.

```x
(do (%gw-files-remove! (list "T3"))
    (%gw-file-write! "T3" (Str8 append "ONE, TWO \r\nA\nB\r\n" (bytes->str (list 26)) "JUNK"))
    (%gw-typed "10 OPEN \"I\",#1,\"T3\"\n20 WHILE NOT EOF(1)\n30 LINE INPUT #1,L$\n40 PRINT LEN(L$);L$\n50 WEND\n60 CLOSE\nRUN")
    (%gw-files-remove! (list "T3"))
    ())
```
---
```output
10 OPEN "I",#1,"T3"
20 WHILE NOT EOF(1)
30 LINE INPUT #1,L$
40 PRINT LEN(L$);L$
50 WEND
60 CLOSE
RUN
 9 ONE, TWO 
 3 A
B
Ok
```

## errors

### a file not open, a bad mode, number or name, and one open twice

```x
(do (%gw-files-remove! (list "T5" "NOPE"))
    (%gw-typed "PRINT #1,\"X\"\nOPEN \"I\",1,\"NOPE\"\nOPEN \"X\",1,\"T5\"\nOPEN \"O\",#0,\"T5\"\nOPEN \"O\",1,\"A*B\"\nOPEN \"O\",1,\"T5\":OPEN \"O\",2,\"T5\"\nPRINT EOF(1)\nCLOSE")
    (%gw-files-remove! (list "T5"))
    ())
```
---
```output
PRINT #1,"X"
Bad file mode
Ok
OPEN "I",1,"NOPE"
File not found
Ok
OPEN "X",1,"T5"
Bad file mode
Ok
OPEN "O",#0,"T5"
Bad file number
Ok
OPEN "O",1,"A*B"
Bad file name
Ok
OPEN "O",1,"T5":OPEN "O",2,"T5"
File already open
Ok
PRINT EOF(1)
Bad file mode
Ok
CLOSE
Ok
```

### reading past the end is Input past end, which ON ERROR traps

The file holds only the Control-Z CLOSE wrote.  A line entered closes
file 1, so the program opens it again.

```x
(do (%gw-files-remove! (list "T6"))
    (%gw-typed "OPEN \"O\",1,\"T6\":CLOSE 1:OPEN \"I\",1,\"T6\":INPUT #1,A\n10 ON ERROR GOTO 100\n20 OPEN \"I\",1,\"T6\"\n30 INPUT #1,A\n40 END\n100 PRINT ERR;ERL:RESUME NEXT\nRUN")
    (%gw-files-remove! (list "T6"))
    ())
```
---
```output
OPEN "O",1,"T6":CLOSE 1:OPEN "I",1,"T6":INPUT #1,A
Input past end
Ok
10 ON ERROR GOTO 100
20 OPEN "I",1,"T6"
30 INPUT #1,A
40 END
100 PRINT ERR;ERL:RESUME NEXT
RUN
 62  30 
Ok
```

### CLEAR closes the files; a file open for input may be opened again

```x
(do (%gw-files-remove! (list "T7"))
    (%gw-typed "OPEN \"O\",1,\"T7\":PRINT #1,\"Z\"\nCLEAR\nPRINT #1,\"Z\"\nOPEN \"I\",1,\"T7\":OPEN \"I\",2,\"T7\"\nINPUT #2,A$:PRINT A$\nCLEAR\nOPEN \"I\",1,\"T7\"")
    (basic-term-out (%gw-file-shown "T7"))
    (%gw-files-remove! (list "T7"))
    ())
```
---
```output
OPEN "O",1,"T7":PRINT #1,"Z"
Ok
CLEAR
Ok
PRINT #1,"Z"
Bad file mode
Ok
OPEN "I",1,"T7":OPEN "I",2,"T7"
Ok
INPUT #2,A$:PRINT A$
Z
Ok
CLEAR
Ok
OPEN "I",1,"T7"
Ok
Z<CR><LF>
<^Z>
```
