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
- **Solving**: tap a tile, then tap another to swap them. Any arrangement is solvable.
- **XP**: `grid² × 10`, plus a speed bonus of up to 120 points for solving within two minutes.
- **Level up**: each level needs `100 × level` XP. Surplus XP carries over.
- **Progress**: the board autosaves every 5 moves and when you leave, so you can
  resume on any device with the same player ID.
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
| POST | `/api/puzzles/:id/complete` | submit a solved board, award XP, level up |
| GET | `/api/puzzles/history` | last 50 completed puzzles |
| POST | `/api/sync` | upload puzzles finished offline (`{completions: [...]}`), each counted once |
| GET | `/api/images/sample?count=N` | random picture references for offline download (max 50) |

## Notes

- Identity is an anonymous UUID stored on the device. Add real accounts before
  launch so progress follows players across devices.
- Each image comes with its own licence and source. Check `Images.csv` in the
  image repo before any commercial use, and consider showing attribution in the app.
