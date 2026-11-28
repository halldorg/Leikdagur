# Exploration — API-Key-Gated Functionality

> **Status: Exploration.** Research and a design proposal, not a description of the app. Its Phase 0–1 recommendations were built (season plumbing, the budget meter, single-call match detail); the coverage layer, standings, top scorers, predictions, and live mode were not. Published because the headline finding is useful to anyone building on API-Football: **plans do not gate endpoints.** For the shipped design, see **[ARCHITECTURE.md](ARCHITECTURE.md)**.

**Prepared:** 2026-06-15
**Method:** 12-agent research workflow (web research → adversarial verification → ideation → synthesis), then grounded against the codebase.
**Status:** Exploration / design proposal — not yet implemented.

---

## 1. The headline finding (reframes the question)

The intuitive premise — "unlock features based on the API key/plan" — **does not match how API-Football actually works.** Verified with high confidence against the official pricing/docs and 4+ corroborating sources, all three load-bearing claims came back **CONFIRMED**:

- **Plans do *not* gate endpoints.** Every plan, **including Free, can call every endpoint and every competition.** "Paid plans do not gate features — everything is available once you subscribe."
- **Only two things vary by tier:** (1) **request volume** — requests/day `100 → 7,500 → 75,000 → 150,000` and requests/minute `10 → 300 → 450 → 900`; and (2) **historical season depth** — Free is limited to recent seasons; paid unlocks history back to ~2008 for major leagues.
- **`/status` does not enumerate capabilities.** It returns only `subscription.plan` + `requests.current/limit_day` — there is no "scopes/endpoints" list. You cannot ask the key what it's allowed to do.

| Plan | Price/mo | Req/day | Req/min | History |
|---|---|---|---|---|
| Free | $0 | 100 | 10 | recent seasons only |
| Pro | $19 | 7,500 | 300 | full archive (~2008) |
| Ultra | $29 | 75,000 | 450 | full archive |
| Mega | $39 | 150,000 | 900 | full archive |

**So "functionality based on the key" splits into two independent gates:**

1. **Budget gate (the key/plan):** the plan only buys *how many requests you can afford* and *how far back you can look*. This gates **request-hungry** behavior (live polling, prefetch depth) and **historical** features — never which data *types* exist.
2. **Coverage gate (the data, NOT the key):** whether a league/season exposes events, lineups, stats, predictions, odds, standings, etc. is declared **per-league** by a `coverage` object on the `/leagues` endpoint — and it's the **same for Free and Mega.** This is the real "show/hide this feature" signal.

The practical upshot: don't build "plan-tier feature gating" — it would be fiction. Build **coverage-gated features** (revealed where the data exists) that are **budget-adaptive** (throttled by how many of the 100/day remain).

### Coverage flags (per league-season, from `/leagues`)
`fixtures.events`, `fixtures.lineups`, `fixtures.statistics_fixtures`, `fixtures.statistics_players`, `standings`, `players`, `top_scorers`, `top_assists`, `top_cards`, `injuries`, `predictions`, `odds`.

> Caveat: `coverage = true` means "the API *aims to* collect this," not a per-match guarantee (e.g. lineups appear ~20–40 min before kickoff; friendlies are an explicit exception). Every revealed-but-empty surface needs a graceful empty state.

---

## 2. Capability-detection design (three tiers — the app is ~80% there)

