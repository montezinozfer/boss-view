# M3 Operación en vivo

## Why
La app sigue siendo el spike: una sola letra pegada en un cuadro de texto. Para usarla en un servicio
real hace falta tener varias canciones, ordenarlas para el día y dispararlas sin pensar. Es también
donde se ataca la queja más repetida de ProPresenter después de la estabilidad: que cuesta aprenderlo.

## What
Una ventana de control con tres zonas: a la izquierda la lista del servicio y la biblioteca con
búsqueda; en el centro la rejilla de slides de la canción elegida, con miniaturas; arriba la salida,
los botones de limpiar y el fondo. Se puede crear una canción pegando su letra, añadirla al servicio,
dispararla con clic o teclado y quitarla. Todo se guarda solo. El código del spike (`SpikeModel`,
`ContentView`) desaparece.

## Decisiones de diseño

- **Una sola ventana, sin modos.** No hay vista de "edición" y vista de "presentación". Lo que se ve
  es lo que se opera.
- **Elegir no es poner al aire.** Hacer clic en una canción muestra sus slides. La salida solo cambia
  al hacer clic en un slide o usar el teclado. Se puede mirar otra canción mientras una está al aire.
- **Clic en el slide que está al aire lo quita.** Queda el fondo. (Pedido en M1.)
- **Qué hace "siguiente" en el último slide es un ajuste.** Por defecto se detiene: cambiar de
  canción es un gesto aparte (⌘↓ / ⌘↑, o clic) y nada inesperado sale al aire. Con el ajuste
  "Al terminar una canción, pasar a la siguiente" activado, "siguiente" pone al aire el primer slide
  de la canción siguiente de la lista, y "anterior" en el primer slide vuelve al último de la
  canción anterior. Solo aplica si la canción al aire está en la lista actual. El ajuste se recuerda.
- **La miniatura se dibuja con el mismo código que la salida.** Lo que se ve en la rejilla es lo que
  sale. Se dibujan en segundo plano; mientras tanto la celda muestra el texto.
- **Todo lo que se puede disparar está preparado.** Se precargan los slides de la canción elegida y
  los de la que está al aire, para que ningún disparo dibuje texto en el momento.
- **La salida se controla desde la ventana de control y desde el menú**, nunca desde la pantalla de
  salida (ahí no se muestra nada que no sea el contenido). Un botón visible dice dónde está la salida
  y ⌘⇧O la oculta desde cualquier parte de la app. (Pedido en M1.)
- **Todos los atajos están en la barra de menús**, con su tecla al lado, para que se descubran solos.
- **La búsqueda ignora mayúsculas y acentos** y mira el título y la letra. "senor" encuentra "Señor".
- **Crear una canción = título + letra pegada**, con la misma regla del spike (línea en blanco o
  guion separa slides). Corregir la letra después llega con el editor (M4).
- **Añadir al servicio con doble clic, botón o menú contextual.** Reordenar arrastrando dentro de la
  lista. Arrastrar desde la biblioteca queda para después.
- **Al abrir, la salida empieza oculta** y se recuperan la lista y la canción de la última vez.

## Constraints

### Must
- La lógica de selección, búsqueda, lista y disparo vive en `BossViewCore`, con tests en Linux.
  La app solo pinta el estado y reenvía órdenes.
- Disparar sigue siendo síncrono y por debajo de 16 ms. Nada de disco ni de dibujo de texto al disparar.
- Carga de biblioteca, guardado y miniaturas fuera del hilo principal.
- Estado observable con `@Observable`; UI en `@MainActor`.
- Textos de UI en un String Catalog, español (origen) e inglés.
- Borrar una canción pide confirmación y la mueve a `.trash/`. Lo que está al aire no cambia.

### Must Not
- Sin dependencias.
- No cambiar el formato de archivo ni `OutputState`.
- No cambiar `OutputCompositor`, `BackgroundLayer`, `SlideTextLayer` ni `OutputWindowController`.
  El único archivo nuevo de Render es el de miniaturas (T12).

