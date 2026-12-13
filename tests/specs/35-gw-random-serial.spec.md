# GW-BASIC: PRINT #, WRITE # and INPUT # of a random file

A random file takes PRINT #, WRITE #, INPUT # and LINE INPUT # as GIO86.ASM
lets it (FILGET) and GIODSK.ASM runs them: each byte goes to or comes from
the file's record at the next place in it (DSKSOT, SINP50), and past the
record's length is FIELD overflow (FOVCHK).  GET and PUT start the place
again at the record's first byte.  A Control-Z read from the record is
the end, for that read only (DSKSIN).  The files are in the temporary
directory, named for the suite's process.

## the record

### WRITE # fills the record, PUT writes it, GET and INPUT # read it back

LSET fills the 20-byte record with blanks first; WRITE # puts 9 bytes
over them.  PUT writes the sector whole.

```x
(do (%gw-files-remove! (list "S1"))
    (%gw-typed "10 OPEN \"R\",1,\"S1\",20:FIELD 1,20 AS R$\n20 LSET R$=\"\"\n30 WRITE #1,\"AB\",12\n40 PUT 1,1\n50 GET 1,1\n60 INPUT #1,A$,N\n70 PRINT A$;N;LOC(1)\n80 CLOSE\nRUN")
    (basic-term-out (%gw-file-shown "S1"))
    (%gw-files-remove! (list "S1"))
    ())
```
---
```output
10 OPEN "R",1,"S1",20:FIELD 1,20 AS R$
20 LSET R$=""
30 WRITE #1,"AB",12
40 PUT 1,1
50 GET 1,1
60 INPUT #1,A$,N
70 PRINT A$;N;LOC(1)
80 CLOSE
RUN
AB 12  1 
Ok
"AB",12<CR><LF>
           <0 x108>
```

### PRINT # and LINE INPUT #: a comma pads to the zone; the place goes on until GET

```x
(do (%gw-files-remove! (list "S3"))
    (%gw-typed "10 OPEN \"R\",1,\"S3\",40:FIELD 1,40 AS R$\n20 PRINT #1,\"A\",\"B\";\n30 PRINT #1,\"C\"\n40 PUT 1\n50 GET 1,1\n60 LINE INPUT #1,L$\n70 PRINT \"[\";L$;\"]\"\n80 CLOSE\nRUN")
    (%gw-files-remove! (list "S3"))
    ())
```
---
```output
10 OPEN "R",1,"S3",40:FIELD 1,40 AS R$
20 PRINT #1,"A","B";
30 PRINT #1,"C"
40 PUT 1
50 GET 1,1
60 LINE INPUT #1,L$
70 PRINT "[";L$;"]"
80 CLOSE
RUN
[A             BC]
Ok
```

## the record's end

### FIELD overflow past the record, Input past end at a Control-Z

PRINT # writes ABCD before E overflows the 4-byte record.  INPUT # of
ABCD reads its four bytes and overflows looking for a fifth.  A record
starting with a Control-Z reads as the end.

```x
(do (%gw-files-remove! (list "S2"))
    (%gw-typed "OPEN \"R\",1,\"S2\",4:FIELD 1,4 AS F$\nPRINT #1,\"ABCDEF\"\nPRINT F$\nPUT 1:GET 1,1:INPUT #1,X\nLSET F$=CHR$(26):PUT 1,1:GET 1,1:INPUT #1,X$\nOPEN \"O\",2,\"S4\":FIELD 2,1 AS G$\nCLOSE")
    (%gw-files-remove! (list "S2" "S4"))
    ())
```
---
```output
OPEN "R",1,"S2",4:FIELD 1,4 AS F$
Ok
PRINT #1,"ABCDEF"
FIELD overflow
Ok
PRINT F$
ABCD
Ok
PUT 1:GET 1,1:INPUT #1,X
FIELD overflow
Ok
LSET F$=CHR$(26):PUT 1,1:GET 1,1:INPUT #1,X$
Input past end
Ok
OPEN "O",2,"S4":FIELD 2,1 AS G$
Bad file mode
Ok
CLOSE
Ok
```
