import Foundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct Mensaje {
    let titulo: String
    let texto: String
}

final class Store: ObservableObject {
    static let shared = Store()

    enum Modo: String, CaseIterable, Identifiable {
        case resumen = "Resumen", apps = "Apps", huerfanos = "Huérfanos", limpieza = "Limpieza", espacio = "Espacio", actualizaciones = "Actualizaciones", arranque = "Arranque", extensiones = "Extensiones", historial = "Historial"
        var id: String { rawValue }
    }

    enum Accion: String, CaseIterable, Identifiable {
        case desinstalar = "Desinstalar", restablecer = "Restablecer"
        var id: String { rawValue }
    }

    enum Orden: String, CaseIterable, Identifiable {
        case nombre = "Nombre", tamano = "Tamaño", total = "Con datos", uso = "Último uso"
        var id: String { rawValue }
    }

    enum Filtro: String, CaseIterable, Identifiable {
        case todas = "Todas las apps", intel = "Solo Intel (Rosetta)", olvidadas = "Sin usar", duplicadas = "Duplicadas"
        var id: String { rawValue }
        /// El plazo de «sin usar» se elige en Ajustes.
        var titulo: String {
            self == .olvidadas ? "Sin usar en \(Ajustes.plazo(Ajustes.shared.mesesSinUso))" : rawValue
        }
    }

    @Published var modo: Modo = .resumen
    @Published var apps: [AppInfo] = []
    @Published var cargandoApps = false
    @Published var completandoApps = false
    @Published var calculandoDatos = false
    @Published var busqueda = ""
    @Published var orden: Orden = .nombre
    @Published var filtro: Filtro = .todas
    @Published var seleccionadas: Set<String> = [] {
        didSet { if seleccionadas != oldValue { analizarSeleccion() } }
    }

    @Published var accion: Accion = .desinstalar
    @Published var restos: [Resto] = []
    @Published var marcados: Set<String> = []
    @Published var analizando = false

    @Published var huerfanos: [Resto] = []
    @Published var marcadosHuerfanos: Set<String> = []
    @Published var buscandoHuerfanos = false
    @Published var huerfanosBuscados = false

    @Published var limpieza: [Resto] = []
    @Published var marcadosLimpieza: Set<String> = []
    @Published var buscandoLimpieza = false
    @Published var limpiezaBuscada = false

    @Published var arranque: [ElementoArranque] = []
    @Published var buscandoArranque = false
    @Published var arranqueBuscado = false
    @Published var cambiandoArranque: Set<String> = []
    @Published var arranqueABorrar: ElementoArranque?
    @Published var perfiles: [PerfilConfiguracion] = []
    @Published var arranqueSinItems = false     // macOS no deja leer los ítems de inicio

    @Published var extensiones: [Resto] = []
    @Published var marcadosExtensiones: Set<String> = []
    @Published var buscandoExtensiones = false
    @Published var extensionesBuscadas = false

    @Published var ficha: FichaSeguridad?      // de la app seleccionada, si solo hay una

    @Published var historial: [EntradaHistorial] = []
    @Published var accesoTotal = true

    @Published var confirmando = false
    @Published var borrando = false { didSet { if !borrando { salirSiToca() } } }
    @Published var mensaje: Mensaje?
    @Published var vistaRapida: URL?
    @Published var listaCopiada = false

    private var modoConfirmacion: Modo = .apps
    private var generacion = 0
    let cola = DispatchQueue(label: "sweeep.trabajo", qos: .userInitiated)
    /// Aparte, para que calcular tamaños (que puede tardar) no haga esperar a las búsquedas ni al borrado.
    private let colaTamanos = DispatchQueue(label: "sweeep.tamanos", qos: .utility)

    /// Si se cierra Sweeep a mitad de un borrado, espera a terminar y a guardar el Historial.
    private var salirAlAcabar = false
    func puedeSalir() -> Bool {
        guard borrando || reparando != nil else { return true }
        salirAlAcabar = true
        return false
    }
    private func salirSiToca() {
        guard salirAlAcabar else { return }
        salirAlAcabar = false
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }

    init() {
        Migracion.desdeSinRastro()
        cargarHistorial()
        comprobarAcceso()
        cargarApps()
        Log.write("Sweeep \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?") abierto")
    }

    // MARK: - Apps

    /// La app seleccionada, si solo hay una.
    var appActual: AppInfo? {
        guard seleccionadas.count == 1, let id = seleccionadas.first else { return nil }
        return apps.first { $0.id == id }
    }

    var appsSeleccionadas: [AppInfo] { apps.filter { seleccionadas.contains($0.id) } }
    /// Con una app elegida y su búsqueda terminada.
    var sePuedeCopiar: Bool { modo == .apps && appActual != nil && !analizando && !borrando }
    var varias: Bool { seleccionadas.count > 1 }

    /// Al restablecer solo se ven los datos y ajustes; la app y lo que instaló se quedan.
    var restosVisibles: [Resto] {
        accion == .restablecer ? restos.filter { $0.categoria.esDato } : restos
    }

