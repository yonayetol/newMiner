;; TEST-AUX ../../Pattern-miner-mm2/data/ugly-sodaDrinker.metta
;; TEST-AUX src/newminer.metta
;; TEST-STEPS 200000

(INPUT MIN-SUPPORT 2)

;; Pair: 5 ugly soda drinkers.  utility = 2*5 - 4 = 6.
(EXPECTED-RESULT compressive-pair
  (newminer-compressive 2 (sodaDrinker ugly) 5 6))

;; Triple: 4 ugly human soda drinkers. utility = 4*4 - 5 = 11.
(EXPECTED-RESULT compressive-triple
  (newminer-compressive 3 (human sodaDrinker ugly) 4 11))

(run-newminer)

(exec (newminer n000 call-newminer)
  (, (run-newminer)
     (DEF newminer-fn $source $sink))
  (O (+ (exec (newminer n001 run-newminer) $source $sink))))
