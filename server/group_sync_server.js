'use strict';

const crypto = require('crypto');
const fs = require('fs');
const http = require('http');
const path = require('path');

const PORT = Number(process.env.PORT || 8080);
const API_KEY = (process.env.APLIDEBER_API_KEY || '').trim();
const DATA_FILE = process.env.APLIDEBER_DATA_FILE
  ? path.resolve(process.env.APLIDEBER_DATA_FILE)
  : path.join(__dirname, 'data', 'groups.json');
const MEMBER_TTL_MS = Math.max(
  15000,
  Number(process.env.APLIDEBER_MEMBER_TTL_SECONDS || 180) * 1000,
);
const MAX_BODY_BYTES = 1024 * 1024;
const GROUP_CODE_PATTERN = /^[A-Z0-9]{4,12}$/;
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

function nowIso() {
  return new Date().toISOString();
}

function normalizeCode(value) {
  return String(value || '')
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '');
}

function emptyDatabase() {
  return { version: 4, groups: {} };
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

function normalizeDate(value) {
  const parsed = Date.parse(String(value || ''));
  return Number.isFinite(parsed) ? new Date(parsed).toISOString() : nowIso();
}

function normalizeComments(raw, fallback = []) {
  const comments = Array.isArray(raw) ? raw : fallback;
  return comments
    .filter((item) => item && typeof item === 'object')
    .map((item) => ({
      id: limitText(item.id, 80),
      memberId: limitText(item.memberId, 80),
      memberName: limitText(item.memberName || 'Estudiante', 40) || 'Estudiante',
      text: limitText(item.text, 300),
      createdAt: normalizeDate(item.createdAt),
    }))
    .filter((item) => item.id && item.text)
    .slice(-50);
}

function normalizeMember(raw, previous = null, options = {}) {
  if (!raw || typeof raw !== 'object') return null;
  const id = String(raw.id || '').trim();
  if (!id) return null;
  const seenAt = normalizeDate(raw.lastSeen || raw.updatedAt);
  const hasCatName = Object.prototype.hasOwnProperty.call(raw, 'catName');
  const hasCatStyle = Object.prototype.hasOwnProperty.call(raw, 'catStyleId');
  const hasComments = Object.prototype.hasOwnProperty.call(raw, 'catComments');
  const incomingComments = hasComments ? normalizeComments(raw.catComments) : [];
  const preserveCat = options.preserveCat === true;
  const preserveComments = options.preserveComments === true;
  const catName = hasCatName && limitText(raw.catName, 24)
    ? limitText(raw.catName, 24)
    : previous?.catName || 'Gatito';
  const catStyleId = hasCatStyle && CAT_STYLES.has(String(raw.catStyleId))
    ? String(raw.catStyleId)
    : previous?.catStyleId || 'black';
  const catComments = incomingComments.length
    ? incomingComments
    : previous?.catComments || [];
  return {
    id,
    name: limitText(raw.name, 40),
    email: limitText(raw.email, 120),
    lastSeen: seenAt,
    updatedAt: seenAt,
    catName: preserveCat && previous ? previous.catName : catName,
    catStyleId: preserveCat && previous ? previous.catStyleId : catStyleId,
    catComments: preserveComments ? previous?.catComments || [] : catComments,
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
  const memberId = limitText(raw.memberId || raw.actorId, 80);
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
    createdAt: normalizeDate(raw.createdAt),
    isCat: raw.isCat === true,
    pinned: raw.pinned === true,
  };
}

/// Fija/desfija (pinned = true/false) o elimina (pinned = null) un mensaje.
/// Cualquier miembro del grupo puede hacerlo.
function applyMessageChange(group, messageId, actorId, pinned) {
  if (!actorId || !group.members[actorId]) {
    return {
      status: 403,
      error: 'Solo los miembros del grupo pueden cambiar mensajes.',
    };
  }
  const messages = Array.isArray(group.messages) ? group.messages : [];
  const index = messages.findIndex((item) => item.id === messageId);
  if (index < 0) {
    return { status: 404, error: 'El mensaje no existe o ya fue eliminado.' };
  }
  let body;
  if (pinned === null) {
    messages.splice(index, 1);
    body = { ok: true };
  } else {
    messages[index] = { ...messages[index], pinned };
    body = messages[index];
  }
  group.messages = messages;
  group.updatedAt = nowIso();
  group.revision += 1;
  return { body };
}

function normalizeComment(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const memberId = limitText(raw.memberId || raw.actorId, 80);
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
    createdAt: normalizeDate(raw.createdAt),
  };
}

