# GW-BASIC: KILL, NAME, FILES and RESET

KILL, NAME and FILES as GIODSK.ASM runs them.  A name with no wildcard is
the host's file of that name, as OPEN's is.  A name with * or ? matches as
DOS matches a name against an FCB: name to name and extension to
extension, ? any one byte or none, * the rest of its part, either case; a
pattern with no extension matches only names with none.  FILES shows each
name filled to 8 bytes, then a dot or a blank, then the extension filled
to 3, and begins a new line when the column and 14 reach the line's width.
KILL and NAME of a file that is open are File already open (CHKFOP); NAME
to a name already there is File already exists.  RESET closes every file.
The files are in the temporary directory, named for the suite's process.

## the statements

### NAME renames a file, FILES lists it, KILL deletes it

```x
(do (%gw-files-remove! (list "K1" "K2"))
    (%gw-typed "10 OPEN \"O\",#1,\"K1\":PRINT #1,\"A\":CLOSE\n20 NAME \"K1\" AS \"K2\"\n30 FILES\n40 KILL \"K2\"\n50 FILES\nRUN")
    (basic-term-out (Str8 append (%gw-file-shown "K1") " " (%gw-file-shown "K2") "\n"))
    (%gw-files-remove! (list "K1" "K2"))
    ())
```
---
```output
10 OPEN "O",#1,"K1":PRINT #1,"A":CLOSE
20 NAME "K1" AS "K2"
30 FILES
40 KILL "K2"
50 FILES
RUN
K2           
File not found in 50
Ok
<none> <none>
```

### wildcards: FILES fills the line six names to a line, KILL deletes every match

A pattern with no dot matches only names with no extension, so LONG*
finds none.  a.* finds A.DAT in either case; a.dat, with no wildcard, is
the file of that name, and there is none.

```x
(let ((names (list "A.DAT" "B.DAT" "C.TXT" "D" "E.DAT" "F.DAT" "G.DAT" "H.DAT" "LONGNAME.BAS")))
  (%gw-files-remove! names)
  (List for-each (fn (_ n) (%gw-file-write! n "x")) names)
  (%gw-typed "FILES \"*.DAT\"\nFILES \"?.*\"\nFILES \"LONG*\"\nFILES \"LONG*.*\"\nFILES \"a.*\"\nFILES \"a.dat\"\nKILL \"*.DAT\"\nFILES")
  (%gw-files-remove! names)
  ())
```
---
```output
FILES "*.DAT"
A       .DAT B       .DAT E       .DAT F       .DAT G       .DAT H       .DAT
Ok
FILES "?.*"
A       .DAT B       .DAT C       .TXT D            E       .DAT F       .DAT
G       .DAT H       .DAT 
Ok
FILES "LONG*"
File not found
Ok
FILES "LONG*.*"
LONGNAME.BAS 
Ok
FILES "a.*"
A       .DAT 
Ok
FILES "a.dat"
File not found
Ok
KILL "*.DAT"
Ok
FILES
C       .TXT D            LONGNAME.BAS 
Ok
```

### File not found, Bad file name, File already exists, File already open, RESET

NAME to a name with a wildcard is not here yet.  RESET closes K3, so KILL
then deletes it.

```x
(do (%gw-files-remove! (list "K3" "K4" "K5"))
    (%gw-file-write! "K3" "x")
    (%gw-file-write! "K4" "y")
    (%gw-typed "KILL \"NONE\"\nKILL \"\"\nFILES \"\"\nNAME \"NONE\" AS \"K9\"\nNAME \"K3\" AS \"K4\"\nNAME \"K3\" AS \"K*\"\nNAME \"K3\" \"K4\"\nOPEN \"I\",1,\"K3\":KILL \"K3\"\nNAME \"K3\" AS \"K5\"\nRESET:KILL \"K3\":FILES \"K3\"\nKILL 1")
    (basic-term-out (Str8 append (%gw-file-shown "K3") " " (%gw-file-shown "K4") " " (%gw-file-shown "K5") "\n"))
    (%gw-files-remove! (list "K3" "K4" "K5"))
    ())
```
---
```output
KILL "NONE"
File not found
Ok
KILL ""
Bad file name
Ok
FILES ""
Bad file name
Ok
NAME "NONE" AS "K9"
File not found
Ok
NAME "K3" AS "K4"
File already exists
Ok
NAME "K3" AS "K*"
NAME with a wildcard is not in x-basic yet
Ok
NAME "K3" "K4"
Syntax error
Ok
OPEN "I",1,"K3":KILL "K3"
File already open
Ok
NAME "K3" AS "K5"
File already open
Ok
RESET:KILL "K3":FILES "K3"
File not found
Ok
KILL 1
Type mismatch
Ok
<none> y <none>
```
