const encoder = new TextEncoder();
const CODE_PATTERN = /^[A-Z0-9]{4,12}$/;
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

function corsHeaders() {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
  };
}

function json(payload, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      ...corsHeaders(),
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      ...extraHeaders,
    },
  });
}

function normalizeCode(value) {
  return String(value || '')
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '');
}

function nowIso() {
  return new Date().toISOString();
}

function parseDate(value) {
  const parsed = Date.parse(String(value || ''));
  return Number.isFinite(parsed) ? new Date(parsed).toISOString() : null;
}

function memberTtlMs(env) {
  return Math.max(15000, Number(env.MEMBER_TTL_SECONDS || 45) * 1000);
}

function limitText(value, max) {
  const text = String(value || '').trim();
  return text.length > max ? text.slice(0, max) : text;
}

function normalizeIds(raw) {
  if (!Array.isArray(raw)) return [];
  return [...new Set(raw.map((item) => String(item || '').trim()).filter(Boolean))];
}

const CAT_STYLES = new Set(['black', 'orange', 'white', 'striped']);

function normalizeComments(raw, fallback = []) {
  const comments = Array.isArray(raw) ? raw : fallback;
  return comments
    .filter((item) => item && typeof item === 'object')
    .map((item) => ({
      id: limitText(item.id, 80),
      memberId: limitText(item.memberId, 80),
      memberName: limitText(item.memberName || 'Estudiante', 40) || 'Estudiante',
      text: limitText(item.text, 300),
      createdAt: parseDate(item.createdAt) || nowIso(),
    }))
    .filter((item) => item.id && item.text)
    .slice(-50);
}

function normalizeMember(raw, previous = null) {
  if (!raw || typeof raw !== 'object') return null;
  const id = String(raw.id || '').trim();
  if (!id) return null;
  const seenAt = parseDate(raw.lastSeen || raw.updatedAt) || nowIso();
  const hasCatName = Object.prototype.hasOwnProperty.call(raw, 'catName');
  const hasCatStyle = Object.prototype.hasOwnProperty.call(raw, 'catStyleId');
  const hasComments = Object.prototype.hasOwnProperty.call(raw, 'catComments');
  const incomingComments = hasComments ? normalizeComments(raw.catComments) : [];
  return {
    id,
    name: limitText(raw.name, 40),
    email: limitText(raw.email, 120),
    lastSeen: seenAt,
    updatedAt: seenAt,
    catName: hasCatName && limitText(raw.catName, 24)
      ? limitText(raw.catName, 24)
      : previous?.catName || 'Gatito',
    catStyleId: hasCatStyle && CAT_STYLES.has(String(raw.catStyleId))
      ? String(raw.catStyleId)
      : previous?.catStyleId || 'black',
    catComments: incomingComments.length
      ? incomingComments
      : previous?.catComments || [],
  };
}

function normalizeTask(raw, code) {
  if (!raw || typeof raw !== 'object') return null;
  const id = String(raw.id || '').trim();
  if (!id) return null;
  if (raw.scope && raw.scope !== 'group') return null;
  const completedBy = normalizeIds(raw.completedBy);
  return {
    ...raw,
    id,
    title: limitText(raw.title || 'Tarea grupal', 160) || 'Tarea grupal',
    description: limitText(raw.description, 1000),
    groupId: code,
    scope: 'group',
    completedBy,
    isCompleted: completedBy.length > 0 || raw.isCompleted === true,
    updatedAt: String(raw.updatedAt || nowIso()),
  };
}

function normalizeMessage(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const memberId = limitText(raw.memberId, 80);
  const text = limitText(raw.text, 500);
  if (!memberId || !text) return null;
  const id =
    limitText(raw.id, 80) ||
    `m-${Date.now()}-${Math.floor(Math.random() * 1000000)}`;
  return {
    id,
    memberId,
    memberName: limitText(raw.memberName || 'Estudiante', 40) || 'Estudiante',
    text,
    createdAt: parseDate(raw.createdAt) || nowIso(),
  };
}