function normalizeGroup(code, raw) {
  const group = raw && typeof raw === 'object' ? raw : {};
  const tasks = {};
  const members = {};
  const messages = [];
  for (const [id, task] of Object.entries(group.tasks || {})) {
    const normalized = normalizeTask({ ...task, id }, code);
    if (normalized) tasks[normalized.id] = normalized;
  }
  for (const [id, member] of Object.entries(group.members || {})) {
    const normalized = normalizeMember({ ...member, id });
    if (normalized) members[normalized.id] = normalized;
  }
  for (const raw of Array.isArray(group.messages) ? group.messages : []) {
    const message = normalizeMessage(raw);
    if (message) messages.push(message);
  }
  return {
    code,
    createdAt: String(group.createdAt || nowIso()),
    updatedAt: String(group.updatedAt || nowIso()),
    revision: Number.isFinite(group.revision) ? Number(group.revision) : 0,
    tasks,
    members,
    messages: messages.slice(-200),
  };
}

function loadDatabase() {
  try {
    const parsed = JSON.parse(fs.readFileSync(DATA_FILE, 'utf8'));
    const groups = {};
    for (const [rawCode, rawGroup] of Object.entries(parsed.groups || {})) {
      const code = normalizeCode(rawCode);
      if (GROUP_CODE_PATTERN.test(code)) {
        groups[code] = normalizeGroup(code, rawGroup);
      }
    }
    return { version: 4, groups };
  } catch {
    return emptyDatabase();
  }
}

let database = loadDatabase();
let persistInProgress = false;
const eventListeners = new Map();

function persistNow() {
  if (persistInProgress) return;
  persistInProgress = true;
  try {
    fs.mkdirSync(path.dirname(DATA_FILE), { recursive: true });
    const temporary = `${DATA_FILE}.tmp`;
    fs.writeFileSync(temporary, JSON.stringify(database, null, 2), 'utf8');
    fs.renameSync(temporary, DATA_FILE);
  } catch (error) {
    console.error('No se pudo guardar la base de grupos:', error.message);
  } finally {
    persistInProgress = false;
  }
}

function findGroup(code) {
  const group = database.groups[code];
  if (!group) return null;
  if (!Array.isArray(group.messages)) group.messages = [];
  return group;
}

function createGroup(code) {
  const timestamp = nowIso();
  const group = {
    code,
    createdAt: timestamp,
    updatedAt: timestamp,
    revision: 0,
    tasks: {},
    members: {},
    messages: [],
  };
  database.groups[code] = group;
  return group;
}

function pruneMembers(group) {
  const cutoff = Date.now() - MEMBER_TTL_MS;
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

function storeMember(group, member) {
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
    group.updatedAt = member.updatedAt || nowIso();
    group.revision += 1;
  }
  return changed;
}

function touchMember(group, rawMember, options = {}) {
  const previous = group.members[String(rawMember?.id || '').trim()];
  const member = normalizeMember(rawMember, previous, {
    preserveCat: true,
    preserveComments: true,
    ...options,
  });
  if (!member) return { member: null, changed: false };
  member.lastSeen = nowIso();
  member.updatedAt = member.lastSeen;
  return { member, changed: storeMember(group, member) };
}

