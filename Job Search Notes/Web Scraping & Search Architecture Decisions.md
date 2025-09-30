# Web Scraping & Search Architecture Decisions

## Current Architecture (Decided)

### Web Scraping: Firecrawl Cloud - Hobby Plan

**Service:** Firecrawl Cloud API  
**Plan:** Hobby - $16/month  
**Allocation:** 3,000 credits/month (3,000 pages)  
**Concurrent Browsers:** 5

**Usage Pattern:**

- **Basic Scrape Only** (1 credit per page)
- Returns LLM-ready markdown format
- NO LLM extraction (would be 50 credits/page - too expensive)
- Light scraping workload expected

**Integration:**

- n8n: HTTP Request node (works on both cloud and self-hosted)
- Alternative: Community Firecrawl node (self-hosted n8n only)

---

### AI-Powered Search: Perplexity via OpenRouter

**Service:** Perplexity Sonar API  
**Access Method:** OpenRouter (unified billing)  
**Model:** Sonar (NOT Sonar Pro or Deep Research)

**Pricing:**

- $1/M input tokens, $1/M output tokens
- $5/1K requests (low search mode)
- ~$0.0053 per simple query
- OpenRouter adds 5.5% fee on credit purchases

**Usage Pattern:**

- 2-10 queries per day
- Expected monthly cost: $0.50-$1.60
- Used for small, smart web searches
- Deep research handled by Claude/Skywork.ai instead

**Integration:**

- n8n: HTTP Request node to OpenRouter endpoint
- Alternative: Built-in Perplexity node (if using direct API)

---

## Expected Monthly Costs

|Service|Usage|Cost|
|---|---|---|
|**Firecrawl**|Up to 3,000 pages|$16.00|
|**Perplexity (via OpenRouter)**|60-300 queries|$0.50-$1.60|
|**Total**|-|**$16.50-$17.60**|

---

## When to Consider Upgrading

### Firecrawl: Hobby → Standard ($83/mo)

**Upgrade Triggers:**

- Consistently hitting 3,000 pages/month limit
- Need for faster processing (50 concurrent browsers vs 5)
- Economics improve dramatically:
    - Hobby: $0.0053/page
    - Standard: $0.00083/page (6.4x cheaper per page)

**Break-even Analysis:**

- If scraping >6,000 pages/month consistently → Standard saves money
- At 10,000 pages/month:
    - Hobby + overages: ~$53/month
    - Standard: $83/month (gets you 100k pages)

**Recommendation:**

- Stay on Hobby unless regularly exceeding 3,000 pages
- Monitor usage via Firecrawl dashboard
- Standard only makes sense at sustained 6k+ pages/month

---

### Perplexity: API → Pro Subscription ($20/mo)

**Upgrade Triggers:**

- Daily usage exceeds 30 queries consistently
- Need for UI access with 300+ Pro searches/day
- Break-even: ~94 queries/day (2,830/month)

**Economics:**

- At 10 queries/day (300/mo): API = $1.60, Pro = $20 (wasting $18)
- At 50 queries/day (1,500/mo): API = $8, Pro = $15 net ($20 - $5 credit)
- At 94+ queries/day: Pro subscription becomes cost-effective

**Current Recommendation:**

- Stay with pay-as-you-go API
- Monitor monthly costs via OpenRouter dashboard
- Only subscribe to Pro if costs exceed $15/month consistently

---

## Alternative Architectures (Future Consideration)

### If Costs Become Prohibitive

#### Firecrawl Self-Hosted

**Consider When:**

- Monthly scraping exceeds 100k pages regularly
- Have DevOps resources for maintenance
- Strict data residency requirements

**Trade-offs:**

- ❌ Missing Fire Engine (anti-bot capabilities)
- ❌ 15-20 hours/month maintenance burden
- ❌ Not production-ready per official docs
- ✅ No per-page costs
- ✅ Full control

**Recommendation:** NOT worth it at current scale. Cloud service saves significant engineering time.

---

#### Perplexica Self-Hosted

**Consider When:**

- Monthly API costs exceed $20 consistently
- Want to use local LLMs (Ollama) for cost savings
- Have Docker infrastructure already

**Requirements:**

- Docker + Docker Compose
- SearxNG metasearch engine
- LLM API keys (Ollama/OpenAI/Anthropic)
- Manual n8n HTTP integration

**Trade-offs:**

- ❌ Setup and maintenance overhead
- ❌ Manual n8n integration (no official node)
- ❌ Quality may vary vs Perplexity
- ✅ Free after setup (except LLM costs)
- ✅ Full control and privacy

**Recommendation:** NOT worth it at 2-10 queries/day. The $1-2/month API cost is negligible compared to setup/maintenance time.

---

## Decision Review Schedule

**Monthly Review (check usage):**

- Firecrawl: Pages scraped this month
- Perplexity: Query count and costs via OpenRouter

**Quarterly Review (evaluate architecture):**

- If Firecrawl consistently >3k pages: Consider Standard
- If Perplexity consistently >$15/mo: Consider Pro subscription
- If total costs >$100/mo: Revisit self-hosting options

---

## Key Principles

1. **Start small, scale when needed** - Current architecture optimized for light usage
2. **Cloud services save time** - Engineering time > service costs at this scale
3. **Monitor before optimizing** - Track actual usage before making changes
4. **Economics change with scale** - Self-hosting only makes sense at high volume

---

## Quick Reference

**Current Setup:**

- Firecrawl Cloud Hobby: $16/mo for 3k pages
- Perplexity via OpenRouter: ~$1.50/mo for 150 queries
- Total: ~$17.50/mo

**Upgrade Thresholds:**

- Firecrawl Standard: When regularly exceeding 3k pages
- Perplexity Pro: When exceeding 30+ queries/day
- Self-hosting: When monthly costs exceed $100 AND have DevOps resources

**Integration Tools:**

- n8n: HTTP Request nodes for both services
- Community nodes available but HTTP Request provides more flexibility