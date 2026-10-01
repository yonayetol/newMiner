;; Run with the generated fixture passed as an auxiliary source.
(INPUT MIN-SUPPORT 200)
(INPUT MIN-UTILITY 1)
(INPUT MAX-SIZE 3)
(run-newminer)
(exec (newminer n000 call-newminer)
  (, (run-newminer)
     (DEF newminer-fn $source $sink))
  (O (+ (exec (newminer n001 run-newminer) $source $sink))))
