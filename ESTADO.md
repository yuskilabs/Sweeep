# Sweeep: estado del proyecto

Última actualización: 24/12/2026 · versión: **4.0.2**

## Qué es

Desinstalador para macOS de Alejandro (antes **SinRastro**; renombrado en la 2.0) (marca **yuskilabs**), al estilo de AppCleaner/Pearcleaner pero más completo en la detección. Swift + SwiftUI, sin Xcode, compilado en GitHub Actions. Todo va a la Papelera. No se queda en segundo plano ni vigila la Papelera.

- Repositorio: `yuskilabs/SinRastro` (público; el usuario lo renombrará a `yuskilabs/Sweeep`, GitHub redirige los enlaces antiguos). Identificador: `com.yuskilabs.sweeep`. Extensión del Finder: `com.yuskilabs.sweeep.finder`. Enlaces `sweeep://`.
- Hasta la 1.6 era SinRastro (`com.yuskilabs.sinrastro`). `Sources/Migracion.swift` trae una vez sus ajustes, exclusiones e historial. SinRastro no está excluido: Sweeep puede encontrar y borrar sus restos.
- Mac del usuario: Apple Silicon, **macOS 27.3**.
- Interfaz en español.

## Flujo de trabajo (cómo se compila y se entrega)

1. Se sube el cambio a `main`. GitHub Actions (`.github/workflows/compilar.yml`, en `macos-26-intel` porque los Mac arm64 de GitHub se quedaban sin máquina; el resultado sigue siendo arm64) compila con `build.sh` (app + extensión Finder Sync), firma con el certificado estable y publica `Sweeep_vX.Y.Z.zip` en la rama **`app`**.
2. El registro de compilación se publica en la rama **`registro`** (`build.log` y `ESTADO.txt` con éxito o fallo). El estado del run se consulta con la API pública: `curl -s https://api.github.com/repos/yuskilabs/SinRastro/actions/runs?per_page=1`.
3. Entrega: `git clone --depth 1 -b app https://github.com/yuskilabs/SinRastro` y **mandar el zip por el chat**, con la versión en el nombre. No se usa la carpeta de Descargas ni los `.command`.
4. Desde la 2.6 la app se actualiza desde la rama `app` (`VERSION.txt` + zip), así que **no cambiar el nombre del zip, el de la app ni el formato de `VERSION.txt`** («Sweeep vX.Y · …»). Si cambia el certificado, las versiones instaladas rechazarán la nueva y habrá que instalarla a mano. A mano: el usuario descomprime y sustituye la app en Aplicaciones. Si Gatekeeper lo pide, «Abrir igualmente». El Acceso total al disco se conserva entre versiones gracias a la firma estable.

Versiones: cambio muy pequeño → tercer número (1.2.1); mediano → segundo (1.3); muy grande → primero (2.0). Subir `CFBundleShortVersionString` y `CFBundleVersion` en `Info.plist` (la extensión copia la versión en `build.sh`). Actualizar también este archivo y el LÉEME en cada versión.

## Firma

Certificado autofirmado de yuskilabs, el mismo que DayLux (antes BrilloSolar). Desde la 2.5.1 es uno nuevo a nombre de «Yuskilabs»; hasta la 2.5 se usó «BrilloSolar Yuskilabs». Secretos del repositorio: `SIGN_P12` y `SIGN_P12_PASSWORD` (los pone el usuario a mano; Claude no puede crearlos ni verlos). `compilar.yml` toma el nombre y la parte pública del propio certificado, así que cambiar los secretos no obliga a tocar nada más. Al cambiar de certificado, macOS trata la app como distinta y hay que volver a dar los permisos una vez. Sin los secretos se firma ad hoc y el Acceso total al disco se pierde en cada versión. La extensión se firma primero, con `FinderExt/Finder.entitlements` (sandbox).

## Estructura del código

