import * as admin from "firebase-admin";
import { defineSecret } from "firebase-functions/params";
import { setGlobalOptions } from "firebase-functions/v2";
import { onRequest } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import {
  Connection,
  PublicKey,
  SystemProgram,
  Transaction,
} from "@solana/web3.js";
import {
  createAssociatedTokenAccountIdempotentInstruction,
  createTransferInstruction,
  getAssociatedTokenAddressSync,
} from "@solana/spl-token";
import { CoinGeckoClient } from "./coingecko";

admin.initializeApp();
setGlobalOptions({ maxInstances: 5 });

const db = admin.firestore();
const coingeckoApiKey = defineSecret("COINGECKO_API_KEY");

const SOLANA_MINT_REGEX = /^[1-9A-HJ-NP-Za-km-z]{32,44}$/;

/** Short-TTL cache durations (ms) to protect CoinGecko quota & Blaze costs. */
const TOP_FIVE_TTL_MS = 90 * 1000; // 90 seconds
const QUICK_CHECK_TTL_MS = 180 * 1000; // 3 minutes

/** Curated Solana RWA & Tokenized Equity/Gold mints (xStocks + Ondo + Paxos). */
const SOLANA_RWA_MINTS = [
  "Xsc9qvGR1efVDFGLrVsmkzv3qi45LTBjeUKSPmx9qEh", // NVDAx (Nvidia xStock)
  "XsoCS1TfEyfFhfvj8EtZ528L3CaKBDBRqRapnBbDF2W", // SPYx (S&P 500 xStock)
  "Xsv9hRk1z5ystj9MhnA7Lq4vjSsLwzL2nxrwmwtD3re", // GLDx (Gold xStock)
  "A1KLoBrKBde8Ty9qtNQUtq3C2ortoC3u7twggz7sEto6", // USDY (Ondo US Treasury Yield)
  "5GgRAEmv8ZxF2PR5hY72Qs5x1bnQ6UK2RbTPoqJ3wSwW", // PAXG (Paxos Gold)
];

/** Canonical High-Liquidity Solana Majors (avoids spoofed fake-BTC pools). */
const SOLANA_MAJORS_MINTS = [
  "So11111111111111111111111111111111111111112", // SOL
  "cbbtcf3aa214zXHbiAZQwf4122FBYbraNdFqgw4iMij", // cbBTC (Coinbase Wrapped BTC)
  "JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN", // JUP
  "4k3Dyjzvzp8eMZWUXbBCjEvwSkkk59S5iCNLY3QrkX6R", // RAY
  "DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263", // BONK
];

interface PoolResource {
  id?: string;
  type?: string;
  attributes?: Record<string, unknown>;
  relationships?: {
    base_token?: { data?: { id?: string } };
    top_pools?: { data?: Array<{ id?: string }> };
  };
}

/** Keeps at most one pool per unique base_token mint (preserving sort order). */
function dedupePoolsByBaseToken(pools: unknown[], limit = 5): unknown[] {
  const seenMints = new Set<string>();
  const out: unknown[] = [];

  for (const item of pools) {
    const pool = item as PoolResource;
    const baseId = pool.relationships?.base_token?.data?.id;
    const key = baseId ?? pool.id ?? String(out.length);
    if (seenMints.has(key)) continue;
    seenMints.add(key);
    out.push(item);
    if (out.length >= limit) break;
  }

  return out;
}

interface CachedDoc<T> {
  payload: T;
  fetchedAt: string;
  expiresAtMs: number;
}

async function readCache<T>(
  collection: string,
  docId: string,
): Promise<CachedDoc<T> | null> {
  try {
    const snap = await db.collection(collection).doc(docId).get();
    if (!snap.exists) return null;
    const data = snap.data() as CachedDoc<T> | undefined;
    if (!data || typeof data.expiresAtMs !== "number") return null;
    if (Date.now() > data.expiresAtMs) return null;
    return data;
  } catch (err) {
    logger.warn("Cache read failed; falling through to live fetch", {
      collection,
      docId,
      err,
    });
    return null;
  }
}

async function writeCache<T>(
  collection: string,
  docId: string,
  payload: T,
  fetchedAt: string,
  ttlMs: number,
): Promise<void> {
  try {
    const expiresAtMs = Date.now() + ttlMs;
    await db
      .collection(collection)
      .doc(docId)
      .set({
        payload,
        fetchedAt,
        expiresAtMs,
        expiresAt: admin.firestore.Timestamp.fromMillis(expiresAtMs),
      });
  } catch (err) {
    logger.warn("Cache write failed (non-fatal)", { collection, docId, err });
  }
}

/**
 * GET /health
 * Verifies the function is running and that COINGECKO_API_KEY is valid via /ping.
 */
export const health = onRequest(
  { secrets: [coingeckoApiKey], cors: true },
  async (_req, res) => {
    try {
      const cg = new CoinGeckoClient(coingeckoApiKey.value());
      const ping = await cg.ping();
      res.status(200).json({
        ok: true,
        coingecko: ping.gecko_says,
        timestamp: new Date().toISOString(),
      });
    } catch (error) {
      logger.error("Health check failed", error);
      res.status(500).json({
        ok: false,
        error: error instanceof Error ? error.message : "Unknown error",
      });
    }
  },
);

/**
 * GET /getTopFive?category=trending|fresh|movers|volume|majors
 * Returns the Top 5 pools for the requested Solana category, backed by a
 * short-TTL Firestore cache (90s) so all users share one CoinGecko call.
 */
