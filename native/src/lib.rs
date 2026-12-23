//! Fixed-K whole-conjunction specialization over an isolated ground database.
//! No single-pattern mining stage and no dependencies on the legacy miner.
use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet, VecDeque};
use std::rc::Rc;
use std::time::{Duration, Instant};

#[derive(Clone, Debug, Eq, PartialEq, Ord, PartialOrd, Hash)]
pub enum Term {
    Var(usize),
    Symbol(Rc<str>),
    Expr(Rc<[Term]>),
}
pub type Pattern = Vec<Term>;
pub type Count = u128;
type Domains = BTreeMap<usize, Domain>;
pub type Result<T> = std::result::Result<T, String>;

/// Exact, compact search key. Symbols use database-local IDs, and every node
/// carries a type tag and variable-length integer payload; keys cannot collide through
/// rendering ambiguities such as a literal `(var N)` expression.
fn pattern_key(p: &[Term], symbols: &HashMap<Rc<str>, u32>) -> Vec<u8> {
    fn number(mut n: usize, out: &mut Vec<u8>) {
        while n >= 128 {
            out.push((n as u8 & 0x7f) | 0x80);
            n >>= 7;
        }
        out.push(n as u8);
    }
    fn append(term: &Term, symbols: &HashMap<Rc<str>, u32>, out: &mut Vec<u8>) {
        match term {
            Term::Var(v) => {
                out.push(0);
                number(*v, out);
            }
            Term::Symbol(s) => {
                out.push(1);
                let id = symbols
                    .get(s)
                    .expect("search symbol came from the database");
                number(*id as usize, out);
            }
            Term::Expr(xs) => {
                out.push(2);
                number(xs.len(), out);
                for x in xs.iter() {
                    append(x, symbols, out);
                }
            }
        }
    }
    let mut out = Vec::new();
    number(p.len(), &mut out);
    for clause in p {
        append(clause, symbols, &mut out);
    }
    out
}

#[cfg(test)]
mod key_tests {
    use super::{pattern_key, Term};
    use std::collections::HashMap;
    use std::rc::Rc;

    #[test]
    fn compact_keys_preserve_type_and_integer_boundaries() {
        let literal: Rc<str> = "var".into();
        let symbols = HashMap::from([(Rc::clone(&literal), 128)]);
        let patterns = [
            vec![Term::Var(127)],
            vec![Term::Var(128)],
            vec![Term::Symbol(Rc::clone(&literal))],
            vec![Term::Expr(vec![Term::Var(0)].into())],
            vec![Term::Expr(vec![Term::Symbol(literal), Term::Var(0)].into())],
        ];
        let keys: std::collections::HashSet<_> =
            patterns.iter().map(|p| pattern_key(p, &symbols)).collect();
        assert_eq!(keys.len(), patterns.len());
    }
}

impl Term {
    pub fn vars(&self, out: &mut BTreeSet<usize>) {
        match self {
            Self::Var(v) => {
                out.insert(*v);
            }
            Self::Expr(xs) => {
                for x in xs.iter() {
                    x.vars(out);
                }
            }
            _ => (),
        }
    }
    pub fn variables(&self) -> BTreeSet<usize> {
        let mut out = BTreeSet::new();
        self.vars(&mut out);
        out
    }
    fn replace(&self, id: usize, value: &Term) -> Self {
        match self {
            Self::Var(v) if *v == id => value.clone(),
            Self::Expr(xs) => Self::Expr(xs.iter().map(|x| x.replace(id, value)).collect()),
            _ => self.clone(),
        }
    }
    pub fn render(&self) -> String {
        match self {
            Self::Var(v) => format!("(var {v})"),
            Self::Symbol(s) => s.to_string(),
            Self::Expr(xs) => format!(
                "({})",
                xs.iter().map(Self::render).collect::<Vec<_>>().join(" ")
            ),
        }
    }
}