### Out of Scope
- Editar el texto de un slide, temas, estilos, etiquetas de grupo con color (M4).
- Bandeja de medios, imágenes de fondo, medios dentro de la lista (M5). El fondo sigue siendo
  "Elegir video…" como en el spike.
- Stage display, mensajes, relojes (M6). Biblia (M7).
- Arrastrar entre biblioteca y lista, deshacer, varias ventanas, importar otros formatos.
- Reaccionar a conectar o desconectar pantallas (M8).

## Current State
- Core: `Presentation`, `Theme`, `Playlist` (`add`, `move`, `remove`), `LibraryStore` (actor: `load`,
  `save`, `delete`), `Autosaver`, `LiveController` (`load`, `go`, `next`, `previous`, `clear`),
  `LyricsParser`, `Presentation(title:lyrics:theme:)`.
- Render: `OutputCompositor.prepare(_:)` sustituye la lista de slides preparados;
  `SlideTextRenderer.render(_:size:scale:)` es público y se puede llamar fuera del hilo principal.
- App: `SpikeModel.swift`, `ContentView.swift`, `BossViewApp.swift`. Usa `String(localized:)` pero
  **no hay String Catalog**: hoy solo existe el español.
- Atajos actuales: ⌘1 limpiar slide, ⌘2 limpiar fondo, Esc limpiar todo, flechas y espacio.

## Tasks

Las tareas T1–T5 se verifican aquí en Linux. De T6 en adelante es código de app: se escribe sin
compilar y se prueba en el Mac en dos puntos de control, tras T10 y tras T14.

### T1: El slide al aire pertenece a una presentación
**What:** `LiveController` recuerda de qué presentación son los slides cargados (`presentationID`).
Nuevo `trigger(_ index:, of presentation:)`: si ese slide ya está al aire, vacía la capa de slide;
si no, carga la presentación si es otra y lo pone al aire. `next`/`previous` no cambian.
**Files:** `LiveController.swift`, `LiveControllerTests.swift`
**Verify:** [Linux] `make test-core`

### T2: Índice de biblioteca y búsqueda
**What:** `Library`: presentaciones y listas en memoria, por identificador. Listado ordenado por
título. `search(_:)` sobre título, autor y letra, sin distinguir mayúsculas ni acentos; primero las
que coinciden en el título. El texto normalizado se calcula al insertar, no en cada tecla.
**Files:** `Library.swift`, `LibraryTests.swift`
**Verify:** [Linux] `make test-core`

### T3: La lista del servicio resuelta contra la biblioteca
**What:** `Library.entries(of:)` convierte un `Playlist` en filas listas para pintar: cabecera,
presentación, o "falta" si la presentación ya no existe. Presentación anterior y siguiente a una dada
dentro de la lista, saltando cabeceras y faltantes.
**Files:** `PlaylistEntry.swift`, `PlaylistEntryTests.swift`
**Verify:** [Linux] `make test-core`

### T4: Workspace: qué se ve y qué está al aire
**What:** `Workspace` (tipo por valor): biblioteca, lista actual, canción elegida, texto de búsqueda y
`LiveController`. Órdenes: elegir lista, elegir canción, canción anterior/siguiente, disparar slide,
siguiente/anterior, limpiar. Ajuste `advancesAcrossPresentations` (apagado por defecto): encendido,
siguiente/anterior cruzan a la canción vecina de la lista y la dejan elegida. Expone `slidesToPrepare` (canción elegida + la que está al aire).
Elegir nunca cambia `state`.
**Files:** `Workspace.swift`, `WorkspaceTests.swift`
**Verify:** [Linux] `make test-core`

### T5: Workspace: crear, renombrar, borrar y ordenar
**What:** Crear canción desde título y letra; renombrar; borrar (si estaba elegida, deja de estarlo;
si estaba al aire, sigue al aire). Crear, renombrar y borrar listas. Añadir canción o cabecera a la
lista, mover y quitar filas. Cada orden devuelve qué documentos hay que guardar o borrar, para que
la app se lo pase al `Autosaver` sin decidir nada.
**Files:** `Workspace+Editing.swift`, `WorkspaceEditingTests.swift`
**Verify:** [Linux] `make test-core`

