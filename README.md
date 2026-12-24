<p align="center"><img src="assets/banner.png" alt="Sweeep"></p>

# Sweeep

> Antes se llamaba **SinRastro**. La 2.0 trae sola tus ajustes, exclusiones e historial. Como el identificador es nuevo, hay que volver a dar el **Acceso total al disco** y activar el menú del Finder en Ajustes. Después puedes borrar SinRastro con el propio Sweeep, que también encuentra sus restos.

Desinstalador y limpiador sencillo para macOS. Borra una app y **todos** sus restos: contenedores, grupos de apps, agentes y servicios de arranque, preferencias, cachés, recibos de instalación y demás. También encuentra restos de apps que ya borraste.

## Qué hace

- **Lee la huella de la app.** Saca el Bundle ID del Info.plist, el Team ID y los App Groups de su firma, y los identificadores de lo que lleva dentro (apps auxiliares, extensiones, servicios XPC, LoginItems y plists de launchd).
- **Busca en toda la Librería**, la tuya y la del sistema: Application Support, Caches, Preferences (también ByHost), Containers, Group Containers, Saved Application State, HTTPStorages, WebKit, Cookies, Logs e informes de fallos, LaunchAgents, LaunchDaemons, PrivilegedHelperTools, extensiones y complementos, y las carpetas temporales de `/private/var/folders`.
- **Permisos de privacidad** (cámara, micrófono, Acceso total al disco…): los restablece con `tccutil`.
- **Enlaces de terminal** que apuntan dentro de la app (como `code` o `subl`) y **carpetas de iCloud Drive** de la app (estas no se marcan por defecto, porque se borran en todos tus dispositivos).
- **Fichas de Homebrew**: usa la lista de rutas exactas que Homebrew tiene para cada app conocida (se descarga de formulae.brew.sh y se actualiza cada semana).
- **Extensiones del sistema, de red y VPN** de la app: las enseña y explica cómo desactivarlas.
- **Librería de root** (`/private/var/root/Library`), opcional y con contraseña.
- **Recibos de paquetes.** Si la app se instaló con un .pkg, lista los archivos que puso el instalador y borra el recibo (`pkgutil --forget`).
- **Agentes de arranque.** Los detiene con `launchctl bootout` antes de borrar su plist.
- **Niveles de confianza**: *Seguro* (coincide el Bundle ID o un grupo de la app), *Probable* (mismo nombre o fabricante) y *Dudoso* (nombre parecido). Todos van marcados, salvo lo **compartido** con otra app instalada del mismo fabricante.
- **Nunca borra nada del todo**: todo va a la Papelera. Lo que es del sistema se mueve con una sola petición de contraseña.
- **Restablecer**: borra solo los datos y ajustes; la app se queda instalada como recién instalada.
- **Menú contextual del Finder**: clic derecho sobre una app › Sweeep › Desinstalar o Restablecer (extensión Finder Sync, se activa o desactiva en Ajustes).
- **Varias apps a la vez** (⌘ clic en la lista) y lista ordenable por nombre, tamaño, tamaño con datos o último uso.
- **Apps solo para Intel**: las marca con «Intel» y avisa de que dejarán de abrirse a partir de macOS 28, cuando Apple retire Rosetta. Con el filtro de la lista puedes ver solo esas, o solo las que llevas **tiempo sin usar** (1, 3, 6 o 12 meses, se elige en Ajustes), con lo que ocupan en total.
- **Apps duplicadas**: detecta la misma app en varios sitios (también copias sueltas en Descargas o el Escritorio). Al quitar una copia, sus datos y ajustes se dejan sin marcar porque los sigue usando la otra.
- **Clic derecho en cada resto**: vista rápida (también con doble clic), mostrar en el Finder (o la lupa de la fila), copiar ruta y «No tocar nunca».
- **Copiar lista**: copia los restos como texto, con rutas, tamaños y lo que está marcado.
- **Pestaña Arranque**: todo lo que se abre al iniciar sesión o se queda funcionando en segundo plano (ítems de inicio, agentes y servicios de otras apps), con su app. Cada uno tiene un interruptor para desactivarlo sin borrarlo, la lupa para verlo en el Finder y la papelera. Avisa de los que apuntan a un programa que ya no existe. También enseña los **perfiles de configuración** instalados, con un botón a Ajustes.
- **Pestaña Extensiones**: salvapantallas, paneles de Ajustes, complementos de internet, de audio, de Vista rápida y otros, con la app a la que pertenecen. Nada sale marcado. También enseña las extensiones de Chrome y similares, Firefox y Safari, que se quitan desde el propio navegador.
- **Pestaña Espacio**: qué carpetas y archivos ocupan más, con barras, y los archivos grandes que llevas tiempo sin abrir. Nada sale marcado, y lo del sistema y los datos de las apps están protegidos.
- **Limpieza**: cachés y registros de tus apps, de herramientas de desarrollo y de apps de IA (sin tocar tus conversaciones), instaladores olvidados y descargas a medias.
- **Reparar**: rehace la lista de «Abrir con», los iconos, la Vista rápida o el índice de Spotlight.
- **Avisa si una app borrada sigue en tu configuración** de la terminal o de los servidores MCP, con el número de línea.
- **Pestaña Actualizaciones**: qué apps tienen una versión nueva y dónde actualizarlas. Solo avisa, y solo consulta cuando pulsas.
- **Resumen**, la pantalla de inicio: con «Revisar» lanza todas las búsquedas de una vez y te dice cuánto puedes liberar, cómo se reparte el disco y qué hay en cada sección. No borra nada por su cuenta.
- **Archivos duplicados** (en Espacio): los compara por contenido, aunque tengan otro nombre, y siempre conserva uno.
- **Ficha de seguridad** de cada app: si Apple la ha verificado, quién la firma y qué permisos de privacidad tiene permitidos o denegados, con un clic para cambiarlos en Ajustes.
- **Carpetas de apps**: además de Aplicaciones, puedes añadir otras carpetas o discos donde guardes apps.
- **Tamaño real**: la lista se puede ordenar por «Con datos», que suma a la app lo que ocupan sus datos, contenedores y cachés.
- **Atajos de teclado**: ⌘F busca una app, ⌘R vuelve a buscar y ⌘⌫ desinstala o mueve a la Papelera lo marcado (siempre con confirmación).
- **Quita la app del Dock** al desinstalarla.
- **Devolver a su sitio** desde el Historial, mientras siga en la Papelera.
- **Copias de seguridad de una app**: guarda sus ajustes y datos en un solo archivo y restáuralos cuando quieras, también antes de desinstalarla. No incluye cachés, contraseñas del llavero ni permisos. Al restaurar, lo que hubiera va a la Papelera y se puede volver atrás desde el Historial. El archivo no va cifrado y puede llevar datos privados: guárdalo en un sitio seguro.
- **Exclusiones**: carpetas o archivos que Sweeep no tocará nunca.
- **Restos huérfanos**: archivos, permisos de privacidad e ítems de inicio de apps que ya no están instaladas.
- **Historial** de lo que se ha movido a la Papelera.
- **Se actualiza sola**: avisa cuando hay una versión nueva en GitHub y, con un clic, la descarga, comprueba que lleva la misma firma y vuelve a abrirse. La anterior va a la Papelera. El aviso sale en Resumen y en el menú, con lo que trae la versión nueva, y se puede apagar en Ajustes.
- Puedes arrastrar una app a la ventana o al icono del Dock.

