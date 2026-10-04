;; Regression: discover both variable arguments and deeper nested structure.
;; Neither the whole argument nor its constructor is supplied as a seed.
(INPUT MIN-SUPPORT 2)
(INPUT MAX-SIZE 1)

(FACT (regulates (gene a) (gene b)))
(FACT (regulates (gene c) (gene d)))

(run-newminer-generic nested-regulates)

(exec (newminer test-generic-regulates)
  (, (run-newminer-generic nested-regulates)
     (DEF generic-generator-fn $generator-p $generator-t)
     (DEF generic-topdown-fn $topdown-p $topdown-t))
  (O (+ (exec (newminer test-generic-regulates-run) $generator-p $generator-t))
     (+ (exec (newminer test-generic-regulates-count) $topdown-p $topdown-t))))