### T6: Modelo de la app
**What:** `AppModel` (`@Observable`, `@MainActor`): tiene el `Workspace`, el `LibraryStore`, un
`Autosaver` por tipo de documento, el compositor y la ventana de salida. Carga la biblioteca al
arrancar e informa de archivos ilegibles. Cada orden se aplica al `Workspace`, se manda el estado al
compositor en el mismo turno, se llama a `prepare` y se programan los guardados. Recuerda la última
lista, la canción y el ajuste de pasar de canción en `UserDefaults`. Todavía no se usa.
**Files:** `App/AppModel.swift`
**Verify:** [Mac] en el punto de control 1.

### T7: Barra lateral
**What:** Arriba, la lista del servicio: selector de lista (nueva, renombrar, borrar), filas
reordenables, cabeceras, quitar fila. Abajo, la biblioteca con campo de búsqueda; doble clic o "+"
añade a la lista; menú contextual con renombrar y borrar (con confirmación). La canción que está al
aire lleva una marca.
**Files:** `App/SidebarView.swift`
**Verify:** [Mac] en el punto de control 1.

### T8: Rejilla de slides
**What:** Rejilla adaptable de celdas 16:9 con número y texto del slide. Borde de acento en el slide
al aire. Clic dispara; clic en el que está al aire lo quita. Estado vacío con una frase que dice qué
hacer ("Elige una canción" / "Crea tu primera canción").
**Files:** `App/SlideGridView.swift`
**Verify:** [Mac] en el punto de control 1.

### T9: Ventana principal y barra superior
**What:** `MainWindowView`: barra lateral + rejilla. Barra superior con: botón de salida que muestra
dónde está ("Salida: oculta / ventana / nombre de pantalla") y abre el selector; limpiar slide,
limpiar fondo, limpiar todo; elegir video de fondo; aviso de error en la ventana de control.
**Files:** `App/MainWindowView.swift`
**Verify:** [Mac] en el punto de control 1.

### T10: Sustituir el spike
**What:** `BossViewApp` usa `AppModel` y `MainWindowView`. Se borran `SpikeModel.swift` y
`ContentView.swift`. El guardado antes de salir se mantiene.
**Files:** `App/BossViewApp.swift`, `App/SpikeModel.swift` (borrar), `App/ContentView.swift` (borrar)
**Verify:** [Mac] **Punto de control 1.** `make run`: la canción guardada en M2 aparece en la
biblioteca; al elegirla se ven sus slides; un clic la pone al aire y otro clic la quita; elegir otra
canción no cambia la salida.

### T11: Nueva canción
**What:** Hoja "Nueva canción" (⌘N): título y letra pegada, con la regla de separación a la vista y
el número de slides que saldrán. Al aceptar se crea, se elige y se guarda. Botón para añadirla
también a la lista actual.
**Files:** `App/NewSongSheet.swift`, `App/MainWindowView.swift`
**Verify:** [Mac] en el punto de control 2.

### T12: Miniaturas
**What:** `SlideThumbnailer` en Render: dibuja un slide a tamaño de celda con
`SlideTextRenderer`, fuera del hilo principal, y guarda el resultado por contenido del slide. La
rejilla muestra la miniatura sobre negro cuando está lista.
**Files:** `BossViewRender/SlideThumbnailer.swift`, `BossViewRenderTests.swift`, `App/SlideGridView.swift`
**Verify:** [Mac] `make test`; en el punto de control 2, la miniatura coincide con la salida.