export const getTopFive = onRequest(
  { secrets: [coingeckoApiKey], cors: true },
  async (req, res) => {
    const category = String(req.query.category ?? "trending").toLowerCase();
    const bypassCache = req.query.force === "1";

    const supported = new Set([
      "trending",
      "fresh",
      "movers",
      "volume",
      "majors",
      "rwa",
    ]);
    if (!supported.has(category)) {
      res.status(400).json({
        error:
          "Unsupported category. Use: trending, fresh, movers, volume, majors, or rwa.",
      });
      return;
    }

    if (!bypassCache) {
      const hit = await readCache<{ data: unknown[]; included: unknown[] }>(
        "cache_top5",
        category,
      );
      if (hit) {
        res.set("Cache-Control", "public, max-age=30");
        res.status(200).json({
          category,
          count: hit.payload.data.length,
          fetchedAt: hit.fetchedAt,
          cached: true,
          cacheTtlSeconds: Math.round(TOP_FIVE_TTL_MS / 1000),
          data: hit.payload.data,
          included: hit.payload.included,
        });
        return;
      }
    }

    try {
      const cg = new CoinGeckoClient(coingeckoApiKey.value());
      let top5: unknown[] = [];
      let included: unknown[] = [];

      if (category === "rwa" || category === "majors") {
        const mints =
          category === "rwa" ? SOLANA_RWA_MINTS : SOLANA_MAJORS_MINTS;
        const raw = (await cg.getSolanaMultiTokens(mints)) as {
          data?: PoolResource[];
          included?: PoolResource[];
        };
        const tokens = Array.isArray(raw.data) ? raw.data : [];
        const poolById = new Map<string, PoolResource>();
        for (const inc of raw.included ?? []) {
          if (inc.type === "pool" && inc.id) {
            poolById.set(inc.id, inc);
          }
        }
        // Build top 5 primary pools (one per canonical token) and include token
        // objects so the Flutter client extracts token logos seamlessly.
        const multiPools: unknown[] = [];
        for (const tok of tokens) {
          const topPoolId = tok.relationships?.top_pools?.data?.[0]?.id;
          const pool = topPoolId ? poolById.get(topPoolId) : undefined;
          if (pool) {
            multiPools.push(pool);
          }
        }
        top5 = dedupePoolsByBaseToken(multiPools, 5);
        included = tokens;
      } else {
        let raw: unknown;
        switch (category) {
          case "trending":
            raw = await cg.getSolanaTrendingPools("1h");
            break;
          case "fresh":
            raw = await cg.getSolanaMegafilterPools({
              sort: "pool_created_at_desc",
              reserveUsdMin: 10_000,
            });
            break;
          case "movers":
            raw = await cg.getSolanaMegafilterPools({
              sort: "h24_price_change_percentage_desc",
              reserveUsdMin: 25_000,
              volume24hUsdMin: 50_000,
            });
            break;
          case "volume":
            raw = await cg.getSolanaMegafilterPools({
              sort: "h24_volume_usd_desc",
              reserveUsdMin: 25_000,
            });
            break;
        }

        const payload = raw as { data?: unknown[]; included?: unknown[] };
        const rawList = Array.isArray(payload.data) ? payload.data : [];
        top5 = dedupePoolsByBaseToken(rawList, 5);
        included = Array.isArray(payload.included) ? payload.included : [];
      }

      const fetchedAt = new Date().toISOString();

      await writeCache(
        "cache_top5",
        category,
        { data: top5, included },
        fetchedAt,
        TOP_FIVE_TTL_MS,
      );

      res.set("Cache-Control", "public, max-age=30");
      res.status(200).json({
        category,
        count: top5.length,
        fetchedAt,
        cached: false,
        cacheTtlSeconds: Math.round(TOP_FIVE_TTL_MS / 1000),
        data: top5,
        included,
      });
    } catch (error) {
      logger.error("getTopFive failed", { category, error });
      res.status(500).json({
        error: error instanceof Error ? error.message : "Unknown error",
      });
    }
  },
);

const EVM_ADDRESS_REGEX = /^0x[a-fA-F0-9]{40}$/;
const NETWORK_ID_REGEX = /^[a-z0-9_-]{2,32}$/;

/**
 * Extracts the best CoinGecko onchain network ID for an EVM `0x...` token
 * by querying `/onchain/search/pools?query=<address>`.
 */
async function detectEvmNetwork(
  cg: CoinGeckoClient,
  addressLower: string,
): Promise<string | null> {
  const raw = (await cg.searchOnchainPools(addressLower)) as {
    data?: Array<{
      id?: string;
      attributes?: { reserve_in_usd?: string | number };
      relationships?: {
        network?: { data?: { id?: string } };
        base_token?: { data?: { id?: string } };
        quote_token?: { data?: { id?: string } };
      };
    }>;
  };

  const pools = raw.data ?? [];
  let bestNetwork: string | null = null;
  let bestReserve = -1;

  for (const pool of pools) {
    const baseId = (pool.relationships?.base_token?.data?.id ?? "").toLowerCase();
    const quoteId = (pool.relationships?.quote_token?.data?.id ?? "").toLowerCase();
    const matchesAddress =
      baseId.endsWith(`_${addressLower}`) || quoteId.endsWith(`_${addressLower}`);
    if (!matchesAddress && pools.length > 1) continue;

    const netFromRel = pool.relationships?.network?.data?.id;
    const netFromId = pool.id?.includes("_") ? pool.id.split("_")[0] : undefined;
    const net = (netFromRel || netFromId || "").toLowerCase();
    if (!net || !NETWORK_ID_REGEX.test(net)) continue;

    const reserve = Number(pool.attributes?.reserve_in_usd ?? 0) || 0;
    if (bestNetwork === null || reserve > bestReserve) {
      bestNetwork = net;
      bestReserve = reserve;
    }
  }

  return bestNetwork;
}

