// OpenVision Relay Service - Shared Store & Auth
// Uses Upstash Redis sorted sets (24h TTL) with in-memory fallback for local dev/tests.

import { Redis } from '@upstash/redis';

export interface RelayMessage {
  channel: string;
  text: string;
  kind: 'progress' | 'final';
  bot?: string;
  eventId: string;
  timestamp: string;
}

let redis: Redis | null = null;
const inMemoryStore = new Map<string, Map<string, { data: RelayMessage; score: number }>>();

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

const MESSAGE_TTL = 86400; // 24 hours
const CHANNEL_PREFIX = 'relay:';

export function verifyAuth(request: Request): boolean {
  const secret = process.env.RELAY_SECRET;
  const auth = request.headers.get('Authorization');
  if (!auth || !secret) return false;
  return auth === `Bearer ${secret}`;
}

function getChannelKey(channel: string): string {
  return `${CHANNEL_PREFIX}${channel}`;
}

function parseMinScore(since?: string | null, lastEventId?: string | null): number {
  if (lastEventId) {
    const ts = parseInt(lastEventId.split('-')[0], 10);
    if (!Number.isNaN(ts)) return ts + 1;
  }
  if (since) {
    const num = Number(since);
    if (!Number.isNaN(num)) return num;
    const parsed = Date.parse(since);
    if (!Number.isNaN(parsed)) return parsed;
  }
  return 0;
}

export async function addMessage(
  channel: string,
  payload: { text: string; kind: 'progress' | 'final'; bot?: string }
): Promise<RelayMessage> {
  const key = getChannelKey(channel);
  const now = Date.now();
  const eventId = `${now}-${Math.random().toString(36).slice(2, 11)}`;
  const msg: RelayMessage = {
    channel,
    text: payload.text,
    kind: payload.kind,
    ...(payload.bot ? { bot: payload.bot } : {}),
    eventId,
    timestamp: new Date(now).toISOString(),
  };

  const r = getRedis();
  if (r) {
    await r.zadd(key, { score: now, member: JSON.stringify(msg) });
    await r.expire(key, MESSAGE_TTL);
  } else {
    if (!inMemoryStore.has(key)) inMemoryStore.set(key, new Map());
    const store = inMemoryStore.get(key)!;
    store.set(eventId, { data: msg, score: now });
    const cutoff = now - MESSAGE_TTL * 1000;
    for (const [id, entry] of store.entries()) {
      if (entry.score < cutoff) store.delete(id);
    }
  }
  return msg;
}

export async function getMessages(
  channel: string,
  since?: string | null,
  lastEventId?: string | null
): Promise<RelayMessage[]> {
  const key = getChannelKey(channel);
  const minScore = parseMinScore(since, lastEventId);
  const r = getRedis();

  if (r) {
    const raw = await r.zrange(key, minScore, '+inf', {
      byScore: true,
      offset: 0,
      count: 100,
    });
    return raw
      .map((item: unknown) => {
        if (typeof item === 'string') {
          try {
            return JSON.parse(item) as RelayMessage;
          } catch {
            return null;
          }
        }
        return item as RelayMessage;
      })
      .filter((m): m is RelayMessage => m !== null && (!lastEventId || m.eventId !== lastEventId));
  } else {
    const store = inMemoryStore.get(key);
    if (!store) return [];
    return Array.from(store.values())
      .filter((entry) => entry.score >= minScore && (!lastEventId || entry.data.eventId !== lastEventId))
      .sort((a, b) => a.score - b.score)
      .map((entry) => entry.data);
  }
}