/// Ground S-expressions with line comments, quoted strings and multiline input.
/// Dollar-prefixed unquoted atoms are rejected, not silently made constants.
pub fn parse_facts(input: &str) -> Result<Vec<Term>> {
    fn read(
        chars: &[char],
        at: &mut usize,
        depth: usize,
        symbols: &mut HashMap<String, Rc<str>>,
    ) -> Result<Term> {
        if depth > 128 {
            return Err("input nesting exceeds 128 levels".into());
        }
        skip(chars, at);
        let c = *chars.get(*at).ok_or("unexpected end of input")?;
        *at += 1;
        if c == '(' {
            let mut items = Vec::new();
            loop {
                skip(chars, at);
                match chars.get(*at) {
                    Some(')') => {
                        *at += 1;
                        return Ok(Term::Expr(items.into()));
                    }
                    None => return Err("unterminated expression".into()),
                    _ => items.push(read(chars, at, depth + 1, symbols)?),
                }
            }
        }
        if c == ')' {
            return Err("unexpected closing parenthesis".into());
        }
        let mut token = String::from(c);
        if c == '"' {
            let mut escaped = false;
            loop {
                let c = *chars.get(*at).ok_or("unterminated quoted atom")?;
                *at += 1;
                token.push(c);
                if c == '"' && !escaped {
                    break;
                }
                escaped = c == '\\' && !escaped;
            }
        } else {
            while let Some(&c) = chars.get(*at) {
                if c.is_whitespace() || "();".contains(c) {
                    break;
                }
                token.push(c);
                *at += 1;
            }
            if token.starts_with('$') || token == "!" {
                return Err(
                    "expected raw ground facts, not variables or execution directives".into(),
                );
            }
        }
        let interned = symbols
            .entry(token)
            .or_insert_with_key(|s| Rc::from(s.as_str()));
        Ok(Term::Symbol(Rc::clone(interned)))
    }
    fn skip(chars: &[char], at: &mut usize) {
        loop {
            while chars.get(*at).is_some_and(|c| c.is_whitespace()) {
                *at += 1;
            }
            if chars.get(*at) != Some(&';') {
                break;
            }
            while chars.get(*at).is_some_and(|c| *c != '\n') {
                *at += 1;
            }
        }
    }
    let chars: Vec<_> = input.chars().collect();
    let mut at = 0;
    let mut facts = Vec::new();
    let mut symbols = HashMap::new();
    loop {
        skip(&chars, &mut at);
        if at == chars.len() {
            return Ok(facts);
        }
        facts.push(read(&chars, &mut at, 0, &mut symbols)?);
    }
}

pub fn canonical(pattern: &[Term]) -> Pattern {
    fn encode(t: &Term, labels: &mut BTreeMap<usize, usize>) -> Term {
        match t {
            Term::Var(v) => {
                let next = labels.len();
                Term::Var(*labels.entry(*v).or_insert(next))
            }
            Term::Expr(xs) => Term::Expr(xs.iter().map(|x| encode(x, labels)).collect()),
            _ => t.clone(),
        }
    }
    fn permute(xs: &mut Pattern, at: usize, best: &mut Option<Pattern>) {
        if at == xs.len() {
            let mut labels = BTreeMap::new();
            let key: Pattern = xs.iter().map(|t| encode(t, &mut labels)).collect();
            if best.as_ref().is_none_or(|b| &key < b) {
                *best = Some(key);
            }
        } else {
            for i in at..xs.len() {
                xs.swap(at, i);
                permute(xs, at + 1, best);
                xs.swap(at, i);
            }
        }
    }
    let mut best = None;
    permute(&mut pattern.to_vec(), 0, &mut best);
    best.unwrap()
}

pub fn output_eligible(p: &[Term]) -> bool {
    output_eligible_for_input(p, true)
}

fn output_eligible_for_input(p: &[Term], nested_facts: bool) -> bool {
    if p.is_empty()
        || p.iter()
            .any(|c| !matches!(c, Term::Expr(_)) || c.variables().is_empty())
    {
        return false;
    }
    if p.iter().collect::<HashSet<_>>().len() != p.len() {
        return false;
    }
    if nested_facts && has_subtree_clause(p) {
        return false;
    }
    let sets: Vec<_> = p.iter().map(Term::variables).collect();
    let mut reached = BTreeSet::from([0]);
    loop {
        let old = reached.len();
        for i in 0..p.len() {
            if reached.iter().any(|&j| !sets[i].is_disjoint(&sets[j])) {
                reached.insert(i);
            }
        }
        if reached.len() == old {
            // With only one distinct witness, covering every variable would
            // require an identical clause. Two witnesses require K >= 3.
            return old == p.len() && (p.len() < 3 || !has_abstract_clause(p, &sets));
        }
    }
}

fn contains_subtree(haystack: &Term, needle: &Term) -> bool {
    haystack == needle
        || matches!(haystack, Term::Expr(xs) if xs.iter().any(|x| contains_subtree(x, needle)))
}

