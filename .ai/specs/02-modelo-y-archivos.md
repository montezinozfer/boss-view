# M2 Modelo y archivos

## Why
El spike no guarda nada: al cerrar la app se pierde la letra. Antes de construir la biblioteca y la
rejilla (M3) hace falta decidir cómo es una canción, cómo es el orden de un servicio y cómo se guardan
en disco, de forma que cerrar la app nunca pierda trabajo.

## What
En `BossViewCore`: los modelos de presentación, tema y playlist; un formato de archivo JSON con versión;
una biblioteca en disco que lee, guarda, renombra y borra sin perder datos; y guardado automático.
Todo con tests que corren en Linux. Al final, la app del spike guarda la letra cargada y la recupera
al volver a abrir.

## Decisiones de diseño

- **Un slide tiene un solo texto.** Varios cuadros de texto por slide quedan para M4 (editor). El
  archivo lleva `schemaVersion` para poder migrar.
- **El estilo vive en el tema de la presentación.** Un slide solo guarda estilo propio si se aparta
  del tema (`style` opcional). Cambiar el tema cambia todos los slides que no tienen estilo propio.
- **Un archivo por presentación**, con nombre derivado del título. El `id` interno (UUID) es la
  identidad; el nombre de archivo es solo para que el usuario lo reconozca.
- **Borrar mueve a `.trash/` dentro de la biblioteca**, no elimina. Se vacía a mano.
- **Un archivo ilegible nunca tumba la carga.** Se salta, se informa y no se sobrescribe.
- **Un archivo de una versión más nueva no se abre ni se sobrescribe.**

## Constraints

### Must
- Todo en `BossViewCore`, solo Foundation, con tests en Linux (`make test-core`).
- Modelos: `struct`, `Codable`, `Sendable`, `Equatable`.
- JSON legible: indentado, claves ordenadas (diffs limpios en git), con `schemaVersion`.
- Escritura atómica: escribir a un temporal y reemplazar.
- Lectura y escritura fuera del hilo principal (un `actor`).
- Estructura de carpetas de `docs/ARCHITECTURE.md`: `Presentations/`, `Playlists/`, `Themes/`.

### Must Not
- Sin dependencias. Sin base de datos.
- No cambiar `OutputState` ni el contrato con el renderer, salvo la línea indicada en T1.
- No tocar la UI de control más allá de T9.

### Out of Scope
- Interfaz de biblioteca, playlist y rejilla (M3). Búsqueda e índice (M3).
- Editor, varios cuadros de texto por slide, gestión de temas en la UI (M4).
- Medios dentro de la biblioteca, rutas relativas y bookmarks (M5). `MediaReference` no cambia.
- Importar OpenLyrics u otros formatos. Sincronización y conflictos de iCloud.

## Current State
- `Models.swift`: `Slide` (id, text, style obligatorio), `TextStyle`, `MediaReference`.
- `LiveController.load(_ slides: [Slide])`; `LyricsParser.slides(from:)`.
- El renderer lee `slide.style` en `SlideTextLayer.swift`.
- `App/SpikeModel.swift` carga la letra en memoria; nada se guarda.

## Tasks

### T1: Slide con grupo, notas y estilo opcional
**What:** `Slide` gana `group: String?` (Verso, Coro...) y `notes: String`; `style` pasa a ser
`TextStyle?`. El renderer usa `slide.style ?? .default` (una línea). Los JSON sin esos campos se
siguen leyendo.
**Files:** `Models.swift`, `ModelsTests.swift`, `BossViewRender/SlideTextLayer.swift`
**Verify:** [Linux] `make test-core`. [Mac] `make build` compila.

### T2: Presentation y Theme
**What:** `Theme` (id, nombre, `TextStyle`). `Presentation` (id, título, autor y copyright opcionales,
tema, slides, fecha de modificación). `Presentation.resolvedSlides`: los slides con el estilo del tema
aplicado donde no hay estilo propio. Constructor desde título y letra en texto plano.
**Files:** `Presentation.swift`, `PresentationTests.swift`, `LyricsParser.swift` (los slides importados ya no llevan estilo propio)
**Verify:** [Linux] `make test-core`

