#!/usr/bin/env node
// check-phase-contract-impl.js — Node implementation for check-phase-contract.sh
//
// Validates post-conditions for a phase defined in .apeekkit/contracts/phase-contracts.yaml.
//
// Usage: node check-phase-contract-impl.js --phase PHASE_X --feature-dir FEATURE_DIR [--format diagnostic|json|summary] [--mode LANDING|FULL]
//
// Exit codes: 0 = all pass, 1 = one or more fail (severity block), 2 = fatal error (bad args, missing YAML)
// Warning-only fails (severity: warn) still return exit 0 but are reported.
//
// Output (default, --format=summary): human-readable lines per post_condition.
// Output --format=json: machine-readable JSON array with per-check results.
// Output --format=diagnostic: concise multiline suitable for retry-context injection into LLM prompt.

"use strict";

const fs = require("fs");
const path = require("path");
const yaml = require("yaml");

// ── args ─────────────────────────────────────────────────────────────────────
const argv = process.argv.slice(2);
const opts = {
  phase: null,
  featureDir: null,
  format: "summary",
  mode: "LANDING",
};
for (let i = 0; i < argv.length; i++) {
  const k = argv[i];
  if (k === "--phase") opts.phase = argv[++i];
  else if (k === "--feature-dir") opts.featureDir = argv[++i];
  else if (k === "--format") opts.format = argv[++i];
  else if (k === "--mode") opts.mode = argv[++i];
}
if (!opts.phase || !opts.featureDir) {
  console.error(
    "Usage: check-phase-contract-impl.js --phase PHASE_X --feature-dir DIR [--format summary|json|diagnostic] [--mode LANDING|FULL]",
  );
  process.exit(2);
}

// ── locate repo root + YAML ──────────────────────────────────────────────────
// Use realpath to resolve junction/symlink — script may be invoked via a junction
// (consumer projects symlink .apeekkit/scripts → apeek-kit/.apeekkit/scripts), and we
// want to find apeek-kit's own contracts/, not the consumer's.
const realScriptPath = (() => {
  try {
    return fs.realpathSync(__filename);
  } catch (_) {
    return __filename;
  }
})();
const scriptDir = path.dirname(realScriptPath);
const repoRoot = path.resolve(scriptDir, "..", "..", "..");
const yamlPath = path.join(
  repoRoot,
  ".apeekkit",
  "contracts",
  "phase-contracts.yaml",
);
if (!fs.existsSync(yamlPath)) {
  console.error(`phase-contracts.yaml not found at ${yamlPath}`);
  process.exit(2);
}
const contracts = yaml.parse(fs.readFileSync(yamlPath, "utf8"));
const phaseDef = contracts.phases?.[opts.phase];
if (!phaseDef) {
  // Not every phase has contracts — treat as pass (no-op).
  if (opts.format === "json")
    console.log(
      JSON.stringify({ phase: opts.phase, checks: [], status: "no_contract" }),
    );
  else if (opts.format === "summary")
    console.log(`[no contract for ${opts.phase}]`);
  process.exit(0);
}

// ── helpers ──────────────────────────────────────────────────────────────────
function expandTemplate(s, ctx) {
  return s
    .replace(/\{FEATURE_DIR\}/g, ctx.featureDir)
    .replace(/\{stem\}/g, ctx.stem || "")
    .replace(/\{kebab\}/g, ctx.kebab || "");
}

function pascalToKebab(s) {
  return s
    .replace(/([a-z])([A-Z])/g, "$1-$2")
    .replace(/^-/, "")
    .toLowerCase();
}

function expandBraces(pattern) {
  // FIX-028 audit finding — expand brace-glob like `*.{svg,png,jpg}` into multiple
  // patterns so globToFiles recurses each variant separately. Pre-existing bug:
  // `public/images/**/*.{svg,png,jpg,webp}` in YAML matched 0 files because
  // minimatch-less implementation treated `{...}` literally.
  const m = pattern.match(/^([^{]*)\{([^}]+)\}(.*)$/);
  if (!m) return [pattern];
  const [, prefix, inner, suffix] = m;
  const variants = inner.split(",").map((v) => v.trim());
  return variants.flatMap((v) => expandBraces(prefix + v + suffix));
}

