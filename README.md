# BossView

Software de presentación en vivo para iglesias y eventos: letras, fondos de video, Biblia y pantalla de escenario.
Open source, nativo de macOS, ligero y rápido.

> **Estado:** esqueleto listo (M0). Todavía no hay una app utilizable.

## Requisitos

- macOS 14 o superior
- Xcode con Swift 6
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

## Compilar

Abre una ventana vacía por ahora:

```bash
make run
```

Tests de la lógica central (Mac o Linux):

```bash
make test-core
```

## Documentación

- [Arquitectura](docs/ARCHITECTURE.md)
- [Roadmap](docs/ROADMAP.md)
- [Recursos](docs/RESOURCES.md)
- Specs de desarrollo en [`.ai/specs/`](.ai/specs/)

## Licencia

[MIT](LICENSE)