/**
 * GET /quickCheck?address=<solana_mint_or_0x_address>&network=<optional_network>
 * Fetches onchain token metrics + metadata/GT score for a Solana mint or EVM
 * (`0x...`) token across CoinGecko-supported chains, backed by a 3-minute
 * Firestore cache to protect CoinGecko Analyst quota.
 */
export const quickCheck = onRequest(
  { secrets: [coingeckoApiKey], cors: true },
  async (req, res) => {
    const rawAddress = String(req.query.address ?? "").trim();
    const networkHint = String(req.query.network ?? "").trim().toLowerCase();

    const isSolana = SOLANA_MINT_REGEX.test(rawAddress);
    const isEvm = EVM_ADDRESS_REGEX.test(rawAddress);

    if (!isSolana && !isEvm) {
      res.status(400).json({
        error: "Invalid token address. Expected a Solana Base58 mint or EVM 0x address.",
      });
      return;
    }

    const address = isEvm ? rawAddress.toLowerCase() : rawAddress;
    const initialNetwork = isSolana
      ? "solana"
      : NETWORK_ID_REGEX.test(networkHint) && networkHint !== "solana"
        ? networkHint
        : "";

    const cacheKey = initialNetwork
      ? (initialNetwork === "solana" ? address : `${initialNetwork}_${address}`)
      : `evm_${address}`;

    const hit = await readCache<{
      network: string;
      token: unknown;
      info: unknown;
    }>("cache_token", cacheKey);
    if (hit) {
      res.set("Cache-Control", "public, max-age=60");
      res.status(200).json({
        address,
        network: hit.payload.network || initialNetwork || "solana",
        fetchedAt: hit.fetchedAt,
        cached: true,
        cacheTtlSeconds: Math.round(QUICK_CHECK_TTL_MS / 1000),
        token: hit.payload.token,
        info: hit.payload.info,
      });
      return;
    }

    try {
      const cg = new CoinGeckoClient(coingeckoApiKey.value());
      let resolvedNetwork = initialNetwork;

      if (isEvm && !resolvedNetwork) {
        resolvedNetwork = (await detectEvmNetwork(cg, address)) ?? "";
        if (!resolvedNetwork) {
          res.status(404).json({
            error: "No active on-chain pool found for this 0x address on CoinGecko.",
          });
          return;
        }
      }

      const [token, info] = await Promise.all([
        cg.getTokenOnNetwork(resolvedNetwork, address),
        cg.getTokenInfoOnNetwork(resolvedNetwork, address).catch(() => null),
      ]);
      const fetchedAt = new Date().toISOString();

      await writeCache(
        "cache_token",
        cacheKey,
        { network: resolvedNetwork, token, info },
        fetchedAt,
        QUICK_CHECK_TTL_MS,
      );

      res.set("Cache-Control", "public, max-age=60");
      res.status(200).json({
        address,
        network: resolvedNetwork,
        fetchedAt,
        cached: false,
        cacheTtlSeconds: Math.round(QUICK_CHECK_TTL_MS / 1000),
        token,
        info,
      });
    } catch (error) {
      logger.error("quickCheck failed", { address, networkHint, error });
      res.status(500).json({
        error: error instanceof Error ? error.message : "Unknown error",
      });
    }
  },
);

/**
 * GET /getPriceHistory?pool=<pool_address>&period=hour|day|week|month&network=solana
 * Returns simplified close-price series [timestampSec, closeUsd] backed by
 * short-TTL Firestore caching for the expandable Home price chart popup.
 */
export const getPriceHistory = onRequest(
  { secrets: [coingeckoApiKey], cors: true },
  async (req, res) => {
    const rawPool = String(req.query.pool ?? "").trim();
    const period = String(req.query.period ?? "day").toLowerCase();
    const rawNetwork = String(req.query.network ?? "solana").trim().toLowerCase();
    const network = NETWORK_ID_REGEX.test(rawNetwork) ? rawNetwork : "solana";

    const isSolanaPool = SOLANA_MINT_REGEX.test(rawPool);
    const isEvmPool = EVM_ADDRESS_REGEX.test(rawPool);
    if (!isSolanaPool && !isEvmPool) {
      res.status(400).json({ error: "Invalid pool address." });
      return;
    }
    const pool = isEvmPool ? rawPool.toLowerCase() : rawPool;

    const configMap: Record<
      string,
      {
        timeframe: "minute" | "hour" | "day";
        aggregate: number;
        limit: number;
        ttlMs: number;
      }
    > = {
      hour: { timeframe: "minute", aggregate: 5, limit: 12, ttlMs: 120_000 },
      day: { timeframe: "hour", aggregate: 1, limit: 24, ttlMs: 300_000 },
      week: { timeframe: "hour", aggregate: 4, limit: 42, ttlMs: 600_000 },
      month: { timeframe: "day", aggregate: 1, limit: 30, ttlMs: 900_000 },
    };

    const cfg = configMap[period];
    if (!cfg) {
      res.status(400).json({
        error: "Unsupported period. Use: hour, day, week, or month.",
      });
      return;
    }

    const cacheId = network === "solana"
      ? `${pool}_${period}`
      : `${network}_${pool}_${period}`;
    const hit = await readCache<{ points: Array<[number, number]> }>(
      "cache_ohlcv",
      cacheId,
    );
    if (hit) {
      res.set("Cache-Control", "public, max-age=60");
      res.status(200).json({
        pool,
        network,
        period,
        fetchedAt: hit.fetchedAt,
        cached: true,
        points: hit.payload.points,
      });
      return;
    }

    try {
      const cg = new CoinGeckoClient(coingeckoApiKey.value());
      const raw = (await cg.getPoolOhlcvOnNetwork(network, pool, cfg.timeframe, {
        aggregate: cfg.aggregate,
        limit: cfg.limit,
      })) as {
        data?: { attributes?: { ohlcv_list?: number[][] } };
      };

      const candles = raw.data?.attributes?.ohlcv_list ?? [];
      // CoinGecko returns newest-first; sort ascending by timestamp and take [ts, close]
      const points: Array<[number, number]> = candles
        .filter((c) => Array.isArray(c) && c.length >= 5)
        .map((c): [number, number] => [Number(c[0]), Number(c[4])])
        .sort((a, b) => a[0] - b[0]);

      const fetchedAt = new Date().toISOString();
      await writeCache(
        "cache_ohlcv",
        cacheId,
        { points },
        fetchedAt,
        cfg.ttlMs,
      );

      res.set("Cache-Control", "public, max-age=60");
      res.status(200).json({
        pool,
        network,
        period,
        fetchedAt,
        cached: false,
        points,
      });
    } catch (error) {
      logger.error("getPriceHistory failed", { pool, network, period, error });
      res.status(500).json({
        error: error instanceof Error ? error.message : "Unknown error",
      });
    }
  },
);