### T13: Menús y teclado
**What:** Menús "Presentación" (siguiente, anterior, canción siguiente ⌘↓, canción anterior ⌘↑,
limpiar slide ⌘1, limpiar fondo ⌘2, limpiar todo Esc, y la casilla "Al terminar una canción, pasar a
la siguiente"), "Salida" (ocultar/mostrar ⌘⇧O, pantallas) y
"Archivo" (nueva canción ⌘N, buscar ⌘F) y "Visualización" (mostrar tiempos de disparo, como en el spike). Flechas y espacio funcionan con el foco en cualquier parte
de la ventana, salvo cuando se está escribiendo en un campo de texto.
**Files:** `App/AppCommands.swift`, `App/KeyboardMonitor.swift`, `App/BossViewApp.swift`
**Verify:** [Mac] en el punto de control 2.

### T14: Textos en español e inglés
**What:** `Localizable.xcstrings` con todos los textos de la UI, español como idioma de desarrollo e
inglés traducido. `project.yml` declara el idioma de desarrollo.
**Files:** `App/Localizable.xcstrings`, `project.yml`
**Verify:** [Mac] **Punto de control 2.** Con el sistema en inglés la app sale en inglés; en español,
en español.

## Cambios durante la implementación

Lo que se apartó del texto original de esta spec, y por qué:

- **T11 se adelantó al punto de control 1.** Sin la hoja de "Nueva canción" la biblioteca
  podía quedar vacía y no habría nada que probar.
- **Las flechas actúan sobre la canción elegida (la que se ve), no sobre la que está al aire.**
  Si la elegida no es la que está al aire, "siguiente" envía su primer slide y "anterior" no hace
  nada. Sin nada elegido, actúan sobre la que está al aire.
- **Con "pasar a la siguiente canción" activado, una canción elegida sin slides se salta** al
  pulsar "siguiente".
- **Borrar una canción la quita de todas las listas.** Lo que esté al aire se queda al aire.
- **`Autosaver`** (archivo de M2) ganó `discard(_:)` y ahora escribe los lotes de uno en uno:
  hacía falta para que borrar una canción no la volviera a escribir, y para que salir de la app
  espere a un guardado que ya estaba en curso. `LibraryStore.Contents` ganó un `init` público.
- **Salir de la app** (fuera de las tareas originales, añadido tras la revisión): cerrar la
  ventana de control ya no cierra la app; si la salida está visible, salir pide confirmación; si un
  guardado falla al salir, se avisa y se puede cancelar.
- **La cuadrícula sigue al slide al aire** (se desplaza sola) y toma el teclado al hacer clic en
  un slide.
- **⌘⇧O** queda para T13 (menú "Salida"): dentro del menú de la barra no es fiable.
- **Teclado global (T13):** las flechas y Espacio solo llegan a la cuadrícula cuando tiene el
  foco. T13 debe resolverlo con `KeyboardMonitor` (sin actuar mientras se escribe en un campo de
  texto o hay una hoja abierta).

## Validation

En Linux: `make test-core` en verde.

En Mac, con segunda pantalla y build Release:

1. Crear tres canciones pegando letra. Cerrar y abrir: siguen ahí, con la lista y la canción elegida.
2. Buscar una palabra con acento escribiéndola sin acento: aparece.
3. Añadir las tres a la lista, reordenarlas, poner una cabecera. Cerrar y abrir: el orden se conserva.
4. Con una canción al aire, elegir otra y recorrer sus slides con la vista: la salida no cambia.
5. Recorrer una canción con flechas y espacio: en el último slide se detiene; ⌘↓ pasa a la
   siguiente sin poner nada al aire. Activar "pasar a la siguiente": ahora la flecha cruza de canción.
6. Clic en el slide al aire: desaparece la letra y queda el fondo.
7. ⌘⇧O oculta la salida a pantalla completa; el botón de salida lo refleja.
8. Borrar la canción que está al aire: la salida no cambia; el archivo está en `.trash/`.
9. "Mostrar tiempos": cada disparo por debajo de 16 ms, también al cambiar de canción.
10. Una persona que no ha visto la app pone una canción al aire sin que se le explique nada.

Al terminar: actualizar `docs/ARCHITECTURE.md` (módulo App y `Workspace`), `docs/ROADMAP.md` y el
"Estado" de `CLAUDE.md`.
