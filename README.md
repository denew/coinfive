# CoinFive

**5 tokens, zero noise.** — *Crypto chaos, distilled.*

CoinFive is a Solana dApp (solo, indie dev) built for the **Long Tail** (Seeker track) hackathon sponsored by Superteam.

## Rationale
The underlying principle of CoinFive is to recognise that the 50,000+ coins and tokens supported by Coingecko can be overwhelming for those new to crypto. Accordingly, CoinFive limits choices to **5 user selections** across multiple aspects — top tokens, 5-axis scoring lenses, and 5 personal 'guardrails'. Guiding the user into focussing on these 5 items eliminates 'analysis paralysis'. The user remains in full control of aspect selection — easy presets are provided (**Conservative**, **Balanced**, or **Long-Tail**) with specific overrides available if desired.

The dApp includes on-device QR scanning and clipboard/URL quick-check features tailored to mobile hardware, while respecting the screen real estate limitations of mobile phones.

It is acknowledged that CoinFive, or indeed any app in this genre, won't be a perfect fit for all users. It is deliberately pitched at **'hands-occasional'** users — interested, but cautious. The 'guardrails' concept is particularly significant in helping keep a positive, controlled experience with crypto investments.

## Key Features
- **Customisable Top 5 Solana Lenses:** Pick up to 5 focused feeds (e.g. **Trending**, **Fresh**, **Movers**, **Volume**, **RWAs**, **High-Liquidity Majors**, **Watchlist**) and **hold & drag** the tabs to reorder them so your priority view is always first.
- **Split-Card UX & Wide OHLCV Price Charts:** Tap the left side of any token card for its **5-Axis Quick Check Pentagon** (with tap-to-morph 5-period history), or tap the right side for a wider **OHLCV Price Chart** (`Hour | Day | Week | Month`) with USD/time scales.
- **5 Guardrails & Pre-Swap Check:** Preset risk profiles (*Conservative*, *Balanced*, *Long-Tail*) plus per-rule overrides for liquidity, pool age, safety, volatility, and position sizing. Pre-Swap Check pre-fills your guardrail trade size (with easy custom USD override) before handing off to Jupiter.
- **Auto-Tracked "My Last 5 Investments":** Snapshots connected Solana wallet balances before a swap and diffs holdings on return (or on-demand via **Sync**), recording coin bought, coin sold, and live CoinGecko P&L across `Investments | Hours | Days | Weeks`.
- **Multi-Chain QR & Paste Quick Check:** Scan token QR codes or paste raw addresses and DEXScreener/GeckoTerminal links — full Solana support plus automatic EVM (`0x...`) chain detection (BSC, Base, Ethereum, Arbitrum, etc.) with chain badges and GeckoTerminal links.
- **Seeker-First Mobile UX:** Light/Dark themes, compact card layout, live **RugCheck** safety overlay, and **MWA v2 (Seeker Connect)** wallet integration for swaps and Pro Pass.

## Technical
The application consists of two parts — the Flutter/Dart frontend and a Firebase Cloud Functions backend gateway for Coingecko API calls.

### Frontend
Built entirely in Flutter/Dart (this repo). Follows standard separation of concerns — `models`, `services`, `widgets`, `screens`, `theme`, and `utils`. Backed by automated unit and widget tests covering guardrail evaluation, Solana & EVM (`0x...`) address parsing, investment P&L math, and end-to-end UI flows.

The APK is built via `./build.sh` to ensure that all 3 targets (Solana dApp Store, Google Play (potentially), and Development) are bundled correctly.

The wallet interaction uses a proven architecture adopted from my two other Seeker dApps, *Indefinitely* and *Dung Beetle Diner*. It is based on v2 of the Mobile Wallet Adapter (MWA) — Seeker Connect — and is used in two ways:
- **Pro Pass checkout** via live CoinGecko-quoted **SKR** or **SOL** payments to help cover CoinGecko API costs (all core features remain unlocked during hackathon judging)
- **Swap hand-offs & wallet snapshots** for trading via Jupiter and automatically tracking your last 5 investments.