const SOL_MINT = "So11111111111111111111111111111111111111112";
const SKR_MINT = "SKRbvo6Gf7GondiT3BbTfuRDPqLWei4j2Qy2NPGZhW3";
const SKR_DECIMALS = 6;
const SOLANA_MAINNET_RPC = "https://api.mainnet-beta.solana.com";

function toIsoDate(value: unknown): string | null {
  if (!value) return null;
  if (typeof value === "string") {
    const d = new Date(value);
    return Number.isNaN(d.getTime()) ? null : d.toISOString();
  }
  if (
    typeof value === "object" &&
    value !== null &&
    "toDate" in value &&
    typeof (value as { toDate: () => Date }).toDate === "function"
  ) {
    return (value as { toDate: () => Date }).toDate().toISOString();
  }
  return null;
}

/**
 * GET /getMessages?wallet=<optional_base58>
 * Reads active time-delimited notices from Firestore `messages/{messageId}`
 * matching the DDBD schema (`startAt`, `expiresAt`, `targetWallet`, `text`, `type`).
 */
export const getMessages = onRequest({ cors: true }, async (req, res) => {
  const wallet = String(req.query.wallet ?? "").trim();
  const now = new Date();
  const nowTs = admin.firestore.Timestamp.fromDate(now);

  try {
    // Single inequality filter avoids requiring a manual composite index;
    // we filter `startAt <= now` and `targetWallet` in memory.
    const snap = await db
      .collection("messages")
      .where("expiresAt", ">=", nowTs)
      .get();

    const messages = snap.docs
      .map((doc) => {
        const d = doc.data();
        const startIso = toIsoDate(d.startAt);
        const expiresIso = toIsoDate(d.expiresAt);
        const createdIso = toIsoDate(d.createdAt) ?? startIso ?? now.toISOString();
        const targetWallet =
          typeof d.targetWallet === "string" && d.targetWallet.trim().length > 0
            ? d.targetWallet.trim()
            : null;
        const typeStr = String(d.type ?? "main").toLowerCase();
        const text = String(d.text ?? d.body ?? "").trim();
        const title = String(
          d.title ?? (typeStr === "main" ? "Quick Note from CoinFive" : "COINFIVE SYSTEM"),
        );

        return {
          id: doc.id,
          type: typeStr,
          kind: typeStr === "main" ? "notepad" : "system",
          title,
          body: text,
          text,
          targetWallet,
          startAt: startIso,
          startsAt: startIso,
          expiresAt: expiresIso,
          createdAt: createdIso,
          showOnceOnStartup: typeStr === "main",
          sourceLabel:
            typeStr === "main" ? "CoinFive Desk · Shown once" : "CoinFive System",
        };
      })
      .filter((m) => {
        if (!m.text) return false;
        if (m.startAt && new Date(m.startAt) > now) return false;
        if (m.expiresAt && new Date(m.expiresAt) < now) return false;
        if (m.targetWallet && m.targetWallet !== wallet) return false;
        return true;
      })
      .sort((a, b) => b.createdAt.localeCompare(a.createdAt));

    res.set("Cache-Control", "public, max-age=30");
    res.status(200).json({
      count: messages.length,
      fetchedAt: now.toISOString(),
      messages,
    });
  } catch (error) {
    logger.error("getMessages failed", error);
    res.status(500).json({
      error: error instanceof Error ? error.message : "Unknown error",
    });
  }
});

