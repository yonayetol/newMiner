use newminer_fixed::{parse_facts, Limits, Miner, Term};
use std::io::Write;

fn main() {
    if let Err(e) = run() {
        eprintln!("INCOMPLETE: {e}");
        std::process::exit(2);
    }
}
fn run() -> Result<(), String> {
    let args: Vec<_> = std::env::args().collect();
    if args.len() < 6 {
        return Err("depth is required; usage: newminer-fixed DATA SIZE SUPPORT DEPTH OUTPUT [MAX_STATES MAX_ROWS TIMEOUT_SECONDS [PREDICATE]]".into());
    }
    let k = args[2].parse().map_err(|_| "invalid size")?;
    let threshold = args[3].parse().map_err(|_| "invalid support")?;
    let depth: usize = args[4]
        .parse()
        .map_err(|_| "depth must be a nonnegative integer")?;
    let mut limits = Limits::default();
    if let Some(n) = args.get(6) {
        limits.states = n.parse().map_err(|_| "invalid state limit")?;
    }
    if let Some(n) = args.get(7) {
        limits.rows = n.parse().map_err(|_| "invalid row limit")?;
    }
    if let Some(n) = args.get(8) {
        limits.seconds = n.parse().map_err(|_| "invalid timeout")?;
    }
    if args.len() > 10 {
        return Err("too many arguments".into());
    }
    if std::path::Path::new(&args[5]).exists() {
        return Err("output already exists".into());
    }
    let start = std::time::Instant::now();
    let data = std::fs::read_to_string(&args[1]).map_err(|e| e.to_string())?;
    let mut facts = parse_facts(&data)?;
    if let Some(predicate) = args.get(9) {
        facts.retain(|fact| matches!(fact, Term::Expr(xs) if xs.first() == Some(&Term::Symbol(predicate.as_str().into()))));
    }
    if facts.len() >= 5_000 {
        limits.cache_rows = 1_000_000;
    }
    let cache_rows = limits.cache_rows;
    eprintln!(
        "config: input_facts={} cache_rows={cache_rows}",
        facts.len()
    );
    let mut miner = Miner::new(facts, limits)?;
    let results = match miner.mine(k, threshold, depth) {
        Ok(results) => results,
        Err(e) => {
            eprintln!("stats: {:?}", miner.stats);
            return Err(e);
        }
    };
    let mut out = std::fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&args[5])
        .map_err(|e| e.to_string())?;
    for (p, support) in &results {
        writeln!(
            out,
            "(expanded-conjunct {k} {} {support})",
            Term::Expr(p.clone().into()).render()
        )
        .map_err(|e| e.to_string())?;
    }
    out.flush().map_err(|e| e.to_string())?;
    println!("{{\"status\":\"complete\",\"algorithm\":\"fixed-k-v1\",\"facts\":{},\"cache_rows\":{cache_rows},\"size\":{k},\"support\":{threshold},\"depth\":{depth},\"conjunctions\":{},\"elapsed_s\":{},\"states\":{},\"frequent_states\":{},\"pruned_support\":{},\"pruned_ground\":{},\"pruned_bound\":{},\"domain_rejections\":{},\"duplicates\":{},\"query_cache_hits\":{},\"fact_checks\":{},\"join_pairs\":{},\"max_frontier\":{},\"max_relation_rows\":{},\"max_depth\":{},\"depth_cutoffs\":{}}}",
        miner.fact_count(), results.len(), start.elapsed().as_secs_f64(), miner.stats.states,
        miner.stats.frequent, miner.stats.pruned_support, miner.stats.pruned_ground, miner.stats.pruned_bound,
        miner.stats.domain_rejections, miner.stats.duplicates, miner.stats.query_cache_hits,
        miner.stats.fact_checks, miner.stats.join_pairs, miner.stats.max_frontier, miner.stats.max_relation_rows,
        miner.stats.max_depth, miner.stats.depth_cutoffs);
    Ok(())
}
