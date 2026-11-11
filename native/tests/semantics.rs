use newminer_fixed::{canonical, output_eligible, parse_facts, Limits, Miner, Term};

// Explicit ceiling above every complete specialization path in these fixtures.
const FULL_DEPTH: usize = 64;

fn v(n: usize) -> Term {
    Term::Var(n)
}
fn s(x: &str) -> Term {
    Term::Symbol(x.into())
}
fn e(xs: Vec<Term>) -> Term {
    Term::Expr(xs.into())
}
fn miner(data: &str) -> Miner {
    Miner::new(parse_facts(data).unwrap(), Limits::default()).unwrap()
}

#[test]
fn parser_is_ground_and_preserves_nested_data() {
    let facts = parse_facts("; ignored\n(R \"a b;()\"\n (DNA (gene 20)))").unwrap();
    assert_eq!(facts[0].render(), "(R \"a b;()\" (DNA (gene 20)))");
    for data in ["(R $x)", "(R a", ")", "\"bad", "!(run)"] {
        assert!(parse_facts(data).is_err(), "{data}");
    }
    assert!(parse_facts("(R \"$literal\")").is_ok());
}

#[test]
fn root_is_counted_without_a_cartesian_product() {
    let data = (0..1000).map(|i| format!("(R a{i})")).collect::<String>();
    let mut m = miner(&data);
    assert_eq!(m.support(&[v(0), v(1), v(2)]).unwrap(), 1_000_000_000);
    assert_eq!(m.stats.join_pairs, 0);
    assert!(m.stats.max_relation_rows <= 1000);
}

#[test]
fn depth_zero_evaluates_only_the_root_without_constructing_children() {
    let limits = Limits {
        states: 1,
        ..Limits::default()
    };
    let mut m = Miner::new(parse_facts("(R a) (S b)").unwrap(), limits).unwrap();
    assert!(m.mine(3, 1, 0).unwrap().is_empty());
    assert_eq!(m.stats.states, 1);
    assert_eq!(m.stats.frequent, 1);
    assert_eq!(m.stats.max_depth, 0);
    assert_eq!(m.stats.depth_cutoffs, 1);
    assert_eq!(m.stats.pruned_ground, 0);
    assert_eq!(m.stats.pruned_bound, 0);
    assert_eq!(m.stats.domain_rejections, 0);
    assert_eq!(m.stats.duplicates, 0);
}

#[test]
fn depth_one_stops_before_scheduling_a_grandchild() {
    let limits = Limits {
        states: 2,
        ..Limits::default()
    };
    let facts = parse_facts("(R a)").unwrap();
    let mut bounded = Miner::new(facts.clone(), limits.clone()).unwrap();
    let outputs = bounded.mine(1, 1, 1).unwrap();
    assert_eq!(outputs.len(), 1);
    assert_eq!(outputs.get(&canonical(&[e(vec![v(0), v(1)])])), Some(&1));
    assert_eq!(bounded.stats.states, 2);
    assert_eq!(bounded.stats.max_depth, 1);
    assert_eq!(bounded.stats.depth_cutoffs, 1);

    let mut deeper = Miner::new(facts, limits).unwrap();
    assert!(deeper.mine(1, 1, 2).unwrap_err().contains("state limit"));
}

#[test]
fn whole_nested_binding_preserves_the_shortest_specialization_route() {
    let data = "(R (N a) x y) (R (N a) x z)";
    let parent = canonical(&[e(vec![s("R"), e(vec![s("N"), s("a")]), v(0), v(1)])]);
    let child = canonical(&[e(vec![s("R"), e(vec![s("N"), s("a")]), s("x"), v(0)])]);
    let at_three = miner(data).mine(1, 1, 3).unwrap();
    assert_eq!(at_three.get(&parent), Some(&2));
    assert!(!at_three.contains_key(&child));
    let at_four = miner(data).mine(1, 1, 4).unwrap();
    assert_eq!(at_four.get(&child), Some(&2));
    // Constructing (N a) by shape and two atom bindings reaches the parent
    // later. Such a visit must not suppress the direct whole-subtree route.
    let at_five = miner(data).mine(1, 1, 5).unwrap();
    assert_eq!(at_five.get(&child), Some(&2));
    for (pattern, count) in at_three {
        assert_eq!(at_four.get(&pattern), Some(&count));
    }
    for (pattern, count) in at_four {
        assert_eq!(at_five.get(&pattern), Some(&count));
    }
}

