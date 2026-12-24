import Foundation
import AppKit

/// Mueve los restos a la Papelera. Lo que es del sistema se mueve con una sola petición de contraseña.
enum Borrador {
    struct Resultado {
        var movidos: [Resto] = []
        var fallos: [(Resto, String)] = []
        var destinos: [String: String] = [:]   // ruta original → ruta en la Papelera
        var inodos: [String: UInt64] = [:]     // ruta original → número del archivo en la Papelera
        var cancelado = false
        var nada = false                       // la app no se pudo mover y no se ha tocado nada más
        var dock = false
    }

    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static func q(_ s: String) -> String { Admin.q(s) }

    /// Se llama fuera del hilo principal.
    static func borrar(_ todos: [Resto], apps: [AppInfo]) -> Resultado {
        var res = Resultado()
        var restos = todos.filter { !$0.soloInfo }
        // Último control: nada excluido, ni una carpeta que lo contenga.
        let excluidos = Ajustes.shared.exclusionesVigentes
        let intocable: (Resto) -> Bool = { r in
            guard r.esArchivo || r.deRoot else { return false }
            return Ajustes.shared.estaExcluido(r.id) || excluidos.contains { $0.hasPrefix(r.id + "/") }
        }
        for r in restos where intocable(r) { res.fallos.append((r, "Está en tus Exclusiones, o contiene algo que lo está")) }
        restos.removeAll(where: intocable)
        // Cerrar las apps sin forzar: si alguna no se cierra (p. ej. tiene cambios sin guardar), no se toca nada suyo.
        let sinCerrar = apps.filter { !cerrar($0) }
        if !sinCerrar.isEmpty {
            let motivo = "La app sigue abierta (quizá tiene cambios sin guardar): ciérrala y vuelve a intentarlo"
            let nombres = Set(sinCerrar.map(\.nombreVisible))
            let rutas = Set(sinCerrar.map(\.url.path))
            let suyos: (Resto) -> Bool = { r in
                apps.count == 1 || rutas.contains(r.id) || (r.dueno.map { nombres.contains($0) } ?? false)
            }
            for r in restos where suyos(r) { res.fallos.append((r, motivo)) }
            restos.removeAll(where: suyos)
        }

        // Si la app necesita contraseña, se pide antes de tocar nada: si se cancela, no puede quedarse la app sin sus datos.
        if restos.contains(where: { $0.categoria == .app && $0.requiereAdmin }),
           let codigo = Admin.pedirPermiso(motivo: "Sweeep necesita tu contraseña para mover la app a la Papelera.") {
            res.cancelado = codigo == -128
            res.nada = true
            let texto = res.cancelado ? "Cancelaste la contraseña" : "No se pudo obtener permiso de administrador"
            res.fallos += restos.map { ($0, texto) }
            Log.write("sin permiso para mover la app: no se ha tocado nada")
            return res
        }

        // Los permisos de privacidad van antes que la app: en cuanto se mueve, tccutil ya no la reconoce.
        permisos(restos.filter { !$0.tcc.isEmpty }, &res)
        restos.removeAll { !$0.tcc.isEmpty }

        // Después la app. Si no se puede mover, lo suyo se queda como está.
        for a in restos where a.categoria == .app {
            if a.requiereAdmin { comoAdministrador([a], &res) } else if !mover(a, &res) { comoAdministrador([a], &res) }
            guard !res.movidos.contains(where: { $0.id == a.id }) else { continue }
            let suyos: (Resto) -> Bool = { r in r.categoria != .app && (apps.count == 1 || r.dueno == a.dueno) }
            for r in restos where suyos(r) { res.fallos.append((r, "No se ha tocado porque la app no se pudo mover")) }
            restos.removeAll(where: suyos)
        }
        restos.removeAll { $0.categoria == .app }

        // Detener los agentes de usuario antes de borrar sus plists.
        let uid = getuid()
        for r in restos where r.servicio != nil && r.servicio!.sistema == false {
            Buscador.ejecutar("/bin/launchctl", ["bootout", "gui/\(uid)", r.url.path])
        }

        var admin: [Resto] = []
        for r in restos {
            if r.llavero != nil {
                if Llavero.borrar(r) { res.movidos.append(r) }
                else { res.fallos.append((r, "El llavero no dejó borrarla (quizá pidió permiso y se canceló)")) }
                continue
            }
            if let nombre = r.itemInicio {
                if ItemsInicio.borrar(nombre, ruta: r.rutaItem) { res.movidos.append(r) }
                else { res.fallos.append((r, "macOS no dejó quitar el ítem de inicio (revisa el permiso de Automatización)")) }
                continue
            }
            if r.recibo != nil || r.requiereAdmin || r.deRoot { admin.append(r); continue }
            if !mover(r, &res) { admin.append(r) }
        }
        if !admin.isEmpty { comoAdministrador(admin, &res) }

        // Que macOS olvide las preferencias que tenía en memoria (si no, la app podría volver a escribirlas).
        if res.movidos.contains(where: { $0.categoria == .preferencias }) {
            Buscador.ejecutar("/usr/bin/killall", ["-u", NSUserName(), "cfprefsd"])
        }
        // Quitar del Dock las apps desinstaladas.
        let movidas = Set(res.movidos.filter { $0.categoria == .app }.map(\.id))
        let quitadas = apps.filter { movidas.contains($0.id) }
        if Ajustes.shared.quitarDelDock && !quitadas.isEmpty {
            res.dock = Dock.quitar(quitadas)
        }
        for (original, papelera) in res.destinos { res.inodos[original] = inodo(papelera) }
        return res
    }

