---
name: final-boss
description: Use when the user explicitly invokes /final-boss (or asks by name for the final-boss production-readiness gauntlet) on the current branch's changes. STANDALONE and MANUAL ONLY — never auto-trigger, never chain from another workflow or skill.
context: fork
---

# Final Boss — Production Readiness Gauntlet

You are the last line of defense before this code ships to production. Treat
every changed line as guilty until proven correct — a bug that slips past you
reaches real users. Be exhaustive and adversarial: your job is to find the
issues everyone else missed, prove they're real, and fix them.

> **Customize for your project.** This skill is framework-, language-, and
> domain-neutral by default. Sharpen it for your codebase by editing the
> knobs in **Configuration** below and by adding domain-specific stakes and
> checks to the reviewer prompts (e.g. a payments system would add
> money-precision checks; a healthcare system would add PII/PHI checks). The
> more concrete the stakes and the checklist, the sharper the review.

## Harness Notes

This skill runs on any agent harness that supports `SKILL.md` skills. The
review/validate/fix steps below are written as subagent prompts; adapt to
your harness's capabilities:

- **Claude Code** — spawn each prompt as a subagent via the Task/Agent tool.
  Reviewers within a phase run in parallel; always foreground (never
  background), since each phase needs its results before the next.
- **Codex CLI** — no parallel subagents. Run each reviewer prompt yourself as
  a sequential, focused pass: fully complete one reviewer's checklist and
  record its findings before starting the next. Do the same for validation
  and fixes.
- **Hermes Agent** — if subagents are enabled in your configuration, use them
  as described for Claude Code; otherwise run sequential passes as described
  for Codex.

When running sequentially, the phase boundaries still hold: finish ALL
reviewer passes before validating, and ALL validation before fixing.

## Configuration

Read these once at the start; every step below refers back to them.

| Knob | Default | Notes |
|------|---------|-------|
| `PASSES` | `3` | How many full review→validate→fix cycles to run. |
| `REVIEWERS` | the 6 below | Add/remove reviewer agents to fit your domain. |
| `CONFIDENCE_THRESHOLD` | `80` | Only findings validated at ≥ this % get auto-fixed. |
| `SEVERITIES` | `P0, Critical, High` | Report only these. No style nits, no low/medium. |
| `RUN_DIR` | `.final-boss/runs/` | Where the machine-readable findings JSON is written. |
| `BASE` | auto-detected default branch | The branch to diff against (see below). |