#[test]
fn one_shape_specialization_updates_every_shared_occurrence() {
    let data = "(R (N a)) (S (N a))";
    let shared = e(vec![v(2), v(3)]);
    let pattern = canonical(&[e(vec![v(0), shared.clone()]), e(vec![v(1), shared])]);
    // Two outer shapes, one identification, one shared nested shape.
    assert!(!miner(data).mine(2, 1, 3).unwrap().contains_key(&pattern));
    assert_eq!(miner(data).mine(2, 1, 4).unwrap().get(&pattern), Some(&4));
}

#[test]
fn depth_ceiling_does_not_change_support_filtering() {
    let data = "(R a) (S a)";
    let all = miner(data).mine(1, 1, 3).unwrap();
    let frequent = miner(data).mine(1, 2, 3).unwrap();
    assert_eq!(
        frequent,
        all.into_iter().filter(|(_, count)| *count >= 2).collect()
    );
    let mut too_high = miner(data);
    assert!(too_high.mine(1, 3, 5).unwrap().is_empty());
    assert_eq!(too_high.stats.states, 1);
    assert_eq!(too_high.stats.pruned_support, 1);
    assert_eq!(too_high.stats.depth_cutoffs, 0);
}

#[test]
fn counts_repeated_facts_and_grouped_joins() {
    let mut m = miner("(I a x) (I a y) (I a z) (I b x) (I a x)");
    assert_eq!(m.fact_count(), 4);
    let outgoing = vec![e(vec![s("I"), v(0), v(1)]), e(vec![s("I"), v(0), v(2)])];
    let incoming = vec![e(vec![s("I"), v(0), v(1)]), e(vec![s("I"), v(2), v(1)])];
    assert_eq!(m.support(&outgoing).unwrap(), 10); // 3² + 1²
    assert_eq!(m.support(&incoming).unwrap(), 6); // 2² + 1² + 1²
}

#[test]
fn rare_clause_must_not_be_pruned_before_whole_query() {
    let mut m = miner("(R a b) (S a c) (S a d) (S a e)");
    let p = vec![e(vec![s("R"), v(0), v(1)]), e(vec![s("S"), v(0), v(2)])];
    assert_eq!(m.support(&p[..1]).unwrap(), 1);
    assert_eq!(m.support(&p).unwrap(), 3);
    let outputs = m.mine(2, 3, FULL_DEPTH).unwrap();
    assert_eq!(outputs.get(&canonical(&p)), Some(&3));
}

#[test]
fn output_connectivity_is_transitive_and_includes_nested_variables() {
    let p = vec![
        e(vec![s("R"), v(0)]),
        e(vec![s("S"), v(0), v(1)]),
        e(vec![s("T"), e(vec![s("DNA"), v(1)])]),
    ];
    assert!(output_eligible(&p));
    assert!(!output_eligible(&[v(0), v(1)]));
    assert!(!output_eligible(&[
        e(vec![s("R"), v(0)]),
        e(vec![s("S"), v(1)])
    ]));
    assert!(!output_eligible(&[e(vec![s("R"), s("a")])]));
    assert!(!output_eligible(&[p[0].clone(), p[0].clone()]));
}

#[test]
fn excludes_subtree_and_abstract_clauses_without_losing_descendants() {
    let subtree = vec![
        e(vec![s("R"), v(0)]),
        e(vec![s("S"), e(vec![s("R"), v(0)])]),
    ];
    assert!(!output_eligible(&subtree));
    let abstract_three = vec![
        e(vec![s("Inheritance"), v(0), v(1)]),
        e(vec![s("Inheritance"), v(0), s("pet")]),
        e(vec![s("Inheritance"), s("cat"), v(1)]),
    ];
    assert!(!output_eligible(&abstract_three));
    assert!(output_eligible(
        &[e(vec![v(0), v(0)]), e(vec![v(0), v(1)]),]
    ));
    let refined = vec![
        e(vec![s("Inheritance"), v(0), e(vec![s("Z"), v(2)])]),
        abstract_three[1].clone(),
        e(vec![s("Inheritance"), s("cat"), e(vec![s("Z"), v(2)])]),
    ];
    assert!(output_eligible(&refined));
    let mut miner = miner("(R (X a)) (R b) (S (R (X a)))");
    let still_valid = vec![
        e(vec![s("R"), e(vec![s("X"), v(0)])]),
        e(vec![s("S"), e(vec![s("R"), e(vec![s("X"), s("a")])])]),
    ];
    assert_eq!(miner.support(&still_valid).unwrap(), 1);
}

