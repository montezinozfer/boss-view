# M1 Spike de salida

## Why
Toda la app descansa en una apuesta: que Core Animation + AVFoundation + Core Text dan una salida
fluida y ligera. Hay que comprobarlo con números antes de construir biblioteca, editor y lo demás.

## What
Una app mínima con la que se puede: elegir pantalla de salida, cargar un video que se reproduce en loop
de fondo, pegar una letra, y pasar de slide con teclado viendo el texto con contorno y sombra y un
crossfade. Más un documento con las mediciones frente a los presupuestos y la decisión de seguir o no.

## Constraints

### Must
- Flujo `Vista → LiveController → OutputState → OutputCompositor` de `docs/ARCHITECTURE.md`.
- `LiveController` y `OutputState` en `BossViewCore`, con tests que corren en Linux.
- Video: `AVQueuePlayer` + `AVPlayerLooper` + `AVPlayerLayer`.
- Texto: Core Text, tamaño relativo a la altura de salida, coordenadas normalizadas.
- Disparo de slide síncrono en el hilo principal, sin `await`.
- Reglas de "en vivo" 1 a 4 de `CLAUDE.md`.
- Modo ventana para la salida cuando solo hay una pantalla.

### Must Not
- Sin Metal, sin dependencias.
- Sin persistencia: nada se guarda en disco.
- No pulir la UI de control; es desechable.

### Out of Scope
- Biblioteca, playlists, editor, temas, miniaturas, stage display, audio, imágenes de fondo.
- Varias salidas a la vez.

## Current State
- Esqueleto de M0: paquetes `BossViewCore` y `BossViewRender`, app vacía, Makefile, CI.
- Requiere un Mac con Apple Silicon y una segunda pantalla (o adaptador HDMI simulado) para validar.

## Tasks

### T1: Modelos mínimos
**What:** `Slide` (un texto), `TextStyle` (fuente, tamaño relativo, color, contorno, sombra, alineación),
`MediaReference` (URL), `OutputLayer` (enum: background, slide), `OutputState` (fondo y slide actuales).
Todos `Codable`, `Sendable`, `Equatable`.
**Files:** `Packages/BossViewCore/Sources/BossViewCore/Models.swift`, `Packages/BossViewCore/Sources/BossViewCore/OutputState.swift`, `Packages/BossViewCore/Tests/BossViewCoreTests/ModelsTests.swift`
**Verify:** [Linux] `make test-core`

### T2: LiveController
**What:** Máquina de estados con `load(slides)`, `go(index)`, `next()`, `previous()`,
`setBackground(_)`, `clear(layer)`, `clearAll()`. Expone `state: OutputState` y `currentIndex`.
`next` en el último slide y `previous` en el primero no hacen nada. Sin dependencias de UI.
**Files:** `Packages/BossViewCore/Sources/BossViewCore/LiveController.swift`, `Packages/BossViewCore/Tests/BossViewCoreTests/LiveControllerTests.swift`
**Verify:** [Linux] `make test-core` cubre cada comando y los bordes.

### T3: Partir letra en slides
**What:** `LyricsParser.slides(from:)`: separa por líneas en blanco, recorta espacios, descarta bloques vacíos.
**Files:** `Packages/BossViewCore/Sources/BossViewCore/LyricsParser.swift`, `Packages/BossViewCore/Tests/BossViewCoreTests/LyricsParserTests.swift`
**Verify:** [Linux] `make test-core`

### T4: DisplayManager
**What:** Clase `@MainActor @Observable` que lista pantallas (id, nombre, tamaño, si es la principal)
y se actualiza con `NSApplication.didChangeScreenParametersNotification`.
**Files:** `Packages/BossViewRender/Sources/BossViewRender/DisplayManager.swift`
**Verify:** [Mac] Conectar y desconectar una pantalla actualiza la lista (log o UI de T8).

