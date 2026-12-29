# HaqDar

AI-Powered Donation Tracking and Financial Accountability System.
Flutter (Android + Web), Firebase (Auth, Firestore, Storage, Functions, Messaging) aur optional Python AI service.

## 1. Pehle ye install karein

- Flutter SDK (3.35 ya naya) aur Android Studio. `flutter doctor` mein errors nahi hone chahiye.
- Google Chrome (web dashboard ke liye)
- Sirf Firebase ke liye: Node.js 22 ya 24, aur emulator ke liye Java 21 ya naya

Zip ko aisi folder mein extract karein jis ke path mein space na ho, maslan `C:\projects\`.

## 2. Setup (sirf aik dafa)

Windows par `START.bat` par double-click karein. Pehli dafa ye setup khud karta hai, phir menu deta hai: 1 web, 2 phone, 3 APK. Mac/Linux par `sh setup.sh` chalayein.
Ye `android` aur `web` ke folders aap ke Flutter version ke mutabiq banata hai aur packages download karta hai.

## 3. App chalayein: teen tareeqe

### A. Demo mode (Firebase ki zaroorat nahi)

    cd app
    flutter run              (phone ya Android emulator)
    flutter run -d chrome    (web dashboard)

Welcome screen par "Donor Demo", "Organization Demo" ya "Admin Demo" dabayein.
Password se login: `donor@demo.com`, `org@demo.com`, `admin@demo.com`, sab ka password `Demo@123`.
Data memory mein hota hai, is liye app restart karne par reset ho jata hai.

### B. Firebase emulator (asli backend, aap ke laptop par, bilkul free)

**Windows par aasan tareeqa:** `START.bat` aik dafa chalane ke baad `FREE_FIREBASE.bat` par double-click karein. Neeche wale terminals ki zaroorat nahi. Data save karne ke liye hamesha menu se "Save and close" chunein.

Terminal 1:

    npm install -g firebase-tools
    cd functions
    npm install
    cd ..
    firebase emulators:start --project demo-transparent-welfare

Terminal 2 (demo accounts aur data ke liye):

    cd functions
    npm run seed

Terminal 3:

    cd app
    flutter run -d chrome --dart-define=BACKEND=emulator

Android emulator par bhi yehi command, bas `-d chrome` hata dein. Asli phone ke liye laptop ka IP bhi dein:

    flutter run --dart-define=BACKEND=emulator --dart-define=EMULATOR_HOST=192.168.1.10

Data dekhne ke liye: http://localhost:4000

### C. Apna asli Firebase project

1. https://console.firebase.google.com par project banayein.
2. **Blaze plan** on karein (Functions aur Storage ke liye zaroori) aur budget alert lagayein.
3. Authentication mein **Email/Password** aur **Google** on karein.
4. Firestore Database banayein (Production mode, location `asia-south1`). Storage bhi on karein.
**Aasan tareeqa:** step 4 ke baad `START.bat` mein **4 (Connect online Firebase)** chunein. Wo step 5 aur 6 khud karta hai. Wapas demo data par jane ke liye `firebase_ready.txt` delete karein.

5. App ko project se jorein:

        firebase login
        dart pub global activate flutterfire_cli
        cd app
        flutterfire configure

   Android aur Web dono select karein. `lib/firebase_options.dart` khud ban jayegi.
6. Backend deploy karein (project ke main folder se):

        cd functions
        npm install
        cd ..
        firebase deploy --only firestore,storage,functions --project YOUR_PROJECT_ID

   Naye project mein pehli dafa permission ka error aaye to 5 minute baad dobara chalayein.
7. App chalayein:

        cd app
        flutter run --dart-define=BACKEND=firebase

**Pehla admin:** app mein normal donor account banayein aur email verify karein. Phir Firebase console > Firestore > `users` > apna record kholein aur `role` ko `admin` kar dein. App mein admin panel khul jayega.

**Google login Android par:** `cd app/android` phir `gradlew signingReport` chalayein, SHA-1 ko Firebase console > Project settings > Android app mein add karein, aur `flutterfire configure` dobara chalayein.

**APK:** `flutter build apk --release --dart-define=BACKEND=firebase`
**Web:** `flutter build web --dart-define=BACKEND=firebase`, phir `firebase deploy --only hosting --project YOUR_PROJECT_ID`

## 4. Payments

| Tareeqa | Kaise chalta hai |
| --- | --- |
| Card payment (Safepay) | Donor Safepay ke page par pay karta hai. Backend khud Safepay se poochta hai ke payment hui ya nahi, phir donation count hoti hai. |
| Bank transfer | App organization ka verified IBAN dikhati hai. Donor apni bank app se bhej kar reference likhta hai, organization "Received" dabati hai. Na mile to admin faisla karta hai. |
| Demo payment | Simulated. Sirf test mode mein nazar aata hai. |

Demo mode (3A) mein Safepay ki jagah ek nakli screen aati hai, jahan aap result khud chunti hain. Asli Safepay test page 3B aur 3C mein khulta hai.

### Safepay sandbox on karein

1. https://sandbox.api.getsafepay.com par account banayein. Developer page se **API key** (`sec_...`) aur **Secret key** copy karein.
2. `functions/.env.example` ki copy `functions/.env` naam se banayein aur dono keys likhein. `SAFEPAY_ENV=sandbox` rehne dein.
3. Emulator band kar ke dobara chalayein, ya `firebase deploy --only functions --project YOUR_PROJECT_ID`.
4. Donate screen par "Card payment, Safepay (test mode)" aa jayega. Sirf Safepay ke test cards use karein: https://docs.getsafepay.com/developers/safepay/test-cards/

**Webhook (sirf deploy ke baad):** Safepay dashboard > Developers > Endpoints mein ye address dalein:
`https://asia-south1-YOUR_PROJECT_ID.cloudfunctions.net/safepayWebhook`
Shared secret ko `.env` mein `SAFEPAY_WEBHOOK_SECRET` par likhein aur functions dobara deploy karein. Is se donation tab bhi confirm hoti hai jab donor app band kar de. Webhook ke baghair app khud check karti hai.