/// Equality of the subtree survives every global variable specialization.
fn has_subtree_clause(p: &[Term]) -> bool {
    p.iter().enumerate().any(|(i, clause)| {
        p.iter()
            .enumerate()
            .any(|(j, other)| i != j && contains_subtree(other, clause))
    })
}

/// Match only candidate variables; witness variables are rigid target terms.
/// The returned coverage records which candidate variables stayed unchanged.
/// Requiring a variable in this set is equivalent to freezing it on both sides
/// before matching, including every repeated, nested and head occurrence.
fn witness_covers(
    candidate: &Term,
    witness: &Term,
    mapped: &mut BTreeMap<usize, Term>,
    covered: &mut BTreeSet<usize>,
) -> bool {
    match (candidate, witness) {
        (Term::Var(v), term) => {
            if let Some(previous) = mapped.get(v) {
                if previous != term {
                    return false;
                }
            } else {
                mapped.insert(*v, term.clone());
            }
            if term == candidate {
                covered.insert(*v);
            }
            true
        }
        (Term::Symbol(a), Term::Symbol(b)) => a == b,
        (Term::Expr(a), Term::Expr(b)) if a.len() == b.len() => a
            .iter()
            .zip(b.iter())
            .all(|(a, b)| witness_covers(a, b, mapped, covered)),
        _ => false,
    }
}

/// PeTTa's per-variable rule: every variable must occur in another clause, and
/// ALL other clauses containing it must be specializations with it held fixed.
/// One successful witness must not hide an incompatible witness. This is an
/// output filter only: further specialization can invalidate redundancy.
fn has_abstract_clause(p: &[Term], variables: &[BTreeSet<usize>]) -> bool {
    p.iter().enumerate().any(|(i, clause)| {
        let vars = &variables[i];
        !vars.is_empty() && {
            let mut covered = BTreeSet::new();
            for (j, witness) in p.iter().enumerate() {
                if i != j && !vars.is_disjoint(&variables[j]) {
                    let mut here = BTreeSet::new();
                    let mut mapped = BTreeMap::new();
                    if !witness_covers(clause, witness, &mut mapped, &mut here)
                        || !vars.intersection(&variables[j]).all(|v| here.contains(v))
                    {
                        return false;
                    }
                    covered.extend(here);
                }
            }
            vars.is_subset(&covered)
        }
    })
}

#[derive(Clone, Debug, Eq, PartialEq, Hash)]
enum Constraint {
    Shape(Vec<usize>, usize),
    Value(Vec<usize>, Term),
}

#[derive(Clone)]
struct Relation {
    vars: Vec<usize>,
    rows: Rc<BTreeMap<Vec<Term>, Count>>,
}

struct Histogram {
    values: BTreeMap<Term, Count>,
    shapes: BTreeSet<usize>,
    max_count: Count,
}

#[derive(Clone)]
struct Query {
    relation: Relation,
    histograms: Vec<Rc<Histogram>>,
    total: Count,
}

struct CachedQuery {
    query: Query,
    access: u64,
}

struct CachedProjection {
    relation: Relation,
    access: u64,
}

/// A lazy intersection of cached valuation histograms. Never clone whole
/// domains or rescan fact rows to construct bounds for another search state.
struct Domain {
    sources: Vec<Rc<Histogram>>,
    multiplier: Count,
}

impl Domain {
    fn values(&self) -> impl Iterator<Item = (&Term, Count)> {
        self.sources[0].values.iter().filter_map(|(value, n)| {
            let mut bound = self.multiplier.saturating_mul(*n);
            for h in &self.sources[1..] {
                bound = bound.saturating_mul(*h.values.get(value)?);
            }
            Some((value, bound))
        })
    }
    fn contains(&self, value: &Term) -> bool {
        self.sources.iter().all(|h| h.values.contains_key(value))
    }
    fn max_bound(&self) -> Count {
        self.sources
            .iter()
            .fold(self.multiplier, |n, h| n.saturating_mul(h.max_count))
    }
    fn shapes(&self) -> impl Iterator<Item = usize> + '_ {
        // An arity intersection is a conservative superset when values differ.
        // Every generated shape still receives exact whole-query evaluation.
        self.sources[0]
            .shapes
            .iter()
            .copied()
            .filter(|a| self.sources[1..].iter().all(|h| h.shapes.contains(a)))
    }
}

fn add(a: Count, b: Count) -> Result<Count> {
    a.checked_add(b).ok_or("support overflow (u128)".into())
}
fn mul(a: Count, b: Count) -> Result<Count> {
    a.checked_mul(b).ok_or("support overflow (u128)".into())
}