async function loadProPassPricing(apiKey: string): Promise<{
  solPriceUsd: number;
  skrPriceUsd: number;
  price30dUsd: number;
  price7dUsd: number;
  treasuryWallet: string | null;
}> {
  // Optional Firestore config overrides (`config/pro_pass`)
  let price30dUsd = 3.99;
  let price7dUsd = 1.49;
  let treasuryWallet: string | null = null;
  try {
    const cfgSnap = await db.collection("config").doc("pro_pass").get();
    if (cfgSnap.exists) {
      const d = cfgSnap.data() ?? {};
      if (typeof d.price30dUsd === "number" && d.price30dUsd > 0) {
        price30dUsd = d.price30dUsd;
      }
      if (typeof d.price7dUsd === "number" && d.price7dUsd > 0) {
        price7dUsd = d.price7dUsd;
      }
      if (
        typeof d.treasuryWallet === "string" &&
        SOLANA_MINT_REGEX.test(d.treasuryWallet.trim())
      ) {
        treasuryWallet = d.treasuryWallet.trim();
      }
    }
  } catch (err) {
    logger.warn("Reading config/pro_pass failed; using defaults", err);
  }

  // Cached SOL & SKR USD prices (2-minute TTL)
  const hit = await readCache<{ solPriceUsd: number; skrPriceUsd: number }>(
    "cache_propass_prices",
    "latest",
  );
  if (hit) {
    return {
      ...hit.payload,
      price30dUsd,
      price7dUsd,
      treasuryWallet,
    };
  }

  const cg = new CoinGeckoClient(apiKey);
  const prices = await cg.getSolanaTokenPricesUsd([SOL_MINT, SKR_MINT]);
  const solPriceUsd = prices[SOL_MINT] ?? 150;
  const skrPriceUsd = prices[SKR_MINT] ?? 0.05;

  await writeCache(
    "cache_propass_prices",
    "latest",
    { solPriceUsd, skrPriceUsd },
    new Date().toISOString(),
    120_000,
  );

  return { solPriceUsd, skrPriceUsd, price30dUsd, price7dUsd, treasuryWallet };
}

/**
 * GET /getProPassQuote?plan=30d|7d
 * Returns live CoinGecko-derived SOL and SKR amounts for the Pro Pass.
 */
export const getProPassQuote = onRequest(
  { secrets: [coingeckoApiKey], cors: true },
  async (req, res) => {
    const plan = String(req.query.plan ?? "30d").toLowerCase() === "7d"
      ? "7d"
      : "30d";
    try {
      const pricing = await loadProPassPricing(coingeckoApiKey.value());
      const usdPrice = plan === "7d" ? pricing.price7dUsd : pricing.price30dUsd;
      const solAmount = Number((usdPrice / pricing.solPriceUsd).toFixed(5));
      const skrAmount = Number((usdPrice / pricing.skrPriceUsd).toFixed(2));

      res.status(200).json({
        plan,
        usdPrice,
        solPriceUsd: pricing.solPriceUsd,
        skrPriceUsd: pricing.skrPriceUsd,
        solAmount,
        skrAmount,
        skrMint: SKR_MINT,
        treasuryConfigured: pricing.treasuryWallet !== null,
        fetchedAt: new Date().toISOString(),
      });
    } catch (error) {
      logger.error("getProPassQuote failed", error);
      res.status(500).json({
        error: error instanceof Error ? error.message : "Unknown error",
      });
    }
  },
);

/**
 * POST /prepareProPassTx
 * Builds an unsigned Solana mainnet transaction (SOL transfer or SKR SPL token
 * transfer) ready for Mobile Wallet Adapter `signAndSendTransactions`.
 */
export const prepareProPassTx = onRequest(
  { secrets: [coingeckoApiKey], cors: true },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({ error: "Use POST." });
      return;
    }

    const body = (req.body ?? {}) as {
      payer?: string;
      currency?: string;
      plan?: string;
    };
    const payerStr = String(body.payer ?? "").trim();
    const currency = String(body.currency ?? "SKR").toUpperCase() === "SOL"
      ? "SOL"
      : "SKR";
    const plan = String(body.plan ?? "30d").toLowerCase() === "7d"
      ? "7d"
      : "30d";

    if (!SOLANA_MINT_REGEX.test(payerStr)) {
      res.status(400).json({ error: "Valid payer Solana address required." });
      return;
    }

    try {
      const pricing = await loadProPassPricing(coingeckoApiKey.value());
      const usdPrice = plan === "7d" ? pricing.price7dUsd : pricing.price30dUsd;
      const recipientStr = pricing.treasuryWallet ?? payerStr;
      const isSelfTest = pricing.treasuryWallet === null;

      const payerPubkey = new PublicKey(payerStr);
      const recipientPubkey = new PublicKey(recipientStr);
      const connection = new Connection(SOLANA_MAINNET_RPC, "confirmed");
      const { blockhash, lastValidBlockHeight } =
        await connection.getLatestBlockhash("confirmed");

      const tx = new Transaction({
        feePayer: payerPubkey,
        recentBlockhash: blockhash,
      });

      let amountNative = 0;

      if (currency === "SOL") {
        amountNative = Number((usdPrice / pricing.solPriceUsd).toFixed(5));
        const lamports = Math.max(1000, Math.round(amountNative * 1_000_000_000));
        tx.add(
          SystemProgram.transfer({
            fromPubkey: payerPubkey,
            toPubkey: recipientPubkey,
            lamports,
          }),
        );
      } else {
        amountNative = Number((usdPrice / pricing.skrPriceUsd).toFixed(2));
        const rawUnits = BigInt(
          Math.max(1, Math.round(amountNative * 10 ** SKR_DECIMALS)),
        );
        const skrMintPubkey = new PublicKey(SKR_MINT);
        const fromAta = getAssociatedTokenAddressSync(skrMintPubkey, payerPubkey);
        const toAta = getAssociatedTokenAddressSync(
          skrMintPubkey,
          recipientPubkey,
        );
        if (!isSelfTest) {
          tx.add(
            createAssociatedTokenAccountIdempotentInstruction(
              payerPubkey,
              toAta,
              recipientPubkey,
              skrMintPubkey,
            ),
          );
        }
        tx.add(
          createTransferInstruction(fromAta, toAta, payerPubkey, rawUnits),
        );
      }

      const txBase64 = tx
        .serialize({ requireAllSignatures: false, verifySignatures: false })
        .toString("base64");

      res.status(200).json({
        txBase64,
        currency,
        plan,
        usdPrice,
        amountNative,
        recipient: recipientStr,
        isSelfTest,
        lastValidBlockHeight,
      });
    } catch (error) {
      logger.error("prepareProPassTx failed", error);
      res.status(500).json({
        error: error instanceof Error ? error.message : "Unknown error",
      });
    }
  },
);

