# Contour – Beginner Setup Guide (Firebase + Google Sheet + APK)

You only need a laptop browser and a GitHub account. **No Flutter install needed** – GitHub builds the APK for you.
Android package name used everywhere below: **`com.tayyaba.contour`**

---
## Step 1 – Put the project on GitHub
1. Unzip this folder. On github.com click **New repository** → name it `Contour` → **Private** (recommended) → Create.
2. Click **uploading an existing file**, drag in **everything inside the folder** (including the hidden `.github` folder – if your browser skips it, use GitHub Desktop or `git push`), commit.
3. Open the **Actions** tab once to confirm "Build APK" appears. (It will fail until Step 3 is done – that's fine.)

## Step 2 – Create the Firebase project
1. Go to <https://console.firebase.google.com> → **Create a project** → name `Contour` → you can turn Google Analytics **off** → Create.
2. Everything below works on the free **Spark** plan.

## Step 3 – Connect the app (Android) – no terminal needed
1. In your project, click the **Android icon** (`</>` row) → **Add app**.
2. **Android package name:** `com.tayyaba.contour` → nickname `Contour` → **Register app**.
3. **Download `google-services.json`** and open it in Notepad. Copy these 5 values into `lib/firebase_options.dart` (replace each `REPLACE_ME`):

| firebase_options.dart | where in google-services.json |
|---|---|
| `apiKey` | `client[0].api_key[0].current_key` |
| `appId` | `client[0].client_info.mobilesdk_app_id` |
| `messagingSenderId` | `project_info.project_number` |
| `projectId` | `project_info.project_id` |
| `storageBucket` | `project_info.storage_bucket` |

4. Click **Next → Next → Continue to console** (skip the Gradle steps – the build script handles it).
5. Edit the file on GitHub (pencil icon) and commit. These values are not passwords; they are safe in a private repo.

*Optional (developers): with Flutter installed, run `dart pub global activate flutterfire_cli`, then `flutterfire configure --project=<your-project-id> --platforms=android` – it overwrites `lib/firebase_options.dart` with the same data.*

## Step 4 – Authentication (login, sign-up, password reset)
1. **Build → Authentication → Get started → Sign-in method → Email/Password → Enable → Save.** (Leave "Email link" off.)
2. **Authentication → Templates → Password reset → pencil icon**: change sender name to `Contour`, edit subject/message if you like, Save.
3. **Authentication → Settings → Password policy** (optional): require min length 8.

## Step 5 – Cloud Firestore (your cloud backup)
1. **Build → Firestore Database → Create database** → Edition: Standard → location nearest you (e.g. `asia-south1` Mumbai) → **Start in production mode** → Enable.
2. Open the **Rules** tab, delete everything, paste the contents of `firestore.rules` from this project, click **Publish**. Result: each user can read/write only `users/{their own uid}` and its subcollections.
3. Data layout the app creates automatically: `users/{uid}` (profile, goals, routine, quick-adds, events, theme, measurements, weights) · `users/{uid}/days/{date}` (calories, water, extras) · `users/{uid}/ai_memory/user_memory_summary` (AI memory + chat).

## Step 6 – Firebase AI Logic (food scan + dietician) and App Check
1. **Build → AI Logic → Get started** → choose **Gemini Developer API** → Enable the API (this creates a free Gemini key *inside Firebase*; users never see or need one).
2. Keep the default model for now. The app asks for `gemini-3.5-flash-lite` (changeable in Step 7). If the AI says "not enabled" or "model not found", change the model name in Remote Config (Step 7) to one listed in the AI Logic console.
3. **Free-tier limits:** if the daily/minute quota is hit, the app shows a friendly "AI is taking a short break" message.
4. **App Check** (Build → App Check → Get started → select your Android app):
   - Provider **Play Integrity** only passes for apps installed from Google Play. Your APK is installed directly from GitHub, so **do NOT click "Enforce"** for AI Logic or Firestore – leave them in *monitoring/unenforced* mode. The app still works and App Check just reports metrics.
   - **Testing with debug tokens:** build with `--dart-define=APPCHECK_DEBUG=true` (edit the build command in `.github/workflows/build.yml`), install, run once, find the debug token in `adb logcat | grep DebugAppCheckProvider` (needs a USB cable) → App Check → Apps → ⋮ → **Manage debug tokens** → paste. Only needed if you later decide to enforce.

## Step 7 – Remote Config (change AI model / push updates without rebuilding)
1. **Run → Remote Config → Create configuration**, add these 5 parameters (type in brackets), then **Publish changes**:

| Parameter | Type | Default value |
|---|---|---|
| `active_ai_model` | String | `gemini-3.5-flash-lite` |
| `active_ai_provider` | String | `firebase` |
| `latest_app_version` | String | `1.1.0` |
| `update_download_url` | String | *(empty until you publish a release)* |
| `force_update` | Boolean | `false` |

2. Phones refresh values on app start, at most every 30 minutes.
3. `active_ai_provider`: `firebase` (default) or `custom` (only used when a user entered their own key under Settings → Advanced).

## Step 8 – Google Sheet user log
1. <https://sheets.google.com> → Blank → name it `Contour Users`.
2. **Extensions → Apps Script** → delete the sample code → paste everything from `backend/GoogleSheet_AppsScript.gs`.
3. Change `SECRET` (line 8) to a long random text, e.g. `k29dh28Hs82hd92Jd0aPq` (make your own). Save (disk icon).
4. **Deploy → New deployment → ⚙ Select type → Web app**:
   - Description: `Contour log` · Execute as: **Me** · Who has access: **Anyone** → **Deploy**.
   - Click **Authorize access** → choose your Google account → *Advanced → Go to project (unsafe)* → Allow.
   - Copy the **Web app URL** (ends with `/exec`).
5. In GitHub: **Settings → Secrets and variables → Actions → New repository secret**, add:
   - `SHEET_WEBHOOK_URL` = the Web app URL
   - `SHEET_SECRET` = the same secret text from step 3
6. These are injected only at build time, so nothing sensitive is in your code. Requests without the secret are rejected. Rows are queued on the phone and retried if the user signs up offline. If you edit the script later: **Deploy → Manage deployments → ✏ → Version: New version → Deploy** (URL stays the same).

## Step 9 – Build the APK and verify
1. GitHub → **Actions → Build APK → Run workflow** (or just push a commit). Takes ~8–12 min.
2. Open the finished run → **Artifacts → `contour-apk`** → download, unzip, send `app-release.apk` to your phone, install (allow "unknown sources").
3. **Checklist on a fresh install:**
   - [ ] Sign up (name, email, password) → lands on **Home**, greeting shows your name
   - [ ] Google Sheet has a new row (Users tab)
   - [ ] Log water/calories, add a quick-add in **Extras**, log a weight in **Progress**
   - [ ] Extras → Camera/Gallery food scan returns a name + calories
   - [ ] ✨ Dietician chat answers using today's numbers
   - [ ] Firebase Console → Firestore shows `users/{uid}`
   - [ ] **Uninstall, reinstall, log in** → everything is back
   - [ ] "Forgot password?" sends an email

## Step 10 – Ship an update to installed phones
1. Change `version:` in `pubspec.yaml` (e.g. `1.2.0+3`) **and** `kAppVersion` in `lib/config.dart` (`1.2.0`), commit, wait for the build.
2. GitHub → **Releases → Draft a new release** → tag `v1.2.0` → attach `app-release.apk` → Publish. Copy the APK's download link.
3. Remote Config: set `latest_app_version` = `1.2.0`, `update_download_url` = that link, optionally `force_update` = true → Publish.
4. Phones show an update dialog + Home banner with a one-tap download. (Model/provider/flag changes need no APK at all.)

## Troubleshooting
- **Build fails at "pub get" / "flutter build"**: open the failed step, copy the red error text and send it to me.
- **App says "Firebase is not set up yet"**: Step 3 values still say `REPLACE_ME`.
- **"permission-denied" / data not syncing**: Step 5 rules not published; user not logged in.
- **AI says not enabled**: Step 6.1 not done, or model name wrong (fix in Remote Config).
- **No reset email**: check spam; confirm Email/Password is enabled.
- **Notifications silent on Samsung**: Settings → Apps → Contour → Battery → *Unrestricted*, and allow Notifications.
