// POST /api/messages & GET /api/messages

import { addMessage, getMessages, verifyAuth } from '../lib/store';

export async function POST(request: Request) {
  if (!verifyAuth(request)) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  try {
    const body = (await request.json()) as {
      channel?: string;
      text?: string;
      kind?: string;
      bot?: string;
    };
    const { channel, text, kind, bot } = body;

    if (!channel || !text || !kind) {
      return new Response(
        JSON.stringify({ error: 'Missing required fields: channel, text, kind' }),
        { status: 400, headers: { 'Content-Type': 'application/json' } }
      );
    }

    if (kind !== 'progress' && kind !== 'final') {
      return new Response(
        JSON.stringify({ error: 'kind must be "progress" or "final"' }),
        { status: 400, headers: { 'Content-Type': 'application/json' } }
      );
    }

    const msg = await addMessage(channel, { text, kind, bot });
    return new Response(JSON.stringify({ eventId: msg.eventId, message: msg }), {
      status: 201,
      headers: { 'Content-Type': 'application/json' },
    });
  } catch (e) {
    console.error('[Relay] POST /api/messages error:', e);
    return new Response(JSON.stringify({ error: 'Internal server error' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }
}

export async function GET(request: Request) {
  if (!verifyAuth(request)) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const url = new URL(request.url);
  const channel = url.searchParams.get('channel');
  const since = url.searchParams.get('since');
  const lastEventId = url.searchParams.get('lastEventId') ?? request.headers.get('Last-Event-ID');

  if (!channel) {
    return new Response(JSON.stringify({ error: 'Missing channel parameter' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  try {
    const messages = await getMessages(channel, since, lastEventId);
    return new Response(JSON.stringify(messages), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
  } catch (e) {
    console.error('[Relay] GET /api/messages error:', e);
    return new Response(JSON.stringify({ error: 'Internal server error' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }
}
