// GET /api/stream?channel=... - Server-Sent Events stream

import { getMessages, verifyAuth } from '../lib/store';

const MAX_STREAM_MS = 50_000; // Close cleanly before Vercel's 60s timeout so client reconnects seamlessly
const POLL_INTERVAL_MS = 2_000;

export async function GET(request: Request) {
  if (!verifyAuth(request)) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const url = new URL(request.url);
  const channel = url.searchParams.get('channel');
  let lastEventId = url.searchParams.get('lastEventId') ?? request.headers.get('Last-Event-ID');
  const since = url.searchParams.get('since');

  if (!channel) {
    return new Response(JSON.stringify({ error: 'Missing channel parameter' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const encoder = new TextEncoder();
  let closed = false;
  const startedAt = Date.now();

  const stream = new ReadableStream({
    async start(controller) {
      const cleanup = () => {
        if (!closed) {
          closed = true;
          try {
            controller.close();
          } catch {
            // already closed
          }
        }
      };

      request.signal.addEventListener('abort', cleanup);

      // Suggest 2s retry to SSE client and emit connected event
      controller.enqueue(
        encoder.encode(`retry: 2000\ndata: ${JSON.stringify({ type: 'connected', channel })}\n\n`)
      );

      let cursorSince = since ?? String(Date.now());
      const deliver = async () => {
        const messages = await getMessages(channel, cursorSince, lastEventId);
        for (const msg of messages) {
          if (closed) return;
          lastEventId = msg.eventId;
          controller.enqueue(encoder.encode(`id: ${msg.eventId}\ndata: ${JSON.stringify(msg)}\n\n`));
        }
      };

      try {
        await deliver();

        while (!closed && Date.now() - startedAt < MAX_STREAM_MS) {
          await new Promise((resolve) => setTimeout(resolve, POLL_INTERVAL_MS));
          if (closed) break;
          await deliver();
          // Keep-alive comment
          if (!closed) {
            controller.enqueue(encoder.encode(': ping\n\n'));
          }
        }
      } catch (e) {
        console.error('[Relay] SSE stream error:', e);
      } finally {
        cleanup();
      }
    },
  });

  return new Response(stream, {
    headers: {
      'Content-Type': 'text/event-stream',
      'Cache-Control': 'no-cache, no-transform',
      Connection: 'keep-alive',
      'Access-Control-Allow-Origin': '*',
    },
  });
}