    var appsFiltradas: [AppInfo] {
        let b = busqueda.trimmingCharacters(in: .whitespaces)
        var lista = b.isEmpty ? apps : apps.filter {
            $0.nombreVisible.localizedCaseInsensitiveContains(b) || $0.bundleID.localizedCaseInsensitiveContains(b)
        }
        switch filtro {
        case .todas: break
        case .intel: lista = lista.filter { $0.arquitectura == .intel }
        case .olvidadas:
            let o = Set(olvidadas.map(\.id))
            lista = lista.filter { o.contains($0.id) }
        case .duplicadas:
            let d = duplicadas
            lista = lista.filter { d.contains($0.id) }.sorted {
                $0.bundleID.lowercased() == $1.bundleID.lowercased() ? $0.url.path < $1.url.path
                    : $0.nombreVisible.localizedCaseInsensitiveCompare($1.nombreVisible) == .orderedAscending
            }
            return lista
        }
        switch orden {
        case .nombre:
            break
        case .tamano:
            lista.sort { ($0.tamano ?? -1) > ($1.tamano ?? -1) }
        case .total:
            lista.sort { ($0.tamanoTotal ?? -1) > ($1.tamanoTotal ?? -1) }
        case .uso:
            lista.sort { ($0.ultimoUso ?? .distantPast) < ($1.ultimoUso ?? .distantPast) }
        }
        return lista
    }

    /// Apps de las que hay más de una copia (mismo Bundle ID en varios sitios).
    var duplicadas: Set<String> {
        let g = Dictionary(grouping: apps) { $0.bundleID.lowercased() }
        return Set(g.values.filter { $0.count > 1 }.flatMap { $0.map(\.id) })
    }

    /// Las otras copias de una app.
    func otrasCopias(_ a: AppInfo) -> [AppInfo] {
        apps.filter { $0.id != a.id && $0.bundleID.lowercased() == a.bundleID.lowercased() }
    }

    var numeroIntel: Int { apps.filter { $0.arquitectura == .intel }.count }

    /// Resumen de la lista filtrada para el pie de la barra lateral.
    var resumenFiltro: String {
        let l = appsFiltradas
        let b = busqueda.trimmingCharacters(in: .whitespaces)
        if l.isEmpty && !b.isEmpty { return "Ninguna app de este filtro coincide con «\(b)»." }
        if l.isEmpty {
            switch filtro {
            case .intel: return "Ninguna app necesita Rosetta. Todas están listas para los próximos macOS."
            case .duplicadas: return "No tienes ninguna app repetida."
            default: return "Has usado todas tus apps en el último plazo de \(Ajustes.plazo(Ajustes.shared.mesesSinUso))."
            }
        }
        if filtro == .duplicadas {
            return "Misma app en varios sitios. Al quitar una copia, sus datos se quedan para la otra."
        }
        let total = l.compactMap(\.tamano).reduce(0, +)
        let n = l.count == 1 ? "1 app" : "\(l.count) apps"
        let pie = filtro == .intel ? "Necesitan Rosetta: dejarán de abrirse a partir de macOS 28."
                                   : "Puede que ya no las necesites."
        return "\(n) · \(Formato.tamano(total)). \(pie)"
    }

    /// Copia la lista de restos como texto (para guardarla o compartirla).
    func copiarLista(_ lista: [Resto], marcados: Set<String>, modo: Modo) {
        let titulo: String
        switch modo {
        case .apps:
            let nombres = appsSeleccionadas.map(\.nombreVisible).joined(separator: ", ")
            titulo = "\(accion.rawValue): \(nombres)"
        case .huerfanos: titulo = "Restos huérfanos"
        case .limpieza: titulo = "Limpieza"
        case .historial: titulo = "Historial"
        case .arranque: titulo = "Arranque"
        case .extensiones: titulo = "Extensiones"
        case .espacio: titulo = "Espacio"
        case .resumen: titulo = "Resumen"
        case .actualizaciones: titulo = "Actualizaciones"
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        var t = "Sweeep \(version) · \(titulo) · \(Formato.fecha.string(from: Date()))\n"
        let porCategoria = Dictionary(grouping: lista) { modo == .apps ? $0.categoria.titulo : ($0.dueno ?? $0.categoria.titulo) }
        for k in porCategoria.keys.sorted(by: { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }) {
            t += "\n\(k)\n"
            for r in porCategoria[k]!.sorted(by: { $0.id < $1.id }) {
                let caja = r.soloInfo ? "ⓘ" : (marcados.contains(r.id) ? "☑" : "☐")
                let nombre = r.esArchivo ? Formato.ruta(r.url) : (r.titulo ?? r.url.lastPathComponent)
                let tam = r.esArchivo && r.tamano > 0 ? " · \(Formato.tamano(r.tamano))" : ""
                t += "  \(caja) \(nombre)\(tam) · \(r.motivo)\n"
            }
        }
        let sel = lista.filter { !$0.soloInfo && marcados.contains($0.id) }.sinAnidados
        t += "\nMarcados: \(sel.count) de \(lista.filter { !$0.soloInfo }.count) · \(Formato.tamano(sel.reduce(0) { $0 + $1.tamano }))\n"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(t, forType: .string)
        listaCopiada = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.listaCopiada = false }
    }

    /// Añade un resto a las exclusiones y lo quita de las listas.
    func excluir(_ r: Resto) {
        let a = Ajustes.shared
        if !a.exclusiones.contains(r.url.path) { a.exclusiones.append(r.url.path); a.exclusiones.sort() }
        restos.removeAll { $0.id == r.id }; marcados.remove(r.id)
        huerfanos.removeAll { $0.id == r.id }; marcadosHuerfanos.remove(r.id)
        limpieza.removeAll { $0.id == r.id }; marcadosLimpieza.remove(r.id)
        extensiones.removeAll { $0.id == r.id }; marcadosExtensiones.remove(r.id)
        // Las carpetas que lo contienen tampoco se pueden mover ya.
        for i in restos.indices { restos[i].proteger(excluidos: [r.id]) }
        for i in huerfanos.indices { huerfanos[i].proteger(excluidos: [r.id]) }
        for i in limpieza.indices { limpieza[i].proteger(excluidos: [r.id]) }
        for i in extensiones.indices { extensiones[i].proteger(excluidos: [r.id]) }
        Log.write("excluido \(r.url.path)")
    }