**Tier 1 — Coarse / account-wide (already built).** `AccountStore.status` (plan + `dailyLimit` from `/status`, which doesn't cost quota) and `QuotaStore.latest` (from response headers, free). This is the **budget** gate, not a feature gate. *Add:* a computed **GREEN / AMBER / RED** band over `dailyRemaining/dailyLimit`, with a reserve floor that guarantees tomorrow's first `/fixtures` + a refresh always succeed. (`minuteLimit` 10/300/450/900 is a free plan-tier fingerprint that corroborates the plan name.)

**Tier 2 — Fine / per-data-type (the only real capability signal; needs building).** Add a `LeagueCoverageDTO`, a provider-agnostic `Coverage` model, a `coverage()` method on `FootballService` (`GET /leagues`), a mapper seam, and a `CoverageStore` (mirrors `AccountStore`) that fetches **once per cache window** and persists the matrix to disk keyed by league+season. Features consult this to reveal/hide tabs and widgets **before** spending a request.

**Tier 3 — Runtime (graceful degradation).** On top of the existing `classify()` taxonomy: distinguish empty-`response[]` (no data) from an `errors` body, so every gated affordance *explains* an absence instead of erroring.

This adds **one service method + one store**, reusing `QuotaStore`/`AccountStore`/`classify()` as-is.

---

## 3. Feature catalog (highest value-per-request first)

Single biggest architectural lever: **`/fixtures?id={id}` hydrates `events` + `lineups` + `statistics` + `players` in ONE request** (and `?ids=` batches up to 20 fixtures per call). Prefer these over the one-call-per-type endpoints.

| Feature | Gate | Req-cost | Value | Surface |
|---|---|---|---|---|
| **Match Detail** (single-call hydrate) | none (tabs gated within) | **low** (1/tap) | high | browser detail pane |
| Goal & Card Timeline | `coverage.fixtures.events` | low (rides hydrate) | high | detail tab |
| Lineups & Formations | `coverage.fixtures.lineups` | low | high | detail tab |
| Team Match Stats (possession/shots bars) | `coverage.fixtures.statistics_fixtures` | low | high | detail tab |
| **League Standings Table** | `coverage.standings` | **low** (1/hr cached) | high | browser |
| Inline form dots in rows | `coverage.standings` (rides standings) | **zero extra** | medium | browser |
| Top Scorers & Assists | `coverage.top_scorers/_assists` | low (cache daily) | high | browser |
| Head-to-Head (last 5) | budget (no flag) | low (cache by pair) | high | detail |
| **Live patch** via `/fixtures?live=all` | ≥1 live + GREEN budget | low (1/poll, all games) | high | both |
| Goal/red-card notifications | live poll + opt-in | **zero extra** (score delta) | high | menu-bar agent |
| Win Probability / Predicted Scoreline | `coverage.predictions` | low (1/fixture) | medium–high | detail |
| Team News (injuries/suspensions) | `coverage.injuries` | low (1/fixture) | medium | detail |
| Budget meter ring + reserve throttle | budget band | zero | high | both |
| Odds peek | `coverage.odds` + opt-in switch | medium | low | detail only |

(35 features were scored; this is the high-value core.)

---

## 4. Recommended roadmap

- **Phase 0 — Free foundation (zero new requests).** Plumb `League.season` through the mapper (one-line drop today; prerequisite for every league-season feature). Promote `QuotaStore` into a GREEN/AMBER/RED **budget meter** (ring in the menu-bar footer, breakdown in Settings). Systematize Tier-3 empty/degraded states.
- **Phase 1 — Match Detail via single-call hydrate (the seam).** Make a match row tappable → detail surface backed by **one** `GET /fixtures?id={id}`; render events / lineups / stats / players as **coverage-gated tabs**; add H2H. *This is the seam every richer feature plugs into.*
- **Phase 2 — Coverage layer + cheap season context.** Build the `CoverageStore`; add **Standings** (one cheap hourly-cacheable call paints a whole table; form dots ride it for free) and **Top Scorers/Assists**.
- **Phase 3 — Pre-match insight (coverage-gated, on-demand).** Win probability, predicted scoreline, team news — strictly one-call-per-opened-fixture, pre-match only.
- **Phase 4 — Request-frugal live mode (last, most guarded).** `live=all` patches every live game in one call; a scheduler that polls ~60s **only while something is live AND budget is GREEN**, pauses when the surface closes; free goal alerts from the score delta.

---

## 5. Risks & guardrails

- **The 100/day free cap governs everything.** A naive 60s background timer = ~1,440 calls/day = **14× the entire budget.** Auto-refresh must be gated on *something is actually live* **AND** GREEN budget, and pause when the surface is closed.
- **Non-batchable per-fixture endpoints are the cost trap.** `/predictions`, `/injuries`, `/teams/statistics`, and per-type events/lineups/stats are **1 request per fixture** and don't batch. Strictly on-demand, never auto-loop over a slate.
- **Odds is a pagination + legal trap.** Paginated 10/page, last 7 days only. Per-fixture, opt-in, off by default.
- **`coverage = true` ≠ guaranteed data.** Treat as "may have"; every revealed surface needs an empty state.
- **No per-endpoint capability signal exists.** Don't infer feature access from plan name — every endpoint works on Free. Only `/leagues` coverage is fine-grained.
- **Edge/firewall blocks can strip headers** → `QuotaSnapshot` goes nil; keep the HTTP-status fallback (already correct in the code).

---

## 6. Recommendation

Build **Phase 1 (tap-through Match Detail on a single `/fixtures?id=` hydrate)** first, after the trivial **Phase 0** `League.season` plumb + budget meter. It's the architectural seam for everything else and is maximally frugal: **one request on an explicit tap hydrates four data types**, re-opens within a TTL cost zero, and nothing is spent unless the user drills in — preserving the request-frugal identity.

For "key-aware" behavior specifically, the honest, high-value moves are: the **budget meter** (Phase 0) and **budget-adaptive live cadence** (Phase 4) keyed off the plan's `limit_day`; and **coverage-gated tabs/widgets** everywhere — which adapt to the *data*, exactly as the API intends.

---

## Sources
- [api-football.com/pricing](https://www.api-football.com/pricing) — tiers, "all plans include all competitions and endpoints," no overage charges
- [How rate limit works](https://www.api-football.com/news/post/how-ratelimit-works) — per-minute limits 10/300/450/900
- [API-Football v3 documentation](https://www.api-football.com/documentation-v3) — endpoints + per-season `coverage` object
- [api-sports.io v3 docs](https://api-sports.io/documentation/football/v3) — provider mirror
- [Highlightly 2026 API comparison](https://highlightly.net/blogs/best-football-apis-in-2026) — "paid plans do not gate features"