#[test]
fn every_clause_sharing_a_variable_must_pass_the_abstractness_check() {
    // B witnesses x, C witnesses y, but B also contains y at an incompatible
    // nested position. PeTTa's ALL-witnesses rule keeps A (and this output).
    let p = vec![
        e(vec![s("R"), v(0), v(1)]),
        e(vec![s("R"), v(0), e(vec![s("S"), v(1)])]),
        e(vec![s("R"), s("b"), v(1)]),
    ];
    assert!(output_eligible(&p));
    assert!(output_eligible(&canonical(&p)));
    let mut m = miner("(R a a) (R a (S a)) (R b a)");
    assert_eq!(m.support(&p).unwrap(), 1); // x=a, y=a
    assert_eq!(
        m.mine(3, 1, FULL_DEPTH).unwrap().get(&canonical(&p)),
        Some(&1)
    );
}

#[test]
fn frozen_variables_include_heads_and_repeated_occurrences() {
    // The third clause shares h, but it moves h from the head to an argument.
    // The second clause's good witness for h cannot override that conflict.
    let head_conflict = vec![
        e(vec![v(0), v(1), v(2)]),
        e(vec![v(0), v(1), s("a")]),
        e(vec![s("R"), v(0), v(2)]),
    ];
    assert!(output_eligible(&head_conflict));
    assert!(output_eligible(&[
        e(vec![s("R"), v(0), v(0)]),
        e(vec![s("R"), v(0), s("a")]),
        e(vec![s("R"), s("b"), v(0)]),
    ]));
    // A proper head witness and argument witness still remove a general clause.
    assert!(!output_eligible(&[
        e(vec![v(0), v(1)]),
        e(vec![v(0), s("a")]),
        e(vec![s("R"), v(1)]),
    ]));
}

#[test]
fn private_variables_and_specific_constants_do_not_become_redundant() {
    // The user's Ugly example: A introduces x; C's Bob/Inheritance constants
    // cannot match the more general A when testing whether C is abstract.
    let p = vec![
        e(vec![v(0), v(1), v(2)]),
        e(vec![v(0), v(3), s("ugly")]),
        e(vec![s("Inheritance"), s("Bob"), v(2)]),
    ];
    assert!(output_eligible(&p));
    // A variable appearing elsewhere is insufficient without compatible heads.
    assert!(output_eligible(&[
        e(vec![s("R"), v(0), v(1)]),
        e(vec![s("R"), v(0), s("a")]),
        e(vec![s("S"), v(1)]),
    ]));
}

#[test]
fn output_redundancy_does_not_prune_valid_specializations() {
    let parent = vec![
        e(vec![s("R"), v(0), v(1)]),
        e(vec![s("R"), v(0), s("a")]),
        e(vec![s("R"), s("b"), v(1)]),
    ];
    assert!(!output_eligible(&parent));
    // Exposing y as (S z) makes B incompatible as a witness for A's x.
    let child = vec![
        e(vec![s("R"), v(0), e(vec![s("S"), v(1)])]),
        parent[1].clone(),
        e(vec![s("R"), s("b"), e(vec![s("S"), v(1)])]),
    ];
    assert!(output_eligible(&child));
    let mut m = miner("(R c (S d)) (R c a) (R b (S d))");
    assert_eq!(
        m.mine(3, 1, FULL_DEPTH).unwrap().get(&canonical(&child)),
        Some(&1)
    );
}

#[test]
fn nested_expansion_and_sharing_are_global() {
    let mut m = miner("(R (DNA (gene 20))) (S (DNA (gene 20))) (S (DNA (gene 21)))");
    let parent = vec![e(vec![s("R"), v(0)]), e(vec![s("S"), v(0)])];
    let nested = e(vec![v(1), v(2)]);
    let child = vec![e(vec![s("R"), nested.clone()]), e(vec![s("S"), nested])];
    assert_eq!(m.support(&parent).unwrap(), 1);
    assert_eq!(m.support(&child).unwrap(), 1);
    assert!(m
        .mine(2, 1, FULL_DEPTH)
        .unwrap()
        .contains_key(&canonical(&child)));
}