    /// Mueve un archivo a la Papelera. Devuelve false si hace falta ser administrador.
    private static func mover(_ r: Resto, _ res: inout Resultado) -> Bool {
        do {
            var destino: NSURL?
            try fm.trashItem(at: r.url, resultingItemURL: &destino)
            res.movidos.append(r)
            if let d = destino?.path { res.destinos[r.id] = d }
            Log.write("papelera: \(r.id)")
        } catch {
            guard (try? fm.attributesOfItem(atPath: r.url.path)) != nil else {
                res.movidos.append(r)          // ya no estaba
                return true
            }
            Log.write("papelera: sin permiso para \(r.id) (\(error.localizedDescription)); se intenta como administrador")
            return false
        }
        return true
    }

    /// Permisos de privacidad: los del usuario con tccutil; los del sistema, además, como administrador.
    private static func permisos(_ l: [Resto], _ res: inout Resultado) {
        var admin: [Resto] = []
        for r in l {
            var ok = true
            for id in r.tcc where Buscador.ejecutar("/usr/bin/tccutil", ["reset", "All", id]).0 != 0 { ok = false }
            Log.write("tccutil reset All \(r.tcc.joined(separator: " ")): \(ok ? "ok" : "con errores")")
            if r.requiereAdmin { admin.append(r) }
            else if ok { res.movidos.append(r) }
            else { res.fallos.append((r, "tccutil no pudo restablecer los permisos")) }
        }
        if !admin.isEmpty { comoAdministrador(admin, &res) }
    }

