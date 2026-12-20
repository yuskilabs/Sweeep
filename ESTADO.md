# SinRastro: estado del proyecto

Última actualización: 20/12/2026 · versión: **1.2**

## Qué es

Desinstalador para macOS (Swift + SwiftUI, sin Xcode), al estilo de AppCleaner/Pearcleaner pero más completo en la detección: Bundle ID, Team ID, App Groups, componentes internos, agentes de arranque, recibos .pkg y restos huérfanos. Todo va a la Papelera. Sin proceso en segundo plano.

- Repositorio: `yuskilabs/sinrastro` (público). Identificador: `com.yuskilabs.sinrastro`.
- Mac: Apple Silicon, macOS 27.3.

## Cómo se compila y se entrega

1. Cambio en `main` → GitHub Actions compila con `build.sh` (app + extensión Finder Sync), firma con el certificado estable y publica `SinRastro_vX.Y.Z.zip` en la rama **`app`**. El registro de compilación se publica en la rama **`registro`** (los artefactos de Actions no se pueden descargar desde la sesión).
2. Desde la sesión de Claude: `git clone --depth 1 -b app https://github.com/yuskilabs/SinRastro` y **enviar el zip por el chat** (decisión del usuario, 20/12/2026). Ya no se usa la carpeta de Descargas.
3. Primera apertura con «Abrir igualmente» si Gatekeeper lo pide; Acceso total al disco (se conserva entre versiones gracias a la firma estable).

## Firma

Mismo certificado autofirmado que BrilloSolar («BrilloSolar Yuskilabs»). Secretos del repositorio: `SIGN_P12` y `SIGN_P12_PASSWORD` (los pone el usuario a mano). Sin ellos se firma ad hoc y el Acceso total al disco se pierde en cada versión.

## Decisiones

- Los restos dudosos van **marcados** por defecto (petición del usuario). Solo se desmarca lo compartido con otra app instalada del mismo fabricante.
- No se usa `@State` ni macros (en el Mac del usuario fallaba el plugin de macros con BrilloSolar): todo el estado está en `Store` (ObservableObject).
- Lo del sistema se mueve a `~/.Trash` con un único `do shell script … with administrator privileges`.
- Huérfanos: solo identificadores con forma de Bundle ID (o contenedores «TEAMID.…» de desarrolladores sin apps instaladas) cuyo fabricante no tiene ninguna app ni paquete instalado. Agentes de launchd solo si su programa ya no existe.

## Historial

- 1.0: desinstalador completo (huella de la app, búsqueda en la Librería del usuario y del sistema, recibos .pkg, agentes de arranque, niveles de confianza, Papelera, historial) y búsqueda de restos huérfanos.

- 1.0.1: los huérfanos ya no incluyen los grupos de Atajos de Apple (is.workflow.*), Java ni cachés de librerías internas (Branch, PLCrashReporter, Crashlytics…). Probado por el usuario: encuentra más restos que AppCleaner.

- 1.1: «Restablecer» (borra datos y ajustes, deja la app), menú contextual del Finder (Servicios: «Desinstalar con SinRastro» y «Restablecer con SinRastro»), barra inferior y título rediseñados. Nuevos rastros: enlaces de terminal que apuntan a la app (/usr/local/bin, /opt/homebrew/bin, ~/bin, ~/.local/bin), permisos de privacidad (TCC, se restablecen con tccutil), carpetas de iCloud Drive (sin marcar), documentos recientes (.sfl), descargas en segundo plano de nsurlsessiond, ayuda generada, ~/Library/Scripts/Applications, Audio/Presets, /Library/Frameworks, MIDI Drivers, Printers y /Users/Shared. Tras borrar preferencias se reinicia cfprefsd.

- 1.2: menú del Finder como extensión Finder Sync (una entrada «SinRastro» con logo y submenú Desinstalar/Restablecer; sustituye a los Servicios), panel de Ajustes, fichas de Homebrew, quitar del Dock, huérfanos de permisos e ítems de inicio, Librería de root, extensiones del sistema/red/VPN, devolver a su sitio desde el historial, lista ordenable por tamaño o último uso, varias apps a la vez, exclusiones. Nueva identidad: logo sin recuadro claro/oscuro, logo con nombre y banner. Marca en la barra lateral (no en la barra de título, donde macOS la mete en una píldora).

## Ideas pendientes

- Probar con apps reales y ajustar falsos positivos.