To preserve CoinGecko API security, no API key is included in the APK — all communication to CoinGecko flows through the backend (details below).

The dApp also supports modular Quick Check overlays: **RugCheck** (mint/freeze authority & risk summary) is live and free today, while **Grok/xAI** sentiment is surfaced as a BYOK (*Coming Soon*) overlay where user keys never leave the device.

The dApp acknowledges Coingecko data provision in all appropriate areas and includes clear disclaimers regarding investment advice and independent research.

#### Side Note
The logo animation (pure Flutter) started as a simple pentagon SVG in Inkscape. This was then 'shattered' using `Path -> Fracture` over a hand-drawn grid of contiguous shapes. Using randomised combinations of rotate, move, and opacity, the fragments are 'exploded' and then 'imploded' to re-assemble the pentagon — a visual nod to distilling crypto chaos into 5 clean sides. Nothing special, even crypto apps can have a little bit of dev fun!

### Backend
Deployed on Firebase (`coin-five-prod`) using **Cloud Functions for Firebase (2nd gen)** on the Blaze plan (TypeScript / Node 20), with **Firestore** as the database for short-TTL caching and in-app messaging.

- **API Security:** `COINGECKO_API_KEY` is stored in Google Cloud Secret Manager (`defineSecret`) and never exposed to the client.
- **Endpoints:**
  - `GET /health` — Verifies function health and CoinGecko Pro connectivity via `/ping`.
  - `GET /getTopFive?category=<lens>` — Queries CoinGecko Pro's Solana on-chain endpoints (`trending_pools`, `new_pools`, and `megafilter` with liquidity/volume anti-spam floors) and returns the Top 5 pools for each lens.
  - `GET /quickCheck?address=<solana_or_0x>&network=<optional>` — Validates Solana Base58 mints or EVM `0x...` addresses (auto-detecting EVM networks via `/onchain/search/pools`) and fetches on-chain token metrics, top pools, metadata, and GT score.
  - `GET /getPriceHistory?pool=<pool>&period=hour|day|week|month&network=<network>` — Returns cached OHLCV close-price series for the expandable price chart popup.
  - `GET /getMessages?wallet=<optional>` — Reads active time-delimited Firestore `messages/{messageId}` notices (`startAt <= now <= expiresAt`).
  - `GET /getProPassQuote` & `POST /prepareProPassTx` — Quotes live SOL/SKR Pro Pass pricing from CoinGecko and builds unsigned MWA v2 payment transactions.
  - `GET /getWalletHoldings?wallet=<solana_base58>` — Queries Solana Mainnet RPC (`getBalance` + SPL Token & Token-2022 accounts) for lightweight pre/post-swap balance snapshots.
- **Caching & Cost Control:** Short-TTL Firestore caching amortises CoinGecko API quota across users and keeps mobile latency low.

### Messaging
In-app messaging is supported in two forms:
- **Scheduled notices (Firestore):** Driven by Firestore `messages/{messageId}` entries with `startAt` and `expiresAt` timestamps to show one-time "Notepad" announcements on startup (with persistent **Got it** / **Dismiss** controls).
- **System Wire alerts:** Live on-device Guardrail watch alerts rendered in tabular monospace directly in **Notes & Alerts**.

## Local Development & Build
```bash
# Install dependencies & run tests
flutter pub get
flutter test

# Run Firebase Functions locally
cd functions && npm install && npm run serve

# Build APKs (Solana dApp Store / Play / Dev)
./build.sh
```

## Attribution & Disclaimer
Market and on-chain token data powered by [CoinGecko](https://www.coingecko.com/).

*CoinFive is for informational purposes only and does not constitute financial or investment advice (NFA). Always do your own research (DYOR).*

© 2026 mailmutt.com
