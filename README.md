# Cápsula de Año Nuevo

Crea tu cápsula de Año Nuevo en 3D: tus amigos te dejan deseos con un mensaje que se abre a las 12 del 1 de enero.

**Demo en vivo:** https://Shadow10-06.github.io/capsula-de-ano-nuevo/

Es una página de un solo archivo (`index.html`) con una escena 3D hecha en [Three.js](https://threejs.org): todo (los modelos, las texturas y los sonidos) se genera con código, sin imágenes ni archivos de audio. Es gratis, sin anuncios y de código abierto: cópialo, cámbiale lo que quieras y publícalo como tuyo.

Hecho por **Shadow · [Nexo](https://nexorpbot.com)**. Es parte de una serie de tres sitios que comparten el mismo motor:

| Versión | Se abre | Repo |
|---|---|---|
| Bajo el Árbol (Navidad) | 25 de diciembre | [bajo-el-arbol](https://github.com/Shadow10-06/bajo-el-arbol) |
| Bajo la Estrella (Reyes Magos) | 6 de enero | [bajo-la-estrella](https://github.com/Shadow10-06/bajo-la-estrella) |
| Cápsula de Año Nuevo | 1 de enero, 00:00 | [capsula-de-ano-nuevo](https://github.com/Shadow10-06/capsula-de-ano-nuevo) |

## Cómo funciona

1. **Creas tu escena.** Eliges colores y adornos y recibes un **código de acceso** privado (por ejemplo `XHQS-8RPV-K2M7`). Con él entras desde cualquier teléfono.
2. **Compartes tu link.** La página te genera una imagen vertical para tu historia o estado.
3. **Tus amigos dejan regalos.** Cada quien elige la forma, el material, el color y el lazo de su caja y escribe un mensaje de hasta 400 caracteres.
4. **Los abres el día.** Antes de la fecha nadie puede leer los mensajes, ni el dueño: la base de datos simplemente no los entrega.

## Dos modos

- **Modo demo (sin configurar nada):** todo se guarda en el navegador de quien abre la página. Sirve para probarlo y ver las animaciones, incluso la apertura (hay un botón para simular la fecha).
- **Modo real (con Supabase, gratis):** los regalos se guardan en una base de datos y cualquiera con tu link puede dejarte uno.

## Publicarlo en GitHub Pages

1. Haz un fork de este repo (o súbelo a uno tuyo).
2. En el repo: **Settings → Pages → Build and deployment → Deploy from a branch → `main` / `(root)`**.
3. En un minuto queda en `https://TU_USUARIO.github.io/capsula-de-ano-nuevo/`.

## Conectar Supabase (para usarlo con tus amigos)

1. Crea una cuenta en [supabase.com](https://supabase.com) y un **proyecto nuevo** (el plan gratis alcanza).
2. Abre **SQL Editor → New query**, pega el contenido de [`schema.sql`](schema.sql) y dale **Run**. El mismo SQL sirve para las tres versiones; puedes usar un solo proyecto para las tres.
3. En **Project Settings → API** copia la **Project URL** y la **anon / publishable key**.
4. Edita el bloque `BAJO_CONFIG` al inicio de `index.html`:

```js
window.BAJO_CONFIG = {
  theme: "anonuevo",
  supabaseUrl: "https://xxxxxxxx.supabase.co",
  supabaseAnonKey: "tu-anon-key",
  siteUrl: "https://TU_USUARIO.github.io/capsula-de-ano-nuevo/",
  donate: { paypal: "https://paypal.me/tu_usuario", mercadopago: "https://link.mercadopago.com.mx/tu_link" },
  author: { name: "Tu nombre", url: "https://tu-sitio.com" },
  repo: "https://github.com/TU_USUARIO/capsula-de-ano-nuevo"
};
```

La llave *anon* es pública por diseño: las tablas tienen RLS activado sin políticas, así que solo se puede entrar por las funciones del SQL, que son las que deciden qué se entrega y cuándo.

### Seguridad, en corto

- Los códigos de acceso y los tokens para borrar un regalo se guardan como hash SHA‑256.
- `get_tree` devuelve solo el nombre, el estilo y la apariencia de las cajas. Nunca quién las dejó ni qué dicen.
- `open_gifts` exige el código del dueño y que ya sea la fecha (00:00 en la zona horaria de quien creó la escena).
- Quien deja un regalo puede borrarlo desde el mismo navegador mientras no se haya abierto.

## Personalizarlo

Todo vive en `index.html`:

- `THEMES` define textos, colores de la interfaz, cielo y las opciones de personalización de cada temporada.
- `buildTree`, `buildReyes` y `buildNewYear` construyen la pieza central en 3D.
- `makeGift` arma las cajas (formas, materiales, lazo y moño).
- `BOX_COLORS`, `RIBBONS`, `SHAPES`, `MATS` y `PATTERNS` son las listas que ve quien deja un regalo.
- `Sound` sintetiza las campanitas, los “pop” y los fuegos con WebAudio.

En el repo de desarrollo, `src/` tiene el código separado y `node build.mjs` genera las tres versiones.

## Apoyar

Si te gustó, puedes apoyarme con un donativo desde el botón ♥ de la página. ¡Gracias!

## Licencia

[MIT](LICENSE). Úsalo, cámbialo y compártelo; solo conserva el aviso de licencia.