function applyMemberPatch(group, rawMember, actorId) {
  if (!rawMember || typeof rawMember !== 'object') {
    return { status: 400, error: 'El miembro necesita id.' };
  }
  const targetId = String(
    rawMember.id || rawMember.memberId || actorId || '',
  ).trim();
  if (actorId && targetId && actorId !== targetId) {
    return {
      status: 403,
      error: 'El memberId no coincide con el miembro destino.',
    };
  }
  if (!targetId) return { status: 400, error: 'El miembro necesita id.' };
  const previous = group.members[targetId];
  const base = previous || normalizeMember({ ...rawMember, id: targetId });
  if (!base) return { status: 400, error: 'El miembro necesita id.' };
  const has = (key) => Object.prototype.hasOwnProperty.call(rawMember, key);
  const catName = has('catName')
    ? limitText(rawMember.catName, 24) || base.catName
    : base.catName;
  const catStyleId =
    has('catStyleId') && CAT_STYLES.has(String(rawMember.catStyleId))
      ? String(rawMember.catStyleId)
      : base.catStyleId;
  const timestamp = nowIso();
  const member = {
    ...base,
    id: targetId,
    name: has('name') ? limitText(rawMember.name, 40) : base.name,
    email: has('email') ? limitText(rawMember.email, 120) : base.email,
    catName,
    catStyleId,
    catComments: previous?.catComments || [],
    lastSeen: timestamp,
    updatedAt: timestamp,
  };
  const changed = storeMember(group, member);
  return { member, changed };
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

function snapshotFor(group) {
  return {
    code: group.code,
    revision: group.revision,
    createdAt: group.createdAt,
    updatedAt: group.updatedAt,
    serverTime: nowIso(),
    memberTtlSeconds: Math.round(MEMBER_TTL_MS / 1000),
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

function broadcastRevision(group) {
  const listeners = eventListeners.get(group.code);
  if (!listeners || listeners.size === 0) return;
  const data = `event: revision\ndata: ${eventPayload(group)}\n\n`;
  for (const res of listeners) {
    if (!res.writableEnded && !res.destroyed) res.write(data);
  }
}

function openEventStream(req, res, group) {
  res.writeHead(200, {
    'Content-Type': 'text/event-stream; charset=utf-8',
    'Cache-Control': 'no-cache, no-transform',
    Connection: 'keep-alive',
    'X-Accel-Buffering': 'no',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Actor-Id',
  });
  res.write('retry: 2000\n\n');
  res.write(`event: revision\ndata: ${eventPayload(group)}\n\n`);
  let listeners = eventListeners.get(group.code);
  if (!listeners) {
    listeners = new Set();
    eventListeners.set(group.code, listeners);
  }
  listeners.add(res);
  const heartbeat = setInterval(() => {
    if (!res.writableEnded && !res.destroyed) res.write(': ping\n\n');
  }, 15000);
  const close = () => {
    clearInterval(heartbeat);
    listeners.delete(res);
    if (listeners.size === 0) eventListeners.delete(group.code);
  };
  res.on('close', close);
  req.on('close', close);
}

function send(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Actor-Id',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
    'Cache-Control': 'no-store',
  });
  res.end(body);
}

function unauthorized(res) {
  send(res, 401, { error: 'API key inválida o ausente.' });
}

function checkAuth(req, res) {
  if (!API_KEY) return true;
  const header = String(req.headers.authorization || '');
  const expected = `Bearer ${API_KEY}`;
  const left = Buffer.from(header);
  const right = Buffer.from(expected);
  if (left.length === right.length && crypto.timingSafeEqual(left, right)) {
    return true;
  }
  unauthorized(res);
  return false;
}

function readJson(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        reject(new Error('El cuerpo de la petición es demasiado grande.'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (chunks.length === 0) return resolve({});
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch {
        reject(new Error('El cuerpo debe ser JSON válido.'));
      }
    });
    req.on('error', reject);
  });
}

function generateCode() {
  for (let attempt = 0; attempt < 100; attempt += 1) {
    let code = '';
    for (let index = 0; index < 6; index += 1) {
      code += CODE_ALPHABET[crypto.randomInt(CODE_ALPHABET.length)];
    }
    if (!database.groups[code]) return code;
  }
  throw new Error('No se pudo generar un código de grupo único.');
}

async function handleCreateGroup(req, res) {
  const body = await readJson(req);
  const member = normalizeMember(body.member);
  if (!member) {
    send(res, 400, { error: 'El miembro necesita id.' });
    return;
  }
  const code = generateCode();
  const group = createGroup(code);
  member.lastSeen = nowIso();
  member.updatedAt = member.lastSeen;
  const changed = storeMember(group, member);
  persistNow();
  if (changed) broadcastRevision(group);
  send(res, 201, snapshotFor(group));
}

async function handleSync(req, res, group) {
  const body = await readJson(req);
  if (!String(body.member?.id || '').trim()) {
    send(res, 400, { error: 'El miembro necesita id.' });
    return;
  }
  const touched = touchMember(group, body.member);
  if (touched.changed) {
    persistNow();
    broadcastRevision(group);
  }
  send(res, 200, snapshotFor(group));
}

async function handleTaskUpsert(req, res, group, code) {
  const body = await readJson(req);
  const task = normalizeTask(body, code);
  if (!task) {
    send(res, 400, {
      error: 'La tarea debe tener id y ser de tipo grupal (scope=group).',
    });
    return;
  }
  task.updatedAt = nowIso();
  group.tasks[task.id] = task;
  group.updatedAt = task.updatedAt;
  group.revision += 1;
  persistNow();
  broadcastRevision(group);
  send(res, 200, task);
}

function handleTaskDelete(res, group, taskId) {
  if (!group.tasks[taskId]) {
    send(res, 404, { error: 'La tarea no existe en este grupo.' });
    return;
  }
  delete group.tasks[taskId];
  group.updatedAt = nowIso();
  group.revision += 1;
  persistNow();
  broadcastRevision(group);
  send(res, 200, { ok: true, revision: group.revision });
}

