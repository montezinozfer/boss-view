# M0 Bootstrap

## Why
No existe código ni repositorio. Hace falta un esqueleto que compile, se pruebe y tenga CI,
para que cada tarea posterior tenga dónde aterrizar y cómo verificarse.

## What
Repositorio git con dos paquetes Swift, una app macOS vacía que abre una ventana,
un Makefile con los comandos de `CLAUDE.md` y CI en GitHub Actions (macOS y Linux).

## Constraints

### Must
- Estructura y reglas de `CLAUDE.md` y `docs/ARCHITECTURE.md`.
- Swift 6, modo de lenguaje 6. Target macOS 14.
- `BossViewCore` compila y pasa tests en Linux.
- Proyecto Xcode generado con XcodeGen; `.xcodeproj` en `.gitignore`.
- Tests con Swift Testing.

### Must Not
- Sin dependencias de terceros en los paquetes.
- Sin lógica de producto: solo esqueleto.
- No versionar `.xcodeproj`, `DerivedData` ni `.build`.

### Out of Scope
- Firma, notarización, icono, actualizaciones.
- Cualquier funcionalidad de salida o modelos reales (eso es M1 y M2).

## Current State
- Carpeta sin git. Existen `CLAUDE.md`, `docs/`, `.ai/`.
- Decisiones abiertas que bloquean T1: licencia e identificador de bundle (ver `docs/ARCHITECTURE.md`).
  Por defecto: MIT y `app.bossview.BossView`.

## Tasks

### T1: Repositorio
**What:** `git init` con rama `main`. `.gitignore` para Swift/Xcode/macOS. `LICENSE`. `README.md` breve
(qué es, estado, cómo compilar).
**Files:** `.gitignore`, `LICENSE`, `README.md`
**Verify:** [Linux] `git status` limpio tras el commit inicial.

### T2: Paquete BossViewCore
**What:** Paquete con librería `BossViewCore` y target de tests. Un tipo mínimo
(`BossViewCore.version`) y un test que lo comprueba.
**Files:** `Packages/BossViewCore/Package.swift`, `Packages/BossViewCore/Sources/BossViewCore/BossViewCore.swift`, `Packages/BossViewCore/Tests/BossViewCoreTests/BossViewCoreTests.swift`
**Verify:** [Linux o Mac] `swift test --package-path Packages/BossViewCore`

### T3: Paquete BossViewRender
**What:** Paquete solo macOS (`platforms: [.macOS(.v14)]`) que depende de `BossViewCore` por ruta.
Un tipo marcador y un test.
**Files:** `Packages/BossViewRender/Package.swift`, `Packages/BossViewRender/Sources/BossViewRender/BossViewRender.swift`, `Packages/BossViewRender/Tests/BossViewRenderTests/BossViewRenderTests.swift`
**Verify:** [Mac] `swift test --package-path Packages/BossViewRender`

### T4: App y proyecto
**What:** `project.yml` con un target de app macOS `BossView` que enlaza ambos paquetes, sin sandbox,
con hardened runtime. `BossViewApp.swift` con una ventana que muestra el nombre y la versión de Core.
**Files:** `project.yml`, `App/BossViewApp.swift`, `App/ContentView.swift`
**Verify:** [Mac] `xcodegen generate && xcodebuild -scheme BossView -destination 'platform=macOS' build`; la app abre una ventana.

### T5: Makefile
**What:** Objetivos `gen`, `build`, `run`, `test`, `test-core`, `clean`, tal como los documenta `CLAUDE.md`.
**Files:** `Makefile`
**Verify:** [Linux] `make test-core`. [Mac] `make run` abre la app.

### T6: CI
**What:** Workflow con dos jobs: `core-linux` (contenedor oficial de Swift, `make test-core`) y
`macos` (instala XcodeGen, `make build` y `make test`).
**Files:** `.github/workflows/ci.yml`
**Verify:** Push a GitHub; ambos jobs en verde.

## Validation
- [Mac] Clon limpio: `make run` abre la app sin pasos manuales más allá de instalar XcodeGen.
- [Linux] `make test-core` pasa.
- CI en verde en `main`.