### T5: Ventana de salida
**What:** `OutputWindowController`: ventana sin bordes, fondo negro, en la pantalla indicada, por encima
de ventanas normales, sin robar el foco de teclado. Modo ventana 16:9 redimensionable. Si la pantalla
desaparece, la ventana se oculta; no salta a otra pantalla.
**Files:** `Packages/BossViewRender/Sources/BossViewRender/OutputWindowController.swift`
**Verify:** [Mac] Negro a pantalla completa en el segundo monitor; el teclado sigue en la ventana de control.

### T6: Capa de fondo con video en loop
**What:** `BackgroundLayer`: `CALayer` que contiene un `AVPlayerLayer` (aspect fill). `play(url)` y `clear()`
con fundido. Silenciado. Un archivo ilegible deja el fondo como estaba y devuelve el error.
**Files:** `Packages/BossViewRender/Sources/BossViewRender/BackgroundLayer.swift`
**Verify:** [Mac] Un loop 1080p se repite sin corte visible durante 5 minutos.

### T7: Capa de texto
**What:** `SlideTextLayer`: dibuja un `Slide` con Core Text centrado, con relleno, contorno y sombra,
escalado a la altura de la capa. `OutputCompositor`: recibe `OutputState`, lo compara con el anterior y
aplica el cambio de cada capa con crossfade de duración configurable (por defecto 0,3 s).
**Files:** `Packages/BossViewRender/Sources/BossViewRender/SlideTextLayer.swift`, `Packages/BossViewRender/Sources/BossViewRender/OutputCompositor.swift`
**Verify:** [Mac] El texto es legible sobre video claro y oscuro; el crossfade es suave.

### T8: Ventana de control
**What:** Vista con: selector de pantalla y botón de modo ventana; botón para elegir video; campo para
pegar letra; lista de slides con el actual resaltado; botones Limpiar slide, Limpiar fondo, Limpiar todo.
Teclado: flechas y espacio para avanzar o retroceder, F1/F2/Esc para limpiar.
**Files:** `App/ContentView.swift`, `App/SpikeModel.swift`, `App/BossViewApp.swift`
**Verify:** [Mac] Se opera un canto completo solo con teclado.

### T9: Instrumentación
**What:** Intervalos `os_signpost` alrededor de `LiveController.go` → `OutputCompositor.apply`.
Flag de depuración que muestra en la ventana de control el último tiempo de disparo en ms.
**Files:** `Packages/BossViewRender/Sources/BossViewRender/Signposts.swift`, `Packages/BossViewRender/Sources/BossViewRender/OutputCompositor.swift`, `App/ContentView.swift`
**Verify:** [Mac] Los intervalos aparecen en Instruments.

### T9b: Predibujado de slides
**What:** Añadida tras medir en Mac: dibujar el texto al disparar tarda 27–28 ms a 2560×1080 (objetivo < 16 ms).
Los slides se dibujan en segundo plano al cargar la letra y al cambiar el tamaño de la salida, y se guardan
recortados a la zona del texto, con un tope de memoria. Disparar solo cambia una imagen ya hecha por otra.
Si un slide aún no está listo, se dibuja en el momento como antes.
**Files:** `Packages/BossViewRender/Sources/BossViewRender/SlideTextLayer.swift`, `Packages/BossViewRender/Sources/BossViewRender/OutputCompositor.swift`, `App/SpikeModel.swift`
**Verify:** [Mac] A pantalla completa, el tiempo de disparo mostrado baja de 16 ms; el texto se ve igual que antes.

### T10: Medición y decisión
**What:** Medir en build Release cada presupuesto de `CLAUDE.md` con Instruments y Monitor de Actividad.
Registrar el Mac, la versión de macOS, los archivos de prueba y los resultados. Concluir: seguir, o qué cambiar.
**Files:** `docs/spike-results.md`
**Verify:** El documento tiene un número medido por cada presupuesto y una decisión.

## Validation
[Mac, build Release, segunda pantalla a 1080p60]
- Loop de video durante 30 minutos pasando slides cada pocos segundos: sin cortes ni frames perdidos visibles.
- Desconectar y reconectar la pantalla de salida: la app sigue viva y la salida no aparece en la pantalla del operador.
- Cargar un archivo que no es video: aviso en control, salida intacta.
- `docs/spike-results.md` completo y `docs/ROADMAP.md` actualizado con la decisión.