#[test]
fn indexes_restrict_candidate_facts() {
    let mut m = miner("(R a x) (R b y) (S a z) (T (DNA a))");
    assert_eq!(m.support(&[e(vec![s("R"), s("a"), v(0)])]).unwrap(), 1);
    assert_eq!(m.stats.fact_checks, 1);
}

#[test]
fn canonicalization_keeps_slot_multiplicity() {
    let a = vec![e(vec![s("R"), v(7)]), e(vec![s("S"), v(7)])];
    let b = vec![e(vec![s("S"), v(2)]), e(vec![s("R"), v(2)])];
    assert_eq!(canonical(&a), canonical(&b));
    assert_eq!(canonical(&[v(0), v(0)]).len(), 2);
    assert_ne!(canonical(&[v(0), v(0)]), canonical(&[v(0), v(1)]));
}

#[test]
fn limits_fail_instead_of_returning_partial_results() {
    let limits = Limits {
        states: 1,
        ..Limits::default()
    };
    let mut m = Miner::new(parse_facts("(R a)").unwrap(), limits).unwrap();
    assert!(m
        .mine(2, 1, FULL_DEPTH)
        .unwrap_err()
        .contains("state limit"));
    let limits = Limits {
        rows: 1,
        ..Limits::default()
    };
    let mut m = Miner::new(parse_facts("(R a) (R b)").unwrap(), limits).unwrap();
    assert!(m.support(&[v(0)]).unwrap_err().contains("row limit"));
}

#[test]
fn variable_heads_are_outputs_not_hardcoded_predicates() {
    let mut m = miner("(R a) (S a)");
    let p = vec![e(vec![v(0), s("a")])];
    assert_eq!(
        m.mine(1, 2, FULL_DEPTH).unwrap().get(&canonical(&p)),
        Some(&2)
    );
}

#[test]
fn warm_queries_reuse_histograms_and_grouped_projections() {
    let mut m = miner("(R a x) (R a y) (R b x) (S a x)");
    let p = vec![e(vec![s("R"), v(0), v(1)]), e(vec![s("R"), v(0), v(2)])];
    assert_eq!(m.support(&p).unwrap(), 5);
    let scans = m.stats.histogram_rows;
    let facts = m.stats.fact_checks;
    let hits = m.stats.projection_cache_hits;
    for _ in 0..20 {
        assert_eq!(m.support(&p).unwrap(), 5);
    }
    assert_eq!(m.stats.histogram_rows, scans);
    assert_eq!(m.stats.fact_checks, facts);
    assert_eq!(m.stats.projection_cache_hits - hits, 40);
}

#[test]
fn disabling_caches_preserves_complete_results() {
    let facts = parse_facts("(R a b) (R b a) (S a b)").unwrap();
    let mut cached = Miner::new(facts.clone(), Limits::default()).unwrap();
    let mut uncached = Miner::new(
        facts,
        Limits {
            cache_rows: 0,
            ..Limits::default()
        },
    )
    .unwrap();
    assert_eq!(
        cached.mine(3, 1, FULL_DEPTH).unwrap(),
        uncached.mine(3, 1, FULL_DEPTH).unwrap()
    );
}

#[test]
fn tiny_lru_caches_preserve_complete_results() {
    let facts = parse_facts("(R a b) (R b a) (S a b)").unwrap();
    let mut cached = Miner::new(facts.clone(), Limits::default()).unwrap();
    let mut evicting = Miner::new(
        facts,
        Limits {
            cache_rows: 2,
            ..Limits::default()
        },
    )
    .unwrap();
    assert_eq!(
        cached.mine(3, 1, FULL_DEPTH).unwrap(),
        evicting.mine(3, 1, FULL_DEPTH).unwrap()
    );
}

#[test]
fn projected_counts_do_not_confuse_private_and_shared_columns() {
    let mut m = miner("(R a x) (R a y) (R b x)");
    let private = vec![e(vec![s("R"), v(0), v(1)]), e(vec![s("R"), v(2), v(3)])];
    let subject = vec![private[0].clone(), e(vec![s("R"), v(0), v(2)])];
    let object = vec![private[0].clone(), e(vec![s("R"), v(2), v(1)])];
    let identical = vec![private[0].clone(), private[0].clone()];
    for _ in 0..3 {
        assert_eq!(m.support(&private).unwrap(), 9);
        assert_eq!(m.support(&subject).unwrap(), 5);
        assert_eq!(m.support(&object).unwrap(), 5);
        assert_eq!(m.support(&identical).unwrap(), 3);
    }
}
