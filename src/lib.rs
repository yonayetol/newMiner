//! A deliberately narrow first experiment: unary, subject-anchored
//! `(Inheritance subject predicate)` conjunctions.
//!
//! The search is compression-first.  Support supplies a safe branch-and-bound
//! upper bound, but a candidate enters the learned library only when replacing
//! its non-overlapping occurrences shortens the corpus encoding.

use std::collections::{BTreeMap, BTreeSet};

pub type Fact = (String, String);

#[derive(Clone, Debug, Eq, Ord, PartialEq, PartialOrd)]
pub struct Candidate {
    pub predicates: Vec<String>,
    pub subjects: BTreeSet<String>,
}

#[derive(Clone, Debug)]
pub struct ScoredCandidate {
    pub candidate: Candidate,
    pub support: usize,
    pub covered_facts: usize,
    pub definition_cost: i64,
    pub utility: i64,
    pub upper_bound: i64,
}

#[derive(Clone, Debug)]
pub struct LibraryResult {
    pub raw_cost: i64,
    pub final_cost: i64,
    pub candidates_examined: usize,
    pub branches_pruned: usize,
    pub library: Vec<ScoredCandidate>,
}

/// Parses the intentionally small MeTTa subset emitted by `generate`.
pub fn parse_inheritance(input: &str) -> Result<Vec<Fact>, String> {
    let mut facts = BTreeSet::new();
    for (line_no, line) in input.lines().enumerate() {
        let line = line.trim();
        if line.is_empty() || line.starts_with(";;") {
            continue;
        }
        let words: Vec<_> = line.trim_matches(['(', ')']).split_whitespace().collect();
        if words.len() != 3 || words[0] != "Inheritance" {
            return Err(format!(
                "line {} is not `(Inheritance subject predicate)`: {line}",
                line_no + 1
            ));
        }
        facts.insert((words[1].to_string(), words[2].to_string()));
    }
    Ok(facts.into_iter().collect())
}

pub fn render_metta(facts: &[Fact]) -> String {
    facts
        .iter()
        .map(|(s, p)| format!("(Inheritance {s} {p})\n"))
        .collect()
}

fn index(facts: &[Fact]) -> BTreeMap<String, BTreeSet<String>> {
    let mut index = BTreeMap::<String, BTreeSet<String>>::new();
    for (subject, predicate) in facts {
        index
            .entry(predicate.clone())
            .or_default()
            .insert(subject.clone());
    }
    index
}

fn intersection(a: &BTreeSet<String>, b: &BTreeSet<String>) -> BTreeSet<String> {
    a.intersection(b).cloned().collect()
}

// Encoding: a raw fact costs 2 units.  A learned conjunction costs 2 at each
// call site (one call plus its anchored person), and 2 + k in the library.
// The constants are deliberately visible and will become experiment options
// once relational patterns are introduced.
fn definition_cost_of(literals: usize) -> i64 {
    2 + literals as i64
}
fn occurrence_saving(literals: usize) -> i64 {
    2 * (literals.saturating_sub(1) as i64)
}

