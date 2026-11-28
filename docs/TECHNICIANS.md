# Technicians

Home owners and tenants often need a plumber, an electrician or a painter. Technicians are people who do that work for a living. This page explains how the app lets a technician apply, get found, agree a price, do the work and get paid, and where each piece lives in the code.

**On this page**
[The story](#the-story) |
[For a technician](#for-a-technician) |
[For a home owner or tenant](#for-a-home-owner-or-tenant) |
[For staff](#for-staff) |
[Payment](#payment) |
[Where the code is](#where-the-code-is) |
[The services behind it](#the-services-behind-it)

## The story

1. A client applies from **Home** (*Work as a technician*). A verified ID is needed first, the same check as for tenants.
2. The application lists the kinds of work, a description, skills with a level, a base place and travel distance, rates and documents.
3. Staff review it. Administrators, operations and finance give the final approval. Support can review and ask for changes.
4. Approval turns the account into a **Technician** account. The person signs in again and sees the technician tabs.
5. The technician sets **Available** and, if they like, shares where they are right now. Customers see who is near, who is available and who is ready.
6. A customer asks a technician for a job. The technician sends a price. They talk it over by message or call, and agree it in the app.
7. The technician starts the work and marks it done. The customer pays from their wallet straight to the technician, then rates the work.

Only accounts with the Technician role appear in a technician search. A technician cannot hire; they use a client or home owner account for that.

## For a technician

Tab **Work** (`/work`), with three parts:

| Part | What is there |
| --- | --- |
| Dashboard | Earned this month and in total, open jobs, rating, the status switch, a share-my-location switch, counters that open the jobs they count, a six month earnings chart, what is up next and the latest reviews |
| Jobs | Jobs given to them, newest first, with filters: all, needs me, open, completed, closed. A job that needs an answer says what to do next |
| Profile | The public profile, fully editable: kinds of work, skills, details, rates and base place. Skills save the moment they are added |

**Skills.** Type a skill and press Enter. Several can go in at once with commas (`Tiling, Grouting`). For a level and years of experience, open *Set how good I am at it*, then add. Quick-add chips offer common skills. Each skill shows its level as four small bars.

**Status.** Available (ready for new jobs), Busy (working, can take a job later) or Offline (not taking jobs), plus an optional note such as *Back on Monday*. The live location switch shares a position for three hours and then stops by itself. Without it, customers use the base address.

## For a home owner or tenant

Tab **Repairs** (`/repairs`) for clients and home owners:

* **My repairs** lists the jobs they asked for, with a banner when something needs them: a price to answer, a finished job to pay, a job to rate.
* **Find a technician** lists technicians, ready and nearest first. Filters: kind of work, a search for a skill or name, available now, serves my area, 4 stars and up, and sort (nearest and ready, best rated, most jobs, most experience, newest). The finder asks for the device position once. If it is refused, it still works and says distances are unavailable.
* A technician's page shows rating and reviews, rates, skills, where they work and how soon they can start, with **Ask for a job**, **Message** and **Call**.

**From a maintenance request.** A tenant's *Maintenance* tab and a home owner's maintenance list have **Hire a technician**. The request carries its own title, details and place, so only the choice of person is left. Some home owners leave repairs to their tenants. This is how a tenant raises a request, picks a technician and pays.

**A job.** `/jobs/:id` shows the price, what happens next, price talks, the details and a timeline. The buttons come from the list of actions the server says the person may take right now (`QUOTE`, `COUNTER`, `ACCEPT_OFFER`, `DECLINE`, `CANCEL`, `START`, `DONE`, `PAY`, `RATE`), so the screen never repeats the rules.

**Bargaining.** Message and Call buttons (voice or video) open a private chat or call with the other person. The agreed price is then confirmed in the app, so both sides have it on record. Either side can send another price until one agrees.

## For staff

**Technicians** tab (`/technician-review`), for administrators, operations, finance and support:

* Counters for waiting, in review, action needed and approved, each opening a filtered list. Search by name, email or application number. Sort: newest, waiting longest, recently updated.
* An application page shows the applicant, work, skills, documents (pictures open large), history and internal notes.
* Decisions: *Start review*, *Ask for changes* (the message goes to the applicant), *Approve* and *Reject* (administrators, operations and finance only). Notes are for staff.

Administrators cannot make someone a technician from the user list. The role is given only by approving an application.

## Payment

The customer pays the technician from their wallet to the technician's wallet, after the technician marks the work done. The technician receives the full agreed amount. The wallet may add its own small transfer fee on top for the person paying. Nothing is charged when a price is agreed.

A payment cannot happen twice for one job. If the screen loses the answer, opening the job again settles it. Holding the money until the work is confirmed (escrow) is a possible later step and is not part of this.

## Where the code is

| What | Where |
| --- | --- |
| Models | `data/models/technician_models.dart` |
| Calls to the services | `data/repositories/technician_repository.dart` (two clients: the auth service and the property service) |
| Providers | `state/technician_providers.dart` |
| Role, capabilities, tabs | `roles/` (`Role.technician`, `workAsTechnician`, `hireTechnicians`, `applyAsTechnician`, `approveTechnicians`; tabs `work`, `repairs`, `technicianReview`) |
| Guarded paths | `router/guards.dart` (`/work`, `/repairs`, `/technicians`, `/technician-application`, `/technician-review`) |
| Technician dashboard | `features/overview/technician/technician_overview.dart` |
| Screens | `features/technician/` |

| Screen file | Holds |
| --- | --- |
| `technician_application_screen.dart` | Intro, the application form, and the status view after sending |
| `skills_editor.dart` | The skills editor used by the application and the profile |
| `availability_card.dart` | Status and live location |
| `work_hub_screen.dart` | The Work and Repairs hubs and the finder page |
| `technician_finder.dart`, `technician_profile_screen.dart` | Finding and viewing technicians |
| `request_job_sheet.dart` | The form that asks for a job, and `JobDraft` |
| `job_widgets.dart`, `job_detail_screen.dart` | Job lists and the job page with price talks, pay and rate |
| `my_technician_profile.dart` | The technician's own profile |
| `technician_review_screens.dart` | The staff queue and review page |

## The services behind it

* The **auth service** holds applications, approval, technician profiles, skills, availability, location and ratings. See its README and `docs/API.md`.
* The **property management service** holds jobs, price offers, the finder with readiness, payment through the wallet, and the dashboard figures. See its README.
* The **wallet service** moves the money.

A role change takes effect after the person signs in again.