function normalizeComment(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const memberId = limitText(raw.memberId, 80);
  const text = limitText(raw.text, 300);
  if (!memberId || !text) return null;
  const id =
    limitText(raw.id, 80) ||
    `c-${Date.now()}-${Math.floor(Math.random() * 1000000)}`;
  return {
    id,
    memberId,
    memberName: limitText(raw.memberName || 'Estudiante', 40) || 'Estudiante',
    text,
    createdAt: parseDate(raw.createdAt) || nowIso(),
  };
}

function pruneMembers(group, ttl) {
  const cutoff = Date.now() - ttl;
  let changed = false;
  for (const [id, member] of Object.entries(group.members)) {
    const seenAt = Date.parse(member.lastSeen || member.updatedAt || '');
    if (!Number.isFinite(seenAt) || seenAt < cutoff) {
      delete group.members[id];
      changed = true;
    }
  }
  return changed;
}

function sortedTasks(group) {
  return Object.values(group.tasks).sort((left, right) => {
    const due = String(left.dueAt || '').localeCompare(String(right.dueAt || ''));
    return due !== 0 ? due : left.id.localeCompare(right.id);
  });
}

function sortedMembers(group) {
  return Object.values(group.members).sort((left, right) => {
    const name = String(left.name || left.email || '')
      .toLowerCase()
      .localeCompare(String(right.name || right.email || '').toLowerCase());
    return name !== 0 ? name : left.id.localeCompare(right.id);
  });
}

function sortedMessages(group) {
  return [...(group.messages || [])].sort((left, right) => {
    const time = String(left.createdAt || '').localeCompare(
      String(right.createdAt || ''),
    );
    return time !== 0 ? time : String(left.id || '').localeCompare(right.id || '');
  });
}

function snapshotFor(group, ttlMsValue) {
  return {
    code: group.code,
    revision: group.revision,
    createdAt: group.createdAt,
    updatedAt: group.updatedAt,
    serverTime: nowIso(),
    memberTtlSeconds: Math.round(ttlMsValue / 1000),
    members: sortedMembers(group),
    tasks: sortedTasks(group),
    messages: sortedMessages(group),
  };
}

function eventPayload(group) {
  return JSON.stringify({
    code: group.code,
    revision: group.revision,
    serverTime: nowIso(),
  });
}

function checkAuth(request, env) {
  const expected = String(env.API_KEY || '').trim();
  if (!expected) return null;
  if (request.headers.get('Authorization') === `Bearer ${expected}`) return null;
  return json({ error: 'API key inválida o ausente.' }, 401);
}

function generateCode() {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  let code = '';
  for (let index = 0; index < 6; index += 1) {
    code += CODE_ALPHABET[bytes[index] % CODE_ALPHABET.length];
  }
  return code;
}

function forwardToRoom(request, env, code) {
  const roomUrl = new URL(request.url);
  roomUrl.searchParams.set('code', code);
  const roomRequest = new Request(roomUrl, request);
  const id = env.GROUP_ROOMS.idFromName(code);
  return env.GROUP_ROOMS.get(id).fetch(roomRequest);
}

export class GroupRoom {
  constructor(state, env) {
    this.state = state;
    this.env = env;
    this.sessions = new Set();
  }

  async loadGroup(code, create) {
    let group = await this.state.storage.get('group');
    if (!group && create) {
      const timestamp = nowIso();
      group = {
        code,
        createdAt: timestamp,
        updatedAt: timestamp,
        revision: 0,
        tasks: {},
        members: {},
        messages: [],
      };
      await this.state.storage.put('group', group);
    }
    return group;
  }

  async commit(group) {
    await this.state.storage.put('group', group);
    const payload = encoder.encode(
      `event: revision\ndata: ${eventPayload(group)}\n\n`,
    );
    for (const session of [...this.sessions]) {
      try {
        await session.writer.write(payload);
      } catch {
        this.sessions.delete(session);
      }
    }
  }