- `Sources/App.swift`: arranque, ventana única, escena de Ajustes, apertura de apps y enlaces `sweeep://`.
- `Sources/Actualizador.swift`: `Actualizacion` (leer versión, descargar, comprobar firma, sustituir, reabrir) y `Actualizador` (estado para la interfaz).
- `Sources/Store.swift`: estado de la interfaz (ObservableObject): lista de apps, selección múltiple, orden, análisis, borrado, huérfanos, historial y restaurar.
- `Sources/Ajustes.swift` + `AjustesView.swift`: preferencias (UserDefaults) y panel de Ajustes.
- `Sources/Apps.swift`: apps instaladas y su huella (Bundle ID, Team ID, App Groups, componentes internos, tamaño, último uso).
- `Sources/Coincidencia.swift`: comparación de nombres con la huella y niveles de confianza (Seguro, Probable, Dudoso, Compartido).
- `Sources/Buscador.swift`: ubicaciones donde buscar, recibos .pkg, enlaces de terminal, iCloud, permisos TCC, tamaños.
- `Sources/Huerfanos.swift`: restos de apps desinstaladas (archivos, permisos, ítems de inicio, root).
- `Sources/Extras.swift`: administrador (AppleScript con contraseña), Homebrew, Librería de root, extensiones del sistema y VPN, Dock, último uso e ítems de inicio.
- `Sources/OtrosSitios.swift`: conexiones con extensiones de navegador (NativeMessagingHosts de Chrome, Edge, Brave, Arc, Vivaldi, Opera, Firefox…; seguro si el `path` del JSON apunta dentro de la app; huérfanas si apunta a algo que ya no existe), archivos ocultos de la carpeta de usuario (`~/.app`, `~/.config`, `~/.local/share`, `~/.cache`, con lista de protegidos) y contenedores de servicios (`~/Library/Daemon Containers`, por `MCMMetadataIdentifier`).
- `Sources/Limpieza.swift`: pestaña Limpieza.
- `Sources/Copias.swift` + `VistaCopias.swift`: copias de seguridad de una app (guardar, leer, restaurar) y su ventana.
- `Sources/Llavero.swift`: contraseñas genéricas del llavero de inicio de sesión por Bundle ID exacto (`security dump-keychain`, sin secretos; se borran con `delete-generic-password`, sin marcar), copias del iPhone/iPad (MobileSync, sin marcar), «Arreglar Abrir con» (`lsregister -kill -r` + reiniciar Finder) y huérfanos de «Permitir en segundo plano» (`sfltool dumpbtm` como root, solo informativo y solo si está activada la Librería de root).
- `Sources/Borrador.swift`: mover a la Papelera, tccutil, pkgutil --forget, quitar del Dock y devolver a su sitio.
- `Sources/VistaMenu.swift`: ventana principal, menú lateral, tarjeta de actualización y columna de apps.
- `Sources/Estilo.swift`: piezas comunes del diseño, iconos y colores de cada sección.
- `Sources/VistaResumen.swift`: Resumen, aviso de versión nueva y notas.
- `Sources/Vistas.swift`: ficha de la app, listas de restos y las pestañas Huérfanos, Limpieza, Historial, Arranque y Extensiones.
- `FinderExt/`: extensión Finder Sync (menú contextual).
- `assets/draw_icon.py`: genera icono, remolino (`Logo.png`), logo con nombre claro/oscuro, iconos del menú del Finder y banner (Python + cairo). Fuente de la marca: Baloo 2 Medium (`assets/fonts/Baloo2-Medium.ttf`, licencia OFL), solo para generar las imágenes. Las «eee» son un trazo enlazado dibujado con curvas (`eee()`), con degradado. En la app la marca va como imagen (`SweeepClaro/Oscuro.png`).
- `Sources/Migracion.swift`: migración única desde SinRastro.

## Decisiones y preferencias del usuario

- Los restos dudosos van **marcados** por defecto. Solo se desmarca lo compartido con otra app instalada, lo de iCloud y lo informativo.
- Nada de `@State` ni macros (`@Observable`, `#Preview`): en el Mac del usuario falló el plugin de macros con BrilloSolar. Todo el estado va en ObservableObject.
- Administrador: `Admin.ejecutar` pide permiso una sola vez por sesión con Authorization Services (diálogo del sistema, admite Touch ID si macOS lo ofrece) y deja un bash de root abierto por una tubería solo con Sweeep (`AuthorizationExecuteWithPrivileges` por dlsym, arrancado con `zsh -p -c 'UID=0 && exec /bin/bash'`). Si no está disponible, vuelve a `do shell script … with administrator privileges`. Pedirlo «una vez para siempre» exigiría un helper privilegiado (necesita Developer ID de Apple) o guardar la contraseña: descartado de momento.
- El script de administrador va por la tubería (`Admin.orden`), nunca a un archivo del usuario. Si se cancela la contraseña al mirar la Librería de root, no se vuelve a pedir hasta que se busque otra vez, y sale el aviso «No se ha mirado en la Librería de root».
- Orden al borrar (`Borrador.borrar`): contraseña si la app la necesita, permisos de privacidad (`tccutil` deja de reconocer la app en cuanto se mueve), la app y, solo si se ha movido, el resto. Si se cancela, no se toca nada.
- Lo compartido se decide con la lista de apps entera y con su firma leída (`Apps.completar` guarda el resultado), y cuentan también las apps de discos desconectados (`Apps.noDisponibles`). Un resto compartido lo sigue siendo aunque otra fuente lo dé por seguro.
- Lo que forma parte de macOS (disco de solo lectura) y Sweeep misma no se analizan (`Apps.motivoIntocable`). Las apps de Apple de la App Store sí se pueden desinstalar; sus grupos `group.com.apple.*` salen compartidos.
- Huérfanos: solo identificadores con forma de Bundle ID (o contenedores «TEAMID.…» de desarrolladores sin apps instaladas) cuyo fabricante no tiene ninguna app ni paquete instalado. Agentes de launchd solo si su programa ya no existe. Protegidos: Apple, Atajos (`is.workflow.*`), Java y cachés de librerías internas (Branch, PLCrashReporter, Crashlytics…).
- La marca va en la barra lateral, no en la barra de título (macOS 26 la mete en una píldora). Desde la 2.1, réplica del logo que dio el usuario: remolino redondo de seis medias lunas (arcos de circunferencia descentrados, exteriores turquesa→azul encima de las interiores azul oscuro→azul) + «Sw» y «p» en Baloo 2 Medium (más fina que la Bold, a petición suya) y las tres «e» como un solo trazo enlazado tipo manuscrito con degradado azul oscuro `#1F47D6` → azul `#0A84FF` → turquesa `#2FB3C8`. El remolino no lleva recuadro y vale para claro y oscuro.
- Color de acento de la interfaz: azul `#0A84FF` (`Color.turquesa`, nombre heredado). Icono: recuadro **claro** (`#FFFFFF`→`#E8E9EE`) con el remolino (el usuario lo quiere claro por defecto). El menú del Finder sigue cambiando claro/oscuro según el modo.
- Nombre: «Sweep» está muy usado por otros limpiadores de Mac; «Sweeep» (tres e) estaba prácticamente libre.
- Menú del Finder: una sola entrada «Sweeep» con el logo y submenú Desinstalar / Restablecer (extensión Finder Sync; se activa o desactiva en Ajustes con `pluginkit`). El icono del menú es el de la app (con recuadro) a 18 pt, en versión clara u oscura según el modo, con una marca simplificada para tamaños pequeños (`Resources/MenuClaro.png` / `MenuOscuro.png`).

