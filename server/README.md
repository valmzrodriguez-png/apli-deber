# Servidor de sincronización de grupos

Backend mínimo sin dependencias para compartir miembros y tareas grupales
entre dispositivos de ApliDeber.

## Ejecutar

```powershell
$env:PORT = "8080"
$env:APLIDEBER_API_KEY = "una-clave-larga"
node .\server\group_sync_server.js
```

Los datos se guardan de forma persistente en `server/data/groups.json`.
Puedes cambiar la ubicación con `APLIDEBER_DATA_FILE`.

Los miembros se consideran activos durante 180 segundos desde su último
contacto. La app envía un heartbeat cada 4 segundos mientras el modo grupal
está activo. Se puede ajustar con `APLIDEBER_MEMBER_TTL_SECONDS` (en
Cloudflare, con `MEMBER_TTL_SECONDS` en `wrangler.toml`). El valor mínimo es
15 segundos.

Los códigos de grupo solo se crean con `POST /groups`. Cualquier ruta
`/groups/:code/...` con un código inexistente devuelve un `404` real con
`{ "error": "El código de grupo no existe o ya no está disponible." }`; el
servidor nunca crea grupos de forma implícita al consultarlos.

## Configurar la app

En la app entra a **Más → Plan grupal**. Si aparece el aviso **Solo modo
local**, pulsa **Configurar servidor** e introduce:

- **URL:** la dirección donde esté ejecutándose este backend.
- **API key:** el mismo valor de `APLIDEBER_API_KEY`, si lo definiste.

La configuración se guarda en el dispositivo y se puede cambiar sin
recompilar. Todos los teléfonos deben usar exactamente la misma URL.

En un emulador Android puedes usar `http://10.0.2.2:8080`. En teléfonos
físicos usa la IP de la computadora en la misma red, por ejemplo
`http://192.168.1.20:8080`, y permite el puerto en el firewall.

Para producción publica el backend con HTTPS y define una API key larga.
En builds de producción no conviene mantener HTTP sin cifrar.

También puedes compilar con valores por defecto:

```powershell
flutter run `
  --dart-define=APLIDEBER_API_URL=https://aplideber-grupos.valmzrodriguez.workers.dev `
  --dart-define=APLIDEBER_API_KEY=una-clave-larga
```

La app ya usa `https://aplideber-grupos.valmzrodriguez.workers.dev` como valor
por defecto. La configuración guardada desde la app tiene prioridad, pero las
URLs de ese Worker se normalizan automáticamente.

## Funcionamiento

1. Al activar el modo grupal, cada dispositivo registra su identidad local
   con un `id` propio en el servidor.
2. Cualquier dispositivo que introduzca el mismo código se une al mismo
   espacio aislado de datos.
3. Las tareas con `scope=group` se guardan en ese espacio. Cada tarea lleva
   `completedBy` con los ids de los miembros que la marcaron; marcar una tarea
   no la elimina para los demás. Las tareas individuales nunca salen del
   almacenamiento local de la cuenta.
4. El chat del grupo, el nombre y estilo del gato de cada miembro y sus
   comentarios se guardan en el mismo espacio y llegan en el snapshot.
5. El heartbeat (`POST /sync`) solo renueva la presencia: no borra ni
   reemplaza los comentarios del gato, y conserva el nombre y el estilo que
   ya tenía el miembro.
6. El gato (nombre y estilo) solo se puede cambiar desde
   `POST /groups/:code/members` enviando el `memberId` propio. Ese `memberId`
   debe coincidir con el miembro destino; si no, la petición se rechaza con
   `403`. Se admite el parche `{ "memberId": "...", "actorId": "...",
   "catName": "...", "catStyleId": "..." }` y también el miembro completo
   usado antes. Ninguna de las dos formas reemplaza `catComments`.
7. Para enviar mensajes hay que pertenecer al grupo y estar presente
   (heartbeat vigente). Los comentarios solo se pueden publicar en el propio
   gato. Un remitente o autor ausente recibe `403`; un gato cuyo dueño ya no
   esté recibe `404`. Comentar el gato de otro miembro también recibe `403`.
8. Los mensajes pueden llevar `isCat: true` para permitir respuestas
   temáticas de gatitos en el chat; si no se envía, vale `false`.
 9. La app consulta un snapshot cada 15–30 segundos y aplica los cambios de
    otros dispositivos. Los cambios propios se envían inmediatamente.

10. Si una escritura de tarea falla, queda pendiente y se reintenta en el
    siguiente ciclo. La tarea individual no se mezcla con la cola grupal.

## Prueba manual rápida

1. Abre el mismo código de grupo en dos dispositivos o emuladores.
2. Crea una tarea grupal en el dispositivo A y márcala como completada allí.
3. En el dispositivo B confirma que la tarea sigue visible, aparece pendiente
   para B y el avance indica `1 de 2 miembros`.
4. Envía un mensaje desde A y confirma que B ve el texto, el nombre y la hora.
5. Cambia el nombre/color del gato en A, comenta A su propio gato y confirma
   que ambos ven el gato actualizado y el comentario con el nombre de su autor.

## Endpoints

- `GET /health`
- `POST /groups` — crea un grupo con código único.
- `POST /groups/:code/sync` — registra heartbeat y devuelve miembros + tareas.
- `GET /groups/:code/snapshot` — snapshot sin heartbeat.
- `GET|POST /groups/:code/tasks`
- `DELETE /groups/:code/tasks/:id`
- `GET|POST /groups/:code/members` — el `POST` admite un parche con
  `memberId`, `catName` y `catStyleId`, o el miembro completo; nunca cambia
  `catComments`.
- `DELETE /groups/:code/members/:id` — si se envía `actorId` (query, body o
  cabecera `X-Actor-Id`), debe coincidir con `:id`.
- `GET|POST /groups/:code/messages` — body `{ "message": ..., "actorId": ... }`;
  el remitente se toma del `actorId`, debe pertenecer al grupo y `isCat` es
  opcional.
- `POST /groups/:code/messages/:id` — body `{ "pinned": true|false, "actorId": ... }`;
  fija o desfija el mensaje para todo el grupo.
- `DELETE /groups/:code/messages/:id?actorId=...` — elimina el mensaje para
  todo el grupo. Ambos requieren que `actorId` sea miembro del grupo.
- `POST /groups/:code/cats/:memberId/comments` — body
  `{ "comment": ..., "actorId": ... }`; el autor se toma del `actorId`, debe
  coincidir con `:memberId`, pertenecer al grupo y el dueño debe seguir en el
  grupo.

Todas las rutas de grupos aceptan `Authorization: Bearer <APLIDEBER_API_KEY>`
cuando la variable de entorno está definida. En Cloudflare, el Worker acepta
el secret `APLIDEBER_API_KEY` y, por compatibilidad con despliegues anteriores,
también `API_KEY`. Configura el mismo valor en todos los dispositivos:

```powershell
npx wrangler secret put APLIDEBER_API_KEY --name aplideber-group-sync
npx wrangler deploy
```