    func cargarApps() {
        cargandoApps = true
        cola.async {
            let rapida = Apps.instaladas()
            DispatchQueue.main.async {
                // Las apps abiertas desde otro sitio (arrastradas o desde el Finder) siguen mientras estén elegidas.
                let ids = Set(rapida.map(\.id))
                let sueltas = self.apps.filter {
                    self.seleccionadas.contains($0.id) && !ids.contains($0.id) && FileManager.default.fileExists(atPath: $0.url.path)
                }
                self.apps = sueltas.isEmpty ? rapida : (rapida + sueltas).sorted {
                    $0.nombreVisible.localizedCaseInsensitiveCompare($1.nombreVisible) == .orderedAscending
                }
                self.cargandoApps = false
                self.completandoApps = true
                // Con la lista nueva hay que volver a mirar qué comparte la app elegida con las demás.
                let quedan = self.seleccionadas.intersection(self.apps.map(\.id))
                if quedan != self.seleccionadas { self.seleccionadas = quedan }
                else if !quedan.isEmpty { self.analizarSeleccion() }
            }
            self.colaTamanos.async {
                // Segunda pasada: firma, componentes, tamaño y último uso de todas.
                let completas = rapida.map(Apps.completar)
                DispatchQueue.main.async {
                    var porID: [String: AppInfo] = [:]
                    completas.forEach { porID[$0.id] = $0 }
                    self.apps = self.apps.map { porID[$0.id] ?? $0 }
                    self.completandoApps = false
                    self.calculandoDatos = true
                }
                // Tercera pasada: lo que ocupan sus datos en la Librería.
                var datos: [String: Int64] = [:]
                for a in completas { datos[a.id] = Apps.tamanoDatos(a, todas: completas) }
                DispatchQueue.main.async {
                    self.apps = self.apps.map { a in
                        var b = a
                        if let d = datos[a.id] { b.tamanoDatos = d }
                        return b
                    }
                    self.calculandoDatos = false
                }
            }
        }
    }

    func analizarSeleccion() {
        let elegidas = appsSeleccionadas
        generacion += 1
        let gen = generacion
        restos = []
        marcados = []
        ficha = nil
        guard !elegidas.isEmpty else { analizando = false; return }
        analizando = true
        if cargandoApps { return }      // sin la lista entera no se sabe qué se comparte: cargarApps lo lanza al acabar
        let ids = Set(elegidas.map(\.id))
        let conocidas = apps.filter { !ids.contains($0.id) }
        let varias = elegidas.count > 1
        cola.async {
            var porRuta: [String: Resto] = [:]
            var completas: [AppInfo] = []
            // Hacen falta la firma y los grupos de todas; si no, lo compartido saldría como si fuera solo de esta.
            let otras = conocidas.map { Apps.completar($0, conTamano: false) } + Apps.noDisponibles()
            for app in elegidas {
                let completa = Apps.completar(app)
                completas.append(completa)
                let copias = otras.filter { $0.bundleID.lowercased() == completa.bundleID.lowercased() }
                for var r in Buscador.restos(de: completa, otras: otras) {
                    if varias { r.dueno = completa.nombreVisible }
                    // Con una sola app, los permisos ya salen en la ficha de seguridad.
                    else if r.id.hasPrefix("/private/var/db/tcc-info/") { continue }
                    if let c = copias.first, r.categoria != .app {
                        // Hay otra copia instalada que sigue usando los mismos datos.
                        r.compartido = true
                        r.aviso = "También lo usa la otra copia (\(Formato.ruta(c.url)))"
                    }
                    if let e = porRuta[r.id], e.confianza >= r.confianza { continue }
                    porRuta[r.id] = r
                }
                Log.write("analizada \(completa.bundleID) (team \(completa.teamID ?? "-"), grupos \(completa.grupos.count), componentes \(completa.idsInternos.count))")
            }
            let r = Buscador.terminar(Array(porRuta.values))
            DispatchQueue.main.async {
                guard gen == self.generacion else { return }
                for c in completas {
                    if let i = self.apps.firstIndex(where: { $0.id == c.id }) { self.apps[i] = c }
                }
                self.restos = r
                self.marcados = Set(r.filter { $0.marcadoPorDefecto }.map(\.id))
                self.analizando = false
            }
            // La ficha va aparte: comprobar la firma de una app grande tarda.
            guard !varias, let app = completas.first else { return }
            DispatchQueue.global(qos: .userInitiated).async {
                let f = Seguridad.ficha(app)
                DispatchQueue.main.async { if gen == self.generacion { self.ficha = f } }
            }
        }
    }

    func reanalizar() { Admin.volverAPreguntar(); analizarSeleccion() }

