import Foundation

// MARK: - Nivel de confianza de un resto

enum Confianza: Int, Comparable {
    case dudoso = 0, probable = 1, seguro = 2

    static func < (a: Confianza, b: Confianza) -> Bool { a.rawValue < b.rawValue }

    var etiqueta: String {
        switch self {
        case .seguro: return "Seguro"
        case .probable: return "Probable"
        case .dudoso: return "Dudoso"
        }
    }
}

// MARK: - Tipo de resto (para agrupar en la lista)

enum Categoria: Int, CaseIterable, Comparable {
    case app, arranque, sistema, comandos, contenedores, soporte, preferencias, permisos, icloud, caches, estado, web, navegadores, ocultos, llavero, registros, extensiones, paquete, homebrew, instaladores, copias, otros

    /// Lo que se borra al restablecer (datos y ajustes, no la app ni lo que instaló).
    var esDato: Bool {
        switch self {
        case .contenedores, .soporte, .preferencias, .permisos, .icloud, .caches, .estado, .web, .ocultos, .registros: return true
        default: return false
        }
    }

    static func < (a: Categoria, b: Categoria) -> Bool { a.rawValue < b.rawValue }

    var titulo: String {
        switch self {
        case .app: return "Aplicación"
        case .arranque: return "Agentes y servicios de arranque"
        case .sistema: return "Extensiones del sistema y de red"
        case .comandos: return "Comandos de terminal"
        case .permisos: return "Permisos de privacidad"
        case .icloud: return "Datos en iCloud"
        case .contenedores: return "Contenedores"
        case .soporte: return "Datos de la app"
        case .preferencias: return "Preferencias"
        case .caches: return "Cachés y temporales"
        case .estado: return "Estado guardado"
        case .web: return "Datos web y cookies"
        case .registros: return "Registros e informes de fallos"
        case .extensiones: return "Extensiones y complementos"
        case .paquete: return "Instalado por un paquete (.pkg)"
        case .homebrew: return "Homebrew"
        case .navegadores: return "Conexiones con extensiones de navegador"
        case .ocultos: return "Archivos ocultos en tu carpeta"
        case .llavero: return "Llavero (contraseñas y sesiones)"
        case .copias: return "Copias del iPhone y el iPad"
        case .instaladores: return "Instaladores"
        case .otros: return "Otros"
        }
    }

    var icono: String {
        switch self {
        case .app: return "app"
        case .arranque: return "power"
        case .sistema: return "cpu"
        case .comandos: return "terminal"
        case .permisos: return "hand.raised"
        case .icloud: return "icloud"
        case .contenedores: return "shippingbox"
        case .soporte: return "folder"
        case .preferencias: return "slider.horizontal.3"
        case .caches: return "clock.arrow.circlepath"
        case .estado: return "macwindow"
        case .web: return "globe"
        case .registros: return "doc.text"
        case .extensiones: return "puzzlepiece.extension"
        case .paquete: return "shippingbox.circle"
        case .homebrew: return "mug"
        case .navegadores: return "puzzlepiece"
        case .ocultos: return "eye.slash"
        case .llavero: return "key"
        case .copias: return "iphone"
        case .instaladores: return "arrow.down.circle"
        case .otros: return "questionmark.folder"
        }
    }
}

/// Un agente o servicio de launchd que hay que detener antes de borrar su plist.
struct ServicioArranque: Hashable {
    let sistema: Bool   // true: LaunchDaemon (dominio system); false: LaunchAgent (dominio del usuario)
}

// MARK: - Un resto encontrado

struct Resto: Identifiable, Hashable {
    let url: URL
    var id: String { clave ?? url.path }
    var categoria: Categoria
    var confianza: Confianza
    var motivo: String
    var compartido = false
    var tamano: Int64 = 0
    var requiereAdmin = false
    var servicio: ServicioArranque?
    var recibo: String?          // identificador de paquete: se borra con pkgutil --forget
    var dueno: String?           // en los huérfanos: identificador al que pertenece
    var titulo: String?          // nombre que se muestra si no es un archivo
    var detalle: String?         // segunda línea si no es un archivo
    var tcc: [String] = []       // Bundle IDs cuyos permisos de privacidad se restablecen con tccutil
    var aviso: String?           // si hay aviso, no se marca por defecto
    var soloInfo = false         // se enseña pero no se borra (extensiones del sistema, VPN)
    var ajustesURL: String?      // panel de Ajustes relacionado
    var itemInicio: String?      // nombre de un ítem de inicio («Abrir al iniciar sesión»)
    var rutaItem = ""            // su ruta, tal como la da macOS: puede haber dos con el mismo nombre
    var deRoot = false           // en /private/var/root: solo se ve y se borra con contraseña
    var icono: String?           // ruta de una app cuyo icono se muestra en la fila (Limpieza)
    var etiqueta: String?        // texto de la insignia en lugar del nivel de confianza
    var abierta = false          // Limpieza: la app está abierta (se limpia igual, sin cerrarla)
    var sinMarcar = false        // se enseña sin marcar, sin aviso (llavero, copias del iPhone)
    var enFinder = false         // es informativo pero existe en el disco: la lupa funciona
    var clave: String?           // identificador propio cuando hay varios avisos sobre el mismo archivo
    var llavero: [String]?       // [servicio, cuenta] de una contraseña genérica del llavero