#[derive(Clone)]
pub struct Limits {
    pub states: usize,
    pub rows: usize,
    pub cache_rows: usize,
    pub seconds: u64,
}
impl Default for Limits {
    fn default() -> Self {
        Self {
            states: 200_000,
            rows: 200_000,
            cache_rows: 300_000,
            seconds: 300,
        }
    }
}

#[derive(Default, Debug)]
pub struct Stats {
    pub states: usize,
    pub frequent: usize,
    /// Greatest specialization depth of an evaluated state (the root is zero).
    pub max_depth: usize,
    /// Frequent states whose expansion stops at the requested depth ceiling.
    pub depth_cutoffs: usize,
    pub pruned_support: usize,
    pub pruned_ground: usize,
    pub pruned_bound: usize,
    pub domain_rejections: usize,
    pub duplicates: usize,
    pub query_cache_hits: usize,
    pub projection_cache_hits: usize,
    pub histogram_rows: usize,
    pub fact_checks: usize,
    pub join_pairs: usize,
    pub max_frontier: usize,
    pub max_relation_rows: usize,
}

pub struct Miner {
    facts: Vec<Term>,
    symbol_ids: HashMap<Rc<str>, u32>,
    nested_facts: bool,
    index: HashMap<Constraint, Vec<usize>>,
    cache: HashMap<Term, CachedQuery>,
    cache_age: BTreeMap<u64, Term>,
    cache_clock: u64,
    cache_rows: usize,
    projections: HashMap<(Term, Vec<usize>), CachedProjection>,
    projection_age: BTreeMap<u64, (Term, Vec<usize>)>,
    projection_clock: u64,
    projection_rows: usize,
    limits: Limits,
    deadline: Instant,
    pub stats: Stats,
}

