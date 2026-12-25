# Puzzled

A puzzle game where every puzzle is a random open-source photo pulled live from
GitHub. Solve it, earn XP, level up. Each level brings a bigger grid.

| Part | Tech | Where it runs |
|---|---|---|
| API | Node.js, Express, Mongoose | Render (`backend/`, blueprint in `render.yaml`) |
| Database | MongoDB | MongoDB Atlas (free tier) |
| Website | Flutter web | Netlify (built by GitHub Actions) |
| Android app | Flutter | GitHub Release, `Puzzled.apk` |
| iOS app | Flutter | GitHub Release, `Puzzled-unsigned.ipa` |
| Images | `djob/data-stunning` on GitHub | fetched live, never stored |

## Live links

- **Website:** https://puzzled-web-puzzle-game.netlify.app
- **API:** https://puzzled-api-bnyn.onrender.com (health check: `/api/health`)
- **Downloads:** [GitHub Releases](https://github.com/sOuL2000s/Puzzled-The-Puzzle-Game/releases)

Images are never stored. The database keeps each puzzle's image id (the GitHub
blob SHA), its path and URL, and the tile state.

**Step-by-step setup is in [DEPLOYMENT.md](DEPLOYMENT.md).**

## Automation

Pushing to `main` is the only manual step. The pipeline then checks the code, tags a
new version when the app changed, deploys the API and website, builds the APK and
IPA, and publishes a GitHub Release. Version bumps follow Conventional Commits
(`fix:` patch, `feat:` minor, `feat!:` major).

## Repository layout

```
puzzled/
├── .github/
│   ├── workflows/
│   │   ├── ci.yml        checks (on pull requests, and reused by the pipeline)
│   │   └── pipeline.yml  everything on push to main: version, tag, deploys, apps, release
│   └── scripts/
│       └── next-version.sh  semantic version from Conventional Commits
├── backend/              Express API
│   └── src/              index, config, db, models, routes, middleware, services
├── app/                  Flutter app (Android, iOS, web)
│   └── lib/              api client, models, screens, puzzle board widget
├── render.yaml           Render blueprint for the API
├── DEPLOYMENT.md         setup guide
└── README.md
```

## Game rules

- **Grid size** grows with level: 3×3 at levels 1–2, 4×4 at 3–4, up to 8×8.
- **Solving**: drag a tile onto another to swap them, or tap one tile and then the other. With a keyboard,
  use the arrow keys and Enter. Any arrangement is solvable.
- **Pause**: the pause button stops the clock and covers the tiles. The game also pauses by itself when
  the app or browser tab goes to the background.
- **Best times**: the win card shows your fastest time for each board size. These are kept on the device only.
- **XP**: `grid² × 10`, plus a speed bonus of up to 120 points for solving within two minutes.
- **Level up**: each level needs `100 × level` XP. Surplus XP carries over.
- **Hints**: two levels under *Hint*. *Nudge* (**10 points**) marks one tile that is out of place. *Show the move*
  (**20 points**) also marks the spot it belongs in. You still make the move. The cost is taken as soon
  as you use a hint. Hints are not limited, but the score can go below zero.
- **Peek**: shows the finished picture on the board for **5 points** each time. One look lasts until you
  close it. Peeks are added to the puzzle's hint total, and *Clean solve* needs a solve without either.
- **Score breakdown**: the win screen shows the base reward for the board size, the speed bonus, the
  hint and peek costs, and the total change to your score.
- **Daily challenge**: one picture and shuffle for everyone, changing at midnight UTC. Finish it to
  keep your streak going (the best streak is kept). It needs internet, and only one attempt counts per day.
- **Credits**: each picture's source is shown under the board and links to the original page. Credits
  come from `Images.csv` in the image repo.
- **Fair play**: a speed bonus can not exceed the real time since the puzzle was started. Phone results
  are checked: no faster than 300 ms per move, and at most 30 results and 3,000 points per account in
  any 24 hours. These limits make cheating harder but do not stop a determined person with a modified app.
- **Friends**: every account has an 8-character friend code (*Account → Friends*). Type someone's code
  to send a request; if they already asked you, it is accepted straight away. Requests can also be sent
  from a profile. Removing a friend removes both sides.
- **Ties**: players level on points are ordered by **total solve time** in the period (less time ranks
  higher). If that is also equal, the player with more puzzles solved is ahead, then name. Players who
  match on points and total time share a rank. Each leaderboard row shows the total time.
- **Friends leaderboard**: on the leaderboard, *Friends* shows only you and your accepted friends, ranked
  among yourselves, for the same periods.
- **Profiles and badges**: each profile shows level, solved count, score, best daily streak and badges
  (First solve, Clean solve, Speedster, Big board, Seven-day streak, Centurion, Level 10). Profiles never
  show an email address. You can change your own name, which updates the leaderboard.
- **Share cards**: after a solve, *Share* turns the win card (picture, time, moves, points and credit)
  into a PNG for the system share sheet.
- **Rate limits**: sign-in and sign-up allow 60 requests a minute per IP address. Sync, hints and
  puzzle requests allow 240 a minute per player (or per IP for anonymous requests). Going over returns
  HTTP 429 with a `Retry-After` header. The API trusts one proxy hop (`trust proxy`), which Render uses.