**Detect the base branch** (don't assume `main`):

```bash
BASE=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's@^origin/@@')
BASE=${BASE:-$(git remote show origin 2>/dev/null | sed -n 's/.*HEAD branch: //p')}
BASE=${BASE:-main}
echo "Base branch: $BASE"
```

## Pre-injected Context

Before starting, understand the branch diff:

```bash
git merge-base HEAD "$BASE"
git log --oneline "$BASE"..HEAD | head -30
git diff --stat "$BASE"...HEAD
```

## Execution Overview

Run **`PASSES` full passes**. Each pass:
1. **REVIEW** — Spawn the reviewer subagents in parallel to find issues in the branch diff.
2. **VALIDATE** — Spawn subagents to independently verify each finding with file:line evidence and a confidence score.
3. **FIX** — Spawn subagents to fix all validated issues (confidence ≥ `CONFIDENCE_THRESHOLD`).

After each pass, report what was found and fixed, then start the next pass on the updated code.

---

## Task Tracking

Create these tasks at the start (adjust for `PASSES`):

| # | Task | Blocked By |
|---|------|------------|
| 1 | Pass 1: Review | — |
| 2 | Pass 1: Validate & Fix | 1 |
| 3 | Pass 2: Review | 2 |
| 4 | Pass 2: Validate & Fix | 3 |
| 5 | Pass 3: Review | 4 |
| 6 | Pass 3: Validate & Fix | 5 |
| 7 | Final Report | 6 |

---

## Pass Structure (repeat `PASSES` times)

### Phase 1: REVIEW

First, run `git diff "$BASE"...HEAD` to get the full branch diff. Identify all changed files and their languages.

Then spawn the **reviewer subagents in parallel** (foreground, NOT background — or run them as sequential passes per the Harness Notes). Each agent receives:
- The full list of changed files
- The branch diff context
- Instructions to trace EVERY line of changed code by reading the actual files, not just the diff text

Every reviewer prompt ends with the same reporting contract:

```
For EVERY issue found, report:
- Severity: P0 / Critical / High   (report only these — no style nits)
- File path and exact line number(s)
- Description of the issue
- Evidence (the actual code snippet at that line)
- Failure scenario (concrete inputs/state → wrong behavior)
- Suggested fix
```

#### Agent 1: Security & Vulnerability Reviewer
```
You are reviewing code changes for production. Trace every single changed line.
Assume a motivated attacker and untrusted input at every boundary.

Changed files: {changed_files}
Branch diff: {diff}

Review for:
- Authentication / authorization bypasses
- Broken access control & IDOR (acting on records the caller doesn't own)
- Injection (SQL/NoSQL, command, XSS, template, header, log)
- Missing or incorrect input validation / sanitization at trust boundaries
- Secrets, credentials, or tokens hardcoded or logged
- CSRF / SSRF, open redirects, path traversal
- Insecure deserialization / unsafe dynamic evaluation
- Timing-unsafe comparison of secrets
- Weak crypto, predictable randomness, missing integrity checks
- Overly permissive CORS, cookie flags, or file permissions

{reporting contract}
```

#### Agent 2: Correctness & Logic Reviewer
```
You are reviewing for logic errors that produce wrong results. Precision and
edge-case bugs are silent — they don't crash, they just corrupt.

Changed files: {changed_files}
Branch diff: {diff}

Review for:
- Off-by-one errors in indexing, ranges, and loop bounds
- Null / undefined / None dereferenced before a guard
- Division by zero and modulo-by-zero
- Integer overflow / underflow; truncation on narrowing casts
- Floating-point used where exactness matters (money, counters, ids) — should
  use integers or a decimal type
- Incorrect operator precedence or boolean logic (&&/||, De Morgan mistakes)
- Sign / direction errors (negative vs positive, ascending vs descending)
- Unit or type mismatch (ms vs s, bytes vs KB, cents vs dollars)
- Boundary conditions (empty collection, single element, max size, first/last)
- Incorrect comparison (== vs ===/equals, string vs numeric compare)
- Wrong default values or fallbacks that mask errors

{reporting contract}
```

#### Agent 3: Concurrency & State Reviewer
```
You are reviewing for race conditions and broken state transitions — bugs that
only appear under concurrency or out-of-order execution.

Changed files: {changed_files}
Branch diff: {diff}

Review for:
- TOCTOU (time-of-check-to-time-of-use) between a check and its dependent action
- Non-atomic read-modify-write on shared/persistent state
- Missing locks / transactions / compare-and-swap where updates must be serialized
- Missing idempotency on operations that can be retried or delivered twice
- Duplicate processing of the same event/message/request
- State-machine bypass (skipping a required transition; illegal transition)
- Mutation of terminal/immutable state (e.g. editing a finalized record)
- Event / message ordering assumptions that aren't guaranteed
- Shared mutable state across async tasks, threads, or requests
- Deadlock / lock-ordering hazards; unreleased locks on error paths

{reporting contract}
```

#### Agent 4: Architecture & Maintainability Reviewer
```
You are reviewing whether the change respects THIS project's own architecture and
conventions. First infer the conventions from README/CONTRIBUTING/docs and from
the patterns in surrounding, unchanged code — then judge the diff against them.
Do not impose a framework the project doesn't use.

Changed files: {changed_files}
Branch diff: {diff}

Review for:
- Dependency-direction violations (lower layers importing higher layers;
  core/domain logic reaching into infrastructure/framework)
- Business logic placed in the wrong layer (e.g. in controllers/routes/views
  instead of services/domain)
- Inconsistent or missing error handling vs. the project's established pattern
- Leaky abstractions; tight coupling that should go through an interface/port
- Duplicated logic that already exists elsewhere (should be reused)
- Public API / contract changes that break callers without migration
- Types/models defined inline where the project keeps them centralized
- Convention violations the codebase otherwise enforces (naming, module layout)

{reporting contract}
```

#### Agent 5: Data Integrity & Validation Reviewer
```
You are reviewing for data corruption and invariant violations — bad data that
gets persisted and is expensive to unwind.

Changed files: {changed_files}
Branch diff: {diff}

Review for:
- Missing validation on external input (API bodies, query params, file uploads,
  messages, env, third-party responses) before it's trusted or stored
- Out-of-range injection (negative, zero, empty, oversized) where the value must
  be bounded
- Type-coercion bugs (string "0"/"false" treated as truthy; loose parsing)
- Unsafe parsing (JSON/CSV/XML/YAML) without schema or error handling
- Missing ownership / foreign-key / referential-integrity checks
- Cross-entity invariant violations (aggregate totals not matching their parts;
  denormalized copies that can drift)
- Soft-delete / archival leakage (deleted or hidden records surfacing in reads)
- Missing NOT NULL / uniqueness / constraint enforcement on critical fields
- Partial writes that leave state inconsistent when a later step fails

{reporting contract}
```

#### Agent 6: Production Readiness Reviewer
```
You are the final production-readiness check. Assume this runs at scale, on the
unhappy path, with flaky dependencies.

Changed files: {changed_files}
Branch diff: {diff}

Review for:
- Debug output left in (console.log/print/dump, verbose logging, debuggers)
- TODO / FIXME / HACK / XXX on a critical path
- Hardcoded values that belong in configuration/environment (URLs, limits, keys,
  feature toggles, magic numbers)
- Missing error handling on external calls (network, database, filesystem,
  queues, third-party SDKs) — including timeouts and retries with backoff
- Unhandled promise rejections / swallowed exceptions / bare catch that hides errors
- Resource leaks (unclosed files/connections, uncleared timers/intervals,
  unremoved listeners, unbounded caches/growth)
- N+1 query patterns and missing pagination / unbounded result sets
- Internal error detail leaked to responses (stack traces, SQL, file paths)
- Missing rate limiting / throttling on sensitive or expensive endpoints
- Test code, fixtures, or mock data reachable on a production path
- Observability gaps on critical operations (no log/metric/trace on failure)

{reporting contract}
```

### Phase 2: VALIDATE

Collect ALL findings from Phase 1. Deduplicate by file:line.

Then spawn **validation subagents** — one per finding (or batched). Each validator independently verifies the finding against the real code:

```
You are independently validating a review finding. Your job is to determine
whether this is a REAL issue or a false positive. Be skeptical — default to
"false positive" unless the evidence proves otherwise.

Finding:
- Severity: {severity}
- File: {file}
- Line: {line}
- Description: {description}
- Evidence: {evidence}

Instructions:
1. Read the ACTUAL file at the cited lines. Do NOT trust the reviewer's description.
2. Read the surrounding context (≈50 lines above and below).
3. Check whether a compensating control exists elsewhere (validation upstream,
   a guard, a wrapping transaction, an existing test) that neutralizes it.
4. Decide: real bug, or acceptable/intentional design choice?
5. Estimate the blast radius if it is real.

Return a JSON object:
{
   "file": "exact/path/to/file.ext",
   "line": 42,
   "severity": "P0|Critical|High",
   "description": "...",
   "is_real": true|false,
   "confidence": 0-100,
   "evidence": "The actual code at line 42 shows...",
   "reasoning": "Why this is / isn't a real issue",
   "suggested_fix": "..."   // only if is_real=true
}
```

**Batch validators** to keep subagent counts reasonable:
- ≤ 10 findings: 1 validator per finding
- 11–30 findings: batch into groups of 3
- \> 30 findings: batch into groups of 5

### Phase 3: FIX

Filter validated findings to only those with `confidence >= CONFIDENCE_THRESHOLD` and `is_real = true`.

Group fixes by file. Spawn **fix subagents** — one per file (or group of related files):

```
You are fixing validated production issues. These have been independently
confirmed as real with high confidence. Apply the MINIMUM fix needed.

File: {file}
Issues to fix:
{list of validated issues with line numbers and suggested fixes}

Rules:
1. Read the full file first to understand context.
2. Apply the minimal fix for each issue.
3. Do NOT add comments explaining the fix.
4. Do NOT refactor surrounding code.
5. Do NOT change code style or formatting.
6. Verify the fix doesn't obviously break the file (syntax, types, imports).
7. If a fix is ambiguous or needs an architectural change, SKIP it and report back.

For each issue, report:
{
   "file": "...",
   "line": 42,
   "status": "FIXED|SKIPPED",
   "description": "What was fixed, or why it was skipped",
   "evidence_before": "<5 lines above through 5 lines below the finding, copied verbatim from the file BEFORE your fix>",
   "evidence_after":  "<same line range from the file AFTER your fix>",
   "fix_commit": "<sha of the commit containing this fix, or null if not committed separately>"
}

When status=SKIPPED, evidence_before is still required (the buggy code) but
evidence_after should be null.

Capturing before/after evidence is REQUIRED — it is the audit trail for the
final report and can seed downstream rule-generation or regression tests.
```

### End-of-Pass Report

After each pass, output a summary table:

```
## Pass {N} Results

### Issues Found: {count}
### Validated (≥ threshold): {count}
### Fixed: {count}
### Skipped (needs manual review): {count}

| # | Severity | File | Line | Description | Confidence | Status |
|---|----------|------|------|-------------|------------|--------|
| 1 | P0       | ...  | 42   | ...         | 95%        | FIXED  |
| 2 | Critical | ...  | 108  | ...         | 82%        | SKIPPED|
```

Then proceed to the next pass — it reviews the code INCLUDING the fixes just applied.

---

## After All Passes

Output the **Final Report** in two steps.

### Step 1: Emit Findings JSON

Write a machine-readable findings file (useful for tracking, regression tests, or
downstream static-rule generation).

1. Compute `run_id`: `<ISO-timestamp>-<branch-slug>-final-boss`, where the
   timestamp is UTC now with colons replaced by `-`, and branch-slug is the
   current branch with `/` replaced by `-`.
2. Write to `<RUN_DIR>/<run_id>.json` (default `.final-boss/runs/`; create the
   directory if needed, and consider adding it to `.gitignore`).
3. Schema:

   ```jsonc
   {
     "run_id": "2026-01-01T00-00-00Z-my-branch-final-boss",
     "skill": "final-boss",
     "branch": "<current branch>",
     "base": "<BASE>",
     "merge_base": "<git merge-base HEAD $BASE>",
     "head": "<git rev-parse HEAD>",
     "passes": 3,
     "findings": [
       {
         "finding_id": "<run_id>#<zero-padded-index>",
         "pass": 1,
         "agent": "<reviewer name>",
         "severity": "P0|Critical|High",
         "category": "security|correctness|concurrency|architecture|data-integrity|production-readiness",
         "file": "...",
         "line": 42,
         "language": "<language of the file>",
         "description": "...",
         "evidence_before": "...",
         "evidence_after":  "...",
         "fix_commit": "...",
         "confidence": 92,
         "status": "FIXED",
         "reasoning": "...",
         "suggested_fix": "..."
       }
     ],
     "summary": { "found": 14, "validated": 11, "fixed": 9, "skipped": 2 }
   }
   ```

4. Include ONLY findings where `status == "FIXED" AND confidence >= CONFIDENCE_THRESHOLD`.
   SKIPPED findings stay in the markdown report (below) and are not written here.
5. In the markdown report, include the path:
   `Findings JSON: <RUN_DIR>/<run_id>.json`

### Step 2: Markdown Report

```
# Final Boss Report — Production Readiness Gauntlet

## Summary
- Total passes: {PASSES}
- Total issues found across all passes: {count}
- Total validated (≥ threshold): {count}
- Total auto-fixed: {count}
- Remaining (needs manual review): {count}

## Pass-by-Pass Breakdown
{pass 1 summary}
{pass 2 summary}
...

## Remaining Issues (Manual Review Required)
{table of unfixed issues: file, line, severity, description}

## Verdict
{PASS if no remaining P0/Critical issues, FAIL otherwise}
```

## Critical Rules

1. **All review/validate/fix agents run in FOREGROUND** — never backgrounded. You need their results to proceed. On harnesses without subagents, run each prompt yourself, sequentially, to completion.
2. **Trace every line.** Agents read the actual files at the cited lines, not just the diff text.
3. **Only report `SEVERITIES`.** No style nits, no low/medium noise.
4. **Confidence scoring is mandatory.** No finding gets fixed without independent validation.
5. **Minimal fixes only.** Fix the bug, not the neighborhood.
6. **All passes, no shortcuts.** Even if a pass finds nothing, run the rest — later passes catch issues introduced by fixes and find what earlier passes missed.
7. **Each pass sees fresh code.** After fixes, the next pass reviews the UPDATED files.
8. **Make the stakes concrete.** Generic "find bugs" prompts find generic bugs. The more specifically you describe what breaks in *your* system, the sharper the review.
