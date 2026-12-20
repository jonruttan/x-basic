; # x-basic -- BASIC on x-lang
;
; ## lib/basic/files.x -- a file a program opens
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A file as GW-BASIC's disk driver keeps one (GIODSK.ASM), its bytes those
; of the host's file.  A sequential file is read from the host a sector at
; a time and written as it is printed.  A read ends at the file's physical
; end or at a Control-Z (DSKSIN), and every read after it ends there too
; (INCHSI's INCEOF).  CLOSE writes a Control-Z after what was written
; (DSKCLS).  OPEN for append writes from the file's first Control-Z, or its
; end where it has none (APPFIN).  A random file is read and written a
; record at a time (DSKRND); a record past the end reads as zeros, and
; PRINT # and INPUT # go through the record from its start.  KILL, NAME
; and FILES find files in the host's directory by DOS's wildcards.

(module basic/files)
(import x/type/list)
(import x/type/str)
(import x/type/dict)
(import x/type/err)
(import x/sys/file)
(import basic/term basic-zeros-to)
(import x/core/doors int+ int- int* int/ int% int< int= str-make str-byte-ref str-byte-len)

; DATPSC, the bytes of a sector (OEM.H)
(def files-sector 128)

; ASCCTZ, the byte that ends a file's text
(def %files-ctl-z 26)

(def %files-make
  (fn (_ fd mode)
    (let ((f (Dict make)))
      (f set! (lit fd) fd)
      (f set! (lit mode) mode)
      (f set! (lit buf) (if (eq? mode (lit input)) (str-make files-sector) ()))
      (f set! (lit n) 0)
      (f set! (lit i) 0)
      ; a byte read from the host to look at and not yet taken, a byte
      ; put back by the reader (BAKCHR), and whether a read found the end
      ; (F_ORCT 0)
      (f set! (lit ahead) ())
      (f set! (lit back) ())
      (f set! (lit eof) #f)
      ; the print position (F_POS); the sectors read, and the bytes
      ; written from the start of a sector, which F_CLOC counts; the last
      ; record a random file read or wrote (FD_LOG)
      (f set! (lit col) 0)
      (f set! (lit reads) 0)
      (f set! (lit written) 0)
      (f set! (lit log) 0)
      (f set! (lit length) 0)
      (f set! (lit block) 0)
      ; where PRINT # and INPUT # are in a random file's record (FD_OPS),
      ; and the record's bytes read and written by the machine's (PEEK .
      ; POKE)
      (f set! (lit ops) 0)
      (f set! (lit record) ())
      f)))

; Random file F's record read with PEEK, a byte at an offset, and
; written with POKE, an offset and a byte
(def files-record! (fn (_ f peek poke) (f set! (lit record) (pair peek poke))))

; The offset of the next byte of F's record, ?FO past its end (FOVCHK)
(def %files-ops-next
  (fn (_ f)
    (let ((i (f get (lit ops))))
      (when (int= i (f get (lit length))) (Err raise (lit basic) "FO"))
      (f set! (lit ops) (int+ i 1))
      i)))

; The next byte from the host, -1 at the physical end
(def %files-raw
  (fn (_ f)
    (let ((a (f get (lit ahead))))
      (if (not (null? a)) (do (f set! (lit ahead) ()) a)
        (do
          (unless (int< (f get (lit i)) (f get (lit n)))
            (let ((k (File read (f get (lit fd)) (f get (lit buf)) files-sector)))
              (f set! (lit reads) (int+ (f get (lit reads)) 1))
              (f set! (lit n) (if (int< k 0) 0 k))
              (f set! (lit i) 0)))
          (if (int< (f get (lit i)) (f get (lit n)))
            (let ((c (str-byte-ref (f get (lit buf)) (f get (lit i)))))
              (f set! (lit i) (int+ (f get (lit i)) 1))
              c)
            -1))))))

; Where the text of the file at PATH ends: its first Control-Z, or its
; size; -1 when it cannot be read
(def %files-text-end
  (fn (_ path)
    (let ((fd (File open path 'rdonly)))
      (if (int< fd 0) -1
        (let ((f (%files-make fd (lit input))))
          (let ((go (fn (self k)
                      (let ((c (%files-raw f)))
                        (if (or (int< c 0) (int= c %files-ctl-z)) k (self (int+ k 1)))))))
            (let ((k (go 0)))
              (File close fd)
              k)))))))

; PATH opened for MODE, input, output, append or random: the file, or the
; code of the error the open raises.  An input file that is not there is
; FF; a file that cannot be made is FL, the error C_MAKE's failure gives.
; An append or random file that is not there is made (OPNFIL).  Append
; writes on in the sector its text ends in.  A random file's records are
; LENGTH bytes.
(def files-open
  (fn (_ path mode length)
    (match
      ((eq? mode (lit input))
        (let ((fd (File open path 'rdonly)))
          (if (int< fd 0) "FF" (%files-make fd mode))))
      ((eq? mode (lit random))
        (let ((fd (File open path (list 'rdwr 'creat))))
          (if (int< fd 0) "FL"
            (let ((f (%files-make fd mode)))
              (f set! (lit length) length)
              f))))
      ((and (eq? mode (lit append)) (File exists? path))
        (let ((end (%files-text-end path)))
          (let ((fd (if (int< end 0) -1 (File open path 'wronly))))
            (if (int< fd 0) "FL"
              (do (File truncate fd end)
                  (File seek fd end)
                  (let ((f (%files-make fd (lit output))))
                    (f set! (lit written) (int% end files-sector))
                    f))))))
      (#t
        (let ((fd (File open path (list 'wronly 'creat 'trunc))))
          (if (int< fd 0) "FL" (%files-make fd (lit output))))))))

; Input, output or random, as the file was opened; append is output
(def files-mode (fn (_ f) (f get (lit mode))))

; F's print position, and it set to COL
(def files-col (fn (_ f) (f get (lit col))))
(def files-col! (fn (_ f col) (f set! (lit col) col)))

; F's line width (F_WID), nil for none, as a file is opened: 255
(def files-width (fn (_ f) (f get-or () (lit width))))
(def files-width! (fn (_ f width) (f set! (lit width) width)))

; TEXT written to F: a random file's into its record, a byte at a time
; (DSKSOT)
(def files-write!
  (fn (_ f text)
    (if (eq? (f get (lit mode)) (lit random))
      (List for-each
        (fn (_ i) ((rest (f get (lit record))) (%files-ops-next f) (str-byte-ref text i)))
        (List range 0 (str-byte-len text)))
      (do (File write (f get (lit fd)) text (str-byte-len text))
          (f set! (lit written) (int+ (f get (lit written)) (str-byte-len text)))))))

; The next byte F reads, -1 at its end.  A random file's comes from its
; record, where a Control-Z is an end that does not stay (DSKSIN).
(def files-byte
  (fn (_ f)
    (let ((b (f get (lit back))))
      (match
        ((not (null? b)) (do (f set! (lit back) ()) b))
        ((eq? (f get (lit mode)) (lit random))
          (let ((c ((first (f get (lit record))) (%files-ops-next f))))
            (if (int= c %files-ctl-z) -1 c)))
        ((f get (lit eof)) -1)
        (#t
          (let ((c (%files-raw f)))
            (if (or (int< c 0) (int= c %files-ctl-z))
              (do (f set! (lit eof) #t) -1)
              c)))))))

; Byte B put back, to be read again next
(def files-back! (fn (_ f b) (f set! (lit back) b)))

; Whether F is at its end (EOF, DSKEOF): not with a byte put back; else
; when a read found the end, or for a sequential file when the next byte
; is a Control-Z or there is none
(def files-end?
  (fn (_ f)
    (match
      ((not (null? (f get (lit back)))) #f)
      ((f get (lit eof)) #t)
      ((eq? (f get (lit mode)) (lit random)) #f)
      (#t
        (let ((c (%files-raw f)))
          (f set! (lit ahead) c)
          (or (int< c 0) (int= c %files-ctl-z)))))))

; The host file's size in bytes (LOF)
(def files-size
  (fn (_ f)
    (let ((fd (f get (lit fd))))
      (let ((at (File tell fd)))
        (let ((size (File seek fd 0 'end)))
          (File seek fd at)
          size)))))

; LOC: for a random file the last record read or written; else the
; sectors read, the first as the file opens, or the sectors written
(def files-loc
  (fn (_ f)
    (match
      ((eq? (f get (lit mode)) (lit random)) (f get (lit log)))
      ((eq? (f get (lit mode)) (lit input)) (let ((k (f get (lit reads)))) (if (int< k 1) 1 k)))
      (#t (int/ (f get (lit written)) files-sector)))))

; A random file's record length (FD_SIZ), and the address of its block in
; the machine's memory, which the machine keeps
(def files-length (fn (_ f) (f get (lit length))))
(def files-block (fn (_ f) (f get (lit block))))
(def files-block! (fn (_ f a) (f set! (lit block) a)))

; N bytes of F's from byte AT, those past its end zeros ($READS zeroes the
; sector before it reads): a list
(def %files-read-at
  (fn (_ f at n)
    (let ((fd (f get (lit fd))) (buf (str-make n)))
      (File seek fd at)
      (let ((k (let ((k (File read fd buf n))) (if (int< k 0) 0 k))))
        (List map (fn (_ i) (if (int< i k) (str-byte-ref buf i) 0)) (List range 0 n))))))

; BYTES written to the descriptor FD, a run of zeros from the zero bytes
; and a run of others as a string
(def %files-bytes-to
  (fn (_ fd bytes)
    (let ((go (fn (self bs)
                (unless (null? bs)
                  (let ((zero (int= (first bs) 0)))
                    (let ((run (fn (self bs acc)
                                 (if (or (null? bs) (not (eq? (int= (first bs) 0) zero))) (pair acc bs)
                                   (self (rest bs) (pair (first bs) acc))))))
                      (let ((got (run bs ())))
                        (if zero (basic-zeros-to fd (List length (first got)))
                          (let ((text (bytes->str (List reverse (first got)))))
                            (File write fd text (str-byte-len text))))
                        (self (rest got)))))))))
      (go bytes))))

; BYTES written to F from byte AT
(def %files-write-at!
  (fn (_ f at bytes)
    (File seek (f get (lit fd)) at)
    (%files-bytes-to (f get (lit fd)) bytes)))

; BYTES, zeros among them, written to F where it is
(def files-write-bytes!
  (fn (_ f bytes)
    (%files-bytes-to (f get (lit fd)) bytes)
    (f set! (lit written) (int+ (f get (lit written)) (List length bytes)))))

; The next byte of F with a Control-Z no end, as a binary file is read
; (DSNEOF), -1 at its end
(def files-binary-byte
  (fn (_ f)
    (let ((b (f get (lit back))))
      (if (null? b) (%files-raw f) (do (f set! (lit back) ()) b)))))

; The sectors record R of F covers: (FIRST . COUNT), and the record's offset
; in the first; ?FC past what a record number in three bytes reaches
; (DSKRND)
(def %files-sectors
  (fn (_ f r)
    (let ((at (int* (int- r 1) (f get (lit length)))))
      (when (not (int< at 8388608)) (Err raise (lit basic) "FC"))
      (let ((s0 (int/ at files-sector)) (s1 (int/ (int- (int+ at (f get (lit length))) 1) files-sector)))
        (list s0 (int+ (int- s1 s0) 1) (int- at (int* s0 files-sector)))))))

; Record R read from random file F, sector by sector as DSKRND reads it: its
; bytes, a list.  The end is found when the last sector has none of the
; file in it, as $READS leaves F_ORCT 0 then.
(def files-get
  (fn (_ f r)
    (f set! (lit ops) 0)
    (let ((ss (%files-sectors f r)))
      (let ((bytes (%files-read-at f (int* (first ss) files-sector) (int* (List second ss) files-sector))))
        (f set! (lit log) r)
        (f set! (lit eof)
          (not (int< (int* (int- (int+ (first ss) (List second ss)) 1) files-sector) (files-size f))))
        (List take (f get (lit length)) (List drop (List third ss) bytes))))))

; Record R written to random file F from BYTES, whole sectors as DSKRND
; writes them, each read first; $WRITS leaves F_ORCT 0, so EOF says the end
; after it
(def files-put!
  (fn (_ f r bytes)
    (f set! (lit ops) 0)
    (let ((ss (%files-sectors f r)))
      (let ((at (int* (first ss) files-sector)) (n (int* (List second ss) files-sector)))
        (let ((old (%files-read-at f at n)) (k (List third ss)))
          (%files-write-at! f at
            (List append (List take k old) bytes (List drop (int+ k (List length bytes)) old)))
          (f set! (lit log) r)
          (f set! (lit eof) #t))))))

; F closed, a Control-Z written after an output file's text
(def files-close!
  (fn (_ f)
    (when (eq? (f get (lit mode)) (lit output))
      (files-write! f (bytes->str (list %files-ctl-z))))
    (File close (f get (lit fd)))))

; --- the directory: KILL, NAME and FILES ----------------------------------

; S's bytes
(def %files-bytes
  (fn (_ s)
    (let ((go (fn (self i acc) (if (int< i 0) acc (self (int- i 1) (pair (str-byte-ref s i) acc))))))
      (go (int- (str-byte-len s) 1) ()))))

; Byte B in upper case (MAKUPC)
(def %files-upper (fn (_ b) (if (and (int< 96 b) (int< b 123)) (int- b 32) b)))

; Does BYTES hold a * or a ?
(def files-wild?
  (fn (_ bytes) (List any? (fn (_ b) (or (int= b 42) (int= b 63))) bytes)))

; BYTES split at index I: (NAME . EXT), EXT nil when I is
(def %files-split
  (fn (_ bytes i)
    (if (null? i) (pair bytes ()) (pair (List take i bytes) (List drop (int+ i 1) bytes)))))

; The index of the last dot in BYTES, nil with none
(def %files-last-dot
  (fn (_ bytes)
    (let ((i (List find-index (fn (_ b) (int= b 46)) (List reverse bytes))))
      (if (null? i) () (int- (int- (List length bytes) 1) i)))))

; Does the part NAME match the part PAT as an FCB field does: ? any one
; byte or the blank past the end, * the rest, another byte itself in
; either case
(def %files-field?
  (fn (self pat name)
    (match
      ((null? pat) (null? name))
      ((int= (first pat) 42) #t)
      ((int= (first pat) 63) (self (rest pat) (if (null? name) () (rest name))))
      ((null? name) #f)
      ((int= (%files-upper (first pat)) (%files-upper (first name))) (self (rest pat) (rest name)))
      (#t #f))))

; Does the file name NAME match the pattern PAT, name to name and
; extension to extension, each split at its last dot (a DOS name has
; one)
(def %files-match?
  (fn (_ pat name)
    (let ((p (%files-split pat (%files-last-dot pat)))
          (n (%files-split name (%files-last-dot name))))
      (and (%files-field? (first p) (first n)) (%files-field? (rest p) (rest n))))))

; Does byte list A come before byte list B
(def %files-before?
  (fn (self a b)
    (match
      ((null? b) #f)
      ((null? a) #t)
      ((int= (first a) (first b)) (self (rest a) (rest b)))
      (#t (int< (first a) (first b))))))

; The index of the last slash in BYTES, nil with none
(def %files-last-slash
  (fn (_ bytes)
    (let ((i (List find-index (fn (_ b) (int= b 47)) (List reverse bytes))))
      (if (null? i) () (int- (int- (List length bytes) 1) i)))))

; The files the pattern PAT names under PREFIX, in byte order, each
; (NAME . PATH), NAME its bytes past PREFIX: the regular files of PAT's
; directory, hidden ones passed over, whose names match the rest of PAT
; (C_SEAR).  A prefix that ends in part of a name is that part of every
; name in its directory.
(def files-matching
  (fn (_ prefix pat)
    (let ((t (%files-last-slash pat)))
      (let ((d (List append (%files-bytes prefix) (if (null? t) () (List take (int+ t 1) pat))))
            (tail (if (null? t) pat (List drop (int+ t 1) pat))))
        (let ((s (%files-last-slash d)))
          (let ((dir (match ((null? s) ".") ((int= s 0) "/") (#t (bytes->str (List take s d)))))
                (at (if (null? s) "" (bytes->str (List take (int+ s 1) d))))
                (lead (if (null? s) d (List drop (int+ s 1) d))))
            (let ((k (List length lead)))
              (if (not (eq? (File type dir) 'dir)) ()
                (List sort (fn (_ a b) (%files-before? (first a) (first b)))
                  (List filter (fn (_ x) (not (null? x)))
                    (List map
                      (fn (_ e)
                        (let ((bs (%files-bytes e)))
                          (when (and (int< k (List length bs)) (equal? (List take k bs) lead))
                            (let ((name (List drop k bs)) (path (Str8 append at e)))
                              (when (and (not (int= (first name) 46)) (%files-match? tail name)
                                         (eq? (File type path) 'file))
                                (pair name path))))))
                      (File list-dir dir))))))))))))

; The files FILES lists for PAT under PREFIX: those it matches when it
; has wildcards, else the one of its name, byte for byte
(def files-named
  (fn (_ prefix pat)
    (if (files-wild? pat) (files-matching prefix pat)
      (let ((t (%files-last-slash pat)))
        (let ((tail (if (null? t) pat (List drop (int+ t 1) pat))))
          (List filter (fn (_ x) (equal? (first x) tail)) (files-matching prefix pat)))))))

; Is there a regular file at PATH; is there anything at it
(def files-file? (fn (_ path) (eq? (File type path) 'file)))
(def files-there? (fn (_ path) (File exists? path)))

; The file at PATH deleted (C_DELE); renamed TO (C_RENA)
(def files-kill! (fn (_ path) (File unlink path)))
(def files-rename! (fn (_ path to) (File rename path to)))

; A directory entry's name as FILES shows it: its name, a dot or a blank,
; its extension, the name filled to 8 bytes and the extension to 3
(def files-shown
  (fn (_ name)
    (let ((p (%files-split name (%files-last-dot name))))
      (let ((pad (fn (_ bs n) (List append bs (List repeat (int- n (List length bs)) 32)))))
        (List append (if (int< 8 (List length (first p))) (first p) (pad (first p) 8))
                     (list (if (null? (rest p)) 32 46))
                     (if (int< 3 (List length (rest p))) (rest p) (pad (rest p) 3)))))))

(provide basic/files
  files-sector files-open files-mode files-col files-col! files-write! files-byte files-back!
  files-end? files-size files-loc files-length files-block files-block! files-get files-put!
  files-close! files-wild? files-matching files-named files-shown files-file? files-there? files-kill!
  files-rename! files-write-bytes! files-binary-byte files-record! files-width files-width!)