/// Enumerates conjunctions with a vertical occurrence list.  `support` only
/// decreases on extension, giving the branch-and-bound upper bound used here.
pub fn enumerate(
    facts: &[Fact],
    min_support: usize,
    max_literals: usize,
) -> (Vec<ScoredCandidate>, usize) {
    let inverted = index(facts);
    let predicates: Vec<String> = inverted.keys().cloned().collect();
    let all_subjects: BTreeSet<String> = facts.iter().map(|(s, _)| s.clone()).collect();
    let mut result = Vec::new();
    let mut pruned = 0;

    fn visit(
        start: usize,
        predicates: &[String],
        inverted: &BTreeMap<String, BTreeSet<String>>,
        chosen: &mut Vec<String>,
        matches: &BTreeSet<String>,
        min_support: usize,
        max_literals: usize,
        result: &mut Vec<ScoredCandidate>,
        pruned: &mut usize,
    ) {
        for next in start..predicates.len() {
            let next_matches = intersection(matches, &inverted[&predicates[next]]);
            if next_matches.len() < min_support {
                *pruned += 1;
                continue;
            }
            chosen.push(predicates[next].clone());
            let k = chosen.len();
            if k >= 2 {
                let definition_cost = definition_cost_of(k);
                let utility = next_matches.len() as i64 * occurrence_saving(k) - definition_cost;
                // No extension can have more than this support or more than
                // `max_literals` literals.  A non-positive bound cannot ever
                // become a useful library entry.
                let upper_bound = next_matches.len() as i64 * occurrence_saving(max_literals)
                    - definition_cost_of(k);
                result.push(ScoredCandidate {
                    candidate: Candidate {
                        predicates: chosen.clone(),
                        subjects: next_matches.clone(),
                    },
                    support: next_matches.len(),
                    covered_facts: next_matches.len() * k,
                    definition_cost,
                    utility,
                    upper_bound,
                });
                if upper_bound <= 0 {
                    *pruned += 1;
                    chosen.pop();
                    continue;
                }
            }
            if k < max_literals {
                visit(
                    next + 1,
                    predicates,
                    inverted,
                    chosen,
                    &next_matches,
                    min_support,
                    max_literals,
                    result,
                    pruned,
                );
            }
            chosen.pop();
        }
    }

    visit(
        0,
        &predicates,
        &inverted,
        &mut Vec::new(),
        &all_subjects,
        min_support,
        max_literals,
        &mut result,
        &mut pruned,
    );
    (result, pruned)
}

/// Greedy rewriting: after an abstraction is selected, each of its facts is
/// unavailable to later abstractions.  This is the crucial distinction from
/// returning every frequent conjunction.
pub fn learn_library(
    facts: &[Fact],
    min_support: usize,
    max_literals: usize,
    iterations: usize,
) -> LibraryResult {
    let (candidates, branches_pruned) = enumerate(facts, min_support, max_literals);
    let raw_cost = facts.len() as i64 * 2;
    let mut uncovered: BTreeSet<Fact> = facts.iter().cloned().collect();
    let mut library = Vec::new();
    for _ in 0..iterations {
        let best = candidates
            .iter()
            .filter_map(|base| {
                let eligible: BTreeSet<String> = base
                    .candidate
                    .subjects
                    .iter()
                    .filter(|subject| {
                        base.candidate.predicates.iter().all(|predicate| {
                            uncovered.contains(&((*subject).clone(), predicate.clone()))
                        })
                    })
                    .cloned()
                    .collect();
                let uses = eligible.len();
                if uses < min_support {
                    return None;
                }
                let utility = uses as i64 * occurrence_saving(base.candidate.predicates.len())
                    - base.definition_cost;
                (utility > 0).then(|| ScoredCandidate {
                    candidate: Candidate {
                        predicates: base.candidate.predicates.clone(),
                        subjects: eligible,
                    },
                    support: uses,
                    covered_facts: uses * base.candidate.predicates.len(),
                    definition_cost: base.definition_cost,
                    utility,
                    upper_bound: base.upper_bound,
                })
            })
            .max_by(|a, b| {
                a.utility
                    .cmp(&b.utility)
                    .then_with(|| a.candidate.predicates.cmp(&b.candidate.predicates))
            });
        let Some(best) = best else { break };
        for subject in &best.candidate.subjects {
            for predicate in &best.candidate.predicates {
                uncovered.remove(&(subject.clone(), predicate.clone()));
            }
        }
        library.push(best);
    }
    let final_cost = uncovered.len() as i64 * 2
        + library
            .iter()
            .map(|item| item.definition_cost + item.support as i64 * 2)
            .sum::<i64>();
    LibraryResult {
        raw_cost,
        final_cost,
        candidates_examined: candidates.len(),
        branches_pruned,
        library,
    }
}

