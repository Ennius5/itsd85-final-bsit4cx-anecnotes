<div class="title-page" markdown="1">

# Anecnotes: An AI-Assisted Anecdotal Record and Attendance System with Repeated-Behavior Detection for Valencia National High School {.unnumbered .notoc}

**System Documentation (Technical Manual)**

ITSD 85 – Special Topics in Software Development · Final Project

Ethan H. Campomanes · BSIT 4Cx

College of Information Sciences and Computing

Central Mindanao University

AY 2026–2027, First Semester · Version 1.0 draft (2026-12-01)

</div>

<div class="page" markdown="1">

## Approval Sheet {.unnumbered}

This system documentation, entitled **"Anecnotes: An AI-Assisted Anecdotal Record and Attendance System with Repeated-Behavior Detection for Valencia National High School,"** prepared and submitted by **Ethan H. Campomanes** in partial fulfillment of the requirements of ITSD 85 – Special Topics in Software Development, has been examined and is recommended for acceptance and approval.

<br><br><br>

\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_
Instructor, ITSD 85

Date: \_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_

</div>

## Abstract {.unnumbered}

Teachers at Valencia National High School keep anecdotal records and attendance on paper and in spreadsheets. Advisers copy attendance into DepEd School Form 2 (SF2) by hand, and the guidance office receives anecdotes in batches, so a student's repeated behavior, spread across several teachers' notes, is noticed late. This project developed **Anecnotes**, a web and Android system built from one Flutter codebase on a Laravel 12 REST API and PostgreSQL 17, deployed with Docker Compose and a GitHub Actions pipeline. Advisers take roll call on a seat plan with a 15-minute correction window and export SF2 from the recorded attendance; administrators import SF1 class lists, manage sections and accounts, and read an append-only audit log. Teachers write anecdotes that a generative AI language model, reached through one OpenAI-compatible client with a main provider (Groq) and a fallback (OpenRouter), classifies by category and severity after student names are redacted. A rule engine raises a behavior flag when a student has three or more anecdotes of one category within 30 days or any high-severity anecdote, and the guidance counselor confirms or dismisses each flag, helped by an AI summary that cites its source anecdotes. Every AI call is logged with provider, model, outcome and latency, and AI output is labeled machine-generated and never decides on its own. Advisers and teachers can keep working offline on the Android app, which syncs later; a change that conflicts with a newer server version is shown side by side for the user to resolve, and the newest server version wins by default. The backend has 115 automated feature and unit tests and the client 77 widget tests, all run on every pull request. On 64 hand-labeled synthetic anecdotes the classifier reached a category macro F1 of 0.98 (severity 0.88), and on 10 simulated learner timelines the flag rule had a precision and recall of 1.00, with a mean response time of 1.29 s; these results are likely optimistic and the limitations are discussed. In user acceptance testing with six target users covering all four roles, the system scored a mean SUS of 71.3 (above the average of 68) and an ISO/IEC 25010 mean of 4.82 (Excellent), and all 44 test tasks were completed.

**Keywords:** anecdotal records, attendance, DepEd school forms, generative AI, text classification, behavior early warning, Flutter, Laravel

## Acknowledgment {.unnumbered}

*Draft — the author should review and personalize this, adding names where appropriate.*

The developer thanks the ITSD 85 instructor for guidance throughout the project, and the teachers, advisers, guidance counselors and administrator who gave their time to try Anecnotes and answer the evaluation questionnaires. Thanks also go to the College of Information Sciences and Computing of Central Mindanao University. AI tools were used in this work: Claude (Anthropic) assisted with software development, testing, the synthetic evaluation data and drafting of the documentation, under the developer's direction and review. The hosted language models (Groq, OpenRouter) are the classification component evaluated in Chapter 6.

<div class="toc-placeholder"></div>

## List of Figures {.unnumbered}

1. Figure 3.1 Use case diagram
2. Figure 4.1 System architecture
3. Figure 4.2 Deployment diagram
4. Figure 4.3 Entity-relationship diagram
5. Figure 4.4 Sequence diagram: sign in
6. Figure 4.5 AI integration data flow
7. Figure 4.6 Wireframes
8. Figure 4.7 Final screens
9. Figure 7.1 CI/CD pipeline
10. Figure 7.2 A green pipeline run

## List of Tables {.unnumbered}

1. Table 1.1 Definition of terms
2. Table 2.1 Comparison of existing systems with Anecnotes
3. Table 3.1 Roles and permissions matrix
4. Table 3.2 Non-functional requirements
5. Table 3.3 Requirements traceability matrix
6. Table 4.1 API design summary
7. Table 5.1 Technology stack
8. Table 6.1 Automated test summary
9. Table 6.2 AI integration evaluation (T5)
10. Table 6.3 SUS and ISO/IEC 25010 results
11. Table 7.1 Environment variables
12. Table 8.1 Objectives versus results

# Introduction

## Background of the Study

In Philippine public high schools, two record-keeping tasks take a large share of a teacher's non-teaching time. The first is attendance. Advisers check attendance every school day and, at the end of each month, transcribe it into the Department of Education (DepEd) **School Form 2 (SF2)**, the Daily Attendance Report of Learners. The class list itself comes from **School Form 1 (SF1)**, the School Register, exported from DepEd's Learner Information System. The second is anecdotal records: short, factual notes that a teacher writes about a learner's behavior, such as tardiness, disruption, conflict with classmates or signs that the learner needs support. These notes are the guidance office's main evidence when it decides to call in a learner and their parents.

At Valencia National High School both tasks are done on paper and in personal spreadsheets. A learner who is late to three different teachers' classes in one month appears in three separate notebooks, so the pattern is seen only when the notes reach the guidance office, often at the end of a grading period. Classrooms do not have reliable internet, and teachers pay for their own mobile data.

Generative AI language models can now read short free-text notes in English and Filipino and assign them to categories with useful accuracy, and free tiers of hosted models make this affordable for a school project. Combined with a simple, explainable counting rule, they can bring repeated behavior to a counselor's attention weeks earlier, while the counselor keeps the decision.

## Statement of the Problem

The general problem is that attendance and anecdotal records at Valencia National High School are scattered, slow to compile and difficult to analyze, so repeated student behavior is identified late. Specifically:

1. Advisers spend time each month copying attendance into SF2 by hand, which invites transcription errors.
2. Attendance can be changed after the fact without a record of who changed it and why.
3. Anecdotes from different teachers about the same learner are not brought together, so patterns are noticed late.
4. Notes are written in free text with no consistent category or severity, which makes them hard to count or compare.
5. Access to sensitive learner records is not controlled by role, and there is no audit trail, contrary to the principles of the Data Privacy Act of 2012 (RA 10173) [1].

## Objectives of the Study

**General objective.** To develop, deploy and evaluate Anecnotes, a web and Android system that centralizes anecdotal records and attendance and uses an AI language model to detect repeated student behavior.

**Specific objectives.**

1. Enforce three roles (Admin, Adviser/Teacher, Guidance) on the server.
2. Import SF1 class lists and export SF2 attendance, with roll call in 5 taps or fewer, online or offline.
3. Classify anecdotes by category and severity with a macro F1-score of at least 0.75 on at least 60 labeled test anecdotes.
4. Flag repeated behavior for counselor confirmation, with flag precision and recall of at least 0.80.
5. Reach a System Usability Scale (SUS) score of at least 68 and an ISO/IEC 25010 mean of at least 3.40 with at least 5 users.

## Scope and Limitations

**Scope.** Anecnotes covers anecdotal records with AI classification, human correction and resolution; daily attendance by seat-plan roll call with a 15-minute correction window, timed by the phone's clock with both device and server times logged; SF1 import and SF2 export; repeated-behavior flags with AI summaries for the guidance office; a statistics dashboard; account management; an append-only audit log; and a web client and an Android client built from one Flutter codebase. The system is deployed on one server with Docker Compose and reached over HTTPS through a Cloudflare tunnel.

**Limitations.**

