# User acceptance test: results (2026-12-01)

Instrument: `uat-form.html` (consent, role tasks, SUS [Brooke 1996], 16 ISO/IEC 25010 items). Raw answers, anonymized
by code: `uat-results-2026-12-01.json`. Each respondent signed the consent form and used a demo account with
synthetic data.

## Respondents

| Code | Role | Device | Years in school work | SUS | ISO 25010 mean | Tasks (done / with help) |
|---|---|---|---|---|---|---|
| R1 | Adviser | Android app | 2–5 | 80.0 | 5.00 | 9 / 0 |
| R2 | Subject teacher | Android app | < 2 | 82.5 | 5.00 | 5 / 0 |
| R3 | Guidance | Web | 6–10 | 80.0 | 4.93 | 7 / 0 |
| R4 | Adviser | Android app | 2–5 | 50.0 | 4.13 | 6 / 3 |
| R5 | Guidance | Web | 2–5 | 65.0 | 4.87 | 7 / 0 |
| R6 | Admin | Web | 6–10 | 70.0 | 5.00 | 2 / 5 |

## Results

| Instrument / characteristic | Target | Mean | Interpretation |
|---|---|---|---|
| SUS (0–100), n = 6 | ≥ 68 | **71.3** (SD 12.4, range 50–82.5) | Above average; "good" on the adjective scale |
| Functional suitability | | 5.00 | Excellent |
| Performance efficiency | | 4.72 | Excellent |
| Usability | | 4.83 | Excellent |
| Reliability | | 4.72 | Excellent |
| Security | | 4.83 | Excellent |
| **ISO/IEC 25010 overall** | ≥ 3.40 | **4.82** | Excellent |

Tasks: 44 of 44 completed, 36 (82 %) without help and 8 with help (adviser R4: 3; admin R6: 5); none failed.
ISO interpretation scale: 4.20–5.00 Excellent, 3.40–4.19 Very Good, 2.60–3.39 Good, 1.80–2.59 Fair, 1.00–1.79 Poor.

## Comments (summarized)

- Liked: easier attendance on the phone (R1, R4); no manual input (R3); the whole system eases guidance work and
  monitoring of learners (R5, R6).
- Hard: getting familiar with a new system (R3); "I do not use technology much except Excel and Word" (R4); "I had to
  ask at first what to click" (R5).
- Suggested: a built-in guide (R5); color customization (R2, R6).

## Interpretation and threats to validity

Both targets of objective 5 are met. The ISO/IEC 25010 ratings show a ceiling effect (most items rated 5) and the
SUS spread is wide: the two lowest scores come from the respondent who rarely uses technology (R4, 50) and a guidance
counselor who needed to ask what to click at first (R5, 65), and the administrator completed most tasks only with
help. The sample is small (n = 6), purposive rather than random, the sessions were facilitated by the developer
(possible social-desirability bias), and the tasks used synthetic data in one session rather than daily use over
weeks. The results support acceptance for a pilot; they do not show long-term usability.

Two answers are worth noting: R2 strongly agreed that the system has "too much inconsistency" (SUS item 6) while
rating everything else high, which may be a misread negative item; and R4 strongly agreed that they "needed to learn a
lot of things" first (item 10). The suggested in-app guide (first-use hints per screen, especially for admin tasks)
is the clearest improvement.
