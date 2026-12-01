# Anecnotes User Manual

*Attendance and anecdotal records for junior and senior high school.* Version 0.2 (2026-12-01), covers the phone app's offline mode.

> **Screenshots.** Every task has a screenshot placeholder `[Screenshot N]`. The checklist in Appendix A lists them. Take them from the demo server with the demo accounts, which hold **sample data only**. Never capture real student names (RA 10173).

---

## 1. Introduction

Anecnotes replaces two paper tasks:

1. **Attendance.** An adviser takes roll call on a seat plan, and the school exports the DepEd **School Form 2 (SF2)** at the end of the month.
2. **Anecdotal records.** A teacher writes a short note about a student's behavior. The system suggests a **category and severity** (an AI classifier, labeled as machine-generated), raises **behavior flags** when a pattern repeats, and the guidance office reviews them.

The app runs in a web browser on a computer and as an Android app on a phone.

| Role | What they do in Anecnotes |
|---|---|
| **Teacher** | Write and edit their own anecdotes. |
| **Adviser** (a teacher assigned to a section) | Everything a teacher does, plus the seat plan, roll call, SF2 export and statistics for their own sections. |
| **Guidance** | Read all anecdotes, correct AI categories, resolve anecdotes, review behavior flags and AI summaries, view statistics. |
| **Admin** | Manage accounts, sections and students, import SF1 class lists, correct attendance after the 15-minute window, read the audit log, view statistics. |

The AI only gives guidance. It never decides anything about a student. Student names are removed before any text is sent to the AI service.

## 2. Getting started

### 2.1 Opening the app

- **Web:** open the address your school administrator gives you, for example `https://<school-address>/`. Supported browsers are current versions of Chrome, Edge and Firefox.
- **Android:** install the Anecnotes app (Android 10 or newer) that your administrator provides.

### 2.1a The connection bar and the server address (Android)

A thin bar at the bottom of every screen, including sign-in, shows **Online** or **Offline**, how many records are **waiting to sync**, and the server address. 

<figure class="shot"><img src="../screenshots/21-offline-bar.png" width="200" alt="Figure 21. Connection bar"><figcaption>Figure 21. Connection bar</figcaption></figure>



