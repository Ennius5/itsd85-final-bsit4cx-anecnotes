# Individual Contribution Report

**ITSD 85 – Final Project · Anecnotes** (AI-assisted anecdotal record and attendance system)  
**Student:** Ethan H. Campomanes · BSIT 4Cx · College of Information Sciences and Computing, Central Mindanao University  
**Role:** Sole developer: all roles (project lead, requirements, design, backend, frontend, AI integration, DevOps, testing, documentation)  
**Repository:** https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes  
**Period:** 2026-11-16 (proposal) to 2026-12-01 (last commit in this report)

## 1. Summary

- **52 commits** (all under my GitHub account) in **37 merged pull requests**, each linked to a GitHub Issue where one existed and merged only after the `backend` and `frontend` checks passed.
- **10 issues closed**, 1 open (#18, the changing public URL: a known issue).
- Commits per day: 2026-11-23: 5 · 2026-11-28: 5 · 2026-11-30: 21 · 2026-12-01: 21.
- Full history: https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commits/main · Pull requests: https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pulls?q=is%3Apr+is%3Amerged

## 2. What I did, by area

| Area | My contribution | Main pull requests |
|---|---|---|
| Requirements and design | Proposal; 18 user stories with acceptance criteria; ERD and data dictionary; wireframes; integration design; draft OpenAPI | #1 |
| Backend (Laravel API) | Authentication and roles, anecdotes, SF1 import, sections and students, seat plan, roll call with the 15-minute window, SF2 export, accounts, audit log, statistics, sync conflicts, idle-token expiry, absence flags | #2, #19, #21–#27, #29, #30, #34, #35, #37–#39 |
| AI integration | OpenAI-compatible client with fallback, name redaction, classification, behavior flags and AI summaries, provider/model changes, evaluation command | #2, #5, #7, #28, #42 |
| Frontend (Flutter web and Android) | All screens; offline outbox and cache, connection bar and server address, conflict screen, phone lock, charts | #2, #3, #19, #21–#23, #26–#30, #34–#41 |
| DevOps | Docker Compose stack, GitHub Actions CI/CD with a self-hosted deploy runner, configurable port, cache busting, backup and restore scripts and test, startup scripts | #2, #4, #6, #20, #24 |
| Testing and evaluation | Pest feature tests (115) and Flutter widget tests (77) written with each feature; AI evaluation (T5); UAT with 6 respondents; phone testing | #42, #46 and each feature PR |
| Documentation | System documentation (D1), user manual (D2), API reference (D3), IEEE paper (D4), deployment and operations manual, release notes, screenshots | #31–#33, #43–#48 |

## 3. Merged pull requests

| PR | Merged | Title |
|---|---|---|
| [#1](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/1) | 2026-11-23 | M2: design documents |
| [#2](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/2) | 2026-11-28 | M3: login, roles, anecdote CRUD, AI classification, Flutter screens and deployment |
| [#3](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/3) | 2026-11-28 | Fix Android app stuck on the startup spinner |
| [#4](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/4) | 2026-11-28 | Make the app's host port configurable (HTTP_PORT) |
| [#5](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/5) | 2026-11-28 | Switch AI models after the free ones were retired |
| [#6](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/6) | 2026-11-29 | Never cancel CI runs on main mid-deploy |
| [#7](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/7) | 2026-11-30 | Make the OpenRouter backup survive busy free models |
| [#19](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/19) | 2026-11-30 | SF1 class list import (API and admin screen) |
| [#20](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/20) | 2026-11-30 | Make browsers re-check web app files after a deploy |
| [#21](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/21) | 2026-11-30 | Sections and student screens (browse rosters, admin edits) |
| [#22](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/22) | 2026-11-30 | Classroom seat plan (view and arrange) |
| [#23](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/23) | 2026-11-30 | Attendance roll call with the 15-minute correction window |
| [#24](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/24) | 2026-11-30 | Database backup and restore, tested |
| [#25](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/25) | 2026-11-30 | SF2 export |
| [#26](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/26) | 2026-11-30 | Change my password (US-03) |
| [#27](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/27) | 2026-11-30 | Audit log viewer (US-17) |
| [#28](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/28) | 2026-11-30 | Behavior flags and AI summary of a flagged student (US-14, US-15) |
| [#29](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/29) | 2026-11-30 | Statistics dashboard (US-16) |
| [#30](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/30) | 2026-11-30 | Account management (US-02) |
| [#31](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/31) | 2026-11-30 | User manual draft (D2) |
| [#32](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/32) | 2026-11-30 | API reference PDF (D3) |
| [#33](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/33) | 2026-11-30 | System Documentation draft (D1) |
| [#34](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/34) | 2026-12-01 | Per-student attendance history |
| [#35](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/35) | 2026-12-01 | Statistics: section filter and most common categories |
| [#36](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/36) | 2026-12-01 | Offline mode MVP and changeable server address (Android) |
| [#37](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/37) | 2026-12-01 | Sync conflict resolution (newest server data wins by default) |
| [#38](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/38) | 2026-12-01 | Remembered sign-in for the phone app (offline days, screen lock) |
| [#39](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/39) | 2026-12-01 | Flag students absent 3 school days in a row |
| [#40](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/40) | 2026-12-01 | Statistics: pie charts, switchable to bar, line or table |
| [#41](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/41) | 2026-12-01 | Readable names under the bar chart |
| [#42](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/42) | 2026-12-01 | AI evaluation (T5) results and the UAT form |
| [#43](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/43) | 2026-12-01 | IEEE research paper draft (D4) |
| [#44](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/44) | 2026-12-01 | D1 Chapter 2: related literature, references renumbered |
| [#45](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/45) | 2026-12-01 | Docs refresh (D1, user manual) and the Deployment and Operations Manual |
| [#46](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/46) | 2026-12-01 | UAT results and app screenshots |
| [#47](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/47) | 2026-12-01 | Author details, verified existing-systems table, pipeline screenshot |
| [#48](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/pull/48) | 2026-12-01 | Release notes for v1.0 |

## 4. Commits

| Commit | Date | Message |
|---|---|---|
| [`0021f39`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/0021f39392c0748666e8582df0de13b17b2014fd) | 2026-11-23 | Set up repository skeleton for M2 |
| [`04be669`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/04be669560f0785e5125ec401c06fbf2f2b1ae2b) | 2026-11-23 | Add M2 design documents |
| [`7867d5d`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/7867d5d162269326b1bf156dec2c768a7226aca5) | 2026-11-23 | Add login, roles, anecdote CRUD and AI classification |
| [`1f15a7b`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/1f15a7bb4b35bee98e03233c35c10fa74af9c066) | 2026-11-23 | Deploy from a Windows self-hosted runner through a quick tunnel |
| [`4ced54f`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/4ced54ffff54eebf4c9191184040033f240b38d6) | 2026-11-23 | Add Flutter sign-in and anecdote screens |
| [`3f38740`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/3f3874028b5770c9c75e6b5389a5ab663043f464) | 2026-11-28 | Fix Android app stuck on the startup spinner |
| [`cfd57ef`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/cfd57efc725ae9c15bd8c96f78f1a8ad9ea90b5a) | 2026-11-28 | Make the app's host port configurable with HTTP_PORT |
| [`e64eb02`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/e64eb027dc035b09453ce933033dfac3a9f0df26) | 2026-11-28 | Add a phone testing guide and a Wi-Fi/hotspot helper script |
| [`e74d449`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/e74d4493df56ce3f7fae778616c54bd92c86f7c5) | 2026-11-28 | Switch AI models after the free ones were retired |
| [`d44db2a`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/d44db2a8eba892b78a4fdde5ba878d1e6186d8ac) | 2026-11-28 | Never cancel CI runs on main mid-deploy |
| [`99f1302`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/99f130283d09da0fa94ab6df22f79848e19230ae) | 2026-11-30 | Make the OpenRouter backup survive busy free models |
| [`53e4620`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/53e4620c6b1dbec6f9df5586507ee01004379d27) | 2026-11-30 | Add SF1 class list import (preview and confirm) |
| [`5aa25b8`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/5aa25b80ab7d94da0b7a1465dec04840b3c31bba) | 2026-11-30 | Add the SF1 import screen for admins |
| [`806335c`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/806335c3d14687b1209e3065ab8d6123359cbdbf) | 2026-11-30 | Make browsers re-check every web app file on load |
| [`d0e9826`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/d0e98262e8e5bba405acf949610909ddb16501f8) | 2026-11-30 | Add section and student management endpoints |
| [`9b20197`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/9b20197477b4d20bb72b059d4d51953ba31dfec8) | 2026-11-30 | Add Sections and student screens |
| [`fc5bb3c`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/fc5bb3c4300646e33c02ab3364758a7a93854c0a) | 2026-11-30 | Add the seat plan endpoint |
| [`f1676dc`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/f1676dcd830c4a818ca5b8c25017024f37a8a561) | 2026-11-30 | Add the classroom seat plan view |
| [`437e3e9`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/437e3e9e7256c4b2e1efd7bcb5007bf832a27974) | 2026-11-30 | Add attendance roll calls with the 15-minute correction window |
| [`91f83e8`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/91f83e8332c742e8c5c3f50181dddf0be767cbd0) | 2026-11-30 | Add roll call on the seat plan |
| [`ea18baa`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/ea18baab652dfff657bf146418ea31af0e032a12) | 2026-11-30 | Add database backup and restore scripts, with a recorded restore test |
| [`9d16643`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/9d16643944fb7fce2dee3e6b609b9c2055490c75) | 2026-11-30 | Add SF2 export |
| [`f62de85`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/f62de85bfaf83b7367462682c23bcffe64cc37ff) | 2026-11-30 | Add change my password |
| [`a702fc6`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/a702fc6c5fa5a46090074acbb1bd1c4add516228) | 2026-11-30 | Add the audit log viewer |
| [`7826b71`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/7826b717c82c3b7911ba7a45d4c6931b2d09e185) | 2026-11-30 | Add behavior flags and the AI summary of a flagged student |
| [`b5d63cf`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/b5d63cf9f82f5b89ecacabd27d96be4a83d0aeac) | 2026-11-30 | Add the Flags tab for guidance and admins |
| [`2b28007`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/2b28007193ee8017af4a7adc62c6ed9061551c8a) | 2026-11-30 | Add statistics dashboard (US-16) |
| [`d125228`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/d1252289ab952c2fcd0daf2a9c51523a965662b0) | 2026-11-30 | Add account management (US-02) |
| [`efcabc7`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/efcabc7c84c36e38704d04b705f421c32444aa8b) | 2026-11-30 | Add user manual draft (D2) |
| [`706d857`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/706d85778af3ab90eb92a3ec0a7e7c209f57bff4) | 2026-11-30 | Add API reference PDF (D3) and sync the spec with the code |
| [`e5657ec`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/e5657ec1e569646ab6d1d0e2a2947e5e93b0064d) | 2026-11-30 | Add System Documentation draft (D1) |
| [`a9366e1`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/a9366e186dcaadb2624c23d55bdf5f33f2e8feb3) | 2026-12-01 | Add per-student attendance history |
| [`5174c94`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/5174c94cddf82d8e082838980fb68ecf0bc14662) | 2026-12-01 | Add section filter and most-common categories to statistics |
| [`b7876c4`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/b7876c49dcc0b7a89b455af8a1d743b7498d0d30) | 2026-12-01 | Add offline mode MVP and a changeable server address (Android) |
| [`0ce4d3a`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/0ce4d3afd5069403446381f021f7f8f0413d7452) | 2026-12-01 | Warn before SF2 export with unsynced records; no SF1 import on the phone |
| [`176d167`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/176d16720ab61e98de008890538ad29ad5e64f4a) | 2026-12-01 | Queue anecdote edits and resolving while offline |
| [`8f1d9da`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/8f1d9da1ed7e5757e0cc9e7dbfd9e3a6019537d9) | 2026-12-01 | Fix offline roll call and show offline anecdotes (phone test feedback) |
| [`3d76c23`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/3d76c23afbedd26c6067eb6a4fd3dca4a975fe7f) | 2026-12-01 | Add sync conflict resolution: newest server data wins by default |
| [`3137812`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/31378124ef4aff93835a15b71610a5cdae1b00f0) | 2026-12-01 | Remembered sign-in for the phone app: offline days, screen lock |
| [`80056a2`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/80056a2e242b0eda93ddc3371abbb252bf5176e4) | 2026-12-01 | Flag students absent 3 school days in a row |
| [`e21ede7`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/e21ede775465f7a5196de8736a7353d23b5cb759) | 2026-12-01 | Rename the absence flag trigger to absence_streak |
| [`c6067b5`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/c6067b5328ee100680fc5d13bb670f20ff04555e) | 2026-12-01 | Statistics as pie charts, switchable to bar, line or table |
| [`9aa9b22`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/9aa9b2247b59d2cd1c7985099d24990afe253cbe) | 2026-12-01 | Make bar chart names readable: tilted labels, sideways scroll |
| [`4d62c9b`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/4d62c9b0df5342c782aaa251d8de0fb9fced5b09) | 2026-12-01 | Fix the statistics chart test for the taller bar chart |
| [`6bdd371`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/6bdd37121abe3508ce48a3b69b3b038377665dc8) | 2026-12-01 | Run the AI evaluation (T5) and add the UAT form |
| [`9c6ad29`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/9c6ad293946d63f2c3f191126245d852d3102b7b) | 2026-12-01 | Add the IEEE research paper draft (D4) |
| [`ab19d8f`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/ab19d8fa252bdda7c9a56bf4eb0496eec1004c01) | 2026-12-01 | Fill D1 Chapter 2 (related literature) and renumber references |
| [`bbccae6`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/bbccae6cce1b2139393d0198f57bb1d0bcbef1ba) | 2026-12-01 | Refresh D1 and the user manual; add the Deployment and Operations Manual |
| [`666b691`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/666b691300c4f7f6dddab6b048d34845511b2745) | 2026-12-01 | Add the user acceptance test results (6 respondents, all roles) |
| [`60179a2`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/60179a21d9080edb11408427262b619383027f29) | 2026-12-01 | Add app screenshots to the user manual, D1 and the paper |
| [`42a23b5`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/42a23b522ea57705b270307bfa44c04b6146c305) | 2026-12-01 | Fill author details, verify existing systems, add the pipeline screenshot |
| [`73df9a1`](https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes/commit/73df9a160169cea6c235c23c27627759044654f7) | 2026-12-01 | Add release notes for v1.0 |

## 5. Declaration of AI-tool use

I used **Claude (Anthropic) through Claude Code** throughout the project as a development assistant. It wrote much of the code, tests and documentation drafts at my direction, and every commit records it as a co-author (`Co-Authored-By: Claude`). I set the requirements and priorities, made the design decisions (for example the offline rules, the conflict policy, the absence threshold and the chart types), reviewed and merged every pull request, ran the system on the server and on a phone, reported the bugs found in field testing, conducted the user acceptance test with six respondents, and checked the documents. The hosted language models used inside Anecnotes (Groq, OpenRouter) are the system's classification component, evaluated in D1 Chapter 6 and the paper.

I declare that this report is accurate.


\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_  
Ethan H. Campomanes · Date: \_\_\_\_\_\_\_\_\_\_\_\_
