<div align="center">

<img src="docs/assets/banner.svg" alt="Premisave. Real estate platform. One Flutter app for every role." width="100%"/>

<br/>

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-%E2%89%A5%203.3-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![Riverpod](https://img.shields.io/badge/Riverpod-2-0E3B2F?style=for-the-badge&logo=flutter&logoColor=E3A72F)](https://riverpod.dev)
[![go_router](https://img.shields.io/badge/go__router-14-14493B?style=for-the-badge&logo=flutter&logoColor=white)](https://pub.dev/packages/go_router)
[![Dio](https://img.shields.io/badge/Dio-5-E3A72F?style=for-the-badge&logoColor=0E3B2F)](https://pub.dev/packages/dio)

[![Android](https://img.shields.io/badge/Android-3DDC84?style=flat-square&logo=android&logoColor=white)](docs/SETUP.md#android)
[![iOS](https://img.shields.io/badge/iOS-000000?style=flat-square&logo=apple&logoColor=white)](docs/SETUP.md#ios)
[![Web](https://img.shields.io/badge/Web-4285F4?style=flat-square&logo=googlechrome&logoColor=white)](docs/SETUP.md#web)
[![Linux](https://img.shields.io/badge/Linux-FCC624?style=flat-square&logo=linux&logoColor=black)](docs/SETUP.md#linux-windows-and-macos)
[![Windows](https://img.shields.io/badge/Windows-0078D6?style=flat-square&logo=windows&logoColor=white)](docs/SETUP.md#linux-windows-and-macos)
[![macOS](https://img.shields.io/badge/macOS-000000?style=flat-square&logo=apple&logoColor=white)](docs/SETUP.md#linux-windows-and-macos)
[![Google Maps](https://img.shields.io/badge/Google%20Maps-34A853?style=flat-square&logo=googlemaps&logoColor=white)](docs/MAPS_AND_PLACES.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-E3A72F?style=flat-square)](LICENSE)

[![Last commit](https://img.shields.io/github/last-commit/peacemakerbill/premisave_flutter_frontend?style=flat-square&color=14493B)](https://github.com/peacemakerbill/premisave_flutter_frontend/commits/main)
[![Stars](https://img.shields.io/github/stars/peacemakerbill/premisave_flutter_frontend?style=flat-square&color=14493B)](https://github.com/peacemakerbill/premisave_flutter_frontend/stargazers)
[![Issues](https://img.shields.io/github/issues/peacemakerbill/premisave_flutter_frontend?style=flat-square&color=14493B)](https://github.com/peacemakerbill/premisave_flutter_frontend/issues)
[![Backend](https://img.shields.io/badge/backend-premisave__auth__service-0E3B2F?style=flat-square&logo=springboot&logoColor=E3A72F)](https://github.com/peacemakerbill/premisave_auth_service)

**[Quick start](#quick-start)** &nbsp;|&nbsp; **[How it works](#how-it-works)** &nbsp;|&nbsp; **[Roles](#roles-and-access)** &nbsp;|&nbsp; **[Platforms](#platforms)** &nbsp;|&nbsp; **[Themes](#themes-and-textures)** &nbsp;|&nbsp; **[Docs](#documentation)**

</div>

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## What is this?

Premisave is a real estate platform. This repository is its **Flutter app**: one codebase for Android, iOS, the web, Linux, Windows and macOS. It talks to seven Spring Boot services: the [auth-service](https://github.com/peacemakerbill/premisave_auth_service), which owns accounts, sessions, profiles, security and the home owner application, the [messenger](https://github.com/peacemakerbill/premisave-messenger-service), the [listing service](https://github.com/peacemakerbill/premisave-listing-service), the [wallet service](https://github.com/peacemakerbill/premisave-wallet-service), the [property management service](https://github.com/peacemakerbill/premisave-property-management-service), the [C2B Hakikisha service](https://github.com/peacemakerbill/premisave-c2b-hakikisha-service-m-pesa) and the [developer service](https://github.com/peacemakerbill/premisave-developer-service).

Everyone signs in to the **same app**. What they see after that depends on their role. A client explores properties and applies to become a home owner. Staff review those applications. An administrator approves them and manages users. Adding a new kind of account does not mean touching screens: you describe it once in [`lib/src/roles/role_registry.dart`](lib/src/roles/role_registry.dart) and the navigation, the route guards and the home screen follow.

| | |
| --- | --- |
| **One app, seven roles** | Client, home owner, technician, operations, finance, support and administrator, each with its own tabs and dashboard. |
| **Sign in your way** | Email and password, Google, Facebook and GitHub, with email verification, password reset and admin invitations. |
| **Security you can see** | Sessions, devices, sign-in history and security events are all on screen, and a person can end any session. |
| **Real maps** | Google Maps on Android, iOS and the web, OpenStreetMap everywhere else, one `PlaceMapView` in front of both. |
| **14 themes, 11 textures** | Light, dark, high contrast, nine fonts and three corner styles, saved per device. |
| **Small to learn** | 242 Dart files, about 42 thousand lines, one rule per layer. See [how it works](#how-it-works). |

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Contents

- [Quick start](#quick-start)
- [Run the whole system with Docker](#run-the-whole-system-with-docker)
- [What is connected](#what-is-connected)
- [How it works](#how-it-works)
- [Roles and access](#roles-and-access)
- [Platforms](#platforms)
- [Themes and textures](#themes-and-textures)
- [Project layout](#project-layout)
- [Configuration](#configuration)
- [Everyday commands](#everyday-commands)
- [Documentation](#documentation)
- [Known gaps](#known-gaps)
- [Built with](#built-with)
- [Code at a glance](#code-at-a-glance)
- [Contributing](#contributing)
- [License and author](#license-and-author)

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Quick start

<img src="docs/assets/setup.svg" alt="Six steps: install the tools, run the backend, clone the app, configure it, run it, sign in." width="100%"/>

You need the backend running first, because the app has nothing to sign in to without it. The full walk through, with every prerequisite and the things that usually go wrong, is in **[docs/SETUP.md](docs/SETUP.md)**. The short version:

**1. Install the tools.** [Flutter](https://docs.flutter.dev/get-started/install) (Dart 3.3 or newer comes with it), plus Java 21, Docker and git for the backend. Run `flutter doctor` and fix whatever it complains about for the platform you want.

**2. Run the backend.**

```bash
git clone https://github.com/peacemakerbill/premisave_auth_service.git
cd premisave_auth_service
docker run -d --name auth-mongo -p 27017:27017 mongo:8
docker run -d --name auth-redis -p 6379:6379 redis:7
cp .env.example .env        # then fill it in, see the backend README
sh ./mvnw spring-boot:run
```

Or run it from its Docker setup, with its own MongoDB and Redis, no Java needed:

```bash
cd premisave_auth_service
docker compose up --build
```

When it is up, `http://localhost:8080/health` answers with a status banner. The **Messages** tab also needs the [messenger service](https://github.com/peacemakerbill/premisave-messenger-service) on port 8081 (`docker compose up --build` there, after the auth-service is up), and calls need a LiveKit server. [docs/MESSENGER.md](docs/MESSENGER.md) has the steps.

**3. Get the app.**

```bash
git clone https://github.com/peacemakerbill/premisave_flutter_frontend.git
cd premisave_flutter_frontend
flutter pub get
```

**4. Pick an environment file.** The ones in [`config/env/`](config/env) hold only public values. Copy one to a name ending in `.local.json` (git ignores those) and change what you need, most often `BASE_URL`:

```bash
cp config/env/development.json config/env/dev.local.json
```

**5. Run it.**

```bash
flutter run -d chrome --web-port=3000 --dart-define-from-file=config/env/dev.local.json
```

Keep the web port at 3000: the GitHub sign in callback in development points at `http://localhost:3000/auth.html`.

**Or let the launcher ask.** It lists every device Flutter can see (a browser, this computer's desktop, a plugged in phone, an emulator or simulator), then asks which settings file and which mode, and runs the app.

```bash
./run.sh           # Linux, macOS, WSL and Git Bash
run.bat            # Windows, double click it or type it in a terminal
```

Skip the questions with flags, for example `./run.sh --platform linux --env development.local --mode debug`. `./run.sh --help` lists them all.

**6. Sign in.** Create an account on the welcome screen, open the activation link from the email, and you are in. To see the staff and administrator screens, sign in with one of the administrator accounts the backend creates from its `.env`.

> **Real phone or emulator?** The Android emulator reaches your computer at `10.0.2.2`, which the app already uses by default. A real phone needs your computer's address on the network, for example `--dart-define=BASE_URL=http://192.168.1.20:8080`.

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Run the whole system with Docker

<img src="docs/assets/whole-stack.svg" alt="Start the auth-service, then the messenger, then LiveKit if you want calls, then the Flutter app" width="100%"/>

The two backends ship with a Docker setup, so a full development system is a few commands and needs no Java, MongoDB or Redis. Put the three repositories side by side, then start them in this order:

```bash
(cd premisave_auth_service && docker compose up --build -d)                                 # 1. sign in, on :8080
(cd premisave-messenger-service && docker compose up --build -d)                            # 2. messages, on :8081
(cd premisave-messenger-service/deploy/livekit && docker compose --env-file ../../.env up -d)   # 3. only for calls
(cd premisave_flutter_frontend && ./run.sh)                                                 # 4. the app
```

The first time you want calls, make the key, the secret and the recordings folder, and have a Redis on port 6379, before step 3. Each step is in [Set up and run LiveKit](https://github.com/peacemakerbill/premisave-messenger-service#set-up-and-run-livekit) in the messenger README. Starting LiveKit does not change anything else: chat works with or without it.

Check the backends with `curl http://localhost:8080/health` and `curl http://localhost:8081/health`. Stop them with `docker compose down` in each folder. The data stays in Docker volumes, and `docker compose down -v` wipes it.

| Where the backends run | What to tell the app |
| --- | --- |
| On this computer, Docker as above | Nothing. The defaults are `http://localhost:8080` and `http://localhost:8081` (`10.0.2.2` on the Android emulator) |
| A staging or production server | Set `BASE_URL` and `MESSENGER_URL` in a settings file under `config/env/`, or pass them with `--dart-define`. See [config/env/README.md](config/env/README.md) |

Staging and production need an env file and a version tag. Each backend explains them, with pictures, in its own README: [auth-service](https://github.com/peacemakerbill/premisave_auth_service#run-it-with-docker-and-deploy-it) and [messenger service](https://github.com/peacemakerbill/premisave-messenger-service#run-it-with-docker-and-deploy-it).

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## What is connected

Everything in this table talks to a real service. [docs/SERVICES.md](docs/SERVICES.md) lists every call, screen by screen.

<img src="docs/assets/services.svg" alt="The Flutter app on the left and the seven Premisave services on the right with their ports and the setting that holds each address." width="100%"/>

| Area | State | What you get |
| --- | :---: | --- |
| Sign in and sign up | live | Email and password, email verification, resend activation, forgot and reset password, admin invitation links |
| Social sign in | live | Google, Facebook and GitHub, with the right flow for each platform ([details](docs/SIGN_IN_PROVIDERS.md)) |
| Sessions | live | Rotating refresh tokens, remembered device, expiry handling that returns you to sign in |
| Profile | live | Details, photo upload, a **cover picture** (the wide banner at the top of the profile, changed or removed from the profile screen, shown on the public profile too), **identity verification** (a photo of a national ID, driving licence, passport or residence permit, taken with the camera or chosen from the gallery, checked on the spot; a profile is complete only after it passes), change password, location with a map picker, who viewed you |
| Security centre | live | Active sessions, known devices, sign-in history, security events, "this was not me" reports |
| People | live | A directory of portrait cards in the style of a social app, with Follow, Like and Message buttons on each card and a filter by role. Public profiles open with the person's cover banner, then their reviews |
| Home owner application | live | Guided form, document upload, status, withdraw and reapply |
| Staff review | live | Queue and decisions on submitted applications |
| Technicians | live | A **Technician** role. Clients apply (kinds of work, a skills description, skills added by typing and pressing Enter or one by one with a level, base place and travel distance, rates, documents) and administrators, operations and finance approve. Technicians get **Work** (`/work`): a dashboard with earnings, open jobs and ratings, availability and live location, jobs, and their profile. Home owners and tenants get **Repairs** (`/repairs`) and **Hire a technician** on maintenance requests: find technicians who are near, available and ready, ask for a job, bargain by message or call, then pay the technician directly after the work and rate it. See [docs/TECHNICIANS.md](docs/TECHNICIANS.md) |
| Administration | live | User list and details, role changes, an overview built from live data (people, applications, security, recent activity and where files are stored), platform wide security summary and audit trail (search by name, username, email, address or any other word, filters, who and what, device, address and place, full event details, and summary figures that open the events they count), final approval of applications |
| Places | live | Address search and "what is here", through the auth-service when it has a Google key, free Photon search otherwise |
| Maps | live | A **Maps** menu (`/maps`) for every role. Search any address, landmark or Premisave home, see homes as price pins that follow the part of the map in view (filter by kind), press and hold to drop a pin, and tap a pin for the place card with **Directions**. Directions show Drive, Walk and Cycle times side by side, up to three routes to choose from, the turns in a list and an **Open in Google Maps** link for public transport. **Start** begins live turn by turn navigation: the next turn and its distance, the one after it, time left and arrival time, the map turning with you, and a new route found when you leave the road. **Get directions** is also on every listing, and on properties, units and tenancies that have a pinned spot. Google Maps where a key is set, OpenStreetMap elsewhere, with the same pins and route lines on both. See [docs/MAPS_AND_PLACES.md](docs/MAPS_AND_PLACES.md) |
| Messages | live | Chats, groups, replies, reactions, files, shared and live locations, typing and online status, statuses, group invite links and QR codes, voice and video calls (one to one, group, call links, screen share) that a host can record, through the messenger service. See [docs/MESSENGER.md](docs/MESSENGER.md) |
| Explore, bookings, saved | live | Search with filters, listing detail with availability, booking with a cancellation quote, saved interest, short stays, currency rates. Menu: **Bookings** (`/bookings`) |
| Wallet | live | Its own **Wallet** menu: overview, money (deposit by M-Pesa, card, PayPal, Flutterwave and crypto; send; withdraw to M-Pesa, Pochi, PayPal, bank, Flutterwave and crypto), full history (every deposit, withdrawal, transfer, payment and refund in one list), statement, linked cards and accounts, payment requests, merchant, settings (a default currency of your own, USD until you change it, and payout details shown with the saved values filled in and partly hidden). Payment forms use the default currency and do not ask for one |
| Property management | live | Owners get **Property management** (`/property`): an overview whose numbers and property cards open what they count, with tabs for properties, leases, tenants and maintenance and a menu for work orders, inspections, notices, reports, blacklist and the owner profile. A property opens on its own page with every detail editable (address search fills the city, state, postal code and map position), its pictures, its units and its occupants. Leases, tenants, occupants and the blacklist are portrait cards with the person's photo, a Profile button and a Message button. Properties and units are shown as picture cards, each with a camera button that picks a new cover straight from the card. Both take pictures: add several at once, tap one to see it large and swipe through them, choose the cover and remove one. Tenants, units, properties and technicians are chosen by searching, never by typing an id, and a tenant is added by searching profiles: the details come from the person's verified profile, with no form. Tenants get **My tenancy** (`/tenancy`): rent, leases, bills, maintenance, notices, history, profile |
| Listings | live | Owners get **Listings** (`/listings`): every listing and promotion is a picture card, and a listing's card has a camera button that picks a new cover. Create (with address search), edit, photos, calendar, promote with a chosen photo and headline, extend, archive, restore, delete, plus received bookings (tap one for its details), leads and promotions, where new promotions are created. A new listing is approved at once and a promotion is what makes it visible to clients. Administrators get **Moderation** (`/moderation`): a switch to turn review of new listings on or off, then review, approve, reject, archive, restore, delete, bookings that need review |
| Developer portal | live | A **Developers** tab on the sign in page and a link on the first page open `/developers`: sign up and sign in (social too, with connect and disconnect in Profile), apps (sandbox apps need no business), API keys, businesses and applications, transfers, profile, admin. Its own token |
| M-Pesa name lookup | live | Staff check which name belongs to a number. The screen connects by itself, because the C2B service reads its credentials from its own `application.yml` |
| Finance | live | **Finance** (`/finance`) for administrators, finance and operations: wallets (credit, debit, freeze), every transaction, deposit, withdrawal, payment, transfer and ledger line, reconciliation with a Resolve tab for pending and failed items, filters that search users by name instead of asking for an id, M-Pesa operations, gateway balances, exchange rates, reports |
| Payment methods | live | **Payment methods** under **Settings** for administrators (`/admin/gateways`) and as a tab in **Finance** for finance staff: a switch for each payment gateway (M-Pesa, PayPal, Stripe cards, Flutterwave and NOWPayments), separately for deposits and for withdrawals. A gateway that is switched off shows to customers as **Unavailable** with the reason, when it is expected back and which methods to use instead, and a banner on the wallet says so. When switching off, staff choose a reason, write a note (templates help), set a time to switch back on by itself, and decide who gets an email: nobody, people who used that gateway lately, or everyone, plus an email when it is back and an alert to staff. A history lists every change. Money already paid is never stranded: confirmations and webhooks always go through |
| Role dashboards | live | Every role's overview is built from live data. Client: stays, saved places, spend and featured listings. Home owner: rent, occupancy, maintenance, leases and listings. Operations: live listings and the day's payments. Finance: revenue, held money, latest deposits and bookings that need review. Support: the application queue. Each part loads on its own, so one service being down does not hide the rest |

### Calls and recording

<img src="docs/assets/calls.svg" alt="The app asks the messenger service for a call and a token, joins LiveKit directly, starts recording through the messenger and reads the call settings." width="100%"/>

A call starts from the phone or video button in a chat. The messenger service decides who is in it and signs the token, and the audio and video go straight to a LiveKit server. A host or co-host can record the call while an administrator has recording switched on. The video is saved on the server's disk or on a network share, and everyone who was in the call can watch it afterwards from **Calls**.

**Call settings** are in **Messages, Settings, Calls**. Everyone sees whether recording is on. An administrator opens the entry to switch it on or off and to see where the videos are stored, how much space is free and any problem with the storage. Administrators also reach it from the **Settings** tab.

**Storage** is in **Messages, Settings, Storage**, and, for administrators, in the **Settings** tab (route `/admin/storage`). Administrators choose where home owner documents (auth-service), chat files and call recordings (messenger) are saved. Each shows the folder in use, whether it works and the free space, and can be tried, saved or reset to the server's `.env` values. Folders must be inside the roots the server allows (`STORAGE_ALLOWED_ROOTS`), and files saved earlier keep opening. See the storage sections of the auth-service and messenger READMEs.

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## How it works

<img src="docs/assets/architecture.svg" alt="A request moves from the screens through state, repositories and the API client to the auth-service, and the answer comes back the same way." width="100%"/>

The app has four layers and each one has a single job.

| Layer | Folder | Job | May call |
| --- | --- | --- | --- |
| Screens | `lib/src/features` | Draw things and react to taps | State |
| State | `lib/src/state` | Hold what a screen needs, as Riverpod providers | Repositories |
| Repositories | `lib/src/data` | Turn endpoints into typed Dart objects | `ApiClient` |
| ApiClient | `lib/src/core/network` | Dio, tokens, refresh, readable errors | The network |

A screen never touches Dio. If you are adding something, follow the arrows left to right and you will end up in the right folder. The full explanation, with the reasons behind each choice and a worked example of adding a feature, is in **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**.

### Staying signed in

<img src="docs/assets/auth-flow.svg" alt="ApiClient refreshes the access token before it expires, then sends the original request again." width="100%"/>

The backend rotates refresh tokens: each one works once and the answer carries the next. Two screens loading at the same moment could both try to spend the same token, so `ApiClient` lets **only one refresh run at a time** and makes the others wait for its result. That detail is the difference between an app that stays signed in and one that signs people out at random.

### Which screen opens first

The router decides, using the session and the person's role:

```mermaid
flowchart TD
    A([App starts]) --> B{Session restored?}
    B -- not yet --> S[Splash screen]
    B -- yes --> C{Signed in?}
    C -- no --> D{Public page or<br/>a sign in page?}
    D -- yes --> E[Show the page]
    D -- no --> W[Welcome screen]
    C -- yes --> F{Sign in page<br/>or the root?}
    F -- yes --> H[Home]
    F -- no --> G{Role has the<br/>capability?}
    G -- yes --> E
    G -- no --> H
    classDef ok fill:#14493B,stroke:#E3A72F,color:#F6F1E7;
    classDef go fill:#0E3B2F,stroke:#7DC9AC,color:#F6F1E7;
    class E ok;
    class S,W,H go;
```

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Roles and access

<img src="docs/assets/roles.svg" alt="A grid of the roles against the capabilities, with the tabs each role gets." width="100%"/>

Screens and routes never ask "is this an administrator?". They ask for a **capability**, such as `manageUsers`, and `role_registry.dart` says which roles have it. That is why a new role is one entry in one file, and why forgetting to describe a new role is a compile error: the `switch` over `Role` has no default.

```dart
// lib/src/router/guards.dart, the whole access table for guarded pages
const List<(String, Capability)> _guarded = <(String, Capability)>[
  ('/admin/audit', Capability.viewAuditTrail),
  ('/admin', Capability.manageUsers),
  ('/staff', Capability.reviewApplications),
  ('/explore', Capability.exploreProperties),
  ('/home/lookup', Capability.lookupAccounts),
  ('/home/properties', Capability.manageProperties),
  ('/home/listings', Capability.manageProperties),
  ('/home/tenancy', Capability.useClientWorkspace),
];
```

The grid above is generated from the real registry, so it cannot drift from the code. Adding a role is walked through in **[docs/ROLES_AND_ACCESS.md](docs/ROLES_AND_ACCESS.md)**.

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Platforms

<img src="docs/assets/platforms.svg" alt="What works on Android, iOS, web, Linux, Windows and macOS: the map, address search and each sign in method." width="100%"/>

The app builds for all six targets. A few things differ because the platforms do:

- **Maps.** Google offers a map component for Android, iOS and the web only. On Linux, Windows and macOS the app uses OpenStreetMap, and Google's place data is not mixed in there, because Google's terms keep it off other companies' maps. See **[docs/MAPS_AND_PLACES.md](docs/MAPS_AND_PLACES.md)**.
- **Sign in.** Linux and Windows cannot run Google's or Facebook's own sign in, so they open the browser, catch an authorization code on a local port and hand it to the backend. See **[docs/SIGN_IN_PROVIDERS.md](docs/SIGN_IN_PROVIDERS.md)**.
- **Linux package.** `linux/flatpak/` builds a Flatpak that carries the libraries the app needs, so people install the app and nothing else. See `linux/flatpak/README.md`.
- **Native setup.** Cells marked with a star need the platform's own app registration and native files, which this repository does not include yet. The code is in place.

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Themes and textures

<img src="docs/assets/themes.svg" alt="The fourteen colour themes, each drawn with its real colours." width="100%"/>

Every colour on screen comes from the active `AppPalette` through `context.pal`, so a new theme is one entry in [`palette.dart`](lib/src/core/theme/palette.dart) and it appears in the picker on its own. By default the app follows the device: Premisave in light mode, Premisave Night in dark mode. Press **T** anywhere on desktop or web to step through the themes, **Shift+T** to go back.

Each theme can draw one of eleven textures behind every screen. They glide slowly, and stop when the device asks to reduce motion:

<img src="docs/assets/patterns.svg" alt="The eleven background textures." width="100%"/>

Fonts (nine choices) and corner styles (sharp, standard, soft) are separate settings, so the same palette can look quite different. All of it is explained in **[docs/THEMING.md](docs/THEMING.md)**.

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Project layout

```text
premisave_flutter_frontend/
|-- lib/
|   |-- main.dart                  starts the app, restores look and session first
|   `-- src/
|       |-- core/                  things every feature uses
|       |   |-- branding/          logo and social provider marks, drawn in code
|       |   |-- config/            AppConfig, the one place that reads --dart-define
|       |   |-- network/           ApiClient (Dio) and ApiException
|       |   |-- storage/           TokenStore on flutter_secure_storage
|       |   |-- theme/             palettes, textures, fonts, corners
|       |   |-- utils/             formatters and validators
|       |   `-- widgets/           buttons, fields, scaffolds, empty states
|       |-- data/
|       |   |-- models/            typed objects parsed from JSON
|       |   |-- repositories/      one class per backend area
|       |   `-- social_auth_service.dart
|       |-- state/                 Riverpod providers and the session controller
|       |-- router/                go_router, role guards, page transitions
|       |-- roles/                 Role, Capability and the registry
|       `-- features/              one folder per part of the product
|-- config/env/                    development, staging and production settings
|-- assets/                        brand images and the font families
|-- docs/                          the guides, and the pictures used in them
|-- tool/readme_assets.py          redraws the pictures in docs/assets (deploy_pictures.py draws the Docker one)
|-- android/ ios/ web/ linux/ windows/ macos/
`-- run.sh, run.bat, run.ps1       pick a platform or device, then run the app
```

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Configuration

The app reads its settings at build time with `--dart-define`, and `AppConfig` is the only file that does. You rarely pass them one by one: a JSON file per environment holds them and you hand Flutter the file.

| Key | Needed for | Default |
| --- | --- | --- |
| `BASE_URL` | Where the auth-service lives | `http://localhost:8080`, or `http://10.0.2.2:8080` on the Android emulator |
| `MESSENGER_URL` | Where the messenger service lives | `http://localhost:8081`, or `http://10.0.2.2:8081` on the Android emulator |
| `LISTING_URL` | Where the listing service lives | `http://localhost:8082`, or `http://10.0.2.2:8082` on the Android emulator |
| `WALLET_URL` | Where the wallet service lives | `http://localhost:8084`, or `http://10.0.2.2:8084` on the Android emulator |
| `PROPERTY_URL` | Where the property management service lives | `http://localhost:8085`, or `http://10.0.2.2:8085` on the Android emulator |
| `C2B_URL` | Where the C2B Hakikisha service lives | `http://localhost:8090`, or `http://10.0.2.2:8090` on the Android emulator |
| `DEVELOPER_URL` | Where the developer service lives | `http://localhost:8091`, or `http://10.0.2.2:8091` on the Android emulator |
| `AI_URL` | Where the Premisave AI service lives | `http://localhost:8092`, or `http://10.0.2.2:8092` on the Android emulator |
| `GROUP_INVITE_BASE_URL` | The address shown in group invite links and QR codes | `https://premisave.com/join` |
| `GOOGLE_SERVER_CLIENT_ID`, `GOOGLE_CLIENT_ID` | Google sign in | The project's own web client |
| `GITHUB_CLIENT_ID`, `GITHUB_REDIRECT_URI` | GitHub sign in, and the code flow on Linux and Windows | Client built in, redirect `http://localhost:3000/auth.html` in debug builds |
| `FACEBOOK_APP_ID` | Facebook sign in on web and desktop | The project's own app |
| `GOOGLE_MAPS_ANDROID_KEY`, `GOOGLE_MAPS_IOS_KEY`, `GOOGLE_MAPS_WEB_KEY` | Google Maps, one public key per platform | Empty, so OpenStreetMap is used |
| `GEOCODER_URL`, `MAP_TILE_URL` | Your own address search and tile servers | Public Photon and OpenStreetMap servers |
| `ROUTING_URL` | Your own OSRM route server, with `{profile}` where car, bike or foot goes if each has its own server | The free public OSRM servers of the OpenStreetMap community in Germany |
| `SUPPORT_EMAIL` | The address shown on help screens | A development address, change it for production |

> **A Flutter app ships inside the download, so anything in these files can be read by users.** Only public values belong here. The Google key the auth-service uses for places is a secret and lives in the backend's `.env`, never here.

Every key, the environments, the `.local.json` convention and the iOS key file are explained in **[config/env/README.md](config/env/README.md)**.

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Everyday commands

```bash
flutter pub get                                   # install packages
flutter analyze                                   # static analysis, keep it at zero issues
dart format lib                                   # format the code

# run
flutter run -d chrome --web-port=3000 --dart-define-from-file=config/env/dev.local.json
flutter run -d linux   --dart-define-from-file=config/env/dev.local.json
flutter run            --dart-define-from-file=config/env/dev.local.json     # connected phone or emulator
./run.sh                                          # asks which platform, settings file and mode
./run.sh --platform web --env staging             # web on port 3000 with config/env/staging.json

# build
flutter build web --release --dart-define-from-file=config/env/production.json
flutter build apk --release --dart-define-from-file=config/env/production.json
flutter build appbundle --release --dart-define-from-file=config/env/production.json

# redraw the pictures in docs/assets after a big change
python3 tool/readme_assets.py
```

After changing a `--dart-define` value, **stop the app and start it again**. Flutter reads them only at launch, and hot reload will not pick them up.

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Documentation

| Guide | Read it when |
| --- | --- |
| **[docs/SETUP.md](docs/SETUP.md)** | You are setting the project up on a new machine, or something does not start |
| **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)** | You want to understand the layers, or add a feature |
| **[docs/ROLES_AND_ACCESS.md](docs/ROLES_AND_ACCESS.md)** | You are adding a role, a capability or a guarded page |
| **[docs/SIGN_IN_PROVIDERS.md](docs/SIGN_IN_PROVIDERS.md)** | You are setting up Google, Facebook or GitHub sign in |
| **[docs/SERVICES.md](docs/SERVICES.md)** | You are connecting a backend service, or a screen cannot reach one |
| **[docs/TECHNICIANS.md](docs/TECHNICIANS.md)** | You are working on technicians: applying, finding, jobs, prices and payment |
| **[docs/MESSENGER.md](docs/MESSENGER.md)** | You are working on chats, calls or recording, or running the messenger service and LiveKit |
| **[docs/MAPS_AND_PLACES.md](docs/MAPS_AND_PLACES.md)** | You are creating Google Maps keys, or maps and search misbehave |
| **[docs/THEMING.md](docs/THEMING.md)** | You are adding a theme, a texture or a font |
| **[config/env/README.md](config/env/README.md)** | You are filling in an environment file |
| **[Backend README](https://github.com/peacemakerbill/premisave_auth_service#readme)** | You need the API, the `.env` reference or the data model |
| **The other six backends** | Each repository's README has a section, "Connected to the Flutter app", with the exact calls the app makes to it |

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Known gaps

Being straight about what is not finished saves everyone a debugging session.

- **There is no ticketing service**, so the support overview is built on the home owner application queue, which is the work the support role has in the app today. It will need a new source if a ticketing service is added.
- **The operations overview counts the listings the public can see.** The listing service only lists promoted listings to operations (its platform wide listing endpoints are for administrators and finance), so listings an owner has not promoted yet are not counted there.
- **The M-Pesa lookup connects with the service's own credentials.** The C2B service must share the auth-service `JWT_SECRET`. If the automatic connection fails, a manual form appears, and it can remember the credentials on the device only if the person asks. It is hidden on the web.
- **Saving a new card needs Stripe's card form**, which the app does not include. Cards can be listed, made the default, removed and charged, and a card saved elsewhere is confirmed with its setup id.
- **Documents can be previewed only when they are images.** A PDF is not shown inline.
- **A calendar block can be removed in the same session it was made.** The listing service returns a block's code only when it is created.
- **Developer social sign in on Linux and Windows uses the code flow**, so the developer service needs `GOOGLE_CLIENT_SECRET` (Facebook and GitHub already have theirs) and `http://localhost:3000/auth.html` must be registered as a redirect address with each provider. Close the web build first, because both listen on port 3000.
- **The wallet Requests tab needs `COMMERCIAL_PREMISAVE_ENABLED=true` in the wallet service.** With it off the endpoint answers 404 and the tab shows an empty list.
- **The email links need the right address.** Set `FRONTEND_URL` in the auth-service and `DEVELOPER_PORTAL_URL` in the developer service to where the app is served (the developer one ends in `/developers`). A production host must send every unknown path to `index.html`.
- **Money is shown in USD unless a service names another currency.** The wallet and property services both keep money in USD, so amounts that arrive with no currency are shown as USD. Short stay bookings carry their own currency and are shown with it.
- **Photos for a new listing are limited to 10 MB each and 40 MB in all**, which is the listing service's own limit. Photos picked on a phone are scaled down first.
- **Native social sign in on Android, iOS and macOS** needs each platform's own app registration (Google services files, Facebook app configuration, URL schemes). The Dart side is written, the native files are not in the repository.
- **Sign in with Apple** is not implemented yet.
- **Calls only ring while the app is open or in the background.** There is no push ringing when the app is closed, and no waiting room. Sharing the screen from iOS is not included.
- **There are no automated tests.** `flutter analyze` is the safety net today.
- **Navigation does not speak.** The turns are shown on screen and the phone gives a small vibration when the route changes or you arrive, but there is no voice guidance yet, because that needs a text to speech package. It also follows you only while the app is open, and the screen is not kept awake for you.
- **Routes come from a free public route server by default.** It is meant for modest traffic and gives no traffic or road closure information, so times are what the roads allow, not what they are doing now. Set `ROUTING_URL` to your own OSRM server before a large launch. Public transport opens in Google Maps.
- **Google Maps on Android and iOS** needs a key and, for iOS, a small local file. Without them those platforms fall back to OpenStreetMap. See [docs/MAPS_AND_PLACES.md](docs/MAPS_AND_PLACES.md).
- Before a production release, set `SUPPORT_EMAIL`, add your production domain and release signing SHA-1 to the map keys, and use your own address search and tile servers if you expect real traffic.

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Built with

<img src="docs/assets/stack.svg" alt="The main libraries the app is built with." width="100%"/>

## Code at a glance

These two charts are counted from the real source by [`tool/readme_assets.py`](tool/readme_assets.py), blank lines and comments excluded. Run the script again to refresh them.

<img src="docs/assets/stats-features.svg" alt="Lines of Dart per feature folder." width="100%"/>

<img src="docs/assets/stats-layers.svg" alt="Lines of Dart per layer." width="100%"/>

<img src="docs/assets/divider.svg" alt="" width="100%"/>

## Contributing

1. Make a branch from `main`.
2. Put code in the layer that owns it (see [How it works](#how-it-works)). A screen that imports Dio is in the wrong place.
3. Ask for a capability, not a role.
4. Take colours from `context.pal`, never from a literal, so every theme works.
5. Run `flutter analyze` and leave it at zero issues.
6. Do not commit anything private. Environment files are public by nature, and `.local.json` files are ignored for a reason.

Open an [issue](https://github.com/peacemakerbill/premisave_flutter_frontend/issues) first if the change is large, so we can agree on the shape of it.

## License and author

Released under the [MIT License](LICENSE).

<table>
  <tr>
    <td align="center" width="180">
      <a href="https://github.com/peacemakerbill">
        <img src="https://avatars.githubusercontent.com/u/262163756?v=4&s=160" width="120" height="120" alt="Bill Graham Peacemaker, GitHub @peacemakerbill" /><br/>
        <sub><b>Bill Graham Peacemaker</b></sub>
      </a>
    </td>
    <td>
      <b>Backend Developer &amp; API Support Engineer at Safaricom PLC</b><br/>
      Nairobi, Kenya<br/><br/>
      Enterprise systems developer and API integration specialist, working across backend microservices (Java and Spring Boot), Flutter frontends and DevOps.<br/><br/>
      <a href="https://github.com/peacemakerbill"><img src="https://img.shields.io/badge/GitHub-@peacemakerbill-181717?style=for-the-badge&logo=github" alt="GitHub @peacemakerbill" /></a>
      <br/><br/>
      Related: <a href="https://github.com/peacemakerbill/premisave_auth_service">premisave_auth_service</a> ·
      <a href="https://github.com/peacemakerbill/premisave-wallet-service">premisave-wallet-service</a> ·
      <a href="https://github.com/peacemakerbill?tab=repositories">all repositories</a>
    </td>
  </tr>
</table>

## Sorting, search and live results

- **Every list built with `ResourceSection`** (finance, property management, developer tools and more) has a search box and a sort menu. The sorts come from the records: every field that holds a date in all of them, every field that holds a number, the title and the status, each in both directions (newest or oldest first, highest or lowest first, A to Z or Z to A). A list can open in a chosen order with `defaultSort: SortChoice('minutesPending', descending: true)` and offer friendlier sorts with `extraSorts`. The code is in `features/shared/sort_bar.dart`. Sorting works on the records already loaded.
- **Late answers.** `features/wallet/operation_result.dart` shows the immediate acknowledgement of an M-Pesa call, then asks for the saved operation every three seconds (about two and a half minutes at most) and shows Safaricom's answer: account balances as one line per account, status answers field by field, pulled transactions as a list. `AskThenShow` takes a `resultBuilder` for this.
- **Environment.** The M-Pesa tab asks `GET /admin/wallet/environment` and offers "Simulate a C2B payment" only when the service allows it (never in production).
- **Staff Applications** (`features/review/review_queue_screen.dart`): the counters open the list behind them and the one that matches the filter is outlined, status chips carry counts, there are ten sort orders (the server sorts), more filters (kind of owner, country, region), richer cards with a documents progress bar, and "Take it" to claim an application without opening it.
- **Services and environment** (Settings, admin only): `features/admin/admin_services_screen.dart` lists every microservice with its status and opens its settings. Addresses and limits can be saved in the service's database instead of `.env`, features can be switched off, and "Use .env value" goes back. The repository is `data/repositories/runtime_settings_repository.dart`.
- **Developer portal switch** (Settings, Services, Developer portal): the sixth service in that list is the developer service, reached with the administrator's Premisave token at `/platform/v1/settings`. Turning it off hides the developer sign in page and dashboard everywhere in the app (the welcome screen, the sign in choice, the More tab and the home menu) and makes the router send any `/developers` link, including the ones in developer emails, back to the start. The service refuses all of its endpoints as well, so hiding is not the only protection. The app reads the state from `state/developer_portal.dart`: it asks `GET /platform/v1/developer-portal` when it opens and every two minutes, and keeps the last known value when the service does not answer.
- **Plain text replies.** Some services answer an action with a plain sentence but label it JSON. `TolerantTransformer` in `core/network/api_client.dart` (also used by `service_client.dart`) keeps such a reply as text instead of failing to parse it, so an action that worked, such as archiving a listing, no longer shows "something went wrong".
