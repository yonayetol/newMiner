;; Aligned baseline: current MM2 frequent miner over the exact newminer soda-10K
;; fixture. The benchmark runner supplies the existing miner sources as aux paths.
(INPUT DB db)
(INPUT MIN-SUPPORT 200)
(INPUT MAX-SIZE 3)
(INPUT SUPPORT-MODE cached)
(exec (freq f000 materialize-facts)
  (, (Inheritance $entity $class))
  (O (+ (FACT (Inheritance $entity $class)))))
(run-frequent-pattern-miner freq-soda-10k (Inheritance $x $y))
(exec (freq f001 start)
  (, (run-frequent-pattern-miner freq-soda-10k (Inheritance $x $y))
     (DEF frequent-pattern-miner-fn $source $sink))
  (O (+ (exec (freq f002 run) $source $sink))))
