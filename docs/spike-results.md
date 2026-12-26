# Resultados del spike M1

> Las medidas con cifras están en las tablas. Lo que solo se observó a ojo o se confirmó sin detalle
> está marcado como tal.

## Entorno

| | |
|---|---|
| Equipo | MacBook Pro, Apple M2, 8 GB |
| macOS | 26.5.2 |
| Xcode | SDK de macOS 26.5 |
| Build | Release (`make run CONFIG=Release`), commit `a757497` |
| Pantalla de salida | LG 34GL750, 2560×1080, a pantalla completa |
| Video de prueba | `64729-510542342_medium.mp4`: H.264, 1280×720, 39,7 s. Frames por segundo sin medir |
| Fecha | 2026-12-26 |

## Presupuestos

| Métrica | Objetivo | Medido | Cumple |
|---|---|---|---|
| Arranque en frío hasta ventana usable | < 1 s | Sin cifra. Confirmado sin detalle | Sin medir |
| Disparo de slide hasta commit de capas | < 16 ms | 0,05–0,11 ms | Sí |
| Frames perdidos en loop 1080p60, 30 min | 0 | Sin tirones a ojo en 30 min, con video 720p. Sin cifras con 1080p60 | Sin medir |
| RAM en reposo con un loop | < 150 MB | 45 MB | Sí |
| CPU en reposo con un loop (Apple Silicon) | < 10 % de un núcleo | 1,5–2,5 % | Sí |
| Tamaño del bundle | < 20 MB | 0,8 MB | Sí |

## Cómo se midió

- **Disparo de slide.** Tiempo que muestra la ventana de control ("Mostrar tiempos"): desde el
  comando hasta que el árbol de capas queda actualizado. No incluye el tiempo hasta que el frame
  llega a la pantalla. Medido con slides de una línea; falta repetirlo con slides de varias líneas.
- **RAM y CPU.** `top -l 5 -s 2 -pid <pid> -stats cpu,mem`, con el video en loop y sin tocar la app.
- **Bundle.** `du -sh BossView.app`.
- **Arranque y frames perdidos.** Sin instrumentos. La app no cuenta frames perdidos; se registra
  por observación visual, no con Instruments.

## Coste fuera del proceso de la app

El presupuesto de CPU habla del proceso de BossView. macOS hace parte del trabajo en procesos propios:

| Proceso | CPU | Memoria |
|---|---|---|
| BossView | 1,6–2,0 % | 45 MB |
| VTDecoderXPCService (decodificación del video) | 1,4–1,8 % | 24 MB |
| WindowServer (compone todas las pantallas y apps) | 23–30 % | ~630 MB |

El valor de WindowServer incluye todo lo que había en pantalla. Con BossView cerrada, WindowServer
marca 8,5–16,4 % de CPU y 608–627 MB, y el decodificador queda en 0 % y 6 MB. La salida con el
loop añade, por tanto, del orden de 10–15 puntos de CPU a WindowServer y nada apreciable a su
memoria. Es una sola toma de cada estado, con el resto del escritorio sin controlar.

## Hallazgos durante el spike

- **Dibujar el texto al disparar no cumplía.** A 2560×1080 tardaba 27–28 ms en Release
  (9,9–13,9 ms en una ventana de 960×540, en Debug). Se resolvió dibujando los slides por adelantado
  en segundo plano y recortando cada imagen a la zona del texto (T9b). Conclusión para M3: todo lo
  que se pueda disparar se prepara antes.
- **La carpeta de build no puede estar en una carpeta sincronizada con iCloud.** La firma falla.
  El Makefile compila en `~/Library/Caches/BossView/build`.
- **Sin teclas F.** Muchos MacBook no las tienen físicas; los atajos de limpiar usan ⌘1, ⌘2 y Esc.
- **El job de macOS del CI no es fiable como aviso.** Ha quedado en cola más de 10 minutos y se ha
  cancelado dos veces. Un error de compilación llegó al Mac sin que el CI lo detectara.

## Observaciones de uso (para M3)

Ambas cosas existen en el spike, pero no se descubren solas:

- **Quitar la letra dejando el fondo.** Lo hace "Limpiar slide" (⌘1) y la letra sigue cargada. Se
  esperaba poder deseleccionar el slide activo desde la propia lista, por ejemplo con otro clic.
- **Salir de pantalla completa en la salida.** Se hace eligiendo "Ventana" u "Oculta" en el selector
  de Salida. No hay forma de hacerlo desde la pantalla de salida ni un control evidente.

## Validación

| Prueba | Resultado |
|---|---|
| Salida a pantalla completa en la segunda pantalla, control usable | Bien |
| Video de fondo en loop con fundido de entrada | Bien |
| Texto centrado, con contorno y sombra; cambio de slide con fundido | Bien |
| Archivo que no es video: aviso en control, salida intacta | Bien |
| Limpiar slide, fondo y todo con los botones | Bien |
| Atajos ⌘1, ⌘2 y Esc | Bien |
| Loop de 30 min pasando slides: sin cortes ni tirones | Sin tirones, a ojo, con el video 720p |
| Corte visible en el punto de repetición del video | No se nota, a ojo, con el video 720p |
| Desconectar la pantalla de salida | Confirmado sin detalle ("todo funciona") |
| Reconectar la pantalla de salida | Confirmado sin detalle ("todo funciona") |

## Límites de esta medición

- Un solo equipo y una sola pantalla de salida.
- **El video de prueba es 720p, no 1080p60.** Las medidas de RAM, CPU y loop corresponden a un video
  con menos de la mitad de píxeles que el del objetivo. No hay cifras con un video 1080p60.
- La lectura de memoria al final del loop de 30 min no se tomó: la app ya estaba cerrada.
- Desconectar y reconectar la pantalla, el arranque y el uso con 1080p60 se dieron por buenos sin
  describir qué se observó.
- Arranque y frames perdidos son observaciones, no medidas con instrumentos.

## Decisión

**Seguir con Core Animation + AVFoundation.** No hace falta mover la composición a Metal.

- Los cuatro presupuestos medidos con cifras se cumplen con mucho margen: disparo 0,05–0,11 ms
  frente a 16 ms, 45 MB frente a 150 MB, 1,5–2,5 % de CPU frente a 10 %, bundle 0,8 MB frente a 20 MB.
- En uso real no hubo tirones ni corte en la repetición durante 30 minutos, y los fallos probados
  no afectaron a la salida.

Queda sin medir, y se retoma cuando haya medios en la biblioteca (M5): cifras con un video 1080p60,
frames perdidos con Instruments, memoria tras una sesión larga y tiempo de arranque.