## Interfaz (4.0)

- Ventana propia sin barra de título visible: menú lateral (`MenuLateral`), columna de apps solo en Apps (`ColumnaApps`) y detalle. Se abre en Resumen. Los botones empiezan 30 pt por debajo del borde (`Medidas.arriba`): encima, la barra de título se queda con los clics.
- Todas las pestañas usan las piezas de `Estilo.swift`: `Encabezado`, `ListaTarjetas` + `.enTarjeta(primera:ultima:)`, `PantallaVacia`, `Buscando` (remolino girando), `Franja`, `NotaPie` y `PieAccion`. Las animaciones respetan «Reducir movimiento».
- Menú: Resumen · Tus apps (Apps, Actualizaciones, Arranque, Extensiones) · Liberar espacio (Limpieza, Huérfanos, Espacio) · Registro (Historial). Cada número sale cuando ya se ha buscado.
- El disco por colores de Resumen es aproximado (`Store.reparto`): lo que no se ha medido va a «Todo lo demás».
- Ajustes es una ventana propia por secciones (`VentanaAjustes`), como la de DayLux. Permisos solo consulta lo que macOS deja consultar sin preguntar; «Gestión de apps» no se puede comprobar y se dice.
- **`NOVEDADES.md`: añadir un apartado `## X.Y` en cada versión.** La app lo lee de `main` para «Qué hay de nuevo» y lleva una copia dentro para Acerca de.

## Funciones actuales (4.0)

