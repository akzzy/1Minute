<div align="center">

# 1Minute

### AI-Powered News, Zero Noise

**A full-stack, short-form news reader that turns bloated articles from 28+ publishers into structured 1-minute briefs inside a TikTok/Reels-style swipeable feed.**

[![Live Demo](https://img.shields.io/badge/Live-1minute.space-000000?style=for-the-badge&logo=vercel&logoColor=white)](https://1minute.space)
[![Next.js](https://img.shields.io/badge/Next.js-16-000000?style=for-the-badge&logo=nextdotjs&logoColor=white)](https://nextjs.org/)
[![React](https://img.shields.io/badge/React-19-20232A?style=for-the-badge&logo=react&logoColor=61DAFB)](https://react.dev/)
[![Fastify](https://img.shields.io/badge/Fastify-5-000000?style=for-the-badge&logo=fastify&logoColor=white)](https://fastify.io/)
[![Supabase](https://img.shields.io/badge/Supabase-PostgreSQL-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white)](https://supabase.com/)

</div>

---

## Why 1Minute?

Modern news sites bury three paragraphs of actual reporting inside 1,500 words of SEO padding, pop-ups, and ad trackers. Meanwhile, younger audiences get their news from Instagram Reels and TikTok—not RSS readers—resulting in low-trust, algorithmically noisy information.

**1Minute bridges that gap:** it continuously ingests real journalism from trusted outlets, filters duplicate coverage across publishers, restructures each story from scratch into scannable markdown + comparison tables, and serves it in a zero-login, gesture-driven interface.

---

## Screenshots

### Desktop 3-Pane Workspace
![Desktop 3-Pane Workspace](docs/screenshots/Desktop%20Feed.png)

### Mobile Swipe Experience
| Mobile Swipe Feed | Mobile Reader Drawer |
| :---: | :---: |
| <img src="docs/screenshots/Mobile%20Feed.png" width="320" alt="Mobile Swipe Feed" /> | <img src="docs/screenshots/Mobile%20Reader.png" width="320" alt="Mobile Reader Drawer" /> |

---

## System Architecture

```mermaid
flowchart LR
    subgraph Ingestion ["Background Pipeline (node-cron)"]
        RSS["28+ Active RSS Feeds"] --> Fetch["Feed Fetcher (15m cron)"]
        Fetch --> Dedup["Hybrid Deduplicator\n(Token Pre-filter + Llama 3.3 70B)"]
        Dedup --> Scrape["Full-Text Extractor\n(@extractus/article-extractor)"]
        Scrape --> DB[(Supabase PostgreSQL)]
        DB --> RewriteCron["Rewrite Worker (5m cron)"]
        RewriteCron --> Compress["Inverted-Pyramid\nWord Compressor"]
        Compress --> Primary["NVIDIA NIM\n(mistral-nemotron)"]
        Primary -. Fallback / Rate Limit .-> Backup["Cerebras Cloud\n(gpt-oss-120b)"]
        Primary --> DB
        Backup --> DB
    end

    subgraph Serving ["Client & API Layer"]
        DB <--> API["Fastify 5 REST API\n(/api/articles, /api/sources, /api/interactions)"]
        API <--> Web["Next.js 16 + Zustand\n(Vercel)"]
    end
```

---

## Key Engineering Highlights

### 1. Resilient Dual-Provider AI Pipeline
Built to sustain automated daily ingestion on strict free-tier rate limits without dropping articles:
- **Inverted-Pyramid Compression:** Articles over 500 words are automatically truncated to their first 5 paragraphs (hard-capped at 500 words) before hitting an LLM, preserving lead facts while cutting token consumption.
- **Primary + Automatic Fallback Routing:** Routes rewrites through **NVIDIA NIM** (`mistralai/mistral-nemotron`) as primary and fails over to **Cerebras** (`gpt-oss-120b`) on rate/traffic errors, with automatic UTC-midnight daily quota tracking.
- **Cooperative Concurrency Lock & Crash Recovery:** An in-memory lock coordinates the 15-minute fetch/dedup job and the 5-minute rewrite worker so both never exceed NVIDIA's RPM limits simultaneously; stale `in_progress` articles older than 10 minutes are automatically recovered.
- **Multi-Pass JSON Repair:** Handles markdown-fenced, trailing-comma, and truncated LLM JSON responses gracefully instead of failing entire batches.

### 2. Two-Stage Hybrid Deduplication
When 28+ tech, gaming, science, sports, and automotive outlets cover the same announcement, naive URL matching misses cross-site duplicates while pure LLM matching wastes tokens:
1. **Stage 1 (0ms Token Pre-Filter):** Tokenizes headlines with stop-word removal and domain synonym normalization (`electric` → `ev`, `automotive` → `car`, etc.), computing a weighted score (`0.4 * Jaccard + 0.6 * Containment`).
   - Score ≥ `0.50` → dropped immediately as duplicate.
   - Score < `0.35` → accepted immediately as unique.
2. **Stage 2 (LLM Tie-Breaker):** Only borderline "gray zone" headlines (`0.35–0.50`) are sent to `meta/llama-3.3-70b-instruct` to verify whether two headlines cover the same underlying event.

### 3. Zero-Friction Guest Personalization ("For You" Engine)
Users start reading immediately without creating an account:
- Generates a persistent `guestId` (`localStorage`) synced with `guest_profiles` and `guest_preferences` in Supabase.
- Weighs explicit onboarding selections alongside implicit engagement signals (`read`, `like`, `share`) and client-side source/category/tag **boost & block** controls.
- Serves a **90/10 blended chronological feed** (90% from top inferred interests + 10% adjacent topics resolved via a category similarity graph for organic discovery), alongside `Trending` (time-decay + importance score) and `Top Today` sorting modes.

### 4. Native-Feel Gesture UX (Zero Heavy UI Frameworks)
- **Mobile Feed:** Vertical CSS scroll-snap feed (`scroll-snap-type`) with ambient hero-image glow extraction in pure CSS, pull-to-refresh, and haptic feedback.
- **Custom Touch-Gesture Drawer:** `ReaderDrawer` uses `touch-action: none` with manual JavaScript scroll/drag tracking to prevent mobile browser compositor scroll-hijacking during swipe-to-dismiss.
- **Desktop 3-Pane Workspace:** Responsive split view combining **Discover** (channels & topics), **Center Feed**, and a live-synced **Markdown & Table Reader** — with dedicated breakpoint tuning for laptop vs. 1080p/ultrawide displays.
- **SEO-Ready Share Links:** Dynamic `/a/[id]` routes render server-side Open Graph and Twitter card metadata for every story.

### 5. Built-In System Operations Dashboard
Includes an internal ops view (`/system-ops` backed by `/api/admin/*`) surfacing live rewrite pipeline status (`pending`, `in_progress`, `completed`, `failed`), duplicate filter logs, cron run history, unresolved alerts, and live backend logs.

---

## Tech Stack

| Layer | Technologies |
| :--- | :--- |
| **Frontend** | Next.js 16 (App Router), React 19, TypeScript, CSS Modules, Zustand 5, Framer Motion, Lucide React, Vercel Analytics |
| **Backend** | Node.js (ESM), Fastify 5, `@extractus/article-extractor`, `rss-parser`, `cheerio`, `node-cron`, Pino |
| **AI & LLMs** | NVIDIA NIM (`mistralai/mistral-nemotron`, `meta/llama-3.3-70b-instruct`), Cerebras Cloud SDK (`gpt-oss-120b`), OpenAI SDK |
| **Database** | Supabase (PostgreSQL with Row Level Security) |
| **Hosting** | Vercel (Frontend), Hostinger Node.js (Backend API) |

---

## Project Structure

```text
Newser/
├── frontend/
│   ├── public/logos/                # Publisher brand assets
│   └── src/
│       ├── app/
│       │   ├── a/[id]/              # Shareable SSR article pages with OG metadata
│       │   ├── api/proxy-image/     # Image proxy route
│       │   ├── discover/            # Topic & publisher discovery views
│       │   ├── system-ops/          # Internal pipeline & log monitoring UI
│       │   ├── layout.tsx           # Root layout, viewport & analytics
│       │   └── page.tsx             # 3-pane desktop & mobile entry page
│       ├── components/              # Feed, ArticleCard, ReaderDrawer, PreferenceSheet, OnboardingModal
│       ├── lib/                     # Typed API client & haptics utility
│       └── store/                   # Zustand store (guest ID, likes, boosts, blocks)
└── backend/
    ├── src/
    │   ├── config/                  # LLM system prompts & 28+ RSS source definitions
    │   ├── jobs/                    # Cron orchestrator (15m fetch, 5m rewrite, cooperative locks)
    │   ├── plugins/                 # Fastify Supabase plugin
    │   ├── routes/                  # /api/articles, /api/sources, /api/interactions, /api/admin
    │   ├── services/                # feedFetcher, scraper, deduplicator, aiRewriter
    │   └── app.js                   # Fastify server entrypoint & /health check
    └── supabase_migration*.sql      # Incremental PostgreSQL schema migrations
```

---

## API Endpoints

| Method | Endpoint | Description |
| :--- | :--- | :--- |
| `GET` | `/health` | Service health check |
| `GET` | `/api/articles` | Paginated feed (`page`, `limit`, `category`, `source`, `sort`, `guest_id`, `blocked_*`) |
| `GET` | `/api/articles/:id` | Full rewritten article payload |
| `POST` | `/api/interactions` | Records guest onboarding or `read` / `like` / `share` preference signals |
| `POST` | `/api/refresh` | Manually triggers an asynchronous feed refresh cycle |
| `GET` | `/api/sources` | Lists active publishers |
| `GET` | `/api/sources/categories` | Lists active AI-assigned categories |
| `GET` | `/api/admin/dashboard` | Pipeline metrics, duplicate logs, and system alerts |

---

## Local Development

### Prerequisites
- Node.js 20+
- A [Supabase](https://supabase.com/) project (run `backend/supabase_migration.sql` through `v7` in SQL Editor)
- API keys for [NVIDIA NIM](https://build.nvidia.com/) and/or [Cerebras](https://cloud.cerebras.ai/)

### 1. Backend Setup
```bash
cd backend
npm install
```

Create `backend/.env`:
```env
PORT=3001
HOST=0.0.0.0
SUPABASE_URL=your_supabase_url
SUPABASE_ANON_KEY=your_supabase_anon_key
NVIDIA_API_KEY=your_nvidia_api_key
CEREBRAS_API_KEY=your_cerebras_api_key
ENABLE_CRON_JOBS=true
REFRESH_INTERVAL=15
```

Start the API server:
```bash
npm run dev
```

### 2. Frontend Setup
```bash
cd frontend
npm install
```

Create `frontend/.env.local`:
```env
NEXT_PUBLIC_API_URL=http://localhost:3001
```

Start the Next.js dev server:
```bash
npm run dev
```

---

<div align="center">
Built solo from idea to production — <a href="https://1minute.space">1minute.space</a>
</div>
