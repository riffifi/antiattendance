# Student services

The Android app renders student data in Flutter. Moodle uses an in-app web session to sign in and read the student's reports. An AA ID grant connects Pulse services through the session server. The two sessions can expire separately.

## Coverage by workflow

| Source | In the app | Remaining verification or integration |
| --- | --- | --- |
| [Pulse](https://pulse.mirea.ru/) | Attendance, lesson history, БРС, study plans and official retake dates | Compare a multi-part subject, deadlines and partial marks against the same semester on a student account. |
| Pulse | Timetable, comparisons, schedule subscriptions and changes, maps, passes | Verify subscription changes on a second device and test pass behavior at a physical reader. |
| Pulse | Inbox, notification preferences, foreign language selection, project zone reservations | Confirm that each change persists after reopening with the same account. |
| Pulse | Academic group, departments, staff contacts, available roster | Requires the two AcademicGroupService operations on the AA ID server. Check multiple memberships and an account without roster access. |
| Pulse | MFC application history and answers | Check availability on a permitted account. Form submission and attachment management are outstanding. |
| Pulse | QR sign-in approval | Student queues, voting, extra class enrollment, competency graph and name pronunciation preferences are outstanding. Role-specific staff services require their respective accounts. |
| [Online Education](https://online-edu.mirea.ru/) | Public catalog, personal course totals, rank if published, individual marks, feedback and Процент выполнения ТК | Compare rendered data to an authenticated gradebook. Grade overview includes only courses Moodle lists there. |
| Online Education | Semester assignments via Pulse, submission status, file names and grading feedback | Sections, page text, assignment instructions and quiz summaries need authenticated verification. Android can preview linked PDFs and common images up to 24 MB. Verify live files on a device. Forum lists, announcement threads and their attachments need a live check. Other file types, uploads, forum posting, messages and permitted quiz attempts remain outstanding. |
| [Личный кабинет](https://lk.mirea.ru/) | Student handbook from the public university resources directory | A signed-in menu and documented student operations are needed to verify private features. The handbook does not establish access to private LK services. |

## Release checks

- Confirm the selected student's identity and term after a profile change. Do not retain the previous student's roster or grades.
- Compare a recorded zero, an ungraded item and an unavailable course. Keep them distinct.
- For a server without a student operation, verify that the app keeps the AA ID session and offers a local Pulse sign-in.
- Check temporary service failures separately from expired authentication. Retry reads only. Verify state before repeating an interrupted change.
- Use synthetic fixtures in the repository. Keep private account pages, student identifiers and session data out of test artifacts.
