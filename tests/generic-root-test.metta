(INPUT MIN-SUPPORT 2)
(INPUT MAX-SIZE 1)

(FACT (Likes alice (Recipe tea (With soda))))
(FACT (Likes bob (Recipe tea (With soda))))

(run-newminer-generic root)

(exec (newminer test-generic-root)
  (, (run-newminer-generic root)
     (DEF generic-generator-fn $generator-p $generator-t)
     (DEF generic-topdown-fn $topdown-p $topdown-t))
  (O (+ (exec (newminer test-generic-root-run) $generator-p $generator-t))
     (+ (exec (newminer test-generic-root-count) $topdown-p $topdown-t))))