/// Deterministic 10,000-fact corpus.  The planted groups overlap deliberately
/// so a frequency-only list contains redundant conjunctions while compression
/// must choose a non-overlapping library.
pub fn soda_10k() -> (Vec<Fact>, String) {
    let people = 2_500usize;
    let mut facts = BTreeSet::<Fact>::new();
    let add = |facts: &mut BTreeSet<Fact>, person: usize, predicate: &str| {
        facts.insert((format!("person_{person:04}"), predicate.to_string()));
    };
    for i in 0..people {
        add(&mut facts, i, "human");
        add(&mut facts, i, if i < 1250 { "man" } else { "woman" });
    }
    for i in 0..400 {
        add(&mut facts, i, "ugly");
    }
    for i in 0..400 {
        add(&mut facts, i, "sodaDrinker");
    } // ugly ∧ man ∧ soda: 400
    for i in 1250..1550 {
        add(&mut facts, i, "coffeeDrinker");
        add(&mut facts, i, "ugly");
    } // ugly ∧ woman ∧ coffee: 300
    for i in 1950..2350 {
        add(&mut facts, i, "ugly");
    }
    for i in 1550..1800 {
        add(&mut facts, i, "sodaDrinker");
        add(&mut facts, i, "musicLover");
    } // woman ∧ soda ∧ music: 250
    for i in 1800..2200 {
        add(&mut facts, i, "sportLover");
    }
    let mut state = 0x5EED_10_u64;
    let noise = [
        "reads", "gardens", "codes", "travels", "draws", "runs", "cooks", "sings",
    ];
    while facts.len() < 10_000 {
        state = state
            .wrapping_mul(6364136223846793005)
            .wrapping_add(1442695040888963407);
        let person = ((state >> 16) as usize) % people;
        let predicate = noise[((state >> 40) as usize) % noise.len()];
        add(&mut facts, person, predicate);
    }
    let facts: Vec<_> = facts.into_iter().collect();
    let manifest = format!(
        "{{\n  \"seed\": \"0x5EED10K\",\n  \"facts\": {},\n  \"people\": 2500,\n  \"planted_patterns\": [\n    {{\"predicates\":[\"human\",\"man\",\"ugly\",\"sodaDrinker\"],\"support\":400}},\n    {{\"predicates\":[\"human\",\"woman\",\"ugly\",\"coffeeDrinker\"],\"support\":300}},\n    {{\"predicates\":[\"human\",\"woman\",\"sodaDrinker\",\"musicLover\"],\"support\":250}}\n  ]\n}}\n",
        facts.len()
    );
    (facts, manifest)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn parser_round_trips_metta() {
        let facts = vec![("a".into(), "human".into()), ("a".into(), "ugly".into())];
        assert_eq!(parse_inheritance(&render_metta(&facts)).unwrap(), facts);
    }
    #[test]
    fn generator_is_exactly_10k_and_contains_plants() {
        let (facts, _) = soda_10k();
        assert_eq!(facts.len(), 10_000);
        let (candidates, _) = enumerate(&facts, 200, 4);
        assert!(
            candidates
                .iter()
                .any(|x| x.candidate.predicates == ["human", "man", "sodaDrinker", "ugly"])
        );
        let mined = learn_library(&facts, 200, 4, 4);
        assert!(mined.final_cost < mined.raw_cost);
    }
    #[test]
    fn overlapping_candidates_are_rewritten_once() {
        let facts = parse_inheritance("(Inheritance a human)\n(Inheritance a man)\n(Inheritance a ugly)\n(Inheritance b human)\n(Inheritance b man)\n(Inheritance b ugly)\n").unwrap();
        let result = learn_library(&facts, 2, 3, 2);
        assert_eq!(result.library.len(), 1);
        assert_eq!(
            result.library[0].candidate.predicates,
            ["human", "man", "ugly"]
        );
    }
}
