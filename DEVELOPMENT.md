# Developing Rook

How the repo is organized and how to build, test and ship it. For the product overview, see [README.md](README.md). For first-time setup and deploying the AWS stack, see [DEPLOYMENT.md](DEPLOYMENT.md).

## What's in the repo

| Path | What it is |
|---|---|
| `ios-app/` | **The app.** Native SwiftUI, with a widget extension, a Lock Screen Live Activity and home-screen widgets. See [ios-app/README.md](ios-app/README.md) and the [rebuild plan](specs/ios-native-rebuild-plan.md). |
| `packages/web/` | The static marketing site at [rookjournal.com](https://rookjournal.com), plus `/policy`, `/terms` and `/support`. No sign-in. |
| `packages/lambdas/*` | One AWS Lambda per backend domain (users, gyms, exercises, workouts, metrics, goals, AI, auth triggers). `@rook/shared` holds the shared models. |
| `packages/cdk/` | The single AWS CDK stack (`RepwiseStack`): API Gateway, Lambdas, DynamoDB, Cognito, SES, S3 and CloudFront. |
| `packages/integration-tests/` | Vitest suite that runs against the **deployed** API. |
| `specs/` | Design specs, the bug tracker, and the [App Store readiness checklist](specs/app-store-readiness.md). |

Both the app and the website use the same serverless backend.

## Tech

SwiftUI and Swift (iOS 17+), TypeScript, React and Vite (website), AWS: Lambda, API Gateway, DynamoDB, Cognito, SES, S3, CloudFront, and Amazon Bedrock for AI workout generation.

## Everyday commands

**Backend and website** (repo root, pnpm workspace):

```bash
pnpm install
pnpm build                                   # type check / build every package
pnpm --filter web dev                        # run the marketing site locally
pnpm --filter web typecheck
pnpm --filter @rook/<lambda> build           # type check one Lambda
cd packages/cdk && pnpm run cdk diff         # preview infrastructure changes
```

Integration tests (`pnpm --filter @rook/integration-tests test`) run against production data and need `.env.test`.

**iOS app** (`ios-app/`):

```bash
make generate        # Xcode project from project.yml (XcodeGen)
make test            # brand lint + RookKit tests (coverage-gated) + app and UI tests
make build           # Debug build for the simulator
make release-check   # Release build, no signing
make upload          # archive + upload to App Store Connect -> TestFlight
```

`make upload` stamps a unique build number on every archive (a timestamp), signs automatically with the team's distribution certificate, and the build lands in the **Rook Team** internal TestFlight group once Apple finishes processing it.

**Screenshots and demo mode:** Debug builds launched with `-RookDemoMode` run signed in against local sample data. `ios-app/scripts/capture-screenshots.sh` drives the real app through the full flow and saves App Store–sized PNGs (the required size is `SIMULATOR="iPhone 16 Pro"`). `packages/web/scripts/import-app-screens.py` turns those captures into the website's images (`packages/web/public/app/`).

## Deploying

See [DEPLOYMENT.md](DEPLOYMENT.md). In short: build the website (`pnpm --filter web build`), then `pnpm run cdk deploy` from `packages/cdk`. The stack uploads the site on every deploy.
