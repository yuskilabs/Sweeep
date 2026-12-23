import Foundation
import Security

/// Ficha de seguridad de una app: quién la firma, si Apple la ha verificado y qué permisos tiene.
struct FichaSeguridad {
    enum Verificacion {
        case appStore, notarizada, apple, sinVerificar, danada, desconocida

        var titulo: String {
            switch self {
            case .appStore: return "De la App Store, revisada por Apple"
            case .notarizada: return "Verificada por Apple (notarizada)"
            case .apple: return "De Apple"
            case .sinVerificar: return "No verificada por Apple"
            case .danada: return "La firma no es válida"
            case .desconocida: return "No se ha podido comprobar"
            }
        }
        var ayuda: String {
            switch self {
            case .appStore, .notarizada: return "Apple la ha analizado y no encontró software malicioso conocido"
            case .apple: return "Firmada por Apple"
            case .sinVerificar: return "No significa que sea peligrosa: muchas apps propias o gratuitas no pasan por Apple. Comprueba que la bajaste de un sitio de confianza"
            case .danada: return "La app ha cambiado desde que se firmó. Si no la has modificado tú, vuelve a descargarla de su web"
            case .desconocida: return "macOS no ha dado una respuesta clara"
            }
        }
        var icono: String {
            switch self {
            case .appStore, .notarizada, .apple: return "checkmark.shield.fill"
            case .sinVerificar, .danada: return "exclamationmark.shield.fill"
            case .desconocida: return "shield"
            }
        }
    }

    struct Permiso: Identifiable {
        let servicio: String
        let nombre: String
        let concedido: Bool
        let panel: String?
        var id: String { servicio }
    }

    var verificacion: Verificacion
    var firmante: String
    var aislada: Bool
    var permisos: [Permiso]?     // nil: no se ha podido leer (falta el Acceso total al disco)
}

enum Seguridad {
    /// Panel de Privacidad donde se cambia cada permiso.
    static let paneles: [String: String] = [
        "Camera": "Privacy_Camera", "Microphone": "Privacy_Microphone", "ScreenCapture": "Privacy_ScreenCapture",
        "Accessibility": "Privacy_Accessibility", "PostEvent": "Privacy_Accessibility",
        "SystemPolicyAllFiles": "Privacy_AllFiles", "ListenEvent": "Privacy_ListenEvent",
        "AppleEvents": "Privacy_Automation", "SystemPolicyAppBundles": "Privacy_AppBundles",
        "SystemPolicyDocumentsFolder": "Privacy_FilesAndFolders", "SystemPolicyDownloadsFolder": "Privacy_FilesAndFolders",
        "SystemPolicyDesktopFolder": "Privacy_FilesAndFolders", "SystemPolicyNetworkVolumes": "Privacy_FilesAndFolders",
        "SystemPolicyRemovableVolumes": "Privacy_FilesAndFolders", "Photos": "Privacy_Photos",
        "AddressBook": "Privacy_Contacts", "Calendar": "Privacy_Calendars", "Reminders": "Privacy_Reminders",
        "BluetoothAlways": "Privacy_Bluetooth", "MediaLibrary": "Privacy_Media",
        "SpeechRecognition": "Privacy_SpeechRecognition", "DeveloperTool": "Privacy_DevTools",
    ]

    /// Se llama fuera del hilo principal. Puede tardar unos segundos en apps grandes.
    static func ficha(_ a: AppInfo) -> FichaSeguridad {
        let f = firma(a.url)
        return FichaSeguridad(verificacion: verificar(a.url), firmante: f.firmante, aislada: f.aislada, permisos: permisos(a))
    }