- Actualización de Sweeep (2.6): mira `raw.githubusercontent.com/yuskilabs/Sweeep/app/VERSION.txt` al abrir (como mucho una vez al día si se queda abierta; ajuste `buscarActualizaciones`). Aviso en Resumen (con «Qué hay de nuevo») y al pie del menú, sección en Ajustes y entrada en el menú Sweeep. Nada se instala sin pulsar. La nueva debe cumplir el requisito de firma de la instalada (identificador + certificado). La anterior va a la Papelera; si algo falla se devuelve. La descarga no lleva cuarentena, así que no sale «Abrir igualmente». GitHub guarda en caché esos archivos unos 5 minutos.
- Desinstalar y Restablecer (borra datos y ajustes; deja la app), para una o varias apps.
- Búsqueda en la Librería del usuario y del sistema, `/private/var/folders`, `/Users/Shared`, recibos .pkg, enlaces de terminal, iCloud Drive (sin marcar), permisos TCC, fichas de Homebrew, extensiones del sistema/red y VPN (informativas) y Librería de root (opcional, con contraseña).
- Agentes de arranque detenidos con `launchctl bootout`. Reinicio de `cfprefsd` tras borrar preferencias. Quitar del Dock.
- Huérfanos: archivos, permisos de privacidad e ítems de inicio.
- Limpieza (pestaña propia, `Sources/Limpieza.swift`): cachés de `~/Library/Caches` y de los contenedores, registros de `~/Library/Logs` e informes de fallos, e instaladores (.dmg/.pkg, y comprimidos con nombre de una app instalada) en Descargas. El nombre de la app tiene que ser palabra completa y, en los comprimidos, seguir solo versión, procesador o palabras de instalador (`pareceInstalador`); si no, sale «Revisar» sin marcar. Solo cachés/registros de apps instaladas (por Bundle ID o nombre) o de su fabricante (carpeta compartida, p. ej. «Google»: sale como Compartido y sin marcar); nada de Apple, de librerías (Sentry, Crashlytics, CCTClearcutLogger…) ni de apps desinstaladas (eso es Huérfanos). Tres bloques (Instaladores, Cachés, Registros e Informes de fallos) con icono y nombre de la app. Los adjuntos de Mail, las copias del iPhone y los instaladores «Revisar» salen sin marcar; lo de apps abiertas sale marcado. Mínimo 512 KB por elemento.
- Homebrew: si la app es un cask instalado (Caskroom), resto «Quitar también de Homebrew»: su carpeta del Caskroom va a la Papelera como lo demás (desde la 2.5.2; antes se ejecutaba `brew uninstall`).
- Permisos delicados (Accesibilidad, Grabación de pantalla, Acceso total, etc.) se muestran aparte, solo informativos, con botón a su panel de Ajustes.
- Historial con «Devolver a su sitio». Exclusiones. Lista ordenable por nombre, tamaño o último uso.
- Apps solo para Intel (2.2): `Apps.arquitectura` lee la cabecera Mach-O del ejecutable principal (universal o de un solo procesador); solo x86_64 = «Intel». Etiqueta naranja en la lista, aviso en la cabecera (Rosetta deja de funcionar en general a partir de macOS 28; macOS 27 es el último con Rosetta completo) y enlace en la pantalla inicial. Filtro de la lista (botón de embudo junto al orden): Todas / Solo Intel / Sin usar en 3 meses (sin fecha de uso cuenta como sin usar), con número de apps y tamaño total al pie.
- Apps duplicadas (2.3): mismo Bundle ID en varias rutas (`Store.duplicadas`). `Apps.instaladas` mira también el primer nivel de Descargas y Escritorio, pero solo añade apps que ya están en Aplicaciones. Filtro «Duplicadas», etiqueta en la fila y aviso en la cabecera con «Ver la otra». Al analizar una copia con otra instalada sin seleccionar, todo lo que no es la propia .app sale Compartido y con aviso (sin marcar), porque `Buscador.restos` no considera «otras» las apps con el mismo Bundle ID.
- Menú del clic derecho en los restos (2.3): Vista rápida (`quickLookPreview`, también doble clic), Mostrar en el Finder, Copiar ruta y «No tocar nunca» (añade a exclusiones y lo quita de la lista). La lupa de cada fila ya existía.
- Pestaña Arranque (2.4, `Sources/Arranque.swift` + `VistaArranque` en Vistas): ítems de inicio (System Events), `~/Library/LaunchAgents`, `/Library/LaunchAgents` y `/Library/LaunchDaemons` sin `com.apple.*`, con su app (programa dentro de la app, etiqueta de la app o prefijo del Bundle ID = seguro; mismo fabricante = «Probable»), «En marcha» (`launchctl list`), desactivado (`launchctl print-disabled gui/UID` y `system`) y aviso si el programa ya no existe. Interruptor: agentes con `launchctl disable/enable gui/UID/etiqueta` + bootout/bootstrap; servicios igual en `system/` como administrador; ítems de inicio se quitan y Sweeep guarda nombre y ruta (`itemsInicioDesactivados` en UserDefaults) para volver a añadirlos. Papelera: plist a la Papelera con `Borrador` (se detiene antes) y entrada en el Historial; en ítems de inicio solo se quitan (la app no se toca). Se busca sola al abrir la pestaña.
- Pestaña Extensiones (2.5, `Sources/Extensiones.swift`): complementos sueltos de `~/Library` y `/Library` por grupos, filtrados por tipo de archivo y sin `com.apple.*`, con su app (`Coincidencia.evaluar`, o «Del mismo fabricante que…»). Nada marcado. Extensiones de navegador solo informativas (`soloInfo` + `enFinder`, que mantiene la lupa): Chromium por `manifest.json`, Firefox/Zen/LibreWolf por `extensions.json` y Safari con `pluginkit`. Las que van dentro de una app (widgets, compartir…) no se listan.
- Ficha de seguridad (2.5, `Sources/Seguridad.swift`): solo con una app elegida; se calcula aparte del análisis. `spctl -a -vv` (App Store, notarizada, sin verificar, firma dañada), firmante, sandbox y permisos de las dos TCC.db con su respuesta (`auth_value` 2 o 3 = permitido). La ubicación no está en TCC. Sustituye a las filas «Tiene permiso de…», que siguen con varias apps y ya no cuentan los denegados.
- Carpetas de apps (2.5): `Ajustes.carpetasApps`. Se recuerdan los Bundle ID (con Team ID) de cada carpeta añadida (`appsDeCarpetas`) para que un disco desconectado no convierta sus datos en huérfanos.
- Plazo de «sin usar» (2.5): `Ajustes.mesesSinUso` (1, 3, 6 o 12).
- Las pestañas van en filas de tres (`SelectorModo`).
- Perfiles de configuración (2.4): `profiles show -type configuration -output stdout-xml` como usuario y, si está activada la Librería de root, también como administrador (perfiles de todo el Mac). Sección informativa en Arranque con botón a Ajustes y resto informativo en el análisis de la app si el identificador coincide (en `Sistema.restos`).
- Tamaño con datos (2.4): tercera pasada al cargar apps (`Apps.tamanoDatos`): carpetas con su Bundle ID en Containers, Application Scripts, Application Support, Caches, HTTPStorages, WebKit, Saved Application State, Preferences y Logs; las de su nombre si ninguna otra app se llama igual; y sus Group Containers no compartidos. Orden «Con datos» y en la cabecera «X + Y de datos». Es una estimación; el análisis completo encuentra más.
- Atajos (2.4, menú Acciones): ⌘F buscador de apps (`@FocusState` en `CampoBusqueda`), ⌘R volver a buscar en la pestaña actual, ⌘⌫ confirmar borrado de lo marcado (si hay un campo de texto activo, borra el texto como siempre).
- Copiar lista (2.3): botón en la barra inferior; texto con ☑/☐, ruta, tamaño y motivo, agrupado por categoría o dueño.
- Iconos (2.7, `Sources/Iconos.swift`): `IconoArchivo(ruta)` los pide por detrás y los dibuja en un mapa de bits. No usar `NSWorkspace.icon` al dibujar: en frío puede tardar segundos y para la ventana.
- Pestaña Espacio (2.7, `Sources/Espacio.swift` + `VistaEspacio.swift`): `AnalisisEspacio.recorrer` con `fts` (enlaces duros una sola vez, sin seguir enlaces ni salir del disco, sin descargar archivos de la nube, paquetes como un solo elemento). `intocable(ruta)` decide qué no se puede mover. Los nodos de menos de 1 MB se agrupan. Fecha de uso de los grandes por Spotlight.
- Limpieza ampliada (2.8, `Sources/LimpiezaExtra.swift`): `electron` (solo si se reconoce Chromium por «Code Cache», «GPUCache» o «CachedData»), `sitios` (rutas fijas; las que tienen `aviso` salen sin marcar: modelos de IA, Playwright, máquina virtual de Claude…), `versionesClaude` (conserva la que se usa y la más nueva), `descargasAMedias` (las de menos de 3 días, sin marcar). De las apps de IA no se tocan conversaciones, memorias ni skills. Lo de iCloud, siempre sin marcar.
- Reparar (2.8, `enum Reparacion`): cada una pide confirmación. Iconos y Spotlight piden contraseña. La caché de iconos va a la Papelera.
- Menciones (2.8, `enum Menciones`): solo aviso, con el número de línea; nunca se enseña el contenido, que puede llevar claves. `Resto.clave` permite varios avisos sobre el mismo archivo.
- Pestaña Actualizaciones (2.9, `Sources/Novedades.swift` + `VistaNovedades.swift`): App Store con `itunes.apple.com/lookup`, appcast de Sparkle (`SUFeedURL`; sin betas ni versiones que no valen para este macOS) y, si no, la versión de `cask.json`. Solo consulta al pulsar. Las apps sin fuente o que no contestan se enseñan al pie, no se callan.
- Resumen (3.0, `Sources/VistaResumen.swift`, `Store.revisarTodo`): no borra nada; cada tarjeta lleva a su pestaña.
- Duplicados (3.0, `Sources/Duplicados.swift`, tercera vista de Espacio): archivos de 1 MB o más con el mismo SHA-256. No entra en fototecas, paquetes, `node_modules`, ocultos ni nube. Siempre queda una copia sin marcar (`mejor`: la que no parece copia, fuera de Descargas, la más antigua). Los clones de APFS se detectan (`ATTR_CMNEXT_CLONEID`) y no se cuentan como espacio liberable. Justo antes de borrar, `separar` comprueba que nada haya cambiado.
- Copias de seguridad (3.2, `Sources/Copias.swift`): archivo `.sweeep` = tar.gz con `manifiesto.json` primero y los archivos con ruta relativa a la carpeta del usuario. Entran contenedores, datos, preferencias, estado, web y ocultos; no entran cachés (tampoco las de Chromium ni las de los contenedores), registros, llavero, permisos, iCloud ni nada de fuera de la carpeta del usuario. Lo compartido sale sin marcar. `rutaValida` decide qué rutas valen, **al guardar y al restaurar** (la copia puede venir de cualquiera): no ampliarla sin pensarlo. Si algo no se puede leer, no hay copia. Se comprueba entera antes de darla por buena. No cambiar el formato sin subir `Copias.formato`.
- Restaurar una copia: se extrae aparte, se cierra la app, lo actual va a la Papelera y se coloca lo de la copia; si algo falla, se deja como estaba. La entrada del Historial lleva `puestos`: «Devolver a su sitio» aparta antes lo restaurado (y eso también queda en el Historial). Solo se ofrece si está en la Papelera todo lo de antes.
- Copia antes de desinstalar o restablecer: botón en la confirmación (una sola app). Se borra solo si la copia ha quedado comprobada y la selección no ha cambiado (`Store.previsto`).
- Registro en `~/Library/Logs/Sweeep.log`.

