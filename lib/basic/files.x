; # x-basic -- BASIC on x-lang
;
; ## lib/basic/files.x -- a sequential file a program opens
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A sequential file as GW-BASIC's disk driver keeps one (GIODSK.ASM): read
; from the host a buffer at a time, and written as it is printed.  A read
; ends at the file's physical end or at a Control-Z (DSKSIN), and every
; read after it ends there too (INCHSI's INCEOF).  CLOSE writes a
; Control-Z after what was written (DSKCLS).  OPEN for append writes from
; the file's first Control-Z, or its end where it has none (APPFIN).

(module basic/files)
(import x/type/list)
(import x/type/str)
(import x/type/dict)
(import x/sys/file)
(import x/core/doors int+ int< int= str-make str-byte-ref str-byte-len)

(def %files-size 512)

; ASCCTZ, the byte that ends a file's text
(def %files-ctl-z 26)

(def %files-make
  (fn (_ fd mode)
    (let ((f (Dict make)))
      (f set! (lit fd) fd)
      (f set! (lit mode) mode)
      (f set! (lit buf) (if (eq? mode (lit input)) (str-make %files-size) ()))
      (f set! (lit n) 0)
      (f set! (lit i) 0)
      ; a byte read from the host to look at and not yet taken, a byte
      ; put back by the reader (BAKCHR), and whether a read found the end
      (f set! (lit ahead) ())
      (f set! (lit back) ())
      (f set! (lit eof) #f)
      ; the print position (F_POS)
      (f set! (lit col) 0)
      f)))

; The next byte from the host, -1 at the physical end
(def %files-raw
  (fn (_ f)
    (let ((a (f get (lit ahead))))
      (if (not (null? a)) (do (f set! (lit ahead) ()) a)
        (do
          (unless (int< (f get (lit i)) (f get (lit n)))
            (let ((k (File read (f get (lit fd)) (f get (lit buf)) %files-size)))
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

; PATH opened for MODE, input, output or append: the file, or the code of
; the error the open raises.  An input file that is not there is FF; a
; file that cannot be made is FL, the error C_MAKE's failure gives.  An
; append file that is not there is made as output is (OPNFIL).
(def files-open
  (fn (_ path mode)
    (match
      ((eq? mode (lit input))
        (let ((fd (File open path 'rdonly)))
          (if (int< fd 0) "FF" (%files-make fd mode))))
      ((and (eq? mode (lit append)) (File exists? path))
        (let ((end (%files-text-end path)))
          (let ((fd (if (int< end 0) -1 (File open path 'wronly))))
            (if (int< fd 0) "FL"
              (do (File truncate fd end)
                  (File seek fd end)
                  (%files-make fd (lit output)))))))
      (#t
        (let ((fd (File open path (list 'wronly 'creat 'trunc))))
          (if (int< fd 0) "FL" (%files-make fd (lit output))))))))

; Input or output, as the file was opened; append is output
(def files-mode (fn (_ f) (f get (lit mode))))

; F's print position, and it set to COL
(def files-col (fn (_ f) (f get (lit col))))
(def files-col! (fn (_ f col) (f set! (lit col) col)))

; TEXT written to F
(def files-write!
  (fn (_ f text) (File write (f get (lit fd)) text (str-byte-len text))))

; The next byte F reads, -1 at its end
(def files-byte
  (fn (_ f)
    (let ((b (f get (lit back))))
      (match
        ((not (null? b)) (do (f set! (lit back) ()) b))
        ((f get (lit eof)) -1)
        (#t
          (let ((c (%files-raw f)))
            (if (or (int< c 0) (int= c %files-ctl-z))
              (do (f set! (lit eof) #t) -1)
              c)))))))

; Byte B put back, to be read again next
(def files-back! (fn (_ f b) (f set! (lit back) b)))

; Whether F is at its end (EOF, DSKEOF): not with a byte put back; else
; when a read found the end, or the next byte is a Control-Z or there is
; none
(def files-end?
  (fn (_ f)
    (match
      ((not (null? (f get (lit back)))) #f)
      ((f get (lit eof)) #t)
      (#t
        (let ((c (%files-raw f)))
          (f set! (lit ahead) c)
          (or (int< c 0) (int= c %files-ctl-z)))))))

; F closed, a Control-Z written after an output file's text
(def files-close!
  (fn (_ f)
    (when (eq? (f get (lit mode)) (lit output))
      (files-write! f (bytes->str (list %files-ctl-z))))
    (File close (f get (lit fd)))))

(provide basic/files files-open files-mode files-col files-col! files-write! files-byte files-back! files-end? files-close!)
