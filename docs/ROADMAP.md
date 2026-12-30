# Roadmap

Cada hito tiene su spec en `.ai/specs/`. Las specs de M2 en adelante se escriben al llegar al hito,
con lo aprendido en los anteriores. No se planifican en detalle por adelantado.

| Hito | Entregable | Spec | Estado |
|---|---|---|---|
| **M0 Bootstrap** | Repo, paquetes, proyecto Xcode, Makefile, CI | `00-bootstrap.md` | Hecho. CI en verde; falta abrir la app en un Mac |
| **M1 Spike de salida** | Control + salida a segunda pantalla + video en loop + texto con crossfade. Presupuestos medidos. Decisión de seguir o cambiar de enfoque | `01-spike-salida.md` | Hecho. Decisión: seguir. Ver `spike-results.md` |
| **M2 Modelo y archivos** | Modelos completos, formato `.bvpres`/`.bvlist`, biblioteca en disco, autosave | `02-modelo-y-archivos.md` | Hecho. Verificado en Mac el 2026-12-30 |
| **M3 Operación en vivo** | Biblioteca, playlist, rejilla de slides con miniaturas, teclado, limpiar capas | `03-operacion-en-vivo.md` | Spec escrita, pendiente de aprobación |
| **M4 Editor y temas** | Editor de texto de slides, temas, importar letras desde texto plano | por escribir | — |
| **M5 Medios** | Bandeja de medios, fondos de video e imagen, audio, transiciones configurables | por escribir | — |
| **M6 Escenario** | Stage display, reloj, temporizadores, mensajes | por escribir | — |
| **M7 Biblia** | Traducciones de dominio público, búsqueda por referencia, importación | por escribir | — |
| **M8 Versión 0.1** | Conexión y desconexión de pantallas, recuperación ante fallos, prueba de 2 horas, firma, notarización, actualizaciones | por escribir | — |

## Criterio de salida de M1 (seguir o no)

Se sigue con esta arquitectura si, en un Mac con Apple Silicon y una segunda pantalla:

- Los presupuestos de `CLAUDE.md` se cumplen o quedan cerca con una causa identificada.
- El loop de video no muestra corte visible en el punto de repetición.
- El crossfade de texto no pierde frames con el video reproduciéndose.

Si no se cumple, se evalúa mover la composición a Metal antes de construir M2.

## Después de la 0.1

Control remoto desde el móvil (servidor local), Syphon, NDI, DeckLink, MIDI/OSC, importar `.pro` y
OpenLyrics, PowerPoint/Keynote/PDF, varias salidas de audiencia, props y máscaras,
Planning Center, CCLI SongSelect.

## Orden de trabajo por hito

1. Escribir la spec del hito y aprobarla.
2. Ejecutar las tareas una a una, con commit por tarea.
3. Validación end-to-end en Mac con segunda pantalla.
4. Actualizar esta tabla y el "Estado" de `CLAUDE.md`.