const SPL_TOKEN_PROGRAM_ID = new PublicKey(
  "TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA",
);
const TOKEN_2022_PROGRAM_ID = new PublicKey(
  "TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb",
);

/**
 * GET /getWalletHoldings?wallet=<solana_base58>
 * Returns a lightweight snapshot of native SOL + SPL / Token-2022 balances
 * for the given public address so CoinFive can diff pre/post-swap holdings
 * without ever touching private keys.
 */
export const getWalletHoldings = onRequest({ cors: true }, async (req, res) => {
  const wallet = String(req.query.wallet ?? "").trim();
  if (!SOLANA_MINT_REGEX.test(wallet)) {
    res.status(400).json({ error: "Invalid Solana wallet address." });
    return;
  }

  try {
    const owner = new PublicKey(wallet);
    const connection = new Connection(SOLANA_MAINNET_RPC, "confirmed");

    const [lamports, splAccounts, token2022Accounts] = await Promise.all([
      connection.getBalance(owner, "confirmed"),
      connection
        .getParsedTokenAccountsByOwner(owner, {
          programId: SPL_TOKEN_PROGRAM_ID,
        })
        .catch(() => ({ value: [] })),
      connection
        .getParsedTokenAccountsByOwner(owner, {
          programId: TOKEN_2022_PROGRAM_ID,
        })
        .catch(() => ({ value: [] })),
    ]);

    const holdings: Record<string, { amount: number; decimals: number }> = {};

    const solAmount = lamports / 1e9;
    if (solAmount > 0) {
      holdings[SOL_MINT] = { amount: solAmount, decimals: 9 };
    }

    const allTokenAccounts = [
      ...splAccounts.value,
      ...token2022Accounts.value,
    ];

    for (const acc of allTokenAccounts) {
      const parsed = acc.account.data.parsed as
        | {
            info?: {
              mint?: string;
              tokenAmount?: { uiAmount?: number | null; decimals?: number };
            };
          }
        | undefined;
      const mint = parsed?.info?.mint;
      const uiAmount = parsed?.info?.tokenAmount?.uiAmount ?? 0;
      const decimals = parsed?.info?.tokenAmount?.decimals ?? 0;
      if (!mint || !Number.isFinite(uiAmount) || uiAmount <= 0) continue;

      if (holdings[mint]) {
        holdings[mint].amount += uiAmount;
      } else {
        holdings[mint] = { amount: uiAmount, decimals };
      }
    }

    res.set("Cache-Control", "no-store");
    res.status(200).json({
      wallet,
      capturedAt: new Date().toISOString(),
      holdings,
    });
  } catch (error) {
    logger.error("getWalletHoldings failed", { wallet, error });
    res.status(500).json({
      error: error instanceof Error ? error.message : "Unknown error",
    });
  }
});

const USDC_MINT = "EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v";
const JUPITER_SWAP_BASE = "https://api.jup.ag/swap/v1";

/**
 * POST /prepareJupiterSwap
 * Supports both Buy and Sell via Jupiter Swap API v1:
 *   Buy  (default): { payer, side?: "buy", outputMint, payCurrency: "SOL" | "USDC", amountUsd, slippageBps? }
 *   Sell          : { payer, side: "sell", inputMint, receiveCurrency?: "SOL" | "USDC", sellPct?: 1..100, tokenAmount?: number, slippageBps? }
 * Returns a base64 unsigned VersionedTransaction ready for Seeker MWA
 * `signAndSendTransactions` using the exact connected wallet.
 */