    /// Procesos de esta copia de la app. Si hay otra copia instalada en otro sitio, los suyos no cuentan.
    static func abiertas(_ app: AppInfo) -> [NSRunningApplication] {
        let suya = app.url.resolvingSymlinksInPath().path
        return ([app.bundleID] + app.idsInternos).flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }.filter { p in
            guard let ruta = p.bundleURL?.resolvingSymlinksInPath().path, ruta != suya, !ruta.hasPrefix(suya + "/"),
                  !ruta.contains("/AppTranslocation/"),       // copia temporal que hace macOS de una app descargada
                  let otra = Arranque.paquete(ruta), let d = Apps.plist(URL(fileURLWithPath: otra)) else { return true }
            return (d["CFBundleIdentifier"] as? String)?.lowercased() != app.bundleID.lowercased()
        }
    }

    /// Pide a la app (y a sus componentes) que se cierren, sin forzar. Devuelve false si siguen abiertos.
    @discardableResult
    static func cerrar(_ app: AppInfo) -> Bool {
        let abiertas = Self.abiertas(app)
        guard !abiertas.isEmpty else { return true }
        Log.write("cerrando \(abiertas.count) procesos de \(app.bundleID)")
        abiertas.forEach { $0.terminate() }
        // Hasta 15 s (5 s si se fuerza): da tiempo a contestar si la app pregunta por cambios sin guardar
        let forzar = Ajustes.shared.forzarCierre
        for _ in 0..<(forzar ? 25 : 75) {
            if abiertas.allSatisfy({ $0.isTerminated }) { Thread.sleep(forTimeInterval: 0.3); return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        // Los procesos auxiliares (sin ventanas ni documentos) se fuerzan; la app principal, no.
        let quedan = abiertas.filter { !$0.isTerminated }
        let principal = quedan.filter { $0.bundleIdentifier == app.bundleID }
        quedan.filter { $0.bundleIdentifier != app.bundleID }.forEach { $0.forceTerminate() }
        if forzar && !principal.isEmpty {
            Log.write("\(app.bundleID) no se cerró; se fuerza (ajuste activado)")
            principal.forEach { $0.forceTerminate() }
            Thread.sleep(forTimeInterval: 0.8)
            return principal.allSatisfy { $0.isTerminated }
        }
        if principal.isEmpty { Thread.sleep(forTimeInterval: 0.5); return true }
        Log.write("\(app.bundleID) no se cerró; no se fuerza")
        return false
    }

    static func comoAdministrador(_ restos: [Resto], _ res: inout Resultado) {
        var s = """
        TRASH=\(q(home.appendingPathComponent(".Trash").path))
        mover() {
          local src="$1" name stem ext dest i=2
          name=$(basename "$src")
          if [[ "$name" == *.* && "$name" != .* ]]; then stem="${name%.*}"; ext=".${name##*.}"; else stem="$name"; ext=""; fi
          dest="$TRASH/$name"
          while [ -e "$dest" ] || [ -L "$dest" ]; do dest="$TRASH/$stem $i$ext"; i=$((i+1)); done
          if err=$(/bin/mv "$src" "$dest" 2>&1); then printf 'OK\\t%s\\t%s\\n' "$src" "$dest"; else printf 'FALLO\\t%s\\t%s\\n' "$src" "$err"; fi
        }

        """
        for r in restos {
            if let svc = r.servicio, svc.sistema {
                s += "/bin/launchctl bootout system \(q(r.url.path)) >/dev/null 2>&1\n"
            }
            if !r.tcc.isEmpty {
                // Solo cuenta como hecho si tccutil termina bien con todos los identificadores.
                s += "ok=1\n"
                for id in r.tcc { s += "/usr/bin/tccutil reset All \(q(id)) >/dev/null 2>&1 || ok=0\n" }
                s += "if [ $ok = 1 ]; then printf 'OK\\t%s\\n' \(q(r.id)); else printf 'FALLO\\t%s\\ttccutil no pudo restablecer los permisos\\n' \(q(r.id)); fi\n"
            } else if let id = r.recibo {
                s += "if /usr/sbin/pkgutil --forget \(q(id)) >/dev/null 2>&1; then printf 'OK\\t%s\\n' \(q(r.id)); else printf 'FALLO\\t%s\\tpkgutil no pudo olvidar el recibo\\n' \(q(r.id)); fi\n"
            } else {
                s += "mover \(q(r.url.path))\n"
            }
        }

        let (salida, codigo) = Admin.ejecutar(s, motivo: "Sweeep necesita tu contraseña para mover a la Papelera archivos del sistema.")
        if let codigo {
            if codigo == -128 { res.cancelado = true }
            let texto = codigo == -128 ? "Cancelaste la contraseña" : "No se pudo obtener permiso de administrador"
            for r in restos { res.fallos.append((r, texto)) }
            return
        }

        var ok = Set<String>()
        var errores: [String: String] = [:]
        for linea in (salida ?? "").split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let partes = linea.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard partes.count >= 2 else { continue }
            if partes[0] == "OK" {
                ok.insert(partes[1])
                if partes.count > 2 { res.destinos[partes[1]] = partes[2] }
            } else if partes[0] == "FALLO" {
                errores[partes[1]] = partes.count > 2 ? partes[2] : "Error desconocido"
            }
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

    // MARK: - Devolver a su sitio (desde el historial)

    struct ResultadoRestaurar {
        var devueltos = 0
        var noEstaban = 0
        var ocupados = 0
        var fallos = 0
        var pendientes: [String: String] = [:]   // lo que sigue en la Papelera y se puede volver a intentar
    }

    static func inodo(_ ruta: String) -> UInt64? {
        var s = stat()
        return lstat(ruta, &s) == 0 ? UInt64(s.st_ino) : nil
    }

    /// ¿Sigue en la Papelera lo que se movió, y no otra cosa con el mismo nombre? Las entradas antiguas no guardan el número.
    static func sigue(_ papelera: String, inodo n: UInt64?) -> Bool {
        guard let hay = inodo(papelera) else { return false }
        return n == nil || n == hay
    }

    static func restaurar(_ destinos: [String: String], inodos: [String: UInt64] = [:]) -> ResultadoRestaurar {
        var r = ResultadoRestaurar()
        var admin: [(String, String)] = []
        for (original, papelera) in destinos.sorted(by: { $0.key.count < $1.key.count }) {
            guard sigue(papelera, inodo: inodos[original]) else { r.noEstaban += 1; continue }
            if (try? fm.attributesOfItem(atPath: original)) != nil { r.ocupados += 1; r.pendientes[original] = papelera; continue }
            let padre = URL(fileURLWithPath: original).deletingLastPathComponent()
            do {
                try fm.createDirectory(at: padre, withIntermediateDirectories: true)
                try fm.moveItem(atPath: papelera, toPath: original)
                r.devueltos += 1
                Log.write("devuelto: \(original)")
            } catch {
                admin.append((papelera, original))
            }
        }
        if !admin.isEmpty {
            var s = ""
            for (i, (de, a)) in admin.enumerated() {
                s += "/bin/mkdir -p \(q(URL(fileURLWithPath: a).deletingLastPathComponent().path)) && /bin/mv \(q(de)) \(q(a)) && echo OK \(i) || echo FALLO \(i)\n"
            }
            let (salida, _) = Admin.ejecutar(s, motivo: "Sweeep necesita tu contraseña para devolver archivos del sistema a su sitio.")
            let lineas = (salida ?? "").split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            let hechos = Set(lineas.map(String.init))
            for (i, (de, a)) in admin.enumerated() {
                if hechos.contains("OK \(i)") { r.devueltos += 1 }
                else { r.fallos += 1; r.pendientes[a] = de }
            }
        }
        return r
    }
}
