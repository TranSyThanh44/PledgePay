# PledgePay

> Built with Arc Studio - money-powered apps in minutes

This is the **project memory** - what Arc Studio remembers about building this app. It helps future agents (or humans) understand and extend the project.

---

## What This App Does

PledgePay (Vietnamese UI; contract is named ViCoc): USDC escrow for small trades (Facebook/Telegram sales). Buyer funds a deal, seller ships, buyer confirms receipt and funds release. UI is Vietnamese. Idea source: github.com/CT559/build-app-tienich (a Vietnamese build-on-Arc guide series; its method is spec first, logic before polish).

## Deployed contracts

- `ViCoc` on Arc Testnet: `0xeeacb26128afbba47f54304599e82643b40a9f45` (read in the app from `VITE_VICOC_ADDRESS`). Constructor: USDC `0x3600000000000000000000000000000000000000`, arbiter = platform deployer wallet `0x5B12Ce46C7194aD57d143bC22847224047b1Ef42`.
- The arbiter is a shared platform wallet nobody can act as, so disputes in practice end by the 30-day 50/50 split. To get a real arbiter, redeploy with your own wallet as `arbiter_`.
- Money rules: windows chosen by buyer (ship 1h-30d, confirm 1h-30d); `markShipped` reverts after the ship deadline; failed payouts (blocked address) are credited to `claimable` and withdrawn via `claim`.

## Tech Stack

- Frontend: React 18, Vite, TypeScript, Tailwind CSS
- Web3: wagmi v2, viem v2, ConnectKit
- Contracts: Solidity 0.8.28 + Foundry. Sources in `contracts/`, unit tests in `contracts/test/*.t.sol`. Build with `bun run contracts:build` (`forge build`), test with `bun run contracts:test` (`forge test`).
- Wallet: injected (MetaMask, etc.)
- Chain: Arc Testnet (Chain ID: 5042002, imported from `viem/chains`)
- Token: USDC (6 decimals) (Address: 0x3600000000000000000000000000000000000000, Chain: Arc Testnet)
- Toasts: Sonner

## Key Files

- `src/App.tsx` - Main application logic
- `src/components/` - UI components
- `src/config.ts` - wagmi config (chains, connectors, transports)

## Share links

- Starter apps already ship `getShareBase`, `buildShareLink` and `installShareSync` in `src/lib/share.ts`; import them instead of rewriting them.
- Keep shareable state in the URL path or query, not in the `#fragment`.
- Never put a secret (private key, claim secret, seed phrase, session token, API key) in the URL path or query, encoded or not: every in-app path and query is mirrored to the visitor's studio.arc.io address bar and browser history and reaches servers. A bearer claim secret goes only in the `#fragment` appended to the share link (`` `${await buildShareLink('/claim')}#${secret}` ``) and is read from `location.hash` on load. A link to the app's own share URL shown inside the app must be copy-only or open in a new tab with `target="_blank" rel="noopener noreferrer"`.
- Build every link a user copies or sends with `buildShareLink()` from `src/lib/share.ts`.
- Keep the `installShareSync()` call in `src/main.tsx` when editing it; it keeps the Studio address bar in step with in-app navigation.
- Navigate inside the app with relative links.

## To Run

```bash
bun install
bun run dev
```