    /// Apps arrastradas, abiertas desde el Dock o desde el menú del Finder.
    func analizar(urls: [URL], accion nueva: Accion? = nil) {
        let apps_ = urls.filter { $0.pathExtension.lowercased() == "app" }
        guard !apps_.isEmpty else {
            mensaje = Mensaje(titulo: "No es una app", texto: "Arrastra un archivo .app para buscar sus restos.")
            return
        }
        if let nueva { accion = nueva }
        modo = .apps
        busqueda = ""
        var ids = Set<String>()
        var intocables: [String] = []
        for url in apps_ {
            if apps.contains(where: { $0.id == url.path }) { ids.insert(url.path); continue }
            guard let a = Apps.info(url) else { continue }
            if let m = Apps.motivoIntocable(a) { intocables.append(m); continue }
            apps.append(a)
            ids.insert(a.id)
        }
        apps.sort { $0.nombreVisible.localizedCaseInsensitiveCompare($1.nombreVisible) == .orderedAscending }
        if !intocables.isEmpty { mensaje = Mensaje(titulo: "No se puede tocar", texto: intocables.joined(separator: "\n")) }
        if ids.isEmpty && !intocables.isEmpty { return }
        if ids.isEmpty {
            mensaje = Mensaje(titulo: "No se puede leer la app", texto: "No encuentro su Info.plist ni su Bundle ID.")
        } else if ids == seleccionadas {
            analizarSeleccion()
        } else {
            seleccionadas = ids
        }
    }

    func analizar(url: URL, accion nueva: Accion? = nil) { analizar(urls: [url], accion: nueva) }

