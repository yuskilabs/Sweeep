import Foundation
import AppKit

/// Una app instalada de la que hay una versión más nueva.
struct AppConNovedad: Identifiable {
    enum Fuente { case appStore, propia, homebrew }
    let app: AppInfo
    let nueva: String
    let fuente: Fuente
    let destino: URL?       // ficha de la App Store o web del autor
    var id: String { app.id }

    var origen: String {
        switch fuente {
        case .appStore: return "App Store"
        case .propia: return "Según su autor"
        case .homebrew: return "Según Homebrew"
        }
    }
    /// Además de abrir la app, a dónde ir: su ficha de la App Store o la web de su autor.
    var enlace: (titulo: String, ayuda: String, url: URL)? {
        guard let destino else { return nil }
        return fuente == .appStore ? ("Abrir App Store", "Se actualiza desde su ficha de la App Store", destino)
            : ("Ir a su web", "Descarga la versión nueva desde la web del autor", destino)
    }
    /// Las de la App Store no se actualizan desde la propia app.
    var ayudaAbrir: String? {
        switch fuente {
        case .appStore: return nil
        case .propia: return "Suele avisar al abrirse; si no, busca «Buscar actualizaciones» en su menú"
        case .homebrew: return "Puede que se actualice sola al abrirla; si no avisa, descárgala de su web"
        }
    }
}

/// Compara versiones escritas de cualquier forma: «1.10.2», «2.0b3», «5.4 (1234)».
enum Versiones {
    /// Trozos de números y de letras. «2.0b3» → 2, 0, "b", 3
    private static func trozos(_ v: String) -> [String] {
        var res: [String] = [], actual = ""
        for c in v.lowercased() {
            let sirve = c.isASCII && (c.isNumber || c.isLetter)
            if !sirve || (actual.last.map { $0.isNumber != c.isNumber } ?? false) {
                if !actual.isEmpty { res.append(actual) }
                actual = ""
            }
            if sirve { actual.append(c) }
        }
        if !actual.isEmpty { res.append(actual) }
        return res.first == "v" ? Array(res.dropFirst()) : res
    }

    static func comparar(_ a: String, _ b: String) -> ComparisonResult {
        let x = trozos(a), y = trozos(b)
        for i in 0..<max(x.count, y.count) {
            let m = i < x.count ? x[i] : "", n = i < y.count ? y[i] : ""
            if m == n { continue }
            let mn = m.isEmpty ? 0 : Int(m), nn = n.isEmpty ? 0 : Int(n)
            switch (mn, nn) {
            case let (p?, q?):
                if p != q { return p < q ? .orderedAscending : .orderedDescending }
            // Letras frente a número o a nada: es una beta, anterior a la versión final.
            case (nil, _?): return .orderedAscending
            case (_?, nil): return .orderedDescending
            case (nil, nil): return m < n ? .orderedAscending : .orderedDescending
            }
        }
        return .orderedSame
    }

    static func esMayor(_ a: String, que b: String) -> Bool { comparar(a, b) == .orderedDescending }
    static var sistema: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }
}

/// Lee el «appcast» de Sparkle, el sistema de actualización que usan muchas apps de Mac.
final class LectorAppcast: NSObject, XMLParserDelegate {
    struct Version { var numero = "", visible = "", canal = "", minimo = "", sistema = "" }
    private var lista: [Version] = []
    private var actual: Version?
    private var texto = ""

    /// La versión estable más nueva que funciona en este macOS.
    static func ultima(_ d: Data, macOS: String = Versiones.sistema) -> Version? {
        let l = LectorAppcast()
        let p = XMLParser(data: d)
        p.delegate = l
        guard p.parse() || !l.lista.isEmpty else { return nil }
        return l.lista
            .filter { !$0.numero.isEmpty && $0.canal.isEmpty && ($0.sistema.isEmpty || $0.sistema == "macos") }
            .filter { $0.minimo.isEmpty || !Versiones.esMayor($0.minimo, que: macOS) }
            .max { Versiones.comparar($0.numero, $1.numero) == .orderedAscending }
    }

    func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
        texto = ""
        if e == "item" { actual = Version() }
        if e == "enclosure", actual != nil {
            if let v = a["sparkle:version"] { actual!.numero = v }
            if let v = a["sparkle:shortVersionString"] { actual!.visible = v }
            if let v = a["sparkle:os"] { actual!.sistema = v.lowercased() }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters s: String) { texto += s }

    func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        texto = ""
        guard actual != nil else { return }
        switch e {
        case "sparkle:version": actual!.numero = t
        case "sparkle:shortVersionString": actual!.visible = t
        case "sparkle:channel": actual!.canal = t
        case "sparkle:minimumSystemVersion": actual!.minimo = t
        case "item": lista.append(actual!); actual = nil
        default: break
        }
    }
}