1. The system follows the SF1 and SF2 layouts used by Valencia National High School and has not been tested with other schools' variants of the forms.
2. **Offline mode on Android is partial (MVP).** New anecdotes and roll calls are queued on the phone and synced later, and the last-seen sections, class lists and roll calls are readable offline; editing, resolving, SF2 export and admin tasks still need a connection, there is no automatic Wi-Fi-only sync setting, and the cache is the last answer seen rather than a full local database. See Section 7.6.
3. The demonstration uses free-tier hosted AI models with daily request limits, which can be rate-limited or retired without notice. Only synthetic data is ever sent to them. Real school use should run an open-weight model on the school's own server.
4. Grouping anecdotes by similar wording (PostgreSQL `pg_trgm`) was designed but not implemented; flags use the AI category and severity only.
5. The demonstration server is a laptop reached through a temporary Cloudflare quick-tunnel URL, because the project had no budget for a domain name.
6. Out of scope: student and parent accounts, grades, biometrics, automatic disciplinary decisions, offline use of the web app, and iOS.

## Significance of the Study

- **Advisers** save the monthly hours spent copying attendance into SF2 and take roll call on a seat plan in a few taps.
- **Subject teachers** record an incident in under a minute, from a phone or a computer.
- **Guidance counselors** see repeated behavior as it forms, with the evidence attached, and can intervene early instead of at the end of the term.
- **School administrators** gain role-based access control and an audit trail over sensitive learner data, which supports compliance with RA 10173.
- **Learners** benefit from earlier, better-informed support.
- **Future developers** get a documented, tested reference for integrating hosted or local language models into a school system responsibly: with redaction, logging, fallback and a human decision.

## Definition of Terms

*Table 1.1 Definition of terms*

| Term | Definition |
|---|---|
| Anecdotal record (anecdote) | A short, factual, dated note by a teacher about a learner's observed behavior and the action taken. |
| SF1 / SF2 | DepEd School Form 1 (School Register) and School Form 2 (Daily Attendance Report of Learners). |
| Adviser | A teacher assigned to a section, responsible for its attendance. |
| Guidance | The guidance counselor role, which reviews anecdotes and behavior flags. |
| Behavior flag | A system alert that a learner shows a repeated pattern (3 or more anecdotes of one category within 30 days) or a high-severity incident. |
| Correction window | The 15 minutes after a roll call is first saved, during which the adviser may still correct it. |
| Clock skew | A difference of more than 10 minutes between the phone's clock and the server's clock when a roll call is saved. |
| Generative AI language model (LLM) | A neural network that produces text; here used to classify anecdotes and summarize flagged learners. |
| Redaction | Replacing learner names and identifiers with placeholders before text is sent to an AI service. |
| Fallback provider | The backup AI service used when the main one fails or reaches its quota. |
| Macro F1-score | The unweighted mean of per-class F1-scores, the harmonic mean of precision and recall [2]. |
| REST API | An HTTP interface organized around resources [3]; here documented with OpenAPI 3.1 [4]. |
| CI/CD | Continuous integration and continuous deployment: automatic testing of every change and automatic release of merged changes. |
| SUS | System Usability Scale, a 10-item usability questionnaire scored 0–100 [5], [6]. |
| ISO/IEC 25010 | The international product quality model for software and systems [7]. |

# Review of Related Literature and Systems

## Related Literature

### Teacher workload in Philippine public schools

David, Albert and Vizmanos found that public school teachers carry many duties besides the six hours of daily teaching set by the Magna Carta for Public School Teachers [8]. These include paperwork, reports, training, and tasks for government programs, and the authors argue that this crowds out instruction. They also note that public schools have far fewer administrative staff than private schools, and they recommend reducing non-teaching work. *Design implication:* Anecnotes targets two recurring paper tasks, the monthly SF2 transcription and compiling anecdotes. It keeps each to a few taps, so the system removes work rather than adding a new reporting duty.

### Early-warning indicators

Bowers reviews early-warning systems for dropping out of upper secondary school [9]. Attendance, behavior and course performance are the strongest and most widely used indicators, and their value depends on being timely and acted on by people who know the learner. *Design implication:* Anecnotes computes two indicators continuously from data teachers already record: repeated or severe behavior in anecdotes, and absence on several school days in a row. It hands them to the guidance counselor as flags to review, not as automated decisions or risk scores.

### Large language models as text classifiers

Brown et al. showed that large language models can perform new tasks from a short instruction and a few examples, without task-specific training [10]. Gilardi, Alizadeh and Kubli found that zero-shot ChatGPT was more accurate than crowd workers on several text-annotation tasks, at about a thirtieth of the cost [11]. Wang, Pang and Lin likewise report that LLMs are effective zero-shot classifiers on three of four datasets, especially for small teams without classification expertise [12]. Bucher and Martini caution that fine-tuned smaller models still outperform zero-shot generative models when labeled training data exist [13]. *Design implication:* the school has no labeled anecdotes to train on, so zero-shot classification with a written category guide is the practical first step. The model is chosen by configuration so it can be replaced, and the design keeps the option of a fine-tuned or local open-weight model [14] once labeled data exist. Accuracy is measured with macro F1 [2] rather than assumed.

### Code-switched Philippine text

Teachers write anecdotes in English, Filipino and Taglish. Herrera, Aich and Parde built TweetTaglish, a dataset of more than 20,000 Tagalog-English code-switched posts, because mixed-language text is common in Philippine discourse and poorly served by monolingual tools [15]. *Design implication:* the classification prompt states that records may be in English, Filipino or Taglish. The evaluation set deliberately includes Filipino and Taglish anecdotes.

### Responsible AI in education and data privacy

Yan et al.'s scoping review of 118 studies on LLMs in education finds recurring practical and ethical concerns: reliability, transparency, privacy, equity and beneficence. It recommends human-centred design throughout [16]. A later survey likewise lists data security, student privacy and bias mitigation as open requirements for educational LLM systems [17]. The Philippine Data Privacy Act requires proportionality, data minimization and security for personal data, which includes learners' records [1]. *Design implication:* names and learner reference numbers are redacted before any text leaves the server. Only synthetic data is used outside production. AI output is labeled as machine-generated and can be corrected, and every flag needs a counselor's decision. All AI calls and sensitive changes are logged. The web application follows common security practice (OWASP Top 10 [18]) and readable, accessible interface guidelines (WCAG 2.2 [19]).

### Offline data synchronization

Systems that accept writes on several devices must decide what happens when two copies of a record change independently. Amazon's Dynamo uses version vectors to detect concurrent updates and leaves their reconciliation to the application [20]. Conflict-free replicated data types merge concurrent updates automatically, but only for data types whose operations commute [21]. *Design implication:* anecdotes and roll calls are records with business rules, such as the 15-minute correction window and authorship. So Anecnotes detects stale offline changes with a version check on the server, lets the newest server version win by default, and asks the user to resolve conflicts explicitly. It does not merge automatically or let the last write win silently.

### Measuring usability and quality

The System Usability Scale is a ten-item questionnaire scored from 0 to 100 [5]. Lewis's review of thirty years of research supports its reliability and validity and recommends its continued use [22]. Bangor, Kortum and Miller map scores to adjective ratings, where about 68 is average and 80 or more is good [6]. ISO/IEC 25010 defines the product quality characteristics used for the second questionnaire [7]. *Design implication:* user acceptance testing uses both instruments, so results can be compared with other systems and with the course's targets.

## Existing Similar Systems

**DepEd Learner Information System (LIS).** DepEd's national system for learner enrollment and records. Official school forms such as SF1 (School Register) are generated from it and downloaded from it [23]. It holds official learner data but does not record daily seat-plan attendance or anecdotal behavior notes, and it has no behavior analysis.

**PowerSchool Student Information System.** A commercial school information system that records attendance. It documents behavior in two ways [24]. *Log Entries* are free-text notes about a student, such as discipline issues, attendance concerns and counselor meetings. *Incident Management* records formal disciplinary events with offenders, victims and witnesses. Categories are chosen by staff, and patterns are found through reports or add-ons. It does not produce DepEd school forms.

**ClassDojo.** A widely used classroom app in which teachers award or deduct points for behaviors and skills that they define, and share reports and messages with families [25]. It is free for teachers and families. It makes behavior recording quick, but it records points rather than narrative anecdotes, and it does not flag patterns for a counselor.

**SWIS (School-Wide Information System, PBISApps).** A web-based, subscription system for collecting office discipline referral data in schools that use Positive Behavioral Interventions and Supports [26]. It includes 16 standard school-wide reports, among them an equity report. It relies on structured referral forms filled in by staff rather than free-text notes, and it is not localized to the Philippines.

*Table 2.1 Comparison of existing systems with Anecnotes*