    /// `spctl` escribe el resultado en la salida de errores, por eso pasa por sh.
    static func verificar(_ u: URL) -> FichaSeguridad.Verificacion {
        // Apps de iPhone y iPad: solo llegan por la App Store.
        if FileManager.default.fileExists(atPath: u.appendingPathComponent("Wrapper").path) { return .appStore }
        let (_, out) = Buscador.ejecutar("/bin/sh", ["-c", "exec /usr/sbin/spctl -a -vv -t exec \"$1\" 2>&1", "sh", u.path])
        Log.write("spctl \(u.lastPathComponent): \(out.replacingOccurrences(of: "\n", with: " | "))")
        let l = out.lowercased()
        // Primero los fallos: una firma rota puede venir con el origen de una app verificada.
        if l.contains("sealed resource") || l.contains("invalid signature") || l.contains("code has been modified")
            || l.contains("code or signature have been modified") || l.contains("invalid resource") { return .danada }
        if let origen = l.split(separator: "\n").first(where: { $0.hasPrefix("source=") })?.dropFirst(7) {
            if origen.hasPrefix("unnotarized") { return .sinVerificar }
            if origen.contains("app store") { return .appStore }
            if origen.contains("notarized") { return .notarizada }
            if origen.hasPrefix("apple") { return .apple }
        }
        if l.contains("rejected") || l.contains("not signed") || l.contains("developer id") { return .sinVerificar }
        return .desconocida
    }

    static func firma(_ u: URL) -> (firmante: String, aislada: Bool) {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(u as CFURL, SecCSFlags(), &code) == errSecSuccess, let code else { return ("Sin firma", false) }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: UInt32(kSecCSSigningInformation)), &info) == errSecSuccess,
              let d = info as? [String: Any] else { return ("Sin firma", false) }
        let ent = d[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        let aislada = (ent?["com.apple.security.app-sandbox"] as? Bool) ?? false
        guard d[kSecCodeInfoIdentifier as String] != nil else { return ("Sin firma", false) }
        guard let cert = (d[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first,
              var nombre = SecCertificateCopySubjectSummary(cert) as String? else {
            return ("Firmada sin identificar al desarrollador", aislada)
        }
        if nombre == "Apple Mac OS Application Signing" || nombre.hasPrefix("Apple iPhone OS") { return ("Firmada por la App Store", aislada) }
        for p in ["Developer ID Application: ", "Apple Development: ", "Apple Distribution: "] where nombre.hasPrefix(p) {
            nombre = String(nombre.dropFirst(p.count))
        }
        return ("Firmada por \(nombre)", aislada)
    }

    /// Permisos que la app ha pedido, con la respuesta. La ubicación no está aquí: macOS la guarda aparte.
    static func permisos(_ a: AppInfo) -> [FichaSeguridad.Permiso]? {
        let ids = ([a.bundleID] + a.idsInternos)
            .filter { !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || ".-_".contains($0) } }
        guard !ids.isEmpty else { return nil }
        let lista = ids.map { "'\($0.lowercased())'" }.joined(separator: ",")
        let sql = "select service, max(auth_value in (2,3)) from access where lower(client) in (\(lista)) group by service;"
        var res: [String: Bool] = [:]
        var leida = false
        for db in [Buscador.home + "/Library/Application Support/com.apple.TCC/TCC.db", "/Library/Application Support/com.apple.TCC/TCC.db"] {
            let (c, out) = Buscador.ejecutar("/usr/bin/sqlite3", ["-readonly", "-separator", "\t", db, sql])
            guard c == 0 else { continue }
            leida = true
            for linea in out.split(separator: "\n") {
                let p = linea.split(separator: "\t").map(String.init)
                guard p.count == 2 else { continue }
                let s = p[0].hasPrefix("kTCCService") ? String(p[0].dropFirst("kTCCService".count)) : p[0]
                res[s] = (res[s] ?? false) || p[1] == "1"
            }
        }
        guard leida else { return nil }
        return res.map { s, si in
            FichaSeguridad.Permiso(servicio: s, nombre: Buscador.nombresTCC[s] ?? s, concedido: si,
                                   panel: paneles[s].map { "x-apple.systempreferences:com.apple.preference.security?" + $0 })
        }
        .sorted {
            $0.concedido != $1.concedido ? $0.concedido
                : $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending
        }
    }
}
