# GW-BASIC: random files

OPEN for random, FIELD, LSET, RSET, GET, PUT, LOC and LOF, as the 8086
source runs them (GIO86.ASM, GIODSK.ASM, DSKCOM.ASM).  A record is LEN
bytes, 128 when no length is given (DATPSC).  Each open file has a data
block made above the strings, the string space moved down for it
(FALLOC): 194 bytes (FD_DAT), and a random file's record after them.
FIELD points string variables into the record, LSET and RSET write into
them in place, and CLOSE gives the block back, the strings moved up and a
variable in the block made empty (FFREE, XFRSTR).  The file is read and
written a 128-byte sector at a time (DSKRND): PUT writes whole sectors, and
EOF is true after a PUT or when a GET's last sector has none of the file.
The files are in the temporary directory, named for the suite's process.

## records

### FIELD, LSET and RSET fill the record; PUT writes whole sectors; GET reads one back

Record 1 is `AB` and two blanks, then three blanks and `XYZ`; PUT with no
number writes record 2, `LONGER` cut to four bytes and `Q` after five
blanks.  Both are in sector 0, written whole.

```x
(do (%gw-files-remove! (list "R1"))
    (%gw-typed "10 OPEN \"R\",#1,\"R1\",10\n20 FIELD #1,4 AS A$,6 AS B$\n30 LSET A$=\"AB\":RSET B$=\"XYZ\"\n40 PUT #1,1\n50 LSET A$=\"LONGER\":RSET B$=\"Q\"\n60 PUT #1\n70 PRINT EOF(1);LOC(1);LOF(1)\n80 GET #1,1\n90 PRINT \"[\";A$;\"][\";B$;\"]\";EOF(1);LOC(1)\n100 CLOSE 1\nRUN")
    (basic-term-out (%gw-file-shown "R1"))
    (%gw-files-remove! (list "R1"))
    ())
```
---
```output
10 OPEN "R",#1,"R1",10
20 FIELD #1,4 AS A$,6 AS B$
30 LSET A$="AB":RSET B$="XYZ"
40 PUT #1,1
50 LSET A$="LONGER":RSET B$="Q"
60 PUT #1
70 PRINT EOF(1);LOC(1);LOF(1)
80 GET #1,1
90 PRINT "[";A$;"][";B$;"]";EOF(1);LOC(1)
100 CLOSE 1
RUN
-1  2  128 
[AB  ][   XYZ] 0  1 
Ok
AB     XYZLONG     Q<0 x108>
```

### GET past the end reads zeros and finds the end; a copy of a field keeps its bytes

The file is 20 bytes.  Record 13 is bytes 120 to 129, its last sector
past the end; record 12 is in sector 0.  GET writes nothing.

```x
(do (%gw-files-remove! (list "R2"))
    (%gw-file-write! "R2" "ABCDEFGHIJKLMNOPQRST")
    (%gw-typed "10 OPEN \"R2\" AS #1 LEN=10\n20 FIELD 1,10 AS R$\n30 PRINT EOF(1)\n40 GET 1\n50 G$=R$:PRINT R$;EOF(1);LOC(1)\n60 GET 1,13\n70 PRINT EOF(1);LOC(1);ASC(R$);LEN(R$);G$\n80 GET 1,12\n90 PRINT EOF(1);LOF(1)\n100 CLOSE\nRUN")
    (basic-term-out (%gw-file-shown "R2"))
    (%gw-files-remove! (list "R2"))
    ())
```
---
```output
10 OPEN "R2" AS #1 LEN=10
20 FIELD 1,10 AS R$
30 PRINT EOF(1)
40 GET 1
50 G$=R$:PRINT R$;EOF(1);LOC(1)
60 GET 1,13
70 PRINT EOF(1);LOC(1);ASC(R$);LEN(R$);G$
80 GET 1,12
90 PRINT EOF(1);LOF(1)
100 CLOSE
RUN
 0 
ABCDEFGHIJ 0  1 
-1  13  0  10 ABCDEFGHIJ
 0  20 
Ok
ABCDEFGHIJKLMNOPQRST
```