impl Miner {
    pub fn new(facts: Vec<Term>, limits: Limits) -> Result<Self> {
        if limits.states == 0 || limits.rows == 0 || limits.seconds == 0 {
            return Err("state, row and time limits must be positive".into());
        }
        if facts.iter().any(|f| !f.variables().is_empty()) {
            return Err("non-ground database".into());
        }
        let deadline = Instant::now()
            .checked_add(Duration::from_secs(limits.seconds))
            .ok_or("invalid timeout")?;
        let facts: Vec<_> = facts
            .into_iter()
            .collect::<BTreeSet<_>>()
            .into_iter()
            .collect();
        fn collect_symbols(t: &Term, symbols: &mut HashMap<Rc<str>, u32>) -> Result<()> {
            match t {
                Term::Symbol(s) if !symbols.contains_key(s) => {
                    let id = u32::try_from(symbols.len()).map_err(|_| "too many symbols")?;
                    symbols.insert(Rc::clone(s), id);
                }
                Term::Expr(xs) => {
                    for x in xs.iter() {
                        collect_symbols(x, symbols)?;
                    }
                }
                _ => (),
            }
            Ok(())
        }
        let mut symbol_ids = HashMap::new();
        for fact in &facts {
            collect_symbols(fact, &mut symbol_ids)?;
        }
        let nested_facts = facts.iter().any(|fact| {
            matches!(fact, Term::Expr(xs) if xs.iter().any(|part| matches!(part, Term::Expr(_))))
        });
        let mut index: HashMap<Constraint, Vec<usize>> = HashMap::new();
        fn visit(
            t: &Term,
            path: &mut Vec<usize>,
            id: usize,
            index: &mut HashMap<Constraint, Vec<usize>>,
        ) {
            index
                .entry(Constraint::Value(path.clone(), t.clone()))
                .or_default()
                .push(id);
            if let Term::Expr(xs) = t {
                index
                    .entry(Constraint::Shape(path.clone(), xs.len()))
                    .or_default()
                    .push(id);
                for (i, x) in xs.iter().enumerate() {
                    path.push(i);
                    visit(x, path, id, index);
                    path.pop();
                }
            }
        }
        for (id, fact) in facts.iter().enumerate() {
            if Instant::now() >= deadline {
                return Err("time limit during index construction".into());
            }
            visit(fact, &mut Vec::new(), id, &mut index);
        }
        Ok(Self {
            facts,
            symbol_ids,
            nested_facts,
            index,
            cache: HashMap::new(),
            cache_age: BTreeMap::new(),
            cache_clock: 0,
            cache_rows: 0,
            projections: HashMap::new(),
            projection_age: BTreeMap::new(),
            projection_clock: 0,
            projection_rows: 0,
            limits,
            deadline,
            stats: Stats::default(),
        })
    }
    pub fn fact_count(&self) -> usize {
        self.facts.len()
    }
    fn check(&self) -> Result<()> {
        if Instant::now() >= self.deadline {
            Err("time limit reached; search incomplete".into())
        } else {
            Ok(())
        }
    }
    fn row_limit(&mut self, len: usize) -> Result<()> {
        self.stats.max_relation_rows = self.stats.max_relation_rows.max(len);
        self.check()?;
        if len > self.limits.rows {
            Err("intermediate row limit reached; search incomplete".into())
        } else {
            Ok(())
        }
    }
    fn relation(&mut self, clause: &Term) -> Result<Query> {
        self.check()?;
        if let Some(entry) = self.cache.get_mut(clause) {
            self.stats.query_cache_hits += 1;
            self.cache_age.remove(&entry.access);
            self.cache_clock = self
                .cache_clock
                .checked_add(1)
                .ok_or("cache clock overflow")?;
            entry.access = self.cache_clock;
            self.cache_age.insert(entry.access, clause.clone());
            return Ok(entry.query.clone());
        }
        fn constraints(t: &Term, path: &mut Vec<usize>, out: &mut Vec<Constraint>) {
            if t.variables().is_empty() {
                out.push(Constraint::Value(path.clone(), t.clone()));
            } else if let Term::Expr(xs) = t {
                out.push(Constraint::Shape(path.clone(), xs.len()));
                for (i, x) in xs.iter().enumerate() {
                    path.push(i);
                    constraints(x, path, out);
                    path.pop();
                }
            }
        }
        fn matching(p: &Term, f: &Term, bindings: &mut BTreeMap<usize, Term>) -> bool {
            match (p, f) {
                (Term::Var(v), f) => match bindings.get(v) {
                    Some(previous) => previous == f,
                    None => {
                        bindings.insert(*v, f.clone());
                        true
                    }
                },
                (Term::Expr(ps), Term::Expr(fs)) if ps.len() == fs.len() => ps
                    .iter()
                    .zip(fs.iter())
                    .all(|(p, f)| matching(p, f, bindings)),
                _ => p == f,
            }
        }
        let mut cs = Vec::new();
        constraints(clause, &mut Vec::new(), &mut cs);
        let mut ids = if cs.iter().any(|c| !self.index.contains_key(c)) {
            Vec::new()
        } else {
            cs.iter()
                .filter_map(|c| self.index.get(c))
                .min_by_key(|ids| ids.len())
                .cloned()
                .unwrap_or_else(|| (0..self.facts.len()).collect())
        };
        // Intersect postings starting from the smallest list, before structural
        // matching. Posting lists are sorted by construction (fact ID order).
        ids.retain(|id| cs.iter().all(|c| self.index[c].binary_search(id).is_ok()));
        let vars: Vec<_> = clause.variables().into_iter().collect();
        let mut rows = BTreeMap::new();
        for id in ids {
            self.check()?;
            self.stats.fact_checks += 1;
            let mut bindings = BTreeMap::new();
            if matching(clause, &self.facts[id], &mut bindings) {
                let key: Vec<_> = vars.iter().map(|v| bindings[v].clone()).collect();
                let count = rows.entry(key).or_insert(0);
                *count = add(*count, 1)?;
                self.row_limit(rows.len())?;
            }
        }
        let mut histograms = Vec::new();
        for i in 0..vars.len() {
            let mut values = BTreeMap::<Term, Count>::new();
            let mut shapes = BTreeSet::new();
            for (row, count) in &rows {
                self.stats.histogram_rows += 1;
                let n = values.entry(row[i].clone()).or_default();
                *n = add(*n, *count)?;
                if let Term::Expr(xs) = &row[i] {
                    shapes.insert(xs.len());
                }
            }
            let max_count = values.values().copied().max().unwrap_or(0);
            histograms.push(Rc::new(Histogram {
                values,
                shapes,
                max_count,
            }));
        }
        let total = rows.values().try_fold(0, |n, c| add(n, *c))?;
        let r = Query {
            relation: Relation {
                vars,
                rows: Rc::new(rows),
            },
            histograms,
            total,
        };
        if r.relation.rows.len() <= self.limits.cache_rows {
            while self.cache_rows + r.relation.rows.len() > self.limits.cache_rows
                || self.cache.len() >= 4096
            {
                let (&old_access, old_clause) = self
                    .cache_age
                    .first_key_value()
                    .ok_or("cache age index inconsistent")?;
                let old_clause = old_clause.clone();
                self.cache_age.remove(&old_access);
                let old = self
                    .cache
                    .remove(&old_clause)
                    .ok_or("cache age index inconsistent")?;
                self.cache_rows -= old.query.relation.rows.len();
            }
            self.cache_rows += r.relation.rows.len();
            self.cache_clock = self
                .cache_clock
                .checked_add(1)
                .ok_or("cache clock overflow")?;
            self.cache_age.insert(self.cache_clock, clause.clone());
            self.cache.insert(
                clause.clone(),
                CachedQuery {
                    query: r.clone(),
                    access: self.cache_clock,
                },
            );
        }
        Ok(r)
    }
    fn project(&mut self, r: Relation, keep: &BTreeSet<usize>) -> Result<Relation> {
        if r.vars.iter().all(|v| keep.contains(v)) {
            return Ok(r);
        }
        let positions: Vec<_> = r
            .vars
            .iter()
            .enumerate()
            .filter(|(_, v)| keep.contains(v))
            .map(|(i, _)| i)
            .collect();
        let vars = positions.iter().map(|&i| r.vars[i]).collect();
        let mut rows = BTreeMap::new();
        for (row, count) in r.rows.iter() {
            let key: Vec<_> = positions.iter().map(|&i| row[i].clone()).collect();
            let c = rows.entry(key).or_insert(0);
            *c = add(*c, *count)?;
            self.row_limit(rows.len())?;
        }
        Ok(Relation {
            vars,
            rows: Rc::new(rows),
        })
    }
    fn join(&mut self, a: Relation, b: Relation) -> Result<Relation> {
        let vars: Vec<_> = a
            .vars
            .iter()
            .chain(&b.vars)
            .copied()
            .collect::<BTreeSet<_>>()
            .into_iter()
            .collect();
        let common: Vec<_> = a
            .vars
            .iter()
            .filter(|v| b.vars.contains(v))
            .copied()
            .collect();
        let ai: Vec<_> = common
            .iter()
            .map(|v| a.vars.iter().position(|x| x == v).unwrap())
            .collect();
        let bi: Vec<_> = common
            .iter()
            .map(|v| b.vars.iter().position(|x| x == v).unwrap())
            .collect();
        let positions: Vec<_> = vars
            .iter()
            .map(|v| {
                (
                    a.vars.iter().position(|x| x == v),
                    b.vars.iter().position(|x| x == v),
                )
            })
            .collect();
        let mut groups: HashMap<Vec<Term>, Vec<(&Vec<Term>, Count)>> = HashMap::new();
        for (row, count) in b.rows.iter() {
            groups
                .entry(bi.iter().map(|&i| row[i].clone()).collect())
                .or_default()
                .push((row, *count));
        }
        let mut rows = BTreeMap::new();
        for (ar, ac) in a.rows.iter() {
            self.check()?;
            let key: Vec<_> = ai.iter().map(|&i| ar[i].clone()).collect();
            if let Some(matches) = groups.get(&key) {
                for (br, bc) in matches {
                    self.stats.join_pairs += 1;
                    let row: Vec<_> = positions
                        .iter()
                        .map(|&(ap, bp)| match ap {
                            Some(i) => ar[i].clone(),
                            None => br[bp.unwrap()].clone(),
                        })
                        .collect();
                    let c = rows.entry(row).or_insert(0);
                    *c = add(*c, mul(*ac, *bc)?)?;
                    self.row_limit(rows.len())?;
                }
            }
        }
        Ok(Relation {
            vars,
            rows: Rc::new(rows),
        })
    }
    fn count_relations(&mut self, p: &[Term], mut rs: Vec<Relation>) -> Result<Count> {
        if rs.iter().any(|r| r.rows.is_empty()) {
            return Ok(0);
        }
        // Sum out local variables before joining; disconnected factors become
        // scalars. This counts N^K without materializing the Cartesian product.
        let mut occurrences = BTreeMap::<usize, usize>::new();
        for r in &rs {
            for v in &r.vars {
                *occurrences.entry(*v).or_default() += 1;
            }
        }
        let shared: BTreeSet<_> = occurrences
            .iter()
            .filter(|(_, n)| **n > 1)
            .map(|(v, _)| *v)
            .collect();
        let mut projected = Vec::new();
        for (clause, r) in p.iter().zip(rs) {
            let key = (
                clause.clone(),
                r.vars
                    .iter()
                    .copied()
                    .filter(|v| shared.contains(v))
                    .collect(),
            );
            if let Some(cached) = self.projections.get_mut(&key) {
                self.stats.projection_cache_hits += 1;
                self.projection_age.remove(&cached.access);
                self.projection_clock = self
                    .projection_clock
                    .checked_add(1)
                    .ok_or("projection cache clock overflow")?;
                cached.access = self.projection_clock;
                self.projection_age.insert(cached.access, key);
                projected.push(cached.relation.clone());
                continue;
            }
            let r = self.project(r, &shared)?;
            if r.rows.len() <= self.limits.cache_rows {
                while self.projection_rows + r.rows.len() > self.limits.cache_rows
                    || self.projections.len() >= 8192
                {
                    let (&old_access, old_key) = self
                        .projection_age
                        .first_key_value()
                        .ok_or("projection cache age index inconsistent")?;
                    let old_key = old_key.clone();
                    self.projection_age.remove(&old_access);
                    let old = self
                        .projections
                        .remove(&old_key)
                        .ok_or("projection cache age index inconsistent")?;
                    self.projection_rows -= old.relation.rows.len();
                }
                self.projection_rows += r.rows.len();
                self.projection_clock = self
                    .projection_clock
                    .checked_add(1)
                    .ok_or("projection cache clock overflow")?;
                self.projection_age
                    .insert(self.projection_clock, key.clone());
                self.projections.insert(
                    key,
                    CachedProjection {
                        relation: r.clone(),
                        access: self.projection_clock,
                    },
                );
            }
            projected.push(r);
        }
        rs = projected;
        while rs.iter().any(|r| !r.vars.is_empty()) {
            self.check()?;
            // Eliminate a cheap shared variable first; output order is unrelated.
            let all: BTreeSet<_> = rs.iter().flat_map(|r| r.vars.iter().copied()).collect();
            let v = *all
                .iter()
                .min_by_key(|v| {
                    rs.iter()
                        .filter(|r| r.vars.contains(v))
                        .map(|r| r.rows.len())
                        .fold(1usize, usize::saturating_mul)
                })
                .unwrap();
            let (mut bucket, mut rest): (Vec<_>, Vec<_>) =
                rs.into_iter().partition(|r| r.vars.contains(&v));
            bucket.sort_by_key(|r| r.rows.len());
            let mut combined = bucket.remove(0);
            for next in bucket {
                combined = self.join(combined, next)?;
            }
            let keep = combined.vars.iter().copied().filter(|x| *x != v).collect();
            rest.push(self.project(combined, &keep)?);
            rs = rest;
        }
        rs.iter().try_fold(1, |n, r| {
            mul(n, r.rows.values().next().copied().unwrap_or(0))
        })
    }
    fn evaluate(&mut self, p: &[Term]) -> Result<(Count, Domains)> {
        let queries = p
            .iter()
            .map(|c| self.relation(c))
            .collect::<Result<Vec<_>>>()?;
        let mut domains: Domains = BTreeMap::new();
        for q in &queries {
            for (i, v) in q.relation.vars.iter().enumerate() {
                domains
                    .entry(*v)
                    .or_insert_with(|| Domain {
                        sources: Vec::new(),
                        multiplier: 1,
                    })
                    .sources
                    .push(Rc::clone(&q.histograms[i]));
            }
        }
        for (v, domain) in &mut domains {
            domain.sources.sort_by_key(|h| h.values.len());
            domain.multiplier = queries
                .iter()
                .filter(|q| !q.relation.vars.contains(v))
                .fold(1u128, |n, q| n.saturating_mul(q.total));
        }
        Ok((
            self.count_relations(p, queries.into_iter().map(|q| q.relation).collect())?,
            domains,
        ))
    }
    pub fn support(&mut self, p: &[Term]) -> Result<Count> {
        let rs = p
            .iter()
            .map(|c| self.relation(c).map(|q| q.relation))
            .collect::<Result<Vec<_>>>()?;
        self.count_relations(p, rs)
    }
    /// Mine every eligible frequent state within `depth` specialization steps.
    /// The initial K-clause root is at zero; each existing global substitution
    /// (value binding, shape exposure, or variable identification) costs one.
    pub fn mine(
        &mut self,
        k: usize,
        threshold: Count,
        depth: usize,
    ) -> Result<BTreeMap<Pattern, Count>> {
        if !(1..=3).contains(&k) || threshold == 0 {
            return Err("require size 1..3 and positive support".into());
        }
        let root: Pattern = (0..k).map(Term::Var).collect();
        let mut seen = HashSet::from([pattern_key(&root, &self.symbol_ids)]);
        // FIFO discovery gives each canonical state its shortest reachable
        // depth. A deeper route must not consume a shallower route's remaining
        // specialization budget (e.g. building a ground expression piecemeal
        // versus binding that complete observed expression in one step).
        let mut frontier = VecDeque::from([(root, None, 0usize)]);
        let mut outputs = BTreeMap::new();
        let started = Instant::now();
        while let Some((p, parent_support, current_depth)) = frontier.pop_front() {
            self.check()?;
            self.stats.states += 1;
            self.stats.max_depth = self.stats.max_depth.max(current_depth);
            if self.stats.states.is_multiple_of(100_000) {
                eprintln!(
                    "progress: states={} frequent={} outputs={} seen={} elapsed_s={:.1}",
                    self.stats.states,
                    self.stats.frequent,
                    outputs.len(),
                    seen.len(),
                    started.elapsed().as_secs_f64()
                );
            }
            let at_ceiling = current_depth >= depth;
            // Ceiling states still receive their ordinary exact support and
            // output checks, but need no domains for generating children.
            let (support, domains) = if at_ceiling {
                (self.support(&p)?, Domains::new())
            } else {
                self.evaluate(&p)?
            };
            if parent_support.is_some_and(|n| support > n) {
                return Err("specialization increased support".into());
            }
            if support < threshold {
                self.stats.pruned_support += 1;
                continue;
            }
            self.stats.frequent += 1;
            if output_eligible_for_input(&p, self.nested_facts) {
                outputs.insert(p.clone(), support);
            }
            if at_ceiling {
                self.stats.depth_cutoffs += 1;
                continue;
            }
            // current_depth < depth, so this addition cannot overflow even
            // when the caller supplies usize::MAX as the finite ceiling.
            let child_depth = current_depth + 1;
            let mut schedule = |child: Pattern, stats: &mut Stats| -> Result<()> {
                if Instant::now() >= self.deadline {
                    return Err("time limit reached; search incomplete".into());
                }
                if child.iter().any(|c| c.variables().is_empty()) {
                    stats.pruned_ground += 1;
                    return Ok(());
                }
                if self.nested_facts && has_subtree_clause(&child) {
                    stats.pruned_ground += 1;
                    return Ok(());
                }
                let child = canonical(&child);
                let key = pattern_key(&child, &self.symbol_ids);
                if seen.contains(&key) {
                    stats.duplicates += 1;
                    return Ok(());
                }
                if seen.len() >= self.limits.states {
                    return Err("state limit reached; search incomplete".into());
                }
                seen.insert(key);
                frontier.push_back((child, Some(support), child_depth));
                stats.max_frontier = stats.max_frontier.max(frontier.len());
                Ok(())
            };
            let fresh = domains.keys().max().map_or(0, |v| v + 1);
            for (&v, values) in &domains {
                let would_ground_clause = p.iter().any(|c| c.variables() == BTreeSet::from([v]));
                if would_ground_clause {
                    self.stats.pruned_ground += values.sources[0].values.len();
                } else if values.max_bound() < threshold {
                    self.stats.pruned_bound += values.sources[0].values.len();
                } else {
                    for (value, upper_bound) in values.values() {
                        if upper_bound < threshold {
                            self.stats.pruned_bound += 1;
                            continue;
                        }
                        schedule(
                            p.iter().map(|t| t.replace(v, value)).collect(),
                            &mut self.stats,
                        )?;
                    }
                }
                for arity in values.shapes() {
                    let value = Term::Expr((fresh..fresh + arity).map(Term::Var).collect());
                    schedule(
                        p.iter().map(|t| t.replace(v, &value)).collect(),
                        &mut self.stats,
                    )?;
                }
            }
            let ids: Vec<_> = domains.keys().copied().collect();
            for (i, &v) in ids.iter().enumerate() {
                for &w in &ids[i + 1..] {
                    let (small, large) = if domains[&v].sources[0].values.len()
                        <= domains[&w].sources[0].values.len()
                    {
                        (&domains[&v], &domains[&w])
                    } else {
                        (&domains[&w], &domains[&v])
                    };
                    if !small.values().any(|(value, _)| large.contains(value)) {
                        self.stats.domain_rejections += 1;
                        continue;
                    }
                    schedule(
                        p.iter().map(|t| t.replace(w, &Term::Var(v))).collect(),
                        &mut self.stats,
                    )?;
                }
            }
        }
        Ok(outputs)
    }
}
