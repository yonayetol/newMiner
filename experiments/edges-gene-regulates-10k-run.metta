;; Local heterogeneous/nested edge benchmark.
;; The dataset is data/edges-gene-regulates-gene-10k.metta.
(INPUT MIN-SUPPORT 50)
(INPUT MAX-SIZE 2)

;; database(regulates(gene x, gene y), source)
(newminer-generic-seed database-regulates
 ((database (regulates (gene (var 0)) (gene (var 1))) (var 2))))

(run-newminer)

(exec (newminer n000 call-newminer)
  (, (run-newminer)
     (DEF newminer-fn $source $sink))
  (O (+ (exec (newminer n001 run-newminer) $source $sink))))