| Feature | DepEd LIS | PowerSchool | ClassDojo | SWIS | **Anecnotes** |
|---|---|---|---|---|---|
| Daily attendance by teacher | – | ✓ | – | – | ✓ (seat plan, offline on Android) |
| DepEd school forms | SF1 (and SF4–SF6) generated | – | – | – | SF1 import, SF2 export |
| Behavior records | – | Free-text log entries; incidents | Points for behaviors and skills | Structured referrals | Free-text anecdotes |
| Automatic category and severity | – | – (staff choose) | – | – (staff choose) | ✓ (AI, correctable) |
| Pattern detection | – | Reports, add-ons | Reports | 16 standard reports | Flags for a counselor + AI summary |
| Cost to a school | Provided by DepEd | Commercial license | Free (teachers, families) | Subscription | Free, open-source stack |

Cells are based on the products' public descriptions [23]–[26], accessed 2026-12-01; features may vary by edition and configuration. A dash means the feature is not part of the product's described core use.

## Synthesis

Existing systems either hold official learner records without day-to-day behavior notes (LIS), track behavior through fixed categories or structured forms (ClassDojo, SWIS), or are commercial platforms that do not fit DepEd forms or a public-school budget (PowerSchool). None turns teachers' free-text anecdotes into consistent categories and alerts a counselor to repeated behavior. Anecnotes fills this gap by combining DepEd-form attendance with AI-assisted classification of narrative anecdotes and an explainable flag rule, while keeping the counselor as the decision maker and the data on the school's own server.

# Requirements Specification

## Users and Roles

The system has three stored roles. An **Adviser** is a Teacher who is assigned to one or more sections; the adviser's extra permissions follow from that assignment, not from a separate role.

- **Teacher:** writes, edits and deletes their own anecdotes; sees the AI category and severity.
- **Adviser:** a teacher who additionally arranges the seat plan, takes roll call, exports SF2 and views statistics for their own sections.
- **Guidance:** reads all anecdotes, corrects AI categories, resolves anecdotes, confirms or dismisses behavior flags, reads AI summaries and views statistics for all sections.
- **Admin:** manages accounts, sections and students, imports SF1, corrects attendance after the window with a reason, reads the audit log and views all statistics.

```mermaid
flowchart LR
  T([Teacher]):::actor
  A([Adviser]):::actor
  G([Guidance]):::actor
  AD([Admin]):::actor
  T --- UC1[Write / edit own anecdote]
  T --- UC2[See AI category and severity]
  T --- UC0[Sign in / change password]
  A --- UC3[Arrange seat plan]
  A --- UC4[Take roll call]
  A --- UC5[Export SF2]
  A --- UC6[View statistics]
  G --- UC7[Correct category / resolve anecdote]
  G --- UC8[Review behavior flags]
  G --- UC9[Read AI summary]
  G --- UC6
  AD --- UC10[Manage accounts]
  AD --- UC11[Manage sections and students]
  AD --- UC12[Import SF1]
  AD --- UC13[Correct attendance after window]
  AD --- UC14[Read audit log]
  AD --- UC6
  A -. is a .-> T
  classDef actor fill:#eef,stroke:#446;
```

*Figure 3.1 Use case diagram*

*Table 3.1 Roles and permissions matrix (✓ allowed, O = own records or own sections only)*

| Permission | Teacher | Adviser | Guidance | Admin |
|---|---|---|---|---|
| Sign in, change own password | ✓ | ✓ | ✓ | ✓ |
| Create anecdote | ✓ | ✓ | ✓ | ✓ |
| Edit / delete anecdote | O | O | – | ✓ (delete) |
| Read anecdotes | O | O | ✓ | ✓ |
| Correct AI category, resolve anecdote | – | – | ✓ | ✓ |
| Review behavior flags, read AI summary | – | – | ✓ | ✓ |
| Seat plan, roll call, SF2 export | – | O | – | ✓ |
| Correct attendance after 15 minutes | – | – | – | ✓ (with reason) |
| Statistics | – | O | ✓ | ✓ |
| Manage sections, students, SF1 import | – | – | – | ✓ |
| Manage accounts | – | – | – | ✓ |
| Read audit log | – | – | – | ✓ |

Every rule is enforced by the API on every request; the client only hides buttons for convenience.

## Functional Requirements

The functional requirements are written as eighteen user stories (US-01 to US-18) with acceptance criteria. They are reproduced in full below.

<!-- include: design/user-stories.md -->

## Non-Functional Requirements

*Table 3.2 Non-functional requirements*

| ID | Category | Requirement | How it is met |
|---|---|---|---|
| NFR-1 | Security | All traffic uses HTTPS; passwords are hashed with bcrypt; API access uses revocable bearer tokens. | Cloudflare tunnel TLS; Laravel `hashed` cast; Sanctum tokens. |
| NFR-2 | Security | Role and section ownership checked server-side on every endpoint. | Controller checks; feature tests assert `403` for each role. |
| NFR-3 | Security | Sign-in is rate-limited; the API is throttled per user. | 5 attempts per minute per email and IP; 120 requests per minute per user. |
| NFR-4 | Security | Deactivated or locked accounts lose access at once. | Tokens revoked on change; `EnsureAccountIsActive` middleware. |
| NFR-5 | Privacy | Only the minimum data is sent to AI services, with names redacted; only synthetic data in development, tests and demos. | `Redactor` service; synthetic SF1 and anecdotes (RA 10173 [1]). |
| NFR-6 | Privacy | Every change to anecdotes, attendance, flags, accounts and AI use is audit-logged and cannot be edited. | `audit_logs` table, read-only endpoint. |
| NFR-7 | Performance | An anecdote saves at once; AI analysis runs in the background. | Queue worker; anecdote returns `analysis.status: pending`. |
| NFR-8 | Performance | API responses under 1 s for lists of 50 items on the demo server. | Pagination; indexes. Measured 2026-12-01 on the demo server (10 requests each): anecdotes (50 per page) mean 237 ms, max 510 ms; sections 155 ms; statistics 195 ms; flags 177 ms. Met. |
| NFR-9 | Availability | The system keeps working when one or both AI providers fail. | Fallback provider; failures logged; anecdote still saved. |
| NFR-10 | Availability | Data can be backed up and restored. | `backup.ps1` / `restore.ps1`; restore test recorded (Chapter 7). |
| NFR-11 | Usability | Roll call in 5 taps or fewer; anecdote in under a minute; SUS ≥ 68. | Seat-plan roll call (all present by default): one tap to open, taps only for absentees, one to save. UAT: SUS 71.3 (Table 6.3). Met. |
| NFR-12 | Maintainability | Every change passes lint, static analysis and tests before merging. | GitHub Actions required checks. |

## Requirements Traceability Matrix

*Table 3.3 Requirements traceability matrix (requirement → API endpoint → screen → test)*

| Story | API endpoint(s) | Screen | Automated tests |
|---|---|---|---|
| US-01 Sign in | `POST /auth/login`, `POST /auth/logout`, `GET /auth/me` | Sign-in | `AuthTest`, `app_test` |
| US-02 Manage accounts | `GET/POST /users`, `PATCH /users/{id}` | Manage accounts | `UserManagementTest`, `accounts_test` |
| US-03 Change password | `POST /auth/password` | Change password dialog | `ChangePasswordTest`, `change_password_test` |
| US-04 Import SF1 | `POST /imports/sf1`, `POST /imports/sf1/{id}/confirm` | Import SF1 | `Sf1ImportTest`, `sf1_import_test` |
| US-05 Seat plan | `PUT /sections/{id}/seat-plan` | Section → Seat plan | `SeatPlanTest`, `seat_plan_test` |
| US-06 Sections and students | `/sections`, `/students` (CRUD) | Sections, Section detail, Student form | `SectionTest`, `sections_test` |
| US-07 Roll call | `POST /attendance-sessions` | Roll call | `AttendanceTest`, `roll_call_test` |
| US-08 Correction window | `POST /attendance-sessions` (re-save), `GET /attendance-sessions` | Roll call (⚠ clock) | `AttendanceTest` |
| US-09 Export SF2 | `GET /sections/{id}/sf2`, `/sf2-link`, `/sf2-download/{id}` | Section → Export SF2 | `Sf2ExportTest` |
| US-10 Write anecdote | `POST /anecdotes` | Anecdote form | `AnecdoteTest` |
| US-11 Edit own anecdote | `PUT /anecdotes/{id}`, `DELETE /anecdotes/{id}` | Anecdote detail | `AnecdoteTest` |
| US-12 AI category and severity | `GET /anecdotes/{id}/analysis` | Anecdote detail (analysis card) | `AiAnalysisTest`, `RedactorTest` |
| US-13 Resolve anecdote | `POST /anecdotes/{id}/resolve`, `PUT /anecdotes/{id}` (override) | Anecdote detail | `AnecdoteTest` |
| US-14 Behavior flags | `GET /behavior-flags`, `GET/PATCH /behavior-flags/{id}` | Flags, Flag detail | `BehaviorFlagTest`, `flags_test` |
| US-15 AI summary | `GET /behavior-flags/{id}` (summary) | Flag detail (summary card) | `BehaviorFlagTest`, `flags_test` |
| US-16 Statistics | `GET /stats` | Statistics | `StatsTest`, `stats_test` |
| US-17 Audit log | `GET /audit-logs` | Audit log | `AuditLogTest`, `audit_log_test` |
| US-18 Sync status | (client-side; `device_sent_at`, `409` conflicts on saves) | Connection bar, Sync conflicts screen | `offline_test`, `conflict_test`, `offline_login_test`, `SyncConflictTest` |
| Added: per-student attendance | `GET /students/{id}/attendance` | Student screen (attendance card) | `StudentAttendanceTest`, `student_attendance_test` |
| Added: consecutive absences | `POST /attendance-sessions` (detector), `GET /behavior-flags` | Flags; attendance card ⚠ | `AbsenceFlagTest`, `flags_test` |
| Added: remembered sign-in | `GET /auth/me` (`offline_days`) | App lock, "Connect to continue" | `TokenIdleTest`, `offline_login_test` |

