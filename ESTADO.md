# SinRastro: estado del proyecto

Última actualización: 20/12/2026 · versión: **1.0.1**

## Qué es

Desinstalador para macOS (Swift + SwiftUI, sin Xcode), al estilo de AppCleaner/Pearcleaner pero más completo en la detección: Bundle ID, Team ID, App Groups, componentes internos, agentes de arranque, recibos .pkg y restos huérfanos. Todo va a la Papelera. Sin proceso en segundo plano.

- Repositorio: `yuskilabs/sinrastro` (público). Identificador: `com.yuskilabs.sinrastro`.
- Mac: Apple Silicon, macOS 27.3.

## Cómo se compila e instala

Igual que BrilloSolar:

1. Cambio en `main` → GitHub Actions compila con `build.sh`, firma con el certificado estable y publica `SinRastro_vX.Y.Z.zip` en la rama **`app`**. El registro de compilación (para ver errores sin acceso a los artefactos) se publica en la rama **`registro`**.
2. Desde la sesión de Claude: `git clone --depth 1 -b app https://github.com/yuskilabs/sinrastro` y entregar el zip.
3. Primera apertura con «Abrir igualmente» (Gatekeeper), luego Acceso total al disco.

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

## Ideas pendientes

- Probar con apps reales y ajustar falsos positivos.