## Historial

- 4.0.2: el botón «Revisar» es el remolino sobre un disco claro, como el icono de la app, y gira mientras busca. Lo eligió el usuario entre cinco dibujos.
- 4.0.1: botón «Revisar» rehecho (al usuario le parecía feo el aro plano): relleno con el degradado de la marca, icono y texto en blanco, sombra suave y arco girando mientras busca.
- 4.0: **rediseño** aprobado por el usuario con una maqueta: menú lateral por grupos con números, Resumen como pantalla de inicio (lo que se puede liberar, disco por colores y tarjetas), aviso de versión nueva con lo que trae, Ajustes por secciones con Permisos y el mismo estilo en todas las pestañas. No cambia cómo se busca ni cómo se borra.
- 3.2: **copias de seguridad** de los ajustes y datos de una app: «Guardar copia…» en su ficha, «Restaurar una copia…» en el menú Acciones y en la pantalla inicial (o doble clic en el archivo), y «Guardar antes una copia…» al desinstalar o restablecer.
- 3.1: 27 correcciones de una auditoría de todo el código. Graves: (1) una app abierta desde el menú del Finder con Sweeep cerrado se comparaba con una lista vacía y marcaba lo que comparte con otras; (2) las carpetas `rmdir` de las fichas de Homebrew («Google» entera) se movían con lo de dentro. Medios: apps de macOS y Sweeep protegidas también al arrastrarlas; instaladores por palabra completa; cancelar la contraseña ya no deja la app sin sus datos; cerrar Sweeep a mitad de un borrado espera a terminar y guarda el Historial; permisos antes de mover la app; apps de discos desconectados; aviso de iCloud en Espacio, Duplicados e instaladores; adjuntos de Mail sin marcar; agentes sin ruta absoluta (`python3 guion.py`); la confirmación separa lo que no se puede devolver. Leves: Historial con número de archivo (`inodos`), atómico y con copia del ilegible; discos desconectados en Huérfanos y Arranque; script de administrador sin archivo; fichas de Homebrew con el mismo nombre de app (`Homebrew.elegir`); copias repetidas en el Dock y al cerrar; ítems de inicio por nombre y ruta; llavero sin cuenta; Espacio sale de la carpeta movida; dueño de los agentes por identificador completo; avisos cuando falta la contraseña o el permiso de Automatización; rutas en el Historial de Limpieza; textos del filtro y de Limpieza; ⌘R mientras se leen las apps.
- 3.0.1: en Actualizaciones, las apps que vienen de Homebrew llevan «Ir a su web» y «Abrir la app» (algunas se actualizan solas con un sistema que Sweeep no reconoce).
- 3.0: pestaña **Resumen** («Revisar todo»: lanza Limpieza, Huérfanos, Arranque y Actualizaciones a la vez y suma lo liberable) y **Duplicados** dentro de Espacio, comparados por contenido.
- 2.9: pestaña **Actualizaciones**: qué apps tienen una versión nueva según la App Store, su autor (Sparkle) o Homebrew. Solo avisa.
- 2.8: Limpieza más completa (cachés internas de apps Electron, Homebrew y herramientas de desarrollo, Claude Code y otras apps de IA, descargas a medias, instaladores también en Escritorio e iCloud Drive), menú **Reparar** (Abrir con, iconos, Vista rápida, Spotlight) y aviso en Huérfanos de apps borradas que siguen en la configuración de la terminal o de MCP.
- 2.7: pestaña **Espacio**: carpetas ordenadas por tamaño con barras y archivos grandes (≥ 50 MB), con filtro por antigüedad. Nada marcado; todo a la Papelera. Carpetas del sistema, contenedores, fototecas, llaveros y configuración, con candado. Los iconos se cargan por detrás: la ventana se quedaba parada mientras macOS los preparaba. Calcular tamaños va en su propia cola y ya no hace esperar a búsquedas ni borrados. La barra inferior tiene versión corta y no se parte en ventanas estrechas.
- 2.6: Sweeep se actualiza desde GitHub con un clic. Extensiones: nombre real de los perfiles de Chrome y similares (`Local State`), «Puede ser de…» por el nombre (`parecida`) y sin «0 KB» en las de navegador.
- 2.5.2: correcciones tras revisar el código. (1) Homebrew: ya no se ejecuta `brew uninstall --cask --force` (borraba sin pasar por la Papelera, incluso la app si no se había podido mover); la carpeta del Caskroom va a la Papelera. (2) Exclusiones: una carpeta que contiene algo excluido sale como aviso y no se mueve (`Resto.proteger`), con un último control en `Borrador`. (3) Un Bundle ID solo coincide entero (`Coincidencia.contieneID`): `com.google.chromeremotedesktop` ya no es «Seguro» de Chrome. (4) Lo propio de una app dentro de una carpeta de fabricante compartida (`Google/Chrome`) se enseña aparte; antes `terminar` lo descartaba. `sinAnidados` evita contarlo o moverlo dos veces. (5) Historial: si algo no se pudo devolver, la entrada sigue disponible con lo pendiente.
- 2.5.1: firma con el certificado nuevo «Yuskilabs» (hay que volver a dar los permisos una vez).
- 2.5: Arranque distingue los plist sin programa («No arranca nada», interruptor apagado y bloqueado), que salían como «Desactivado en Ajustes» (los keystone antiguos de Google). Pestaña Extensiones, ficha de seguridad, carpetas de apps y plazo de «sin usar». Pestañas en dos filas. Arranque ya no se queda cargando si se abre antes de leer las apps.
- 2.4.1: Arranque ya no atribuye a una app lo que solo es del mismo fabricante (el actualizador de Google salía como «Gemini»): sale con el nombre de su .app/.bundle, su icono y «Compartido · de Chrome, Gemini». El interruptor lee también lo desactivado en Ajustes › Ítems de inicio › Actividad en segundo plano (no queda en `print-disabled`): activo = sin desactivar con launchctl **y** cargado (`launchctl list` para agentes, `launchctl print system/etiqueta` para servicios). Si al activar macOS no lo carga, se avisa y se abre ese panel.
- 2.4: pestaña Arranque (interruptor, Finder y Papelera), perfiles de configuración, orden por tamaño con datos y atajos ⌘F, ⌘R y ⌘⌫. Barra lateral algo más ancha para las cinco pestañas.
- 2.3: apps duplicadas (con datos protegidos para la copia que se queda), menú del clic derecho en los restos con vista rápida y exclusión, y «Copiar lista».
- 2.2: apps solo para Intel marcadas y con aviso de macOS 28; filtro de la lista «Solo Intel» y «Sin usar en 3 meses» con total al pie.
- 1.0: desinstalador completo y huérfanos.
- 1.0.1: protegidos Atajos de Apple, Java y cachés de librerías en los huérfanos. Probado por el usuario: encuentra más restos que AppCleaner.
- 1.1: Restablecer, menú del Finder (Servicios), barra inferior y título rediseñados, nuevos rastros (TCC, terminal, iCloud, recientes, etc.).
- 1.2: menú del Finder como extensión Finder Sync con logo y submenú, panel de Ajustes, Homebrew, Dock, huérfanos de permisos e ítems de inicio, root, extensiones del sistema/red/VPN, devolver a su sitio, orden por tamaño o uso, varias apps a la vez, exclusiones, nueva identidad (logos, banner) y entrega por el chat.
- 1.2.1: marca con letra redondeada muy negrita, logo recortado y más grande junto al nombre, icono del menú del Finder más grande y nítido (icono de la app claro u oscuro según el modo).
- 1.3: contraseña de administrador una sola vez por sesión (con Touch ID si macOS lo ofrece), marca con Baloo 2 (Sin 500 / Rastro 800) dentro de la app, banner apaisado 1280×400 sin «yuskilabs».
- 1.4: pestaña Limpieza (cachés, registros, instaladores en Descargas), desinstalar también de Homebrew, permisos delicados con enlace a Ajustes, logo con nombre en la pantalla inicial, texto de la barra lateral 2 pt más abajo.
- 1.4.1: Limpieza afinada (sin cachés de macOS ni librerías, carpetas de fabricante como Compartido, bloques por tipo con icono de la app) y logo de yuskilabs al final del LÉEME (`assets/yuskilabs-claro.svg` / `-oscuro.svg`).
- 2.1.3: el aviso de permisos huérfanos ya no manda a Ajustes (macOS no enseña allí las apps borradas): explica que no hacen nada y que se quitan reinstalando la app y desinstalándola con Sweeep.
- 2.1.2: permisos de privacidad de apps ya borradas pasan a ser aviso con botón a su panel de Ajustes: `tccutil` no los restablece («No such bundle identifier») y la TCC.db del sistema está protegida por SIP, así que antes parecía que se borraban y volvían a salir. El borrado como administrador ya no da por bueno un `tccutil` que falla.
- 2.1.1: Huérfanos ya no confunde registros rotados del sistema (`/private/var/log/wifi.log.0.bz2`…) con identificadores de apps.
- 2.1: marca rehecha como el logo del usuario: remolino más redondo, «eee» enlazadas en un solo trazo, Baloo 2 Medium e icono claro. La marca de la app pasa a ser imagen.
- 2.0: **cambio de nombre a Sweeep**: identificador `com.yuskilabs.sweeep`, remolino nuevo, marca en Poppins con las tres «e» de colores, icono, banner y LÉEME nuevos, acento azul. Migra ajustes, exclusiones e historial de SinRastro. Hay que volver a dar Acceso total al disco y activar el menú del Finder.
- 1.6: Limpieza con copias del iPhone/iPad, adjuntos de Mail y botón «Arreglar Abrir con»; contraseñas del llavero de la app (sin marcar); aviso de «Permitir en segundo plano» huérfanos.
- 1.5: ajuste «Forzar el cierre» (apagado por defecto; 5 s y fuerza), conexiones con extensiones de navegador (también en Huérfanos), archivos ocultos de la carpeta de usuario, Daemon Containers y nuevas ubicaciones tras comparar con Pearcleaner: Audio CLAP/MAS, Automator, CoreImage, Dictionaries, Mail/Bundles, Safari/Extensions, FileProvider, /Users/Shared/Library, /Library/Filesystems, SecurityAgentPlugins, DirectoryServices, Image Capture, plugins de Avid/Digidesign/Final Cut, /Library/Receipts, /private/var/log, /private/tmp, /etc/paths.d, manpaths.d, newsyslog.d y /usr/local/{etc,share,var,opt}.
- 1.4.3: Limpieza ya no cierra apps: las abiertas salen marcadas con «Está abierta» y una explicación al pie (se limpian igual). Quitado «Cerrar y limpiar». Al desinstalar/restablecer, la app principal ya no se fuerza a cerrar (puede tener cambios sin guardar): si no se cierra en 15 s, no se toca nada suyo y se avisa; los procesos auxiliares sí se fuerzan.
- 1.4.2: botón «Cerrar y limpiar» en Limpieza para apps abiertas (cierra la app, mueve ese elemento a la Papelera y la vuelve a abrir). El desinstalador y Restablecer ya cerraban la app antes desde la 1.0/1.1.