async function handleMemberDelete(req, res, group, memberId, url) {
  const body = await readJson(req);
  const actorId = String(
    url.searchParams.get('actorId') ||
      body.actorId ||
      req.headers['x-actor-id'] ||
      '',
  ).trim();
  if (actorId && actorId !== memberId) {
    send(res, 403, { error: 'El actorId no coincide con el miembro que se elimina.' });
    return;
  }
  if (!group.members[memberId]) {
    send(res, 200, { ok: true });
    return;
  }
  delete group.members[memberId];
  group.updatedAt = nowIso();
  group.revision += 1;
  persistNow();
  broadcastRevision(group);
  send(res, 200, { ok: true, revision: group.revision });
}

async function handleMessagePost(req, res, group, actorId) {
  const body = await readJson(req);
  const raw = body.message && typeof body.message === 'object' ? body.message : body;
  const memberId = String(body.actorId || raw.actorId || actorId || '').trim();
  if (!memberId) {
    send(res, 400, { error: 'Falta el actorId del remitente.' });
    return;
  }
  if (String(raw.memberId || '').trim() && raw.memberId !== memberId) {
    send(res, 403, { error: 'No puedes enviar un mensaje como otro miembro.' });
    return;
  }
  const message = normalizeMessage({ ...raw, memberId });
  if (!message) {
    send(res, 400, { error: 'El mensaje necesita texto y remitente.' });
    return;
  }
  if (!group.members[message.memberId]) {
    send(res, 403, { error: 'El remitente no pertenece al grupo.' });
    return;
  }
  group.messages = [...(group.messages || []), message].slice(-200);
  group.updatedAt = message.createdAt;
  group.revision += 1;
  persistNow();
  broadcastRevision(group);
  send(res, 200, message);
}

async function handleCatCommentPost(req, res, group, ownerId, actorId) {
  const owner = group.members[ownerId];
  if (!owner) {
    send(res, 404, {
      error:
        'El gato de ese miembro ya no está disponible. Sincroniza el grupo e inténtalo de nuevo.',
    });
    return;
  }
  const body = await readJson(req);
  const raw = body.comment && typeof body.comment === 'object' ? body.comment : body;
  const memberId = String(body.actorId || raw.actorId || actorId || '').trim();
  if (!memberId) {
    send(res, 400, { error: 'Falta el actorId del autor.' });
    return;
  }
  if (String(raw.memberId || '').trim() && raw.memberId !== memberId) {
    send(res, 403, { error: 'El autor del comentario no pertenece al grupo.' });
    return;
  }
  const comment = normalizeComment({ ...raw, memberId });
  if (!comment) {
    send(res, 400, { error: 'El comentario necesita texto y autor.' });
    return;
  }
  if (!group.members[comment.memberId]) {
    send(res, 403, { error: 'El autor del comentario no pertenece al grupo.' });
    return;
  }
  const explicitActor = String(
    raw.actorId || body.actorId || req.headers['x-actor-id'] || '',
  ).trim();
  if (explicitActor && explicitActor !== comment.memberId) {
    send(res, 403, {
      error:
        comment.memberId === ownerId
          ? 'No puedes suplantar al dueño del gato.'
          : 'El autor del comentario no pertenece al grupo.',
    });
    return;
  }
  if (comment.memberId !== ownerId) {
    send(res, 403, {
      error: 'Solo el dueño del gato puede cambiar su comentario.',
    });
    return;
  }
  owner.catComments = [...(owner.catComments || []), comment].slice(-50);
  group.updatedAt = comment.createdAt;
  group.revision += 1;
  persistNow();
  broadcastRevision(group);
  send(res, 200, comment);
}