- **Hint shapes**: the tile to move has a dashed yellow outline and the destination has a solid mint
  outline with a dot, so hints do not rely on colour alone.
- **Score and leaderboard**: a solved puzzle adds its XP reward to your score, and hints and peeks take
  points away. Logged-in players can open *Leaderboard* (trophy icon on the home screen, or in Account) to
  see the top 50 by score for **this week**, **this month** or **all time**, plus their own rank. Weeks
  and months are counted in the player's own time zone. Guest players are not ranked; create an account
  to appear on the board. Level and XP are unchanged by hints and peeks.
- **Progress**: the board autosaves every 5 moves and when you leave, so you can
  resume on any device with the same player ID.
- **Accounts**: sign up or log in with email and password. Passwords are stored as bcrypt
  hashes, and logins last 30 days. Each account's level, XP, history and finished puzzles live
  in MongoDB, so they follow you to every phone and browser. Progress made as a guest on a
  device moves into the account when you sign up or log in, so nothing is lost.
- **Backups**: *Account → Back up my progress* saves a JSON file. *Restore from a backup*
  adds its puzzles to any account. Puzzles already on the account are skipped, so restoring the
  same file twice is safe.
- **Appearance**: *Account → Appearance* switches between **Light** (the default), **Dark**, and
  **System** (follows the phone or computer). The choice is saved on the device.
- **Check for updates**: the app asks GitHub for the newest release and downloads it on Android.
  The download runs inside the app with a progress bar, then Android asks to confirm the install.
  On iOS it opens the release page.
- **Offline (Android and iOS)**: the phone app plays without internet. Progress and
  finished puzzles are kept on the phone and sent to the server when it is back
  online. Internet is needed to save scores permanently. Players can download picture
  sets from the home screen before going offline. The website always needs internet.

## API reference

All `/api/*` routes except `/api/health` need the header `X-Player-Id: <uuid>`.

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/health` | health check |
| GET | `/api/me` | level, XP, puzzles solved |
| GET | `/api/puzzles/current` | resume the in-progress puzzle (404 if none) |
| POST | `/api/puzzles` | start a new puzzle (abandons any in-progress one) |
| PUT | `/api/puzzles/:id/progress` | autosave `{tiles, moves, elapsedMs}` |
| POST | `/api/puzzles/:id/complete` | submit a solved board, award XP and score, level up |
| POST | `/api/puzzles/:id/hint` | use a hint: level 1 takes 10 points and marks the tile, level 2 takes 20 points and also marks the spot. Body: `tiles`, `moves`, `elapsedMs`, `level` |
| POST | `/api/puzzles/:id/peek` | look at the finished picture: takes 5 points |
| GET | `/api/daily` | today's daily challenge status and streak |
| GET | `/api/friends` | my friend code, friends, and requests waiting either way |
| POST | `/api/friends/request` | send a request by `{code}` or `{userId}` (accepted at once if they had already asked) |
| POST | `/api/friends/:userId/accept` | accept a request |
| DELETE | `/api/friends/:userId` | remove a friend, decline a request, or cancel one you sent |
| GET | `/api/profile/me`, `/api/profile/:userId` | a public profile with badges (no email address) |
| PATCH | `/api/profile/me` | change your name (`{name}`) |
| GET | `/api/leaderboard?scope=friends` | the leaderboard for you and your friends only |
| POST | `/api/daily/start` | start or carry on with today's daily challenge (one per day; 409 once finished) |
| GET | `/api/leaderboard?period=week\|month\|all&utcOffset=330` | top 50 account holders by score, plus the caller's own rank (needs an account) |
| GET | `/api/puzzles/history` | last 50 completed puzzles |
| POST | `/api/sync` | upload puzzles finished offline and hint totals (`{completions: [...], hints: [{clientId, hints, points}]}`), each counted once. Points are dated when received |
| GET | `/api/images/sample?count=N` | random picture references for offline download (max 50) |
| POST | `/api/auth/signup` | create an account (email, password, name); this device's guest progress moves into it |
| POST | `/api/auth/login` | log in with email and password; guest progress on this device is merged in |
| GET | `/api/auth/me` | the logged-in account and its stats (needs `Authorization: Bearer <token>`) |
| GET | `/api/account/export` | backup of every finished puzzle, in the same format `/api/sync` accepts |

## Notes

- Identity is an anonymous UUID stored on the device. Add real accounts before
  launch so progress follows players across devices.
- Each image comes with its own licence and source. Check `Images.csv` in the
  image repo before any commercial use, and consider showing attribution in the app.

## Environment variables (API)

- `MONGODB_URI`: MongoDB connection string.
- `JWT_SECRET`: secret used to sign logins. **Set this on Render** (a long random string). Without it, everyone is logged out whenever the server restarts. Their data is safe.
- `JWT_TTL`: how long a login lasts (default `30d`).

## Running the API tests

`npm test` (in `backend/`) checks the hint, leaderboard, daily challenge and credit rules. Those rules are also
mirrored on the phone in `app/lib/game_rules.dart`; keep `HINT_COSTS` and `kHintCosts` equal, and
`PEEK_COST` and `kPeekCost`.