## Pendiente de comprobar en el Mac

- 4.0: el diseño con los iconos reales (en los Mac de GitHub no cargan), arrastrar la ventana por arriba, ⌘, y el estado de Automatización en Permisos.
- 3.2: copias con apps reales del usuario, sobre todo de la App Store (en GitHub se probó con una app propia con sandbox) y el doble clic en el archivo `.sweeep`.
- 3.1: con la contraseña de verdad (en GitHub se simula): cancelar al desinstalar una app del sistema y Librería de root. Desinstalar desde el menú del Finder con Sweeep cerrado.
- 3.0: Resumen y Duplicados con los archivos reales del usuario.
- 2.9: falsos avisos en Actualizaciones (versiones que Homebrew escribe de otra forma).
- 2.8: reparar iconos y Spotlight (piden contraseña; en GitHub solo se probaron las órdenes, sin el diálogo). Que Limpieza no proponga nada que se eche en falta.
- 2.7: Espacio en el Mac del usuario: tiempo de «Tu carpeta» y «Todo el Mac», y que nada delicado se pueda marcar.
- 2.6: la primera actualización real desde la app (probado en un Mac de GitHub con una app de prueba, sin interfaz) y que los permisos se conserven.
- 2.5.2: Chrome con otra app de Google instalada («Google» Compartido y sin marcar, «Chrome» de dentro aparte), una exclusión dentro de una carpeta de restos y, si hay casks, que `brew list --cask` deje de enseñar la app.
- 2.5: ficha (App Store, notarizada y app propia; permisos permitidos y denegados), Extensiones (nombres de Chrome y Safari), carpeta añadida y disco desconectado, plazo y pestañas en dos filas.
- 2.4.1: que lo apagado en Ajustes salga como «Desactivado en Ajustes» y los servicios (daemons) salgan con su estado real (depende de que `launchctl print system/…` funcione sin contraseña).
- 2.4: Arranque (que desactivar/activar agentes y servicios funcione y se mantenga tras reiniciar; quitar y volver a añadir ítems de inicio; Papelera y devolver desde el Historial), perfiles (salida de `profiles` como usuario), «Con datos», atajos y que las cinco pestañas quepan en la barra lateral.