/// Busca versiones nuevas de las apps instaladas. Solo avisa: no descarga ni instala nada.
enum Novedades {
    struct Resultado {
        var nuevas: [AppConNovedad] = []
        var alDia = 0
        var sinFuente: [AppInfo] = []       // no se sabe dónde mirar
        var sinRespuesta: [AppInfo] = []    // se sabe, pero no contestó
    }

    enum Consulta { case nueva(AppConNovedad), alDia, sinFuente, sinRespuesta }

    static func buscar(_ apps: [AppInfo], avance: @escaping (Int) -> Void) -> Resultado {
        var res = Resultado()
        let candado = NSLock()
        var hechas = 0
        let cola = OperationQueue()
        cola.maxConcurrentOperationCount = 8
        for a in apps {
            cola.addOperation {
                let c = consultar(a)
                candado.lock()
                switch c {
                case .nueva(let n): res.nuevas.append(n)
                case .alDia: res.alDia += 1
                case .sinFuente: res.sinFuente.append(a)
                case .sinRespuesta: res.sinRespuesta.append(a)
                }
                hechas += 1
                let n = hechas
                candado.unlock()
                avance(n)
            }
        }
        cola.waitUntilAllOperationsAreFinished()
        let orden: (AppInfo, AppInfo) -> Bool = { $0.nombreVisible.localizedCaseInsensitiveCompare($1.nombreVisible) == .orderedAscending }
        res.nuevas.sort { orden($0.app, $1.app) }
        res.sinFuente.sort(by: orden)
        res.sinRespuesta.sort(by: orden)
        return res
    }

    static func consultar(_ a: AppInfo) -> Consulta {
        guard let d = Apps.plist(a.url) else { return .sinFuente }
        let visible = (d["CFBundleShortVersionString"] as? String) ?? "", interna = (d["CFBundleVersion"] as? String) ?? ""
        let fm = FileManager.default
        let deTienda = fm.fileExists(atPath: a.url.appendingPathComponent("Contents/_MASReceipt/receipt").path)
            || fm.fileExists(atPath: a.url.appendingPathComponent("Wrapper").path)
        if deTienda { return tienda(a, visible) }

        var fallo = false
        if let f = d["SUFeedURL"] as? String, var u = URLComponents(string: f.trimmingCharacters(in: .whitespaces)), u.host != nil {
            u.scheme = "https"
            if let url = u.url, let datos = descargar(url), let v = LectorAppcast.ultima(datos) {
                guard Versiones.esMayor(v.numero, que: interna.isEmpty ? visible : interna) else { return .alDia }
                return .nueva(AppConNovedad(app: a, nueva: v.visible.isEmpty ? v.numero : v.visible, fuente: .propia, destino: nil))
            }
            fallo = true
        }
        if let f = Homebrew.ficha(a), let v = f.version {
            guard hayNueva(v, visible: visible, interna: interna) else { return .alDia }
            return .nueva(AppConNovedad(app: a, nueva: v, fuente: .homebrew, destino: f.web))
        }
        return fallo ? .sinRespuesta : .sinFuente
    }

    /// Homebrew escribe la versión visible y a veces la interna. Si la instalada coincide con cualquiera, está al día.
    static func hayNueva(_ v: String, visible: String, interna: String) -> Bool {
        guard v.first?.isNumber == true, visible.first?.isNumber == true, v != interna else { return false }
        return Versiones.esMayor(v, que: visible)
    }

    private static func tienda(_ a: AppInfo, _ visible: String) -> Consulta {
        var c = URLComponents(string: "https://itunes.apple.com/lookup")!
        c.queryItems = [URLQueryItem(name: "bundleId", value: a.bundleID),
                        URLQueryItem(name: "country", value: Locale.current.region?.identifier.lowercased() ?? "es")]
        guard let d = descargar(c.url!), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let lista = j["results"] as? [[String: Any]] else { return .sinRespuesta }
        // Una app puede estar para iPhone y para Mac con el mismo identificador.
        guard let f = lista.first(where: { $0["kind"] as? String == "mac-software" }) ?? lista.first,
              let v = f["version"] as? String else { return .sinFuente }
        if f["kind"] as? String == "mac-software", let m = f["minimumOsVersion"] as? String, Versiones.esMayor(m, que: Versiones.sistema) { return .alDia }
        guard Versiones.esMayor(v, que: visible) else { return .alDia }
        let id = (f["trackId"] as? NSNumber)?.stringValue ?? ""
        return .nueva(AppConNovedad(app: a, nueva: v, fuente: .appStore, destino: URL(string: "macappstore://apps.apple.com/app/id\(id)")))
    }

    private static func descargar(_ u: URL) -> Data? {
        var req = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData)
        req.timeoutInterval = 15
        let sem = DispatchSemaphore(value: 0)
        var datos: Data?
        URLSession.shared.dataTask(with: req) { d, r, _ in
            if (r as? HTTPURLResponse)?.statusCode == 200 { datos = d }
            sem.signal()
        }.resume()
        sem.wait()
        return datos
    }
}
