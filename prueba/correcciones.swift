import SwiftUI
import AppKit
// Comprueba las correcciones de la 3.1
let fm = FileManager.default, casa = Buscador.home, AS = casa + "/Library/Application Support/"
let store = Store.shared
func ver(_ l: [Resto]) { for r in l { print("   ", r.marcadoPorDefecto ? "[x]" : "[ ]", r.confianza.etiqueta, r.compartido ? "COMPARTIDO" : "", r.id, "|", r.motivo) } }
func sh(_ s: String, entrada: String? = nil) -> (Int32, String) {
    let p = Process(), o = Pipe(), i = Pipe(); p.executableURL = URL(fileURLWithPath: "/bin/bash"); p.arguments = ["-c", s]; p.standardOutput = o; p.standardError = o; p.standardInput = i
    try! p.run(); if let entrada { i.fileHandleForWriting.write(entrada.data(using: .utf8)!) }; try? i.fileHandleForWriting.close()
    let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return (p.terminationStatus, String(decoding: d, as: UTF8.self))
}
Ajustes.shared.usarHomebrew = false
// 1. Desde el menú del Finder, antes de que haya lista
store.abrirEnlace(URL(string: "sweeep://desinstalar?app=/Applications/Texto%20Uno.app")!)
arrancar {
    let s = store
    let grupo = casa + "/Library/Group Containers/TEAM123456.Oficina"
    await esperar(90) { !s.analizando && !s.cargandoApps }
    let g = s.restos.first { $0.id == grupo }; ver([g].compactMap { $0 })
    ok(g?.compartido == true && !s.marcados.contains(grupo), "1 en frío: el grupo sale compartido y sin marcar")
    print("   segunda pasada terminada:", !s.completandoApps)
    // 13, 6: identidad en la Papelera e historial
    s.seleccionadas = []
    await esperar(200) { !s.completandoApps && !s.calculandoDatos }
    let completas = s.apps.map { Apps.completar($0, conTamano: false) }
    // 2. Homebrew
    Homebrew.ponerAlDia()
    let chrome = completas.first { $0.bundleID == "com.google.Chrome" }!
    Ajustes.shared.usarHomebrew = true; await esperar(3)
    let c = Buscador.terminar(Buscador.restos(de: chrome, otras: completas.filter { $0.id != chrome.id })).filter { $0.id.lowercased().contains("google") }; ver(c)
    ok(Homebrew.ficha(chrome)?.token == "google-chrome", "ficha de Chrome")
    ok(c.contains { $0.id == AS + "Google" && !$0.marcadoPorDefecto }, "2 la carpeta Google no se marca")
    ok(!c.contains { $0.marcadoPorDefecto && $0.id == "/Library/Google" }, "2 /Library/Google no se marca")
    ok(c.contains { $0.id == AS + "Google/Chrome" && $0.marcadoPorDefecto }, "2 lo de Chrome sí")
    ok(c.contains { $0.id.hasSuffix("com.google.Chrome.savedState") && $0.marcadoPorDefecto }, "2 lo que lleva su identificador sigue marcado")
    // 16
    let f = Homebrew.fichas([["token": "uno", "artifacts": [["app": ["Igual.app"]], ["zap": [["trash": ["~/Library/Preferences/com.uno.igual.plist"], "rmdir": "~/Uno"]]]]],
                             ["token": "dos", "artifacts": [["app": ["Igual.app"]], ["zap": [["trash": ["~/Library/Preferences/com.dos.igual.plist"]]]]]],
                             ["token": "dos@beta", "artifacts": [["app": ["Igual.app"]]]]])["igual.app"]!
    ok(f.count == 2 && f[0].rutas.count == 1 && f[0].siVacias == ["~/Uno"], "2 rmdir va aparte")
    ok(Homebrew.elegir(f, bundleID: "com.uno.igual", instalada: { _ in false })?.token == "uno" && Homebrew.elegir(f, bundleID: "com.tres.igual", instalada: { _ in false }) == nil && Homebrew.elegir(f, bundleID: "x", instalada: { $0 == "dos" })?.token == "dos", "16 nombres repetidos")
    // 3
    s.mensaje = nil; s.analizar(url: URL(fileURLWithPath: "/System/Applications/Notes.app"), accion: .restablecer)
    ok(s.seleccionadas.isEmpty && s.mensaje != nil, "3 Notas no se analiza: \(s.mensaje?.texto ?? "-")"); s.mensaje = nil
    s.analizar(url: Bundle.main.bundleURL); ok(s.seleccionadas.isEmpty && s.mensaje != nil, "3 Sweeep tampoco"); s.mensaje = nil; s.accion = .desinstalar
    // 4
    let ins = Limpieza.instaladores(completas); ver(ins)
    func marcado(_ n: String) -> Bool? { ins.first { $0.url.lastPathComponent == n }.map(\.marcadoPorDefecto) }
    ok(marcado("Diapositivas tema 3.zip") == nil && marcado("Diario de clase.zip") == nil, "4 zips personales fuera")
    ok(marcado("Dia 3.zip") == false && marcado("Dia de clase.zip") == false, "4 dudosos sin marcar")
    ok(marcado("Dia-1.2.3-arm64.zip") == true && marcado("Dia.dmg") == true, "4 instaladores de verdad marcados")
    for (a, n, corto, e) in [("ZoomInstallerFull", "zoom", true, false), ("ZoomInstaller", "zoom", true, true), ("CleanShot X 4.7", "cleanshotx", false, true), ("Visual_Studio_Code-darwin-universal", "visualstudiocode", false, true), ("Arc-1.2.0-55", "arc", true, true), ("Notion apuntes", "notion", false, false)] {
        ok(Limpieza.resto(a, tras: n).map { Limpieza.pareceInstalador($0, corto: corto) } == e, "4 \(a)")
    }
    // 5. App que necesita contraseña, y se cancela
    let prot = "/Applications/Protegida.app", datos = AS + "com.prueba.protegida/datos"
    var pedidas = 0
    Admin.simulado = { _ in pedidas += 1; return (nil, -128) }
    s.seleccionadas = [prot]; await esperar(60) { !s.analizando }
    for i in s.restos.indices where s.restos[i].categoria == .app { s.restos[i].requiereAdmin = true }
    ok(s.marcados.contains(AS + "com.prueba.protegida"), "5 los datos van marcados")
    s.pedirConfirmacion(.apps); s.confirmando = false; s.borrarConfirmado()
    // 6. Cerrar Sweeep a mitad
    ok(s.borrando, "6 borrando")
    await esperar(60) { !s.borrando }
    ok(fm.fileExists(atPath: prot) && fm.fileExists(atPath: datos) && pedidas == 1, "5 cancelar no toca los datos: \(s.mensaje?.texto ?? "-")"); s.mensaje = nil
    // … y si se da, todo a la Papelera
    Admin.simulado = { g in let (c, o) = sh("sudo /bin/bash", entrada: Admin.orden(g)); let l = o.components(separatedBy: "\n__SWEEEP_FIN__:"); return c == 0 && l.last?.trimmingCharacters(in: .whitespacesAndNewlines) == "0" ? (l[0], nil) : (nil, 1) }
    await esperar(60) { !s.analizando }
    s.pedirConfirmacion(.apps); s.confirmando = false; for i in s.restos.indices where s.restos[i].categoria == .app { s.restos[i].requiereAdmin = true }
    s.borrarConfirmado(); await esperar(60) { !s.borrando }
    print("  ", s.mensaje?.texto ?? "-"); s.mensaje = nil
    let e = s.historial.last!
    ok(!fm.fileExists(atPath: prot) && !fm.fileExists(atPath: datos) && e.destinos?[prot] != nil && (e.inodos?.count ?? 0) == e.destinos?.count, "5 con contraseña se mueve, y se guarda su número")
    // 15
    let r15 = Admin.simulado!("printf 'a'\\''b \"c\" %s\\n' \"$(id -u)\"\n[[ x == x ]] && echo 'ñ $HOME'\n"); ok(r15.0 == "a'b \"c\" 0\nñ $HOME\n" || r15.0 == "a'b \"c\" 0\nñ $HOME", "15 script por la tubería: \(r15)")
    ok((try? fm.contentsOfDirectory(atPath: AS + "Sweeep").filter { $0.hasPrefix("admin-") })?.isEmpty != false, "15 sin archivos de script")
    // 13
    let papelera = e.destinos![AS + "com.prueba.protegida"]!
    ok(s.sePuedeRestaurar(e), "13 se puede devolver")
    try! fm.moveItem(atPath: papelera, toPath: "/tmp/apartada"); try! fm.createDirectory(atPath: papelera, withIntermediateDirectories: true)
    ok(!Borrador.sigue(papelera, inodo: e.inodos?[AS + "com.prueba.protegida"]) && Borrador.sigue(papelera, inodo: nil), "13 otro con el mismo nombre no vale")
    s.restaurar(e); await esperar(60) { !s.borrando }; print("  ", s.mensaje?.texto ?? "-"); s.mensaje = nil
    ok(fm.fileExists(atPath: prot) && !fm.fileExists(atPath: AS + "com.prueba.protegida"), "13 vuelve la app y no lo ajeno")
    let viejo = try? JSONDecoder().decode(EntradaHistorial.self, from: #"{"id":"6B29FC40-CA47-1067-B31D-00DD010662DA","fecha":1,"app":"a","elementos":["x","x"],"bytes":1}"#.data(using: .utf8)!)
    ok(viejo != nil && viejo?.inodos == nil, "13 las entradas antiguas se leen")
    // 7. Permisos antes que la app
    await esperar(60) { !s.cargandoApps && !s.analizando }
    s.seleccionadas = ["/Applications/Permisos.app"]; await esperar(60) { !s.analizando }
    var p = Resto(url: URL(fileURLWithPath: "/private/var/db/tcc/com.prueba.permisos"), categoria: .permisos, confianza: .seguro, motivo: ""); p.tcc = ["com.prueba.permisos"]
    let app = s.restos.filter { $0.categoria == .app }
    let b = Borrador.borrar(app + [p], apps: s.appsSeleccionadas)
    ok(b.fallos.isEmpty && b.movidos.first?.tcc.isEmpty == false && b.movidos.count == 2, "7 tccutil antes de mover la app: \(b.fallos.map(\.1))")
    let sel = [app[0], p]; ok(Store.sinVuelta(sel) == "los permisos de privacidad", "12 aviso de lo que no vuelve")
    // 8. Disco desconectado
    UserDefaults.standard.set(["/Volumes/Fuera/Apps": ["TEAM999999.com.ofis.fuera"]], forKey: "appsDeCarpetas")
    UserDefaults.standard.set(["/Volumes/Fuera/Apps": ["TEAM999999.Grupo"]], forKey: "gruposDeCarpetas")
    let nd8 = Apps.noDisponibles().map(Huella.init); let ht = Huella(completas.first { $0.bundleID == "com.ofis.texto" }!)
    ok(Coincidencia.evaluar("com.ofis.licencia", ht, nd8, informes: false)?.compartido == true && Coincidencia.evaluar("com.ofis.licencia", ht, [], informes: false)?.compartido == false && nd8.contains { $0.grupos == ["team999999.grupo"] }, "8 lo de un disco desconectado se respeta")
    UserDefaults.standard.removeObject(forKey: "appsDeCarpetas"); UserDefaults.standard.removeObject(forKey: "gruposDeCarpetas")
    // 11, 14
    ok(Huerfanos.programaExiste(["ProgramArguments": ["python3", "/usr/bin/true"]]) && !Huerfanos.programaExiste(["ProgramArguments": ["python3", "/no/existe.py"]]) && !Huerfanos.programaExiste(["Program": "/no/existe"]) && Huerfanos.programaExiste(["Program": "/Volumes/Fuera/x"]), "11 y 14 programas")
    ok(Buscador.discoAusente("/Volumes/Fuera/a/b") == "Fuera" && Buscador.discoAusente("/Applications/x") == nil && Buscador.discoAusente("/Volumes/Fuera") == nil, "14 disco ausente")
    // 17
    let h = URL(fileURLWithPath: AS + "Sweeep/historial.json"); let bueno = try? Data(contentsOf: h)
    ok(bueno != nil, "17 historial guardado"); try! "roto".write(to: h, atomically: true, encoding: .utf8)
    let otro = Store(); ok(otro.historial.isEmpty && ((try? fm.contentsOfDirectory(atPath: AS + "Sweeep")) ?? []).contains { $0.hasPrefix("historial-ilegible") }, "17 el ilegible se aparta")
    try? bueno?.write(to: h)
    // 18
    print("  ", Buscador.ejecutar("/usr/bin/open", ["-n", casa + "/Applications/Doble.app"])); await esperar(4)
    let doble = Apps.info(URL(fileURLWithPath: "/Applications/Doble.app"))!
    print("   procesos con ese ID:", NSRunningApplication.runningApplications(withBundleIdentifier: "com.prueba.doble").map { $0.bundleURL?.path ?? "-" })
    ok(Borrador.abiertas(doble).isEmpty, "18 no cierra la otra copia")
    let otra = Apps.info(URL(fileURLWithPath: casa + "/Applications/Doble.app"))!; ok(Borrador.abiertas(otra).count == 1, "18 la suya sí la ve"); Borrador.abiertas(otra).forEach { $0.forceTerminate() }
    // 19
    ok(Llavero.valor("\"acct\"<blob>=0x4A6F73C3A9  \"Jos\\303\\251\"") == "José" && Llavero.valor("\"acct\"<blob>=\"ana\"") == "ana" && Llavero.valor("\"acct\"<blob>=<NULL>") == "", "19 cuentas del llavero")
    let k = "/usr/bin/security"
    for a in ["una", "dos"] { Buscador.ejecutar(k, ["add-generic-password", "-s", "com.prueba.k", "-a", a, "-w", "x"]) }
    var lk = Resto(url: h, categoria: .llavero, confianza: .seguro, motivo: ""); lk.llavero = ["com.prueba.k", ""]
    ok(!Llavero.borrar(lk), "19 sin cuenta y con dos iguales no borra"); lk.llavero = ["com.prueba.k", "dos"]
    print("   llavero:", Llavero.borrar(lk), Llavero.entradas().filter { $0.servicio == "com.prueba.k" }.map(\.cuenta))
    let t0 = Date(); let li = ItemsInicio.listar(); print("   ítems de inicio:", li.map { "\($0)" } ?? "sin permiso", Date().timeIntervalSince(t0))
    if li != nil {
        for d in ["/Applications", casa + "/Applications"] { print("  ", Buscador.ejecutar("/usr/bin/osascript", ["-e", "tell application \"System Events\" to make login item at end with properties {path:\"\(d)/Doble.app\", hidden:false}"])) }
        let antes19 = ItemsInicio.listar() ?? []; print("  ", antes19)
        ok(!ItemsInicio.borrar("Doble", ruta: "/otra"), "19 con el mismo nombre y otra ruta, no lo toca")
        let t1 = Date(); defer { print("   tiempo", Date().timeIntervalSince(t1)) }
        let bien = ItemsInicio.borrar("Doble", ruta: antes19.first?.ruta ?? "-"), quedan = ItemsInicio.listar() ?? []
        print("  ", bien, quedan); if antes19.isEmpty { print("   sin comprobar: este Mac no registra ítems de inicio") } else { ok(bien && quedan.count == antes19.count - 1 && !quedan.contains { $0.ruta == antes19[0].ruta }, "19 quita el ítem de su ruta") }
        ok(!ItemsInicio.borrar("Doble", ruta: "/otra"), "19 si la ruta no coincide, no quita")
    }
    // 20
    let z = casa + "/aud"; try! fm.createDirectory(atPath: z + "/dentro/mas", withIntermediateDirectories: true); fm.createFile(atPath: z + "/dentro/mas/x", contents: Data(repeating: 1, count: 3_000_000))
    let es = EspacioStore.shared; es.analizar(z); await esperar(20) { !es.analizando }
    let nd = es.raiz!.hijos[0]; es.marcar(nd, true); es.actual = nd.hijos.first ?? nd
    s.modo = .espacio; s.pedirConfirmacion(.espacio); s.confirmando = false; s.borrarConfirmado(); await esperar(20) { !s.borrando }; s.mensaje = nil
    ok(es.actual === es.raiz, "20 Espacio vuelve a \(es.actual?.ruta ?? "-")")
    // 21
    func ap(_ id: String) -> AppInfo { AppInfo(url: URL(fileURLWithPath: "/a/\(id).app"), nombre: id, nombreVisible: id, bundleID: id, version: "", ejecutable: "", nombreBundle: "") }
    let l21 = [ap("com.foo.app"), ap("com.foo.app.pro")]
    ok(Arranque.dueno(etiqueta: "com.foo.appcenter", programa: nil, apps: l21).0 == nil && Arranque.dueno(etiqueta: "com.foo.app.agente", programa: nil, apps: l21).0?.bundleID == "com.foo.app" && Arranque.dueno(etiqueta: "com.foo.app.pro.x", programa: nil, apps: l21).0?.bundleID == "com.foo.app.pro", "21 dueño exacto")
    // 23
    var veces = 0; Admin.simulado = { _ in veces += 1; return (nil, -128) }; Root.reiniciar()
    _ = Root.entradas(); _ = Root.entradas(); ok(veces == 1 && Root.sinPermiso, "23 cancelar no insiste y se avisa")
    Admin.volverAPreguntar(); Admin.simulado = { g in let (_, o) = sh("sudo /bin/bash", entrada: Admin.orden(g)); let l = o.components(separatedBy: "\n__SWEEEP_FIN__:"); return l.last?.trimmingCharacters(in: .whitespacesAndNewlines) == "0" ? (l[0], nil) : (nil, 1) }
    ok(!Root.entradas().isEmpty && !Root.sinPermiso, "23 al volver a buscar se pide otra vez: \(Root.entradas().count) entradas")
    // 24, 25, 26, 27
    s.modo = .apps; s.seleccionadas = []; s.busqueda = "zzzz"; ok(s.resumenFiltro.contains("zzzz"), "26 \(s.resumenFiltro)"); s.busqueda = ""
    s.modo = .historial; await captura("historial")
    s.modo = .arranque; await esperar(60) { !s.buscandoArranque && s.arranqueBuscado }; s.arranqueSinItems = true; await captura("arranque")
    // 6. Cerrar a mitad: espera a terminar y guarda
    s.borrando = true; ok(!s.puedeSalir(), "6 no se cierra a mitad")
}
