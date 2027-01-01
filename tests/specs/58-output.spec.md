# Output on the session's stream

The machine prints to the output the session is on: descriptor 1, or the
one a caller has put in its place (`Stream with-fd`, `Stream with-file`).
What a block prints is captured by redirecting the stream for the length of
its run, and none of it is held in memory.

## a redirected stream

### what a program prints goes where the stream points

The first source boots the machine with the stream on a file, so the
banner goes there too, and nothing is shown. The second prints 42 to
another file, whose text is shown after `shown:`.

```x
(%seq (import x/sys/stream)
  (let ((t (File temp "/tmp/x-spec-basic-out-")))
    (File close (first t))
    (Stream with-file (rest t) (fn (_) (%basic-in "REM\n")))
    (Stream with-file (rest t) (fn (_) (%basic-in "PRINT 6*7\n")))
    (display "shown:\n")
    (display (File read-all (rest t)))
    (File unlink (rest t))
    ()))
```
---
```output
shown:
 42 

OK
```

### the stream is the session's again when the run is done

```x
(%seq (%basic-in "PRINT 1\n") ())
```
---
```output
 1 

OK
```