## errors

### FIELD overflow, Bad record number, Bad file mode, Type mismatch, Illegal function call

FIELD sets A$ before B$ overflows the 8-byte record; B$ is made empty.  A
record number is taken as 16 bits with their sign: 0, -1 and 32768 are
none.  A record length of 0 is illegal.

```x
(do (%gw-files-remove! (list "R3" "R4"))
    (%gw-typed "OPEN \"R\",1,\"R3\",8:FIELD 1,5 AS A$,4 AS B$\nPRINT LEN(A$);LEN(B$)\nGET 1,0\nPUT 1,-1\nGET 1,32768\nOPEN \"O\",2,\"R4\":GET 2\nFIELD 3,1 AS C$\nLSET X=1\nOPEN \"R\",4,\"R3\",0\nPRINT LOC(5)\nCLOSE")
    (%gw-files-remove! (list "R3" "R4"))
    ())
```
---
```output
OPEN "R",1,"R3",8:FIELD 1,5 AS A$,4 AS B$
FIELD overflow
Ok
PRINT LEN(A$);LEN(B$)
 5  0 
Ok
GET 1,0
Bad record number
Ok
PUT 1,-1
Bad record number
Ok
GET 1,32768
Bad record number
Ok
OPEN "O",2,"R4":GET 2
Bad file mode
Ok
FIELD 3,1 AS C$
Bad file mode
Ok
LSET X=1
Type mismatch
Ok
OPEN "R",4,"R3",0
Illegal function call
Ok
PRINT LOC(5)
Bad file mode
Ok
CLOSE
Ok
```

## memory

### a file's data block comes from the string space and goes back to it at CLOSE

The variables are made first, so FRE counts only the blocks: 194 and 30
bytes for the random file, 194 for the sequential one.  Closing file 1
empties F$, which pointed into its block, and S$ moves with the strings.

```x
(do (%gw-files-remove! (list "R5" "R6"))
    (%gw-typed "10 A=0:B=0:C=0:F$=\"\":S$=\"AB\"+\"C\"\n20 A=FRE(0)\n30 OPEN \"R\",1,\"R5\",30\n40 B=FRE(0)\n50 FIELD 1,30 AS F$\n60 OPEN \"O\",2,\"R6\"\n70 C=FRE(0)\n80 CLOSE 1\n90 PRINT A-B;B-C;LEN(F$);FRE(0)-C;S$\n100 CLOSE\n110 PRINT FRE(0)=A\nRUN")
    (%gw-files-remove! (list "R5" "R6"))
    ())
```
---
```output
10 A=0:B=0:C=0:F$="":S$="AB"+"C"
20 A=FRE(0)
30 OPEN "R",1,"R5",30
40 B=FRE(0)
50 FIELD 1,30 AS F$
60 OPEN "O",2,"R6"
70 C=FRE(0)
80 CLOSE 1
90 PRINT A-B;B-C;LEN(F$);FRE(0)-C;S$
100 CLOSE
110 PRINT FRE(0)=A
RUN
 224  194  0  224 ABC
-1 
Ok
```

### LSET copies a string in the program's text; RSET keeps a variable's length

A$ points at its literal, so LSET gives it new space and the line keeps
`ABCDE`.  B$ is two bytes, so RSET keeps `LO`; C$ is empty and stays so.

```x
(%gw-typed "10 A$=\"ABCDE\":B$=\"12\"+\"\":C$=\"\"\n20 LSET A$=\"XY\":RSET B$=\"LONG\":LSET C$=\"Z\"\n30 PRINT \"[\";A$;\"][\";B$;\"]\";LEN(C$)\nRUN\nLIST 10")
```
---
```output
10 A$="ABCDE":B$="12"+"":C$=""
20 LSET A$="XY":RSET B$="LONG":LSET C$="Z"
30 PRINT "[";A$;"][";B$;"]";LEN(C$)
RUN
[XY   ][LO] 0 
Ok
LIST 10
10 A$="ABCDE":B$="12"+"":C$=""
Ok
```
