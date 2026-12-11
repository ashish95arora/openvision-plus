// OpenVision Relay Service - Main API Handler
// Vercel serverless functions for message relay via Upstash Redis

import { Redis } from '@upstash/redis';

// Initialize Redis client (or in-memory fallback)
let redis: Redis | null = null;
const inMemoryStore = new Map<string, Map<string, { data: string; score: number }>>();

function getRedis(): Redis | null {
  if (redis) return redis;

  const url = process.env.UPSTASH_REDIS_REST_URL;
  const token = process.env.UPSTASH_REDIS_REST_TOKEN;

  if (url && token) {
    try {
      redis = new Redis({ url, token });
      return redis;
    } catch (e) {
      console.warn('[Relay] Failed to initialize Upstash Redis, using in-memory fallback:', e);
    }
  }
  return null;
}

const RELAY_SECRET = process.env.RELAY_SECRET;
const MESSAGE_TTL = 86400; // 24 hours
const CHANNEL_PREFIX = 'relay:';

function verifyAuth(request: Request): boolean {
  const auth = request.headers.get('Authorization');
  if (!auth || !RELAY_SECRET) return false;
  return auth === `Bearer ${RELAY_SECRET}`;
}

function getChannelKey(channel: string): string {
  return `${CHANNEL_PREFIX}${channel}`;
}

async function addMessage(channel: string, message: any): Promise<string> {
  const key = getChannelKey(channel);
  const eventId = `${Date.now()}-${Math.random().toString(36).slice(2, 11)}`;
  const data = JSON.stringify({ ...message, eventId, timestamp: new Date().toISOString() });
  const score = Date.now();

  const r = getRedis();
  if (r) {
    await r.zadd(key, { score, member: data });
    await r.expire(key, MESSAGE_TTL);
  } else {
    if (!inMemoryStore.has(key)) inMemoryStore.set(key, new Map());
    const store = inMemoryStore.get(key)!;
    store.set(eventId, { data, score });
    // Clean old entries
    const cutoff = Date.now() - MESSAGE_TTL * 1000;
    for (const [id, entry] of store.entries()) {
      if (entry.score < cutoff) store.delete(id);
    }
  }
  return eventId;
}

async function getMessages(channel: string, since?: number, lastEventId?: string): Promise<Array<{ eventId: string; data: string }>> {
  const key = getChannelKey(channel);
  const r = getRedis();

  if (r) {
    const minScore = since ? since : (lastEventId ? parseInt(lastEventId.split('-')[0]) : 0);
    const results = await r.zrangebyscore(key, minScore, '+inf', { limit: 100 });
    return results.map(item => {
      const parsed = JSON.parse(item);
      return { eventId: parsed.eventId, data: JSON.stringify(parsed) };
    });
  } else {
    const store = inMemoryStore.get(key);
    if (!store) return [];
    const minScore = since ? since : (lastEventId ? parseInt(lastEventId.split('-')[0]) : 0);
    return Array.from(store.entries())
      .filter(([, entry]) => entry.score > minScore)
      .sort((a, b) => a[1].score - b[1].score)
      .map(([eventId, entry]) => ({ eventId, data: entry.data }));
  }
}

// POST /api/messages - Store a new message
export async function POST(request: Request) {
  if (!verifyAuth(request)) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), { status: 401 });
  }

  try {
    const body = await request.json();
    const { channel, text, kind } = body;

    if (!channel || !text || !kind) {
      return new Response(JSON.stringify({ error: 'Missing required fields: channel, text, kind' }), { status: 400 });
    }

    if (!['progress', 'final'].includes(kind)) {
      return new Response(JSON.stringify({ error: 'kind must be "progress" or "final"' }), { status: 400 });
    }

    const eventId = await addMessage(channel, { text, kind });
    return new Response(JSON.stringify({ eventId }), { status: 201 });
  } catch (e) {
    console.error('[Relay] POST error:', e);
    return new Response(JSON.stringify({ error: 'Internal server error' }), { status: 500 });
  }
}

// GET /api/stream - Server-Sent Events stream
export async function GET(request: Request) {
  if (!verifyAuth(request)) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), { status: 401 });
  }

  const url = new URL(request.url);
  const channel = url.searchParams.get('channel');
  const lastEventId = url.searchParams.get('lastEventId');
  const since = url.searchParams.get('since');

  if (!channel) {
    return new Response(JSON.stringify({ error: 'Missing channel parameter' }), { status: 400 });
  }

  // For SSE, we need to return a streaming response
  const encoder = new TextEncoder();
  let isClosed = false;

  const stream = new ReadableStream({
    async start(controller) {
      // Send initial connection message
      controller.enqueue(encoder.encode(`data: ${JSON.stringify({ type: 'connected', channel })}\n\n`));

      // Send any missed messages since lastEventId or since
      const messages = await getMessages(channel, since ? parseInt(since) : undefined, lastEventId || undefined);
      for (const msg of messages) {
        if (isClosed) break;
        controller.enqueue(encoder.encode(`id: ${msg.eventId}\ndata: ${msg.data}\n\n`));
      }

      // Poll for new messages
      const interval = setInterval(async () => {
        if (isClosed) {
          clearInterval(interval);
          return;
        }

        try {
          const newMessages = await getMessages(channel, Date.now() - 5000);
          for (const msg of newMessages) {
            if (isClosed) break;
            controller.enqueue(encoder.encode(`id: ${msg.eventId}\ndata: ${msg.data}\n\n`));
          }
        } catch (e) {
          console.error('[Relay] SSE poll error:', e);
        }
      }, 2000);

      // Cleanup on close
      request.signal.addEventListener('abort', () => {
        isClosed = true;
        clearInterval(interval);
        controller.close();
      });
    }
  });

  return new Response(stream, {
    headers: {
      'Content-Type': 'text/event-stream',
      'Cache-Control': 'no-cache',
      'Connection': 'keep-alive',
      'Access-Control-Allow-Origin': '*'
    }
  });
}

// GET /api/messages - JSON polling fallback
export async function GET_MESSAGES(request: Request) {
  if (!verifyAuth(request)) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), { status: 401 });
  }

  const url = new URL(request.url);
  const channel = url.searchParams.get('channel');
  const since = url.searchParams.get('since');

  if (!channel) {
    return new Response(JSON.stringify({ error: 'Missing channel parameter' }), { status: 400 });
  }

  try {
    const messages = await getMessages(channel, since ? parseInt(since) : undefined);
    return new Response(JSON.stringify(messages.map(m => JSON.parse(m.data))), { status: 200 });
  } catch (e) {
    console.error('[Relay] GET messages error:', e);
    return new Response(JSON.stringify({ error: 'Internal server error' }), { status: 500 });
  }
}