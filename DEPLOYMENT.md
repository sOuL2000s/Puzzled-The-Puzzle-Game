# Deployment guide

You need: a GitHub account, a MongoDB Atlas account, a Render account, and a Netlify account.
Everything below is done in web dashboards. No local Docker or Flutter is needed.

## 1. Push the project to GitHub

1. Create an empty repository on GitHub, for example `your-name/puzzled`.
2. Unzip the project and push it:

   ```bash
   cd puzzled
   git init -b main
   git add .
   git commit -m "Initial commit"
   git remote add origin https://github.com/your-name/puzzled.git
   git push -u origin main
   ```

   The first push also runs the **CI** workflow. Open the **Actions** tab to check it.

## 2. Create the database (MongoDB Atlas)

1. Go to https://cloud.mongodb.com and create a free **M0** cluster.
2. **Database Access**: add a database user with a password (read/write).
3. **Network Access**: add `0.0.0.0/0`. Render's outgoing IPs change, so this is the simple option.
4. **Connect > Drivers**: copy the connection string. It looks like
   `mongodb+srv://USER:PASSWORD@cluster0.xxxxx.mongodb.net/puzzled`. Replace `PASSWORD` with your password.

## 3. Deploy the API (Render)

1. Go to https://dashboard.render.com, then **New > Blueprint**.
2. Connect your GitHub account and select the `puzzled` repository. Render reads `render.yaml`.
3. When prompted for secrets, paste `MONGODB_URI` (from step 2). `GITHUB_TOKEN` is optional.
4. Click **Apply**. When the deploy finishes, note the URL, for example `https://puzzled-api.onrender.com`.
5. Check it in a browser: `https://puzzled-api.onrender.com/api/health` should return `{"ok":true}`.

Notes:
- Render auto-deploys on every push to `main`, which is enough for most cases.
- If you prefer GitHub to trigger deploys, copy the service's **Deploy Hook** URL
  (Settings > Deploy Hook) and save it as the secret `RENDER_DEPLOY_HOOK_URL` (step 4).
  Turn off auto-deploy in Render to avoid deploying twice.
- The API keeps itself awake with a 10-minute self-ping (`backend/src/keepAlive.js`), and the **Keep API awake** workflow pings it from GitHub every 10 minutes too.
- The free plan sleeps after 15 minutes idle. The app shows a wake-up screen while the API starts, and waits until `/api/health` reports the database as connected. The first load after a pause can take up to a minute.

## 4. Configure GitHub

In your repository: **Settings > Secrets and variables > Actions**.

**Variables** (the **Variables** tab):

| Name | Value |
|---|---|
| `API_BASE` | your Render URL, e.g. `https://puzzled-api.onrender.com` (no trailing slash) |

**Secrets** (the **Secrets** tab):

| Name | Value | Needed for |
|---|---|---|
| `NETLIFY_AUTH_TOKEN` | Netlify personal access token (step 5) | website deploy |
| `NETLIFY_SITE_ID` | Netlify site ID (step 5) | website deploy |
| `RENDER_DEPLOY_HOOK_URL` | Render deploy hook (optional, step 3) | API deploy from GitHub |
| `ANDROID_SIGNING_KEYSTORE` | Base64 keystore file, see "Android signing key" below | Android APK builds |

### Android signing key

Android only updates an installed app when the new APK is signed with the same key as the old one.
Set this up once, then every release can install over the previous one.