- 2.3: duplicadas (prueba con una copia en Descargas), que al quitar una copia los datos salgan sin marcar, vista rápida (clic derecho y doble clic, sin que el doble clic moleste al marcar), «No tocar nunca» y «Copiar lista».

- 2.2: que las apps Intel salgan bien marcadas (y ninguna universal por error), el menú del filtro y el total al pie.

- Probado 20/12 (2.1.x): restos de SinRastro bien detectados; Huérfanos limpio tras quitar los permisos huérfanos con `tccutil reset Accessibility/ListenEvent` (única forma sin desactivar SIP).

- 2.1: marca en la barra lateral y Ajustes (imagen), icono claro en el Dock y Finder.
- 2.0: que se migren ajustes e historial, que la marca (Poppins y «eee») se vea bien y alineada, icono y menú del Finder nuevos, y que Sweeep encuentre los restos del SinRastro viejo.

- 1.6: llavero (puede pedir permiso al borrar), «Abrir con», copias del iPhone, sfltool dumpbtm.
- 1.5: que los archivos ocultos y las nuevas ubicaciones no den falsos positivos; conexiones de navegador; forzar cierre.

- 1.4.3: limpieza con apps abiertas; desinstalar una app abierta con cambios sin guardar.
- 1.4: pestaña Limpieza (probada: encontró lo esperado, pero se colaban cachés de Apple → corregido en 1.4.1), brew uninstall --cask, botones de permisos a Ajustes, pantalla inicial.

