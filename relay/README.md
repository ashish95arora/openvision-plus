# OpenVision Relay Service

A Vercel serverless service for relaying async bot replies to iOS devices via Server-Sent Events (SSE) or JSON polling.

## Architecture

```
┌─────────────┐     HTTPS POST      ┌─────────────┐     SSE/Polling      ┌─────────────┐
│  Bot/Orchestrator  │ ──────────────▶ │  /relay API  │ ──────────────────▶ │  iOS App    │
│  (e.g., Elon)      │                 │  (Vercel)    │                     │  (OpenVision)│
└─────────────┘                 │     └──────┬───────┘                     └─────────────┘
                               │            │
                               ▼            ▼
                        ┌─────────────────────────┐
                        │   Upstash Redis         │
                        │   (Sorted Sets, 24h TTL)│
                        └─────────────────────────┘
```

## API Endpoints

### POST `/api/messages`
Store a new message for a channel.

**Headers:**
- `Authorization: Bearer <RELAY_SECRET>`
- `Content-Type: application/json`

**Body:**
```json
{
  "channel": "ios-openvision-elon",
  "text": "The task is complete.",
  "kind": "final"
}
```

**Response:** `201 Created` with `{ "eventId": "..." }`

### GET `/api/stream?channel=...`
Server-Sent Events stream for real-time message delivery.

**Headers:**
- `Authorization: Bearer <RELAY_SECRET>`
- `Accept: text/event-stream`

**Query Parameters:**
- `channel` (required): Channel to subscribe to
- `lastEventId` (optional): Resume from this event ID
- `since` (optional): Unix timestamp to fetch messages since

**Response:** `text/event-stream` with events:
```
id: 1700000000000-abc123
data: {"channel":"ios-openvision-elon","text":"Task done","kind":"final","timestamp":"2024-01-01T00:00:00.000Z","eventId":"1700000000000-abc123"}

```

### GET `/api/messages?channel=...`
JSON polling fallback.

**Headers:**
- `Authorization: Bearer <RELAY_SECRET>`

**Query Parameters:**
- `channel` (required)
- `since` (optional): Unix timestamp

**Response:** `200 OK` with array of messages.

## Deployment

### 1. Prerequisites
- Vercel account
- Upstash Redis account (free tier works)

### 2. Create Upstash Redis Database
1. Go to [Upstash Console](https://console.upstash.com/)
2. Create a new Redis database
3. Copy `UPSTASH_REDIS_REST_URL` and `UPSTASH_REDIS_REST_TOKEN`

### 3. Generate RELAY_SECRET
```bash
openssl rand -base64 32
```

### 4. Deploy to Vercel
```bash
cd relay
vercel login
vercel --prod
```

Or connect the GitHub repo to Vercel for automatic deployments.

### 5. Configure Environment Variables in Vercel
Add these in Vercel Project Settings → Environment Variables:
- `RELAY_SECRET` - Your generated secret
- `UPSTASH_REDIS_REST_URL` - From Upstash
- `UPSTASH_REDIS_REST_TOKEN` - From Upstash

### 6. Verify Deployment
```bash
# Test POST
curl -X POST https://your-relay.vercel.app/api/messages \
  -H "Authorization: Bearer YOUR_RELAY_SECRET" \
  -H "Content-Type: application/json" \
  -d '{"channel":"ios-openvision-test","text":"Hello from relay","kind":"final"}'

# Test SSE stream (in another terminal)
curl -N https://your-relay.vercel.app/api/stream?channel=ios-openvision-test \
  -H "Authorization: Bearer YOUR_RELAY_SECRET"

# Test polling
curl https://your-relay.vercel.app/api/messages?channel=ios-openvision-test \
  -H "Authorization: Bearer YOUR_RELAY_SECRET"
```

## iOS Integration

In OpenVision Settings → Relay:
- **Relay URL**: `https://your-relay.vercel.app`
- **Relay Secret**: Your `RELAY_SECRET`
- **Listening Mode**: "After Bot Command (10 min)" or "Always On"

The iOS app will:
1. Connect via SSE when a bot command is sent (or always, depending on mode)
2. Receive async replies and queue them for speech
3. Speak replies through the glasses when not in an active voice conversation
4. Reconnect automatically with exponential backoff
5. Resume from `Last-Event-ID` on reconnect

## Local Development

```bash
cd relay
npm install
vercel dev
```

Set environment variables in `.env.local`:
```
RELAY_SECRET=your-secret
UPSTASH_REDIS_REST_URL=your-url
UPSTASH_REDIS_REST_TOKEN=your-token
```

## Testing

```bash
npm test
```

## Message Format

Messages stored in Redis sorted sets with:
- **Score**: Unix timestamp (milliseconds)
- **Member**: JSON string with:
  - `channel`: Target channel
  - `text`: Message text
  - `kind`: `"progress"` or `"final"`
  - `timestamp`: ISO8601 timestamp
  - `eventId`: Unique event identifier for SSE resume

TTL: 24 hours (86400 seconds)

## Security

- All endpoints require `Authorization: Bearer <RELAY_SECRET>`
- Secrets never logged or exposed in responses
- HTTPS enforced by Vercel
- Channel names are user-controlled but validated

## Free Tier Limits

- **Vercel**: 100GB-hours/month, 1000 serverless invocations/day
- **Upstash Redis**: 10,000 requests/day, 256MB storage

The "After Bot Command (10 min)" listening mode keeps usage well within free tiers.