function globToFiles(pattern, excludePatterns = []) {
  // Expand brace-glob first (FIX-028 audit): `a/*.{svg,png}` → `[a/*.svg, a/*.png]`
  const patterns = expandBraces(pattern);
  if (patterns.length > 1) {
    const all = patterns.flatMap((p) => globToFiles(p, excludePatterns));
    return Array.from(new Set(all));
  }
  // Minimal glob support: `**`, `*`, literal path. Implemented by recursive fs walk.
  const star2 = pattern.includes("**");
  const norm = pattern.replace(/\\/g, "/");
  const parts = norm.split("/");
  const baseParts = [];
  let wildStart = -1;
  for (let i = 0; i < parts.length; i++) {
    if (parts[i].includes("*")) {
      wildStart = i;
      break;
    }
    baseParts.push(parts[i]);
  }
  const base = baseParts.join("/") || ".";
  if (wildStart === -1) {
    return fs.existsSync(pattern) ? [pattern] : [];
  }
  const rest = parts.slice(wildStart);
  const results = [];
  walk(base, rest, results);
  function walk(dir, rest, out) {
    if (!fs.existsSync(dir)) return;
    const stat = fs.statSync(dir);
    if (!stat.isDirectory()) return;
    const [head, ...tail] = rest;
    const entries = fs.readdirSync(dir);
    for (const e of entries) {
      const full = path.join(dir, e);
      const st = fs.statSync(full);
      if (head === "**") {
        // Match any number of dirs
        if (st.isDirectory()) {
          walk(full, rest, out); // ** may stay
          if (tail.length) walk(full, tail, out); // or advance
        } else if (tail.length === 0 || matchGlob(e, tail[0])) {
          out.push(full.replace(/\\/g, "/"));
        }
      } else if (matchGlob(e, head)) {
        if (tail.length === 0) {
          if (!st.isDirectory()) out.push(full.replace(/\\/g, "/"));
        } else if (st.isDirectory()) {
          walk(full, tail, out);
        }
      }
    }
  }
  function matchGlob(name, pat) {
    if (pat === "*") return true;
    if (pat === "**") return true;
    // Convert glob to regex
    const re = new RegExp(
      "^" + pat.replace(/[.+^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*") + "$",
    );
    return re.test(name);
  }
  // FIX-036: deduplicate — `**` recursion adds files via both "stay" and "advance"
  // code paths, so a single file may appear twice in `results`.
  const unique = Array.from(new Set(results));
  // Apply excludes
  if (excludePatterns.length === 0) return unique;
  return unique.filter((f) => {
    const base = path.basename(f);
    return !excludePatterns.some((ex) => matchGlob(base, ex));
  });
  function matchGlob(name, pat) {
    const re = new RegExp(
      "^" + pat.replace(/[.+^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*") + "$",
    );
    return re.test(name);
  }
}

function readFileSafe(p) {
  try {
    return fs.readFileSync(p, "utf8");
  } catch (e) {
    return null;
  }
}

/**
 * Extract body of a markdown `## Heading` section — from the heading line
 * up to (but not including) the next `## ` heading or end-of-file.
 *
 * SINGLE SOURCE OF TRUTH for section extraction. Any gate that needs to
 * scope its regex to a markdown section body MUST use this helper.
 *
 * FIX-035: hardened after FIX-034 incident (`'m'` flag + `(?=$)` silently
 * truncated body to just the heading line — `asset-usage-ratio` gate was
 * pass-skipping without warning). The strict-EOF anchor `$(?![\r\n])`
 * combined with absence of `'m'` flag ensures `$` means end-of-input.
 * NEVER inline a section regex in a handler — always call this helper.
 * Static lint `s47-regex-patterns-lint` enforces this invariant.
 *
 * @param {string} content — full file content
 * @param {string} heading — literal `## Heading` string (will be regex-escaped)
 * @returns {string} section body including heading, or '' if not found
 */
function extractSection(content, heading) {
  if (content == null || !heading) return "";
  const re = new RegExp(
    `${escapeRegex(heading)}[\\s\\S]*?(?=\\n## |$(?![\\r\\n]))`,
  );
  const m = content.match(re);
  return m ? m[0] : "";
}

// ── check implementations ────────────────────────────────────────────────────
const CHECKS = {
  'file-exists': (cfg, ctx) => {
    const target = expandTemplate(cfg.target, ctx);
    const ok = fs.existsSync(target);
    return { pass: ok, detail: ok ? `${target} exists` : `missing: ${target}` };
  },

  'min-file-size': (cfg, ctx) => {
    const min = cfg.min_bytes || 0;
    const targets = cfg.target_glob
      ? globToFiles(expandTemplate(cfg.target_glob, ctx))
      : [expandTemplate(cfg.target, ctx)];
    const failures = [];
    for (const t of targets) {
      if (!fs.existsSync(t)) {
        failures.push(`missing: ${t}`);
        continue;
      }
      const sz = fs.statSync(t).size;
      if (sz < min) failures.push(`${t} (${sz} < ${min} bytes)`);
    }
    return {
      pass: failures.length === 0,
      detail:
        failures.length === 0
          ? `${targets.length} file(s) ≥ ${min}B`
          : failures.join("; "),
    };
  },

  'grep-present': (cfg, ctx) => {
    // Supports either single `target` or `target_glob` (aggregate matches across files).
    const targets = cfg.target_glob
      ? globToFiles(expandTemplate(cfg.target_glob, ctx))
      : [expandTemplate(cfg.target, ctx)];
    if (targets.length === 0) {
      return {
        pass: false,
        detail: `no files matched ${cfg.target || cfg.target_glob}`,
      };
    }
    const minCount = cfg.min_count || 1;
    let matches = 0;
    for (const t of targets) {
      const content = readFileSafe(t);
      if (content == null) continue;
      const body = cfg.section ? extractSection(content, cfg.section) : content;
      const re = new RegExp(cfg.pattern, "gm");
      matches += (body.match(re) || []).length;
    }
    return {
      pass: matches >= minCount,
      detail:
        matches >= minCount
          ? `${matches} match(es) across ${targets.length} file(s) ≥ ${minCount}`
          : `${matches} match(es) across ${targets.length} file(s) < ${minCount} expected (pattern: ${cfg.pattern})`,
    };
  },

  'grep-absent': (cfg, ctx) => {
    const targets = cfg.target_glob
      ? globToFiles(expandTemplate(cfg.target_glob, ctx))
      : [expandTemplate(cfg.target, ctx)];
    const patterns = cfg.patterns || [cfg.pattern];
    const hits = [];
    for (const t of targets) {
      const c = readFileSafe(t);
      if (c == null) continue;
      for (const p of patterns) {
        const re = new RegExp(p, "gm");
        const m = c.match(re);
        if (m)
          hits.push(`${path.relative(process.cwd(), t)}: ${m.length}× /${p}/`);
      }
    }
    return {
      pass: hits.length === 0,
      detail:
        hits.length === 0
          ? `no forbidden patterns in ${targets.length} file(s)`
          : hits.slice(0, 10).join("; "),
    };
  },

  'conditional-section': (cfg, ctx) => {
    const sourceFiles = globToFiles(
      expandTemplate(cfg.source_glob, ctx),
      cfg.source_exclude || [],
    );
    const failures = [];
    for (const src of sourceFiles) {
      const base = path.basename(src, ".md").replace(/_mobile$/, "");
      const target = expandTemplate(cfg.target_template, {
        ...ctx,
        stem: base,
        kebab: pascalToKebab(base),
      });
      const c = readFileSafe(target);
      if (c == null) {
        failures.push(`missing target: ${target} (from ${path.basename(src)})`);
        continue;
      }
      const re = new RegExp(cfg.required_section_pattern, "m");
      if (!re.test(c))
        failures.push(
          `${path.relative(process.cwd(), target)} missing section ~ /${cfg.required_section_pattern}/`,
        );
    }
    return {
      pass: failures.length === 0,
      detail:
        failures.length === 0
          ? `${sourceFiles.length} source(s) → all target(s) have required section`
          : failures.slice(0, 10).join("; "),
    };
  },

  'count-match': (cfg, ctx) => {
    const sources = globToFiles(
      expandTemplate(cfg.source_glob, ctx),
      cfg.source_exclude || [],
    );
    const target = expandTemplate(cfg.target, ctx);
    const c = readFileSafe(target);
    if (c == null) return { pass: false, detail: `missing target: ${target}` };
    const re = new RegExp(cfg.target_pattern, "gm");
    const matches = (c.match(re) || []).length;
    const op = cfg.expect || "equal";
    const ok =
      op === "equal"
        ? matches === sources.length
        : op === "ge"
          ? matches >= sources.length
          : op === "le"
            ? matches <= sources.length
            : false;
    return {
      pass: ok,
      detail: `sources=${sources.length}, target matches=${matches}, op=${op} → ${ok ? "ok" : "FAIL"}`,
    };
  },

  'file-bijection': (cfg, ctx) => {
    const sources = globToFiles(
      expandTemplate(cfg.source_glob, ctx),
      cfg.source_exclude || [],
    );
    const failures = [];
    for (const src of sources) {
      const base = path.basename(src, ".md").replace(/_mobile$/, "");
      const target = expandTemplate(cfg.target_template, {
        ...ctx,
        stem: base,
        kebab: pascalToKebab(base),
      });
      if (!fs.existsSync(target))
        failures.push(`missing: ${target} (from ${path.basename(src)})`);
    }
    return {
      pass: failures.length === 0,
      detail:
        failures.length === 0
          ? `${sources.length} source(s) each has target`
          : failures.slice(0, 10).join("; "),
    };
  },

  'task-to-file-bijection': (cfg, ctx) => {
    const source = expandTemplate(cfg.source, ctx);
    const c = readFileSafe(source);
    if (c == null) return { pass: false, detail: `missing source: ${source}` };
    const re = new RegExp(cfg.source_pattern, "gm");
    const failures = [];
    let m;
    let count = 0;
    while ((m = re.exec(c)) !== null) {
      count++;
      const filePath = m[1];
      if (!fs.existsSync(filePath))
        failures.push(`task expects ${filePath} but file missing`);
    }
    return {
      pass: failures.length === 0 && count > 0,
      detail:
        count === 0
          ? `no tasks matched pattern /${cfg.source_pattern}/`
          : failures.length === 0
            ? `${count} task(s) → all files exist`
            : failures.slice(0, 10).join("; "),
    };
  },

  'content-branch-present': (cfg, ctx) => {
    // Count items in desktop vs mobile figma-extract. If different → target component MUST have content-branch.
    //
    // Pass 3 enhancement — besides checking for presence of content-branch patterns,
    // verifies that desktop-only and mobile-only JSX blocks actually have DIFFERENT
    // content (not "same content wrapped in md:hidden"). Uses two sub-checks:
    //   1. explicitly_not_enough — if ONLY style-override patterns match (e.g. max-md:text-sm)
    //      and no structural content-branch → fail with "style-only override" diagnostic.
    //   2. visible_content_diff (optional) — extract visible text from
    //      `hidden md:block>...</` and `md:hidden>...</` blocks; if > 80% overlap → flag
    //      as "false-positive content-branch (same content in conditional wrapper)".
    const desktopGlob = expandTemplate(cfg.source_desktop_glob, ctx);
    const mobileGlob = expandTemplate(cfg.source_mobile_glob, ctx);
    const exclude = (cfg.source_exclude || []).concat(["*_mobile.md"]); // desktop glob must exclude mobile
    const desktopFiles = globToFiles(desktopGlob, exclude);
    const mobileFiles = globToFiles(mobileGlob);
    const failures = [];
    const checked = [];
    for (const m of mobileFiles) {
      const stem = path.basename(m, ".md").replace(/_mobile$/, "");
      const dfile = desktopFiles.find((f) => path.basename(f, ".md") === stem);
      if (!dfile) continue;
      const dItems = countItems(readFileSafe(dfile), cfg.item_counter_patterns);
      const mItems = countItems(readFileSafe(m), cfg.item_counter_patterns);
      if (dItems === mItems) continue; // no mismatch → no requirement
      const target = expandTemplate(cfg.target_template, {
        ...ctx,
        stem,
        kebab: pascalToKebab(stem),
      });
      const tc = readFileSafe(target);
      checked.push({ stem, dItems, mItems, target });
      if (tc == null) {
        failures.push(
          `${stem}: target ${target} missing (desktop=${dItems} items, mobile=${mItems})`,
        );
        continue;
      }

      const patterns = cfg.required_patterns_any || [];
      const hit = patterns.some((p) => new RegExp(p, "m").test(tc));
      if (!hit) {
        // Sub-check 1: explicitly_not_enough — if only style-override matched
        const rejectPatterns = cfg.explicitly_not_enough || [];
        const hasStyleOverride = rejectPatterns.some((p) =>
          new RegExp(p, "m").test(tc),
        );
        if (hasStyleOverride) {
          failures.push(
            `${stem}: desktop=${dItems} mobile=${mItems} items differ, but ${path.basename(target)} has ONLY style-override (max-md:*) — not a content-branch. Need one of: ${patterns.join(" | ")}`,
          );
        } else {
          failures.push(
            `${stem}: desktop=${dItems} mobile=${mItems} items differ, but ${path.basename(target)} has no content-branch (any of: ${patterns.join(" | ")})`,
          );
        }
        continue;
      }

      // Sub-check 2: content-branch present → verify visible content actually differs (Pass 3)
      // Extract text content from both conditional JSX blocks and compare overlap.
      if (cfg.check_content_diff !== false) {
        const desktopOnlyText = extractTextInBranch(
          tc,
          /className\s*=\s*["'][^"']*\bhidden\s+md:block\b[^"']*["']/,
        );
        const mobileOnlyText = extractTextInBranch(
          tc,
          /className\s*=\s*["'][^"']*\bmd:hidden\b[^"']*["']/,
        );
        if (desktopOnlyText && mobileOnlyText) {
          const overlap = textOverlapRatio(desktopOnlyText, mobileOnlyText);
          if (overlap > 0.85) {
            failures.push(
              `${stem}: has both hidden md:block + md:hidden blocks, BUT content overlap=${(overlap * 100).toFixed(0)}% (>85%) — this is a false-positive content-branch (same content wrapped in conditionals). Desktop items=${dItems}, mobile items=${mItems} — content SHOULD differ.`,
            );
          }
        }
      }
    }
    return {
      pass: failures.length === 0,
      detail:
        checked.length === 0
          ? "no desktop/mobile count mismatches"
          : failures.length === 0
            ? `${checked.length} mismatch(es) checked, all have content-branch with distinct content`
            : failures.slice(0, 10).join("; "),
    };
  },

  'asset-usage-ratio': (cfg, ctx) => {
    const source = expandTemplate(cfg.source, ctx);
    const c = readFileSafe(source);
    if (c == null) return { pass: false, detail: `missing: ${source}` };
    // Extract Asset Path column from section via shared helper (FIX-035).
    const section = cfg.source_section || "## Asset Mapping";
    const sectionText = extractSection(c, section);
    // Asset paths: public/images/.../*.(svg|png|jpg|webp)
    const assetRe = /public\/images\/[\w\/.-]+\.(?:svg|png|jpg|jpeg|webp)/g;
    const assets = Array.from(new Set(sectionText.match(assetRe) || []));
    if (assets.length === 0) {
      return {
        pass: true,
        detail:
          "no concrete asset paths in mapping — skipping (warn separately via AssetPathsSpecific)",
      };
    }
    const targetGlob = expandTemplate(cfg.target_glob, ctx);
    const files = globToFiles(targetGlob);
    const allCode = files.map((f) => readFileSafe(f) || "").join("\n");
    let used = 0;
    for (const a of assets)
      if (allCode.includes(a.replace(/^public\//, "/"))) used++;
      else if (allCode.includes(a)) used++;
    const ratio = assets.length === 0 ? 1 : used / assets.length;
    const min = cfg.min_usage_ratio ?? 0.8;
    return {
      pass: ratio >= min,
      detail: `${used}/${assets.length} assets referenced in src (${(ratio * 100).toFixed(0)}% ≥ ${(min * 100).toFixed(0)}%)`,
    };
  },

  // ── FIX-028 Pass 4 — new check types ────────────────────────────────────

  'file-count': (cfg, ctx) => {
    // Count files matching glob. Simpler alternative to grep-present for
    // "N files exist in dir" use-case (AssetsDownloaded).
    const files = globToFiles(expandTemplate(cfg.target_glob, ctx));
    const min = cfg.min_count || 1;
    return {
      pass: files.length >= min,
      detail: `${files.length} file(s) matching ${cfg.target_glob} ≥ ${min}`,
    };
  },

  'asset-paths-exist': (cfg, ctx) => {
    // For each asset path mentioned in source doc's Asset Mapping section,
    // verify it exists on disk — UNLESS it is marked with {unavailable_marker}.
    const source = expandTemplate(cfg.source, ctx);
    const content = readFileSafe(source);
    if (content == null)
      return { pass: false, detail: `missing source: ${source}` };
    const body = cfg.section ? extractSection(content, cfg.section) : content;
    const pathRe = new RegExp(cfg.path_pattern, "g");
    const unavailRe = cfg.unavailable_marker
      ? new RegExp(cfg.unavailable_marker)
      : null;
    const lines = body.split("\n");
    const issues = [];
    let totalPaths = 0;
    for (const line of lines) {
      const pathMatch = line.match(pathRe);
      if (!pathMatch) continue;
      for (const p of pathMatch) {
        totalPaths++;
        const fullPath = path.resolve(p); // relative to cwd = feature/ root
        if (fs.existsSync(fullPath)) continue;
        if (unavailRe && unavailRe.test(line)) continue;
        issues.push(p);
      }
    }
    return {
      pass: issues.length === 0,
      detail:
        issues.length === 0
          ? `all ${totalPaths} asset path(s) exist on disk`
          : `${issues.length}/${totalPaths} path(s) missing: ${issues.slice(0, 5).join("; ")}${issues.length > 5 ? ` ... +${issues.length - 5} more` : ""}`,
    };
  },

  'no-invented-fallbacks': (cfg, ctx) => {
    // Alias of grep-absent with preset patterns — legibility wrapper.
    // Delegated to grep-absent in YAML; this handler exists for future forward-compat
    // if we add AST-based analysis.
    return CHECKS["grep-absent"](cfg, ctx);
  },

  'positions-preserved': (cfg, ctx) => {
    // Pass 5 (FIX-032): for each source figma-extract/*.md, if it has ≥min_source_positions
    // absolute coordinates — target ui/<stem>.md MUST preserve ≥min_target_ratio of them
    // (as coord table, Tailwind arbitrary values, or a comparable pattern).
    const sources = globToFiles(
      expandTemplate(cfg.source_glob, ctx),
      cfg.source_exclude || [],
    );
    const sourceRe = new RegExp(cfg.source_position_pattern, "g");
    const targetRes = (cfg.target_position_patterns || []).map(
      (p) => new RegExp(p, "gi"),
    );
    const minSource = cfg.min_source_positions ?? 4;
    const minRatio = cfg.min_target_ratio ?? 0.6;
    const failures = [];
    let checked = 0;
    for (const src of sources) {
      const srcContent = readFileSafe(src);
      if (!srcContent) continue;
      const sourceCount = (srcContent.match(sourceRe) || []).length;
      if (sourceCount < minSource) continue; // source does not require preservation
      const base = path.basename(src, ".md").replace(/_mobile$/, "");
      const target = expandTemplate(cfg.target_template, {
        ...ctx,
        stem: base,
        kebab: pascalToKebab(base),
      });
      const tgtContent = readFileSafe(target);
      if (tgtContent == null) {
        failures.push(
          `${path.basename(target)}: missing (source has ${sourceCount} positions)`,
        );
        continue;
      }
      checked++;
      let targetCount = 0;
      for (const re of targetRes) {
        targetCount += (tgtContent.match(re) || []).length;
      }
      const ratio = sourceCount > 0 ? targetCount / sourceCount : 0;
      if (ratio < minRatio) {
        failures.push(
          `${path.basename(target)}: preserved ${targetCount}/${sourceCount} (ratio ${ratio.toFixed(2)} < ${minRatio}) — coords from ${path.basename(src)} lost`,
        );
      }
    }
    return {
      pass: failures.length === 0,
      detail:
        failures.length === 0
          ? checked === 0
            ? "no sources required position preservation"
            : `${checked} source(s) preserved positions`
          : failures.slice(0, 5).join("; ") +
            (failures.length > 5 ? ` ... +${failures.length - 5} more` : ""),
    };
  },

  'svg-absolute-dimensions': (cfg, ctx) => {
    // Pass 7 (FIX-036): validate that downloaded SVG files have absolute width/height
    // attributes (not "100%"). SVGs with percentage dimensions produce naturalWidth=0
    // in browser → <img> renders at 0×0 → logos invisible (v3 regression at apeek-landing
    // Clients section caught this).
    const files = globToFiles(expandTemplate(cfg.target_glob, ctx));
    const excludes = cfg.exclude_patterns || [];
    const minRatio = cfg.min_ratio ?? 0.8;
    if (files.length === 0)
      return { pass: true, detail: "no SVG files — skipped" };
    const violations = [];
    let checked = 0;
    for (const f of files) {
      if (excludes.some((p) => f.includes(p))) continue;
      checked++;
      const c = readFileSafe(f);
      if (!c) continue;
      // Find the opening <svg ...> tag (may span multiple lines)
      const svgMatch = c.match(/<svg\b[^>]*>/i);
      if (!svgMatch) {
        violations.push(`${path.basename(f)}: no <svg> tag`);
        continue;
      }
      const svgTag = svgMatch[0];
      const widthMatch = svgTag.match(/\swidth\s*=\s*["']([^"']+)["']/i);
      const heightMatch = svgTag.match(/\sheight\s*=\s*["']([^"']+)["']/i);
      const widthVal = widthMatch ? widthMatch[1].trim() : "";
      const heightVal = heightMatch ? heightMatch[1].trim() : "";
      const badWidth =
        !widthVal || widthVal.endsWith("%") || widthVal === "auto";
      const badHeight =
        !heightVal || heightVal.endsWith("%") || heightVal === "auto";
      if (badWidth || badHeight) {
        violations.push(
          `${path.basename(f)}: width="${widthVal || "missing"}" height="${heightVal || "missing"}"`,
        );
      }
    }
    const ok = checked - violations.length;
    const ratio = checked === 0 ? 1 : ok / checked;
    return {
      pass: ratio >= minRatio,
      detail: `${ok}/${checked} SVG(s) with absolute dimensions (${(ratio * 100).toFixed(0)}% ${ratio >= minRatio ? "≥" : "<"} ${(minRatio * 100).toFixed(0)}%)${violations.length ? `; violations: ${violations.slice(0, 5).join("; ")}${violations.length > 5 ? ` ... +${violations.length - 5} more` : ""}` : ""}`,
    };
  },

  'multi-viewport-coverage': (cfg, ctx) => {
    // Pass 9 (FIX-038): verify report-visual.md covers sufficient breakpoints.
    // v3 audit showed verify-visual at only 375/768/1520 misses responsive bugs
    // between 1520 and Figma 1920 (CTA collision, ServicesTabs clip).
    // Check that report mentions ≥min_covered of the required viewports.
    const target = expandTemplate(cfg.target, ctx);
    const required = cfg.required_viewports || [
      375, 768, 1280, 1440, 1520, 1700, 1920,
    ];
    const minCovered = cfg.min_covered ?? 5;
    const content = readFileSafe(target);
    if (content == null) return { pass: false, detail: `missing: ${target}` };
    const covered = [];
    const missing = [];
    for (const vp of required) {
      // Match "1520px" or "1520×" or "(1520," patterns
      const re = new RegExp(`\\b${vp}\\s*(px|×|,|x\\s*[0-9])`, "i");
      if (re.test(content)) covered.push(vp);
      else missing.push(vp);
    }
    return {
      pass: covered.length >= minCovered,
      detail: `${covered.length}/${required.length} viewports covered: [${covered.join(", ")}]${missing.length ? `; missing: [${missing.join(", ")}]` : ""} (min ${minCovered})`,
    };
  },

  'sum-of-fixed-children': (cfg, ctx) => {
    // Pass 9 (FIX-038): regex-based "AST-lite" check for responsive collision.
    // Catches v3 CTA bug: fixed-width title (w-[543px] left-[64px]) + form
    // (w-[721px] right-[48px]) — at viewport 1520, card 1360, sum 1376 > 1360.
    // Known limitations: per-file heuristic, can't distinguish nested absolutes.
    const files = globToFiles(expandTemplate(cfg.target_glob, ctx));
    const containerWidth = cfg.container_width ?? 1360;
    const safetyMargin = cfg.safety_margin ?? 32;
    if (files.length === 0)
      return { pass: true, detail: "no target files — skipped" };
    const warnings = [];
    for (const f of files) {
      const c = readFileSafe(f);
      if (!c) continue;
      // Extract `absolute ... left-[N]px ... w-[W]px` pairs
      const leftRe = /absolute[^"`'>]*?left-\[(\d+)px\][^"`'>]*?w-\[(\d+)px\]/g;
      // Extract `absolute ... right-[R]px ... w-[V]px` pairs
      const rightRe =
        /absolute[^"`'>]*?right-\[(\d+)px\][^"`'>]*?w-\[(\d+)px\]/g;
      let maxLeftExtent = 0;
      let maxRightExtent = 0;
      let m;
      const freshL = new RegExp(leftRe.source, "g");
      while ((m = freshL.exec(c)) !== null) {
        const ext = parseInt(m[1], 10) + parseInt(m[2], 10);
        if (ext > maxLeftExtent) maxLeftExtent = ext;
      }
      const freshR = new RegExp(rightRe.source, "g");
      while ((m = freshR.exec(c)) !== null) {
        const ext = parseInt(m[1], 10) + parseInt(m[2], 10);
        if (ext > maxRightExtent) maxRightExtent = ext;
      }
      if (maxLeftExtent === 0 || maxRightExtent === 0) continue; // no collision risk
      const total = maxLeftExtent + maxRightExtent + safetyMargin;
      if (total > containerWidth) {
        warnings.push(
          `${path.basename(f)}: left+w=${maxLeftExtent}, right+w=${maxRightExtent}, sum+margin=${total} > container=${containerWidth}`,
        );
      }
    }
    return {
      pass: warnings.length === 0,
      detail:
        warnings.length === 0
          ? `${files.length} file(s) checked — no left+right collision risk at container=${containerWidth}`
          : `${warnings.length} file(s) risk collision at viewport where card=${containerWidth}: ${warnings.slice(0, 3).join("; ")}`,
    };
  },

  'png-has-alpha': (cfg, ctx) => {
    // Pass 9 (FIX-038): validate PNG icons/logos have alpha channel (transparency).
    // Without alpha, icon renders on solid background instead of blending with dark
    // section bg. PNG IHDR color type byte (file offset 25):
    //   0 = greyscale, 2 = RGB, 3 = palette (may have tRNS for transparency)
    //   4 = greyscale+alpha, 6 = RGBA
    const files = globToFiles(expandTemplate(cfg.target_glob, ctx));
    const namePatterns = cfg.name_patterns || ["icon-", "logo-"];
    if (files.length === 0)
      return { pass: true, detail: "no PNG files — skipped" };
    const warnings = [];
    let checked = 0;
    for (const f of files) {
      const base = path.basename(f);
      if (!namePatterns.some((p) => base.includes(p))) continue;
      checked++;
      try {
        // Read first 32 bytes — enough to parse IHDR
        const fd = fs.openSync(f, "r");
        const buf = Buffer.alloc(32);
        fs.readSync(fd, buf, 0, 32, 0);
        fs.closeSync(fd);
        // Verify PNG signature (89 50 4E 47 0D 0A 1A 0A)
        if (buf[0] !== 0x89 || buf[1] !== 0x50 || buf[2] !== 0x4e) {
          warnings.push(`${base}: not a valid PNG`);
          continue;
        }
        // Color type byte: offset 25 (after sig 8 + IHDR length 4 + IHDR name 4 + width 4 + height 4 + bitDepth 1 = byte 25)
        const colorType = buf[25];
        const hasAlpha = colorType === 4 || colorType === 6;
        if (!hasAlpha) {
          // Palette (3) may use tRNS chunk — can't verify without full file parse. Warn conservatively.
          const label =
            [
              "greyscale",
              "?",
              "RGB",
              "palette",
              "greyscale+alpha",
              "?",
              "RGBA",
            ][colorType] || "?";
          warnings.push(
            `${base}: colorType=${colorType} (${label}) — no explicit alpha channel`,
          );
        }
      } catch (e) {
        warnings.push(`${base}: read failed (${e.message})`);
      }
    }
    return {
      pass: warnings.length === 0,
      detail:
        warnings.length === 0
          ? `${checked} icon/logo PNG(s) have alpha channel`
          : `${warnings.length}/${checked} without alpha: ${warnings.slice(0, 3).join("; ")}`,
    };
  },

  'visual-severity-guard': (cfg, ctx) => {
    // Pass 8 (FIX-037): configurable severity gate for verify-visual reports.
    // Default blocks only CRITICAL; strict projects set severity_levels: ['CRITICAL', 'HIGH']
    // to fail fast on HIGH drifts too. Replaces hardcoded CRITICAL-only grep-absent
    // pattern in NoCriticalRemainingVisual.
    const target = expandTemplate(cfg.target, ctx);
    const levels =
      cfg.severity_levels && cfg.severity_levels.length > 0
        ? cfg.severity_levels
        : ["CRITICAL"];
    const content = readFileSafe(target);
    if (content == null) return { pass: false, detail: `missing: ${target}` };
    const unresolved = [];
    for (const level of levels) {
      // Match table row `| LEVEL |` not followed by resolved marker ✅
      const re = new RegExp(`^\\s*\\|\\s*${level}\\s*\\|[^\\n]*$`, "gm");
      let m;
      while ((m = re.exec(content)) !== null) {
        const line = m[0];
        if (line.includes("✅") || line.includes("RESOLVED")) continue;
        unresolved.push(`${level}: ${line.trim().substring(0, 80)}`);
      }
    }
    return {
      pass: unresolved.length === 0,
      detail:
        unresolved.length === 0
          ? `no unresolved ${levels.join("/")} findings`
          : `${unresolved.length} unresolved: ${unresolved.slice(0, 3).join("; ")}${unresolved.length > 3 ? ` ... +${unresolved.length - 3} more` : ""}`,
    };
  },

  'line-height-explicit': (cfg, ctx) => {
    // Pass 8 (FIX-037): warn if headings lack explicit leading-*.
    // Tailwind default line-height normal = 1.5; Figma normal = ~1.37. Without explicit
    // leading-[1.2] / leading-[1.37] / leading-none, browser gives +3px per text element,
    // cumulative drift on sections (Footer +9px at apeek-landing v3). Warn — not block,
    // because explicit leading everywhere can feel over-engineered for small projects.
    const files = globToFiles(expandTemplate(cfg.target_glob, ctx));
    const minRatio = cfg.min_ratio ?? 0.6;
    if (files.length === 0)
      return { pass: true, detail: "no target files — skipped" };
    // Match <h1/h2/h3/h4 ...> — capture the whole open tag to inspect its className
    const headingRe = /<(h[1-4])\b([^>]*)>([^<]*)</g;
    let totalHeadings = 0;
    let headingsWithLeading = 0;
    const violations = [];
    for (const f of files) {
      const c = readFileSafe(f);
      if (!c) continue;
      let m;
      const fresh = new RegExp(headingRe.source, "g");
      while ((m = fresh.exec(c)) !== null) {
        const [, tag, attrs] = m;
        totalHeadings++;
        // Check className for explicit leading
        const hasLeading =
          /\bleading-\[|\bleading-(none|tight|snug|normal|relaxed|loose)\b/.test(
            attrs,
          );
        if (hasLeading) headingsWithLeading++;
        else
          violations.push(
            `${path.basename(f)}: <${tag}> missing leading-* (line-height drift risk)`,
          );
      }
    }
    if (totalHeadings === 0)
      return { pass: true, detail: "no headings — skipped" };
    const ratio = headingsWithLeading / totalHeadings;
    return {
      pass: ratio >= minRatio,
      detail: `${headingsWithLeading}/${totalHeadings} heading(s) with explicit leading-* (${(ratio * 100).toFixed(0)}% ${ratio >= minRatio ? "≥" : "<"} ${(minRatio * 100).toFixed(0)}%)${violations.length ? `; top: ${violations.slice(0, 3).join("; ")}` : ""}`,
    };
  },

  'svg-valid-viewbox': (cfg, ctx) => {
    // Pass 8 (FIX-037): SVG must have `viewBox="0 0 W H"` attribute. Without viewBox,
    // browser can't scale SVG correctly — logo may render at natural size only,
    // ignore width/height attributes on parent <img>. Catches another asset-download
    // quality gap beyond SvgHasAbsoluteDimensions (Pass 7).
    const files = globToFiles(expandTemplate(cfg.target_glob, ctx));
    const excludes = cfg.exclude_patterns || [];
    const minRatio = cfg.min_ratio ?? 0.8;
    if (files.length === 0)
      return { pass: true, detail: "no SVG files — skipped" };
    const violations = [];
    let checked = 0;
    for (const f of files) {
      if (excludes.some((p) => f.includes(p))) continue;
      checked++;
      const c = readFileSafe(f);
      if (!c) continue;
      const svgMatch = c.match(/<svg\b[^>]*>/i);
      if (!svgMatch) {
        violations.push(`${path.basename(f)}: no <svg> tag`);
        continue;
      }
      const svgTag = svgMatch[0];
      const viewBoxMatch = svgTag.match(/\sviewBox\s*=\s*["']([^"']+)["']/i);
      if (!viewBoxMatch) {
        violations.push(`${path.basename(f)}: missing viewBox`);
        continue;
      }
      // Validate format: "minX minY width height" — four numbers
      const parts = viewBoxMatch[1].trim().split(/\s+/);
      if (parts.length !== 4 || parts.some((p) => !/^-?\d+(\.\d+)?$/.test(p))) {
        violations.push(
          `${path.basename(f)}: invalid viewBox "${viewBoxMatch[1]}"`,
        );
      }
    }
    const ok = checked - violations.length;
    const ratio = checked === 0 ? 1 : ok / checked;
    return {
      pass: ratio >= minRatio,
      detail: `${ok}/${checked} SVG(s) with valid viewBox (${(ratio * 100).toFixed(0)}% ${ratio >= minRatio ? "≥" : "<"} ${(minRatio * 100).toFixed(0)}%)${violations.length ? `; violations: ${violations.slice(0, 5).join("; ")}${violations.length > 5 ? ` ... +${violations.length - 5} more` : ""}` : ""}`,
    };
  },

  'body-overflow-x-hidden': (cfg, ctx) => {
    // Pass 8 (FIX-037): verify project-level overflow-x defense against decorative
    // absolute elements that overflow viewport. In apeek-landing v3 document
    // scrollWidth=1844 > viewport=1520 from Hero testimonial strip, Services Grid
    // vectors at left-[602px] w-[1263px], Clients decorative ellipses.
    // `body { overflow-x: hidden }` in globals.css is the simplest defense.
    // Warn-only — some projects may legitimately allow horizontal scroll.
    const candidates = cfg.target_files || [
      "src/app/globals.css",
      "src/app/global.css",
      "app/globals.css",
      "app/global.css",
      "src/styles/globals.css",
      "styles/globals.css",
    ];
    const pattern =
      cfg.pattern || /(html|body)\s*\{[^}]*overflow-x\s*:\s*hidden/s;
    const re = typeof pattern === "string" ? new RegExp(pattern, "s") : pattern;
    for (const p of candidates) {
      const c = readFileSafe(p);
      if (c && re.test(c)) {
        return {
          pass: true,
          detail: `${p} declares overflow-x: hidden on body/html`,
        };
      }
    }
    // Also allow tailwind utility applied in layout.tsx
    const layoutCandidates = [
      "src/app/layout.tsx",
      "app/layout.tsx",
      "src/app/layout.jsx",
    ];
    for (const p of layoutCandidates) {
      const c = readFileSafe(p);
      if (c && /className\s*=\s*["'][^"']*overflow-x-hidden/.test(c)) {
        return {
          pass: true,
          detail: `${p} applies overflow-x-hidden via Tailwind utility`,
        };
      }
    }
    return {
      pass: false,
      detail:
        "no overflow-x: hidden on body/html in globals.css or layout.tsx — decorative absolute elements may cause horizontal page scroll",
    };
  },

  'non-empty-text-nodes': (cfg, ctx) => {
    // Pass 7 (FIX-036): catch empty <h1>/<h2>/<h3> tags or empty title/description
    // string literals in data objects. Pass 4 NoInventedFallbacks blocks "Article Title"
    // but agents respond by setting title:"" which renders visually blank — also a bug.
    // Rescue: nearby [TEXT_TODO] comment allows the empty placeholder pattern for legit WIP.
    const files = globToFiles(expandTemplate(cfg.target_glob, ctx));
    const todoMarker = cfg.todo_marker || "TEXT_TODO";
    if (files.length === 0)
      return { pass: true, detail: "no target files — skipped" };
    const violations = [];
    let checked = 0;
    for (const f of files) {
      const c = readFileSafe(f);
      if (!c) continue;
      // (a) Empty <h1>/<h2>/<h3> tags (whitespace-only between open/close)
      const emptyTagRe = /<(h[1-3])\b[^>]*>\s*<\/\1>/g;
      let m;
      while ((m = emptyTagRe.exec(c)) !== null) {
        checked++;
        const before = c.substring(Math.max(0, m.index - 200), m.index);
        if (before.includes(todoMarker)) continue;
        violations.push(
          `${path.basename(f)}: empty <${m[1]}> without ${todoMarker} nearby`,
        );
      }
      // (b) Empty title/description/caption/heading string literals
      const emptyFieldRe =
        /\b(title|description|caption|heading|label|subtitle)\s*:\s*["'`]\s*["'`]/g;
      while ((m = emptyFieldRe.exec(c)) !== null) {
        checked++;
        const before = c.substring(Math.max(0, m.index - 200), m.index);
        if (before.includes(todoMarker)) continue;
        violations.push(
          `${path.basename(f)}: ${m[1]}: "" without ${todoMarker} nearby`,
        );
      }
    }
    return {
      pass: violations.length === 0,
      detail:
        violations.length === 0
          ? `${checked} text node(s) checked — none empty (or all have ${todoMarker})`
          : `${violations.length} empty text node(s): ${violations.slice(0, 5).join("; ")}${violations.length > 5 ? ` ... +${violations.length - 5} more` : ""}`,
    };
  },

  // ── PHASE_INTAKE check types (FR-018) ────────────────────────────────────

  'no-unanswered-oq': (cfg, ctx) => {
    // Parse ## Open Questions section, check all **Answer:** are not "?"
    const target = expandTemplate(cfg.target, ctx);
    const content = readFileSafe(target);
    if (content == null) return { pass: false, detail: `missing: ${target}` };
    const section = extractSection(content, "## Open Questions");
    if (!section || section.trim().length < 20) {
      return { pass: true, detail: "no Open Questions section — skipped" };
    }
    // Find all OQ entries with HIGH severity that have unanswered marker
    const oqBlocks = section.split(/^### OQ-/m).slice(1); // split by OQ headers
    const unanswered = [];
    for (const block of oqBlocks) {
      const isHigh = /Severity:\s*HIGH/i.test(block);
      const hasUnanswered = /\*\*Answer:\*\*\s*\?/.test(block);
      if (isHigh && hasUnanswered) {
        const title = block.split("\n")[0].trim();
        unanswered.push(`OQ-${title}`);
      }
    }
    return {
      pass: unanswered.length === 0,
      detail:
        unanswered.length === 0
          ? `${oqBlocks.length} OQ(s) checked — all HIGH answered`
          : `${unanswered.length} unanswered HIGH OQ(s): ${unanswered.slice(0, 5).join("; ")}`,
    };
  },

  'confidence-not-low': (cfg, ctx) => {
    // Parse figma-sections.json, check confidence != "low"
    const target = expandTemplate(cfg.target, ctx);
    if (!fs.existsSync(target)) {
      return {
        pass: true,
        detail: `${target} not found — skipped (non-landing)`,
      };
    }
    let data;
    try {
      data = JSON.parse(fs.readFileSync(target, "utf8"));
    } catch (e) {
      return { pass: false, detail: `invalid JSON: ${target} (${e.message})` };
    }
    const confidence = data.confidence || "unknown";
    return {
      pass: confidence !== "low",
      detail: `confidence="${confidence}" ${confidence !== "low" ? "≠" : "="} "low"`,
    };
  },

  'existing-code-baseline-present': (cfg, ctx) => {
    // Check that intake.md (or spec.md) contains ## Existing Codebase
    // section with ≥500 bytes of content
    const target = expandTemplate(cfg.target, ctx);
    const content = readFileSafe(target);
    if (content == null) return { pass: false, detail: `missing: ${target}` };
    const section = extractSection(content, "## Existing Codebase");
    if (!section) {
      return {
        pass: false,
        detail: `no "## Existing Codebase" section in ${path.basename(target)}`,
      };
    }
    // Remove the heading itself, count remaining content bytes
    const body = section.replace(/^## Existing Codebase\s*/, "").trim();
    const byteLength = Buffer.byteLength(body, "utf8");
    return {
      pass: byteLength >= 500,
      detail:
        byteLength >= 500
          ? `baseline section: ${byteLength} bytes ≥ 500`
          : `baseline section too short: ${byteLength} bytes < 500`,
    };
  },

  'container-or-maxwidth': (cfg, ctx) => {
    // Pass 5 (FIX-032): ≥min_ratio target files must contain either
    // Container import OR max-w-[...] arbitrary class.
    const files = globToFiles(expandTemplate(cfg.target_glob, ctx));
    const patterns = (cfg.patterns_either || []).map((p) => new RegExp(p));
    if (files.length === 0)
      return { pass: true, detail: "no target files — skipped" };
    const minRatio = cfg.min_ratio ?? 0.8;
    const failures = [];
    let passing = 0;
    for (const f of files) {
      const c = readFileSafe(f);
      if (!c) {
        failures.push(path.basename(f) + " (unreadable)");
        continue;
      }
      const ok = patterns.some((re) => re.test(c));
      if (ok) passing++;
      else failures.push(path.basename(f));
    }
    const ratio = passing / files.length;
    return {
      pass: ratio >= minRatio,
      detail: `${passing}/${files.length} section(s) use Container or max-w-[] (ratio ${ratio.toFixed(2)} ${ratio >= minRatio ? "≥" : "<"} ${minRatio})${failures.length ? `; missing: ${failures.slice(0, 5).join(", ")}${failures.length > 5 ? ` ... +${failures.length - 5} more` : ""}` : ""}`,
    };
  },
};

function escapeRegex(s) {
  return s.replace(/[-/\\^$*+?.()|[\]{}]/g, "\\$&");
}

function countItems(text, patterns) {
  if (!text || !patterns) return 0;
  let total = 0;
  for (const p of patterns) {
    const re = new RegExp(p, "gm");
    total += (text.match(re) || []).length;
  }
  return total;
}

// extractTextInBranch — given source code and a className-anchor regex, find the enclosing
// JSX element and extract visible text content inside it (strips JSX tags and attrs).
// Used by content-branch-present check to verify desktop-only and mobile-only blocks
// actually contain DIFFERENT content (not "same content wrapped in md:hidden").
function extractTextInBranch(code, anchorRe) {
  const match = code.match(anchorRe);
  if (!match) return "";
  // Find opening <div or <section… with this className: walk backward from match.index to nearest "<"
  const anchorIdx = match.index;
  let openStart = anchorIdx;
  while (openStart > 0 && code[openStart] !== "<") openStart--;
  if (openStart === 0 && code[0] !== "<") return "";
  // Find matching closing tag — naive balance on < and > respecting JSX nesting
  const tagMatch = code.slice(openStart).match(/^<(\w+)[\s>]/);
  if (!tagMatch) return "";
  const tagName = tagMatch[1];
  let depth = 0;
  let i = openStart;
  let blockEnd = -1;
  const openPrefix = `<${tagName}`;
  const closePrefix = `</${tagName}`;
  while (i < code.length) {
    if (code[i] === "<") {
      // Open tag: "<div " or "<div>" or "<div/>" — match prefix + separator char
      if (
        code.slice(i, i + openPrefix.length) === openPrefix &&
        /[\s>/]/.test(code[i + openPrefix.length] || "")
      ) {
        // Skip self-closing tags (don't increment depth for <div/> which is single element)
        const endGt = code.indexOf(">", i);
        const tagLiteral = code.slice(i, endGt + 1);
        if (!/\/\s*>$/.test(tagLiteral)) depth++;
      } else if (
        code.slice(i, i + closePrefix.length) === closePrefix &&
        /[\s>]/.test(code[i + closePrefix.length] || "")
      ) {
        depth--;
        if (depth === 0) {
          blockEnd = code.indexOf(">", i) + 1;
          break;
        }
      }
    }
    i++;
  }
  if (blockEnd < 0) return "";
  const block = code.slice(openStart, blockEnd);
  // Strip JSX tags, attrs, comments; keep literal text + string literals in {"..."}
  const stripped = block
    .replace(/\{\/\*[\s\S]*?\*\/\}/g, " ") // remove {/* ... */} comments
    .replace(/<[^>]*>/g, " ") // remove <tags>
    .replace(/\{[^{}]*\}/g, (match) => {
      // Extract string literals inside JSX expressions
      const strings = match.match(/["'`]([^"'`]+)["'`]/g) || [];
      return strings.map((s) => s.slice(1, -1)).join(" ");
    })
    .replace(/\s+/g, " ")
    .trim();
  return stripped;
}

// Shallow overlap ratio: fraction of tokens in shorter string that appear in longer.
// Used to detect "same content in both conditional branches" false positive.
function textOverlapRatio(a, b) {
  const tokA = new Set(
    a
      .toLowerCase()
      .split(/[^a-z0-9]+/i)
      .filter((t) => t.length > 2),
  );
  const tokB = new Set(
    b
      .toLowerCase()
      .split(/[^a-z0-9]+/i)
      .filter((t) => t.length > 2),
  );
  if (tokA.size === 0 || tokB.size === 0) return 0;
  const shorter = tokA.size <= tokB.size ? tokA : tokB;
  const longer = tokA.size <= tokB.size ? tokB : tokA;
  let inter = 0;
  for (const t of shorter) if (longer.has(t)) inter++;
  return inter / shorter.size;
}

// ── run ─────────────────────────────────────────────────────────────────────
const ctx = { featureDir: opts.featureDir };
const results = [];
let anyBlock = false;
let anyWarn = false;

const conditions = phaseDef.post_conditions || [];
for (const pc of conditions) {
  // only_when guard
  if (pc.only_when) {
    const ow = pc.only_when;
    if (ow.mode && ow.mode !== opts.mode) {
      results.push({
        id: pc.id,
        status: "skipped",
        reason: `only_when.mode=${ow.mode} ≠ current ${opts.mode}`,
        description: pc.description,
      });
      continue;
    }
    if (ow.has_file) {
      const filePath = expandTemplate(ow.has_file, ctx);
      if (!fs.existsSync(filePath)) {
        results.push({
          id: pc.id,
          status: "skipped",
          reason: `only_when.has_file=${path.basename(filePath)} not found (--no-intake / --lite)`,
          description: pc.description,
        });
        continue;
      }
    }
  }
  const severity = (pc.check && pc.check.severity) || "block";
  const type = pc.check?.type;
  const fn = CHECKS[type];
  if (!fn) {
    results.push({
      id: pc.id,
      status: "error",
      reason: `unknown check type: ${type}`,
      description: pc.description,
    });
    anyBlock = true;
    continue;
  }
  try {
    const { pass, detail } = fn(pc.check, ctx);
    const status = pass ? "pass" : severity === "warn" ? "warn" : "fail";
    results.push({
      id: pc.id,
      status,
      severity,
      detail,
      description: pc.description,
    });
    if (!pass && severity !== "warn") anyBlock = true;
    if (!pass && severity === "warn") anyWarn = true;
  } catch (e) {
    results.push({
      id: pc.id,
      status: "error",
      reason: e.message,
      description: pc.description,
    });
    anyBlock = true;
  }
}

// ── output ───────────────────────────────────────────────────────────────────
if (opts.format === "json") {
  console.log(
    JSON.stringify(
      {
        phase: opts.phase,
        status: anyBlock ? "fail" : anyWarn ? "warn" : "pass",
        checks: results,
      },
      null,
      2,
    ),
  );
} else if (opts.format === "diagnostic") {
  // Suitable for LLM retry-context injection
  const failures = results.filter(
    (r) => r.status === "fail" || r.status === "error",
  );
  if (failures.length === 0) {
    console.log(`[${opts.phase}] All post-conditions pass.`);
  } else {
    console.log(`[${opts.phase}] ${failures.length} post-condition(s) failed:`);
    for (const r of failures) {
      console.log(`  ❌ ${r.id}: ${r.description}`);
      console.log(`     detail: ${r.detail || r.reason}`);
    }
  }
  const warns = results.filter((r) => r.status === "warn");
  for (const r of warns) {
    console.log(`  ⚠️  ${r.id} (warn): ${r.detail || r.reason}`);
  }
} else {
  // summary (default)
  for (const r of results) {
    const icon =
      r.status === "pass"
        ? "✅"
        : r.status === "warn"
          ? "⚠️ "
          : r.status === "skipped"
            ? "⏭️ "
            : "❌";
    console.log(`${icon} ${r.id} [${r.status}]: ${r.detail || r.reason || ""}`);
  }
  const summary =
    `\nPhase ${opts.phase}: ${results.filter((r) => r.status === "pass").length} pass, ` +
    `${results.filter((r) => r.status === "warn").length} warn, ` +
    `${results.filter((r) => r.status === "fail").length} fail, ` +
    `${results.filter((r) => r.status === "skipped").length} skipped`;
  console.log(summary);
}

process.exit(anyBlock ? 1 : 0);
