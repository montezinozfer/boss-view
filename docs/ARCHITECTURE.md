# Arquitectura

## Visión de producto

Una app para operar la pantalla de un servicio o evento en vivo: letras de canciones sobre
fondos de video, versículos, anuncios, y una pantalla de escenario para quien está al frente.

**Usuario principal:** voluntario de medios de una iglesia, sin formación técnica, operando con teclado.

**Diferencia frente a lo que existe:**

| | ProPresenter | FreeShow | OpenLP | BossView |
|---|---|---|---|---|
| Licencia | Comercial, suscripción | Open source | Open source | Open source |
| Tecnología | Nativa | Electron | Python/Qt | Swift nativo |
| Foco | Todo | Todo, multiplataforma | Letras y Biblia | Lo esencial, rápido y estable en Mac |

**Principios:** estabilidad en vivo antes que funciones; teclado primero; arranca al instante;
los archivos del usuario son suyos (formato abierto y legible).

## Funcionalidad de la v1

1. Biblioteca de presentaciones (canciones) y playlists (el orden del servicio).
2. Rejilla de slides: clic o teclado para enviar a pantalla.
3. Editor de texto de slides con temas (fuente, tamaño, contorno, sombra, posición).
4. Fondos de video en loop e imágenes, independientes del texto.
5. Capas con botones de limpiar: fondo, slide, mensajes, todo.
6. Salida a pantalla completa en un segundo monitor, con transiciones.
7. Stage display: slide actual y siguiente, reloj, temporizadores, notas.
8. Biblia con traducciones de dominio público e importación.
9. Importar letras desde texto plano.

Fuera de la v1: NDI, Syphon, DeckLink, control remoto, MIDI/OSC, importar `.pro`, PowerPoint/Keynote,
varias salidas de audiencia, edge blending, integraciones (Planning Center, CCLI SongSelect).

## Módulos

```
┌────────────────────────────────────────────────────────────┐
│ App  (SwiftUI + AppKit)                                    │
│  Ventana de control · editor · ajustes · atajos            │
└───────────────┬───────────────────────────┬────────────────┘
                │                           │
┌───────────────▼────────────────┐          │
│ BossViewRender  (solo macOS)   │          │
│  DisplayManager                │          │
│  OutputWindowController        │          │
│  OutputCompositor (CALayer)    │          │
│  BackgroundLayer (AVFoundation)│          │
│  SlideTextLayer (Core Text)    │          │
│  ThumbnailRenderer             │          │
└───────────────┬────────────────┘          │
                │                           │
┌───────────────▼───────────────────────────▼────────────────┐
│ BossViewCore  (solo Foundation; se prueba en Linux)        │
│  Modelos · LiveController · formato de archivo · importers │
└────────────────────────────────────────────────────────────┘
```

Dependencias en una sola dirección: `App → Render → Core`.

### BossViewCore

Solo Foundation. Aquí vive toda la lógica que se pueda probar sin pantalla.

- **Modelos** (`struct`, `Codable`, `Sendable`):
  - `Presentation`: título, autor, copyright, `Theme`, lista de `Slide`, fecha de modificación.
    `resolvedSlides` devuelve los slides con el estilo ya aplicado; es lo que sale al aire.
  - `Slide`: un texto, etiqueta de grupo (Verso, Coro...), notas y `TextStyle` opcional.
    Sin estilo propio usa el del tema. Varios cuadros de texto por slide llegan en M4.
  - `TextStyle`: fuente, tamaño relativo a la altura de salida, color, contorno, sombra, alineación.
  - `Theme`: nombre y `TextStyle`. Cambiar el tema cambia todos los slides sin estilo propio.
  - `Playlist`: lista ordenada de `PlaylistItem`: cabecera, presentación (por identificador) o medio.
  - `MediaReference`: URL de un archivo. Tipo, loop y ajuste llegan con la biblioteca de medios (M5).
- **`LiveController`**: máquina de estados de lo que está al aire. Entrada: comandos
  (`go(slide)`, `next`, `previous`, `setBackground`, `clear(layer)`, `clearAll`).
  Salida: `OutputState` inmutable. Sin efectos secundarios, por eso se prueba entera en Linux.
- **`OutputState`**: qué hay en cada capa en este instante. Es el único contrato entre Core y Render.
- **`DocumentCodec`**: lee y escribe los archivos de la biblioteca (ver "Datos en disco").
- **`LibraryLayout`**: carpetas de la biblioteca y nombres de archivo seguros a partir del título.
- **`LibraryStore`** (actor): carga, guarda, renombra y borra documentos. Todo el acceso a disco
  ocurre aquí, fuera del hilo principal.
- **`Autosaver`** (actor): guarda un segundo después del último cambio; una ráfaga de cambios es
  una sola escritura. Un fallo se reintenta y se avisa en la ventana de control.
- **Importadores**: `LyricsParser` (texto plano); más adelante OpenLyrics y Biblia.

### BossViewRender

- **`DisplayManager`**: lista pantallas (`NSScreen`), observa conexiones y desconexiones, recuerda
  la asignación por identificador de pantalla.
- **`OutputWindowController`**: ventana sin bordes a pantalla completa en la pantalla asignada.
  Modo ventana para desarrollar con un solo monitor.
- **`OutputCompositor`**: recibe un `OutputState` y actualiza el árbol de capas con la transición
  indicada. Es el único que toca las capas.
