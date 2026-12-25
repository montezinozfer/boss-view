# Recursos

## Para arrancar (M0 y M1)

### Hardware
| Recurso | Para qué | Necesario |
|---|---|---|
| Mac con Apple Silicon y macOS 14 o superior | Compilar, ejecutar y medir | **Sí, bloquea M0-T3 en adelante** |
| Segunda pantalla, proyector o TV por HDMI | Probar la salida real | Sí para validar M1 |
| Adaptador HDMI simulado ("dummy plug") | Segunda pantalla sin monitor físico | Opcional, barato |

### Software en el Mac
| Herramienta | Instalación |
|---|---|
| Xcode (versión actual, con Swift 6) | App Store |
| XcodeGen | `brew install xcodegen` |
| GitHub CLI | `brew install gh` |
| Instruments | Incluido con Xcode |

### Software en este entorno Linux
| Herramienta | Para qué |
|---|---|
| git | Ya instalado |
| Toolchain de Swift 6 para Linux (instalador `swiftly` de swift.org) | Ejecutar `make test-core` aquí. **No instalado todavía** |

### Cuentas
| Cuenta | Para qué | Cuándo |
|---|---|---|
| GitHub (repositorio público) | Código y CI. Los runners de macOS son gratuitos en repos públicos | M0 |
| Apple Developer Program (99 USD al año) | Firmar y notarizar para que la app se abra sin avisos de seguridad | M8, no antes |

### Material de prueba
- 2 o 3 loops de video 1080p (H.264 y HEVC), uno claro y uno oscuro. Fuentes con licencia libre: Pexels, Pixabay, o material propio.
- Un loop 4K para probar el límite.
- La letra de 2 o 3 cantos en texto plano, con estrofas separadas por una línea en blanco.

## Cómo trabajamos entre Linux y Mac

1. Aquí se escriben specs y código, y se prueban los tests de Core.
2. Se hace commit y push.
3. En el Mac: `git pull && make run`. Se verifica lo que la tarea marca como [Mac].
4. Si falla al compilar, se pega el error aquí o se abre una sesión de Claude Code en el Mac, que es lo más rápido.

Recomendación: a partir de M1, trabajar con Claude Code directamente en el Mac. El ciclo
escribir → compilar → ver es mucho más corto y los errores de compilación se corrigen en el momento.

## Documentación de referencia (Apple)

- AVFoundation: `AVQueuePlayer`, `AVPlayerLooper`, `AVPlayerLayer`
- Core Animation: `CALayer`, `CATransaction`, `CARenderer`
- Core Text: `CTFramesetter`, `CTLine`
- AppKit: `NSScreen`, `NSWindow` (niveles y comportamiento en Spaces), `NSApplication.didChangeScreenParametersNotification`
- SwiftUI: `@Observable`, `Window`, comandos de teclado
- Rendimiento: `OSSignposter`, Instruments (Time Profiler, Core Animation, Allocations)
- Distribución: Developer ID, notarización, hardened runtime

Consultar la documentación vigente antes de usar una API; no fiarse de la memoria para firmas exactas.

## Proyectos de referencia

| Proyecto | Qué mirar |
|---|---|
| FreeShow (open source, Electron) | Alcance de funciones, formato de shows, flujo de operador |
| OpenLP (open source, Python/Qt) | Importadores de canciones y Biblias, formato OpenLyrics |
| Quelea (open source, Java) | Flujo simple de letras y Biblia |
| ProPresenter | Flujo de trabajo que los operadores ya conocen. Solo como referencia de uso |

Leer su código para entender formatos es válido. Copiar código exige respetar su licencia (GPL en varios casos),
lo que condiciona la nuestra.

## Contenido y licencias

| Contenido | Situación | Qué hacemos |
|---|---|---|
| Letras de canciones | Con copyright; las iglesias suelen tener licencia CCLI | No se incluye ninguna. El usuario importa las suyas |
| Reina-Valera 1960, NVI, NTV, etc. | Con copyright | No se incluyen. Importación por parte del usuario si tiene derecho |
| Reina-Valera 1909, King James, World English Bible | Dominio público | Candidatas a incluirse en M7; confirmar la fuente del texto antes |
| Fuentes tipográficas | Se usan las del sistema | Sin fuentes empaquetadas en la v1 |
| Nombre e iconos de ProPresenter | Marca registrada de Renewed Vision | No se usan. En textos públicos, solo "alternativa a" |

## Más adelante (después de la 0.1)

| Recurso | Licencia | Nota |
|---|---|---|
| Syphon | BSD | Compartir video con otras apps del Mac. Requiere renderizar a textura |
| NDI SDK | Propietaria, gratuita con condiciones | Revisar compatibilidad con la licencia del proyecto antes de integrar |
| Blackmagic DeckLink SDK | Propietaria, descarga gratuita | Salida SDI. Requiere hardware para probar |
| Sparkle | MIT | Actualizaciones automáticas. Sería la primera dependencia de terceros |