### T3: LiveController carga presentaciones
**What:** `load(_ presentation: Presentation)` usa `resolvedSlides`, de modo que lo que sale al aire
siempre lleva estilo. Se mantiene `load(_ slides:)`.
**Files:** `LiveController.swift`, `LiveControllerTests.swift`
**Verify:** [Linux] `make test-core`

### T4: Playlist
**What:** `Playlist` (id, título, fecha, items). Un item es una cabecera (texto), una referencia a
presentación (por id) o un medio. Operaciones: añadir, mover, quitar.
**Files:** `Playlist.swift`, `PlaylistTests.swift`
**Verify:** [Linux] `make test-core`

### T5: Formato de archivo con versión
**What:** `DocumentCodec`: codifica y decodifica `Presentation`, `Playlist` y `Theme` dentro de un
sobre `{ schemaVersion, ... }`. JSON indentado con claves ordenadas y fechas ISO 8601. Errores con
tipo: datos corruptos, versión más nueva que la soportada. Campos desconocidos se ignoran.
**Files:** `DocumentCodec.swift`, `DocumentCodecTests.swift`
**Verify:** [Linux] `make test-core`, incluido un test con un JSON de ejemplo fijo (el formato no
cambia sin querer).

### T6: Carpetas y nombres de archivo
**What:** `LibraryLayout`: rutas de `Presentations/`, `Playlists/`, `Themes/`, `.trash/` y extensiones
`.bvpres`, `.bvlist`, `.bvtheme`. Nombre de archivo seguro a partir del título (sin `/`, `:`, ni
caracteres de control; longitud acotada; vacío → "Sin título") y resolución de colisiones (`Título 2`).
**Files:** `LibraryLayout.swift`, `LibraryLayoutTests.swift`
**Verify:** [Linux] `make test-core`

### T7: Biblioteca en disco
**What:** `LibraryStore` (actor): crear la estructura si falta; cargar todas las presentaciones y
playlists devolviendo también la lista de archivos que no se pudieron leer; guardar con escritura
atómica; renombrar el archivo cuando cambia el título; borrar moviendo a `.trash/`.
**Files:** `LibraryStore.swift`, `LibraryStoreTests.swift`
**Verify:** [Linux] `make test-core` sobre carpetas temporales: ida y vuelta, archivo corrupto que no
rompe la carga ni se sobrescribe, colisión de nombres, borrado recuperable.

### T8: Guardado automático
**What:** `Autosaver` (actor): recibe documentos modificados, espera un intervalo sin cambios
(1 s por defecto, con reloj inyectable para tests) y guarda el último estado. `flush()` guarda ya lo
pendiente, para llamarlo al cerrar. Un fallo de escritura se devuelve, no se traga, y se reintenta en
el siguiente cambio.
**Files:** `Autosaver.swift`, `AutosaverTests.swift`
**Verify:** [Linux] `make test-core`: varios cambios seguidos producen una sola escritura; `flush`
no pierde el último cambio.

### T9: La app del spike guarda y recupera
**What:** "Cargar letra" crea una presentación y la guarda en `~/Documents/BossView/`. Al abrir la
app se carga la última presentación guardada. Al cerrar se hace `flush`.
**Files:** `App/SpikeModel.swift`, `App/BossViewApp.swift`
**Verify:** [Mac] Cargar una letra, cerrar la app, abrirla: la letra y los slides siguen ahí. El
archivo `.bvpres` se abre en un editor de texto y se lee.

## Validation
- [Linux] `make test-core` en verde.
- [Mac] Flujo de T9. Corromper a mano el `.bvpres` y abrir la app: arranca, no se cierra y no
  sobrescribe el archivo dañado.
- `docs/ARCHITECTURE.md` actualizado con los modelos reales; `docs/ROADMAP.md` y `CLAUDE.md` con el estado.