# System Design

## Architecture

Anecnotes follows a client–server architecture. The Flutter client (web and Android) talks only to the Laravel REST API; it never calls an AI provider. The API stores data in PostgreSQL, puts AI work on a database-backed queue, and a separate queue worker calls the AI providers through one OpenAI-compatible client. Caddy serves the compiled web client and proxies `/api` to the API container; Cloudflare's tunnel gives the server a public HTTPS address without opening ports.

```mermaid
flowchart TB
  subgraph Clients
    W[Flutter web app<br/>browser]
    M[Flutter Android app]
  end
  subgraph Server["Docker Compose on the school server"]
    P[Caddy reverse proxy<br/>serves web build]
    API[Laravel 12 API<br/>Sanctum, controllers]
    Q[Queue worker<br/>AnalyzeAnecdote, summaries]
    DB[(PostgreSQL 17)]
  end
  subgraph AI["AI providers (OpenAI-compatible)"]
    G[Groq — main]
    O[OpenRouter — fallback]
  end
  CF[Cloudflare tunnel<br/>HTTPS]
  W & M -->|HTTPS JSON| CF --> P -->|/api| API
  API <--> DB
  API -->|dispatch job| DB
  Q <--> DB
  Q -->|redacted text| G
  Q -.->|on failure| O
```

*Figure 4.1 System architecture*

```mermaid
flowchart TB
  subgraph Laptop["Demo server (Windows laptop, Docker Desktop)"]
    direction TB
    subgraph Compose["compose.yaml"]
      db[db: postgres:17-alpine<br/>volume db-data]
      api[api: PHP 8.2 / Laravel<br/>volume api-storage]
      queue[queue: same image, queue:work]
      web[web: Flutter web build]
      proxy[proxy: caddy:2-alpine<br/>port HTTP_PORT 8088]
      qt[quicktunnel: cloudflared]
    end
    runner[GitHub Actions self-hosted runner]
  end
  GH[GitHub: repository + Actions] -->|deploy job| runner -->|docker compose up --build| Compose
  qt -->|outbound tunnel| CFE[Cloudflare edge<br/>*.trycloudflare.com]
  Users[Teachers' phones and browsers] --> CFE
  LAN[Phones on school Wi-Fi] -->|LAN :8088| proxy
```

*Figure 4.2 Deployment diagram*

## Database Design

The database has eleven main tables. Learners are linked to sections through enrollments, which also hold the seat. Attendance sessions and anecdotes use client-generated UUIDs so that a repeated save never creates a duplicate. The entity-relationship diagram (Figure 4.3) and the full data dictionary follow.

<!-- include: design/erd.md -->

## API Design Summary

The API is versioned under `/api/v1`, uses JSON throughout, wraps single resources in `data` and paginates lists with `data` and `meta`. Errors share one shape, `{ "message": ..., "errors": { field: [...] } }`. The complete reference, generated from the OpenAPI 3.1 document [4] and checked against the code, is Appendix B.

*Table 4.1 API design summary (38 operations)*

| Area | Endpoints |
|---|---|
| System | `GET /api/health` |
| Auth | `POST /auth/login`, `POST /auth/logout`, `GET /auth/me`, `POST /auth/password` |
| Users | `GET /users`, `POST /users`, `PATCH /users/{user}` |
| School setup | `/sections` (list, create, show, update, delete), `PUT /sections/{id}/seat-plan`, `POST /imports/sf1`, `POST /imports/sf1/{id}/confirm` |
| Students | `/students` (list, create, show, update, delete) |
| Attendance | `GET/POST /attendance-sessions`, `GET /sections/{id}/sf2`, `GET /sections/{id}/sf2-link`, `GET /sf2-download/{id}` (signed) |
| Anecdotes | `/anecdotes` (list, create, show, update, delete), `POST /anecdotes/{id}/resolve`, `GET /anecdotes/{id}/analysis` |
| Behavior flags | `GET /behavior-flags`, `GET /behavior-flags/{id}`, `PATCH /behavior-flags/{id}` |
| Statistics, Audit | `GET /stats`, `GET /audit-logs` |

## User Interface Design

The client has a bottom navigation bar with **Sections**, **Anecdotes** and, for guidance and admins, **Flags**; role-specific tools (SF1 import, accounts, audit log, statistics, change password) sit in the account menu. The M2 wireframes are reproduced below.

<!-- include: design/wireframes.md -->

**Wireframes versus final screens.** Figure 4.7 shows the final screens (Android app, sample data) that correspond to the wireframes above; the SF1 import (wireframe 08) is web-only and not shown.

| Wireframe | Final screen | Change from the wireframe |
|---|---|---|
| 01 Sign in | <img src="../screenshots/01-sign-in.png" width="110"> | As designed; added the connection bar with the server address (Android). |
| 02 Teacher home | <img src="../screenshots/03-home.png" width="110"> | Bottom bar with Sections, Anecdotes and (guidance, admin) Flags; tools moved to the account menu. |
| 03 Roll call | <img src="../screenshots/08-roll-call.png" width="110"> | Seat plan with tap-to-cycle marks, counts per status, periods (whole day, morning, afternoon) and the correction-window notice. |
| 04 New anecdote | <img src="../screenshots/04-anecdote-form.png" width="110"> | Location chips added for speed; student search by name or LRN. |
| 05 Anecdote detail | <img src="../screenshots/05-anecdote-ai.png" width="110"> | AI result shown as a labeled card (category, severity, confidence) with Change category. |
| 06 Guidance flags | <img src="../screenshots/14-flag-list.png" width="110"> | Flags grouped in To review, Confirmed and Dismissed tabs. |
| 07 Flag detail | <img src="../screenshots/15-flag-detail.png" width="110"> | AI summary with numbered sources per sentence; Confirm and Dismiss with a note. |

*Figure 4.7 Final screens corresponding to the wireframes*

## Security Design

**Authentication.** A user signs in with email and password. The API checks the password hash, the account's active and lock status and the rate limit, then issues a Laravel Sanctum personal access token, which the client stores in secure storage (Android Keystore-backed on the phone) and sends as `Authorization: Bearer`. Signing out revokes the token; changing a password revokes the user's other tokens; an admin's lock, deactivation or password reset revokes all of them. A token expires after `TOKEN_IDLE_DAYS` (1–30, default 7) without use rather than after a fixed lifetime, so a teacher who works offline is not cut off; on the phone, a remembered sign-in opens only behind the phone's own screen lock (PIN, pattern or fingerprint) and only within the same number of days since the server last answered.

```mermaid
sequenceDiagram
  actor U as User
  participant C as Flutter client
  participant A as Laravel API
  participant D as PostgreSQL
  U->>C: email + password
  C->>A: POST /api/v1/auth/login
  A->>A: rate limit (5/min per email+IP)
  A->>D: find user by email
  D-->>A: user (hash, role, is_active, locked_until)
  alt wrong password, locked or inactive
    A-->>C: 401 / 403 / 429
    C-->>U: error message
  else valid
    A->>D: insert personal_access_token, update last_login_at, audit log
    A-->>C: 200 { token, user { role, advised_sections } }
    C->>C: store token in secure storage
    C-->>U: home screen for the role
  end
  Note over C,A: every later request: Authorization: Bearer token<br/>middleware: auth:sanctum, EnsureAccountIsActive, throttle:api
```