    /// sweeep://desinstalar?app=/Applications/X.app  (lo usa el menú del Finder)
    func abrirEnlace(_ url: URL) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let accion: Accion = c.host == "restablecer" ? .restablecer : .desinstalar
        let rutas = (c.queryItems ?? []).filter { $0.name == "app" }.compactMap(\.value).map { URL(fileURLWithPath: $0) }
        Log.write("enlace \(url.absoluteString)")
        analizar(urls: rutas, accion: accion)
    }

    /// Archivos soltados o abiertos con Sweeep: una copia de seguridad o apps.
    func abrir(_ urls: [URL]) {
        if let copia = urls.first(where: { $0.pathExtension.lowercased() == Copias.tipo }) { CopiasStore.shared.abrir(copia) }
        else if !urls.isEmpty { analizar(urls: urls) }
    }

    func recibirArrastre(_ providers: [NSItemProvider]) -> Bool {
        var alguno = false
        let grupo = DispatchGroup()
        var urls: [URL] = []
        let lock = NSLock()
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            alguno = true
            grupo.enter()
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                var url: URL?
                if let d = item as? Data { url = URL(dataRepresentation: d, relativeTo: nil) }
                else if let u = item as? URL { url = u }
                if let url { lock.lock(); urls.append(url); lock.unlock() }
                grupo.leave()
            }
        }
        grupo.notify(queue: .main) { self.abrir(urls) }
        return alguno
    }

    // MARK: - Huérfanos

    func buscarHuerfanos() {
        buscandoHuerfanos = true
        Admin.volverAPreguntar()
        huerfanos = []
        marcadosHuerfanos = []
        let instaladas = apps
        cola.async {
            let completas = instaladas.map { Apps.completar($0, conTamano: false) }
            let r = Huerfanos.buscar(instaladas: completas)
            Log.write("huérfanos: \(r.count) restos")
            DispatchQueue.main.async {
                self.huerfanos = r
                self.marcadosHuerfanos = Set(r.filter { $0.marcadoPorDefecto }.map(\.id))
                self.buscandoHuerfanos = false
                self.huerfanosBuscados = true
            }
        }
    }

    // MARK: - Limpieza

    func buscarLimpieza() {
        buscandoLimpieza = true
        limpieza = []
        marcadosLimpieza = []
        let instaladas = apps
        cola.async {
            let completas = instaladas.map { Apps.completar($0, conTamano: false) }
            let r = Limpieza.buscar(instaladas: completas)
            Log.write("limpieza: \(r.count) elementos")
            DispatchQueue.main.async {
                self.limpieza = r
                self.marcadosLimpieza = Set(r.filter { $0.marcadoPorDefecto }.map(\.id))
                self.buscandoLimpieza = false
                self.limpiezaBuscada = true
            }
        }
    }

    // MARK: - Atajos de teclado

    @Published var pedirFocoBusqueda = 0
    var focoPendiente = false

    /// ⌘F: va a la lista de apps y pone el cursor en el buscador.
    func enfocarBusqueda() {
        modo = .apps
        focoPendiente = true
        pedirFocoBusqueda += 1
    }

    /// ⌘R: vuelve a buscar en la pestaña actual.
    func volverABuscar() {
        guard !cargandoApps else { return }
        switch modo {
        case .apps: if seleccionadas.isEmpty { cargarApps() } else { reanalizar() }
        case .huerfanos: if !buscandoHuerfanos { buscarHuerfanos() }
        case .limpieza: if !buscandoLimpieza { buscarLimpieza() }
        case .arranque: if !buscandoArranque { buscarArranque() }
        case .extensiones: if !buscandoExtensiones { buscarExtensiones() }
        case .espacio:
            if EspacioStore.shared.vista == .duplicados { if !DuplicadosStore.shared.buscando { DuplicadosStore.shared.buscar() } }
            else if !EspacioStore.shared.analizando { EspacioStore.shared.analizar() }
        case .resumen: revisarTodo()
        case .actualizaciones: if !cargandoApps { NovedadesStore.shared.buscar(apps) }
        case .historial: break
        }
    }

    /// ⌘⌫: pide confirmación para borrar lo marcado. Si se está escribiendo, borra el texto como siempre.
    func atajoBorrar() {
        if let t = NSApp.keyWindow?.firstResponder as? NSTextView {
            t.deleteToBeginningOfLine(nil)
            return
        }
        guard !borrando, !confirmando else { return }
        switch modo {
        case .apps, .huerfanos, .limpieza, .extensiones, .espacio:
            if modo == .apps && (analizando || seleccionadas.isEmpty) { return }
            if !seleccionados(modo).isEmpty { pedirConfirmacion(modo) }
        default: break
        }
    }

    // MARK: - Extensiones

    func buscarExtensiones() {
        buscandoExtensiones = true
        marcadosExtensiones = []
        let instaladas = apps
        cola.async {
            let r = Extensiones.buscar(instaladas: instaladas.map { Apps.completar($0, conTamano: false) })
            Log.write("extensiones: \(r.count) elementos")
            DispatchQueue.main.async {
                self.extensiones = r
                self.buscandoExtensiones = false
                self.extensionesBuscadas = true
            }
        }
    }

    // MARK: - Arranque

    func buscarArranque() {
        buscandoArranque = true
        Admin.volverAPreguntar()
        let instaladas = apps
        cola.async {
            let completas = instaladas.map { Apps.completar($0, conTamano: false) }
            let r = Arranque.listar(apps: completas)
            let p = Perfiles.listar(recargar: true)
            let sinItems = Arranque.sinPermisoItems
            Log.write("arranque: \(r.count) elementos, \(p.count) perfiles")
            DispatchQueue.main.async {
                self.arranque = r
                self.perfiles = p
                self.arranqueSinItems = sinItems
                self.buscandoArranque = false
                self.arranqueBuscado = true
            }
        }
    }

    func cambiarArranque(_ e: ElementoArranque, activar: Bool) {
        cambiandoArranque.insert(e.id)
        cola.async {
            let fallo = Arranque.cambiar(e, activar: activar)
            DispatchQueue.main.async {
                self.cambiandoArranque.remove(e.id)
                if let fallo {
                    self.mensaje = Mensaje(titulo: "No se pudo \(activar ? "activar" : "desactivar")", texto: "\(e.etiqueta): \(fallo).")
                    if fallo == Arranque.mensajeAjustes, let u = URL(string: SegundoPlano.ajustes) { NSWorkspace.shared.open(u) }
                } else if let i = self.arranque.firstIndex(where: { $0.id == e.id }) {
                    self.arranque[i].activo = activar
                    self.arranque[i].desactivadoEnAjustes = false
                    if !activar { self.arranque[i].enMarcha = false }
                }
            }
        }
    }

    /// Agentes y servicios: el plist va a la Papelera (se detiene antes). Ítems de inicio: se quitan de la lista.
    func borrarArranque(_ e: ElementoArranque) {
        if e.tipo == .itemInicio {
            cambiandoArranque.insert(e.id)
            cola.async {
                let ok = !e.activo || ItemsInicio.borrar(e.etiqueta, ruta: e.rutaItem ?? e.url.path)
                DispatchQueue.main.async {
                    self.cambiandoArranque.remove(e.id)
                    guard ok else {
                        self.mensaje = Mensaje(titulo: "No se pudo quitar", texto: "macOS no dejó quitar «\(e.etiqueta)» (revisa el permiso de Automatización para Eventos del Sistema).")
                        return
                    }
                    Arranque.olvidar(e.url.path)
                    self.arranque.removeAll { $0.id == e.id }
                }
            }
            return
        }
        borrando = true
        let r = Arranque.resto(e)
        cola.async {
            let res = Borrador.borrar([r], apps: [])
            DispatchQueue.main.async {
                self.terminarBorrado(res, modo: .arranque, nombre: "Arranque: \(e.nombre)")
                if !res.movidos.isEmpty { self.arranque.removeAll { $0.id == e.id } }
            }
        }
    }

    // MARK: - Resumen

    @Published var fechaRevision: Date?
    var revisado: Bool { fechaRevision != nil }

    /// Lo que se ganaría con lo marcado en Limpieza o en Huérfanos.
    func liberable(_ m: Modo) -> Int64 { seleccionados(m).reduce(0) { $0 + $1.tamano } }

    /// Cómo se reparte el disco, con lo que ya se ha medido. Lo que no se conoce va a «Todo lo demás».
    func reparto(capacidad: Int64, libre: Int64) -> (apps: Int64, datos: Int64, liberable: Int64, resto: Int64) {
        let usado = max(capacidad - libre, 0)
        let limpias = seleccionados(.limpieza)
        // Las cachés de las apps ya cuentan como «Se puede liberar».
        let cachesYaContadas = limpias.filter { $0.categoria == .caches && $0.url.path.hasPrefix(Limpieza.home + "/Library/") }.reduce(Int64(0)) { $0 + $1.tamano }
        let l = min(limpias.reduce(0) { $0 + $1.tamano } + liberable(.huerfanos), usado)
        let a = min(apps.compactMap(\.tamano).reduce(0, +), usado - l)
        let d = min(max(apps.compactMap(\.tamanoDatos).reduce(0, +) - cachesYaContadas, 0), usado - l - a)
        return (a, d, l, usado - l - a - d)
    }

    /// Apps que no se abren desde hace el plazo elegido en Ajustes.
    var olvidadas: [AppInfo] {
        let limite = Calendar.current.date(byAdding: .month, value: -Ajustes.shared.mesesSinUso, to: Date()) ?? Date()
        return apps.filter { ($0.ultimoUso ?? .distantPast) < limite }
    }

    /// Lanza todas las búsquedas. No borra nada.
    func revisarTodo() {
        guard !cargandoApps, !borrando else { return }
        fechaRevision = Date()
        if !buscandoLimpieza { buscarLimpieza() }
        if !buscandoHuerfanos { buscarHuerfanos() }
        if !buscandoArranque { buscarArranque() }
        NovedadesStore.shared.buscar(apps)
    }

    // MARK: - Reparaciones

    @Published var reparando: Reparacion?
    @Published var repararPedido: Reparacion?      // esperando confirmación

    func reparar(_ r: Reparacion) {
        guard reparando == nil else { return }
        reparando = r
        cola.async {
            let (ok, texto) = r.hacer()
            Log.write("reparar \(r.rawValue): \(ok ? "bien" : "no")")
            DispatchQueue.main.async {
                self.reparando = nil
                self.salirSiToca()
                self.mensaje = Mensaje(titulo: ok ? "Hecho" : "No se ha hecho", texto: texto)
            }
        }
    }

    // MARK: - Borrado

    func seleccionados(_ m: Modo) -> [Resto] {
        let base: [Resto]
        switch m {
        case .huerfanos: base = huerfanos.filter { marcadosHuerfanos.contains($0.id) }
        case .espacio: base = EspacioStore.shared.vista == .duplicados ? DuplicadosStore.shared.restos : EspacioStore.shared.restos
        case .extensiones: base = extensiones.filter { marcadosExtensiones.contains($0.id) }
        case .limpieza: base = limpieza.filter { marcadosLimpieza.contains($0.id) }
        default: base = restosVisibles.filter { marcados.contains($0.id) }
        }
        return base.filter { !$0.soloInfo }.sinAnidados
    }

    func pedirConfirmacion(_ m: Modo) {
        modoConfirmacion = m
        enICloud = seleccionados(m).filter { r in
            r.categoria == .icloud || (r.esArchivo && !r.deRoot
                && (try? r.url.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true)
        }.count
        confirmando = true
    }

    /// Lo que se va a borrar al confirmar, para comprobar más tarde que sigue siendo lo mismo.
    struct Previsto: Equatable { let modo: Modo, accion: Accion, apps: Set<String>, restos: Set<String> }
    var previsto: Previsto {
        Previsto(modo: modoConfirmacion, accion: accion, apps: seleccionadas, restos: Set(seleccionados(modoConfirmacion).map(\.id)))
    }

    /// Con una sola app y si lo marcado incluye datos que se pueden guardar.
    var ofrecerCopia: Bool {
        guard confirmando, modoConfirmacion == .apps, let a = appActual else { return false }
        return !Copias.candidatos(seleccionados(.apps), bundleID: a.bundleID).dentro.isEmpty
    }

    /// Cuántos de los marcados están en iCloud (también Escritorio y Documentos si se sincronizan).
    private var enICloud = 0

    private var restableciendo: Bool { modoConfirmacion == .apps && accion == .restablecer }

    var tituloConfirmacion: String {
        let n = seleccionados(modoConfirmacion).count
        if restableciendo {
            return varias ? "¿Restablecer \(seleccionadas.count) apps?" : "¿Restablecer \(appActual?.nombreVisible ?? "la app")?"
        }
        if modoConfirmacion == .apps && varias { return "¿Desinstalar \(seleccionadas.count) apps?" }
        if seleccionados(modoConfirmacion).contains(where: { !$0.esArchivo }) { return n == 1 ? "¿Quitar 1 elemento?" : "¿Quitar \(n) elementos?" }
        return n == 1 ? "¿Mover 1 elemento a la Papelera?" : "¿Mover \(n) elementos a la Papelera?"
    }

    var textoConfirmacion: String {
        let sel = seleccionados(modoConfirmacion)
        let total = sel.reduce(Int64(0)) { $0 + $1.tamano }
        let archivos = sel.filter(\.esArchivo).count
        var t = archivos == 0 ? ""
            : archivos == 1 ? "Se moverá a la Papelera 1 elemento (\(Formato.tamano(total))). Podrás recuperarlo desde la Papelera o desde el Historial."
            : "Se moverán a la Papelera \(archivos) elementos (\(Formato.tamano(total))). Podrás recuperarlos desde la Papelera o desde el Historial."
        if restableciendo && archivos > 0 {
            t = "Se moverán a la Papelera \(archivos) elementos con sus datos y ajustes (\(Formato.tamano(total))). Las apps se quedan instaladas y se abrirán como recién instaladas."
        }
        let fijos = Self.sinVuelta(sel)
        if !fijos.isEmpty { t += (t.isEmpty ? "" : "\n\n") + "Esto no pasa por la Papelera y no se puede devolver: \(fijos)." }
        if modoConfirmacion == .apps {
            let abiertas = appsSeleccionadas.filter { !Borrador.abiertas($0).isEmpty }
            if !abiertas.isEmpty && (restableciendo || sel.contains(where: { $0.categoria == .app })) {
                t += "\n\nSe cerrarán antes: \(abiertas.map(\.nombreVisible).joined(separator: ", "))."
            }
        }
        if enICloud > 0 {
            t += "\n\n\(enICloud == 1 ? "1 elemento está" : "\(enICloud) elementos están") en iCloud: \(enICloud == 1 ? "desaparecerá" : "desaparecerán") de todos tus dispositivos."
        }
        if sel.contains(where: { $0.requiereAdmin || $0.recibo != nil || $0.deRoot }) {
            t += "\n\nAlgunos archivos son del sistema: macOS te pedirá la contraseña una sola vez."
        }
        return t
    }

    /// «2 contraseñas del llavero, los permisos de privacidad…»: lo marcado que no es un archivo.
    static func sinVuelta(_ l: [Resto]) -> String {
        var p: [String] = []
        let claves = l.filter { $0.llavero != nil }.count, inicio = l.filter { $0.itemInicio != nil }.count, recibos = l.filter { $0.recibo != nil }.count
        if claves > 0 { p.append(claves == 1 ? "1 contraseña del llavero" : "\(claves) contraseñas del llavero") }
        if l.contains(where: { !$0.tcc.isEmpty }) { p.append("los permisos de privacidad") }
        if recibos > 0 { p.append(recibos == 1 ? "1 recibo de instalación" : "\(recibos) recibos de instalación") }
        if inicio > 0 { p.append(inicio == 1 ? "1 ítem de inicio" : "\(inicio) ítems de inicio") }
        return p.joined(separator: ", ")
    }

    func borrarConfirmado() {
        if case .instalando = Actualizador.shared.estado {
            mensaje = Mensaje(titulo: "Sweeep se está actualizando", texto: "Se va a cerrar en un momento. Vuelve a intentarlo cuando se abra de nuevo.")
            return
        }
        let m = modoConfirmacion
        let sel = seleccionados(m)
        guard !sel.isEmpty else { return }
        let restablecer = restableciendo
        let appsAfectadas = m == .apps ? appsSeleccionadas : []
        let cerrar = (restablecer || sel.contains(where: { $0.categoria == .app })) ? appsAfectadas : []
        let base = appsAfectadas.count == 1 ? appsAfectadas[0].nombreVisible : "\(appsAfectadas.count) apps"
        let nombre = m == .apps ? (restablecer ? "\(base) (restablecida)" : base) : (m == .limpieza ? "Limpieza de cachés e instaladores" : m == .extensiones ? "Extensiones" : m == .espacio ? (EspacioStore.shared.vista == .duplicados ? "Archivos duplicados" : "Espacio") : "Restos huérfanos")
        let (bien, cambiados) = m == .espacio && EspacioStore.shared.vista == .duplicados ? DuplicadosStore.shared.separar(sel) : (sel, [])
        borrando = true
        cola.async {
            var r = Borrador.borrar(bien, apps: cerrar)
            r.fallos += cambiados.map { ($0, "ha cambiado desde la búsqueda, o ya no está la copia que se conserva") }
            DispatchQueue.main.async { self.terminarBorrado(r, modo: m, nombre: nombre) }
        }
    }

    private func terminarBorrado(_ r: Borrador.Resultado, modo m: Modo, nombre: String) {
        defer { borrando = false }
        let bytes = r.movidos.reduce(Int64(0)) { $0 + $1.tamano }
        if !r.movidos.isEmpty {
            historial.append(EntradaHistorial(fecha: Date(), app: nombre, elementos: r.movidos.map { $0.esArchivo ? $0.url.path : ($0.titulo ?? $0.id) },
                                              bytes: bytes, destinos: r.destinos, restaurado: false, inodos: r.inodos))
            guardarHistorial()
        }

        let archivos = r.movidos.filter(\.esArchivo).count
        var texto = archivos == 1
            ? "Se ha movido 1 elemento a la Papelera (\(Formato.tamano(bytes)))."
            : "Se han movido \(archivos) elementos a la Papelera (\(Formato.tamano(bytes)))."
        let fijos = Self.sinVuelta(r.movidos)
        if !fijos.isEmpty { texto = archivos == 0 ? "Se ha quitado: \(fijos)." : texto + "\nTambién se ha quitado: \(fijos)." }
        if r.nada { texto = r.cancelado ? "No se ha tocado nada: para mover la app hace falta la contraseña de administrador y la cancelaste." : "No se ha tocado nada: no se pudo obtener permiso de administrador para mover la app." }
        if r.dock { texto += "\nTambién se ha quitado del Dock." }
        if r.nada {
            // Ya está dicho todo.
        } else if !r.fallos.isEmpty && !r.cancelado {
            texto += "\n\nNo se pudieron mover \(r.fallos.count):"
            for (resto, e) in r.fallos.prefix(6) { texto += "\n• \(resto.titulo ?? resto.url.lastPathComponent): \(e)" }
            if r.fallos.count > 6 { texto += "\n…" }
        } else if r.cancelado {
            texto += "\n\n\(r.fallos.count == 1 ? "1 elemento no se ha tocado" : "\(r.fallos.count) elementos no se han tocado") porque cancelaste la contraseña."
        }
        mensaje = Mensaje(titulo: r.fallos.isEmpty ? "Hecho" : "Terminado con avisos", texto: texto)

        let movidos = Set(r.movidos.map(\.id))
        if m == .huerfanos {
            huerfanos.removeAll { movidos.contains($0.id) }
            marcadosHuerfanos.subtract(movidos)
        } else if m == .limpieza {
            limpieza.removeAll { movidos.contains($0.id) }
            marcadosLimpieza.subtract(movidos)
        } else if m == .extensiones {
            extensiones.removeAll { movidos.contains($0.id) }
            marcadosExtensiones.subtract(movidos)
        } else if m == .espacio {
            EspacioStore.shared.quitar(movidos)
            DuplicadosStore.shared.quitar(movidos)
        } else if m == .arranque {
            // La lista la actualiza borrarArranque.
        } else {
            let borradas = apps.filter { movidos.contains($0.id) || !FileManager.default.fileExists(atPath: $0.url.path) }.map(\.id)
            apps.removeAll { borradas.contains($0.id) }
            let quedan = seleccionadas.subtracting(borradas)
            if quedan == seleccionadas { analizarSeleccion() } else { seleccionadas = quedan }
        }
    }

    // MARK: - Historial

    func sePuedeRestaurar(_ e: EntradaHistorial) -> Bool {
        guard e.restaurado != true, let d = e.destinos, !d.isEmpty else { return false }
        // Tras restaurar una copia, volver atrás aparta lo actual: solo si está todo lo de antes.
        if e.puestos != nil { return d.allSatisfy { Borrador.sigue($0.value, inodo: e.inodos?[$0.key]) } }
        return d.contains { Borrador.sigue($0.value, inodo: e.inodos?[$0.key]) }
    }

    func anotar(_ e: EntradaHistorial) {
        historial.append(e)
        guardarHistorial()
    }

    private func vueltaAtras(_ e: EntradaHistorial) -> String { e.app.hasSuffix(", vuelta atrás") ? e.app : e.app + ", vuelta atrás" }

    /// Para volver atrás tras restaurar una copia hay que apartar antes lo que se colocó. Queda en el Historial como otra entrada.
    private func apartarPuestos(_ e: EntradaHistorial, _ puestos: [String], _ suyas: [AppInfo]) throws -> EntradaHistorial? {
        for a in suyas {
            guard Borrador.cerrar(Apps.completar(a, conTamano: false)) else { throw Copias.Fallo("\(a.nombreVisible) sigue abierta. Ciérrala y vuelve a intentarlo. No se ha tocado nada.") }
        }
        let l = puestos.filter(Copias.existe).map { p -> Resto in
            let u = URL(fileURLWithPath: p)
            return Resto(url: u, categoria: .soporte, confianza: .seguro, motivo: "", tamano: Buscador.tamano(u))
        }
        let r = try Copias.apartar(l)
        guard !r.movidos.isEmpty else { return nil }
        return EntradaHistorial(fecha: Date(), app: vueltaAtras(e), elementos: r.movidos.map(\.id), bytes: l.reduce(0) { $0 + $1.tamano },
                                destinos: r.destinos, restaurado: false, inodos: r.inodos, puestos: puestos, bundleID: e.bundleID)
    }

    func restaurar(_ e: EntradaHistorial) {
        guard let d = e.destinos else { return }
        borrando = true
        let suyas = apps.filter { $0.bundleID.lowercased() == e.bundleID?.lowercased() }
        cola.async {
            if let puestos = e.puestos {
                do {
                    if let nueva = try self.apartarPuestos(e, puestos, suyas) { DispatchQueue.main.async { self.anotar(nueva) } }
                } catch {
                    DispatchQueue.main.async {
                        self.borrando = false
                        if let q = (error as? Copias.Fallo)?.movidos {
                            self.anotar(EntradaHistorial(fecha: Date(), app: self.vueltaAtras(e), elementos: q.movidos.map(\.id), bytes: q.movidos.reduce(0) { $0 + $1.tamano },
                                                         destinos: q.destinos, restaurado: false, inodos: q.inodos))
                        }
                        self.mensaje = Mensaje(titulo: "No se ha devuelto", texto: error.localizedDescription)
                    }
                    return
                }
            }
            let r = Borrador.restaurar(d, inodos: e.inodos ?? [:])
            if e.puestos != nil { Copias.olvidarPreferencias() }
            DispatchQueue.main.async {
                self.borrando = false
                if let i = self.historial.firstIndex(where: { $0.id == e.id }), r.devueltos > 0 {
                    // Si algo no se pudo devolver, la entrada sigue disponible para volver a intentarlo.
                    if r.pendientes.isEmpty { self.historial[i].restaurado = true }
                    else { self.historial[i].destinos = r.pendientes }
                    self.guardarHistorial()
                }
                var t = r.devueltos == 1 ? "Se ha devuelto 1 elemento a su sitio." : "Se han devuelto \(r.devueltos) elementos a su sitio."
                if r.noEstaban > 0 { t += "\n\(r.noEstaban) ya no estaban en la Papelera." }
                if r.ocupados > 0 { t += "\n\(r.ocupados) no se han tocado porque ya hay algo con ese nombre en su sitio." }
                if r.fallos > 0 { t += "\n\(r.fallos) no se pudieron devolver." }
                if !r.pendientes.isEmpty { t += "\nSiguen en la Papelera: puedes volver a intentarlo desde el Historial." }
                t += "\n\nLos permisos de privacidad, los recibos de instalación y los iconos del Dock no se pueden devolver."
                self.mensaje = Mensaje(titulo: "Devuelto a su sitio", texto: t)
                self.cargarApps()
            }
        }
    }

    // MARK: - Permisos

    func comprobarAcceso() {
        let p = FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Application Support/com.apple.TCC/TCC.db"
        let fd = open(p, O_RDONLY)
        if fd >= 0 { close(fd); accesoTotal = true; return }
        accesoTotal = !(errno == EPERM || errno == EACCES)
    }

    func abrirAjustesAcceso() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(u)
        }
    }

    // MARK: - Guardar historial

    private var urlHistorial: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Sweeep/historial.json")
    }

    private func cargarHistorial() {
        guard FileManager.default.fileExists(atPath: urlHistorial.path) else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        do { historial = try dec.decode([EntradaHistorial].self, from: Data(contentsOf: urlHistorial)) }
        catch {
            // Se aparta en vez de sobrescribirlo con el siguiente borrado.
            let aparte = urlHistorial.deletingLastPathComponent().appendingPathComponent("historial-ilegible-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: urlHistorial, to: aparte)
            Log.write("historial ilegible, apartado en \(aparte.lastPathComponent): \(error)")
        }
    }

    private func guardarHistorial() {
        try? FileManager.default.createDirectory(at: urlHistorial.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = .prettyPrinted
        do { try enc.encode(historial).write(to: urlHistorial, options: .atomic) } catch { Log.write("historial: no se pudo guardar (\(error.localizedDescription))") }
    }

    func borrarHistorial() {
        historial = []
        guardarHistorial()
    }
}