1. Create the keystore on your computer (needs Java's `keytool`):

   ```sh
   keytool -genkeypair -v -keystore puzzled.keystore -storepass android -keypass android \
     -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
     -dname "CN=Android Debug,O=Android,C=US"
   ```

2. Encode it as one line of text: `base64 -w0 puzzled.keystore` (on macOS: `base64 -i puzzled.keystore`).
3. Paste that text as the secret `ANDROID_SIGNING_KEYSTORE`.
4. Keep `puzzled.keystore` somewhere safe. If you lose it, users must uninstall the app before a new one installs.

Because earlier APKs were signed with random keys, **uninstall the app once** before installing the first build made with this key. Every update after that installs over the previous version.

## 5. Deploy the website (Netlify)

1. Go to https://app.netlify.com. Under **Add new** choose **Deploy manually**, or create an empty site.
   You don't need to connect the Git repository, because GitHub Actions builds and uploads it.
2. Open the site's **Site configuration > General > Site details**. Copy the **Site ID**.
   Save it as the secret `NETLIFY_SITE_ID`.
3. Open **User settings > Applications > Personal access tokens** and create a token.
   Save it as the secret `NETLIFY_AUTH_TOKEN`.
4. Push any change under `app/` to `main` (or run **Pipeline** from the Actions tab) to trigger the first deploy.
5. Open your Netlify site URL. The game should load and show your level.

Vercel works the same way if you prefer it. Replace the Netlify step in
`.github/workflows/pipeline.yml` with `npx vercel deploy --prod` and a `VERCEL_TOKEN` secret.

## 6. Everything else is automatic

Once steps 1 to 5 are done, each push to `main` runs the **Pipeline** workflow:

| What changed | What happens |
|---|---|
| `backend/**` | checks run, then the API is deployed to Render and its health is verified |
| `app/**` | checks run, then a new version is tagged, the website is deployed to Netlify, and the APK and IPA are built and attached to a new GitHub Release |
| anything else (docs, README) | checks run, nothing is deployed or released |

**Versions are automatic.** The workflow reads commit messages since the last tag:

- `fix: ...`, `chore: ...`, `docs: ...` bump the patch number (1.2.3 becomes 1.2.4)
- `feat: ...` bumps the minor number (1.2.3 becomes 1.3.0)
- `feat!: ...` or a `BREAKING CHANGE:` footer bumps the major number (1.2.3 becomes 2.0.0)

The first release is `v1.0.0`. Tags, release notes, and the app's build number (the GitHub run number)
are all generated for you.

Get the files from the **Releases** page of your repository:

- `Puzzled-vX.Y.Z.apk` installs on Android. Allow "Install unknown apps" for your browser or file manager.
- `Puzzled-vX.Y.Z-unsigned.ipa` is **not signed**. iPhones only install signed apps, so you need to sign it:
  - **Personal testing (free Apple ID):** Sideloadly or AltStore on Windows or macOS. Signed apps last
    7 days and need re-signing.
  - **TestFlight or the App Store:** requires a paid Apple Developer account, certificates, and a
    provisioning profile. Automating this step is the next thing to add (see "Going further").

To run the whole pipeline again without a code change, open the **Actions** tab, choose **Pipeline**,
and click **Run workflow**. It only creates a release when there are new app changes since the last tag.

## Going further (optional)

- **Automatic iOS signing and TestFlight upload:** needs an Apple Developer account and the secrets
  `APPLE_CERTIFICATE_P12`, `APPLE_CERTIFICATE_PASSWORD`, `APPLE_PROVISIONING_PROFILE`, and an App Store
  Connect API key. Ask and it can be added to the `build-ios` job.
- **Automatic Play Store upload:** needs a Google Play service account and an upload keystore.

## Troubleshooting

- **No release created after a push**: the release only happens when files under `app/` changed since the last tag. Check the **Pipeline** run summary.
- **Game shows "Could not reach the server"**: check `/api/health` on the Render URL. Confirm
  `API_BASE` in GitHub matches it, then redeploy the website and mobile builds.
- **Image failures**: check Render logs for `IMAGE_REPO is not configured` or a GitHub rate-limit
  error. Add `GITHUB_TOKEN` in Render to raise the limit.
- **"App not installed as package conflicts with an existing package"**: the new APK is signed with
  a different key than the installed one. Check that `ANDROID_SIGNING_KEYSTORE` is set and is the same
  file every time (see "Android signing key"). Uninstall once to switch keys.
- **Website shows an old version number**: the website version is set from the release tag in the
  web deploy job. Redeploy after the pipeline has run.
- **MongoDB connection errors**: confirm the Atlas user, password, and `0.0.0.0/0` network access.