*Figure 4.4 Sequence diagram: sign in*

**Authorization rules.** Each controller action checks the caller's role and, where it applies, ownership: advisers act only on sections whose `adviser_id` is theirs; teachers edit and delete only anecdotes they wrote; guidance and admins read all anecdotes; only admins write users, sections, students and imports, read the audit log and edit attendance after the correction window (with a required reason). Signed SF2 download links carry the requesting user and expire after 5 minutes, and the role check is repeated on download.

**Data protection.** Secrets (database password, AI keys, app key) live only in the server's `.env`, never in the repository or the client. The audit log records who did what, with old and new values, and has no update or delete endpoint.

## Design of the Technology Integration

The integrated technology is a generative AI language model used for two tasks: classifying each anecdote by category and severity, and summarizing a flagged learner's anecdotes for the counselor. Its full design (provider choice, redaction, prompt contract, flag rule, fallback, logging, evaluation plan and responsible use) is reproduced below.

<!-- include: design/integration-design.md -->

# Implementation

## Technology Stack

*Table 5.1 Technology stack*

| Layer | Technology | Reason |
|---|---|---|
| Client | Flutter (Dart 3.13), Material 3; packages `http`, `flutter_secure_storage`, `file_picker`, `intl` | One codebase for web and Android; strong widget testing [27]. |
| API | Laravel 12 on PHP 8.2; Sanctum 4 tokens; database queue | Mature, batteries-included framework with migrations, validation, queues and testing [28]. |
| Spreadsheets | PhpSpreadsheet 5 | Reads SF1 and writes SF2 in the original Excel layout. |
| API docs | Scramble (code-generated OpenAPI) + hand-maintained OpenAPI 3.1 | Live docs at `/api/docs`; examples and checks in the repository [4]. |
| Database | PostgreSQL 17 | Reliable open-source RDBMS with UUIDs, time zones and JSON [29]. |
| AI | Groq (main) and OpenRouter (fallback) through one OpenAI-compatible client; open-weight model such as Qwen2.5 recommended for on-premises use [14] | Free tiers for the demo; provider set by configuration, not code. |
| Hosting | Docker Compose; Caddy 2; Cloudflare tunnel | Reproducible one-server deployment; HTTPS without a public IP [30]. |
| CI/CD | GitHub Actions (hosted runners for checks, self-hosted runner for deploy) | Required checks on every PR; deploy on merge. |
| Quality | Pest, Larastan (PHPStan), Laravel Pint; `flutter analyze`, `flutter test` | Tests, static analysis and consistent style. |

## Project Structure

```text
itsd85-final-bsit4cx-anecnotes/
├── backend/                Laravel API
│   ├── app/Http/Controllers   one controller per resource (Anecdote, AttendanceSession, …)
│   ├── app/Jobs               AnalyzeAnecdote (queued AI classification)
│   ├── app/Models             Eloquent models (11 tables)
│   ├── app/Services/Ai        AiClient, AnecdoteClassifier, Redactor
│   ├── app/Services/Flags     FlagDetector, FlagSummarizer
│   ├── app/Services/Sf1, Sf2  SF1 parser, SF2 writer
│   ├── database/migrations    schema; seeders for demo accounts
│   └── tests/Feature, Unit    Pest tests
├── frontend/               Flutter client (lib/api, lib/screens, lib/widgets; test/)
├── deploy/                 Caddyfile, backup/restore and runner scripts
├── docs/                   design, user manual, API reference, paper, evaluation
├── compose.yaml            db, api, queue, web, proxy, tunnel services
└── .github/workflows/ci-cd.yml
```

## Key Modules and Algorithms

**AI client with fallback (`AiClient`).** Sends an OpenAI-compatible chat-completion request to each configured provider in order. A provider is skipped on timeout, HTTP error, rate limit or an unparseable answer, and the next is tried; the fallback provider may hold a list of models, tried in turn. Every attempt is written to `ai_analyses` with provider, model, outcome (`ok`, `fallback_used`, `failed`), latency, attempt number and a SHA-256 hash of the input. If all providers fail, the anecdote stays saved and the job is retried later.

**Redaction (`Redactor`).** Before any text leaves the server, every 12-digit number (an LRN) becomes `[LRN]`, and the names of the learners involved are replaced with placeholders, matched as whole words, case-insensitively and longest first (so "Dela Cruz" is replaced before "Cruz"). It is covered by its own unit tests.

**Classification (`AnecdoteClassifier`, `AnalyzeAnecdote` job).** Asks the model for a JSON answer with one of eight categories, a severity (`low`, `medium`, `high`) and a confidence; the answer is validated against the enumerations before it is stored. A human override (`category_override`, `severity_override`) always wins over the AI.

**Repeated-behavior detection (`FlagDetector`).** Runs after each analysis or override. For a learner, it takes each anecdote's final category and severity (override first, else the latest successful AI result) and:

```text
for each high-severity anecdote not yet in a high_severity flag:
    create flag(trigger = high_severity, anecdotes = [it])
for each category c:
    window = anecdotes of category c with occurred_at in the last 30 days
    if |window| >= 3:
        if a pending count_rule flag for (student, c) exists: add the new anecdotes to it
        else: create flag(trigger = count_rule, category = c, anecdotes = window)
```

**Flag summary (`FlagSummarizer`).** Sends the redacted anecdotes of a flag and asks for a short summary in which every sentence cites the anecdote numbers it is based on; citations are validated before the summary is shown, labeled machine-generated.

**Attendance correction window.** On each save the server stores the phone time and its own receipt time. Edits are accepted within 15 minutes of the first save; after that, only an admin may edit, with a reason. If the phone and server clocks differ by more than 10 minutes the session is marked `clock_skew` for admin review. Every edit is audit-logged with old and new marks.

**Consecutive-absence detector (`AbsenceDetector`).** Runs after every roll call save, including late syncs from phones. A school day is a date on which the section had a roll call, so weekends and holidays neither count nor break a streak; a day counts as absent only if every roll call that day marked the learner absent. At `ABSENCE_STREAK_DAYS` (default 3) a flag with trigger `absence_streak` is raised; a growing streak updates the same flag. No AI is involved and no summary is generated.

**Offline sync (`OfflineSync`, Android only).** New anecdotes and roll calls, anecdote edits and resolutions made offline go to an encrypted outbox; reads the teacher made online are cached and served offline. Sync runs every minute, when the connection returns, or on *Sync now*. Edits carry the version they were based on (`base_updated_at`; roll calls are compared by phone time); a stale change gets `409` with the server's current version and is shown in a side-by-side conflict screen where the user keeps the server version (default), keeps theirs (resent with `force`, still subject to permissions and the correction window) or picks per field. Records unsent for more than three days wait for review; a token rejected during sync keeps the same teacher's unsent records.

```php
// AttendanceSessionController (excerpt)
$deviceTime = CarbonImmutable::parse($data['device_time']);
$skewed = abs($now->diffInMinutes($deviceTime)) > config('attendance.clock_skew_minutes');
```

**SF1 import and SF2 export.** The SF1 parser reads the class list from the DepEd Excel layout, matches learners by LRN and shows a preview of new, matched and problem rows before anything is saved. The SF2 writer fills the monthly attendance grid and totals in the SF2 layout.

## Coding Standards

- PHP follows the Laravel preset of Laravel Pint (PSR-12 based) and passes Larastan (PHPStan) analysis; Dart follows `flutter_lints`, checked by `flutter analyze`.
- Controllers validate input with Laravel validation rules and document role rules in their doc comments, which Scramble turns into API documentation.
- Every feature ships with tests: Pest feature tests per endpoint (including `403` cases per role) and Flutter widget tests against a fake server.
- Only synthetic data appears in code, tests, fixtures and demos.

## Git Workflow and Branch Rules

All work happens on short-lived branches (`feat/…`, `fix/…`, `docs/…`) and reaches `main` through a pull request. A GitHub ruleset on `main` blocks direct pushes and force-pushes and requires the `backend` and `frontend` checks to pass. Each pull request closes its GitHub issue, and issues move across a project board (To do → In progress → Review → Done). Merging to `main` triggers deployment. Commit messages are in the imperative mood and describe why a change was made.

