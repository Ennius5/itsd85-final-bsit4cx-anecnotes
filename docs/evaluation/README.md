# Evaluation

## AI integration (T5)

| File | What it is |
|---|---|
| `ai-testset.csv` | 64 synthetic anecdotes (8 per category; English, Filipino and Taglish) with hand labels for category and severity, written before the first run |
| `ai-timelines.csv` | 10 simulated student timelines: 5 that should raise a behavior flag, 5 that should not |
| `results-2026-12-01.md` | Report: macro F1, confusion matrix, severity scores, flag precision and recall, latency, misclassified items |
| `predictions-2026-12-01.csv`, `timelines-2026-12-01.csv` | Every prediction, with provider, model, confidence and latency |

Run it again (from `backend/`; needs the AI keys of the server's `.env`):

```bash
php artisan ai:evaluate --delay=3
```

The command uses the production classifier (same prompt `classify.v1`, name redaction, answer validation and
provider fallback) through `AnecdoteClassifier::predict()`, which saves nothing to the database. Only synthetic data
is sent. The flag result applies the production rule to the AI's labels: any high-severity anecdote, or 3 anecdotes of
one category within 30 days.

### Results (2026-12-01, Groq `qwen/qwen3.8-27b`, 86 calls, none failed)

| Measure | Target | Result |
|---|---|---|
| Category macro F1 | ≥ 0.75 | **0.98** (63 of 64 correct) |
| Severity macro F1 / accuracy | reported | 0.88 / 0.88 |
| Flag precision / recall | ≥ 0.80 each | **1.00 / 1.00** (TP 5, FP 0, FN 0) |
| Latency per call | reported | mean 1.29 s, p95 2.25 s |

The one category error (O06: a student missing class for a quiz bee, labeled *other*, predicted
*attendance_tardiness*) is a genuinely ambiguous case. Severity errors lean towards *medium* for incidents labeled
*low* (recall of *low* 0.82, precision of *medium* 0.79), i.e. the model is slightly cautious; every *high* case was
caught (recall 1.00).

### Limitations (state these when reporting)

- **Labels were written by the developer's assistant from the same category definitions the prompt gives the model**,
  which makes agreement easier than with labels from a counselor who never saw the prompt. A guidance counselor should
  re-label at least a sample; a changed label means a new run.
- The anecdotes are **synthetic and fairly clear-cut**; real notes are shorter, messier and more ambiguous.
- The timelines are **10 deliberately unambiguous cases**, not a stress test of borderline patterns.
- One run with one model; free models change or are retired without notice, so results are tied to the date and model.
- Not yet done: the comparison on a small local model (planned: Qwen2.5 via llama.cpp or Ollama).
- Finding: the count rule also counts *positive_behavior*, so three good deeds in 30 days would raise a flag. Exclude
  that category from the rule (a one-line change in `FlagDetector`) or keep it and treat such flags as recognition.

## User acceptance test

`uat-form.html` is the UAT instrument: open it in a browser (works offline). Per respondent (code R1, R2, …, no names)
it records the consent check, role, task outcomes, the 10 SUS items and 16 ISO/IEC 25010 items, and comments; it
computes the SUS score and ISO means and downloads a JSON file. **Download all** gives one file with every respondent.