`.env` kisi ko na bhejein aur GitHub par na dalein.

**Asli paise lene se pehle:** Safepay ka approved live merchant account zaroori hai. Is version mein tamam card payments aik hi merchant account mein jati hain, organizations mein khud taqseem nahi hotin. Refund bhi app mein nahi hai, wo Safepay dashboard se hota hai. `SAFEPAY_ENV=production` karne par demo payments band ho jati hain.

## 5. Claude AI (Ask assistant)

`FREE_FIREBASE.bat` mein **5** chunein aur apni Claude API key paste karein (https://platform.claude.com). Phir **4** se band kar ke dobara kholein.
Key sirf `functions/.env` mein rehti hai, app ya website mein nahi. Donor ka naam ya email Claude ko nahi bheja jata, lekin sawal ka text aur campaign ke records bheje jate hain.
Jawab ka har number records se milaya jata hai. Number ghalat ho, internet na ho ya credit khatam ho, to built-in jawab dikhta hai. Demo mode aur Netlify link mein Claude nahi chalta.

## 5b. AI service (optional)

Is ke baghair bhi AI features built-in rules se chalte hain. Ye service Isolation Forest, category model aur Gemini se jawab ke alfaaz behtar karti hai.

    cd ai_service
    pip install -r requirements.txt
    set AI_SERVICE_KEY=koi-lambi-secret          (Mac/Linux: export)
    set GEMINI_API_KEY=aap-ki-key                (optional)
    uvicorn main:app --port 8000

Phir `functions/.env` mein (copy `.env.example` se) URL aur wohi key likhein, aur emulator restart ya deploy karein. Emulator ke liye URL: `http://127.0.0.1:8000`.

### Apni photos lagana

- Har campaign ki photo organization "Create Campaign" mein khud upload karti hai.
- Default tasveerein `app/assets/images` mein hain (`food.png`, `medical.png`, `hero.png` waghera). Apni photo ko isi naam se `.png` mein rakh dein to wahi nazar aayegi.
- Sirf wo photos lagayein jin ki ijazat ho, maslan apni khenchi hui ya free licence wali.

## 6. Folders

| Folder | Kaam |
| --- | --- |
| `app/lib/features` | Donor, organization, admin, login aur public screens |
| `app/lib/backend` | `firebase_store.dart` (Firebase) aur `demo_store.dart` (demo data) |
| `app/lib/services` | OCR, receipt parser, PDF, push notifications |
| `functions/src/core.js` | Tamam actions: donate, expense, approve, reports |
| `functions/src/safepay.js` | Safepay payment aur webhook signature |
| `functions/src/claude.js` | Claude se Ask assistant ke jawab |
| `functions/src/logic.js` | AI checks, risk score, assistant |
| `firestore.rules` | App sirf read kar sakti hai; har tabdeeli Functions se hoti hai |
| `ai_service` | Optional Python AI service |

## 7. Tests

    cd functions && npm install && npm test
    cd app && flutter test
    cd ai_service && pip install pytest && python -m pytest

## 8. Viva ke liye 5 minute ka demo

1. **Donor:** Food for Families kholein, Rs. 1,000 donate karein, timeline aur PDF receipt dekhein.
2. **Donor:** "Ask" mein poochein: "Kitna expense verify hua?"
3. **Donor:** card payment ko fail kar ke dikhayein ke total nahi badalta.
   Phir bank transfer karein, aur **Organization** > Donations > "Transfers to confirm" se confirm karein.
4. **Organization:** Android app se receipt scan karein, details check kar ke submit karein.
5. **Admin:** Receipt Verification mein "Delivery of packages" kholein. Entered Rs. 5,000 hai aur receipt par Rs. 4,000, is liye AI alert hai.
6. **Admin:** Suspicious Activity mein risk score, aur Audit Logs mein poora record dikhayein.

Demo mode mein role badalne ke liye Logout karein; data app band karne tak rehta hai.

## 9. Limits jo proposal mein bhi hain

- Card payments sandbox mein hain. Asli paison ke liye merchant approval chahiye.
- OCR sirf Android app mein chalta hai. Web par details khud likhni hoti hain.
- Receipt asli hai ya nahi, ye faisla admin karta hai. AI sirf warning deta hai.
- Impact Stories shamil hain. Baqi Level 3 features (QR, monthly recurring payment, nearby organizations, Urdu interface) is version mein nahi hain.

## 10. Masla aaye to

| Error | Hal |
| --- | --- |
| `flutter` is not recognized | Flutter ki `bin` folder PATH mein add karein |
| Version solving failed | `flutter upgrade`, phir `START.bat` dobara |
| minSdkVersion error | `app/android/app/build.gradle.kts` mein `minSdk = 24` karein |
| Donate mein Safepay nazar nahi aata | `functions/.env` mein dono keys check karein, phir emulator restart ya deploy |
| Port already in use | Purana emulator band karein |
| Firebase is not set up yet | Step C5 (`flutterfire configure`) rehta hai |
| Account bana lekin "Complete your profile" aata hai | Functions deploy nahi hue; step C6 dekhein |