# Testing and Evaluation

## Test Plan

| Level | Tool | What is tested | When |
|---|---|---|---|
| Unit | Pest | Redaction, helpers | Every PR |
| API / feature | Pest (SQLite locally, PostgreSQL in CI) | Every endpoint: success, validation `422`, role `403`, audit entries, AI fallback (with faked providers) | Every PR |
| Static analysis | Larastan, Pint, `flutter analyze` | Types, style | Every PR |
| Widget | `flutter test` with a fake API server | Each screen's main flows and role visibility | Every PR |
| Smoke | Deploy job | `/api/health` reports the deployed commit | Every merge |
| Manual end-to-end | Browser and Huawei Android 10 phone | Roll call, anecdote, flags, SF2 on the live system | Each milestone |
| AI evaluation | Script over labeled synthetic anecdotes | Macro F1, flag precision/recall, latency (T5) | M5 |
| Acceptance | SUS and ISO/IEC 25010 questionnaires | Usability and quality with ≥ 5 target users | M5 |

## Automated Test Results

*Table 6.1 Automated test summary (main branch, 2026-12-01)*

| Suite | Tests | Assertions | Result |
|---|---|---|---|
| Backend feature and unit (Pest) | 115 | 536 | All pass |
| Static analysis (Larastan) | — | — | No errors |
| Flutter widget tests | 77 | — | All pass |
| `flutter analyze` | — | — | No issues |

The full test-case list with pass/fail is Appendix C.

**Coverage.** Client: `flutter test --coverage` covers **84.6 %** of lines (2,666 of 3,152) in `lib/`. Backend: line coverage was not measured because neither Xdebug nor PCOV is installed on the development machine or the CI runner; instead every API endpoint has at least one feature test, including its `403` and `422` cases (traceability matrix, Table 3.3). A green pipeline run is shown in Figure 7.2.

## Evaluation of the Integrated Technology (T5)

The evaluation plan is described in Section 4.6 (integration design, §10). It was run on 2026-12-01 with `php artisan ai:evaluate`, which sends each test item through the production classifier (prompt `classify.v1`, name redaction, answer validation and provider fallback) without saving to the database. The test set has 64 synthetic anecdotes, 8 per category, in English, Filipino and Taglish, labeled by hand before the run. There are also 10 simulated student timelines, 5 of which should raise a flag. The flag rule was applied to the AI's labels. The files and the full report (confusion matrix, per-category scores, every prediction) are in `docs/evaluation/`.

*Table 6.2 AI integration evaluation (T5), Groq `qwen/qwen3.8-27b`, 86 calls*

| Measure | Target | Result | Met? |
|---|---|---|---|
| Category macro F1 (64 labeled synthetic anecdotes) | ≥ 0.75 | 0.98 (63 of 64 correct) | Yes |
| Severity macro F1 / accuracy | report | 0.88 / 0.88 (all 5 *high* cases found) | — |
| Flag precision (10 simulated timelines) | ≥ 0.80 | 1.00 (TP 5, FP 0) | Yes |
| Flag recall | ≥ 0.80 | 1.00 (FN 0) | Yes |
| Mean / 95th-percentile latency per classification | report | 1.29 s / 2.25 s | — |
| Share of calls served by the fallback / failed | report | 0 / 0 of 86 | — |
| Same test set on a small local model | comparison | Not run (planned with Ollama) | — |

**Interpretation and limitations.** The only category error is an ambiguous case: a student missing class for a quiz bee was labeled *other* and classified as *attendance_tardiness*. Severity errors lean toward *medium* for incidents labeled *low*, so the model errs on the cautious side. The results are likely optimistic, for four reasons:
- The labels were written from the same category definitions the model is given.
- The synthetic texts are clearer than real notes.
- The timelines are deliberately unambiguous.
- It was a single run on a single model.

A guidance counselor should re-label a sample, and the evaluation should be repeated with consented, anonymized real anecdotes before the model's accuracy is relied on. The evaluation also showed that the count rule includes *positive_behavior*, so three commendations in 30 days would raise a flag. This should be excluded or treated as recognition.

## User Acceptance Testing

**Participants.** Six target users took part on 2026-12-01: two advisers and one subject teacher on the Android app, and two guidance counselors and one administrator on the web, with less than 2 to 10 years of school work. They are identified only as R1–R6. Each signed the consent form (Appendix E) under RA 10173 [1] and used a demo account with synthetic data.

**Procedure.** Each participant receives a demo account with synthetic data and performs the tasks for their role from the User Manual (Appendix A), then answers the SUS questionnaire [5] and the ISO/IEC 25010 questionnaire [7] (3–4 Likert items for each of functional suitability, performance efficiency, usability, reliability and security).

**Interpretation.** SUS scores are computed per respondent (0–100) and averaged; 68 is about average and 80 or more is good [6]. ISO/IEC 25010 item means use the scale 4.20–5.00 Excellent, 3.40–4.19 Very Good, 2.60–3.39 Good, 1.80–2.59 Fair, 1.00–1.79 Poor.

*Table 6.3 SUS and ISO/IEC 25010 results (n = 6)*

| Instrument / characteristic | Mean | Interpretation |
|---|---|---|
| SUS (0–100) | 71.3 (SD 12.4, range 50–82.5) | Above average (68); "good" |
| Functional suitability | 5.00 | Excellent |
| Performance efficiency | 4.72 | Excellent |
| Usability | 4.83 | Excellent |
| Reliability | 4.72 | Excellent |
| Security | 4.83 | Excellent |
| **ISO/IEC 25010 overall** | **4.82** | **Excellent** |

**Task completion.** All 44 tasks were completed: 36 (82 %) without help and 8 with help, 3 by an adviser who rarely
uses technology and 5 by the administrator. **Comments.** Respondents liked easier attendance on the phone, not
having to compile records by hand, and easier monitoring of learners; they found a new system takes getting used to,
and two suggested a built-in guide and two a color theme option.

**Interpretation.** Both targets of objective 5 are met (SUS ≥ 68, ISO/IEC 25010 ≥ 3.40). The quality ratings show a
ceiling effect, and the SUS spread is wide: the lowest scores came from the respondent with little technology use (50)
and a counselor who needed to ask what to click at first (65). The sample is small and purposive, the sessions were
facilitated by the developer (possible social-desirability bias), and each respondent used the system in one session
with synthetic data. The results support acceptance for a pilot, not long-term usability. The clearest improvement is
an in-app guide, especially for administrator tasks. Per-respondent results: `docs/evaluation/uat-summary.md`.

# Deployment and Operations

## Infrastructure

The system runs on one machine with Docker Compose (Figure 4.2): PostgreSQL 17 with a named volume, the Laravel API, a queue worker from the same image, the compiled Flutter web build, a Caddy reverse proxy on `HTTP_PORT` (8088 on the demo laptop) and a Cloudflare tunnel container that publishes the site over HTTPS. A school deployment would use the same `compose.yaml` on an Ubuntu server, with a named Cloudflare tunnel on the school's domain and a local open-weight model in place of the free hosted providers.

## CI/CD Pipeline

```mermaid
flowchart LR
  PR[Pull request] --> B[backend job<br/>Pint · Larastan · Pest on PostgreSQL]
  PR --> F[frontend job<br/>flutter analyze · flutter test]
  B & F --> R{Required checks pass?}
  R -- no --> X[Merge blocked]
  R -- yes --> M[Merge to main<br/>by the developer]
  M --> D[deploy job on self-hosted runner]
  D --> E[Copy server .env] --> C[docker compose up --build] --> S[Seed demo accounts<br/>idempotent] --> H[Smoke test:<br/>/api/health shows the commit]
```

*Figure 7.1 CI/CD pipeline*

<img src="../screenshots/pipeline-run.png" width="560">