export const prepareJupiterSwap = onRequest(
  { secrets: [coingeckoApiKey], cors: true },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({ error: "Use POST." });
      return;
    }

    const body = (req.body ?? {}) as Record<string, unknown>;
    const payer = String(body.payer ?? "").trim();
    const side = String(body.side ?? "buy").toLowerCase() === "sell"
      ? "sell"
      : "buy";
    const slippageBps = Math.min(
      Math.max(Math.round(Number(body.slippageBps ?? 150) || 150), 10),
      1500,
    );

    if (!SOLANA_MINT_REGEX.test(payer)) {
      res.status(400).json({ error: "Valid Solana wallet address required." });
      return;
    }

    if (side === "sell") {
      const inputMint = String(body.inputMint ?? body.tokenMint ?? "").trim();
      const receiveCurrency =
        String(body.receiveCurrency ?? body.payCurrency ?? "SOL").toUpperCase() ===
        "USDC"
          ? "USDC"
          : "SOL";
      const outputMint = receiveCurrency === "USDC" ? USDC_MINT : SOL_MINT;
      const sellPctRaw = body.sellPct != null ? Number(body.sellPct) : null;
      const tokenAmountRaw =
        body.tokenAmount != null ? Number(body.tokenAmount) : null;

      if (!SOLANA_MINT_REGEX.test(inputMint)) {
        res.status(400).json({ error: "Valid Solana token mint required to sell." });
        return;
      }
      if (inputMint === outputMint) {
        res.status(400).json({
          error: `Token and receive currency are both ${receiveCurrency}. Switch receive currency.`,
        });
        return;
      }

      const sellPct =
        sellPctRaw != null && Number.isFinite(sellPctRaw)
          ? Math.min(Math.max(sellPctRaw, 1), 100)
          : null;
      const explicitUiAmount =
        tokenAmountRaw != null &&
        Number.isFinite(tokenAmountRaw) &&
        tokenAmountRaw > 0
          ? tokenAmountRaw
          : null;

      if (sellPct === null && explicitUiAmount === null) {
        res.status(400).json({
          error: "Specify a sell percentage (1-100) or positive token amount.",
        });
        return;
      }

      try {
        const owner = new PublicKey(payer);
        const connection = new Connection(SOLANA_MAINNET_RPC, "confirmed");

        let totalRaw = 0n;
        let decimals = 0;

        if (inputMint === SOL_MINT) {
          const lamports = await connection.getBalance(owner, "confirmed");
          // Reserve 0.005 SOL for network + priority fees so the tx can land.
          const feeReserve = 5_000_000;
          const spendable = Math.max(0, lamports - feeReserve);
          totalRaw = BigInt(spendable);
          decimals = 9;
        } else {
          const mintPubkey = new PublicKey(inputMint);
          const [splAccounts, token2022Accounts] = await Promise.all([
            connection
              .getParsedTokenAccountsByOwner(owner, {
                mint: mintPubkey,
              })
              .catch(() => ({ value: [] })),
            connection
              .getParsedTokenAccountsByOwner(owner, {
                programId: TOKEN_2022_PROGRAM_ID,
              })
              .catch(() => ({ value: [] })),
          ]);

          const seenPubkeys = new Set<string>();
          const matchingAccounts = [
            ...splAccounts.value,
            ...token2022Accounts.value,
          ];

          for (const acc of matchingAccounts) {
            const key = acc.pubkey.toBase58();
            if (seenPubkeys.has(key)) continue;
            seenPubkeys.add(key);

            const parsed = acc.account.data.parsed as
              | {
                  info?: {
                    mint?: string;
                    tokenAmount?: { amount?: string; decimals?: number };
                  };
                }
              | undefined;
            if (parsed?.info?.mint !== inputMint) continue;
            const rawStr = parsed?.info?.tokenAmount?.amount ?? "0";
            const accDecimals = parsed?.info?.tokenAmount?.decimals ?? 0;
            try {
              const rawVal = BigInt(rawStr);
              if (rawVal > 0n) {
                totalRaw += rawVal;
                decimals = accDecimals;
              }
            } catch {
              // Ignore unparseable amount
            }
          }
        }

        if (totalRaw <= 0n) {
          res.status(400).json({
            error: "No balance of this token found in your connected wallet.",
          });
          return;
        }

        let amountAtomic: bigint;
        if (sellPct !== null) {
          if (sellPct >= 100) {
            amountAtomic = totalRaw;
          } else {
            const bps = BigInt(Math.round(sellPct * 100));
            amountAtomic = (totalRaw * bps) / 10000n;
          }
        } else {
          const factor = 10 ** decimals;
          const computed = BigInt(Math.floor(explicitUiAmount! * factor));
          amountAtomic = computed > totalRaw ? totalRaw : computed;
        }

        if (amountAtomic <= 0n) {
          res.status(400).json({
            error: "Sell amount is too small after rounding.",
          });
          return;
        }

        const quoteUrl = new URL(`${JUPITER_SWAP_BASE}/quote`);
        quoteUrl.searchParams.set("inputMint", inputMint);
        quoteUrl.searchParams.set("outputMint", outputMint);
        quoteUrl.searchParams.set("amount", amountAtomic.toString());
        quoteUrl.searchParams.set("slippageBps", String(slippageBps));

        const quoteRes = await fetch(quoteUrl.toString(), {
          method: "GET",
          headers: { accept: "application/json" },
        });

        if (!quoteRes.ok) {
          const errText = await quoteRes.text().catch(() => "");
          logger.warn("Jupiter sell quote failed", {
            status: quoteRes.status,
            inputMint,
            outputMint,
            errText: errText.slice(0, 200),
          });
          res.status(400).json({
            error:
              quoteRes.status === 400
                ? "No Jupiter liquidity route found to sell this token/amount."
                : `Jupiter quote unavailable (${quoteRes.status}). Try Open jup.ag.`,
          });
          return;
        }

        const quoteResponse = (await quoteRes.json()) as {
          outAmount?: string;
          priceImpactPct?: string;
        };

        const swapRes = await fetch(`${JUPITER_SWAP_BASE}/swap`, {
          method: "POST",
          headers: {
            "content-type": "application/json",
            accept: "application/json",
          },
          body: JSON.stringify({
            quoteResponse,
            userPublicKey: payer,
            wrapAndUnwrapSol: true,
            dynamicComputeUnitLimit: true,
            prioritizationFeeLamports: "auto",
          }),
        });

        if (!swapRes.ok) {
          const errText = await swapRes.text().catch(() => "");
          logger.warn("Jupiter sell swap build failed", {
            status: swapRes.status,
            inputMint,
            errText: errText.slice(0, 200),
          });
          res.status(502).json({
            error: `Jupiter could not build sell transaction (${swapRes.status}).`,
          });
          return;
        }

        const swapData = (await swapRes.json()) as {
          swapTransaction?: string;
          lastValidBlockHeight?: number;
        };

        if (!swapData.swapTransaction) {
          res.status(502).json({
            error: "Jupiter returned an empty sell transaction.",
          });
          return;
        }

        const sellUiAmount = Number(amountAtomic) / 10 ** decimals;
        const outRaw = Number(quoteResponse.outAmount ?? "0");
        const receiveDecimals = receiveCurrency === "USDC" ? 6 : 9;
        const receiveAmount =
          Number.isFinite(outRaw) && outRaw > 0
            ? outRaw / 10 ** receiveDecimals
            : 0;

        let estimatedUsd = receiveAmount;
        if (receiveCurrency === "SOL") {
          const pricing = await loadProPassPricing(coingeckoApiKey.value());
          const solPriceUsd = pricing.solPriceUsd > 0 ? pricing.solPriceUsd : 150;
          estimatedUsd = receiveAmount * solPriceUsd;
        }

        res.set("Cache-Control", "no-store");
        res.status(200).json({
          txBase64: swapData.swapTransaction,
          side: "sell",
          inputMint,
          outputMint,
          payCurrency: receiveCurrency,
          receiveCurrency,
          payAmount: Number(sellUiAmount.toFixed(6)),
          receiveAmount: Number(
            receiveAmount.toFixed(receiveCurrency === "USDC" ? 2 : 6),
          ),
          amountUsd: Number(estimatedUsd.toFixed(2)),
          outAmountRaw: quoteResponse.outAmount ?? "0",
          priceImpactPct: Number(quoteResponse.priceImpactPct ?? 0) || 0,
          lastValidBlockHeight: swapData.lastValidBlockHeight ?? null,
        });
      } catch (error) {
        logger.error("prepareJupiterSwap (sell) failed", { inputMint, error });
        res.status(500).json({
          error: error instanceof Error ? error.message : "Unknown error",
        });
      }
      return;
    }

    const outputMint = String(body.outputMint ?? "").trim();
    const payCurrency = String(body.payCurrency ?? "SOL").toUpperCase() === "USDC"
      ? "USDC"
      : "SOL";
    const amountUsd = Number(body.amountUsd ?? 0);

    if (!SOLANA_MINT_REGEX.test(outputMint)) {
      res.status(400).json({ error: "Valid Solana output token mint required." });
      return;
    }
    if (!Number.isFinite(amountUsd) || amountUsd <= 0 || amountUsd > 50000) {
      res.status(400).json({ error: "Enter a valid positive USD swap amount." });
      return;
    }

    const inputMint = payCurrency === "USDC" ? USDC_MINT : SOL_MINT;
    if (inputMint === outputMint) {
      res.status(400).json({
        error: `Input and output token are both ${payCurrency}. Switch pay currency.`,
      });
      return;
    }

    try {
      let payAmount = amountUsd;
      let amountAtomic = 0;

      if (payCurrency === "USDC") {
        amountAtomic = Math.max(10_000, Math.round(amountUsd * 1e6));
      } else {
        const pricing = await loadProPassPricing(coingeckoApiKey.value());
        const solPriceUsd = pricing.solPriceUsd > 0 ? pricing.solPriceUsd : 150;
        payAmount = amountUsd / solPriceUsd;
        amountAtomic = Math.max(100_000, Math.round(payAmount * 1e9));
      }

      const quoteUrl = new URL(`${JUPITER_SWAP_BASE}/quote`);
      quoteUrl.searchParams.set("inputMint", inputMint);
      quoteUrl.searchParams.set("outputMint", outputMint);
      quoteUrl.searchParams.set("amount", String(amountAtomic));
      quoteUrl.searchParams.set("slippageBps", String(slippageBps));

      const quoteRes = await fetch(quoteUrl.toString(), {
        method: "GET",
        headers: { accept: "application/json" },
      });

      if (!quoteRes.ok) {
        const errText = await quoteRes.text().catch(() => "");
        logger.warn("Jupiter quote failed", {
          status: quoteRes.status,
          outputMint,
          errText: errText.slice(0, 200),
        });
        res.status(400).json({
          error:
            quoteRes.status === 400
              ? "No Jupiter liquidity route found for this token/amount."
              : `Jupiter quote unavailable (${quoteRes.status}). Try Open jup.ag.`,
        });
        return;
      }

      const quoteResponse = (await quoteRes.json()) as {
        outAmount?: string;
        priceImpactPct?: string;
      };

      const swapRes = await fetch(`${JUPITER_SWAP_BASE}/swap`, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          accept: "application/json",
        },
        body: JSON.stringify({
          quoteResponse,
          userPublicKey: payer,
          wrapAndUnwrapSol: true,
          dynamicComputeUnitLimit: true,
          prioritizationFeeLamports: "auto",
        }),
      });

      if (!swapRes.ok) {
        const errText = await swapRes.text().catch(() => "");
        logger.warn("Jupiter swap build failed", {
          status: swapRes.status,
          outputMint,
          errText: errText.slice(0, 200),
        });
        res.status(502).json({
          error: `Jupiter could not build swap transaction (${swapRes.status}).`,
        });
        return;
      }

      const swapData = (await swapRes.json()) as {
        swapTransaction?: string;
        lastValidBlockHeight?: number;
      };

      if (!swapData.swapTransaction) {
        res.status(502).json({
          error: "Jupiter returned an empty swap transaction.",
        });
        return;
      }

      res.set("Cache-Control", "no-store");
      res.status(200).json({
        txBase64: swapData.swapTransaction,
        side: "buy",
        inputMint,
        outputMint,
        payCurrency,
        payAmount: Number(payAmount.toFixed(payCurrency === "USDC" ? 2 : 6)),
        amountUsd,
        outAmountRaw: quoteResponse.outAmount ?? "0",
        priceImpactPct: Number(quoteResponse.priceImpactPct ?? 0) || 0,
        lastValidBlockHeight: swapData.lastValidBlockHeight ?? null,
      });
    } catch (error) {
      logger.error("prepareJupiterSwap failed", { outputMint, error });
      res.status(500).json({
        error: error instanceof Error ? error.message : "Unknown error",
      });
    }
  },
);