The server address can change (for example when the school's server restarts). When the app cannot connect:

1. Ask the administrator for the current address.
2. Tap the **pin icon** on the bar, type or paste the address (for example `abc.trycloudflare.com`), tap **Test**, then **Save**. You stay signed in.

### 2.1b Working offline (Android)

Sign in once with an internet connection. After that, the phone app opens without a connection too:

- It stays signed in, and asks for **your phone's own screen lock** (PIN, pattern or fingerprint) when you open it, and again after 5 minutes away.
- It works offline for up to **7 days** since it last reached the server (your school may set 1 to 30 days). After that it shows **Connect to continue**; nothing on the phone is deleted, and connecting once renews it.
- Switching to another account needs a connection.
- **Signing out** makes the app unusable offline until you sign in again online, and deletes records that have not synced; the app warns you first.

While offline:

- Sections, class lists and roll calls you opened while online are still shown.
- **New anecdotes** and **roll calls** are saved on the phone ("Saved on this phone. It will sync when you are online.").
- They are sent automatically when the connection returns, or when you tap **Sync now** on the bar.
- The 15-minute correction window still runs by the phone's clock.
- **Editing**, **correcting the category** and **resolving** an anecdote also work offline, for anecdotes you opened while online; they sync like new records. If someone changed the same anecdote in the meantime, the last change to reach the server wins (both are kept in the audit log).
- **Conflicts.** If something you changed offline was changed on the server in the meantime (for example by you on another device), the server keeps its newer version and the bar shows **"1 conflict"**. Tap it to see both versions side by side. Choose **Keep server version**, **Use phone version**, or for anecdote edits tick the fields you want from the phone and tap **Apply my picks**. A roll call can only be replaced while you may still edit it (15-minute window, or an admin). 

<figure class="shot"><img src="../screenshots/22-conflict.png" width="200" alt="Figure 22. Conflict screen"><figcaption>Figure 22. Conflict screen</figcaption></figure>


- **Old records.** If records stayed unsent for more than 3 days (for example a phone that was lost), nothing is sent until you tap **Review** on the bar and choose **Send them** or **Discard them**.
- SF2 export and admin tasks need a connection. SF1 import is only on the web app. Before an SF2 export, the app warns you if records on this phone have not synced yet.
- If the server refuses a synced record (for example, the correction window had closed), a ⚠ appears on the bar; tap it to see what was not saved.
- Signing out deletes everything stored on the phone. If records are still waiting, you are asked first.

### 2.2 Getting an account

Accounts are created by the **admin**; there is no self sign-up. The admin gives you your email and a **temporary password**. Change it after your first sign-in (section 2.4).

### 2.3 Signing in and out

1. Enter your **email** and **password**.
2. Tap **Sign in**. 

<figure class="shot"><img src="../screenshots/01-sign-in.png" width="200" alt="Figure 1. Sign-in screen"><figcaption>Figure 1. Sign-in screen</figcaption></figure>


3. To sign out, tap the **account icon** (top right), then **Sign out**.

A wrong email or password shows *"These credentials do not match our records."* After 5 wrong tries, sign-in pauses: *"Too many login attempts. Please try again in N seconds."* Wait that long, then try again. *"This account is disabled"* means the admin deactivated or locked it; contact the admin.

### 2.4 Changing your password

1. Tap the **account icon**, then **Change password**.
2. Enter your current password and the new one (at least 10 characters) twice.
3. Tap **Save**. Your other devices are signed out. 

<figure class="shot"><img src="../screenshots/02-change-password.png" width="200" alt="Figure 2. Change password dialog"><figcaption>Figure 2. Change password dialog</figcaption></figure>



### 2.5 Forgot your password?

Ask the admin to **reset** it (section 6.1). They will give you a new temporary password.

### 2.6 Finding your way around

The bottom bar has **Sections**, **Anecdotes** and, for guidance and admins, **Flags**. The **account icon** in the top bar holds your name and role, plus the tools your role allows. 

<figure class="shot"><img src="../screenshots/03-home.png" width="200" alt="Figure 3. Home screen with bottom bar"><figcaption>Figure 3. Home screen with bottom bar</figcaption></figure>



---

## 3. Teacher

### 3.1 Write an anecdote

1. Open **Anecdotes** and tap **+ Anecdote**.
2. Choose the **student**, the date and time, and optionally the location.
3. Describe **what happened**, factually: what you saw and heard, not your opinion. Add the **action taken**, if any.
4. Tap **Save**. 

<figure class="shot"><img src="../screenshots/04-anecdote-form.png" width="200" alt="Figure 4. Anecdote form"><figcaption>Figure 4. Anecdote form</figcaption></figure>



After a few seconds the anecdote shows an **AI category and severity**, marked as machine-generated. 

<figure class="shot"><img src="../screenshots/05-anecdote-ai.png" width="200" alt="Figure 5. Anecdote with AI result"><figcaption>Figure 5. Anecdote with AI result</figcaption></figure>



### 3.2 Find, edit or delete your anecdotes

1. In **Anecdotes**, type in **Search student or text**, or filter by status (open or resolved). 

<figure class="shot"><img src="../screenshots/06-anecdote-list.png" width="200" alt="Figure 6. Anecdote list with filters"><figcaption>Figure 6. Anecdote list with filters</figcaption></figure>


2. Tap an anecdote to open it.
3. Tap **Edit** to change it, or **Delete** to remove it. You can change only the anecdotes you wrote.

---

## 4. Adviser

Advisers do everything in chapter 3, plus the tasks below for **their own sections**.

### 4.1 Seat plan

1. Open **Sections** and tap your section.
2. Switch to **Seat plan** and drag each student to their seat.
3. Tap **Save**. "Seat plan saved." appears. 

<figure class="shot"><img src="../screenshots/07-seat-plan.png" width="200" alt="Figure 7. Seat plan"><figcaption>Figure 7. Seat plan</figcaption></figure>



### 4.2 Take attendance (roll call)

1. In your section, tap **Take attendance**.
2. Every student starts as present. Tap a student's seat to cycle the mark: present, absent, late, excused.
3. Tap **Save**. 

<figure class="shot"><img src="../screenshots/08-roll-call.png" width="200" alt="Figure 8. Roll call on the seat plan"><figcaption>Figure 8. Roll call on the seat plan</figcaption></figure>



**15-minute correction window.** You can correct a roll call for **15 minutes** after you first save it. After that, only the admin can change it, and the admin must give a reason. A **⚠ clock** warning means the phone's clock was more than 10 minutes off when you saved; the admin reviews these. `[Screenshot 9: roll call with ⚠ clock warning]` *(screenshot not yet taken)*

### 4.3 Export SF2

1. In your section, tap **Export SF2**.
2. Choose the **month**. The SF2 Excel file downloads. 

<figure class="shot"><img src="../screenshots/10-sf2-month.png" width="200" alt="Figure 10. SF2 month picker"><figcaption>Figure 10. SF2 month picker</figcaption></figure>



### 4.4 Statistics

Tap the **account icon**, then **Statistics**. Choose **All sections** or one section under **Show**, and how to draw it: **Pie** (the default), **Bar**, **Line** (trends per month) or **Table** (exact numbers). Three charts are shown: anecdote categories (last 30 days, or per month in the line view), attendance (all marks by status; rate per section in the bar view; rate per month in the line view), and behavior flags (open versus resolved; raised per month in the line view). Tap a slice, bar or point to see its value; each category keeps the same color in every view. 

<figure class="shot"><img src="../screenshots/11-statistics-pie.png" width="200" alt="Figure 11. Statistics"><figcaption>Figure 11. Statistics</figcaption></figure>



---

## 5. Guidance

### 5.1 Review anecdotes

1. Open **Anecdotes**. You can see the anecdotes of all teachers.
2. Open one to read the full text and the AI result.
3. If the AI is wrong, tap **Change category**, choose the correct category and severity, and give a **reason**. Your correction always overrides the AI. 

<figure class="shot"><img src="../screenshots/12-correct-category.png" width="200" alt="Figure 12. Correct the category"><figcaption>Figure 12. Correct the category</figcaption></figure>


4. When the matter is handled, tap **Resolve** and write a resolution note. 

<figure class="shot"><img src="../screenshots/13-resolve.png" width="200" alt="Figure 13. Resolve anecdote"><figcaption>Figure 13. Resolve anecdote</figcaption></figure>



### 5.2 Behavior flags

The system raises a flag when a student has **3 or more anecdotes in one category within 30 days**, **any high-severity anecdote**, or is **absent 3 school days in a row** (only days with a roll call count; weekends and holidays are skipped; excused, late or present breaks the streak). Absence flags show the dates instead of anecdotes and have no AI summary. The adviser also sees "Absent N school days in a row" on the student's attendance card.

1. Open **Flags**. The tabs are **To review**, **Confirmed** and **Dismissed**. 

<figure class="shot"><img src="../screenshots/14-flag-list.png" width="200" alt="Figure 14. Flag list"><figcaption>Figure 14. Flag list</figcaption></figure>


2. Open a flag to see the anecdotes behind it.
3. Read the **AI summary**. It is marked machine-generated, and each sentence links to the anecdotes it is based on. Use it as guidance only. 

<figure class="shot"><img src="../screenshots/15-flag-detail.png" width="200" alt="Figure 15. Flag with AI summary"><figcaption>Figure 15. Flag with AI summary</figcaption></figure>


4. Tap **Confirm** if it needs follow-up, or **Dismiss** if it does not, and add a note.

### 5.3 Statistics

As in section 4.4, but for all sections.

---

## 6. Admin

### 6.1 Manage accounts

1. Tap the **account icon**, then **Manage accounts**. 

<figure class="shot"><img src="../screenshots/16-accounts.png" width="200" alt="Figure 16. Account list"><figcaption>Figure 16. Account list</figcaption></figure>


2. **Create:** tap **New account**. Enter the name, email, role and a temporary password (at least 10 characters), then tap **Create**. Give the person the password privately. 

<figure class="shot"><img src="../screenshots/17-new-account.png" width="200" alt="Figure 17. New account dialog"><figcaption>Figure 17. New account dialog</figcaption></figure>


3. Open the **⋮** menu beside an account to:
   - **Lock for 24 hours** or **Unlock**
   - **Deactivate** (for staff who left) or **Reactivate**
   - **Reset password**

   Locking, deactivating and resetting sign the user out of every device at once. You cannot lock or deactivate your own account.

### 6.2 Sections and students

1. Open **Sections**. Tap **+** to add a section, or open a section and choose **Edit section / adviser** to change its name or adviser. 

<figure class="shot"><img src="../screenshots/18-section-form.png" width="200" alt="Figure 18. Section form"><figcaption>Figure 18. Section form</figcaption></figure>


2. In a section, tap **Add student** to enrol a student by hand, or open a student to edit or transfer them.

### 6.3 Import an SF1 class list

1. Tap the **account icon**, then **Import SF1 class list**.
2. Choose the SF1 Excel file and the section.
3. Check the **preview** (new, matched and problem rows), then tap **Confirm**. `[Screenshot 19: SF1 import preview]` *(screenshot not yet taken)*

### 6.4 Correct attendance after the window

Open the roll call, change the marks, tap **Save change**, and enter the **reason for the change**. Both the old and the new marks are written to the audit log.

### 6.5 Audit log

Tap the **account icon**, then **Audit log**. Filter by action or date. Tap an entry to see its old and new values. The log cannot be edited. 

<figure class="shot"><img src="../screenshots/20-audit-log.png" width="200" alt="Figure 20. Audit log"><figcaption>Figure 20. Audit log</figcaption></figure>



---

## 7. Troubleshooting and FAQ

| Problem | What to do |
|---|---|
| "These credentials do not match our records." | Check your email and Caps Lock. |
| "Too many login attempts…" | Wait the number of seconds shown, then try again. |
| "This account is disabled." | The admin deactivated or locked the account. Contact the admin. |
| Signed out suddenly | Your password was changed or reset, or the admin locked or deactivated your account. Sign in again or contact the admin. |
| The anecdote shows no AI category | The AI service may be busy or you may be offline. The anecdote is saved, and the analysis is retried automatically up to 5 times over about two hours (or after you sync). Guidance can set the category by hand. |
| "The correction window has closed" | More than 15 minutes have passed since the roll call was first saved. Ask the admin to correct it. |
| ⚠ clock on a roll call | Set the phone's date and time to automatic. |
| "Offline" on the bar but the internet works | The server address changed. Tap the pin icon on the bar and enter the new address (section 2.1a). |
| SF2 does not download | Allow downloads or pop-ups for the site, then try again. |
| A student is missing from a section | Ask the admin to import the SF1 or add the student. |

**Is my data sent to the AI?** Only the anecdote text, with names removed. No names, IDs or contact details are sent.

**Can I delete an anecdote someone else wrote?** No. Only the author can edit or delete their own anecdotes.

## 8. Contact and support

For accounts, passwords and data corrections, contact your school's **Anecnotes administrator**. For technical issues, contact the system developer: Ethan H. Campomanes, BSIT 4Cx, College of Information Sciences and Computing, Central Mindanao University (e.campomanes101848@gmail.com).

---

## Appendix A. Screenshot checklist

Screenshots were taken on 2026-12-01 on an Android phone (Huawei, Android 10) with the demo accounts and sample data only, using `deploy\screenshots.ps1`, and are stored in `docs/screenshots/`. Not yet taken: 9 (clock warning) and 19 (SF1 import preview, web only); re-run the script to add them.

1 sign-in · 2 change password · 3 home · 4 anecdote form · 5 AI result · 6 anecdote list · 7 seat plan · 8 roll call · 9 clock ⚠ · 10 SF2 month · 11 statistics · 12 correct category · 13 resolve · 14 flag list · 15 flag + AI summary · 16 accounts · 17 new account · 18 section form · 19 SF1 preview · 20 audit log