  openEvents(request, group) {
    const { readable, writable } = new TransformStream();
    const writer = writable.getWriter();
    const session = { writer };
    this.sessions.add(session);
    writer.write(encoder.encode('retry: 2000\n\n'));
    writer.write(
      encoder.encode(`event: revision\ndata: ${eventPayload(group)}\n\n`),
    );
    request.signal.addEventListener('abort', () => {
      this.sessions.delete(session);
      writer.close().catch(() => {});
    });
    return new Response(readable, {
      headers: {
        ...corsHeaders(),
        'Content-Type': 'text/event-stream; charset=utf-8',
        'Cache-Control': 'no-cache, no-transform',
        Connection: 'keep-alive',
        'X-Accel-Buffering': 'no',
      },
    });
  }

  async fetch(request) {
    const url = new URL(request.url);
    const code = normalizeCode(url.searchParams.get('code'));
    if (!CODE_PATTERN.test(code)) {
      return json({ error: 'Código de grupo inválido.' }, 400);
    }
    const segments = url.pathname.split('/').filter(Boolean);
    const collection = segments[2] || '';
    const itemId = segments[3] ? decodeURIComponent(segments[3]) : '';
    const subcollection = segments[4] || '';
    const ttl = memberTtlMs(this.env);
    const creating = request.headers.get('X-Group-Create') === '1';
    let group = await this.loadGroup(code, creating);
    if (!group) {
      return json(
        {
          error: 'El código de grupo no existe o ya no está disponible.',
          statusCode: 404,
        },
        404,
      );
    }
    if (!Array.isArray(group.messages)) group.messages = [];
    const pruned = pruneMembers(group, ttl);
    if (pruned) {
      group.revision += 1;
      await this.commit(group);
    }

    if (request.method === 'GET' && collection === 'events') {
      return this.openEvents(request, group);
    }

    if (request.method === 'POST' && collection === 'sync') {
      let body;
      try {
        body = await request.json();
      } catch {
        body = {};
      }
      const previous = normalizeMember(body.member, group.members[
        String(body.member?.id || '').trim()
      ]);
      const member = previous
        ? {
            ...previous,
            lastSeen: nowIso(),
            updatedAt: nowIso(),
          }
        : null;
      if (!member) return json({ error: 'El miembro necesita id.' }, 400);
      const stored = group.members[member.id];
      const changed =
        !stored ||
        stored.name !== member.name ||
        stored.email !== member.email ||
        stored.catName !== member.catName ||
        stored.catStyleId !== member.catStyleId ||
        JSON.stringify(stored.catComments || []) !==
          JSON.stringify(member.catComments || []);
      group.members[member.id] = member;
      if (changed) {
        group.updatedAt = member.lastSeen;
        group.revision += 1;
        await this.commit(group);
      }
      return json(snapshotFor(group, ttl));
    }

    if (request.method === 'GET' && collection === 'snapshot') {
      return json(snapshotFor(group, ttl));
    }

    if (collection === 'tasks') {
      if (request.method === 'GET' && !itemId) return json(sortedTasks(group));
      if (request.method === 'POST' && !itemId) {
        let body;
        try {
          body = await request.json();
        } catch {
          body = {};
        }
        const task = normalizeTask(body, code);
        if (!task) {
          return json(
            { error: 'La tarea debe tener id y ser grupal (scope=group).' },
            400,
          );
        }
        task.updatedAt = nowIso();
        group.tasks[task.id] = task;
        group.updatedAt = task.updatedAt;
        group.revision += 1;
        await this.commit(group);
        return json(task);
      }
      if (request.method === 'DELETE' && itemId) {
        if (!group.tasks[itemId]) {
          return json({ error: 'La tarea no existe en este grupo.' }, 404);
        }
        delete group.tasks[itemId];
        group.updatedAt = nowIso();
        group.revision += 1;
        await this.commit(group);
        return json({ ok: true, revision: group.revision });
      }
    }

    if (collection === 'members') {
      if (request.method === 'GET' && !itemId) return json(sortedMembers(group));
      if (request.method === 'POST' && !itemId) {
        let body;
        try {
          body = await request.json();
        } catch {
          body = {};
        }
        const rawMember = body.member || body;
        const member = normalizeMember(
          rawMember,
          group.members[String(rawMember?.id || '').trim()],
        );
        if (!member) return json({ error: 'El miembro necesita id.' }, 400);
        member.lastSeen = nowIso();
        member.updatedAt = member.lastSeen;
        const stored = group.members[member.id];
        const changed =
          !stored ||
          stored.name !== member.name ||
          stored.email !== member.email ||
          stored.catName !== member.catName ||
          stored.catStyleId !== member.catStyleId ||
          JSON.stringify(stored.catComments || []) !==
            JSON.stringify(member.catComments || []);
        group.members[member.id] = member;
        if (changed) {
          group.revision += 1;
          await this.commit(group);
        }
        return json(member);
      }
      if (request.method === 'DELETE' && itemId) {
        if (!group.members[itemId]) return json({ ok: true });
        delete group.members[itemId];
        group.updatedAt = nowIso();
        group.revision += 1;
        await this.commit(group);
        return json({ ok: true, revision: group.revision });
      }
    }

    if (collection === 'messages') {
      if (request.method === 'GET' && !itemId) {
        return json(sortedMessages(group));
      }
      if (request.method === 'POST' && !itemId) {
        let body;
        try {
          body = await request.json();
        } catch {
          body = {};
        }
        const message = normalizeMessage(body.message || body);
        if (!message) {
          return json({ error: 'El mensaje necesita texto y remitente.' }, 400);
        }
        group.messages = [...(group.messages || []), message].slice(-200);
        group.updatedAt = message.createdAt;
        group.revision += 1;
        await this.commit(group);
        return json(message);
      }
    }

    if (collection === 'cats' && subcollection === 'comments') {
      if (request.method === 'POST' && itemId) {
        const owner = group.members[itemId];
        if (!owner) {
          return json({ error: 'El miembro ya no está en el grupo.' }, 404);
        }
        let body;
        try {
          body = await request.json();
        } catch {
          body = {};
        }
        const comment = normalizeComment(body.comment || body);
        if (!comment) {
          return json({ error: 'El comentario necesita texto y autor.' }, 400);
        }
        owner.catComments = [...(owner.catComments || []), comment].slice(-50);
        group.updatedAt = comment.createdAt;
        group.revision += 1;
        await this.commit(group);
        return json(comment);
      }
    }

    return json({ error: 'Método no permitido.' }, 405);
  }
}