*Figure 7.2 A green pipeline run on GitHub Actions (backend, frontend and deploy; run #78, 5 min 47 s)*

## Environment Variables

*Table 7.1 Environment variables (names only; values live in the server's `.env`)*

| Group | Variables |
|---|---|
| App | `APP_NAME`, `APP_KEY`, `APP_ENV`, `APP_DEBUG`, `APP_URL`, `APP_VERSION`, `FRONTEND_URL`, `HTTP_PORT` |
| Database and queue | `DB_CONNECTION`, `DB_HOST`, `DB_PORT`, `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD`, `QUEUE_CONNECTION` |
| Security | `LOGIN_MAX_ATTEMPTS`, `TOKEN_IDLE_DAYS` (1–30, default 7: days a phone may stay signed in offline), `BCRYPT_ROUNDS`, `DEMO_PASSWORD` |
| Business rules | `ABSENCE_STREAK_DAYS` (default 3), `ATTENDANCE_EDIT_WINDOW_MINUTES`, `FLAG_MIN_COUNT`, `FLAG_WINDOW_DAYS`, `FLAG_TRGM_THRESHOLD` (reserved) |
| AI main provider | `AI_ENABLED`, `AI_BASE_URL`, `AI_MODEL`, `AI_API_KEY`, `AI_TIMEOUT_SECONDS`, `AI_MAX_REQUESTS_PER_MINUTE` |
| AI fallback | `AI_FALLBACK_BASE_URL`, `AI_FALLBACK_MODEL` (comma-separated list), `AI_FALLBACK_API_KEY`, `AI_FALLBACK_REASONING` |
| Tunnel | `CLOUDFLARE_TUNNEL_TOKEN` (named tunnel with a fixed domain; optional) |

Laravel's standard mail, cache, session and log variables are also present in `.env.example` with defaults.

## Deploy, Rollback, Backup and Restore

**Deploy** is automatic on merge (Figure 7.1). **Rollback:** revert the faulty pull request on GitHub (or re-run the deploy job of the last good commit); the pipeline redeploys the previous version. If a release included a migration, restore the latest backup (below) or run `php artisan migrate:rollback` in the `api` container before redeploying the older version. The operational procedures, including the backup and restore scripts and the recorded restore test, follow. The complete Deployment and Operations Manual (installation, configuration, daily start, public address, deployment, rollback, backups, monitoring, routine tasks, the Android app and troubleshooting) is `docs/05-operations/deployment-operations-manual.pdf`.

<!-- include: ../deployment.md -->

## Monitoring

- `/api/health` reports database status and the deployed commit; the deploy job fails if it does not show the new commit.
- AI health: the `ai_analyses` table shows each call's provider, outcome and latency; a rise in `fallback_used` or `failed` signals a retired or rate-limited model.
- Docker restarts crashed containers (`restart: unless-stopped`); `docker compose ps` and `docker logs` give status and logs.
- The audit log (Admin → Audit log) records every sensitive change.

## Known Issues

1. **Offline mode is an MVP** (issue #11). Delivered: an encrypted outbox for new anecdotes and roll calls, a read cache of the last-seen sections, class lists and roll calls, offline sign-in with the last profile, automatic and manual ("Sync now") sync, and a connection bar with the unsynced count and last sync time (US-18 AC1, partly AC2). Offline edits and resolutions are queued too. **Conflict rule:** the newest version on the server is the source of truth; a stale offline change (older than the server's latest change of that record) is answered `409` with the server's version and shown on the phone in a side-by-side conflict screen, where the user keeps the server version (default), uses the phone version (resent with `force`, still subject to permissions and the correction window, audit-logged) or, for anecdotes, picks per field. Unsent records older than 3 days wait for the user to send or discard them. **Offline sign-in:** after one online sign-in the phone stays signed in behind the phone's own screen lock (`local_auth`), for up to `TOKEN_IDLE_DAYS` (1–30, default 7) since it last reached the server; server tokens expire after the same idle time (renewed by use) instead of a fixed lifetime. A token rejected during sync signs the user out but keeps their unsent records (dropped if a different user signs in). Not delivered: Wi-Fi-only sync setting, delta sync of server changes (US-18 AC3). Release APKs may block `http://` LAN addresses (Android cleartext policy); the public HTTPS address works.
2. **Temporary public URL** (issue #18). The quick-tunnel address changes when the tunnel restarts; a named tunnel needs a domain. Mitigation: the Android app lets the user type the current server address on any screen (connection bar), and `tunnel-url.bat` on the server shows the current address.
3. **Similar-wording grouping** (US-14 AC2, `pg_trgm`) not implemented.
4. **Free AI models** can be retired or rate-limited without notice; the model list is configuration and must be watched.
5. The demonstration server is a laptop; it must be running, with Docker Desktop and the self-hosted runner started, for the public URL and deployments to work.

# Summary, Conclusions and Recommendations

## Summary

Anecnotes was built as a Flutter client and a Laravel REST API on PostgreSQL, deployed with Docker Compose through a GitHub Actions pipeline. It delivers the eighteen user stories, US-18 (sync status) in part: role-based accounts, SF1 import, seat-plan roll call with a 15-minute correction window and clock-skew detection, SF2 export, anecdotes with AI classification and human correction, behavior flags with AI summaries, statistics with pie, bar and line charts, account management and an audit log. Beyond the stories it added per-student attendance history, consecutive-absence flags, an offline mode for the Android app (outbox, read cache, remembered sign-in behind the phone's screen lock) and explicit sync-conflict resolution.

*Table 8.1 Objectives versus results*

| Specific objective | Result | Status |
|---|---|---|
| 1. Enforce three roles on the server | Role and ownership checks on every endpoint, with `403` tests per role | Achieved |
| 2. SF1 import, SF2 export, roll call in ≤ 5 taps online or offline | SF1 and SF2 done; roll call is one tap to open and one to save when all are present, online or offline on the Android app (SF2 export itself needs a connection) | Achieved |
| 3. Classification macro F1 ≥ 0.75 on ≥ 60 anecdotes | Macro F1 0.98 on 64 synthetic anecdotes (Table 6.2; limitations noted) | Achieved |
| 4. Flag precision and recall ≥ 0.80 | Precision 1.00, recall 1.00 on 10 simulated timelines (Table 6.2) | Achieved |
| 5. SUS ≥ 68 and ISO/IEC 25010 mean ≥ 3.40 with ≥ 5 users | SUS 71.3 and ISO/IEC 25010 4.82 with 6 users covering all roles (Table 6.3) | Achieved |

## Conclusions

All five specific objectives were met. Roles are enforced on every request (objective 1). SF1 import, SF2 export and a few-tap roll call work online and, on the Android app, offline (objective 2). On synthetic test sets, the classifier exceeded its F1 target and the flag rule its precision and recall targets (objectives 3 and 4), with the limitations stated in Section 6.3. Six target users rated the system above the usability and quality targets (objective 5). The project shows that a small public school can centralize attendance and anecdotal records on a free, open-source stack, and that a language model wrapped in redaction, logging and fallback can turn free-text anecdotes into countable categories. It also shows that explainable rules with counselor confirmation keep the AI advisory. The evidence comes from synthetic data and short sessions. Whether the system shortens the time from a first incident to counselor contact must be shown in a pilot with real use.

## Recommendations

1. Implement the offline-first Android mode, starting with the partial design (offline capture and manual sync), to meet the classroom connectivity constraint.
2. For real school use, replace the free hosted AI providers with an open-weight model (for example Qwen2.5 [14]) served on the school's own server, so no learner text leaves the school.
3. Add similar-wording grouping (`pg_trgm`) to catch repeated incidents the classifier puts in different categories.
4. Move to a permanent domain and a named Cloudflare tunnel, and to a dedicated server.
5. Evaluate with real (consented, anonymized) anecdotes under a data-sharing agreement, and periodically re-check classifier accuracy as models change.
6. Pilot with one grade level for a full grading period and measure time saved on SF2 and the time from first incident to counselor contact.

# References {.unnumbered}

IEEE style, numbered in order of first citation. 30 sources, 20 of them from 2021 or later. Check access dates and editions before submission.

[1] Republic of the Philippines, *Republic Act No. 10173: Data Privacy Act of 2012*, Aug. 15, 2012.

[2] M. Sokolova and G. Lapalme, "A systematic analysis of performance measures for classification tasks," *Information Processing & Management*, vol. 45, no. 4, pp. 427–437, 2009.

[3] R. T. Fielding, "Architectural styles and the design of network-based software architectures," Ph.D. dissertation, Univ. of California, Irvine, 2000.

[4] OpenAPI Initiative, *OpenAPI Specification v3.1.0*, Feb. 2021. [Online]. Available: https://spec.openapis.org/oas/v3.1.0

[5] J. Brooke, "SUS: A 'quick and dirty' usability scale," in *Usability Evaluation in Industry*, P. W. Jordan *et al.*, Eds. London, U.K.: Taylor & Francis, 1996, pp. 189–194.

[6] A. Bangor, P. Kortum, and J. Miller, "Determining what individual SUS scores mean: Adding an adjective rating scale," *Journal of Usability Studies*, vol. 4, no. 3, pp. 114–123, 2009.

[7] *Systems and Software Engineering — Systems and Software Quality Requirements and Evaluation (SQuaRE) — Product Quality Model*, ISO/IEC 25010:2023, 2023.

[8] C. C. David, J. R. G. Albert, and J. F. V. Vizmanos, "Pressures on public school teachers and implications on quality," Philippine Institute for Development Studies, Policy Notes, 2019.

[9] A. J. Bowers, "Early warning systems and indicators of dropping out of upper secondary school: The emerging role of digital technologies," in *OECD Digital Education Outlook 2021*. Paris: OECD Publishing, 2021.

[10] T. Brown *et al.*, "Language models are few-shot learners," in *Advances in Neural Information Processing Systems*, vol. 33, 2020, pp. 1877–1901.

[11] F. Gilardi, M. Alizadeh, and M. Kubli, "ChatGPT outperforms crowd workers for text-annotation tasks," *Proceedings of the National Academy of Sciences*, vol. 120, no. 30, Art. no. e2305016120, 2023.

[12] Z. Wang, Y. Pang, and Y. Lin, "Large language models are zero-shot text classifiers," arXiv:2312.01044, 2023.

[13] M. J. J. Bucher and M. Martini, "Fine-tuned 'small' LLMs (still) significantly outperform zero-shot generative AI models in text classification," arXiv:2406.08660, 2024.

[14] Qwen Team, "Qwen2.5 technical report," arXiv:2412.15115, 2024.

[15] M. Herrera, A. Aich, and N. Parde, "TweetTaglish: A dataset for investigating Tagalog-English code-switching," in *Proc. 13th Language Resources and Evaluation Conference (LREC)*, Marseille, France, 2022, pp. 2090–2097. [Online]. Available: https://aclanthology.org/2022.lrec-1.225

[16] L. Yan *et al.*, "Practical and ethical challenges of large language models in education: A systematic scoping review," arXiv:2303.13379, 2023.

[17] S. Wang *et al.*, "Large language models for education: A survey and outlook," arXiv:2403.18105, 2024.

[18] OWASP Foundation, "OWASP Top 10:2021," 2021. [Online]. Available: https://owasp.org/Top10/

[19] W3C, *Web Content Accessibility Guidelines (WCAG) 2.2*, W3C Recommendation, Oct. 2023.

[20] G. DeCandia *et al.*, "Dynamo: Amazon's highly available key-value store," in *Proc. 21st ACM Symposium on Operating Systems Principles (SOSP)*, 2007, pp. 205–220.

[21] M. Shapiro, N. Preguiça, C. Baquero, and M. Zawirski, "Conflict-free replicated data types," in *Proc. 13th International Symposium on Stabilization, Safety, and Security of Distributed Systems (SSS)*, 2011, pp. 386–400.

[22] J. R. Lewis, "The System Usability Scale: Past, present, and future," *International Journal of Human–Computer Interaction*, vol. 34, no. 7, pp. 577–590, 2018.

[23] Department of Education, "Learner Information System (LIS)," 2025. [Online]. Available: https://lis.deped.gov.ph/ (accessed Dec. 1, 2026).

[24] StrongMind, "Use log entries or incident management" (PowerSchool SIS), School Support Center. [Online]. Available: https://schoolsupport.strongmind.com/hc/en-us/articles/16752737968916-Use-Log-Entries-or-Incident-Management (accessed Dec. 1, 2026).

[25] ClassDojo, "Points," 2025. [Online]. Available: https://www.classdojo.com/points (accessed Dec. 1, 2026).

[26] PBISApps, "SWIS Suite," 2025. [Online]. Available: https://www.pbisapps.org/products/swis (accessed Dec. 1, 2026).

[27] Google, "Flutter documentation," 2025. [Online]. Available: https://docs.flutter.dev

[28] Laravel, "Laravel 12.x documentation," 2025. [Online]. Available: https://laravel.com/docs/12.x

[29] The PostgreSQL Global Development Group, "PostgreSQL 17 documentation," 2024. [Online]. Available: https://www.postgresql.org/docs/17/

[30] Cloudflare, "Cloudflare Tunnel," Cloudflare Docs, 2025. [Online]. Available: https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/

# Appendices {.unnumbered}

## Appendix A. User Manual (D2) {.unnumbered}

<!-- include: ../02-user-manual/user-manual.md -->

## Appendix B. API Reference Export {.unnumbered}

Bound separately as `docs/03-api/api-reference.pdf` (25 pages), generated from `docs/03-api/openapi.yaml`, which is checked against the code; the live version is served at `/api/docs`.

## Appendix C. Test Cases {.unnumbered}

<!-- generated: test-cases -->

## Appendix D. UAT Instrument and Anonymized Results {.unnumbered}

The instrument is the offline form `docs/evaluation/uat-form.html`: consent check, role tasks (done without help / with help / not done), the 10 standard SUS items [5] and 16 ISO/IEC 25010 items [7] (3–4 per characteristic), and comments. It identifies respondents only by code (R1, R2, …), computes each SUS score (odd items minus 1, 5 minus even items, sum × 2.5) and each characteristic mean, and exports the answers as JSON. The anonymized answers of R1–R6 are in `docs/evaluation/uat-results-2026-12-01.json` and summarized, with each respondent's SUS score, ISO/IEC 25010 mean and task outcomes, in `docs/evaluation/uat-summary.md`.

## Appendix E. Consent Form Template {.unnumbered}

**Informed Consent for Participation in User Acceptance Testing: Anecnotes**

You are invited to try Anecnotes, a student attendance and anecdotal record system developed by Ethan H. Campomanes (BSIT 4Cx) for ITSD 85, and to answer two short questionnaires about it. It takes about 30 minutes.

- You will use a demo account that contains **only made-up (synthetic) student data**. Do not enter real student information.
- Your answers are recorded under a code (R1, R2, …). Your name is not stored with your answers and will not appear in any report.
- Participation is voluntary. You may stop at any time without giving a reason.
- Your answers are used only for this course project and are kept by the developer until the end of the semester, then deleted, in line with the Data Privacy Act of 2012 (RA 10173).
- Questions: contact the developer, Ethan H. Campomanes, at e.campomanes101848@gmail.com.

I have read the above and agree to take part.

Name: \_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_\_ Signature: \_\_\_\_\_\_\_\_\_\_\_\_\_\_ Date: \_\_\_\_\_\_\_\_\_\_\_\_

## Appendix F. Gantt Chart and Work Log {.unnumbered}

```mermaid
gantt
  dateFormat YYYY-MM-DD
  axisFormat %b %d
  section M1
  Proposal and approval          :done, 2026-11-16, 7d
  section M2
  Repository, CI, ERD, wireframes, OpenAPI :done, 2026-11-23, 5d
  section M3
  Auth, roles, anecdotes, AI proof of concept, deploy :done, 2026-11-28, 2d
  section M4
  SF1/SF2, roll call, flags, stats, accounts, audit, offline :done, 2026-11-30, 2d
  section M5
  AI evaluation, documentation, UAT :active, 2026-12-01, 7d
  section Release
  v1.0 release and defense       :2026-12-08, 4d
```

Dates are taken from the proposal (2026-11-16) and the Git history (first commit 2026-11-23). **Work log (commits per day):** Nov 23: 6 · Nov 28: 10 · Nov 29: 1 · Nov 30: 40 · Dec 1: 27 (state of 2026-12-01; each change was a pull request linked to an issue on the project board). The release and defense dates are planned.

## Appendix G. Repository, Release and Live URL {.unnumbered}

- Repository: https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes
- Project board: https://github.com/users/Ennius5/projects/1
- Release: **TODO** (v1.0 tag and release notes)
- Live URL: **TODO** (current Cloudflare tunnel address at submission time)

## Appendix H. Team Member's Profile {.unnumbered}

*Draft — add a photo and personal details if the course asks for them.*

**Ethan H. Campomanes.** Bachelor of Science in Information Technology, fourth year (BSIT 4Cx), College of Information Sciences and Computing, Central Mindanao University. Email: e.campomanes101848@gmail.com.

Role in the project: sole developer, responsible for all roles. These were requirements and design, the Laravel API and PostgreSQL database, the Flutter web and Android client, the AI integration and its evaluation, the Docker deployment and CI/CD pipeline, user acceptance testing, and the documentation.
