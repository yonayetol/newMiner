use newminer::{LibraryResult, learn_library, parse_inheritance, render_metta, soda_10k};
use std::{env, fs, path::Path};

fn usage() -> ! {
    eprintln!(
        "Usage:\n  newminer generate [--out data/ugly-soda-10k.metta] [--manifest data/ugly-soda-10k.manifest.json]\n  newminer mine --input FILE [--min-support 200] [--max-literals 4] [--iterations 4] [--trace reports/soda-10k.md]"
    );
    std::process::exit(2)
}
fn flag(args: &[String], name: &str, default: &str) -> String {
    args.iter()
        .position(|arg| arg == name)
        .and_then(|i| args.get(i + 1))
        .cloned()
        .unwrap_or_else(|| default.to_string())
}
fn write(path: &str, contents: String) -> Result<(), String> {
    if let Some(parent) = Path::new(path).parent() {
        fs::create_dir_all(parent).map_err(|e| e.to_string())?;
    }
    fs::write(path, contents).map_err(|e| e.to_string())
}
fn report(result: &LibraryResult) -> String {
    let mut out = format!(
        "# newminer compression trace\n\nRaw encoding: {} units  \nFinal encoding: {} units  \nCompression: {:.2}x  \nCandidates examined: {}  \nBranches pruned: {}\n\n| # | conjunction | uses | utility | definition cost |\n| ---: | --- | ---: | ---: | ---: |\n",
        result.raw_cost,
        result.final_cost,
        result.raw_cost as f64 / result.final_cost as f64,
        result.candidates_examined,
        result.branches_pruned
    );
    for (i, item) in result.library.iter().enumerate() {
        out.push_str(&format!(
            "| {} | `{}` | {} | {} | {} |\n",
            i + 1,
            item.candidate.predicates.join(" ∧ "),
            item.support,
            item.utility,
            item.definition_cost
        ));
    }
    out
}
fn main() -> Result<(), String> {
    let args: Vec<String> = env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("generate") => {
            let out = flag(&args, "--out", "data/ugly-soda-10k.metta");
            let manifest = flag(&args, "--manifest", "data/ugly-soda-10k.manifest.json");
            let (facts, metadata) = soda_10k();
            write(&out, render_metta(&facts))?;
            write(&manifest, metadata)?;
            println!("generated {} facts at {out}", facts.len());
        }
        Some("mine") => {
            let input = args
                .iter()
                .position(|arg| arg == "--input")
                .and_then(|i| args.get(i + 1))
                .unwrap_or_else(|| usage());
            let min_support = flag(&args, "--min-support", "200")
                .parse()
                .map_err(|_| "invalid --min-support".to_string())?;
            let max_literals = flag(&args, "--max-literals", "4")
                .parse()
                .map_err(|_| "invalid --max-literals".to_string())?;
            let iterations = flag(&args, "--iterations", "4")
                .parse()
                .map_err(|_| "invalid --iterations".to_string())?;
            let trace = flag(&args, "--trace", "reports/soda-10k.md");
            let facts = parse_inheritance(&fs::read_to_string(input).map_err(|e| e.to_string())?)?;
            let result = learn_library(&facts, min_support, max_literals, iterations);
            write(&trace, report(&result))?;
            println!("{}", report(&result));
            println!("wrote trace to {trace}");
        }
        _ => usage(),
    }
    Ok(())
}
