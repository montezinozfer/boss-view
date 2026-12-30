# BossView

Software de presentación en vivo (letras, video, Biblia, stage display) para iglesias y eventos.
Open source, nativo de macOS, ultraligero y rápido. Alternativa libre a ProPresenter.
"BossView" es nombre de trabajo.

## Estado

Fase actual: **M3 Operación en vivo** (ver `docs/ROADMAP.md`). M0, M1 y M2 completos;
el spike decidió seguir con Core Animation + AVFoundation (`docs/spike-results.md`).
Spec activo: `.ai/specs/03-operacion-en-vivo.md` (pendiente de aprobación; no empezar tareas antes).

## Stack (decidido, no cambiar sin aprobación)

- Swift 6 (modo de lenguaje 6, concurrencia estricta). Target: macOS 14+.
- UI de control: SwiftUI, con AppKit donde SwiftUI no llega (ventanas, pantallas, teclado global).
- Salida: árbol de `CALayer` por pantalla. Video con AVFoundation (`AVQueuePlayer` + `AVPlayerLooper` + `AVPlayerLayer`). Texto con Core Text.
- Metal solo cuando una spec lo pida (Syphon/NDI, efectos).
- Proyecto Xcode generado con XcodeGen desde `project.yml`. El `.xcodeproj` no se versiona ni se edita a mano.
- **Cero dependencias de terceros.** Añadir una requiere aprobación explícita del usuario y anotarla en `docs/ARCHITECTURE.md`.

## Estructura

```
App/                        Target de la app (SwiftUI + AppKit). Solo UI y composición.
Packages/BossViewCore/      Modelos, lógica en vivo, formato de archivo, importadores. SOLO Foundation.
Packages/BossViewRender/    Capas, texto, video, pantallas. Solo macOS.
docs/                       ARCHITECTURE.md, ROADMAP.md, RESOURCES.md
.ai/specs/                  Specs SDD (una por feature). .ai/templates/spec.md es la plantilla.
project.yml                 Definición del proyecto para XcodeGen.
Makefile                    Comandos de desarrollo.
```

Regla de dependencias: `App → Render → Core`. Core no importa AppKit, SwiftUI, AVFoundation ni QuartzCore.

## Comandos

```bash
make gen          # xcodegen generate (solo Mac)
make build        # compila la app (solo Mac)
make run          # compila y abre la app (solo Mac)
make test         # tests de todos los paquetes (Mac)
make test-core    # tests de BossViewCore (Mac o Linux)
```

## Entorno: Linux aquí, Mac para compilar

Este workspace corre en Linux. Aquí se puede escribir todo el código y ejecutar
`make test-core` si hay toolchain de Swift instalado. **No se puede compilar ni ver la app.**

- Cada tarea de una spec indica en `Verify` si se verifica en Linux o en Mac.
- Nunca digas que algo de Render o App "funciona" sin que se haya verificado en un Mac. Di "escrito, sin compilar".
- Por eso: toda la lógica que pueda vivir en Core, vive en Core, con tests.

## Flujo de trabajo: SDD

Spec → aprobación del usuario → una tarea a la vez → verificar → commit → repetir.

- No escribas código sin una spec aprobada en `.ai/specs/`.
- Lee la spec completa antes de cada tarea. Implementa solo lo que la tarea indica.
- Una tarea = un commit. Máximo 3 archivos por tarea; si son más, divide la tarea.
- Detente y consulta si: hace falta una dependencia nueva, hay que tocar archivos fuera de `Files:`, o el enfoque difiere de la spec.
- Al terminar una spec, actualiza "Estado" aquí y en `docs/ROADMAP.md`.

## Reglas de código

- Identificadores, comentarios y commits en inglés. Docs y specs en español.
- Textos de UI siempre localizables (String Catalog), español e inglés.
- Modelos de Core: `struct`, `Codable`, `Sendable`, `Equatable`. Sin singletons.
- UI y árbol de capas en `@MainActor`. Nada de I/O ni decodificación en el hilo principal.
- Estado observable con `@Observable` (no `ObservableObject`).
- Tests con Swift Testing (`import Testing`).
- Sin `try!`, `fatalError` ni force unwrap fuera de tests.
- Commits: Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`).

## Reglas de "en vivo" (lo que no se negocia)

La app se usa frente a público. Un fallo en pantalla es el peor bug posible.

1. La salida nunca muestra UI del sistema, diálogos, errores ni el escritorio. Ante un fallo: negro o el último frame.
2. Disparar un slide es síncrono y no espera a disco ni red. Lo necesario se precarga.
3. Ningún error de un medio (archivo ausente, códec no soportado) tumba la salida: se registra y se avisa solo en la ventana de control.
4. Conectar o desconectar una pantalla no cierra la app ni mueve la salida a la pantalla del operador.
5. Todo cambio del documento se guarda solo (autosave). Cerrar la app nunca pierde trabajo.

## Presupuestos de rendimiento (objetivos; medidas en `docs/spike-results.md`)

| Métrica | Objetivo |
|---|---|
| Arranque en frío hasta ventana usable | < 1 s |
| Disparo de slide hasta commit de capas | < 16 ms |
| Frames perdidos en loop 1080p60, 30 min | 0 |
| RAM en reposo con un loop 1080p | < 150 MB |
| CPU en reposo con un loop 1080p (Apple Silicon) | < 10 % de un núcleo |
| Tamaño del bundle | < 20 MB |

## Legal

- Se replica funcionalidad y flujo de trabajo, nunca nombre, iconos, textos ni recursos de ProPresenter.
- No se incluyen letras de canciones ni traducciones bíblicas con copyright. Ver `docs/RESOURCES.md`.
