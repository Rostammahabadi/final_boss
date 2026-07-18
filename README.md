# final-boss

**Production-readiness gauntlet for AI coding agents.** Runs N iterative passes of review → validate → auto-fix on your current branch before it ships. Each pass reviews the branch diff across six adversarial dimensions (security, correctness, concurrency, architecture, data integrity, production readiness), independently validates every finding with a confidence score, then auto-fixes only the findings that survive validation.

Works with any agent harness that supports the [`SKILL.md` agent-skills standard](https://agentskills.io):

- **Claude Code** — `~/.claude/skills/`
- **Codex CLI** — `~/.codex/skills/`
- **Hermes Agent** — `~/.hermes/skills/`

## Install

### Recommended: skills CLI

```bash
npx skills add Rostammahabadi/final_boss
```

The [skills CLI](https://github.com/vercel-labs/skills) detects your installed agents (Claude Code, Codex, Cursor, and others) and installs into each. GitHub CLI users can equivalently run `gh skill install Rostammahabadi/final_boss` (gh v2.90+).

### Clone + install script

Covers Hermes as well, which the skills CLI doesn't target:

```bash
git clone https://github.com/Rostammahabadi/final_boss.git && cd final_boss && ./install.sh
```

`install.sh` auto-detects which harnesses you have installed and copies the skill into each. Or target one explicitly:

```bash
./install.sh claude   # Claude Code only
./install.sh codex    # Codex CLI only
./install.sh hermes   # Hermes Agent only
./install.sh all      # all three, creating directories if needed
```

### Manual

Copy the skill folder into your harness's skills directory:

```bash
# Claude Code
mkdir -p ~/.claude/skills && cp -R skills/final-boss ~/.claude/skills/

# Codex CLI
mkdir -p ~/.codex/skills && cp -R skills/final-boss ~/.codex/skills/

# Hermes Agent
mkdir -p ~/.hermes/skills && cp -R skills/final-boss ~/.hermes/skills/
```

### Hermes URL install

Hermes can also install straight from a URL:

```bash
hermes skills install https://raw.githubusercontent.com/Rostammahabadi/final_boss/main/skills/final-boss/SKILL.md
```

### Per-project install

To ship the skill with a repo instead of installing it globally, copy `skills/final-boss/` into the project's skills directory (`.claude/skills/`, `.codex/skills/`, or `skills/` for Hermes).

## Usage

The skill is **manual-only by design** — it never auto-triggers.

- **Claude Code:** type `/final-boss`
- **Codex / Hermes:** ask the agent to "run the final-boss skill"

Run it on a feature branch with committed changes; it diffs against your repo's default branch (auto-detected).

## What it does

1. **REVIEW** — six reviewer agents scan every changed line: security & vulnerabilities, correctness & logic, concurrency & state, architecture & conventions, data integrity, and production readiness. Only P0/Critical/High findings are reported — no style nits.
2. **VALIDATE** — each finding is independently re-verified against the real code by a skeptical validator that assigns a 0–100 confidence score. False positives die here.
3. **FIX** — findings with ≥80% confidence get minimal, surgical auto-fixes with before/after evidence captured.
4. Repeat for 3 passes (each pass reviews the freshly fixed code), then emit a final markdown report plus a machine-readable findings JSON in `.final-boss/runs/`.

## Customize

All knobs live at the top of [`skills/final-boss/SKILL.md`](skills/final-boss/SKILL.md):

| Knob | Default | What it controls |
|------|---------|------------------|
| `PASSES` | 3 | Full review→validate→fix cycles |
| `REVIEWERS` | 6 built-in | Add/remove reviewer prompts for your domain |
| `CONFIDENCE_THRESHOLD` | 80 | Minimum validation confidence to auto-fix |
| `SEVERITIES` | P0, Critical, High | Which severities get reported |
| `RUN_DIR` | `.final-boss/runs/` | Where findings JSON is written |
| `BASE` | auto-detected | Branch to diff against |

The skill is domain-neutral by default. It gets sharper the more you specialize it: a payments codebase should add money-precision checks to the correctness reviewer; a healthcare codebase should add PII/PHI checks to the security reviewer.

## Harness differences

- **Claude Code** runs the reviewers as parallel subagents and executes the skill in a forked context (`context: fork`).
- **Codex CLI** has no subagents — the agent runs each reviewer as a sequential focused pass. `install.sh` strips the Claude-specific `context: fork` frontmatter automatically.
- **Hermes Agent** uses subagents when enabled, sequential passes otherwise.

Phase ordering is preserved either way: all reviews finish before validation, all validation before fixes.

## License

MIT
