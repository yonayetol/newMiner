;; One step remains. R and S are already connected. Either of their
;; variables may connect T, but merging two variables within R cannot help.
(fd-config 3 1 5)
(fd-predicate-mode false)
(fd-can-grow 4 ((R (var 0) (var 1)) (S (var 1)) (T (var 2))) true)
;; The isolated variable can also be the smaller endpoint.
(fd-can-grow 4 ((U (var 0)) (V (var 1)) (W (var 1) (var 2))) true)
;; With three separate components two steps suffice. Both must be bridges.
(fd-can-grow 3 ((X (var 0) (var 1)) (Y (var 2)) (Z (var 3))) true)
(exec (fd s000 generate)
  (, (DEF fd-generate-fn $p $t))
  (O (+ (exec (fd s001 generate) $p $t))))
(exec (fd s249 inspect)
  (, (fd-pair $d $pattern $v $w true))
  (O (+ (bridge $pattern $v $w))))
