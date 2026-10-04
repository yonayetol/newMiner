;; The runner supplies FACT data and these parameters in a separate aux file:
;; INPUT MIN-SUPPORT, INPUT MAX-SIZE (1..3). No example data or typed seeds.
(run-newminer-generic benchmark)
(exec (newminer start)
  (, (run-newminer-generic benchmark)
     (DEF generic-generator-fn $gp $gt)
     (DEF generic-topdown-fn $tp $tt))
  (O (+ (exec (newminer g000 discover) $gp $gt))
     (+ (exec (newminer g050 count-and-grow) $tp $tt))))