    var marcadoPorDefecto: Bool { !compartido && aviso == nil && !soloInfo && !sinMarcar }
    var esArchivo: Bool { recibo == nil && tcc.isEmpty && !soloInfo && itemInicio == nil && llavero == nil }

    /// Las carpetas de `rutas` que contienen a esta, sin contarse a sí misma.
    func dentroDe(_ rutas: Set<String>) -> Bool {
        var p = id
        while let i = p.lastIndex(of: "/"), i > p.startIndex {
            p = String(p[..<i])
            if rutas.contains(p) { return true }
        }
        return false
    }

    /// Si dentro hay algo que el usuario ha excluido, no se puede mover: se enseña solo como aviso.
    mutating func proteger(excluidos: [String]) {
        guard esArchivo || deRoot, let e = excluidos.first(where: { $0.hasPrefix(id + "/") }) else { return }
        soloInfo = true
        enFinder = !deRoot
        ajustesURL = nil
        aviso = "No se toca: dentro está «\((e as NSString).lastPathComponent)», que tienes en Exclusiones"
    }
}

extension Array where Element == Resto {
    /// Quita lo que ya va dentro de otra carpeta de la lista, para no contarlo ni moverlo dos veces.
    var sinAnidados: [Resto] {
        let rutas = Set(filter { $0.esArchivo || $0.deRoot }.map(\.id))
        return filter { !$0.dentroDe(rutas) }
    }
}

// MARK: - Una app instalada

struct AppInfo: Identifiable, Hashable {
    let url: URL
    var id: String { url.path }
    let nombre: String           // nombre del archivo sin .app
    let nombreVisible: String
    let bundleID: String
    let version: String
    let ejecutable: String
    let nombreBundle: String
    var teamID: String?
    var grupos: [String] = []
    var idsInternos: [String] = []
    var etiquetasArranque: [String] = []
    var completa = false
    var tamano: Int64?
    var ultimoUso: Date?
    var arquitectura: Arquitectura = .desconocida
    var tamanoDatos: Int64?      // datos, contenedores y cachés en la Librería (aproximado)
    var tamanoTotal: Int64? { tamano.map { $0 + (tamanoDatos ?? 0) } }
}

/// Para qué procesador está compilado el ejecutable principal.
enum Arquitectura {
    case apple, intel, desconocida
}

// MARK: - Historial

struct EntradaHistorial: Codable, Identifiable {
    var id = UUID()
    let fecha: Date
    let app: String
    let elementos: [String]
    let bytes: Int64
    var destinos: [String: String]?   // ruta original → ruta en la Papelera
    var restaurado: Bool?
    var inodos: [String: UInt64]?     // ruta original → número del archivo, para no confundirlo con otro del mismo nombre
    var puestos: [String]?            // al restaurar una copia: lo que se colocó en su lugar, y hay que apartar para volver atrás
    var bundleID: String?             // de esa app, para cerrarla antes
}

// MARK: - Formatos

enum Formato {
    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    static func tamano(_ b: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
    }

    static func ruta(_ u: URL) -> String {
        let p = u.path
        if p == home { return "~" }
        if p.hasPrefix(home + "/") { return "~" + p.dropFirst(home.count) }
        return p
    }

    static let relativa: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.unitsStyle = .full
        return f
    }()

    static func uso(_ d: Date?) -> String {
        guard let d else { return "Sin datos de uso" }
        return "Usada " + relativa.localizedString(for: d, relativeTo: Date())
    }

    static let fecha: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d MMM yyyy, HH:mm"
        return f
    }()
}