async function createGroup(request, env) {
  let body;
  try {
    body = await request.json();
  } catch {
    body = {};
  }
  const member = normalizeMember(body.member);
  if (!member) return json({ error: 'El miembro necesita id.' }, 400);
  member.lastSeen = nowIso();
  member.updatedAt = member.lastSeen;
  const code = generateCode();
  const createUrl = new URL(`/groups/${code}/sync`, request.url);
  const authHeader = request.headers.get('Authorization');
  const headers = {
    'Content-Type': 'application/json; charset=utf-8',
    'X-Group-Create': '1',
  };
  if (authHeader) headers.Authorization = authHeader;
  const createRequest = new Request(createUrl, {
    method: 'POST',
    headers,
    body: JSON.stringify({ member }),
  });
  return forwardToRoom(createRequest, env, code);
}

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders() });
    }
    const url = new URL(request.url);
    if (request.method === 'GET' && url.pathname === '/health') {
      return json({
        ok: true,
        service: 'aplideber-group-sync',
        version: 4,
        serverTime: nowIso(),
        memberTtlSeconds: Math.round(memberTtlMs(env) / 1000),
      });
    }
    const unauthorized = checkAuth(request, env);
    if (unauthorized) return unauthorized;

    const match = url.pathname.match(
      /^\/groups(?:\/([^/]+))?(?:\/(tasks|members|sync|snapshot|events|messages|cats)(?:\/([^/]+)(?:\/([^/]+))?)?)?\/?$/,
    );
    if (!match) return json({ error: 'Ruta no encontrada.' }, 404);
    if (request.method === 'POST' && !match[1]) {
      return createGroup(request, env);
    }
    const code = normalizeCode(match[1] || '');
    if (!CODE_PATTERN.test(code)) {
      return json(
        { error: 'El código debe tener entre 4 y 12 letras o números.' },
        400,
      );
    }
    return forwardToRoom(request, env, code);
  },
};