No se queda en segundo plano ni vigila la Papelera: la abres cuando quieres desinstalar algo.

## Cómo evita borrar de más

- Lo que otra app también usa sale como **Compartido** y sin marcar, aunque esa app esté en un disco que ahora no está conectado.
- Las apps de macOS no se pueden desinstalar ni restablecer.
- Si la app necesita contraseña y la cancelas, no se toca nada.
- Si algo está en iCloud, avisa antes de que desaparezca de todos tus dispositivos.
- Lo que no pasa por la Papelera (contraseñas del llavero, permisos, recibos e ítems de inicio) se dice aparte en la confirmación.

## Requisitos

- Mac con Apple Silicon y macOS 13 o posterior.

## Permisos

- **Acceso total al disco** (Ajustes del Sistema › Privacidad y seguridad): sin él no se pueden ver los contenedores ni los datos protegidos de otras apps. La app avisa y abre el panel.
- **Gestión de apps**: macOS puede pedirlo la primera vez que Sweeep mueve una app a la Papelera.

En Ajustes › Permisos ves cuáles tiene ya Sweeep, salvo Gestión de apps, que macOS no deja comprobar.

## Compilación

Cada cambio en `main` se compila en GitHub Actions (macOS). El zip (`Sweeep_vX.Y.Z.zip`) queda en la rama `app` y el registro de compilación en la rama `registro`. Para compilar en local hacen falta las Command Line Tools de Xcode:

```bash
./build.sh        # crea build/Sweeep.app
```

La app se firma con un certificado propio y estable de yuskilabs (secretos `SIGN_P12` y `SIGN_P12_PASSWORD`), para que macOS conserve los permisos entre versiones. Sin esos secretos se firma ad hoc.

## Identidad

| Para fondos claros | Para fondos oscuros |
|---|---|
| <img src="assets/sweeep-claro.png" width="320"> | <img src="assets/sweeep-oscuro.png" width="320"> |

El remolino vale para fondos claros y oscuros. Las tres «e» son un solo trazo enlazado con degradado (`#1F47D6` → `#0A84FF` → `#2FB3C8`). Fuente: Baloo 2 Medium (OFL). Los recursos (icono, remolino, logo con nombre, iconos del menú y banner) se generan con `assets/draw_icon.py`.

## Diagnóstico

La app escribe un registro en `~/Library/Logs/Sweeep.log`.

---

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/yuskilabs-oscuro.svg">
    <img src="assets/yuskilabs-claro.svg" alt="yuskilabs" width="160">
  </picture>
</p>
