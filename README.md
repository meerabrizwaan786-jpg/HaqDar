# HaqDar

**AI-powered donation tracking and financial accountability system**

HaqDar ("the one who has the right") shows donors what happens to their money after they donate. Every campaign shows how much was collected, what was spent, the receipt for each expense, and the remaining balance. Organizations must upload a receipt for every expense, the system checks it automatically, and an admin makes the final decision.

The app runs on Android and on the web from one Flutter code base, with a Firebase backend.

> Semester project. All names, campaigns and amounts in the screenshots are sample data. Payments run in test mode only.

## Screenshots

| Welcome | Campaign spending | Donate |
| --- | --- | --- |
| ![Welcome screen](docs/screenshots/welcome.png) | ![Campaign details](docs/screenshots/campaign.png) | ![Donate screen](docs/screenshots/donate.png) |

| Add expense with receipt | Receipt check with alert | Admin panel |
| --- | --- | --- |
| ![Add expense](docs/screenshots/addexpense.png) | ![Amount mismatch alert](docs/screenshots/alert.png) | ![Admin panel](docs/screenshots/admin.png) |

| Public dashboard | AI assistant |
| --- | --- |
| ![Public dashboard](docs/screenshots/public.png) | ![Ask screen](docs/screenshots/ask.png) |

## Features

**Donor**
- Browse approved campaigns by category
- Donate by card (Safepay sandbox) or bank transfer, and download a PDF receipt
- See every expense with its receipt, plus verified, pending and available amounts
- Notifications and impact stories
- Ask questions about a campaign in English or Roman Urdu
- Send feedback or a complaint

**Organization**
- Register with a registration certificate (approved by the admin)
- Create campaigns and confirm bank transfers
- Add expenses with a receipt photo; the receipt is read automatically and fills the form
- Share impact stories and generate monthly reports (PDF)

**Admin**
- Approve organizations, campaigns and bank accounts
- Verify receipts: approve, request a correction or reject
- Review suspicious activity with a risk score
- Handle complaints and view the audit log of every action

**Public**
- A transparency dashboard that opens without login and never shows donor names

## How it works

1. The admin approves an organization and its campaign.
2. A donor donates. A bank transfer stays pending until the organization confirms it.
3. The organization adds an expense with a receipt photo.
4. The backend checks the expense and raises alerts if something looks wrong.
5. The admin approves or rejects the expense.
6. Donors and the public see the verified expense and the updated balance.

The app only reads data. Every change goes through one callable Cloud Function (`api`), which checks the user's role and the data before saving. Firestore rules do not allow any write from the app.

### Receipt checks and risk score

| Check | Points |
| --- | --- |
| Same or very similar receipt used again | 40 |
| Amount differs from the amount on the receipt | 30 |
| Expense is higher than the available balance | 30 |
| Amount far above earlier expenses in the same category | 20 |
| Many expenses just before the campaign deadline | 20 |
| Several rejected receipts from the same organization | 15 |

Points of open alerts are added: below 30 is Low, 30 to 59 is Medium, 60 or more is High. These are fixed rules, so every alert has a clear reason. An alert is a warning, not proof of fraud.

### AI

- **Claude AI** answers donor questions from the campaign records. Only campaign figures are sent, never names, emails or phone numbers. Every number in the answer is checked against the records; if one does not match, or Claude is unavailable, a built-in answer is shown instead.
- **Receipt reading (OCR)**: Google ML Kit on Android and Tesseract.js in the browser.
- **Optional Python service**: Isolation Forest for unusual amounts and a category model.

## Tech stack

| Part | Technology |
| --- | --- |
| App | Flutter (Dart), Android and web |
| Backend | Firebase Cloud Functions (Node.js) |
| Database | Cloud Firestore |
| Login | Firebase Authentication |
| Files | Firebase Storage |
| Notifications | Firebase Cloud Messaging |
| AI | Claude API, Google ML Kit, Tesseract.js |
| Payments | Safepay (sandbox) |
| Optional AI service | Python, FastAPI, scikit-learn |

## Getting started

### Requirements
- Flutter SDK 3.35 or newer, and Google Chrome
- For the Firebase emulator: Node.js 22 or 24 and Java 21 or newer
- Android Studio, only for running on a phone or building an APK

Keep the project in a folder without spaces in its path, for example `C:\projects\`.

### Quick start on Windows
1. Run `START.bat` once. It sets up the project and opens a menu (1 web, 2 phone, 3 APK).
2. For the full backend on your own computer, run `FREE_FIREBASE.bat` and choose **1**. It starts the Firebase emulator, adds sample data and opens the app in Chrome. Always close it with **Save and close**.

### Manual start

Demo mode (sample data in memory, no Firebase needed):

```bash
cd app
flutter run -d chrome
```

Firebase emulator (three terminals):

```bash
# 1. backend
npm install -g firebase-tools
cd functions && npm install && cd ..
firebase emulators:start --project demo-transparent-welfare

# 2. sample accounts and data
cd functions && npm run seed

# 3. app
cd app
flutter run -d chrome --dart-define=BACKEND=emulator
```

The emulator dashboard is at http://localhost:4000.

### Demo accounts

| Role | Email | Password |
| --- | --- | --- |
| Donor | donor@demo.com | Demo@123 |
| Organization | org@demo.com | Demo@123 |
| Admin | admin@demo.com | Demo@123 |

The welcome screen also has one-tap demo buttons.

## Configuration

Copy `functions/.env.example` to `functions/.env` and add only the keys you need:

| Key | Used for |
| --- | --- |
| `ANTHROPIC_API_KEY` | Claude answers in the Ask assistant |
| `SAFEPAY_API_KEY`, `SAFEPAY_SECRET_KEY` | Card payments in Safepay sandbox |
| `AI_SERVICE_URL`, `AI_SERVICE_KEY` | Optional Python AI service |

Without these keys the app still works: the assistant uses built-in answers and card payments are hidden.

**Never commit `functions/.env`.** It is listed in `.gitignore`.

## Project structure

| Folder | Contents |
| --- | --- |
| `app/lib/main.dart` | App start and role-based home screen |
| `app/lib/features` | Screens for donor, organization, admin, login and the public dashboard |
| `app/lib/backend` | Firebase and demo data sources |
| `app/lib/services` | AI, OCR, receipt parser, camera, PDF, notifications |
| `functions/src/index.js` | Entry point of the backend |
| `functions/src/core.js` | All actions: donate, expenses, reviews, reports |
| `functions/src/logic.js` | Alert rules, risk score and built-in assistant answers |
| `functions/src/claude.js` | Claude API call and answer check |
| `functions/src/safepay.js` | Safepay payments and signature check |
| `firestore.rules`, `storage.rules` | Security rules |
| `ai_service` | Optional Python AI service |

## Tests

```bash
cd functions && npm test          # backend
cd app && flutter test            # app
cd ai_service && python -m pytest # optional AI service
```

## Limitations

- Payments run in Safepay sandbox only. Live payments need an approved merchant account.
- Bank transfers are confirmed manually by the organization.
- A very convincing fake receipt may not be detected; the admin makes the final decision.
- The app does not yet prove that help reached the final recipient.
- For the demo, the backend runs locally in the Firebase emulator.

## Future work

- Live payments through a payment gateway with automatic confirmation (webhooks)
- Confirmation from the person who receives help
- Two-step approval for large expenses
- Deploying the backend online and a pilot with a real welfare organization