- **`BackgroundLayer`**: video en loop sin cortes (`AVPlayerLooper`) e imágenes. Mantiene precargado
  el siguiente fondo para cambiar sin parpadeo.
- **`SlideTextLayer`**: dibuja texto con Core Text: relleno, contorno, sombra, ajuste a caja.
- **`ThumbnailRenderer`**: usa el mismo código de dibujo de texto para generar miniaturas en
  `CGContext`, fuera de pantalla. Lo que se ve en la rejilla es lo que sale.

### App

Solo vistas y composición. Las vistas envían comandos al `LiveController` y observan su estado.
No contienen lógica de negocio.

## Capas de salida

De atrás hacia delante. Cada una se limpia por separado.

| # | Capa | Contenido | Limpiar |
|---|---|---|---|
| 0 | Fondo | Video en loop o imagen | ⌘2 |
| 1 | Slide | Texto de la presentación | ⌘1 |
| 2 | Props | Logos y elementos persistentes (posterior a v1) | — |
| 3 | Mensajes | Avisos, temporizadores en pantalla | ⌘3 |
| 4 | Máscara | Recorte para pantallas no rectangulares (posterior a v1) | — |

"Limpiar todo" (Esc) deja negro. Sin teclas F: muchos MacBook no las tienen físicas. Los atajos son provisionales.

## Flujo de un disparo de slide

```
Tecla → Vista → LiveController.go(slide) → nuevo OutputState
      → OutputCompositor.apply(state, transition) → CATransaction → pantalla
      → StageCompositor.apply(state)               → pantalla de escenario
```

Todo en el hilo principal y sin `await`: el texto ya está en memoria y el fondo ya está cargado.
El objetivo es menos de 16 ms entre la tecla y el commit de capas.

## Concurrencia

- `@MainActor`: vistas, `LiveController`, compositores, árbol de capas.
- Fuera del hilo principal: lectura y escritura de archivos, miniaturas, carga de medios, importación.
- Los modelos son tipos de valor `Sendable`; cruzan actores sin copias defensivas.

## Datos en disco

Carpeta de biblioteca elegida por el usuario (por defecto `~/Documents/BossView/`):

```
BossView/
├── Presentations/   *.bvpres   (JSON, una presentación por archivo)
├── Playlists/       *.bvlist   (JSON)
├── Themes/          *.bvtheme  (JSON)
├── .trash/          documentos borrados (se mueven aquí, no se eliminan)
├── Media/           copias opcionales de videos e imágenes (M5)
└── Bibles/          una base por traducción (M6)
```

- JSON legible, indentado y con claves ordenadas: `{ "content": {…}, "kind": "presentation",
  "schemaVersion": 1 }`. Fechas en ISO 8601. Se puede versionar con git y sincronizar con iCloud o Dropbox.
- El archivo se llama como el título. Cambiar el título lo renombra; dos títulos iguales dan
  "Título" y "Título 2".
- Un archivo dañado, de otro tipo o de una versión más nueva se reporta y **nunca se sobrescribe**.
- Los campos desconocidos se ignoran al leer, para que una versión futura pueda añadir campos.
- Los medios se guardan por referencia (ruta relativa a la biblioteca si están dentro; bookmark si están fuera).
- Sin base de datos en la v1. El índice de búsqueda se construye en memoria al arrancar.
  La Biblia sí usará SQLite del sistema (no es una dependencia de terceros).
- Autosave con escritura atómica: se escribe en un archivo temporal y se mueve a su sitio.

## Decisiones tomadas

| Decisión | Elegido | Motivo |
|---|---|---|
| Lenguaje y UI | Swift, SwiftUI + AppKit | Acceso directo a AVFoundation, Core Text y Core Animation |
| Composición | Core Animation | Video por hardware, texto y transiciones sin escribir un motor |
| Proyecto | XcodeGen (`project.yml`) | Texto plano que la IA edita sin romper el `.pbxproj` |
| Persistencia | Archivos JSON | Abierto, legible, sin migraciones de base de datos |
| Dependencias | Ninguna | Ligereza y menos superficie de fallo |
| Sandbox | Sin sandbox, hardened runtime | Distribución directa; acceso simple a archivos de medios |
| Target | macOS 14+ | `@Observable` y APIs modernas de SwiftUI |

## Riesgos y cómo se tratan

| Riesgo | Tratamiento |
|---|---|
| Core Animation no alcanza para Syphon/NDI | El compositor queda detrás de un protocolo; se podrá renderizar el mismo árbol a textura con `CARenderer` + Metal |
| SwiftUI lento en rejillas de cientos de slides | Miniaturas cacheadas como imágenes; si no basta, `NSCollectionView` |
| Parpadeo al cambiar de video | Dos reproductores y crossfade; se valida en el spike M1 |
| Desarrollo en Linux sin poder compilar | Lógica en Core con tests en Linux; CI en macOS; verificación manual en Mac por tarea |
| Rendimiento real distinto del esperado | El spike M1 mide los presupuestos antes de construir el resto |

## Decisiones abiertas (del usuario)

1. **Licencia**: MIT (simple, compatible con SDK propietarios como NDI) o GPL-3.0 (impide forks cerrados). Propuesta: MIT.
2. **Nombre definitivo** y identificador de bundle.
3. **Versión mínima de macOS**: 14 propuesto; subirla simplifica código, bajarla amplía el parque de Macs antiguos.
4. **Idioma por defecto de la UI**: español propuesto, inglés incluido.