- 1.3: que la contraseña se pida una sola vez por sesión, si sale Touch ID, y que borrar/restaurar/Librería de root sigan funcionando con la sesión de root.

- Que macOS acepte la extensión Finder Sync firmada con el certificado propio y que el menú aparezca (si no, revisar Ajustes › General › Elementos de inicio y extensiones › Finder).
- Ítems de inicio huérfanos (pide permiso de Automatización para Eventos del Sistema).
- Librería de root, restaurar desde el historial y quitar del Dock.

## Ideas pendientes

- El usuario no quiso los atajos ⌘1 a ⌘6 para las pestañas (23/12).

- No se tocan a propósito: extensiones instaladas desde la tienda del navegador (se quitan en el navegador), Documentos/Escritorio, ~/Library/CloudStorage (archivos del usuario), llavero.

- Descartadas tras comparar con CleanMyMac, OnyX, DaisyDisk, GrandPerspective, Stats, Mole y MacCleaner Pro (23/12): liberar RAM, reparar permisos, quitar idiomas o código Intel, trituradora, vaciar papeleras, antivirus, monitor en la barra de menús, limpiar nube, correo o pestañas y ajustes ocultos. Se copian ideas, no código (Mole es GPL; Pearcleaner lleva Commons Clause).

- Pruebas en un Mac de GitHub con capturas: rama `claude/project-thread-72t0vx`, carpeta `prueba/`. Las de la 3.1 (`correcciones.swift`, más las anteriores), en `claude/project-thread-724u2v`. No fusionarlas con `main`.

- Descartadas de momento (20/12): vigilar la Papelera, exportar informe («Copiar lista» hecho en la 2.3), comando de terminal `sinrastro` (solo si lo pide para BetterTouchTool/Atajos).

