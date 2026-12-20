import Foundation
import AppKit

/// Mueve los restos a la Papelera. Lo que es del sistema se mueve con una sola petición de contraseña.
enum Borrador {
    struct Resultado {
        var movidos: [Resto] = []
        var fallos: [(Resto, String)] = []
        var cancelado = false
    }

    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser

    /// Se llama fuera del hilo principal.
    static func borrar(_ restos: [Resto], app: AppInfo?) -> Resultado {
        var res = Resultado()
        if let app { cerrar(app) }

        // Detener los agentes de usuario antes de borrar sus plists.
        let uid = getuid()
        for r in restos where r.servicio != nil && r.servicio!.sistema == false {
            Buscador.ejecutar("/bin/launchctl", ["bootout", "gui/\(uid)", r.url.path])
        }

        var admin: [Resto] = []
        for r in restos {
            if !r.tcc.isEmpty {
                // Permisos de privacidad: los del usuario con tccutil; los del sistema, además, como administrador.
                var ok = true
                for id in r.tcc where Buscador.ejecutar("/usr/bin/tccutil", ["reset", "All", id]).0 != 0 { ok = false }
                Log.write("tccutil reset All \(r.tcc.joined(separator: " ")): \(ok ? "ok" : "con errores")")
                if r.requiereAdmin { admin.append(r) }
                else if ok { res.movidos.append(r) }
                else { res.fallos.append((r, "tccutil no pudo restablecer los permisos")) }
                continue
            }
            if r.recibo != nil || r.requiereAdmin { admin.append(r); continue }
            do {
                try fm.trashItem(at: r.url, resultingItemURL: nil)
                res.movidos.append(r)
                Log.write("papelera: \(r.id)")
            } catch {
                if !fm.fileExists(atPath: r.url.path) && (try? r.url.checkResourceIsReachable()) != true {
                    res.movidos.append(r)          // ya no estaba
                } else {
                    Log.write("papelera: sin permiso para \(r.id) (\(error.localizedDescription)); se intenta como administrador")
                    admin.append(r)
                }
            }
        }
        if !admin.isEmpty { comoAdministrador(admin, &res) }
        // Que macOS olvide las preferencias que tenía en memoria (si no, la app podría volver a escribirlas).
        if res.movidos.contains(where: { $0.categoria == .preferencias }) {
            Buscador.ejecutar("/usr/bin/killall", ["-u", NSUserName(), "cfprefsd"])
        }
        return res
    }

    /// Cierra la app (y sus componentes) si están abiertos.
    static func cerrar(_ app: AppInfo) {
        let ids = [app.bundleID] + app.idsInternos
        var abiertas: [NSRunningApplication] = []
        for id in ids { abiertas += NSRunningApplication.runningApplications(withBundleIdentifier: id) }
        guard !abiertas.isEmpty else { return }
        Log.write("cerrando \(abiertas.count) procesos de \(app.bundleID)")
        abiertas.forEach { $0.terminate() }
        for _ in 0..<25 {
            if abiertas.allSatisfy({ $0.isTerminated }) { return }
            Thread.sleep(forTimeInterval: 0.2)
        }
        abiertas.filter { !$0.isTerminated }.forEach { $0.forceTerminate() }
        Thread.sleep(forTimeInterval: 0.5)
    }

    static func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    static func comoAdministrador(_ restos: [Resto], _ res: inout Resultado) {
        var s = """
        #!/bin/bash
        TRASH=\(q(home.appendingPathComponent(".Trash").path))
        mover() {
          local src="$1" name stem ext dest i=2
          name=$(basename "$src")
          if [[ "$name" == *.* && "$name" != .* ]]; then stem="${name%.*}"; ext=".${name##*.}"; else stem="$name"; ext=""; fi
          dest="$TRASH/$name"
          while [ -e "$dest" ]; do dest="$TRASH/$stem $i$ext"; i=$((i+1)); done
          if err=$(/bin/mv "$src" "$dest" 2>&1); then printf 'OK\\t%s\\n' "$src"; else printf 'FALLO\\t%s\\t%s\\n' "$src" "$err"; fi
        }

        """
        for r in restos {
            if let svc = r.servicio, svc.sistema {
                s += "/bin/launchctl bootout system \(q(r.url.path)) >/dev/null 2>&1\n"
            }
            if !r.tcc.isEmpty {
                for id in r.tcc { s += "/usr/bin/tccutil reset All \(q(id)) >/dev/null 2>&1\n" }
                s += "printf 'OK\\t%s\\n' \(q(r.id))\n"
            } else if let id = r.recibo {
                s += "if /usr/sbin/pkgutil --forget \(q(id)) >/dev/null 2>&1; then printf 'OK\\t%s\\n' \(q(r.id)); else printf 'FALLO\\t%s\\tpkgutil no pudo olvidar el recibo\\n' \(q(r.id)); fi\n"
            } else {
                s += "mover \(q(r.url.path))\n"
            }
        }

        let carpeta = home.appendingPathComponent("Library/Application Support/SinRastro")
        try? fm.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let script = carpeta.appendingPathComponent("mover-como-administrador.sh")
        do {
            try s.write(to: script, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        } catch {
            for r in restos { res.fallos.append((r, "No se pudo preparar el borrado")) }
            return
        }

        let fuente = """
        do shell script "/bin/bash " & quoted form of "\(script.path)" with prompt "SinRastro necesita tu contraseña para mover a la Papelera archivos del sistema." with administrator privileges without altering line endings
        """
        var salida = ""
        var codigoError: Int?
        var mensajeError = ""
        DispatchQueue.main.sync {
            var err: NSDictionary?
            let r = NSAppleScript(source: fuente)?.executeAndReturnError(&err)
            if let err {
                codigoError = (err[NSAppleScript.errorNumber] as? Int) ?? -1
                mensajeError = (err[NSAppleScript.errorMessage] as? String) ?? ""
            } else {
                salida = r?.stringValue ?? ""
            }
        }
        try? fm.removeItem(at: script)

        if let codigoError {
            Log.write("administrador: error \(codigoError) \(mensajeError)")
            if codigoError == -128 { res.cancelado = true }
            let texto = codigoError == -128 ? "Cancelaste la contraseña" : "No se pudo obtener permiso de administrador"
            for r in restos { res.fallos.append((r, texto)) }
            return
        }

        var ok = Set<String>()
        var errores: [String: String] = [:]
        for linea in salida.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let partes = linea.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard partes.count >= 2 else { continue }
            if partes[0] == "OK" { ok.insert(partes[1]) }
            else if partes[0] == "FALLO" { errores[partes[1]] = partes.count > 2 ? partes[2] : "Error desconocido" }
        }
        for r in restos {
            if ok.contains(r.id) {
                res.movidos.append(r)
                Log.write("papelera (administrador): \(r.id)")
            } else {
                let e = errores[r.id] ?? "Sin respuesta"
                res.fallos.append((r, e))
                Log.write("fallo (administrador): \(r.id): \(e)")
            }
        }
    }
}