async function routeRequest(req, res) {
  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Actor-Id',
      'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
    });
    res.end();
    return;
  }

  const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  if (req.method === 'GET' && url.pathname === '/health') {
    send(res, 200, {
      ok: true,
      service: 'aplideber-group-sync',
      version: 4,
      serverTime: nowIso(),
      memberTtlSeconds: Math.round(MEMBER_TTL_MS / 1000),
    });
    return;
  }

  if (!checkAuth(req, res)) return;

  if (req.method === 'POST' && url.pathname === '/groups') {
    await handleCreateGroup(req, res);
    return;
  }

  const match = url.pathname.match(
    /^\/groups\/([^/]+)(?:\/(tasks|members|sync|snapshot|events|messages|cats)(?:\/([^/]+)(?:\/([^/]+))?)?)?\/?$/,
  );
  if (!match) {
    send(res, 404, { error: 'Ruta no encontrada.' });
    return;
  }

  const code = normalizeCode(decodeURIComponent(match[1]));
  const collection = match[2] || '';
  const itemId = match[3] ? decodeURIComponent(match[3]) : '';
  const subcollection = match[4] || '';
  if (!GROUP_CODE_PATTERN.test(code)) {
    send(res, 400, {
      error: 'El código debe tener entre 4 y 12 letras o números.',
    });
    return;
  }

  const group = findGroup(code);
  if (!group) {
    send(res, 404, {
      error: 'El código de grupo no existe o ya no está disponible.',
    });
    return;
  }
  const pruned = pruneMembers(group);
  if (pruned) {
    group.revision += 1;
    group.updatedAt = nowIso();
    persistNow();
    broadcastRevision(group);
  }
  const headerActorId = String(
    req.headers['x-actor-id'] || '',
  ).trim();

  if (req.method === 'POST' && collection === 'sync') {
    await handleSync(req, res, group);
    return;
  }

  if (req.method === 'GET' && collection === 'events') {
    openEventStream(req, res, group);
    return;
  }

  if (req.method === 'GET' && collection === 'snapshot') {
    send(res, 200, snapshotFor(group));
    return;
  }

  if (collection === 'tasks') {
    if (req.method === 'GET' && !itemId) {
      send(res, 200, sortedTasks(group));
      return;
    }
    if (req.method === 'POST' && !itemId) {
      await handleTaskUpsert(req, res, group, code);
      return;
    }
    if (req.method === 'DELETE' && itemId) {
      handleTaskDelete(res, group, itemId);
      return;
    }
  }

  if (collection === 'members') {
    if (req.method === 'GET' && !itemId) {
      send(res, 200, sortedMembers(group));
      return;
    }
    if (req.method === 'POST' && !itemId) {
      const body = await readJson(req);
      const rawMember = body.member || body;
      const claimedActorId = String(
        body.actorId || rawMember?.actorId || headerActorId || '',
      ).trim();
      const result = applyMemberPatch(group, rawMember, claimedActorId);
      if (result.error) {
        send(res, result.status, { error: result.error });
        return;
      }
      if (result.changed) {
        persistNow();
        broadcastRevision(group);
      }
      send(res, 200, result.member);
      return;
    }
    if (req.method === 'DELETE' && itemId) {
      await handleMemberDelete(req, res, group, itemId, url);
      return;
    }
  }

  if (collection === 'messages') {
    if (req.method === 'GET' && !itemId) {
      send(res, 200, sortedMessages(group));
      return;
    }
    if (req.method === 'POST' && !itemId) {
      await handleMessagePost(req, res, group, headerActorId);
      return;
    }
    if ((req.method === 'POST' || req.method === 'DELETE') && itemId) {
      const body = await readJson(req);
      const actorId = String(
        url.searchParams.get('actorId') || body.actorId || headerActorId || '',
      ).trim();
      const result = applyMessageChange(
        group,
        itemId,
        actorId,
        req.method === 'DELETE' ? null : body.pinned === true,
      );
      if (result.error) {
        send(res, result.status, { error: result.error });
        return;
      }
      persistNow();
      broadcastRevision(group);
      send(res, 200, result.body);
      return;
    }
  }

  if (collection === 'cats' && subcollection === 'comments') {
    if (req.method === 'POST' && itemId) {
      await handleCatCommentPost(req, res, group, itemId, headerActorId);
      return;
    }
  }

  send(res, 405, { error: 'Método no permitido.' });
}

const server = http.createServer((req, res) => {
  routeRequest(req, res).catch((error) => {
    console.error('Error procesando la petición:', error);
    if (!res.headersSent) {
      send(res, 400, { error: error.message || 'Petición inválida.' });
    } else {
      res.end();
    }
  });
});

function shutdown() {
  persistNow();
  for (const listeners of eventListeners.values()) {
    for (const res of listeners) res.end();
  }
  eventListeners.clear();
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 3000).unref();
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);

server.listen(PORT, '0.0.0.0', () => {
  console.log(`ApliDeber group sync escuchando en http://0.0.0.0:${PORT}`);
  console.log(`Datos: ${DATA_FILE}`);
  console.log(`Miembros activos durante ${Math.round(MEMBER_TTL_MS / 1000)} s.`);
  if (API_KEY) {
    console.log('Autenticación Bearer activada con APLIDEBER_API_KEY.');
  } else {
    console.log('Sin autenticación. Define APLIDEBER_API_KEY en producción.');
  }
});
