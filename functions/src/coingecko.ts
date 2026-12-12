const CG_PRO_BASE_URL = "https://pro-api.coingecko.com/api/v3";

export class CoinGeckoClient {
  constructor(private readonly apiKey: string) {
    if (!apiKey || apiKey.trim().length === 0) {
      throw new Error("COINGECKO_API_KEY is not configured.");
    }
  }

  private async get<T>(
    path: string,
    params?: Record<string, string | number | undefined>,
  ): Promise<T> {
    const url = new URL(`${CG_PRO_BASE_URL}${path}`);
    if (params) {
      for (const [key, value] of Object.entries(params)) {
        if (value !== undefined) {
          url.searchParams.set(key, String(value));
        }
      }
    }

    const response = await fetch(url.toString(), {
      method: "GET",
      headers: {
        "accept": "application/json",
        "x-cg-pro-api-key": this.apiKey,
      },
    });

    if (!response.ok) {
      const body = await response.text().catch(() => "");
      throw new Error(
        `CoinGecko API error ${response.status} on ${path}: ${body.slice(0, 300)}`,
      );
    }

    return (await response.json()) as T;
  }

  /** Verifies API key connectivity without leaking the key. */
  async ping(): Promise<{ gecko_says: string }> {
    return this.get<{ gecko_says: string }>("/ping");
  }

  /** Hot pools currently trending on Solana. */
  async getSolanaTrendingPools(
    duration: "5m" | "1h" | "6h" | "24h" = "1h",
  ): Promise<unknown> {
    return this.get("/onchain/networks/solana/trending_pools", {
      include: "base_token,quote_token,dex",
      duration,
    });
  }

  /** Newly created pools on Solana. */
  async getSolanaNewPools(): Promise<unknown> {
    return this.get("/onchain/networks/solana/new_pools", {
      include: "base_token,quote_token,dex",
    });
  }

  /**
   * Pools Megafilter — ideal for Top Movers, filtered Fresh Pools,
   * and min-liquidity anti-spam filtering on Solana.
   */
  async getSolanaMegafilterPools(options: {
    sort?: string;
    reserveUsdMin?: number;
    volume24hUsdMin?: number;
    poolAgeMaxHours?: number;
  } = {}): Promise<unknown> {
    return this.get("/onchain/pools/megafilter", {
      networks: "solana",
      include: "base_token,quote_token,dex",
      sort: options.sort ?? "h24_tx_count_desc",
      reserve_usd_min: options.reserveUsdMin,
      volume_24h_usd_min: options.volume24hUsdMin,
      pool_age_max: options.poolAgeMaxHours,
    });
  }

  /** Search on-chain pools across all networks (auto-detects network for 0x addresses). */
  async searchOnchainPools(query: string): Promise<unknown> {
    return this.get("/onchain/search/pools", {
      query,
      include: "base_token,quote_token,dex",
    });
  }

  /** Token price/FDV/volume + top pools on any CoinGecko onchain network. */
  async getTokenOnNetwork(network: string, address: string): Promise<unknown> {
    return this.get(`/onchain/networks/${network}/tokens/${address}`, {
      include: "top_pools",
    });
  }

  /** Token metadata, socials, and GT score on any CoinGecko onchain network. */
  async getTokenInfoOnNetwork(network: string, address: string): Promise<unknown> {
    return this.get(`/onchain/networks/${network}/tokens/${address}/info`);
  }

  /** Token price/FDV/volume + top pools for a Solana mint address. */
  async getSolanaToken(mintAddress: string): Promise<unknown> {
    return this.getTokenOnNetwork("solana", mintAddress);
  }

  /** Batch fetch up to 30 Solana tokens + their top pools in a single API call. */
  async getSolanaMultiTokens(mintAddresses: string[]): Promise<unknown> {
    return this.get(
      `/onchain/networks/solana/tokens/multi/${mintAddresses.join(",")}`,
      { include: "top_pools" },
    );
  }

  /** Token metadata, socials, and GT score for a Solana mint address. */
  async getSolanaTokenInfo(mintAddress: string): Promise<unknown> {
    return this.getTokenInfoOnNetwork("solana", mintAddress);
  }

  /**
   * Pool OHLCV candles for Hour / Day / Week / Month price charts on any network.
   * Each candle is [timestamp, open, high, low, close, volume].
   */
  async getPoolOhlcvOnNetwork(
    network: string,
    poolAddress: string,
    timeframe: "minute" | "hour" | "day",
    options: { aggregate?: number; limit?: number } = {},
  ): Promise<unknown> {
    return this.get(
      `/onchain/networks/${network}/pools/${poolAddress}/ohlcv/${timeframe}`,
      {
        aggregate: options.aggregate ?? 1,
        limit: options.limit ?? 24,
        currency: "usd",
      },
    );
  }

  /** Pool OHLCV candles for Solana pools. */
  async getSolanaPoolOhlcv(
    poolAddress: string,
    timeframe: "minute" | "hour" | "day",
    options: { aggregate?: number; limit?: number } = {},
  ): Promise<unknown> {
    return this.getPoolOhlcvOnNetwork("solana", poolAddress, timeframe, options);
  }

  /** Batch token USD prices on Solana via Onchain Simple Token Price endpoint. */
  async getSolanaTokenPricesUsd(
    mintAddresses: string[],
  ): Promise<Record<string, number>> {
    const raw = (await this.get(
      `/onchain/simple/networks/solana/token_price/${mintAddresses.join(",")}`,
    )) as {
      data?: { attributes?: { token_prices?: Record<string, string> } };
    };
    const prices = raw.data?.attributes?.token_prices ?? {};
    const out: Record<string, number> = {};
    for (const [k, v] of Object.entries(prices)) {
      const parsed = Number(v);
      if (Number.isFinite(parsed) && parsed > 0) {
        out[k] = parsed;
      }
    }
    return out;
  }
}
